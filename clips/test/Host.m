// Simulator test of the clip recorder: 45 made-up seconds of picture and sound go in, the last 30 must come out. The phone's own screen recorder does not exist here.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import "Clips.h"
// The result also goes to a file: simctl can lose the last lines of an app that exits at once
static void end_test(const char *s, int line) { printf("%s (line %d)\n", s, line); fflush(stdout); FILE *f = fopen([@(getenv("SHOT_DIR")) stringByAppendingPathComponent:@"result.txt"].UTF8String, "w"); if (f) { fprintf(f, "%s (line %d)\n", s, line); fclose(f); } sleep(1); exit(0); }
#define CHECK(x) do { if (!(x)) end_test("TEST FAILED: " #x, __LINE__); } while (0)
static void spin(double s) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
@interface DmGamepad : UIView
@end
@implementation DmGamepad { UIButton *_menu; }
- (instancetype)initWithFrame:(CGRect)r { if ((self = [super initWithFrame:r])) { _menu = [UIButton new]; _menu.menu = [UIMenu menuWithTitle:@"More" children:@[[UIAction actionWithHandler:^(UIAction *a) { (void)a; }]]]; } return self; }
- (UIMenu *)menuNow { return _menu.menu; }
@end
#define T0 1000.0   // a phone's clock does not start at 0
static CMSampleBufferRef picture(double t) {   // grey that gets 5 steps brighter each second
    CVPixelBufferRef p = NULL; CVPixelBufferCreate(NULL, 1280, 720, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, (__bridge CFDictionaryRef)@{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}}, &p);
    CVPixelBufferLockBaseAddress(p, 0); memset(CVPixelBufferGetBaseAddressOfPlane(p, 0), (int)(16 + t * 4), CVPixelBufferGetBytesPerRowOfPlane(p, 0) * 720); memset(CVPixelBufferGetBaseAddressOfPlane(p, 1), 128, CVPixelBufferGetBytesPerRowOfPlane(p, 1) * 360); CVPixelBufferUnlockBaseAddress(p, 0);
    CMVideoFormatDescriptionRef f = NULL; CMVideoFormatDescriptionCreateForImageBuffer(NULL, p, &f);
    CMSampleTimingInfo i = {CMTimeMake(1, 30), CMTimeMakeWithSeconds(T0 + t, 90000), kCMTimeInvalid}; CMSampleBufferRef s = NULL;
    CMSampleBufferCreateReadyWithImageBuffer(NULL, p, f, &i, &s); CFRelease(f); CVPixelBufferRelease(p); return s;
}
static CMSampleBufferRef sound(double t) {
    enum { N = 1470 }; AudioStreamBasicDescription d = {44100, kAudioFormatLinearPCM, kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, 4, 1, 4, 2, 16, 0};
    CMAudioFormatDescriptionRef f = NULL; CMAudioFormatDescriptionCreate(NULL, &d, 0, NULL, 0, NULL, NULL, &f);
    CMBlockBufferRef b = NULL; CMBlockBufferCreateWithMemoryBlock(NULL, NULL, N * 4, NULL, NULL, 0, N * 4, kCMBlockBufferAssureMemoryNowFlag, &b);
    int16_t x[N * 2]; for (int i = 0; i < N; i++) x[2 * i] = x[2 * i + 1] = (int16_t)(8000 * sin(2 * M_PI * 440 * (t + i / 44100.0))); CMBlockBufferReplaceDataBytes(x, b, 0, sizeof x);
    CMSampleBufferRef s = NULL; CMAudioSampleBufferCreateReadyWithPacketDescriptions(NULL, b, f, N, CMTimeMakeWithSeconds(T0 + t, 44100), NULL, &s); CFRelease(b); CFRelease(f); return s;
}
static int grey(AVAsset *a, double t) {
    AVAssetImageGenerator *g = [AVAssetImageGenerator assetImageGeneratorWithAsset:a]; g.requestedTimeToleranceBefore = g.requestedTimeToleranceAfter = CMTimeMake(1, 15);
    CGImageRef i = [g copyCGImageAtTime:CMTimeMakeWithSeconds(t, 600) actualTime:NULL error:NULL]; if (!i) return -1;
    uint8_t px[4] = {0}; CGColorSpaceRef c = CGColorSpaceCreateDeviceRGB(); CGContextRef x = CGBitmapContextCreate(px, 1, 1, 8, 4, c, kCGImageAlphaNoneSkipLast); CGContextDrawImage(x, CGRectMake(0, 0, 1, 1), i); CGContextRelease(x); CGColorSpaceRelease(c); CGImageRelease(i); return px[0];
}
static void save(ClipBuffer *b, NSURL *to, NSError **e) { __block BOOL end = NO; __block NSError *r = nil; [b save:to done:^(NSError *x) { r = x; end = YES; }]; for (int i = 0; i < 300 && !end; i++) spin(0.1); CHECK(end); *e = r; }
static void feed(ClipBuffer *b, double from, double to) {
    for (int n = (int)(from * 30); n < (int)(to * 30); n++) @autoreleasepool { CMSampleBufferRef v = picture(n / 30.0), a = sound(n / 30.0); [b video:v]; [b audio:a]; CFRelease(v); CFRelease(a); usleep(15000); }
    spin(1);
}
static void boom(NSException *e) { end_test([NSString stringWithFormat:@"TEST FAILED: %@", e].UTF8String, 0); }
static void run(void) {
    NSSetUncaughtExceptionHandler(boom);
    DmGamepad *v = [[DmGamepad alloc] initWithFrame:CGRectMake(0, 0, 400, 800)]; CHECK([v menuNow].children.count == 2);
    ClipBuffer *b = [objc_getClass("ClipBuffer") new]; NSError *e = nil;
    NSURL *to = [NSURL fileURLWithPath:[@(getenv("SHOT_DIR")) stringByAppendingPathComponent:@"clip.mp4"]], *shrt = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"short.mp4"]];
    [NSFileManager.defaultManager removeItemAtURL:shrt error:nil];
    save(b, shrt, &e); CHECK(e);   // nothing recorded yet: a message, no crash
    feed(b, 0, 5); save(b, shrt, &e); if (e) printf("%s\n", e.description.UTF8String); CHECK(!e);
    double d = CMTimeGetSeconds([AVURLAsset assetWithURL:shrt].duration); printf("short clip %.2f s\n", d); CHECK(d > 2.5 && d < 5.2);
    feed(b, 5, 45); printf("kept %.2f s, %.1f MB\n", b.seconds, b.bytes / 1e6); CHECK(b.seconds >= 30 && b.seconds < 33);
    save(b, to, &e); if (e) printf("%s\n", e.description.UTF8String); CHECK(!e);
    AVAsset *a = [AVURLAsset assetWithURL:to]; d = CMTimeGetSeconds(a.duration); int g0 = grey(a, 0.2), g1 = grey(a, d - 0.3);
    printf("clip %.2f s, grey %d to %d\n", d, g0, g1); CHECK(d > 29.5 && d < 30.5);
    setvbuf(stdout, NULL, _IONBF, 0); printf("tracks\n"); CHECK([a tracksWithMediaType:AVMediaTypeVideo].count == 1 && [a tracksWithMediaType:AVMediaTypeAudio].count == 1);
    CHECK(g0 > 40 && g1 - g0 > 110 && g1 - g0 < 165);   // 30 seconds of getting brighter: the newest 30, in order
    printf("button\n"); UIButton *shown = nil; for (UIView *x in v.subviews) if ([x isKindOfClass:UIButton.class]) shown = (UIButton *)x;
    CHECK(shown && !shown.hidden && [shown.accessibilityLabel isEqual:@"Record clips"]);   // there before recording is on
    printf("reset\n"); double t0 = CACurrentMediaTime(); [b reset]; CHECK(b.bytes == 0 && CACurrentMediaTime() - t0 < 0.5);   // turning clips off must not stop the game
    feed(b, 50, 54); CHECK(b.seconds >= 2);   // and they can be turned on again
    end_test("TEST PASSED", __LINE__);
}
@interface App : UIResponder <UIApplicationDelegate>
@end
@implementation App
- (BOOL)application:(UIApplication *)a didFinishLaunchingWithOptions:(NSDictionary *)o { (void)a; (void)o; [NSTimer scheduledTimerWithTimeInterval:1 repeats:NO block:^(NSTimer *t) { (void)t; run(); }]; return YES; }   // a timer, not the main queue: that would be stuck until run() ends
@end
int main(int c, char **v) { @autoreleasepool { return UIApplicationMain(c, v, nil, @"App"); } }
