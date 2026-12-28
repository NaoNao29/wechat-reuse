// WCGlow · Prefs
// 开关 / 滑杆读取函数和缓存（WCG_PREF_CACHED、gWCGPrefGen、WCGSetPref、WCGPrefsSetup）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static UIColor *WCGMenuBgColorForName(NSString *name);

// ================= 0.0-8：开关 / 滑杆缓存 =================
// 热路径（每次消息 cell / 表格 / 标签布局）都在读开关，以前每次都问 NSUserDefaults。现在每个读取函数把值存在自己的静态变量里，
// 全局代号 gWCGPrefGen 变了才重读一次。代号在两种时候变：插件自己写偏好（全部走 WCGSetPref）、
// 以及 NSUserDefaultsDidChangeNotification（兜底：别处改了偏好也能马上生效）。读取函数里的默认值、取值范围一行没改。
int64_t gWCGPrefGen = 1;
static void WCGPrefsInvalidate(void) { __atomic_add_fetch(&gWCGPrefGen, 1, __ATOMIC_ACQ_REL); }
// 对象型偏好（颜色名等字符串）：同一个代号下按键缓存（加锁，线程安全）
id WCGPrefCachedObject(NSString *key) {
    static os_unfair_lock lk = OS_UNFAIR_LOCK_INIT;
    static NSMutableDictionary *cache = nil;
    static int64_t gen = 0;
    if (!key) return nil;
    int64_t cur = __atomic_load_n(&gWCGPrefGen, __ATOMIC_ACQUIRE);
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
void WCGSetPref(NSString *key, id value) {
    if (!key) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (value) [ud setObject:value forKey:key]; else [ud removeObjectForKey:key];
    WCGPrefsInvalidate();
    if ([key isEqualToString:kWCGKeyNewMsgPillGlass] || [key isEqualToString:kWCGKeyNoSeparator] || [key isEqualToString:kWCGKeyLeaveMonitor] || [key isEqualToString:kWCGKeyHideAIEmoji] || [key isEqualToString:kWCGKeyNoScreenshotAI] || [key isEqualToString:kWCGKeyChatGlass] || [key isEqualToString:kWCGKeyToastGlass]) WCGLazyHooksCheck();   // 0.1-4b：提示液态玻璃   // 0.1-2b：tab 悬浮玻璃   // 0.1-0：隐藏 AI找表情 也按需装   // 0.0-9：退群监控也按需装   // 0.0-8 B6：开关刚打开就装钩子
}
// 0.0-8 B6：按需装的钩子（胶囊玻璃、移除分割线）：开关开着才装，各自只装一次（启动时 %ctor 调一次，WCGSetPref 写这两个键时再调）
void WCGLazyHooksCheck(void) {
    if (WCGNewMsgPillGlassEnabled()) WCGPillHooksInstall();
    if (WCGNoSeparatorEnabled()) WCGSepHooksInstall();
    if (WCGLeaveMonitorEnabled()) WCGLeaveHooksInstall();   // 0.0-9
    if (WCGHideAIEmojiEnabled()) WCGEmojiAIHooksInstallLearned();   // 0.1-0：上次认到的表情搜索页类
    if (WCGNoScreenshotAIEnabled()) WCGShotAIInstall();   // 0.1-0：截图通知 + 认到的「AI处理」浮窗类
    WCGRichColorInstallIfNeeded();   // 0.1-2g：设过气泡文字 / 退群提示颜色才装（RichTextView 排版入口 + CoreText）
    if (WCGChatGlassEnabled()) WCGChatGlassInstall();   // 0.1-0：聊天页液态玻璃的聊天页钩子
    if (WCGSysTimeMode() == 2) WCGSysTimeHooksInstall();   // 0.1-2q：系统时间「移除」= ChatTimeViewModel measure: / rowHeight
    if (WCGToastGlassEnabled()) WCGToastGlassRefresh();   // 0.1-4b：tag 85 提示液态玻璃（UIView -didMoveToWindow，开着才装）
}
void WCGPrefsSetup(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:NSUserDefaultsDidChangeNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) { WCGPrefsInvalidate(); }];
    });
}

static BOOL WCGNewMsgPillGlassEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyNewMsgPillGlass]; }
BOOL WCGNewMsgPillGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGNewMsgPillGlassEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效   // 新消息提示玻璃（tag 55）
static BOOL WCGEdgeBackNativeEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyEdgeBackNative]; }
BOOL WCGEdgeBackNativeEnabled(void) { WCG_PREF_CACHED(BOOL, WCGEdgeBackNativeEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效    // 边缘返回用系统过渡（tag 56）

// ---------- 真功能：往 MMMenuContentView 里加「复用」（兜底） ----------
// v3 诊断结论：长按菜单是 MMMenuWindow -> MMMenuContentView -> MMMenuItemView，
// 内容由 MMMenuItemData.itemRows（行数组）驱动，updateWithData:animated: 是渲染入口。
// v10 起主插入点改到 operationMenuItems，这里只保留兜底：万一菜单不是从
// operationMenuItems 来的，渲染前仍能追加一个「复用」（已做去重检查）。
// 开关：NSUserDefaults 的 WCGlowEnabled，默认开；设置页入口见上面 v10。

static BOOL WCGSwitchEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL WCGSwitchEnabled(void) { WCG_PREF_CACHED(BOOL, WCGSwitchEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效

// v21 起的开关；0.0-7 起全部默认关（没存过就当关）。
static BOOL WCGPlusLongPressEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyPlusLongPressEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL WCGPlusLongPressEnabled(void) { WCG_PREF_CACHED(BOOL, WCGPlusLongPressEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
BOOL WCGTwoFingerPanelEnabled(void) { WCG_PREF_CACHED(BOOL, [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyTwoFingerPanel]); }   // 0.1-2k：tag 67，默认关
// 0.0-7：右边缘左滑返回、移除分割线，默认关
static BOOL WCGEdgeBackEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyEdgeBack]; }
BOOL WCGEdgeBackEnabled(void) { WCG_PREF_CACHED(BOOL, WCGEdgeBackEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGNoSeparatorEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyNoSeparator]; }
BOOL WCGNoSeparatorEnabled(void) { WCG_PREF_CACHED(BOOL, WCGNoSeparatorEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
// r4：引用块灰底圆角（值跟随「气泡圆角」），默认关
static BOOL WCGQuoteRoundEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyQuoteRound]; }
BOOL WCGQuoteRoundEnabled(void) { WCG_PREF_CACHED(BOOL, WCGQuoteRoundEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGInputSwipeEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyInputSwipe];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
BOOL WCGInputSwipeEnabled(void) { WCG_PREF_CACHED(BOOL, WCGInputSwipeEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGPlusSwipeClearEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyPlusSwipeClearEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL WCGPlusSwipeClearEnabled(void) { WCG_PREF_CACHED(BOOL, WCGPlusSwipeClearEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGClownEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyClownEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL WCGClownEnabled(void) { WCG_PREF_CACHED(BOOL, WCGClownEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGAntiRecallEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyAntiRecallEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL WCGAntiRecallEnabled(void) { WCG_PREF_CACHED(BOOL, WCGAntiRecallEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
// v74：防撤回标签字号，10～24，默认 15。
static CGFloat WCGAntiRecallLabelFontSizeRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyAntiRecallLabelFontSize];
    if (!v) return 15;
    CGFloat f = [v floatValue];
    if (f < 10) f = 10;
    if (f > 24) f = 24;
    return f;
}
CGFloat WCGAntiRecallLabelFontSize(void) { WCG_PREF_CACHED(CGFloat, WCGAntiRecallLabelFontSizeRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
// v74：防撤回标签粗细，存 0～1，映射到字重 Light(-0.4)～Black(0.62)，
// 默认存的值对应 Regular(0)。
static CGFloat WCGAntiRecallLabelWeightRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyAntiRecallLabelWeight];
    CGFloat t = v ? [v floatValue] : 0.392f;
    if (t < 0) t = 0;
    if (t > 1) t = 1;
    return -0.4f + t * 1.02f;
}
CGFloat WCGAntiRecallLabelWeight(void) { WCG_PREF_CACHED(CGFloat, WCGAntiRecallLabelWeightRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
// v74：防撤回标签颜色，预设选，默认红色，存颜色名。
NSArray<NSString *> *WCGAntiRecallLabelColorNames(void) {
    return @[@"红色", @"橙色", @"黄色", @"绿色", @"蓝色", @"紫色", @"粉色", @"黑色", @"灰色", @"白色"];
}
static UIColor *WCGAntiRecallLabelColorForName(NSString *name) {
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
NSString *WCGAntiRecallLabelColorName(void) {
    NSString *name = WCGPrefCachedObject(kWCGKeyAntiRecallLabelColor);   // 0.0-8：缓存
    if (!name || ![WCGAntiRecallLabelColorNames() containsObject:name]) return @"红色";
    return name;
}
UIColor *WCGAntiRecallLabelColor(void) {
    return WCGAntiRecallLabelColorForName(WCGAntiRecallLabelColorName());
}

// v39：小丑弹窗背景透明度（磨砂透明可调），默认 0.7；
// 存的是 0.2～1.0 的浮点，0.2 最透、1.0 最不透，夹在范围内防越界。
static CGFloat WCGClownPopupOpacityRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyClownPopupOpacity];
    if (!v) return 0.7;
    CGFloat f = [v floatValue];
    if (f < 0.2) f = 0.2;
    if (f > 1.0) f = 1.0;
    return f;
}
CGFloat WCGClownPopupOpacity(void) { WCG_PREF_CACHED(CGFloat, WCGClownPopupOpacityRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效

// v47：长按菜单背景深浅——浅色模式和深色模式分开调，
// 其实是盖在磨砂上的一层黑色，越不透明菜单越暗（白字越清楚）。
// 浅色默认 0.5，深色默认 0.2，范围 0～0.9。
static CGFloat WCGMenuBgLightAlphaRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyMenuBgLightAlpha];
    if (!v) return 0.5;
    CGFloat f = [v floatValue];
    if (f < 0) f = 0;
    if (f > 0.9) f = 0.9;
    return f;
}
CGFloat WCGMenuBgLightAlpha(void) { WCG_PREF_CACHED(CGFloat, WCGMenuBgLightAlphaRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static CGFloat WCGMenuBgDarkAlphaRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyMenuBgDarkAlpha];
    if (!v) return 0.2;
    CGFloat f = [v floatValue];
    if (f < 0) f = 0;
    if (f > 0.9) f = 0.9;
    return f;
}
CGFloat WCGMenuBgDarkAlpha(void) { WCG_PREF_CACHED(CGFloat, WCGMenuBgDarkAlphaRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
// v48：长按菜单背景颜色——用户自己选，不再是死板的黑色。
// 存在 NSUserDefaults，key 是 WCGlowMenuBgColor，存颜色名。
NSArray<NSString *> *WCGMenuBgColorNames(void) {
    return @[@"黑色", @"石墨", @"深蓝", @"深绿", @"深紫", @"酒红", @"白色", @"浅灰", @"天蓝", @"薄荷", @"粉色", @"橙色"];
}
static UIColor *WCGMenuBgColorForName(NSString *name) {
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
NSString *WCGMenuBgColorName(void) {
    NSString *name = WCGPrefCachedObject(kWCGKeyMenuBgColor);   // 0.0-8：缓存
    if (!name || ![WCGMenuBgColorNames() containsObject:name]) return @"黑色";
    return name;
}
UIColor *WCGMenuBgColor(void) {
    return WCGMenuBgColorForName(WCGMenuBgColorName());
}

// v45：长按菜单圆角（0～24，默认 12），设置页「菜单」组里滑杆调。
static CGFloat WCGMenuCornerRadiusRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyMenuCornerRadius];
    if (!v) return 12;
    CGFloat r = [v floatValue];
    if (r < 0) r = 0;
    if (r > 40) r = 40;
    return r;
}
CGFloat WCGMenuCornerRadius(void) { WCG_PREF_CACHED(CGFloat, WCGMenuCornerRadiusRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效

// v35：平滑光标开关，默认开（没存过就当开，跟其他开关同一路）。
static BOOL WCGSmoothCursorEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeySmoothCursorEnabled];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
BOOL WCGSmoothCursorEnabled(void) { WCG_PREF_CACHED(BOOL, WCGSmoothCursorEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
// v48：光标可调参数——放进设置页「输入体验」组，用户自己拖滑杆试效果。
// 轮询间隔（0.02～0.2 秒，默认 0.05）：越短光标跟得越快，太短了反而顿。
// 滑动时长（0.05～0.5 秒，默认 0.15）：越短越跟手，越长越丝滑。
// 光标宽度（1～4pt，默认 2）：越粗越显眼。
// 闪烁间隔（0.3～1.0 秒，默认 0.53）：一次亮暗循环的时间。
static CGFloat WCGCursorPollIntervalRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyCursorPollInterval];
    if (!v) return 0.05;
    CGFloat f = [v floatValue];
    if (f < 0.02) f = 0.02;
    if (f > 0.2) f = 0.2;
    return f;
}
CGFloat WCGCursorPollInterval(void) { WCG_PREF_CACHED(CGFloat, WCGCursorPollIntervalRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static CGFloat WCGCursorAnimDurationRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyCursorAnimDuration];
    if (!v) return 0.15;
    CGFloat f = [v floatValue];
    if (f < 0.05) f = 0.05;
    if (f > 0.5) f = 0.5;
    return f;
}
CGFloat WCGCursorAnimDuration(void) { WCG_PREF_CACHED(CGFloat, WCGCursorAnimDurationRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static CGFloat WCGCursorWidthRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyCursorWidth];
    if (!v) return 2.0;
    CGFloat f = [v floatValue];
    if (f < 1) f = 1;
    if (f > 4) f = 4;
    return f;
}
CGFloat WCGCursorWidth(void) { WCG_PREF_CACHED(CGFloat, WCGCursorWidthRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static CGFloat WCGCursorBlinkIntervalRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyCursorBlinkInterval];
    if (!v) return 0.53;
    CGFloat f = [v floatValue];
    if (f < 0.3) f = 0.3;
    if (f > 1.0) f = 1.0;
    return f;
}
CGFloat WCGCursorBlinkInterval(void) { WCG_PREF_CACHED(CGFloat, WCGCursorBlinkIntervalRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效

// v51：主页置顶折叠——几个置顶就触发折叠，默认 7（微信原版），范围 1～20。
static long long WCGFoldTopCountRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyFoldTopCount];
    if (!v) return 7;
    long long n = [v longLongValue];
    if (n < 1) n = 1;
    if (n > 20) n = 20;
    return n;
}
// v51：置顶折叠阈值、表情包圆角、输入框圆角。
long long WCGFoldTopCount(void) { WCG_PREF_CACHED(long long, WCGFoldTopCountRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效

// v51：表情包圆角，默认 8，范围 0～30（大部分表情包是透明底 PNG，
// 圆角只在方形表情包上看得出来，这是正常的）。
static CGFloat WCGEmoticonCornerRadiusRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyEmoticonCornerRadius];
    if (!v) return 8;
    CGFloat r = [v floatValue];
    if (r < 0) r = 0;
    if (r > 30) r = 30;
    return r;
}
CGFloat WCGEmoticonCornerRadius(void) { WCG_PREF_CACHED(CGFloat, WCGEmoticonCornerRadiusRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效

// v51：底部输入框圆角，默认 10，范围 0～30。
static CGFloat WCGInputBoxCornerRadiusRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyInputBoxCornerRadius];
    if (!v) return 10;
    CGFloat r = [v floatValue];
    if (r < 0) r = 0;
    if (r > 30) r = 30;
    return r;
}
CGFloat WCGInputBoxCornerRadius(void) { WCG_PREF_CACHED(CGFloat, WCGInputBoxCornerRadiusRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGMsgSortEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyMsgSortEnabled];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
BOOL WCGMsgSortEnabled(void) { WCG_PREF_CACHED(BOOL, WCGMsgSortEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGHideScreenshotForwardEnabledRead(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyHideScreenshotForward];
}
BOOL WCGHideScreenshotForwardEnabled(void) { WCG_PREF_CACHED(BOOL, WCGHideScreenshotForwardEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGHideGroupOrigNameEnabledRead(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyHideGroupOrigName];
}
BOOL WCGHideGroupOrigNameEnabled(void) { WCG_PREF_CACHED(BOOL, WCGHideGroupOrigNameEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGRoundAvatarEnabledRead(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyRoundAvatar];
}
BOOL WCGRoundAvatarEnabled(void) { WCG_PREF_CACHED(BOOL, WCGRoundAvatarEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static CGFloat WCGAvatarCornerRadiusRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyAvatarCornerRadius];
    CGFloat r = v ? [v floatValue] : 8.0;
    return MIN(MAX(r, 0), 20);
}
CGFloat WCGAvatarCornerRadius(void) { WCG_PREF_CACHED(CGFloat, WCGAvatarCornerRadiusRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGQuoteLocateEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyQuoteLocate];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
BOOL WCGQuoteLocateEnabled(void) { WCG_PREF_CACHED(BOOL, WCGQuoteLocateEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static BOOL WCGChatSearchButtonEnabledRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyChatSearchButton];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
BOOL WCGChatSearchButtonEnabled(void) { WCG_PREF_CACHED(BOOL, WCGChatSearchButtonEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效

// 0.0-9：长按表情按钮打开表情搜索（tag 58），默认关
static BOOL WCGEmojiLongPressSearchEnabledRead(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyEmojiLongPressSearch];
}
BOOL WCGEmojiLongPressSearchEnabled(void) { WCG_PREF_CACHED(BOOL, WCGEmojiLongPressSearchEnabledRead()); }
static BOOL WCGEmojiSwipeNewlineEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyEmojiSwipeNewline]; }
BOOL WCGEmojiSwipeNewlineEnabled(void) { WCG_PREF_CACHED(BOOL, WCGEmojiSwipeNewlineEnabledRead()); }   // 0.1-2s：tag 73，默认关

// 0.0-9：聊天里图片 / 视频缩略图圆角，默认 0（不动），范围 0～30
static CGFloat WCGMediaCornerRadiusRead(void) {
    CGFloat r = [[NSUserDefaults standardUserDefaults] floatForKey:kWCGKeyMediaCornerRadius];
    return MIN(MAX(r, 0), 30);
}
CGFloat WCGMediaCornerRadius(void) { WCG_PREF_CACHED(CGFloat, WCGMediaCornerRadiusRead()); }

// ---------- 0.0-9：改名 WCGlow 后的一次性偏好迁移 ----------
// 偏好键从 WeChatReuse* 改成 WCGlow*（后缀一个没改）。%ctor 里最先调：没迁移过时，每个键「新键没有、旧键有」就把旧值抄过去，
// 最后写 WCGlowMigrated 标记。旧键原样留着不删（回退到旧版本设置还在）。已移除的退群监控三个旧键不迁移。
// 返回抄过去的个数（-1 = 以前迁移过）。
NSInteger WCGMigrateLegacyPrefs(void) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud boolForKey:kWCGKeyMigrated]) return -1;
    NSArray<NSString *> *keys = @[
        kWCGKeyAntiRecallEnabled, kWCGKeyAntiRecallIDs, kWCGKeyAntiRecallLabelColor, kWCGKeyAntiRecallLabelFontSize,
        kWCGKeyAntiRecallLabelWeight, kWCGKeyAvatarCornerRadius, kWCGKeyBubbleColorOther, kWCGKeyBubbleColorOtherDark,
        kWCGKeyBubbleColorSelf, kWCGKeyBubbleColorSelfDark, kWCGKeyBubbleCornerRadius, kWCGKeyChatSearchButton,
        kWCGKeyClownEnabled, kWCGKeyClownPopupOpacity, kWCGKeyCursorAnimDuration, kWCGKeyCursorBlinkInterval,
        kWCGKeyCursorPollInterval, kWCGKeyCursorWidth, kWCGKeyEdgeBack, kWCGKeyEdgeBackNative,
        kWCGKeyEmoticonCornerRadius, kWCGKeyEnabled, kWCGKeyFeatureDiag, kWCGKeyFoldTopCount,
        kWCGKeyHiddenMenuTitles, kWCGKeyHideGroupOrigName, kWCGKeyHideScreenshotForward, kWCGKeyInputBoxCornerRadius,
        kWCGKeyInputSwipe, kWCGKeyMenuBgColor, kWCGKeyMenuBgDarkAlpha, kWCGKeyMenuBgLightAlpha,
        kWCGKeyMenuCornerRadius, kWCGKeyMsgSortEnabled, kWCGKeyNewMsgPillGlass, kWCGKeyNoSeparator,
        kWCGKeyPlusLongPressEnabled, kWCGKeyPlusSwipeClearEnabled, kWCGKeyQuoteLocate, kWCGKeyQuoteRound,
        kWCGKeyRoundAvatar, kWCGKeyRoundBubbleEnabled, kWCGKeySearchLocateEmbed, kWCGKeySearchNoteNative,
        kWCGKeySearchPanel, kWCGKeySearchPanelAnim, kWCGKeySearchPanelRadius, kWCGKeySearchPanelSwipeBack,
        kWCGKeySmoothCursorEnabled, kWCGKeySortDiag, kWCGKeySortOrig, kWCGKeySwipeLeftAction,
        kWCGKeySwipeRightAction, kWCGKeyVerboseDiag, kWCGKeyMediaCornerRadius, kWCGKeyEmojiLongPressSearch
    ];
    NSInteger n = 0;
    for (NSString *k in keys) {
        if (![k hasPrefix:@"WCGlow"]) continue;
        NSString *old = [@"WeChatReuse" stringByAppendingString:[k substringFromIndex:6]];
        if ([ud objectForKey:k]) continue;
        id v = [ud objectForKey:old];
        if (v) { [ud setObject:v forKey:k]; n++; }
    }
    [ud setBool:YES forKey:kWCGKeyMigrated];
    WCGPrefsInvalidate();
    return n;
}
