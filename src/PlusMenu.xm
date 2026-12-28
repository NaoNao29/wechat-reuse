// WCGlow · PlusMenu
// 0.1-4 第 1 项：新开关「加号向上弹出菜单」（tag 81，WCGlowPlusMenu，默认关，「手势」组「长按加号进设置」下面）。
//   单击聊天输入栏右边的 ⊕（MMInputToolView -onAttachmentModeChangeButtonClicked:，sender = 加号；InputBar.xm 的钩子调 WCGPlusMenuIntercept）
//   不再展开微信底部功能面板（照片 / 拍摄 / 语音通话 / 位置 / 红包 / 礼物 / 转账 / 问小微 + 第二页），而是在 ⊕ 上方弹出我们自己的液态玻璃菜单（向上长出来，
//   UIGlassEffect / 系统材质模糊，跟浅深色走）；点外面 / 再点 ⊕ 收起。长按 / 左滑 / 下滑加号（WCGPlusHandler 等手势）不动。
// 菜单项不写死：每个聊天页第一次点 ⊕ 时让微信自己把面板建出来再读：
//   窗口最上面盖一张静态截图（tag 9508，挡触摸）→ 不带动画调原方法打开面板 → 每 0.05 秒找面板（≤ 0.6 秒）：
//   本 scene 所有窗口里文字是常见功能名（照片 / 拍摄 / 位置 / 红包 / 转账…，只用来定位，≥ 3 个）且在 ⊕ 下面的 UILabel，它们的最近公共祖先往上
//   到不含聊天输入框、高 < 0.6 屏为止 = 面板；每个标签往上找「项」（cell / 有 target 的控件 / 父视图里同类兄弟 ≥ 3 个的那层）；
//   项是 UICollectionViewCell → 按数据源把所有页的 indexPath 都翻出来（截图下面 setContentOffset 一页一页，读完放回）；否则面板里所有同类视图（含屏幕外的第二页）。
//   每项记：标题（项里最浅的短 UILabel）、图标（最大的 UIImageView 的图；角落透明 + 颜色不艳 = 当模板图跟着浅深色染；没有图 = 拍下图标那块）、
//   触发方式：collection / table delegate didSelect（indexPath）、项里有 target 的 UIControl sendActions、点按手势 WCGGRFireTargets。
//   读完 → 再调一次原方法收起面板（原来没开键盘就 resign），拿掉截图，弹我们的菜单。之后同一个输入栏直接弹（面板项的弱引用还在就不再读）。
// 点菜单项：收起菜单 → 按记下的方式触发微信自己的那一项（面板收着）；0.6 秒内什么都没发生（最上层页面 / 弹窗 / 窗口 / 键盘都没变）→ 兜底：打开微信原生面板，记原因。
//   读不到面板 / 项 < 3 → 兜底：原生面板就留着（这次就是微信原样），记原因。
// 诊断：`plus menu hook hit sender= isPlus=`（一次）、`plus menu dump …`（每个进程一次：面板链、项类、每项标题 / 类 / 触发方式 / 动作名）、
//   `plus menu harvest n= pages= kind= panel= collapsed=`（变了才记）、`plus menu tap title=… via=… [react=0|1]`（每次点，进程内最多 40 行）、`plus menu fallback why=…`（每种原因一次）。
#import "WCG.h"

static BOOL WCGPlusMenuRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyPlusMenu]; }
BOOL WCGPlusMenuEnabled(void) { WCG_PREF_CACHED(BOOL, WCGPlusMenuRead()); }

@interface WCGPlusItem : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic) BOOL tmpl, fullTile;
@property (nonatomic, weak) UIView *view;              // 项视图（ctl = 控件，gr = 带手势的视图）
@property (nonatomic, weak) UICollectionView *cv;
@property (nonatomic, weak) UITableView *tv;
@property (nonatomic, strong) NSIndexPath *ip;
@property (nonatomic, copy) NSString *kind;            // cv / tv / ctl / gr / none
@property (nonatomic) CGFloat sortPage, sortY, sortX;
@end
@implementation WCGPlusItem
@end

static NSArray<WCGPlusItem *> *gPMItems = nil;
static NSArray<WCGPlusItem *> *gPMShown = nil;   // 0.1-4b：按保存的顺序排好、去掉隐藏项后真正显示的
static int gPMNativeMethod = -1;                 // 0.1-4b：打开 / 收起微信原生面板证实可用的方式（0 ctl / 1 gr / 2 sel），-1 = 还没证实
static char kPMTapKey, kPMPlusMarkKey, kPMDisabledKey, kPMToolKey;
static NSHashTable *gPMTouchedPlus = nil;         // 我们动过的加号（关开关时换回）
static __weak UIView *gPMTool = nil;
static __weak UIView *gPMPanel = nil;
static BOOL gPMPass = NO;          // 我们自己调原方法
static BOOL gPMBusy = NO;          // 正在读面板
static CFTimeInterval gPMBusyAt = 0;
static NSUInteger gPMGen = 0;
static UIView *gPMOverlay = nil;   // 菜单（强引用，收起时拿掉）
static int gPMTapLogN = 0;

static void WCGPMNoAnim(void (^blk)(void)) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [UIView performWithoutAnimation:blk];
    [CATransaction commit];
}
static void WCGPMFallbackLog(NSString *why) {
    NSString *k = [NSString stringWithFormat:@"plus menu fallback why=%@", why];
    WCGDiagOnChange(k, k);
}
static NSArray<UIWindow *> *WCGPMWindows(UIWindow *w) {
    NSMutableArray *ws = [NSMutableArray array];
    if (w.windowScene) [ws addObjectsFromArray:w.windowScene.windows];
    if (w && ![ws containsObject:w]) [ws insertObject:w atIndex:0];
    return ws;
}
static BOOL WCGPMVisibleChain(UIView *v) {
    if (!v.window) return NO;
    for (UIView *x = v; x; x = x.superview) if (x.hidden || x.alpha < 0.01) return NO;
    return YES;
}
static BOOL WCGPMPanelShown(UIView *p) {
    if (!p || !WCGPMVisibleChain(p)) return NO;
    CGRect r = [p convertRect:p.bounds toView:nil];
    CGRect vis = CGRectIntersection(r, p.window.bounds);
    return !CGRectIsNull(vis) && vis.size.height > 40 && vis.size.width > 100;
}
static BOOL WCGPMSeed(NSString *t) {
    static NSSet *seeds = nil;
    if (!seeds) seeds = [NSSet setWithArray:@[@"照片", @"拍摄", @"视频通话", @"语音通话", @"音视频通话", @"位置", @"红包", @"礼物", @"转账", @"问小微", @"语音输入",
                                              @"收藏", @"个人名片", @"名片", @"文件", @"卡券", @"音乐", @"直播", @"接龙", @"投票", @"群工具", @"相册"]];
    return t.length && [seeds containsObject:t];
}
static NSString *WCGPMLabelText(UIView *x) {
    if (![x isKindOfClass:[UILabel class]]) return nil;
    NSString *t = ((UILabel *)x).text ?: ((UILabel *)x).attributedText.string;
    return [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}
static UIView *WCGPMCommonAncestor(NSArray<UIView *> *vs) {
    UIView *a = vs.firstObject;
    for (UIView *v in vs) { while (a && ![v isDescendantOfView:a]) a = a.superview; }
    return a;
}
// 面板：⊕ 下面、文字是功能名的标签 ≥ 3 个 → 公共祖先往上到不含输入框、高 < 0.6 屏
static UIView *WCGPMFindPanel(UIWindow *w, UIView *plus, UIView *input, NSArray **hitsOut) {
    CGFloat plusY = plus.window ? CGRectGetMidY([plus convertRect:plus.bounds toView:nil]) : 0;
    for (UIWindow *win in WCGPMWindows(w)) {
        NSMutableArray *hits = [NSMutableArray array];
        NSMutableArray *q = [NSMutableArray arrayWithObject:win];
        NSUInteger i = 0;
        while (i < q.count && i < 4000) {
            UIView *x = q[i++];
            if (x.hidden || x.alpha < 0.01 || x.tag == kWCGTagPlusCover || x.tag == kWCGTagPlusMenu) continue;
            if ([x isKindOfClass:[UILabel class]]) {
                if (WCGPMSeed(WCGPMLabelText(x))) {
                    CGFloat y = CGRectGetMidY([x convertRect:x.bounds toView:nil]);
                    if (y > plusY + 10) [hits addObject:x];
                }
                continue;
            }
            if ([x isKindOfClass:[UITableView class]] && x.bounds.size.height > win.bounds.size.height * 0.5) continue;   // 消息表格不进
            [q addObjectsFromArray:x.subviews];
        }
        if (hits.count < 3) continue;
        UIView *a = WCGPMCommonAncestor(hits);
        if (!a) continue;
        CGFloat H = win.bounds.size.height;
        if (a.bounds.size.height > H * 0.6) continue;
        while (a.superview && a.superview != win && a.superview.bounds.size.height < H * 0.6 && !(input && [input isDescendantOfView:a.superview]) && !(plus && [plus isDescendantOfView:a.superview])) a = a.superview;
        if (hitsOut) *hitsOut = hits;
        return a;
    }
    return nil;
}
static UIView *WCGPMItemOf(UIView *label, UIView *panel) {
    UIView *x = label.superview;
    for (int k = 0; x && x != panel && k < 6; k++, x = x.superview) {
        if ([x isKindOfClass:[UICollectionViewCell class]] || [x isKindOfClass:[UITableViewCell class]]) return x;
        if ([x isKindOfClass:[UIControl class]] && ((UIControl *)x).allTargets.count) return x;
        UIView *sup = x.superview;
        if (sup && sup != panel.superview) {
            int same = 0;
            for (UIView *s in sup.subviews) if ([s class] == [x class]) same++;
            if (same >= 3 && x.bounds.size.width <= 160 && x.bounds.size.height <= 160) return x;
        }
    }
    return label.superview;
}
static NSString *WCGPMTitleIn(UIView *item) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:item];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        UIView *x = q[i++];
        if (x.hidden) continue;
        NSString *t = WCGPMLabelText(x);
        if (t.length && t.length <= 8) return t;
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
// 角落透明 + 不艳 = 单色图形（当模板图染色）；角落不透明 = 整块图标（原样）
static void WCGPMImageKind(UIImage *img, BOOL *tmpl, BOOL *full) {
    *tmpl = NO; *full = NO;
    if (img.renderingMode == UIImageRenderingModeAlwaysTemplate) { *tmpl = YES; return; }
    CGImageRef cg = img.CGImage;
    if (!cg) { *tmpl = YES; return; }
    const int N = 16;
    uint8_t px[N * N * 4];
    memset(px, 0, sizeof(px));
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, N, N, 8, N * 4, cs, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) return;
    CGContextDrawImage(ctx, CGRectMake(0, 0, N, N), cg);
    CGContextRelease(ctx);
    int corners[4][2] = {{0, 0}, {N - 1, 0}, {0, N - 1}, {N - 1, N - 1}};
    int opaqueCorners = 0;
    for (int k = 0; k < 4; k++) if (px[(corners[k][1] * N + corners[k][0]) * 4 + 3] > 200) opaqueCorners++;
    if (opaqueCorners >= 3) { *full = YES; return; }
    double satSum = 0; int n = 0;
    for (int p = 0; p < N * N; p++) {
        int a = px[p * 4 + 3];
        if (a < 120) continue;
        double r = px[p * 4] / (double)a, g = px[p * 4 + 1] / (double)a, b = px[p * 4 + 2] / (double)a;
        double mx = MAX(r, MAX(g, b)), mn = MIN(r, MIN(g, b));
        satSum += mx > 0.01 ? (mx - mn) / mx : 0; n++;
    }
    *tmpl = n == 0 || satSum / n < 0.3;
}
static UIImage *WCGPMRender(UIView *v) {
    if (!v || v.bounds.size.width < 4) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:v.bounds format:fmt];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c) { [v.layer renderInContext:c.CGContext]; }];
}
static void WCGPMFillIcon(WCGPlusItem *it, UIView *item) {
    UIImageView *best = nil; CGFloat ba = 0;
    UIView *tile = nil; CGFloat ta = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:item];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01) continue;
        CGFloat a = x.bounds.size.width * x.bounds.size.height;
        if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image && x.bounds.size.width >= 12 && a > ba) { ba = a; best = (UIImageView *)x; }
        if (x != item && ![x isKindOfClass:[UILabel class]] && x.bounds.size.width >= 24 && fabs(x.bounds.size.width - x.bounds.size.height) < 6 && a > ta) { ta = a; tile = x; }
        [q addObjectsFromArray:x.subviews];
    }
    if (best) {
        BOOL t = NO, f = NO;
        WCGPMImageKind(best.image, &t, &f);
        it.image = best.image; it.tmpl = t; it.fullTile = f;
        return;
    }
    UIImage *img = WCGPMRender(tile);
    if (img) { it.image = img; it.tmpl = NO; it.fullTile = YES; }
}
static void WCGPMTrigger(WCGPlusItem *it, UIView *item, UIView *panel) {
    if ([item isKindOfClass:[UICollectionViewCell class]]) {
        UIView *c = item.superview;
        while (c && ![c isKindOfClass:[UICollectionView class]]) c = c.superview;
        UICollectionView *cv = (UICollectionView *)c;
        NSIndexPath *ip = cv ? [cv indexPathForCell:(UICollectionViewCell *)item] : nil;
        if (ip && [cv.delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) { it.cv = cv; it.ip = ip; it.kind = @"cv"; return; }
    }
    if ([item isKindOfClass:[UITableViewCell class]]) {
        UIView *c = item.superview;
        while (c && ![c isKindOfClass:[UITableView class]]) c = c.superview;
        UITableView *tv = (UITableView *)c;
        NSIndexPath *ip = tv ? [tv indexPathForCell:(UITableViewCell *)item] : nil;
        if (ip && [tv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) { it.tv = tv; it.ip = ip; it.kind = @"tv"; return; }
    }
    if ([item isKindOfClass:[UIControl class]] && ((UIControl *)item).allTargets.count) { it.view = item; it.kind = @"ctl"; return; }
    UIControl *best = nil; CGFloat ba = 0;
    NSMutableArray *q = [NSMutableArray arrayWithArray:item.subviews];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UIControl class]] && ((UIControl *)x).allTargets.count && x.bounds.size.width * x.bounds.size.height > ba) { ba = x.bounds.size.width * x.bounds.size.height; best = (UIControl *)x; }
        [q addObjectsFromArray:x.subviews];
    }
    if (best) { it.view = best; it.kind = @"ctl"; return; }
    for (UIView *x = item; x && x != panel.superview; x = x.superview) {
        for (UIGestureRecognizer *g in x.gestureRecognizers) if ([g isKindOfClass:[UITapGestureRecognizer class]] && g.enabled) { it.view = x; it.kind = @"gr"; return; }
        if (x == panel) break;
    }
    it.view = item; it.kind = @"none";
}
static NSString *WCGPMActionsOf(UIView *v) {
    if (![v isKindOfClass:[UIControl class]]) {
        NSMutableArray *a = [NSMutableArray array];
        for (UIGestureRecognizer *g in v.gestureRecognizers) [a addObject:NSStringFromClass(object_getClass(g))];
        return a.count ? [a componentsJoinedByString:@","] : @"-";
    }
    UIControl *c = (UIControl *)v;
    NSMutableArray *a = [NSMutableArray array];
    for (id t in c.allTargets) [a addObject:[NSString stringWithFormat:@"%@:%@", NSStringFromClass(object_getClass(t)), [[c actionsForTarget:t forControlEvent:UIControlEventTouchUpInside] componentsJoinedByString:@"/"] ?: @"-"]];
    return a.count ? [a componentsJoinedByString:@","] : @"-";
}
static WCGPlusItem *WCGPMItemFrom(UIView *item, UIView *panel, UIView *ref) {
    NSString *t = WCGPMTitleIn(item);
    if (!t.length) return nil;
    WCGPlusItem *it = [WCGPlusItem new];
    it.title = t;
    WCGPMFillIcon(it, item);
    WCGPMTrigger(it, item, panel);
    CGRect r = [item convertRect:item.bounds toView:ref];
    CGFloat pw = MAX(ref.bounds.size.width, 1);   // 滚动视图里是内容坐标：x / 页宽 = 第几页
    it.sortPage = floor(CGRectGetMidX(r) / pw); it.sortY = round(CGRectGetMinY(r)); it.sortX = CGRectGetMinX(r) - it.sortPage * pw;
    return it;
}
static NSString *gPMDumpPending = nil;
static NSArray<WCGPlusItem *> *WCGPMCollect(UIView *panel, NSArray *hits, NSString **kindOut, NSInteger *pagesOut) {
    NSMutableArray<UIView *> *conts = [NSMutableArray array];
    for (UIView *l in hits) { UIView *c = WCGPMItemOf(l, panel); if (c && ![conts containsObject:c]) [conts addObject:c]; }
    NSCountedSet *cs = [NSCountedSet set];
    for (UIView *c in conts) [cs addObject:[c class]];
    Class itemCls = nil; NSUInteger bestN = 0;
    for (Class c in cs) if ([cs countForObject:c] > bestN) { bestN = [cs countForObject:c]; itemCls = c; }
    NSMutableArray<WCGPlusItem *> *items = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSInteger pages = 1;
    NSString *kind = @"views";
    UICollectionView *cv = nil;
    if ([itemCls isSubclassOfClass:[UICollectionViewCell class]]) {
        UIView *c = conts.firstObject.superview;
        while (c && ![c isKindOfClass:[UICollectionView class]]) c = c.superview;
        cv = (UICollectionView *)c;
    }
    if (cv) {
        kind = @"cv";
        CGPoint saved = cv.contentOffset;
        CGSize cz = cv.contentSize, bz = cv.bounds.size;
        BOOL horiz = cz.width > bz.width + 1;
        NSInteger steps = horiz ? (NSInteger)ceil(cz.width / MAX(bz.width, 1)) : (NSInteger)ceil(cz.height / MAX(bz.height, 1));
        steps = MIN(MAX(steps, 1), 8);
        pages = steps;
        NSMutableDictionary<NSIndexPath *, WCGPlusItem *> *byIP = [NSMutableDictionary dictionary];
        for (NSInteger p = 0; p < steps; p++) {
            CGPoint off = horiz ? CGPointMake(MIN(p * bz.width, MAX(cz.width - bz.width, 0)) - cv.adjustedContentInset.left, saved.y)
                                : CGPointMake(saved.x, MIN(p * bz.height, MAX(cz.height - bz.height, 0)) - cv.adjustedContentInset.top);
            if (p > 0 || !CGPointEqualToPoint(off, saved)) { WCGPMNoAnim(^{ [cv setContentOffset:off animated:NO]; [cv layoutIfNeeded]; }); }
            for (UICollectionViewCell *cell in cv.visibleCells) {
                NSIndexPath *ip = [cv indexPathForCell:cell];
                if (!ip || byIP[ip]) continue;
                WCGPlusItem *it = WCGPMItemFrom(cell, panel, cv);
                if (!it) continue;
                it.sortPage = ip.section; it.sortY = ip.item; it.sortX = 0;
                byIP[ip] = it;
            }
        }
        WCGPMNoAnim(^{ [cv setContentOffset:saved animated:NO]; [cv layoutIfNeeded]; });
        [items addObjectsFromArray:byIP.allValues];
        [items sortUsingComparator:^NSComparisonResult(WCGPlusItem *a, WCGPlusItem *b) {
            if (a.ip.section != b.ip.section) return a.ip.section < b.ip.section ? NSOrderedAscending : NSOrderedDescending;
            return a.ip.item < b.ip.item ? NSOrderedAscending : (a.ip.item > b.ip.item ? NSOrderedDescending : NSOrderedSame);
        }];
    } else if (itemCls) {
        UIView *ref = panel;
        for (UIView *x = conts.firstObject.superview; x && x != panel.superview; x = x.superview) if ([x isKindOfClass:[UIScrollView class]]) { ref = x; break; }
        if ([ref isKindOfClass:[UIScrollView class]]) {
            UIScrollView *sv = (UIScrollView *)ref;
            pages = MAX(1, (NSInteger)ceil(sv.contentSize.width / MAX(sv.bounds.size.width, 1)));
            kind = sv.pagingEnabled ? @"views:paged" : @"views:scroll";
        }
        NSMutableArray *q = [NSMutableArray arrayWithObject:panel];
        NSUInteger i = 0;
        while (i < q.count && i < 1500) {
            UIView *x = q[i++];
            if ([x class] == itemCls && ![seen containsObject:[NSValue valueWithNonretainedObject:x]]) {
                [seen addObject:[NSValue valueWithNonretainedObject:x]];
                if (!x.hidden && x.alpha > 0.01) { WCGPlusItem *it = WCGPMItemFrom(x, panel, ref); if (it) [items addObject:it]; }
                continue;
            }
            [q addObjectsFromArray:x.subviews];
        }
        [items sortUsingComparator:^NSComparisonResult(WCGPlusItem *a, WCGPlusItem *b) {
            if (a.sortPage != b.sortPage) return a.sortPage < b.sortPage ? NSOrderedAscending : NSOrderedDescending;
            if (fabs(a.sortY - b.sortY) > 4) return a.sortY < b.sortY ? NSOrderedAscending : NSOrderedDescending;
            return a.sortX < b.sortX ? NSOrderedAscending : (a.sortX > b.sortX ? NSOrderedDescending : NSOrderedSame);
        }];
    }
    // 去重（同名只留第一个）
    NSMutableArray *uniq = [NSMutableArray array];
    NSMutableSet *names = [NSMutableSet set];
    for (WCGPlusItem *it in items) if (![names containsObject:it.title]) { [names addObject:it.title]; [uniq addObject:it]; }
    if (kindOut) *kindOut = kind;
    if (pagesOut) *pagesOut = pages;
    // dump 内容（每个进程一次，读完才记）
    static BOOL dumped = NO;
    if (!dumped) {
        dumped = YES;
        NSMutableString *m = [NSMutableString stringWithFormat:@"plus menu dump panel=%@ frame=%@ win=%@ chain=", NSStringFromClass(object_getClass(panel)), NSStringFromCGRect([panel convertRect:panel.bounds toView:nil]), NSStringFromClass(object_getClass(panel.window))];
        int k = 0;
        for (UIView *x = panel.superview; x && k < 5; x = x.superview, k++) [m appendFormat:@"%@%@", k ? @"<" : @"", NSStringFromClass(object_getClass(x))];
        [m appendFormat:@" itemCls=%@ hits=%lu conts=%lu kind=%@ pages=%ld", itemCls ? NSStringFromClass(itemCls) : @"-", (unsigned long)hits.count, (unsigned long)conts.count, kind, (long)pages];
        if (cv) [m appendFormat:@" cv=%@ dlg=%@ ds=%@ paging=%d cs=%@", NSStringFromClass(object_getClass(cv)), NSStringFromClass(object_getClass(cv.delegate)), NSStringFromClass(object_getClass(cv.dataSource)), cv.pagingEnabled, NSStringFromCGSize(cv.contentSize)];
        for (WCGPlusItem *it in uniq) {
            if (m.length > 3300) { [m appendString:@" …"]; break; }
            UIView *tv = it.view;
            [m appendFormat:@" | %@ %@ kind=%@ act=%@ img=%@%@", it.title, tv ? NSStringFromClass(object_getClass(tv)) : (it.cv ? @"cell" : @"-"), it.kind, tv ? WCGPMActionsOf(tv) : (it.ip ? [NSString stringWithFormat:@"ip=%ld.%ld", (long)it.ip.section, (long)it.ip.item] : @"-"),
                it.image ? [NSString stringWithFormat:@"%.0fx%.0f", it.image.size.width, it.image.size.height] : @"-", it.fullTile ? @"(tile)" : (it.tmpl ? @"(tmpl)" : @"")];
        }
        gPMDumpPending = m;
    }
    return uniq;
}
static BOOL WCGPMItemsAlive(void) {
    for (WCGPlusItem *it in gPMItems) if (it.view || it.cv || it.tv) return YES;
    return NO;
}

// ---------------- 0.1-4b：顺序 / 隐藏（设置子页「加号菜单项目」） ----------------
NSArray<NSString *> *WCGPlusMenuSavedOrder(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyPlusMenuOrder];
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:[NSArray class]]) for (id t in (NSArray *)v) if ([t isKindOfClass:[NSString class]] && [t length] && ![out containsObject:t]) [out addObject:t];
    return out;
}
NSSet<NSString *> *WCGPlusMenuHiddenSet(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyPlusMenuHidden];
    NSMutableSet *out = [NSMutableSet set];
    if ([v isKindOfClass:[NSArray class]]) for (id t in (NSArray *)v) if ([t isKindOfClass:[NSString class]]) [out addObject:t];
    return out;
}
void WCGPlusMenuSaveOrder(NSArray<NSString *> *order, NSSet<NSString *> *hidden) {
    if (order) WCGSetPref(kWCGKeyPlusMenuOrder, [order copy]);
    if (hidden) WCGSetPref(kWCGKeyPlusMenuHidden, hidden.count ? [hidden.allObjects sortedArrayUsingSelector:@selector(compare:)] : nil);
}
// 读到面板后：保存的顺序 + 新项追加在后面（变了才存）；返回按顺序、去掉隐藏项的显示列表
static NSArray<WCGPlusItem *> *WCGPMArrange(NSArray<WCGPlusItem *> *items) {
    NSArray *saved = WCGPlusMenuSavedOrder();
    NSMutableArray *order = [saved mutableCopy];
    for (WCGPlusItem *it in items) if (it.title.length && ![order containsObject:it.title]) [order addObject:it.title];
    if (![order isEqualToArray:saved]) { WCGPlusMenuSaveOrder(order, nil); WCGDiagLog([NSString stringWithFormat:@"plus menu order saved n=%lu new=%lu", (unsigned long)order.count, (unsigned long)(order.count - saved.count)]); }
    NSSet *hidden = WCGPlusMenuHiddenSet();
    NSMutableDictionary *byTitle = [NSMutableDictionary dictionary];
    for (WCGPlusItem *it in items) if (it.title.length && !byTitle[it.title]) byTitle[it.title] = it;
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *t in order) { WCGPlusItem *it = byTitle[t]; if (it && ![hidden containsObject:t]) [out addObject:it]; }
    return out;
}

// ---------------- 0.1-4b：加号的真实点按路径 + 打开 / 收起原生面板 ----------------
// 设备 0.1-4 诊断：开着 81 点加号从没进过 onAttachmentModeChangeButtonClicked:（没有 `plus menu hook hit`），加号 = MMUIButton（WCGPin_）带微信的 UITapGR。
// 所以不认选择子，认这个按钮实例：开关开着时加号上加我们自己的点按手势（标记 kPMTapKey），微信的点按手势先停用（记在 kPMDisabledKey，关开关换回）；
// 微信要是走 target-action，UIControl -sendAction:to:forEvent: 钩子里认出是这个加号（kPMPlusMarkKey）且是抬手那一下，吞掉、改弹我们的菜单。长按 / 左滑 / 下滑不动。
// 打开 / 收起原生面板 = 重放微信自己的那条路：0 加号 UpInside 的 target-action（不算我们的 WCG* 目标）/ 1 微信点按手势的 target（WCGGRFireTargets）/ 2 onAttachmentModeChangeButtonClicked:；
// 读面板时按顺序试，哪条真的开出面板就记住（gPMNativeMethod），之后收起 / 兜底都用它。
static BOOL gPMPass2 = NO;   // 我们自己在重放（sendAction 钩子放行）
static NSArray *WCGPMCtlPairs(UIView *plus) {
    if (![plus isKindOfClass:[UIControl class]]) return @[];
    UIControl *c = (UIControl *)plus;
    NSMutableArray *out = [NSMutableArray array];
    for (id t in c.allTargets) {
        if ([NSStringFromClass(object_getClass(t)) hasPrefix:@"WCG"]) continue;
        for (NSString *a in [c actionsForTarget:t forControlEvent:UIControlEventTouchUpInside] ?: @[]) [out addObject:@[t, a]];
        for (NSString *a in [c actionsForTarget:t forControlEvent:UIControlEventPrimaryActionTriggered] ?: @[]) [out addObject:@[t, a]];
    }
    return out;
}
static NSArray<UIGestureRecognizer *> *WCGPMWeChatTaps(UIView *plus) {
    NSMutableArray *out = [NSMutableArray array];
    NSHashTable *dis = objc_getAssociatedObject(plus, &kPMDisabledKey);
    for (UIGestureRecognizer *g in plus.gestureRecognizers) {
        if (![g isKindOfClass:[UITapGestureRecognizer class]] || objc_getAssociatedObject(g, &kPMTapKey) || objc_getAssociatedObject(g, &kWCGPlusR21MarkKey)) continue;
        [out addObject:g];
    }
    for (UIGestureRecognizer *g in dis) if (![out containsObject:g] && g.view == plus) [out addObject:g];
    return out;
}
static NSString *WCGPMGRAction(UIGestureRecognizer *g) {   // 只从 description 里读（action=xxx, target=<Cls …>）
    NSString *d = g.description ?: @"";
    NSMutableArray *acts = [NSMutableArray array];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"action=([A-Za-z0-9_:]+), target=<([A-Za-z0-9_]+)" options:0 error:nil];
    for (NSTextCheckingResult *m in [re matchesInString:d options:0 range:NSMakeRange(0, d.length)]) [acts addObject:[NSString stringWithFormat:@"%@:%@", [d substringWithRange:[m rangeAtIndex:2]], [d substringWithRange:[m rangeAtIndex:1]]]];
    return acts.count ? [acts componentsJoinedByString:@"/"] : @"-";
}
static BOOL WCGPMMethodAvail(int m, UIView *tool, UIView *plus) {
    if (m == 0) return WCGPMCtlPairs(plus).count > 0;
    if (m == 1) return WCGPMWeChatTaps(plus).count > 0;
    if (m == 2) return [tool respondsToSelector:@selector(onAttachmentModeChangeButtonClicked:)];
    return NO;
}
static int WCGPMNextMethod(int after, UIView *tool, UIView *plus) {
    for (int m = after + 1; m <= 2; m++) if (WCGPMMethodAvail(m, tool, plus)) return m;
    return -1;
}
static NSString *WCGPMNativeToggleWith(int m, UIView *tool, UIView *plus, id sender) {
    NSString *via = nil;
    gPMPass = YES; gPMPass2 = YES;
    @try {
        if (m == 0) {
            for (NSArray *pr in WCGPMCtlPairs(plus)) { [(UIControl *)plus sendAction:NSSelectorFromString(pr[1]) to:pr[0] forEvent:nil]; via = [NSString stringWithFormat:@"ctl:%@", pr[1]]; break; }
        } else if (m == 1) {
            for (UIGestureRecognizer *g in WCGPMWeChatTaps(plus)) if (WCGGRFireTargets(g)) { via = [@"gr:" stringByAppendingString:WCGPMGRAction(g)]; break; }
        } else if (m == 2) {
            [(MMInputToolView *)tool onAttachmentModeChangeButtonClicked:sender ?: plus];
            via = @"sel:onAttachmentModeChangeButtonClicked:";
        }
    } @catch (NSException *e) { via = nil; WCGPMFallbackLog([NSString stringWithFormat:@"toggle EXC m=%d %@", m, e.reason]); }
    gPMPass = NO; gPMPass2 = NO;
    return via;
}
static NSString *WCGPMNativeToggle(UIView *tool, UIView *plus, id sender) {
    int m = gPMNativeMethod >= 0 ? gPMNativeMethod : WCGPMNextMethod(-1, tool, plus);
    if (m < 0) return nil;
    return WCGPMNativeToggleWith(m, tool, plus, sender);
}

// ---------------- 菜单 ----------------
@interface WCGPMTarget : NSObject
+ (instancetype)shared;
@property (nonatomic, weak) UIView *tool;
@end
static void WCGPMDismiss(BOOL animated) {
    UIView *ov = gPMOverlay;
    gPMOverlay = nil;
    if (!ov) return;
    if (!animated) { [ov removeFromSuperview]; return; }
    UIView *card = [ov viewWithTag:1];
    if (WCGMenuSpringEnabled()) {   // 0.1-4b：tag 84（anchorPoint 已经在加号那边，往那里缩回去）
        [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn animations:^{ ov.alpha = 0; card.transform = CGAffineTransformMakeScale(0.88, 0.88); } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
        return;
    }
    [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ ov.alpha = 0; card.transform = CGAffineTransformMakeScale(0.6, 0.6); } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
}
static UIViewController *WCGPMTopVC(UIWindow *w) {
    UIViewController *v = w.rootViewController;
    for (int i = 0; v && i < 12; i++) {
        if (v.presentedViewController && !v.presentedViewController.isBeingDismissed) { v = v.presentedViewController; continue; }
        if ([v isKindOfClass:[UINavigationController class]] && ((UINavigationController *)v).topViewController) { v = ((UINavigationController *)v).topViewController; continue; }
        if ([v isKindOfClass:[UITabBarController class]] && ((UITabBarController *)v).selectedViewController) { v = ((UITabBarController *)v).selectedViewController; continue; }
        break;
    }
    return v;
}
static NSString *WCGPMState(UIView *tool) {
    UIWindow *w = tool.window;
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    UITextView *in = [chat isKindOfClass:[UIViewController class]] ? WCGFindInputTextView(chat) : nil;
    NSUInteger nw = WCGPMWindows(w).count;
    return [NSString stringWithFormat:@"%p|%lu|%lu|%d|%.0f|%d", (__bridge void *)WCGPMTopVC(w), (unsigned long)nw, (unsigned long)w.subviews.count, in.isFirstResponder, tool.bounds.size.height, w.isKeyWindow];
}
static void WCGPMOpenNative(UIView *tool, NSString *why) {
    WCGPMFallbackLog(why);
    if (!tool.window) return;
    id sender = [tool respondsToSelector:@selector(attachmentButton)] ? [(MMInputToolView *)tool attachmentButton] : nil;
    UIView *plus = WCGPlusFind(tool, NULL) ?: ([sender isKindOfClass:[UIView class]] ? sender : nil);
    WCGPMNativeToggle(tool, plus, sender);   // 0.1-4b：重放微信自己的那条路
}
static NSString *WCGPMFire(WCGPlusItem *it) {
    if ([it.kind isEqualToString:@"cv"]) {
        UICollectionView *cv = it.cv;
        if (!cv || !it.ip || ![cv.delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) return nil;
        if (it.ip.section >= cv.numberOfSections || it.ip.item >= [cv numberOfItemsInSection:it.ip.section]) return nil;
        [cv.delegate collectionView:cv didSelectItemAtIndexPath:it.ip];
        return [NSString stringWithFormat:@"cv.didSelect(%ld.%ld):%@", (long)it.ip.section, (long)it.ip.item, NSStringFromClass(object_getClass(cv.delegate))];
    }
    if ([it.kind isEqualToString:@"tv"]) {
        UITableView *tv = it.tv;
        if (!tv || !it.ip || ![tv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) return nil;
        [tv.delegate tableView:tv didSelectRowAtIndexPath:it.ip];
        return @"tv.didSelect";
    }
    UIView *v = it.view;
    if (!v) return nil;
    if ([it.kind isEqualToString:@"ctl"] && [v isKindOfClass:[UIControl class]]) {
        [(UIControl *)v sendActionsForControlEvents:UIControlEventTouchUpInside];
        return [NSString stringWithFormat:@"ctl:%@", WCGPMActionsOf(v)];
    }
    if ([it.kind isEqualToString:@"gr"]) {
        for (UIGestureRecognizer *g in v.gestureRecognizers) if ([g isKindOfClass:[UITapGestureRecognizer class]] && g.enabled && WCGGRFireTargets(g)) return [NSString stringWithFormat:@"gr:%@", NSStringFromClass(object_getClass(v))];
    }
    return nil;
}
@implementation WCGPMTarget
+ (instancetype)shared { static WCGPMTarget *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGPMTarget new]; }); return s; }
- (void)bgTap { WCGPMDismiss(YES); }
- (void)itemTap:(UIButton *)b {
    NSInteger idx = b.tag - 100;
    UIView *tool = self.tool;
    WCGPMDismiss(YES);
    NSArray *shown = gPMShown;
    if (idx < 0 || idx >= (NSInteger)shown.count || !tool) return;
    WCGPlusItem *it = shown[idx];
    NSString *before = WCGPMState(tool);
    NSString *via = nil;
    @try { via = WCGPMFire(it); } @catch (NSException *e) { via = nil; WCGPMFallbackLog([NSString stringWithFormat:@"fire EXC %@", e.reason]); }
    if (!via) {
        if (gPMTapLogN++ < 40) WCGDiagLog([NSString stringWithFormat:@"plus menu tap title=%@ via=none kind=%@", it.title, it.kind]);
        WCGPMOpenNative(tool, [NSString stringWithFormat:@"notrigger kind=%@", it.kind]);
        return;
    }
    __weak UIView *wt = tool;
    NSString *title = it.title;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *t = wt;
        BOOL react = !t || !t.window || ![WCGPMState(t) isEqualToString:before];
        if (gPMTapLogN++ < 40) WCGDiagLog([NSString stringWithFormat:@"plus menu tap title=%@ via=%@ react=%d", title, via, react]);
        if (!react) WCGPMOpenNative(t, @"noreact");
    });
}
@end
static UIView *WCGPMTile(WCGPlusItem *it, CGFloat tw, CGFloat th, NSInteger idx) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, tw, th);
    b.tag = 100 + idx;
    b.accessibilityLabel = it.title;
    const CGFloat S = 50;
    UIView *holder = [[UIView alloc] initWithFrame:CGRectMake(round((tw - S) / 2.0), 8, S, S)];
    holder.userInteractionEnabled = NO;
    holder.layer.cornerRadius = 15;
    holder.layer.cornerCurve = kCACornerCurveContinuous;
    holder.clipsToBounds = YES;
    UIImageView *iv = [[UIImageView alloc] init];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    if (it.fullTile) {
        iv.frame = holder.bounds;
        iv.image = it.image;
    } else {
        holder.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.12] : [UIColor colorWithWhite:1 alpha:0.62]; }];
        CGSize z = it.image.size;
        CGFloat m = 28, sc = (z.width > 0 && z.height > 0) ? MIN(m / z.width, m / z.height) : 1;
        sc = MIN(sc, 1.6);
        CGSize dz = CGSizeMake(round(z.width * sc), round(z.height * sc));
        iv.frame = CGRectMake(round((S - dz.width) / 2.0), round((S - dz.height) / 2.0), dz.width, dz.height);
        iv.image = it.tmpl ? [it.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] : it.image;
        iv.tintColor = [UIColor labelColor];
        if (!it.image) {
            iv.image = [UIImage systemImageNamed:@"square.grid.2x2"];
            iv.tintColor = [UIColor secondaryLabelColor];
        }
    }
    [holder addSubview:iv];
    [b addSubview:holder];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(2, 8 + S + 5, tw - 4, 15)];
    l.text = it.title;
    l.font = [UIFont systemFontOfSize:11.5];
    l.textColor = [UIColor labelColor];
    l.textAlignment = NSTextAlignmentCenter;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.7;
    l.userInteractionEnabled = NO;
    [b addSubview:l];
    [b addTarget:[WCGPMTarget shared] action:@selector(itemTap:) forControlEvents:UIControlEventTouchUpInside];
    WCGPressAnimAttach(b, @[holder]);
    return b;
}
static void WCGPMShow(UIView *tool, UIView *plus) {
    WCGPMDismiss(NO);
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    if (![chat isKindOfClass:[UIViewController class]] || !chat.view.window) return;
    UIView *root = chat.view;
    NSArray<WCGPlusItem *> *items = WCGPMArrange(gPMItems);   // 0.1-4b：保存的顺序、去掉隐藏项
    gPMShown = items;
    NSUInteger n = items.count;
    if (!n) { WCGPMOpenNative(tool, @"allhidden"); return; }
    [WCGPMTarget shared].tool = tool;
    UIView *ov = [[UIView alloc] initWithFrame:root.bounds];
    ov.tag = kWCGTagPlusMenu;
    ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    UIControl *bg = [[UIControl alloc] initWithFrame:ov.bounds];
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [bg addTarget:[WCGPMTarget shared] action:@selector(bgTap) forControlEvents:UIControlEventTouchUpInside];
    [ov addSubview:bg];
    CGRect pr = (plus && plus.window) ? [plus convertRect:plus.bounds toView:root] : CGRectMake(root.bounds.size.width - 52, root.bounds.size.height - root.safeAreaInsets.bottom - 50, 40, 40);
    // 0.1-4b：固定大小：4 列宽；高 = 2.5 行（露半行提示能往下滑），项少于这么多就按实际高；竖着滚
    const CGFloat tw = 74, th = 84, pad = 12;
    NSUInteger cols = 4, rows = (n + cols - 1) / cols;
    CGFloat W = cols * tw + pad * 2, contentH = rows * th + pad * 2;
    CGFloat fixedH = round(th * 2.5 + pad);
    CGFloat maxH = CGRectGetMinY(pr) - 10 - (root.safeAreaInsets.top + 56);
    CGFloat H = MIN(MIN(contentH, fixedH), MAX(maxH, th + pad * 2));
    CGFloat right = MIN(CGRectGetMaxX(pr) + 4, root.bounds.size.width - 8);
    CGFloat left = MAX(8, right - W);
    CGRect cf = CGRectMake(round(left), round(CGRectGetMinY(pr) - 10 - H), W, H);
    UIView *card = [[UIView alloc] initWithFrame:cf];
    card.tag = 1;
    card.layer.shadowColor = [UIColor blackColor].CGColor;
    card.layer.shadowOpacity = 0.16;
    card.layer.shadowRadius = 18;
    card.layer.shadowOffset = CGSizeMake(0, 6);
    UIVisualEffectView *glass = WCGMakeGlassView(UIBlurEffectStyleSystemMaterial);
    glass.frame = card.bounds;
    glass.layer.cornerRadius = 26;
    glass.layer.cornerCurve = kCACornerCurveContinuous;
    glass.clipsToBounds = YES;
    [card addSubview:glass];
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:glass.bounds];
    sv.contentSize = CGSizeMake(W, contentH);
    sv.showsVerticalScrollIndicator = contentH > H;
    sv.alwaysBounceVertical = contentH > H;
    sv.backgroundColor = [UIColor clearColor];
    [glass.contentView addSubview:sv];
    for (NSUInteger i = 0; i < n; i++) {
        UIView *t = WCGPMTile(items[i], tw, th, (NSInteger)i);
        t.frame = CGRectMake(pad + (i % cols) * tw, pad + (i / cols) * th, tw, th);
        [sv addSubview:t];
    }
    [ov addSubview:card];
    [root addSubview:ov];
    gPMOverlay = ov;
    // 从加号那里往上长出来
    CGFloat ax = MIN(MAX((CGRectGetMidX(pr) - cf.origin.x) / W, 0), 1);
    card.layer.anchorPoint = CGPointMake(ax, 1);
    card.layer.position = CGPointMake(cf.origin.x + ax * W, CGRectGetMaxY(cf));
    card.alpha = 0;
    WCGHapticTick();
    if (WCGMenuSpringEnabled()) {   // 0.1-4b：tag 84，iOS 26 式弹簧
        card.transform = CGAffineTransformMakeScale(0.85, 0.85);
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{ card.transform = CGAffineTransformIdentity; } completion:nil];
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{ card.alpha = 1; } completion:nil];
    } else {
        card.transform = CGAffineTransformMakeScale(0.3, 0.3);
        [UIView animateWithDuration:0.34 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ card.transform = CGAffineTransformIdentity; card.alpha = 1; } completion:nil];
    }
    WCGDiagOnChange([NSString stringWithFormat:@"plus menu show n=%lu cols=%lu rows=%lu scroll=%d", (unsigned long)n, (unsigned long)cols, (unsigned long)rows, contentH > H], nil);
}

// ---------------- 读面板 ----------------
// 0.1-4b：开 / 收面板用 WCGPMNativeToggleWith(method)；这条路 0.6 秒内开不出面板 → 换下一条（ctl → gr → sel）再等，开出来的那条记进 gPMNativeMethod。
static void WCGPMHarvestStep(UIView *tool, id sender, UIView *plus, UIView *cover, BOOL kbUp, NSUInteger gen, int tries, int method, NSString *openVia) {
    if (gen != gPMGen) return;
    void (^finish)(void) = ^{ gPMBusy = NO; dispatch_async(dispatch_get_main_queue(), ^{ [cover removeFromSuperview]; }); };
    if (!tool.window) { WCGPMFallbackLog(@"tool gone"); finish(); return; }
    UIWindow *w = tool.window;
    if (cover.superview == w && w.subviews.lastObject != cover) [w bringSubviewToFront:cover];
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    UITextView *input = [chat isKindOfClass:[UIViewController class]] ? WCGFindInputTextView(chat) : nil;
    NSArray *hits = nil;
    UIView *panel = nil;
    @try { panel = WCGPMFindPanel(w, plus, input, &hits); } @catch (__unused NSException *e) { panel = nil; }
    NSArray<WCGPlusItem *> *items = nil;
    NSString *kind = nil; NSInteger pages = 0;
    if (panel) { @try { items = WCGPMCollect(panel, hits, &kind, &pages); } @catch (NSException *e) { items = nil; WCGPMFallbackLog([NSString stringWithFormat:@"collect EXC %@", e.reason]); } }
    if (items.count < 3) {
        if (tries < 12) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMHarvestStep(tool, sender, plus, cover, kbUp, gen, tries + 1, method, openVia); });
            return;
        }
        if (!panel) {   // 这条路没开出面板：换下一条
            int next = WCGPMNextMethod(method, tool, plus);
            if (next >= 0) {
                __block NSString *v2 = nil;
                WCGPMNoAnim(^{ v2 = WCGPMNativeToggleWith(next, tool, plus, sender); [chat.view layoutIfNeeded]; });
                WCGDiagOnChange([NSString stringWithFormat:@"plus menu native try m=%d via=%@ (m=%d %@ opened nothing)", next, v2 ?: @"-", method, openVia ?: @"-"], nil);
                dispatch_async(dispatch_get_main_queue(), ^{ WCGPMHarvestStep(tool, sender, plus, cover, kbUp, gen, 0, next, v2); });
                return;
            }
        }
        WCGPMFallbackLog(panel ? [NSString stringWithFormat:@"fewitems n=%lu", (unsigned long)items.count] : [NSString stringWithFormat:@"nopanel last=%@", openVia ?: @"-"]);   // 原生面板留着（= 微信原样）
        finish();
        return;
    }
    if (gPMNativeMethod != method) { gPMNativeMethod = method; WCGDiagLog([NSString stringWithFormat:@"plus menu native ok m=%d via=%@", method, openVia ?: @"-"]); }
    if (gPMDumpPending) { WCGDiagLog(gPMDumpPending); gPMDumpPending = nil; }
    // 收起面板（在截图下面、不带动画）；0.12 秒后（微信可能下一拍才真收）再看收没收，截图到那时才拿掉
    WCGPMNoAnim(^{
        WCGPMNativeToggleWith(method, tool, plus, sender);
        if (!kbUp && input.isFirstResponder) [input resignFirstResponder];
        [chat.view layoutIfNeeded];
    });
    gPMItems = items; gPMTool = tool; gPMPanel = panel;
    __weak UIView *wt = tool, *wp = plus, *wpan = panel;
    NSString *pcls = NSStringFromClass(object_getClass(panel));
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen != gPMGen) return;
        UIView *t = wt;
        BOOL collapsed = !WCGPMPanelShown(wpan);
        WCGDiagOnChange([NSString stringWithFormat:@"plus menu harvest n=%lu pages=%ld kind=%@ panel=%@ collapsed=%d", (unsigned long)items.count, (long)pages, kind, pcls, collapsed], nil);
        finish();
        if (!collapsed) { WCGPMFallbackLog(@"collapse failed"); return; }   // 收不起来：面板就留着（菜单不弹，免得叠在一起；再点 ⊕ 照旧收它）
        if (t.window && WCGPlusMenuEnabled()) WCGPMShow(t, wp);
    });
}
static void WCGPMHarvest(UIView *tool, id sender, UIView *plus) {
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    UIWindow *w = tool.window;
    if (![chat isKindOfClass:[UIViewController class]] || !w) { WCGPMOpenNative(tool, @"nochat"); return; }
    int method = gPMNativeMethod >= 0 ? gPMNativeMethod : WCGPMNextMethod(-1, tool, plus);
    if (method < 0) { WCGPMFallbackLog(@"nonative"); return; }
    UITextView *input = WCGFindInputTextView(chat);
    BOOL kbUp = input.isFirstResponder;
    UIImageView *cov = WCGStaticSnapshot(w, nil);
    if (!cov) { WCGPMOpenNative(tool, @"nosnapshot"); return; }
    cov.frame = w.bounds;
    cov.tag = kWCGTagPlusCover;
    cov.userInteractionEnabled = YES;
    [w addSubview:cov];
    gPMBusy = YES; gPMBusyAt = CACurrentMediaTime();
    NSUInteger gen = ++gPMGen;
    __block NSString *via = nil;
    WCGPMNoAnim(^{
        via = WCGPMNativeToggleWith(method, tool, plus, sender);
        [chat.view layoutIfNeeded];
    });
    dispatch_async(dispatch_get_main_queue(), ^{ WCGPMHarvestStep(tool, sender, plus, cov, kbUp, gen, 0, method, via); });
}

// 点了加号（不管从哪条路来）：已有菜单 = 收起；读面板中 = 吞掉；原生面板开着（兜底开的）= 照旧让微信收它；读过 = 直接弹；没读过 = 读
static BOOL WCGPMHandle(UIView *tool, UIView *plus, id sender) {
    if (gPMBusy && CACurrentMediaTime() - gPMBusyAt > 3.0) {   // 保险：读面板卡住了 → 拿掉截图、放开
        gPMBusy = NO; gPMGen++;
        for (UIView *x in [tool.window.subviews copy]) if (x.tag == kWCGTagPlusCover) [x removeFromSuperview];
        WCGPMFallbackLog(@"busy timeout");
    }
    if (gPMBusy) return YES;   // 正在读面板：吞掉
    if (gPMOverlay) { WCGPMDismiss(YES); return YES; }
    if (gPMTool == tool && WCGPMPanelShown(gPMPanel)) return NO;   // 微信面板正开着（兜底打开的）：照旧让 ⊕ 收它
    if (gPMTool == tool && gPMItems.count && WCGPMItemsAlive()) { WCGPMShow(tool, plus); return YES; }
    @try { WCGPMHarvest(tool, sender, plus); } @catch (NSException *e) { gPMBusy = NO; WCGPMFallbackLog([NSString stringWithFormat:@"harvest EXC %@", e.reason]); return NO; }
    return YES;
}
static void WCGPMHitLog(NSString *via, NSString *sel) {
    WCGDiagOnChange([NSString stringWithFormat:@"plus menu hook hit via=%@", via], [NSString stringWithFormat:@"plus menu hook hit via=%@ sel=%@", via, sel ?: @"-"]);
}
// MMInputToolView -onAttachmentModeChangeButtonClicked: 钩子里调（0.1-4 的路；设备上没走到，留着：哪天微信走它也接得住）
BOOL WCGPlusMenuIntercept(UIView *tool, id sender) {
    if (gPMPass || !WCGPlusMenuEnabled() || !tool.window) return NO;
    UIView *plus = WCGPlusFind(tool, NULL);
    id ab = [tool respondsToSelector:@selector(attachmentButton)] ? [(MMInputToolView *)tool attachmentButton] : nil;
    BOOL isPlus = NO;
    if (sender && (sender == ab || sender == plus)) isPlus = YES;
    else if ([sender isKindOfClass:[UIView class]] && plus && ([(UIView *)sender isDescendantOfView:plus] || [plus isDescendantOfView:(UIView *)sender])) isPlus = YES;
    if (!isPlus) return NO;
    WCGPMHitLog(@"selector", @"onAttachmentModeChangeButtonClicked:");
    return WCGPMHandle(tool, plus ?: ([ab isKindOfClass:[UIView class]] ? ab : nil), sender);
}

// ---------------- 0.1-4b：认加号这个实例（点按手势 + sendAction） ----------------
@interface WCGPMTapTarget : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@end
static CFTimeInterval gPMLastTapAt = 0;
static NSString *WCGPMNativeDesc(UIView *tool, UIView *plus) {
    NSMutableArray *a = [NSMutableArray array];
    for (NSArray *pr in WCGPMCtlPairs(plus)) [a addObject:[NSString stringWithFormat:@"ctl:%@", pr[1]]];
    for (UIGestureRecognizer *g in WCGPMWeChatTaps(plus)) [a addObject:[@"gr:" stringByAppendingString:WCGPMGRAction(g)]];
    if ([tool respondsToSelector:@selector(onAttachmentModeChangeButtonClicked:)]) [a addObject:@"sel:onAttachmentModeChangeButtonClicked:"];
    return a.count ? [a componentsJoinedByString:@","] : @"-";
}
@implementation WCGPMTapTarget
+ (instancetype)shared { static WCGPMTapTarget *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGPMTapTarget new]; }); return s; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { return WCGPlusMenuEnabled(); }
- (void)plusTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded || !WCGPlusMenuEnabled()) return;
    UIView *plus = g.view;
    WCGWeakBox *box = objc_getAssociatedObject(plus, &kPMToolKey);
    UIView *tool = box.view;
    if (!tool || !tool.window) return;
    gPMLastTapAt = CACurrentMediaTime();
    WCGPMHitLog(@"tapGR", WCGPMNativeDesc(tool, plus));
    @try { WCGPMHandle(tool, plus, plus); } @catch (__unused NSException *e) {}
}
@end
static void WCGPMRestorePlus(UIView *plus) {
    if (!plus) return;
    for (UIGestureRecognizer *g in [plus.gestureRecognizers copy]) if (objc_getAssociatedObject(g, &kPMTapKey)) [plus removeGestureRecognizer:g];
    NSHashTable *dis = objc_getAssociatedObject(plus, &kPMDisabledKey);
    for (UIGestureRecognizer *g in dis) g.enabled = YES;
    objc_setAssociatedObject(plus, &kPMDisabledKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(plus, &kPMPlusMarkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [gPMTouchedPlus removeObject:plus];
}
static void WCGPMTapDump(UIView *tool, UIView *plus) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSMutableString *m = [NSMutableString stringWithFormat:@"plus tap dump plus=%@ ctl=", NSStringFromClass(object_getClass(plus))];
    if ([plus isKindOfClass:[UIControl class]]) {
        UIControl *c = (UIControl *)plus;
        NSUInteger k = 0;
        for (id t in c.allTargets) {
            for (int b = 0; b <= 13; b++) {
                NSArray *acts = [c actionsForTarget:t forControlEvent:(UIControlEvents)(1u << b)];
                for (NSString *a in acts) [m appendFormat:@"%@%@:%@@%d", k++ ? @"," : @"", NSStringFromClass(object_getClass(t)), a, b];
            }
        }
        if (!k) [m appendString:@"-"];
        [m appendFormat:@" events=0x%lx", (unsigned long)c.allControlEvents];
    } else [m appendString:@"(not UIControl)"];
    [m appendString:@" grs="];
    NSUInteger k = 0;
    for (UIGestureRecognizer *g in plus.gestureRecognizers) {
        [m appendFormat:@"%@%@%@ en=%d st=%ld dlg=%@ act=%@", k++ ? @" | " : @"", objc_getAssociatedObject(g, &kWCGPlusR21MarkKey) ? @"*" : @"", NSStringFromClass(object_getClass(g)), g.enabled, (long)g.state,
            g.delegate ? NSStringFromClass(object_getClass(g.delegate)) : @"-", WCGPMGRAction(g)];
    }
    [m appendFormat:@" toolSel=%d", [tool respondsToSelector:@selector(onAttachmentModeChangeButtonClicked:)]];
    WCGDiagLog(m);
}
// InputBar 找到 / 核对加号时调（WCGPlusEnsure：didMoveToWindow、聊天页出现、layoutSubviews 1 秒一次）
void WCGPlusMenuTapEnsure(UIView *tool, UIView *plus) {
    if (!plus || !tool) return;
    BOOL on = WCGPlusMenuEnabled();
    UIGestureRecognizer *ours = nil;
    for (UIGestureRecognizer *g in plus.gestureRecognizers) if (objc_getAssociatedObject(g, &kPMTapKey)) { ours = g; break; }
    if (!on) { if (ours || objc_getAssociatedObject(plus, &kPMDisabledKey)) WCGPMRestorePlus(plus); return; }
    WCGPMTapDump(tool, plus);   // 停用微信手势之前记（en= 是微信原样）
    WCGWeakBox *box = objc_getAssociatedObject(plus, &kPMToolKey);
    if (!box) { box = [WCGWeakBox new]; objc_setAssociatedObject(plus, &kPMToolKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (box.view != tool) box.view = tool;
    objc_setAssociatedObject(plus, &kPMPlusMarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!gPMTouchedPlus) gPMTouchedPlus = [NSHashTable weakObjectsHashTable];
    [gPMTouchedPlus addObject:plus];
    if (!ours) {
        UITapGestureRecognizer *t = [[UITapGestureRecognizer alloc] initWithTarget:[WCGPMTapTarget shared] action:@selector(plusTap:)];
        t.delegate = [WCGPMTapTarget shared];
        objc_setAssociatedObject(t, &kPMTapKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [plus addGestureRecognizer:t];
        WCGDiagOnChange([NSString stringWithFormat:@"plus menu tap install cls=%@", NSStringFromClass(object_getClass(plus))], nil);
    }
    NSHashTable *dis = objc_getAssociatedObject(plus, &kPMDisabledKey);
    for (UIGestureRecognizer *g in plus.gestureRecognizers) {
        if (![g isKindOfClass:[UITapGestureRecognizer class]] || objc_getAssociatedObject(g, &kPMTapKey) || objc_getAssociatedObject(g, &kWCGPlusR21MarkKey) || !g.enabled) continue;
        if (!dis) { dis = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(plus, &kPMDisabledKey, dis, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        [dis addObject:g];
        g.enabled = NO;
    }
}
void WCGPlusMenuDismissAll(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        WCGPMDismiss(NO);
        if (!WCGPlusMenuEnabled()) for (UIView *p in [gPMTouchedPlus.allObjects copy]) WCGPMRestorePlus(p);
    });
}

// 微信走 target-action 的话：抬手那一下发给加号的动作吞掉，改弹我们的菜单（我们的点按手势 0.3 秒内已经弹过就只吞）。按下 / 拖动等别的阶段照旧。
%hook UIControl
- (void)sendAction:(SEL)action to:(id)target forEvent:(UIEvent *)event {
    if (gPMPass2 || !WCGPlusMenuEnabled() || !objc_getAssociatedObject(self, &kPMPlusMarkKey)) { %orig; return; }
    @try {
        if ([NSStringFromClass(object_getClass(target)) hasPrefix:@"WCG"]) { %orig; return; }
        UITouch *t = event.allTouches.anyObject;
        BOOL up = !t || t.phase == UITouchPhaseEnded;
        if (!up) { %orig; return; }
        WCGWeakBox *box = objc_getAssociatedObject(self, &kPMToolKey);
        UIView *tool = box.view;
        if (!tool.window) { %orig; return; }
        WCGPMHitLog(@"sendAction", NSStringFromSelector(action));
        if (CACurrentMediaTime() - gPMLastTapAt > 0.3) { gPMLastTapAt = CACurrentMediaTime(); WCGPMHandle(tool, self, self); }
        return;
    } @catch (__unused NSException *e) {}
    %orig;
}
%end
