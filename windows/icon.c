/* Draws the app icon, the cobra of the title picture in pure green, as on the Mac
 * (mac/icon.m) but without the empty border that Mac icons have: icon <file.ico> */
#define SNAKEBYTE_NO_MAIN
#include "main.c"
#include <objidl.h>
#include <wincodec.h>

/* The part of the picture to show, in dots and lines. A line is 7/3 as high as a
 * dot is wide, so this is square. */
enum { CROP_X = 350, CROP_Y = 15, CROP_W = 210, CROP_H = CROP_W * 3 / 7 };
enum { FINE = 32 };                             /* samples across a pixel */

static bool inside(double x, double y)          /* a square of side 1 with round corners */
{
    const double r = 0.225;
    double dx = fmax(fabs(x - 0.5) - (0.5 - r), 0), dy = fmax(fabs(y - 0.5) - (0.5 - r), 0);
    return dx * dx + dy * dy <= r * r;
}

static void draw_icon(uint32_t *out, int size)
{
    const double over = 8 / 824.0;              /* the picture goes this far beyond each edge */
    for (int i = 0; i < size * size; i++) {
        int lit = 0, in = 0;
        for (int s = 0; s < FINE * FINE; s++) {
            double x = (i % size + (s % FINE + 0.5) / FINE) / size, y = (i / size + (s / FINE + 0.5) / FINE) / size;
            int dot = CROP_X + (int)((x + over) / (1 + 2 * over) * CROP_W);
            int line = CROP_Y + (int)((y + over) / (1 + 2 * over) * CROP_H);
            lit += (rgb[line][dot] & 0xFFFFFF) != 0;
            in += inside(x, y);
        }
        const int all = FINE * FINE;
        out[i] = (uint32_t)((255 * in + all / 2) / all) << 24 | (uint32_t)((255 * lit + all / 2) / all) << 8;
    }
}

static void check(HRESULT r)
{
    if (SUCCEEDED(r)) return;
    fprintf(stderr, "icon: error %08lx\n", (unsigned long)r);
    exit(1);
}

/* Returns the number of bytes written to `f`. */
static uint32_t write_png(IWICImagingFactory *wic, uint32_t *pixels, UINT size, FILE *f)
{
    IStream *s;
    IWICBitmapEncoder *encoder;
    IWICBitmapFrameEncode *frame;
    WICPixelFormatGUID format = GUID_WICPixelFormat32bppBGRA;
    HGLOBAL memory;
    check(CreateStreamOnHGlobal(NULL, TRUE, &s));
    check(IWICImagingFactory_CreateEncoder(wic, &GUID_ContainerFormatPng, NULL, &encoder));
    check(IWICBitmapEncoder_Initialize(encoder, s, WICBitmapEncoderNoCache));
    check(IWICBitmapEncoder_CreateNewFrame(encoder, &frame, NULL));
    check(IWICBitmapFrameEncode_Initialize(frame, NULL));
    check(IWICBitmapFrameEncode_SetSize(frame, size, size));
    check(IWICBitmapFrameEncode_SetPixelFormat(frame, &format));
    if (!IsEqualGUID(&format, &GUID_WICPixelFormat32bppBGRA)) check(E_FAIL);
    check(IWICBitmapFrameEncode_WritePixels(frame, size, size * 4, size * size * 4, (BYTE *)pixels));
    check(IWICBitmapFrameEncode_Commit(frame));
    check(IWICBitmapEncoder_Commit(encoder));
    STATSTG st;
    check(IStream_Stat(s, &st, STATFLAG_NONAME));
    check(GetHGlobalFromStream(s, &memory));
    uint32_t bytes = (uint32_t)st.cbSize.QuadPart;
    fwrite(GlobalLock(memory), 1, bytes, f);
    GlobalUnlock(memory);
    return bytes;
}

int main(int argc, char **argv)
{
    static const int sizes[] = {16, 20, 24, 32, 40, 48, 64, 96, 128, 256};
    enum { SIZES = sizeof sizes / sizeof sizes[0] };
#pragma pack(push, 1)
    struct { uint16_t zero, type, count; } head = {0, 1, SIZES};
    struct { uint8_t w, h, colors, zero; uint16_t planes, bits; uint32_t bytes, at; } entry[SIZES];
#pragma pack(pop)
    static uint32_t pixels[256 * 256];
    FILE *f = argc < 2 ? NULL : fopen(argv[1], "wb");
    IWICImagingFactory *wic;
    if (!f) return 1;
    CoInitializeEx(NULL, COINIT_MULTITHREADED);
    check(CoCreateInstance(&CLSID_WICImagingFactory, NULL, CLSCTX_INPROC_SERVER, &IID_IWICImagingFactory, (void **)&wic));

    unpack_title();
    show_title = true;
    draw_dots();
    fseek(f, sizeof head + sizeof entry, SEEK_SET);
    for (int i = 0; i < SIZES; i++) {
        uint32_t at = (uint32_t)ftell(f);
        draw_icon(pixels, sizes[i]);
        uint32_t bytes = write_png(wic, pixels, (UINT)sizes[i], f);
        entry[i].w = entry[i].h = (uint8_t)sizes[i];    /* 0 means 256 */
        entry[i].colors = entry[i].zero = 0;
        entry[i].planes = 1;
        entry[i].bits = 32;
        entry[i].bytes = bytes;
        entry[i].at = at;
    }
    rewind(f);
    fwrite(&head, sizeof head, 1, f);
    fwrite(entry, sizeof entry, 1, f);
    return fclose(f) ? 1 : 0;
}
