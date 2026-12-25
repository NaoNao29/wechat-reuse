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

// ================= 0.1-2p：引用块缩短；0.1-2q：内容重排 / 排不了整体挪；0.1-2r：固定 36pt + 富文本重排 + 缩略图不压字 =================
// 箭头开着（tag 71）时，引用块在微信排版之后给「[」形箭头和「回复」腾 D = 36pt（kWCGQuoteInset；保证引用块宽 ≥ 80pt，不够就减 D）：
//   先选怎么腾：
//     • 内容本来就放得下的短引用（主文字 sizeThatFits 自然宽 ≤ 现宽 + 1）且往外挪的余量 ≥ D → 整块往外挪 D（move，why=fits），不收窄；
//     • 否则 narrow：对方消息左边往右收、自己的消息右边往左收，内容按新宽排——
//       文字视图收宽（保留原左 / 右边距；有看得见的缩略图 _thumbImageView 且竖直方向和文字重叠 → 文字右边 ≤ 缩略图新左边 − 8pt，
//       缩略图保留原右边距靠右，文字 < 40pt 就不收这条（move））；
//       普通 UILabel → 尾部省略 + preferredMaxLayoutWidth；自定义画字的 UILabel 子类（设备：RichTextView<MMCPLabel<MMUILabel<UILabel）→「rich」：
//       numberOfLines = 2、尾部省略、preferredMaxLayoutWidth = 新宽，用 UILabel 公开 API 重新赋自己的内容（attributedText 有字 → 赋它的 copy，
//       否则 text 有字 → 赋 copy，都没字不赋），setNeedsLayout / setNeedsDisplay，再用 sizeThatFits:(新宽, ∞) / textRectForBounds 核对
//       （`quote reflow`）；UITextView / YYLabel 同 0.1-2q。收完马上（防重入）让引用块 layoutIfNeeded 一次：微信自己的 layoutSubviews 把
//       子视图改回原宽 → 重新套我们的 frame；之后每次 cell 布局核对，改回超过 2 次连着 → 换回、以后整块挪（fail-safe，`quote reflow loop`）。
//   move（兜底）：内容一个都不动，整块往外挪 min(D, 余量)；余量 = 到「气泡最远边」（镜像：对方右边 ≤ cell 宽 − 气泡左边，自己左边 ≥ cell 宽 − 气泡右边）。
//     挪不够 D 时箭头那边的竖线往外伸（见箭头），「回复」照样在线中间，不放上 / 下面。
// 幂等：引用块上记 @[原 frame, 设的 frame, mode, d]；当前 frame ≈ 设的 → 已处理（narrow 只核对子视图有没有被微信改回）；否则当成微信新排的原 frame 重算。
// 原 frame / 文字视图原 lineBreakMode / preferredMaxLayoutWidth / numberOfLines 记着，箭头关掉 / 换了引用块全换回（rich 换回后再赋一次内容）。
// 诊断（同样内容只记一次）：`quote inner dump`、`quote shift side= mode= d= ok= fixed= n= texts=`、`quote shift fallback side= why= shift= room= limit=`、
//   `quote reflow side= w= fit= lines= ok=`、`quote thumb side= thumb= text= mode=`、`quote reflow loop side= n=`、`quote reflow wx side= reset=`。
static char kWCGQSStateKey;   // 引用块上：@[原 frame, 设的 frame, mode, d]
static char kWCGQSSubKey;     // 引用块上：NSMapTable 子视图(weak) → @[原 frame, 设的 frame, 原 lineBreakMode | NSNull, 原 preferredMaxLayoutWidth | NSNull, 原 numberOfLines | NSNull]
static char kWCGQSForceMoveKey;   // 引用块上：NSValue（这个原 frame 收过但被微信改回又收不了 / 来回改 → 以后直接整块挪）
static char kWCGQSResetCntKey;    // 引用块上：NSNumber（连着被微信改回的次数）
static char kWCGQSFreshKey;       // 引用块上：@[起始时间, 次数]（1 秒内重新算的次数，防来回）
static const CGFloat kWCGQuoteInset = 36;
static const CGFloat kWCGQuoteMinW = 80;
static const CGFloat kWCGQuoteThumbGap = 8;
static const CGFloat kWCGQuoteThumbTextMin = 40;
static NSString *gWCGQSide = @"L";   // 当前处理的边（只给诊断用，主线程）
static BOOL gWCGQInLayout = NO;      // 我们自己让引用块 layoutIfNeeded 时：防重入
static BOOL WCGRectNear2(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.5 && fabs(a.origin.y - b.origin.y) < 0.5 && fabs(a.size.width - b.size.width) < 0.5 && fabs(a.size.height - b.size.height) < 0.5;
}
static BOOL WCGQuoteIsTextish(UIView *x) {
    return [x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UITextView class]] || WCGClassNameHas([x class], @"Text", 0) || WCGClassNameHas([x class], @"Label", 0);
}
// UILabel 子类覆写了画字 / 算字区的方法 → 当成自己排版（不能保证按新宽重排）
static BOOL WCGQuoteLabelCustomDraw(Class c) {
    static NSMutableDictionary *cache = nil;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSString *k = NSStringFromClass(c);
    NSNumber *v = cache[k];
    if (v) return v.boolValue;
    BOOL custom = NO;
    Class base = [UILabel class];
    for (NSString *sn in @[@"drawTextInRect:", @"drawRect:", @"textRectForBounds:limitedToNumberOfLines:", @"drawLayer:inContext:"]) {
        SEL s = NSSelectorFromString(sn);
        if (class_getMethodImplementation(c, s) != class_getMethodImplementation(base, s)) { custom = YES; break; }
    }
    cache[k] = @(custom);
    return custom;
}
static BOOL WCGQuoteGetterReturns(id o, SEL s, char t) {
    if (![o respondsToSelector:s]) return NO;
    Method m = class_getInstanceMethod([o class], s);
    if (!m) return NO;
    char r[8] = {0};
    method_getReturnType(m, r, sizeof(r));
    return r[0] == t || (t == 'B' && r[0] == 'c');
}
static BOOL WCGQuoteIsYY(UIView *x) {
    return [x respondsToSelector:NSSelectorFromString(@"textLayout")] && WCGQuoteGetterReturns(x, NSSelectorFromString(@"ignoreCommonProperties"), 'B');
}
// 文字视图种类：label / textview / yy；排不了返回 nil（why 写原因）
// 文字视图种类：label / rich（自定义画字的 UILabel 子类，0.1-2r 起用重新赋内容的办法排）/ textview / yy；排不了返回 nil（why 写原因）
static NSString *WCGQuoteTextKind(UIView *x, NSString **why) {
    if ([x isKindOfClass:[UITextView class]]) return @"textview";
    if (WCGQuoteIsYY(x)) {
        BOOL ign = ((BOOL (*)(id, SEL))objc_msgSend)(x, NSSelectorFromString(@"ignoreCommonProperties"));
        if (ign) { if (why) *why = [NSString stringWithFormat:@"%@:yyFixedLayout", NSStringFromClass([x class])]; return nil; }
        return @"yy";
    }
    if ([x isKindOfClass:[UILabel class]]) return WCGQuoteLabelCustomDraw([x class]) ? @"rich" : @"label";
    if (why) *why = [NSString stringWithFormat:@"%@:unknownText", NSStringFromClass([x class])];
    return nil;
}
static BOOL WCGQuoteHasTextDesc(UIView *v, int depth) {
    for (UIView *c in v.subviews) {
        if (c.hidden || c.tag == kWCGTagQuoteGlass) continue;
        if (WCGQuoteIsTextish(c) || WCGQuoteIsYY(c)) return YES;
        if (depth < 4 && WCGQuoteHasTextDesc(c, depth + 1)) return YES;
    }
    return NO;
}
// 一次性：引用块里面整棵树（类 + 父类、frame（引用块坐标）、文字、numberOfLines、lineBreakMode、自定义画字、layer.contents）+ 对象型 ivar
static NSString *WCGQuoteShortText(UIView *x) {
    id t = nil;
    @try {
        if ([x isKindOfClass:[UILabel class]]) t = ((UILabel *)x).text ?: ((UILabel *)x).attributedText.string;
        else if ([x isKindOfClass:[UITextView class]]) t = ((UITextView *)x).text;
        else if (WCGQuoteGetterReturns(x, @selector(text), '@')) t = ((id (*)(id, SEL))objc_msgSend)(x, @selector(text));
        if (![t isKindOfClass:[NSString class]] && WCGQuoteGetterReturns(x, @selector(attributedText), '@')) {
            id a = ((id (*)(id, SEL))objc_msgSend)(x, @selector(attributedText));
            if ([a isKindOfClass:[NSAttributedString class]]) t = ((NSAttributedString *)a).string;
        }
    } @catch (__unused NSException *e) { t = nil; }
    if (![t isKindOfClass:[NSString class]] || !((NSString *)t).length) return nil;
    NSString *s = [(NSString *)t stringByReplacingOccurrencesOfString:@"\n" withString:@"⏎"];
    return s.length > 24 ? [[s substringToIndex:24] stringByAppendingString:@"…"] : s;
}
static void WCGQuoteInnerDump(UIView *refer, NSString *side) {
    static NSMutableSet *done = nil;
    if (!done) done = [NSMutableSet set];
    if ([done containsObject:side] || done.count >= 2) return;
    [done addObject:side];
    NSMutableString *ms = [NSMutableString stringWithFormat:@"quote inner dump side=%@ cls=%@ frame=%@ clips=%d:", side, NSStringFromClass([refer class]), NSStringFromCGRect(refer.frame), refer.clipsToBounds || refer.layer.masksToBounds];
    NSMutableArray *st = [NSMutableArray array];
    for (UIView *c in [refer.subviews reverseObjectEnumerator]) [st addObject:@[c, @1]];
    int n = 0;
    while (st.count && n < 40 && ms.length < 3500) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        n++;
        NSMutableString *chain = [NSMutableString string];
        for (Class c = class_getSuperclass([x class]); c && c != [UIView class] && c != [NSObject class] && chain.length < 60; c = class_getSuperclass(c)) [chain appendFormat:@"<%@", NSStringFromClass(c)];
        [ms appendFormat:@"\n  %*s%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), chain, NSStringFromCGRect([x convertRect:x.bounds toView:refer]),
            x.hidden ? @" H" : @"", x.alpha < 0.99 ? [NSString stringWithFormat:@" a=%.2f", x.alpha] : @""];
        if (x.tag) [ms appendFormat:@" t=%ld", (long)x.tag];
        if ([x isKindOfClass:[UILabel class]]) {
            UILabel *l = (UILabel *)x;
            [ms appendFormat:@" lines=%ld lbm=%ld pmlw=%.0f custom=%d attr=%d", (long)l.numberOfLines, (long)l.lineBreakMode, l.preferredMaxLayoutWidth, WCGQuoteLabelCustomDraw([x class]), l.attributedText.length > 0];
        }
        if (WCGQuoteIsYY(x)) [ms appendString:@" yy=1"];
        if (x.layer.contents) [ms appendString:@" contents=1"];
        if (x.clipsToBounds) [ms appendString:@" clips=1"];
        NSString *t = WCGQuoteShortText(x);
        if (t) [ms appendFormat:@" \"%@\"", t];
        if (d < 5) for (UIView *c in [x.subviews reverseObjectEnumerator]) [st addObject:@[c, @(d + 1)]];
    }
    [ms appendString:@"\n  ivars:"];
    int iv = 0;
    for (Class c = [refer class]; c && c != [UIView class] && iv < 24; c = class_getSuperclass(c)) {
        unsigned int cnt = 0;
        Ivar *list = class_copyIvarList(c, &cnt);
        for (unsigned int i = 0; i < cnt && iv < 24; i++) {
            const char *nm = ivar_getName(list[i]), *ty = ivar_getTypeEncoding(list[i]);
            if (!nm || !ty || ty[0] != '@') continue;
            id v = nil;
            @try { v = object_getIvar(refer, list[i]); } @catch (__unused NSException *e) { v = nil; }
            [ms appendFormat:@" %s=%@", nm, v ? NSStringFromClass([v class]) : @"nil"];
            iv++;
        }
        if (list) free(list);
    }
    WCGDiagLog(ms);
}
// 一个计划项：视图、原 frame、新 frame、文字种类（nil = 不是文字视图）
// 引用块里看得见的缩略图：ivar _thumbImageView（设备 dump 证实有这个 ivar），在引用块里、祖先链都没藏、≥ 8×8
static UIView *WCGQuoteThumbOf(UIView *refer) {
    Ivar iv = class_getInstanceVariable([refer class], "_thumbImageView");
    const char *t = iv ? ivar_getTypeEncoding(iv) : NULL;
    if (!t || t[0] != '@') return nil;
    id v = nil;
    @try { v = object_getIvar(refer, iv); } @catch (__unused NSException *e) { v = nil; }
    if (![v isKindOfClass:[UIView class]]) return nil;
    UIView *x = v;
    if (x == refer || ![x isDescendantOfView:refer] || x.bounds.size.width < 8 || x.bounds.size.height < 8) return nil;
    for (UIView *p = x; p && p != refer; p = p.superview) if (p.hidden || p.alpha < 0.01) return nil;
    return x;
}
// 缩略图在引用块坐标里的原 frame（收过的按记下的原 frame 算；容器只改宽、不改原点）
static CGRect WCGQuoteThumbBase(UIView *refer, UIView *thumb, NSMapTable *m) {
    if (!thumb || !thumb.superview) return CGRectNull;
    NSArray *st = [m objectForKey:thumb];
    CGRect f = (st.count >= 2 && WCGRectNear2(thumb.frame, [st[1] CGRectValue])) ? [st[0] CGRectValue] : thumb.frame;
    return [thumb.superview convertRect:f toView:refer];
}
// 缩略图收窄后的位置（保留原右边距 = 靠右）
static CGRect WCGQuoteThumbNew(CGRect base, CGFloat oldW, CGFloat newW) {
    if (CGRectIsNull(base)) return CGRectNull;
    CGRect r = base;
    if (CGRectGetMaxX(base) > newW + 0.5) r.origin.x = newW - MAX(0, oldW - CGRectGetMaxX(base)) - base.size.width;
    return r;
}
// 主文字：ivar _richTextView（设备 dump 证实）→ 3 层内第一个看得见的文字视图
static UIView *WCGQuoteMainText(UIView *refer) {
    Ivar iv = class_getInstanceVariable([refer class], "_richTextView");
    const char *t = iv ? ivar_getTypeEncoding(iv) : NULL;
    if (t && t[0] == '@') {
        id v = nil;
        @try { v = object_getIvar(refer, iv); } @catch (__unused NSException *e) { v = nil; }
        if ([v isKindOfClass:[UIView class]] && [(UIView *)v isDescendantOfView:refer] && !((UIView *)v).hidden && ((UIView *)v).bounds.size.width >= 10) return v;
    }
    NSMutableArray *q = [NSMutableArray array];
    for (UIView *c in refer.subviews) [q addObject:@[c, @1]];
    NSUInteger i = 0;
    while (i < q.count && i < 60) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.hidden || x.alpha < 0.01 || x.tag == kWCGTagQuoteGlass) continue;
        if ((WCGQuoteIsTextish(x) || WCGQuoteIsYY(x)) && x.bounds.size.width >= 10 && ([x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UITextView class]] || WCGQuoteIsYY(x))) return x;
        if (d < 3) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    return nil;
}
// 内容本来就放得下（短引用）：主文字自然宽 ≤ 现宽 + 1
static BOOL WCGQuoteContentFits(UIView *refer, CGFloat *natW) {
    UIView *t = WCGQuoteMainText(refer);
    if (!t) return NO;
    CGSize s = CGSizeZero;
    // 不用 CGFLOAT_MAX：自定义排版的类可能拿它做整数运算
    @try { s = [t sizeThatFits:CGSizeMake(10000, MAX(t.bounds.size.height, 1))]; } @catch (__unused NSException *e) { return NO; }
    if (natW) *natW = s.width;
    return s.width > 1 && s.width < 10000 && s.width <= t.bounds.size.width + 1;
}
// 计划项：@[视图, 原 frame, 新 frame, 文字种类 | NSNull]
// thumbNew = 缩略图收窄后（引用块坐标），没有 = CGRectNull；文字和它竖直重叠时右边 ≤ 缩略图左边 − 8，< 40pt → 不收（why=…:thumbText<40）
static BOOL WCGQuotePlan(UIView *refer, UIView *host, CGFloat oldW, CGFloat newW, NSMapTable *m, int depth, CGRect thumbNew, UIView *thumb, NSMutableArray *plan, NSString **why) {
    CGPoint ho = host == refer ? CGPointZero : [host convertPoint:CGPointZero toView:refer];
    for (UIView *x in host.subviews) {
        if (x.tag == kWCGTagQuoteGlass) continue;
        CGRect cur = x.frame;
        NSArray *st = [m objectForKey:x];
        CGRect base = (st.count >= 2 && WCGRectNear2(cur, [st[1] CGRectValue])) ? [st[0] CGRectValue] : cur;
        if (x.hidden || x.alpha < 0.01 || base.size.width < 1 || base.size.height < 1) continue;
        BOOL over = CGRectGetMaxX(base) > newW + 0.5;
        BOOL isThumb = thumb && (x == thumb || [thumb isDescendantOfView:x]);
        BOOL textish = !isThumb && (WCGQuoteIsTextish(x) || WCGQuoteIsYY(x));
        if (textish && ![x isKindOfClass:[UITextView class]] && x.subviews.count && !WCGQuoteIsYY(x) && ![x isKindOfClass:[UILabel class]] && WCGQuoteHasTextDesc(x, depth + 1)) textish = NO;   // 类名带 Text 的容器：往里收
        BOOL container = !textish && x.subviews.count && WCGQuoteHasTextDesc(x, depth + 1);
        CGRect tb = CGRectOffset(base, ho.x, ho.y);
        CGFloat thumbLimit = CGFLOAT_MAX;   // 文字右边上限（引用块坐标）
        if (textish && !CGRectIsNull(thumbNew) && CGRectGetMinY(tb) < CGRectGetMaxY(thumbNew) - 0.5 && CGRectGetMaxY(tb) > CGRectGetMinY(thumbNew) + 0.5 && CGRectGetMinX(thumbNew) > CGRectGetMinX(tb))
            thumbLimit = CGRectGetMinX(thumbNew) - kWCGQuoteThumbGap;
        BOOL thumbHit = thumbLimit < CGFLOAT_MAX && CGRectGetMaxX(tb) > thumbLimit + 0.5;
        if (!over && !thumbHit) {
            // 没超出新宽，但有缩略图：容器里面的文字也要核对会不会被挪过来的缩略图压到
            if (container && !isThumb && !CGRectIsNull(thumbNew) && depth < 5 && !WCGQuotePlan(refer, x, base.size.width, base.size.width, m, depth + 1, thumbNew, thumb, plan, why)) return NO;
            continue;
        }
        CGFloat rin = MAX(0, oldW - CGRectGetMaxX(base));
        CGRect nf = base;
        if (textish) {
            NSString *kind = WCGQuoteTextKind(x, why);
            if (!kind) return NO;
            CGFloat w = over ? newW - rin - MAX(base.origin.x, 0) : base.size.width;
            if (thumbLimit < CGFLOAT_MAX) w = MIN(w, thumbLimit - CGRectGetMinX(tb));
            CGFloat minW = thumbLimit < CGFLOAT_MAX ? kWCGQuoteThumbTextMin : 16;
            if (w < minW) { if (why) *why = [NSString stringWithFormat:@"%@:%@", NSStringFromClass([x class]), thumbLimit < CGFLOAT_MAX ? @"thumbText<40" : @"tooNarrow"]; return NO; }
            nf.size.width = floor(w * 2) / 2;
            [plan addObject:@[x, [NSValue valueWithCGRect:base], [NSValue valueWithCGRect:nf], kind]];
        } else if (container && !isThumb) {
            nf.size.width = newW - rin - MAX(base.origin.x, 0);
            if (nf.size.width < 16) { if (why) *why = [NSString stringWithFormat:@"%@:containerNarrow", NSStringFromClass([x class])]; return NO; }
            [plan addObject:@[x, [NSValue valueWithCGRect:base], [NSValue valueWithCGRect:nf], [NSNull null]]];
            if (depth >= 5) { if (why) *why = @"tooDeep"; return NO; }
            if (!WCGQuotePlan(refer, x, base.size.width, nf.size.width, m, depth + 1, thumbNew, thumb, plan, why)) return NO;
        } else {
            if (!isThumb && base.origin.x <= 2 && base.size.width >= oldW - 2) nf.size.width = newW - MAX(base.origin.x, 0) - rin;   // 铺满的底
            else { nf.origin.x = newW - rin - base.size.width; if (nf.origin.x < 0) { if (why) *why = [NSString stringWithFormat:@"%@:noRoom", NSStringFromClass([x class])]; return NO; } }   // 缩略图等：靠右（保留原右边距）
            [plan addObject:@[x, [NSValue valueWithCGRect:base], [NSValue valueWithCGRect:nf], [NSNull null]]];
        }
    }
    return YES;
}
// rich：用 UILabel 公开 API 重新赋自己的内容（不碰私有方法）；返回赋了什么
static NSString *WCGQuoteLabelReassign(UILabel *l) {
    NSAttributedString *at = l.attributedText;
    if (at.length) { l.attributedText = [at copy]; return @"attr"; }
    NSString *tx = l.text;
    if (tx.length) { l.text = [tx copy]; return @"text"; }
    return @"none";
}
// 文字视图按新宽重排；saved 依次放原 lineBreakMode、原 preferredMaxLayoutWidth、原 numberOfLines（没有 = NSNull）；返回是否核对通过
static BOOL WCGQuoteTextRelayout(UIView *x, NSString *kind, NSMutableArray *saved) {
    CGFloat w = x.bounds.size.width;
    id lbm = [NSNull null], pm = [NSNull null], lines = [NSNull null];
    BOOL ok = NO;
    if ([kind isEqualToString:@"label"]) {
        UILabel *l = (UILabel *)x;
        lbm = @(l.lineBreakMode); pm = @(l.preferredMaxLayoutWidth);
        if (l.lineBreakMode != NSLineBreakByTruncatingTail) l.lineBreakMode = NSLineBreakByTruncatingTail;
        if (fabs(l.preferredMaxLayoutWidth - w) > 0.5) l.preferredMaxLayoutWidth = w;
        [l setNeedsLayout]; [l setNeedsDisplay];
        CGRect tr = [l textRectForBounds:l.bounds limitedToNumberOfLines:l.numberOfLines];
        ok = tr.size.width <= w + 0.5;
    } else if ([kind isEqualToString:@"rich"]) {
        UILabel *l = (UILabel *)x;
        lbm = @(l.lineBreakMode); pm = @(l.preferredMaxLayoutWidth); lines = @(l.numberOfLines);
        if (l.numberOfLines != 2) l.numberOfLines = 2;
        if (l.lineBreakMode != NSLineBreakByTruncatingTail) l.lineBreakMode = NSLineBreakByTruncatingTail;
        if (fabs(l.preferredMaxLayoutWidth - w) > 0.5) l.preferredMaxLayoutWidth = w;
        NSString *as = WCGQuoteLabelReassign(l);
        [l setNeedsLayout]; [l setNeedsDisplay];
        CGSize fit = [l sizeThatFits:CGSizeMake(w, 10000)];
        CGRect tr = [l textRectForBounds:l.bounds limitedToNumberOfLines:2];
        ok = fit.width <= w + 1 || tr.size.width <= w + 1;   // 收不进但自己会截断（textRect 在新宽里）也算过
        CGFloat lh = l.font.lineHeight;
        long ln = lh > 1 ? (long)ceil(fit.height / lh - 0.05) : 0;
        NSString *k = [NSString stringWithFormat:@"quote reflow side=%@ w=%.0f fit=%.0f lines=%ld ok=%d", gWCGQSide, w, fit.width, ln, ok];
        WCGDiagOnChange(k, [k stringByAppendingFormat:@" fitH=%.1f tr=%@ as=%@ cls=%@ h=%.1f", fit.height, NSStringFromCGRect(tr), as, NSStringFromClass([x class]), x.bounds.size.height]);
    } else if ([kind isEqualToString:@"textview"]) {
        [x setNeedsLayout]; [x setNeedsDisplay];
        ok = [x sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].width <= w + 0.5;
    } else if ([kind isEqualToString:@"yy"]) {
        SEL gs = NSSelectorFromString(@"preferredMaxLayoutWidth"), ss = NSSelectorFromString(@"setPreferredMaxLayoutWidth:");
        if (WCGQuoteGetterReturns(x, gs, 'd') && [x respondsToSelector:ss]) {
            pm = @(((CGFloat (*)(id, SEL))objc_msgSend)(x, gs));
            ((void (*)(id, SEL, CGFloat))objc_msgSend)(x, ss, w);
        }
        [x setNeedsLayout]; [x setNeedsDisplay];
        ok = [x sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].width <= w + 0.5;
    }
    [saved addObject:lbm]; [saved addObject:pm]; [saved addObject:lines];
    return ok;
}
static void WCGQuoteSubRestoreOne(UIView *x, NSArray *ss) {
    if (ss.count >= 2 && WCGRectNear2(x.frame, [ss[1] CGRectValue])) x.frame = [ss[0] CGRectValue];
    if (ss.count >= 4) {
        if ([x isKindOfClass:[UILabel class]] && [ss[2] isKindOfClass:[NSNumber class]]) ((UILabel *)x).lineBreakMode = (NSLineBreakMode)[ss[2] integerValue];
        if ([ss[3] isKindOfClass:[NSNumber class]]) {
            if ([x isKindOfClass:[UILabel class]]) ((UILabel *)x).preferredMaxLayoutWidth = [ss[3] doubleValue];
            else if ([x respondsToSelector:NSSelectorFromString(@"setPreferredMaxLayoutWidth:")]) ((void (*)(id, SEL, CGFloat))objc_msgSend)(x, NSSelectorFromString(@"setPreferredMaxLayoutWidth:"), [ss[3] doubleValue]);
        }
    }
    if (ss.count >= 5 && [ss[4] isKindOfClass:[NSNumber class]] && [x isKindOfClass:[UILabel class]]) {   // rich：换回行数，再赋一次内容按原宽排
        UILabel *l = (UILabel *)x;
        l.numberOfLines = [ss[4] integerValue];
        WCGQuoteLabelReassign(l);
        [l setNeedsLayout]; [l setNeedsDisplay];
    }
}
static void WCGQuoteSubRestoreAll(UIView *refer) {
    NSMapTable *m = objc_getAssociatedObject(refer, &kWCGQSSubKey);
    for (UIView *x in [[m keyEnumerator] allObjects]) WCGQuoteSubRestoreOne(x, [m objectForKey:x]);
    objc_setAssociatedObject(refer, &kWCGQSSubKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGQuoteShiftRestore(UIView *refer) {
    if (!refer) return;
    NSArray *st = objc_getAssociatedObject(refer, &kWCGQSStateKey);
    if (st.count >= 2 && WCGRectNear2(refer.frame, [st[1] CGRectValue])) refer.frame = [st[0] CGRectValue];
    WCGQuoteSubRestoreAll(refer);
    objc_setAssociatedObject(refer, &kWCGQSStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(refer, &kWCGQSResetCntKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// narrow：按计划改 frame + 文字重排；有一个核对没过就全部换回，返回 NO。outReset = 这次发现被改回、重新套的个数
static BOOL WCGQuoteNarrowApply(UIView *refer, CGFloat oldW, CGFloat newW, NSUInteger *outN, NSString **texts, NSString **why, NSUInteger *outReset, CGRect *outThumb) {
    NSMapTable *m = objc_getAssociatedObject(refer, &kWCGQSSubKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(refer, &kWCGQSSubKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    UIView *thumb = WCGQuoteThumbOf(refer);
    CGRect thumbNew = WCGQuoteThumbNew(WCGQuoteThumbBase(refer, thumb, m), oldW, newW);
    if (outThumb) *outThumb = thumbNew;
    NSMutableArray *plan = [NSMutableArray array];
    if (!WCGQuotePlan(refer, refer, oldW, newW, m, 0, thumbNew, thumb, plan, why)) return NO;
    NSMutableString *ts = [NSMutableString string];
    NSUInteger n = 0, reset = 0;
    BOOL ok = YES;
    for (NSArray *p in plan) {
        UIView *x = p[0];
        CGRect base = [p[1] CGRectValue], nf = [p[2] CGRectValue];
        id kind = p[3];
        NSArray *old = [m objectForKey:x];
        BOOL frameSame = WCGRectNear2(x.frame, nf);
        if (frameSame && old.count >= 5) { n++; continue; }   // 已经收过（文字也已重排过）
        if (old.count >= 5) reset++;
        if (!frameSame) x.frame = nf;
        NSMutableArray *saved = [NSMutableArray array];
        if ([kind isKindOfClass:[NSString class]]) {
            NSMutableArray *tmp = [NSMutableArray array];
            BOOL tok = WCGQuoteTextRelayout(x, kind, tmp);
            if (old.count >= 5) [saved addObjectsFromArray:@[old[2], old[3], old[4]]];   // 原值只记第一次
            else [saved addObjectsFromArray:tmp];
            [ts appendFormat:@"%@%@:%@:%d", ts.length ? @"," : @"", NSStringFromClass([x class]), kind, tok];
            if (!tok) { ok = NO; if (why && !*why) *why = [NSString stringWithFormat:@"%@:stillWide", NSStringFromClass([x class])]; }
        } else [saved addObjectsFromArray:@[[NSNull null], [NSNull null], [NSNull null]]];
        [m setObject:@[[NSValue valueWithCGRect:base], [NSValue valueWithCGRect:nf], saved[0], saved[1], saved[2]] forKey:x];
        n++;
    }
    if (!ok) { WCGQuoteSubRestoreAll(refer); return NO; }
    if (outN) *outN = n;
    if (texts) *texts = ts;
    if (outReset) *outReset = reset;
    return YES;
}
// 整块往外挪的余量（cell 坐标；镜像「气泡最远边」）
static CGFloat WCGQuoteMoveRoom(UIView *cell, UIView *refer, CGRect orig, BOOL isSender, CGFloat *outLimit) {
    CGRect bub = WCGMsgCellBubbleRect(cell);
    CGFloat cw = cell.bounds.size.width;
    CGRect oc = [refer.superview convertRect:orig toView:cell];
    CGFloat limit, room;
    if (!isSender) { limit = CGRectIsNull(bub) ? cw - 60 : cw - CGRectGetMinX(bub); room = limit - CGRectGetMaxX(oc); }
    else { limit = CGRectIsNull(bub) ? 60 : cw - CGRectGetMaxX(bub); room = CGRectGetMinX(oc) - limit; }
    if (outLimit) *outLimit = limit;
    return room;
}
static void WCGQuoteForceMove(UIView *refer, CGRect orig, NSString *why) {
    objc_setAssociatedObject(refer, &kWCGQSForceMoveKey, @[[NSValue valueWithCGRect:orig], why ?: @"-"], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static NSString *WCGQuoteForceMoveWhy(UIView *refer, CGRect orig) {
    NSArray *fm = objc_getAssociatedObject(refer, &kWCGQSForceMoveKey);
    return (fm.count >= 2 && WCGRectNear2([fm[0] CGRectValue], orig)) ? fm[1] : nil;
}
static char kWCGQSLastReferKey;   // cell 上：WCGWeakBox（上次处理过的引用块，换了 / 关掉时换回）
static void WCGQuoteShiftApply(UIView *cell, UIView *refer, BOOL on) {
    WCGWeakBox *lb = objc_getAssociatedObject(cell, &kWCGQSLastReferKey);
    if (lb.view && (lb.view != refer || !on)) { WCGQuoteShiftRestore(lb.view); lb.view = nil; }
    if (!on || !refer || !refer.superview) return;
    BOOL isSender = WCGMsgCellIsSender(cell);
    NSString *side = isSender ? @"R" : @"L";
    gWCGQSide = side;
    CGRect cur = refer.frame;
    NSArray *st = objc_getAssociatedObject(refer, &kWCGQSStateKey);
    BOOL applied = st.count >= 4 && WCGRectNear2(cur, [st[1] CGRectValue]);
    if (!lb) { lb = [WCGWeakBox new]; objc_setAssociatedObject(cell, &kWCGQSLastReferKey, lb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    lb.view = refer;
    if (applied) {
        if ([st[2] isEqualToString:@"narrow"]) {   // 核对子视图有没有被微信改回（改回了重新套；收不了 / 来回改 → 换回原样，这次就整块挪）
            CGRect orig = [st[0] CGRectValue];
            NSString *why = nil;
            NSUInteger reset = 0;
            BOOL ok = WCGQuoteNarrowApply(refer, orig.size.width, cur.size.width, NULL, NULL, &why, &reset, NULL);
            NSUInteger cnt = 0;
            if (ok && reset) {
                cnt = [objc_getAssociatedObject(refer, &kWCGQSResetCntKey) unsignedIntegerValue] + 1;
                objc_setAssociatedObject(refer, &kWCGQSResetCntKey, @(cnt), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            } else if (ok) objc_setAssociatedObject(refer, &kWCGQSResetCntKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!ok || cnt > 2) {
                WCGQuoteShiftRestore(refer);
                WCGQuoteForceMove(refer, orig, ok ? @"loop" : @"recheckFailed");
                if (ok) WCGDiagOnChange([NSString stringWithFormat:@"quote reflow loop side=%@ n=%lu", side, (unsigned long)cnt], nil);
                else WCGDiagOnChange([NSString stringWithFormat:@"quote shift recheck failed side=%@ why=%@", side, why ?: @"-"], nil);
                WCGQuoteShiftApply(cell, refer, YES);   // 这次就走整块挪（forceMove 已记，不会再进 narrow）
            }
        }
        return;
    }
    CGRect orig = cur;
    WCGQuoteSubRestoreAll(refer);
    // 1 秒内同一引用块重新算 > 6 次（微信和我们来回改 frame）→ 以后整块挪
    {
        NSArray *fr = objc_getAssociatedObject(refer, &kWCGQSFreshKey);
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        NSUInteger c = (fr.count >= 2 && now - [fr[0] doubleValue] < 1.0) ? [fr[1] unsignedIntegerValue] + 1 : 1;
        objc_setAssociatedObject(refer, &kWCGQSFreshKey, @[c == 1 ? @(now) : fr[0], @(c)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (c > 6 && !WCGQuoteForceMoveWhy(refer, orig)) {
            WCGQuoteForceMove(refer, orig, @"loop");
            WCGDiagOnChange([NSString stringWithFormat:@"quote reflow loop side=%@ n=%lu fresh=1", side, (unsigned long)c], nil);
        }
    }
    WCGQuoteInnerDump(refer, side);
    CGFloat d = MIN(kWCGQuoteInset, floor(orig.size.width - kWCGQuoteMinW));
    CGFloat limit = 0, room = WCGQuoteMoveRoom(cell, refer, orig, isSender, &limit);
    CGFloat natW = 0;
    BOOL fits = WCGQuoteContentFits(refer, &natW);
    UIView *thumb = WCGQuoteThumbOf(refer);
    CGRect set = orig, thumbNew = CGRectNull;
    NSString *mode = @"narrow", *why = WCGQuoteForceMoveWhy(refer, orig), *texts = nil, *wx = @"-";
    NSUInteger fixed = 0;
    if (why) mode = @"move";
    else if (d < 1) { mode = @"move"; why = @"narrow<80"; d = kWCGQuoteInset; }
    else if (fits && room >= d) { mode = @"move"; why = @"fits"; }
    else {
        set.size.width -= d;
        if (!isSender) set.origin.x += d;
        refer.frame = set;
        BOOL ok = WCGQuoteNarrowApply(refer, orig.size.width, set.size.width, &fixed, &texts, &why, NULL, &thumbNew);
        if (ok && !gWCGQInLayout) {
            // 微信自己的 layoutSubviews 会不会把子视图排回原宽：现在就让它排一次（防重入），改回了就重新套我们的
            gWCGQInLayout = YES;
            @try { [refer setNeedsLayout]; [refer layoutIfNeeded]; } @catch (__unused NSException *e) {}
            gWCGQInLayout = NO;
            NSUInteger reset = 0;
            NSString *w2 = nil;
            ok = WCGQuoteNarrowApply(refer, orig.size.width, set.size.width, &fixed, NULL, &w2, &reset, NULL);
            if (!ok) why = w2 ?: @"wxRelayout";
            wx = reset ? [NSString stringWithFormat:@"reapplied%lu", (unsigned long)reset] : @"kept";
            WCGDiagOnChange([NSString stringWithFormat:@"quote reflow wx side=%@ reset=%lu ok=%d", side, (unsigned long)reset, ok], nil);
        }
        if (!ok) { WCGQuoteSubRestoreAll(refer); refer.frame = orig; set = orig; mode = @"move"; }
    }
    CGFloat shift = 0;
    if ([mode isEqualToString:@"move"]) {
        // 整块挪：内容一个都不动；挪不够 D 时箭头竖线往外伸（WCGQuoteArrowApply）
        shift = floor(MIN(d, MAX(0, room)));
        set = orig;
        if (shift >= 1) { set.origin.x += isSender ? -shift : shift; refer.frame = set; }
        else mode = @"none";
        NSString *k = [NSString stringWithFormat:@"quote shift fallback side=%@ why=%@ shift=%.0f", side, why ?: @"-", shift];
        WCGDiagOnChange(k, [k stringByAppendingFormat:@" room=%.1f limit=%.1f d=%.0f nat=%.1f orig=%@ set=%@ refer=%@", room, limit, d, natW, NSStringFromCGRect(orig), NSStringFromCGRect(set), NSStringFromClass([refer class])]);
    }
    if (thumb) {
        UIView *mt = WCGQuoteMainText(refer);
        NSString *k = [NSString stringWithFormat:@"quote thumb side=%@ thumb=%@ text=%.0f mode=%@", side,
                       NSStringFromCGRect(CGRectIsNull(thumbNew) ? [thumb convertRect:thumb.bounds toView:refer] : thumbNew), mt ? mt.bounds.size.width : -1, mode];
        WCGDiagOnChange(k, [k stringByAppendingFormat:@" why=%@ textFrame=%@", why ?: @"-", mt ? NSStringFromCGRect([mt convertRect:mt.bounds toView:refer]) : @"-"]);
    }
    objc_setAssociatedObject(refer, &kWCGQSStateKey, @[[NSValue valueWithCGRect:orig], [NSValue valueWithCGRect:set], mode, @(d)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *k = [NSString stringWithFormat:@"quote shift side=%@ mode=%@ d=%.0f ok=1 fixed=%d", side, mode, [mode isEqualToString:@"narrow"] ? d : shift, fixed > 0];
    WCGDiagOnChange(k, [k stringByAppendingFormat:@" n=%lu texts=%@ fits=%d nat=%.1f wx=%@ orig=%@ set=%@ refer=%@", (unsigned long)fixed, texts.length ? texts : @"-", fits, natW, wx, NSStringFromCGRect(orig), NSStringFromCGRect(set), NSStringFromClass([refer class])]);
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
// 0.1-2r：几何全在 cell 坐标。起点 ys = 气泡竖直中线；拐进 y1 = 引用块竖直中线（缩 / 挪之后）；箭头尖正好在引用块新边上（对方 = 左边，自己 = 右边）。
//   「[」：气泡外边横出到竖线（边外 8pt，不进头像）→ 圆角拐下 → 横线进引用块，箭头两笔以横线为轴对称。
//   「回复」位置（设置「回复位置」kWCGKeyQuoteArrowLabelPos）：0 线中间 = 横线中间、竖直居中，横线在字两边断开各 3pt（─ 回复 →）；
//     1 箭头内侧 = 括号里面：竖线内侧 3pt、横线上方 2pt、在引用块外边，横线不断。放不下 → 不显示字（不再放到线上 / 下方）。
//   横线不够放字（引用块只挪了一点 / 没挪）→ 竖线往外伸到够（tip − 要的长度）；伸到头像那一列且头像和竖线竖直重叠 → 起点 ys 降到头像下面 3pt
//   （≤ 气泡底 − 6，横出那一段从头像下面过），不行就不伸、不显示字。自己的消息镜像。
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
    const NSInteger lpos = WCGQuoteArrowLabelPos();
    const CGFloat tail = [bvia isEqualToString:@"bg"] ? 5.5 : 0;   // 尖角（同 CardGlass / Bubble.xm 5.5pt），可见边在它里面
    const CGFloat dir = isSender ? -1 : 1;   // 从竖线往引用块的方向
    const CGFloat gap = 3, ahLen = 4;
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
        tip = CGRectGetMinX(quote);
    } else {
        edge = CGRectGetMaxX(bubble) - tail;
        x = MAX(edge, CGRectGetMaxX(quote)) + 8;
        if (!CGRectIsNull(avatar) && CGRectGetMinX(avatar) > edge && x > CGRectGetMinX(avatar) - 2) x = CGRectGetMinX(avatar) - 2;
        tip = CGRectGetMaxX(quote);
    }
    CGFloat ys = CGRectGetMidY(bubble), y1 = CGRectGetMidY(quote);
    // 竖线到箭头尖要多长才放得下字：线中间 = 拐角 3 + 字 + 两边断口 + 4 + 箭头；箭头内侧 = 3 + 字 + 箭头 + 1
    const CGFloat need = ls.width + 2 * gap + 4;
    const CGFloat req = lpos == 1 ? gap + ls.width + ahLen + 1 : 3 + need + ahLen;
    BOOL stub = NO;
    if ((tip - x) * dir < req) {
        CGFloat xo = tip - dir * req;
        BOOL inCell = isSender ? xo <= cw - 2 : xo >= 2;
        BOOL hitsAv = !CGRectIsNull(avatar) && CGRectGetMaxY(avatar) > ys && CGRectGetMinY(avatar) < y1 &&
                      (isSender ? xo > CGRectGetMinX(avatar) - 2 && CGRectGetMinX(avatar) > edge : xo < CGRectGetMaxX(avatar) + 2 && CGRectGetMaxX(avatar) < edge);
        if (inCell && !hitsAv) { x = xo; stub = YES; }
        else if (inCell) {
            CGFloat ysn = CGRectGetMaxY(avatar) + 3;
            if (ysn <= CGRectGetMaxY(bubble) - 6 && y1 - ysn >= 8) { ys = MAX(ys, ysn); x = xo; stub = YES; }
        }
    }
    CGFloat cr = MAX(0, MIN(3.0, MIN((y1 - ys) / 2.0, fabs(edge - x))));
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
    NSString *sig = [NSString stringWithFormat:@"q3|%@|%ld|%.1f,%.1f,%.1f,%.1f|%.1f,%.1f,%.1f,%.1f|%.1f,%.1f,%.1f,%.1f|%d|%@|%.1f|%.1f", side, (long)lpos,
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
    CGFloat ah = MIN(ahLen, fabs(tip - x) - cr);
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
    NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=1 label=%@ pos=%ld col=%@ refer=%@", side, labelVia ?: @"none", (long)lpos, colVia, rcls];
    WCGDiagOnChange(k, [k stringByAppendingFormat:@" bubble=%@(%@) quote=%@ avatar=%@ x=%.1f edge=%.1f tip=%.1f ys=%.1f y1=%.1f span=%.1f req=%.1f stub=%d lf=%@",
        NSStringFromCGRect(bubble), bvia, NSStringFromCGRect(quote), NSStringFromCGRect(avatar), x, edge, tip, ys, y1, span, req, stub, labelVia ? NSStringFromCGRect(lf) : @"-"]);
}
// ================= 入口（CommonMessageCellView layoutSubviews）=================
void WCGQuoteDecorApply(UIView *cell) {
    if (gWCGQInLayout) return;   // 0.1-2r：我们自己让引用块 layoutIfNeeded 期间不重入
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
    @try { WCGQuoteShiftApply(cell, refer, arrowOn); } @catch (__unused NSException *e) { gWCGQInLayout = NO; }   // 先缩 / 挪引用块，箭头 / 玻璃按最终尺寸
    if (arrowOn) { @try { WCGQuoteArrowApply(cell, refer); } @catch (__unused NSException *e) { WCGQuoteArrowHide(cell); } }
    if (glassOn) { @try { WCGQuoteGlassApply(cell, refer); } @catch (__unused NSException *e) {} }
    [CATransaction commit];
}
