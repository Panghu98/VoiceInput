#include "VoiceInputAudioRing.h"
#include <mach/mach_time.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>

struct VICaptureRing {
    uint32_t capacity, maxFrames, bufferCount, channelsPerBuffer, bytesPerFrame;
    size_t bufferBytes, slotBytes;
    uint8_t *samples;
    VICapturePacket *packets;
    _Atomic(uint64_t) written, read;
    _Atomic(unsigned) inFlight, failure;
    _Atomic(bool) accepting;
};

VICaptureRing *VICaptureRingCreate(uint32_t capacity, uint32_t maxFrames,
                                 uint32_t bufferCount, uint32_t channelsPerBuffer,
                                 uint32_t bytesPerFrame) {
    if (!capacity || !maxFrames || !bufferCount || !channelsPerBuffer || !bytesPerFrame) return NULL;
    size_t bufferBytes = (size_t)maxFrames * bytesPerFrame;
    if (bufferBytes > UINT32_MAX || bufferCount > SIZE_MAX / bufferBytes) return NULL;
    size_t slotBytes = bufferBytes * bufferCount;
    if (capacity > SIZE_MAX / slotBytes) return NULL;
    VICaptureRing *ring = calloc(1, sizeof(*ring));
    if (!ring) return NULL;
    atomic_init(&ring->written, 0);
    atomic_init(&ring->read, 0);
    atomic_init(&ring->inFlight, 0);
    atomic_init(&ring->failure, VICaptureOK);
    atomic_init(&ring->accepting, true);
    // Refuse any platform on which these operations could use hidden locks.
    if (!atomic_is_lock_free(&ring->written) || !atomic_is_lock_free(&ring->read) ||
        !atomic_is_lock_free(&ring->inFlight) || !atomic_is_lock_free(&ring->failure) ||
        !atomic_is_lock_free(&ring->accepting)) { free(ring); return NULL; }
    ring->samples = calloc(capacity, slotBytes);
    ring->packets = calloc(capacity, sizeof(VICapturePacket));
    if (!ring->samples || !ring->packets) { VICaptureRingDestroy(ring); return NULL; }
    ring->capacity = capacity; ring->maxFrames = maxFrames;
    ring->bufferCount = bufferCount; ring->channelsPerBuffer = channelsPerBuffer;
    ring->bytesPerFrame = bytesPerFrame; ring->bufferBytes = bufferBytes;
    ring->slotBytes = slotBytes;
    // Touch sample pages now, never lazily fault them on the audio callback.
    for (size_t index = 0; index < capacity * slotBytes; index += 4096)
        ((volatile uint8_t *)ring->samples)[index] = 0;
    return ring;
}

void VICaptureRingDestroy(VICaptureRing *ring) {
    if (!ring) return;
    free(ring->samples); free(ring->packets); free(ring);
}

static OSStatus fail(VICaptureRing *ring, VICaptureFailure reason) {
    unsigned expected = VICaptureOK;
    atomic_compare_exchange_strong_explicit(&ring->failure, &expected, reason,
                                            memory_order_relaxed, memory_order_relaxed);
    atomic_store_explicit(&ring->accepting, false, memory_order_release);
    return kAudio_ParamError;
}

OSStatus VICaptureRingPush(VICaptureRing *ring, const AudioTimeStamp *timestamp,
                          uint32_t frames, const AudioBufferList *buffers) {
    atomic_fetch_add_explicit(&ring->inFlight, 1, memory_order_acquire);
    OSStatus result = noErr;
    if (!atomic_load_explicit(&ring->accepting, memory_order_acquire) || frames == 0) goto done;
    if (frames > ring->maxFrames || buffers->mNumberBuffers != ring->bufferCount) {
        result = fail(ring, VICaptureInvalidBuffer); goto done;
    }
    uint32_t bytes = frames * ring->bytesPerFrame;
    for (uint32_t index = 0; index < ring->bufferCount; ++index) {
        const AudioBuffer *buffer = &buffers->mBuffers[index];
        if (!buffer->mData || buffer->mDataByteSize < bytes ||
            buffer->mNumberChannels != ring->channelsPerBuffer) {
            result = fail(ring, VICaptureInvalidBuffer); goto done;
        }
    }
    uint64_t written = atomic_load_explicit(&ring->written, memory_order_relaxed);
    uint64_t read = atomic_load_explicit(&ring->read, memory_order_acquire);
    if (written - read >= ring->capacity) { result = fail(ring, VICaptureOverflow); goto done; }
    size_t slot = written % ring->capacity;
    for (uint32_t index = 0; index < ring->bufferCount; ++index)
        memcpy(ring->samples + slot * ring->slotBytes + index * ring->bufferBytes,
               buffers->mBuffers[index].mData, bytes);
    ring->packets[slot] = (VICapturePacket) {
        .frames = frames,
        .hostTime = (timestamp->mFlags & kAudioTimeStampHostTimeValid) ? timestamp->mHostTime : 0,
        .callbackHostTime = mach_absolute_time()
    };
    atomic_store_explicit(&ring->written, written + 1, memory_order_release);
done:
    atomic_fetch_sub_explicit(&ring->inFlight, 1, memory_order_release);
    return result;
}

bool VICaptureRingPop(VICaptureRing *ring, AudioBufferList *destination, VICapturePacket *packet) {
    uint64_t read = atomic_load_explicit(&ring->read, memory_order_relaxed);
    if (read == atomic_load_explicit(&ring->written, memory_order_acquire)) return false;
    size_t slot = read % ring->capacity;
    uint32_t bytes = ring->packets[slot].frames * ring->bytesPerFrame;
    if (destination->mNumberBuffers != ring->bufferCount) return false;
    for (uint32_t index = 0; index < ring->bufferCount; ++index)
        if (!destination->mBuffers[index].mData || destination->mBuffers[index].mDataByteSize < bytes) return false;
    for (uint32_t index = 0; index < ring->bufferCount; ++index) {
        memcpy(destination->mBuffers[index].mData,
               ring->samples + slot * ring->slotBytes + index * ring->bufferBytes, bytes);
        destination->mBuffers[index].mDataByteSize = bytes;
    }
    *packet = ring->packets[slot];
    atomic_store_explicit(&ring->read, read + 1, memory_order_release);
    return true;
}

void VICaptureRingClose(VICaptureRing *ring) {
    atomic_store_explicit(&ring->accepting, false, memory_order_release);
}
bool VICaptureRingProducerIdle(const VICaptureRing *ring) {
    return atomic_load_explicit(&ring->inFlight, memory_order_acquire) == 0;
}
VICaptureFailure VICaptureRingFailure(const VICaptureRing *ring) {
    return atomic_load_explicit(&ring->failure, memory_order_acquire);
}
