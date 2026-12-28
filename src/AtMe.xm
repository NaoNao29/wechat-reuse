// WCGlow · AtMe
// 0.1-2w 第 9 项：新开关「@我提示」（tag 78，WCGlowAtMe，默认关）。参考截图 27051：群聊右下一个液态玻璃胶囊「@昵称 艾特你」。
//   • 只在群聊（WCGSortChatNameForVC 以 @chatroom 结尾）。
//   • 哪些消息 @了我：只用证实过的字段。消息列表 = 聊天页 m_arrMessageNodeData（快速定位一直靠它，设备诊断 `quote find … via=sections`），
//     每个节点 WCGWrapFromObject → CMessageWrap。「@了谁」= CMessageWrap 的 m_nsMsgSource 里 <atuserlist>（微信 msgsource 的公开格式），
//     这个字段本地代码 / 诊断里还没证实过 → 运行时先核对（ivar m_nsMsgSource / _m_nsMsgSource 类型是对象，或无参返回对象的同名 getter；值是 NSString），
//     （0.1-3a：一次性 `atme dump` 已删，字段已证实）；
//     没有这个 ivar → 只记 `atme field missing cls=`，整个进程不再扫、不显示（什么都不改）。
//     自己 = WCGMyUserName（退群监控已证实的 m_nsUsrName）；atuserlist 按逗号分开、去空白后有自己 = @我；自己发的不算；「@所有人」不算。
//   • 「已处理」= 点按钮跳过去的，或者这条消息的 cell 在屏幕上出现过（看到了），按 svrId（m_n64MesSvrID）记在进程内。
//   • 胶囊：有没处理的 @我 消息时显示，字 =「@<最新那条的发送人名字> 艾特你」（发送人 = m_nsRealChatUsr，没有就用内容开头「wxid:\n」；
//     名字 = WCGContactDisplayName，同退群提示）。位置：右边和加号对齐，底边在「回到最新消息」按钮上面 8pt（按钮没显示 = 输入栏上边往上 10pt），
//     碰到微信「N条新消息」胶囊就再往上让。
//   • 点胶囊：第一次跳之前记下表格 contentOffset；跳到最新一条没处理的 @我（行号 = WCGChatRowForSvrId，快速定位同一套映射 + 核对），滚到中间 + 闪一下；
//     再点 = 下一条更早的。映射不出来（不在已加载的表格里）→ 滚到最上面那行，记 `atme target not loaded svr=`。跳过之后出一个玻璃胶囊「回到原位」
//     （胶囊上面），点了平滑滚回记下的位置；30 秒没再跳自动收起。
//   诊断前缀 `atme`：`atme field missing` / `atme field ok`（一次）、`atme scan room= nodes= hits= pending=`（变了才记，≤100）、
//     `atme jump svr= row= left=`、`atme target not loaded svr=`、`atme back`（各 ≤20）。

#import "WCG.h"

static BOOL WCGAtMeRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyAtMe]; }
BOOL WCGAtMeEnabled(void) { WCG_PREF_CACHED(BOOL, WCGAtMeRead()); }

@interface WCGAtMeState : NSObject
@property (nonatomic, weak) UIViewController *vc;
@property (nonatomic, weak) UITableView *table;
@property (nonatomic, strong) UIButton *pill;
@property (nonatomic, strong) UILabel *pillLabel;
@property (nonatomic, strong) UIButton *back;
@property (nonatomic, copy) NSArray<NSDictionary *> *hits;   // 老 → 新：@{s: svrId, u: 发送人}
@property (nonatomic, assign) NSUInteger scannedN;
@property (nonatomic, weak) id scannedFirst;
@property (nonatomic, weak) id scannedLast;
@property (nonatomic, assign) CFTimeInterval scanAt, seenAt, backAt;
@property (nonatomic, assign) BOOL hasSaved;
@property (nonatomic, assign) CGPoint saved;
@property (nonatomic, assign) int isGroup;   // 0 没查 / 1 群 / -1 不是
@property (nonatomic, copy) NSString *room;
@property (nonatomic, copy) NSString *lastLog;
@property (nonatomic, strong) NSMutableIndexSet *listIdx;   // 0.1-2z：带 atuserlist 的节点下标（增量扫描用）
@property (nonatomic, copy) NSString *pillWText;            // 0.1-2z：上次量宽的字
@property (nonatomic, assign) CGFloat pillW;
@end
NSMutableSet<NSNumber *> *gWCGAtMeHandled = nil;   // 进程内：处理过的 @我 消息 svrId
// 0.1-4f 第 4 项：已处理的 svrId 按群存进 NSUserDefaults（WCGlowAtMeHandled：群 id → svrId 数组，每群留最新 300 个；最多 100 个群，
//   WCGlowAtMeHandledOrder 记最近用过的顺序，超了丢最久没用的）。进这个群第一次扫描时读进内存集合（`atme handled loaded room= n=`，变了才记）；
//   标记时加进内存并在 1 秒后合并写一次。重启微信后点过 / 看过的 @ 不再出来。
static NSString *const kWCGAtMeHandledKey = @"WCGlowAtMeHandled";
static NSString *const kWCGAtMeHandledOrderKey = @"WCGlowAtMeHandledOrder";
static NSMutableDictionary<NSString *, NSMutableArray *> *gWCGAtMeStore = nil;   // 群 → svrId（老 → 新）
static NSMutableArray<NSString *> *gWCGAtMeOrder = nil;                           // 最久 → 最近
static NSMutableSet<NSString *> *gWCGAtMeLoadedRooms = nil;
static BOOL gWCGAtMeSaveQueued = NO;
static void WCGAtMeStoreInit(void) {
    if (gWCGAtMeStore) return;
    gWCGAtMeStore = [NSMutableDictionary dictionary];
    gWCGAtMeOrder = [NSMutableArray array];
    gWCGAtMeLoadedRooms = [NSMutableSet set];
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSDictionary *saved = [d objectForKey:kWCGAtMeHandledKey];
    if ([saved isKindOfClass:[NSDictionary class]]) for (NSString *k in saved) {
        NSArray *a = saved[k];
        if (![k isKindOfClass:[NSString class]] || ![a isKindOfClass:[NSArray class]]) continue;
        NSMutableArray *m = [NSMutableArray array];
        for (id x in a) if ([x isKindOfClass:[NSNumber class]]) [m addObject:x];
        gWCGAtMeStore[k] = m;
    }
    NSArray *ord = [d objectForKey:kWCGAtMeHandledOrderKey];
    if ([ord isKindOfClass:[NSArray class]]) for (id k in ord) if ([k isKindOfClass:[NSString class]] && gWCGAtMeStore[k] && ![gWCGAtMeOrder containsObject:k]) [gWCGAtMeOrder addObject:k];
    for (NSString *k in gWCGAtMeStore) if (![gWCGAtMeOrder containsObject:k]) [gWCGAtMeOrder insertObject:k atIndex:0];
}
static void WCGAtMeSaveSoon(void) {
    if (gWCGAtMeSaveQueued) return;
    gWCGAtMeSaveQueued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        gWCGAtMeSaveQueued = NO;
        @try {
            while (gWCGAtMeOrder.count > 100) { [gWCGAtMeStore removeObjectForKey:gWCGAtMeOrder[0]]; [gWCGAtMeOrder removeObjectAtIndex:0]; }
            NSMutableDictionary *out = [NSMutableDictionary dictionary];
            for (NSString *k in gWCGAtMeStore) out[k] = [gWCGAtMeStore[k] copy];
            NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
            [d setObject:out forKey:kWCGAtMeHandledKey];
            [d setObject:[gWCGAtMeOrder copy] forKey:kWCGAtMeHandledOrderKey];
        } @catch (__unused NSException *e) {}
    });
}
// 进群第一次：存着的 svrId 读进内存集合
static void WCGAtMeLoadRoom(NSString *room) {
    if (!room.length) return;
    WCGAtMeStoreInit();
    if ([gWCGAtMeLoadedRooms containsObject:room]) return;
    [gWCGAtMeLoadedRooms addObject:room];
    if (!gWCGAtMeHandled) gWCGAtMeHandled = [NSMutableSet set];
    NSArray *a = gWCGAtMeStore[room];
    if (a.count) [gWCGAtMeHandled addObjectsFromArray:a];
    if (WCGDiagChanged([@"atme.loaded." stringByAppendingString:room], [NSString stringWithFormat:@"%lu", (unsigned long)a.count]))
        WCGDiagLog([NSString stringWithFormat:@"atme handled loaded room=%@ n=%lu", room, (unsigned long)a.count]);
}
static void WCGAtMeMarkHandled(NSString *room, NSNumber *svr) {
    if (!svr) return;
    if (!gWCGAtMeHandled) gWCGAtMeHandled = [NSMutableSet set];
    if ([gWCGAtMeHandled containsObject:svr]) return;
    [gWCGAtMeHandled addObject:svr];
    if (!room.length) return;
    WCGAtMeStoreInit();
    NSMutableArray *a = gWCGAtMeStore[room];
    if (!a) { a = [NSMutableArray array]; gWCGAtMeStore[room] = a; }
    if (![a containsObject:svr]) [a addObject:svr];
    if (a.count > 300) [a removeObjectsInRange:NSMakeRange(0, a.count - 300)];
    [gWCGAtMeOrder removeObject:room];
    [gWCGAtMeOrder addObject:room];
    WCGAtMeSaveSoon();
}
@implementation WCGAtMeState
- (void)wcgPillTap {
    [self wcgJump];
}
- (void)wcgJump {
    @try {
        UIViewController *vc = self.vc;
        UITableView *tv = self.table;
        if (!vc || !tv) return;
        NSDictionary *target = nil;
        NSUInteger left = 0;
        for (NSDictionary *h in [self.hits reverseObjectEnumerator]) {
            if ([gWCGAtMeHandled containsObject:h[@"s"]]) continue;
            if (!target) target = h; else left++;
        }
        if (!target) return;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        if (!self.hasSaved) { self.hasSaved = YES; self.saved = tv.contentOffset; }
        WCGAtMeMarkHandled(self.room, target[@"s"]);   // 0.1-4f：存下来
        long long svr = [target[@"s"] longLongValue];
        NSIndexPath *ip = WCGChatRowForSvrId(vc, tv, svr);
        static int nj = 0;
        if (ip) {
            [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
            __weak UITableView *wtv = tv;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ UITableView *t = wtv; if (t) WCGChatFlashRow(t, ip); });
            if (nj++ < 20) WCGDiagLog([NSString stringWithFormat:@"atme jump svr=%lld row=%ld/%ld left=%lu", svr, (long)ip.section, (long)ip.row, (unsigned long)left]);
        } else {
            for (NSInteger s = 0; s < tv.numberOfSections; s++) {
                if ([tv numberOfRowsInSection:s] <= 0) continue;
                [tv scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:s] atScrollPosition:UITableViewScrollPositionTop animated:YES];
                break;
            }
            if (nj++ < 20) WCGDiagLog([NSString stringWithFormat:@"atme target not loaded svr=%lld left=%lu", svr, (unsigned long)left]);
        }
        self.backAt = CACurrentMediaTime();
    } @catch (__unused NSException *e) {}
}
- (void)wcgBackTap {
    @try {
        UITableView *tv = self.table;
        if (tv && self.hasSaved) {
            CGFloat minY = -tv.adjustedContentInset.top;
            CGFloat maxY = MAX(minY, tv.contentSize.height - tv.bounds.size.height + tv.adjustedContentInset.bottom);
            CGPoint p = self.saved;
            p.y = MIN(MAX(p.y, minY), maxY);
            [tv setContentOffset:p animated:YES];
        }
        self.hasSaved = NO;
        static int nb = 0;
        if (nb++ < 20) WCGDiagLog(@"atme back");
    } @catch (__unused NSException *e) {}
}
@end

static char kWCGAtMeStateKey;   // 聊天页上：WCGAtMeState
static int gWCGAtMeField = 0;   // 0 没查 / 1 有 m_nsMsgSource / -1 没有

static UIButton *WCGAtMeCapsule(NSInteger tag, NSString *text, UILabel **labelOut, id target, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = tag;
    b.frame = CGRectMake(0, 0, 120, 40);   // 0.1-2x：高 40 / 圆角 20，和微信「N条新消息」胶囊一样
    b.alpha = 0; b.hidden = YES;
    UIVisualEffect *eff = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
    UIVisualEffectView *g = [[UIVisualEffectView alloc] initWithEffect:eff];
    g.frame = b.bounds;
    g.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    g.userInteractionEnabled = NO;
    g.clipsToBounds = YES;
    g.layer.cornerRadius = 20;
    g.layer.cornerCurve = kCACornerCurveContinuous;
    [b addSubview:g];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectInset(b.bounds, 14, 0)];
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    l.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    l.textColor = [UIColor labelColor];
    l.textAlignment = NSTextAlignmentCenter;
    l.lineBreakMode = NSLineBreakByTruncatingMiddle;
    l.userInteractionEnabled = NO;
    l.text = text;
    [b addSubview:l];
    b.layer.shadowColor = [UIColor blackColor].CGColor;
    b.layer.shadowOpacity = 0.12;
    b.layer.shadowRadius = 8;
    b.layer.shadowOffset = CGSizeMake(0, 2);
    b.accessibilityLabel = text;
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    WCGPressAnimAttach(b, @[b]);
    if (labelOut) *labelOut = l;
    return b;
}
static void WCGAtMeShow(UIButton *b, BOOL show, UIView *host) {
    BOOL shown = !b.hidden && b.userInteractionEnabled;
    if (show == shown) return;
    if (show) {
        [host bringSubviewToFront:b];
        b.hidden = NO;
        b.userInteractionEnabled = YES;
        [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ b.alpha = 1; } completion:nil];
    } else {
        b.userInteractionEnabled = NO;
        [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ b.alpha = 0; } completion:^(BOOL fin) { if (fin && !b.userInteractionEnabled) b.hidden = YES; }];
    }
}
void WCGAtMeRemove(UIViewController *vc) {
    WCGAtMeState *st = vc ? objc_getAssociatedObject(vc, &kWCGAtMeStateKey) : nil;
    if (!st) return;
    [st.pill removeFromSuperview];
    [st.back removeFromSuperview];
    objc_setAssociatedObject(vc, &kWCGAtMeStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// ---- 字段 ----
// m_nsMsgSource：先认 ivar（m_nsMsgSource / _m_nsMsgSource，类型是对象），再认同名 getter（无参、返回对象）；都没有 = *has NO
static NSString *WCGAtMeSrcOf(id wrap, BOOL *has) {
    *has = NO;
    for (NSString *n in @[@"m_nsMsgSource", @"_m_nsMsgSource"]) {
        Ivar iv = class_getInstanceVariable(object_getClass(wrap), n.UTF8String);
        const char *t = iv ? ivar_getTypeEncoding(iv) : NULL;
        if (!(t && t[0] == '@')) continue;
        *has = YES;
        id v = nil;
        @try { v = object_getIvar(wrap, iv); } @catch (__unused NSException *e) { v = nil; }
        return [v isKindOfClass:[NSString class]] ? v : nil;
    }
    SEL sel = NSSelectorFromString(@"m_nsMsgSource");
    Method m = class_getInstanceMethod(object_getClass(wrap), sel);
    if (m && method_getNumberOfArguments(m) == 2) {
        char rt[8] = {0};
        method_getReturnType(m, rt, sizeof(rt));
        if (rt[0] == '@') {
            *has = YES;
            id v = nil;
            @try { v = ((id (*)(id, SEL))objc_msgSend)(wrap, sel); } @catch (__unused NSException *e) { v = nil; }
            return [v isKindOfClass:[NSString class]] ? v : nil;
        }
    }
    return nil;
}
static NSString *WCGAtMeStr(id wrap, NSString *key) {
    if (!class_getInstanceVariable(object_getClass(wrap), key.UTF8String) && ![wrap respondsToSelector:NSSelectorFromString(key)]) return nil;
    id v = nil;
    @try { v = [wrap valueForKey:key]; } @catch (__unused NSException *e) { v = nil; }
    return [v isKindOfClass:[NSString class]] ? v : nil;
}
static BOOL WCGAtMeListHas(NSString *src, NSString *me) {
    NSRange a = [src rangeOfString:@"<atuserlist>"];
    if (a.location == NSNotFound) return NO;
    NSUInteger s0 = NSMaxRange(a);
    NSRange b = [src rangeOfString:@"</atuserlist>" options:0 range:NSMakeRange(s0, src.length - s0)];
    if (b.location == NSNotFound) return NO;
    NSString *list = [src substringWithRange:NSMakeRange(s0, b.location - s0)];
    list = [[list stringByReplacingOccurrencesOfString:@"<![CDATA[" withString:@""] stringByReplacingOccurrencesOfString:@"]]>" withString:@""];
    for (NSString *p in [list componentsSeparatedByString:@","]) {
        NSString *t = [p stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length && [t isEqualToString:me]) return YES;
    }
    return NO;
}
static NSString *WCGAtMeSender(id wrap) {
    NSString *u = WCGAtMeStr(wrap, @"m_nsRealChatUsr");
    if (u.length && ![u hasSuffix:@"@chatroom"]) return u;
    NSString *c = WCGAtMeStr(wrap, @"m_nsContent");
    NSRange nl = c ? [c rangeOfString:@":\n"] : NSMakeRange(NSNotFound, 0);
    if (nl.location != NSNotFound && nl.location > 0 && nl.location < 64) return [c substringToIndex:nl.location];
    return nil;
}
static void WCGAtMeScan(WCGAtMeState *st) {
    if (gWCGAtMeField < 0) return;
    UIViewController *vc = st.vc;
    NSArray *nodes = nil;
    @try { nodes = [vc valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) { nodes = nil; }
    if (![nodes isKindOfClass:[NSArray class]]) return;
    if (nodes.count == st.scannedN && nodes.firstObject == st.scannedFirst && nodes.lastObject == st.scannedLast) return;
    NSString *me = WCGMyUserName();
    if (!me.length) { WCGDiagOnChange(@"atme no self", nil); return; }
    // 0.1-2z 第 4 项：只是在后面加了新节点（第一个、上次最后一个都还是同一个对象、在同一位置）→ 只扫新节点 + 上次最后 8 个（兜底后填的字段），
    //   前面的命中 / 带列表下标原样留着；其他变化（前面插入历史、删除、对象换了）照旧全扫。命中 / 已处理集合语义不变。
    NSUInteger start = 0;
    NSUInteger oldN = st.scannedN;
    id oldFirst = st.scannedFirst, oldLast = st.scannedLast;
    BOOL incr = oldN && st.listIdx && oldFirst && oldLast && nodes.count > oldN && nodes.firstObject == oldFirst && nodes[oldN - 1] == oldLast;
    st.scannedN = nodes.count; st.scannedFirst = nodes.firstObject; st.scannedLast = nodes.lastObject;
    NSMutableArray *hits = [NSMutableArray array];
    if (incr) {
        start = oldN > 8 ? oldN - 8 : 0;
        for (NSDictionary *h in st.hits) if ([h[@"i"] unsignedIntegerValue] < start) [hits addObject:h];
        [st.listIdx removeIndexesInRange:NSMakeRange(start, NSUIntegerMax - start)];
    } else st.listIdx = [NSMutableIndexSet indexSet];
    for (NSUInteger ni = start; ni < nodes.count; ni++) {
        id node = nodes[ni];
        CMessageWrap *w = WCGWrapFromObject(node);
        if (!w) continue;
        BOOL has = NO;
        NSString *src = WCGAtMeSrcOf(w, &has);
        if (!has) { gWCGAtMeField = -1; WCGDiagLog([NSString stringWithFormat:@"atme field missing cls=%@ (m_nsMsgSource)", NSStringFromClass(object_getClass(w))]); st.hits = @[]; return; }
        if (!src || [src rangeOfString:@"atuserlist"].location == NSNotFound) continue;
        [st.listIdx addIndex:ni];
        if (gWCGAtMeField == 0) { gWCGAtMeField = 1; WCGDiagLog(@"atme field ok m_nsMsgSource atuserlist seen"); }
        NSString *from = WCGAtMeStr(w, @"m_nsFromUsr");
        NSString *sender = WCGAtMeSender(w);
        if ([from isEqualToString:me] || [sender isEqualToString:me]) continue;
        if (!WCGAtMeListHas(src, me)) continue;
        long long svr = 0;
        @try { svr = [[w valueForKey:@"m_n64MesSvrID"] longLongValue]; } @catch (__unused NSException *e) { svr = 0; }
        if (!svr) continue;
        [hits addObject:@{@"s": @(svr), @"u": sender ?: @"", @"i": @(ni)}];
    }
    st.hits = hits;
    NSUInteger pending = 0;
    for (NSDictionary *h in hits) if (![gWCGAtMeHandled containsObject:h[@"s"]]) pending++;
    NSUInteger withList = st.listIdx.count;
    // 0.1-2z：只在 lists / hits / pending 变了时记（nodes 每来一条消息都变，不再单独触发一行）
    NSString *key = [NSString stringWithFormat:@"%@|%lu|%lu|%lu", st.room ?: @"-", (unsigned long)withList, (unsigned long)hits.count, (unsigned long)pending];
    static int ns = 0;
    if (![key isEqualToString:st.lastLog] && ns < 100) { ns++; st.lastLog = key; WCGDiagLog([NSString stringWithFormat:@"atme scan room=%@ nodes=%lu lists=%lu hits=%lu pending=%lu%@", st.room ?: @"-", (unsigned long)nodes.count, (unsigned long)withList, (unsigned long)hits.count, (unsigned long)pending, incr ? @" incr=1" : @""]); }
}
// 屏幕上看得见的 @我 消息 = 已处理
static void WCGAtMeMarkSeen(WCGAtMeState *st) {
    UITableView *tv = st.table;
    if (!tv || !st.hits.count) return;
    NSMutableSet *want = [NSMutableSet set];
    for (NSDictionary *h in st.hits) if (![gWCGAtMeHandled containsObject:h[@"s"]]) [want addObject:h[@"s"]];
    if (!want.count) return;
    CGRect vis = tv.bounds;
    for (UITableViewCell *c in tv.visibleCells) {
        if (!CGRectIntersectsRect(c.frame, vis)) continue;
        UIView *cv = WCGFindMsgCellViewIn(c.contentView, 5);
        CMessageWrap *w = cv ? WCGWrapForCellView(cv) : nil;
        if (!w) continue;
        long long svr = 0;
        @try { svr = [[w valueForKey:@"m_n64MesSvrID"] longLongValue]; } @catch (__unused NSException *e) { svr = 0; }
        if (svr && [want containsObject:@(svr)]) WCGAtMeMarkHandled(st.room, @(svr));   // 0.1-4f：存下来
    }
}

void WCGAtMeLayout(UIViewController *vc, UITableView *tv, CGFloat bottomY, CGFloat right, CGFloat (^between)(CGFloat y)) {
    if (!vc.isViewLoaded) { if (between) between(bottomY); return; }
    if (!WCGAtMeEnabled()) { WCGAtMeRemove(vc); if (between) between(bottomY); return; }
    if (!gWCGAtMeHandled) gWCGAtMeHandled = [NSMutableSet set];
    WCGAtMeState *st = objc_getAssociatedObject(vc, &kWCGAtMeStateKey);
    if (!st) {
        st = [WCGAtMeState new];
        st.vc = vc;
        objc_setAssociatedObject(vc, &kWCGAtMeStateKey, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (st.isGroup == 0) {
        NSString *g = nil;
        @try { g = WCGSortChatNameForVC(vc); } @catch (__unused NSException *e) { g = nil; }
        st.isGroup = [g hasSuffix:@"@chatroom"] ? 1 : -1;
        st.room = g;
    }
    if (st.isGroup < 0) { if (between) between(bottomY); return; }   // 0.1-2y：单聊也放新消息胶囊
    st.table = tv;
    UIView *iv = vc.view;
    CFTimeInterval now = CACurrentMediaTime();
    @try { WCGAtMeLoadRoom(st.room); } @catch (__unused NSException *e) {}   // 0.1-4f：一个群只读一次
    if (now - st.scanAt >= 0.5) { st.scanAt = now; @try { WCGAtMeScan(st); } @catch (__unused NSException *e) {} }
    if (now - st.seenAt >= 0.3) { st.seenAt = now; @try { WCGAtMeMarkSeen(st); } @catch (__unused NSException *e) {} }
    NSDictionary *newest = nil;
    for (NSDictionary *h in [st.hits reverseObjectEnumerator]) if (![gWCGAtMeHandled containsObject:h[@"s"]]) { newest = h; break; }
    // 胶囊
    if (!st.pill) { UILabel *l = nil; st.pill = WCGAtMeCapsule(kWCGTagAtMeBtn, @"@ 艾特你", &l, st, @selector(wcgPillTap)); st.pillLabel = l; }
    if (st.pill.superview != iv) [iv addSubview:st.pill];
    CGFloat y = bottomY;
    if (newest) {
        NSString *name = nil;
        NSString *u = newest[@"u"];
        if (u.length) name = WCGContactDisplayName(u);
        if (name.length > 10) name = [[name substringToIndex:10] stringByAppendingString:@"…"];
        NSString *text = [NSString stringWithFormat:@"@%@ 艾特你", name.length ? name : @"有人"];
        if (![st.pillLabel.text isEqualToString:text]) { st.pillLabel.text = text; st.pill.accessibilityLabel = text; }
        if (![st.pillWText isEqualToString:text]) { st.pillWText = text; st.pillW = MIN(240, ceil([text sizeWithAttributes:@{NSFontAttributeName: st.pillLabel.font}].width) + 32); }   // 0.1-2z：字没变不再量（字体固定 15 Medium）
        CGFloat w = st.pillW;
        CGRect r = CGRectMake(round(right - w), round(y - 40), w, 40);
        if (!CGRectEqualToRect(st.pill.frame, r)) { if (st.pill.alpha < 0.01) [UIView performWithoutAnimation:^{ st.pill.frame = r; }]; else st.pill.frame = r; }
        y = CGRectGetMinY(r) - 8;
    }
    BOOL atShow = newest != nil && y > iv.safeAreaInsets.top + 60;
    WCGAtMeShow(st.pill, atShow, iv);
    if (!atShow) y = bottomY;   // 0.1-2y：@我胶囊不显示 → 新消息胶囊占它的位置
    if (between) y = between(y);
    // 回到原位
    BOOL wantBack = st.hasSaved && now - st.backAt < 30;
    if (st.hasSaved && !wantBack) st.hasSaved = NO;
    if (wantBack && !st.back) st.back = WCGAtMeCapsule(kWCGTagAtMeBack, @"回到原位", NULL, st, @selector(wcgBackTap));
    if (st.back) {
        if (st.back.superview != iv) [iv addSubview:st.back];
        CGFloat w = 104;
        CGRect r = CGRectMake(round(right - w), round(y - 40), w, 40);
        if (!CGRectEqualToRect(st.back.frame, r)) { if (st.back.alpha < 0.01) [UIView performWithoutAnimation:^{ st.back.frame = r; }]; else st.back.frame = r; }
        WCGAtMeShow(st.back, wantBack && r.origin.y > iv.safeAreaInsets.top + 60, iv);
    }
}
