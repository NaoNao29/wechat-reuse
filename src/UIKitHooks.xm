// WCGlow · UIKitHooks
// UIKit 全局钩子：push / pop / present / dismiss，UITableView / Cell / HeaderFooter / UISearchBar / UISearchTextField / UITabBar / UITabBarController
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

BOOL gWCGSearchIntercept = NO;
__weak UIViewController *gWCGSearchInfoVC = nil;
BOOL gWCGSearchShown = NO;
BOOL gWCGSearchSheet = NO;
// ================= r14：功能子页放进卡片 =================
// 微信把功能子页推到聊天页的导航里（搜索面板跟着群详情页一起被推走），所以子页是全屏原生的。
// 改为：推的时候把子页包进我们的卡片页（同一位置的玻璃卡片，下面垫聊天页截图），不带动画推，交叉淡入。
// 子页里再打开的页面（看大图、打开文件等）照常全屏。
__weak UIViewController *gWCGSearchNavSub = nil;
CFTimeInterval gWCGCardLayoutAt = 0;   // 0.0-8 B2：卡片显示时任何表格 / 单元格布局的时间（新行出来），卡片 refresh 0.3 秒内逐帧
// r24：点主面板搜索结果（WCSearchController -didSelectSearchResultForMessageWrap:indexPath:arrKeyword:）记个时间，
// 接下来推入的聊天页日志记 via=result（不靠它判断要不要当套进来的聊天页：任何路径进卡片的聊天页都当）。
// 运行时只在方法存在、返回 void、三个参数都是对象时才包一层，否则不动。
CFTimeInterval gWCGSearchResultTapAt = 0;
%hook UINavigationController
- (void)pushViewController:(UIViewController *)vc animated:(BOOL)animated {
    WCGGlassResetSoon(@"push");   // 0.1-4h 第 6 项：按钮推了页，可交互玻璃别卡在按下
    if (animated) { BOOL q = NO; @try { q = WCGShotPreviewIntercept(self, vc, YES); } @catch (__unused NSException *e) { q = NO; } if (q) animated = NO; }   // 0.1-4g：长按截图发送的预览页看不见、不带动画
    if (animated && WCGTitleMenuQuietNav()) { [self pushViewController:vc animated:NO]; return; }   // 0.1-4：长按标题菜单无感流程（截图盖着）里推页不带动画
    UIViewController *sheetVC = gWCGSearchSheetVC;
    if (sheetVC && sheetVC.view.window && vc) {
        BOOL inCard = self == sheetVC || [self.view isDescendantOfView:sheetVC.view] || (gWCGSearchSubVC && [self.view isDescendantOfView:gWCGSearchSubVC.view]);
        WCGDiagLog([NSString stringWithFormat:@"search sub page push %@ on %@ %@", NSStringFromClass([vc class]), NSStringFromClass([self class]), inCard ? @"(in card)" : @"(elsewhere)"]);
    }
    // r16：卡片子页里再点进去的更深的页（文件预览、链接网页…）也放进卡片；图片/视频查看器保持原样
    WCGSearchCardHost *curHost = [gWCGSearchNavSub isKindOfClass:[WCGSearchCardHost class]] ? (WCGSearchCardHost *)gWCGSearchNavSub : nil;
    if (curHost && vc && self == curHost.navigationController && self.topViewController == curHost && WCGSearchPanelEnabled() &&
        ![vc isKindOfClass:[WCGSearchCardHost class]] && !WCGSearchIsMediaViewer(vc)) {
        BOOL isChat = WCGSearchIsChatVC(vc);
        WCGDiagLog([NSString stringWithFormat:@"search deep push %@ chat=%d embed=%d", NSStringFromClass([vc class]), isChat, WCGSearchLocateEmbed()]);
        BOOL slide = isChat && !WCGSearchLocateEmbed();
        if (!slide) {
            BOOL ok = NO;
            @try {
                WCGSearchCardHost *host = [WCGSearchCardHost new];
                host.inner = vc;
                host.plain = isChat;
                host.deep = !isChat;   // r17
                if (isChat) {   // r24
                    host.embedForce = YES;
                    host.embedVia = @"deep";
                    WCGDiagLog(@"search chat via=deep embed=1");
                }
                host.backdrop = curHost.backdrop;
                host.prevHost = curHost;   // r23：右滑时把上一层卡片真正的视图临时放到下面（实时模糊）
                UIView *ov = WCGSearchFadeBegin(self.view.window);
                if ([ov isKindOfClass:[UIImageView class]]) host.prevSnap = ((UIImageView *)ov).image;   // r22：上一页的样子（右滑 / 返回时垫在下面）
                gWCGSearchNavSub = host;
                %orig(host, NO);
                ok = [self.viewControllers containsObject:host];
                @try { [host.view layoutIfNeeded]; [host.inner.view layoutIfNeeded]; [host refresh]; } @catch (__unused NSException *e3) {}
                __weak WCGSearchCardHost *wh = host;
                dispatch_async(dispatch_get_main_queue(), ^{
                    @try { [wh.inner.view layoutIfNeeded]; [wh refresh]; } @catch (__unused NSException *e4) {}
                    WCGSearchFadeEnd(ov);
                });
            } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"search deep card fail %@", e.reason]); ok = NO; }
            if (ok) return;
            gWCGSearchNavSub = curHost;
            if (!isChat) { %orig; return; }
            slide = YES;   // 聊天页套不进卡片：退回「下滑收起」方式
            if ([self.viewControllers containsObject:vc]) { WCGSearchReopenShow(self.view.window, curHost); return; }
        }
        // 定位到聊天位置（默认）：面板往下收起，聊天页正常推出来，上面给「回到查找」（点了退回这一层卡片）
        UIView *hv = curHost.view;
        CGFloat H = hv.bounds.size.height;
        __weak WCGSearchCardHost *wc = curHost;
        __weak UINavigationController *wn = self;
        [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            hv.transform = CGAffineTransformMakeTranslation(0, H);
        } completion:^(__unused BOOL f) {
            UINavigationController *sn = wn;
            if (!sn) return;
            @try { %orig(vc, NO); } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"search locate push fail %@", e.reason]); }
            wc.view.transform = CGAffineTransformIdentity;
            UIWindow *w = sn.view.window;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGSearchReopenShow(w, wc); });
        }];
        return;
    }
    // r14：从面板点进功能子页（推到群详情所在的导航里）：包进卡片页，不带动画推，交叉淡入
    if (sheetVC && sheetVC.view.window && vc && !gWCGSearchNavSub && WCGSearchPanelEnabled() && ![vc isKindOfClass:[WCGSearchCardHost class]] &&
        ![self.view isDescendantOfView:sheetVC.view] && (sheetVC.presentingViewController == self.topViewController || sheetVC.presentingViewController == self || WCGSearchIsInfoPage(self.topViewController) ||
        (gWCGSearchEmbed && gWCGSearchChatVC && self == gWCGSearchChatVC.navigationController))) {   // 0.1-4l：方案 A 时子页推到聊天页的导航里
        @try {
            WCGSearchCardHost *host = [WCGSearchCardHost new];
            host.inner = vc;
            host.backdrop = WCGSearchBackdropImage(sheetVC);
            WCGDiagLog([NSString stringWithFormat:@"search sub page card push %@ backdrop=%d", NSStringFromClass([vc class]), host.backdrop != nil]);
            // r24：点搜索结果（或别的通用卡片路径）进来的聊天页：当套进来的聊天页（顶部那条模糊、导航栏底、铺到顶、不做行玻璃）
            if (WCGSearchIsChatVC(vc)) {
                host.embedForce = YES;
                host.embedVia = (gWCGSearchResultTapAt > 0 && CACurrentMediaTime() - gWCGSearchResultTapAt < 3.0) ? @"result" : @"card";
                gWCGSearchResultTapAt = 0;
                WCGDiagLog([NSString stringWithFormat:@"search chat via=%@ embed=%d", host.embedVia, [host isEmbedChat]]);
            }
            @try {   // r23：主面板只拍内容（搜索页、把手、‹ ✕、搜索胶囊、⋯），玻璃底和暗层不拍
                NSMutableArray *pcv = [NSMutableArray arrayWithArray:WCGSearchSheetLayers(sheetVC)];
                if (gWCGSearchSheetBg) [pcv removeObject:gWCGSearchSheetBg];
                if (gWCGSearchRightProxy && gWCGSearchRightProxy.superview && gWCGSearchRightProxy.superview == sheetVC.view.superview) [pcv addObject:gWCGSearchRightProxy];
                WCGSearchCardHostCapturePrev(host, sheetVC.view.window ?: self.view.window, gWCGSearchSheetBg, pcv);
            } @catch (__unused NSException *e5) {}
            UIView *ov = WCGSearchFadeBegin(self.view.window);
            if ([ov isKindOfClass:[UIImageView class]]) host.prevSnap = ((UIImageView *)ov).image;   // r22
            gWCGSearchNavSub = host;
            @try { %orig(host, NO); } @catch (NSException *e2) { WCGDiagLog([NSString stringWithFormat:@"search sub page card push fail %@", e2.reason]); }
            // r15：淡入前先把子页清干净（原来先露出微信白底再被清，闪一下）
            @try { [host.view layoutIfNeeded]; [host.inner.view layoutIfNeeded]; [host refresh]; } @catch (__unused NSException *e3) {}
            __weak WCGSearchCardHost *wh = host;
            dispatch_async(dispatch_get_main_queue(), ^{
                @try { [wh.inner.view layoutIfNeeded]; [wh refresh]; } @catch (__unused NSException *e4) {}
                WCGSearchFadeEnd(ov);
            });
            return;
        } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"search sub page card fail %@", e.reason]); gWCGSearchNavSub = nil; }
    }
    @try {
        if (vc && WCGEdgeBackEnabled() && !WCGEdgeBackNativeEnabled() && self.viewControllers.count >= 1 && self.view.window) {   // r26：系统过渡时不拍上一页 / 底栏图
                        // r9：画成静态图片（系统镜像截图在页面离开屏幕后会变空白），底栏一起画进去
            UITabBar *tb = self.tabBarController.tabBar;
            BOOL withTab = tb && !self.topViewController.hidesBottomBarWhenPushed;
            UIView *ps = WCGStaticSnapshot(self.view, withTab ? tb : nil);
            if (ps) objc_setAssociatedObject(vc, &kWCGEdgePrevSnapKey, ps, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            // r11：底栏单独再画一张，返回后盖在底栏位置，等真底栏显示好再拿掉（微信自己的底栏会淡入，看起来像延迟）
            // r17：底栏正常显示着就现拍（顺便更新全局缓存），否则用缓存的那张
            if (withTab) {   // 系统 tab 栏在时不要底栏截图盖层（会和真栏叠成双份/压扁条）
                NSString *src = @"none";
                UIImageView *ti = nil;
                if (WCGEdgeTabShowing(tb)) {
                    WCGEdgeTabCache(tb, YES);
                    ti = WCGEdgeTabCachedView();
                    if (ti) src = @"live";
                }
                if (!ti) { ti = WCGEdgeTabCachedView(); if (ti) src = @"cache"; }
                if (!ti && tb.window && !tb.hidden && tb.alpha > 0.01) {
                    ti = WCGStaticSnapshot(tb, nil);
                    if (ti) { ti.frame = [tb convertRect:tb.bounds toView:nil]; src = @"fallback"; }
                }
                if (ti) objc_setAssociatedObject(vc, &kWCGEdgeTabSnapKey, ti, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                static NSString *lastSrc = nil; static int nSrc = 0;
                if (![lastSrc isEqualToString:src] || nSrc < 4) { nSrc++; lastSrc = src; WCGDiagLog([NSString stringWithFormat:@"edge tab snap src=%@ push %@", src, NSStringFromClass([vc class])]); }
            }
        }
    } @catch (__unused NSException *e) {}
    if (gWCGSearchSheet && vc && gWCGSearchInfoVC && self.presentingViewController && self != gWCGSearchInfoVC.navigationController) {
        WCGDiagLog([NSString stringWithFormat:@"search sheet push %@", NSStringFromClass([vc class])]);
        __weak UIViewController *wv = vc;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGSearchSheetStyle(wv); });
    }
    if (gWCGSearchIntercept && gWCGSearchInfoVC && vc != gWCGSearchInfoVC && self == gWCGSearchInfoVC.navigationController) {
        gWCGSearchIntercept = NO;
        WCGDiagLog([NSString stringWithFormat:@"search push %@", NSStringFromClass([vc class])]);
        %orig(vc, animated);
        gWCGSearchShown = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGSearchCoverRemove(); });
        WCGSearchWatch(2000);
        return;
    }
    %orig;
}
// r22：面板里的系统动画 pop：去掉 UIKit 的暗层 / 阴影（WCGSearchPopTransitionWatch 只认面板相关的导航）
- (UIViewController *)popViewControllerAnimated:(BOOL)animated {
    UIViewController *r = %orig;
    if (animated && gWCGSearchSheetVC) { @try { WCGSearchPopTransitionWatch(self, @"pop"); } @catch (__unused NSException *e) {} }
    return r;
}
- (NSArray *)popToViewController:(UIViewController *)vc animated:(BOOL)animated {
    NSArray *r = %orig;
    if (animated && gWCGSearchSheetVC) { @try { WCGSearchPopTransitionWatch(self, @"popTo"); } @catch (__unused NSException *e) {} }
    return r;
}
%end

%hook UIViewController
- (void)presentViewController:(UIViewController *)vc animated:(BOOL)animated completion:(void (^)(void))completion {
    WCGGlassResetSoon(@"present");   // 0.1-4h 第 6 项：按钮弹了页（搜索面板等），可交互玻璃别卡在按下
    { BOOL q = NO; @try { q = WCGShotPreviewIntercept(self, vc, NO); } @catch (__unused NSException *e) { q = NO; } if (q) animated = NO; }   // 0.1-4g：长按截图发送的预览页看不见、不带动画
    // r13：从面板里的搜索页打开的功能子页，也放进卡片（只接搜索页自己打开的那一层；子页再打开的，比如看大图，保持原样）
    UIViewController *sheetVC = gWCGSearchSheetVC;
    if (sheetVC && vc && !gWCGSearchSubVC.view.window && sheetVC.view.window && !vc.isBeingPresented &&
        (self == sheetVC || [self.view isDescendantOfView:sheetVC.view]) &&
        ![vc isKindOfClass:[UIAlertController class]] && vc.modalPresentationStyle != UIModalPresentationPopover &&
        !WCGClassNameHas([vc class], @"Alert", 0) && !WCGClassNameHas([vc class], @"ActionSheet", 0)) {
        WCGDiagLog([NSString stringWithFormat:@"search sub page present %@ style=%ld", NSStringFromClass([vc class]), (long)vc.modalPresentationStyle]);
        UIImage *bd = nil;
        UIWindow *w = sheetVC.view.window;
        @try {
            NSArray *hideV = @[sheetVC.view, gWCGSearchSheetBg ?: [NSNull null], gWCGSearchSheetGrab ?: [NSNull null], gWCGSearchBack ?: [NSNull null], gWCGSearchClose ?: [NSNull null]];
            NSMutableArray *was = [NSMutableArray array];
            for (id x in hideV) { if (x == [NSNull null]) { [was addObject:@NO]; continue; } [was addObject:@([(UIView *)x isHidden])]; [(UIView *)x setHidden:YES]; }
            UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:w.bounds];
            bd = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) { [w drawViewHierarchyInRect:w.bounds afterScreenUpdates:YES]; }];
            for (NSUInteger i = 0; i < hideV.count; i++) { id x = hideV[i]; if (x != [NSNull null]) [(UIView *)x setHidden:[was[i] boolValue]]; }
        } @catch (__unused NSException *e) {}
        __weak UIViewController *wv = vc;
        %orig(vc, animated, ^{
            if (completion) completion();
            WCGSearchSubRestyle(wv, bd);
        });
        return;
    }
    // r9：群详情里原生「查找聊天内容」：照原样弹出，弹完改成面板样子
    if (!gWCGSearchIntercept && vc && WCGSearchPanelEnabled() && !vc.isBeingPresented && WCGSearchIsInfoPage(self) && WCGSearchLooksLikeChatSearch(vc)) {
        __weak UIViewController *wv = vc;
        WCGDiagLog(@"search sheet: native entry");
        WCGSearchFocusHoldStart(vc);   // r18：打开动画完再聚焦
        %orig(vc, NO, ^{
            if (completion) completion();
            WCGSearchSheetRestyle(wv, nil, YES);
            if (!gWCGSearchSheetVC) gWCGSearchFocusHold = NO;
            if (!gWCGSearchFocusHold) WCGSearchFixCursor(wv);   // r18：有打开动画时在 openDone 里聚焦
        });
        return;
    }
    if (gWCGSearchIntercept && gWCGSearchInfoVC && (self == gWCGSearchInfoVC || self == gWCGSearchInfoVC.navigationController)) {
        gWCGSearchIntercept = NO;
        WCGDiagLog([NSString stringWithFormat:@"search present %@", NSStringFromClass([vc class])]);
        __weak UIViewController *wvc = vc;
        // 0.1-4l 第 1 项（方案 A）：群详情页是聊天页的隐藏子控制器：照微信原样（style 不动）不带动画弹出，没有截图；聊天页在下面活着。
        //   内容先透明（Restyle 的长出动画再淡入），弹完藏掉容器里微信自己的兄弟视图，面板从整块右胶囊长出来。不走 0.1-4j 系统 sheet。
        if (gWCGSearchEmbed && !vc.isBeingPresented) {
            gWCGSearchSheet = YES;
            WCGSearchFocusHoldStart(vc);
            WCGSearchEmbedPresenting(vc);
            @try { [vc loadViewIfNeeded]; vc.view.alpha = 0; } @catch (__unused NSException *e) {}
            %orig(vc, NO, ^{
                if (completion) completion();
                UIViewController *sv = wvc;
                if (!sv) return;
                UIView *under = nil;
                @try { under = WCGSearchEmbedPresented(sv); } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"search embed ok=0 why=presented-exc %@", e.name]); }
                @try { WCGSearchEmbedVisFix(sv); } @catch (__unused NSException *e) {}   // 0.1-4m 第 1 项：面板 / 搜索页路径上不藏
                WCGSearchSheetRestyle(sv, under, NO);
                @try { WCGSearchEmbedVisFix(sv); } @catch (__unused NSException *e) {}   // 0.1-4m：暗层 < 面板玻璃 < 搜索页
                WCGSearchEmbedVisArm(sv);   // 0.1-4m：0.3 s 核对，看不见 → 旧流程
                BOOL ok = gWCGSearchSheetVC == sv;
                if (!ok) { sv.view.alpha = 1; gWCGSearchFocusHold = NO; }
                WCGSearchEmbedOpenResult(ok, ok ? nil : @"restyle");
                if (!gWCGSearchFocusHold) WCGSearchFixCursor(sv);
            });
            gWCGSearchShown = YES;
            WCGSearchWatch(2000);
            return;
        }
        BOOL sheet = NO;
        if (WCGSearchPanelEnabled() && !vc.isBeingPresented) {
            if (@available(iOS 16.0, *)) sheet = YES;
        }
        gWCGSearchSheet = sheet;
        if (sheet) {
            // r9：照原样不带动画弹出，聊天页截图挪到面板下面垫着，再改成面板样子
            // r18：截图一直盖在窗口最上面（原生横向滑入看不到），Restyle 开始打开动画时才和暗层一起淡出；键盘等动画完
            WCGSearchFocusHoldStart(vc);
            // 0.1-4j 第 1 项：系统 sheet + 从 🔍 zoom（设不上 = 下面原来的面板）
            BOOL zoom = NO;
            @try { zoom = WCGSearchNativeZoomPrepare(vc); } @catch (__unused NSException *e) { zoom = NO; }
            if (zoom) {
                WCGSearchZoomPrelayout(vc);   // 0.1-4k 第 2 项：弹出前排好（不再先出一帧空 sheet）
                %orig(vc, YES, ^{
                    if (completion) completion();
                    WCGSearchSheetRestyleZoom(wvc);
                });
                @try {
                    id<UIViewControllerTransitionCoordinator> ztc = vc.transitionCoordinator;
                    if (ztc) [ztc animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> ctx) { UIViewController *z = wvc; if (z) WCGSearchSheetRestyleZoomEx(z, NO); } completion:nil];
                } @catch (__unused NSException *e) {}
                gWCGSearchShown = YES;
                WCGSearchWatch(2000);
                return;
            }
            %orig(vc, NO, ^{
                if (completion) completion();
                UIView *cover = gWCGSearchCover;
                WCGSearchSheetRestyle(wvc, cover, NO);
                if (!gWCGSearchSheetVC) { WCGSearchCoverRemove(); gWCGSearchFocusHold = NO; }
                if (!gWCGSearchFocusHold) WCGSearchFixCursor(wvc);
            });
            gWCGSearchShown = YES;
            WCGSearchWatch(2000);
            return;
        }
        void (^done)(void) = ^{
            if (completion) completion();
            WCGSearchFixCursor(wvc);
            WCGSearchCoverRemove();
        };
        // 0.0-7：不带动画弹出，点了立刻出来
        %orig(vc, NO, done);
        gWCGSearchShown = YES;
        WCGSearchWatch(2000);
        return;
    }
    // 0.1-2k 第 5 项：长按表情流程里的表情搜索页：不带动画弹，我们自己做升起 / 暗层淡入
    BOOL ownAnim = NO;
    @try { ownAnim = vc && WCGEmojiSheetWantsOwnAnim(self, vc, animated); } @catch (__unused NSException *e) { ownAnim = NO; }
    if (ownAnim) {
        WCGEmojiSheetPrepare(vc);
        __weak UIViewController *wov = vc;
        %orig(vc, NO, ^{
            if (completion) completion();
            UIViewController *sv = wov;
            if (sv) { @try { WCGEmojiSheetAnimIn(sv); } @catch (__unused NSException *e) { sv.view.alpha = 1; } }
        });
    } else
    %orig;
    if (vc && WCGHideAIEmojiEnabled()) { @try { WCGEmojiSearchVCSeen(vc); } @catch (__unused NSException *e) {} }   // 0.1-0：表情搜索页弹出（开关关着什么都不做）
    if (vc) { @try { WCGEmojiPresentSeen(self, vc); } @catch (__unused NSException *e) {} }   // 0.1-1：长按表情无感打开期间学搜索页的弹出方式（不在那段时间直接返回）
}
// r6：搜索页关掉时，把聊天页截图垫在搜索页下面，收起动画露出来的是聊天页而不是群详情页
- (void)dismissViewControllerAnimated:(BOOL)animated completion:(void (^)(void))completion {
    WCGGlassResetSoon(@"dismiss");   // 0.1-4h 第 6 项
    // 0.1-2k 第 5 项：我们接管弹出的表情搜索页：先自己往下收 + 淡出，再不带动画关
    @try {
        __weak UIViewController *wself = self;
        if (WCGEmojiSheetAnimOut(self, animated, ^(void (^restore)(void)) {
            UIViewController *ss = wself;
            if (!ss) { if (completion) completion(); return; }
            [ss dismissViewControllerAnimated:NO completion:^{ restore(); if (completion) completion(); }];
        })) return;
    } @catch (__unused NSException *e) {}
    UIViewController *nsv = gWCGSearchSheetVC;
    if (gWCGSearchSheetNative && nsv && nsv.view.superview && (self == nsv || self.presentedViewController == nsv)) {
        gWCGSearchSheetNative = NO;
        void (^nfin)(void) = ^{
            [self dismissViewControllerAnimated:NO completion:completion];
            WCGSearchSheetForget();
        };
        if (gWCGSearchPreClosed) { gWCGSearchPreClosed = NO; nfin(); }   // r22：收起动画已经播完
        else WCGSearchSheetSlideOut(nsv, nfin);
        return;
    }
    UIViewController *info = gWCGSearchInfoVC;
    // r3：点「取消」关搜索页：不带动画关掉，同一刻直接回聊天页，不再露出过渡页
    if (gWCGSearchShown && info && (self == info || self == info.navigationController || self == info.presentedViewController || WCGSearchEmbedOwnsDismiss(self))) {   // 0.1-4l：方案 A 时搜索页 / 它的 presenting 来关也算
        UIViewController *sv = gWCGSearchSheetVC;
        // 0.1-4j 第 1 项：系统 sheet：带动画关（系统缩回 🔍 替身），关完越过群详情回聊天页（聊天截图一直在 sheet 下面）
        if (gWCGSearchSheetZoom && sv && sv.view.window && !sv.isBeingDismissed) {
            UIViewController *pr = sv.presentingViewController;
            UINavigationController *pn = [pr isKindOfClass:[UINavigationController class]] ? (UINavigationController *)pr : pr.navigationController;
            if (!pn) pn = info.navigationController;
            __weak UINavigationController *wpn = pn;
            gWCGSearchShown = NO;
            gWCGSearchPreClosed = NO;
            WCGSearchSheetZoomWillDismiss(sv);
            __block BOOL landed = NO;
            void (^land)(void) = ^{
                if (landed) return;
                landed = YES;
                WCGSearchCloseToChatNav(wpn, @"search sheet zoom dismiss: back to chat");
            };
            static int zn = 0;
            if (zn++ < 10) WCGDiagLog([NSString stringWithFormat:@"search sheet zoom dismiss anim=%d", animated]);
            %orig(YES, ^{
                WCGSearchZoomSrcRemove();   // 0.1-4k 第 1 项：过渡一完就拿掉 🔍 替身
                if (completion) completion();
                land();
            });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (!landed) WCGDiagLog(@"search zoom close land fallback"); land(); });
            return;
        }
        if (gWCGSearchSheet && sv && sv.view.superview) {
            // r9：面板自己往下收，收完不带动画关掉，再越过群详情回聊天页（聊天页截图一直垫在下面）
            // r18：截图在 SlideOut 一开始就垫到暗层/面板正下面（WCGSearchCloseUnderlay），这里不再先盖到窗口最上面（会把收起动画整个挡住）
            // r22：动画播完（面板已经全透明）才把聊天截图盖到窗口最上面（不挡动画），无动画关搜索页，
            // 在关完的回调里 pop 到聊天页（0.6 秒兜底），截图再过两轮拿掉：中间看不到「聊天信息」页
            UIViewController *pr = sv.presentingViewController;
            UINavigationController *pn = [pr isKindOfClass:[UINavigationController class]] ? (UINavigationController *)pr : pr.navigationController;
            if (!pn) pn = info.navigationController;
            __weak UINavigationController *wpn = pn;
            void (^fin)(void) = ^{
                if (!gWCGSearchCover && gWCGSearchCoverImg) gWCGSearchCover = [[UIImageView alloc] initWithImage:gWCGSearchCoverImg];
                if (gWCGSearchCover) { UIWindow *w = info.view.window ?: sv.view.window; if (w) { [gWCGSearchCover.layer removeAllAnimations]; gWCGSearchCover.alpha = 1; gWCGSearchCover.hidden = NO; gWCGSearchCover.frame = w.bounds; [w addSubview:gWCGSearchCover]; } }
                __block BOOL landed = NO;
                void (^land)(void) = ^{
                    if (landed) return;
                    landed = YES;
                    WCGSearchCloseToChatNav(wpn, @"search sheet dismiss: back to chat");
                };
                [self dismissViewControllerAnimated:NO completion:^{
                    if (completion) completion();
                    land();
                }];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (!landed) WCGDiagLog(@"search close land fallback"); land(); });
            };
            gWCGSearchShown = NO;   // 防止上面再次进入本分支（r22：要在 fin 同步执行之前设，fin 里的无动画 dismiss 会再进这个 hook）
            if (gWCGSearchPreClosed) { gWCGSearchPreClosed = NO; fin(); }
            else WCGSearchSheetSlideOut(sv, fin);
            return;
        }
        if (gWCGSearchCover && !gWCGSearchCover.superview) {
            UIWindow *win = info.view.window;
            if (win) { gWCGSearchCover.frame = win.bounds; [win addSubview:gWCGSearchCover]; }
        }
        %orig(NO, completion);
        WCGSearchCloseToChat(@"search dismiss: direct back to chat");
        return;
    }
    if (gWCGSearchShown && info && gWCGSearchCover && !gWCGSearchCover.superview &&
        (self == info || self == info.navigationController || self == info.presentedViewController)) {
        @try {
            UIViewController *pvc = info.presentedViewController ?: info.navigationController.presentedViewController;
            UIWindow *win = info.view.window ?: pvc.view.window;
            UIView *top = pvc.view;
            while (top.superview && top.superview != win) top = top.superview;
            if (win) {
                gWCGSearchCover.frame = win.bounds;
                if (top.superview == win) [win insertSubview:gWCGSearchCover belowSubview:top];
                else [win addSubview:gWCGSearchCover];
                WCGDiagLog(@"search dismiss: cover in");
            }
        } @catch (__unused NSException *e) {}
    }
    %orig;
}
%end

// ---------- r24：主面板搜索结果列表在显示时同步排成玻璃行 ----------
// 原来只有 WCGSearchSheetKeep 每 0.25 秒一遍：行先以微信的白底出现，过一会儿才变玻璃；滚动 / 加载更多时新行和表格闪白。
// 改为：单元格进窗口 / 布局 / 重用时、表格 reloadData / insertRows / endUpdates / performBatchUpdates 之后马上做（同一个 WCGSearchRowsTableCell），
// 表格和单元格的 setBackgroundColor: 在主面板里一律写透明。0.25 秒那一遍留着兜底（日志 search result late restyle n=）。
char kWCGResTblKey, kWCGResPendKey, kWCGResDoneKey;
// insertRows / endUpdates / performBatchUpdates 之后：主面板结果表格记「有新行」并马上按 reload 排一遍（0.0-8 A8）
static void WCGResTableChanged(UITableView *tv) {
    @try { if (gWCGSearchSheetVC && WCGSearchResultTable(tv)) {
        objc_setAssociatedObject(tv, &kWCGResPendKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { WCGSearchResultTableKeep(tv, @"reload"); } @catch (__unused NSException *e) {}
    } } @catch (__unused NSException *e) {}
}

%hook UITableView
- (void)layoutSubviews {
    %orig;
    if (gWCGSearchNavSub) gWCGCardLayoutAt = CACurrentMediaTime();   // 0.0-8 B2
    @try { if (WCGNoSeparatorEnabled() && self.separatorStyle != UITableViewCellSeparatorStyleNone) self.separatorStyle = UITableViewCellSeparatorStyleNone; } @catch (__unused NSException *e) {}
    if (gWCGChatGlassTouchedN || WCGChatGlassEnabled()) { @try { WCGChatGlassTableTick(self); } @catch (__unused NSException *e) {} }
    if (WCGJumpLatestEnabled() || WCGAtMeEnabled() || WCGTopPillEnabled()) { @try { WCGJumpTableTick(self); } @catch (__unused NSException *e) {} }   // 0.1-2w：@我提示同一套   // 0.1-2u：回到最新消息按钮（滚动每帧；只管记过号的聊天页消息表格）
    if (WCGGlobalAvatarEnabled()) { @try { WCGMeTabAvatarTick(self); } @catch (__unused NSException *e) {} }   // 0.1-3a：「我」页头像圆角
    if (gWCGSegOneUsed) { @try { WCGSegOneTableTick(self); } @catch (__unused NSException *e) {} }   // 0.1-2x：长消息一整块玻璃
    // 0.1-2t：分段长消息表格级整条玻璃已删（每段 cell 自己一块），这里不再 Tick   // 0.1-0：聊天页液态玻璃：消息表格上下伸（只管记过号的表格）
    // r24：主面板结果列表：每次布局（新行就是这时加进来的）马上做
    if (gWCGSearchSheetVC && WCGSearchResultTable(self)) {
        @try {
            BOOL pend = [objc_getAssociatedObject(self, &kWCGResPendKey) boolValue];
            if (pend) objc_setAssociatedObject(self, &kWCGResPendKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            WCGSearchResultTableKeep(self, pend ? @"reload" : @"willDisplay");
        } @catch (__unused NSException *e) {}
    }
}
- (void)setBackgroundColor:(UIColor *)c {
    BOOL clear = NO;   // 0.0-8 A8
    @try { clear = gWCGSearchSheetVC && WCGSearchResultTable(self); } @catch (__unused NSException *e) {}
    if (clear) { %orig([UIColor clearColor]); return; }   // r24
    %orig;
}
- (void)reloadData {
    %orig;
    @try { if (gWCGSearchSheetVC && WCGSearchResultTable(self)) {   // r24：新单元格要到下一次布局才有，记下来
        objc_setAssociatedObject(self, &kWCGResPendKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { WCGSearchResultTableKeep(self, nil); } @catch (__unused NSException *e) {}
    } } @catch (__unused NSException *e) {}
}
- (void)insertRowsAtIndexPaths:(NSArray *)ips withRowAnimation:(UITableViewRowAnimation)a {
    %orig;
    WCGResTableChanged(self);   // 0.1-2n：三处一样的代码合成一个函数
}
- (void)endUpdates {
    %orig;
    WCGResTableChanged(self);   // 0.1-2n：三处一样的代码合成一个函数
}
- (void)performBatchUpdates:(void (^)(void))updates completion:(void (^)(BOOL))completion {
    %orig;
    WCGResTableChanged(self);   // 0.1-2n：三处一样的代码合成一个函数
}
%end

%hook UITableViewCell
- (void)layoutSubviews {
    %orig;
    if (gWCGSearchNavSub) gWCGCardLayoutAt = CACurrentMediaTime();   // 0.0-8 B2
    if (WCGNoSeparatorEnabled()) { @try { WCGHideHairlinesIn(self, 3); } @catch (__unused NSException *e) {} }
    if (gWCGSearchSheetVC || gWCGSearchNavSub) { @try { WCGSearchResultCellHook(self, @"willDisplay"); } @catch (__unused NSException *e) {} }   // r24
    if (WCGLeaveMonitorEnabled()) { @try { WCGLeaveTipCellApply(self); } @catch (__unused NSException *e) {} }   // 0.1-0：退群提示上色 + 点名字（开关关着不进）
}
- (void)didMoveToWindow {
    %orig;
    if (self.window && (gWCGSearchSheetVC || gWCGSearchNavSub)) { @try { WCGSearchResultCellHook(self, @"willDisplay"); } @catch (__unused NSException *e) {} }   // r24
}
- (void)prepareForReuse {
    %orig;
    if (gWCGSearchSheetVC || gWCGSearchNavSub) { @try { WCGSearchResultCellHook(self, @"reuse"); } @catch (__unused NSException *e) {} }   // r24
}
- (void)setBackgroundColor:(UIColor *)c {
    BOOL clear = NO;   // 0.0-8 A8
    @try {
        if (gWCGSearchSheetVC) {   // r24：主面板结果行一律透明（微信 cellForRow 里设的白底不出现）
            UITableView *tv = WCGCellTable(self);
            clear = tv && WCGSearchResultTable(tv);
        }
    } @catch (__unused NSException *e) {}
    if (clear) { %orig([UIColor clearColor]); return; }
    %orig;
}
%end

%hook UITableViewHeaderFooterView
- (void)layoutSubviews {
    %orig;
    if (WCGNoSeparatorEnabled()) { @try { WCGHideHairlinesIn(self, 3); } @catch (__unused NSException *e) {} }
    // r19：主面板 / 卡片页里的分组标题（「本周」）：微信重排后马上再清一次
    if (WCGSearchAnyPanelUp() && WCGSearchPanelEnabled() && WCGSearchViewInOurHost(self)) { @try { WCGSearchSectionHeaderClear(self); } @catch (__unused NSException *e) {} }   // 0.0-8：面板没开就不往上找
}
%end

%hook UISearchBar
- (void)layoutSubviews {
    %orig;
    // r19：主面板搜索栏重排后马上按胶囊重放输入框（不等下一帧）
    UIViewController *vc = gWCGSearchSheetVC;
    if (!vc || !vc.isViewLoaded || !vc.view.superview || ![self isDescendantOfView:vc.view]) return;
    @try { if (!WCGSearchPushedSub(vc) && !WCGSearchPushedSubOrCard(vc)) WCGSearchSheetFitRow(vc); } @catch (__unused NSException *e) {}
}
%end

%hook UISearchTextField
- (void)layoutSubviews {
    %orig;
    // r20：搜索栏的容器重排会把输入框放回原生位置，输入框自己布局时马上按胶囊再放一次（只在我们的主面板）
    UIViewController *vc = gWCGSearchSheetVC;
    if (!vc || gWCGSearchFitBusy || !vc.isViewLoaded || !vc.view.superview || ![self isDescendantOfView:vc.view]) return;
    @try { if (!WCGSearchPushedSub(vc) && !WCGSearchPushedSubOrCard(vc)) WCGSearchSheetFitRow(vc); } @catch (__unused NSException *e) {}
}
%end

%hook UITabBar
- (void)layoutSubviews {
    %orig;
    // r17：右滑返回用的底栏缓存图（最多 1 秒一次，排到下一轮再拍）
    @try { if (WCGEdgeBackEnabled() && !WCGEdgeBackNativeEnabled() && CACurrentMediaTime() - gWCGTabSnapAt >= 1.0) {   // r26：系统过渡时不用缓存图
        __weak UITabBar *wtb = self;
        dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGEdgeTabCache(wtb, NO); } @catch (__unused NSException *e) {} });
    } else if (gWCGTabSnapImg && (!WCGEdgeBackEnabled() || WCGEdgeBackNativeEnabled())) {
        gWCGTabSnapImg = nil;   // 0.0-8 B7：老路径的右边缘返回没开（关着或用系统过渡）就不留底栏缓存图
    } } @catch (__unused NSException *e) {}
    if (!WCGNoSeparatorEnabled()) return;
    @try {
        if (self.standardAppearance.shadowColor) {
            UITabBarAppearance *a = [self.standardAppearance copy]; a.shadowColor = [UIColor clearColor]; a.shadowImage = nil; self.standardAppearance = a;
        }
        WCGHideHairlinesIn(self, 3);
    } @catch (__unused NSException *e) {}
}
%end

// r17：切换 tab 后重拍底栏缓存图
static void WCGEdgeTabCacheSoon(UITabBarController *tbc) {
    if (!WCGEdgeBackEnabled() || WCGEdgeBackNativeEnabled()) return;
    __weak UITabBarController *wt = tbc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { WCGEdgeTabCache(wt.tabBar, YES); } @catch (__unused NSException *e) {}
    });
}
%hook UITabBarController
- (void)setSelectedIndex:(NSUInteger)i {
    %orig;
    @try { WCGEdgeTabCacheSoon(self); } @catch (__unused NSException *e) {}
}
- (void)setSelectedViewController:(UIViewController *)vc {
    %orig;
    @try { WCGEdgeTabCacheSoon(self); } @catch (__unused NSException *e) {}
}
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
    %orig;
    @try { WCGEdgeTabCacheSoon(self); } @catch (__unused NSException *e) {}
}
%end
