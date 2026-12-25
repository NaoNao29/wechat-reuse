// WCGlow · JumpLatest
// 0.1-2u 第 3 项：聊天页「回到最新消息」按钮（tag 74，WCGlowJumpLatest，默认关）。
//   BaseMsgContentViewController 视图上加一个 44pt 圆形液态玻璃按钮（WCGLiquidGlassEffect，没有 = 系统薄材质模糊；tag 9498），SF Symbol chevron.down，
//   按下缩放 / 提亮用 WCGPressAnimAttach（和聊天页浮层按钮同一套）。
//   位置：输入栏（WCGChatToolOf，MMInputToolView）上边往上 10pt，右边和加号（WCGPlusFind）右边对齐（找不到加号 = 视图右边 − 12）；
//     跟着输入栏走：消息表格 layoutSubviews（滚动每帧、键盘弹起时微信改表格）、输入栏 layoutSubviews（变高）、键盘 WillChangeFrame（跟键盘同一段动画）都重新定位。
//   显示：消息表格离底部的距离 dist = contentSize.h − contentOffset.y − bounds.h + adjustedContentInset.bottom；> 聊天页高（约一屏）淡入，< 40 淡出，中间保持（不抖）。
//   点按：滚到最后一个有行的 section 的最后一行（UITableViewScrollPositionBottom，动画）+ 轻触觉。
//   避让微信自己的「N条新消息」胶囊（诊断 `chat new msg pill`）：聊天页里（不进消息表格）看得见的 UILabel / UIButton 文字含「条新消息」「有人@我」「@了你」，
//     取它的胶囊（往上 ≤3 层、高 22–56、宽 40–280），和按钮区域（外扩 6pt）重叠 → 按钮挪到胶囊上面 8pt。扫描显示中最多 0.5 秒一次。
//   只用公开 API（UIScrollView / UITableView / UIVisualEffectView / UIImpactFeedbackGenerator），找表格 = 聊天页视图里最高的整宽 UITableView（同 ChatGlass）。
//   幂等：按钮挂在聊天页上（关联对象），每次只核对；开关关掉（设置页拨开关 / 下次进聊天页）就拿掉。查找面板卡片里的聊天页不装。
//   诊断（变了才记、限频）：`jump btn show=0|1 dist= h=`、`jump btn pill cls= frame=`（每类一次）、`jump btn tap row=`（限次）。

#import "WCG.h"

static BOOL WCGJumpLatestRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyJumpLatest]; }
BOOL WCGJumpLatestEnabled(void) { WCG_PREF_CACHED(BOOL, WCGJumpLatestRead()); }

@interface WCGJumpButton : UIButton
@property (nonatomic, weak) UITableView *wcgTable;
@property (nonatomic, weak) UIView *wcgTool;
@property (nonatomic, weak) UIView *wcgPlus;
@property (nonatomic, weak) UIView *wcgPill;
@property (nonatomic, weak) UIViewController *wcgVC;
@property (nonatomic, assign) BOOL wcgShown;
@property (nonatomic, assign) CFTimeInterval wcgPillAt;
@end

static char kWCGJumpBtnKey;    // 聊天页上：WCGJumpButton
static char kWCGJumpOwnerKey;  // 表格 / 输入栏上：WCGWeakBox（view = 聊天页视图）
static int gWCGJumpLogN = 0;
static CFTimeInterval gWCGJumpLogAt = 0;

static void WCGJumpLogShow(BOOL show, CGFloat dist, CGFloat h) {   // 变了才记；限频（1 秒一次、整个运行最多 60 条）
    CFTimeInterval now = CACurrentMediaTime();
    if (gWCGJumpLogN >= 60 || now - gWCGJumpLogAt < 1.0) return;
    gWCGJumpLogN++; gWCGJumpLogAt = now;
    WCGDiagLog([NSString stringWithFormat:@"jump btn show=%d dist=%.0f h=%.0f", show, dist, h]);
}

static UITableView *WCGJumpTableOf(UIViewController *vc) {
    UIView *iv = vc.view;
    CGFloat W = iv.bounds.size.width;
    UITableView *best = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[iv, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 800) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if ([x isKindOfClass:[UITableView class]]) {
            UITableView *t = (UITableView *)x;
            if (!t.hidden && t.bounds.size.width >= W * 0.9 && (!best || t.bounds.size.height > best.bounds.size.height)) best = t;
            continue;
        }
        if (d >= 6 || [x isKindOfClass:[UIScrollView class]]) continue;
        for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    return best;
}
static void WCGJumpMark(UIView *v, UIViewController *vc) {
    if (!v) return;
    WCGWeakBox *b = objc_getAssociatedObject(v, &kWCGJumpOwnerKey);
    if (b.view == vc.view) return;
    b = [WCGWeakBox new]; b.view = vc.view;
    objc_setAssociatedObject(v, &kWCGJumpOwnerKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL WCGJumpVisibleIn(UIView *x, UIView *root) {
    if (!x.window) return NO;
    for (UIView *y = x; y && y != root; y = y.superview) if (y.hidden || y.alpha < 0.01) return NO;
    return YES;
}
static BOOL WCGJumpPillText(NSString *t) {
    if (t.length == 0 || t.length > 24) return NO;
    return [t containsString:@"条新消息"] || [t containsString:@"有人@我"] || [t containsString:@"@了你"];
}
// 微信「N条新消息」胶囊（聊天页坐标）；没有 = CGRectNull
static CGRect WCGJumpPillRect(UIViewController *vc, WCGJumpButton *b) {
    UIView *iv = vc.view;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - b.wcgPillAt >= 0.5) {
        b.wcgPillAt = now;
        UIView *found = nil;
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[iv, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 600 && !found) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x == b || x.hidden || x.alpha < 0.01) continue;
            NSString *t = nil;
            if ([x isKindOfClass:[UILabel class]]) t = ((UILabel *)x).text;
            else if ([x isKindOfClass:[UIButton class]]) t = [(UIButton *)x titleForState:UIControlStateNormal] ?: ((UIButton *)x).titleLabel.text;
            if (WCGJumpPillText(t)) {   // 0.1-2x：只要下半屏那个（上面那个「N条新消息」是跳到第一条未读的，不动）
                CGRect fr = [x convertRect:x.bounds toView:iv];
                if (CGRectGetMidY(fr) > iv.bounds.size.height * 0.5) { found = x; break; }
            }
            if (d >= 9 || [x isKindOfClass:[UIScrollView class]]) continue;   // 消息表格里的「以下为新消息」不算
            for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
        }
        UIView *host = found;
        if (found && ![found isKindOfClass:[UIButton class]]) {
            UIView *y = found.superview;
            for (int k = 0; y && y != iv && k < 3; k++, y = y.superview) {
                CGSize z = y.bounds.size;
                if (z.height >= 22 && z.height <= 56 && z.width >= 40 && z.width <= 280) { host = y; break; }
            }
        }
        b.wcgPill = host;
        if (host) {
            CGRect r = [host convertRect:host.bounds toView:iv];
            WCGDiagOnChange([NSString stringWithFormat:@"jump btn pill cls=%@", NSStringFromClass(object_getClass(host))],
                            [NSString stringWithFormat:@"jump btn pill cls=%@ frame=%@", NSStringFromClass(object_getClass(host)), NSStringFromCGRect(r)]);
        }
    }
    UIView *p = b.wcgPill;
    if (!p || ![p isDescendantOfView:iv] || !WCGJumpVisibleIn(p, iv)) return CGRectNull;
    return [p convertRect:p.bounds toView:iv];
}

// 0.1-2y 第 1 项：微信下方「N条新消息」胶囊（UIButton {{325,770},{115,40}}）。0.1-2x 用 transform 平移，设备诊断 `pill stack dx=-18 dy=46 … dx=-540 dy=1380`
//   = 每次累加（微信按带 transform 的 frame 再布局）→ 跑飞 + 刷屏。现在：transform 是单位时直接设 frame（绝对位置，幂等）：右边 = right、底边 = bottom
//   （bottom 由调用方给 = @我胶囊上边 − 8；@我胶囊不显示 = @我胶囊本来的位置）。它的 transform 不是单位（微信在做动画）= 这次不动。
//   诊断 `pill stack frame= h=`（目标变了才记）、`pill stack skip why=anim`（一次）。
// 0.1-2z 第 2 项：宽 = @我胶囊的宽（它显示时）；不显示 = 微信自己的宽（我们改宽之前记下的；微信自己再排成别的宽就当新的原宽）
static char kWCGPillNatWKey, kWCGPillOurWKey;
static CGRect WCGJumpPillPlace(UIViewController *vc, UIView *p, CGFloat right, CGFloat bottom, CGFloat matchW) {
    UIView *iv = vc.view, *sup = p.superview;
    if (!sup) return CGRectNull;
    if (!CGAffineTransformIsIdentity(p.transform)) {
        WCGDiagOnChange(@"pill stack skip", @"pill stack skip why=anim");
        return [p convertRect:p.bounds toView:iv];
    }
    CGSize z = p.bounds.size;
    NSNumber *ourW = objc_getAssociatedObject(p, &kWCGPillOurWKey), *natW = objc_getAssociatedObject(p, &kWCGPillNatWKey);
    CGFloat nat = z.width;
    if (ourW && natW && fabs(z.width - ourW.doubleValue) <= 0.5) nat = natW.doubleValue;
    else objc_setAssociatedObject(p, &kWCGPillNatWKey, @(z.width), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    z.width = matchW > 1 ? matchW : nat;
    if (!ourW || fabs(ourW.doubleValue - z.width) > 0.01) objc_setAssociatedObject(p, &kWCGPillOurWKey, @(z.width), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGRect ti = CGRectMake(round(right - z.width), round(bottom - z.height), z.width, z.height);   // vc.view 坐标
    CGRect ts = [iv convertRect:ti toView:sup];
    CGRect f = p.frame;
    if (fabs(f.origin.x - ts.origin.x) > 0.5 || fabs(f.origin.y - ts.origin.y) > 0.5 || fabs(f.size.width - ts.size.width) > 0.5 || fabs(f.size.height - ts.size.height) > 0.5) p.frame = ts;
    static CGRect last;
    if (!CGRectEqualToRect(last, ti)) { last = ti; WCGDiagLog([NSString stringWithFormat:@"pill stack frame=%@ h=%.0f", NSStringFromCGRect(ti), z.height]); }
    return ti;
}

// 0.1-2w 第 5 项：设备诊断 `chat new msg pill cands | … | WCGJumpButton{{378, -54}, {44, 44}} h=1`：按钮 y = −54 → 算出来的输入栏上边 = 0。
//   原因（诊断证实）：WCGChatToolOf 拿到的 MMInputToolView 是整屏高的视图（`plus find … frame={{390, 878}, …}` 是加号在它里面的坐标；
//   真正的按钮行容器 `InputToolContainerView{{0, 866}, {440, 90}}` 在它里面），用它的上边就是 0 → 按钮在屏幕上面、又被「y < 安全区顶 → 不显示」挡掉，
//   所以一直看不到、点不到。现在输入栏上边 = 从加号往上找（到 MMInputToolView 为止，不含）最高一层宽 ≥ 0.8 屏宽、高 ≤ 0.6 屏高的祖先的上边
//   （设备上就是 InputToolContainerView；表情 / 加号面板打开时它连面板一起变高 = 面板上边）；找不到 = 加号上边 − 12；
//   没有加号 = MMInputToolView 不是整屏高时用它，否则屏幕底 − 安全区 − 56。诊断 `jump btn anchor via=row:<类>|plus|tool|fallback top= H=`（每种来源记一次）。
static CGFloat WCGJumpBarTop(UIViewController *vc, WCGJumpButton *b, NSString **via) {
    UIView *iv = vc.view;
    CGFloat H = iv.bounds.size.height, W = iv.bounds.size.width;
    UIView *tool = b.wcgTool, *plus = b.wcgPlus;
    CGFloat top = H - iv.safeAreaInsets.bottom - 56;
    NSString *v = @"fallback";
    if (plus && plus.window && !plus.hidden && [plus isDescendantOfView:iv]) {
        UIView *row = nil;
        for (UIView *a = plus.superview; a && a != iv && a != tool; a = a.superview) {
            CGRect f = [a convertRect:a.bounds toView:iv];
            if (f.size.width >= W * 0.8 && f.size.height <= H * 0.6 && f.size.height >= 30) row = a;
        }
        if (row) { top = CGRectGetMinY([row convertRect:row.bounds toView:iv]); v = [@"row:" stringByAppendingString:NSStringFromClass([row class])]; }
        else { top = CGRectGetMinY([plus convertRect:plus.bounds toView:iv]) - 12; v = @"plus"; }
    } else if (tool && tool.window && !tool.hidden) {
        CGRect tf = [tool convertRect:tool.bounds toView:iv];
        if (tf.size.height <= H * 0.6) { top = CGRectGetMinY(tf); v = @"tool"; }
    }
    if (!isfinite(top) || top < iv.safeAreaInsets.top + 60 || top > H) { top = H - iv.safeAreaInsets.bottom - 56; v = [v stringByAppendingString:@"!clamp"]; }
    if (via) *via = v;
    WCGDiagOnChange([NSString stringWithFormat:@"jump btn anchor via=%@", v], [NSString stringWithFormat:@"jump btn anchor via=%@ top=%.0f H=%.0f", v, top, H]);   // 每种来源记一次
    return top;
}
@implementation WCGJumpButton
- (void)wcgTap {
    @try {
        UITableView *tv = self.wcgTable;
        if (!tv) return;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        NSInteger ns = tv.numberOfSections;
        for (NSInteger s = ns - 1; s >= 0; s--) {
            NSInteger n = [tv numberOfRowsInSection:s];
            if (n <= 0) continue;
            [tv scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:n - 1 inSection:s] atScrollPosition:UITableViewScrollPositionBottom animated:YES];
            static int tn = 0;
            if (tn++ < 5) WCGDiagLog([NSString stringWithFormat:@"jump btn tap row=%ld/%ld", (long)s, (long)(n - 1)]);
            return;
        }
    } @catch (__unused NSException *e) {}
}
@end

static BOOL WCGJumpAnyOn(void) { return WCGJumpLatestEnabled() || WCGAtMeEnabled(); }   // 0.1-2w：@我提示也用这套定位 / 滚动跟随
static void WCGJumpRemove(UIViewController *vc) {
    WCGAtMeRemove(vc);   // 0.1-2w
    WCGJumpButton *b = objc_getAssociatedObject(vc, &kWCGJumpBtnKey);
    if (!b) return;
    [b removeFromSuperview];
    objc_setAssociatedObject(vc, &kWCGJumpBtnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static WCGJumpButton *WCGJumpEnsure(UIViewController *vc) {
    if (!vc.isViewLoaded) return nil;
    if (!WCGJumpAnyOn() || WCGSearchEmbedChatHostFor(vc.view) || [vc.parentViewController isKindOfClass:[WCGSearchCardHost class]]) { WCGJumpRemove(vc); return nil; }
    if (!vc.view.window) return objc_getAssociatedObject(vc, &kWCGJumpBtnKey);
    WCGJumpButton *b = objc_getAssociatedObject(vc, &kWCGJumpBtnKey);
    if (!b) {
        const CGFloat S = 44;
        b = [WCGJumpButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(0, 0, S, S);
        b.tag = kWCGTagJumpLatest;
        b.alpha = 0; b.hidden = YES;
        b.wcgVC = vc;
        b.accessibilityLabel = @"回到最新消息";
        UIVisualEffect *eff = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        UIVisualEffectView *g = [[UIVisualEffectView alloc] initWithEffect:eff];
        g.frame = b.bounds;
        g.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        g.userInteractionEnabled = NO;
        g.clipsToBounds = YES;
        g.layer.cornerRadius = S / 2.0;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        [b addSubview:g];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.down" withConfiguration:cfg]];
        iv.tintColor = [UIColor labelColor];
        iv.contentMode = UIViewContentModeCenter;
        iv.frame = b.bounds;
        iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        iv.userInteractionEnabled = NO;
        [b addSubview:iv];
        b.layer.shadowColor = [UIColor blackColor].CGColor;
        b.layer.shadowOpacity = 0.12;
        b.layer.shadowRadius = 8;
        b.layer.shadowOffset = CGSizeMake(0, 2);
        [b addTarget:b action:@selector(wcgTap) forControlEvents:UIControlEventTouchUpInside];
        WCGPressAnimAttach(b, @[b]);
        objc_setAssociatedObject(vc, &kWCGJumpBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGDiagOnChange(@"jump btn install", [NSString stringWithFormat:@"jump btn install glass=%d", WCGLiquidGlassEffect() != nil]);
    }
    if (b.superview != vc.view) [vc.view addSubview:b];
    UITableView *tv = b.wcgTable;
    if (!tv || ![tv isDescendantOfView:vc.view]) { tv = WCGJumpTableOf(vc); b.wcgTable = tv; }
    WCGJumpMark(tv, vc);
    UIView *tool = b.wcgTool;
    if (!tool || !tool.window || ![tool isDescendantOfView:vc.view]) { tool = WCGChatToolOf(vc); b.wcgTool = tool; b.wcgPlus = nil; }
    WCGJumpMark(tool, vc);
    if (tool && (!b.wcgPlus || ![b.wcgPlus isDescendantOfView:tool])) { @try { b.wcgPlus = WCGPlusFind(tool, NULL); } @catch (__unused NSException *e) {} }
    return b;
}
static void WCGJumpUpdate(UIViewController *vc) {
    WCGJumpButton *b = WCGJumpEnsure(vc);
    if (!b || !vc.view.window) return;
    UIView *iv = vc.view;
    UITableView *tv = b.wcgTable;
    CGFloat H = iv.bounds.size.height, W = iv.bounds.size.width;
    CGFloat dist = 0;
    BOOL jumpOn = WCGJumpLatestEnabled(), atOn = WCGAtMeEnabled();   // 0.1-2w：按钮对象两个功能都用（定位 / 跟随），关着的只是不显示
    BOOL want = b.wcgShown;
    if (!tv || !tv.window || !jumpOn) want = NO;
    else {
        dist = tv.contentSize.height - tv.contentOffset.y - tv.bounds.size.height + tv.adjustedContentInset.bottom;
        if (dist > H) want = YES;
        else if (dist < 40) want = NO;
    }
    // 位置：输入栏上边往上 10pt，右边对齐加号
    const CGFloat S = 44;
    UIView *plus = b.wcgPlus;
    CGFloat right = W - 12;
    NSString *anchorVia = nil;
    CGFloat barTop = WCGJumpBarTop(vc, b, &anchorVia);
    if (plus && plus.window && !plus.hidden) right = CGRectGetMaxX([plus convertRect:plus.bounds toView:iv]);
    // 0.1-2x 第 1 项：按钮水平居中、输入栏上边往上 10；右侧一列（从下往上）= 微信「N条新消息」胶囊 → @我胶囊 → 回到原位
    CGRect r = CGRectMake(round(W / 2.0 - S / 2.0), round(barTop - 10 - S), S, S);
    CGFloat stackBottom = round(barTop - 10);
    // 0.1-2y 第 1 项：右侧一列（从下往上）= @我胶囊 → 微信「N条新消息」胶囊（右边对齐、间距 8）→ 回到原位
    __block CGRect pr = WCGJumpPillRect(vc, b);
    UIView *pill = b.wcgPill;
    CGFloat (^placePill)(CGFloat) = ^CGFloat(CGFloat y) {
        if (CGRectIsNull(pr) || !pill) return y;
        pr = WCGJumpPillPlace(vc, pill, right, y, atOn ? WCGAtMePillShownWidth(vc) : 0);
        return CGRectIsNull(pr) ? y : round(CGRectGetMinY(pr) - 8);
    };
    if (atOn) { @try { WCGAtMeLayout(vc, tv, stackBottom, right, placePill); } @catch (__unused NSException *e) {} }
    else { WCGAtMeRemove(vc); placePill(stackBottom); }
    if (want && !CGRectIsNull(pr) && CGRectIntersectsRect(pr, CGRectInset(r, -6, -6))) r.origin.y = round(CGRectGetMinY(pr) - 8 - S);   // 窄屏兜底
    if (r.origin.y < iv.safeAreaInsets.top) want = NO;   // 输入栏顶到最上面（不会真发生）：不显示
    if (!CGRectEqualToRect(b.frame, r)) {
        if (b.alpha < 0.01) { [UIView performWithoutAnimation:^{ b.frame = r; }]; }
        else b.frame = r;
    }
    if (want != b.wcgShown) {
        b.wcgShown = want;
        WCGJumpLogShow(want, dist, H);
        if (want) {
            [iv bringSubviewToFront:b];
            b.hidden = NO;
            b.userInteractionEnabled = YES;
            [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ b.alpha = 1; } completion:nil];
        } else {
            b.userInteractionEnabled = NO;
            [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ b.alpha = 0; } completion:^(BOOL fin) { if (fin && !b.wcgShown) b.hidden = YES; }];
        }
    }
}
static UIViewController *WCGJumpVCOfMarked(UIView *v) {
    WCGWeakBox *box = objc_getAssociatedObject(v, &kWCGJumpOwnerKey);
    UIView *iv = box.view;
    if (!iv) return nil;
    UIResponder *r = iv.nextResponder;
    return [r isKindOfClass:[UIViewController class]] ? (UIViewController *)r : nil;
}
void WCGJumpTableTick(UITableView *tv) {
    UIViewController *vc = WCGJumpVCOfMarked(tv);
    if (!vc || !objc_getAssociatedObject(vc, &kWCGJumpBtnKey)) return;
    @try { WCGJumpUpdate(vc); } @catch (__unused NSException *e) {}
}
void WCGJumpToolTick(UIView *tool) {
    UIViewController *vc = WCGJumpVCOfMarked(tool);
    if (!vc || !objc_getAssociatedObject(vc, &kWCGJumpBtnKey)) return;
    @try { WCGJumpUpdate(vc); } @catch (__unused NSException *e) {}
}
// 键盘：跟着键盘那段动画一起挪
static void WCGJumpKeyboardObserve(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:UIKeyboardWillChangeFrameNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
            if (!WCGJumpAnyOn()) return;
            NSTimeInterval dur = [n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
            NSUInteger curve = [n.userInfo[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue];
            dispatch_async(dispatch_get_main_queue(), ^{   // 微信先挪输入栏，我们再跟
                @try {
                    for (UIWindow *w in [UIApplication sharedApplication].windows) {
                        UIViewController *vc = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
                        if (!vc.isViewLoaded || !vc.view.window || !objc_getAssociatedObject(vc, &kWCGJumpBtnKey)) continue;
                        [UIView animateWithDuration:MAX(dur, 0.01) delay:0 options:(curve << 16) | UIViewAnimationOptionBeginFromCurrentState animations:^{
                            @try { WCGJumpUpdate(vc); } @catch (__unused NSException *e) {}
                        } completion:nil];
                    }
                } @catch (__unused NSException *e) {}
            });
        }];
    });
}
// 聊天页 viewDidAppear 调：装 / 拿掉（开关关着）
void WCGJumpLatestAppear(UIViewController *vc) {
    if (!WCGJumpAnyOn()) { WCGJumpRemove(vc); return; }
    WCGJumpKeyboardObserve();
    WCGJumpUpdate(vc);
    __weak UIViewController *wv = vc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *v = wv;
        if (v && v.view.window) { @try { WCGJumpUpdate(v); } @catch (__unused NSException *e) {} }
    });
}
// 设置页拨开关（tag 74）
void WCGJumpLatestRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                UIViewController *vc = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (!vc.isViewLoaded) continue;
                if (WCGJumpAnyOn()) WCGJumpLatestAppear(vc); else WCGJumpRemove(vc);
            }
        } @catch (__unused NSException *e) {}
    });
}
