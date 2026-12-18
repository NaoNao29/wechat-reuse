// WeChatReuse · SearchSheet
// 搜索面板主体：打开 / 关闭 / 拖动、面板样式与清底、设置小窗、关闭回聊天、全局复位
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

__weak UIViewController *gReuseSearchChatVC = nil;
// r9：系统 snapshotView 是「镜像」，原页面离开屏幕后就变空白。需要长时间显示的截图一律画成静态图片。
UIImageView *ReuseStaticSnapshot(UIView *v, UIView *extra) {
    if (!v || v.bounds.size.width < 1 || v.bounds.size.height < 1) return nil;
    @try {
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
        fmt.opaque = NO;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:v.bounds format:fmt];
        UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [v drawViewHierarchyInRect:v.bounds afterScreenUpdates:NO];
            if (extra && extra.window && !extra.hidden && extra.alpha > 0.01) {
                CGRect er = [extra convertRect:extra.bounds toView:v];
                [extra drawViewHierarchyInRect:er afterScreenUpdates:NO];
            }
        }];
        if (!img) return nil;
        UIImageView *iv = [[UIImageView alloc] initWithImage:img];
        iv.frame = v.bounds;
        return iv;
    } @catch (__unused NSException *e) { return nil; }
}
UIView *gReuseSearchCover = nil;   // r6：聊天页截图，盖住中间的群详情页
// r18：打开时截图一直盖在窗口最上面（群详情页推入、搜索页弹出的原生横向滑动都看不到），
// 直到我们的打开动画开始，再和暗层一起淡出。关闭时再用同一张图垫在面板下面。
UIImage *gReuseSearchCoverImg = nil;
static BOOL gReuseSearchCoverHold = NO;
static CFTimeInterval gReuseSearchCoverAt = 0;
void ReuseSearchCoverRemove(void) {
    gReuseSearchCoverHold = NO;
    [gReuseSearchCover removeFromSuperview];
}
void ReuseSearchCoverForget(void) {
    gReuseSearchCoverHold = NO;
    [gReuseSearchCover removeFromSuperview];
    gReuseSearchCover = nil;
}
@interface ReuseSearchCoverHolder : NSObject
@property (nonatomic, strong) CADisplayLink *link;
+ (instancetype)shared;
- (void)start;
- (void)stop;
- (void)tick;
@end
@implementation ReuseSearchCoverHolder
+ (instancetype)shared { static ReuseSearchCoverHolder *h; static dispatch_once_t o; dispatch_once(&o, ^{ h = [ReuseSearchCoverHolder new]; }); return h; }
- (void)start {
    if (self.link) return;
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}
- (void)stop { [self.link invalidate]; self.link = nil; }
- (void)tick {
    UIView *cv = gReuseSearchCover;
    if (!gReuseSearchCoverHold || !cv || !cv.superview) { [self stop]; return; }
    if (CACurrentMediaTime() - gReuseSearchCoverAt > 3.0) {   // 兜底：3 秒还没开始打开动画，淡出去掉（不会一直盖着）
        gReuseSearchCoverHold = NO;
        [self stop];
        ReuseDiagLog([NSString stringWithFormat:@"search open cover held=%.2f timeout", CACurrentMediaTime() - gReuseSearchCoverAt]);
        [UIView animateWithDuration:0.2 animations:^{ cv.alpha = 0; } completion:^(__unused BOOL f) { if (gReuseSearchCover == cv) ReuseSearchCoverForget(); else [cv removeFromSuperview]; }];
        return;
    }
    // 弹出的过渡层可能加在窗口最上面：每帧把截图提到最上面；搜索页在别的窗口就搬过去
    UIWindow *w = cv.window;
    UIViewController *info = gReuseSearchInfoVC;
    UIViewController *pv = info.presentedViewController ?: info.navigationController.presentedViewController;
    UIWindow *pw = pv.isViewLoaded ? pv.view.window : nil;
    if (pw && pw != w) { cv.frame = pw.bounds; [pw addSubview:cv]; w = pw; }
    if (w && w.subviews.lastObject != cv) [w bringSubviewToFront:cv];
}
@end
void ReuseSearchCoverHoldStart(void) {
    UIView *cv = gReuseSearchCover;
    if (!cv) return;
    gReuseSearchCoverHold = YES;
    gReuseSearchCoverAt = CACurrentMediaTime();
    cv.userInteractionEnabled = NO;
    [[ReuseSearchCoverHolder shared] start];
}
BOOL ReuseSearchOwnActive(UIViewController *vc) {
    return vc != nil && gReuseSearchOwnField != nil && gReuseSearchOwnVC == vc;
}
UITextField *ReuseFindTextField(UIView *v, int depth) {
    if (!v || depth < 0) return nil;
    if ([v isKindOfClass:[UITextField class]]) return (UITextField *)v;
    for (UIView *sv in v.subviews) { UITextField *f = ReuseFindTextField(sv, depth - 1); if (f) return f; }
    return nil;
}
void ReuseSearchFixCursor(UIViewController *vc) {
    if (!vc) return;
    @try {
        // r21：主面板有我们自己的输入框：聚焦它（原来聚焦原生输入框会让 UISearchController 进搜索状态，原生栏跳约 105 点）
        if (ReuseSearchOwnActive(vc) && gReuseSearchOwnField.window && !gReuseSearchOwnCap.hidden) {
            if (!gReuseSearchOwnField.isFirstResponder) [gReuseSearchOwnField becomeFirstResponder];
            ReuseDiagLog(@"search cursor refocus own field");
            return;
        }
        [vc.view setNeedsLayout];
        [vc.view layoutIfNeeded];
        UITextField *tf = ReuseFindTextField(vc.view, 12);
        if (!tf) return;
        [tf layoutIfNeeded];
        if (tf.isFirstResponder) [tf resignFirstResponder];
        [tf becomeFirstResponder];
        UITextPosition *end = tf.endOfDocument;
        if (end) tf.selectedTextRange = [tf textRangeFromPosition:end toPosition:end];
        ReuseDiagLog(@"search cursor refocus");
    } @catch (__unused NSException *e) {}
}
// r18：微信一弹出就让搜索框拿焦点，键盘跟着面板动画一起升起。打开动画结束前挡住 becomeFirstResponder，openDone 里再聚焦。
BOOL gReuseSearchFocusHold = NO;
static int gReuseSearchFocusBlocked = 0;
static CFTimeInterval gReuseSearchFocusAt = 0;
static __weak UIViewController *gReuseSearchFocusVC = nil;
void ReuseSearchFocusHoldStart(UIViewController *vc) {
    gReuseSearchFocusHold = YES;
    gReuseSearchFocusBlocked = 0;
    gReuseSearchFocusAt = CACurrentMediaTime();
    gReuseSearchFocusVC = vc;
}
BOOL ReuseSearchFocusHeld(UITextField *tf) {
    if (!gReuseSearchFocusHold) return NO;
    if (CACurrentMediaTime() - gReuseSearchFocusAt > 2.5) { gReuseSearchFocusHold = NO; return NO; }   // 兜底：最多挡 2.5 秒
    UIViewController *vc = gReuseSearchFocusVC;
    if (!vc || !vc.isViewLoaded || ![tf isDescendantOfView:vc.view]) return NO;
    gReuseSearchFocusBlocked++;
    return YES;
}
// r3：从搜索页回聊天页（不带动画，直接越过群详情页）
// r7：「查找聊天内容」做成浮动面板（iOS 26 系统液态玻璃 sheet）。开关默认关。
static BOOL ReuseSearchPanelEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeySearchPanel]; }
BOOL ReuseSearchPanelEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseSearchPanelEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
// r17：面板右滑返回（默认关）、面板圆角（0 = 自动）、打开/关闭动画（0 浮现 / 1 弹簧）
static BOOL ReuseSearchPanelSwipeBackEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeySearchPanelSwipeBack]; }
BOOL ReuseSearchPanelSwipeBackEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseSearchPanelSwipeBackEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static CGFloat ReuseSearchPanelSavedRadiusRead(void) { return (CGFloat)[[NSUserDefaults standardUserDefaults] floatForKey:kReuseKeySearchPanelRadius]; }
static CGFloat ReuseSearchPanelSavedRadius(void) { REUSE_PREF_CACHED(CGFloat, ReuseSearchPanelSavedRadiusRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static NSInteger ReuseSearchPanelAnimStyleRead(void) { return [[NSUserDefaults standardUserDefaults] integerForKey:kReuseKeySearchPanelAnim] == 1 ? 1 : 0; }
static NSInteger ReuseSearchPanelAnimStyle(void) { REUSE_PREF_CACHED(NSInteger, ReuseSearchPanelAnimStyleRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效

BOOL gReuseSearchSheetAnimating = NO;   // r17：开/关动画进行中（逐帧保持暂停，免得按缩放后的坐标写 frame）
static BOOL gReuseSearchDragClose = NO;        // r17：下拉关闭保持原来的往下收
// r17：只在真变了的时候才写 frame（抖动修正）
BOOL ReuseRectNear(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.5 && fabs(a.origin.y - b.origin.y) < 0.5 && fabs(a.size.width - b.size.width) < 0.5 && fabs(a.size.height - b.size.height) < 0.5;
}
void ReuseSetFrameIfNeeded(UIView *v, CGRect f) {
    if (v && !ReuseRectNear(v.frame, f)) v.frame = f;
}
// 页面自己的大块底色去掉，让面板玻璃透出来；「取消」换成玻璃 ✕（位置不变，不影响微信布局）
__weak UIButton *gReuseSearchSheetCancel = nil;   // r12：提前声明（Style 里要用）
void ReuseSearchSheetStyle(UIViewController *vc) {
    if (!vc.view) return;
    @try {
        CGSize big = vc.view.bounds.size;
        NSMutableArray *stack = [NSMutableArray arrayWithObject:vc.view];
        int guard = 0;
        while (stack.count && guard++ < 800) {
            UIView *v = stack.lastObject; [stack removeLastObject];
            [stack addObjectsFromArray:v.subviews];
            if ([v isKindOfClass:[UITextField class]] || [v isKindOfClass:NSClassFromString(@"UISearchTextField")]) continue;
            if ([v isKindOfClass:[UIButton class]]) {
                UIButton *b = (UIButton *)v;
                NSString *tt = [b titleForState:UIControlStateNormal];
                if ([tt isEqualToString:@"取消"] || [tt isEqualToString:@"Cancel"] || b == gReuseSearchSheetCancel) {
                    // r16：微信的「取消」保留（关面板还是走它），但不显示、不接点击；右上角换成我们自己的 48 点玻璃 ✕
                    if (b != gReuseSearchSheetCancel) ReuseDiagLog(@"search sheet: cancel hidden, own glass xmark");
                    gReuseSearchSheetCancel = b;
                    if (b.alpha > 0.001) b.alpha = 0;
                    if (b.userInteractionEnabled) b.userInteractionEnabled = NO;
                }
                continue;
            }
            if (v.bounds.size.width >= big.width * 0.8 && v.bounds.size.height >= 120 && v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.01)
                v.backgroundColor = [UIColor clearColor];
        }
    } @catch (__unused NSException *e) {}
}
// r9：WCSearchController 用自己的自定义弹出（style=4），不能改方式、也不能换地方弹（r7 闪退、r8 空面板）。
// 改为：照原样从群详情页弹出，弹出后只改外观——顶部留出一截、上方圆角、玻璃底、拖动条，往下拖或 ✕ 关闭。
__weak UIViewController *gReuseSearchSheetVC = nil;     // 当前做成面板样式的搜索页
__weak UIView *gReuseSearchSheetDim = nil;   // 0.0-8 B7：弱引用（一直挂在面板容器里，关面板时拿掉）
BOOL gReuseSearchSheetNative = NO;                       // 原生入口（不需要回聊天页）
BOOL ReuseSearchIsInfoPage(UIViewController *vc) {
    UIViewController *v = [vc isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)vc topViewController] : vc;
    NSString *n = NSStringFromClass([v class]);
    return [n containsString:@"ChatRoomInfo"] || [n containsString:@"ContactInfo"] || [n containsString:@"ChatInfo"];
}
BOOL ReuseSearchLooksLikeChatSearch(UIViewController *vc) {
    NSString *n = NSStringFromClass([vc class]);
    BOOL hit = [n isEqualToString:@"WCSearchController"] || [vc isKindOfClass:[UISearchController class]];
    if (hit) ReuseDiagLog([NSString stringWithFormat:@"search sheet: native candidate %@", n]);
    return hit;
}
// r11：面板做成悬浮卡片（左右下各留 8 点，四角圆角），透明玻璃，去掉顶部空白，搜索框玻璃胶囊。

__weak UIView *gReuseSearchSheetBg = nil, *gReuseSearchSheetGrab = nil;   // 0.0-8 B7：弱引用
static CGFloat gReuseSearchSheetOY = 0;
NSUInteger gReuseSearchRootCount = 0;
__weak UIViewController *gReuseSearchSubVC = nil;        // 从搜索页 present 出来的功能子页
__weak UIViewController *gReuseSearchLastSub = nil;      // 上次看到的子页（只用于诊断/设置一次）
UIView *gReuseSearchSubBg = nil;
CGFloat gReuseSearchSubOY = 0;
BOOL gReuseSearchSubOYSet = NO;
static BOOL gReuseSearchSheetOYSet = NO;
CGRect ReuseSearchSheetPanelRect(UIView *c) {
    UIEdgeInsets sa = c.window ? c.window.safeAreaInsets : c.safeAreaInsets;
    CGFloat top = MAX(20, sa.top) + 4;
    CGFloat W = c.bounds.size.width, H = c.bounds.size.height;
    return CGRectMake(8, top, W - 16, H - top - top);   // r16：底部留的距离和顶部一样
}
static CGFloat ReuseSearchSheetAutoRadius(void) { return MAX(20, ReuseDisplayCornerRadius() - 8); }
// r17：设置了面板圆角（>0）就用设置的值，否则自动
CGFloat ReuseSearchSheetRadius(void) {
    CGFloat saved = ReuseSearchPanelSavedRadius();
    if (saved > 0) return MIN(56, MAX(16, saved));
    return ReuseSearchSheetAutoRadius();
}
CGRect ReuseSearchMainCapsuleRect(UIView *c, CGFloat midY) {
    CGRect P = ReuseSearchSheetPanelRect(c);
    // r17：搜索栏右边离 ✕ 8 点（原来 12）
    CGFloat x0 = P.origin.x + 16 + 48 + 12, x1 = CGRectGetMaxX(P) - 16 - 48 - 8;
    return CGRectMake(x0, midY - 24, MAX(80, x1 - x0), 48);
}
static void ReuseSearchSheetSetTY(UIViewController *vc, CGFloat ty) {
    CGAffineTransform t = CGAffineTransformMakeTranslation(0, ty);
    vc.view.transform = t; gReuseSearchSheetBg.transform = t; gReuseSearchSheetGrab.transform = t;
    if (gReuseSearchBack.superview == vc.view.superview) gReuseSearchBack.transform = t;
    if (gReuseSearchClose.superview == vc.view.superview) gReuseSearchClose.transform = t;
    if (gReuseSearchOwnCap.superview == vc.view.superview) gReuseSearchOwnCap.transform = t;   // r21
}
// r17：开/关动画、右滑：面板各层按「整张卡片的中心」缩放 + 平移（每层绕自己的中心变换，换算成绕卡片中心）
NSArray *ReuseSearchSheetLayers(UIViewController *vc) {
    UIView *c = vc.view.superview;
    NSMutableArray *vs = [NSMutableArray array];
    if (!c) return vs;
    [vs addObject:vc.view];
    if (gReuseSearchSheetBg.superview == c) [vs addObject:gReuseSearchSheetBg];
    if (gReuseSearchSheetGrab.superview == c) [vs addObject:gReuseSearchSheetGrab];
    if (gReuseSearchBack.superview == c) [vs addObject:gReuseSearchBack];
    if (gReuseSearchClose.superview == c) [vs addObject:gReuseSearchClose];
    if (gReuseSearchOwnCap.superview == c) [vs addObject:gReuseSearchOwnCap];   // r21：我们的搜索胶囊跟着开/关动画
    return vs;
}
void ReuseSearchSheetSetFx(UIViewController *vc, CGFloat s, CGFloat dx, CGFloat dy) {
    UIView *c = vc.view.superview;
    if (!c) return;
    CGRect P = ReuseSearchSheetPanelRect(c);
    CGPoint pc = CGPointMake(CGRectGetMidX(P), CGRectGetMidY(P));
    for (UIView *x in ReuseSearchSheetLayers(vc)) {
        CGPoint cv = x.center;
        x.transform = CGAffineTransformMake(s, 0, 0, s, (1 - s) * (pc.x - cv.x) + dx, (1 - s) * (pc.y - cv.y) + dy);
    }
}
static void ReuseSearchSheetSetAlpha(UIViewController *vc, CGFloat a) {
    for (UIView *x in ReuseSearchSheetLayers(vc)) x.alpha = a;
}
static char kReuseSearchBarClearKey;   // r15
// r18：接近白色（每个通道 ≥245、不透明度 ≥0.9）
// 0.0-8：三个近白判断共用一个函数，各自原来的阈值照传（inclusive = ≥，否则 >），结果一样
BOOL ReuseWhiteish(UIColor *c, CGFloat minComp, CGFloat minAlpha, BOOL inclusive) {
    if (!c) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0, w = 0;
    if ([c getRed:&r green:&g blue:&b alpha:&a]) {
        return inclusive ? (a >= minAlpha && r >= minComp && g >= minComp && b >= minComp)
                         : (a > minAlpha && r > minComp && g > minComp && b > minComp);
    }
    if ([c getWhite:&w alpha:&a]) return inclusive ? (a >= minAlpha && w >= minComp) : (a > minAlpha && w > minComp);
    return NO;
}
BOOL ReuseColorNearWhite(CGColorRef cg) {
    if (!cg || CGColorGetAlpha(cg) < 0.9) return NO;
    return ReuseWhiteish([UIColor colorWithCGColor:cg], 245.0 / 255.0, 0.0, YES);   // α 已在上面按 ≥0.9 判过
}
BOOL ReuseViewNearWhiteBg(UIView *x) {
    if (x.backgroundColor) {
        UIColor *rc = [x.backgroundColor resolvedColorWithTraitCollection:x.traitCollection];
        if (ReuseColorNearWhite(rc.CGColor)) return YES;
    }
    return x.layer.backgroundColor && ReuseColorNearWhite(x.layer.backgroundColor);
}
// r18：「本周」这种整行宽的白条（可能就是一个带白底的文字标签）：清底色，文字不动。返回 YES = 清了
static BOOL ReuseSearchBandClear(UIView *x, CGFloat W) {
    if (!x || (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR17)) return NO;
    CGSize z = x.bounds.size;
    if (z.width < W * 0.6 || z.height > 60 || z.height < 1 || !ReuseViewNearWhiteBg(x)) return NO;
    x.backgroundColor = [UIColor clearColor];
    if (x.layer.backgroundColor) x.layer.backgroundColor = NULL;
    static int nlog = 0;
    if (nlog < 6) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search header band cls=%@ frame=%@", NSStringFromClass([x class]), NSStringFromCGRect(x.frame)]); }
    return YES;
}
// r17：分组标题/脚注（「本周」这类）：整条底色、整条模糊或图片底去掉，文字保留
static void ReuseSearchClearHeaderBand(UIView *hf) {
    CGFloat hw = hf.bounds.size.width;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[hf, @0]];
    int gd = 0;
    while (st.count && gd++ < 80) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR17) continue;
        if (x != hf && ([x isKindOfClass:[UIVisualEffectView class]] || ([x isKindOfClass:[UIImageView class]] && x.subviews.count == 0)) && x.bounds.size.width >= hw * 0.6) { if (!x.hidden) x.hidden = YES; continue; }
        ReuseSearchBandClear(x, hw);   // r18：近白的先清（带诊断）
        if (x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.01) x.backgroundColor = [UIColor clearColor];
        if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) x.layer.backgroundColor = NULL;
        if ([x isKindOfClass:[UILabel class]]) continue;
        if (d < 3) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
}
// r19：「本周」白条真正画白的是分组标题里的 _UISystemBackgroundView（MMTableSectionHeaderView 424x28 -> _UISystemBackgroundView 424x28）。
// 每次都检查：backgroundConfiguration 不是透明就换成 clearConfiguration、backgroundView = nil、contentView 透明、_UISystemBackgroundView 藏掉。
// 只在值不对时才写（layoutSubviews 里也调用，不会来回触发布局）。
BOOL ReuseSearchSectionHeaderClear(UIView *hf) {
    if (!hf || (hf.tag >= kReuseTagSkipLo && hf.tag <= kReuseTagSkipHiR17)) return NO;
    BOOL did = NO;
    if ([hf isKindOfClass:[UITableViewHeaderFooterView class]]) {
        UITableViewHeaderFooterView *h = (UITableViewHeaderFooterView *)hf;
        UIBackgroundConfiguration *bc = h.backgroundConfiguration;
        if (!bc || bc.customView || bc.visualEffect || !bc.backgroundColor || CGColorGetAlpha(bc.backgroundColor.CGColor) > 0.01) {
            h.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
            did = YES;
        }
        if (h.backgroundView) { h.backgroundView = nil; did = YES; }
        if (h.contentView.backgroundColor && CGColorGetAlpha(h.contentView.backgroundColor.CGColor) > 0.01) { h.contentView.backgroundColor = [UIColor clearColor]; did = YES; }
    }
    NSUInteger nsys = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[hf, @0]];
    int gd = 0;
    while (st.count && gd++ < 40) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != hf && [NSStringFromClass([x class]) containsString:@"SystemBackgroundView"]) {
            nsys++;
            if (!x.hidden) { x.hidden = YES; did = YES; }
            if (x.alpha > 0.001) { x.alpha = 0; did = YES; }
            continue;
        }
        if (d < 2) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    if (did) {
        static NSMutableSet *logged = nil;
        if (!logged) logged = [NSMutableSet set];
        NSString *cn = NSStringFromClass([hf class]);
        if (logged.count < 8 && ![logged containsObject:cn]) {
            [logged addObject:cn];
            ReuseDiagLog([NSString stringWithFormat:@"search section header cleared cls=%@ frame=%@ sys=%lu", cn, NSStringFromCGRect(hf.frame), (unsigned long)nsys]);
        }
    }
    return did;
}

BOOL ReuseSearchViewInOurHost(UIView *v) {
    UIView *sv = gReuseSearchSheetVC.isViewLoaded ? gReuseSearchSheetVC.view : nil;
    int n = 0;
    for (UIView *x = v.superview; x && n < 40; x = x.superview, n++) {
        if (sv && x == sv) return YES;
        if (x.tag == kReuseTagCardContent) return !ReuseSearchContentIsEmbedChat(x);   // r24：套进卡片的聊天页不做分组标题清底
    }
    return NO;
}
// r18：表格当前显示的分组标题/脚注（headerViewForSection:，不管是什么类）逐个清底
static void ReuseSearchClearHF(UIView *hf, CGFloat W) {
    if (!hf || (hf.tag >= kReuseTagSkipLo && hf.tag <= kReuseTagSkipHiR17)) return;
    ReuseSearchSectionHeaderClear(hf);   // r19
    ReuseSearchBandClear(hf, W);
    if (hf.backgroundColor && CGColorGetAlpha(hf.backgroundColor.CGColor) > 0.01) hf.backgroundColor = [UIColor clearColor];
    ReuseSearchClearHeaderBand(hf);
}
static void ReuseSearchClearTableHeaders(UITableView *tv, CGFloat W) {
    @try {
        NSMutableIndexSet *secs = [NSMutableIndexSet indexSet];
        for (NSIndexPath *ip in tv.indexPathsForVisibleRows) [secs addIndex:(NSUInteger)ip.section];
        if (!secs.count) { NSInteger ns = MIN((NSInteger)20, tv.numberOfSections); if (ns > 0) [secs addIndexesInRange:NSMakeRange(0, (NSUInteger)ns)]; }
        NSUInteger first = secs.firstIndex;
        if (first != NSNotFound && first > 0) [secs addIndex:first - 1];   // 顶上浮着的那个标题可能属于上一组
        [secs enumerateIndexesUsingBlock:^(NSUInteger s, __unused BOOL *stop) {
            if ((NSInteger)s >= tv.numberOfSections) return;
            ReuseSearchClearHF([tv headerViewForSection:(NSInteger)s], W);
            ReuseSearchClearHF([tv footerViewForSection:(NSInteger)s], W);
        }];
    } @catch (__unused NSException *e) {}
}
// r18：iOS 26 列表顶部的滚动边缘效果（一条白色渐隐带）在玻璃卡片里藏掉（老系统没有这个属性，不做任何事）
static char kReuseEdgeEffectKey;
static void ReuseSearchHideEdgeEffect(UIScrollView *sv) {
    if (objc_getAssociatedObject(sv, &kReuseEdgeEffectKey)) return;
    objc_setAssociatedObject(sv, &kReuseEdgeEffectKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (![sv respondsToSelector:NSSelectorFromString(@"topEdgeEffect")]) return;
    @try {
        id fx = [sv valueForKey:@"topEdgeEffect"];
        if (fx && [fx respondsToSelector:NSSelectorFromString(@"setHidden:")]) {
            [fx setValue:@YES forKey:@"hidden"];
            static int nlog = 0;
            if (nlog++ < 3) ReuseDiagLog([NSString stringWithFormat:@"search edge effect hidden %@", NSStringFromClass([sv class])]);
        }
    } @catch (__unused NSException *e) {}
}
// r20：「图片与视频」的「本周」白条：分组标题在 IntelligentMsgBrowseView 里那个嵌套 MMTableView 上，
// r19 的清法走不到（ReuseSearchSheetClear 遇到 UITableViewCell 就不往下走、1500 个视图上限；而且 viewForHeaderInSection: 给的普通 UIView
// headerViewForSection: 拿不到）。这里把卡片里所有表格（递归，含嵌套、含单元格里面的）找出来：可见分组 headerViewForSection:，
// 再加上表格直接子视图里 frame 对得上 rectForHeaderInSection:（含浮在顶上的）的任何类，清底色（文字留着）。
// 同时 iOS 26 的滚动边缘白色渐隐（类名含 ScrollEdgeEffect，包括它的 BackdropView）藏掉。只在卡片子页调用，主面板不做。
static char kReuseCardTablesKey, kReuseCardTablesAtKey;
static NSString *ReuseBgDesc(UIView *x) {
    UIColor *c = x.backgroundColor;
    if (c) { CGFloat r = 0, g = 0, b = 0, a = 0; if ([[c resolvedColorWithTraitCollection:x.traitCollection] getRed:&r green:&g blue:&b alpha:&a]) return [NSString stringWithFormat:@"%.2f,%.2f,%.2f,%.2f", r, g, b, a]; return @"color"; }
    if (x.layer.backgroundColor) return [NSString stringWithFormat:@"layer a=%.2f", CGColorGetAlpha(x.layer.backgroundColor)];
    return @"none";
}
static BOOL ReuseSearchNestedHeaderClear(UIView *hf, CGFloat W) {
    if (!hf || (hf.tag >= kReuseTagSkipLo && hf.tag <= kReuseTagSkipHiR17)) return NO;
    BOOL had = (hf.backgroundColor && CGColorGetAlpha(hf.backgroundColor.CGColor) > 0.01) || (hf.layer.backgroundColor && CGColorGetAlpha(hf.layer.backgroundColor) > 0.01);
    NSString *bg = had ? ReuseBgDesc(hf) : nil;
    BOOL did = ReuseSearchSectionHeaderClear(hf);   // HeaderFooterView：backgroundConfiguration / backgroundView / _UISystemBackgroundView
    if (hf.backgroundColor && CGColorGetAlpha(hf.backgroundColor.CGColor) > 0.01) { hf.backgroundColor = [UIColor clearColor]; did = YES; }
    if (hf.layer.backgroundColor && CGColorGetAlpha(hf.layer.backgroundColor) > 0.01) { hf.layer.backgroundColor = NULL; did = YES; }
    ReuseSearchClearHeaderBand(hf);   // 子树：底色清掉、整条模糊/图片底藏掉，UILabel 文字不动
    if (did || had) {
        static int nlog = 0;
        if (nlog < 5) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search header band nested cls=%@ frame=%@ bg=%@", NSStringFromClass([hf class]), NSStringFromCGRect(hf.frame), bg ?: @"sys"]); }
    }
    (void)W;
    return did || had;
}
NSUInteger ReuseSearchHideScrollEdge(UIView *tv) {
    NSUInteger n = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tv, @0]];
    int gd = 0;
    while (st.count && gd++ < 400) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != tv && [NSStringFromClass([x class]) containsString:@"ScrollEdgeEffect"]) {
            if (!x.hidden || x.alpha > 0.001) n++;
            if (!x.hidden) x.hidden = YES;
            if (x.alpha > 0.001) x.alpha = 0;
            continue;   // 它里面的 BackdropView 跟着藏
        }
        if (x != tv && ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UITableViewHeaderFooterView class]])) continue;
        if (d < 4) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return n;
}
void ReuseSearchCardTablesClear(UIView *root) {
    if (!root) return;
    CGFloat W = root.bounds.size.width;
    NSHashTable *tabs = objc_getAssociatedObject(root, &kReuseCardTablesKey);
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *at = objc_getAssociatedObject(root, &kReuseCardTablesAtKey);
    if (!tabs || !at || now - at.doubleValue > 0.5) {   // 表格列表每 0.5 秒重新找一次（整棵树，含单元格里面），清底每次都做
        tabs = [NSHashTable weakObjectsHashTable];
        NSMutableArray *q = [NSMutableArray arrayWithObject:root];
        NSUInteger i = 0;
        while (i < q.count && i < 4000) {
            UIView *x = q[i++];
            if (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR17) continue;
            if ([x isKindOfClass:[UITableView class]]) [tabs addObject:x];
            if ([x isKindOfClass:[UIImageView class]] || [x isKindOfClass:[UILabel class]]) continue;
            [q addObjectsFromArray:x.subviews];
        }
        objc_setAssociatedObject(root, &kReuseCardTablesKey, tabs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(root, &kReuseCardTablesAtKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSUInteger nEdge = 0;
    for (UITableView *tv in tabs.allObjects) {
        if (!tv.window) continue;
        @try {
            NSInteger ns = tv.numberOfSections;
            NSMutableIndexSet *secs = [NSMutableIndexSet indexSet];
            for (NSIndexPath *ip in tv.indexPathsForVisibleRows) [secs addIndex:(NSUInteger)ip.section];
            if (!secs.count && ns > 0) [secs addIndexesInRange:NSMakeRange(0, (NSUInteger)MIN((NSInteger)20, ns))];
            NSUInteger first = secs.firstIndex;
            if (first != NSNotFound && first > 0) [secs addIndex:first - 1];
            NSMutableArray *rects = [NSMutableArray array];
            [secs enumerateIndexesUsingBlock:^(NSUInteger sct, __unused BOOL *stop) {
                if ((NSInteger)sct >= ns) return;
                ReuseSearchNestedHeaderClear([tv headerViewForSection:(NSInteger)sct], W);
                CGRect hr = [tv rectForHeaderInSection:(NSInteger)sct];
                if (hr.size.height >= 1) [rects addObject:@[[NSValue valueWithCGRect:hr], [NSValue valueWithCGRect:[tv rectForSection:(NSInteger)sct]]]];
            }];
            if (rects.count) for (UIView *sv in tv.subviews) {
                if ([sv isKindOfClass:[UITableViewCell class]] || sv.hidden || (sv.tag >= kReuseTagSkipLo && sv.tag <= kReuseTagSkipHiR17)) continue;
                CGRect f = sv.frame;
                for (NSArray *pr in rects) {
                    CGRect hr = [pr[0] CGRectValue], sr = [pr[1] CGRectValue];
                    // 高、宽、左边对得上；y 在本组标题原位到本组底（浮在顶上的标题）之间
                    if (fabs(f.size.height - hr.size.height) <= 1 && fabs(f.size.width - hr.size.width) <= 1 && fabs(f.origin.x - hr.origin.x) <= 1 &&
                        f.origin.y >= hr.origin.y - 1 && f.origin.y <= MAX(hr.origin.y, CGRectGetMaxY(sr) - hr.size.height) + 1) {
                        ReuseSearchNestedHeaderClear(sv, W);
                        break;
                    }
                }
            }
        } @catch (__unused NSException *e) {}
        nEdge += ReuseSearchHideScrollEdge(tv);
    }
    if (nEdge) {
        static int nlog = 0;
        if (nlog < 4) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search scroll edge hidden n=%lu", (unsigned long)nEdge]); }
    }
}

// 清掉微信搜索页自己的底色（会被微信重设，所以面板开着时反复清）
void ReuseSearchSheetClear(UIViewController *vc) {
    UIView *root = vc.view;
    if (!root) return;
    BOOL mainPanel = vc == gReuseSearchSheetVC && !ReuseSearchPushedSubOrCard(vc);
    root.backgroundColor = [UIColor clearColor];
    CGFloat W = root.bounds.size.width;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
    int guard = 0;
    while (stack.count && guard++ < 1500) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if (v.tag >= kReuseTagSkipLo && v.tag <= kReuseTagSkipHiR13) continue;
        // r19：主面板恢复 r17 的清法（r18 的近白条清除、topEdgeEffect 隐藏让顶部那条颜色变浅）；卡片子页照旧
        if (!mainPanel && v != root) ReuseSearchBandClear(v, W);   // r18：任何类（含 UILabel / UIButton）的整行宽矮白条
        if ([v isKindOfClass:[UITableView class]]) ReuseSearchClearTableHeaders((UITableView *)v, W);   // r18/r19：分组标题（主面板也做）
        if (!mainPanel && [v isKindOfClass:[UIScrollView class]]) ReuseSearchHideEdgeEffect((UIScrollView *)v);
        BOOL big = v != root && v.bounds.size.width >= W * 0.6 && v.bounds.size.height >= MAX(100, root.bounds.size.height * 0.5);   // r13：只动整页大小的底（子页里的地图/封面不碰）
        if ([v isKindOfClass:[UIVisualEffectView class]]) { if (big && !v.hidden) v.hidden = YES; continue; }   // 微信自己的大块模糊底
        if (big && [v isKindOfClass:[UIImageView class]] && ((UIImageView *)v).image && !v.hidden) { v.hidden = YES; continue; }   // 背景图
        if (big && v.layer.contents && ![v isKindOfClass:[UIImageView class]] && v.subviews.count == 0 && ![v isKindOfClass:[UILabel class]]) v.layer.contents = nil;
        [stack addObjectsFromArray:v.subviews];
        if ([v isKindOfClass:[UIButton class]] && big && v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.01) v.backgroundColor = [UIColor clearColor];   // r14：MsgSearchGuideBackgroundButton 整页灰底
        // r16：「本周」那条白条是一个整行宽的文字标签自己的白底：只清底色，文字不动（表情页同理）
        if ([v isKindOfClass:[UILabel class]] && v.bounds.size.width >= W * 0.6 && v.bounds.size.height <= 60) {
            if (v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.01) v.backgroundColor = [UIColor clearColor];
            if (v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.01) v.layer.backgroundColor = NULL;
        }
        if ([v isKindOfClass:[UIButton class]] || [v isKindOfClass:[UILabel class]]) continue;
        if ([v isKindOfClass:[UITableView class]]) { ((UITableView *)v).backgroundView = nil; }
        if ([v isKindOfClass:[UICollectionView class]]) { ((UICollectionView *)v).backgroundView = nil; }
        if ([v isKindOfClass:[UISearchBar class]]) { ((UISearchBar *)v).backgroundImage = [UIImage new]; }
        if ([v isKindOfClass:[UITableViewCell class]]) { UITableViewCell *cl = (UITableViewCell *)v; if (cl.backgroundView.tag != kReuseTagRowGlass) cl.backgroundView = nil; cl.backgroundColor = [UIColor clearColor]; cl.contentView.backgroundColor = [UIColor clearColor]; continue; }
        // r15：分组标题（「本周」那条白底）
        if ([v isKindOfClass:[UITableViewHeaderFooterView class]] || [NSStringFromClass([v class]) containsString:@"SectionHeader"]) {
            ReuseSearchSectionHeaderClear(v);   // r19：每次都查（含 _UISystemBackgroundView）
            ReuseSearchClearHeaderBand(v);
        }
        if ([v isKindOfClass:[UICollectionReusableView class]] && ![v isKindOfClass:[UICollectionViewCell class]]) ReuseSearchClearHeaderBand(v);   // r17：集合视图的分组标题
        if (v.bounds.size.width >= W * 0.6 && v.bounds.size.height >= 16) {   // r15：28 -> 16，「本周」这类矮标题条也清
            if (v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.01) v.backgroundColor = [UIColor clearColor];
            else if (v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.01) v.layer.backgroundColor = NULL;
        }
    }
}

// r15：是不是我们卡片里的功能子页（卡片类在后面定义，按类名判断）
BOOL ReuseSearchPushedSubOrCard(UIViewController *vc) {
    return vc && [NSStringFromClass([vc.parentViewController class]) isEqualToString:@"ReuseSearchCardHost"];
}
// r15：微信搜索栏（MMUISearchBar / UISearchBar）自带的灰底条清掉，输入框本身不动
static void ReuseSearchBarClear(UIView *bar) {
    if (!bar) return;
    if ([bar isKindOfClass:[UISearchBar class]]) {
        UISearchBar *sb = (UISearchBar *)bar;
        if (!objc_getAssociatedObject(sb, &kReuseSearchBarClearKey)) {
            objc_setAssociatedObject(sb, &kReuseSearchBarClearKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            sb.backgroundImage = [UIImage new];
            sb.barTintColor = [UIColor clearColor];
        }
    }
    if (bar.backgroundColor && CGColorGetAlpha(bar.backgroundColor.CGColor) > 0.01) bar.backgroundColor = [UIColor clearColor];
    CGFloat bw = bar.bounds.size.width;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[bar, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != bar) {
            if ([x isKindOfClass:[UITextField class]] || [x isKindOfClass:[UIButton class]] || (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR14)) continue;
            if ([x isKindOfClass:[UIImageView class]]) { if (x.bounds.size.width >= bw * 0.6 && !x.hidden) x.hidden = YES; continue; }
            if (x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.01) x.backgroundColor = [UIColor clearColor];
            if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) x.layer.backgroundColor = NULL;
        }
        if (d < 4) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
}
// r18：只认「按群成员查找」后的成员消息列表 ChatRoomMemMsgListViewController（类名含 MemMsgList）。
// r17 误把选成员页 RoomContactSelectViewController 也当成了它（日志 avatar=none），那一页恢复 r17 之前的样子。
BOOL ReuseSearchIsMemMsgList(UIViewController *vc) {
    UIViewController *t = [vc isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)vc topViewController] : vc;
    return t && [NSStringFromClass([t class]) containsString:@"MemMsgList"];
}

void ReuseSearchSheetField(UIViewController *vc) {
    if (vc == gReuseSearchSheetVC && ReuseSearchOwnActive(vc) && !ReuseSearchPushedSubOrCard(vc)) return;   // r21：主面板用我们自己的搜索框
    // r20：主面板用 UISearchBar 里那个输入框（和 FitRow 同一个），卡片页照旧
    UITextField *tf = (vc == gReuseSearchSheetVC && !ReuseSearchPushedSubOrCard(vc)) ? ReuseSearchMainField(vc) : ReuseFindTextField(vc.view, 14);
    if (ReuseSearchIsMemMsgList(vc)) return;   // r20：成员消息列表用我们自己的胶囊和输入框
    UIView *sup = tf.superview;
    if (!tf || !sup) return;
    tf.borderStyle = UITextBorderStyleNone;
    tf.backgroundColor = [UIColor clearColor];
    if ([tf respondsToSelector:@selector(setBackground:)]) tf.background = nil;
    // 搜索框背后的白底图（同一行的大块图片）藏掉
    CGRect tr = [tf convertRect:tf.bounds toView:vc.view];
    UIView *row = sup;
    for (int lv = 0; lv < 3 && row; lv++, row = row.superview) {
        for (UIView *sv in row.subviews) {
            if (![sv isKindOfClass:[UIImageView class]] || sv.tag == kReuseTagSearchFieldCap) continue;
            CGRect r = [sv convertRect:sv.bounds toView:vc.view];
            if (r.size.width >= tr.size.width * 0.8 && fabs(CGRectGetMidY(r) - CGRectGetMidY(tr)) < 8 && r.size.height < 70) sv.hidden = YES;
        }
    }
    UIView *cap = [sup viewWithTag:kReuseTagSearchFieldCap];
    if (!cap) {
        UIVisualEffectView *gv = ReuseMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        gv.tag = kReuseTagSearchFieldCap;
        gv.userInteractionEnabled = NO;
        gv.clipsToBounds = YES;
        [sup insertSubview:gv belowSubview:tf];
        cap = gv;
    }
    CGFloat h = 48;   // r15：和 ‹ / ✕ 一样高
    CGRect f = tf.frame;
    CGRect want = CGRectMake(f.origin.x - 4, CGRectGetMidY(f) - h / 2.0, f.size.width + 8, h);
    // r15：子页里的整行搜索框：左右和下面的列表卡片对齐（各缩进 10 点）
    UIView *vr = vc.view;
    CGRect fr = [sup convertRect:f toView:vr];
    // r16：主面板：胶囊固定在 ‹ 和 ✕ 之间
    if (vc == gReuseSearchSheetVC && vr.superview && !ReuseSearchPushedSubOrCard(vc)) {
        UIView *cc = vr.superview;
        // r19：恢复 r17 的算法（r18 的 ToC/FromC 让胶囊空了、字留在原处）
        CGRect cr = ReuseSearchMainCapsuleRect(cc, CGRectGetMidY([sup convertRect:f toView:cc]));
        want = [cc convertRect:cr toView:sup];
    }
    if (vr && fr.size.width >= vr.bounds.size.width * 0.75 && ReuseSearchPushedSubOrCard(vc)) {
        CGRect wr = CGRectMake(10, CGRectGetMidY(fr) - h / 2.0, vr.bounds.size.width - 20, h);
        want = [vr convertRect:wr toView:sup];
    }
    if (!CGRectEqualToRect(cap.frame, want)) { cap.frame = want; cap.layer.cornerRadius = h / 2.0; cap.layer.cornerCurve = kCACornerCurveContinuous; cap.layer.borderWidth = 0.5; cap.layer.borderColor = ReuseSearchTileBorder().CGColor; }
    // r15：搜索栏自己的灰底清掉，并放到同层最上面（表情页那层灰底压住了搜索框下半截）
    UIView *bar = tf;
    while (bar && bar != vr && ![bar isKindOfClass:[UISearchBar class]] && ![NSStringFromClass([bar class]) containsString:@"SearchBar"]) bar = bar.superview;
    if (bar && bar != vr) {
        ReuseSearchBarClear(bar);
        if (bar.superview && bar.superview.subviews.lastObject != bar && ReuseSearchPushedSubOrCard(vc)) [bar.superview bringSubviewToFront:bar];
    }
    // 搜索框所在那一行往上几层的整行灰底
    UIView *up = sup;
    for (int lv = 0; lv < 4 && up && up != vr; lv++, up = up.superview) {
        if (up.bounds.size.width >= vr.bounds.size.width * 0.6 && up.bounds.size.height <= 140) {
            if (up.backgroundColor && CGColorGetAlpha(up.backgroundColor.CGColor) > 0.01) up.backgroundColor = [UIColor clearColor];
            if (up.layer.backgroundColor && CGColorGetAlpha(up.layer.backgroundColor) > 0.01) up.layer.backgroundColor = NULL;
            for (UIView *sv in up.subviews) {
                if (sv.tag == kReuseTagSearchFieldCap || sv == tf || [tf isDescendantOfView:sv]) continue;
                CGRect r = [sv convertRect:sv.bounds toView:vr];
                if ([sv isKindOfClass:[UIImageView class]] && r.size.width >= vr.bounds.size.width * 0.6 && r.size.height <= 140 && !sv.hidden) sv.hidden = YES;
            }
        }
    }
}
BOOL gReuseSearchUserClosed = NO;   // r16：是我们的 ✕ / ‹ / 下拉关的（不是「定位到聊天位置」）
// r18：搜索栏进胶囊 + 清底（不写 vc.view.frame，动画中也能做）
static void ReuseSearchSheetOpenPrep(UIViewController *vc) {
    ReuseSearchHideCancel(vc);
    ReuseSearchSheetFitRow(vc);
    ReuseSearchSheetField(vc);
    ReuseSearchSheetClear(vc);
}
@implementation ReuseSearchSheetTicker
+ (instancetype)shared { static ReuseSearchSheetTicker *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [ReuseSearchSheetTicker new]; }); return t; }
- (void)start {
    if (self.link) { self.link.paused = NO; return; }   // 0.0-8 B2：卡片回到面板时也从这里恢复
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)]; [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}
- (void)stop { [self.link invalidate]; self.link = nil; }
// 0.0-8 B2：卡片子页显示时面板的逐帧暂停（那时 tick 什么都不做），每 0.1 秒看一眼卡片还在不在，不在了就恢复
- (void)pauseForCard {
    if (!self.link || self.link.paused) return;
    self.link.paused = YES;
    [self watchCard];
}
- (void)watchCard {
    __weak ReuseSearchSheetTicker *ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        ReuseSearchSheetTicker *t = ws;
        if (!t.link || !t.link.paused) return;
        if (gReuseSearchNavSub && gReuseSearchSheetVC) { [t watchCard]; return; }
        t.link.paused = NO;
    });
}
- (void)tick {
    UIViewController *vc = gReuseSearchSheetVC;
    if (!vc) { [self stop]; return; }
    if (gReuseSearchOwnCap && !gReuseSearchOwnCap.hidden && (!vc.view.superview || gReuseSearchNavSub)) gReuseSearchOwnCap.hidden = YES;   // r21：卡片子页显示时我们的搜索胶囊也收起
    if (!vc.view.superview) { if (!gReuseSearchNavSub) [self stop]; else [self pauseForCard]; return; }   // r14：卡片子页显示时面板暂时不在屏幕上
    if (gReuseSearchNavSub) { [self pauseForCard]; return; }
    if (gReuseSearchSheetAnimating || !CGAffineTransformIsIdentity(vc.view.transform)) {
        // r17：开/关动画、右滑/下拉跟手中不写 vc.view / 容器里的 frame。
        // r18：但搜索栏这几步（藏取消、挪进胶囊、胶囊、清底）照常做：它们按面板自己的坐标算，不然动画里搜索栏停在原生位置还带白条
        @try { if (!ReuseSearchPushedSub(vc)) ReuseSearchSheetOpenPrep(vc); } @catch (__unused NSException *e) {}
        return;
    }
    @try {
        if (!ReuseSearchPushedSub(vc)) { ReuseSearchHideCancel(vc); ReuseSearchSheetFitRow(vc); ReuseSearchSheetField(vc); }
        ReuseSearchSheetBarLayout(vc);
        UIViewController *sub = gReuseSearchSubVC;
        if (sub.view.window) ReuseSearchCardLayout(sub.view, gReuseSearchSubBg, ReuseSearchFindNav(sub).navigationBar, 6, &gReuseSearchSubOY, &gReuseSearchSubOYSet);
    } @catch (__unused NSException *e) {}
}
@end
static void ReuseSearchSheetApplyFrame(UIViewController *vc) {
    UIView *v = vc.view, *c = v.superview;
    if (!v || !c) return;
    if (!CGAffineTransformIsIdentity(v.transform)) return;
    CGRect P = ReuseSearchSheetPanelRect(c);
    CGFloat R = ReuseSearchSheetRadius();
    if (!gReuseSearchSheetOYSet) { gReuseSearchSheetOY = P.origin.y; gReuseSearchSheetOYSet = YES; }
    // 微信仍按全屏给状态栏留位置：量出搜索框实际位置，整页上移，让搜索框在拖动条下方约 16 点
    BOOL onSub = ReuseSearchPushedSub(vc) != nil;   // r13：子页显示时不按搜索框重新量
    if (ReuseSearchOwnActive(vc) && gReuseSearchSheetOYSet) onSub = YES;   // r21：有自己的搜索框后整页上移量锁住（原生栏跳动不再带动面板）
    for (int it = 0; it < 3; it++) {
        CGRect want = CGRectMake(P.origin.x, gReuseSearchSheetOY, P.size.width, CGRectGetMaxY(P) - gReuseSearchSheetOY);
        if (!CGRectEqualToRect(v.frame, want)) { v.frame = want; [v layoutIfNeeded]; }
        UITextField *tf = onSub ? nil : ReuseFindTextField(v, 14);
        if (!tf || !tf.window) break;
        CGFloat tfTop = [tf convertRect:tf.bounds toView:c].origin.y;
        CGFloat diff = (P.origin.y + 24) - tfTop;
        if (fabs(diff) < 1) break;
        gReuseSearchSheetOY = MIN(P.origin.y + 40, gReuseSearchSheetOY + diff);
    }
    // 裁成卡片形状（顶部多出来的部分裁掉）
    CGRect mr = CGRectMake(0, P.origin.y - v.frame.origin.y, P.size.width, P.size.height);
    CAShapeLayer *m = [v.layer.mask isKindOfClass:[CAShapeLayer class]] ? (CAShapeLayer *)v.layer.mask : nil;
    if (!m) { m = [CAShapeLayer layer]; v.layer.mask = m; }
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:mr cornerRadius:R];
    if (!m.path || !CGPathEqualToPath(m.path, path.CGPath)) { m.frame = v.bounds; m.path = path.CGPath; }
    v.layer.cornerRadius = 0; v.layer.masksToBounds = NO;
    if (!CGRectEqualToRect(gReuseSearchSheetBg.frame, P)) gReuseSearchSheetBg.frame = P;
    if (fabs(gReuseSearchSheetBg.layer.cornerRadius - R) > 0.1) gReuseSearchSheetBg.layer.cornerRadius = R;   // r17：圆角可在设置小窗里实时改
    gReuseSearchSheetGrab.frame = CGRectMake(CGRectGetMidX(P) - 18, P.origin.y + 6, 36, 5);
    if (gReuseSearchSheetGrab.superview == c) [c bringSubviewToFront:gReuseSearchSheetGrab];
}
void ReuseSearchSheetKeep(int left) {
    UIViewController *vc = gReuseSearchSheetVC;
    if (!vc || vc.isBeingDismissed) return;
    if (!vc.view.superview || gReuseSearchNavSub) {   // r14：卡片子页显示时等它回来
        if (!vc.view.superview && !gReuseSearchNavSub) return;
        if (left > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchSheetKeep(left - 1); });
        return;
    }
    if (gReuseSearchSheetAnimating || !CGAffineTransformIsIdentity(vc.view.transform)) {   // r17：开/关动画、跟手中只清底色，不按变换后的坐标写 frame
        @try { ReuseSearchSheetClear(vc); } @catch (__unused NSException *e) {}
        if (left > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchSheetKeep(left - 1); });
        return;
    }
    @try {
        ReuseSearchSheetApplyFrame(vc);
        ReuseSearchSheetClear(vc);
        ReuseSearchSheetField(vc);
        if (!ReuseSearchPushedSub(vc)) ReuseSearchSheetGrid(vc);
        ReuseSearchSheetRows(vc.view);
        UIViewController *sub = gReuseSearchSubVC;
        if (sub.view.window) { ReuseSearchSheetClear(sub); ReuseSearchSheetRows(sub.view); }
    } @catch (__unused NSException *e) {}
    if (left <= 0) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchSheetKeep(left - 1); });
}
// 关闭：先自己把面板往下收，再交给微信自己的「取消」
// r17：✕ / 取消 / 主面板右滑关闭：按「打开/关闭动画」设置收起（浮现 = 缩到 0.94 下移 30 淡出；弹簧 = 先鼓一下再缩到 0.8 淡出），
// 收完再不带动画关掉。下拉关闭照旧往下收。
// r18：关闭一开始就把聊天页截图垫在暗层/面板正下面（淡出露出来的是聊天页，不是隐藏的「聊天信息」页）。
// 只有从聊天页进来（中间隔着群详情页）才垫；原生入口本来就在群详情页上，不垫。
// r18：关闭第一步先收键盘（[v endEditing:YES] 收不到微信的输入框），键盘和面板一起下去
static void ReuseSearchCloseKeyboard(UIViewController *vc) {
    gReuseSearchFocusHold = NO;
    UITextField *tf = ReuseFindTextField(vc.view, 14);
    BOOL was = tf.isFirstResponder || gReuseSearchOwnField.isFirstResponder;
    [tf resignFirstResponder];
    [gReuseSearchOwnField resignFirstResponder];   // r21
    [[UIApplication sharedApplication] sendAction:@selector(resignFirstResponder) to:nil from:nil forEvent:nil];
    ReuseDiagLog([NSString stringWithFormat:@"search close kb=%d", was ? 1 : 0]);
}
// r22：关闭时不再把聊天截图重新插到暗层正下面（日志 close cover in below=dim）。打开时垫的那张本来就在面板容器最底下，
// 留在原处（不在就补到最底下，index 0），暗层、玻璃、面板淡出时露出来的就是它，不会盖住收起动画。
static NSString *gReuseSearchCloseAnim = nil;
static void ReuseSearchCloseUnderlayBottom(UIViewController *vc) {
    if (gReuseSearchSheetNative || !gReuseSearchInfoVC) return;
    UIView *c = vc.view.superview;
    if (!c) return;
    gReuseSearchCoverHold = NO;
    UIView *cov = gReuseSearchCover;
    if (cov && cov.superview == c) { ReuseDiagLog(@"search close underlay kept bottom"); return; }
    if (!cov && gReuseSearchCoverImg) { cov = [[UIImageView alloc] initWithImage:gReuseSearchCoverImg]; gReuseSearchCover = cov; }
    if (!cov) return;
    [cov.layer removeAllAnimations];
    cov.alpha = 1; cov.hidden = NO; cov.userInteractionEnabled = NO;
    cov.frame = c.bounds;
    [cov removeFromSuperview];
    [c insertSubview:cov atIndex:0];
    ReuseDiagLog(@"search close underlay added bottom");
}
void ReuseSearchSheetSlideOut(UIViewController *vc, void (^then)(void)) {
    UIView *v = vc.view;
    if (!v.superview) { if (then) then(); return; }
    ReuseSearchCloseKeyboard(vc);   // r18
    ReuseSearchCloseUnderlayBottom(vc);   // r22：只保证最底下有聊天页（不再插到暗层正下面）
    [v endEditing:YES];
    ReuseSearchPanelSettingsHide(NO);
    UIView *dim = gReuseSearchSheetDim;
    if (gReuseSearchDragClose) {
        // r22：下拉关闭也是打开的反过来：从手指松开的位置再往下 40、缩到 0.94、淡出，暗层一起淡出
        gReuseSearchDragClose = NO;
        CGFloat ty0 = v.transform.ty;
        gReuseSearchCloseAnim = @"drag";
        ReuseDiagLog([NSString stringWithFormat:@"search sheet close anim=drag ty=%.0f", ty0]);
        gReuseSearchSheetAnimating = YES;
        [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
            ReuseSearchSheetSetFx(vc, 0.94, 0, ty0 + 40);
            ReuseSearchSheetSetAlpha(vc, 0);
            dim.alpha = 0;
        } completion:^(__unused BOOL f) { gReuseSearchSheetAnimating = NO; if (then) then(); }];
        return;
    }
    CGFloat dx = v.transform.tx;   // 右滑关闭：从手指松开的位置接着收
    NSInteger style = ReuseSearchPanelAnimStyle();
    gReuseSearchCloseAnim = style == 1 ? @"spring" : @"fade";
    ReuseDiagLog([NSString stringWithFormat:@"search sheet close anim=%ld dx=%.0f", (long)style, dx]);
    gReuseSearchSheetAnimating = YES;
    void (^fin)(BOOL) = ^(__unused BOOL f) { gReuseSearchSheetAnimating = NO; if (then) then(); };
    if (style == 1) {
        [UIView animateWithDuration:0.08 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{
            ReuseSearchSheetSetFx(vc, 1.03, dx, 0);
        } completion:^(__unused BOOL f0) {
            [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
                ReuseSearchSheetSetFx(vc, 0.8, dx, 0);
                ReuseSearchSheetSetAlpha(vc, 0);
                dim.alpha = 0;
            } completion:fin];
        }];
    } else {
        [UIView animateWithDuration:0.24 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
            ReuseSearchSheetSetFx(vc, 0.94, dx, 30);
            ReuseSearchSheetSetAlpha(vc, 0);
            dim.alpha = 0;
        } completion:fin];
    }
}
// r22：✕ / 右滑 / 下拉 / 卡片页 ✕：先在面板上播完收起动画，然后才调微信的「取消」（微信取消时会改搜索状态，之前动画被它打断看不到）。
// 动画完 gReuseSearchPreClosed = YES，dismiss hook 看到它就不再播一遍、直接无动画关 + 回聊天页。1.2 秒内微信没来关，就自己关。
BOOL gReuseSearchPreClosed = NO;
static NSUInteger gReuseSearchPreCloseSeq = 0;
void ReuseSearchSheetPreClose(void (^go)(void)) {
    UIViewController *vc = gReuseSearchSheetVC;
    if (!vc || !vc.view.superview || gReuseSearchSheetAnimating || !gReuseSearchSheet) { if (go) go(); return; }
    NSUInteger seq = ++gReuseSearchPreCloseSeq;
    __weak UIViewController *wvc = vc;
    ReuseSearchSheetSlideOut(vc, ^{
        gReuseSearchPreClosed = YES;
        gReuseSearchSheetAnimating = YES;   // 等微信来关的这一小段里 Ticker 不重写 frame / 变换（面板保持收起后的样子），Forget 里复位
        if (go) go();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (seq != gReuseSearchPreCloseSeq || !gReuseSearchPreClosed) return;
            UIViewController *sv = wvc;
            if (sv && sv.view.window && sv == gReuseSearchSheetVC && sv.presentingViewController) {
                ReuseDiagLog(@"search close fallback: wechat cancel did not dismiss");
                [sv.presentingViewController dismissViewControllerAnimated:NO completion:nil];
            } else { gReuseSearchPreClosed = NO; if (!sv || sv != gReuseSearchSheetVC) gReuseSearchSheetAnimating = NO; }
        });
    });
}
// ================= r17：设置小窗（主面板左上角）=================

// 圆角改了：主面板、present 出来的子页卡片马上重排（push 进来的卡片页下次出现时重排）
static void ReuseSearchPanelRadiusChanged(void) {
    UIViewController *vc = gReuseSearchSheetVC;
    @try {
        if (vc.view.superview) ReuseSearchSheetApplyFrame(vc);
        UIViewController *sub = gReuseSearchSubVC;
        if (sub.view.window) ReuseSearchCardLayout(sub.view, gReuseSearchSubBg, ReuseSearchFindNav(sub).navigationBar, 6, &gReuseSearchSubOY, &gReuseSearchSubOYSet);
        ReuseSearchCardHost *h = [gReuseSearchNavSub isKindOfClass:[ReuseSearchCardHost class]] ? (ReuseSearchCardHost *)gReuseSearchNavSub : nil;
        if (h.isViewLoaded) { [h.view setNeedsLayout]; [h.view layoutIfNeeded]; }
    } @catch (__unused NSException *e) {}
}
static CGFloat ReuseSearchSliderAutoValue(void) { return MIN(56, MAX(16, ReuseSearchSheetAutoRadius())); }
@implementation ReuseSearchPanelSettings
+ (instancetype)shared { static ReuseSearchPanelSettings *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [ReuseSearchPanelSettings new]; }); return s; }
- (void)updateValue {
    CGFloat saved = ReuseSearchPanelSavedRadius();
    self.valueLabel.text = saved > 0 ? [NSString stringWithFormat:@"%d", (int)lround(MIN(56, MAX(16, saved)))] : [NSString stringWithFormat:@"自动 %d", (int)lround(ReuseSearchSheetAutoRadius())];
}
- (void)show {
    UIViewController *vc = gReuseSearchSheetVC;
    UIView *c = vc.view.superview;
    UIButton *gear = gReuseSearchBack;
    if (!c || gear.superview != c) return;
    [self hide:NO];
    CGRect P = ReuseSearchSheetPanelRect(c);
    UIControl *ca = [[UIControl alloc] initWithFrame:c.bounds];
    ca.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    ca.backgroundColor = [UIColor clearColor];
    ca.tag = kReuseTagPanelSettingsDim;
    [ca addTarget:self action:@selector(onCatcher) forControlEvents:UIControlEventTouchDown];
    [c addSubview:ca];
    self.catcher = ca;
    CGFloat pw = MIN(300, P.size.width - 32), ph = 166;
    CGRect gf = gear.frame;
    UIVisualEffectView *pv = ReuseMakeGlassView(UIBlurEffectStyleSystemMaterial);
    pv.frame = CGRectMake(gf.origin.x, CGRectGetMaxY(gf) + 8, pw, ph);
    pv.layer.cornerRadius = 24;
    pv.layer.cornerCurve = kCACornerCurveContinuous;
    pv.layer.borderWidth = 0.5;
    pv.layer.borderColor = ReuseSearchTileBorder().CGColor;
    pv.clipsToBounds = YES;
    pv.tag = kReuseTagPanelSettings;
    UIView *cv = pv.contentView;
    UILabel *t1 = [[UILabel alloc] initWithFrame:CGRectMake(16, 14, pw - 32 - 80, 20)];
    t1.text = @"面板圆角";
    t1.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    t1.textColor = [UIColor labelColor];
    [cv addSubview:t1];
    UILabel *val = [[UILabel alloc] initWithFrame:CGRectMake(pw - 16 - 80, 14, 80, 20)];
    val.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightMedium];
    val.textColor = [UIColor secondaryLabelColor];
    val.textAlignment = NSTextAlignmentRight;
    [cv addSubview:val];
    self.valueLabel = val;
    UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(16, 42, pw - 32 - 66, 30)];
    sl.minimumValue = 16; sl.maximumValue = 56;
    ReuseStyleSlider(sl, ReuseAccentColor());
    CGFloat saved = ReuseSearchPanelSavedRadius();
    sl.value = (float)(saved > 0 ? MIN(56, MAX(16, saved)) : ReuseSearchSliderAutoValue());
    [sl addTarget:self action:@selector(onSlider:) forControlEvents:UIControlEventValueChanged];
    [sl addTarget:self action:@selector(onSliderEnd:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [cv addSubview:sl];
    self.slider = sl;
    UIButton *au = [UIButton buttonWithType:UIButtonTypeSystem];
    au.frame = CGRectMake(pw - 16 - 56, 42, 56, 30);
    [au setTitle:@"自动" forState:UIControlStateNormal];
    au.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    au.tintColor = [UIColor labelColor];
    au.backgroundColor = ReuseSearchTileColor();
    au.layer.cornerRadius = 15;
    au.layer.cornerCurve = kCACornerCurveContinuous;
    au.layer.borderWidth = 0.5;
    au.layer.borderColor = ReuseSearchTileBorder().CGColor;
    [au addTarget:self action:@selector(onAuto) forControlEvents:UIControlEventTouchUpInside];
    [cv addSubview:au];
    UILabel *t2 = [[UILabel alloc] initWithFrame:CGRectMake(16, 86, pw - 32, 20)];
    t2.text = @"打开/关闭动画";
    t2.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    t2.textColor = [UIColor labelColor];
    [cv addSubview:t2];
    UISegmentedControl *sg = [[UISegmentedControl alloc] initWithItems:@[@"浮现", @"弹簧"]];
    sg.frame = CGRectMake(16, 114, pw - 32, 36);
    sg.selectedSegmentIndex = ReuseSearchPanelAnimStyle();
    [sg addTarget:self action:@selector(onSeg:) forControlEvents:UIControlEventValueChanged];
    [cv addSubview:sg];
    self.seg = sg;
    [c addSubview:pv];
    self.pop = pv;
    [self updateValue];
    pv.alpha = 0;
    pv.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        pv.alpha = 1;
        pv.transform = CGAffineTransformIdentity;
    } completion:nil];
    ReuseDiagLog([NSString stringWithFormat:@"search panel settings open radius=%.0f anim=%ld", ReuseSearchSheetRadius(), (long)ReuseSearchPanelAnimStyle()]);
}
- (void)hide:(BOOL)animated {
    UIView *pv = self.pop, *ca = self.catcher;
    self.pop = nil; self.catcher = nil; self.slider = nil; self.valueLabel = nil; self.seg = nil;
    [ca removeFromSuperview];
    if (!pv) return;
    if (!animated) { [pv removeFromSuperview]; return; }
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        pv.alpha = 0;
        pv.transform = CGAffineTransformMakeScale(0.95, 0.95);
    } completion:^(__unused BOOL f) { [pv removeFromSuperview]; }];
}
- (void)onCatcher { [self hide:YES]; }
- (void)onSlider:(UISlider *)sl {
    CGFloat v = (CGFloat)lroundf(sl.value);
    if (fabs(v - ReuseSearchPanelSavedRadius()) < 0.5) return;
    ReuseSetPref(kReuseKeySearchPanelRadius, @((float)v));
    [self updateValue];
    ReuseSearchPanelRadiusChanged();
}
- (void)onSliderEnd:(UISlider *)sl {
    ReuseDiagLog([NSString stringWithFormat:@"search panel radius set %.0f", (double)sl.value]);
}
- (void)onAuto {
    ReuseSetPref(kReuseKeySearchPanelRadius, @(0.0f));
    self.slider.value = (float)ReuseSearchSliderAutoValue();
    [self updateValue];
    ReuseSearchPanelRadiusChanged();
    ReuseDiagLog(@"search panel radius auto");
}
- (void)onSeg:(UISegmentedControl *)sc {
    ReuseSetPref(kReuseKeySearchPanelAnim, @((NSInteger)(sc.selectedSegmentIndex == 1 ? 1 : 0)));
    ReuseDiagLog([NSString stringWithFormat:@"search panel anim set %ld", (long)sc.selectedSegmentIndex]);
}
@end
void ReuseSearchPanelSettingsToggle(void) {
    ReuseSearchPanelSettings *ps = [ReuseSearchPanelSettings shared];
    if (ps.pop) [ps hide:YES];
    else [ps show];
}
void ReuseSearchPanelSettingsHide(BOOL animated) {
    ReuseSearchPanelSettings *ps = [ReuseSearchPanelSettings shared];
    if (ps.pop || ps.catcher) [ps hide:animated];
}
@interface ReuseSearchSheetPan : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onPan:(UIPanGestureRecognizer *)g;
@end
@implementation ReuseSearchSheetPan
+ (instancetype)shared { static ReuseSearchSheetPan *h; static dispatch_once_t o; dispatch_once(&o, ^{ h = [ReuseSearchSheetPan new]; }); return h; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]]) return NO;
    UIPanGestureRecognizer *p = (UIPanGestureRecognizer *)g;
    UIView *c = p.view.superview;
    if (!c) return NO;
    CGPoint loc = [p locationInView:c], vel = [p velocityInView:c];
    CGRect P = ReuseSearchSheetPanelRect(c);
    return loc.y < P.origin.y + 64 && vel.y > fabs(vel.x);   // 只从顶部拖动条那一带往下拖
}
- (void)onPan:(UIPanGestureRecognizer *)g {
    UIViewController *vc = gReuseSearchSheetVC;
    UIView *v = vc.view;
    if (!v.superview) return;
    CGFloat ty = MAX(0, [g translationInView:v.superview].y);
    CGFloat vy = [g velocityInView:v.superview].y;
    CGFloat h = v.superview.bounds.size.height;
    if (g.state == UIGestureRecognizerStateChanged) {
        ReuseSearchSheetSetTY(vc, ty);
        gReuseSearchSheetDim.alpha = MAX(0, 1 - ty / (h * 0.6));
        return;
    }
    if (g.state != UIGestureRecognizerStateEnded && g.state != UIGestureRecognizerStateCancelled) return;
    if (g.state == UIGestureRecognizerStateEnded && (ty > 120 || vy > 900)) {
        ReuseDiagLog(@"search sheet: drag close");
        gReuseSearchUserClosed = YES;
        gReuseSearchDragClose = YES;   // r17：下拉关闭保持往下收；r22：往下 + 缩小 + 淡出
        UIButton *b = gReuseSearchSheetCancel;
        __weak UIViewController *wvc = vc;
        ReuseSearchSheetPreClose(^{   // r22：先播完动画再交给微信
            if (b) [b sendActionsForControlEvents:UIControlEventTouchUpInside];
            else [wvc.presentingViewController dismissViewControllerAnimated:YES completion:nil];
        });
        return;
    }
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:1.0 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        ReuseSearchSheetSetTY(vc, 0);
        gReuseSearchSheetDim.alpha = 1;
    } completion:nil];
}
@end
// 弹出完成后调用：把整页搜索改成悬浮卡片。under = 垫在面板下面的图（聊天页截图），可为空。
void ReuseSearchSheetRestyle(UIViewController *vc, UIView *under, BOOL native) {
    @try { ReuseSearchResultTapInstall(); } @catch (__unused NSException *e) {}   // r24
    UIView *v = vc.view, *c = v.superview;
    if (!v || !c) { ReuseDiagLog(@"search sheet: no container, keep full page"); return; }
    UIView *topCover = nil;   // r18
    @try {
        ReuseDiagLog([NSString stringWithFormat:@"search sheet restyle %@ container=%@", NSStringFromClass([vc class]), NSStringFromClass([c class])]);
        gReuseSearchSheetVC = vc;
        gReuseSearchSheetNative = native;
        gReuseSearchUserClosed = NO;
        ReuseSearchReopenHide();
        gReuseSearchSheetOYSet = NO;
        ReuseSearchOwnTeardown(NO);   // r21：上一次的自己搜索框状态清掉（这次重新量）
        [gReuseSearchSheetDim removeFromSuperview];
        [gReuseSearchSheetBg removeFromSuperview];
        [gReuseSearchSheetGrab removeFromSuperview];
        // r18：截图还盖在窗口最上面（打开前一直盖着）：面板下面垫一张同样的图，上面那张等打开动画开始时淡出
        if (under && under == gReuseSearchCover && gReuseSearchCoverHold && under.window && [under isKindOfClass:[UIImageView class]] && ((UIImageView *)under).image) {
            topCover = under;
            under = [[UIImageView alloc] initWithImage:((UIImageView *)topCover).image];
        }
        if (under) { [under removeFromSuperview]; under.frame = c.bounds; under.userInteractionEnabled = NO; [c insertSubview:under belowSubview:v]; }
        UIView *dim = [[UIView alloc] initWithFrame:c.bounds];
        dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.22];
        dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        dim.userInteractionEnabled = YES;   // 挡住面板外的点击
        [c insertSubview:dim belowSubview:v];
        gReuseSearchSheetDim = dim;
        // 玻璃卡片放在搜索页后面（不在搜索页里面，不会被微信重设/清掉）
        UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:ReuseSearchPanelGlassEffect()];
        ReuseSearchPanelGlassApply(bg);   // r26：和子页卡片同一套
        bg.tag = kReuseTagSheetBg;
        bg.userInteractionEnabled = NO;
        bg.clipsToBounds = YES;
        bg.layer.cornerCurve = kCACornerCurveContinuous;
        [c insertSubview:bg belowSubview:v];
        gReuseSearchSheetBg = bg;
        UIView *grab = [[UIView alloc] initWithFrame:CGRectZero];
        grab.tag = kReuseTagSheetGrab;
        grab.backgroundColor = [UIColor tertiaryLabelColor];
        grab.layer.cornerRadius = 2.5;
        grab.userInteractionEnabled = NO;
        [c addSubview:grab];
        gReuseSearchSheetGrab = grab;
        BOOL hasPan = NO;
        for (UIGestureRecognizer *gr in v.gestureRecognizers) if (gr.delegate == (id)[ReuseSearchSheetPan shared]) hasPan = YES;
        if (!hasPan) {
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:[ReuseSearchSheetPan shared] action:@selector(onPan:)];
            pan.delegate = [ReuseSearchSheetPan shared];
            pan.cancelsTouchesInView = YES;
            [v addGestureRecognizer:pan];
        }
        ReuseSearchSheetStyle(vc);   // 取消 -> 玻璃 ✕
        gReuseSearchRootCount = ReuseSearchFindNav(vc).viewControllers.count;
        gReuseSearchLastSub = nil;
        ReuseSearchSheetBarLayout(vc);
        ReuseSearchSheetClear(vc);
        ReuseSearchSheetApplyFrame(vc);
        @try { [v layoutIfNeeded]; ReuseSearchOwnFieldSetup(vc); } @catch (NSException *eo) { ReuseDiagLog([NSString stringWithFormat:@"search own field setup fail %@", eo.name]); ReuseSearchOwnTeardown(YES); }   // r21
        ReuseSearchSheetField(vc);
        ReuseSearchSwipeInstall(v);   // r17：面板右滑返回（开关默认关，关着时手势不接触摸）
        @try { ReuseSearchHideCancel(vc); ReuseSearchSheetFitRow(vc); ReuseSearchSheetBarLayout(vc); } @catch (__unused NSException *e2) {}
        // r18：动画开始前同步做一遍搜索栏进胶囊/清底（先让微信布局完），键盘先收着
        @try {
            [v layoutIfNeeded];
            UITextField *ftf = ReuseFindTextField(v, 14);
            if (ftf.isFirstResponder) { [ftf resignFirstResponder]; ReuseDiagLog(@"search open focus held (resigned)"); }
            ReuseSearchSheetOpenPrep(vc);
        } @catch (__unused NSException *e3) {}
        // r17：进场按「打开/关闭动画」：浮现 = 从 0.92、下移 40、透明弹出；弹簧 = 从 0.7 带回弹放大。暗层一起淡入。
        NSInteger style = ReuseSearchPanelAnimStyle();
        gReuseSearchSheetAnimating = YES;
        dim.alpha = 0;
        __weak UIViewController *wvc = vc;
        BOOL focusHeld = gReuseSearchFocusHold;
        void (^openDone)(BOOL) = ^(__unused BOOL f) {
            gReuseSearchSheetAnimating = NO;
            UIViewController *sv = wvc;
            if (sv) { ReuseSearchSheetSetFx(sv, 1, 0, 0); ReuseSearchSheetSetAlpha(sv, 1); }
            // r18：动画完了才聚焦（键盘这时才升起）
            if (focusHeld) {
                int blocked = gReuseSearchFocusBlocked;
                gReuseSearchFocusHold = NO;
                if (sv && sv.view.window && !sv.isBeingDismissed && gReuseSearchSheetVC == sv) ReuseSearchFixCursor(sv);
                ReuseDiagLog([NSString stringWithFormat:@"search open focus after anim blocked=%d", blocked]);
            }
        };
        // r18：上面那张截图和暗层淡入一起淡出（约 0.2 秒）后去掉；之后 gReuseSearchCover 指向面板下面垫的那张
        if (topCover) {
            gReuseSearchCoverHold = NO;
            CFTimeInterval held = CACurrentMediaTime() - gReuseSearchCoverAt;
            ReuseDiagLog([NSString stringWithFormat:@"search open cover held=%.2f", held]);
            UIView *u2 = under;
            gReuseSearchCover = u2;
            [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ topCover.alpha = 0; } completion:^(__unused BOOL f) { [topCover removeFromSuperview]; }];
        }
        if (style == 1) {
            ReuseSearchSheetSetFx(vc, 0.7, 0, 0);
            ReuseSearchSheetSetAlpha(vc, 0);
            [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
                ReuseSearchSheetSetAlpha(vc, 1);
            } completion:nil];
            [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{ dim.alpha = 1; } completion:nil];
            [UIView animateWithDuration:0.55 delay:0 usingSpringWithDamping:0.62 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                ReuseSearchSheetSetFx(vc, 1, 0, 0);
            } completion:openDone];
        } else {
            ReuseSearchSheetSetFx(vc, 0.92, 0, 40);
            ReuseSearchSheetSetAlpha(vc, 0);
            [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                ReuseSearchSheetSetFx(vc, 1, 0, 0);
                ReuseSearchSheetSetAlpha(vc, 1);
                dim.alpha = 1;
            } completion:openDone];
        }
        // r18：兜底（1 秒）：动画完成回调没来也放开焦点、去掉上面的截图
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (topCover.superview) { [topCover removeFromSuperview]; ReuseDiagLog(@"search open cover fallback removed"); }
            UIViewController *sv = wvc;
            if (focusHeld && gReuseSearchFocusHold && gReuseSearchFocusVC == sv) {
                gReuseSearchFocusHold = NO;
                if (sv.view.window && gReuseSearchSheetVC == sv) ReuseSearchFixCursor(sv);
                ReuseDiagLog(@"search open focus fallback");
            }
        });
        ReuseDiagLog([NSString stringWithFormat:@"search sheet open anim=%ld radius=%.0f", (long)style, ReuseSearchSheetRadius()]);
        ReuseDiagLog([NSString stringWithFormat:@"search sheet frame=%@ oy=%.1f", NSStringFromCGRect(v.frame), gReuseSearchSheetOY]);
        ReuseSearchSheetKeep(1000000);   // r13：面板开着就一直保持（关掉自动停）
        [[ReuseSearchSheetTicker shared] start];
        // 诊断：列出还可能挡住玻璃的大块视图
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *rv = gReuseSearchSheetVC.view;
            if (!rv || !ReuseDiagVerbose()) return;   // 0.0-8：详细诊断
            NSMutableString *ms = [NSMutableString stringWithString:@"search sheet layers:"];
            NSMutableArray *st = [NSMutableArray arrayWithObject:rv]; int n = 0, gd = 0;
            while (st.count && n < 14 && gd++ < 1500) {
                UIView *x = st.lastObject; [st removeLastObject];
                [st addObjectsFromArray:x.subviews];
                if (x.hidden || x.bounds.size.width < rv.bounds.size.width * 0.6 || x.bounds.size.height < 100) continue;
                CGFloat a = x.backgroundColor ? CGColorGetAlpha(x.backgroundColor.CGColor) : 0;
                [ms appendFormat:@" %@(%.0fx%.0f a=%.2f%@)", NSStringFromClass([x class]), x.bounds.size.width, x.bounds.size.height, a, x.layer.contents ? @" img" : @""]; n++;
            }
            ReuseDiagLog(ms);
        });
    } @catch (NSException *e) {
        ReuseDiagLog([NSString stringWithFormat:@"search sheet restyle fail %@", e.reason]);
        ReuseSearchOwnTeardown(YES);   // r21
        gReuseSearchSheetAnimating = NO;   // r17
        gReuseSearchFocusHold = NO;        // r18：焦点、截图都放开
        if (gReuseSearchCoverHold) ReuseSearchCoverForget();
        if (topCover) { if (under && under != topCover) [under removeFromSuperview]; [topCover removeFromSuperview]; if (gReuseSearchCover != topCover) ReuseSearchCoverForget(); }
        ReuseSearchSheetSetAlpha(vc, 1);
        ReuseSearchSheetSetTY(vc, 0);
        v.layer.mask = nil;
        v.frame = c.bounds;
        [gReuseSearchSheetDim removeFromSuperview]; gReuseSearchSheetDim = nil;
        [gReuseSearchSheetBg removeFromSuperview]; gReuseSearchSheetBg = nil;
        [gReuseSearchSheetGrab removeFromSuperview]; gReuseSearchSheetGrab = nil;
        gReuseSearchSheetVC = nil;
    }
}
// 0.0-8 B7：面板关闭时把面板的全局状态一次复位（原来就在 ReuseSearchSheetForget 里的那些，外加下次打开本来也会重设的几项）。
// 不碰：「回到查找」要用的 gReuseSearchLastCategory / gReuseSearchUserClosed、聊天截图（另有延时拿掉）、左上角按钮模式（按钮对象留着复用）。
static void ReuseSearchResetGlobals(void) {
    [gReuseSearchSheetDim removeFromSuperview]; gReuseSearchSheetDim = nil;
    [gReuseSearchSheetBg removeFromSuperview]; gReuseSearchSheetBg = nil;
    [gReuseSearchSheetGrab removeFromSuperview]; gReuseSearchSheetGrab = nil;
    [[ReuseSearchSheetTicker shared] stop];
    ReuseSearchPanelSettingsHide(NO);   // r17
    gReuseSearchSheetAnimating = NO; gReuseSearchDragClose = NO;
    gReuseSearchFocusHold = NO;   // r18
    [gReuseSearchBack removeFromSuperview]; [gReuseSearchClose removeFromSuperview]; [gReuseSearchRightProxy removeFromSuperview];
    gReuseSearchBack.transform = CGAffineTransformIdentity; gReuseSearchClose.transform = CGAffineTransformIdentity; gReuseSearchRightProxy.transform = CGAffineTransformIdentity;
    gReuseSearchBack.alpha = 1; gReuseSearchClose.alpha = 1; gReuseSearchRightProxy.alpha = 1; gReuseSearchRightProxy.hidden = YES;
    [gReuseSearchSubBg removeFromSuperview]; gReuseSearchSubBg = nil;
    gReuseSearchSubVC = nil; gReuseSearchLastSub = nil; gReuseSearchRootCount = 0;
    ReuseSearchOwnTeardown(NO);   // r21
    gReuseSearchSheetVC = nil;
    gReuseSearchSheetNative = NO;
    gReuseSearchSheetOYSet = NO; gReuseSearchSubOYSet = NO;   // 下次打开重新量（Restyle 本来也会重设）
    gReuseSearchFitBusy = NO;
    gReuseSearchRightTop = nil;
}
void ReuseSearchSheetForget(void) {
    // r16：面板不是我们关的（「定位到聊天位置」时微信自己退回聊天页）：聊天页上给一个「回到查找」
    if (gReuseSearchSheetVC && !gReuseSearchUserClosed && gReuseSearchLastCategory.length && ReuseSearchPanelEnabled()) {
        UIWindow *w = gReuseSearchSheetVC.view.window ?: gReuseSearchChatVC.view.window;
        if (!w) for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) if ([sc isKindOfClass:[UIWindowScene class]]) { for (UIWindow *x in ((UIWindowScene *)sc).windows) if (x.isKeyWindow) w = x; }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchReopenShow(w, nil); });
    }
    ReuseSearchResetGlobals();   // 0.0-8 B7
}
// r22：关完直接落在聊天页：在弹出搜索页的那个导航（presenting 的导航，没有就群详情所在的导航）里从上往下找 BaseMsgContentViewController，
// popToViewController:animated:NO 过去（聊天信息页照常被 pop 掉）。找不到才走原来的（记下的聊天页 / pop 一层）。
// 这一步在 dismiss 的完成回调里做（之前紧跟在无动画 dismiss 后面同步 pop，搜索页还没关完，pop 没生效 → 停在「聊天信息」页）。
void ReuseSearchCloseToChatNav(UINavigationController *pn, NSString *why) {
    UIViewController *info = gReuseSearchInfoVC;
    UIViewController *chat = gReuseSearchChatVC;
    UINavigationController *nav = pn ?: info.navigationController;
    gReuseSearchShown = NO;
    gReuseSearchInfoVC = nil;
    gReuseSearchSheet = NO;
    gReuseSearchPreClosed = NO;
    ReuseSearchSheetForget();
    if (!nav) { ReuseSearchCoverForget(); return; }   // r18：截图不能留在窗口上
    ReuseDiagLog(why);
    NSArray *vcs = nav.viewControllers;
    NSUInteger before = vcs.count;
    UIViewController *target = nil;
    for (NSInteger i = (NSInteger)vcs.count - 1; i >= 0 && !target; i--) if (ReuseSearchIsChatVC(vcs[(NSUInteger)i])) target = vcs[(NSUInteger)i];
    if (!target && chat && [vcs containsObject:chat]) target = chat;
    @try {
        if (target) { if (nav.topViewController != target) [nav popToViewController:target animated:NO]; }
        else if (info && [vcs containsObject:info]) [nav popViewControllerAnimated:NO];
    } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"search close pop fail %@", e.reason]); }
    NSUInteger popped = before >= nav.viewControllers.count ? before - nav.viewControllers.count : 0;
    ReuseDiagLog([NSString stringWithFormat:@"search close target=%@ popped=%lu anim=%@ top=%@", target ? NSStringFromClass([target class]) : @"none(fallback)", (unsigned long)popped,
        gReuseSearchCloseAnim ?: @"none", NSStringFromClass([nav.topViewController class])]);
    gReuseSearchCloseAnim = nil;
    if (target && nav.topViewController != target) {
        // 还在过渡里没 pop 掉：下一轮再试一次（截图还盖着）
        __weak UINavigationController *wn = nav; __weak UIViewController *wt = target;
        dispatch_async(dispatch_get_main_queue(), ^{
            UINavigationController *n2 = wn; UIViewController *t2 = wt;
            if (n2 && t2 && n2.topViewController != t2 && [n2.viewControllers containsObject:t2]) {
                [n2 popToViewController:t2 animated:NO];
                ReuseDiagLog([NSString stringWithFormat:@"search close target retry top=%@", NSStringFromClass([n2.topViewController class])]);
            }
        });
    }
    [nav setNavigationBarHidden:gReuseSearchNavWasHidden animated:NO];
    dispatch_async(dispatch_get_main_queue(), ^{ dispatch_async(dispatch_get_main_queue(), ^{ ReuseSearchCoverForget(); gReuseSearchCoverImg = nil; ReuseDiagLog(@"search close cover removed"); }); });   // r22：等重试那一轮之后再拿掉
}
void ReuseSearchCloseToChat(NSString *why) { ReuseSearchCloseToChatNav(nil, why); }
void ReuseSearchWatch(int left) {
    UIViewController *info = gReuseSearchInfoVC;
    UINavigationController *nav = info.navigationController;
    if (!info || !nav || ![nav.viewControllers containsObject:info]) { gReuseSearchShown = NO; return; }
    BOOL covered = info.presentedViewController != nil || nav.presentedViewController != nil || nav.topViewController != info;
    if (gReuseSearchShown && !covered && !nav.transitionCoordinator) {
        ReuseSearchCloseToChat(@"search closed, back to chat");
        return;
    }
    if (left <= 0) { ReuseSearchCoverForget(); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchWatch(left - 1); });
}
// 在页面里的列表中找到某行（任一 label 文字包含给定文字之一），模拟点击。
BOOL ReuseTapInfoRowWithText(UIViewController *page, NSArray *texts) {
    UITableView *tv = nil;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:page.view];
    while (stack.count && !tv) {
        UIView *v = stack.firstObject; [stack removeObjectAtIndex:0];
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
        [stack addObjectsFromArray:v.subviews];
    }
    if (!tv) { ReuseDiagLog(@"search: info has no tableView"); return NO; }
    [tv reloadData];
    [tv layoutIfNeeded];
    NSInteger secs = tv.numberOfSections, total = 0;
    for (NSInteger sct = 0; sct < secs; sct++) {
        NSInteger rows = [tv numberOfRowsInSection:sct];
        for (NSInteger r = 0; r < rows; r++, total++) {
            NSIndexPath *ip = [NSIndexPath indexPathForRow:r inSection:sct];
            UITableViewCell *c = [tv cellForRowAtIndexPath:ip];
            if (!c) {
                [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                [tv layoutIfNeeded];
                c = [tv cellForRowAtIndexPath:ip];
            }
            if (!c) continue;
            NSMutableArray *ls = [NSMutableArray arrayWithObject:c];
            BOOL hit = NO;
            while (ls.count && !hit) {
                UIView *v = ls.lastObject; [ls removeLastObject];
                [ls addObjectsFromArray:v.subviews];
                if (![v isKindOfClass:[UILabel class]]) continue;
                NSString *t = [(UILabel *)v text];
                for (NSString *want in texts) if (t.length && [t containsString:want]) { hit = YES; break; }
            }
            if (!hit) continue;
            ReuseDiagLog([NSString stringWithFormat:@"search: tap info row s=%ld r=%ld", (long)sct, (long)r]);
            if ([tv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
                [tv.delegate tableView:tv didSelectRowAtIndexPath:ip];
                return YES;
            }
            ReuseDiagLog(@"search: delegate lacks didSelectRow");
            return NO;
        }
    }
    ReuseDiagLog([NSString stringWithFormat:@"search: row not found secs=%ld rows=%ld", (long)secs, (long)total]);
    return NO;
}
