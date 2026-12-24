// WCGlow · Diag
// 诊断日志：内存环 + Caches/WCGlow/diag.log、复制 / 导出 / 清空用的快照和头部
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

// ================= 0.0-8：诊断日志 =================
// 以前每行都把整段 40000 字从 NSUserDefaults 读出来、拼上、写回再 synchronize（每行最多 40KB 的 cfprefs 写，
// 微信的偏好 plist 也跟着大 40KB、每次启动都要读）。改为：内存里一段环形文字（最多 40000 字），
// 最多每秒写一次到 Library/Caches/WCGlow/diag.log（后台串行队列、原子写），进后台 / 退出时马上写。
// 启动后第一次用到时：先读 diag.log；旧版本留在 NSUserDefaults 里的 WCGlowFeatureDiag 先读进内存（放在最前面），再把这个键删掉（只删一次，删了就没了）。
// 内存环一开始就装着文件里的内容，所以「复制功能诊断」拿到的就是 文件（以前的）+ 内存（这次还没写盘的），不重复。
static const NSUInteger kWCGDiagCap = 40000;
// 0.1-2n：内存环允许多出 kWCGDiagSlack 字再裁（满了以后不再每记一行都把 40000 字整段前移）；
// 写盘 / 快照前一律先裁到 kWCGDiagCap，所以文件和「复制 / 导出」拿到的内容和以前一样。
static const NSUInteger kWCGDiagSlack = 8000;
static NSMutableString *gWCGDiagRing = nil;
static BOOL gWCGDiagDirty = NO, gWCGDiagFlushPending = NO;
static NSObject *WCGDiagLock(void) {
    static NSObject *o = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ o = [NSObject new]; });
    return o;
}
static dispatch_queue_t WCGDiagQueue(void) {
    static dispatch_queue_t q = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("com.naonao29.wcglow.diag", DISPATCH_QUEUE_SERIAL); });
    return q;
}
NSString *WCGDiagFilePath(void) {
    static NSString *path = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: NSTemporaryDirectory();
        NSString *dir = [caches stringByAppendingPathComponent:@"WCGlow"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        path = [dir stringByAppendingPathComponent:@"diag.log"];
        // 0.0-9：改名前的诊断文件（Caches/WeChatReuse/diag.log）在、新文件还没有：抄一份过来（旧文件不动）
        NSString *oldPath = [[caches stringByAppendingPathComponent:@"WeChatReuse"] stringByAppendingPathComponent:@"diag.log"];
        NSFileManager *fm = [NSFileManager defaultManager];
        if (![fm fileExistsAtPath:path] && [fm fileExistsAtPath:oldPath]) [fm copyItemAtPath:oldPath toPath:path error:NULL];
    });
    return path;
}
// 只留最后 kWCGDiagCap 字（不切断一个字符）；调用时已持锁
static void WCGDiagTrimLocked(NSMutableString *s) {
    if (s.length <= kWCGDiagCap) return;
    NSUInteger cut = s.length - kWCGDiagCap;
    NSRange r = [s rangeOfComposedCharacterSequenceAtIndex:cut];
    if (r.location < cut) cut = NSMaxRange(r);
    [s deleteCharactersInRange:NSMakeRange(0, MIN(cut, s.length))];
}
// 在串行队列上写：拿快照（持锁），写文件（不持锁）。同一队列上排队，写盘顺序 = 快照顺序。
static void WCGDiagWriteOnQueue(void) {
    NSString *snap = nil;
    @synchronized (WCGDiagLock()) {
        gWCGDiagFlushPending = NO;
        if (!gWCGDiagDirty) return;
        gWCGDiagDirty = NO;
        WCGDiagTrimLocked(gWCGDiagRing);
        snap = [gWCGDiagRing copy];
    }
    @try { [[snap dataUsingEncoding:NSUTF8StringEncoding] writeToFile:WCGDiagFilePath() atomically:YES]; } @catch (__unused NSException *e) {}
}
static void WCGDiagFlushNow(void) {
    dispatch_sync(WCGDiagQueue(), ^{ WCGDiagWriteOnQueue(); });
}
void WCGDiagSetup(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableString *ring = [NSMutableString string];
        BOOL migrated = NO;
        @try {
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            NSString *old = [ud stringForKey:kWCGKeyFeatureDiag];
            if (old.length) [ring appendString:old];
            if ([ud objectForKey:kWCGKeyFeatureDiag]) { [ud removeObjectForKey:kWCGKeyFeatureDiag]; migrated = YES; }
            NSString *file = [NSString stringWithContentsOfFile:WCGDiagFilePath() encoding:NSUTF8StringEncoding error:NULL];
            if (file.length) [ring appendString:file];
        } @catch (__unused NSException *e) {}
        @synchronized (WCGDiagLock()) {
            WCGDiagTrimLocked(ring);
            gWCGDiagRing = ring;
            if (migrated) gWCGDiagDirty = YES;
        }
        if (migrated) dispatch_async(WCGDiagQueue(), ^{ WCGDiagWriteOnQueue(); });
        for (NSString *n in @[UIApplicationDidEnterBackgroundNotification, UIApplicationWillTerminateNotification]) {
            [[NSNotificationCenter defaultCenter] addObserverForName:n object:nil queue:nil usingBlock:^(__unused NSNotification *note) { WCGDiagFlushNow(); }];
        }
    });
}
void WCGDiagLog(NSString *line) {
    @try {
        WCGDiagSetup();
        if (![line isKindOfClass:[NSString class]]) line = [NSString stringWithFormat:@"%@", line];   // nil / 非字符串：和以前 stringWithFormat:@"%@\n" 一样
        @synchronized (WCGDiagLock()) {
            [gWCGDiagRing appendString:line];
            [gWCGDiagRing appendString:@"\n"];
            if (gWCGDiagRing.length > kWCGDiagCap + kWCGDiagSlack) WCGDiagTrimLocked(gWCGDiagRing);
            gWCGDiagDirty = YES;
            if (!gWCGDiagFlushPending) {
                gWCGDiagFlushPending = YES;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), WCGDiagQueue(), ^{ WCGDiagWriteOnQueue(); });
            }
        }
    } @catch (__unused NSException *e) {}
}
// 0.0-8：「详细诊断」开关（tag 57，WCGlowVerboseDiag，默认关）。关着时视图树 / 笔记数据和打开方法 / 聊天顶部 dump / 新消息胶囊候选 /
// 同一聊天页第二次起的 input audit 这些长内容不记，短的关键行照记。
static BOOL WCGDiagVerboseRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyVerboseDiag]; }
BOOL WCGDiagVerbose(void) { WCG_PREF_CACHED(BOOL, WCGDiagVerboseRead()); }
void WCGDiagClear(void) {
    WCGDiagSetup();
    @synchronized (WCGDiagLock()) { [gWCGDiagRing setString:@""]; gWCGDiagDirty = YES; }
    WCGDiagFlushNow();
}
// 文件（以前的）+ 内存（还没写盘的）——内存环开头就是文件内容，所以直接拿内存；内存是空的才读文件
NSString *WCGDiagSnapshot(void) {
    WCGDiagSetup();
    NSString *s = nil;
    @synchronized (WCGDiagLock()) { WCGDiagTrimLocked(gWCGDiagRing); s = [gWCGDiagRing copy]; }
    if (!s.length) s = [NSString stringWithContentsOfFile:WCGDiagFilePath() encoding:NSUTF8StringEncoding error:NULL];
    return s ?: @"";
}
// 「复制功能诊断」/「导出诊断」的头：版本、iOS、微信版本、全部开关
NSString *WCGDiagHeader(void) {
    NSDictionary *info = [[NSBundle mainBundle] infoDictionary];
    NSString *wx = [NSString stringWithFormat:@"%@(%@)", info[@"CFBundleShortVersionString"] ?: @"?", info[@"CFBundleVersion"] ?: @"?"];
    UIDevice *dev = [UIDevice currentDevice];
    return [NSString stringWithFormat:@"WCGlow %@ 功能诊断\niOS %@ (%@) · 微信 %@\n开关 %@\n开关 原群名=%d 头像=%d 定位=%d 搜索=%d 右滑=%@ 左滑=%@\n",
        kWCGPluginVersion, dev.systemVersion, dev.model, wx, WCGSwitchStatesString(),
        WCGHideGroupOrigNameEnabled(), WCGRoundAvatarEnabled(), WCGQuoteLocateEnabled(),
        WCGChatSearchButtonEnabled(), WCGSwipeActionName(NO), WCGSwipeActionName(YES)];
}
