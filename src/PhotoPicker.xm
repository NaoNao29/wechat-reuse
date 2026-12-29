// WCGlow · PhotoPicker
// 0.1-4l 第 2 项：微信照片选择（MMImagePickerController「最近项目」）打开时停在中间、看不到最新的（最新在最下面）。
// 0.1-4m-a 第 2 项：0.1-4l 只在每进程第一次 viewDidAppear 后看 4 次、位置被挪过就停 → 还是不在最底。现在：
//   - 每次出现（viewWillAppear）、选择器里推进新页（相册 → 最近）都开一轮；
//   - 选择器 viewDidLayoutSubviews（出现前就有）、推进后立刻、之后每 0.1 秒：顶层页最大的竖向 UICollectionView（≥ 顶层页面积 40%），
//     layoutIfNeeded，不在最底就 setContentOffset 到最底（不带动画，公开 API）；微信自己挪了也再放回最底；
//   - 跟 1.5 秒，内容变高就再延 1.5 秒（最多 5 秒）；用户碰了（tracking / dragging / decelerating）立刻停；顶层页换了 / 选择器不在了也停。
//   诊断：每轮一行 `photo picker offset from= to= max= n= why=`（≤ 20）。

#import "WCG.h"

@interface MMImagePickerController : UINavigationController
@end

static char kWCGPPSessKey;
static int gPPLogN = 0;

static UICollectionView *WCGPPGrid(UIViewController *top) {
    UIView *root = top.isViewLoaded ? top.view : nil;
    if (!root) return nil;
    UICollectionView *best = nil; CGFloat bestA = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < 400) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UICollectionView class]] && !x.hidden && x.alpha > 0.01) {
            UICollectionViewLayout *l = ((UICollectionView *)x).collectionViewLayout;
            BOOL horiz = [l isKindOfClass:[UICollectionViewFlowLayout class]] && ((UICollectionViewFlowLayout *)l).scrollDirection == UICollectionViewScrollDirectionHorizontal;
            CGFloat a = x.bounds.size.width * x.bounds.size.height;
            if (!horiz && a > bestA) { bestA = a; best = (UICollectionView *)x; }
            continue;
        }
        [q addObjectsFromArray:x.subviews];
    }
    if (bestA <= 0 || bestA < root.bounds.size.width * root.bounds.size.height * 0.4) return nil;
    return best;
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
    WCGDiagLog([NSString stringWithFormat:@"photo picker offset from=%.0f to=%.0f max=%.0f n=%d why=%@", s[@"from"] ? [s[@"from"] doubleValue] : -1, s[@"to"] ? [s[@"to"] doubleValue] : -1,
        s[@"max"] ? [s[@"max"] doubleValue] : -1, [s[@"n"] intValue], why]);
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
    UICollectionView *cv = (UICollectionView *)gb.view;
    if (!cv || !cv.superview || ![cv isDescendantOfView:top.view]) { cv = WCGPPGrid(top); gb.view = cv; }
    if (!cv) {
        if (now > [s[@"deadline"] doubleValue]) { WCGPPEnd(nav, s, @"nogrid"); return NO; }
        return YES;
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
