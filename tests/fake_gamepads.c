// Controllers that do not exist, for a machine that has none: preloaded (LD_PRELOAD) in the engine built for a computer,
// this shows the files of the folder $FAKE_GAMEPADS to GLFW as the devices of /dev/input, each an Xbox 360 controller.
// tests/run_gfx.sh uses it. A file is what is done with the controller, a line each:
//   wait N          N polls go by; GLFW polls twice a frame
//   key CODE VALUE  a button goes down (1) or up (0)
//   abs CODE VALUE  a stick, a trigger or the cross moves
//   gone            it is unplugged
#define _GNU_SOURCE
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

#define NEXT(name) ((__typeof__(&name))dlsym(RTLD_NEXT, #name))
#define DEVICES "/dev/input"

static struct {
    FILE* script;
    int wait;
} pads[1024];   // by descriptor

static const int KEYS[] = {BTN_A,    BTN_B,     BTN_X,    BTN_Y,      BTN_TL,    BTN_TR,
                           BTN_SELECT, BTN_START, BTN_MODE, BTN_THUMBL, BTN_THUMBR};
static const int AXES[] = {ABS_X, ABS_Y, ABS_Z, ABS_RX, ABS_RY, ABS_RZ, ABS_HAT0X, ABS_HAT0Y};

static int is_pad(int fd) {
    return fd >= 0 && fd < 1024 && pads[fd].script;
}

DIR* opendir(const char* path) {
    const char* folder = getenv("FAKE_GAMEPADS");
    return NEXT(opendir)(folder && strcmp(path, DEVICES) == 0 ? folder : path);
}

int open(const char* path, int flags, ...) {
    va_list rest;
    va_start(rest, flags);
    const int mode = flags & O_CREAT ? va_arg(rest, int) : 0;
    va_end(rest);
    const char* folder = getenv("FAKE_GAMEPADS");
    if (!folder || strncmp(path, DEVICES "/", sizeof(DEVICES)) != 0)
        return NEXT(open)(path, flags, mode);
    char real[4096];
    snprintf(real, sizeof(real), "%s%s", folder, path + sizeof(DEVICES) - 1);
    const int fd = NEXT(open)("/dev/null", O_RDONLY, 0);
    pads[fd].script = fopen(real, "r");
    pads[fd].wait = 0;
    return fd;
}

static void set_bits(unsigned char* bits, const int* codes, size_t count) {
    for (size_t i = 0; i < count; i++)
        bits[codes[i] / 8] |= 1 << (codes[i] % 8);
}

int ioctl(int fd, unsigned long request, ...) {
    va_list rest;
    va_start(rest, request);
    void* out = va_arg(rest, void*);
    va_end(rest);
    if (!is_pad(fd))
        return NEXT(ioctl)(fd, request, out);
    const int size = _IOC_SIZE(request), nr = _IOC_NR(request), first_axis = _IOC_NR(EVIOCGABS(0));
    if (nr == _IOC_NR(EVIOCGID)) {
        *(struct input_id*)out = (struct input_id){BUS_USB, 0x045e, 0x028e, 0x0110};
    } else if (nr == _IOC_NR(EVIOCGNAME(0))) {
        snprintf(out, size, "Fake controller");
    } else if (nr >= first_axis) {
        const int code = nr - first_axis;
        struct input_absinfo* info = out;
        memset(info, 0, sizeof(*info));
        if (code == ABS_Z || code == ABS_RZ)
            info->maximum = 255;
        else
            info->minimum = -(info->maximum = code >= ABS_HAT0X ? 1 : 1000);
    } else {
        memset(out, 0, size);
        const int kinds[] = {EV_KEY, EV_ABS};
        if (nr == _IOC_NR(EVIOCGBIT(0, 0)))
            set_bits(out, kinds, 2);
        else if (nr == _IOC_NR(EVIOCGBIT(EV_KEY, 0)))
            set_bits(out, KEYS, sizeof(KEYS) / sizeof(KEYS[0]));
        else if (nr == _IOC_NR(EVIOCGBIT(EV_ABS, 0)))
            set_bits(out, AXES, sizeof(AXES) / sizeof(AXES[0]));
    }
    return 0;
}

ssize_t read(int fd, void* out, size_t size) {
    if (!is_pad(fd))
        return NEXT(read)(fd, out, size);
    errno = EAGAIN;
    if (pads[fd].wait > 0) {
        pads[fd].wait--;
        return -1;
    }
    char what[16];
    int code = 0, value = 0;
    char line[64];
    do {
        if (!fgets(line, sizeof(line), pads[fd].script))
            return -1;
    } while (sscanf(line, "%15s %i %i", what, &code, &value) < 1 || what[0] == '#');
    if (strcmp(what, "wait") == 0) {
        pads[fd].wait = code;
        errno = EAGAIN;
        return -1;
    }
    if (strcmp(what, "gone") == 0) {
        fclose(pads[fd].script);
        pads[fd].script = NULL;
        errno = ENODEV;
        return -1;
    }
    struct input_event* event = out;
    memset(event, 0, sizeof(*event));
    event->type = strcmp(what, "key") == 0 ? EV_KEY : EV_ABS;
    event->code = code;
    event->value = value;
    return sizeof(*event);
}
