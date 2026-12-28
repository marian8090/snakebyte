/* Snake Byte for Windows. The game is c/snakebyte.c, included below. This file
 * does what SDL does for the other versions: window, keys, picture and sound,
 * with nothing but Windows itself.
 *
 * Nothing runs unless there is something to do: the game sleeps until a key or
 * the next move, draws only the part of the picture that changed, and lets go of the
 * sound card when it has been silent for a while. There is one thread, except while
 * the sound card is being opened, and no 3D device: a move changes so little that starting the graphics chip costs more.
 */
#define WIN32_LEAN_AND_MEAN
#ifndef UNICODE
#define UNICODE
#endif
#define COBJMACROS
#include <initguid.h>
#include <windows.h>
#include <audioclient.h>
#include <dwmapi.h>
#include <imm.h>
#include <mmdeviceapi.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

/* ------------------------------------------------------------------ */
/* The few SDL names the game uses                                     */

typedef int SDL_Keycode, SDL_Scancode;
typedef struct { int x, y, w, h; } SDL_Rect;
#define SDL_max max
#define SDL_min min

/* Letters and digits are characters. Other keys are virtual key codes, moved out
 * of the way of the letters. */
#define KEY(vk) (0x100 | (vk))
enum {
    SDLK_ESCAPE = KEY(VK_ESCAPE), SDLK_SPACE = KEY(VK_SPACE), SDLK_0 = '0', SDLK_4 = '4',
    SDLK_a = 'a', SDLK_c = 'c', SDLK_d = 'd', SDLK_m = 'm', SDLK_n = 'n', SDLK_q = 'q',
    SDLK_r = 'r', SDLK_s = 's', SDLK_v = 'v', SDLK_w = 'w',
    SDLK_UP = KEY(VK_UP), SDLK_DOWN = KEY(VK_DOWN), SDLK_LEFT = KEY(VK_LEFT), SDLK_RIGHT = KEY(VK_RIGHT),
    SDLK_F11 = KEY(VK_F11), SDLK_PAUSE = KEY(VK_PAUSE)
};
/* Hardware key codes. Those of the number pad are not in order, so key_code()
 * makes up its own. */
enum {
    SDL_SCANCODE_0 = 0x0B, SDL_SCANCODE_1 = 0x02, SDL_SCANCODE_4 = 0x05,
    SDL_SCANCODE_KP_0 = 0x1000, SDL_SCANCODE_KP_1, SDL_SCANCODE_KP_4 = SDL_SCANCODE_KP_1 + 3
};

static bool full_screen(void);
static void toggle_full_screen(void);
static void present(void);
static double now_ms(void);
static void lock_audio(void) {}         /* only one thread uses the sounds */
static void unlock_audio(void);

#define SNAKEBYTE_NO_SDL
#include "../c/snakebyte.c"

static double now_ms(void)
{
    static double per_ms;
    LARGE_INTEGER t;
    if (per_ms == 0) {
        QueryPerformanceFrequency(&t);
        per_ms = (double)t.QuadPart / 1000;
    }
    QueryPerformanceCounter(&t);
    return (double)t.QuadPart / per_ms;
}

/* ------------------------------------------------------------------ */
/* Sound: Windows gets each sound as a whole, once, when it begins. So no  */
/* thread has to wake up a hundred times a second to feed it.             */

/* The first sound waits for LEAD ms, so that the next ones arrive in time. If more
 * than LEAD + SLACK is waiting, sound has fallen behind the picture. */
enum { LEAD = 20, SLACK = 40, BUFFER_MS = 2000 };

static IMMDeviceEnumerator *devices;
static IAudioClient *speaker;
static IAudioRenderClient *speaker_buffer;
static UINT32 speaker_size;
static int speaker_rate;
static bool speaker_on;
static volatile LONG new_speaker;       /* the user chose another sound device */
static volatile LONG opening;           /* open_speaker() runs; keep off the speaker */

static HRESULT STDMETHODCALLTYPE note_query(IMMNotificationClient *me, REFIID id, void **out)
{
    bool known = IsEqualIID(id, &IID_IUnknown) || IsEqualIID(id, &IID_IMMNotificationClient);
    *out = known ? me : NULL;
    return known ? S_OK : E_NOINTERFACE;
}
static ULONG STDMETHODCALLTYPE note_ref(IMMNotificationClient *me) { (void)me; return 1; }
static HRESULT STDMETHODCALLTYPE note_state(IMMNotificationClient *me, LPCWSTR id, DWORD state)
{
    (void)me, (void)id, (void)state;
    return S_OK;
}
static HRESULT STDMETHODCALLTYPE note_device(IMMNotificationClient *me, LPCWSTR id) { (void)me, (void)id; return S_OK; }
static HRESULT STDMETHODCALLTYPE note_default(IMMNotificationClient *me, EDataFlow flow, ERole role, LPCWSTR id)
{
    (void)me, (void)id;
    if (flow == eRender && role == eConsole) InterlockedExchange(&new_speaker, 1);
    return S_OK;
}
static HRESULT STDMETHODCALLTYPE note_property(IMMNotificationClient *me, LPCWSTR id, const PROPERTYKEY key)
{
    (void)me, (void)id, (void)key;
    return S_OK;
}
static IMMNotificationClientVtbl note_calls = {note_query, note_ref, note_ref, note_state, note_device,
                                               note_device, note_default, note_property};
static IMMNotificationClient note = {&note_calls};

static void close_speaker(void)
{
    if (speaker_buffer) IAudioRenderClient_Release(speaker_buffer);
    if (speaker) IAudioClient_Release(speaker);
    speaker_buffer = NULL;
    speaker = NULL;
    speaker_on = false;
}

static bool open_speaker(void)
{
    IMMDevice *device = NULL;
    WAVEFORMATEX *mix = NULL;
    close_speaker();
    InterlockedExchange(&new_speaker, 0);
    if (!devices) {
        if (FAILED(CoCreateInstance(&CLSID_MMDeviceEnumerator, NULL, CLSCTX_ALL, &IID_IMMDeviceEnumerator,
                                    (void **)&devices))) return false;
        IMMDeviceEnumerator_RegisterEndpointNotificationCallback(devices, &note);
    }
    if (FAILED(IMMDeviceEnumerator_GetDefaultAudioEndpoint(devices, eRender, eConsole, &device))) return false;
    bool ok = SUCCEEDED(IMMDevice_Activate(device, &IID_IAudioClient, CLSCTX_ALL, NULL, (void **)&speaker))
           && SUCCEEDED(IAudioClient_GetMixFormat(speaker, &mix));
    if (ok) {
        /* The device's own rate, so that nothing has to be resampled. */
        WAVEFORMATEX f = {.wFormatTag = WAVE_FORMAT_IEEE_FLOAT, .nChannels = 1, .nSamplesPerSec = mix->nSamplesPerSec,
                          .nAvgBytesPerSec = mix->nSamplesPerSec * sizeof(float), .nBlockAlign = sizeof(float),
                          .wBitsPerSample = 8 * sizeof(float)};
        speaker_rate = (int)f.nSamplesPerSec;
        ok = SUCCEEDED(IAudioClient_Initialize(speaker, AUDCLNT_SHAREMODE_SHARED,
                                               AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY,
                                               BUFFER_MS * 10000LL, 0, &f, NULL))
          && SUCCEEDED(IAudioClient_GetBufferSize(speaker, &speaker_size))
          && SUCCEEDED(IAudioClient_GetService(speaker, &IID_IAudioRenderClient, (void **)&speaker_buffer));
    }
    CoTaskMemFree(mix);
    IMMDevice_Release(device);
    if (!ok) close_speaker();
    return ok;
}

static DWORD WINAPI opener(void *arg)
{
    (void)arg;
    if (SUCCEEDED(CoInitializeEx(NULL, COINIT_MULTITHREADED))) {
        open_speaker();
        CoUninitialize();
    }
    InterlockedExchange(&opening, 0);
    return 0;
}

/* Opening can take half a second, so the game does not wait for it. */
static void start_opening(void)
{
    InterlockedExchange(&opening, 1);
    HANDLE thread = CreateThread(NULL, 0, opener, NULL, 0, NULL);
    if (thread) CloseHandle(thread);
    else InterlockedExchange(&opening, 0);
}

static void stop_speaker(void)
{
    if (!speaker_on) return;
    speaker_on = false;
    IAudioClient_Stop(speaker);
    IAudioClient_Reset(speaker);
}

/* Hand over all of `playing`. False if the sound device is gone. */
static bool hand_over(void)
{
    UINT32 waiting = 0, lead = 0;
    int ms = speaker_rate / 1000;
    BYTE *out;
    if (FAILED(IAudioClient_GetCurrentPadding(speaker, &waiting))) return false;
    if (waiting > (UINT32)((LEAD + SLACK) * ms)) {
        stop_speaker();
        waiting = 0;
    }
    if (waiting == 0) lead = (UINT32)(LEAD * ms);

    double total = play_left;
    for (int i = play_pos + 1; i < playing.count; i++) total += playing.wait[i];
    if (play_pos < playing.count) total += playing.tail;
    UINT32 count = (UINT32)min(total * speaker_rate / CPU_HZ, speaker_size - waiting - lead);
    if (FAILED(IAudioRenderClient_GetBuffer(speaker_buffer, lead + count, &out))) return false;
    memset(out, 0, lead * sizeof(float));
    render_sound((float *)out + lead, (int)count, speaker_rate);
    /* A device that is slow to start leaves too much waiting. Catch up by cutting the
     * silence at the end, from 10 ms after the last click. */
    double silence = playing.tail * (double)speaker_rate / CPU_HZ - 10 * ms;
    double extra = (double)waiting - LEAD * ms;
    if (silence > 0 && extra > 0) count -= (UINT32)min(min(silence, extra), count);
    if (FAILED(IAudioRenderClient_ReleaseBuffer(speaker_buffer, lead + count, 0))) return false;
    if (!speaker_on) speaker_on = SUCCEEDED(IAudioClient_Start(speaker));
    return speaker_on;
}

static void unlock_audio(void)
{
    static double retry;
    bool heard = false;
    if (!opening) {
        if (in_demo() ? demo_muted : muted) {
            stop_speaker();
        } else {
            heard = speaker && !new_speaker && hand_over();
            if (!heard && (new_speaker || now_ms() >= retry)) {
                retry = now_ms() + 3000;        /* perhaps there is no sound device */
                start_opening();
            }
        }
    }
    if (!heard) {
        play_pos = playing.count;
        play_left = 0;
    }
}

static bool sound_over(void)
{
    UINT32 waiting = 0;
    return FAILED(IAudioClient_GetCurrentPadding(speaker, &waiting)) || waiting == 0;
}

/* ------------------------------------------------------------------ */
/* Picture                                                             */

static HWND window;
typedef struct { int from, to; } Span;  /* `to` is the first one not included */
static uint32_t wide[2][MAX_W];         /* lines as wide as the picture; line y is in wide[y & 1] */
static int wide_line[2];
static int16_t glow[2][MAX_W * 4];      /* the same for the glow, in 1/64 */
static int glow_line[2];
static uint8_t row_light[MAX_W];        /* brightness of each row of the CRT look */

/* Pixel `i` of `size` shows `count` dots or lines: `a`, or a mix with `b`, the next one,
 * if it lies across their edge. `part` is that of `b`, in 1/256. */
typedef struct { int a, b, part; } Mix;
static Mix across[MAX_W], glow_across[MAX_W];

static Mix mix_edge(int i, int size, int count)
{
    double scale = (double)size / count, at = (i + 0.5) / scale, edge = floor(at + 0.5);
    double part = fmin(fmax((at - edge) * scale + 0.5, 0), 1);
    int b = (int)edge;
    return (Mix){max(b - 1, 0), min(b, count - 1), (int)(256 * part + 0.5)};
}

/* The same for smooth scaling, from the center of one to the center of the next. */
static Mix mix_smooth(int i, int size, int count)
{
    double at = fmin(fmax((i + 0.5) * count / size - 0.5, 0), count - 1);
    int a = (int)at;
    return (Mix){a, min(a + 1, count - 1), (int)(256 * (at - a) + 0.5)};
}

static const uint32_t *plain_line(int y, Span s)
{
    uint32_t *out = wide[y & 1];
    if (wide_line[y & 1] == y) return out;
    wide_line[y & 1] = y;
    for (int x = s.from; x < s.to; x++) {
        const Mix *m = &across[x];
        uint32_t a = rgb[y][m->a], b = rgb[y][m->b], q = (uint32_t)m->part, p = 256 - q;
        if (a != b)
            a = (((a & 0xFF00FF) * p + (b & 0xFF00FF) * q + 0x800080) >> 8 & 0xFF00FF)
              | (((a & 0x00FF00) * p + (b & 0x00FF00) * q + 0x008000) >> 8 & 0x00FF00);
        out[x] = a;
    }
    return out;
}

/* Columns `s` of row `y` of a picture `h` high. */
static void plain_row(int y, uint32_t *out, Span s, int h)
{
    Mix m = mix_edge(y, h, LINES);
    if (m.part == 0 || m.part == 256 || m.a == m.b) {
        memcpy(out, plain_line(m.part ? m.b : m.a, s) + s.from, sizeof *out * (size_t)(s.to - s.from));
        return;
    }
    const uint8_t *a = (const uint8_t *)(plain_line(m.a, s) + s.from);
    const uint8_t *b = (const uint8_t *)(plain_line(m.b, s) + s.from);
    uint8_t *to = (uint8_t *)out;
    uint16_t q = (uint16_t)m.part, p = (uint16_t)(256 - m.part);
    for (int i = 0; i < 4 * (s.to - s.from); i++) to[i] = (uint8_t)((uint16_t)(a[i] * p + b[i] * q + 128) >> 8);
}

static const int16_t *wide_glow(int y, Span s)
{
    int16_t *out = glow[y & 1];
    if (glow_line[y & 1] == y) return out;
    glow_line[y & 1] = y;
    for (int x = s.from; x < s.to; x++) {
        const Mix *m = &glow_across[x];
        uint32_t a = halo[y][m->a], b = halo[y][m->b];
        for (int i = 0; i < 4; i++)
            out[4 * x + i] = (int16_t)(((int)(a >> 8 * i & 255) * (256 - m->part) + (int)(b >> 8 * i & 255) * m->part) >> 2);
    }
    return out;
}

/* The same steps, with the same rounding, as draw_crt(). */
static void crt_row(int y, uint32_t *out, Span s, int h)
{
    int line = (2 * y + 1) * LINES / (2 * h);
    if (wide_line[line & 1] != line) {
        wide_line[line & 1] = line;
        draw_beam(line, wide[line & 1], s.from, s.to);
    }
    Mix m = mix_smooth(y, h, GLOW_H);
    const int16_t *g0 = wide_glow(m.a, s) + 4 * s.from, *g1 = wide_glow(m.b, s) + 4 * s.from;
    const uint8_t *from = (const uint8_t *)(wide[line & 1] + s.from);
    uint8_t *to = (uint8_t *)out;
    uint16_t light = row_light[y];
    int16_t part = (int16_t)min(m.part * 128, 32767);
    for (int i = 0; i < 4 * (s.to - s.from); i++) {
        uint16_t lit = (uint16_t)(from[i] * light + 128);
        lit = (uint16_t)((uint16_t)(lit + (lit >> 8)) >> 8);
        int16_t more = (int16_t)(((int16_t)((g1[i] - g0[i]) * 2) * part) >> 16);
        uint16_t sum = (uint16_t)(lit + ((uint16_t)(g0[i] + more + 32) >> 6));
        to[i] = (uint8_t)(sum > 255 ? 255 : sum);
    }
}

/* A part of the picture that is drawn again, and what is in it. */
typedef struct { Span x, y; const uint32_t *from; } Patch;

static Span join(Span a, Span b)
{
    if (a.from >= a.to) return b;
    if (b.from >= b.to) return a;
    return (Span){min(a.from, b.from), max(a.to, b.to)};
}

/* The pixels, of `size`, that show `from` to `to` of `count` dots or lines. */
static Span pixels_of(double from, double to, int size, int count)
{
    return (Span){max((int)floor(from * size / count), 0), min((int)ceil(to * size / count), size)};
}

/* Which dots changed in each line. All of them if `all`. */
static void find_changes(Span *dots, bool all)
{
    static uint8_t shown[LINES][GRID];
    for (int y = 0; y < LINES; y++) {
        const uint8_t *row = show_title ? title[y] : screen[y];
        int a = 0, b = GRID;
        if (!all) {
            while (a < GRID && row[a] == shown[y][a]) a++;
            while (b > a && row[b - 1] == shown[y][b - 1]) b--;
        }
        memcpy(shown[y], row, GRID);
        /* A byte also changes the colors next to it, and may be shifted by a dot. */
        dots[y] = a < b ? (Span){a * 14 - 4, b * 14 + 4} : (Span){0, 0};
    }
}

static void show_patch(HDC dc, const SDL_Rect *r, const Patch *p)
{
    int w = p->x.to - p->x.from, h = p->y.to - p->y.from;
    BITMAPINFO b = {.bmiHeader = {.biSize = sizeof b.bmiHeader, .biWidth = w, .biHeight = -h,
                                  .biPlanes = 1, .biBitCount = 32, .biCompression = BI_RGB}};
    SetDIBitsToDevice(dc, r->x + p->x.from, r->y + p->y.from, (DWORD)w, (DWORD)h, 0, 0, 0, (UINT)h,
                      p->from, &b, DIB_RGB_COLORS);
}

/* Draw what changed, or everything. */
static void draw_picture(HDC dc, bool all)
{
    enum { MAX_H = MAX_W, KEEP = 4 << 20 };
    static SDL_Rect old;
    static int old_look = -1;
    static Span rows[MAX_H];                    /* columns to draw in each row */
    static uint32_t *buffer;
    static size_t buffer_size;

    RECT c;
    GetClientRect(window, &c);
    SDL_Rect r = picture_rect(min(c.right, MAX_W), min(c.bottom, MAX_H), full_screen());
    if (r.w < 1 || r.h < 1) return;
    if (r.w != old.w) {
        for (int x = 0; x < r.w; x++) {
            across[x] = mix_edge(x, r.w, DOTS);
            glow_across[x] = mix_smooth(x, r.w, GLOW_W);
        }
        mix_columns(r.w);
    }
    if (r.h != old.h)
        for (int y = 0; y < r.h; y++) row_light[y] = (uint8_t)(255 * beam_light(y, r.h));
    int look = view | show_title << 2;
    if (memcmp(&r, &old, sizeof r) || look != old_look || redraw_all) all = true;
    old = r;
    old_look = look;
    bool crt = (view & CRT) && r.w >= DOTS && r.h >= LINES;

    Span dots[LINES];
    find_changes(dots, all);
    draw_dots();
    memset(pixels_old, false, sizeof pixels_old);
    if (crt) {
        draw_glow();
        memset(beam_old, false, sizeof beam_old);
        memset(halo_old, false, sizeof halo_old);
    }
    for (int y = 0; y < r.h; y++) rows[y] = all ? (Span){0, r.w} : (Span){0, 0};
    for (int y = 0; y < LINES && !all; y++) {
        if (dots[y].from >= dots[y].to) continue;
        /* The glow reaches 3 of its rows and columns further, and is smoothed over 1 more. */
        double side = crt ? 4 * (GLOW_R + 2) : 0, above = crt ? 2 * (GLOW_R + 2) : 0;
        Span x = pixels_of(dots[y].from - side, dots[y].to + side, r.w, DOTS);
        Span to = pixels_of(y - above, y + 1 + above, r.h, LINES);
        for (int i = to.from; i < to.to; i++) rows[i] = join(rows[i], x);
    }

    /* Rows that follow each other make one patch. */
    Patch patches[LINES];                       /* there is a line between any two */
    int count = 0;
    size_t size = 0;
    for (int y = 0; y < r.h; y++) {
        if (rows[y].from >= rows[y].to) continue;
        Patch *p = &patches[count++];
        *p = (Patch){.x = {0, 0}, .y = {y, y}};
        while (y < r.h && rows[y].from < rows[y].to) p->x = join(p->x, rows[y++]);
        p->y.to = y;
        size += (size_t)(p->x.to - p->x.from) * (size_t)(y - p->y.from);
    }
    if (size > buffer_size) {
        free(buffer);
        buffer = malloc(size * sizeof *buffer);
        buffer_size = buffer ? size : 0;
        if (!buffer) return;
    }

    /* First work out everything, then show it, so that it appears at once. */
    uint32_t *out = buffer;
    for (Patch *p = patches; p < patches + count; p++) {
        wide_line[0] = wide_line[1] = glow_line[0] = glow_line[1] = -1;
        p->from = out;
        for (int y = p->y.from; y < p->y.to; y++) {
            if (crt) crt_row(y, out, p->x, r.h);
            else plain_row(y, out, p->x, r.h);
            out += p->x.to - p->x.from;
        }
    }
    if (all) {
        HBRUSH black = GetStockObject(BLACK_BRUSH);
        FillRect(dc, &(RECT){0, 0, c.right, r.y}, black);
        FillRect(dc, &(RECT){0, r.y + r.h, c.right, c.bottom}, black);
        FillRect(dc, &(RECT){0, r.y, r.x, r.y + r.h}, black);
        FillRect(dc, &(RECT){r.x + r.w, r.y, c.right, r.y + r.h}, black);
    }
    for (Patch *p = patches; p < patches + count; p++) show_patch(dc, &r, p);
    if (buffer_size * sizeof *buffer > KEEP) {  /* whole pictures are rare */
        free(buffer);
        buffer = NULL;
        buffer_size = 0;
    }
}

/* ------------------------------------------------------------------ */
/* Window                                                              */

static bool full, screen_off, cursor_hidden;

static bool full_screen(void) { return full; }

static bool visible(void)
{
    DWORD cloaked = 0;                          /* on another virtual desktop */
    DwmGetWindowAttribute(window, DWMWA_CLOAKED, &cloaked, sizeof cloaked);
    return !IsIconic(window) && !cloaked && !screen_off;
}

static bool in_background(void) { return GetForegroundWindow() != window || !visible(); }

static void present(void)
{
    dirty = false;
    if (IsIconic(window)) return;               /* WM_PAINT follows when it shows again */
    HDC dc = GetDC(window);
    draw_picture(dc, false);
    GdiFlush();
    ReleaseDC(window, dc);
}

static void toggle_full_screen(void)
{
    static WINDOWPLACEMENT place = {.length = sizeof place};
    LONG style = GetWindowLongW(window, GWL_STYLE);
    if (!full) {
        MONITORINFO m = {.cbSize = sizeof m};
        if (!GetWindowPlacement(window, &place)
            || !GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &m)) return;
        full = true;
        SetWindowLongW(window, GWL_STYLE, style & ~WS_OVERLAPPEDWINDOW);
        SetWindowPos(window, HWND_TOP, m.rcMonitor.left, m.rcMonitor.top, m.rcMonitor.right - m.rcMonitor.left,
                     m.rcMonitor.bottom - m.rcMonitor.top, SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
    } else {
        full = false;
        SetWindowLongW(window, GWL_STYLE, style | WS_OVERLAPPEDWINDOW);
        SetWindowPlacement(window, &place);
        SetWindowPos(window, NULL, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
    }
    InvalidateRect(window, NULL, FALSE);
}

/* Size of a window whose inside is w x h at 100% scaling. */
static SIZE outer_size(int w, int h)
{
    UINT dpi = GetDpiForWindow(window);
    RECT r = {0, 0, MulDiv(w, (int)dpi, 96), MulDiv(h, (int)dpi, 96)};
    AdjustWindowRectExForDpi(&r, WS_OVERLAPPEDWINDOW, FALSE, 0, dpi);
    return (SIZE){r.right - r.left, r.bottom - r.top};
}

static LRESULT CALLBACK on_message(HWND w, UINT message, WPARAM wp, LPARAM lp)
{
    static LPARAM mouse;
    switch (message) {
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: {
        PAINTSTRUCT p;
        dirty = false;
        draw_picture(BeginPaint(w, &p), true);
        EndPaint(w, &p);
        return 0;
    }
    case WM_GETMINMAXINFO:
        if (window && !full) {
            SIZE s = outer_size(400, 320);
            ((MINMAXINFO *)lp)->ptMinTrackSize = (POINT){s.cx, s.cy};
        }
        return 0;
    case WM_DPICHANGED: {
        const RECT *r = (const RECT *)lp;
        if (!full) SetWindowPos(w, NULL, r->left, r->top, r->right - r->left, r->bottom - r->top, SWP_NOZORDER | SWP_NOACTIVATE);
        return 0;
    }
    case WM_DISPLAYCHANGE:
        if (full) {                             /* fill the screen again */
            MONITORINFO m = {.cbSize = sizeof m};
            if (GetMonitorInfoW(MonitorFromWindow(w, MONITOR_DEFAULTTONEAREST), &m))
                SetWindowPos(w, NULL, m.rcMonitor.left, m.rcMonitor.top, m.rcMonitor.right - m.rcMonitor.left,
                             m.rcMonitor.bottom - m.rcMonitor.top, SWP_NOZORDER | SWP_NOACTIVATE);
        }
        return 0;
    case WM_SETCURSOR:                          /* hidden by a key until the mouse moves */
        if (!cursor_hidden || LOWORD(lp) != HTCLIENT) break;
        SetCursor(NULL);
        return TRUE;
    case WM_MOUSEMOVE:
        if (lp != mouse && cursor_hidden) {     /* Windows also sends this without a move */
            cursor_hidden = false;
            SetCursor(LoadCursorW(NULL, IDC_ARROW));
        }
        mouse = lp;
        return 0;
    case WM_POWERBROADCAST:
        if (wp == PBT_POWERSETTINGCHANGE) {
            const POWERBROADCAST_SETTING *s = (const POWERBROADCAST_SETTING *)lp;
            if (IsEqualGUID(&s->PowerSetting, &GUID_CONSOLE_DISPLAY_STATE)) screen_off = s->Data[0] == 0;
        }
        return TRUE;
    case WM_ENDSESSION:
        if (wp) update_high_score();
        return 0;
    case WM_CLOSE: quit_game(); return 0;
    }
    return DefWindowProcW(w, message, wp, lp);
}

/* A window that comes back from another virtual desktop gets no message, so ask for one. */
static void CALLBACK on_uncloak(HWINEVENTHOOK hook, DWORD event, HWND w, LONG object, LONG child, DWORD thread, DWORD ms)
{
    (void)hook, (void)event, (void)object, (void)child, (void)thread, (void)ms;
    if (w == window) PostMessageW(w, WM_NULL, 0, 0);
}

static int key_code(LPARAM lp)
{
    static const uint8_t pad[5] = {0x52, 0x4F, 0x50, 0x51, 0x4B};       /* 0 to 4 */
    int code = HIWORD(lp) & 0xFF;
    if (HIWORD(lp) & KF_EXTENDED) return 0xE000 | code;
    for (int i = 0; i < 5; i++)
        if (code == pad[i]) return SDL_SCANCODE_KP_0 + i;
    return code;
}

/* Is this message a key for the game? */
static bool read_key(const MSG *m, Key *k)
{
    int vk = (int)m->wParam;
    if (m->message == WM_SYSKEYDOWN && vk == VK_RETURN && !(HIWORD(m->lParam) & KF_REPEAT)) {
        *k = (Key){.sym = SDLK_F11};            /* Alt-Enter, as in other games */
        return true;
    }
    if (m->message != WM_KEYDOWN || HIWORD(m->lParam) & KF_REPEAT) return false;
    if (vk == VK_SHIFT || vk == VK_CONTROL || vk == VK_MENU || vk == VK_LWIN || vk == VK_RWIN) return false;
    if (vk >= VK_BROWSER_BACK && vk <= VK_LAUNCH_APP2) return false;    /* volume and the like */
    k->sym = vk >= 'A' && vk <= 'Z' ? vk + 'a' - 'A' : vk >= '0' && vk <= '9' ? vk : KEY(vk);
    k->code = key_code(m->lParam);
    k->ctrl = GetKeyState(VK_CONTROL) < 0;
    return true;
}

/* Wait up to `ms` for a new key press. May return early without one. */
static bool front_key(double ms, Key *k)
{
    static HANDLE timer;
    if (!timer) {       /* the usual one can be 15 ms late */
        timer = CreateWaitableTimerExW(NULL, NULL, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS);
        if (!timer) timer = CreateWaitableTimerExW(NULL, NULL, 0, TIMER_ALL_ACCESS);
    }
    for (;;) {
        MSG m;
        bool hold = demo_mode && !visible();    /* nobody is watching the demo */
        if (PeekMessageW(&m, NULL, 0, 0, PM_REMOVE)) {
            if (read_key(&m, k)) {
                cursor_hidden = true;
                SetCursor(NULL);
                return true;
            }
            DispatchMessageW(&m);
            if (!hold) return false;
            continue;
        }
        if (hold) ms = INFINITY;
        else if (ms <= 0) return false;
        bool rest = !opening && speaker_on && ms > 2000;
        if (rest) ms = 2000;
        DWORD handles = isinf(ms) ? 0 : 1;
        if (handles) SetWaitableTimer(timer, &(LARGE_INTEGER){.QuadPart = -(LONGLONG)(ms * 1e4)}, 0, NULL, NULL, FALSE);
        DWORD why = MsgWaitForMultipleObjectsEx(handles, &timer, INFINITE, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
        if (rest && why == WAIT_OBJECT_0 && sound_over()) stop_speaker();
        if (!hold) return false;
    }
}

/* The same file as with SDL. */
static void settings_path(char *path, size_t size)
{
    char dir[900];
    DWORD n = GetEnvironmentVariableA("APPDATA", dir, sizeof dir);
    if (n == 0 || n >= sizeof dir) return;
    snprintf(path, size, "%s\\snakebyte", dir);
    CreateDirectoryA(path, NULL);
    snprintf(path, size, "%s\\snakebyte\\highscore", dir);
}

static void open_window(HINSTANCE app)
{
    ImmDisableIME(0);                           /* it would swallow the letters */
    WNDCLASSEXW c = {.cbSize = sizeof c, .style = CS_HREDRAW | CS_VREDRAW, .lpfnWndProc = on_message,
                     .hInstance = app, .hCursor = LoadCursorW(NULL, IDC_ARROW), .lpszClassName = L"SnakeByte",
                     .hIcon = LoadIconW(app, MAKEINTRESOURCEW(1))};
    RegisterClassExW(&c);
    window = CreateWindowExW(0, c.lpszClassName, L"Snake Byte", WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT,
                             CW_USEDEFAULT, CW_USEDEFAULT, NULL, NULL, app, NULL);
    if (!window) {
        MessageBoxW(NULL, L"Cannot open a window.", L"Snake Byte", MB_ICONERROR);
        exit(1);
    }
    /* In the middle of its screen. */
    SIZE s = outer_size(900, 720);
    MONITORINFO m = {.cbSize = sizeof m};
    GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTOPRIMARY), &m);
    int w = min(s.cx, m.rcWork.right - m.rcWork.left), h = min(s.cy, m.rcWork.bottom - m.rcWork.top);
    SetWindowPos(window, NULL, (m.rcWork.left + m.rcWork.right - w) / 2, (m.rcWork.top + m.rcWork.bottom - h) / 2,
                 w, h, SWP_NOZORDER | SWP_NOACTIVATE);

    RegisterPowerSettingNotification(window, &GUID_CONSOLE_DISPLAY_STATE, DEVICE_NOTIFY_WINDOW_HANDLE);
    SetWinEventHook(EVENT_OBJECT_UNCLOAKED, EVENT_OBJECT_UNCLOAKED, NULL, on_uncloak, GetCurrentProcessId(), 0,
                    WINEVENT_OUTOFCONTEXT);
}

#ifndef SNAKEBYTE_NO_MAIN
int WINAPI wWinMain(HINSTANCE app, HINSTANCE before, LPWSTR line, int show)
{
    (void)before, (void)line;
    unpack_title();
    load_settings();
    rnd = (int)(time(NULL) % (time_t)(sizeof random_table - 1));
    open_window(app);
    toggle_full_screen();
    ShowWindow(window, show);
    audio = true;
    CoInitializeEx(NULL, COINIT_MULTITHREADED);
    if (!(demo_muted && muted)) start_opening();
    play_forever();
    return 0;                                   /* never comes here */
}
#endif
