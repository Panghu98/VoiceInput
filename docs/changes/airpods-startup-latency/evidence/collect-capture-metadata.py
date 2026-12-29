#!/usr/bin/env python3
"""Collect only allowlisted diagnostics appended after a byte-offset marker.

This script never starts capture, changes preferences, or sends network traffic.
Unknown event names and metadata are counted, not copied. A clean count proves
only that the named diagnostics were absent from this bounded log interval.

Before the user starts local detection:
  python3 collect-capture-metadata.py --mark /tmp/voiceinput-capture-mark.json
After all detection rounds stop:
  python3 collect-capture-metadata.py --collect /tmp/voiceinput-capture-mark.json
For isolated parser checks, add --log /path/to/a/synthetic.log.
"""

import argparse
import collections
import datetime
import json
import math
import os
from pathlib import Path
import re
import stat
import sys


SCHEMA_VERSION = 1
MAX_INTERVAL_BYTES = 8 * 1024 * 1024
MAX_LINE_BYTES = 64 * 1024
DEFAULT_LOG = Path.home() / "Library/Logs/VoiceInput/voice-input.log"
HEADER = re.compile(
    rb"(?P<timestamp>\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z) "
    rb"(?:DEBUG|INFO|WARN|ERROR) (?P<component>[^ \r\n]+) "
    rb"(?P<event>[^ \r\n]+)(?: (?P<metadata>[^\r\n]*))?\n"
)
NUMBER = re.compile(rb"-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?\Z")
RECORDER_EVENTS = frozenset({
    "capture.engine_created", "capture.input_resolved", "capture.format_read",
    "capture.bridge_prepared", "capture.graph_connected", "capture.prepared",
    "capture.engine_started", "capture.first_pcm", "capture.first_signal",
    "capture.first_hardware_buffer", "capture.configuration_changed",
    "capture.retry", "capture.failed", "capture.sink_failed",
    "capture.io_selected", "capture.io_started", "capture.first_hardware_nonzero",
    "capture.first_hardware_signal", "capture.first_converted_signal",
    "capture.hardware_signal_unavailable", "capture.stopped", "capture.stop_requested",
    "microphone.detection_stopped",
    "recording.requested", "recording.target_ready", "recording.started",
    "recording.finish_requested", "recording.cancelled", "recording.start_failed",
    "recording.input_failed",
})
NUMERIC_FIELDS = frozenset({
    "elapsed_ms", "generation", "attempt", "bytes", "frames", "sample_rate",
    "channels", "common_format", "buffer_ms", "callback_to_worker_ms",
    "capture_to_callback_ms", "duration_ms", "component_status",
    "component_subtype", "input_enable_status", "input_enabled",
    "output_enable_status", "output_enabled", "hardware_blocks",
    "hardware_frames", "zero_blocks",
})
BOOLEAN_FIELDS = frozenset({"engine_running", "ready", "is_tail"})
REASONS = frozenset({
    "no_pcm", "configuration_changed", "conversion_failed", "buffer_overflow",
    "backend_failed", "ring_overflow", "unsupported_format",
})
STOP_CALLERS = frozenset({
    "stopDetection()", "prepareForTermination()", "finishRecording()",
    "cancelRecording()", "handleRecordingFailure(_:isMicrophoneFailure:sessionID:)",
    "showRecorderError(_:microphoneConnectionFailure:)", "handleRealtimeASRFailure(_:)",
})
DETECTION_STOP_REASONS = frozenset({
    "button", "timeout", "busy", "device_change", "page_disappear",
    "window_close", "selection", "error",
})
WATCHED_ASR_EVENTS = (
    "session.starting", "audio.first_appended", "audio.first_send_started",
    "audio.first_send_completed", "transcript.first_nonempty",
)


class CollectionError(Exception):
    """The message is always a constant code, never log or exception content."""


def utc_now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="milliseconds")


def identity(file_stat):
    result = {"device": file_stat.st_dev, "inode": file_stat.st_ino}
    birth = getattr(file_stat, "st_birthtime_ns", None)
    if birth is None and hasattr(file_stat, "st_birthtime"):
        birth = int(file_stat.st_birthtime * 1_000_000_000)
    if birth is not None:
        result["birthtime_ns"] = birth
    return result


def open_log(path):
    try:
        handle = open(path, "rb")
        file_stat = os.fstat(handle.fileno())
        if not stat.S_ISREG(file_stat.st_mode):
            handle.close()
            raise CollectionError("log_not_regular_file")
        return handle, file_stat
    except OSError:
        raise CollectionError("log_unavailable") from None


def check_identity(path, handle, expected, minimum_size):
    try:
        current = os.fstat(handle.fileno())
        named = os.stat(path)
    except OSError:
        raise CollectionError("log_rotated_or_unavailable") from None
    if identity(current) != expected or identity(named) != expected:
        raise CollectionError("log_rotated")
    if current.st_size < minimum_size or named.st_size < minimum_size:
        raise CollectionError("log_truncated")


def mark(path, marker_path):
    handle, file_stat = open_log(path)
    with handle:
        offset = file_stat.st_size
        if offset:
            handle.seek(offset - 1)
            if handle.read(1) != b"\n":
                raise CollectionError("log_tail_incomplete_retry")
        expected = identity(file_stat)
        check_identity(path, handle, expected, offset)
    marker = {
        "schema_version": SCHEMA_VERSION,
        "file_identity": expected,
        "offset": offset,
        "marked_at": utc_now(),
    }
    try:
        # An existing marker is never silently overwritten or moved forward.
        descriptor = os.open(marker_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(descriptor, "w", encoding="utf-8") as output:
            json.dump(marker, output, indent=2, sort_keys=True)
            output.write("\n")
    except FileExistsError:
        raise CollectionError("marker_exists_choose_new_path") from None
    except OSError:
        raise CollectionError("marker_write_failed") from None
    return {"ok": True, "action": "mark", **marker}


def read_marker(marker_path):
    try:
        with open(marker_path, "rb") as handle:
            data = handle.read(4097)
        if len(data) > 4096:
            raise CollectionError("invalid_marker")
        marker = json.loads(data)
        expected = marker["file_identity"]
        if (
            marker["schema_version"] != SCHEMA_VERSION
            or type(marker["offset"]) is not int or marker["offset"] < 0
            or not isinstance(expected, dict)
            or set(expected) not in ({"device", "inode"}, {"device", "inode", "birthtime_ns"})
            or any(type(value) is not int or value < 0 for value in expected.values())
        ):
            raise CollectionError("invalid_marker")
        # Do not echo arbitrary marker fields, including its timestamp.
        return marker["offset"], expected
    except (OSError, ValueError, KeyError, TypeError):
        raise CollectionError("invalid_marker") from None


def safe_metadata(raw, event):
    accepted = {}
    rejected = 0
    for field in raw.split():
        key, separator, value = field.partition(b"=")
        if not separator:
            rejected += 1
            continue
        try:
            key = key.decode("ascii")
        except UnicodeDecodeError:
            rejected += 1
            continue
        if key in accepted:
            raise CollectionError("duplicate_allowlisted_field")
        if key in NUMERIC_FIELDS and len(value) <= 64 and NUMBER.fullmatch(value):
            numeric = float(value) if b"." in value or b"e" in value.lower() else int(value)
            if not math.isfinite(numeric):
                rejected += 1
                continue
            accepted[key] = numeric
        elif key in BOOLEAN_FIELDS and value in (b"true", b"false"):
            accepted[key] = value == b"true"
        elif key == "caller" and event == "capture.stop_requested" and value in {
            caller.encode("ascii") for caller in STOP_CALLERS
        }:
            accepted[key] = value.decode("ascii")
        elif key == "reason" and value in {
            reason.encode("ascii") for reason in (
                DETECTION_STOP_REASONS if event == "microphone.detection_stopped" else REASONS
            )
        }:
            accepted[key] = value.decode("ascii")
        else:
            rejected += 1
    return accepted, rejected


def collect(path, marker_path):
    offset, expected = read_marker(marker_path)
    handle, file_stat = open_log(path)
    with handle:
        check_identity(path, handle, expected, offset)
        end_offset = file_stat.st_size
        length = end_offset - offset
        if length > MAX_INTERVAL_BYTES:
            raise CollectionError("interval_too_large")
        handle.seek(offset)
        data = handle.read(length)
        check_identity(path, handle, expected, end_offset)
        if len(data) != length:
            raise CollectionError("log_changed_while_reading")
    if data and not data.endswith(b"\n"):
        raise CollectionError("log_tail_incomplete_retry")

    records = []
    counts = collections.Counter()
    asr_counts = {event: 0 for event in WATCHED_ASR_EVENTS}
    total = asr_total = other = ignored_fields = 0
    for raw in data.splitlines(keepends=True):
        if len(raw) > MAX_LINE_BYTES:
            raise CollectionError("log_line_too_long")
        match = HEADER.fullmatch(raw)
        if match is None:
            # Failure produces no partial records and cannot claim no ASR use.
            raise CollectionError("unrecognized_log_record")
        total += 1
        component, event = match["component"], match["event"]
        if component == b"asr":
            asr_total += 1
            for watched in WATCHED_ASR_EVENTS:
                if event == watched.encode("ascii"):
                    asr_counts[watched] += 1
        event_name = next((name for name in RECORDER_EVENTS if event == name.encode("ascii")), None)
        if component != b"recorder" or event_name is None:
            other += 1
            continue
        metadata, discarded = safe_metadata(match["metadata"] or b"", event_name)
        ignored_fields += discarded
        counts[event_name] += 1
        records.append({
            "timestamp": match["timestamp"].decode("ascii"),
            "event": event_name,
            "metadata": metadata,
        })
    return {
        "ok": True, "action": "collect", "schema_version": SCHEMA_VERSION,
        "collected_at": utc_now(), "file_identity": expected,
        "start_offset": offset, "end_offset": end_offset, "bytes_scanned": length,
        "event_count": total, "recorder_event_count": len(records),
        "other_event_count": other, "discarded_recorder_field_count": ignored_fields,
        "recorder_event_counts": dict(sorted(counts.items())),
        "asr_event_count": asr_total, "watched_asr_event_counts": asr_counts,
        "no_asr_events_observed": asr_total == 0,
        "records": records,
        "scope": "Only events in this log byte interval; absence is not a network capture.",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--mark", metavar="MARKER_JSON", type=Path)
    mode.add_argument("--collect", metavar="MARKER_JSON", type=Path)
    parser.add_argument("--log", type=Path, default=DEFAULT_LOG)
    args = parser.parse_args()
    try:
        result = mark(args.log, args.mark) if args.mark else collect(args.log, args.collect)
    except CollectionError as error:
        print(json.dumps({"ok": False, "error": str(error)}))
        return 2
    print(json.dumps(result, ensure_ascii=True, indent=2, sort_keys=True, allow_nan=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
