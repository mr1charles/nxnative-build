// Simulator test of the add-on: a stand-in game with the real, unchanged Bluetooth code (pad_switch2_apple.m), a stand-in settings screen and game view
#import <UIKit/UIKit.h>
#include "pad_switch2_apple.m"
#include "Addon.h"
void dm_pairing_screen(void);
void dm_pairing_test_page(int pad);   // opens the tester, for the pictures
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

@interface S2Session (Test)
- (void)attachPad;
- (void)joinPadOf:(S2Session *)stay;
@end
static int g_attached;
static int game_attach(s2_pad *p) { (void)p; g_attached++; return 1; }
static int game_player(s2_pad *p) { (void)p; return g_attached ? 0 : -1; }
static uint64_t g_m; static int32_t g_st[4];
static void game_read(s2_pad *p) { s2_pad_input(&p->st, &g_m, g_st); }
static const dm_switch2_front g_s2front = {.read = game_read, .attach = game_attach, .player = game_player};

@interface DmGamepad : UIView
@end
@implementation DmGamepad { UIButton *_menu; }
- (instancetype)initWithFrame:(CGRect)r {
    if ((self = [super initWithFrame:r])) {
        _menu = [UIButton buttonWithType:UIButtonTypeCustom]; _menu.menu = [UIMenu menuWithTitle:@"More" children:@[[UIDeferredMenuElement elementWithUncachedProvider:^(void (^d)(NSArray *)) { d(@[]); }]]];
        dm_switch2_start(&g_s2front);
    }
    return self;
}
- (UIMenu *)menuNow { return _menu.menu; }
@end
@interface TestLauncherViewController : UIViewController   // the add-on looks for "LauncherView" in the class name
@end
@implementation TestLauncherViewController
- (void)viewDidLoad {
    [super viewDidLoad]; self.view.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1]; self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    UIView *v = [UIView new]; v.backgroundColor = UIColor.darkGrayColor; v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:g.topAnchor], [v.bottomAnchor constraintEqualToAnchor:g.bottomAnchor], [v.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16], [v.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16]]];
}
@end

static UIWindow *g_win;
static void end_test(const char *s, int line) { printf("%s (line %d)\n", s, line); fflush(stdout); FILE *f = fopen([@(getenv("SHOT_DIR")) stringByAppendingPathComponent:@"pairing.txt"].UTF8String, "w"); if (f) { fprintf(f, "%s (line %d)\n", s, line); fclose(f); } sleep(1); exit(0); }   // also in a file: simctl can lose the last lines
static void boom(NSException *e) { end_test([NSString stringWithFormat:@"TEST FAILED: %@", e].UTF8String, 0); }
#define CHECK(x) do { if (!(x)) end_test("TEST FAILED: " #x, __LINE__); } while (0)
static void spin(double s) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static void shot(NSString *name) {
    spin(1.5);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:g_win.bounds];
    [[r PNGDataWithActions:^(UIGraphicsImageRendererContext *c) { (void)c; [g_win drawViewHierarchyInRect:g_win.bounds afterScreenUpdates:YES]; }] writeToFile:[NSString stringWithFormat:@"%s/%@.png", getenv("SHOT_DIR"), name] atomically:YES];
}
static void run(void) {
    NSSetUncaughtExceptionHandler(boom);
    shot(@"addon-launcher");
    CHECK(g_win.rootViewController.additionalSafeAreaInsets.top == 48);
    CHECK(dm_sw2_status() == 0 && !dm_sw2_pad_name(0));
    CHECK(dm_sw2_pair() && g_central && dm_sw2_status() != 0);
    S2Session *s = [[S2Session alloc] initWith:(CBPeripheral *)nil pid:S2_PID_PRO use:S2_ADV_TAKE];
    g_sessions[[NSUUID UUID]] = s; [s attachPad];
    CHECK(dm_sw2_pad_name(0) && !strcmp(dm_sw2_pad_name(0), "Pro Controller 2") && !dm_sw2_pad_name(1));
    CHECK(s2_player(s.pad) == -1 && dm_sw2_pad_buttons(0) == 0 && dm_sw2_pad_kind(0) == 0 && dm_sw2_pad_kind(1) == -1);
    s.pad->st.pro.r.buttons = S2_A; CHECK(dm_sw2_pad_buttons(0) == S2_A);
    s.pad->st.pro.r.lx = 3400; s.pad->st.pro.r.ly = 2048; s.pad->st.pro.r.rx = s.pad->st.pro.r.ry = 2048; CHECK(dm_sw2_pad_axis(0, 0) > 0.5 && fabsf(dm_sw2_pad_axis(0, 1)) < 0.1 && fabsf(dm_sw2_pad_axis(0, 2)) < 0.1);
    dm_pairing_screen(); shot(@"addon-pairing");
    CHECK(g_win.rootViewController.presentedViewController && g_front.blocked && g_front.blocked() && !g_front.read);   // presses stay out of the game
    s.pad->st.pro.r.buttons = S2_A | S2_ZL | S2_UP; dm_pairing_test_page(0); shot(@"addon-tester");
    s.pad->st.pro.have = 0; s.pad->st.left = s.pad->st.right = s.pad->st.pro; s.pad->st.left.have = s.pad->st.right.have = 1; spin(0.3); dm_pairing_test_page(0); shot(@"addon-tester-joycon");
    CHECK(dm_sw2_pad_kind(0) == 1); 
    // two players share a pair, then play as one again
    S2Session *rs = [[S2Session alloc] initWith:(CBPeripheral *)nil pid:S2_PID_JOYCON_R use:S2_ADV_TAKE], *ls = [[S2Session alloc] initWith:(CBPeripheral *)nil pid:S2_PID_JOYCON_L use:S2_ADV_TAKE];
    s2_pad *keep = s.pad; id key = g_sessions.allKeys[0]; [g_sessions removeAllObjects]; rs.pad = ls.pad = keep; g_sessions[[NSUUID UUID]] = rs; g_sessions[[NSUUID UUID]] = ls;
    dm_sw2_share(true); CHECK(dm_sw2_pad_kind(0) == 3 && dm_sw2_pad_kind(1) == 2 && dm_sw2_pad_player(0) == 1 && dm_sw2_pad_player(1) == 0 && dm_sw2_pad_kind(2) == -1);
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sw2.twoPlayers"]; spin(0.5); shot(@"addon-two-players");
    [rs joinPadOf:ls]; CHECK(dm_sw2_pad_kind(1) == 2);   // L + R held: still two players
    { s2_pad *l = ls.pad; l->alone = 0; spin(0.5); CHECK(l->alone); s2_dev r0 = rs.pad->st.right; memset(&rs.pad->st.right, 0, sizeof r0);   // only the left one is there
      s2_pad *n = s2_pad_for(S2_PID_JOYCON_R); CHECK(n && n != l); s2_pad_unlink(n); free(n); rs.pad->st.right = r0; }   // a right one that connects later does not join it
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sw2.twoPlayers"]; dm_sw2_share(false); CHECK(dm_sw2_pad_kind(0) == 1 && dm_sw2_pad_kind(1) == -1);
    [g_sessions removeAllObjects]; g_sessions[key] = s; rs.pad = ls.pad = NULL;
    s.pad->st.left.have = s.pad->st.right.have = 0; s.pad->st.pro.have = 1;
    [g_win.rootViewController dismissViewControllerAnimated:NO completion:nil]; spin(0.5); CHECK(!g_front.blocked && !g_front.read);
    // Play: the settings screen saves its older choice, then the game view starts the Bluetooth code again
    setenv("DM_SW2", "0", 1);
    CBCentralManager *c = g_central; NSMutableDictionary *all = g_sessions; s2_pad *p = s.pad;
    DmGamepad *v = [[DmGamepad alloc] initWithFrame:g_win.bounds];
    CHECK(g_central == c && g_sessions == all && all.count == 1 && g_pads == p && c.delegate == g_delegate);
    CHECK(g_attached == 1 && g_front.attach == game_attach && s2_player(p) == 0 && atoi(getenv("DM_SW2")) == 1);
    CHECK([[NSUserDefaults.standardUserDefaults stringForKey:@"launcher.DM_SW2"] isEqual:@"1"]);
    CHECK([v menuNow].children.count == 2 && [[v menuNow].children[0].title containsString:@"Switch 2"]);
    spin(1.2); CHECK(all.count == 1);   // the once-a-second light write still runs
    // 2 Players: a lone Joy-Con is a whole controller held sideways
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sw2.twoPlayers"]; spin(0.5); CHECK(!g_joy && g_front.read != game_read);
    s2_dev j = p->st.pro; s2_cal_default(&j.cal[0]); memset(&p->st, 0, sizeof p->st); j.r.lx = j.r.rx = 2048; j.r.ly = j.r.ry = 3200;   // stick up as held upright
    j.r.buttons = S2_DOWN | S2_MINUS | S2_SL_L; p->st.left = j; g_front.read(p);
    CHECK(g_m == (DM_BTN_A | DM_BTN_PLUS | DM_BTN_L) && g_st[0] < -25000 && abs(g_st[1]) < 3000 && p->st.left.have && !p->st.pro.have);
    j.r.buttons = S2_X | S2_SR_R; memset(&p->st, 0, sizeof p->st); p->st.right = j; g_front.read(p);
    CHECK(g_m == (DM_BTN_A | DM_BTN_R) && g_st[0] > 25000 && abs(g_st[1]) < 3000);
    j.r.buttons = S2_A; p->st.right = j; g_front.read(p); CHECK(g_m == DM_BTN_B);
    dm_sw2_hold(true); CHECK(!g_front.read); dm_sw2_hold(false); CHECK(g_front.read);
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sw2.twoPlayers"]; dm_sw2_share(false); g_front.read(p); CHECK(g_joy && g_m == DM_BTN_A);
    __block int saves = 0; [NSNotificationCenter.defaultCenter addObserverForName:@"sw2.captureHeld" object:nil queue:nil usingBlock:^(NSNotification *x) { (void)x; saves++; }];
    p->st.right.r.buttons = S2_CAPTURE; spin(2); p->st.right.r.buttons = 0; CHECK(saves == 1);   // held once: one clip
    end_test("TEST PASSED", __LINE__);
}
@interface Scene : UIResponder <UIWindowSceneDelegate>
@end
@implementation Scene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
    (void)s; (void)o; g_win = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene]; g_win.rootViewController = [TestLauncherViewController new]; [g_win makeKeyAndVisible];
    [NSTimer scheduledTimerWithTimeInterval:1 repeats:NO block:^(NSTimer *t) { (void)t; run(); }];   // not from the main queue: it would be stuck until run() ends
}
@end
@interface App : UIResponder <UIApplicationDelegate>
@end
@implementation App
@end
int main(int c, char **v) { @autoreleasepool { [NSUserDefaults.standardUserDefaults removeObjectForKey:@"launcher.DM_SW2"]; return UIApplicationMain(c, v, nil, @"App"); } }
