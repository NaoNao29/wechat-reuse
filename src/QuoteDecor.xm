// WCGlow · QuoteDecor
// 0.1-2o：消息下面的引用块（引用了别的消息的那块灰框）——
//   • 引用块液态玻璃（tag 70，默认关）：灰底换玻璃，文字 / 缩略图不动，点引用跳转不变（玻璃不接触摸）。
//   • 「回复」箭头（tag 71，默认关）：从回复气泡侧边往下、拐弯指进引用块的细 L 形箭头，旁边小字「回复」；颜色 = 引用块文字颜色（UILabel / UITextView 的 textColor，
//     拿不到用系统次要文字色）；对方消息画在左边，自己的消息镜像到右边。容器（tag 9495）加在消息 cell 上、userInteractionEnabled NO，点引用跳转照旧；
//     cell 布局时算几何，签名（气泡 / 引用块 / 头像区、左右、深浅、颜色）没变就不重画；不该画时藏起来留着复用。
//     「回复」放在竖线外侧（左边消息 = 竖线左边，头像那一列），和头像重叠就往下挪到头像下面，还不行就不显示字（箭头照画）。
//     气泡区 = getBgImageView（看得见或被我们钉隐身），没有用 m_bubbleBorderFrame；引用块不在气泡下面（上边 < 气泡底 − 4）→ 不画（fail-safe）。
// 引用块 = cell 里第一个类名含 Refer（不分大小写）、没藏起来的视图（广度优先、≤ 400 个，和 MiscUI WCGApplyCellExtras 快速定位 / 引用圆角同一个规则；
//   设备诊断见过 `refer view=MMInputMsgReferView`）。找到的记在 cell 上（弱引用），下次先核对还在 cell 里、没藏、尺寸正常再用。
// 灰底在哪：引用块自己的底色，或者 2 层内铺满它的子视图（类名含 ImageView 且没子视图 → 钉隐身；有看得见的底色 → 底色锁透明）。
//   一样都没找到 → 不放玻璃（fail-safe），记一次视图树。原值记着，关掉 / cell 复用就换回。圆角 = 气泡圆角（≤ 高 / 2）。
// 诊断（同样的内容只记一次）：`quote glass cls= bg= ok=`、`quote arrow side=L|R bubble= quote= ok= label= col=`；第一次记 `quote decor dump`。
// 0.1-2p：箭头改成「[」形 + 字在括号里，箭头开着时引用块缩短 22pt（见下面两节）；0.1-2o 的 L 形 / 字在竖线外侧已换掉。
// 0.1-2r：固定让 36pt（短引用整块挪、长引用收窄 + RichTextView 重新赋内容重排、缩略图不压字），箭头尖正好在引用块边上，「回复」只在线中间 / 箭头内侧。
// 0.1-2s：收窄 / 重排全部去掉（RichTextView 不重排，字被切）：放得下就整块挪 36pt，放不下就不动 + 短箭头；箭头尖停在引用块边外 4pt。

#import "WCG.h"

static BOOL WCGQuoteGlassRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyQuoteGlass]; }
BOOL WCGQuoteGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGQuoteGlassRead()); }
static BOOL WCGQuoteArrowRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyQuoteArrow]; }
BOOL WCGQuoteArrowEnabled(void) { WCG_PREF_CACHED(BOOL, WCGQuoteArrowRead()); }
static NSInteger WCGQuoteArrowLabelPosRead(void) { NSInteger v = [[NSUserDefaults standardUserDefaults] integerForKey:kWCGKeyQuoteArrowLabelPos]; return (v == 1) ? 1 : 0; }
NSInteger WCGQuoteArrowLabelPos(void) { WCG_PREF_CACHED(NSInteger, WCGQuoteArrowLabelPosRead()); }   // 0.1-2r

// ================= 找引用块 =================
static char kWCGQRefKey;   // cell 上：WCGWeakBox（view = 引用块）
static BOOL WCGQuoteReferUsable(UIView *v, UIView *cell) {
    return v && !v.hidden && v.alpha > 0.01 && v.bounds.size.width >= 30 && v.bounds.size.height >= 12 && [v isDescendantOfView:cell];
}
static UIView *WCGQuoteReferOf(UIView *cell) {
    WCGWeakBox *box = objc_getAssociatedObject(cell, &kWCGQRefKey);
    UIView *v = box.view;
    if (WCGQuoteReferUsable(v, cell)) return v;
    v = nil;
    NSMutableArray *q = [NSMutableArray arrayWithArray:cell.subviews];
    NSUInteger qi = 0;
    int guard = 0;
    while (qi < q.count && guard++ < 400) {
        UIView *x = q[qi++];
        if (!x.hidden && WCGClassNameHas([x class], @"Refer", NSCaseInsensitiveSearch)) { v = x; break; }
        [q addObjectsFromArray:x.subviews];
    }
    if (!WCGQuoteReferUsable(v, cell)) v = nil;
    if (!box) { box = [WCGWeakBox new]; objc_setAssociatedObject(cell, &kWCGQRefKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    box.view = v;
    return v;
}
static void WCGQuoteDumpOnce(UIView *cell, UIView *refer, NSString *why) {
    static int n = 0;
    if (n >= 2) return;   // 最多两次（玻璃 / 箭头各可能一次）
    n++;
    WCGDiagViewDump([NSString stringWithFormat:@"quote decor dump why=%@ refer=%@", why, refer ? NSStringFromClass([refer class]) : @"nil"], refer ?: cell, cell);
}

// ================= 引用块玻璃 =================
static char kWCGQGMapKey;     // cell 上：NSMapTable 视图(weak) → @"pin" | @"bg" | UIColor/NSNull
static char kWCGQGGlassKey;   // cell 上：玻璃
static void WCGQuoteGlassRestore(UIView *cell) {
    UIView *g = objc_getAssociatedObject(cell, &kWCGQGGlassKey);
    if (g) { [g removeFromSuperview]; objc_setAssociatedObject(cell, &kWCGQGGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGQGMapKey);
    if (!m) return;
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        id how = [m objectForKey:x];
        if ([how isEqual:@"pin"]) WCGPinInvisible(x, NO);
        else if ([how isEqual:@"bg"]) WCGPinClearBg(x, NO);
        else x.backgroundColor = [how isKindOfClass:[UIColor class]] ? how : nil;
    }
    objc_setAssociatedObject(cell, &kWCGQGMapKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGQuoteGlassApply(UIView *cell, UIView *refer) {
    if (!refer) { WCGQuoteGlassRestore(cell); return; }
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGQGMapKey);
    UIView *g = objc_getAssociatedObject(cell, &kWCGQGGlassKey);
    // 换了引用块（cell 复用）：先全部换回
    if (m) for (UIView *x in [[m keyEnumerator] allObjects]) if (x != refer && ![x isDescendantOfView:refer]) { WCGQuoteGlassRestore(cell); m = nil; g = nil; break; }
    NSMutableArray *pins = [NSMutableArray array], *clears = [NSMutableArray array];
    NSUInteger owned = 0;
    CGSize rz = refer.bounds.size;
    if (m && [m objectForKey:refer]) owned++;
    else if (WCGColorVisible(refer.backgroundColor) && !WCGPinIsClearBg(refer)) [clears addObject:refer];
    NSMutableArray *q = [NSMutableArray array];
    for (UIView *c in refer.subviews) [q addObject:@[c, @1]];
    NSUInteger i = 0;
    while (i < q.count && i < 60) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x == g || x.tag == kWCGTagQuoteGlass) continue;
        if (d < 2) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        CGRect f = [x convertRect:x.bounds toView:refer];
        if (f.size.width < rz.width - 2 || f.size.height < rz.height - 2) continue;   // 不铺满的不是底
        if (m && [m objectForKey:x]) { owned++; continue; }
        if (x.hidden || x.alpha < 0.01) continue;
        if ([x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UITextView class]] || WCGClassNameHas([x class], @"Text", 0) || WCGClassNameHas([x class], @"Label", 0)) continue;
        if (WCGClassNameHas([x class], @"ImageView", 0) && x.subviews.count == 0) { if (!WCGPinIsInvisible(x)) [pins addObject:x]; }
        else if (WCGColorVisible(x.backgroundColor) && !WCGPinIsClearBg(x)) [clears addObject:x];
    }
    NSUInteger bgN = owned + pins.count + clears.count;
    NSString *cls = NSStringFromClass([refer class]);
    if (!bgN) {
        WCGQuoteGlassRestore(cell);
        WCGQuoteDumpOnce(cell, refer, @"glass no bg");
        WCGDiagOnChange([NSString stringWithFormat:@"quote glass cls=%@ bg=0 ok=0", cls], nil);
        return;
    }
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(cell, &kWCGQGMapKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    for (UIView *x in pins) if (WCGPinInvisible(x, YES)) [m setObject:@"pin" forKey:x];
    for (UIView *x in clears) {
        id orig = x.backgroundColor ?: [NSNull null];
        if (WCGPinClearBg(x, YES)) [m setObject:@"bg" forKey:x];
        else { [m setObject:orig forKey:x]; x.backgroundColor = [UIColor clearColor]; }
    }
    if (g && g.superview != refer) { [g removeFromSuperview]; g = nil; }
    if (!g) {
        UIVisualEffect *eff = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        UIVisualEffectView *ng = [[UIVisualEffectView alloc] initWithEffect:eff];
        ng.tag = kWCGTagQuoteGlass;
        ng.userInteractionEnabled = NO;
        ng.clipsToBounds = YES;
        ng.layer.cornerCurve = kCACornerCurveContinuous;
        [refer insertSubview:ng atIndex:0];
        g = ng;
        objc_setAssociatedObject(cell, &kWCGQGGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (refer.subviews.firstObject != g) {
        [refer insertSubview:g atIndex:0];
    }
    WCGSetFrameIfNeeded(g, refer.bounds);
    CGFloat rad = MIN(WCGBubbleCornerRadius(), rz.height / 2.0);
    if (fabs(g.layer.cornerRadius - rad) > 0.01) g.layer.cornerRadius = rad;
    WCGDiagOnChange([NSString stringWithFormat:@"quote glass cls=%@ bg=%lu ok=1", cls, (unsigned long)bgN],
                    [NSString stringWithFormat:@"quote glass cls=%@ bg=%lu (pin=%lu clear=%lu) ok=1 frame=%@", cls, (unsigned long)bgN, (unsigned long)pins.count, (unsigned long)clears.count, NSStringFromCGRect([refer convertRect:refer.bounds toView:cell])]);
}

// ================= 0.1-2s：引用块只「整块挪」或「不动」（去掉收窄 / 重排）=================
// 设备诊断（WCGlow-0.1-2-diag-a93c218984a6）：RichTextView（MMInputMsgReferView._richTextView，自己画字）每次 `quote reflow … fit=0 lines=0 as=none`，
//   收窄后根本不重排，字被直接切掉（截图「不矢」「系统输」「18的」）。所以 0.1-2r 的 narrow / rich 重排 / 缩略图收窄 / loop 兜底全部删掉：
//   引用块永远保持微信给的宽度，内容一个都不动。
//   • move：整块往远离头像的方向挪 D = 36pt（kWCGQuoteInset）——前提：挪完远边 ≤「对面边界」（镜像气泡最远边：对方消息 ≤ cell 宽 − 气泡左边，
//     自己的 ≥ cell 宽 − 气泡右边），并且挪完还在 cell 里面（0 ≤ minX、maxX ≤ cell 宽，竖直方向本来就在 cell 里）；
//   • stub：放不下 36pt 就完全不挪（不挪一半），箭头用现有空隙画一小段，「回复」强制放箭头内侧（放不下就不显示）。
//   引用块竖直方向不在 cell 里（微信自己排到了 cell 外）→ 不挪（stub），永远不压到下一行。
// 幂等：引用块上记 @[原 frame, 设的 frame, mode]；当前 frame ≈ 设的 → 已处理；否则当成微信新排的原 frame 重算。箭头关掉 / 换了引用块换回原 frame。
// 诊断（变了才记）：`quote place side= mode=move|stub room= d= orig= set=`。
static char kWCGQSStateKey;   // 引用块上：@[原 frame, 设的 frame, mode]
static const CGFloat kWCGQuoteInset = 36;
static BOOL WCGRectNear2(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.5 && fabs(a.origin.y - b.origin.y) < 0.5 && fabs(a.size.width - b.size.width) < 0.5 && fabs(a.size.height - b.size.height) < 0.5;
}
// 整块往外挪的余量（cell 坐标；镜像「气泡最远边」，并且不出 cell）
static CGFloat WCGQuoteMoveRoom(UIView *cell, UIView *refer, CGRect orig, BOOL isSender, CGFloat *outLimit) {
    CGRect bub = WCGMsgCellBubbleRect(cell);
    CGFloat cw = cell.bounds.size.width;
    CGRect oc = [refer.superview convertRect:orig toView:cell];
    CGFloat limit, room;
    if (!isSender) { limit = CGRectIsNull(bub) ? cw - 60 : cw - CGRectGetMinX(bub); limit = MIN(limit, cw); room = limit - CGRectGetMaxX(oc); }
    else { limit = CGRectIsNull(bub) ? 60 : cw - CGRectGetMaxX(bub); limit = MAX(limit, 0); room = CGRectGetMinX(oc) - limit; }
    if (outLimit) *outLimit = limit;
    return room;
}
static void WCGQuoteShiftRestore(UIView *refer) {
    if (!refer) return;
    NSArray *st = objc_getAssociatedObject(refer, &kWCGQSStateKey);
    if (st.count >= 2 && WCGRectNear2(refer.frame, [st[1] CGRectValue])) refer.frame = [st[0] CGRectValue];
    objc_setAssociatedObject(refer, &kWCGQSStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// 引用块现在的处理方式：@"move" / @"stub"；没处理过 / 被微信改过 = nil
static NSString *WCGQuotePlaceMode(UIView *refer) {
    NSArray *st = refer ? objc_getAssociatedObject(refer, &kWCGQSStateKey) : nil;
    if (st.count >= 3 && WCGRectNear2(refer.frame, [st[1] CGRectValue])) return st[2];
    return nil;
}
static char kWCGQSLastReferKey;   // cell 上：WCGWeakBox（上次处理过的引用块，换了 / 关掉时换回）
static void WCGQuoteShiftApply(UIView *cell, UIView *refer, BOOL on) {
    WCGWeakBox *lb = objc_getAssociatedObject(cell, &kWCGQSLastReferKey);
    if (lb.view && (lb.view != refer || !on)) { WCGQuoteShiftRestore(lb.view); lb.view = nil; }
    if (!on || !refer || !refer.superview) return;
    if (!lb) { lb = [WCGWeakBox new]; objc_setAssociatedObject(cell, &kWCGQSLastReferKey, lb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    lb.view = refer;
    if (WCGQuotePlaceMode(refer)) return;   // 已处理（frame 还是我们设的）
    BOOL isSender = WCGMsgCellIsSender(cell);
    NSString *side = isSender ? @"R" : @"L";
    CGRect orig = refer.frame, set = orig;
    const CGFloat d = kWCGQuoteInset;
    CGFloat limit = 0, room = WCGQuoteMoveRoom(cell, refer, orig, isSender, &limit);
    CGRect oc = [refer.superview convertRect:orig toView:cell];
    CGFloat cw = cell.bounds.size.width, ch = cell.bounds.size.height;
    BOOL inCellV = CGRectGetMinY(oc) >= -0.5 && CGRectGetMaxY(oc) <= ch + 0.5;
    CGRect moved = CGRectOffset(oc, isSender ? -d : d, 0);
    BOOL inCellH = CGRectGetMinX(moved) >= -0.5 && CGRectGetMaxX(moved) <= cw + 0.5;
    NSString *mode = (room >= d && inCellV && inCellH) ? @"move" : @"stub";
    if ([mode isEqualToString:@"move"]) { set.origin.x += isSender ? -d : d; refer.frame = set; }
    objc_setAssociatedObject(refer, &kWCGQSStateKey, @[[NSValue valueWithCGRect:orig], [NSValue valueWithCGRect:set], mode], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *k = [NSString stringWithFormat:@"quote place side=%@ mode=%@ d=%.0f", side, mode, [mode isEqualToString:@"move"] ? d : 0];
    WCGDiagOnChange(k, [NSString stringWithFormat:@"quote place side=%@ mode=%@ room=%.1f d=%.0f orig=%@ set=%@ limit=%.1f inCell=%d%d refer=%@", side, mode, room, [mode isEqualToString:@"move"] ? d : 0,
        NSStringFromCGRect(orig), NSStringFromCGRect(set), limit, inCellV, inCellH, NSStringFromClass([refer class])]);
}
// ================= 「回复」箭头（0.1-2p：「[」形）=================
// 照用户 IMG_2910 手绘：细线从回复气泡的侧边（对方消息 = 左边，气泡下半的中线）往外伸一小段 → 拐下 → 拐进引用块左边中间，末端箭头指着引用块；
//   「回复」小字放在括号里面（竖线和引用块之间、横线上方；上方放不下就放横线下方；宽度不够就不显示字），不进头像那一列。自己的消息镜像到右边。
// 竖线位置 = 气泡可见边（getBgImageView 的区去掉尖角 5.5pt）外 8pt，但不进头像（头像边 + 2）。容器（tag 9495）不接触摸，点引用照旧跳转。
// 签名（气泡 / 引用块 / 头像区、左右、深浅、颜色）没变就不重画；箭头 + 字的外框记在 cell 上，消息时间据此让开（WCGQuoteArrowRectInCell）。
// 诊断：`quote arrow side=L|R ok= label=above|below|none col= refer=`（几何细节在同一行后面）。
static char kWCGQAContKey;    // cell 上：容器
static char kWCGQALayerKey;   // 容器上：CAShapeLayer
static char kWCGQALabelKey;   // 容器上：UILabel
static char kWCGQARectKey;    // 容器上：NSValue（箭头 + 字的外框，cell 坐标）
static void WCGQuoteArrowHide(UIView *cell) {
    UIView *c = objc_getAssociatedObject(cell, &kWCGQAContKey);
    if (c && !c.hidden) c.hidden = YES;
}
CGRect WCGQuoteArrowRectInCell(UIView *cell) {
    UIView *c = objc_getAssociatedObject(cell, &kWCGQAContKey);
    if (!c || c.hidden || c.superview != cell) return CGRectNull;
    NSValue *v = objc_getAssociatedObject(c, &kWCGQARectKey);
    return v ? v.CGRectValue : CGRectNull;
}
// 引用块文字颜色：3 层内第一个有字的 UILabel / UITextView
static UIColor *WCGQuoteTextColor(UIView *refer, NSString **via) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[refer, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (!x.hidden && [x isKindOfClass:[UILabel class]] && ((UILabel *)x).text.length && ((UILabel *)x).textColor) { if (via) *via = @"label"; return ((UILabel *)x).textColor; }
        if (!x.hidden && [x isKindOfClass:[UITextView class]] && ((UITextView *)x).text.length && ((UITextView *)x).textColor) { if (via) *via = @"textview"; return ((UITextView *)x).textColor; }
        if (d < 3) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    if (via) *via = @"fallback";
    return [UIColor secondaryLabelColor];
}
// 0.1-2r / 0.1-2s：几何全在 cell 坐标。起点 ys = 气泡竖直中线；拐进 y1 = 引用块竖直中线；箭头尖停在引用块边外 4pt（对方 = 左边，自己 = 右边）。
//   「[」：气泡外边横出到竖线（边外 8pt，不进头像）→ 圆角拐下 → 横线进引用块，箭头两笔以横线为轴对称。
//   引用块挪了 36pt（place=move）：「回复」按设置「回复位置」（kWCGKeyQuoteArrowLabelPos）：0 线中间 = 横线中间、竖直居中，两边断开各 3pt（─ 回复 →）；
//     1 箭头内侧 = 括号里面：竖线内侧 3pt、横线上方 2pt、在引用块外边，横线不断。
//   引用块没挪（place=stub，放不下 36pt）：只用现有空隙画一小段，「回复」强制箭头内侧，放不下就不显示。
//   0.1-2s 起竖线不再往外伸、不再降到头像下面。自己的消息镜像。
static void WCGQuoteArrowApply(UIView *cell, UIView *refer) {
    if (!refer) { WCGQuoteArrowHide(cell); return; }
    NSString *bvia = nil;
    CGRect bubble = WCGMsgCellBubbleRectEx(cell, &bvia);
    CGRect quote = [refer convertRect:refer.bounds toView:cell];
    NSString *rcls = NSStringFromClass([refer class]);
    BOOL isSender = WCGMsgCellIsSender(cell);
    NSString *side = isSender ? @"R" : @"L";
    if (CGRectIsNull(bubble) || CGRectIsEmpty(bubble) || CGRectGetMinY(quote) < CGRectGetMaxY(bubble) - 4) {
        WCGQuoteArrowHide(cell);
        WCGQuoteDumpOnce(cell, nil, CGRectIsNull(bubble) ? @"arrow no bubble" : @"arrow quote not below bubble");
        NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=0 why=%@ refer=%@", side, CGRectIsNull(bubble) ? @"nobubble" : @"overlap", rcls];
        WCGDiagOnChange(k, [k stringByAppendingFormat:@" bubble=%@ quote=%@", NSStringFromCGRect(bubble), NSStringFromCGRect(quote)]);
        return;
    }
    CGRect avatar = CGRectNull;
    @try {
        UIView *hv = [cell respondsToSelector:@selector(getHeadImageView)] ? [(CommonMessageCellView *)cell getHeadImageView] : nil;
        if ([hv isKindOfClass:[UIView class]] && !hv.hidden && hv.superview && !CGRectIsEmpty(hv.bounds)) avatar = [hv convertRect:hv.bounds toView:cell];
    } @catch (__unused NSException *e) {}
    NSString *pmode = WCGQuotePlaceMode(refer) ?: @"-";
    const BOOL stub = ![pmode isEqualToString:@"move"];   // 0.1-2s：引用块没挪（放不下 36pt）→ 短箭头，「回复」强制箭头内侧
    const NSInteger lpos = stub ? 1 : WCGQuoteArrowLabelPos();
    const CGFloat tail = [bvia isEqualToString:@"bg"] ? 5.5 : 0;   // 尖角（同 CardGlass / Bubble.xm 5.5pt），可见边在它里面
    const CGFloat dir = isSender ? -1 : 1;   // 从竖线往引用块的方向
    const CGFloat gap = 3, ahLen = 4, tipGap = 4;   // 0.1-2s：箭头尖停在引用块边前 4pt（IMG_2926：尖顶到引用块了）
    const CGFloat cw = cell.bounds.size.width;
    // 容器 + 字（先建好，量字宽）
    UIView *cont = objc_getAssociatedObject(cell, &kWCGQAContKey);
    if (cont && cont.superview != cell) { [cont removeFromSuperview]; cont = nil; }
    CAShapeLayer *sl = cont ? objc_getAssociatedObject(cont, &kWCGQALayerKey) : nil;
    UILabel *lb = cont ? objc_getAssociatedObject(cont, &kWCGQALabelKey) : nil;
    if (!cont || !sl || !lb) {
        [cont removeFromSuperview];
        cont = [[UIView alloc] initWithFrame:cell.bounds];
        cont.tag = kWCGTagQuoteArrow;
        cont.userInteractionEnabled = NO;
        cont.backgroundColor = [UIColor clearColor];
        cont.hidden = YES;
        sl = [CAShapeLayer layer];
        sl.fillColor = [UIColor clearColor].CGColor;
        sl.lineWidth = 1.2;
        sl.lineCap = kCALineCapRound;
        sl.lineJoin = kCALineJoinRound;
        [cont.layer addSublayer:sl];
        lb = [[UILabel alloc] init];
        lb.text = @"回复";
        lb.font = [UIFont systemFontOfSize:9 weight:UIFontWeightMedium];
        lb.userInteractionEnabled = NO;
        [lb sizeToFit];
        [cont addSubview:lb];
        objc_setAssociatedObject(cont, &kWCGQALayerKey, sl, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(cont, &kWCGQALabelKey, lb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(cell, &kWCGQAContKey, cont, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cell addSubview:cont];
    }
    CGSize ls = lb.bounds.size;
    CGFloat edge, x, tip;
    if (!isSender) {
        edge = CGRectGetMinX(bubble) + tail;
        x = MIN(edge, CGRectGetMinX(quote)) - 8;
        if (!CGRectIsNull(avatar) && CGRectGetMaxX(avatar) < edge && x < CGRectGetMaxX(avatar) + 2) x = CGRectGetMaxX(avatar) + 2;
        tip = CGRectGetMinX(quote) - tipGap;
    } else {
        edge = CGRectGetMaxX(bubble) - tail;
        x = MAX(edge, CGRectGetMaxX(quote)) + 8;
        if (!CGRectIsNull(avatar) && CGRectGetMinX(avatar) > edge && x > CGRectGetMinX(avatar) - 2) x = CGRectGetMinX(avatar) - 2;
        tip = CGRectGetMaxX(quote) + tipGap;
    }
    CGFloat ys = CGRectGetMidY(bubble), y1 = CGRectGetMidY(quote);
    // 0.1-2s：竖线不再往外伸 / 不再降到头像下面：只用现有空隙。线中间要的长度 = 字 + 两边断口 + 4
    const CGFloat need = ls.width + 2 * gap + 4;
    CGFloat cr = MAX(0, MIN(MIN(3.0, (tip - x) * dir / 2.0), MIN((y1 - ys) / 2.0, fabs(edge - x))));
    CGFloat s0 = x + dir * cr;          // 横线起点（拐角后）
    CGFloat s1 = tip - dir * ahLen;     // 箭头根
    CGFloat span = (s1 - s0) * dir;
    if (y1 - ys < 8 || x < 1 || x > cw - 1 || (tip - x) * dir < 3 || (edge - x) * dir < 1) {
        WCGQuoteArrowHide(cell);
        NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=0 why=noroom refer=%@", side, rcls];
        WCGDiagOnChange(k, [k stringByAppendingFormat:@" bubble=%@ quote=%@ x=%.1f tip=%.1f ys=%.1f y1=%.1f", NSStringFromCGRect(bubble), NSStringFromCGRect(quote), x, tip, ys, y1]);
        return;
    }
    NSString *colVia = nil;
    UIColor *col = WCGQuoteTextColor(refer, &colVia);
    BOOL dark = cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIColor *rc = [col resolvedColorWithTraitCollection:cell.traitCollection];
    WCGSetFrameIfNeeded(cont, cell.bounds);
    if (cont.hidden) cont.hidden = NO;
    {   // 只在最上面是微信自己的视图时才提到最上（和「已撤回」标签 / 消息时间互相不抢）
        NSInteger lt = cell.subviews.lastObject.tag;
        if (lt != kWCGTagQuoteArrow && lt != kWCGTagMsgTime && lt != kWCGAntiRecallLabelTag) [cell bringSubviewToFront:cont];
    }
    NSString *sig = [NSString stringWithFormat:@"q4|%@|%@|%ld|%.1f,%.1f,%.1f,%.1f|%.1f,%.1f,%.1f,%.1f|%.1f,%.1f,%.1f,%.1f|%d|%@|%.1f|%.1f", side, pmode, (long)lpos,
        bubble.origin.x, bubble.origin.y, bubble.size.width, bubble.size.height, quote.origin.x, quote.origin.y, quote.size.width, quote.size.height,
        avatar.origin.x, avatar.origin.y, avatar.size.width, avatar.size.height, dark, WCGColorHexString(rc) ?: @"-", tail, cw];
    if ([cont.accessibilityIdentifier isEqualToString:sig]) return;   // 几何、颜色、位置设置都没变：不重画
    cont.accessibilityIdentifier = sig;
    // 「回复」位置
    NSString *labelVia = nil;
    CGRect lf = CGRectZero;
    CGFloat nearX = 0, farX = 0;   // 线中间时：字靠竖线那边 / 靠引用块那边（x 坐标）
    if (lpos == 1) {
        CGFloat lx = isSender ? x - gap - ls.width : x + gap;
        lf = CGRectMake(round(lx * 2) / 2, round((y1 - 2 - ls.height) * 2) / 2, ls.width, ls.height);
        BOOL fitsH = isSender ? CGRectGetMinX(lf) >= tip + ahLen + 1 - 0.5 : CGRectGetMaxX(lf) <= tip - ahLen - 1 + 0.5;
        BOOL fitsV = CGRectGetMinY(lf) >= ys + cr + 1 && !CGRectIntersectsRect(lf, CGRectInset(bubble, tail, 0)) && !CGRectIntersectsRect(lf, quote);
        if (fitsH && fitsV) labelVia = @"inside";
    } else if (span >= need) {
        CGFloat cx = (s0 + s1) / 2.0;
        lf = CGRectMake(round((cx - ls.width / 2.0) * 2) / 2, round((y1 - ls.height / 2.0) * 2) / 2, ls.width, ls.height);
        nearX = cx - dir * ls.width / 2.0;
        farX = cx + dir * ls.width / 2.0;
        labelVia = @"inline";
    }
    if (labelVia && (CGRectGetMinX(lf) < 0 || CGRectGetMaxX(lf) > cw)) labelVia = nil;
    if (labelVia && !CGRectIsNull(avatar) && CGRectIntersectsRect(lf, avatar)) labelVia = nil;
    // 「[」：气泡边 (edge, ys) 横出到竖线 → 拐下（圆角）→ 横线进引用块（线中间时在字两边断开）→ 箭头两笔对称，尖在引用块边上
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(edge, ys)];
    [p addLineToPoint:CGPointMake(x + dir * cr, ys)];
    [p addQuadCurveToPoint:CGPointMake(x, ys + cr) controlPoint:CGPointMake(x, ys)];
    [p addLineToPoint:CGPointMake(x, y1 - cr)];
    [p addQuadCurveToPoint:CGPointMake(s0, y1) controlPoint:CGPointMake(x, y1)];
    if ([labelVia isEqualToString:@"inline"]) {
        [p addLineToPoint:CGPointMake(nearX - dir * gap, y1)];
        [p moveToPoint:CGPointMake(farX + dir * gap, y1)];
    }
    [p addLineToPoint:CGPointMake(tip, y1)];
    CGFloat ah = MIN(ahLen, (tip - x) * dir - 1);
    if (ah >= 2) {
        [p moveToPoint:CGPointMake(tip - dir * ah, y1 - ah * 0.75)];
        [p addLineToPoint:CGPointMake(tip, y1)];
        [p addLineToPoint:CGPointMake(tip - dir * ah, y1 + ah * 0.75)];
    }
    sl.frame = cont.bounds;
    sl.path = p.CGPath;
    sl.strokeColor = rc.CGColor;
    lb.textColor = col;
    if (labelVia) { lb.hidden = NO; WCGSetFrameIfNeeded(lb, lf); } else lb.hidden = YES;
    CGRect ar = CGRectInset(CGPathGetBoundingBox(p.CGPath), -1, -1);
    if (labelVia) ar = CGRectUnion(ar, lf);
    objc_setAssociatedObject(cont, &kWCGQARectKey, [NSValue valueWithCGRect:ar], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=1 place=%@ label=%@ pos=%ld col=%@ refer=%@", side, pmode, labelVia ?: @"none", (long)lpos, colVia, rcls];
    WCGDiagOnChange(k, [k stringByAppendingFormat:@" bubble=%@(%@) quote=%@ avatar=%@ x=%.1f edge=%.1f tip=%.1f ys=%.1f y1=%.1f span=%.1f need=%.1f stub=%d lf=%@",
        NSStringFromCGRect(bubble), bvia, NSStringFromCGRect(quote), NSStringFromCGRect(avatar), x, edge, tip, ys, y1, span, need, stub, labelVia ? NSStringFromCGRect(lf) : @"-"]);
}
// ================= 入口（CommonMessageCellView layoutSubviews）=================
void WCGQuoteDecorApply(UIView *cell) {
    BOOL glassOn = WCGQuoteGlassEnabled(), arrowOn = WCGQuoteArrowEnabled();
    if (!glassOn && (objc_getAssociatedObject(cell, &kWCGQGMapKey) || objc_getAssociatedObject(cell, &kWCGQGGlassKey))) WCGQuoteGlassRestore(cell);
    if (!arrowOn) {
        WCGQuoteArrowHide(cell);
        WCGWeakBox *lb = objc_getAssociatedObject(cell, &kWCGQSLastReferKey);
        if (lb.view) { WCGQuoteShiftRestore(lb.view); lb.view = nil; }   // 箭头关了，引用块换回原位置
    }
    if ((!glassOn && !arrowOn) || !cell.window) return;
    UIView *refer = WCGQuoteReferOf(cell);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    @try { WCGQuoteShiftApply(cell, refer, arrowOn); } @catch (__unused NSException *e) {}   // 先挪 / 不挪引用块（0.1-2s：不再收窄），箭头 / 玻璃按最终位置
    if (arrowOn) { @try { WCGQuoteArrowApply(cell, refer); } @catch (__unused NSException *e) { WCGQuoteArrowHide(cell); } }
    if (glassOn) { @try { WCGQuoteGlassApply(cell, refer); } @catch (__unused NSException *e) {} }
    [CATransaction commit];
}
