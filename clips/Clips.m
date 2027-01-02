// Clips add-on: "Save last 30 seconds" in the in-game menu of every nxnative game, as a zContainer tweak, so no game is rebuilt. ReplayKit gives the
// picture and sound of this app only. Nothing is recorded until clips are turned on, and nothing is written to the phone until a clip is saved.
#import <UIKit/UIKit.h>
#import <ReplayKit/ReplayKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#include <unistd.h>
#import "Clips.h"
#define SAY(...) fprintf(stderr, "[clips add-on] " __VA_ARGS__)

@interface ClipBuffer () <AVAssetWriterDelegate>
@end
@implementation ClipBuffer {
    dispatch_queue_t _q;
    AVAssetWriter *_w; AVAssetWriterInput *_v, *_a;
    NSData *_head; NSMutableArray<NSData *> *_parts; NSMutableArray<NSNumber *> *_lens;
}
- (instancetype)init { if ((self = [super init])) { _q = dispatch_queue_create("clips", DISPATCH_QUEUE_SERIAL); _parts = [NSMutableArray new]; _lens = [NSMutableArray new]; } return self; }
- (double)seconds { __block double s = 0; dispatch_sync(_q, ^{ for (NSNumber *n in self->_lens) s += n.doubleValue; }); return s; }
- (NSUInteger)bytes { __block NSUInteger b = 0; dispatch_sync(_q, ^{ for (NSData *d in self->_parts) b += d.length; }); return b; }
- (void)drop { AVAssetWriter *w = _w; _w = nil; _v = _a = nil; /* the delegate stays: taking it away while it writes is an exception, and late pieces of an old writer are ignored */ if (w.status == AVAssetWriterStatusWriting) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ [w cancelWriting]; });   // it can wait for the encoder: never on the game's main thread
    _head = nil; [_parts removeAllObjects]; [_lens removeAllObjects]; }
- (void)reset { dispatch_sync(_q, ^{ [self drop]; }); }
- (void)start:(CMSampleBufferRef)s {
    CMVideoDimensions d = CMVideoFormatDescriptionGetDimensions(CMSampleBufferGetFormatDescription(s)); if (d.width < 2 || d.height < 2) return;
    double k = MIN(1, 1920.0 / MAX(d.width, d.height)); int w = (int)(d.width * k) & ~1, h = (int)(d.height * k) & ~1;
    _w = [[AVAssetWriter alloc] initWithContentType:UTTypeMPEG4Movie];
    _w.outputFileTypeProfile = AVFileTypeProfileMPEG4AppleHLS; _w.preferredOutputSegmentInterval = CMTimeMake(1, 1);
    CMTime t = CMSampleBufferGetPresentationTimeStamp(s); _w.initialSegmentStartTime = t; _w.delegate = self;
    _v = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{AVVideoCodecKey: AVVideoCodecTypeH264, AVVideoWidthKey: @(w), AVVideoHeightKey: @(h),
        AVVideoScalingModeKey: AVVideoScalingModeResizeAspect,
        AVVideoCompressionPropertiesKey: @{AVVideoAverageBitRateKey: @(8000000), AVVideoMaxKeyFrameIntervalDurationKey: @1, AVVideoAllowFrameReorderingKey: @NO}}];
    _a = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:@{AVFormatIDKey: @(kAudioFormatMPEG4AAC), AVSampleRateKey: @44100, AVNumberOfChannelsKey: @2, AVEncoderBitRateKey: @160000}];
    _v.expectsMediaDataInRealTime = _a.expectsMediaDataInRealTime = YES;
    if ([_w canAddInput:_v]) [_w addInput:_v];
    if ([_w canAddInput:_a]) [_w addInput:_a];
    if (![_w startWriting]) { SAY("the recorder did not start: %s\n", _w.error.description.UTF8String); [self drop]; return; }
    [_w startSessionAtSourceTime:t];
}
- (void)add:(CMSampleBufferRef)s video:(BOOL)video {
    if (!CMSampleBufferDataIsReady(s)) return;
    CFRetain(s);
    dispatch_async(_q, ^{
        if (self->_w && self->_w.status != AVAssetWriterStatusWriting) { SAY("the recorder stopped: %s\n", self->_w.error.description.UTF8String); [self drop]; }   // starts again with the next picture
        if (!self->_w && video) [self start:s];
        AVAssetWriterInput *i = video ? self->_v : self->_a;
        if (i.readyForMoreMediaData) [i appendSampleBuffer:s];
        CFRelease(s);
    });
}
- (void)video:(CMSampleBufferRef)s { [self add:s video:YES]; }
- (void)audio:(CMSampleBufferRef)s { [self add:s video:NO]; }
- (void)assetWriter:(AVAssetWriter *)w didOutputSegmentData:(NSData *)d segmentType:(AVAssetSegmentType)type segmentReport:(AVAssetSegmentReport *)r {
    dispatch_async(_q, ^{
        if (w != self->_w) return;
        if (type == AVAssetSegmentTypeInitialization) { self->_head = d; return; }
        double len = 1; for (AVAssetSegmentTrackReport *t in r.trackReports) if (t.mediaType == AVMediaTypeVideo) len = CMTimeGetSeconds(t.duration);
        [self->_parts addObject:d]; [self->_lens addObject:@(len)];
        double all = 0; for (NSNumber *n in self->_lens) all += n.doubleValue;
        while (self->_lens.count > 1 && all - self->_lens[0].doubleValue >= CLIP_SECONDS + 1) { all -= self->_lens[0].doubleValue; [self->_lens removeObjectAtIndex:0]; [self->_parts removeObjectAtIndex:0]; }
    });
}
- (void)save:(NSURL *)to done:(void (^)(NSError *))done {
    void (^end)(NSError *) = ^(NSError *e) { dispatch_async(dispatch_get_main_queue(), ^{ done(e); }); };
    NSError *(^bad)(NSString *) = ^(NSString *s) { return [NSError errorWithDomain:@"clips" code:1 userInfo:@{NSLocalizedDescriptionKey: s}]; };
    dispatch_async(_q, ^{
        if (!self->_head || !self->_parts.count) { end(bad(@"Nothing is recorded yet. Play for a few seconds, then try again.")); return; }
        NSMutableData *all = [self->_head mutableCopy]; for (NSData *d in self->_parts) [all appendData:d];
        NSURL *raw = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".mp4"]]];
        NSError *e = nil; if (![all writeToURL:raw options:0 error:&e]) { end(e); return; }
        // The pieces keep their time since recording began: an ordinary MP4 that starts at 0 and plays everywhere, without a second compression
        AVURLAsset *in = [AVURLAsset URLAssetWithURL:raw options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
        [in loadTracksWithMediaType:AVMediaTypeVideo completionHandler:^(NSArray<AVAssetTrack *> *v, NSError *ve) {
            [in loadTracksWithMediaType:AVMediaTypeAudio completionHandler:^(NSArray<AVAssetTrack *> *a, NSError *ae) {
                (void)ae;
                if (!v.count) { [NSFileManager.defaultManager removeItemAtURL:raw error:nil]; end(ve ?: bad(@"The clip has no picture.")); return; }
                CMTimeRange r = v[0].timeRange; CMTime most = CMTimeMakeWithSeconds(CLIP_SECONDS, 600);
                if (CMTimeCompare(r.duration, most) > 0) { r.start = CMTimeSubtract(CMTimeRangeGetEnd(r), most); r.duration = most; }
                AVMutableComposition *c = [AVMutableComposition composition]; NSError *ce = nil;
                [[c addMutableTrackWithMediaType:AVMediaTypeVideo preferredTrackID:kCMPersistentTrackID_Invalid] insertTimeRange:r ofTrack:v[0] atTime:kCMTimeZero error:&ce];
                if (a.count) {
                    CMTimeRange s = CMTimeRangeGetIntersection(r, a[0].timeRange);
                    if (CMTIMERANGE_IS_VALID(s) && !CMTIMERANGE_IS_EMPTY(s)) [[c addMutableTrackWithMediaType:AVMediaTypeAudio preferredTrackID:kCMPersistentTrackID_Invalid] insertTimeRange:s ofTrack:a[0] atTime:CMTimeSubtract(s.start, r.start) error:&ce];
                }
                AVAssetExportSession *x = [[AVAssetExportSession alloc] initWithAsset:c presetName:AVAssetExportPresetPassthrough];
                x.outputURL = to; x.outputFileType = AVFileTypeMPEG4; x.shouldOptimizeForNetworkUse = YES;
                [x exportAsynchronouslyWithCompletionHandler:^{
                    [NSFileManager.defaultManager removeItemAtURL:raw error:nil];
                    end(x.status == AVAssetExportSessionStatusCompleted ? nil : x.error ?: bad(@"The clip could not be saved."));
                }];
            }];
        }];
    });
}
@end

// ---- the game's menu, the button and the phone's screen recorder ----
static ClipBuffer *g_buf;
static BOOL g_want, g_running, g_busy;
static __weak UIView *g_pad;
static UIButton *g_button;

static void clips_save(void);
static void want(BOOL on);
static UIViewController *top(void) { UIViewController *v = g_pad.window.rootViewController; while (v.presentedViewController) v = v.presentedViewController; return v; }
static void message(NSString *title, NSString *text) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:text preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]]; [top() presentViewController:a animated:YES completion:nil];
}
static void show(void) {
    if (!g_button && g_pad) {
        UIButtonConfiguration *c = UIButtonConfiguration.grayButtonConfiguration; c.image = [UIImage systemImageNamed:@"gobackward.30"]; c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        c.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold];
        g_button = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { (void)a; if (g_running) clips_save(); else want(YES); }]];
        g_button.bounds = CGRectMake(0, 0, 40, 40); g_button.alpha = 0.6;
        [g_button addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:g_button action:@selector(clips_drag:)]];
    }
    UIView *pad = g_pad; if (!pad) return;
    if (g_button.superview != pad) {
        UIView *m = [pad valueForKey:@"_menu"]; CGPoint p = m.superview == pad ? m.center : CGPointZero; CGRect in = CGRectInset(UIEdgeInsetsInsetRect(pad.bounds, pad.safeAreaInsets), 24, 24);
        if (CGPointEqualToPoint(p, CGPointZero)) p = CGPointMake(CGRectGetMidX(in), CGRectGetMinY(in));
        p.x += p.x > CGRectGetMidX(pad.bounds) ? -56 : 56; p.x = MAX(CGRectGetMinX(in), MIN(CGRectGetMaxX(in), p.x));
        g_button.center = p; [pad addSubview:g_button];
    }
    // Always there, also with a controller connected: one tap starts recording, then each tap saves
    UIButtonConfiguration *c = g_button.configuration; c.image = [UIImage systemImageNamed:g_running ? @"gobackward.30" : @"record.circle"]; g_button.configuration = c;
    g_button.accessibilityLabel = g_running ? @"Save last 30 seconds" : @"Record clips";
}
static void stop(void) {
    if (!g_running) return;
    g_running = NO; show(); [g_buf reset];
    [RPScreenRecorder.sharedRecorder stopCaptureWithHandler:^(NSError *e) { if (e) SAY("stop: %s\n", e.description.UTF8String); }];
}
static void start(void) {
    RPScreenRecorder *r = RPScreenRecorder.sharedRecorder;
    if (g_running || g_busy || !g_want) return;
    if (!r.available) { want(NO); message(@"Clips can't start", @"The iPhone says screen recording is not available right now. Stop any other recording or AirPlay and try again."); return; }
    g_busy = YES; r.microphoneEnabled = NO; if (!g_buf) g_buf = [ClipBuffer new];
    [r startCaptureWithHandler:^(CMSampleBufferRef s, RPSampleBufferType type, NSError *e) {
        if (e || !s) return;
        if (type == RPSampleBufferTypeVideo) [g_buf video:s]; else if (type == RPSampleBufferTypeAudioApp) [g_buf audio:s];
    } completionHandler:^(NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            g_busy = NO; g_running = !e;
            if (e) { SAY("start: %s\n", e.description.UTF8String); want(NO); message(@"Clips are off", e.localizedDescription); } else SAY("recording\n");
            show(); if (g_running && !g_want) stop();
        });
    }];
}
static void want(BOOL on) { g_want = on; [NSUserDefaults.standardUserDefaults setBool:on forKey:@"clips.on"]; if (on) start(); else stop(); }   // kept for the game's next start
// Saving to Photos needs a sentence in the Info.plist of the app that really runs (zContainer); without it iOS would close the game.
extern int proc_pidpath(int pid, void *buffer, uint32_t size);   // the real app: zContainer shows the game's own path everywhere else
static BOOL may_use_photos(void) {
    char p[4096] = {0}; if (proc_pidpath(getpid(), p, sizeof p) <= 0) return NO;
    return [NSDictionary dictionaryWithContentsOfFile:[@(p).stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Info.plist"]][@"NSPhotoLibraryAddUsageDescription"] != nil;
}
static void clips_save(void) {
    if (!g_running) { message(@"Clips are off", @"Tap the record button first. Then the last 30 seconds can be saved at any time."); return; }
    NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.dateFormat = @"yyyy-MM-dd h.mm.ss a";
    NSURL *dir = [[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask][0] URLByAppendingPathComponent:@"Clips" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *to = [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"Clip %@.mp4", [f stringFromDate:NSDate.date]]];
    g_button.enabled = NO; [[UIImpactFeedbackGenerator new] impactOccurred];
    [g_buf save:to done:^(NSError *e) {
        g_button.enabled = YES;
        if (e) { SAY("save: %s\n", e.description.UTF8String); message(@"Clip not saved", e.localizedDescription); return; }
        SAY("saved %s\n", to.lastPathComponent.UTF8String);
        UIActivityViewController *s = [[UIActivityViewController alloc] initWithActivityItems:@[to] applicationActivities:nil];
        if (!may_use_photos()) s.excludedActivityTypes = @[UIActivityTypeSaveToCameraRoll];
        s.popoverPresentationController.sourceView = g_button; s.popoverPresentationController.sourceRect = g_button.bounds;
        [top() presentViewController:s animated:YES completion:nil];
    }];
}
@implementation UIButton (ClipsAddOn)
- (void)clips_drag:(UIPanGestureRecognizer *)g {
    UIView *s = self.superview; CGPoint d = [g translationInView:s]; [g setTranslation:CGPointZero inView:s];
    CGRect in = CGRectInset(s.bounds, 20, 20); self.center = CGPointMake(MAX(CGRectGetMinX(in), MIN(CGRectGetMaxX(in), self.center.x + d.x)), MAX(CGRectGetMinY(in), MIN(CGRectGetMaxY(in), self.center.y + d.y)));
}
@end

static id (*g_init)(id, SEL, CGRect);
static id pad_init(id self, SEL cmd, CGRect r) {
    self = g_init(self, cmd, r); g_pad = self;
    UIDeferredMenuElement *items = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^give)(NSArray<UIMenuElement *> *)) {
        UIAction *on = [UIAction actionWithTitle:@"Clips" image:[UIImage systemImageNamed:@"record.circle"] identifier:nil handler:^(UIAction *a) {
            (void)a; want(!(g_running || g_busy)); }];
        on.state = g_running ? UIMenuElementStateOn : UIMenuElementStateOff; on.subtitle = @"Keeps the last 30 seconds ready";
        UIAction *save = [UIAction actionWithTitle:@"Save last 30 seconds" image:[UIImage systemImageNamed:@"gobackward.30"] identifier:nil handler:^(UIAction *a) { (void)a; clips_save(); }];
        give(g_running ? @[save, on] : @[on]);
    }];
    UIButton *b = [self valueForKey:@"_menu"];
    if ([b isKindOfClass:UIButton.class] && b.menu) b.menu = [UIMenu menuWithTitle:b.menu.title children:[@[items] arrayByAddingObjectsFromArray:b.menu.children]];
    NSNotificationCenter *n = NSNotificationCenter.defaultCenter;
    [n addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) { (void)x; stop(); }];
    [n addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) { (void)x; if (g_want) start(); }];
    [n addObserverForName:@"sw2.captureHeld" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) { (void)x; clips_save(); }];   // the pairing add-on: Capture held on a Switch 2 controller
    [NSTimer scheduledTimerWithTimeInterval:2 repeats:NO block:^(NSTimer *t) { (void)t; show(); if ([NSUserDefaults.standardUserDefaults boolForKey:@"clips.on"]) want(YES); }];   // the game view has its size by then
    return self;
}
__attribute__((constructor)) static void clips_start(void) {
    Class pad = objc_getClass("DmGamepad"); Method m = pad ? class_getInstanceMethod(pad, @selector(initWithFrame:)) : NULL;
    if (!m || !class_getInstanceVariable(pad, "_menu")) return;
    g_init = (void *)method_getImplementation(m); class_replaceMethod(pad, @selector(initWithFrame:), (IMP)pad_init, method_getTypeEncoding(m));
    SAY("ready\n");
}
