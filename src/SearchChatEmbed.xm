// WeChatReuse · SearchChatEmbed
// 卡片里的聊天页：输入栏玻璃、更深子页、定位到聊天位置、重开按钮、顶栏按钮
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static void ReuseChatInputGlassApply(UIView *tool);  // r25

NSString *gReuseSearchLastCategory = nil;   // r16：最近打开的第一层功能子页标题（回到查找时重新打开）
// r24：卡片内容层（9456）属于套进来的聊天页吗
// r19：是不是在我们的主面板或卡片页里（UITableViewHeaderFooterView layoutSubviews 用）
BOOL ReuseSearchContentIsEmbedChat(UIView *content) {
    id r = content.superview.nextResponder;
    if (![r isKindOfClass:[ReuseSearchCardHost class]]) return NO;
    return [(ReuseSearchCardHost *)r isEmbedChat];
}
// r24：这个视图在当前套进卡片的聊天页里吗（是就返回卡片页）
ReuseSearchCardHost *ReuseSearchEmbedChatHostFor(UIView *v) {
    UIViewController *cur = gReuseSearchNavSub;
    if (!cur || ![cur isKindOfClass:[ReuseSearchCardHost class]]) return nil;
    ReuseSearchCardHost *h = (ReuseSearchCardHost *)cur;
    if (!h.content || ![h isEmbedChat] || ![v isDescendantOfView:h.content]) return nil;
    return h;
}
// ================= r25：卡片里的聊天页输入栏：液态玻璃 =================
// 只在套进卡片的聊天页（往上有内容层 9456、它的卡片页 isEmbedChat）：语音 / 表情 / + 三个按钮后面各垫一个圆形玻璃（tag 9473，
// iOS 26 UIGlassEffect，更早用 UIBlurEffect），按钮本身、它的手势和动作（按住说话、表情 / + 面板、+ 长按）都不动；
// 输入框（MMGrowTextView）后面垫胶囊玻璃（tag 9474，frame 跟着它，长成多行时圆角 = min(高/2, 20)），白底（_backgroundView、fakeTextBackgroundView、
// 内阴影）alpha 0、里面 UITextView 底色透明。改过的原值记在输入栏上，不在卡片里了（正常聊天页）就全部换回、玻璃拿掉。
static char kReuseInGlassKey, kReuseInGlassOnKey;
static int gReuseInGlassLogN = 0;
static BOOL ReuseToolInPanelChat(UIView *tool) {
    for (UIView *x = tool.superview; x; x = x.superview) if (x.tag == kReuseTagCardContent) return ReuseSearchContentIsEmbedChat(x);
    return NO;
}
static UIVisualEffectView *ReuseInputGlassBehind(UIView *v, NSInteger tag, CGRect fr, CGFloat radius) {
    UIView *sup = v.superview;
    if (!sup) return nil;
    UIVisualEffectView *gv = objc_getAssociatedObject(v, &kReuseInGlassKey);
    if (!gv) {
        gv = ReuseMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        gv.tag = tag; gv.userInteractionEnabled = NO; gv.clipsToBounds = YES;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        gv.layer.borderWidth = 0.5;
        gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
        objc_setAssociatedObject(v, &kReuseInGlassKey, gv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (gv.superview != sup) { [gv removeFromSuperview]; [sup insertSubview:gv belowSubview:v]; }
    else if ([sup.subviews indexOfObject:gv] > [sup.subviews indexOfObject:v]) [sup insertSubview:gv belowSubview:v];
    ReuseSetFrameIfNeeded(gv, fr);
    if (fabs(gv.layer.cornerRadius - radius) > 0.1) gv.layer.cornerRadius = radius;
    BOOL hid = v.hidden || v.alpha < 0.01;
    if (gv.hidden != hid) gv.hidden = hid;
    return gv;
}
static UIView *ReuseInputGrowView(UIView *tool) {
    id g = nil;
    @try {
        if ([tool respondsToSelector:@selector(getGrowTextView)]) g = [(MMInputToolView *)tool getGrowTextView];
        if (![g isKindOfClass:[UIView class]] && [tool respondsToSelector:@selector(textView)]) g = [(MMInputToolView *)tool textView];
        if (![g isKindOfClass:[UIView class]]) g = [tool valueForKey:@"_textView"];
    } @catch (__unused NSException *e) { g = nil; }
    if (![g isKindOfClass:[UIView class]]) return nil;
    UIView *v = g;
    if ([v isKindOfClass:[UITextView class]]) {
        UIView *u = v.superview;
        for (int i = 0; i < 3 && u && u != tool; i++, u = u.superview) if ([NSStringFromClass([u class]) containsString:@"GrowTextView"]) { v = u; break; }
    }
    return [v isDescendantOfView:tool] ? v : nil;
}
// 改之前的值（alpha / 底色）记在输入栏上：view -> @{a, c}
static NSMapTable *ReuseInGlassSaved(UIView *tool) {
    NSMapTable *m = objc_getAssociatedObject(tool, &kReuseInGlassOnKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(tool, &kReuseInGlassOnKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    return m;
}
static void ReuseInGlassSave(UIView *x, NSMapTable *m) {
    if (!x || [m objectForKey:x]) return;
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:@{@"a": @(x.alpha), @"c": x.backgroundColor ?: [NSNull null]}];
    if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image) d[@"i"] = ((UIImageView *)x).image;
    [m setObject:d forKey:x];
}
static void ReuseInGlassClearBg(UIView *x, NSMapTable *m) {
    if (!x || !ReuseColorVisible(x.backgroundColor)) return;
    ReuseInGlassSave(x, m);
    x.backgroundColor = [UIColor clearColor];
}
// r27：只清底色 / 底图，alpha 不动（有子视图的、或者是 + / 语音 / 表情 / 输入框本身或它们的祖先）
static void ReuseInGlassClearBgImg(UIView *x, NSMapTable *m) {
    if (!x) return;
    ReuseInGlassClearBg(x, m);
    if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image) { ReuseInGlassSave(x, m); ((UIImageView *)x).image = nil; }
}
// r26 的 ReuseInGlassFade 会把视图 alpha 设 0（alpha < 0.01 不接触摸、ReusePlusUsable 也不认）。
// r27：只淡掉没有子视图的装饰视图；受保护的视图（+ / 语音 / 表情 / 输入框 / 输入框里的文字视图）本身和它们的祖先永远不淡，只清底。
static void ReuseInGlassFadeSafe(UIView *x, NSMapTable *m, NSArray *prot) {
    if (!x) return;
    for (UIView *p in prot) if (p == x || [p isDescendantOfView:x]) { ReuseInGlassClearBgImg(x, m); return; }
    if (x.subviews.count || [x isKindOfClass:[UIControl class]] || [x isKindOfClass:[UITextView class]]) { ReuseInGlassClearBgImg(x, m); return; }
    ReuseInGlassSave(x, m);
    if (x.alpha > 0.001) x.alpha = 0;
}
static char kReuseInGlassTouchedKey;   // r27：输入栏上：我们装过玻璃 / 改过值（Off 之前一直在）
BOOL ReuseChatInputGlassIsOn(UIView *tool) {
    return tool && (objc_getAssociatedObject(tool, &kReuseInGlassOnKey) || objc_getAssociatedObject(tool, &kReuseInGlassTouchedKey));
}
static void ReuseChatInputGlassOff(UIView *tool) {
    NSMapTable *m = objc_getAssociatedObject(tool, &kReuseInGlassOnKey);
    BOOL touched = objc_getAssociatedObject(tool, &kReuseInGlassTouchedKey) != nil;
    if (!m && !touched) return;
    objc_setAssociatedObject(tool, &kReuseInGlassTouchedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        NSDictionary *d = [m objectForKey:x];
        x.alpha = [d[@"a"] doubleValue];
        id c = d[@"c"];
        x.backgroundColor = [c isKindOfClass:[UIColor class]] ? c : nil;
        id im = d[@"i"];
        if ([x isKindOfClass:[UIImageView class]] && [im isKindOfClass:[UIImage class]] && !((UIImageView *)x).image) ((UIImageView *)x).image = im;
    }
    objc_setAssociatedObject(tool, &kReuseInGlassOnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tool, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in [x.subviews copy]) {
            if (c.tag == kReuseTagInputBtnGlass || c.tag == kReuseTagInputFieldGlass) { [c removeFromSuperview]; continue; }
            objc_setAssociatedObject(c, &kReuseInGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (d < 4) [st addObject:@[c, @(d + 1)]];
        }
    }
    ReuseDiagLog(@"search chat input glass off (left panel chat)");
}
// r26：r25 设备上从来没记过 `search chat input glass`（门槛「往上有 9456 且卡片 isEmbedChat」不成立），而 chatBgClear 的 `chat cell bg cleared … tool=MMInputToolView` 有。
// 门槛改为：当前卡片页 isEmbedChat（和 chat cell bg cleared 同一个条件），且输入栏的 baseMsgContentViewController 就是它的聊天页（或输入栏在聊天页视图里）；
// 都不是再看老的 9456 祖先。chatBgClear 里找到的输入栏直接按 forced 走。
static NSString *ReuseChatInputGate(UIView *tool) {
    UIViewController *cur = gReuseSearchNavSub;
    if ([cur isKindOfClass:[ReuseSearchCardHost class]]) {
        ReuseSearchCardHost *h = (ReuseSearchCardHost *)cur;
        if ([h isEmbedChat] && h.inner) {
            if (h.chatTool == tool) return @"host";   // chatBgClear 找到的就是它（两条路一致，不会一边装一边拆）
            id vc = nil;
            @try { if ([tool respondsToSelector:@selector(baseMsgContentViewController)]) vc = [(MMInputToolView *)tool baseMsgContentViewController]; } @catch (__unused NSException *e) { vc = nil; }
            if (vc && vc == h.inner) return @"vc";
            if (h.inner.isViewLoaded && [tool isDescendantOfView:h.inner.view]) return @"view";
        }
    }
    if (ReuseToolInPanelChat(tool)) return @"content";
    return nil;
}
// r27：每次装玻璃前都重新核对：输入栏就在「现在这张、在窗口里的」套进卡片的聊天页里（卡片内容层 9456 下面、同一个窗口、
// 聊天页视图在内容层里时也要在聊天页视图里）。r26 把 chatBgClear 缓存的 chatTool 直接当 gate=host（它可能是不在窗口里的那个输入栏，
// 进了普通聊天页后照样被装玻璃 / 清底 / alpha 0，而换回只在 gate 为空时做）。不满足 → 一律 Off。
BOOL ReuseChatInputLiveEmbed(UIView *tool) {
    if (!tool || !tool.window || tool.hidden) return NO;
    UIViewController *cur = gReuseSearchNavSub;
    if (![cur isKindOfClass:[ReuseSearchCardHost class]]) return NO;
    ReuseSearchCardHost *h = (ReuseSearchCardHost *)cur;
    if (![h isEmbedChat] || !h.inner || !h.content || !h.isViewLoaded || h.view.window != tool.window) return NO;
    if (![tool isDescendantOfView:h.content]) return NO;
    if (h.inner.isViewLoaded && [h.inner.view isDescendantOfView:h.content] && ![tool isDescendantOfView:h.inner.view]) return NO;
    return YES;
}
// r27：输入栏不在面板卡片聊天页里：改过的值换回、9473 / 9474 拿掉（没记过也扫一遍我们的玻璃，自愈 / 聊天页出现时调）
void ReuseChatInputGlassStripIfStale(UIView *tool) {
    if (!tool || ReuseChatInputLiveEmbed(tool)) return;
    if (ReuseChatInputGlassIsOn(tool)) { ReuseChatInputGlassOff(tool); return; }
    NSUInteger n = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tool, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in [x.subviews copy]) {
            if (c.tag == kReuseTagInputBtnGlass || c.tag == kReuseTagInputFieldGlass) { [c removeFromSuperview]; n++; continue; }
            if (d < 4) [st addObject:@[c, @(d + 1)]];
        }
    }
    if (n) ReuseDiagLog([NSString stringWithFormat:@"search chat input glass stale removed n=%lu tool=%p", (unsigned long)n, (__bridge void *)tool]);
}

static void ReuseChatInputGlassApply(UIView *tool) { ReuseChatInputGlassApplyEx(tool, nil); }
void ReuseChatInputGlassApplyEx(UIView *tool, NSString *forcedGate) {
    if (!tool) return;
    NSString *gate = nil;
    if (ReuseChatInputLiveEmbed(tool)) gate = forcedGate ?: (ReuseChatInputGate(tool) ?: @"content");   // r27：forced 也要先过核对
    if (!gate) { if (ReuseChatInputGlassIsOn(tool)) ReuseChatInputGlassOff(tool); return; }
    objc_setAssociatedObject(tool, &kReuseInGlassTouchedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMapTable *m = ReuseInGlassSaved(tool);
    UIView *grow = ReuseInputGrowView(tool);
    // r26：按钮按位置认：最左 = 语音，最右 = +（MMUIButton，r21 的 ReusePlusFind），+ 左边那个 = 表情。不只看尺寸。
    // 候选：输入栏下 1–3 层、看得见、能点的控件（我们的 9431–9480、输入框里面的不算），高 20–60、宽 ≤ 70，和输入框同一行（中线落在输入栏下半 / 输入框高度范围里）
    NSUInteger nb = 0;
    NSMutableArray *cands = [NSMutableArray array];
    NSMutableArray *bst = [NSMutableArray arrayWithObject:@[tool, @0]];
    int bgd = 0;
    while (bst.count && bgd++ < 200) {
        NSArray *e = bst.lastObject; [bst removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in x.subviews) {
            if (c.hidden || c.alpha < 0.01 || (c.tag >= kReuseTagSkipLo && c.tag <= kReuseTagSkipHiR26) || c == grow || (grow && [c isDescendantOfView:grow])) continue;
            if ([c isKindOfClass:[UIControl class]] && ![c isKindOfClass:[UITextField class]]) {
                CGSize z = c.bounds.size;
                if (z.height >= 20 && z.height <= 60 && z.width >= 20 && z.width <= 70 && c.userInteractionEnabled) [cands addObject:c];
                continue;
            }
            if (d < 2 && ![c isKindOfClass:[UIScrollView class]]) [bst addObject:@[c, @(d + 1)]];
        }
    }
    CGRect growR = grow ? [grow.superview convertRect:grow.frame toView:tool] : CGRectNull;
    NSMutableArray *row = [NSMutableArray array];
    for (UIView *c in cands) {
        CGRect r = [c.superview convertRect:c.frame toView:tool];
        BOOL sameRow = CGRectIsNull(growR) ? (CGRectGetMidY(r) >= tool.bounds.size.height * 0.3) : (CGRectGetMidY(r) >= growR.origin.y - 8 && CGRectGetMidY(r) <= CGRectGetMaxY(growR) + 8);
        if (sameRow) [row addObject:c];
    }
    NSString *pvia = nil;
    UIView *plus = ReusePlusFind(tool, &pvia);
    if (plus && (plus.hidden || !plus.superview || (grow && [plus isDescendantOfView:grow]))) plus = nil;
    if (plus && ![row containsObject:plus]) [row addObject:plus];   // + 的点按宿主不一定是 UIControl
    [row sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat ax = [a.superview convertPoint:a.center toView:tool].x, bx = [b.superview convertPoint:b.center toView:tool].x;
        return ax < bx ? NSOrderedAscending : (ax > bx ? NSOrderedDescending : NSOrderedSame);
    }];
    if (plus && plus != row.lastObject) {   // + 应该是最右边：不是就以最右边的为准
        UIView *rm = row.lastObject;
        if ([rm.superview convertPoint:rm.center toView:tool].x > [plus.superview convertPoint:plus.center toView:tool].x + 4) { plus = rm; pvia = @"rightmost"; }
    }
    if (!plus && row.count) { plus = row.lastObject; pvia = @"rightmost"; }
    UIView *voice = nil, *emoji = nil;
    CGFloat growMinX = CGRectIsNull(growR) ? tool.bounds.size.width * 0.3 : growR.origin.x;
    CGFloat growMaxX = CGRectIsNull(growR) ? tool.bounds.size.width * 0.7 : CGRectGetMaxX(growR);
    if (row.count && row.firstObject != plus) {
        UIView *f = row.firstObject;
        if ([f.superview convertPoint:f.center toView:tool].x < growMinX) voice = f;
    }
    NSUInteger pi = plus ? [row indexOfObject:plus] : NSNotFound;
    if (pi != NSNotFound && pi > 0) {
        UIView *e2 = row[pi - 1];
        if (e2 != voice && [e2.superview convertPoint:e2.center toView:tool].x > growMaxX - 4) emoji = e2;
    }
    NSMutableArray *glassBtns = [NSMutableArray array];
    if (voice) [glassBtns addObject:voice];
    if (emoji) [glassBtns addObject:emoji];
    if (plus) [glassBtns addObject:plus];
    // 以前垫过、这次不是三颗之一的：玻璃拿掉
    for (UIView *c in cands) if (![glassBtns containsObject:c]) {
        UIView *og = objc_getAssociatedObject(c, &kReuseInGlassKey);
        if (og.tag == kReuseTagInputBtnGlass) { [og removeFromSuperview]; objc_setAssociatedObject(c, &kReuseInGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
    for (UIView *b in glassBtns) {
        CGSize z = b.bounds.size;
        CGFloat side = MAX(36, MAX(z.width, z.height));
        CGRect fr = CGRectMake(CGRectGetMidX(b.frame) - side / 2.0, CGRectGetMidY(b.frame) - side / 2.0, side, side);
        if (CGAffineTransformIsIdentity(b.transform)) fr = CGRectMake(b.center.x - side / 2.0, b.center.y - side / 2.0, side, side);
        if (ReuseInputGlassBehind(b, kReuseTagInputBtnGlass, fr, side / 2.0) && !b.hidden && b.alpha >= 0.01) nb++;
        // 按钮自己的底图 / 底色（白圆）去掉，图标留着
        if ([b isKindOfClass:[UIButton class]]) {
            UIButton *bb = (UIButton *)b;
            if (ReuseColorVisible(bb.backgroundColor)) ReuseInGlassClearBg(bb, m);
        }
    }
    // r27：受保护的视图（本身和祖先永远不淡成 alpha 0）：+ / 语音 / 表情、r21 记着的「+」、输入框和它里面的文字视图
    NSMutableArray *prot = [NSMutableArray arrayWithArray:glassBtns];
    UIView *plusRef = ReusePlusRefGet(tool, &kReusePlusR21RefKey);
    if (plusRef) [prot addObject:plusRef];
    for (UIView *c in row) if (![prot containsObject:c]) [prot addObject:c];
    if (grow) {
        [prot addObject:grow];
        UITextView *gtv = ReuseFindTextViewInView(grow);
        if (gtv) [prot addObject:gtv];
    }
    // 输入框：胶囊玻璃跟着 MMGrowTextView 的 frame（多行时变高）
    BOOL field = NO;
    if (grow && grow.superview) {
        CGRect fr = grow.frame;
        CGFloat r = MIN(fr.size.height / 2.0, 20);
        if (fr.size.width > 40 && fr.size.height > 20) field = ReuseInputGlassBehind(grow, kReuseTagInputFieldGlass, fr, r) != nil && !grow.hidden && grow.alpha >= 0.01;
        ReuseInGlassClearBg(grow, m);
        UIView *bgv = nil;
        @try { bgv = [grow valueForKey:@"_backgroundView"]; } @catch (__unused NSException *e) { bgv = nil; }
        if ([bgv isKindOfClass:[UIView class]]) ReuseInGlassFadeSafe(bgv, m, prot);
        NSMutableArray *st = [NSMutableArray arrayWithObject:@[grow, @0]];
        int gd = 0;
        while (st.count && gd++ < 80) {
            NSArray *e = st.lastObject; [st removeLastObject];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != grow) {
                if ([x isKindOfClass:[UITextView class]]) ReuseInGlassClearBg(x, m);
                else if ([NSStringFromClass([x class]) containsString:@"InnerShadow"]) ReuseInGlassFadeSafe(x, m, prot);
                else if ([x isKindOfClass:[UIImageView class]] && !x.subviews.count && x.bounds.size.width >= grow.bounds.size.width * 0.8 && x.bounds.size.height >= grow.bounds.size.height * 0.6) ReuseInGlassFadeSafe(x, m, prot);   // 输入框的白底图
            }
            if (d < 2 && ![x isKindOfClass:[UITextView class]]) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
        }
    }
    UIView *fake = nil;
    @try { if ([tool respondsToSelector:@selector(fakeTextBackgroundView)]) fake = [(MMInputToolView *)tool fakeTextBackgroundView]; } @catch (__unused NSException *e) { fake = nil; }
    if ([fake isKindOfClass:[UIView class]] && fake != grow) ReuseInGlassFadeSafe(fake, m, prot);
    for (UIView *c in tool.subviews) if ([NSStringFromClass([c class]) containsString:@"InnerShadow"]) ReuseInGlassFadeSafe(c, m, prot);
    NSString *key = [NSString stringWithFormat:@"%lu|%d|%@", (unsigned long)nb, field, gate];
    static NSString *lastKey = nil;
    if (![key isEqualToString:lastKey ?: @""] && gReuseInGlassLogN < 6) {
        gReuseInGlassLogN++;
        ReuseDiagLog([NSString stringWithFormat:@"search chat input glass btn=%lu field=%d gate=%@ voice=%@ emoji=%@ plus=%@(%@) cands=%lu grow=%@ h=%.0f", (unsigned long)nb, field, gate,
            voice ? NSStringFromClass([voice class]) : @"none", emoji ? NSStringFromClass([emoji class]) : @"none", plus ? NSStringFromClass([plus class]) : @"none", pvia ?: @"-",
            (unsigned long)cands.count, grow ? NSStringFromClass([grow class]) : @"none", grow.bounds.size.height]);
    }
    lastKey = key;
}
void ReuseChatInputGlassHook(UIView *tool) {
    if (!gReuseSearchNavSub && !ReuseChatInputGlassIsOn(tool)) return;   // 面板没开过：正常聊天页什么都不做（r27：装过的照样换回）
    @try { ReuseChatInputGlassApply(tool); } @catch (__unused NSException *e) {}
}
// ================= r16：更深的子页、定位到聊天位置 =================
static BOOL ReuseSearchLocateEmbedRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeySearchLocateEmbed]; }
BOOL ReuseSearchLocateEmbed(void) { REUSE_PREF_CACHED(BOOL, ReuseSearchLocateEmbedRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
// 图片/视频全屏查看器保持微信原样
BOOL ReuseSearchIsMediaViewer(UIViewController *vc) {
    NSString *n = NSStringFromClass([vc class]);
    for (NSString *k in @[@"ImageBrowse", @"MediaBrowse", @"PhotoBrowse", @"VideoBrowse", @"ImageViewer", @"MediaViewer", @"PhotoViewer", @"VideoPlayer", @"Gallery", @"ImageScan", @"MMImageBrowse"])
        if ([n rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}
BOOL ReuseSearchIsChatVC(UIViewController *vc) {
    Class c = NSClassFromString(@"BaseMsgContentViewController");
    return c && [vc isKindOfClass:c];
}
static __weak UIView *gReuseSearchReopenBtn = nil;   // 0.0-8 B7：弱引用（挂在窗口上，8 秒后自己拿掉）
static __weak ReuseSearchCardHost *gReuseSearchReopenHost = nil;
@interface ReuseSearchReopen : NSObject
+ (instancetype)shared;
- (void)tap;
@end
void ReuseSearchReopenHide(void) {
    UIView *b = gReuseSearchReopenBtn;
    gReuseSearchReopenBtn = nil;
    if (!b) return;
    [UIView animateWithDuration:0.2 animations:^{ b.alpha = 0; } completion:^(__unused BOOL f) { [b removeFromSuperview]; }];
}
// 聊天页上方的小玻璃按钮「回到查找」，8 秒后自动消失
void ReuseSearchReopenShow(UIWindow *w, ReuseSearchCardHost *host) {
    if (!w) return;
    [gReuseSearchReopenBtn removeFromSuperview];
    gReuseSearchReopenHost = host;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.tag = kReuseTagReopenBtn;
    CGFloat bw = 132, bh = 44;
    b.frame = CGRectMake((w.bounds.size.width - bw) / 2.0, w.safeAreaInsets.top + 54, bw, bh);
    UIView *gv = ReuseSearchGlassCapsule();
    gv.frame = b.bounds; gv.layer.cornerRadius = bh / 2.0;
    gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b addSubview:gv];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
    [b setImage:[UIImage systemImageNamed:@"chevron.up" withConfiguration:cfg] forState:UIControlStateNormal];
    [b setTitle:@" 回到查找" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    b.tintColor = [UIColor labelColor];
    if (b.imageView) [b bringSubviewToFront:b.imageView];
    if (b.titleLabel) [b bringSubviewToFront:b.titleLabel];
    [b addTarget:[ReuseSearchReopen shared] action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
    b.alpha = 0;
    b.transform = CGAffineTransformMakeTranslation(0, -12);
    [w addSubview:b];
    gReuseSearchReopenBtn = b;
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{ b.alpha = 1; b.transform = CGAffineTransformIdentity; } completion:nil];
    __weak UIView *wb = b;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (wb && wb == gReuseSearchReopenBtn) ReuseSearchReopenHide(); });
    ReuseDiagLog([NSString stringWithFormat:@"search locate: reopen button host=%d cat=%@", host != nil, gReuseSearchLastCategory]);
}
// 面板重新打开后，找到和上次功能子页标题对应的功能项（「按群成员查找」->「群成员」），模拟点它
static BOOL ReuseSearchTapItemView(UIView *it) {
    for (UIView *p = it; p; p = p.superview) {
        if ([p isKindOfClass:[UIControl class]] && p.userInteractionEnabled) { [(UIControl *)p sendActionsForControlEvents:UIControlEventTouchUpInside]; return YES; }
        if ([p isKindOfClass:[UITableViewCell class]]) {
            UIView *t = p.superview; while (t && ![t isKindOfClass:[UITableView class]]) t = t.superview;
            UITableView *tv = (UITableView *)t;
            NSIndexPath *ip = [tv indexPathForCell:(UITableViewCell *)p];
            if (tv && ip && [tv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) { [tv.delegate tableView:tv didSelectRowAtIndexPath:ip]; return YES; }
            return NO;
        }
        if ([p isKindOfClass:[UICollectionViewCell class]]) {
            UIView *t = p.superview; while (t && ![t isKindOfClass:[UICollectionView class]]) t = t.superview;
            UICollectionView *cv = (UICollectionView *)t;
            NSIndexPath *ip = [cv indexPathForCell:(UICollectionViewCell *)p];
            if (cv && ip && [cv.delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) { [cv.delegate collectionView:cv didSelectItemAtIndexPath:ip]; return YES; }
            return NO;
        }
    }
    return NO;
}
static void ReuseSearchReopenCategory(NSString *cat, int left) {
    UIViewController *vc = gReuseSearchSheetVC;
    if (!cat.length) return;
    if (!vc || !vc.view.window || gReuseSearchNavSub) {
        if (left > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchReopenCategory(cat, left - 1); });
        return;
    }
    UIView *best = nil; NSUInteger bestLen = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:vc.view];
    int gd = 0;
    while (st.count && gd++ < 2000) {
        UIView *x = st.lastObject; [st removeLastObject];
        if (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR16) continue;
        if ([x isKindOfClass:[UITextField class]] || [NSStringFromClass([x class]) containsString:@"SearchBar"]) continue;
        NSString *t = ReuseSearchItemText(x);
        if (t.length >= 2 && t.length <= 8 && t.length > bestLen && [cat containsString:t] && !x.hidden) { best = x; bestLen = t.length; continue; }
        [st addObjectsFromArray:x.subviews];
    }
    BOOL ok = best && ReuseSearchTapItemView(best);
    if (!ok && left > 0 && !best) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchReopenCategory(cat, left - 1); }); return; }
    ReuseDiagLog([NSString stringWithFormat:@"search locate: reopen category %@ item=%@ ok=%d", cat, ReuseSearchItemText(best), ok]);
}
@implementation ReuseSearchReopen
+ (instancetype)shared { static ReuseSearchReopen *r; static dispatch_once_t o; dispatch_once(&o, ^{ r = [ReuseSearchReopen new]; }); return r; }
- (void)tap {
    ReuseSearchReopenHide();
    ReuseSearchCardHost *host = gReuseSearchReopenHost;
    UINavigationController *nav = host.navigationController;
    if (host && nav && [nav.viewControllers containsObject:host]) {
        // 聊天页是推在卡片子页上面的：直接退回那一层，滚动位置都还在
        ReuseDiagLog(@"search locate: back to card");
        [nav popToViewController:host animated:YES];
        return;
    }
    // 面板已经关掉：重新打开，再进上次的功能子页
    NSString *cat = gReuseSearchLastCategory;
    Class hc = NSClassFromString(@"ReuseFeatureHelper");
    SEL sel = NSSelectorFromString(@"onChatSearchTap:");
    id helper = [hc respondsToSelector:NSSelectorFromString(@"shared")] ? ((id (*)(id, SEL))objc_msgSend)(hc, NSSelectorFromString(@"shared")) : nil;
    if (helper && [helper respondsToSelector:sel]) {
        ReuseDiagLog([NSString stringWithFormat:@"search locate: reopen panel cat=%@", cat]);
        ((void (*)(id, SEL, id))objc_msgSend)(helper, sel, nil);
        if (cat.length) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchReopenCategory(cat, 20); });
    }
}
@end
// 右边缘左滑：在卡片子页里 = ‹ 回面板（不走我们的跟手返回，那张截图是群详情页）
BOOL ReuseSearchNavSubEdge(UINavigationController *nav) {
    if (![nav.topViewController isKindOfClass:[ReuseSearchCardHost class]]) return NO;
    [(ReuseSearchCardHost *)nav.topViewController back];
    return YES;
}
__weak UIViewController *gReuseSearchRightTop = nil;

void ReuseSearchSheetCloseAll(void) {
    gReuseSearchUserClosed = YES;
    UIViewController *vc = gReuseSearchSheetVC;
    UIButton *b = gReuseSearchSheetCancel;
    void (^go)(void) = ^{
        if (b) [b sendActionsForControlEvents:UIControlEventTouchUpInside];
        else [vc.presentingViewController dismissViewControllerAnimated:YES completion:nil];
    };
    // r22：先自己播完收起动画（打开的反过来），再交给微信的「取消」；微信的取消一来就不带动画关、直接回聊天页
    void (^go2)(void) = ^{ ReuseSearchSheetPreClose(go); };
    UIViewController *sub = gReuseSearchSubVC;
    if (sub && sub.view.window) [sub dismissViewControllerAnimated:NO completion:go2];
    else go2();
}
@implementation ReuseSearchBarTarget
+ (instancetype)shared { static ReuseSearchBarTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [ReuseSearchBarTarget new]; }); return t; }
- (void)back {
    UIViewController *sub = gReuseSearchSubVC;
    if (sub && sub.view.window) {
        UINavigationController *sn = ReuseSearchFindNav(sub);
        if (sn && sn.viewControllers.count > 1) { [sn popViewControllerAnimated:YES]; return; }
        ReuseDiagLog(@"search sub page back: dismiss");
        [sub dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    UIViewController *ps = ReuseSearchPushedSub(gReuseSearchSheetVC);
    if (ps) { ReuseDiagLog(@"search sub page back: pop"); [ps.navigationController popViewControllerAnimated:YES]; return; }
    // r17：主面板左上角是设置按钮：开/关设置小窗（原来这里是关面板）
    ReuseSearchPanelSettingsToggle();
}
- (void)close { ReuseSearchSheetCloseAll(); }
- (void)right {
    UIViewController *top = gReuseSearchRightTop;
    NSArray *items = top ? objc_getAssociatedObject(top, &kReuseSearchStashRightKey) : nil;
    UIBarButtonItem *it = items.firstObject;
    ReuseDiagLog([NSString stringWithFormat:@"search sub page right proxy tap %@ item=%d", NSStringFromClass([top class]), it != nil]);
    if (it) ReuseSearchItemFire(it);
}
@end
// 子页用的卡片外形（和主面板同一个位置），anchor = 子页导航栏，让它贴在卡片顶部
void ReuseSearchCardLayout(UIView *v, UIView *bg, UIView *anchor, CGFloat wantOff, CGFloat *oy, BOOL *oySet) {
    UIView *c = v.superview;
    if (!c || !CGAffineTransformIsIdentity(v.transform)) return;
    CGRect P = ReuseSearchSheetPanelRect(c);
    CGFloat R = ReuseSearchSheetRadius();
    if (!*oySet) { *oy = P.origin.y; *oySet = YES; }
    for (int it = 0; it < 3; it++) {
        CGRect want = CGRectMake(P.origin.x, *oy, P.size.width, CGRectGetMaxY(P) - *oy);
        if (!CGRectEqualToRect(v.frame, want)) { v.frame = want; [v layoutIfNeeded]; }
        if (!anchor || !anchor.window || anchor.hidden) break;
        CGFloat top = [anchor convertRect:anchor.bounds toView:c].origin.y;
        CGFloat diff = (P.origin.y + wantOff) - top;
        if (fabs(diff) < 1) break;
        *oy = MIN(P.origin.y + 40, *oy + diff);
    }
    CGRect mr = CGRectMake(0, P.origin.y - v.frame.origin.y, P.size.width, P.size.height);
    CAShapeLayer *m = [v.layer.mask isKindOfClass:[CAShapeLayer class]] ? (CAShapeLayer *)v.layer.mask : nil;
    if (!m) { m = [CAShapeLayer layer]; v.layer.mask = m; }
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:mr cornerRadius:R];
    if (!m.path || !CGPathEqualToPath(m.path, path.CGPath)) { m.frame = v.bounds; m.path = path.CGPath; }
    if (bg && !CGRectEqualToRect(bg.frame, P)) bg.frame = P;
    if (bg && fabs(bg.layer.cornerRadius - R) > 0.1) bg.layer.cornerRadius = R;   // r17
}
