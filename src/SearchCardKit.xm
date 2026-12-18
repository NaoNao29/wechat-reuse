// WeChatReuse · SearchCardKit
// 卡片子页的零件：标签胶囊、结果点按、聊天行玻璃、卡片宿主 ReuseSearchCardHost 用的辅助函数（截图 / 玻璃记录 / 表情布局）、网页清底、卡片 pop 收尾
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static void ReuseSearchCardHostPopEx(ReuseSearchCardHost *h, BOOL all, BOOL clean, void (^then)(void));

BOOL ReuseSearchAnyPanelUp(void) { return gReuseSearchSheetVC != nil || gReuseSearchNavSub != nil; }   // r26
UIImage *ReuseSearchBackdropImage(UIViewController *sheetVC) {
    UIWindow *w = sheetVC.view.window;
    if (!w) return nil;
    UIImage *bd = nil;
    @try {
        NSArray *hideV = @[sheetVC.view, gReuseSearchSheetBg ?: [NSNull null], gReuseSearchSheetGrab ?: [NSNull null], gReuseSearchBack ?: [NSNull null], gReuseSearchClose ?: [NSNull null], gReuseSearchSheetDim ?: [NSNull null]];
        NSMutableArray *was = [NSMutableArray array];
        for (id x in hideV) { if (x == [NSNull null]) { [was addObject:@NO]; continue; } [was addObject:@([(UIView *)x isHidden])]; [(UIView *)x setHidden:YES]; }
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:w.bounds];
        bd = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) { [w drawViewHierarchyInRect:w.bounds afterScreenUpdates:YES]; }];
        for (NSUInteger i = 0; i < hideV.count; i++) { id x = hideV[i]; if (x != [NSNull null]) [(UIView *)x setHidden:[was[i] boolValue]]; }
    } @catch (__unused NSException *e) {}
    return bd;
}
UIView *ReuseSearchFadeBegin(UIWindow *w) {
    UIImageView *ov = w ? ReuseStaticSnapshot(w, nil) : nil;
    if (ov) { ov.userInteractionEnabled = YES; [w addSubview:ov]; }
    return ov;
}
void ReuseSearchFadeEnd(UIView *ov) {
    if (!ov) return;
    [UIView animateWithDuration:0.22 delay:0.03 options:UIViewAnimationOptionCurveEaseOut animations:^{ ov.alpha = 0; } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
}
NSString *ReuseSearchLabelIn(UIView *v, int depth) {
    if (!v || depth < 0 || v.hidden) return nil;
    if ([v isKindOfClass:[UILabel class]] && ((UILabel *)v).text.length) return ((UILabel *)v).text;
    if ([v isKindOfClass:[UIButton class]]) { NSString *t = [(UIButton *)v titleForState:UIControlStateNormal]; if (t.length) return t; }
    for (UIView *sv in v.subviews) { NSString *t = ReuseSearchLabelIn(sv, depth - 1); if (t) return t; }
    return nil;
}
NSString *ReuseSearchItemTitle(UIBarButtonItem *it) {
    if (!it) return nil;
    if (it.title.length) return it.title;
    return ReuseSearchLabelIn(it.customView, 4);
}
void ReuseSearchItemFire(UIBarButtonItem *it) {
    if (!it) return;
    UIView *cv = it.customView;
    UIControl *ctl = [cv isKindOfClass:[UIControl class]] ? (UIControl *)cv : nil;
    if (!ctl) for (UIView *sv in cv.subviews) if ([sv isKindOfClass:[UIControl class]]) { ctl = (UIControl *)sv; break; }
    if (ctl) { [ctl sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    if (it.action) [[UIApplication sharedApplication] sendAction:it.action to:it.target from:it forEvent:nil];
}
// r25：右上角按钮有没有动作（item 的 action、customView 里控件的 target、手势；微信自己画的按钮的 target / 手势）
BOOL ReuseSearchItemHasAction(UIBarButtonItem *it, UIButton *fr) {
    if (fr && (fr.allTargets.count || fr.gestureRecognizers.count)) return YES;
    if (!it) return NO;
    if (it.action) return YES;
    if (@available(iOS 14.0, *)) { if (it.menu || it.primaryAction) return YES; }
    UIView *cv = it.customView;
    if (cv.gestureRecognizers.count) return YES;
    if ([cv isKindOfClass:[UIControl class]] && ((UIControl *)cv).allTargets.count) return YES;
    for (UIView *sv in cv.subviews) {
        if ([sv isKindOfClass:[UIControl class]] && ((UIControl *)sv).allTargets.count) return YES;
        if (sv.gestureRecognizers.count) return YES;
    }
    return NO;
}
// r25：按钮图是不是空的（有位图才采样：8×8 里没有不透明点 = 空；SF 符号 / 没有位图的矢量图当作不空）。结果记在图上
static char kReuseBarImgEmptyKey;
BOOL ReuseBarImageEmpty(UIImage *im) {
    if (![im isKindOfClass:[UIImage class]]) return YES;
    NSNumber *c = objc_getAssociatedObject(im, &kReuseBarImgEmptyKey);
    if (c) return c.boolValue;
    BOOL empty = NO;
    if (im.size.width < 2 || im.size.height < 2) empty = YES;
    else if (!im.isSymbolImage && im.CGImage) {
        unsigned char px[8 * 8 * 4];
        memset(px, 0, sizeof(px));
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = cs ? CGBitmapContextCreate(px, 8, 8, 8, 8 * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast) : NULL;
        if (cs) CGColorSpaceRelease(cs);
        if (ctx) {
            CGContextDrawImage(ctx, CGRectMake(0, 0, 8, 8), im.CGImage);
            CGContextRelease(ctx);
            int opaque = 0;
            for (int i = 0; i < 8 * 8; i++) if (px[i * 4 + 3] > 16) opaque++;
            empty = opaque == 0;
        }
    }
    objc_setAssociatedObject(im, &kReuseBarImgEmptyKey, @(empty), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return empty;
}
// 子页里的小胶囊（图片页的 证件/银行卡/二维码…）-> 玻璃小胶囊（仍可点）
static char kReuseChipKey;

void ReuseSearchChips(UIView *root) {
    if (!root) return;
    NSMutableArray *st = [NSMutableArray arrayWithObject:root];
    int gd = 0;
    while (st.count && gd++ < 1500) {
        UIView *v = st.lastObject; [st removeLastObject];
        if (v.hidden || (v.tag >= kReuseTagSkipLo && v.tag <= kReuseTagSkipHiR14)) continue;
        [st addObjectsFromArray:v.subviews];
        if ([v isKindOfClass:[UIImageView class]] || [v isKindOfClass:[UILabel class]] || [v isKindOfClass:[UIScrollView class]]) continue;
        if ([v isKindOfClass:NSClassFromString(@"UISearchTextField")] || [v isKindOfClass:[UITextField class]]) continue;
        CGSize s = v.bounds.size;
        if (s.height < 22 || s.height > 44 || s.width < 36 || s.width > 170 || v.layer.cornerRadius < 6) continue;
        if (objc_getAssociatedObject(v, &kReuseChipKey)) continue;
        UIColor *bc = v.backgroundColor;
        if (!bc || CGColorGetAlpha(bc.CGColor) < 0.3) continue;
        if (!ReuseSearchLabelIn(v, 3)) continue;
        objc_setAssociatedObject(v, &kReuseChipKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // r17：和 ‹ / ✕ 一样的玻璃胶囊（玻璃垫在最底层，文字/图标在上面，点击还是微信的）
        v.backgroundColor = [UIColor clearColor];
        v.layer.cornerRadius = s.height / 2.0;
        v.layer.cornerCurve = kCACornerCurveContinuous;
        v.layer.borderWidth = 0;
        UIView *gv = ReuseSearchGlassCapsule();
        gv.frame = v.bounds;
        gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        gv.layer.cornerRadius = s.height / 2.0;
        [v insertSubview:gv atIndex:0];
        // 胶囊所在那一条的底色带清掉
        UIView *up = v.superview;
        CGFloat RW = root.bounds.size.width;
        for (int lv = 0; lv < 3 && up && up != root; lv++, up = up.superview) {
            if (up.bounds.size.width < RW * 0.6 || up.bounds.size.height > 90) continue;
            if (up.backgroundColor && CGColorGetAlpha(up.backgroundColor.CGColor) > 0.01) up.backgroundColor = [UIColor clearColor];
            if (up.layer.backgroundColor && CGColorGetAlpha(up.layer.backgroundColor) > 0.01) up.layer.backgroundColor = NULL;
            for (UIView *sv in up.subviews) {
                if (sv == v || [v isDescendantOfView:sv] || (sv.tag >= kReuseTagSkipLo && sv.tag <= kReuseTagSkipHiR17)) continue;
                if (([sv isKindOfClass:[UIImageView class]] || [sv isKindOfClass:[UIVisualEffectView class]]) && sv.bounds.size.width >= RW * 0.6 && !sv.hidden) sv.hidden = YES;
            }
        }
        static int nlog = 0;
        if (nlog++ < 6) ReuseDiagLog([NSString stringWithFormat:@"search chip glass %@ %@", ReuseSearchLabelIn(v, 3), NSStringFromCGSize(s)]);
    }
}
// r21：「证件 / 银行卡 / 二维码 / 截图 / 人物」（IntelligentMsgImgLabelListView 里的标签）和「本周」做成 iOS 26 玻璃胶囊
// （UIGlassEffect，没有就系统模糊材质；ReuseSearchGlassCapsule）。标签的底色不丢：并进玻璃里当淡色（选中态还看得出来），
// 浅色模式下接近白色的文字改成 labelColor 保证看得清。点击还是微信的（玻璃不接触摸，垫在最底层）。
static char kReuseLabelChipKey, kReuseLabelChipGlassKey, kReuseWeekChipKey, kReuseLabelChipTimeKey;
static NSInteger gReuseLabelChipLastN = -1;
static int gReuseLabelChipLogN = 0;
static void ReuseSearchLabelChipReadable(UIView *chip) {
    if (chip.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) return;
    NSMutableArray *st = [NSMutableArray arrayWithObject:chip];
    int gd = 0;
    while (st.count && gd++ < 40) {
        UIView *x = st.lastObject; [st removeLastObject];
        if ([x isKindOfClass:[UILabel class]]) {
            UILabel *l = (UILabel *)x;
            UIColor *tc = [l.textColor resolvedColorWithTraitCollection:l.traitCollection];
            if (tc && ReuseColorNearWhite(tc.CGColor)) l.textColor = [UIColor labelColor];
            continue;
        }
        [st addObjectsFromArray:x.subviews];
    }
}
// 标签自己的底色（微信选中 / 未选中时设的）挪进玻璃当淡色。标签底色换成一个几乎透明的「记号色」，
// 下一遍看到不是记号色 = 微信又改了（选中态变了），再挪一次；改成透明就把淡色也去掉。
static UIColor *ReuseSearchChipSentinel(void) {
    static UIColor *c = nil;
    static dispatch_once_t o;
    dispatch_once(&o, ^{ c = [UIColor colorWithRed:0 green:0 blue:0 alpha:0.002]; });
    return c;
}
static void ReuseSearchLabelChipAbsorbBg(UIView *chip, UIView *glass) {
    UIView *tintV = [glass isKindOfClass:[UIVisualEffectView class]] ? [(UIVisualEffectView *)glass contentView] : glass;
    UIColor *sen = ReuseSearchChipSentinel();
    NSMutableArray *srcs = [NSMutableArray arrayWithObject:chip];
    if ([chip isKindOfClass:[UICollectionViewCell class]]) {
        UICollectionViewCell *cc = (UICollectionViewCell *)chip;
        [srcs addObject:cc.contentView];
        if (cc.backgroundView) [srcs addObject:cc.backgroundView];
    }
    BOOL changed = NO, chipChanged = NO;
    UIColor *tint = nil;
    for (UIView *x in srcs) {
        if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01 && !x.backgroundColor) x.layer.backgroundColor = NULL;
        UIColor *bc = x.backgroundColor;
        if (bc && CGColorEqualToColor(bc.CGColor, sen.CGColor)) continue;   // 还是我们设的
        changed = YES;
        if (x == chip) chipChanged = YES;
        CGFloat a = bc ? CGColorGetAlpha(bc.CGColor) : 0;
        if (a > 0.01 && !tint) tint = [bc colorWithAlphaComponent:MIN((CGFloat)0.45, a * (CGFloat)0.45)];
        x.backgroundColor = sen;
    }
    if (!changed) return;
    if (tint) tintV.backgroundColor = tint;
    else if (chipChanged) tintV.backgroundColor = [UIColor clearColor];
}
static void ReuseSearchLabelChipStyle(UIView *chip) {
    UIView *glass = objc_getAssociatedObject(chip, &kReuseLabelChipGlassKey);
    CGSize s = chip.bounds.size;
    if (!glass && objc_getAssociatedObject(chip, &kReuseChipKey)) {   // r17 的 ReuseSearchChips 已经垫过玻璃：用它那块
        for (UIView *sv in chip.subviews) {
            if (sv.tag == kReuseTagChipGlass && [sv isKindOfClass:[UIVisualEffectView class]]) { glass = sv; objc_setAssociatedObject(chip, &kReuseLabelChipGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC); break; }
        }
    }
    if (!glass || glass.superview != chip) {
        glass = ReuseSearchGlassCapsule();
        glass.frame = chip.bounds;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [chip insertSubview:glass atIndex:0];
        objc_setAssociatedObject(chip, &kReuseLabelChipGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(chip, &kReuseLabelChipKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        chip.layer.borderWidth = 0;
        // 和标签一样大的背景图 / 模糊藏掉（小图标不动）
        for (UIView *sv in chip.subviews) {
            if (sv == glass || (sv.tag >= kReuseTagSkipLo && sv.tag <= kReuseTagSkipHiR17)) continue;
            BOOL big = sv.bounds.size.width >= s.width * 0.8 && sv.bounds.size.height >= s.height * 0.8;
            if (big && ([sv isKindOfClass:[UIImageView class]] || [sv isKindOfClass:[UIVisualEffectView class]]) && !sv.hidden) sv.hidden = YES;
        }
    }
    CGFloat r = s.height / 2.0;
    if (fabs(chip.layer.cornerRadius - r) > 0.1) chip.layer.cornerRadius = r;
    if (fabs(glass.layer.cornerRadius - r) > 0.1) glass.layer.cornerRadius = r;
    if (!ReuseRectNear(glass.frame, chip.bounds)) glass.frame = chip.bounds;
    ReuseSearchLabelChipAbsorbBg(chip, glass);
    ReuseSearchLabelChipReadable(chip);
}
static BOOL ReuseSearchIsWeekLabel(UILabel *l) {
    NSString *t = l.text ?: l.attributedText.string;
    if (!t.length) return NO;
    if ([t isEqualToString:@"本周"]) return YES;
    // 同类的分组标题（本月 / 2026年11月…）：在分组标题视图里、字很短
    if (t.length > 12) return NO;
    for (UIView *u = l.superview; u; u = u.superview) {
        if ([u isKindOfClass:[UITableViewHeaderFooterView class]] || [u isKindOfClass:[UICollectionReusableView class]]) {
            return ![u isKindOfClass:[UICollectionViewCell class]];
        }
        if ([u isKindOfClass:[UITableViewCell class]] || [u isKindOfClass:[UIScrollView class]]) return NO;
    }
    return NO;
}
static void ReuseSearchWeekChip(UILabel *l) {
    UIView *sup = l.superview;
    UIView *glass = objc_getAssociatedObject(l, &kReuseWeekChipKey);
    BOOL want = sup && !l.hidden && l.alpha > 0.01 && ReuseSearchIsWeekLabel(l);
    if (!want) { if (glass && !glass.hidden) glass.hidden = YES; return; }
    if (!glass || glass.superview != sup) {
        [glass removeFromSuperview];
        glass = ReuseSearchGlassCapsule();
        [sup insertSubview:glass belowSubview:l];
        objc_setAssociatedObject(l, &kReuseWeekChipKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (glass.hidden) glass.hidden = NO;
    CGRect lf = l.frame;
    CGSize ts = [l sizeThatFits:CGSizeMake(CGFLOAT_MAX, lf.size.height)];
    CGFloat tw = MIN(ts.width, lf.size.width > 0 ? lf.size.width : ts.width);
    CGFloat h = MAX((CGFloat)26, ts.height + 10);
    CGFloat w = tw + 24;
    CGFloat x0 = lf.origin.x - 12;
    if (l.textAlignment == NSTextAlignmentCenter) x0 = CGRectGetMidX(lf) - w / 2.0;
    else if (l.textAlignment == NSTextAlignmentRight) x0 = CGRectGetMaxX(lf) - tw - 12;
    if (x0 < 2) x0 = 2;
    CGRect gf = CGRectMake(x0, CGRectGetMidY(lf) - h / 2.0, w, h);
    if (!ReuseRectNear(glass.frame, gf)) glass.frame = gf;
    if (fabs(glass.layer.cornerRadius - h / 2.0) > 0.1) glass.layer.cornerRadius = h / 2.0;
    if (l.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark) {
        UIColor *tc = [l.textColor resolvedColorWithTraitCollection:l.traitCollection];
        if (tc && ReuseColorNearWhite(tc.CGColor)) l.textColor = [UIColor labelColor];
    }
}
void ReuseSearchLabelChipsGlass(UIView *root) {
    if (!root || !root.window) return;
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *last = objc_getAssociatedObject(root, &kReuseLabelChipTimeKey);
    if (last && now - [last doubleValue] < 0.3) return;   // 节流：每 0.3 秒一遍
    objc_setAssociatedObject(root, &kReuseLabelChipTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableArray *lists = [NSMutableArray array];
    NSMutableArray *weeks = [NSMutableArray array];
    NSMutableArray *st = [NSMutableArray arrayWithObject:root];
    int gd = 0;
    while (st.count && gd++ < 1500) {
        UIView *v = st.lastObject; [st removeLastObject];
        if (v.hidden || (v.tag >= kReuseTagSkipLo && v.tag <= kReuseTagSkipHiR21)) continue;
        NSString *cn = NSStringFromClass([v class]);
        if ([cn containsString:@"ImgLabelList"]) { [lists addObject:v]; continue; }
        if ([v isKindOfClass:[UILabel class]]) {
            NSString *t = ((UILabel *)v).text;
            if (t.length && t.length <= 12) [weeks addObject:v];
            continue;
        }
        [st addObjectsFromArray:v.subviews];
    }
    NSInteger n = 0;
    for (UIView *L in lists) {
        NSMutableArray *q = [NSMutableArray arrayWithArray:L.subviews];
        int g2 = 0;
        while (q.count && g2++ < 300) {
            UIView *x = q.lastObject; [q removeLastObject];
            if (x.hidden || (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR21)) continue;
            if ([x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UIImageView class]]) continue;
            CGSize z = x.bounds.size;
            BOOL sized = z.height >= 22 && z.height <= 48 && z.width >= 28 && z.width <= 220;
            BOOL chipLike = sized && ![x isKindOfClass:[UIScrollView class]] && ([x isKindOfClass:[UICollectionViewCell class]] || [x isKindOfClass:[UIControl class]] || ReuseSearchLabelIn(x, 3) != nil);
            if (chipLike) {
                @try { ReuseSearchLabelChipStyle(x); n++; } @catch (__unused NSException *e) {}
                continue;
            }
            [q addObjectsFromArray:x.subviews];
        }
    }
    for (UILabel *l in weeks) {
        BOOL isWeek = ReuseSearchIsWeekLabel(l);
        if (isWeek) n++;
        if (isWeek || objc_getAssociatedObject(l, &kReuseWeekChipKey)) { @try { ReuseSearchWeekChip(l); } @catch (__unused NSException *e) {} }
    }
    if (n != gReuseLabelChipLastN && gReuseLabelChipLogN < 8) {
        gReuseLabelChipLastN = n;
        gReuseLabelChipLogN++;
        ReuseDiagLog([NSString stringWithFormat:@"search label chip glass n=%ld lists=%lu", (long)n, (unsigned long)lists.count]);
    }
}
@implementation ReuseWeakProxyTick
+ (instancetype)tickFor:(id)owner { ReuseWeakProxyTick *t = [ReuseWeakProxyTick new]; t.owner = owner; return t; }
- (void)tick {
    id o = self.owner;
    if (o && o != self && [o respondsToSelector:@selector(tick)]) [(ReuseWeakProxyTick *)o tick];
}
@end

void ReuseSearchResultTapInstall(void) {
    static BOOL done = NO;
    if (done) return;
    Class cls = NSClassFromString(@"WCSearchController");
    if (!cls) return;
    done = YES;
    SEL sel = NSSelectorFromString(@"didSelectSearchResultForMessageWrap:indexPath:arrKeyword:");
    Method m = class_getInstanceMethod(cls, sel);
    if (!m || method_getNumberOfArguments(m) != 5) { ReuseDiagLog(@"search result tap hook skip: no method"); return; }
    char rt[8] = {0};
    method_getReturnType(m, rt, sizeof(rt));
    BOOL ok = rt[0] == 'v';
    for (unsigned i = 2; ok && i < 5; i++) {
        char at[8] = {0};
        method_getArgumentType(m, i, at, sizeof(at));
        if (at[0] != '@') ok = NO;
    }
    if (!ok) { ReuseDiagLog(@"search result tap hook skip: types"); return; }
    const char *types = method_getTypeEncoding(m);
    IMP inherited = method_getImplementation(m);
    __block IMP orig = NULL;
    IMP nimp = imp_implementationWithBlock(^(id me, id a, id b, id c) {
        gReuseSearchResultTapAt = CACurrentMediaTime();
        IMP o = orig ?: inherited;
        if (o) ((void (*)(id, SEL, id, id, id))o)(me, sel, a, b, c);
    });
    if (class_addMethod(cls, sel, nimp, types)) orig = inherited;   // 这个类自己没实现（继承来的）：调继承的
    else orig = method_setImplementation(class_getInstanceMethod(cls, sel), nimp);
    ReuseDiagLog(@"search result tap hook installed");
}

// r24：聊天行 / 表格 / 输入栏后面的底色清成透明（只在套进卡片的聊天页；输入框和按钮本身不动）
BOOL ReuseColorVisible(UIColor *c) { return c && CGColorGetAlpha(c.CGColor) > 0.01; }
// r25：白色（不管透明度）：半透明白也算（子页上「更白」的来源）
BOOL ReuseIsWhiteishAny(UIColor *c) { return ReuseWhiteish(c, 0.9, 0.01, NO); }   // 0.0-8：共用函数，阈值不变
NSString *ReuseColorKey(UIColor *c) {
    if (!ReuseColorVisible(c)) return nil;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) { CGFloat w = 0; if ([c getWhite:&w alpha:&a]) { r = g = b = w; } }
    return [NSString stringWithFormat:@"%.0f,%.0f,%.0f,%.0f", r * 255, g * 255, b * 255, a * 255];
}
// 通用子页行玻璃（tag 9440 的 backgroundView / selectedBackgroundView）拿掉，ReuseSearchRowInset 挪过的内容 frame 换回原样
NSUInteger ReuseChatRowGlassRemove(UITableViewCell *cl) {
    NSUInteger n = 0;
    if (objc_getAssociatedObject(cl, &kReuseRowAppliedKey)) ReuseRowOffsetRestore(cl);   // r26：行偏移换回
    if (cl.backgroundView.tag == kReuseTagRowGlass) { cl.backgroundView = nil; n++; }
    if (cl.selectedBackgroundView.tag == kReuseTagRowGlass) { cl.selectedBackgroundView = nil; n++; }
    if (!n) return 0;
    // 0.0-8 B4：r17 记号（kReuseSetFrameKey / kReuseOrigFrameKey）换回那一段删掉——现在只有笔记 FlutterView 和主面板搜索栏容器会有这两个记号，
    // 都不在聊天单元格里，这一段不可能再做任何事
    [cl setNeedsLayout];
    return 1;
}
// 输入栏里 / 后面的底：整宽的背景图、空的模糊层藏掉，整宽的普通容器底色清掉；输入框、按钮、文字不碰
BOOL ReuseChatBarKeep(UIView *x) {
    if (x.tag == kReuseTagInputBtnGlass || x.tag == kReuseTagInputFieldGlass) return YES;   // r25：我们的输入栏玻璃
    if ([x isKindOfClass:[UIControl class]] || [x isKindOfClass:[UITextView class]] || [x isKindOfClass:[UILabel class]]) return YES;
    NSString *cn = NSStringFromClass([x class]);
    return [cn containsString:@"TextView"] || [cn containsString:@"TextField"] || [cn containsString:@"Button"];
}
NSUInteger ReuseChatBarBgClear(UIView *x, CGFloat refW) {
    if (ReuseChatBarKeep(x) || x.bounds.size.width < refW * 0.9) return 0;
    NSUInteger n = 0;
    if ([x isKindOfClass:[UIVisualEffectView class]]) {
        if (((UIVisualEffectView *)x).contentView.subviews.count == 0 && !x.hidden) { x.hidden = YES; n++; }
        return n;
    }
    if ([x isKindOfClass:[UIImageView class]]) {
        if (((UIImageView *)x).image && x.subviews.count == 0 && !x.hidden) { x.hidden = YES; n++; }
        return n;
    }
    if (ReuseColorVisible(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; n++; }
    if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) { x.layer.backgroundColor = NULL; n++; }
    return n;
}
// r23：右滑返回时的「上一页」。截图拍不到 UIVisualEffectView 的实时模糊（r22 右滑时上一页模糊明显变弱、松手 pop 后又变回重模糊）。
//  1) 上一页是卡片页（ReuseSearchCardHost）：右滑时把它真正的 view 临时放到当前卡片下面（真玻璃、真内容，模糊是实时的），
//     提交后导航 pop 自己把它放回，取消时我们拿掉。
//  2) 上一页是主面板（它的视图在卡片显示时不在屏幕上，拿不来）：推入那一刻记下主面板大玻璃和内容里每块玻璃
//     （同一个效果对象、窗口坐标、圆角、alpha、底色、描边），内容截图在这些玻璃 effect 临时置空时拍（只拍内容）；
//     右滑时按记下的重建真 UIVisualEffectView，内容截图叠在上面。
static NSDictionary *ReuseGlassRecord(UIVisualEffectView *ev, UIWindow *w) {
    if (!ev || !ev.effect || !w) return nil;
    CGRect r = [ev convertRect:ev.bounds toView:w];
    if (r.size.width < 1 || r.size.height < 1) return nil;
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"eff"] = ev.effect;   // 同一个效果对象（不拷贝）
    d[@"rect"] = [NSValue valueWithCGRect:r];
    d[@"r"] = @(ev.layer.cornerRadius);
    d[@"mask"] = @((NSUInteger)ev.layer.maskedCorners);
    d[@"cont"] = @([ev.layer.cornerCurve isEqualToString:kCACornerCurveContinuous] ? 1 : 0);
    d[@"a"] = @(ev.alpha);
    d[@"clip"] = @(ev.clipsToBounds ? 1 : 0);
    d[@"bw"] = @(ev.layer.borderWidth);
    if (ev.layer.borderColor) d[@"bc"] = [UIColor colorWithCGColor:ev.layer.borderColor];
    if (ev.backgroundColor) d[@"bg"] = ev.backgroundColor;
    if (ev.contentView.backgroundColor) d[@"cbg"] = ev.contentView.backgroundColor;
    return d;
}
UIVisualEffectView *ReuseGlassFromRecord(NSDictionary *d, UIView *into) {
    UIVisualEffect *e = d[@"eff"];
    if (!e || !into) return nil;
    UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:e];
    v.userInteractionEnabled = NO;
    v.frame = [into convertRect:[(NSValue *)d[@"rect"] CGRectValue] fromView:nil];
    v.layer.cornerRadius = [d[@"r"] doubleValue];
    v.layer.maskedCorners = (CACornerMask)[d[@"mask"] unsignedIntegerValue];
    if ([d[@"cont"] intValue]) v.layer.cornerCurve = kCACornerCurveContinuous;
    v.alpha = [d[@"a"] doubleValue];
    v.clipsToBounds = [d[@"clip"] intValue] != 0;
    v.layer.borderWidth = [d[@"bw"] doubleValue];
    UIColor *bc = d[@"bc"];
    if (bc) v.layer.borderColor = bc.CGColor;
    v.backgroundColor = d[@"bg"];
    v.contentView.backgroundColor = d[@"cbg"];
    return v;
}
static void ReuseCollectGlass(UIView *v, UIWindow *w, NSMutableArray *recs, NSMutableArray *evs, int depth, int *budget) {
    if (!v || v.hidden || v.alpha < 0.01 || depth > 12 || --(*budget) < 0) return;
    if ([v isKindOfClass:[UIVisualEffectView class]]) {
        UIVisualEffectView *ev = (UIVisualEffectView *)v;
        NSDictionary *d = ReuseGlassRecord(ev, w);
        if (d) { [recs addObject:d]; [evs addObject:ev]; }
        for (UIView *sv in ev.contentView.subviews) ReuseCollectGlass(sv, w, recs, evs, depth + 1, budget);
        return;
    }
    for (UIView *sv in v.subviews) ReuseCollectGlass(sv, w, recs, evs, depth + 1, budget);
}
NSString *ReuseEffectDesc(UIVisualEffect *e) {
    if (!e) return @"none";
    return NSStringFromClass([e class]);
}
// 主面板：记下玻璃、只拍内容（拍的时候内容里的玻璃 effect 置空，拍完放回同一个对象）
void ReuseSearchCardHostCapturePrev(ReuseSearchCardHost *host, UIWindow *w, UIView *srcBg, NSArray *contentViews) {
    if (!host || !w || ![srcBg isKindOfClass:[UIVisualEffectView class]]) return;
    @try {
        NSMutableArray *recs = [NSMutableArray array];
        NSDictionary *big = ReuseGlassRecord((UIVisualEffectView *)srcBg, w);
        if (!big) return;
        [recs addObject:big];
        NSMutableArray *vs = [NSMutableArray array];
        for (id o in contentViews) {
            if (![o isKindOfClass:[UIView class]]) continue;
            UIView *v = (UIView *)o;
            if (v.window != w || v.hidden || v.alpha < 0.01 || v.bounds.size.width < 1 || v.bounds.size.height < 1) continue;
            [vs addObject:v];
        }
        if (!vs.count) return;
        NSMutableArray *evs = [NSMutableArray array];
        int budget = 3000;
        for (UIView *v in vs) ReuseCollectGlass(v, w, recs, evs, 0, &budget);
        NSMutableArray *effs = [NSMutableArray array];
        for (UIVisualEffectView *ev in evs) [effs addObject:ev.effect];
        UIImage *img = nil;
        @try {
            for (UIVisualEffectView *ev in evs) ev.effect = nil;
            UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
            fmt.opaque = NO;
            UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:w.bounds format:fmt];
            img = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
                for (UIView *v in vs) {
                    CGRect vr = [v convertRect:v.bounds toView:w];
                    [v drawViewHierarchyInRect:vr afterScreenUpdates:YES];
                }
            }];
        } @catch (__unused NSException *e2) { img = nil; }
        for (NSUInteger i = 0; i < evs.count && i < effs.count; i++) [(UIVisualEffectView *)evs[i] setEffect:effs[i]];
        if (!img) return;
        host.prevContent = img;
        host.prevGlass = recs;
        host.prevEffectCls = ReuseEffectDesc(big[@"eff"]);
    } @catch (__unused NSException *e) {}
}
// r23：MagicEmojiLayoutObserverView 每次 layoutSubviews 后（只在当前卡片是套进来的聊天页、且这个视图在卡片里时）再藏一遍顶部那条模糊
static NSMutableSet *gReuseEmoLayoutHooked = nil;   // r25：按类记（object_getClass 拿到的真实类），不再是一个全局 BOOL
BOOL ReuseIsEmoView(UIView *v) { return v && [NSStringFromClass(object_getClass(v)) containsString:@"MagicEmojiLayoutObserverView"]; }
static void ReuseEmoLayoutAfter(UIView *v) {
    UIViewController *cur = gReuseSearchNavSub;
    if (![cur isKindOfClass:[ReuseSearchCardHost class]]) return;
    ReuseSearchCardHost *h = (ReuseSearchCardHost *)cur;
    if (h.swiping || !v.window || !h.content || ![h isEmbedChat]) return;   // r24：点搜索结果进来的聊天页不是 plain，也要藏
    if (![v isDescendantOfView:h.content]) return;
    @try { [h chatTopGeom:NULL band:NULL parent:NULL residue:NULL resCls:NULL edge:NULL]; } @catch (__unused NSException *e) {}   // r25：剩下的灰底也一起；r26：按几何；0.0-8 B3：一遍做完
}
void ReuseEmoLayoutInstall(Class cls) {
    if (!cls) return;
    NSString *ck = NSStringFromClass(cls);
    if (!gReuseEmoLayoutHooked) gReuseEmoLayoutHooked = [NSMutableSet set];
    if ([gReuseEmoLayoutHooked containsObject:ck]) return;
    [gReuseEmoLayoutHooked addObject:ck];
    SEL sel = @selector(layoutSubviews);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *types = method_getTypeEncoding(m);
    Class sup = class_getSuperclass(cls);
    __block IMP orig = NULL;
    IMP superImp = sup ? class_getMethodImplementation(sup, sel) : NULL;
    IMP nimp = imp_implementationWithBlock(^(UIView *me) {
        IMP o = orig ?: superImp;
        if (o) ((void (*)(id, SEL))o)(me, sel);
        ReuseEmoLayoutAfter(me);
    });
    if (class_addMethod(cls, sel, nimp, types)) orig = superImp;   // 这个类自己没实现：调父类的
    else orig = method_setImplementation(class_getInstanceMethod(cls, sel), nimp);
    ReuseDiagLog([NSString stringWithFormat:@"search chat band layout hook cls=%@", NSStringFromClass(cls)]);
}
// r17：更深的子页（笔记等）白底换成卡片的玻璃底；WKWebView 设成不透明 = NO、页面白底改透明。找不到就保持原样。
// r18：链接文章 / 笔记页还是整页白：r17 只在加载完后按 URL 清一次 html/body。
// 改为：注入 <style id="wxr-clear">（文章/笔记常见容器全部透明），再遍历把「接近白、宽 ≥60% 窗口」的元素底色改透明（跳过图片/视频/画布/svg），
// 装一个 300 毫秒节流的 MutationObserver 反复做（window.__wxrClear 保证每个文档只装一次）。
// URL 变了、文档重新加载完、页面出现后 0.5 / 1.5 / 3 秒各再注入一次；不再等「没在加载」。
// 原生这边：webview 周围（祖先、兄弟）宽 ≥60% 的近白容器、scrollView 和它里面的内容层底色清掉。所有卡片页里只要有 WKWebView 都做。
static char kReuseWebClearKey;
static NSString *ReuseSearchWebClearJS(void) {
    return @"(function(){try{var d=document,de=d.documentElement;if(!de)return -1;"
            "var css='html,body,#js_article,#page-content,.rich_media,.rich_media_area_primary,.rich_media_area_primary_inner,.rich_media_wrp,.rich_media_content,.weui-article,.note_container,[class*=\"note\"]{background:transparent!important;background-color:transparent!important}';"
            "var st=d.getElementById('wxr-clear');if(!st){st=d.createElement('style');st.id='wxr-clear';st.textContent=css;(d.head||de).appendChild(st);}"
            "var wh=function(c){if(!c)return false;var i=c.indexOf('('),j=c.indexOf(')');if(i<0||j<i)return false;var p=c.substring(i+1,j).split(',');if(p.length<3)return false;"
            "var a=p.length>3?parseFloat(p[3]):1;return parseFloat(p[0])>=245&&parseFloat(p[1])>=245&&parseFloat(p[2])>=245&&a>=0.9;};"
            "var skip={IMG:1,VIDEO:1,CANVAS:1,SVG:1,PICTURE:1,IFRAME:1};"
            "var walk=function(){var n=0,lim=window.innerWidth*0.6,els=d.getElementsByTagName('*');"
            "for(var i=0;i<els.length&&i<5000;i++){var e=els[i];if(skip[String(e.tagName).toUpperCase()]||(window.SVGElement&&e instanceof SVGElement))continue;"
            "if(e.getBoundingClientRect().width<lim)continue;if(wh(getComputedStyle(e).backgroundColor)){e.style.setProperty('background-color','transparent','important');n++;}}return n;};"
            "window.__wxrWalk=walk;window.__wxrWh=wh;var n=walk();"
            "if(!window.__wxrClear){window.__wxrClear=1;var tm=0;try{new MutationObserver(function(){if(tm)return;tm=setTimeout(function(){tm=0;try{walk();}catch(x){}},300);})"
            ".observe(de,{childList:true,subtree:true,attributes:true,attributeFilter:['class']});}catch(x){}}"
            "return n;}catch(err){return 'err '+err;}})()";
}
static NSString *ReuseSearchWebWhiteJS(void) {
    return @"(function(){try{var wh=window.__wxrWh;if(!wh)return 'no helper';var out=[],lim=window.innerWidth*0.3,els=document.getElementsByTagName('*');"
            "for(var i=0;i<els.length&&i<5000&&out.length<5;i++){var e=els[i];var r=e.getBoundingClientRect();if(r.width<lim||r.height<20)continue;"
            "if(!wh(getComputedStyle(e).backgroundColor))continue;var c=(typeof e.className==='string'&&e.className)?'.'+e.className.trim().split(/\\s+/).slice(0,2).join('.'):'';"
            "out.push(String(e.tagName).toLowerCase()+(e.id?'#'+e.id:'')+c+' '+Math.round(r.width)+'x'+Math.round(r.height));}"
            "return out.length?out.join(' | '):'none';}catch(err){return 'err '+err;}})()";
}
static void ReuseSearchWebEval(UIView *wk, NSString *js, NSString *tag) {
    SEL ev = NSSelectorFromString(@"evaluateJavaScript:completionHandler:");
    if (![wk respondsToSelector:ev]) return;
    void (^done)(id, NSError *) = ^(id r, NSError *err) {
        if ([tag isEqualToString:@"white"]) ReuseDiagLog([NSString stringWithFormat:@"search web white: %@%@", r, err ? [@" err=" stringByAppendingString:err.localizedDescription ?: @""] : @""]);
        else ReuseDiagLog([NSString stringWithFormat:@"search web clear n=%@ at=%@%@", r, tag, err ? [@" err=" stringByAppendingString:err.localizedDescription ?: @""] : @""]);
    };
    ((void (*)(id, SEL, NSString *, id))objc_msgSend)(wk, ev, js, done);
}
static void ReuseSearchWebClearNative(UIView *wk, UIView *root) {
    CGFloat W = root.bounds.size.width;
    if (wk.opaque) wk.opaque = NO;
    if (wk.backgroundColor && CGColorGetAlpha(wk.backgroundColor.CGColor) > 0.01) wk.backgroundColor = [UIColor clearColor];
    UIScrollView *sv = nil;
    @try { id x = [wk valueForKey:@"scrollView"]; if ([x isKindOfClass:[UIScrollView class]]) sv = x; } @catch (__unused NSException *e) {}
    if (sv) {
        if (sv.backgroundColor && CGColorGetAlpha(sv.backgroundColor.CGColor) > 0.01) sv.backgroundColor = [UIColor clearColor];
        if (sv.opaque) sv.opaque = NO;
        for (UIView *x in sv.subviews) if (x.bounds.size.width >= W * 0.6 && ReuseViewNearWhiteBg(x)) { x.backgroundColor = [UIColor clearColor]; if (x.layer.backgroundColor) x.layer.backgroundColor = NULL; }
    }
    // 微信包在 webview 外面的白色容器（祖先、兄弟）
    for (UIView *a = wk; a && a != root.superview; a = a.superview) {
        if (a != wk && a.bounds.size.width >= W * 0.6 && ReuseViewNearWhiteBg(a)) { a.backgroundColor = [UIColor clearColor]; if (a.layer.backgroundColor) a.layer.backgroundColor = NULL; }
        for (UIView *sib in a.superview.subviews) {
            if (sib == a || (sib.tag >= kReuseTagSkipLo && sib.tag <= kReuseTagSkipHiR17) || [sib isKindOfClass:[UILabel class]] || [sib isKindOfClass:[UIButton class]]) continue;
            if (sib.bounds.size.width >= W * 0.6 && ReuseViewNearWhiteBg(sib)) { sib.backgroundColor = [UIColor clearColor]; if (sib.layer.backgroundColor) sib.layer.backgroundColor = NULL; }
        }
        if (a == root) break;
    }
}
// 每个 webview 一份状态：url、是否在加载、第一次看到/换页的时间、0.5/1.5/3 秒那几次做了没有
static void ReuseSearchWebClear(UIView *wk, UIView *root) {
    ReuseSearchWebClearNative(wk, root);
    NSMutableDictionary *stt = objc_getAssociatedObject(wk, &kReuseWebClearKey);
    if (![stt isKindOfClass:[NSMutableDictionary class]]) { stt = [NSMutableDictionary dictionary]; objc_setAssociatedObject(wk, &kReuseWebClearKey, stt, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (!stt[@"under"]) {
        stt[@"under"] = @YES;
        @try { [wk setValue:[UIColor clearColor] forKey:@"underPageBackgroundColor"]; } @catch (__unused NSException *e) {}   // iOS 15+ 才有，旧系统抛异常就算了
    }
    NSString *url = nil; BOOL loading = NO;
    @try { url = [[wk valueForKey:@"URL"] description]; loading = [[wk valueForKey:@"loading"] boolValue]; } @catch (__unused NSException *e) {}
    CFTimeInterval now = CACurrentMediaTime();
    BOOL wasLoading = [stt[@"loading"] boolValue];
    stt[@"loading"] = @(loading);
    NSString *why = nil;
    if (!stt[@"t0"]) why = @"appear";
    else if (url.length && ![stt[@"url"] isEqualToString:url]) why = @"url";
    else if (wasLoading && !loading) why = @"loaded";
    if (why) {
        stt[@"t0"] = @(now); stt[@"done"] = @0; stt[@"url"] = url ?: @"";
        if (url.length) ReuseSearchWebEval(wk, ReuseSearchWebClearJS(), why);
        return;
    }
    if (!url.length) { if (!stt[@"t0"]) stt[@"t0"] = @(now); return; }
    double dt = now - [stt[@"t0"] doubleValue];
    NSInteger done = [stt[@"done"] integerValue];
    double stages[3] = {0.5, 1.5, 3.0};
    for (int i = 0; i < 3; i++) {
        if ((done & (1 << i)) || dt < stages[i]) continue;
        done |= (1 << i);
        stt[@"done"] = @(done);
        ReuseSearchWebEval(wk, ReuseSearchWebClearJS(), [NSString stringWithFormat:@"%.1fs", stages[i]]);
        if (i == 2) ReuseSearchWebEval(wk, ReuseSearchWebWhiteJS(), @"white");
        break;
    }
}
// 第一层功能子页等：只找 WKWebView 处理，别的不动
void ReuseSearchClearWebIn(UIView *root) {
    if (!root) return;
    Class wk = NSClassFromString(@"WKWebView");
    if (!wk) return;
    NSMutableArray *st = [NSMutableArray arrayWithObject:root];
    int gd = 0;
    while (st.count && gd++ < 800) {
        UIView *v = st.lastObject; [st removeLastObject];
        if (v.hidden || (v.tag >= kReuseTagSkipLo && v.tag <= kReuseTagSkipHiR17)) continue;
        if ([v isKindOfClass:wk]) { ReuseSearchWebClear(v, root); continue; }
        if ([v isKindOfClass:[UITableViewCell class]] || [v isKindOfClass:[UICollectionViewCell class]]) continue;
        [st addObjectsFromArray:v.subviews];
    }
}
void ReuseSearchClearWhite(UIView *root) {
    if (!root) return;
    CGFloat W = root.bounds.size.width;
    Class wk = NSClassFromString(@"WKWebView");
    NSMutableArray *st = [NSMutableArray arrayWithObject:root];
    int gd = 0;
    while (st.count && gd++ < 1500) {
        UIView *v = st.lastObject; [st removeLastObject];
        if (v.hidden || (v.tag >= kReuseTagSkipLo && v.tag <= kReuseTagSkipHiR17)) continue;
        if (wk && [v isKindOfClass:wk]) { ReuseSearchWebClear(v, root); continue; }   // r18
        [st addObjectsFromArray:v.subviews];
        if ([v isKindOfClass:[UILabel class]] || [v isKindOfClass:[UIButton class]] || [v isKindOfClass:[UIImageView class]] || [v isKindOfClass:[UITextField class]] || [v isKindOfClass:[UITextView class]]) continue;
        if (v == root || v.bounds.size.width < W * 0.6 || v.bounds.size.height < 44) continue;
        if (ReuseIsWhiteish(v.backgroundColor)) v.backgroundColor = [UIColor clearColor];
        else if (v.layer.backgroundColor && ReuseIsWhiteish([UIColor colorWithCGColor:v.layer.backgroundColor])) v.layer.backgroundColor = NULL;
    }
}
// r17：右上角按钮的图：customView 里的 UIButton 的图 > 里面的图片 > item.image
UIImage *ReuseSearchItemImage(UIBarButtonItem *it, UIButton *alt) {
    UIButton *b = alt;
    UIView *cv = it.customView;
    if (!b && [cv isKindOfClass:[UIButton class]]) b = (UIButton *)cv;
    if (!b) for (UIView *sv in cv.subviews) if ([sv isKindOfClass:[UIButton class]]) { b = (UIButton *)sv; break; }
    UIImage *im = [b imageForState:UIControlStateNormal] ?: b.currentImage;
    if (!im && cv) for (UIView *sv in cv.subviews) if ([sv isKindOfClass:[UIImageView class]] && ((UIImageView *)sv).image) { im = ((UIImageView *)sv).image; break; }
    if (!im && alt) for (UIView *sv in alt.subviews) if ([sv isKindOfClass:[UIImageView class]] && ((UIImageView *)sv).image) { im = ((UIImageView *)sv).image; break; }
    return im ?: it.image;
}
UIView *ReuseSearchGlassCapsule(void) {
    UIVisualEffectView *gv = ReuseMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
    gv.userInteractionEnabled = NO; gv.clipsToBounds = YES; gv.tag = kReuseTagChipGlass;
    gv.layer.cornerCurve = kCACornerCurveContinuous;
    gv.layer.borderWidth = 0.5;
    gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
    return gv;
}
// r22：clean = 右滑 / 滑出返回：上一页已经满不透明度露出来了，盖一张当前截图、无动画 pop、两帧后直接拿掉（不交叉淡入）
// r25：设备上收尾闪一下（r24 日志 `search pop backing live=0 effect=UIGlassEffect snap=1 glass=4`、`live=0 effect=none snap=1 full=1`）：
// 0.05 秒后就拿掉垫的那组，真上一页这时还没画出来（一帧空档 / 合成不对）。改为：pop 之后马上把上一页真视图（导航顶上那页；回主面板时还有
// 面板根视图、它的容器、大玻璃）取消隐藏、layoutIfNeeded；下一轮（pop 的 CATransaction 已经提交）确认它在窗口里、看得见、有尺寸
// （不行就每帧再看，最多 8 帧），再在一个 CATransaction 里 0.12 秒淡出拿掉垫的那组。诊断 `search pop end swap gap= bgMatch= wait=`。
static UIView *ReuseSearchPopPrevView(UINavigationController *nav) {
    UIViewController *top = nav.topViewController;
    return top.isViewLoaded ? top.view : nil;
}
static void ReuseSearchPopEndPrepare(UINavigationController *nav) {
    if (!nav) return;
    NSMutableArray *views = [NSMutableArray array];
    UIViewController *top = nav.topViewController;
    if (top.isViewLoaded) [views addObject:top.view];
    if (![top isKindOfClass:[ReuseSearchCardHost class]]) {
        UIViewController *sv = gReuseSearchSheetVC;
        if (sv.isViewLoaded) { [views addObject:sv.view]; if (sv.view.superview) [views addObject:sv.view.superview]; }
        if (gReuseSearchSheetBg) [views addObject:gReuseSearchSheetBg];
    }
    [nav.view setNeedsLayout];
    [nav.view layoutIfNeeded];
    for (UIView *v in views) { if (v.hidden) v.hidden = NO; [v layoutIfNeeded]; }
}
static void ReuseSearchPopEndSwapTry(UIView *ov, UINavigationController *nav, NSString *bgMatch, int tries) {
    UIView *pv = ReuseSearchPopPrevView(nav);
    BOOL ready = pv && pv.window && !pv.hidden && pv.alpha > 0.01 && pv.bounds.size.width > 1 && pv.bounds.size.height > 1;
    if (!ready && tries < 8 && nav && (!ov || ov.superview)) {
        __weak UINavigationController *wnav = nav;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(NSEC_PER_SEC / 60)), dispatch_get_main_queue(), ^{
            ReuseSearchPopEndSwapTry(ov, wnav, bgMatch, tries + 1);
        });
        return;
    }
    static int nlog = 0;
    if (nlog < 30) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search pop end swap gap=%d bgMatch=%@ wait=%d cover=%d prev=%@", ready ? 0 : 1, bgMatch ?: @"?", tries, ov != nil, pv ? NSStringFromClass([nav.topViewController class]) : @"none"]); }
    if (!ov) return;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [ov removeFromSuperview]; }];
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{ ov.alpha = 0; } completion:nil];
    [CATransaction commit];
}
static void ReuseSearchPopEndSwap(UIView *ov, UINavigationController *nav, NSString *bgMatch) {
    ReuseSearchPopEndPrepare(nav);
    __weak UINavigationController *wnav = nav;
    dispatch_async(dispatch_get_main_queue(), ^{ ReuseSearchPopEndSwapTry(ov, wnav, bgMatch, 0); });
}

void ReuseSearchCardHostPop(ReuseSearchCardHost *h, BOOL all, void (^then)(void)) { ReuseSearchCardHostPopEx(h, all, NO, then); }
void ReuseSearchCardHostPopClean(ReuseSearchCardHost *h) {
    ReuseDiagLog([NSString stringWithFormat:@"search pop transition clean dim=0 shadow=0 via=card prev=%d cls=%@", h.prevSnap != nil ? 1 : 0, NSStringFromClass([h.inner class])]);
    ReuseSearchCardHostPopEx(h, NO, YES, nil);
}
static void ReuseSearchCardHostPopEx(ReuseSearchCardHost *h, BOOL all, BOOL clean, void (^then)(void)) {
    UINavigationController *nav = h.navigationController;
    if (!nav) { if (then) then(); return; }
    // r23：右滑 / 滑出返回（clean）：下面已经是上一页的真视图（或同样的真玻璃重建）时不盖截图（截图的模糊比实时的弱，会跳一下）
    BOOL skipCover = NO;
    // r25：垫的和真上一页的玻璃是不是同一种（live = 用的就是真视图；main 面板比 effect 类；整窗截图 = snap）
    NSString *bgMatch = @"na";
    if (clean) {
        if (h.prevLive) bgMatch = @"live";
        else if (h.prevBack && h.prevBack.superview == h.view) {
            NSString *cur = [gReuseSearchSheetBg isKindOfClass:[UIVisualEffectView class]] ? ReuseEffectDesc(((UIVisualEffectView *)gReuseSearchSheetBg).effect) : @"none";
            bgMatch = [cur isEqualToString:h.prevEffectCls ?: @""] ? @"1" : [NSString stringWithFormat:@"0(%@/%@)", h.prevEffectCls ?: @"?", cur];
        } else if (h.prevView.superview == h.view) bgMatch = @"snap";
    }
    UIView *ov = clean ? [h popCover:&skipCover] : nil;
    if (clean && h.popNoCover) { skipCover = YES; ov = nil; bgMatch = @"live-main"; }   // r26：主面板真视图已经搬到窗口上，什么都不盖
    if (!skipCover) ov = ReuseSearchFadeBegin(h.view.window);
    ReuseDiagLog([NSString stringWithFormat:@"search sub page back: card pop all=%d depth=%lu", all, (unsigned long)nav.viewControllers.count]);
    NSArray *vcs = nav.viewControllers;
    UIViewController *target = nil;
    if (all) {
        // r16：子页里还有更深的页（也在卡片里）：一次退到第一层卡片之前
        for (NSUInteger i = 0; i < vcs.count; i++) if ([vcs[i] isKindOfClass:[ReuseSearchCardHost class]]) { if (i > 0) target = vcs[i - 1]; break; }
    }
    if (target) [nav popToViewController:target animated:NO];
    else {
        if ([vcs containsObject:h] && nav.topViewController != h) [nav popToViewController:h animated:NO];
        [nav popViewControllerAnimated:NO];
    }
    if ([nav.topViewController isKindOfClass:[ReuseSearchCardHost class]]) {
        // 回到上一层卡片子页
        gReuseSearchNavSub = nav.topViewController;
        if (clean) ReuseSearchPopEndSwap(ov, nav, bgMatch); else ReuseSearchFadeEnd(ov);   // r25
        if (then) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), then);
        return;
    }
    gReuseSearchNavSub = nil;
    UIViewController *sv = gReuseSearchSheetVC;
    if (sv) { ReuseSearchSheetKeep(1000000); [[ReuseSearchSheetTicker shared] start]; }
    if (clean) ReuseSearchPopEndSwap(ov, nav, bgMatch); else ReuseSearchFadeEnd(ov);   // r25
    if (then) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), then);
}
