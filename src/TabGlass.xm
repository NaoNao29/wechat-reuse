// WCGlow · TabGlass
// 0.1-2b：底部 tab 悬浮玻璃（开关 tag 64，kWCGKeyTabGlass，默认关）。
// 微信主界面的 tab 栏（UITabBar 或它的子类；具体类在设备上看诊断 `tab glass tree`）：
//   1) 栏自己的底（类名含 Background 的子视图，如 _UIBarBackground）、整宽不是按钮的子视图、高 ≤ 1.5pt 的细线都 hidden（原值记在栏上）；
//      translucent 设 YES（原值记着），让 tab 控制器把内容铺到栏后面，内容从玻璃后面透出来。
//   2) 栏里最底层插一块胶囊玻璃（tag kWCGTagTabGlass：左右各缩 16pt，底边在 home 指示条上面约 8pt，高 = 按钮区 + 10），
//      再插一块浅色的选中胶囊（tag kWCGTagTabPill）在选中那个按钮后面；按钮不换：%orig 布局之后把微信 / UIKit 自己的按钮
//      （类名含 TabBarButton；没有就栏的直接子控件里窄的）等分挪进胶囊里，角标 / 红点是按钮的子视图，跟着走；点按还是原按钮。
//   3) 选中变了（运行时钩 UITabBar setSelectedItem:，开关开着才装、只装一次，核对签名）选中胶囊动画挪过去。
//   关掉：拿掉两块玻璃，藏过的放回，translucent 换回，setNeedsLayout 让 UIKit 把按钮放回原位。
// 挂载：src/UIKitHooks.xm 的 UITabBar layoutSubviews（本来就一直装着），开关开着 / 改过才进来。
// 只认窗口根部的主 tab 栏：栏的 delegate 是 UITabBarController、它的视图铺满窗口、栏和窗口一样宽。

#import "WCG.h"
#import <substrate.h>

static BOOL WCGTabGlassEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyTabGlass]; }
BOOL WCGTabGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGTabGlassEnabledRead()); }

NSUInteger gWCGTabGlassTouchedN = 0;
static char kWCGTabSavedKey;   // 栏上：@{hid: NSMapTable(视图 → 原 hidden), tr: 原 translucent}
static BOOL gWCGTabTreeLogged = NO;
static IMP gWCGTabOrigSel = NULL;

static NSMutableDictionary *WCGTabSaved(UITabBar *bar, BOOL create) {
    NSMutableDictionary *d = objc_getAssociatedObject(bar, &kWCGTabSavedKey);
    if (!d && create) {
        d = [NSMutableDictionary dictionary];
        d[@"hid"] = [NSMapTable weakToStrongObjectsMapTable];
        d[@"bf"] = [NSMapTable weakToStrongObjectsMapTable];   // 按钮 → %orig 排的 frame（换回用）
        d[@"tr"] = @(bar.translucent);
        objc_setAssociatedObject(bar, &kWCGTabSavedKey, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        gWCGTabGlassTouchedN++;
    }
    return d;
}
static BOOL WCGTabIsMain(UITabBar *bar) {
    UIWindow *w = bar.window;
    if (!w || bar.bounds.size.width < w.bounds.size.width - 1) return NO;
    id dg = bar.delegate;
    if (![dg isKindOfClass:[UITabBarController class]]) return NO;
    UITabBarController *tbc = (UITabBarController *)dg;
    if (!tbc.isViewLoaded || tbc.tabBar != bar) return NO;
    CGRect r = [tbc.view convertRect:tbc.view.bounds toView:nil];
    return r.size.width >= w.bounds.size.width - 1 && r.size.height >= w.bounds.size.height - 1;
}
static BOOL WCGTabIsButton(UIView *x) {
    return [NSStringFromClass([x class]) containsString:@"TabBarButton"];
}
// 按钮：类名含 TabBarButton 的直接子视图；没有就直接子控件里宽 < 一半的
static NSArray<UIView *> *WCGTabButtons(UITabBar *bar) {
    NSMutableArray *bs = [NSMutableArray array];
    for (UIView *x in bar.subviews) if (WCGTabIsButton(x) && !x.hidden) [bs addObject:x];
    if (!bs.count) for (UIView *x in bar.subviews) if ([x isKindOfClass:[UIControl class]] && !x.hidden && x.bounds.size.width < bar.bounds.size.width / 2) [bs addObject:x];
    [bs sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat ax = CGRectGetMidX(a.frame), bx = CGRectGetMidX(b.frame);
        return ax < bx ? NSOrderedAscending : (ax > bx ? NSOrderedDescending : NSOrderedSame);
    }];
    return bs;
}
static void WCGTabTreeDump(UITabBar *bar) {
    if (gWCGTabTreeLogged) return;
    gWCGTabTreeLogged = YES;
    NSMutableArray *sup = [NSMutableArray array];
    for (Class c = [bar class]; c && sup.count < 5; c = class_getSuperclass(c)) [sup addObject:NSStringFromClass(c)];
    NSMutableString *ms = [NSMutableString stringWithFormat:@"tab glass tree cls=%@ frame=%@ safeB=%.0f translucent=%d items=%lu delegate=%@:", [sup componentsJoinedByString:@"<"],
        NSStringFromCGRect(bar.frame), bar.safeAreaInsets.bottom, bar.translucent, (unsigned long)bar.items.count, bar.delegate ? NSStringFromClass([bar.delegate class]) : @"nil"];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[bar, @0]];
    int n = 0;
    while (st.count && n < 60 && ms.length < 5000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != bar) {
            n++;
            NSString *t = [x isKindOfClass:[UILabel class]] ? ((UILabel *)x).text : nil;
            [ms appendFormat:@"\n  %*s%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), NSStringFromCGRect(x.frame), x.hidden ? @" H" : @"", x.alpha < 0.01 ? @" A0" : @"", t.length ? [NSString stringWithFormat:@" \"%@\"", t] : @""];
        }
        if (d < 3) for (UIView *c in [x.subviews reverseObjectEnumerator]) [st addObject:@[c, @(d + 1)]];
    }
    WCGDiagLog(ms);
}
static UIView *WCGTabSub(UITabBar *bar, NSInteger tag) {
    for (UIView *x in bar.subviews) if (x.tag == tag) return x;
    return nil;
}
static NSInteger WCGTabSelIndex(UITabBar *bar, NSUInteger n) {
    NSUInteger i = bar.selectedItem ? [bar.items indexOfObject:bar.selectedItem] : NSNotFound;
    return (i == NSNotFound || i >= n) ? -1 : (NSInteger)i;
}
// 胶囊和每个按钮槽的位置（栏坐标）
static CGRect WCGTabCapsule(UITabBar *bar) {
    CGFloat W = bar.bounds.size.width, H = bar.bounds.size.height, sb = bar.safeAreaInsets.bottom;
    CGFloat itemH = MAX(30, H - sb);
    CGFloat bm = sb > 0 ? MAX(8, sb - 13) : 8;   // home 指示条上面约 8pt
    CGFloat capH = MIN(itemH + 10, H - bm - 2);
    return CGRectMake(16, H - bm - capH, W - 32, capH);
}
static void WCGTabPillMove(UITabBar *bar, BOOL animated) {
    UIView *pill = WCGTabSub(bar, kWCGTagTabPill);
    if (!pill) return;
    NSArray *bs = WCGTabButtons(bar);
    NSInteger si = WCGTabSelIndex(bar, bs.count);
    pill.hidden = si < 0;
    if (si < 0) return;
    CGRect cap = WCGTabCapsule(bar);
    CGFloat slot = (cap.size.width - 12) / bs.count;
    CGRect f = CGRectMake(cap.origin.x + 6 + slot * si + 2, cap.origin.y + 5, slot - 4, cap.size.height - 10);
    if (CGRectEqualToRect(pill.frame, f)) return;
    pill.layer.cornerRadius = f.size.height / 2.0;
    if (animated && !CGRectIsEmpty(pill.frame)) [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ pill.frame = f; } completion:nil];
    else pill.frame = f;
}
static void WCGTabRestore(UITabBar *bar) {
    NSMutableDictionary *sv = WCGTabSaved(bar, NO);
    if (!sv) return;
    [WCGTabSub(bar, kWCGTagTabGlass) removeFromSuperview];
    [WCGTabSub(bar, kWCGTagTabPill) removeFromSuperview];
    NSMapTable *hid = sv[@"hid"];
    for (UIView *x in [[hid keyEnumerator] allObjects]) x.hidden = [[hid objectForKey:x] boolValue];
    NSMapTable *bf = sv[@"bf"];
    for (UIView *b in [[bf keyEnumerator] allObjects]) b.frame = [[bf objectForKey:b] CGRectValue];
    if (bar.translucent != [sv[@"tr"] boolValue]) bar.translucent = [sv[@"tr"] boolValue];
    objc_setAssociatedObject(bar, &kWCGTabSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gWCGTabGlassTouchedN) gWCGTabGlassTouchedN--;
    [bar setNeedsLayout];
    WCGDiagLog(@"tab glass restored");
}
static void WCGTabApply(UITabBar *bar) {
    WCGTabTreeDump(bar);
    NSArray<UIView *> *bs = WCGTabButtons(bar);
    if (!bs.count) { static int nb = 0; if (nb++ < 2) WCGDiagLog(@"tab glass: no buttons"); return; }
    NSMutableDictionary *sv = WCGTabSaved(bar, YES);
    NSMapTable *hid = sv[@"hid"];
    CGFloat W = bar.bounds.size.width;
    int hidN = 0;
    // 1) 底 / 整宽非按钮 / 细线
    for (UIView *x in bar.subviews) {
        if (x.tag == kWCGTagTabGlass || x.tag == kWCGTagTabPill || [bs containsObject:x]) continue;
        BOOL bgLike = [NSStringFromClass([x class]) containsString:@"Background"] || x.bounds.size.width >= W * 0.9 || (x.bounds.size.height <= 1.5 && x.bounds.size.width >= W * 0.5);
        if (!bgLike) continue;
        if (![hid objectForKey:x]) { if (x.hidden) continue; [hid setObject:@(x.hidden) forKey:x]; }
        if (!x.hidden) x.hidden = YES;
        hidN++;
    }
    if (!bar.translucent) bar.translucent = YES;
    // 2) 胶囊玻璃 + 选中胶囊（最底层，按钮在上面）
    CGRect cap = WCGTabCapsule(bar);
    UIVisualEffectView *g = (UIVisualEffectView *)WCGTabSub(bar, kWCGTagTabGlass);
    if (!g) {
        g = WCGMakeGlassView(UIBlurEffectStyleSystemChromeMaterial);
        g.tag = kWCGTagTabGlass;
        g.userInteractionEnabled = NO;
        g.clipsToBounds = YES;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        g.layer.borderWidth = 0.5;
        g.layer.borderColor = WCGSearchTileBorder().CGColor;
        [bar insertSubview:g atIndex:0];
    }
    UIView *pill = WCGTabSub(bar, kWCGTagTabPill);
    if (!pill) {
        pill = [UIView new];
        pill.tag = kWCGTagTabPill;
        pill.userInteractionEnabled = NO;
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        pill.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
            return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.16] : [UIColor colorWithWhite:0 alpha:0.07];
        }];
        [bar insertSubview:pill aboveSubview:g];
    }
    // 两块玻璃要在所有按钮下面
    NSUInteger lowB = NSNotFound;
    for (UIView *b in bs) { NSUInteger i = [bar.subviews indexOfObject:b]; if (i < lowB) lowB = i; }
    if (lowB != NSNotFound && [bar.subviews indexOfObject:g] > lowB) [bar insertSubview:g belowSubview:bar.subviews[lowB]];
    if ([bar.subviews indexOfObject:pill] < [bar.subviews indexOfObject:g]) [bar insertSubview:pill aboveSubview:g];
    if (lowB != NSNotFound) {
        NSUInteger lb2 = NSNotFound;
        for (UIView *b in bs) { NSUInteger i = [bar.subviews indexOfObject:b]; if (i < lb2) lb2 = i; }
        if ([bar.subviews indexOfObject:pill] > lb2) [bar insertSubview:pill belowSubview:bar.subviews[lb2]];
    }
    WCGSetFrameIfNeeded(g, cap);
    if (fabs(g.layer.cornerRadius - cap.size.height / 2.0) > 0.1) g.layer.cornerRadius = cap.size.height / 2.0;
    // 3) 按钮等分挪进胶囊（%orig 已经按原样排过；这里只改 frame）
    CGFloat slot = (cap.size.width - 12) / bs.count;
    NSMapTable *bf = sv[@"bf"];
    for (NSUInteger i = 0; i < bs.count; i++) {
        UIView *b = bs[i];
        CGFloat bh = MIN(b.frame.size.height, cap.size.height);
        CGRect f = CGRectMake(round(cap.origin.x + 6 + slot * i), round(cap.origin.y + (cap.size.height - bh) / 2.0), floor(slot), bh);
        if (!CGRectEqualToRect(b.frame, f)) [bf setObject:[NSValue valueWithCGRect:b.frame] forKey:b];   // %orig 排的位置
        WCGSetFrameIfNeeded(b, f);
    }
    WCGTabPillMove(bar, NO);
    if (!sv[@"logged"]) {
        sv[@"logged"] = @YES;
        WCGDiagLog([NSString stringWithFormat:@"tab glass on cls=%@ btns=%lu btnCls=%@ hid=%d cap=%@ sel=%ld", NSStringFromClass([bar class]), (unsigned long)bs.count,
            NSStringFromClass([bs.firstObject class]), hidN, NSStringFromCGRect(cap), (long)WCGTabSelIndex(bar, bs.count)]);
    }
}
// UIKitHooks.xm UITabBar layoutSubviews 调（%orig 之后）
void WCGTabGlassLayout(UITabBar *bar) {
    BOOL en = WCGTabGlassEnabled(), main = en && WCGTabIsMain(bar);
    BOOL on = en && main;
    if (en && !main && bar.window) {
        static int nm = 0;
        if (nm < 3) { nm++; WCGDiagLog([NSString stringWithFormat:@"tab glass skip not-main cls=%@ frame=%@ delegate=%@", NSStringFromClass([bar class]), NSStringFromCGRect(bar.frame), bar.delegate ? NSStringFromClass([bar.delegate class]) : @"nil"]); }
    }
    if (!on) { if (objc_getAssociatedObject(bar, &kWCGTabSavedKey)) WCGTabRestore(bar); return; }
    @try { WCGTabApply(bar); } @catch (NSException *e) { static int ne = 0; if (ne++ < 3) WCGDiagLog([NSString stringWithFormat:@"tab glass EXC %@", e.reason]); }
}
// 运行时钩 UITabBar setSelectedItem:（开关开着才装）：选中胶囊跟过去
static void WCGTabHookSetSel(UITabBar *self, SEL _cmd, UITabBarItem *item) {
    if (gWCGTabOrigSel) ((void (*)(id, SEL, id))gWCGTabOrigSel)(self, _cmd, item);
    if (objc_getAssociatedObject(self, &kWCGTabSavedKey) && WCGTabGlassEnabled()) { @try { WCGTabPillMove(self, YES); } @catch (__unused NSException *e) {} }
}
void WCGTabGlassInstall(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ WCGTabGlassInstall(); }); return; }
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SEL sel = @selector(setSelectedItem:);
        Method m = class_getInstanceMethod([UITabBar class], sel);
        char rt[8] = {0}, at[8] = {0};
        if (m) { method_getReturnType(m, rt, sizeof(rt)); if (method_getNumberOfArguments(m) == 3) method_getArgumentType(m, 2, at, sizeof(at)); }
        NSString *done = @"none";
        if (m && rt[0] == 'v' && at[0] == '@') {
            IMP orig = NULL;
            MSHookMessageEx([UITabBar class], sel, (IMP)WCGTabHookSetSel, &orig);
            if (orig) { gWCGTabOrigSel = orig; done = @"setSelectedItem:"; }
        }
        WCGDiagLog([NSString stringWithFormat:@"tab glass hooks: %@", done]);
        // 3 秒后窗口里还没认到主 tab 栏：记一下类名像 TabBar 的视图，看微信用的是不是 UITabBar
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gWCGTabTreeLogged || !WCGTabGlassEnabled()) return;
            NSMutableArray *hits = [NSMutableArray array];
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                NSMutableArray *q = [NSMutableArray arrayWithObject:w];
                NSUInteger i = 0;
                while (i < q.count && i < 1500 && hits.count < 8) {
                    UIView *x = q[i++];
                    if ([x isKindOfClass:[UIScrollView class]]) continue;
                    if ([NSStringFromClass([x class]) rangeOfString:@"TabBar" options:NSCaseInsensitiveSearch].location != NSNotFound && ![x isKindOfClass:[UITabBar class]]) { [hits addObject:[NSString stringWithFormat:@"%@<%@%@", NSStringFromClass([x class]), NSStringFromClass([x superclass]), NSStringFromCGRect([x convertRect:x.bounds toView:nil])]]; continue; }
                    [q addObjectsFromArray:x.subviews];
                }
            }
            WCGDiagLog([NSString stringWithFormat:@"tab glass: no main UITabBar laid out in 3s; tabbar-like=%@", hits.count ? [hits componentsJoinedByString:@" "] : @"-"]);
        });
    });
}
// 开关切了：让所有窗口里的 UITabBar 重新布局（开 = 装；关 = 换回）
void WCGTabGlassRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            NSMutableArray *q = [NSMutableArray arrayWithObject:w];
            NSUInteger i = 0;
            while (i < q.count && i < 1500) {
                UIView *x = q[i++];
                if ([x isKindOfClass:[UITabBar class]]) { [x setNeedsLayout]; continue; }
                if ([x isKindOfClass:[UIScrollView class]]) continue;
                [q addObjectsFromArray:x.subviews];
            }
        }
    });
}
