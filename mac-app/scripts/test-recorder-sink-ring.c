#include "VoiceInputAudioRing.h"
#include <assert.h>
#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { UInt32 count; AudioBuffer buffers[2]; } StereoList;
static AudioTimeStamp timestamp;
static StereoList make_buffers(uint32_t *left, uint32_t *right, uint32_t frames) {
    StereoList result = {2, {{1, frames * 4, left}, {1, frames * 4, right}}};
    return result;
}
static void basic(void) {
    uint32_t left[20], right[20], outLeft[20], outRight[20];
    StereoList source = make_buffers(left, right, 20), destination = make_buffers(outLeft, outRight, 20);
    VICapturePacket packet;
    VICaptureRing *ring = VICaptureRingCreate(3, 20, 2, 1, 4);
    assert(ring && !VICaptureRingPop(ring, (AudioBufferList *)&destination, &packet));
    for (uint32_t iteration = 0; iteration < 20000; ++iteration) {
        for (uint32_t index = 0; index < 20; ++index) { left[index] = iteration; right[index] = iteration + 1; }
        assert(VICaptureRingPush(ring, &timestamp, 20, (AudioBufferList *)&source) == noErr);
        assert(VICaptureRingPop(ring, (AudioBufferList *)&destination, &packet));
        assert(packet.frames == 20);
        assert(memcmp(left, outLeft, sizeof(left)) == 0 && memcmp(right, outRight, sizeof(right)) == 0);
    }
    assert(VICaptureRingFailure(ring) == VICaptureOK);
    VICaptureRingClose(ring);
    assert(VICaptureRingProducerIdle(ring));
    VICaptureRingDestroy(ring);
    puts("PASS RING-001 empty and 20000 wraps preserve every stereo sample");
}
static void boundaries(void) {
    uint32_t sourceData[20] = {0}, outputData[20] = {0};
    AudioBufferList source = {1, {{1, sizeof(sourceData), sourceData}}};
    AudioBufferList output = {1, {{1, sizeof(outputData), outputData}}};
    VICapturePacket packet;
    VICaptureRing *ring = VICaptureRingCreate(2, 20, 1, 1, 4);
    assert(VICaptureRingPush(ring, &timestamp, 20, &source) == noErr);
    assert(VICaptureRingPush(ring, &timestamp, 20, &source) == noErr);
    assert(VICaptureRingPush(ring, &timestamp, 20, &source) != noErr);
    assert(VICaptureRingFailure(ring) == VICaptureOverflow);
    assert(VICaptureRingPop(ring, &output, &packet));
    assert(VICaptureRingPop(ring, &output, &packet));
    assert(!VICaptureRingPop(ring, &output, &packet));
    VICaptureRingDestroy(ring);
    ring = VICaptureRingCreate(2, 20, 1, 1, 4);
    assert(VICaptureRingPush(ring, &timestamp, 21, &source) != noErr);
    assert(VICaptureRingFailure(ring) == VICaptureInvalidBuffer);
    VICaptureRingDestroy(ring);
    ring = VICaptureRingCreate(2, 20, 1, 1, 4);
    VICaptureRingClose(ring);
    assert(VICaptureRingPush(ring, &timestamp, 20, &source) == noErr);
    assert(!VICaptureRingPop(ring, &output, &packet));
    assert(VICaptureRingFailure(ring) == VICaptureOK);
    VICaptureRingDestroy(ring);
    puts("PASS RING-002 overflow/oversized input fail; closed input rejects late frames");
}

typedef struct {
    VICaptureRing *ring;
    _Atomic(uint32_t) consumed;
    _Atomic(bool) producerDone;
} Stress;
static void *producer(void *context) {
    Stress *stress = context;
    uint32_t samples[8];
    AudioBufferList source = {1, {{1, sizeof(samples), samples}}};
    for (uint32_t packet = 0; packet < 100000; ++packet) {
        while (packet - atomic_load_explicit(&stress->consumed, memory_order_acquire) >= 63) sched_yield();
        for (uint32_t index = 0; index < 8; ++index) samples[index] = packet * 8 + index;
        assert(VICaptureRingPush(stress->ring, &timestamp, 8, &source) == noErr);
    }
    VICaptureRingClose(stress->ring);
    atomic_store_explicit(&stress->producerDone, true, memory_order_release);
    return NULL;
}
static void threaded(void) {
    Stress stress = {.ring = VICaptureRingCreate(64, 8, 1, 1, 4)};
    atomic_init(&stress.consumed, 0);
    atomic_init(&stress.producerDone, false);
    pthread_t worker;
    assert(pthread_create(&worker, NULL, producer, &stress) == 0);
    uint32_t samples[8], consumed = 0;
    AudioBufferList destination = {1, {{1, sizeof(samples), samples}}};
    VICapturePacket packet;
    while (consumed < 100000) {
        if (VICaptureRingPop(stress.ring, &destination, &packet)) {
            assert(packet.frames == 8);
            for (uint32_t index = 0; index < 8; ++index) assert(samples[index] == consumed * 8 + index);
            ++consumed;
            atomic_store_explicit(&stress.consumed, consumed, memory_order_release);
        } else { sched_yield(); }
    }
    assert(pthread_join(worker, NULL) == 0);
    assert(atomic_load_explicit(&stress.producerDone, memory_order_acquire));
    assert(VICaptureRingProducerIdle(stress.ring));
    assert(!VICaptureRingPop(stress.ring, &destination, &packet));
    assert(VICaptureRingFailure(stress.ring) == VICaptureOK);
    VICaptureRingDestroy(stress.ring);
    puts("PASS RING-003 simultaneous producer/consumer preserve 800000 ordered samples");
}
int main(void) {
    basic(); boundaries(); threaded();
    puts("3/3 passed; preallocated synthetic memory only");
    return 0;
}
