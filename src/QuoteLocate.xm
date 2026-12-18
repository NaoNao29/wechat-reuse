// WeChatReuse · QuoteLocate
// 快速定位引用 + 回原位（CommonMessageCellView handleTapReferMessage）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static long long ReuseWrapSvrId(id w);
static void ReuseQuoteTapWillJump(UIView *cellView);

static char kReuseReturnBtnKey;
static CGPoint gReuseQuoteReturnOffset;
static __weak UITableView *gReuseQuoteTable = nil;
static __weak UIViewController *gReuseQuoteChatVC = nil;
static long long gReuseQuoteAnchorSvrId = 0;
static CGFloat gReuseQuoteAnchorY = 0;

// 点引用跳走之前记下位置，右边出一个「回原位」按钮
static void ReuseQuoteTapWillJump(UIView *cellView) {
    if (!ReuseQuoteLocateEnabled()) return;
    UITableView *tv = nil;
    for (UIView *v = cellView; v; v = v.superview) {
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    }
    if (!tv) return;
    gReuseQuoteReturnOffset = tv.contentOffset;
    gReuseQuoteTable = tv;
    // 0.0-7 r2：记下点的那条引用消息 + 它所在行在屏幕上的高度
    gReuseQuoteAnchorSvrId = 0; gReuseQuoteAnchorY = 0;
    @try {
        CMessageWrap *aw = ReuseWrapForCellView(cellView);
        gReuseQuoteAnchorSvrId = aw ? ReuseWrapSvrId(aw) : 0;
        UIView *rowCell = cellView;
        while (rowCell && ![rowCell isKindOfClass:[UITableViewCell class]]) rowCell = rowCell.superview;
        if (rowCell) gReuseQuoteAnchorY = rowCell.frame.origin.y - tv.contentOffset.y;
    } @catch (__unused NSException *e) {}
    for (UIResponder *r = cellView; r; r = r.nextResponder) {
        if ([r isKindOfClass:NSClassFromString(@"BaseMsgContentViewController")]) { gReuseQuoteChatVC = (UIViewController *)r; break; }
    }
    UIView *host = nil;
    for (UIResponder *r = cellView; r; r = r.nextResponder) {
        if ([r isKindOfClass:[UIViewController class]]) { host = [(UIViewController *)r view]; break; }
    }
    if (!host) host = tv.superview;
    if (!host) return;
    UIView *old = objc_getAssociatedObject(host, &kReuseReturnBtnKey);
    [old removeFromSuperview];
    // 0.0-7 r2：iOS 26 液态玻璃（UIGlassEffect，可交互）；更早的系统用磨砂
    UIVisualEffect *eff = nil;
    Class glassCls = NSClassFromString(@"UIGlassEffect");
    SEL glassSel = NSSelectorFromString(@"effectWithStyle:");
    if (glassCls && [glassCls respondsToSelector:glassSel]) {
        @try {
            eff = ((id (*)(id, SEL, NSInteger))objc_msgSend)(glassCls, glassSel, 0);
            SEL inter = NSSelectorFromString(@"setInteractive:");
            if ([eff respondsToSelector:inter]) ((void (*)(id, SEL, BOOL))objc_msgSend)(eff, inter, YES);
        } @catch (__unused NSException *e) { eff = nil; }
    }
    if (!eff) eff = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
    UIVisualEffectView *box = [[UIVisualEffectView alloc] initWithEffect:eff];
    box.frame = CGRectMake(host.bounds.size.width - 96, host.bounds.size.height * 0.55, 80, 38);
    box.layer.cornerRadius = 19;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.clipsToBounds = !glassCls;
    box.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:@"回原位" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [b setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    b.frame = box.bounds;
    b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b addTarget:[ReuseFeatureHelper shared] action:@selector(onReturnTap:) forControlEvents:UIControlEventTouchUpInside];
    [box.contentView addSubview:b];
    [host addSubview:box];
    [host bringSubviewToFront:box];
    objc_setAssociatedObject(host, &kReuseReturnBtnKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *wbox = box;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [wbox removeFromSuperview];
    });
}

// ---------- 快速定位引用（0.0-7 重做）----------
// 取被引用消息的 svrid
static long long ReuseQuoteReferSvrId(UIView *cellView) {
    CMessageWrap *wrap = ReuseWrapForCellView(cellView);
    NSString *content = nil;
    @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    if (![content isKindOfClass:[NSString class]]) return 0;
    NSString *refer = ReuseXMLFirstTag(content, @"refermsg");
    NSString *sid = refer.length ? ReuseXMLFirstTag(refer, @"svrid") : nil;
    if (!sid.length) sid = ReuseXMLFirstTag(content, @"svrid");
    if (!sid.length) sid = ReuseXMLFirstTag(content, @"svrId");
    sid = [sid stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return sid.longLongValue;
}
// 在已加载的消息里找 svrid，找到就滚过去并闪一下。
// 0.0-6 r3：节点下标 ≠ 行号（时间条等也占行），之前三次都跳到第 0 行。
// 改成：按下标比例估一个行号滚过去，再读屏幕上可见行的消息核对 svrid；
// 没对上就按创建时间判断往上还是往下，一屏一屏挪，最多 40 次。
static long long ReuseWrapSvrId(id w) {
    long long sid = 0;
    @try { sid = [[w valueForKey:@"m_n64MesSvrID"] longLongValue]; } @catch (__unused NSException *e) {}
    return sid;
}
static unsigned int ReuseWrapTime(id w) {
    unsigned int t = 0;
    @try { t = [[w valueForKey:@"m_uiCreateTime"] unsignedIntValue]; } @catch (__unused NSException *e) {}
    return t;
}
static void ReuseQuoteFlash(UITableView *tv, NSIndexPath *ip) {
    [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UITableViewCell *c = [tv cellForRowAtIndexPath:ip];
        if (!c) return;
        UIView *flash = [[UIView alloc] initWithFrame:c.bounds];
        flash.backgroundColor = [[UIColor systemGrayColor] colorWithAlphaComponent:0.25];   // r3：黄改灰
        flash.userInteractionEnabled = NO;
        [c addSubview:flash];
        [UIView animateWithDuration:0.9 delay:0.3 options:0 animations:^{ flash.alpha = 0; }
                         completion:^(__unused BOOL f) { [flash removeFromSuperview]; }];
    });
}
static NSIndexPath *ReuseQuoteFindRow(UIViewController *chatVC, UITableView *tv, long long svrId) {
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    if (![nodes isKindOfClass:[NSArray class]]) return nil;
    NSInteger idx = -1; unsigned int targetTime = 0;
    for (NSUInteger i = 0; i < nodes.count; i++) {
        CMessageWrap *w = ReuseWrapFromObject(nodes[i]);
        if (ReuseWrapSvrId(w) == svrId) { idx = (NSInteger)i; targetTime = ReuseWrapTime(w); break; }
    }
    if (idx < 0) return nil;   // 还没加载
    NSInteger sections = tv.numberOfSections, total = 0;
    for (NSInteger sct = 0; sct < sections; sct++) total += [tv numberOfRowsInSection:sct];
    ReuseDiagLog([NSString stringWithFormat:@"quote idx=%ld nodes=%lu rows=%ld secs=%ld", (long)idx, (unsigned long)nodes.count, (long)total, (long)sections]);
    if (total <= 0) return nil;
    NSIndexPath *(^ipForFlat)(NSInteger) = ^NSIndexPath *(NSInteger flat) {
        if (flat < 0) flat = 0;
        if (flat >= total) flat = total - 1;
        for (NSInteger sct = 0; sct < sections; sct++) {
            NSInteger rows = [tv numberOfRowsInSection:sct];
            if (flat < rows) return [NSIndexPath indexPathForRow:flat inSection:sct];
            flat -= rows;
        }
        return nil;
    };
    CGPoint saved = tv.contentOffset;
    NSInteger flat = nodes.count ? (NSInteger)((double)idx * (double)total / (double)nodes.count) : idx;
    for (int step = 0; step < 40; step++) {
        NSIndexPath *ip = ipForFlat(flat);
        if (!ip) break;
        [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
        [tv layoutIfNeeded];
        NSArray *vis = [tv.indexPathsForVisibleRows sortedArrayUsingSelector:@selector(compare:)];
        unsigned int minT = UINT_MAX, maxT = 0;
        for (NSIndexPath *vip in vis) {
            UITableViewCell *c = [tv cellForRowAtIndexPath:vip];
            UIView *cv = ReuseFindMsgCellViewIn(c.contentView, 5);
            CMessageWrap *w = cv ? ReuseWrapForCellView(cv) : nil;
            if (!w) continue;
            if (ReuseWrapSvrId(w) == svrId) {
                ReuseDiagLog([NSString stringWithFormat:@"quote jump row=%ld sec=%ld step=%d", (long)vip.row, (long)vip.section, step]);
                return vip;
            }
            unsigned int t = ReuseWrapTime(w);
            if (t) { if (t < minT) minT = t; if (t > maxT) maxT = t; }
        }
        NSInteger page = MAX((NSInteger)vis.count, 3);
        if (targetTime && minT != UINT_MAX && targetTime < minT) flat -= page;       // 目标更早：往上
        else if (targetTime && targetTime > maxT) flat += page;                      // 目标更晚：往下
        else flat += (step % 2 ? -(step + 1) : (step + 1));                          // 时间相同/读不到：左右摆着找
        if (flat < 0 && step > 0 && targetTime < minT) break;
    }
    tv.contentOffset = saved;
    ReuseDiagLog(@"quote: loaded but row not matched");
    return nil;
}
// 0.0-7 r2：找到后先回到起点，再平滑滚过去，滚到再闪高亮
static void ReuseQuoteAnimateTo(UITableView *tv, CGPoint from, CGPoint target, NSIndexPath *flashIP) {
    CGFloat minY = -tv.adjustedContentInset.top;
    CGFloat maxY = MAX(minY, tv.contentSize.height - tv.bounds.size.height + tv.adjustedContentInset.bottom);
    target.y = MIN(MAX(target.y, minY), maxY);
    tv.contentOffset = from;
    BOOL needScroll = fabs(target.y - from.y) > 2;
    if (needScroll) [tv setContentOffset:target animated:YES];
    if (!flashIP) return;
    __weak UITableView *wtv = tv;
    // r3：不用滚就立刻亮；要滚就在系统滚动动画（约 0.3 秒）停下时亮
    double wait = needScroll ? 0.3 : 0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UITableView *t = wtv;
        if (t && flashIP.section < t.numberOfSections && flashIP.row < [t numberOfRowsInSection:flashIP.section]) ReuseQuoteFlash(t, flashIP);
    });
}
static BOOL ReuseQuoteTryScroll(UIViewController *chatVC, UITableView *tv, long long svrId) {
    CGPoint from = tv.contentOffset;
    NSIndexPath *ip = ReuseQuoteFindRow(chatVC, tv, svrId);
    if (!ip) return NO;
    CGPoint target = tv.contentOffset;
    ReuseQuoteAnimateTo(tv, from, target, ip);
    return YES;
}
// 「回原位」：按记下的那条引用消息重新找行，滚回它当时在屏幕上的高度（加载了更早消息也不会错）
BOOL ReuseQuoteReturnToAnchor(void) {
    UITableView *tv = gReuseQuoteTable;
    UIViewController *chatVC = gReuseQuoteChatVC;
    if (!tv) return NO;
    CGPoint from = tv.contentOffset;
    NSIndexPath *ip = (chatVC && gReuseQuoteAnchorSvrId) ? ReuseQuoteFindRow(chatVC, tv, gReuseQuoteAnchorSvrId) : nil;
    if (ip) {
        CGRect rr = [tv rectForRowAtIndexPath:ip];
        ReuseDiagLog([NSString stringWithFormat:@"quote return anchor row=%ld sec=%ld", (long)ip.row, (long)ip.section]);
        ReuseQuoteAnimateTo(tv, from, CGPointMake(from.x, rr.origin.y - gReuseQuoteAnchorY), nil);
        return YES;
    }
    ReuseDiagLog(@"quote return: anchor not found, use offset");
    ReuseQuoteAnimateTo(tv, from, gReuseQuoteReturnOffset, nil);
    return YES;
}
// 没加载到：把列表推到顶，让微信自己加载更早的消息，再找；最多 10 轮。
static void ReuseQuoteLoadAndFind(UIViewController *chatVC, UITableView *tv, long long svrId, int round) {
    if (ReuseQuoteTryScroll(chatVC, tv, svrId)) return;
    if (round >= 10) {
        ReuseDiagLog(@"quote: not found after loading");
        ReuseShowToast(@"原消息太早了，没找到");
        return;
    }
    [tv setContentOffset:CGPointMake(tv.contentOffset.x, -tv.adjustedContentInset.top) animated:NO];
    // 触发微信的下拉加载（它在 scrollViewDidScroll / DidEndDragging 里判断到顶）
    @try {
        id<UIScrollViewDelegate> d = tv.delegate;
        if ([d respondsToSelector:@selector(scrollViewDidScroll:)]) [d scrollViewDidScroll:tv];
        if ([d respondsToSelector:@selector(scrollViewDidEndDragging:willDecelerate:)]) [d scrollViewDidEndDragging:tv willDecelerate:NO];
    } @catch (__unused NSException *e) {}
    __weak UIViewController *wvc = chatVC; __weak UITableView *wtv = tv;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (wvc && wtv) ReuseQuoteLoadAndFind(wvc, wtv, svrId, round + 1);
    });
}
void ReuseQuoteLocate(UIView *cellView) {
    long long svrId = ReuseQuoteReferSvrId(cellView);
    UIViewController *chatVC = nil;
    UITableView *tv = nil;
    for (UIView *v = cellView; v; v = v.superview) {
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    }
    for (UIResponder *r = cellView; r; r = r.nextResponder) {
        if ([r isKindOfClass:NSClassFromString(@"BaseMsgContentViewController")]) { chatVC = (UIViewController *)r; break; }
    }
    ReuseDiagLog([NSString stringWithFormat:@"quote locate svrId=%lld vc=%d tv=%d", svrId, chatVC != nil, tv != nil]);
    if (!svrId || !chatVC || !tv) { ReuseShowToast(@"没找到被引用的消息"); return; }
    ReuseQuoteTapWillJump(cellView);   // 记下位置 + 出「回原位」
    ReuseQuoteLoadAndFind(chatVC, tv, svrId, 0);
}

%hook CommonMessageCellView
- (void)handleTapReferMessage {
    if (!ReuseQuoteLocateEnabled()) { %orig; return; }
    @try { ReuseQuoteLocate(self); } @catch (__unused NSException *e) { %orig; }
}
%end
