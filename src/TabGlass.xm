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
static CGRect WCGTabCCapsule(UIView *cont) {
    CGFloat W = cont.bounds.size.width, H = cont.bounds.size.height;
    CGFloat sb = cont.window ? cont.window.safeAreaInsets.bottom : cont.safeAreaInsets.bottom;
    CGFloat capH = sb > 0 ? 62 : 56;
    CGFloat bm = sb > 0 ? MAX(8, sb - 13) : 8;
    CGFloat y = MAX(0, H - bm - capH);
    return CGRectMake(16, y, W - 32, MIN(capH, H));
}
static void WCGTabCPillMove(UIView *cont, BOOL animated) {
    UIView *pill = WCGTabSub(cont, kWCGTagTabPill);
    if (!pill) return;
    NSArray *items = WCGTabCItems(cont);
    NSString *via = nil;
    NSInteger si = WCGTabCSelIndex(cont, items, &via);
    pill.hidden = si < 0;
    if (si < 0 || !items.count) return;
    CGRect cap = WCGTabCCapsule(cont);
    CGFloat slot = (cap.size.width - 12) / items.count;
    CGRect f = CGRectMake(cap.origin.x + 6 + slot * si + 2, cap.origin.y + 5, slot - 4, cap.size.height - 10);
    if (CGRectEqualToRect(pill.frame, f)) return;
    pill.layer.cornerRadius = f.size.height / 2.0;
    if (animated && !CGRectIsEmpty(pill.frame)) [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ pill.frame = f; } completion:nil];
    else pill.frame = f;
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
    for (UIView *it in WCGTabCItems(cont)) WCGPressAnimAttach(it, @[]);   // 0.1-2c：关掉后按下不再动画（手势留着，没有目标就什么都不做）
    objc_setAssociatedObject(cont, &kWCGTabCSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gWCGTabGlassTouchedN) gWCGTabGlassTouchedN--;
    [cont setNeedsLayout];
    WCGDiagLog([NSString stringWithFormat:@"tab glass custom restored cls=%@", NSStringFromClass([cont class])]);
}
static void WCGTabCApply(UIView *cont) {
    NSArray<UIView *> *items = WCGTabCItems(cont);
    if (items.count < 2 || cont.bounds.size.height < 30 || !cont.window) return;   // 藏着 / 收起时（高 0）不动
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
            if (x == child || x == cont || x.tag == kWCGTagTabGlass || x.tag == kWCGTagTabPill || WCGTabIsItemView(x)) continue;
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
    if (!pill) {
        pill = [UIView new];
        pill.tag = kWCGTagTabPill; pill.userInteractionEnabled = NO;
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        pill.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
            return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.16] : [UIColor colorWithWhite:0 alpha:0.07];
        }];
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
    WCGTabCPillMove(cont, NO);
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
