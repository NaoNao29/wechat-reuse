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

// 0.1-2w：给 @我提示用（同退群监控已证实的读法：自己 = WCGSelfContact().m_nsUsrName；名字 = CContactMgr getContactByName: 的备注 / 昵称）
NSString *WCGMyUserName(void) { return WCGLeaveSelfName(); }
NSString *WCGContactDisplayName(NSString *usr) { return usr.length ? WCGLeaveDisplayName(usr) : nil; }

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

// ---------- 比对（0.1-2v 重写：人数闸门）----------
// 0.1-2u 设备截图：470 人的群同一个人 00:39–12:55 被报了 7 次「退出了群聊」，群人数一直 470。原因：每次成员回调都把基线换成新列表，
//   半份 / 来回切的列表让人「不见了」（报）→「回来」≥3 秒（gWCGLeaveBack 撤销已报）→ 又「不见了」（再报）。0.1-2v 规则：
//   1. 人数闸门：每群存 {m: 成员集合, c: 记下的人数, r: 已报, t0}。权威人数 = 聊天页标题「(N)」（WCGLeaveNoteTitleCount，进群聊 0.1/0.4/1.0 秒读，
//      和 subtitle 诊断同一批导航栏 UILabel）；成员回调的列表人数不当权威，只在 = 标题人数时当「完整列表」。没有权威人数 = 只记基线、不提示。
//      只有标题人数 < c 才找退群的人；没少 = 永不提示，只静默更新（完整列表才换 m）。
//   2. 最多报 N = c − 新人数 个，从「m 里有、最新列表里没有」的人里挑；缺的人 > N（半份列表）= 不报，等下一份（why=partial），c 不动。
//   3. 报过的人不再报，除非真的回来了：人数涨了而且他在最新列表里（rejoin）。去掉 ≥3 秒「回来」撤销。没有已证实的「加入了群聊」钩子，不加。
//   4. 第一次见到这个群（或「重新开始记录」后）只记集合 + 人数。这一版第一次启动清一次已存记录（WCGlowLeaveV2Reset）。
//   5. 诊断 `leave check room= count=old→new src= list= missing= report= why=` 只在结果变了时记（每群），总共 ≤ 300 行。
static NSMutableDictionary<NSString *, NSMutableDictionary *> *gWCGLeaveStore = nil;   // 群 → {m: NSMutableSet, r: NSMutableSet, c: NSNumber(0=未知), t0}
static NSMutableDictionary<NSString *, NSSet *> *gWCGLeaveLast = nil;      // 群 → 最近一次成员回调的列表（进程内）
static NSMutableDictionary<NSString *, NSNumber *> *gWCGLeaveTitleN = nil; // 群 → 最近读到的标题人数（进程内）
static NSMutableDictionary<NSString *, NSString *> *gWCGLeaveLastLog = nil; // 群 → 上一条 leave check 的签名
static BOOL gWCGLeaveStoreSaving = NO;
static NSString *WCGLeaveStorePath(void) { return [[WCGDiagFilePath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"leave_members.plist"]; }
// 锁里调
static void WCGLeaveStoreLoadLocked(void) {
    if (gWCGLeaveStore) return;
    gWCGLeaveStore = [NSMutableDictionary dictionary];
    gWCGLeaveLast = [NSMutableDictionary dictionary];
    gWCGLeaveTitleN = [NSMutableDictionary dictionary];
    gWCGLeaveLastLog = [NSMutableDictionary dictionary];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (![ud boolForKey:@"WCGlowLeaveV2Reset"]) {   // 0.1-2v 第 4 项：第一次启动清一次旧记录
        [[NSFileManager defaultManager] removeItemAtPath:WCGLeaveStorePath() error:nil];
        [ud setBool:YES forKey:@"WCGlowLeaveV2Reset"];
        return;
    }
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:WCGLeaveStorePath()];
    if (![d isKindOfClass:[NSDictionary class]]) return;
    for (NSString *g in d) {
        NSDictionary *e = d[g];
        if (![g isKindOfClass:[NSString class]] || ![e isKindOfClass:[NSDictionary class]]) continue;
        NSArray *m = [e[@"m"] isKindOfClass:[NSArray class]] ? e[@"m"] : @[], *r = [e[@"r"] isKindOfClass:[NSArray class]] ? e[@"r"] : @[];
        NSArray *pa = [e[@"p"] isKindOfClass:[NSArray class]] ? e[@"p"] : @[];   // 0.1-2x：待确认
        gWCGLeaveStore[g] = [@{@"m": [NSMutableSet setWithArray:m], @"r": [NSMutableSet setWithArray:r], @"p": [NSMutableSet setWithArray:pa], @"c": [e[@"c"] isKindOfClass:[NSNumber class]] ? e[@"c"] : @0,
                               @"t0": [e[@"t0"] isKindOfClass:[NSNumber class]] ? e[@"t0"] : @0} mutableCopy];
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
            snap[g] = @{@"m": [(NSSet *)e[@"m"] allObjects], @"r": [(NSSet *)e[@"r"] allObjects], @"p": [(NSSet *)e[@"p"] allObjects] ?: @[], @"c": e[@"c"] ?: @0, @"t0": e[@"t0"] ?: @0};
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
    [gWCGLeaveLast removeAllObjects];
    [gWCGLeaveLastLog removeAllObjects];
    os_unfair_lock_unlock(&gWCGLeaveLock);
    [[NSFileManager defaultManager] removeItemAtPath:WCGLeaveStorePath() error:nil];
    WCGSetPref(kWCGKeyLeave10002Empty, nil);   // 0.1-2c：重新开始记录也重新试原生系统模板消息
    WCGLeaveStoreSaveSoon();
    WCGDiagLog([NSString stringWithFormat:@"leave record reset groups=%lu", (unsigned long)n]);
}
// 0.1-2x 第 5 项（+ 19:19 小群补充）：
//   • 记下的人数 c / 成员 m / 已报 r 本来就存 leave_members.plist、启动读回（不再清，只有「重新开始记录」清）；新加 p = 待确认的退群的人，也存。
//   • 「完整列表」= 列表人数（不含自己时 +1）== 参考人数；参考人数 = 这次进程读到的标题人数，没读到就用记下的 c（所以后台回调也能换 m，
//     小群拉人后人数涨了、后来的列表人数 = c 就把新人记进 m）。
//   • 后台回调、没有新标题人数（tc = 0）、c > 0：列表 ⊂ m 且 缺的人数 == c − 列表人数 且 1…3 个 → 这些人记成 p（why=pending，记 `leave pending room= n=`）。
//   • 标题人数比 c 少（drop = N）：p 非空且 ≤ N → 马上报 p 里没报过的（why=report-pending）；否则照旧按列表比；列表还是旧的（列表人数 ≠ 标题人数、也没缺人）
//     → why=stale，c 不动，等下一份列表再比（以前这里把 c 改成新数，后到的列表就被当完整静默吞掉）。
//   • 人数涨了：照旧 rose，完整列表换 m（否则并进 m），p 清掉。
//   • 每群每个进程第一次一定记 `leave check`（签名里带 m 数），以后变了才记。
static void WCGLeaveCheck(NSString *src, NSString *group, NSArray<NSString *> *newL) {
    if (!group.length) return;
    if (!WCGLeaveScopeAllows(group)) return;   // 0.1-2b：只给监控范围里的群记基线
    NSString *me = WCGLeaveSelfName();   // 锁外读（会调微信）
    NSArray *leavers = nil;
    NSString *logLine = nil, *pendLine = nil;
    BOOL dirty = NO;
    os_unfair_lock_lock(&gWCGLeaveLock);
    WCGLeaveStoreLoadLocked();
    BOOL fresh = newL.count > 0;
    if (fresh) gWCGLeaveLast[group] = [NSSet setWithArray:newL];
    NSSet *last = gWCGLeaveLast[group];
    NSUInteger tc = gWCGLeaveTitleN[group].unsignedIntegerValue;   // 0 = 这次进程里还没读到标题人数
    NSMutableDictionary *e = gWCGLeaveStore[group];
    NSUInteger listN = last ? last.count + ((me && ![last containsObject:me]) ? 1 : 0) : 0;   // 列表折成含自己的人数
    NSString *why = nil;
    NSUInteger oldC = 0, missN = 0, repN = 0;
    BOOL complete = NO;
    if (!e) {
        if (last || tc) {
            gWCGLeaveStore[group] = [@{@"m": last ? [last mutableCopy] : [NSMutableSet set], @"r": [NSMutableSet set], @"p": [NSMutableSet set], @"c": @(tc), @"t0": @([[NSDate date] timeIntervalSince1970])} mutableCopy];
            dirty = YES; why = @"baseline";
            complete = last && tc && listN == tc;
        } else why = @"nobase";   // 0.1-2y：每群每进程第一次也记一行
    } else {
        NSMutableSet *m = e[@"m"], *r = e[@"r"], *p = e[@"p"];
        if (!p) { p = [NSMutableSet set]; e[@"p"] = p; }
        oldC = [e[@"c"] unsignedIntegerValue];
        NSUInteger ref = tc ?: oldC;
        complete = last && ref && listN == ref;
        if (!m.count && last) { [m setSet:last]; dirty = YES; }   // 先读到标题、后来才有列表：补基线
        // 0.1-2z 第 1 项（用户认可的规则）：c ≤ 100 的群，后台成员列表 ⊊ m 且 缺的人数 == c − 列表人数（≥1）→ 信它，马上报（why=report-bg），
        //   c = 列表人数、m 去掉这些人；这次进程的标题人数也记成新数（不然旧标题数 > c 会被当成「人数涨了」把刚报的人当回来）。c > 100 照旧 pending + 标题确认。
        BOOL bgDone = NO;
        if (fresh && last && oldC && oldC <= 100 && listN < oldC) {
            NSMutableSet *miss = [m mutableCopy];
            [miss minusSet:last];
            if (me) [miss removeObject:me];
            [miss minusSet:r];
            BOOL subset = [last isSubsetOfSet:[m setByAddingObject:me ?: @""]];
            if (subset && miss.count >= 1 && miss.count == oldC - listN) {
                missN = repN = miss.count;
                [r unionSet:miss];
                leavers = [miss.allObjects sortedArrayUsingSelector:@selector(compare:)];
                [m minusSet:miss];
                [p removeAllObjects];
                e[@"c"] = @(listN);
                gWCGLeaveTitleN[group] = @(listN);
                tc = listN;
                dirty = YES; bgDone = YES;
                why = @"report-bg";
            }
        }
        if (bgDone) {}
        else if (!tc) {
            if (!oldC) why = @"nocount";
            else if (!fresh || !last) why = @"nocount-c";
            else if (complete) { if (![m isEqualToSet:last]) { [m setSet:last]; dirty = YES; } why = @"same-c"; }
            else if (listN < oldC) {
                NSMutableSet *miss = [m mutableCopy];
                [miss minusSet:last];
                if (me) [miss removeObject:me];
                [miss minusSet:r];
                missN = miss.count;
                BOOL subset = [last isSubsetOfSet:[m setByAddingObject:me ?: @""]];
                if (subset && missN >= 1 && missN <= 3 && missN == oldC - listN) {
                    if (![p isEqualToSet:miss]) { [p setSet:miss]; dirty = YES; pendLine = [NSString stringWithFormat:@"leave pending room=%@ n=%lu c=%lu list=%lu", group, (unsigned long)missN, (unsigned long)oldC, (unsigned long)listN]; }
                    why = @"pending";
                } else why = subset ? @"nocount-partial" : @"nocount-new";
            } else why = @"nocount-more";   // 列表比 c 多：没有标题人数不动 c
        }
        else if (!oldC) { e[@"c"] = @(tc); if (complete) [m setSet:last]; dirty = YES; why = @"baseline-count"; }
        else if (tc > oldC) {   // 人数涨了：在最新列表里的已报的人 = 真回来了
            NSUInteger back = 0;
            for (NSString *u in [r allObjects]) if ([last containsObject:u]) { [r removeObject:u]; back++; }
            if (last) { if (complete) [m setSet:last]; else [m unionSet:last]; }
            [p removeAllObjects];
            e[@"c"] = @(tc); dirty = YES;
            why = back ? [NSString stringWithFormat:@"rose rejoin=%lu", (unsigned long)back] : @"rose";
        } else if (tc == oldC) {
            if (complete && ![m isEqualToSet:last]) { [m setSet:last]; dirty = YES; }
            if (p.count && complete) { [p removeAllObjects]; dirty = YES; }   // 人数没少：待确认的作废
            why = @"same";
        } else {   // 人数少了
            NSUInteger N = oldC - tc;
            NSMutableSet *pp = [p mutableCopy];
            [pp minusSet:r];
            if (pp.count && p.count <= N) {   // 后台列表早就看到少了谁：直接报
                missN = p.count; repN = pp.count;
                [r unionSet:pp];
                leavers = [pp.allObjects sortedArrayUsingSelector:@selector(compare:)];
                [m minusSet:p];
                if (complete) [m setSet:last];
                [p removeAllObjects];
                e[@"c"] = @(tc); dirty = YES;
                why = @"report-pending";
            } else if (tc == 1 && me) {   // 0.1-2y 第 3 项：只剩自己 = m 里除自己以外没报过的都走了（不用等列表）
                NSMutableSet *miss = [m mutableCopy];
                [miss removeObject:me];
                missN = miss.count;
                [miss minusSet:r];
                repN = miss.count;
                [r unionSet:miss];
                leavers = [miss.allObjects sortedArrayUsingSelector:@selector(compare:)];
                [m setSet:[NSSet setWithObject:me]];
                [p removeAllObjects];
                e[@"c"] = @(tc); dirty = YES;
                why = repN ? @"report-solo" : @"already";
            } else if (!last) why = @"nolist";
            else {
                NSMutableSet *miss = [m mutableCopy];
                [miss minusSet:last];
                if (me) [miss removeObject:me];
                missN = miss.count;
                if (missN > N) why = @"partial";   // 半份列表：不报，等下一份，c / m 不动
                else if (!missN && !complete) why = @"stale";   // 列表还是少之前的：c 不动，等下一份
                else {
                    [miss minusSet:r];
                    repN = miss.count;
                    [r unionSet:miss];
                    leavers = [miss.allObjects sortedArrayUsingSelector:@selector(compare:)];
                    if (complete) [m setSet:last]; else [m minusSet:miss];
                    [p removeAllObjects];
                    e[@"c"] = @(tc); dirty = YES;
                    why = repN ? @"report" : (missN ? @"already" : @"nomiss");
                }
            }
        }
    }
    if (why) {
        NSUInteger mN = [(NSSet *)gWCGLeaveStore[group][@"m"] count];
        NSString *sig = [NSString stringWithFormat:@"%lu>%lu|%lu|%lu|%@", (unsigned long)oldC, (unsigned long)tc, (unsigned long)missN, (unsigned long)repN, why];
        if (![gWCGLeaveLastLog[group] isEqualToString:sig]) {
            gWCGLeaveLastLog[group] = sig;
            logLine = [NSString stringWithFormat:@"leave check room=%@ count=%lu→%lu src=%@ list=%lu m=%lu complete=%d missing=%lu report=%lu why=%@", group, (unsigned long)oldC, (unsigned long)tc,
                       src, (unsigned long)last.count, (unsigned long)mN, complete, (unsigned long)missN, (unsigned long)repN, why];
        }
    }
    os_unfair_lock_unlock(&gWCGLeaveLock);
    static int logN = 0;
    if (logLine && logN++ < 300) WCGDiagLog(logLine);
    static int pendN = 0;
    if (pendLine && pendN++ < 60) WCGDiagLog(pendLine);
    if (dirty) WCGLeaveStoreSaveSoon();
    if (leavers.count) {
        NSString *g = group;
        dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGLeaveInsertTip(g, leavers); } @catch (__unused NSException *ex) {} });
    }
}
static void WCGLeaveCompare(NSString *src, NSString *group, NSArray<NSString *> *oldL, NSArray<NSString *> *newL) {
    (void)oldL;
    if (!newL.count) return;
    WCGLeaveCheck(src, group, newL);
}
// 0.1-2v 第 1 项：聊天页标题「群名(N)」的 N = 权威群人数。
// 0.1-2w 第 1 项：0.1-2v 的 WCGLeaveNoteTitleCount 在设备上一次都没走到 `leave title`（诊断 4d3326172487 里没有这一行，
//   同一时刻 `subtitle labels=3 [(497) 17] …` 和 `leave room appear group=…@chatroom base=497` 都在）→ 它自己的过滤（推断：导航栈顶核对）没过。
//   现在不再单独扫导航栏：WCGHideNavSubtitle 收集完同一批 UILabel 直接调这里（同一个数，已证实读得到），去掉栈顶核对；
//   群 ID = WCGSortChatNameForVC（和 `leave room appear` 同一个来源）。只取 ≥15pt、以「(数字)」/「（数字）」结尾的字，不止一个不同的数 = 不用。
//   诊断：`leave title room= n=`（每群每个进程第一次 + 数变了）；读不出数 `leave title room= n=0 why=nonum|multi|nogroup`（变了才记）；
//   栈顶不是这个聊天页时只记一次 `leave title top=<类> vc=<类>`（不再挡）。
static void WCGLeaveCountFieldCheckSoon(NSString *group, NSUInteger n);
void WCGLeaveTitleFromLabels(UIViewController *vc, NSArray *labels) {
    if (!WCGLeaveMonitorEnabled() || !vc.isViewLoaded || !vc.view.window) return;
    NSString *g = nil;
    @try { g = WCGSortChatNameForVC(vc); } @catch (__unused NSException *e) { g = nil; }
    if (![g hasSuffix:@"@chatroom"]) {
        if (g.length && [g containsString:@"@"]) WCGDiagOnChange([NSString stringWithFormat:@"leave title room=%@ n=0 why=nogroup", g], nil);
        return;
    }
    UIViewController *top = vc.navigationController.topViewController;
    if (top && top != vc) WCGDiagOnChange([NSString stringWithFormat:@"leave title top=%@ vc=%@", NSStringFromClass([top class]), NSStringFromClass([vc class])], nil);
    NSMutableSet *nums = [NSMutableSet set];
    static NSRegularExpression *re = nil;
    if (!re) re = [NSRegularExpression regularExpressionWithPattern:@"[(（](\\d{1,5})[)）]\\s*$" options:0 error:nil];
    for (id o in labels) {
        if (![o isKindOfClass:[UILabel class]]) continue;
        UILabel *l = (UILabel *)o;
        NSString *t = l.text;
        if (!t.length || l.font.pointSize < 15) continue;
        NSTextCheckingResult *mt = [re firstMatchInString:t options:0 range:NSMakeRange(0, t.length)];
        if (mt) [nums addObject:@([[t substringWithRange:[mt rangeAtIndex:1]] integerValue])];
    }
    if (nums.count != 1) { WCGDiagOnChange([NSString stringWithFormat:@"leave title room=%@ n=0 why=%@", g, nums.count ? @"multi" : @"nonum"], nil); return; }
    NSUInteger n = [nums.anyObject unsignedIntegerValue];
    if (n < 1) return;   // 0.1-2y 第 3 项：以前 n < 2 就丢 → 2 人群退到「测试(1)」（诊断 `subtitle labels=2 [(1) 17] [测试 17]`）一行 leave title / leave check 都没有
    BOOL changed = NO;
    os_unfair_lock_lock(&gWCGLeaveLock);
    WCGLeaveStoreLoadLocked();
    changed = gWCGLeaveTitleN[g].unsignedIntegerValue != n;
    gWCGLeaveTitleN[g] = @(n);
    os_unfair_lock_unlock(&gWCGLeaveLock);
    if (!changed) return;
    WCGDiagLog([NSString stringWithFormat:@"leave title room=%@ n=%lu", g, (unsigned long)n]);
    WCGLeaveCheck(@"title", g, nil);
    WCGLeaveCountFieldCheckSoon(g, n);   // 0.1-2x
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
    // 0.1-2y 第 3 项：还没有标题人数、记下的人数 c 也是 0 → 用 base（已存成员数）当人数，后面的列表 / 标题按它比；每群每进程一次 leave check src=appear
    NSMutableDictionary *se = gWCGLeaveStore[g];
    BOOL seed = se && baseN >= 1 && !gWCGLeaveTitleN[g].unsignedIntegerValue && ![se[@"c"] unsignedIntegerValue];
    if (seed) se[@"c"] = @(baseN);
    static NSMutableSet *checked = nil;
    if (!checked) checked = [NSMutableSet set];
    BOOL firstCheck = ![checked containsObject:g];
    [checked addObject:g];
    os_unfair_lock_unlock(&gWCGLeaveLock);
    if (seed) WCGLeaveStoreSaveSoon();
    if (firstCheck) WCGLeaveCheck(@"appear", g, nil);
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
// 0.1-2x 第 5 项：找群人数字段（只记，不用）。第一次成员回调时一次性 `leave contact dump cls= ivars=`：CContact 这条链上所有 ivar 名:类型，
//   数值型（c C s S i I l L q Q f d B）带值；属性名里含 Count / Num / Member 的列出来。之后每次读到标题人数，把这个群最近一次回调的联系人里
//   数值 ivar 值 == 标题人数的名字记一次 `leave count field cand room= n= ivars=`（不同的才记，≤20）。
static NSMapTable<NSString *, id> *gWCGLeaveContactOf = nil;   // 群 → 最近回调的 CContact（weak，锁里用）
static NSDictionary<NSString *, NSNumber *> *WCGLeaveNumIvars(id obj, NSMutableString *dump) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (Class c = object_getClass(obj); c && c != [NSObject class]; c = class_getSuperclass(c)) {
        unsigned int n = 0;
        Ivar *ivs = class_copyIvarList(c, &n);
        for (unsigned int i = 0; i < n; i++) {
            const char *nm = ivar_getName(ivs[i]), *ty = ivar_getTypeEncoding(ivs[i]);
            if (!nm || !ty) continue;
            NSNumber *v = nil;
            const char *base = (const char *)(__bridge void *)obj + ivar_getOffset(ivs[i]);
            switch (ty[0]) {
                case 'c': v = @(*(const signed char *)base); break;
                case 'C': v = @(*(const unsigned char *)base); break;
                case 'B': v = @(*(const bool *)base); break;
                case 's': v = @(*(const short *)base); break;
                case 'S': v = @(*(const unsigned short *)base); break;
                case 'i': v = @(*(const int *)base); break;
                case 'I': v = @(*(const unsigned int *)base); break;
                case 'l': v = @(*(const long *)base); break;
                case 'L': v = @(*(const unsigned long *)base); break;
                case 'q': v = @(*(const long long *)base); break;
                case 'Q': v = @(*(const unsigned long long *)base); break;
                case 'f': v = @(*(const float *)base); break;
                case 'd': v = @(*(const double *)base); break;
                default: break;
            }
            NSString *name = @(nm);
            if (v) out[name] = v;
            if (dump && dump.length < 3200) {
                if (v) [dump appendFormat:@" %@=%@", name, v];
                else [dump appendFormat:@" %@:%c", name, ty[0] == '@' ? 'o' : ty[0]];
            }
        }
        free(ivs);
        if (dump && dump.length < 3200) {
            unsigned int pn = 0;
            objc_property_t *ps = class_copyPropertyList(c, &pn);
            for (unsigned int i = 0; i < pn && dump.length < 3200; i++) {
                NSString *pnm = @(property_getName(ps[i]));
                if ([pnm rangeOfString:@"count" options:NSCaseInsensitiveSearch].location != NSNotFound || [pnm rangeOfString:@"num" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                    [pnm rangeOfString:@"member" options:NSCaseInsensitiveSearch].location != NSNotFound) [dump appendFormat:@" prop:%@", pnm];
            }
            free(ps);
        }
    }
    return out;
}
static void WCGLeaveContactSeen(NSString *group, id contact) {
    if (!group || !contact) return;
    os_unfair_lock_lock(&gWCGLeaveLock);
    if (!gWCGLeaveContactOf) gWCGLeaveContactOf = [NSMapTable strongToWeakObjectsMapTable];
    [gWCGLeaveContactOf setObject:contact forKey:group];
    os_unfair_lock_unlock(&gWCGLeaveLock);
    static BOOL dumped = NO;
    if (dumped) return;
    dumped = YES;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"leave contact dump cls=%@ room=%@ ivars=", NSStringFromClass(object_getClass(contact)), group];
    @try { WCGLeaveNumIvars(contact, ms); } @catch (__unused NSException *e) { [ms appendString:@" EXC"]; }
    WCGDiagLog(ms);
}
static void WCGLeaveCountFieldCheck(NSString *group, NSUInteger n) {
    id contact = nil;
    os_unfair_lock_lock(&gWCGLeaveLock);
    contact = [gWCGLeaveContactOf objectForKey:group];
    os_unfair_lock_unlock(&gWCGLeaveLock);
    if (!contact) return;
    NSDictionary *nums = nil;
    @try { nums = WCGLeaveNumIvars(contact, nil); } @catch (__unused NSException *e) { return; }
    NSMutableArray *hit = [NSMutableArray array];
    for (NSString *k in nums) if ([nums[k] longLongValue] == (long long)n) [hit addObject:k];
    [hit sortUsingSelector:@selector(compare:)];
    static int cn = 0;
    if (cn < 20) {
        NSString *line = [NSString stringWithFormat:@"leave count field cand room=%@ n=%lu ivars=%@", group, (unsigned long)n, hit.count ? [hit componentsJoinedByString:@","] : @"none"];
        NSString *key = [NSString stringWithFormat:@"leave count field cand %@|%@", group, [hit componentsJoinedByString:@","]];
        cn++;
        WCGDiagOnChange(key, line);
    }
}
static void WCGLeaveCountFieldCheckSoon(NSString *group, NSUInteger n) { @try { WCGLeaveCountFieldCheck(group, n); } @catch (__unused NSException *e) {} }
static void WCGLeaveAfter(id self, SEL _cmd, NSString *group, NSArray *oldL, id contact) {
    if (!group) return;
    @try {
        NSArray *newL = WCGLeaveMembersOfContact(contact);
        if (newL.count) WCGLeaveContactSeen(group, contact);   // 0.1-2x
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
    return [hex isKindOfClass:[NSString class]] ? WCGColorFromHex(hex, NO) : nil;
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
            NSString *h = WCGColorHexString(WCGLeaveAttrColor(a)); cnt[h] = @(cnt[h].unsignedIntegerValue + r.length);
        }];
        NSString *best = nil;
        for (NSString *h in cnt) if (!best || cnt[h].unsignedIntegerValue > cnt[best].unsignedIntegerValue) best = h;
        if (cnt.count > 1) [as enumerateAttributesInRange:NSMakeRange(0, as.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, __unused BOOL *stop) {
            if (![WCGColorHexString(WCGLeaveAttrColor(a)) isEqualToString:best]) [nameIdx addIndexesInRange:r];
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
            (unsigned long)nameIdx.count, (unsigned long)tsIdx.count, (unsigned long)as.length, [ctx[@"dark"] boolValue], WCGColorHexString(nameC), WCGColorHexString(timeC), WCGColorHexString(textC)]);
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
            WCGDiagLog([NSString stringWithFormat:@"leave tip color v2 cls=%@ dark=%d text=%@ name=%@ time=%@ ts=%@ %@", NSStringFromClass([x class]), dark, WCGColorHexString(textC), WCGColorHexString(nameC), WCGColorHexString(timeC), ts ?: @"-", r]);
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
    Class cc = WCGClsBaseMsgVC();
    UIViewController *vc = WCGOwnerVCOf(cell);   // 0.1-2n：共用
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
