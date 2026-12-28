// WCGlow · PlusShot
// 0.1-4e 第 7 项：新开关「长按截图发送」（tag 86，WCGlowShotSend，默认关，「手势」组「加号菜单项目」下面，依赖 tag 81）。
//   截图后点 ⊕，微信会给一个「最近截图」建议。开关开着、我们的 ⊕ 菜单开着时：运行时找微信的这个建议视图（不知道类名：本 scene 所有窗口里，
//   不是我们的 / 不在消息 cell 里、可见、竖长（高 / 宽 1.3–2.6）、宽 30–260 的 UIImageView，往上到 ≤ 0.6 屏宽 × 0.5 屏高的最大祖先 = 建议视图），
//   找到：一次性 `shot dump cls= sup= frame= img= grs= ctls=` + `shot api dump`（只读方法名：Original|Origin|Raw|HD|Send|Screenshot|Recent|Tip|Suggest|Image|Photo），
//   微信那块设透明，⊕ 菜单左上方放我们自己的液态玻璃气泡（同一张图，圆角，尾巴朝下指菜单）+ 右边竖的「原图」胶囊（点了切换选中）。
//   长按图片 = 发送：中等震动 → 触发微信那块自己的点按（手势 target / 控件 target-action，`shot route cls= sel= kind=`）→ 收起菜单。
//   之后 1.5 秒内出现新页面（微信的预览）且里面有「发送」控件：原图选了 → 找标题含「原图」的控件，没选中就点（`shot original via=preview`），
//   找不到 = `shot original unsupported`；再点「发送」（`shot sent via=preview`）。没出新页面 = `shot sent via=direct react=`（原图选了 = `shot original unsupported`）。
//   没找到建议 = `shot none phase=`（变了才记）。开关关着 = 不找、不动微信的视图。不调任何微信私有方法（只读名字），触发都走它自己的手势 / 控件。
// 0.1-4f 第 3 项（设备诊断：建议 = MMInputToolView 里的 UIButton {{360,756},{81,110}}，控件 target MMInputToolView onSendCaptrueButtonClicked:，
//   上面还挂着 _UISelectionInteraction 的点按手势——0.1-4e 误触发它：`shot route kind=gr` → react=0）：
//   • 发送只走控件：[按钮 sendActionsForControlEvents:TouchUpInside]（优先 action 含 SendCaptrue 的控件），永远不碰手势；
//   • 图：按钮 currentImage → imageForState:Normal → currentBackgroundImage → imageView.image → 子视图里最大的 UIImageView.image，
//     中间透明（像框）/ 太小的不要；`shot img src= size=`（一次）。没图 = 不出气泡（`shot img none`），不出空框；
//   • 气泡：图铺满整块玻璃（圆角裁剪，不再有内框），和「原图」横胶囊（字 + 圆圈一行）一起右对齐到菜单右边（胶囊在气泡右边），尾巴朝下；
//   • 微信那块缩略图：菜单开着期间 alpha 0（每 0.25 秒再压一次，防微信动画设回来、从菜单玻璃里透出来），菜单收起马上换回（发过了 = 等微信自己收走再换回）；
//   • 发完：1.5 秒内看聊天表格行数 / 最上层页面变没变 → `shot sent via=ctl react=`；出预览页 = 走原来的预览「原图」/「发送」；直接发了且选了原图 = `shot original unsupported`。
#import "WCG.h"

static BOOL WCGShotSendRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyShotSend]; }
BOOL WCGShotSendEnabled(void) { WCG_PREF_CACHED(BOOL, WCGShotSendRead() && WCGPlusMenuEnabled()); }

static __weak UIView *gShotOverlay = nil;
static CGRect gShotCard;
static __weak UIView *gShotTool = nil;
static UIView *gShotWeChat = nil;          // 我们的气泡在时强引用微信那块（发送时要用它的手势 / 控件）
static CGFloat gShotWeChatAlpha = 1;
static UIImage *gShotImage = nil;
static BOOL gShotOriginal = NO;
static NSUInteger gShotGen = 0;
static BOOL gShotSent = NO;               // 0.1-4f：这次菜单里发过（缩略图等微信自己收走再换回）

static NSString *WCGShotGRAction(UIGestureRecognizer *g) {   // 只从 description 里读（action=xxx, target=<Cls …>）
    NSString *d = g.description ?: @"";
    NSMutableArray *acts = [NSMutableArray array];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"action=([A-Za-z0-9_:]+), target=<([A-Za-z0-9_]+)" options:0 error:nil];
    for (NSTextCheckingResult *m in [re matchesInString:d options:0 range:NSMakeRange(0, d.length)]) [acts addObject:[NSString stringWithFormat:@"%@:%@", [d substringWithRange:[m rangeAtIndex:2]], [d substringWithRange:[m rangeAtIndex:1]]]];
    return acts.count ? [acts componentsJoinedByString:@"/"] : @"-";
}
static BOOL WCGShotSkip(UIView *v) {
    int k = 0;
    for (UIView *x = v; x && k < 40; x = x.superview, k++) {
        if (x.tag >= 9400 && x.tag <= 9999) return YES;
        if ([NSStringFromClass(object_getClass(x)) hasPrefix:@"WCG"]) return YES;
        if ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UICollectionViewCell class]] || [x isKindOfClass:[UINavigationBar class]]) return YES;
    }
    return NO;
}
static BOOL WCGShotVisible(UIView *v) {
    if (!v.window) return NO;
    for (UIView *x = v; x; x = x.superview) if (x.hidden || (x.alpha < 0.01 && !WCGFusionFaded(x))) return NO;   // 0.1-4f：融合时我们淡掉的当看得见
    return YES;
}
static UIImageView *WCGShotFindImage(UIWindow *w) {
    CGSize W = w.bounds.size;
    NSMutableArray *q = [NSMutableArray arrayWithObject:w];
    NSUInteger i = 0;
    while (i < q.count && i < 5000) {
        UIView *x = q[i++];
        if (x.hidden || (x.alpha < 0.01 && !WCGFusionFaded(x)) || (x.tag >= 9400 && x.tag <= 9999)) continue;
        if ([x isKindOfClass:[UITableView class]] && x.bounds.size.height > W.height * 0.4) continue;   // 消息表格不进
        if ([x isKindOfClass:[UIImageView class]]) {
            UIImage *img = ((UIImageView *)x).image;
            CGSize z = x.bounds.size;
            if (img && img.size.width > 1 && z.width >= 30 && z.width <= 260 && z.height >= 40 && z.height <= 420) {
                CGFloat ar = img.size.height / img.size.width;
                CGRect r = [x convertRect:x.bounds toView:nil];
                if (ar >= 1.3 && ar <= 2.6 && CGRectGetMidY(r) > W.height * 0.3 && !WCGShotSkip(x) && WCGShotVisible(x)) return (UIImageView *)x;
            }
            continue;
        }
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
static UIView *WCGShotContainerOf(UIImageView *iv) {
    CGSize W = iv.window.bounds.size;
    UIView *c = iv;
    for (UIView *x = iv.superview; x && ![x isKindOfClass:[UIWindow class]]; x = x.superview) {
        CGSize z = x.bounds.size;
        if (z.width > W.width * 0.6 || z.height > W.height * 0.5) break;
        c = x;
    }
    return c;
}
static NSArray *WCGShotRoutes(UIView *c) {   // @[kind, view, gr/ctl]
    NSMutableArray *out = [NSMutableArray array];
    NSMutableArray *q = [NSMutableArray arrayWithObject:c];
    NSUInteger i = 0;
    while (i < q.count && i < 120) {
        UIView *x = q[i++];
        for (UIGestureRecognizer *g in x.gestureRecognizers) if ([g isKindOfClass:[UITapGestureRecognizer class]] && g.enabled && ![WCGShotGRAction(g) isEqualToString:@"-"]) [out addObject:@[@"gr", x, g]];
        if ([x isKindOfClass:[UIControl class]] && ((UIControl *)x).allTargets.count && ((UIControl *)x).enabled) [out addObject:@[@"ctl", x, x]];
        [q addObjectsFromArray:x.subviews];
    }
    for (UIView *x = c.superview; x && out.count == 0 && ![x isKindOfClass:[UIWindow class]]; x = x.superview) {   // 手势挂在外层的情况
        for (UIGestureRecognizer *g in x.gestureRecognizers) if ([g isKindOfClass:[UITapGestureRecognizer class]] && g.enabled && ![WCGShotGRAction(g) isEqualToString:@"-"]) { [out addObject:@[@"gr", x, g]]; break; }
        if (x.bounds.size.width > c.window.bounds.size.width * 0.9) break;
    }
    return out;
}
static NSString *WCGShotCtlActions(UIControl *c) {
    NSMutableArray *a = [NSMutableArray array];
    for (id t in c.allTargets) [a addObject:[NSString stringWithFormat:@"%@:%@", NSStringFromClass(object_getClass(t)), [[c actionsForTarget:t forControlEvent:UIControlEventTouchUpInside] componentsJoinedByString:@"/"] ?: @"-"]];
    return a.count ? [a componentsJoinedByString:@","] : @"-";
}
static void WCGShotDump(UIView *c, UIImageView *iv, NSArray *routes) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSMutableString *m = [NSMutableString stringWithFormat:@"shot dump cls=%@ sup=", NSStringFromClass(object_getClass(c))];
    int k = 0;
    for (UIView *x = c.superview; x && k < 5; x = x.superview, k++) [m appendFormat:@"%@%@", k ? @"<" : @"", NSStringFromClass(object_getClass(x))];
    [m appendFormat:@" frame=%@ iv=%@ img=%.0fx%.0f win=%@", NSStringFromCGRect([c convertRect:c.bounds toView:nil]), NSStringFromCGRect([iv convertRect:iv.bounds toView:nil]), iv.image.size.width, iv.image.size.height, NSStringFromClass(object_getClass(c.window))];
    for (NSArray *r in routes) {
        if ([r[0] isEqualToString:@"gr"]) [m appendFormat:@" | gr %@ on %@ act=%@", NSStringFromClass(object_getClass(r[2])), NSStringFromClass(object_getClass(r[1])), WCGShotGRAction(r[2])];
        else [m appendFormat:@" | ctl %@ act=%@", NSStringFromClass(object_getClass(r[1])), WCGShotCtlActions(r[1])];
    }
    if (!routes.count) [m appendString:@" | no tap route"];
    WCGDiagLog(m);
    // 只读方法名（不调用）：建议视图类链、手势 / 控件的 target 类、最上层页面类
    NSMutableArray *classes = [NSMutableArray array];
    void (^add)(Class) = ^(Class cl) { if (cl && ![classes containsObject:cl]) [classes addObject:cl]; };
    add(object_getClass(c));
    for (NSArray *r in routes) {
        if ([r[0] isEqualToString:@"gr"]) {
            for (NSString *pr in [WCGShotGRAction(r[2]) componentsSeparatedByString:@"/"]) { NSRange rr = [pr rangeOfString:@":"]; if (rr.location != NSNotFound) add(NSClassFromString([pr substringToIndex:rr.location])); }
        } else for (id t in ((UIControl *)r[1]).allTargets) add(object_getClass(t));
    }
    UIResponder *rsp = c;
    for (int i = 0; rsp && i < 30; i++, rsp = rsp.nextResponder) if ([rsp isKindOfClass:[UIViewController class]]) { add(object_getClass(rsp)); break; }
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"Original|Origin|Raw|HD|Send|Screenshot|ScreenShot|Recent|Tip|Suggest|Image|Photo" options:0 error:nil];
    for (Class top in classes) {
        NSMutableArray *names = [NSMutableArray array], *chain = [NSMutableArray array];
        Class cl = top;
        for (int lv = 0; cl && lv < 4; lv++, cl = class_getSuperclass(cl)) {
            NSString *cn = NSStringFromClass(cl);
            if ([cn hasPrefix:@"UI"] || [cn hasPrefix:@"NS"] || [cn hasPrefix:@"_"]) break;
            [chain addObject:cn];
            unsigned int n = 0;
            Method *ms = class_copyMethodList(cl, &n);
            for (unsigned int i = 0; i < n; i++) {
                NSString *mn = NSStringFromSelector(method_getName(ms[i]));
                if ([re firstMatchInString:mn options:0 range:NSMakeRange(0, mn.length)] && ![names containsObject:mn]) [names addObject:mn];
            }
            if (ms) free(ms);
        }
        if (!chain.count) continue;
        NSMutableString *line = [NSMutableString stringWithFormat:@"shot api dump cls=%@ n=%lu:", [chain componentsJoinedByString:@"<"], (unsigned long)names.count];
        for (NSString *mn in names) { if (line.length + mn.length > 3000) { WCGDiagLog(line); line = [NSMutableString stringWithFormat:@"shot api dump cls=%@ cont:", NSStringFromClass(top)]; } [line appendFormat:@" %@", mn]; }
        WCGDiagLog(line);
    }
}

// 0.1-4f：中间不透明、像一张图（不是像框 / 透明图标）
static BOOL WCGShotImageLooksFilled(UIImage *img) {
    if (!img || img.size.width < 8 || img.size.height < 8) return NO;
    const int N = 8;
    uint8_t px[N * N * 4];
    memset(px, 0, sizeof(px));
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, N, N, 8, N * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return YES;
    UIGraphicsPushContext(ctx);
    CGContextTranslateCTM(ctx, 0, N); CGContextScaleCTM(ctx, 1, -1);
    [img drawInRect:CGRectMake(0, 0, N, N)];
    UIGraphicsPopContext();
    CGContextRelease(ctx);
    int opaque = 0;
    for (int y = 2; y < 6; y++) for (int x = 2; x < 6; x++) if (px[(y * N + x) * 4 + 3] > 200) opaque++;
    return opaque >= 12;   // 中间 16 个点至少 12 个不透明
}
static UIImage *WCGShotPickImage(UIView *c, NSString **srcOut) {
    NSMutableArray *cands = [NSMutableArray array];   // @[src, img]
    if ([c isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)c;
        if (b.currentImage) [cands addObject:@[@"currentImage", b.currentImage]];
        UIImage *n = [b imageForState:UIControlStateNormal];
        if (n && n != b.currentImage) [cands addObject:@[@"imageForState", n]];
        if (b.currentBackgroundImage) [cands addObject:@[@"currentBackgroundImage", b.currentBackgroundImage]];
        if (b.imageView.image) [cands addObject:@[@"imageView", b.imageView.image]];
    }
    UIImageView *best = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:c];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image && x.bounds.size.width * x.bounds.size.height > best.bounds.size.width * best.bounds.size.height) best = (UIImageView *)x;
        [q addObjectsFromArray:x.subviews];
    }
    if (best) [cands addObject:@[@"subview", best.image]];
    for (NSArray *e in cands) {
        UIImage *img = e[1];
        if (img.size.width < 20 || img.size.height < 20) continue;
        if (!WCGShotImageLooksFilled(img)) continue;
        if (srcOut) *srcOut = e[0];
        return img;
    }
    if (srcOut) *srcOut = cands.count ? [NSString stringWithFormat:@"none(cands=%lu)", (unsigned long)cands.count] : @"none";
    return nil;
}
// ---------------- 我们的气泡 ----------------
@interface WCGShotTarget : NSObject
+ (instancetype)shared;
@end
static void WCGShotSend(void);
static void WCGShotOrigRefresh(UIView *pill) {
    UIImageView *mark = (UIImageView *)[pill viewWithTag:3];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium];
    mark.image = [UIImage systemImageNamed:gShotOriginal ? @"checkmark.circle.fill" : @"circle" withConfiguration:cfg];
    mark.tintColor = gShotOriginal ? [UIColor colorWithRed:0.03 green:0.76 blue:0.38 alpha:1] : [UIColor secondaryLabelColor];
    pill.accessibilityValue = gShotOriginal ? @"已选" : @"未选";
}
@implementation WCGShotTarget
+ (instancetype)shared { static WCGShotTarget *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGShotTarget new]; }); return s; }
- (void)lp:(UILongPressGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateBegan) { @try { WCGShotSend(); } @catch (__unused NSException *e) {} } }
- (void)origTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    gShotOriginal = !gShotOriginal;
    WCGHapticTick();
    WCGShotOrigRefresh(g.view);
}
@end
// 玻璃块：iOS 26 UIGlassEffect，旧系统模糊；圆角
static UIVisualEffectView *WCGShotGlass(CGRect f, CGFloat r) {
    UIVisualEffectView *g = WCGMakeGlassView(UIBlurEffectStyleSystemMaterial);
    g.frame = f;
    g.layer.cornerRadius = r;
    g.layer.cornerCurve = kCACornerCurveContinuous;
    g.clipsToBounds = YES;
    return g;
}
static void WCGShotShowBubble(UIView *ov, CGRect card, UIImage *img) {
    if (!ov.superview || !img) return;
    for (UIView *x in [ov.subviews copy]) if (x.tag == kWCGTagShotBubble || x.tag == kWCGTagShotOrig) [x removeFromSuperview];
    // 0.1-4f：图铺满整块玻璃；「原图」横胶囊在气泡右边，两个一起右对齐到菜单右边，尾巴朝下
    const CGFloat iw = 84, tail = 8, gap = 8, pillH = 34;
    CGFloat ih = MIN(MAX(round(iw * img.size.height / MAX(img.size.width, 1)), 110), 170);
    CGFloat bw = iw, bh = ih;
    UIFont *pf = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    CGFloat tw = ceil([@"原图" sizeWithAttributes:@{NSFontAttributeName: pf}].width);
    CGFloat pillW = 12 + tw + 6 + 20 + 10;
    CGFloat right = CGRectGetMaxX(card);
    CGFloat pillX = right - pillW;
    CGFloat x0 = pillX - gap - bw;
    if (x0 < 8) { WCGDiagOnChange(@"shot none phase=nospace", nil); return; }
    CGFloat yBottom = CGRectGetMinY(card) - 4;   // 尾巴尖离菜单 4pt
    CGFloat top = yBottom - tail - bh;
    if (top < ov.safeAreaInsets.top + 56) { WCGDiagOnChange(@"shot none phase=nospace", nil); return; }
    CGFloat tailX = bw - 24;   // 尾巴靠右（指向菜单右边、⊕ 那边）
    UIView *bub = [[UIView alloc] initWithFrame:CGRectMake(x0, top, bw, bh + tail)];
    bub.tag = kWCGTagShotBubble;
    UIVisualEffectView *ctr = WCGMakeGlassContainer(0);
    UIView *host = bub;
    if (ctr) { ctr.frame = bub.bounds; ctr.userInteractionEnabled = YES; [bub addSubview:ctr]; host = ctr.contentView; }
    UIVisualEffectView *body = WCGShotGlass(CGRectMake(0, 0, bw, bh), 16);
    if (ctr) {   // 尾巴：一小块转 45° 的玻璃，容器里和气泡融成一体
        UIVisualEffectView *t = WCGShotGlass(CGRectMake(0, 0, 14, 14), 3);
        t.center = CGPointMake(tailX, bh - 1);
        t.transform = CGAffineTransformMakeRotation(M_PI_4);
        t.userInteractionEnabled = NO;
        [host addSubview:t];
        [host addSubview:body];
    } else {   // 没有容器：模糊 + 遮罩（圆角矩形 + 朝下的三角）
        body.frame = bub.bounds;
        body.layer.cornerRadius = 0;
        body.clipsToBounds = NO;
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, bw, bh) cornerRadius:16];
        UIBezierPath *tri = [UIBezierPath bezierPath];
        [tri moveToPoint:CGPointMake(tailX - 8, bh - 0.5)]; [tri addLineToPoint:CGPointMake(tailX, bh + tail)]; [tri addLineToPoint:CGPointMake(tailX + 8, bh - 0.5)]; [tri closePath];
        [p appendPath:tri];
        CAShapeLayer *sl = [CAShapeLayer layer]; sl.path = p.CGPath;
        UIView *mv = [[UIView alloc] initWithFrame:bub.bounds]; mv.backgroundColor = [UIColor blackColor]; mv.layer.mask = sl;
        body.maskView = mv;
        [host addSubview:body];
    }
    UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, bw, bh)];
    iv.image = img;
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    iv.layer.cornerRadius = 16;
    iv.layer.cornerCurve = kCACornerCurveContinuous;
    iv.userInteractionEnabled = YES;
    iv.accessibilityLabel = @"长按发送最近截图";
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[WCGShotTarget shared] action:@selector(lp:)];
    lp.minimumPressDuration = 0.35;
    [iv addGestureRecognizer:lp];
    [body.contentView addSubview:iv];
    UIView *pill = [[UIView alloc] initWithFrame:CGRectMake(pillX, top + bh - pillH, pillW, pillH)];
    pill.tag = kWCGTagShotOrig;
    pill.isAccessibilityElement = YES;
    pill.accessibilityLabel = @"原图";
    UIVisualEffectView *pg = WCGShotGlass(pill.bounds, pillH / 2.0);
    pg.userInteractionEnabled = NO;
    [pill addSubview:pg];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, tw, pillH)];
    l.text = @"原图";
    l.numberOfLines = 1;
    l.font = pf;
    l.textColor = [UIColor labelColor];
    [pg.contentView addSubview:l];
    UIImageView *mark = [[UIImageView alloc] initWithFrame:CGRectMake(12 + tw + 6, (pillH - 20) / 2.0, 20, 20)];
    mark.tag = 3;
    mark.contentMode = UIViewContentModeCenter;
    [pill addSubview:mark];
    WCGShotOrigRefresh(pill);
    [pill addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[WCGShotTarget shared] action:@selector(origTap:)]];
    [ov addSubview:bub];
    [ov addSubview:pill];
    // 出现：从尾巴尖那里长出来
    for (UIView *v in @[bub, pill]) {
        v.alpha = 0;
        v.transform = CGAffineTransformMakeScale(0.7, 0.7);
    }
    [UIView animateWithDuration:0.42 delay:0.08 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        for (UIView *v in @[bub, pill]) { v.alpha = 1; v.transform = CGAffineTransformIdentity; }
    } completion:nil];
}
// 0.1-4f：菜单开着期间微信那块一直压成透明（它的显示动画会把 alpha 设回来）
static void WCGShotKeepHidden(NSUInteger gen) {
    if (gen != gShotGen || !gShotOverlay.superview) return;
    UIView *c = gShotWeChat;
    if (c && c.alpha > 0.001) c.alpha = 0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGShotKeepHidden(gen); });
}
// 找到微信的建议 → 记下、它那块透明、我们的气泡出来
static BOOL WCGShotTake(NSString *phase) {
    UIView *ov = gShotOverlay;
    UIView *tool = gShotTool;
    if (!ov.superview || !tool.window) return NO;
    if ([ov viewWithTag:kWCGTagShotBubble]) return YES;
    if (gShotWeChat.window) {   // 0.1-4f：已经认到（藏着），上次没拿到图：再取一次
        NSString *isrc = nil;
        UIImage *img = WCGShotPickImage(gShotWeChat, &isrc);
        if (img) { { NSString *il = [NSString stringWithFormat:@"shot img src=%@ size=%@", isrc ?: @"-", NSStringFromCGSize(img.size)]; WCGDiagOnChange(il, il); } gShotImage = img; WCGShotShowBubble(ov, gShotCard, img); }
        return YES;
    }
    UIWindow *w0 = tool.window;
    NSMutableArray *ws = [NSMutableArray arrayWithObject:w0];
    for (UIWindow *w in w0.windowScene.windows) if (w != w0 && !w.hidden) [ws addObject:w];
    for (UIWindow *w in ws) {
        UIImageView *iv = WCGShotFindImage(w);
        if (!iv) continue;
        UIView *c = WCGShotContainerOf(iv);
        NSArray *routes = WCGShotRoutes(c);
        WCGShotDump(c, iv, routes);
        if (gShotWeChat != c) { gShotWeChat = c; gShotWeChatAlpha = c.alpha > 0.01 ? c.alpha : 1; }   // 融合时可能已被淡掉：当 1
        c.alpha = 0;   // 0.1-4f：有没有图都藏（不从菜单玻璃里透出来），菜单收起换回
        WCGShotKeepHidden(gShotGen);
        NSString *isrc = nil;
        UIImage *img = WCGShotPickImage(c, &isrc);
        { NSString *il = [NSString stringWithFormat:@"shot img src=%@ size=%@", isrc ?: @"-", img ? NSStringFromCGSize(img.size) : @"-"]; WCGDiagOnChange(il, il); }
        WCGDiagOnChange([NSString stringWithFormat:@"shot found phase=%@ cls=%@ routes=%lu", phase, NSStringFromClass(object_getClass(c)), (unsigned long)routes.count], nil);
        if (!img) { WCGDiagOnChange(@"shot img none", @"shot img none (no bubble)"); return YES; }
        gShotImage = img;
        WCGShotShowBubble(ov, gShotCard, gShotImage);
        return YES;
    }
    return NO;
}
void WCGShotScan(NSString *phase) {
    if (!WCGShotSendEnabled() || !gShotOverlay) return;
    @try { WCGShotTake(phase); } @catch (__unused NSException *e) {}
}
void WCGShotMenuShown(UIView *overlay, CGRect cardInOverlay, UIView *tool) {
    gShotOverlay = overlay; gShotCard = cardInOverlay; gShotTool = tool;
    gShotSent = NO;
    NSUInteger gen = ++gShotGen;
    NSArray *delays = @[@0, @0.15, @0.4, @0.8, @1.3];
    for (NSUInteger i = 0; i < delays.count; i++) {
        BOOL last = i + 1 == delays.count;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([delays[i] doubleValue] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gen != gShotGen || !gShotOverlay.superview) return;
            BOOL ok = NO;
            @try { ok = WCGShotTake(@"menu"); } @catch (__unused NSException *e) { ok = NO; }
            if (!ok && last) WCGDiagOnChange(@"shot none phase=menu", nil);
        });
    }
}
static void WCGShotRestoreWeChat(void) {
    UIView *c = gShotWeChat;
    gShotWeChat = nil;
    gShotImage = nil;
    if (!c) return;
    CGFloat a = gShotWeChatAlpha;
    if (!gShotSent) { c.alpha = a; return; }   // 0.1-4f：没发：菜单收起马上换回
    __block int left = 10;
    __weak UIView *wc = c;
    __block void (^chk)(void) = nil;
    void (^chkBody)(void) = ^{
        UIView *v = wc;
        if (!v) return;
        if (!v.window || --left <= 0) { v.alpha = a; chk = nil; return; }   // 微信收走了（或 10 秒后）：透明换回，复用时照常显示
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), chk);
    };
    chk = chkBody;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), chk);
}
void WCGShotMenuHiding(void) {
    gShotGen++;
    gShotOverlay = nil;
    if (gShotWeChat) WCGShotRestoreWeChat();
}

// ---------------- 发送 ----------------
static UIViewController *WCGShotTopVC(UIWindow *w) {
    UIViewController *v = w.rootViewController;
    for (int i = 0; v && i < 12; i++) {
        if (v.presentedViewController && !v.presentedViewController.isBeingDismissed) { v = v.presentedViewController; continue; }
        if ([v isKindOfClass:[UINavigationController class]] && ((UINavigationController *)v).topViewController) { v = ((UINavigationController *)v).topViewController; continue; }
        if ([v isKindOfClass:[UITabBarController class]] && ((UITabBarController *)v).selectedViewController) { v = ((UITabBarController *)v).selectedViewController; continue; }
        break;
    }
    return v;
}
static NSString *WCGShotCtlTitle(UIView *x) {
    NSString *t = nil;
    if ([x isKindOfClass:[UIButton class]]) t = [(UIButton *)x currentTitle] ?: [(UIButton *)x titleLabel].text;
    if (!t.length) t = x.accessibilityLabel;
    if (!t.length) for (UIView *s in x.subviews) if ([s isKindOfClass:[UILabel class]] && ((UILabel *)s).text.length) { t = ((UILabel *)s).text; break; }
    return [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}
static UIControl *WCGShotFindCtl(UIView *root, BOOL (^match)(NSString *)) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < 3000) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01) continue;
        if ([x isKindOfClass:[UIControl class]] && ((UIControl *)x).allTargets.count) { NSString *t = WCGShotCtlTitle(x); if (t.length && match(t)) return (UIControl *)x; }
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
static void WCGShotAfterRoute(UIWindow *w, UIViewController *before, BOOL wantOriginal, int left) {
    UIViewController *top = w ? WCGShotTopVC(w) : nil;
    if (top && top != before && top.isViewLoaded) {
        UIControl *send = WCGShotFindCtl(top.view, ^BOOL(NSString *t) { return [t hasPrefix:@"发送"] || [t isEqualToString:@"Send"]; });
        if (send) {
            if (wantOriginal) {
                UIControl *orig = WCGShotFindCtl(top.view, ^BOOL(NSString *t) { return [t rangeOfString:@"原图"].location != NSNotFound || [t rangeOfString:@"Full Image"].location != NSNotFound; });
                if (orig) {
                    if (!orig.isSelected) [orig sendActionsForControlEvents:UIControlEventTouchUpInside];
                    WCGDiagLog([NSString stringWithFormat:@"shot original via=preview cls=%@ wasSel=%d", NSStringFromClass(object_getClass(orig)), orig.isSelected]);
                } else WCGDiagLog(@"shot original unsupported (no 原图 control in preview)");
            }
            __weak UIControl *ws = send;
            NSString *pc = NSStringFromClass(object_getClass(top));
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((wantOriginal ? 0.2 : 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIControl *s = ws;
                if (!s || !s.window) { WCGDiagLog(@"shot sent via=preview ok=0 why=gone"); return; }
                if (!s.enabled) { WCGDiagLog([NSString stringWithFormat:@"shot sent via=preview ok=0 why=disabled vc=%@", pc]); return; }
                [s sendActionsForControlEvents:UIControlEventTouchUpInside];
                WCGDiagLog([NSString stringWithFormat:@"shot sent via=preview ok=1 vc=%@ ctl=%@", pc, WCGShotCtlActions(s)]);
            });
            return;
        }
    }
    if (left > 0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGShotAfterRoute(w, before, wantOriginal, left - 1); });
        return;
    }
    if (wantOriginal) WCGDiagLog(@"shot original unsupported");   // 0.1-4f：直接发了（没出预览页），MMInputToolView 没有原图方法
}
// 0.1-4f：聊天表格总行数（发出去一条会变）
static NSInteger WCGShotRowCount(UIView *tool) {
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    if (![chat isKindOfClass:[UIViewController class]] || !chat.isViewLoaded) return -1;
    UITableView *best = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:chat.view];
    NSUInteger i = 0;
    while (i < q.count && i < 400) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UITableView class]]) { if (x.bounds.size.height > best.bounds.size.height) best = (UITableView *)x; continue; }
        [q addObjectsFromArray:x.subviews];
    }
    if (!best) return -1;
    NSInteger n = 0;
    for (NSInteger sct = 0; sct < best.numberOfSections; sct++) n += [best numberOfRowsInSection:sct];
    return n;
}
static void WCGShotSend(void) {
    UIView *c = gShotWeChat;
    UIView *tool = gShotTool;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    BOOL wantOriginal = gShotOriginal;
    UIWindow *w = tool.window ?: c.window;
    UIViewController *before = w ? WCGShotTopVC(w) : nil;
    NSInteger rows0 = WCGShotRowCount(tool);
    // 0.1-4f：只走控件（设备诊断：按钮的 target = MMInputToolView onSendCaptrueButtonClicked:）；手势（_UISelectionInteraction）一律不碰
    UIControl *ctl = nil;
    NSArray *routes = c ? WCGShotRoutes(c) : @[];
    for (NSArray *r in routes) if ([r[0] isEqualToString:@"ctl"] && [WCGShotCtlActions(r[1]) rangeOfString:@"SendCaptrue"].location != NSNotFound) { ctl = r[1]; break; }
    if (!ctl && [c isKindOfClass:[UIControl class]] && ((UIControl *)c).allTargets.count) ctl = (UIControl *)c;
    if (!ctl) for (NSArray *r in routes) if ([r[0] isEqualToString:@"ctl"]) { ctl = r[1]; break; }
    BOOL fired = NO;
    NSString *acts = @"-";
    if (ctl) {
        acts = WCGShotCtlActions(ctl);
        @try { [ctl sendActionsForControlEvents:UIControlEventTouchUpInside]; fired = YES; } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"shot route EXC %@", e.reason]); }
    }
    static int n = 0;
    if (n++ < 20) WCGDiagLog([NSString stringWithFormat:@"shot route kind=ctl ok=%d act=%@ orig=%d", fired, acts, wantOriginal]);
    if (fired) gShotSent = YES;
    WCGPlusMenuCloseAnimated();
    if (!fired) { WCGDiagOnChange(@"shot sent none", @"shot sent via=none (no control)"); return; }
    __weak UIView *wt = tool;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *t = wt;
        UIViewController *top = w ? WCGShotTopVC(w) : nil;
        NSInteger rows1 = t ? WCGShotRowCount(t) : -1;
        BOOL vcChanged = top && top != before;
        BOOL rowsChanged = rows0 >= 0 && rows1 >= 0 && rows1 != rows0;
        static int ns = 0;
        if (ns++ < 20) WCGDiagLog([NSString stringWithFormat:@"shot sent via=ctl react=%d rows=%ld>%ld vc=%d top=%@", vcChanged || rowsChanged, (long)rows0, (long)rows1, vcChanged, top ? NSStringFromClass(object_getClass(top)) : @"-"]);
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGShotAfterRoute(w, before, wantOriginal, 14); });
}
