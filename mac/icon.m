/* Draws the app icon, the cobra of the title picture in pure green:
 * icon <folder.iconset> */
#define SNAKEBYTE_NO_MAIN
#include "main.m"

/* The part of the picture to show, in dots and lines. A line is 7/3 as high as a
 * dot is wide, so this is square. */
enum { CROP_X = 350, CROP_Y = 15, CROP_W = 210, CROP_H = CROP_W * 3 / 7 };
enum { BIG = CROP_W * 12 };                     /* whole pixels: 12 a dot, 28 a line */

static CGContextRef canvas(void *pixels, int w, int h)
{
    static CGColorSpaceRef srgb;
    if (!srgb) srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    return CGBitmapContextCreate(pixels, (size_t)w, (size_t)h, 8, (size_t)w * 4, srgb,
                                 (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
}

int main(int argc, char **argv)
{
    if (argc < 2) return 1;
    @autoreleasepool {
        unpack_title();
        show_title = true;
        draw_dots();
        for (int y = 0; y < LINES; y++)
            for (int x = 0; x < DOTS; x++) rgb[y][x] = rgb[y][x] & 0xFFFFFF ? 0xFF00FF00 : 0xFF000000;

        /* Enlarge it exactly, then shrink that smoothly to each size. */
        CGImageRef all = CGBitmapContextCreateImage(canvas(rgb, DOTS, LINES));
        CGContextRef c = canvas(NULL, BIG, BIG);
        CGContextSetInterpolationQuality(c, kCGInterpolationNone);
        CGContextDrawImage(c, CGRectMake(0, 0, BIG, BIG),
                           CGImageCreateWithImageInRect(all, CGRectMake(CROP_X, CROP_Y, CROP_W, CROP_H)));
        CGImageRef cobra = CGBitmapContextCreateImage(c);

        NSString *dir = @(argv[1]);
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        for (int size = 16; size <= 1024; size *= 2) {
            double side = size * 824 / 1024.0, edge = (size - side) / 2, radius = side * 0.225;
            double over = size * 8 / 1024.0;    /* 4 pixels a dot in the largest */
            CGRect box = CGRectMake(edge, edge, side, side);
            c = canvas(NULL, size, size);
            CGContextAddPath(c, CGPathCreateWithRoundedRect(box, radius, radius, NULL));
            CGContextClip(c);
            CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
            CGContextDrawImage(c, CGRectInset(box, -over, -over), cobra);
            NSBitmapImageRep *image = [[NSBitmapImageRep alloc] initWithCGImage:CGBitmapContextCreateImage(c)];
            NSData *png = [image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            if (size <= 512) [png writeToFile:[dir stringByAppendingFormat:@"/icon_%dx%d.png", size, size] atomically:YES];
            if (size >= 32) [png writeToFile:[dir stringByAppendingFormat:@"/icon_%dx%d@2x.png", size / 2, size / 2] atomically:YES];
        }
    }
    return 0;
}
