// WCGlow · Menu
// 长按菜单样式：图标颜色、隐藏菜单项、重排 + 面板缩小、菜单位置（MMMenuItemData / MMMenuContentView / MMMenuItemView / MMMenuController）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

static CGRect gWCGMenuTargetWin = {{0, 0}, {0, 0}};   // 长按目标在窗口里的位置，菜单贴多近按它算
static NSTimeInterval gWCGMenuTargetAt = 0;
static CGFloat gWCGMenuShiftApplied = 0;   // 这次菜单已经挪了多少（挪 frame 不用 transform，不然第二排按钮点不到）
static char kWCGMenuGlassKey;
static __weak UIView *gWCGMenuTargetView = nil;   // 0.1-4e：长按的那条消息（setTargetRect:inView: 的 view）和它里面的矩形
static CGRect gWCGMenuTargetLocal = {{0, 0}, {0, 0}};
static void WCGMsgMenuReanchor(UIView *cv);
static char kWCGMsgMorphUntilKey;   // 0.1-4k 第 3 项
static char kWCGMsgMorphFinKey;     // 0.1-4m-c 第 1a 项：长出来的终点（面板 frame）
static char kWCGMsgMorphCsKey;      // 0.1-4m-c 第 1a 项：长出来前先藏起来、还没开始淡入的菜单项（开始动画时清掉）
static NSUInteger gWCGMsgOpenGen = 0;   // 0.1-4m-c 第 1a 项：第几次打开（setTargetRect / didMoveToWindow / setMenuVisible:YES）
static __weak UIView *gWCGMsgGhost = nil;   // 0.1-4m-d 第 1 项：关菜单时缩回气泡的替身（主窗口上）；新一次打开立刻拿掉
static BOOL WCGMsgMorphBusy(UIView *cv) { NSNumber *u = cv ? objc_getAssociatedObject(cv, &kWCGMsgMorphUntilKey) : nil; return u && CACurrentMediaTime() < u.doubleValue; }
static void WCGMsgMorphSetBusy(UIView *cv, CFTimeInterval dur) { if (cv) objc_setAssociatedObject(cv, &kWCGMsgMorphUntilKey, dur > 0 ? @(CACurrentMediaTime() + dur) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
static char kWCGMenuTintKey;
// v52：菜单现场图标真正的显示色（从第一个菜单项的图标 tint 读到，
// 见 WCGStyleMenuContentView）；复用/小丑图标用它来染，跟别的图标一样亮。
static UIColor *gWCGMenuIconColor;
NSString *gWCGPendingText = nil;
CMessageWrap *gWCGClownWrap = nil;

static UIColor *WCGDominantColorOfImageRaw(UIImage *image);
// 0.1-4b 第 1b 项：同一张图只采样一次（「复制」图标每次长按都是同一个 UIImage）
static UIColor *WCGDominantColorOfImage(UIImage *image) {
    if (!image) return nil;
    static NSMapTable *memo = nil;
    if (!memo) memo = [NSMapTable weakToStrongObjectsMapTable];
    id v = [memo objectForKey:image];
    if (v) return [v isKindOfClass:[UIColor class]] ? v : nil;
    UIColor *c = WCGDominantColorOfImageRaw(image);
    [memo setObject:c ?: (id)[NSNull null] forKey:image];
    return c;
}
static UIColor *WCGDominantColorOfImageRaw(UIImage *image) {
    CGImageRef cg = image.CGImage;
    if (!cg) return nil;
    size_t w = CGImageGetWidth(cg), h = CGImageGetHeight(cg);
    if (w == 0 || h == 0 || w > 512 || h > 512) return nil;
    size_t bytesPerRow = w * 4;
    NSMutableData *data = [NSMutableData dataWithLength:h * bytesPerRow];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(data.mutableBytes, w, h, 8, bytesPerRow, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(ctx);
    const unsigned char *px = (const unsigned char *)data.bytes;
    NSCountedSet *counts = [NSCountedSet set];
    NSMutableDictionary *sample = [NSMutableDictionary dictionary];
    for (size_t i = 0; i < w * h; i++) {
        unsigned char r = px[i * 4], g = px[i * 4 + 1], b = px[i * 4 + 2], a = px[i * 4 + 3];
        if (a < 128) continue;
        int key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
        NSNumber *n = @(key);
        [counts addObject:n];
        if (!sample[n]) sample[n] = @[@(r), @(g), @(b)];
    }
    NSNumber *best = nil;
    NSUInteger bestCount = 0;
    for (NSNumber *n in counts) {
        NSUInteger c = [counts countForObject:n];
        if (c > bestCount) { bestCount = c; best = n; }
    }
    if (!best) return nil;
    NSArray *rgb = sample[best];
    return [UIColor colorWithRed:[rgb[0] floatValue] / 255.0 green:[rgb[1] floatValue] / 255.0 blue:[rgb[2] floatValue] / 255.0 alpha:1.0];
}

// 把 SF Symbol 按给定颜色实心渲染出来（颜色直接 bake 进图片，
// 不走模板 tint，所以显示色就是传进来的颜色；菜单每次长按都重建，
// 模式切换后下一次长按自动取到新模式的颜色）。
static UIImage *WCGSymbolImageWithColor(NSString *name, UIColor *color) {
    if (!name || !color) return nil;
    // 0.1-4b 第 1b 项：按「符号名 + 颜色」缓存（以前每次长按都重画一遍，菜单出来前多一截）
    static NSCache *cache = nil;
    if (!cache) { cache = [NSCache new]; cache.countLimit = 16; }
    CGFloat cr = 0, cg = 0, cb = 0, ca = 0;
    [color getRed:&cr green:&cg blue:&cb alpha:&ca];
    NSString *ck = [NSString stringWithFormat:@"%@|%.3f|%.3f|%.3f|%.3f", name, cr, cg, cb, ca];
    UIImage *hit = [cache objectForKey:ck];
    if (hit) return hit;
    UIImage *symbol = nil;
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightBlack];
        symbol = [UIImage systemImageNamed:name withConfiguration:cfg];
    }
    if (!symbol) return nil;
    CGSize size = symbol.size;
    if (size.width <= 0 || size.height <= 0) return nil;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        [symbol drawInRect:CGRectMake(0, 0, size.width, size.height)];
        [color setFill];
        CGContextSetBlendMode(c, kCGBlendModeSourceIn);
        CGContextFillRect(c, CGRectMake(0, 0, size.width, size.height));
    }];
    UIImage *out = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    if (out) [cache setObject:out forKey:ck];
    return out;
}

// 菜单图标的颜色：跟「复制」那一项在屏幕上的实际显示色取齐。
// v54：面板在浅色/深色模式都是深色的，别的图标都是白色。
// 复制图标的位图在浅色模式是灰色模板图，采样出来是中灰（亮度 0.15～0.85），
// 直接用就会让图标发灰；现场读到的 tint 也可能带灰或带透明度。
// 所以：只有近白（亮度 ≥ 0.85）且不透明（alpha ≥ 0.99）的采样才可信，
// 其他一律用纯白——面板是深色的，纯白就是别的图标那个亮度。
// v13 的教训别反过来：近白采样是可信的（位图本身就是白的），不要换掉。
static UIColor *WCGMenuIconColorForItem(id copyItem) {
    UIColor *color = nil;
    @try {
        id icon = [copyItem valueForKey:@"iconImage"];
        if ([icon isKindOfClass:[UIImage class]]) color = WCGDominantColorOfImage(icon);
    } @catch (__unused NSException *e) {}
    if (color) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([color getRed:&r green:&g blue:&b alpha:&a]) {
            CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
            if (lum >= 0.85 && a >= 0.99) return color;
        }
    }
    UIColor *cached = gWCGMenuIconColor;
    if (cached) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([cached getRed:&r green:&g blue:&b alpha:&a]) {
            CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
            if (lum >= 0.85 && a >= 0.99) return cached;
        }
    }
    return [UIColor whiteColor];
}

// 菜单图标：按给定的 SF Symbol 名字渲染，画不出来才回退到直接用「复制」的图标。
// 复用用上下双箭头（arrow.up.arrow.down），小丑用戏剧面具（theatermasks）。
// v53：微信的菜单图标是实心粗体（填满的形状），SF Symbol 默认的 Regular
// 细描边看着就暗一截——改成 Black 粗体（见 WCGSymbolImageWithColor），
// 小丑再优先用实心版 theatermasks.fill，跟别的图标一个质感。
static UIImage *WCGMatchedSymbolIcon(NSString *symbolName, id copyItem) {
    UIColor *color = WCGMenuIconColorForItem(copyItem);
    UIImage *img = WCGSymbolImageWithColor(symbolName, color);
    if (img) return img;
    @try {
        id icon = [copyItem valueForKey:@"iconImage"];
        if ([icon isKindOfClass:[UIImage class]]) return icon;
    } @catch (__unused NSException *e) {}
    return nil;
}

UIImage *WCGReuseMenuIcon(id copyItem) {
    return WCGMatchedSymbolIcon(@"arrow.up.arrow.down", copyItem);
}

UIImage *WCGClownMenuIcon(id copyItem) {
    // 先试实心版 theatermasks.fill，没有（老系统没有这个符号）再试描边版 theatermasks。
    UIColor *color = WCGMenuIconColorForItem(copyItem);
    UIImage *img = WCGSymbolImageWithColor(@"theatermasks.fill", color);
    if (img) return img;
    return WCGMatchedSymbolIcon(@"theatermasks", copyItem);
}

// ---------- 隐藏菜单按钮：按名字隐藏长按菜单里的项 ----------
// 二级设置页里的「隐藏菜单按钮」那一行，点一下弹输入框。
// 输入要隐藏的按钮名字，多个用中文逗号，分隔，例如：转语，复读鸡。
// 存在 NSUserDefaults 的 WCGlowHiddenMenuTitles（原始输入串）。
NSSet *WCGHiddenMenuTitles(void) {
    NSString *raw = [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyHiddenMenuTitles];
    if (!raw.length) return nil;
    NSMutableSet *set = [NSMutableSet set];
    NSCharacterSet *seps = [NSCharacterSet characterSetWithCharactersInString:@",，\n"];
    for (NSString *part in [raw componentsSeparatedByCharactersInSet:seps]) {
        NSString *t = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length) [set addObject:t];
    }
    return set.count ? set : nil;
}

// 设置行右边显示的摘要：没填显示「未隐藏」，太长截断。
NSString *WCGHiddenMenuSummary(void) {
    NSString *raw = [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyHiddenMenuTitles];
    NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!t.length) return @"未隐藏";
    if (t.length > 12) return [[t substringToIndex:12] stringByAppendingString:@"…"];
    return t;
}

// ---------- 长按菜单：隐藏后自动重排 + 面板缩小（v18，换成数据层做法） ----------
// v17 的教训：渲染完再动手改 view（删 view、换 _menuItemViews、改 bounds/center）
// 有两个坏处——① 面板位置算错了（第一次重排时箭头还没建出来，底边没守住，
// 面板整体偏高一格）；② 第二次长按直接闪退（删掉的 view 还被控制器那边引用着，
// 再长按就踩到已释放的 view）。
// v18 改成在数据出生时就过滤：hook MMMenuItemData 的 initWithItemRows:...，
// 把要隐藏的项在布局算出来之前就拿掉，再按 maxCountPerLine 重新排成紧凑行，
// 微信自己的布局按紧凑数据算尺寸和位置，面板自然就小了、位置也是对的，
// 不动任何 view，也就不会闪退。只对长按菜单动手（里面有「复制」或「转发」才过滤）。
%hook MMMenuItemData
- (id)initWithItemRows:(id)rows screenWidth:(double)screenWidth maxCountPerLine:(long long)maxCountPerLine menuStyle:(long long)menuStyle customHeaderView:(id)customHeaderView minWidth:(double)minWidth menuItemInnerGap:(double)menuItemInnerGap menuItemWidth:(double)menuItemWidth {
    id useRows = rows;
    @try {
        NSSet *hidden = WCGHiddenMenuTitles();
        if (hidden.count && [rows isKindOfClass:[NSArray class]]) {
            NSMutableArray *flat = [NSMutableArray array];
            NSUInteger total = 0;
            BOOL isLongPressMenu = NO;
            for (NSArray *row in (NSArray *)rows) {
                if (![row isKindOfClass:[NSArray class]]) continue;
                total += row.count;
                for (id it in row) {
                    NSString *t = nil;
                    @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    if ([t isEqualToString:@"复制"] || [t isEqualToString:@"转发"]) isLongPressMenu = YES;
                    if (![hidden containsObject:t]) [flat addObject:it];
                }
            }
            if (isLongPressMenu && flat.count > 0 && flat.count < total) {
                long long perLine = maxCountPerLine > 0 ? maxCountPerLine : 5;
                NSMutableArray *newRows = [NSMutableArray array];
                for (NSUInteger i = 0; i < flat.count; i += (NSUInteger)perLine) {
                    NSRange range = NSMakeRange(i, MIN((NSUInteger)perLine, flat.count - i));
                    [newRows addObject:[flat subarrayWithRange:range]];
                }
                useRows = newRows;
            }
        }
    } @catch (__unused NSException *e) {}
    return %orig(useRows, screenWidth, maxCountPerLine, menuStyle, customHeaderView, minWidth, menuItemInnerGap, menuItemWidth);
}
%end

// ================= 0.1-4 第 6 项：消息菜单液态玻璃（tag 82，WCGlowMsgMenuGlass，默认关）=================
// 长按消息的菜单（MMMenuContentView，灰色圆角面板：复制 / 转发 / 引用 / 删除 / 多选 / 翻译 / 复用 / 小丑…）：
//   开着：v50 那层深色磨砂（kWCGMenuGlassKey）换成液态玻璃（WCGLiquidGlassEffect，iOS 26 以下系统材质模糊，跟浅深色走），tag 9511；
//   用户调的黑层（kWCGMenuTintKey）alpha 0；每个菜单项（menuItemViews）的图标（getIconImageView）换成模板图、tintColor = labelColor，
//   文字（textLabel）labelColor；面板里细线（≤1pt 宽或高、另一边 ≥10pt 的 UIView / UIImageView）= separatorColor。全是动态色，浅深色切换自己跟；
//   另外 traitCollectionDidChange:（WCGHookOwnOrAdd，第一次用时装）再整套刷一遍。按钮 / 动作都是微信的，不碰。
//   关着：玻璃换回深色磨砂（菜单每次长按重建，图标 / 字下次就是微信原样）。
// 诊断 `msg menu dump`（第一次出现时一次：菜单视图链、窗口、容器、每项子视图）、`msg menu glass items= icons= seps= glass=`（变了才记）、`msg menu trait hook how=`（一次）。
static BOOL WCGMsgMenuGlassRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyMsgMenuGlass]; }
// 0.1-4b 第 1a 项：tag 83「菜单背景着色」——菜单背景颜色 + 浅 / 深色透明度那层（kWCGMenuTintKey）自己的开关。
//   以前这层一直生效，没存过这个键 = 开（保留原样）；关 = 这层 alpha 0。tag 82 玻璃开着时只用玻璃，这层永远 alpha 0（用户：只用玻璃）。
static BOOL WCGMenuBgTintRead(void) { id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyMenuBgTint]; return v ? [v boolValue] : YES; }
BOOL WCGMenuBgTintEnabled(void) { WCG_PREF_CACHED(BOOL, WCGMenuBgTintRead()); }
static char kWCGMenuStyleSigKey;
BOOL WCGMsgMenuGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGMsgMenuGlassRead()); }
static void WCGMsgMenuDump(UIView *cv) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSMutableString *m = [NSMutableString stringWithFormat:@"msg menu dump cls=%@ frame=%@ win=%@ chain=", NSStringFromClass(object_getClass(cv)), NSStringFromCGRect(cv.frame), cv.window ? NSStringFromClass(object_getClass(cv.window)) : @"-"];
    int k = 0;
    for (UIView *x = cv.superview; x && k < 4; x = x.superview, k++) [m appendFormat:@"%@%@", k ? @"<" : @"", NSStringFromClass(object_getClass(x))];
    NSMutableArray *st = [NSMutableArray array];
    for (UIView *x in [cv.subviews reverseObjectEnumerator]) [st addObject:@[x, @1]];
    int n = 0;
    while (st.count && n < 90 && m.length < 3200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        n++;
        NSString *t = [x isKindOfClass:[UILabel class]] ? ((UILabel *)x).text : nil;
        NSString *img = ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image) ? [NSString stringWithFormat:@" img=%.0fx%.0f rm=%ld", ((UIImageView *)x).image.size.width, ((UIImageView *)x).image.size.height, (long)((UIImageView *)x).image.renderingMode] : @"";
        [m appendFormat:@" | L%d %@%@%@%@%@", d, NSStringFromClass(object_getClass(x)), NSStringFromCGRect(x.frame), x.hidden ? @"(h)" : @"", t.length ? [NSString stringWithFormat:@"[%@]", t] : @"", img];
        if (d < 4) for (UIView *sv in [x.subviews reverseObjectEnumerator]) [st addObject:@[sv, @(d + 1)]];
    }
    WCGDiagLog(m);
}
static void WCGMsgMenuGlassStyle(MMMenuContentView *cv, UIVisualEffectView *glass, UIView *tint);
static IMP gWCGMsgMenuTraitOrig = NULL; static BOOL gWCGMsgMenuTraitAdd = NO;
static void WCGMsgMenuTraitChanged(UIView *self, SEL _cmd, UITraitCollection *prev) {
    IMP o = gWCGMsgMenuTraitAdd ? class_getMethodImplementation(class_getSuperclass(NSClassFromString(@"MMMenuContentView")), _cmd) : gWCGMsgMenuTraitOrig;
    if (o) ((void (*)(id, SEL, id))o)(self, _cmd, prev);
    if (!WCGMsgMenuGlassEnabled()) return;
    @try { WCGMsgMenuGlassStyle((MMMenuContentView *)self, objc_getAssociatedObject(self, &kWCGMenuGlassKey), objc_getAssociatedObject(self, &kWCGMenuTintKey)); } @catch (__unused NSException *e) {}
}
static void WCGMsgMenuTraitHook(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    Class c = NSClassFromString(@"MMMenuContentView");
    NSString *how = nil;
    if (c) gWCGMsgMenuTraitOrig = WCGHookOwnOrAdd(c, @selector(traitCollectionDidChange:), (IMP)WCGMsgMenuTraitChanged, &how);
    gWCGMsgMenuTraitAdd = [how isEqualToString:@"add"];
    WCGDiagLog([NSString stringWithFormat:@"msg menu trait hook how=%@", how ?: @"-"]);
}
static void WCGMsgMenuGlassStyle(MMMenuContentView *cv, UIVisualEffectView *glass, UIView *tint) {
    if (!cv) return;
    BOOL on = WCGMsgMenuGlassEnabled();
    if (!on) {
        if (glass.tag == kWCGTagMsgMenuGlass) { glass.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]; glass.tag = 0; }
        return;
    }
    WCGMsgMenuTraitHook();
    WCGMsgMenuDump(cv);
    UIVisualEffect *eff = WCGLiquidGlassEffect();
    if (glass) {
        if (glass.tag != kWCGTagMsgMenuGlass) { glass.effect = eff ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]; glass.tag = kWCGTagMsgMenuGlass; }
    }
    if (tint && tint.alpha > 0) tint.alpha = 0;
    // 0.1-4b 第 1b 项：同一个菜单、项数 / 尺寸 / 浅深色没变 = 已经染过，layoutSubviews 不再整套重做
    NSArray *itemsNow = [cv respondsToSelector:@selector(menuItemViews)] ? [cv menuItemViews] : nil;
    NSUInteger tmplN = 0;   // 已经是模板图的图标数（微信换回原图 → 签名变 → 再染）
    for (UIView *iv in itemsNow) if ([iv respondsToSelector:@selector(getIconImageView)]) { id x = [(MMMenuItemView *)iv getIconImageView]; if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image.renderingMode == UIImageRenderingModeAlwaysTemplate) tmplN++; }
    NSString *sig = [NSString stringWithFormat:@"%lu|%lu|%.0fx%.0f|%ld|%d", (unsigned long)itemsNow.count, (unsigned long)tmplN, cv.bounds.size.width, cv.bounds.size.height, (long)cv.traitCollection.userInterfaceStyle, glass.tag == kWCGTagMsgMenuGlass];
    if ([sig isEqualToString:objc_getAssociatedObject(cv, &kWCGMenuStyleSigKey) ?: @""]) return;
    objc_setAssociatedObject(cv, &kWCGMenuStyleSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
    UIColor *fg = [UIColor labelColor];
    NSUInteger nItems = 0, nIcons = 0, nSeps = 0;
    NSArray *items = [cv respondsToSelector:@selector(menuItemViews)] ? [cv menuItemViews] : nil;
    for (UIView *iv in items) {
        if (![iv isKindOfClass:[UIView class]]) continue;
        nItems++;
        UIImageView *icon = nil;
        if ([iv respondsToSelector:@selector(getIconImageView)]) { id x = [(MMMenuItemView *)iv getIconImageView]; if ([x isKindOfClass:[UIImageView class]]) icon = x; }
        if (icon.image) {
            if (icon.image.renderingMode != UIImageRenderingModeAlwaysTemplate) icon.image = [icon.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            if (icon.tintColor != fg) icon.tintColor = fg;
            nIcons++;
        }
        UILabel *lab = nil;
        if ([iv respondsToSelector:@selector(textLabel)]) { id x = [(MMMenuItemView *)iv textLabel]; if ([x isKindOfClass:[UILabel class]]) lab = x; }
        if (lab && lab.textColor != fg) lab.textColor = fg;
        for (UIView *sub in iv.subviews) {   // 按钮自己的字 / 图（有的项是 UIButton）
            if ([sub isKindOfClass:[UIButton class]]) {
                UIButton *b = (UIButton *)sub;
                if ([b titleColorForState:UIControlStateNormal] != fg && [b titleForState:UIControlStateNormal].length) [b setTitleColor:fg forState:UIControlStateNormal];
                if (b.tintColor != fg) b.tintColor = fg;
            }
        }
    }
    // 细线（分隔线）
    NSMutableArray *q = [NSMutableArray arrayWithArray:cv.subviews];
    NSUInteger qi = 0;
    while (qi < q.count && qi < 300) {
        UIView *x = q[qi++];
        if (x == glass || x == tint) continue;
        CGSize z = x.bounds.size;
        BOOL thin = (z.width <= 1.01 && z.height >= 10) || (z.height <= 1.01 && z.width >= 10);
        if (thin && x.subviews.count == 0 && ![x isKindOfClass:[UILabel class]]) {
            if ([x isKindOfClass:[UIImageView class]]) {
                UIImageView *v = (UIImageView *)x;
                if (v.image && v.image.renderingMode != UIImageRenderingModeAlwaysTemplate) v.image = [v.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
                v.tintColor = [UIColor separatorColor];
            }
            if (x.backgroundColor) x.backgroundColor = [UIColor separatorColor];
            nSeps++;
            continue;
        }
        [q addObjectsFromArray:x.subviews];
    }
    WCGDiagOnChange([NSString stringWithFormat:@"msg menu glass items=%lu icons=%lu seps=%lu glass=%d", (unsigned long)nItems, (unsigned long)nIcons, (unsigned long)nSeps, eff != nil], nil);
}

// v50：长按菜单磨砂透明 + 圆角可调 + 背景深浅可调 + 去小三角。
// 面板底色清掉（customBackgroundColor 负责填底色），背后贴一层深色磨砂，
// 再盖一层用户选的颜色（深浅按模式分开调），圆角按设置页的滑杆来；
// 磨砂和黑层只建一次，之后只改尺寸、圆角和透明度。
// 小三角（arrowImageView）只清透明度、不改 hidden，还占着位置。
// 面板自适应高度——按按钮的外接矩形算，有多少按钮就多高；
// contentView 本身不开 masksToBounds，只裁磨砂和黑层。
// 磨砂/黑层被微信清掉过就重新贴回。
static void WCGStyleMenuContentView(MMMenuContentView *contentView) {
    if (!contentView) return;
    @try {
        CGFloat r = WCGMenuCornerRadius();
        contentView.layer.cornerRadius = r;
        contentView.backgroundColor = [UIColor clearColor];
        if ([contentView respondsToSelector:@selector(setCustomBackgroundColor:)]) {
            [contentView setCustomBackgroundColor:[UIColor clearColor]];
        }
        // 小三角藏掉——只把透明度清零，不改 hidden，这样它还占着位置、
        // 面板底部就不会往上缩（v47 用 hidden 藏，面板底部比原版高了一截）。
        if ([contentView respondsToSelector:@selector(arrowImageView)]) {
            UIView *arrow = [contentView arrowImageView];
            if (arrow) arrow.alpha = 0;
        }
        // 面板区域：自适应高度——按按钮多少算，不用固定高度。
        // 优先用菜单项容器的 frame——它就是原版面板那块（带原版的内边距），
        // 最准；容器拿不到或跟内容视图一样大时，再按按钮的外接矩形算
        // （上下左右各留一点边）；按钮还没排好位时回退到抠小三角的算法。
        // 小三角那截本来就不在容器/按钮框里，自然被抠掉。
        CGRect panelRect = contentView.bounds;
        UIView *containerView = nil;
        if ([contentView respondsToSelector:@selector(menuItemContainerView)]) containerView = [contentView menuItemContainerView];
        if (containerView && !CGRectIsEmpty(containerView.frame) && containerView.frame.size.height < contentView.bounds.size.height - 1) {
            panelRect = containerView.frame;
        } else {
            NSArray *itemViews = nil;
            if ([contentView respondsToSelector:@selector(menuItemViews)]) itemViews = [contentView menuItemViews];
            CGRect box = CGRectNull;
            for (UIView *iv in itemViews) {
                if (!iv || iv.hidden) continue;
                CGRect f = [iv convertRect:iv.bounds toView:contentView];
                if (CGRectIsEmpty(f)) continue;
                box = CGRectIsNull(box) ? f : CGRectUnion(box, f);
            }
            if (!CGRectIsNull(box) && box.size.height > 0) {
                panelRect = CGRectInset(box, -8, -8);
                panelRect = CGRectIntersection(panelRect, contentView.bounds);
            } else {
                UIView *arrowView = nil;
                if ([contentView respondsToSelector:@selector(arrowImageView)]) arrowView = [contentView arrowImageView];
                if (arrowView && !CGRectIsEmpty(arrowView.frame)) {
                    CGRect af = arrowView.frame;
                    if (af.origin.y + af.size.height >= contentView.bounds.size.height - 1) {
                        panelRect = CGRectMake(0, 0, contentView.bounds.size.width, af.origin.y);
                    } else if (af.origin.y <= 1) {
                        CGFloat top = af.origin.y + af.size.height;
                        panelRect = CGRectMake(0, top, contentView.bounds.size.width, contentView.bounds.size.height - top);
                    }
                }
            }
        }
        UIVisualEffectView *glass = objc_getAssociatedObject(contentView, &kWCGMenuGlassKey);
        if (!glass) {
            glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
            glass.userInteractionEnabled = NO;
            objc_setAssociatedObject(contentView, &kWCGMenuGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (glass.superview != contentView) [contentView insertSubview:glass atIndex:0];
        else [contentView sendSubviewToBack:glass];
        BOOL morphBusy = WCGMsgMorphBusy(contentView);   // 0.1-4k 第 3 项：长出来 / 缩回去中不抢玻璃的 frame / 圆角
        if (!morphBusy) {
        glass.frame = panelRect;
        glass.layer.cornerRadius = r;
        }
        glass.layer.masksToBounds = YES;
        // 黑层：盖在磨砂上，调菜单背景深浅；颜色用户自己选，深浅按模式分开记。
        UIView *tint = objc_getAssociatedObject(contentView, &kWCGMenuTintKey);
        if (!tint) {
            tint = [[UIView alloc] init];
            tint.userInteractionEnabled = NO;
            objc_setAssociatedObject(contentView, &kWCGMenuTintKey, tint, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (tint.superview != contentView) [contentView insertSubview:tint atIndex:1];
        if (!morphBusy) {
        tint.frame = panelRect;
        tint.layer.cornerRadius = r;
        }
        tint.layer.masksToBounds = YES;
        BOOL isDark = (contentView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        tint.backgroundColor = WCGMenuBgColor();
        tint.alpha = (WCGMsgMenuGlassEnabled() || !WCGMenuBgTintEnabled()) ? 0 : (isDark ? WCGMenuBgDarkAlpha() : WCGMenuBgLightAlpha());   // 0.1-4b：tag 83 关 / tag 82 玻璃开 = 不着色
        @try { WCGMsgMenuGlassStyle(contentView, glass, tint); } @catch (__unused NSException *e) {}   // 0.1-4 第 6 项（关着 = 换回深色磨砂）
        // 菜单项容器本身也要透明，不然会把磨砂盖住。
        UIView *container = nil;
        if ([contentView respondsToSelector:@selector(menuItemContainerView)]) container = [contentView menuItemContainerView];
        if (container) container.backgroundColor = [UIColor clearColor];
        // 修菜单离消息远（微信 8.0.81 菜单布局变了）：面板（磨砂那块）跟
        // 小三角所在的那一边之间如果空出一截，就把整个菜单往消息那边挪
        // 过去补上（用 transform，不跟微信抢 frame）。
        @try {
            UIView *arrowV = [contentView respondsToSelector:@selector(arrowImageView)] ? [contentView arrowImageView] : nil;
            CGFloat H = contentView.bounds.size.height;
            CGFloat dy = 0, strip = 0;
            NSString *side = @"?";
            if (arrowV && !CGRectIsEmpty(arrowV.frame) && panelRect.size.height < H - 1) {
                CGRect af = arrowV.frame;
                if (CGRectGetMidY(af) > H / 2) {          // 小三角在下：菜单在消息上方
                    side = @"above";
                    CGFloat gap = CGRectGetMinY(af) - CGRectGetMaxY(panelRect);
                    if (gap > 12) dy = gap;
                    // 8.0.81：小三角下面还空出一截（诊断实测 H=167、箭头底=151，空 16），
                    // 这截就是菜单离消息多出来的距离，往下挪补上。
                    strip = H - CGRectGetMaxY(af);
                    if (strip > 6 && strip > dy) dy = strip;
                } else {                                  // 小三角在上：菜单在消息下方
                    side = @"below";
                    CGFloat gap = CGRectGetMinY(panelRect) - CGRectGetMaxY(af);
                    if (gap > 12) dy = -gap;
                    strip = CGRectGetMinY(af);
                    if (strip > 6 && -strip < dy) dy = -strip;
                }
            } else if (!arrowV && panelRect.size.height < H - 1) {
                side = @"noarrow";
            }
            if (fabs(dy) > 200) dy = 0;
            CGRect win = contentView.window ? [contentView convertRect:contentView.bounds toView:nil] : CGRectZero;
            // 按长按目标的实际位置算距离：面板边离目标边留 8pt，多远挪多少
            // （8.0.81 光补小三角下面那截还不够，锚点本身也离得远）。
            CGFloat gapNow = -999;
            BOOL targetFresh = gWCGMenuTargetAt > 0 &&
                [NSDate timeIntervalSinceReferenceDate] - gWCGMenuTargetAt < 3 &&
                !CGRectIsEmpty(gWCGMenuTargetWin) && contentView.window;
            if (targetFresh && ([side isEqualToString:@"above"] || [side isEqualToString:@"below"])) {
                CGFloat add = 0;
                if ([side isEqualToString:@"above"]) {
                    CGFloat panelBottomWin = win.origin.y + CGRectGetMaxY(panelRect);
                    gapNow = CGRectGetMinY(gWCGMenuTargetWin) - panelBottomWin;
                    add = gapNow - 8;
                } else {
                    CGFloat panelTopWin = win.origin.y + CGRectGetMinY(panelRect);
                    gapNow = panelTopWin - CGRectGetMaxY(gWCGMenuTargetWin);
                    add = -(gapNow - 8);
                }
                if (fabs(add) > 2) {
                    CGFloat total = gWCGMenuShiftApplied + add;
                    if (fabs(total) <= 220) dy = total;   // 靠近屏幕底部的消息菜单能离 160 多，上限给足
                    else dy = gWCGMenuShiftApplied;
                } else dy = gWCGMenuShiftApplied;
            }
            // 挪 frame 不用 transform：transform 挪完第二排按钮的点击落点对不上，
            // 点了没反应还把菜单关掉。frame 挪了点击区域跟着走。
            if (!CGAffineTransformIsIdentity(contentView.transform)) contentView.transform = CGAffineTransformIdentity;
            CGFloat delta = dy - gWCGMenuShiftApplied;
            if (fabs(delta) > 0.5 && contentView.superview) {
                CGRect f = contentView.frame;
                f.origin.y += delta;
                contentView.frame = f;
                gWCGMenuShiftApplied = dy;
                @try { WCGMsgMenuReanchor(contentView); } @catch (__unused NSException *e) {}   // 0.1-4e：弹簧刚开始时挪了 → 按新位置重算来源
            }
            // 菜单窗口自己记着一份 menuFrame 做点击判定，不同步的话第二排
            // 落在原 frame 外面，点了被当成点外面把菜单关掉（第一排还在里面所以没事）。
            if (contentView.window && [contentView.window respondsToSelector:NSSelectorFromString(@"setMenuFrame:")]) {
                CGRect mf = [contentView convertRect:contentView.bounds toView:nil];
                ((void (*)(id, SEL, CGRect))objc_msgSend)(contentView.window, NSSelectorFromString(@"setMenuFrame:"), mf);
            }
        } @catch (__unused NSException *e) {}
        // v52：记下现场图标真正的显示色——复用/小丑图标的染法要用这个
        // （见 WCGMatchedSymbolIcon）。读第一个可见菜单项的图标 tint，
        // 没有就读它的文字色；读到就缓存，下次长按图标就用这个色。
        if (!WCGMsgMenuGlassEnabled()) @try {   // 0.1-4：玻璃开着时图标 / 字是我们设的 labelColor，不当成现场色记
            NSArray *menuViews = nil;
            if ([contentView respondsToSelector:@selector(menuItemViews)]) menuViews = [contentView menuItemViews];
            for (UIView *iv in menuViews) {
                if (!iv || iv.hidden) continue;
                UIColor *t = nil;
                if ([iv respondsToSelector:@selector(getIconImageView)]) {
                    id iconIV = [(MMMenuItemView *)iv getIconImageView];
                    if ([iconIV isKindOfClass:[UIImageView class]]) t = ((UIImageView *)iconIV).tintColor;
                }
                if (!t && [iv respondsToSelector:@selector(textLabel)]) {
                    id lab = [(MMMenuItemView *)iv textLabel];
                    if ([lab isKindOfClass:[UILabel class]]) t = ((UILabel *)lab).textColor;
                }
                if (t) { gWCGMenuIconColor = t; break; }
            }
        } @catch (__unused NSException *e) {}
    } @catch (__unused NSException *e) {}
}

// ================= 0.1-4b 第 1b / 1c 项：消息菜单出现前就染好 + 弹簧动画（tag 84） =================
// 1b：玻璃 / 图标在菜单进窗口之前就染好：updateWithData: 末尾（已有）+ willMoveToWindow:（新窗口非空、第一次）各做一次；
//   第一次真正染上玻璃时记一行 `msg menu apply phase=<update|willMove|layout> win=0|1`（每个进程一次）。复用 / 小丑图标按「符号 + 颜色」缓存，「复制」图标颜色按图缓存。
// 1c：MMMenuController -setMenuVisible:animated:（头文件有、仓库里 WCGHideMenu 已经在调）：开关开着时
//   出现 = 原方法 animated:NO（微信自己的出现动画关掉）→ 菜单内容视图加 CA 弹簧（0.85→1 + 透明→不透明，往长按的消息那边长出来；只加动画、模型值不动，
//   不跟菜单挪位置的 frame 抢）；内容视图 didMoveToWindow 也补一次（0.5 秒内加过就不加）；
//   收起 = 菜单当前样子拍一张快照（tag 9513，放在聊天那个窗口上同一位置）→ 原方法 animated:NO → 快照缩小淡出后拿掉。
//   诊断 `msg menu anim visible= animated= spring=`（每种组合一次）、`msg menu spring phase=`（每种一次）。
static __weak MMMenuContentView *gWCGMenuCV = nil;
static char kWCGMenuSpringAtKey;
static void WCGMsgMenuApplyPhase(MMMenuContentView *cv, NSString *phase) {
    static BOOL logged = NO;
    if (logged || !WCGMsgMenuGlassEnabled()) return;
    UIVisualEffectView *g = objc_getAssociatedObject(cv, &kWCGMenuGlassKey);
    if (g.tag != kWCGTagMsgMenuGlass) return;
    logged = YES;
    WCGDiagLog([NSString stringWithFormat:@"msg menu apply phase=%@ win=%d", phase, cv.window != nil]);
}
// 0.1-4e 第 3 项：来源 = 长按的那条消息（setTargetRect 记下的窗口矩形）朝菜单那一边的边：菜单在消息上面 → 消息上沿，在下面 → 消息下沿；
//   x 在消息和菜单面板横向重叠的范围里取消息中线；大小 = min(消息, 60×24)。不再夹在菜单 bounds 里（0.1-4d 夹住 + 之后菜单 frame 被往下挪，来源跑到消息下面）。
//   没有新鲜的目标 = 菜单中心 24×24。cv 自己 bounds 坐标。
static CGRect WCGMsgMenuSourceEx(UIView *cv, NSString **anchorOut) {
    CGRect b = cv.bounds;
    CGRect src = CGRectMake(CGRectGetMidX(b) - 12, CGRectGetMidY(b) - 12, 24, 24);
    if (anchorOut) *anchorOut = @"center";
    BOOL fresh = gWCGMenuTargetAt > 0 && [NSDate timeIntervalSinceReferenceDate] - gWCGMenuTargetAt < 5 && !CGRectIsEmpty(gWCGMenuTargetWin);
    if (!fresh || !cv.window) return src;
    UIView *tv = gWCGMenuTargetView;
    CGRect t = (tv.window && !CGRectIsEmpty(gWCGMenuTargetLocal)) ? [tv convertRect:gWCGMenuTargetLocal toView:cv] : [cv convertRect:gWCGMenuTargetWin fromView:nil];
    UIView *g = objc_getAssociatedObject(cv, &kWCGMenuGlassKey);
    CGRect pnl = (g && g.superview == cv && !CGRectIsEmpty(g.frame)) ? g.frame : b;
    CGFloat lo = MAX(CGRectGetMinX(t), CGRectGetMinX(pnl) + 16), hi = MIN(CGRectGetMaxX(t), CGRectGetMaxX(pnl) - 16);
    CGFloat x = lo <= hi ? MIN(MAX(CGRectGetMidX(t), lo), hi) : MIN(MAX(CGRectGetMidX(t), CGRectGetMinX(pnl) + 16), CGRectGetMaxX(pnl) - 16);
    BOOL above = CGRectGetMidY(pnl) < CGRectGetMidY(t);   // 菜单在消息上面
    CGFloat y = above ? CGRectGetMinY(t) : CGRectGetMaxY(t);
    CGFloat w = MAX(MIN(t.size.width, 60), 12), h = MAX(MIN(t.size.height, 24), 12);
    if (anchorOut) *anchorOut = above ? @"top" : @"bottom";
    return CGRectMake(x - w / 2.0, y - h / 2.0, w, h);
}
static CGRect WCGMsgMenuSource(UIView *cv) { return WCGMsgMenuSourceEx(cv, NULL); }
// 菜单从消息「下面」出来：动画期间把那条消息的快照放在菜单上面（同一位置，tag 9517），消息和快照一起轻按 0.97，完了快照淡掉
static void WCGMsgMenuSrcProxy(UIView *cv) {
    UIView *tv = gWCGMenuTargetView;
    if (!tv.window || !cv.window || CGRectIsEmpty(gWCGMenuTargetLocal)) return;
    WCGPressPulse(tv, 0.97);
    for (UIView *x in [cv.window.subviews copy]) if (x.tag == kWCGTagMsgMenuSrcProxy) [x removeFromSuperview];
    UIView *snap = [tv resizableSnapshotViewFromRect:gWCGMenuTargetLocal afterScreenUpdates:NO withCapInsets:UIEdgeInsetsZero];
    if (!snap) return;
    snap.frame = [tv convertRect:gWCGMenuTargetLocal toView:cv.window];
    snap.tag = kWCGTagMsgMenuSrcProxy;
    snap.userInteractionEnabled = NO;
    [cv.window addSubview:snap];
    WCGPressPulse(snap, 0.97);
    __weak UIView *ws = snap;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.42 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.12 animations:^{ ws.alpha = 0; } completion:^(__unused BOOL f) { [ws removeFromSuperview]; }];
    });
}
// ================= 0.1-4k 第 3 项：消息菜单从气泡长出来 / 缩回气泡 =================
// 开：菜单玻璃（+ 着色层）先摆在长按的那条气泡那块（菜单内容视图坐标，圆角 = 气泡的：我们的气泡玻璃 tag 9484 的圆角，没有就目标视图的，再没有 min(18, 高/2)），
//   下一帧弹簧（0.5 秒、阻尼 0.8）长到面板位置 / 圆角，菜单项 40%（0.2 秒）后淡入；期间样式函数不抢玻璃 frame（WCGMsgMorphBusy）。
// 关（0.1-4m-d）：原方法 setMenuVisible:NO animated:NO 立刻调（微信自己的菜单状态不再被拖着）；缩回动画放在主窗口的替身上（WCGMsgMenuGhostOut）。
// 气泡玻璃在微信聊天窗口的格子里、菜单在菜单自己的窗口里：不挪微信格子就进不了同一个 UIGlassContainerEffect，所以只做长出来（mode=grow）。
//   `msg menu morph mode=grow r=`（一次）。tag 84 关着 = 原样。
static BOOL WCGMsgBubbleRect(UIView *cv, CGRect *rectOut, CGFloat *rOut) {
    UIView *tv = gWCGMenuTargetView;
    if (!tv.window || !cv.window || CGRectIsEmpty(gWCGMenuTargetLocal)) return NO;
    CGRect t = gWCGMenuTargetLocal;
    UIView *root = tv;
    for (int i = 0; i < 4 && root.superview && ![root isKindOfClass:[UITableViewCell class]] && ![root.superview isKindOfClass:[UIScrollView class]]; i++) root = root.superview;
    UIView *best = nil; CGFloat bestA = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[root, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 300) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag == kWCGTagBubbleGlass && !x.hidden && x.alpha > 0.01) {
            CGRect f = [x convertRect:x.bounds toView:tv];
            CGRect in = CGRectIntersection(f, t);
            CGFloat a = CGRectIsNull(in) ? 0 : in.size.width * in.size.height;
            if (a > bestA) { bestA = a; best = x; }
        }
        if (d < 6) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    CGRect r; CGFloat rad;
    if (best) { r = [best convertRect:best.bounds toView:cv]; rad = best.layer.cornerRadius; }
    else {
        r = [tv convertRect:t toView:cv];
        rad = (tv.layer.cornerRadius > 0.5 && fabs(tv.bounds.size.width - t.size.width) < 2 && fabs(tv.bounds.size.height - t.size.height) < 2) ? tv.layer.cornerRadius : MIN(18, t.size.height / 2.0);
    }
    if (CGRectIsEmpty(r) || r.size.width < 4 || r.size.height < 4) return NO;
    rad = MAX(0, MIN(rad, MIN(r.size.width, r.size.height) / 2.0));
    if (rectOut) *rectOut = r;
    if (rOut) *rOut = rad;
    return YES;
}
static NSArray *WCGMsgMenuMorphContent(MMMenuContentView *cv, UIView *glass, UIView *tint) {
    UIView *arrow = [cv respondsToSelector:@selector(arrowImageView)] ? [cv arrowImageView] : nil;
    NSMutableArray *a = [NSMutableArray array];
    for (UIView *x in cv.subviews) if (x != glass && x != tint && x != arrow && !x.hidden) [a addObject:x];
    return a;
}
static BOOL WCGMsgMenuMorphOpen(MMMenuContentView *cv) {
    UIView *glass = objc_getAssociatedObject(cv, &kWCGMenuGlassKey), *tint = objc_getAssociatedObject(cv, &kWCGMenuTintKey);
    if (!glass || glass.superview != cv || CGRectIsEmpty(glass.frame)) return NO;
    CGRect br; CGFloat bR = 0;
    if (!WCGMsgBubbleRect(cv, &br, &bR)) return NO;
    CGRect fin = glass.frame; CGFloat finR = glass.layer.cornerRadius;
    UIView *tn = tint.superview == cv ? tint : nil;
    NSArray *cs = WCGMsgMenuMorphContent(cv, glass, tn);
    BOOL clip = cv.clipsToBounds;
    WCGMsgMorphSetBusy(cv, 0.8);
    objc_setAssociatedObject(cv, &kWCGMsgMorphFinKey, [NSValue valueWithCGRect:fin], OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // 0.1-4m-c：看门狗直接放到终点用
    [UIView performWithoutAnimation:^{
        [glass.layer removeAllAnimations]; [tn.layer removeAllAnimations];
        cv.clipsToBounds = NO;
        glass.frame = br; glass.layer.cornerRadius = bR;
        tn.frame = br; tn.layer.cornerRadius = bR;
        for (UIView *x in cs) x.alpha = 0;
        [glass layoutIfNeeded];
    }];
    objc_setAssociatedObject(cv, &kWCGMsgMorphCsKey, cs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak MMMenuContentView *wc = cv; __weak UIView *wg = glass, *wt = tn;
    dispatch_async(dispatch_get_main_queue(), ^{   // 起点那一帧先提交
        MMMenuContentView *c = wc; UIView *g = wg, *t = wt;
        if (c) objc_setAssociatedObject(c, &kWCGMsgMorphCsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!c.window || !g) {
            [UIView performWithoutAnimation:^{ g.frame = fin; g.layer.cornerRadius = finR; t.frame = fin; t.layer.cornerRadius = finR; for (UIView *x in cs) x.alpha = 1; }];
            WCGMsgMorphSetBusy(c, 0); c.clipsToBounds = clip;
            return;
        }
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
            g.frame = fin; g.layer.cornerRadius = finR; t.frame = fin; t.layer.cornerRadius = finR; [g layoutIfNeeded];
        } completion:^(__unused BOOL f) {
            MMMenuContentView *c2 = wc;
            if (!c2) return;
            WCGMsgMorphSetBusy(c2, 0); c2.clipsToBounds = clip; [c2 setNeedsLayout];
        }];
        [UIView animateWithDuration:0.22 delay:0.2 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
            for (UIView *x in cs) x.alpha = 1;
        } completion:nil];
    });
    static BOOL logged = NO;
    if (!logged) { logged = YES; WCGDiagLog([NSString stringWithFormat:@"msg menu morph mode=grow r=%.1f src=%@ fin=%@", bR, NSStringFromCGRect(br), NSStringFromCGRect(fin)]); }
    return YES;
}
// ================= 0.1-4m-c 第 1a 项：消息菜单打开看门狗 + 每次打开复位 =================
// 设备诊断 cc9cb6fe3f51（0.1-4m-b）：失败的那次 `msg menu glass items=5` 之后菜单一直看不见，只进了文字选择。环里 morph / spring 那几行是「每进程一次」，
//   看不出那次有没有长出来；所有诊断里都没有 `msg menu anim visible=1`：微信打开菜单不走 setMenuVisible:YES animated:，我们原来「缩回途中又开 = 先关完」那段
//   从来没机会跑 → 上一次缩回（0.36–0.7 s）还没完时又长按，缩回完成时调原方法 setMenuVisible:NO 把刚弹出的新菜单关掉（看得到的根因，代码里能对上）。
// 现在：setTargetRect:inView:（每次长按都调）/ 菜单内容视图进窗口 / setMenuVisible:YES 都算「新一次打开」（1 秒内没关过的算同一次）：
//   gen+1、正在缩回的那段只换回样子不真关（缩回完成时 gen 变了也不真关）、卡住的不接触摸复位；0.15 s 后看门狗：菜单看得见但还藏着
//   （长出来前藏起来的菜单项没开始淡入 / 内容视图透明 / 有 transform / 玻璃透明 / 不接触摸）→ 不带动画直接放到终点。
//   `msg menu show via=morph|spring|watchdog|plain|none ms= [fix=] [win=]`（≤20）
static CFTimeInterval gWCGMsgOpenAt = 0, gWCGMsgClosedAt = 0;
static int gWCGMsgShowLogN = 0;
static NSUInteger gWCGMsgShowLoggedGen = 0;
static void WCGMsgMenuShowLog(NSString *via, NSString *extra) {
    if (gWCGMsgShowLogN >= 20 || gWCGMsgShowLoggedGen == gWCGMsgOpenGen) return;
    gWCGMsgShowLoggedGen = gWCGMsgOpenGen;
    gWCGMsgShowLogN++;
    WCGDiagLog([NSString stringWithFormat:@"msg menu show via=%@ ms=%.0f%@", via, gWCGMsgOpenAt > 0 ? (CACurrentMediaTime() - gWCGMsgOpenAt) * 1000 : -1, extra ?: @""]);
}
static BOOL WCGMsgMenuCVShown(UIView *cv) {
    UIWindow *w = cv.window;
    return w && !w.hidden && w.alpha > 0.01 && !cv.hidden;
}
// 放到终点；返回改了什么（空 = 本来就好好的）
static NSString *WCGMsgMenuForceShown(MMMenuContentView *cv) {
    NSMutableArray *fix = [NSMutableArray array];
    UIView *glass = objc_getAssociatedObject(cv, &kWCGMenuGlassKey), *tint = objc_getAssociatedObject(cv, &kWCGMenuTintKey);
    NSArray *pend = objc_getAssociatedObject(cv, &kWCGMsgMorphCsKey);
    NSValue *finV = objc_getAssociatedObject(cv, &kWCGMsgMorphFinKey);
    [UIView performWithoutAnimation:^{
        if (pend) {
            objc_setAssociatedObject(cv, &kWCGMsgMorphCsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            for (UIView *x in pend) { [x.layer removeAllAnimations]; x.alpha = 1; }
            if (finV && glass.superview == cv) {
                CGRect fin = finV.CGRectValue;
                [glass.layer removeAllAnimations]; glass.frame = fin;
                if (tint.superview == cv) { [tint.layer removeAllAnimations]; tint.frame = fin; }
            }
            [fix addObject:@"items"];
        }
        if (cv.alpha < 0.99) { cv.alpha = 1; [fix addObject:@"alpha"]; }
        if (!CGAffineTransformIsIdentity(cv.transform)) { cv.transform = CGAffineTransformIdentity; [fix addObject:@"tf"]; }
        if ([cv.layer animationForKey:@"wcg.spring"] && fix.count) { [cv.layer removeAnimationForKey:@"wcg.spring"]; [cv.layer removeAnimationForKey:@"wcg.spring.op"]; }
        if (glass.superview == cv && glass.alpha < 0.99) { [glass.layer removeAllAnimations]; glass.alpha = 1; [fix addObject:@"glass"]; }
        if (!cv.userInteractionEnabled) { cv.userInteractionEnabled = YES; [fix addObject:@"ui"]; }
    }];
    if (fix.count) { WCGMsgMorphSetBusy(cv, 0); [cv setNeedsLayout]; }
    return [fix componentsJoinedByString:@","];
}
// 0.1-4m-d 第 1 项：设备诊断 268ce040d260（0.1-4m-c）：第一次之后每次 `msg menu show via=none win=MMMenuWindow(h)`：菜单内容在 MMMenuWindow 里但窗口藏着。
//   刚长按过（setTargetRect 1.5 s 内）、打开后没关过、内容视图在窗口里但窗口藏着 / 透明 → 微信控制器认为没开（isMenuVisible=0）先补 setMenuVisible:YES animated:NO
//   让它自己显示（状态对上，点外面能关），还藏着就直接 hidden=NO、alpha=1。`msg menu win unhide vis= sync= ok=`（≤10）
static int gWCGMsgUnhideN = 0;
static void WCGMsgMenuWinUnhide(MMMenuContentView *cv) {
    UIWindow *w = cv.window;
    if (!w || cv.hidden || !(w.hidden || w.alpha < 0.01)) return;
    if (gWCGMenuTargetAt <= 0 || [NSDate timeIntervalSinceReferenceDate] - gWCGMenuTargetAt > 1.5) return;
    id mc = nil; int vis = -1, sync = 0;
    @try { mc = [%c(MMMenuController) sharedMenuController]; if ([mc respondsToSelector:@selector(isMenuVisible)]) vis = [mc isMenuVisible] ? 1 : 0; } @catch (__unused NSException *e) { mc = nil; }
    if (vis == 0 && [mc respondsToSelector:@selector(setMenuVisible:animated:)]) {
        sync = 1;
        @try { [mc setMenuVisible:YES animated:NO]; } @catch (__unused NSException *e) { sync = 2; }
        w = cv.window;
    }
    if (w && (w.hidden || w.alpha < 0.01)) { w.hidden = NO; w.alpha = 1; }
    if (gWCGMsgUnhideN < 10) { gWCGMsgUnhideN++; WCGDiagLog([NSString stringWithFormat:@"msg menu win unhide vis=%d sync=%d ok=%d", vis, sync, WCGMsgMenuCVShown(cv)]); }
}
static void WCGMsgMenuWatchdog(NSUInteger gen, int left) {
    if (gen != gWCGMsgOpenGen || gWCGMsgClosedAt > gWCGMsgOpenAt) return;   // 关过了：不管
    MMMenuContentView *cv = gWCGMenuCV;
    if (cv && left <= 4 && !WCGMsgMenuCVShown(cv)) { @try { WCGMsgMenuWinUnhide(cv); } @catch (__unused NSException *e) {} }   // 第二次看（≥0.25 s）起
    if (!cv || !WCGMsgMenuCVShown(cv)) {
        if (left > 0) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGMsgMenuWatchdog(gen, left - 1); }); return; }
        WCGMsgMenuShowLog(@"none", [NSString stringWithFormat:@" win=%@%@", cv.window ? NSStringFromClass([cv.window class]) : @"-", cv.window.hidden ? @"(h)" : @""]);
        return;
    }
    NSString *fix = nil;
    @try { fix = WCGMsgMenuForceShown(cv); } @catch (__unused NSException *e) { fix = @"exc"; }
    if (fix.length) { gWCGMsgShowLoggedGen = 0; WCGMsgMenuShowLog(@"watchdog", [NSString stringWithFormat:@" fix=%@", fix]); }
    else WCGMsgMenuShowLog(@"plain", nil);
}
// 0.1-4m-c 第 1c 项（JumpLatest 每帧守卫读）：消息菜单看得见，或 0.8 s 内刚长按过（setTargetRect）
BOOL WCGMsgMenuActive(void) {
    if (gWCGMenuTargetAt > 0 && [NSDate timeIntervalSinceReferenceDate] - gWCGMenuTargetAt < 0.8) return YES;
    MMMenuContentView *cv = gWCGMenuCV;
    return cv && cv.alpha > 0.01 && WCGMsgMenuCVShown(cv);
}
static void WCGMsgMenuGhostKill(void) {
    UIView *g = gWCGMsgGhost;
    gWCGMsgGhost = nil;
    if (g) { [g.layer removeAllAnimations]; for (UIView *x in g.subviews) [x.layer removeAllAnimations]; [g removeFromSuperview]; }
}
static void WCGMsgMenuNewOpen(NSString *why) {
    @try { WCGMsgMenuGhostKill(); } @catch (__unused NSException *e) {}   // 0.1-4m-d：上次缩回的替身立刻拿掉
    if (!WCGMenuSpringEnabled()) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (gWCGMsgOpenAt > 0 && now - gWCGMsgOpenAt < 1.0 && gWCGMsgClosedAt < gWCGMsgOpenAt) return;   // 同一次打开（长按 → 进窗口）
    gWCGMsgOpenGen++;
    gWCGMsgOpenAt = now;
    MMMenuContentView *cv = gWCGMenuCV;
    if (cv && !cv.userInteractionEnabled && !WCGMsgMorphBusy(cv)) cv.userInteractionEnabled = YES;   // 卡住的复位
    NSUInteger gen = gWCGMsgOpenGen;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ @try { WCGMsgMenuWatchdog(gen, 5); } @catch (__unused NSException *e) {} });
}
static void WCGMsgMenuSpringOnce(MMMenuContentView *cv, NSString *phase) {
    if (!cv || !cv.window || !WCGMenuSpringEnabled() || cv.bounds.size.width < 10) return;
    NSNumber *at = objc_getAssociatedObject(cv, &kWCGMenuSpringAtKey);
    CFTimeInterval now = CACurrentMediaTime();
    if (at && now - at.doubleValue < 0.5) return;
    objc_setAssociatedObject(cv, &kWCGMenuSpringAtKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [cv layoutIfNeeded];   // 0.1-4e：先让我们的「贴近消息」位移做完，再按最终位置算来源
    NSString *anchor = nil;
    CGRect src = WCGMsgMenuSourceEx(cv, &anchor);
    BOOL morph = NO;
    @try { morph = WCGMsgMenuMorphOpen(cv); } @catch (__unused NSException *e) { morph = NO; }   // 0.1-4k 第 3 项：玻璃从气泡长出来
    if (!morph) WCGGrowLayerShow(cv, src);   // 从长按的消息朝菜单那条边长出来
    WCGMsgMenuShowLog(morph ? @"morph" : @"spring", nil);   // 0.1-4m-c 第 1a 项
    @try { WCGMsgMenuSrcProxy(cv); } @catch (__unused NSException *e) {}
    WCGDiagOnChange([NSString stringWithFormat:@"msg menu spring phase=%@", phase], nil);
    WCGDiagOnChange(@"menu morph type=msg", [NSString stringWithFormat:@"menu morph type=msg container=0 anchor=%@ src=%@ win=%@", anchor, NSStringFromCGRect(src), NSStringFromCGRect([cv convertRect:src toView:nil])]);
}
static void WCGMsgMenuReanchor(UIView *cv) {
    NSNumber *at = objc_getAssociatedObject(cv, &kWCGMenuSpringAtKey);
    if (!at || CACurrentMediaTime() - at.doubleValue > 0.25 || ![cv.layer animationForKey:@"wcg.spring"]) return;
    WCGGrowLayerShow(cv, WCGMsgMenuSource(cv));
    WCGDiagOnChange(@"msg menu spring reanchor", nil);
}
static UIWindow *WCGMsgMenuHostWindow(UIView *cv) {
    UIWindow *best = nil;
    NSArray *ws = cv.window.windowScene ? cv.window.windowScene.windows : [UIApplication sharedApplication].windows;
    for (UIWindow *w in ws) {
        if (w == cv.window || w.hidden || w.alpha < 0.01 || w.windowLevel > UIWindowLevelNormal) continue;
        if (w.isKeyWindow) return w;
        if (!best && w.rootViewController) best = w;
    }
    return best;
}
// 0.1-4m-d 第 1 项：关菜单 = 原方法立刻关，缩回动画在主窗口的替身上播（样子同 0.1-4k 缩回：菜单项 0.12 s 淡掉，玻璃 0.36 s 缩到气泡那块 + 圆角，0.24 s 起淡掉）。
//   替身 = 同样效果的新玻璃 + 着色层（跟着缩）+ 菜单快照（菜单项，先淡掉）；没有玻璃 / 气泡 = 快照缩回来源边（0.1-4d 原样）。返回 NO = 没做（why 说原因）。
static BOOL WCGMsgMenuGhostOut(MMMenuContentView *cv, NSString **why) {
    if (!cv.window || cv.bounds.size.width < 10) { if (why) *why = @"nowin"; return NO; }
    UIWindow *host = WCGMsgMenuHostWindow(cv);
    if (!host) { if (why) *why = @"nohost"; return NO; }
    WCGMsgMenuGhostKill();
    UIView *snap = [cv snapshotViewAfterScreenUpdates:NO];
    if (!snap) { if (why) *why = @"nosnap"; return NO; }
    snap.userInteractionEnabled = NO;
    UIVisualEffectView *glass = objc_getAssociatedObject(cv, &kWCGMenuGlassKey);
    UIView *tint = objc_getAssociatedObject(cv, &kWCGMenuTintKey);
    CGRect br = CGRectZero; CGFloat bR = 0;
    BOOL have = [glass isKindOfClass:[UIVisualEffectView class]] && glass.superview == cv && !CGRectIsEmpty(glass.frame) && WCGMsgBubbleRect(cv, &br, &bR);
    if (!have) {
        CGRect src = [cv convertRect:WCGMsgMenuSource(cv) toView:host];
        snap.frame = [cv convertRect:cv.bounds toView:host];
        snap.tag = kWCGTagMenuGhost;
        [host addSubview:snap];
        gWCGMsgGhost = snap;
        WCGGrowHide(snap, src, ^{ [snap removeFromSuperview]; });   // 0.1-4d：缩回那条消息
        if (why) *why = @"grow";
        return YES;
    }
    CGRect gf = glass.frame; CGFloat gR = glass.layer.cornerRadius;
    UIView *box = [[UIView alloc] initWithFrame:[cv convertRect:gf toView:host]];
    box.tag = kWCGTagMenuGhost;
    box.userInteractionEnabled = NO;
    box.layer.cornerRadius = gR;
    UIVisualEffectView *g2 = nil;
    @try { UIVisualEffect *ef = [glass.effect copy]; if (ef) g2 = [[UIVisualEffectView alloc] initWithEffect:ef]; } @catch (__unused NSException *e) { g2 = nil; }
    if (g2) {
        g2.frame = box.bounds; g2.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        g2.layer.cornerRadius = gR; g2.userInteractionEnabled = NO;
        [box addSubview:g2];
    }
    UIView *t2 = nil;
    if (g2 && tint.superview == cv && tint.backgroundColor && tint.alpha > 0.01 && !tint.hidden) {
        t2 = [[UIView alloc] initWithFrame:box.bounds];
        t2.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        t2.backgroundColor = tint.backgroundColor; t2.alpha = tint.alpha;
        t2.layer.cornerRadius = gR; t2.layer.masksToBounds = YES; t2.userInteractionEnabled = NO;
        [box addSubview:t2];
    }
    box.clipsToBounds = (g2 == nil);   // 没新玻璃：快照本身当玻璃，裁成缩回的形状
    snap.frame = CGRectMake(-gf.origin.x, -gf.origin.y, cv.bounds.size.width, cv.bounds.size.height);
    [box addSubview:snap];
    [host addSubview:box];
    gWCGMsgGhost = box;
    CGRect to = [cv convertRect:br toView:host];
    __weak UIView *wb = box;
    if (g2) [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{ snap.alpha = 0; } completion:nil];
    [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:1.0 initialSpringVelocity:0 options:0 animations:^{
        box.frame = to; box.layer.cornerRadius = bR; g2.layer.cornerRadius = bR; t2.layer.cornerRadius = bR; [box layoutIfNeeded];
    } completion:^(__unused BOOL f) { [wb removeFromSuperview]; }];
    [UIView animateWithDuration:0.12 delay:0.24 options:UIViewAnimationOptionCurveEaseIn animations:^{ box.alpha = 0; } completion:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wb removeFromSuperview]; });
    if (why) *why = g2 ? @"bubble" : @"bubble-snap";
    return YES;
}
static IMP gWCGMenuWillMoveOrig = NULL, gWCGMenuDidMoveOrig = NULL;
static void WCGMenuWillMoveToWindow(UIView *self, SEL _cmd, UIWindow *w) {
    if (gWCGMenuWillMoveOrig) ((void (*)(id, SEL, id))gWCGMenuWillMoveOrig)(self, _cmd, w);
    if (!w) return;
    @try {
        UIVisualEffectView *g = objc_getAssociatedObject(self, &kWCGMenuGlassKey);
        if (WCGMsgMenuGlassEnabled() && g.tag != kWCGTagMsgMenuGlass) WCGMsgMenuGlassStyle((MMMenuContentView *)self, g, objc_getAssociatedObject(self, &kWCGMenuTintKey));
        WCGMsgMenuApplyPhase((MMMenuContentView *)self, @"willMove");
    } @catch (__unused NSException *e) {}
}
static void WCGMenuDidMoveToWindow(UIView *self, SEL _cmd) {
    if (gWCGMenuDidMoveOrig) ((void (*)(id, SEL))gWCGMenuDidMoveOrig)(self, _cmd);
    if (!self.window || !WCGMenuSpringEnabled()) return;
    gWCGMenuCV = (MMMenuContentView *)self;
    @try { WCGMsgMenuNewOpen(@"didMove"); } @catch (__unused NSException *e) {}   // 0.1-4m-c 第 1a 项
    __weak MMMenuContentView *wv = (MMMenuContentView *)self;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGMsgMenuSpringOnce(wv, @"didMove"); } @catch (__unused NSException *e) {} });
}
static void WCGMenuWindowHooks(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    Class c = NSClassFromString(@"MMMenuContentView");
    if (!c) return;
    NSString *h1 = nil, *h2 = nil;
    gWCGMenuWillMoveOrig = WCGHookOwnOrAdd(c, @selector(willMoveToWindow:), (IMP)WCGMenuWillMoveToWindow, &h1);
    gWCGMenuDidMoveOrig = WCGHookOwnOrAdd(c, @selector(didMoveToWindow), (IMP)WCGMenuDidMoveToWindow, &h2);
    WCGDiagLog([NSString stringWithFormat:@"msg menu window hooks will=%@ did=%@", h1 ?: @"-", h2 ?: @"-"]);
}

%hook MMMenuContentView
- (id)initWithFrame:(CGRect)frame {
    @try { WCGHookLog(@"MMMenuContentView initWithFrame"); } @catch (__unused NSException *e) {}   // 0.0-8 A8
    return %orig;
}
- (void)layoutSubviews {
    %orig;
    // v45：每次排版都把磨砂和圆角贴回最新尺寸（菜单尺寸随内容变）。
    @try { WCGStyleMenuContentView(self); WCGMsgMenuApplyPhase(self, @"layout"); } @catch (__unused NSException *e) {}   // 0.0-8 A8
}
- (void)setMenuData:(id)data {
    @try { WCGHookLog([NSString stringWithFormat:@"setMenuData: %@", NSStringFromClass([data class])]); } @catch (__unused NSException *e) {}
    %orig;
}
- (void)makeItemsView {
    @try { WCGHookLog(@"makeItemsView"); } @catch (__unused NSException *e) {}
    %orig;
}
- (void)updateWithData:(id)data animated:(BOOL)animated {
    @try {
        // 隐藏按钮：不管开关开不开，按名字把对应项从行里拿掉，
        // 再把剩下的按每行 maxCountPerLine 重新排成紧凑的行（不留空行）。
        // （主过滤在 MMMenuItemData 的 init 里，数据出生时就已经是紧凑的；
        //  这里只是兜底，防数据不是走 init 建出来的情况。）
        NSSet *hidden = WCGHiddenMenuTitles();
        if (hidden.count) {
            NSArray *rows = nil;
            @try { rows = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
            if (rows.count) {
                NSMutableArray *flat = [NSMutableArray array];
                NSUInteger total = 0;
                for (NSArray *row in rows) {
                    total += row.count;
                    for (id it in row) {
                        NSString *t = nil;
                        @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                        if (![hidden containsObject:t]) [flat addObject:it];
                    }
                }
                if (flat.count < total) {
                    long long perLine = 5;
                    @try { NSNumber *n = [data valueForKey:@"maxCountPerLine"]; if (n) perLine = [n longLongValue]; } @catch (__unused NSException *e) {}
                    if (perLine <= 0) perLine = 5;
                    NSMutableArray *newRows = [NSMutableArray array];
                    for (NSUInteger i = 0; i < flat.count; i += (NSUInteger)perLine) {
                        NSRange range = NSMakeRange(i, MIN((NSUInteger)perLine, flat.count - i));
                        [newRows addObject:[flat subarrayWithRange:range]];
                    }
                    if ([data respondsToSelector:@selector(setItemRows:)]) {
                        [data performSelector:@selector(setItemRows:) withObject:newRows];
                    }
                    // 让布局按新的行数重新算一次面板尺寸。
                    if ([data respondsToSelector:@selector(calculateMenuLayout)]) {
                        [data performSelector:@selector(calculateMenuLayout)];
                    }
                }
            }
        }
        if (WCGSwitchEnabled() || WCGClownEnabled()) {
            NSString *text = WCGCurrentLongPressedText();
            NSArray *itemRows = nil;
            @try { itemRows = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
            WCGHookLog([NSString stringWithFormat:@"updateWithData: data=%@ rows=%lu textLen=%lu switch=ON", NSStringFromClass([data class]), (unsigned long)itemRows.count, (unsigned long)text.length]);
            if (text.length) {
                if (WCGSwitchEnabled()) gWCGPendingText = [text copy];
                id firstItem = nil;
                for (NSArray *row in itemRows) { if (row.count) { firstItem = row[0]; break; } }
                BOOL hasReuse = NO;
                for (NSArray *row in itemRows) for (id it in row) {
                    NSString *t = nil;
                    @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    if ([t isEqualToString:@"复用"]) hasReuse = YES;
                }
                WCGHookLog([NSString stringWithFormat:@"  firstItem=%@ hasReuse=%d", NSStringFromClass([firstItem class]), hasReuse]);
                if (WCGSwitchEnabled() && firstItem && !hasReuse && ![hidden containsObject:@"复用"]) {
                    // v10 头文件：MMMenuItem 有 initWithTitle:，点按走 actionBlock。
                    MMMenuItem *newItem = [[%c(MMMenuItem) alloc] initWithTitle:@"复用"];
                    if (!newItem) {
                        newItem = [[[firstItem class] alloc] init];
                        @try { [newItem setValue:@"复用" forKey:@"title"]; } @catch (__unused NSException *e) {}
                    }
                    // 图标：SF Symbol 上下双箭头，拿不到再复用第一项（复制）的图标。
                    UIImage *wcgIcon = WCGReuseMenuIcon(firstItem);
                    if (wcgIcon) [newItem setValue:wcgIcon forKey:@"iconImage"];
                    NSString *wcgText = [text copy];
                    [newItem setActionBlock:^(id item) {
                        WCGHideMenu();
                        WCGFillInputBox(wcgText);
                    }];
                    NSString *nt = nil;
                    @try { nt = [newItem valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    WCGHookLog([NSString stringWithFormat:@"  newItem=%@ title=%@", NSStringFromClass([newItem class]), nt ?: @"(nil)"]);
                    NSMutableArray *newRows = [itemRows mutableCopy];
                    NSMutableArray *lastRow = nil;
                    if (newRows.count) lastRow = [[newRows lastObject] mutableCopy];
                    if (!lastRow) {
                        lastRow = [NSMutableArray array];
                        [newRows addObject:lastRow];
                    } else {
                        [newRows replaceObjectAtIndex:newRows.count - 1 withObject:lastRow];
                    }
                    [lastRow addObject:newItem];
                    if ([data respondsToSelector:@selector(setItemRows:)]) {
                        [data performSelector:@selector(setItemRows:) withObject:newRows];
                        NSArray *rowsAfter = nil;
                        @try { rowsAfter = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
                        NSUInteger total = 0;
                        for (NSArray *r in rowsAfter) total += r.count;
                        WCGHookLog([NSString stringWithFormat:@"  appended 复用 to last row, rowsAfter=%lu totalItems=%lu", (unsigned long)rowsAfter.count, (unsigned long)total]);
                    } else {
                        WCGHookLog(@"  setItemRows NOT FOUND");
                    }
                }
                // 「小丑」兜底：跟「复用」同一路，点按走 actionBlock / onItemButtonClick。
                if (WCGClownEnabled() && firstItem && ![hidden containsObject:@"小丑"]) {
                    BOOL hasClown = NO;
                    NSArray *rowsNow = nil;
                    @try { rowsNow = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
                    if (!rowsNow) rowsNow = itemRows;
                    for (NSArray *row in rowsNow) for (id it in row) {
                        NSString *t = nil;
                        @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                        if ([t isEqualToString:@"小丑"]) hasClown = YES;
                    }
                    if (!hasClown) {
                        MMMenuItem *clownItem = [[%c(MMMenuItem) alloc] initWithTitle:@"小丑"];
                        if (!clownItem) {
                            clownItem = [[[firstItem class] alloc] init];
                            @try { [clownItem setValue:@"小丑" forKey:@"title"]; } @catch (__unused NSException *e) {}
                        }
                        UIImage *clownIcon = WCGClownMenuIcon(firstItem);
                        if (clownIcon) [clownItem setValue:clownIcon forKey:@"iconImage"];
                        CMessageWrap *clownWrap = WCGCurrentLongPressedWrap();
                        NSString *clownText = [text copy];
                        if (clownWrap) gWCGClownWrap = clownWrap;
                        [clownItem setActionBlock:^(id item) {
                            WCGHideMenu();
                            if (clownWrap) WCGShowClownEdit(clownWrap, clownText, WCGRichTextViewOfLongPressedMessage());
                        }];
                        // 追加到最后一行；满了（>= maxCountPerLine）就另起一行。
                        long long maxPerLine = 5;
                        @try { id v = [data valueForKey:@"maxCountPerLine"]; if ([v respondsToSelector:@selector(longLongValue)]) maxPerLine = [v longLongValue]; } @catch (__unused NSException *e) {}
                        NSMutableArray *newRows2 = [rowsNow mutableCopy];
                        NSMutableArray *lastRow2 = nil;
                        if (newRows2.count) lastRow2 = [[newRows2 lastObject] mutableCopy];
                        if (!lastRow2) {
                            lastRow2 = [NSMutableArray array];
                            [newRows2 addObject:lastRow2];
                        } else if ((long long)lastRow2.count >= maxPerLine) {
                            lastRow2 = [NSMutableArray array];
                            [newRows2 addObject:lastRow2];
                        } else {
                            [newRows2 replaceObjectAtIndex:newRows2.count - 1 withObject:lastRow2];
                        }
                        [lastRow2 addObject:clownItem];
                        if ([data respondsToSelector:@selector(setItemRows:)]) {
                            [data performSelector:@selector(setItemRows:) withObject:newRows2];
                        }
                        WCGHookLog(@"updateWithData: appended 小丑 (fallback)");
                    }
                }
            } else {
                gWCGPendingText = nil;
            }
        } else {
            WCGHookLog(@"updateWithData: switch=OFF");
        }
    } @catch (__unused NSException *e) {
        WCGHookLog([NSString stringWithFormat:@"updateWithData EXCEPTION: %@", e]);
    }
    if (WCGMsgMenuGlassEnabled() || WCGMenuSpringEnabled()) WCGMenuWindowHooks();   // 0.1-4b：第一次用到才装（willMove / didMove）
    gWCGMenuCV = self;
    %orig;
    // v45：菜单搭好后立刻贴磨砂和圆角（排版时 layoutSubviews 还会再贴一次）。
    WCGStyleMenuContentView(self);
    @try { WCGMsgMenuApplyPhase(self, @"update"); } @catch (__unused NSException *e) {}
}
%end

%hook MMMenuItemView
- (void)onItemButtonClick:(id)sender {
    NSString *title = nil;
    @try { title = [[self valueForKey:@"menuItem"] valueForKey:@"title"]; } @catch (__unused NSException *e) {}
    WCGHookLog([NSString stringWithFormat:@"onItemButtonClick: title=%@", title ?: @"(nil)"]);
    if ([title isEqualToString:@"复用"]) {
        // v11：不要只依赖 gWCGPendingText——v10 点按到了这里却没反应，
        // 很可能就是它在点按时是空的（或关菜单/填框悄悄失败）。
        // 没有就现算，再没有才交给 %orig（让 actionBlock 再试一次）。
        NSString *text = gWCGPendingText;
        gWCGPendingText = nil;
        if (!text.length) text = WCGCurrentLongPressedText();
        if (text.length) {
            WCGHookLog([NSString stringWithFormat:@"onItemButtonClick 复用: fill len=%lu", (unsigned long)text.length]);
            WCGHideMenu();
            WCGFillInputBox(text);
        } else {
            WCGHookLog(@"onItemButtonClick 复用: NO TEXT, fall back to %orig");
            %orig;
        }
        return;
    }
    if ([title isEqualToString:@"小丑"]) {
        // 同复用一路：先用建菜单时存的 wrap，拿不到就现算；
        // 再没有才交给 %orig（让 actionBlock 再试一次）。
        CMessageWrap *wrap = gWCGClownWrap;
        gWCGClownWrap = nil;
        if (!wrap) wrap = WCGCurrentLongPressedWrap();
        NSString *text = wrap ? WCGTextFromWrap(wrap) : nil;
        if (!text.length) text = WCGCurrentLongPressedText();
        if (wrap && text.length) {
            WCGHookLog(@"onItemButtonClick 小丑: show edit");
            WCGHideMenu();
            WCGShowClownEdit(wrap, text, WCGRichTextViewOfLongPressedMessage());
        } else {
            WCGHookLog(@"onItemButtonClick 小丑: NO WRAP/TEXT, fall back to %orig");
            %orig;
        }
        return;
    }
    %orig;
}
%end

// 菜单弹出前再清一遍残留右移，并记下锚点（菜单距离补偿用）。
// 0.1-2n：不再把锚点写进排序诊断（WCGlowSortDiag，0.0-5 起没有地方读；每次长按菜单都写偏好 + 让开关缓存失效）。
%hook MMMenuController
- (void)setTargetRect:(CGRect)rect inView:(id)view {
    @try {
        UIView *v = [view isKindOfClass:[UIView class]] ? (UIView *)view : nil;
        int depth = 0;
        for (UIView *x = v; x && depth < 8; x = x.superview, depth++) {
            if ([x isKindOfClass:[UITableView class]]) break;
            WCGSortCleanStaleShift(x);
            if ([x isKindOfClass:[UITableViewCell class]]) {
                WCGSortCleanStaleShift(((UITableViewCell *)x).contentView);
                break;
            }
        }
        if (v && v.window) {
            gWCGMenuTargetView = v; gWCGMenuTargetLocal = rect;   // 0.1-4e
            gWCGMenuTargetWin = [v convertRect:rect toView:nil];
            gWCGMenuTargetAt = [NSDate timeIntervalSinceReferenceDate];
        }
        gWCGMenuShiftApplied = 0;
        WCGMsgMenuNewOpen(@"target");   // 0.1-4m-c 第 1a 项：每次长按 = 新一次打开
    } @catch (__unused NSException *e) {}
    %orig;
}
// 0.1-4b 第 1c 项：菜单弹簧动画（tag 84 关着 = 原样）
- (void)setMenuVisible:(BOOL)visible animated:(BOOL)animated {
    BOOL spring = WCGMenuSpringEnabled();
    WCGDiagOnChange([NSString stringWithFormat:@"msg menu anim visible=%d animated=%d spring=%d", visible, animated, spring], nil);
    if (!spring) { %orig; return; }
    MMMenuContentView *cv = gWCGMenuCV;
    if (visible) {
        @try { WCGMsgMenuNewOpen(@"visible"); } @catch (__unused NSException *e) {}   // 0.1-4m-c：缩回途中又开 = 取消缩回（不真关）
        WCGMenuWindowHooks();
        %orig(visible, NO);
        if (cv.window && cv.bounds.size.width >= 10) { @try { WCGMsgMenuSpringOnce(cv, @"visible"); } @catch (__unused NSException *e) {} }
        else { __weak MMMenuContentView *wv = cv; dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGMsgMenuSpringOnce(wv, @"visible+1"); } @catch (__unused NSException *e) {} }); }
        return;
    }
    // 0.1-4m-c 第 1a 项：长按新消息时微信可能先关旧菜单（刚 setTargetRect 0.1 s 内）：这是打开的一部分，不做缩回动画
    if (gWCGMsgOpenAt > 0 && CACurrentMediaTime() - gWCGMsgOpenAt < 0.1) { WCGDiagOnChange(@"msg menu hide in-open skip morph", nil); %orig(visible, NO); return; }
    gWCGMsgClosedAt = CACurrentMediaTime();   // 0.1-4m-c
    // 0.1-4m-d 第 1 项：原方法立刻关（不再拖 0.36–0.7 s、不再按 gen 跳过），缩回动画在替身上。`msg menu close via=ghost orig=now`（一次）+ 失败 ≤10
    BOOL shown = cv.window && !cv.window.hidden && cv.alpha > 0.01;
    if (shown && animated) {
        BOOL ok = NO; NSString *why = nil;
        @try { ok = WCGMsgMenuGhostOut(cv, &why); } @catch (NSException *e) { ok = NO; why = [@"exc:" stringByAppendingString:e.reason ?: @"-"]; }
        static BOOL loggedOK = NO; static int failN = 0;
        if (ok && !loggedOK) { loggedOK = YES; WCGDiagLog([NSString stringWithFormat:@"msg menu close via=ghost orig=now mode=%@", why ?: @"-"]); }
        else if (!ok && failN < 10) { failN++; WCGDiagLog([NSString stringWithFormat:@"msg menu close via=ghost orig=now fail why=%@", why ?: @"-"]); }
    }
    %orig(visible, shown ? NO : animated);
}
%end
