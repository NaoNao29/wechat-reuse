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
// ================= 0.1-2e 第 2 项：RichTextView 改字色要改它的富文本 =================
// 设备诊断：「bubble glass text cls=RichTextView via=setTextColor src=custom color=#FFFFFF」两边都有，可画面上字色没变——RichTextView 是按自己
// 存的富文本（CoreText 属性）画的，textColor 只在下次重建富文本时才用。现在：
//   • 找它存富文本的地方：属性 getter/setter（attributedText / attributedString / attrString / contentAttributedString，核对存在）或实例变量
//     （整条类链到 UIView 为止，类型 @ 且当前值是 NSAttributedString 的，比如 m_attributedString / _attributedString）；
//   • 正文颜色 = 覆盖字数最多的那种前景色（NSColor 或 CTForegroundColor，没有颜色的段也算正文）；只改「是正文色」的段，
//     链接 / @ 人 / 网址等别的颜色原样保留；两种键都写（CTForegroundColor 用 CGColor），有 setter 走 setter，否则直接写实例变量；然后 setNeedsDisplay / setNeedsLayout；
//   • 微信重设文字（setter 运行时钩子，只装一次，核对签名 v@:@）后，如果这个视图记着要的颜色，马上再改一次；
//   • 诊断：第一次时打印 RichTextView 跟文字 / 颜色 / 富文本 / 绘制有关的方法和实例变量（一次）；`bubble text attr path=… n=…`；0.5 秒后再读一次正文色，
//     `bubble text attr stuck=1|0`（前 4 次）。
static char kWCGBubbleAttrWantKey;    // 文字视图上：我们要的正文色（nil = 不改）
static char kWCGBubbleAttrOrigKey;    // 文字视图上：原正文色（换回用）
static int gWCGBubbleAttrBusy = 0;
static UIColor *WCGAttrColorAt(NSDictionary *a) {
    id c = a[NSForegroundColorAttributeName];
    if ([c isKindOfClass:[UIColor class]]) return c;
    id cg = a[@"CTForegroundColor"];
    if (cg && CFGetTypeID((__bridge CFTypeRef)cg) == CGColorGetTypeID()) return [UIColor colorWithCGColor:(__bridge CGColorRef)cg];
    return nil;
}
static NSString *WCGColorHex(UIColor *c) {
    if (!c) return @"nil";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) { CGFloat w = 0; if ([c getWhite:&w alpha:&a]) { r = g = b = w; } else return @"?"; }
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}
// 正文色：覆盖字数最多的颜色（hex 比较）；没颜色的段记 "nil"
static NSString *WCGAttrMainHex(NSAttributedString *as, UIColor **outC) {
    NSMutableDictionary<NSString *, NSNumber *> *cnt = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, UIColor *> *col = [NSMutableDictionary dictionary];
    [as enumerateAttributesInRange:NSMakeRange(0, as.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, __unused BOOL *stop) {
        UIColor *c = WCGAttrColorAt(a);
        NSString *h = WCGColorHex(c);
        cnt[h] = @(cnt[h].unsignedIntegerValue + r.length);
        if (c) col[h] = c;
    }];
    NSString *best = nil;
    for (NSString *h in cnt) if (!best || cnt[h].unsignedIntegerValue > cnt[best].unsignedIntegerValue) best = h;
    if (outC) *outC = best ? col[best] : nil;
    return best;
}
static NSAttributedString *WCGAttrRecolor(NSAttributedString *as, NSString *mainHex, UIColor *to) {
    NSMutableAttributedString *m = [as mutableCopy];
    [as enumerateAttributesInRange:NSMakeRange(0, as.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, __unused BOOL *stop) {
        if (a[NSLinkAttributeName]) return;   // 链接不动
        if (![WCGColorHex(WCGAttrColorAt(a)) isEqualToString:mainHex]) return;   // 别的颜色（@ 人、网址、高亮）不动
        [m addAttribute:NSForegroundColorAttributeName value:to range:r];
        [m addAttribute:@"CTForegroundColor" value:(__bridge id)to.CGColor range:r];
    }];
    return m;
}
static NSArray<NSString *> *WCGRichAttrProps(void) { return @[@"attributedText", @"attributedString", @"attrString", @"contentAttributedString", @"attributeString"]; }
// 读富文本：返回 (路径, 值)；路径 "p:<名>" = 属性，"i:<名>" = 实例变量
static NSAttributedString *WCGRichAttrGet(UIView *rich, NSString **path) {
    for (NSString *n in WCGRichAttrProps()) {
        SEL g = NSSelectorFromString(n);
        SEL st = NSSelectorFromString([NSString stringWithFormat:@"set%@%@:", [[n substringToIndex:1] uppercaseString], [n substringFromIndex:1]]);
        if (![rich respondsToSelector:g] || ![rich respondsToSelector:st]) continue;
        NSMethodSignature *sig = [rich methodSignatureForSelector:g];
        if (!sig || sig.numberOfArguments != 2 || strcmp(sig.methodReturnType, "@") != 0) continue;
        id v = nil;
        @try { v = ((id (*)(id, SEL))objc_msgSend)(rich, g); } @catch (__unused NSException *e) { v = nil; }
        if ([v isKindOfClass:[NSAttributedString class]] && [(NSAttributedString *)v length]) { if (path) *path = [@"p:" stringByAppendingString:n]; return v; }
    }
    for (Class c = [rich class]; c && c != [UIView class]; c = class_getSuperclass(c)) {
        unsigned n = 0;
        Ivar *ivs = class_copyIvarList(c, &n);
        for (unsigned i = 0; i < n; i++) {
            const char *t = ivar_getTypeEncoding(ivs[i]);
            if (!t || t[0] != '@') continue;
            id v = nil;
            @try { v = object_getIvar(rich, ivs[i]); } @catch (__unused NSException *e) { v = nil; }
            if ([v isKindOfClass:[NSAttributedString class]] && [(NSAttributedString *)v length]) {
                if (path) *path = [NSString stringWithFormat:@"i:%s", ivar_getName(ivs[i])];
                free(ivs);
                return v;
            }
        }
        free(ivs);
    }
    return nil;
}
static void WCGRichAttrSet(UIView *rich, NSString *path, NSAttributedString *as) {
    gWCGBubbleAttrBusy++;
    @try {
        if ([path hasPrefix:@"p:"]) {
            NSString *n = [path substringFromIndex:2];
            SEL st = NSSelectorFromString([NSString stringWithFormat:@"set%@%@:", [[n substringToIndex:1] uppercaseString], [n substringFromIndex:1]]);
            ((void (*)(id, SEL, id))objc_msgSend)(rich, st, as);
        } else if ([path hasPrefix:@"i:"]) {
            Ivar iv = class_getInstanceVariable([rich class], [path substringFromIndex:2].UTF8String);
            id old = iv ? object_getIvar(rich, iv) : nil;
            if (iv) object_setIvar(rich, iv, [old isKindOfClass:[NSMutableAttributedString class]] ? [as mutableCopy] : [as copy]);
        }
    } @catch (__unused NSException *e) {}
    gWCGBubbleAttrBusy--;
    [rich setNeedsLayout];
    [rich setNeedsDisplay];
    [rich.layer setNeedsDisplay];
}
static void WCGRichDumpOnce(UIView *rich) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSMutableArray *ms = [NSMutableArray array], *is = [NSMutableArray array];
    NSArray *keys = @[@"attr", @"text", @"color", @"string", @"draw", @"frame", @"layout", @"render", @"content"];
    for (Class c = [rich class]; c && c != [UIView class]; c = class_getSuperclass(c)) {
        unsigned n = 0;
        Method *m = class_copyMethodList(c, &n);
        for (unsigned i = 0; i < n && ms.count < 80; i++) {
            NSString *nm = NSStringFromSelector(method_getName(m[i]));
            for (NSString *k in keys) if ([nm rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) { [ms addObject:[NSString stringWithFormat:@"%@(%s)", nm, method_getTypeEncoding(m[i])]]; break; }
        }
        free(m);
        Ivar *iv = class_copyIvarList(c, &n);
        for (unsigned i = 0; i < n && is.count < 60; i++) [is addObject:[NSString stringWithFormat:@"%s:%s", ivar_getName(iv[i]), ivar_getTypeEncoding(iv[i])]];
        free(iv);
    }
    WCGDiagLog([NSString stringWithFormat:@"bubble text rich dump cls=%@ methods=%@ ivars=%@", NSStringFromClass([rich class]), [ms componentsJoinedByString:@" "], [is componentsJoinedByString:@" "]]);
}
// 把 rich 的正文色改成 want（want = nil：换回原正文色）；返回路径（没找到富文本 = nil）
static NSString *WCGRichAttrApply(UIView *rich, UIColor *want) {
    if (gWCGBubbleAttrBusy) return nil;
    NSString *path = nil;
    NSAttributedString *as = WCGRichAttrGet(rich, &path);
    if (!as) return nil;
    UIColor *mainC = nil;
    NSString *mainHex = WCGAttrMainHex(as, &mainC);
    UIColor *to = want ?: objc_getAssociatedObject(rich, &kWCGBubbleAttrOrigKey);
    if (!to || !mainHex) return path;
    if ([mainHex isEqualToString:WCGColorHex(to)]) return path;
    if (want && !objc_getAssociatedObject(rich, &kWCGBubbleAttrOrigKey) && mainC) objc_setAssociatedObject(rich, &kWCGBubbleAttrOrigKey, mainC, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGRichAttrSet(rich, path, WCGAttrRecolor(as, mainHex, to));
    return path;
}
// 微信重设文字：setter 运行时钩子（核对签名 v@:@），之后视图上记着要的颜色就再改一次
static NSMutableDictionary<NSString *, NSValue *> *gWCGRichSetOrig;
static void WCGRichSetHook(UIView *self, SEL _cmd, id v) {
    IMP o = NULL;
    for (Class c = object_getClass(self); c && !o; c = class_getSuperclass(c)) o = (IMP)[gWCGRichSetOrig[[NSString stringWithFormat:@"%@|%@", NSStringFromClass(c), NSStringFromSelector(_cmd)]] pointerValue];
    if (o) ((void (*)(id, SEL, id))o)(self, _cmd, v);
    if (gWCGBubbleAttrBusy) return;
    UIColor *w = objc_getAssociatedObject(self, &kWCGBubbleAttrWantKey);
    if (w) { @try { objc_setAssociatedObject(self, &kWCGBubbleAttrOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); WCGRichAttrApply(self, w); } @catch (__unused NSException *e) {} }
}
static void WCGRichHookSetters(Class cls) {
    if (!cls) return;
    if (!gWCGRichSetOrig) gWCGRichSetOrig = [NSMutableDictionary dictionary];
    NSMutableArray *sels = [NSMutableArray arrayWithObjects:@"setText:", @"setRichText:", nil];
    for (NSString *n in WCGRichAttrProps()) [sels addObject:[NSString stringWithFormat:@"set%@%@:", [[n substringToIndex:1] uppercaseString], [n substringFromIndex:1]]];
    NSMutableArray *ok = [NSMutableArray array];
    for (NSString *sn in sels) {
        SEL sel = NSSelectorFromString(sn);
        Method m = class_getInstanceMethod(cls, sel);
        if (!m || strcmp(method_getTypeEncoding(m) ?: "", "v24@0:8@16") != 0) continue;
        // 方法真正定义在哪个类上就钩哪个类（UIKit 的不钩）
        Class owner = cls;
        for (Class c = cls; c; c = class_getSuperclass(c)) {
            unsigned n = 0; BOOL has = NO;
            Method *ml = class_copyMethodList(c, &n);
            for (unsigned i = 0; i < n; i++) if (method_getName(ml[i]) == sel) { has = YES; break; }
            free(ml);
            if (has) { owner = c; break; }
        }
        NSString *on = NSStringFromClass(owner);
        if ([on hasPrefix:@"UI"] || [on hasPrefix:@"_UI"] || [on hasPrefix:@"NS"]) continue;
        NSString *k = [NSString stringWithFormat:@"%@|%@", on, sn];
        if (gWCGRichSetOrig[k]) continue;
        IMP orig = NULL;
        @try { MSHookMessageEx(owner, sel, (IMP)WCGRichSetHook, &orig); } @catch (__unused NSException *e) { orig = NULL; }
        if (orig) { gWCGRichSetOrig[k] = [NSValue valueWithPointer:(const void *)orig]; [ok addObject:k]; }
    }
    WCGDiagLog([NSString stringWithFormat:@"bubble text rich setter hooks %@", ok.count ? [ok componentsJoinedByString:@","] : @"none"]);
}
// 对外：改 / 换回 rich 的正文色，记着要的颜色（setter 钩子用）；诊断路径 + 0.5 秒后是否还在
static void WCGRichColorize(UIView *rich, UIColor *want) {
    static BOOL hooked = NO;
    if (want && !hooked) { hooked = YES; WCGRichDumpOnce(rich); @try { WCGRichHookSetters([rich class]); } @catch (__unused NSException *e) {} }
    objc_setAssociatedObject(rich, &kWCGBubbleAttrWantKey, want, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *path = WCGRichAttrApply(rich, want);
    if (!want) { objc_setAssociatedObject(rich, &kWCGBubbleAttrOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    static int logN = 0;
    if (logN < 4) {
        logN++;
        WCGDiagLog([NSString stringWithFormat:@"bubble text attr path=%@ want=%@", path ?: @"none", WCGColorHex(want)]);
        __weak UIView *wr = rich;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *r = wr;
            if (!r) return;
            NSString *p2 = nil;
            NSAttributedString *as = WCGRichAttrGet(r, &p2);
            NSString *h = as ? WCGAttrMainHex(as, NULL) : @"-";
            WCGDiagLog([NSString stringWithFormat:@"bubble text attr stuck=%d main=%@ want=%@ path=%@", [h isEqualToString:WCGColorHex(want)], h, WCGColorHex(want), p2 ?: @"none"]);
        });
    }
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
        WCGColorHex(WCGBubbleTextCustomLight()), WCGColorHex(WCGBubbleTextCustomDark()), WCGBubbleGlassEnabled()]);
}
static BOOL WCGBubbleTextLogOK(void) {
    static int n = 0;
    static CFTimeInterval last = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (n < 6 || now - last > 3) { n++; last = now; return YES; }
    return NO;
}
static void WCGBubbleTextColor(UIView *cell, BOOL want, BOOL dark, BOOL isSelf) {
    UIView *rich = WCGBubbleRichOf(cell);
    UIColor *custom = want ? (dark ? WCGBubbleTextCustomDark() : WCGBubbleTextCustomLight()) : nil;
    if (!rich) { if (custom && WCGBubbleTextLogOK()) WCGDiagLog([NSString stringWithFormat:@"bubble text no rich cell=%@", NSStringFromClass([cell class])]); return; }
    UIColor *orig = objc_getAssociatedObject(rich, &kWCGBubbleTextOrigKey);
    if (!custom) {
        if (orig) { @try { WCGBubbleTextSet(rich, orig); } @catch (__unused NSException *e) {} objc_setAssociatedObject(rich, &kWCGBubbleTextOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if (objc_getAssociatedObject(rich, &kWCGBubbleAttrWantKey) || objc_getAssociatedObject(rich, &kWCGBubbleAttrOrigKey)) { @try { WCGRichColorize(rich, nil); } @catch (__unused NSException *e) {} }   // 0.1-2e：富文本换回
        return;
    }
    NSString *p0 = nil;
    NSAttributedString *as0 = nil;
    @try { as0 = WCGRichAttrGet(rich, &p0); } @catch (__unused NSException *e) { as0 = nil; }
    NSString *before = as0 ? WCGAttrMainHex(as0, NULL) : @"-";
    BOOL already = [before isEqualToString:WCGColorHex(custom)] && objc_getAssociatedObject(rich, &kWCGBubbleAttrWantKey) != nil;
    @try { WCGRichColorize(rich, custom); } @catch (__unused NSException *e) {}   // 0.1-2e 第 2 项：富文本正文色（真正画出来的）
    UIColor *cur = WCGBubbleTextGet(rich);
    NSString *via = @"same";
    if (!(cur && [cur isEqual:custom])) {
        if (!orig && cur) objc_setAssociatedObject(rich, &kWCGBubbleTextOrigKey, cur, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        via = nil;
        @try { via = WCGBubbleTextSet(rich, custom); } @catch (__unused NSException *e) { via = nil; }
    }
    if (already || !WCGBubbleTextLogOK()) return;   // 已经是这个颜色（每次布局都会进来）：不记
    NSString *p1 = nil;
    NSAttributedString *as1 = nil;
    @try { as1 = WCGRichAttrGet(rich, &p1); } @catch (__unused NSException *e) { as1 = nil; }
    WCGDiagLog([NSString stringWithFormat:@"bubble text apply cls=%@ self=%d dark=%d want=%@ path=%@ main=%@->%@ tc=%@", NSStringFromClass([rich class]), isSelf, dark, WCGColorHex(custom), p1 ?: (p0 ?: @"none"), before,
        as1 ? WCGAttrMainHex(as1, NULL) : @"-", via ?: @"none"]);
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
// ================= 0.1-2g 第 1 项：文字颜色在「排版时」改（RichTextView 自己的排版 / 绘制入口）=================
// 0.1-2f 还是布局后改 RichTextView 存的富文本 / textColor，微信一重画（异步绘制任务按它自己的 content + styles 重新排版）就被盖回去。
// 现在改在源头：RichTextView（头文件：异步渲染 layerClass + newAsyncDisplayTask）的这些入口在执行期间，本线程挂一个「上色上下文」：
//   setContent: / setArrStyles:withContent: / setContent:TargetParserString: / setAttributedText: / layoutSubviews / newAsyncDisplayTask
//   （异步任务的 display 块也包一层，后台线程画的时候同样挂着）/ drawRect: / displayLayer:；方法都运行时核对签名，没有就跳过；
// 上下文挂着时，CoreText 的 CTFramesetterCreateWithAttributedString / CTTypesetterCreateWithAttributedString / CTLineCreateWithAttributedString
//   （dlsym + MSHookFunction，不链 CoreText）拿到的富文本先改色再交给原函数：
//   • 文字消息（祖先是 TextMessageCellView）：正文色（字数最多的那种前景色，无色段也算）→ WCGlowBubbleTextColorLight/Dark（按特征深浅），
//     有 NSLink 的段 / 别的颜色（@ 人、网址、高亮）不动；我的和对方的同一个颜色（只有这两个键）；
//   • 退群提示（祖先是系统消息 cell，消息是我们记着的 10002 提示）：交给 WCGLeaveRecolorAS（LeaveMonitor.xm，按记录里的名字 / 时间串分段）。
// 上下文在主线程算（找祖先 cell、读偏好），异步 display 块里用的是创建任务时算好的那份。没设任何颜色 = 不挂上下文（原样）。
// 原来布局后的那条路（WCGBubbleTextSync → 富文本 ivar / setTextColor）留着当后备。设置改了 → WCGRichColorChanged()：发通知
//   kWCGRichColorChangedNote，聊天页可见 RichTextView 标「要重排」（下次 set* 先喂一次空内容破掉它的缓存）+ setNeedsDisplay，表格 reloadData。
// 诊断：`rich color hooks ct=… rv=…`（装的时候一次）；`bubble text apply via=<入口> self= main=#前->#后`、`leave tip color via=<入口> …`（各 3 秒最多一行）。
static __thread const void *gWCGRCCtx = NULL;       // 本线程当前的上色上下文（NSDictionary，调用方的栈上强引用保活）
static __thread const char *gWCGRCVia = NULL;       // 当前入口名（诊断）
static BOOL gWCGRCInstalled = NO;
static char kWCGRCDirtyKey;                          // RichTextView 上：设置改了，下次 set* 先破缓存
static NSMutableDictionary<NSString *, NSValue *> *gWCGRCOrig;   // 「类|方法」→ 原 IMP
static IMP WCGRCOrigFor(id self, SEL _cmd) {
    for (Class c = object_getClass(self); c; c = class_getSuperclass(c)) {
        NSValue *v = gWCGRCOrig[[NSString stringWithFormat:@"%s|%s", class_getName(c), sel_getName(_cmd)]];
        if (v) return (IMP)v.pointerValue;
    }
    return NULL;
}
static BOOL WCGRCAnyLeaveColor(void) {
    if (!WCGLeaveMonitorEnabled()) return NO;
    for (NSInteger p = 0; p < 3; p++) for (int d = 0; d < 2; d++) { id v = WCGPrefCachedObject(WCGLeaveColorKey(p, d)); if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return YES; }
    return NO;
}
// 主线程：rich 该用的上色上下文（nil = 不改）
static NSDictionary *WCGRCCtxFor(UIView *rich) {
    if (![rich isKindOfClass:[UIView class]]) return nil;
    BOOL anyB = WCGBubbleTextCustomLight() != nil || WCGBubbleTextCustomDark() != nil;
    if (anyB) {
        static Class textCls = nil;
        if (!textCls) textCls = NSClassFromString(@"TextMessageCellView");
        UIView *cell = nil;
        int d = 0;
        for (UIView *v = rich.superview; v && d < 8 && textCls; v = v.superview, d++) if ([v isKindOfClass:textCls]) { cell = v; break; }
        if (cell) {
            BOOL dark = cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
            UIColor *c = dark ? WCGBubbleTextCustomDark() : WCGBubbleTextCustomLight();
            if (!c) return nil;
            BOOL isSelf = NO;
            @try { id vm = [(CommonMessageCellView *)cell viewModel]; if (vm) isSelf = [(BaseMessageViewModel *)vm isSender]; } @catch (__unused id e) {}
            return @{@"k": @"b", @"c": c, @"self": @(isSelf), @"dark": @(dark)};
        }
    }
    if (WCGRCAnyLeaveColor()) return WCGLeaveRichCtx(rich);
    return nil;
}
static BOOL WCGRCLogOK(CFTimeInterval *last) {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - *last < 3) return NO;
    *last = now; return YES;
}
// 改色（任何线程）；返回 nil = 不用换
static NSAttributedString *WCGRCRecolor(NSAttributedString *as, NSDictionary *ctx) {
    if (![as isKindOfClass:[NSAttributedString class]] || !as.length) return nil;
    const char *via = gWCGRCVia ?: "?";
    if ([ctx[@"k"] isEqualToString:@"l"]) return WCGLeaveRecolorAS(as, ctx, via);
    UIColor *want = ctx[@"c"];
    if (!want) return nil;
    UIColor *mainC = nil;
    NSString *mainHex = WCGAttrMainHex(as, &mainC);
    NSString *wantHex = WCGColorHex(want);
    if (!mainHex || [mainHex isEqualToString:wantHex]) return nil;
    NSAttributedString *out = WCGAttrRecolor(as, mainHex, want);
    static CFTimeInterval last = 0;
    if (WCGRCLogOK(&last)) WCGDiagLog([NSString stringWithFormat:@"bubble text apply via=%s self=%d dark=%d main=%@->%@ len=%lu", via, [ctx[@"self"] boolValue], [ctx[@"dark"] boolValue], mainHex, WCGAttrMainHex(out, NULL), (unsigned long)as.length]);
    return out;
}
// CoreText 三个入口（同一个签名：一个 CFAttributedStringRef 进、一个 CF 对象出）
typedef const void *(*WCGRCCTFn)(CFAttributedStringRef);
static WCGRCCTFn gWCGRCOrigFS = NULL, gWCGRCOrigTS = NULL, gWCGRCOrigLine = NULL;
static const void *WCGRCCTCall(WCGRCCTFn o, CFAttributedStringRef s) {
    const void *ctxp = gWCGRCCtx;
    if (!ctxp || !s || !o) return o ? o(s) : NULL;
    const void *r = NULL;
    gWCGRCCtx = NULL;   // 改色期间不再进来
    @autoreleasepool {
        NSAttributedString *n = nil;
        @try { n = WCGRCRecolor((__bridge NSAttributedString *)s, (__bridge NSDictionary *)ctxp); } @catch (__unused NSException *e) { n = nil; }
        r = o(n ? (__bridge CFAttributedStringRef)n : s);
    }
    gWCGRCCtx = ctxp;
    return r;
}
static const void *WCGRCHookFS(CFAttributedStringRef s) { return WCGRCCTCall(gWCGRCOrigFS, s); }
static const void *WCGRCHookTS(CFAttributedStringRef s) { return WCGRCCTCall(gWCGRCOrigTS, s); }
static const void *WCGRCHookLine(CFAttributedStringRef s) { return WCGRCCTCall(gWCGRCOrigLine, s); }
// 挂上下文执行一段（主线程入口用）
#define WCG_RC_WITH(SELF, VIA, ...) do { \
    NSDictionary *rcctx_ = nil; @try { rcctx_ = WCGRCCtxFor((UIView *)(SELF)); } @catch (__unused NSException *e) { rcctx_ = nil; } \
    const void *rcprev_ = gWCGRCCtx; const char *rcpv_ = gWCGRCVia; \
    if (rcctx_) { gWCGRCCtx = (__bridge const void *)rcctx_; gWCGRCVia = (VIA); } \
    __VA_ARGS__; \
    gWCGRCCtx = rcprev_; gWCGRCVia = rcpv_; \
} while (0)
// 设置改了：先喂一次空内容破掉 RichTextView 的排版缓存（只在标了「要重排」的视图上、只一次）
static BOOL WCGRCTakeDirty(id self) {
    if (!objc_getAssociatedObject(self, &kWCGRCDirtyKey)) return NO;
    objc_setAssociatedObject(self, &kWCGRCDirtyKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}
static void WCGRCHookSet1(id self, SEL _cmd, id a) {
    IMP o = WCGRCOrigFor(self, _cmd);
    if (!o) return;
    WCG_RC_WITH(self, sel_getName(_cmd), {
        if (a && WCGRCTakeDirty(self)) ((void (*)(id, SEL, id))o)(self, _cmd, [a isKindOfClass:[NSAttributedString class]] ? [[NSAttributedString alloc] initWithString:@" "] : @" ");
        ((void (*)(id, SEL, id))o)(self, _cmd, a);
    });
}
static void WCGRCHookSet2(id self, SEL _cmd, id a, id b) {
    IMP o = WCGRCOrigFor(self, _cmd);
    if (!o) return;
    WCG_RC_WITH(self, sel_getName(_cmd), { ((void (*)(id, SEL, id, id))o)(self, _cmd, a, b); });
}
static BOOL WCGRCHookSet2B(id self, SEL _cmd, id a, id b) {
    IMP o = WCGRCOrigFor(self, _cmd);
    if (!o) return NO;
    BOOL r = NO;
    WCG_RC_WITH(self, sel_getName(_cmd), { r = ((BOOL (*)(id, SEL, id, id))o)(self, _cmd, a, b); });
    return r;
}
static void WCGRCHookPass1(id self, SEL _cmd, id a) {
    IMP o = WCGRCOrigFor(self, _cmd);
    if (!o) return;
    WCG_RC_WITH(self, sel_getName(_cmd), { ((void (*)(id, SEL, id))o)(self, _cmd, a); });
}
static void WCGRCHookVoid0(id self, SEL _cmd) {
    IMP o = WCGRCOrigFor(self, _cmd);
    if (!o) return;
    WCG_RC_WITH(self, sel_getName(_cmd), { ((void (*)(id, SEL))o)(self, _cmd); });
}
static void WCGRCHookDrawRect(id self, SEL _cmd, CGRect r) {
    IMP o = WCGRCOrigFor(self, _cmd);
    if (!o) return;
    WCG_RC_WITH(self, "drawRect:", { ((void (*)(id, SEL, CGRect))o)(self, _cmd, r); });
}
// 块的签名（Block ABI：flags 第 30 位 = 有签名，第 25 位 = 有 copy/dispose）
static const char *WCGRCBlockSig(id blk) {
    struct WCGBlk { void *isa; int flags; int reserved; void *invoke; struct { unsigned long r, size; const void *rest[]; } *desc; };
    struct WCGBlk *b = (__bridge struct WCGBlk *)blk;
    if (!b || !(b->flags & (1 << 30)) || !b->desc) return NULL;
    int i = (b->flags & (1 << 25)) ? 2 : 0;
    return (const char *)b->desc->rest[i];
}
typedef void (^WCGRCDisplayBlk)(CGContextRef, CGSize, BOOL (^)(void));
static id WCGRCHookTask(id self, SEL _cmd) {
    IMP o = WCGRCOrigFor(self, _cmd);
    if (!o) return nil;
    __block id task = nil;
    WCG_RC_WITH(self, "newAsyncDisplayTask", { task = ((id (*)(id, SEL))o)(self, _cmd); });
    NSDictionary *ctx = nil;
    @try { ctx = WCGRCCtxFor((UIView *)self); } @catch (__unused NSException *e) { ctx = nil; }
    if (!ctx || !task) return task;
    @try {
        SEL g = NSSelectorFromString(@"display"), s = NSSelectorFromString(@"setDisplay:");
        if (![task respondsToSelector:g] || ![task respondsToSelector:s]) return task;
        id blk = ((id (*)(id, SEL))objc_msgSend)(task, g);
        const char *sig = blk ? WCGRCBlockSig(blk) : NULL;
        if (!sig || sig[0] != 'v' || !strstr(sig, "CGContext")) {
            static BOOL said = NO;
            if (!said) { said = YES; WCGDiagLog([NSString stringWithFormat:@"rich color task display sig=%s (not wrapped) task=%@", sig ?: "none", NSStringFromClass([task class])]); }
            return task;
        }
        WCGRCDisplayBlk orig = blk;
        WCGRCDisplayBlk wrap = ^(CGContextRef c, CGSize sz, BOOL (^ic)(void)) {
            const void *prev = gWCGRCCtx; const char *pv = gWCGRCVia;
            gWCGRCCtx = (__bridge const void *)ctx; gWCGRCVia = "asyncDisplay";
            orig(c, sz, ic);
            gWCGRCCtx = prev; gWCGRCVia = pv;
        };
        ((void (*)(id, SEL, id))objc_msgSend)(task, s, wrap);
    } @catch (__unused NSException *e) {}
    return task;
}
// 编码比较时去掉偏移数字
static NSString *WCGRCEncNoDigits(const char *e) {
    NSMutableString *m = [NSMutableString string];
    for (const char *p = e; p && *p; p++) if (*p < '0' || *p > '9') [m appendFormat:@"%c", *p];
    return m;
}
static NSString *WCGRCHookOne(Class cls, NSString *sn, NSArray<NSString *> *encs, IMP repl) {
    SEL sel = NSSelectorFromString(sn);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return nil;
    NSString *enc = WCGRCEncNoDigits(method_getTypeEncoding(m));
    if (![encs containsObject:enc]) return [NSString stringWithFormat:@"%@(enc %@)", sn, enc];
    Class owner = nil;
    for (Class c = cls; c && !owner; c = class_getSuperclass(c)) {
        unsigned n = 0;
        Method *ml = class_copyMethodList(c, &n);
        for (unsigned i = 0; i < n; i++) if (method_getName(ml[i]) == sel) { owner = c; break; }
        free(ml);
    }
    NSString *on = NSStringFromClass(owner);
    if (!owner || [on hasPrefix:@"UI"] || [on hasPrefix:@"_UI"] || [on hasPrefix:@"NS"] || [on hasPrefix:@"CA"]) return nil;
    NSString *k = [NSString stringWithFormat:@"%@|%@", on, sn];
    if (gWCGRCOrig[k]) return nil;
    IMP orig = NULL;
    @try { MSHookMessageEx(owner, sel, repl, &orig); } @catch (__unused NSException *e) { orig = NULL; }
    if (!orig) return nil;
    gWCGRCOrig[k] = [NSValue valueWithPointer:(const void *)orig];
    return k;
}
static void WCGRCReloadVisible(void) {
    @try {
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            UIViewController *chat = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
            UITableView *tv = chat.isViewLoaded ? WCGFindTableView(chat.view) : nil;
            if (!tv) continue;
            Class rc = NSClassFromString(@"RichTextView");
            for (UITableViewCell *cell in tv.visibleCells) {
                NSMutableArray *st = [NSMutableArray arrayWithObject:cell.contentView];
                int n = 0;
                while (st.count && n++ < 200) {
                    UIView *v = st.lastObject; [st removeLastObject];
                    if (rc && [v isKindOfClass:rc]) { objc_setAssociatedObject(v, &kWCGRCDirtyKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); [v setNeedsLayout]; [v setNeedsDisplay]; [v.layer setNeedsDisplay]; continue; }
                    [st addObjectsFromArray:v.subviews];
                }
            }
            [tv reloadData];
        }
    } @catch (__unused NSException *e) {}
}
void WCGRichColorInstall(void) {
    if (gWCGRCInstalled) return;
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ WCGRichColorInstall(); }); return; }
    Class rc = NSClassFromString(@"RichTextView");
    if (!rc) return;
    gWCGRCInstalled = YES;
    gWCGRCOrig = [NSMutableDictionary dictionary];
    NSMutableArray *ct = [NSMutableArray array], *rv = [NSMutableArray array];
    struct { const char *name; WCGRCCTFn *orig; void *repl; } fns[] = {
        {"CTFramesetterCreateWithAttributedString", &gWCGRCOrigFS, (void *)WCGRCHookFS},
        {"CTTypesetterCreateWithAttributedString", &gWCGRCOrigTS, (void *)WCGRCHookTS},
        {"CTLineCreateWithAttributedString", &gWCGRCOrigLine, (void *)WCGRCHookLine},
    };
    for (size_t i = 0; i < sizeof(fns) / sizeof(fns[0]); i++) {
        void *sym = dlsym(RTLD_DEFAULT, fns[i].name);
        if (!sym) continue;
        void *o = NULL;
        MSHookFunction(sym, fns[i].repl, &o);
        if (o) { *fns[i].orig = (WCGRCCTFn)o; [ct addObject:[NSString stringWithUTF8String:fns[i].name + 2]]; }
    }
    NSArray *specs = @[
        @[@"setContent:", @[@"v@:@"], [NSValue valueWithPointer:(const void *)WCGRCHookSet1]],
        @[@"setAttributedText:", @[@"v@:@"], [NSValue valueWithPointer:(const void *)WCGRCHookSet1]],
        @[@"setArrStyles:withContent:", @[@"v@:@@"], [NSValue valueWithPointer:(const void *)WCGRCHookSet2]],
        @[@"setContent:TargetParserString:", @[@"B@:@@", @"c@:@@"], [NSValue valueWithPointer:(const void *)WCGRCHookSet2B]],
        @[@"layoutSubviews", @[@"v@:"], [NSValue valueWithPointer:(const void *)WCGRCHookVoid0]],
        @[@"forceDisplayInSync", @[@"v@:"], [NSValue valueWithPointer:(const void *)WCGRCHookVoid0]],
        @[@"newAsyncDisplayTask", @[@"@@:"], [NSValue valueWithPointer:(const void *)WCGRCHookTask]],
        @[@"drawRect:", @[@"v@:{CGRect={CGPoint=dd}{CGSize=dd}}"], [NSValue valueWithPointer:(const void *)WCGRCHookDrawRect]],
        @[@"displayLayer:", @[@"v@:@"], [NSValue valueWithPointer:(const void *)WCGRCHookPass1]],
    ];
    for (NSArray *sp in specs) {
        NSString *r = nil;
        @try { r = WCGRCHookOne(rc, sp[0], sp[1], (IMP)[sp[2] pointerValue]); } @catch (__unused NSException *e) { r = nil; }
        if (r) [rv addObject:r];
    }
    WCGDiagLog([NSString stringWithFormat:@"rich color hooks ct=%@ rv=%@", ct.count ? [ct componentsJoinedByString:@","] : @"none", rv.count ? [rv componentsJoinedByString:@","] : @"none"]);
    [[NSNotificationCenter defaultCenter] addObserverForName:kWCGRichColorChangedNote object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *n) { WCGRCReloadVisible(); }];
    WCGRCReloadVisible();   // 已经排好的那几条重排一次
}
// 设置改了（气泡文字颜色 / 退群提示颜色）：没装就装（有颜色才装），再发通知重排可见消息
void WCGRichColorChanged(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL any = WCGBubbleTextCustomLight() != nil || WCGBubbleTextCustomDark() != nil || WCGRCAnyLeaveColor();
        if (any && !gWCGRCInstalled) { WCGRichColorInstall(); return; }   // 装完自己会重排
        if (gWCGRCInstalled) [[NSNotificationCenter defaultCenter] postNotificationName:kWCGRichColorChangedNote object:nil];
    });
}
// 启动时：设过颜色就装（WCGLazyHooksCheck 调）
void WCGRichColorInstallIfNeeded(void) {
    if (gWCGRCInstalled) return;
    if (WCGBubbleTextCustomLight() != nil || WCGBubbleTextCustomDark() != nil || WCGRCAnyLeaveColor()) WCGRichColorInstall();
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
static void WCGBubbleGrpUpdate(UITableView *tv, id key) {
    NSMutableDictionary *tbl = objc_getAssociatedObject(tv, &kWCGBubbleGrpTblKey);
    NSMutableDictionary *ent = tbl[key];
    UIVisualEffectView *g = ent[@"g"];
    NSInteger n = 0, dup = 0;
    NSDictionary *info = nil;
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
    }
    if (!ent) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (!n) {   // 没有可见分段：不动它；1 秒以上没见、并且完全在可见区外才回收
        CFTimeInterval seen = [ent[@"seen"] doubleValue];
        CGRect near = CGRectInset(tv.bounds, 0, -tv.bounds.size.height);   // 0.1-2f：离可见区一屏以内的先留着
        if (now - seen > 1.0 && (!g || !CGRectIntersectsRect(g.frame, near) || tbl.count > 12)) {
            WCGBubbleGrpRecycle(tv, g);   // 0.1-2f：进复用池
            [tbl removeObjectForKey:key];
            if (g) { gWCGBubbleGrpRemoves++; WCGBubbleGrpLog(tv, @"recycle"); }
        }
        return;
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
    for (id k in [tbl allKeys]) WCGBubbleGrpUpdate(tv, k);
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
            if (x != cell && !x.hidden && [NSStringFromClass([x class]) containsString:@"ContentView"]) {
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
                if (![NSStringFromClass([sib class]) containsString:@"ImageView"]) continue;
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
static void WCGBubbleApplyEx(UIView *cell, __unused BOOL propagate) {
    static Class textCls = nil;
    if (!textCls) textCls = NSClassFromString(@"TextMessageCellView");
    // 0.1-2c：文件消息卡片
    if ([NSStringFromClass([cell class]) containsString:@"AppFile"]) { @try { WCGBubbleFileApply(cell); } @catch (__unused NSException *e) {} return; }
    if (!textCls || ![cell isKindOfClass:textCls]) return;
    @try { WCGBubbleTextSync(cell); } @catch (__unused NSException *e) {}   // 0.1-2f 第 4 项：文字颜色最先做，不管玻璃 / 圆角开没开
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
        if (gtv && !WCGBubbleGrpBlocked(cell, host) && !WCGBubbleGrpZFailed(gtv)) {   // 0.1-2f：压不到 cell 下面的表格改每段一块
            WCGBubbleGlassRemove(cell);
            NSString *key = WCGBubbleGrpKeyFor(cell, parent);   // 0.1-2e 第 5 项：按消息本地 ID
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
