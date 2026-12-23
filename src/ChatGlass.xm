// WCGlow · ChatGlass
// 0.1-0：聊天页液态玻璃（开关 tag 62，kWCGKeyChatGlass，默认关）。
// 目标：普通聊天页（BaseMsgContentViewController）上下两头做成「查找聊天面板里套进来的聊天页」那种样子，只改外观，手势 / 动作全是微信原来的。
//   底部：输入栏灰底去掉（整宽底色 / 底图 / 空模糊层，改之前的值记着，关掉时换回）；语音 / 表情 / + 后面垫圆玻璃、输入框后面垫胶囊玻璃
//        ——直接复用 SearchChatEmbed.xm 的 WCGChatInputGlassApplyEx（加了一个 gate「chatglass」：开关开着、输入栏在普通聊天页里）。
//        消息表格往下伸到输入栏底边（frame 加高 + contentInset.bottom 补同样的量），消息从输入栏后面透出来；键盘 / 表情面板升降时跟着输入栏底边重算。
//   顶部：聊天页 navigationItem 的 standard / scrollEdge / compact 外观换成透明（原来的记着，关掉换回；只作用于这一页，别的页不受影响），
//        原来导航栏上的按钮不替换：‹ 返回、标题（MMTitleView 等 titleView）、右边的 🔍（插件自己的搜索按钮）和 … 后面各垫一块玻璃
//        （按钮里面最底层，tag kWCGTagNavGlass，跟着按钮动；宽的按钮 / 标题用胶囊），点按 / 长按 / 右滑返回都还是微信原来的。
//        表格往上伸到窗口顶（contentInset.top 补同样的量），消息从导航栏后面滚过；顶部那条灰色模糊（聊天页视图顶上整宽、高 30–160 的 UIVisualEffectView，
//        也就是面板里清掉的那条 band）藏掉（记着，关掉放回）。
// 开关关着：钩子不装（运行时 MSHookMessageEx：BaseMsgContentViewController viewDidLayoutSubviews / viewWillAppear: / viewDidDisappear:，先核对签名）；
// 装过之后关掉：每个钩子 / 布局点把改过的全部换回，表格 frame / inset 退回微信设的值。
// 表格 / 导航栏里的视图类名都是运行时按几何 / 类型认的，没有调用猜的微信方法。

#import "WCG.h"
#import <substrate.h>

static BOOL WCGChatGlassEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyChatGlass]; }
BOOL WCGChatGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGChatGlassEnabledRead()); }

NSUInteger gWCGChatGlassTouchedN = 0;   // 改过东西的对象数（关掉后还要换回的时候 > 0）
static char kWCGCGTableKey;      // 表格上：@{base, set, baseInset, setInset, sys}
static char kWCGCGTableMarkKey;  // 表格上：它是哪个聊天页的消息表格（弱引用盒子）
static char kWCGCGBarSavedKey;   // 输入栏上：清过底的视图 → 原值
static char kWCGCGVCSavedKey;    // 聊天页上：原来的外观 / 藏过的 band
static NSMutableDictionary<NSString *, NSValue *> *gWCGCGOrig = nil;
static int gWCGCGLogN = 0;

static UIViewController *WCGCGChatOfTool(UIView *tool) {
    Class cc = NSClassFromString(@"BaseMsgContentViewController");
    if (!cc) return nil;
    id vc = nil;
    @try { if ([tool respondsToSelector:@selector(baseMsgContentViewController)]) vc = [(MMInputToolView *)tool baseMsgContentViewController]; } @catch (__unused NSException *e) { vc = nil; }
    if ([vc isKindOfClass:cc]) return vc;
    for (UIResponder *r = tool; r; r = r.nextResponder) if ([r isKindOfClass:cc]) return (UIViewController *)r;
    return nil;
}
// 输入栏在普通聊天页里（不在查找面板的卡片里）
BOOL WCGChatGlassWantsTool(UIView *tool) {
    if (!WCGChatGlassEnabled() || !tool.window || tool.hidden) return NO;
    if (WCGSearchEmbedChatHostFor(tool) || WCGChatInputLiveEmbed(tool)) return NO;
    UIViewController *vc = WCGCGChatOfTool(tool);
    return vc && vc.isViewLoaded && [tool isDescendantOfView:vc.view];
}

// ================= 底部：输入栏灰底 =================
static void WCGCGSave(NSMapTable *m, UIView *x) {
    if ([m objectForKey:x]) return;
    [m setObject:@{@"c": x.backgroundColor ?: [NSNull null], @"h": @(x.hidden), @"l": x.layer.backgroundColor ? (id)[UIColor colorWithCGColor:x.layer.backgroundColor] : [NSNull null]} forKey:x];
}
static NSUInteger WCGCGClearOne(NSMapTable *m, UIView *x, CGFloat refW) {
    if (WCGChatBarKeep(x) || x.bounds.size.width < refW * 0.9) return 0;
    if ([x isKindOfClass:[UIVisualEffectView class]]) {
        if (((UIVisualEffectView *)x).contentView.subviews.count == 0 && !x.hidden) { WCGCGSave(m, x); x.hidden = YES; return 1; }
        return 0;
    }
    if ([x isKindOfClass:[UIImageView class]]) {
        if (((UIImageView *)x).image && x.subviews.count == 0 && !x.hidden) { WCGCGSave(m, x); x.hidden = YES; return 1; }
        return 0;
    }
    NSUInteger n = 0;
    if (WCGColorVisible(x.backgroundColor)) { WCGCGSave(m, x); x.backgroundColor = [UIColor clearColor]; n++; }
    if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) { WCGCGSave(m, x); x.layer.backgroundColor = NULL; n++; }
    return n;
}
static void WCGCGRestoreMap(NSMapTable *m) {
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        NSDictionary *d = [m objectForKey:x];
        id c = d[@"c"], l = d[@"l"];
        x.backgroundColor = [c isKindOfClass:[UIColor class]] ? c : nil;
        if ([l isKindOfClass:[UIColor class]] && !x.layer.backgroundColor) x.layer.backgroundColor = [(UIColor *)l CGColor];
        x.hidden = [d[@"h"] boolValue];
    }
    [m removeAllObjects];
}
// MMInputToolView layoutSubviews 调（InputBar.xm）：开关开着且在普通聊天页 → 清底；否则改过的换回
void WCGChatGlassBarHook(UIView *tool) {
    NSMapTable *m = objc_getAssociatedObject(tool, &kWCGCGBarSavedKey);
    if (!WCGChatGlassWantsTool(tool)) {
        if (m.count) { WCGCGRestoreMap(m); if (gWCGChatGlassTouchedN) gWCGChatGlassTouchedN--; objc_setAssociatedObject(tool, &kWCGCGBarSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(tool, &kWCGCGBarSavedKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); gWCGChatGlassTouchedN++; }
    UIViewController *vc = WCGCGChatOfTool(tool);
    UIView *iv = vc.view;
    CGFloat TW = tool.bounds.size.width;
    NSUInteger n = 0;
    if (WCGColorVisible(tool.backgroundColor)) { WCGCGSave(m, tool); tool.backgroundColor = [UIColor clearColor]; n++; }
    if (tool.layer.backgroundColor && CGColorGetAlpha(tool.layer.backgroundColor) > 0.01) { WCGCGSave(m, tool); tool.layer.backgroundColor = NULL; n++; }
    for (UIView *c in tool.subviews) {
        n += WCGCGClearOne(m, c, TW);
        if (!WCGChatBarKeep(c) && ![c isKindOfClass:[UIVisualEffectView class]]) for (UIView *c2 in c.subviews) n += WCGCGClearOne(m, c2, TW);
    }
    // 输入栏往上到聊天页根视图之间整宽的容器、以及同层在它下面的整宽底条（安全区那截）
    UIView *child = tool;
    int lv = 0;
    for (UIView *A = tool.superview; A && lv < 4; A = A.superview, lv++) {
        if (A == iv || A.bounds.size.height >= iv.bounds.size.height * 0.6) break;
        if (A.bounds.size.width >= TW * 0.9 && WCGColorVisible(A.backgroundColor)) { WCGCGSave(m, A); A.backgroundColor = [UIColor clearColor]; n++; }
        child = A;
    }
    UIView *P = child.superview;
    if (P) for (UIView *c in P.subviews) {
        if (c == child || [c isKindOfClass:[UITableView class]] || c.frame.origin.y < child.frame.origin.y - 2 || c.bounds.size.height > child.bounds.size.height * 3) continue;
        if ([NSStringFromClass([c class]) containsString:@"Emoticon"] || [NSStringFromClass([c class]) containsString:@"Panel"]) continue;   // 表情 / 加号面板自己的底不碰
        n += WCGCGClearOne(m, c, TW);
    }
    if (n && gWCGCGLogN < 6) { gWCGCGLogN++; WCGDiagLog([NSString stringWithFormat:@"chat glass bar cleared n=%lu saved=%lu tool=%@", (unsigned long)n, (unsigned long)m.count, NSStringFromClass([tool class])]); }
}

// ================= 表格：往上伸到窗口顶、往下伸到输入栏底边 =================
// 记：base = 微信设的 frame，set = 我们设的；当前 frame 不等于 set 就当微信改过、重新以它为 base。inset 同理（加上的量按 adjustedContentInset 算，系统自动加的安全区部分扣掉）。
static UIView *WCGCGToolOf(UIViewController *vc) {
    Class tc = NSClassFromString(@"MMInputToolView");
    if (!tc || !vc.isViewLoaded) return nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[vc.view, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 800) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if ([x isKindOfClass:tc]) { if (x.window && !x.hidden) return x; continue; }
        if (d >= 7 || [x isKindOfClass:[UIScrollView class]]) continue;
        for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    return nil;
}
static UITableView *WCGCGTableOf(UIViewController *vc) {
    if (!vc.isViewLoaded) return nil;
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
static void WCGCGTableRestore(UITableView *tv) {
    NSMutableDictionary *st = objc_getAssociatedObject(tv, &kWCGCGTableKey);
    if (!st) return;
    CGRect set = [st[@"set"] CGRectValue], base = [st[@"base"] CGRectValue];
    if (CGRectEqualToRect(tv.frame, set) && !CGRectEqualToRect(set, base)) {
        CGFloat dy = base.origin.y - set.origin.y;
        tv.frame = base;
        tv.contentOffset = CGPointMake(tv.contentOffset.x, tv.contentOffset.y + dy);
    }
    UIEdgeInsets si = [st[@"setInset"] UIEdgeInsetsValue], bi = [st[@"baseInset"] UIEdgeInsetsValue];
    if (UIEdgeInsetsEqualToEdgeInsets(tv.contentInset, si)) tv.contentInset = bi;
    objc_setAssociatedObject(tv, &kWCGCGTableKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(tv, &kWCGCGTableMarkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gWCGChatGlassTouchedN) gWCGChatGlassTouchedN--;
    WCGDiagLog(@"chat glass table restored");
}
static void WCGCGTableApply(UITableView *tv, UIViewController *vc) {
    if (!tv.superview || !tv.window || !vc.isViewLoaded) return;
    UIView *sup = tv.superview;
    NSMutableDictionary *st = objc_getAssociatedObject(tv, &kWCGCGTableKey);
    if (!st) {
        st = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(tv, &kWCGCGTableKey, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGWeakBox *box = [WCGWeakBox new]; box.view = vc.view;
        objc_setAssociatedObject(tv, &kWCGCGTableMarkKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        gWCGChatGlassTouchedN++;
    }
    CGRect cur = tv.frame;
    BOOL ours = st[@"set"] && CGRectEqualToRect(cur, [st[@"set"] CGRectValue]);
    CGRect base = ours ? [st[@"base"] CGRectValue] : cur;
    UIEdgeInsets ci = tv.contentInset;
    BOOL oursIn = st[@"setInset"] && UIEdgeInsetsEqualToEdgeInsets(ci, [st[@"setInset"] UIEdgeInsetsValue]);
    UIEdgeInsets baseIn = oursIn ? [st[@"baseInset"] UIEdgeInsetsValue] : ci;
    if (!oursIn || !ours) {   // 重新以微信的状态为底：记下当时系统自动加的部分
        UIEdgeInsets adj = tv.adjustedContentInset;
        if (!ours) st[@"sys"] = [NSValue valueWithUIEdgeInsets:UIEdgeInsetsMake(adj.top - ci.top, 0, adj.bottom - ci.bottom, 0)];
    }
    UIEdgeInsets sys0 = [st[@"sys"] UIEdgeInsetsValue];
    // 目标：上 = 窗口顶，下 = 输入栏底边（都换到表格父视图坐标）
    CGFloat topT = [sup convertPoint:CGPointZero fromView:nil].y;
    WCGWeakBox *tb = st[@"tool"];   // 输入栏记着（滚动时每帧都会进来，不每次找）
    UIView *tool = tb.view;
    if (!tool || !tool.window || ![tool isDescendantOfView:vc.view]) {
        tool = WCGCGToolOf(vc);
        if (tool) { tb = [WCGWeakBox new]; tb.view = tool; st[@"tool"] = tb; }
    }
    CGFloat botT = CGRectGetMaxY(base);
    if (tool && tool.superview) {
        CGRect tr = [tool.superview convertRect:tool.frame toView:sup];
        if (CGRectGetMaxY(tr) > botT && tr.origin.y <= CGRectGetMaxY(base) + 8) botT = CGRectGetMaxY(tr);   // 输入栏紧挨着表格下面才伸
    }
    CGFloat et = MAX(0, CGRectGetMinY(base) - topT), eb = MAX(0, botT - CGRectGetMaxY(base));
    if (et > 200) et = 0;   // 不合理（表格不在顶上）：不往上伸
    CGRect want = CGRectMake(base.origin.x, base.origin.y - et, base.size.width, base.size.height + et + eb);
    // 可见区不变：adjusted.top = 原 adjusted.top + et → contentInset.top = baseIn.top + sys0.top + et − 现在系统加的
    UIEdgeInsets adjNow = tv.adjustedContentInset;
    UIEdgeInsets sysNow = UIEdgeInsetsMake(adjNow.top - ci.top, 0, adjNow.bottom - ci.bottom, 0);
    UIEdgeInsets wantIn = baseIn;
    wantIn.top = baseIn.top + sys0.top + et - sysNow.top;
    wantIn.bottom = baseIn.bottom + sys0.bottom + eb - sysNow.bottom;
    st[@"base"] = [NSValue valueWithCGRect:base];
    st[@"baseInset"] = [NSValue valueWithUIEdgeInsets:baseIn];
    BOOL changed = NO;
    if (!WCGRectNear(cur, want)) {
        CGFloat dy = cur.origin.y - want.origin.y;   // 往上伸了多少：内容在屏幕上保持不动（offset 跟着减）
        tv.frame = want;
        if (fabs(dy) > 0.5) tv.contentOffset = CGPointMake(tv.contentOffset.x, tv.contentOffset.y - dy);
        changed = YES;
    }
    st[@"set"] = [NSValue valueWithCGRect:tv.frame];
    if (fabs(ci.top - wantIn.top) > 0.5 || fabs(ci.bottom - wantIn.bottom) > 0.5) {
        BOOL atBottom = tv.contentOffset.y >= tv.contentSize.height - tv.bounds.size.height + adjNow.bottom - 2;
        tv.contentInset = wantIn;
        if (atBottom && tv.contentSize.height > tv.bounds.size.height) tv.contentOffset = CGPointMake(tv.contentOffset.x, tv.contentSize.height - tv.bounds.size.height + tv.adjustedContentInset.bottom);
        changed = YES;
    }
    st[@"setInset"] = [NSValue valueWithUIEdgeInsets:tv.contentInset];
    if (changed && gWCGCGLogN < 12) { gWCGCGLogN++; WCGDiagLog([NSString stringWithFormat:@"chat glass table et=%.0f eb=%.0f base=%@ frame=%@ inset=%@ tool=%d", et, eb, NSStringFromCGRect(base), NSStringFromCGRect(tv.frame), NSStringFromUIEdgeInsets(tv.contentInset), tool != nil]); }
}
// UITableView layoutSubviews 调（UIKitHooks.xm）：只管记过号的聊天页消息表格
void WCGChatGlassTableTick(UITableView *tv) {
    WCGWeakBox *box = objc_getAssociatedObject(tv, &kWCGCGTableMarkKey);
    if (!box) return;
    UIView *iv = box.view;
    UIViewController *vc = nil;
    for (UIResponder *r = iv; r && !vc; r = r.nextResponder) if ([r isKindOfClass:[UIViewController class]]) vc = (UIViewController *)r;
    if (!WCGChatGlassEnabled() || !vc || WCGSearchEmbedChatHostFor(tv)) { WCGCGTableRestore(tv); return; }
    @try { WCGCGTableApply(tv, vc); } @catch (__unused NSException *e) {}
}

// ================= 顶部：透明导航栏 + 按钮后面的玻璃 + 顶部灰条 =================
static UINavigationBarAppearance *WCGCGClearAppearance(void) {
    UINavigationBarAppearance *a = [UINavigationBarAppearance new];
    [a configureWithTransparentBackground];
    a.shadowColor = [UIColor clearColor];
    return a;
}
static NSMutableDictionary *WCGCGVCSaved(UIViewController *vc, BOOL create) {
    NSMutableDictionary *d = objc_getAssociatedObject(vc, &kWCGCGVCSavedKey);
    if (!d && create) { d = [NSMutableDictionary dictionary]; objc_setAssociatedObject(vc, &kWCGCGVCSavedKey, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC); gWCGChatGlassTouchedN++; }
    return d;
}
static UIVisualEffectView *WCGCGGlassIn(UIView *host, CGRect fr, CGFloat r) {
    UIVisualEffectView *g = nil;
    for (UIView *s in host.subviews) if (s.tag == kWCGTagNavGlass && [s isKindOfClass:[UIVisualEffectView class]]) { g = (UIVisualEffectView *)s; break; }
    if (!g) {
        g = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        g.tag = kWCGTagNavGlass; g.userInteractionEnabled = NO; g.clipsToBounds = YES;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        g.layer.borderWidth = 0.5;
        [host insertSubview:g atIndex:0];
    } else if (host.subviews.firstObject != g) [host sendSubviewToBack:g];
    g.layer.borderColor = [WCGSearchTileBorder() resolvedColorWithTraitCollection:host.traitCollection].CGColor;
    WCGSetFrameIfNeeded(g, fr);
    if (fabs(g.layer.cornerRadius - r) > 0.1) g.layer.cornerRadius = r;
    return g;
}
static NSUInteger WCGCGStripNavGlass(UIView *root) {
    NSUInteger n = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < 600) {
        UIView *x = q[i++];
        for (UIView *s in [x.subviews copy]) { if (s.tag == kWCGTagNavGlass) { [s removeFromSuperview]; n++; } else [q addObject:s]; }
    }
    return n;
}
// 一个按钮 / 标题后面的玻璃：窄的圆（≥36），宽的胶囊；按钮自己剪裁时放到它父视图里、它的下面
static BOOL WCGCGGlassBehind(UIView *v, CGRect content) {
    if (!v.window || v.hidden || v.alpha < 0.01 || content.size.width < 4) return NO;
    CGFloat h = MAX(36, MIN(content.size.height + 8, 40));
    CGFloat w = content.size.width <= 40 ? h : content.size.width + 20;
    CGRect fr = CGRectMake(CGRectGetMidX(content) - w / 2.0, CGRectGetMidY(content) - h / 2.0, w, h);
    if (!v.clipsToBounds) { WCGCGGlassIn(v, fr, h / 2.0); return YES; }
    UIView *sup = v.superview;
    if (!sup) return NO;
    WCGCGGlassIn(sup, [v convertRect:fr toView:sup], h / 2.0);
    UIView *g = nil;
    for (UIView *s in sup.subviews) if (s.tag == kWCGTagNavGlass) g = s;
    if (g && [sup.subviews indexOfObject:g] > [sup.subviews indexOfObject:v]) [sup insertSubview:g belowSubview:v];
    return YES;
}
// 标题：titleView 里看得见的标签的并集
static CGRect WCGCGTitleContent(UIView *tv) {
    CGRect u = CGRectNull;
    NSMutableArray *q = [NSMutableArray arrayWithObject:tv];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01 || x.tag == kWCGTagNavGlass) continue;
        if ([x isKindOfClass:[UILabel class]] && ((UILabel *)x).text.length) { u = CGRectUnion(u, [x convertRect:x.bounds toView:tv]); continue; }
        if ([x isKindOfClass:[UIImageView class]] && x != tv && x.bounds.size.width <= 24) { u = CGRectUnion(u, [x convertRect:x.bounds toView:tv]); continue; }   // 免打扰等小图标
        [q addObjectsFromArray:x.subviews];
    }
    return CGRectIsNull(u) ? CGRectZero : CGRectIntersection(u, CGRectInset(tv.bounds, -8, -8));
}
static void WCGCGNavApply(UIViewController *vc) {
    UINavigationController *nav = vc.navigationController;
    if (!nav || nav.topViewController != vc || nav.navigationBarHidden) return;
    NSMutableDictionary *sv = WCGCGVCSaved(vc, YES);
    UINavigationItem *it = vc.navigationItem;
    if (!sv[@"app"]) {
        sv[@"app"] = @[it.standardAppearance ?: [NSNull null], it.scrollEdgeAppearance ?: [NSNull null], it.compactAppearance ?: [NSNull null]];
        UINavigationBarAppearance *a = WCGCGClearAppearance();
        it.standardAppearance = a; it.scrollEdgeAppearance = a; it.compactAppearance = a;
    }
    UINavigationBar *bar = nav.navigationBar;
    CGFloat W = bar.bounds.size.width;
    NSUInteger left = 0, right = 0;
    NSMutableString *dump = gWCGCGLogN < 12 && !sv[@"logged"] ? [NSMutableString string] : nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[bar, @0]];
    NSUInteger i = 0;
    UIView *titleV = it.titleView.window ? it.titleView : nil;
    while (i < q.count && i < 600) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag == kWCGTagNavGlass || x.hidden || x.alpha < 0.01) continue;
        if (titleV && x == titleV) continue;
        if ([x isKindOfClass:[UIControl class]] && x.userInteractionEnabled) {
            CGRect r = [x convertRect:x.bounds toView:bar];
            if (r.size.height >= 20 && r.size.height <= 54 && r.size.width >= 20 && r.size.width <= W * 0.45) {
                BOOL l = CGRectGetMidX(r) < W * 0.35, rt = CGRectGetMidX(r) > W * 0.65;
                if ((l || rt) && WCGCGGlassBehind(x, x.bounds)) { if (l) left++; else right++; }
                if (dump && dump.length < 600) [dump appendFormat:@" %@%@", NSStringFromClass([x class]), NSStringFromCGRect(r)];
            }
            continue;
        }
        if (d < 7) for (UIView *s in x.subviews) [q addObject:@[s, @(d + 1)]];
    }
    BOOL title = titleV && WCGCGGlassBehind(titleV, WCGCGTitleContent(titleV));
    if (!sv[@"nav"]) { NSHashTable *nh = [NSHashTable weakObjectsHashTable]; [nh addObject:nav]; sv[@"nav"] = nh; }   // viewDidDisappear 时 navigationController 可能已经是 nil
    if (dump) {
        sv[@"logged"] = @YES;
        WCGDiagLog([NSString stringWithFormat:@"chat glass nav left=%lu right=%lu title=%@(%d) bar=%@ ctrls=%@", (unsigned long)left, (unsigned long)right,
            titleV ? NSStringFromClass([titleV class]) : @"none", title, NSStringFromClass([bar class]), dump.length ? dump : @"-"]);
    }
}
// 顶部那条灰色模糊（聊天页视图顶上整宽、高 30–160 的 UIVisualEffectView）藏掉，记着
static void WCGCGBandApply(UIViewController *vc) {
    UIView *iv = vc.view;
    CGFloat W = iv.bounds.size.width;
    NSMutableDictionary *sv = WCGCGVCSaved(vc, YES);
    NSHashTable *hid = sv[@"band"];
    if (!hid) { hid = [NSHashTable weakObjectsHashTable]; sv[@"band"] = hid; }
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[iv, @0]];
    NSUInteger i = 0, n = 0;
    while (i < q.count && i < 400) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if ([x isKindOfClass:[UIScrollView class]] || (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagNavGlass)) continue;
        if (x != iv && [x isKindOfClass:[UIVisualEffectView class]]) {
            CGRect r = [x convertRect:x.bounds toView:iv];
            if (!x.hidden && r.origin.y <= 4 && r.size.width >= W * 0.8 && r.size.height >= 30 && r.size.height <= 160) { x.hidden = YES; [hid addObject:x]; n++; }
            continue;
        }
        if (d < 3) for (UIView *s in x.subviews) [q addObject:@[s, @(d + 1)]];
    }
    if (n && gWCGCGLogN < 12) { gWCGCGLogN++; WCGDiagLog([NSString stringWithFormat:@"chat glass top band hidden n=%lu", (unsigned long)n]); }
}
static void WCGCGVCRestore(UIViewController *vc) {
    NSMutableDictionary *sv = WCGCGVCSaved(vc, NO);
    if (!sv) return;
    NSArray *app = sv[@"app"];
    if (app.count == 3) {
        UINavigationItem *it = vc.navigationItem;
        it.standardAppearance = app[0] == [NSNull null] ? nil : app[0];
        it.scrollEdgeAppearance = app[1] == [NSNull null] ? nil : app[1];
        it.compactAppearance = app[2] == [NSNull null] ? nil : app[2];
    }
    for (UIView *x in [(NSHashTable *)sv[@"band"] allObjects]) x.hidden = NO;
    UINavigationBar *bar = vc.navigationController.navigationBar;
    NSUInteger g = bar ? WCGCGStripNavGlass(bar) : 0;
    UITableView *tv = WCGCGTableOf(vc);
    if (tv) WCGCGTableRestore(tv);
    objc_setAssociatedObject(vc, &kWCGCGVCSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gWCGChatGlassTouchedN) gWCGChatGlassTouchedN--;
    WCGDiagLog([NSString stringWithFormat:@"chat glass restored vc=%p navGlass=%lu", (__bridge void *)vc, (unsigned long)g]);
}
static void WCGCGLayout(UIViewController *vc) {
    if (!vc.isViewLoaded || !vc.view.window) return;
    if (!WCGChatGlassEnabled() || WCGSearchEmbedChatHostFor(vc.view)) { WCGCGVCRestore(vc); return; }
    if ([vc.parentViewController isKindOfClass:[WCGSearchCardHost class]]) { WCGCGVCRestore(vc); return; }   // 查找面板卡片里的聊天页不碰（它有自己的样子）
    @try { WCGCGNavApply(vc); } @catch (__unused NSException *e) {}
    @try { WCGCGBandApply(vc); } @catch (__unused NSException *e) {}
    @try { UITableView *tv = WCGCGTableOf(vc); if (tv) WCGCGTableApply(tv, vc); } @catch (__unused NSException *e) {}
}

// ---------- 运行时钩子（开关开着才装，只装一次）----------
static IMP WCGCGOrigFor(id self, SEL _cmd) {
    for (Class c = object_getClass(self); c; c = class_getSuperclass(c)) {
        NSValue *v = gWCGCGOrig[[NSString stringWithFormat:@"%s|%s", class_getName(c), sel_getName(_cmd)]];
        if (v) return (IMP)v.pointerValue;
    }
    return NULL;
}
static void WCGCGHookLayout(UIViewController *self, SEL _cmd) {
    IMP o = WCGCGOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL))o)(self, _cmd);
    if (WCGChatGlassEnabled() || objc_getAssociatedObject(self, &kWCGCGVCSavedKey)) { @try { WCGCGLayout(self); } @catch (__unused NSException *e) {} }
}
static void WCGCGHookWillAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    IMP o = WCGCGOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL, BOOL))o)(self, _cmd, animated);
    if (!WCGChatGlassEnabled()) return;
    __weak UIViewController *ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{ UIViewController *s = ws; if (s) { @try { WCGCGLayout(s); } @catch (__unused NSException *e) {} } });
}
static void WCGCGHookDidDisappear(UIViewController *self, SEL _cmd, BOOL animated) {
    IMP o = WCGCGOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL, BOOL))o)(self, _cmd, animated);
    // 导航栏是共用的：离开聊天页后，栈顶不是聊天页就把我们垫的玻璃拿掉（返回按钮等视图可能被别的页复用）
    @try {
        NSDictionary *sv = objc_getAssociatedObject(self, &kWCGCGVCSavedKey);
        UINavigationController *nav = self.navigationController ?: (UINavigationController *)[(NSHashTable *)sv[@"nav"] anyObject];
        if (nav && !WCGSearchIsChatVC(nav.topViewController)) WCGCGStripNavGlass(nav.navigationBar);
    } @catch (__unused NSException *e) {}
}
void WCGChatGlassInstall(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ WCGChatGlassInstall(); }); return; }
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gWCGCGOrig = [NSMutableDictionary dictionary];
        Class c = NSClassFromString(@"BaseMsgContentViewController");
        NSMutableArray *done = [NSMutableArray array];
        for (NSArray *e in @[@[@"viewDidLayoutSubviews", @2], @[@"viewWillAppear:", @3], @[@"viewDidDisappear:", @3]]) {
            SEL sel = NSSelectorFromString(e[0]);
            Method m = c ? class_getInstanceMethod(c, sel) : NULL;
            char rt[8] = {0};
            if (m) method_getReturnType(m, rt, sizeof(rt));
            if (!m || rt[0] != 'v' || method_getNumberOfArguments(m) != [e[1] unsignedIntValue]) continue;
            IMP rep = [e[0] isEqualToString:@"viewDidLayoutSubviews"] ? (IMP)WCGCGHookLayout : ([e[0] isEqualToString:@"viewWillAppear:"] ? (IMP)WCGCGHookWillAppear : (IMP)WCGCGHookDidDisappear);
            IMP orig = NULL;
            MSHookMessageEx(c, sel, rep, &orig);
            if (!orig) continue;
            gWCGCGOrig[[NSString stringWithFormat:@"%s|%@", class_getName(c), e[0]]] = [NSValue valueWithPointer:(const void *)orig];
            [done addObject:e[0]];
        }
        WCGDiagLog([NSString stringWithFormat:@"chat glass hooks: %@", done.count ? [done componentsJoinedByString:@","] : @"none"]);
    });
}
