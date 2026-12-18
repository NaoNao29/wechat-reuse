// WeChatReuse · SearchSwipeBack
// 面板右滑返回、系统 pop 过渡去暗层
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// ================= r17：面板右滑返回（开关「面板右滑返回」，默认关）=================
// 跟手：卡片随手指右移，过 1/3 宽或速度够快就返回，否则弹回。主面板（第一层）右滑 = 和 ✕ 一样关面板。
// 手指按在横向滚动条（没到最左）、输入框、滑杆上不触发。
@interface ReuseSearchSwipeBack : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *touchView;
@property (nonatomic, weak) UIViewController *target;
@property (nonatomic, assign) NSInteger level;   // 1 主面板 2 卡片子页 3 present 子页 4 搜索页里 push 的子页
@property (nonatomic, strong) NSArray *moving;
@property (nonatomic, strong) UIImpactFeedbackGenerator *haptic;   // r22：开始时 prepare，真返回时轻震一下（取消不震）
+ (instancetype)shared;
- (void)onPan:(UIPanGestureRecognizer *)g;
@end
@implementation ReuseSearchSwipeBack
+ (instancetype)shared { static ReuseSearchSwipeBack *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [ReuseSearchSwipeBack new]; }); return s; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)t {
    if (!ReuseSearchPanelSwipeBackEnabled() || !ReuseSearchPanelEnabled()) return NO;
    self.touchView = t.view;
    return YES;
}
- (UIViewController *)levelFor:(UIView *)gv level:(NSInteger *)lv {
    *lv = 0;
    UIResponder *r = gv.nextResponder;
    if ([r isKindOfClass:[ReuseSearchCardHost class]]) { *lv = 2; return (UIViewController *)r; }
    UIViewController *sub = gReuseSearchSubVC;
    if (sub && gv == sub.view) { *lv = 3; return sub; }
    UIViewController *vc = gReuseSearchSheetVC;
    if (vc && gv == vc.view) {
        UIViewController *ps = ReuseSearchPushedSub(vc);
        if (ps) { *lv = 4; return ps; }
        *lv = 1; return vc;
    }
    return nil;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]] || !ReuseSearchPanelSwipeBackEnabled() || gReuseSearchSheetAnimating) return NO;
    UIPanGestureRecognizer *p = (UIPanGestureRecognizer *)g;
    CGPoint vel = [p velocityInView:p.view];
    if (vel.x <= 0 || vel.x < fabs(vel.y) * 1.2) return NO;
    for (UIView *x = self.touchView; x && x != p.view.superview; x = x.superview) {
        if ([x isKindOfClass:[UITextField class]] || [x isKindOfClass:[UISlider class]] || [x isKindOfClass:[UISwitch class]]) return NO;
        if ([x isKindOfClass:[UIScrollView class]]) {
            UIScrollView *sv = (UIScrollView *)x;
            BOOL horiz = sv.contentSize.width > sv.bounds.size.width + 1;
            if (horiz && sv.contentOffset.x > -sv.adjustedContentInset.left + 1) return NO;   // 横向条没到最左：让它自己滚
        }
    }
    NSInteger lv = 0;
    UIViewController *t = [self levelFor:p.view level:&lv];
    if (!t || lv == 0) return NO;
    if (lv == 2 && ((ReuseSearchCardHost *)t).plain) return NO;
    if (lv == 1 && ([ReuseSearchPanelSettings shared].pop || gReuseSearchNavSub || !CGAffineTransformIsIdentity(t.view.transform))) return NO;
    self.level = lv;
    self.target = t;
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
// 面板里的列表/滚动条要等右滑先判定失败（竖着拖时右滑马上失败，列表照常滚）
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o {
    if (!ReuseSearchPanelSwipeBackEnabled()) return NO;
    if (![o.view isKindOfClass:[UIScrollView class]] || o != ((UIScrollView *)o.view).panGestureRecognizer) return NO;
    return [o.view isDescendantOfView:g.view];
}
- (void)apply:(CGFloat)tx width:(CGFloat)W {
    if (self.level == 1) {
        UIViewController *vc = self.target;
        ReuseSearchSheetSetFx(vc, 1, tx, 0);
        gReuseSearchSheetDim.alpha = 1 - 0.5 * MIN(1, tx / MAX(1, W));
        return;
    }
    CGAffineTransform t = CGAffineTransformMakeTranslation(tx, 0);
    for (UIView *x in self.moving) x.transform = t;
    if (self.level == 2 && [self.target isKindOfClass:[ReuseSearchCardHost class]]) [(ReuseSearchCardHost *)self.target prevLiveSetP:tx / MAX(1, W) width:W];   // r26：视差
}
- (void)onPan:(UIPanGestureRecognizer *)g {
    UIView *ref = g.view.window ?: g.view;
    CGFloat tx = MAX(0, [g translationInView:ref].x), vx = [g velocityInView:ref].x;
    CGFloat W = ref.bounds.size.width > 0 ? ref.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
    NSInteger lv = self.level;
    UIGestureRecognizerState st = g.state;
    if (st == UIGestureRecognizerStateBegan) {
        NSMutableArray *mv = [NSMutableArray array];
        UIImpactFeedbackGenerator *hg = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];   // r22
        [hg prepare];
        self.haptic = hg;
        if (lv == 2) {
            ReuseSearchCardHost *h = (ReuseSearchCardHost *)self.target;
            h.swiping = YES;
            [mv addObjectsFromArray:[h movingViews]];   // r22：含卡片自带的不透明底（r20：头像和输入框都在胶囊里）
            // r26：真的上一页一开始就在下面（卡片页的视图 / 主面板各层），视差 −30% → 0；放不进来才走 r25 的 showPrev
            if (![h prevLiveBegin]) [h showPrev];
        } else if (lv == 3) {
            UIViewController *sub = self.target;
            UIView *c = sub.view.superview;
            if (sub.view) [mv addObject:sub.view];
            if (gReuseSearchSubBg.superview == c && c) [mv addObject:gReuseSearchSubBg];
            for (UIView *b in @[gReuseSearchBack ?: [NSNull null], gReuseSearchClose ?: [NSNull null], gReuseSearchRightProxy ?: [NSNull null]])
                if ((id)b != [NSNull null] && b.superview == c && c) [mv addObject:b];
        } else if (lv == 4) {
            UIViewController *ps = self.target;
            if (ps.view) [mv addObject:ps.view];
        }
        self.moving = mv;
        ReuseDiagLog([NSString stringWithFormat:@"search swipe back begin level=%ld views=%lu", (long)lv, (unsigned long)mv.count]);
        [self apply:tx width:W];
        return;
    }
    if (st == UIGestureRecognizerStateChanged) { [self apply:tx width:W]; return; }
    if (st != UIGestureRecognizerStateEnded && st != UIGestureRecognizerStateCancelled && st != UIGestureRecognizerStateFailed) return;
    BOOL commit = st == UIGestureRecognizerStateEnded && (tx > W / 3.0 || vx > 800) && vx > -200;
    ReuseDiagLog([NSString stringWithFormat:@"search swipe back %@ level=%ld p=%.2f v=%.0f", commit ? @"commit" : @"cancel", (long)lv, tx / W, vx]);
    if (commit) {
        UIImpactFeedbackGenerator *hg = self.haptic ?: [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [hg impactOccurred];
        ReuseDiagLog([NSString stringWithFormat:@"search pop haptic via=swipe level=%ld", (long)lv]);
    }
    self.haptic = nil;
    if (lv == 1) {
        UIViewController *vc = self.target;
        if (commit && vc) { ReuseSearchSheetCloseAll(); return; }   // 和 ✕ 一样（收起动画从当前位置接着走）
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            ReuseSearchSheetSetFx(vc, 1, 0, 0);
            gReuseSearchSheetDim.alpha = 1;
        } completion:nil];
        return;
    }
    NSArray *mv = self.moving;
    self.moving = nil;
    UIViewController *t = self.target;
    ReuseSearchCardHost *host = lv == 2 ? (ReuseSearchCardHost *)t : nil;
    void (^reset)(void) = ^{
        for (UIView *x in mv) x.transform = CGAffineTransformIdentity;
        host.swiping = NO;
    };
    if (host && [host prevLiveActive]) {
        // r26：真上一页：弹簧收尾（阻尼 0.9、0.35 秒），提交 = 卡片滑出、上一页视差回 0，再无动画 pop（不盖截图、不淡入）；取消 = 弹回
        CGFloat rem = commit ? MAX(1, W - tx) : MAX(1, tx);
        CGFloat iv = MIN(30, (commit ? MAX(0, vx) : MAX(0, -vx)) / rem);   // 只接同方向的手指速度
        ReuseDiagLog([NSString stringWithFormat:@"search pop live %@ snap=0 anim=spring p=%.2f", commit ? @"commit" : @"cancel", tx / MAX(1, W)]);
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:iv options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            for (UIView *x in mv) x.transform = commit ? CGAffineTransformMakeTranslation(W, 0) : CGAffineTransformIdentity;
            [host prevLiveSetP:commit ? 1 : 0 width:W];
        } completion:^(__unused BOOL f) {
            if (!commit) { [host prevLiveCancel]; reset(); return; }
            @try { [host prevLiveCommitPop]; } @catch (__unused NSException *e) {}
            reset();
            [host hidePrev];
        }];
        return;
    }
    if (!commit) {
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            for (UIView *x in mv) x.transform = CGAffineTransformIdentity;
        } completion:^(__unused BOOL f) { host.swiping = NO; [host hidePrev]; }];   // r22：取消：上一页拿掉，状态复原
        return;
    }
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{
        for (UIView *x in mv) x.transform = CGAffineTransformMakeTranslation(W, 0);
    } completion:^(__unused BOOL f) {
        @try {
            if (lv == 2) { ReuseSearchCardHostPopClean(host); reset(); [host hidePrev]; }   // r22：无交叉淡入
            else if (lv == 3) {
                UINavigationController *sn = ReuseSearchFindNav(t);
                if (sn && sn.viewControllers.count > 1) { reset(); [sn popViewControllerAnimated:NO]; }
                else [t dismissViewControllerAnimated:NO completion:reset];
            } else {
                UINavigationController *pn = t.navigationController;
                [pn popViewControllerAnimated:NO];
                reset();
            }
        } @catch (__unused NSException *e) { reset(); }
    }];
}
@end
// ================= r22：面板里的系统 pop 过渡：去掉 UIKit 暗层 / 阴影，跟手完成时轻震 =================
static char kReusePopWatchKey;
static UIImpactFeedbackGenerator *gReusePopHaptic = nil;
static NSUInteger ReuseSearchPopDimClean(UIView *root, NSUInteger *shadowOut) {
    NSUInteger dim = 0, sh = 0;
    if (root) {
        NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
        int gd = 0;
        while (st.count && gd++ < 200) {
            NSArray *e = st.lastObject; [st removeLastObject];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != root) {
                NSString *cn = NSStringFromClass([x class]);
                if ([cn containsString:@"ParallaxDimming"] || [cn containsString:@"DimmingView"]) {
                    dim++;
                    if (!x.hidden) { x.hidden = YES; }
                    if (x.alpha > 0.001) { x.alpha = 0; }
                    for (UIView *y in x.subviews) { if (!y.hidden) { y.hidden = YES; sh++; } }   // 里面那张阴影图
                    continue;
                }
                if ([cn hasPrefix:@"_UI"] && [cn containsString:@"Shadow"]) {
                    sh++;
                    if (!x.hidden) { x.hidden = YES; }
                    if (x.alpha > 0.001) { x.alpha = 0; }
                    continue;
                }
            }
            if (d < 2) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
        }
    }
    if (shadowOut) *shadowOut = sh;
    return dim;
}
static BOOL ReuseSearchNavInPanel(UINavigationController *nav) {
    if (!nav || !ReuseSearchPanelEnabled()) return NO;
    UIViewController *sv = gReuseSearchSheetVC;
    if (!sv) return NO;
    for (UIViewController *x in nav.viewControllers) if ([x isKindOfClass:[ReuseSearchCardHost class]]) return YES;
    if (nav == sv || nav == sv.navigationController) return YES;
    if (sv.isViewLoaded && nav.isViewLoaded && [nav.view isDescendantOfView:sv.view]) return YES;
    UIViewController *sub = gReuseSearchSubVC;
    if (sub && (nav == sub || nav == sub.navigationController || (sub.isViewLoaded && nav.isViewLoaded && [nav.view isDescendantOfView:sub.view]))) return YES;
    return NO;
}
void ReuseSearchPopTransitionWatch(UINavigationController *nav, NSString *via) {
    if (!ReuseSearchNavInPanel(nav)) return;
    id<UIViewControllerTransitionCoordinator> tc = nav.transitionCoordinator;
    if (!tc) return;
    id tco = (id)tc;
    if (objc_getAssociatedObject(tco, &kReusePopWatchKey)) return;   // 同一次过渡只装一次
    objc_setAssociatedObject(tco, &kReusePopWatchKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (tc.isInteractive) {
        gReusePopHaptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [gReusePopHaptic prepare];
    }
    NSString *v2 = [via copy] ?: @"?";
    __block NSUInteger dimN = 0, shN = 0;
    void (^clean)(UIView *) = ^(UIView *cv) {
        NSUInteger s2 = 0;
        NSUInteger d2 = ReuseSearchPopDimClean(cv, &s2);
        dimN += d2; shN += s2;
    };
    clean(tc.containerView);
    __weak UIView *wcv = tc.containerView;
    dispatch_async(dispatch_get_main_queue(), ^{ clean(wcv); });
    [tc animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> ctx) {
        clean(ctx.containerView);
    } completion:^(id<UIViewControllerTransitionCoordinatorContext> ctx) {
        BOOL cancelled = ctx.isCancelled;
        BOOL inter = ctx.initiallyInteractive;
        if (!cancelled && inter) {
            UIImpactFeedbackGenerator *hg = gReusePopHaptic ?: [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [hg impactOccurred];
            ReuseDiagLog([NSString stringWithFormat:@"search pop haptic via=interactive %@", v2]);
        }
        gReusePopHaptic = nil;
        ReuseDiagLog([NSString stringWithFormat:@"search pop transition clean dim=%lu shadow=%lu via=%@ interactive=%d cancelled=%d", (unsigned long)dimN, (unsigned long)shN, v2, inter ? 1 : 0, cancelled ? 1 : 0]);
    }];
}
void ReuseSearchSwipeInstall(UIView *v) {
    if (!v || objc_getAssociatedObject(v, &kReuseSwipeInstalledKey)) return;
    UIPanGestureRecognizer *p = [[UIPanGestureRecognizer alloc] initWithTarget:[ReuseSearchSwipeBack shared] action:@selector(onPan:)];
    p.delegate = [ReuseSearchSwipeBack shared];
    p.maximumNumberOfTouches = 1;
    [v addGestureRecognizer:p];
    objc_setAssociatedObject(v, &kReuseSwipeInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
