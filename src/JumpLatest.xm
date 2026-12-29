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

@interface WCGJumpButton : UIButton <UIGestureRecognizerDelegate>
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

// 0.1-2y 第 1 项：微信下方「N条新消息」胶囊（UIButton {{325,770},{115,40}}）放进右侧一列：右边 = right（= @我胶囊右边）、底边 = bottom
//   （调用方给 = @我胶囊上边 − 8；@我胶囊不显示 = @我胶囊本来的位置）。
// 0.1-3a 第 1 项：设备诊断 `pill stack frame={{296,768},{126,40}}`，截图（IMG_2986）上胶囊却在微信自己的位置（x≈325、y≈771，右边贴屏幕边）、字被截成「1条新...」：
//   我们设的 frame 被微信之后的布局（自己的 setFrame / 约束走 setCenter+setBounds / 出现动画）改回去了，而我们只在表格滚动 / 输入栏布局时才再放 → 停着不动时就是微信的位置。
//   现在：① 目标记成聊天页（vc.view）坐标的矩形 + 胶囊本身（弱引用），每次用 convertPoint 换到胶囊当时 superview 的坐标（superview 自己挪了也对）；
//   ② UIButton 的 setCenter: / setBounds: / setFrame:（WCGHookOwnOrAdd，只在 UIButton 上，第一次放胶囊时装；别的按钮只多一次指针比较）：
//      是这个胶囊、目标有效时把中心 / 尺寸换成目标（transform 不碰，出现动画照样在目标位置上做）；微信把它挪到屏幕外（左边 ≥ 屏宽 / 上边 ≥ 屏高 = 它在藏）→ 放手不管；
//      诊断 `pill stack fix via=center|bounds|frame`（每种一次）、`pill stack release why=`（每种一次）；
//   ③ 宽 = 按它自己的内容量（不再等于 @我胶囊宽，0.1-2z 那套删掉）：标题（带属性标题按属性量，否则 titleLabel 当时真正的字体）+ 图标宽 + 6 + 左右各 max(16, contentEdgeInsets)，
//      不小于 sizeThatFits，≤ 屏宽 − 24；UIButtonConfiguration 的按钮直接用 sizeThatFits；不是按钮 = 原宽。字 / 字体 / 图没变不重量。
//   诊断 `pill stack frame= h= w=`（变了才记）。
// 0.1-4g 第 8 项：右边的胶囊（顶部 slot 0 / 底部「N条新消息」slot 1）被微信收起时：微信算的目标是按它自己原来的位置（比我们放的靠左），
//   钉位置的 setFrame: 钩子以前先让原实现设上（动画块里 = 起一段往左的动画）再拉回 → 看起来往左漂。现在：
//   • 容器的 setFrame: 先换成要的位置再交给原实现（不再先往左设）；
//   • 动画块里（UIView inheritedAnimationDuration > 0）微信要的中心比它上一次要的往右挪了 / 挪到屏幕外 = 它在收：我们把容器送到屏幕右边外面（左边 ≥ 屏宽 + 6），
//     跟着微信同一段动画（它自己的淡出照旧），之后它再设什么都留在外面；它往左挪回来 = 又出来了，照常钉住。我们自己的摆放调用不算。
//   一次性 `edge tip hide seq` 记收起那 0.5 秒里容器 / 胶囊的 frame / transform / alpha。
static void *gEdgeReqFor[2] = {NULL, NULL};
static CGFloat gEdgeReqX[2] = {0, 0};
static BOOL gEdgeReqValid[2] = {NO, NO};
static BOOL gEdgeHiding[2] = {NO, NO};
static BOOL gEdgeOwnSet = NO;
static BOOL WCGEdgeHiding(int slot) { return slot >= 0 && slot < 2 && gEdgeHiding[slot]; }
static void WCGEdgeReset(int slot) { if (slot < 0 || slot > 1) return; gEdgeReqFor[slot] = NULL; gEdgeReqValid[slot] = NO; gEdgeHiding[slot] = NO; }
static void WCGEdgeGuardStart(void);   // 0.1-4m-b 第 3 / 4 项（下面）
static BOOL WCGEdgeInner(UIView *p, int slot, NSString *why);
static void *gWCGStackPillRaw = NULL;          // 只做指针比较（不解引用）
static __weak UIView *gWCGStackPill = nil, *gWCGStackRoot = nil;
static CGRect gWCGStackTarget;                 // vc.view 坐标
static IMP gWCGStackOrigCenter, gWCGStackOrigBounds, gWCGStackOrigFrame;
// 0.1-4 第 5 项：底部胶囊也挪容器（同 0.1-3d 顶部）：胶囊挪出它的容器边界后 hitTest 到不了 → 点了没反应。
//   容器 = 胶囊的 superview（不是聊天页视图、是微信自己的类）；容器高 ≤ 120 → 容器平移到「左上 = 目标左上 − off」、宽高撑到装得下胶囊，胶囊留在容器里原偏移 off；
//   容器的 setCenter / setBounds / setFrame 钩子（和顶部共用 WCGCont*）只认这一个实例；兜底 pointInside / hitTest：点在胶囊框里 = 交给胶囊。
//   放手（胶囊藏了 / 不在了 / 开关关）时容器放回抓住时的中心 / 尺寸。诊断 `bottom pill container cls= frame= sup= clips= off= move=`（一次）、`bottom pill hit=`（一次：放好后屏幕上点胶囊中心会落到谁）。
static void *gWCGStackCRaw = NULL;             // 抓着的容器（只做指针比较）
static __weak UIView *gWCGStackCont = nil;
static BOOL gWCGStackCMove = NO;
static CGPoint gWCGStackCOrigC; static CGRect gWCGStackCOrigB;
static CGPoint gWCGStackOff; static CGSize gWCGStackCSize;
static void *gWCGStackOffFor = NULL; static CGPoint gWCGStackOffSaved;
static void WCGStackRelease(NSString *why) {
    if (!gWCGStackPillRaw) return;
    UIView *ct = gWCGStackCont;
    BOOL moved = gWCGStackCRaw && gWCGStackCMove;
    gWCGStackPillRaw = NULL; gWCGStackPill = nil; gWCGStackRoot = nil;
    gWCGStackCRaw = NULL; gWCGStackCont = nil; gWCGStackCMove = NO;
    WCGEdgeReset(1);
    if (moved && ct) { @try { CGRect b = ct.bounds; b.size = gWCGStackCOrigB.size; ct.bounds = b; ct.center = gWCGStackCOrigC; } @catch (__unused NSException *e) {} }
    WCGDiagOnChange([NSString stringWithFormat:@"pill stack release why=%@", why], [NSString stringWithFormat:@"pill stack release why=%@", why]);
}
// 这个胶囊此刻该在的中心（superview 坐标）/ 尺寸；不是它 / 目标无效 = NO
static BOOL WCGStackWant(UIView *v, CGPoint *c, CGSize *z) {
    if ((__bridge void *)v != gWCGStackPillRaw) return NO;
    UIView *p = gWCGStackPill, *root = gWCGStackRoot, *sup = v.superview;
    if (p != v || !root || !sup || !root.window || v.window != root.window) return NO;
    CGRect t = gWCGStackTarget;
    if (c) {
        if (gWCGStackCRaw && gWCGStackCMove && sup == gWCGStackCont) *c = CGPointMake(sup.bounds.origin.x + gWCGStackOff.x + t.size.width / 2.0, sup.bounds.origin.y + gWCGStackOff.y + t.size.height / 2.0);   // 0.1-4：容器里的原偏移
        else *c = [root convertPoint:CGPointMake(CGRectGetMidX(t), CGRectGetMidY(t)) toView:sup];
    }
    if (z) *z = t.size;
    return YES;
}
// 0.1-4：底部容器要放的中心 / 大小
static BOOL WCGStackCWant(UIView *v, CGPoint *c, CGSize *z) {
    if ((__bridge void *)v != gWCGStackCRaw || !gWCGStackCMove) return NO;
    UIView *ct = gWCGStackCont, *root = gWCGStackRoot, *sup = v.superview;
    if (ct != v || !root || !sup || !root.window || v.window != root.window) return NO;
    CGRect t = gWCGStackTarget;
    CGSize cz = gWCGStackCSize;
    if (c) *c = [root convertPoint:CGPointMake(t.origin.x - gWCGStackOff.x + cz.width / 2.0, t.origin.y - gWCGStackOff.y + cz.height / 2.0) toView:sup];
    if (z) *z = cz;
    return YES;
}
static BOOL WCGStackOffscreen(UIView *v, CGPoint c, CGSize z) {   // 微信把它挪出屏幕 = 它在藏
    UIView *sup = v.superview;
    CGRect r = [sup convertRect:CGRectMake(c.x - z.width / 2.0, c.y - z.height / 2.0, z.width, z.height) toView:nil];
    CGRect sb = v.window ? v.window.bounds : [UIScreen mainScreen].bounds;
    return CGRectGetMinX(r) >= CGRectGetMaxX(sb) - 1 || CGRectGetMaxX(r) <= CGRectGetMinX(sb) + 1 || CGRectGetMinY(r) >= CGRectGetMaxY(sb) - 1;
}
static void WCGStackSetCenter(UIView *self, SEL _cmd, CGPoint c) {
    CGPoint wc; CGSize wz;
    if (gWCGStackPillRaw == (__bridge void *)self) {
        @try {
            if (WCGStackWant(self, &wc, &wz)) {
                if (WCGStackOffscreen(self, c, self.bounds.size)) WCGStackRelease(@"offscreen");
                else if (fabs(wc.x - c.x) > 0.5 || fabs(wc.y - c.y) > 0.5) { WCGDiagOnChange(@"pill stack fix via=center", @"pill stack fix via=center"); c = wc; }
            }
        } @catch (__unused NSException *e) {}
    }
    ((void (*)(id, SEL, CGPoint))gWCGStackOrigCenter)(self, _cmd, c);
}
static void WCGStackSetBounds(UIView *self, SEL _cmd, CGRect b) {
    CGSize wz;
    if (gWCGStackPillRaw == (__bridge void *)self) {
        @try {
            if (WCGStackWant(self, NULL, &wz) && (fabs(wz.width - b.size.width) > 0.5 || fabs(wz.height - b.size.height) > 0.5)) {
                WCGDiagOnChange(@"pill stack fix via=bounds", @"pill stack fix via=bounds");
                b.size = wz;
            }
        } @catch (__unused NSException *e) {}
    }
    ((void (*)(id, SEL, CGRect))gWCGStackOrigBounds)(self, _cmd, b);
}
static void WCGStackSetFrame(UIView *self, SEL _cmd, CGRect f) {
    if (gWCGStackPillRaw == (__bridge void *)self) {   // 0.1-4g 第 8 项：先换成要的再交给原实现（不再先设微信的再拉回 = 动画里漂）
        @try {
            CGPoint wc; CGSize wz;
            if (WCGStackWant(self, &wc, &wz)) {
                if (WCGStackOffscreen(self, CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f)), f.size)) WCGStackRelease(@"offscreen");
                else {
                    CGRect nf = CGRectMake(wc.x - wz.width / 2.0, wc.y - wz.height / 2.0, wz.width, wz.height);
                    if (!CGRectEqualToRect(CGRectIntegral(nf), CGRectIntegral(f))) { WCGDiagOnChange(@"pill stack fix via=frame", @"pill stack fix via=frame"); f = nf; }
                }
            }
        } @catch (__unused NSException *e) {}
    }
    ((void (*)(id, SEL, CGRect))gWCGStackOrigFrame)(self, _cmd, f);
}
static BOOL WCGStackHooksInstall(void) {
    static int state = 0;   // 0 没装 1 装好 -1 装不上
    if (state) return state > 0;
    NSString *h1 = nil, *h2 = nil, *h3 = nil;
    Class c = [UIButton class];
    gWCGStackOrigCenter = WCGHookOwnOrAdd(c, @selector(setCenter:), (IMP)WCGStackSetCenter, &h1);
    gWCGStackOrigBounds = gWCGStackOrigCenter ? WCGHookOwnOrAdd(c, @selector(setBounds:), (IMP)WCGStackSetBounds, &h2) : NULL;
    gWCGStackOrigFrame = gWCGStackOrigBounds ? WCGHookOwnOrAdd(c, @selector(setFrame:), (IMP)WCGStackSetFrame, &h3) : NULL;
    state = (gWCGStackOrigCenter && gWCGStackOrigBounds && gWCGStackOrigFrame) ? 1 : -1;
    if (state < 0) WCGDiagLog([NSString stringWithFormat:@"pill stack hook fail center=%@ bounds=%@ frame=%@", h1 ?: @"-", h2 ?: @"-", h3 ?: @"-"]);
    return state > 0;
}
// 0.1-3b：设备诊断 `pill stack frame={{307,768},{115,40}} w=fit`：宽停在微信原来的 115，字被截成「1条新...」。
//   改成：不设任何宽度上下限（不夹、不等于 @我胶囊、不退回 115、不拿 sizeThatFits 兜底），在我们的 15 Medium 字体换上之后量：
//   显示字的那个 UILabel（titleLabel 有字就是它；否则胶囊里 ≤2 层、文字非空的 UILabel = 微信自己的标签）用它当时的字体 boundingRect
//   + 图标宽（按钮 currentImage / 胶囊里 ≤24pt 的小 UIImageView）+ 有图标时 6 + 左右各 max(16, contentEdgeInsets)。
//   同时把那个标签设成单行、NSLineBreakByClipping、不自动缩字；titleEdgeInsets 清零；自定义标签 sizeToFit 后和图标一起水平居中。
//   字 / 字体变了（setTitle / setAttributedTitle 钩子 → 胶囊样式 → WCGStackPillContentChanged）马上重量，保持右边、底边不动。
//   诊断 `pill sub dump`（每个进程一次）、`pill stack frame= w= textW= font=`（变了才记）。
static UILabel *WCGStackTextLabel(UIView *p) {
    if ([p isKindOfClass:[UIButton class]]) {
        UILabel *tl = ((UIButton *)p).titleLabel;
        if (tl && !tl.hidden && (tl.text.length || tl.attributedText.length)) return tl;
    }
    NSMutableArray *vs = [NSMutableArray array];
    for (UIView *c in p.subviews) { [vs addObject:c]; [vs addObjectsFromArray:c.subviews]; }
    for (UIView *x in vs) if ([x isKindOfClass:[UILabel class]] && !x.hidden && ((UILabel *)x).text.length) return (UILabel *)x;
    return nil;
}
static UIView *WCGStackIconView(UIView *p, UILabel *l) {   // 自定义标签旁边的小图标
    for (UIView *c in p.subviews) {
        if (![c isKindOfClass:[UIImageView class]] || c.hidden || !((UIImageView *)c).image) continue;
        if ([p isKindOfClass:[UIButton class]] && c == ((UIButton *)p).imageView) continue;
        if (c.bounds.size.width <= 24 && c.bounds.size.height <= 24 && c != (UIView *)l) return c;
    }
    return nil;
}
static void WCGStackSubDump(UIView *p) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSMutableString *m = [NSMutableString stringWithFormat:@"pill sub dump cls=%@ frame=%@", NSStringFromClass(object_getClass(p)), NSStringFromCGRect(p.frame)];
    if ([p isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)p;
        BOOL cfg = NO;
        if (@available(iOS 15.0, *)) cfg = b.configuration != nil;
        [m appendFormat:@" titleEI=%@ imageEI=%@ contentEI=%@ cfg=%d", NSStringFromUIEdgeInsets(b.titleEdgeInsets), NSStringFromUIEdgeInsets(b.imageEdgeInsets), NSStringFromUIEdgeInsets(b.contentEdgeInsets), cfg];
    }
    NSMutableArray *vs = [NSMutableArray array];
    for (UIView *c in p.subviews) { [vs addObject:c]; [vs addObjectsFromArray:c.subviews]; }
    for (UIView *x in vs) {
        [m appendFormat:@" | %@%@", NSStringFromClass(object_getClass(x)), NSStringFromCGRect(x.frame)];
        if ([x isKindOfClass:[UILabel class]]) { UILabel *l = (UILabel *)x; [m appendFormat:@" text=%@ pt=%.1f lines=%ld lb=%ld fit=%d", l.text ?: @"-", l.font.pointSize, (long)l.numberOfLines, (long)l.lineBreakMode, l.adjustsFontSizeToFitWidth]; }
        if (x.hidden) [m appendString:@" hidden"];
    }
    WCGDiagLog(m);
}
// 胶囊按自己内容要的宽（量之前先把显示字的标签理好）；量不出 = 当前宽。textW / font 给诊断
static CGFloat WCGStackFitWidthEx(UIView *p, CGFloat *textW, CGFloat *fontPt, BOOL dump) {   // 0.1-3c：顶部按钮也用（不记 pill sub dump）
    CGFloat cur = p.bounds.size.width;
    if (dump) WCGStackSubDump(p);
    UILabel *l = WCGStackTextLabel(p);
    if (!l) return cur;
    UIButton *b = [p isKindOfClass:[UIButton class]] ? (UIButton *)p : nil;
    if (l.numberOfLines != 1) l.numberOfLines = 1;
    if (l.lineBreakMode != NSLineBreakByClipping) l.lineBreakMode = NSLineBreakByClipping;
    if (l.adjustsFontSizeToFitWidth) l.adjustsFontSizeToFitWidth = NO;
    if (b && !UIEdgeInsetsEqualToEdgeInsets(b.titleEdgeInsets, UIEdgeInsetsZero)) b.titleEdgeInsets = UIEdgeInsetsZero;
    UIFont *f = l.font;
    NSAttributedString *at = l.attributedText;
    CGFloat tw = 0;
    if (at.length) {
        NSMutableAttributedString *ma = [at mutableCopy];
        if (f) [ma addAttribute:NSFontAttributeName value:f range:NSMakeRange(0, ma.length)];   // 标签当时真正的字体
        tw = ceil([ma boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, 200) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.width);
    } else if (l.text.length && f) tw = ceil([l.text boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, 200) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName: f} context:nil].size.width);
    if (textW) *textW = tw;
    if (fontPt) *fontPt = f.pointSize;
    if (tw <= 0) return cur;
    UIView *icon = (b && l == b.titleLabel) ? nil : WCGStackIconView(p, l);
    CGFloat iw = 0;
    if (b && l == b.titleLabel) { UIImage *im = b.currentImage; iw = im ? im.size.width : 0; }
    else if (icon) iw = icon.bounds.size.width;
    CGFloat padL = 16, padR = 16;
    if (b) { UIEdgeInsets ci = b.contentEdgeInsets; padL = MAX(16, ci.left); padR = MAX(16, ci.right); }
    if (@available(iOS 15.0, *)) {
        if (b.configuration) {   // 配置按钮：它自己的内边距 / 换行也理一下
            UIButtonConfiguration *cf = b.configuration;
            NSDirectionalEdgeInsets ni = cf.contentInsets;
            if (ni.leading != 16 || ni.trailing != 16 || cf.titleLineBreakMode != NSLineBreakByClipping) {
                ni.leading = 16; ni.trailing = 16; cf.contentInsets = ni; cf.titleLineBreakMode = NSLineBreakByClipping; b.configuration = cf;
            }
            padL = padR = 16;
        }
    }
    CGFloat gap = iw > 0 ? 6 : 0;
    CGFloat w = ceil(tw + iw + gap + padL + padR);
    if (!(b && l == b.titleLabel)) {   // 自定义标签：sizeToFit，和图标一起在新宽里水平居中
        [l sizeToFit];
        CGRect lf = l.frame; lf.size.width = MAX(lf.size.width, tw);
        UIView *ls = l.superview;
        CGFloat h = p.bounds.size.height;
        CGFloat x0 = round((w - (tw + iw + gap)) / 2.0);
        CGRect ir = icon ? icon.frame : CGRectZero;
        BOOL iconLeft = icon && CGRectGetMidX(ir) < CGRectGetMidX(l.frame);
        CGFloat lx = iconLeft ? x0 + iw + gap : x0;
        CGPoint lo = [p convertPoint:CGPointMake(lx, round((h - lf.size.height) / 2.0)) toView:ls];
        lf.origin = lo; l.frame = lf;
        if (icon) { CGFloat ix = iconLeft ? x0 : x0 + tw + gap; ir.origin = [p convertPoint:CGPointMake(ix, round((h - ir.size.height) / 2.0)) toView:icon.superview]; icon.frame = ir; }
    }
    return w;
}
static CGFloat WCGStackFitWidth(UIView *p, CGFloat *textW, CGFloat *fontPt) { return WCGStackFitWidthEx(p, textW, fontPt, YES); }
static void WCGStackLog(CGRect ti, CGFloat tw, CGFloat fpt, BOOL hooked) {
    static CGRect last; static CGFloat ltw = -1;
    if (CGRectEqualToRect(last, ti) && ltw == tw) return;
    last = ti; ltw = tw;
    WCGDiagLog([NSString stringWithFormat:@"pill stack frame=%@ w=%.0f textW=%.0f font=%.1f hook=%d", NSStringFromCGRect(ti), ti.size.width, tw, fpt, hooked]);
}
// 字 / 字体变了（Pill.xm 胶囊样式之后调）：重量宽，右边 / 底边不动
void WCGStackPillContentChanged(UIView *v) {
    if (!v || gWCGStackPillRaw != (__bridge void *)v) return;
    @try {
        if (!WCGStackWant(v, NULL, NULL)) return;
        CGFloat tw = 0, fpt = 0;
        CGFloat w = WCGStackFitWidth(v, &tw, &fpt);
        CGRect t = gWCGStackTarget;
        CGRect ti = CGRectMake(round(CGRectGetMaxX(t) - w), t.origin.y, w, t.size.height);
        gWCGStackTarget = ti;
        CGPoint wc; CGSize wz;
        if (!WCGStackWant(v, &wc, &wz)) return;
        CGRect bb = v.bounds;
        if (fabs(bb.size.width - wz.width) > 0.5 || fabs(bb.size.height - wz.height) > 0.5) { bb.size = wz; v.bounds = bb; }
        CGPoint c = v.center;
        if (fabs(c.x - wc.x) > 0.5 || fabs(c.y - wc.y) > 0.5) v.center = wc;
        WCGStackLog(ti, tw, fpt, YES);
    } @catch (__unused NSException *e) {}
}
static BOOL WCGContHooksInstall(Class cls, NSString *who);   // 0.1-4：下面（和顶部共用的容器钩子）
static CGRect WCGJumpPillPlace(UIViewController *vc, UIView *p, CGFloat right, CGFloat bottom) {
    UIView *iv = vc.view, *sup = p.superview;
    if (!sup) return CGRectNull;
    CGRect cur = [p convertRect:p.bounds toView:iv];
    if (CGRectGetMinX(cur) >= iv.bounds.size.width - 1) { WCGStackRelease(@"offscreen-place"); return CGRectNull; }   // 微信把它挪出去藏着
    CGSize z = p.bounds.size;
    CGFloat tw = 0, fpt = 0;
    z.width = WCGStackFitWidth(p, &tw, &fpt);   // 0.1-3b：不夹宽
    CGRect ti = CGRectMake(round(right - z.width), round(bottom - z.height), z.width, z.height);   // vc.view 坐标
    BOOL hooked = [p isKindOfClass:[UIButton class]] && WCGStackHooksInstall();
    // 0.1-4 第 5 项：容器（胶囊的 superview，不是聊天页视图）一起挪
    BOOL useC = hooked && sup != iv && sup.superview && ![sup isKindOfClass:[UIScrollView class]] && WCGContHooksInstall(object_getClass(sup), @"bottom");
    if (hooked && gWCGStackPillRaw != (__bridge void *)p) {   // 新抓（第一次 / 放手后再抓）
        gWCGStackCRaw = NULL; gWCGStackCont = nil; gWCGStackCMove = NO;
        if (useC) {
            gWCGStackCOrigC = sup.center; gWCGStackCOrigB = sup.bounds;
            CGPoint pc = p.center; CGSize pz = p.bounds.size;
            CGPoint off = CGPointMake(pc.x - pz.width / 2.0 - sup.bounds.origin.x, pc.y - pz.height / 2.0 - sup.bounds.origin.y);
            if (gWCGStackOffFor == (__bridge void *)p) off = gWCGStackOffSaved;
            off.x = MAX(off.x, 0); off.y = MAX(off.y, 0);
            gWCGStackOffFor = (__bridge void *)p; gWCGStackOffSaved = off; gWCGStackOff = off;
            gWCGStackCMove = gWCGStackCOrigB.size.height <= 120;
            static BOOL logged = NO;
            if (!logged) {
                logged = YES;
                WCGDiagLog([NSString stringWithFormat:@"bottom pill container cls=%@ frame=%@ sup=%@ clips=%d off=%@ move=%d btn=%@", NSStringFromClass(object_getClass(sup)), NSStringFromCGRect([sup convertRect:sup.bounds toView:iv]),
                    NSStringFromClass(object_getClass(sup.superview)), sup.clipsToBounds, NSStringFromCGPoint(off), gWCGStackCMove, NSStringFromCGRect(cur)]);
            }
        } else {
            static BOOL loggedNo = NO;
            if (!loggedNo) { loggedNo = YES; WCGDiagLog([NSString stringWithFormat:@"bottom pill container none sup=%@ iv=%d hooked=%d", NSStringFromClass(object_getClass(sup)), sup == iv, hooked]); }
        }
    }
    if (hooked) {
        gWCGStackTarget = ti; gWCGStackRoot = iv; gWCGStackPill = p; gWCGStackPillRaw = (__bridge void *)p;
        if (useC) {
            gWCGStackCont = sup; gWCGStackCRaw = (__bridge void *)sup;
            gWCGStackCSize = CGSizeMake(MAX(gWCGStackCOrigB.size.width, gWCGStackOff.x + z.width), MAX(gWCGStackCOrigB.size.height, gWCGStackOff.y + z.height));
        }
    }
    if (useC && WCGEdgeHiding(1)) return CGRectNull;   // 0.1-4g：微信正在收它（我们送去右边外面了）：不摆
    if (useC && gWCGStackCMove && gWCGStackCRaw == (__bridge void *)sup) {
        CGPoint cwc; CGSize cwz;
        if (WCGStackCWant(sup, &cwc, &cwz)) {
            gEdgeOwnSet = YES;
            CGRect cb = sup.bounds;
            if (fabs(cb.size.width - cwz.width) > 0.5 || fabs(cb.size.height - cwz.height) > 0.5) { cb.size = cwz; sup.bounds = cb; }
            CGPoint cc0 = sup.center;
            if (fabs(cc0.x - cwc.x) > 0.5 || fabs(cc0.y - cwc.y) > 0.5) sup.center = cwc;
            gEdgeOwnSet = NO;
        }
    }
    CGPoint wc;
    if (!WCGStackWant(p, &wc, NULL)) wc = [iv convertPoint:CGPointMake(CGRectGetMidX(ti), CGRectGetMidY(ti)) toView:sup];
    CGRect b = p.bounds;
    if (fabs(b.size.width - z.width) > 0.5 || fabs(b.size.height - z.height) > 0.5) { b.size = z; p.bounds = b; }
    CGPoint c = p.center;
    if (fabs(c.x - wc.x) > 0.5 || fabs(c.y - wc.y) > 0.5) p.center = wc;
    WCGStackLog(ti, tw, fpt, hooked);
    if (hooked) {   // 0.1-4m-b 第 4 项：里面的标签按新宽排好、每帧核对
        @try {
            WCGEdgeInner(p, 1, @"place");
            UILabel *fl = WCGStackTextLabel(p);
            NSString *ft = fl.text ?: @"-";
            WCGDiagOnChange([NSString stringWithFormat:@"bottom pill fit %@", ft], [NSString stringWithFormat:@"bottom pill fit text=%@ w=%.0f textW=%.0f lbl=%@ lblSup=%@", ft, z.width, tw,
                fl ? NSStringFromCGRect([fl.superview convertRect:fl.frame toView:p]) : @"-", fl.superview == p ? @"pill" : (fl ? NSStringFromClass(object_getClass(fl.superview)) : @"-")]);
            WCGEdgeGuardStart();
        } @catch (__unused NSException *e) {}
    }
    static BOOL hitLogged = NO;   // 0.1-4：一次：放好后点胶囊中心会落到谁（不是胶囊 / 它里面 = 还被挡着）
    if (!hitLogged && hooked && iv.window) {
        hitLogged = YES;
        __weak UIView *wp = p; __weak UIView *wiv = iv;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIView *pp = wp, *vv = wiv;
            if (!pp || !vv.window) return;
            CGPoint wpt = [pp convertPoint:CGPointMake(CGRectGetMidX(pp.bounds), CGRectGetMidY(pp.bounds)) toView:nil];
            UIView *h = [vv.window hitTest:wpt withEvent:nil];
            WCGDiagLog([NSString stringWithFormat:@"bottom pill hit=%@ inPill=%d cont=%d", h ? NSStringFromClass(object_getClass(h)) : @"nil", h && [h isDescendantOfView:pp], gWCGStackCRaw ? (gWCGStackCMove ? 2 : 1) : 0]);
        });
    }
    return ti;
}

// 0.1-2w 第 5 项：设备诊断 `chat new msg pill cands | … | WCGJumpButton{{378, -54}, {44, 44}} h=1`：按钮 y = −54 → 算出来的输入栏上边 = 0。
//   原因（诊断证实）：WCGChatToolOf 拿到的 MMInputToolView 是整屏高的视图（`plus find … frame={{390, 878}, …}` 是加号在它里面的坐标；
//   真正的按钮行容器 `InputToolContainerView{{0, 866}, {440, 90}}` 在它里面），用它的上边就是 0 → 按钮在屏幕上面、又被「y < 安全区顶 → 不显示」挡掉，
//   所以一直看不到、点不到。现在输入栏上边 = 从加号往上找（到 MMInputToolView 为止，不含）最高一层宽 ≥ 0.8 屏宽、高 ≤ 0.6 屏高的祖先的上边
//   （设备上就是 InputToolContainerView；表情 / 加号面板打开时它连面板一起变高 = 面板上边）；找不到 = 加号上边 − 12；
//   没有加号 = MMInputToolView 不是整屏高时用它，否则屏幕底 − 安全区 − 56。诊断 `jump btn anchor via=row:<类>|plus|tool|fallback top= H=`（每种来源记一次）。
static CGFloat WCGJumpBarTop(UIViewController *vc, UIView *tool, UIView *plus, NSString **via) {   // 0.1-3c：传 tool / plus（顶部按钮也用）
    UIView *iv = vc.view;
    CGFloat H = iv.bounds.size.height, W = iv.bounds.size.width;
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
// 0.1-4 第 4 项 → 0.1-4b 第 4 项：点了还是停在半路（设备 `jump bottom rounds=1 ok=1`：我们到了「已加载内容」的底，
//   但微信是懒加载更新的消息——只有用户拖 / 滚的时候才去拿下一页，contentSize 不是最终的）。
//   现在：先照旧滚到最后一行（动画），然后交给共用的 WCGChaseStart 底部模式（src/ScrollChase.xm）：到当前底、停稳 → 装作用户拖完
//   （表格 delegate 的公开 scrollViewWillBeginDragging: / DidScroll: / DidEndDragging:willDecelerate:NO / DidEndDecelerating:）→ 等 ≤0.4 秒看 contentSize 长没长，
//   长了 = 拿到新一页，滚到新底再来；不长 = 真到底。≤25 轮 / 4 秒；手指碰到表格就停；再点一次 = 重新来（旧的记 why=superseded）。
//   诊断 `jump bottom rounds=N grew=M ms=… ok=0|1 why=…`（每次点一行）；第一次点时一次性 `jump api dump`（聊天页类 + 表格 delegate 类上名字含
//   Bottom / Latest / LoadMore / loadNext / scrollTo / Newest 的方法名，只读名字、不调用，给以后找直接的路用）。
static void WCGJumpApiDump(UITableView *tv) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSArray *kws = @[@"Bottom", @"Latest", @"LoadMore", @"loadNext", @"scrollTo", @"Newest"];
    UIViewController *vc = WCGOwnerVCOf(tv);
    id d = tv.delegate;
    NSString *m = [NSString stringWithFormat:@"jump api dump vc=%@: %@ | dlg=%@: %@", vc ? NSStringFromClass([vc class]) : @"-", vc ? WCGChaseMethodNames([vc class], kws, 60) : @"-",
                   d ? NSStringFromClass([d class]) : @"-", (d && d != (id)vc) ? WCGChaseMethodNames([d class], kws, 60) : @"(same)"];
    WCGDiagLog(m.length > 3600 ? [m substringToIndex:3600] : m);
}
@implementation WCGJumpButton
// 0.1-4h 第 8 项：玻璃不接触摸，按钮里的子视图都不接触摸 → 触摸一定落到按钮自己（hitTest 兜底：落到子视图也算按钮）
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *h = [super hitTest:p withEvent:e];
    return (h && h != self && [h isDescendantOfView:self]) ? self : h;
}
- (void)wcgTapCtl { [self wcgTapVia:@"ctl"]; }
- (void)wcgTap { [self wcgTapVia:@"call"]; }
- (void)wcgTapVia:(NSString *)via {
    static int tapLogN = 0;
    if (tapLogN < 20) { tapLogN++; WCGDiagLog([NSString stringWithFormat:@"jump tap via=%@ ok=%d", via, self.wcgTable != nil && self.wcgTable.window != nil]); }
    @try {
        UITableView *tv = self.wcgTable;
        if (!tv) return;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        WCGJumpApiDump(tv);
        BOOL scrolled = NO;
        NSInteger ns = tv.numberOfSections;
        for (NSInteger s = ns - 1; s >= 0; s--) {
            NSInteger n = [tv numberOfRowsInSection:s];
            if (n <= 0) continue;
            [tv scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:n - 1 inSection:s] atScrollPosition:UITableViewScrollPositionBottom animated:YES];
            scrolled = YES;
            break;
        }
        if (!scrolled) [tv setContentOffset:CGPointMake(tv.contentOffset.x, WCGChaseBottomY(tv)) animated:YES];
        WCGChaseSpec *sp = [WCGChaseSpec new];
        sp.slot = @"jump";
        sp.tv = tv;
        sp.mode = 0;
        sp.dir = 1;
        sp.maxRounds = 25;
        sp.maxSec = 4.0;
        sp.growWait = 0.4;
        sp.rounds = 1;   // 上面那次滚动算第一轮
        __weak WCGChaseSpec *wsp = sp;
        sp.done = ^(BOOL ok, __unused NSIndexPath *ip, NSString *why, double ms) {
            WCGChaseSpec *x = wsp;
            WCGDiagLog([NSString stringWithFormat:@"jump bottom rounds=%d grew=%d ms=%.0f ok=%d why=%@", x.rounds, x.loads, ms, ok, why ?: @"-"]);
        };
        WCGChaseStart(sp);
    } @catch (__unused NSException *e) {}
}
@end

static BOOL WCGJumpAnyOn(void) { return WCGJumpLatestEnabled() || WCGAtMeEnabled(); }   // 0.1-2w：@我提示也用这套定位 / 滚动跟随
static void WCGJumpRemove(UIViewController *vc) {
    WCGAtMeRemove(vc);   // 0.1-2w
    WCGStackRelease(@"off");   // 0.1-3a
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
        // 0.1-4h 第 8 项：0.1-4g 让里面的玻璃可交互、自己接触摸 + 点按手势 → 设备上点不动了。改回：玻璃不接触摸（不可交互），按钮自己接 TouchUpInside → wcgTap，我们的 0.92 缩放
        [b addTarget:b action:@selector(wcgTapCtl) forControlEvents:UIControlEventTouchUpInside];
        WCGPressAnimAttach(b, @[b]);
        WCGGlassBtnRegister(g, b, @"jump");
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
    CGFloat barTop = WCGJumpBarTop(vc, b.wcgTool, b.wcgPlus, &anchorVia);
    if (plus && plus.window && !plus.hidden) right = CGRectGetMaxX([plus convertRect:plus.bounds toView:iv]);
    // 0.1-2x 第 1 项：按钮水平居中、输入栏上边往上 10；右侧一列（从下往上）= 微信「N条新消息」胶囊 → @我胶囊 → 回到原位
    CGRect r = CGRectMake(round(W / 2.0 - S / 2.0), round(barTop - 10 - S), S, S);
    CGFloat stackBottom = round(barTop - 10);
    // 0.1-2y 第 1 项：右侧一列（从下往上）= @我胶囊 → 微信「N条新消息」胶囊（右边对齐、间距 8）→ 回到原位
    __block CGRect pr = WCGJumpPillRect(vc, b);
    UIView *pill = b.wcgPill;
    if (CGRectIsNull(pr) || !pill) WCGStackRelease(@"gone");   // 0.1-3a：胶囊不见了 / 藏了 → 不再管它的位置
    CGFloat (^placePill)(CGFloat) = ^CGFloat(CGFloat y) {
        if (CGRectIsNull(pr) || !pill) return y;
        // 0.1-3b：和 @我胶囊屏幕上真正的框（转到 vc.view 坐标，含 transform）至少隔 8
        UIView *at = [iv viewWithTag:kWCGTagAtMeBtn];
        if (at && at.superview && !at.hidden && at.alpha > 0.01 && at.window == iv.window) {
            CGRect ar = [at convertRect:at.bounds toView:iv];
            if (CGRectGetMinY(ar) - 8 < y && CGRectGetMinY(ar) > y - 80) y = round(CGRectGetMinY(ar) - 8);
        }
        pr = WCGJumpPillPlace(vc, pill, right, y);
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
// ================= 0.1-3c：微信顶部「⌃ N条新消息」按钮（跳到第一条未读，导航栏下右上角，设备上右边伸出屏幕）挪位置（开关 tag 80，默认关）=================
// 找：聊天页（vc.view）里不在滚动视图下、看得见、文字含「条新消息」、中心在上半屏的 UILabel / UIButton（下半屏那个是底部胶囊，JumpLatest / Pill 管，不碰）；
//   是按钮就是它，否则往上 ≤3 层高 22–56、宽 ≥40 的视图。0.5 秒最多扫一次。诊断 `top pill dump`（每个进程一次：类、superview 类、frame、字、targets/actions、手势）。
// 放：中心 y = 导航栏下边 + 上下位置 ×（输入栏上边 − 导航栏下边），夹在这段里（按钮整个在里面）；右边 = 屏宽 − 右边距（没设 = @我胶囊右边距 = 屏宽 − 加号右边）；
//   宽 = 全部文字（WCGStackFitWidthEx，不设上下限）。高不动。点按不碰。
// 守：和 0.1-3a 底部胶囊同一套，只认这一个按钮指针：它是 UIButton → 先装底部胶囊的 UIButton 钩子再在 UIButton 上套我们的（链：我们 → 底部 → UIView）；
//   不是按钮 → 钩 UIView。微信把它挪出屏幕（藏起来的动画）= 这次不换（不放手，回来时马上又在我们的位置）；关开关 / 藏（hidden / alpha 0）/ 不在了 = 放手（关开关时放回抓住前的 frame）。
//   诊断 `top pill pos frame= pct= r= nav= bar=`（变了才记）、`top pill fix via=center|bounds|frame`（每种一次）、`top pill release why=`（每种一次）。
static BOOL WCGTopPillRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyTopPill]; }
BOOL WCGTopPillEnabled(void) { WCG_PREF_CACHED(BOOL, WCGTopPillRead()); }
static CGFloat WCGTopPillPosRead(void) { id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyTopPillPos]; CGFloat p = v ? [v floatValue] : 0.5; return MIN(MAX(p, 0), 1); }
CGFloat WCGTopPillPos(void) { WCG_PREF_CACHED(CGFloat, WCGTopPillPosRead()); }
static CGFloat WCGTopPillRightRead(void) { id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyTopPillRight]; return v ? MIN(MAX([v floatValue], 0), 40) : -1; }
static CGFloat WCGTopPillRightPref(void) { WCG_PREF_CACHED(CGFloat, WCGTopPillRightRead()); }
static CGFloat gWCGTopAutoR = 12;   // @我胶囊右边距（屏宽 − 加号右边），每次放的时候更新
CGFloat WCGTopPillRight(void) { CGFloat r = WCGTopPillRightPref(); return r >= 0 ? r : MIN(MAX(gWCGTopAutoR, 0), 40); }

static void *gWCGTopRaw = NULL;                // 只做指针比较
static __weak UIView *gWCGTopPill = nil, *gWCGTopRoot = nil;
static CGRect gWCGTopTarget;                   // vc.view 坐标
static CGPoint gWCGTopOrigC; static CGRect gWCGTopOrigB; static __weak UIView *gWCGTopOrigSup = nil;
static NSString *gWCGTopText = nil;
static CFTimeInterval gWCGTopScanAt = 0;
static __weak UIView *gWCGTopPlus = nil;
static IMP gWCGTopBC, gWCGTopBB, gWCGTopBF, gWCGTopVC, gWCGTopVB, gWCGTopVF;   // B = UIButton 上，V = UIView 上
// 0.1-3d：按钮的容器 MMEdgeTipsView（点按手势 target 是它）。只挪按钮 → 按钮出了容器的边界，hitTest 到不了 → 点了没反应。
//   改成挪容器：容器平移（小的话再撑大到装得下按钮），按钮留在容器里原来的偏移（off）；钩子只认这一个容器指针。
//   兜底：MMEdgeTipsView -pointInside: / -hitTest: 在我们抓着它时，点在按钮框里 = 算进去 / 交给按钮。
static void *gWCGTopCRaw = NULL;               // 抓着的容器（只做指针比较）
static __weak UIView *gWCGTopCont = nil;
static BOOL gWCGTopCMove = NO;                 // 容器小（高 ≤ 120）才挪它；大的只靠 pointInside / hitTest 兜底
static CGPoint gWCGTopCOrigC; static CGRect gWCGTopCOrigB;
static CGPoint gWCGTopOff; static CGSize gWCGTopCSize;
static void *gWCGTopOffFor = NULL; static CGPoint gWCGTopOffSaved;   // 同一个按钮再抓时用第一次量的偏移（那时它还在原位）
static void WCGTopRelease(NSString *why, BOOL restore) {
    if (!gWCGTopRaw) return;
    UIView *p = gWCGTopPill, *os = gWCGTopOrigSup, *ct = gWCGTopCont;
    BOOL moved = gWCGTopCRaw && gWCGTopCMove;
    gWCGTopRaw = NULL; gWCGTopPill = nil; gWCGTopRoot = nil; gWCGTopText = nil;
    gWCGTopCRaw = NULL; gWCGTopCont = nil; gWCGTopCMove = NO;
    WCGEdgeReset(0);
    if (restore && moved && ct) { @try { CGRect b = ct.bounds; b.size = gWCGTopCOrigB.size; ct.bounds = b; ct.center = gWCGTopCOrigC; } @catch (__unused NSException *e) {} }
    if (restore && p && os && p.superview == os) { @try { CGRect b = p.bounds; b.size = gWCGTopOrigB.size; p.bounds = b; p.center = gWCGTopOrigC; } @catch (__unused NSException *e) {} }
    WCGDiagOnChange([NSString stringWithFormat:@"top pill release why=%@", why], [NSString stringWithFormat:@"top pill release why=%@", why]);
}
static BOOL WCGTopWant(UIView *v, CGPoint *c, CGSize *z) {
    if ((__bridge void *)v != gWCGTopRaw) return NO;
    UIView *p = gWCGTopPill, *root = gWCGTopRoot, *sup = v.superview;
    if (p != v || !root || !sup || !root.window || v.window != root.window) return NO;
    CGRect t = gWCGTopTarget;
    if (c) {
        if (gWCGTopCRaw && gWCGTopCMove && sup == gWCGTopCont) *c = CGPointMake(sup.bounds.origin.x + gWCGTopOff.x + t.size.width / 2.0, sup.bounds.origin.y + gWCGTopOff.y + t.size.height / 2.0);   // 0.1-3d：容器里的原偏移
        else *c = [root convertPoint:CGPointMake(CGRectGetMidX(t), CGRectGetMidY(t)) toView:sup];
    }
    if (z) *z = t.size;
    return YES;
}
// 0.1-3d：容器要放的中心 / 大小（按钮落在目标上：容器左上 = 目标左上 − off）
static BOOL WCGTopCWant(UIView *v, CGPoint *c, CGSize *z) {
    if ((__bridge void *)v != gWCGTopCRaw || !gWCGTopCMove) return NO;
    UIView *ct = gWCGTopCont, *root = gWCGTopRoot, *sup = v.superview;
    if (ct != v || !root || !sup || !root.window || v.window != root.window) return NO;
    CGRect t = gWCGTopTarget;
    CGSize cz = gWCGTopCSize;
    if (c) *c = [root convertPoint:CGPointMake(t.origin.x - gWCGTopOff.x + cz.width / 2.0, t.origin.y - gWCGTopOff.y + cz.height / 2.0) toView:sup];
    if (z) *z = cz;
    return YES;
}
static BOOL WCGTopOffscreen(UIView *v, CGPoint c, CGSize z) {
    CGRect r = [v.superview convertRect:CGRectMake(c.x - z.width / 2.0, c.y - z.height / 2.0, z.width, z.height) toView:nil];
    CGRect sb = v.window ? v.window.bounds : [UIScreen mainScreen].bounds;
    return CGRectGetMinX(r) >= CGRectGetMaxX(sb) - 1 || CGRectGetMaxX(r) <= CGRectGetMinX(sb) + 1 || CGRectGetMinY(r) >= CGRectGetMaxY(sb) - 1 || CGRectGetMaxY(r) <= CGRectGetMinY(sb) + 1;
}
#define WCG_TOP_HOOKS(S, OC, OB, OF) \
static void WCGTopSetCenter##S(UIView *self, SEL _cmd, CGPoint c) { \
    if (gWCGTopRaw == (__bridge void *)self) { @try { CGPoint wc; \
        if (WCGTopWant(self, &wc, NULL) && !WCGTopOffscreen(self, c, self.bounds.size) && (fabs(wc.x - c.x) > 0.5 || fabs(wc.y - c.y) > 0.5)) { WCGDiagOnChange(@"top pill fix via=center", @"top pill fix via=center"); c = wc; } \
    } @catch (__unused NSException *e) {} } \
    ((void (*)(id, SEL, CGPoint))OC)(self, _cmd, c); } \
static void WCGTopSetBounds##S(UIView *self, SEL _cmd, CGRect b) { \
    if (gWCGTopRaw == (__bridge void *)self) { @try { CGSize wz; \
        if (WCGTopWant(self, NULL, &wz) && (fabs(wz.width - b.size.width) > 0.5 || fabs(wz.height - b.size.height) > 0.5)) { WCGDiagOnChange(@"top pill fix via=bounds", @"top pill fix via=bounds"); b.size = wz; } \
    } @catch (__unused NSException *e) {} } \
    ((void (*)(id, SEL, CGRect))OB)(self, _cmd, b); } \
static void WCGTopSetFrame##S(UIView *self, SEL _cmd, CGRect f) { \
    if (gWCGTopRaw == (__bridge void *)self) { @try { CGPoint wc; CGSize wz; /* 0.1-4g：先换再设 */ \
        if (WCGTopWant(self, &wc, &wz) && !WCGTopOffscreen(self, CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f)), f.size)) { \
            CGRect nf = CGRectMake(wc.x - wz.width / 2.0, wc.y - wz.height / 2.0, wz.width, wz.height); \
            if (!CGRectEqualToRect(CGRectIntegral(nf), CGRectIntegral(f))) { WCGDiagOnChange(@"top pill fix via=frame", @"top pill fix via=frame"); f = nf; } } \
    } @catch (__unused NSException *e) {} } \
    ((void (*)(id, SEL, CGRect))OF)(self, _cmd, f); }
WCG_TOP_HOOKS(B, gWCGTopBC, gWCGTopBB, gWCGTopBF)
WCG_TOP_HOOKS(V, gWCGTopVC, gWCGTopVB, gWCGTopVF)
#undef WCG_TOP_HOOKS
static BOOL WCGTopHooksInstall(BOOL button) {
    static int sb = 0, sv = 0;
    int *st = button ? &sb : &sv;
    if (*st) return *st > 0;
    if (button && !WCGStackHooksInstall()) { *st = -1; return NO; }   // 底部胶囊的 UIButton 钩子先装，我们套在它外面
    Class c = button ? [UIButton class] : [UIView class];
    NSString *h1 = nil, *h2 = nil, *h3 = nil;
    IMP *oc = button ? &gWCGTopBC : &gWCGTopVC, *ob = button ? &gWCGTopBB : &gWCGTopVB, *of = button ? &gWCGTopBF : &gWCGTopVF;
    *oc = WCGHookOwnOrAdd(c, @selector(setCenter:), button ? (IMP)WCGTopSetCenterB : (IMP)WCGTopSetCenterV, &h1);
    *ob = *oc ? WCGHookOwnOrAdd(c, @selector(setBounds:), button ? (IMP)WCGTopSetBoundsB : (IMP)WCGTopSetBoundsV, &h2) : NULL;
    *of = *ob ? WCGHookOwnOrAdd(c, @selector(setFrame:), button ? (IMP)WCGTopSetFrameB : (IMP)WCGTopSetFrameV, &h3) : NULL;
    *st = (*oc && *ob && *of) ? 1 : -1;
    if (*st < 0) WCGDiagLog([NSString stringWithFormat:@"top pill hook fail btn=%d center=%@ bounds=%@ frame=%@", button, h1 ?: @"-", h2 ?: @"-", h3 ?: @"-"]);
    return *st > 0;
}
// 0.1-3d：MMEdgeTipsView 上的钩子（只认 gWCGTopCRaw 这一个实例）。类自己没有的方法是加上去的 → 每次现查父类实现（不固定住，免得跳过后装的 UIView 钩子）
// 0.1-4 第 5 项：改成通用的「抓着的容器」钩子：顶部（slot 0，gWCGTopCRaw）和底部「N条新消息」（slot 1，gWCGStackCRaw）共用。
//   类表最多 3 个类（底部容器不是 MMEdgeTipsView 时再装它的类）；和已装的类有父子关系的不装（免得调原实现时绕回自己）；只装微信自己的类（类名不以 UI 开头）。
//   调原实现：从 self 的真实类往上找第一个装过的类，加上去的方法 = 现查那个类父类的实现，钩上去的 = 记下的原实现。
typedef struct { Class cls; IMP imp[6]; BOOL add[6]; } WCGContHookCls;   // 0 center 1 bounds 2 frame 3 pointInside 4 hitTest 5 setTransform（0.1-4m-b）
static WCGContHookCls gWCGContCls[3];
static int gWCGContClsN = 0;
static IMP WCGContOrig(id self, int i, SEL s) {
    for (Class c = object_getClass(self); c; c = class_getSuperclass(c))
        for (int k = 0; k < gWCGContClsN; k++)
            if (gWCGContCls[k].cls == c) return gWCGContCls[k].add[i] ? class_getMethodImplementation(class_getSuperclass(c), s) : gWCGContCls[k].imp[i];
    return class_getMethodImplementation(class_getSuperclass(object_getClass(self)), s);   // 不会走到
}
static int WCGContSlot(UIView *self) {
    void *p = (__bridge void *)self;
    if (p && p == gWCGTopCRaw) return 0;
    if (p && p == gWCGStackCRaw) return 1;
    return -1;
}
static BOOL WCGContWant(int slot, UIView *v, CGPoint *c, CGSize *z) { return slot == 0 ? WCGTopCWant(v, c, z) : slot == 1 ? WCGStackCWant(v, c, z) : NO; }
static NSString *WCGContWho(int slot) { return slot == 0 ? @"top" : @"bottom"; }
static void WCGEdgeHideSeqLog(UIView *ct, int slot, CGPoint req) {
    static BOOL done = NO;
    if (done || !ct) return;
    done = YES;
    __weak UIView *wc = ct;
    UIView *pill = slot == 0 ? gWCGTopPill : gWCGStackPill;
    __weak UIView *wp = pill;
    NSMutableString *m = [NSMutableString stringWithFormat:@"edge tip hide seq who=%@ req=%@ anim=%.2f", slot == 0 ? @"top" : @"bottom", NSStringFromCGPoint(req), [UIView inheritedAnimationDuration]];
    NSArray *ts = @[@0, @0.1, @0.2, @0.35, @0.5];
    __block NSUInteger left = ts.count;
    for (NSNumber *t in ts) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *c = wc, *p = wp;
            CALayer *pl = c.layer.presentationLayer ?: c.layer;
            [m appendFormat:@" | t=%.2f c=%@ pres=%@ tf=%@ a=%.2f pa=%.2f p=%@ ptf=%@", t.doubleValue, c ? NSStringFromCGRect([c.superview convertRect:c.frame toView:nil]) : @"-", NSStringFromCGRect(pl.frame),
                c ? NSStringFromCGAffineTransform(c.transform) : @"-", c.alpha, pl.opacity, p ? NSStringFromCGRect([p convertRect:p.bounds toView:nil]) : @"-", p ? NSStringFromCGAffineTransform(p.transform) : @"-"];
            if (--left == 0) WCGDiagLog(m);
        });
    }
}
// 0.1-4m-b 第 4 项：底部收起不再送到右边外面（录屏：往左 / 往中间滑再消失）：位置钉住，等微信自己的 alpha 淡出；
//   0.7 s 后容器 / 胶囊还看得见（微信只靠挪走来藏）→ 按它最后要的中心直接放（不带动画，走原实现）。`bottom pill hide nofade`（≤3）
static CGPoint gEdgeLastReq1;
static NSUInteger gEdgeNoFadeGen = 0;
static void WCGEdgeHideNoFadeCheck(UIView *ct) {
    static CFTimeInterval lastAt = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - lastAt < 0.2) return;   // 一段收起只排一次
    lastAt = now;
    NSUInteger g = ++gEdgeNoFadeGen;
    __weak UIView *wc = ct;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *c = wc;
        if (g != gEdgeNoFadeGen || !c || !c.window || !gEdgeHiding[1] || (__bridge void *)c != gWCGStackCRaw) return;
        UIView *p = gWCGStackPill;
        BOOL vis = !c.hidden && c.alpha >= 0.01 && (!p || (p.superview == c && !p.hidden && p.alpha >= 0.01));
        if (!vis) return;
        static int n = 0;
        if (n++ < 3) WCGDiagLog([NSString stringWithFormat:@"bottom pill hide nofade req=%@", NSStringFromCGPoint(gEdgeLastReq1)]);
        @try { ((void (*)(id, SEL, CGPoint))WCGContOrig(c, 0, @selector(setCenter:)))(c, @selector(setCenter:), gEdgeLastReq1); } @catch (__unused NSException *e) {}
    });
}
// 0.1-4g 第 8 项：微信要把容器挪到 req（容器父视图坐标）：返回实际给的中心
static CGPoint WCGEdgeFilter(int slot, UIView *self, CGPoint req, CGPoint want, CGSize z) {
    if (slot < 0 || slot > 1) return want;
    if (gEdgeReqFor[slot] != (__bridge void *)self) { gEdgeReqFor[slot] = (__bridge void *)self; gEdgeReqValid[slot] = NO; gEdgeHiding[slot] = NO; }
    if (gEdgeOwnSet) return (gEdgeHiding[slot] && slot == 0) ? self.center : want;   // 0.1-4m-b：底部收起时也照钉
    BOOL anim = [UIView inheritedAnimationDuration] > 0.01;
    BOOL off = WCGTopOffscreen(self, req, z);
    CGFloat prev = gEdgeReqX[slot];
    BOOL hadPrev = gEdgeReqValid[slot];
    gEdgeReqX[slot] = req.x; gEdgeReqValid[slot] = YES;
    if (gEdgeHiding[slot] && hadPrev && req.x < prev - 2 && !off) {   // 往左回来 = 又出来了
        gEdgeHiding[slot] = NO;
        WCGDiagOnChange([NSString stringWithFormat:@"edge tip show again who=%d", slot], nil);
        return want;
    }
    if (!gEdgeHiding[slot] && (off || (anim && hadPrev && req.x > prev + 2))) {
        gEdgeHiding[slot] = YES;
        WCGEdgeHideSeqLog(self, slot, req);
        WCGDiagOnChange([NSString stringWithFormat:@"edge tip hide start who=%d", slot], [NSString stringWithFormat:@"edge tip hide start who=%@ off=%d anim=%d dx=%.0f", slot == 0 ? @"top" : @"bottom", off, anim, hadPrev ? req.x - prev : 0]);
    }
    if (!gEdgeHiding[slot]) return want;
    if (slot == 1) { gEdgeLastReq1 = req; WCGEdgeHideNoFadeCheck(self); return want; }   // 0.1-4m-b 第 4 项：底部收起时位置不动，只让微信的淡出走（没淡出 = 0.7 s 后按它要的挪走）
    UIWindow *w = self.window;
    CGFloat W = w ? w.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
    UIView *sup = self.superview;
    CGPoint wantWin = [sup convertPoint:want toView:nil];
    CGPoint outWin = CGPointMake(W + 6 + z.width / 2.0, wantWin.y);
    return [sup convertPoint:outWin fromView:nil];
}
static void WCGContSetCenter(UIView *self, SEL _cmd, CGPoint c) {
    int sl = WCGContSlot(self);
    if (sl >= 0) { @try { CGPoint wc;
        if (WCGContWant(sl, self, &wc, NULL)) {
            CGPoint nc = WCGEdgeFilter(sl, self, c, wc, self.bounds.size);
            if (fabs(nc.x - c.x) > 0.5 || fabs(nc.y - c.y) > 0.5) { NSString *k = [NSString stringWithFormat:@"%@ pill cfix via=center", WCGContWho(sl)]; WCGDiagOnChange(k, k); c = nc; }
        }
    } @catch (__unused NSException *e) {} }
    ((void (*)(id, SEL, CGPoint))WCGContOrig(self, 0, _cmd))(self, _cmd, c); }
static void WCGContSetBounds(UIView *self, SEL _cmd, CGRect b) {
    int sl = WCGContSlot(self);
    if (sl >= 0) { @try { CGSize wz;
        if (WCGContWant(sl, self, NULL, &wz) && (fabs(wz.width - b.size.width) > 0.5 || fabs(wz.height - b.size.height) > 0.5)) { NSString *k = [NSString stringWithFormat:@"%@ pill cfix via=bounds", WCGContWho(sl)]; WCGDiagOnChange(k, k); b.size = wz; }
    } @catch (__unused NSException *e) {} }
    ((void (*)(id, SEL, CGRect))WCGContOrig(self, 1, _cmd))(self, _cmd, b); }
static void WCGContSetFrame(UIView *self, SEL _cmd, CGRect f) {
    int sl = WCGContSlot(self);
    if (sl >= 0) { @try { CGPoint wc; CGSize wz;   // 0.1-4g：先换成要的位置 / 尺寸再交给原实现（不再先设微信的、再拉回 = 动画里往左漂）
        if (WCGContWant(sl, self, &wc, &wz)) {
            CGPoint nc = WCGEdgeFilter(sl, self, CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f)), wc, wz);
            CGRect nf = CGRectMake(nc.x - wz.width / 2.0, nc.y - wz.height / 2.0, wz.width, wz.height);
            if (!CGRectEqualToRect(CGRectIntegral(nf), CGRectIntegral(f))) { NSString *k = [NSString stringWithFormat:@"%@ pill cfix via=frame", WCGContWho(sl)]; WCGDiagOnChange(k, k); f = nf; }
        }
    } @catch (__unused NSException *e) {} }
    ((void (*)(id, SEL, CGRect))WCGContOrig(self, 2, _cmd))(self, _cmd, f); }
// 0.1-4m-b 第 3 / 4 项：抓着的容器不让微信用 transform 平移（缩放 / 旋转部分照旧给它，我们只去掉 tx / ty）
static void WCGEdgeDriftLog(int slot, NSString *via, CGFloat x, CGFloat want);
static void WCGContSetTransform(UIView *self, SEL _cmd, CGAffineTransform t) {
    int sl = WCGContSlot(self);
    if (sl >= 0 && !gEdgeOwnSet && (fabs(t.tx) > 0.5 || fabs(t.ty) > 0.5)) { @try {
        if (WCGContWant(sl, self, NULL, NULL)) { CGRect r = [self convertRect:self.bounds toView:nil]; WCGEdgeDriftLog(sl, @"transform", CGRectGetMinX(r) + t.tx, CGRectGetMinX(r)); t.tx = 0; t.ty = 0; }
    } @catch (__unused NSException *e) {} }
    ((void (*)(id, SEL, CGAffineTransform))WCGContOrig(self, 5, _cmd))(self, _cmd, t); }
static UIView *WCGContHeldBtn(UIView *self, CGPoint pt) {   // 抓着的按钮，点在它框里（容器坐标）
    int sl = WCGContSlot(self);
    UIView *b = sl == 0 ? gWCGTopPill : sl == 1 ? gWCGStackPill : nil;
    if (!b || b.superview != self || b.hidden || b.alpha < 0.01 || !b.userInteractionEnabled) return nil;
    return CGRectContainsPoint(b.frame, pt) ? b : nil;
}
static BOOL WCGContPointInside(UIView *self, SEL _cmd, CGPoint pt, UIEvent *e) {
    BOOL r = ((BOOL (*)(id, SEL, CGPoint, UIEvent *))WCGContOrig(self, 3, _cmd))(self, _cmd, pt, e);
    int sl = r ? -1 : WCGContSlot(self);
    if (sl >= 0) { @try { if (WCGContHeldBtn(self, pt)) { NSString *k = [NSString stringWithFormat:@"%@ pill touch via=pointInside", WCGContWho(sl)]; WCGDiagOnChange(k, k); r = YES; } } @catch (__unused NSException *x) {} }
    return r; }
static UIView *WCGContHitTest(UIView *self, SEL _cmd, CGPoint pt, UIEvent *e) {
    UIView *r = ((UIView *(*)(id, SEL, CGPoint, UIEvent *))WCGContOrig(self, 4, _cmd))(self, _cmd, pt, e);
    int sl = r ? -1 : WCGContSlot(self);
    if (sl >= 0) { @try { UIView *b = WCGContHeldBtn(self, pt);
        if (b) { NSString *k = [NSString stringWithFormat:@"%@ pill touch via=hitTest", WCGContWho(sl)]; WCGDiagOnChange(k, k); r = [b hitTest:[self convertPoint:pt toView:b] withEvent:e] ?: b; } } @catch (__unused NSException *x) {} }
    return r; }
static BOOL WCGContHooksInstall(Class cls, NSString *who) {
    if (!cls) return NO;
    for (int k = 0; k < gWCGContClsN; k++) if (gWCGContCls[k].cls == cls) return gWCGContCls[k].imp[0] != NULL;
    static NSMutableSet *refused = nil;
    NSString *cn = NSStringFromClass(cls);
    if ([refused containsObject:cn]) return NO;
    NSString *why = nil;
    if ([cn hasPrefix:@"UI"] || [cn hasPrefix:@"_"]) why = @"system";
    else if (gWCGContClsN >= 3) why = @"full";
    else for (int k = 0; k < gWCGContClsN; k++) if ([cls isSubclassOfClass:gWCGContCls[k].cls] || [gWCGContCls[k].cls isSubclassOfClass:cls]) { why = [@"related:" stringByAppendingString:NSStringFromClass(gWCGContCls[k].cls)]; break; }
    if (why) {
        if (!refused) refused = [NSMutableSet set];
        [refused addObject:cn];
        WCGDiagLog([NSString stringWithFormat:@"%@ pill chooks fail cls=%@ why=%@", who, cn, why]);
        return NO;
    }
    WCGContHookCls *e = &gWCGContCls[gWCGContClsN];
    e->cls = cls;
    SEL ss[6] = { @selector(setCenter:), @selector(setBounds:), @selector(setFrame:), @selector(pointInside:withEvent:), @selector(hitTest:withEvent:), @selector(setTransform:) };
    IMP rr[6] = { (IMP)WCGContSetCenter, (IMP)WCGContSetBounds, (IMP)WCGContSetFrame, (IMP)WCGContPointInside, (IMP)WCGContHitTest, (IMP)WCGContSetTransform };
    NSMutableString *how = [NSMutableString string];
    BOOL ok = YES;
    gWCGContClsN++;   // 先占位：装的过程中这些方法就可能被调到
    for (int i = 0; i < 6; i++) {
        NSString *h = nil;
        e->imp[i] = WCGHookOwnOrAdd(cls, ss[i], rr[i], &h);
        e->add[i] = [h isEqualToString:@"add"];
        [how appendFormat:@"%@%@", i ? @"," : @"", h ?: @"-"];
        if (!e->imp[i]) ok = NO;
    }
    WCGDiagLog([NSString stringWithFormat:@"%@ pill chooks %@ cls=%@ how=%@", who, ok ? @"ok" : @"fail", cn, how]);
    return ok;
}
static NSString *WCGTopTextOf(UIView *x) {
    if ([x isKindOfClass:[UILabel class]]) return ((UILabel *)x).text;
    if ([x isKindOfClass:[UIButton class]]) return [(UIButton *)x titleForState:UIControlStateNormal] ?: ((UIButton *)x).titleLabel.text;
    return nil;
}
static NSString *WCGTopPillTextIn(UIView *p) {
    NSString *t = WCGTopTextOf(p);
    if (t.length) return t;
    UILabel *l = WCGStackTextLabel(p);
    return l.text;
}
static void WCGTopDump(UIView *p, UIView *iv) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSMutableString *m = [NSMutableString stringWithFormat:@"top pill dump cls=%@ sup=%@ frame=%@ text=%@", NSStringFromClass(object_getClass(p)), NSStringFromClass(object_getClass(p.superview)),
        NSStringFromCGRect([p convertRect:p.bounds toView:iv]), WCGTopPillTextIn(p) ?: @"-"];
    if ([p isKindOfClass:[UIControl class]]) {
        UIControl *c = (UIControl *)p;
        for (id t in c.allTargets) [m appendFormat:@" target=%@ actions=%@", NSStringFromClass(object_getClass(t)), [[c actionsForTarget:t forControlEvent:c.allControlEvents] componentsJoinedByString:@","] ?: @"-"];
    }
    for (UIGestureRecognizer *g in p.gestureRecognizers) [m appendFormat:@" gr=%@", NSStringFromClass(object_getClass(g))];
    for (UIView *x in p.subviews) [m appendFormat:@" | %@%@", NSStringFromClass(object_getClass(x)), NSStringFromCGRect(x.frame)];
    WCGDiagLog(m);
}
static UIView *WCGTopFind(UIView *iv) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[iv, @0]];
    NSUInteger i = 0;
    CGFloat H = iv.bounds.size.height;
    while (i < q.count && i < 600) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.hidden || x.alpha < 0.01) continue;
        NSString *t = WCGTopTextOf(x);
        if (t.length && t.length <= 24 && [t containsString:@"条新消息"]) {
            CGRect fr = [x convertRect:x.bounds toView:iv];
            if (CGRectGetMidY(fr) < H * 0.5) {
                if ([x isKindOfClass:[UIButton class]]) return x;
                UIView *y = x.superview;
                for (int k = 0; y && y != iv && k < 3; k++, y = y.superview) {
                    CGSize z = y.bounds.size;
                    if (z.height >= 22 && z.height <= 56 && z.width >= 40) return y;
                }
                return nil;
            }
        }
        if (d >= 9 || [x isKindOfClass:[UIScrollView class]]) continue;
        for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    return nil;
}
static CGFloat WCGTopNavBottom(UIViewController *vc) {
    UIView *iv = vc.view;
    UINavigationBar *nb = vc.navigationController.navigationBar;
    CGFloat y = iv.safeAreaInsets.top;
    if (nb && nb.window == iv.window && !nb.hidden && nb.alpha > 0.01) y = MAX(y, CGRectGetMaxY([nb convertRect:nb.bounds toView:iv]));
    return y;
}
static void WCGTopPillUpdate(UIViewController *vc, BOOL force) {
    if (!vc.isViewLoaded) return;
    UIView *iv = vc.view;
    if (!WCGTopPillEnabled()) { WCGTopRelease(@"off", YES); return; }
    if (!iv.window) return;   // 不在屏幕上（设置页盖着等）：钩子本来就不换，回来再放
    if (WCGSearchEmbedChatHostFor(iv) || [vc.parentViewController isKindOfClass:[WCGSearchCardHost class]]) return;   // 搜索卡片里嵌的聊天页不管
    UIView *p = gWCGTopPill;
    if (gWCGTopRoot != iv) p = nil;
    CFTimeInterval now = CACurrentMediaTime();
    if (force || !p || !p.window || ![p isDescendantOfView:iv] || now - gWCGTopScanAt >= 0.5) {
        if (force || now - gWCGTopScanAt >= 0.5 || !p) {
            gWCGTopScanAt = now;
            UIView *f = WCGTopFind(iv);
            if (!f && p && (!p.window || ![p isDescendantOfView:iv] || !WCGJumpVisibleIn(p, iv))) { WCGTopRelease(p.window ? @"hidden" : @"gone", NO); return; }
            if (f && f != p) { if (gWCGTopRaw) WCGTopRelease(@"replaced", NO); p = f; }
        }
    }
    if (!p) return;
    if (!WCGJumpVisibleIn(p, iv)) { WCGTopRelease(@"hidden", NO); return; }
    UIView *sup = p.superview;
    if (!sup) return;
    CGRect cur = [p convertRect:p.bounds toView:iv];
    if (CGRectGetMinX(cur) >= iv.bounds.size.width - 1 || CGRectGetMaxY(cur) <= 1) return;   // 微信正把它藏在屏幕外：这次不放
    WCGTopDump(p, iv);
    // 区域：导航栏下边 → 输入栏上边
    UIView *tool = WCGChatToolOf(vc), *plus = gWCGTopPlus;
    if (tool && (!plus || ![plus isDescendantOfView:tool])) { @try { plus = WCGPlusFind(tool, NULL); gWCGTopPlus = plus; } @catch (__unused NSException *e) {} }
    CGFloat W = iv.bounds.size.width;
    if (plus && plus.window && !plus.hidden && [plus isDescendantOfView:iv]) gWCGTopAutoR = round(W - CGRectGetMaxX([plus convertRect:plus.bounds toView:iv]));
    CGFloat nav = WCGTopNavBottom(vc), bar = WCGJumpBarTop(vc, tool, plus, NULL);
    // 宽：字变了 / 第一次 / 强制才重量
    NSString *txt = WCGTopPillTextIn(p);
    CGSize z = p.bounds.size;
    CGFloat tw = 0, fpt = 0;
    BOOL same = gWCGTopRaw == (__bridge void *)p && (txt == gWCGTopText || [txt isEqualToString:gWCGTopText]);
    if (!same || force) z.width = WCGStackFitWidthEx(p, &tw, &fpt, NO);
    else z = gWCGTopTarget.size;
    CGFloat pct = WCGTopPillPos(), r = WCGTopPillRight();
    CGFloat lo = nav + z.height / 2.0, hi = bar - z.height / 2.0;
    CGFloat cy = nav + pct * (bar - nav);
    if (hi >= lo) cy = MIN(MAX(cy, lo), hi);
    CGRect ti = CGRectMake(round(W - r - z.width), round(cy - z.height / 2.0), z.width, z.height);
    BOOL hooked = WCGTopHooksInstall([p isKindOfClass:[UIButton class]]);
    // 0.1-3d：容器 MMEdgeTipsView（不是聊天页本身）→ 挪容器，按钮留在它里面
    Class cc = NSClassFromString(@"MMEdgeTipsView");
    BOOL useC = hooked && cc && sup != iv && [sup isKindOfClass:cc] && sup.superview && WCGContHooksInstall(cc, @"top");
    if (gWCGTopRaw != (__bridge void *)p) {
        gWCGTopOrigC = p.center; gWCGTopOrigB = p.bounds; gWCGTopOrigSup = sup;
        gWCGTopCRaw = NULL; gWCGTopCont = nil; gWCGTopCMove = NO;
        if (useC) {
            gWCGTopCOrigC = sup.center; gWCGTopCOrigB = sup.bounds;
            CGPoint off = CGPointMake(gWCGTopOrigC.x - gWCGTopOrigB.size.width / 2.0 - sup.bounds.origin.x, gWCGTopOrigC.y - gWCGTopOrigB.size.height / 2.0 - sup.bounds.origin.y);
            if (gWCGTopOffFor == (__bridge void *)p) off = gWCGTopOffSaved;
            off.x = MAX(off.x, 0); off.y = MAX(off.y, 0);
            gWCGTopOffFor = (__bridge void *)p; gWCGTopOffSaved = off; gWCGTopOff = off;
            gWCGTopCMove = gWCGTopCOrigB.size.height <= 120;
            NSString *cl = [NSString stringWithFormat:@"top pill container cls=%@ frame=%@ sup=%@ clips=%d off=%@ move=%d", NSStringFromClass(object_getClass(sup)), NSStringFromCGRect([sup convertRect:sup.bounds toView:iv]),
                NSStringFromClass(object_getClass(sup.superview)), sup.clipsToBounds, NSStringFromCGPoint(off), gWCGTopCMove];
            WCGDiagOnChange(cl, cl);
        }
    }
    gWCGTopText = txt;
    if (hooked) {
        gWCGTopTarget = ti; gWCGTopRoot = iv; gWCGTopPill = p; gWCGTopRaw = (__bridge void *)p;
        if (useC) {
            gWCGTopCont = sup; gWCGTopCRaw = (__bridge void *)sup;
            gWCGTopCSize = CGSizeMake(MAX(gWCGTopCOrigB.size.width, gWCGTopOff.x + z.width), MAX(gWCGTopCOrigB.size.height, gWCGTopOff.y + z.height));
        }
    }
    if (useC && WCGEdgeHiding(0)) return;   // 0.1-4g：微信正在收它：不摆
    if (useC && gWCGTopCMove && gWCGTopCRaw == (__bridge void *)sup) {
        CGPoint cwc; CGSize cwz;
        if (WCGTopCWant(sup, &cwc, &cwz)) {
            gEdgeOwnSet = YES;
            CGRect cb = sup.bounds;
            if (fabs(cb.size.width - cwz.width) > 0.5 || fabs(cb.size.height - cwz.height) > 0.5) { cb.size = cwz; sup.bounds = cb; }
            CGPoint cc0 = sup.center;
            if (fabs(cc0.x - cwc.x) > 0.5 || fabs(cc0.y - cwc.y) > 0.5) sup.center = cwc;
            gEdgeOwnSet = NO;
        }
    }
    CGPoint wc;
    if (!WCGTopWant(p, &wc, NULL)) wc = [iv convertPoint:CGPointMake(CGRectGetMidX(ti), CGRectGetMidY(ti)) toView:sup];
    CGRect b = p.bounds;
    if (fabs(b.size.width - z.width) > 0.5 || fabs(b.size.height - z.height) > 0.5) { b.size = z; p.bounds = b; }
    CGPoint c = p.center;
    if (fabs(c.x - wc.x) > 0.5 || fabs(c.y - wc.y) > 0.5) p.center = wc;
    if (hooked) { @try { WCGEdgeGuardStart(); } @catch (__unused NSException *e) {} }   // 0.1-4m-b 第 3 项
    // 0.1-3d：位置日志限流（变了才记；最多 1 行/秒，拖滑杆时停 0.5 秒再补最后一行）
    static NSString *last = nil, *pend = nil;
    static CFTimeInterval lastAt = 0;
    static NSUInteger gen = 0;
    NSString *ln = [NSString stringWithFormat:@"top pill pos frame=%@ pct=%.0f r=%.0f nav=%.0f bar=%.0f hook=%d cont=%d", NSStringFromCGRect(ti), pct * 100, r, nav, bar, hooked, gWCGTopCRaw ? (gWCGTopCMove ? 2 : 1) : 0];
    if (tw > 0) ln = [ln stringByAppendingFormat:@" textW=%.0f font=%.1f", tw, fpt];
    if (![ln isEqualToString:last] && ![ln isEqualToString:pend]) {
        if (now - lastAt >= 1.0) { last = ln; pend = nil; lastAt = now; gen++; WCGDiagLog(ln); }
        else {
            pend = ln; NSUInteger g = ++gen;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (g != gen || !pend) return;
                last = pend; pend = nil; lastAt = CACurrentMediaTime(); WCGDiagLog(last);
            });
        }
    }
}
// 字 / 字体变了（Pill.xm 胶囊样式之后调）
void WCGTopPillContentChanged(UIView *v) {
    if (!v || gWCGTopRaw != (__bridge void *)v) return;
    UIView *root = gWCGTopRoot;
    UIResponder *rr = root.nextResponder;
    if ([rr isKindOfClass:[UIViewController class]]) { @try { gWCGTopText = nil; WCGTopPillUpdate((UIViewController *)rr, NO); } @catch (__unused NSException *e) {} }
}
// 聊天页 viewDidAppear：记表格 / 输入栏（滚动、输入栏布局时跟着放），放一次 + 0.4 秒后再一次
static void WCGTopPillAppear(UIViewController *vc) {
    if (!WCGTopPillEnabled()) { WCGTopRelease(@"off", YES); return; }
    if (!vc.isViewLoaded) return;
    WCGJumpMark(WCGJumpTableOf(vc), vc);
    WCGJumpMark(WCGChatToolOf(vc), vc);
    WCGTopPillUpdate(vc, YES);
    __weak UIViewController *wv = vc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *v = wv;
        if (v && v.view.window) { @try { WCGTopPillUpdate(v, YES); } @catch (__unused NSException *e) {} }
    });
}
// 设置页拨开关（tag 80）/ 拖滑杆：马上放 / 放回
void WCGTopPillRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            if (!WCGTopPillEnabled()) { WCGTopRelease(@"off", YES); return; }
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                UIViewController *vc = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (vc.isViewLoaded) WCGTopPillAppear(vc);
            }
        } @catch (__unused NSException *e) {}
    });
}

// ================= 0.1-4m-b 第 3 / 4 项：右边两颗「N条新消息」胶囊每帧核对屏幕上的真实位置 =================
// 设备诊断：顶部胶囊滚动时左 / 中间跳几帧再回右边，环里没有一条 `top pill fix via=`（不是走钩着的 setCenter / setFrame）；
//   底部胶囊拿到了宽（pill stack w=133 textW=79）屏幕上仍是「1条新…」（微信自己的 MMUILabel 还是 65 宽）、点了 / 收起时往左滑到中间再消失。
// 现在：抓着、看得见（模型 alpha 或呈现层 opacity）时一个 CADisplayLink（common modes，滚动中也跑）每帧：
//   • 胶囊里面：显示字的标签宽 ≥ 字宽、和箭头一起在新宽里居中，铺满的背景子视图跟着宽（WCGEdgeInner；胶囊 layoutSubviews 之后也做一次 = 按住微信的排法）；
//   • 位置：胶囊呈现层（presentationLayer，往上转到窗口）左右中线 vs 目标（聊天页呈现层转过去）差 > 1.5pt →
//     删微信加在抓着的胶囊 / 容器上的 position / bounds 动画（anim）、去掉 transform 平移（transform）、模型中心 / 尺寸不对重钉（center / frame），都不是 = 父视图在动（layer，只记）。
//   • 顶部正在收（送到右边外面）不管；底部收起时照样钉住 x（只让 alpha 淡出）。
//   • 抓着的胶囊 setTransform:（UIButton 上加的钩子，只认这两个指针）去掉平移。
//   日志：每个原因一行 `top|bottom pill drift via=center|frame|transform|anim|layer x= want=`（每颗 ≤10）、`bottom pill fit text= w= lbl=`（每个字一次）。
static char kWCGEdgeTWKey;   // 胶囊上：@[字, 字宽]
static int gEdgeDriftN[2] = {0, 0};
static NSMutableSet *gEdgeDriftSeen = nil;
static void WCGEdgeDriftLog(int slot, NSString *via, CGFloat x, CGFloat want) {
    if (slot < 0 || slot > 1 || gEdgeDriftN[slot] >= 10) return;
    if (!gEdgeDriftSeen) gEdgeDriftSeen = [NSMutableSet set];
    NSString *k = [NSString stringWithFormat:@"%d|%@", slot, via];
    if ([gEdgeDriftSeen containsObject:k]) return;
    [gEdgeDriftSeen addObject:k];
    gEdgeDriftN[slot]++;
    WCGDiagLog([NSString stringWithFormat:@"%@ pill drift via=%@ x=%.0f want=%.0f", slot == 0 ? @"top" : @"bottom", via, x, want]);
}
static CGFloat WCGEdgeTextW(UIView *p, UILabel *l) {
    NSString *t = l.attributedText.length ? l.attributedText.string : l.text;
    if (!t.length || !l.font) return 0;
    NSArray *c = objc_getAssociatedObject(p, &kWCGEdgeTWKey);
    if ([c[0] isEqual:t] && fabs([c[2] doubleValue] - l.font.pointSize) < 0.01) return [c[1] doubleValue];
    CGFloat tw = 0;
    if (l.attributedText.length) {
        NSMutableAttributedString *ma = [l.attributedText mutableCopy];
        [ma addAttribute:NSFontAttributeName value:l.font range:NSMakeRange(0, ma.length)];
        tw = ceil([ma boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, 200) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.width);
    } else tw = ceil([t boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, 200) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName: l.font} context:nil].size.width);
    objc_setAssociatedObject(p, &kWCGEdgeTWKey, @[t, @(tw), @(l.font.pointSize)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return tw;
}
static BOOL gEdgeInnerBusy = NO;
// 胶囊里面按住：返回有没有改
static BOOL WCGEdgeInner(UIView *p, int slot, NSString *why) {
    if (!p || gEdgeInnerBusy) return NO;
    UILabel *l = WCGStackTextLabel(p);
    if (!l || ([p isKindOfClass:[UIButton class]] && l == ((UIButton *)p).titleLabel)) return NO;   // 按钮自己的标题：UIButton 自己排
    CGFloat tw = WCGEdgeTextW(p, l);
    if (tw <= 0) return NO;
    BOOL ch = NO;
    gEdgeInnerBusy = YES;
    @try {
        if (l.numberOfLines != 1) l.numberOfLines = 1;
        if (l.lineBreakMode != NSLineBreakByClipping) l.lineBreakMode = NSLineBreakByClipping;
        if (l.adjustsFontSizeToFitWidth) l.adjustsFontSizeToFitWidth = NO;
        UIView *icon = WCGStackIconView(p, l);
        CGFloat W = p.bounds.size.width, H = p.bounds.size.height;
        CGFloat iw = icon ? icon.bounds.size.width : 0, gap = iw > 0 ? 6 : 0;
        CGFloat x0 = round((W - (tw + iw + gap)) / 2.0);
        CGRect lr = [l.superview convertRect:l.frame toView:p];
        CGRect ir = icon ? [icon.superview convertRect:icon.frame toView:p] : CGRectZero;
        BOOL iconLeft = icon && CGRectGetMidX(ir) < CGRectGetMidX(lr);
        CGFloat lh = lr.size.height > 1 ? lr.size.height : H;
        CGRect wl = CGRectMake(iconLeft ? x0 + iw + gap : x0, round((H - lh) / 2.0), MAX(tw, 1), lh);
        BOOL narrow = lr.size.width < tw - 0.5;
        if (narrow || fabs(lr.origin.x - wl.origin.x) > 0.5 || fabs(lr.size.width - wl.size.width) > 0.5) {
            CGRect nf = [p convertRect:wl toView:l.superview];
            nf.size = wl.size;
            l.frame = nf; ch = YES;
            if (narrow && slot == 1) {
                NSString *k = [NSString stringWithFormat:@"bottom pill fit hold %@", l.text ?: @"-"];
                WCGDiagOnChange(k, [NSString stringWithFormat:@"bottom pill fit text=%@ w=%.0f lbl=%@ was=%@ via=%@", l.text ?: @"-", W, NSStringFromCGRect(wl), NSStringFromCGRect(lr), why]);
            }
        }
        if (icon) {
            CGRect wi = CGRectMake(iconLeft ? x0 : x0 + tw + gap, round((H - ir.size.height) / 2.0), ir.size.width, ir.size.height);
            if (fabs(ir.origin.x - wi.origin.x) > 0.5 || fabs(ir.origin.y - wi.origin.y) > 0.5) { CGRect nf = [p convertRect:wi toView:icon.superview]; nf.size = wi.size; icon.frame = nf; ch = YES; }
        }
        for (UIView *c in p.subviews) {   // 微信铺满的背景（UIVisualEffectView 等，左上 0、满高、比胶囊窄）跟着宽
            if (c == l || c == icon || c.hidden || c.tag == kWCGTagPillGlass) continue;
            CGRect f = c.frame;
            if (fabs(f.origin.x) < 0.5 && fabs(f.origin.y) < 0.5 && fabs(f.size.height - H) < 0.5 && f.size.width < W - 0.5 && f.size.width >= W * 0.6) { f.size.width = W; c.frame = f; ch = YES; }
        }
    } @catch (__unused NSException *e) {}
    gEdgeInnerBusy = NO;
    return ch;
}
static IMP gEdgeBtnLayoutOrig = NULL, gEdgeBtnTfOrig = NULL;
static int WCGEdgePillSlot(UIView *v) {
    void *r = (__bridge void *)v;
    if (r && r == gWCGTopRaw) return 0;
    if (r && r == gWCGStackPillRaw) return 1;
    return -1;
}
static void WCGEdgeBtnLayout(UIView *self, SEL _cmd) {
    ((void (*)(id, SEL))gEdgeBtnLayoutOrig)(self, _cmd);
    int sl = WCGEdgePillSlot(self);
    if (sl >= 0) { @try { WCGEdgeInner(self, sl, @"layout"); } @catch (__unused NSException *e) {} }
}
static void WCGEdgeBtnSetTransform(UIView *self, SEL _cmd, CGAffineTransform t) {
    int sl = WCGEdgePillSlot(self);
    if (sl >= 0 && !gEdgeOwnSet && (fabs(t.tx) > 0.5 || fabs(t.ty) > 0.5)) { @try {
        CGRect r = [self convertRect:self.bounds toView:nil];
        WCGEdgeDriftLog(sl, @"transform", CGRectGetMinX(r) + t.tx, CGRectGetMinX(r));
        t.tx = 0; t.ty = 0;
    } @catch (__unused NSException *e) {} }
    ((void (*)(id, SEL, CGAffineTransform))gEdgeBtnTfOrig)(self, _cmd, t);
}
static void WCGEdgeBtnHooksInstall(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSString *h1 = nil, *h2 = nil;
    gEdgeBtnLayoutOrig = WCGHookOwnOrAdd([UIButton class], @selector(layoutSubviews), (IMP)WCGEdgeBtnLayout, &h1);
    gEdgeBtnTfOrig = WCGHookOwnOrAdd([UIButton class], @selector(setTransform:), (IMP)WCGEdgeBtnSetTransform, &h2);
    if (!gEdgeBtnLayoutOrig || !gEdgeBtnTfOrig) WCGDiagLog([NSString stringWithFormat:@"edge pill btn hooks layout=%@ tf=%@", h1 ?: @"-", h2 ?: @"-"]);
}
static BOOL WCGEdgeShown(UIView *x, UIView *root) {   // 模型 alpha 0 但呈现层还在淡出 = 仍算看得见
    if (!x.window || !root.window) return NO;
    for (UIView *y = x; y && y != root; y = y.superview) {
        if (y.hidden) return NO;
        if (y.alpha < 0.01) { CALayer *pl = y.layer.presentationLayer; if (!pl || pl.opacity < 0.01) return NO; }
    }
    return YES;
}
static CGRect WCGEdgePresRect(CALayer *l, CGRect r) {
    CALayer *pl = l.presentationLayer ?: l;
    @try { return [pl convertRect:r toLayer:nil]; } @catch (__unused NSException *e) { return CGRectNull; }
}
static NSString *WCGEdgeStripAnims(UIView *v, BOOL withTf) {
    if (!v) return nil;
    NSString *via = nil;
    for (NSString *k in [v.layer.animationKeys copy]) {
        CAAnimation *a = [v.layer animationForKey:k];
        NSString *kp = [a isKindOfClass:[CAPropertyAnimation class]] ? ((CAPropertyAnimation *)a).keyPath : nil;
        if (!kp || [k hasPrefix:@"wcg"]) continue;
        BOOL pos = [kp hasPrefix:@"position"] || [kp hasPrefix:@"bounds"];
        BOOL tf = withTf && [kp hasPrefix:@"transform"];
        if (pos || tf) { [v.layer removeAnimationForKey:k]; via = @"anim"; }
    }
    return via;
}
static BOOL WCGEdgeGuardSlot(int slot) {
    void *raw = slot == 0 ? gWCGTopRaw : gWCGStackPillRaw;
    UIView *p = slot == 0 ? gWCGTopPill : gWCGStackPill, *root = slot == 0 ? gWCGTopRoot : gWCGStackRoot;
    if (!raw || !p || (__bridge void *)p != raw || !root.window || !WCGEdgeShown(p, root)) return NO;
    BOOL cmove = slot == 0 ? (gWCGTopCRaw && gWCGTopCMove) : (gWCGStackCRaw && gWCGStackCMove);
    UIView *ct = cmove ? (slot == 0 ? gWCGTopCont : gWCGStackCont) : nil;
    if (ct && p.superview != ct) ct = nil;
    if (slot == 0 && WCGEdgeHiding(0)) return YES;   // 顶部收起：我们送它到右边外面，不管
    if (slot == 1 && WCGEdgeHiding(1) && ct && WCGTopOffscreen(ct, ct.center, ct.bounds.size)) return YES;   // 底部没淡出、按微信的挪走了
    WCGEdgeInner(p, slot, @"tick");
    CGRect t = slot == 0 ? gWCGTopTarget : gWCGStackTarget;
    CGRect pr = WCGEdgePresRect(p.layer, p.bounds), wr = WCGEdgePresRect(root.layer, t);
    if (CGRectIsNull(pr) || CGRectIsNull(wr)) return YES;
    CGFloat dx = CGRectGetMidX(pr) - CGRectGetMidX(wr);
    if (fabs(dx) <= 1.5) return YES;
    NSString *via = nil;
    // ① 动画（position / bounds；transform 有平移时也删）
    BOOL tfT = fabs(p.transform.tx) > 0.5 || (ct && fabs(ct.transform.tx) > 0.5);
    NSString *a1 = WCGEdgeStripAnims(p, YES), *a2 = WCGEdgeStripAnims(ct, YES);
    if (a1 || a2) via = @"anim";
    // ② transform 平移
    if (tfT) {
        gEdgeOwnSet = YES;
        CGAffineTransform x = p.transform; if (fabs(x.tx) > 0.5 || fabs(x.ty) > 0.5) { x.tx = 0; x.ty = 0; p.transform = x; }
        if (ct) { CGAffineTransform y = ct.transform; if (fabs(y.tx) > 0.5 || fabs(y.ty) > 0.5) { y.tx = 0; y.ty = 0; ct.transform = y; } }
        gEdgeOwnSet = NO;
        if (!via) via = @"transform";
    }
    // ③ 模型中心 / 尺寸（容器先，胶囊后）
    gEdgeOwnSet = YES;
    @try {
        CGPoint wc; CGSize wz;
        if (ct && (slot == 0 ? WCGTopCWant(ct, &wc, &wz) : WCGStackCWant(ct, &wc, &wz))) {
            CGRect cb = ct.bounds;
            if (fabs(cb.size.width - wz.width) > 0.5 || fabs(cb.size.height - wz.height) > 0.5) { cb.size = wz; ct.bounds = cb; if (!via) via = @"frame"; }
            if (fabs(ct.center.x - wc.x) > 0.5 || fabs(ct.center.y - wc.y) > 0.5) { ct.center = wc; if (!via) via = @"center"; }
        }
        if (slot == 0 ? WCGTopWant(p, &wc, &wz) : WCGStackWant(p, &wc, &wz)) {
            CGRect pb = p.bounds;
            if (fabs(pb.size.width - wz.width) > 0.5 || fabs(pb.size.height - wz.height) > 0.5) { pb.size = wz; p.bounds = pb; if (!via) via = @"frame"; }
            if (fabs(p.center.x - wc.x) > 0.5 || fabs(p.center.y - wc.y) > 0.5) { p.center = wc; if (!via) via = @"center"; }
        }
    } @catch (__unused NSException *e) {}
    gEdgeOwnSet = NO;
    WCGEdgeDriftLog(slot, via ?: @"layer", CGRectGetMinX(pr), CGRectGetMinX(wr));
    return YES;
}
@interface WCGEdgeGuard : NSObject
@property (nonatomic, strong) CADisplayLink *dl;
@end
@implementation WCGEdgeGuard
- (void)tick:(CADisplayLink *)l {
    // 0.1-4m-c 第 1c 项：消息菜单开着 / 刚长按（长按手势进行中）时这一帧什么都不做（不删动画、不挪胶囊）
    BOOL menu = NO;
    @try { menu = WCGMsgMenuActive(); } @catch (__unused NSException *e) { menu = NO; }
    if (menu) return;
    BOOL any = NO;
    for (int s = 0; s < 2; s++) { @try { if (WCGEdgeGuardSlot(s)) any = YES; } @catch (__unused NSException *e) {} }
    if (!any) { [l invalidate]; self.dl = nil; }
}
@end
static WCGEdgeGuard *gEdgeGuard = nil;
// 0.1-4m-c 第 1c 项：聊天页要离开（ChatGlass viewWillDisappear: 调）→ 每帧守卫停掉（回来时胶囊重摆会再开）
void WCGEdgeGuardStop(void) {
    if (!gEdgeGuard.dl) return;
    [gEdgeGuard.dl invalidate];
    gEdgeGuard.dl = nil;
}
static void WCGEdgeGuardStart(void) {
    WCGEdgeBtnHooksInstall();
    if (!gEdgeGuard) gEdgeGuard = [WCGEdgeGuard new];
    if (gEdgeGuard.dl) return;
    CADisplayLink *dl = [CADisplayLink displayLinkWithTarget:gEdgeGuard selector:@selector(tick:)];
    [dl addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    gEdgeGuard.dl = dl;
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
    if (!vc) return;
    if (WCGTopPillEnabled()) { @try { WCGTopPillUpdate(vc, NO); } @catch (__unused NSException *e) {} }   // 0.1-3c
    if (!objc_getAssociatedObject(vc, &kWCGJumpBtnKey)) return;
    @try { WCGJumpUpdate(vc); } @catch (__unused NSException *e) {}
}
void WCGJumpToolTick(UIView *tool) {
    UIViewController *vc = WCGJumpVCOfMarked(tool);
    if (!vc) return;
    if (WCGTopPillEnabled()) { @try { WCGTopPillUpdate(vc, NO); } @catch (__unused NSException *e) {} }   // 0.1-3c
    if (!objc_getAssociatedObject(vc, &kWCGJumpBtnKey)) return;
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
    @try { WCGTopPillAppear(vc); } @catch (__unused NSException *e) {}   // 0.1-3c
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
