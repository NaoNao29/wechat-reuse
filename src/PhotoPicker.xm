// WCGlow · PhotoPicker
// 0.1-4l 第 2 项：微信照片选择（MMImagePickerController「最近项目」）打开时停在中间、看不到最新的（最新在最下面）。
// 0.1-4m-a 第 2 项：0.1-4l 只在每进程第一次 viewDidAppear 后看 4 次、位置被挪过就停 → 还是不在最底。现在：
//   - 每次出现（viewWillAppear）、选择器里推进新页（相册 → 最近）都开一轮；
//   - 选择器 viewDidLayoutSubviews（出现前就有）、推进后立刻、之后每 0.1 秒：顶层页最大的竖向 UICollectionView（≥ 顶层页面积 40%），
//     layoutIfNeeded，不在最底就 setContentOffset 到最底（不带动画，公开 API）；微信自己挪了也再放回最底；
//   - 跟 1.5 秒，内容变高就再延 1.5 秒（最多 5 秒）；用户碰了（tracking / dragging / decelerating）立刻停；顶层页换了 / 选择器不在了也停。
//   诊断：每轮一行 `photo picker offset from= to= max= n= why= grid=`（≤ 20）。
// 0.1-4m-b 第 5 项：找格子改成选择器整棵树（子控制器 / 弹出的控制器 / 窗口）里最大的竖向 UICollectionView / UITableView（≥ 窗口 30%），找不到继续找满 3 秒；
//   nogrid 时一次 `photo picker tree top= kids= pres= views=<cls:WxH，≤ 8>`。

#import "WCG.h"

@interface MMImagePickerController : UINavigationController
@end

static char kWCGPPSessKey;
static int gPPLogN = 0;

// 0.1-4m-b 第 5 项：设备诊断两次打开都是 `photo picker offset ... why=nogrid`：只在顶层页里找 UICollectionView 且要 ≥ 顶层页 40% 找不到。
//   现在：选择器自己的 view（含所有子控制器）→ 它弹出的控制器 view → 窗口（跳过弹出它的聊天页那棵）依次找，
//   最大的竖向滚动 UICollectionView / UITableView（看得见、面积 ≥ 窗口 30%），不进滚动视图里面（格子）。找不到就在跟的时间里继续每 0.1 秒找。
static BOOL WCGPPVertical(UIScrollView *x) {
    if ([x isKindOfClass:[UITableView class]]) return YES;
    UICollectionViewLayout *l = ((UICollectionView *)x).collectionViewLayout;
    if ([l isKindOfClass:[UICollectionViewFlowLayout class]]) return ((UICollectionViewFlowLayout *)l).scrollDirection != UICollectionViewScrollDirectionHorizontal;
    CGSize cs = x.contentSize, bs = x.bounds.size;   // 其他布局（compositional 等）：只横着能滚的不算
    return !(cs.width > bs.width + 1 && cs.height <= bs.height + 1);
}
static BOOL WCGPPShown(UIView *x) {
    for (UIView *v = x; v; v = v.superview) if (v.hidden || v.alpha <= 0.01) return NO;
    return x.window != nil;
}
static UIScrollView *WCGPPScan(UIView *root, UIView *skip, CGFloat minA, NSMutableArray *seen) {
    if (!root) return nil;
    UIScrollView *best = nil; CGFloat bestA = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < 3000) {
        UIView *x = q[i++];
        if (skip && x == skip) continue;
        if ([x isKindOfClass:[UIScrollView class]]) {
            CGRect wr = x.window && x.superview ? [x.superview convertRect:x.frame toView:nil] : x.bounds;
            CGFloat a = wr.size.width * wr.size.height;
            if (seen && seen.count < 40) [seen addObject:@[x, @(a)]];
            if (([x isKindOfClass:[UICollectionView class]] || [x isKindOfClass:[UITableView class]]) && a > bestA && a >= minA && WCGPPShown(x) && WCGPPVertical((UIScrollView *)x)) { bestA = a; best = (UIScrollView *)x; }
            if ([x isKindOfClass:[UICollectionView class]] || [x isKindOfClass:[UITableView class]]) continue;   // 格子里不找
        }
        [q addObjectsFromArray:x.subviews];
    }
    return best;
}
static UIScrollView *WCGPPGrid(UINavigationController *nav, NSMutableArray *seen) {
    UIView *nv = nav.isViewLoaded ? nav.view : nil;
    UIWindow *w = nv.window;
    if (!nv || !w) return nil;
    CGFloat minA = w.bounds.size.width * w.bounds.size.height * 0.3;
    UIScrollView *g = WCGPPScan(nv, nil, minA, seen);
    if (g) return g;
    UIViewController *pv = nav.presentedViewController;
    if (pv.isViewLoaded) { g = WCGPPScan(pv.view, nil, minA, seen); if (g) return g; }
    UIViewController *ping = nav.presentingViewController;
    UIView *skip = ping.isViewLoaded && ping.view != nv && ![nv isDescendantOfView:ping.view] ? ping.view : nil;   // 聊天页那棵不算
    return WCGPPScan(w, skip, minA, nil);
}
static void WCGPPTreeDump(UINavigationController *nav) {
    static int n = 0;
    if (n >= 2) return;
    n++;
    NSMutableArray *seen = [NSMutableArray array];
    @try { WCGPPGrid(nav, seen); } @catch (__unused NSException *e) {}
    [seen sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[1] compare:a[1]]; }];
    NSMutableArray *parts = [NSMutableArray array];
    for (NSArray *e in seen) {
        if (parts.count >= 8) break;
        UIView *x = e[0];
        [parts addObject:[NSString stringWithFormat:@"%@:%.0fx%.0f%@", NSStringFromClass(object_getClass(x)), x.bounds.size.width, x.bounds.size.height, WCGPPShown(x) ? @"" : @"(h)"]];
    }
    UIViewController *top = nav.topViewController;
    NSMutableArray *kids = [NSMutableArray array];
    for (UIViewController *c in top.childViewControllers) { if (kids.count >= 4) break; [kids addObject:NSStringFromClass(object_getClass(c))]; }
    WCGDiagLog([NSString stringWithFormat:@"photo picker tree top=%@ kids=%@ pres=%@ views=%@", top ? NSStringFromClass(object_getClass(top)) : @"-", kids.count ? [kids componentsJoinedByString:@","] : @"-",
        nav.presentedViewController ? NSStringFromClass(object_getClass(nav.presentedViewController)) : @"-", parts.count ? [parts componentsJoinedByString:@" "] : @"none"]);
}
static CGFloat WCGPPMaxY(UIScrollView *sv) {
    UIEdgeInsets in = sv.adjustedContentInset;
    return MAX(-in.top, sv.contentSize.height + in.bottom - sv.bounds.size.height);
}
static void WCGPPEnd(UINavigationController *nav, NSMutableDictionary *s, NSString *why) {
    if (!s || [s[@"done"] boolValue]) return;
    s[@"done"] = @YES;
    if (objc_getAssociatedObject(nav, &kWCGPPSessKey) == s) objc_setAssociatedObject(nav, &kWCGPPSessKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gPPLogN >= 20) return;
    gPPLogN++;
    WCGDiagLog([NSString stringWithFormat:@"photo picker offset from=%.0f to=%.0f max=%.0f n=%d why=%@ grid=%@", s[@"from"] ? [s[@"from"] doubleValue] : -1, s[@"to"] ? [s[@"to"] doubleValue] : -1,
        s[@"max"] ? [s[@"max"] doubleValue] : -1, [s[@"n"] intValue], why, s[@"gcls"] ?: @"-"]);
}
// 放到最底（会话还活着就做）；返回 NO = 会话结束
static BOOL WCGPPApply(UINavigationController *nav) {
    NSMutableDictionary *s = nav ? objc_getAssociatedObject(nav, &kWCGPPSessKey) : nil;
    if (!s || [s[@"done"] boolValue]) return NO;
    UIViewController *top = nav.topViewController;
    WCGWeakBox *tb = s[@"top"];
    if (!top || (tb.view && tb.view != top.view)) { WCGPPEnd(nav, s, @"topchanged"); return NO; }
    if (!tb.view && top.isViewLoaded) tb.view = top.view;
    CFTimeInterval now = CACurrentMediaTime();
    WCGWeakBox *gb = s[@"grid"];
    UIScrollView *cv = (UIScrollView *)gb.view;
    if (!cv || !cv.window || !WCGPPShown(cv)) { cv = WCGPPGrid(nav, nil); gb.view = cv; }
    if (!cv) {   // 0.1-4m-b 第 5 项：没找到也继续找到跟的时间（最少 3 秒）结束
        if (now > MAX([s[@"deadline"] doubleValue], [s[@"start"] doubleValue] + 3.0)) { WCGPPTreeDump(nav); WCGPPEnd(nav, s, @"nogrid"); return NO; }
        return YES;
    }
    if (!s[@"gcls"]) {   // 第一次找到：从现在起至少再跟 1.5 秒
        s[@"gcls"] = NSStringFromClass(object_getClass(cv));
        s[@"deadline"] = @(MIN([s[@"start"] doubleValue] + 5.0, MAX([s[@"deadline"] doubleValue], now + 1.5)));
    }
    if (cv.isTracking || cv.isDragging || cv.isDecelerating) { WCGPPEnd(nav, s, @"touch"); return NO; }
    [cv layoutIfNeeded];
    CGFloat h = cv.contentSize.height;
    if (h > [s[@"h"] doubleValue] + 1) {
        if (s[@"h"]) s[@"deadline"] = @(MIN([s[@"start"] doubleValue] + 5.0, MAX([s[@"deadline"] doubleValue], now + 1.5)));
        s[@"h"] = @(h);
    }
    CGFloat y = cv.contentOffset.y, maxY = WCGPPMaxY(cv);
    if (!s[@"from"]) s[@"from"] = @(y);
    s[@"max"] = @(maxY);
    if (h > cv.bounds.size.height && fabs(y - maxY) > 2) {
        [cv setContentOffset:CGPointMake(cv.contentOffset.x, maxY) animated:NO];
        s[@"to"] = @(maxY);
        s[@"n"] = @([s[@"n"] intValue] + 1);
    } else if (!s[@"to"]) s[@"to"] = @(y);
    if (now > [s[@"deadline"] doubleValue]) { WCGPPEnd(nav, s, @"timeout"); return NO; }
    return YES;
}
static void WCGPPTick(__weak UINavigationController *wnav, NSMutableDictionary *s) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UINavigationController *nav = wnav;
        if ([s[@"done"] boolValue]) return;
        if (!nav || objc_getAssociatedObject(nav, &kWCGPPSessKey) != s) { if (!nav) { s[@"done"] = @YES; } return; }
        BOOL go = NO;
        @try { go = WCGPPApply(nav); } @catch (__unused NSException *e) { go = NO; }
        if (go) WCGPPTick(wnav, s);
    });
}
static void WCGPPStart(UINavigationController *nav) {
    NSMutableDictionary *old = objc_getAssociatedObject(nav, &kWCGPPSessKey);
    if (old) WCGPPEnd(nav, old, @"restart");
    CFTimeInterval now = CACurrentMediaTime();
    NSMutableDictionary *s = [@{ @"start": @(now), @"deadline": @(now + 1.5), @"grid": [WCGWeakBox new], @"top": [WCGWeakBox new] } mutableCopy];
    objc_setAssociatedObject(nav, &kWCGPPSessKey, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (WCGPPApply(nav)) WCGPPTick(nav, s);
}

%hook MMImagePickerController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    @try {   // 每次弹出都开一轮；盖在上面的全屏页关掉回来（不是新弹出）不动用户的位置
        static char kSeen;
        BOOL fresh = self.isBeingPresented || self.isMovingToParentViewController || !objc_getAssociatedObject(self, &kSeen);
        objc_setAssociatedObject(self, &kSeen, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (fresh && !self.isBeingDismissed) WCGPPStart(self);
    } @catch (__unused NSException *e) {}
}
- (void)viewDidLayoutSubviews {
    %orig;
    @try { WCGPPApply(self); } @catch (__unused NSException *e) {}
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { WCGPPApply(self); } @catch (__unused NSException *e) {}
}
- (void)pushViewController:(UIViewController *)vc animated:(BOOL)animated {
    %orig;
    @try {
        if (self.view.window && self.topViewController == vc) {
            if (vc.isViewLoaded) [vc.view layoutIfNeeded];
            WCGPPStart(self);
        }
    } @catch (__unused NSException *e) {}
}
%end
