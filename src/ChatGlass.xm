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
// 0.1-1：顶部改成藏掉微信的 WCCustomNavigationBar + 聊天页上我们自己的浮层（见下面「顶部（0.1-1 重做）」）；底部门槛给出原因、
//        聊天页布局时自己找输入栏装玻璃（0.1-0 设备上 glassOn=0）。
// 0.1-2b：浮层下面残留的整宽细线藏掉（WCGCGHairApply）；标题胶囊铺满 ‹ 和右边按钮之间、字号最小缩到 75%、还放不下就名字跑马灯、人数固定在右边。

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
    Class cc = WCGClsBaseMsgVC();
    if (!cc) return nil;
    id vc = nil;
    @try { if ([tool respondsToSelector:@selector(baseMsgContentViewController)]) vc = [(MMInputToolView *)tool baseMsgContentViewController]; } @catch (__unused NSException *e) { vc = nil; }
    if ([vc isKindOfClass:cc]) return vc;
    return WCGChatVCOfView(tool);   // 0.1-2n：共用
}
// 输入栏在普通聊天页里（不在查找面板的卡片里）
// 0.1-1：0.1-0 设备上底部玻璃一次都没装上（input audit glassOn=0），这里不说原因。改成按条件逐个给出「为什么不」（诊断里每种原因记一次），
// 聊天页还可以用 0.1-1 聊天页布局时记在输入栏上的那个（kWCGCGToolChatKey，不只靠输入栏的 baseMsgContentViewController / 响应链）。
static char kWCGCGToolChatKey;   // 输入栏上：0.1-1 聊天页布局时找到它的那个聊天页视图（弱引用盒子）
static NSString *WCGChatGlassToolWhyNot(UIView *tool) {
    if (!WCGChatGlassEnabled()) return @"off";
    if (!tool.window) return @"noWindow";
    if (tool.hidden) return @"hidden";
    if (WCGSearchEmbedChatHostFor(tool)) return @"embedHost";
    if (WCGChatInputLiveEmbed(tool)) return @"liveEmbed";
    WCGWeakBox *box = objc_getAssociatedObject(tool, &kWCGCGToolChatKey);
    UIView *mv = box.view;
    if (mv.window && [tool isDescendantOfView:mv]) {
        UIViewController *mvc = WCGOwnerVCOf(mv);   // 0.1-2n：共用
        if ([mvc.parentViewController isKindOfClass:[WCGSearchCardHost class]]) return @"cardHost";
        return nil;
    }
    UIViewController *vc = WCGCGChatOfTool(tool);
    if (!vc) return @"noChatVC";
    if (!vc.isViewLoaded) return @"notLoaded";
    if (![tool isDescendantOfView:vc.view]) return [NSString stringWithFormat:@"notInVC(%@)", NSStringFromClass([vc class])];
    if ([vc.parentViewController isKindOfClass:[WCGSearchCardHost class]]) return @"cardHost";
    return nil;
}
BOOL WCGChatGlassWantsTool(UIView *tool) {
    NSString *why = WCGChatGlassToolWhyNot(tool);
    if (why && ![why isEqualToString:@"off"]) {
        static NSMutableSet *logged = nil;
        if (!logged) logged = [NSMutableSet set];
        NSString *k = [why hasPrefix:@"notInVC"] ? @"notInVC" : why;
        if (![logged containsObject:k] && logged.count < 10) { [logged addObject:k]; WCGDiagLog([NSString stringWithFormat:@"chat glass gate no why=%@ tool=%@", why, NSStringFromClass([tool class])]); }
    }
    return why == nil;
}

// ================= 底部：输入栏灰底 =================
static void WCGCGSave(NSMapTable *m, UIView *x) {
    if ([m objectForKey:x]) return;
    [m setObject:@{@"c": x.backgroundColor ?: [NSNull null], @"h": @(x.hidden), @"l": x.layer.backgroundColor ? (id)[UIColor colorWithCGColor:x.layer.backgroundColor] : [NSNull null]} forKey:x];
}
static NSUInteger WCGCGClearOne(NSMapTable *m, UIView *x, CGFloat refW) {
    if (WCGChatBarKeep(x) || x.bounds.size.width < refW * 0.9) return 0;
    if (x.tag == kWCGTagEdgeBlur || x.superview.tag == kWCGTagEdgeBlur) return 0;   // 0.1-2e：我们的渐变模糊不清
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
static void WCGCGEdgeBlurUpdate(UIViewController *vc);   // 0.1-2e 第 6 项
void WCGChatGlassBarHook(UIView *tool) {
    NSMapTable *m = objc_getAssociatedObject(tool, &kWCGCGBarSavedKey);
    if (!WCGChatGlassWantsTool(tool)) {
        if (m.count) { WCGCGRestoreMap(m); if (gWCGChatGlassTouchedN) gWCGChatGlassTouchedN--; objc_setAssociatedObject(tool, &kWCGCGBarSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(tool, &kWCGCGBarSavedKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); gWCGChatGlassTouchedN++; }
    WCGWeakBox *cbox = objc_getAssociatedObject(tool, &kWCGCGToolChatKey);   // 0.1-1：聊天页布局时记的优先
    UIView *iv = (cbox.view && [tool isDescendantOfView:cbox.view]) ? cbox.view : WCGCGChatOfTool(tool).view;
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
        if (WCGClassNameHas([c class], @"Emoticon", 0) || WCGClassNameHas([c class], @"Panel", 0)) continue;   // 表情 / 加号面板自己的底不碰
        n += WCGCGClearOne(m, c, TW);
    }
    if (n && gWCGCGLogN < 6) { gWCGCGLogN++; WCGDiagLog([NSString stringWithFormat:@"chat glass bar cleared n=%lu saved=%lu tool=%@", (unsigned long)n, (unsigned long)m.count, NSStringFromClass([tool class])]); }
    if (WCGEdgeBlurEnabled()) { UIViewController *cvc = WCGCGChatOfTool(tool); if (cvc) { @try { WCGCGEdgeBlurUpdate(cvc); } @catch (__unused NSException *e) {} } }   // 0.1-2e 第 6 项：输入栏重排（键盘 / 面板）时底部模糊跟上
}

// ================= 表格：往上伸到窗口顶、往下伸到输入栏底边 =================
// 记：base = 微信设的 frame，set = 我们设的；当前 frame 不等于 set 就当微信改过、重新以它为 base。inset 同理（加上的量按 adjustedContentInset 算，系统自动加的安全区部分扣掉）。
static UIView *WCGCGToolOf(UIViewController *vc) {
    Class tc = WCGClsInputTool();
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
    if (tool) wantIn.bottom += WCGInGrowExtra(tool);   // 0.1-2h：输入框长高（容器往上长）多出来的
    // 0.1-1：我们的浮层在的时候，可见区从浮层底边开始（消息滚上去从玻璃后面透出来）
    NSDictionary *vsv = objc_getAssociatedObject(vc, &kWCGCGVCSavedKey);
    NSNumber *ovB = vsv[@"ovB"];
    if (ovB && et > 0) {
        CGFloat ovBSup = [sup convertPoint:CGPointMake(0, ovB.doubleValue) fromView:nil].y;
        CGFloat adjTop = ovBSup - want.origin.y;
        if (adjTop > 0 && adjTop < 200) wantIn.top = adjTop - sysNow.top;
    }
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
static void WCGCGHairScrollTick(UIViewController *vc);   // 0.1-2d 第 3 项
static void WCGCGPinBarApply(UIViewController *vc, NSMutableDictionary *sv);   // 0.1-2e 第 4 项
void WCGChatGlassTableTick(UITableView *tv) {
    WCGWeakBox *box = objc_getAssociatedObject(tv, &kWCGCGTableMarkKey);
    if (!box) return;
    UIView *iv = box.view;
    UIViewController *vc = WCGOwnerVCOf(iv);   // 0.1-2n：共用
    if (!WCGChatGlassEnabled() || !vc || WCGSearchEmbedChatHostFor(tv)) { WCGCGTableRestore(tv); return; }
    @try { WCGCGTableApply(tv, vc); } @catch (__unused NSException *e) {}
    @try { WCGCGHairScrollTick(vc); } @catch (__unused NSException *e) {}   // 0.1-2d：滚动（表格每帧 layoutSubviews）时细线再藏
}

static NSMutableDictionary *WCGCGVCSaved(UIViewController *vc, BOOL create) {
    NSMutableDictionary *d = objc_getAssociatedObject(vc, &kWCGCGVCSavedKey);
    if (!d && create) { d = [NSMutableDictionary dictionary]; objc_setAssociatedObject(vc, &kWCGCGVCSavedKey, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC); gWCGChatGlassTouchedN++; }
    return d;
}
// ================= 顶部（0.1-1 重做）：藏掉微信自己的导航栏，聊天页上盖我们的浮层 =================
// 0.1-0 设备诊断：微信用的是自己的 WCCustomNavigationBar（nav.navigationBar 的类），透明外观不起作用，栏里也找不到 UIControl（ctrls=-），
// 按钮后面垫玻璃全落空；表格又伸到了栏下面，消息在原来的标题 / 返回 / 搜索 / … 后面透出来，看着像坏了。
// 0.1-1：开关开着、聊天页是导航栈顶时：
//   1) 导航栏（nav.navigationBar，和聊天页视图 3 层内顶边 ≤ 4、类名含 NavigationBar 的整宽视图）alpha 设 0（原值记着；alpha 0 不接触摸），
//      viewWillDisappear: 时跟着转场换回原值（取消的右滑返回在 completion 里再藏），关掉开关 / 进查找面板卡片也换回。
//   2) 聊天页视图最上面加我们的浮层（tag kWCGTagChatOverlay，点空白处穿透到下面的表格）：顶部安全区下面一排
//      左 ‹ 玻璃圆 → 原来的返回（leftBarButtonItems 里第一个有动作的 → 栏里最左的有 target 的控件 → popViewControllerAnimated:）；
//      中间玻璃胶囊：MMTitleView 里看得见的标签（大字一行 = 群名 + 「(22)」人数，名字过长截掉保留人数；小字一行 = 副标题），
//      点 → 原 titleView 是控件就 sendActions，有点按手势就调它的 target/action，都没有就不动；
//      右边 🔍 玻璃圆（聊天页搜索按钮开关开着才有）→ 我们的聊天页搜索（WCGFeatureHelper onChatSearchTap:，和装的搜索按钮同一个动作）；
//      … 玻璃圆 → rightBarButtonItems 里不是我们搜索按钮的第一个（WCGSearchItemFire）→ 栏里最右的 UIButton sendActions。
//      标题每秒看一次（「对方正在输入」之类会变）。右滑返回是导航控制器自己的手势，不受影响。
//   3) 消息表格照 0.1-0 伸到窗口顶，但 contentInset.top 改成让可见区从浮层底边开始（消息滚上去从玻璃后面透出来）。
//   诊断：每次启动第一次进聊天页记一次导航栏子树（类、frame、按钮的 target/action、手势数）+ 左右 item（`chat glass bar tree`），
//   `chat glass overlay on bar= ovB= back= more= search=`、`chat glass tap back/title/search/more via=`。
// 没有调用猜的微信方法：返回 / … 走的是导航项里微信自己的 target/action 或控件的 sendActions。
static BOOL gWCGCGBarTreeLogged = NO;
static NSString *WCGCGActionsOf(UIView *x) {
    NSMutableString *s = [NSMutableString string];
    if ([x isKindOfClass:[UIControl class]]) {
        UIControl *c = (UIControl *)x;
        for (id t in c.allTargets) {
            NSArray *acts = [c actionsForTarget:t forControlEvent:UIControlEventTouchUpInside];
            [s appendFormat:@" tgt=%@:%@", NSStringFromClass([t class]), acts.count ? [acts componentsJoinedByString:@","] : @"-"];
        }
    }
    if (x.gestureRecognizers.count) [s appendFormat:@" gr=%lu", (unsigned long)x.gestureRecognizers.count];
    return s;
}
static NSString *WCGCGItemDesc(UIBarButtonItem *it) {
    return [NSString stringWithFormat:@"{tag=%ld title=%@ tgt=%@ act=%@ cv=%@}", (long)it.tag, it.title ?: @"-", it.target ? NSStringFromClass([it.target class]) : @"-",
        it.action ? NSStringFromSelector(it.action) : @"-", it.customView ? NSStringFromClass([it.customView class]) : @"-"];
}
// 一次性诊断：导航栏子树（成功也记，每次启动一次）
static void WCGCGBarTreeDump(UIView *bar, UIViewController *vc) {
    if (gWCGCGBarTreeLogged || !bar) return;
    gWCGCGBarTreeLogged = YES;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"chat glass bar tree %@%@:", NSStringFromClass([bar class]), NSStringFromCGRect(bar.frame)];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[bar, @0]];
    int n = 0, gd = 0;
    while (st.count && n < 70 && gd++ < 1500 && ms.length < 5000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != bar) {
            n++;
            NSString *txt = [x isKindOfClass:[UILabel class]] ? ((UILabel *)x).text : ([x isKindOfClass:[UIButton class]] ? [(UIButton *)x currentTitle] : nil);
            [ms appendFormat:@"\n  %*s%@%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:bar]),
                x.hidden ? @" H" : @"", x.alpha < 0.01 ? @" A0" : @"", txt.length ? [NSString stringWithFormat:@" \"%@\"", txt] : @"", WCGCGActionsOf(x)];
        }
        if (d < 8) for (UIView *c in [x.subviews reverseObjectEnumerator]) [st addObject:@[c, @(d + 1)]];
    }
    UINavigationItem *it = vc.navigationItem;
    [ms appendString:@"\n  left:"];
    for (UIBarButtonItem *b in it.leftBarButtonItems) [ms appendFormat:@" %@", WCGCGItemDesc(b)];
    [ms appendString:@"\n  right:"];
    for (UIBarButtonItem *b in it.rightBarButtonItems) [ms appendFormat:@" %@", WCGCGItemDesc(b)];
    [ms appendFormat:@"\n  titleView=%@ hidesBack=%d", it.titleView ? NSStringFromClass([it.titleView class]) : @"nil", it.hidesBackButton];
    WCGDiagLog(ms);
}
// 浮层：点到它自己（按钮之间的空白）就穿透到下面
@interface WCGCGOverlay : UIView
@property (nonatomic, weak) UIViewController *chat;
@property (nonatomic, strong) UIButton *back, *search, *more;
@property (nonatomic, strong) UIControl *titlePill;
@property (nonatomic, strong) UIVisualEffectView *titleGlass;
@property (nonatomic, strong) UILabel *titleLabel, *subLabel;
@property (nonatomic, strong) NSTimer *titleTimer;
@property (nonatomic, copy) NSString *titleSig;
@property (nonatomic, strong) UIView *nameClip;            // 0.1-2b：名字的剪裁框（跑马灯在里面移动）
@property (nonatomic, strong) UILabel *nameLabel, *tailLabel;   // 0.1-2b：名字 / 人数「(22)」（人数固定在右边）
@property (nonatomic, assign) BOOL marquee;                // 0.1-2b：名字放不下、正在跑马灯
@property (nonatomic, assign) CGFloat marqueeDist;
@property (nonatomic, strong) UIView *rightCap;               // 0.1-2c：🔍 和 … 合成一个玻璃胶囊（容器，两个按钮在里面左右各一半）
@property (nonatomic, strong) UIVisualEffectView *rightGlass;
@property (nonatomic, strong) UIVisualEffectView *navCtr;     // 0.1-4f 第 2 项：‹ / 标题胶囊 / 右胶囊的玻璃都在这个常驻 UIGlassContainerEffect 容器里（没有 = nil，玻璃留在各自按钮里）
@property (nonatomic, strong) UIVisualEffectView *backGlass;
@end
static void WCGCGOverlayRefreshTitle(WCGCGOverlay *ov);
static void WCGCGMoreAvatarApply(WCGCGOverlay *ov);   // 0.1-2i 第 6 项
static void WCGCGBackBadgeApply(WCGCGOverlay *ov);    // 0.1-2k 第 8 项
@implementation WCGCGOverlay
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *h = [super hitTest:p withEvent:e];
    return h == self ? nil : h;
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self.titleTimer invalidate];
    self.titleTimer = nil;
    if (!self.window) return;
    __weak WCGCGOverlay *ws = self;
    self.titleTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
        WCGCGOverlay *s = ws;
        if (!s || !s.window) { [t invalidate]; return; }
        if ([UIApplication sharedApplication].applicationState == UIApplicationStateBackground) return;   // 0.1-2n：微信在后台时看不见，不刷（回前台下一秒照常）
        @try { WCGCGOverlayRefreshTitle(s); } @catch (__unused NSException *e) {}
        @try { WCGCGMoreAvatarApply(s); } @catch (__unused NSException *e) {}   // 0.1-2i：头像没取到时每秒重试（节流见函数里）
        @try { WCGCGBackBadgeApply(s); } @catch (__unused NSException *e) {}   // 0.1-2k 第 8 项：未读数每秒对一次
    }];
}
@end
static UIView *WCGCGFindBar(UIViewController *vc) {
    UINavigationController *nav = vc.navigationController;
    if (nav && !nav.navigationBarHidden) return nav.navigationBar;
    return nil;
}
// 点按手势的 target/action（私有 _targets，@try）
static BOOL WCGCGFireTapGR(UIView *v) {
    for (UIGestureRecognizer *g in v.gestureRecognizers) {
        if (![g isKindOfClass:[UITapGestureRecognizer class]] || !g.enabled) continue;
        if (WCGGRFireTargets(g)) return YES;   // 0.1-2n：共用
    }
    return NO;
}
// 栏里按水平位置找控件：left = 最左 / 否则最右；只要有 target 或手势的
static UIControl *WCGCGBarControl(UIView *bar, BOOL left) {
    if (!bar) return nil;
    UIControl *best = nil; CGFloat bx = left ? CGFLOAT_MAX : -CGFLOAT_MAX;
    NSMutableArray *q = [NSMutableArray arrayWithObject:bar];
    NSUInteger i = 0;
    CGFloat W = bar.bounds.size.width;
    while (i < q.count && i < 800) {
        UIView *x = q[i++];
        if (x != bar && x.hidden) continue;
        if ([x isKindOfClass:[UIControl class]] && x != bar && (((UIControl *)x).allTargets.count || x.gestureRecognizers.count)) {
            CGRect r = [x convertRect:x.bounds toView:bar];
            CGFloat mx = CGRectGetMidX(r);
            if (r.size.width <= W * 0.45 && ((left && mx < W * 0.4 && mx < bx) || (!left && mx > W * 0.6 && mx > bx))) { bx = mx; best = (UIControl *)x; }
        }
        [q addObjectsFromArray:x.subviews];
    }
    return best;
}
// 0.1-3a：聊天页右上「…」（微信自己的：rightBarButtonItems 里不是我们搜索按钮的第一个 → 它的 target/action / 自定义视图；
//   没有 = 导航栏里最右的按钮 sendActions / 点按手势）。返回走的哪条路，没找到 = nil。玻璃浮层的 more: 和长按标题菜单共用。
NSString *WCGChatFireMore(UIViewController *vc) {
    if (!vc) return nil;
    NSString *via = nil;
    @try {
        for (UIBarButtonItem *it in vc.navigationItem.rightBarButtonItems) {
            if (it.tag == kWCGTagChatSearchBtn || !WCGSearchItemHasAction(it, nil)) continue;
            WCGSearchItemFire(it); via = [NSString stringWithFormat:@"rightItem:%@", it.action ? NSStringFromSelector(it.action) : @"cv"]; break;
        }
        if (!via) {
            UIControl *c = WCGCGBarControl(WCGCGFindBar(vc), NO);
            if ([c isKindOfClass:[UIButton class]] && c.allTargets.count) { [c sendActionsForControlEvents:UIControlEventTouchUpInside]; via = [NSString stringWithFormat:@"barBtn:%@", NSStringFromClass([c class])]; }
            else if (c && WCGCGFireTapGR(c)) via = [NSString stringWithFormat:@"barGR:%@", NSStringFromClass([c class])];
        }
    } @catch (NSException *e) { via = nil; WCGDiagLog([NSString stringWithFormat:@"chat more fire EXC %@", e.reason]); }
    return via;
}
@interface WCGCGActions : NSObject
+ (instancetype)shared;
- (void)back:(UIButton *)b;
- (void)title:(UIControl *)b;
- (void)search:(UIButton *)b;
- (void)more:(UIButton *)b;
@end
static UIViewController *WCGCGChatOfOverlayCtl(UIView *b) {
    for (UIView *x = b; x; x = x.superview) if ([x isKindOfClass:[WCGCGOverlay class]]) return ((WCGCGOverlay *)x).chat;
    return nil;
}
@implementation WCGCGActions
+ (instancetype)shared { static WCGCGActions *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGCGActions new]; }); return s; }
- (void)back:(UIButton *)b {
    UIViewController *vc = WCGCGChatOfOverlayCtl(b);
    if (!vc) return;
    NSString *via = nil;
    @try {
        for (UIBarButtonItem *it in vc.navigationItem.leftBarButtonItems) if (WCGSearchItemHasAction(it, nil)) { WCGSearchItemFire(it); via = @"leftItem"; break; }
        if (!via) {
            UIControl *c = WCGCGBarControl(WCGCGFindBar(vc), YES);
            if (c.allTargets.count) { [c sendActionsForControlEvents:UIControlEventTouchUpInside]; via = [NSString stringWithFormat:@"barCtl:%@", NSStringFromClass([c class])]; }
            else if (c && WCGCGFireTapGR(c)) via = [NSString stringWithFormat:@"barGR:%@", NSStringFromClass([c class])];
        }
        if (!via && vc.navigationController.viewControllers.count > 1) { [vc.navigationController popViewControllerAnimated:YES]; via = @"pop"; }
    } @catch (NSException *e) { via = [NSString stringWithFormat:@"EXC %@", e.reason]; }
    WCGDiagLog([NSString stringWithFormat:@"chat glass tap back via=%@", via ?: @"none"]);
}
- (void)title:(UIControl *)b {
    UIViewController *vc = WCGCGChatOfOverlayCtl(b);
    UIView *tv = vc.navigationItem.titleView;
    NSString *via = nil;
    @try {
        if ([tv isKindOfClass:[UIControl class]] && ((UIControl *)tv).allTargets.count) { [(UIControl *)tv sendActionsForControlEvents:UIControlEventTouchUpInside]; via = @"control"; }
        if (!via && tv) {
            NSMutableArray *q = [NSMutableArray arrayWithObject:@[tv, @0]];
            NSUInteger i = 0;
            while (i < q.count && i < 60 && !via) {
                NSArray *e = q[i++];
                UIView *x = e[0]; int d = [e[1] intValue];
                if (x != tv && [x isKindOfClass:[UIControl class]] && ((UIControl *)x).allTargets.count) { [(UIControl *)x sendActionsForControlEvents:UIControlEventTouchUpInside]; via = [NSString stringWithFormat:@"subctl:%@", NSStringFromClass([x class])]; break; }
                if (WCGCGFireTapGR(x)) { via = [NSString stringWithFormat:@"gr:%@", NSStringFromClass([x class])]; break; }
                if (d < 2) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
            }
        }
    } @catch (NSException *e) { via = [NSString stringWithFormat:@"EXC %@", e.reason]; }
    WCGDiagLog([NSString stringWithFormat:@"chat glass tap title via=%@ tv=%@", via ?: @"none(no action)", tv ? NSStringFromClass([tv class]) : @"nil"]);
}
- (void)search:(UIButton *)b {
    UIViewController *vc = WCGCGChatOfOverlayCtl(b);
    if (!vc) return;
    gWCGSearchVC = vc;
    WCGDiagLog(@"chat glass tap search via=onChatSearchTap");
    WCGSearchMorphNoteSource(b);   // 0.1-4i 第 6 项：搜索面板从 🔍 长出来
    [[WCGFeatureHelper shared] onChatSearchTap:nil];
}
- (void)more:(UIButton *)b {
    UIViewController *vc = WCGCGChatOfOverlayCtl(b);
    if (!vc) return;
    NSString *via = WCGChatFireMore(vc);
    WCGDiagLog([NSString stringWithFormat:@"chat glass tap more via=%@", via ?: @"none"]);
    if (!via) WCGShowToast(@"没找到原来的「…」，回传「功能诊断」给我");
}
@end
// 标题：titleView 里看得见的标签：大字（≥ 最大字号 − 1）按 x 连成一行，其余（小字）一行
static void WCGCGTitleTexts(UIViewController *vc, NSString **line1, NSString **line2, NSString **head, NSString **tail) {
    UIView *tv = vc.navigationItem.titleView;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    if (tv) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:tv];
        NSUInteger i = 0;
        while (i < q.count && i < 80) {
            UIView *x = q[i++];
            if (x.hidden || x.alpha < 0.01) continue;
            if ([x isKindOfClass:[UILabel class]]) { if (((UILabel *)x).text.length) [labels addObject:(UILabel *)x]; continue; }
            [q addObjectsFromArray:x.subviews];
        }
    }
    CGFloat maxF = 0;
    for (UILabel *l in labels) maxF = MAX(maxF, l.font.pointSize);
    NSMutableArray *big = [NSMutableArray array], *small = [NSMutableArray array];
    for (UILabel *l in labels) [(l.font.pointSize >= maxF - 1 ? big : small) addObject:l];
    NSComparator byX = ^NSComparisonResult(UILabel *a, UILabel *b) {
        CGFloat ax = [a convertRect:a.bounds toView:tv].origin.x, bx = [b convertRect:b.bounds toView:tv].origin.x;
        return ax < bx ? NSOrderedAscending : (ax > bx ? NSOrderedDescending : NSOrderedSame);
    };
    [big sortUsingComparator:byX];
    [small sortUsingComparator:byX];
    NSMutableString *t1 = [NSMutableString string], *t2 = [NSMutableString string];
    for (UILabel *l in big) [t1 appendString:l.text];
    for (UILabel *l in small) [t2 appendFormat:@"%@%@", t2.length ? @" " : @"", l.text];
    if (!t1.length) [t1 appendString:vc.navigationItem.title ?: (vc.title ?: @"")];
    *line1 = t1; *line2 = t2;
    // 名字 + 后缀（人数）：最后一个大字标签像「(22)」就当后缀，截断时保留
    UILabel *last = big.lastObject;
    if (big.count >= 2 && ([last.text hasPrefix:@"("] || [last.text hasPrefix:@"（"])) {
        *tail = last.text;
        *head = [t1 substringToIndex:t1.length - last.text.length];
    } else { *head = t1; *tail = @""; }
}
static UIButton *WCGCGCircle(NSString *sym, SEL act) {
    UIButton *b = WCGSearchGlassButton(sym, kWCGTagChatOverlay);
    b.frame = CGRectMake(0, 0, 44, 44);
    for (UIView *s in b.subviews) if ([s isKindOfClass:[UIVisualEffectView class]]) s.layer.cornerRadius = 22;
    [b addTarget:[WCGCGActions shared] action:act forControlEvents:UIControlEventTouchUpInside];
    return b;
}
static void WCGCGRightCapStatic(WCGCGOverlay *ov, UIVisualEffectView *gv);   // 0.1-4j
// 0.1-4f 第 2 项：容器模式下每块玻璃跟着自己的按钮（bounds + center，按下缩放的 transform 不受影响；hidden / alpha 同步）
static void WCGCGGlassSync(WCGCGOverlay *ov) {
    UIVisualEffectView *c = ov.navCtr;
    if (!c) return;
    if (c.superview != ov) { [ov insertSubview:c atIndex:0]; }
    else if (ov.subviews.firstObject != c) [ov sendSubviewToBack:c];
    if (!WCGFusionActive(c)) WCGSetFrameIfNeeded(c, ov.bounds);
    UIView *host = c.contentView;
    NSArray *pairs = @[@[ov.back ?: [NSNull null], ov.backGlass ?: [NSNull null]], @[ov.titlePill ?: [NSNull null], ov.titleGlass ?: [NSNull null]], @[ov.rightCap ?: [NSNull null], ov.rightGlass ?: [NSNull null]]];
    for (NSArray *pr in pairs) {
        UIView *ctl = pr[0], *g = pr[1];
        if (![ctl isKindOfClass:[UIView class]] || ![g isKindOfClass:[UIView class]] || g.superview != host) continue;
        if (ctl == ov.titlePill && WCGTitleSysMenuGlassOn(ctl)) {   // 0.1-4i 第 1 项：系统菜单按钮自己是玻璃：胶囊放回浮层，我们的标题玻璃藏掉
            if (WCGGlassAdoptedSup(ctl)) WCGGlassRelease(ctl);
            if (!g.hidden) g.hidden = YES;
            continue;
        }
        CGSize z = ctl.bounds.size;
        CGPoint cc = [ov convertPoint:ctl.center toView:host];
        CGRect b = CGRectMake(0, 0, z.width, z.height);
        if (!CGRectEqualToRect(g.bounds, b)) g.bounds = b;
        if (fabs(g.center.x - cc.x) > 0.25 || fabs(g.center.y - cc.y) > 0.25) g.center = cc;
        CGFloat r = MIN(z.width, z.height) / 2.0;
        if (fabs(g.layer.cornerRadius - r) > 0.1) g.layer.cornerRadius = r;
        BOOL hid = ctl.hidden;
        if (g.hidden != hid) g.hidden = hid;
        if (fabs(g.alpha - ctl.alpha) > 0.001) g.alpha = ctl.alpha;
        if (ctl == ov.rightCap && [g isKindOfClass:[UIVisualEffectView class]]) {   // 0.1-4j 第 2 项：右胶囊静态玻璃
            WCGGlassSetName(g, @"rightcap"); WCGGlassSetName(ctl, @"rightcap");
            WCGCGRightCapStatic(ov, (UIVisualEffectView *)g);
            continue;
        }
        // 0.1-4g 第 7 项：系统可交互玻璃：控件挪进自己的玻璃（contentView 坐标 = 浮层坐标，位置 / 布局代码不变），我们的按下缩放去掉（玻璃自己会缩）
        if (WCGGlassInteractiveAvailable() && [g isKindOfClass:[UIVisualEffectView class]]) {
            UIVisualEffectView *gv = (UIVisualEffectView *)g;
            WCGGlassMarkAdopter(gv);
            WCGGlassBtnRegister(gv, ctl, ctl == ov.back ? @"back" : (ctl == ov.titlePill ? @"title" : @"rightcap"));   // 0.1-4h 第 1 项
            BOOL was = ctl.superview == gv.contentView;
            if (WCGGlassMakeInteractive(gv) && WCGGlassAdopt(gv, ctl) && !was) {
                WCGPressAnimAttach(ctl, @[]);
            }
        }
    }    @try { WCGGlassCtrTuneSpacing(c, @"nav"); } @catch (__unused NSException *e) {}   // 0.1-4j 第 4 项
}
static WCGCGOverlay *WCGCGOverlayOf(UIViewController *vc, BOOL create);
// 0.1-4h 第 2 项：聊天页过渡完（viewDidAppear）：导航三块 + 输入栏按钮重新挪进各自玻璃，可交互效果 effect = nil 再给一次
//   （推页过渡中挪 / 给效果：设备上从列表进来不果冻，回前台才好）。who = appear / appear+0.35
void WCGChatGlassReadopt(UIViewController *chat, NSString *who) {
    if (!chat.isViewLoaded || !chat.view.window || !WCGGlassInteractiveAvailable()) return;
    WCGCGOverlay *ov = nil;
    @try { ov = WCGCGOverlayOf(chat, NO); } @catch (__unused NSException *e) { ov = nil; }
    if (ov.window) { @try { WCGCGGlassSync(ov); WCGCGBackBadgeApply(ov); } @catch (__unused NSException *e) {} }
    UIView *tool = WCGChatToolOf(chat);
    if (tool.window) { @try { WCGChatInputGlassApplyEx(tool, nil); } @catch (__unused NSException *e) {} }
    int n = WCGGlassReassertAll(chat.view.window, who);
    WCGDiagOnChange([NSString stringWithFormat:@"glass readopt who=%@", who], [NSString stringWithFormat:@"glass readopt who=%@ nav=%d tool=%d n=%d", who, ov.window != nil, tool.window != nil, n]);
}
// 0.1-4j 第 2 项：右胶囊玻璃改成静态（不可交互、没有系统果冻）：0.1-4i 的整块换新（WCGChatRightCapRenew）删掉；按下 = 我们的 0.92 缩放（胶囊 + 玻璃同中心一起缩，
//   🔍 / 头像（…）谁按都一样），不加白层，按钮本身不高亮。`rightcap glass mode=static`（一次）
static void WCGCGRightCapStatic(WCGCGOverlay *ov, UIVisualEffectView *gv) {
    UIView *cap = ov.rightCap;
    WCGGlassMakeStatic(gv, cap);
    static char kDoneKey;
    if (objc_getAssociatedObject(cap, &kDoneKey) == gv) return;
    objc_setAssociatedObject(cap, &kDoneKey, gv, OBJC_ASSOCIATION_ASSIGN);
    WCGPressAnimNoHighlightAll(cap); WCGPressAnimNoHighlightAll(gv);
    for (UIButton *b in @[ov.search ?: [NSNull null], ov.more ?: [NSNull null]]) {
        if (![b isKindOfClass:[UIButton class]]) continue;
        WCGButtonNoHighlight(b);
        WCGPressAnimNoHighlightAll(b);
        WCGPressAnimSetScale(b, 0.92);
        WCGPressAnimAttach(b, @[cap, gv]);
    }
    WCGDiagOnChange(@"rightcap glass mode", [NSString stringWithFormat:@"rightcap glass mode=static inter=%d adopted=%d", 0, cap.superview == gv.contentView]);
}
// 0.1-4l 第 1 项：🔍 所在右胶囊（ov.rightCap）和它的玻璃（ov.rightGlass）；搜索面板从整块胶囊长出 / 缩回时同步藏 / 显
BOOL WCGChatRightCapViews(UIView *anyInCap, UIView **cap, UIView **glass) {
    for (UIView *x = anyInCap; x; x = x.superview) if ([x isKindOfClass:[WCGCGOverlay class]]) {
        WCGCGOverlay *ov = (WCGCGOverlay *)x;
        if (!ov.rightCap || ![anyInCap isDescendantOfView:ov.rightCap]) return NO;
        if (cap) *cap = ov.rightCap;
        if (glass) *glass = ov.rightGlass;
        return YES;
    }
    return NO;
}
UIView *WCGChatNavTitleGlass(UIView *pill) {
    for (UIView *x = pill.superview; x; x = x.superview) if ([x isKindOfClass:[WCGCGOverlay class]]) { WCGCGOverlay *ov = (WCGCGOverlay *)x; return ov.titlePill == pill ? ov.titleGlass : nil; }
    return nil;
}
static void WCGCGOverlayLayout(WCGCGOverlay *ov) {
    UIViewController *vc = ov.chat;
    UIView *iv = vc.view;
    UIWindow *win = iv.window;
    if (!win) return;
    CGFloat W = iv.bounds.size.width;
    CGFloat topY = MAX(0, [iv convertPoint:CGPointMake(0, win.safeAreaInsets.top) fromView:nil].y);
    CGFloat rowY = topY + 2, side = 44;
    WCGSetFrameIfNeeded(ov, CGRectMake(0, 0, W, rowY + side + 6));
    WCGSetFrameIfNeeded(ov.back, CGRectMake(12, rowY, side, side));
    // 0.1-2c：🔍 和 … 在同一个玻璃胶囊里（左 🔍 / 右 …，各占一半当点按区）；没有 🔍 时胶囊缩成 … 一个圆
    BOOL showSearch = WCGChatSearchButtonEnabled() && [vc respondsToSelector:@selector(onSearchButton:)];
    ov.search.hidden = !showSearch;
    CGFloat capW = showSearch ? side * 2 : side;
    WCGSetFrameIfNeeded(ov.rightCap, CGRectMake(W - 12 - capW, rowY, capW, side));
    if (!ov.navCtr) { ov.rightGlass.frame = ov.rightCap.bounds; ov.rightGlass.layer.cornerRadius = side / 2.0; }
    WCGSetFrameIfNeeded(ov.search, CGRectMake(0, 0, side, side));
    WCGSetFrameIfNeeded(ov.more, CGRectMake(capW - side, 0, side, side));
    WCGCGOverlayRefreshTitle(ov);
    @try { WCGTitleSysMenuSync(ov.titlePill); } @catch (__unused NSException *e) {}   // 0.1-4i 第 1 项：标题系统菜单按钮
    @try { WCGCGMoreAvatarApply(ov); } @catch (__unused NSException *e) {}   // 0.1-2i 第 6 项
    @try { WCGCGBackBadgeApply(ov); } @catch (__unused NSException *e) {}    // 0.1-2k 第 8 项
    @try { WCGCGGlassSync(ov); } @catch (__unused NSException *e) {}   // 0.1-4f
}
// ================= 0.1-2i 第 6 项：右上胶囊的「…」换成这个聊天的头像（tag 66，默认关）=================
// 只换样子：ov.more 按钮本身、它的 target/action（more: → 微信导航项自己的 target/action / 栏里最右按钮 sendActions，0.1-1 起就这样）都不动。
// 头像：会话用户名 WCGSortChatNameForVC（单聊 = 对方 wxid，群 = xxx@chatroom）→ WCGHeadImageForUser = MMHeadImageMgr getUsrHeadImgForLogin:
//   （面板顶栏头像同一条路，诊断 `panel avatar ok` 证实对自己有效；对别人 / 群能不能拿到、群是不是拼图头像是猜的，看诊断）。
// 30pt 圆（按钮 44pt 居中，在胶囊里），拿到图：按钮图标清空、盖一个圆 UIImageView（不接触摸）；拿不到 / 关掉 / 不是聊天：换回「…」。
// 换了会话（用户名变了）重新取；取不到每 2 秒重试，同一会话最多 10 次。诊断 `chat more avatar via= ok= size= usr=<前 6 位> group=`（每个会话结果变了才记）。
static char kWCGCGMoreAvKey, kWCGCGMoreUsrKey, kWCGCGMoreTryKey;
BOOL WCGChatAvatarMoreEnabled(void) { WCG_PREF_CACHED(BOOL, [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyChatAvatarMore]); }
static void WCGCGMoreGlyph(UIButton *b, UIImageView *av) {
    if (av) av.hidden = YES;
    if (![b imageForState:UIControlStateNormal]) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
        [b setImage:[UIImage systemImageNamed:@"ellipsis" withConfiguration:cfg] forState:UIControlStateNormal];
    }
}
// 0.1-2k 第 2 项：诊断 2a9306308461 `chat more avatar via=MMHeadImageMgr.getUsrHeadImgForLogin ok=1 size={80,80} usr=521623… group=1`，截图却是灰色默认人影
// → 那条路对别人 / 群给的是默认图。现在按顺序取「微信自己已经画在屏幕上的头像」（不调新的私有方法）：
//   ① 会话列表：导航栈里聊天页以外的控制器（已加载的视图）里的表格 / 集合视图的可见 cell，cell 里有一个 UILabel 的字 = 聊天页标题名字（去掉「(22)」人数；
//      只有一个 cell 对得上才用）→ cell 里的头像视图（MMHeadImageView，WCGHeadViewIn）已经画好的图（WCGHeadViewImage，r21 取法：子 UIImageView / 图层 / 截图）；
//   ② 单聊：聊天页表格里可见消息 cell 的头像视图，窗口里在屏幕左半边的（对方发的）；
//   ③ 兜底 MMHeadImageMgr getUsrHeadImgForLogin:（0.1-2i 那条）。
// 每个来源的图都过占位判断（WCGImageLooksPlaceholder：几乎无彩色、亮度变化小 = 默认人影）；是占位就当没拿到，显示「…」并继续重试：
// 前 10 次每 2 秒，之后每 10 秒，一直到换会话 / 关掉（浮层 1 秒标题计时器驱动）。拿到真图就停。
// 一次性诊断：`chat more avatar cand cls=MMHeadImageView sels=…`（名字含 load/update/refresh/usr/head/url/image 的方法，下一版据此挑证实的触发加载方法；本版不调）。
// 诊断 `chat more avatar v2 via= ok= placeholder= size= usr= group= n=`（结果变了才记）。
static UIImage *WCGCGMoreFromSessionList(UIViewController *chat, NSString *name, NSString **via) {
    if (!name.length) return nil;
    NSString *want = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray *vcs = [NSMutableArray array];
    for (UIViewController *v in chat.navigationController.viewControllers) if (v != chat) [vcs addObject:v];
    UITabBarController *tab = (UITabBarController *)chat.navigationController.tabBarController;
    if (![tab isKindOfClass:[UITabBarController class]]) tab = nil;
    for (UIViewController *t in tab.viewControllers) {
        UINavigationController *n = [t isKindOfClass:[UINavigationController class]] ? (UINavigationController *)t : nil;
        if (n && n != chat.navigationController && n.viewControllers.count) [vcs addObject:n.viewControllers.firstObject];
    }
    UIView *hitCell = nil; int matches = 0;
    for (UIViewController *v in vcs) {
        if (!v.isViewLoaded) continue;
        NSMutableArray *q = [NSMutableArray arrayWithObject:v.view];
        NSUInteger i = 0;
        while (i < q.count && i < 400) {
            UIView *x = q[i++];
            NSArray *cells = nil;
            if ([x isKindOfClass:[UITableView class]]) cells = [(UITableView *)x visibleCells];
            else if ([x isKindOfClass:[UICollectionView class]]) cells = [(UICollectionView *)x visibleCells];
            if (cells) {
                for (UIView *c in cells) {
                    NSMutableArray *lq = [NSMutableArray arrayWithObject:c];
                    NSUInteger j = 0; BOOL hit = NO;
                    while (j < lq.count && j < 120 && !hit) {
                        UIView *y = lq[j++];
                        if ([y isKindOfClass:[UILabel class]]) {
                            NSString *t = [((UILabel *)y).text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                            if (t.length && [t isEqualToString:want]) hit = YES;
                            continue;
                        }
                        [lq addObjectsFromArray:y.subviews];
                    }
                    if (hit) { matches++; hitCell = c; }
                }
                continue;
            }
            [q addObjectsFromArray:x.subviews];
        }
    }
    if (matches != 1 || !hitCell) { if (via) *via = [NSString stringWithFormat:@"session(match=%d)", matches]; return nil; }
    UIView *hv = WCGHeadViewIn(hitCell);
    NSString *iv = nil;
    UIImage *im = hv ? WCGHeadViewImage(hv, &iv) : nil;
    if (via) *via = [NSString stringWithFormat:@"session:%@:%@", hv ? NSStringFromClass([hv class]) : @"nohead", iv ?: @"-"];
    return im;
}
static UIImage *WCGCGMoreFromMsgCells(UIViewController *chat, NSString **via) {
    if (!chat.isViewLoaded || !chat.view.window) return nil;
    CGFloat W = chat.view.window.bounds.size.width;
    NSMutableArray *q = [NSMutableArray arrayWithObject:chat.view];
    NSUInteger i = 0;
    while (i < q.count && i < 300) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UITableView class]]) {
            for (UITableViewCell *c in [(UITableView *)x visibleCells]) {
                UIView *hv = WCGHeadViewIn(c.contentView ?: c);
                if (!hv || !hv.window || hv.bounds.size.width < 20) continue;
                CGRect hw = [hv convertRect:hv.bounds toView:nil];
                if (CGRectGetMidX(hw) >= W / 2.0) continue;   // 自己发的在右边
                NSString *iv = nil;
                UIImage *im = WCGHeadViewImage(hv, &iv);
                if (im && !WCGImageLooksPlaceholder(im)) { if (via) *via = [NSString stringWithFormat:@"msgcell:%@:%@", NSStringFromClass([hv class]), iv ?: @"-"]; return im; }
            }
            if (via) *via = @"msgcell(none)";
            return nil;
        }
        [q addObjectsFromArray:x.subviews];
    }
    if (via) *via = @"msgcell(notable)";
    return nil;
}
static void WCGCGMoreCandDump(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    Class c = NSClassFromString(@"MMHeadImageView");
    if (!c) { WCGDiagLog(@"chat more avatar cand cls=MMHeadImageView(none)"); return; }
    NSMutableArray *a = [NSMutableArray array];
    for (Class k = c; k && k != [UIView class]; k = class_getSuperclass(k)) {
        unsigned int n = 0;
        Method *ms = class_copyMethodList(k, &n);
        for (unsigned int i = 0; i < n && a.count < 60; i++) {
            NSString *sn = NSStringFromSelector(method_getName(ms[i]));
            NSString *l = sn.lowercaseString;
            if ([l containsString:@"load"] || [l containsString:@"update"] || [l containsString:@"refresh"] || [l containsString:@"usr"] || [l containsString:@"head"] || [l containsString:@"url"] || [l containsString:@"image"])
                [a addObject:[NSString stringWithFormat:@"%@%@", sn, k == c ? @"" : [NSString stringWithFormat:@"(%@)", NSStringFromClass(k)]]];
        }
        free(ms);
    }
    WCGDiagLog([NSString stringWithFormat:@"chat more avatar cand cls=MMHeadImageView super=%@ sels=%@", NSStringFromClass(class_getSuperclass(c)), a.count ? [a componentsJoinedByString:@","] : @"-"]);
}
static void WCGCGMoreAvatarApply(WCGCGOverlay *ov) {
    UIButton *b = ov.more;
    if (!b) return;
    UIImageView *av = objc_getAssociatedObject(b, &kWCGCGMoreAvKey);
    NSString *usr = nil;
    if (WCGChatAvatarMoreEnabled() && ov.chat) { @try { usr = WCGSortChatNameForVC(ov.chat); } @catch (__unused NSException *e) { usr = nil; } }
    if (!usr.length) { WCGCGMoreGlyph(b, av); objc_setAssociatedObject(b, &kWCGCGMoreUsrKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    CGFloat s = 30;
    CGRect want = CGRectMake(round((b.bounds.size.width - s) / 2.0), round((b.bounds.size.height - s) / 2.0), s, s);
    NSString *had = objc_getAssociatedObject(b, &kWCGCGMoreUsrKey);
    if ([had isEqualToString:usr] && av && !av.hidden && av.image) { WCGSetFrameIfNeeded(av, want); [b bringSubviewToFront:av]; return; }
    // 同一会话没取到真图：前 10 次每 2 秒，之后每 10 秒（不封顶）
    NSArray *tr = objc_getAssociatedObject(b, &kWCGCGMoreTryKey);
    CFTimeInterval now = CACurrentMediaTime();
    int n = 0;
    if ([tr.firstObject isEqualToString:usr]) {
        n = [tr[1] intValue];
        if (now - [tr[2] doubleValue] < (n >= 10 ? 10 : 2)) { WCGCGMoreGlyph(b, av); return; }
    }
    objc_setAssociatedObject(b, &kWCGCGMoreTryKey, @[usr, @(n + 1), @(now)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGCGMoreCandDump();
    BOOL group = [usr hasSuffix:@"@chatroom"];
    NSString *l1 = nil, *l2 = nil, *head = nil, *tail = nil;
    @try { WCGCGTitleTexts(ov.chat, &l1, &l2, &head, &tail); } @catch (__unused NSException *e) {}
    NSMutableArray *vias = [NSMutableArray array];
    UIImage *img = nil; BOOL ph = NO;
    NSString *v1 = nil;
    UIImage *i1 = nil;
    @try { i1 = WCGCGMoreFromSessionList(ov.chat, head.length ? head : l1, &v1); } @catch (__unused NSException *e) { v1 = @"session(exc)"; }
    if (i1 && !WCGImageLooksPlaceholder(i1)) img = i1; else if (i1) { ph = YES; v1 = [v1 stringByAppendingString:@"(ph)"]; }
    [vias addObject:v1 ?: @"session(-)"];
    if (!img && !group) {
        NSString *v2 = nil; UIImage *i2 = nil;
        @try { i2 = WCGCGMoreFromMsgCells(ov.chat, &v2); } @catch (__unused NSException *e) { v2 = @"msgcell(exc)"; }
        if (i2) img = i2;
        [vias addObject:v2 ?: @"msgcell(-)"];
    }
    if (!img) {
        NSString *v3 = nil;
        UIImage *i3 = WCGHeadImageForUser(usr, &v3);
        if (i3 && i3.size.width > 1 && !WCGImageLooksPlaceholder(i3)) img = i3;
        else if (i3) { ph = YES; v3 = [(v3 ?: @"mgr") stringByAppendingString:@"(ph)"]; }
        [vias addObject:v3 ?: @"mgr(-)"];
    }
    BOOL ok = img && img.size.width > 1 && img.size.height > 1;
    NSString *line = [NSString stringWithFormat:@"chat more avatar v2 via=%@ ok=%d placeholder=%d size=%@ usr=%@ group=%d n=%d", [vias componentsJoinedByString:@">"], ok, ph, img ? NSStringFromCGSize(img.size) : @"-",
        usr.length > 6 ? [[usr substringToIndex:6] stringByAppendingString:@"…"] : usr, group, n + 1];
    static NSString *lastLine = nil;
    NSString *cmpLine = [line substringToIndex:[line rangeOfString:@" n="].location];
    if (![cmpLine isEqualToString:lastLine ?: @""]) { lastLine = cmpLine; WCGDiagLog(line); }
    if (!ok) { WCGCGMoreGlyph(b, av); return; }
    if (!av) {
        av = [[UIImageView alloc] initWithFrame:want];
        av.contentMode = UIViewContentModeScaleAspectFill;
        av.clipsToBounds = YES;
        av.userInteractionEnabled = NO;
        av.layer.cornerRadius = s / 2.0;
        av.layer.borderWidth = 0.5;
        av.layer.borderColor = WCGSearchTileBorder().CGColor;
        [b addSubview:av];
        objc_setAssociatedObject(b, &kWCGCGMoreAvKey, av, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    av.image = img;
    av.hidden = NO;
    WCGSetFrameIfNeeded(av, want);
    [b bringSubviewToFront:av];
    [b setImage:nil forState:UIControlStateNormal];
    objc_setAssociatedObject(b, &kWCGCGMoreUsrKey, usr, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// ================= 0.1-2k 第 8 项：‹ 玻璃圆右上角的未读数小圆标 =================
// 截图 IMG_2898：微信原来在聊天页返回键旁边显示别的会话的未读总数，我们的浮层把原导航栏藏了 → 看不到。
// 数从微信自己的返回项读，不自己算：左边第一个导航项（诊断证实 customView = MMBarItemCustomView）的子树（≤ 6 层）里看得见的 UILabel / UIButton 标题，
// 字是「3」「(3)」「（12）」「99+」「微信(3)」这类（≤ 10 字、以数字 / 数字+ 结尾，可带括号）→ 取那个数；都没有再看 item.title / 上一页 backBarButtonItem.title /
// backButtonTitle。设置它的方法没在代码里证实过 → 不钩 setter，浮层 1 秒计时器 + 每次浮层布局读一次（变了才改）。
// 一次性诊断 `chat back badge dump cv=<类> tree=<类 frame H "字"…> title= backTitle=`（第一次进聊天页），之后 `chat back badge src= n=`（变了才记）。
// 样子：浮层里、‹ 圆的右上角（圆心 = 圆右上 45° 点附近），高 18、圆角 9，一位数正圆，两位以上胶囊（左右 5pt），> 99 显示「99+」，粗体 12；
// 深色模式白底黑字、浅色模式黑底白字（动态色，跟 traitCollection）；0 / 读不到 → 藏。不接触摸。
static char kWCGCGBackBadgeKey;
static NSString *WCGCGBadgeParse(NSString *t) {
    if (![t isKindOfClass:[NSString class]]) return nil;
    t = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!t.length || t.length > 10) return nil;
    static NSRegularExpression *re = nil;
    if (!re) re = [NSRegularExpression regularExpressionWithPattern:@"^(?:[^\\d]*[\\(（])?\\s*(\\d{1,5})(\\+?)\\s*[\\)）]?$" options:0 error:NULL];
    NSTextCheckingResult *m = [re firstMatchInString:t options:0 range:NSMakeRange(0, t.length)];
    if (!m) return nil;
    NSInteger n = [[t substringWithRange:[m rangeAtIndex:1]] integerValue];
    BOOL plus = [m rangeAtIndex:2].length > 0;
    if (n <= 0) return @"0";
    if (n > 99 || (plus && n >= 99)) return @"99+";
    if (plus) return [NSString stringWithFormat:@"%ld+", (long)n];
    return [NSString stringWithFormat:@"%ld", (long)n];
}
static NSString *WCGCGBackBadgeRead(UIViewController *vc, NSString **src) {
    UIBarButtonItem *it = vc.navigationItem.leftBarButtonItems.firstObject ?: vc.navigationItem.leftBarButtonItem;
    UIView *cv = it.customView;
    static BOOL dumped = NO;
    NSMutableString *dump = dumped ? nil : [NSMutableString string];
    NSString *found = nil;
    if (cv) {
        NSMutableArray *st = [NSMutableArray arrayWithObject:@[cv, @0]];
        int gd = 0;
        while (st.count && gd++ < 120) {
            NSArray *e = st.firstObject; [st removeObjectAtIndex:0];
            UIView *x = e[0]; int d = [e[1] intValue];
            NSString *txt = [x isKindOfClass:[UILabel class]] ? ((UILabel *)x).text : ([x isKindOfClass:[UIButton class]] ? [(UIButton *)x currentTitle] : nil);
            BOOL vis = !x.hidden && x.alpha >= 0.01;
            if (dump && dump.length < 1200) [dump appendFormat:@" %d:%@%@%@%@", d, NSStringFromClass([x class]), NSStringFromCGRect(x.frame), vis ? @"" : @" H", txt.length ? [NSString stringWithFormat:@" \"%@\"", txt] : @""];
            if (!vis && x != cv) continue;   // 微信自己藏的（数是 0 时它会藏）
            if (!found && txt.length) { NSString *p = WCGCGBadgeParse(txt); if (p) { found = p; if (src) *src = [NSString stringWithFormat:@"cv:%@", NSStringFromClass([x class])]; } }
            if (d < 6) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
        }
    }
    NSString *backTitle = nil;
    NSArray *vcs = vc.navigationController.viewControllers;
    NSUInteger idx = [vcs indexOfObject:vc];
    if (idx != NSNotFound && idx > 0) { UIViewController *pv = vcs[idx - 1]; backTitle = pv.navigationItem.backBarButtonItem.title ?: pv.navigationItem.backButtonTitle; }
    if (dump) {
        dumped = YES;
        WCGDiagLog([NSString stringWithFormat:@"chat back badge dump cv=%@ tree=%@ title=%@ backTitle=%@ leftN=%lu", cv ? NSStringFromClass([cv class]) : @"-", dump.length ? dump : @"-", it.title ?: @"-", backTitle ?: @"-",
            (unsigned long)vc.navigationItem.leftBarButtonItems.count]);
    }
    if (!found) { NSString *p = WCGCGBadgeParse(it.title); if (p) { found = p; if (src) *src = @"item.title"; } }
    if (!found) { NSString *p = WCGCGBadgeParse(backTitle); if (p) { found = p; if (src) *src = @"backTitle"; } }
    return found;
}
static void WCGCGBackBadgeApply(WCGCGOverlay *ov) {
    UIButton *b = ov.back;
    if (!b || !ov.chat) return;
    UILabel *bd = objc_getAssociatedObject(b, &kWCGCGBackBadgeKey);
    NSString *src = @"-";
    NSString *txt = nil;
    @try { txt = WCGCGBackBadgeRead(ov.chat, &src); } @catch (__unused NSException *e) { txt = nil; src = @"exc"; }
    BOOL show = txt.length && ![txt isEqualToString:@"0"];
    static NSString *lastL = nil;
    NSString *line = [NSString stringWithFormat:@"chat back badge src=%@ n=%@", show ? src : (txt ? src : @"none"), txt ?: @"-"];
    if (![line isEqualToString:lastL ?: @""]) { lastL = line; WCGDiagLog(line); }
    if (!show) { if (bd && !bd.hidden) bd.hidden = YES; return; }
    if (!bd) {
        bd = [UILabel new];
        bd.userInteractionEnabled = NO;
        bd.textAlignment = NSTextAlignmentCenter;
        bd.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
        bd.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor whiteColor] : [UIColor blackColor]; }];
        bd.textColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor blackColor] : [UIColor whiteColor]; }];
        bd.layer.cornerRadius = 9;
        bd.layer.cornerCurve = kCACornerCurveContinuous;
        bd.layer.masksToBounds = YES;
        objc_setAssociatedObject(b, &kWCGCGBackBadgeKey, bd, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // 0.1-4h 第 3 项：‹ 挪进了它的玻璃（contentView 裁圆）→ 角标放在原父视图（浮层）最上面，不跟着被裁；坐标系一样（contentView 对齐原父视图）
    UIView *bhost = WCGGlassAdoptedSup(b) ?: b.superview;
    if (!bhost) return;
    if (bd.superview != bhost) { [bd removeFromSuperview]; [bhost addSubview:bd]; WCGDiagOnChange([NSString stringWithFormat:@"chat back badge host=%@", NSStringFromClass(object_getClass(bhost))], nil); }
    else if (bhost.subviews.lastObject != bd) [bhost bringSubviewToFront:bd];
    if (![bd.text isEqualToString:txt]) bd.text = txt;
    CGFloat h = 18, w = txt.length <= 1 ? h : ceil([txt sizeWithAttributes:@{NSFontAttributeName: bd.font}].width) + 10;
    w = MAX(h, w);
    CGRect bf = b.superview == bhost ? b.frame : [b.superview convertRect:b.frame toView:bhost];
    CGFloat cx = CGRectGetMaxX(bf) - bf.size.width * 0.146, cy = CGRectGetMinY(bf) + bf.size.height * 0.146;   // 圆上右上 45° 点
    WCGSetFrameIfNeeded(bd, CGRectMake(round(cx - h / 2.0), round(cy - h / 2.0 - 2), w, h));
    if (bd.hidden) bd.hidden = NO;
}
// 0.1-2b 第 2 项：字号 16 往下缩，最小 12（75%）；
// 0.1-2c：胶囊永远在屏幕水平居中：可用宽 = 屏宽 − 2 × max(左边占的宽, 右边占的宽)（左 = ‹ 右边 +8，右 = 右胶囊左边 −8）；
// 还放不下：名字在剪裁框里跑马灯（停 1.5 秒 → 每秒 25pt 滚到末尾 → 停 1.5 秒 → 滚回），「(22)」人数固定在右边一直看得见。
static NSString *const kWCGCGMarqueeKey = @"wcgMarquee";
static void WCGCGMarqueeEnsure(WCGCGOverlay *ov) {
    CALayer *l = ov.nameLabel.layer;
    if (!ov.marquee || ov.marqueeDist < 1) { if ([l animationForKey:kWCGCGMarqueeKey]) [l removeAnimationForKey:kWCGCGMarqueeKey]; return; }
    if ([l animationForKey:kWCGCGMarqueeKey]) return;   // 还在跑（离开窗口 / 进后台会被拿掉，每秒刷新时补上）
    CGFloat d = ov.marqueeDist, pause = 1.5, run = MAX(1.0, d / 25.0);
    CGFloat T = pause * 2 + run * 2;
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    a.values = @[@0, @0, @(-d), @(-d), @0];
    a.keyTimes = @[@0, @(pause / T), @((pause + run) / T), @((pause * 2 + run) / T), @1];
    a.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear], [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
                          [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear], [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
    a.duration = T;
    a.repeatCount = HUGE_VALF;
    a.removedOnCompletion = NO;
    [l addAnimation:a forKey:kWCGCGMarqueeKey];
}
static void WCGCGOverlayRefreshTitle(WCGCGOverlay *ov) {
    UIViewController *vc = ov.chat;
    if (!vc) return;
    NSString *l1 = nil, *l2 = nil, *head = nil, *tail = nil;
    WCGCGTitleTexts(vc, &l1, &l2, &head, &tail);
    CGFloat W = ov.bounds.size.width;
    CGFloat leftRes = CGRectGetMaxX(ov.back.frame) + 8;
    CGFloat rightRes = W - CGRectGetMinX(ov.rightCap.frame) + 8;
    CGFloat maxW = MAX(60, W - 2 * MAX(leftRes, rightRes));   // 0.1-2c：左右对称，居中
    NSString *sig = [NSString stringWithFormat:@"%@\x1f%@\x1f%.0f\x1f%.0f", l1, l2, maxW, W];
    if ([sig isEqualToString:ov.titleSig ?: @""]) { WCGCGMarqueeEnsure(ov); return; }
    ov.titleSig = sig;
    NSString *name = head ?: l1, *cnt = tail ?: @"";
    CGFloat pad = 16, inner = maxW - pad * 2;
    // 字号：16 → 12，每次 0.5
    CGFloat fs = 16;
    UIFont *f = [UIFont systemFontOfSize:fs weight:UIFontWeightSemibold];
    CGFloat wn = ceil([name sizeWithAttributes:@{NSFontAttributeName: f}].width), wt = cnt.length ? ceil([cnt sizeWithAttributes:@{NSFontAttributeName: f}].width) : 0;
    while (wn + wt > inner && fs > 12) {
        fs = MAX(12, fs - 0.5);
        f = [UIFont systemFontOfSize:fs weight:UIFontWeightSemibold];
        wn = ceil([name sizeWithAttributes:@{NSFontAttributeName: f}].width);
        wt = cnt.length ? ceil([cnt sizeWithAttributes:@{NSFontAttributeName: f}].width) : 0;
    }
    BOOL marquee = (wn + wt > inner);
    ov.titleLabel.text = [name stringByAppendingString:cnt];   // 只给诊断用（不显示）
    ov.titleLabel.hidden = YES;
    ov.nameLabel.font = f; ov.tailLabel.font = f;
    ov.nameLabel.text = name; ov.tailLabel.text = cnt;
    ov.tailLabel.hidden = !cnt.length;
    ov.subLabel.text = l2;
    ov.subLabel.hidden = !l2.length;
    CGFloat w2 = l2.length ? ceil([l2 sizeWithAttributes:@{NSFontAttributeName: ov.subLabel.font}].width) : 0;
    CGFloat pw = MAX(88, MIN(maxW, MAX(wn + wt, w2) + pad * 2));
    CGFloat px = round(W / 2.0 - pw / 2.0);
    CGFloat h = 44;
    WCGSetFrameIfNeeded(ov.titlePill, CGRectMake(px, ov.back.frame.origin.y, pw, h));
    if (ov.navCtr) { @try { WCGCGGlassSync(ov); } @catch (__unused NSException *e) {} }   // 0.1-4f：玻璃在容器里
    else { ov.titleGlass.frame = ov.titlePill.bounds; ov.titleGlass.layer.cornerRadius = h / 2.0; BOOL sg = WCGTitleSysMenuGlassOn(ov.titlePill); if (ov.titleGlass.hidden != sg) ov.titleGlass.hidden = sg; }   // 0.1-4i：系统菜单按钮自己是玻璃时藏我们的
    CGFloat inW = pw - pad * 2;
    CGFloat lineY = l2.length ? 4 : 0, lineH = l2.length ? 21 : h;
    CGFloat clipW, x0;
    if (marquee) { clipW = MAX(20, inW - wt - (wt > 0 ? 2 : 0)); x0 = pad; }
    else { clipW = wn; x0 = pad + MAX(0, (inW - wn - wt) / 2.0); }
    ov.nameClip.frame = CGRectMake(x0, lineY, clipW, lineH);
    ov.nameLabel.frame = CGRectMake(0, 0, wn, lineH);
    ov.tailLabel.frame = CGRectMake(marquee ? pad + inW - wt : x0 + wn, lineY, wt, lineH);
    if (l2.length) ov.subLabel.frame = CGRectMake(pad, 24, inW, 15);
    ov.marquee = marquee;
    ov.marqueeDist = marquee ? wn - clipW : 0;
    [ov.nameLabel.layer removeAnimationForKey:kWCGCGMarqueeKey];   // 文字 / 宽度变了：从头开始
    WCGCGMarqueeEnsure(ov);
    static int mqLogN = 0;
    if (marquee && mqLogN < 4) { mqLogN++; WCGDiagLog([NSString stringWithFormat:@"chat glass title marquee fs=%.1f name=%.0f tail=%.0f clip=%.0f pill=%.0f", fs, wn, wt, clipW, pw]); }
}
// 0.1-4b 第 2b 项：长按标题「修改备注」确定后乐观地先换标题：微信标题视图里大字标签中文字 = 旧备注的那个（旧备注空 = 第一个不是「(人数)」的大字标签）换成新字，
//   我们的玻璃标题胶囊跟着重排。返回换之前的字（失败时 TitleMenu 用它换回）；新字空（清掉备注）不换（不知道群名会显示成什么）。
NSString *WCGChatGlassTitleSet(UIViewController *vc, NSString *oldText, NSString *newText) {
    if (!vc || !newText.length) return nil;
    UIView *tv = vc.navigationItem.titleView;
    if (!tv) return nil;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    NSMutableArray *q = [NSMutableArray arrayWithObject:tv];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01) continue;
        if ([x isKindOfClass:[UILabel class]]) { if (((UILabel *)x).text.length) [labels addObject:(UILabel *)x]; continue; }
        [q addObjectsFromArray:x.subviews];
    }
    CGFloat maxF = 0;
    for (UILabel *l in labels) maxF = MAX(maxF, l.font.pointSize);
    UILabel *hit = nil;
    for (UILabel *l in labels) if (l.font.pointSize >= maxF - 1 && oldText.length && [l.text isEqualToString:oldText]) { hit = l; break; }
    if (!hit) for (UILabel *l in labels) if (l.font.pointSize >= maxF - 1 && !oldText.length && ![l.text hasPrefix:@"("] && ![l.text hasPrefix:@"（"]) { hit = l; break; }
    if (!hit) return nil;
    NSString *before = hit.text;
    hit.text = newText;
    [hit.superview setNeedsLayout];
    WCGCGOverlay *ov = nil;
    for (UIView *s in vc.view.subviews) if ([s isKindOfClass:[WCGCGOverlay class]]) { ov = (WCGCGOverlay *)s; break; }
    if (ov) { ov.titleSig = nil; @try { WCGCGOverlayRefreshTitle(ov); } @catch (__unused NSException *e) {} }
    return before;
}
static WCGCGOverlay *WCGCGOverlayOf(UIViewController *vc, BOOL create) {
    // 0.1-4k 第 4 项：一个聊天页只留一块浮层（多出来的拿掉，复用第一块）
    WCGCGOverlay *found = nil;
    for (UIView *s in [vc.view.subviews copy]) if ([s isKindOfClass:[WCGCGOverlay class]]) {
        if (!found) { found = (WCGCGOverlay *)s; continue; }
        [s removeFromSuperview];
        WCGDiagOnChange(@"nav dup removed", @"nav dup removed extra overlay");
    }
    if (found) return found;
    if (!create) return nil;
    WCGCGOverlay *ov = [[WCGCGOverlay alloc] initWithFrame:CGRectZero];
    ov.tag = kWCGTagChatOverlay;
    ov.chat = vc;
    ov.backgroundColor = [UIColor clearColor];
    ov.back = WCGCGCircle(@"chevron.left", @selector(back:));
    ov.back.accessibilityLabel = @"返回";
    ov.search = WCGCGCircle(@"magnifyingglass", @selector(search:));
    ov.search.accessibilityLabel = @"搜索";
    ov.more = WCGCGCircle(@"ellipsis", @selector(more:));
    ov.more.accessibilityLabel = @"更多";
    UIControl *pill = [[UIControl alloc] initWithFrame:CGRectZero];
    pill.tag = kWCGTagChatOverlay;
    [pill addTarget:[WCGCGActions shared] action:@selector(title:) forControlEvents:UIControlEventTouchUpInside];
    UIVisualEffectView *g = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
    g.userInteractionEnabled = NO; g.clipsToBounds = YES;
    g.layer.cornerCurve = kCACornerCurveContinuous;   // 0.1-4f：不要 0.5pt 描边
    [pill addSubview:g];
    UILabel *t = [UILabel new];
    t.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    t.textColor = [UIColor labelColor];
    t.textAlignment = NSTextAlignmentCenter;
    t.lineBreakMode = NSLineBreakByTruncatingTail;
    t.userInteractionEnabled = NO;
    [pill addSubview:t];
    UILabel *s2 = [UILabel new];
    s2.font = [UIFont systemFontOfSize:11];
    s2.textColor = [UIColor secondaryLabelColor];
    s2.textAlignment = NSTextAlignmentCenter;
    s2.lineBreakMode = NSLineBreakByTruncatingTail;
    s2.userInteractionEnabled = NO;
    [pill addSubview:s2];
    // 0.1-2b：名字（剪裁框里，可跑马灯）+ 人数（固定在右边）
    UIView *clip = [UIView new];
    clip.clipsToBounds = YES; clip.userInteractionEnabled = NO;
    UILabel *nm = [UILabel new];
    nm.textColor = [UIColor labelColor]; nm.lineBreakMode = NSLineBreakByClipping; nm.userInteractionEnabled = NO;
    [clip addSubview:nm];
    [pill addSubview:clip];
    UILabel *tl = [UILabel new];
    tl.textColor = [UIColor labelColor]; tl.textAlignment = NSTextAlignmentRight; tl.lineBreakMode = NSLineBreakByClipping; tl.userInteractionEnabled = NO;
    [pill addSubview:tl];
    ov.nameClip = clip; ov.nameLabel = nm; ov.tailLabel = tl;
    ov.titlePill = pill; ov.titleGlass = g; ov.titleLabel = t; ov.subLabel = s2;
    @try { WCGTitleMenuAttach(pill, vc); } @catch (__unused NSException *e) {}   // 0.1-2x：长按标题菜单（tag 79）
    // 0.1-2c：右边一个玻璃胶囊装 🔍 和 …（两个按钮自己的玻璃藏掉）
    UIView *cap = [UIView new];
    cap.tag = kWCGTagChatOverlay;
    UIVisualEffectView *cg = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
    cg.userInteractionEnabled = NO; cg.clipsToBounds = YES;
    cg.layer.cornerCurve = kCACornerCurveContinuous;   // 0.1-4f：不要 0.5pt 描边
    [cap addSubview:cg];
    for (UIButton *b in @[ov.search, ov.more]) {
        for (UIView *x in b.subviews) if ([x isKindOfClass:[UIVisualEffectView class]]) x.hidden = YES;
        [cap addSubview:b];
    }
    ov.rightCap = cap; ov.rightGlass = cg;
    for (UIView *x in @[ov.back, pill, cap]) [ov addSubview:x];
    UIVisualEffectView *bg = nil;
    for (UIView *x in ov.back.subviews) if ([x isKindOfClass:[UIVisualEffectView class]]) { bg = (UIVisualEffectView *)x; break; }
    if (bg.layer.borderWidth > 0) bg.layer.borderWidth = 0;   // 0.1-4f：不要 0.5pt 描边
    ov.backGlass = bg;
    // 0.1-4f 第 2 项：三块玻璃挪进同一个常驻容器（浮层最底下），按钮 / 胶囊本身（字、图标、点按）留在上面
    UIVisualEffectView *nctr = WCGMakeGlassContainer(kWCGBarGlassSpacingWant);   // 0.1-4j 第 4 项：4 → 14（平时间隙不够时 WCGGlassCtrTuneSpacing 再降）
    if (nctr && bg) {
        nctr.tag = kWCGTagNavGlassCtr;
        nctr.clipsToBounds = NO;
        nctr.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        nctr.frame = ov.bounds;
        [ov insertSubview:nctr atIndex:0];
        for (UIVisualEffectView *x in @[bg, g, cg]) { x.autoresizingMask = UIViewAutoresizingNone; [x removeFromSuperview]; [nctr.contentView addSubview:x]; }
        ov.navCtr = nctr;
        for (UIView *t in @[ov.back, pill, cap]) WCGPressAnimNoHighlight(t);
    }
    WCGDiagOnChange(@"chat glass ctr nav", [NSString stringWithFormat:@"chat glass ctr nav=%d", ov.navCtr != nil]);
    // 0.1-2c 第 6 项：按下缩放 + 提亮（🔍 / … 按哪个都是整个胶囊动）；0.1-4f：容器模式下玻璃跟着一起缩
    WCGPressAnimAttach(ov.back, ov.navCtr ? @[ov.back, bg] : @[ov.back]);
    WCGPressAnimAttach(pill, ov.navCtr ? @[pill, g] : @[pill]);
    WCGPressAnimAttach(ov.search, ov.navCtr ? @[cap, cg] : @[cap]);
    WCGPressAnimAttach(ov.more, ov.navCtr ? @[cap, cg] : @[cap]);
    [vc.view addSubview:ov];
    return ov;
}
// 导航栏藏 / 放回（原 alpha 记在聊天页上）
static NSHashTable *WCGCGBarsOf(UIViewController *vc) {
    NSHashTable *bars = [NSHashTable weakObjectsHashTable];
    UIView *nb = WCGCGFindBar(vc);
    if (nb) [bars addObject:nb];
    UIView *iv = vc.view;
    CGFloat W = iv.bounds.size.width;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[iv, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 300) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if ([x isKindOfClass:[UIScrollView class]] || [x isKindOfClass:[WCGCGOverlay class]]) continue;
        if (x != iv && WCGClassNameHas([x class], @"NavigationBar", 0)) {
            CGRect r = [x convertRect:x.bounds toView:iv];
            if (r.origin.y <= 4 && r.size.width >= W * 0.9) [bars addObject:x];
            continue;
        }
        if (d < 3) for (UIView *s in x.subviews) [q addObject:@[s, @(d + 1)]];
    }
    return bars;
}
static void WCGCGBarsHide(UIViewController *vc, NSMutableDictionary *sv) {
    NSMapTable *saved = sv[@"bars"];
    if (!saved) { saved = [NSMapTable weakToStrongObjectsMapTable]; sv[@"bars"] = saved; }
    for (UIView *b in WCGCGBarsOf(vc)) {
        if (![saved objectForKey:b]) [saved setObject:@(b.alpha) forKey:b];
        if (b.alpha > 0.001) b.alpha = 0;
    }
}
static void WCGCGBarsRestore(NSMutableDictionary *sv, id<UIViewControllerTransitionCoordinator> tc, UIViewController *vcForCancel) {
    NSMapTable *saved = sv[@"bars"];
    if (!saved.count) return;
    NSArray *keys = [[saved keyEnumerator] allObjects];
    NSMutableDictionary *vals = [NSMutableDictionary dictionary];
    for (UIView *b in keys) vals[[NSValue valueWithNonretainedObject:b]] = [saved objectForKey:b];
    void (^put)(void) = ^{ for (UIView *b in keys) b.alpha = [vals[[NSValue valueWithNonretainedObject:b]] doubleValue]; };
    if (tc && [tc isAnimated]) {
        __weak UIViewController *wv = vcForCancel;
        [tc animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> c) { put(); } completion:^(id<UIViewControllerTransitionCoordinatorContext> c) {
            UIViewController *v = wv;
            if ([c isCancelled] && v && WCGChatGlassEnabled() && v.navigationController.topViewController == v) {   // 右滑返回取消了：还在聊天页，再藏
                NSMutableDictionary *sv2 = objc_getAssociatedObject(v, &kWCGCGVCSavedKey);
                if (sv2) WCGCGBarsHide(v, sv2);
            }
        }];
    } else put();
    [saved removeAllObjects];
}
// ================= 0.1-4m-a 第 1 项：右滑返回 / 点返回时顶部重影 =================
// 设备截图：右滑到一半，聊天页自己的导航内容（群名标题、🔍、⋯、返回+未读）半透明叠在我们的玻璃标题胶囊上。
//   原因：离开时 WCGCGBarsRestore 把共用导航栏 + 聊天页视图里的 NavigationBar 类视图 alpha 跟着转场一起换回，栏里聊天页自己的 item 跟着淡入淡出。
//   现在：离开到导航栈里另一页（返回 / 推下一页，不是模态）时：
//     - 共用导航栏 alpha 照旧跟着转场换回（目标页自己的 item 淡入），但聊天页自己的 item（titleView、左右 customView、没 titleView 时栏里文字等于标题的 UILabel）整个转场 hidden + alpha 0；
//     - 聊天页视图里的栏整个转场保持 alpha 0；
//     - 完成：没取消 → 不带动画全部换回（之后再显示一切正常）；取消（还是栈顶）→ 栏重藏（原值记回），item 换回原样（栏 alpha 0 看不见）。
//   诊断：`pop bars dump kind= kept= items= bar=`、`pop bars restore cancelled=`（各 ≤ 5）。
static BOOL WCGCGLeavingInNav(UIViewController *vc, id<UIViewControllerTransitionCoordinator> tc, UIViewController **dest, BOOL *isPop) {
    UINavigationController *nav = vc.navigationController;
    if (!nav || !tc || ![tc isAnimated]) return NO;
    UIViewController *to = [tc viewControllerForKey:UITransitionContextToViewControllerKey];
    UIViewController *from = [tc viewControllerForKey:UITransitionContextFromViewControllerKey];
    if (!to || to == vc || from != vc || to.isBeingPresented || vc.isBeingDismissed) return NO;
    NSArray *vcs = nav.viewControllers;
    NSUInteger ti = [vcs indexOfObject:to], si = [vcs indexOfObject:vc];
    if (ti == NSNotFound) return NO;
    if (dest) *dest = to;
    if (isPop) *isPop = vc.isMovingFromParentViewController || si == NSNotFound || ti < si;
    return YES;
}
static NSArray *WCGCGChatItemViews(UIViewController *vc, UIView *bar, UIViewController *dest) {
    NSMutableArray *a = [NSMutableArray array];
    UINavigationItem *it = vc.navigationItem, *dit = dest.navigationItem;
    NSMutableSet *destViews = [NSMutableSet set];
    if (dit.titleView) [destViews addObject:[NSValue valueWithNonretainedObject:dit.titleView]];
    for (UIBarButtonItem *b in [(dit.leftBarButtonItems ?: @[]) arrayByAddingObjectsFromArray:dit.rightBarButtonItems ?: @[]]) if (b.customView) [destViews addObject:[NSValue valueWithNonretainedObject:b.customView]];
    void (^add)(UIView *) = ^(UIView *v) { if (v && ![a containsObject:v] && ![destViews containsObject:[NSValue valueWithNonretainedObject:v]]) [a addObject:v]; };
    add(it.titleView);
    for (UIBarButtonItem *b in [(it.leftBarButtonItems ?: @[]) arrayByAddingObjectsFromArray:it.rightBarButtonItems ?: @[]]) add(b.customView);
    NSString *t = it.titleView ? nil : (it.title ?: vc.title);
    NSString *dt = dit.title ?: dest.title;
    if (t.length && bar && ![t isEqualToString:dt ?: @""]) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[bar, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 300) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if ([x isKindOfClass:[UILabel class]] && [((UILabel *)x).text isEqualToString:t]) { add(x); continue; }
            if (d < 7) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
    }
    return a;
}
static void WCGCGBarsRestoreLeaving(UIViewController *vc, NSMutableDictionary *sv, id<UIViewControllerTransitionCoordinator> tc, UIViewController *dest, BOOL isPop) {
    NSMapTable *saved = sv[@"bars"];
    UIView *nb = vc.navigationController.navigationBar;
    NSArray *keys = [[saved keyEnumerator] allObjects] ?: @[];
    NSMutableArray *shared = [NSMutableArray array], *inView = [NSMutableArray array];
    NSMutableArray *vals = [NSMutableArray array];
    for (UIView *b in keys) { [(b == nb ? shared : inView) addObject:b]; }
    for (UIView *b in keys) [vals addObject:[saved objectForKey:b] ?: @1];
    NSArray *items = WCGCGChatItemViews(vc, nb, dest);
    NSMutableArray *itemState = [NSMutableArray array];
    [UIView performWithoutAnimation:^{
        for (UIView *x in items) { [itemState addObject:@[@(x.hidden), @(x.alpha)]]; x.hidden = YES; x.alpha = 0; }
        for (UIView *b in inView) if (b.alpha > 0.001) b.alpha = 0;
    }];
    static int dn = 0;
    if (dn < 5) {
        dn++;
        NSMutableString *m = [NSMutableString stringWithFormat:@"pop bars dump kind=%@ kept=", isPop ? @"pop" : @"push"];
        for (UIView *b in inView) [m appendFormat:@"%@,", NSStringFromClass([b class])];
        [m appendFormat:@" items=%lu(", (unsigned long)items.count];
        for (UIView *x in items) [m appendFormat:@"%@,", NSStringFromClass([x class])];
        [m appendFormat:@") bar=%@", shared.count ? [NSString stringWithFormat:@"%.2f", [vals[[keys indexOfObject:shared.firstObject]] doubleValue]] : @"none"];
        WCGDiagLog(m);
    }
    __weak UIViewController *wv = vc;
    [tc animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> c) {
        for (UIView *b in shared) b.alpha = [vals[[keys indexOfObject:b]] doubleValue];
    } completion:^(id<UIViewControllerTransitionCoordinatorContext> c) {
        @try {
            UIViewController *v = wv;
            BOOL cancelled = [c isCancelled] && v && WCGChatGlassEnabled() && v.navigationController.topViewController == v;
            NSMutableDictionary *s2 = v ? objc_getAssociatedObject(v, &kWCGCGVCSavedKey) : nil;
            __block NSMapTable *sm = s2[@"bars"];
            [UIView performWithoutAnimation:^{
                for (NSUInteger i = 0; i < items.count && i < itemState.count; i++) { UIView *x = items[i]; x.hidden = [itemState[i][0] boolValue]; x.alpha = [itemState[i][1] doubleValue]; }
                if (cancelled && s2) {   // 还在聊天页：原值记回，栏重藏
                    if (!sm) { sm = [NSMapTable weakToStrongObjectsMapTable]; s2[@"bars"] = sm; }
                    for (NSUInteger i = 0; i < keys.count; i++) { UIView *b = keys[i]; if (![sm objectForKey:b]) [sm setObject:vals[i] forKey:b]; }
                    WCGCGBarsHide(v, s2);
                } else {
                    for (UIView *b in inView) b.alpha = [vals[[keys indexOfObject:b]] doubleValue];
                    for (UIView *b in keys) [sm removeObjectForKey:b];
                }
            }];
            static int rn = 0;
            if (rn < 5) { rn++; WCGDiagLog([NSString stringWithFormat:@"pop bars restore cancelled=%d kind=%@", cancelled, isPop ? @"pop" : @"push"]); }
        } @catch (__unused NSException *e) {}
    }];
}
static void WCGCGHairApply(UIViewController *vc, NSMutableDictionary *sv);   // 0.1-2b
static void WCGCGNavApply(UIViewController *vc) {
    UINavigationController *nav = vc.navigationController;
    if (!nav || nav.topViewController != vc) return;
    NSMutableDictionary *sv = WCGCGVCSaved(vc, YES);
    UIView *bar = WCGCGFindBar(vc);
    @try { WCGCGBarTreeDump(bar, vc); } @catch (__unused NSException *e) {}
    WCGCGBarsHide(vc, sv);
    WCGCGOverlay *ov = WCGCGOverlayOf(vc, YES);
    UIView *lastV = vc.view.subviews.lastObject;
    UIView *embW = WCGSearchEmbedFrontView(vc.view);   // 0.1-4m：搜索在聊天页里开着：包装视图最上面、浮层在它下面
    if (embW) {
        if (lastV != embW) [vc.view bringSubviewToFront:embW];
        if ([vc.view.subviews indexOfObject:ov] > [vc.view.subviews indexOfObject:embW]) [vc.view insertSubview:ov belowSubview:embW];
    } else if (lastV != ov) {
        // 长按表情的静态截图（挡触摸的 UIImageView）盖在最上面时，浮层放到它下面
        if ([lastV isKindOfClass:[UIImageView class]] && lastV.userInteractionEnabled) { if ([vc.view.subviews indexOfObject:ov] + 2 != vc.view.subviews.count) [vc.view insertSubview:ov belowSubview:lastV]; }
        else [vc.view bringSubviewToFront:ov];
    }
    WCGCGOverlayLayout(ov);
    // 浮层底边（窗口坐标）：表格的 contentInset.top 按它算
    sv[@"ovB"] = @([ov convertPoint:CGPointMake(0, CGRectGetMaxY(ov.bounds)) toView:nil].y);
    @try { WCGCGHairApply(vc, sv); } @catch (__unused NSException *e) {}   // 0.1-2b 第 1 项
    if (!sv[@"ovLogged"]) {
        sv[@"ovLogged"] = @YES;
        if (!WCGDiagChanged(@"cg.overlay", [NSString stringWithFormat:@"%@|%@|%.0f", bar ? NSStringFromClass([bar class]) : @"none", ov.titleLabel.text ?: @"", [sv[@"ovB"] doubleValue]])) return;   // 0.1-2z：同一个群再进不再记
        UIBarButtonItem *more = nil;
        for (UIBarButtonItem *it in vc.navigationItem.rightBarButtonItems) if (it.tag != kWCGTagChatSearchBtn) { more = it; break; }
        WCGDiagLog([NSString stringWithFormat:@"chat glass overlay on bar=%@ bars=%lu ovB=%.0f back=%@ more=%@ search=%d title=%@", bar ? NSStringFromClass([bar class]) : @"none",
            (unsigned long)[(NSMapTable *)sv[@"bars"] count], [sv[@"ovB"] doubleValue],
            vc.navigationItem.leftBarButtonItems.count ? WCGCGItemDesc(vc.navigationItem.leftBarButtonItems.firstObject) : @"(bar ctl / pop)",
            more ? WCGCGItemDesc(more) : @"(bar btn)", !ov.search.hidden, ov.titleLabel.text ?: @""]);
    }
}
// ================= 0.1-2b 第 1 项：浮层下面那条整宽细线 =================
// 0.1-2b：设备截图上浮层正下方还有一条 1px 整宽的线（导航栏已 alpha 0，线不在栏里）。在导航控制器视图（≤ 7 层，不进滚动视图 / 我们的浮层 / 已藏的栏）
// 和聊天页视图里找：看得见、高 ≤ 1.5pt、宽 ≥ 90% 屏宽、窗口 y 在 [0, 浮层底边 + 60] 的视图和纯图层（两层），hidden = YES（原值记在聊天页上）；
// 系统导航栏的 shadowImage / standardAppearance.shadowColor 也清掉（原值记着）。关掉 / 离开聊天页换回。每个聊天页记一次 `chat glass hairline`。
static BOOL WCGCGHairGeom(CGRect wr, CGFloat W, CGFloat maxY) {
    return wr.size.height > 0 && wr.size.height <= 1.5 && wr.size.width >= W * 0.9 && CGRectGetMinY(wr) >= -1 && CGRectGetMinY(wr) <= maxY;
}
// ================= 0.1-2d 第 3 项：细线藏住不再回来 =================
// 设备截图：滚动之后 y≈98 那条线又出来了（微信滚动时自己把它 hidden / alpha 设回去）。现在找到的线视图用 WCGPinInvisible 钉成隐身
// （isa 换成 WCGPin_ 子类：setHidden: / setAlpha: / setBackgroundColor: 永远是 YES / 0 / 透明，微信想要的值记着，换回时用它最后想要的）；
// 记进全局弱表 gWCGCGHairViews。再兜底：聊天表格 layoutSubviews（滚动每帧）0.25 秒一次查一遍记着的线 / 图层，1.5 秒一次整个重扫（新加的线）；
// 导航栏类（WCCustomNavigationBar 等，非 UIKit）运行时钩 layoutSubviews，排完再藏一遍；右滑返回取消（转场 cancelled）马上重藏。
// KVO 过的视图钉不了：退回 hidden = YES + 上面的兜底。诊断 chat glass hairline sticky via=isa|plain cls= frame=（≤ 2）。
static NSHashTable *gWCGCGHairViews = nil;
static BOOL WCGCGHairStick(UIView *x) {
    if (!gWCGCGHairViews) gWCGCGHairViews = [NSHashTable weakObjectsHashTable];
    [gWCGCGHairViews addObject:x];
    BOOL ok = WCGPinInvisible(x, YES);
    static int ln = 0;
    if (ln < 2) { ln++; WCGDiagLog([NSString stringWithFormat:@"chat glass hairline sticky via=%@ cls=%@ frame=%@", ok ? @"isa" : @"plain", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:nil])]); }
    return ok;
}
static void WCGCGHookBarLayout(UIView *self, SEL _cmd);
static IMP WCGCGOrigFor(id self, SEL _cmd);
static void WCGCGHairHookBar(UIView *bar) {
    Class c = [bar class];
    NSString *cn = NSStringFromClass(c);
    if ([cn hasPrefix:@"UI"] || [cn hasPrefix:@"_UI"] || !gWCGCGOrig) return;
    NSString *k = [cn stringByAppendingString:@"|layoutSubviews"];
    if (gWCGCGOrig[k]) return;
    gWCGCGOrig[k] = [NSValue valueWithPointer:NULL];   // 只试一次
    IMP orig = NULL;
    @try { MSHookMessageEx(c, @selector(layoutSubviews), (IMP)WCGCGHookBarLayout, &orig); } @catch (__unused NSException *e) { orig = NULL; }
    if (orig) gWCGCGOrig[k] = [NSValue valueWithPointer:(const void *)orig];
    WCGDiagLog([NSString stringWithFormat:@"chat glass hairline bar hook cls=%@ ok=%d", cn, orig != NULL]);
}
// ================= 0.1-2c：细线（第二次）=================
// 0.1-2b 设备诊断：`chat glass hairline hid=0`——上面的扫描跳过了 alpha 0 的视图，而线就在已藏（alpha 0）的 WCCustomNavigationBar 里：
// 栏树里有 `UIView{{0, 44}, {440, 0.33}}`（窗口 y ≈ 98，有时后加进来）；另外 MMNewMsgContentNavBar{0,0,440,98} 也在聊天页视图里。
// 只在这几处找（不看 alpha）：导航栏（WCGCGBarsOf）、聊天页视图里类名含 NavBar / NavigationBar 的视图、聊天页视图的直接子视图（只看自己）；
// 视图和图层递归（≤ 6 层）：高 ≤ 1.5、宽 ≥ 300、窗口 y 在栏底 ±4 → hidden；图层 shadowOpacity > 0 且底边在栏底 ±4、宽 ≥ 300 → shadowOpacity 0；
// borderWidth > 0、底边在栏底 ±4、宽 ≥ 300、高 ≤ 120 → borderWidth 0。原值记在 sv[@"hair"]（种类 v / l / so / bw），WCGCGHairRestore 换回。
static BOOL WCGCGHair2Near(CGRect wr, CGFloat y0) { return wr.size.width >= 300 && fabs(CGRectGetMaxY(wr) - y0) <= 4; }
static void WCGCGHair2Layer(CALayer *l, CALayer *winL, CGFloat y0, NSMapTable *saved, NSMutableArray *found, int d, BOOL viewLayer) {
    if (!l || d > 6) return;
    CGRect wr = [l convertRect:l.bounds toLayer:winL];
    NSString *cn = NSStringFromClass([l class]);
    if (!viewLayer && !l.hidden && wr.size.height > 0 && wr.size.height <= 1.5 && WCGCGHair2Near(wr, y0)) {
        if (![saved objectForKey:l]) [saved setObject:@[@NO, @"l"] forKey:l];
        l.hidden = YES;
        [found addObject:[NSString stringWithFormat:@"L %@%@", cn, NSStringFromCGRect(wr)]];
        return;
    }
    if (l.shadowOpacity > 0 && WCGCGHair2Near(wr, y0)) {
        if (![saved objectForKey:l]) [saved setObject:@[@(l.shadowOpacity), @"so"] forKey:l];
        l.shadowOpacity = 0;
        [found addObject:[NSString stringWithFormat:@"shadow %@%@", cn, NSStringFromCGRect(wr)]];
    }
    if (l.borderWidth > 0 && wr.size.height <= 120 && WCGCGHair2Near(wr, y0)) {
        if (![saved objectForKey:l]) [saved setObject:@[@(l.borderWidth), @"bw"] forKey:l];
        l.borderWidth = 0;
        [found addObject:[NSString stringWithFormat:@"border %@%@", cn, NSStringFromCGRect(wr)]];
    }
    for (CALayer *sl in [l.sublayers copy]) if (![sl.delegate isKindOfClass:[UIView class]]) WCGCGHair2Layer(sl, winL, y0, saved, found, d + 1, NO);
}
static void WCGCGHair2View(UIView *x, CALayer *winL, CGFloat y0, NSMapTable *saved, NSMutableArray *found, int d, BOOL recurse) {
    if (!x || d > 6 || [x isKindOfClass:[WCGCGOverlay class]] || [x isKindOfClass:[UIScrollView class]]) return;
    CGRect wr = [x convertRect:x.bounds toView:nil];
    if (d > 0 && !x.hidden && wr.size.height > 0 && wr.size.height <= 1.5 && WCGCGHair2Near(wr, y0)) {
        if (![saved objectForKey:x]) { BOOL h0 = x.hidden; [saved setObject:@[@(h0), @"v", @(WCGCGHairStick(x))] forKey:x]; }   // 0.1-2d：钉成隐身
        x.hidden = YES;
        [found addObject:[NSString stringWithFormat:@"%@%@", NSStringFromClass([x class]), NSStringFromCGRect(wr)]];
        return;
    }
    WCGCGHair2Layer(x.layer, winL, y0, saved, found, 0, YES);
    if (recurse) for (UIView *c in x.subviews) WCGCGHair2View(c, winL, y0, saved, found, d + 1, YES);
}
static void WCGCGHair2Dump(UIView *x, NSMutableString *ms, int d) {
    if (d > 4 || ms.length > 3500) return;
    CALayer *l = x.layer;
    [ms appendFormat:@"\n  %*s%@%@%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:nil]), x.hidden ? @" H" : @"", x.alpha < 0.01 ? @" A0" : @"",
        l.contents ? @" contents" : @"", l.shadowOpacity > 0 ? [NSString stringWithFormat:@" so=%.2f", l.shadowOpacity] : @"", l.borderWidth > 0 ? [NSString stringWithFormat:@" bw=%.2f", l.borderWidth] : @""];
    for (CALayer *sl in l.sublayers) if (![sl.delegate isKindOfClass:[UIView class]])
        [ms appendFormat:@"\n  %*sL %@%@%@", d * 2 + 2, "", NSStringFromClass([sl class]), NSStringFromCGRect([sl convertRect:sl.bounds toLayer:x.window.layer]), sl.hidden ? @" H" : @""];
    for (UIView *c in x.subviews) WCGCGHair2Dump(c, ms, d + 1);
}
static void WCGCGHair2Apply(UIViewController *vc, NSMutableDictionary *sv, NSMapTable *saved, NSMutableArray *found) {
    UIView *iv = vc.view;
    UIWindow *win = iv.window;
    if (!win) return;
    NSHashTable *bars = WCGCGBarsOf(vc);
    NSMutableArray *navBars = [NSMutableArray array];
    for (UIView *c in iv.subviews) if (WCGClassNameHas([c class], @"NavBar", 0) || WCGClassNameHas([c class], @"NavigationBar", 0)) [navBars addObject:c];
    // 栏底（窗口 y）：微信导航栏的底边，没有就安全区顶 + 44
    CGFloat y0 = win.safeAreaInsets.top + 44;
    for (UIView *b in bars) { CGRect r = [b convertRect:b.bounds toView:nil]; if (r.size.height >= 30 && r.size.height <= 120) { y0 = CGRectGetMaxY(r); break; } }
    for (UIView *b in bars) WCGCGHairHookBar(b);   // 0.1-2d
    for (UIView *b in bars) WCGCGHair2View(b, win.layer, y0, saved, found, 0, YES);
    for (UIView *b in navBars) if (![bars containsObject:b]) WCGCGHair2View(b, win.layer, y0, saved, found, 0, YES);
    for (UIView *c in iv.subviews) if (![navBars containsObject:c] && ![bars containsObject:c]) WCGCGHair2View(c, win.layer, y0, saved, found, 1, NO);
    sv[@"hairY0"] = @(y0);
    // 一次也没找到：把 MMNewMsgContentNavBar / 栏的树（含 shadow / border / contents）记一次，下次诊断看
    static int dumpN = 0;
    if (!saved.count && !sv[@"hair2Dumped"] && dumpN < 2) {
        sv[@"hair2Dumped"] = @YES; dumpN++;
        NSMutableString *ms = [NSMutableString stringWithFormat:@"chat glass hairline2 none y0=%.1f tree:", y0];
        for (UIView *b in navBars) WCGCGHair2Dump(b, ms, 0);
        for (UIView *b in bars) WCGCGHair2Dump(b, ms, 0);
        WCGDiagLog(ms);
    }
}
static void WCGCGHairApply(UIViewController *vc, NSMutableDictionary *sv) {
    UINavigationController *nav = vc.navigationController;
    UIView *root = nav ? nav.view : vc.view;
    UIWindow *win = vc.view.window;
    if (!root || !win) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - [sv[@"hairAt"] doubleValue] < 0.5) return;   // 布局很频繁：0.5 秒最多扫一次
    sv[@"hairAt"] = @(now);
    CGFloat W = win.bounds.size.width;
    CGFloat maxY = [sv[@"ovB"] doubleValue] + 60;
    NSMapTable *saved = sv[@"hair"];
    if (!saved) { saved = [NSMapTable weakToStrongObjectsMapTable]; sv[@"hair"] = saved; }
    NSMutableArray *found = [NSMutableArray array];
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[root, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 900) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != root && (x.hidden || x.alpha < 0.01)) continue;
        if ([x isKindOfClass:[UIScrollView class]] || [x isKindOfClass:[WCGCGOverlay class]] || (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagChatOverlay)) continue;
        if (x != root && WCGCGHairGeom([x convertRect:x.bounds toView:nil], W, maxY)) {
            if (![saved objectForKey:x]) { BOOL h0 = x.hidden; [saved setObject:@[@(h0), @"v", @(WCGCGHairStick(x))] forKey:x]; }   // 0.1-2d：钉成隐身
            x.hidden = YES;
            [found addObject:[NSString stringWithFormat:@"%@%@", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:nil])]];
            continue;
        }
        // 这个视图自己的纯图层（两层）
        NSMutableArray *ls = [NSMutableArray arrayWithArray:x.layer.sublayers ?: @[]];
        for (NSUInteger j = 0; j < ls.count && j < 80; j++) {
            CALayer *l = ls[j];
            if ([l.delegate isKindOfClass:[UIView class]] || l.hidden) continue;
            CGRect wr = [l convertRect:l.bounds toLayer:win.layer];
            if (WCGCGHairGeom(wr, W, maxY)) {
                if (![saved objectForKey:l]) [saved setObject:@[@NO, @"l"] forKey:l];
                l.hidden = YES;
                [found addObject:[NSString stringWithFormat:@"L %@%@", NSStringFromClass([l class]), NSStringFromCGRect(wr)]];
                continue;
            }
            if (l.superlayer == x.layer) [ls addObjectsFromArray:l.sublayers ?: @[]];
        }
        if (d < 7) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    NSUInteger before = saved.count;
    @try { WCGCGHair2Apply(vc, sv, saved, found); } @catch (__unused NSException *e) {}   // 0.1-2c
    // 系统导航栏的阴影线（微信的栏多半不是系统外观，清了也没坏处；原值记着）
    UINavigationBar *nb = nav.navigationBar;
    if (nb && !sv[@"navShadow"]) {
        NSMutableDictionary *o = [NSMutableDictionary dictionary];
        if (nb.shadowImage) o[@"img"] = nb.shadowImage;
        if (@available(iOS 13.0, *)) { if (nb.standardAppearance) o[@"std"] = nb.standardAppearance; }
        sv[@"navShadow"] = o;
        @try {
            nb.shadowImage = [UIImage new];
            if (@available(iOS 13.0, *)) {
                UINavigationBarAppearance *a = [nb.standardAppearance copy];
                if (a) { a.shadowColor = [UIColor clearColor]; a.shadowImage = nil; nb.standardAppearance = a; }
            }
        } @catch (__unused NSException *e) {}
    }
    static int hairLogN = 0;
    // 0.1-2c：第一次 + 之后又藏了新的（线可能后加进来）都记，共 ≤ 10 条
    if ((!sv[@"hairLogged"] || saved.count > before) && hairLogN < 10) {
        sv[@"hairLogged"] = @YES; hairLogN++;
        WCGDiagLog([NSString stringWithFormat:@"chat glass hairline hid=%lu total=%lu maxY=%.0f y0=%.1f root=%@ %@", (unsigned long)found.count, (unsigned long)saved.count, maxY, [sv[@"hairY0"] doubleValue], NSStringFromClass([root class]), [found componentsJoinedByString:@" "]]);
    }
}
static void WCGCGHairRestore(NSMutableDictionary *sv, UIViewController *vc) {
    NSMapTable *saved = sv[@"hair"];
    for (id o in [[saved keyEnumerator] allObjects]) {
        NSArray *v = [saved objectForKey:o];
        if ([v[1] isEqualToString:@"v"]) {
            [gWCGCGHairViews removeObject:o];
            if (v.count > 2 && [v[2] boolValue]) WCGPinInvisible((UIView *)o, NO);   // 0.1-2d：解钉（换回微信最后想要的 hidden / alpha / 底色）
            else ((UIView *)o).hidden = [v[0] boolValue];
        }
        else if ([v[1] isEqualToString:@"so"]) ((CALayer *)o).shadowOpacity = [v[0] floatValue];   // 0.1-2c
        else if ([v[1] isEqualToString:@"bw"]) ((CALayer *)o).borderWidth = [v[0] doubleValue];   // 0.1-2c
        else ((CALayer *)o).hidden = [v[0] boolValue];
    }
    [saved removeAllObjects];
    NSDictionary *ns = sv[@"navShadow"];
    UINavigationBar *nb = vc.navigationController.navigationBar;
    if (ns && nb) {
        @try {
            nb.shadowImage = ns[@"img"];
            if (@available(iOS 13.0, *)) { if (ns[@"std"]) nb.standardAppearance = ns[@"std"]; }
        } @catch (__unused NSException *e) {}
    }
    [sv removeObjectForKey:@"navShadow"];
}
// 0.1-2d 第 3 项：记着的线 / 图层再藏一遍（便宜）；1.5 秒一次整个重扫
static void WCGCGHairReassert(NSMapTable *saved) {
    for (id o in [[saved keyEnumerator] allObjects]) {
        NSArray *v = [saved objectForKey:o];
        NSString *k = v[1];
        if ([k isEqualToString:@"v"]) { UIView *x = o; if (!x.hidden) x.hidden = YES; if (!x.layer.hidden) x.layer.hidden = YES; }
        else if ([k isEqualToString:@"so"]) { if (((CALayer *)o).shadowOpacity > 0) ((CALayer *)o).shadowOpacity = 0; }
        else if ([k isEqualToString:@"bw"]) { if (((CALayer *)o).borderWidth > 0) ((CALayer *)o).borderWidth = 0; }
        else if (!((CALayer *)o).hidden) ((CALayer *)o).hidden = YES;
    }
}
static void WCGCGHairScrollTick(UIViewController *vc) {
    NSMutableDictionary *sv = objc_getAssociatedObject(vc, &kWCGCGVCSavedKey);
    if (!sv || vc.navigationController.topViewController != vc || !vc.view.window) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - [sv[@"hairTick"] doubleValue] < 0.25) return;
    sv[@"hairTick"] = @(now);
    NSMapTable *saved = sv[@"hair"];
    if (saved.count) WCGCGHairReassert(saved);
    if (now - [sv[@"hairAt"] doubleValue] >= 1.5) WCGCGHairApply(vc, sv);
    @try { WCGCGPinBarApply(vc, sv); } @catch (__unused NSException *e) {}   // 0.1-2h 第 5 项：置顶横幅每 0.25 秒按现在的 frame 重排（不缓存位置；条数变了玻璃跟着增减）
}
static void WCGCGHookBarLayout(UIView *self, SEL _cmd) {
    IMP o = WCGCGOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL))o)(self, _cmd);
    if (!gWCGCGHairViews.count) return;
    @try { for (UIView *x in gWCGCGHairViews.allObjects) if (!x.layer.hidden && [x isDescendantOfView:self]) { x.hidden = YES; x.layer.hidden = YES; } } @catch (__unused NSException *e) {}
}
static void WCGCGOverlayRemove(UIViewController *vc) {
    WCGCGOverlay *ov = vc.isViewLoaded ? WCGCGOverlayOf(vc, NO) : nil;
    [ov.titleTimer invalidate];
    [ov removeFromSuperview];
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
        if ([x isKindOfClass:[UIScrollView class]] || [x isKindOfClass:[WCGCGOverlay class]] || (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagNavGlass) || x.tag == kWCGTagEdgeBlur) continue;   // 0.1-2e：渐变模糊不当 band 藏
        if (x != iv && [x isKindOfClass:[UIVisualEffectView class]]) {
            CGRect r = [x convertRect:x.bounds toView:iv];
            if (!x.hidden && r.origin.y <= 4 && r.size.width >= W * 0.8 && r.size.height >= 30 && r.size.height <= 160) { x.hidden = YES; [hid addObject:x]; n++; }
            continue;
        }
        if (d < 3) for (UIView *s in x.subviews) [q addObject:@[s, @(d + 1)]];
    }
    if (n && gWCGCGLogN < 12 && WCGDiagChanged(@"cg.band", [NSString stringWithFormat:@"%lu", (unsigned long)n])) { gWCGCGLogN++; WCGDiagLog([NSString stringWithFormat:@"chat glass top band hidden n=%lu", (unsigned long)n]); }   // 0.1-2z：变了才记
}
// ================= 0.1-2e 第 4 项：置顶消息横幅（tag 62）=================
// 截图：导航下面的置顶消息横幅是不透明白底，顶部区域整块不透明。设备树：聊天页视图里 MMNewMsgContentNavBar{0,0,440,165}：
//   UIView{0,0,440,165} > UIVisualEffectView（整块磨砂底，高 165 > 0.1-1 藏顶部 band 的上限 160，所以没藏）+ UIView{0,165,440,0.33}（细线），
//   UIView{0,0,440,0} > MMMsgCommonTipsView > UIView{0,8,424,45}（横幅本体：UIView H 底、UIButton 盖满、图标、两行 MMUILabel …）。
// 现在：栏（类名含 NewMsgContentNavBar，聊天页视图 3 层内）里整宽、高 ≥ 60% 的底（是 / 含 UIVisualEffectView 或有底色、不包着横幅）钉成隐身（WCGPinInvisible，钉不了就 hidden），
//   栏和横幅祖先的底色清掉；横幅 = 类名含 TipsView / TopMsg / PinMsg / Notice / Pin 的视图里（或它自己）看得见、高 30–70、宽 ≥ 200 的那块：
//   左右各缩到窗口 16pt（WCGPinFrame X/宽），自己底色 / 铺满它的有底色子视图清掉、阴影 / 边框去掉，最底下垫玻璃胶囊（tag 9488，圆角 min(高/2, 24)），
//   盖满它的按钮（没有就横幅自己）挂按下动画（整块缩）。原值全记在聊天页 sv[@"pin"]，关掉 / 换回全部恢复。诊断 `chat glass pinbar …`（前 3 次）+ 第一次的树。
static UIView *WCGCGPinBarFind(UIViewController *vc) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[vc.view, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 300) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != vc.view && WCGClassNameHas([x class], @"NewMsgContentNavBar", 0)) return x;
        if ([x isKindOfClass:[UIScrollView class]] || [x isKindOfClass:[WCGCGOverlay class]]) continue;
        if (d < 3) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    return nil;
}
static BOOL WCGCGPinIsTipsCls(UIView *x) {
    NSString *cn = NSStringFromClass([x class]);
    for (NSString *k in @[@"TipsView", @"TopMsg", @"PinMsg", @"Notice", @"Pinned", @"TopBar"]) if ([cn rangeOfString:k].location != NSNotFound) return YES;
    return NO;
}
// ================= 0.1-2h 第 5 项：置顶横幅玻璃对齐 + 多条置顶 =================
// 用户截图（群聊，0.1-2g）：玻璃胶囊顶到导航标题胶囊下沿（约 107–150pt），下面还露出一条灰色窄条（约 145–157pt，多条置顶时微信叠在后面的卡片）。
// 诊断环里没有置顶的行（被挤掉），所以这里每一步都按视图现在的 frame 算、不缓存位置，并补诊断：
//   • 卡片：栏（NewMsgContentNavBar）里所有看得见的「横幅类」视图（类名含 TipsView / TopMsg / PinMsg / Notice / Pinned / TopBar，不再往里套）
//     的直接子视图中 高 30–70、宽 ≥ 200 的每一块（没有就它自己）都是一张卡片——多条置顶叠着时每张都处理；
//   • 每张卡片：底色 / 铺满的底图（图片钉隐身）/ 阴影 / 边框去掉（原值记着，关掉换回），最底下一块玻璃（tag 9488），frame = 卡片现在的 bounds（每次重设），
//     左右缩到窗口 16pt：按微信第一次给的位置算相对最宽那张的缩进（叠在后面的窄卡片照样比前面窄）；
//   • 不再挂在已经不是卡片的视图上的玻璃（置顶条数变了 / 卡片复用）拿掉；
//   • 往下挪：横幅类视图（最外层）整体 transform 下移，使卡片最上沿 ≥ 浮层（‹ / 标题 / 🔍）底边 + 6（不再压着标题胶囊）；
//     transform 不是我们设的（微信在做展开 / 收起动画）就不动它。
// 诊断：`pin banner v2 cls= content=<卡片窗口坐标…> glass= nav= pins= ty= via=`（变了才记，5 秒最多一行）；
//   `pin banner v2 dump`（一次：栏下 6 层每个视图 类 / 窗口 frame / hidden / alpha / 底色 / contents）。
static void WCGCGPinDump(UIView *x, NSMutableString *ms, int d) {
    if (d > 6 || ms.length > 5000) return;
    UIColor *bg = x.backgroundColor;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    NSString *bgs = @"-";
    if (bg && [bg getRed:&r green:&g blue:&b alpha:&a] && a > 0.01) bgs = [NSString stringWithFormat:@"#%02X%02X%02X/%.2f", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255), a];
    [ms appendFormat:@"\n  %*s%@%@ bg=%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:nil]), bgs,
        x.hidden ? @" H" : @"", x.alpha < 0.99 ? [NSString stringWithFormat:@" a=%.2f", x.alpha] : @"", x.layer.contents ? @" contents" : @"", x.tag ? [NSString stringWithFormat:@" tag=%ld", (long)x.tag] : @""];
    for (UIView *c in x.subviews) WCGCGPinDump(c, ms, d + 1);
}
static void WCGCGPinCards(UIView *bar, NSMutableArray *tipsOut, NSMutableArray *cardsOut) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[bar, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 300) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag == kWCGTagPinGlass) continue;
        if (x != bar && WCGCGPinIsTipsCls(x)) {
            if (x.hidden || x.alpha < 0.01) continue;
            [tipsOut addObject:x];
            NSUInteger n0 = cardsOut.count;
            for (UIView *c in x.subviews) {
                if (c.hidden || c.alpha < 0.01 || c.tag == kWCGTagPinGlass) continue;
                CGSize z = c.bounds.size;
                if (z.height >= 30 && z.height <= 70 && z.width >= 200) [cardsOut addObject:c];
            }
            if (cardsOut.count == n0 && x.bounds.size.height >= 30 && x.bounds.size.height <= 70 && x.bounds.size.width >= 200) [cardsOut addObject:x];
            continue;   // 横幅类视图里面不再往下找
        }
        if (d < 4) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
}
static NSMutableDictionary *WCGCGPinSaved(NSMutableDictionary *sv) {
    NSMutableDictionary *ps = sv[@"pin"];
    if (!ps) {
        ps = [@{@"bg": [NSMapTable weakToStrongObjectsMapTable], @"inv": [NSHashTable weakObjectsHashTable], @"hid": [NSHashTable weakObjectsHashTable],
                @"pinF": [NSHashTable weakObjectsHashTable], @"lay": [NSMapTable weakToStrongObjectsMapTable], @"glass": [NSHashTable weakObjectsHashTable],
                @"orig": [NSMapTable weakToStrongObjectsMapTable], @"tf": [NSMapTable weakToStrongObjectsMapTable],
                @"peekG": [NSHashTable weakObjectsHashTable]} mutableCopy];
        sv[@"pin"] = ps;
    }
    return ps;
}
static void WCGCGPinClearBg(NSMutableDictionary *ps, UIView *x) {
    if (!WCGColorVisible(x.backgroundColor)) return;
    NSMapTable *bg = ps[@"bg"];
    if (![bg objectForKey:x]) [bg setObject:x.backgroundColor forKey:x];
    x.backgroundColor = [UIColor clearColor];
}
static void WCGCGPinBarRestore(NSMutableDictionary *sv) {
    NSMutableDictionary *ps = sv[@"pin"];
    if (!ps) return;
    for (UIView *g in [(NSHashTable *)ps[@"glass"] allObjects]) [g removeFromSuperview];
    for (UIView *g in [(NSHashTable *)ps[@"peekG"] allObjects]) [g removeFromSuperview];   // 0.1-2i 第 2 项
    for (UIView *x in [(NSHashTable *)ps[@"pinF"] allObjects]) { WCGPinFrame(x, 0, CGRectZero); [x.superview setNeedsLayout]; }
    for (UIView *x in [(NSHashTable *)ps[@"inv"] allObjects]) WCGPinInvisible(x, NO);
    for (UIView *x in [(NSHashTable *)ps[@"hid"] allObjects]) x.hidden = NO;
    NSMapTable *bg = ps[@"bg"];
    for (UIView *x in [[bg keyEnumerator] allObjects]) x.backgroundColor = [bg objectForKey:x];
    NSMapTable *lay = ps[@"lay"];
    for (UIView *x in [[lay keyEnumerator] allObjects]) { NSArray *v = [lay objectForKey:x]; x.layer.shadowOpacity = [v[0] floatValue]; x.layer.borderWidth = [v[1] doubleValue]; }
    NSMapTable *tf = ps[@"tf"];   // 我们设的下移：还原（只在现在还是我们设的那个时）
    for (UIView *x in [[tf keyEnumerator] allObjects]) { NSArray *v = [tf objectForKey:x]; if (CGAffineTransformEqualToTransform(x.transform, CGAffineTransformMakeTranslation(0, [v[1] doubleValue]))) x.transform = [v[0] CGAffineTransformValue]; }
    [sv removeObjectForKey:@"pin"];
}
// 一张卡片：底 / 玻璃 / 左右 16pt / 按下动画；返回玻璃
static UIVisualEffectView *WCGCGPinCardApply(NSMutableDictionary *ps, UIView *bar, UIView *card, CGRect wideOrig) {
    for (UIView *v = card.superview; v && v != bar; v = v.superview) WCGCGPinClearBg(ps, v);
    WCGCGPinClearBg(ps, card);
    NSMapTable *lay = ps[@"lay"];
    if (card.layer.shadowOpacity > 0 || card.layer.borderWidth > 0) {
        if (![lay objectForKey:card]) [lay setObject:@[@(card.layer.shadowOpacity), @(card.layer.borderWidth)] forKey:card];
        card.layer.shadowOpacity = 0; card.layer.borderWidth = 0;
    }
    UIControl *cover = nil;
    for (UIView *c in card.subviews) {
        if (c.tag == kWCGTagPinGlass) continue;
        BOOL full = c.bounds.size.width >= card.bounds.size.width * 0.9 && c.bounds.size.height >= card.bounds.size.height * 0.8;
        if (!full) continue;
        if ([c isKindOfClass:[UIControl class]]) { if (!cover) cover = (UIControl *)c; WCGCGPinClearBg(ps, c); continue; }
        if ([c isKindOfClass:[UIImageView class]] || !c.subviews.count) {
            WCGCGPinClearBg(ps, c);
            if (([c isKindOfClass:[UIImageView class]] || c.layer.contents) && !c.hidden && ![(NSHashTable *)ps[@"inv"] containsObject:c]) {
                if (WCGPinInvisible(c, YES)) [(NSHashTable *)ps[@"inv"] addObject:c]; else { c.hidden = YES; [(NSHashTable *)ps[@"hid"] addObject:c]; }
            }
        }
    }
    // 左右：窗口 16 … 宽 − 16，保持相对最宽那张的缩进（按微信第一次给的窗口坐标）
    UIWindow *win = bar.window;
    CGFloat ww = win.bounds.size.width;
    NSValue *ov = [(NSMapTable *)ps[@"orig"] objectForKey:card];
    CGRect o = ov ? ov.CGRectValue : [card convertRect:card.bounds toView:nil];
    CGFloat inL = MAX(0, o.origin.x - wideOrig.origin.x), inR = MAX(0, CGRectGetMaxX(wideOrig) - CGRectGetMaxX(o));
    CGFloat x0 = 16 + inL, w0 = MAX(100, ww - 32 - inL - inR);
    CGPoint p0 = [card.superview convertPoint:CGPointMake(x0, 0) fromView:nil];
    CGPoint p1 = [card.superview convertPoint:CGPointMake(x0 + w0, 0) fromView:nil];
    CGRect want = CGRectMake(p0.x, 0, p1.x - p0.x, 1);
    if (WCGPinFrame(card, kWCGPinX | kWCGPinW, want)) [(NSHashTable *)ps[@"pinF"] addObject:card];
    else { CGRect f = card.frame; f.origin.x = want.origin.x; f.size.width = want.size.width; WCGSetFrameIfNeeded(card, f); }
    // 玻璃：frame 每次 = 卡片现在的 bounds
    UIVisualEffectView *g = nil;
    for (UIView *c in card.subviews) if (c.tag == kWCGTagPinGlass) g = (UIVisualEffectView *)c;
    if (!g) {
        g = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        g.tag = kWCGTagPinGlass; g.userInteractionEnabled = NO; g.clipsToBounds = YES;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        g.layer.borderWidth = 0.5; g.layer.borderColor = WCGSearchTileBorder().CGColor;
        [card insertSubview:g atIndex:0];
        [(NSHashTable *)ps[@"glass"] addObject:g];
    } else if ([card.subviews indexOfObject:g] != 0) [card insertSubview:g atIndex:0];
    WCGSetFrameIfNeeded(g, card.bounds);
    CGFloat r = MIN(card.bounds.size.height / 2.0, 24);
    if (fabs(g.layer.cornerRadius - r) > 0.1) g.layer.cornerRadius = r;
    if (card.clipsToBounds) card.clipsToBounds = NO;
    WCGPressAnimAttach(cover ?: card, @[card]);
    return g;
}
// ================= 0.1-2i 第 2 项：多条置顶的叠层窄条跟着卡片走 =================
// 诊断 f9698f2c55ff `pin banner v2 dump`：MMNewMsgContentNavBar > UIView{0,0,440,0} 下两个兄弟：
//   UIView{{16, 47}, {408, 12}} bg=#2C2C2C/0.50（叠层窄条，在 MMMsgCommonTipsView 前面 = 在它后面画）和 MMMsgCommonTipsView{{0, 120}}（卡片，我们 transform ty=112）。
//   微信原位：卡片 8…53，窄条 47…59（压在卡片底下 6pt、露出 6pt）。我们只挪了卡片，窄条没动 → 截图 IMG_2889 错位。
// 现在：窄条 = 最外层横幅类视图的兄弟里 看得见、高 4–20、宽 ≥ 200、不是横幅类的那块；
//   • 位置：最外层横幅的 transform 是我们设的（via translate / none）时，窄条 transform = 同一个平移（同一父视图，微信原来的相对位置保持 = 卡片底 − 6）；
//     transform 不是我们设的（微信动画）不动；记在 ps[@"tf"]，关掉时和卡片一起还原；
//   • 底色清掉（记着），里面一块小玻璃（tag 9491）：左右各缩 14pt（比卡片窄）、从卡片底边上 3pt（藏在卡片圆角后）到窄条底，只圆下面两个角；
//     卡片把窄条全盖住 → 玻璃藏起来；
//   • 没有窄条（置顶少了）/ 换了窄条 → 不在现有窄条里的小玻璃拿掉；窄条被微信藏 → 玻璃跟着藏。卡片里藏着的 UIView{16,120,424,45} 不碰。
// 0.1-2k 第 7 项：截图 IMG_2897：卡片玻璃 ≈ y130–176，我们的窄条玻璃（挂在微信窄条里 + 平移 ty）掉到 ≈ y185–198，中间有缝还有一条细线。
// 改：微信的窄条只用来判断「有没有多条置顶」（有 = 显示我们的叠层），它自己（和外层兄弟里的细线：高 ≤ 1.5、宽 ≥ 200）一直钉成看不见（WCGPinInvisible，
// 微信重排 / 滚动也改不回来；关掉时 inv 表还原）；不再给它设平移（以前设过的照样在 Restore 里还原）。
// 叠层玻璃（tag 9491）挂在最下面那张卡片里、插在卡片玻璃（9488）下面，frame 直接按卡片玻璃的最终 frame（同一坐标系，卡片坐标）算：
//   x = 玻璃左 + 12，宽 = 玻璃宽 − 24，y = 玻璃底 − 8，高 14（露出约 6pt），只圆下两角（半径 7），上半截藏在卡片玻璃后面。
// 诊断 `pin banner v4 card=<卡片玻璃窗口 frame> peek=<叠层窗口 frame>|none gap=<叠层顶 − 卡片底，应 = −8> strip=<微信窄条类>|none lines=`
static NSString *WCGCGPinPeekApply(NSMutableDictionary *ps, UIView *outer, NSArray *cards, NSArray *glasses) {
    UIView *peek = nil;
    NSMutableArray *lines = [NSMutableArray array];
    NSHashTable *inv = ps[@"inv"];
    if (outer.superview) for (UIView *x in outer.superview.subviews) {
        if (x == outer || x.tag == kWCGTagPinPeekGlass || x.tag == kWCGTagPinGlass || WCGCGPinIsTipsCls(x)) continue;
        CGSize z = x.bounds.size;
        if (!WCGPinWantsVisible(x)) continue;   // 微信自己藏的（钉过的看微信想要的值）
        if (z.width >= 200 && z.height <= 1.5) { [lines addObject:x]; continue; }
        if (!peek && z.height >= 4 && z.height <= 20 && z.width >= 200) peek = x;
    }
    // 微信的窄条 / 细线：一直看不见（出现就钉）
    for (UIView *x in [lines arrayByAddingObject:peek ?: [NSNull null]]) {
        if (![x isKindOfClass:[UIView class]] || [inv containsObject:x]) continue;
        if (WCGPinInvisible(x, YES)) [inv addObject:x]; else if (!x.hidden) { x.hidden = YES; [(NSHashTable *)ps[@"hid"] addObject:x]; }
    }
    // 叠层挂在最下面那张卡片（它的玻璃）上
    UIView *cardG = nil; CGFloat maxB = -CGFLOAT_MAX;
    for (UIView *g in glasses) { if (!g.superview || g.hidden) continue; CGFloat b = CGRectGetMaxY([g convertRect:g.bounds toView:nil]); if (b > maxB) { maxB = b; cardG = g; } }
    UIView *card = cardG.superview;
    NSHashTable *pg = ps[@"peekG"];
    UIView *g = nil;
    // 多条置顶：微信窄条在（不管它现在被我们藏没藏）
    BOOL multi = peek != nil;   // 微信想显示窄条 = 多条置顶
    if (multi && card) for (UIView *c in card.subviews) if (c.tag == kWCGTagPinPeekGlass) g = c;
    for (UIView *old in [pg allObjects]) if (old != g) { [old removeFromSuperview]; [pg removeObject:old]; }
    if (!multi || !card) return cards.count ? [NSString stringWithFormat:@"pin banner v4 card=%@ peek=none gap=- strip=%@ lines=%lu", cardG ? NSStringFromCGRect([cardG convertRect:cardG.bounds toView:nil]) : @"-", peek ? NSStringFromClass([peek class]) : @"none", (unsigned long)lines.count] : nil;
    if (!g) {
        UIVisualEffectView *ng = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        ng.tag = kWCGTagPinPeekGlass; ng.userInteractionEnabled = NO; ng.clipsToBounds = YES;
        ng.layer.cornerCurve = kCACornerCurveContinuous;
        ng.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        ng.layer.borderWidth = 0.5; ng.layer.borderColor = WCGSearchTileBorder().CGColor;
        [pg addObject:ng];
        g = ng;
    }
    if (g.superview != card) { [g removeFromSuperview]; [card insertSubview:g belowSubview:cardG]; }
    else if ([card.subviews indexOfObject:g] > [card.subviews indexOfObject:cardG]) [card insertSubview:g belowSubview:cardG];
    if (card.clipsToBounds) card.clipsToBounds = NO;
    CGRect cf = cardG.frame;   // 卡片坐标（卡片玻璃 frame = 卡片 bounds）
    CGRect want = CGRectMake(cf.origin.x + 12, CGRectGetMaxY(cf) - 8, MAX(40, cf.size.width - 24), 14);
    WCGSetFrameIfNeeded(g, want);
    if (fabs(g.layer.cornerRadius - 7) > 0.1) g.layer.cornerRadius = 7;
    if (g.hidden) g.hidden = NO;
    CGRect cw = [cardG convertRect:cardG.bounds toView:nil], pw = [g convertRect:g.bounds toView:nil];
    return [NSString stringWithFormat:@"pin banner v4 card=%@ peek=%@ gap=%.1f strip=%@ lines=%lu", NSStringFromCGRect(cw), NSStringFromCGRect(pw), CGRectGetMinY(pw) - CGRectGetMaxY(cw), NSStringFromClass([peek class]), (unsigned long)lines.count];
}
static void WCGCGPinBarApply(UIViewController *vc, NSMutableDictionary *sv) {
    UIView *bar = WCGCGPinBarFind(vc);
    if (!bar || !bar.window) return;
    NSMutableDictionary *ps = WCGCGPinSaved(sv);
    NSMutableArray *tips = [NSMutableArray array], *cards = [NSMutableArray array];
    WCGCGPinCards(bar, tips, cards);
    CGFloat W = bar.bounds.size.width, H = bar.bounds.size.height;
    // 1) 栏的底
    WCGCGPinClearBg(ps, bar);
    for (UIView *x in bar.subviews) {
        if (x.tag == kWCGTagPinGlass) continue;
        BOOL holds = NO;
        for (UIView *c in cards) if ([c isDescendantOfView:x]) { holds = YES; break; }
        if (holds) continue;
        if (x.bounds.size.width < W * 0.9 || x.bounds.size.height < MAX(30, H * 0.6)) continue;
        BOOL ve = [x isKindOfClass:[UIVisualEffectView class]] || WCGColorVisible(x.backgroundColor);
        for (UIView *c in x.subviews) if ([c isKindOfClass:[UIVisualEffectView class]]) ve = YES;
        if (!ve || [(NSHashTable *)ps[@"inv"] containsObject:x]) continue;
        if (WCGPinInvisible(x, YES)) [(NSHashTable *)ps[@"inv"] addObject:x];
        else if (!x.hidden) { x.hidden = YES; [(NSHashTable *)ps[@"hid"] addObject:x]; }
    }
    // 2) 卡片：先记微信第一次给的窗口位置（钉之前），找最宽那张
    NSMapTable *orig = ps[@"orig"];
    for (UIView *c in cards) if (![orig objectForKey:c]) [orig setObject:[NSValue valueWithCGRect:[c convertRect:c.bounds toView:nil]] forKey:c];
    CGRect wide = CGRectNull;
    for (UIView *c in cards) { CGRect o = [[orig objectForKey:c] CGRectValue]; if (CGRectIsNull(wide) || o.size.width > wide.size.width) wide = o; }
    NSMutableArray *glasses = [NSMutableArray array];
    for (UIView *c in cards) { UIVisualEffectView *g = nil; @try { g = WCGCGPinCardApply(ps, bar, c, wide); } @catch (__unused NSException *e) { g = nil; } if (g) [glasses addObject:g]; }
    // 3) 不是现在卡片上的玻璃拿掉（置顶条数变了 / 卡片复用 / 藏了）
    NSUInteger stale = 0;
    for (UIView *g in [(NSHashTable *)ps[@"glass"] allObjects]) if (![glasses containsObject:g]) { [g removeFromSuperview]; [(NSHashTable *)ps[@"glass"] removeObject:g]; stale++; }
    // 4) 往下挪：最外层横幅类视图 transform 下移，卡片上沿 ≥ 浮层底 + 6
    NSString *via = @"-";
    CGFloat ty = 0;
    NSNumber *ovB = sv[@"ovB"];
    UIView *outer = nil;
    for (UIView *t in tips) { BOOL inner = NO; for (UIView *u in tips) if (u != t && [t isDescendantOfView:u]) inner = YES; if (!inner) { outer = t; break; } }
    if (outer && cards.count && ovB) {
        NSMapTable *tfm = ps[@"tf"];
        NSArray *rec = [tfm objectForKey:outer];
        CGFloat curTy = rec ? [rec[1] doubleValue] : 0;
        BOOL ours = CGAffineTransformIsIdentity(outer.transform) || (rec && CGAffineTransformEqualToTransform(outer.transform, CGAffineTransformMakeTranslation(0, curTy)));
        if (!ours) via = @"skip(wechat transform)";
        else {
            if (CGAffineTransformIsIdentity(outer.transform)) curTy = 0;
            CGFloat top = CGFLOAT_MAX;
            for (UIView *c in cards) if ([c isDescendantOfView:outer] || c == outer) top = MIN(top, CGRectGetMinY([c convertRect:c.bounds toView:nil]));
            if (top < CGFLOAT_MAX) {
                CGFloat top0 = top - curTy;   // 没挪时的上沿
                ty = round(MAX(0, ovB.doubleValue + 6 - top0));
                if (fabs(ty - curTy) > 0.5) {
                    if (!rec) [tfm setObject:@[[NSValue valueWithCGAffineTransform:outer.transform], @(ty)] forKey:outer];
                    else [tfm setObject:@[rec[0], @(ty)] forKey:outer];
                    outer.transform = ty > 0.5 ? CGAffineTransformMakeTranslation(0, ty) : [(rec ? rec[0] : [NSValue valueWithCGAffineTransform:CGAffineTransformIdentity]) CGAffineTransformValue];
                }
                via = ty > 0.5 ? @"translate" : @"none";
            }
        }
    }
    // 5) 0.1-2i 第 2 项：多条置顶的叠层窄条（peek strip）
    NSString *peekInfo = WCGCGPinPeekApply(ps, outer, cards, glasses);   // 0.1-2k 第 7 项：按卡片玻璃算，不再平移微信窄条
    // 诊断
    if (![ps[@"dumped"] boolValue] && cards.count) {
        static int dumpN = 0;
        ps[@"dumped"] = @YES;
        if (dumpN++ < 2) { NSMutableString *ms = [NSMutableString stringWithFormat:@"pin banner v2 dump bar=%@ tips=%lu cards=%lu:", NSStringFromClass([bar class]), (unsigned long)tips.count, (unsigned long)cards.count]; WCGCGPinDump(bar, ms, 0); WCGDiagLog(ms); }
    }
    NSMutableArray *cs = [NSMutableArray array];
    for (UIView *c in cards) [cs addObject:[NSString stringWithFormat:@"%@%@", NSStringFromClass([c class]), NSStringFromCGRect([c convertRect:c.bounds toView:nil])]];
    NSMutableArray *ts = [NSMutableArray array];
    for (UIView *t in tips) [ts addObject:NSStringFromClass([t class])];
    NSString *line = [NSString stringWithFormat:@"pin banner v2 cls=%@ content=%@ glass=%lu stale=%lu nav=%.0f pins=%lu ty=%.0f via=%@", ts.count ? [ts componentsJoinedByString:@","] : @"-", cs.count ? [cs componentsJoinedByString:@" "] : @"-",
        (unsigned long)glasses.count, (unsigned long)stale, ovB ? ovB.doubleValue : -1, (unsigned long)cards.count, ty, via];
    static NSString *lastLine = nil;
    static CFTimeInterval lastT = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (cards.count && ![line isEqualToString:lastLine ?: @""] && now - lastT > 5) { lastLine = line; lastT = now; WCGDiagLog(line); }
    static NSString *lastPeek = nil;   // 0.1-2k：`pin banner v4 card= peek= gap=`；0.1-2i：`pin banner v3 peek=<窄条窗口 frame>|none glass=<玻璃窗口 frame>|- ty= …`（变了才记，3 秒最多一行）
    static CFTimeInterval lastPT = 0;
    if (peekInfo && ![peekInfo isEqualToString:lastPeek ?: @""] && now - lastPT > 3) { lastPeek = peekInfo; lastPT = now; WCGDiagLog(peekInfo); }
}
// ================= 0.1-2e 第 6 项：顶部 / 底部渐变模糊（tag 65，聊天页液态玻璃开着时）=================
// 照录屏（iOS 26）：越靠屏幕边缘越模糊。两块，都不接触摸（userInteractionEnabled NO），在消息表格上面、我们的玻璃按钮下面：
//   • 顶部：聊天页视图里，从 y = 0 到浮层（‹ / 标题 / 🔍…）底边 + 20，插在消息表格（它在聊天页视图里的那一层）正上方——置顶横幅 / 浮层都在它上面；
//   • 底部：输入栏胶囊玻璃（9474）的父视图（按钮那一行的容器，不裁剪时；裁剪就再往上一层）最底下，从胶囊顶 − 28 往下一直到屏幕底再多 400，
//     容器被微信挪（键盘 / 面板）时跟着动，按钮 / 胶囊 / 面板都在它上面。
// 做法：UIVisualEffectView（UIBlurEffect Regular），私有 CAFilter「variableBlur」（NSClassFromString + respondsToSelector:filterWithType: 核对）
// 设在它的 backdrop 子视图图层的 filters 上（KVC），inputRadius 20、inputMaskImage = 竖向渐变（边缘 alpha 1 → 里面 0）、inputNormalizeEdges YES，其余子视图 alpha 0；
// 没有 → 退回普通模糊 + 渐变 maskView。尺寸变了重画遮罩。诊断 `edge blur via=variableBlur|mask top= bot= host=`（每种前 2 次）。
static BOOL WCGEdgeBlurEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyEdgeBlur]; }
BOOL WCGEdgeBlurEnabled(void) { WCG_PREF_CACHED(BOOL, WCGEdgeBlurEnabledRead()); }
static char kWCGCGEdgeTopKey, kWCGCGEdgeBotKey;   // 聊天页上：顶部 / 底部模糊层（强引用；视图挂在各自父视图上）
static char kWCGEdgeMetaKey;                       // 模糊层上：@{h, w, via}
// ================= 0.1-2f 第 1 项：渐变模糊只铺屏幕边缘那一小截，从里到外平滑变强 =================
// 设备截图（IMG_2849）：顶部模糊一直铺到浮层底 + 20（≈ 134pt）、底部从胶囊顶 − 28 开始，而且是均匀模糊 + 一条硬边。
// 原因（推断）：0.1-2e 只在建 / 尺寸变了时把 variableBlur 设到 backdrop 图层上一次，UIKit 在视图进窗口 / 特征变了 / 效果更新时
// 会把 backdrop 的 filters 换回自己的普通高斯模糊 → 遮罩没了 = 整块均匀模糊、边缘一刀切。现在：
//   • 范围：顶部 y = 0 … 状态栏底（窗口 safeAreaInsets.top，≈ 61pt）；底部 = 输入框胶囊底边 + 2 … 屏幕底（≈ 912 … 956pt），不再往里伸；
//   • 强度：遮罩 = 4×256 的竖向渐变图（拉伸到层大小），里边 0 → 屏幕边 1，ease-in（t²，里边斜率 0，看不出起点那条线）；
//   • variableBlur：自己的 UIVisualEffectView 子类 WCGEdgeBlurEV，didMoveToWindow / layoutSubviews / traitCollectionDidChange: 里
//     核对 backdrop 图层的 filters 还是不是我们的 variableBlur（type 核对），不是就重设（UIKit 换回去也马上改回来），inputNormalizeEdges YES，
//     其余子视图（染色层）alpha 0；
//   • 没有 CAFilter / variableBlur：退回 4 层普通模糊叠起来，每层的渐变遮罩起点依次往屏幕边挪（0、¼、½、¾），叠起来越靠边越模糊，
//     染色层同样 alpha 0（不叠白）。诊断 `edge blur via=variableBlur|stack4 top|bot= host= clip= reapply=`（每次重建，3 秒最多一行）。
static int gWCGEdgeReapplyN = 0;
static UIImage *WCGEdgeRamp(BOOL top, CGFloat startFrac, BOOL easeIn) {   // 竖向渐变：屏幕边 alpha 1，里边 0；startFrac = 从里边算起这一截之前全透明
    const int N = 512;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = 1; fmt.opaque = NO;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(4, N) format:fmt];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        for (int i = 0; i < N; i++) {
            CGFloat y = (i + 0.5) / N;                 // 0 = 图片顶
            CGFloat t = top ? 1 - y : y;               // 0 = 里边，1 = 屏幕边
            CGFloat u = startFrac >= 1 ? 0 : MIN(1, MAX(0, (t - startFrac) / (1 - startFrac)));
            // 0.1-2g：里边留 15% 全透明死区（模糊核在层边缘被截断也不出硬线），
            // 其余 smootherstep（两端斜率都是 0）：从 0 开始那截不再有水波纹/折射感
            u = MIN(1, MAX(0, (u - 0.15) / 0.85));
            CGFloat a = easeIn ? u * u * u * (u * (u * 6 - 15) + 10) : u;
            if (a <= 0) continue;
            [[UIColor colorWithWhite:0 alpha:a] setFill];
            CGContextFillRect(ctx.CGContext, CGRectMake(0, i, 4, 1));
        }
    }];
}
static id WCGEdgeVariableFilter(UIImage *mask) {
    Class cf = NSClassFromString(@"CAFilter");
    SEL fs = NSSelectorFromString(@"filterWithType:");
    if (!cf || ![cf respondsToSelector:fs]) return nil;
    id f = nil;
    @try {
        f = ((id (*)(id, SEL, id))objc_msgSend)(cf, fs, @"variableBlur");
        if (!f) return nil;
        [f setValue:@15 forKey:@"inputRadius"];   // 0.1-2g：20 在短带里太猛，边缘折射明显
        [f setValue:(__bridge id)mask.CGImage forKey:@"inputMaskImage"];
        [f setValue:@YES forKey:@"inputNormalizeEdges"];
    } @catch (__unused NSException *e) { f = nil; }
    return f;
}
static UIView *WCGEdgeBackdropOf(UIVisualEffectView *ev) {
    for (UIView *s in ev.subviews) if (WCGClassNameHas([s class], @"Backdrop", 0)) return s;
    return ev.subviews.firstObject;
}
static BOOL WCGEdgeIsVariable(id f) {
    if (!f) return NO;
    @try { id t = [f valueForKey:@"type"]; return [t isKindOfClass:[NSString class]] && [t isEqualToString:@"variableBlur"]; } @catch (__unused NSException *e) { return NO; }
}
@interface WCGEdgeBlurEV : UIVisualEffectView
@property (nonatomic, strong) id wcgFilter;   // 我们的 variableBlur（nil = 普通模糊层，叠层兜底用）
- (void)wcgReapply;
@end
@implementation WCGEdgeBlurEV
- (void)wcgReapply {
    UIView *bd = WCGEdgeBackdropOf(self);
    for (UIView *s in self.subviews) if (s != bd && s.alpha > 0) s.alpha = 0;   // 染色 / 高光层不要（不叠白）
    if (!self.wcgFilter || !bd) return;
    NSArray *fs = nil;
    @try { fs = [bd.layer valueForKey:@"filters"]; } @catch (__unused NSException *e) { fs = nil; }
    if (fs.count == 1 && (fs.firstObject == self.wcgFilter || WCGEdgeIsVariable(fs.firstObject))) return;
    @try { [bd.layer setValue:@[self.wcgFilter] forKey:@"filters"]; gWCGEdgeReapplyN++; } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow { [super didMoveToWindow]; [self wcgReapply]; }
- (void)layoutSubviews { [super layoutSubviews]; [self wcgReapply]; }
- (void)traitCollectionDidChange:(UITraitCollection *)p { [super traitCollectionDidChange:p]; [self wcgReapply]; }
@end
static WCGEdgeBlurEV *WCGEdgeEV(void) {
    WCGEdgeBlurEV *ev = [[WCGEdgeBlurEV alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleRegular]];
    ev.userInteractionEnabled = NO;
    ev.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    return ev;
}
// 建 / 更新一块（第一次或者换了路径才重建子视图；遮罩是拉伸的，尺寸变了不用重画）
static BOOL WCGEdgeBlurShape(UIView *host, BOOL top) {
    NSMutableDictionary *meta = objc_getAssociatedObject(host, &kWCGEdgeMetaKey);
    if (meta[@"via"]) {
        for (UIView *s in host.subviews) if ([s isKindOfClass:[WCGEdgeBlurEV class]]) { s.frame = host.bounds; [(WCGEdgeBlurEV *)s wcgReapply]; }
        return NO;
    }
    for (UIView *s in [host.subviews copy]) [s removeFromSuperview];
    NSString *via = nil;
    id f = WCGEdgeVariableFilter(WCGEdgeRamp(top, 0, YES));
    if (f) {
        WCGEdgeBlurEV *ev = WCGEdgeEV();
        ev.frame = host.bounds;
        ev.wcgFilter = f;
        [host addSubview:ev];
        [ev wcgReapply];
        UIView *bd = WCGEdgeBackdropOf(ev);
        NSArray *fs = nil;
        @try { fs = [bd.layer valueForKey:@"filters"]; } @catch (__unused NSException *e) { fs = nil; }
        if (bd && fs.count) via = @"variableBlur";
        else [ev removeFromSuperview];
    }
    if (!via) {   // 退回：4 层普通模糊，遮罩起点依次往屏幕边挪，叠起来越靠边越模糊
        for (int k = 0; k < 4; k++) {
            WCGEdgeBlurEV *ev = WCGEdgeEV();
            ev.frame = host.bounds;
            UIImageView *mv = [[UIImageView alloc] initWithImage:WCGEdgeRamp(top, k / 4.0, NO)];
            mv.contentMode = UIViewContentModeScaleToFill;
            mv.frame = ev.bounds;
            mv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            ev.maskView = mv;
            [host addSubview:ev];
            [ev wcgReapply];
        }
        via = @"stack4";
    }
    if (!meta) { meta = [NSMutableDictionary dictionary]; objc_setAssociatedObject(host, &kWCGEdgeMetaKey, meta, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    meta[@"via"] = via;
    return YES;
}
static UIView *WCGEdgeBlurMake(void) {
    UIView *host = [UIView new];
    host.tag = kWCGTagEdgeBlur; host.userInteractionEnabled = NO; host.clipsToBounds = YES; host.backgroundColor = [UIColor clearColor];
    return host;
}
static void WCGCGEdgeBlurRemove(UIViewController *vc) {
    const void *keys[2] = {&kWCGCGEdgeTopKey, &kWCGCGEdgeBotKey};
    for (int i = 0; i < 2; i++) {
        const void *k = keys[i];
        UIView *v = objc_getAssociatedObject(vc, k);
        [v removeFromSuperview];
        objc_setAssociatedObject(vc, k, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void WCGCGEdgeLog(UIView *host, NSString *which, UIView *parent) {
    static CFTimeInterval last = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - last < 3) return;   // 0.1-2f：不再只记启动后前 2 次（诊断环满了会被挤掉），重建时记、3 秒最多一行
    last = now;
    NSDictionary *meta = objc_getAssociatedObject(host, &kWCGEdgeMetaKey);
    NSString *esig = [NSString stringWithFormat:@"%@|%@|%@|%@|%d", meta[@"via"] ?: @"?", which, NSStringFromCGRect([host convertRect:host.bounds toView:nil]), NSStringFromClass([parent class]), parent.clipsToBounds];
    if (!WCGDiagChanged([@"edge." stringByAppendingString:which ?: @"?"], esig)) return;   // 0.1-2z：变了才记（不看 reapply 计数）
    WCGDiagLog([NSString stringWithFormat:@"edge blur via=%@ %@=%@ host=%@ clip=%d reapply=%d", meta[@"via"] ?: @"?", which, NSStringFromCGRect([host convertRect:host.bounds toView:nil]), NSStringFromClass([parent class]), parent.clipsToBounds, gWCGEdgeReapplyN]);
}
// 0.1-2h：视频里那种平滑协调 = 系统 UIScrollEdgeEffect soft（渐变模糊+淡出），variableBlur 自己调不出那个质感（马赛克/水波纹）。
// 做法：聊天表格 top/bottomEdgeEffect.style = softStyle，顶部/底部各放一个透明容器挂 UIScrollEdgeElementContainerInteraction
// （scrollView=表格，edge=top/bottom），系统按容器范围画渐变。范围调回原来的：顶部 0…状态栏底，底部胶囊底…屏幕底。
// 类/方法都运行时核对，没有就退回 variableBlur 老路。
static BOOL WCGEdgeSystemOK(UITableView *tv) {
    if (!tv) return NO;
    Class ic = NSClassFromString(@"UIScrollEdgeElementContainerInteraction");
    Class sc = NSClassFromString(@"UIScrollEdgeEffectStyle");
    return ic && sc && [sc respondsToSelector:NSSelectorFromString(@"softStyle")]
        && [tv respondsToSelector:NSSelectorFromString(@"topEdgeEffect")]
        && [tv respondsToSelector:NSSelectorFromString(@"bottomEdgeEffect")];
}
static void WCGEdgeSystemApply(UIView *host, UITableView *tv, BOOL top) {
    @try {
        id style = ((id (*)(id, SEL))objc_msgSend)(NSClassFromString(@"UIScrollEdgeEffectStyle"), NSSelectorFromString(@"softStyle"));
        id eff = [tv valueForKey:top ? @"topEdgeEffect" : @"bottomEdgeEffect"];
        [eff setValue:style forKey:@"style"];
        [eff setValue:@NO forKey:@"hidden"];
        NSMutableDictionary *meta = objc_getAssociatedObject(host, &kWCGEdgeMetaKey);
        if (!meta) { meta = [NSMutableDictionary dictionary]; objc_setAssociatedObject(host, &kWCGEdgeMetaKey, meta, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if (!meta[@"sys"]) {
            if (host.tag == kWCGTagEdgeBlur) for (UIView *v in [host.subviews copy]) [v removeFromSuperview];   // 0.1-2l：底部 host 是输入栏本身，绝不能清它的子视图（上一版把输入栏清没了）
            id inter = [[NSClassFromString(@"UIScrollEdgeElementContainerInteraction") alloc] init];
            ((void (*)(id, SEL, id))objc_msgSend)(inter, NSSelectorFromString(@"setScrollView:"), tv);
            ((void (*)(id, SEL, NSInteger))objc_msgSend)(inter, NSSelectorFromString(@"setEdge:"), top ? 1 : 4);
            ((void (*)(id, SEL, id))objc_msgSend)(host, NSSelectorFromString(@"addInteraction:"), inter);
            meta[@"sys"] = inter; meta[@"via"] = @"system-soft";
            host.userInteractionEnabled = YES;   // interaction 挂在容器上；顶部那截本来就在状态栏下，底部在胶囊下，不挡消息
        }
    } @catch (__unused NSException *e) {}
}
static char kWCGCGEdgeSysHostKey;   // 0.1-4e：系统 bottom edge interaction 现在挂在哪个视图上（WCGWeakBox）
static void WCGCGBotClampLog(NSString *from, CGFloat fromY, CGFloat toY) {
    NSString *sig = [NSString stringWithFormat:@"%@|%.0f|%.0f", from, fromY, toY];
    if (!WCGDiagChanged(@"bgclamp", sig)) return;
    static int n = 0;
    if (n++ < 20) WCGDiagLog([NSString stringWithFormat:@"bottom glass clamp from=%@@%.0f to=%.0f", from, fromY, toY]);
}
// 0.1-4e 第 6 项：键盘 / 表情面板换高度时也重算一次（输入栏自己的 layoutSubviews 不一定来）
static void WCGCGBotKeyboardObserve(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    for (NSString *n in @[UIKeyboardDidChangeFrameNotification, UIKeyboardDidHideNotification]) {
        [[NSNotificationCenter defaultCenter] addObserverForName:n object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *note) {
            if (WCGEdgeBlurEnabled() && WCGChatGlassEnabled()) WCGEdgeBlurRefresh();
        }];
    }
}
static void WCGCGEdgeBlurUpdate(UIViewController *vc) {
    if (!vc.isViewLoaded || !vc.view.window) return;
    if (!WCGEdgeBlurEnabled() || !WCGChatGlassEnabled()) { WCGCGEdgeBlurRemove(vc); return; }
    UIView *iv = vc.view;
    UIWindow *win = iv.window;
    // 顶部：y 0 … 状态栏底（窗口安全区顶）
    UITableView *tv = WCGCGTableOf(vc);
    UIView *tA = tv;
    while (tA && tA.superview != iv) tA = tA.superview;
    if (tA) {
        UIView *top = objc_getAssociatedObject(vc, &kWCGCGEdgeTopKey);
        if (!top) { top = WCGEdgeBlurMake(); objc_setAssociatedObject(vc, &kWCGCGEdgeTopKey, top, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if (top.superview != iv || [iv.subviews indexOfObject:top] != [iv.subviews indexOfObject:tA] + 1) [iv insertSubview:top aboveSubview:tA];
        CGFloat sbB = win.safeAreaInsets.top > 1 ? win.safeAreaInsets.top : 20;
        CGFloat y0 = [iv convertPoint:CGPointZero fromView:nil].y, y1 = [iv convertPoint:CGPointMake(0, sbB) fromView:nil].y;
        WCGSetFrameIfNeeded(top, CGRectMake(0, y0, iv.bounds.size.width, MAX(8, y1 - y0)));
        if (WCGEdgeSystemOK(tv)) { BOOL first = !objc_getAssociatedObject(top, &kWCGEdgeMetaKey)[@"sys"]; WCGEdgeSystemApply(top, tv, YES); if (first) WCGCGEdgeLog(top, @"top", iv); }
        else if (WCGEdgeBlurShape(top, YES)) WCGCGEdgeLog(top, @"top", iv);
    }
    // 底部：输入框胶囊底边 + 2 … 屏幕底，跟着输入栏那一行
    UIView *tool = WCGCGToolOf(vc);
    UIView *fg = nil;
    if (tool) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:tool];
        NSUInteger i = 0;
        while (i < q.count && i < 200) { UIView *x = q[i++]; if (x.tag == kWCGTagInputFieldGlass) { fg = x; break; } [q addObjectsFromArray:x.subviews]; }
    }
    UIView *P = fg.superview;
    if (P.superview.tag == kWCGTagBottomGlassCtr) P = P.superview.superview;   // 0.1-4f：胶囊玻璃在底栏容器里：按容器所在的那一行算
    if (P && P.clipsToBounds && P.superview && !P.superview.clipsToBounds && [P.superview isDescendantOfView:tool]) P = P.superview;
    UIView *bot = objc_getAssociatedObject(vc, &kWCGCGEdgeBotKey);
    if (!P || fg.hidden) { [bot removeFromSuperview]; return; }
    // 0.1-4e 第 6 项：输入栏这一行的容器（胶囊往上、在输入栏视图里、高 ≤ 160：InputToolContainerView）= 底部模糊的上沿依据。
    //   设备上 MMInputToolView 是整屏高（{0,0,440,956}），系统 bottom edge 挂在它上面时，收藏表情页等子视图一伸上来模糊就跟着升高盖住消息。
    UIView *barHost = P;
    while (barHost.superview && barHost.superview != tool && [barHost.superview isDescendantOfView:tool] && barHost.superview.bounds.size.height <= 160) barHost = barHost.superview;
    if (barHost == tool || barHost.bounds.size.height > 160) barHost = nil;
    CGFloat barTopIv = barHost ? [barHost convertPoint:CGPointZero toView:iv].y : CGFLOAT_MAX;
    if (!bot) { bot = WCGEdgeBlurMake(); objc_setAssociatedObject(vc, &kWCGCGEdgeBotKey, bot, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    // 0.1-2i：底部容器跟顶部一样挂聊天页视图、表格正上方（原来挂输入栏容器里，系统 bottom edge 没效果；顶部挂法是有效的，照它来）
    if (tA && (bot.superview != iv || [iv.subviews indexOfObject:bot] != [iv.subviews indexOfObject:tA] + 1)) [iv insertSubview:bot aboveSubview:tA];
    // 0.1-2j：底部容器往上伸到胶囊顶再往上 40（系统 effect 只画在表格底边附近，容器只在胶囊下面可能根本不和表格重叠）
    CGFloat y = [fg.superview convertPoint:CGPointMake(0, CGRectGetMinY(fg.frame) - 40) toView:iv].y;
    if (barHost && y < barTopIv - 40 - 0.5) {   // 0.1-4e：上沿最多到输入栏这一行顶再往上 40
        WCGCGBotClampLog(@"bot", y, barTopIv - 40);
        y = barTopIv - 40;
    }
    CGFloat winBottomInIv = [iv convertPoint:CGPointMake(0, win.bounds.size.height) fromView:nil].y;
    CGFloat h = winBottomInIv - y;
    if (h < 6) { [bot removeFromSuperview]; return; }   // 胶囊贴着屏幕底（键盘 / 面板顶上去时胶囊在上面，这一截在键盘后面）
    WCGSetFrameIfNeeded(bot, CGRectMake(0, y, iv.bounds.size.width, h));
    // 0.1-2k：interaction 挂输入栏本身（胶囊/按钮是它的子视图，系统按子视图形状画；空容器没子视图，底部不画。顶部有效多半是状态栏自动那套）
    if (WCGEdgeSystemOK(tv)) {
        // 0.1-4e 第 6 项：interaction 挂输入栏这一行的容器（不再挂整屏高的 MMInputToolView），系统模糊的上沿 = 这一行的上沿；换宿主时旧的拿掉
        UIView *sysHost = barHost ?: tool;
        WCGWeakBox *hb = objc_getAssociatedObject(vc, &kWCGCGEdgeSysHostKey);
        UIView *old = hb.view;
        if (old && old != sysHost) {
            NSMutableDictionary *om = objc_getAssociatedObject(old, &kWCGEdgeMetaKey);
            id inter = om[@"sys"];
            if (inter && [old respondsToSelector:NSSelectorFromString(@"removeInteraction:")]) { @try { ((void (*)(id, SEL, id))objc_msgSend)(old, NSSelectorFromString(@"removeInteraction:"), inter); } @catch (__unused NSException *e) {} }
            [om removeObjectForKey:@"sys"]; [om removeObjectForKey:@"via"];
        }
        if (old != sysHost) {
            if (!hb) { hb = [WCGWeakBox new]; objc_setAssociatedObject(vc, &kWCGCGEdgeSysHostKey, hb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            hb.view = sysHost;
            CGFloat fromY = [(old ?: tool) convertPoint:CGPointZero toView:nil].y, toY = [sysHost convertPoint:CGPointZero toView:nil].y;
            if (fabs(fromY - toY) > 4) WCGCGBotClampLog(old ? NSStringFromClass([old class]) : @"MMInputToolView", fromY, toY);
        }
        BOOL first = !objc_getAssociatedObject(sysHost, &kWCGEdgeMetaKey)[@"sys"]; WCGEdgeSystemApply(sysHost, tv, NO); [bot removeFromSuperview];
        WCGCGBotKeyboardObserve();
        if (first) WCGDiagLog([NSString stringWithFormat:@"edge blur bot sys frame=%@ tvWin=%@ tvInset=%@ effHid=%@", NSStringFromCGRect([bot convertRect:bot.bounds toView:nil]), NSStringFromCGRect([tv convertRect:tv.bounds toView:nil]), NSStringFromUIEdgeInsets(tv.contentInset), [tv valueForKeyPath:@"bottomEdgeEffect.hidden"]]); }
    else if (WCGEdgeBlurShape(bot, NO)) WCGCGEdgeLog(bot, @"bot", P);
}
void WCGEdgeBlurRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                UIViewController *vc = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (vc.isViewLoaded) { [vc.view setNeedsLayout]; WCGCGEdgeBlurUpdate(vc); }
            }
        } @catch (__unused NSException *e) {}
    });
}
static void WCGCGVCRestore(UIViewController *vc) {
    NSMutableDictionary *sv = WCGCGVCSaved(vc, NO);
    if (!sv) return;
    WCGCGBarsRestore(sv, nil, nil);
    for (UIView *x in [(NSHashTable *)sv[@"band"] allObjects]) x.hidden = NO;
    WCGCGHairRestore(sv, vc);   // 0.1-2b 第 1 项
    WCGCGPinBarRestore(sv);   // 0.1-2e 第 4 项
    WCGCGEdgeBlurRemove(vc);   // 0.1-2e 第 6 项
    WCGCGOverlayRemove(vc);
    UITableView *tv = WCGCGTableOf(vc);
    if (tv) WCGCGTableRestore(tv);
    objc_setAssociatedObject(vc, &kWCGCGVCSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gWCGChatGlassTouchedN) gWCGChatGlassTouchedN--;
    WCGDiagLog([NSString stringWithFormat:@"chat glass restored vc=%p", (__bridge void *)vc]);
}
// 底部（0.1-1）：聊天页布局时自己找输入栏、记上它属于哪个聊天页，直接装玻璃 / 清底（不等输入栏自己 layoutSubviews），记一次结果
static void WCGCGBottomApply(UIViewController *vc) {
    UIView *tool = WCGCGToolOf(vc);
    if (!tool) return;
    WCGWeakBox *box = objc_getAssociatedObject(tool, &kWCGCGToolChatKey);
    if (box.view != vc.view) { box = [WCGWeakBox new]; box.view = vc.view; objc_setAssociatedObject(tool, &kWCGCGToolChatKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (!WCGChatInputGlassIsOn(tool)) { @try { WCGChatInputGlassApplyEx(tool, nil); } @catch (__unused NSException *e) {} }
    @try { WCGChatGlassBarHook(tool); } @catch (__unused NSException *e) {}
    @try { WCGBottomHealTick(tool, @"chatlayout"); } @catch (__unused NSException *e) {}   // 0.1-4m-e：只核对底栏手势（1 秒最多一次；输入栏自己的钩子没被调到也能装上），不碰玻璃
    NSMutableDictionary *sv = WCGCGVCSaved(vc, YES);
    BOOL on = WCGChatInputGlassIsOn(tool);
    if (![sv[@"glassLogged"] isEqual:@(on)]) {
        sv[@"glassLogged"] = @(on);
        WCGDiagLog([NSString stringWithFormat:@"chat glass bottom glassOn=%d why=%@ tool=%@", on, WCGChatGlassToolWhyNot(tool) ?: @"ok", NSStringFromClass([tool class])]);
    }
}
static void WCGCGLayout(UIViewController *vc) {
    if (!vc.isViewLoaded || !vc.view.window) return;
    if (!WCGChatGlassEnabled() || WCGSearchEmbedChatHostFor(vc.view)) { WCGCGVCRestore(vc); return; }
    if ([vc.parentViewController isKindOfClass:[WCGSearchCardHost class]]) { WCGCGVCRestore(vc); return; }   // 查找面板卡片里的聊天页不碰（它有自己的样子）
    @try { WCGCGNavApply(vc); } @catch (__unused NSException *e) {}
    @try { WCGCGBandApply(vc); } @catch (__unused NSException *e) {}
    @try { WCGCGPinBarApply(vc, WCGCGVCSaved(vc, YES)); } @catch (__unused NSException *e) {}   // 0.1-2e 第 4 项
    @try { UITableView *tv = WCGCGTableOf(vc); if (tv) WCGCGTableApply(tv, vc); } @catch (__unused NSException *e) {}
    @try { WCGCGBottomApply(vc); } @catch (__unused NSException *e) {}
    @try { WCGCGEdgeBlurUpdate(vc); } @catch (__unused NSException *e) {}   // 0.1-2e 第 6 项（在底部玻璃之后：要用输入框胶囊玻璃的位置）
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
// 0.1-4k 第 4 项：这次出现 / 消失是不是模态弹出 / 关掉（聊天页一直是导航栈顶，导航栏没换人）。
//   是的话导航栏不放回（消失）/ 立刻藏（出现，不跟转场淡），不然关「选择文件」那 0.3–0.5 秒微信自己的标题 / 返回 / 🔍 和我们的浮层叠成两份。
static BOOL WCGCGModalTransition(UIViewController *vc, BOOL appearing) {
    UINavigationController *nav = vc.navigationController;
    if (!nav || nav.topViewController != vc) return NO;
    if (vc.isMovingToParentViewController || vc.isMovingFromParentViewController) return NO;
    id<UIViewControllerTransitionCoordinator> tc = vc.transitionCoordinator;
    UIViewController *from = [tc viewControllerForKey:UITransitionContextFromViewControllerKey];
    UIViewController *to = [tc viewControllerForKey:UITransitionContextToViewControllerKey];
    if (appearing) {
        if (from && from.isBeingDismissed) return YES;
        UIViewController *pv = nav.presentedViewController ?: vc.presentedViewController;
        return pv && pv.isBeingDismissed;
    }
    if (to && to.isBeingPresented) return YES;
    UIViewController *pv = nav.presentedViewController ?: vc.presentedViewController;
    return pv && pv.isBeingPresented;
}
static void WCGCGNavDupDump(UIViewController *vc, NSString *when) {
    static int n = 0;
    if (n >= 2) return;
    n++;
    UIWindow *w = vc.view.window ?: vc.navigationController.view.window;
    NSMutableString *m = [NSMutableString stringWithFormat:@"nav dup dump when=%@", when];
    int inVC = 0, inWin = 0;
    for (UIView *s in vc.view.subviews) if ([s isKindOfClass:[WCGCGOverlay class]]) { inVC++; [m appendFormat:@" vc%d=%@", inVC, NSStringFromCGRect(s.frame)]; }
    if (w) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:w];
        NSUInteger i = 0;
        while (i < q.count && i < 1500) {
            UIView *x = q[i++];
            if ([x isKindOfClass:[WCGCGOverlay class]]) { inWin++; if (inWin <= 4) [m appendFormat:@" win%d=%@%@", inWin, NSStringFromCGRect([x convertRect:x.bounds toView:nil]), x.superview == vc.view ? @"" : [NSString stringWithFormat:@"(sup=%@)", NSStringFromClass([x.superview class])]]; continue; }
            if ([x isKindOfClass:[UITableView class]]) continue;
            [q addObjectsFromArray:x.subviews];
        }
    }
    [m appendFormat:@" cntVC=%d cntWin=%d", inVC, inWin];
    for (UIView *b in WCGCGBarsOf(vc)) [m appendFormat:@" bar=%@ a=%.2f h=%d", NSStringFromClass([b class]), b.alpha, b.hidden];
    UINavigationBar *nb = vc.navigationController.navigationBar;
    if (nb) [m appendFormat:@" navbar a=%.2f h=%d", nb.alpha, nb.hidden];
    WCGDiagLog(m);
}
static void WCGCGHookWillAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    IMP o = WCGCGOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL, BOOL))o)(self, _cmd, animated);
    if (!WCGChatGlassEnabled()) return;
    // 0.1-1：导航栏跟着转场淡出（推进来 / 从上一级回来）
    @try {
        if (!WCGSearchEmbedChatHostFor(self.view) && ![self.parentViewController isKindOfClass:[WCGSearchCardHost class]] && self.navigationController) {
            NSMutableDictionary *sv = WCGCGVCSaved(self, YES);
            id<UIViewControllerTransitionCoordinator> tc = self.transitionCoordinator;
            __weak UIViewController *wv = self;
            if (WCGCGModalTransition(self, YES)) {   // 0.1-4k 第 4 项：模态关掉回来：栏立刻藏、浮层马上排好（不等下一轮）
                [UIView performWithoutAnimation:^{ WCGCGBarsHide(self, sv); @try { WCGCGLayout(self); } @catch (__unused NSException *e) {} }];
                WCGCGNavDupDump(self, @"modal-dismiss");
            } else if (tc && [tc isAnimated]) {
                NSHashTable *bars = WCGCGBarsOf(self);
                NSMapTable *saved = sv[@"bars"];
                if (!saved) { saved = [NSMapTable weakToStrongObjectsMapTable]; sv[@"bars"] = saved; }
                for (UIView *b in bars) if (![saved objectForKey:b]) [saved setObject:@(b.alpha) forKey:b];
                [tc animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> c) { for (UIView *b in bars) b.alpha = 0; } completion:^(id<UIViewControllerTransitionCoordinatorContext> c) {
                    UIViewController *v = wv;
                    if ([c isCancelled]) { NSMutableDictionary *s2 = v ? objc_getAssociatedObject(v, &kWCGCGVCSavedKey) : nil; if (s2) WCGCGBarsRestore(s2, nil, nil); }
                }];
            }
        }
    } @catch (__unused NSException *e) {}
    __weak UIViewController *ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{ UIViewController *s = ws; if (s) { @try { WCGCGLayout(s); } @catch (__unused NSException *e) {} } });
}
static void WCGCGHookWillDisappear(UIViewController *self, SEL _cmd, BOOL animated) {
    IMP o = WCGCGOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL, BOOL))o)(self, _cmd, animated);
    @try { WCGSearchEmbedChatWillDisappear(self); } @catch (__unused NSException *e) {}   // 0.1-4m 第 2 项
    @try { WCGEdgeGuardStop(); } @catch (__unused NSException *e) {}   // 0.1-4m-c 第 1c 项
    // 0.1-1：导航栏是共用的：离开聊天页（返回 / 推下一页）时跟着转场把 alpha 换回去
    @try {
        NSMutableDictionary *sv = objc_getAssociatedObject(self, &kWCGCGVCSavedKey);
        if (sv && WCGChatGlassEnabled() && WCGCGModalTransition(self, NO)) {   // 0.1-4k 第 4 项：弹模态（选择文件等）：聊天页还是栈顶，栏不放回
            static int mn = 0;
            if (mn++ < 3) WCGDiagLog(@"chat glass bars kept hidden: modal present");
            return;
        }
        UIViewController *leaveTo = nil; BOOL leavePop = NO;
        if (sv && WCGChatGlassEnabled() && WCGCGLeavingInNav(self, self.transitionCoordinator, &leaveTo, &leavePop)) {   // 0.1-4m-a 第 1 项：聊天页自己的导航内容整个转场不出来
            @try { WCGCGBarsRestoreLeaving(self, sv, self.transitionCoordinator, leaveTo, leavePop); } @catch (__unused NSException *e) { WCGCGBarsRestore(sv, self.transitionCoordinator, self); }
            WCGCGHairRestore(sv, self); [sv removeObjectForKey:@"hairAt"];
        } else if (sv) { WCGCGBarsRestore(sv, self.transitionCoordinator, self); WCGCGHairRestore(sv, self); [sv removeObjectForKey:@"hairAt"]; }   // 0.1-2b：细线 / 栏阴影也换回（导航控制器视图是共用的）
        // 0.1-2d：右滑返回到一半松手（转场取消）：还在聊天页，细线马上再藏
        id<UIViewControllerTransitionCoordinator> tc = self.transitionCoordinator;
        if (sv && tc) {
            __weak UIViewController *wv = self;
            [tc animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> c) {
                UIViewController *v = wv;
                if (![c isCancelled] || !v || !WCGChatGlassEnabled() || v.navigationController.topViewController != v) return;
                NSMutableDictionary *s2 = objc_getAssociatedObject(v, &kWCGCGVCSavedKey);
                if (!s2) return;
                [s2 removeObjectForKey:@"hairAt"];
                @try { WCGCGHairApply(v, s2); } @catch (__unused NSException *e) {}
                static int cn = 0;
                if (cn++ < 3) WCGDiagLog([NSString stringWithFormat:@"chat glass hairline re-hide after cancelled pop n=%lu", (unsigned long)[(NSMapTable *)s2[@"hair"] count]]);
            }];
        }
    } @catch (__unused NSException *e) {}
}
void WCGChatGlassInstall(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ WCGChatGlassInstall(); }); return; }
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gWCGCGOrig = [NSMutableDictionary dictionary];
        Class c = WCGClsBaseMsgVC();
        NSMutableArray *done = [NSMutableArray array];
        for (NSArray *e in @[@[@"viewDidLayoutSubviews", @2], @[@"viewWillAppear:", @3], @[@"viewWillDisappear:", @3]]) {
            SEL sel = NSSelectorFromString(e[0]);
            Method m = c ? class_getInstanceMethod(c, sel) : NULL;
            char rt[8] = {0};
            if (m) method_getReturnType(m, rt, sizeof(rt));
            if (!m || rt[0] != 'v' || method_getNumberOfArguments(m) != [e[1] unsignedIntValue]) continue;
            IMP rep = [e[0] isEqualToString:@"viewDidLayoutSubviews"] ? (IMP)WCGCGHookLayout : ([e[0] isEqualToString:@"viewWillAppear:"] ? (IMP)WCGCGHookWillAppear : (IMP)WCGCGHookWillDisappear);
            IMP orig = NULL;
            MSHookMessageEx(c, sel, rep, &orig);
            if (!orig) continue;
            gWCGCGOrig[[NSString stringWithFormat:@"%s|%@", class_getName(c), e[0]]] = [NSValue valueWithPointer:(const void *)orig];
            [done addObject:e[0]];
        }
        WCGDiagLog([NSString stringWithFormat:@"chat glass hooks: %@", done.count ? [done componentsJoinedByString:@","] : @"none"]);
    });
}
