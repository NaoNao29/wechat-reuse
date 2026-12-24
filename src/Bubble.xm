// WCGlow · Bubble
// 圆角气泡 + 气泡颜色
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。
// 0.1-2b：新开关 tag 63「气泡液态玻璃」（WCGBubbleGlassEnabled / WCGBubbleGlassPlace），挂在同一个 WCGBubbleApplyEx 里，玻璃优先于圆角色块。

#import "WCG.h"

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
static UIColor *WCGHexColor(NSString *hex);
static UIColor *WCGBubbleTextCustomRead(BOOL dark) {
    NSString *h = [[NSUserDefaults standardUserDefaults] stringForKey:dark ? kWCGKeyBubbleTextColorDark : kWCGKeyBubbleTextColorLight];
    return h.length ? WCGHexColor(h) : nil;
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
static UIColor *WCGHexColor(NSString *hex) {
    if (![hex hasPrefix:@"#"] || hex.length != 7) return nil;
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v]) return nil;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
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
    if ([v hasPrefix:@"#"]) return WCGHexColor(v);
    NSString *hex = WCGBubblePresetHex()[v];
    return hex ? WCGHexColor(hex) : nil;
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
    if ([light hasPrefix:@"#"]) { UIColor *c = WCGHexColor(light); return c ? WCGBubbleDimmed(c) : nil; }
    NSString *hex = WCGBubbleAutoDarkHex()[light];
    return hex ? WCGHexColor(hex) : nil;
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
    WCGBubbleTextColor(cell, NO, NO, NO);   // 0.1-2c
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
static UIColor *WCGBubbleGlassTint(BOOL isSelf, BOOL dark) {
    if (!isSelf) return nil;
    UIColor *c = WCGBubbleCustomColor(YES, dark) ?: WCGHexColor(dark ? @"#3EB575" : @"#95EC69");
    return [c colorWithAlphaComponent:dark ? 0.42 : 0.35];   // 0.1-2d：滑杆删掉，回到 0.1-2b 的值
}
// 0.1-2c：我的玻璃气泡文字颜色：按「染色 × 浓度 + 底（浅色当白、深色当深灰）」的亮度选黑 / 白；只在玻璃模式的我的气泡上改，
// 别的情况（对方 / 关掉 / 复用成别的）换回原色。文字视图 = cell getRichTextView（核对）→ setTextColor:（核对）否则实例变量 _textColor / m_textColor（类型 @）。
static char kWCGBubbleTextOrigKey;   // 文字视图上：原来的文字颜色
static NSString *WCGBubbleTextSet(UIView *rich, UIColor *c) {
    if ([rich respondsToSelector:@selector(setTextColor:)] && [rich respondsToSelector:@selector(textColor)]) { [(id)rich setTextColor:c]; [rich setNeedsDisplay]; return @"setTextColor"; }
    for (NSString *n in @[@"_textColor", @"m_textColor"]) {
        Ivar iv = class_getInstanceVariable([rich class], n.UTF8String);
        const char *t = iv ? ivar_getTypeEncoding(iv) : NULL;
        if (t && t[0] == '@') { object_setIvar(rich, iv, c); [rich setNeedsDisplay]; return n; }
    }
    return nil;
}
static UIColor *WCGBubbleTextGet(UIView *rich) {
    @try {
        if ([rich respondsToSelector:@selector(textColor)]) { id c = [(id)rich textColor]; if ([c isKindOfClass:[UIColor class]]) return c; }
        for (NSString *n in @[@"_textColor", @"m_textColor"]) {
            Ivar iv = class_getInstanceVariable([rich class], n.UTF8String);
            const char *t = iv ? ivar_getTypeEncoding(iv) : NULL;
            if (t && t[0] == '@') { id c = object_getIvar(rich, iv); if ([c isKindOfClass:[UIColor class]]) return c; }
        }
    } @catch (__unused NSException *e) {}
    return nil;
}
// 0.1-2d：设了「气泡文字颜色」（浅色 / 深色，按 cell 的 userInterfaceStyle 选，和气泡玻璃 / 染色同一个 dark）→ 我的和对方的文字都用它；
// 自动 → 我的气泡照 0.1-2c 按亮度选黑 / 白（浓度固定 0.35 / 0.42），对方的换回微信原色。
static void WCGBubbleTextColor(UIView *cell, BOOL want, BOOL dark, BOOL isSelf) {
    UIView *rich = nil;
    @try { if ([cell respondsToSelector:@selector(getRichTextView)]) rich = [(id)cell getRichTextView]; } @catch (__unused NSException *e) { rich = nil; }
    if (![rich isKindOfClass:[UIView class]]) return;
    UIColor *orig = objc_getAssociatedObject(rich, &kWCGBubbleTextOrigKey);
    UIColor *custom = want ? (dark ? WCGBubbleTextCustomDark() : WCGBubbleTextCustomLight()) : nil;
    if (!want || (!custom && !isSelf)) {
        if (orig) { @try { WCGBubbleTextSet(rich, orig); } @catch (__unused NSException *e) {} objc_setAssociatedObject(rich, &kWCGBubbleTextOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    UIColor *want2 = custom;
    CGFloat eff = -1;
    if (!want2) {
        UIColor *tint = WCGBubbleCustomColor(YES, dark) ?: WCGHexColor(dark ? @"#3EB575" : @"#95EC69");
        CGFloat r = 0, g = 0, b = 0, a = 0;
        [[tint resolvedColorWithTraitCollection:cell.traitCollection] getRed:&r green:&g blue:&b alpha:&a];
        CGFloat L = 0.2126 * r + 0.7152 * g + 0.0722 * b, k = dark ? 0.42 : 0.35;   // 0.1-2d：浓度回到 0.1-2b 的固定值
        eff = k * L + (1 - k) * (dark ? 0.15 : 0.92);
        want2 = eff > 0.55 ? [UIColor blackColor] : [UIColor whiteColor];
    }
    UIColor *cur = WCGBubbleTextGet(rich);
    if (cur && [cur isEqual:want2]) return;
    if (!orig && cur) objc_setAssociatedObject(rich, &kWCGBubbleTextOrigKey, cur, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *via = nil;
    @try { via = WCGBubbleTextSet(rich, want2); } @catch (__unused NSException *e) { via = nil; }
    static int logN = 0;
    if (logN < 4) { logN++; WCGDiagLog([NSString stringWithFormat:@"bubble glass text cls=%@ via=%@ src=%@ self=%d dark=%d eff=%.2f color=%@", NSStringFromClass([rich class]), via ?: @"none", custom ? @"custom" : @"auto", isSelf, dark, eff,
        custom ? [[NSUserDefaults standardUserDefaults] stringForKey:dark ? kWCGKeyBubbleTextColorDark : kWCGKeyBubbleTextColorLight] : (eff > 0.55 ? @"black" : @"white")]); }
}
static UIVisualEffectView *WCGBubbleGlassMake(UIColor *tint, NSString **via) {
    UIVisualEffect *eff = nil;
    Class gc = NSClassFromString(@"UIGlassEffect");
    SEL es = NSSelectorFromString(@"effectWithStyle:");
    if (gc && [gc respondsToSelector:es]) {
        @try {
            id e = ((id (*)(id, SEL, NSInteger))objc_msgSend)(gc, es, 0);
            if ([e isKindOfClass:[UIVisualEffect class]]) {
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
static UITableView *WCGBubbleTableOf(UIView *v) {
    for (UIView *x = v.superview; x; x = x.superview) if ([x isKindOfClass:[UITableView class]]) return (UITableView *)x;
    return nil;
}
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
static void WCGBubbleGrpUpdate(UITableView *tv, NSValue *key) {
    NSMutableDictionary *tbl = objc_getAssociatedObject(tv, &kWCGBubbleGrpTblKey);
    UIVisualEffectView *g = tbl[key];
    CGRect u = CGRectNull;
    NSInteger minI = NSIntegerMax, maxI = -1, n = 0, dup = 0;
    NSDictionary *info = nil;
    for (UITableViewCell *tc in tv.visibleCells) {
        UIView *mc = WCGBubbleMsgCellIn(tc.contentView);
        NSDictionary *e = mc ? objc_getAssociatedObject(mc, &kWCGBubbleGrpKey) : nil;
        if (!e || ![e[@"k"] isEqual:key] || !mc.window || tc.hidden) continue;
        UIView *own = objc_getAssociatedObject(mc, &kWCGBubbleGlassKey);
        if (own.superview) dup++;
        CGRect r = [mc convertRect:[e[@"r"] CGRectValue] toView:tv];
        u = CGRectIsNull(u) ? r : CGRectUnion(u, r);
        minI = MIN(minI, [e[@"i"] integerValue]); maxI = MAX(maxI, [e[@"i"] integerValue]);
        n++; info = e;
    }
    if (!n) { [g removeFromSuperview]; [tbl removeObjectForKey:key]; return; }
    BOOL isSelf = [info[@"s"] boolValue], dark = [info[@"d"] boolValue];
    NSString *sig = [NSString stringWithFormat:@"%d|%d|%lld", isSelf, dark, gWCGPrefGen];
    if (g && ![g.accessibilityIdentifier isEqualToString:sig]) { [g removeFromSuperview]; g = nil; }
    if (!g) {
        NSString *via = nil;
        g = WCGBubbleGlassMake(WCGBubbleGlassTint(isSelf, dark), &via);
        g.accessibilityIdentifier = sig;
        if (!tbl) { tbl = [NSMutableDictionary dictionary]; objc_setAssociatedObject(tv, &kWCGBubbleGrpTblKey, tbl, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        tbl[key] = g;
    }
    UIView *bgv = tv.backgroundView;
    if (g.superview != tv) { if (bgv.superview == tv) [tv insertSubview:g aboveSubview:bgv]; else [tv insertSubview:g atIndex:0]; }
    else if (bgv.superview == tv && [tv.subviews indexOfObject:g] < [tv.subviews indexOfObject:bgv]) [tv insertSubview:g aboveSubview:bgv];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    WCGSetFrameIfNeeded(g, u);
    NSInteger cnt = [info[@"n"] integerValue];
    CACornerMask corners = 0;
    if (minI == 0) corners |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    if (maxI == cnt - 1) corners |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    CGFloat rad = MIN([info[@"rad"] doubleValue], u.size.height / 2.0);
    CACornerMask all = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    g.layer.cornerRadius = corners ? rad : 0;
    g.layer.maskedCorners = corners ?: all;
    [CATransaction commit];
    static int logN = 0;
    if (logN < 4 || (dup && logN < 12)) {
        logN++;
        NSUInteger tags = 0;
        for (UIView *x in tv.subviews) if (x.tag == kWCGTagBubbleGlass) tags++;
        WCGDiagLog([NSString stringWithFormat:@"bubble glass group segs=%ld/%ld vis=%ld..%ld frame=%@ tblGlass=%lu perCellDup=%ld", (long)n, (long)cnt, (long)minI, (long)maxI, NSStringFromCGRect(u), (unsigned long)tags, (long)dup]);
    }
}
// 表格每次布局（滚动）调：有分段玻璃的表格才做事
void WCGBubbleGroupTick(UITableView *tv) {
    NSMutableDictionary *tbl = objc_getAssociatedObject(tv, &kWCGBubbleGrpTblKey);
    if (!tbl.count) return;
    if (!WCGBubbleGlassEnabled()) { for (UIView *g in tbl.allValues) [g removeFromSuperview]; [tbl removeAllObjects]; return; }
    for (NSValue *k in [tbl allKeys]) WCGBubbleGrpUpdate(tv, k);
}
// cell 不再是分段玻璃（复用 / 关掉 / 不是分段）：拿掉记录，更新原来那组
static void WCGBubbleGrpLeave(UIView *cell) {
    NSDictionary *e = objc_getAssociatedObject(cell, &kWCGBubbleGrpKey);
    if (!e) return;
    objc_setAssociatedObject(cell, &kWCGBubbleGrpKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UITableView *tv = WCGBubbleTableOf(cell);
    if (tv) WCGBubbleGrpUpdate(tv, e[@"k"]);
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
    UIImageView *bg = nil;
    @try { if ([cell respondsToSelector:@selector(getBgImageView)]) bg = [(CommonMessageCellView *)cell getBgImageView]; } @catch (__unused id e) { bg = nil; }
    UIView *card = nil;
    CGRect r = CGRectNull;
    NSString *via = nil;
    if ([bg isKindOfClass:[UIImageView class]] && bg.superview && (bg.image || [m objectForKey:bg]) && bg.bounds.size.width >= 40 && bg.bounds.size.height >= 30) {
        card = bg; via = @"bgimg";
        CGRect u = [bg convertRect:bg.bounds toView:cell];
        r = isSender ? CGRectMake(u.origin.x, u.origin.y, u.size.width - kWCGBubbleTail, u.size.height) : CGRectMake(u.origin.x + kWCGBubbleTail, u.origin.y, u.size.width - kWCGBubbleTail, u.size.height);
        WCGBubbleFileSave(m, bg);
        if (bg.alpha > 0.001) bg.alpha = 0;
    } else {
        // 最大的有不透明底色的视图当卡片（以前清过底的也认：记录里有）
        CGFloat best = 0;
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 200) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != cell && !x.hidden && x.tag != kWCGTagBubbleGlass && ![NSStringFromClass([x class]) containsString:@"Head"]) {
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
    if (!card || CGRectIsNull(r)) { static int nn = 0; if (nn++ < 2) WCGDiagLog([NSString stringWithFormat:@"bubble glass file no card cls=%@", NSStringFromClass([cell class])]); return; }
    CGFloat rad = MIN(WCGBubbleCornerRadius(), r.size.height / 2.0);
    CACornerMask all = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    @try { WCGBubbleGlassPlace(cell, card.superview, card.layer, r, rad, all, NO, dark); } @catch (__unused NSException *e) {}   // 不染色（isSender 传 NO）
    [CATransaction commit];
    static int logN = 0;
    if (logN < 3) { logN++; WCGDiagLog([NSString stringWithFormat:@"bubble glass file cls=%@ via=%@ cardCls=%@ frame=%@ self=%d", NSStringFromClass([cell class]), via, NSStringFromClass([card class]), NSStringFromCGRect(r), isSender]); }
}
void WCGBubbleApply(UIView *cell) { WCGBubbleApplyEx(cell, YES); }
static void WCGBubbleApplyEx(UIView *cell, __unused BOOL propagate) {
    static Class textCls = nil;
    if (!textCls) textCls = NSClassFromString(@"TextMessageCellView");
    // 0.1-2c：文件消息卡片
    if ([NSStringFromClass([cell class]) containsString:@"AppFile"]) { @try { WCGBubbleFileApply(cell); } @catch (__unused NSException *e) {} return; }
    if (!textCls || ![cell isKindOfClass:textCls]) return;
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
            if ([sub isKindOfClass:[UITextView class]] || [NSStringFromClass([sub class]) containsString:@"RichText"]) continue;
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
        // 0.1-2c：分段消息：整条一块玻璃（放在表格里），这段不插自己的
        id parent = nil;
        if (pos >= 1 && pos <= 3) { @try { parent = WCGIvarObject([(CommonMessageCellView *)cell viewModel], "_parentModel"); } @catch (__unused NSException *e) { parent = nil; } }
        UITableView *gtv = parent && sIdx >= 0 && sCount > 1 ? WCGBubbleTableOf(cell) : nil;
        if (gtv && !WCGBubbleGrpBlocked(cell, host)) {
            WCGBubbleGlassRemove(cell);
            NSValue *key = [NSValue valueWithNonretainedObject:parent];
            NSDictionary *old = objc_getAssociatedObject(cell, &kWCGBubbleGrpKey);
            objc_setAssociatedObject(cell, &kWCGBubbleGrpKey, @{@"k": key, @"i": @(sIdx), @"n": @(sCount), @"r": [NSValue valueWithCGRect:r], @"s": @(isSender), @"d": @(dark), @"rad": @(WCGBubbleCornerRadius())}, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (old && ![old[@"k"] isEqual:key]) WCGBubbleGrpUpdate(gtv, old[@"k"]);
            @try { WCGBubbleGrpUpdate(gtv, key); } @catch (__unused NSException *e) {}
        } else {
            if (gtv) { static int nb = 0; if (nb++ < 2) WCGDiagLog(@"bubble glass group blocked by opaque cell bg -> per-segment"); }
            WCGBubbleGrpLeave(cell);
            @try { WCGBubbleGlassPlace(cell, host, low, drawR, rad, corners, isSender, dark); } @catch (__unused NSException *e) {}
        }
        [CATransaction commit];
        @try { WCGBubbleTextColor(cell, YES, dark, isSender); } @catch (__unused NSException *e) {}   // 0.1-2c；0.1-2d：对方气泡也可能要改（自定义文字颜色）
        NSHashTable *hid = WCGBubbleHiddenSet(cell);
        for (UIView *v in hid.allObjects) if (![pieces containsObject:(UIImageView *)v]) v.alpha = 1;
        [hid removeAllObjects];
        for (UIImageView *p in pieces) { if (p.alpha > 0.001) p.alpha = 0; [hid addObject:p]; }
        return;
    }
    WCGBubbleGlassRemove(cell);   // 0.1-2b：只开圆角气泡
    WCGBubbleGrpLeave(cell);   // 0.1-2c
    WCGBubbleTextColor(cell, NO, NO, NO);   // 0.1-2c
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
