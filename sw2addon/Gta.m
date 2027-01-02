// The Switch 2 pairing add-on for GTA V (gtav-recomp): the app has no Switch 2 Bluetooth code, so this dylib carries nxnative's (pad_switch2_apple.m, unchanged) and gives the
// app one SDL virtual gamepad fed by every paired controller. Addon.m sees DmGamepad below as the game. Built with GTA defined (build.sh).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include "hle_haptics.h"
#include "pad_switch2_apple.m"
#include "Addon.h"
void dm_pairing_screen(void);

// What the Bluetooth code asks the engine for: nothing here is used by a game for one player without motion
uint64_t now_ns(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }
uint32_t dm_player_npad(int p) { return (uint32_t)p; }
uint32_t dm_joy_npad(int p, int s) { (void)s; return (uint32_t)p; }
void dm_joy_colors(int p, int s, const uint8_t c[9]) { (void)p; (void)s; (void)c; }
void dm_joy_attach(int p, uint32_t s) { (void)p; (void)s; }
void dm_joy_set(int p, int s, uint64_t b, int32_t x, int32_t y) { (void)p; (void)s; (void)b; (void)x; (void)y; }
void dm_joy_mouse(int p, int s, int32_t x, int32_t y, uint32_t t) { (void)p; (void)s; (void)x; (void)y; (void)t; }
int dm_joy_mouse_wanted(void) { return 0; }
void dm_motion_set_hid(int p, const float a[3], const float r[3], uint64_t t) { (void)p; (void)a; (void)r; (void)t; }
void dm_motion_set_joy(int p, int s, const float a[3], const float r[3], uint64_t t) { (void)p; (void)s; (void)a; (void)r; (void)t; }
void dm_motion_clear_hid(int p) { (void)p; }
void dm_motion_clear_joy(int p, int s) { (void)p; (void)s; }

// SDL3's SDL_VirtualJoystickDesc (SDL_joystick.h)
typedef struct {
    uint32_t version; uint16_t type, padding, vendor_id, product_id, naxes, nbuttons, nballs, nhats, ntouchpads, nsensors, padding2[2]; uint32_t button_mask, axis_mask;
    const char *name; const void *touchpads, *sensors; void *userdata; void (*Update)(void *); void (*SetPlayerIndex)(void *, int); bool (*Rumble)(void *, uint16_t, uint16_t);
    void *RumbleTriggers, *SetLED, *SendEffect, *SetSensorsEnabled, *Cleanup;
} virtual_desc;
static uint32_t (*sdl_attach)(const virtual_desc *); static bool (*sdl_detach)(uint32_t); static void *(*sdl_open)(uint32_t); static void (*sdl_close)(void *);
static bool (*sdl_axis)(void *, int, int16_t), (*sdl_button)(void *, int, bool);
static uint32_t g_id; static void *g_joystick;
static _Atomic bool g_touch;   // the player wants GTA's touch buttons (Cheat, Menu, AI), which it hides while any gamepad is there
static int gta_attach(s2_pad *p);
static void gta_drop(void) { if (g_joystick) { sdl_close(g_joystick); sdl_detach(g_id); g_joystick = NULL; g_id = 0; } }

static bool rumble(void *u, uint16_t low, uint16_t high) {
    (void)u; dm_haptic_state h = {0};
    for (int k = 0; k < 2; k++) h.motor[k] = (dm_vibration){low / 65535.f, 160, high / 65535.f, 320};   // the Switch's usual two frequencies
    dm_switch2_rumble(&h); return true;
}
static void gta_read(s2_pad *changed) {   // every controller is the one player
    (void)changed;
    static const uint64_t B[15] = {DM_BTN_A, DM_BTN_B, DM_BTN_X, DM_BTN_Y, DM_BTN_MINUS, 0, DM_BTN_PLUS, DM_BTN_LS, DM_BTN_RS, DM_BTN_L, DM_BTN_R, DM_BTN_UP, DM_BTN_DOWN, DM_BTN_LEFT, DM_BTN_RIGHT};   // by letter, as the game's hints name them
    uint64_t all = 0; int32_t st[4] = {0};
    for (s2_pad *p = g_pads; p; p = p->next) {
        uint64_t m; int32_t s[4]; if (!s2_pad_input(&p->st, &m, s)) continue;
        all |= m; for (int i = 0; i < 4; i++) if (abs(s[i]) > abs(st[i])) st[i] = s[i];
    }
    if (g_touch) {   // until a button is pressed on a controller; done here because this is the thread that attaches
        if (!all) { gta_drop(); return; }
        gta_attach(NULL);
    }
    if (!g_joystick) return;
    for (int i = 0; i < 15; i++) sdl_button(g_joystick, i, (all & B[i]) != 0);
    for (int i = 0; i < 4; i++) sdl_axis(g_joystick, i, (int16_t)(i & 1 ? -st[i] : st[i]));   // SDL's y points down
    sdl_axis(g_joystick, 4, all & DM_BTN_ZL ? 32767 : -32768); sdl_axis(g_joystick, 5, all & DM_BTN_ZR ? 32767 : -32768);
}
static int gta_attach(s2_pad *p) {
    (void)p; g_touch = false; if (g_joystick) return 1;
    virtual_desc d = {.version = sizeof d, .type = 1, .vendor_id = 0x57e, .product_id = 0x2069, .naxes = 6, .nbuttons = 15, .button_mask = 0x7fff, .axis_mask = 0x3f, .name = "Switch 2 controller", .Rumble = rumble};
    if (!(g_id = sdl_attach(&d)) || !(g_joystick = sdl_open(g_id))) { LOG("[gta] no virtual gamepad"); return 0; }
    LOG("[gta] virtual gamepad %u connected", g_id); return 1;
}
static void gta_detach(s2_pad *p) {   // p is already off the list
    (void)p; if (g_pads) { gta_read(NULL); return; }
    gta_drop(); g_touch = false;   // the touch controls come back
}
static int gta_player(s2_pad *p) { (void)p; return 0; }
__attribute__((used)) static const dm_switch2_front g_s2front = {.attach = gta_attach, .detach = gta_detach, .read = gta_read, .player = gta_player};

void dm_gta_test_read(void) { if (g_front.read) g_front.read(g_pads); }   // a report, for the simulator test

static void note(const char *s) {   // what happened in this start, for the laptop to read: Documents/switch2.txt
    static BOOL again; FILE *f = fopen([NSHomeDirectory() stringByAppendingPathComponent:@"Documents/switch2.txt"].fileSystemRepresentation, again ? "a" : "w"); again = YES;
    if (f) { fprintf(f, "%.0f %s\n", NSProcessInfo.processInfo.systemUptime, s); fclose(f); }
}
static UIButton *g_button;
@interface DmGamepad : UIView   // Addon.m's game view
- (void)tick;
- (void)drag:(UIPanGestureRecognizer *)g;
@end
@implementation DmGamepad { UIButton *_menu; }
- (instancetype)initWithFrame:(CGRect)r { return [super initWithFrame:r]; }
- (void)tick {   // the pairing button, over the game's touch controls while no Switch 2 controller is connected
    UIWindow *w = nil; for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class]) w = ((UIWindowScene *)s).keyWindow ?: w;
    if (!w.rootViewController) return;
    if (!g_button) {
        UIButtonConfiguration *c = UIButtonConfiguration.grayButtonConfiguration; c.image = [UIImage systemImageNamed:@"gamecontroller.fill"]; c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        g_button = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { (void)a; if (g_pads) { g_touch = true; note("touch buttons asked for"); } else dm_pairing_screen(); }]];
        g_button.accessibilityLabel = @"Pair a Switch 2 controller"; g_button.bounds = CGRectMake(0, 0, 44, 36); g_button.alpha = 0.6;
        [g_button addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
    }
    if (g_button.superview != w) { g_button.center = CGPointMake(w.safeAreaInsets.left + 0.30 * w.bounds.size.height, 24); [w addSubview:g_button]; note("icon added"); }
    if (w.subviews.lastObject != g_button) { [w bringSubviewToFront:g_button]; note("icon was covered, in front again"); }   // SDL puts its picture into the window again when the game starts
    BOOL on = g_pads != NULL; if (on != (g_button.tag == 1)) {   // connected: the same button brings the touch buttons back
        UIButtonConfiguration *c = g_button.configuration; c.image = [UIImage systemImageNamed:on ? @"hand.tap.fill" : @"gamecontroller.fill"]; g_button.configuration = c;
        g_button.tag = on; g_button.accessibilityLabel = on ? @"Show the touch buttons" : @"Pair a Switch 2 controller";
    }
    g_button.hidden = g_touch || w.rootViewController.presentedViewController;
}
- (void)drag:(UIPanGestureRecognizer *)g {
    UIView *s = g_button.superview; CGPoint d = [g translationInView:s]; [g setTranslation:CGPointZero inView:s]; CGRect in = CGRectInset(s.bounds, 22, 18);
    g_button.center = CGPointMake(MAX(CGRectGetMinX(in), MIN(CGRectGetMaxX(in), g_button.center.x + d.x)), MAX(CGRectGetMinY(in), MIN(CGRectGetMaxY(in), g_button.center.y + d.y)));
}
@end

static id (*g_info)(id, SEL, NSString *);
static id info(id self, SEL cmd, NSString *key) {   // zContainer's own Info.plist has the Bluetooth text iOS checks; the Bluetooth code looks in GTA's
    return g_info(self, cmd, key) ?: [key isEqual:@"NSBluetoothAlwaysUsageDescription"] ? @"Switch 2 controllers" : nil;
}
__attribute__((constructor)) static void gta_start(void) {
    dispatch_async(dispatch_get_main_queue(), ^{   // the app's libraries are loaded by then
        struct { const char *n; void **f; } want[] = {{"SDL_AttachVirtualJoystick", (void **)&sdl_attach}, {"SDL_DetachVirtualJoystick", (void **)&sdl_detach}, {"SDL_OpenJoystick", (void **)&sdl_open},
            {"SDL_CloseJoystick", (void **)&sdl_close}, {"SDL_SetJoystickVirtualAxis", (void **)&sdl_axis}, {"SDL_SetJoystickVirtualButton", (void **)&sdl_button}};
        for (int i = 0; i < 6; i++) if (!(*want[i].f = dlsym(RTLD_DEFAULT, want[i].n))) { LOG("[gta] %s not found: off", want[i].n); note(want[i].n); note("not found: off"); return; }
        g_info = (void *)method_setImplementation(class_getInstanceMethod(NSBundle.class, @selector(objectForInfoDictionaryKey:)), (IMP)info);
        static DmGamepad *game; game = [[DmGamepad alloc] initWithFrame:CGRectZero];   // Addon.m: the game is running, pads go straight to it
        NSTimer *t = [NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *x) { (void)x; [game tick]; }]; [NSRunLoop.mainRunLoop addTimer:t forMode:NSRunLoopCommonModes];
        LOG("[gta] ready"); note("ready");
    });
}
