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

// ---------- 插本地系统消息 ----------
static void WCGLeaveInsertTip(NSString *group, NSArray<NSString *> *leavers) {
    @try {
        NSMutableArray *names = [NSMutableArray array];
        for (NSString *u in leavers) [names addObject:WCGLeaveDisplayName(u)];
        NSDateFormatter *df = [NSDateFormatter new];
        df.dateFormat = @"HH:mm";
        NSString *text = [NSString stringWithFormat:@"%@ 退出了群聊 %@", [names componentsJoinedByString:@"、"], [df stringFromDate:[NSDate date]]];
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
