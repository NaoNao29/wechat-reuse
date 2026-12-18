// WeChatReuse · EdgeBack
// 右边缘左滑返回（ReuseEdgeBackHelper、底栏缓存图、UINavigationController viewDidLoad / viewDidAppear:）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// 标题栏：把「人数(21)」小字按主标题（备注名/群名）那行的中线垂直对齐；免打扰铃铛隐藏（r7）。
// 微信有时让它们贴着标题顶或底，看着没对齐。只动小字标签和小图标，不碰主标题和大容器。

// 群详情「查找聊天内容」拦截：只在点了我们的搜索按钮那一下生效
// r5：右边缘跟手返回要用到「上一页」的样子。进新页面那一刻上一页还在屏幕上，先拍一张存在新页面身上。
char kReuseEdgePrevSnapKey;
char kReuseEdgeTabSnapKey;
// r17：全局缓存一张底栏静态图（最多 1 秒拍一次，切换 tab 时立刻重拍）。右滑返回时垫在上一页截图上、pop 后盖在底栏位置。
UIImage *gReuseTabSnapImg = nil;
static CGRect gReuseTabSnapFrame;
CFTimeInterval gReuseTabSnapAt = 0;
static char kReuseEdgeTabOvStartKey;
BOOL ReuseEdgeTabShowing(UITabBar *tb) {
    if (!tb || !tb.window || tb.hidden || tb.alpha < 0.99) return NO;
    CALayer *pl = tb.layer.presentationLayer ?: tb.layer;
    if (pl.opacity < 0.99 || tb.layer.animationKeys.count) return NO;
    CGRect fr = [tb convertRect:tb.bounds toView:nil];
    return fr.size.height > 1 && fr.origin.y < tb.window.bounds.size.height - 1;
}
void ReuseEdgeTabCache(UITabBar *tb, BOOL force) {
    if (!ReuseEdgeBackEnabled()) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (!force && now - gReuseTabSnapAt < 1.0) return;
    if (!ReuseEdgeTabShowing(tb)) return;
    gReuseTabSnapAt = now;
    UIImageView *iv = ReuseStaticSnapshot(tb, nil);
    if (iv.image) { gReuseTabSnapImg = iv.image; gReuseTabSnapFrame = [tb convertRect:tb.bounds toView:nil]; }
}
UIImageView *ReuseEdgeTabCachedView(void) {
    if (!gReuseTabSnapImg || CGRectIsEmpty(gReuseTabSnapFrame)) return nil;
    UIImageView *iv = [[UIImageView alloc] initWithImage:gReuseTabSnapImg];
    iv.frame = gReuseTabSnapFrame;
    iv.userInteractionEnabled = NO;
    return iv;
}
static void ReuseEdgeTabOverlayWatch(UIView *ov, UITabBarController *tbc, int n, int minTicks) {
    if (!ov.superview) return;
    NSNumber *t0 = objc_getAssociatedObject(ov, &kReuseEdgeTabOvStartKey);
    if (!t0) { t0 = @(CACurrentMediaTime()); objc_setAssociatedObject(ov, &kReuseEdgeTabOvStartKey, t0, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    CFTimeInterval held = CACurrentMediaTime() - t0.doubleValue;
    UITabBar *tb = tbc.tabBar;
    CALayer *pl = tb.layer.presentationLayer ?: tb.layer;
    // r17：真底栏的显示层不透明度 ≥ 0.99、没有动画、并且已经盖了 ≥ 0.25 秒才拿掉
    BOOL ready = tb && !tb.hidden && tb.alpha > 0.99 && pl.opacity >= 0.99 && tb.layer.animationKeys.count == 0 && tb.window &&
                 fabs([tb convertRect:tb.bounds toView:nil].origin.y - ov.frame.origin.y) < 1;
    if (ready) for (UIView *sv in tb.subviews) {
        CALayer *sp = sv.layer.presentationLayer ?: sv.layer;
        if (!sv.hidden && (sp.opacity < 0.99 || sv.layer.animationKeys.count)) { ready = NO; break; }
    }
    if (ready && held < 0.25) ready = NO;
    if ((ready && minTicks <= 0) || n <= 0) {
        ReuseDiagLog([NSString stringWithFormat:@"edge tab overlay held=%.2f ready=%d left=%d", held, ready, n]);
        if (ready) ReuseEdgeTabCache(tb, YES);
        ReuseDiagLog([NSString stringWithFormat:@"edge back tab overlay off ready=%d", ready]);
        [UIView animateWithDuration:0.08 animations:^{ ov.alpha = 0; } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
        return;
    }
    __weak UIView *wo = ov; __weak UITabBarController *wt = tbc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseEdgeTabOverlayWatch(wo, wt, n - 1, minTicks - 1); });
}

// ---------- 0.0-7：右边缘左滑返回 ----------
// r26：开关「边缘返回用系统过渡」（默认关）：聊天页 → 微信首页这类普通返回不再用我们自己的 transform 跟手（底栏晚出现修了很多轮）。
// 改为自己的 UIScreenEdgePanGestureRecognizer 子类（ReuseMirrorEdgePan）加上导航 interactivePopGestureRecognizer.delegate 的
// handleNavigationTransition:（_UINavigationInteractiveTransition 的老办法，先 respondsToSelector），由 UIKit 原生的跟手 pop 驱动，底栏也是原生处理；
// 子类的 translationInView: / velocityInView: 把 x 取反，用户原来的手势方向（右边缘往左）对上原生过渡。
// 只在 viewControllers.count > 1、没有过渡在跑时开始，原来的跳过规则（输入栏上的触摸、消息左右滑、面板开着 / 卡片子页）照旧。
// handleNavigationTransition: 拿不到才退回老的 transform 跟手（老代码保留）。
@interface ReuseMirrorEdgePan : UIScreenEdgePanGestureRecognizer
@property (nonatomic, assign) BOOL mirror;
- (CGPoint)reuseRawTranslationInView:(UIView *)v;
- (CGPoint)reuseRawVelocityInView:(UIView *)v;
@end
@implementation ReuseMirrorEdgePan
// 只在手势已经开始后取反（还在识别阶段时系统自己读到的是原始方向，右边缘判定不受影响）
- (CGPoint)translationInView:(UIView *)v { CGPoint p = [super translationInView:v]; if (self.mirror && self.state != UIGestureRecognizerStatePossible) p.x = -p.x; return p; }
- (CGPoint)velocityInView:(UIView *)v { CGPoint p = [super velocityInView:v]; if (self.mirror && self.state != UIGestureRecognizerStatePossible) p.x = -p.x; return p; }
- (CGPoint)reuseRawTranslationInView:(UIView *)v { return [super translationInView:v]; }
- (CGPoint)reuseRawVelocityInView:(UIView *)v { return [super velocityInView:v]; }
@end
static int gReuseEdgeNativeLogN = 0;
static BOOL ReuseEdgeIsNative(UIGestureRecognizer *g) { return [g isKindOfClass:[ReuseMirrorEdgePan class]] && ((ReuseMirrorEdgePan *)g).mirror; }
@interface ReuseEdgeBackHelper : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onEdge:(UIScreenEdgePanGestureRecognizer *)g;
@end
@implementation ReuseEdgeBackHelper
+ (instancetype)shared { static ReuseEdgeBackHelper *h; static dispatch_once_t o; dispatch_once(&o, ^{ h = [ReuseEdgeBackHelper new]; }); return h; }
static UINavigationController *ReuseNavOfView(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:[UINavigationController class]]) return (UINavigationController *)r;
    return nil;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (!ReuseEdgeBackEnabled()) return NO;
    UINavigationController *nav = ReuseNavOfView(g.view);
    if (!nav || nav.presentedViewController) return NO;   // 上面还盖着弹出页，交给那一层
    if (ReuseSearchNavSubEdge(nav)) return NO;   // r14：卡片子页里右滑 = 回面板
    if (ReuseEdgeIsNative(g)) {   // r26：系统过渡只在能 pop、没有过渡在跑时开始；presented 的单页导航照旧按距离关
        BOOL busy = nav.transitionCoordinator != nil;
        BOOL okN = (nav.viewControllers.count > 1 && !busy) || (nav.viewControllers.count <= 1 && nav.presentingViewController != nil);
        if (gReuseEdgeNativeLogN < 20) { gReuseEdgeNativeLogN++; ReuseDiagLog([NSString stringWithFormat:@"edge back native ok=%d mirrored=1 depth=%lu busy=%d", okN, (unsigned long)nav.viewControllers.count, busy]); }
        return okN;
    }
    BOOL ok = nav.viewControllers.count > 1 || nav.presentingViewController != nil;
    ReuseDiagLog([NSString stringWithFormat:@"edge back begin ok=%d depth=%lu", ok, (unsigned long)nav.viewControllers.count]);
    return ok;
}
// r21：手指落在聊天输入栏（MMInputToolView，含右下角「+」）上时右边缘返回不接这次触摸，「+」长按 / 左滑交给输入栏
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    if (![g isKindOfClass:[UIScreenEdgePanGestureRecognizer class]]) return YES;
    Class tc = NSClassFromString(@"MMInputToolView");
    if (!tc) return YES;
    for (UIView *x = touch.view; x; x = x.superview) {
        if ([x isKindOfClass:tc]) {
            static int nSkip = 0;
            if (nSkip < 5) { nSkip++; ReuseDiagLog(@"edge back skip: touch on input bar"); }
            // r27：输入栏里前 10 次触摸：实际命中的视图（看触摸是落在「+」/ 输入框上，还是被别的视图接走）
            static int nTouch = 0;
            if (nTouch < 10 && touch.phase == UITouchPhaseBegan) {
                nTouch++;
                UIView *tv = touch.view;
                UIWindow *w = tv.window;
                ReuseDiagLog([NSString stringWithFormat:@"input touch view=%@(%p) frame=%@ tool=%p plusMarked=%d", ReuseShortCls(tv), (__bridge void *)tv,
                    w ? NSStringFromCGRect([tv convertRect:tv.bounds toView:w]) : NSStringFromCGRect(tv.frame), (__bridge void *)x, objc_getAssociatedObject(tv, &kReusePlusR21MarkKey) ? 1 : 0]);
            }
            return NO;
        }
    }
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o {
    return [o.view isKindOfClass:[UIScrollView class]] || [o isKindOfClass:[UIPanGestureRecognizer class]];
}
// r6：跟手返回。直接移动真实页面（nav.view，GPU 合成，不再现拍截图），按屏幕圆角裁切；
// 底下垫「上一页」截图（进页面时拍的），带一点视差和变暗；阴影单独一层、固定路径。
// 松手过线：弹簧动画滑走后才无动画 pop；没过线：弹回，导航栈从头到尾没动。
static UIView *gReuseEdgePrev = nil, *gReuseEdgeDim = nil, *gReuseEdgeShadow = nil, *gReuseEdgeBacking = nil;
static CACornerMask gReuseEdgeOldCorners = 0;
// r10 根因：页面本身(nav.view)是用 transform 平移的，但它的父容器(底栏控制器)是按 frame 摆放它的。
// 平移还没复位时一旦触发布局（pop、底栏显隐、r7 起主动 layoutIfNeeded），UIKit 会把平移量折算进 frame，
// transform 复位后页面就停在偏移的位置：回首页整页移出屏幕只剩底栏(空白)，弹回时偏几点露出左侧白边。
// 修法：开始时记下原 frame；结束时先复位 transform 并把 frame 放回原位，再 pop / 布局；之后再校正一次。
static CGRect gReuseEdgeOrigFrame;
static __weak UINavigationController *gReuseEdgeNav = nil;
static BOOL gReuseEdgeLive = NO;
static CGFloat gReuseEdgeOldRadius = 0;
static BOOL gReuseEdgeOldMask = NO;
CGFloat ReuseDisplayCornerRadius(void) {
    static CGFloat r = -1;
    if (r < 0) {
        r = 44;
        @try { id v = [[UIScreen mainScreen] valueForKey:@"_displayCornerRadius"]; if ([v respondsToSelector:@selector(doubleValue)] && [v doubleValue] > 0) r = [v doubleValue]; } @catch (__unused NSException *e) {}
    }
    return r;
}
static void ReuseEdgeApply(UINavigationController *nav, CGFloat x) {
    CGFloat w = nav.view.bounds.size.width;
    CGFloat p = w > 0 ? MIN(1, MAX(0, -x / w)) : 0;
    nav.view.transform = CGAffineTransformMakeTranslation(x, 0);
    gReuseEdgeShadow.transform = CGAffineTransformMakeTranslation(x, 0);
    gReuseEdgePrev.transform = CGAffineTransformMakeTranslation(w * 0.3 * (1 - p), 0);
    gReuseEdgeDim.alpha = 0.12 * (1 - p);
}
static void ReuseEdgeResetFrame(UINavigationController *nav) {
    if (!nav.view) return;
    nav.view.transform = CGAffineTransformIdentity;
    UIView *sup = nav.view.superview;
    CGRect want = CGRectIsEmpty(gReuseEdgeOrigFrame) ? (sup ? sup.bounds : nav.view.frame) : gReuseEdgeOrigFrame;
    if (!CGRectEqualToRect(nav.view.frame, want)) {
        ReuseDiagLog([NSString stringWithFormat:@"edge back fix frame %@ -> %@", NSStringFromCGRect(nav.view.frame), NSStringFromCGRect(want)]);
        nav.view.frame = want;
    }
}
static void ReuseEdgeCleanup(UINavigationController *nav) {
    if (nav) {
        ReuseEdgeResetFrame(nav);
        nav.view.layer.cornerRadius = gReuseEdgeOldRadius;
        nav.view.layer.masksToBounds = gReuseEdgeOldMask;
        nav.view.layer.maskedCorners = gReuseEdgeOldCorners;
    }
    [gReuseEdgeBacking removeFromSuperview]; gReuseEdgeBacking = nil;
    [gReuseEdgeShadow removeFromSuperview]; gReuseEdgeShadow = nil;
    [gReuseEdgeDim removeFromSuperview]; gReuseEdgeDim = nil;
    if (gReuseEdgePrev) { [gReuseEdgePrev removeFromSuperview]; gReuseEdgePrev.transform = CGAffineTransformIdentity; }
    gReuseEdgePrev = nil;
    gReuseEdgeLive = NO;
}
- (void)onEdge:(UIScreenEdgePanGestureRecognizer *)g {
    UIGestureRecognizerState st = g.state;
    UIView *ref = g.view.window ?: g.view;   // 页面本身在动，手指位移按窗口坐标算
    BOOL native = ReuseEdgeIsNative(g);
    CGFloat tx = native ? [(ReuseMirrorEdgePan *)g reuseRawTranslationInView:ref].x : [g translationInView:ref].x;   // r26：系统过渡时自己读原始方向
    CGFloat vx = native ? [(ReuseMirrorEdgePan *)g reuseRawVelocityInView:ref].x : [g velocityInView:ref].x;
    if (native) {
        // r26：跟手、提交 / 取消、底栏全交给 UIKit（handleNavigationTransition:）。这里只管轻震、日志，以及 presented 单页导航的按距离关闭
        UINavigationController *nn = ReuseNavOfView(g.view);
        if (st == UIGestureRecognizerStateBegan) {
            UIImpactFeedbackGenerator *fb = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [fb impactOccurred];
            ReuseDiagLog([NSString stringWithFormat:@"edge back native begin depth=%lu mirrored=1", (unsigned long)nn.viewControllers.count]);
            return;
        }
        if (st != UIGestureRecognizerStateEnded && st != UIGestureRecognizerStateCancelled && st != UIGestureRecognizerStateFailed) return;
        CGFloat w0 = ref.bounds.size.width > 0 ? ref.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
        BOOL commitN = st == UIGestureRecognizerStateEnded && (MAX(0, -tx) / w0 > 0.25 || vx < -300) && vx < 300;
        ReuseDiagLog([NSString stringWithFormat:@"edge back native end commit=%d p=%.2f v=%.0f", commitN, MAX(0, -tx) / w0, vx]);
        if (commitN && nn && nn.viewControllers.count <= 1 && nn.presentingViewController) { ReuseDiagLog(@"edge back dismiss"); [nn dismissViewControllerAnimated:YES completion:nil]; }
        return;
    }
    if (st == UIGestureRecognizerStateBegan) {
        UIImpactFeedbackGenerator *fb = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [fb impactOccurred];
        if (gReuseEdgeLive) ReuseEdgeCleanup(gReuseEdgeNav);
        UINavigationController *nav = ReuseNavOfView(g.view);
        gReuseEdgeNav = nav;
        if (!nav || nav.viewControllers.count < 2) return;   // 弹出页：松手时按距离关闭
        UIView *prev = objc_getAssociatedObject(nav.topViewController, &kReuseEdgePrevSnapKey);
        UIView *host = nav.view.superview;
        if (!prev || !host) { ReuseDiagLog(@"edge back no snapshot, fallback"); return; }
        nav.view.transform = CGAffineTransformIdentity;
        CGRect fr = nav.view.frame;
        if (nav.view.superview && fabs(fr.origin.x) > 0.5 && CGSizeEqualToSize(fr.size, nav.view.superview.bounds.size)) fr.origin = CGPointZero;   // 之前残留的偏移顺手修掉
        nav.view.frame = fr;
        gReuseEdgeOrigFrame = fr;
        CGFloat R = ReuseDisplayCornerRadius();
        [prev removeFromSuperview];
        prev.transform = CGAffineTransformIdentity;
        prev.frame = fr;
        // r9：上一页下面垫一层深色底，任何缝隙都不会露出白色
        UIView *bk = [[UIView alloc] initWithFrame:fr];
        bk.backgroundColor = [UIColor blackColor];
        bk.userInteractionEnabled = NO;
        [host insertSubview:bk belowSubview:nav.view];
        gReuseEdgeBacking = bk;
        [host insertSubview:prev belowSubview:nav.view];
        // r17：上一页要显示底栏：把底栏静态图垫在截图上（截图里的底栏可能是空的/半透明的）
        [[prev viewWithTag:kReuseTagEdgeTabUnderlay] removeFromSuperview];
        UITabBarController *utbc = nav.tabBarController;
        UIViewController *dest = nav.viewControllers.count >= 2 ? nav.viewControllers[nav.viewControllers.count - 2] : nil;
        if (utbc && dest && !dest.hidesBottomBarWhenPushed) {
            UIImageView *pushed = objc_getAssociatedObject(nav.topViewController, &kReuseEdgeTabSnapKey);
            UIImageView *uv = pushed.image ? [[UIImageView alloc] initWithImage:pushed.image] : ReuseEdgeTabCachedView();
            NSString *src = pushed.image ? @"push" : (uv ? @"cache" : @"none");
            if (uv) {
                CGRect wr = pushed.image ? pushed.frame : gReuseTabSnapFrame;
                uv.frame = [prev convertRect:wr fromView:nil];
                uv.tag = kReuseTagEdgeTabUnderlay;
                uv.userInteractionEnabled = NO;
                [prev addSubview:uv];
            }
            ReuseDiagLog([NSString stringWithFormat:@"edge tab snap src=%@ underlay", src]);
        }
        UIView *dim = [[UIView alloc] initWithFrame:prev.bounds];
        dim.backgroundColor = [UIColor blackColor];
        dim.userInteractionEnabled = NO;
        [prev addSubview:dim];
        UIView *sh = [[UIView alloc] initWithFrame:fr];
        sh.userInteractionEnabled = NO;
        sh.backgroundColor = [UIColor clearColor];
        sh.layer.shadowColor = [UIColor blackColor].CGColor;
        sh.layer.shadowOpacity = 0.22;
        sh.layer.shadowRadius = 12;
        sh.layer.shadowOffset = CGSizeZero;
        sh.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:sh.bounds cornerRadius:R].CGPath;
        sh.layer.shouldRasterize = YES;
        sh.layer.rasterizationScale = [UIScreen mainScreen].scale;
        [host insertSubview:sh belowSubview:nav.view];
        gReuseEdgeOldRadius = nav.view.layer.cornerRadius;
        gReuseEdgeOldMask = nav.view.layer.masksToBounds;
        gReuseEdgeOldCorners = nav.view.layer.maskedCorners;
        nav.view.layer.cornerRadius = R;
        nav.view.layer.maskedCorners = kCALayerMaxXMinYCorner | kCALayerMaxXMaxYCorner;   // r9：只圆右边（滑出去那侧），左边直角，不再露白缝
        nav.view.layer.cornerCurve = kCACornerCurveContinuous;
        nav.view.layer.masksToBounds = YES;
        gReuseEdgePrev = prev; gReuseEdgeDim = dim; gReuseEdgeShadow = sh;
        gReuseEdgeLive = YES;
        ReuseEdgeApply(nav, MIN(0, tx));
        ReuseDiagLog(@"edge back interactive begin");
        return;
    }
    UINavigationController *nav = gReuseEdgeNav;
    if (st == UIGestureRecognizerStateChanged) {
        if (gReuseEdgeLive && nav) ReuseEdgeApply(nav, MIN(0, tx));
        return;
    }
    if (st != UIGestureRecognizerStateEnded && st != UIGestureRecognizerStateCancelled && st != UIGestureRecognizerStateFailed) return;
    CGFloat w = nav.view.bounds.size.width > 0 ? nav.view.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
    CGFloat progress = MAX(0, -tx) / w;
    BOOL commit = st == UIGestureRecognizerStateEnded && (progress > 0.25 || vx < -300) && vx < 300;
    if (!gReuseEdgeLive || !nav) {   // 弹出页 / 没截到图：按旧方式，过线就关
        if (commit && nav) {
            if (nav.viewControllers.count > 1) { ReuseDiagLog(@"edge back pop"); [nav popViewControllerAnimated:YES]; }
            else if (nav.presentingViewController) { ReuseDiagLog(@"edge back dismiss"); [nav dismissViewControllerAnimated:YES completion:nil]; }
        }
        return;
    }
    CGFloat cur = MIN(0, tx);
    CGFloat target = commit ? -(w + 24) : 0;
    CGFloat dist = target - cur;
    CGFloat v0 = fabs(dist) > 1 ? MAX(0, vx / dist) : 0;   // 接上手指速度（同方向才有）
    ReuseDiagLog([NSString stringWithFormat:@"edge back %@ p=%.2f v=%.0f", commit ? @"commit" : @"cancel", progress, vx]);
    void (^anim)(void) = ^{ ReuseEdgeApply(nav, target); };
    void (^fin)(BOOL) = ^(__unused BOOL f) {
        UIImageView *tabOv = commit ? objc_getAssociatedObject(nav.topViewController, &kReuseEdgeTabSnapKey) : nil;
        if (commit && !tabOv) tabOv = ReuseEdgeTabCachedView();   // r17：push 时没拍到就用全局缓存
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        ReuseEdgeResetFrame(nav);   // r10：先复位，再 pop / 布局（同一帧提交，看不到闪回）
        if (commit && nav.viewControllers.count > 1) [nav popViewControllerAnimated:NO];
        UITabBarController *tbc = nav.tabBarController;
        if (commit && tbc && !nav.topViewController.hidesBottomBarWhenPushed) {
            // r7：底栏同一帧直接显示，去掉系统的延迟/淡入
            tbc.tabBar.hidden = NO;
            tbc.tabBar.alpha = 1;
            tbc.tabBar.transform = CGAffineTransformIdentity;
            [tbc.view setNeedsLayout];
            [tbc.view layoutIfNeeded];
            [tbc.tabBar.layer removeAllAnimations];
            for (UIView *sv in tbc.tabBar.subviews) [sv.layer removeAllAnimations];
        }
        UIWindow *ow = nav.view.window;
        if (tabOv && tbc && ow && !nav.topViewController.hidesBottomBarWhenPushed) {
            [tabOv removeFromSuperview];
            tabOv.alpha = 1;
            tabOv.userInteractionEnabled = NO;
            [ow addSubview:tabOv];
        } else tabOv = nil;
        ReuseEdgeCleanup(nav);
        [CATransaction commit];
        if (tabOv) { objc_setAssociatedObject(tabOv, &kReuseEdgeTabOvStartKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); ReuseEdgeTabOverlayWatch(tabOv, tbc, 30, 2); }
        dispatch_async(dispatch_get_main_queue(), ^{ if (!gReuseEdgeLive) { ReuseEdgeResetFrame(nav); gReuseEdgeOrigFrame = CGRectZero; } });
        if (commit && tbc) dispatch_async(dispatch_get_main_queue(), ^{
            [tbc.tabBar.layer removeAllAnimations];
            if (!nav.topViewController.hidesBottomBarWhenPushed) { tbc.tabBar.hidden = NO; tbc.tabBar.alpha = 1; }
        });
    };
    if (commit) {
        // 滑走：弹簧接上手指速度（终点在屏幕外，弹过头也看不见）
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:1.0 initialSpringVelocity:MIN(v0, 20)
                            options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:anim completion:fin];
    } else {
        // r8：弹回不带速度、不用弹簧，保证不越过原位（之前弹过头，左边露出一条白边）
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:anim completion:^(BOOL f) {
                fin(f);
        }];
    }
}
@end

// 0.0-7 r2：装在每个导航控制器的 view 上（窗口上会被微信自己的滑动手势抢走）；
// 微信 view 上已有的拖动手势都要等它先判定失败，右边缘始终优先。
static char kReuseEdgeBackNavKey;
static void ReuseInstallEdgeBackOnNav(UINavigationController *nav) {
    if (!nav.isViewLoaded) return;
    UIView *v = nav.view;
    UIScreenEdgePanGestureRecognizer *g = objc_getAssociatedObject(nav, &kReuseEdgeBackNavKey);
    // r26：系统过渡开关和现在装的不一致：换掉（开关改了以后，导航下次出现时生效）
    BOOL wantNative = ReuseEdgeBackNativeEnabled();
    if (g && ReuseEdgeIsNative(g) != wantNative) {
        [g.view removeGestureRecognizer:g];
        objc_setAssociatedObject(nav, &kReuseEdgeBackNavKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        g = nil;
    }
    if (!g) {
        id nativeTarget = nil;
        SEL hs = NSSelectorFromString(@"handleNavigationTransition:");
        if (wantNative) {
            // 先从系统返回手势自己的 targets 里取（微信可能换掉了它的 delegate），再看 delegate
            UIGestureRecognizer *ip = nav.interactivePopGestureRecognizer;
            @try {
                NSArray *ts = [ip valueForKey:@"targets"];
                for (id t in ts) {
                    id tg = nil;
                    @try { tg = [t valueForKey:@"target"]; } @catch (__unused NSException *e2) { tg = nil; }
                    if (tg && [tg respondsToSelector:hs]) { nativeTarget = tg; break; }
                }
            } @catch (__unused NSException *e) { nativeTarget = nil; }
            id d = ip.delegate;
            if (!nativeTarget && d && [d respondsToSelector:hs]) nativeTarget = d;
        }
        if (nativeTarget) {
            ReuseMirrorEdgePan *mg = [[ReuseMirrorEdgePan alloc] initWithTarget:[ReuseEdgeBackHelper shared] action:@selector(onEdge:)];
            mg.mirror = YES;
            [mg addTarget:nativeTarget action:hs];
            g = mg;
        } else {
            g = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:[ReuseEdgeBackHelper shared] action:@selector(onEdge:)];
            if (wantNative) ReuseDiagLog([NSString stringWithFormat:@"edge back native unavailable (no handleNavigationTransition:) %@ -> old path", NSStringFromClass([nav class])]);
        }
        g.edges = UIRectEdgeRight;
        g.delegate = [ReuseEdgeBackHelper shared];
        [v addGestureRecognizer:g];
        objc_setAssociatedObject(nav, &kReuseEdgeBackNavKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ReuseDiagLog([NSString stringWithFormat:@"edge back install %@ native=%d", NSStringFromClass([nav class]), nativeTarget != nil]);
    }
    for (UIGestureRecognizer *o in v.gestureRecognizers) {
        if (o == g || ![o isKindOfClass:[UIPanGestureRecognizer class]]) continue;
        [o requireGestureRecognizerToFail:g];
    }
    if (nav.interactivePopGestureRecognizer && nav.interactivePopGestureRecognizer != (UIGestureRecognizer *)g)
        [nav.interactivePopGestureRecognizer requireGestureRecognizerToFail:g];
}

%hook UINavigationController
- (void)viewDidLoad {
    %orig;
    @try { ReuseInstallEdgeBackOnNav(self); } @catch (__unused NSException *e) {}
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { ReuseInstallEdgeBackOnNav(self); } @catch (__unused NSException *e) {}
}
%end
