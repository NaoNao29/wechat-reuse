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

#import "WCG.h"

static BOOL WCGQuoteGlassRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyQuoteGlass]; }
BOOL WCGQuoteGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGQuoteGlassRead()); }
static BOOL WCGQuoteArrowRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyQuoteArrow]; }
BOOL WCGQuoteArrowEnabled(void) { WCG_PREF_CACHED(BOOL, WCGQuoteArrowRead()); }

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

// ================= 0.1-2p：引用块缩短（照用户 IMG_2910 手绘）=================
// 箭头开着（tag 71）时，引用块在微信排版之后缩短 22pt：对方消息 = 左边往右收（右边不动），自己的消息镜像 = 右边往左收（左边不动），
//   给「[」形箭头和「回复」字腾出位置。改的是引用块自己的 frame（在它父视图坐标里），点按区跟着走；我们的引用玻璃是它的子视图（bounds），自动跟着。
// 幂等：引用块上记 @[原 frame, 我们设的 frame]；当前 frame ≈ 我们设的 → 已经缩过；否则当成微信新排的原 frame 重新算。宽 − 22 < 60 → 不缩。
// 引用块里的内容（微信按原宽排的）：缩完后直接子视图（和铺满宽度的容器的子视图，再一层）右边超出新宽的——
//   铺满宽度的（底图 / 容器）宽 = 新宽；文字类（UILabel / UITextView / 类名含 Text / Label）宽收到「原右边距」以内；其它（缩略图）往左挪。原 frame 记着，关掉换回。
// 诊断（同样内容只记一次）：`quote shift side= d= ok= fixed= why=`。
static char kWCGQSStateKey;   // 引用块上：@[原 frame, 设的 frame]
static char kWCGQSSubKey;     // 引用块上：NSMapTable 子视图(weak) → @[原 frame, 设的 frame]
static const CGFloat kWCGQuoteShift = 22;
static BOOL WCGRectNear2(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.5 && fabs(a.origin.y - b.origin.y) < 0.5 && fabs(a.size.width - b.size.width) < 0.5 && fabs(a.size.height - b.size.height) < 0.5;
}
static BOOL WCGQuoteIsTextish(UIView *x) {
    return [x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UITextView class]] || WCGClassNameHas([x class], @"Text", 0) || WCGClassNameHas([x class], @"Label", 0);
}
static NSUInteger WCGQuoteFitChildren(UIView *host, CGFloat oldW, CGFloat newW, NSMapTable *m, int depth) {
    NSUInteger n = 0;
    for (UIView *x in host.subviews) {
        if (x.tag == kWCGTagQuoteGlass) continue;
        CGRect f = x.frame;
        NSArray *st = [m objectForKey:x];
        if (st.count == 2 && WCGRectNear2(f, [st[1] CGRectValue])) { if (depth < 1 && f.size.width >= newW - 2) n += WCGQuoteFitChildren(x, oldW, newW, m, depth + 1); continue; }
        if (CGRectGetMaxX(f) <= newW + 0.5) continue;
        CGRect nf = f;
        if (f.origin.x <= 2 && f.size.width >= oldW - 2) nf.size.width = newW - MAX(f.origin.x, 0) - MAX(0, oldW - CGRectGetMaxX(f));   // 铺满宽度
        else {
            CGFloat rin = MAX(0, oldW - CGRectGetMaxX(f));
            if (WCGQuoteIsTextish(x)) { nf.size.width = newW - rin - f.origin.x; if (nf.size.width < 16) continue; }
            else { nf.origin.x = newW - rin - f.size.width; if (nf.origin.x < 0) continue; }
        }
        [m setObject:@[[NSValue valueWithCGRect:f], [NSValue valueWithCGRect:nf]] forKey:x];
        x.frame = nf;
        n++;
        if (depth < 1 && nf.size.width >= newW - 2) n += WCGQuoteFitChildren(x, oldW, newW, m, depth + 1);
    }
    return n;
}
static void WCGQuoteShiftRestore(UIView *refer) {
    if (!refer) return;
    NSArray *st = objc_getAssociatedObject(refer, &kWCGQSStateKey);
    if (st.count == 2) {
        if (WCGRectNear2(refer.frame, [st[1] CGRectValue])) refer.frame = [st[0] CGRectValue];
        NSMapTable *m = objc_getAssociatedObject(refer, &kWCGQSSubKey);
        for (UIView *x in [[m keyEnumerator] allObjects]) {
            NSArray *ss = [m objectForKey:x];
            if (ss.count == 2 && WCGRectNear2(x.frame, [ss[1] CGRectValue])) x.frame = [ss[0] CGRectValue];
        }
    }
    objc_setAssociatedObject(refer, &kWCGQSStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(refer, &kWCGQSSubKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static char kWCGQSLastReferKey;   // cell 上：WCGWeakBox（上次缩过的引用块，换了 / 关掉时换回）
static void WCGQuoteShiftApply(UIView *cell, UIView *refer, BOOL on) {
    WCGWeakBox *lb = objc_getAssociatedObject(cell, &kWCGQSLastReferKey);
    if (lb.view && (lb.view != refer || !on)) { WCGQuoteShiftRestore(lb.view); lb.view = nil; }
    if (!on || !refer) return;
    BOOL isSender = WCGMsgCellIsSender(cell);
    CGRect cur = refer.frame;
    NSArray *st = objc_getAssociatedObject(refer, &kWCGQSStateKey);
    CGRect orig, set;
    if (st.count == 2 && WCGRectNear2(cur, [st[1] CGRectValue])) { orig = [st[0] CGRectValue]; set = cur; }
    else {
        orig = cur;
        if (orig.size.width - kWCGQuoteShift < 60) {
            objc_setAssociatedObject(refer, &kWCGQSStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            WCGDiagOnChange([NSString stringWithFormat:@"quote shift side=%@ d=0 ok=0 why=narrow", isSender ? @"R" : @"L"], nil);
            return;
        }
        set = orig;
        set.size.width -= kWCGQuoteShift;
        if (!isSender) set.origin.x += kWCGQuoteShift;
        refer.frame = set;
        objc_setAssociatedObject(refer, &kWCGQSStateKey, @[[NSValue valueWithCGRect:orig], [NSValue valueWithCGRect:set]], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!lb) { lb = [WCGWeakBox new]; objc_setAssociatedObject(cell, &kWCGQSLastReferKey, lb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    lb.view = refer;
    NSMapTable *m = objc_getAssociatedObject(refer, &kWCGQSSubKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(refer, &kWCGQSSubKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSUInteger fixed = WCGQuoteFitChildren(refer, orig.size.width, set.size.width, m, 0);
    NSString *k = [NSString stringWithFormat:@"quote shift side=%@ d=%.0f ok=1 fixed=%d", isSender ? @"R" : @"L", kWCGQuoteShift, fixed > 0];
    WCGDiagOnChange(k, [k stringByAppendingFormat:@" n=%lu orig=%@ set=%@ refer=%@", (unsigned long)fixed, NSStringFromCGRect(orig), NSStringFromCGRect(set), NSStringFromClass([refer class])]);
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
    const CGFloat tail = [bvia isEqualToString:@"bg"] ? 5.5 : 0;   // 尖角（同 CardGlass / Bubble.xm 5.5pt），可见边在它里面
    CGFloat dir = isSender ? -1 : 1;
    CGFloat edge, x, tip;
    if (!isSender) {
        edge = CGRectGetMinX(bubble) + tail;
        x = MIN(edge, CGRectGetMinX(quote)) - 8;
        if (!CGRectIsNull(avatar) && CGRectGetMaxX(avatar) < edge && x < CGRectGetMaxX(avatar) + 2) x = CGRectGetMaxX(avatar) + 2;
        tip = CGRectGetMinX(quote) - 1;
    } else {
        edge = CGRectGetMaxX(bubble) - tail;
        x = MAX(edge, CGRectGetMaxX(quote)) + 8;
        if (!CGRectIsNull(avatar) && CGRectGetMinX(avatar) > edge && x > CGRectGetMinX(avatar) - 2) x = CGRectGetMinX(avatar) - 2;
        tip = CGRectGetMaxX(quote) + 1;
    }
    CGFloat ys = MAX(CGRectGetMidY(bubble), CGRectGetMaxY(bubble) - 16);
    CGFloat y1 = CGRectGetMinY(quote) + MIN(quote.size.height / 2.0, 22);
    if (y1 - ys < 8 || x < 1 || x > cell.bounds.size.width - 1 || (tip - x) * dir < 3 || (edge - x) * dir < 1) {
        WCGQuoteArrowHide(cell);
        NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=0 why=noroom refer=%@", side, rcls];
        WCGDiagOnChange(k, [k stringByAppendingFormat:@" bubble=%@ quote=%@ x=%.1f tip=%.1f", NSStringFromCGRect(bubble), NSStringFromCGRect(quote), x, tip]);
        return;
    }
    NSString *colVia = nil;
    UIColor *col = WCGQuoteTextColor(refer, &colVia);
    BOOL dark = cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIColor *rc = [col resolvedColorWithTraitCollection:cell.traitCollection];
    // 容器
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
    WCGSetFrameIfNeeded(cont, cell.bounds);
    if (cont.hidden) cont.hidden = NO;
    {   // 只在最上面是微信自己的视图时才提到最上（和「已撤回」标签 / 消息时间互相不抢）
        NSInteger lt = cell.subviews.lastObject.tag;
        if (lt != kWCGTagQuoteArrow && lt != kWCGTagMsgTime && lt != kWCGAntiRecallLabelTag) [cell bringSubviewToFront:cont];
    }
    NSString *sig = [NSString stringWithFormat:@"%@|%.1f,%.1f,%.1f,%.1f|%.1f,%.1f,%.1f,%.1f|%.1f,%.1f,%.1f,%.1f|%d|%@|%.1f", side,
        bubble.origin.x, bubble.origin.y, bubble.size.width, bubble.size.height, quote.origin.x, quote.origin.y, quote.size.width, quote.size.height,
        avatar.origin.x, avatar.origin.y, avatar.size.width, avatar.size.height, dark, WCGColorHexString(rc) ?: @"-", tail];
    if ([cont.accessibilityIdentifier isEqualToString:sig]) return;   // 几何、颜色都没变：不重画
    cont.accessibilityIdentifier = sig;
    // 「[」：气泡边 (edge, ys) 横出到竖线 → 拐下（圆角 3）→ 拐进引用块 → 箭头两笔 4pt
    CGFloat cr = MIN(3.0, MIN((y1 - ys) / 2.0, fabs(edge - x)));
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(edge, ys)];
    [p addLineToPoint:CGPointMake(x + dir * cr, ys)];
    [p addQuadCurveToPoint:CGPointMake(x, ys + cr) controlPoint:CGPointMake(x, ys)];
    [p addLineToPoint:CGPointMake(x, y1 - cr)];
    [p addQuadCurveToPoint:CGPointMake(x + dir * cr, y1) controlPoint:CGPointMake(x, y1)];
    [p addLineToPoint:CGPointMake(tip, y1)];
    CGFloat ah = MIN(4.0, fabs(tip - x) - cr);
    if (ah >= 2) {
        [p moveToPoint:CGPointMake(tip - dir * ah, y1 - ah * 0.75)];
        [p addLineToPoint:CGPointMake(tip, y1)];
        [p addLineToPoint:CGPointMake(tip - dir * ah, y1 + ah * 0.75)];
    }
    sl.frame = cont.bounds;
    sl.path = p.CGPath;
    sl.strokeColor = rc.CGColor;
    lb.textColor = col;
    // 「回复」：括号里面（竖线和引用块之间），横线上方；放不下（碰到气泡）就放横线下方；宽度不够就不显示
    CGSize ls = lb.bounds.size;
    CGFloat inL = isSender ? tip + 4 : x + 3, inR = isSender ? x - 3 : tip - 4;
    NSString *labelVia = nil;
    CGRect lf = CGRectZero;
    if (inR - inL >= ls.width) {
        CGFloat lx = isSender ? inR - ls.width : inL;
        lf = CGRectMake(lx, y1 - ls.height - 1, ls.width, ls.height);
        BOOL hitsBubble = CGRectIntersectsRect(lf, CGRectInset(bubble, tail, 0)) || CGRectGetMinY(lf) < ys + 1;
        if (!hitsBubble) labelVia = @"above";
        else {
            lf.origin.y = y1 + 1.5;
            if (CGRectGetMaxY(lf) <= cell.bounds.size.height - 1 && !CGRectIntersectsRect(lf, quote)) labelVia = @"below";
        }
        if (labelVia && !CGRectIsNull(avatar) && CGRectIntersectsRect(lf, avatar)) labelVia = nil;
    }
    if (labelVia) { lb.hidden = NO; WCGSetFrameIfNeeded(lb, lf); } else lb.hidden = YES;
    CGRect ar = CGRectInset(CGPathGetBoundingBox(p.CGPath), -1, -1);
    if (labelVia) ar = CGRectUnion(ar, lf);
    objc_setAssociatedObject(cont, &kWCGQARectKey, [NSValue valueWithCGRect:ar], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=1 label=%@ col=%@ refer=%@", side, labelVia ?: @"none", colVia, rcls];
    WCGDiagOnChange(k, [k stringByAppendingFormat:@" bubble=%@(%@) quote=%@ avatar=%@ x=%.1f edge=%.1f tip=%.1f ys=%.1f y1=%.1f", NSStringFromCGRect(bubble), bvia, NSStringFromCGRect(quote), NSStringFromCGRect(avatar), x, edge, tip, ys, y1]);
}
// ================= 入口（CommonMessageCellView layoutSubviews）=================
void WCGQuoteDecorApply(UIView *cell) {
    BOOL glassOn = WCGQuoteGlassEnabled(), arrowOn = WCGQuoteArrowEnabled();
    if (!glassOn && (objc_getAssociatedObject(cell, &kWCGQGMapKey) || objc_getAssociatedObject(cell, &kWCGQGGlassKey))) WCGQuoteGlassRestore(cell);
    if (!arrowOn) {
        WCGQuoteArrowHide(cell);
        WCGWeakBox *lb = objc_getAssociatedObject(cell, &kWCGQSLastReferKey);
        if (lb.view) { WCGQuoteShiftRestore(lb.view); lb.view = nil; }   // 0.1-2p：箭头关了，引用块换回原宽
    }
    if ((!glassOn && !arrowOn) || !cell.window) return;
    UIView *refer = WCGQuoteReferOf(cell);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    @try { WCGQuoteShiftApply(cell, refer, arrowOn); } @catch (__unused NSException *e) {}   // 0.1-2p：先缩引用块，玻璃 / 箭头按缩后的算
    if (glassOn) { @try { WCGQuoteGlassApply(cell, refer); } @catch (__unused NSException *e) {} }
    if (arrowOn) { @try { WCGQuoteArrowApply(cell, refer); } @catch (__unused NSException *e) { WCGQuoteArrowHide(cell); } }
    [CATransaction commit];
}
