// WCGlow · SearchEmbed
// 0.1-4l 第 1 项（方案 A）：右上 🔍 → 搜索就在聊天页里开，聊天页一直活着（不截图、不推「聊天信息」页）。
//   拿 WCSearchController 的路不变（0.0-6 起证实的：群详情页 ChatRoomInfoViewController + 点「查找聊天内容」那行 s=2 r=0），只是群详情页不再推进导航栈：
//   [chat addChildViewController:info]，info.view 放进聊天页最上面一个 hidden 的包装视图（不画、不接触摸；在窗口里，微信从它 present 才不被 UIKit 拒）。
//   搜索页照微信自己的自定义弹出（style 不改：r7 改 style 闪退、r8 换地方弹是空面板）不带动画弹出；弹出容器里微信自己的兄弟视图藏掉，
//   我们的面板（0.1-4i 那套：圆角 40、自己的搜索框、玻璃 ✕）从整块右胶囊长出来（胶囊玻璃同一帧藏），关的时候缩回胶囊形状、胶囊同一帧显回。
//   弹出后聊天页的视图不在窗口了（微信的弹出把下面的页拿掉）→ 用点 🔍 时画的静态图垫在面板下面（ok=0）。
//   1 秒内没弹出 / 异常 → 拿掉子控制器，走 0.1-4k 旧流程（推群详情 + 截图），记原因。试之前写 WCGlowSearchEmbedGuard，开好 / 关好清掉；中途闪退过 = 以后直接旧流程。
//   诊断：`search embed host= presentStyle= ctx= sib= infoChild= ok=`（成功一次，失败每次 ≤5）、`search embed ok=0 why=`、`search embed close ok= ms=`（成功一次，失败每次 ≤5）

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
void WCGSearchEmbedNoteSource(UIView *b) {
    UIView *c = nil, *g = nil;
    if (b && WCGChatRightCapViews(b, &c, &g)) { gEmbCap = c; gEmbCapGlass = g; }
    else { gEmbCap = b.superview; gEmbCapGlass = nil; }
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
    if (gWCGSearchEmbed) WCGSearchEmbedDetach(@"stale");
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
        for (UIView *x in c.subviews) if (x != v && !x.hidden) { x.hidden = YES; sib++; }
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
