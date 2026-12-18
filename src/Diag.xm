// WeChatReuse · Diag
// 诊断日志：内存环 + Caches/WeChatReuse/diag.log、复制 / 导出 / 清空用的快照和头部
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// ================= 0.0-8：诊断日志 =================
// 以前每行都把整段 40000 字从 NSUserDefaults 读出来、拼上、写回再 synchronize（每行最多 40KB 的 cfprefs 写，
// 微信的偏好 plist 也跟着大 40KB、每次启动都要读）。改为：内存里一段环形文字（最多 40000 字），
// 最多每秒写一次到 Library/Caches/WeChatReuse/diag.log（后台串行队列、原子写），进后台 / 退出时马上写。
// 启动后第一次用到时：先读 diag.log；旧版本留在 NSUserDefaults 里的 WeChatReuseFeatureDiag 先读进内存（放在最前面），再把这个键删掉（只删一次，删了就没了）。
// 内存环一开始就装着文件里的内容，所以「复制功能诊断」拿到的就是 文件（以前的）+ 内存（这次还没写盘的），不重复。
static const NSUInteger kReuseDiagCap = 40000;
static NSMutableString *gReuseDiagRing = nil;
static BOOL gReuseDiagDirty = NO, gReuseDiagFlushPending = NO;
static NSObject *ReuseDiagLock(void) {
    static NSObject *o = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ o = [NSObject new]; });
    return o;
}
static dispatch_queue_t ReuseDiagQueue(void) {
    static dispatch_queue_t q = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("com.carolina.wechatreuse.diag", DISPATCH_QUEUE_SERIAL); });
    return q;
}
NSString *ReuseDiagFilePath(void) {
    static NSString *path = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: NSTemporaryDirectory();
        NSString *dir = [caches stringByAppendingPathComponent:@"WeChatReuse"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        path = [dir stringByAppendingPathComponent:@"diag.log"];
    });
    return path;
}
// 只留最后 kReuseDiagCap 字（不切断一个字符）；调用时已持锁
static void ReuseDiagTrimLocked(NSMutableString *s) {
    if (s.length <= kReuseDiagCap) return;
    NSUInteger cut = s.length - kReuseDiagCap;
    NSRange r = [s rangeOfComposedCharacterSequenceAtIndex:cut];
    if (r.location < cut) cut = NSMaxRange(r);
    [s deleteCharactersInRange:NSMakeRange(0, MIN(cut, s.length))];
}
// 在串行队列上写：拿快照（持锁），写文件（不持锁）。同一队列上排队，写盘顺序 = 快照顺序。
static void ReuseDiagWriteOnQueue(void) {
    NSString *snap = nil;
    @synchronized (ReuseDiagLock()) {
        gReuseDiagFlushPending = NO;
        if (!gReuseDiagDirty) return;
        gReuseDiagDirty = NO;
        snap = [gReuseDiagRing copy];
    }
    @try { [[snap dataUsingEncoding:NSUTF8StringEncoding] writeToFile:ReuseDiagFilePath() atomically:YES]; } @catch (__unused NSException *e) {}
}
static void ReuseDiagFlushNow(void) {
    dispatch_sync(ReuseDiagQueue(), ^{ ReuseDiagWriteOnQueue(); });
}
void ReuseDiagSetup(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableString *ring = [NSMutableString string];
        BOOL migrated = NO;
        @try {
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            NSString *old = [ud stringForKey:kReuseKeyFeatureDiag];
            if (old.length) [ring appendString:old];
            if ([ud objectForKey:kReuseKeyFeatureDiag]) { [ud removeObjectForKey:kReuseKeyFeatureDiag]; migrated = YES; }
            NSString *file = [NSString stringWithContentsOfFile:ReuseDiagFilePath() encoding:NSUTF8StringEncoding error:NULL];
            if (file.length) [ring appendString:file];
        } @catch (__unused NSException *e) {}
        @synchronized (ReuseDiagLock()) {
            ReuseDiagTrimLocked(ring);
            gReuseDiagRing = ring;
            if (migrated) gReuseDiagDirty = YES;
        }
        if (migrated) dispatch_async(ReuseDiagQueue(), ^{ ReuseDiagWriteOnQueue(); });
        for (NSString *n in @[UIApplicationDidEnterBackgroundNotification, UIApplicationWillTerminateNotification]) {
            [[NSNotificationCenter defaultCenter] addObserverForName:n object:nil queue:nil usingBlock:^(__unused NSNotification *note) { ReuseDiagFlushNow(); }];
        }
    });
}
void ReuseDiagLog(NSString *line) {
    @try {
        ReuseDiagSetup();
        NSString *add = [NSString stringWithFormat:@"%@\n", line];
        @synchronized (ReuseDiagLock()) {
            [gReuseDiagRing appendString:add];
            ReuseDiagTrimLocked(gReuseDiagRing);
            gReuseDiagDirty = YES;
            if (!gReuseDiagFlushPending) {
                gReuseDiagFlushPending = YES;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), ReuseDiagQueue(), ^{ ReuseDiagWriteOnQueue(); });
            }
        }
    } @catch (__unused NSException *e) {}
}
// 0.0-8：「详细诊断」开关（tag 57，WeChatReuseVerboseDiag，默认关）。关着时视图树 / 笔记数据和打开方法 / 聊天顶部 dump / 新消息胶囊候选 /
// 同一聊天页第二次起的 input audit 这些长内容不记，短的关键行照记。
static BOOL ReuseDiagVerboseRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeyVerboseDiag]; }
BOOL ReuseDiagVerbose(void) { REUSE_PREF_CACHED(BOOL, ReuseDiagVerboseRead()); }
void ReuseDiagClear(void) {
    ReuseDiagSetup();
    @synchronized (ReuseDiagLock()) { [gReuseDiagRing setString:@""]; gReuseDiagDirty = YES; }
    ReuseDiagFlushNow();
}
// 文件（以前的）+ 内存（还没写盘的）——内存环开头就是文件内容，所以直接拿内存；内存是空的才读文件
NSString *ReuseDiagSnapshot(void) {
    ReuseDiagSetup();
    NSString *s = nil;
    @synchronized (ReuseDiagLock()) { s = [gReuseDiagRing copy]; }
    if (!s.length) s = [NSString stringWithContentsOfFile:ReuseDiagFilePath() encoding:NSUTF8StringEncoding error:NULL];
    return s ?: @"";
}
// 「复制功能诊断」/「导出诊断」的头：版本、iOS、微信版本、全部开关
NSString *ReuseDiagHeader(void) {
    NSDictionary *info = [[NSBundle mainBundle] infoDictionary];
    NSString *wx = [NSString stringWithFormat:@"%@(%@)", info[@"CFBundleShortVersionString"] ?: @"?", info[@"CFBundleVersion"] ?: @"?"];
    UIDevice *dev = [UIDevice currentDevice];
    return [NSString stringWithFormat:@"WeChatReuse %@ 功能诊断\niOS %@ (%@) · 微信 %@\n开关 %@\n开关 原群名=%d 头像=%d 定位=%d 搜索=%d 右滑=%@ 左滑=%@\n",
        kReusePluginVersion, dev.systemVersion, dev.model, wx, ReuseSwitchStatesString(),
        ReuseHideGroupOrigNameEnabled(), ReuseRoundAvatarEnabled(), ReuseQuoteLocateEnabled(),
        ReuseChatSearchButtonEnabled(), ReuseSwipeActionName(NO), ReuseSwipeActionName(YES)];
}
