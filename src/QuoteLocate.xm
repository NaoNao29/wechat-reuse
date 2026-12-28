// WCGlow · QuoteLocate
// 快速定位引用 + 回原位（CommonMessageCellView handleTapReferMessage）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static long long WCGWrapSvrId(id w);
static void WCGQuoteTapWillJump(UIView *cellView);

static char kWCGReturnBtnKey;
static CGPoint gWCGQuoteReturnOffset;
static __weak UITableView *gWCGQuoteTable = nil;
static __weak UIViewController *gWCGQuoteChatVC = nil;
static long long gWCGQuoteAnchorSvrId = 0;
static CGFloat gWCGQuoteAnchorY = 0;

// 点引用跳走之前记下位置，右边出一个「回原位」按钮
static void WCGQuoteTapWillJump(UIView *cellView) {
    if (!WCGQuoteLocateEnabled()) return;
    UITableView *tv = nil;
    for (UIView *v = cellView; v; v = v.superview) {
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    }
    if (!tv) return;
    gWCGQuoteReturnOffset = tv.contentOffset;
    gWCGQuoteTable = tv;
    // 0.0-7 r2：记下点的那条引用消息 + 它所在行在屏幕上的高度
    gWCGQuoteAnchorSvrId = 0; gWCGQuoteAnchorY = 0;
    @try {
        CMessageWrap *aw = WCGWrapForCellView(cellView);
        gWCGQuoteAnchorSvrId = aw ? WCGWrapSvrId(aw) : 0;
        UIView *rowCell = cellView;
        while (rowCell && ![rowCell isKindOfClass:[UITableViewCell class]]) rowCell = rowCell.superview;
        if (rowCell) gWCGQuoteAnchorY = rowCell.frame.origin.y - tv.contentOffset.y;
    } @catch (__unused NSException *e) {}
    { UIViewController *cvc = WCGChatVCOfView(cellView); if (cvc) gWCGQuoteChatVC = cvc; }   // 0.1-2n：共用（找不到时照旧不改）
    UIView *host = nil;
    for (UIResponder *r = cellView; r; r = r.nextResponder) {
        if ([r isKindOfClass:[UIViewController class]]) { host = [(UIViewController *)r view]; break; }
    }
    if (!host) host = tv.superview;
    if (!host) return;
    UIView *old = objc_getAssociatedObject(host, &kWCGReturnBtnKey);
    [old removeFromSuperview];
    // 0.0-7 r2：iOS 26 液态玻璃（UIGlassEffect，可交互）；更早的系统用磨砂
    Class glassCls = NSClassFromString(@"UIGlassEffect");
    UIVisualEffect *eff = WCGLiquidGlassEffect();   // 0.1-2n：共用（UIGlassEffect effectWithStyle:0）
    if (eff) {
        @try {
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
    [b addTarget:[WCGFeatureHelper shared] action:@selector(onReturnTap:) forControlEvents:UIControlEventTouchUpInside];
    [box.contentView addSubview:b];
    [host addSubview:box];
    [host bringSubviewToFront:box];
    objc_setAssociatedObject(host, &kWCGReturnBtnKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *wbox = box;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [wbox removeFromSuperview];
    });
}

// ---------- 快速定位引用（0.0-7 重做）----------
// 取被引用消息的 svrid
static long long WCGQuoteReferSvrId(UIView *cellView) {
    CMessageWrap *wrap = WCGWrapForCellView(cellView);
    NSString *content = nil;
    @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    if (![content isKindOfClass:[NSString class]]) return 0;
    NSString *refer = WCGXMLFirstTag(content, @"refermsg");
    NSString *sid = refer.length ? WCGXMLFirstTag(refer, @"svrid") : nil;
    if (!sid.length) sid = WCGXMLFirstTag(content, @"svrid");
    if (!sid.length) sid = WCGXMLFirstTag(content, @"svrId");
    sid = [sid stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return sid.longLongValue;
}
// 在已加载的消息里找 svrid，找到就滚过去并闪一下。
// 0.0-6 r3：节点下标 ≠ 行号（时间条等也占行），之前三次都跳到第 0 行。
// 改成：按下标比例估一个行号滚过去，再读屏幕上可见行的消息核对 svrid；
// 没对上就按创建时间判断往上还是往下，一屏一屏挪，最多 40 次。
static long long WCGWrapSvrId(id w) {
    long long sid = 0;
    @try { sid = [[w valueForKey:@"m_n64MesSvrID"] longLongValue]; } @catch (__unused NSException *e) {}
    return sid;
}
static unsigned int WCGWrapTime(id w) {
    unsigned int t = 0;
    @try { t = [[w valueForKey:@"m_uiCreateTime"] unsignedIntValue]; } @catch (__unused NSException *e) {}
    return t;
}
static void WCGQuoteFlash(UITableView *tv, NSIndexPath *ip) {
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
// ---------- 0.0-9：快速定位引用重写 ----------
// 以前：每轮最多 40 次可见的 scrollToRow + layoutIfNeeded 去「摸」行，没加载就推到顶等固定 0.6 秒，最多 10 轮，
// 屏幕上能看到表格来回跳，老消息直接放弃。
// 现在：1) 在 m_arrMessageNodeData 里按 svrId 找下标（不滚动）；2) 下标 → 行号先按数据映射（聊天页方法 / 表格结构），
// 映射不出来才摸，而且摸的时候上面盖着当前表格的截图，用户看不到跳；3) 没加载就触发微信加载更早消息，
// 轮询节点数变多（0.15 秒一次，每轮有超时），轮数按时间差算（最多 60）；4) 找到后拿掉截图，一次平滑滚动 + 闪一下。
static char kWCGQuoteMapLoggedKey;   // 0.0-9：每个聊天页类只记一次候选方法
static NSInteger gWCGQuoteGen = 0;   // 0.0-9：每次定位一个代号，取消 / 新的定位让旧的停下
static __weak UIView *gWCGQuoteCover = nil;   // 0.0-9：搜索时盖在表格上的截图层

// 0.0-9：节点数组 + 目标下标（不滚动）
static NSArray *WCGQuoteNodes(UIViewController *chatVC) {
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    return [nodes isKindOfClass:[NSArray class]] ? nodes : nil;
}
static NSInteger WCGQuoteNodeIndex(NSArray *nodes, long long svrId, unsigned int *timeOut) {
    for (NSUInteger i = 0; i < nodes.count; i++) {
        CMessageWrap *w = WCGWrapFromObject(nodes[i]);
        if (w && WCGWrapSvrId(w) == svrId) { if (timeOut) *timeOut = WCGWrapTime(w); return (NSInteger)i; }
    }
    return -1;
}
// 0.0-9：已加载里最早一条的时间（算轮数、判断翻过头）
static unsigned int WCGQuoteOldestTime(NSArray *nodes) {
    for (NSUInteger i = 0; i < nodes.count && i < 40; i++) {
        unsigned int t = WCGWrapTime(WCGWrapFromObject(nodes[i]));
        if (t) return t;
    }
    return 0;
}
// 0.0-9：读某一行（必须在屏幕上）的消息 svrId
static long long WCGQuoteSvrIdAtRow(UITableView *tv, NSIndexPath *ip) {
    UITableViewCell *c = [tv cellForRowAtIndexPath:ip];
    UIView *cv = c ? WCGFindMsgCellViewIn(c.contentView, 5) : nil;
    CMessageWrap *w = cv ? WCGWrapForCellView(cv) : nil;
    return w ? WCGWrapSvrId(w) : 0;
}
static BOOL WCGQuoteIPValid(UITableView *tv, NSIndexPath *ip) {
    return [ip isKindOfClass:[NSIndexPath class]] && ip.section >= 0 && ip.section < tv.numberOfSections && ip.row >= 0 && ip.row < [tv numberOfRowsInSection:ip.section];
}
// 0.0-9：核对映射出的行：滚过去（同步、盖着截图）读一下 svrId
static BOOL WCGQuoteVerify(UITableView *tv, NSIndexPath *ip, long long svrId) {
    if (!WCGQuoteIPValid(tv, ip)) return NO;
    [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
    [tv layoutIfNeeded];
    return WCGQuoteSvrIdAtRow(tv, ip) == svrId;
}
// 0.0-9：聊天页 / 数据源上可能的「节点 → 行号」方法（名字是猜的，只认 1 个对象参数、返回对象的；每个类只记一次诊断）
static NSIndexPath *WCGQuoteMapBySelector(UIViewController *chatVC, UITableView *tv, id node, NSString **via) {
    NSArray *names = @[@"indexPathForNode:", @"indexPathOfNode:", @"getIndexPathByNode:", @"getIndexPathForNode:",
                       @"indexPathForMessageNode:", @"indexPathForMsgNode:", @"indexPathForMessage:", @"getIndexPathOfMsg:"];
    NSMutableArray *targets = [NSMutableArray array];
    if (chatVC) [targets addObject:chatVC];
    id ds = tv.dataSource;
    if (ds && ds != (id)chatVC) [targets addObject:ds];
    CMessageWrap *wrap = WCGWrapFromObject(node);
    for (id t in targets) {
        if (!objc_getAssociatedObject([t class], &kWCGQuoteMapLoggedKey)) {
            objc_setAssociatedObject([t class], &kWCGQuoteMapLoggedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSMutableArray *cands = [NSMutableArray array];
            for (Class c = [t class]; c && c != [UIViewController class] && c != [NSObject class] && cands.count < 24; c = class_getSuperclass(c)) {
                unsigned int n = 0; Method *ms = class_copyMethodList(c, &n);
                for (unsigned int i = 0; i < n && cands.count < 24; i++) {
                    NSString *nm = NSStringFromSelector(method_getName(ms[i]));
                    if ([nm rangeOfString:@"IndexPath" options:NSCaseInsensitiveSearch].location != NSNotFound && ![nm hasPrefix:@"tableView:"]) [cands addObject:nm];
                }
                free(ms);
            }
            WCGDiagLog([NSString stringWithFormat:@"quote map cands cls=%@ %@", NSStringFromClass([t class]), [cands componentsJoinedByString:@","]]);   // 0.0-9
        }
        for (NSString *nm in names) {
            SEL sel = NSSelectorFromString(nm);
            Method m = class_getInstanceMethod([t class], sel);
            if (!m || method_getNumberOfArguments(m) != 3) continue;
            char rt[8] = {0}; method_getReturnType(m, rt, sizeof(rt));
            if (rt[0] != '@') continue;
            for (id arg in @[node ?: [NSNull null], wrap ?: [NSNull null]]) {
                if (arg == [NSNull null]) continue;
                id r = nil;
                @try { r = ((id (*)(id, SEL, id))objc_msgSend)(t, sel, arg); } @catch (__unused NSException *e) { r = nil; }
                if (WCGQuoteIPValid(tv, r)) { if (via) *via = [NSString stringWithFormat:@"sel:%@", nm]; return r; }
            }
        }
    }
    return nil;
}
// 0.0-9：按表格结构猜（每条一个分组 / 单分组一条一行），猜完要核对
static NSIndexPath *WCGQuoteMapByShape(UITableView *tv, NSInteger idx, NSUInteger nodeCount, NSString **via) {
    NSInteger secs = tv.numberOfSections;
    if (secs == (NSInteger)nodeCount && idx < secs && [tv numberOfRowsInSection:idx] >= 1) { if (via) *via = @"sections"; return [NSIndexPath indexPathForRow:0 inSection:idx]; }
    if (secs >= 1) {
        NSInteger total = 0;
        for (NSInteger s = 0; s < secs; s++) total += [tv numberOfRowsInSection:s];
        // 行数 = 节点数（时间条也是节点）或 行数 = 节点数 + 头部若干行：从后往前对齐
        if (total >= (NSInteger)nodeCount && total - (NSInteger)nodeCount <= 3) {
            NSInteger flat = idx + (total - (NSInteger)nodeCount);
            for (NSInteger s = 0; s < secs; s++) {
                NSInteger rows = [tv numberOfRowsInSection:s];
                if (flat < rows) { if (via) *via = @"flat"; return [NSIndexPath indexPathForRow:flat inSection:s]; }
                flat -= rows;
            }
        }
    }
    return nil;
}
// 0.0-9：映射失败才摸（旧算法：比例估行 + 按时间一屏一屏挪，最多 40 步；同步做，盖着截图看不到）
static NSIndexPath *WCGQuoteProbe(UITableView *tv, NSInteger idx, NSUInteger nodeCount, unsigned int targetTime, long long svrId, int *stepsOut) {
    NSInteger sections = tv.numberOfSections, total = 0;
    for (NSInteger sct = 0; sct < sections; sct++) total += [tv numberOfRowsInSection:sct];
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
    NSInteger flat = nodeCount ? (NSInteger)((double)idx * (double)total / (double)nodeCount) : idx;
    for (int step = 0; step < 40; step++) {
        if (stepsOut) *stepsOut = step + 1;
        NSIndexPath *ip = ipForFlat(flat);
        if (!ip) break;
        [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
        [tv layoutIfNeeded];
        NSArray *vis = [tv.indexPathsForVisibleRows sortedArrayUsingSelector:@selector(compare:)];
        unsigned int minT = UINT_MAX, maxT = 0;
        for (NSIndexPath *vip in vis) {
            UITableViewCell *c = [tv cellForRowAtIndexPath:vip];
            UIView *cv = WCGFindMsgCellViewIn(c.contentView, 5);
            CMessageWrap *w = cv ? WCGWrapForCellView(cv) : nil;
            if (!w) continue;
            if (WCGWrapSvrId(w) == svrId) return vip;
            unsigned int t = WCGWrapTime(w);
            if (t) { if (t < minT) minT = t; if (t > maxT) maxT = t; }
        }
        NSInteger page = MAX((NSInteger)vis.count, 3);
        if (targetTime && minT != UINT_MAX && targetTime < minT) flat -= page;
        else if (targetTime && targetTime > maxT) flat += page;
        else flat += (step % 2 ? -(step + 1) : (step + 1));
        if (flat < 0 && step > 0 && targetTime < minT) break;
    }
    return nil;
}
// 0.0-9：找行（不改最终位置：返回前把 contentOffset 放回调用时的值）
static NSIndexPath *WCGQuoteFindRow(UIViewController *chatVC, UITableView *tv, long long svrId) {
    NSArray *nodes = WCGQuoteNodes(chatVC);
    if (!nodes) return nil;
    unsigned int targetTime = 0;
    NSInteger idx = WCGQuoteNodeIndex(nodes, svrId, &targetTime);
    if (idx < 0) return nil;   // 还没加载
    CGPoint saved = tv.contentOffset;
    NSString *via = nil;
    int steps = 0;
    NSIndexPath *ip = WCGQuoteMapBySelector(chatVC, tv, nodes[(NSUInteger)idx], &via);
    if (ip && !WCGQuoteVerify(tv, ip, svrId)) { WCGDiagLog([NSString stringWithFormat:@"quote map %@ -> row=%ld sec=%ld verify fail", via, (long)ip.row, (long)ip.section]); ip = nil; }
    if (!ip) {
        via = nil;
        ip = WCGQuoteMapByShape(tv, idx, nodes.count, &via);
        if (ip && !WCGQuoteVerify(tv, ip, svrId)) { WCGDiagLog([NSString stringWithFormat:@"quote map %@ -> row=%ld sec=%ld verify fail", via, (long)ip.row, (long)ip.section]); ip = nil; }
    }
    if (!ip) { via = @"probe"; ip = WCGQuoteProbe(tv, idx, nodes.count, targetTime, svrId, &steps); }
    tv.contentOffset = saved;
    WCGDiagLog([NSString stringWithFormat:@"quote find idx=%ld nodes=%lu secs=%ld via=%@ steps=%d -> %@", (long)idx, (unsigned long)nodes.count, (long)tv.numberOfSections, via, steps,
        ip ? [NSString stringWithFormat:@"row=%ld sec=%ld", (long)ip.row, (long)ip.section] : @"none"]);   // 0.0-9
    return ip;
}
// 0.1-2w 第 9 项：给 @我提示用的「svrId → 行」（同快速定位：m_arrMessageNodeData 找下标 → 选择器 / 表格结构映射 + 核对 → 摸；返回前 contentOffset 放回原值）
NSIndexPath *WCGChatRowForSvrId(UIViewController *chatVC, UITableView *tv, long long svrId) {
    if (!chatVC || !tv || !svrId) return nil;
    return WCGQuoteFindRow(chatVC, tv, svrId);
}
// 0.1-2w：滚到那行之后闪一下（同快速定位）
void WCGChatFlashRow(UITableView *tv, NSIndexPath *ip) {
    if (tv && WCGQuoteIPValid(tv, ip)) WCGQuoteFlash(tv, ip);
}
// 0.0-7 r2：找到后先回到起点，再平滑滚过去，滚到再闪高亮
static void WCGQuoteAnimateTo(UITableView *tv, CGPoint from, CGPoint target, NSIndexPath *flashIP) {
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
        if (t && flashIP.section < t.numberOfSections && flashIP.row < [t numberOfRowsInSection:flashIP.section]) WCGQuoteFlash(t, flashIP);
    });
}
// 0.0-9：用户点之前看到的位置（按锚点消息重新算，加载了更早消息也对得上；锚点找不到用记下的 offset）
static CGPoint WCGQuoteOriginOffset(UIViewController *chatVC, UITableView *tv) {
    if (chatVC && gWCGQuoteAnchorSvrId) {
        NSIndexPath *aip = WCGQuoteFindRow(chatVC, tv, gWCGQuoteAnchorSvrId);
        if (aip) return CGPointMake(tv.contentOffset.x, [tv rectForRowAtIndexPath:aip].origin.y - gWCGQuoteAnchorY);
    }
    return gWCGQuoteReturnOffset;
}
// ---------- 0.0-9：搜索时的截图遮罩 + 顶部提示（点一下取消）----------
@interface WCGQuoteCoverTarget : NSObject
+ (instancetype)shared;
- (void)onCancel:(id)sender;
@end
static void WCGQuoteCoverRemove(void) {
    UIView *c = gWCGQuoteCover;
    gWCGQuoteCover = nil;
    if (!c) return;
    [UIView animateWithDuration:0.12 animations:^{ c.alpha = 0; } completion:^(__unused BOOL f) { [c removeFromSuperview]; }];
}
static void WCGQuoteCoverShow(UIViewController *chatVC, UITableView *tv) {
    [gWCGQuoteCover removeFromSuperview];
    UIView *host = chatVC.view;
    if (!host || !tv.window) return;
    CGRect tr = [tv convertRect:tv.bounds toView:host];
    UIImage *img = nil;
    @try {
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
        fmt.opaque = YES;   // 不透明：下面的表格怎么动都透不上来
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:host.bounds.size format:fmt];
        img = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
            [[UIColor systemBackgroundColor] setFill];
            UIRectFill(CGRectMake(0, 0, host.bounds.size.width, host.bounds.size.height));
            [host drawViewHierarchyInRect:host.bounds afterScreenUpdates:NO];
        }];
    } @catch (__unused NSException *e) { img = nil; }
    if (!img) return;
    UIView *cover = [[UIView alloc] initWithFrame:tr];
    cover.clipsToBounds = YES;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.frame = CGRectMake(-tr.origin.x, -tr.origin.y, host.bounds.size.width, host.bounds.size.height);
    [cover addSubview:iv];
    // 顶部小提示胶囊
    UIButton *hint = [UIButton buttonWithType:UIButtonTypeSystem];
    [hint setTitle:@"正在找原消息…" forState:UIControlStateNormal];
    hint.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    [hint setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    hint.backgroundColor = [[UIColor secondarySystemBackgroundColor] colorWithAlphaComponent:0.92];
    hint.layer.cornerRadius = 15;
    hint.layer.cornerCurve = kCACornerCurveContinuous;
    CGFloat hw = 132, top = MAX(8, tv.adjustedContentInset.top + 8);
    hint.frame = CGRectMake((tr.size.width - hw) / 2.0, top, hw, 30);
    [hint addTarget:[WCGQuoteCoverTarget shared] action:@selector(onCancel:) forControlEvents:UIControlEventTouchUpInside];
    [cover addSubview:hint];
    [cover addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[WCGQuoteCoverTarget shared] action:@selector(onCancel:)]];
    [host addSubview:cover];
    gWCGQuoteCover = cover;
}
static __weak UIViewController *gWCGQuoteRunVC = nil;
static __weak UITableView *gWCGQuoteRunTV = nil;
// 0.1-4b 第 5 项：每次点一行 `quote locate rounds= loads= ms= ok= why=`（rounds = 加载轮 + 追行轮，loads = 节点数 / 表格真的变多的次数）
static CFTimeInterval gQLT0 = 0;
static int gQLRounds = 0, gQLLoads = 0;
static NSString *gQLKick = nil;
static void WCGQuoteLocateLog(BOOL ok, NSString *why, int chaseRounds, int chaseLoads, NSString *dir) {
    WCGDiagLog([NSString stringWithFormat:@"quote locate rounds=%d loads=%d ms=%.0f ok=%d why=%@ dir=%@ kick=%@ jump=none", gQLRounds + chaseRounds, gQLLoads + chaseLoads,
        gQLT0 > 0 ? (CACurrentMediaTime() - gQLT0) * 1000.0 : -1.0, ok, why ?: @"-", dir, gQLKick ?: @"-"]);
}
@implementation WCGQuoteCoverTarget
+ (instancetype)shared { static WCGQuoteCoverTarget *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGQuoteCoverTarget new]; }); return s; }
- (void)onCancel:(id)sender {
    gWCGQuoteGen++;   // 正在跑的轮次看到代号变了就停
    WCGChaseCancel(@"quote");
    UITableView *tv = gWCGQuoteRunTV;
    if (tv) {
        [tv setContentOffset:tv.contentOffset animated:NO];
        tv.contentOffset = WCGQuoteOriginOffset(gWCGQuoteRunVC, tv);
    }
    WCGQuoteCoverRemove();
    WCGDiagLog(@"quote cancelled by user");   // 0.0-9
}
@end
// 0.0-9：找到：拿掉截图（下面已经放回用户原来看到的位置，看起来一样），再一次平滑滚过去 + 闪
// 0.1-4b 第 5 项：「滚过去」改成共用的 WCGChaseStart 行模式（src/ScrollChase.xm）：滚到原消息居中 → 停稳后再算行的位置（行高估算变了会漂）、漂了再滚 →
//   原消息那格在屏幕上、核对 svrId 是它、连着两次不动才闪；中途行号对不上 / 被挤出已加载范围 → 重新找 / 往更早那头装作拖完加载。≤25 轮 / 5 秒，手指碰到就停。
static void WCGQuoteChaseTo(UIViewController *chatVC, UITableView *tv, long long svrId, NSIndexPath *ip0, NSString *dirName, CGFloat (^wantY)(CGRect, UITableView *), BOOL flash, void (^fail)(void)) {
    WCGChaseSpec *sp = [WCGChaseSpec new];
    sp.slot = @"quote";
    sp.tv = tv;
    sp.mode = 1;
    sp.dir = [dirName isEqualToString:@"back"] ? 1 : -1;
    sp.maxRounds = 25;
    sp.maxSec = 5.0;
    sp.growWait = 0.5;
    sp.cachedIP = ip0;
    __weak UIViewController *wvc = chatVC;
    __weak UITableView *wtv = tv;
    sp.find = ^NSIndexPath *{ UIViewController *vc = wvc; UITableView *t = wtv; return (vc && t) ? WCGQuoteFindRow(vc, t, svrId) : nil; };
    sp.isTarget = ^BOOL(NSIndexPath *ip) { UITableView *t = wtv; long long v = t ? WCGQuoteSvrIdAtRow(t, ip) : 0; return v == 0 || v == svrId; };   // 读不到（不是消息格）不当错
    sp.wantY = wantY;
    __weak WCGChaseSpec *wsp = sp;
    sp.done = ^(BOOL ok, NSIndexPath *ip, NSString *why, __unused double ms) {
        WCGChaseSpec *x = wsp;
        WCGQuoteLocateLog(ok, why, x.rounds, x.loads, dirName);
        UITableView *t = wtv;
        if (ok && flash && t && ip) WCGQuoteFlash(t, ip);
        if (!ok && fail && ![why isEqualToString:@"user"] && ![why isEqualToString:@"superseded"]) fail();
    };
    WCGChaseStart(sp);
}
static void WCGQuoteFinish(UIViewController *chatVC, UITableView *tv, NSIndexPath *ip, long long svrId) {
    CGPoint from = WCGQuoteOriginOffset(chatVC, tv);
    tv.contentOffset = from;
    [tv layoutIfNeeded];
    WCGQuoteCoverRemove();
    WCGQuoteChaseTo(chatVC, tv, svrId, ip, @"quote", nil, YES, nil);
}
// 「回原位」：按记下的那条引用消息重新找行，滚回它当时在屏幕上的高度（加载了更早消息也不会错）
// 0.1-4b 第 5 项：同一个追行（往更新的方向加载），锚点那条回到它当时在屏幕上的高度；追不到 → 用记下的 offset
BOOL WCGQuoteReturnToAnchor(void) {
    UITableView *tv = gWCGQuoteTable;
    UIViewController *chatVC = gWCGQuoteChatVC;
    if (!tv) return NO;
    gQLT0 = CACurrentMediaTime(); gQLRounds = 0; gQLLoads = 0; gQLKick = nil;
    if (!chatVC || !gWCGQuoteAnchorSvrId) {
        WCGDiagLog(@"quote return: anchor not found, use offset");
        WCGQuoteAnimateTo(tv, tv.contentOffset, gWCGQuoteReturnOffset, nil);
        return YES;
    }
    CGFloat ay = gWCGQuoteAnchorY;
    CGPoint fallback = gWCGQuoteReturnOffset;
    __weak UITableView *wtv = tv;
    WCGQuoteChaseTo(chatVC, tv, gWCGQuoteAnchorSvrId, nil, @"back", ^CGFloat(CGRect rr, __unused UITableView *t) { return rr.origin.y - ay; }, NO, ^{
        UITableView *t = wtv;
        if (t) WCGQuoteAnimateTo(t, t.contentOffset, fallback, nil);
    });
    return YES;
}
// 0.0-9：触发微信加载更早消息：推到顶 + 假装滚动 / 拖完；聊天页上能找到的「加载更多」方法（只认无参数、无返回值的，名字是猜的）也调一下
static NSString *WCGQuoteKickLoad(UIViewController *chatVC, UITableView *tv) {
    [tv setContentOffset:CGPointMake(tv.contentOffset.x, -tv.adjustedContentInset.top) animated:NO];
    NSMutableArray *used = [NSMutableArray arrayWithObject:@"top"];
    WCGScrollNudge(tv);   // 0.1-4b：共用（WillBeginDragging / DidScroll / DidEndDragging:NO / DidEndDecelerating，delegate 响应才调）
    for (NSString *nm in @[@"loadMoreMessage", @"loadMoreMessages", @"onLoadMoreMessage", @"loadMoreHistoryMessage", @"tryLoadMoreMessage", @"loadPreviousMessages"]) {
        SEL sel = NSSelectorFromString(nm);
        Method m = class_getInstanceMethod([chatVC class], sel);
        if (!m || method_getNumberOfArguments(m) != 2) continue;
        char rt[8] = {0}; method_getReturnType(m, rt, sizeof(rt));
        if (rt[0] != 'v') continue;
        @try { ((void (*)(id, SEL))objc_msgSend)(chatVC, sel); [used addObject:nm]; } @catch (__unused NSException *e) {}
        break;   // 只调第一个找到的
    }
    return [used componentsJoinedByString:@"+"];
}
// 0.0-9：一轮：找；没加载就触发加载，然后 0.15 秒一次看节点数有没有变多（每轮最多等 2.5 秒）
static void WCGQuoteRound(UIViewController *chatVC, UITableView *tv, long long svrId, unsigned int referTime, NSInteger gen, int round, int cap, int stuck, CFTimeInterval t0) {
    if (gen != gWCGQuoteGen) return;
    NSIndexPath *ip = WCGQuoteFindRow(chatVC, tv, svrId);
    if (ip) {
        WCGDiagLog([NSString stringWithFormat:@"quote found rounds=%d time=%.2fs", round, CACurrentMediaTime() - t0]);   // 0.0-9
        gQLRounds = round;
        WCGQuoteFinish(chatVC, tv, ip, svrId);
        return;
    }
    NSArray *nodes = WCGQuoteNodes(chatVC);
    unsigned int oldest = WCGQuoteOldestTime(nodes);
    BOOL passed = referTime && oldest && oldest + 1 < referTime && round > 0;   // 已加载到比原消息还早，仍没有：多半被删了
    if (round >= cap || stuck >= 2 || passed) {
        WCGDiagLog([NSString stringWithFormat:@"quote give up rounds=%d cap=%d stuck=%d passed=%d nodes=%lu time=%.2fs", round, cap, stuck, passed, (unsigned long)nodes.count, CACurrentMediaTime() - t0]);   // 0.0-9
        tv.contentOffset = WCGQuoteOriginOffset(chatVC, tv);
        WCGQuoteCoverRemove();
        gQLRounds = round;
        WCGQuoteLocateLog(NO, stuck >= 2 ? @"oldest" : (passed ? @"deleted" : @"cap"), 0, 0, @"quote");
        WCGShowToast(stuck >= 2 ? @"已经到最早的消息了，没找到原消息" : (passed ? @"原消息可能已被删除" : @"原消息太早了，没找到"));
        return;
    }
    NSUInteger before = nodes.count;
    NSString *how = WCGQuoteKickLoad(chatVC, tv);
    if (round == 0) gQLKick = how;
    if (round == 0) WCGDiagLog([NSString stringWithFormat:@"quote load kick=%@ nodes=%lu cap=%d", how, (unsigned long)before, cap]);   // 0.0-9
    __weak UIViewController *wvc = chatVC; __weak UITableView *wtv = tv;
    __block int polls = 0;
    __block void (^poll)(void) = nil;
    void (^pollBody)(void) = ^{
        UIViewController *vc = wvc; UITableView *t = wtv;
        if (!vc || !t || gen != gWCGQuoteGen) { poll = nil; WCGQuoteCoverRemove(); return; }
        NSUInteger now = WCGQuoteNodes(vc).count;
        polls++;
        if (now > before || polls >= 17) {   // 变多了，或这轮超时（约 2.5 秒）
            if (now > before) gQLLoads++;
            void (^keep)(void) = poll; poll = nil; (void)keep;
            WCGQuoteRound(vc, t, svrId, referTime, gen, round + 1, cap, now > before ? 0 : stuck + 1, t0);
            return;
        }
        if (polls % 4 == 0) WCGQuoteKickLoad(vc, t);   // 还没动静，再推一下
        void (^next)(void) = poll;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), next);
    };
    poll = pollBody;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), pollBody);
}
// 0.0-9：轮数上限按时间差算：每差 6 小时多 1 轮，8～60
static int WCGQuoteRoundCap(unsigned int referTime, unsigned int oldest) {
    if (!referTime || !oldest) return 30;
    if (referTime >= oldest) return 8;
    double hours = (double)(oldest - referTime) / 3600.0;
    return (int)MIN(60, MAX(8, 8 + ceil(hours / 6.0)));
}
static void WCGQuoteLoadAndFind(UIViewController *chatVC, UITableView *tv, long long svrId, unsigned int referTime) {
    NSInteger gen = ++gWCGQuoteGen;
    gWCGQuoteRunVC = chatVC; gWCGQuoteRunTV = tv;
    CFTimeInterval t0 = CACurrentMediaTime();
    gQLT0 = t0; gQLRounds = 0; gQLLoads = 0; gQLKick = nil;
    NSArray *nodes = WCGQuoteNodes(chatVC);
    unsigned int t = 0;
    if (nodes && WCGQuoteNodeIndex(nodes, svrId, &t) >= 0) {
        // 已加载：直接找（摸的话也是同步的，同一帧里放回原位，不用盖截图）
        NSIndexPath *ip = WCGQuoteFindRow(chatVC, tv, svrId);
        if (ip) { WCGDiagLog(@"quote found rounds=0 loaded"); WCGQuoteFinish(chatVC, tv, ip, svrId); return; }
    }
    int cap = WCGQuoteRoundCap(referTime, WCGQuoteOldestTime(nodes));
    WCGQuoteCoverShow(chatVC, tv);
    WCGQuoteRound(chatVC, tv, svrId, referTime, gen, 0, cap, 0, t0);
}
// 0.0-9：引用 XML 里的原消息时间（refermsg/createtime），算轮数用
static unsigned int WCGQuoteReferTime(UIView *cellView) {
    CMessageWrap *wrap = WCGWrapForCellView(cellView);
    NSString *content = nil;
    @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    if (![content isKindOfClass:[NSString class]]) return 0;
    NSString *refer = WCGXMLFirstTag(content, @"refermsg");
    return (unsigned int)[WCGXMLFirstTag(refer ?: @"", @"createtime") longLongValue];
}
void WCGQuoteLocate(UIView *cellView) {
    long long svrId = WCGQuoteReferSvrId(cellView);
    UIViewController *chatVC = nil;
    UITableView *tv = nil;
    for (UIView *v = cellView; v; v = v.superview) {
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    }
    chatVC = WCGChatVCOfView(cellView);   // 0.1-2n：共用
    unsigned int referTime = WCGQuoteReferTime(cellView);
    WCGDiagLog([NSString stringWithFormat:@"quote locate svrId=%lld vc=%d tv=%d referTime=%u", svrId, chatVC != nil, tv != nil, referTime]);
    if (!svrId || !chatVC || !tv) { WCGShowToast(@"没找到被引用的消息"); return; }
    WCGQuoteTapWillJump(cellView);   // 记下位置 + 出「回原位」
    WCGQuoteLoadAndFind(chatVC, tv, svrId, referTime);
}

%hook CommonMessageCellView
- (void)handleTapReferMessage {
    if (!WCGQuoteLocateEnabled()) { %orig; return; }
    @try { WCGQuoteLocate(self); } @catch (__unused NSException *e) { %orig; }
}
%end
