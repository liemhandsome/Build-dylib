//
//  ComboOnly.dylib - chi co: bat/tat khoa combo + chinh gia tri combo (Block Blast, iOS arm64)
//  - Nut tron "C" keo tha duoc; cham de mo/dong bang dieu khien
//  - Cong tac: bat/tat khoa combo | O nhap so: gia tri combo
//
#import <UIKit/UIKit.h>
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach-o/getsect.h>
#include <stdint.h>
#include <string.h>
#include <stdlib.h>

typedef void *(*GetInstanceFn)(void);
// Game build nay: evalString(engine, script, len, rval, fileName, fileNameLen, flag)
typedef bool (*EvalStringFn)(void *self, const char *script, size_t len, void *rval,
                             const char *fileName, size_t fileNameLen, int flag);

static GetInstanceFn g_getInstance = NULL;
static EvalStringFn  g_evalString  = NULL;

// Game da bi strip symbol nen dung dia chi co dinh (chua cong slide), lay tu libBlockBlastMimi.dylib
static const uintptr_t kGetInstanceAddr = 0x100ed3a78;   // se::ScriptEngine::getInstance
static const uintptr_t kEvalStringAddr  = 0x100ed5f74;   // se::ScriptEngine::evalString
static const char *kImageName = "fangkuaipintu-mobile";  // ten file thuc thi cua game
static const char *kGetInstanceSym = "_ZN2se12ScriptEngine11getInstanceEv";
static const char *kEvalStringSym  = "_ZN2se12ScriptEngine10evalStringEPKclPNS_5ValueES2_";

#include "payload_js.h"      // sinh boi Makefile: payload_js[], payload_js_len
static char *g_payload = NULL;

static NSString *const kEnabledKey = @"ComboOnly.enabled";
static NSString *const kValueKey   = @"ComboOnly.value";
static const long kMaxCombo = 9999999;

static CFAbsoluteTime g_start = 0;      // thoi diem nap dylib
static const double kEngineDelay = 12.0; // doi game khoi dong xong roi moi cham vao engine
static BOOL g_armed = NO;        // chi cham vao engine sau khi nguoi dung thao tac (giong Mimi)
static BOOL g_injected = NO;     // payload da duoc nap
static BOOL g_dirty = YES;       // co thay doi can gui xuong game
static int  g_tick = 0;
static BOOL g_badVersion = NO;          // dia chi khong khop phien ban game -> khong goi

static BOOL g_enabled = NO;
static long g_value   = 20;

#pragma mark - Engine

static BOOL resolveEngine(void) {
    if (g_getInstance && g_evalString) return YES;
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name || !strstr(name, kImageName)) continue;
        const struct mach_header_64 *h = (const struct mach_header_64 *)_dyld_get_image_header(i);
        if (!h || h->filetype != MH_EXECUTE) continue;
        intptr_t slide = _dyld_get_image_vmaddr_slide(i);
        uintptr_t a1 = kGetInstanceAddr + slide, a2 = kEvalStringAddr + slide;
        unsigned long tsz = 0;
        uintptr_t tb = (uintptr_t)getsegmentdata(h, "__TEXT", &tsz);
        if (!tb || a1 < tb || a1 >= tb + tsz || a2 < tb || a2 >= tb + tsz) {
            NSLog(@"[ComboOnly] dia chi nam ngoai __TEXT (slide=%#lx text=%#lx size=%#lx) -> sai phien ban game, khong goi engine",
                  (long)slide, (long)tb, (long)tsz);
            g_badVersion = YES;
            return NO;
        }
        g_getInstance = (GetInstanceFn)a1;
        g_evalString  = (EvalStringFn)a2;
        NSLog(@"[ComboOnly] image=%s slide=%#lx get=%p eval=%p", name, (long)slide, g_getInstance, g_evalString);
        return YES;
    }
    // Du phong: neu game chua bi strip symbol
    g_getInstance = (GetInstanceFn)dlsym(RTLD_DEFAULT, kGetInstanceSym);
    g_evalString  = (EvalStringFn) dlsym(RTLD_DEFAULT, kEvalStringSym);
    if (g_getInstance && g_evalString) NSLog(@"[ComboOnly] dlsym OK");
    return (g_getInstance && g_evalString);
}

static void evalJS(void *engine, const char *src, const char *fname) {
    g_evalString(engine, src, strlen(src), NULL, fname, strlen(fname), 0);
}

static void applySettings(void) {
    if (g_badVersion) return;
    if (CFAbsoluteTimeGetCurrent() - g_start < kEngineDelay) return;   // engine chua san sang
    if (!g_armed) return;                                              // cho nguoi dung thao tac truoc
    if (!resolveEngine()) { static int warned; if (!warned++) NSLog(@"[ComboOnly] khong tim thay engine"); return; }
    void *engine = g_getInstance();
    if (!engine) return;
    if (!g_injected) {
        NSLog(@"[ComboOnly] inject payload");
        evalJS(engine, g_payload, "combo_payload.js");
        g_injected = YES;
        g_dirty = YES;
    }
    if (g_dirty || (++g_tick % 5 == 0)) {       // gui lai dinh ky 5s/lan, hoac ngay khi co thay doi
        char buf[160];
        snprintf(buf, sizeof buf, "if(window.__fc){window.__fc.enabled=%s;window.__fc.value=%ld;}",
                 g_enabled ? "true" : "false", g_value);
        evalJS(engine, buf, "combo_set.js");
        g_dirty = NO;
    }
}

#pragma mark - UI

@interface ComboUI : NSObject <UITextFieldDelegate>
@property (nonatomic, strong) UIView *root, *panel;
@property (nonatomic, strong) UISwitch *sw;
@property (nonatomic, strong) UITextField *field;
+ (instancetype)shared;
- (void)install;
@end

@implementation ComboUI

+ (instancetype)shared {
    static ComboUI *s; static dispatch_once_t t;
    dispatch_once(&t, ^{ s = [ComboUI new]; });
    return s;
}

- (UIWindow *)keyWindow {
    UIApplication *app = UIApplication.sharedApplication;
    for (UIScene *sc in app.connectedScenes) {
        if ([sc isKindOfClass:UIWindowScene.class] && sc.activationState == UISceneActivationStateForegroundActive)
            for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) return w;
    }
    return app.windows.firstObject;
}

- (void)install {
    if (self.root) return;
    UIWindow *win = [self keyWindow];
    if (!win) return;

    self.root = [[UIView alloc] initWithFrame:CGRectMake(12, 120, 200, 40)];

    // Nut tron mo/dong
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.frame = CGRectMake(0, 0, 40, 40);
    btn.layer.cornerRadius = 20;
    btn.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    [btn setTitle:@"C" forState:UIControlStateNormal];
    [btn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [btn addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [btn addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
    [self.root addSubview:btn];

    // Bang dieu khien
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(0, 46, 200, 92)];
    self.panel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.75];
    self.panel.layer.cornerRadius = 10;
    self.panel.hidden = YES;

    UILabel *l1 = [[UILabel alloc] initWithFrame:CGRectMake(12, 10, 100, 31)];
    l1.text = @"Khóa combo"; l1.textColor = UIColor.whiteColor; l1.font = [UIFont systemFontOfSize:14];
    self.sw = [[UISwitch alloc] initWithFrame:CGRectMake(135, 10, 51, 31)];
    self.sw.on = g_enabled;
    [self.sw addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];

    UILabel *l2 = [[UILabel alloc] initWithFrame:CGRectMake(12, 52, 80, 30)];
    l2.text = @"Giá trị"; l2.textColor = UIColor.whiteColor; l2.font = [UIFont systemFontOfSize:14];
    self.field = [[UITextField alloc] initWithFrame:CGRectMake(90, 52, 98, 30)];
    self.field.borderStyle = UITextBorderStyleRoundedRect;
    self.field.keyboardType = UIKeyboardTypeNumberPad;
    self.field.text = [NSString stringWithFormat:@"%ld", g_value];
    self.field.delegate = self;
    [self.field addTarget:self action:@selector(changed) forControlEvents:UIControlEventEditingChanged];

    UIToolbar *tb = [[UIToolbar alloc] initWithFrame:CGRectMake(0, 0, 320, 40)];
    tb.items = @[[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],
                 [[UIBarButtonItem alloc] initWithTitle:@"Xong" style:UIBarButtonItemStyleDone target:self.field action:@selector(resignFirstResponder)]];
    self.field.inputAccessoryView = tb;

    for (UIView *v in @[l1, self.sw, l2, self.field]) [self.panel addSubview:v];
    [self.root addSubview:self.panel];
    [win addSubview:self.root];
}

- (void)togglePanel {
    self.panel.hidden = !self.panel.hidden;
    if (!self.panel.hidden) g_armed = YES;    // nguoi dung mo bang -> game da chay, cho phep inject
    // Khung root phai bao trum ca bang, neu khong cac nut ben trong khong nhan duoc cham
    CGRect f = self.root.frame;
    f.size.height = self.panel.hidden ? 40 : (46 + 92);
    self.root.frame = f;
}

- (void)drag:(UIPanGestureRecognizer *)g {
    UIView *sv = self.root.superview;
    CGPoint d = [g translationInView:sv];
    self.root.center = CGPointMake(self.root.center.x + d.x, self.root.center.y + d.y);
    [g setTranslation:CGPointZero inView:sv];
}

- (void)changed {
    g_armed = YES; g_dirty = YES;
    g_enabled = self.sw.on;
    long v = strtol(self.field.text.UTF8String ?: "0", NULL, 10);
    if (v < 0) v = 0;
    if (v > kMaxCombo) { v = kMaxCombo; self.field.text = [NSString stringWithFormat:@"%ld", v]; }
    g_value = v;
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
    [u setBool:g_enabled forKey:kEnabledKey];
    [u setInteger:g_value forKey:kValueKey];
    applySettings();
}
@end

#pragma mark - Entry

static void startOnMain(void) {
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
    g_enabled = [u boolForKey:kEnabledKey];
    if ([u objectForKey:kValueKey]) g_value = [u integerForKey:kValueKey];

    [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
        [[ComboUI shared] install];     // chi tao 1 lan
        applySettings();                // inject payload + dong bo cong tac/gia tri
    }];
}

__attribute__((constructor))
static void comboonly_init(void) {
    g_start = CFAbsoluteTimeGetCurrent();
    g_payload = (char *)calloc(payload_js_len + 1, 1);   // them \0 cuoi chuoi
    memcpy(g_payload, payload_js, payload_js_len);
    dispatch_async(dispatch_get_main_queue(), ^{ startOnMain(); });
}
