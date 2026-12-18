// WeChatReuse · SearchRows
// 面板玻璃格子 / 结果行：行内容右移、格子居中、结果列表玻璃行（r24）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static NSString *ReuseSearchGridSig(UIView *cl, NSArray *ref);
static void ReuseRowOffsetInstall(Class cls);

static char kReuseSearchSubNavKey;
// ================= r13：液态玻璃面板（功能格子、子页、顶栏） =================
UIColor *ReuseSearchTileColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.10] : [UIColor colorWithWhite:1 alpha:0.42];
    }];
}
UIColor *ReuseSearchTileBorder(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.14] : [UIColor colorWithWhite:1 alpha:0.65];
    }];
}
static void ReuseSearchTileLook(UIView *t, CGFloat r) {
    t.backgroundColor = ReuseSearchTileColor();
    t.layer.cornerRadius = r;
    t.layer.cornerCurve = kCACornerCurveContinuous;
    t.layer.borderWidth = 0.5;
    t.layer.borderColor = ReuseSearchTileBorder().CGColor;
    t.userInteractionEnabled = NO;
}
UIButton *ReuseSearchGlassButton(NSString *sym, NSInteger tag) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.tag = tag;
    b.frame = CGRectMake(0, 0, 48, 48);   // r15：40 -> 48
    UIVisualEffectView *gv = ReuseMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
    gv.frame = b.bounds;
    gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    gv.layer.cornerRadius = 24;
    gv.layer.cornerCurve = kCACornerCurveContinuous;
    gv.layer.borderWidth = 0.5;
    gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
    gv.clipsToBounds = YES;
    gv.userInteractionEnabled = NO;
    [b addSubview:gv];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
    [b setImage:[UIImage systemImageNamed:sym withConfiguration:cfg] forState:UIControlStateNormal];
    b.tintColor = [UIColor labelColor];
    if (b.imageView) [b bringSubviewToFront:b.imageView];
    return b;
}
UINavigationController *ReuseSearchFindNav(UIViewController *vc) {
    if (!vc) return nil;
    if ([vc isKindOfClass:[UINavigationController class]]) return (UINavigationController *)vc;
    for (UIViewController *ch in vc.childViewControllers) {
        if ([ch isKindOfClass:[UINavigationController class]]) return (UINavigationController *)ch;
        for (UIViewController *g2 in ch.childViewControllers) if ([g2 isKindOfClass:[UINavigationController class]]) return (UINavigationController *)g2;
    }
    return nil;
}
// 当前在面板里显示的功能子页（搜索页自己导航里推进来的那种）
UIViewController *ReuseSearchPushedSub(UIViewController *vc) {
    UINavigationController *nav = ReuseSearchFindNav(vc);
    if (nav && gReuseSearchRootCount > 0 && nav.viewControllers.count > gReuseSearchRootCount) return nav.topViewController;
    return nil;
}
void ReuseSearchTreeDump(UIView *root, NSString *name) {
    if (!root || !ReuseDiagVerbose()) return;   // 0.0-8：详细诊断
    NSMutableString *ms = [NSMutableString stringWithFormat:@"search sub page tree %@:", name];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int n = 0, gd = 0;
    while (st.count && n < 45 && gd++ < 2000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (d < 7) for (UIView *sv in [x.subviews reverseObjectEnumerator]) [st addObject:@[sv, @(d + 1)]];
        if (x.hidden || x.bounds.size.width < 30 || x.bounds.size.height < 20) continue;
        if ([x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UIImageView class]]) continue;
        [ms appendFormat:@" %d:%@(%.0fx%.0f)", d, NSStringFromClass([x class]), x.bounds.size.width, x.bounds.size.height]; n++;
        if (ms.length > 1500) break;
    }
    // r20：每条最多 1500 字
    if (ms.length > 1500) [ms deleteCharactersInRange:NSMakeRange(1500, ms.length - 1500)];
    ReuseDiagLog(ms);
}
// 子页导航栏：底透明，微信自己的返回藏掉（用我们的 ‹），标题和右上角按钮保留
void ReuseSearchSubNavStyle(UIViewController *top) {
    UINavigationItem *it = top.navigationItem;
    if (!it || objc_getAssociatedObject(top, &kReuseSearchSubNavKey)) return;
    objc_setAssociatedObject(top, &kReuseSearchSubNavKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithTransparentBackground];
    it.standardAppearance = ap; it.scrollEdgeAppearance = ap; it.compactAppearance = ap;
    it.hidesBackButton = YES;
    it.leftBarButtonItems = nil;
    UINavigationBar *nb = top.navigationController.navigationBar;
    [nb setBackgroundImage:[UIImage new] forBarMetrics:UIBarMetricsDefault];
    nb.shadowImage = [UIImage new];
    nb.backgroundColor = [UIColor clearColor];
    nb.barTintColor = nil;
}
// r15：格子行（日期圆一行 7 个、图片一行 3 张）：一行里 ≥3 个差不多大的方块/圆，同一高度。
// 这种行不垫玻璃行底（行底比微信的格子窄，左右两个会被切），方块自己处理。
BOOL ReuseIsWhiteish(UIColor *c) { return ReuseWhiteish(c, 0.9, 0.5, NO); }   // 0.0-8：共用函数，阈值不变
static NSArray *ReuseSearchGridCandidates(UIView *cell, CGFloat W) {
    NSMutableArray *sq = [NSMutableArray array];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[cell, @0]];
    int gd = 0;
    while (st.count && gd++ < 160) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.hidden || (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR14)) continue;
        CGSize z = x.bounds.size;
        if (x != cell && ![x isKindOfClass:[UILabel class]] && z.width >= 24 && z.height >= 24 && z.width <= W * 0.4 && fabs(z.width - z.height) <= MAX(6, z.width * 0.15)) { [sq addObject:x]; continue; }
        if (d < 3) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return sq;
}
static NSArray *ReuseSearchGridSquares(UIView *cell, CGFloat W) {
    NSArray *sq = ReuseSearchGridCandidates(cell, W);
    if (sq.count < 3) return nil;
    // 同一尺寸、同一高度的至少 3 个
    NSMutableArray *best = nil;
    for (UIView *a in sq) {
        NSMutableArray *grp = [NSMutableArray array];
        CGRect ra = [a convertRect:a.bounds toView:cell];
        for (UIView *b in sq) {
            CGRect rb = [b convertRect:b.bounds toView:cell];
            if (fabs(rb.size.width - ra.size.width) < 4 && fabs(CGRectGetMidY(rb) - CGRectGetMidY(ra)) < 4) [grp addObject:b];
        }
        if (grp.count > best.count) best = grp;
    }
    return best.count >= 3 ? best : nil;
}
// r16：最后一行只有 1~2 个（图片页最后一张、日期页 29/30）：按这个列表已知的格子尺寸找
static NSArray *ReuseSearchGridSquaresSized(UIView *cell, CGFloat W, CGFloat size) {
    NSMutableArray *out = [NSMutableArray array];
    for (UIView *q in ReuseSearchGridCandidates(cell, W)) if (fabs(q.bounds.size.width - size) < 4) [out addObject:q];
    return out.count ? out : nil;
}
// r16：白色圆形底图（角上透明、靠上的地方是白的）。照片四角不透明，不会误判。
static BOOL ReuseImageLooksWhiteCircle(CGImageRef img) {
    if (!img) return NO;
    size_t w = CGImageGetWidth(img), h = CGImageGetHeight(img);
    if (w < 8 || h < 8) return NO;
    unsigned char px[4] = {0, 0, 0, 0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, 1, 1, 8, 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) return NO;
    BOOL ok = NO;
    // 角（左下 1,1）
    CGContextClearRect(ctx, CGRectMake(0, 0, 1, 1));
    CGContextDrawImage(ctx, CGRectMake(-1, -1, (CGFloat)w, (CGFloat)h), img);
    BOOL cornerClear = px[3] < 30;
    if (cornerClear) {
        px[0] = px[1] = px[2] = px[3] = 0;
        CGContextClearRect(ctx, CGRectMake(0, 0, 1, 1));
        CGContextDrawImage(ctx, CGRectMake(-(CGFloat)w * 0.5, -(CGFloat)h * 0.8, (CGFloat)w, (CGFloat)h), img);
        ok = px[3] > 200 && px[0] > 225 && px[1] > 225 && px[2] > 225;
    }
    CGContextRelease(ctx);
    return ok;
}
static char kReuseGridRefKey, kReuseCircleImgKey, kReuseCircleLogKey;
static void ReuseSearchGlassCircle(UIView *q) {
    CGFloat w = q.bounds.size.width;
    q.backgroundColor = ReuseSearchTileColor();
    q.layer.cornerRadius = w / 2.0;
    q.layer.cornerCurve = kCACornerCurveCircular;
    q.layer.borderWidth = 0.5;
    q.layer.borderColor = ReuseSearchTileBorder().CGColor;
    q.clipsToBounds = YES;
}
// 返回 YES = 这是白色圆底（已换成玻璃圆），不要再当缩略图处理
static BOOL ReuseSearchFixWhiteCircle(UIView *q) {
    CGFloat w = q.bounds.size.width;
    CGImageRef img = NULL; UIView *holder = nil; int kind = 0;
    if ([q isKindOfClass:[UIButton class]]) {
        UIImage *bi = [(UIButton *)q backgroundImageForState:UIControlStateNormal];
        if (bi.CGImage) { img = bi.CGImage; kind = 1; }
    } else if ([q isKindOfClass:[UIImageView class]] && ((UIImageView *)q).image.CGImage) { img = ((UIImageView *)q).image.CGImage; kind = 2; }
    if (!img) for (UIView *sv in q.subviews) {
        if ([sv isKindOfClass:[UIImageView class]] && !sv.hidden && sv.bounds.size.width >= w * 0.85 && ((UIImageView *)sv).image.CGImage) { img = ((UIImageView *)sv).image.CGImage; holder = sv; kind = 3; break; }
    }
    if (!img && q.layer.contents && CFGetTypeID((__bridge CFTypeRef)q.layer.contents) == CGImageGetTypeID()) { img = (__bridge CGImageRef)q.layer.contents; kind = 4; }
    if (!objc_getAssociatedObject(q, &kReuseCircleLogKey)) {
        objc_setAssociatedObject(q, &kReuseCircleLogKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static int nlog = 0;
        if (nlog++ < 4) ReuseDiagLog([NSString stringWithFormat:@"search grid circle cls=%@ w=%.0f r=%.1f kind=%d bg=%@ subs=%lu", NSStringFromClass([q class]), w, q.layer.cornerRadius, kind, q.backgroundColor, (unsigned long)q.subviews.count]);
    }
    if (!img) return NO;
    NSValue *seen = objc_getAssociatedObject(q, &kReuseCircleImgKey);
    BOOL white;
    if (seen && seen.pointerValue == img) white = NO;   // 这张图看过了，不是白圆
    else {
        white = ReuseImageLooksWhiteCircle(img);
        if (!white) objc_setAssociatedObject(q, &kReuseCircleImgKey, [NSValue valueWithPointer:img], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!white) return NO;
    if (kind == 1) [(UIButton *)q setBackgroundImage:nil forState:UIControlStateNormal];
    else if (kind == 2) ((UIImageView *)q).image = nil;
    else if (kind == 3) holder.hidden = YES;
    else if (kind == 4) q.layer.contents = nil;
    ReuseSearchGlassCircle(q);
    return YES;
}
static void ReuseSearchGridRowStyle(UIView *cell, UIView *contentView, NSArray *squares, UIView *root, NSArray *ref) {
    for (UIView *q in squares) {
        CGFloat w = q.bounds.size.width;
        BOOL circle = q.layer.cornerRadius >= w / 2.0 - 2;
        if (ReuseSearchFixWhiteCircle(q)) continue;
        if (circle) {
            // 日期圆：白色的换成浅玻璃，今天的绿色不动
            UIColor *bc = q.backgroundColor ?: (q.layer.backgroundColor ? [UIColor colorWithCGColor:q.layer.backgroundColor] : nil);
            if (ReuseIsWhiteish(bc)) ReuseSearchGlassCircle(q);
        } else if (q.layer.cornerRadius < 9.9) {
            // 缩略图：圆角（时长角标在里面，一起裁）
            q.layer.cornerRadius = 10;
            q.layer.cornerCurve = kCACornerCurveContinuous;
            q.clipsToBounds = YES;
        }
    }
    // r16：整行按「一整行」量出的左右边界映射到卡片内（左右各 10 点）。r15 是绕中心缩放，微信按 440 排的行放进 422 的卡片后整体偏左。
    // 同一个列表的每一行用同一个映射，最后只有 1~2 张的那行也一样对齐。
    if (!contentView || ref.count < 3) return;
    CGFloat cw = contentView.bounds.size.width;
    CGFloat L = [ref[1] doubleValue], R = [ref[2] doubleValue];
    CGAffineTransform t = CGAffineTransformIdentity;
    if (cw > 100 && R - L > 100) {
        // r17：放得下就整行居中（左右至少 10 点），放不下才按比例缩到左右各 10 点
        CGFloat sc = MIN(1.0, (cw - 20) / (R - L));
        CGFloat cx = cw / 2.0;
        CGFloat wantL = MAX(10, (cw - sc * (R - L)) / 2.0);
        CGFloat tx = wantL - cx - sc * (L - cx);
        if (sc < 0.999 || fabs(tx) > 0.5) t = CGAffineTransformMake(sc, 0, 0, sc, tx, 0);
    }
    if (!CGAffineTransformEqualToTransform(contentView.transform, t)) contentView.transform = t;
}
static UIView *ReuseCellContent(UIView *cl) {
    if ([cl isKindOfClass:[UITableViewCell class]]) return ((UITableViewCell *)cl).contentView;
    if ([cl isKindOfClass:[UICollectionViewCell class]]) return ((UICollectionViewCell *)cl).contentView;
    return nil;
}
// r16：一个列表里只要有一行是格子行（≥3 个同尺寸方块/圆），整个列表都不垫行底；记下一整行的左右边界给每行用
static NSArray *ReuseSearchGridRef(UIView *list, NSArray *cells, CGFloat W) {
    NSArray *ref = objc_getAssociatedObject(list, &kReuseGridRefKey);
    for (UIView *cl in cells) {
        UIView *cv = ReuseCellContent(cl);
        if (!cv || cl.bounds.size.height > 200) continue;
        NSArray *sq = ReuseSearchGridSquares(cv, W);
        if (!sq) continue;
        CGFloat L = 9999, R = -9999;
        for (UIView *q in sq) { CGRect r = [q convertRect:q.bounds toView:cv]; L = MIN(L, r.origin.x); R = MAX(R, CGRectGetMaxX(r)); }
        CGFloat size = [(UIView *)sq.firstObject bounds].size.width;
        if (!ref || sq.count > [ref[3] unsignedIntegerValue] || (sq.count == [ref[3] unsignedIntegerValue] && R - L > [ref[2] doubleValue] - [ref[1] doubleValue] + 1)) {
            ref = @[@(size), @(L), @(R), @(sq.count)];
            objc_setAssociatedObject(list, &kReuseGridRefKey, ref, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ReuseDiagLog([NSString stringWithFormat:@"search grid list %@ size=%.0f L=%.1f R=%.1f n=%lu cw=%.0f", NSStringFromClass([list class]), size, L, R, (unsigned long)sq.count, cv.bounds.size.width]);
        }
    }
    return ref;
}

static char kReuseGridSigKey;
static BOOL ReuseSearchGridCell(UIView *cl, NSArray *ref, CGFloat W, UIView *root) {
    UIView *cv = ReuseCellContent(cl);
    if (!cv || !ref || cl.bounds.size.height > 200) return NO;
    // r17：同一个格子行（尺寸、对齐参数、第一张图都没变）只完整处理一次
    NSString *sig = ReuseSearchGridSig(cl, ref);
    if ([objc_getAssociatedObject(cl, &kReuseGridSigKey) isEqualToString:sig]) return YES;
    if ([cl isKindOfClass:[UITableViewCell class]]) {
        UITableViewCell *tc = (UITableViewCell *)cl;
        if (tc.backgroundView.tag == kReuseTagRowGlass) tc.backgroundView = nil;
        if (tc.selectedBackgroundView.tag == kReuseTagRowGlass) tc.selectedBackgroundView = nil;
    } else if ([cl isKindOfClass:[UICollectionViewCell class]]) {
        UICollectionViewCell *cc = (UICollectionViewCell *)cl;
        if (cc.backgroundView.tag == kReuseTagRowGlass) cc.backgroundView = nil;
    }
    cl.backgroundColor = [UIColor clearColor];
    cv.backgroundColor = [UIColor clearColor];
    NSArray *sq = ReuseSearchGridSquares(cv, W) ?: ReuseSearchGridSquaresSized(cv, W, [ref[0] doubleValue]);
    if (sq) ReuseSearchGridRowStyle(cl, cv, sq, root, ref);
    if (sq) objc_setAssociatedObject(cl, &kReuseGridSigKey, sig, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}
// ================= r17：行内容缩进、时间居中、格子居中 =================
// 记住微信自己给的 frame（orig）和我们改成的 frame（set）：当前 frame 还是我们改的 => 按 orig 重算；
// 微信重新布局过（当前 frame 不是我们改的）=> 当前的就是新的 orig。这样逐帧调用也不会越挪越远。
static char kReuseOrigFrameKey, kReuseSetFrameKey;
CGRect ReuseOrigFrame(UIView *v) {
    NSValue *sv = objc_getAssociatedObject(v, &kReuseSetFrameKey);
    NSValue *ov = objc_getAssociatedObject(v, &kReuseOrigFrameKey);
    if (sv && ov && ReuseRectNear(v.frame, sv.CGRectValue)) return ov.CGRectValue;
    if (!sv && ov && ReuseRectNear(v.frame, ov.CGRectValue)) return v.frame;   // 没改过、也没变：不用再写
    objc_setAssociatedObject(v, &kReuseOrigFrameKey, [NSValue valueWithCGRect:v.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(v, &kReuseSetFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return v.frame;
}
void ReuseSetFrameKeep(UIView *v, CGRect f) {
    ReuseSetFrameIfNeeded(v, f);
    objc_setAssociatedObject(v, &kReuseSetFrameKey, [NSValue valueWithCGRect:v.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// r25：ReuseLooksLikeTimeText 删掉（时间标签不再挪）；r27：ReuseSearchRowSignificant 随 stable 诊断一起删掉
// r17：玻璃行里的内容离行胶囊左右边至少 14 点；右侧时间标签竖直对齐行中线
// r25：设备上文字在不同行偏 0 / 1 / 2 倍的 14 点（微信重排时按已经挪过的邻居 frame 算，ReuseOrigFrame 把挪过的当成新原值，复用 / 重排后再挪一次）。
// 改为：不再挪微信的任何子视图、不动内容层；以前挪过的（记着 kReuseSetFrameKey / kReuseOrigFrameKey）当前还是我们写的那个 frame 就换回原 frame，
// 记号全部清掉。内容由微信自己排，我们只有 9440 行玻璃（backgroundView，单元格 bounds 左右各缩 10）。不加位移（shift=0）。
// 返回换回的个数（moved）。
// ================= r26：面板列表行内容右移 14、时间左移 14 并竖直居中（幂等）=================
// 每个子视图记两样：微信自己给的 base（kReuseRowBaseKey）和我们写的 set（kReuseRowSetKey）。
// 当前 frame == set → 微信这次没动它，base 照用；否则当前 frame 就是微信新给的 base。永远写 base + 偏移，不在当前 frame 上加。
// 挂在单元格 / 行内容视图（如 ChatRoomMemMsgListItemView）各自类的 layoutSubviews 之后（运行时，按真实类），%orig 之后立刻算。
// 不动 contentView 的 frame / 宽度。不在面板列表（没有 9440 行玻璃）时把写过的换回 base、记号清掉。
char kReuseRowBaseKey, kReuseRowSetKey, kReuseRowAppliedKey;
static const CGFloat kReuseRowShift = 14;
static NSMutableSet *gReuseRowLayoutHooked = nil;
static NSMutableDictionary *gReuseRowLogCount = nil;
static int gReuseRowLogTotal = 0;
static BOOL ReuseRowLooksLikeTime(NSString *t) {
    if (!t.length || t.length > 12) return NO;
    for (NSString *k in @[@"昨天", @"前天", @"星期", @"周", @"刚刚", @"分钟", @"小时", @"天前", @"年", @"月", @":", @"/", @"-"]) if ([t containsString:k]) return YES;
    return NO;
}
static BOOL ReuseRowSkipView(UIView *x) {
    return x.hidden || x.alpha <= 0.01 || x.bounds.size.width <= 0.5 || x.bounds.size.height <= 0.5 || !CGAffineTransformIsIdentity(x.transform) || (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR26);
}
// base：当前 frame 是我们写的就用记下的 base，否则当前就是 base（*reuse = YES 表示沿用）
static CGRect ReuseRowBaseFrame(UIView *x, BOOL *reuse) {
    NSValue *sv = objc_getAssociatedObject(x, &kReuseRowSetKey), *bv = objc_getAssociatedObject(x, &kReuseRowBaseKey);
    if (sv && bv && ReuseRectNear(x.frame, sv.CGRectValue)) { if (reuse) *reuse = YES; return bv.CGRectValue; }
    if (reuse) *reuse = NO;
    objc_setAssociatedObject(x, &kReuseRowBaseKey, [NSValue valueWithCGRect:x.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(x, &kReuseRowSetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return x.frame;
}
static void ReuseRowSetFrame(UIView *x, CGRect n) {
    if (!ReuseRectNear(x.frame, n)) x.frame = n;
    objc_setAssociatedObject(x, &kReuseRowSetKey, [NSValue valueWithCGRect:x.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static UILabel *ReuseRowTimeLabelIn(UIView *x, int depth) {
    for (UIView *c in x.subviews) {
        if (ReuseRowSkipView(c)) continue;
        if ([c isKindOfClass:[UILabel class]] && ReuseRowLooksLikeTime(((UILabel *)c).text)) return (UILabel *)c;
        if (depth > 0 && ![c isKindOfClass:[UILabel class]]) { UILabel *l = ReuseRowTimeLabelIn(c, depth - 1); if (l) return l; }
    }
    return nil;
}
static UIView *ReuseRowOwnerCell(UIView *v) {
    UIView *x = v;
    for (int i = 0; x && i < 5; i++, x = x.superview) if ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UICollectionViewCell class]]) return x;
    return nil;
}
static BOOL ReuseRowCellHasGlass(UIView *cl) {
    if ([cl isKindOfClass:[UITableViewCell class]]) return ((UITableViewCell *)cl).backgroundView.tag == kReuseTagRowGlass;
    if ([cl isKindOfClass:[UICollectionViewCell class]]) return ((UICollectionViewCell *)cl).backgroundView.tag == kReuseTagRowGlass;
    return NO;
}
// 行内容的排版容器：内容层；只有一个整宽子视图（不是文字 / 图片）时往里走，最多 2 层
static UIView *ReuseRowBaseView(UIView *cl) {
    UIView *base = ReuseCellContent(cl);
    for (int lv = 0; base && lv < 2; lv++) {
        UIView *only = nil; NSUInteger n = 0;
        for (UIView *x in base.subviews) if (!ReuseRowSkipView(x)) { n++; only = x; }
        if (n == 1 && only.subviews.count && only.bounds.size.width >= base.bounds.size.width * 0.9 && ![only isKindOfClass:[UILabel class]] && ![only isKindOfClass:[UIImageView class]]) base = only;
        else break;
    }
    return base;
}
// 写过的换回 base，记号清掉（行不在面板列表了 / 行玻璃被拿掉）
NSUInteger ReuseRowOffsetRestore(UIView *root) {
    if (!root) return 0;
    NSUInteger n = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        NSValue *sv = objc_getAssociatedObject(x, &kReuseRowSetKey), *bv = objc_getAssociatedObject(x, &kReuseRowBaseKey);
        if (sv || bv) {
            if (sv && bv && ReuseRectNear(x.frame, sv.CGRectValue)) { x.frame = bv.CGRectValue; n++; }
            objc_setAssociatedObject(x, &kReuseRowSetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(x, &kReuseRowBaseKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (d < 5) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
    }
    objc_setAssociatedObject(root, &kReuseRowAppliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return n;
}
// base 容器里每个直接子视图：时间（右半边、≤40% 宽的时间文字，或只装着时间文字的右侧小容器）x − 14、竖直对齐行中线；其他 x + 14
static void ReuseRowOffsetApplyBase(UIView *cl, UIView *base) {
    if (!cl || !base || base.bounds.size.width < 120 || base.bounds.size.height < 24) return;
    CGFloat w = base.bounds.size.width;
    CGFloat midY = [cl convertPoint:CGPointMake(0, CGRectGetMidY(cl.bounds)) toView:base].y;
    CGRect capR = [cl convertRect:CGRectInset(cl.bounds, 10, 3) toView:base];
    NSMutableArray *subs = [NSMutableArray array], *bases = [NSMutableArray array], *kinds = [NSMutableArray array];
    NSUInteger reuseN = 0;
    CGFloat timeMinX = 9999;
    for (UIView *x in base.subviews) {
        if (ReuseRowSkipView(x)) continue;
        BOOL ru = NO;
        CGRect b = ReuseRowBaseFrame(x, &ru);
        if (b.size.width >= w - 2 && b.origin.x <= 1) continue;   // 整行宽的底 / 线不是内容
        if (ru) reuseN++;
        int kind = 0;   // 0 内容 1 时间文字 2 时间小容器 3 右侧其他
        BOOL right = b.origin.x >= w * 0.5 && b.size.width <= w * 0.4;
        if (right && [x isKindOfClass:[UILabel class]] && ReuseRowLooksLikeTime(((UILabel *)x).text)) kind = 1;
        else if (right && ![x isKindOfClass:[UILabel class]] && ![x isKindOfClass:[UIControl class]] && ReuseRowTimeLabelIn(x, 1)) kind = 2;
        if (!kind && b.origin.x >= w * 0.5 && b.size.width <= w * 0.45) kind = 3;   // 右侧别的小东西（链接缩略图等）：也往里收 14，不贴行玻璃右边
        if (kind == 1 || kind == 2) timeMinX = MIN(timeMinX, b.origin.x - kReuseRowShift);
        [subs addObject:x]; [bases addObject:[NSValue valueWithCGRect:b]]; [kinds addObject:@(kind)];
    }
    if (!subs.count) return;
    CGRect firstBase = CGRectNull, firstSet = CGRectNull;
    for (NSUInteger i = 0; i < subs.count; i++) {
        UIView *x = subs[i];
        CGRect b = [bases[i] CGRectValue], n = b;
        int kind = [kinds[i] intValue];
        if (kind == 3) {
            n.origin.x = b.origin.x - kReuseRowShift;
        } else if (kind) {
            n.origin.x = b.origin.x - kReuseRowShift;
            n.origin.y = round((midY - b.size.height / 2.0) * 2) / 2.0;
        } else {
            n.origin.x = b.origin.x + kReuseRowShift;
            if ([x isKindOfClass:[UILabel class]]) {
                CGFloat lim = CGRectGetMaxX(capR) - kReuseRowShift;
                if (timeMinX < 9999 && CGRectGetMaxX(b) <= timeMinX + kReuseRowShift + 1) lim = MIN(lim, timeMinX - 6);
                if (CGRectGetMaxX(n) > lim) n.size.width = MAX(8, lim - n.origin.x);
            } else {
                // 内容里的容器：它里面的时间文字净左移 14（容器本身右移了 14，所以局部 −28），竖直对齐行中线
                UILabel *tl = (CGRectGetMaxX(b) > w * 0.6) ? ReuseRowTimeLabelIn(x, 1) : nil;
                if (tl && tl.superview == x) {
                    CGRect tb = ReuseRowBaseFrame(tl, NULL), tn = tb;
                    CGRect tInBase = CGRectOffset(tb, b.origin.x, b.origin.y);
                    if (tInBase.origin.x >= w * 0.5) {
                        tn.origin.x = tb.origin.x - 2 * kReuseRowShift;
                        tn.origin.y = round((midY - n.origin.y - tb.size.height / 2.0) * 2) / 2.0;
                        ReuseRowSetFrame(tl, tn);
                    }
                }
            }
        }
        ReuseRowSetFrame(x, n);
        if (CGRectIsNull(firstBase)) { firstBase = b; firstSet = n; }
    }
    objc_setAssociatedObject(cl, &kReuseRowAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // 诊断（节流）：每种 base 类最多 3 条，总共最多 30 条
    if (gReuseRowLogTotal < 6) {   // r27：共 6 条
        NSString *cn = NSStringFromClass(object_getClass(base));
        if (!gReuseRowLogCount) gReuseRowLogCount = [NSMutableDictionary dictionary];
        int c = [gReuseRowLogCount[cn] intValue];
        if (c < 3) {
            gReuseRowLogCount[cn] = @(c + 1);
            gReuseRowLogTotal++;
            ReuseDiagLog([NSString stringWithFormat:@"search row inset applied cls=%@ cell=%@ base=%@ set=%@ reuse=%lu/%lu time=%d midY=%.1f", cn, NSStringFromClass(object_getClass(cl)),
                NSStringFromCGRect(firstBase), NSStringFromCGRect(firstSet), (unsigned long)reuseN, (unsigned long)subs.count, timeMinX < 9999 ? 1 : 0, midY]);
        }
    }
}

// layoutSubviews 之后：v 是单元格或行内容视图
static void ReuseRowOffsetAfterLayout(UIView *v) {
    if (!ReuseSearchAnyPanelUp() && !objc_getAssociatedObject(v, &kReuseRowAppliedKey)) return;
    UIView *cl = ReuseRowOwnerCell(v);
    if (!cl) return;
    BOOL on = ReuseSearchPanelEnabled() && cl.window && ReuseRowCellHasGlass(cl);
    if (!on) {
        if (objc_getAssociatedObject(cl, &kReuseRowAppliedKey)) ReuseRowOffsetRestore(cl);
        return;
    }
    UIView *base = (v == cl) ? ReuseRowBaseView(cl) : v;
    if (v != cl) {   // 行内容视图自己布局：只在它就是这一行的 base 时排
        if (ReuseRowBaseView(cl) != v) return;
    }
    @try { ReuseRowOffsetApplyBase(cl, base); } @catch (__unused NSException *e) {}
}
static BOOL ReuseRowClassIsSystem(Class cls) {
    NSString *n = NSStringFromClass(cls);
    return [n hasPrefix:@"UI"] || [n hasPrefix:@"_UI"] || [n hasPrefix:@"NSKVONotifying_"];
}
static void ReuseRowOffsetInstall(Class cls) {
    while (cls && [NSStringFromClass(cls) hasPrefix:@"NSKVONotifying_"]) cls = class_getSuperclass(cls);
    if (!cls || ReuseRowClassIsSystem(cls)) return;
    // r27：不给通用基类 / 控件 / 输入栏相关的类加 layoutSubviews 补丁：输入栏（MMInputToolView）或输入框的父类（如 MMUIView）、
    // UIControl 子类（MMUIButton 等「+」按钮类）、类名含 InputTool / GrowTextView / Button 的。只给单元格类和行内容专用类加。
    {
        Class itc = NSClassFromString(@"MMInputToolView"), gtc = NSClassFromString(@"MMGrowTextView");
        NSString *cn0 = NSStringFromClass(cls);
        BOOL bad = (itc && [itc isSubclassOfClass:cls]) || (gtc && [gtc isSubclassOfClass:cls]) || [cls isSubclassOfClass:[UIControl class]] ||
                   [cn0 containsString:@"InputTool"] || [cn0 containsString:@"GrowTextView"] || [cn0 containsString:@"Button"];
        if (bad) {
            static int nSkip = 0;
            if (nSkip < 4) { nSkip++; ReuseDiagLog([NSString stringWithFormat:@"search row layout hook skip cls=%@ (base/control)", cn0]); }
            return;
        }
    }
    NSString *ck = NSStringFromClass(cls);
    if (!gReuseRowLayoutHooked) gReuseRowLayoutHooked = [NSMutableSet set];
    if ([gReuseRowLayoutHooked containsObject:ck]) return;
    [gReuseRowLayoutHooked addObject:ck];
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
        ReuseRowOffsetAfterLayout(me);
    });
    if (class_addMethod(cls, sel, nimp, types)) orig = superImp;
    else orig = method_setImplementation(class_getInstanceMethod(cls, sel), nimp);
    ReuseDiagLog([NSString stringWithFormat:@"search row layout hook cls=%@", ck]);
}
// 面板列表行（已垫 9440）：装好单元格类、行内容类的 layoutSubviews 钩子，并立刻排一次
static void ReuseRowOffsetEnsure(UIView *cl) {
    if (!cl || !ReuseRowCellHasGlass(cl)) return;
    ReuseRowOffsetInstall(object_getClass(cl));
    UIView *base = ReuseRowBaseView(cl);
    if (base && base != ReuseCellContent(cl)) ReuseRowOffsetInstall(object_getClass(base));
    ReuseRowOffsetAfterLayout(cl);
}
static void ReuseSearchRowInset(UIView *cl) {
    @try { ReuseRowOffsetEnsure(cl); } @catch (__unused NSException *e) {}   // r26：base + 偏移（14）
    // r27：r25 的 `search result cell layout stable shift=0` 诊断删掉（r26 起有偏移，这行说的不对）
}
// r17：集合视图格子（图片与视频…）：按真实格子跨度用 contentInset 居中，左右至少 10 点；只在真变了时写
static void ReuseSearchGridCenter(UICollectionView *cv, NSArray *small, UIView *root) {
    if (small.count < 3 || cv.bounds.size.width < 120) return;
    if ([cv.collectionViewLayout isKindOfClass:[UICollectionViewFlowLayout class]] && ((UICollectionViewFlowLayout *)cv.collectionViewLayout).scrollDirection == UICollectionViewScrollDirectionHorizontal) return;
    if (cv.contentSize.width > cv.bounds.size.width + 1) return;   // 横向滚动的（胶囊条）不动
    CGFloat minX = 9999, maxX = -9999;
    for (UICollectionViewCell *c in small) { minX = MIN(minX, c.frame.origin.x); maxX = MAX(maxX, CGRectGetMaxX(c.frame)); }
    if (maxX - minX < 60) return;
    UIEdgeInsets ins = cv.contentInset;
    CGFloat adjL = cv.adjustedContentInset.left;
    CGFloat bw = cv.bounds.size.width;
    // r18：按「集合视图和卡片可见区域的交集」量左右留边（不是 cv.bounds，集合视图可能比卡片宽）
    CGRect vr = cv.bounds;
    if (root) {
        CGRect rr = CGRectIntersection(cv.bounds, [root convertRect:root.bounds toView:cv]);
        if (!CGRectIsNull(rr) && rr.size.width >= 100) vr = rr;
    }
    CGFloat visL = minX - vr.origin.x, visR = CGRectGetMaxX(vr) - maxX;
    CGFloat delta = (visR - visL) / 2.0;
    UIEdgeInsets want = ins;
    want.left += delta; want.right -= delta;
    CGFloat m = (visL + visR) / 2.0;
    if (m < 10) { want.left += 10 - m; want.right += 10 - m; }   // 只会加宽留边，不会来回跳
    if (fabs(want.left - ins.left) < 0.5 && fabs(want.right - ins.right) < 0.5) return;
    BOOL atLeft = fabs(cv.contentOffset.x + adjL) < 1;
    cv.contentInset = want;
    if (atLeft) cv.contentOffset = CGPointMake(-cv.adjustedContentInset.left, cv.contentOffset.y);
    static int nlog = 0;
    if (nlog++ < 6) ReuseDiagLog([NSString stringWithFormat:@"search grid center %@ span=%.0f..%.0f bw=%.0f inset %.1f/%.1f -> %.1f/%.1f", NSStringFromClass([cv class]), minX, maxX, bw, ins.left, ins.right, want.left, want.right]);
}
// r18：「图片与视频」不是集合视图：MMTableView -> MMTableViewCell(424) -> 内容层(441，比行还宽) -> IntelligenGridImageView(424) -> 缩略图。
// 量出缩略图的左右跨度，按卡片里看得见的宽度把整块格子平移到左右留边一样（至少 10 点）；内容层比行宽时收回行宽；缩略图 10 点圆角。
// 只在变了时写，每行记签名（行复用后重新算）。返回 YES = 是这种格子行，已处理。
static char kReuseGridRowSigKey;
static UIView *ReuseSearchFindGridImageView(UIView *cv) {
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[cv, @0]];
    int gd = 0;
    UIView *fallback = nil;
    while (st.count && gd++ < 80) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != cv && [NSStringFromClass([x class]) containsString:@"GridImageView"]) return x;
        if (x != cv && !fallback && x.subviews.count >= 2 && x.bounds.size.width >= cv.bounds.size.width * 0.6) {
            // 兜底：一个子视图里有 ≥2 个同尺寸的图片方块
            NSUInteger same = 0; CGSize z0 = CGSizeZero;
            for (UIView *t in x.subviews) {
                BOOL img = [t isKindOfClass:[UIImageView class]] || [t isKindOfClass:[UIButton class]] || t.layer.contents != nil || t.subviews.count;
                CGSize z = t.bounds.size;
                if (!img || t.hidden || z.width < 60 || fabs(z.width - z.height) > MAX(6, z.width * 0.15)) continue;
                if (!same) { z0 = z; same = 1; } else if (fabs(z.width - z0.width) < 2) same++;
            }
            if (same >= 2) fallback = x;
        }
        if (d < 2) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return fallback;
}
// r20：设备诊断 r19：原生缩略图跨度 2..422（格子 424 宽）、每行 delta=+6 不缩放 -> 整块右移、第三列被裁。
// 改为：不再单独平移、不写 frame。整行（≥3 张）跨度 fullW 缩放进可见宽度，左右各留 10 点：s = (visW − 20) / fullW（最多 1），
// 用 CGAffineTransform 加在 IntelligenGridImageView 上（绕中心缩放 + 平移，让跨度在可见范围居中）；不满一行的最后一行用同一个 s 和同一个左边。
// 触摸照常（hitTest 走变换）。r19 写过的 frame 先恢复成记下的原 frame。只在变换变了时写。
static char kReuseGridFitKey, kReuseGridLogKey, kReuseGridBoundsKey;
static int ReuseSearchGridLogTake(id holder, int idx) {
    // 每次打开（每个列表/根视图一份）各诊断最多 3 条：idx 0 = row center，1 = fit
    if (!holder) return 0;
    NSMutableArray *a = objc_getAssociatedObject(holder, &kReuseGridLogKey);
    if (!a) { a = [NSMutableArray arrayWithObjects:@0, @0, nil]; objc_setAssociatedObject(holder, &kReuseGridLogKey, a, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    int n = [a[idx] intValue];
    if (n >= 3) return 0;
    a[idx] = @(n + 1);
    return 1;
}
static BOOL ReuseSearchGridViewRow(UITableViewCell *cl, UIView *root) {
    UIView *cv = cl.contentView;
    if (!cv || !root || cl.bounds.size.height > 400 || cl.bounds.size.height < 24) return NO;
    UIView *gv = ReuseSearchFindGridImageView(cv);
    if (!gv || !gv.superview) return NO;
    NSMutableArray *tiles = [NSMutableArray array];
    for (UIView *t in gv.subviews) {
        CGSize z = t.bounds.size;
        if (t.hidden || t.alpha < 0.01 || z.width < 24 || z.width > gv.bounds.size.width * 0.5 || fabs(z.width - z.height) > MAX(6, z.width * 0.15)) continue;
        [tiles addObject:t];
    }
    if (!tiles.count) return NO;
    // 内容层的变换（r17 加过）撤掉
    if (!CGAffineTransformIsIdentity(cv.transform)) cv.transform = CGAffineTransformIdentity;
    // 微信在有变换时重设 frame 会把 bounds 放大（frame = 变换后的外框）：记下没变换时的 bounds 尺寸，变了就先撤变换、恢复 bounds 尺寸（不写 frame）
    NSValue *nb = objc_getAssociatedObject(gv, &kReuseGridBoundsKey);
    if (CGAffineTransformIsIdentity(gv.transform)) {
        if (!nb || !CGSizeEqualToSize(nb.CGSizeValue, gv.bounds.size)) objc_setAssociatedObject(gv, &kReuseGridBoundsKey, [NSValue valueWithCGSize:gv.bounds.size], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (nb && (fabs(nb.CGSizeValue.width - gv.bounds.size.width) > 0.5 || fabs(nb.CGSizeValue.height - gv.bounds.size.height) > 0.5)) {
        gv.transform = CGAffineTransformIdentity;
        CGRect bb = gv.bounds; bb.size = nb.CGSizeValue; gv.bounds = bb;
    }
    // 卡片可见范围（根视图坐标）：根视图和卡片内容层（tag 9456）的交集
    CGRect vis = root.bounds;
    for (UIView *x = root; x; x = x.superview) {
        if (x.tag == kReuseTagCardContent) { CGRect k = CGRectIntersection(root.bounds, [x convertRect:x.bounds toView:root]); if (!CGRectIsNull(k) && k.size.width >= 100) vis = k; break; }
    }
    UITableView *tv = nil;
    for (UIView *x = cl.superview; x && !tv; x = x.superview) if ([x isKindOfClass:[UITableView class]]) tv = (UITableView *)x;
    id logHolder = tv ?: (id)root;
    // 原生跨度（格子视图自己的坐标，不受它的变换影响）
    CGFloat L0 = 9999, R0 = -9999;
    for (UIView *t in tiles) { L0 = MIN(L0, t.frame.origin.x); R0 = MAX(R0, CGRectGetMaxX(t.frame)); }
    CGFloat gw = gv.bounds.size.width;
    CGFloat fullW;
    NSNumber *stored = tv ? objc_getAssociatedObject(tv, &kReuseGridFitKey) : nil;
    if (tiles.count >= 3) {
        fullW = R0 - L0;
        if (tv && (!stored || fabs(stored.doubleValue - fullW) > 0.5)) objc_setAssociatedObject(tv, &kReuseGridFitKey, @(fullW), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (stored) {
        fullW = stored.doubleValue;          // 最后一行：用整行的跨度
    } else {
        fullW = gw - 2 * L0;                 // 还没见过整行：按原生左右对称估
    }
    if (fullW < 40) return YES;
    NSString *sig = [NSString stringWithFormat:@"%.0fx%.0f|%@|%@|%@|%lu|%.1f|%.1f|%.1f|%.1f|%p", cl.bounds.size.width, cl.bounds.size.height, NSStringFromCGRect(cv.frame),
                     NSStringFromCGRect(gv.frame), NSStringFromCGAffineTransform(gv.transform), (unsigned long)tiles.count, vis.origin.x, vis.size.width, fullW, L0,
                     (__bridge const void *)[(UIView *)tiles.firstObject layer].contents];
    if ([objc_getAssociatedObject(cl, &kReuseGridRowSigKey) isEqualToString:sig]) return YES;
    // 行底不垫玻璃
    if (cl.backgroundView.tag == kReuseTagRowGlass) cl.backgroundView = nil;
    if (cl.selectedBackgroundView.tag == kReuseTagRowGlass) cl.selectedBackgroundView = nil;
    cl.backgroundColor = [UIColor clearColor];
    cv.backgroundColor = [UIColor clearColor];
    for (UIView *t in tiles) if (t.layer.cornerRadius < 9.9) { t.layer.cornerRadius = 10; t.layer.cornerCurve = kCACornerCurveContinuous; t.clipsToBounds = YES; }
    CGFloat sc = (vis.size.width - 20) / fullW;
    if (sc > 1) sc = 1;
    if (sc < 0.5) sc = 0.5;
    // 目标左边（根视图坐标）：整行跨度缩放后在可见范围居中；最后一行同一个左边
    CGFloat targetL = CGRectGetMidX(vis) - sc * fullW / 2.0;
    // 格子视图中心（不含变换）在根视图里的位置；变换绕中心：x = c + s·(p − midX) + tx
    CGPoint c = [gv.superview convertPoint:gv.center toView:root];
    CGFloat tx = targetL - c.x - sc * (L0 - CGRectGetMidX(gv.bounds));
    if (fabs(tx) < 0.25) tx = 0;
    CGAffineTransform want = CGAffineTransformMake(sc, 0, 0, sc, tx, 0);
    CGAffineTransform cur = gv.transform;
    BOOL changed = fabs(cur.a - want.a) > 0.001 || fabs(cur.d - want.d) > 0.001 || fabs(cur.b) > 0.001 || fabs(cur.c) > 0.001 || fabs(cur.tx - want.tx) > 0.25 || fabs(cur.ty) > 0.25;
    if (changed) gv.transform = want;
    objc_setAssociatedObject(cl, &kReuseGridRowSigKey, [NSString stringWithFormat:@"%.0fx%.0f|%@|%@|%@|%lu|%.1f|%.1f|%.1f|%.1f|%p", cl.bounds.size.width, cl.bounds.size.height, NSStringFromCGRect(cv.frame),
                     NSStringFromCGRect(gv.frame), NSStringFromCGAffineTransform(gv.transform), (unsigned long)tiles.count, vis.origin.x, vis.size.width, fullW, L0,
                     (__bridge const void *)[(UIView *)tiles.firstObject layer].contents], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (ReuseSearchGridLogTake(logHolder, 0))
        ReuseDiagLog([NSString stringWithFormat:@"search grid row center span=%.1f..%.1f n=%lu vis=%.0f..%.0f cv=%@ gv=%@ fullW=%.1f", L0, R0, (unsigned long)tiles.count, vis.origin.x, CGRectGetMaxX(vis), NSStringFromCGRect(cv.frame), NSStringFromCGRect(gv.frame), fullW]);
    if (changed && ReuseSearchGridLogTake(logHolder, 1))
        ReuseDiagLog([NSString stringWithFormat:@"search grid fit s=%.3f tx=%.1f span=%@", sc, tx, [NSString stringWithFormat:@"%.1f..%.1f n=%lu L=%.1f vis=%.0f..%.0f", L0, R0, (unsigned long)tiles.count, targetL, vis.origin.x, CGRectGetMaxX(vis)]]);
    return YES;
}
// r17：每个格子行只完整处理一次（记签名：尺寸 + 列表对齐参数 + 第一张图），之后跳过
// 格子列表里的一行：去行底、方块处理、按 ref 对齐。返回 YES = 已处理
static NSString *ReuseSearchGridSig(UIView *cl, NSArray *ref) {
    UIView *cv = ReuseCellContent(cl);
    NSMutableString *ms = [NSMutableString stringWithFormat:@"%.0fx%.0f|%.1f|%.1f|%lu", cl.bounds.size.width, cl.bounds.size.height, [ref[1] doubleValue], [ref[2] doubleValue], (unsigned long)cv.subviews.count];
    NSMutableArray *st = [NSMutableArray array];
    if (cv) [st addObject:@[cv, @0]];
    int gd = 0, ni = 0, nt = 0;
    while (st.count && gd++ < 60) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (ni < 3) {
            UIImage *im = nil;
            if ([x isKindOfClass:[UIImageView class]]) im = ((UIImageView *)x).image;
            else if ([x isKindOfClass:[UIButton class]]) im = [(UIButton *)x backgroundImageForState:UIControlStateNormal] ?: [(UIButton *)x imageForState:UIControlStateNormal];
            if (im) { [ms appendFormat:@"|%p", (__bridge const void *)im]; ni++; }
        }
        if (nt < 3) {
            NSString *t = [x isKindOfClass:[UILabel class]] ? ((UILabel *)x).text : ([x isKindOfClass:[UIButton class]] ? [(UIButton *)x titleForState:UIControlStateNormal] : nil);
            if (t.length) { [ms appendFormat:@"|%@", t]; nt++; }
        }
        if (d < 3) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return ms;
}
// r24：表格的一行（原来写在 ReuseSearchSheetRows 循环里）：格子行 / 大格 / 已垫过 → 返回 0；这次新垫上行玻璃 → 返回 1
static int ReuseSearchRowsTableCell(UITableViewCell *cl, NSArray *ref, CGFloat W, UIView *root) {
    if (!cl || cl.bounds.size.height < 1 || cl.bounds.size.width < 1) return 0;
    if (ReuseSearchGridViewRow(cl, root)) return 0;   // r18：图片与视频（IntelligenGridImageView）
    // r16：格子列表整表不垫行底（2 个圆的 29/30 行、只有 1 张的最后一行都算）
    if (ReuseSearchGridCell(cl, ref, W, root)) return 0;
    if (cl.bounds.size.height > 160) {   // 整块的大格（主面板功能区）
        if (cl.backgroundView.tag == kReuseTagRowGlass) cl.backgroundView = nil;
        if (cl.selectedBackgroundView.tag == kReuseTagRowGlass) cl.selectedBackgroundView = nil;
        cl.backgroundColor = [UIColor clearColor];
        cl.contentView.backgroundColor = [UIColor clearColor];
        return 0;
    }
    if (cl.backgroundView.tag == kReuseTagRowGlass) { ReuseSearchRowInset(cl); return 0; }   // r17：已经垫过行底：只保持内容缩进
    UIView *bv = [[UIView alloc] initWithFrame:cl.bounds];
    bv.tag = kReuseTagRowGlass;
    bv.backgroundColor = [UIColor clearColor];
    UIView *t = [[UIView alloc] initWithFrame:CGRectInset(bv.bounds, 10, 3)];
    t.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    ReuseSearchTileLook(t, 14);
    [bv addSubview:t];
    cl.backgroundView = bv;
    cl.backgroundColor = [UIColor clearColor];
    cl.contentView.backgroundColor = [UIColor clearColor];
    UIView *sel = [[UIView alloc] initWithFrame:cl.bounds];
    UIView *st2 = [[UIView alloc] initWithFrame:CGRectInset(sel.bounds, 10, 3)];
    st2.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    st2.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.18];
    st2.layer.cornerRadius = 14; st2.layer.cornerCurve = kCACornerCurveContinuous;
    [sel addSubview:st2];
    sel.tag = kReuseTagRowGlass;
    cl.selectedBackgroundView = sel;
    ReuseSearchRowInset(cl);
    return 1;
}
// 列表行 -> 带间距的玻璃圆角块；小格子（缩略图）-> 圆角
void ReuseSearchSheetRows(UIView *root) {
    if (!root) return;
    int lateFixed = 0;   // r24：主面板这一遍（兜底）还新垫了几行
    CGFloat W = root.bounds.size.width;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
    int guard = 0;
    while (stack.count && guard++ < 1500) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if (v.hidden || (v.tag >= kReuseTagSkipLo && v.tag <= kReuseTagSkipHiR13)) continue;
        if ([v isKindOfClass:[UITableView class]]) {
            UITableView *tv = (UITableView *)v;
            if (tv.separatorStyle != UITableViewCellSeparatorStyleNone) tv.separatorStyle = UITableViewCellSeparatorStyleNone;
            NSArray *ref = ReuseSearchGridRef(tv, tv.visibleCells, W);
            for (UITableViewCell *cl in tv.visibleCells) lateFixed += ReuseSearchRowsTableCell(cl, ref, W, root);   // r24：单元格处理挪进函数（显示时同步做也用它）
        } else if ([v isKindOfClass:[UICollectionView class]]) {
            UICollectionView *cv = (UICollectionView *)v;
            NSMutableArray *wide = [NSMutableArray array];
            for (UICollectionViewCell *cl in cv.visibleCells) if (cl.bounds.size.width >= W * 0.8) [wide addObject:cl];
            NSArray *ref = ReuseSearchGridRef(cv, wide, W);
            NSMutableArray *small = [NSMutableArray array];
            for (UICollectionViewCell *cl in cv.visibleCells) {
                CGFloat w = cl.bounds.size.width;
                if (w < W * 0.5) {
                    [small addObject:cl];
                    // r17：缩略图 10 点圆角（原 8 点）
                    if (cl.contentView.layer.cornerRadius < 9.9) { cl.contentView.layer.cornerRadius = 10; cl.contentView.layer.cornerCurve = kCACornerCurveContinuous; cl.contentView.clipsToBounds = YES; }
                } else if (w >= W * 0.8) {
                    if (ReuseSearchGridCell(cl, ref, W, root)) continue;
                    if (cl.bounds.size.height > 160) {
                        if (cl.backgroundView.tag == kReuseTagRowGlass) cl.backgroundView = nil;
                        cl.backgroundColor = [UIColor clearColor];
                        cl.contentView.backgroundColor = [UIColor clearColor];
                        continue;
                    }
                    if (cl.backgroundView.tag == kReuseTagRowGlass) { ReuseSearchRowInset(cl); continue; }
                    UIView *bv = [[UIView alloc] initWithFrame:cl.bounds];
                    bv.tag = kReuseTagRowGlass;
                    UIView *t = [[UIView alloc] initWithFrame:CGRectInset(bv.bounds, 10, 3)];
                    t.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                    ReuseSearchTileLook(t, 14);
                    [bv addSubview:t];
                    cl.backgroundView = bv;
                    cl.backgroundColor = [UIColor clearColor];
                    cl.contentView.backgroundColor = [UIColor clearColor];
                    ReuseSearchRowInset(cl);
                }
            }
            ReuseSearchGridCenter(cv, small, root);
        } else if (v != root && v.bounds.size.height > 0 && v.bounds.size.height <= 1.01 && v.bounds.size.width >= W * 0.5 && ![v isKindOfClass:[UILabel class]]) {
            v.hidden = YES;   // r15：整行细线（星期标题下、分组之间）
            continue;
        }
        [stack addObjectsFromArray:v.subviews];
    }
    // r24：主面板的兜底遍历还要新垫的行数（显示时同步那条路漏掉的）
    if (lateFixed > 0 && gReuseSearchSheetVC.isViewLoaded && root == gReuseSearchSheetVC.view) {
        static int nLate = 0;
        if (nLate < 40) { nLate++; ReuseDiagLog([NSString stringWithFormat:@"search result late restyle n=%d", lateFixed]); }
    }
}
// 功能格子：微信原来的每一项保留（点击还是微信自己的），后面垫玻璃块、加图标、去掉竖线
static NSString *ReuseSearchGridSymbol(NSString *t) {
    static NSDictionary *m;
    static dispatch_once_t o;
    dispatch_once(&o, ^{
        m = @{ @"群成员": @"person.2", @"日期": @"calendar", @"图片与视频": @"photo.on.rectangle", @"图片及视频": @"photo.on.rectangle",
               @"文件": @"doc", @"链接": @"link", @"音乐与音频": @"music.note", @"音乐": @"music.note", @"交易": @"yensign.circle",
               @"小程序": @"square.grid.2x2", @"视频号": @"play.rectangle", @"名片": @"person.crop.rectangle", @"位置": @"mappin.and.ellipse",
               @"笔记": @"note.text", @"商品与小店": @"bag", @"礼物": @"gift", @"表情": @"face.smiling", @"聊天记录": @"bubble.left.and.bubble.right" };
    });
    return m[t] ?: @"magnifyingglass";
}
static char kReuseGridTileKey;
@interface ReuseSearchGridPress : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onPress:(UILongPressGestureRecognizer *)g;
@end
@implementation ReuseSearchGridPress
+ (instancetype)shared { static ReuseSearchGridPress *h; static dispatch_once_t o; dispatch_once(&o, ^{ h = [ReuseSearchGridPress new]; }); return h; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)a shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)b { return YES; }
- (void)onPress:(UILongPressGestureRecognizer *)g {
    UIView *tile = objc_getAssociatedObject(g.view, &kReuseGridTileKey);
    if (!tile) return;
    BOOL down = g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged;
    CGFloat sc = down ? 0.94 : 1.0;
    [UIView animateWithDuration:down ? 0.12 : 0.3 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        tile.transform = CGAffineTransformMakeScale(sc, sc);
        g.view.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(sc, sc), CGAffineTransformMakeTranslation(11, 0));
    } completion:nil];
}
@end
NSString *ReuseSearchItemText(UIView *v) {
    if ([v isKindOfClass:[UIButton class]]) return [(UIButton *)v titleForState:UIControlStateNormal] ?: ((UIButton *)v).titleLabel.text;
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text;
    return nil;
}
static BOOL ReuseSearchInBar(UIView *x, UIView *root) {
    for (UIView *p = x; p && p != root; p = p.superview)
        if ([p isKindOfClass:[UISearchBar class]] || [p isKindOfClass:[UITextField class]] || [NSStringFromClass([p class]) containsString:@"SearchBar"]) return YES;   // r15：功能格子就在结果列表里，列表不再排除
    return NO;
}
void ReuseSearchSheetGrid(UIViewController *vc) {
    UIView *root = vc.view;
    if (!root || !root.window) return;
    // r14：只认功能名（群成员、日期、图片与视频…），并且不在搜索栏/结果列表里（r13 把搜索栏里的字当成了功能项）
    UILabel *hint = nil;
    NSMutableArray *items = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
    int guard = 0;
    while (stack.count && guard++ < 2000) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if (v.tag >= kReuseTagSkipLo && v.tag <= kReuseTagSkipHiR14) continue;
        if ([v isKindOfClass:[UISearchBar class]] || [v isKindOfClass:[UITextField class]] || [NSStringFromClass([v class]) containsString:@"SearchBar"]) continue;
        if ([v isKindOfClass:[UITableViewCell class]] && v.bounds.size.height < 160) continue;   // r15：普通结果行里的字不算功能项
        NSString *t = ReuseSearchItemText(v);
        if ([v isKindOfClass:[UILabel class]] && t && !hint && ([t containsString:@"快速搜索"] || ([t containsString:@"搜索"] && [t containsString:@"内容"] && t.length <= 12))) hint = (UILabel *)v;
        if (t.length >= 1 && t.length <= 8 && ![ReuseSearchGridSymbol(t) isEqualToString:@"magnifyingglass"] && ![v.superview isKindOfClass:[UIButton class]] && !ReuseSearchInBar(v, root)) { [items addObject:v]; continue; }
        [stack addObjectsFromArray:v.subviews];
    }
    // r16：诊断：功能项数量（不够 6 个时记下扫到了哪些字、停在哪一步）
    static NSInteger lastN = -1;
    if ((NSInteger)items.count != lastN) {
        lastN = (NSInteger)items.count;
        NSMutableArray *ts = [NSMutableArray array];
        for (UIView *it in items) { if (ts.count >= 16) break; [ts addObject:[NSString stringWithFormat:@"%@<%@>", ReuseSearchItemText(it) ?: @"", NSStringFromClass([it.superview class])]]; }
        ReuseDiagLog([NSString stringWithFormat:@"search grid scan items=%lu guard=%d hint=%d %@", (unsigned long)items.count, guard, hint != nil, [ts componentsJoinedByString:@","]]);
    }
    if (items.count < 6) return;
    // 装着所有功能项的最小那一层
    UIView *box = [(UIView *)items.firstObject superview];
    while (box && box != root) {
        BOOL all = YES;
        for (UIView *it in items) if (![it isDescendantOfView:box]) { all = NO; break; }
        if (all) break;
        box = box.superview;
    }
    if (!box) { static BOOL lb = NO; if (!lb) { lb = YES; ReuseDiagLog(@"search grid: no common box"); } return; }
    // 竖线去掉
    NSMutableArray *st = [NSMutableArray arrayWithObject:box];
    int gd = 0;
    while (st.count && gd++ < 600) {
        UIView *x = st.lastObject; [st removeLastObject];
        if ([x isKindOfClass:[UISearchBar class]] || [x isKindOfClass:[UITextField class]] || [x isKindOfClass:[UIScrollView class]]) continue;
        [st addObjectsFromArray:x.subviews];
        if (x.bounds.size.width <= 1.5 && x.bounds.size.height >= 8 && x.bounds.size.height <= 60 && !x.hidden) x.hidden = YES;
    }
    if (hint) hint.textColor = [UIColor secondaryLabelColor];
    // 行距：同一列相邻两项的最小竖直距离
    CGFloat pitch = 999;
    for (UIView *a in items) for (UIView *b in items) {
        if (a == b) continue;
        CGPoint pa = [a.superview convertPoint:a.center toView:box], pb = [b.superview convertPoint:b.center toView:box];
        if (fabs(pa.x - pb.x) < 20 && fabs(pa.y - pb.y) > 10) pitch = MIN(pitch, fabs(pa.y - pb.y));
    }
    CGFloat th = MIN(46, (pitch < 999 ? pitch : 52) - 8);
    CGFloat tw = MIN(126, box.bounds.size.width / 3.0 - 10);
    for (UIView *it in items) {
        UIView *tile = objc_getAssociatedObject(it, &kReuseGridTileKey);
        if (!tile || tile.superview != it.superview) {
            [tile removeFromSuperview];
            tile = [[UIView alloc] initWithFrame:CGRectZero];
            tile.tag = kReuseTagGridTile;
            ReuseSearchTileLook(tile, 16);
            UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(12, 0, 18, 18)];
            iv.tag = kReuseTagGridIcon;
            iv.contentMode = UIViewContentModeScaleAspectFit;
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightMedium];
            iv.image = [UIImage systemImageNamed:ReuseSearchGridSymbol(ReuseSearchItemText(it)) withConfiguration:cfg];
            [tile addSubview:iv];
            [it.superview insertSubview:tile belowSubview:it];
            objc_setAssociatedObject(it, &kReuseGridTileKey, tile, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (it.userInteractionEnabled) {
                UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[ReuseSearchGridPress shared] action:@selector(onPress:)];
                lp.minimumPressDuration = 0;
                lp.cancelsTouchesInView = NO;
                lp.delaysTouchesBegan = NO;
                lp.delaysTouchesEnded = NO;
                lp.delegate = [ReuseSearchGridPress shared];
                [it addGestureRecognizer:lp];
            }
        }
        UIColor *tc = [it isKindOfClass:[UIButton class]] ? [(UIButton *)it titleColorForState:UIControlStateNormal] : ((UILabel *)it).textColor;
        UIImageView *iv = (UIImageView *)[tile viewWithTag:kReuseTagGridIcon];
        iv.tintColor = tc ?: [UIColor labelColor];
        // 文字右移一点给图标让位置
        if (CGAffineTransformIsIdentity(it.transform)) it.transform = CGAffineTransformMakeTranslation(11, 0);
        CGPoint cen = it.center;
        CGRect want = CGRectMake(cen.x - tw / 2.0, cen.y - th / 2.0, tw, th);
        if (CGAffineTransformIsIdentity(tile.transform) && !CGRectEqualToRect(tile.frame, want)) tile.frame = want;
        CGFloat textW = MIN(tw - 40, [ReuseSearchItemText(it) sizeWithAttributes:@{NSFontAttributeName: ([it isKindOfClass:[UILabel class]] ? ((UILabel *)it).font : ((UIButton *)it).titleLabel.font) ?: [UIFont systemFontOfSize:16]}].width);
        CGFloat groupW = 18 + 6 + textW;
        iv.frame = CGRectMake((tw - groupW) / 2.0, (th - 18) / 2.0, 18, 18);
        BOOL hide = it.hidden || it.alpha < 0.01;
        if (tile.hidden != hide) tile.hidden = hide;
    }
    static BOOL logged = NO;
    if (!logged) { logged = YES; ReuseDiagLog([NSString stringWithFormat:@"search grid items=%lu first=%@ tap=%d pitch=%.0f", (unsigned long)items.count, NSStringFromClass([items.firstObject class]), [(UIView *)items.firstObject isUserInteractionEnabled], pitch]); }
}

static BOOL gReuseResBusy = NO;
static NSMutableDictionary *gReuseResCounts = nil;
static BOOL gReuseResFlushQueued = NO;
static int gReuseResLogN = 0;
UITableView *ReuseCellTable(UIView *cl) {
    int n = 0;
    for (UIView *x = cl.superview; x && n < 4; x = x.superview, n++) if ([x isKindOfClass:[UITableView class]]) return (UITableView *)x;
    return nil;
}
BOOL ReuseSearchResultTable(UITableView *tv) {
    UIViewController *svc = gReuseSearchSheetVC;
    if (!svc || !tv || !svc.isViewLoaded) return NO;
    UIView *sv = svc.view;
    if (!sv.window || ![tv isDescendantOfView:sv]) return NO;
    if (!ReuseSearchPanelEnabled()) return NO;
    NSNumber *c = objc_getAssociatedObject(tv, &kReuseResTblKey);
    if (!c) {
        BOOL ok = YES;   // 选成员页（RoomContactSelectViewController）不碰
        for (UIResponder *r = tv.nextResponder; r; r = r.nextResponder) {
            if (![r isKindOfClass:[UIViewController class]]) continue;
            if ([NSStringFromClass([r class]) containsString:@"RoomContactSelect"]) ok = NO;
            break;
        }
        c = @(ok);
        objc_setAssociatedObject(tv, &kReuseResTblKey, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return c.boolValue;
}
static void ReuseSearchResultCount(NSString *via, int n) {
    if (n <= 0 || gReuseResLogN >= 60) return;
    if (!gReuseResCounts) gReuseResCounts = [NSMutableDictionary dictionary];
    gReuseResCounts[via] = @([gReuseResCounts[via] intValue] + n);
    if (gReuseResFlushQueued) return;
    gReuseResFlushQueued = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        gReuseResFlushQueued = NO;
        NSDictionary *d = [gReuseResCounts copy];
        [gReuseResCounts removeAllObjects];
        for (NSString *k in d) if (gReuseResLogN < 60) { gReuseResLogN++; ReuseDiagLog([NSString stringWithFormat:@"search result cell styled via=%@ n=%@", k, d[k]]); }
    });
}
// 一行：底色透明 + 行玻璃（新垫上返回 1）。light = 表格滚动时每帧的那次：同尺寸做过的行只看底色，不再走格子 / 缩进
static int ReuseSearchResultStyleCell(UITableViewCell *cl, UITableView *tv, BOOL light) {
    if (gReuseResBusy || !cl || !tv) return 0;
    UIView *root = gReuseSearchSheetVC.view;
    if (!root) return 0;
    gReuseResBusy = YES;
    int n = 0;
    @try {
        if (ReuseColorVisible(cl.backgroundColor)) cl.backgroundColor = [UIColor clearColor];
        if (ReuseColorVisible(cl.contentView.backgroundColor)) cl.contentView.backgroundColor = [UIColor clearColor];
        if (cl.backgroundView && cl.backgroundView.tag != kReuseTagRowGlass) cl.backgroundView = nil;
        NSValue *done = objc_getAssociatedObject(cl, &kReuseResDoneKey);
        if (light && done && CGSizeEqualToSize(done.CGSizeValue, cl.bounds.size)) { gReuseResBusy = NO; return 0; }
        CGFloat W = root.bounds.size.width;
        NSArray *vis = tv.visibleCells;
        if (![vis containsObject:cl]) vis = [vis arrayByAddingObject:cl];
        NSArray *ref = ReuseSearchGridRef(tv, vis, W);
        n = ReuseSearchRowsTableCell(cl, ref, W, root);
        objc_setAssociatedObject(cl, &kReuseResDoneKey, [NSValue valueWithCGSize:cl.bounds.size], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *e) {
    } @finally { gReuseResBusy = NO; }
    return n;
}
// 表格：底色透明、backgroundView 去掉、到主面板根视图之间的整宽容器底色透明；via 不为空就把看得见的行都做一遍
void ReuseSearchResultTableKeep(UITableView *tv, NSString *via) {
    UIView *root = gReuseSearchSheetVC.view;
    if (!root) return;
    if (ReuseColorVisible(tv.backgroundColor)) tv.backgroundColor = [UIColor clearColor];
    if (tv.backgroundView) tv.backgroundView = nil;
    CGFloat W = root.bounds.size.width;
    int lv = 0;
    for (UIView *x = tv.superview; x && x != root && lv < 12; x = x.superview, lv++) {
        if (x.bounds.size.width >= W * 0.6 && x.bounds.size.height >= 16 && ReuseColorVisible(x.backgroundColor)) x.backgroundColor = [UIColor clearColor];
    }
    if (!via) return;
    int n = 0;
    BOOL light = [via isEqualToString:@"willDisplay"];
    for (UITableViewCell *cl in tv.visibleCells) n += ReuseSearchResultStyleCell(cl, tv, light);
    ReuseSearchResultCount(via, n);
}
void ReuseSearchResultCellHook(UITableViewCell *cl, NSString *via) {
    if (gReuseSearchSheetVC) {
        UITableView *tv = ReuseCellTable(cl);
        if (tv && ReuseSearchResultTable(tv)) { ReuseSearchResultCount(via, ReuseSearchResultStyleCell(cl, tv, NO)); return; }
    }
    if (gReuseSearchNavSub) {   // 套进卡片的聊天页：行底色 / 行玻璃马上清
        ReuseSearchCardHost *h = ReuseSearchEmbedChatHostFor(cl);
        if (h) [h chatCellClear:cl];
    }
}
