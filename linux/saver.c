/* Screensaver for Wayland desktops with layer-shell, such as Hyprland: plays the
 * demo above all windows until there is any input. The Omarchy plugin in omarchy/
 * starts it. It uses the drawing code of the SDL version, but draws into memory and
 * hands the picture to Wayland itself, as SDL cannot make such a surface.
 * V (next video mode) and N (next level) do not end it. It reports each of them with
 * a line "key", and a new video mode with "view=0" to "view=3".
 *
 *   snakebyte-saver [--view 0-3] [--exact 0|1] [--sound 0|1] [--blank 0|1] [--monitor NAME]
 */
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#define SNAKEBYTE_SAVER
#define SNAKEBYTE_NO_MAIN
#include "../c/snakebyte.c"
#include <errno.h>
#include <poll.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>
#include "layer-shell.h"
#include "viewporter.h"

enum { MAX_OUTPUTS = 8, BUFFERS = 3 };

typedef struct {
    struct wl_output *output;
    uint32_t name;
    char label[64];
    int width, height;                      /* in screen pixels */
    struct wl_surface *surface;
    struct zwlr_layer_surface_v1 *layer;
    struct wp_viewport *viewport;
    bool configured;
} Output;

typedef struct { struct wl_buffer *buffer; uint32_t *data; bool busy; } Buffer;

static struct wl_display *display;
static struct wl_compositor *compositor;
static struct wl_shm *shm;
static struct wl_seat *seat;
static struct wl_pointer *pointer;
static struct wl_keyboard *keyboard;
static struct wl_touch *touch;
static struct zwlr_layer_shell_v1 *shell;
static struct wp_viewporter *viewporter;
static Output outputs[MAX_OUTPUTS], *front;
static int num_outputs;
static Buffer buffers[BUFFERS];
static const uint32_t *shown;               /* the picture on the screen */
static SDL_Surface *canvas;
static bool waiting;                        /* the last picture has not been shown yet */
static double shown_at, started_at;

static void stop(const char *why)
{
    printf("%s\n", why);
    exit(0);
}

static void give_up(const char *what)
{
    fprintf(stderr, "snakebyte-saver: %s\n", what);
    exit(1);
}

/* ------------------------------------------------------------------ */
/* Input: anything but V and N ends the screensaver                     */

static void ignore() {}

enum { MAX_PRESSES = 32 };
static int presses[MAX_PRESSES], num_presses;   /* for the game */
static struct xkb_context *xkb;
static struct xkb_state *keys;

static void on_key(void *d, struct wl_keyboard *k, uint32_t serial, uint32_t time, uint32_t key, uint32_t state)
{
    (void)d; (void)k; (void)serial; (void)time;
    if (state != WL_KEYBOARD_KEY_STATE_PRESSED) return;
    xkb_keysym_t sym = keys ? xkb_state_key_get_one_sym(keys, key + 8) : 0;
    int game_key = sym == XKB_KEY_v || sym == XKB_KEY_V ? SDLK_v : sym == XKB_KEY_n || sym == XKB_KEY_N ? SDLK_n : 0;
    if (!game_key) stop("other key");
    printf("key\n");
    if (num_presses < MAX_PRESSES) presses[num_presses++] = game_key;
}

static void on_keymap(void *d, struct wl_keyboard *k, uint32_t format, int32_t fd, uint32_t size)
{
    (void)d; (void)k;
    char *text = format == WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1 ? mmap(NULL, size, PROT_READ, MAP_PRIVATE, fd, 0) : MAP_FAILED;
    close(fd);
    if (text == MAP_FAILED) return;
    if (!xkb) xkb = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    struct xkb_keymap *map = xkb ? xkb_keymap_new_from_buffer(xkb, text, strnlen(text, size), XKB_KEYMAP_FORMAT_TEXT_V1,
                                                              XKB_KEYMAP_COMPILE_NO_FLAGS) : NULL;
    munmap(text, size);
    if (!map) return;
    xkb_state_unref(keys);
    keys = xkb_state_new(map);
    xkb_keymap_unref(map);
}

static void on_modifiers(void *d, struct wl_keyboard *k, uint32_t serial, uint32_t down, uint32_t latched,
                         uint32_t locked, uint32_t layout)
{
    (void)d; (void)k; (void)serial;
    if (keys) xkb_state_update_mask(keys, down, latched, locked, 0, 0, layout);
}

static double start_x, start_y;              /* where the pointer was */

static void on_enter(void *d, struct wl_pointer *p, uint32_t serial, struct wl_surface *s, wl_fixed_t x, wl_fixed_t y)
{
    (void)d; (void)s;
    wl_pointer_set_cursor(p, serial, NULL, 0, 0);
    start_x = wl_fixed_to_double(x);
    start_y = wl_fixed_to_double(y);
}

/* A nudge does not count. */
static void on_motion(void *d, struct wl_pointer *p, uint32_t time, wl_fixed_t fx, wl_fixed_t fy)
{
    double x = wl_fixed_to_double(fx), y = wl_fixed_to_double(fy);
    (void)d; (void)p; (void)time;
    if (now_ms() - started_at < 500) { start_x = x; start_y = y; }
    else if (fabs(x - start_x) > 6 || fabs(y - start_y) > 6) stop("pointer moved");
}

static void on_button(void *d, struct wl_pointer *p, uint32_t serial, uint32_t time, uint32_t button, uint32_t state)
{
    (void)d; (void)p; (void)serial; (void)time; (void)button;
    if (state == WL_POINTER_BUTTON_STATE_PRESSED) stop("click");
}

static void on_axis(void *d, struct wl_pointer *p, uint32_t time, uint32_t axis, wl_fixed_t value)
{
    (void)d; (void)p; (void)time; (void)axis; (void)value;
    stop("scroll");
}

static void on_touch(void *d, struct wl_touch *t, uint32_t serial, uint32_t time, struct wl_surface *s,
                     int32_t id, wl_fixed_t x, wl_fixed_t y)
{
    (void)d; (void)t; (void)serial; (void)time; (void)s; (void)id; (void)x; (void)y;
    stop("touch");
}

static const struct wl_keyboard_listener keyboard_events = {
    .keymap = on_keymap, .enter = ignore, .leave = ignore, .key = on_key, .modifiers = on_modifiers, .repeat_info = ignore};
static const struct wl_pointer_listener pointer_events = {
    .enter = on_enter, .leave = ignore, .motion = on_motion, .button = on_button, .axis = on_axis, .frame = ignore,
    .axis_source = ignore, .axis_stop = ignore, .axis_discrete = ignore};
static const struct wl_touch_listener touch_events = {
    .down = on_touch, .up = ignore, .motion = ignore, .frame = ignore, .cancel = ignore, .shape = ignore,
    .orientation = ignore};

static void on_seat(void *d, struct wl_seat *s, uint32_t can)
{
    (void)d;
    if ((can & WL_SEAT_CAPABILITY_KEYBOARD) && !keyboard)
        wl_keyboard_add_listener(keyboard = wl_seat_get_keyboard(s), &keyboard_events, NULL);
    if ((can & WL_SEAT_CAPABILITY_POINTER) && !pointer)
        wl_pointer_add_listener(pointer = wl_seat_get_pointer(s), &pointer_events, NULL);
    if ((can & WL_SEAT_CAPABILITY_TOUCH) && !touch)
        wl_touch_add_listener(touch = wl_seat_get_touch(s), &touch_events, NULL);
}
static const struct wl_seat_listener seat_events = {.capabilities = on_seat, .name = ignore};

/* ------------------------------------------------------------------ */
/* Screens                                                             */

static void on_geometry(void *d, struct wl_output *w, int32_t x, int32_t y, int32_t mm_w, int32_t mm_h,
                        int32_t subpixel, const char *make, const char *model, int32_t transform)
{
    (void)w; (void)x; (void)y; (void)mm_w; (void)mm_h; (void)subpixel; (void)make; (void)model;
    ((Output *)d)->configured = transform & 1;      /* turned on its side; see add_surface() */
}

static void on_mode(void *d, struct wl_output *w, uint32_t flags, int32_t width, int32_t height, int32_t refresh)
{
    Output *o = d;
    (void)w; (void)refresh;
    if (!(flags & WL_OUTPUT_MODE_CURRENT)) return;
    o->width = width;
    o->height = height;
}

static void on_name(void *d, struct wl_output *w, const char *name)
{
    (void)w;
    snprintf(((Output *)d)->label, sizeof ((Output *)d)->label, "%s", name);
}
static const struct wl_output_listener output_events = {
    .geometry = on_geometry, .mode = on_mode, .done = ignore, .scale = ignore, .name = on_name, .description = ignore};

static void on_global(void *d, struct wl_registry *r, uint32_t name, const char *type, uint32_t version)
{
    (void)d;
    #define BIND(var, kind, max) \
        if (!strcmp(type, kind##_interface.name)) var = wl_registry_bind(r, name, &kind##_interface, SDL_min(version, max))
    BIND(compositor, wl_compositor, 4);
    BIND(shm, wl_shm, 1);
    BIND(seat, wl_seat, 5);
    if (!strcmp(type, wl_seat_interface.name)) wl_seat_add_listener(seat, &seat_events, NULL);
    BIND(shell, zwlr_layer_shell_v1, 4);
    BIND(viewporter, wp_viewporter, 1);
    if (!strcmp(type, wl_output_interface.name) && num_outputs < MAX_OUTPUTS) {
        Output *o = &outputs[num_outputs++];
        o->name = name;
        BIND(o->output, wl_output, 4);
        wl_output_add_listener(o->output, &output_events, o);
    }
    #undef BIND
}

static void on_global_remove(void *d, struct wl_registry *r, uint32_t name)
{
    (void)d; (void)r;
    if (front && front->name == name) stop("screen removed");
}
static const struct wl_registry_listener registry_events = {on_global, on_global_remove};

static void on_configure(void *d, struct zwlr_layer_surface_v1 *l, uint32_t serial, uint32_t w, uint32_t h)
{
    Output *o = d;
    zwlr_layer_surface_v1_ack_configure(l, serial);
    if (w && h) wp_viewport_set_destination(o->viewport, (int)w, (int)h);
    o->configured = true;
}

static void on_closed(void *d, struct zwlr_layer_surface_v1 *l)
{
    (void)l;
    if (d == front) stop("closed");
}
static const struct zwlr_layer_surface_v1_listener layer_events = {on_configure, on_closed};

static void add_surface(Output *o)
{
    if (o->configured) { int w = o->width; o->width = o->height; o->height = w; }
    o->configured = false;
    o->surface = wl_compositor_create_surface(compositor);
    o->viewport = wp_viewporter_get_viewport(viewporter, o->surface);
    o->layer = zwlr_layer_shell_v1_get_layer_surface(shell, o->surface, o->output,
                                                     ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY, "org.omarchy.screensaver");
    zwlr_layer_surface_v1_add_listener(o->layer, &layer_events, o);
    zwlr_layer_surface_v1_set_anchor(o->layer, 15);             /* all four edges */
    zwlr_layer_surface_v1_set_exclusive_zone(o->layer, -1);     /* over the bar too */
    zwlr_layer_surface_v1_set_keyboard_interactivity(o->layer, o == front);
    wl_surface_commit(o->surface);
}

static void on_release(void *d, struct wl_buffer *b)
{
    (void)b;
    ((Buffer *)d)->busy = false;
}
static const struct wl_buffer_listener buffer_events = {on_release};

static void add_buffers(Buffer *b, int count, int w, int h)
{
    size_t size = (size_t)w * (size_t)h * 4, all = size * (size_t)count;
    int fd = memfd_create("snakebyte", MFD_CLOEXEC);
    if (fd < 0 || ftruncate(fd, (off_t)all) < 0) give_up("no memory for the picture");
    uint8_t *data = mmap(NULL, all, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (data == MAP_FAILED) give_up("no memory for the picture");
    struct wl_shm_pool *pool = wl_shm_create_pool(shm, fd, (int)all);
    for (int i = 0; i < count; i++) {
        b[i].data = (uint32_t *)(void *)(data + size * (size_t)i);
        b[i].buffer = wl_shm_pool_create_buffer(pool, (int)(size * (size_t)i), w, h, w * 4, WL_SHM_FORMAT_XRGB8888);
        wl_buffer_add_listener(b[i].buffer, &buffer_events, &b[i]);
    }
    wl_shm_pool_destroy(pool);
    close(fd);
}

/* ------------------------------------------------------------------ */
/* What the game needs                                                 */

static void on_frame(void *d, struct wl_callback *c, uint32_t time)
{
    (void)d; (void)time;
    wl_callback_destroy(c);
    waiting = false;
}
static const struct wl_callback_listener frame_events = {on_frame};

static void wait_wayland(double ms)
{
    while (wl_display_prepare_read(display) < 0) wl_display_dispatch_pending(display);
    if (wl_display_flush(display) < 0 && errno != EAGAIN) stop("disconnected");
    struct pollfd p = {.fd = wl_display_get_fd(display), .events = POLLIN};
    if (poll(&p, 1, ms < 0 ? -1 : (int)ms) > 0) {
        if (wl_display_read_events(display) < 0) stop("disconnected");
    } else {
        wl_display_cancel_read(display);
    }
    if (wl_display_dispatch_pending(display) < 0) stop("disconnected");
}

/* The only events for the game are V and N. While the screen is off, pictures are
 * not shown, and the demo waits. */
static int next_event(SDL_Event *e, double ms)
{
    if (!num_presses) wait_wayland(fmax(ms, 0));
    while (waiting && now_ms() - shown_at > 2000) {
        if (audio) SDL_PauseAudioDevice(audio, 1);
        wait_wayland(-1);
        if (audio && !waiting) SDL_PauseAudioDevice(audio, 0);
    }
    if (!num_presses) return 0;
    memset(e, 0, sizeof *e);
    e->type = SDL_KEYDOWN;
    e->key.keysym.sym = presses[0];
    memmove(presses, presses + 1, sizeof *presses * (size_t)--num_presses);
    return 1;
}

/* Hand over the picture, and say which rows of it are new. */
static void show_picture(void)
{
    Buffer *b = NULL;
    while (!b) {
        for (int i = 0; i < BUFFERS && !b; i++) if (!buffers[i].busy) b = &buffers[i];
        if (!b) wait_wayland(-1);
    }
    int w = canvas->w, h = canvas->h, top = 0, bottom = h;
    size_t row = (size_t)w * 4;
    #define SAME(y) (!memcmp((uint8_t *)canvas->pixels + (y) * canvas->pitch, shown + (size_t)(y) * (size_t)w, row))
    if (shown) {
        while (top < h && SAME(top)) top++;
        if (top == h) return;
        while (SAME(bottom - 1)) bottom--;
    }
    #undef SAME
    for (int y = 0; y < h; y++)
        memcpy(b->data + (size_t)y * (size_t)w, (uint8_t *)canvas->pixels + y * canvas->pitch, row);
    shown = b->data;
    b->busy = true;
    wl_surface_attach(front->surface, b->buffer, 0, 0);
    wl_surface_damage_buffer(front->surface, 0, top, w, bottom - top);
    if (!waiting) {
        waiting = true;
        shown_at = now_ms();
        wl_callback_add_listener(wl_surface_frame(front->surface), &frame_events, NULL);
    }
    wl_surface_commit(front->surface);
    wl_display_flush(display);
}

int main(int argc, char **argv)
{
    int sound = 0, blank = 1, look = 0;
    const char *monitor = "";
    for (int i = 1; i + 1 < argc; i += 2) {
        if (!strcmp(argv[i], "--view")) look = atoi(argv[i + 1]) & (COLOR | CRT);
        else if (!strcmp(argv[i], "--exact")) saver_exact = atoi(argv[i + 1]);
        else if (!strcmp(argv[i], "--sound")) sound = atoi(argv[i + 1]);
        else if (!strcmp(argv[i], "--blank")) blank = atoi(argv[i + 1]);
        else if (!strcmp(argv[i], "--monitor")) monitor = argv[i + 1];
        else give_up("unknown option");
    }
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (!(display = wl_display_connect(NULL))) give_up("no Wayland display");
    wl_registry_add_listener(wl_display_get_registry(display), &registry_events, NULL);
    wl_display_roundtrip(display);
    wl_display_roundtrip(display);              /* names and sizes of the screens */
    if (!compositor || !shm || !shell || !viewporter) give_up("this desktop has no layer-shell or viewporter");
    if (!num_outputs) give_up("no screen");
    front = &outputs[0];
    for (int i = 0; i < num_outputs; i++) if (!strcmp(outputs[i].label, monitor)) front = &outputs[i];
    started_at = now_ms();

    static Buffer black;
    add_buffers(&black, 1, 1, 1);
    for (int i = 0; i < num_outputs; i++) if (&outputs[i] == front || blank) add_surface(&outputs[i]);
    for (int i = 0; i < num_outputs; i++) {
        Output *o = &outputs[i];
        while (o->surface && !o->configured) if (wl_display_dispatch(display) < 0) give_up("no surface");
        if (!o->surface || o == front) continue;
        wl_surface_attach(o->surface, black.buffer, 0, 0);
        wl_surface_commit(o->surface);
    }
    int w = front->width, h = front->height;
    if (w < 1 || h < 1 || w > 16384 || h > 16384) give_up("strange screen size");
    add_buffers(buffers, BUFFERS, w, h);
    canvas = SDL_CreateRGBSurfaceWithFormat(0, w, h, 32, SDL_PIXELFORMAT_ARGB8888);
    if (canvas) renderer = SDL_CreateSoftwareRenderer(canvas);
    if (renderer) pixels = new_texture(DOTS, LINES, SDL_BLENDMODE_NONE, SDL_ScaleModeNearest);
    if (!pixels) give_up(SDL_GetError());

    if (sound) {
        SDL_AudioSpec want = {.freq = RATE, .format = AUDIO_F32SYS, .channels = 1, .samples = 256,
                              .callback = audio_callback};
        SDL_SetHint(SDL_HINT_APP_NAME, "Snake Byte");
        SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1");  /* or SIGTERM would not end the program */
        if (SDL_InitSubSystem(SDL_INIT_AUDIO) == 0) audio = SDL_OpenAudioDevice(NULL, 0, &want, NULL, 0);
        if (audio) SDL_PauseAudioDevice(audio, 0);
        else fprintf(stderr, "snakebyte-saver: no sound: %s\n", SDL_GetError());
    }
    unpack_title();
    load_settings();                            /* for the high score */
    view = look;
    demo_muted = !sound;
    rnd = (int)(time(NULL) % (time_t)(sizeof random_table - 1));
    play_forever();
}
