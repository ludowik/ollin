#include "image_module.h"
#include "graphics3d_internal.h"
#include "../paths.h"
#include "../vm.h"
#include "modules/module_utils.h"
#include "platform/texture.h"
#include "platform/window.h"
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iterator>
#include <memory>
#include <raylib.h>
#include <rlgl.h>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>
#ifdef __EMSCRIPTEN__
#include <cstdlib>
#include <emscripten.h>
#endif

// Destination rectangle for the current anchoring. The offset applies to the DESTINATION size
// (dw/dh, already resolved): centring an image drawn at 200x200 shifts it by 100, whatever the
// source size.
static Rectangle sprite_dest(float x, float y, float dw, float dh) {
    if (gfx_ctx.style.sprite_mode == SPRITE_CENTER) {
        x -= dw * 0.5f;
        y -= dh * 0.5f;
    }
    return {x, y, dw, dh};
}


struct TexHandle {
    int id = 0;
    bool is_render = false;
    bool pixels_open = false;
    bool gpu_dirty = false;   // the GPU was drawn into (beginDraw), so the CPU is resynced on the next pixel access
    // The texture's rows are in OpenGL bottom-up order, which is the case only for content written
    // by RENDERING into the framebuffer. A texture filled by UpdateTexture from the CPU shadow —
    // image.create + setPixel, image.fromPattern — is already top-down, and flipping it on draw
    // turned every pattern upside down.
    bool gpu_flipped = false;
    bool mipmapped = false;   // image.filter(img, "mipmap"): the mipmaps are redone whenever the pixels are uploaded
    GpuTexture tex;
    RenderTexture2D rtt = {};
    Picture cpu;   // empty until the pixels are asked for
    // The texture this handle draws with: the render target's when there is one. Written out by
    // hand at five sites, which is exactly one place too many for a choice this easy to get wrong.
    GpuTexture gpu_tex() const {
        const Texture2D& t = rtt.texture;
        return is_render ? GpuTexture{t.id, t.width, t.height, t.format} : tex;
    }
    unsigned int gl_id() const {
        return gpu_tex().id;
    }
};

static std::unordered_map<int, std::unique_ptr<TexHandle>> s_images;
static int s_next_id = 1;

unsigned int image_gl_texid(int id) {
    auto it = s_images.find(id);
    if (it == s_images.end())
        return 0;
    return it->second->gl_id();
}

bool image_gl_flipped(unsigned int gl_texid) {
    if (gl_texid == 0)
        return false;
    for (auto& kv : s_images) {
        const TexHandle& h = *kv.second;
        if (h.gl_id() == gl_texid)
            return h.gpu_flipped;
    }
    return false; // not one of ours: a model's texture, or the white 1x1
}

// preloaded bytes: name → (bytes, ext with dot e.g. ".png")
static std::unordered_map<std::string, std::pair<std::vector<uint8_t>, std::string>> s_preloaded;


static std::vector<uint8_t> b64decode(const std::string& s);
// Public wrapper (declared in image_module.h), reused for other resources.
std::vector<uint8_t> image_b64_decode(const std::string& b64) {
    return b64decode(b64);
}

static std::vector<uint8_t> b64decode(const std::string& s) {
    static const int8_t T[256] = {
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 0-15
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 16-31
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, 62, -1, -1, -1, 63, // 32-47 (+/)
        52, 53, 54, 55, 56, 57, 58, 59, 60, 61, -1, -1, -1, -1, -1, -1, // 48-63 (0-9)
        -1, 0,  1,  2,  3,  4,  5,  6,  7,  8,  9,  10, 11, 12, 13, 14, // 64-79 (A-O)
        15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, -1, -1, -1, -1, -1, // 80-95 (P-Z)
        -1, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, // 96-111 (a-o)
        41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, -1, -1, -1, -1, -1, // 112-127 (p-z)
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 128-143
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 144-159
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 160-175
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 176-191
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 192-207
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 208-223
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 224-239
        -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, // 240-255
    };
    std::vector<uint8_t> out;
    out.reserve(s.size() * 3 / 4);
    int bits = 0, val = 0;
    for (unsigned char c : s) {
        int8_t d = T[c];
        if (d < 0)
            continue;
        val = (val << 6) | d;
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            out.push_back((uint8_t)((val >> bits) & 0xFF));
            val &= (1 << bits) - 1;
        }
    }
    return out;
}

std::string image_b64_encode(const uint8_t* data, size_t len) {
    static const char* T = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string out;
    out.reserve((len + 2) / 3 * 4);
    for (size_t i = 0; i < len; i += 3) {
        uint32_t n = (uint32_t)data[i] << 16;
        size_t rest = len - i;
        if (rest > 1)
            n |= (uint32_t)data[i + 1] << 8;
        if (rest > 2)
            n |= (uint32_t)data[i + 2];
        out.push_back(T[(n >> 18) & 63]);
        out.push_back(T[(n >> 12) & 63]);
        out.push_back(rest > 1 ? T[(n >> 6) & 63] : '=');
        out.push_back(rest > 2 ? T[n & 63] : '=');
    }
    return out;
}


void image_preload(const std::string& name, const std::vector<uint8_t>& bytes, const std::string& ext) {
    s_preloaded[name] = {bytes, ext};
}

void image_preload_b64(const std::string& name, const std::string& b64, const std::string& ext) {
    std::string dot_ext = (!ext.empty() && ext[0] == '.') ? ext : ("." + ext);
    image_preload(name, b64decode(b64), dot_ext);
}

void image_preload_reset() {
    s_preloaded.clear();
}

// Making, freeing and, on an OpenGL ES context (the browser, the handhelds), reading back a texture go through a
// framebuffer of raylib's own, which leaves the default one bound: inside draw() or an image.beginDraw, everything
// drawn afterwards would be lost. This binds the target again when it goes out of scope.
struct KeepTarget {
    unsigned int bound = rlGetActiveFramebuffer();
    ~KeepTarget() {
        rlEnableFramebuffer(bound);
    }
};

// The batch goes first: what was drawn with the texture still waits for it.
static void unload_handle(TexHandle& h) {
    rlDrawRenderBatchActive();
    if (h.is_render) {
        KeepTarget target;
        UnloadRenderTexture(h.rtt);
    } else {
        texture_free(h.tex);
    }
}

void image_reset() {
    bool gl = window_is_open();
    for (auto& [id, h] : s_images) {
        if (gl)   // else the GPU side went with the window
            unload_handle(*h);
    }
    s_images.clear();
    s_next_id = 1;
}


static Value make_handle(int id, int w, int h, TexHandle* ptr) {
    static const Value K_ID(std::string("id")), K_WIDTH(std::string("width")), K_HEIGHT(std::string("height"));
    Value m = Value::make_map();
    m.mptr->userdata = ptr;
    m.map_set(K_ID, Value((int64_t)id));   // required by gfx.sprite
    m.map_set(K_WIDTH, Value((int64_t)w));
    m.map_set(K_HEIGHT, Value((int64_t)h));
    return m;
}

static TexHandle& handle_ptr(const Value& v, const char* fn) {
    if (!v.is_map() || !v.mptr->userdata)
        throw std::runtime_error(std::string(fn) + ": expected image handle");
    return *(TexHandle*)v.mptr->userdata;
}

static Rgba to_color(const Value& v) {
    static const Value K_R(std::string("r")), K_G(std::string("g")), K_B(std::string("b")), K_A(std::string("a"));
    if (!v.is_map())
        throw std::runtime_error("image: expected Color object");
    auto gc = [&](const Value& k, double def) -> uint8_t {
        Value f = v.map_get(k);
        return f.is_number() ? (uint8_t)(f.as_num() * 255.0 + 0.5) : (uint8_t)(def * 255.0);
    };
    return {gc(K_R, 1), gc(K_G, 1), gc(K_B, 1), gc(K_A, 1)};
}

static bool is_drawn_into(const TexHandle& h) {
    return h.is_render && gfx_is_drawn_into(h.rtt);
}

// Pixels written meanwhile would land upside down under the drawing, or cover it.
static void refuse_drawn_into(const TexHandle& h, const char* fn) {
    if (is_drawn_into(h))
        throw std::runtime_error(std::string(fn) + ": the image is being drawn into, call image.endDraw first");
}

static void pixels_open(TexHandle& h) {
    if (h.pixels_open)
        return;
    if (h.is_render) {
        if (h.gpu_dirty) {
            Picture fresh = texture_pixels(h.gpu_tex());
            if (!fresh.empty()) {
                if (h.gpu_flipped)
                    fresh.flip_rows();   // read back in GL order, stored top-down
                h.cpu = std::move(fresh);
            }
            h.gpu_dirty = false;
        }
    } else if (h.cpu.empty()) {
        // A loaded image (image.load): its real pixels, otherwise getPixel returns transparent and endPixels erases the
        // image.
        h.cpu = texture_pixels(h.tex);
        if (h.cpu.empty())
            throw std::runtime_error("image: pixel access failed (texture not readable)");
    }
    h.pixels_open = true;
}

// The ONLY place pixels written by the CPU reach the texture. `bottom_up` stores the rows the way rendering does, for a
// target about to be drawn into: the pixels would end up upside down under the drawing otherwise.
static void upload_cpu(TexHandle& h, bool bottom_up = false) {
    if (bottom_up) {
        Picture rows = h.cpu;
        rows.flip_rows();
        texture_update(h.gpu_tex(), rows);
    } else {
        texture_update(h.gpu_tex(), h.cpu);
    }
    if (h.mipmapped)
        texture_sampling(h.gpu_tex(), Sampling::MIPMAP);   // the smaller levels would keep showing the old pixels
    h.gpu_flipped = bottom_up;
}

static void pixels_close(TexHandle& h) {
    if (!h.pixels_open)
        return;
    upload_cpu(h);
    h.pixels_open = false;
}

static GpuTexture load_from_memory(const std::vector<uint8_t>& bytes, const std::string& ext) {
    const GpuTexture texture = texture_read(bytes, ext);
    if (texture.id == 0)
        throw std::runtime_error("image: failed to decode image (ext: " + ext + ")");
    return texture;
}

// Extension, dot included, taken from the path; ".png" by default.
static std::string ext_of(const std::string& path) {
    auto dot = path.find_last_of('.');
    return dot == std::string::npos ? std::string(".png") : path.substr(dot);
}

#ifdef __EMSCRIPTEN__
// Fetches a served, same-origin resource SYNCHRONOUSLY, to keep image.load() synchronous. A
// synchronous XHR on the main thread does not allow responseType 'arraybuffer', so responseText is
// read as binary through x-user-defined.
static std::vector<uint8_t> file_bytes(const std::string& url) {
    int len = 0;
    char* data = (char*)EM_ASM_INT(
        {
            try {
                var u = UTF8ToString($0);
                var xhr = new XMLHttpRequest();
                xhr.open('GET', u, false);
                xhr.overrideMimeType('text/plain; charset=x-user-defined');
                xhr.send(null);
                if (xhr.status !== 200 && xhr.status !== 0)
                    return 0;
                var s = xhr.responseText;
                var n = s.length;
                var ptr = _malloc(n);
                for (var i = 0; i < n; i++)
                    HEAPU8[ptr + i] = s.charCodeAt(i) & 0xff;
                HEAP32[$1 >> 2] = n;
                return ptr;
            } catch (e) {
                return 0;
            }
        },
        url.c_str(), &len);
    std::vector<uint8_t> out;
    if (data && len > 0) {
        out.assign((uint8_t*)data, (uint8_t*)data + len);
        free(data);
    }
    return out;
}
#else
static std::vector<uint8_t> file_bytes(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    return std::vector<uint8_t>(std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>());
}
#endif


static int img_load(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_string())
        throw std::runtime_error("image.load: expected path string");
    const std::string& path = args[0].as_string();

    TexHandle h;
    auto it = s_preloaded.find(path);
    if (it != s_preloaded.end()) {
        h.tex = load_from_memory(it->second.first, it->second.second);
    } else {
        // Nothing was uploaded: the file is searched where asset_candidates says — beside the
        // program first, then the name as written.
        for (const std::string& cand : asset_candidates(path)) {
            const std::vector<uint8_t> bytes = file_bytes(cand);
            if (!bytes.empty())
                h.tex = load_from_memory(bytes, ext_of(path));
            if (h.tex.id != 0)
                break;
        }
        if (h.tex.id == 0)
            throw std::runtime_error("image.load: cannot open '" + path + "'");
    }
    h.is_render = false;
    int id = s_next_id++;
    h.id = id;
    int w = h.tex.width, hh = h.tex.height;
    auto uptr = std::make_unique<TexHandle>(std::move(h));
    TexHandle* ptr = uptr.get();
    s_images[id] = std::move(uptr);
    return ctx.ret(make_handle(id, w, hh, ptr));
}


static int img_load_data(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 2 || !args[0].is_string() || !args[1].is_string())
        throw std::runtime_error("image.loadData: expected format string and base64 string");
    std::string ext = args[0].as_string();
    if (ext[0] != '.')
        ext = "." + ext;
    auto bytes = b64decode(args[1].as_string());
    if (bytes.empty())
        throw std::runtime_error("image.loadData: empty or invalid base64 data");

    TexHandle h;
    h.tex = load_from_memory(bytes, ext);
    h.is_render = false;
    int id = s_next_id++;
    h.id = id;
    int w = h.tex.width, hh = h.tex.height;
    auto uptr = std::make_unique<TexHandle>(std::move(h));
    TexHandle* ptr = uptr.get();
    s_images[id] = std::move(uptr);
    return ctx.ret(make_handle(id, w, hh, ptr));
}


// A render-texture handle, registered and ready: image.create and image.fromPattern both go through
// here. Written twice, the pair drifted — the orientation flag was added to one of them only.
static TexHandle& new_render_handle(int w, int h, int* id_out) {
    auto uptr = std::make_unique<TexHandle>();
    TexHandle& hnd = *uptr;
    {
        KeepTarget target;
        hnd.rtt = LoadRenderTexture(w, h);
    }
    hnd.is_render = true;
    // A PERSISTENT CPU shadow (RGBA8), the source of truth for the pixels: reading them back from the GPU
    // stalls it.
    hnd.cpu = Picture(w, h);
    int id = s_next_id++;
    hnd.id = id;
    *id_out = id;
    s_images[id] = std::move(uptr);
    return hnd;
}

static int img_create(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "image.create";
    int w = (int)num_arg(args, argc, 0, FN);
    int h = (int)num_arg(args, argc, 1, FN);
    int id = 0;
    TexHandle& hnd = new_render_handle(w, h, &id);
    upload_cpu(hnd);   // the initial texture is transparent
    return ctx.ret(make_handle(id, w, h, &hnd));
}


// A sprite from a text PATTERN: one string per row, '.' and a space transparent, every other
// character taken from the palette — {"#": palette.WHITE, "o": Color(1, 0.4, 0.4)} — or opaque white
// when no palette is given. It stands in for create + beginPixels + a double loop + endPixels, and
// with it the only place where a script had to count pixels from ZERO while the rest of the language
// counts from one.
// Ragged rows are REFUSED rather than padded: a '#' missing at the end of a line would shift the
// whole sprite in silence. A character that is neither transparent nor in the palette is refused the
// same way, and named with its position — in ASCII art, a stray letter among the hashes is invisible.
static int img_from_pattern(CallCtx& ctx) {
    Value* args = ctx.args;
    int argc = ctx.argc;
    static constexpr const char* FN = "image.fromPattern";
    if (argc < 1 || !args[0].is_array())
        throw std::runtime_error(std::string(FN) + ": expected an array of strings, one per row");
    int64_t rows = args[0].array_size();
    if (rows == 0)
        throw std::runtime_error(std::string(FN) + ": the pattern has no row");
    std::vector<std::string> lines;
    lines.reserve((size_t)rows);
    for (int64_t r = 1; r <= rows; r++) {
        Value line = args[0].array_get(r);
        if (!line.is_string())
            throw std::runtime_error(std::string(FN) + ": row " + std::to_string(r) + " is not a string");
        lines.push_back(line.as_string());
        if (lines.back().size() != lines.front().size())
            throw std::runtime_error(std::string(FN) + ": row " + std::to_string(r) + " is " +
                                     std::to_string(lines.back().size()) + " characters wide, row 1 is " +
                                     std::to_string(lines.front().size()));
    }
    if (argc >= 2 && !args[1].is_nil() && !args[1].is_map())
        throw std::runtime_error(std::string(FN) + ": the palette must be a map of character to Color");
    int w = (int)lines.front().size();
    int h = (int)rows;
    if (w == 0)
        throw std::runtime_error(std::string(FN) + ": the rows are empty");
    // EVERY character is resolved before anything is allocated. Creating the render texture first
    // and validating afterwards leaked it on the error path — and, called from inside draw(), the
    // creation unbinds the frame's target, so the rest of the drawing went nowhere (observed: a
    // wholly black frame). Validation before allocation is what keeps a refusal free of effect.
    Picture pixels(w, h);
    for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
            char ch = lines[(size_t)y][(size_t)x];
            if (ch == '.' || ch == ' ')
                continue;
            Rgba c{255, 255, 255, 255};
            if (argc >= 2 && args[1].is_map()) {
                Value entry = args[1].map_get(Value(std::string(1, ch)));
                if (entry.is_nil())
                    throw std::runtime_error(std::string(FN) + ": '" + std::string(1, ch) +
                                             "' at row " + std::to_string(y + 1) + ", column " +
                                             std::to_string(x + 1) + " is not in the palette");
                c = to_color(entry);
            }
            pixels.at(x, y) = c;
        }
    }
    int id = 0;
    TexHandle& hnd = new_render_handle(w, h, &id);
    hnd.cpu = std::move(pixels);
    upload_cpu(hnd);
    return ctx.ret(make_handle(id, w, h, &hnd));
}

static int img_begin(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "image.beginDraw";
    if (argc < 1)
        throw std::runtime_error(std::string(FN) + ": expected image handle");
    TexHandle& h = handle_ptr(args[0], FN);
    if (!h.is_render)
        throw std::runtime_error(std::string(FN) + ": not a render texture — use image.create()");
    if (h.pixels_open || !h.gpu_flipped)
        upload_cpu(h, true);
    h.pixels_open = false;
    h.gpu_dirty = true;   // the GPU drawing will diverge from the CPU shadow, so it resyncs on the next pixel access
    gfx_begin_target(h.rtt);
    return ctx.ret(Value{});
}


static int img_end(CallCtx& ctx) {
    gfx_end_target();
    return ctx.ret(Value{});
}


static Texture2D drawn(const TexHandle& h) {
    const GpuTexture t = h.gpu_tex();
    return Texture2D{t.id, t.width, t.height, 1, t.format};
}

static int img_draw(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "image.draw";
    if (argc < 3)
        throw std::runtime_error(std::string(FN) + ": expected img, x, y");
    TexHandle& h = handle_ptr(args[0], FN);
    pixels_close(h);

    const Texture2D tex = drawn(h);
    float x = (float)num_arg(args, 1, FN);
    float y = (float)num_arg(args, 2, FN);
    float dw = argc > 3 ? (float)num_arg(args, 3, FN) : (float)tex.width;
    float dh = argc > 4 ? (float)num_arg(args, 4, FN) : (float)tex.height;
    // the tint: an explicit argument wins, otherwise the global one (gfx.tint)
    Color tint = gfx_ctx.style.tint;
    if (argc > 5 && args[5].is_map()) {
        const Rgba own = to_color(args[5]);
        tint = Color{own.r, own.g, own.b, own.a};
    }

    // A texture written by RENDERING holds its rows bottom-up (OpenGL) — negate src.height to
    // correct. One filled from the CPU shadow is already top-down and must NOT be flipped.
    float sh = h.gpu_flipped ? -(float)tex.height : (float)tex.height;
    Rectangle src = {0, 0, (float)tex.width, sh};
    Rectangle dst = sprite_dest(x, y, dw, dh);
    DrawTexturePro(tex, src, dst, {0, 0}, 0.0f, tint);
    return ctx.ret(Value{});
}


// image.filter(img, mode): how the texture is sampled when it is drawn bigger or smaller than it is.
// Textures start "nearest", the pixel-art default; "linear" blends the neighbouring pixels, which is what
// a picture stretched over a surface needs; "mipmap" adds smaller copies of the picture, so that one
// looked at from afar is averaged instead of sparkling, and from a slant (a globe's edge, a floor
// running away) it also samples along the stretched direction, which keeps the picture sharp there.
// A render target drawn into is not redone.
static int img_filter(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "image.filter";
    if (argc < 2)
        throw std::runtime_error(std::string(FN) + ": expected img, mode");
    TexHandle& h = handle_ptr(args[0], FN);
    static const char* const MODES[] = {"nearest", "linear", "mipmap"};
    const Sampling sampling = (Sampling)mode_arg(ctx, 1, FN, MODES, (int)Sampling::NEAREST);   // in the order of the enum
    h.mipmapped = sampling == Sampling::MIPMAP;
    texture_sampling(h.gpu_tex(), sampling);
    return ctx.ret(Value{});
}


static int img_free(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        return ctx.ret(Value{});
    if (!args[0].is_map() || !args[0].mptr->userdata)
        return ctx.ret(Value{});
    TexHandle& h = *(TexHandle*)args[0].mptr->userdata;
    auto it = s_images.find(h.id);
    if (it == s_images.end())
        return ctx.ret(Value{});
    refuse_drawn_into(h, "image.free");
    args[0].mptr->userdata = nullptr;
    unload_handle(h);
    s_images.erase(it);
    return ctx.ret(Value{});
}


static int img_begin_pixels(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "image.beginPixels";
    if (argc < 1)
        throw std::runtime_error(std::string(FN) + ": expected image handle");
    TexHandle& h = handle_ptr(args[0], FN);
    refuse_drawn_into(h, FN);
    pixels_open(h);
    return ctx.ret(Value{});
}


static int img_end_pixels(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "image.endPixels";
    if (argc < 1)
        throw std::runtime_error(std::string(FN) + ": expected image handle");
    pixels_close(handle_ptr(args[0], FN));
    return ctx.ret(Value{});
}


// Returns four values (r, g, b, a) in [0,1]: `var r, g, b, a = image.getPixel(img, x, y)`. The
// multi-return goes straight into the registers, with no map allocated per pixel, which matters on
// the hot path of pixel-by-pixel processing.
static int img_get_pixel(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "image.getPixel";
    if (argc < 3)
        throw std::runtime_error(std::string(FN) + ": expected img, x, y");
    TexHandle& h = handle_ptr(args[0], FN);
    int x = (int)num_arg(args, 1, FN);
    int y = (int)num_arg(args, 2, FN);
    pixels_open(h);
    if (is_drawn_into(h)) {   // what is drawn next must be read too
        h.pixels_open = false;
        h.gpu_dirty = true;
    }
    const Rgba c = h.cpu.holds(x, y) ? h.cpu.at(x, y) : Rgba{};   // outside the image is transparent
    ctx.set_result(0, Value(c.r / 255.0));
    ctx.set_result(1, Value(c.g / 255.0));
    ctx.set_result(2, Value(c.b / 255.0));
    ctx.set_result(3, Value(c.a / 255.0));
    return 4;
}


static int img_set_pixel(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "image.setPixel";
    if (argc < 4)
        throw std::runtime_error(std::string(FN) + ": expected img, x, y, color");
    TexHandle& h = handle_ptr(args[0], FN);
    refuse_drawn_into(h, FN);
    int x = (int)num_arg(args, 1, FN);
    int y = (int)num_arg(args, 2, FN);
    pixels_open(h);
    if (!h.cpu.holds(x, y))
        return ctx.ret(Value{});   // outside the image is ignored
    h.cpu.at(x, y) = (argc >= 7) ? Rgba{
        (uint8_t)(num_arg(args, 3, FN) * 255.0 + 0.5),
        (uint8_t)(num_arg(args, 4, FN) * 255.0 + 0.5),
        (uint8_t)(num_arg(args, 5, FN) * 255.0 + 0.5),
        (uint8_t)(num_arg(args, 6, FN) * 255.0 + 0.5),
    } : to_color(args[3]);
    return ctx.ret(Value{});
}

static bool pixel_from(const Value& v, Rgba* out) {
    if (!v.is_map())
        return false;
    *out = to_color(v);
    return true;
}

static bool pixel_from(const Value& v, int64_t* out) {
    if (!v.is_integer())
        return false;
    *out = v.as_int();
    return true;
}

// What a value of image.setPixels stands for: itself, or what the palette holds under it, one pixel or an array of them
// for as many side by side. A pixel is a Color, or the number of one when each row has its own colours. The palette is
// indexed as the language indexes it, so an array counts from 1 and a map takes any key.
template <class Pixel> class PixelRuns {
  public:
    explicit PixelRuns(const Value* palette) : palette_(palette) {
    }

    // False when the value stands for no pixel. `at` is valid until the next call.
    bool find(const Value& v, const Pixel** at, size_t* count) {
        if (!palette_) {
            *at = &single_;
            *count = 1;
            return pixel_from(v, &single_);
        }
        int64_t slot = v.is_integer() ? v.as_int() : -1;
        std::vector<Pixel>& run = slot < 0 || slot >= CACHED ? uncached_ : cached_[slot];
        if ((&run == &uncached_ || run.empty()) && !read(entry(v), &run))
            return false;
        *at = run.data();
        *count = run.size();
        return true;
    }

  private:
    // Reading a Color costs four map lookups: each entry of the palettes in use is read once per call instead of once
    // per pixel. The runs of a byte and a few more, twice over, are within the limit.
    static constexpr int64_t CACHED = 1024;
    const Value* palette_;
    Pixel single_;
    std::vector<Pixel> cached_[CACHED];
    std::vector<Pixel> uncached_;

    Value entry(const Value& key) const {
        if (palette_->is_map())
            return palette_->map_get(key);
        return key.is_integer() && key.as_int() >= 1 ? palette_->array_get(key.as_int()) : Value{};
    }

    static bool read(const Value& v, std::vector<Pixel>* run) {
        run->clear();
        if (!v.is_array()) {
            run->resize(1);
            return pixel_from(v, run->data());
        }
        run->reserve(v.aptr->items.size());
        for (const Value& item : v.aptr->items) {
            Pixel p;
            if (!pixel_from(item, &p))
                return false;
            run->push_back(p);
        }
        return !run->empty();
    }
};

// Gives the pixels of all the values to `take(run, count)`, and returns how many there are. Those past `room` are counted
// and not given, for the message.
template <class Pixel, class Take>
static size_t each_run(const std::vector<Value>& values, const Value* palette, size_t room, const char* what,
                       Take take) {
    PixelRuns<Pixel> runs(palette);
    size_t total = 0;
    for (size_t i = 0; i < values.size(); i++) {
        const Pixel* run;
        size_t count;
        if (!runs.find(values[i], &run, &count))
            throw std::runtime_error("image.setPixels: value " + std::to_string(i + 1) + " " +
                                     (palette ? "has no " + std::string(what) + " in the palette"
                                              : "is not a " + std::string(what)));
        if (total + count <= room)
            take(run, count);
        total += count;
    }
    return total;
}

// The Colors that the numbers of the pixels stand for, where `rows` has the list of each row, counted from 1. A picture
// changes few colours from a row to the next: only those are read again.
class RowColors {
  public:
    RowColors(const Value& rows, size_t w) : rows_(rows), w_(w) {
    }

    void put(const int64_t* numbers, size_t count, Rgba* pixels) {
        while (count > 0) {
            if (left_ == 0)
                next_row();
            const size_t n = std::min(count, left_);
            const Rgba* table = table_.data();
            const uint64_t size = table_.size();
            for (size_t i = 0; i < n; i++) {
                const uint64_t at = (uint64_t)numbers[i] - 1;
                if (at >= size)
                    throw std::runtime_error("image.setPixels: row " + std::to_string(row_) + " has no color " +
                                             std::to_string(numbers[i]));
                pixels[i] = table[at];
            }
            left_ -= n;
            numbers += n;
            pixels += n;
            count -= n;
        }
    }

  private:
    const Value& rows_;
    size_t w_;
    size_t left_ = 0;
    int64_t row_ = 0;
    std::vector<Rgba> table_;
    const std::vector<Value>* before_ = nullptr;

    void next_row() {
        row_++;
        left_ = w_;
        const Value list = rows_.array_get(row_);
        if (!list.is_array())
            throw std::runtime_error("image.setPixels: no Colors for row " + std::to_string(row_));
        const std::vector<Value>& items = list.aptr->items;
        if (&items == before_)
            return;
        table_.resize(items.size());
        for (size_t i = 0; i < items.size(); i++) {
            const bool same = before_ && i < before_->size() && items[i].is_map() && (*before_)[i].is_map() &&
                              items[i].mptr == (*before_)[i].mptr;
            if (!same && !pixel_from(items[i], &table_[i]))
                throw std::runtime_error("image.setPixels: color " + std::to_string(i + 1) + " of row " +
                                         std::to_string(row_) + " is not a Color");
        }
        before_ = &items;
    }
};

// Replaces every pixel at once, row by row from the top left, or whole rows from the one that is given. Nothing is
// written when a value is refused.
static int img_set_pixels(CallCtx& ctx) {
    Value* args = ctx.args;
    int argc = ctx.argc;
    static constexpr const char* FN = "image.setPixels";
    if (argc < 2)
        throw std::runtime_error(std::string(FN) + ": expected img, values");
    TexHandle& h = handle_ptr(args[0], FN);
    refuse_drawn_into(h, FN);
    if (!args[1].is_array())
        throw std::runtime_error(std::string(FN) + ": the values must be an array, one per pixel");
    const Value* palette = argc >= 3 && !args[2].is_nil() ? &args[2] : nullptr;
    if (palette && !palette->is_array() && !palette->is_map())
        throw std::runtime_error(std::string(FN) + ": the palette must be an array or a map of Colors");
    const size_t w = (size_t)h.gpu_tex().width;
    const size_t hgt = (size_t)h.gpu_tex().height;
    const bool some_rows = argc >= 4 && !args[3].is_nil();
    if (some_rows && !(args[3].is_integer() && args[3].as_int() >= 0 && args[3].as_int() < (int64_t)hgt))
        throw std::runtime_error(std::string(FN) + ": the first row must be an integer from 0 to " +
                                 std::to_string(hgt - 1));
    const size_t first = some_rows ? (size_t)args[3].as_int() : 0;
    const size_t room = w * (hgt - first);
    const std::vector<Value>& values = args[1].aptr->items;
    const bool by_row = argc >= 5 && !args[4].is_nil();
    if (by_row && !args[4].is_array())
        throw std::runtime_error(std::string(FN) + ": the colors of the rows must be an array of arrays of Colors");
    const std::unique_ptr<Rgba[]> pixels(new Rgba[room]);   // not cleared: only what is given is read back
    Rgba* next = pixels.get();
    size_t total;
    if (by_row) {
        RowColors colors(args[4], w);
        total = each_run<int64_t>(values, palette, room, "number of a color",
                                  [&](const int64_t* run, size_t count) {
                                      colors.put(run, count, next);
                                      next += count;
                                  });
    } else {
        total = each_run<Rgba>(values, palette, room, "Color", [&](const Rgba* run, size_t count) {
            next = std::copy(run, run + count, next);
        });
    }
    if (some_rows ? total > room || total % w != 0 : total != room)
        throw std::runtime_error(std::string(FN) + ": expected " +
                                 (some_rows ? "whole rows of " + std::to_string(w) + " pixels, at most " : "") +
                                 std::to_string(room) + (some_rows ? "" : " values") + " (" + std::to_string(w) + " x " +
                                 std::to_string(hgt - first) + "), got " + std::to_string(total));
    if (total == w * hgt)
        h.gpu_dirty = false; // what was drawn there is replaced: nothing to read back
    bool was_open = h.pixels_open;
    pixels_open(h);
    std::copy(pixels.get(), next, h.cpu.pixels.begin() + (ptrdiff_t)(first * w));
    if (!was_open)
        pixels_close(h);
    return ctx.ret(Value{});
}

// Applies f(x, y, r, g, b, a) -> r, g, b, a to every pixel, with x and y 0-based integers and the
// channels in [0,1]. beginPixels and endPixels are handled internally. A missing or non-numeric
// return value leaves the original channel untouched.
static int img_map_pixel(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "image.mapPixel";
    if (argc < 2)
        throw std::runtime_error(std::string(FN) + ": expected img, fn");
    TexHandle& h = handle_ptr(args[0], FN);
    refuse_drawn_into(h, FN);
    Value fn = args[1];
    if (!fn.is_builtin() && !fn.is_func_val() && !fn.is_closure())
        throw std::runtime_error(std::string(FN) + ": second argument must be a function");
    pixels_open(h);
    VM* vm = ctx.vm;
    const int w = h.cpu.width;
    const int hgt = h.cpu.height;
    try {
        for (int y = 0; y < hgt; ++y) {
            for (int x = 0; x < w; ++x) {
                // read from the current CPU shadow: the callback may have mutated it last turn
                const Rgba c = h.cpu.holds(x, y) ? h.cpu.at(x, y) : Rgba{};
                Value in[6] = {Value((int64_t)x),   Value((int64_t)y),   Value(c.r / 255.0),
                               Value(c.g / 255.0), Value(c.b / 255.0), Value(c.a / 255.0)};
                Value out[4];
                int n = vm->call_value_multi(fn, in, 6, out, 4);
                uint8_t ch[4] = {c.r, c.g, c.b, c.a};
                for (int i = 0; i < n; ++i)
                    if (out[i].is_number())
                        ch[i] = (uint8_t)(out[i].as_num() * 255.0 + 0.5);
                if (h.cpu.holds(x, y))   // the callback may have replaced the picture
                    h.cpu.at(x, y) = Rgba{ch[0], ch[1], ch[2], ch[3]};
            }
        }
    } catch (...) {
        pixels_close(h);
        throw;
    }
    pixels_close(h);
    return ctx.ret(Value{});
}


void image_draw_sprite(int id, float x, float y, float dw, float dh) {
    auto it = s_images.find(id);
    if (it == s_images.end())
        return;
    const TexHandle& h = *it->second;

    const Texture2D tex = drawn(h);
    if (dw == 0.0f)
        dw = (float)tex.width;
    if (dh == 0.0f)
        dh = (float)tex.height;

    // A texture written by RENDERING holds its rows bottom-up (OpenGL) — negate src.height to
    // correct. One filled from the CPU shadow is already top-down and must NOT be flipped.
    float sh = h.gpu_flipped ? -(float)tex.height : (float)tex.height;
    Rectangle src = {0, 0, (float)tex.width, sh};
    Rectangle dst = sprite_dest(x, y, dw, dh);
    DrawTexturePro(tex, src, dst, {0, 0}, 0.0f, gfx_ctx.style.tint);
}


Value image_alloc_tex(int w, int h, int* id_out) {
    TexHandle hnd;
    hnd.cpu = Picture(w, h);
    hnd.tex = texture_create(hnd.cpu);
    int id = s_next_id++;
    hnd.id = id;
    *id_out = id;
    auto uptr = std::make_unique<TexHandle>(std::move(hnd));
    TexHandle* ptr = uptr.get();
    s_images[id] = std::move(uptr);
    return make_handle(id, w, h, ptr);
}

void image_push_pixels(int id, const uint8_t* rgba) {
    auto it = s_images.find(id);
    if (it == s_images.end())
        return;
    TexHandle& h = *it->second;
    std::memcpy(h.cpu.pixels.data(), rgba, h.cpu.pixels.size() * sizeof(Rgba));
    upload_cpu(h);
}

bool image_tex_valid(int id) {
    return s_images.count(id) > 0;
}

void image_free_tex(int id) {
    auto it = s_images.find(id);
    if (it == s_images.end())
        return;
    unload_handle(*it->second);
    s_images.erase(it);
}


Value make_image_module() {
    return MapBuilder()
        .fn("load", with_area<img_load>)
        .fn("loadData", with_area<img_load_data>)
        .fn("create", with_area<img_create>)
        .fn("fromPattern", with_area<img_from_pattern>)
        .fn("beginDraw", with_area<img_begin>)
        .fn("endDraw", with_area<img_end>)
        .fn("draw", with_area<img_draw>)
        .fn("filter", with_area<img_filter>)
        .fn("free", with_area<img_free>)
        .fn("beginPixels", with_area<img_begin_pixels>)
        .fn("endPixels", with_area<img_end_pixels>)
        .fn("getPixel", with_area<img_get_pixel>)
        .fn("setPixel", with_area<img_set_pixel>)
        .fn("setPixels", with_area<img_set_pixels>)
        .fn("mapPixel", with_area<img_map_pixel>)
        .done();
}
