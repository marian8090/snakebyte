/* Snake Byte for macOS. The game is c/snakebyte.c, included below. This file
 * does what SDL does for the other versions: window, keys, picture and sound,
 * with nothing but the system's own frameworks.
 *
 * Nothing runs unless there is something to do: the game sleeps until a key or
 * the next move, draws only when the picture changed, and lets go of the sound
 * card when it has been silent for a while.
 */
#import <AudioToolbox/AudioToolbox.h>
#import <Cocoa/Cocoa.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <os/lock.h>
#include <time.h>

/* ------------------------------------------------------------------ */
/* The few SDL names the game uses                                     */

typedef int SDL_Keycode, SDL_Scancode;
typedef struct { int x, y, w, h; } SDL_Rect;
#define SDL_max MAX
#define SDL_min MIN

/* Characters, as NSEvent gives them. */
enum {
    SDLK_ESCAPE = 27, SDLK_SPACE = ' ', SDLK_0 = '0', SDLK_4 = '4',
    SDLK_a = 'a', SDLK_c = 'c', SDLK_d = 'd', SDLK_m = 'm', SDLK_n = 'n', SDLK_q = 'q',
    SDLK_r = 'r', SDLK_s = 's', SDLK_v = 'v', SDLK_w = 'w',
    SDLK_UP = NSUpArrowFunctionKey, SDLK_DOWN = NSDownArrowFunctionKey,
    SDLK_LEFT = NSLeftArrowFunctionKey, SDLK_RIGHT = NSRightArrowFunctionKey,
    SDLK_F11 = NSF11FunctionKey, SDLK_PAUSE = NSPauseFunctionKey
};
/* Mac key codes, for keyboards that need Shift for digits. */
enum {
    SDL_SCANCODE_0 = 29, SDL_SCANCODE_1 = 18, SDL_SCANCODE_4 = 21,
    SDL_SCANCODE_KP_0 = 82, SDL_SCANCODE_KP_1 = 83, SDL_SCANCODE_KP_4 = 86
};

static bool full_screen(void);
static void toggle_full_screen(void);
static void present(void);
static double now_ms(void);
static void lock_audio(void);
static void unlock_audio(void);

#define SNAKEBYTE_NO_SDL
#include "../c/snakebyte.c"

static double now_ms(void) { return (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e6; }

/* ------------------------------------------------------------------ */
/* Sound                                                               */

static AudioUnit speaker;
static os_unfair_lock sound_lock = OS_UNFAIR_LOCK_INIT;
static bool speaker_on;                 /* as last asked for */
static dispatch_queue_t speaker_queue;  /* starting can take a while, so not in the game */

static OSStatus fill_sound(void *user, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *when,
                           UInt32 bus, UInt32 count, AudioBufferList *out)
{
    (void)user, (void)flags, (void)when, (void)bus;
    os_unfair_lock_lock(&sound_lock);
    render_sound(out->mBuffers[0].mData, (int)count, RATE);
    os_unfair_lock_unlock(&sound_lock);
    return noErr;
}

static void open_speaker(void)
{
    AudioComponentDescription d = {.componentType = kAudioUnitType_Output,
                                   .componentSubType = kAudioUnitSubType_DefaultOutput,
                                   .componentManufacturer = kAudioUnitManufacturer_Apple};
    AudioStreamBasicDescription f = {.mSampleRate = RATE, .mFormatID = kAudioFormatLinearPCM,
                                     .mFormatFlags = kAudioFormatFlagsNativeFloatPacked,
                                     .mFramesPerPacket = 1, .mChannelsPerFrame = 1, .mBitsPerChannel = 32,
                                     .mBytesPerFrame = sizeof(float), .mBytesPerPacket = sizeof(float)};
    AURenderCallbackStruct c = {.inputProc = fill_sound};
    AudioComponent component = AudioComponentFindNext(NULL, &d);
    audio = component && AudioComponentInstanceNew(component, &speaker) == noErr
        && AudioUnitSetProperty(speaker, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &f, sizeof f) == noErr
        && AudioUnitSetProperty(speaker, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &c, sizeof c) == noErr
        && AudioUnitInitialize(speaker) == noErr;
    if (!audio) fprintf(stderr, "snakebyte: no sound\n");
    speaker_queue = dispatch_queue_create("speaker", DISPATCH_QUEUE_SERIAL);
}

static void switch_speaker(bool on)
{
    if (on == speaker_on || !speaker) return;
    speaker_on = on;
    dispatch_async(speaker_queue, ^{
        if (on) AudioOutputUnitStart(speaker);
        else AudioOutputUnitStop(speaker);
    });
}

static bool sound_over(void)
{
    os_unfair_lock_lock(&sound_lock);
    bool over = play_pos >= playing.count && play_left <= 0;
    os_unfair_lock_unlock(&sound_lock);
    return over;
}

static void lock_audio(void) { os_unfair_lock_lock(&sound_lock); }

static void unlock_audio(void)
{
    os_unfair_lock_unlock(&sound_lock);
    switch_speaker(!(in_demo() ? demo_muted : muted));
}

/* ------------------------------------------------------------------ */
/* Picture: the dots are a small texture, and the graphics chip does the */
/* rest. Only the glow of the CRT screens is worked out by the game.     */

static NSString *const shaders = @
"#include <metal_stdlib>\n"
"using namespace metal;\n"
"constant float2 DOTS = float2(560, 192);\n"
"struct Column { int dot; uint weight[3]; };\n"
"vertex float4 corner(uint i [[vertex_id]]) {\n"
"    return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1);\n"
"}\n"
/* Exact dots; pixels that lie across an edge mix both sides by area. */
"fragment float4 plain(float4 at [[position]], texture2d<float> dots [[texture(0)]],\n"
"                      constant int2 &size [[buffer(0)]]) {\n"
"    constexpr sampler smooth(filter::linear, address::clamp_to_edge);\n"
"    float2 scale = float2(size) / DOTS, p = at.xy / scale, edge = floor(p + 0.5);\n"
"    return dots.sample(smooth, (edge + clamp((p - edge) * scale, -0.5, 0.5)) / DOTS);\n"
"}\n"
/* The same steps, with the same rounding, as draw_beam() and draw_crt(). */
"fragment float4 crt(float4 at [[position]], texture2d<float> dots [[texture(0)]],\n"
"                    texture2d<float> glow [[texture(1)]], constant int2 &size [[buffer(0)]],\n"
"                    constant Column *columns [[buffer(1)]], constant uchar *rows [[buffer(2)]]) {\n"
"    constexpr sampler smooth(filter::linear, address::clamp_to_edge);\n"
"    uint2 p = uint2(at.xy);\n"
"    constant Column &c = columns[p.x];\n"
"    uint y = (2 * p.y + 1) * 192 / (2 * uint(size.y));\n"
"    uint3 b = uint3(dots.read(uint2(c.dot, y)).rgb * 255 + 0.5), a = 0, d = 0;\n"
"    if (c.dot > 0) a = uint3(dots.read(uint2(c.dot - 1, y)).rgb * 255 + 0.5);\n"
"    if (c.dot < 559) d = uint3(dots.read(uint2(c.dot + 1, y)).rgb * 255 + 0.5);\n"
"    uint3 beam = all(a == b) && all(b == d) ? b\n"
"               : (a * c.weight[0] + b * c.weight[1] + d * c.weight[2]) >> 8;\n"
"    float3 lit = round(float3(beam) * rows[p.y] / 255) / 255;\n"
"    return float4(lit + glow.sample(smooth, at.xy / float2(size)).rgb, 1);\n"
"}\n";

static id<MTLDevice> gpu;
static id<MTLCommandQueue> gpu_queue;
static id<MTLCommandBuffer> last_frame;
static id<MTLRenderPipelineState> plain_look, crt_look;
static id<MTLTexture> dots_texture, glow_texture;
static id<MTLBuffer> crt_columns, crt_rows;

static void fail(NSString *what, NSError *error)
{
    fprintf(stderr, "snakebyte: %s: %s\n", what.UTF8String, error.localizedDescription.UTF8String ?: "");
    exit(1);
}

static id<MTLTexture> small_texture(int w, int h)
{
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                                                 width:(NSUInteger)w
                                                                                height:(NSUInteger)h mipmapped:NO];
    return [gpu newTextureWithDescriptor:d];
}

static void open_gpu(void)
{
    NSError *error = nil;
    gpu = MTLCreateSystemDefaultDevice();
    gpu_queue = [gpu newCommandQueue];
    id<MTLLibrary> library = [gpu newLibraryWithSource:shaders options:nil error:&error];
    if (!library) fail(@"cannot use Metal", error);
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
    d.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    d.vertexFunction = [library newFunctionWithName:@"corner"];
    d.fragmentFunction = [library newFunctionWithName:@"plain"];
    plain_look = [gpu newRenderPipelineStateWithDescriptor:d error:&error];
    d.fragmentFunction = [library newFunctionWithName:@"crt"];
    crt_look = [gpu newRenderPipelineStateWithDescriptor:d error:&error];
    dots_texture = small_texture(DOTS, LINES);
    glow_texture = small_texture(GLOW_W, GLOW_H);
    if (!plain_look || !crt_look || !dots_texture || !glow_texture) fail(@"cannot use Metal", error);
}

/* Send the lines marked in `old` to a texture, and clear the marks. */
static void upload_lines(id<MTLTexture> t, const uint32_t *from, int w, bool *old, int lines)
{
    for (int y = 0; y < lines; y++) {
        int first = y;
        while (y < lines && old[y]) old[y++] = false;
        if (y > first)
            [t replaceRegion:MTLRegionMake2D(0, (NSUInteger)first, (NSUInteger)w, (NSUInteger)(y - first))
                 mipmapLevel:0 withBytes:from + first * w bytesPerRow:(NSUInteger)w * sizeof *from];
    }
}

/* What the CRT look needs to know about each column and row of the picture. */
static void crt_setup(int w, int h)
{
    static int old_w, old_h;
    if (w == old_w && h == old_h) return;
    old_w = w;
    old_h = h;
    mix_columns(w);
    crt_columns = [gpu newBufferWithBytes:column length:sizeof column[0] * (size_t)w options:0];
    crt_rows = [gpu newBufferWithLength:(NSUInteger)h options:0];
    for (int y = 0; y < h; y++) ((uint8_t *)crt_rows.contents)[y] = (uint8_t)(255 * beam_light(y, h));
}

/* Draw the picture, filling `target`. */
static id<MTLCommandBuffer> draw_picture(id<MTLTexture> target)
{
    int size[2] = {(int)target.width, (int)target.height};
    bool crt = (view & CRT) && size[0] >= DOTS && size[0] <= MAX_W && size[1] >= LINES;
    [last_frame waitUntilCompleted];            /* it reads the same textures; long done as a rule */
    draw_dots();
    upload_lines(dots_texture, rgb[0], DOTS, pixels_old, LINES);
    if (crt) {
        crt_setup(size[0], size[1]);
        draw_glow();
        memset(beam_old, false, sizeof beam_old);
        upload_lines(glow_texture, halo[0], GLOW_W, halo_old, GLOW_H);
    }

    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionDontCare;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLCommandBuffer> frame = [gpu_queue commandBuffer];
    id<MTLRenderCommandEncoder> e = [frame renderCommandEncoderWithDescriptor:pass];
    [e setRenderPipelineState:crt ? crt_look : plain_look];
    [e setFragmentTexture:dots_texture atIndex:0];
    [e setFragmentBytes:size length:sizeof size atIndex:0];
    if (crt) {
        [e setFragmentTexture:glow_texture atIndex:1];
        [e setFragmentBuffer:crt_columns offset:0 atIndex:1];
        [e setFragmentBuffer:crt_rows offset:0 atIndex:2];
    }
    [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [e endEncoding];
    return last_frame = frame;
}

/* ------------------------------------------------------------------ */
/* Window                                                              */

static NSWindow *window;
static CAMetalLayer *picture;           /* only as large as the picture */
static bool settled;                    /* the switch to full screen is over */

static bool full_screen(void) { return window.styleMask & NSWindowStyleMaskFullScreen; }
static void toggle_full_screen(void) { [window toggleFullScreen:nil]; }
static bool visible(void) { return !window || window.occlusionState & NSWindowOcclusionStateVisible; }
static bool in_background(void) { return window && (!NSApp.active || !visible()); }

static void present(void)
{
    dirty = false;
    if (!window || !visible()) return;          /* drawn when it shows again */
    @autoreleasepool {
        NSView *content = window.contentView;
        NSSize all = [content convertSizeToBacking:content.bounds.size];
        double scale = window.backingScaleFactor;
        SDL_Rect r = picture_rect((int)all.width, (int)all.height, full_screen());
        CGRect place = CGRectMake(r.x / scale, (all.height - r.y - r.h) / scale, r.w / scale, r.h / scale);
        if (r.w < 1 || r.h < 1) return;

        [CATransaction begin];
        CATransaction.disableActions = YES;
        if (!CGRectEqualToRect(picture.frame, place) || picture.contentsScale != scale) {
            picture.contentsScale = scale;
            picture.frame = place;
            picture.drawableSize = CGSizeMake(r.w, r.h);
        }
        /* While the window is being resized, picture and window change together. */
        bool together = content.inLiveResize;
        picture.presentsWithTransaction = together;
        id<CAMetalDrawable> drawable = [picture nextDrawable];
        if (drawable) {
            id<MTLCommandBuffer> frame = draw_picture(drawable.texture);
            if (!together) [frame presentDrawable:drawable];
            [frame commit];
            if (together) {
                [frame waitUntilScheduled];
                [drawable present];
            }
        }
        [CATransaction commit];
    }
}

/* End the wait in front_key(). */
static void wake(void)
{
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
                                   modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0]
             atStart:NO];
}

/* Call wake() after `ms`. The timeout of nextEventMatchingMask would be some 10%
 * late, to save power, and the snake would not move evenly. */
static void set_alarm(double ms)
{
    static dispatch_source_t timer;
    if (!timer) {
        timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, DISPATCH_TIMER_STRICT, dispatch_get_main_queue());
        dispatch_source_set_event_handler(timer, ^{ wake(); });
        dispatch_resume(timer);
    }
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(ms * 1e6)), DISPATCH_TIME_FOREVER, 0);
}

@interface Game : NSObject <NSApplicationDelegate, NSWindowDelegate>
@end

@implementation Game
- (void)refresh
{
    dirty = true;
    wake();
}
- (void)windowDidResize:(NSNotification *)n
{
    if (window.inLiveResize) present();
    else [self refresh];
}
- (void)windowDidEndLiveResize:(NSNotification *)n { [self refresh]; }
- (void)windowDidChangeBackingProperties:(NSNotification *)n { [self refresh]; }
- (void)windowDidChangeOcclusionState:(NSNotification *)n { [self refresh]; }
- (void)windowDidEnterFullScreen:(NSNotification *)n { settled = true; [self refresh]; }
- (void)windowDidExitFullScreen:(NSNotification *)n { [self refresh]; }
- (void)windowDidFailToEnterFullScreen:(NSWindow *)w { settled = true; [self refresh]; }
- (BOOL)windowShouldClose:(NSWindow *)w { [NSApp terminate:nil]; return NO; }
- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)a { return YES; }
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)a
{
    update_high_score();
    return NSTerminateNow;
}
@end

/* Wait up to `ms` for a new key press. May return early without one. */
static bool front_key(double ms, Key *k)
{
    for (;;) @autoreleasepool {
        bool hold = demo_mode && !visible();    /* nobody is watching the demo */
        if (hold) ms = INFINITY;
        bool rest = speaker_on && ms > 2000;
        if (rest) ms = 2000;
        double end = now_ms() + ms;
        if (ms > 0 && !isinf(ms)) set_alarm(ms);
        NSDate *until = ms > 0 ? NSDate.distantFuture : NSDate.distantPast;
        NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:until
                                           inMode:NSDefaultRunLoopMode dequeue:YES];
        if (rest && now_ms() >= end && sound_over()) switch_speaker(false);
        if (e.type == NSEventTypeKeyDown && !(e.modifierFlags & NSEventModifierFlagCommand)) {
            NSString *s = e.charactersIgnoringModifiers.lowercaseString;
            if (e.ARepeat) continue;
            k->sym = s.length ? [s characterAtIndex:0] : 0;
            k->code = e.keyCode;
            k->ctrl = e.modifierFlags & NSEventModifierFlagControl;
            [NSCursor setHiddenUntilMouseMoves:YES];
            return true;
        }
        if (e) [NSApp sendEvent:e];
        if (!hold || visible()) return false;
    }
}

/* The same file as with SDL. */
static void settings_path(char *path, size_t size)
{
    NSURL *dir = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                      inDomains:NSUserDomainMask].firstObject;
    dir = [dir URLByAppendingPathComponent:@"snakebyte" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    snprintf(path, size, "%s/highscore", dir.fileSystemRepresentation);
}

static NSMenu *add_menu(NSString *name)
{
    NSMenuItem *item = [NSApp.mainMenu addItemWithTitle:name action:nil keyEquivalent:@""];
    return item.submenu = [[NSMenu alloc] initWithTitle:name];
}

static void open_window(void)
{
    static Game *game;                          /* the delegates are weak */
    game = [Game new];
    [NSApplication sharedApplication];
    NSApp.activationPolicy = NSApplicationActivationPolicyRegular;
    NSApp.delegate = game;
    NSWindow.allowsAutomaticWindowTabbing = NO;

    NSApp.mainMenu = [NSMenu new];
    NSMenu *m = add_menu(@"Snake Byte");
    [m addItemWithTitle:@"About Snake Byte" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [m addItem:NSMenuItem.separatorItem];
    [m addItemWithTitle:@"Hide Snake Byte" action:@selector(hide:) keyEquivalent:@"h"];
    [m addItem:NSMenuItem.separatorItem];
    [m addItemWithTitle:@"Quit Snake Byte" action:@selector(terminate:) keyEquivalent:@"q"];
    m = add_menu(@"Window");
    [m addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [m addItemWithTitle:@"Enter Full Screen" action:@selector(toggleFullScreen:) keyEquivalent:@"f"]
        .keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;

    window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 900, 720)
                                         styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                                 | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                           backing:NSBackingStoreBuffered defer:NO];
    window.title = @"Snake Byte";
    window.releasedWhenClosed = NO;
    window.restorable = NO;
    window.delegate = game;
    window.backgroundColor = NSColor.blackColor;
    window.contentMinSize = NSMakeSize(400, 320);
    window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    [window center];

    picture = [CAMetalLayer layer];
    picture.device = gpu;
    picture.pixelFormat = MTLPixelFormatBGRA8Unorm;
    picture.maximumDrawableCount = 2;
    picture.opaque = YES;
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    picture.colorspace = srgb;
    CGColorSpaceRelease(srgb);
    window.contentView.layer = [CALayer layer];
    window.contentView.wantsLayer = YES;
    [window.contentView.layer addSublayer:picture];
}

#ifndef SNAKEBYTE_NO_MAIN
int main(void)
{
    @autoreleasepool {
        open_gpu();
        open_window();
        open_speaker();
        unpack_title();
        load_settings();
        rnd = (int)(time(NULL) % (time_t)(sizeof random_table - 1));

        [NSApp finishLaunching];
        [window makeKeyAndOrderFront:nil];
        [NSApp activate];
        toggle_full_screen();
        for (double end = now_ms() + 3000; !settled && now_ms() < end;) {
            Key k;
            front_key(end - now_ms(), &k);        /* the game begins when it can be seen */
        }
    }
    play_forever();
}
#endif
