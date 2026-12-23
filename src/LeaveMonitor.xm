// WCGlow · LeaveMonitor
// 0.0-9：退群监控（开关 tag 59，kWCGKeyLeaveMonitor，默认关）。
// 0.0-6 r4 按用户要求删过一版（旧 tag 46 / 旧键不复用）；这一版按用户 2026-12-23 的新设计重做：
//   1) 只「钩」更新群成员列表的入口，从不主动调用猜的方法（0.0-6 r3 闪退就是主动调了猜的刷新方法）。
//      入口名字都是猜的：装钩子前逐个核对类在不在、方法在不在、签名是不是「1 个对象参数、返回 void / BOOL」，不对就跳过。
//   2) %orig 之前记旧列表、之后读新列表；两边都规范成去重、非空的用户名数组（分号串 / NSData / 数组 / 集合 / 字典 / 带成员的对象）。
//   3) 过滤：总开关、目标是群（@chatroom）、范围（全部群 / 白名单；没设过：白名单非空 = 白名单，否则全部）。
//   4) 只在 旧 > 新 > 0 时算 旧 − 新，去掉自己；一次少了很多人（>10 且 >50%）多半是只拿到半份列表，跳过并记诊断。
//   5) 去重键 「群ID|排序后的退群人」，进程内 2 秒有效，最多记 64 条。
//   6) 文本「<昵称> 退出了群聊 HH:mm」，多人用「、」连。（可点的资料链接没做：10000 类型消息能不能渲染链接没核实）
//   7) 插一条本地系统消息（type 10000、status 4、from = to = 群ID），只用本地插入接口
//      （CMessageMgr AddLocalMsg:MsgWrap:fixTime:NewMsgArriveNotify: → AddLocalMsg:MsgWrap:，都先核对签名），
//      绝不用 AddMsg:MsgWrap:（那是发送路径，会把提示发到群里）。全部 @try，放到主线程异步做，不挡原流程。
// 0.1-1：提示显示改成认系统消息 cell（wrap type 10000 + 内容是我们的提示）：不是 UILabel 画的就藏原文字视图、盖我们的 UILabel 上色 / 点名字；
//        多行模板（真换行或字面 \n，换成真换行写进内容）；旧提示按群成员把名字对回用户名；点名字先走学到的微信「点头像」路
//        （记录钩子只装在名字像 head/avatar+click/tap 的方法上，只记不改），再走 0.1-0 的资料页尝试。设置挪进二级页「退群监控」（Settings.xm）。
// 0.1-2b：比对改成持久基线（leave_members.plist）+ 已报名单 + 挂起 3 秒确认，去掉启动时缓存列表→服务器列表造成的重复提示；系统消息的 RichTextView 直接认作文字视图（藏它），灰底胶囊按我们的字定大小、标签放进胶囊里。

#import "WCG.h"
#import <substrate.h>

static os_unfair_lock gWCGLeaveLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary<NSString *, NSValue *> *gWCGLeaveOrig = nil;      // 「类名|方法」→ 原 IMP
static NSMutableDictionary<NSString *, NSNumber *> *gWCGLeaveSeen = nil;     // 去重键 → 时间
static int gWCGLeaveLogN = 0;
static __thread int gWCGLeaveDepth = 0;   // 本线程正在我们的钩子里（读成员时触发了别的被钩 setter 就不再处理，防重入）

// ---------- 开关 / 范围 / 白名单 ----------
static BOOL WCGLeaveMonitorEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyLeaveMonitor]; }
BOOL WCGLeaveMonitorEnabled(void) { WCG_PREF_CACHED(BOOL, WCGLeaveMonitorEnabledRead()); }
NSArray<NSString *> *WCGLeaveWhitelist(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyLeaveWhitelist];
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:[NSArray class]]) for (id x in v) if ([x isKindOfClass:[NSString class]] && [x length]) [out addObject:x];
    return out;
}
// 0 = 全部群，1 = 仅白名单；没设过：白名单非空就是 1
NSInteger WCGLeaveScope(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyLeaveScope];
    if (v) return [v integerValue] == 1 ? 1 : 0;
    return WCGLeaveWhitelist().count ? 1 : 0;
}
static BOOL WCGLeaveScopeAllows(NSString *group) {
    if (WCGLeaveScope() == 0) return YES;
    return [WCGLeaveWhitelist() containsObject:group];
}

// ---------- 规范化 ----------
static NSString *WCGLeaveStrKey(id o, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        BOOL has = [o respondsToSelector:NSSelectorFromString(k)] || class_getInstanceVariable([o class], [@"_" stringByAppendingString:k].UTF8String) != NULL ||
                   class_getInstanceVariable([o class], k.UTF8String) != NULL;
        if (!has) continue;
        id v = nil;
        @try { v = [o valueForKey:k]; } @catch (__unused NSException *e) { v = nil; }
        if ([v isKindOfClass:[NSString class]] && [v length]) return v;
    }
    return nil;
}
static void WCGLeaveCollect(id v, NSMutableOrderedSet *out, int depth) {
    if (!v || v == [NSNull null] || depth > 2) return;
    if ([v isKindOfClass:[NSString class]]) {
        for (NSString *p in [(NSString *)v componentsSeparatedByString:@";"]) {
            NSString *t = [p stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (t.length) [out addObject:t];
        }
        return;
    }
    if ([v isKindOfClass:[NSData class]]) {
        NSString *s = [[NSString alloc] initWithData:v encoding:NSUTF8StringEncoding];
        if (s.length && [s rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location == NSNotFound) WCGLeaveCollect(s, out, depth + 1);
        return;
    }
    if ([v isKindOfClass:[NSDictionary class]]) { for (id k in (NSDictionary *)v) if ([k isKindOfClass:[NSString class]] && [k length]) [out addObject:k]; return; }
    if ([v isKindOfClass:[NSArray class]] || [v isKindOfClass:[NSSet class]] || [v isKindOfClass:[NSOrderedSet class]]) {
        for (id x in v) {
            if ([x isKindOfClass:[NSString class]]) { if ([x length]) [out addObject:x]; continue; }
            NSString *u = WCGLeaveStrKey(x, @[@"m_nsUsrName", @"userName", @"usrName", @"username", @"m_nsMemberName"]);
            if (u) [out addObject:u];
        }
        return;
    }
    // 带成员的对象（如 ChatRoomData；键名是猜的，逐个核对）
    for (NSString *k in @[@"m_nsChatRoomMemList", @"m_arrMemberList", @"memberList", @"m_arrMembers", @"members", @"m_dicMember"]) {
        BOOL has = [v respondsToSelector:NSSelectorFromString(k)] || class_getInstanceVariable([v class], [@"_" stringByAppendingString:k].UTF8String) != NULL;
        if (!has) continue;
        id m = nil;
        @try { m = [v valueForKey:k]; } @catch (__unused NSException *e) { m = nil; }
        NSUInteger before = out.count;
        WCGLeaveCollect(m, out, depth + 1);
        if (out.count > before) return;
    }
}
static NSArray<NSString *> *WCGLeaveNormalize(id v) {
    NSMutableOrderedSet *s = [NSMutableOrderedSet orderedSet];
    @try { WCGLeaveCollect(v, s, 0); } @catch (__unused NSException *e) {}
    return s.array;
}
// 联系人对象上的成员列表（先分号串，再成员对象）
static NSArray<NSString *> *WCGLeaveMembersOfContact(id c) {
    if (!c) return @[];
    for (NSString *k in @[@"m_nsChatRoomMemList", @"m_chatRoomData", @"m_nsChatRoomData", @"chatRoomData"]) {
        BOOL has = [c respondsToSelector:NSSelectorFromString(k)] || class_getInstanceVariable([c class], [@"_" stringByAppendingString:k].UTF8String) != NULL;
        if (!has) continue;
        id v = nil;
        @try { v = [c valueForKey:k]; } @catch (__unused NSException *e) { v = nil; }
        NSArray *a = WCGLeaveNormalize(v);
        if (a.count) return a;
    }
    return @[];
}
static NSString *WCGLeaveGroupOf(id c) {
    NSString *u = WCGLeaveStrKey(c, @[@"m_nsUsrName"]);
    return [u hasSuffix:@"@chatroom"] ? u : nil;
}
static id WCGLeaveContactMgr(void) {
    @try { return [[[%c(MMContext) currentContext] serviceCenter] getService:%c(CContactMgr)]; } @catch (__unused NSException *e) { return nil; }
}
static NSString *WCGLeaveSelfName(void) { return WCGLeaveStrKey(WCGSelfContact(), @[@"m_nsUsrName"]); }
static NSString *WCGLeaveDisplayName(NSString *usr) {
    id mgr = WCGLeaveContactMgr();
    id c = nil;
    @try { if ([mgr respondsToSelector:@selector(getContactByName:)]) c = [mgr getContactByName:usr]; } @catch (__unused NSException *e) { c = nil; }
    return (c ? WCGLeaveStrKey(c, @[@"m_nsRemark", @"m_nsNickName"]) : nil) ?: usr;
}

// ================= 0.1-0：提示模板 / 时间格式 / 颜色 / 点名字打开资料 =================
// 提示模板 kWCGKeyLeaveTemplate（默认「{name} 退出了群聊 {time}」，{name} = 退群人（多人「、」连），{time} = 时间），
// 时间格式 kWCGKeyLeaveTimeFormat（0 HH:mm / 1 MM-dd HH:mm / 2 yyyy-MM-dd HH:mm:ss / 3 自定义 = kWCGKeyLeaveTimeCustom 的 NSDateFormatter 格式，空 = HH:mm）。
// 默认值下生成的文字和 0.0-9 一字不差。消息内容仍是纯文本；每条我们插的提示记一条「内容 → 群、用户名、名字范围、时间范围」
// （Library/Caches/WCGlow/leave_tips.plist，最多 300 条，按时间丢最旧的）。
// 显示时（UITableViewCell layoutSubviews 钩子，退群监控开着才做）：cell 里文字和记录 / 模板匹配的 UILabel → 按颜色设置
// （名字 / 时间 / 其他文字 × 浅色 / 深色，空 = 微信原样）改 attributedText，名字上盖透明按钮，点了打开这个人的资料页。
NSString * const kWCGLeaveDefaultTemplate = @"{name} 退出了群聊 {time}";
static NSString *WCGLeaveTemplate(void) {
    NSString *t = WCGPrefCachedObject(kWCGKeyLeaveTemplate);
    if (![t isKindOfClass:[NSString class]] || !t.length) return kWCGLeaveDefaultTemplate;
    // 0.1-1：多行模板：编辑器里的真换行原样保留，也认字面的「\\n」（换成真换行写进消息内容，微信按内容自己算行高）
    return [t stringByReplacingOccurrencesOfString:@"\\n" withString:@"\n"];
}
NSString *WCGLeaveTimePattern(void) {
    NSInteger i = [WCGPrefCachedObject(kWCGKeyLeaveTimeFormat) integerValue];
    if (i == 1) return @"MM-dd HH:mm";
    if (i == 2) return @"yyyy-MM-dd HH:mm:ss";
    if (i == 3) { NSString *c = WCGPrefCachedObject(kWCGKeyLeaveTimeCustom); if ([c isKindOfClass:[NSString class]] && c.length) return c; }
    return @"HH:mm";
}
// 按模板拼文字，记下每个名字的范围和时间的范围（只记第一次出现的 {time}；{name} 每次出现都记）
static NSString *WCGLeaveBuildText(NSArray<NSString *> *names, NSDate *date, NSMutableArray *nameRanges, NSValue **timeRange) {
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = WCGLeaveTimePattern();
    NSString *ts = [df stringFromDate:date] ?: @"";
    NSString *tpl = WCGLeaveTemplate();
    NSMutableString *out = [NSMutableString string];
    NSUInteger i = 0;
    while (i < tpl.length) {
        if ([tpl rangeOfString:@"{name}" options:NSAnchoredSearch range:NSMakeRange(i, tpl.length - i)].location != NSNotFound) {
            for (NSUInteger k = 0; k < names.count; k++) {
                if (k) [out appendString:@"、"];
                [nameRanges addObject:[NSValue valueWithRange:NSMakeRange(out.length, names[k].length)]];
                [out appendString:names[k]];
            }
            i += 6; continue;
        }
        if ([tpl rangeOfString:@"{time}" options:NSAnchoredSearch range:NSMakeRange(i, tpl.length - i)].location != NSNotFound) {
            if (timeRange && !*timeRange) *timeRange = [NSValue valueWithRange:NSMakeRange(out.length, ts.length)];
            [out appendString:ts];
            i += 6; continue;
        }
        NSRange cr = [tpl rangeOfComposedCharacterSequenceAtIndex:i];
        [out appendString:[tpl substringWithRange:cr]];
        i = NSMaxRange(cr);
    }
    return out;
}
// ---------- 记录 ----------
static NSMutableDictionary<NSString *, NSDictionary *> *gWCGLeaveTips = nil;   // 内容 → {g, u, n, r, t, ts}
static BOOL gWCGLeaveTipsLoaded = NO;
static NSString *WCGLeaveTipsPath(void) { return [[WCGDiagFilePath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"leave_tips.plist"]; }
static void WCGLeaveTipsLoad(void) {
    if (gWCGLeaveTipsLoaded) return;
    gWCGLeaveTipsLoaded = YES;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:WCGLeaveTipsPath()];
    gWCGLeaveTips = [d isKindOfClass:[NSDictionary class]] ? [d mutableCopy] : [NSMutableDictionary dictionary];
}
static void WCGLeaveTipsSave(void) {
    if (gWCGLeaveTips.count > 300) {
        NSArray *keys = [gWCGLeaveTips keysSortedByValueUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [a[@"ts"] compare:b[@"ts"]]; }];
        for (NSUInteger i = 0; i + 300 < keys.count; i++) [gWCGLeaveTips removeObjectForKey:keys[i]];
    }
    NSDictionary *snap = [gWCGLeaveTips copy];
    NSString *path = WCGLeaveTipsPath();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ [snap writeToFile:path atomically:YES]; });
}
static void WCGLeaveTipsRecord(NSString *text, NSString *group, NSArray *users, NSArray *names, NSArray<NSValue *> *ranges, NSValue *timeRange) {
    WCGLeaveTipsLoad();
    NSMutableArray *rs = [NSMutableArray array];
    for (NSValue *v in ranges) [rs addObject:@[@(v.rangeValue.location), @(v.rangeValue.length)]];
    NSMutableDictionary *e = [@{@"g": group ?: @"", @"u": users ?: @[], @"n": names ?: @[], @"r": rs, @"ts": @([[NSDate date] timeIntervalSince1970])} mutableCopy];
    if (timeRange) e[@"t"] = @[@(timeRange.rangeValue.location), @(timeRange.rangeValue.length)];
    gWCGLeaveTips[text] = e;
    WCGLeaveTipsSave();
}

// ---------- 插本地系统消息 ----------
static void WCGLeaveInsertTip(NSString *group, NSArray<NSString *> *leavers) {
    @try {
        NSMutableArray *names = [NSMutableArray array];
        for (NSString *u in leavers) [names addObject:WCGLeaveDisplayName(u)];
        NSMutableArray *nameRanges = [NSMutableArray array];
        NSValue *timeRange = nil;
        NSString *text = WCGLeaveBuildText(names, [NSDate date], nameRanges, &timeRange);   // 0.1-0：按模板 / 时间格式（默认和 0.0-9 一样）
        // 0.1-0：名字范围按「第几次出现 {name}」排：每次出现都是同样顺序的 names，用户名跟着重复
        NSMutableArray *users = [NSMutableArray array];
        for (NSUInteger k = 0; k < nameRanges.count; k++) [users addObject:leavers[k % MAX(leavers.count, (NSUInteger)1)]];
        WCGLeaveTipsRecord(text, group, users, names, nameRanges, timeRange);
        Class wc = NSClassFromString(@"CMessageWrap");
        SEL initT = NSSelectorFromString(@"initWithMsgType:");
        if (!wc || ![wc instancesRespondToSelector:initT]) { WCGDiagLog(@"leave tip: no CMessageWrap initWithMsgType:"); return; }
        id w = ((id (*)(id, SEL, int))objc_msgSend)([wc alloc], initT, 10000);
        [w setValue:group forKey:@"m_nsFromUsr"];
        [w setValue:group forKey:@"m_nsToUsr"];
        [w setValue:text forKey:@"m_nsContent"];
        @try { [w setValue:@4 forKey:@"m_uiStatus"]; } @catch (__unused NSException *e) {}
        @try { [w setValue:@((unsigned int)[[NSDate date] timeIntervalSince1970]) forKey:@"m_uiCreateTime"]; } @catch (__unused NSException *e) {}
        id mgr = nil;
        @try { mgr = [[[%c(MMContext) currentContext] serviceCenter] getService:NSClassFromString(@"CMessageMgr")]; } @catch (__unused NSException *e) { mgr = nil; }
        if (!mgr) { WCGDiagLog(@"leave tip: no CMessageMgr"); return; }
        SEL s4 = NSSelectorFromString(@"AddLocalMsg:MsgWrap:fixTime:NewMsgArriveNotify:");
        SEL s2 = NSSelectorFromString(@"AddLocalMsg:MsgWrap:");
        Method m4 = class_getInstanceMethod([mgr class], s4), m2 = class_getInstanceMethod([mgr class], s2);
        NSString *via = nil;
        if (m4 && method_getNumberOfArguments(m4) == 6) {
            ((void (*)(id, SEL, id, id, BOOL, BOOL))objc_msgSend)(mgr, s4, group, w, YES, NO);
            via = @"AddLocalMsg4";
        } else if (m2 && method_getNumberOfArguments(m2) == 4) {
            ((void (*)(id, SEL, id, id))objc_msgSend)(mgr, s2, group, w);
            via = @"AddLocalMsg2";
        }
        WCGDiagLog([NSString stringWithFormat:@"leave tip group=%@ n=%lu via=%@", group, (unsigned long)leavers.count, via ?: @"none(no local insert api)"]);
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"leave tip EXC %@", e.reason]); }
}

// ---------- 比对（0.1-2b 重写：持久基线 + 已报名单 + 延迟确认）----------
// 0.1-2 设备诊断：每次启动同样的退群提示又来一遍（471→470、500→498 left=16……），同一批人还重复提示：微信启动时先给缓存里的旧成员列表、
// 再给服务器的新列表，进程内比对把这当成退群。0.1-2b：
//   - 每个群的成员基线 + 已报过的退群人持久化在 Library/Caches/WCGlow/leave_members.plist（群 → {m: 用户名, r: 已报, t0: 建基线时间}），
//     重新注入 / 重签后不再重放旧的退群。
//   - 第一次见到一个群（装上之后 / 刚进监控范围）：只记基线，不提示；建基线后 60 秒内的减少也只更新基线（启动时缓存列表 → 服务器列表）。
//   - 只有「在持久基线里、新列表里没有、还没报过」的人才算；一次少 >10 且 >50% 视为半份列表，跳过且不动基线。
//   - 刚出现（不在基线里）不到 60 秒又不见了 = 缓存列表的瞬时状态，不算。已报过的人重新出现：要连续在列表里 60 秒才从已报名单拿掉
//     （60 秒内又不见了 = 瞬时，不再提示）。
//   - 算出来的人先挂起 3 秒（主线程），到时还不在最新列表里才插提示并记进已报名单；期间回来的取消。
//   - 基线 = 处理完之后的最新列表。设置页「重新开始记录」清空全部基线和已报名单（WCGLeaveResetRecord）。
static NSMutableDictionary<NSString *, NSMutableDictionary *> *gWCGLeaveStore = nil;   // 群 → {m: NSMutableSet, r: NSMutableSet, t0: NSNumber(epoch)}
static NSMutableDictionary<NSString *, NSNumber *> *gWCGLeaveAdded = nil;   // 「群|用户」→ 刚加进基线的时间（单调钟）
static NSMutableDictionary<NSString *, NSNumber *> *gWCGLeaveBack = nil;    // 「群|用户」→ 已报的人重新出现的时间（单调钟）
static NSMutableDictionary<NSString *, NSMutableSet *> *gWCGLeavePend = nil; // 群 → 挂起待确认的人
static BOOL gWCGLeaveStoreSaving = NO;
static NSString *WCGLeaveStorePath(void) { return [[WCGDiagFilePath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"leave_members.plist"]; }
// 锁里调
static void WCGLeaveStoreLoadLocked(void) {
    if (gWCGLeaveStore) return;
    gWCGLeaveStore = [NSMutableDictionary dictionary];
    gWCGLeaveAdded = [NSMutableDictionary dictionary];
    gWCGLeaveBack = [NSMutableDictionary dictionary];
    gWCGLeavePend = [NSMutableDictionary dictionary];
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:WCGLeaveStorePath()];
    if (![d isKindOfClass:[NSDictionary class]]) return;
    for (NSString *g in d) {
        NSDictionary *e = d[g];
        if (![g isKindOfClass:[NSString class]] || ![e isKindOfClass:[NSDictionary class]]) continue;
        NSArray *m = [e[@"m"] isKindOfClass:[NSArray class]] ? e[@"m"] : @[], *r = [e[@"r"] isKindOfClass:[NSArray class]] ? e[@"r"] : @[];
        gWCGLeaveStore[g] = [@{@"m": [NSMutableSet setWithArray:m], @"r": [NSMutableSet setWithArray:r], @"t0": [e[@"t0"] isKindOfClass:[NSNumber class]] ? e[@"t0"] : @0} mutableCopy];
    }
}
// 脏了 2 秒后写一次（后台队列，快照在锁里拍）
static void WCGLeaveStoreSaveSoon(void) {
    os_unfair_lock_lock(&gWCGLeaveLock);
    BOOL schedule = !gWCGLeaveStoreSaving;
    gWCGLeaveStoreSaving = YES;
    os_unfair_lock_unlock(&gWCGLeaveLock);
    if (!schedule) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableDictionary *snap = [NSMutableDictionary dictionary];
        os_unfair_lock_lock(&gWCGLeaveLock);
        for (NSString *g in gWCGLeaveStore) {
            NSDictionary *e = gWCGLeaveStore[g];
            snap[g] = @{@"m": [(NSSet *)e[@"m"] allObjects], @"r": [(NSSet *)e[@"r"] allObjects], @"t0": e[@"t0"] ?: @0};
        }
        gWCGLeaveStoreSaving = NO;
        os_unfair_lock_unlock(&gWCGLeaveLock);
        NSString *path = WCGLeaveStorePath();
        [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];
        if (![snap writeToFile:path atomically:YES]) WCGDiagLog(@"leave members save failed");
    });
}
// 设置页「重新开始记录」
void WCGLeaveResetRecord(void) {
    NSUInteger n = 0;
    os_unfair_lock_lock(&gWCGLeaveLock);
    WCGLeaveStoreLoadLocked();
    n = gWCGLeaveStore.count;
    [gWCGLeaveStore removeAllObjects];
    [gWCGLeaveAdded removeAllObjects];
    [gWCGLeaveBack removeAllObjects];
    [gWCGLeavePend removeAllObjects];
    os_unfair_lock_unlock(&gWCGLeaveLock);
    [[NSFileManager defaultManager] removeItemAtPath:WCGLeaveStorePath() error:nil];
    WCGLeaveStoreSaveSoon();
    WCGDiagLog([NSString stringWithFormat:@"leave record reset groups=%lu", (unsigned long)n]);
}
// 挂起 3 秒后（主线程）：还不在最新列表里、没报过的才提示
static void WCGLeaveFlush(NSString *group) {
    NSArray *leavers = nil;
    NSUInteger cancelled = 0;
    os_unfair_lock_lock(&gWCGLeaveLock);
    NSMutableSet *pend = gWCGLeavePend[group];
    [gWCGLeavePend removeObjectForKey:group];
    NSMutableDictionary *e = gWCGLeaveStore[group];
    if (pend.count && e) {
        NSMutableSet *l = [pend mutableCopy];
        [l minusSet:e[@"m"]];
        [l minusSet:e[@"r"]];
        cancelled = pend.count - l.count;
        [(NSMutableSet *)e[@"r"] unionSet:l];
        leavers = [l.allObjects sortedArrayUsingSelector:@selector(compare:)];
    }
    os_unfair_lock_unlock(&gWCGLeaveLock);
    if (cancelled) WCGDiagLog([NSString stringWithFormat:@"leave transient cancelled group=%@ n=%lu", group, (unsigned long)cancelled]);
    if (!leavers.count) return;
    WCGLeaveStoreSaveSoon();
    // 进程内 2 秒去重（保留 0.0-9 的保护）
    NSString *key = [NSString stringWithFormat:@"%@|%@", group, [leavers componentsJoinedByString:@","]];
    CFTimeInterval now = CACurrentMediaTime();
    BOOL dup = NO;
    os_unfair_lock_lock(&gWCGLeaveLock);
    if (!gWCGLeaveSeen) gWCGLeaveSeen = [NSMutableDictionary dictionary];
    for (NSString *k in [gWCGLeaveSeen allKeys]) if (now - gWCGLeaveSeen[k].doubleValue > 2.0) [gWCGLeaveSeen removeObjectForKey:k];
    if (gWCGLeaveSeen[key]) dup = YES;
    else if (gWCGLeaveSeen.count < 64) gWCGLeaveSeen[key] = @(now);
    os_unfair_lock_unlock(&gWCGLeaveLock);
    WCGDiagLog([NSString stringWithFormat:@"leave confirm group=%@ n=%lu dup=%d", group, (unsigned long)leavers.count, dup]);
    if (!dup) WCGLeaveInsertTip(group, leavers);
}
static void WCGLeaveCompare(NSString *src, NSString *group, NSArray<NSString *> *oldL, NSArray<NSString *> *newL) {
    if (!group.length || !newL.count) return;
    if (!WCGLeaveScopeAllows(group)) return;   // 0.1-2b：只给监控范围里的群记基线
    NSString *me = WCGLeaveSelfName();         // 锁外读（会调微信）
    NSSet *newSet = [NSSet setWithArray:newL];
    CFTimeInterval mono = CACurrentMediaTime();
    NSTimeInterval epoch = [[NSDate date] timeIntervalSince1970];
    NSString *logLine = nil;
    BOOL isBaseLog = NO;
    NSUInteger candN = 0;
    BOOL dirty = NO;
    os_unfair_lock_lock(&gWCGLeaveLock);
    WCGLeaveStoreLoadLocked();
    NSMutableDictionary *e = gWCGLeaveStore[group];
    if (!e) {
        gWCGLeaveStore[group] = [@{@"m": [newSet mutableCopy], @"r": [NSMutableSet set], @"t0": @(epoch)} mutableCopy];
        dirty = YES;
        logLine = [NSString stringWithFormat:@"leave baseline group=%@ n=%lu src=%@", group, (unsigned long)newSet.count, src];
        isBaseLog = YES;
    } else {
        NSMutableSet *base = e[@"m"], *rep = e[@"r"];
        NSMutableSet *left = [base mutableCopy];
        [left minusSet:newSet];
        if (me) [left removeObject:me];
        if (left.count > 10 && left.count * 2 > base.count) {
            logLine = [NSString stringWithFormat:@"leave skip partial src=%@ group=%@ base=%lu new=%lu left=%lu", src, group, (unsigned long)base.count, (unsigned long)newSet.count, (unsigned long)left.count];
        } else {
            // 新加进来的人记时间（60 秒内又不见了 = 瞬时）
            NSMutableSet *added = [newSet mutableCopy];
            [added minusSet:base];
            for (NSString *u in added) gWCGLeaveAdded[[NSString stringWithFormat:@"%@|%@", group, u]] = @(mono);
            for (NSString *k in [gWCGLeaveAdded allKeys]) if (mono - gWCGLeaveAdded[k].doubleValue > 60) [gWCGLeaveAdded removeObjectForKey:k];
            // 已报的人：重新出现要连续 60 秒才从已报名单拿掉；又不见了就当瞬时
            for (NSString *u in [rep allObjects]) {
                NSString *k = [NSString stringWithFormat:@"%@|%@", group, u];
                if ([newSet containsObject:u]) {
                    NSNumber *t = gWCGLeaveBack[k];
                    if (!t) gWCGLeaveBack[k] = @(mono);
                    else if (mono - t.doubleValue >= 60) { [rep removeObject:u]; [gWCGLeaveBack removeObjectForKey:k]; dirty = YES; }
                } else [gWCGLeaveBack removeObjectForKey:k];
            }
            NSMutableSet *cands = [left mutableCopy];
            [cands minusSet:rep];
            NSUInteger repN = left.count - cands.count;   // 已报过、这次又不在的
            NSUInteger transient = 0;
            for (NSString *u in [cands allObjects]) {
                NSNumber *t = gWCGLeaveAdded[[NSString stringWithFormat:@"%@|%@", group, u]];
                if (t && mono - t.doubleValue < 60) { [cands removeObject:u]; transient++; }
            }
            BOOL settle = epoch - [e[@"t0"] doubleValue] < 60;
            if (![base isEqualToSet:newSet]) { [base setSet:newSet]; dirty = YES; }   // 基线 = 最新列表
            if (settle && cands.count) {
                logLine = [NSString stringWithFormat:@"leave settle group=%@ absorbed=%lu (baseline <60s)", group, (unsigned long)cands.count];
                [cands removeAllObjects];
            }
            if (cands.count) {
                NSMutableSet *pend = gWCGLeavePend[group];
                if (!pend) { pend = [NSMutableSet set]; gWCGLeavePend[group] = pend; }
                [pend unionSet:cands];
                candN = cands.count;
            }
            if (left.count || transient)
                logLine = logLine ?: [NSString stringWithFormat:@"leave hit src=%@ group=%@ old=%lu base=%lu new=%lu left=%lu reported=%lu transient=%lu pend=%lu", src, group, (unsigned long)oldL.count,
                    (unsigned long)(base.count - added.count + left.count), (unsigned long)newSet.count, (unsigned long)left.count, (unsigned long)repN, (unsigned long)transient, (unsigned long)candN];
        }
    }
    os_unfair_lock_unlock(&gWCGLeaveLock);
    static int baseLogN = 0, hitLogN = 0;   // 第一次装上时每个群都建基线：只记前 12 个
    if (logLine && (isBaseLog ? baseLogN++ < 12 : hitLogN++ < 300)) WCGDiagLog(logLine);
    if (dirty) WCGLeaveStoreSaveSoon();
    if (candN) {
        NSString *g = group;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ @try { WCGLeaveFlush(g); } @catch (__unused NSException *ex) {} });
    }
}

// ---------- 通用钩子（1 个对象参数，返回 void / BOOL）----------
static IMP WCGLeaveOrigFor(id self, SEL _cmd) {
    IMP imp = NULL;
    os_unfair_lock_lock(&gWCGLeaveLock);
    for (Class c = object_getClass(self); c && !imp; c = class_getSuperclass(c)) {
        NSValue *v = gWCGLeaveOrig[[NSString stringWithFormat:@"%s|%s", class_getName(c), sel_getName(_cmd)]];
        if (v) imp = (IMP)v.pointerValue;
    }
    os_unfair_lock_unlock(&gWCGLeaveLock);
    return imp;
}
// 调原方法前：看是哪种入口，记下群和旧列表
static NSString *WCGLeaveBefore(id self, id arg, NSArray **oldOut, id *contactOut) {
    *oldOut = nil; *contactOut = nil;
    if (!WCGLeaveMonitorEnabled()) return nil;
    @try {
        Class cc = NSClassFromString(@"CContact");
        if (cc && [self isKindOfClass:cc]) {   // 联系人自己的 setter
            NSString *g = WCGLeaveGroupOf(self);
            if (!g) return nil;
            *oldOut = WCGLeaveMembersOfContact(self);
            *contactOut = self;
            return g;
        }
        if (cc && [arg isKindOfClass:cc]) {    // 管理器的 update(contact)
            NSString *g = WCGLeaveGroupOf(arg);
            if (!g) return nil;
            id existing = nil;
            if ([self respondsToSelector:@selector(getContactByName:)]) existing = [self getContactByName:g];
            *oldOut = (existing && existing != arg) ? WCGLeaveMembersOfContact(existing) : nil;
            *contactOut = arg;
            return g;
        }
    } @catch (__unused NSException *e) {}
    return nil;
}
static void WCGLeaveAfter(id self, SEL _cmd, NSString *group, NSArray *oldL, id contact) {
    if (!group) return;
    @try {
        NSArray *newL = WCGLeaveMembersOfContact(contact);
        WCGLeaveCompare([NSString stringWithFormat:@"%s.%s", class_getName(object_getClass(self)), sel_getName(_cmd)], group, oldL, newL);
    } @catch (__unused NSException *e) {}
}
static void WCGLeaveHookVoid(id self, SEL _cmd, id arg) {
    IMP orig = WCGLeaveOrigFor(self, _cmd);
    NSArray *oldL = nil; id contact = nil;
    NSString *g = nil;
    if (gWCGLeaveDepth == 0) { gWCGLeaveDepth++; g = WCGLeaveBefore(self, arg, &oldL, &contact); gWCGLeaveDepth--; }
    if (orig) ((void (*)(id, SEL, id))orig)(self, _cmd, arg);
    if (g) { gWCGLeaveDepth++; WCGLeaveAfter(self, _cmd, g, oldL, contact); gWCGLeaveDepth--; }
}
static signed char WCGLeaveHookBool(id self, SEL _cmd, id arg) {
    IMP orig = WCGLeaveOrigFor(self, _cmd);
    NSArray *oldL = nil; id contact = nil;
    NSString *g = nil;
    if (gWCGLeaveDepth == 0) { gWCGLeaveDepth++; g = WCGLeaveBefore(self, arg, &oldL, &contact); gWCGLeaveDepth--; }
    signed char r = orig ? ((signed char (*)(id, SEL, id))orig)(self, _cmd, arg) : 0;
    if (g) { gWCGLeaveDepth++; WCGLeaveAfter(self, _cmd, g, oldL, contact); gWCGLeaveDepth--; }
    return r;
}
static void WCGLeaveAvHooksInstall(void);
static void WCGLeaveSysHookClass(Class c);
// 开关打开时装一次（WCGLazyHooksCheck 调）。名字都是猜的，逐个核对类 / 方法 / 签名
void WCGLeaveHooksInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gWCGLeaveOrig = [NSMutableDictionary dictionary];
        NSDictionary<NSString *, NSArray<NSString *> *> *cands = @{
            @"CContact": @[@"setM_nsChatRoomMemList:", @"setChatRoomMemList:", @"setM_chatRoomData:", @"setChatRoomData:", @"setM_nsChatRoomData:"],
            @"CContactMgr": @[@"updateContact:", @"updateChatRoomContact:", @"updateContactInDB:", @"onModifyContact:"],
        };
        NSMutableArray *done = [NSMutableArray array];
        for (NSString *cn in cands) {
            Class c = NSClassFromString(cn);
            if (!c) { [done addObject:[cn stringByAppendingString:@"(no class)"]]; continue; }
            for (NSString *sn in cands[cn]) {
                SEL sel = NSSelectorFromString(sn);
                Method m = class_getInstanceMethod(c, sel);
                if (!m || method_getNumberOfArguments(m) != 3) continue;
                char at[16] = {0}, rt[16] = {0};
                method_getArgumentType(m, 2, at, sizeof(at));
                method_getReturnType(m, rt, sizeof(rt));
                if (at[0] != '@') continue;
                IMP rep = NULL;
                if (rt[0] == 'v') rep = (IMP)WCGLeaveHookVoid;
                else if (rt[0] == 'c' || rt[0] == 'B') rep = (IMP)WCGLeaveHookBool;
                if (!rep) continue;
                IMP orig = NULL;
                @try { MSHookMessageEx(c, sel, rep, &orig); } @catch (__unused NSException *e) { orig = NULL; }
                if (!orig) continue;
                os_unfair_lock_lock(&gWCGLeaveLock);
                gWCGLeaveOrig[[NSString stringWithFormat:@"%s|%s", class_getName(c), sel_getName(sel)]] = [NSValue valueWithPointer:(const void *)orig];
                os_unfair_lock_unlock(&gWCGLeaveLock);
                [done addObject:[NSString stringWithFormat:@"%@.%@", cn, sn]];
            }
        }
        if (gWCGLeaveLogN++ < 2) WCGDiagLog([NSString stringWithFormat:@"leave hooks installed: %@", done.count ? [done componentsJoinedByString:@","] : @"none"]);
        dispatch_async(dispatch_get_main_queue(), ^{
            WCGLeaveAvHooksInstall();   // 0.1-1：记录微信点头像打开资料的路
            WCGLeaveSysHookClass(NSClassFromString(@"SystemMessageCellView"));   // 0.1-2：系统消息视图布局后再看（类名来自设备诊断）
        });
    });
}

// ================= 0.1-0：显示：颜色 + 点名字打开资料 =================
static int gWCGLeaveCellLogN = 0;
static char kWCGLeaveTipBtnKey;        // 标签上：我们盖的透明按钮（数组）
static char kWCGLeaveTipSigKey;        // 标签上：上次处理的「文字|深浅|颜色代号」
static char kWCGLeaveTipUserKey;       // 按钮上：用户名
static char kWCGLeaveTipGroupKey;      // 按钮上：群 ID
static char kWCGLeaveTipOrigKey;       // 标签上：改之前的 attributedText（换回用）
static UIColor *WCGLeaveHexColor(NSString *hex) {
    if (![hex isKindOfClass:[NSString class]] || hex.length < 7 || ![hex hasPrefix:@"#"]) return nil;
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v]) return nil;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}
// part：0 名字 / 1 时间 / 2 其他文字
NSString *WCGLeaveColorKey(NSInteger part, BOOL dark) {
    NSArray *k = @[kWCGKeyLeaveNameColor, kWCGKeyLeaveTimeColor, kWCGKeyLeaveTextColor];
    NSArray *kd = @[kWCGKeyLeaveNameColorDark, kWCGKeyLeaveTimeColorDark, kWCGKeyLeaveTextColorDark];
    return (dark ? kd : k)[(NSUInteger)MAX(0, MIN(2, part))];
}
static UIColor *WCGLeavePartColor(NSInteger part, BOOL dark) { return WCGLeaveHexColor(WCGPrefCachedObject(WCGLeaveColorKey(part, dark))); }
// 模板 → 正则（{name} = (.+?)，{time} = 按时间格式：字母串换成 \d+，带别的字母的格式用 (.+?)）
static NSRegularExpression *WCGLeaveTemplateRegex(NSInteger *nameGroup, NSInteger *timeGroup) {
    static NSString *lastKey = nil;
    static NSRegularExpression *re = nil;
    static NSInteger ng = 0, tg = 0;
    NSString *tpl = WCGLeaveTemplate(), *pat = WCGLeaveTimePattern();
    NSString *key = [NSString stringWithFormat:@"%@\x1f%@", tpl, pat];
    if (![key isEqualToString:lastKey ?: @""]) {
        lastKey = key; ng = 0; tg = 0;
        NSMutableString *tre = [NSMutableString string];
        BOOL simple = YES;
        NSCharacterSet *digitLetters = [NSCharacterSet characterSetWithCharactersInString:@"yMdHhmsSa"];
        for (NSUInteger i = 0; i < pat.length; ) {
            unichar c = [pat characterAtIndex:i];
            if ([digitLetters characterIsMember:c]) { NSUInteger j = i; while (j < pat.length && [pat characterAtIndex:j] == c) j++; [tre appendString:c == 'a' ? @"\\S+" : @"\\d+"]; i = j; continue; }
            if ([[NSCharacterSet letterCharacterSet] characterIsMember:c] || c == '\'') { simple = NO; break; }
            [tre appendString:[NSRegularExpression escapedPatternForString:[NSString stringWithCharacters:&c length:1]]];
            i++;
        }
        NSString *timeRe = simple ? [NSString stringWithFormat:@"(%@)", tre] : @"(.+?)";
        NSMutableString *full = [NSMutableString stringWithString:@"^"];
        NSInteger grp = 0;
        for (NSUInteger i = 0; i < tpl.length; ) {
            if ([tpl rangeOfString:@"{name}" options:NSAnchoredSearch range:NSMakeRange(i, tpl.length - i)].location != NSNotFound) { [full appendString:@"(.+?)"]; grp++; if (!ng) ng = grp; i += 6; continue; }
            if ([tpl rangeOfString:@"{time}" options:NSAnchoredSearch range:NSMakeRange(i, tpl.length - i)].location != NSNotFound) { [full appendString:timeRe]; grp++; if (!tg) tg = grp; i += 6; continue; }
            NSRange cr = [tpl rangeOfComposedCharacterSequenceAtIndex:i];
            [full appendString:[NSRegularExpression escapedPatternForString:[tpl substringWithRange:cr]]];
            i = NSMaxRange(cr);
        }
        [full appendString:@"$"];
        re = ng ? [NSRegularExpression regularExpressionWithPattern:full options:0 error:NULL] : nil;
    }
    if (nameGroup) *nameGroup = ng;
    if (timeGroup) *timeGroup = tg;
    return re;
}
// 这段文字是不是我们的提示：记录里有 → 名字范围 + 用户名；否则按当前模板匹配 → 名字整段（没有用户名，不能点）
static BOOL WCGLeaveTipInfo(NSString *text, NSArray **nameRanges, NSArray **users, NSString **group, NSValue **timeRange) {
    if (text.length < 2) return NO;
    WCGLeaveTipsLoad();
    NSDictionary *e = gWCGLeaveTips[text];
    if (e) {
        NSMutableArray *rs = [NSMutableArray array];
        for (NSArray *r in e[@"r"]) if (r.count == 2 && [r[0] unsignedIntegerValue] + [r[1] unsignedIntegerValue] <= text.length) [rs addObject:[NSValue valueWithRange:NSMakeRange([r[0] unsignedIntegerValue], [r[1] unsignedIntegerValue])]];
        *nameRanges = rs; *users = e[@"u"]; *group = e[@"g"];
        NSArray *t = e[@"t"];
        if (t.count == 2 && [t[0] unsignedIntegerValue] + [t[1] unsignedIntegerValue] <= text.length) *timeRange = [NSValue valueWithRange:NSMakeRange([t[0] unsignedIntegerValue], [t[1] unsignedIntegerValue])];
        return YES;
    }
    NSInteger ng = 0, tg = 0;
    NSRegularExpression *re = WCGLeaveTemplateRegex(&ng, &tg);
    if (!re) return NO;
    NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (!m) return NO;
    NSRange nr = [m rangeAtIndex:(NSUInteger)ng];
    *nameRanges = nr.location != NSNotFound ? @[[NSValue valueWithRange:nr]] : @[];
    *users = nil; *group = nil;
    if (tg) { NSRange tr = [m rangeAtIndex:(NSUInteger)tg]; if (tr.location != NSNotFound) *timeRange = [NSValue valueWithRange:tr]; }
    return YES;
}
static void WCGLeaveTipClear(UILabel *lb) {
    NSArray *bs = objc_getAssociatedObject(lb, &kWCGLeaveTipBtnKey);
    for (UIView *b in bs) [b removeFromSuperview];
    objc_setAssociatedObject(lb, &kWCGLeaveTipBtnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(lb, &kWCGLeaveTipSigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(lb, &kWCGLeaveTipOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// 名字在标签里的位置（TextKit 按标签的宽度 / 行数 / 对齐排一遍，垂直居中）
static NSArray<NSValue *> *WCGLeaveGlyphRects(UILabel *lb, NSAttributedString *as, NSRange r) {
    NSMutableAttributedString *m = [as mutableCopy];
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.alignment = lb.textAlignment;
    ps.lineBreakMode = NSLineBreakByWordWrapping;
    [m addAttribute:NSParagraphStyleAttributeName value:ps range:NSMakeRange(0, m.length)];
    [m enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, m.length) options:0 usingBlock:^(id v, NSRange rr, __unused BOOL *stop) { if (!v) [m addAttribute:NSFontAttributeName value:lb.font range:rr]; }];
    NSTextStorage *ts = [[NSTextStorage alloc] initWithAttributedString:m];
    NSLayoutManager *lm = [NSLayoutManager new];
    NSTextContainer *tc = [[NSTextContainer alloc] initWithSize:CGSizeMake(lb.bounds.size.width, CGFLOAT_MAX)];
    tc.lineFragmentPadding = 0;
    tc.maximumNumberOfLines = (NSUInteger)MAX(0, lb.numberOfLines);
    [lm addTextContainer:tc];
    [ts addLayoutManager:lm];
    [lm ensureLayoutForTextContainer:tc];
    CGFloat usedH = [lm usedRectForTextContainer:tc].size.height;
    CGFloat oy = MAX(0, (lb.bounds.size.height - usedH) / 2.0);
    NSRange gr = [lm glyphRangeForCharacterRange:r actualCharacterRange:NULL];
    NSMutableArray *out = [NSMutableArray array];
    [lm enumerateEnclosingRectsForGlyphRange:gr withinSelectedGlyphRange:NSMakeRange(NSNotFound, 0) inTextContainer:tc usingBlock:^(CGRect rect, __unused BOOL *stop) {
        [out addObject:[NSValue valueWithCGRect:CGRectInset(CGRectOffset(rect, 0, oy), -2, -4)]];
    }];
    return out;
}
@interface WCGLeaveTipTapTarget : NSObject
+ (instancetype)shared;
- (void)tap:(UIButton *)b;
@end
static void WCGLeaveResolveRanges(NSString *text, NSString *group, NSArray **nameRanges, NSArray **users);
static void WCGLeaveTipApplyLabel(UILabel *lb, UIView *cellView, NSString *groupHint) {
    NSAttributedString *orig = objc_getAssociatedObject(lb, &kWCGLeaveTipOrigKey);
    NSString *text = lb.attributedText.string ?: lb.text;
    NSArray *nameRanges = nil, *users = nil; NSString *group = nil; NSValue *timeRange = nil;
    if (!WCGLeaveTipInfo(text, &nameRanges, &users, &group, &timeRange)) { if (objc_getAssociatedObject(lb, &kWCGLeaveTipBtnKey) || orig) WCGLeaveTipClear(lb); return; }
    // 0.1-1：0.1-0 插的提示没记用户名（按模板认出来的）：有群号就按群成员的备注 / 昵称把名字对回用户名（多人按「、」拆开）
    if (!users.count && groupHint.length) { group = groupHint; WCGLeaveResolveRanges(text, groupHint, &nameRanges, &users); }
    BOOL dark = lb.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    NSString *sig = [NSString stringWithFormat:@"%@|%d|%lld|%.0fx%.0f", text, dark, gWCGPrefGen, lb.bounds.size.width, lb.bounds.size.height];
    if ([objc_getAssociatedObject(lb, &kWCGLeaveTipSigKey) isEqualToString:sig]) return;
    // 微信重设了文字（复用 / 刷新）：以它现在的样式为底
    if (!orig || ![orig.string isEqualToString:text]) { orig = [lb.attributedText copy]; objc_setAssociatedObject(lb, &kWCGLeaveTipOrigKey, orig, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSMutableAttributedString *as = orig.length ? [orig mutableCopy] : [[NSMutableAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: lb.font, NSForegroundColorAttributeName: lb.textColor ?: [UIColor grayColor]}];
    UIColor *other = WCGLeavePartColor(2, dark), *nameC = WCGLeavePartColor(0, dark), *timeC = WCGLeavePartColor(1, dark);
    if (other) [as addAttribute:NSForegroundColorAttributeName value:other range:NSMakeRange(0, as.length)];
    for (NSValue *v in nameRanges) if (nameC && NSMaxRange(v.rangeValue) <= as.length) [as addAttribute:NSForegroundColorAttributeName value:nameC range:v.rangeValue];
    if (timeRange && timeC && NSMaxRange(timeRange.rangeValue) <= as.length) [as addAttribute:NSForegroundColorAttributeName value:timeC range:timeRange.rangeValue];
    if (![lb.attributedText isEqualToAttributedString:as]) lb.attributedText = as;
    objc_setAssociatedObject(lb, &kWCGLeaveTipOrigKey, orig, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // 设 attributedText 不会改记着的原样
    // 透明按钮：只有记录里有用户名的才能点
    for (UIView *b in (NSArray *)objc_getAssociatedObject(lb, &kWCGLeaveTipBtnKey)) [b removeFromSuperview];
    NSMutableArray *btns = [NSMutableArray array];
    for (NSUInteger k = 0; k < nameRanges.count && k < users.count; k++) {
        NSString *u = users[k];
        if (![u isKindOfClass:[NSString class]] || !u.length) continue;
        for (NSValue *rv in WCGLeaveGlyphRects(lb, as, [nameRanges[k] rangeValue])) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = rv.CGRectValue;
            b.backgroundColor = [UIColor clearColor];
            b.accessibilityLabel = [NSString stringWithFormat:@"打开资料 %@", u];
            objc_setAssociatedObject(b, &kWCGLeaveTipUserKey, u, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(b, &kWCGLeaveTipGroupKey, group, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [b addTarget:[WCGLeaveTipTapTarget shared] action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
            [lb addSubview:b];
            [btns addObject:b];
        }
    }
    if (btns.count && !lb.userInteractionEnabled) lb.userInteractionEnabled = YES;
    objc_setAssociatedObject(lb, &kWCGLeaveTipBtnKey, btns, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(lb, &kWCGLeaveTipSigKey, sig, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gWCGLeaveCellLogN < 6) {
        gWCGLeaveCellLogN++;
        NSMutableArray *chain = [NSMutableArray array];
        for (UIView *x = lb; x && x != cellView.superview && chain.count < 8; x = x.superview) [chain addObject:NSStringFromClass([x class])];
        BOOL touchable = YES;
        for (UIView *x = lb.superview; x && x != cellView; x = x.superview) if (!x.userInteractionEnabled) { touchable = NO; break; }
        WCGDiagLog([NSString stringWithFormat:@"leave tip cell styled map=%d names=%lu btns=%lu touchable=%d overlay=%d chain=%@", users != nil, (unsigned long)nameRanges.count, (unsigned long)btns.count, touchable, lb.tag == kWCGTagLeaveOverlay, [chain componentsJoinedByString:@"<"]]);
    }
}
// ---------- 0.1-1：名字对回用户名（0.1-0 插的旧提示没记用户名）----------
static NSMutableDictionary<NSString *, NSString *> *gWCGLeaveNameCache = nil;   // 「群|名字」→ 用户名（找不到记 @""）
static NSString *WCGLeaveResolveName(NSString *group, NSString *name) {
    if (!group.length || !name.length) return nil;
    if (!gWCGLeaveNameCache) gWCGLeaveNameCache = [NSMutableDictionary dictionary];
    NSString *key = [NSString stringWithFormat:@"%@|%@", group, name];
    NSString *hit = gWCGLeaveNameCache[key];
    if (hit) return hit.length ? hit : nil;
    NSString *found = nil;
    @try {
        id mgr = WCGLeaveContactMgr();
        id gc = [mgr respondsToSelector:@selector(getContactByName:)] ? [mgr getContactByName:group] : nil;
        NSArray *mem = WCGLeaveMembersOfContact(gc);
        NSUInteger n = 0;
        for (NSString *u in mem) {
            if (n++ > 800) break;
            id c = [mgr getContactByName:u];
            if (!c) continue;
            NSString *rm = WCGLeaveStrKey(c, @[@"m_nsRemark"]), *nk = WCGLeaveStrKey(c, @[@"m_nsNickName"]);
            if ([rm isEqualToString:name] || [nk isEqualToString:name]) { found = u; break; }
        }
    } @catch (__unused NSException *e) { found = nil; }
    if (gWCGLeaveNameCache.count > 300) [gWCGLeaveNameCache removeAllObjects];
    gWCGLeaveNameCache[key] = found ?: @"";
    return found;
}
// 名字整段按「、」拆开，逐个对回用户名（找不到的照样上色、不能点：用户名记 @""）
static void WCGLeaveResolveRanges(NSString *text, NSString *group, NSArray **nameRanges, NSArray **users) {
    NSMutableArray *rs = [NSMutableArray array], *us = [NSMutableArray array];
    NSUInteger ok = 0;
    for (NSValue *v in *nameRanges) {
        NSRange r = v.rangeValue;
        if (NSMaxRange(r) > text.length) continue;
        NSString *seg = [text substringWithRange:r];
        NSUInteger off = 0;
        for (NSString *part in [seg componentsSeparatedByString:@"、"]) {
            NSRange pr = NSMakeRange(r.location + off, part.length);
            off += part.length + 1;
            if (!part.length) continue;
            NSString *u = WCGLeaveResolveName(group, part);
            if (u) ok++;
            [rs addObject:[NSValue valueWithRange:pr]];
            [us addObject:u ?: @""];
        }
    }
    *nameRanges = rs; *users = us;
    static int nLog = 0;
    if (nLog < 4) { nLog++; WCGDiagLog([NSString stringWithFormat:@"leave tip resolve names=%lu ok=%lu group=%@", (unsigned long)rs.count, (unsigned long)ok, group]); }
}

// ---------- 0.1-1：系统消息 cell（type 10000）----------
// 0.1-0 设备上从没出现「leave tip cell styled」：提示文字不是 UILabel 画的。0.1-1：在 UITableViewCell layoutSubviews 里先找 cell 里的消息视图
// （contentView 下 ≤ 3 层、responds viewModel 且 viewModel responds messageWrap），wrap 的 m_uiMessageType == 10000 且内容是我们的提示（记录 / 模板）才处理：
//   每个消息视图类第一次：诊断记它的类名 + 整棵子树（类、frame、text / attributedText，都是 respondsToSelector 核对后 KVC 读）；
//   找带文字的视图：UILabel → 直接上色（0.1-0 那套）；别的（富文本 / 自绘）→ 把它 alpha 设 0（原值记着），在 contentView 里同一位置盖我们的
//   UILabel（tag kWCGTagLeaveOverlay，居中、多行），字体 / 颜色取原视图的 font / textColor / attributedText，再按颜色设置上色、名字上盖按钮。
//   cell 被复用成别的消息：拿掉盖的标签、原视图 alpha 换回。type 不是 10000 的消息 cell 直接跳过（不再逐个扫 UILabel）。
static char kWCGLeaveOverlayKey;       // cell 上：我们盖的标签
static char kWCGLeaveHiddenViewKey;    // cell 上：藏起来的原文字视图（弱引用盒子）
static char kWCGLeaveHiddenAlphaKey;   // 原文字视图上：原 alpha
static char kWCGLeaveTextViewKey;      // 消息视图上：认到的文字视图（弱引用盒子）
static NSMutableSet<NSString *> *gWCGLeaveTreeLogged = nil;
static BOOL WCGLeaveClsTexty(UIView *x) {
    NSString *cn = NSStringFromClass([x class]);
    for (NSString *k in @[@"Label", @"Text", @"Rich", @"CoreText"]) if ([cn rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}
// 视图上的文字（UILabel / UITextView 直接读；其它类名像文字视图的才 respondsToSelector 核对后读 text / attributedText）
static NSString *WCGLeaveViewText(UIView *x, BOOL *attr) {
    if (attr) *attr = NO;
    if ([x isKindOfClass:[UILabel class]]) return ((UILabel *)x).text ?: ((UILabel *)x).attributedText.string;
    if ([x isKindOfClass:[UITextView class]]) return ((UITextView *)x).text;
    // 0.1-2：不再只看类名像文字视图的——任何 responds text / attributedText 的视图都核对后读（@try）
    @try {
        if ([x respondsToSelector:@selector(attributedText)]) {
            id a = [x valueForKey:@"attributedText"];
            if ([a isKindOfClass:[NSAttributedString class]] && [(NSAttributedString *)a length]) { if (attr) *attr = YES; return [(NSAttributedString *)a string]; }
        }
        if ([x respondsToSelector:@selector(text)]) {
            id t = [x valueForKey:@"text"];
            if ([t isKindOfClass:[NSString class]] && [(NSString *)t length]) return t;
            if ([t isKindOfClass:[NSAttributedString class]] && [(NSAttributedString *)t length]) { if (attr) *attr = YES; return [(NSAttributedString *)t string]; }
        }
    } @catch (__unused NSException *e) {}
    return nil;
}
// 0.1-2：图层描述（类、frame、隐藏、CATextLayer 的字、有没有 contents）
static NSString *WCGLeaveLayerDesc(CALayer *l, UIView *mv) {
    NSMutableString *s = [NSMutableString stringWithFormat:@"L %@%@", NSStringFromClass([l class]), NSStringFromCGRect([l convertRect:l.bounds toLayer:mv.layer])];
    if (l.hidden) [s appendString:@" H"];
    if (l.opacity < 0.01) [s appendString:@" op0"];
    if ([l isKindOfClass:[CATextLayer class]]) {
        id st = ((CATextLayer *)l).string;
        NSString *t = [st isKindOfClass:[NSAttributedString class]] ? [(NSAttributedString *)st string] : ([st isKindOfClass:[NSString class]] ? st : nil);
        if (t.length > 30) t = [[t substringToIndex:30] stringByAppendingString:@"…"];
        [s appendFormat:@" str\"%@\" fs=%.1f", t ?: @"", ((CATextLayer *)l).fontSize];
    }
    if (l.contents) [s appendString:@" contents"];
    if (l.backgroundColor && CGColorGetAlpha(l.backgroundColor) > 0.01) [s appendString:@" bg"];
    return s;
}
static void WCGLeaveDumpLayers(NSMutableString *ms, CALayer *l, int d, UIView *mv, int *n) {
    for (CALayer *sl in l.sublayers) {
        if (*n > 80 || ms.length > 6000) return;
        if ([sl.delegate isKindOfClass:[UIView class]]) continue;   // 视图的图层在视图那一支
        (*n)++;
        [ms appendFormat:@"\n  %*s%@", d * 2, "", WCGLeaveLayerDesc(sl, mv)];
        if (d < 9) WCGLeaveDumpLayers(ms, sl, d + 1, mv, n);
    }
}
static void WCGLeaveDumpView(NSMutableString *ms, UIView *x, int d, UIView *mv, int *n) {
    if (*n > 80 || ms.length > 6000) return;
    if (x != mv) {
        (*n)++;
        BOOL attr = NO;
        NSString *t = WCGLeaveViewText(x, &attr);
        if (t.length > 30) t = [[t substringToIndex:30] stringByAppendingString:@"…"];
        [ms appendFormat:@"\n  %*s%@%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:mv]),
            x.hidden ? @" H" : @"", x.alpha < 0.01 ? @" A0" : @"", x.layer.contents ? @" contents" : @"", t.length ? [NSString stringWithFormat:@" %@\"%@\"", attr ? @"attr" : @"text", t] : @""];
    }
    WCGLeaveDumpLayers(ms, x.layer, d + 1, mv, n);
    if (d < 7) for (UIView *c in x.subviews) WCGLeaveDumpView(ms, c, d + 1, mv, n);
}
// 0.1-2：只在布局之后（消息视图有大小）记，含纯图层
static void WCGLeaveTreeDump(UIView *mv, NSString *content) {
    NSString *cn = NSStringFromClass([mv class]);
    if (!gWCGLeaveTreeLogged) gWCGLeaveTreeLogged = [NSMutableSet set];
    if ([gWCGLeaveTreeLogged containsObject:cn] || gWCGLeaveTreeLogged.count > 6) return;
    [gWCGLeaveTreeLogged addObject:cn];
    NSMutableArray *sup = [NSMutableArray array];
    for (Class c = class_getSuperclass([mv class]); c && sup.count < 4; c = class_getSuperclass(c)) [sup addObject:NSStringFromClass(c)];
    NSMutableString *ms = [NSMutableString stringWithFormat:@"leave tip sys cell post-layout cls=%@ super=%@ frame=%@ contents=%d content=%@:", cn, [sup componentsJoinedByString:@"<"], NSStringFromCGRect(mv.frame),
        mv.layer.contents != nil, content.length > 40 ? [[content substringToIndex:40] stringByAppendingString:@"…"] : content];
    int n = 0;
    WCGLeaveDumpView(ms, mv, 0, mv, &n);
    WCGDiagLog(ms);
}
// 消息视图里带提示文字的视图：文字和内容对得上的（UILabel 优先）→ 否则类名像文字视图、看得见、面积最大的
static UIView *WCGLeaveFindTextView(UIView *mv, NSString *content, NSString **via) {
    WCGWeakBox *box = objc_getAssociatedObject(mv, &kWCGLeaveTextViewKey);
    UIView *c0 = box.view;
    if (c0 && [c0 isDescendantOfView:mv]) { if (via) *via = @"cached"; return c0; }
    NSString *probe = content.length > 6 ? [content substringToIndex:6] : content;
    UIView *match = nil, *texty = nil, *rich = nil; CGFloat texA = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[mv, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 250) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag == kWCGTagLeaveOverlay || (x != mv && x.hidden)) continue;
        if (x != mv && !rich && [NSStringFromClass([x class]) containsString:@"RichText"]) rich = x;   // 0.1-2b：设备上提示的字是 RichTextView 画的（读不到 text）
        if (x != mv) {
            NSString *t = WCGLeaveViewText(x, NULL);
            if (t.length && ([t containsString:probe] || [content containsString:t])) {
                if (!match || ([x isKindOfClass:[UILabel class]] && ![match isKindOfClass:[UILabel class]])) match = x;
                if ([x isKindOfClass:[UILabel class]]) break;
            }
            if (!t.length && WCGLeaveClsTexty(x) && ![x isKindOfClass:[UIImageView class]]) {
                CGFloat a = x.bounds.size.width * x.bounds.size.height;
                if (a > texA) { texA = a; texty = x; }
            }
        }
        if (d < 6) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    // 0.1-2b：UILabel 对得上 → 它；否则 RichTextView → 再按字 / 类名
    UIView *r = [match isKindOfClass:[UILabel class]] ? match : (rich ?: (match ?: texty));
    if (via) *via = r == rich && rich ? @"richtext" : (match ? @"text" : (texty ? @"cls" : @"none"));
    if (r) { WCGWeakBox *nb = [WCGWeakBox new]; nb.view = r; objc_setAssociatedObject(mv, &kWCGLeaveTextViewKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    return r;
}
static char kWCGLeaveHiddenAllKey;     // 0.1-2 cell 上：整块藏起来的原子视图 / 图层 [@[对象, 原值, 种类]]
static char kWCGLeavePillKey;          // 0.1-2b cell 上：@{v: 弱引用盒子(灰底胶囊), orig: 原 frame, set: 我们设的 frame}
static char kWCGLeaveLaterKey;         // 0.1-2 cell 上：布局前推迟重看的次数
static void WCGLeaveSysUnstyle(UITableViewCell *cell) {
    UILabel *ov = objc_getAssociatedObject(cell, &kWCGLeaveOverlayKey);
    if (ov) { WCGLeaveTipClear(ov); [ov removeFromSuperview]; objc_setAssociatedObject(cell, &kWCGLeaveOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    WCGWeakBox *hb = objc_getAssociatedObject(cell, &kWCGLeaveHiddenViewKey);
    UIView *hv = hb.view;
    NSNumber *a = hv ? objc_getAssociatedObject(hv, &kWCGLeaveHiddenAlphaKey) : nil;
    if (hv && a) { hv.alpha = a.doubleValue; objc_setAssociatedObject(hv, &kWCGLeaveHiddenAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (hb) objc_setAssociatedObject(cell, &kWCGLeaveHiddenViewKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // 0.1-2：整块藏的换回
    NSArray *all = objc_getAssociatedObject(cell, &kWCGLeaveHiddenAllKey);
    for (NSArray *e in all) {
        id o = e[0]; NSString *k = e[2];
        if ([k isEqualToString:@"a"]) ((UIView *)o).alpha = [e[1] doubleValue];
        else if ([k isEqualToString:@"v"]) ((UIView *)o).hidden = [e[1] boolValue];
        else ((CALayer *)o).hidden = [e[1] boolValue];
    }
    if (all) objc_setAssociatedObject(cell, &kWCGLeaveHiddenAllKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // 0.1-2b：灰底胶囊的 frame 换回
    NSDictionary *pd = objc_getAssociatedObject(cell, &kWCGLeavePillKey);
    UIView *pv = [(WCGWeakBox *)pd[@"v"] view];
    if (pv && CGRectEqualToRect(pv.frame, [pd[@"set"] CGRectValue])) pv.frame = [pd[@"orig"] CGRectValue];
    if (pd) objc_setAssociatedObject(cell, &kWCGLeavePillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// 原文字视图的字体 / 颜色（font / textColor 核对后读，再看 attributedText 第一个字的属性）
static void WCGLeaveTextStyle(UIView *tv, UIFont **font, UIColor **color) {
    UIFont *f = nil; UIColor *c = nil;
    @try {
        if ([tv respondsToSelector:@selector(font)]) { id v = [tv valueForKey:@"font"]; if ([v isKindOfClass:[UIFont class]]) f = v; }
        if ([tv respondsToSelector:@selector(textColor)]) { id v = [tv valueForKey:@"textColor"]; if ([v isKindOfClass:[UIColor class]]) c = v; }
        if ((!f || !c) && [tv respondsToSelector:@selector(attributedText)]) {
            id a = [tv valueForKey:@"attributedText"];
            if ([a isKindOfClass:[NSAttributedString class]] && [(NSAttributedString *)a length]) {
                NSDictionary *at = [(NSAttributedString *)a attributesAtIndex:0 effectiveRange:NULL];
                if (!f && [at[NSFontAttributeName] isKindOfClass:[UIFont class]]) f = at[NSFontAttributeName];
                if (!c && [at[NSForegroundColorAttributeName] isKindOfClass:[UIColor class]]) c = at[NSForegroundColorAttributeName];
            }
        }
    } @catch (__unused NSException *e) {}
    *font = f ?: [UIFont systemFontOfSize:13];   // 0.1-2：默认 13
    *color = c ?: [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) { return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.5 alpha:1] : [UIColor colorWithWhite:0.6 alpha:1]; }];
}
// 0.1-2：消息视图图层树里写着提示文字的 CATextLayer（≤ 9 层）
static CATextLayer *WCGLeaveFindTextLayer(CALayer *root, NSString *probe, int d) {
    for (CALayer *l in root.sublayers) {
        if ([l isKindOfClass:[CATextLayer class]]) {
            id st = ((CATextLayer *)l).string;
            NSString *t = [st isKindOfClass:[NSAttributedString class]] ? [(NSAttributedString *)st string] : ([st isKindOfClass:[NSString class]] ? st : nil);
            if (t.length && [t containsString:probe]) return (CATextLayer *)l;
        }
        if (d < 9) { CATextLayer *r = WCGLeaveFindTextLayer(l, probe, d + 1); if (r) return r; }
    }
    return nil;
}
// 0.1-2：CATextLayer 的字体 / 颜色（string 是富文本先取第一个字的属性）
static void WCGLeaveLayerTextStyle(CATextLayer *tl, UIFont **font, UIColor **color) {
    UIFont *f = nil; UIColor *c = nil;
    id st = tl.string;
    if ([st isKindOfClass:[NSAttributedString class]] && [(NSAttributedString *)st length]) {
        NSDictionary *at = [(NSAttributedString *)st attributesAtIndex:0 effectiveRange:NULL];
        if ([at[NSFontAttributeName] isKindOfClass:[UIFont class]]) f = at[NSFontAttributeName];
        if ([at[NSForegroundColorAttributeName] isKindOfClass:[UIColor class]]) c = at[NSForegroundColorAttributeName];
    }
    if (!f && tl.fontSize > 4) f = [UIFont systemFontOfSize:tl.fontSize];
    if (!c && tl.foregroundColor) c = [UIColor colorWithCGColor:tl.foregroundColor];
    UIFont *df = nil; UIColor *dc = nil;
    WCGLeaveTextStyle(nil, &df, &dc);
    *font = f ?: df; *color = c ?: dc;
}
// 0.1-2：找不到能改字的视图：消息视图的子视图 / 纯图层全部藏掉（原值记在 cell 上，换回用），返回原来内容的并集（contentView 坐标）；
// 消息视图自己有 contents（自绘）就把它整个 alpha 0。已经藏过的不重记；微信后来又显示 / 新加的再藏
static CGRect WCGLeaveSysHideAll(UITableViewCell *cell, UIView *mv, int *nOut) {
    NSMutableArray *all = objc_getAssociatedObject(cell, &kWCGLeaveHiddenAllKey);
    if (!all) { all = [NSMutableArray array]; objc_setAssociatedObject(cell, &kWCGLeaveHiddenAllKey, all, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSMutableSet *known = [NSMutableSet set];
    for (NSArray *e in all) [known addObject:[NSValue valueWithNonretainedObject:e[0]]];
    CGRect u = CGRectNull;
    int n = 0;
    UILabel *ov = objc_getAssociatedObject(cell, &kWCGLeaveOverlayKey);
    for (UIView *sv in mv.subviews) {
        if (sv == ov || sv.tag == kWCGTagLeaveOverlay) continue;
        BOOL k = [known containsObject:[NSValue valueWithNonretainedObject:sv]];
        if (!k && sv.hidden) continue;   // 原来就藏着的不管
        if (!k) { [all addObject:@[sv, @(sv.hidden), @"v"]]; }
        CGRect f = [sv convertRect:sv.bounds toView:cell.contentView];
        if (f.size.width > 1 && f.size.height > 1) u = CGRectUnion(u, f);
        if (!sv.hidden) sv.hidden = YES;
        n++;
    }
    for (CALayer *l in mv.layer.sublayers) {
        if ([l.delegate isKindOfClass:[UIView class]]) continue;
        BOOL k = [known containsObject:[NSValue valueWithNonretainedObject:l]];
        if (!k && l.hidden) continue;
        if (!k) [all addObject:@[l, @(l.hidden), @"l"]];
        CGRect f = [mv.layer convertRect:l.frame toLayer:cell.contentView.layer];
        if (f.size.width > 1 && f.size.height > 1) u = CGRectUnion(u, f);
        if (!l.hidden) l.hidden = YES;
        n++;
    }
    if (mv.layer.contents) {
        BOOL k = [known containsObject:[NSValue valueWithNonretainedObject:mv]];
        if (!k) [all addObject:@[mv, @(mv.alpha), @"a"]];
        if (mv.alpha > 0.001) mv.alpha = 0;
        n++;
    }
    if (nOut) *nOut = n;
    if (CGRectIsNull(u)) u = CGRectInset([mv convertRect:mv.bounds toView:cell.contentView], 16, 0);   // 没有子内容：消息视图左右各缩 16
    return u;
}
// 0.1-2：消息视图还没布局（大小为 0）：主线程推迟重看，每次「没大小」最多推两次（一次下一轮、一次 0.2 秒后），不转圈
static void WCGLeaveSysLater(UITableViewCell *cell) {
    int n = [objc_getAssociatedObject(cell, &kWCGLeaveLaterKey) intValue];
    if (n >= 2) return;
    objc_setAssociatedObject(cell, &kWCGLeaveLaterKey, @(n + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UITableViewCell *wc = cell;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(n == 0 ? 0 : 0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UITableViewCell *c = wc;
        if (c.window) { @try { WCGLeaveTipCellApply(c); } @catch (__unused NSException *e) {} }
    });
}
// 0.1-2b 第 6 项：RichTextView 的灰底胶囊：同一个父视图里、看得见、frame 包住文字视图（容差 1pt）的兄弟视图里面积最小的
static UIView *WCGLeavePillFor(UITableViewCell *cell, UIView *tv) {
    // 上次认到的（我们改过大小后可能比文字视图窄，不再「包住」它）
    UIView *prev = [(WCGWeakBox *)[(NSDictionary *)objc_getAssociatedObject(cell, &kWCGLeavePillKey) objectForKey:@"v"] view];
    if (prev && prev.superview == tv.superview && !prev.hidden) return prev;
    UIView *best = nil; CGFloat bestA = CGFLOAT_MAX;
    CGRect tf = tv.frame;
    for (UIView *x in tv.superview.subviews) {
        if (x == tv || x.hidden || x.alpha < 0.01 || x.tag == kWCGTagLeaveOverlay) continue;
        if (!CGRectContainsRect(CGRectInset(x.frame, -1, -1), tf)) continue;
        CGFloat a = x.bounds.size.width * x.bounds.size.height;
        if (a < bestA) { bestA = a; best = x; }
    }
    return best;
}
// 按我们的文字给胶囊定大小（多行可以；不超出 cell），返回标签该放的位置（contentView 坐标）；胶囊原 frame 记在 cell 上
static CGRect WCGLeavePillLayout(UITableViewCell *cell, UIView *tv, UIView *pill, NSString *content, UIFont *font) {
    NSMutableDictionary *pd = [objc_getAssociatedObject(cell, &kWCGLeavePillKey) mutableCopy];
    if (pd && [(WCGWeakBox *)pd[@"v"] view] != pill) { UIView *old = [(WCGWeakBox *)pd[@"v"] view]; if (old && CGRectEqualToRect(old.frame, [pd[@"set"] CGRectValue])) old.frame = [pd[@"orig"] CGRectValue]; pd = nil; }
    if (!pd) { pd = [NSMutableDictionary dictionary]; WCGWeakBox *b = [WCGWeakBox new]; b.view = pill; pd[@"v"] = b; }
    // 胶囊现在的 frame 不是我们设的 = 微信重新排过：它就是原 frame
    if (!pd[@"set"] || !CGRectEqualToRect(pill.frame, [pd[@"set"] CGRectValue])) pd[@"orig"] = [NSValue valueWithCGRect:pill.frame];
    CGRect po = [pd[@"orig"] CGRectValue], tf = tv.frame;
    CGFloat padX = MAX(4, tf.origin.x - po.origin.x), padY = MAX(1, tf.origin.y - po.origin.y);
    UIView *sup = pill.superview;
    CGFloat SW = sup.bounds.size.width;
    CGFloat maxTW = MAX(40, SW - 32 - padX * 2);
    CGRect tr = [content boundingRectWithSize:CGSizeMake(maxTW, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName: font} context:nil];
    CGFloat tw = ceil(tr.size.width) + 1, th = ceil(tr.size.height);
    CGFloat pw = MIN(SW - 32, tw + padX * 2), ph = MAX(po.size.height, th + padY * 2);
    CGFloat px = round(CGRectGetMidX(po) - pw / 2.0);
    px = MAX(16, MIN(px, SW - 16 - pw));
    CGFloat py = po.origin.y;
    // 不超出 cell：换到 contentView 坐标量
    UIView *cv = cell.contentView;
    CGRect inCV = [sup convertRect:CGRectMake(px, py, pw, ph) toView:cv];
    CGFloat CH = cv.bounds.size.height;
    if (ph > CH) { ph = CH; inCV.size.height = CH; }
    if (CGRectGetMaxY(inCV) > CH) { CGFloat dy = CGRectGetMaxY(inCV) - CH; py -= dy; inCV.origin.y -= dy; }
    if (inCV.origin.y < 0) { py -= inCV.origin.y; inCV.origin.y = 0; }
    CGRect nf = CGRectMake(px, py, pw, ph);
    if (!CGRectEqualToRect(pill.frame, nf)) pill.frame = nf;
    pd[@"set"] = [NSValue valueWithCGRect:nf];
    objc_setAssociatedObject(cell, &kWCGLeavePillKey, pd, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return CGRectInset(inCV, padX, padY);
}
static void WCGLeaveSysStyle(UITableViewCell *cell, UIView *mv, NSString *content, NSString *group) {
    // 0.1-2：0.1-1 在 UITableViewCell layoutSubviews 里看时消息视图还是 {0,0}（没布局）——推迟，等 SystemMessageCellView 自己的布局钩子 / 下一轮
    if (mv.bounds.size.width < 1 || mv.bounds.size.height < 1) { WCGLeaveSysLater(cell); return; }
    objc_setAssociatedObject(cell, &kWCGLeaveLaterKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGLeaveTreeDump(mv, content);
    NSString *via = nil;
    UIView *tv = WCGLeaveFindTextView(mv, content, &via);
    if ([tv isKindOfClass:[UILabel class]]) { WCGLeaveSysUnstyle(cell); WCGLeaveTipApplyLabel((UILabel *)tv, cell.contentView, group); return; }
    UIFont *font = nil; UIColor *color = nil;
    CGRect fr;
    int hidN = 0;
    UIView *pill = nil;      // 0.1-2b
    BOOL pillMode = NO;      // 0.1-2b：标签在灰底胶囊里，不再放宽 / 撑高
    UILabel *ov = objc_getAssociatedObject(cell, &kWCGLeaveOverlayKey);
    if (tv) {
        // 带文字的别的视图：藏它自己，盖我们的标签（0.1-1）
        WCGWeakBox *hb = objc_getAssociatedObject(cell, &kWCGLeaveHiddenViewKey);
        if ((hb.view && hb.view != tv) || objc_getAssociatedObject(cell, &kWCGLeaveHiddenAllKey)) { WCGLeaveSysUnstyle(cell); ov = nil; }
        NSNumber *savedA = objc_getAssociatedObject(tv, &kWCGLeaveHiddenAlphaKey);
        if (!savedA) {
            objc_setAssociatedObject(tv, &kWCGLeaveHiddenAlphaKey, @(tv.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            WCGWeakBox *nb = [WCGWeakBox new]; nb.view = tv;
            objc_setAssociatedObject(cell, &kWCGLeaveHiddenViewKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (tv.alpha > 0.001) tv.alpha = 0;
        WCGLeaveTextStyle(tv, &font, &color);
        fr = [tv convertRect:tv.bounds toView:cell.contentView];
        // 0.1-2b：RichTextView：灰底胶囊按我们的字定大小，标签放进胶囊里（按胶囊的坐标算，再换到 contentView）
        if ([NSStringFromClass([tv class]) containsString:@"RichText"]) {
            pill = WCGLeavePillFor(cell, tv);
            if (pill) {
                @try { fr = WCGLeavePillLayout(cell, tv, pill, content, font); pillMode = YES; } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"leave tip sys EXC stage=pill %@", e.reason]); }
            }
        }
    } else {
        // 0.1-2：没有能读字的视图（字画在图层里 / 自绘）：消息视图的子视图和图层全藏，盖我们的标签（区域 = 原内容并集）
        if (objc_getAssociatedObject(cell, &kWCGLeaveHiddenViewKey)) { WCGLeaveSysUnstyle(cell); ov = nil; }
        NSString *probe = content.length > 6 ? [content substringToIndex:6] : content;
        CATextLayer *tl = WCGLeaveFindTextLayer(mv.layer, probe, 0);
        if (tl) { WCGLeaveLayerTextStyle(tl, &font, &color); via = @"textLayer"; }
        else { WCGLeaveTextStyle(nil, &font, &color); via = @"hideAll"; }
        fr = WCGLeaveSysHideAll(cell, mv, &hidN);
        if (tl) { CGRect tf = [tl convertRect:tl.bounds toLayer:cell.contentView.layer]; if (tf.size.width > 1 && tf.size.height > 1) fr = tf; }
    }
    if (!ov || ov.superview != cell.contentView) {
        [ov removeFromSuperview];
        ov = [UILabel new];
        ov.tag = kWCGTagLeaveOverlay;
        ov.numberOfLines = 0;
        ov.textAlignment = NSTextAlignmentCenter;
        ov.backgroundColor = [UIColor clearColor];
        [cell.contentView addSubview:ov];
        objc_setAssociatedObject(cell, &kWCGLeaveOverlayKey, ov, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (font && ![ov.font isEqual:font]) ov.font = font;
    if (color && ![ov.textColor isEqual:color]) ov.textColor = color;
    // 原视图比文字窄时（自绘视图常按文字大小），左右放宽到 contentView 两边留 16，居中不变
    if (!pillMode) {
    CGFloat W = cell.contentView.bounds.size.width, mid = CGRectGetMidX(fr);
    CGFloat half = MIN(mid - 16, W - 16 - mid);
    if (half * 2 > fr.size.width) fr = CGRectMake(mid - half, fr.origin.y, half * 2, fr.size.height);
    CGFloat need = ceil([content boundingRectWithSize:CGSizeMake(fr.size.width, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName: ov.font} context:nil].size.height);
    if (need > fr.size.height) fr = CGRectMake(fr.origin.x, CGRectGetMidY(fr) - need / 2.0, fr.size.width, need);   // 微信给的高不够（多行）：往上下撑开，居中
    }
    WCGSetFrameIfNeeded(ov, fr);
    if (![ov.attributedText.string isEqualToString:content]) {
        WCGLeaveTipClear(ov);
        ov.attributedText = [[NSAttributedString alloc] initWithString:content attributes:@{NSFontAttributeName: ov.font, NSForegroundColorAttributeName: ov.textColor ?: [UIColor grayColor]}];
    }
    WCGLeaveTipApplyLabel(ov, cell.contentView, group);
    static int nLog = 0;
    if (nLog < 6) { nLog++; WCGDiagLog([NSString stringWithFormat:@"leave tip sys overlay tv=%@ via=%@ hid=%d frame=%@ font=%.1f pill=%@", tv ? NSStringFromClass([tv class]) : @"-", via, hidN, NSStringFromCGRect(fr), ov.font.pointSize,
        pill ? [NSString stringWithFormat:@"%@%@", NSStringFromClass([pill class]), NSStringFromCGRect(pill.frame)] : @"-"]); }
}
static void WCGLeaveAvHookClass(Class c);
// cell 里的消息视图和它的 wrap（contentView 下 ≤ 3 层，responds viewModel → messageWrap，都核对）
static UIView *WCGLeaveMsgViewOf(UITableViewCell *cell, id *wrapOut) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell.contentView, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 40) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != cell.contentView && [x respondsToSelector:@selector(viewModel)]) {
            id vm = nil, w = nil;
            @try { vm = [x valueForKey:@"viewModel"]; if ([vm respondsToSelector:@selector(messageWrap)]) w = [vm valueForKey:@"messageWrap"]; } @catch (__unused NSException *ex) { w = nil; }
            if (w) { *wrapOut = w; return x; }
        }
        if (d < 3) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    return nil;
}
// ---------- 0.1-2：系统消息视图（SystemMessageCellView）自己的布局钩子 ----------
// 0.1-1 设备诊断：UITableViewCell layoutSubviews 时 SystemMessageCellView 还是 {0,0}，所以找不到字。退群监控开着时给它运行时装
// layoutSubviews / didMoveToWindow（核对返回 void、0 参数；类和它已装的父 / 子类不重复装，免得原 IMP 查表转圈），%orig 之后有大小就重看所在 cell。
static NSMutableDictionary<NSString *, NSValue *> *gWCGLeaveSysOrig = nil;   // 「类|方法」→ 原 IMP
static NSMutableSet<NSString *> *gWCGLeaveSysCls = nil;
static BOOL gWCGLeaveSysBusy = NO;
static IMP WCGLeaveSysOrigFor(id self, SEL _cmd) {
    for (Class c = object_getClass(self); c; c = class_getSuperclass(c)) {
        NSValue *v = gWCGLeaveSysOrig[[NSString stringWithFormat:@"%s|%s", class_getName(c), sel_getName(_cmd)]];
        if (v) return (IMP)v.pointerValue;
    }
    return NULL;
}
static void WCGLeaveSysPing(UIView *mv) {
    if (gWCGLeaveSysBusy || !WCGLeaveMonitorEnabled() || !mv.window) return;
    if (mv.bounds.size.width < 1 || mv.bounds.size.height < 1) return;
    UITableViewCell *cell = nil;
    int d = 0;
    for (UIView *v = mv.superview; v && d < 8 && !cell; v = v.superview, d++) if ([v isKindOfClass:[UITableViewCell class]]) cell = (UITableViewCell *)v;
    if (!cell) return;
    gWCGLeaveSysBusy = YES;
    @try { WCGLeaveTipCellApply(cell); } @catch (__unused NSException *e) {}
    gWCGLeaveSysBusy = NO;
}
static void WCGLeaveSysLayoutHook(UIView *self, SEL _cmd) {
    IMP o = WCGLeaveSysOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL))o)(self, _cmd);
    WCGLeaveSysPing(self);
}
static void WCGLeaveSysWindowHook(UIView *self, SEL _cmd) {
    IMP o = WCGLeaveSysOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL))o)(self, _cmd);
    if (!self.window || !WCGLeaveMonitorEnabled()) return;
    __weak UIView *w = self;
    dispatch_async(dispatch_get_main_queue(), ^{ WCGLeaveSysPing(w); });   // 进窗口时多半还没布局：下一轮再看
}
// 主线程调；每个类一次
static void WCGLeaveSysHookClass(Class c) {
    if (!c || ![c isSubclassOfClass:[UIView class]]) return;
    if (!gWCGLeaveSysCls) { gWCGLeaveSysCls = [NSMutableSet set]; gWCGLeaveSysOrig = [NSMutableDictionary dictionary]; }
    NSString *cn = NSStringFromClass(c);
    if ([gWCGLeaveSysCls containsObject:cn] || gWCGLeaveSysCls.count > 4) return;
    [gWCGLeaveSysCls addObject:cn];
    for (NSString *oc in gWCGLeaveSysCls) {
        Class o2 = NSClassFromString(oc);
        if (o2 && o2 != c && ([o2 isSubclassOfClass:c] || [c isSubclassOfClass:o2])) { WCGDiagLog([NSString stringWithFormat:@"leave sys hooks skip cls=%@ (related %@)", cn, oc]); return; }
    }
    NSMutableArray *done = [NSMutableArray array];
    for (NSString *sn in @[@"layoutSubviews", @"didMoveToWindow"]) {
        SEL sel = NSSelectorFromString(sn);
        Method m = class_getInstanceMethod(c, sel);
        char rt[8] = {0};
        if (m) method_getReturnType(m, rt, sizeof(rt));
        if (!m || rt[0] != 'v' || method_getNumberOfArguments(m) != 2) continue;
        IMP orig = NULL;
        @try { MSHookMessageEx(c, sel, [sn isEqualToString:@"layoutSubviews"] ? (IMP)WCGLeaveSysLayoutHook : (IMP)WCGLeaveSysWindowHook, &orig); } @catch (__unused NSException *e) { orig = NULL; }
        if (!orig) continue;
        gWCGLeaveSysOrig[[NSString stringWithFormat:@"%@|%@", cn, sn]] = [NSValue valueWithPointer:(const void *)orig];
        [done addObject:sn];
    }
    WCGDiagLog([NSString stringWithFormat:@"leave sys hooks cls=%@: %@", cn, done.count ? [done componentsJoinedByString:@","] : @"none"]);
}
// UITableViewCell layoutSubviews 调（退群监控开着才进来）；0.1-2 起 SystemMessageCellView 布局钩子 / 推迟重看也调
void WCGLeaveTipCellApply(UITableViewCell *cell) {
    if (!WCGLeaveMonitorEnabled() || !cell.window) return;
    Class cc = NSClassFromString(@"BaseMsgContentViewController");
    UIViewController *vc = nil;
    for (UIResponder *r = cell.nextResponder; r && !vc; r = r.nextResponder) if ([r isKindOfClass:[UIViewController class]]) vc = (UIViewController *)r;
    if (!cc || ![vc isKindOfClass:cc]) return;   // 只管聊天页
    id wrap = nil;
    UIView *mv = WCGLeaveMsgViewOf(cell, &wrap);
    if (mv) {
        // 0.1-1：学微信点头像打开资料的路：消息视图的 delegate 类也装记录钩子（每个类一次）
        @try { if ([mv respondsToSelector:@selector(delegate)]) { id dg = [mv valueForKey:@"delegate"]; if (dg) WCGLeaveAvHookClass([dg class]); } } @catch (__unused NSException *e) {}
        unsigned int type = 0;
        NSString *content = nil, *from = nil;
        @try {
            if ([wrap respondsToSelector:@selector(m_uiMessageType)]) type = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue];
            if (type == 10000) { content = [wrap valueForKey:@"m_nsContent"]; from = [wrap valueForKey:@"m_nsFromUsr"]; }
        } @catch (__unused NSException *e) { content = nil; }
        if (type == 10000) WCGLeaveSysHookClass([mv class]);   // 0.1-2：系统消息视图类自己的布局钩子（每类一次）
        NSArray *nr = nil, *us = nil; NSString *g = nil; NSValue *tr = nil;
        if ([content isKindOfClass:[NSString class]] && WCGLeaveTipInfo(content, &nr, &us, &g, &tr)) {
            // 0.1-2b：0.1-2 设备上树记完之后什么也没记（多半是中途抛了异常被外层吞掉）：这里接住并记下来
            @try { WCGLeaveSysStyle(cell, mv, content, g.length ? g : ([from isKindOfClass:[NSString class]] && [from hasSuffix:@"@chatroom"] ? from : nil)); }
            @catch (NSException *e) { static int ne = 0; if (ne++ < 4) WCGDiagLog([NSString stringWithFormat:@"leave tip sys EXC stage=style %@: %@", e.name, e.reason]); }
            return;
        }
        WCGLeaveSysUnstyle(cell);
        if (type != 10000) return;   // 普通消息 cell：不再逐个扫 UILabel
    }
    // 认不出消息视图：照 0.1-0 扫 UILabel
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell.contentView, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 120) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag == kWCGTagLeaveOverlay) continue;
        if ([x isKindOfClass:[UILabel class]]) { if (((UILabel *)x).text.length >= 2) WCGLeaveTipApplyLabel((UILabel *)x, cell.contentView, nil); continue; }
        if (d < 6) for (UIView *c in x.subviews) if (![c isKindOfClass:[UIButton class]]) [q addObject:@[c, @(d + 1)]];
    }
}
// 设置改了：刷可见的聊天 cell
void WCGLeaveTipRefreshVisible(void) {
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        UIViewController *chat = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
        UITableView *tv = chat.isViewLoaded ? WCGFindTableView(chat.view) : nil;
        for (UITableViewCell *c in tv.visibleCells) [c setNeedsLayout];
    }
}
// ---------- 打开资料页（类名 / 方法名都是猜的，逐个核对）----------
static id WCGLeaveContactFor(NSString *usr, NSString *group, NSString **via) {
    id mgr = WCGLeaveContactMgr();
    id c = nil;
    @try {
        if ([mgr respondsToSelector:@selector(getContactByName:)]) { c = [mgr getContactByName:usr]; if (c) *via = @"getContactByName"; }
        // 群成员不是好友时：猜的查找接口（1 个对象参数、返回对象）
        for (NSString *sn in @[@"getContactForSearchByName:", @"getContactByNameFromCache:"]) {
            if (c && WCGLeaveStrKey(c, @[@"m_nsUsrName"]).length) break;
            SEL sel = NSSelectorFromString(sn);
            Method m = [mgr respondsToSelector:sel] ? class_getInstanceMethod([mgr class], sel) : NULL;
            char rt[8] = {0};
            if (m) method_getReturnType(m, rt, sizeof(rt));
            if (!m || method_getNumberOfArguments(m) != 3 || rt[0] != '@') continue;
            id c2 = ((id (*)(id, SEL, id))objc_msgSend)(mgr, sel, usr);
            if (c2) { c = c2; *via = sn; }
        }
        // 0.1-2：群成员查找（猜的，按名字规则挑）：CContactMgr / CGroupMgr / 群联系人的 m_chatRoomData 上名字以 get 开头、含 member、
        // 返回对象、1～2 个对象参数的方法（每个对象最多试 6 个），参数 (用户名) / (用户名, 群) / (群, 用户名)；结果必须是 CContact 且用户名对得上
        if ((!c || !WCGLeaveStrKey(c, @[@"m_nsUsrName"]).length) && group.length) {
            id gm = nil;
            Class gmc = NSClassFromString(@"CGroupMgr");
            if (gmc) @try { gm = [[[NSClassFromString(@"MMContext") currentContext] serviceCenter] getService:gmc]; } @catch (__unused NSException *e) { gm = nil; }
            id room = nil, roomData = nil;
            @try { if ([mgr respondsToSelector:@selector(getContactByName:)]) room = [mgr getContactByName:group]; } @catch (__unused NSException *e) { room = nil; }
            @try { if ([room respondsToSelector:NSSelectorFromString(@"m_chatRoomData")]) roomData = [room valueForKey:@"m_chatRoomData"]; } @catch (__unused NSException *e) { roomData = nil; }
            Class ccls = NSClassFromString(@"CContact");
            NSArray *owners = @[mgr ?: [NSNull null], gm ?: [NSNull null], roomData ?: [NSNull null]];
            NSArray *ownerNames = @[@"mgr", @"group", @"roomData"];
            for (NSUInteger oi = 0; oi < owners.count && (!c || !WCGLeaveStrKey(c, @[@"m_nsUsrName"]).length); oi++) {
                id own = owners[oi];
                if (own == [NSNull null] || [own isKindOfClass:[NSString class]] || [own isKindOfClass:[NSData class]] || [own isKindOfClass:[NSArray class]] || [own isKindOfClass:[NSDictionary class]]) continue;
                unsigned int mn = 0;
                Method *ml = class_copyMethodList(object_getClass(own), &mn);
                int tried = 0;
                for (unsigned int mi = 0; mi < mn && tried < 6; mi++) {
                    NSString *sn = NSStringFromSelector(method_getName(ml[mi]));
                    NSString *lo = sn.lowercaseString;
                    if (![lo hasPrefix:@"get"] || ![lo containsString:@"member"]) continue;
                    unsigned int na = method_getNumberOfArguments(ml[mi]);
                    char rt[8] = {0};
                    method_getReturnType(ml[mi], rt, sizeof(rt));
                    if (rt[0] != '@' || na < 3 || na > 4) continue;
                    BOOL objs = YES;
                    for (unsigned int k = 2; k < na; k++) { char at[8] = {0}; method_getArgumentType(ml[mi], k, at, sizeof(at)); if (at[0] != '@') objs = NO; }
                    if (!objs) continue;
                    tried++;
                    SEL sel = method_getName(ml[mi]);
                    NSArray *argSets = na == 3 ? @[@[usr]] : @[@[usr, group], @[group, usr]];
                    for (NSArray *as in argSets) {
                        id r = nil;
                        @try {
                            r = na == 3 ? ((id (*)(id, SEL, id))objc_msgSend)(own, sel, as[0]) : ((id (*)(id, SEL, id, id))objc_msgSend)(own, sel, as[0], as[1]);
                        } @catch (__unused NSException *e) { r = nil; }
                        if (ccls && [r isKindOfClass:ccls] && [WCGLeaveStrKey(r, @[@"m_nsUsrName"]) isEqualToString:usr]) {
                            c = r; *via = [NSString stringWithFormat:@"%@.%@", ownerNames[oi], sn];
                            break;
                        }
                    }
                    if (c && WCGLeaveStrKey(c, @[@"m_nsUsrName"]).length) break;
                }
                free(ml);
            }
        }
        // 还没有：自己造一个只有用户名的 CContact（资料页自己按用户名去拉）
        if (!c || !WCGLeaveStrKey(c, @[@"m_nsUsrName"]).length) {
            Class cc = NSClassFromString(@"CContact");
            if (cc) {
                id n = [[cc alloc] init];
                @try { [n setValue:usr forKey:@"m_nsUsrName"]; c = n; *via = @"stub"; } @catch (__unused NSException *e) {}
                @try { if (group.length) [n setValue:group forKey:@"m_nsChatRoomUsrName"]; } @catch (__unused NSException *e) {}   // 猜的键，失败没关系
            }
        }
    } @catch (__unused NSException *e) {}
    return c;
}
// ---------- 0.1-1：学微信自己「点头像打开资料」的路 ----------
// 退群监控开着时，给 CommonMessageCellView、BaseMsgContentViewController、以及消息视图的 delegate 类（cell 钩子里第一次见到时）
// 运行时装记录钩子：只挑这个类自己的方法里名字同时含 head/avatar 和 click/tap/touch/press、不含 long、返回 void、0～2 个对象参数的
// （每类最多 12 个；同名方法已装在它的父类 / 子类上就跳过，免得原 IMP 查表转圈）。钩子只记诊断 `leave learn avatar fire cls= sel= args= usr=` 再调原方法，
// 不改任何参数。触发者不是视图（控制器 / delegate）、1 个参数且是 CContact / CMessageWrap / NSString 时，把「类|方法|参数种类」记进 kWCGKeyLeaveProfileLearn，
// 点退群提示里的名字时先走它（目标：聊天页本身，或聊天页实例变量 / 可见消息视图的 delegate 里是这个类的对象；参数按种类现造），失败再走 0.1-0 的资料页尝试。
static NSMutableDictionary<NSString *, NSValue *> *gWCGLeaveAvOrig = nil;      // 「类|方法」→ 原 IMP
static NSMutableDictionary<NSString *, NSMutableArray *> *gWCGLeaveAvSelCls = nil;   // 方法 → 装过的类
static NSMutableSet<NSString *> *gWCGLeaveAvClsDone = nil;
static int gWCGLeaveAvLogN = 0;
static IMP WCGLeaveAvOrigFor(id self, SEL _cmd, Class *hitCls) {
    IMP imp = NULL;
    os_unfair_lock_lock(&gWCGLeaveLock);
    for (Class c = object_getClass(self); c && !imp; c = class_getSuperclass(c)) {
        NSValue *v = gWCGLeaveAvOrig[[NSString stringWithFormat:@"%s|%s", class_getName(c), sel_getName(_cmd)]];
        if (v) { imp = (IMP)v.pointerValue; if (hitCls) *hitCls = c; }
    }
    os_unfair_lock_unlock(&gWCGLeaveLock);
    return imp;
}
static NSString *WCGLeaveArgKind(id a) {
    if (!a) return @"nil";
    Class cc = NSClassFromString(@"CContact"), wc = NSClassFromString(@"CMessageWrap");
    if (cc && [a isKindOfClass:cc]) return @"CContact";
    if (wc && [a isKindOfClass:wc]) return @"CMessageWrap";
    if ([a isKindOfClass:[NSString class]]) return @"NSString";
    return NSStringFromClass([a class]);
}
static void WCGLeaveAvSeen(id self, SEL _cmd, Class hit, NSArray *args) {
    if (!WCGLeaveMonitorEnabled()) return;
    @try {
        NSMutableArray *kinds = [NSMutableArray array];
        NSString *usr = nil;
        for (id a in args) {
            [kinds addObject:WCGLeaveArgKind(a)];
            if (!usr && a != [NSNull null]) usr = WCGLeaveStrKey(a, @[@"m_nsRealChatUsr", @"m_nsUsrName"]);
        }
        if (gWCGLeaveAvLogN < 20) {
            gWCGLeaveAvLogN++;
            WCGDiagLog([NSString stringWithFormat:@"leave learn avatar fire cls=%@ hooked=%@ sel=%s args=%@ usr=%@", NSStringFromClass([self class]), NSStringFromClass(hit), sel_getName(_cmd),
                kinds.count ? [kinds componentsJoinedByString:@","] : @"-", usr ?: @"-"]);
        }
        if (![self isKindOfClass:[UIView class]] && kinds.count == 1 && ([kinds[0] isEqualToString:@"CContact"] || [kinds[0] isEqualToString:@"CMessageWrap"] || [kinds[0] isEqualToString:@"NSString"])) {
            NSString *v = [NSString stringWithFormat:@"%@|%s|%@", NSStringFromClass(hit), sel_getName(_cmd), kinds[0]];
            if (![[[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyLeaveProfileLearn] isEqualToString:v]) {
                WCGSetPref(kWCGKeyLeaveProfileLearn, v);
                WCGDiagLog([NSString stringWithFormat:@"leave learn avatar saved %@", v]);
            }
        }
    } @catch (__unused NSException *e) {}
}
static void WCGLeaveAvHook0(id self, SEL _cmd) {
    Class hit = Nil;
    IMP o = WCGLeaveAvOrigFor(self, _cmd, &hit);
    WCGLeaveAvSeen(self, _cmd, hit, @[]);
    if (o) ((void (*)(id, SEL))o)(self, _cmd);
}
static void WCGLeaveAvHook1(id self, SEL _cmd, id a) {
    Class hit = Nil;
    IMP o = WCGLeaveAvOrigFor(self, _cmd, &hit);
    WCGLeaveAvSeen(self, _cmd, hit, @[a ?: [NSNull null]]);
    if (o) ((void (*)(id, SEL, id))o)(self, _cmd, a);
}
static void WCGLeaveAvHook2(id self, SEL _cmd, id a, id b) {
    Class hit = Nil;
    IMP o = WCGLeaveAvOrigFor(self, _cmd, &hit);
    WCGLeaveAvSeen(self, _cmd, hit, @[a ?: [NSNull null], b ?: [NSNull null]]);
    if (o) ((void (*)(id, SEL, id, id))o)(self, _cmd, a, b);
}
static BOOL WCGLeaveAvNameOK(NSString *sn) {
    NSString *l = sn.lowercaseString;
    if ([l containsString:@"long"]) return NO;
    BOOL who = [l containsString:@"head"] || [l containsString:@"avatar"];
    BOOL act = [l containsString:@"click"] || [l containsString:@"tap"] || [l containsString:@"touch"] || [l containsString:@"press"];
    return who && act;
}
// 主线程调；每个类一次
static void WCGLeaveAvHookClass(Class c) {
    if (!c || !WCGLeaveMonitorEnabled()) return;
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ WCGLeaveAvHookClass(c); }); return; }
    NSString *cn = NSStringFromClass(c);
    if (!gWCGLeaveAvClsDone) { gWCGLeaveAvClsDone = [NSMutableSet set]; gWCGLeaveAvOrig = [NSMutableDictionary dictionary]; gWCGLeaveAvSelCls = [NSMutableDictionary dictionary]; }
    if ([gWCGLeaveAvClsDone containsObject:cn] || gWCGLeaveAvClsDone.count > 8) return;
    [gWCGLeaveAvClsDone addObject:cn];
    if ([cn hasPrefix:@"UI"] || [cn hasPrefix:@"NS"] || [cn hasPrefix:@"_"] || [cn hasPrefix:@"WCG"]) return;
    unsigned int n = 0;
    Method *ms = class_copyMethodList(c, &n);
    NSMutableArray *done = [NSMutableArray array];
    for (unsigned int i = 0; i < n && done.count < 12; i++) {
        SEL sel = method_getName(ms[i]);
        NSString *sn = NSStringFromSelector(sel);
        if (!WCGLeaveAvNameOK(sn)) continue;
        unsigned int na = method_getNumberOfArguments(ms[i]);
        char rt[8] = {0};
        method_getReturnType(ms[i], rt, sizeof(rt));
        if (rt[0] != 'v' || na < 2 || na > 4) continue;
        BOOL objs = YES;
        for (unsigned int k = 2; k < na; k++) { char at[8] = {0}; method_getArgumentType(ms[i], k, at, sizeof(at)); if (at[0] != '@') objs = NO; }
        if (!objs) continue;
        BOOL clash = NO;
        for (NSString *oc in gWCGLeaveAvSelCls[sn]) { Class o2 = NSClassFromString(oc); if (o2 && ([o2 isSubclassOfClass:c] || [c isSubclassOfClass:o2])) clash = YES; }
        if (clash) continue;
        IMP rep = na == 2 ? (IMP)WCGLeaveAvHook0 : (na == 3 ? (IMP)WCGLeaveAvHook1 : (IMP)WCGLeaveAvHook2);
        IMP orig = NULL;
        @try { MSHookMessageEx(c, sel, rep, &orig); } @catch (__unused NSException *e) { orig = NULL; }
        if (!orig) continue;
        os_unfair_lock_lock(&gWCGLeaveLock);
        gWCGLeaveAvOrig[[NSString stringWithFormat:@"%@|%@", cn, sn]] = [NSValue valueWithPointer:(const void *)orig];
        os_unfair_lock_unlock(&gWCGLeaveLock);
        if (!gWCGLeaveAvSelCls[sn]) gWCGLeaveAvSelCls[sn] = [NSMutableArray array];
        [gWCGLeaveAvSelCls[sn] addObject:cn];
        [done addObject:sn];
    }
    free(ms);
    WCGDiagLog([NSString stringWithFormat:@"leave learn avatar hooks cls=%@: %@", cn, done.count ? [done componentsJoinedByString:@","] : @"none"]);
}
// 退群监控开关打开后（WCGLeaveHooksInstall）：固定的两个类
static void WCGLeaveAvHooksInstall(void) {
    for (NSString *cn in @[@"CommonMessageCellView", @"BaseMsgContentViewController"]) WCGLeaveAvHookClass(NSClassFromString(cn));
}
// 用学到的路打开：返回用了什么（nil = 没用上）
static NSString *WCGLeaveOpenViaLearned(NSString *usr, NSString *group, UIViewController *chat) {
    NSString *L = [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyLeaveProfileLearn];
    NSArray *p = [L componentsSeparatedByString:@"|"];
    if (p.count != 3 || !chat) return nil;
    Class c = NSClassFromString(p[0]);
    SEL sel = NSSelectorFromString(p[1]);
    NSString *kind = p[2];
    if (!c) return nil;
    id target = [chat isKindOfClass:c] ? chat : nil;
    // 聊天页的实例变量里找这个类的对象（只看对象类型的，一层）
    for (Class k = [chat class]; !target && k && k != [UIViewController class]; k = class_getSuperclass(k)) {
        unsigned int n = 0;
        Ivar *iv = class_copyIvarList(k, &n);
        for (unsigned int i = 0; i < n && !target; i++) {
            const char *ty = ivar_getTypeEncoding(iv[i]);
            if (!ty || ty[0] != '@') continue;
            id o = nil;
            @try { o = object_getIvar(chat, iv[i]); } @catch (__unused NSException *e) { o = nil; }
            if ([o isKindOfClass:c]) target = o;
        }
        free(iv);
    }
    // 可见消息视图的 delegate
    if (!target && chat.isViewLoaded) {
        UITableView *tv = WCGFindTableView(chat.view);
        for (UITableViewCell *cell in tv.visibleCells) {
            id w = nil;
            UIView *mv = WCGLeaveMsgViewOf(cell, &w);
            id dg = nil;
            @try { if ([mv respondsToSelector:@selector(delegate)]) dg = [mv valueForKey:@"delegate"]; } @catch (__unused NSException *e) { dg = nil; }
            if ([dg isKindOfClass:c]) { target = dg; break; }
        }
    }
    if (!target || ![target respondsToSelector:sel]) return nil;
    Method m = class_getInstanceMethod([target class], sel);
    char rt[8] = {0}, at[8] = {0};
    if (m) { method_getReturnType(m, rt, sizeof(rt)); if (method_getNumberOfArguments(m) == 3) method_getArgumentType(m, 2, at, sizeof(at)); }
    if (!m || rt[0] != 'v' || at[0] != '@') return nil;
    id arg = nil;
    NSString *v2 = nil;
    if ([kind isEqualToString:@"NSString"]) arg = usr;
    else if ([kind isEqualToString:@"CContact"]) arg = WCGLeaveContactFor(usr, group, &v2);
    else if ([kind isEqualToString:@"CMessageWrap"]) {
        Class wc = NSClassFromString(@"CMessageWrap");
        SEL initT = NSSelectorFromString(@"initWithMsgType:");
        if (wc && [wc instancesRespondToSelector:initT]) {
            id w = ((id (*)(id, SEL, int))objc_msgSend)([wc alloc], initT, 1);
            @try {
                [w setValue:group ?: usr forKey:@"m_nsFromUsr"];
                NSString *me = WCGLeaveSelfName();
                if (me) [w setValue:me forKey:@"m_nsToUsr"];
                [w setValue:usr forKey:@"m_nsRealChatUsr"];
                arg = w;
            } @catch (__unused NSException *e) { arg = nil; }
        }
    }
    if (!arg) return nil;
    ((void (*)(id, SEL, id))objc_msgSend)(target, sel, arg);
    return [NSString stringWithFormat:@"learned:%@.%@(%@)", NSStringFromClass([target class]), p[1], kind];
}
static void WCGLeaveOpenProfile(NSString *usr, NSString *group, UIView *from) {
    NSString *via = @"none";
    id contact = WCGLeaveContactFor(usr, group, &via);
    UIViewController *chat = nil, *firstVC = nil;
    Class chatCls = NSClassFromString(@"BaseMsgContentViewController");
    // 0.1-2：响应链里找聊天页（BaseMsgContentViewController），没有才用第一个控制器
    for (UIResponder *r = from; r && !chat; r = r.nextResponder) {
        if (![r isKindOfClass:[UIViewController class]]) continue;
        if (!firstVC) firstVC = (UIViewController *)r;
        if (chatCls && [r isKindOfClass:chatCls]) chat = (UIViewController *)r;
    }
    if (!chat) chat = firstVC;
    UINavigationController *nav = chat.navigationController;
    NSString *how = nil;
    @try { how = WCGLeaveOpenViaLearned(usr, group, chat); } @catch (NSException *e) { how = nil; WCGDiagLog([NSString stringWithFormat:@"leave profile learned EXC %@", e.reason]); }   // 0.1-1：先走学到的微信自己的路
    // 0.1-2：设备上学到的是 BaseMsgContentViewController headerImageClicked:(CContact)；没学到 / 没用上也直接试它（核对 1 个对象参数、返回 void）
    if (!how && contact && chat) @try {
        SEL hs = NSSelectorFromString(@"headerImageClicked:");
        Method hm = [chat respondsToSelector:hs] ? class_getInstanceMethod([chat class], hs) : NULL;
        char rt[8] = {0}, at[8] = {0};
        if (hm) { method_getReturnType(hm, rt, sizeof(rt)); if (method_getNumberOfArguments(hm) == 3) method_getArgumentType(hm, 2, at, sizeof(at)); }
        if (hm && rt[0] == 'v' && at[0] == '@') {
            ((void (*)(id, SEL, id))objc_msgSend)(chat, hs, contact);
            how = [NSString stringWithFormat:@"%@.headerImageClicked:", NSStringFromClass([chat class])];
        }
    } @catch (NSException *e) { how = nil; WCGDiagLog([NSString stringWithFormat:@"leave profile headerImageClicked EXC %@", e.reason]); }
    if (!how) @try {
        Class vcCls = NSClassFromString(@"ContactInfoViewController");   // 猜的
        if (contact && vcCls && nav) {
            UIViewController *vc = nil;
            SEL initC = NSSelectorFromString(@"initWithContact:");
            Method im = class_getInstanceMethod(vcCls, initC);
            if (im && method_getNumberOfArguments(im) == 3) { vc = ((id (*)(id, SEL, id))objc_msgSend)([vcCls alloc], initC, contact); how = @"initWithContact"; }
            if (!vc) {
                vc = [vcCls new];
                SEL setC = NSSelectorFromString(@"setM_contact:");
                if ([vc respondsToSelector:setC]) { ((void (*)(id, SEL, id))objc_msgSend)(vc, setC, contact); how = @"setM_contact"; }
                else { @try { [vc setValue:contact forKey:@"m_contact"]; how = @"kvc m_contact"; } @catch (__unused NSException *e) { vc = nil; } }
            }
            if (group.length && vc) {
                for (NSString *sn in @[@"setM_nsChatRoomUsrName:", @"setChatRoomUsrName:"]) {   // 猜的：从群进资料页的来源
                    SEL sel = NSSelectorFromString(sn);
                    if ([vc respondsToSelector:sel]) { ((void (*)(id, SEL, id))objc_msgSend)(vc, sel, group); break; }
                }
            }
            if ([vc isKindOfClass:[UIViewController class]]) [nav pushViewController:vc animated:YES]; else how = nil;
        }
    } @catch (NSException *e) { how = nil; WCGDiagLog([NSString stringWithFormat:@"leave profile EXC %@", e.reason]); }
    WCGDiagLog([NSString stringWithFormat:@"leave profile open via=%@ usr=%@ ok=%d chat=%@", how ?: @"-", usr, how != nil, chat ? NSStringFromClass([chat class]) : @"nil"]);   // 0.1-2
    WCGDiagLog([NSString stringWithFormat:@"leave profile usr=%@ contact=%@ via=%@ open=%@ nav=%d learned=%@", usr, contact ? NSStringFromClass([contact class]) : @"nil", via, how ?: @"failed", nav != nil,
        [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyLeaveProfileLearn] ?: @"-"]);
    if (!how) WCGShowToast(@"打不开资料页，回传「功能诊断」给我");
}
@implementation WCGLeaveTipTapTarget
+ (instancetype)shared { static WCGLeaveTipTapTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [WCGLeaveTipTapTarget new]; }); return t; }
- (void)tap:(UIButton *)b {
    NSString *u = objc_getAssociatedObject(b, &kWCGLeaveTipUserKey);
    if (u.length) WCGLeaveOpenProfile(u, objc_getAssociatedObject(b, &kWCGLeaveTipGroupKey), b);
}
@end
