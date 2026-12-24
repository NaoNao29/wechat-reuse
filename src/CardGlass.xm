// WCGlow · CardGlass
// 0.1-2o：消息卡片换液态玻璃——合并转发「聊天记录」卡片（tag 68）、音乐卡片（tag 69），都默认关。
// 另外放 0.1-2o 几个功能共用的小工具（只记一次的诊断、一次性视图树 dump、消息 cell 的 wrap / 自己发的 / 气泡区、可见消息重排）。
//
// 哪种卡片（每条消息只判断一次，结果记在 wrap 上）：
//   • cell 类名含 Record（不含 Voice）→ 聊天记录；含 Music → 音乐（类名是猜的方向，设备诊断 `fwd glass cls=` / `music glass cls=` 回传真名）；
//   • 否则 wrap.m_uiMessageType == 49（app 消息）且 m_nsContent 里 <appmsg 之后第一个 <type> = 19 → 聊天记录；3 / 76 → 音乐。
//     m_uiMessageType / m_nsContent 在 WeChatHeaders.h 里（CMessageWrap），KVC 读，@try；19 / 3 / 76 是微信 appmsg 公开的类型号，没在本机核对过。
// 玻璃怎么放（照 0.1-2c / 0.1-2f 文件卡片，设备上证实过 `bubble glass file … via=content:AppFileMessageCellContentView bg=1 cardCls=YYAsyncImageView`）：
//   1. 内容视图 = 类名含 ContentView、≥ 120×40 的视图（4 层内最大的）；底图 = 它的兄弟里类名含 ImageView、看得见（或我们钉过）、
//      和它重合 ≥ 80% 的 → WCGPinInvisible（微信再设也出不来）；玻璃 = 内容视图的区（不带尖角），插在最底下那块底图下面；
//   2. 没有内容视图：getBgImageView（≥ 40×30）钉隐身，玻璃 = 它的区去掉尖角那侧 5.5pt；
//   3. 两样都没有 → 什么都不动（fail-safe），记一次视图树。
//   圆角 = 「气泡圆角」（同气泡玻璃），不染色，文字 / 封面 / 按钮不动。原值都记着，关掉 / cell 复用成别的消息就换回。
//   音乐卡片（tag 69）同一套，另外第 3 步把卡片区里整块的封面色底（大图 / 底色）也藏掉；来源行「QQ音乐」在卡片区外，不动。
// 诊断（同样的内容只记一次）：`fwd glass cls= via= apptype= ok=`、`music glass cls= bg= apptype= ok=`；第一次记 `card glass dump kind=`。

#import "WCG.h"

static BOOL WCGFwdGlassRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyFwdGlass]; }
BOOL WCGFwdGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGFwdGlassRead()); }
static BOOL WCGMusicGlassRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyMusicGlass]; }
BOOL WCGMusicGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGMusicGlassRead()); }

// ================= 共用小工具 =================
void WCGDiagOnChange(NSString *key, NSString *line) {
    static NSMutableSet *seen = nil;
    static NSMutableArray *order = nil;
    if (!key.length) return;
    if (!seen) { seen = [NSMutableSet set]; order = [NSMutableArray array]; }
    if ([seen containsObject:key]) return;
    [seen addObject:key];
    [order addObject:key];
    if (order.count > 200) { [seen removeObject:order[0]]; [order removeObjectAtIndex:0]; }
    WCGDiagLog(line.length ? line : key);
}
void WCGDiagViewDump(NSString *title, UIView *root, UIView *rel) {
    if (!root) return;
    if (!rel) rel = root;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"%@ cls=%@ frame=%@:", title, NSStringFromClass([root class]), NSStringFromCGRect(root.frame)];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int n = 0;
    while (st.count && n < 60 && ms.length < 3000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != root) {
            n++;
            CGFloat r = 0, g = 0, b = 0, a = 0;
            if (x.backgroundColor) [x.backgroundColor getRed:&r green:&g blue:&b alpha:&a];
            [ms appendFormat:@"\n  %*s%@%@%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:rel]),
                x.hidden ? @" H" : @"", x.alpha < 0.99 ? [NSString stringWithFormat:@" a=%.2f", x.alpha] : @"",
                a > 0.01 ? [NSString stringWithFormat:@" bg=%02X%02X%02X/%.2f", (int)(r * 255), (int)(g * 255), (int)(b * 255), a] : @"",
                x.tag ? [NSString stringWithFormat:@" t=%ld", (long)x.tag] : @"",
                [x isKindOfClass:[UILabel class]] ? [NSString stringWithFormat:@" \"%@\"", [((UILabel *)x).text ?: @"" substringToIndex:MIN((NSUInteger)12, ((UILabel *)x).text.length)]] : @""];
        }
        if (d < 3) for (UIView *c in [x.subviews reverseObjectEnumerator]) [st addObject:@[c, @(d + 1)]];
    }
    // 候选 ivar：对象型、名字里有 view / bg / content / refer / time / label（不分大小写），只记名字和值的类
    [ms appendString:@"\n  ivars:"];
    int iv = 0;
    for (Class c = [root class]; c && c != [UIView class] && iv < 30; c = class_getSuperclass(c)) {
        unsigned int cnt = 0;
        Ivar *list = class_copyIvarList(c, &cnt);
        for (unsigned int i = 0; i < cnt && iv < 30; i++) {
            const char *nm = ivar_getName(list[i]), *ty = ivar_getTypeEncoding(list[i]);
            if (!nm || !ty || ty[0] != '@') continue;
            NSString *name = [NSString stringWithUTF8String:nm];
            NSString *low = name.lowercaseString;
            BOOL want = NO;
            for (NSString *w in @[@"view", @"bg", @"content", @"refer", @"time", @"label", @"music", @"record"]) if ([low containsString:w]) { want = YES; break; }
            if (!want) continue;
            id v = nil;
            @try { v = object_getIvar(root, list[i]); } @catch (__unused NSException *e) { v = nil; }
            [ms appendFormat:@" %@=%@", name, v ? NSStringFromClass([v class]) : @"nil"];
            iv++;
        }
        if (list) free(list);
    }
    WCGDiagLog(ms);
}
id WCGMsgCellWrap(UIView *cell) {
    @try {
        id vm = [cell respondsToSelector:@selector(viewModel)] ? [(CommonMessageCellView *)cell viewModel] : nil;
        if (vm && [vm respondsToSelector:@selector(messageWrap)]) return [(BaseMessageViewModel *)vm messageWrap];
    } @catch (__unused NSException *e) {}
    return nil;
}
BOOL WCGMsgCellIsSender(UIView *cell) {
    @try {
        id vm = [cell respondsToSelector:@selector(viewModel)] ? [(CommonMessageCellView *)cell viewModel] : nil;
        if (vm && [vm respondsToSelector:@selector(isSender)]) return [(BaseMessageViewModel *)vm isSender];
    } @catch (__unused NSException *e) {}
    return NO;
}
CGRect WCGMsgCellBubbleRect(UIView *cell) {
    @try {
        UIView *bg = [cell respondsToSelector:@selector(getBgImageView)] ? [(CommonMessageCellView *)cell getBgImageView] : nil;
        // 气泡玻璃把底图 alpha 设 0（不 hidden）、文件卡片把底图钉隐身——位置都还对
        if ([bg isKindOfClass:[UIView class]] && bg.superview && !CGRectIsEmpty(bg.bounds) && (!bg.hidden || WCGPinIsInvisible(bg)))
            return [bg convertRect:bg.bounds toView:cell];
    } @catch (__unused NSException *e) {}
    @try {
        NSValue *v = [cell valueForKey:@"m_bubbleBorderFrame"];
        if ([v isKindOfClass:[NSValue class]] && !CGRectIsEmpty([v CGRectValue])) return [v CGRectValue];
    } @catch (__unused NSException *e) {}
    return CGRectNull;
}
void WCGMsgCellsRelayoutVisible(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIViewController *chatVC = nil;
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (chatVC) break;
            }
            UITableView *tv = chatVC ? WCGFindTableView(chatVC.view) : nil;
            Class cc = NSClassFromString(@"CommonMessageCellView");
            if (!tv || !cc) return;
            for (UITableViewCell *cell in tv.visibleCells) {
                NSMutableArray *q = [NSMutableArray arrayWithObject:cell.contentView];
                NSUInteger i = 0;
                while (i < q.count && i < 40) {
                    UIView *v = q[i++];
                    if ([v isKindOfClass:cc]) { [v setNeedsLayout]; continue; }
                    [q addObjectsFromArray:v.subviews];
                }
            }
        } @catch (__unused NSException *e) {}
    });
}

// ================= 卡片种类 =================
enum { WCGCardNone = 0, WCGCardFwd = 1, WCGCardMusic = 2 };
static char kWCGCardKindKey;   // wrap 上：@[kind, apptype]
// <appmsg 之后第一个 <type>N</type>；拿不到 = -1
static NSInteger WCGAppMsgType(id wrap) {
    NSString *c = nil;
    @try { c = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) { c = nil; }
    if (![c isKindOfClass:[NSString class]] || c.length < 20) return -1;
    NSRange a = [c rangeOfString:@"<appmsg"];
    if (a.location == NSNotFound) return -1;
    NSRange t = [c rangeOfString:@"<type>" options:0 range:NSMakeRange(a.location, c.length - a.location)];
    if (t.location == NSNotFound) return -1;
    NSUInteger s = NSMaxRange(t);
    NSRange e = [c rangeOfString:@"</type>" options:0 range:NSMakeRange(s, MIN((NSUInteger)12, c.length - s))];
    if (e.location == NSNotFound) return -1;
    NSString *num = [c substringWithRange:NSMakeRange(s, e.location - s)];
    NSInteger v = num.integerValue;
    return (v > 0 || [num isEqualToString:@"0"]) ? v : -1;
}
static NSInteger WCGCardKindOf(UIView *cell, id wrap, NSInteger *appType) {
    if (appType) *appType = -1;
    Class cls = [cell class];
    if (WCGClassNameHas(cls, @"Record", NSCaseInsensitiveSearch) && !WCGClassNameHas(cls, @"Voice", NSCaseInsensitiveSearch)) return WCGCardFwd;
    if (WCGClassNameHas(cls, @"Music", NSCaseInsensitiveSearch)) return WCGCardMusic;
    if (!wrap) return WCGCardNone;
    NSArray *cached = objc_getAssociatedObject(wrap, &kWCGCardKindKey);
    if (cached.count == 2) { if (appType) *appType = [cached[1] integerValue]; return [cached[0] integerValue]; }
    NSInteger kind = WCGCardNone, at = -1;
    unsigned int mt = 0;
    @try { mt = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) { mt = 0; }
    if (mt == 49) {
        at = WCGAppMsgType(wrap);
        if (at == 19) kind = WCGCardFwd;
        else if (at == 3 || at == 76) kind = WCGCardMusic;
    }
    objc_setAssociatedObject(wrap, &kWCGCardKindKey, @[@(kind), @(at)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (appType) *appType = at;
    return kind;
}

// ================= 放玻璃 / 换回 =================
static char kWCGCardMapKey;     // cell 上：NSMapTable 视图(weak) → @"pin" | @"bg" | UIColor/NSNull（直接清过的底色原值）
static char kWCGCardGlassKey;   // cell 上：我们的玻璃
static void WCGCardRestore(UIView *cell) {
    UIView *g = objc_getAssociatedObject(cell, &kWCGCardGlassKey);
    if (g) { [g removeFromSuperview]; objc_setAssociatedObject(cell, &kWCGCardGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGCardMapKey);
    if (!m) return;
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        id how = [m objectForKey:x];
        if ([how isEqual:@"pin"]) WCGPinInvisible(x, NO);
        else if ([how isEqual:@"bg"]) WCGPinClearBg(x, NO);
        else x.backgroundColor = [how isKindOfClass:[UIColor class]] ? how : nil;
    }
    objc_setAssociatedObject(cell, &kWCGCardMapKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGCardPinHide(NSMapTable *m, UIView *x) {
    if ([m objectForKey:x]) return;
    if (WCGPinIsInvisible(x)) return;   // 别人钉的不碰
    if (WCGPinInvisible(x, YES)) [m setObject:@"pin" forKey:x];
}
static void WCGCardClearBg(NSMapTable *m, UIView *x) {
    if ([m objectForKey:x] || WCGPinIsClearBg(x)) return;
    id orig = x.backgroundColor ?: [NSNull null];
    if (WCGPinClearBg(x, YES)) [m setObject:@"bg" forKey:x];
    else { [m setObject:orig forKey:x]; x.backgroundColor = [UIColor clearColor]; }   // 钉不了（KVO 过）：直接清，记原值
}
// 找卡片、藏底、放玻璃。成功返回 via，r = 玻璃区（cell 坐标）；找不到返回 nil，什么都不动
static NSString *WCGCardGlassPlace(UIView *cell, NSInteger kind, BOOL isSender, NSInteger glassTag, CGRect *outR, NSUInteger *outFills) {
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGCardMapKey);
    UIView *g0 = objc_getAssociatedObject(cell, &kWCGCardGlassKey);
    UIView *low = nil;
    CGRect r = CGRectNull;
    NSString *via = nil;
    // 1. 内容视图 + 兄弟底图
    UIView *cv = nil;
    {
        CGFloat best = 0;
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 200) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x == g0) continue;
            if (x != cell && !x.hidden && WCGClassNameHas([x class], @"ContentView", 0)) {
                CGSize z = x.bounds.size;
                if (z.width >= 120 && z.height >= 40 && z.width * z.height > best) { best = z.width * z.height; cv = x; }
            }
            if (d < 4) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
    }
    NSMutableArray *bgs = [NSMutableArray array];
    if (cv.superview) {
        CGRect cr = cv.frame;
        for (UIView *sib in cv.superview.subviews) {
            if (sib == cv || sib == g0) continue;
            if (!WCGClassNameHas([sib class], @"ImageView", 0)) continue;
            BOOL ours = m && [m objectForKey:sib] != nil;
            if (!ours && (sib.hidden || sib.alpha < 0.01)) continue;
            CGRect in = CGRectIntersection(sib.frame, cr);
            if (CGRectIsNull(in) || in.size.width * in.size.height < cr.size.width * cr.size.height * 0.8) continue;
            [bgs addObject:sib];
        }
        if (bgs.count) {
            via = [NSString stringWithFormat:@"content:%@ bg=%lu", NSStringFromClass([cv class]), (unsigned long)bgs.count];
            // 玻璃区 = 内容视图 ∩ 底图并集：内容视图比卡片高（例如音乐卡片下面的来源行「QQ音乐」也在里面）时只垫卡片那块
            CGRect u = CGRectNull;
            for (UIView *b in bgs) u = CGRectUnion(u, b.frame);
            CGRect in = CGRectIntersection(cr, u);
            r = [cv.superview convertRect:(CGRectIsNull(in) ? cr : in) toView:cell];
        }
    }
    // 2. getBgImageView
    if (!bgs.count) {
        UIView *bg = nil;
        @try { if ([cell respondsToSelector:@selector(getBgImageView)]) bg = [(CommonMessageCellView *)cell getBgImageView]; } @catch (__unused NSException *e) { bg = nil; }
        BOOL ours = m && bg && [m objectForKey:bg] != nil;
        if ([bg isKindOfClass:[UIView class]] && bg.superview && bg.bounds.size.width >= 40 && bg.bounds.size.height >= 30 && (ours || (!bg.hidden && bg.alpha >= 0.01))) {
            [bgs addObject:bg];
            via = [NSString stringWithFormat:@"bgimg:%@", NSStringFromClass([bg class])];
            CGRect u = [bg convertRect:bg.bounds toView:cell];
            const CGFloat tail = 5.5;   // 同 Bubble.xm kWCGBubbleTail
            r = isSender ? CGRectMake(u.origin.x, u.origin.y, u.size.width - tail, u.size.height) : CGRectMake(u.origin.x + tail, u.origin.y, u.size.width - tail, u.size.height);
        }
    }
    if (!bgs.count || CGRectIsNull(r) || r.size.width < 40 || r.size.height < 24) return nil;
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(cell, &kWCGCardMapKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    UIView *host = ((UIView *)bgs[0]).superview;
    for (UIView *b in bgs) {
        if (b.superview == host && (!low || [host.subviews indexOfObject:b] < [host.subviews indexOfObject:low])) low = b;
        WCGCardPinHide(m, b);
        if (b.alpha > 0.001 && !WCGPinIsInvisible(b)) b.alpha = 0;   // 钉不了（KVO 过）兜底
    }
    if (!low) return nil;
    // 3. 卡片区里整块的底（音乐卡片的封面色底、卡片自己的灰底）：在卡片区里、面积 ≥ 85% 的视图——
    //    类名含 ImageView 且没有子视图 → 钉隐身；有看得见的底色 → 底色锁透明。文字类（UILabel / UITextView / 类名含 Text / Label）不碰。
    NSUInteger fills = 0;
    {
        CGRect lim = CGRectInset(r, -4, -4);
        CGFloat need = r.size.width * r.size.height * 0.85;
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 300) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x == g0 || x.tag == glassTag) continue;
            if (d < 6) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
            if (x == cell || [bgs containsObject:x]) continue;
            BOOL ours = [m objectForKey:x] != nil;
            if (ours) { fills++; continue; }
            if (x.hidden || x.alpha < 0.01) continue;
            if ([x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UITextView class]] || WCGClassNameHas([x class], @"Text", 0) || WCGClassNameHas([x class], @"Label", 0)) continue;
            CGRect f = [x convertRect:x.bounds toView:cell];
            if (!CGRectContainsRect(lim, f) || f.size.width * f.size.height < need) continue;
            if (WCGClassNameHas([x class], @"ImageView", 0) && x.subviews.count == 0) { WCGCardPinHide(m, x); fills++; }
            else if (WCGColorVisible(x.backgroundColor)) { WCGCardClearBg(m, x); fills++; }
        }
    }
    if (outFills) *outFills = fills;
    // 玻璃：插在最底下那块底图下面
    UIVisualEffectView *g = (UIVisualEffectView *)g0;
    if (g && (g.superview != host || g.tag != glassTag)) { [g removeFromSuperview]; g = nil; }
    if (!g) {
        UIVisualEffect *eff = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        g = [[UIVisualEffectView alloc] initWithEffect:eff];
        g.tag = glassTag;
        g.userInteractionEnabled = NO;
        g.clipsToBounds = YES;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        [host insertSubview:g belowSubview:low];
        objc_setAssociatedObject(cell, &kWCGCardGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        NSUInteger gi = [host.subviews indexOfObject:g], li = [host.subviews indexOfObject:low];
        if (gi != NSNotFound && li != NSNotFound && gi > li) [host insertSubview:g belowSubview:low];
    }
    WCGSetFrameIfNeeded(g, [cell convertRect:r toView:host]);
    CGFloat rad = MIN(WCGBubbleCornerRadius(), r.size.height / 2.0);
    if (fabs(g.layer.cornerRadius - rad) > 0.01) g.layer.cornerRadius = rad;
    if (outR) *outR = r;
    return via;
}
void WCGCardGlassApply(UIView *cell) {
    BOOL fwdOn = WCGFwdGlassEnabled(), musOn = WCGMusicGlassEnabled();
    BOOL had = objc_getAssociatedObject(cell, &kWCGCardMapKey) != nil || objc_getAssociatedObject(cell, &kWCGCardGlassKey) != nil;
    if (!fwdOn && !musOn) { if (had) WCGCardRestore(cell); return; }
    // 文件卡片归气泡玻璃（tag 63）管
    if (WCGClassNameHas([cell class], @"AppFile", 0)) { if (had) WCGCardRestore(cell); return; }
    id wrap = WCGMsgCellWrap(cell);
    NSInteger at = -1;
    NSInteger kind = WCGCardKindOf(cell, wrap, &at);
    BOOL on = (kind == WCGCardFwd && fwdOn) || (kind == WCGCardMusic && musOn);
    if (!on) { if (had) WCGCardRestore(cell); return; }
    if (!cell.window || cell.bounds.size.height < 20) return;
    static BOOL dumped[3];
    if (!dumped[kind]) { dumped[kind] = YES; WCGDiagViewDump([NSString stringWithFormat:@"card glass dump kind=%@ apptype=%ld", kind == WCGCardFwd ? @"fwd" : @"music", (long)at], cell, cell); }
    BOOL isSender = WCGMsgCellIsSender(cell);
    CGRect r = CGRectNull;
    NSUInteger fills = 0;
    NSString *via = nil;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    @try { via = WCGCardGlassPlace(cell, kind, isSender, kind == WCGCardMusic ? kWCGTagMusicGlass : kWCGTagFwdGlass, &r, &fills); } @catch (__unused NSException *e) { via = nil; }
    [CATransaction commit];
    if (!via) WCGCardRestore(cell);   // fail-safe：找不到卡片就什么都不留
    NSString *cls = NSStringFromClass([cell class]);
    NSString *key = kind == WCGCardFwd ? [NSString stringWithFormat:@"fwd glass cls=%@ via=%@ apptype=%ld ok=%d", cls, via ?: @"-", (long)at, via != nil]
                                       : [NSString stringWithFormat:@"music glass cls=%@ bg=%@ fills=%lu apptype=%ld ok=%d", cls, via ?: @"-", (unsigned long)fills, (long)at, via != nil];
    WCGDiagOnChange(key, [key stringByAppendingFormat:@" self=%d frame=%@", isSender, NSStringFromCGRect(r)]);
}
