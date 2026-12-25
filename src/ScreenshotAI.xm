// WCGlow · ScreenshotAI
// 0.1-0：移除截图「AI处理」（开关 tag 61，kWCGKeyNoScreenshotAI，默认关）。
// 微信截图后弹出的浮动入口里有一个「AI处理」。开关开着时：
//   1) 收到 UIApplicationUserDidTakeScreenshotNotification 后 2 秒内每 0.1 秒扫一遍所有窗口：
//      文字（UILabel.text / UIButton 标题 / accessibilityLabel，去掉首尾空白）正好是「AI处理」的视图 →
//      往上找最小的「浮动小视图」（有可见底色 / 圆角 / 阴影 / 毛玻璃，宽 ≤ 0.8 屏宽、高 ≤ 0.5 屏高）当容器藏掉；找不到就只藏它自己。
//      容器的类链（到窗口）记进诊断 `shot ai hide`。
//   2) 第一次找到时，把链上第一个不是 UIKit（UI / _UI 开头）、也不是 UILabel / UIButton 子类、不是全屏的类名记进 kWCGKeyScreenshotAIClass；
//      之后开关开着时（启动 / 开关打开时 WCGLazyHooksCheck）给这个类运行时装 didMoveToWindow 钩子（MSHookMessageEx，核对方法存在、签名 v@:），
//      进窗口马上在它自己的子树里找「AI处理」，找到就藏（文字可能稍后才设：0.05 / 0.15 / 0.3 秒再看）。
// 开关关着：不注册通知、不装钩子（打开后注册的通知在关掉后什么都不做）。类名都是运行时认的，没有猜的微信方法。

#import "WCG.h"
#import <substrate.h>

static BOOL WCGNoScreenshotAIEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyNoScreenshotAI]; }
BOOL WCGNoScreenshotAIEnabled(void) { WCG_PREF_CACHED(BOOL, WCGNoScreenshotAIEnabledRead()); }

static NSString * const kWCGShotAIText = @"AI处理";
static int gWCGShotAILogN = 0;
static IMP gWCGShotAIOrigMove = NULL;
static NSString *gWCGShotAIHookedCls = nil;

static NSString *WCGShotAITextOf(UIView *v) {
    NSString *t = nil;
    if ([v isKindOfClass:[UILabel class]]) t = ((UILabel *)v).text;
    else if ([v isKindOfClass:[UIButton class]]) t = [(UIButton *)v currentTitle];
    if (!t.length) t = v.accessibilityLabel;
    return [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}
static BOOL WCGShotAIIsUIKitName(NSString *cn) { return [cn hasPrefix:@"UI"] || [cn hasPrefix:@"_UI"]; }
// 浮动小视图：有可见底色 / 圆角 / 阴影 / 毛玻璃，而且不大
static BOOL WCGShotAIFloating(UIView *x, CGSize W) {
    CGSize z = x.bounds.size;
    if (z.width > W.width * 0.8 || z.height > W.height * 0.5 || z.width < 1 || z.height < 1) return NO;
    return [x isKindOfClass:[UIVisualEffectView class]] || WCGColorVisible(x.backgroundColor) || x.layer.cornerRadius > 2 || x.layer.shadowOpacity > 0.01;
}
static UIView *WCGShotAIContainerOf(UIView *hit, CGSize W) {
    UIView *start = [hit isKindOfClass:[UIButton class]] ? hit : hit.superview;
    for (UIView *x = start; x && ![x isKindOfClass:[UIWindow class]]; x = x.superview) {
        CGSize z = x.bounds.size;
        if (z.width >= W.width * 0.9 && z.height >= W.height * 0.9) break;   // 到全屏了
        if (WCGShotAIFloating(x, W)) return x;
    }
    return hit;
}
static NSString *WCGShotAIChain(UIView *v) {
    NSMutableArray *a = [NSMutableArray array];
    for (UIView *x = v; x && a.count < 10; x = x.superview) [a addObject:[NSString stringWithFormat:@"%@%@", NSStringFromClass([x class]), NSStringFromCGRect(x.frame)]];
    return [a componentsJoinedByString:@" < "];
}
static UIView *WCGShotAIFindIn(UIView *root, NSUInteger cap) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < cap) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01) continue;
        if ([WCGShotAITextOf(x) isEqualToString:kWCGShotAIText]) return x;
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
static void WCGShotAIInstallMoveHook(NSString *cn);
// 链上第一个能记的类名（非 UIKit、非标签 / 按钮、非全屏）
static void WCGShotAILearn(UIView *hit, UIView *container, CGSize W) {
    NSString *learn = nil;
    for (UIView *x = container; x && ![x isKindOfClass:[UIWindow class]]; x = x.superview) {
        CGSize z = x.bounds.size;
        if (z.width >= W.width * 0.9 && z.height >= W.height * 0.9) break;
        NSString *cn = NSStringFromClass([x class]);
        if (WCGShotAIIsUIKitName(cn) || [x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UIButton class]]) continue;
        learn = cn; break;
    }
    if (!learn.length) return;
    if (![[[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyScreenshotAIClass] isEqualToString:learn]) {
        WCGSetPref(kWCGKeyScreenshotAIClass, learn);
        WCGDiagLog([NSString stringWithFormat:@"shot ai learned cls=%@", learn]);
    }
    WCGShotAIInstallMoveHook(learn);
}
static BOOL WCGShotAIHideIn(UIView *root, NSString *via, NSUInteger cap) {
    UIView *hit = WCGShotAIFindIn(root, cap);
    if (!hit) return NO;
    UIWindow *w = hit.window;
    CGSize W = w ? w.bounds.size : [UIScreen mainScreen].bounds.size;
    UIView *c = WCGShotAIContainerOf(hit, W);
    c.hidden = YES;
    if (gWCGShotAILogN++ < 8) WCGDiagLog([NSString stringWithFormat:@"shot ai hide via=%@ hit=%@ container=%@ chain=%@", via, NSStringFromClass([hit class]), NSStringFromClass([c class]), WCGShotAIChain(c)]);
    WCGShotAILearn(hit, c, W);
    return YES;
}
static NSArray<UIWindow *> *WCGShotAIWindows(void) {
    NSMutableArray *ws = [NSMutableArray array];
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (!w.hidden) [ws addObject:w];
    }
    return ws;
}
static void WCGShotAIPoll(int left) {
    if (!WCGNoScreenshotAIEnabled()) return;
    BOOL hit = NO;
    @try { for (UIWindow *w in WCGShotAIWindows()) if (WCGShotAIHideIn(w, @"poll", 6000)) hit = YES; } @catch (__unused NSException *e) {}
    if (left <= 0) { if (!hit && gWCGShotAILogN < 8) { gWCGShotAILogN++; WCGDiagLog(@"shot ai: not found in 2s"); } return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGShotAIPoll(left - 1); });
}
// ---------- 记下的类：didMoveToWindow 钩子 ----------
static void WCGShotAIMoveHook(UIView *self, SEL _cmd) {
    if (gWCGShotAIOrigMove) ((void (*)(id, SEL))gWCGShotAIOrigMove)(self, _cmd);
    if (!self.window || !WCGNoScreenshotAIEnabled() || ![NSStringFromClass([self class]) isEqualToString:gWCGShotAIHookedCls ?: @""]) return;
    @try {
        if (WCGShotAIHideIn(self, @"hook", 300)) return;
        __weak UIView *ws = self;
        for (NSNumber *d in @[@0.05, @0.15, @0.3]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *s = ws;
            if (s.window && !s.hidden && WCGNoScreenshotAIEnabled()) { @try { WCGShotAIHideIn(s, @"hook+", 300); } @catch (__unused NSException *e) {} }
        });
    } @catch (__unused NSException *e) {}
}
// 只装一个类、一次（类名变了也不重装，下次启动按新类名装）
static void WCGShotAIInstallMoveHook(NSString *cn) {
    if (gWCGShotAIHookedCls || !cn.length) return;
    Class c = NSClassFromString(cn);
    if (!c || ![c isSubclassOfClass:[UIView class]] || [c isSubclassOfClass:[UILabel class]] || [c isSubclassOfClass:[UIButton class]]) return;
    SEL sel = @selector(didMoveToWindow);
    Method m = class_getInstanceMethod(c, sel);
    char rt[8] = {0};
    if (m) method_getReturnType(m, rt, sizeof(rt));
    if (!m || rt[0] != 'v' || method_getNumberOfArguments(m) != 2) return;
    IMP orig = NULL;
    MSHookMessageEx(c, sel, (IMP)WCGShotAIMoveHook, &orig);
    if (!orig) return;
    gWCGShotAIOrigMove = orig;
    gWCGShotAIHookedCls = [cn copy];
    WCGDiagLog([NSString stringWithFormat:@"shot ai hook didMoveToWindow cls=%@", cn]);
}
// 开关开着时调（WCGLazyHooksCheck）：注册截图通知（一次）+ 记下的类装钩子
void WCGShotAIInstall(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ WCGShotAIInstall(); }); return; }
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationUserDidTakeScreenshotNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *n) {
            if (WCGNoScreenshotAIEnabled()) WCGShotAIPoll(20);
        }];
        WCGDiagLog(@"shot ai observer installed");
    });
    WCGShotAIInstallMoveHook([[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyScreenshotAIClass]);
}

// ================= 0.1-2x 第 9 项：截图后留下一层像阴影的东西（IMG_2977）—— 先看清楚是什么 =================
// 不分开关（只读、只记）：收到 UIApplicationUserDidTakeScreenshotNotification 时给所有窗口（≤6 层、≤800 个视图）拍一份视图指针快照，
// 0.3 / 1 / 3 秒后再扫一遍，快照里没有的视图（新窗口整个算新）记 `shot overlay t= n= | 类{frame 窗口坐标} a= win=<窗口类>`（每次 ≤12 个、≤1200 字），
// 每个进程只跟前 3 次截图。不移除任何东西。
static NSHashTable *WCGShotSnap(void) {
    NSHashTable *s = [NSHashTable weakObjectsHashTable];
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[w, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 800) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            [s addObject:x];
            if (d < 6) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
    }
    return s;
}
static void WCGShotOverlayDiff(NSHashTable *before, double t) {
    NSMutableString *ms = [NSMutableString string];
    int n = 0, shown = 0;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[w, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 800) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (![before containsObject:x]) {
                n++;
                if (shown < 12 && ms.length < 1200 && !x.hidden) {
                    shown++;
                    [ms appendFormat:@" | %@%@ a=%.2f win=%@", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:nil]), x.alpha, NSStringFromClass([w class])];
                }
                continue;   // 新视图的子树不再展开（只记最上面那个）
            }
            if (d < 6) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
    }
    WCGDiagLog([NSString stringWithFormat:@"shot overlay t=%.1f n=%d%@", t, n, ms.length ? ms : @" none"]);
}
__attribute__((constructor)) static void WCGShotOverlayInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationUserDidTakeScreenshotNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *note) {
            static int shots = 0;
            if (shots >= 3) return;
            shots++;
            NSHashTable *before = nil;
            @try { before = WCGShotSnap(); } @catch (__unused NSException *e) { return; }
            for (NSNumber *dt in @[@0.3, @1.0, @3.0]) {
                double t = dt.doubleValue;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    @try { WCGShotOverlayDiff(before, t); } @catch (__unused NSException *e) {}
                });
            }
        }];
    });
}
