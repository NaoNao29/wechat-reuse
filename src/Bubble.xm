// WCGlow · Bubble
// 圆角气泡 + 气泡颜色
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。
// 0.1-2b：新开关 tag 63「气泡液态玻璃」（WCGBubbleGlassEnabled / WCGBubbleGlassPlace），挂在同一个 WCGBubbleApplyEx 里，玻璃优先于圆角色块。

#import "WCG.h"
#import <substrate.h>
#import <dlfcn.h>

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static void WCGBubbleApplyEx(UIView *cell, BOOL propagate);

// ---------- 0.0-1：圆角气泡 + 气泡颜色 ----------
// 文字消息的气泡是 getBgImageView 里一张带小尖角的拉伸图。做法：
// 不换微信的图，在图层上面盖一块同色圆角矩形（去掉尖角那一侧约 5.5pt），
// 再用同样的圆角矩形做 mask，把尖角裁掉。文字、点按、长按都不受影响。
// 颜色：默认取原气泡图中心的颜色（深浅模式、按下变暗都跟着微信），
// 也可以选预设或自定义颜色。
static const CGFloat kWCGBubbleTail = 5.5;
static BOOL WCGRoundBubbleEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyRoundBubbleEnabled]; }
BOOL WCGRoundBubbleEnabled(void) { WCG_PREF_CACHED(BOOL, WCGRoundBubbleEnabledRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
static CGFloat WCGBubbleCornerRadiusRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyBubbleCornerRadius];
    CGFloat r = v ? [v floatValue] : 12.0;
    return MIN(MAX(r, 0), 20);
}
CGFloat WCGBubbleCornerRadius(void) { WCG_PREF_CACHED(CGFloat, WCGBubbleCornerRadiusRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
// 0.1-2b：气泡液态玻璃（tag 63，默认关）
static BOOL WCGBubbleGlassEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyBubbleGlass]; }
BOOL WCGBubbleGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGBubbleGlassEnabledRead()); }
// 0.1-2d 第 4 项：「我的气泡玻璃浓度」滑杆删掉（用户不要），我的气泡染色回到 0.1-2b 的 0.35 / 深色 0.42；%ctor 清掉存过的 WCGlowBubbleGlassAlpha。
// 气泡文字颜色（玻璃模式，我的和对方的都管）：浅色 / 深色各一个键，空 = 自动，否则 "#RRGGBB"。
static UIColor *WCGBubbleTextCustomRead(BOOL dark) {
    NSString *h = [[NSUserDefaults standardUserDefaults] stringForKey:dark ? kWCGKeyBubbleTextColorDark : kWCGKeyBubbleTextColorLight];
    return h.length ? WCGColorFromHex(h, YES) : nil;
}
static UIColor *WCGBubbleTextCustomLight(void) { WCG_PREF_CACHED(UIColor *, WCGBubbleTextCustomRead(NO)); }
static UIColor *WCGBubbleTextCustomDark(void) { WCG_PREF_CACHED(UIColor *, WCGBubbleTextCustomRead(YES)); }
// 0.0-2：颜色分浅色/深色两套。浅色：默认（跟随微信）/预设/自定义；
// 深色：自动（浅色选了预设就用它的深色版，自定义就自动压暗，默认就跟随微信）
// /深色预设/自定义。存法：预设名，或 "#RRGGBB"。
NSArray<NSString *> *WCGBubbleColorNames(void) {
    return @[@"默认", @"微信绿", @"浅蓝", @"天蓝", @"淡紫", @"樱粉", @"奶黄", @"薄荷", @"浅灰", @"纯白"];
}
NSArray<NSString *> *WCGBubbleDarkColorNames(void) {
    return @[@"自动", @"墨绿", @"深蓝", @"海蓝", @"暗紫", @"酒红", @"暗金", @"深青", @"深灰", @"纯黑"];
}
static NSDictionary *WCGBubblePresetHex(void) {
    return @{@"微信绿": @"#95EC69", @"浅蓝": @"#CDE6FF", @"天蓝": @"#7CC8F8", @"淡紫": @"#DCCFFF",
             @"樱粉": @"#FFD1E0", @"奶黄": @"#FFF1B8", @"薄荷": @"#C2F0DA", @"浅灰": @"#E9E9EB", @"纯白": @"#FFFFFF",
             @"墨绿": @"#3EB575", @"深蓝": @"#2F4F7A", @"海蓝": @"#1F6E9C", @"暗紫": @"#4B3F78",
             @"酒红": @"#7A3E55", @"暗金": @"#6B5A2A", @"深青": @"#2F6B55", @"深灰": @"#3A3A3C", @"纯黑": @"#1C1C1E"};
}
// 浅色预设对应的深色版（深色选「自动」时用）。
static NSDictionary *WCGBubbleAutoDarkHex(void) {
    return @{@"微信绿": @"#3EB575", @"浅蓝": @"#2F4F7A", @"天蓝": @"#1F6E9C", @"淡紫": @"#4B3F78",
             @"樱粉": @"#7A3E55", @"奶黄": @"#6B5A2A", @"薄荷": @"#2F6B55", @"浅灰": @"#3A3A3C", @"纯白": @"#2C2C2E"};
}
NSString *WCGBubbleColorKey(BOOL isSelf, BOOL dark) {
    // 0.0-8：同样的四个键名（WCGlowBubbleColor + Self/Other + Dark/空），不再每次拼字符串
    return isSelf ? (dark ? kWCGKeyBubbleColorSelfDark : kWCGKeyBubbleColorSelf) : (dark ? kWCGKeyBubbleColorOtherDark : kWCGKeyBubbleColorOther);
}
static NSString *WCGBubbleColorRaw(BOOL isSelf, BOOL dark) {
    id o = WCGPrefCachedObject(WCGBubbleColorKey(isSelf, dark));   // 0.0-8：缓存（每次 cell 布局都读）
    NSString *v = [o isKindOfClass:[NSString class]] ? (NSString *)o : ([o isKindOfClass:[NSNumber class]] ? [(NSNumber *)o stringValue] : nil);
    return v.length ? v : (dark ? @"自动" : @"默认");
}
NSString *WCGBubbleColorName(BOOL isSelf, BOOL dark) {
    NSString *v = WCGBubbleColorRaw(isSelf, dark);
    return [v hasPrefix:@"#"] ? @"自定义" : v;
}
static UIColor *WCGBubbleRawToColor(NSString *v) {
    if ([v hasPrefix:@"#"]) return WCGColorFromHex(v, YES);
    NSString *hex = WCGBubblePresetHex()[v];
    return hex ? WCGColorFromHex(hex, YES) : nil;
}
// 自定义颜色的深色版：亮度压到约 45%，饱和度略降。
static UIColor *WCGBubbleDimmed(UIColor *c) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    if (![c getHue:&h saturation:&s brightness:&b alpha:&a]) return c;
    return [UIColor colorWithHue:h saturation:s * 0.85 brightness:b * 0.45 alpha:1];
}
// 浅色/深色各自最终用的颜色；nil = 跟随微信原气泡色。
UIColor *WCGBubbleCustomColor(BOOL isSelf, BOOL dark) {
    NSString *light = WCGBubbleColorRaw(isSelf, NO);
    if (!dark) return WCGBubbleRawToColor(light);
    NSString *d = WCGBubbleColorRaw(isSelf, YES);
    if (![d isEqualToString:@"自动"]) return WCGBubbleRawToColor(d);
    if ([light hasPrefix:@"#"]) { UIColor *c = WCGColorFromHex(light, YES); return c ? WCGBubbleDimmed(c) : nil; }
    NSString *hex = WCGBubbleAutoDarkHex()[light];
    return hex ? WCGColorFromHex(hex, YES) : nil;
}
// 取拉伸图正中一个像素的颜色，按图片对象缓存（同一张图只取一次）。
static UIColor *WCGImageCenterColor(UIImage *img) {
    if (!img) return nil;
    static NSMapTable *cache = nil;
    if (!cache) cache = [NSMapTable weakToStrongObjectsMapTable];
    UIColor *hit = [cache objectForKey:img];
    if (hit) return hit;
    unsigned char px[4] = {0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, 1, 1, 8, 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;
    UIGraphicsPushContext(ctx);
    CGContextTranslateCTM(ctx, 0, 1);
    CGContextScaleCTM(ctx, 1, -1);
    [img drawAtPoint:CGPointMake(-floor(img.size.width / 2.0), -floor(img.size.height / 2.0))];
    UIGraphicsPopContext();
    CGContextRelease(ctx);
    if (px[3] < 200) return nil;   // 中心不是实色，说明不是普通气泡图，不取
    UIColor *c = [UIColor colorWithRed:px[0] / 255.0 green:px[1] / 255.0 blue:px[2] / 255.0 alpha:1];
    [cache setObject:c forKey:img];
    return c;
}
// 0.0-2：长气泡微信是好几块图拼的，逐块圆角会断成几段。改成：
// 以 getBgImageView 为准，把 cell 里所有横向和它重合 80% 以上的图片块
// （就是同一个气泡的各段）都找出来，透明度设 0 藏起来（不删，关掉开关就恢复），
// 再按这些块的并集画「一整块」圆角底，放在最底下那块的下面一层。
static char kWCGBubbleFillKey;
static char kWCGBubbleHiddenKey;
static char kWCGBubbleGlassKey;   // 0.1-2b cell 上：我们的气泡玻璃（UIVisualEffectView）
static void WCGBubbleGlassRemove(UIView *cell) {
    UIView *g = objc_getAssociatedObject(cell, &kWCGBubbleGlassKey);
    if (g) { [g removeFromSuperview]; objc_setAssociatedObject(cell, &kWCGBubbleGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
}
static NSHashTable *WCGBubbleHiddenSet(UIView *cell) {
    NSHashTable *t = objc_getAssociatedObject(cell, &kWCGBubbleHiddenKey);
    if (!t) {
        t = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(cell, &kWCGBubbleHiddenKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return t;
}
static void WCGBubbleTextColor(UIView *cell, BOOL want, BOOL dark, BOOL isSelf);   // 0.1-2c；0.1-2d 加 isSelf
static void WCGBubbleGrpLeave(UIView *cell);   // 0.1-2c
static void WCGBubbleRestore(UIView *cell) {
    WCGBubbleGlassRemove(cell);   // 0.1-2b
    WCGBubbleGrpLeave(cell);   // 0.1-2c
    CALayer *fill = objc_getAssociatedObject(cell, &kWCGBubbleFillKey);
    if (fill) {
        [fill removeFromSuperlayer];
        objc_setAssociatedObject(cell, &kWCGBubbleFillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSHashTable *t = objc_getAssociatedObject(cell, &kWCGBubbleHiddenKey);
    for (UIView *v in t.allObjects) v.alpha = 1;
    [t removeAllObjects];
}
// ---------- 0.0-3：微信把长文字拆成好几个 cell，每段约 4 行 ----------
// 判断这段是不是长消息的一部分：同一个表格里，同一边、横向重合、上下缝隙 ≤3pt 的
// 相邻文字 cell 算同一个气泡。第一段只圆上面两个角，中间段不圆，最后一段只圆下面；
// 接缝处各多画 1pt 补平。段号直接读微信的数据（实机探测确认：
// TextMessageSubViewModel，_splitPosition 1=第一 2=中间 3=最后），不看邻居。
static id WCGIvarObject(id obj, const char *name) {
    if (!obj) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (!iv) return nil;
    const char *t = ivar_getTypeEncoding(iv);
    if (!t || t[0] != '@') return nil;
    return object_getIvar(obj, iv);
}
// 0.0-4：这段在长消息里的位置，只问微信自己，不看邻居。
// 返回 0 整条（没拆）、1 第一段、2 中间段、3 最后一段、-1 不知道。
// 先查父消息的分段列表（m_subViewModels）里自己排第几；查不到再用 _splitPosition。
static NSInteger WCGBubbleSplitPos(UIView *cell, NSInteger *outIdx, NSInteger *outCount, NSInteger *outRaw) {
    *outIdx = -1; *outCount = 0; *outRaw = -1;
    id vm = nil;
    @try { vm = [(CommonMessageCellView *)cell viewModel]; } @catch (__unused id e) { return -1; }
    if (!vm) return -1;
    static Class subCls = nil;
    if (!subCls) subCls = NSClassFromString(@"TextMessageSubViewModel");
    if (!subCls || ![vm isKindOfClass:subCls]) return 0;
    @try {
        id parent = WCGIvarObject(vm, "_parentModel");
        id subs = WCGIvarObject(parent, "m_subViewModels");
        if ([subs isKindOfClass:[NSArray class]]) {
            NSArray *arr = subs;
            NSUInteger idx = [arr indexOfObjectIdenticalTo:vm];
            *outCount = (NSInteger)arr.count;
            if (idx != NSNotFound) *outIdx = (NSInteger)idx;
        }
    } @catch (__unused id e) {}
    @try {
        id raw = [vm valueForKey:@"splitPosition"];
        if ([raw isKindOfClass:[NSNumber class]]) *outRaw = [raw integerValue];
    } @catch (__unused id e) {}
    if (*outIdx >= 0 && *outCount > 1) {
        if (*outIdx == 0) return 1;
        if (*outIdx == *outCount - 1) return 3;
        return 2;
    }
    if (*outIdx == 0 && *outCount == 1) return 0;
    if (*outRaw >= 1 && *outRaw <= 3) return *outRaw;   // 1/2/3 已实机确认
    return -1;
}

// ---------- 0.1-2b：气泡液态玻璃 ----------
// 文字 / 引用文字气泡：照圆角气泡一样找出同一个气泡的所有图片块并 alpha 0 藏掉（同一份记录，关掉 / 复用换回），在最底下那块图下面插一块玻璃
// （iOS 26+ UIGlassEffect，类和 effectWithStyle: / setTintColor: 都运行时核对；没有就 UIBlurEffect systemThinMaterial），去掉尖角那侧、
// 圆角 = 「气泡圆角」，长消息分段的接缝处不圆。我的气泡染「我的气泡」颜色（没设 = 微信绿 #95EC69 / 深色 #3EB575）约 35%，对方的不染色。
// 文字颜色不动（微信的黑 / 白）。图片 / 视频 / 文件 / 表情 cell 不进这里（只认文字 cell 类）。
// 0.1-2e 第 7 项（用户决定）：气泡玻璃模式下我的气泡和对方的一模一样：纯玻璃，不染色（同一套玻璃配置 / 边框 / alpha）。
// 「我的气泡」颜色只在圆角色块模式（玻璃关着）下用。函数留着，永远返回 nil（调用方照旧，tint = nil 走 via=glass）。
static UIColor *WCGBubbleGlassTint(__unused BOOL isSelf, __unused BOOL dark) { return nil; }
// 0.1-2c：我的玻璃气泡文字颜色：按「染色 × 浓度 + 底（浅色当白、深色当深灰）」的亮度选黑 / 白；只在玻璃模式的我的气泡上改，
// 别的情况（对方 / 关掉 / 复用成别的）换回原色。文字视图 = cell getRichTextView（核对）→ setTextColor:（核对）否则实例变量 _textColor / m_textColor（类型 @）。
// ================= 0.1-2h 第 1 项：RichTextView 颜色改它自己的颜色槽（只用诊断证实存在的方法 / 实例变量）=================
// 0.1-2g 设备诊断：`rich color hooks ct=none`（CoreText 函数钩子一个都没装上）、每条 `bubble text apply … path=none main=-->-`
// （RichTextView 不存富文本，0.1-2e～2g 改富文本 / setTextColor 的路全是空的）。0.1-2g 的排版上下文 + CoreText 钩子整套删掉。
// 诊断 `bubble text rich dump`（RichTextView 方法 / 实例变量）证实有：oTextColor / setOTextColor:、linkColor / setLinkColor:、
// 实例变量 _oTextColor:UIColor、_linkColor:UIColor、_arrStyles:NSMutableArray、_textAttributeObj:TextStyleAttributeObj、_nsContent:NSString；
// 画：drawLayer:inContext:、DrawRect:userInteractionEnabled:；内容：setContent:、setArrStyles:withContent:、setContent:TargetParserString:。
// 做法：要改色的 RichTextView 打标（关联对象 spec：k=b 气泡 / l 退群，c 正文色，l 链接色，t 时间色，ts 时间串）：
//   • 钩 oTextColor / linkColor getter：打了标就返回我们的颜色；setOTextColor: / setLinkColor:：打了标就把微信给的记下、实际设我们的；
//   • 打标时直接写实例变量 _oTextColor / _linkColor（原值记下，取消时换回）；
//   • 画之前（drawLayer:inContext: / DrawRect:userInteractionEnabled: 入口）和 setContent: / setArrStyles:withContent: /
//     setContent:TargetParserString: 之后：遍历 _arrStyles 每个元素和 _textAttributeObj，类型 UIColor、名字含 olor、不含 link/HL/BG/shadow/highlight
//     的实例变量（运行时找，样式类的实例变量还没 dump 过 = 猜的）换成我们的颜色（等于微信链接色的不换；退群：等于链接色 = 名字色，
//     样式文字含时间串 = 时间色）；原值记在样式对象上，取消时换回；
//   • 改了就 setNeedsDisplay + layer setNeedsDisplay。
// 诊断：`rich v2 hooks rv=…`（装的时候一次）；`rich v2 dump tag= style=<类> ivars=… attr=<类> ivars=…`（气泡 / 退群各一次）；
//   调用方打 `bubble text v2 via=getter|ivar|style:<实例变量> main=#前->#后`、`leave tip color v2 …`。
static char kWCGRV2Key;         // RichTextView 上：spec（NSDictionary，不可变）
static char kWCGRV2WOKey;       // RichTextView 上：微信自己的 oTextColor（NSNull = nil）
static char kWCGRV2WLKey;       // RichTextView 上：微信自己的 linkColor
static char kWCGRV2StyleOrigKey;   // 样式对象上：NSMutableDictionary 实例变量名 → 原颜色（NSNull = nil）
static NSMutableDictionary<NSString *, NSValue *> *gWCGRV2Orig;   // 「类|方法」→ 原 IMP
static BOOL gWCGRV2Installed = NO;
static BOOL WCGRV2Same(id a, id b) {
    if (a == b) return YES;
    if (![a isKindOfClass:[UIColor class]] || ![b isKindOfClass:[UIColor class]]) return NO;
    return [WCGColorHexString(a) isEqualToString:WCGColorHexString(b)];
}
static IMP WCGRV2OrigFor(id self, SEL _cmd) {
    for (Class c = object_getClass(self); c; c = class_getSuperclass(c)) {
        NSValue *v = gWCGRV2Orig[[NSString stringWithFormat:@"%s|%s", class_getName(c), sel_getName(_cmd)]];
        if (v) return (IMP)v.pointerValue;
    }
    return NULL;
}
static Ivar WCGRV2Iv(id obj, const char *name) {
    if (!obj) return NULL;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    const char *t = iv ? ivar_getTypeEncoding(iv) : NULL;
    return (t && t[0] == '@') ? iv : NULL;
}
static id WCGRV2Get(id obj, const char *name) { Ivar iv = WCGRV2Iv(obj, name); return iv ? object_getIvar(obj, iv) : nil; }
// 样式类里「是颜色、像正文色」的实例变量（每个类算一次）
static NSArray<NSValue *> *WCGRV2ColorIvars(Class cls) {
    static NSMutableDictionary<NSString *, NSArray *> *cache;
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; lock = [NSObject new]; });
    NSString *k = NSStringFromClass(cls);
    @synchronized (lock) { NSArray *a = cache[k]; if (a) return a; }
    NSMutableArray *out = [NSMutableArray array];
    for (Class c = cls; c && c != [NSObject class]; c = class_getSuperclass(c)) {
        unsigned n = 0;
        Ivar *ivs = class_copyIvarList(c, &n);
        for (unsigned i = 0; i < n; i++) {
            const char *t = ivar_getTypeEncoding(ivs[i]), *nm = ivar_getName(ivs[i]);
            if (!t || !nm || strcmp(t, "@\"UIColor\"") != 0) continue;
            NSString *s = [NSString stringWithUTF8String:nm];
            if ([s rangeOfString:@"olor"].location == NSNotFound) continue;
            BOOL skip = NO;
            for (NSString *x in @[@"link", @"Link", @"HL", @"Hl", @"hl", @"BG", @"Bg", @"bg", @"ackground", @"hadow", @"ighlight"]) if ([s rangeOfString:x].location != NSNotFound) { skip = YES; break; }
            if (!skip) [out addObject:[NSValue valueWithPointer:ivs[i]]];
        }
        free(ivs);
    }
    @synchronized (lock) { cache[k] = out; }
    return out;
}
// 样式覆盖的文字：第一个非空 NSString 实例变量，否则第一个 NSRange 实例变量截 content（都没有 = nil）
static NSString *WCGRV2StyleText(id obj, NSString *content) {
    NSString *viaRange = nil;
    for (Class c = object_getClass(obj); c && c != [NSObject class]; c = class_getSuperclass(c)) {
        unsigned n = 0;
        Ivar *ivs = class_copyIvarList(c, &n);
        for (unsigned i = 0; i < n; i++) {
            const char *t = ivar_getTypeEncoding(ivs[i]);
            if (!t) continue;
            if (t[0] == '@') {
                id v = object_getIvar(obj, ivs[i]);
                if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) { free(ivs); return v; }
            } else if (!viaRange && content.length && strncmp(t, "{_NSRange=", 10) == 0) {
                NSRange r = *(NSRange *)((uint8_t *)(__bridge void *)obj + ivar_getOffset(ivs[i]));
                if (r.length && NSMaxRange(r) <= content.length) viaRange = [content substringWithRange:r];
            }
        }
        free(ivs);
    }
    return viaRange;
}
// 一次：样式元素 / TextStyleAttributeObj 的类和全部实例变量
static void WCGRV2Dump(UIView *rich, NSString *tag) {
    static NSMutableSet *done;
    if (!done) done = [NSMutableSet set];
    if ([done containsObject:tag]) return;
    [done addObject:tag];
    NSString *(^ivl)(id) = ^NSString *(id o) {
        if (!o) return @"-";
        NSMutableArray *a = [NSMutableArray array];
        for (Class c = object_getClass(o); c && c != [NSObject class]; c = class_getSuperclass(c)) {
            unsigned n = 0;
            Ivar *ivs = class_copyIvarList(c, &n);
            for (unsigned i = 0; i < n && a.count < 60; i++) [a addObject:[NSString stringWithFormat:@"%s:%s", ivar_getName(ivs[i]), ivar_getTypeEncoding(ivs[i])]];
            free(ivs);
        }
        return [a componentsJoinedByString:@" "];
    };
    id arr = WCGRV2Get(rich, "_arrStyles");
    id first = [arr isKindOfClass:[NSArray class]] && [(NSArray *)arr count] ? [(NSArray *)arr firstObject] : nil;
    id attr = WCGRV2Get(rich, "_textAttributeObj");
    NSMutableArray *cls = [NSMutableArray array];
    if ([arr isKindOfClass:[NSArray class]]) for (id s in (NSArray *)arr) { NSString *cn = NSStringFromClass([s class]); if (![cls containsObject:cn]) [cls addObject:cn]; }
    WCGDiagLog([NSString stringWithFormat:@"rich v2 dump tag=%@ styles=%lu cls=%@ style=%@ ivars=%@ attr=%@ ivars=%@", tag, (unsigned long)([arr isKindOfClass:[NSArray class]] ? [(NSArray *)arr count] : 0),
        [cls componentsJoinedByString:@","], first ? NSStringFromClass([first class]) : @"-", ivl(first), attr ? NSStringFromClass([attr class]) : @"-", ivl(attr)]);
}
// 0.1-2i 第 1 项：样式文字和时间串的关系。0 = 不含；1 exact = 去空白后就是时间串；2 part = 是时间串的一截（时间被拆成几张样式）；
// 3 mixed = 含时间串还有别的字（拆不开，不当时间样式，整张按正文 / 名字走）。
static int WCGRV2TsCase(NSString *st, NSString *ts) {
    if (!st.length || !ts.length) return 0;
    NSString *tr = [st stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!tr.length) return 0;
    if ([tr isEqualToString:ts]) return 1;
    if ([ts rangeOfString:tr].location != NSNotFound) return 2;
    if ([tr rangeOfString:ts].location != NSNotFound) return 3;
    return 0;
}
static NSString *WCGRV2TsCaseName(int k) { return k == 1 ? @"exact" : k == 2 ? @"part" : k == 3 ? @"mixed" : @"no"; }
// 一个样式对象换色；返回换了的实例变量名（"名" 或 "名=time" / "名=name"）
// 0.1-2i 第 1 项：诊断（f9698f2c55ff）证实时间 = TextStyle[0]（`tsStyles=0:TextStyle:12/24 18:18`），它的 _oTextColor 是 nil（跟视图的 oTextColor = 正文色），
// 0.1-2h 只改了它的 _oDrawColor（`at=DrawRect via=style:_oDrawColor=time` 每次画都要重改 = 微信画前按 _oTextColor ?: 视图色重算 _oDrawColor），截图时间仍是正文色。
// 现在：时间样式（exact / part）先认出来，只走时间这一路：颜色槽（_oTextColor、_oDrawColor；nil 也设，原值 NSNull 记着）全设时间色，不再进名字 / 正文判断；
// mixed（时间和别的字在同一张样式里）拆不开 → 不当时间，按正文 / 名字走，诊断 tsCase=mixed。_oDrawHLColor 等（WCGRV2ColorIvars 跳过）不碰。
static void WCGRV2Style(id obj, NSDictionary *sp, NSString *wlHex, NSString *content, NSMutableArray *vias) {
    if (!obj) return;
    NSArray *ivs = WCGRV2ColorIvars(object_getClass(obj));
    if (!ivs.count) return;
    BOOL leave = [sp[@"k"] isEqualToString:@"l"];
    UIColor *c = sp[@"c"], *l = sp[@"l"], *t = sp[@"t"];
    NSString *ts = sp[@"ts"];
    BOOL isTime = NO;
    if (leave && t && ts.length) { int k = WCGRV2TsCase(WCGRV2StyleText(obj, content), ts); isTime = (k == 1 || k == 2); }
    NSMutableDictionary *orig = objc_getAssociatedObject(obj, &kWCGRV2StyleOrigKey);
    if (isTime) {   // 时间样式：只设时间色（nil 槽也设），不进正文 / 名字
        for (NSValue *v in ivs) {
            Ivar iv = (Ivar)v.pointerValue;
            NSString *nm = [NSString stringWithUTF8String:ivar_getName(iv)];
            if (![nm isEqualToString:@"_oTextColor"] && ![nm isEqualToString:@"_oDrawColor"]) continue;
            id cur = object_getIvar(obj, iv);
            if (cur && ![cur isKindOfClass:[UIColor class]]) continue;
            if (WCGRV2Same(cur, t)) continue;
            if (!orig) { orig = [NSMutableDictionary dictionary]; objc_setAssociatedObject(obj, &kWCGRV2StyleOrigKey, orig, OBJC_ASSOCIATION_RETAIN); }
            if (!orig[nm]) orig[nm] = cur ?: [NSNull null];
            object_setIvar(obj, iv, t);
            [vias addObject:[NSString stringWithFormat:@"style:%@=time%@", nm, cur ? @"" : @"(nil)"]];
        }
        return;
    }
    for (NSValue *v in ivs) {
        Ivar iv = (Ivar)v.pointerValue;
        NSString *nm = [NSString stringWithUTF8String:ivar_getName(iv)];
        id cur = object_getIvar(obj, iv);
        if (![cur isKindOfClass:[UIColor class]]) continue;   // nil = 跟视图的 oTextColor
        id o0 = orig[nm];
        UIColor *wc = [o0 isKindOfClass:[UIColor class]] ? o0 : cur;   // 微信原来的
        NSString *wh = WCGColorHexString(wc);
        UIColor *to = nil;
        NSString *why = @"";
        if (!leave) { if ([wh isEqualToString:wlHex]) continue; to = c; }
        else if ([wh isEqualToString:wlHex]) { to = l; why = @"=name"; }
        else { to = c; why = @"=text"; }
        if (!to || WCGRV2Same(cur, to)) continue;
        if (!orig) { orig = [NSMutableDictionary dictionary]; objc_setAssociatedObject(obj, &kWCGRV2StyleOrigKey, orig, OBJC_ASSOCIATION_RETAIN); }
        if (!o0) orig[nm] = cur;
        object_setIvar(obj, iv, to);
        [vias addObject:[NSString stringWithFormat:@"style:%@%@", nm, why]];
    }
}
static void WCGRV2StyleRestore(id obj) {
    NSMutableDictionary *orig = obj ? objc_getAssociatedObject(obj, &kWCGRV2StyleOrigKey) : nil;
    if (!orig) return;
    for (NSString *nm in orig) { Ivar iv = class_getInstanceVariable(object_getClass(obj), nm.UTF8String); if (iv) object_setIvar(obj, iv, [orig[nm] isKindOfClass:[UIColor class]] ? orig[nm] : nil); }
    objc_setAssociatedObject(obj, &kWCGRV2StyleOrigKey, nil, OBJC_ASSOCIATION_RETAIN);
}
static NSArray *WCGRV2StyleObjs(UIView *rich) {
    NSMutableArray *a = [NSMutableArray array];
    id arr = WCGRV2Get(rich, "_arrStyles");
    if ([arr isKindOfClass:[NSArray class]]) { @try { [a addObjectsFromArray:[(NSArray *)arr copy]]; } @catch (__unused NSException *e) {} }
    id attr = WCGRV2Get(rich, "_textAttributeObj");
    if (attr) [a addObject:attr];
    return a;
}
// 按 spec 把颜色写进 rich 的颜色槽（任何线程）；返回改了什么（空 = 都已经是）
static NSString *WCGRV2Apply(UIView *rich, NSDictionary *sp, NSString **mainOut) {
    NSMutableArray *vias = [NSMutableArray array];
    UIColor *c = sp[@"c"], *l = sp[@"l"];
    Ivar ivT = WCGRV2Iv(rich, "_oTextColor"), ivL = WCGRV2Iv(rich, "_linkColor");
    id curT = ivT ? object_getIvar(rich, ivT) : nil;
    if (mainOut) *mainOut = [NSString stringWithFormat:@"%@->%@", WCGColorHexString(curT), WCGColorHexString(c ?: curT)];
    if (c && ivT && !WCGRV2Same(curT, c)) {
        if (!objc_getAssociatedObject(rich, &kWCGRV2WOKey)) objc_setAssociatedObject(rich, &kWCGRV2WOKey, curT ?: [NSNull null], OBJC_ASSOCIATION_RETAIN);
        object_setIvar(rich, ivT, c);
        [vias addObject:@"ivar:_oTextColor"];
    }
    id curL = ivL ? object_getIvar(rich, ivL) : nil;
    id wl = objc_getAssociatedObject(rich, &kWCGRV2WLKey);
    NSString *wlHex = WCGColorHexString([wl isKindOfClass:[UIColor class]] ? wl : (wl ? nil : curL));
    if (l && ivL && !WCGRV2Same(curL, l)) {
        if (!wl) objc_setAssociatedObject(rich, &kWCGRV2WLKey, curL ?: [NSNull null], OBJC_ASSOCIATION_RETAIN);
        object_setIvar(rich, ivL, l);
        [vias addObject:@"ivar:_linkColor"];
    }
    NSString *content = WCGRV2Get(rich, "_nsContent");
    if (![content isKindOfClass:[NSString class]]) content = nil;
    for (id s in WCGRV2StyleObjs(rich)) { @try { WCGRV2Style(s, sp, wlHex, content, vias); } @catch (__unused NSException *e) {} }
    return [vias componentsJoinedByString:@","];
}
static void WCGRV2Restore(UIView *rich) {
    Ivar ivT = WCGRV2Iv(rich, "_oTextColor"), ivL = WCGRV2Iv(rich, "_linkColor");
    id wo = objc_getAssociatedObject(rich, &kWCGRV2WOKey), wl = objc_getAssociatedObject(rich, &kWCGRV2WLKey);
    if (wo && ivT) object_setIvar(rich, ivT, [wo isKindOfClass:[UIColor class]] ? wo : nil);
    if (wl && ivL) object_setIvar(rich, ivL, [wl isKindOfClass:[UIColor class]] ? wl : nil);
    objc_setAssociatedObject(rich, &kWCGRV2WOKey, nil, OBJC_ASSOCIATION_RETAIN);
    objc_setAssociatedObject(rich, &kWCGRV2WLKey, nil, OBJC_ASSOCIATION_RETAIN);
    for (id s in WCGRV2StyleObjs(rich)) { @try { WCGRV2StyleRestore(s); } @catch (__unused NSException *e) {} }
}
static void WCGRV2Redraw(UIView *rich) { [rich setNeedsDisplay]; [rich.layer setNeedsDisplay]; }
static NSString *WCGRV2Tag(NSDictionary *sp) { return [sp[@"k"] isEqualToString:@"l"] ? @"leave tip color v2" : @"bubble text v2"; }
static void WCGRV2DrawLog(UIView *rich, NSDictionary *sp, NSString *via, NSString *main, const char *where) {
    static CFTimeInterval last = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (!via.length || now - last < 3) return;
    last = now;
    WCGDiagLog([NSString stringWithFormat:@"%@ at=%s via=%@ main=%@ cls=%@", WCGRV2Tag(sp), where, via, main, NSStringFromClass([rich class])]);
}
// ---- 钩子 ----
static id WCGRV2HookColorGet(id self, SEL _cmd) {
    IMP o = WCGRV2OrigFor(self, _cmd);
    NSDictionary *sp = objc_getAssociatedObject(self, &kWCGRV2Key);
    UIColor *want = sp ? (strcmp(sel_getName(_cmd), "linkColor") == 0 ? sp[@"l"] : sp[@"c"]) : nil;
    if (want) {
        static CFTimeInterval last = 0; static int n = 0;
        CFTimeInterval now = CACurrentMediaTime();
        if (n < 2 || now - last > 10) { n++; last = now; WCGDiagLog([NSString stringWithFormat:@"%@ via=getter sel=%s want=%@ thread=%d", WCGRV2Tag(sp), sel_getName(_cmd), WCGColorHexString(want), [NSThread isMainThread]]); }
        return want;
    }
    return o ? ((id (*)(id, SEL))o)(self, _cmd) : nil;
}
static void WCGRV2HookColorSet(id self, SEL _cmd, id v) {
    IMP o = WCGRV2OrigFor(self, _cmd);
    if (!o) return;
    BOOL link = strcmp(sel_getName(_cmd), "setLinkColor:") == 0;
    NSDictionary *sp = objc_getAssociatedObject(self, &kWCGRV2Key);
    UIColor *want = sp ? (link ? sp[@"l"] : sp[@"c"]) : nil;
    if (want) {
        objc_setAssociatedObject(self, link ? &kWCGRV2WLKey : &kWCGRV2WOKey, v ?: [NSNull null], OBJC_ASSOCIATION_RETAIN);   // 微信想要的（取消时换回）
        ((void (*)(id, SEL, id))o)(self, _cmd, want);
        return;
    }
    ((void (*)(id, SEL, id))o)(self, _cmd, v);
}
static void WCGRV2Pre(id self, const char *where) {
    NSDictionary *sp = objc_getAssociatedObject(self, &kWCGRV2Key);
    if (!sp) return;
    @try { NSString *m = nil; NSString *via = WCGRV2Apply((UIView *)self, sp, &m); WCGRV2DrawLog((UIView *)self, sp, via, m, where); } @catch (__unused NSException *e) {}
}
static void WCGRV2HookDrawLayer(id self, SEL _cmd, id layer, CGContextRef ctx) {
    IMP o = WCGRV2OrigFor(self, _cmd);
    WCGRV2Pre(self, "drawLayer");
    if (o) ((void (*)(id, SEL, id, CGContextRef))o)(self, _cmd, layer, ctx);
}
static void WCGRV2HookDrawRect2(id self, SEL _cmd, CGRect r, BOOL ui) {
    IMP o = WCGRV2OrigFor(self, _cmd);
    WCGRV2Pre(self, "DrawRect");
    if (o) ((void (*)(id, SEL, CGRect, BOOL))o)(self, _cmd, r, ui);
}
static void WCGRV2HookSet1(id self, SEL _cmd, id a) {
    IMP o = WCGRV2OrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL, id))o)(self, _cmd, a);
    WCGRV2Pre(self, sel_getName(_cmd));
}
static void WCGRV2HookSet2(id self, SEL _cmd, id a, id b) {
    IMP o = WCGRV2OrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL, id, id))o)(self, _cmd, a, b);
    WCGRV2Pre(self, sel_getName(_cmd));
}
static BOOL WCGRV2HookSet2B(id self, SEL _cmd, id a, id b) {
    IMP o = WCGRV2OrigFor(self, _cmd);
    BOOL r = o ? ((BOOL (*)(id, SEL, id, id))o)(self, _cmd, a, b) : NO;
    WCGRV2Pre(self, sel_getName(_cmd));
    return r;
}
static NSString *WCGRV2EncNoDigits(const char *e) {
    NSMutableString *m = [NSMutableString string];
    for (const char *p = e; p && *p; p++) if (*p < '0' || *p > '9') [m appendFormat:@"%c", *p];
    return m;
}
// 方法真正定义在 RichTextView（或它的非系统父类）上才钩；签名去掉数字后核对
static NSString *WCGRV2HookOne(Class cls, NSString *sn, NSString *enc, IMP repl) {
    SEL sel = NSSelectorFromString(sn);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return [sn stringByAppendingString:@"(missing)"];
    NSString *e = WCGRV2EncNoDigits(method_getTypeEncoding(m));
    if (![e isEqualToString:enc]) return [NSString stringWithFormat:@"%@(enc %@)", sn, e];
    Class owner = nil;
    for (Class c = cls; c && !owner; c = class_getSuperclass(c)) {
        unsigned n = 0;
        Method *ml = class_copyMethodList(c, &n);
        for (unsigned i = 0; i < n; i++) if (method_getName(ml[i]) == sel) { owner = c; break; }
        free(ml);
    }
    NSString *on = NSStringFromClass(owner);
    if (!owner || [on hasPrefix:@"UI"] || [on hasPrefix:@"_UI"] || [on hasPrefix:@"NS"] || [on hasPrefix:@"CA"]) return [NSString stringWithFormat:@"%@(owner %@)", sn, on ?: @"-"];
    NSString *k = [NSString stringWithFormat:@"%@|%@", on, sn];
    if (gWCGRV2Orig[k]) return k;
    IMP orig = NULL;
    @try { MSHookMessageEx(owner, sel, repl, &orig); } @catch (__unused NSException *ex) { orig = NULL; }
    if (!orig) return [sn stringByAppendingString:@"(fail)"];
    gWCGRV2Orig[k] = [NSValue valueWithPointer:(const void *)orig];
    return k;
}
void WCGRichColorInstall(void) {
    if (gWCGRV2Installed) return;
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ WCGRichColorInstall(); }); return; }
    Class rc = NSClassFromString(@"RichTextView");
    if (!rc) { static BOOL said = NO; if (!said) { said = YES; WCGDiagLog(@"rich v2 hooks: no RichTextView class"); } return; }
    gWCGRV2Installed = YES;
    gWCGRV2Orig = [NSMutableDictionary dictionary];
    NSArray *specs = @[
        @[@"oTextColor", @"@@:", [NSValue valueWithPointer:(const void *)WCGRV2HookColorGet]],
        @[@"linkColor", @"@@:", [NSValue valueWithPointer:(const void *)WCGRV2HookColorGet]],
        @[@"setOTextColor:", @"v@:@", [NSValue valueWithPointer:(const void *)WCGRV2HookColorSet]],
        @[@"setLinkColor:", @"v@:@", [NSValue valueWithPointer:(const void *)WCGRV2HookColorSet]],
        @[@"drawLayer:inContext:", @"v@:@^{CGContext=}", [NSValue valueWithPointer:(const void *)WCGRV2HookDrawLayer]],
        @[@"DrawRect:userInteractionEnabled:", @"v@:{CGRect={CGPoint=dd}{CGSize=dd}}B", [NSValue valueWithPointer:(const void *)WCGRV2HookDrawRect2]],
        @[@"setContent:", @"v@:@", [NSValue valueWithPointer:(const void *)WCGRV2HookSet1]],
        @[@"setArrStyles:withContent:", @"v@:@@", [NSValue valueWithPointer:(const void *)WCGRV2HookSet2]],
        @[@"setContent:TargetParserString:", @"B@:@@", [NSValue valueWithPointer:(const void *)WCGRV2HookSet2B]],
    ];
    NSMutableArray *rv = [NSMutableArray array];
    for (NSArray *sp in specs) {
        NSString *r = nil;
        @try { r = WCGRV2HookOne(rc, sp[0], sp[1], (IMP)[sp[2] pointerValue]); } @catch (__unused NSException *e) { r = [sp[0] stringByAppendingString:@"(exc)"]; }
        if (r) [rv addObject:r];
    }
    WCGDiagLog([NSString stringWithFormat:@"rich v2 hooks rv=%@ ivars oText=%d link=%d styles=%d attr=%d content=%d", [rv componentsJoinedByString:@","],
        class_getInstanceVariable(rc, "_oTextColor") != NULL, class_getInstanceVariable(rc, "_linkColor") != NULL, class_getInstanceVariable(rc, "_arrStyles") != NULL,
        class_getInstanceVariable(rc, "_textAttributeObj") != NULL, class_getInstanceVariable(rc, "_nsContent") != NULL]);
}
// 打标 / 取消（主线程）。spec nil = 取消（换回）。返回 "via=… main=#前->#后"（nil = 不是 RichTextView）
NSString *WCGRichV2Mark(UIView *rich, NSDictionary *spec) {
    static Class rc = nil;
    if (!rc) rc = NSClassFromString(@"RichTextView");
    if (!rc || ![rich isKindOfClass:rc]) return nil;
    NSDictionary *old = objc_getAssociatedObject(rich, &kWCGRV2Key);
    if (!spec) {
        if (!old) return @"via=none";
        objc_setAssociatedObject(rich, &kWCGRV2Key, nil, OBJC_ASSOCIATION_RETAIN);
        @try { WCGRV2Restore(rich); } @catch (__unused NSException *e) {}
        WCGRV2Redraw(rich);
        return @"via=restore";
    }
    WCGRichColorInstall();
    if (old && ![old isEqualToDictionary:spec]) { objc_setAssociatedObject(rich, &kWCGRV2Key, nil, OBJC_ASSOCIATION_RETAIN); @try { WCGRV2Restore(rich); } @catch (__unused NSException *e) {} old = nil; }
    if (!old) objc_setAssociatedObject(rich, &kWCGRV2Key, [spec copy], OBJC_ASSOCIATION_RETAIN);
    WCGRV2Dump(rich, spec[@"k"] ?: @"?");
    NSString *main = nil, *via = nil;
    @try { via = WCGRV2Apply(rich, spec, &main); } @catch (__unused NSException *e) { via = @"exc"; }
    if (!old || via.length) WCGRV2Redraw(rich);
    NSString *tsInfo = @"";
    NSString *ts = spec[@"ts"];
    if ([ts isKindOfClass:[NSString class]] && ts.length && (!old || via.length)) {   // 退群：哪些样式对象的文字含时间串（idx:类:文字）
        NSMutableArray *hits = [NSMutableArray array];
        NSString *content = WCGRV2Get(rich, "_nsContent");
        if (![content isKindOfClass:[NSString class]]) content = nil;
        NSArray *objs = WCGRV2StyleObjs(rich);
        for (NSUInteger i = 0; i < objs.count && hits.count < 6; i++) {
            NSString *st = nil;
            @try { st = WCGRV2StyleText(objs[i], content); } @catch (__unused NSException *e) { st = nil; }
            int k = WCGRV2TsCase(st, ts);   // 0.1-2i：带 exact / part / mixed（mixed = 不当时间样式）
            if (k) [hits addObject:[NSString stringWithFormat:@"%lu:%@:%@:%@", (unsigned long)i, NSStringFromClass([objs[i] class]), WCGRV2TsCaseName(k), st.length > 24 ? [st substringToIndex:24] : st]];
        }
        tsInfo = [NSString stringWithFormat:@" styles=%lu tsInContent=%d tsStyles=%@", (unsigned long)objs.count, content ? [content rangeOfString:ts].location != NSNotFound : -1, hits.count ? [hits componentsJoinedByString:@"|"] : @"none"];
    }
    return [NSString stringWithFormat:@"via=%@ main=%@%@", via.length ? via : (old ? @"same" : @"mark"), main ?: @"-", tsInfo];
}
// 0.1-2d：设了「气泡文字颜色」（浅色 / 深色，按 cell 的 userInterfaceStyle 选，和气泡玻璃 / 染色同一个 dark）→ 我的和对方的文字都用它；
// 自动 → 我的气泡照 0.1-2c 按亮度选黑 / 白（浓度固定 0.35 / 0.42），对方的换回微信原色。
// 0.1-2e 第 7 项：我的气泡不再染色 → 「自动」两边都是微信原色（以前我的按染色亮度选黑 / 白）；设了颜色两边都用它（富文本路径，第 2 项）
// ================= 0.1-2f 第 4 项：文字颜色不再挂在气泡玻璃下面 =================
// 设备诊断里一行「bubble text …」都没有。查下来：0.1-2e 的改色只在 WCGBubbleApplyEx 的玻璃分支末尾调（玻璃关着 / 只开圆角 / 走了别的 return
// 就到不了），日志又全是「启动后前 4 次」——诊断环 40000 字，这几行早被挤掉了（同一份诊断里 `bubble glass cell=` / `edge blur` 也一行都没有）。现在：
//   • 文字 cell 一进 WCGBubbleApplyEx 就先 WCGBubbleTextSync（在任何 return 之前），跟气泡玻璃 / 圆角开没开无关：设了
//     WCGlowBubbleTextColorLight / Dark（按 cell 的 userInterfaceStyle 选）→ 我的和对方的文字都改（富文本正文色 + setTextColor），没设 → 换回；
//   • 文字视图：getRichTextView → m_richTextView（KVC）→ 子视图里类名 RichTextView 的（4 层内）；
//   • 诊断：`bubble text cfg light= dark= dark-mode=`（启动后第一次 + 设置一变 + 30 秒最多一次）；每改一个气泡一行
//     `bubble text apply cls= self= dark= want= path= main=前->后 tc=`（前 6 行，之后 3 秒最多一行）；找不到文字视图 `bubble text no rich cell=`。
static UIView *WCGBubbleRichOf(UIView *cell) {
    id rich = nil;
    @try { if ([cell respondsToSelector:@selector(getRichTextView)]) rich = [(id)cell getRichTextView]; } @catch (__unused NSException *e) { rich = nil; }
    if (![rich isKindOfClass:[UIView class]]) { @try { rich = [cell valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) { rich = nil; } }
    if (![rich isKindOfClass:[UIView class]]) {
        rich = nil;
        Class rc = NSClassFromString(@"RichTextView");
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (rc && i < q.count && i < 80) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != cell && [x isKindOfClass:rc]) { rich = x; break; }
            if (d < 4) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
    }
    return rich;
}
static void WCGBubbleTextCfgLog(BOOL dark) {
    static int64_t gen = -1;
    static CFTimeInterval last = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (gen == gWCGPrefGen && now - last < 30) return;
    gen = gWCGPrefGen; last = now;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    WCGDiagLog([NSString stringWithFormat:@"bubble text cfg light=%@ dark=%@ dark-mode=%d parsedL=%@ parsedD=%@ glass=%d", [ud objectForKey:kWCGKeyBubbleTextColorLight] ?: @"-", [ud objectForKey:kWCGKeyBubbleTextColorDark] ?: @"-", dark,
        WCGColorHexString(WCGBubbleTextCustomLight()), WCGColorHexString(WCGBubbleTextCustomDark()), WCGBubbleGlassEnabled()]);
}
static BOOL WCGBubbleTextLogOK(void) {
    static int n = 0;
    static CFTimeInterval last = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (n < 6 || now - last > 3) { n++; last = now; return YES; }
    return NO;
}
static void WCGBubbleTextColor(UIView *cell, BOOL want, BOOL dark, BOOL isSelf) {
    // 0.1-2h 第 1 项：只走 RichTextView 颜色槽（WCGRichV2Mark）；0.1-2e～2g 的富文本 / setTextColor / CoreText 路删掉（诊断证实全是空的）
    UIView *rich = WCGBubbleRichOf(cell);
    UIColor *custom = want ? (dark ? WCGBubbleTextCustomDark() : WCGBubbleTextCustomLight()) : nil;
    if (!rich) { if (custom && WCGBubbleTextLogOK()) WCGDiagLog([NSString stringWithFormat:@"bubble text no rich cell=%@", NSStringFromClass([cell class])]); return; }
    NSString *r = nil;
    @try { r = WCGRichV2Mark(rich, custom ? @{@"k": @"b", @"c": custom} : nil); } @catch (__unused NSException *e) { r = @"via=exc"; }
    if (!r) { if (custom && WCGBubbleTextLogOK()) WCGDiagLog([NSString stringWithFormat:@"bubble text v2 not RichTextView cls=%@", NSStringFromClass([rich class])]); return; }
    if (!custom || [r hasPrefix:@"via=same"] || [r hasPrefix:@"via=none"] || !WCGBubbleTextLogOK()) return;
    WCGDiagLog([NSString stringWithFormat:@"bubble text v2 %@ self=%d dark=%d want=%@", r, isSelf, dark, WCGColorHexString(custom)]);
}
// 0.1-2f 第 4 项：文字 cell 每次布局最先调（跟玻璃 / 圆角开关无关）
static void WCGBubbleTextSync(UIView *cell) {
    BOOL dark = (cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    BOOL any = WCGBubbleTextCustomLight() != nil || WCGBubbleTextCustomDark() != nil;
    if (any) { WCGBubbleTextCfgLog(dark); WCGRichColorInstall(); }   // 0.1-2g：排版时改色的钩子（第一次有颜色时装）
    BOOL isSender = NO;
    @try { id vm = [(CommonMessageCellView *)cell viewModel]; if (vm) isSender = [(BaseMessageViewModel *)vm isSender]; } @catch (__unused id e) {}
    WCGBubbleTextColor(cell, YES, dark, isSender);   // 没设颜色 = 换回（以前改过的话）
}
// 0.1-2h：设置改了（气泡文字颜色 / 退群提示颜色）→ 装钩子（有颜色才装）+ 可见 cell 重新布局（布局时重新打标 / 取消）+ reloadData
static BOOL WCGRV2AnyLeaveColor(void) {
    if (!WCGLeaveMonitorEnabled()) return NO;
    for (NSInteger p = 0; p < 3; p++) for (int d = 0; d < 2; d++) { id v = WCGPrefCachedObject(WCGLeaveColorKey(p, d)); if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return YES; }
    return NO;
}
void WCGRichColorChanged(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (WCGBubbleTextCustomLight() != nil || WCGBubbleTextCustomDark() != nil || WCGRV2AnyLeaveColor()) WCGRichColorInstall();
        @try {
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                UIViewController *chat = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
                UITableView *tv = chat.isViewLoaded ? WCGFindTableView(chat.view) : nil;
                if (!tv) continue;
                for (UITableViewCell *cell in tv.visibleCells) [cell setNeedsLayout];
                [tv reloadData];
            }
        } @catch (__unused NSException *e) {}
    });
}
// 启动时：设过颜色就装（WCGLazyHooksCheck 调）
void WCGRichColorInstallIfNeeded(void) {
    if (gWCGRV2Installed) return;
    if (WCGBubbleTextCustomLight() != nil || WCGBubbleTextCustomDark() != nil || WCGRV2AnyLeaveColor()) WCGRichColorInstall();
}
static UIVisualEffectView *WCGBubbleGlassMake(UIColor *tint, NSString **via) {
    UIVisualEffect *eff = nil;
    {   // 0.1-2n：玻璃效果用共用的 WCGLiquidGlassEffect（同样 UIGlassEffect effectWithStyle:0、同样核对是 UIVisualEffect）
        @try {
            id e = WCGLiquidGlassEffect();
            if (e) {
                SEL ts = NSSelectorFromString(@"setTintColor:");
                if (tint && [e respondsToSelector:ts]) ((void (*)(id, SEL, id))objc_msgSend)(e, ts, tint);
                eff = e;
                if (via) *via = tint && [e respondsToSelector:ts] ? @"glass+tint" : @"glass";
            }
        } @catch (__unused NSException *ex) { eff = nil; }
    }
    if (!eff) { eff = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]; if (via) *via = @"blur"; }
    UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:eff];
    v.tag = kWCGTagBubbleGlass;
    v.userInteractionEnabled = NO;
    v.clipsToBounds = YES;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    // 没有 tint 接口（模糊兜底 / 旧系统）：在 contentView 上铺一层同样的颜色
    if (tint && ![*via isEqualToString:@"glass+tint"]) v.contentView.backgroundColor = tint;
    return v;
}
static void WCGBubbleGlassPlace(UIView *cell, UIView *host, CALayer *lowest, CGRect drawR, CGFloat rad, CACornerMask corners, BOOL isSender, BOOL dark) {
    UIColor *tint = WCGBubbleGlassTint(isSender, dark);
    NSString *sig = [NSString stringWithFormat:@"%d|%d|%lld", isSender, dark, gWCGPrefGen];
    UIVisualEffectView *g = objc_getAssociatedObject(cell, &kWCGBubbleGlassKey);
    if (g && (g.superview != host || ![g.accessibilityIdentifier isEqualToString:sig])) { [g removeFromSuperview]; g = nil; }
    NSString *via = nil;
    if (!g) {
        g = WCGBubbleGlassMake(tint, &via);
        g.accessibilityIdentifier = sig;
        objc_setAssociatedObject(cell, &kWCGBubbleGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static int logN = 0;
        if (logN < 4) { logN++; WCGDiagLog([NSString stringWithFormat:@"bubble glass cell=%@ via=%@ self=%d r=%.0f", NSStringFromClass([cell class]), via, isSender, rad]); }
    }
    // 放在同层最底下那块气泡图的下面（文字在上面）
    if (g.superview != host) [host insertSubview:g atIndex:0];
    UIView *lowV = [lowest.delegate isKindOfClass:[UIView class]] ? (UIView *)lowest.delegate : nil;
    if (lowV.superview == host) {
        NSUInteger gi = [host.subviews indexOfObject:g], li = [host.subviews indexOfObject:lowV];
        if (gi != NSNotFound && li != NSNotFound && gi > li) [host insertSubview:g belowSubview:lowV];
    }
    WCGSetFrameIfNeeded(g, [cell convertRect:drawR toView:host]);
    // 0.1-2c：同一层里别的 9484（以前留下的）拿掉，一个气泡只有一块
    for (UIView *x in [host.subviews copy]) if (x.tag == kWCGTagBubbleGlass && x != g) { [x removeFromSuperview]; static int nd = 0; if (nd++ < 4) WCGDiagLog(@"bubble glass removed stale duplicate"); }
    CACornerMask all = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    CGFloat cr = corners ? rad : 0;
    if (fabs(g.layer.cornerRadius - cr) > 0.01) g.layer.cornerRadius = cr;
    if (g.layer.maskedCorners != (corners ?: all)) g.layer.maskedCorners = corners ?: all;
}
// ================= 0.1-2c 第 7 项：长消息分段 → 整条只有一块玻璃 =================
// 设备截图：长的多行消息微信拆成几个 cell（TextMessageSubViewModel 分段，每段一个 TextMessageCellView），0.1-2b 每段各插一块玻璃，
// 玻璃边缘的高光 / 阴影在每段接缝处画出来 → 一摞矩形片 + 明暗条。0.1-2c：分段消息（WCGBubbleSplitPos 1/2/3）不再每段一块：
//   每段只把自己的气泡区（cell 坐标）和「父消息」（_parentModel 指针）记在 cell 上，玻璃只有一块，放在消息表格里（所有 cell 下面、
//   backgroundView 上面，tag 9484），frame = 这条消息所有可见分段气泡区的并集（表格坐标），第一段在才圆上角、最后一段在才圆下角。
//   每段布局、表格每次布局（滚动）都重算；没有可见分段了就拿掉。cell / 往上到 UITableViewCell 有不透明底色（会挡住表格里的玻璃）→ 退回每段一块。
static char kWCGBubbleGrpKey;      // 气泡 cell 上：@{k: 父消息指针, i, n, r: 气泡区(cell 坐标), s, d, rad}
static char kWCGBubbleGrpTblKey;   // 表格上：父消息指针 → 玻璃
static BOOL WCGBubbleGrpBlocked(UIView *cell, UIView *host) {
    for (UIView *x = host; x; x = x.superview) {
        if (x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.9 && x.alpha > 0.9) return YES;
        if ([x isKindOfClass:[UITableViewCell class]]) { UIView *bv = ((UITableViewCell *)x).backgroundView; return bv && !bv.hidden && bv.alpha > 0.9 && bv.backgroundColor && CGColorGetAlpha(bv.backgroundColor.CGColor) > 0.9; }
    }
    return NO;
}
static UIView *WCGBubbleMsgCellIn(UIView *root) {
    static Class textCls = nil;
    if (!textCls) textCls = NSClassFromString(@"TextMessageCellView");
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < 12) {
        UIView *x = q[i++];
        if (textCls && [x isKindOfClass:textCls]) return x;
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
// 0.1-2e 第 5 项：录屏：长消息的玻璃滚动时有时没了 / 闪。0.1-2c 每次没有可见分段就拿掉玻璃、下次再新建（cell 复用的一瞬间就会这样），
// 新建的液态玻璃还会淡入 → 闪。现在：
//   • 一条消息一块玻璃，键 = 消息本地 ID（分段 cell 的 viewModel / 父消息的 messageWrap.m_uiMesLocalID，拿不到用父消息指针），建一次一直用；
//   • 每段看到时把自己的气泡区（表格坐标）记进这条的 segs（段号 → 区域）；玻璃 frame = 记过的所有段的并集（段滚出屏幕也不缩），
//     第 0 段记过才圆上角、最后一段记过才圆下角；
//   • 滚动 / 复用时只更新 frame，不拿掉、不重插、不藏；一条消息 1 秒以上没有可见分段且玻璃已经完全在表格可见区外才回收；
//   • 诊断 `bubble glass group creates= removes= live=`（建 / 收各前 6 次 + 每 50 次）。
static NSString *WCGBubbleGrpKeyFor(UIView *cell, id parent) {
    for (id vm in @[[cell respondsToSelector:@selector(viewModel)] ? ([(CommonMessageCellView *)cell viewModel] ?: [NSNull null]) : [NSNull null], parent ?: [NSNull null]]) {
        if (vm == [NSNull null]) continue;
        @try {
            id w = [vm respondsToSelector:@selector(messageWrap)] ? [(BaseMessageViewModel *)vm messageWrap] : nil;
            if (w && [w respondsToSelector:@selector(m_uiMesLocalID)]) { unsigned int loc = [(CMessageWrap *)w m_uiMesLocalID]; if (loc) return [NSString stringWithFormat:@"L%u", loc]; }
        } @catch (__unused NSException *e) {}
    }
    return [NSString stringWithFormat:@"P%p", (__bridge void *)parent];
}
static int gWCGBubbleGrpCreates = 0, gWCGBubbleGrpRemoves = 0, gWCGBubbleGrpReuses = 0;
static void WCGBubbleGrpLog(UITableView *tv, NSString *what) {
    int tot = gWCGBubbleGrpCreates + gWCGBubbleGrpRemoves + gWCGBubbleGrpReuses;
    if (tot > 12 && tot % 50) return;
    NSMutableDictionary *tbl = objc_getAssociatedObject(tv, &kWCGBubbleGrpTblKey);
    WCGDiagLog([NSString stringWithFormat:@"bubble glass group %@ creates=%d reuses=%d removes=%d live=%lu", what, gWCGBubbleGrpCreates, gWCGBubbleGrpReuses, gWCGBubbleGrpRemoves, (unsigned long)tbl.count]);
}
// ================= 0.1-2f 第 3 项：长消息整条玻璃压在所有 cell 下面 =================
// 截图 IMG_2851：长消息整块玻璃盖在字上面（字完全看不见）。0.1-2e 把玻璃直接插在表格里 backgroundView 上面，可表格之后新加 / 复用的 cell
// 会排到它下面（推断：UITableView 加 cell 时不保证在我们的视图上面）。现在：
//   • 表格里一个我们的容器（tag 9490，0×0、不裁剪、不接触摸），所有长消息玻璃都是它的子视图（坐标照旧是表格坐标）；
//   • 每次表格布局（滚动每帧，WCGBubbleGroupTick）和每次更新都核对：容器紧贴 backgroundView 上面（没有 backgroundView 就在最底下），
//     不是就挪回去；没有看得见的 backgroundView 时容器图层 zPosition −1（不管顺序都在 cell 下面）；
//   • 挪完还有 cell 在它下面（核对失败）→ 这张表改用每段一块玻璃（接缝处直角，看起来还是一整条），诊断 `bubble glass group z fail -> per-segment`；
//   • 回收的玻璃进这张表的复用池（最多 4 块，藏着），新的一条先从池里拿，不再新建（诊断 creates / reuses 分开记）；
//     回收条件放宽：1 秒没见且离可见区超过一屏高（或这张表记着的超过 12 条）。
static char kWCGBubbleGrpHostKey;   // 表格上：容器
static char kWCGBubbleGrpPoolKey;   // 表格上：复用池（NSMutableArray）
static char kWCGBubbleGrpZFailKey;  // 表格上：@YES = 压不到 cell 下面，改每段一块
static BOOL WCGBubbleGrpSink(UITableView *tv, UIView *h) {
    UIView *bgv = tv.backgroundView;
    BOOL hasBg = bgv && bgv.superview == tv;
    if (h.superview != tv) { if (hasBg) [tv insertSubview:h aboveSubview:bgv]; else [tv insertSubview:h atIndex:0]; }
    NSArray *subs = tv.subviews;
    NSUInteger hi = [subs indexOfObject:h];
    NSUInteger want = hasBg ? [subs indexOfObject:bgv] + 1 : 0;
    if (hasBg && hi < want) want--;   // h 在 bgv 下面时，挪走 h 后 bgv 的位置少 1
    if (hi != want) { if (hasBg) [tv insertSubview:h aboveSubview:bgv]; else [tv sendSubviewToBack:h]; }
    CGFloat z = (!hasBg || bgv.hidden || bgv.alpha < 0.01) ? -1 : 0;
    if (h.layer.zPosition != z) h.layer.zPosition = z;
    // 核对：没有 cell 在它下面
    subs = tv.subviews;
    hi = [subs indexOfObject:h];
    for (NSUInteger i = 0; i < hi && i < subs.count; i++) if ([subs[i] isKindOfClass:[UITableViewCell class]] && h.layer.zPosition >= ((UIView *)subs[i]).layer.zPosition) return NO;
    return YES;
}
static UIView *WCGBubbleGrpHost(UITableView *tv) {
    UIView *h = objc_getAssociatedObject(tv, &kWCGBubbleGrpHostKey);
    if (!h) {
        h = [[UIView alloc] initWithFrame:CGRectZero];
        h.tag = kWCGTagBubbleGrpHost; h.userInteractionEnabled = NO; h.clipsToBounds = NO; h.backgroundColor = nil;
        objc_setAssociatedObject(tv, &kWCGBubbleGrpHostKey, h, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!WCGBubbleGrpSink(tv, h) && !objc_getAssociatedObject(tv, &kWCGBubbleGrpZFailKey)) {
        objc_setAssociatedObject(tv, &kWCGBubbleGrpZFailKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGDiagLog(@"bubble glass group z fail -> per-segment");
    }
    return h;
}
static BOOL WCGBubbleGrpZFailed(UITableView *tv) { return tv && objc_getAssociatedObject(tv, &kWCGBubbleGrpZFailKey) != nil; }
static void WCGBubbleGrpRecycle(UITableView *tv, UIVisualEffectView *g) {
    if (!g) return;
    NSMutableArray *pool = objc_getAssociatedObject(tv, &kWCGBubbleGrpPoolKey);
    if (!pool) { pool = [NSMutableArray array]; objc_setAssociatedObject(tv, &kWCGBubbleGrpPoolKey, pool, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (pool.count < 4) { g.hidden = YES; [pool addObject:g]; }
    else [g removeFromSuperview];
}
// ================= 0.1-2s 第 3 项：整条玻璃到位之前不藏分段的原气泡 =================
// 设备：打开聊天时长消息（分段 cell）一块气泡都没有，滚一下才出来。原因（推断）：分段 cell 第一次布局时还不在 tv.visibleCells 里 → 整条玻璃没建 / frame 没算，
//   可这段的原气泡图已经 alpha 0 了。现在：分段要藏的原气泡块先记在 cell 上（kWCGBubbleGrpPiecesKey），只有整条玻璃在容器里、没藏、frame 有限且非空，
//   并且这段算进了它的 segs，才藏；否则把这段原气泡露出来。WCGBubbleGrpUpdate 每次算完对它数到的每段统一藏 / 露。
//   另外聊天页 viewDidAppear 和这张表第一次有分段玻璃后的那次布局各补一次（dispatch_async 主线程）：可见分段 cell 重新走 WCGBubbleApplyEx + Tick。
//   诊断（变了才记）：`bubble glass group first=0|1 hidden=0|1 frame=valid|invalid pass=cell|tick|appear|layout`（first = 这次刚建 / 从池里拿）。
static char kWCGBubbleGrpPiecesKey;   // 分段 cell 上：NSHashTable（weak）这段要藏的原气泡块
static NSString *gWCGBubbleGrpPass = @"cell";
static void WCGBubbleGrpPiecesShow(UIView *mc, BOOL hide) {
    NSHashTable *pc = objc_getAssociatedObject(mc, &kWCGBubbleGrpPiecesKey);
    NSHashTable *hid = WCGBubbleHiddenSet(mc);
    if (hide) {
        for (UIView *p in pc.allObjects) { if (p.alpha > 0.001) p.alpha = 0; [hid addObject:p]; }
    } else {
        for (UIView *v in hid.allObjects) if (v.alpha < 1) v.alpha = 1;
        [hid removeAllObjects];
    }
}
static BOOL WCGBubbleGrpFrameValid(CGRect u) {
    return !CGRectIsNull(u) && isfinite(u.origin.x) && isfinite(u.origin.y) && isfinite(u.size.width) && isfinite(u.size.height) && u.size.width >= 1 && u.size.height >= 1;
}
// 返回：玻璃到位（frame 有效）且 askCell 是这次数到的分段之一（askCell nil = 只看玻璃到位）
static BOOL WCGBubbleGrpUpdate(UITableView *tv, id key, UIView *askCell) {
    NSMutableDictionary *tbl = objc_getAssociatedObject(tv, &kWCGBubbleGrpTblKey);
    NSMutableDictionary *ent = tbl[key];
    UIVisualEffectView *g = ent[@"g"];
    NSInteger n = 0, dup = 0;
    NSDictionary *info = nil;
    NSMutableArray *counted = [NSMutableArray array];
    for (UITableViewCell *tc in tv.visibleCells) {
        UIView *mc = WCGBubbleMsgCellIn(tc.contentView);
        NSDictionary *e = mc ? objc_getAssociatedObject(mc, &kWCGBubbleGrpKey) : nil;
        if (!e || ![e[@"k"] isEqual:key] || !mc.window || tc.hidden) continue;
        UIView *own = objc_getAssociatedObject(mc, &kWCGBubbleGlassKey);
        if (own.superview) dup++;
        if (!ent) {
            ent = [@{@"segs": [NSMutableDictionary dictionary]} mutableCopy];
            if (!tbl) { tbl = [NSMutableDictionary dictionary]; objc_setAssociatedObject(tv, &kWCGBubbleGrpTblKey, tbl, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            tbl[key] = ent;
        }
        NSMutableDictionary *sg = ent[@"segs"];
        CGRect nr = [mc convertRect:[e[@"r"] CGRectValue] toView:tv];
        NSValue *pv = sg[e[@"i"]];
        if (pv && !n && fabs(pv.CGRectValue.origin.y - nr.origin.y) > 0.5) {   // 整条消息在表格里挪了（上面插了消息）：没看见的段一起挪
            CGFloat dy = nr.origin.y - pv.CGRectValue.origin.y;
            for (NSNumber *i in [sg allKeys]) sg[i] = [NSValue valueWithCGRect:CGRectOffset([sg[i] CGRectValue], 0, dy)];
        }
        sg[e[@"i"]] = [NSValue valueWithCGRect:nr];
        n++; info = e;
        [counted addObject:mc];
    }
    if (!ent) return NO;
    CFTimeInterval now = CACurrentMediaTime();
    if (!n) {   // 没有可见分段：不动它；1 秒以上没见、并且完全在可见区外才回收
        CFTimeInterval seen = [ent[@"seen"] doubleValue];
        CGRect near = CGRectInset(tv.bounds, 0, -tv.bounds.size.height);   // 0.1-2f：离可见区一屏以内的先留着
        if (now - seen > 1.0 && (!g || !CGRectIntersectsRect(g.frame, near) || tbl.count > 12)) {
            WCGBubbleGrpRecycle(tv, g);   // 0.1-2f：进复用池
            [tbl removeObjectForKey:key];
            if (g) { gWCGBubbleGrpRemoves++; WCGBubbleGrpLog(tv, @"recycle"); }
        }
        return NO;
    }
    ent[@"seen"] = @(now);
    ent[@"n"] = info[@"n"]; ent[@"rad"] = info[@"rad"];
    BOOL dark = [info[@"d"] boolValue];
    NSString *sig = [NSString stringWithFormat:@"%d|%lld", dark, gWCGPrefGen];   // 0.1-2e：我的 / 对方的玻璃一样，签名不含 self
    if (g && ![g.accessibilityIdentifier isEqualToString:sig]) {   // 深浅色 / 设置变了：换效果，不换视图
        UIVisualEffectView *ng = WCGBubbleGlassMake(nil, NULL);
        g.effect = ng.effect;
        g.accessibilityIdentifier = sig;
    }
    BOOL first = (g == nil);
    if (!g) {
        NSMutableArray *pool = objc_getAssociatedObject(tv, &kWCGBubbleGrpPoolKey);
        g = pool.lastObject;
        if (g) {   // 0.1-2f：先从复用池拿
            [pool removeLastObject];
            if (![g.accessibilityIdentifier isEqualToString:sig]) { g.effect = WCGBubbleGlassMake(nil, NULL).effect; g.accessibilityIdentifier = sig; }
            gWCGBubbleGrpReuses++;
            ent[@"g"] = g;
            WCGBubbleGrpLog(tv, @"reuse");
        } else {
            NSString *via = nil;
            g = WCGBubbleGlassMake(WCGBubbleGlassTint([info[@"s"] boolValue], dark), &via);
            g.accessibilityIdentifier = sig;
            ent[@"g"] = g;
            gWCGBubbleGrpCreates++;
            WCGBubbleGrpLog(tv, @"create");
        }
    }
    UIView *gh = WCGBubbleGrpHost(tv);   // 0.1-2f 第 3 项：玻璃在容器里，容器压在所有 cell 下面
    if (g.superview != gh) [gh addSubview:g];
    if (g.hidden) g.hidden = NO;
    if (g.alpha < 1) g.alpha = 1;
    NSDictionary *segs = ent[@"segs"];
    CGRect u = CGRectNull;
    NSInteger minI = NSIntegerMax, maxI = -1;
    for (NSNumber *i in segs) { CGRect r = [segs[i] CGRectValue]; u = CGRectIsNull(u) ? r : CGRectUnion(u, r); minI = MIN(minI, i.integerValue); maxI = MAX(maxI, i.integerValue); }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    WCGSetFrameIfNeeded(g, u);
    NSInteger cnt = [info[@"n"] integerValue];
    CACornerMask corners = 0;
    if (minI == 0) corners |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    if (maxI == cnt - 1) corners |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    CGFloat rad = MIN([info[@"rad"] doubleValue], u.size.height / 2.0);
    CACornerMask all = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    CGFloat cr = corners ? rad : 0;
    if (fabs(g.layer.cornerRadius - cr) > 0.01) g.layer.cornerRadius = cr;
    if (g.layer.maskedCorners != (corners ?: all)) g.layer.maskedCorners = corners ?: all;
    [CATransaction commit];
    // 0.1-2s：玻璃到位才藏数到的各段原气泡，否则露出来
    BOOL valid = g.superview == gh && !g.hidden && g.alpha > 0.01 && WCGBubbleGrpFrameValid(u) && WCGBubbleGrpFrameValid(g.frame);
    for (UIView *mc in counted) WCGBubbleGrpPiecesShow(mc, valid);
    WCGDiagOnChange([NSString stringWithFormat:@"bubble glass group first=%d hidden=%d frame=%@ pass=%@", first, valid, valid ? @"valid" : @"invalid", gWCGBubbleGrpPass],
                    [NSString stringWithFormat:@"bubble glass group first=%d hidden=%d frame=%@ pass=%@ key=%@ u=%@ segs=%ld/%ld", first, valid, valid ? @"valid" : @"invalid", gWCGBubbleGrpPass, key, NSStringFromCGRect(u), (long)n, (long)cnt]);
    static int logN = 0;
    static CFTimeInterval lastG = 0;
    if (logN < 4 || (dup && logN < 12) || now - lastG > 5) {   // 0.1-2f：另外 5 秒最多一行（诊断环满了前几行会被挤掉）
        logN++; lastG = now;
        NSUInteger tags = 0;
        for (UIView *x in gh.subviews) if (x.tag == kWCGTagBubbleGlass && !x.hidden) tags++;
        NSUInteger hi = [tv.subviews indexOfObject:gh], mc = NSNotFound;
        for (NSUInteger i = 0; i < tv.subviews.count; i++) if ([tv.subviews[i] isKindOfClass:[UITableViewCell class]]) { mc = i; break; }
        WCGDiagLog([NSString stringWithFormat:@"bubble glass group key=%@ segs=%ld/%ld known=%lu frame=%@ tblGlass=%lu perCellDup=%ld hostIdx=%ld firstCellIdx=%ld z=%.0f", key, (long)n, (long)cnt, (unsigned long)segs.count, NSStringFromCGRect(u), (unsigned long)tags, (long)dup,
            hi == NSNotFound ? -1L : (long)hi, mc == NSNotFound ? -1L : (long)mc, gh.layer.zPosition]);
    }
    return valid && (!askCell || [counted containsObject:askCell]);
}
// 表格每次布局（滚动）调：有分段玻璃的表格才做事
void WCGBubbleGroupTick(UITableView *tv) {
    NSMutableDictionary *tbl = objc_getAssociatedObject(tv, &kWCGBubbleGrpTblKey);
    if (!tbl.count) return;
    if (!WCGBubbleGlassEnabled()) { for (NSDictionary *e in tbl.allValues) [(UIView *)e[@"g"] removeFromSuperview]; gWCGBubbleGrpRemoves += (int)tbl.count; [tbl removeAllObjects];
        for (UIView *x in (NSArray *)objc_getAssociatedObject(tv, &kWCGBubbleGrpPoolKey)) [x removeFromSuperview];
        objc_setAssociatedObject(tv, &kWCGBubbleGrpPoolKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    UIView *gh = objc_getAssociatedObject(tv, &kWCGBubbleGrpHostKey);
    if (gh) WCGBubbleGrpHost(tv);   // 0.1-2f：每次表格布局核对容器还在 cell 下面
    NSString *op = gWCGBubbleGrpPass;
    if ([op isEqualToString:@"cell"]) gWCGBubbleGrpPass = @"tick";
    for (id k in [tbl allKeys]) WCGBubbleGrpUpdate(tv, k, nil);
    gWCGBubbleGrpPass = op;
    // 0.1-2s：这张表第一次有分段玻璃的那次布局之后补一次（布局完了、cell 都进 visibleCells 了）
    static char kFirstKey;
    if (!objc_getAssociatedObject(tv, &kFirstKey)) {
        objc_setAssociatedObject(tv, &kFirstKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UITableView *wtv = tv;
        dispatch_async(dispatch_get_main_queue(), ^{ UITableView *t = wtv; if (t) WCGBubbleGroupRepass(t, @"layout"); });
    }
}
// 0.1-2s：可见的分段文字 cell 重新走一遍（重新记段区 / 建玻璃 / 按玻璃是否到位藏原气泡），再 Tick
void WCGBubbleGroupRepass(UITableView *tv, NSString *why) {
    if (!tv.window || !WCGBubbleGlassEnabled()) return;
    static Class textCls = nil;
    if (!textCls) textCls = NSClassFromString(@"TextMessageCellView");
    NSString *op = gWCGBubbleGrpPass;
    gWCGBubbleGrpPass = why ?: @"repass";
    @try {
        for (UITableViewCell *tc in tv.visibleCells) {
            UIView *mc = WCGBubbleMsgCellIn(tc.contentView);
            if (mc && textCls && [mc isKindOfClass:textCls]) WCGBubbleApplyEx(mc, NO);
        }
        WCGBubbleGroupTick(tv);
    } @catch (__unused NSException *e) {}
    gWCGBubbleGrpPass = op;
}
void WCGBubbleGroupRepassChat(UIViewController *chatVC) {
    UITableView *tv = chatVC.isViewLoaded ? WCGFindTableView(chatVC.view) : nil;
    if (tv) WCGBubbleGroupRepass(tv, @"appear");
}
// cell 不再是分段玻璃（复用 / 关掉 / 不是分段）：拿掉记录，更新原来那组
static void WCGBubbleGrpLeave(UIView *cell) {
    NSDictionary *e = objc_getAssociatedObject(cell, &kWCGBubbleGrpKey);
    if (!e) return;
    objc_setAssociatedObject(cell, &kWCGBubbleGrpKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UITableView *tv = WCGTableAbove(cell);
    if (tv) WCGBubbleGrpUpdate(tv, e[@"k"], nil);
}
// ================= 0.1-2c 第 8 项：文件消息卡片也换液态玻璃（同一个开关 tag 63）=================
// 类：名字含 AppFile 的 cell（设备诊断里见过 AppFileMessageCellView，CommonMessageCellView 子类）。卡片：getBgImageView（核对，有图、≥ 40×30）
// → 藏掉（alpha 0），玻璃 = 它的 frame 去掉尖角那侧；没有气泡图就找 cell 里最大的、有不透明底色、≥ 150×50 的视图当卡片：底色清掉、borderWidth 0，
// 玻璃垫在它下面同样大小。只有一块（同 cell 上的 kWCGBubbleGlassKey），圆角 = 「气泡圆角」，不染色（卡片字是微信原色，浅色黑字 / 深色白字都看得清）。
// 原值（alpha / 底色 / 边框）记在 cell 上，关掉换回。诊断 `bubble glass file cls= via= frame=`、第一次记 `bubble glass file tree`。
static char kWCGBubbleFileKey;   // cell 上：NSMapTable 视图 → @{a, c, bw}
static void WCGBubbleFileRestore(UIView *cell) {
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGBubbleFileKey);
    WCGBubbleGlassRemove(cell);
    if (!m) return;
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        NSDictionary *d = [m objectForKey:x];
        WCGPinInvisible(x, NO);   // 0.1-2f：钉隐身的先解
        x.alpha = [d[@"a"] doubleValue];
        id c = d[@"c"]; x.backgroundColor = [c isKindOfClass:[UIColor class]] ? c : nil;
        x.layer.borderWidth = [d[@"bw"] doubleValue];
    }
    objc_setAssociatedObject(cell, &kWCGBubbleFileKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGBubbleFileSave(NSMapTable *m, UIView *x) {
    if ([m objectForKey:x]) return;
    [m setObject:@{@"a": @(x.alpha), @"c": x.backgroundColor ?: [NSNull null], @"bw": @(x.layer.borderWidth)} forKey:x];
}
static void WCGBubbleFileDump(UIView *cell) {
    static BOOL logged = NO;
    if (logged) return;
    logged = YES;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"bubble glass file tree cls=%@ frame=%@:", NSStringFromClass([cell class]), NSStringFromCGRect(cell.frame)];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[cell, @0]];
    int n = 0;
    while (st.count && n < 40 && ms.length < 3500) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != cell) {
            n++;
            CGFloat r = 0, g = 0, b = 0, a = 0;
            if (x.backgroundColor) [x.backgroundColor getRed:&r green:&g blue:&b alpha:&a];
            [ms appendFormat:@"\n  %*s%@%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:cell]), x.hidden ? @" H" : @"",
                a > 0.01 ? [NSString stringWithFormat:@" bg=%02X%02X%02X/%.2f", (int)(r * 255), (int)(g * 255), (int)(b * 255), a] : @"",
                x.layer.borderWidth > 0 ? [NSString stringWithFormat:@" bw=%.1f", x.layer.borderWidth] : @"", [x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image ? @" img" : @""];
        }
        if (d < 4) for (UIView *c in [x.subviews reverseObjectEnumerator]) [st addObject:@[c, @(d + 1)]];
    }
    WCGDiagLog(ms);
}
static void WCGBubbleFileApply(UIView *cell) {
    if (!WCGBubbleGlassEnabled()) { WCGBubbleFileRestore(cell); return; }
    if (!cell.window || cell.bounds.size.height < 20) return;
    WCGBubbleFileDump(cell);
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGBubbleFileKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(cell, &kWCGBubbleFileKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    BOOL isSender = NO;
    @try { id vm = [(CommonMessageCellView *)cell viewModel]; if (vm) isSender = [(BaseMessageViewModel *)vm isSender]; } @catch (__unused id e) {}
    BOOL dark = (cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    // 0.1-2f 第 5 项：截图 IMG_2852 文件消息还是白卡片；诊断 `bubble glass file no card cls=AppFileMessageCellView`，树：
    //   UIView{65,18,275,81.7} > [YYAsyncImageView{60,18,280,81.7}（气泡底图，带尖角）, AppFileMessageCellContentView{65,18,275,81.7}, YYAsyncImageView H]
    // YYAsyncImageView 不是 UIImageView（0.1-2c 只认 UIImageView + image），也没有底色 → 认不到。现在：
    //   • 内容视图 = 类名含 ContentView、≥ 150×50 的视图（4 层内，最大的）；底图 = 它的兄弟里类名含 ImageView、看得见（或我们钉过）、和它重合 ≥ 80% 的；
    //     底图 WCGPinInvisible（微信再设 alpha / hidden 也出不来，关掉解钉换回）；玻璃 = 内容视图的区（不带尖角），圆角 = 气泡圆角，插在最底下那块底图下面；
    //   • 没有内容视图再走老路（getBgImageView：任何 UIView ≥ 40×30，钉隐身；最后才找不透明底色的卡片）。
    UIView *card = nil;
    CGRect r = CGRectNull;
    NSString *via = nil;
    {
        UIView *cv = nil;
        CGFloat best = 0;
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 200) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != cell && !x.hidden && WCGClassNameHas([x class], @"ContentView", 0)) {
                CGSize z = x.bounds.size;
                if (z.width >= 150 && z.height >= 50 && z.width * z.height > best) { best = z.width * z.height; cv = x; }
            }
            if (d < 4) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
        if (cv.superview) {
            CGRect cr = cv.frame;
            UIView *low = nil;
            NSUInteger n = 0;
            for (UIView *sib in cv.superview.subviews) {
                if (sib == cv || sib.tag == kWCGTagBubbleGlass) continue;
                if (!WCGClassNameHas([sib class], @"ImageView", 0)) continue;
                BOOL ours = [m objectForKey:sib] != nil;
                if (!ours && (sib.hidden || sib.alpha < 0.01)) continue;
                CGRect in = CGRectIntersection(sib.frame, cr);
                if (CGRectIsNull(in) || in.size.width * in.size.height < cr.size.width * cr.size.height * 0.8) continue;
                WCGBubbleFileSave(m, sib);
                if (!WCGPinIsInvisible(sib) && !WCGPinInvisible(sib, YES) && sib.alpha > 0.001) sib.alpha = 0;
                if (!low || [cv.superview.subviews indexOfObject:sib] < [cv.superview.subviews indexOfObject:low]) low = sib;
                n++;
            }
            if (n) {
                card = low; via = [NSString stringWithFormat:@"content:%@ bg=%lu", NSStringFromClass([cv class]), (unsigned long)n];
                r = [cv.superview convertRect:cr toView:cell];
            }
        }
    }
    UIView *bg = nil;
    if (!card) { @try { if ([cell respondsToSelector:@selector(getBgImageView)]) bg = [(CommonMessageCellView *)cell getBgImageView]; } @catch (__unused id e) { bg = nil; } }
    if (!card && [bg isKindOfClass:[UIView class]] && bg.superview && bg.bounds.size.width >= 40 && bg.bounds.size.height >= 30 && (!bg.hidden || [m objectForKey:bg])) {
        card = bg; via = @"bgimg";
        CGRect u = [bg convertRect:bg.bounds toView:cell];
        r = isSender ? CGRectMake(u.origin.x, u.origin.y, u.size.width - kWCGBubbleTail, u.size.height) : CGRectMake(u.origin.x + kWCGBubbleTail, u.origin.y, u.size.width - kWCGBubbleTail, u.size.height);
        WCGBubbleFileSave(m, bg);
        if (!WCGPinIsInvisible(bg) && !WCGPinInvisible(bg, YES) && bg.alpha > 0.001) bg.alpha = 0;
    } else if (!card) {
        // 最大的有不透明底色的视图当卡片（以前清过底的也认：记录里有）
        CGFloat best = 0;
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 200) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != cell && !x.hidden && x.tag != kWCGTagBubbleGlass && !WCGClassNameHas([x class], @"Head", 0)) {
                BOOL opaque = x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.5;
                CGSize z = x.bounds.size;
                if ((opaque || [m objectForKey:x]) && z.width >= 150 && z.height >= 50 && z.width * z.height > best) { best = z.width * z.height; card = x; }
            }
            if (d < 4) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
        if (card) {
            via = @"card";
            r = [card convertRect:card.bounds toView:cell];
            WCGBubbleFileSave(m, card);
            if (WCGColorVisible(card.backgroundColor)) card.backgroundColor = [UIColor clearColor];
            if (card.layer.borderWidth > 0) card.layer.borderWidth = 0;
        }
    }
    static CFTimeInterval lastF = 0;   // 0.1-2f：两行日志都改成 5 秒最多一行（诊断环满了前几行会被挤掉）
    CFTimeInterval nowF = CACurrentMediaTime();
    if (!card || CGRectIsNull(r)) { if (nowF - lastF > 5) { lastF = nowF; WCGDiagLog([NSString stringWithFormat:@"bubble glass file no card cls=%@", NSStringFromClass([cell class])]); } return; }
    CGFloat rad = MIN(WCGBubbleCornerRadius(), r.size.height / 2.0);
    CACornerMask all = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    @try { WCGBubbleGlassPlace(cell, card.superview, card.layer, r, rad, all, NO, dark); } @catch (__unused NSException *e) {}   // 不染色（isSender 传 NO）
    [CATransaction commit];
    if (nowF - lastF > 5) { lastF = nowF; WCGDiagLog([NSString stringWithFormat:@"bubble glass file cls=%@ via=%@ cardCls=%@ frame=%@ self=%d", NSStringFromClass([cell class]), via, NSStringFromClass([card class]), NSStringFromCGRect(r), isSender]); }
}
void WCGBubbleApply(UIView *cell) { WCGBubbleApplyEx(cell, YES); }
// ================= 0.1-2s 第 4 项：一次性诊断：自己的文字气泡被切（IMG_2923「这是啥」右边被切，诊断里没线索）=================
// 自己（side=R）的文字 cell：气泡区（getBgImageView）、正文（WCGBubbleRichOf）、正文要的宽（sizeThatFits:(10000, 高)，RichTextView 可能回 0 → 不用来判）。
// 判被切：气泡宽 < 要的宽；正文超出气泡区；正文要的宽 > 自己宽；正文 / 气泡往上到表格 cell 之间有 clipsToBounds / masksToBounds 的祖先没包住它们。
// 每个 cell 类：被切的记一次 `own clip cls= cell= bubble= text= clipAncestor=`，没切的第一次记一行 `own clip ok cls=`；每类最多核对 300 次。
// 只读，不改任何 frame（核对过：消息时间只加 / 挪自己的标签，气泡文字颜色只走 RichTextView 颜色槽 + setNeedsDisplay，都不写气泡 / 正文 frame）。
static void WCGOwnClipDiag(UIView *cell) {
    static NSMutableDictionary *st = nil;   // 类名 → @[已记被切, 已记 ok, 核对次数]
    if (!st) st = [NSMutableDictionary dictionary];
    NSString *cn = NSStringFromClass([cell class]);
    NSArray *e = st[cn] ?: @[@NO, @NO, @0];
    if ([e[0] boolValue] || [e[2] integerValue] >= 300) return;
    if (!WCGMsgCellIsSender(cell) || !cell.window) return;
    UIView *rich = WCGBubbleRichOf(cell);
    if (!rich || rich.hidden || ![rich isDescendantOfView:cell]) return;
    NSString *bvia = nil;
    CGRect bub = WCGMsgCellBubbleRectEx(cell, &bvia);
    if (CGRectIsNull(bub) || CGRectIsEmpty(bub)) return;
    CGRect tf = [rich convertRect:rich.bounds toView:cell];
    CGSize need = CGSizeZero;
    @try { need = [rich sizeThatFits:CGSizeMake(10000, MAX(rich.bounds.size.height, 1))]; } @catch (__unused NSException *ex) { need = CGSizeZero; }
    BOOL needOK = need.width > 1 && need.width < 10000;
    NSMutableArray *why = [NSMutableArray array];
    if (needOK && bub.size.width < need.width) [why addObject:@"bubble<need"];
    if (needOK && need.width > rich.bounds.size.width + 1) [why addObject:@"text<need"];
    if (!CGRectContainsRect(CGRectInset(bub, -1, -1), tf)) [why addObject:@"textOutsideBubble"];
    NSString *clipA = @"-";
    UIView *stop = nil;
    for (UIView *x = cell; x; x = x.superview) if ([x isKindOfClass:[UITableViewCell class]]) { stop = x; break; }
    for (UIView *x = rich.superview; x; x = x.superview) {
        if (x.clipsToBounds || x.layer.masksToBounds) {
            CGRect xb = [x convertRect:x.bounds toView:cell];
            BOOL cutT = !CGRectContainsRect(CGRectInset(xb, -0.5, -0.5), tf), cutB = !CGRectContainsRect(CGRectInset(xb, -0.5, -0.5), bub);
            if (cutT || cutB) { clipA = [NSString stringWithFormat:@"%@%@(%@%@)", NSStringFromClass([x class]), NSStringFromCGRect(xb), cutT ? @"T" : @"", cutB ? @"B" : @""]; [why addObject:@"clipAncestor"]; break; }
        }
        if (x == stop) break;
    }
    BOOL clipped = why.count > 0;
    if (clipped || ![e[1] boolValue]) {
        WCGDiagLog([NSString stringWithFormat:@"own clip%@ cls=%@ cell=%@ bubble=%@(%@) text=%@ need=%.1fx%.1f textCls=%@ clipAncestor=%@ why=%@", clipped ? @"" : @" ok", cn, NSStringFromCGRect(cell.frame),
            NSStringFromCGRect(bub), bvia ?: @"-", NSStringFromCGRect(tf), need.width, need.height, NSStringFromClass([rich class]), clipA, clipped ? [why componentsJoinedByString:@","] : @"-"]);
    }
    st[cn] = @[@([e[0] boolValue] || clipped), @YES, @([e[2] integerValue] + 1)];
}
static void WCGBubbleApplyEx(UIView *cell, __unused BOOL propagate) {
    static Class textCls = nil;
    if (!textCls) textCls = NSClassFromString(@"TextMessageCellView");
    // 0.1-2c：文件消息卡片
    if (WCGClassNameHas([cell class], @"AppFile", 0)) { @try { WCGBubbleFileApply(cell); } @catch (__unused NSException *e) {} return; }
    if (!textCls || ![cell isKindOfClass:textCls]) return;
    @try { WCGBubbleTextSync(cell); } @catch (__unused NSException *e) {}   // 0.1-2f 第 4 项：文字颜色最先做，不管玻璃 / 圆角开没开
    @try { WCGOwnClipDiag(cell); } @catch (__unused NSException *e) {}   // 0.1-2s 第 4 项：一次性诊断（只读）
    BOOL glass = WCGBubbleGlassEnabled();   // 0.1-2b：玻璃优先于圆角色块
    if (!WCGRoundBubbleEnabled() && !glass) { WCGBubbleRestore(cell); return; }
    UIImageView *bg = nil;
    @try { bg = [(CommonMessageCellView *)cell getBgImageView]; } @catch (__unused id e) { return; }
    if (![bg isKindOfClass:[UIImageView class]] || !bg.superview || CGRectIsEmpty(bg.bounds)) return;
    UIImage *bgImage = bg.image;
    CGRect bgF = [bg convertRect:bg.bounds toView:cell];
    // 找同一个气泡的所有图片块：图片视图、横向和 bg 重合 ≥80%、不在文字视图里面。
    NSMutableArray<UIImageView *> *pieces = [NSMutableArray arrayWithObject:bg];
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:cell];
    while (stack.count) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        for (UIView *sub in v.subviews) {
            if ([sub isKindOfClass:[UITextView class]] || WCGClassNameHas([sub class], @"RichText", 0)) continue;
            if (sub != bg && [sub isKindOfClass:[UIImageView class]] && ((UIImageView *)sub).image) {
                CGRect f = [sub convertRect:sub.bounds toView:cell];
                CGFloat overlap = MIN(CGRectGetMaxX(f), CGRectGetMaxX(bgF)) - MAX(CGRectGetMinX(f), CGRectGetMinX(bgF));
                if (overlap >= bgF.size.width * 0.8 && f.size.width <= bgF.size.width * 1.2) [pieces addObject:(UIImageView *)sub];
            }
            [stack addObject:sub];
        }
    }
    // 只并入和气泡上下相连（缝隙 ≤2pt）的块，引用消息那种分开的灰框不算。
    NSMutableArray<UIImageView *> *cands = [pieces mutableCopy];
    [cands removeObject:bg];
    [pieces removeAllObjects];
    [pieces addObject:bg];
    CGRect u = bgF;
    BOOL grew = YES;
    while (grew) {
        grew = NO;
        for (UIImageView *p in [cands copy]) {
            CGRect f = [p convertRect:p.bounds toView:cell];
            if (CGRectGetMinY(f) <= CGRectGetMaxY(u) + 2 && CGRectGetMaxY(f) >= CGRectGetMinY(u) - 2) {
                u = CGRectUnion(u, f);
                [pieces addObject:p];
                [cands removeObject:p];
                grew = YES;
            }
        }
    }
    if (u.size.width < 2 * kWCGBubbleTail + 4 || u.size.height < 8) return;
    BOOL isSender = NO;
    @try {
        id vm = [(CommonMessageCellView *)cell viewModel];
        if (vm) isSender = [(BaseMessageViewModel *)vm isSender];
    } @catch (__unused id e) {}
    BOOL dark = (cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *color = WCGBubbleCustomColor(isSender, dark) ?: WCGImageCenterColor(bgImage);
    if (!color && !glass) return;
    CGRect r = isSender ? CGRectMake(u.origin.x, u.origin.y, u.size.width - kWCGBubbleTail, u.size.height)
                        : CGRectMake(u.origin.x + kWCGBubbleTail, u.origin.y, u.size.width - kWCGBubbleTail, u.size.height);
    NSInteger sIdx = -1, sCount = 0, sRaw = -1;
    NSInteger pos = WCGBubbleSplitPos(cell, &sIdx, &sCount, &sRaw);
    BOOL joinUp = (pos == 2 || pos == 3);     // 不知道位置（-1）就当整条处理
    BOOL joinDown = (pos == 1 || pos == 2);
    CACornerMask corners = 0;
    if (!joinUp) corners |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    if (!joinDown) corners |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    CGRect drawR = r;
    if (joinUp) { drawR.origin.y -= 1; drawR.size.height += 1; }
    if (joinDown) { drawR.size.height += 1; }
    CGFloat rad = MIN(WCGBubbleCornerRadius(), (joinUp || joinDown) ? r.size.height : r.size.height / 2.0);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CALayer *fill = objc_getAssociatedObject(cell, &kWCGBubbleFillKey);
    UIView *host = bg.superview;
    if (glass) {
        // 0.1-2b：玻璃：拿掉圆角色块，插玻璃
        if (fill) { [fill removeFromSuperlayer]; objc_setAssociatedObject(cell, &kWCGBubbleFillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        CALayer *low = bg.layer;
        NSUInteger lowI = [host.layer.sublayers indexOfObject:bg.layer];
        for (UIImageView *p in pieces) {
            if (p.superview != host) continue;
            NSUInteger idx = [host.layer.sublayers indexOfObject:p.layer];
            if (idx < lowI) { lowI = idx; low = p.layer; }
        }
        BOOL grpWait = NO;   // 0.1-2s：分段玻璃还没到位 → 这段原气泡先露着
        // 0.1-2c：分段消息：整条一块玻璃（放在表格里），这段不插自己的
        id parent = nil;
        if (pos >= 1 && pos <= 3) { @try { parent = WCGIvarObject([(CommonMessageCellView *)cell viewModel], "_parentModel"); } @catch (__unused NSException *e) { parent = nil; } }
        UITableView *gtv = parent && sIdx >= 0 && sCount > 1 ? WCGTableAbove(cell) : nil;
        if (gtv && !WCGBubbleGrpBlocked(cell, host) && !WCGBubbleGrpZFailed(gtv)) {   // 0.1-2f：压不到 cell 下面的表格改每段一块
            WCGBubbleGlassRemove(cell);
            NSString *key = WCGBubbleGrpKeyFor(cell, parent);   // 0.1-2e 第 5 项：按消息本地 ID
            NSDictionary *old = objc_getAssociatedObject(cell, &kWCGBubbleGrpKey);
            objc_setAssociatedObject(cell, &kWCGBubbleGrpKey, @{@"k": key, @"i": @(sIdx), @"n": @(sCount), @"r": [NSValue valueWithCGRect:r], @"s": @(isSender), @"d": @(dark), @"rad": @(WCGBubbleCornerRadius())}, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (old && ![old[@"k"] isEqual:key]) WCGBubbleGrpUpdate(gtv, old[@"k"], nil);
            // 0.1-2s：先把这段要藏的原气泡块记下；玻璃到位才藏（WCGBubbleGrpUpdate 里统一藏 / 露）
            NSHashTable *pc = [NSHashTable weakObjectsHashTable];
            for (UIImageView *p in pieces) [pc addObject:p];
            objc_setAssociatedObject(cell, &kWCGBubbleGrpPiecesKey, pc, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            BOOL ready = NO;
            @try { ready = WCGBubbleGrpUpdate(gtv, key, cell); } @catch (__unused NSException *e) { ready = NO; }
            grpWait = !ready;
        } else {
            if (gtv) { static int nb = 0; if (nb++ < 2) WCGDiagLog(@"bubble glass group blocked by opaque cell bg -> per-segment"); }
            WCGBubbleGrpLeave(cell);
            objc_setAssociatedObject(cell, &kWCGBubbleGrpPiecesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            @try { WCGBubbleGlassPlace(cell, host, low, drawR, rad, corners, isSender, dark); } @catch (__unused NSException *e) {}
        }
        [CATransaction commit];
        if (grpWait) {
            WCGBubbleGrpPiecesShow(cell, NO);
            WCGDiagOnChange([NSString stringWithFormat:@"bubble glass group first=- hidden=0 frame=notReady pass=%@", gWCGBubbleGrpPass], nil);
            return;
        }
        NSHashTable *hid = WCGBubbleHiddenSet(cell);
        for (UIView *v in hid.allObjects) if (![pieces containsObject:(UIImageView *)v]) v.alpha = 1;
        [hid removeAllObjects];
        for (UIImageView *p in pieces) { if (p.alpha > 0.001) p.alpha = 0; [hid addObject:p]; }
        return;
    }
    WCGBubbleGlassRemove(cell);   // 0.1-2b：只开圆角气泡
    WCGBubbleGrpLeave(cell);   // 0.1-2c
    if (!fill || fill.superlayer != host.layer) {
        [fill removeFromSuperlayer];
        fill = [CALayer layer];
        objc_setAssociatedObject(cell, &kWCGBubbleFillKey, fill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // 放在同层最底下那块气泡图的下面：原来气泡图在文字下面，这样文字一定在圆角底上面。
    CALayer *lowest = bg.layer;
    NSUInteger lowestIdx = [host.layer.sublayers indexOfObject:bg.layer];
    for (UIImageView *p in pieces) {
        if (p.superview != host) continue;
        NSUInteger idx = [host.layer.sublayers indexOfObject:p.layer];
        if (idx < lowestIdx) { lowestIdx = idx; lowest = p.layer; }
    }
    NSUInteger fillIdx = [host.layer.sublayers indexOfObject:fill];
    if (fill.superlayer != host.layer || fillIdx == NSNotFound || fillIdx > lowestIdx) {
        [host.layer insertSublayer:fill below:lowest];
    }
    fill.frame = [cell convertRect:drawR toView:host];
    fill.cornerRadius = corners ? rad : 0;
    fill.maskedCorners = corners ? corners : (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner);
    fill.backgroundColor = color.CGColor;
    [CATransaction commit];
    NSHashTable *hidden = WCGBubbleHiddenSet(cell);
    for (UIView *v in hidden.allObjects) if (![pieces containsObject:(UIImageView *)v]) v.alpha = 1;  // cell 复用后不再是气泡块的，恢复
    [hidden removeAllObjects];
    for (UIImageView *p in pieces) { p.alpha = 0; [hidden addObject:p]; }
}
void WCGBubbleRefreshVisible(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIViewController *chatVC = nil;
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (chatVC) break;
            }
            UITableView *tv = chatVC ? WCGFindTableView(chatVC.view) : nil;
            for (UITableViewCell *cell in tv.visibleCells) {
                NSMutableArray *stack = [NSMutableArray arrayWithObject:cell.contentView];
                while (stack.count) {
                    UIView *v = stack.lastObject; [stack removeLastObject];
                    if ([v isKindOfClass:%c(CommonMessageCellView)]) { WCGBubbleApply(v); continue; }
                    [stack addObjectsFromArray:v.subviews];
                }
            }
        } @catch (__unused id e) {}
    });
}
