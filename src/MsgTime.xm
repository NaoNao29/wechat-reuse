// WCGlow · MsgTime
// 0.1-2o：每条消息旁边显示发送时间（tag 72，默认关）。
// 时间 = 消息 cell 的 viewModel.messageWrap（WeChatHeaders.h BaseMessageViewModel -messageWrap，防撤回 / 排序设备上一直在用）的
//   m_uiCreateTime（KVC；排序 / 快速定位也读写它，设备证实）。拿不到（没有 wrap / 读到 0）→ 不显示，记一次 cell 视图树 + ivar（`msg time … ok=0 why=`）。
// 位置（kWCGKeyMsgTimePos）：0 消息旁边 = 气泡底边外侧（对方消息在气泡右边、自己的在左边；碰到「已撤回」标签挪到它外面；放不下就贴气泡下面）；
//   1 / 2 头像上方 / 下方 = 以头像水平居中（拿不到头像按 0），碰到别的文字（群聊里的发送人名字）就往上 / 往下让开。
// 格式（kWCGKeyMsgTimeFormat，NSDateFormatter，按格式缓存 formatter）、颜色（kWCGKeyMsgTimeColor，空 = 次要文字色）、字号（9–16，默认 11，等宽数字）。
// 标签（tag 9496）每个 cell 一个，复用；同一条消息、同一格式不重新格式化；frame 一样不写。微信居中的时间条（ChatTimeCellView）不碰；类名含 System 的系统消息不加。
// 诊断（同样的内容只记一次）：`msg time via=vm.messageWrap field=m_uiCreateTime pos= ok= side=`。

#import "WCG.h"

static BOOL WCGMsgTimeRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyMsgTime]; }
BOOL WCGMsgTimeEnabled(void) { WCG_PREF_CACHED(BOOL, WCGMsgTimeRead()); }
static NSInteger WCGMsgTimePosRead(void) { NSInteger v = [[NSUserDefaults standardUserDefaults] integerForKey:kWCGKeyMsgTimePos]; return (v >= 0 && v <= 2) ? v : 0; }
NSInteger WCGMsgTimePos(void) { WCG_PREF_CACHED(NSInteger, WCGMsgTimePosRead()); }
NSString *WCGMsgTimeFormat(void) {
    NSString *f = WCGPrefCachedObject(kWCGKeyMsgTimeFormat);
    return ([f isKindOfClass:[NSString class]] && f.length) ? f : @"HH:mm";
}
UIColor *WCGMsgTimeColor(void) {
    NSString *h = WCGPrefCachedObject(kWCGKeyMsgTimeColor);
    return [h isKindOfClass:[NSString class]] ? WCGColorFromHex(h, YES) : nil;
}
static CGFloat WCGMsgTimeFontSizeRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyMsgTimeFontSize];
    CGFloat f = v ? [v floatValue] : 11.0;
    return MIN(MAX(f, 9), 16);
}
CGFloat WCGMsgTimeFontSize(void) { WCG_PREF_CACHED(CGFloat, WCGMsgTimeFontSizeRead()); }

static NSDateFormatter *WCGMsgTimeFormatter(NSString *fmt) {
    static NSMutableDictionary *cache = nil;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSDateFormatter *df = cache[fmt];
    if (df) return df;
    if (cache.count >= 8) [cache removeAllObjects];
    df = [[NSDateFormatter alloc] init];
    df.locale = [NSLocale currentLocale];
    df.timeZone = [NSTimeZone localTimeZone];
    df.dateFormat = fmt;
    cache[fmt] = df;
    return df;
}

static char kWCGMTLabelKey;   // cell 上：时间标签
static char kWCGMTStateKey;   // 标签上：@[时间, 格式]（一样就不重新格式化）
static void WCGMsgTimeHide(UIView *cell) {
    UILabel *lb = objc_getAssociatedObject(cell, &kWCGMTLabelKey);
    if (lb && !lb.hidden) lb.hidden = YES;
}
static void WCGMsgTimeFail(UIView *cell, NSString *why) {
    WCGMsgTimeHide(cell);
    static BOOL dumped = NO;
    if (!dumped && ![why isEqualToString:@"nobubble"]) { dumped = YES; WCGDiagViewDump([NSString stringWithFormat:@"msg time dump why=%@", why], cell, cell); }
    WCGDiagOnChange([NSString stringWithFormat:@"msg time via=vm.messageWrap field=m_uiCreateTime pos=%ld ok=0 why=%@ cls=%@", (long)WCGMsgTimePos(), why, NSStringFromClass([cell class])], nil);
}
void WCGMsgTimeApply(UIView *cell) {
    if (!WCGMsgTimeEnabled()) { WCGMsgTimeHide(cell); return; }
    if (!cell.window) return;
    if (WCGClassNameHas([cell class], @"System", 0)) { WCGMsgTimeHide(cell); return; }
    id wrap = WCGMsgCellWrap(cell);
    if (!wrap) { WCGMsgTimeFail(cell, @"nowrap"); return; }
    unsigned int t = 0;
    @try { t = [[wrap valueForKey:@"m_uiCreateTime"] unsignedIntValue]; } @catch (__unused NSException *e) { t = 0; }
    if (!t) { WCGMsgTimeFail(cell, @"zero"); return; }
    CGRect bubble = WCGMsgCellBubbleRect(cell);
    if (CGRectIsNull(bubble) || CGRectIsEmpty(bubble)) { WCGMsgTimeFail(cell, @"nobubble"); return; }
    BOOL isSender = WCGMsgCellIsSender(cell);
    CGRect avatar = CGRectNull;
    @try {
        UIView *hv = [cell respondsToSelector:@selector(getHeadImageView)] ? [(CommonMessageCellView *)cell getHeadImageView] : nil;
        if ([hv isKindOfClass:[UIView class]] && !hv.hidden && hv.superview && !CGRectIsEmpty(hv.bounds)) avatar = [hv convertRect:hv.bounds toView:cell];
    } @catch (__unused NSException *e) {}
    UILabel *lb = objc_getAssociatedObject(cell, &kWCGMTLabelKey);
    if (lb && lb.superview != cell) { [lb removeFromSuperview]; lb = nil; }
    BOOL changed = NO;
    if (!lb) {
        lb = [[UILabel alloc] init];
        lb.tag = kWCGTagMsgTime;
        lb.userInteractionEnabled = NO;
        lb.backgroundColor = [UIColor clearColor];
        lb.numberOfLines = 1;
        objc_setAssociatedObject(cell, &kWCGMTLabelKey, lb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cell addSubview:lb];
        changed = YES;
    }
    CGFloat fs = WCGMsgTimeFontSize();
    if (!lb.font || fabs(lb.font.pointSize - fs) > 0.01) { lb.font = [UIFont monospacedDigitSystemFontOfSize:fs weight:UIFontWeightRegular]; changed = YES; }
    UIColor *col = WCGMsgTimeColor() ?: [UIColor secondaryLabelColor];
    if (![lb.textColor isEqual:col]) lb.textColor = col;
    NSString *fmt = WCGMsgTimeFormat();
    NSArray *st = objc_getAssociatedObject(lb, &kWCGMTStateKey);
    if (!(st.count == 2 && [st[0] unsignedIntValue] == t && [st[1] isEqualToString:fmt])) {
        NSString *s = nil;
        @try { s = [WCGMsgTimeFormatter(fmt) stringFromDate:[NSDate dateWithTimeIntervalSince1970:t]]; } @catch (__unused NSException *e) { s = nil; }
        lb.text = s.length ? s : @"";
        objc_setAssociatedObject(lb, &kWCGMTStateKey, @[@(t), fmt], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        changed = YES;
    }
    if (changed) [lb sizeToFit];
    if (!lb.text.length) { WCGMsgTimeHide(cell); return; }
    CGSize z = lb.bounds.size;
    CGFloat W = cell.bounds.size.width;
    NSInteger pos = WCGMsgTimePos();
    if ((pos == 1 || pos == 2) && CGRectIsNull(avatar)) pos = 0;
    CGRect lf;
    if (pos == 0) {
        lf = CGRectMake(isSender ? CGRectGetMinX(bubble) - 4 - z.width : CGRectGetMaxX(bubble) + 4, CGRectGetMaxY(bubble) - z.height - 1, z.width, z.height);
        UIView *ar = [cell viewWithTag:kWCGAntiRecallLabelTag];
        if (ar && !ar.hidden && ar.superview == cell && CGRectIntersectsRect(ar.frame, lf))
            lf.origin.x = isSender ? CGRectGetMinX(ar.frame) - 4 - z.width : CGRectGetMaxX(ar.frame) + 4;
        if (lf.origin.x < 2 || CGRectGetMaxX(lf) > W - 2) {
            lf.origin.y = CGRectGetMaxY(bubble) + 1;
            lf.origin.x = isSender ? CGRectGetMaxX(bubble) - z.width : CGRectGetMinX(bubble);
        }
    } else {
        lf = CGRectMake(CGRectGetMidX(avatar) - z.width / 2.0, pos == 1 ? CGRectGetMinY(avatar) - z.height - 1 : CGRectGetMaxY(avatar) + 1, z.width, z.height);
        lf.origin.x = MIN(MAX(lf.origin.x, 2), W - z.width - 2);
        // 让开别的文字（发送人名字等）：3 层内看得见、有字的 UILabel，不在气泡里
        NSMutableArray *obs = [NSMutableArray array];
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 120) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x == lb || x.tag == kWCGAntiRecallLabelTag || x.tag == kWCGTagQuoteArrow) continue;
            if (x != cell && (x.hidden || x.alpha < 0.05)) continue;
            if ([x isKindOfClass:[UILabel class]] && ((UILabel *)x).text.length) {
                CGRect f = [x convertRect:x.bounds toView:cell];
                if (!CGRectContainsRect(CGRectInset(bubble, -2, -2), f)) [obs addObject:[NSValue valueWithCGRect:f]];
                continue;
            }
            if (d < 3) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
        for (int pass = 0; pass < 3; pass++) {
            BOOL moved = NO;
            for (NSValue *v in obs) {
                CGRect f = v.CGRectValue;
                if (!CGRectIntersectsRect(f, lf)) continue;
                lf.origin.y = pos == 1 ? CGRectGetMinY(f) - z.height - 1 : CGRectGetMaxY(f) + 1;
                moved = YES;
            }
            if (!moved) break;
        }
    }
    WCGSetFrameIfNeeded(lb, lf);
    if (lb.hidden) lb.hidden = NO;
    // 只在最上面是微信自己的视图时才提到最上（和「已撤回」标签 / 引用箭头互相不抢，免得来回换顺序）
    NSInteger lt = cell.subviews.lastObject.tag;
    if (lt != kWCGTagMsgTime && lt != kWCGTagQuoteArrow && lt != kWCGAntiRecallLabelTag) [cell bringSubviewToFront:lb];
    NSString *k = [NSString stringWithFormat:@"msg time via=vm.messageWrap field=m_uiCreateTime pos=%ld ok=1 side=%@ cls=%@", (long)pos, isSender ? @"R" : @"L", NSStringFromClass([cell class])];
    WCGDiagOnChange(k, [k stringByAppendingFormat:@" text=%@ frame=%@ bubble=%@ avatar=%@", lb.text, NSStringFromCGRect(lf), NSStringFromCGRect(bubble), NSStringFromCGRect(avatar)]);
}
