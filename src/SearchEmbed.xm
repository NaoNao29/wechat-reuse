// WCGlow · SearchEmbed
// 0.1-4l 第 1 项（方案 A）：右上 🔍 → 搜索就在聊天页里开，聊天页一直活着（不截图、不推「聊天信息」页）。
//   拿 WCSearchController 的路不变（0.0-6 起证实的：群详情页 ChatRoomInfoViewController + 点「查找聊天内容」那行 s=2 r=0），只是群详情页不再推进导航栈：
//   [chat addChildViewController:info]，info.view 放进聊天页最上面一个 hidden 的包装视图（不画、不接触摸；在窗口里，微信从它 present 才不被 UIKit 拒）。
//   搜索页照微信自己的自定义弹出（style 不改：r7 改 style 闪退、r8 换地方弹是空面板）不带动画弹出；弹出容器里微信自己的兄弟视图藏掉，
//   我们的面板（0.1-4i 那套：圆角 40、自己的搜索框、玻璃 ✕）从整块右胶囊长出来（胶囊玻璃同一帧藏），关的时候缩回胶囊形状、胶囊同一帧显回。
//   弹出后聊天页的视图不在窗口了（微信的弹出把下面的页拿掉）→ 用点 🔍 时画的静态图垫在面板下面（ok=0）。
//   1 秒内没弹出 / 异常 → 拿掉子控制器，走 0.1-4k 旧流程（推群详情 + 截图），记原因。试之前写 WCGlowSearchEmbedGuard，开好 / 关好清掉；中途闪退过 = 以后直接旧流程。
//   诊断：`search embed host= presentStyle= ctx= sib= infoChild= ok=`（成功一次，失败每次 ≤5）、`search embed ok=0 why=`、`search embed close ok= ms=`（成功一次，失败每次 ≤5）
// 0.1-4m：0.1-4l 上机什么都看不见（弹出容器在我们 hidden 的包装视图里 → 面板 / 搜索页跟着隐形，键盘照升，胶囊藏着不回来，状态一直卡着）。
//   1 可见：面板 / 搜索页路径上的祖先不藏（包装视图显出来、接触摸，群详情页自己的东西藏掉），包装视图放聊天页最上面（ChatGlass 浮层排到它下面），
//     暗层 < 面板玻璃 < 搜索页；开好 0.3 s 核对在窗口里看得见，看不见 → 胶囊显回、收键盘、拆掉、这次走 0.1-4k 旧流程，本进程以后都走旧流程。
//   2 状态：每次点 🔍 先整个复位（WCGSearchEmbedReset），搜索页消失（任何方式）/ 聊天页离开 / 释放 / 进后台也复位；胶囊看门狗。
//   诊断：`search embed vis dump … vis=`（一次）、`search embed ok=0 why=invisible`、`search embed reset why= stale=`、`rightcap watchdog restore`

#import "WCG.h"

BOOL gWCGSearchEmbed = NO;
static __weak UIViewController *gEmbInfo = nil;
static __weak UIViewController *gEmbChat = nil;
static __weak UIViewController *gEmbSV = nil;
static UIView *gEmbWrap = nil;
static UIImage *gEmbSnap = nil;
static __weak UIView *gEmbCap = nil, *gEmbCapGlass = nil;
static BOOL gEmbCapHidden = NO;
static CFTimeInterval gEmbCloseAt = 0;
static int gEmbLogN = 0;
// 0.1-4m
static NSUInteger gEmbSession = 0;
static BOOL gEmbResetting = NO;
static BOOL gEmbVisFailed = NO;              // 本进程看不见过 = 以后直接旧流程
static void (^gEmbFallback)(NSString *) = nil;
static NSTimer *gEmbDog = nil;
static CFTimeInterval gEmbCapBadSince = 0, gEmbChatGoneSince = 0;
static void WCGSearchEmbedInstallOnce(void);

static void WCGSearchEmbedGuard(BOOL on) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    if (on) { if (![d boolForKey:kWCGKeySearchEmbedGuard]) { [d setBool:YES forKey:kWCGKeySearchEmbedGuard]; [d synchronize]; } }
    else if ([d boolForKey:kWCGKeySearchEmbedGuard]) { [d removeObjectForKey:kWCGKeySearchEmbedGuard]; [d synchronize]; }
}
static void WCGSearchEmbedLog(BOOL ok, NSString *line) {
    static BOOL okLogged = NO;
    if (ok) { if (okLogged) return; okLogged = YES; }
    else if (gEmbLogN++ >= 5) return;
    WCGDiagLog(line);
}
static BOOL WCGEmbViewOff(UIView *x) { return x && x.window && (x.hidden || x.alpha < 0.01); }
static BOOL WCGEmbCapBad(void) { return WCGEmbViewOff(gEmbCap) || WCGEmbViewOff(gEmbCapGlass); }
// 0.1-4m：胶囊和它的玻璃无条件放回（alpha 1、不藏、transform 归零）
static void WCGEmbCapRestoreHard(UIView *cap, UIView *g) {
    [UIView performWithoutAnimation:^{
        for (UIView *x in @[cap ?: (id)[NSNull null], g ?: (id)[NSNull null]]) {
            if (![x isKindOfClass:[UIView class]]) continue;
            [x.layer removeAnimationForKey:@"opacity"];
            x.transform = CGAffineTransformIdentity;
            if (x.alpha < 1) x.alpha = 1;
            if (x.hidden) x.hidden = NO;
        }
    }];
}
void WCGSearchEmbedNoteSource(UIView *b) {
    UIView *c = nil, *g = nil, *oc = gEmbCap, *og = gEmbCapGlass;
    if (b && WCGChatRightCapViews(b, &c, &g)) { gEmbCap = c; gEmbCapGlass = g; }
    else { gEmbCap = b.superview; gEmbCapGlass = nil; }
    if ((oc && oc != gEmbCap) || (og && og != gEmbCapGlass)) { if (WCGEmbViewOff(oc) || WCGEmbViewOff(og)) WCGEmbCapRestoreHard(oc, og); }   // 0.1-4m：上一块胶囊别留着藏
    WCGSearchEmbedInstallOnce();
}
// 胶囊在 c 里的位置（不算按下缩放：bounds + center 换算）
CGRect WCGSearchEmbedCapRectIn(UIView *c) {
    UIView *cap = gEmbCap;
    if (!c || !cap.window || !cap.superview || cap.bounds.size.width < 8) return CGRectZero;
    CGSize z = cap.bounds.size;
    CGPoint ctr = [cap.superview convertPoint:cap.center toView:c];
    return CGRectMake(ctr.x - z.width / 2.0, ctr.y - z.height / 2.0, z.width, z.height);
}
void WCGSearchEmbedCapHide(BOOL hide) {
    if (!hide && !gEmbCapHidden) return;
    UIView *cap = gEmbCap, *g = gEmbCapGlass;
    if (!cap && !g) { gEmbCapHidden = NO; return; }
    gEmbCapHidden = hide;
    [UIView performWithoutAnimation:^{
        for (UIView *x in @[cap ?: [NSNull null], g ?: [NSNull null]]) {
            if (![x isKindOfClass:[UIView class]]) continue;
            if (!hide) { [x.layer removeAnimationForKey:@"opacity"]; x.transform = CGAffineTransformIdentity; }
            x.alpha = hide ? 0 : 1;
        }
    }];
}
static void WCGSearchEmbedRemoveChild(void) {
    UIViewController *info = gEmbInfo;
    @try {
        if (info && info.parentViewController) {
            [info willMoveToParentViewController:nil];
            [info.view removeFromSuperview];
            [info removeFromParentViewController];
        }
    } @catch (NSException *e) { WCGSearchEmbedLog(NO, [NSString stringWithFormat:@"search embed detach exc=%@", e.name]); }
    [gEmbWrap removeFromSuperview];
    gEmbWrap = nil;
    gEmbInfo = nil;
}
BOOL WCGSearchEmbedTry(UIViewController *chat, UIViewController *info, UINavigationController *nav, void (^fallback)(NSString *why)) {
    if (!chat.isViewLoaded || !chat.view.window || !info || !nav || !WCGSearchPanelEnabled()) return NO;
    if (@available(iOS 16.0, *)) {} else return NO;
    if ([[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeySearchEmbedGuard]) { WCGDiagOnChange(@"search embed ok=0 why=prevcrash", nil); return NO; }
    if (gEmbVisFailed) { WCGDiagOnChange(@"search embed ok=0 why=visfail", nil); return NO; }   // 0.1-4m：本进程看不见过
    WCGSearchEmbedInstallOnce();
    WCGSearchEmbedReset(@"try");   // 0.1-4m（点 🔍 时已复位过，这里通常 stale=0 不记）
    UIWindow *win = chat.view.window;
    BOOL navHid = nav.navigationBarHidden;
    CGFloat barA = nav.navigationBar.alpha;
    BOOL barHid = nav.navigationBar.hidden;
    @try {
        WCGSearchEmbedGuard(YES);
        gEmbSnap = WCGStaticSnapshot(win, nil).image;   // 只在弹出后聊天页不在窗口时用
        UIView *wrap = [[UIView alloc] initWithFrame:chat.view.bounds];
        wrap.hidden = YES;
        wrap.userInteractionEnabled = NO;
        wrap.clipsToBounds = YES;
        [chat addChildViewController:info];
        info.view.frame = wrap.bounds;
        [wrap addSubview:info.view];
        [chat.view addSubview:wrap];
        [info didMoveToParentViewController:chat];
        gEmbWrap = wrap;
        gEmbInfo = info;
        gEmbChat = chat;
        gEmbSV = nil;
        gEmbCloseAt = 0;
        gEmbSession++;
        gEmbFallback = [fallback copy];
        gWCGSearchEmbed = YES;
        // 群详情页出现时可能动了共用的导航栏：放回去
        if (nav.navigationBarHidden != navHid) [nav setNavigationBarHidden:navHid animated:NO];
        if (nav.navigationBar.hidden != barHid) nav.navigationBar.hidden = barHid;
        if (fabs(nav.navigationBar.alpha - barA) > 0.001) nav.navigationBar.alpha = barA;
    } @catch (NSException *e) {
        WCGSearchEmbedLog(NO, [NSString stringWithFormat:@"search embed ok=0 why=exc %@", e.name]);
        WCGSearchEmbedRemoveChild();
        gWCGSearchEmbed = NO; gEmbSnap = nil;
        WCGSearchEmbedGuard(NO);
        return NO;
    }
    gWCGSearchInfoVC = info;
    gWCGSearchChatVC = chat;
    gWCGSearchShown = NO;
    gWCGSearchNavWasHidden = navHid;
    gWCGSearchIntercept = YES;
    __block BOOL called = NO;
    __block void (^tryTap)(int) = nil;
    __weak UIViewController *winfo = info;
    void (^tapOnce)(int) = ^(int n) {
        UIViewController *inf = winfo;
        if (!gWCGSearchIntercept || !gWCGSearchEmbed || !inf) return;
        @try { [inf.view layoutIfNeeded]; called = WCGTapInfoRowWithText(inf, @[@"查找聊天内容", @"查找聊天记录", @"Search Chat History"]); }
        @catch (NSException *e) { WCGSearchEmbedLog(NO, [NSString stringWithFormat:@"search embed tap exc=%@", e.name]); called = NO; n = 0; }
        if (!called && n > 0)
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (tryTap) tryTap(n - 1); });
    };
    tryTap = tapOnce;
    dispatch_async(dispatch_get_main_queue(), ^{
        tryTap(19);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            tryTap = nil;
            if (!gWCGSearchIntercept || !gWCGSearchEmbed || gEmbSV) return;
            gWCGSearchIntercept = NO;
            WCGSearchEmbedLog(NO, [NSString stringWithFormat:@"search embed ok=0 why=nopresent called=%d", called]);
            gWCGSearchInfoVC = nil;
            WCGSearchEmbedDetach(nil);
            if (fallback) fallback(@"nopresent");
        });
    });
    return YES;
}
void WCGSearchEmbedPresenting(UIViewController *sv) { if (gWCGSearchEmbed) gEmbSV = sv; }
// present 完成回调里、Restyle 之前：容器里微信自己的兄弟视图藏掉（原来被聊天截图盖着）；聊天页不在窗口了 → 返回垫底静态图
UIView *WCGSearchEmbedPresented(UIViewController *sv) {
    gEmbSV = sv;
    UIView *v = sv.view, *c = v.superview;
    UIViewController *chat = gEmbChat, *info = gEmbInfo;
    NSUInteger sib = 0;
    if (c) {
        UIView *bg = gWCGSearchSheetBg;
        for (UIView *x in c.subviews) {   // 0.1-4m：是 / 包着面板或搜索页的不藏
            if (x == v || [v isDescendantOfView:x] || (bg && (x == bg || [bg isDescendantOfView:x])) || x.hidden) continue;
            x.hidden = YES; sib++;
        }
        if (c.backgroundColor && CGColorGetAlpha(c.backgroundColor.CGColor) > 0.01) c.backgroundColor = [UIColor clearColor];
    }
    BOOL live = chat.isViewLoaded && chat.view.window != nil;
    UIView *under = nil;
    if (!live && gEmbSnap) under = [[UIImageView alloc] initWithImage:gEmbSnap];
    gEmbSnap = nil;
    UIViewController *host = sv.presentingViewController;
    WCGSearchEmbedLog(live && c, [NSString stringWithFormat:@"search embed host=%@ presentStyle=%ld ctx=%@ sib=%lu infoChild=%d ok=%d", host ? NSStringFromClass([host class]) : @"nil",
        (long)sv.modalPresentationStyle, c ? NSStringFromClass([c class]) : @"nil", (unsigned long)sib, info.parentViewController == chat && chat != nil, live && c]);
    return under;
}
void WCGSearchEmbedOpenResult(BOOL ok, NSString *why) {
    if (ok) { WCGSearchEmbedGuard(NO); return; }
    WCGSearchEmbedLog(NO, [NSString stringWithFormat:@"search embed ok=0 why=%@", why ?: @"?"]);
    WCGSearchEmbedGuard(NO);
}
void WCGSearchEmbedCloseBegin(void) {
    if (!gWCGSearchEmbed || gEmbCloseAt > 0) return;
    gEmbCloseAt = CACurrentMediaTime();
    WCGSearchEmbedGuard(YES);
}
void WCGSearchEmbedDetach(NSString *why) {
    if (!gWCGSearchEmbed) return;
    UIViewController *chat = gEmbChat;
    WCGSearchEmbedRemoveChild();
    WCGSearchEmbedCapHide(NO);
    gWCGSearchEmbed = NO;
    gEmbSnap = nil;
    gEmbSV = nil;
    if (why) {
        UINavigationController *nav = chat.navigationController;
        BOOL ok = chat && chat.view.window && (!nav || nav.topViewController == chat);
        double ms = gEmbCloseAt > 0 ? (CACurrentMediaTime() - gEmbCloseAt) * 1000 : -1;
        WCGSearchEmbedLog(ok, [NSString stringWithFormat:@"search embed close ok=%d ms=%.0f", ok, ms]);
    }
    gEmbCloseAt = 0;
    gEmbChat = nil;
    gEmbFallback = nil;
    WCGSearchEmbedGuard(NO);
}
BOOL WCGSearchEmbedOwnsDismiss(UIViewController *vc) {
    UIViewController *sv = gEmbSV;
    return gWCGSearchEmbed && sv && vc && (vc == sv || vc == sv.presentingViewController);
}
// 搜索页还开着（或它推出的卡片子页 / 别的页在聊天页上面）
BOOL WCGSearchEmbedCovered(void) {
    UIViewController *sv = gEmbSV, *chat = gEmbChat;
    if (sv && (sv.presentingViewController || sv.isBeingPresented || sv.isBeingDismissed || (sv.isViewLoaded && sv.view.window))) return YES;
    if (gWCGSearchNavSub) return YES;
    UINavigationController *nav = chat.navigationController;
    return nav && nav.topViewController != chat;
}

// ================= 0.1-4m =================
static NSString *WCGEmbVShort(UIView *x) {
    return [NSString stringWithFormat:@"%@%@a%.2f%@", NSStringFromClass([x class]), NSStringFromCGRect(x.frame), x.alpha, x.hidden ? @"H" : @""];
}
// 第 1 项：面板 / 搜索页路径上不藏；包装视图显出来、接触摸、放聊天页最上面；暗层 < 面板玻璃 < 搜索页
NSString *WCGSearchEmbedVisFix(UIViewController *sv) {
    if (!gWCGSearchEmbed || !sv.isViewLoaded) return @"off";
    UIView *v = sv.view, *c = v.superview;
    if (!c) return @"noc";
    UIView *wrap = gEmbWrap;
    UIViewController *chat = gEmbChat;
    int unhid = 0, hid = 0;
    BOOL inWrap = wrap && [c isDescendantOfView:wrap];
    if (v.hidden) { v.hidden = NO; unhid++; }
    if (c.hidden) { c.hidden = NO; unhid++; }
    if (c.alpha < 0.01) { c.alpha = 1; unhid++; }
    UIView *child = c;
    for (UIView *a = c.superview; a && ![a isKindOfClass:[UIWindow class]]; child = a, a = a.superview) {
        if (a.hidden) { a.hidden = NO; unhid++; }
        if (a.alpha < 0.01) { a.alpha = 1; unhid++; }
        BOOL ours = wrap && (a == wrap || [a isDescendantOfView:wrap]);
        if (!ours) continue;
        if (!a.userInteractionEnabled) a.userInteractionEnabled = YES;
        for (UIView *s2 in a.subviews) if (s2 != child && !s2.hidden) { s2.hidden = YES; hid++; }   // 群详情页自己的视图
        if (a != wrap && a.backgroundColor && CGColorGetAlpha(a.backgroundColor.CGColor) > 0.01) a.backgroundColor = [UIColor clearColor];
        if (a == wrap && chat.isViewLoaded && wrap.superview == chat.view) {
            if (!CGRectEqualToRect(wrap.frame, chat.view.bounds)) wrap.frame = chat.view.bounds;
            if (chat.view.subviews.lastObject != wrap) [chat.view bringSubviewToFront:wrap];
        }
    }
    UIView *bg = gWCGSearchSheetBg, *dim = gWCGSearchSheetDim;
    NSArray *sub = c.subviews;
    if (bg.superview == c && [sub indexOfObject:bg] > [sub indexOfObject:v]) { [c insertSubview:bg belowSubview:v]; sub = c.subviews; }
    if (dim.superview == c) {
        UIView *ref = bg.superview == c ? bg : v;
        if ([sub indexOfObject:dim] > [sub indexOfObject:ref]) [c insertSubview:dim belowSubview:ref];
    }
    return [NSString stringWithFormat:@"inWrap=%d unhid=%d hid=%d", inWrap, unhid, hid];
}
// ChatGlass 浮层排序时问：包装视图开着且在这个聊天页视图里 → 它要在最上面
UIView *WCGSearchEmbedFrontView(UIView *chatView) {
    UIView *w = gEmbWrap;
    return (gWCGSearchEmbed && w && !w.hidden && w.superview == chatView) ? w : nil;
}
static BOOL WCGEmbVisible(UIView *v, NSString **why) {
    UIWindow *w = v.window;
    if (!w) { if (why) *why = @"nowin"; return NO; }
    for (UIView *a = v; a && a != w; a = a.superview)
        if (a.hidden || a.alpha <= 0.01) { if (why) *why = [NSString stringWithFormat:@"%@%@", NSStringFromClass([a class]), a.hidden ? @"H" : @"A0"]; return NO; }
    CGRect r = [v convertRect:v.bounds toView:nil];
    if (CGRectIsEmpty(r) || !CGRectIntersectsRect(r, w.bounds)) { if (why) *why = [NSString stringWithFormat:@"frame%@", NSStringFromCGRect(r)]; return NO; }
    return YES;
}
static void WCGEmbVisDump(UIViewController *sv, BOOL vis, NSString *why, NSString *fix) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    UIView *v = sv.view, *c = v.superview, *bg = gWCGSearchSheetBg;
    NSMutableString *m = [NSMutableString stringWithFormat:@"search embed vis dump fix=%@ c=%@ up=", fix ?: @"-", c ? WCGEmbVShort(c) : @"nil"];
    int n = 0;
    for (UIView *a = c.superview; a && n < 6; a = a.superview, n++) [m appendFormat:@"%@%@>", a == gEmbWrap ? @"[wrap]" : @"", WCGEmbVShort(a)];
    [m appendString:@" subs="];
    n = 0;
    for (UIView *x in c.subviews) {
        if (n++ >= 12) { [m appendString:@"…"]; break; }
        BOOL hp = bg && (x == bg || [bg isDescendantOfView:x]), hs = v && (x == v || [v isDescendantOfView:x]);
        [m appendFormat:@"%@%@%@;", WCGEmbVShort(x), hp ? @" P" : @"", hs ? @" S" : @""];
    }
    [m appendFormat:@" vis=%d%@", vis, vis ? @"" : [@" why=" stringByAppendingString:why ?: @"?"]];
    WCGDiagLog(m);
}
static void WCGSearchEmbedVisFail(UIViewController *sv, NSString *why) {
    gEmbVisFailed = YES;
    void (^fb)(NSString *) = gEmbFallback;
    UIWindow *w = sv.view.window ?: gEmbChat.view.window;
    @try { [sv.view endEditing:YES]; [w endEditing:YES]; } @catch (__unused NSException *e) {}   // 第 3 项：先收键盘
    WCGEmbCapRestoreHard(gEmbCap, gEmbCapGlass);
    WCGDiagLog([NSString stringWithFormat:@"search embed ok=0 why=invisible %@ -> legacy", why ?: @"?"]);
    WCGSearchEmbedReset(@"invisible");
    if (fb) dispatch_async(dispatch_get_main_queue(), ^{ fb(@"invisible"); });
}
// 开好（Restyle 之后）0.3 s 核对
void WCGSearchEmbedVisArm(UIViewController *sv) {
    if (!gWCGSearchEmbed || !sv) return;
    NSUInteger sess = gEmbSession;
    __weak UIViewController *wsv = sv;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *s2 = wsv;
        if (!gWCGSearchEmbed || sess != gEmbSession || !s2 || gEmbSV != s2 || gEmbCloseAt > 0) return;
        NSString *fix = nil, *why = nil;
        @try { fix = WCGSearchEmbedVisFix(s2); } @catch (NSException *e) { fix = e.name; }
        UIView *bg = gWCGSearchSheetBg;
        BOOL vis = WCGEmbVisible(s2.view, &why) && (!bg || WCGEmbVisible(bg, &why));
        WCGEmbVisDump(s2, vis, why, fix);
        if (!vis) WCGSearchEmbedVisFail(s2, why);
    });
}
// 第 2 项：整个复位
void WCGSearchEmbedReset(NSString *why) {
    if (gEmbResetting) return;
    UIViewController *sv = gEmbSV, *live = gWCGSearchSheetVC;
    BOOL sheetLive = live.isViewLoaded && live.view.window != nil && !(gWCGSearchEmbed && live == sv);
    NSMutableArray *st = [NSMutableArray array];
    if (gWCGSearchEmbed) [st addObject:@"embed"];
    if (gEmbInfo.parentViewController || gEmbWrap.superview) [st addObject:@"child"];
    if (sv && (sv.presentingViewController || (sv.isViewLoaded && sv.view.window))) [st addObject:@"sv"];
    if (!sheetLive && (gWCGSearchShown || gWCGSearchSheet || gWCGSearchIntercept || gWCGSearchSheetBg || gWCGSearchSheetDim)) [st addObject:@"flags"];
    BOOL capBad = WCGEmbCapBad() || gEmbCapHidden;
    if (capBad) [st addObject:@"cap"];
    if (!st.count) { WCGDiagOnChange(@"search embed reset clean", [NSString stringWithFormat:@"search embed reset why=%@ stale=0", why]); return; }
    gEmbResetting = YES;
    gEmbSession++;
    @try {
        if (sv.isViewLoaded) [sv.view endEditing:YES];
        if (sv && sv.presentingViewController && !sv.isBeingDismissed) {
            gWCGSearchShown = NO;   // 我们的 dismiss 钩子不接管
            [sv.presentingViewController dismissViewControllerAnimated:NO completion:nil];
        }
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"search embed reset dismiss exc=%@", e.name]); }
    if (gWCGSearchEmbed || [st containsObject:@"flags"] || [st containsObject:@"sv"]) {
        BOOL uc = gWCGSearchUserClosed;
        gWCGSearchUserClosed = YES;   // 不出「回到查找」
        @try { WCGSearchSheetForget(); } @catch (__unused NSException *e) {}
        gWCGSearchUserClosed = uc;
        gWCGSearchShown = NO; gWCGSearchSheet = NO; gWCGSearchIntercept = NO; gWCGSearchPreClosed = NO;
        gWCGSearchInfoVC = nil;
    }
    WCGSearchEmbedRemoveChild();
    WCGEmbCapRestoreHard(gEmbCap, gEmbCapGlass);
    gEmbCapHidden = NO;
    gWCGSearchEmbed = NO;
    gEmbSnap = nil; gEmbSV = nil; gEmbChat = nil; gEmbCloseAt = 0; gEmbFallback = nil;
    gEmbChatGoneSince = 0; gEmbCapBadSince = 0;
    WCGSearchEmbedGuard(NO);
    gEmbResetting = NO;
    static int n = 0;
    if (n++ < 10) WCGDiagLog([NSString stringWithFormat:@"search embed reset why=%@ stale=%@", why, [st componentsJoinedByString:@","]]);
}
// 搜索页消失（任何方式）
static void WCGSearchEmbedSVDisappeared(UIViewController *me) {
    if (!gWCGSearchEmbed || me != gEmbSV || (me.presentingViewController && !me.isBeingDismissed)) return;
    NSUInteger sess = gEmbSession;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{   // 等我们自己的关法（0.6 s 兜底）走完
        if (!gWCGSearchEmbed || sess != gEmbSession) return;
        UIViewController *s2 = gEmbSV;
        if (s2 && s2.presentingViewController && !s2.isBeingDismissed) return;
        WCGSearchEmbedReset(@"svgone");
    });
}
// 聊天页离开（ChatGlass viewWillDisappear: 钩子调）
void WCGSearchEmbedChatWillDisappear(UIViewController *chat) {
    if (!gWCGSearchEmbed || !chat || chat != gEmbChat) return;
    if (chat.isMovingFromParentViewController || chat.isBeingDismissed || chat.navigationController.isBeingDismissed) WCGSearchEmbedReset(@"chatgone");
}
static void WCGEmbDogTick(void) {
    CFTimeInterval now = CACurrentMediaTime();
    if (gWCGSearchEmbed && !gEmbResetting) {
        UIViewController *chat = gEmbChat, *sv = gEmbSV;
        BOOL gone = !chat || (!chat.view.window && !gWCGSearchNavSub && !(sv.isViewLoaded && sv.view.window) && !chat.navigationController.transitionCoordinator);
        if (!gone) gEmbChatGoneSince = 0;
        else if (gEmbChatGoneSince <= 0) gEmbChatGoneSince = now;
        else if (now - gEmbChatGoneSince > 0.5) { gEmbChatGoneSince = 0; WCGSearchEmbedReset(chat ? @"chatgone" : @"chatdealloc"); }
    } else gEmbChatGoneSince = 0;
    BOOL active = gWCGSearchEmbed && gEmbCapHidden;
    if (!active && WCGEmbCapBad()) {
        if (gEmbCapBadSince <= 0) gEmbCapBadSince = now;
        else if (now - gEmbCapBadSince > 0.5) {
            gEmbCapBadSince = 0;
            UIView *cap = gEmbCap, *g = gEmbCapGlass;
            NSString *line = [NSString stringWithFormat:@"rightcap watchdog restore cap=a%.2f%@ glass=a%.2f%@ embed=%d", cap.alpha, cap.hidden ? @"H" : @"", g.alpha, g.hidden ? @"H" : @"", gWCGSearchEmbed];
            WCGEmbCapRestoreHard(cap, g);
            gEmbCapHidden = NO;
            static int n = 0;
            if (n++ < 5) WCGDiagLog(line);
        }
    } else gEmbCapBadSince = 0;
    if (!gEmbCap && !gEmbCapGlass && !gWCGSearchEmbed) { [gEmbDog invalidate]; gEmbDog = nil; }
}
static void WCGSearchEmbedInstallOnce(void) {
    if (!gEmbDog) {
        gEmbDog = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(__unused NSTimer *t) { @try { WCGEmbDogTick(); } @catch (__unused NSException *e) {} }];
        [[NSRunLoop mainRunLoop] addTimer:gEmbDog forMode:NSRunLoopCommonModes];
    }
    static BOOL done = NO;
    if (done) return;
    done = YES;
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *n) {
        if (gWCGSearchEmbed) WCGSearchEmbedReset(@"background");
    }];
    Class cls = NSClassFromString(@"WCSearchController");
    SEL sel = @selector(viewDidDisappear:);
    Method m = cls ? class_getInstanceMethod(cls, sel) : NULL;
    if (!m) { WCGDiagLog(@"search embed sv hook skip"); return; }
    const char *types = method_getTypeEncoding(m);
    IMP inherited = method_getImplementation(m);
    __block IMP orig = NULL;
    IMP nimp = imp_implementationWithBlock(^(UIViewController *me, BOOL a) {
        IMP o = orig ?: inherited;
        if (o) ((void (*)(id, SEL, BOOL))o)(me, sel, a);
        @try { WCGSearchEmbedSVDisappeared(me); } @catch (__unused NSException *e) {}
    });
    if (class_addMethod(cls, sel, nimp, types)) orig = inherited;
    else orig = method_setImplementation(m, nimp);
}
