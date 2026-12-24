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
static UIView *WCGTabCFindIn(UIView *root, int maxD);   // 0.1-2c
static void WCGTabCLayout(UIView *cont);
static void WCGTabCHookClass(UIView *cont);
static BOOL WCGTabCScan(void);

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
static UIView *WCGTabSub(UIView *bar, NSInteger tag) {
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
    // 0.1-2e 第 3 项：选中变了 → 弹簧滑过去（阻尼 0.72，约 0.45 秒，像 iOS 26）
    if (animated && !CGRectIsEmpty(pill.frame)) [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ pill.frame = f; } completion:nil];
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
        if (x.tag == kWCGTagTabGlass || x.tag == kWCGTagTabPill || x.tag == 9491 || [bs containsObject:x]) continue;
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
    // 0.1-2c：栏里是微信自己的 tab 项（MMMainTabBarItemView）：走自定义容器那套，UITabBar 按钮那套不做
    UIView *cont = (en || gWCGTabGlassTouchedN) ? WCGTabCFindIn(bar, 3) : nil;
    if (cont) {
        if (objc_getAssociatedObject(bar, &kWCGTabSavedKey)) WCGTabRestore(bar);
        if (en) WCGTabCHookClass(cont);
        WCGTabCLayout(cont);
        return;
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
        // 0.1-2o：别等 3 秒——立刻和短间隔重试扫描，冷启动/回首页 tab 不延迟
        for (NSNumber *d in @[@0, @0.1, @0.25, @0.5, @1, @2])
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([d doubleValue] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (WCGTabGlassEnabled()) { @try { WCGTabCScan(); } @catch (__unused NSException *e) {} }
            });
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *n) {
            if (WCGTabGlassEnabled()) { @try { WCGTabCScan(); } @catch (__unused NSException *e) {} }
        }];
        [NSTimer scheduledTimerWithTimeInterval:0.4 repeats:YES block:^(__unused NSTimer *t) {
            if (WCGTabGlassEnabled()) { @try { WCGTabCScan(); } @catch (__unused NSException *e) {} }
        }];   // 返回后栏被过渡视图带走时，0.4 秒内自己补回来
        // 3 秒后窗口里还没认到主 tab 栏：记一下类名像 TabBar 的视图，看微信用的是不是 UITabBar
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gWCGTabTreeLogged || !WCGTabGlassEnabled()) return;
            if (WCGTabCScan()) return;   // 0.1-2c：微信自己的 tab 栏找到了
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
        @try { WCGTabCScan(); } @catch (__unused NSException *e) {}   // 0.1-2c
    });
}

// ================= 0.1-2c 第 4 项：微信自己的 tab 栏（MMMainTabBarItemView）=================
// 0.1-2b 设备诊断：`tab glass: no main UITabBar laid out in 3s; tabbar-like=MMMainTabBarItemView<WCTabBarItemView x4`——微信的 tab 项是自己的视图。
// 认法：窗口里类名含 TabBarItemView 的视图（≥ 2 个、同一个父视图）→ 父视图 = 容器（第一次记 `tab glass custom tree`：类链 + 子树）。
//   1) 容器和往上到 UITabBar（≤ 3 层）：底色清掉、类名含 Background / 整宽非 tab 项 / 细线的子视图 hidden（原值记在容器上）；在 UITabBar 里就 translucent = YES。
//   2) 容器最底层：胶囊玻璃（tag 9485，左右各 16，底边在 home 指示条上约 8pt）+ 浅色选中胶囊（tag 9486）；tab 项 frame 等分挪进胶囊（微信排的 frame 记着）。
//   3) 选中：tab 控制器 selectedIndex（项数对得上）→ tab 项自己的 isSelected / selected（核对返回 BOOL）；每个 tab 项加一个不挡触摸的点按手势，点了 0.05 秒后重算选中（动画）。
//   4) 再排：容器在 UITabBar 里 → 原来的 UITabBar layoutSubviews 钩子；不在 → 运行时钩容器类 layoutSubviews（开关开着才装；UIKit 类不钩）。
static char kWCGTabCSavedKey;   // 容器上：@{hid, bg, bf, tr(bar)}
static BOOL WCGTabIsItemView(UIView *x) { return [NSStringFromClass([x class]) containsString:@"TabBarItemView"]; }
static NSArray<UIView *> *WCGTabCItems(UIView *cont) {
    NSMutableArray *a = [NSMutableArray array];
    for (UIView *x in cont.subviews) if (WCGTabIsItemView(x) && !x.hidden) [a addObject:x];
    [a sortUsingComparator:^NSComparisonResult(UIView *p, UIView *q) {
        CGFloat px = CGRectGetMidX(p.frame), qx = CGRectGetMidX(q.frame);
        return px < qx ? NSOrderedAscending : (px > qx ? NSOrderedDescending : NSOrderedSame);
    }];
    return a;
}
// 窗口 / 视图下找容器（广度优先，不进滚动视图）
static UIView *WCGTabCFindIn(UIView *root, int maxD) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[root, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 2500) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != root && WCGTabIsItemView(x)) { UIView *c = x.superview; return WCGTabCItems(c).count >= 2 ? c : nil; }
        if ([x isKindOfClass:[UIScrollView class]] && x != root) continue;
        if (d < maxD) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    return nil;
}
static UITabBar *WCGTabCBarOf(UIView *cont) {
    int d = 0;
    for (UIView *v = cont; v && d < 4; v = v.superview, d++) if ([v isKindOfClass:[UITabBar class]]) return (UITabBar *)v;
    return nil;
}
static UITabBarController *WCGTabCController(UIView *cont) {
    for (UIResponder *r = cont.nextResponder; r; r = r.nextResponder) if ([r isKindOfClass:[UITabBarController class]]) return (UITabBarController *)r;
    UIViewController *root = cont.window.rootViewController;
    if ([root isKindOfClass:[UITabBarController class]]) return (UITabBarController *)root;
    for (UIViewController *c in root.childViewControllers) if ([c isKindOfClass:[UITabBarController class]]) return (UITabBarController *)c;
    return nil;
}
static BOOL WCGTabCItemSelected(UIView *it, BOOL *known) {
    for (NSString *sn in @[@"isSelected", @"selected"]) {
        SEL s = NSSelectorFromString(sn);
        Method m = class_getInstanceMethod([it class], s);
        if (!m || method_getNumberOfArguments(m) != 2) continue;
        char rt[8] = {0};
        method_getReturnType(m, rt, sizeof(rt));
        if (rt[0] != 'c' && rt[0] != 'B') continue;
        *known = YES;
        return ((BOOL (*)(id, SEL))objc_msgSend)(it, s);
    }
    return NO;
}
static NSInteger WCGTabCSelIndex(UIView *cont, NSArray *items, NSString **via) {
    UITabBarController *tbc = WCGTabCController(cont);
    if (tbc && tbc.viewControllers.count == items.count && tbc.selectedIndex < items.count) { *via = @"tbc"; return (NSInteger)tbc.selectedIndex; }
    BOOL known = NO;
    for (NSUInteger i = 0; i < items.count; i++) { if (WCGTabCItemSelected(items[i], &known)) { *via = @"item"; return (NSInteger)i; } }
    *via = known ? @"item(none)" : @"none";
    return -1;
}
// 0.1-2d 第 6 项：胶囊高度固定（有 home 条 62，没有 56），只按窗口安全区算，贴容器底边；0.1-2c 按容器高算，微信把容器在 90 / 83 之间来回设，
// 胶囊就在 66 / 59 之间跳（诊断 cap= 两种高度交替）。
// 0.1-2e 第 3 项：宽 / 高 / 离底可调（设置页 tab 悬浮玻璃下三根滑杆，没存 = 自动 = 0.1-2d 的值）。胶囊水平居中。
// 高 + 离底超过容器高时，胶囊顶贴容器顶（容器外面点不到 tab 项）。
static CGFloat WCGTabSafeBottom(UIView *v) {
    if (v.window) return v.window.safeAreaInsets.bottom;
    for (UIWindow *w in [UIApplication sharedApplication].windows) if (w.isKeyWindow) return w.safeAreaInsets.bottom;
    return v.safeAreaInsets.bottom;
}
static CGFloat WCGTabPrefOr(NSString *key, CGFloat lo, CGFloat hi, CGFloat dflt) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:key];
    if (![v respondsToSelector:@selector(doubleValue)]) return dflt;
    return MIN(MAX([v doubleValue], lo), hi);
}
static CGFloat WCGTabWidthPctFor(CGFloat W) { return WCGTabPrefOr(kWCGKeyTabWidthPct, 40, 100, W > 64 ? (W - 56) / W * 100.0 : 100); }
static CGFloat WCGTabHeightFor(CGFloat sb) { return WCGTabPrefOr(kWCGKeyTabHeight, 40, 100, sb > 0 ? 62 : 56); }
static CGFloat WCGTabBottomFor(CGFloat sb) { return WCGTabPrefOr(kWCGKeyTabBottom, 0, 80, sb > 0 ? MAX(8, sb - 13) : 8); }
CGFloat WCGTabWidthPctGet(void) { return WCGTabWidthPctFor([UIScreen mainScreen].bounds.size.width); }
CGFloat WCGTabHeightGet(void) { return WCGTabHeightFor(WCGTabSafeBottom(nil)); }
CGFloat WCGTabBottomGet(void) { return WCGTabBottomFor(WCGTabSafeBottom(nil)); }
static CGRect WCGTabCCapsule(UIView *cont) {
    CGFloat W = cont.bounds.size.width, H = cont.bounds.size.height;
    CGFloat sb = WCGTabSafeBottom(cont);
    CGFloat bm = WCGTabBottomFor(sb);
    CGFloat capH = WCGTabHeightFor(sb);
    CGFloat capW = round(W * WCGTabWidthPctFor(W) / 100.0);
    CGFloat y = H - bm - capH;   // 允许伸出容器上方（容器不裁剪），离底部调大就是往上抬，不压高度
    if (cont.window) {   // 返回过渡中容器会被系统挪动，按窗口坐标补偿，栏钉在离屏幕底 bm 处不动
        CGRect cw = [cont convertRect:cont.bounds toView:nil];
        y -= (CGRectGetMaxY(cw) - cont.window.bounds.size.height);
    }
    return CGRectMake(round((W - capW) / 2.0), y, capW, capH);
}
// ================= 0.1-2f 第 6 项：选中胶囊换成真的液态玻璃小胶囊 =================
// 截图 IMG_2853：选中胶囊是一块平的灰色（0.1-2b 起就是 UIView + 浅灰底色）。现在：胶囊（tag 9486）= 透明容器（0.5pt 浅色边框 + 淡阴影），
// 里面一块玻璃（UIGlassEffect，有 setInteractive: 就开；没有 → 模糊 + 白 0.25 / 深色白 0.12 的染色），圆角 = 高 / 2 跟着胶囊。
// 拖的时候（WCGTabCDrag）：胶囊放大 1.15（照旧）、边框变亮变粗（白 0.9、1pt）、阴影加深，手指下的 tab 项按距离放大到 1.12（照旧，镜头感）；
// 松手弹簧回去，边框 / 阴影换回。选 tab 的路径不变（诊断 tab drag select via=control）。
static char kWCGTabPillGlassKey;   // 胶囊上：里面那块玻璃
static UIColor *WCGTabPillBorder(BOOL lit) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        BOOL dk = t.userInterfaceStyle == UIUserInterfaceStyleDark;
        return [UIColor colorWithWhite:1 alpha:lit ? 0.9 : (dk ? 0.28 : 0.6)];
    }];
}
static UIView *WCGTabPillMake(void) {
    UIView *pill = [UIView new];
    pill.tag = kWCGTagTabPill; pill.userInteractionEnabled = NO;
    pill.backgroundColor = [UIColor clearColor];
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    UIVisualEffect *eff = nil;
    Class gc = NSClassFromString(@"UIGlassEffect");
    SEL es = NSSelectorFromString(@"effectWithStyle:");
    if (gc && [gc respondsToSelector:es]) {
        @try {
            id e = ((id (*)(id, SEL, NSInteger))objc_msgSend)(gc, es, 0);
            if ([e isKindOfClass:[UIVisualEffect class]]) {
                SEL is = NSSelectorFromString(@"setInteractive:");
                if ([e respondsToSelector:is]) ((void (*)(id, SEL, BOOL))objc_msgSend)(e, is, YES);
                eff = e;
            }
        } @catch (__unused NSException *ex) { eff = nil; }
    }
    BOOL liquid = eff != nil;
    if (!eff) eff = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
    UIVisualEffectView *g = [[UIVisualEffectView alloc] initWithEffect:eff];
    g.userInteractionEnabled = NO; g.clipsToBounds = YES;
    g.layer.cornerCurve = kCACornerCurveContinuous;
    g.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    if (!liquid) g.contentView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return [UIColor colorWithWhite:1 alpha:t.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.12 : 0.25];
    }];
    [pill addSubview:g];
    objc_setAssociatedObject(pill, &kWCGTabPillGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    pill.layer.borderWidth = 0.5;
    pill.layer.borderColor = [WCGTabPillBorder(NO) resolvedColorWithTraitCollection:pill.traitCollection].CGColor;
    pill.layer.shadowColor = [UIColor blackColor].CGColor;
    pill.layer.shadowOpacity = 0.12; pill.layer.shadowRadius = 6; pill.layer.shadowOffset = CGSizeMake(0, 2);
    static BOOL logged = NO;
    if (!logged) { logged = YES; WCGDiagLog([NSString stringWithFormat:@"tab pill glass via=%@", liquid ? @"glass" : @"blur+tint"]); }
    return pill;
}
// 圆角 / 阴影路径跟着胶囊的大小（frame 变了调）；lit：1 = 拖动中的亮边，0 = 平常，-1 = 只同步形状
static void WCGTabPillStyle(UIView *pill, int lit) {
    CGRect b = pill.bounds;
    CGFloat r = b.size.height / 2.0;
    if (fabs(pill.layer.cornerRadius - r) > 0.1) pill.layer.cornerRadius = r;
    UIView *g = objc_getAssociatedObject(pill, &kWCGTabPillGlassKey);
    if (g) { if (!CGRectEqualToRect(g.frame, b)) g.frame = b; if (fabs(g.layer.cornerRadius - r) > 0.1) g.layer.cornerRadius = r; }
    if (b.size.width > 0) pill.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:r].CGPath;
    if (lit < 0 || !g) return;
    // 0.1-2m：照参考视频——平时选中胶囊是平的浅灰填充（无边框无阴影），拖动时才变玻璃镜头
    if (lit > 0) {
        pill.backgroundColor = [UIColor clearColor]; g.alpha = 1;
        pill.layer.borderColor = [WCGTabPillBorder(YES) resolvedColorWithTraitCollection:pill.traitCollection].CGColor;
        pill.layer.borderWidth = 1; pill.layer.shadowOpacity = 0.2; pill.layer.shadowRadius = 10;
    } else {
        pill.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
            return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.18] : [UIColor colorWithRed:0.914 green:0.914 blue:0.922 alpha:1];
        }];
        g.alpha = 0; pill.layer.borderWidth = 0; pill.layer.shadowOpacity = 0;
    }
}
// 0.1-2m：参考视频里选中图标/文字是黑色（不是微信绿）
static void WCGTabBlacken(UIView *v, int depth) {
    if (depth > 4) return;
    if ([v isKindOfClass:[UILabel class]]) ((UILabel *)v).textColor = [UIColor labelColor];
    else if ([v isKindOfClass:[UIImageView class]]) v.tintColor = [UIColor labelColor];
    for (UIView *x in v.subviews) WCGTabBlacken(x, depth + 1);
}
static char kWCGTabCDragKey;   // 容器上：@YES = 正在拖选中胶囊（布局不动它）
static void WCGTabCPillMove(UIView *cont, BOOL animated) {
    UIView *pill = WCGTabSub(cont, kWCGTagTabPill);
    if (!pill || [objc_getAssociatedObject(cont, &kWCGTabCDragKey) boolValue]) return;
    if (!CATransform3DIsIdentity(pill.layer.transform)) pill.transform = CGAffineTransformIdentity;
    NSArray *items = WCGTabCItems(cont);
    for (UIView *it in items) WCGTabBlacken(it, 0);
    NSString *via = nil;
    NSInteger si = WCGTabCSelIndex(cont, items, &via);
    pill.hidden = si < 0;
    if (si < 0 || !items.count) return;
    CGRect cap = WCGTabCCapsule(cont);
    CGFloat slot = (cap.size.width - 12) / items.count;
    CGRect f = CGRectMake(cap.origin.x + 6 + slot * si + 2, cap.origin.y + 5, slot - 4, cap.size.height - 10);
    if (CGRectEqualToRect(pill.frame, f)) { WCGTabPillStyle(pill, 0); return; }
    pill.layer.cornerRadius = f.size.height / 2.0;
    // 0.1-2e 第 3 项：选中变了 → 弹簧滑过去（阻尼 0.72，约 0.45 秒，像 iOS 26）
    if (animated && !CGRectIsEmpty(pill.frame)) [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ pill.frame = f; } completion:nil];
    else pill.frame = f;
    WCGTabPillStyle(pill, 0);   // 0.1-2f：玻璃圆角 / 阴影路径 / 边框（玻璃 autoresizing 跟着动画走）
}
@interface WCGTabCTap : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@end
@implementation WCGTabCTap
+ (instancetype)shared { static WCGTabCTap *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [WCGTabCTap new]; }); return t; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (void)tap:(UITapGestureRecognizer *)g {
    __weak UIView *cont = g.view.superview;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ UIView *c = cont; if (c && objc_getAssociatedObject(c, &kWCGTabCSavedKey)) { @try { WCGTabCPillMove(c, YES); } @catch (__unused NSException *e) {} } });
}
@end
// ================= 0.1-2e 第 3 项：iOS 26 式拖动选择 =================
// 在胶囊上长按（0.25 秒）或横向拖：选中胶囊放大到 1.15 跟着手指走（夹在胶囊里），手指下面的 tab 项按距离放大（≤ 1.12，图层 sublayerTransform，
// 不动 frame / transform，钉住的 frame 不受影响），松手 → 胶囊弹簧缩回并吸到最近的一项，走微信选 tab 的路选中它。点按照旧（我们的手势不吞单击）。
// 选中路径（按顺序，核对存在）：项是 UIControl → sendActions(TouchUpInside)；项上微信自己的点按手势 → 直接调它的 target/action；
// 容器的 selectItemAtIndex: / setSelectedIndex:（v@:q）；tab 控制器 setSelectedIndex: + delegate didSelect。诊断 `tab drag select idx= via=`（前 6 次），
// 第一次另记 `tab drag paths item=<类> grs=… cont sel=…`。
@interface WCGTabCDrag : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@end
static NSString *WCGTabCSelect(UIView *cont, NSArray<UIView *> *items, NSInteger idx) {
    if (idx < 0 || idx >= (NSInteger)items.count) return @"none";
    UIView *it = items[idx];
    static BOOL dumped = NO;
    if (!dumped) {
        dumped = YES;
        NSMutableArray *gs = [NSMutableArray array];
        for (UIGestureRecognizer *g in it.gestureRecognizers) [gs addObject:NSStringFromClass([g class])];
        NSMutableArray *ms = [NSMutableArray array];
        for (Class c = [cont class]; c && c != [UIView class]; c = class_getSuperclass(c)) {
            unsigned n = 0; Method *ml = class_copyMethodList(c, &n);
            for (unsigned i = 0; i < n && ms.count < 40; i++) { NSString *nm = NSStringFromSelector(method_getName(ml[i])); if ([nm rangeOfString:@"select" options:NSCaseInsensitiveSearch].location != NSNotFound || [nm rangeOfString:@"click" options:NSCaseInsensitiveSearch].location != NSNotFound || [nm rangeOfString:@"tap" options:NSCaseInsensitiveSearch].location != NSNotFound) [ms addObject:[NSString stringWithFormat:@"%@(%s)", nm, method_getTypeEncoding(ml[i])]]; }
            free(ml);
        }
        WCGDiagLog([NSString stringWithFormat:@"tab drag paths item=%@ control=%d grs=%@ cont sel=%@", NSStringFromClass([it class]), [it isKindOfClass:[UIControl class]], [gs componentsJoinedByString:@","], [ms componentsJoinedByString:@" "]]);
    }
    if ([it isKindOfClass:[UIControl class]]) { [(UIControl *)it sendActionsForControlEvents:UIControlEventTouchUpInside]; return @"control"; }
    for (UIGestureRecognizer *g in it.gestureRecognizers) {
        if (![g isKindOfClass:[UITapGestureRecognizer class]] || g.delegate == (id)[WCGTabCTap shared] || !g.enabled) continue;
        NSArray *ts = nil;
        @try { ts = [g valueForKey:@"_targets"]; } @catch (__unused NSException *e) { ts = nil; }
        BOOL fired = NO;
        for (id t in ts) {
            Ivar ti = class_getInstanceVariable([t class], "_target"), ai = class_getInstanceVariable([t class], "_action");
            if (!ti || !ai) continue;
            id tg = object_getIvar(t, ti);
            SEL act = *(SEL *)((uint8_t *)(__bridge void *)t + ivar_getOffset(ai));
            if (!tg || !act || ![tg respondsToSelector:act]) continue;
            NSMethodSignature *sig = [tg methodSignatureForSelector:act];
            @try {
                if (sig.numberOfArguments == 2) ((void (*)(id, SEL))objc_msgSend)(tg, act);
                else if (sig.numberOfArguments == 3 && strcmp([sig getArgumentTypeAtIndex:2], "@") == 0) ((void (*)(id, SEL, id))objc_msgSend)(tg, act, g);
                else continue;
                fired = YES;
            } @catch (__unused NSException *e) {}
        }
        if (fired) return [NSString stringWithFormat:@"gesture:%@", NSStringFromClass([g class])];
    }
    for (NSString *sn in @[@"selectItemAtIndex:", @"setSelectedIndex:", @"selectIndex:"]) {
        SEL sel = NSSelectorFromString(sn);
        Method m = class_getInstanceMethod([cont class], sel);
        if (!m) continue;
        char at[8] = {0};
        method_getArgumentType(m, 2, at, sizeof(at));
        if (at[0] != 'q' && at[0] != 'Q' && at[0] != 'i' && at[0] != 'l') continue;
        @try { ((void (*)(id, SEL, NSInteger))objc_msgSend)(cont, sel, idx); return [@"cont:" stringByAppendingString:sn]; } @catch (__unused NSException *e) {}
    }
    UITabBarController *tbc = WCGTabCController(cont);
    if (tbc && (NSInteger)tbc.viewControllers.count == (NSInteger)items.count) {
        UIViewController *vc = tbc.viewControllers[idx];
        id<UITabBarControllerDelegate> dg = tbc.delegate;
        if ([dg respondsToSelector:@selector(tabBarController:shouldSelectViewController:)] && ![dg tabBarController:tbc shouldSelectViewController:vc]) return @"tbc(refused)";
        tbc.selectedIndex = (NSUInteger)idx;
        if ([dg respondsToSelector:@selector(tabBarController:didSelectViewController:)]) [dg tabBarController:tbc didSelectViewController:vc];
        return @"tbc";
    }
    return @"none";
}
static void WCGTabCLens(UIView *cont, NSArray<UIView *> *items, CGFloat x, CGFloat slot, BOOL reset) {
    for (UIView *it in items) {
        CGFloat k = 1;
        if (!reset && slot > 1) { CGFloat d = fabs(CGRectGetMidX(it.frame) - x); k = 1 + 0.12 * MAX(0, 1 - d / slot); }
        CATransform3D t = CATransform3DMakeScale(k, k, 1);
        if (reset) {
            CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"sublayerTransform"];
            a.fromValue = [NSValue valueWithCATransform3D:it.layer.presentationLayer ? it.layer.presentationLayer.sublayerTransform : it.layer.sublayerTransform];
            a.toValue = [NSValue valueWithCATransform3D:t]; a.duration = 0.25;
            [it.layer addAnimation:a forKey:@"wcgLens"];
        }
        [CATransaction begin]; [CATransaction setDisableActions:YES];
        it.layer.sublayerTransform = t;
        [CATransaction commit];
    }
}
@implementation WCGTabCDrag
+ (instancetype)shared { static WCGTabCDrag *d; static dispatch_once_t o; dispatch_once(&o, ^{ d = [WCGTabCDrag new]; }); return d; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    UIView *cont = g.view;
    if (!objc_getAssociatedObject(cont, &kWCGTabCSavedKey)) return NO;
    CGPoint p = [g locationInView:cont];
    if (!CGRectContainsPoint(CGRectInset(WCGTabCCapsule(cont), -4, -8), p)) return NO;
    if ([objc_getAssociatedObject(cont, &kWCGTabCDragKey) boolValue]) return NO;   // 另一个已经在拖
    if ([g isKindOfClass:[UIPanGestureRecognizer class]]) { CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:cont]; return fabs(v.x) > fabs(v.y) * 1.2; }
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return o.delegate != (id)self; }
- (void)drag:(UIGestureRecognizer *)g {
    UIView *cont = g.view;
    UIView *pill = WCGTabSub(cont, kWCGTagTabPill);
    NSArray<UIView *> *items = WCGTabCItems(cont);
    if (!pill || items.count < 2) return;
    CGRect cap = WCGTabCCapsule(cont);
    CGFloat slot = (cap.size.width - 12) / items.count;
    CGFloat x = [g locationInView:cont].x;
    CGFloat half = (slot - 4) / 2.0;
    CGFloat cx = MIN(MAX(x, cap.origin.x + 6 + 2 + half), CGRectGetMaxX(cap) - 6 - 2 - half);
    UIGestureRecognizerState st = g.state;
    if (st == UIGestureRecognizerStateBegan) {
        objc_setAssociatedObject(cont, &kWCGTabCDragKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        pill.hidden = NO;
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            pill.transform = CGAffineTransformMakeScale(1.15, 1.15);
            pill.center = CGPointMake(cx, pill.center.y);
        } completion:nil];
        [CATransaction begin]; [CATransaction setAnimationDuration:0.2];
        WCGTabPillStyle(pill, 1);   // 0.1-2f：拖动中边框变亮、阴影加深
        [CATransaction commit];
        WCGTabCLens(cont, items, cx, slot, NO);
    } else if (st == UIGestureRecognizerStateChanged) {
        pill.center = CGPointMake(cx, pill.center.y);
        WCGTabCLens(cont, items, cx, slot, NO);
    } else if (st == UIGestureRecognizerStateEnded || st == UIGestureRecognizerStateCancelled || st == UIGestureRecognizerStateFailed) {
        if (![objc_getAssociatedObject(cont, &kWCGTabCDragKey) boolValue]) return;
        NSInteger idx = (NSInteger)floor((cx - cap.origin.x - 6) / slot);
        idx = MIN(MAX(idx, 0), (NSInteger)items.count - 1);
        WCGTabCLens(cont, items, cx, slot, YES);
        objc_setAssociatedObject(cont, &kWCGTabCDragKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSString *via = @"cancel";
        if (st == UIGestureRecognizerStateEnded) { @try { via = WCGTabCSelect(cont, items, idx); } @catch (NSException *e) { via = [@"EXC " stringByAppendingString:e.reason ?: @"?"]; } }
        CGRect f = CGRectMake(cap.origin.x + 6 + slot * idx + 2, cap.origin.y + 5, slot - 4, cap.size.height - 10);
        NSString *sv0 = nil;
        NSInteger si = WCGTabCSelIndex(cont, items, &sv0);
        if (si >= 0 && si != idx) f = CGRectMake(cap.origin.x + 6 + slot * si + 2, cap.origin.y + 5, slot - 4, cap.size.height - 10);   // 没选上：回到真正选中的那项
        NSMutableDictionary *svd = objc_getAssociatedObject(cont, &kWCGTabCSavedKey);
        if (svd) svd[@"si"] = @(si);
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            pill.transform = CGAffineTransformIdentity;
            pill.frame = f;
        } completion:^(__unused BOOL fin) { WCGTabPillStyle(pill, -1); }];
        [CATransaction begin]; [CATransaction setAnimationDuration:0.3];
        WCGTabPillStyle(pill, 0);   // 0.1-2f：边框 / 阴影换回
        [CATransaction commit];
        static int ln = 0;
        if (ln < 6) { ln++; WCGDiagLog([NSString stringWithFormat:@"tab drag select idx=%ld via=%@ sel=%ld(%@) st=%ld", (long)idx, via, (long)si, sv0, (long)st]); }
    }
}
@end
static void WCGTabCDragInstall(UIView *cont) {
    for (UIGestureRecognizer *g in cont.gestureRecognizers) if (g.delegate == (id)[WCGTabCDrag shared]) return;
    WCGTabCDrag *d = [WCGTabCDrag shared];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:d action:@selector(drag:)];
    lp.minimumPressDuration = 0.25; lp.allowableMovement = 10000; lp.delegate = d;
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:d action:@selector(drag:)];
    pan.maximumNumberOfTouches = 1; pan.delegate = d;
    [cont addGestureRecognizer:lp];
    [cont addGestureRecognizer:pan];
}
static void WCGTabCTreeDump(UIView *cont) {
    static BOOL logged = NO;
    if (logged) return;
    logged = YES;
    NSMutableArray *sup = [NSMutableArray array];
    for (Class c = [cont class]; c && sup.count < 5; c = class_getSuperclass(c)) [sup addObject:NSStringFromClass(c)];
    NSMutableArray *chain = [NSMutableArray array];
    int d = 0;
    for (UIView *v = cont.superview; v && d < 5; v = v.superview, d++) [chain addObject:NSStringFromClass([v class])];
    NSMutableString *ms = [NSMutableString stringWithFormat:@"tab glass custom tree cls=%@ frame=%@ win=%@ up=%@ bg=%d:", [sup componentsJoinedByString:@"<"], NSStringFromCGRect(cont.frame),
        NSStringFromCGRect([cont convertRect:cont.bounds toView:nil]), [chain componentsJoinedByString:@"<"], WCGColorVisible(cont.backgroundColor)];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[cont, @0]];
    int n = 0;
    while (st.count && n < 50 && ms.length < 4000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int dd = [e[1] intValue];
        if (x != cont) { n++; [ms appendFormat:@"\n  %*s%@%@%@%@", dd * 2, "", NSStringFromClass([x class]), NSStringFromCGRect(x.frame), x.hidden ? @" H" : @"", WCGColorVisible(x.backgroundColor) ? @" bg" : @""]; }
        if (dd < 2) for (UIView *c in [x.subviews reverseObjectEnumerator]) [st addObject:@[c, @(dd + 1)]];
    }
    WCGDiagLog(ms);
}
// 0.1-2d：排完后的树（hidden / alpha / frame / 钉住）记一次
static void WCGTabCPostDump(UIView *cont) {
    static BOOL logged = NO;
    if (logged) return;
    logged = YES;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"tab glass custom post tree cls=%@ frame=%@ clip=%d sb=%.0f:", NSStringFromClass([cont class]), NSStringFromCGRect(cont.frame), cont.clipsToBounds, cont.window.safeAreaInsets.bottom];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[cont, @0]];
    int n = 0;
    while (st.count && n < 40 && ms.length < 4000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int dd = [e[1] intValue];
        if (x != cont) {
            n++;
            [ms appendFormat:@"\n  %*s%@%@ tag=%ld%@ a=%.2f%@%@", dd * 2, "", NSStringFromClass([x class]), NSStringFromCGRect(x.frame), (long)x.tag, x.hidden ? @" H" : @"", x.alpha,
                WCGColorVisible(x.backgroundColor) ? @" bg" : @"", strncmp(class_getName(object_getClass(x)), "WCGPin_", 7) == 0 ? @" pin" : @""];
        }
        if (dd < 2) for (UIView *c in [x.subviews reverseObjectEnumerator]) [st addObject:@[c, @(dd + 1)]];
    }
    WCGDiagLog(ms);
}
static void WCGTabCRestore(UIView *cont) {
    NSMutableDictionary *sv = objc_getAssociatedObject(cont, &kWCGTabCSavedKey);
    if (!sv) return;
    [WCGTabSub(cont, kWCGTagTabGlass) removeFromSuperview];
    [WCGTabSub(cont, kWCGTagTabPill) removeFromSuperview];
    NSMapTable *hid = sv[@"hid"], *bg = sv[@"bg"], *bf = sv[@"bf"];
    for (UIView *x in [(NSHashTable *)sv[@"pinItems"] allObjects]) WCGPinFrame(x, 0, CGRectZero);   // 0.1-2d：tab 项解钉
    for (UIView *x in [(NSHashTable *)sv[@"pinBg"] allObjects]) WCGPinInvisible(x, NO);   // 0.1-2d：底解钉（换回微信最后想要的）
    for (UIView *x in [[hid keyEnumerator] allObjects]) if (![(NSHashTable *)sv[@"pinBg"] containsObject:x]) x.hidden = [[hid objectForKey:x] boolValue];
    if (sv[@"clip"]) cont.clipsToBounds = [sv[@"clip"] boolValue];
    for (UIView *x in [[bg keyEnumerator] allObjects]) { id c = [bg objectForKey:x]; x.backgroundColor = [c isKindOfClass:[UIColor class]] ? c : nil; }
    for (UIView *b in [[bf keyEnumerator] allObjects]) b.frame = [[bf objectForKey:b] CGRectValue];
    UITabBar *bar = WCGTabCBarOf(cont);
    if (bar && sv[@"tr"] && bar.translucent != [sv[@"tr"] boolValue]) bar.translucent = [sv[@"tr"] boolValue];
    for (UIView *it in cont.subviews) for (UIGestureRecognizer *g in [it.gestureRecognizers copy]) if (g.delegate == (id)[WCGTabCTap shared]) [it removeGestureRecognizer:g];
    for (UIGestureRecognizer *g in [cont.gestureRecognizers copy]) if (g.delegate == (id)[WCGTabCDrag shared]) [cont removeGestureRecognizer:g];   // 0.1-2e
    [WCGTabSub(cont.superview ?: cont, 9491) removeFromSuperview];   // 0.1-2n
    for (UIView *it in WCGTabCItems(cont)) { it.layer.sublayerTransform = CATransform3DIdentity; WCGPinInvisible(it, NO); it.alpha = 1; it.hidden = NO; }
    objc_setAssociatedObject(cont, &kWCGTabCDragKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIView *it in WCGTabCItems(cont)) WCGPressAnimAttach(it, @[]);   // 0.1-2c：关掉后按下不再动画（手势留着，没有目标就什么都不做）
    objc_setAssociatedObject(cont, &kWCGTabCSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gWCGTabGlassTouchedN) gWCGTabGlassTouchedN--;
    [cont setNeedsLayout];
    WCGDiagLog([NSString stringWithFormat:@"tab glass custom restored cls=%@", NSStringFromClass([cont class])]);
}

// ================= 0.1-2n：真的系统 UITabBar 盖上去 =================
// 微信 tab 是自绘 WCTabBarView，系统液态玻璃样式只给真的 UITabBar。做法：盖一个真 UITabBar（图标/角标从微信项里抄，
// 标题固定四项），微信的项和我们自绘胶囊藏起来；点/拖系统栏 → delegate 里走 WCGTabCSelect 选微信的 tab；
// 选中同步在每次布局时对齐。关开关时 restore 摘掉系统栏、恢复微信项。
static char kWCGTabNativeContKey;
@interface WCGTabNativeDelegate : NSObject <UITabBarDelegate>
+ (instancetype)shared;
@end
@implementation WCGTabNativeDelegate
+ (instancetype)shared { static WCGTabNativeDelegate *d; static dispatch_once_t o; dispatch_once(&o, ^{ d = [WCGTabNativeDelegate new]; }); return d; }
- (void)tabBar:(UITabBar *)bar didSelectItem:(UITabBarItem *)item {
    UIView *cont = objc_getAssociatedObject(bar, &kWCGTabNativeContKey);
    if (!cont) return;
    NSInteger idx = [bar.items indexOfObject:item];
    NSString *via = nil;
    @try { via = WCGTabCSelect(cont, WCGTabCItems(cont), idx); } @catch (NSException *e) { via = e.reason; }
    static int ln = 0;
    if (ln < 6) { ln++; WCGDiagLog([NSString stringWithFormat:@"tab native select idx=%ld via=%@", (long)idx, via]); }
}
@end
static UIImage *WCGTabIconOf(UIView *v, int depth) {
    if (depth > 4) return nil;
    if ([v isKindOfClass:[UIImageView class]] && ((UIImageView *)v).image && v.bounds.size.width >= 18 && !v.hidden)
        return [((UIImageView *)v).image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    for (UIView *x in v.subviews) { UIImage *im = WCGTabIconOf(x, depth + 1); if (im) return im; }
    return nil;
}
static NSString *WCGTabBadgeOf(UIView *v, int depth) {
    if (depth > 4) return nil;
    if ([v isKindOfClass:[UILabel class]] && !v.hidden && v.alpha > 0.1) {
        NSString *t = ((UILabel *)v).text;
        if (t.length && t.length <= 4 && [t rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location == NSNotFound) return t;
    }
    for (UIView *x in v.subviews) { NSString *b = WCGTabBadgeOf(x, depth + 1); if (b) return b; }
    return nil;
}
static IMP gWCGContHitOrig = NULL;
static UIView *WCGContHit(id self, SEL _cmd, CGPoint pt, UIEvent *ev) {
    UIView *bar = WCGTabSub((UIView *)self, 9491);
    if (bar && !bar.hidden && CGRectContainsPoint(bar.frame, pt)) {
        UIView *hit = [bar hitTest:[bar convertPoint:pt fromView:(UIView *)self] withEvent:ev];
        if (hit) return hit;
    }
    return ((UIView *(*)(id, SEL, CGPoint, UIEvent *))gWCGContHitOrig)(self, _cmd, pt, ev);
}
static void WCGTabHookHitTest(UIView *cont) {
    static BOOL done = NO; if (done) return; done = YES;
    Method m = class_getInstanceMethod([cont class], @selector(hitTest:withEvent:));
    if (m) { gWCGContHitOrig = method_getImplementation(m); method_setImplementation(m, (IMP)WCGContHit); }
}
static void WCGTabNativeSync(UIView *cont, NSArray<UIView *> *items, CGRect cap) {
    if (cont.window) { CGRect cw = [cont convertRect:cont.bounds toView:nil];
        if (CGRectGetMaxY(cw) < cont.window.bounds.size.height - 200) return; }   // 不是贴底的那个容器（过渡/截图窗口里的），别把栏搬过去
    UIView *parent = cont;
    CGRect capP = cap;
    UITabBar *bar = (UITabBar *)WCGTabSub(parent, 9491);
    static UITabBar *gWCGNativeBar = nil;   // 复用同一根栏：容器重建时搬过去，不新建（新建=闪）
    if (!bar && gWCGNativeBar) bar = gWCGNativeBar;
    if (!bar) {
        bar = [UITabBar new];
        gWCGNativeBar = bar;
        bar.tag = 9491;
        bar.delegate = [WCGTabNativeDelegate shared];
        bar.tintColor = [UIColor labelColor];
        bar.unselectedItemTintColor = [UIColor secondaryLabelColor];
        WCGDiagLog(@"tab native bar created");
    }
    WCGTabHookHitTest(cont);   // 栏伸出容器上方也能点
    objc_setAssociatedObject(bar, &kWCGTabNativeContKey, cont, OBJC_ASSOCIATION_ASSIGN);
    if (bar.superview != parent) [parent addSubview:bar];
    { static NSString *last = nil; NSString *cur = [NSString stringWithFormat:@"tab native parent=%@ capP=%@ contWin=%@", NSStringFromClass([parent class]), NSStringFromCGRect(capP), NSStringFromCGRect([cont convertRect:cont.bounds toView:nil])];
      if (![cur isEqualToString:last]) { last = cur; WCGDiagLog(cur); } }
    static NSArray<NSString *> *titles = nil;
    if (!titles) titles = @[@"微信", @"通讯录", @"发现", @"我"];
    if (bar.items.count != items.count) {
        NSMutableArray *its = [NSMutableArray array];
        for (NSUInteger i = 0; i < items.count; i++) {
            UITabBarItem *it = [[UITabBarItem alloc] initWithTitle:(i < titles.count ? titles[i] : @"") image:WCGTabIconOf(items[i], 0) selectedImage:nil];
            [its addObject:it];
        }
        bar.items = its;
    }
    for (NSUInteger i = 0; i < items.count && i < bar.items.count; i++) {
        NSString *bd = WCGTabBadgeOf(items[i], 0);
        if (![bd isEqualToString:bar.items[i].badgeValue] && (bd || bar.items[i].badgeValue)) bar.items[i].badgeValue = bd;
        if (!bar.items[i].image) bar.items[i].image = WCGTabIconOf(items[i], 0);
    }
    WCGPinFrame(bar, kWCGPinX | kWCGPinY | kWCGPinW | kWCGPinH, capP);
    WCGSetFrameIfNeeded(bar, capP);
    if (bar.hidden) bar.hidden = NO;
    if (bar.alpha < 1) bar.alpha = 1;
    [parent bringSubviewToFront:bar];
    // 系统栏返回时先缩一圈再展开：关掉 iOS 26 tab bar minimize 行为
    { UITabBarController *tbc = WCGTabCController(cont);
      SEL ms = NSSelectorFromString(@"setTabBarMinimizeBehavior:");
      if (tbc && [tbc respondsToSelector:ms]) ((void (*)(id, SEL, NSInteger))objc_msgSend)(tbc, ms, 1); }
    NSString *via = nil;
    NSInteger si = WCGTabCSelIndex(cont, items, &via);
    if (si >= 0 && si < (NSInteger)bar.items.count && bar.selectedItem != bar.items[si]) bar.selectedItem = bar.items[si];
    for (UIView *it in items) { if (it.alpha != 0) it.alpha = 0; WCGPinInvisible(it, YES); }   // 0.1-2p：钉住隐身，左滑返回过渡时微信把 alpha 设回来会闪出双份
    UIView *g = WCGTabSub(cont, kWCGTagTabGlass); if (g && !g.hidden) g.hidden = YES;
    UIView *pill = WCGTabSub(cont, kWCGTagTabPill); if (pill && !pill.hidden) pill.hidden = YES;
}
static void WCGTabCApply(UIView *cont) {
    NSArray<UIView *> *items = WCGTabCItems(cont);
    if (items.count < 2 || cont.bounds.size.height < 30) return;   // 0.1-2o：不等进窗口，提前装好   // 藏着 / 收起时（高 0）不动
    WCGTabCTreeDump(cont);
    NSMutableDictionary *sv = objc_getAssociatedObject(cont, &kWCGTabCSavedKey);
    if (!sv) {
        sv = [@{@"hid": [NSMapTable weakToStrongObjectsMapTable], @"bg": [NSMapTable weakToStrongObjectsMapTable], @"bf": [NSMapTable weakToStrongObjectsMapTable],
                @"pinItems": [NSHashTable weakObjectsHashTable], @"pinBg": [NSHashTable weakObjectsHashTable], @"clip": @(cont.clipsToBounds)} mutableCopy];   // 0.1-2d：钉住的 tab 项 / 底、原 clipsToBounds
        UITabBar *b0 = WCGTabCBarOf(cont);
        if (b0) sv[@"tr"] = @(b0.translucent);
        objc_setAssociatedObject(cont, &kWCGTabCSavedKey, sv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        gWCGTabGlassTouchedN++;
    }
    NSMapTable *hid = sv[@"hid"], *bg = sv[@"bg"], *bf = sv[@"bf"];
    // 1) 底
    int hidN = 0, d = 0;
    UIView *child = nil;
    for (UIView *v = cont; v && d < 4; child = v, v = v.superview, d++) {
        CGFloat W = v.bounds.size.width;
        if (WCGColorVisible(v.backgroundColor)) { if (![bg objectForKey:v]) [bg setObject:v.backgroundColor forKey:v]; v.backgroundColor = [UIColor clearColor]; }
        for (UIView *x in v.subviews) {
            if (x == child || x == cont || x.tag == kWCGTagTabGlass || x.tag == kWCGTagTabPill || x.tag == 9491 || WCGTabIsItemView(x)) continue;
            BOOL bgLike = [NSStringFromClass([x class]) containsString:@"Background"] || (x.bounds.size.width >= W * 0.9 && !x.subviews.count) || (x.bounds.size.height <= 1.5 && x.bounds.size.width >= W * 0.5);
            // 0.1-2d：容器自己里面：整宽、高 ≥ 60% 的底（设备树：UIView{0,0,440,90} > UIVisualEffectView，0.1-2c 因为它有子视图没认，玻璃垫在它下面看不见）、模糊视图
            if (d == 0 && !bgLike) bgLike = (x.bounds.size.width >= W * 0.9 && x.bounds.size.height >= v.bounds.size.height * 0.6) || [x isKindOfClass:[UIVisualEffectView class]];
            if (!bgLike) continue;
            if (![hid objectForKey:x]) { if (x.hidden) continue; [hid setObject:@(x.hidden) forKey:x]; }
            if (d == 0 && ![(NSHashTable *)sv[@"pinBg"] containsObject:x] && WCGPinInvisible(x, YES)) [(NSHashTable *)sv[@"pinBg"] addObject:x];   // 钉成隐身：微信切 tab 时设回去也没用
            if (!x.hidden) x.hidden = YES;
            hidN++;
        }
        if ([v isKindOfClass:[UITabBar class]]) { if (!((UITabBar *)v).translucent) ((UITabBar *)v).translucent = YES; break; }
    }
    // 2) 玻璃 + 选中胶囊
    CGRect cap = WCGTabCCapsule(cont);
    UIVisualEffectView *g = (UIVisualEffectView *)WCGTabSub(cont, kWCGTagTabGlass);
    if (!g) {
        g = WCGMakeGlassView(UIBlurEffectStyleSystemChromeMaterial);
        g.tag = kWCGTagTabGlass; g.userInteractionEnabled = NO; g.clipsToBounds = YES;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        g.layer.borderWidth = 0.5;
        g.layer.borderColor = WCGSearchTileBorder().CGColor;
        [cont insertSubview:g atIndex:0];
    }
    UIView *pill = WCGTabSub(cont, kWCGTagTabPill);
    if (pill && !objc_getAssociatedObject(pill, &kWCGTabPillGlassKey)) { [pill removeFromSuperview]; pill = nil; }   // 0.1-2f：旧的平灰胶囊换掉
    if (!pill) {
        pill = WCGTabPillMake();   // 0.1-2f 第 6 项：液态玻璃小胶囊
        [cont insertSubview:pill aboveSubview:g];
    }
    // 0.1-2d：玻璃在（藏掉的）底上面、tab 项下面；选中胶囊在玻璃上面；玻璃一定看得见
    UIView *fi = nil;
    for (UIView *it in items) if (!fi || [cont.subviews indexOfObject:it] < [cont.subviews indexOfObject:fi]) fi = it;
    if (fi) {
        NSUInteger fk = [cont.subviews indexOfObject:fi], pk = [cont.subviews indexOfObject:pill], gk = [cont.subviews indexOfObject:g];
        if (!(pk + 1 == fk && gk + 1 == pk)) { [cont insertSubview:g belowSubview:fi]; [cont insertSubview:pill belowSubview:fi]; }   // 顺序：…底（藏着）, 玻璃, 选中胶囊, tab 项…
    }
    if (g.hidden) g.hidden = NO;
    if (g.alpha < 1) g.alpha = 1;
    if (cont.clipsToBounds) cont.clipsToBounds = NO;
    WCGSetFrameIfNeeded(g, cap);
    if (fabs(g.layer.cornerRadius - cap.size.height / 2.0) > 0.1) g.layer.cornerRadius = cap.size.height / 2.0;
    // 3) tab 项等分挪进胶囊
    CGFloat slot = (cap.size.width - 12) / items.count;
    for (NSUInteger i = 0; i < items.count; i++) {
        UIView *b = items[i];
        CGFloat bh = cap.size.height;   // 0.1-2d：固定高（不跟微信的 90 / 83 跳）
        CGRect f = CGRectMake(round(cap.origin.x + 6 + slot * i), round(cap.origin.y + (cap.size.height - bh) / 2.0), floor(slot), bh);
        if (!CGRectEqualToRect(b.frame, f) && ![bf objectForKey:b]) [bf setObject:[NSValue valueWithCGRect:b.frame] forKey:b];
        // 0.1-2d：钉住（微信在 layoutSubviews 之外 setFrame 也挪不走）；钉不了就每次布局设
        if (WCGPinFrame(b, kWCGPinX | kWCGPinY | kWCGPinW | kWCGPinH, f)) [(NSHashTable *)sv[@"pinItems"] addObject:b];
        WCGSetFrameIfNeeded(b, f);
        WCGPressAnimAttach(b, @[b]);   // 0.1-2c 第 6 项
        BOOL has = NO;
        for (UIGestureRecognizer *gr in b.gestureRecognizers) if (gr.delegate == (id)[WCGTabCTap shared]) has = YES;
        if (!has) {
            UITapGestureRecognizer *t = [[UITapGestureRecognizer alloc] initWithTarget:[WCGTabCTap shared] action:@selector(tap:)];
            t.cancelsTouchesInView = NO; t.delaysTouchesBegan = NO; t.delaysTouchesEnded = NO;
            t.delegate = [WCGTabCTap shared];
            [b addGestureRecognizer:t];
        }
    }
    // 0.1-2e 第 3 项：选中变了（点 tab / 微信自己切）→ 动画滑过去；没变 → 直接放（布局 / 尺寸变了）
    {
        NSString *v0 = nil;
        NSInteger si0 = WCGTabCSelIndex(cont, items, &v0);
        BOOL changed = sv[@"si"] && [sv[@"si"] integerValue] != si0;
        sv[@"si"] = @(si0);
        WCGTabCPillMove(cont, changed);
    }
    WCGTabCDragInstall(cont);   // 0.1-2e 第 3 项
    WCGTabNativeSync(cont, items, cap);   // 0.1-2n：系统 UITabBar 盖上去
    WCGTabCPostDump(cont);   // 0.1-2d
    if (!sv[@"logged"]) {
        sv[@"logged"] = @YES;
        NSString *via = nil;
        NSInteger si = WCGTabCSelIndex(cont, items, &via);
        WCGDiagLog([NSString stringWithFormat:@"tab glass custom on cont=%@ items=%lu itemCls=%@ hid=%d cap=%@ sel=%ld via=%@ inBar=%d", NSStringFromClass([cont class]), (unsigned long)items.count,
            NSStringFromClass([items.firstObject class]), hidN, NSStringFromCGRect(cap), (long)si, via, WCGTabCBarOf(cont) != nil]);
    }
}
static void WCGTabCLayout(UIView *cont) {
    if (WCGTabGlassEnabled()) { @try { WCGTabCApply(cont); } @catch (NSException *e) { static int ne = 0; if (ne++ < 3) WCGDiagLog([NSString stringWithFormat:@"tab glass custom EXC %@", e.reason]); } }
    else if (objc_getAssociatedObject(cont, &kWCGTabCSavedKey)) WCGTabCRestore(cont);
}
// 容器类的 layoutSubviews 运行时钩子（不在 UITabBar 里时）
static NSMutableDictionary<NSString *, NSValue *> *gWCGTabCOrig = nil;
static void WCGTabCHookLayout(UIView *self, SEL _cmd) {
    IMP o = NULL;
    for (Class c = object_getClass(self); c && !o; c = class_getSuperclass(c)) o = (IMP)[gWCGTabCOrig[NSStringFromClass(c)] pointerValue];
    if (o) ((void (*)(id, SEL))o)(self, _cmd);
    if (WCGTabCItems(self).count >= 2 && (WCGTabGlassEnabled() || objc_getAssociatedObject(self, &kWCGTabCSavedKey))) WCGTabCLayout(self);
}
static void WCGTabCHookClass(UIView *cont) {
    Class c = [cont class];
    NSString *cn = NSStringFromClass(c);
    if (!gWCGTabCOrig) gWCGTabCOrig = [NSMutableDictionary dictionary];
    if (gWCGTabCOrig[cn] || [cn hasPrefix:@"UI"] || [cn hasPrefix:@"_UI"]) return;
    IMP orig = NULL;
    @try { MSHookMessageEx(c, @selector(layoutSubviews), (IMP)WCGTabCHookLayout, &orig); } @catch (__unused NSException *e) { orig = NULL; }
    if (orig) gWCGTabCOrig[cn] = [NSValue valueWithPointer:(const void *)orig];
    WCGDiagLog([NSString stringWithFormat:@"tab glass custom hook cls=%@ layoutSubviews=%d", cn, orig != NULL]);
}
// 找容器并处理（开关切了 / 装钩子 3 秒后）；找到返回 YES
static BOOL WCGTabCScan(void) {
    BOOL any = NO;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        UIView *cont = WCGTabCFindIn(w, 12);
        if (!cont) continue;
        any = YES;
        if (WCGTabGlassEnabled()) WCGTabCHookClass(cont);
        WCGTabCLayout(cont);
        [cont setNeedsLayout];
    }
    return any;
}
