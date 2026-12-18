// WeChatReuse · Menu
// 长按菜单样式：图标颜色、隐藏菜单项、重排 + 面板缩小、菜单位置（MMMenuItemData / MMMenuContentView / MMMenuItemView / MMMenuController）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

static CGRect gReuseMenuTargetWin = {{0, 0}, {0, 0}};   // 长按目标在窗口里的位置，菜单贴多近按它算
static NSTimeInterval gReuseMenuTargetAt = 0;
static CGFloat gReuseMenuShiftApplied = 0;   // 这次菜单已经挪了多少（挪 frame 不用 transform，不然第二排按钮点不到）
static char kReuseMenuGlassKey;
static char kReuseMenuTintKey;
// v52：菜单现场图标真正的显示色（从第一个菜单项的图标 tint 读到，
// 见 ReuseStyleMenuContentView）；复用/小丑图标用它来染，跟别的图标一样亮。
static UIColor *gReuseMenuIconColor;
NSString *gReusePendingText = nil;
CMessageWrap *gReuseClownWrap = nil;

static UIColor *ReuseDominantColorOfImage(UIImage *image) {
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
static UIImage *ReuseSymbolImageWithColor(NSString *name, UIColor *color) {
    if (!name || !color) return nil;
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
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

// 菜单图标的颜色：跟「复制」那一项在屏幕上的实际显示色取齐。
// v54：面板在浅色/深色模式都是深色的，别的图标都是白色。
// 复制图标的位图在浅色模式是灰色模板图，采样出来是中灰（亮度 0.15～0.85），
// 直接用就会让图标发灰；现场读到的 tint 也可能带灰或带透明度。
// 所以：只有近白（亮度 ≥ 0.85）且不透明（alpha ≥ 0.99）的采样才可信，
// 其他一律用纯白——面板是深色的，纯白就是别的图标那个亮度。
// v13 的教训别反过来：近白采样是可信的（位图本身就是白的），不要换掉。
static UIColor *ReuseMenuIconColorForItem(id copyItem) {
    UIColor *color = nil;
    @try {
        id icon = [copyItem valueForKey:@"iconImage"];
        if ([icon isKindOfClass:[UIImage class]]) color = ReuseDominantColorOfImage(icon);
    } @catch (__unused NSException *e) {}
    if (color) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([color getRed:&r green:&g blue:&b alpha:&a]) {
            CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
            if (lum >= 0.85 && a >= 0.99) return color;
        }
    }
    UIColor *cached = gReuseMenuIconColor;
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
// 细描边看着就暗一截——改成 Black 粗体（见 ReuseSymbolImageWithColor），
// 小丑再优先用实心版 theatermasks.fill，跟别的图标一个质感。
static UIImage *ReuseMatchedSymbolIcon(NSString *symbolName, id copyItem) {
    UIColor *color = ReuseMenuIconColorForItem(copyItem);
    UIImage *img = ReuseSymbolImageWithColor(symbolName, color);
    if (img) {
        ReuseHookLog(@"reuse icon: symbol rendered with matched color");
        return img;
    }
    @try {
        id icon = [copyItem valueForKey:@"iconImage"];
        if ([icon isKindOfClass:[UIImage class]]) return icon;
    } @catch (__unused NSException *e) {}
    return nil;
}

UIImage *ReuseReuseMenuIcon(id copyItem) {
    return ReuseMatchedSymbolIcon(@"arrow.up.arrow.down", copyItem);
}

UIImage *ReuseClownMenuIcon(id copyItem) {
    // 先试实心版 theatermasks.fill，没有（老系统没有这个符号）再试描边版 theatermasks。
    UIColor *color = ReuseMenuIconColorForItem(copyItem);
    UIImage *img = ReuseSymbolImageWithColor(@"theatermasks.fill", color);
    if (img) return img;
    return ReuseMatchedSymbolIcon(@"theatermasks", copyItem);
}

// ---------- 隐藏菜单按钮：按名字隐藏长按菜单里的项 ----------
// 二级设置页里的「隐藏菜单按钮」那一行，点一下弹输入框。
// 输入要隐藏的按钮名字，多个用中文逗号，分隔，例如：转语，复读鸡。
// 存在 NSUserDefaults 的 WeChatReuseHiddenMenuTitles（原始输入串）。
NSSet *ReuseHiddenMenuTitles(void) {
    NSString *raw = [[NSUserDefaults standardUserDefaults] stringForKey:kReuseKeyHiddenMenuTitles];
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
NSString *ReuseHiddenMenuSummary(void) {
    NSString *raw = [[NSUserDefaults standardUserDefaults] stringForKey:kReuseKeyHiddenMenuTitles];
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
        NSSet *hidden = ReuseHiddenMenuTitles();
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

// v50：长按菜单磨砂透明 + 圆角可调 + 背景深浅可调 + 去小三角。
// 面板底色清掉（customBackgroundColor 负责填底色），背后贴一层深色磨砂，
// 再盖一层用户选的颜色（深浅按模式分开调），圆角按设置页的滑杆来；
// 磨砂和黑层只建一次，之后只改尺寸、圆角和透明度。
// 小三角（arrowImageView）只清透明度、不改 hidden，还占着位置。
// 面板自适应高度——按按钮的外接矩形算，有多少按钮就多高；
// contentView 本身不开 masksToBounds，只裁磨砂和黑层。
// 磨砂/黑层被微信清掉过就重新贴回。
static void ReuseStyleMenuContentView(MMMenuContentView *contentView) {
    if (!contentView) return;
    @try {
        CGFloat r = ReuseMenuCornerRadius();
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
        UIVisualEffectView *glass = objc_getAssociatedObject(contentView, &kReuseMenuGlassKey);
        if (!glass) {
            glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
            glass.userInteractionEnabled = NO;
            objc_setAssociatedObject(contentView, &kReuseMenuGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (glass.superview != contentView) [contentView insertSubview:glass atIndex:0];
        else [contentView sendSubviewToBack:glass];
        glass.frame = panelRect;
        glass.layer.cornerRadius = r;
        glass.layer.masksToBounds = YES;
        // 黑层：盖在磨砂上，调菜单背景深浅；颜色用户自己选，深浅按模式分开记。
        UIView *tint = objc_getAssociatedObject(contentView, &kReuseMenuTintKey);
        if (!tint) {
            tint = [[UIView alloc] init];
            tint.userInteractionEnabled = NO;
            objc_setAssociatedObject(contentView, &kReuseMenuTintKey, tint, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (tint.superview != contentView) [contentView insertSubview:tint atIndex:1];
        tint.frame = panelRect;
        tint.layer.cornerRadius = r;
        tint.layer.masksToBounds = YES;
        BOOL isDark = (contentView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        tint.backgroundColor = ReuseMenuBgColor();
        tint.alpha = isDark ? ReuseMenuBgDarkAlpha() : ReuseMenuBgLightAlpha();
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
            BOOL targetFresh = gReuseMenuTargetAt > 0 &&
                [NSDate timeIntervalSinceReferenceDate] - gReuseMenuTargetAt < 3 &&
                !CGRectIsEmpty(gReuseMenuTargetWin) && contentView.window;
            if (targetFresh && ([side isEqualToString:@"above"] || [side isEqualToString:@"below"])) {
                CGFloat add = 0;
                if ([side isEqualToString:@"above"]) {
                    CGFloat panelBottomWin = win.origin.y + CGRectGetMaxY(panelRect);
                    gapNow = CGRectGetMinY(gReuseMenuTargetWin) - panelBottomWin;
                    add = gapNow - 8;
                } else {
                    CGFloat panelTopWin = win.origin.y + CGRectGetMinY(panelRect);
                    gapNow = panelTopWin - CGRectGetMaxY(gReuseMenuTargetWin);
                    add = -(gapNow - 8);
                }
                if (fabs(add) > 2) {
                    CGFloat total = gReuseMenuShiftApplied + add;
                    if (fabs(total) <= 220) dy = total;   // 靠近屏幕底部的消息菜单能离 160 多，上限给足
                    else dy = gReuseMenuShiftApplied;
                } else dy = gReuseMenuShiftApplied;
            }
            // 挪 frame 不用 transform：transform 挪完第二排按钮的点击落点对不上，
            // 点了没反应还把菜单关掉。frame 挪了点击区域跟着走。
            if (!CGAffineTransformIsIdentity(contentView.transform)) contentView.transform = CGAffineTransformIdentity;
            CGFloat delta = dy - gReuseMenuShiftApplied;
            if (fabs(delta) > 0.5 && contentView.superview) {
                CGRect f = contentView.frame;
                f.origin.y += delta;
                contentView.frame = f;
                gReuseMenuShiftApplied = dy;
            }
            // 菜单窗口自己记着一份 menuFrame 做点击判定，不同步的话第二排
            // 落在原 frame 外面，点了被当成点外面把菜单关掉（第一排还在里面所以没事）。
            if (contentView.window && [contentView.window respondsToSelector:NSSelectorFromString(@"setMenuFrame:")]) {
                CGRect mf = [contentView convertRect:contentView.bounds toView:nil];
                ((void (*)(id, SEL, CGRect))objc_msgSend)(contentView.window, NSSelectorFromString(@"setMenuFrame:"), mf);
            }
        } @catch (__unused NSException *e) {}
        // v52：记下现场图标真正的显示色——复用/小丑图标的染法要用这个
        // （见 ReuseMatchedSymbolIcon）。读第一个可见菜单项的图标 tint，
        // 没有就读它的文字色；读到就缓存，下次长按图标就用这个色。
        @try {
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
                if (t) { gReuseMenuIconColor = t; break; }
            }
        } @catch (__unused NSException *e) {}
    } @catch (__unused NSException *e) {}
}

%hook MMMenuContentView
- (id)initWithFrame:(CGRect)frame {
    @try { ReuseHookLog(@"MMMenuContentView initWithFrame"); } @catch (__unused NSException *e) {}   // 0.0-8 A8
    return %orig;
}
- (void)layoutSubviews {
    %orig;
    // v45：每次排版都把磨砂和圆角贴回最新尺寸（菜单尺寸随内容变）。
    @try { ReuseStyleMenuContentView(self); } @catch (__unused NSException *e) {}   // 0.0-8 A8
}
- (void)setMenuData:(id)data {
    @try { ReuseHookLog([NSString stringWithFormat:@"setMenuData: %@", NSStringFromClass([data class])]); } @catch (__unused NSException *e) {}
    %orig;
}
- (void)makeItemsView {
    @try { ReuseHookLog(@"makeItemsView"); } @catch (__unused NSException *e) {}
    %orig;
}
- (void)updateWithData:(id)data animated:(BOOL)animated {
    @try {
        // 隐藏按钮：不管开关开不开，按名字把对应项从行里拿掉，
        // 再把剩下的按每行 maxCountPerLine 重新排成紧凑的行（不留空行）。
        // （主过滤在 MMMenuItemData 的 init 里，数据出生时就已经是紧凑的；
        //  这里只是兜底，防数据不是走 init 建出来的情况。）
        NSSet *hidden = ReuseHiddenMenuTitles();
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
        if (ReuseSwitchEnabled() || ReuseClownEnabled()) {
            NSString *text = ReuseCurrentLongPressedText();
            NSArray *itemRows = nil;
            @try { itemRows = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
            ReuseHookLog([NSString stringWithFormat:@"updateWithData: data=%@ rows=%lu textLen=%lu switch=ON", NSStringFromClass([data class]), (unsigned long)itemRows.count, (unsigned long)text.length]);
            if (text.length) {
                if (ReuseSwitchEnabled()) gReusePendingText = [text copy];
                id firstItem = nil;
                for (NSArray *row in itemRows) { if (row.count) { firstItem = row[0]; break; } }
                BOOL hasReuse = NO;
                for (NSArray *row in itemRows) for (id it in row) {
                    NSString *t = nil;
                    @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    if ([t isEqualToString:@"复用"]) hasReuse = YES;
                }
                ReuseHookLog([NSString stringWithFormat:@"  firstItem=%@ hasReuse=%d", NSStringFromClass([firstItem class]), hasReuse]);
                if (ReuseSwitchEnabled() && firstItem && !hasReuse && ![hidden containsObject:@"复用"]) {
                    // v10 头文件：MMMenuItem 有 initWithTitle:，点按走 actionBlock。
                    MMMenuItem *newItem = [[%c(MMMenuItem) alloc] initWithTitle:@"复用"];
                    if (!newItem) {
                        newItem = [[[firstItem class] alloc] init];
                        @try { [newItem setValue:@"复用" forKey:@"title"]; } @catch (__unused NSException *e) {}
                    }
                    // 图标：SF Symbol 上下双箭头，拿不到再复用第一项（复制）的图标。
                    UIImage *reuseIcon = ReuseReuseMenuIcon(firstItem);
                    if (reuseIcon) [newItem setValue:reuseIcon forKey:@"iconImage"];
                    NSString *reuseText = [text copy];
                    [newItem setActionBlock:^(id item) {
                        ReuseHideMenu();
                        ReuseFillInputBox(reuseText);
                    }];
                    NSString *nt = nil;
                    @try { nt = [newItem valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    ReuseHookLog([NSString stringWithFormat:@"  newItem=%@ title=%@", NSStringFromClass([newItem class]), nt ?: @"(nil)"]);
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
                        ReuseHookLog([NSString stringWithFormat:@"  appended 复用 to last row, rowsAfter=%lu totalItems=%lu", (unsigned long)rowsAfter.count, (unsigned long)total]);
                    } else {
                        ReuseHookLog(@"  setItemRows NOT FOUND");
                    }
                }
                // 「小丑」兜底：跟「复用」同一路，点按走 actionBlock / onItemButtonClick。
                if (ReuseClownEnabled() && firstItem && ![hidden containsObject:@"小丑"]) {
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
                        UIImage *clownIcon = ReuseClownMenuIcon(firstItem);
                        if (clownIcon) [clownItem setValue:clownIcon forKey:@"iconImage"];
                        CMessageWrap *clownWrap = ReuseCurrentLongPressedWrap();
                        NSString *clownText = [text copy];
                        if (clownWrap) gReuseClownWrap = clownWrap;
                        [clownItem setActionBlock:^(id item) {
                            ReuseHideMenu();
                            if (clownWrap) ReuseShowClownEdit(clownWrap, clownText, ReuseRichTextViewOfLongPressedMessage());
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
                        ReuseHookLog(@"updateWithData: appended 小丑 (fallback)");
                    }
                }
            } else {
                gReusePendingText = nil;
            }
        } else {
            ReuseHookLog(@"updateWithData: switch=OFF");
        }
    } @catch (__unused NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"updateWithData EXCEPTION: %@", e]);
    }
    %orig;
    // v45：菜单搭好后立刻贴磨砂和圆角（排版时 layoutSubviews 还会再贴一次）。
    ReuseStyleMenuContentView(self);
}
%end

%hook MMMenuItemView
- (void)onItemButtonClick:(id)sender {
    NSString *title = nil;
    @try { title = [[self valueForKey:@"menuItem"] valueForKey:@"title"]; } @catch (__unused NSException *e) {}
    ReuseHookLog([NSString stringWithFormat:@"onItemButtonClick: title=%@", title ?: @"(nil)"]);
    if ([title isEqualToString:@"复用"]) {
        // v11：不要只依赖 gReusePendingText——v10 点按到了这里却没反应，
        // 很可能就是它在点按时是空的（或关菜单/填框悄悄失败）。
        // 没有就现算，再没有才交给 %orig（让 actionBlock 再试一次）。
        NSString *text = gReusePendingText;
        gReusePendingText = nil;
        if (!text.length) text = ReuseCurrentLongPressedText();
        if (text.length) {
            ReuseHookLog([NSString stringWithFormat:@"onItemButtonClick 复用: fill len=%lu", (unsigned long)text.length]);
            ReuseHideMenu();
            ReuseFillInputBox(text);
        } else {
            ReuseHookLog(@"onItemButtonClick 复用: NO TEXT, fall back to %orig");
            %orig;
        }
        return;
    }
    if ([title isEqualToString:@"小丑"]) {
        // 同复用一路：先用建菜单时存的 wrap，拿不到就现算；
        // 再没有才交给 %orig（让 actionBlock 再试一次）。
        CMessageWrap *wrap = gReuseClownWrap;
        gReuseClownWrap = nil;
        if (!wrap) wrap = ReuseCurrentLongPressedWrap();
        NSString *text = wrap ? ReuseTextFromWrap(wrap) : nil;
        if (!text.length) text = ReuseCurrentLongPressedText();
        if (wrap && text.length) {
            ReuseHookLog(@"onItemButtonClick 小丑: show edit");
            ReuseHideMenu();
            ReuseShowClownEdit(wrap, text, ReuseRichTextViewOfLongPressedMessage());
        } else {
            ReuseHookLog(@"onItemButtonClick 小丑: NO WRAP/TEXT, fall back to %orig");
            %orig;
        }
        return;
    }
    %orig;
}
%end

// 菜单弹出前再清一遍残留右移，并把锚点记进排序诊断，
// 万一菜单还是远，复制诊断就能看到锚点对不对。
%hook MMMenuController
- (void)setTargetRect:(CGRect)rect inView:(id)view {
    @try {
        NSInteger cleaned = 0;
        UIView *v = [view isKindOfClass:[UIView class]] ? (UIView *)view : nil;
        int depth = 0;
        for (UIView *x = v; x && depth < 8; x = x.superview, depth++) {
            if ([x isKindOfClass:[UITableView class]]) break;
            cleaned += ReuseSortCleanStaleShift(x);
            if ([x isKindOfClass:[UITableViewCell class]]) {
                cleaned += ReuseSortCleanStaleShift(((UITableViewCell *)x).contentView);
                break;
            }
        }
        if (v && v.window) {
            gReuseMenuTargetWin = [v convertRect:rect toView:nil];
            gReuseMenuTargetAt = [NSDate timeIntervalSinceReferenceDate];
        }
        gReuseMenuShiftApplied = 0;
        NSString *old = [[NSUserDefaults standardUserDefaults] stringForKey:kReuseSortDiagKey] ?: @"";
        NSString *line = [NSString stringWithFormat:@"menu target=%@ in=%@ cleaned=%ld\n", NSStringFromCGRect(rect), NSStringFromClass([view class]), (long)cleaned];
        NSString *all = [old stringByAppendingString:line];
        if (all.length > 4000) all = [all substringFromIndex:all.length - 4000];
        ReuseSetPref(kReuseSortDiagKey, all);
    } @catch (__unused NSException *e) {}
    %orig;
}
%end
