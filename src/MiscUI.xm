// WCGlow · MiscUI
// 其他界面：置顶折叠、表情包圆角、截图转发隐藏、头像圆角 / 隐藏原群名（WCGApplyCellExtras）、聊天页搜索按钮、副标题、铃铛、标题居中（MMTitleView）、分割线工具 WCGHideHairlinesIn
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

// v51：主页置顶折叠——阈值是 MainSessionMgr 上的可写属性，默认 7。
// 直接 hook getter 返回设置页的值，微信每次判断折不折都走这里，
// 不怕实现里别处又把它改回 7。
%hook MainSessionMgr
- (long long)minTopCountToFold {
    return WCGFoldTopCount();
}
%end

// v51：表情包圆角——表情在 EmoticonMessageCellView 的 m_emoticonView 里，
// 真正的图片是它里面那个 m_animatedImageView（UIImageView）。
// 应用内分享的表情包是 AppEmoticonMessageCellView，自己也有一份
// m_emoticonView 和 layoutContentView，单独再 hook 一次。
%hook EmoticonMessageCellView
- (void)layoutContentView {
    %orig;
    @try {
        UIView *emoView = [self valueForKey:@"m_emoticonView"];
        UIView *imgView = emoView ? [emoView valueForKey:@"m_animatedImageView"] : nil;
        if (imgView) {
            // v52：底色清掉，防透明表情的角透出白色（跟图片消息同理）。
            imgView.backgroundColor = [UIColor clearColor];
            imgView.layer.cornerRadius = WCGEmoticonCornerRadius();
            imgView.layer.masksToBounds = YES;
        }
    } @catch (__unused NSException *e) {}
}
%end
%hook AppEmoticonMessageCellView
- (void)layoutContentView {
    %orig;
    @try {
        UIView *emoView = [self valueForKey:@"m_emoticonView"];
        UIView *imgView = emoView ? [emoView valueForKey:@"m_animatedImageView"] : nil;
        if (imgView) {
            // v52：底色清掉，防透明表情的角透出白色（跟图片消息同理）。
            imgView.backgroundColor = [UIColor clearColor];
            imgView.layer.cornerRadius = WCGEmoticonCornerRadius();
            imgView.layer.masksToBounds = YES;
        }
    } @catch (__unused NSException *e) {}
}
%end

// ---------- 0.0-9：图片 / 视频消息缩略图圆角 ----------
// 只认聊天 cell（类名含 ImageMessageCellView / VideoMessageCellView，不含 Emoticon；类名是猜的，按包含判断），
// 不碰全屏查看器。缩略图 = cell 里面积最大的 UIImageView（≥44pt，跳过头像类），记弱引用，只在值变了才改 layer。
// 滑杆 0 = 不动：之前改过的恢复成原样（原 cornerRadius / masksToBounds 记在视图上）。
static char kWCGMediaThumbKey;    // cell 上：缩略图（弱引用盒子）
static char kWCGMediaOrigKey;     // 缩略图上：改之前的 @[cornerRadius, masksToBounds]
static int gWCGMediaLogN = 0;
static BOOL WCGMediaCellClass(Class c) {
    // 0.1-2n：按类缓存（WCGClassNameHas），不再每次布局 NSStringFromClass；规则不变
    return (WCGClassNameHas(c, @"ImageMessageCellView", 0) || WCGClassNameHas(c, @"VideoMessageCellView", 0)) && !WCGClassNameHas(c, @"Emoticon", 0);
}
static UIImageView *WCGMediaFindThumb(UIView *cellView) {
    UIImageView *best = nil; CGFloat area = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[cellView, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 200) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != cellView) {
            if (x.hidden || (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR26) || x.tag == kWCGAntiRecallLabelTag) continue;
            if (WCGClassNameHas([x class], @"Head", 0)) continue;   // 头像
            if ([x isKindOfClass:[UIImageView class]]) {
                CGSize z = x.bounds.size;
                CGFloat a = z.width * z.height;
                if (z.width >= 44 && z.height >= 44 && a > area) { area = a; best = (UIImageView *)x; }
            }
        }
        if (d < 6) for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    return best;
}
// ---------- 0.1-2：图片缩略图白角 ----------
// 0.1-1 设备诊断：视频好了，图片缩略图（ImageMessageCellView 里的 YYAsyncImageView）圆了，四个角却是白的——
// 缩略图后面 / 周围还有东西（气泡底图 / 遮罩图 / 描边层 / 父视图底色）。只对图片 cell、滑杆 > 0 时：
// 1) 缩略图往上的父视图链：frame（换到 cell 坐标）和缩略图差 ≤ 2pt 的一路同样圆角 + 剪裁，遇到对不上的停（不含 cell）；
// 2) cell 子树里别的视图 / 纯图层（不是缩略图本身、它的子孙、上面那条父视图链）frame 和缩略图差 ≤ 2pt 的：圆角 + 剪裁，底色清掉；
// 3) 缩略图或它父视图上有 layer.mask（气泡形状的遮罩图）：换成我们的圆角矩形遮罩（CAShapeLayer，按缩略图在那一层里的位置）。
// 改之前的值记在各自图层上（关联对象），改过的图层记在 cell 上；滑回 0 / 缩略图换了就全部换回。
// 每次启动第一次碰到图片 cell 记一次整棵子树（类、frame、底色、圆角、遮罩、描边，含纯图层）。
static char kWCGMediaXOrigKey;     // 0.1-2 图层上：改之前的 {cr, mtb, cc, bg, mask, hasMask}
static char kWCGMediaXListKey;     // 0.1-2 cell 上：改过的图层（强引用数组）
static char kWCGMediaXMaskKey;     // 0.1-2 我们造的遮罩图层上的标记
static char kWCGMediaXLogKey;      // 0.1-2 cell 上：上次记日志的计数串
static BOOL gWCGMediaXTreeLogged = NO;
static BOOL WCGMediaXNear(CGRect a, CGRect b) {
    return fabs(CGRectGetMinX(a) - CGRectGetMinX(b)) <= 2 && fabs(CGRectGetMinY(a) - CGRectGetMinY(b)) <= 2
        && fabs(CGRectGetMaxX(a) - CGRectGetMaxX(b)) <= 2 && fabs(CGRectGetMaxY(a) - CGRectGetMaxY(b)) <= 2;
}
static NSString *WCGMediaXColorStr(CGColorRef c) {
    if (!c) return @"-";
    UIColor *u = [UIColor colorWithCGColor:c];
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([u getRed:&r green:&g blue:&b alpha:&a]) return [NSString stringWithFormat:@"%02X%02X%02X/%.2f", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255), a];
    CGFloat w = 0;
    if ([u getWhite:&w alpha:&a]) return [NSString stringWithFormat:@"w%.2f/%.2f", w, a];
    return @"?";
}
static NSString *WCGMediaXLayerDesc(CALayer *l, UIView *cellView) {
    CGRect f = [l convertRect:l.bounds toLayer:cellView.layer];
    NSMutableString *s = [NSMutableString stringWithFormat:@"%@ %@", NSStringFromCGRect(f), l.hidden ? @"H " : @""];
    if (l.opacity < 0.99) [s appendFormat:@"op%.2f ", l.opacity];
    [s appendFormat:@"bg=%@ cr=%.1f%@", WCGMediaXColorStr(l.backgroundColor), l.cornerRadius, l.masksToBounds ? @" mtb" : @""];
    if (l.mask) [s appendFormat:@" mask=%@%@", NSStringFromClass([l.mask class]), l.mask.contents ? @"(img)" : @""];
    if (l.borderWidth > 0) [s appendFormat:@" border=%.1f/%@", l.borderWidth, WCGMediaXColorStr(l.borderColor)];
    if (l.contents) [s appendString:@" contents"];
    if ([l isKindOfClass:[CAShapeLayer class]]) {
        CAShapeLayer *sl = (CAShapeLayer *)l;
        [s appendFormat:@" fill=%@ stroke=%@/%.1f", WCGMediaXColorStr(sl.fillColor), WCGMediaXColorStr(sl.strokeColor), sl.lineWidth];
    }
    return s;
}
static void WCGMediaXDumpLayers(NSMutableString *out, int *n, CALayer *l, int d, UIView *cellView) {
    for (CALayer *sl in l.sublayers) {
        if (*n > 160) return;
        if ([sl.delegate isKindOfClass:[UIView class]]) continue;   // 视图的图层在视图那一支记
        (*n)++;
        [out appendFormat:@"\n%@L %@ %@", [@"" stringByPaddingToLength:(NSUInteger)(d * 2) withString:@" " startingAtIndex:0], NSStringFromClass([sl class]), WCGMediaXLayerDesc(sl, cellView)];
        if (d < 10) WCGMediaXDumpLayers(out, n, sl, d + 1, cellView);
    }
}
static void WCGMediaXDumpView(NSMutableString *out, int *n, UIView *v, int d, UIView *cellView, UIView *thumb) {
    if (*n > 160) return;
    (*n)++;
    [out appendFormat:@"\n%@%@%@ %@", [@"" stringByPaddingToLength:(NSUInteger)(d * 2) withString:@" " startingAtIndex:0], v == thumb ? @"*" : @"", NSStringFromClass([v class]), WCGMediaXLayerDesc(v.layer, cellView)];
    if (v.alpha < 0.99) [out appendFormat:@" a%.2f", v.alpha];
    if ([v isKindOfClass:[UIImageView class]] && ((UIImageView *)v).image) [out appendFormat:@" img%@", NSStringFromCGSize(((UIImageView *)v).image.size)];
    WCGMediaXDumpLayers(out, n, v.layer, d + 1, cellView);
    if (d < 10) for (UIView *sv in v.subviews) WCGMediaXDumpView(out, n, sv, d + 1, cellView, thumb);
}
static void WCGMediaXTreeDump(UIView *cellView, UIView *thumb) {
    NSMutableString *out = [NSMutableString stringWithFormat:@"media corner image tree cell=%@ thumb=%@ %@:", NSStringFromClass([cellView class]), NSStringFromClass([thumb class]),
                            NSStringFromCGRect([thumb convertRect:thumb.bounds toView:cellView])];
    int n = 0;
    WCGMediaXDumpView(out, &n, cellView, 0, cellView, thumb);
    WCGDiagLog(out);
}
static void WCGMediaXRemember(UIView *cellView, CALayer *l) {
    if (objc_getAssociatedObject(l, &kWCGMediaXOrigKey)) return;
    NSMutableDictionary *o = [NSMutableDictionary dictionary];
    o[@"cr"] = @(l.cornerRadius); o[@"mtb"] = @(l.masksToBounds); o[@"cc"] = l.cornerCurve ?: kCACornerCurveCircular;
    if (l.mask && !objc_getAssociatedObject(l.mask, &kWCGMediaXMaskKey)) o[@"mask"] = l.mask;
    objc_setAssociatedObject(l, &kWCGMediaXOrigKey, o, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableArray *list = objc_getAssociatedObject(cellView, &kWCGMediaXListKey);
    if (!list) { list = [NSMutableArray array]; objc_setAssociatedObject(cellView, &kWCGMediaXListKey, list, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (![list containsObject:l]) [list addObject:l];
}
static void WCGMediaXRound(UIView *cellView, CALayer *l, CGFloat r) {
    if (fabs(l.cornerRadius - r) <= 0.01 && l.masksToBounds && l.cornerCurve == kCACornerCurveContinuous) return;
    WCGMediaXRemember(cellView, l);
    NSMutableDictionary *o = objc_getAssociatedObject(l, &kWCGMediaXOrigKey);
    o[@"rounded"] = @YES;
    if (fabs(l.cornerRadius - r) > 0.01) l.cornerRadius = r;
    if (!l.masksToBounds) l.masksToBounds = YES;
    if (l.cornerCurve != kCACornerCurveContinuous) l.cornerCurve = kCACornerCurveContinuous;
}
static void WCGMediaXClearBg(UIView *cellView, CALayer *l) {
    if (!l.backgroundColor || CGColorGetAlpha(l.backgroundColor) < 0.01) return;
    WCGMediaXRemember(cellView, l);
    NSMutableDictionary *o = objc_getAssociatedObject(l, &kWCGMediaXOrigKey);
    if (!o[@"bgSet"]) { o[@"bgSet"] = @YES; if (l.backgroundColor) o[@"bg"] = (__bridge id)l.backgroundColor; }
    l.backgroundColor = [UIColor clearColor].CGColor;
}
// 0.1-2b 第 7 项：缩略图父视图的描边（0.1-2 设备：父视图 bg=FFFFFF + border 0.3/10% 黑，白角就是它）：borderWidth 设 0，原值记着
static void WCGMediaXClearBorder(UIView *cellView, CALayer *l) {
    if (l.borderWidth <= 0) return;
    WCGMediaXRemember(cellView, l);
    NSMutableDictionary *o = objc_getAssociatedObject(l, &kWCGMediaXOrigKey);
    if (!o[@"bwSet"]) { o[@"bwSet"] = @YES; o[@"bw"] = @(l.borderWidth); }
    l.borderWidth = 0;
}
// 有遮罩（不是我们的）→ 换成圆角矩形；是我们的 → 跟着大小 / 半径更新。rect = 缩略图在这一层里的位置
static int WCGMediaXMask(UIView *cellView, CALayer *l, CGRect rect, CGFloat r) {
    CALayer *m = l.mask;
    if (!m) return 0;
    CAShapeLayer *ours = objc_getAssociatedObject(m, &kWCGMediaXMaskKey) ? (CAShapeLayer *)m : nil;
    if (!ours) {
        WCGMediaXRemember(cellView, l);
        NSMutableDictionary *o = objc_getAssociatedObject(l, &kWCGMediaXOrigKey);
        o[@"mask"] = m;   // 微信后来换过遮罩：以最新的为原值
        ours = [CAShapeLayer layer];
        objc_setAssociatedObject(ours, &kWCGMediaXMaskKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ours.fillColor = [UIColor blackColor].CGColor;
        l.mask = ours;
    }
    NSString *sig = [NSString stringWithFormat:@"%@|%@|%.2f", NSStringFromCGRect(l.bounds), NSStringFromCGRect(rect), r];
    if (![ours.name isEqualToString:sig]) {
        ours.name = sig;
        ours.frame = l.bounds;
        ours.path = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:r].CGPath;
    }
    return 1;
}
static void WCGMediaXRestore(UIView *cellView) {
    NSMutableArray *list = objc_getAssociatedObject(cellView, &kWCGMediaXListKey);
    if (!list.count) return;
    for (CALayer *l in list) {
        NSDictionary *o = objc_getAssociatedObject(l, &kWCGMediaXOrigKey);
        if (!o) continue;
        if ([o[@"rounded"] boolValue]) {
            l.cornerRadius = [o[@"cr"] doubleValue];
            l.masksToBounds = [o[@"mtb"] boolValue];
            l.cornerCurve = o[@"cc"];
        }
        if ([o[@"bgSet"] boolValue]) l.backgroundColor = (__bridge CGColorRef)o[@"bg"];
        if ([o[@"bwSet"] boolValue]) l.borderWidth = [o[@"bw"] doubleValue];   // 0.1-2b
        if (l.mask && objc_getAssociatedObject(l.mask, &kWCGMediaXMaskKey)) l.mask = o[@"mask"];
        objc_setAssociatedObject(l, &kWCGMediaXOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [list removeAllObjects];
}
static void WCGMediaXApply(UIView *cellView, UIView *thumb, CGFloat r) {
    CGRect tf = [thumb convertRect:thumb.bounds toView:cellView];
    if (tf.size.width < 1 || tf.size.height < 1) return;
    if (!gWCGMediaXTreeLogged) { gWCGMediaXTreeLogged = YES; WCGMediaXTreeDump(cellView, thumb); }
    static BOOL videoDumped = NO;   // 0.1-2x：视频 cell 另记一次
    if (!videoDumped && WCGClassNameHas([cellView class], @"VideoMessageCellView", 0)) { videoDumped = YES; WCGDiagViewDump(@"media video tree", cellView, cellView); }
    int chain = 0, sib = 0, masks = 0, pfix = 0;
    // 3) 缩略图自己的遮罩
    masks += WCGMediaXMask(cellView, thumb.layer, thumb.layer.bounds, r);
    // 1) 父视图链
    NSMutableSet *skip = [NSMutableSet setWithObject:[NSValue valueWithNonretainedObject:thumb]];
    UIView *p = thumb.superview;
    BOOL first = YES;
    while (p && p != cellView) {
        [skip addObject:[NSValue valueWithNonretainedObject:p]];
        CGRect pf = [p convertRect:p.bounds toView:cellView];
        BOOL near = WCGMediaXNear(pf, tf);
        if (first || near) masks += WCGMediaXMask(cellView, p.layer, [thumb convertRect:thumb.bounds toView:p], r);   // 直接父视图的遮罩不论大小都换
        // 0.1-2b：直接父视图（大小差 ≤ 6pt）或对得上的链上视图：清白底、去描边、圆角 = 滑杆、剪裁
        BOOL nearish = near || (first && fabs(pf.size.width - tf.size.width) <= 6 && fabs(pf.size.height - tf.size.height) <= 6);
        if (nearish) { WCGMediaXClearBg(cellView, p.layer); WCGMediaXClearBorder(cellView, p.layer); pfix++; }
        if (!near && nearish) { WCGMediaXRound(cellView, p.layer, r); chain++; }
        if (!near) break;
        WCGMediaXRound(cellView, p.layer, r);
        chain++;
        first = NO;
        p = p.superview;
    }
    for (UIView *q = p.superview; q && q != cellView; q = q.superview) [skip addObject:[NSValue valueWithNonretainedObject:q]];
    // 2) 兄弟视图 / 纯图层
    NSMutableArray *queue = [NSMutableArray arrayWithObject:@[cellView, @0]];
    NSUInteger i = 0;
    while (i < queue.count && i < 300) {
        NSArray *e = queue[i++];
        UIView *v = e[0]; int d = [e[1] intValue];
        if (v == thumb) continue;   // 缩略图的子孙它自己会剪
        if (v != cellView) {
            if (v.tag >= kWCGTagSkipLo && v.tag <= kWCGTagSkipHiR26) continue;
            if (WCGClassNameHas([v class], @"Head", 0)) continue;
        }
        BOOL isChain = (v == cellView) || [skip containsObject:[NSValue valueWithNonretainedObject:v]];
        if (!isChain && WCGMediaXNear([v convertRect:v.bounds toView:cellView], tf)) {
            WCGMediaXRound(cellView, v.layer, r);
            WCGMediaXClearBg(cellView, v.layer);
            masks += WCGMediaXMask(cellView, v.layer, [thumb convertRect:thumb.bounds toView:v], r);
            sib++;
        }
        // 这个视图自己的纯图层（不是子视图的图层），两层深
        NSMutableArray *ls = [NSMutableArray arrayWithArray:v.layer.sublayers ?: @[]];
        for (NSUInteger j = 0; j < ls.count && j < 60; j++) {
            CALayer *sl = ls[j];
            if ([sl.delegate isKindOfClass:[UIView class]]) continue;
            if (WCGMediaXNear([sl convertRect:sl.bounds toLayer:cellView.layer], tf)) {
                WCGMediaXRound(cellView, sl, r);
                WCGMediaXClearBg(cellView, sl);
                sib++;
            }
            if (sl.superlayer == v.layer) for (CALayer *ss in sl.sublayers) if (![ss.delegate isKindOfClass:[UIView class]]) [ls addObject:ss];
        }
        if (d < 8) for (UIView *sv in v.subviews) if (!sv.hidden) [queue addObject:@[sv, @(d + 1)]];
    }
    static int logN = 0;
    if (logN < 6) {
        NSString *sig = [NSString stringWithFormat:@"%d/%d/%d/%d", chain, sib, masks, pfix];
        NSString *last = objc_getAssociatedObject(cellView, &kWCGMediaXLogKey);
        if (![last isEqualToString:sig]) {
            objc_setAssociatedObject(cellView, &kWCGMediaXLogKey, sig, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            logN++;
            WCGDiagLog([NSString stringWithFormat:@"media corner image extras chain=%d sib=%d masks=%d pfix=%d r=%.0f thumb=%@", chain, sib, masks, pfix, r, NSStringFromCGRect(tf)]);
        }
    }
}
void WCGMediaCornerApply(UIView *cellView) {
    if (!cellView || !WCGMediaCellClass([cellView class])) return;
    CGFloat r = WCGMediaCornerRadius();
    WCGWeakBox *box = objc_getAssociatedObject(cellView, &kWCGMediaThumbKey);
    UIImageView *thumb = (UIImageView *)box.view;
    BOOL isImage = WCGClassNameHas([cellView class], @"ImageMessageCellView", 0);   // 0.1-2：只有图片 cell 处理白角
    // 0.1-2x 第 7 项：视频缩略图四角露出灰 / 白底（IMG_2975/2976）→ 视频 cell 也走同一套「白角」处理（父视图链 / 兄弟 / 遮罩同圆角 + 剪裁、清底色、去描边），
    //   同一个开关（图片视频圆角滑杆）；第一次记一次 `media video tree`（视频 cell 的视图树）。
    if (!isImage && WCGClassNameHas([cellView class], @"VideoMessageCellView", 0)) isImage = YES;
    if (r <= 0 && !thumb) { if (isImage) WCGMediaXRestore(cellView); return; }   // 没改过、也不用改（0.1-2：缩略图没了也把周围换回）
    if (!thumb || ![thumb isDescendantOfView:cellView] || thumb.hidden) {
        UIImageView *found = WCGMediaFindThumb(cellView);
        if (thumb != found) WCGMediaXRestore(cellView);   // 0.1-2：缩略图换了，周围改过的先换回
        if (thumb && thumb != found) {   // 换了视图：旧的放回原样
            NSArray *o = objc_getAssociatedObject(thumb, &kWCGMediaOrigKey);
            if (o) { thumb.layer.cornerRadius = [o[0] doubleValue]; thumb.layer.masksToBounds = [o[1] boolValue]; objc_setAssociatedObject(thumb, &kWCGMediaOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        }
        thumb = found;
        if (!box) { box = [WCGWeakBox new]; objc_setAssociatedObject(cellView, &kWCGMediaThumbKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        box.view = thumb;
        if (thumb && gWCGMediaLogN++ < 6) WCGDiagLog([NSString stringWithFormat:@"media corner cell=%@ thumb=%@ %@", NSStringFromClass([cellView class]), NSStringFromClass([thumb class]), NSStringFromCGSize(thumb.bounds.size)]);
    }
    if (!thumb) return;
    NSArray *orig = objc_getAssociatedObject(thumb, &kWCGMediaOrigKey);
    if (r <= 0) {
        if (orig) {
            thumb.layer.cornerRadius = [orig[0] doubleValue];
            thumb.layer.masksToBounds = [orig[1] boolValue];
            objc_setAssociatedObject(thumb, &kWCGMediaOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        WCGMediaXRestore(cellView);   // 0.1-2：父视图链 / 兄弟 / 遮罩换回
        return;
    }
    if (!orig) objc_setAssociatedObject(thumb, &kWCGMediaOrigKey, @[@(thumb.layer.cornerRadius), @(thumb.layer.masksToBounds)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (fabs(thumb.layer.cornerRadius - r) > 0.01) thumb.layer.cornerRadius = r;
    if (!thumb.layer.masksToBounds) thumb.layer.masksToBounds = YES;
    if (thumb.layer.cornerCurve != kCACornerCurveContinuous) thumb.layer.cornerCurve = kCACornerCurveContinuous;
    if (isImage) WCGMediaXApply(cellView, thumb, r);   // 0.1-2：白角
}
// 滑杆拖动时：当前窗口里看得见的消息 cell 重新排一次
void WCGMediaCornerRefreshVisible(void) {
    @try {
        UIViewController *chatVC = nil;
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
            if (chatVC) break;
        }
        UITableView *tv = chatVC ? WCGFindTableView(chatVC.view) : nil;
        for (UITableViewCell *c in tv.visibleCells) {
            UIView *cv = WCGFindMsgCellViewIn(c.contentView, 5);
            if (cv) WCGMediaCornerApply(cv);
        }
    } @catch (__unused NSException *e) {}
}

// 截图后右下角的「转发截图」入口（MMScreenShotForwardView 装着 entries，
// 每项 MMScreenShotEntry 有 title）。开关打开时把标题带「转发」的项拿掉，
// 拿完没有了就整块藏起来，其他入口（AI 等）不受影响。
%hook MMScreenShotForwardView
- (void)configureWithEntries:(id)entries {
    NSMutableArray *kept = nil;   // 0.0-8 A8：先在 @try 里算好，%orig 在外面
    @try {
        if (WCGHideScreenshotForwardEnabled() && [entries isKindOfClass:[NSArray class]]) {
            kept = [NSMutableArray array];
            for (id e in (NSArray *)entries) {
                NSString *title = nil;
                @try { title = [e valueForKey:@"title"]; } @catch (__unused NSException *ex) {}
                if ([title isKindOfClass:[NSString class]] && [title containsString:@"转发"]) continue;
                [kept addObject:e];
            }
        }
    } @catch (__unused NSException *e) { kept = nil; }
    if (kept) {
        %orig(kept);
        if (!kept.count) ((UIView *)self).hidden = YES;
        return;
    }
    %orig;
}
- (void)layoutSubviews {
    %orig;
    @try { if (WCGHideScreenshotForwardEnabled()) {   // 0.0-8 A8
        NSArray *entries = nil;
        @try { entries = [self valueForKey:@"entries"]; } @catch (__unused NSException *e) {}
        BOOL anyVisible = NO;
        for (id e in ([entries isKindOfClass:[NSArray class]] ? entries : @[])) {
            NSString *title = nil;
            @try { title = [e valueForKey:@"title"]; } @catch (__unused NSException *ex) {}
            if (!([title isKindOfClass:[NSString class]] && [title containsString:@"转发"])) { anyVisible = YES; break; }
        }
        if (!anyVisible) ((UIView *)self).hidden = YES;
    } } @catch (__unused NSException *e) {}
}
%end
// 0.1-2y 第 2 项：截图后留下的「阴影」= MMScreenShotWindow（设备诊断 `shot overlay t=0.3 … MMScreenShotWindow{{0,0},{440,956}} a=1.00`）。
//   并进「隐藏转发截图」（tag 41）：开着时这个窗口 makeKeyAndVisible / setHidden:NO / layoutSubviews 后一律 hidden=YES、alpha=0；
//   类不在 = 不装。开关关掉后下次 setHidden:NO / makeKeyAndVisible 把我们改的 alpha 换回 1。诊断 `shot window hidden`（每进程一次）。
static char kWCGShotWinKey;
static IMP gWCGShotWinOrigMKV, gWCGShotWinOrigHidden, gWCGShotWinOrigLayout;
static void WCGShotWinApply(UIWindow *w) {
    if (WCGHideScreenshotForwardEnabled()) {
        if (!w.hidden) ((void (*)(id, SEL, BOOL))gWCGShotWinOrigHidden)(w, @selector(setHidden:), YES);
        if (w.alpha > 0) w.alpha = 0;
        objc_setAssociatedObject(w, &kWCGShotWinKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGDiagOnChange(@"shot window hidden", @"shot window hidden");
    } else if (objc_getAssociatedObject(w, &kWCGShotWinKey)) {
        w.alpha = 1;
        objc_setAssociatedObject(w, &kWCGShotWinKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void WCGShotWinMKV(UIWindow *self, SEL _cmd) {
    ((void (*)(id, SEL))gWCGShotWinOrigMKV)(self, _cmd);
    @try { WCGShotWinApply(self); } @catch (__unused NSException *e) {}
}
static void WCGShotWinSetHidden(UIWindow *self, SEL _cmd, BOOL h) {
    BOOL on = NO;
    @try { on = WCGHideScreenshotForwardEnabled(); } @catch (__unused NSException *e) {}
    ((void (*)(id, SEL, BOOL))gWCGShotWinOrigHidden)(self, _cmd, on ? YES : h);
    if (!h) { @try { WCGShotWinApply(self); } @catch (__unused NSException *e) {} }
}
static void WCGShotWinLayout(UIWindow *self, SEL _cmd) {
    ((void (*)(id, SEL))gWCGShotWinOrigLayout)(self, _cmd);
    @try { if (WCGHideScreenshotForwardEnabled() && (!self.hidden || self.alpha > 0)) WCGShotWinApply(self); } @catch (__unused NSException *e) {}
}
__attribute__((constructor)) static void WCGShotWinInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Class c = objc_getClass("MMScreenShotWindow");
        if (!c || ![c isSubclassOfClass:[UIWindow class]]) return;
        NSString *how = nil;
        gWCGShotWinOrigHidden = WCGHookOwnOrAdd(c, @selector(setHidden:), (IMP)WCGShotWinSetHidden, &how);
        if (!gWCGShotWinOrigHidden) return;
        gWCGShotWinOrigMKV = WCGHookOwnOrAdd(c, @selector(makeKeyAndVisible), (IMP)WCGShotWinMKV, &how);
        gWCGShotWinOrigLayout = WCGHookOwnOrAdd(c, @selector(layoutSubviews), (IMP)WCGShotWinLayout, &how);
    });
}
// ================= 0.1-2w 第 8 项：全局头像圆角（tag 77，WCGlowGlobalAvatarCorner，默认关）=================
// 「圆角头像」（tag 43）只管聊天消息 cell 的头像。这个开关让同一个「头像圆角」值（WCGAvatarCornerRadius）也用在首页会话列表、通讯录、我、
//   群成员列表、资料页……：只认已证实的类 MMHeadImageView（设备诊断 `chat more avatar v2 via=session:MMHeadImageView`、搜索卡片 / 我页头像一直在用），
//   钩它的 layoutSubviews（WCGHookOwnOrAdd：类自己有就 MSHookMessageEx，继承来的就只在这个类上 addMethod；方法不在 / 编码不对 = 不装，记一次）。
//   每次布局：头像视图和铺满它的直接子视图（里面的图）cornerRadius = 头像圆角、masksToBounds；原值记在视图上，开关关掉时换回。
//   每个页面（头像所在的 VC 类）第一次记一次 `avatar global vc=<VC 类> cls=<头像类> size= subs=<子视图类>`（最多 40 种），用来核对各页面头像是不是这个类。
static BOOL WCGGlobalAvatarRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyGlobalAvatarCorner]; }
BOOL WCGGlobalAvatarEnabled(void) { WCG_PREF_CACHED(BOOL, WCGGlobalAvatarRead()); }
static char kWCGGAOrigKey;   // 视图上：@[cornerRadius, masksToBounds]
static void WCGGlobalAvatarOne(UIView *x, BOOL on, CGFloat ar) {
    NSArray *o = objc_getAssociatedObject(x, &kWCGGAOrigKey);
    if (on) {
        if (!o) objc_setAssociatedObject(x, &kWCGGAOrigKey, @[@(x.layer.cornerRadius), @(x.layer.masksToBounds)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (fabs(x.layer.cornerRadius - ar) > 0.01) x.layer.cornerRadius = ar;
        if (!x.layer.masksToBounds) x.layer.masksToBounds = YES;
    } else if (o) {
        x.layer.cornerRadius = [o[0] doubleValue];
        x.layer.masksToBounds = [o[1] boolValue];
        objc_setAssociatedObject(x, &kWCGGAOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void WCGGlobalAvatarApply(UIView *hv) {
    BOOL on = WCGGlobalAvatarEnabled();
    if (!on && !objc_getAssociatedObject(hv, &kWCGGAOrigKey)) return;
    CGSize z = hv.bounds.size;
    if (on && (z.width < 8 || z.height < 8)) return;
    CGFloat ar = MIN(WCGAvatarCornerRadius(), MIN(z.width, z.height) / 2.0);
    WCGGlobalAvatarOne(hv, on, ar);
    for (UIView *sub in hv.subviews) {
        if (sub.tag >= 9400 && sub.tag < 9600) continue;
        CGRect f = sub.frame;
        if (on && (f.size.width < z.width - 2 || f.size.height < z.height - 2)) continue;   // 只管铺满的（里面的图），角标之类不碰
        WCGGlobalAvatarOne(sub, on, ar);
    }
    static char kSeenViewKey;   // 视图上：这个头像视图记过页面了（免得每次布局都走响应链）
    if (on && hv.window && !objc_getAssociatedObject(hv, &kSeenViewKey)) {
        objc_setAssociatedObject(hv, &kSeenViewKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static NSMutableSet *seen = nil;
        if (!seen) seen = [NSMutableSet set];
        if (seen.count < 40) {
            UIViewController *ovc = WCGOwnerVCOf(hv);
            NSString *vk = ovc ? NSStringFromClass([ovc class]) : @"-";
            if (![seen containsObject:vk]) {
                [seen addObject:vk];
                NSMutableArray *subs = [NSMutableArray array];
                for (UIView *sub in hv.subviews) [subs addObject:NSStringFromClass([sub class])];
                WCGDiagLog([NSString stringWithFormat:@"avatar global vc=%@ cls=%@ size=%@ r=%.0f subs=%@", vk, NSStringFromClass([hv class]), NSStringFromCGSize(z), ar, subs.count ? [subs componentsJoinedByString:@","] : @"-"]);
            }
        }
    }
}
static IMP gWCGHeadOrigLayout = NULL;
static void WCGHeadHookLayout(UIView *self, SEL _cmd) {
    if (gWCGHeadOrigLayout) ((void (*)(id, SEL))gWCGHeadOrigLayout)(self, _cmd);
    @try { WCGGlobalAvatarApply(self); } @catch (__unused NSException *e) {}
}
static void WCGGlobalAvatarInstall(void) {
    static BOOL done = NO;
    if (done || ![NSThread isMainThread]) return;
    done = YES;
    Class c = NSClassFromString(@"MMHeadImageView");
    NSString *how = nil;
    if (c) {
        Method m = class_getInstanceMethod(c, @selector(layoutSubviews));
        const char *e = m ? method_getTypeEncoding(m) : NULL;
        if (e && e[0] == 'v' && method_getNumberOfArguments(m) == 2) gWCGHeadOrigLayout = WCGHookOwnOrAdd(c, @selector(layoutSubviews), (IMP)WCGHeadHookLayout, &how);
        else how = e ? [NSString stringWithFormat:@"badenc(%s)", e] : @"missing";
    }
    WCGDiagLog([NSString stringWithFormat:@"avatar global hook cls=MMHeadImageView%@ layoutSubviews=%@", c ? @"" : @"(none)", how ?: @"-"]);
}
// %ctor（开关开着才装）/ 设置页拨开关：装钩子 + 让现在窗口里的头像重排（关掉 = 换回）
void WCGGlobalAvatarRefresh(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            if (WCGGlobalAvatarEnabled()) WCGGlobalAvatarInstall();
            Class c = NSClassFromString(@"MMHeadImageView");
            if (!c || !gWCGHeadOrigLayout) return;
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                NSMutableArray *q = [NSMutableArray arrayWithObject:w];
                NSUInteger i = 0;
                while (i < q.count && i < 4000) {
                    UIView *x = q[i++];
                    if ([x isKindOfClass:c]) { WCGGlobalAvatarApply(x); continue; }
                    [q addObjectsFromArray:x.subviews];
                }
            }
        } @catch (__unused NSException *e) {}
    });
}

__weak UIViewController *gWCGSearchVC = nil;
void WCGApplyCellExtras(UIView *cellView) {
    if (WCGRoundAvatarEnabled()) {
        id head = nil;
        @try { head = [(CommonMessageCellView *)cellView getHeadImageView]; } @catch (__unused NSException *e) {}
        if ([head isKindOfClass:[UIView class]]) {
            UIView *hv = (UIView *)head;
            CGFloat ar = WCGAvatarCornerRadius();   // 0.0-8：读一次
            // 0.1-2n：值一样就不写（每次消息 cell 布局都会进来）
            if (hv.layer.cornerRadius != ar) hv.layer.cornerRadius = ar;
            if (!hv.layer.masksToBounds) hv.layer.masksToBounds = YES;
            for (UIView *sub in hv.subviews) {
                if (sub.layer.cornerRadius != ar) sub.layer.cornerRadius = ar;
                if (!sub.layer.masksToBounds) sub.layer.masksToBounds = YES;
            }
        }
    }
    if (!objc_getAssociatedObject(cellView, &kWCGSwipeInstalledKey)) {
        objc_setAssociatedObject(cellView, &kWCGSwipeInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:[WCGFeatureHelper shared] action:@selector(onPan:)];
        // 横滑一旦被认定，就取消这次触摸，不会再「点进」图片/视频/文件
        pan.cancelsTouchesInView = YES;
        pan.delegate = [WCGFeatureHelper shared];
        [cellView addGestureRecognizer:pan];
    }
    // 0.0-6 修：快速定位。8.0.81 点引用块不一定走 handleTapReferMessage（有时直接打开/放大），
    // 所以在引用块上挂我们自己的点按，并让微信原来的点按等我们失败后才生效。
    UIView *referView = nil;
    if (WCGQuoteLocateEnabled() || WCGQuoteRoundEnabled()) {
        // 0.1-2n：同样的广度优先顺序和 400 个上限；队列按下标读（不再 removeObjectAtIndex:0 整体前移），类名按类缓存
        NSMutableArray *stack = [NSMutableArray arrayWithArray:cellView.subviews];
        NSUInteger qi = 0;
        int guard = 0;
        while (qi < stack.count && guard++ < 400) {
            UIView *v = stack[qi++];
            if (!v.hidden && WCGClassNameHas([v class], @"Refer", NSCaseInsensitiveSearch)) { referView = v; break; }
            [stack addObjectsFromArray:v.subviews];
        }
    }
    // r4：引用块灰底圆角，值跟随「气泡圆角」。灰底可能在引用块本身，也可能是铺满它的子视图（背景图）
    if (referView && WCGQuoteRoundEnabled()) {
        CGFloat qr = WCGBubbleCornerRadius();
        if (referView.bounds.size.height > 0) qr = MIN(qr, referView.bounds.size.height / 2.0);
        // 0.1-2n：值一样就不写（每次消息 cell 布局都会进来）
        CALayer *rl = referView.layer;
        if (rl.cornerRadius != qr) rl.cornerRadius = qr;
        if (![rl.cornerCurve isEqualToString:kCACornerCurveContinuous]) rl.cornerCurve = kCACornerCurveContinuous;
        if (!rl.masksToBounds) rl.masksToBounds = YES;
        for (UIView *sub in referView.subviews) {
            if (sub.bounds.size.width >= referView.bounds.size.width - 2 && sub.bounds.size.height >= referView.bounds.size.height - 2) {
                CALayer *sl = sub.layer;
                if (sl.cornerRadius != qr) sl.cornerRadius = qr;
                if (![sl.cornerCurve isEqualToString:kCACornerCurveContinuous]) sl.cornerCurve = kCACornerCurveContinuous;
                if (!sl.masksToBounds) sl.masksToBounds = YES;
            }
        }
    }
    if (WCGQuoteLocateEnabled()) {
        static char kReferTapKey;
        UIView *refer = referView;
        if (refer) {
            UITapGestureRecognizer *mine = objc_getAssociatedObject(refer, &kReferTapKey);
            if (!mine) {
                mine = [[UITapGestureRecognizer alloc] initWithTarget:[WCGFeatureHelper shared] action:@selector(onReferTap:)];
                refer.userInteractionEnabled = YES;
                [refer addGestureRecognizer:mine];
                objc_setAssociatedObject(refer, &kReferTapKey, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                WCGDiagOnChange([NSString stringWithFormat:@"refer view=%@", NSStringFromClass([refer class])], nil);   // 0.1-2s：只在类变了才记（以前每个引用块一行，133 行刷屏）
            }
            // 引用块及其上层直到消息视图的其它点按，都排在我们后面
            for (UIView *v = refer; v; v = v.superview) {
                for (UIGestureRecognizer *gr in v.gestureRecognizers) {
                    if (gr == mine || ![gr isKindOfClass:[UITapGestureRecognizer class]]) continue;
                    if ([(UITapGestureRecognizer *)gr numberOfTapsRequired] != 1) continue;
                    [gr requireGestureRecognizerToFail:mine];
                }
                if (v == cellView) break;
            }
        }
    }
}

void WCGInstallChatSearchButton(UIViewController *vc) {
    if (!WCGChatSearchButtonEnabled()) return;
    if (![vc respondsToSelector:@selector(onSearchButton:)]) return;
    NSMutableArray *items = [NSMutableArray arrayWithArray:vc.navigationItem.rightBarButtonItems ?: @[]];
    for (UIBarButtonItem *it in items) if (it.tag == kWCGTagChatSearchBtn) return;
    WCGDiagOnChange([NSString stringWithFormat:@"search install items=%lu vc=%@", (unsigned long)items.count, NSStringFromClass([vc class])], nil);   // 0.1-2w：同样内容只记一次
    // 0.0-7：「…」的 tintColor 继承的是系统蓝，不能照抄。直接用动态色：浅色黑、深色白，切模式自动跟。
    UIColor *tint = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor whiteColor] : [UIColor blackColor];
    }];
    // r6：不再用自定义视图（iOS 26 导航栏会把它拉大发糊）。改成和「…」一样的普通图片按钮，尺寸由系统定。
    // 颜色写进符号本身（palette + 原色渲染，动态色浅黑深白），微信的蓝色 tint 改不到它。
    UIImage *glyph = nil; NSString *srcName = nil;
    for (NSString *nm in @[@"icons_outlined_search", @"icons_outlined_search_new", @"icons_filled_search"]) {
        UIImage *im = [UIImage imageNamed:nm];
        if (im && im.size.width > 0 && im.size.width <= 30) { glyph = [im imageWithTintColor:tint renderingMode:UIImageRenderingModeAlwaysOriginal]; srcName = nm; break; }
    }
    if (!glyph) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular scale:UIImageSymbolScaleMedium];
        if (@available(iOS 15.0, *)) cfg = [cfg configurationByApplyingConfiguration:[UIImageSymbolConfiguration configurationWithPaletteColors:@[tint]]];
        glyph = [[UIImage systemImageNamed:@"magnifyingglass" withConfiguration:cfg] imageWithTintColor:tint renderingMode:UIImageRenderingModeAlwaysOriginal];
        srcName = @"sf:magnifyingglass@17";
    }
    WCGDiagOnChange([NSString stringWithFormat:@"search icon src=%@ size=%.1fx%.1f", srcName, glyph.size.width, glyph.size.height], nil);   // 0.1-2w
    UIBarButtonItem *search = [[UIBarButtonItem alloc] initWithImage:glyph style:UIBarButtonItemStylePlain
                                                              target:[WCGFeatureHelper shared] action:@selector(onChatSearchTap:)];
    search.tintColor = tint;
    search.tag = kWCGTagChatSearchBtn;
    gWCGSearchVC = vc;
    [items addObject:search];
    vc.navigationItem.rightBarButtonItems = items;
}
// 备注名下方原群名：扫导航栏标题区，小字那行藏起来
// 0.1-2w 第 1 项：同一批导航栏 UILabel 也是退群监控的人数来源（设备诊断 `subtitle labels=3 [(497) 17] …` 证实读得到「(497)」，
//   而 0.1-2v 单独的 WCGLeaveNoteTitleCount 一行 `leave title` 都没记 = 它的过滤没过）。现在在这里收集完就把 labels 交给
//   WCGLeaveTitleFromLabels（退群监控开着才做事），不看「隐藏原群名」开关；藏字照旧只在开关开着时做。
//   `subtitle labels` 诊断改成同样内容只记一次（以前每次进聊天页 3 次都记，挤诊断环）。
void WCGHideNavSubtitle(UIViewController *vc) {
    BOOL hideOn = WCGHideGroupOrigNameEnabled(), leaveOn = WCGLeaveMonitorEnabled();
    if (!hideOn && !leaveOn) return;
    UIView *bar = vc.navigationController.navigationBar;
    if (!bar) return;
    NSMutableArray *labels = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithObject:bar];
    if (vc.navigationItem.titleView) [stack addObject:vc.navigationItem.titleView];
    WCGDiagOnChange([NSString stringWithFormat:@"subtitle titleView=%@ navTitle=%@",
        vc.navigationItem.titleView ? NSStringFromClass([vc.navigationItem.titleView class]) : @"nil",
        vc.navigationItem.title ?: @"nil"], nil);
    while (stack.count) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if ([v isKindOfClass:[UILabel class]] && [(UILabel *)v text].length) [labels addObject:v];
        [stack addObjectsFromArray:v.subviews];
    }
    {
        NSMutableString *info = [NSMutableString stringWithFormat:@"subtitle labels=%lu", (unsigned long)labels.count];
        for (UILabel *l in labels) [info appendFormat:@" [%@ %.0f]", l.text, l.font.pointSize];
        WCGDiagOnChange(info, nil);
    }
    if (leaveOn) { @try { WCGLeaveTitleFromLabels(vc, labels); } @catch (__unused NSException *e) {} }
    if (!hideOn || labels.count < 2) return;
    CGFloat maxFont = 0;
    for (UILabel *l in labels) maxFont = MAX(maxFont, l.font.pointSize);
    for (UILabel *l in labels) {
        if (l.font.pointSize < maxFont - 1 && ![l.text containsString:@"正在输入"]) l.hidden = YES;
    }
}

// 图片不透明部分的竖直中心，相对图片显示框中心的偏移（pt，向下为正）。结果按图片缓存。
__attribute__((unused)) static CGFloat WCGImageVisualCenterOffset(UIImage *img, CGFloat viewH) {
    if (!img || viewH <= 0) return 0;
    static NSMapTable *cache = nil;
    if (!cache) cache = [NSMapTable weakToStrongObjectsMapTable];
    NSNumber *c = [cache objectForKey:img];
    CGFloat frac = 0;   // 偏移占图片高度的比例
    if (c) frac = c.doubleValue;
    else {
        @try {
            CGImageRef cg = img.CGImage;
            size_t W = cg ? CGImageGetWidth(cg) : 0, H = cg ? CGImageGetHeight(cg) : 0;
            if (W && H && W <= 256 && H <= 256) {
                uint8_t *buf = (uint8_t *)calloc(W * H, 1);
                CGContextRef ctx = CGBitmapContextCreate(buf, W, H, 8, W, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
                if (ctx) {
                    CGContextDrawImage(ctx, CGRectMake(0, 0, W, H), cg);
                    long top = -1, bot = -1;
                    for (size_t yy = 0; yy < H; yy++) {
                        BOOL any = NO;
                        for (size_t xx = 0; xx < W; xx++) if (buf[yy * W + xx] > 40) { any = YES; break; }
                        if (any) { if (top < 0) top = (long)yy; bot = (long)yy; }
                    }
                    CGContextRelease(ctx);
                    // 位图第 0 行就是图片顶行
                    if (top >= 0) frac = (((top + bot + 1) / 2.0) - H / 2.0) / (double)H;
                }
                free(buf);
            }
        } @catch (__unused NSException *e) {}
        [cache setObject:@(frac) forKey:img];
    }
    return frac * viewH;
}

// r7：免打扰铃铛不再对齐，直接隐藏（用户要求）。在整个导航栏里找标题右边 0~44pt、和标题同一行、不超过 32pt 的小图。
static void WCGHideBell(UIView *titleView, UILabel *title) {
    UIView *bar = titleView;
    while (bar && ![bar isKindOfClass:[UINavigationBar class]]) bar = bar.superview;
    if (!bar) bar = titleView.superview ?: titleView;
    CGRect tt = [title convertRect:title.bounds toView:bar];
    CGFloat textMid = CGRectGetMidY(tt);
    NSMutableArray *ls = [NSMutableArray arrayWithArray:titleView.subviews];
    int lg = 0;
    while (ls.count && lg++ < 200) {
        UIView *v = ls.lastObject; [ls removeLastObject];
        [ls addObjectsFromArray:v.subviews];
        if (v.hidden || ![v isKindOfClass:[UILabel class]] || v == title) continue;
        UILabel *l = (UILabel *)v;
        if (!l.text.length || fabs(l.font.pointSize - title.font.pointSize) > 1) continue;
        CGRect lf = [l convertRect:l.bounds toView:bar];
        if (fabs(CGRectGetMidY(lf) - textMid) > 6) continue;
        tt = CGRectUnion(tt, lf);
    }
    NSMutableArray *stack = [NSMutableArray arrayWithArray:bar.subviews];
    int guard = 0;
    while (stack.count && guard++ < 600) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if (v.hidden || v.alpha < 0.01) continue;
        [stack addObjectsFromArray:v.subviews];
        UIImage *img = nil;
        if ([v isKindOfClass:[UIImageView class]]) img = [(UIImageView *)v image];
        else if ([v isKindOfClass:[UIButton class]]) img = [(UIButton *)v currentImage];
        if (!img) continue;
        CGRect f = [v convertRect:v.bounds toView:bar];
        if (f.size.width <= 0 || f.size.width > 32 || f.size.height > 32) continue;
        if (CGRectGetMinX(f) < CGRectGetMaxX(tt) - 6 || CGRectGetMinX(f) > CGRectGetMaxX(tt) + 44) continue;
        if (CGRectGetMaxY(f) < CGRectGetMinY(tt) || CGRectGetMinY(f) > CGRectGetMaxY(tt)) continue;
        v.hidden = YES;
        WCGDiagOnChange([NSString stringWithFormat:@"bell hide %@ frame=%@", NSStringFromClass([v class]), NSStringFromCGRect(f)], nil);   // 0.1-2w
        break;
    }
}
static void WCGCenterTitleAux(UIView *titleView) {
    @try {
        NSMutableArray *labels = [NSMutableArray array];
        NSMutableArray *stack = [NSMutableArray arrayWithArray:titleView.subviews];
        while (stack.count) {
            UIView *v = stack.lastObject; [stack removeLastObject];
            if (v.hidden) continue;
            if ([v isKindOfClass:[UILabel class]] && [(UILabel *)v text].length) [labels addObject:v];
            [stack addObjectsFromArray:v.subviews];
        }
        if (!labels.count) return;
        UILabel *title = nil;
        CGFloat maxFont = 0;
        for (UILabel *l in labels) {
            if ([l.text containsString:@"正在输入"]) continue;
            if (l.font.pointSize > maxFont) { maxFont = l.font.pointSize; title = l; }
        }
        if (!title) return;
        // 主标题在标题栏坐标系里的中线
        // 0.0-6 修：对齐「文字本身」的视觉中线，不是 label 框的中线。
        // 单行 label 文字在框里垂直居中：基线 = 框中线 - lineHeight/2 + ascender；
        // 汉字/数字的视觉中心大约在基线上方 capHeight/2 处。
        UIFont *tf = title.font;
        CGFloat baseline = CGRectGetMidY(title.bounds) - tf.lineHeight / 2.0 + tf.ascender;
        CGFloat glyphMid = baseline - tf.capHeight / 2.0;
        CGPoint tc = [titleView convertPoint:CGPointMake(0, glyphMid) fromView:title];
        CGFloat midY = tc.y;
        for (UILabel *l in labels) {
            if (l == title || l.hidden) continue;
            if (l.font.pointSize > maxFont - 1) continue;         // 和主标题一样大的不动（可能是双行标题）
            CGPoint want = [l.superview convertPoint:CGPointMake(0, midY) fromView:titleView];
            if (fabs(l.center.y - want.y) > 0.5) l.center = CGPointMake(l.center.x, want.y);
        }
        WCGHideBell(titleView, title);
    } @catch (__unused NSException *e) {}
}

%hook MMTitleView
- (void)layoutSubviews {
    %orig;
    // 微信有时在 layoutSubviews 之后才摆铃铛，下一轮 runloop 再对一次；用标记防止反复排队。
    static char kTitleCenterPendingKey;
    @try {   // 0.0-8 A8
    WCGCenterTitleAux(self);
    if (!objc_getAssociatedObject(self, &kTitleCenterPendingKey)) {
        objc_setAssociatedObject(self, &kTitleCenterPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *wself = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIView *sv = wself;
            if (!sv) return;
            WCGCenterTitleAux(sv);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (wself) objc_setAssociatedObject(wself, &kTitleCenterPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            });
        });
    }
    } @catch (__unused NSException *e) {}
    if (!WCGHideGroupOrigNameEnabled()) return;
    @try {
        NSMutableArray *labels = [NSMutableArray array];
        NSMutableArray *stack = [NSMutableArray arrayWithObject:self];
        while (stack.count) {
            UIView *v = stack.lastObject; [stack removeLastObject];
            if ([v isKindOfClass:[UILabel class]]) [labels addObject:v];
            [stack addObjectsFromArray:v.subviews];
        }
        CGFloat maxFont = 0;
        for (UILabel *l in labels) maxFont = MAX(maxFont, l.font.pointSize);
        BOOL hid = NO;
        for (UILabel *l in labels) {
            if (l.font.pointSize < maxFont - 1 && l.text.length &&
                ![l.text containsString:@"正在输入"]) { l.hidden = YES; hid = YES; }
        }
        if (hid) {
            CGFloat cy = self.bounds.size.height / 2;
            NSMutableArray *all = [NSMutableArray array];
            NSMutableArray *st = [NSMutableArray arrayWithArray:self.subviews];
            while (st.count) {
                UIView *v = st.lastObject; [st removeLastObject];
                [all addObject:v];
                [st addObjectsFromArray:v.subviews];
            }
            for (UIView *v in all) {
                if (v.hidden || v == self) continue;
                if (v.bounds.size.height <= 0 || v.bounds.size.height > self.bounds.size.height) continue;
                CGPoint c = [v.superview convertPoint:CGPointMake(0, cy) fromView:self];
                if ([v isKindOfClass:[UILabel class]]) {
                    UILabel *l = (UILabel *)v;
                    CGRect f = l.frame;
                    CGFloat baseline = c.y + l.font.ascender - l.font.lineHeight / 2;
                    f.origin.y = baseline - l.font.ascender + (f.size.height - l.font.lineHeight) / 2;
                    l.frame = f;
                } else {
                    CGPoint ctr = v.center;
                    ctr.y = c.y;
                    v.center = ctr;
                }
            }
        }
    } @catch (__unused NSException *e) {}
}
- (void)setSubTitle:(id)subTitle {
    BOOL hide = NO;   // 0.0-8 A8
    @try {
        WCGDiagLog([NSString stringWithFormat:@"MMTitleView setSubTitle=%@", subTitle ?: @"nil"]);
        hide = WCGHideGroupOrigNameEnabled() && [subTitle isKindOfClass:[NSString class]] &&
            [(NSString *)subTitle length] && ![(NSString *)subTitle containsString:@"正在输入"];
    } @catch (__unused NSException *e) {}
    if (hide) {
        %orig(nil);
        return;
    }
    %orig;
}
%end

// ---------- 0.0-7：移除分割线 ----------
// 只隐藏「纯」UIView / UIImageView：厚度 ≤ 1pt、没有子视图、够长（横线 ≥ 40pt，竖线 ≥ 12pt）。
void WCGHideHairlinesIn(UIView *root, int depth) {
    if (!root || depth < 0) return;
    for (UIView *v in root.subviews) {
        Class c = [v class];
        if ((c == [UIView class] || c == [UIImageView class]) && v.subviews.count == 0 && !v.hidden) {
            CGSize sz = v.bounds.size;
            BOOL hLine = sz.height > 0 && sz.height <= 1.0 && sz.width >= 40;
            BOOL vLine = sz.width > 0 && sz.width <= 1.0 && sz.height >= 12;
            if (c == [UIImageView class] && [(UIImageView *)v image] && !hLine && !vLine) continue;
            if (hLine || vLine) {
                v.hidden = YES;
                static char kHid; objc_setAssociatedObject(v, &kHid, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                continue;
            }
        }
        WCGHideHairlinesIn(v, depth - 1);
    }
}

// ================= 0.1-2x 第 6 项：「我」页顶上头像没变圆（IMG_2974）—— 先一次性看清楚 =================
// `avatar global` 只在别的页面碰到 MMHeadImageView，「我」页没有 → 它的头像不是 MMHeadImageView。这一版只记：
//   UITableView layoutSubviews（全局钩子已在）里，全局头像圆角开着、还没记过、1 秒最多看一次：表格所在 VC 是 tabBarController 最后一个 tab 的根 VC
//   （「我」，只用 UIKit 公开关系判断）→ `me avatar dump vc= …`：表格上面 420pt 里的视图（≤6 层，≤50 个）类名 / 窗口坐标，
//   UIImageView 标 img=宽x高，40–90pt 近方形的标 *cand；不改任何东西（没证实的类 / 位置不动）。
void WCGMeTabDumpTick(UITableView *tv) {
    static BOOL done = NO;
    static CFTimeInterval at = 0;
    if (done || !WCGGlobalAvatarEnabled() || !tv.window) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - at < 1.0) return;
    at = now;
    UIResponder *r = tv;
    while (r && ![r isKindOfClass:[UIViewController class]]) r = r.nextResponder;
    UIViewController *vc = (UIViewController *)r;
    UITabBarController *tab = vc.tabBarController;
    UIViewController *lastTab = tab.viewControllers.lastObject;
    UINavigationController *nav = [lastTab isKindOfClass:[UINavigationController class]] ? (UINavigationController *)lastTab : nil;
    if (!vc || !tab || !(vc == lastTab || (nav && nav.viewControllers.firstObject == vc))) return;
    done = YES;
    UIWindow *w = tv.window;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"me avatar dump vc=%@ tv=%@%@ hdr=%@:", NSStringFromClass([vc class]), NSStringFromClass([tv class]),
                           NSStringFromCGRect([tv convertRect:tv.bounds toView:w]), tv.tableHeaderView ? NSStringFromClass([tv.tableHeaderView class]) : @"-"];
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[vc.view, @0]];
    NSUInteger i = 0; int n = 0, cands = 0;
    while (i < q.count && i < 600 && n < 50 && ms.length < 3000) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        CGRect f = [x convertRect:x.bounds toView:w];
        if (x != vc.view && CGRectGetMinY(f) < 420 && !x.hidden && f.size.width > 1) {
            n++;
            BOOL img = [x isKindOfClass:[UIImageView class]];
            BOOL cand = img && f.size.width >= 40 && f.size.width <= 90 && fabs(f.size.width - f.size.height) <= 6;
            if (cand) cands++;
            [ms appendFormat:@"\n %d %@%@%@%@", d, NSStringFromClass([x class]), NSStringFromCGRect(f),
                img ? [NSString stringWithFormat:@" img=%.0fx%.0f r=%.0f", ((UIImageView *)x).image.size.width, ((UIImageView *)x).image.size.height, x.layer.cornerRadius] : @"", cand ? @" *cand" : @""];
        }
        if (d < 6 && CGRectGetMinY(f) < 420) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    [ms appendFormat:@"\n cands=%d", cands];
    WCGDiagLog(ms);
}
