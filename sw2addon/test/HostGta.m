// Simulator test of the GTA V add-on: a stand-in app with SDL's virtual joystick functions; the add-on's own Bluetooth code gets a made-up controller
#import <UIKit/UIKit.h>
#import <CoreBluetooth/CoreBluetooth.h>
#import <objc/message.h>
#include "dm_input.h"
#include "pad_switch2_apple.h"
#include "Addon.h"
static int g_up; static int16_t g_axis[6]; static bool g_btn[15];
uint32_t SDL_AttachVirtualJoystick(const uint32_t *d) { g_up = d[0] == 136; return 7; }
bool SDL_DetachVirtualJoystick(uint32_t i) { g_up = 0; return i == 7; }
void *SDL_OpenJoystick(uint32_t i) { return i == 7 ? &g_up : NULL; }
void SDL_CloseJoystick(void *j) { (void)j; }
bool SDL_SetJoystickVirtualAxis(void *j, int a, int16_t v) { (void)j; g_axis[a] = v; return true; }
bool SDL_SetJoystickVirtualButton(void *j, int b, bool v) { (void)j; g_btn[b] = v; return true; }
static void end_test(const char *s, int line) { printf("%s (line %d)\n", s, line); fflush(stdout); FILE *f = fopen([@(getenv("SHOT_DIR")) stringByAppendingPathComponent:@"gta.txt"].UTF8String, "w"); if (f) { fprintf(f, "%s (line %d)\n", s, line); fclose(f); } sleep(1); exit(0); }   // also in a file: simctl can lose the last lines
static void boom(NSException *e) { end_test([NSString stringWithFormat:@"TEST FAILED: %@", e].UTF8String, 0); }
#define CHECK(x) do { if (!(x)) end_test("TEST FAILED: " #x, __LINE__); } while (0)
static UIWindow *g_win;
static void spin(double s) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static void shot(NSString *name) {
    spin(1); UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:g_win.bounds];
    NSData *d = [r PNGDataWithActions:^(UIGraphicsImageRendererContext *c) { (void)c; [g_win drawViewHierarchyInRect:g_win.bounds afterScreenUpdates:YES]; }];
    const char *o = getenv("SHOT_DIR"); if (o) [d writeToFile:[NSString stringWithFormat:@"%s/%@.png", o, name] atomically:YES];
}
static UIButton *button(void) { for (UIView *v in g_win.subviews) if ([v isKindOfClass:UIButton.class]) return (UIButton *)v; return nil; }
static void run(void) {
    NSSetUncaughtExceptionHandler(boom);
    spin(2.5); CHECK(button() && !button().hidden); UIViewController *r = g_win.rootViewController; g_win.rootViewController = nil; g_win.rootViewController = r;   // what SDL does when the game's picture arrives
    CHECK(g_win.subviews.lastObject != button()); spin(1.5); CHECK(g_win.subviews.lastObject == button() && !button().hidden); shot(@"gta-button");
    CHECK(dm_sw2_status() == 0 && dm_sw2_pair() && dm_sw2_status() != 0);
    id s = ((id (*)(id, SEL, id, uint16_t, int))objc_msgSend)([NSClassFromString(@"S2Session") alloc], sel_registerName("initWith:pid:use:"), nil, S2_PID_PRO, S2_ADV_TAKE);
    ((void (*)(id, SEL))objc_msgSend)(s, sel_registerName("attachPad")); CHECK(g_up && !strcmp(dm_sw2_pad_name(0), "Pro Controller 2"));
    s2_pad *p = ((s2_pad *(*)(id, SEL))objc_msgSend)(s, sel_registerName("pad")); s2_cal_default(&p->st.pro.cal[0]); s2_cal_default(&p->st.pro.cal[1]);
    p->st.pro.r = (s2_report){.buttons = S2_A | S2_ZR | S2_PLUS | S2_LEFT, .lx = 2048, .ly = 3248, .rx = 3248, .ry = 2048};
    extern void dm_gta_test_read(void); dm_gta_test_read();
    CHECK(g_btn[0] && g_btn[6] && g_btn[13] && !g_btn[1] && g_axis[5] == 32767 && g_axis[4] == -32768 && g_axis[1] < -30000 && abs(g_axis[0]) < 500 && g_axis[2] > 30000);
    spin(1.2); CHECK(!button().hidden && [button().accessibilityLabel isEqual:@"Show the touch buttons"]); shot(@"gta-connected");
    p->st.pro.r.buttons = 0; dm_gta_test_read(); CHECK(g_up);   // nothing pressed: still the controller
    [button() sendActionsForControlEvents:UIControlEventPrimaryActionTriggered]; dm_gta_test_read(); CHECK(!g_up); spin(1.2); CHECK(button().hidden);   // GTA sees no gamepad, so it draws its buttons
    dm_gta_test_read(); CHECK(!g_up); p->st.pro.r.buttons = S2_B; dm_gta_test_read(); CHECK(g_up && g_btn[1] && !g_btn[0]); spin(1.2); CHECK(!button().hidden);   // any press: the controller again
    extern void dm_pairing_screen(void); dm_pairing_screen(); shot(@"gta-pairing"); CHECK(g_win.rootViewController.presentedViewController);
    end_test("TEST PASSED", __LINE__);
}
@interface Scene : UIResponder <UIWindowSceneDelegate>
@end
@implementation Scene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
    (void)s; (void)o; g_win = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene]; g_win.rootViewController = [UIViewController new]; g_win.rootViewController.view.backgroundColor = UIColor.darkGrayColor; [g_win makeKeyAndVisible];
    [NSTimer scheduledTimerWithTimeInterval:1 repeats:NO block:^(NSTimer *t) { (void)t; run(); }];
}
@end
@interface App : UIResponder <UIApplicationDelegate>
@end
@implementation App
@end
int main(int c, char **v) { @autoreleasepool { return UIApplicationMain(c, v, nil, @"App"); } }
