// WeChatReuse · Prefs
// 开关 / 滑杆读取函数和缓存（REUSE_PREF_CACHED、gReusePrefGen、ReuseSetPref、ReusePrefsSetup）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static UIColor *ReuseMenuBgColorForName(NSString *name);

// ================= 0.0-8：开关 / 滑杆缓存 =================
// 热路径（每次消息 cell / 表格 / 标签布局）都在读开关，以前每次都问 NSUserDefaults。现在每个读取函数把值存在自己的静态变量里，
// 全局代号 gReusePrefGen 变了才重读一次。代号在两种时候变：插件自己写偏好（全部走 ReuseSetPref）、
// 以及 NSUserDefaultsDidChangeNotification（兜底：别处改了偏好也能马上生效）。读取函数里的默认值、取值范围一行没改。
int64_t gReusePrefGen = 1;
static void ReusePrefsInvalidate(void) { __atomic_add_fetch(&gReusePrefGen, 1, __ATOMIC_ACQ_REL); }
// 对象型偏好（颜色名等字符串）：同一个代号下按键缓存（加锁，线程安全）
id ReusePrefCachedObject(NSString *key) {
    static os_unfair_lock lk = OS_UNFAIR_LOCK_INIT;
    static NSMutableDictionary *cache = nil;
    static int64_t gen = 0;
    if (!key) return nil;
    int64_t cur = __atomic_load_n(&gReusePrefGen, __ATOMIC_ACQUIRE);
    id v = nil;
    os_unfair_lock_lock(&lk);
    if (!cache || gen != cur) { cache = [NSMutableDictionary dictionary]; gen = cur; }
    v = cache[key];
    os_unfair_lock_unlock(&lk);
    if (!v) {
        v = [[NSUserDefaults standardUserDefaults] objectForKey:key] ?: (id)[NSNull null];
        os_unfair_lock_lock(&lk);
        if (gen == cur) cache[key] = v;
        os_unfair_lock_unlock(&lk);
    }
    return v == (id)[NSNull null] ? nil : v;
}
// 插件里所有写偏好的地方都走这里（值为 nil = 删掉这个键），写完马上让缓存失效
void ReuseSetPref(NSString *key, id value) {
    if (!key) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (value) [ud setObject:value forKey:key]; else [ud removeObjectForKey:key];
    ReusePrefsInvalidate();
    if ([key isEqualToString:kReuseKeyNewMsgPillGlass] || [key isEqualToString:kReuseKeyNoSeparator]) ReuseLazyHooksCheck();   // 0.0-8 B6：开关刚打开就装钩子
}
// 0.0-8 B6：按需装的钩子（胶囊玻璃、移除分割线）：开关开着才装，各自只装一次（启动时 %ctor 调一次，ReuseSetPref 写这两个键时再调）
void ReuseLazyHooksCheck(void) {
    if (ReuseNewMsgPillGlassEnabled()) ReusePillHooksInstall();
    if (ReuseNoSeparatorEnabled()) ReuseSepHooksInstall();
}
void ReusePrefsSetup(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:NSUserDefaultsDidChangeNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) { ReusePrefsInvalidate(); }];
    });
}

static BOOL ReuseNewMsgPillGlassEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeyNewMsgPillGlass]; }
BOOL ReuseNewMsgPillGlassEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseNewMsgPillGlassEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效   // 新消息提示玻璃（tag 55）
static BOOL ReuseEdgeBackNativeEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeyEdgeBackNative]; }
BOOL ReuseEdgeBackNativeEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseEdgeBackNativeEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效    // 边缘返回用系统过渡（tag 56）

// ---------- 真功能：往 MMMenuContentView 里加「复用」（兜底） ----------
// v3 诊断结论：长按菜单是 MMMenuWindow -> MMMenuContentView -> MMMenuItemView，
// 内容由 MMMenuItemData.itemRows（行数组）驱动，updateWithData:animated: 是渲染入口。
// v10 起主插入点改到 operationMenuItems，这里只保留兜底：万一菜单不是从
// operationMenuItems 来的，渲染前仍能追加一个「复用」（已做去重检查）。
// 开关：NSUserDefaults 的 WeChatReuseEnabled，默认开；设置页入口见上面 v10。

static BOOL ReuseSwitchEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL ReuseSwitchEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseSwitchEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效

// v21 起的开关；0.0-7 起全部默认关（没存过就当关）。
static BOOL ReusePlusLongPressEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyPlusLongPressEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL ReusePlusLongPressEnabled(void) { REUSE_PREF_CACHED(BOOL, ReusePlusLongPressEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
// 0.0-7：右边缘左滑返回、移除分割线，默认关
static BOOL ReuseEdgeBackEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeyEdgeBack]; }
BOOL ReuseEdgeBackEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseEdgeBackEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseNoSeparatorEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeyNoSeparator]; }
BOOL ReuseNoSeparatorEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseNoSeparatorEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
// r4：引用块灰底圆角（值跟随「气泡圆角」），默认关
static BOOL ReuseQuoteRoundEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeyQuoteRound]; }
BOOL ReuseQuoteRoundEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseQuoteRoundEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseInputSwipeEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyInputSwipe];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
BOOL ReuseInputSwipeEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseInputSwipeEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReusePlusSwipeClearEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyPlusSwipeClearEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL ReusePlusSwipeClearEnabled(void) { REUSE_PREF_CACHED(BOOL, ReusePlusSwipeClearEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseClownEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyClownEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL ReuseClownEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseClownEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseAntiRecallEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyAntiRecallEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL ReuseAntiRecallEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseAntiRecallEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
// v74：防撤回标签字号，10～24，默认 15。
static CGFloat ReuseAntiRecallLabelFontSizeRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyAntiRecallLabelFontSize];
    if (!v) return 15;
    CGFloat f = [v floatValue];
    if (f < 10) f = 10;
    if (f > 24) f = 24;
    return f;
}
CGFloat ReuseAntiRecallLabelFontSize(void) { REUSE_PREF_CACHED(CGFloat, ReuseAntiRecallLabelFontSizeRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
// v74：防撤回标签粗细，存 0～1，映射到字重 Light(-0.4)～Black(0.62)，
// 默认存的值对应 Regular(0)。
static CGFloat ReuseAntiRecallLabelWeightRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyAntiRecallLabelWeight];
    CGFloat t = v ? [v floatValue] : 0.392f;
    if (t < 0) t = 0;
    if (t > 1) t = 1;
    return -0.4f + t * 1.02f;
}
CGFloat ReuseAntiRecallLabelWeight(void) { REUSE_PREF_CACHED(CGFloat, ReuseAntiRecallLabelWeightRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
// v74：防撤回标签颜色，预设选，默认红色，存颜色名。
NSArray<NSString *> *ReuseAntiRecallLabelColorNames(void) {
    return @[@"红色", @"橙色", @"黄色", @"绿色", @"蓝色", @"紫色", @"粉色", @"黑色", @"灰色", @"白色"];
}
static UIColor *ReuseAntiRecallLabelColorForName(NSString *name) {
    if ([name isEqualToString:@"橙色"]) return [UIColor colorWithRed:0.95 green:0.55 blue:0.10 alpha:1];
    if ([name isEqualToString:@"黄色"]) return [UIColor colorWithRed:0.90 green:0.70 blue:0.05 alpha:1];
    if ([name isEqualToString:@"绿色"]) return [UIColor colorWithRed:0.15 green:0.70 blue:0.30 alpha:1];
    if ([name isEqualToString:@"蓝色"]) return [UIColor colorWithRed:0.10 green:0.45 blue:0.95 alpha:1];
    if ([name isEqualToString:@"紫色"]) return [UIColor colorWithRed:0.55 green:0.30 blue:0.90 alpha:1];
    if ([name isEqualToString:@"粉色"]) return [UIColor colorWithRed:0.95 green:0.40 blue:0.65 alpha:1];
    if ([name isEqualToString:@"黑色"]) return [UIColor blackColor];
    if ([name isEqualToString:@"灰色"]) return [UIColor colorWithRed:0.55 green:0.55 blue:0.55 alpha:1];
    if ([name isEqualToString:@"白色"]) return [UIColor whiteColor];
    return [UIColor colorWithRed:0.90 green:0.22 blue:0.20 alpha:1];  // 默认「红色」。
}
NSString *ReuseAntiRecallLabelColorName(void) {
    NSString *name = ReusePrefCachedObject(kReuseKeyAntiRecallLabelColor);   // 0.0-8：缓存
    if (!name || ![ReuseAntiRecallLabelColorNames() containsObject:name]) return @"红色";
    return name;
}
UIColor *ReuseAntiRecallLabelColor(void) {
    return ReuseAntiRecallLabelColorForName(ReuseAntiRecallLabelColorName());
}

// v39：小丑弹窗背景透明度（磨砂透明可调），默认 0.7；
// 存的是 0.2～1.0 的浮点，0.2 最透、1.0 最不透，夹在范围内防越界。
static CGFloat ReuseClownPopupOpacityRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyClownPopupOpacity];
    if (!v) return 0.7;
    CGFloat f = [v floatValue];
    if (f < 0.2) f = 0.2;
    if (f > 1.0) f = 1.0;
    return f;
}
CGFloat ReuseClownPopupOpacity(void) { REUSE_PREF_CACHED(CGFloat, ReuseClownPopupOpacityRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效

// v47：长按菜单背景深浅——浅色模式和深色模式分开调，
// 其实是盖在磨砂上的一层黑色，越不透明菜单越暗（白字越清楚）。
// 浅色默认 0.5，深色默认 0.2，范围 0～0.9。
static CGFloat ReuseMenuBgLightAlphaRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyMenuBgLightAlpha];
    if (!v) return 0.5;
    CGFloat f = [v floatValue];
    if (f < 0) f = 0;
    if (f > 0.9) f = 0.9;
    return f;
}
CGFloat ReuseMenuBgLightAlpha(void) { REUSE_PREF_CACHED(CGFloat, ReuseMenuBgLightAlphaRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static CGFloat ReuseMenuBgDarkAlphaRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyMenuBgDarkAlpha];
    if (!v) return 0.2;
    CGFloat f = [v floatValue];
    if (f < 0) f = 0;
    if (f > 0.9) f = 0.9;
    return f;
}
CGFloat ReuseMenuBgDarkAlpha(void) { REUSE_PREF_CACHED(CGFloat, ReuseMenuBgDarkAlphaRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
// v48：长按菜单背景颜色——用户自己选，不再是死板的黑色。
// 存在 NSUserDefaults，key 是 WeChatReuseMenuBgColor，存颜色名。
NSArray<NSString *> *ReuseMenuBgColorNames(void) {
    return @[@"黑色", @"石墨", @"深蓝", @"深绿", @"深紫", @"酒红", @"白色", @"浅灰", @"天蓝", @"薄荷", @"粉色", @"橙色"];
}
static UIColor *ReuseMenuBgColorForName(NSString *name) {
    if ([name isEqualToString:@"石墨"]) return [UIColor colorWithRed:0.17 green:0.17 blue:0.18 alpha:1];
    if ([name isEqualToString:@"深蓝"]) return [UIColor colorWithRed:0.11 green:0.18 blue:0.29 alpha:1];
    if ([name isEqualToString:@"深绿"]) return [UIColor colorWithRed:0.12 green:0.23 blue:0.18 alpha:1];
    if ([name isEqualToString:@"深紫"]) return [UIColor colorWithRed:0.18 green:0.12 blue:0.24 alpha:1];
    if ([name isEqualToString:@"酒红"]) return [UIColor colorWithRed:0.24 green:0.12 blue:0.14 alpha:1];
    if ([name isEqualToString:@"白色"]) return [UIColor whiteColor];
    if ([name isEqualToString:@"浅灰"]) return [UIColor colorWithRed:0.82 green:0.82 blue:0.84 alpha:1];
    if ([name isEqualToString:@"天蓝"]) return [UIColor colorWithRed:0.66 green:0.85 blue:0.92 alpha:1];
    if ([name isEqualToString:@"薄荷"]) return [UIColor colorWithRed:0.66 green:0.90 blue:0.81 alpha:1];
    if ([name isEqualToString:@"粉色"]) return [UIColor colorWithRed:1.0 green:0.83 blue:0.88 alpha:1];
    if ([name isEqualToString:@"橙色"]) return [UIColor colorWithRed:1.0 green:0.83 blue:0.66 alpha:1];
    return [UIColor blackColor];  // 默认「黑色」，name 为空或不认得也回黑色。
}
NSString *ReuseMenuBgColorName(void) {
    NSString *name = ReusePrefCachedObject(kReuseKeyMenuBgColor);   // 0.0-8：缓存
    if (!name || ![ReuseMenuBgColorNames() containsObject:name]) return @"黑色";
    return name;
}
UIColor *ReuseMenuBgColor(void) {
    return ReuseMenuBgColorForName(ReuseMenuBgColorName());
}

// v45：长按菜单圆角（0～24，默认 12），设置页「菜单」组里滑杆调。
static CGFloat ReuseMenuCornerRadiusRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyMenuCornerRadius];
    if (!v) return 12;
    CGFloat r = [v floatValue];
    if (r < 0) r = 0;
    if (r > 40) r = 40;
    return r;
}
CGFloat ReuseMenuCornerRadius(void) { REUSE_PREF_CACHED(CGFloat, ReuseMenuCornerRadiusRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效

// v35：平滑光标开关，默认开（没存过就当开，跟其他开关同一路）。
static BOOL ReuseSmoothCursorEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeySmoothCursorEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL ReuseSmoothCursorEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseSmoothCursorEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
// v48：光标可调参数——放进设置页「输入体验」组，用户自己拖滑杆试效果。
// 轮询间隔（0.02～0.2 秒，默认 0.05）：越短光标跟得越快，太短了反而顿。
// 滑动时长（0.05～0.5 秒，默认 0.15）：越短越跟手，越长越丝滑。
// 光标宽度（1～4pt，默认 2）：越粗越显眼。
// 闪烁间隔（0.3～1.0 秒，默认 0.53）：一次亮暗循环的时间。
static CGFloat ReuseCursorPollIntervalRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyCursorPollInterval];
    if (!v) return 0.05;
    CGFloat f = [v floatValue];
    if (f < 0.02) f = 0.02;
    if (f > 0.2) f = 0.2;
    return f;
}
CGFloat ReuseCursorPollInterval(void) { REUSE_PREF_CACHED(CGFloat, ReuseCursorPollIntervalRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static CGFloat ReuseCursorAnimDurationRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyCursorAnimDuration];
    if (!v) return 0.15;
    CGFloat f = [v floatValue];
    if (f < 0.05) f = 0.05;
    if (f > 0.5) f = 0.5;
    return f;
}
CGFloat ReuseCursorAnimDuration(void) { REUSE_PREF_CACHED(CGFloat, ReuseCursorAnimDurationRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static CGFloat ReuseCursorWidthRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyCursorWidth];
    if (!v) return 2.0;
    CGFloat f = [v floatValue];
    if (f < 1) f = 1;
    if (f > 4) f = 4;
    return f;
}
CGFloat ReuseCursorWidth(void) { REUSE_PREF_CACHED(CGFloat, ReuseCursorWidthRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static CGFloat ReuseCursorBlinkIntervalRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyCursorBlinkInterval];
    if (!v) return 0.53;
    CGFloat f = [v floatValue];
    if (f < 0.3) f = 0.3;
    if (f > 1.0) f = 1.0;
    return f;
}
CGFloat ReuseCursorBlinkInterval(void) { REUSE_PREF_CACHED(CGFloat, ReuseCursorBlinkIntervalRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效

// v51：主页置顶折叠——几个置顶就触发折叠，默认 7（微信原版），范围 1～20。
static long long ReuseFoldTopCountRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyFoldTopCount];
    if (!v) return 7;
    long long n = [v longLongValue];
    if (n < 1) n = 1;
    if (n > 20) n = 20;
    return n;
}
// v51：置顶折叠阈值、表情包圆角、输入框圆角。
long long ReuseFoldTopCount(void) { REUSE_PREF_CACHED(long long, ReuseFoldTopCountRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效

// v51：表情包圆角，默认 8，范围 0～30（大部分表情包是透明底 PNG，
// 圆角只在方形表情包上看得出来，这是正常的）。
static CGFloat ReuseEmoticonCornerRadiusRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyEmoticonCornerRadius];
    if (!v) return 8;
    CGFloat r = [v floatValue];
    if (r < 0) r = 0;
    if (r > 30) r = 30;
    return r;
}
CGFloat ReuseEmoticonCornerRadius(void) { REUSE_PREF_CACHED(CGFloat, ReuseEmoticonCornerRadiusRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效

// v51：底部输入框圆角，默认 10，范围 0～30。
static CGFloat ReuseInputBoxCornerRadiusRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyInputBoxCornerRadius];
    if (!v) return 10;
    CGFloat r = [v floatValue];
    if (r < 0) r = 0;
    if (r > 30) r = 30;
    return r;
}
CGFloat ReuseInputBoxCornerRadius(void) { REUSE_PREF_CACHED(CGFloat, ReuseInputBoxCornerRadiusRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseMsgSortEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyMsgSortEnabled];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
BOOL ReuseMsgSortEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseMsgSortEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseHideScreenshotForwardEnabledRead(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeyHideScreenshotForward];
}
BOOL ReuseHideScreenshotForwardEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseHideScreenshotForwardEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseHideGroupOrigNameEnabledRead(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeyHideGroupOrigName];
}
BOOL ReuseHideGroupOrigNameEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseHideGroupOrigNameEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseRoundAvatarEnabledRead(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeyRoundAvatar];
}
BOOL ReuseRoundAvatarEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseRoundAvatarEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static CGFloat ReuseAvatarCornerRadiusRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyAvatarCornerRadius];
    CGFloat r = v ? [v floatValue] : 8.0;
    return MIN(MAX(r, 0), 20);
}
CGFloat ReuseAvatarCornerRadius(void) { REUSE_PREF_CACHED(CGFloat, ReuseAvatarCornerRadiusRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseQuoteLocateEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyQuoteLocate];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
BOOL ReuseQuoteLocateEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseQuoteLocateEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static BOOL ReuseChatSearchButtonEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyChatSearchButton];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
BOOL ReuseChatSearchButtonEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseChatSearchButtonEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
