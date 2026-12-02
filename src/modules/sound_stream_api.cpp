#include "audio_module.h"
#include "module_utils.h"
#include "sound_check.h"
#include "sound_internal.h"
#include "sound_module.h"
#include <string>

// The script side of the streams: the Stream class, its factory sound.stream, and the table of slots. The mixing side is sound_stream.cpp
// (free of the VM, so the unit test can link it alone); the voices and buffers are sound_module.cpp.

namespace {

// Streams: samples the script produces as they are played. The same {slot, gen} handle as the other two; what is new is that the
// mixer reads the ring while the script writes it, which is safe only by the protocol described in sound_internal.h.

Value make_stream_handle(int slot) {
    return make_slot_handle(stream_class(), slot, sound_streams()[slot].gen);
}

int stream_slot(const Value& self, const char* fn) {
    uint32_t gen;
    int i = read_slot_handle(self, stream_class(), fn, "a stream", gen);
    if (i < 0 || i >= k_max_streams || sound_streams()[i].gen != gen)
        throw std::runtime_error(std::string(fn) + ": this stream no longer exists");
    return i;
}

// Nobody reads the ring: no output at all, or a stream that is stopped and has faded out.
bool stream_idle(const PcmStream& s) {
    return !sound_output_running() || (!s.active.load(std::memory_order_relaxed) && s.idle.load(std::memory_order_acquire));
}

// A slot the mixer is done with: given back, silent, and — if a block may have seen it — a whole mix block gone by since (a block already
// under way may have read `active` before it was cleared). A slot never started cannot have been seen, so it needs no wait.
int alloc_stream() {
    PcmStream* s = sound_streams();
    int chosen = -1;
    for (int i = 0; i < k_max_streams; i++) {
        if (s[i].used || !stream_idle(s[i]) || !s[i].retired.clear())
            continue;
        if (chosen < 0 || s[i].retired.epoch < s[chosen].retired.epoch)
            chosen = i;
    }
    if (chosen < 0)
        throw std::runtime_error("sound: no stream available (" + std::to_string(k_max_streams) + " at a time)");
    s[chosen].gen++;
    return chosen;
}

int make_stream(const Value* args, int argc, const char* fn) {
    double rate = sound_check_rate(args, argc, 0, fn);
    int slot = alloc_stream();
    PcmStream& s = sound_streams()[slot];
    s.used = true;
    s.started = false;
    s.retired = Retired();
    s.active.store(false, std::memory_order_relaxed);
    s.volume.store(0.5, std::memory_order_relaxed);
    s.pan.store(0.0, std::memory_order_relaxed);
    s.head.store(0, std::memory_order_relaxed);
    s.tail.store(0, std::memory_order_relaxed);
    s.flush_id.store(0, std::memory_order_relaxed);
    s.flush_to.store(0, std::memory_order_relaxed);
    s.seen_flush.store(0, std::memory_order_relaxed);
    s.underruns.store(0, std::memory_order_relaxed);
    s.rate = rate;
    return slot;
}

// Stream(rate): the constructor, the same as sound.stream.
int stream_init(CallCtx& ctx) {
    adopt_slot_handle(ctx.args[0], make_stream_handle(make_stream(ctx.args + 1, ctx.argc - 1, "Stream")));
    return ctx.ret(Value{});
}

int stream_start(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.start");
    sound_request_output();
    sound_streams()[i].started = true;
    sound_streams()[i].active.store(true, std::memory_order_release);
    return ctx.ret(ctx.args[0]);
}

int stream_stop(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.stop");
    sound_streams()[i].active.store(false, std::memory_order_release);
    return ctx.ret(ctx.args[0]);
}

int stream_is_playing(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.isPlaying");
    return ctx.ret(Value::make_bool(sound_streams()[i].active.load(std::memory_order_relaxed)));
}

// write(samples) queues an array of numbers in [-1;1] (beyond is clamped) and returns how many were taken: a full queue takes what
// fits and drops the rest, so a script that produces faster than the device plays loses sound instead of growing without bound.
int stream_write(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.write");
    if (ctx.argc < 2 || !ctx.args[1].is_array())
        throw std::runtime_error("sound.write: expected an array of samples");
    PcmStream& s = sound_streams()[i];
    const std::vector<Value>& items = ctx.args[1].aptr->items;
    // Every item is checked, whether or not it fits: a mistake must not depend on how full the queue is.
    for (size_t k = 0; k < items.size(); k++) {
        if (!items[k].is_number())
            throw std::runtime_error("sound.write: sample " + std::to_string(k + 1) + " is not a number");
    }
    // The room is counted from the tail as it stands, not from a clear still waiting for the mixer: until the mixer carries it out,
    // the slots it will drop may be under its read, and writing over them would be a race.
    uint32_t head = s.head.load(std::memory_order_relaxed);
    uint32_t queued = head - s.tail.load(std::memory_order_acquire);
    size_t room = queued >= k_stream_capacity ? 0 : k_stream_capacity - queued;
    size_t n = items.size() < room ? items.size() : room;
    for (size_t k = 0; k < n; k++) {
        double v = sound_clamp_sample(items[k].as_num());
        s.ring[(head + (uint32_t)k) & (k_stream_capacity - 1)] = (float)v;
    }
    s.head.store(head + (uint32_t)n, std::memory_order_release);
    return ctx.ret(Value((int64_t)n));
}

int stream_queued_count(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.queued");
    return ctx.ret(Value((int64_t)stream_queued(sound_streams()[i])));
}

int stream_capacity(CallCtx& ctx) {
    stream_slot(ctx.args[0], "sound.capacity");
    return ctx.ret(Value((int64_t)k_stream_capacity));
}

int stream_rate(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.rate");
    return ctx.ret(Value(sound_streams()[i].rate));
}

int stream_underruns(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.underruns");
    return ctx.ret(Value((int64_t)sound_streams()[i].underruns.load(std::memory_order_relaxed)));
}

// The queue is the mixer's to move, so with a mixer running a clear is a request it carries out at its next block; nobody reading,
// it is done here.
int stream_clear(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.clear");
    PcmStream& s = sound_streams()[i];
    uint32_t head = s.head.load(std::memory_order_relaxed);
    if (stream_idle(s)) {
        s.tail.store(head, std::memory_order_release);
    } else {
        s.flush_to.store(head, std::memory_order_relaxed);
        s.flush_id.fetch_add(1, std::memory_order_release);
    }
    return ctx.ret(ctx.args[0]);
}

int stream_volume(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.volume");
    return sound_unit_accessor(ctx, sound_streams()[i].volume, "sound.volume", "volume", 0.0);
}

int stream_pan(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.pan");
    return sound_unit_accessor(ctx, sound_streams()[i].pan, "sound.pan", "pan", -1.0);
}

// A stream given back: stopped now, its slot free again once it has faded out and, if a block may have seen it, a block has gone by. The
// same for free() and for the reset of a program, which is why it lives in one place.
void retire_stream(PcmStream& s) {
    s.active.store(false, std::memory_order_release);
    s.used = false;
    s.gen++;
    s.retired.give_back(s.started);
    s.started = false;
}

// free() gives the slot back; the stream fades out first, and the slot is only reused once it is silent (alloc_stream).
int stream_free(CallCtx& ctx) {
    int i = stream_slot(ctx.args[0], "sound.free");
    retire_stream(sound_streams()[i]);
    return ctx.ret(Value{});
}

Value make_stream_class() {
    return MapBuilder(Value::make_class("Stream"))
        .fn("init", stream_init)
        .fn("start", stream_start)
        .fn("stop", stream_stop)
        .fn("isPlaying", stream_is_playing)
        .fn("write", stream_write)
        .fn("queued", stream_queued_count)
        .fn("capacity", stream_capacity)
        .fn("rate", stream_rate)
        .fn("underruns", stream_underruns)
        .fn("clear", stream_clear)
        .fn("volume", stream_volume)
        .fn("pan", stream_pan)
        .fn("free", stream_free)
        .done();
}

} // namespace

Value stream_class() {
    static Value cls = make_stream_class();
    return cls;
}

int sound_stream_factory(CallCtx& ctx) {
    return ctx.ret(make_stream_handle(make_stream(ctx.args, ctx.argc, "sound.stream")));
}

// The stream table lives HERE, in a file compiled everywhere: the mixer reaches it only through sound_streams().
PcmStream* sound_streams() {
    static PcmStream table[k_max_streams];
    return table;
}

// Reset when a program starts: no stream of the previous program may go on playing.
void sound_stream_reset() {
    PcmStream* st = sound_streams();
    for (int i = 0; i < k_max_streams; i++)
        retire_stream(st[i]);
}
