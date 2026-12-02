#include "sound_internal.h"

// The mixing side of a stream (see PcmStream in sound_internal.h). Compiled everywhere and free of any device, raylib, or VM
// call: it runs on the audio thread under the same deadline as the rest of the mixer, and the unit test runs it with none.

namespace {

// Gain ramp, in seconds: starting or stopping a stream at once would click, as for a voice.
constexpr double k_stream_ramp = 0.005;

// The queue must hold this much before playing starts, in seconds of the stream's own samples. It is the latency the stream pays
// for riding out a frame that comes late.
constexpr double k_prebuffer_seconds = 0.04;

inline uint32_t distance(uint32_t from, uint32_t to) {
    return to - from;   // positions only ever grow; the difference is right across the wrap of the counter
}

} // namespace

uint32_t stream_queued(const PcmStream& s) {
    if (s.seen_flush.load(std::memory_order_acquire) != s.flush_id.load(std::memory_order_acquire))
        return 0;
    return distance(s.tail.load(std::memory_order_acquire), s.head.load(std::memory_order_acquire));
}

void stream_mix(PcmStream& s, float* out, unsigned int frames, double device_rate) {
    bool active = s.active.load(std::memory_order_acquire);
    if (!active && s.gain <= 0.0f)
        return;
    s.idle.store(false, std::memory_order_relaxed);
    // A clear: drop what was queued up to the position the script asked for, and wait to fill up again.
    uint32_t flush = s.flush_id.load(std::memory_order_acquire);
    if (flush != s.seen_flush.load(std::memory_order_relaxed)) {
        uint32_t to = s.flush_to.load(std::memory_order_relaxed);
        uint32_t tail = s.tail.load(std::memory_order_relaxed);
        if ((int32_t)distance(tail, to) > 0)
            s.tail.store(to, std::memory_order_release);
        s.buffering = true;
        s.prev = 0.0f;
        s.cur = 0.0f;
        s.frac = 0.0;
        s.seen_flush.store(flush, std::memory_order_release);   // after the tail moved: the script then reads an empty queue
    }
    float volume = (float)s.volume.load(std::memory_order_relaxed);
    float pan = (float)s.pan.load(std::memory_order_relaxed);
    float g_left = pan > 0.0f ? 1.0f - pan : 1.0f;
    float g_right = pan < 0.0f ? 1.0f + pan : 1.0f;
    float target = active ? volume : 0.0f;
    const float ramp = (float)(1.0 / (device_rate * k_stream_ramp));
    const double step = s.rate / device_rate;
    uint32_t prebuffer = (uint32_t)(s.rate * k_prebuffer_seconds);
    if (prebuffer > k_stream_capacity / 2)
        prebuffer = k_stream_capacity / 2;
    uint32_t tail = s.tail.load(std::memory_order_relaxed);
    uint32_t head = s.head.load(std::memory_order_acquire);
    for (unsigned int i = 0; i < frames; i++) {
        s.gain += (target - s.gain) * ramp;
        if (s.buffering) {
            if (distance(tail, head) < prebuffer) {
                // Still waiting: the head may have moved since the block began.
                head = s.head.load(std::memory_order_acquire);
                if (distance(tail, head) < prebuffer)
                    continue;
            }
            // Playing starts from silence towards the first sample, not from a stale value.
            s.buffering = false;
            s.prev = 0.0f;
            s.cur = s.ring[tail & (k_stream_capacity - 1)];
            tail++;
            s.frac = 0.0;
        }
        float v = (s.prev + (s.cur - s.prev) * (float)s.frac) * s.gain;
        out[i * 2] += v * g_left;
        out[i * 2 + 1] += v * g_right;
        s.frac += step;
        while (s.frac >= 1.0) {
            s.frac -= 1.0;
            s.prev = s.cur;
            if (tail == head) {
                head = s.head.load(std::memory_order_acquire);
                if (tail == head) {
                    // Empty: the output glides to zero over what is left of this step, and the stream waits for the queue to fill.
                    s.cur = 0.0f;
                    s.buffering = true;
                    s.underruns.fetch_add(1, std::memory_order_relaxed);
                    break;
                }
            }
            s.cur = s.ring[tail & (k_stream_capacity - 1)];
            tail++;
        }
    }
    s.tail.store(tail, std::memory_order_release);
    // Stopped and silent: nothing of the stream is left in the mixer, so its private state is put back to what a new stream expects.
    if (!active && s.gain < 0.0001f) {
        s.gain = 0.0f;
        s.buffering = true;
        s.prev = 0.0f;
        s.cur = 0.0f;
        s.frac = 0.0;
        s.idle.store(true, std::memory_order_release);
    }
}
