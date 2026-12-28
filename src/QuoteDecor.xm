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
static NSInteger WCGQuoteArrowStyleRead(void) { return [[NSUserDefaults standardUserDefaults] integerForKey:kWCGKeyQuoteArrowStyle] == 1 ? 1 : 0; }
NSInteger WCGQuoteArrowStyle(void) { WCG_PREF_CACHED(NSInteger, WCGQuoteArrowStyleRead()); }   // 0.1-2z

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

// ================= 0.1-2t 第 2 项：引用块永远挪 36pt；挪了放不下 → 收窄 + 我们自己的字 =================
// 0.1-2s 放不下就不动 + 短箭头（IMG_2931：左边长引用没地方 → 箭头头顶进没挪的引用块）。现在：
//   • 永远整块往远离头像的方向挪 D = 36pt（kWCGQuoteInset）；挪完远边 ≤「对面边界」（镜像气泡最远边：对方 ≤ cell 宽 − 气泡左边，自己 ≥ cell 宽 − 气泡右边）
//     且在 cell 里 → **move**（只挪，内容不碰）；
//   • 否则 **narrow**：远边收到对面边界（且不出 cell），RichTextView（自己画字、不重排，见 0.1-2s 诊断 as=none）alpha 0，
//     同一位置加我们自己的 UILabel（tag 9497）：「displayname: content」，取自这条消息 CMessageWrap.m_nsContent 里的 <refermsg>
//     （快速定位一直靠它读 svrid，设备上证实有）；没有 <refermsg> 再扫 CMessageWrap 里含 refermsg 的 NSString 实例变量（一次性 `quote src dump`）。
//     非文字的被引用消息用微信样式的占位：[图片] [视频] [语音] [动画表情] [位置] [名片]，appmsg 按子类型 [文件]标题 / [链接]标题 / 标题。
//     字体 / 颜色从 RichTextView 抄（font / textColor 方法在就用，颜色再试 oTextColor（rich v2 dump 证实有），否则 14pt + secondaryLabelColor），2 行、尾部省略号。
//     缩略图（引用块里 16–60pt 宽的 UIImageView，不铺满）贴右边留原来的右边距，字宽 = 内宽 − 缩略图 − 8pt；
//   • 读不到被引用的字 / 收窄后字宽 < 30 → **none**：不挪、不收窄、不画箭头。
// 幂等：引用块上记 @{o 原 frame, s 设的 frame, m mode, k 消息键}；frame ≈ 设的且消息键（wrap 指针 + 本地 ID）一样 → 已处理（复用时就算 frame 碰巧一样也会重算）。
// 关掉箭头 / 换了引用块 / 微信重排：引用块 frame、RichTextView alpha、缩略图 frame 换回，我们的字拿掉。
// 诊断（变了才记）：`quote place side= mode=move|narrow|none …`、`quote own text ok= len= src= w=`、一次性 `quote src dump`。
static char kWCGQSStateKey;   // 引用块上：NSMutableDictionary
static const CGFloat kWCGQuoteInset = 36;
static BOOL WCGRectNear2(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.5 && fabs(a.origin.y - b.origin.y) < 0.5 && fabs(a.size.width - b.size.width) < 0.5 && fabs(a.size.height - b.size.height) < 0.5;
}
// 对面边界（cell 坐标）：对方消息 = 远边最大 x，自己的 = 远边最小 x
static CGFloat WCGQuoteFarLimit(UIView *cell, BOOL isSender) {
    CGRect bub = WCGMsgCellBubbleRect(cell);
    CGFloat cw = cell.bounds.size.width;
    if (!isSender) return MIN(CGRectIsNull(bub) ? cw - 60 : cw - CGRectGetMinX(bub), cw);
    return MAX(CGRectIsNull(bub) ? 60 : cw - CGRectGetMaxX(bub), 0);
}
static NSString *WCGQuoteUnescape(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || [s rangeOfString:@"&"].location == NSNotFound) return s;
    NSMutableString *m = [s mutableCopy];
    for (NSArray *e in @[@[@"&lt;", @"<"], @[@"&gt;", @">"], @[@"&quot;", @"\""], @[@"&apos;", @"'"], @[@"&#39;", @"'"], @[@"&#x20;", @" "], @[@"&#x0A;", @"\n"], @[@"&#10;", @"\n"], @[@"&#x0D;", @""], @[@"&#13;", @""]])
        [m replaceOccurrencesOfString:e[0] withString:e[1] options:0 range:NSMakeRange(0, m.length)];
    [m replaceOccurrencesOfString:@"&amp;" withString:@"&" options:0 range:NSMakeRange(0, m.length)];   // 最后换（&amp;lt; 不会变成 <）
    return m;
}
// 群消息内容前的「wxid:\n」
static NSString *WCGQuoteStripSender(NSString *s) {
    NSRange nl = [s rangeOfString:@"\n"];
    if (nl.location != NSNotFound && nl.location > 1 && nl.location < 64 && [s characterAtIndex:nl.location - 1] == ':') {
        NSString *head = [s substringToIndex:nl.location - 1];
        if ([head rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet]].location == NSNotFound && ([head hasPrefix:@"wxid_"] || [head rangeOfString:@"@"].location != NSNotFound || [head rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"] invertedSet]].location == NSNotFound))
            return [s substringFromIndex:nl.location + 1];
    }
    return s;
}
// 一次性：CMessageWrap 里含 refermsg 的 NSString 实例变量
static NSString *WCGQuoteSrcScan(id wrap, NSString **ivName) {
    static BOOL dumped = NO;
    NSMutableArray *names = [NSMutableArray array];
    NSString *found = nil;
    for (Class c = object_getClass(wrap); c && c != [NSObject class]; c = class_getSuperclass(c)) {
        unsigned n = 0;
        Ivar *ivs = class_copyIvarList(c, &n);
        for (unsigned i = 0; i < n; i++) {
            const char *t = ivar_getTypeEncoding(ivs[i]);
            if (!t || t[0] != '@') continue;
            id v = object_getIvar(wrap, ivs[i]);
            if (![v isKindOfClass:[NSString class]] || [(NSString *)v rangeOfString:@"refermsg"].location == NSNotFound) continue;
            NSString *nm = [NSString stringWithUTF8String:ivar_getName(ivs[i])];
            [names addObject:[NSString stringWithFormat:@"%@(%lu)", nm, (unsigned long)[(NSString *)v length]]];
            if (!found) { found = v; if (ivName) *ivName = nm; }
        }
        free(ivs);
    }
    if (!dumped) { dumped = YES; WCGDiagLog([NSString stringWithFormat:@"quote src dump cls=%@ ivars=%@", NSStringFromClass([wrap class]), names.count ? [names componentsJoinedByString:@","] : @"none"]); }
    return found;
}
// 被引用消息的显示文字「名字: 内容」；读不到 = nil
static NSString *WCGQuoteReferText(UIView *cell, NSString **src, NSString **key) {
    NSString *wsrc = nil;
    id wrap = nil;
    @try { wrap = WCGMsgCellWrapEx(cell, &wsrc); } @catch (__unused NSException *e) { wrap = nil; }
    if (!wrap) { if (src) *src = @"nowrap"; return nil; }
    unsigned int loc = 0;
    @try { if ([wrap respondsToSelector:@selector(m_uiMesLocalID)]) loc = [(CMessageWrap *)wrap m_uiMesLocalID]; } @catch (__unused NSException *e) {}
    if (key) *key = [NSString stringWithFormat:@"%p|%u", (__bridge void *)wrap, loc];
    NSString *content = nil, *via = @"m_nsContent";
    @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) { content = nil; }
    if (![content isKindOfClass:[NSString class]] || [content rangeOfString:@"<refermsg>"].location == NSNotFound) {
        NSString *iv = nil;
        @try { content = WCGQuoteSrcScan(wrap, &iv); } @catch (__unused NSException *e) { content = nil; }
        via = iv ? [@"ivar:" stringByAppendingString:iv] : @"none";
    }
    if (src) *src = [NSString stringWithFormat:@"%@.%@", wsrc ?: @"?", via];
    NSString *refer = content.length ? WCGXMLFirstTag(content, @"refermsg") : nil;
    if (!refer.length) return nil;
    NSString *dn = [WCGQuoteUnescape(WCGXMLFirstTag(refer, @"displayname")) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSInteger type = [WCGXMLFirstTag(refer, @"type") integerValue];
    NSString *ct = WCGQuoteUnescape(WCGXMLFirstTag(refer, @"content"));
    NSString *body = nil;
    switch (type) {
        case 1: body = ct.length ? WCGQuoteStripSender(ct) : nil; break;
        case 3: body = @"[图片]"; break;
        case 43: case 62: body = @"[视频]"; break;
        case 34: body = @"[语音]"; break;
        case 47: body = @"[动画表情]"; break;
        case 48: body = @"[位置]"; break;
        case 42: body = @"[名片]"; break;
        case 49: {
            NSString *x = ct.length ? WCGQuoteStripSender(ct) : nil;
            NSString *title = [WCGQuoteUnescape(WCGXMLFirstTag(x, @"title")) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            NSString *app = WCGXMLFirstTag(x, @"appmsg");
            NSInteger sub = [WCGXMLFirstTag(app ?: x, @"type") integerValue];
            NSString *pre = sub == 6 ? @"[文件]" : sub == 5 ? @"[链接]" : (sub == 33 || sub == 36) ? @"[小程序]" : sub == 19 ? @"[聊天记录]" : sub == 2000 ? @"[转账]" : nil;
            body = pre ? [pre stringByAppendingString:title ?: @""] : (title.length ? title : @"[链接]");
            break;
        }
        default: body = (ct.length && ![ct hasPrefix:@"<"]) ? WCGQuoteStripSender(ct) : nil; break;
    }
    if (!body.length) return nil;
    body = [[body componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "];
    return dn.length ? [NSString stringWithFormat:@"%@: %@", dn, body] : body;
}
static UIView *WCGQuoteRichOf(UIView *refer) {
    Ivar iv = class_getInstanceVariable(object_getClass(refer), "_richTextView");
    const char *t = iv ? ivar_getTypeEncoding(iv) : NULL;
    id v = (t && t[0] == '@') ? object_getIvar(refer, iv) : nil;
    if ([v isKindOfClass:[UIView class]] && [(UIView *)v isDescendantOfView:refer]) return v;
    NSMutableArray *q = [NSMutableArray arrayWithArray:refer.subviews];
    for (NSUInteger i = 0; i < q.count && i < 60; i++) {
        UIView *x = q[i];
        if (x.tag != kWCGTagQuoteOwnText && WCGClassNameHas([x class], @"RichText", 0)) return x;
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
// 缩略图：引用块里（2 层内）16–60pt 宽、不铺满的 UIImageView，取最外层那个
static UIView *WCGQuoteThumbOf(UIView *refer) {
    CGSize rz = refer.bounds.size;
    NSMutableArray *q = [NSMutableArray array];
    for (UIView *c in refer.subviews) [q addObject:@[c, @1]];
    for (NSUInteger i = 0; i < q.count && i < 60; i++) {
        UIView *x = q[i][0]; int d = [q[i][1] intValue];
        if (x.hidden || x.alpha < 0.01 || x.tag == kWCGTagQuoteGlass || x.tag == kWCGTagQuoteOwnText) continue;
        CGSize z = x.bounds.size;
        if ([x isKindOfClass:[UIImageView class]] && z.width >= 16 && z.width <= 60 && z.height >= 16 && z.width < rz.width - 2) return x;
        if (d < 2) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    return nil;
}
// 0.1-2u 第 2 项：统一引用样式（WCGlowQuoteUniform，默认关）+ 引用字号（10–14，默认 12）+ 引用最多行数（1 / 2，默认 2）。
//   字号 / 行数管我们自己的字（9497）：统一样式开着时每个引用块都用；关着时只有 narrow（收窄）的引用块用。
//   统一样式开着：每个读得到字的引用块（有 RichTextView、字宽 ≥ 30）都把 RichTextView alpha 0、换成我们的字（不管挪不挪 / 箭头开不开）；
//     读不到字 → 微信原样不碰。高度统一成微信一行引用块的高：这块自己是一行（RichTextView 高 < 24）→ 原高；
//     否则 = 这次运行里量到的一行引用块高（没缩略图、RichTextView 一行的那种），还没量到 = 原高 − RichTextView 高 + 17；有缩略图不低于缩略图 + 上下边距；
//     只往小改（不超原 frame、行高不动），顶边不动；铺满引用块的直接子视图（底色那层）高度跟着改、记着换回。字竖直居中。
//   行数：先按设置行数排（尾部省略号，CJK 按字换行、西文按词），排出来的高 > 块高 − 4 → 退成一行。
//   诊断（同样内容只记一次）：`quote uni fs= lines= h= w= ok= why=`。
static BOOL WCGQuoteUniformRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyQuoteUniform]; }
BOOL WCGQuoteUniformEnabled(void) { WCG_PREF_CACHED(BOOL, WCGQuoteUniformRead()); }
static CGFloat WCGQuoteFontSizeRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyQuoteFontSize];
    CGFloat f = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 12;
    if (isnan(f)) f = 12;
    return round(MIN(MAX(f, 10), 14));
}
CGFloat WCGQuoteFontSize(void) { WCG_PREF_CACHED(CGFloat, WCGQuoteFontSizeRead()); }
static NSInteger WCGQuoteMaxLinesRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyQuoteMaxLines];
    return ([v respondsToSelector:@selector(integerValue)] && [v integerValue] == 1) ? 1 : 2;
}
NSInteger WCGQuoteMaxLines(void) { WCG_PREF_CACHED(NSInteger, WCGQuoteMaxLinesRead()); }
static CGFloat gWCGQuoteOneLineH = 0;   // 这次运行量到的微信一行引用块高（没缩略图、RichTextView 一行）

static void WCGQuoteShiftRestore(UIView *refer) {
    if (!refer) return;
    NSMutableDictionary *st = objc_getAssociatedObject(refer, &kWCGQSStateKey);
    if (!st) return;
    if (st[@"s"] && WCGRectNear2(refer.frame, [st[@"s"] CGRectValue])) refer.frame = [st[@"o"] CGRectValue];
    UIView *rich = [(WCGWeakBox *)st[@"rich"] view];
    if (rich && st[@"ra"]) rich.alpha = [st[@"ra"] doubleValue];
    UIView *th = [(WCGWeakBox *)st[@"th"] view];
    if (th && st[@"tf"] && st[@"ts"] && WCGRectNear2(th.frame, [st[@"ts"] CGRectValue])) th.frame = [st[@"tf"] CGRectValue];
    for (NSArray *e in st[@"subs"] ?: @[]) {   // 0.1-2u：高度统一时跟着改的底色层
        UIView *x = [(WCGWeakBox *)e[0] view];
        if (x && WCGRectNear2(x.frame, [e[2] CGRectValue])) x.frame = [e[1] CGRectValue];
    }
    for (UIView *x in [refer.subviews copy]) if (x.tag == kWCGTagQuoteOwnText) [x removeFromSuperview];
    objc_setAssociatedObject(refer, &kWCGQSStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// 引用块现在的处理方式：@"move" / @"narrow" / @"none" / @"keep"（0.1-2u：箭头关、只统一样式）；没处理过 / 被微信改过 = nil
static NSString *WCGQuotePlaceMode(UIView *refer) {
    NSDictionary *st = refer ? objc_getAssociatedObject(refer, &kWCGQSStateKey) : nil;
    if (st[@"m"] && WCGRectNear2(refer.frame, [st[@"s"] CGRectValue])) return st[@"m"];
    return nil;
}
// 我们的字：每次布局都核对（微信自己的 layoutSubviews 可能在我们之后又排了一遍）——RichTextView alpha 0、缩略图贴右（统一时竖直居中）、
//   底色层高度、字宽 = 右边界 − lx、字号 / 行数按设置、竖直居中。返回字宽；行数写进 st[@"ln"]。
static CGFloat WCGQuoteLabelFix(UIView *refer, NSMutableDictionary *st) {
    UILabel *lb = nil;
    for (UIView *x in refer.subviews) if (x.tag == kWCGTagQuoteOwnText && [x isKindOfClass:[UILabel class]]) { lb = (UILabel *)x; break; }
    if (!lb) return 0;
    if (refer.subviews.lastObject != lb) [refer bringSubviewToFront:lb];
    UIView *rich = [(WCGWeakBox *)st[@"rich"] view];
    if (rich && rich.alpha > 0.001) rich.alpha = 0;
    CGFloat w = refer.bounds.size.width, h = refer.bounds.size.height;
    BOOL uni = [st[@"uni"] boolValue];
    for (NSArray *e in st[@"subs"] ?: @[]) {   // 0.1-2w：底色层被微信设回原 frame → 再改回我们的（高 / 宽）
        UIView *x = [(WCGWeakBox *)e[0] view];
        CGRect sf = [e[2] CGRectValue];
        if (x && !WCGRectNear2(x.frame, sf) && WCGRectNear2(x.frame, [e[1] CGRectValue])) x.frame = sf;
    }
    CGFloat lx = [st[@"lx"] doubleValue], pad = [st[@"rp"] doubleValue];
    CGFloat right = w - pad;
    UIView *th = [(WCGWeakBox *)st[@"th"] view];
    if (th && th.superview) {
        CGRect tf = [th.superview convertRect:th.frame toView:refer];
        CGFloat want = w - pad - tf.size.width;
        CGFloat wantY = uni ? round((h - tf.size.height) / 2.0) : tf.origin.y;
        if (fabs(tf.origin.x - want) > 0.5 || fabs(tf.origin.y - wantY) > 0.5) {
            CGRect nf = th.frame; nf.origin.x += want - tf.origin.x; nf.origin.y += wantY - tf.origin.y;
            th.frame = nf;
            st[@"ts"] = [NSValue valueWithCGRect:nf];
        }
        right = want - 8;
    }
    CGFloat lw = MAX(0, right - lx);
    CGFloat fs = WCGQuoteFontSize();
    if (fabs(lb.font.pointSize - fs) > 0.01) lb.font = [UIFont systemFontOfSize:fs];
    if (lb.lineBreakMode != NSLineBreakByTruncatingTail) lb.lineBreakMode = NSLineBreakByTruncatingTail;
    const CGFloat vpad = 2;
    NSInteger maxL = WCGQuoteMaxLines();
    lb.numberOfLines = maxL;
    CGFloat lh = ceil([lb sizeThatFits:CGSizeMake(lw, CGFLOAT_MAX)].height);
    if (maxL > 1 && lh > h - 2 * vpad + 0.5) {   // 两行放不下 → 一行
        lb.numberOfLines = 1;
        lh = ceil([lb sizeThatFits:CGSizeMake(lw, CGFLOAT_MAX)].height);
    }
    lh = MIN(lh, h);
    st[@"ln"] = @(lb.numberOfLines);
    WCGSetFrameIfNeeded(lb, CGRectMake(lx, round((h - lh) / 2.0), lw, lh));
    return lw;
}
static UILabel *WCGQuoteOwnLabelMake(UIView *rich, NSString *text) {
    UILabel *ol = [[UILabel alloc] init];
    ol.tag = kWCGTagQuoteOwnText;
    ol.userInteractionEnabled = NO;
    ol.numberOfLines = WCGQuoteMaxLines();
    ol.lineBreakMode = NSLineBreakByTruncatingTail;
    UIColor *col = nil;
    @try {
        for (NSString *sn in @[@"textColor", @"oTextColor"]) {
            SEL sel = NSSelectorFromString(sn);
            id c = [rich respondsToSelector:sel] ? ((id (*)(id, SEL))objc_msgSend)(rich, sel) : nil;
            if ([c isKindOfClass:[UIColor class]]) { col = c; break; }
        }
    } @catch (__unused NSException *e) {}
    ol.font = [UIFont systemFontOfSize:WCGQuoteFontSize()];   // 0.1-2u：字号按设置（不再抄 RichTextView 的字体）
    ol.textColor = col ?: [UIColor secondaryLabelColor];
    ol.text = text;
    return ol;
}
static char kWCGQSLastReferKey;   // cell 上：WCGWeakBox（上次处理过的引用块，换了 / 关掉时换回）
static void WCGQuoteShiftApply(UIView *cell, UIView *refer, BOOL arrowOn, BOOL uniOn) {
    BOOL on = arrowOn || uniOn;
    WCGWeakBox *lb = objc_getAssociatedObject(cell, &kWCGQSLastReferKey);
    if (lb.view && (lb.view != refer || !on)) { WCGQuoteShiftRestore(lb.view); lb.view = nil; }
    if (!on || !refer || !refer.superview) return;
    if (!lb) { lb = [WCGWeakBox new]; objc_setAssociatedObject(cell, &kWCGQSLastReferKey, lb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    lb.view = refer;
    NSString *src = nil, *key = nil;
    NSString *text = WCGQuoteReferText(cell, &src, &key);
    NSString *cfg = [NSString stringWithFormat:@"a%d|u%d|f%.0f|l%ld", arrowOn, uniOn, WCGQuoteFontSize(), (long)WCGQuoteMaxLines()];
    NSMutableDictionary *st = objc_getAssociatedObject(refer, &kWCGQSStateKey);
    if (st && WCGQuotePlaceMode(refer) && [st[@"k"] isEqual:key ?: @"-"] && [st[@"c"] isEqual:cfg]) {   // 已处理（frame 还是我们设的、同一条消息、设置没变）
        if (st[@"lx"]) WCGQuoteLabelFix(refer, st);
        return;
    }
    if (st) WCGQuoteShiftRestore(refer);   // 微信重排了 / 复用成别的消息 / 设置变了：先全部换回，按新的原 frame 重算
    BOOL isSender = WCGMsgCellIsSender(cell);
    NSString *side = isSender ? @"R" : @"L";
    CGRect orig = refer.frame, set = orig;
    const CGFloat d = kWCGQuoteInset;
    CGFloat limit = WCGQuoteFarLimit(cell, isSender);
    CGRect oc = [refer.superview convertRect:orig toView:cell];
    CGFloat cw = cell.bounds.size.width, ch = cell.bounds.size.height;
    BOOL inCellV = CGRectGetMinY(oc) >= -0.5 && CGRectGetMaxY(oc) <= ch + 0.5;
    CGRect moved = CGRectOffset(oc, isSender ? -d : d, 0);
    BOOL fits = isSender ? (CGRectGetMinX(moved) >= limit - 0.5 && CGRectGetMinX(moved) >= -0.5) : (CGRectGetMaxX(moved) <= limit + 0.5 && CGRectGetMaxX(moved) <= cw + 0.5);
    UIView *rich = WCGQuoteRichOf(refer);
    UIView *th = WCGQuoteThumbOf(refer);
    CGRect rf = rich ? [rich.superview convertRect:rich.frame toView:refer] : CGRectNull;
    CGRect tfr = th ? [th.superview convertRect:th.frame toView:refer] : CGRectNull;
    CGFloat ow = orig.size.width, oh = orig.size.height;
    CGFloat lx = rich ? CGRectGetMinX(rf) : 12;
    CGFloat rp = th ? MAX(4, ow - CGRectGetMaxX(tfr)) : lx;   // 右边距：有缩略图 = 它原来的右边距，没有 = 和左边距一样
    BOOL richOneLine = rich && rf.size.height > 6 && rf.size.height < 24;
    if (richOneLine && !th && oh >= 20 && oh <= 60) gWCGQuoteOneLineH = oh;   // 量微信一行引用块高
    NSString *mode = nil, *why = @"-";
    CGFloat textW = 0;
    st = [NSMutableDictionary dictionary];
    if (!arrowOn) mode = @"keep";
    else if (!inCellV) { mode = @"none"; why = @"outOfCellV"; }
    else if (fits) { mode = @"move"; set.origin.x += isSender ? -d : d; }
    else if (!text.length) { mode = @"none"; why = @"noText"; }
    else {
        // 收窄：靠头像那边挪 36，远边收到对面边界（不出 cell）
        CGRect nc = moved;
        if (isSender) { CGFloat minX = MAX(limit, 0); nc.size.width = CGRectGetMaxX(moved) - minX; nc.origin.x = minX; }
        else { CGFloat maxX = MIN(limit, cw); nc.size.width = maxX - CGRectGetMinX(moved); }
        textW = nc.size.width - rp - (th ? tfr.size.width + 8 : 0) - lx;
        if (!rich || nc.size.width < 40 || textW < 30) { mode = @"none"; why = !rich ? @"noRich" : @"tooNarrow"; }
        else { mode = @"narrow"; set = [cell convertRect:nc toView:refer.superview]; }
    }
    // 要不要我们自己的字：narrow 一定要；统一样式开着时每个读得到字的都要（none 的 outOfCellV 除外：引用块不全在 cell 里，不碰）
    BOOL narrow = [mode isEqualToString:@"narrow"];
    BOOL wantLabel = narrow || (uniOn && ![why isEqualToString:@"outOfCellV"]);
    NSString *uwhy = @"-";
    if (wantLabel && !narrow) {
        textW = set.size.width - rp - (th ? tfr.size.width + 8 : 0) - lx;
        if (!text.length) { wantLabel = NO; uwhy = @"noText"; }
        else if (!rich) { wantLabel = NO; uwhy = @"noRich"; }
        else if (textW < 30) { wantLabel = NO; uwhy = @"tooNarrow"; }
    }
    BOOL uniH = NO;
    CGFloat target = oh;
    if (wantLabel && uniOn) {   // 高度统一成微信一行引用块的高（只往小改，顶边不动）
        CGFloat one = richOneLine ? oh : (gWCGQuoteOneLineH > 0 ? gWCGQuoteOneLineH : MAX(24, oh - (rich ? rf.size.height : 0) + 17));
        if (th) one = MAX(one, tfr.size.height + 2 * MAX(4, CGRectGetMinY(tfr)));
        target = MIN(oh, round(one));
        if (target < oh - 0.5) { set.size.height = target; uniH = YES; }
    }
    // 0.1-2w 第 3 项（IMG_2951：引用块比字宽，右边空一截）：用我们的字时，引用块宽 = 左边距 + 字量出来的宽 + 右边距（右边距 = 左边距；
    //   有缩略图再加 8 + 缩略图宽），只往窄改（不超过现在的宽 = 可用宽）；靠头像那边不动（自己的消息右边不动、对方的左边不动）。
    BOOL fitW = NO;
    CGFloat fitTo = set.size.width;
    if (wantLabel && text.length) {
        UIFont *ff = [UIFont systemFontOfSize:WCGQuoteFontSize()];
        CGFloat tw = ceil([text sizeWithAttributes:@{NSFontAttributeName: ff}].width);
        CGFloat need = lx + tw + (th ? 8 + tfr.size.width : 0) + lx;
        if (need < set.size.width - 0.5) {
            fitTo = MAX(round(need), 40);
            if (fitTo < set.size.width - 0.5) {
                if (isSender) set.origin.x += set.size.width - fitTo;
                set.size.width = fitTo;
                fitW = YES;
            }
        }
        rp = lx;   // 左右边距一样
    }
    if (![mode isEqualToString:@"keep"] || uniH || fitW) refer.frame = set;
    if (wantLabel) {
        if (uniH || fitW) {   // 铺满引用块的直接子视图（底色层）跟着改高 / 改宽
            NSMutableArray *subs = [NSMutableArray array];
            for (UIView *x in refer.subviews) {
                if (x == rich || x == th || (th && [th isDescendantOfView:x]) || (rich && [rich isDescendantOfView:x]) || x.tag == kWCGTagQuoteGlass || x.tag == kWCGTagQuoteOwnText) continue;
                CGRect f = x.frame;
                BOOL hMatch = uniH && fabs(f.origin.y) <= 0.5 && fabs(f.size.height - oh) <= 0.5;
                BOOL wMatch = fitW && fabs(f.origin.x) <= 0.5 && fabs(f.size.width - ow) <= 0.5;
                if (!hMatch && !wMatch) continue;
                CGRect nf = f;
                if (hMatch) nf.size.height = target;
                if (wMatch) nf.size.width = fitTo;
                WCGWeakBox *b = [WCGWeakBox new]; b.view = x;
                [subs addObject:@[b, [NSValue valueWithCGRect:f], [NSValue valueWithCGRect:nf]]];
                x.frame = nf;
            }
            st[@"subs"] = subs;
        }
        [refer addSubview:WCGQuoteOwnLabelMake(rich, text)];
        st[@"rich"] = [WCGWeakBox new]; [(WCGWeakBox *)st[@"rich"] setView:rich];
        st[@"ra"] = @(rich.alpha);
        rich.alpha = 0;
        if (th) {
            st[@"th"] = [WCGWeakBox new]; [(WCGWeakBox *)st[@"th"] setView:th];
            st[@"tf"] = [NSValue valueWithCGRect:th.frame];
            st[@"ts"] = [NSValue valueWithCGRect:th.frame];
        }
        st[@"lx"] = @(lx); st[@"rp"] = @(rp); st[@"uni"] = @(uniOn);
        textW = WCGQuoteLabelFix(refer, st);
        __weak UIView *wr = refer;
        dispatch_async(dispatch_get_main_queue(), ^{   // 微信排完引用块里面以后再核对一次缩略图 / 字
            UIView *r = wr;
            NSMutableDictionary *s2 = r ? objc_getAssociatedObject(r, &kWCGQSStateKey) : nil;
            if (s2 && s2[@"lx"] && WCGRectNear2(r.frame, [s2[@"s"] CGRectValue])) { @try { WCGQuoteLabelFix(r, s2); } @catch (__unused NSException *e) {} }
        });
    }
    if (arrowOn && (narrow || [why isEqualToString:@"noRich"] || [why isEqualToString:@"tooNarrow"]))
        WCGDiagOnChange([NSString stringWithFormat:@"quote own text ok=%d src=%@ why=%@", narrow, src ?: @"-", why],
                        [NSString stringWithFormat:@"quote own text ok=%d len=%lu src=%@ w=%.1f thumb=%d rich=%@ why=%@", narrow, (unsigned long)text.length, src ?: @"-", textW, th != nil, rich ? NSStringFromClass([rich class]) : @"-", why]);
    if (arrowOn && [mode isEqualToString:@"none"] && !text.length && !fits && inCellV)
        WCGDiagOnChange([NSString stringWithFormat:@"quote own text ok=0 src=%@ why=noText", src ?: @"-"], [NSString stringWithFormat:@"quote own text ok=0 len=0 src=%@ w=0 why=noText", src ?: @"-"]);
    if (uniOn) {
        NSInteger ln = wantLabel ? [st[@"ln"] integerValue] : 0;
        WCGDiagOnChange([NSString stringWithFormat:@"quote uni fs=%.0f lines=%ld ok=%d why=%@ hcut=%d fitW=%d", WCGQuoteFontSize(), (long)ln, wantLabel, uwhy, uniH, fitW],
                        [NSString stringWithFormat:@"quote uni fs=%.0f lines=%ld h=%.1f w=%.1f ok=%d why=%@ orig=%.1f one=%.1f thumb=%d mode=%@ src=%@ fitW=%d %.0f->%.0f", WCGQuoteFontSize(), (long)ln, refer.bounds.size.height, textW, wantLabel, uwhy, oh, gWCGQuoteOneLineH, th != nil, mode, src ?: @"-", fitW, ow, refer.bounds.size.width]);
    }
    st[@"o"] = [NSValue valueWithCGRect:orig]; st[@"s"] = [NSValue valueWithCGRect:refer.frame]; st[@"m"] = mode; st[@"k"] = key ?: @"-"; st[@"c"] = cfg;
    objc_setAssociatedObject(refer, &kWCGQSStateKey, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (arrowOn) {
        NSString *k = [NSString stringWithFormat:@"quote place side=%@ mode=%@ why=%@", side, mode, why];
        WCGDiagOnChange(k, [NSString stringWithFormat:@"quote place side=%@ mode=%@ why=%@ d=%.0f orig=%@ set=%@ limit=%.1f inCellV=%d refer=%@", side, mode, why, [mode isEqualToString:@"none"] ? 0 : d,
            NSStringFromCGRect(orig), NSStringFromCGRect(refer.frame), limit, inCellV, NSStringFromClass([refer class])]);
    }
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
// 0.1-2u 第 1 项：引用块文字颜色（0.1-2s 原样）：3 层内第一个有字的 UILabel / UITextView；没有 = secondaryLabelColor（设备上 RichTextView 不是这两类 → col=fallback）。
//   我们自己的字（tag 9497）跳过，颜色和 0.1-2s 一样，不跟着我们的字变。
static UIColor *WCGQuoteTextColor(UIView *refer, NSString **via) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[refer, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag == kWCGTagQuoteOwnText) continue;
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
//   0.1-2t：引用块 move / narrow 才画；none 不画；竖线到引用块边的空隙 < 14pt 不画。直角「[」、1pt（按像素取整）、圆线头、tertiaryLabelColor、开口「›」两笔各 ~5pt。
//   0.1-2s 起竖线不再往外伸、不再降到头像下面。自己的消息镜像。
//   0.1-2u 第 1 项：线宽 / 颜色 / 「回复」字体字重颜色换回 0.1-2s：线宽 1.2pt（不按像素取整）、颜色 = WCGQuoteTextColor（引用块文字色，拿不到 secondaryLabelColor）、
//     「回复」9pt Medium 同色；几何照 0.1-2t（直角「[」、开口「›」、尖停引用块前 4pt、空隙 < 14pt 不画）。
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
    if (![pmode isEqualToString:@"move"] && ![pmode isEqualToString:@"narrow"]) {   // 0.1-2t：没挪（none：读不到字 / 太窄）→ 不画箭头（不再画短箭头 stub）
        WCGQuoteArrowHide(cell);
        NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=0 why=nomove place=%@ refer=%@", side, pmode, rcls];
        WCGDiagOnChange(k, nil);
        return;
    }
    const NSInteger lpos = WCGQuoteArrowLabelPos();
    const NSInteger astyle = WCGQuoteArrowStyle();   // 0.1-2z 第 3 项：1 = 仅文字（几何 / 「回复」位置照算，只是不画线和箭头）
    const CGFloat tail = [bvia isEqualToString:@"bg"] ? 5.5 : 0;   // 尖角（同 CardGlass / Bubble.xm 5.5pt），可见边在它里面
    const CGFloat dir = isSender ? -1 : 1;   // 从竖线往引用块的方向
    const CGFloat gap = 3, ahArm = 5, tipGap = 4;   // 0.1-2t：开口「›」两笔各 ~5pt；尖停在引用块边前 4pt
    const CGFloat ahLen = round(ahArm * M_SQRT1_2 * 2) / 2;   // 箭头两笔 45°：横向长度
    CGFloat scale = cell.window.screen.scale ?: [UIScreen mainScreen].scale;
    if (scale < 1) scale = 1;
    const CGFloat lw = 1.2;   // 0.1-2u：换回 0.1-2s 的 1.2pt
    CGFloat (^px)(CGFloat) = ^CGFloat(CGFloat v) {   // 线中心对齐像素（线宽奇数像素 → 落在像素中间）
        long n = lround(lw * scale);
        return (n % 2) ? (floor(v * scale) + 0.5) / scale : round(v * scale) / scale;
    };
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
        sl.lineWidth = lw;
        sl.lineCap = kCALineCapRound;
        sl.lineJoin = kCALineJoinMiter;   // 0.1-2t：直角「[」，不要圆角（用户否了弧线）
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
    x = px(x); edge = px(edge); tip = px(tip);
    CGFloat ys = px(CGRectGetMidY(bubble)), y1 = px(CGRectGetMidY(quote));
    // 0.1-2s：竖线不再往外伸 / 不再降到头像下面：只用现有空隙。线中间要的长度 = 字 + 两边断口 + 4
    const CGFloat need = ls.width + 2 * gap + 4;
    const CGFloat cr = 0;   // 0.1-2t：直角
    CGFloat s0 = x;                     // 横线起点
    CGFloat s1 = tip - dir * ahLen;     // 箭头根
    CGFloat span = (s1 - s0) * dir;
    CGFloat avail = ((isSender ? CGRectGetMaxX(quote) : CGRectGetMinX(quote)) - x) * dir;   // 竖线到引用块边的空隙
    if (avail < 14) {   // 0.1-2t：空隙 < 14pt 不画（不画短箭头）
        WCGQuoteArrowHide(cell);
        NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=0 why=gap place=%@ refer=%@", side, pmode, rcls];
        WCGDiagOnChange(k, [k stringByAppendingFormat:@" gap=%.1f x=%.1f quote=%@", avail, x, NSStringFromCGRect(quote)]);
        return;
    }
    if (y1 - ys < 8 || x < 1 || x > cw - 1 || (tip - x) * dir < 3 || (edge - x) * dir < 1) {
        WCGQuoteArrowHide(cell);
        NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=0 why=noroom refer=%@", side, rcls];
        WCGDiagOnChange(k, [k stringByAppendingFormat:@" bubble=%@ quote=%@ x=%.1f tip=%.1f ys=%.1f y1=%.1f", NSStringFromCGRect(bubble), NSStringFromCGRect(quote), x, tip, ys, y1]);
        return;
    }
    NSString *colVia = nil;
    UIColor *col = WCGQuoteTextColor(refer, &colVia);   // 0.1-2u：换回 0.1-2s（引用块文字色 / secondaryLabelColor），线和「回复」同色
    BOOL dark = cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIColor *rc = [col resolvedColorWithTraitCollection:cell.traitCollection];
    WCGSetFrameIfNeeded(cont, cell.bounds);
    if (cont.hidden) cont.hidden = NO;
    {   // 只在最上面是微信自己的视图时才提到最上（和「已撤回」标签 / 消息时间互相不抢）
        NSInteger lt = cell.subviews.lastObject.tag;
        if (lt != kWCGTagQuoteArrow && lt != kWCGTagMsgTime && lt != kWCGAntiRecallLabelTag) [cell bringSubviewToFront:cont];
    }
    NSString *sig = [NSString stringWithFormat:@"q7|%ld|%@|%@|%ld|%.1f,%.1f,%.1f,%.1f|%.1f,%.1f,%.1f,%.1f|%.1f,%.1f,%.1f,%.1f|%d|%@|%.1f|%.1f", (long)astyle, side, pmode, (long)lpos,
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
    [p addLineToPoint:CGPointMake(x, ys)];
    [p addLineToPoint:CGPointMake(x, y1)];   // 0.1-2t：直角拐，没有弧
    if ([labelVia isEqualToString:@"inline"]) {
        [p addLineToPoint:CGPointMake(nearX - dir * gap, y1)];
        [p moveToPoint:CGPointMake(farX + dir * gap, y1)];
    }
    [p addLineToPoint:CGPointMake(tip, y1)];
    // 0.1-2t：开口「›」：两笔 1pt、各 ~5pt、45°，尖在 (tip, y1)；单独两段（不连成填充三角）
    [p moveToPoint:CGPointMake(tip - dir * ahLen, y1 - ahLen)];
    [p addLineToPoint:CGPointMake(tip, y1)];
    [p moveToPoint:CGPointMake(tip - dir * ahLen, y1 + ahLen)];
    [p addLineToPoint:CGPointMake(tip, y1)];
    sl.frame = cont.bounds;
    if (fabs(sl.lineWidth - lw) > 0.001) sl.lineWidth = lw;
    sl.lineJoin = kCALineJoinMiter;
    sl.path = p.CGPath;
    sl.strokeColor = rc.CGColor;
    sl.hidden = astyle == 1;   // 0.1-2z：仅文字 = 线和箭头不画
    lb.textColor = col;
    if (labelVia) { lb.hidden = NO; WCGSetFrameIfNeeded(lb, lf); } else lb.hidden = YES;
    CGRect ar = astyle == 1 ? CGRectNull : CGRectInset(CGPathGetBoundingBox(p.CGPath), -1, -1);
    if (labelVia) ar = CGRectUnion(ar, lf);
    objc_setAssociatedObject(cont, &kWCGQARectKey, [NSValue valueWithCGRect:ar], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *k = [NSString stringWithFormat:@"quote arrow side=%@ ok=1 place=%@ label=%@ pos=%ld style=%ld col=%@ refer=%@", side, pmode, labelVia ?: @"none", (long)lpos, (long)astyle, colVia, rcls];
    WCGDiagOnChange(k, [k stringByAppendingFormat:@" bubble=%@(%@) quote=%@ avatar=%@ x=%.1f edge=%.1f tip=%.1f ys=%.1f y1=%.1f span=%.1f need=%.1f gap=%.1f lf=%@",
        NSStringFromCGRect(bubble), bvia, NSStringFromCGRect(quote), NSStringFromCGRect(avatar), x, edge, tip, ys, y1, span, need, avail, labelVia ? NSStringFromCGRect(lf) : @"-"]);
}
// ================= 0.1-2w 第 4 项：引用块里的缩略图圆角 + 去掉多余的框（IMG_2952）=================
// 引用了图片的引用块：缩略图（WCGQuoteThumbOf，引用块 2 层内 16–60pt 宽的 UIImageView）是直角，外面还有一圈框。
//   统一引用样式（75）或引用液态玻璃（70）开着时：缩略图 cornerRadius = 和引用块圆角同心（引用块圆角 = min(气泡圆角, 块高 / 2)，
//   减去缩略图到块边的距离，至少 4、最多缩略图边长一半），masksToBounds；它的直接子视图（里面的图）同样圆角；
//   缩略图本身和它到引用块之间的紧包祖先（每边最多比缩略图大 6pt）上的 borderWidth → 0、看得见的底色 → 透明（这就是「多余的框」的可能来源，
//   都是公开 CALayer / UIView 属性，原值记着，开关关掉 / 换消息换回）。（0.1-3a：一次性视图树 `quote thumb dump` 已删。）诊断 `quote thumb r= border= bg= sub= cls=`（变了才记）。
static char kWCGQTStateKey;   // 引用块上：@{th: WCGWeakBox, views: @[@[WCGWeakBox, cr, mtb, bw, bg]]}
static void WCGQuoteThumbRestore(UIView *refer) {
    NSDictionary *st = refer ? objc_getAssociatedObject(refer, &kWCGQTStateKey) : nil;
    if (!st) return;
    for (NSArray *e in st[@"views"]) {
        UIView *x = [(WCGWeakBox *)e[0] view];
        if (!x) continue;
        x.layer.cornerRadius = [e[1] doubleValue];
        x.layer.masksToBounds = [e[2] boolValue];
        x.layer.borderWidth = [e[3] doubleValue];
        if (e.count > 4) x.backgroundColor = [e[4] isKindOfClass:[UIColor class]] ? e[4] : nil;
    }
    objc_setAssociatedObject(refer, &kWCGQTStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGQuoteThumbStyle(UIView *cell, UIView *refer, BOOL on) {
    static char kLastKey;
    WCGWeakBox *last = objc_getAssociatedObject(cell, &kLastKey);
    if (last.view && (last.view != refer || !on)) { WCGQuoteThumbRestore(last.view); last.view = nil; }
    if (!on || !refer) return;
    UIView *th = WCGQuoteThumbOf(refer);
    NSDictionary *st = objc_getAssociatedObject(refer, &kWCGQTStateKey);
    if (st && [(WCGWeakBox *)st[@"th"] view] != th) { WCGQuoteThumbRestore(refer); st = nil; }
    if (!th) return;
    if (!last) { last = [WCGWeakBox new]; objc_setAssociatedObject(cell, &kLastKey, last, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    last.view = refer;
    CGRect tf = [th convertRect:th.bounds toView:refer];
    CGSize rz = refer.bounds.size;
    CGFloat qr = MIN(WCGBubbleCornerRadius(), rz.height / 2.0);
    CGFloat inset = MAX(0, MIN(MIN(CGRectGetMinY(tf), rz.height - CGRectGetMaxY(tf)), rz.width - CGRectGetMaxX(tf)));
    CGFloat rad = MIN(MAX(4, qr - inset), MIN(tf.size.width, tf.size.height) / 2.0);
    NSMutableArray *views = st ? [st[@"views"] mutableCopy] : [NSMutableArray array];
    NSMapTable *known = [NSMapTable weakToStrongObjectsMapTable];
    for (NSArray *e in views) { UIView *x = [(WCGWeakBox *)e[0] view]; if (x) [known setObject:@YES forKey:x]; }
    NSUInteger nBorder = 0, nBg = 0, nSub = 0;
    void (^touch)(UIView *, BOOL, BOOL) = ^(UIView *x, BOOL round, BOOL strip) {
        if (![known objectForKey:x]) {
            WCGWeakBox *b = [WCGWeakBox new]; b.view = x;
            [views addObject:@[b, @(x.layer.cornerRadius), @(x.layer.masksToBounds), @(x.layer.borderWidth), x.backgroundColor ?: [NSNull null]]];
            [known setObject:@YES forKey:x];
        }
        if (round) {
            if (fabs(x.layer.cornerRadius - rad) > 0.01) x.layer.cornerRadius = rad;
            if (!x.layer.masksToBounds) x.layer.masksToBounds = YES;
            x.layer.cornerCurve = kCACornerCurveContinuous;
        }
        if (strip && x.layer.borderWidth > 0) x.layer.borderWidth = 0;
    };
    if (th.layer.borderWidth > 0) nBorder++;
    touch(th, YES, YES);
    for (UIView *c in th.subviews) {
        CGRect cf = c.frame;
        if (cf.size.width >= th.bounds.size.width - 4 && cf.size.height >= th.bounds.size.height - 4) { touch(c, YES, YES); nSub++; }
    }
    for (UIView *a = th.superview; a && a != refer; a = a.superview) {   // 紧包缩略图的祖先：框 / 底色
        CGRect af = [a convertRect:a.bounds toView:refer];
        if (af.size.width > tf.size.width + 12 || af.size.height > tf.size.height + 12) break;
        BOOL hadB = a.layer.borderWidth > 0, hadBg = WCGColorVisible(a.backgroundColor);
        touch(a, YES, YES);
        if (hadB) nBorder++;
        if (hadBg) { a.backgroundColor = [UIColor clearColor]; nBg++; }
    }
    objc_setAssociatedObject(refer, &kWCGQTStateKey, @{@"th": ({ WCGWeakBox *b = [WCGWeakBox new]; b.view = th; b; }), @"views": views}, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGDiagOnChange([NSString stringWithFormat:@"quote thumb r=%.0f border=%lu bg=%lu sub=%lu cls=%@", rad, (unsigned long)nBorder, (unsigned long)nBg, (unsigned long)nSub, NSStringFromClass([th class])],
                    [NSString stringWithFormat:@"quote thumb r=%.0f border=%lu bg=%lu sub=%lu cls=%@ thumb=%@ refer=%@ qr=%.0f", rad, (unsigned long)nBorder, (unsigned long)nBg, (unsigned long)nSub, NSStringFromClass([th class]), NSStringFromCGRect(tf), NSStringFromCGSize(rz), qr]);
}
// ================= 0.1-4 第 3 项：引用块圆角跟着尺寸走 =================
// 设备反馈：进聊天页第一次显示时引用块（MMInputMsgReferView，tag 70 / 75 / 50 的样式）圆角不对，滑出去再回来才对。
// 原因：圆角只在消息 cell 布局时按引用块「当时」的高算，之后微信再改引用块尺寸（首屏常见），cell 不一定再布局。
// 现在：第一次见到引用块时，在它的真实类上装 layoutSubviews / setFrame:（WCGHookOwnOrAdd，加上去的调原实现时每次现查父类），
//   每次尺寸变了 / 自己布局时重算 r = min(气泡圆角, 高 / 2)：引用块圆角开着（tag 50）→ 引用块 + 铺满它的子视图；
//   玻璃（9494）铺满 + 同一个 r；缩略图（0.1-2w 记过状态的）同心圆角按新尺寸重算。值一样不写。
// 诊断 `quote radius hook cls= how=`（一次）、`quote radius fix h= r=`（第一次真改了值时一次）。
static Class gWCGQRCls = Nil;
static IMP gWCGQROrig[2]; static BOOL gWCGQRAdd[2];   // 0 layoutSubviews 1 setFrame:
static IMP WCGQROrig(int i, SEL s) { return gWCGQRAdd[i] ? class_getMethodImplementation(class_getSuperclass(gWCGQRCls), s) : gWCGQROrig[i]; }
static BOOL WCGQRSet(CALayer *l, CGFloat r) {
    BOOL ch = NO;
    if (fabs(l.cornerRadius - r) > 0.01) { l.cornerRadius = r; ch = YES; }
    if (![l.cornerCurve isEqualToString:kCACornerCurveContinuous]) l.cornerCurve = kCACornerCurveContinuous;
    return ch;
}
static void WCGQuoteRadiusFix(UIView *refer) {
    BOOL roundOn = WCGQuoteRoundEnabled(), glassOn = WCGQuoteGlassEnabled(), uniOn = WCGQuoteUniformEnabled();
    if ((!roundOn && !glassOn && !uniOn) || !refer.window) return;
    CGSize rz = refer.bounds.size;
    if (rz.height < 4 || rz.width < 4) return;
    CGFloat qr = MIN(WCGBubbleCornerRadius(), rz.height / 2.0);
    NSUInteger n = 0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (roundOn) {
        if (WCGQRSet(refer.layer, qr)) n++;
        if (!refer.layer.masksToBounds) refer.layer.masksToBounds = YES;
    }
    for (UIView *sub in refer.subviews) {
        BOOL full = sub.bounds.size.width >= rz.width - 2 && sub.bounds.size.height >= rz.height - 2;
        if (sub.tag == kWCGTagQuoteGlass) {
            if (glassOn) {
                WCGSetFrameIfNeeded(sub, refer.bounds);
                if (WCGQRSet(sub.layer, qr)) n++;
            }
            continue;
        }
        if (roundOn && full && sub.tag != kWCGTagQuoteOwnText) {
            if (WCGQRSet(sub.layer, qr)) n++;
            if (!sub.layer.masksToBounds) sub.layer.masksToBounds = YES;
        }
    }
    NSDictionary *st = objc_getAssociatedObject(refer, &kWCGQTStateKey);
    UIView *th = [(WCGWeakBox *)st[@"th"] view];
    if ((glassOn || uniOn) && th && [th isDescendantOfView:refer]) {
        CGRect tf = [th convertRect:th.bounds toView:refer];
        CGFloat inset = MAX(0, MIN(MIN(CGRectGetMinY(tf), rz.height - CGRectGetMaxY(tf)), rz.width - CGRectGetMaxX(tf)));
        CGFloat rad = MIN(MAX(4, qr - inset), MIN(tf.size.width, tf.size.height) / 2.0);
        if (WCGQRSet(th.layer, rad)) n++;
        for (UIView *c in th.subviews) if (c.frame.size.width >= th.bounds.size.width - 4 && c.frame.size.height >= th.bounds.size.height - 4) { if (WCGQRSet(c.layer, rad)) n++; }
    }
    [CATransaction commit];
    if (n) WCGDiagOnChange(@"quote radius fix", [NSString stringWithFormat:@"quote radius fix h=%.1f r=%.1f n=%lu round=%d glass=%d uni=%d", rz.height, qr, (unsigned long)n, roundOn, glassOn, uniOn]);
}
static void WCGQRLayout(UIView *self, SEL _cmd) {
    ((void (*)(id, SEL))WCGQROrig(0, _cmd))(self, _cmd);
    if (gWCGQRCls && [self isKindOfClass:gWCGQRCls]) { @try { WCGQuoteRadiusFix(self); } @catch (__unused NSException *e) {} }
}
static void WCGQRSetFrame(UIView *self, SEL _cmd, CGRect f) {
    CGSize old = self.bounds.size;
    ((void (*)(id, SEL, CGRect))WCGQROrig(1, _cmd))(self, _cmd, f);
    if (gWCGQRCls && (fabs(old.width - f.size.width) > 0.5 || fabs(old.height - f.size.height) > 0.5) && [self isKindOfClass:gWCGQRCls]) { @try { WCGQuoteRadiusFix(self); } @catch (__unused NSException *e) {} }
}
void WCGQuoteReferRadiusHook(UIView *refer) {
    static int st = 0;   // 0 没装 1 装好 -1 装不上
    if (!refer) return;
    if (st == 0) {
        Class c = object_getClass(refer);
        if (!WCGClassNameHas(c, @"Refer", NSCaseInsensitiveSearch)) return;
        gWCGQRCls = c;
        NSString *h0 = nil, *h1 = nil;
        gWCGQROrig[0] = WCGHookOwnOrAdd(c, @selector(layoutSubviews), (IMP)WCGQRLayout, &h0);
        gWCGQRAdd[0] = [h0 isEqualToString:@"add"];
        gWCGQROrig[1] = WCGHookOwnOrAdd(c, @selector(setFrame:), (IMP)WCGQRSetFrame, &h1);
        gWCGQRAdd[1] = [h1 isEqualToString:@"add"];
        st = (gWCGQROrig[0] || gWCGQROrig[1]) ? 1 : -1;
        WCGDiagLog([NSString stringWithFormat:@"quote radius hook cls=%@ how=%@,%@", NSStringFromClass(c), h0 ?: @"-", h1 ?: @"-"]);
    }
    if (st > 0 && [refer isKindOfClass:gWCGQRCls]) { @try { WCGQuoteRadiusFix(refer); } @catch (__unused NSException *e) {} }
}
// ================= 入口（CommonMessageCellView layoutSubviews）=================
void WCGQuoteDecorApply(UIView *cell) {
    BOOL glassOn = WCGQuoteGlassEnabled(), arrowOn = WCGQuoteArrowEnabled();
    if (!glassOn && (objc_getAssociatedObject(cell, &kWCGQGMapKey) || objc_getAssociatedObject(cell, &kWCGQGGlassKey))) WCGQuoteGlassRestore(cell);
    BOOL uniOn = WCGQuoteUniformEnabled();   // 0.1-2u 第 2 项
    if (!arrowOn) WCGQuoteArrowHide(cell);
    if (!arrowOn && !uniOn) {
        WCGWeakBox *lb = objc_getAssociatedObject(cell, &kWCGQSLastReferKey);
        if (lb.view) { WCGQuoteShiftRestore(lb.view); lb.view = nil; }   // 箭头 / 统一样式都关了，引用块换回原样
    }
    if (!glassOn && !uniOn) { @try { WCGQuoteThumbStyle(cell, nil, NO); } @catch (__unused NSException *e) {} }   // 0.1-2w：缩略图换回
    if ((!glassOn && !arrowOn && !uniOn) || !cell.window) return;
    UIView *refer = WCGQuoteReferOf(cell);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    @try { WCGQuoteShiftApply(cell, refer, arrowOn, uniOn); } @catch (__unused NSException *e) {}   // 先挪 / 不挪引用块（0.1-2s：不再收窄），箭头 / 玻璃按最终位置
    if (arrowOn) { @try { WCGQuoteArrowApply(cell, refer); } @catch (__unused NSException *e) { WCGQuoteArrowHide(cell); } }
    if (glassOn) { @try { WCGQuoteGlassApply(cell, refer); } @catch (__unused NSException *e) {} }
    @try { WCGQuoteThumbStyle(cell, refer, glassOn || uniOn); } @catch (__unused NSException *e) {}   // 0.1-2w 第 4 项
    [CATransaction commit];
    if (refer) WCGQuoteReferRadiusHook(refer);   // 0.1-4 第 3 项：装尺寸钩子 + 按现在的尺寸再核一遍
}
