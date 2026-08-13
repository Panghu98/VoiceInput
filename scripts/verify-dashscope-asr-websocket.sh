#!/usr/bin/env bash

set -euo pipefail

# 已知参数：用户提供的阿里云百炼 Workspace ID。
WORKSPACE_ID="${WORKSPACE_ID:-llm-x451952m5va1bu7o}"

# 待补参数：请通过环境变量覆盖下列占位符，不要把真实 API Key 提交到仓库。
DASHSCOPE_REGION="${DASHSCOPE_REGION:-<cn-beijing-or-ap-southeast-1>}"
DASHSCOPE_API_KEY="${DASHSCOPE_API_KEY:-<your-dashscope-api-key>}"
ASR_MODEL="${ASR_MODEL:-<your-asr-model-id>}"
AUDIO_FILE="${AUDIO_FILE:-<absolute-path-to-mono-audio-file>}"
AUDIO_FORMAT="${AUDIO_FORMAT:-<pcm-or-wav-or-mp3>}"
SAMPLE_RATE="${SAMPLE_RATE:-<sample-rate-hz>}"

# handshake：只验证 DNS/TLS/WebSocket Upgrade/Authorization。
# full：继续验证 run-task、二进制音频、识别结果和 finish-task。
VERIFY_MODE="${VERIFY_MODE:-handshake}"
WEBSOCAT_BIN="${WEBSOCAT_BIN:-websocat}"
USER_AGENT="${USER_AGENT:-VoiceInput-websocat-validation/1.0}"
START_TIMEOUT_SECONDS="${START_TIMEOUT_SECONDS:-15}"
FINISH_TIMEOUT_SECONDS="${FINISH_TIMEOUT_SECONDS:-30}"
CHUNK_INTERVAL_SECONDS="${CHUNK_INTERVAL_SECONDS:-0.1}"
CHUNK_BYTES="${CHUNK_BYTES:-3200}"

die() {
    printf '错误：%s\n' "$*" >&2
    exit 1
}

is_placeholder() {
    case "$1" in
        \<*\>) return 0 ;;
        *) return 1 ;;
    esac
}

require_value() {
    local name="$1"
    local value="$2"
    if [ -z "$value" ] || is_placeholder "$value"; then
        die "请先设置 ${name}（当前仍是占位符：${value}）"
    fi
}

command -v "$WEBSOCAT_BIN" >/dev/null 2>&1 || \
    die "未找到 ${WEBSOCAT_BIN}；macOS 可先执行：brew install websocat"

require_value "WORKSPACE_ID" "$WORKSPACE_ID"
require_value "DASHSCOPE_REGION" "$DASHSCOPE_REGION"
require_value "DASHSCOPE_API_KEY" "$DASHSCOPE_API_KEY"

case "$DASHSCOPE_REGION" in
    cn-beijing)
        DOMAIN_SUFFIX="cn-beijing.maas.aliyuncs.com"
        ;;
    ap-southeast-1)
        DOMAIN_SUFFIX="ap-southeast-1.maas.aliyuncs.com"
        ;;
    *)
        die "DASHSCOPE_REGION 仅支持 cn-beijing 或 ap-southeast-1"
        ;;
esac

WS_URL="wss://${WORKSPACE_ID}.${DOMAIN_SUFFIX}/api-ws/v1/inference"

COMMON_ARGS=(
    -E
    "-H=Authorization: Bearer ${DASHSCOPE_API_KEY}"
    "-H=User-Agent: ${USER_AGENT}"
    "$WS_URL"
)

print_final_command() {
    local redirections="$1"
    shift
    local argument
    local displayed_argument

    printf '最终执行命令（API Key 已脱敏，实际执行仍使用原值）：\n  '
    for argument in "$@"; do
        displayed_argument="$argument"
        case "$displayed_argument" in
            '-H=Authorization: Bearer '*)
                displayed_argument='-H=Authorization: Bearer <redacted>'
                ;;
        esac
        printf '%q ' "$displayed_argument"
    done
    printf '%s\n' "$redirections"
}

printf '验证地址：%s\n' "$WS_URL"
printf '验证模式：%s\n' "$VERIFY_MODE"

if [ "$VERIFY_MODE" = "handshake" ]; then
    # stdin 立即 EOF；-E 让 WebSocket 在握手完成后正常关闭。
    # websocat 返回 0 表示 DNS、TLS、Upgrade 和 Authorization 握手均已通过。
    print_final_command '</dev/null >/dev/null' "$WEBSOCAT_BIN" "${COMMON_ARGS[@]}"
    if "$WEBSOCAT_BIN" "${COMMON_ARGS[@]}" </dev/null >/dev/null; then
        printf 'PASS：WebSocket 鉴权握手成功。\n'
        exit 0
    fi
    die "WebSocket 握手失败；请根据 websocat 输出检查地域、Workspace ID、API Key 和网络"
fi

[ "$VERIFY_MODE" = "full" ] || die "VERIFY_MODE 仅支持 handshake 或 full"

require_value "ASR_MODEL" "$ASR_MODEL"
require_value "AUDIO_FILE" "$AUDIO_FILE"
require_value "AUDIO_FORMAT" "$AUDIO_FORMAT"
require_value "SAMPLE_RATE" "$SAMPLE_RATE"

case "$ASR_MODEL" in
    *[!A-Za-z0-9._-]*) die "ASR_MODEL 只能包含字母、数字、点、下划线和连字符" ;;
esac

case "$AUDIO_FORMAT" in
    pcm|wav|mp3|opus|speex|aac|amr) ;;
    *) die "AUDIO_FORMAT 必须是 pcm、wav、mp3、opus、speex、aac 或 amr" ;;
esac

case "$SAMPLE_RATE" in
    ''|*[!0-9]*) die "SAMPLE_RATE 必须是整数 Hz，例如 16000" ;;
esac

[ "$SAMPLE_RATE" -ge 16000 ] || die "SAMPLE_RATE 必须不小于 16000 Hz"
[ -f "$AUDIO_FILE" ] || die "音频文件不存在：${AUDIO_FILE}"
[ -r "$AUDIO_FILE" ] || die "音频文件不可读：${AUDIO_FILE}"
[ -s "$AUDIO_FILE" ] || die "音频文件为空：${AUDIO_FILE}"

TASK_ID="$(uuidgen | tr '[:upper:]' '[:lower:]')"
RUN_TASK="$(printf '{"header":{"action":"run-task","task_id":"%s","streaming":"duplex"},"payload":{"task_group":"audio","task":"asr","function":"recognition","model":"%s","parameters":{"format":"%s","sample_rate":%s},"input":{}}}' \
    "$TASK_ID" "$ASR_MODEL" "$AUDIO_FORMAT" "$SAMPLE_RATE")"
FINISH_TASK="$(printf '{"header":{"action":"finish-task","task_id":"%s","streaming":"duplex"},"payload":{"input":{}}}' "$TASK_ID")"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dashscope-websocat.XXXXXX")"
INPUT_FIFO="${TMP_DIR}/websocat-input"
OUTPUT_FIFO="${TMP_DIR}/websocat-output"
ERROR_LOG="${TMP_DIR}/websocat-error.log"
EVENT_LOG="${TMP_DIR}/server-events.log"
WEBSOCAT_PID=""
EVENT_READER_PID=""

cleanup() {
    exec 3>&- 2>/dev/null || true
    if [ -n "$EVENT_READER_PID" ] && kill -0 "$EVENT_READER_PID" 2>/dev/null; then
        kill "$EVENT_READER_PID" 2>/dev/null || true
        wait "$EVENT_READER_PID" 2>/dev/null || true
    fi
    if [ -n "$WEBSOCAT_PID" ] && kill -0 "$WEBSOCAT_PID" 2>/dev/null; then
        kill "$WEBSOCAT_PID" 2>/dev/null || true
        wait "$WEBSOCAT_PID" 2>/dev/null || true
    fi
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT INT TERM

mkfifo "$INPUT_FIFO" "$OUTPUT_FIFO"

# -t：默认发文本帧；T 前缀显式标记 JSON 文本帧。
# --base64 + B 前缀：把每行 Base64 解码后作为二进制音频帧发送。
FULL_ARGS=(
    -t
    --base64
    --binary-prefix=B
    --text-prefix=T
    --linemode-strip-newlines
    "${COMMON_ARGS[@]}"
)
printf -v INPUT_FIFO_QUOTED '%q' "$INPUT_FIFO"
printf -v OUTPUT_FIFO_QUOTED '%q' "$OUTPUT_FIFO"
printf -v ERROR_LOG_QUOTED '%q' "$ERROR_LOG"
print_final_command \
    "<${INPUT_FIFO_QUOTED} >${OUTPUT_FIFO_QUOTED} 2>${ERROR_LOG_QUOTED}" \
    "$WEBSOCAT_BIN" "${FULL_ARGS[@]}"

"$WEBSOCAT_BIN" "${FULL_ARGS[@]}" \
    <"$INPUT_FIFO" >"$OUTPUT_FIFO" 2>"$ERROR_LOG" &
WEBSOCAT_PID=$!

# 先打开输入 FIFO 解除 websocat 的读取阻塞。
exec 3>"$INPUT_FIFO"

print_event() {
    local event="$1"
    event="${event#T}"
    printf '服务端：%s\n' "$event"
}

event_log_has() {
    local expected="$1"
    grep -Eq "\"event\"[[:space:]]*:[[:space:]]*\"${expected}\"" "$EVENT_LOG"
}

read_events() {
    local event
    while IFS= read -r event; do
        event="${event#T}"
        printf '%s\n' "$event" >>"$EVENT_LOG"
        print_event "$event"
    done
}

touch "$EVENT_LOG"
read_events <"$OUTPUT_FIFO" &
EVENT_READER_PID=$!

wait_for_event() {
    local expected="$1"
    local timeout_seconds="$2"
    local deadline=$((SECONDS + timeout_seconds))

    while [ "$SECONDS" -lt "$deadline" ]; do
        if event_log_has "$expected"; then
            return 0
        fi
        if event_log_has "task-failed"; then
            return 2
        fi
        if ! kill -0 "$WEBSOCAT_PID" 2>/dev/null; then
            # 给后台读取器一次刷新最后事件的机会。
            sleep 0.1
            if event_log_has "$expected"; then
                return 0
            fi
            printf '%s\n' 'websocat 已提前退出：' >&2
            sed -n '1,120p' "$ERROR_LOG" >&2
            return 3
        fi
        sleep 0.1
    done
    return 4
}

printf 'T%s\n' "$RUN_TASK" >&3
if ! wait_for_event "task-started" "$START_TIMEOUT_SECONDS"; then
    die "未在 ${START_TIMEOUT_SECONDS}s 内收到 task-started，任务启动失败"
fi
printf 'PASS：已收到 task-started，开始发送二进制音频。\n'

split -b "$CHUNK_BYTES" "$AUDIO_FILE" "${TMP_DIR}/audio-chunk-"
for chunk_file in "${TMP_DIR}"/audio-chunk-*; do
    encoded_chunk="$(base64 <"$chunk_file" | tr -d '\r\n')"
    printf 'B%s\n' "$encoded_chunk" >&3
    if event_log_has "task-failed"; then
        die "服务端在接收音频时返回 task-failed"
    fi
    sleep "$CHUNK_INTERVAL_SECONDS"
done

printf 'T%s\n' "$FINISH_TASK" >&3
if ! wait_for_event "task-finished" "$FINISH_TIMEOUT_SECONDS"; then
    die "未在 ${FINISH_TIMEOUT_SECONDS}s 内收到 task-finished，任务未正常结束"
fi

printf 'PASS：收到 task-finished；WebSocket、鉴权、任务协议和音频上传链路均正常。\n'
