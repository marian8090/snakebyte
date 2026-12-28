/* Draws the app icon, a snake about to eat an apple, with the game's own shapes:
 * icon <folder.iconset> */
#define SNAKEBYTE_NO_MAIN
#include "main.m"

enum { CELLS_X = 12, CELLS_Y = 18 };            /* square: a cell is 14 x 28/3 */

int main(int argc, char **argv)
{
    if (argc < 2) return 1;
    @autoreleasepool {
        static const int path[] = {RIGHT, RIGHT, RIGHT, RIGHT, RIGHT, RIGHT, UP, UP, UP, UP, LEFT, LEFT, LEFT,
                                   LEFT, LEFT, UP, UP, UP, UP, RIGHT, RIGHT, RIGHT};
        const int n = sizeof path / sizeof *path;
        int x = 2, y = 13;
        view = COLOR;
        for (int i = 0; i < n; i++) {           /* shapes as in run_snake() and move_tail() */
            int turn = i ? (path[i] - path[i - 1]) & 3 : 0;
            draw_cell(i ? path[i - 1] + (turn == 1 ? 0x04 : turn == 3 ? 0x10 : 0x08) : 0x0C + path[0], 12, x, y);
            x += dir_dx[path[i]];
            y += dir_dy[path[i]];
        }
        draw_cell(path[n - 1], 12, x, y);
        draw_cell(SHAPE_APPLE, 9, x + 3, y);
        draw_dots();

        CGColorSpaceRef rgb_space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        const CGBitmapInfo info = (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little;
        CGContextRef dots = CGBitmapContextCreate(rgb, DOTS, LINES, 8, DOTS * 4, rgb_space, info);
        CGImageRef all = CGBitmapContextCreateImage(dots);
        CGImageRef part = CGImageCreateWithImageInRect(all, CGRectMake(0, 0, CELLS_X * 14, CELLS_Y * 4));
        NSString *dir = @(argv[1]);
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        for (int size = 16; size <= 1024; size *= 2) {
            CGContextRef c = CGBitmapContextCreate(NULL, (size_t)size, (size_t)size, 8, 0, rgb_space, info);
            double edge = size * 100 / 1024.0, side = size - 2 * edge, radius = side * 0.225;
            CGRect box = CGRectMake(edge, edge, side, side);
            CGPathRef shape = CGPathCreateWithRoundedRect(box, radius, radius, NULL);
            CGContextAddPath(c, shape);
            CGContextClip(c);
            CGContextSetRGBFillColor(c, 0, 0, 0, 1);
            CGContextFillRect(c, box);
            CGContextSetInterpolationQuality(c, size > 256 ? kCGInterpolationNone : kCGInterpolationHigh);
            CGContextDrawImage(c, CGRectInset(box, side * 0.04, side * 0.04), part);
            NSBitmapImageRep *image = [[NSBitmapImageRep alloc] initWithCGImage:CGBitmapContextCreateImage(c)];
            NSData *png = [image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            if (size <= 512) [png writeToFile:[dir stringByAppendingFormat:@"/icon_%dx%d.png", size, size] atomically:YES];
            if (size >= 32) [png writeToFile:[dir stringByAppendingFormat:@"/icon_%dx%d@2x.png", size / 2, size / 2] atomically:YES];
        }
    }
    return 0;
}
