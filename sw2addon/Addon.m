// Switch 2 pairing add-on: one zContainer tweak for every nxnative game built from seedds/nxnative 1e33142f, so no game is rebuilt. The games already have the
// Bluetooth code (dm/host/pad_switch2_apple.m); this adds the pairing screen, its two buttons, and keeps a controller paired before Play connected into the game.
// The game's functions and variables are found by name in its own symbol table. Anything missing, or a game with the screen built in: the add-on does nothing.
#import <UIKit/UIKit.h>
#import <CoreBluetooth/CoreBluetooth.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <dlfcn.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include "pad_switch2_apple.h"
#include "dm_input.h"
#include "Addon.h"

void dm_pairing_screen(void);   // PairingScreen.swift
#define SAY(...) fprintf(stderr, "[sw2 add-on] " __VA_ARGS__)

static int (*g_start)(const dm_switch2_front *);
static s2_pad *(*g_list)(void);
static dm_switch2_front *g_front;
static const dm_switch2_front *g_game_front;   // the game's own front end (DmGamepad.m g_s2front)
static __strong CBCentralManager **g_central;
static __strong id *g_delegate;
static __strong NSMutableDictionary<NSUUID *, id> **g_sessions;
static int *g_joy;   // the game shows each Joy-Con to its game on its own
static void (*g_joy_attach)(int, uint32_t);
static BOOL g_on, g_playing;   // pairing was turned on in this start; the game view exists

static BOOL find_symbols(Class cls) {
    Dl_info di; if (!cls || !dladdr((__bridge const void *)cls, &di)) return NO;
    const struct mach_header_64 *h = di.dli_fbase; if (h->magic != MH_MAGIC_64) return NO;
    const struct symtab_command *st = NULL; const struct segment_command_64 *le = NULL, *tx = NULL;
    const struct load_command *lc = (const void *)(h + 1);
    for (uint32_t i = 0; i < h->ncmds; i++, lc = (const void *)((const char *)lc + lc->cmdsize)) {
        if (lc->cmd == LC_SYMTAB) st = (const void *)lc;
        if (lc->cmd == LC_SEGMENT_64) { const struct segment_command_64 *s = (const void *)lc; if (!strcmp(s->segname, SEG_LINKEDIT)) le = s; else if (!strcmp(s->segname, SEG_TEXT)) tx = s; }
    }
    if (!st || !le || !tx) return NO;
    intptr_t slide = (intptr_t)h - (intptr_t)tx->vmaddr; const char *base = (const char *)(slide + le->vmaddr - le->fileoff);
    const struct nlist_64 *sy = (const void *)(base + st->symoff); const char *str = base + st->stroff;
    struct { const char *name; void **to; } want[] = {{"_dm_switch2_start", (void **)&g_start}, {"_dm_switch2_pads", (void **)&g_list}, {"_g_front", (void **)&g_front},
        {"_g_central", (void **)(void *)&g_central}, {"_g_delegate", (void **)(void *)&g_delegate}, {"_g_sessions", (void **)(void *)&g_sessions}, {"_g_s2front", (void **)(void *)&g_game_front},
        {"_g_joy", (void **)&g_joy}, {"_dm_joy_attach", (void **)&g_joy_attach}};
    int seen[9] = {0};
    for (uint32_t i = 0; i < st->nsyms; i++) {
        if ((sy[i].n_type & N_STAB) || (sy[i].n_type & N_TYPE) != N_SECT || sy[i].n_un.n_strx >= st->strsize) continue;
        const char *n = str + sy[i].n_un.n_strx;
#ifndef GTA   // there the add-on itself holds the Bluetooth code
        if (!strcmp(n, "_dm_sw2_pair")) { SAY("this game has the pairing screen itself\n"); return NO; }
#endif
        for (int k = 0; k < 9; k++) if (!strcmp(n, want[k].name)) { *want[k].to = (void *)(slide + sy[i].n_value); seen[k]++; }
    }
    for (int k = 0; k < 9; k++) if (seen[k] != 1) { SAY("%s found %d times: off\n", want[k].name, seen[k]); return NO; }   // twice: which one is not known
    return YES;
}

// Before the game starts no pad is a player
static int wait_attach(s2_pad *p) { (void)p; return 1; }
static int wait_player(s2_pad *p) { (void)p; return -1; }
static const dm_switch2_front g_wait = {.attach = wait_attach, .player = wait_player};
bool dm_sw2_pair(void) {
    if (!*g_central) {
        setenv("DM_SW2", "1", 1);
        if (!g_start(g_playing ? g_game_front : &g_wait)) return false;
    }
    g_on = YES;
    return true;
}
int dm_sw2_status(void) {   // the order of PairingScreen.swift PairStatus
    CBCentralManager *c = *g_central; if (!c) return 0;
    switch (c.state) {
        case CBManagerStatePoweredOn: break;
        case CBManagerStateUnauthorized: return 3;
        case CBManagerStatePoweredOff: case CBManagerStateUnsupported: return 2;
        default: return 1;
    }
    for (id s in (*g_sessions).allValues) if (![[s valueForKey:@"live"] boolValue]) return 5;
    return 4;
}
static s2_pad *pad_at(int i) { s2_pad *d = g_list(); while (d && i-- > 0) d = d->next; return d; }
const char *dm_sw2_pad_name(int i) {
    s2_pad *d = pad_at(i); if (!d) return NULL;
    if (d->st.pro.have) return "Pro Controller 2";
    return d->st.left.have && d->st.right.have ? "Joy-Con 2 pair" : d->st.left.have ? "Joy-Con 2 (left)" : "Joy-Con 2 (right)";
}
int dm_sw2_pad_kind(int i) { s2_pad *d = pad_at(i); return !d ? -1 : d->st.pro.have ? 0 : d->st.left.have && d->st.right.have ? 1 : d->st.left.have ? 2 : 3; }
static int older(s2_pad *d) { int n = 0; while (d && (d = d->next)) n++; return n; }   // new pads go to the front of the list
int dm_sw2_pad_player(int i) {   // before the game starts: the number it will get, first connected first
    s2_pad *d = pad_at(i); int p = d && g_front->player ? g_front->player(d) : -1;
    return p >= 0 ? p : older(d);
}
// Each controller as it is held upright: every button with its own bit (S2_A...), sticks -1..1 with y up
uint32_t dm_sw2_pad_buttons(int i) {
    s2_pad *d = pad_at(i); if (!d) return 0;
    return (d->st.pro.have ? d->st.pro.r.buttons : 0) | (d->st.left.have ? d->st.left.r.buttons : 0) | (d->st.right.have ? d->st.right.r.buttons : 0);
}
float dm_sw2_pad_axis(int i, int k) {
    s2_pad *d = pad_at(i); if (!d) return 0;
    const s2_dev *v = d->st.pro.have ? &d->st.pro : k < 2 ? &d->st.left : &d->st.right; if (!v->have) return 0;
    float x = 0, y = 0;
    if (k < 2) s2_cal_apply(&v->cal[0], v->r.lx, v->r.ly, &x, &y); else s2_cal_apply(&v->cal[v == &d->st.pro], v->r.rx, v->r.ry, &x, &y);
    return k & 1 ? y : x;
}
// The game splits a pair when SL + SR are held and joins it when L + R are; here the same from the screen
static NSString *const kTwo = @"sw2.twoPlayers";   // PairingScreen.swift saves it
static BOOL two_players(void) { return [NSUserDefaults.standardUserDefaults boolForKey:kTwo]; }
// With 2 Players on, a Joy-Con 2 is a whole controller held sideways (rail up): most games never turn a lone Joy-Con themselves, and the left one has no A, so its player could
// not confirm anything. A B X Y go by place, SL SR are L R, L/R and ZL/ZR are ZL ZR, - is +, and the stick is turned with it.
static s2_dev sideways(const s2_dev *d, BOOL left) {
    static const uint32_t L[][2] = {{S2_DOWN, S2_A}, {S2_LEFT, S2_B}, {S2_RIGHT, S2_X}, {S2_UP, S2_Y}, {S2_SL_L, S2_L}, {S2_SR_L, S2_R}, {S2_L, S2_ZL}, {S2_ZL, S2_ZR}, {S2_MINUS, S2_PLUS}, {S2_LSTICK, S2_LSTICK}, {S2_CAPTURE, S2_CAPTURE}},
        R[][2] = {{S2_X, S2_A}, {S2_A, S2_B}, {S2_Y, S2_X}, {S2_B, S2_Y}, {S2_SL_R, S2_L}, {S2_SR_R, S2_R}, {S2_R, S2_ZL}, {S2_ZR, S2_ZR}, {S2_PLUS, S2_PLUS}, {S2_RSTICK, S2_LSTICK}, {S2_HOME, S2_HOME}};
    s2_dev o = *d; const s2_cal c = d->cal[0]; s2_cal *n = &o.cal[0]; uint16_t x = left ? d->r.lx : d->r.rx, y = left ? d->r.ly : d->r.ry;
    o.pid = S2_PID_PRO; o.r.buttons = 0;
    for (int i = 0; i < 11; i++) if (d->r.buttons & (left ? L : R)[i][0]) o.r.buttons |= (left ? L : R)[i][1];
    if (left) { o.r.lx = 4096 - y; n->cx = 4096 - c.cy; n->maxx = c.miny; n->minx = c.maxy; o.r.ly = x; n->cy = c.cx; n->maxy = c.maxx; n->miny = c.minx; }
    else { o.r.lx = y; n->cx = c.cy; n->maxx = c.maxy; n->minx = c.miny; o.r.ly = 4096 - x; n->cy = 4096 - c.cx; n->maxy = c.minx; n->miny = c.maxx; }
    o.r.rx = o.r.ry = 2048; s2_cal_default(&o.cal[1]);
    return o;
}
static void (*g_read)(s2_pad *);
static void turned_read(s2_pad *p) {
    BOOL left = p->st.left.have;
    if (!two_players() || p->st.pro.have || left == !!p->st.right.have) { g_read(p); return; }
    s2_pad_state was = p->st;
    p->st.pro = sideways(left ? &was.left : &was.right, left); p->st.left.have = p->st.right.have = 0;
    g_read(p);
    p->st = was;
}
static void whole_controllers(BOOL on) {
    if (on && g_front->read && g_front->read != turned_read) { g_read = g_front->read; g_front->read = turned_read; }
    const char *m = getenv("DM_PAD_MERGE"); int joy = !on && !(m && atoi(m)); if (*g_joy == joy) return;
    for (s2_pad *p = g_list(); p; p = p->next) {
        int pl = g_front->player ? g_front->player(p) : -1;
        if (pl >= 0 && !p->st.pro.have) g_joy_attach(pl, on ? 0 : (p->st.left.have ? 1 : 0) | (p->st.right.have ? 2 : 0) | DM_JOY_2);
    }
    *g_joy = joy;
}
void dm_sw2_share(bool on) {
    id left = nil, right = nil;
    whole_controllers(on);
    for (s2_pad *p = g_list(); p; p = p->next) if (!p->st.pro.have && p->st.left.have != p->st.right.have) p->alone = on;   // alone: the next Joy-Con starts a pad of its own
    for (id s in (*g_sessions).allValues) {
        s2_pad *p = ((s2_pad *(*)(id, SEL))objc_msgSend)(s, sel_registerName("pad")); if (!p || p->st.pro.have) continue;
        BOOL pair = p->st.left.have && p->st.right.have, r = [[s valueForKey:@"pid"] intValue] == S2_PID_JOYCON_R;
        if (on && pair && r && [s respondsToSelector:sel_registerName("leavePair")]) { ((void (*)(id, SEL))objc_msgSend)(s, sel_registerName("leavePair")); return; }
        if (!on && !pair) { if (r) right = right ?: s; else left = left ?: s; }
    }
    if (left && right && [right respondsToSelector:sel_registerName("joinPadOf:")]) ((void (*)(id, SEL, id))objc_msgSend)(right, sel_registerName("joinPadOf:"), left);
}
// L + R held would make two players one again: not with 2 Players on
static void (*g_join)(id, SEL, id);
static void join_pad(id self, SEL cmd, id stay) { if (!two_players()) g_join(self, cmd, stay); }
// While the screen is open its button presses stay out of the game behind it
static void (*g_held_read)(s2_pad *); static int (*g_held_blocked)(void); static BOOL g_held;
static int held_blocked(void) { return 1; }
void dm_sw2_hold(bool on) {
    if (on && !g_held) { g_held_read = g_front->read; g_held_blocked = g_front->blocked; g_front->read = NULL; g_front->blocked = held_blocked; g_held = YES; }
    else if (!on && g_held) { g_held = NO; if (g_front->blocked == held_blocked) { g_front->read = g_held_read; g_front->blocked = g_held_blocked; } }   // else: the game put its own in
}

static UIAction *pair_action(void) {
    return [UIAction actionWithTitle:@"Pair a Switch 2 controller" image:[UIImage systemImageNamed:@"dot.radiowaves.left.and.right"] identifier:nil handler:^(UIAction *a) { (void)a; dm_pairing_screen(); }];
}
// The game view starts the Bluetooth code again with empty lists. The connection made on the settings screen is put back, and each pad asks the game for a player.
static id (*g_init)(id, SEL, CGRect);
static id pad_view_init(id self, SEL cmd, CGRect r) {
    CBCentralManager *central = *g_central; id delegate = *g_delegate; NSMutableDictionary *sessions = *g_sessions;
    BOOL keep = g_on && !g_playing && central;
    if (two_players()) setenv("DM_PAD_MERGE", "0", 1);
    if (g_on) { setenv("DM_SW2", "1", 1); [NSUserDefaults.standardUserDefaults setObject:@"1" forKey:@"launcher.DM_SW2"]; }   // Play saved the settings screen's older choice
    self = g_init(self, cmd, r);
    g_playing = YES;
    if (keep && *g_central != central) {
        (*g_central).delegate = nil;   // the new one never scans
        *g_central = central; *g_delegate = delegate; *g_sessions = sessions;
        NSMutableSet *asked = [NSMutableSet new], *refused = [NSMutableSet new];   // a pair of Joy-Cons is two sessions on one pad
        s2_pad *(*pad_of)(id, SEL) = (s2_pad *(*)(id, SEL))objc_msgSend; SEL pad = sel_registerName("pad");
        NSArray *first = [sessions.allValues sortedArrayUsingComparator:^NSComparisonResult(id a, id b) { return [@(older(pad_of(a, pad))) compare:@(older(pad_of(b, pad)))]; }];
        for (id s in first) {
            s2_pad *p = pad_of(s, pad); if (!p) continue;
            NSValue *v = [NSValue valueWithPointer:p];
            if (![asked containsObject:v]) { [asked addObject:v]; if (!g_front->attach(p)) [refused addObject:v]; }
            if ([refused containsObject:v]) ((void (*)(id, SEL, NSString *))objc_msgSend)(s, sel_registerName("fail:"), @"all players are taken");
        }
        SAY("%lu controllers kept from the settings screen\n", (unsigned long)(asked.count - refused.count));
    }
    if (two_players()) dm_sw2_share(true);
    UIButton *b = [self valueForKey:@"_menu"];
    if ([b isKindOfClass:UIButton.class] && b.menu) b.menu = [UIMenu menuWithTitle:b.menu.title children:[@[pair_action()] arrayByAddingObjectsFromArray:b.menu.children]];
    return self;
}

// A strip above the game's settings screen, in space taken from its safe area, so it covers nothing
static void (*g_appear)(id, SEL, BOOL);
static void view_will_appear(UIViewController *self, SEL cmd, BOOL animated) {
    g_appear(self, cmd, animated);
    static char done;
    if (![NSStringFromClass(self.class) containsString:@"LauncherView"] || objc_getAssociatedObject(self, &done)) return;
    objc_setAssociatedObject(self, &done, @YES, OBJC_ASSOCIATION_RETAIN);
    UIEdgeInsets in = self.additionalSafeAreaInsets; in.top += 48; self.additionalSafeAreaInsets = in;
    UIButtonConfiguration *c = UIButtonConfiguration.tintedButtonConfiguration;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule; c.buttonSize = UIButtonConfigurationSizeSmall; c.imagePadding = 6;
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:pair_action()];
    b.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:b];
    [NSLayoutConstraint activateConstraints:@[[b.centerXAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.centerXAnchor],
                                              [b.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:-6]]];
}

__attribute__((constructor)) static void addon_start(void) {
    Class pad = objc_getClass("DmGamepad"), central = objc_getClass("S2Central");
    if (!pad || !find_symbols(central)) return;
    Method m = class_getInstanceMethod(pad, @selector(initWithFrame:)), a = class_getInstanceMethod(UIViewController.class, @selector(viewWillAppear:));
    if (!m || !a || !class_getInstanceVariable(pad, "_menu")) { SAY("the game view is not as expected: off\n"); return; }
    g_init = (void *)method_getImplementation(m); class_replaceMethod(pad, @selector(initWithFrame:), (IMP)pad_view_init, method_getTypeEncoding(m));
    Method j = class_getInstanceMethod(objc_getClass("S2Session"), sel_registerName("joinPadOf:")); if (j) g_join = (void *)method_setImplementation(j, (IMP)join_pad);
    [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) {
        (void)t; if (!*g_central) return;
        if (two_players()) dm_sw2_share(true);   // also in the game, when a controller comes later
        static int held; BOOL down = NO; for (s2_pad *p = g_list(); p; p = p->next) down |= s2_pad_capture(&p->st);
        held = down ? held + 1 : 0; if (held == 3 && !g_held) [NSNotificationCenter.defaultCenter postNotificationName:@"sw2.captureHeld" object:nil];   // Clips.m saves the last 30 seconds
    }];
    g_appear = (void *)method_setImplementation(a, (IMP)view_will_appear);
    SAY("ready\n");
}
