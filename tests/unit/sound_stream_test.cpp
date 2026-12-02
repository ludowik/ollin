// UNIT test of the mixing of a stream (src/modules/sound_stream.cpp): what the audio thread does with the ring the script fills —
// when it starts, how it resamples, what it does on an empty queue, how a clear is carried out. The mixer itself needs a device;
// this runs the same function with none. Called by the main of paths_test.cpp, which sums the failures.
#include "modules/sound_internal.h"
#include "check.h"

#include <cmath>
#include <cstdio>
#include <memory>
#include <vector>

// A stream is 128 KB of ring: kept on the heap, as the module keeps its own.
static std::unique_ptr<PcmStream> make(double rate) {
    std::unique_ptr<PcmStream> s(new PcmStream());
    s->rate = rate;
    s->volume.store(1.0);
    s->active.store(true);
    s->gain = 1.0f;   // past the ramp, so the samples come out as written
    return s;
}

static void put(PcmStream& s, const std::vector<float>& v) {
    uint32_t head = s.head.load();
    for (size_t k = 0; k < v.size(); k++)
        s.ring[(head + (uint32_t)k) & (k_stream_capacity - 1)] = v[k];
    s.head.store(head + (uint32_t)v.size());
}

static std::vector<float> ramp(size_t n) {
    std::vector<float> v(n);
    for (size_t i = 0; i < n; i++)
        v[i] = (float)(i + 1) / (float)n;
    return v;
}

static bool near(float a, float b) {
    return std::fabs(a - b) < 1e-5f;
}

static void test_prebuffer() {
    auto s = make(44100.0);
    std::vector<float> out(200, 0.0f);
    put(*s, ramp(1000));   // under the 40 ms (1764 samples) the stream waits for
    stream_mix(*s, out.data(), 100, 44100.0);
    bool silent = true;
    for (float f : out)
        silent = silent && f == 0.0f;
    expect(silent && s->tail.load() == 0, "under the prebuffer nothing is played and nothing is consumed");
    expect(s->underruns.load() == 0, "and waiting is not an underrun");
    put(*s, ramp(1000));
    stream_mix(*s, out.data(), 100, 44100.0);
    expect(s->tail.load() > 0, "once the queue holds enough, playing starts");
}

static void test_same_rate() {
    auto s = make(44100.0);
    std::vector<float> data = ramp(3000);
    put(*s, data);
    std::vector<float> out(2 * 64, 0.0f);
    stream_mix(*s, out.data(), 64, 44100.0);
    expect(out[0] == 0.0f, "the first frame is the silence the stream starts from");
    bool exact = true;
    for (int i = 1; i < 64; i++)
        exact = exact && near(out[i * 2], data[i - 1]) && out[i * 2] == out[i * 2 + 1];
    expect(exact, "at the device's own rate the samples come out as written, one frame late, on both channels");
}

static void test_interpolation() {
    auto s = make(22050.0);
    std::vector<float> data(1000, 0.0f);
    for (size_t i = 0; i < data.size(); i++)
        data[i] = (i % 2) ? 1.0f : 0.0f;   // 0 1 0 1 ...
    put(*s, data);
    std::vector<float> out(2 * 8, 0.0f);
    stream_mix(*s, out.data(), 8, 44100.0);
    // Half the rate: each stream sample lasts two frames, and the one between is the mean of its neighbours.
    expect(near(out[2 * 1], 0.0f) && near(out[2 * 2], 0.0f) && near(out[2 * 3], 0.5f) && near(out[2 * 4], 1.0f) && near(out[2 * 5], 0.5f),
           "a stream at half the device's rate is interpolated linearly");
    expect(s->tail.load() == 4 || s->tail.load() == 5, "and consumes half as many samples as it plays frames");
}

static void test_underrun() {
    auto s = make(44100.0);
    put(*s, ramp(1800));   // just over the prebuffer
    std::vector<float> out(2 * 2000, 0.0f);
    stream_mix(*s, out.data(), 2000, 44100.0);
    expect(s->underruns.load() == 1, "an empty queue while playing counts one underrun");
    expect(near(out[2 * 1990], 0.0f), "and the output is silent after it");
    expect(stream_queued(*s) == 0, "with nothing queued");
    // The last sample queued is played, and the output then glides to zero over one step instead of dropping to it.
    {
        auto g = make(44100.0);
        put(*g, std::vector<float>(1800, 0.8f));
        std::vector<float> o(2 * 1900, 0.0f);
        stream_mix(*g, o.data(), 1900, 44100.0);
        int last = -1;
        for (int i = 0; i < 1900; i++) {
            if (o[i * 2] > 0.79f)
                last = i;
        }
        expect(last == 1800, "every queued sample is played, the last one included");
        expect(o[2 * (last + 1)] == 0.0f && g->underruns.load() == 1, "and the stream is silent after it, with one underrun counted");
    }
    {
        auto g = make(22050.0);   // two device frames per sample: the glide has room to show
        put(*g, std::vector<float>(900, 0.8f));
        std::vector<float> o(2 * 2400, 0.0f);
        stream_mix(*g, o.data(), 2400, 44100.0);
        int last = -1;
        for (int i = 0; i < 2400; i++) {
            if (o[i * 2] > 0.79f)
                last = i;
        }
        expect(last > 0 && o[2 * (last + 1)] > 0.2f && o[2 * (last + 1)] < 0.6f, "the output glides down through the middle, not a step");
    }
    put(*s, ramp(500));
    std::vector<float> more(2 * 100, 0.0f);
    stream_mix(*s, more.data(), 100, 44100.0);
    expect(near(more[0], 0.0f) && s->tail.load() == 1800, "a short refill does not restart it: it waits for the prebuffer again");
}

static void test_clear() {
    auto s = make(44100.0);
    put(*s, ramp(4000));
    std::vector<float> out(2 * 100, 0.0f);
    stream_mix(*s, out.data(), 100, 44100.0);
    uint32_t head = s->head.load();
    s->flush_to.store(head);
    s->flush_id.fetch_add(1);
    expect(stream_queued(*s) == 0, "a clear that has not been carried out yet already reads as empty");
    put(*s, ramp(100));   // written after the clear: it must survive it
    std::fill(out.begin(), out.end(), 0.0f);
    stream_mix(*s, out.data(), 100, 44100.0);
    expect(s->tail.load() == head, "the mixer drops what was queued before the clear, and only that");
    expect(stream_queued(*s) == 100, "what was written after is queued");
    // A clear asked for a position the mixer has already read past must not take the tail back: that would play samples twice.
    uint32_t tail = s->tail.load();
    s->flush_to.store(tail - 50);
    s->flush_id.fetch_add(1);
    stream_mix(*s, out.data(), 10, 44100.0);
    expect((int32_t)(s->tail.load() - tail) >= 0, "a clear never moves the tail backwards");
}

static void test_wrap() {
    auto s = make(44100.0);
    s->head.store(0xFFFFFF00u);
    s->tail.store(0xFFFFFF00u);
    std::vector<float> data = ramp(3000);   // crosses both the end of the ring and the wrap of the 32-bit counter
    put(*s, data);
    expect(stream_queued(*s) == 3000, "the queue length is right across the wrap of the counters");
    std::vector<float> out(2 * 64, 0.0f);
    stream_mix(*s, out.data(), 64, 44100.0);
    bool exact = true;
    for (int i = 1; i < 64; i++)
        exact = exact && near(out[i * 2], data[i - 1]);
    expect(exact, "and the samples are the right ones");
}

static void test_stop_and_pan() {
    auto s = make(44100.0);
    s->pan.store(-1.0);   // all left: the right side is silent
    put(*s, std::vector<float>(3000, 1.0f));
    std::vector<float> out(2 * 64, 0.0f);
    stream_mix(*s, out.data(), 64, 44100.0);
    expect(near(out[2 * 10], 1.0f) && near(out[2 * 10 + 1], 0.0f), "a pan of -1 plays on the left only");
    s->pan.store(1.0);
    std::fill(out.begin(), out.end(), 0.0f);
    stream_mix(*s, out.data(), 64, 44100.0);
    expect(near(out[2 * 10], 0.0f) && near(out[2 * 10 + 1], 1.0f), "and a pan of 1 on the right only");
    s->active.store(false);
    std::vector<float> fade(2 * 4096, 0.0f);
    stream_mix(*s, fade.data(), 4096, 44100.0);
    expect(near(fade[2 * 4095], 0.0f), "a stopped stream fades out");
    expect(s->idle.load() && s->gain == 0.0f, "and is idle once it has: only then may its slot be reused");
    std::vector<float> after(2 * 16, 0.0f);
    stream_mix(*s, after.data(), 16, 44100.0);
    expect(after[0] == 0.0f, "an idle stream adds nothing");
}

static void test_rest() {
    // A stream muted while it plays still comes to rest once stopped: the script's slot would never come back otherwise.
    auto s = make(44100.0);
    s->volume.store(0.0);
    s->gain = 0.0f;
    put(*s, std::vector<float>(3000, 1.0f));
    std::vector<float> out(2 * 64, 0.0f);
    stream_mix(*s, out.data(), 64, 44100.0);
    expect(!s->idle.load(), "a stream that plays at volume 0 is not idle");
    s->active.store(false);
    stream_mix(*s, out.data(), 64, 44100.0);
    expect(s->idle.load(), "stopped at volume 0 it is idle after one block");
    // A gain that is NaN cannot be faded: it counts as silent, and the stream rests all the same.
    auto n = make(44100.0);
    n->gain = std::nanf("");
    n->active.store(false);
    stream_mix(*n, out.data(), 64, 44100.0);
    expect(n->idle.load() && n->gain == 0.0f, "a NaN gain is put back to zero");
    // A clear asked of a stopped stream is carried out too, so that the script reads its queue as empty.
    auto c = make(44100.0);
    put(*c, std::vector<float>(100, 0.5f));
    c->active.store(false);
    c->flush_to.store(c->head.load());
    c->flush_id.fetch_add(1);
    expect(stream_queued(*c) == 0, "a clear waiting reads as empty");
    stream_mix(*c, out.data(), 64, 44100.0);
    expect(c->seen_flush.load() == c->flush_id.load() && c->tail.load() == c->head.load(), "and the mixer carries it out although the stream is stopped");
}

// The output half of the boundary, faked: no device is linked here, so a test sets what the mixer would report.
static bool s_fake_running = false;
static uint64_t s_fake_epoch = 0;
bool sound_output_running() {
    return s_fake_running;
}
uint64_t sound_mix_epoch() {
    return s_fake_epoch;
}

// A slot given back is reusable at once if no block can have seen it, and otherwise once a whole block has gone by.
static void test_retired() {
    s_fake_running = true;
    s_fake_epoch = 5;
    Retired never;
    never.give_back();
    expect(never.clear(), "a slot never played is free at once");
    Retired r;
    r.mark_mixed();
    r.give_back();
    expect(!r.clear(), "a slot a block may have seen waits for a block");
    // Given back twice (free(), then the reset of a program): the second must not forget that a block may have seen it.
    r.give_back();
    expect(!r.clear(), "giving back twice keeps the wait");
    s_fake_epoch = 6;
    expect(r.clear(), "and it is free once a block has gone by");
    s_fake_epoch = 6;
    r.mark_mixed();
    r.give_back();
    s_fake_running = false;
    expect(r.clear(), "with no mixer running nothing waits");
}

int sound_stream_failures() {
    test_retired();
    test_rest();
    test_prebuffer();
    test_same_rate();
    test_interpolation();
    test_underrun();
    test_clear();
    test_wrap();
    test_stop_and_pan();
    return s_failures;
}
