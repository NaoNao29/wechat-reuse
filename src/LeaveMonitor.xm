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

#import "WCG.h"
#import <substrate.h>

static os_unfair_lock gWCGLeaveLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary<NSString *, NSValue *> *gWCGLeaveOrig = nil;      // 「类名|方法」→ 原 IMP
static NSMutableDictionary<NSString *, NSArray *> *gWCGLeaveCache = nil;     // 群ID → 上次见到的成员（旧列表拿不到时用）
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
    return [t isKindOfClass:[NSString class]] && t.length ? t : kWCGLeaveDefaultTemplate;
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

// ---------- 比对 ----------
static void WCGLeaveCompare(NSString *src, NSString *group, NSArray<NSString *> *oldL, NSArray<NSString *> *newL) {
    if (!group.length) return;
    NSArray *cached = nil;
    os_unfair_lock_lock(&gWCGLeaveLock);
    if (!gWCGLeaveCache) gWCGLeaveCache = [NSMutableDictionary dictionary];
    cached = gWCGLeaveCache[group];
    if (newL.count) gWCGLeaveCache[group] = newL;
    os_unfair_lock_unlock(&gWCGLeaveLock);
    if (!oldL.count) oldL = cached;   // 旧对象上没有（新建的联系人对象）：用上次见到的
    if (!(oldL.count > newL.count && newL.count > 0)) return;
    if (!WCGLeaveScopeAllows(group)) return;
    NSMutableOrderedSet *left = [NSMutableOrderedSet orderedSetWithArray:oldL];
    [left minusSet:[NSSet setWithArray:newL]];
    NSString *me = WCGLeaveSelfName();
    if (me) [left removeObject:me];
    if (!left.count) return;
    if (left.count > 10 && left.count * 2 > oldL.count) {
        WCGDiagLog([NSString stringWithFormat:@"leave skip partial src=%@ group=%@ old=%lu new=%lu left=%lu", src, group, (unsigned long)oldL.count, (unsigned long)newL.count, (unsigned long)left.count]);
        return;
    }
    NSArray *sorted = [left.array sortedArrayUsingSelector:@selector(compare:)];
    NSString *key = [NSString stringWithFormat:@"%@|%@", group, [sorted componentsJoinedByString:@","]];
    CFTimeInterval now = CACurrentMediaTime();
    BOOL dup = NO;
    os_unfair_lock_lock(&gWCGLeaveLock);
    if (!gWCGLeaveSeen) gWCGLeaveSeen = [NSMutableDictionary dictionary];
    for (NSString *k in [gWCGLeaveSeen allKeys]) if (now - gWCGLeaveSeen[k].doubleValue > 2.0) [gWCGLeaveSeen removeObjectForKey:k];
    if (gWCGLeaveSeen[key]) dup = YES;
    else if (gWCGLeaveSeen.count < 64) gWCGLeaveSeen[key] = @(now);
    os_unfair_lock_unlock(&gWCGLeaveLock);
    WCGDiagLog([NSString stringWithFormat:@"leave hit src=%@ group=%@ old=%lu new=%lu left=%lu dup=%d", src, group, (unsigned long)oldL.count, (unsigned long)newL.count, (unsigned long)left.count, dup]);
    if (dup) return;
    NSArray *leavers = left.array;
    dispatch_async(dispatch_get_main_queue(), ^{ WCGLeaveInsertTip(group, leavers); });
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
static void WCGLeaveTipApplyLabel(UILabel *lb, UIView *cellView) {
    NSAttributedString *orig = objc_getAssociatedObject(lb, &kWCGLeaveTipOrigKey);
    NSString *text = lb.attributedText.string ?: lb.text;
    NSArray *nameRanges = nil, *users = nil; NSString *group = nil; NSValue *timeRange = nil;
    if (!WCGLeaveTipInfo(text, &nameRanges, &users, &group, &timeRange)) { if (objc_getAssociatedObject(lb, &kWCGLeaveTipBtnKey) || orig) WCGLeaveTipClear(lb); return; }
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
        WCGDiagLog([NSString stringWithFormat:@"leave tip cell styled map=%d names=%lu btns=%lu touchable=%d chain=%@", users != nil, (unsigned long)nameRanges.count, (unsigned long)btns.count, touchable, [chain componentsJoinedByString:@"<"]]);
    }
}
// UITableViewCell layoutSubviews 调（退群监控开着才进来）：cell 里找文字是我们提示的 UILabel（≤ 6 层）
void WCGLeaveTipCellApply(UITableViewCell *cell) {
    if (!WCGLeaveMonitorEnabled() || !cell.window) return;
    Class cc = NSClassFromString(@"BaseMsgContentViewController");
    UIViewController *vc = nil;
    for (UIResponder *r = cell.nextResponder; r && !vc; r = r.nextResponder) if ([r isKindOfClass:[UIViewController class]]) vc = (UIViewController *)r;
    if (!cc || ![vc isKindOfClass:cc]) return;   // 只管聊天页
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell.contentView, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 120) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if ([x isKindOfClass:[UILabel class]]) { if (((UILabel *)x).text.length >= 2) WCGLeaveTipApplyLabel((UILabel *)x, cell.contentView); continue; }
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
        // 还没有：自己造一个只有用户名的 CContact（资料页自己按用户名去拉）
        if (!c || !WCGLeaveStrKey(c, @[@"m_nsUsrName"]).length) {
            Class cc = NSClassFromString(@"CContact");
            if (cc) {
                id n = [cc new];
                @try { [n setValue:usr forKey:@"m_nsUsrName"]; c = n; *via = @"stub"; } @catch (__unused NSException *e) {}
                @try { if (group.length) [n setValue:group forKey:@"m_nsChatRoomUsrName"]; } @catch (__unused NSException *e) {}   // 猜的键，失败没关系
            }
        }
    } @catch (__unused NSException *e) {}
    return c;
}
static void WCGLeaveOpenProfile(NSString *usr, NSString *group, UIView *from) {
    NSString *via = @"none";
    id contact = WCGLeaveContactFor(usr, group, &via);
    UIViewController *chat = nil;
    for (UIResponder *r = from; r; r = r.nextResponder) if ([r isKindOfClass:[UIViewController class]]) { chat = (UIViewController *)r; break; }
    UINavigationController *nav = chat.navigationController;
    NSString *how = nil;
    @try {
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
    WCGDiagLog([NSString stringWithFormat:@"leave profile usr=%@ contact=%@ via=%@ open=%@ nav=%d", usr, contact ? NSStringFromClass([contact class]) : @"nil", via, how ?: @"failed", nav != nil]);
    if (!how) WCGShowToast(@"打不开资料页，回传「功能诊断」给我");
}
@implementation WCGLeaveTipTapTarget
+ (instancetype)shared { static WCGLeaveTipTapTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [WCGLeaveTipTapTarget new]; }); return t; }
- (void)tap:(UIButton *)b {
    NSString *u = objc_getAssociatedObject(b, &kWCGLeaveTipUserKey);
    if (u.length) WCGLeaveOpenProfile(u, objc_getAssociatedObject(b, &kWCGLeaveTipGroupKey), b);
}
@end
