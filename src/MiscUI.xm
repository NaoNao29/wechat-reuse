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
    static NSMutableDictionary *cache = nil;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSString *cn = NSStringFromClass(c);
    NSNumber *hit = cache[cn];
    if (hit) return hit.boolValue;
    BOOL yes = ([cn containsString:@"ImageMessageCellView"] || [cn containsString:@"VideoMessageCellView"]) && ![cn containsString:@"Emoticon"];
    cache[cn] = @(yes);
    return yes;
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
            if ([NSStringFromClass([x class]) containsString:@"Head"]) continue;   // 头像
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
void WCGMediaCornerApply(UIView *cellView) {
    if (!cellView || !WCGMediaCellClass([cellView class])) return;
    CGFloat r = WCGMediaCornerRadius();
    WCGWeakBox *box = objc_getAssociatedObject(cellView, &kWCGMediaThumbKey);
    UIImageView *thumb = (UIImageView *)box.view;
    if (r <= 0 && !thumb) return;   // 没改过、也不用改
    if (!thumb || ![thumb isDescendantOfView:cellView] || thumb.hidden) {
        UIImageView *found = WCGMediaFindThumb(cellView);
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
        return;
    }
    if (!orig) objc_setAssociatedObject(thumb, &kWCGMediaOrigKey, @[@(thumb.layer.cornerRadius), @(thumb.layer.masksToBounds)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (fabs(thumb.layer.cornerRadius - r) > 0.01) thumb.layer.cornerRadius = r;
    if (!thumb.layer.masksToBounds) thumb.layer.masksToBounds = YES;
    if (thumb.layer.cornerCurve != kCACornerCurveContinuous) thumb.layer.cornerCurve = kCACornerCurveContinuous;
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
__weak UIViewController *gWCGSearchVC = nil;
void WCGApplyCellExtras(UIView *cellView) {
    if (WCGRoundAvatarEnabled()) {
        id head = nil;
        @try { head = [(CommonMessageCellView *)cellView getHeadImageView]; } @catch (__unused NSException *e) {}
        if ([head isKindOfClass:[UIView class]]) {
            UIView *hv = (UIView *)head;
            CGFloat ar = WCGAvatarCornerRadius();   // 0.0-8：读一次
            hv.layer.cornerRadius = ar;
            hv.layer.masksToBounds = YES;
            for (UIView *sub in hv.subviews) {
                sub.layer.cornerRadius = ar;
                sub.layer.masksToBounds = YES;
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
        NSMutableArray *stack = [NSMutableArray arrayWithArray:cellView.subviews];
        int guard = 0;
        while (stack.count && guard++ < 400) {
            UIView *v = stack.firstObject; [stack removeObjectAtIndex:0];
            if (!v.hidden && [NSStringFromClass([v class]) rangeOfString:@"Refer" options:NSCaseInsensitiveSearch].location != NSNotFound) { referView = v; break; }
            [stack addObjectsFromArray:v.subviews];
        }
    }
    // r4：引用块灰底圆角，值跟随「气泡圆角」。灰底可能在引用块本身，也可能是铺满它的子视图（背景图）
    if (referView && WCGQuoteRoundEnabled()) {
        CGFloat qr = WCGBubbleCornerRadius();
        if (referView.bounds.size.height > 0) qr = MIN(qr, referView.bounds.size.height / 2.0);
        referView.layer.cornerRadius = qr;
        referView.layer.cornerCurve = kCACornerCurveContinuous;
        referView.layer.masksToBounds = YES;
        for (UIView *sub in referView.subviews) {
            if (sub.bounds.size.width >= referView.bounds.size.width - 2 && sub.bounds.size.height >= referView.bounds.size.height - 2) {
                sub.layer.cornerRadius = qr;
                sub.layer.cornerCurve = kCACornerCurveContinuous;
                sub.layer.masksToBounds = YES;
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
                WCGDiagLog([NSString stringWithFormat:@"refer view=%@", NSStringFromClass([refer class])]);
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
    WCGDiagLog([NSString stringWithFormat:@"search install items=%lu vc=%@", (unsigned long)items.count, NSStringFromClass([vc class])]);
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
    WCGDiagLog([NSString stringWithFormat:@"search icon src=%@ size=%.1fx%.1f", srcName, glyph.size.width, glyph.size.height]);
    UIBarButtonItem *search = [[UIBarButtonItem alloc] initWithImage:glyph style:UIBarButtonItemStylePlain
                                                              target:[WCGFeatureHelper shared] action:@selector(onChatSearchTap:)];
    search.tintColor = tint;
    search.tag = kWCGTagChatSearchBtn;
    gWCGSearchVC = vc;
    [items addObject:search];
    vc.navigationItem.rightBarButtonItems = items;
}
// 备注名下方原群名：扫导航栏标题区，小字那行藏起来
void WCGHideNavSubtitle(UIViewController *vc) {
    if (!WCGHideGroupOrigNameEnabled()) return;
    UIView *bar = vc.navigationController.navigationBar;
    if (!bar) return;
    NSMutableArray *labels = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithObject:bar];
    if (vc.navigationItem.titleView) [stack addObject:vc.navigationItem.titleView];
    WCGDiagLog([NSString stringWithFormat:@"subtitle titleView=%@ navTitle=%@",
        vc.navigationItem.titleView ? NSStringFromClass([vc.navigationItem.titleView class]) : @"nil",
        vc.navigationItem.title ?: @"nil"]);
    while (stack.count) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if ([v isKindOfClass:[UILabel class]] && [(UILabel *)v text].length) [labels addObject:v];
        [stack addObjectsFromArray:v.subviews];
    }
    {
        NSMutableString *info = [NSMutableString stringWithFormat:@"subtitle labels=%lu", (unsigned long)labels.count];
        for (UILabel *l in labels) [info appendFormat:@" [%@ %.0f]", l.text, l.font.pointSize];
        WCGDiagLog(info);
    }
    if (labels.count < 2) return;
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
        WCGDiagLog([NSString stringWithFormat:@"bell hide %@ frame=%@", NSStringFromClass([v class]), NSStringFromCGRect(f)]);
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
