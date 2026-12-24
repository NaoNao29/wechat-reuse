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
// 0.1-2b：比对改成持久基线（leave_members.plist）+ 已报名单 + 挂起 3 秒确认，去掉启动时缓存列表→服务器列表造成的重复提示。
// 0.1-2c：提示改插微信原生系统模板消息（type 10002，link_profile 名字蓝色可点，微信自己开资料页），插不进 / 显示成空退回 10000；
//         盖标签 / 上色 / 名字按钮 / 学点头像整段删掉；只有新列表是基线的真子集才算退群（有新增 = 换了一份列表，静默换基线）。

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

// ================= 提示模板 / 时间格式 =================
// 提示模板 kWCGKeyLeaveTemplate（默认「{name} 退出了群聊 {time}」，{name} = 退群人（多人「、」连），{time} = 时间），
// 时间格式 kWCGKeyLeaveTimeFormat（0 HH:mm / 1 MM-dd HH:mm / 2 yyyy-MM-dd HH:mm:ss / 3 自定义 = kWCGKeyLeaveTimeCustom 的 NSDateFormatter 格式，空 = HH:mm）。
// 0.1-2c：提示改成微信原生「系统模板消息」（type 10002，sysmsgtemplate + link_profile），和微信自己的「你邀请"xx"加入了群聊」一样：
//   名字蓝色、点了由微信自己打开资料页。我们不再盖标签 / 上色 / 盖名字按钮（0.1-0～0.1-2b 的那套整段删了）。
//   插不进去（没接口 / 异常）或者设备上显示成空的（布局后看不到字，见下面 WCGLeaveTipCellApply）→ 退回 0.1-2b 的 type 10000 纯文字提示。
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
// 0.1-2c：颜色设置行暂不支持（原生系统消息由微信自己画）；键名函数留着给取色器用
NSString *WCGLeaveColorKey(NSInteger part, BOOL dark) {
    NSArray *k = @[kWCGKeyLeaveNameColor, kWCGKeyLeaveTimeColor, kWCGKeyLeaveTextColor];
    NSArray *kd = @[kWCGKeyLeaveNameColorDark, kWCGKeyLeaveTimeColorDark, kWCGKeyLeaveTextColorDark];
    return (dark ? kd : k)[(NSUInteger)MAX(0, MIN(2, part))];
}
// 0.1-2c：按模板拼文字：{name} → namePart（10002 用 $names$，10000 用「、」连起来的名字），{time} → ts（每次出现都换）
static NSString *WCGLeaveFill(NSString *namePart, NSString *ts) {
    NSString *s = [WCGLeaveTemplate() stringByReplacingOccurrencesOfString:@"{name}" withString:namePart ?: @""];
    return [s stringByReplacingOccurrencesOfString:@"{time}" withString:ts ?: @""];
}
// CDATA 里不能出现「]]>」：拆成两段
static NSString *WCGLeaveCData(NSString *s) {
    return [NSString stringWithFormat:@"<![CDATA[%@]]>", [s ?: @"" stringByReplacingOccurrencesOfString:@"]]>" withString:@"]]]]><![CDATA[>"]];
}
// 0.1-2c：系统模板消息内容（微信自己的入群提示同一种格式；chatroom 系统消息不加「发送者:\n」前缀）
static NSString *WCGLeaveTemplateXML(NSArray<NSString *> *users, NSArray<NSString *> *names, NSString *ts) {
    NSMutableString *ml = [NSMutableString string];
    for (NSUInteger i = 0; i < users.count; i++)
        [ml appendFormat:@"<member><username>%@</username><nickname>%@</nickname></member>", WCGLeaveCData(users[i]), WCGLeaveCData(i < names.count ? names[i] : users[i])];
    return [NSString stringWithFormat:@"<sysmsg type=\"sysmsgtemplate\"><sysmsgtemplate><content_template type=\"tmpl_type_profile\"><plain><![CDATA[]]></plain><template>%@</template>"
        "<link_list><link name=\"names\" type=\"link_profile\"><memberlist>%@</memberlist><separator><![CDATA[、]]></separator></link></link_list></content_template></sysmsgtemplate></sysmsg>",
        WCGLeaveCData(WCGLeaveFill(@"$names$", ts)), ml];
}
// ---------- 记录（只为了认出我们插的 10002 提示、显示成空时补一条 10000）----------
static NSMutableDictionary<NSString *, NSDictionary *> *gWCGLeaveTips = nil;   // 内容 → {g, n, ts, fb}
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

// ---------- 插本地系统消息 ----------
// 返回 via（AddLocalMsg4 / AddLocalMsg2），插不进去返回 nil
static NSString *WCGLeaveAddLocal(NSString *group, unsigned int type, NSString *content, NSDate *date) {
    Class wc = NSClassFromString(@"CMessageWrap");
    SEL initT = NSSelectorFromString(@"initWithMsgType:");
    if (!wc || ![wc instancesRespondToSelector:initT]) { WCGDiagLog(@"leave tip: no CMessageWrap initWithMsgType:"); return nil; }
    id w = ((id (*)(id, SEL, int))objc_msgSend)([wc alloc], initT, (int)type);
    [w setValue:group forKey:@"m_nsFromUsr"];
    [w setValue:group forKey:@"m_nsToUsr"];
    [w setValue:content forKey:@"m_nsContent"];
    @try { [w setValue:@4 forKey:@"m_uiStatus"]; } @catch (__unused NSException *e) {}
    @try { [w setValue:@((unsigned int)[date timeIntervalSince1970]) forKey:@"m_uiCreateTime"]; } @catch (__unused NSException *e) {}
    id mgr = nil;
    @try { mgr = [[[%c(MMContext) currentContext] serviceCenter] getService:NSClassFromString(@"CMessageMgr")]; } @catch (__unused NSException *e) { mgr = nil; }
    if (!mgr) { WCGDiagLog(@"leave tip: no CMessageMgr"); return nil; }
    SEL s4 = NSSelectorFromString(@"AddLocalMsg:MsgWrap:fixTime:NewMsgArriveNotify:");
    SEL s2 = NSSelectorFromString(@"AddLocalMsg:MsgWrap:");
    Method m4 = class_getInstanceMethod([mgr class], s4), m2 = class_getInstanceMethod([mgr class], s2);
    if (m4 && method_getNumberOfArguments(m4) == 6) { ((void (*)(id, SEL, id, id, BOOL, BOOL))objc_msgSend)(mgr, s4, group, w, YES, NO); return @"AddLocalMsg4"; }
    if (m2 && method_getNumberOfArguments(m2) == 4) { ((void (*)(id, SEL, id, id))objc_msgSend)(mgr, s2, group, w); return @"AddLocalMsg2"; }
    return nil;
}
static NSString *WCGLeaveTimeString(NSDate *date) {
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = WCGLeaveTimePattern();
    return [df stringFromDate:date] ?: @"";
}
// 0.1-2c：10000 纯文字（0.1-2b 原样）
static NSString *WCGLeaveInsertPlain(NSString *group, NSArray<NSString *> *names, NSString *ts, NSDate *date) {
    @try { return WCGLeaveAddLocal(group, 10000, WCGLeaveFill([names componentsJoinedByString:@"、"], ts), date); }
    @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"leave tip 10000 EXC %@", e.reason]); return nil; }
}
static void WCGLeaveInsertTip(NSString *group, NSArray<NSString *> *leavers) {
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *u in leavers) [names addObject:WCGLeaveDisplayName(u)];
    NSDate *now = [NSDate date];
    NSString *ts = WCGLeaveTimeString(now);
    NSString *via = nil;
    unsigned int type = 10002;
    // 0.1-2c：先插系统模板消息（设备上见过显示成空的就直接 10000，键 kWCGKeyLeave10002Empty）
    if (![[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyLeave10002Empty]) {
        NSString *xml = WCGLeaveTemplateXML(leavers, names, ts);
        @try {
            WCGLeaveTipsLoad();
            gWCGLeaveTips[xml] = @{@"g": group ?: @"", @"n": names, @"t": ts, @"ts": @([now timeIntervalSince1970])};
            WCGLeaveTipsSave();
            via = WCGLeaveAddLocal(group, 10002, xml, now);
        } @catch (NSException *e) { via = nil; WCGDiagLog([NSString stringWithFormat:@"leave tip 10002 EXC %@", e.reason]); }
        if (!via) WCGDiagLog(@"leave tip 10002 insert failed -> 10000");
    }
    if (!via) { type = 10000; via = WCGLeaveInsertPlain(group, names, ts, now); }
    WCGDiagLog([NSString stringWithFormat:@"leave tip group=%@ n=%lu type=%u via=%@ t=%.2f", group, (unsigned long)leavers.count, type, via ?: @"none(no local insert api)", CACurrentMediaTime()]);   // 0.1-2i：t = 单调钟秒（和 hit / confirm 的 t 相减 = 延迟）
}

// ---------- 比对（0.1-2b 重写：持久基线 + 已报名单 + 延迟确认）----------
// 0.1-2 设备诊断：每次启动同样的退群提示又来一遍（471→470、500→498 left=16……），同一批人还重复提示：微信启动时先给缓存里的旧成员列表、
// 再给服务器的新列表，进程内比对把这当成退群。0.1-2b：
//   - 每个群的成员基线 + 已报过的退群人持久化在 Library/Caches/WCGlow/leave_members.plist（群 → {m: 用户名, r: 已报, t0: 建基线时间}），
//     重新注入 / 重签后不再重放旧的退群。
//   - 第一次见到一个群（装上之后 / 刚进监控范围）：只记基线，不提示；建基线后 60 秒内的减少也只更新基线（启动时缓存列表 → 服务器列表）。
//   - 只有「在持久基线里、新列表里没有、还没报过」的人才算；一次少 >10 且 >50% 视为半份列表，跳过且不动基线。
//   - 刚出现（不在基线里）不到 3 秒又不见了 = 瞬时，不算（0.1-2h；以前 60 秒）。已报过的人重新出现满 3 秒（回调时或又不见了的那次回调时判断）
//     就从已报名单拿掉，再退照报（0.1-2h；以前要在之后某次回调时满 60 秒）。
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
    WCGSetPref(kWCGKeyLeave10002Empty, nil);   // 0.1-2c：重新开始记录也重新试原生系统模板消息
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
    WCGDiagLog([NSString stringWithFormat:@"leave confirm group=%@ n=%lu dup=%d t=%.2f", group, (unsigned long)leavers.count, dup, now]);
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
    BOOL immediate = NO;   // 0.1-2i 第 3 项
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
        // 0.1-2c：0.1-2b 设备诊断：同一个群在两份不同的成员列表之间来回切（354↔361、498↔500），每次都「少了」几个人 → 假的 leave confirm n=14。
        //   只有新列表是基线的真子集（人数变少、新列表里没有基线以外的人）才算退群；有新增的人 = 换了一份列表，静默换基线、不提示。
        NSMutableSet *addedNow = [newSet mutableCopy];
        [addedNow minusSet:base];
        if (addedNow.count && left.count) {
            for (NSString *u in addedNow) gWCGLeaveAdded[[NSString stringWithFormat:@"%@|%@", group, u]] = @(mono);
            [base setSet:newSet];
            dirty = YES;
            static int nRep = 0;
            if (nRep++ < 40) logLine = [NSString stringWithFormat:@"leave replace (not subset) src=%@ group=%@ new=%lu add=%lu miss=%lu", src, group, (unsigned long)newSet.count, (unsigned long)addedNow.count, (unsigned long)left.count];
        } else if (left.count > 10 && left.count * 2 > base.count) {
            logLine = [NSString stringWithFormat:@"leave skip partial src=%@ group=%@ base=%lu new=%lu left=%lu", src, group, (unsigned long)base.count, (unsigned long)newSet.count, (unsigned long)left.count];
        } else {
            // 0.1-2h 第 4 项：设备诊断：同一个人退了又进、再退，每次都是 `left=1 reported=0 transient=1 pend=0`（群 43103601046），第二次退群永远不提示。
            //   原因：新加进来的人 60 秒内又不见了一律算瞬时；已报的人要在「之后某次回调」时已经回来满 60 秒才从已报名单拿掉（微信只在列表变时回调，
            //   下一次回调往往就是他又退了 → 还在已报名单里）。现在都跟 3 秒确认对齐：
            //   • 新加进来的人在场 < 3 秒又不见了才算瞬时；
            //   • 已报的人回来了记下时间；这次又不在了、而且回来已经 ≥ 3 秒 → 从已报名单拿掉，当新的退群候选（再挂起 3 秒确认）；回来 < 3 秒又不在 = 瞬时。
            //   严格子集才算退群（换了一份列表静默换基线）照旧。诊断 `leave hit … rejoin=` 和 `leave decide group= u=… in=秒 -> cand|transient|reported`。
            NSMutableSet *added = [newSet mutableCopy];
            [added minusSet:base];
            for (NSString *u in added) gWCGLeaveAdded[[NSString stringWithFormat:@"%@|%@", group, u]] = @(mono);
            for (NSString *k in [gWCGLeaveAdded allKeys]) if (mono - gWCGLeaveAdded[k].doubleValue > 600) [gWCGLeaveAdded removeObjectForKey:k];
            NSMutableArray *decide = [NSMutableArray array];
            NSString *(^sh)(NSString *) = ^NSString *(NSString *u) { return u.length > 6 ? [[u substringToIndex:6] stringByAppendingString:@"…"] : u; };   // 诊断里只留用户名前 6 位
            NSUInteger rejoinN = 0;
            for (NSString *u in [rep allObjects]) {
                NSString *k = [NSString stringWithFormat:@"%@|%@", group, u];
                NSNumber *t = gWCGLeaveBack[k];
                if ([newSet containsObject:u]) {
                    if (!t) gWCGLeaveBack[k] = @(mono);
                    else if (mono - t.doubleValue >= 3) { [rep removeObject:u]; [gWCGLeaveBack removeObjectForKey:k]; dirty = YES; rejoinN++; }   // 回来满 3 秒：下次退群照报
                } else {
                    if (t && mono - t.doubleValue >= 3) { [rep removeObject:u]; dirty = YES; rejoinN++; if (decide.count < 6) [decide addObject:[NSString stringWithFormat:@"%@ back=%.1fs->unreport", sh(u), mono - t.doubleValue]]; }
                    [gWCGLeaveBack removeObjectForKey:k];
                }
            }
            NSMutableSet *cands = [left mutableCopy];
            [cands minusSet:rep];
            NSUInteger repN = left.count - cands.count;   // 已报过、这次又不在的
            NSUInteger transient = 0;
            for (NSString *u in [cands allObjects]) {
                NSNumber *t = gWCGLeaveAdded[[NSString stringWithFormat:@"%@|%@", group, u]];
                double in = t ? mono - t.doubleValue : -1;
                if (t && in < 3) { [cands removeObject:u]; transient++; }
                if (decide.count < 6) [decide addObject:[NSString stringWithFormat:@"%@ in=%@->%@", sh(u), t ? [NSString stringWithFormat:@"%.1fs", in] : @"base", (t && in < 3) ? @"transient" : @"cand"]];
            }
            for (NSString *u in left) if ([rep containsObject:u] && decide.count < 6) [decide addObject:[NSString stringWithFormat:@"%@ ->reported", sh(u)]];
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
                // 0.1-2i 第 3 项：干净的严格子集（这一支里没有新增的人；不是 partial）且这次只少了 1–3 人、都不是瞬时 → 马上提示（不等 3 秒），
                //   去重照旧（WCGLeaveFlush：已报名单 + 2 秒进程内去重）；少得多的照旧 3 秒确认。
                if (added.count == 0 && left.count >= 1 && left.count <= 3 && !transient && cands.count == left.count) immediate = YES;
            }
            if (left.count || transient)
                logLine = logLine ?: [NSString stringWithFormat:@"leave hit src=%@ group=%@ old=%lu base=%lu new=%lu left=%lu reported=%lu transient=%lu rejoin=%lu pend=%lu imm=%d t=%.2f | leave decide %@", src, group, (unsigned long)oldL.count,
                    (unsigned long)(base.count - added.count + left.count), (unsigned long)newSet.count, (unsigned long)left.count, (unsigned long)repN, (unsigned long)transient, (unsigned long)rejoinN, (unsigned long)candN,
                    immediate, mono, [decide componentsJoinedByString:@"; "]];
            else if (rejoinN) logLine = logLine ?: [NSString stringWithFormat:@"leave rejoin group=%@ n=%lu (unreported after >=3s back)", group, (unsigned long)rejoinN];
        }
    }
    os_unfair_lock_unlock(&gWCGLeaveLock);
    static int baseLogN = 0, hitLogN = 0;   // 第一次装上时每个群都建基线：只记前 12 个
    if (logLine && (isBaseLog ? baseLogN++ < 12 : hitLogN++ < 300)) WCGDiagLog(logLine);
    if (dirty) WCGLeaveStoreSaveSoon();
    if (candN && immediate) {
        NSString *g = group;
        dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGLeaveFlush(g); } @catch (__unused NSException *ex) {} });
    } else if (candN) {
        NSString *g = group;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ @try { WCGLeaveFlush(g); } @catch (__unused NSException *ex) {} });
    }
}

// ================= 0.1-2i 第 3 项：进群聊时请微信刷新成员列表——还没有证实的 API =================
// 代码 / CODE_MAP / probe.js 里没有任何证实过的「刷新群成员」方法（CODE_MAP 0.1-2 只有猜的 CGroupMgr，群成员查找按 get…member… 规则挑、只读）。
// 所以这一版**不调任何方法**，只在第一次进群聊（聊天页 viewDidAppear，会话名以 @chatroom 结尾、退群监控开着）时一次性列候选：
//   主程序镜像里类名含 ChatRoom / GroupMgr / RoomMember、以 Mgr / Service / Logic / Manager / Helper / Mgr 结尾的类（≤ 16 个，先看 CGroupMgr / ChatRoomMgr），
//   每类实例 + 类方法里名字含 ember / RoomInfo / ChatRoomData、且以 get / update / refresh / sync / load / req / fetch / check 开头的方法（≤ 30 个，带签名）。
// 诊断 `leave room api cls=<类> super= protos= sels=-/+方法@签名 …`（每类一行，一次）、`leave room appear group= base= t=`（进群聊，5 秒最多一行，用来对时间）。
void WCGLeaveRoomAppear(UIViewController *chat) {
    if (!WCGLeaveMonitorEnabled()) return;
    NSString *g = nil;
    @try { g = WCGSortChatNameForVC(chat); } @catch (__unused NSException *e) { g = nil; }
    if (![g hasSuffix:@"@chatroom"]) return;
    NSUInteger baseN = 0;
    os_unfair_lock_lock(&gWCGLeaveLock);
    WCGLeaveStoreLoadLocked();
    baseN = [(NSSet *)gWCGLeaveStore[g][@"m"] count];
    os_unfair_lock_unlock(&gWCGLeaveLock);
    static CFTimeInterval lastT = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - lastT > 5) { lastT = now; WCGDiagLog([NSString stringWithFormat:@"leave room appear group=%@ base=%lu t=%.2f (refresh api unproven, not called)", g, (unsigned long)baseN, now]); }
    static BOOL dumped = NO;
    if (dumped) return;
    dumped = YES;
    Class anchor = NSClassFromString(@"CContactMgr");
    const char *img = anchor ? class_getImageName(anchor) : NULL;
    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSetWithArray:@[@"CGroupMgr", @"ChatRoomMgr", @"CChatRoomMgr"]];
    if (img) {
        unsigned int n = 0;
        const char **cn = objc_copyClassNamesForImage(img, &n);
        for (unsigned int i = 0; cn && i < n && names.count < 16; i++) {
            NSString *s = [NSString stringWithUTF8String:cn[i]];
            if (!s) continue;
            BOOL kw = [s rangeOfString:@"ChatRoom"].location != NSNotFound || [s rangeOfString:@"GroupMgr"].location != NSNotFound || [s rangeOfString:@"RoomMember"].location != NSNotFound;
            BOOL tail = NO;
            for (NSString *t in @[@"Mgr", @"Service", @"Logic", @"Manager", @"Helper"]) if ([s hasSuffix:t]) tail = YES;
            if (kw && tail) [names addObject:s];
        }
        if (cn) free(cn);
    }
    NSUInteger shown = 0;
    for (NSString *cnm in names) {
        Class c = NSClassFromString(cnm);
        if (!c) continue;
        // 不调 getService:（会新建服务实例 = 副作用）；只记父类和协议，判断是不是 MMService
        NSMutableArray *prs = [NSMutableArray array];
        unsigned int pc = 0;
        Protocol * __unsafe_unretained *pl = class_copyProtocolList(c, &pc);
        for (unsigned int i = 0; pl && i < pc && prs.count < 6; i++) [prs addObject:[NSString stringWithUTF8String:protocol_getName(pl[i])] ?: @"?"];
        if (pl) free(pl);
        NSMutableArray *sels = [NSMutableArray array];
        for (int meta = 0; meta < 2; meta++) {
            unsigned int mc = 0;
            Method *ms = class_copyMethodList(meta ? object_getClass((id)c) : c, &mc);
            for (unsigned int i = 0; ms && i < mc && sels.count < 30; i++) {
                NSString *sn = NSStringFromSelector(method_getName(ms[i]));
                BOOL kw = [sn rangeOfString:@"ember"].location != NSNotFound || [sn rangeOfString:@"RoomInfo"].location != NSNotFound || [sn rangeOfString:@"ChatRoomData"].location != NSNotFound;
                BOOL verb = NO;
                for (NSString *v in @[@"get", @"update", @"refresh", @"sync", @"load", @"req", @"fetch", @"check", @"Get", @"Update", @"Refresh", @"Sync", @"Load", @"Req", @"Fetch", @"Check"]) if ([sn hasPrefix:v]) verb = YES;
                if (kw && verb) [sels addObject:[NSString stringWithFormat:@"%@%@@%s", meta ? @"+" : @"-", sn, method_getTypeEncoding(ms[i]) ?: ""]];
            }
            if (ms) free(ms);
        }
        WCGDiagLog([NSString stringWithFormat:@"leave room api cls=%@ super=%@ protos=%@ sels=%@", cnm, NSStringFromClass(class_getSuperclass(c)) ?: @"-", prs.count ? [prs componentsJoinedByString:@","] : @"-", sels.count ? [sels componentsJoinedByString:@" "] : @"-"]);
        shown++;
    }
    if (!shown) WCGDiagLog(@"leave room api cls=none");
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
            WCGLeaveSysHookClass(NSClassFromString(@"SystemMessageCellView"));   // 0.1-2：系统消息视图布局后再看（类名来自设备诊断；0.1-2c 只做 10002 显示检查）
        });
    });
}


// ================= 0.1-2c：显示检查（只看我们插的 10002 有没有显示出来）=================
// 0.1-0～0.1-2b 的盖标签 / 上色 / 名字按钮 / 学点头像 / 开资料页整段删了：原生系统模板消息由微信自己画名字链接、自己开资料页。
// 这里只做一件事：cell 里是 type 10002、内容是我们记着的提示 → 布局后看消息视图里有没有看得见的字；
// 两次（隔 0.6 秒）都看不到 → 记 kWCGKeyLeave10002Empty（以后直接插 10000），并给这一条补插一条 10000 纯文字提示。
static BOOL WCGLeaveClsTexty(UIView *x) {
    NSString *cn = NSStringFromClass([x class]);
    for (NSString *k in @[@"Label", @"Text", @"Rich", @"CoreText"]) if ([cn rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}
// 看得见的「字」：类名像文字视图 / 有 contents / CATextLayer，宽高 ≥ 8
static BOOL WCGLeaveHasVisibleText(UIView *x, int d) {
    if (x.hidden || x.alpha < 0.01) return NO;
    if (d > 0 && x.bounds.size.width >= 8 && x.bounds.size.height >= 8) {
        if ([x isKindOfClass:[UILabel class]] && ((UILabel *)x).text.length) return YES;
        if (WCGLeaveClsTexty(x) || x.layer.contents) return YES;
        for (CALayer *l in x.layer.sublayers) if ([l isKindOfClass:[CATextLayer class]] && !l.hidden && l.bounds.size.width >= 8) return YES;
    }
    if (d < 6) for (UIView *c in x.subviews) if (WCGLeaveHasVisibleText(c, d + 1)) return YES;
    return NO;
}
static void WCGLeaveDumpView(NSMutableString *ms, UIView *x, int d, UIView *mv, int *n) {
    if (*n > 60 || ms.length > 4000) return;
    if (x != mv) {
        (*n)++;
        [ms appendFormat:@"\n  %*s%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:mv]),
            x.hidden ? @" H" : @"", x.alpha < 0.01 ? @" A0" : @"", x.layer.contents ? @" contents" : @""];
    }
    if (d < 6) for (UIView *c in x.subviews) WCGLeaveDumpView(ms, c, d + 1, mv, n);
}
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
// ---------- 系统消息视图自己的布局钩子（0.1-2 起；0.1-2c 只给 10002 显示检查用）----------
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
// 主线程调；每个类一次（≤ 5 类，和已装类有父子关系就跳过）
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
    SEL sel = @selector(layoutSubviews);
    Method m = class_getInstanceMethod(c, sel);
    char rt[8] = {0};
    if (m) method_getReturnType(m, rt, sizeof(rt));
    IMP orig = NULL;
    if (m && rt[0] == 'v' && method_getNumberOfArguments(m) == 2) {
        @try { MSHookMessageEx(c, sel, (IMP)WCGLeaveSysLayoutHook, &orig); } @catch (__unused NSException *e) { orig = NULL; }
        if (orig) gWCGLeaveSysOrig[[NSString stringWithFormat:@"%@|layoutSubviews", cn]] = [NSValue valueWithPointer:(const void *)orig];
    }
    WCGDiagLog([NSString stringWithFormat:@"leave sys hooks cls=%@: %@", cn, orig ? @"layoutSubviews" : @"none"]);
}
static NSMutableSet<NSString *> *gWCGLeaveChecked = nil;   // 已有结论的提示内容
static char kWCGLeaveEmptyKey;                            // cell 上：第一次看到空的时间
static void WCGLeaveRenderVerdict(NSString *content, BOOL ok, UIView *mv, UITableViewCell *cell) {
    if (!gWCGLeaveChecked) gWCGLeaveChecked = [NSMutableSet set];
    if ([gWCGLeaveChecked containsObject:content]) return;
    [gWCGLeaveChecked addObject:content];
    static int nTree = 0;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"leave tip 10002 render %@ cls=%@ cell=%@ mv=%@", ok ? @"ok" : @"EMPTY", NSStringFromClass([mv class]), NSStringFromCGRect(cell.frame), NSStringFromCGRect(mv.frame)];
    if (nTree++ < 3) { int n = 0; [ms appendString:@":"]; WCGLeaveDumpView(ms, mv, 0, mv, &n); }
    WCGDiagLog(ms);
    if (ok) return;
    WCGSetPref(kWCGKeyLeave10002Empty, @YES);   // 以后直接插 10000
    NSDictionary *e = gWCGLeaveTips[content];
    if (e && ![e[@"fb"] boolValue]) {
        NSMutableDictionary *m = [e mutableCopy]; m[@"fb"] = @YES; gWCGLeaveTips[content] = m; WCGLeaveTipsSave();
        NSString *via = WCGLeaveInsertPlain(e[@"g"], e[@"n"], e[@"t"], [NSDate date]);
        WCGDiagLog([NSString stringWithFormat:@"leave tip 10002 empty -> 10000 fallback group=%@ via=%@", e[@"g"], via ?: @"none"]);
    }
}
// UITableViewCell layoutSubviews 调（退群监控开着才进来）；系统消息视图布局钩子也调

// ================= 0.1-2h 第 2 项：退群提示颜色 = RichTextView 颜色槽（和气泡同一套 WCGRichV2Mark）=================
// 0.1-2g 设备诊断：一行 `leave tip color` 都没有（靠的是没装上的 CoreText 钩子）。诊断证实提示 cell = SystemMessageCellView，
// 里面是 RichTextView（`leave tip 10002 render ok … RichTextView{{169, 2}, {102, 40}}`）。现在布局时给它打标：
//   正文色（颜色第 2 项）→ oTextColor 槽，名字色（第 0 项）→ linkColor 槽（setLinkColor: + getter），时间色（第 1 项）→ 文字含时间串的样式对象的颜色 ivar（猜的，
//   样式类没 dump 过；诊断里 tsStyles= 列出哪些样式含时间串）。UILabel（带富文本）时：按记录的名字 / 时间串分段改富文本颜色。
//   颜色全没设 = 取消打标（换回）。按 rich 的特征深浅，深色没设退回浅色。
// 诊断 `leave tip color v2 cls= text=#… name=#… time=#… ts= via=… main=… tsStyles=…`（变了才记，3 秒最多一行）；`rich v2 dump tag=l …`（一次）。
static UIColor *WCGLeaveHexColor(NSString *hex) {
    if (![hex hasPrefix:@"#"] || hex.length < 7) return nil;
    unsigned v = 0; [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
}
static NSString *WCGLeaveHexOf(UIColor *c) {
    if (!c) return @"nil";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) { CGFloat w = 0; if ([c getWhite:&w alpha:&a]) r = g = b = w; else return @"?"; }
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}
static UIColor *WCGLeaveAttrColor(NSDictionary *a) {
    id c = a[NSForegroundColorAttributeName];
    if ([c isKindOfClass:[UIColor class]]) return c;
    id cg = a[@"CTForegroundColor"];
    if (cg && CFGetTypeID((__bridge CFTypeRef)cg) == CGColorGetTypeID()) return [UIColor colorWithCGColor:(__bridge CGColorRef)cg];
    return nil;
}
static UIColor *WCGLeavePartColorDark(NSInteger part, BOOL dark) {
    NSString *hex = WCGPrefCachedObject(WCGLeaveColorKey(part, dark));
    if ((![hex isKindOfClass:[NSString class]] || !hex.length) && dark) hex = WCGPrefCachedObject(WCGLeaveColorKey(part, NO));
    return [hex isKindOfClass:[NSString class]] ? WCGLeaveHexColor(hex) : nil;
}
// 名字 / 时间的位置（各自所有出现）
static void WCGLeaveRangesOf(NSString *s, NSString *sub, NSMutableIndexSet *out) {
    if (!sub.length) return;
    NSRange r = NSMakeRange(0, s.length);
    while (r.length) {
        NSRange f = [s rangeOfString:sub options:0 range:r];
        if (f.location == NSNotFound) break;
        [out addIndexesInRange:f];
        NSUInteger nx = NSMaxRange(f);
        r = NSMakeRange(nx, s.length - nx);
    }
}
static void WCGLeavePaint(NSMutableAttributedString *m, NSIndexSet *idx, UIColor *c) {
    if (!c) return;
    [idx enumerateRangesUsingBlock:^(NSRange r, __unused BOOL *stop) {
        [m addAttribute:NSForegroundColorAttributeName value:c range:r];
        [m addAttribute:@"CTForegroundColor" value:(__bridge id)c.CGColor range:r];
    }];
}
// 分段：names / tsIdx / 其他（任何线程）
static void WCGLeaveSplit(NSAttributedString *as, NSArray *names, NSString *ts, NSMutableIndexSet *nameIdx, NSMutableIndexSet *tsIdx, NSUInteger *nameHit) {
    NSString *s = as.string;
    for (NSString *n in names) if ([n isKindOfClass:[NSString class]]) WCGLeaveRangesOf(s, n, nameIdx);
    *nameHit = nameIdx.count;
    [as enumerateAttribute:NSLinkAttributeName inRange:NSMakeRange(0, as.length) options:0 usingBlock:^(id v, NSRange r, __unused BOOL *stop) { if (v) [nameIdx addIndexesInRange:r]; }];
    WCGLeaveRangesOf(s, ts, tsIdx);
    if (!nameIdx.count) {   // 名字一个都没对上（微信显示的是备注名等）：不是多数色的段算名字（链接色）
        NSMutableDictionary<NSString *, NSNumber *> *cnt = [NSMutableDictionary dictionary];
        [as enumerateAttributesInRange:NSMakeRange(0, as.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, __unused BOOL *stop) {
            NSString *h = WCGLeaveHexOf(WCGLeaveAttrColor(a)); cnt[h] = @(cnt[h].unsignedIntegerValue + r.length);
        }];
        NSString *best = nil;
        for (NSString *h in cnt) if (!best || cnt[h].unsignedIntegerValue > cnt[best].unsignedIntegerValue) best = h;
        if (cnt.count > 1) [as enumerateAttributesInRange:NSMakeRange(0, as.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, __unused BOOL *stop) {
            if (![WCGLeaveHexOf(WCGLeaveAttrColor(a)) isEqualToString:best]) [nameIdx addIndexesInRange:r];
        }];
    }
    [nameIdx removeIndexes:tsIdx];
}
static NSAttributedString *WCGLeaveRecolorAS(NSAttributedString *as, NSDictionary *ctx, const char *via) {
    if (![as isKindOfClass:[NSAttributedString class]] || !as.length) return nil;
    UIColor *nameC = ctx[@"nc"], *timeC = ctx[@"tc"], *textC = ctx[@"xc"];
    NSMutableIndexSet *nameIdx = [NSMutableIndexSet indexSet], *tsIdx = [NSMutableIndexSet indexSet];
    NSUInteger nameHit = 0;
    WCGLeaveSplit(as, ctx[@"names"], ctx[@"ts"], nameIdx, tsIdx, &nameHit);
    NSMutableIndexSet *rest = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, as.length)];
    [rest removeIndexes:nameIdx]; [rest removeIndexes:tsIdx];
    NSMutableAttributedString *m = [as mutableCopy];
    WCGLeavePaint(m, rest, textC);
    WCGLeavePaint(m, nameIdx, nameC);
    WCGLeavePaint(m, tsIdx, timeC);
    if ([m isEqualToAttributedString:as]) return nil;
    static CFTimeInterval last = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - last > 3) {
        last = now;
        WCGDiagLog([NSString stringWithFormat:@"leave tip color v2 cls=UILabel via=%s names=%lu nameHit=%lu nameIdx=%lu tsHit=%lu len=%lu dark=%d name=%@ time=%@ text=%@", via ?: "?", (unsigned long)[ctx[@"names"] count], (unsigned long)nameHit,
            (unsigned long)nameIdx.count, (unsigned long)tsIdx.count, (unsigned long)as.length, [ctx[@"dark"] boolValue], WCGLeaveHexOf(nameC), WCGLeaveHexOf(timeC), WCGLeaveHexOf(textC)]);
    }
    return m;
}
static void WCGLeaveRecolorV2(UIView *x, NSString *ts, NSArray *names, int d) {
    if (d > 6) return;
    BOOL dark = x.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIColor *nameC = WCGLeavePartColorDark(0, dark), *timeC = WCGLeavePartColorDark(1, dark), *textC = WCGLeavePartColorDark(2, dark);
    static Class rc = nil;
    if (!rc) rc = NSClassFromString(@"RichTextView");
    if (rc && [x isKindOfClass:rc]) {
        NSMutableDictionary *sp = nil;
        if (nameC || timeC || textC) {
            sp = [NSMutableDictionary dictionaryWithDictionary:@{@"k": @"l", @"ts": ts ?: @""}];
            if (textC) sp[@"c"] = textC;
            if (nameC) sp[@"l"] = nameC;
            if (timeC) sp[@"t"] = timeC;
        }
        NSString *r = nil;
        @try { r = WCGRichV2Mark(x, sp); } @catch (__unused NSException *e) { r = @"via=exc"; }
        static NSString *lastR = nil;
        static CFTimeInterval last = 0;
        CFTimeInterval now = CACurrentMediaTime();
        if (sp && r && ![r hasPrefix:@"via=same"] && (![r isEqualToString:lastR ?: @""] || now - last > 30) && now - last > 3) {
            lastR = r; last = now;
            WCGDiagLog([NSString stringWithFormat:@"leave tip color v2 cls=%@ dark=%d text=%@ name=%@ time=%@ ts=%@ %@", NSStringFromClass([x class]), dark, WCGLeaveHexOf(textC), WCGLeaveHexOf(nameC), WCGLeaveHexOf(timeC), ts ?: @"-", r]);
        }
        return;   // RichTextView 里面不再往下找
    }
    if ([x isKindOfClass:[UILabel class]]) {
        UILabel *l = (UILabel *)x;
        if ((nameC || timeC || textC) && l.attributedText.length) {
            NSMutableDictionary *ctx = [NSMutableDictionary dictionaryWithDictionary:@{@"k": @"l", @"names": names ?: @[], @"ts": ts ?: @"", @"dark": @(dark)}];
            if (nameC) ctx[@"nc"] = nameC;
            if (timeC) ctx[@"tc"] = timeC;
            if (textC) ctx[@"xc"] = textC;
            NSAttributedString *m = WCGLeaveRecolorAS(l.attributedText, ctx, "label");
            if (m) l.attributedText = m;
        } else if (textC && l.text.length) l.textColor = textC;
    }
    for (UIView *c in x.subviews) WCGLeaveRecolorV2(c, ts, names, d + 1);
}
void WCGLeaveTipCellApply(UITableViewCell *cell) {
    if (!WCGLeaveMonitorEnabled() || !cell.window) return;
    Class cc = NSClassFromString(@"BaseMsgContentViewController");
    UIViewController *vc = nil;
    for (UIResponder *r = cell.nextResponder; r && !vc; r = r.nextResponder) if ([r isKindOfClass:[UIViewController class]]) vc = (UIViewController *)r;
    if (!cc || ![vc isKindOfClass:cc]) return;   // 只管聊天页
    id wrap = nil;
    UIView *mv = WCGLeaveMsgViewOf(cell, &wrap);
    if (!mv) return;
    unsigned int type = 0;
    NSString *content = nil;
    @try {
        if ([wrap respondsToSelector:@selector(m_uiMessageType)]) type = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue];
        if (type == 10002) content = [wrap valueForKey:@"m_nsContent"];
    } @catch (__unused NSException *e) { content = nil; }
    if (type != 10002 || ![content isKindOfClass:[NSString class]] || ![content hasPrefix:@"<sysmsg type=\"sysmsgtemplate\">"]) return;
    WCGLeaveTipsLoad();
    if (!gWCGLeaveTips[content]) return;
    @try { WCGLeaveRecolorV2(mv, gWCGLeaveTips[content][@"t"], gWCGLeaveTips[content][@"n"], 0); } @catch (__unused NSException *e) {}   // 0.1-2h：RichTextView 颜色槽打标
    if ([gWCGLeaveChecked containsObject:content]) return;
    WCGLeaveSysHookClass([mv class]);   // 布局后再看
    if (cell.bounds.size.height >= 6 && (mv.bounds.size.width < 1 || mv.bounds.size.height < 1)) return;   // 还没布局：等它自己的 layoutSubviews
    BOOL ok = cell.bounds.size.height >= 6 && WCGLeaveHasVisibleText(mv, 0);
    if (ok) { objc_setAssociatedObject(cell, &kWCGLeaveEmptyKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); WCGLeaveRenderVerdict(content, YES, mv, cell); return; }
    NSNumber *t0 = objc_getAssociatedObject(cell, &kWCGLeaveEmptyKey);
    CFTimeInterval now = CACurrentMediaTime();
    if (!t0) {   // 第一次看到空：0.6 秒后再看一次（异步绘制的字可能还没出来）
        objc_setAssociatedObject(cell, &kWCGLeaveEmptyKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UITableViewCell *wc = cell;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ UITableViewCell *c = wc; if (c) { @try { WCGLeaveTipCellApply(c); } @catch (__unused NSException *e) {} } });
        return;
    }
    if (now - t0.doubleValue < 0.5) return;
    objc_setAssociatedObject(cell, &kWCGLeaveEmptyKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGLeaveRenderVerdict(content, NO, mv, cell);
}
// 设置改了：刷可见的聊天 cell
void WCGLeaveTipRefreshVisible(void) {
    WCGRichColorChanged();   // 0.1-2h：可见 cell 重新布局（重新打标）+ reloadData
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        UIViewController *chat = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
        UITableView *tv = chat.isViewLoaded ? WCGFindTableView(chat.view) : nil;
        for (UITableViewCell *c in tv.visibleCells) [c setNeedsLayout];
    }
}
