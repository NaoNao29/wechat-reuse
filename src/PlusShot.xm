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
// 0.1-4g（设备诊断 88961c00d8a1：onSendCaptrueButtonClicked: → 弹 MMCapturePreviewBrowserController，「原图」= UIButton，发送 = OnSend:）：
//   • 第 1 项：长按发送 = 看不见的预览：我们触发控件前立一个 1.5 秒的标记；标记在时微信 present / push 的页面（或导航里的根页）是
//     MMCapturePreviewBrowserController → 不带动画；present = 改 OverFullScreen（下面聊天页不撤）+ 整页 alpha 0；push = 窗口快照盖住。
//     页面上窗口后（每 0.03 秒看）：我们的「原图」开着 → 点它的「原图」，下一拍点「发送」（OnSend:），微信自己收；1 秒没发出去 = 显出预览（alpha 1 / 拿掉快照）。
//     `shot preview dump cls= present=present|push ctls=`（一次）、`shot sent via=hidden-preview ms= orig=`、`shot hidden reveal why=`。
//   • 第 3 项：气泡 = 带尾巴的液态玻璃，图缩进 6pt（玻璃一圈当边框），图自己圆角 12；微信的卡片图（深色底 + 尾巴）先裁成里面的缩略图；
//     相册已授权时换成相册最新截图原图（PhotoKit 公开 API，`shot img src=photos`）。
//   • 第 4 项：「原图」= 竖的窄胶囊（36 宽：「原」「图」竖排、圆圈在下），在气泡右边，一起右对齐菜单右边。
//   • 第 6 项：tag 86 开着时微信输入栏上的截图建议按钮（target-action 含 SendCaptrue）一直钉成看不见（WCGPinInvisible + 不接触摸），
//     MMInputToolView layoutSubviews / didAddSubview: 时认；关掉开关 = 解钉换回。我们的气泡只跟 ⊕ 菜单一起出现 / 收起。
#import "WCG.h"
#import <Photos/Photos.h>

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
static NSHashTable *gShotPinned = nil;      // 我们钉过的建议按钮
static __weak UIButton *gShotNative = nil;  // 最近认到的那个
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
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightMedium];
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
// 0.1-4g 第 3 项：微信给的是整张卡片图（深色圆角底 + 尾巴，里面才是缩略图）→ 裁出里面的缩略图：
//   画成 ≤ 96 边的小图，底色 = 上边中间 / 左边中间里不透明的那个点；某一列 / 一行里和底色差得多（> 40）的不透明点 ≥ 6% 才算内容；
//   内容框比原图小（面积 15%–92%）、竖长（高 / 宽 1.1–2.8）才用，否则原图。`shot img trim from= to=`（变了才记）
static UIImage *WCGShotTrimCard(UIImage *img) {
    if (!img.CGImage || img.size.width < 20 || img.size.height < 20) return img;
    CGFloat k = MIN(1.0, 96.0 / MAX(img.size.width, img.size.height));
    int W = MAX((int)round(img.size.width * k), 8), H = MAX((int)round(img.size.height * k), 8);
    uint8_t *px = (uint8_t *)calloc((size_t)W * H * 4, 1);
    if (!px) return img;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, W, H, 8, W * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) { free(px); return img; }
    UIGraphicsPushContext(ctx);
    CGContextTranslateCTM(ctx, 0, H); CGContextScaleCTM(ctx, 1, -1);
    [img drawInRect:CGRectMake(0, 0, W, H)];
    UIGraphicsPopContext();
    CGContextRelease(ctx);
    #define WCG_PX(x, y) (px + ((size_t)(y) * W + (x)) * 4)
    uint8_t *bgp = NULL;
    int probes[4][2] = {{W / 2, MAX(H / 30, 1)}, {MAX(W / 30, 1), H / 2}, {W / 2, MAX(H / 12, 2)}, {MAX(W / 12, 2), H / 2}};
    for (int i = 0; i < 4 && !bgp; i++) { uint8_t *q = WCG_PX(probes[i][0], probes[i][1]); if (q[3] > 230) bgp = q; }
    UIImage *out = img;
    if (bgp) {
        int br = bgp[0], bg = bgp[1], bb = bgp[2];
        int *col = (int *)calloc(W, sizeof(int)), *row = (int *)calloc(H, sizeof(int));
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
            uint8_t *q = WCG_PX(x, y);
            if (q[3] < 200) continue;
            int d = abs(q[0] - br) + abs(q[1] - bg) + abs(q[2] - bb);
            if (d > 40) { col[x]++; row[y]++; }
        }
        int x0 = -1, x1 = -1, y0 = -1, y1 = -1;
        for (int x = 0; x < W; x++) if (col[x] >= H * 0.06) { if (x0 < 0) x0 = x; x1 = x; }
        for (int y = 0; y < H; y++) if (row[y] >= W * 0.06) { if (y0 < 0) y0 = y; y1 = y; }
        free(col); free(row);
        if (x0 >= 0 && y0 >= 0 && x1 > x0 && y1 > y0) {
            CGFloat cw = x1 - x0 + 1, ch = y1 - y0 + 1;
            CGFloat area = cw * ch / (CGFloat)(W * H), ar = ch / cw;
            if (area >= 0.15 && area <= 0.92 && ar >= 1.1 && ar <= 2.8) {
                CGFloat sx = img.CGImage ? CGImageGetWidth(img.CGImage) / (CGFloat)W : 1, sy = img.CGImage ? CGImageGetHeight(img.CGImage) / (CGFloat)H : 1;
                CGRect cr = CGRectIntegral(CGRectMake((x0 + 0.5) * sx, (y0 + 0.5) * sy, (cw - 1) * sx, (ch - 1) * sy));
                CGImageRef sub = CGImageCreateWithImageInRect(img.CGImage, cr);
                if (sub) { out = [UIImage imageWithCGImage:sub scale:img.scale orientation:img.imageOrientation]; CGImageRelease(sub); }
            }
        }
    }
    #undef WCG_PX
    free(px);
    NSString *tl = [NSString stringWithFormat:@"shot img trim from=%@ to=%@", NSStringFromCGSize(img.size), NSStringFromCGSize(out.size)];
    WCGDiagOnChange(tl, tl);
    return out;
}
// 0.1-4g 第 3 项：相册已授权（全部 / 有限）→ 最新一张截图（10 分钟内）的清晰图换上（PhotoKit 公开 API；类用 NSClassFromString，不链 Photos）
static void WCGShotPhotosUpgrade(UIImageView *iv, NSUInteger gen) {
    Class lib = NSClassFromString(@"PHPhotoLibrary"), asc = NSClassFromString(@"PHAsset"), foc = NSClassFromString(@"PHFetchOptions"), imc = NSClassFromString(@"PHImageManager"), roc = NSClassFromString(@"PHImageRequestOptions");
    if (!lib || !asc || !foc || !imc || !roc) { WCGDiagOnChange(@"shot img photos=nocls", nil); return; }
    PHAuthorizationStatus st = ((PHAuthorizationStatus (*)(id, SEL))objc_msgSend)(lib, @selector(authorizationStatus));
    if (st != PHAuthorizationStatusAuthorized && st != PHAuthorizationStatusLimited) { WCGDiagOnChange([NSString stringWithFormat:@"shot img photos=noauth st=%ld", (long)st], nil); return; }
    PHFetchOptions *fo = [foc new];
    fo.predicate = [NSPredicate predicateWithFormat:@"(mediaSubtypes & %d) != 0", (int)PHAssetMediaSubtypePhotoScreenshot];
    fo.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:@"creationDate" ascending:NO]];
    fo.fetchLimit = 1;
    PHFetchResult *r = [asc fetchAssetsWithMediaType:PHAssetMediaTypeImage options:fo];
    PHAsset *a = r.firstObject;
    if (!a || !a.creationDate || -[a.creationDate timeIntervalSinceNow] > 600) { WCGDiagOnChange(@"shot img photos=none", nil); return; }
    PHImageRequestOptions *ro = [roc new];
    ro.deliveryMode = PHImageRequestOptionsDeliveryModeHighQualityFormat;
    ro.networkAccessAllowed = NO;
    ro.synchronous = NO;
    CGFloat sc = MAX(UIScreen.mainScreen.scale, 2);
    __weak UIImageView *wiv = iv;
    PHImageManager *mgr = ((id (*)(id, SEL))objc_msgSend)(imc, @selector(defaultManager));
    [mgr requestImageForAsset:a targetSize:CGSizeMake(84 * sc, 180 * sc) contentMode:PHImageContentModeAspectFill options:ro resultHandler:^(UIImage *res, __unused NSDictionary *info) {
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImageView *v = wiv;
            if (!res || !v.window || gen != gShotGen) return;
            v.image = res;
            WCGDiagOnChange(@"shot img src=photos", [NSString stringWithFormat:@"shot img src=photos size=%@", NSStringFromCGSize(res.size)]);
        });
    }];
}
static void WCGShotShowBubble(UIView *ov, CGRect card, UIImage *img) {
    if (!ov.superview || !img) return;
    for (UIView *x in [ov.subviews copy]) if (x.tag == kWCGTagShotBubble || x.tag == kWCGTagShotOrig) [x removeFromSuperview];
    img = WCGShotTrimCard(img);
    // 0.1-4g 第 3 / 4 项：带尾巴的玻璃气泡，图缩进 6pt（玻璃一圈当边框）、图圆角 12；「原图」竖窄胶囊在气泡右边，两个一起右对齐到菜单右边
    const CGFloat inset = 6, iw = 84, tail = 8, gap = 8, pillW = 36, bodyR = 18, imgR = 12;
    CGFloat ih = MIN(MAX(round(iw * img.size.height / MAX(img.size.width, 1)), 110), 170);
    CGFloat bw = iw + inset * 2, bh = ih + inset * 2;
    UIFont *pf = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    const CGFloat chH = 20, markH = 24;
    CGFloat pillH = MIN(bh, 10 + chH * 2 + 8 + markH + 12);
    CGFloat right = CGRectGetMaxX(card);
    CGFloat pillX = right - pillW;
    CGFloat x0 = pillX - gap - bw;
    if (x0 < 8) { WCGDiagOnChange(@"shot none phase=nospace", nil); return; }
    CGFloat yBottom = CGRectGetMinY(card) - 4;   // 尾巴尖离菜单 4pt
    CGFloat top = yBottom - tail - bh;
    if (top < ov.safeAreaInsets.top + 56) { WCGDiagOnChange(@"shot none phase=nospace", nil); return; }
    CGFloat tailX = bw - 26;   // 尾巴靠右（指向菜单右边、⊕ 那边）
    UIView *bub = [[UIView alloc] initWithFrame:CGRectMake(x0, top, bw, bh + tail)];
    bub.tag = kWCGTagShotBubble;
    UIVisualEffectView *ctr = WCGMakeGlassContainer(0);
    UIView *host = bub;
    if (ctr) { ctr.frame = bub.bounds; ctr.userInteractionEnabled = YES; [bub addSubview:ctr]; host = ctr.contentView; }
    UIVisualEffectView *body = WCGShotGlass(CGRectMake(0, 0, bw, bh), bodyR);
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
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, bw, bh) cornerRadius:bodyR];
        UIBezierPath *tri = [UIBezierPath bezierPath];
        [tri moveToPoint:CGPointMake(tailX - 8, bh - 0.5)]; [tri addLineToPoint:CGPointMake(tailX, bh + tail)]; [tri addLineToPoint:CGPointMake(tailX + 8, bh - 0.5)]; [tri closePath];
        [p appendPath:tri];
        CAShapeLayer *sl = [CAShapeLayer layer]; sl.path = p.CGPath;
        UIView *mv = [[UIView alloc] initWithFrame:bub.bounds]; mv.backgroundColor = [UIColor blackColor]; mv.layer.mask = sl;
        body.maskView = mv;
        [host addSubview:body];
    }
    UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(inset, inset, iw, ih)];
    iv.image = img;
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    iv.layer.cornerRadius = imgR;
    iv.layer.cornerCurve = kCACornerCurveContinuous;
    iv.backgroundColor = [UIColor clearColor];
    iv.userInteractionEnabled = YES;
    iv.accessibilityLabel = @"长按发送最近截图";
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[WCGShotTarget shared] action:@selector(lp:)];
    lp.minimumPressDuration = 0.35;
    [iv addGestureRecognizer:lp];
    [body.contentView addSubview:iv];
    @try { WCGShotPhotosUpgrade(iv, gShotGen); } @catch (__unused NSException *e) {}
    UIView *pill = [[UIView alloc] initWithFrame:CGRectMake(pillX, top + bh - pillH, pillW, pillH)];
    pill.tag = kWCGTagShotOrig;
    pill.isAccessibilityElement = YES;
    pill.accessibilityLabel = @"原图";
    UIVisualEffectView *pg = WCGShotGlass(pill.bounds, pillW / 2.0);
    pg.userInteractionEnabled = NO;
    [pill addSubview:pg];
    NSArray *chars = @[@"原", @"图"];
    for (NSUInteger i = 0; i < chars.count; i++) {
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(0, 10 + i * chH, pillW, chH)];
        l.text = chars[i];
        l.textAlignment = NSTextAlignmentCenter;
        l.font = pf;
        l.textColor = [UIColor labelColor];
        [pg.contentView addSubview:l];
    }
    UIImageView *mark = [[UIImageView alloc] initWithFrame:CGRectMake((pillW - markH) / 2.0, pillH - 12 - markH, markH, markH)];
    mark.tag = 3;
    mark.contentMode = UIViewContentModeCenter;
    [pill addSubview:mark];
    WCGShotOrigRefresh(pill);
    [pill addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[WCGShotTarget shared] action:@selector(origTap:)]];
    [ov addSubview:bub];
    [ov addSubview:pill];
    WCGDiagOnChange(@"shot bubble layout", [NSString stringWithFormat:@"shot bubble layout bub=%@ pill=%@ inset=%.0f", NSStringFromCGRect(bub.frame), NSStringFromCGRect(pill.frame), inset]);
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
    if (c && ![gShotPinned containsObject:c] && c.alpha > 0.001) c.alpha = 0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGShotKeepHidden(gen); });
}
// ---------------- 0.1-4g 第 6 项：微信截图建议按钮一直钉成看不见 ----------------
static BOOL WCGShotIsCaptureBtn(UIView *v) {
    if (![v isKindOfClass:[UIButton class]]) return NO;
    for (id t in ((UIControl *)v).allTargets)
        for (NSString *a in [(UIControl *)v actionsForTarget:t forControlEvent:UIControlEventTouchUpInside]) if ([a rangeOfString:@"SendCaptrue"].location != NSNotFound || [a rangeOfString:@"SendCapture"].location != NSNotFound) return YES;
    return NO;
}
static void WCGShotPinNative(UIButton *b) {
    if (!gShotPinned) gShotPinned = [NSHashTable weakObjectsHashTable];
    gShotNative = b;
    if ([gShotPinned containsObject:b] && (WCGPinIsInvisible(b) || b.alpha < 0.01)) { if (b.userInteractionEnabled) b.userInteractionEnabled = NO; return; }
    BOOL pinned = WCGPinInvisible(b, YES);
    if (!pinned) b.alpha = 0;   // 钉不了（KVO 过）：每次布局再压
    b.userInteractionEnabled = NO;
    [gShotPinned addObject:b];
    WCGDiagOnChange([NSString stringWithFormat:@"shot native hidden pin=%d", pinned], [NSString stringWithFormat:@"shot native hidden pin=%d cls=%@ frame=%@", pinned, NSStringFromClass(object_getClass(b)), NSStringFromCGRect(b.frame)]);
}
static void WCGShotUnpinAll(void) {
    for (UIButton *b in [gShotPinned.allObjects copy]) {
        if (WCGPinIsInvisible(b)) WCGPinInvisible(b, NO); else b.alpha = 1;
        b.layer.hidden = b.hidden;   // 0.1-4h：我们压过 layer.hidden
        b.userInteractionEnabled = YES;
    }
    [gShotPinned removeAllObjects];
    gShotNative = nil;
}
void WCGShotNativeInstall(void);
void WCGShotNativeCheck(UIView *tool) {
    if (!tool) return;
    if (!WCGShotSendEnabled()) { if (gShotPinned.count) { WCGShotUnpinAll(); WCGDiagOnChange(@"shot native hidden off", nil); } return; }
    WCGShotNativeInstall();
    for (UIView *s in tool.subviews) if (WCGShotIsCaptureBtn(s)) WCGShotPinNative((UIButton *)s);
}
static IMP gShotOrigDidAdd = NULL;
static void WCGShotToolDidAdd(UIView *self, SEL _cmd, UIView *sub) {
    if (gShotOrigDidAdd) ((void (*)(id, SEL, UIView *))gShotOrigDidAdd)(self, _cmd, sub);
    if (![sub isKindOfClass:[UIButton class]] || !WCGShotSendEnabled()) return;
    @try {
        if (WCGShotIsCaptureBtn(sub)) { WCGShotPinNative((UIButton *)sub); return; }
        // target 可能加完 subview 才设：下一拍再认
        __weak UIView *wt = self;
        dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGShotNativeCheck(wt); } @catch (__unused NSException *e) {} });
    } @catch (__unused NSException *e) {}
}
// 0.1-4h 第 4 项：微信自己显示 / 摆截图建议（MMInputToolView showSendCaptrueViewAnimated: / layoutSendCaptrueView / layoutSendCaptrueViewAnimated:，
//   名字在 api dump 里证实过）：原实现之后（动画已经在原实现里开始）把建议按钮（target-action onSendCaptrueButtonClicked:）再压成看不见 + 不接触摸 +
//   去掉层上的动画，下一拍再压一次（动画完成回调可能设回）。显示 / 收起记成「微信想显示」，我们的气泡（⊕ 菜单开着时）用它的图。tag 86 关着：什么都不做
static BOOL gShotNativeWant = NO;
static IMP gShotOrigShowA = NULL, gShotOrigLayout = NULL, gShotOrigLayoutA = NULL, gShotOrigHideA = NULL, gShotOrigHide = NULL;
static void WCGShotNativeHideIn(UIView *tool, NSString *via) {
    if (!tool || !WCGShotSendEnabled()) return;
    UIButton *hit = nil;
    for (UIView *s in tool.subviews) {
        if (WCGShotIsCaptureBtn(s)) { hit = (UIButton *)s; break; }
        for (UIView *s2 in s.subviews) if (WCGShotIsCaptureBtn(s2)) { hit = (UIButton *)s2; break; }
        if (hit) break;
    }
    if (!hit) { WCGDiagOnChange([NSString stringWithFormat:@"shot native hidden via=%@ found=0", via], nil); return; }
    WCGShotPinNative(hit);
    if (!WCGPinIsInvisible(hit)) { if (hit.alpha > 0.001) hit.alpha = 0; }   // 钉住时不经 setAlpha:（会被记成微信想要的值）
    if (!hit.layer.hidden) hit.layer.hidden = YES;
    if (hit.userInteractionEnabled) hit.userInteractionEnabled = NO;
    [hit.layer removeAllAnimations];
    WCGDiagOnChange([NSString stringWithFormat:@"shot native hidden via=%@", via], [NSString stringWithFormat:@"shot native hidden via=%@ pin=%d want=%d frame=%@", via, WCGPinIsInvisible(hit), gShotNativeWant, NSStringFromCGRect(hit.frame)]);
}
static void WCGShotNativeAfter(UIView *tool, NSString *via) {
    @try { WCGShotNativeHideIn(tool, via); } @catch (__unused NSException *e) {}
    __weak UIView *wt = tool;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGShotNativeHideIn(wt, [via stringByAppendingString:@"+1"]); } @catch (__unused NSException *e) {} });
}
static void WCGShotHookShowA(UIView *self, SEL _cmd, BOOL a) {
    if (gShotOrigShowA) ((void (*)(id, SEL, BOOL))gShotOrigShowA)(self, _cmd, a);
    if (!WCGShotSendEnabled()) return;
    gShotNativeWant = YES;
    WCGShotNativeAfter(self, @"show");
}
static void WCGShotHookLayout(UIView *self, SEL _cmd) {
    if (gShotOrigLayout) ((void (*)(id, SEL))gShotOrigLayout)(self, _cmd);
    if (WCGShotSendEnabled()) WCGShotNativeAfter(self, @"layout");
}
static void WCGShotHookLayoutA(UIView *self, SEL _cmd, BOOL a) {
    if (gShotOrigLayoutA) ((void (*)(id, SEL, BOOL))gShotOrigLayoutA)(self, _cmd, a);
    if (WCGShotSendEnabled()) WCGShotNativeAfter(self, @"layoutAnim");
}
static void WCGShotHookHideA(UIView *self, SEL _cmd, BOOL a) {
    gShotNativeWant = NO;
    if (gShotOrigHideA) ((void (*)(id, SEL, BOOL))gShotOrigHideA)(self, _cmd, a);
}
static void WCGShotHookHide(UIView *self, SEL _cmd) {
    gShotNativeWant = NO;
    if (gShotOrigHide) ((void (*)(id, SEL))gShotOrigHide)(self, _cmd);
}
// 参数个数 / 类型对得上才钩（BOOL = 'B' 或 'c'）
static BOOL WCGShotSigOK(Class c, SEL s, BOOL boolArg) {
    Method m = c ? class_getInstanceMethod(c, s) : NULL;
    if (!m) return NO;
    unsigned int n = method_getNumberOfArguments(m);
    if (!boolArg) return n == 2;
    if (n != 3) return NO;
    char t[16] = {0};
    method_getArgumentType(m, 2, t, sizeof(t));
    return t[0] == 'B' || t[0] == 'c';
}
void WCGShotNativeInstall(void) {
    static BOOL done = NO;
    if (done || !WCGShotSendEnabled()) return;
    done = YES;
    Class c = NSClassFromString(@"MMInputToolView");
    NSString *how = nil;
    gShotOrigDidAdd = WCGHookOwnOrAdd(c, @selector(didAddSubview:), (IMP)WCGShotToolDidAdd, &how);
    NSMutableString *hs = [NSMutableString string];
    struct { const char *name; IMP repl; IMP *orig; BOOL b; } tab[] = {
        {"showSendCaptrueViewAnimated:", (IMP)WCGShotHookShowA, &gShotOrigShowA, YES},
        {"layoutSendCaptrueView", (IMP)WCGShotHookLayout, &gShotOrigLayout, NO},
        {"layoutSendCaptrueViewAnimated:", (IMP)WCGShotHookLayoutA, &gShotOrigLayoutA, YES},
        {"hideSendCaptrueViewAnimated:", (IMP)WCGShotHookHideA, &gShotOrigHideA, YES},
        {"hideSendCaptrueView", (IMP)WCGShotHookHide, &gShotOrigHide, NO},
    };
    for (size_t i = 0; i < sizeof(tab) / sizeof(tab[0]); i++) {
        SEL s = sel_registerName(tab[i].name);
        NSString *h = @"missing";
        if (class_getInstanceMethod(c, s)) {
            if (!WCGShotSigOK(c, s, tab[i].b)) h = @"sig";
            else { NSString *h2 = nil; *tab[i].orig = WCGHookOwnOrAdd(c, s, tab[i].repl, &h2); h = h2 ?: @"-"; }
        }
        [hs appendFormat:@" %s=%@", tab[i].name, h];
    }
    WCGDiagOnChange(@"shot native hook", [NSString stringWithFormat:@"shot native hook didAddSubview=%@%@", how ?: @"-", hs]);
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
    UIButton *nb = gShotNative;   // 0.1-4g：钉住的微信建议按钮（看不见，但微信想让它显示 = 有新截图）
    if (nb.window && [gShotPinned containsObject:nb] && (WCGPinWantsVisible(nb) || gShotNativeWant)) {   // 0.1-4h：或微信刚 show 过（钉不住时看 show / hide 钩子）
        if (gShotWeChat != nb) { gShotWeChat = nb; gShotWeChatAlpha = 1; }
        NSString *isrc = nil;
        UIImage *img = WCGShotPickImage(nb, &isrc);
        { NSString *il = [NSString stringWithFormat:@"shot img src=%@ size=%@", isrc ?: @"-", img ? NSStringFromCGSize(img.size) : @"-"]; WCGDiagOnChange(il, il); }
        WCGDiagOnChange([NSString stringWithFormat:@"shot found phase=%@ cls=%@ pinned=1", phase, NSStringFromClass(object_getClass(nb))], nil);
        if (!img) { WCGDiagOnChange(@"shot img none", @"shot img none (no bubble)"); return YES; }
        gShotImage = img;
        WCGShotShowBubble(ov, gShotCard, img);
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
    if ([gShotPinned containsObject:c]) return;   // 0.1-4g 第 6 项：钉着的建议按钮一直看不见，不换回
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
        if (x != root && (x.hidden || x.alpha < 0.01)) continue;   // 0.1-4g：根（看不见的预览页）本身 alpha 0 不算
        if ([x isKindOfClass:[UIControl class]] && ((UIControl *)x).allTargets.count) { NSString *t = WCGShotCtlTitle(x); if (t.length && match(t)) return (UIControl *)x; }
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}

// ---------------- 0.1-4g 第 1 项：看不见的预览 ----------------
static CFTimeInterval gShotHideUntil = 0;       // 我们触发了建议按钮：这段时间里弹出的预览页走看不见
static BOOL gShotHideOrig = NO;
static BOOL gShotHideActive = NO;               // 这次已经接管（WCGShotAfterRoute 不再动）
static BOOL gShotHideSentFlag = NO;
static BOOL gShotHideTook = NO;                 // 这次按下的预览被我们接管过（看不见 / 已显出）
static CFTimeInterval gShotHideT0 = 0;
static NSString *gShotHideMode = nil;           // present / push
static __weak UIViewController *gShotHidePreview = nil;
static __weak UIViewController *gShotHideHostVC = nil;   // present：被弹的那个（可能是包着预览的导航）
static UIView *gShotHideCover = nil;            // push：窗口快照
static UIViewController *WCGShotPreviewIn(UIViewController *vc) {
    Class pc = NSClassFromString(@"MMCapturePreviewBrowserController");
    if (!pc || !vc) return nil;
    if ([vc isKindOfClass:pc]) return vc;
    if ([vc isKindOfClass:[UINavigationController class]]) for (UIViewController *c in ((UINavigationController *)vc).viewControllers) if ([c isKindOfClass:pc]) return c;
    return nil;
}
static void WCGShotHideReveal(NSString *why) {
    UIViewController *h = gShotHideHostVC;
    if (h.isViewLoaded) h.view.alpha = 1;
    UIViewController *pv = gShotHidePreview;
    if (pv.isViewLoaded && pv.view.alpha < 0.01) pv.view.alpha = 1;
    if (gShotHideCover) { [gShotHideCover removeFromSuperview]; gShotHideCover = nil; }
    gShotHideActive = NO;
    if (why) WCGDiagLog([NSString stringWithFormat:@"shot hidden reveal why=%@ mode=%@ ms=%.0f", why, gShotHideMode ?: @"-", (CACurrentMediaTime() - gShotHideT0) * 1000]);
}
static void WCGShotPreviewDump(UIViewController *pv) {
    static BOOL done = NO;
    if (done || !pv.isViewLoaded) return;
    done = YES;
    NSMutableString *m = [NSMutableString stringWithFormat:@"shot preview dump cls=%@ present=%@ host=%@ style=%ld ctls=", NSStringFromClass(object_getClass(pv)), gShotHideMode ?: @"-",
        gShotHideHostVC ? NSStringFromClass(object_getClass(gShotHideHostVC)) : @"-", (long)gShotHideHostVC.modalPresentationStyle];
    NSMutableArray *q = [NSMutableArray arrayWithObject:pv.view];
    NSUInteger i = 0, k = 0;
    while (i < q.count && i < 2000 && k < 20) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UIControl class]] && ((UIControl *)x).allTargets.count) [m appendFormat:@"%@%@[%@]%@", k++ ? @"," : @"", NSStringFromClass(object_getClass(x)), WCGShotCtlTitle(x) ?: @"", WCGShotCtlActions((UIControl *)x)];
        [q addObjectsFromArray:x.subviews];
    }
    if (!k) [m appendString:@"-"];
    WCGDiagLog(m);
}
static void WCGShotHideFinish(int left) {   // 发完：等预览被微信收走再拿掉快照（push）
    UIViewController *pv = gShotHidePreview;
    BOOL gone = !pv || !pv.isViewLoaded || !pv.view.window;
    if (gone || left <= 0) {
        if (gShotHideCover) { UIView *cv = gShotHideCover; gShotHideCover = nil; [UIView animateWithDuration:0.15 animations:^{ cv.alpha = 0; } completion:^(__unused BOOL f) { [cv removeFromSuperview]; }]; }
        if (!gone) WCGShotHideReveal(@"notdismissed");
        gShotHideActive = NO;
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGShotHideFinish(left - 1); });
}
static void WCGShotHideDrive(void) {
    if (!gShotHideActive || gShotHideSentFlag) return;
    UIViewController *pv = gShotHidePreview;
    double ms = (CACurrentMediaTime() - gShotHideT0) * 1000;
    if (!pv) { gShotHideActive = NO; if (gShotHideCover) { [gShotHideCover removeFromSuperview]; gShotHideCover = nil; } WCGDiagLog(@"shot hidden gone before send"); return; }
    if (ms > 1000) { WCGShotHideReveal(@"timeout"); return; }
    if (pv.isViewLoaded && pv.view.window) {
        WCGShotPreviewDump(pv);
        UIControl *send = WCGShotFindCtl(pv.view, ^BOOL(NSString *t) { return [t hasPrefix:@"发送"] || [t isEqualToString:@"Send"]; });
        if (send && send.enabled) {
            BOOL orig = NO;
            if (gShotHideOrig) {
                UIControl *oc = WCGShotFindCtl(pv.view, ^BOOL(NSString *t) { return [t rangeOfString:@"原图"].location != NSNotFound || [t rangeOfString:@"Full Image"].location != NSNotFound; });
                if (oc) { if (!oc.isSelected) [oc sendActionsForControlEvents:UIControlEventTouchUpInside]; orig = oc.isSelected; }
                else WCGDiagLog(@"shot original unsupported (no 原图 control in hidden preview)");
            }
            gShotHideSentFlag = YES;
            __weak UIControl *ws = send;
            BOOL origSel = orig;
            dispatch_async(dispatch_get_main_queue(), ^{   // 原图选上后下一拍再发
                UIControl *s2 = ws;
                if (!s2 || !s2.window) { WCGShotHideReveal(@"sendgone"); return; }
                @try { [s2 sendActionsForControlEvents:UIControlEventTouchUpInside]; } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"shot hidden send EXC %@", e.reason]); WCGShotHideReveal(@"exc"); return; }
                static int n = 0;
                if (n++ < 20) WCGDiagLog([NSString stringWithFormat:@"shot sent via=hidden-preview ms=%.0f orig=%d mode=%@ ctl=%@", (CACurrentMediaTime() - gShotHideT0) * 1000, origSel, gShotHideMode ?: @"-", WCGShotCtlActions(s2)]);
                WCGShotHideFinish(40);
            });
            return;
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.03 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGShotHideDrive(); });
}
// UIKitHooks.xm 的 present / push 钩子最前面调：返回 YES = 调用方把 animated 改成 NO
BOOL WCGShotPreviewIntercept(UIViewController *host, UIViewController *vc, BOOL push) {
    if (gShotHideUntil <= 0 || !vc) return NO;
    if (CACurrentMediaTime() > gShotHideUntil) { gShotHideUntil = 0; return NO; }
    UIViewController *pv = nil;
    @try { pv = WCGShotPreviewIn(vc); } @catch (__unused NSException *e) { pv = nil; }
    if (!pv) return NO;
    gShotHideUntil = 0;
    gShotHideActive = YES; gShotHideSentFlag = NO; gShotHideTook = YES;
    gShotHidePreview = pv;
    gShotHideMode = push ? @"push" : @"present";
    @try {
        if (push) {
            gShotHideHostVC = nil;
            UIWindow *w = host.view.window;
            UIView *snap = w ? [w snapshotViewAfterScreenUpdates:NO] : nil;
            if (snap) { snap.frame = w.bounds; snap.userInteractionEnabled = YES; [w addSubview:snap]; gShotHideCover = snap; }
        } else {
            gShotHideHostVC = vc;
            UIModalPresentationStyle st = vc.modalPresentationStyle;
            if (st == UIModalPresentationFullScreen || st == UIModalPresentationAutomatic || st == UIModalPresentationPageSheet || st == UIModalPresentationFormSheet) vc.modalPresentationStyle = UIModalPresentationOverFullScreen;   // 下面的聊天页不撤
            vc.view.alpha = 0;
        }
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"shot hidden setup EXC %@", e.reason]); }
    WCGDiagOnChange([NSString stringWithFormat:@"shot hidden intercept mode=%@", gShotHideMode], [NSString stringWithFormat:@"shot hidden intercept mode=%@ vc=%@ host=%@", gShotHideMode, NSStringFromClass(object_getClass(vc)), NSStringFromClass(object_getClass(host))]);
    dispatch_async(dispatch_get_main_queue(), ^{ WCGShotHideDrive(); });
    return YES;
}
static void WCGShotAfterRoute(UIWindow *w, UIViewController *before, BOOL wantOriginal, int left) {
    if (gShotHideTook) return;   // 0.1-4g：看不见的预览接管了（显出后也不再自动点）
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
        gShotHideUntil = CACurrentMediaTime() + 1.5; gShotHideOrig = wantOriginal; gShotHideT0 = CACurrentMediaTime();   // 0.1-4g 第 1 项
        gShotHideActive = NO; gShotHideSentFlag = NO; gShotHideTook = NO;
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
