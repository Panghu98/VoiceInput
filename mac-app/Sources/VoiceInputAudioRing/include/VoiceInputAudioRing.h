#ifndef VOICE_INPUT_AUDIO_RING_H
#define VOICE_INPUT_AUDIO_RING_H
#include <AudioToolbox/AudioToolbox.h>
#include <stdbool.h>
#include <stdint.h>

typedef struct VICaptureRing VICaptureRing;
typedef enum {
    VICaptureOK = 0,
    VICaptureOverflow = 1,
    VICaptureInvalidBuffer = 2
} VICaptureFailure;

typedef struct {
    uint32_t frames;
    uint64_t hostTime;
    uint64_t callbackHostTime;
} VICapturePacket;

// Construction, consumption and destruction are non-realtime operations.
VICaptureRing *VICaptureRingCreate(uint32_t capacity, uint32_t maxFrames,
                                 uint32_t bufferCount, uint32_t channelsPerBuffer,
                                 uint32_t bytesPerFrame);
void VICaptureRingDestroy(VICaptureRing *ring);
// Sole producer: fixed-size copies and lock-free atomics only; no allocation.
OSStatus VICaptureRingPush(VICaptureRing *ring, const AudioTimeStamp *timestamp,
                          uint32_t frames, const AudioBufferList *buffers);
// Sole consumer: copies the oldest packet into preallocated destination buffers.
bool VICaptureRingPop(VICaptureRing *ring, AudioBufferList *destination,
                      VICapturePacket *packet);
void VICaptureRingClose(VICaptureRing *ring);
bool VICaptureRingProducerIdle(const VICaptureRing *ring);
VICaptureFailure VICaptureRingFailure(const VICaptureRing *ring);
#endif
