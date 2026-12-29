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
//   每项记：标题（项里最浅的短 UILabel）（0.1-4c：不再拿微信的图标，图标 = 按标题配的 SF Symbol，WCGPlusMenuSymbol）、
//   触发方式：collection / table delegate didSelect（indexPath）、项里有 target 的 UIControl sendActions、点按手势 WCGGRFireTargets。
//   读完 → 再调一次原方法收起面板（原来没开键盘就 resign），拿掉截图，弹我们的菜单。之后同一个输入栏直接弹（面板项的弱引用还在就不再读）。
// 点菜单项：收起菜单 → 按记下的方式触发微信自己的那一项（面板收着）；0.6 秒内什么都没发生（最上层页面 / 弹窗 / 窗口 / 键盘都没变）→ 兜底：打开微信原生面板，记原因。
//   读不到面板 / 项 < 3 → 兜底：原生面板就留着（这次就是微信原样），记原因。
// 诊断：`plus menu hook hit sender= isPlus=`（一次）、`plus menu dump …`（每个进程一次：面板链、项类、每项标题 / 类 / 触发方式 / 动作名）、
//   `plus menu harvest n= pages= kind= panel= collapsed=`（变了才记）、`plus menu tap title=… via=… [react=0|1]`（每次点，进程内最多 40 行）、`plus menu fallback why=…`（每种原因一次）。
// 0.1-4c：菜单改竖列表（一行一项：左 SF Symbol、右标题，46pt 行、细分隔线，最多露 6.5 行竖滚，⊕ 上方右对齐；弹簧 84 不变）。
// 0.1-4d：点 ⊕ 马上弹（保存的标题 WCGlowPlusMenuOrder 去掉隐藏项；从没读过 = 默认表 照片 / 拍摄 / 语音通话 / 位置 / 红包 / 礼物 / 转账 / 收藏 / 文件），
//   不再每个聊天第一次先开收微信面板。读面板挪到点菜单项时：已有活着的面板项 → 直接触发；没有 → 截图盖住、读面板、收起、再触发点的那一项（菜单层挪到截图上面照样缩回 ⊕）。
//   竖滚：整屏透明底层的点按只认菜单外面；行在 WCGPMScrollView 里（touchesShouldCancelInContentView: 一律 YES、delaysContentTouches YES）。
//   弹簧 84：从 ⊕ 长出来、收起缩回 ⊕（WCGGrowShow / WCGGrowHide，Common.xm）。
//   诊断：`plus menu open ms= src=saved|default n=`（≤30）、`plus menu tap title= via= ms= src=live|harvest react=`（≤40）、`plus item route title= cls= sel= …`（每个标题一次）、`plus api dump cls=…`（一次）。
// 0.1-4e：系统滚动条换自己的细条（3pt，离右 6pt，上下缩进到圆角以内，滚动时出现、停 0.8 秒淡出）；菜单外面一碰 = 收起 + 触摸照样落到下面（WCGPMPassView hitTest 返回 nil，
//   聊天列表同一下就能滚；⊕ 那块交给 ⊕）；同一聊天页记住滚动位置（离开聊天页清）；tag 84 + iOS 26 UIGlassContainerEffect = 菜单玻璃从 ⊕ 圆玻璃替身下面分出来 / 收起并回去；
//   ⊕ 按下 0.92；预读：菜单出来后同一拍里开 / 读 / 收微信面板（看不到），同一拍没建好再把 SelectAttachmentView 设透明等下一拍（不再截图盖住）；
//   长按截图发送（tag 86，src/PlusShot.xm）挂在菜单显示 / 收起 / 读面板时。
// 0.1-4f：替身 / 快照删掉，菜单玻璃直接进 ⊕ 圆玻璃所在的底栏常驻容器里真融合（见 WCGPMMorph 上面的说明）；不行 = 0.1-4d 长出 / 缩回。
#import "WCG.h"

static BOOL WCGPlusMenuRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyPlusMenu]; }
BOOL WCGPlusMenuEnabled(void) { WCG_PREF_CACHED(BOOL, WCGPlusMenuRead()); }

@interface WCGPlusItem : NSObject
@property (nonatomic, copy) NSString *title;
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
static NSArray<NSString *> *gPMShown = nil;      // 0.1-4d：菜单上真正显示的标题（保存的顺序 / 默认表，去掉隐藏项）
static NSString *gPMThenTitle = nil;             // 0.1-4d：点了菜单项、要先读面板 → 读完触发这一项
static CFTimeInterval gPMThenT0 = 0;
static char kPMSrcGlassHoldKey;                   // 0.1-4j 第 3 项：⊕ 后面我们的圆玻璃（弱），开 / 关 morph 前结束它的按下
static char kPMSrcKey;                           // 0.1-4d：菜单层上记 ⊕ 在菜单层坐标里的矩形（缩回去用）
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
static void WCGPMRunTitle(UIView *tool, NSString *title, CFTimeInterval t0);   // 0.1-4i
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
static NSHashTable *gPMHiddenPanels;
static CGFloat WCGPMAlpha(UIView *x) { return [gPMHiddenPanels containsObject:x] ? 1 : x.alpha; }   // 0.1-4e：我们为读面板设的透明当 1
static BOOL WCGPMVisibleChain(UIView *v) {
    if (!v.window) return NO;
    for (UIView *x = v; x; x = x.superview) if (x.hidden || WCGPMAlpha(x) < 0.01) return NO;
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
            if (x.hidden || WCGPMAlpha(x) < 0.01 || x.tag == kWCGTagPlusCover || x.tag == kWCGTagPlusMenu || x.tag == kWCGTagBottomGlassCtr) continue;   // 0.1-4f：融合时菜单玻璃在底栏容器里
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
            [m appendFormat:@" | %@ %@ kind=%@ act=%@", it.title, tv ? NSStringFromClass(object_getClass(tv)) : (it.cv ? @"cell" : @"-"), it.kind, tv ? WCGPMActionsOf(tv) : (it.ip ? [NSString stringWithFormat:@"ip=%ld.%ld", (long)it.ip.section, (long)it.ip.item] : @"-")];
        }
        gPMDumpPending = m;
    }
    return uniq;
}
// 0.1-4d：一次性 `plus api dump`：聊天页类（BaseMsgContentViewController + 实际类）、MMInputToolView（+ 实际类）、面板 delegate / dataSource、
//   项的 target 类里，名字含 Album|Photo|Camera|Location|Transfer|RedPacket|Hongbao|Voip|VoIP|Favorite|Fav|File|Card|Gift|Attachment|Tool 的方法名
//   （只读名字，不调用）。每个类往上到 UI* / NS* 为止（≤4 层），一类一行（太长分行）。
static void WCGPMApiDump(UIViewController *chat, UIView *tool, NSArray<WCGPlusItem *> *items) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSMutableArray *classes = [NSMutableArray array];
    void (^add)(Class) = ^(Class c) { if (c && ![classes containsObject:c]) [classes addObject:c]; };
    add(NSClassFromString(@"BaseMsgContentViewController"));
    if (chat) add(object_getClass(chat));
    add(NSClassFromString(@"MMInputToolView"));
    if (tool) add(object_getClass(tool));
    for (WCGPlusItem *it in items) {
        if (it.cv) { if (it.cv.delegate) add(object_getClass(it.cv.delegate)); if (it.cv.dataSource) add(object_getClass(it.cv.dataSource)); }
        if (it.tv) { if (it.tv.delegate) add(object_getClass(it.tv.delegate)); if (it.tv.dataSource) add(object_getClass(it.tv.dataSource)); }
        if ([it.view isKindOfClass:[UIControl class]]) for (id t in ((UIControl *)it.view).allTargets) add(object_getClass(t));
    }
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"Album|Photo|Camera|Location|Transfer|RedPacket|Hongbao|Voip|VoIP|Favorite|Fav|File|Card|Gift|Attachment|Tool" options:0 error:nil];
    for (Class top in classes) {
        if (class_isMetaClass(top)) continue;
        NSMutableArray *names = [NSMutableArray array];
        NSMutableArray *chain = [NSMutableArray array];
        Class c = top;
        for (int lv = 0; c && lv < 4; lv++, c = class_getSuperclass(c)) {
            NSString *cn = NSStringFromClass(c);
            if ([cn hasPrefix:@"UI"] || [cn hasPrefix:@"NS"] || [cn hasPrefix:@"_"]) break;
            [chain addObject:cn];
            for (int meta = 0; meta < 2; meta++) {
                unsigned int n = 0;
                Method *ms = class_copyMethodList(meta ? object_getClass(c) : c, &n);
                for (unsigned int i = 0; i < n; i++) {
                    NSString *mn = NSStringFromSelector(method_getName(ms[i]));
                    if (![re firstMatchInString:mn options:0 range:NSMakeRange(0, mn.length)]) continue;
                    NSString *e = meta ? [@"+" stringByAppendingString:mn] : mn;
                    if (![names containsObject:e]) [names addObject:e];
                }
                if (ms) free(ms);
            }
        }
        if (!chain.count) chain = [NSMutableArray arrayWithObject:NSStringFromClass(top)];
        NSString *head = [NSString stringWithFormat:@"plus api dump cls=%@ n=%lu:", [chain componentsJoinedByString:@"<"], (unsigned long)names.count];
        NSMutableString *line = [head mutableCopy];
        for (NSString *mn in names) {
            if (line.length + mn.length > 3000) { WCGDiagLog(line); line = [NSMutableString stringWithFormat:@"plus api dump cls=%@ cont:", NSStringFromClass(top)]; }
            [line appendFormat:@" %@", mn];
        }
        WCGDiagLog(line);
    }
}

// ---------------- 0.1-4c：标题 → SF Symbol（菜单和设置子页「加号菜单项目」共用；不再用微信面板的图） ----------------
// 包含匹配，具体的在前（视频通话 先于 通话、语音输入 先于 语音…、群收款 / 群待办 / 群工具 各自）。没对上 / 系统没有这个符号 → square.grid.2x2，
// 每个标题记一次 `plus menu nosym title=… [sym=…]`。
NSString *WCGPlusMenuSymbolName(NSString *title) {
    static NSArray<NSArray<NSString *> *> *map = nil;
    if (!map) map = @[
        @[@"语音输入", @"mic"], @[@"输入法", @"mic"], @[@"视频通话", @"video"], @[@"通话", @"phone"],
        @[@"照片", @"photo.on.rectangle"], @[@"相册", @"photo.on.rectangle"], @[@"拍摄", @"camera"], @[@"位置", @"location"],
        @[@"红包", @"envelope"], @[@"礼物", @"gift"], @[@"转账", @"arrow.left.arrow.right"], @[@"小微", @"sparkles"],
        @[@"收藏", @"star"], @[@"群工具", @"wrench.and.screwdriver"], @[@"接龙", @"list.number"], @[@"名片", @"person.crop.rectangle"],
        @[@"文件", @"doc"], @[@"音乐", @"music.note"], @[@"卡券", @"ticket"], @[@"直播", @"dot.radiowaves.left.and.right"],
        @[@"投票", @"chart.bar"], @[@"待办", @"checklist"], @[@"拼单", @"cart"], @[@"收款", @"creditcard"],
    ];
    if (!title.length) return nil;
    for (NSArray<NSString *> *pr in map) if ([title rangeOfString:pr[0]].location != NSNotFound) return pr[1];
    return nil;
}
UIImage *WCGPlusMenuSymbol(NSString *title, CGFloat pointSize) {
    static NSMutableSet *logged = nil;
    static NSCache *cache = nil;
    if (!cache) cache = [NSCache new];
    NSString *ck = [NSString stringWithFormat:@"%@|%.1f", title ?: @"", pointSize];
    UIImage *hit = [cache objectForKey:ck];
    if (hit) return hit;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightMedium];
    NSString *name = WCGPlusMenuSymbolName(title);
    UIImage *img = name ? [UIImage systemImageNamed:name withConfiguration:cfg] : nil;
    if (!img) {
        if (!logged) logged = [NSMutableSet set];
        if (title.length && ![logged containsObject:title]) {
            [logged addObject:title];
            WCGDiagLog(name ? [NSString stringWithFormat:@"plus menu nosym title=%@ sym=%@", title, name] : [NSString stringWithFormat:@"plus menu nosym title=%@", title]);
        }
        img = [UIImage systemImageNamed:@"square.grid.2x2" withConfiguration:cfg];
    }
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (img) [cache setObject:img forKey:ck];
    return img;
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
// 读到面板后：保存的顺序 + 新项追加在后面（变了才存；0.1-4d：显示列表改由 WCGPMDisplayTitles 按标题出）
static void WCGPMSaveHarvestOrder(NSArray<WCGPlusItem *> *items) {
    NSArray *saved = WCGPlusMenuSavedOrder();
    NSMutableArray *order = [saved mutableCopy];
    for (WCGPlusItem *it in items) if (it.title.length && ![order containsObject:it.title]) [order addObject:it.title];
    if (![order isEqualToArray:saved]) { WCGPlusMenuSaveOrder(order, nil); WCGDiagLog([NSString stringWithFormat:@"plus menu order saved n=%lu new=%lu", (unsigned long)order.count, (unsigned long)(order.count - saved.count)]); }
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
@interface WCGPMTarget : NSObject <UIGestureRecognizerDelegate, UIScrollViewDelegate>
+ (instancetype)shared;
@property (nonatomic, weak) UIView *tool;
@end
// 0.1-4e 第 2 项：自己画的细滚动条（3pt 圆角，离右边 6pt，上下都缩进到圆角以内，跟浅深色走；滚动时出现，停 0.8 秒淡出）。系统滚动条关掉
@interface WCGPMScrollView : UIScrollView
@property (nonatomic, weak) UIView *wcgInd;
@property (nonatomic) NSUInteger wcgIndGen;
- (void)wcgIndUpdate;
- (void)wcgIndFlash;
@end
@implementation WCGPMScrollView
- (BOOL)touchesShouldCancelInContentView:(UIView *)view { return YES; }   // 0.1-4d：按在行（UIButton）上也能拖
- (void)wcgIndUpdate {
    UIView *ind = self.wcgInd;
    if (!ind) return;
    CGFloat H = self.bounds.size.height, CH = self.contentSize.height;
    if (CH <= H + 0.5 || H < 40) { ind.hidden = YES; return; }
    ind.hidden = NO;
    const CGFloat inset = 28, w = 3, right = 6;   // 卡片圆角 24：上下缩进 28（在圆角以内）
    CGFloat track = MAX(H - inset * 2, 24);
    CGFloat th = MAX(28, track * H / CH);
    CGFloat maxOff = MAX(CH - H, 1);
    CGFloat off = self.contentOffset.y + self.adjustedContentInset.top;
    CGFloat p = off / maxOff, over = 0;
    if (p < 0) { over = -off; p = 0; } else if (p > 1) { over = off - maxOff; p = 1; }
    CGFloat h = MAX(8, th - over);   // 拉过头：缩短
    CGFloat y = inset + (track - th) * p + (p >= 1 ? th - h : 0);
    CGRect f = self.frame;
    ind.frame = CGRectMake(CGRectGetMaxX(f) - right - w, f.origin.y + y, w, h);
    ind.layer.cornerRadius = w / 2.0;
}
- (void)wcgIndFlash {
    UIView *ind = self.wcgInd;
    if (!ind) return;
    [self wcgIndUpdate];
    if (ind.hidden) return;
    NSUInteger gen = ++self.wcgIndGen;
    if (ind.alpha < 1) [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ ind.alpha = 1; } completion:nil];
    __weak WCGPMScrollView *ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        WCGPMScrollView *s = ws;
        if (!s || s.wcgIndGen != gen || s.isTracking || s.isDecelerating) return;
        [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ s.wcgInd.alpha = 0; } completion:nil];
    });
}
@end
// 0.1-4f 第 1 项：⊕ 菜单真玻璃融合（tag 84 开、iOS 26 有 UIGlassContainerEffect、⊕ 后面我们的圆玻璃 9473 在底栏常驻容器 9478 里）：
//   不再做替身 / 快照。菜单玻璃直接放进 ⊕ 圆玻璃所在的那个容器（插在圆玻璃下面），从圆玻璃那块长到菜单位置（像从 ⊕ 下面分出来），
//   收起时缩回圆玻璃那块并入、化掉。菜单伸出输入栏：WCGFusionOpen 解开容器 → 聊天页这一串的裁剪、扩容器、淡掉盖在菜单上的兄弟视图（关时换回）；
//   触摸：整屏透明层（WCGPMPassView）先把落在菜单玻璃里的点直接交给菜单玻璃的 hitTest（输入栏的 pointInside 管不到 bounds 外面）。
//   任何一步不行（没容器 / 没圆玻璃 / 有遮罩）→ 记原因，退回 0.1-4d 的长出 / 缩回（菜单在整屏层里，没有替身）。
//   诊断（每种一次）：`menu morph real type=plus container=0|1 clip_fixed= fallback=`。
@interface WCGPMMorph : NSObject
@property (nonatomic, weak) UIVisualEffectView *menuGlass;
@property (nonatomic, weak) UIView *srcGlass, *content, *ind;
@property (nonatomic, strong) WCGFusion *fusion;
@property (nonatomic) CGRect src, fin;
@property (nonatomic) BOOL sysSpring;          // 0.1-4o 第 1 项：系统式弹簧（容器里融合 / 分离）
@property (nonatomic, weak) UIView *plus;
@end
@implementation WCGPMMorph
@end
static char kPMMorphKey, kPMSVKey, kPMChatViewKey, kPMOffsetKey;
static const CGFloat kPMRadius = 24;
static BOOL WCGPMIsMenuPart(UIView *x) { return x.tag == 1 || x.tag == kWCGTagShotBubble || x.tag == kWCGTagShotOrig; }
// 0.1-4n：⊕ 系统式动画期间真 ⊕（圆玻璃 9473 + 微信 ⊕ 按钮）藏起来（alpha 0），谁藏的（owner：我们的菜单层 / 系统菜单宿主）收好时换回；
//   过期（deadline）/ owner 没了 / ⊕ 出窗口 = 看门狗换回。`plus sysanim restore why=`（≤5）
static __weak UIView *gPMHidPlus = nil, *gPMHidGlass = nil, *gPMHidOwner = nil;
static CGFloat gPMHidPlusA = 1, gPMHidGlassA = 1;
static CFTimeInterval gPMHidDeadline = 0;
static BOOL gPMHidWatch = NO;
static int gPMRestoreLogN = 0;
static CFTimeInterval gPMCloseEndAt = 0;   // 我们的菜单系统式收起预计播完的时刻（点项兜底截图等它）
static void WCGPMPlusRestore(NSString *why) {
    UIView *p = gPMHidPlus, *g = gPMHidGlass;
    BOOL had = p || g;
    gPMHidPlus = nil; gPMHidGlass = nil; gPMHidOwner = nil; gPMHidDeadline = 0;
    if (!had) return;
    [UIView performWithoutAnimation:^{
        if (p) p.alpha = gPMHidPlusA;
        if (g) { g.alpha = gPMHidGlassA; if (g.hidden && p && !p.hidden && p.alpha >= 0.01) g.hidden = NO; }
    }];
    if (gPMRestoreLogN++ < 5) WCGDiagLog([NSString stringWithFormat:@"plus sysanim restore why=%@", why ?: @"-"]);
}
static void WCGPMPlusRestoreFor(UIView *owner, NSString *why) {
    if (!gPMHidPlus && !gPMHidGlass) return;
    UIView *o = gPMHidOwner;
    if (o && owner && o != owner) return;   // 已经换给新的 owner（快速再开）：不动
    WCGPMPlusRestore(why);
}
static void WCGPMHidWatchTick(void) {
    if (!gPMHidPlus && !gPMHidGlass) { gPMHidWatch = NO; return; }
    UIView *p = gPMHidPlus, *o = gPMHidOwner;
    NSString *why = nil;
    if (!o || !o.window) why = @"safety-owner";
    else if (!p || !p.window) why = @"safety-window";
    else if (CACurrentMediaTime() > gPMHidDeadline) why = @"safety-timeout";
    if (why) { gPMHidWatch = NO; WCGPMPlusRestore(why); return; }
    [UIView performWithoutAnimation:^{ if (p.alpha > 0.001) p.alpha = 0; UIView *g = gPMHidGlass; if (g.alpha > 0.001) g.alpha = 0; }];   // 别人设回来了：再藏
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMHidWatchTick(); });
}
static void WCGPMPlusHideEx(UIView *plus, UIView *owner, CFTimeInterval ttl, BOOL glassToo, CFTimeInterval fade);
static void WCGPMPlusHide(UIView *plus, UIView *owner, CFTimeInterval ttl) { WCGPMPlusHideEx(plus, owner, ttl, YES, 0); }
// 0.1-4o 第 1 项：glassToo = NO → 只藏 ⊕ 图标（圆玻璃留着、和菜单玻璃在容器里融合）；fade > 0 = 图标淡掉
static void WCGPMPlusHideEx(UIView *plus, UIView *owner, CFTimeInterval ttl, BOOL glassToo, CFTimeInterval fade) {
    if (!plus || !owner) return;
    UIView *g = glassToo ? WCGInputGlassFor(plus) : nil;
    if (g && g.tag != kWCGTagInputBtnGlass) g = nil;
    if (gPMHidPlus && gPMHidPlus != plus) WCGPMPlusRestore(@"switch");
    if (gPMHidPlus != plus) { gPMHidPlusA = plus.alpha >= 0.01 ? plus.alpha : 1; gPMHidGlassA = (g && g.alpha >= 0.01) ? g.alpha : 1; }
    gPMHidPlus = plus; gPMHidGlass = g; gPMHidOwner = owner;
    gPMHidDeadline = CACurrentMediaTime() + ttl;
    if (fade > 0) {
        [UIView performWithoutAnimation:^{ if (g) g.alpha = 0; }];
        [UIView animateWithDuration:fade delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{ plus.alpha = 0; } completion:nil];
    } else [UIView performWithoutAnimation:^{ plus.alpha = 0; if (g) g.alpha = 0; }];
    if (!gPMHidWatch) { gPMHidWatch = YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMHidWatchTick(); }); }
}
// 0.1-4o 第 1 项：收起时 ⊕ 图标淡回来（delay 秒后、dur 秒）；状态马上清（看门狗不再藏）
static void WCGPMPlusRestoreFade(UIView *owner, CFTimeInterval delay, CFTimeInterval dur, NSString *why) {
    UIView *o = gPMHidOwner;
    if (!gPMHidPlus && !gPMHidGlass) return;
    if (o && owner && o != owner) return;
    UIView *p = gPMHidPlus, *g = gPMHidGlass;
    CGFloat pa = gPMHidPlusA, ga = gPMHidGlassA;
    gPMHidPlus = nil; gPMHidGlass = nil; gPMHidOwner = nil; gPMHidDeadline = 0;
    [UIView animateWithDuration:dur delay:delay options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        if (p) p.alpha = pa;
        if (g) g.alpha = ga;
    } completion:nil];
    if (gPMRestoreLogN++ < 5) WCGDiagLog([NSString stringWithFormat:@"plus sysanim restore why=%@", why ?: @"-"]);
}
static void WCGPMPlusHideExtend(UIView *owner, CFTimeInterval ttl) { if (gPMHidOwner && gPMHidOwner == owner) gPMHidDeadline = CACurrentMediaTime() + ttl; }
// ⊕ 图标快照（藏之前拍；按钮自己的 transform / alpha 不算）；拍不到 = SF Symbol
static UIImage *gPMLastSym = nil;
static UIImage *WCGPMPlusSnap(UIView *plus, BOOL *sfOut) {
    UIImage *img = nil;
    if (plus && plus == gPMHidPlus && gPMLastSym) { if (sfOut) *sfOut = NO; return gPMLastSym; }   // 还藏着（快速再开）：用上次拍的
    if (plus && plus.bounds.size.width >= 1 && plus.bounds.size.height >= 1) {
        @try {
            UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:plus.bounds.size];
            img = [r imageWithActions:^(UIGraphicsImageRendererContext *c) { [plus.layer renderInContext:c.CGContext]; }];
        } @catch (__unused NSException *e) { img = nil; }
    }
    if (sfOut) *sfOut = (img == nil);
    if (img) gPMLastSym = img;
    if (!img) img = [[UIImage systemImageNamed:@"plus.circle" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightRegular]] imageWithTintColor:[UIColor labelColor] renderingMode:UIImageRenderingModeAlwaysOriginal];
    return img;
}
// ⊕ 图标视图：放在来源矩形 src（root 坐标）里 ⊕ 原来的位置；host = 要放进去的视图（frame 在 root 坐标里 = hostFrame）
static UIImageView *WCGPMPlusSymView(UIImage *img, UIView *plus, UIView *root, CGRect hostFrame) {
    if (!img) return nil;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.userInteractionEnabled = NO;
    iv.contentMode = UIViewContentModeCenter;
    CGSize z = (plus && plus.bounds.size.width >= 1) ? plus.bounds.size : img.size;
    CGPoint c = (plus && plus.superview && plus.window) ? [plus.superview convertPoint:plus.center toView:root] : CGPointMake(CGRectGetMidX(hostFrame), CGRectGetMidY(hostFrame));
    iv.bounds = CGRectMake(0, 0, z.width, z.height);
    iv.center = CGPointMake(c.x - hostFrame.origin.x, c.y - hostFrame.origin.y);
    return iv;
}
// 0.1-4n：我们的菜单系统式开 / 关（tag 88 关时）：卡片从 ⊕ 圆玻璃那块（同 frame / 圆角）弹簧长到菜单，⊕ 图标淡掉；内容从模糊 + 0.85 变清楚
@interface WCGPMSysAnim : NSObject
@property (nonatomic, weak) UIView *card, *content, *ind;
@property (nonatomic, weak) UIVisualEffectView *glass;
@property (nonatomic, strong) UIViewPropertyAnimator *anim;
@property (nonatomic, strong) UIImage *sym;
@property (nonatomic, weak) UIView *plus;
@property (nonatomic) CGRect src, fin, symHost;
@end
@implementation WCGPMSysAnim
@end
static char kPMSysAnimKey;
static int gPMSysAnimLogN = 0;
static UIVisualEffectView *WCGPMBlurOverlay(UIVisualEffectView *glass, BOOL blurred) {
    UIVisualEffectView *b = [[UIVisualEffectView alloc] initWithEffect:blurred ? [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial] : nil];
    b.frame = glass.contentView.bounds;
    b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    b.userInteractionEnabled = NO;
    [glass.contentView addSubview:b];
    return b;
}
static void WCGPMSysAnimOpen(UIView *ov, WCGPMSysAnim *sa) {
    UIView *card = sa.card, *content = sa.content;
    UIVisualEffectView *glass = sa.glass;
    if (!card || !glass) [NSException raise:@"WCGPMSysAnim" format:@"nocard"];
    UIVisualEffectView *blur = WCGPMBlurOverlay(glass, YES);
    UIImageView *sym = WCGPMPlusSymView(sa.sym, sa.plus, card.superview, sa.src);
    CGRect src = sa.src, fin = sa.fin;
    [UIView performWithoutAnimation:^{
        [card.layer removeAllAnimations];
        card.transform = CGAffineTransformIdentity;
        card.frame = src;
        card.alpha = 1;
        glass.layer.cornerRadius = MIN(src.size.width, src.size.height) / 2.0;
        content.alpha = 0;
        content.transform = CGAffineTransformMakeScale(0.85, 0.85);
        sa.ind.alpha = 0;
        if (sym) { sym.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin; [card addSubview:sym]; }
        [card layoutIfNeeded];
    }];
    __weak UIView *wc = card, *wct = content, *wov = ov;
    __weak UIVisualEffectView *wg = glass, *wb = blur;
    __weak UIImageView *ws = sym;
    __weak WCGPMSysAnim *wsa = sa;
    dispatch_async(dispatch_get_main_queue(), ^{   // 来源那一帧先提交
        UIView *c = wc, *ct = wct; UIVisualEffectView *g = wg, *b = wb; UIImageView *s = ws; WCGPMSysAnim *a = wsa;
        if (!c.superview || !a || !wov.superview || !g) { [b removeFromSuperview]; [s removeFromSuperview]; return; }
        UIViewPropertyAnimator *pa = [[UIViewPropertyAnimator alloc] initWithDuration:0.45 timingParameters:[[UISpringTimingParameters alloc] initWithDampingRatio:0.78]];
        pa.interruptible = YES;
        pa.userInteractionEnabled = YES;
        [pa addAnimations:^{ c.frame = fin; g.layer.cornerRadius = kPMRadius; [c layoutIfNeeded]; }];
        [pa addCompletion:^(__unused UIViewAnimatingPosition pos) { WCGPMSysAnim *a2 = wsa; if (a2.anim == pa) a2.anim = nil; }];
        a.anim = pa;
        [pa startAnimation];
        [UIView animateWithDuration:0.14 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{ s.alpha = 0; s.transform = CGAffineTransformMakeScale(0.6, 0.6); } completion:^(__unused BOOL f) { [s removeFromSuperview]; }];
        [UIView animateWithDuration:0.34 delay:0.05 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
            ct.alpha = 1; ct.transform = CGAffineTransformIdentity; b.effect = nil;
        } completion:^(__unused BOOL f) { [b removeFromSuperview]; }];
    });
    if (gPMSysAnimLogN++ < 10) WCGDiagLog([NSString stringWithFormat:@"plus sysanim open src=%@ to=%@", NSStringFromCGRect(src), NSStringFromCGRect(fin)]);
}
static void WCGPMSysAnimClose(UIView *ov, WCGPMSysAnim *sa) {
    UIView *card = sa.card, *content = sa.content;
    UIVisualEffectView *glass = sa.glass;
    if (!card.superview || !glass) [NSException raise:@"WCGPMSysAnim" format:@"nocard"];
    if (sa.anim) { UIViewPropertyAnimator *pa = sa.anim; sa.anim = nil; if (pa.state == UIViewAnimatingStateActive) { [pa stopAnimation:NO]; [pa finishAnimationAtPosition:UIViewAnimatingPositionCurrent]; } }
    for (UIView *x in [glass.contentView.subviews copy]) if (x != content && x != sa.ind && [x isKindOfClass:[UIVisualEffectView class]]) [x removeFromSuperview];   // 开的模糊层还在
    UIVisualEffectView *blur = WCGPMBlurOverlay(glass, NO);
    UIImageView *sym = WCGPMPlusSymView(sa.sym, sa.plus, card.superview, sa.src);
    CGRect cur = card.frame;   // 停掉开的动画后模型值 = 当前
    if (sym) {
        [UIView performWithoutAnimation:^{
            sym.center = CGPointMake(sym.center.x + (cur.size.width - sa.src.size.width), sym.center.y + (cur.size.height - sa.src.size.height));   // 贴右下：缩回 src 时正好落在 ⊕ 原位
            sym.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
            sym.alpha = 0; sym.transform = CGAffineTransformMakeScale(0.6, 0.6);
            [card addSubview:sym];
        }];
    }
    CGRect src = sa.src;
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn animations:^{
        content.alpha = 0; content.transform = CGAffineTransformMakeScale(0.85, 0.85); sa.ind.alpha = 0;
        blur.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
        for (UIView *x in ov.subviews) if (x.tag == kWCGTagShotBubble || x.tag == kWCGTagShotOrig) x.alpha = 0;
    } completion:nil];
    [UIView animateWithDuration:0.16 delay:0.2 options:UIViewAnimationOptionCurveEaseOut animations:^{ sym.alpha = 1; sym.transform = CGAffineTransformIdentity; } completion:nil];
    UIViewPropertyAnimator *pa = [[UIViewPropertyAnimator alloc] initWithDuration:0.38 timingParameters:[[UISpringTimingParameters alloc] initWithDampingRatio:0.92]];
    [pa addAnimations:^{ card.frame = src; glass.layer.cornerRadius = MIN(src.size.width, src.size.height) / 2.0; [card layoutIfNeeded]; }];
    __weak UIView *wov = ov;
    [pa addCompletion:^(__unused UIViewAnimatingPosition pos) {
        UIView *o = wov;
        [UIView performWithoutAnimation:^{ WCGPMPlusRestoreFor(o, @"close"); [o removeFromSuperview]; }];   // 同一拍：真 ⊕ 出来、替身拿掉（不闪）
    }];
    sa.anim = pa;
    [pa startAnimation];
    gPMCloseEndAt = CACurrentMediaTime() + 0.4;
    WCGPMPlusHideExtend(ov, 1.5);
    if (gPMSysAnimLogN++ < 10) WCGDiagLog(@"plus sysanim close");
}
// 0.1-4e 第 4 项：整屏透明底层：菜单（和截图气泡）里照常；⊕ 那块交给 ⊕（再点 = 收起）；别处 = 安排收起 + 返回 nil，触摸直接落到下面（聊天列表同一下就能滚）
@interface WCGPMPassView : UIView
@property (nonatomic) CGRect wcgSrc;
@property (nonatomic) BOOL wcgDismissing;
@property (nonatomic, weak) UIView *wcgFwd;   // 0.1-4f：融合模式的菜单玻璃（在底栏容器里，不在这一层下面）
@property (nonatomic) BOOL wcgSysAnim;        // 0.1-4n：系统式动画（真 ⊕ 藏着：⊕ 那块我们自己接 = 收起）
@end
static void WCGPMDismiss(BOOL animated);
static void WCGPMRealTeardown(UIView *ov);
@implementation WCGPMPassView
- (void)willMoveToSuperview:(UIView *)ns {
    [super willMoveToSuperview:ns];
    if (!ns) { @try { WCGPMRealTeardown(self); } @catch (__unused NSException *e) {} }   // 0.1-4f：不管怎么拿掉，菜单玻璃 / 裁剪 / 淡掉的视图都换回
}
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    if (!self.userInteractionEnabled || self.hidden || self.alpha < 0.01) return nil;
    UIView *fw = self.wcgFwd;
    if (fw.window && !fw.hidden && fw.userInteractionEnabled) {
        CGPoint q = [self convertPoint:p toView:fw];
        if ([fw pointInside:q withEvent:e]) {
            UIView *fh = [fw hitTest:q withEvent:e];
            if (fh) return fh;
        }
    }
    UIView *h = [super hitTest:p withEvent:e];
    for (UIView *x = h; x && x != self; x = x.superview) if (WCGPMIsMenuPart(x)) return h;
    if (CGRectContainsPoint(CGRectInset(self.wcgSrc, -6, -6), p)) {
        if (!self.wcgSysAnim) return nil;
        if (e && e.type == UIEventTypeTouches && !self.wcgDismissing) {   // 0.1-4n：真 ⊕ 藏着（alpha 0 收不到）：这里吞掉并收起
            self.wcgDismissing = YES;
            __weak WCGPMPassView *ws = self;
            dispatch_async(dispatch_get_main_queue(), ^{ WCGPMPassView *s = ws; if (s && gPMOverlay == s) WCGPMDismiss(YES); });
        }
        return self;
    }
    if (e && e.type == UIEventTypeTouches && !self.wcgDismissing) {
        self.wcgDismissing = YES;
        __weak WCGPMPassView *ws = self;
        dispatch_async(dispatch_get_main_queue(), ^{ WCGPMPassView *s = ws; if (s && gPMOverlay == s) WCGPMDismiss(YES); });
        static int n = 0;
        if (n++ < 3) WCGDiagLog([NSString stringWithFormat:@"plus menu outside pass pt=%@", NSStringFromCGPoint(p)]);
    }
    return nil;
}
@end
// 0.1-4e 第 5 项：同一个聊天页（同一个实例）里记住 ⊕ 菜单滚到哪；离开聊天页（输入栏出窗口且聊天页已不在导航栈里）清掉
static void WCGPMSaveOffset(UIView *ov) {
    UIScrollView *sv = objc_getAssociatedObject(ov, &kPMSVKey);
    WCGWeakBox *cb = objc_getAssociatedObject(ov, &kPMChatViewKey);
    if (!sv || !cb.view) return;
    objc_setAssociatedObject(cb.view, &kPMOffsetKey, [NSValue valueWithCGPoint:sv.contentOffset], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
void WCGPlusMenuToolLeft(UIView *tool) {
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    if (![chat isKindOfClass:[UIViewController class]] || !chat.isViewLoaded) return;
    UINavigationController *nav = chat.navigationController;
    if (nav && [nav.viewControllers containsObject:chat]) return;   // 只是被盖住（推了别的页）：留着
    if (objc_getAssociatedObject(chat.view, &kPMOffsetKey)) { objc_setAssociatedObject(chat.view, &kPMOffsetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); WCGDiagOnChange(@"plus menu offset cleared", nil); }
    if (gPMOverlay && [gPMOverlay isDescendantOfView:chat.view]) WCGPMDismiss(NO);
}
static __weak UIView *gPMFusionOv = nil;   // 0.1-4f：还拿着融合的菜单层（收起动画中也算）
static void WCGPMRealTeardown(UIView *ov) {
    WCGPMMorph *m = objc_getAssociatedObject(ov, &kPMMorphKey);
    if (gPMFusionOv == ov) gPMFusionOv = nil;
    WCGPMPlusRestoreFor(ov, @"teardown");   // 0.1-4n：不管怎么拿掉，真 ⊕ 换回
    if (!m.fusion) return;
    WCGFusion *fu = m.fusion;
    m.fusion = nil;
    [m.menuGlass removeFromSuperview];
    WCGFusionClose(fu);
}
// ================= 0.1-4o 第 1 项：⊕ 面板系统式弹簧（tag 88 关）=================
// 面板玻璃（UIGlassEffect）放进 ⊕ 圆玻璃所在的同一个 UIGlassContainerEffect（底栏常驻容器 9478，0.1-4f WCGFusionOpen），
//   起点 = ⊕ 圆玻璃的 frame / 圆角（两块重叠 = 一块），系统玻璃按 frame 动画自己融合 / 分离。弹簧用 UIKit 自己的
//   +[UIView animateWithSpringDuration:bounce:initialSpringVelocity:delay:options:animations:completion:]（iOS 17+，运行时核对；没有 = 阻尼弹簧）。
//   开：0.5 秒 bounce 0.3；高度先走（第一段只改 y / 高）、宽度晚 0.04 秒（第二段改 x / 宽）——UIKit 动画是叠加的，两段各自的弹簧相加 = 橡皮筋拉出来，锚在 ⊕（右下）。
//   内容：模糊 + 0.85 + 透明 → 跟着弹簧变清楚。⊕ 图标淡掉，⊕ 圆玻璃留着（融合）。
//   关：反过来（0.38 秒 bounce 0.15，宽先收、高晚 0.03 秒），并回 ⊕ 圆玻璃，⊕ 图标淡回来；化掉后拿掉、容器换回。
//   任何一步抛异常 / 没容器 → 0.1-4n 的 sysanim（卡片在整屏层里）。`plus spring open src= to= ctr=1|0`、`plus spring close`（≤10）
static int gPMSpringLogN = 0;
static void WCGPMSpring(NSTimeInterval dur, CGFloat bounce, NSTimeInterval delay, void (^anims)(void), void (^done)(BOOL)) {
    UIViewAnimationOptions o = UIViewAnimationOptionAllowUserInteraction;   // 不 BeginFromCurrentState：保持叠加（两段弹簧相加）
    static int avail = -1;
    SEL s = NSSelectorFromString(@"animateWithSpringDuration:bounce:initialSpringVelocity:delay:options:animations:completion:");
    if (avail < 0) avail = [UIView respondsToSelector:s] ? 1 : 0;
    if (avail == 1) {
        @try {
            ((void (*)(id, SEL, NSTimeInterval, CGFloat, CGFloat, NSTimeInterval, UIViewAnimationOptions, void (^)(void), void (^)(BOOL)))objc_msgSend)([UIView class], s, dur, bounce, 0.0, delay, o, anims, done);
            return;
        } @catch (__unused NSException *e) { avail = 0; }
    }
    [UIView animateWithDuration:dur delay:delay usingSpringWithDamping:MAX(0.3, 1.0 - bounce) initialSpringVelocity:0 options:o animations:anims completion:done];
}
static void WCGPMSpringOpen(UIView *ov, WCGPMMorph *m) {
    UIVisualEffectView *g = m.menuGlass;
    UIView *ct = m.content, *ind = m.ind;
    if (!g.superview || !ov.superview) [NSException raise:@"WCGPMSpring" format:@"noglass"];
    CGRect src = m.src, fin = m.fin;
    if (CGRectIsEmpty(src) || CGRectIsEmpty(fin)) [NSException raise:@"WCGPMSpring" format:@"rect"];
    UIVisualEffectView *blur = WCGPMBlurOverlay(g, YES);
    [UIView performWithoutAnimation:^{
        [g.layer removeAllAnimations];
        g.transform = CGAffineTransformIdentity;
        g.frame = src;
        g.layer.cornerRadius = MIN(src.size.width, src.size.height) / 2.0;
        g.alpha = 1;
        ct.alpha = 0;
        ct.transform = CGAffineTransformMakeScale(0.85, 0.85);
        ind.alpha = 0;
        [g layoutIfNeeded];
    }];
    __weak UIVisualEffectView *wg = g, *wb = blur;
    __weak UIView *wct = ct, *wov = ov;
    dispatch_async(dispatch_get_main_queue(), ^{   // 起点那一帧先提交（和 ⊕ 圆玻璃重叠 = 一块）
        UIVisualEffectView *g2 = wg, *b2 = wb; UIView *c2 = wct;
        if (!g2.superview || !wov.superview) { [b2 removeFromSuperview]; return; }
        CGRect mid = CGRectMake(src.origin.x, fin.origin.y, src.size.width, fin.size.height);   // 第一段：只长高（y / 高）
        CGFloat midR = MIN(kPMRadius, src.size.width / 2.0);
        WCGPMSpring(0.5, 0.3, 0, ^{ g2.frame = mid; g2.layer.cornerRadius = midR; [g2 layoutIfNeeded]; }, nil);
        WCGPMSpring(0.5, 0.3, 0.04, ^{ g2.frame = fin; g2.layer.cornerRadius = kPMRadius; [g2 layoutIfNeeded]; }, nil);   // 第二段：宽（x / 宽），稍晚
        WCGPMSpring(0.45, 0.2, 0.05, ^{ c2.alpha = 1; c2.transform = CGAffineTransformIdentity; }, nil);
        [UIView animateWithDuration:0.36 delay:0.04 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{ b2.effect = nil; } completion:^(__unused BOOL f) { [b2 removeFromSuperview]; }];
    });
    if (gPMSpringLogN++ < 10) WCGDiagLog([NSString stringWithFormat:@"plus spring open src=%@ to=%@ ctr=1", NSStringFromCGRect(src), NSStringFromCGRect(fin)]);
}
static void WCGPMSpringClose(UIView *ov, WCGPMMorph *m) {
    UIVisualEffectView *g = m.menuGlass;
    UIView *s = m.srcGlass, *ct = m.content, *ind = m.ind;
    if (!g.superview) [NSException raise:@"WCGPMSpring" format:@"noglass"];
    CGRect to = m.src;
    if (s && s.superview == g.superview) to = CGRectMake(s.center.x - s.bounds.size.width / 2.0, s.center.y - s.bounds.size.height / 2.0, s.bounds.size.width, s.bounds.size.height);
    for (UIView *x in [g.contentView.subviews copy]) if (x != ct && x != ind && [x isKindOfClass:[UIVisualEffectView class]]) [x removeFromSuperview];   // 开的模糊层还在
    UIVisualEffectView *blur = WCGPMBlurOverlay(g, NO);
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn animations:^{
        ct.alpha = 0; ct.transform = CGAffineTransformMakeScale(0.85, 0.85); ind.alpha = 0;
        blur.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
        for (UIView *x in ov.subviews) if (x.tag == kWCGTagShotBubble || x.tag == kWCGTagShotOrig) x.alpha = 0;
    } completion:nil];
    CGRect cur = g.frame;   // 模型值（开的弹簧还在跑也 = 终点；新动画叠加在上面）
    CGRect mid = CGRectMake(to.origin.x, cur.origin.y, to.size.width, cur.size.height);   // 第一段：宽先收
    CGFloat toR = MIN(to.size.width, to.size.height) / 2.0;
    WCGPMSpring(0.38, 0.15, 0, ^{ g.frame = mid; g.layer.cornerRadius = MIN(kPMRadius, to.size.width / 2.0); [g layoutIfNeeded]; }, nil);
    __weak UIView *wov = ov;
    __weak UIVisualEffectView *wg = g;
    WCGPMSpring(0.38, 0.15, 0.03, ^{ g.frame = to; g.layer.cornerRadius = toR; [g layoutIfNeeded]; }, ^(__unused BOOL f) {
        UIVisualEffectView *g2 = wg;
        [UIView animateWithDuration:0.1 animations:^{ g2.effect = nil; } completion:^(__unused BOOL f2) { UIView *o = wov; [UIView performWithoutAnimation:^{ [o removeFromSuperview]; }]; }];
    });
    WCGPMPlusRestoreFade(ov, 0.2, 0.16, @"spring-close");   // ⊕ 图标在并回去的后半段淡回来
    gPMCloseEndAt = CACurrentMediaTime() + 0.52;
    if (gPMSpringLogN++ < 10) WCGDiagLog(@"plus spring close");
}
// 0.1-4f：收起：内容先淡掉，菜单玻璃缩回 ⊕ 圆玻璃那块（同一个容器里并入），化掉后拿掉、全部换回
static void WCGPMMorphHide(UIView *ov, WCGPMMorph *m) {
    UIVisualEffectView *g = m.menuGlass;
    UIView *s = m.srcGlass;
    if (!g.superview) { [ov removeFromSuperview]; return; }
    if (m.sysSpring) {   // 0.1-4o 第 1 项
        @try { WCGPMSpringClose(ov, m); return; }
        @catch (NSException *e) {
            m.sysSpring = NO;
            WCGPMPlusRestoreFor(ov, @"close-exc");
            WCGDiagOnChange(@"plus spring close exc", [NSString stringWithFormat:@"plus spring close exc %@", e.reason]);
        }
    }
    CGRect to = m.src;
    if (s && s.superview == g.superview) to = CGRectMake(s.center.x - s.bounds.size.width / 2.0, s.center.y - s.bounds.size.height / 2.0, s.bounds.size.width, s.bounds.size.height);
    CGFloat sr = MIN(to.size.width, to.size.height) / 2.0;
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        m.content.alpha = 0; m.ind.alpha = 0;
        for (UIView *x in ov.subviews) if (x.tag == kWCGTagShotBubble || x.tag == kWCGTagShotOrig) x.alpha = 0;
    } completion:nil];
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:1.0 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        g.frame = to; g.layer.cornerRadius = sr;
    } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.12 animations:^{ g.effect = nil; } completion:^(__unused BOOL f2) { [ov removeFromSuperview]; }];
    }];
}
// 0.1-4d：收起动画单独拿出来
static void WCGPMAnimateOut(UIView *ov) {
    if (!ov) return;
    ov.userInteractionEnabled = NO;
    WCGPMMorph *m = objc_getAssociatedObject(ov, &kPMMorphKey);
    { WCGWeakBox *hb = objc_getAssociatedObject(ov, &kPMSrcGlassHoldKey); if (hb.view) WCGGlassMorphHold(hb.view, @"plus", (m.fusion && m.menuGlass.superview) ? @"fusion-close" : @"frame-close", 0.6); }   // 0.1-4j 第 3 项
    if (m.fusion && m.menuGlass.superview) { WCGPMMorphHide(ov, m); return; }   // 0.1-4f
    WCGPMSysAnim *sa = objc_getAssociatedObject(ov, &kPMSysAnimKey);   // 0.1-4n
    if (sa) {
        @try { WCGPMSysAnimClose(ov, sa); return; }
        @catch (NSException *e) {
            objc_setAssociatedObject(ov, &kPMSysAnimKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            WCGPMPlusRestoreFor(ov, @"close-exc");
            WCGDiagOnChange(@"plus sysanim close exc", [NSString stringWithFormat:@"plus sysanim close exc %@", e.reason]);
        }
    }
    UIView *card = [ov viewWithTag:1];
    if (!card) { [ov removeFromSuperview]; return; }
    for (UIView *x in ov.subviews) if (x.tag == kWCGTagShotBubble || x.tag == kWCGTagShotOrig) [UIView animateWithDuration:0.12 animations:^{ x.alpha = 0; }];
    {   // 0.1-4j 第 3 项：不管 tag 84 都缩回 ⊕ 圆玻璃那块（开 = 从那块长出来）
        NSValue *sv = objc_getAssociatedObject(ov, &kPMSrcKey);
        WCGGrowHide(card, sv ? sv.CGRectValue : card.frame, ^{ [ov removeFromSuperview]; });
    }
}
static void WCGPMDismiss(BOOL animated) {
    UIView *ov = gPMOverlay;
    gPMOverlay = nil;
    if (!ov) return;
    @try { WCGPMSaveOffset(ov); } @catch (__unused NSException *e) {}
    @try { WCGShotMenuHiding(); } @catch (__unused NSException *e) {}
    if (!animated) { [ov removeFromSuperview]; return; }
    WCGPMAnimateOut(ov);
}
void WCGPlusMenuCloseAnimated(void) { WCGPMDismiss(YES); }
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
static void WCGPMRestorePanels(void);
static void WCGPMOpenNative(UIView *tool, NSString *why) {
    WCGPMFallbackLog(why);
    if (!tool.window) return;
    WCGPMRestorePanels();   // 0.1-4g：预读设的透明先换回（兜底的原生面板要看得见）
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
static void WCGPMHarvestRun(UIView *tool, id sender, UIView *plus, NSString *thenTitle, CFTimeInterval t0, BOOL locked);
// 0.1-4d：每个标题第一次真触发时记一次它走到微信哪里：`plus item route title= cls= sel= [ip= cell= gr= ctl=]`（只读 target / 动作名，不调）
static void WCGPMRouteLog(WCGPlusItem *it) {
    static NSMutableSet *done = nil;
    if (!done) done = [NSMutableSet set];
    if (!it.title.length || [done containsObject:it.title] || done.count > 60) return;
    [done addObject:it.title];
    NSString *cls = @"-", *sel = @"-";
    NSMutableString *extra = [NSMutableString string];
    UIView *cell = nil;
    if ([it.kind isEqualToString:@"cv"] && it.cv) {
        cls = NSStringFromClass(object_getClass(it.cv.delegate)); sel = @"collectionView:didSelectItemAtIndexPath:";
        [extra appendFormat:@" ip=%ld.%ld ds=%@", (long)it.ip.section, (long)it.ip.item, NSStringFromClass(object_getClass(it.cv.dataSource))];
        cell = it.ip ? [it.cv cellForItemAtIndexPath:it.ip] : nil;
    } else if ([it.kind isEqualToString:@"tv"] && it.tv) {
        cls = NSStringFromClass(object_getClass(it.tv.delegate)); sel = @"tableView:didSelectRowAtIndexPath:";
        [extra appendFormat:@" ip=%ld.%ld", (long)it.ip.section, (long)it.ip.item];
        cell = it.ip ? [it.tv cellForRowAtIndexPath:it.ip] : nil;
    } else if ([it.kind isEqualToString:@"ctl"] && [it.view isKindOfClass:[UIControl class]]) {
        UIControl *c = (UIControl *)it.view;
        NSMutableArray *cs = [NSMutableArray array], *ss = [NSMutableArray array];
        for (id t in c.allTargets) { [cs addObject:NSStringFromClass(object_getClass(t))]; [ss addObject:[[c actionsForTarget:t forControlEvent:UIControlEventTouchUpInside] componentsJoinedByString:@"/"] ?: @"-"]; }
        if (cs.count) { cls = [cs componentsJoinedByString:@","]; sel = [ss componentsJoinedByString:@","]; }
        [extra appendFormat:@" view=%@", NSStringFromClass(object_getClass(c))];
    } else if ([it.kind isEqualToString:@"gr"] && it.view) {
        NSMutableArray *cs = [NSMutableArray array], *ss = [NSMutableArray array];
        for (UIGestureRecognizer *g in it.view.gestureRecognizers) {
            if (![g isKindOfClass:[UITapGestureRecognizer class]]) continue;
            for (NSString *pr in [WCGPMGRAction(g) componentsSeparatedByString:@"/"]) {
                NSRange r = [pr rangeOfString:@":"];
                if (r.location == NSNotFound) continue;
                [cs addObject:[pr substringToIndex:r.location]]; [ss addObject:[pr substringFromIndex:r.location + 1]];
            }
        }
        if (cs.count) { cls = [cs componentsJoinedByString:@","]; sel = [ss componentsJoinedByString:@","]; }
        [extra appendFormat:@" view=%@", NSStringFromClass(object_getClass(it.view))];
    }
    if (cell) {   // 格子自己 / 里面的手势和控件（微信有时不走 didSelect）
        [extra appendFormat:@" cell=%@", NSStringFromClass(object_getClass(cell))];
        NSMutableArray *grs = [NSMutableArray array], *ctls = [NSMutableArray array];
        NSMutableArray *q = [NSMutableArray arrayWithObject:cell];
        NSUInteger i = 0;
        while (i < q.count && i < 60) {
            UIView *x = q[i++];
            for (UIGestureRecognizer *g in x.gestureRecognizers) { NSString *ga = WCGPMGRAction(g); if (![ga isEqualToString:@"-"]) [grs addObject:ga]; }
            if ([x isKindOfClass:[UIControl class]] && ((UIControl *)x).allTargets.count) [ctls addObject:WCGPMActionsOf(x)];
            [q addObjectsFromArray:x.subviews];
        }
        if (grs.count) [extra appendFormat:@" gr=%@", [grs componentsJoinedByString:@","]];
        if (ctls.count) [extra appendFormat:@" ctl=%@", [ctls componentsJoinedByString:@","]];
    }
    WCGDiagLog([NSString stringWithFormat:@"plus item route title=%@ cls=%@ sel=%@ kind=%@%@", it.title, cls, sel, it.kind ?: @"-", extra]);
}
static WCGPlusItem *WCGPMLiveItem(UIView *tool, NSString *title) {
    if (gPMTool != tool) return nil;
    for (WCGPlusItem *it in gPMItems) if ([it.title isEqualToString:title] && (it.view || it.cv || it.tv)) return it;
    return nil;
}
// 0.1-4d：按标题触发微信自己的那一项（src=live 已读过 / harvest 刚读完）；找不到 / 触发不了 / 0.6 秒没反应 → 打开原生面板
static void WCGPMFireTitle(UIView *tool, NSString *title, CFTimeInterval t0, NSString *src) {
    WCGPlusItem *it = nil;
    for (WCGPlusItem *x in gPMItems) if ([x.title isEqualToString:title]) { it = x; break; }
    if (!it) {
        if (gPMTapLogN++ < 40) WCGDiagLog([NSString stringWithFormat:@"plus menu tap title=%@ via=none ms=%.0f src=%@ why=notitle", title, (CACurrentMediaTime() - t0) * 1000, src]);
        WCGPMOpenNative(tool, @"notitle");
        return;
    }
    NSString *before = WCGPMState(tool);
    NSString *via = nil;
    @try { via = WCGPMFire(it); } @catch (NSException *e) { via = nil; WCGPMFallbackLog([NSString stringWithFormat:@"fire EXC %@", e.reason]); }
    double ms = (CACurrentMediaTime() - t0) * 1000;
    @try { WCGPMRouteLog(it); } @catch (__unused NSException *e) {}
    if (!via) {
        if (gPMTapLogN++ < 40) WCGDiagLog([NSString stringWithFormat:@"plus menu tap title=%@ via=none ms=%.0f src=%@ kind=%@", it.title, ms, src, it.kind]);
        WCGPMOpenNative(tool, [NSString stringWithFormat:@"notrigger kind=%@", it.kind]);
        return;
    }
    __weak UIView *wt = tool;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *t = wt;
        BOOL react = !t || !t.window || ![WCGPMState(t) isEqualToString:before];
        if (gPMTapLogN++ < 40) WCGDiagLog([NSString stringWithFormat:@"plus menu tap title=%@ via=%@ ms=%.0f src=%@ react=%d", title, via, ms, src, react]);
        if (!react) WCGPMOpenNative(t, @"noreact");
    });
}
// ---------------- 0.1-4h 第 7 项：⊕ 菜单项直接调微信 MMInputToolView 的方法（固定 标题 → 方法名；名字在设备 api dump 里有，行为没证实）----------------
// 参数：nil（OnAttachmentClicked: 那条路怎么传看不到；nil 最安全：方法里对 sender 发消息 = 空操作）。
// 0.8 秒内有反应（顶层页 / 导航层数 / 窗口数 / 窗口子视图数变了 = 弹页 / 推页 / 动作表）= react=1；没反应 → 这个标题这次进程里记成不直接调，走兜底。
// 兜底（没映射的标题：照片 / 红包 / 小程序…，或 react=0）：已读过的活项 → 直接触发；没有 → 窗口静态截图（drawViewHierarchyInRect 出的 UIImage）盖住，
//   照旧开原生面板读项（表格位置锁住、吞 ScrollToBottom、输入栏 frame 换回，0.1-4g 那套），收好后拿掉截图再触发这一项。
static NSString *WCGPMDirectSel(NSString *title) {
    static NSDictionary *m = nil;
    if (!m) m = @{@"文件": @"onFileBrowserClicked:", @"拍摄": @"onCameraControllerClicked:", @"语音通话": @"onVoiceVoipButtonClicked:", @"视频通话": @"onVideoVoipButtonClicked:",
                  @"位置": @"onLocationButtonClicked:", @"转账": @"onTransferButtonClicked:", @"收藏": @"onMyFavoritesButtonClicked:", @"名片": @"onShareCardButtonClicked:",
                  @"个人名片": @"onShareCardButtonClicked:", @"礼物": @"onGiftButtonClicked:", @"卡券": @"onCardPkgButtonClicked:"};
    NSString *t = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return t.length ? m[t] : nil;
}
static NSMutableSet *gPMNoReact = nil;      // react=0 的标题（这次进程直接走兜底）
static NSMutableSet *gPMDirectLogged = nil; // 每个标题第一次直接调记一行
static NSString *WCGPMReactSig(UIView *tool) {
    UIWindow *w = tool.window;
    if (!w) return @"gone";
    UIViewController *top = WCGPMTopVC(w);
    NSUInteger nsub = 0;
    for (UIView *x in w.subviews) if (x.tag != kWCGTagPlusMenu && x.tag != kWCGTagPlusCover && !x.hidden) nsub++;
    return [NSString stringWithFormat:@"%p|%lu|%lu|%lu|%p", (__bridge void *)top, (unsigned long)WCGPMWindows(w).count, (unsigned long)nsub,
            (unsigned long)top.navigationController.viewControllers.count, (__bridge void *)top.presentedViewController];
}
static UIImageView *gPMCover = nil;
static CFTimeInterval gPMCoverAt = 0;
static NSUInteger gPMCoverGen = 0;
static void WCGPMCoverOff(NSString *why) {
    UIImageView *c = gPMCover;
    gPMCover = nil;
    if (!c) return;
    [c removeFromSuperview];
    static int n = 0;
    if (n++ < 20) WCGDiagLog([NSString stringWithFormat:@"plus fallback cover off ms=%.0f why=%@", (CACurrentMediaTime() - gPMCoverAt) * 1000, why]);
}
static void WCGPMCoverWatch(NSUInteger gen, int left) {
    if (gen != gPMCoverGen || !gPMCover) return;
    if (!gPMBusy || left <= 0) { WCGPMCoverOff(left <= 0 ? @"timeout" : @"idle"); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMCoverWatch(gen, left - 1); });
}
static BOOL WCGPMCoverOn(UIWindow *w) {
    if (!w || CGRectIsEmpty(w.bounds)) return NO;
    WCGPMCoverOff(@"replace");
    UIImage *img = nil;
    @try {
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
        fmt.scale = w.screen.scale ?: [UIScreen mainScreen].scale;
        fmt.opaque = YES;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:w.bounds format:fmt];
        img = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) { [w drawViewHierarchyInRect:w.bounds afterScreenUpdates:NO]; }];
    } @catch (__unused NSException *e) { img = nil; }
    if (!img) return NO;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.frame = w.bounds;
    iv.tag = kWCGTagPlusCover;
    iv.userInteractionEnabled = YES;   // 盖着时挡触摸
    [w addSubview:iv];
    gPMCover = iv; gPMCoverAt = CACurrentMediaTime();
    NSUInteger gen = ++gPMCoverGen;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMCoverWatch(gen, 30); });   // ≤ 1.5 秒
    return YES;
}
static void WCGPMFallback(UIView *tool, NSString *title, CFTimeInterval t0, NSString *why) {
    if (!tool.window) return;
    WCGDiagOnChange([NSString stringWithFormat:@"plus fallback title=%@ why=%@", title, why], nil);
    if (WCGPMLiveItem(tool, title)) { WCGPMFireTitle(tool, title, t0, @"live"); return; }   // 读过的活项：不用开面板
    if (gPMBusy) { gPMThenTitle = [title copy]; gPMThenT0 = t0; return; }
    id sender = [tool respondsToSelector:@selector(attachmentButton)] ? [(MMInputToolView *)tool attachmentButton] : nil;
    UIView *plus = WCGPlusFind(tool, NULL) ?: ([sender isKindOfClass:[UIView class]] ? sender : nil);
    BOOL cov = WCGPMCoverOn(tool.window);
    @try { WCGPMHarvestRun(tool, sender, plus, title, t0, cov); }
    @catch (NSException *e) { gPMBusy = NO; WCGPMRestorePanels(); WCGPMCoverOff(@"exc"); WCGPMFallbackLog([NSString stringWithFormat:@"harvest EXC %@", e.reason]); }
}
static void WCGPMDirectWatch(__weak UIView *wtool, NSString *title, NSString *sel, NSString *before, CFTimeInterval t0, int left) {
    UIView *tool = wtool;
    NSString *now = tool ? WCGPMReactSig(tool) : @"gone";
    BOOL react = ![now isEqualToString:before];
    if (!react && left > 0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMDirectWatch(wtool, title, sel, before, t0, left - 1); });
        return;
    }
    if (!gPMDirectLogged) gPMDirectLogged = [NSMutableSet set];
    if (![gPMDirectLogged containsObject:title] && gPMDirectLogged.count < 30) {
        [gPMDirectLogged addObject:title];
        UIViewController *top = tool.window ? WCGPMTopVC(tool.window) : nil;
        WCGDiagLog([NSString stringWithFormat:@"plus direct title=%@ sel=%@ arg=nil react=%d top=%@ ms=%.0f", title, sel, react, top ? NSStringFromClass(object_getClass(top)) : @"-", (CACurrentMediaTime() - t0) * 1000]);
    }
    if (react || !tool.window) return;
    if (!gPMNoReact) gPMNoReact = [NSMutableSet set];
    [gPMNoReact addObject:title];
    WCGPMFallback(tool, title, t0, @"noreact");
}
static void WCGPMDirect(UIView *tool, NSString *title, NSString *sel, CFTimeInterval t0) {
    NSString *before = WCGPMReactSig(tool);
    @try { ((void (*)(id, SEL, id))objc_msgSend)(tool, NSSelectorFromString(sel), nil); }
    @catch (NSException *e) {
        WCGDiagLog([NSString stringWithFormat:@"plus direct title=%@ sel=%@ exc=%@", title, sel, e.reason]);
        if (!gPMNoReact) gPMNoReact = [NSMutableSet set];
        [gPMNoReact addObject:title];
        WCGPMFallback(tool, title, t0, @"exc");
        return;
    }
    __weak UIView *wt = tool;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMDirectWatch(wt, title, sel, before, t0, 7); });   // ≤ 0.8 秒
}
// ---------------- 0.1-4i 第 7 项：没有固定方法名的项（照片 / 红包 / 小程序…）按面板序号直接调 MMInputToolView didSelectAttachmentAtIndex: ----------------
// 读面板（兜底 harvest）时：从面板往上 / 往下找 SelectAttachmentViewController（响应链），numberOfAttachment + getTextAtIndex: 读出 标题 → 序号，
//   按聊天类型（s 单聊 / g 群聊 / openim 企业微信）存 WCGlowPlusIndexMap（变了才写）。点项：有序号 → 按方法的参数类型（method_copyArgumentType，整数类才调）直接调，
//   0.8 秒看有没有反应（同直接调）；没反应 / 抛异常 → 这次进程这个标题不再按序号调，走原来的截图兜底。
//   `plus index map kind= n= changed= enc(n/t)=`（变了才记）、`plus index title= idx= enc= react=`（每个标题第一次 + 每次没反应）、`plus index skip why=`（每种一次）
static NSMutableSet *gPMIdxNoReact = nil;
// 0.1-4l 第 3 项：react=0 的标题存下来（WCGlowPlusIndexNoReact），以后的进程也直接走兜底（省掉 0.8 秒空等）；照片已证实 react=0，默认就在里面
static NSMutableSet *WCGPMIdxNoReactSet(void) {
    if (!gPMIdxNoReact) {
        gPMIdxNoReact = [NSMutableSet setWithObject:@"照片"];
        NSArray *a = [[NSUserDefaults standardUserDefaults] arrayForKey:kWCGKeyPlusIndexNoReact];
        for (id t in a) if ([t isKindOfClass:[NSString class]] && [(NSString *)t length]) [gPMIdxNoReact addObject:t];
    }
    return gPMIdxNoReact;
}
static void WCGPMIdxNoReactAdd(NSString *title) {
    NSString *t = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!t.length) return;
    NSMutableSet *set = WCGPMIdxNoReactSet();
    if ([set containsObject:t] && [set containsObject:title]) return;
    [set addObject:t]; [set addObject:title];
    NSMutableArray *a = [[[NSUserDefaults standardUserDefaults] arrayForKey:kWCGKeyPlusIndexNoReact] mutableCopy] ?: [NSMutableArray array];
    if (![a containsObject:t] && a.count < 40) { [a addObject:t]; [[NSUserDefaults standardUserDefaults] setObject:a forKey:kWCGKeyPlusIndexNoReact]; }
}
static NSMutableSet *gPMIdxLogged = nil;
static NSString *WCGPMChatKind(UIView *tool) {
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    NSString *room = nil;
    @try { room = [chat isKindOfClass:[UIViewController class]] ? WCGSortChatNameForVC(chat) : nil; } @catch (__unused NSException *e) { room = nil; }
    if ([room hasSuffix:@"@chatroom"]) return @"g";
    if ([room rangeOfString:@"@openim"].location != NSNotFound) return @"openim";
    return @"s";
}
static BOOL WCGPMIntEnc(const char *t) { return t && (t[0] == 'q' || t[0] == 'Q' || t[0] == 'l' || t[0] == 'L' || t[0] == 'i' || t[0] == 'I'); }
static BOOL WCGPMSmallInt(const char *t) { return t && (t[0] == 'i' || t[0] == 'I'); }
static UIViewController *WCGPMFindSAVC(UIView *panel) {
    Class c = NSClassFromString(@"SelectAttachmentViewController");
    if (!c || !panel) return nil;
    for (UIResponder *r = panel; r; r = r.nextResponder) if ([r isKindOfClass:c]) return (UIViewController *)r;
    NSMutableArray *q = [NSMutableArray arrayWithObject:panel];
    NSUInteger i = 0;
    while (i < q.count && i < 200) {
        UIView *x = q[i++];
        if ([x.nextResponder isKindOfClass:c]) return (UIViewController *)x.nextResponder;
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
static void WCGPMIndexMapHarvest(UIView *panel, UIView *tool) {
    UIViewController *sv = WCGPMFindSAVC(panel);
    if (!sv) { WCGDiagOnChange(@"plus index skip why=nosavc", nil); return; }
    Class k = object_getClass(sv);
    Method mn = class_getInstanceMethod(k, NSSelectorFromString(@"numberOfAttachment"));
    Method mt = class_getInstanceMethod(k, NSSelectorFromString(@"getTextAtIndex:"));
    if (!mn || !mt) { WCGDiagOnChange(@"plus index skip why=nosel", nil); return; }
    char rn[16] = {0}, rt[16] = {0}, at[16] = {0};
    method_getReturnType(mn, rn, sizeof(rn));
    method_getReturnType(mt, rt, sizeof(rt));
    method_getArgumentType(mt, 2, at, sizeof(at));
    if (!WCGPMIntEnc(rn) || rt[0] != '@' || !WCGPMIntEnc(at)) {
        WCGDiagOnChange([NSString stringWithFormat:@"plus index skip why=enc n=%s t=%s a=%s", rn, rt, at], nil);
        return;
    }
    long long n = WCGPMSmallInt(rn) ? ((int (*)(id, SEL))objc_msgSend)(sv, NSSelectorFromString(@"numberOfAttachment"))
                                    : ((long long (*)(id, SEL))objc_msgSend)(sv, NSSelectorFromString(@"numberOfAttachment"));
    if (n <= 0 || n > 60) { WCGDiagOnChange([NSString stringWithFormat:@"plus index skip why=n%lld", n], nil); return; }
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    SEL ts = NSSelectorFromString(@"getTextAtIndex:");
    for (long long i = 0; i < n; i++) {
        id t = WCGPMSmallInt(at) ? ((id (*)(id, SEL, int))objc_msgSend)(sv, ts, (int)i) : ((id (*)(id, SEL, long long))objc_msgSend)(sv, ts, i);
        if (![t isKindOfClass:[NSString class]]) continue;
        NSString *tt = [(NSString *)t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (tt.length && !m[tt]) m[tt] = @(i);
    }
    if (!m.count) return;
    NSString *kind = WCGPMChatKind(tool);
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSDictionary *all = [ud dictionaryForKey:kWCGKeyPlusIndexMap] ?: @{};
    BOOL changed = ![all[kind] isEqual:m];
    if (changed) { NSMutableDictionary *na = [all mutableCopy]; na[kind] = m; [ud setObject:na forKey:kWCGKeyPlusIndexMap]; }
    WCGDiagOnChange([NSString stringWithFormat:@"plus index map kind=%@ n=%lld got=%lu", kind, n, (unsigned long)m.count],
                    [NSString stringWithFormat:@"plus index map kind=%@ n=%lld got=%lu changed=%d enc(n/t)=%s/%s", kind, n, (unsigned long)m.count, changed, rn, at]);
}
static void WCGPMIndexWatch(__weak UIView *wtool, NSString *title, long long idx, NSString *enc, NSString *before, CFTimeInterval t0, int left) {
    UIView *tool = wtool;
    NSString *now = tool ? WCGPMReactSig(tool) : @"gone";
    BOOL react = ![now isEqualToString:before];
    if (!react && left > 0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMIndexWatch(wtool, title, idx, enc, before, t0, left - 1); });
        return;
    }
    if (!gPMIdxLogged) gPMIdxLogged = [NSMutableSet set];
    if (!react || (![gPMIdxLogged containsObject:title] && gPMIdxLogged.count < 30)) {
        [gPMIdxLogged addObject:title];
        WCGDiagLog([NSString stringWithFormat:@"plus index title=%@ idx=%lld enc=%@ react=%d ms=%.0f", title, idx, enc, react, (CACurrentMediaTime() - t0) * 1000]);
    }
    if (react || !tool.window) return;
    WCGPMIdxNoReactAdd(title);
    WCGPMFallback(tool, title, t0, @"index-noreact");
}
static BOOL WCGPMIndexTry(UIView *tool, NSString *title, CFTimeInterval t0) {
    if (!title.length) return NO;
    {
        NSString *tt0 = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableSet *nr = WCGPMIdxNoReactSet();
        if ([nr containsObject:title] || [nr containsObject:tt0]) { WCGDiagOnChange([NSString stringWithFormat:@"plus index skip why=noreact-known title=%@", tt0], nil); return NO; }
    }
    NSDictionary *km = [[[NSUserDefaults standardUserDefaults] dictionaryForKey:kWCGKeyPlusIndexMap] objectForKey:WCGPMChatKind(tool)];
    NSString *tt = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSNumber *ix = [km isKindOfClass:[NSDictionary class]] ? km[tt] : nil;
    if (![ix isKindOfClass:[NSNumber class]]) return NO;
    SEL s = NSSelectorFromString(@"didSelectAttachmentAtIndex:");
    Method m = class_getInstanceMethod(object_getClass(tool), s);
    if (!m) { WCGDiagOnChange(@"plus index skip why=nodidselect", nil); return NO; }
    char at[16] = {0};
    method_getArgumentType(m, 2, at, sizeof(at));
    const char *full = method_getTypeEncoding(m);
    NSString *enc = [NSString stringWithFormat:@"%s(%s)", at, full ?: "?"];
    if (!WCGPMIntEnc(at) || method_getNumberOfArguments(m) != 3) { WCGDiagOnChange([NSString stringWithFormat:@"plus index skip why=enc %@", enc], nil); return NO; }
    long long idx = ix.longLongValue;
    NSString *before = WCGPMReactSig(tool);
    @try {
        if (WCGPMSmallInt(at)) ((void (*)(id, SEL, int))objc_msgSend)(tool, s, (int)idx);
        else ((void (*)(id, SEL, long long))objc_msgSend)(tool, s, idx);
    } @catch (NSException *e) {
        WCGDiagLog([NSString stringWithFormat:@"plus index title=%@ idx=%lld enc=%@ exc=%@", title, idx, enc, e.reason]);
        WCGPMIdxNoReactAdd(title);
        return NO;
    }
    __weak UIView *wt = tool;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMIndexWatch(wt, title, idx, enc, before, t0, 7); });   // ≤ 0.8 秒
    return YES;
}
// 一次性：SelectAttachmentViewController / SelectAttachmentView 自己的方法名（只读名字，不调；分段，每类 ≤ 4 段 × 1400 字）
static void WCGPMSavApiDump(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    for (NSString *cn in @[@"SelectAttachmentViewController", @"SelectAttachmentView"]) {
        Class c = NSClassFromString(cn);
        if (!c) { WCGDiagLog([NSString stringWithFormat:@"plus sav api dump cls=%@ missing", cn]); continue; }
        unsigned int n = 0;
        Method *ml = class_copyMethodList(c, &n);
        NSMutableArray *parts = [NSMutableArray array];
        NSMutableString *cur = [NSMutableString string];
        for (unsigned int i = 0; i < n; i++) {
            NSString *nm = NSStringFromSelector(method_getName(ml[i]));
            if ([nm hasPrefix:@"."]) continue;
            if (cur.length + nm.length + 1 > 1400) { [parts addObject:[cur copy]]; [cur setString:@""]; if (parts.count >= 4) break; }
            [cur appendFormat:@" %@", nm];
        }
        if (ml) free(ml);
        if (cur.length && parts.count < 4) [parts addObject:[cur copy]];
        Class sc = class_getSuperclass(c);
        for (NSUInteger k = 0; k < parts.count; k++)
            WCGDiagLog([NSString stringWithFormat:@"plus sav api dump cls=%@<%@ n=%u part=%lu/%lu:%@", cn, sc ? NSStringFromClass(sc) : @"-", n, (unsigned long)k + 1, (unsigned long)parts.count, parts[k]]);
    }
}
@implementation WCGPMTarget
+ (instancetype)shared { static WCGPMTarget *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGPMTarget new]; }); return s; }
// 0.1-4e 第 2 项：滚动时出现自己的滚动条，停下 0.8 秒淡出
- (void)scrollViewDidScroll:(UIScrollView *)sv { if ([sv isKindOfClass:[WCGPMScrollView class]] && (sv.isTracking || sv.isDragging || sv.isDecelerating)) [(WCGPMScrollView *)sv wcgIndFlash]; }
- (void)scrollViewDidEndDecelerating:(UIScrollView *)sv { if ([sv isKindOfClass:[WCGPMScrollView class]]) [(WCGPMScrollView *)sv wcgIndFlash]; }
- (void)scrollViewDidEndDragging:(UIScrollView *)sv willDecelerate:(BOOL)d { if (!d && [sv isKindOfClass:[WCGPMScrollView class]]) [(WCGPMScrollView *)sv wcgIndFlash]; }
- (void)itemTap:(UIButton *)b {
    CFTimeInterval t0 = CACurrentMediaTime();
    NSInteger idx = b.tag - 100;
    UIView *tool = self.tool;
    NSArray *shown = gPMShown;
    if (idx < 0 || idx >= (NSInteger)shown.count || !tool || !tool.window) { WCGPMDismiss(YES); return; }
    NSString *title = shown[idx];
    WCGPMDismiss(YES);
    WCGPMRunTitle(tool, title, t0);
}
@end
// 0.1-4i：点菜单项后的那段单独拿出来（我们的菜单 / 系统菜单共用）
static void WCGPMRunTitle(UIView *tool, NSString *title, CFTimeInterval t0) {
    if (!tool.window || !title.length) return;
    // 0.1-4h 第 7 项：有固定方法名 = 直接调微信（没反应过的标题除外）；否则 / 没这个方法 = 兜底
    NSString *sel = WCGPMDirectSel(title);
    if (sel && ![gPMNoReact containsObject:title]) {
        if ([tool respondsToSelector:NSSelectorFromString(sel)]) { WCGPMDirect(tool, title, sel, t0); return; }
        WCGDiagOnChange([NSString stringWithFormat:@"plus direct title=%@ sel=%@ missing", title, sel], nil);
    }
    if (WCGPMIndexTry(tool, title, t0)) return;   // 0.1-4i 第 7 项
    if (WCGPMLiveItem(tool, title)) { WCGPMFireTitle(tool, title, t0, @"live"); return; }
    // 等菜单收起动画播完再截图盖住（不然截图里菜单定格在半透明）
    __weak UIView *wt = tool;
    NSString *why = sel ? ([gPMNoReact containsObject:title] ? @"noreact-known" : @"nosel") : @"nomap";
    double dl = MAX(0.22, gPMCloseEndAt - CACurrentMediaTime() + 0.03);   // 0.1-4n：系统式收起要 0.4 秒
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(dl * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ UIView *t = wt; if (t) WCGPMFallback(t, title, t0, why); });
}
// 0.1-4c：一行一项（iOS 26 菜单式）：左边我们的 SF Symbol（20pt medium，labelColor），右边标题（16pt labelColor）；按下整行淡灰底
@interface WCGPMRowButton : UIButton
@end
@implementation WCGPMRowButton
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    self.backgroundColor = h ? [UIColor tertiarySystemFillColor] : [UIColor clearColor];
}
@end
static const CGFloat kPMRowH = 46, kPMIconX = 18, kPMIconW = 26, kPMTextX = 56;
static UIView *WCGPMRow(NSString *title, CGFloat w, NSInteger idx) {
    WCGPMRowButton *b = [WCGPMRowButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, w, kPMRowH);
    b.tag = 100 + idx;
    b.accessibilityLabel = title;
    UIImageView *iv = [[UIImageView alloc] initWithImage:WCGPlusMenuSymbol(title, 20)];
    iv.frame = CGRectMake(kPMIconX, round((kPMRowH - kPMIconW) / 2.0), kPMIconW, kPMIconW);
    iv.contentMode = UIViewContentModeCenter;
    iv.tintColor = [UIColor labelColor];
    iv.userInteractionEnabled = NO;
    [b addSubview:iv];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(kPMTextX, 0, w - kPMTextX - 16, kPMRowH)];
    l.text = title;
    l.font = [UIFont systemFontOfSize:16];
    l.textColor = [UIColor labelColor];
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    l.userInteractionEnabled = NO;
    [b addSubview:l];
    [b addTarget:[WCGPMTarget shared] action:@selector(itemTap:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}
// 0.1-4d 第 1 项：菜单不再等读面板，点 ⊕ 马上按保存的标题弹（WCGlowPlusMenuOrder，去掉隐藏项）；从没读过 = 默认表（只用来显示，不存）
static NSArray<NSString *> *WCGPMDisplayTitles(NSString **srcOut) {
    NSArray *order = WCGPlusMenuSavedOrder();
    NSString *src = @"saved";
    if (!order.count) { order = @[@"照片", @"拍摄", @"语音通话", @"位置", @"红包", @"礼物", @"转账", @"收藏", @"文件"]; src = @"default"; }
    NSSet *hidden = WCGPlusMenuHiddenSet();
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *t in order) if (![hidden containsObject:t]) [out addObject:t];
    if (srcOut) *srcOut = src;
    return out;
}
static int gPMOpenLogN = 0;
static void WCGPMSavApiDump(void);
// 0.1-4e 第 3 项：⊕ 后面那块圆玻璃（我们的 tag 9473，同父视图里中心对上 ⊕ 的）在 root 坐标里；没有 = ⊕ 外扩成 ≥44 的圆
static CGRect WCGPMSourceGlassRect(UIView *plus, UIView *root, CGRect pr) {
    UIView *sg = WCGInputGlassFor(plus);   // 0.1-4f：玻璃可能在底栏容器里
    BOOL ours = sg && sg == gPMHidGlass;   // 0.1-4n：我们藏着的也算
    if (sg.window && (ours || (!sg.hidden && sg.alpha >= 0.01)) && sg.tag == kWCGTagInputBtnGlass) {
        CGRect f = [sg.superview convertRect:CGRectMake(sg.center.x - sg.bounds.size.width / 2.0, sg.center.y - sg.bounds.size.height / 2.0, sg.bounds.size.width, sg.bounds.size.height) toView:root];
        if (CGRectContainsPoint(f, CGPointMake(CGRectGetMidX(pr), CGRectGetMidY(pr)))) return f;
    }
    for (UIView *s in plus.superview.subviews) {
        if (s.tag != kWCGTagInputBtnGlass || s.hidden || s.alpha < 0.01) continue;
        CGRect f = [s.superview convertRect:s.frame toView:root];
        if (CGRectContainsPoint(f, CGPointMake(CGRectGetMidX(pr), CGRectGetMidY(pr)))) return f;
    }
    CGFloat side = MAX(44, MAX(pr.size.width, pr.size.height));
    return CGRectMake(CGRectGetMidX(pr) - side / 2.0, CGRectGetMidY(pr) - side / 2.0, side, side);
}
static void WCGPMShow(UIView *tool, UIView *plus, CFTimeInterval t0) {
    WCGPMDismiss(NO);
    if (gPMFusionOv) [gPMFusionOv removeFromSuperview];   // 0.1-4f：上一个还在收起动画里：马上拿掉（换回裁剪 / 容器），这次才能再融合
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    if (![chat isKindOfClass:[UIViewController class]] || !chat.view.window) return;
    UIView *root = chat.view;
    NSString *src = nil;
    NSArray<NSString *> *titles = WCGPMDisplayTitles(&src);
    gPMShown = titles;
    NSUInteger n = titles.count;
    if (!n) { WCGPMOpenNative(tool, @"allhidden"); return; }
    [WCGPMTarget shared].tool = tool;
    WCGPMPassView *ov = [[WCGPMPassView alloc] initWithFrame:root.bounds];
    ov.tag = kWCGTagPlusMenu;
    ov.backgroundColor = [UIColor clearColor];
    ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    CGRect pr = (plus && plus.window) ? [plus convertRect:plus.bounds toView:root] : CGRectMake(root.bounds.size.width - 52, root.bounds.size.height - root.safeAreaInsets.bottom - 50, 40, 40);
    CGRect srcG = (plus && plus.window) ? WCGPMSourceGlassRect(plus, root, pr) : pr;
    ov.wcgSrc = srcG;
    // 0.1-4c：竖列表；宽按最长标题（200–260）；高 = 最多 6.5 行；锚在 ⊕ 上方、右边对齐
    const CGFloat pad = 6;
    CGFloat tmax = 0;
    UIFont *f16 = [UIFont systemFontOfSize:16];
    for (NSString *t in titles) tmax = MAX(tmax, ceil([t sizeWithAttributes:@{NSFontAttributeName: f16}].width));
    CGFloat W = MIN(MAX(kPMTextX + tmax + 28, 200), MIN(260, root.bounds.size.width - 16));
    CGFloat contentH = n * kPMRowH + pad * 2;
    CGFloat fixedH = round(kPMRowH * 6.5 + pad);
    CGFloat maxH = CGRectGetMinY(pr) - 10 - (root.safeAreaInsets.top + 56);
    CGFloat H = MIN(MIN(contentH, fixedH), MAX(maxH, kPMRowH * 2 + pad * 2));
    BOOL scrolls = contentH > H + 0.5;
    CGFloat right = MIN(MAX(CGRectGetMaxX(pr), CGRectGetMaxX(srcG) - 4), root.bounds.size.width - 8);
    CGFloat left = MAX(8, right - W);
    CGRect cf = CGRectMake(round(left), round(CGRectGetMinY(srcG) - 8 - H), W, H);
    BOOL spring = WCGMenuSpringEnabled();
    UIVisualEffectView *glass = WCGMakeGlassView(UIBlurEffectStyleSystemMaterial);
    glass.layer.cornerRadius = kPMRadius;
    glass.layer.cornerCurve = kCACornerCurveContinuous;
    glass.clipsToBounds = YES;
    glass.frame = cf;
    // 0.1-4f 第 1 项：融合目标 = ⊕ 后面我们的圆玻璃（在底栏常驻容器里）
    UIView *srcGlass = nil;
    NSString *realWhy = nil;
    UIView *holdG = plus.window ? WCGInputGlassFor(plus) : nil;   // 0.1-4j 第 3 项：⊕ 圆玻璃（可能正被按着）
    BOOL sysAnim = plus.window != nil;   // 0.1-4n：系统式开 / 关（不融合：真 ⊕ 藏起来，卡片从 ⊕ 那块长出来）
    UIImage *symImg = sysAnim ? WCGPMPlusSnap(plus, NULL) : nil;   // 藏之前拍 ⊕ 图标
    if (spring || sysAnim) {   // 0.1-4o 第 1 项：系统式（sysAnim）也先试融合容器
        UIView *sg = holdG;
        if (!WCGLiquidGlassEffect()) realWhy = @"noglass";
        else if (!sg || !sg.window || sg.hidden || sg.alpha < 0.01) realWhy = @"nosrc";
        else if (sg.superview.superview.tag != kWCGTagBottomGlassCtr) realWhy = @"noctr";
        else srcGlass = sg;
    }
    UIView *card = nil;
    WCGPMScrollView *sv = [[WCGPMScrollView alloc] initWithFrame:CGRectMake(0, 0, W, H)];
    sv.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;   // 长出来时贴着右下（⊕ 那边）
    sv.contentSize = CGSizeMake(W, contentH);
    sv.showsVerticalScrollIndicator = NO;   // 0.1-4e 第 2 项：系统滚动条贴边，换我们自己的
    sv.showsHorizontalScrollIndicator = NO;
    sv.alwaysBounceVertical = YES;
    sv.alwaysBounceHorizontal = NO;
    sv.backgroundColor = [UIColor clearColor];
    sv.delaysContentTouches = YES;
    sv.canCancelContentTouches = YES;
    sv.scrollsToTop = NO;
    sv.delegate = [WCGPMTarget shared];
    [glass.contentView addSubview:sv];
    UIView *ind = [[UIView alloc] initWithFrame:CGRectZero];
    ind.userInteractionEnabled = NO;
    ind.alpha = 0;
    ind.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
    ind.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.42] : [UIColor colorWithWhite:0 alpha:0.32]; }];
    [glass.contentView addSubview:ind];
    sv.wcgInd = ind;
    UIColor *sepC = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.10] : [UIColor colorWithWhite:0 alpha:0.08]; }];
    CGFloat hair = 1.0 / MAX(root.window.screen.scale, 1);
    for (NSUInteger i = 0; i < n; i++) {
        UIView *r = WCGPMRow(titles[i], W, (NSInteger)i);
        r.frame = CGRectMake(0, pad + i * kPMRowH, W, kPMRowH);
        [sv addSubview:r];
        if (i + 1 < n) {
            UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(kPMTextX, pad + (i + 1) * kPMRowH - hair / 2.0, W - kPMTextX, hair)];
            sep.backgroundColor = sepC;
            sep.userInteractionEnabled = NO;
            [sv addSubview:sep];
        }
    }
    // 0.1-4e 第 5 项：同一个聊天页里接着上次滚到的位置
    NSValue *ov0 = objc_getAssociatedObject(root, &kPMOffsetKey);
    if (ov0 && scrolls) {
        CGFloat y = MIN(MAX(ov0.CGPointValue.y, 0), contentH - H);
        sv.contentOffset = CGPointMake(0, y);
        WCGDiagOnChange(@"plus menu offset restored", nil);
    }
    [sv wcgIndUpdate];
    [root addSubview:ov];
    gPMOverlay = ov;
    WCGFusion *fu = nil;
    if (srcGlass) {
        @try { fu = WCGFusionOpen(srcGlass.superview, root, cf, &realWhy); } @catch (NSException *e) { fu = nil; realWhy = [NSString stringWithFormat:@"exc:%@", e.reason]; }
    }
    if (holdG) { WCGWeakBox *hb = [WCGWeakBox new]; hb.view = holdG; objc_setAssociatedObject(ov, &kPMSrcGlassHoldKey, hb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); WCGGlassMorphHold(holdG, @"plus", fu ? @"fusion" : (sysAnim ? @"sysanim" : @"frame"), 0.6); }   // 0.1-4j 第 3 项：先结束按下再长
    BOOL springOK = NO;
    if (fu) {   // 菜单玻璃进 ⊕ 圆玻璃的容器；0.1-4j：插在它上面（从它那块长出来，不再从下面钻出来）
        UIView *content = srcGlass.superview;
        glass.tag = 1;
        [content insertSubview:glass aboveSubview:srcGlass];
        card = glass;
        ov.wcgFwd = glass;
        gPMFusionOv = ov;
        if (sysAnim) {   // 0.1-4o 第 1 项：系统式弹簧在同一个容器里（抛异常 = 拆掉融合、走下面 0.1-4n）
            @try {
                CGRect sf = CGRectMake(srcGlass.center.x - srcGlass.bounds.size.width / 2.0, srcGlass.center.y - srcGlass.bounds.size.height / 2.0, srcGlass.bounds.size.width, srcGlass.bounds.size.height);
                WCGPMMorph *m = [WCGPMMorph new];
                m.menuGlass = glass; m.srcGlass = srcGlass; m.content = sv; m.ind = ind; m.src = sf; m.fin = [root convertRect:cf toView:content]; m.fusion = fu;
                m.sysSpring = YES; m.plus = plus;
                objc_setAssociatedObject(ov, &kPMMorphKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                ov.wcgSysAnim = YES;
                WCGPMPlusHideEx(plus, ov, 600, NO, 0.12);   // 只淡掉 ⊕ 图标；圆玻璃留着融合
                WCGPMSpringOpen(ov, m);
                springOK = YES;
            } @catch (NSException *e) {
                objc_setAssociatedObject(ov, &kPMMorphKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                ov.wcgSysAnim = NO; ov.wcgFwd = nil;
                if (gPMFusionOv == ov) gPMFusionOv = nil;
                WCGPMPlusRestoreFor(ov, @"spring-exc");
                [glass removeFromSuperview];
                glass.tag = 0;
                @try { WCGFusionClose(fu); } @catch (__unused NSException *e2) {}
                fu = nil; card = nil;
                realWhy = [NSString stringWithFormat:@"spring-exc:%@", e.reason];
                WCGDiagOnChange(@"plus spring open exc", [NSString stringWithFormat:@"plus spring open exc %@", e.reason]);
            }
        }
    }
    if (!fu) {
        card = [[UIView alloc] initWithFrame:cf];
        card.tag = 1;
        card.layer.shadowColor = [UIColor blackColor].CGColor;
        card.layer.shadowOpacity = 0.16;
        card.layer.shadowRadius = 18;
        card.layer.shadowOffset = CGSizeMake(0, 6);
        glass.frame = card.bounds;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [card addSubview:glass];
        [ov addSubview:card];
    }
    objc_setAssociatedObject(ov, &kPMSrcKey, [NSValue valueWithCGRect:srcG], OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // 0.1-4j：缩回圆玻璃那块（和打开同一个来源）
    objc_setAssociatedObject(ov, &kPMSVKey, sv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGWeakBox *cb = [WCGWeakBox new]; cb.view = root;
    objc_setAssociatedObject(ov, &kPMChatViewKey, cb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGHapticTick();
    if (!sysAnim && plus.window && !WCGPressAnimInstalled(plus)) WCGPressPulse(plus, 0.92);   // 0.1-4e 第 3 项：没有按下动画的 ⊕ 补按一下（有的话按下 0.92 / 抬起弹簧已经做了）
    NSString *morphLine = nil;
    if (springOK) {
        morphLine = [NSString stringWithFormat:@"menu morph type=plus container=1 spring=sys anchor=%@", NSStringFromCGRect(srcG)];
    } else if (fu) {
        UIView *content = srcGlass.superview;
        CGRect sf = CGRectMake(srcGlass.center.x - srcGlass.bounds.size.width / 2.0, srcGlass.center.y - srcGlass.bounds.size.height / 2.0, srcGlass.bounds.size.width, srcGlass.bounds.size.height);
        CGRect cfC = [root convertRect:cf toView:content];
        WCGPMMorph *m = [WCGPMMorph new];
        m.menuGlass = glass; m.srcGlass = srcGlass; m.content = sv; m.ind = ind; m.src = sf; m.fin = cfC; m.fusion = fu;
        objc_setAssociatedObject(ov, &kPMMorphKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGMorphGrowOpen(glass, glass, sf, cfC, kPMRadius, @[sv], @"plus", @"fusion");   // 0.1-4i 第 4 项
        morphLine = [NSString stringWithFormat:@"menu morph type=plus container=1 anchor=%@", NSStringFromCGRect(srcG)];
    } else {   // 0.1-4i 第 4 项：不管 tag 84 都从 ⊕ 圆玻璃那块长出来（frame + 圆角）；收起照旧（84 开 = 缩回 ⊕）
        BOOL sysOK = NO;
        if (sysAnim) {   // 0.1-4n：系统式（抛异常 = 换回 ⊕、走下面旧的长出来）
            @try {
                WCGPMSysAnim *sa = [WCGPMSysAnim new];
                sa.card = card; sa.glass = glass; sa.content = sv; sa.ind = ind; sa.src = srcG; sa.fin = cf; sa.sym = symImg; sa.plus = plus;
                objc_setAssociatedObject(ov, &kPMSysAnimKey, sa, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                ov.wcgSysAnim = YES;
                WCGPMPlusHide(plus, ov, 600);
                WCGPMSysAnimOpen(ov, sa);
                sysOK = YES;
                if (gPMSpringLogN++ < 10) WCGDiagLog([NSString stringWithFormat:@"plus spring open src=%@ to=%@ ctr=0 why=%@", NSStringFromCGRect(srcG), NSStringFromCGRect(cf), realWhy ?: @"-"]);
            } @catch (NSException *e) {
                objc_setAssociatedObject(ov, &kPMSysAnimKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                ov.wcgSysAnim = NO;
                WCGPMPlusRestoreFor(ov, @"open-exc");
                WCGDiagOnChange(@"plus sysanim open exc", [NSString stringWithFormat:@"plus sysanim open exc %@", e.reason]);
            }
        }
        if (!sysOK) WCGMorphGrowOpen(card, glass, srcG, cf, kPMRadius, @[sv], @"plus", @"frame");
        if (spring) morphLine = [NSString stringWithFormat:@"menu morph type=plus container=0 anchor=%@", NSStringFromCGRect(srcG)];
    }
    if (spring) {
        NSString *rk = [NSString stringWithFormat:@"menu morph real type=plus container=%d fallback=%@", fu != nil, fu ? @"-" : (realWhy ?: @"?")];
        WCGDiagOnChange(rk, [NSString stringWithFormat:@"menu morph real type=plus container=%d clip_fixed=%lu fallback=%@", fu != nil, (unsigned long)fu.clipFixed, fu ? @"-" : (realWhy ?: @"?")]);
    }
    if (morphLine) WCGDiagOnChange(@"menu morph type=plus", morphLine);
    if (scrolls) {
        __weak WCGPMScrollView *wsv = sv;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((spring ? 0.45 : 0.25) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wsv wcgIndFlash]; });
    }
    WCGDiagOnChange([NSString stringWithFormat:@"sysmenu plus style=panel sysanim=%d", sysAnim], nil);
    if (gPMOpenLogN++ < 30) WCGDiagLog([NSString stringWithFormat:@"plus menu open ms=%.0f src=%@ n=%lu", (CACurrentMediaTime() - t0) * 1000, src, (unsigned long)n]);
    WCGDiagOnChange([NSString stringWithFormat:@"plus menu show n=%lu list w=%.0f h=%.0f scroll=%d", (unsigned long)n, W, H, scrolls], nil);
    if (WCGShotSendEnabled()) { @try { WCGShotMenuShown(ov, cf, tool); } @catch (__unused NSException *e) {} }   // 0.1-4e 第 7 项
    @try { WCGPMSavApiDump(); } @catch (__unused NSException *e) {}   // 0.1-4h 第 7 项：一次性 SelectAttachmentViewController / SelectAttachmentView 方法名
    // 0.1-4h 第 7 项：预读（when=tap / when=appear）整个去掉
}

// ---------------- 读面板（0.1-4e：不再截图盖住） ----------------
// 开：重放微信自己的那条路（WCGPMNativeToggleWith，不带动画）→ 马上 layoutIfNeeded → 同一拍里找面板、读项、再收起：这一拍不提交给屏幕，用户看不到。
// 同一拍找不到（微信下一拍才建）：把设备上证实过的面板类 SelectAttachmentView 先设 alpha 0（我们记着，读完 / 收起后换回），每 0.05 秒再找（≤ 0.6 秒），
//   找面板 / 看收没收时把我们设的 alpha 当 1。读不到：预读 = 再收起（不留原生面板）；点项时读 = 原生面板留着（= 微信原样）。
// 诊断：`plus prewarm ok=0|1 ms= mode=sync|async|skip n= [why=]`（≤30 行）。
static char kPMSavedAlphaKey;
static BOOL gPMRunLocked = NO;
static CFTimeInterval gPMRunT0 = 0;
static int gPMLockedLogN = 0;
static BOOL gPMSuppressScroll = NO;        // 0.1-4g 第 9 项：预读期间吞掉微信的滚到底
static int gPMSuppressedN = 0;
static CFTimeInterval gPMSuppressUntil = 0;   // 收起后再吞 0.5 秒（微信可能下一拍才滚）
static void WCGPMLockedLog(BOOL ok, NSString *extra) {
    if (!gPMRunLocked) return;
    if (gPMLockedLogN++ < 30) WCGDiagLog([NSString stringWithFormat:@"plus fallback harvest ok=%d ms=%.0f %@", ok, (CACurrentMediaTime() - gPMRunT0) * 1000, extra ?: @""]);
}
static void WCGPMHideOne(UIView *x) {
    if (!x || [gPMHiddenPanels containsObject:x] || x.alpha <= 0.01) return;
    if (!gPMHiddenPanels) gPMHiddenPanels = [NSHashTable weakObjectsHashTable];
    objc_setAssociatedObject(x, &kPMSavedAlphaKey, @(x.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [gPMHiddenPanels addObject:x];
    x.alpha = 0;
}
// 0.1-4g 第 2 项：预读时面板外面那层专用容器（不含输入栏 / 聊天表格、高 < 0.6 屏）也透明
static void WCGPMHidePanelChain(UIView *panel, UIView *tool) {
    if (!panel) return;
    WCGPMHideOne(panel);
    UIView *c = panel.superview;
    CGFloat H = panel.window.bounds.size.height;
    for (int k = 0; c && k < 3 && ![c isKindOfClass:[UIWindow class]]; k++, c = c.superview) {
        if (c.bounds.size.height >= H * 0.6 || (tool && ([tool isDescendantOfView:c] || [c isDescendantOfView:tool])) || c.tag == kWCGTagBottomGlassCtr) break;
        BOOL hasTable = NO;
        for (UIView *s in c.subviews) if ([s isKindOfClass:[UITableView class]] && s.bounds.size.height > H * 0.4) { hasTable = YES; break; }
        if (hasTable) break;
        WCGPMHideOne(c);
    }
}
static void WCGPMHidePanelsIn(UIWindow *w) {
    Class c = NSClassFromString(@"SelectAttachmentView");   // 设备诊断 `plus menu harvest … panel=SelectAttachmentView`
    if (!c || !w) return;
    NSMutableArray *q = [NSMutableArray arrayWithObject:w];
    NSUInteger i = 0;
    while (i < q.count && i < 3000) {
        UIView *x = q[i++];
        if (x.tag == kWCGTagPlusMenu || x.tag == kWCGTagBottomGlassCtr) continue;
        if ([x isKindOfClass:c]) {
            if (![gPMHiddenPanels containsObject:x] && x.alpha > 0.01) {
                if (!gPMHiddenPanels) gPMHiddenPanels = [NSHashTable weakObjectsHashTable];
                objc_setAssociatedObject(x, &kPMSavedAlphaKey, @(x.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [gPMHiddenPanels addObject:x];
                x.alpha = 0;
            }
            continue;
        }
        if ([x isKindOfClass:[UITableView class]] && x.bounds.size.height > w.bounds.size.height * 0.5) continue;
        [q addObjectsFromArray:x.subviews];
    }
}
static void WCGPMRestorePanels(void) {
    for (UIView *x in [gPMHiddenPanels.allObjects copy]) {
        NSNumber *a = objc_getAssociatedObject(x, &kPMSavedAlphaKey);
        x.alpha = a ? a.doubleValue : 1;
        objc_setAssociatedObject(x, &kPMSavedAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [gPMHiddenPanels removeAllObjects];
}
// 开收原生面板时微信会挪聊天表格（滚到底 / 改 inset）：读之前记下位置，收起后内容没变就放回去
static __weak UITableView *gPMTable = nil;
static CGPoint gPMTableOff;
static CGSize gPMTableCS;
static CGRect gPMTableFrame;               // 0.1-4g 第 2 项：预读前表格 frame / inset、输入栏 frame，收起后换回
static UIEdgeInsets gPMTableInset;
static __weak UIView *gPMLockTool = nil;
static CGRect gPMLockToolFrame;
static void WCGPMTableSave(UIViewController *chat) {
    UITableView *best = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:chat.view];
    NSUInteger i = 0;
    while (i < q.count && i < 400) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UITableView class]]) { if (!best || x.bounds.size.height > best.bounds.size.height) best = (UITableView *)x; continue; }
        if (x.tag == kWCGTagPlusMenu || x.tag == kWCGTagBottomGlassCtr) continue;
        [q addObjectsFromArray:x.subviews];
    }
    if (best.isDecelerating || best.isDragging) [best setContentOffset:best.contentOffset animated:NO];   // 0.1-4g 第 9 项：先停住惯性
    gPMTable = best; gPMTableOff = best.contentOffset; gPMTableCS = best.contentSize;
    gPMTableFrame = best.frame; gPMTableInset = best.contentInset;
}
// 0.1-4g 第 2 项：收起后输入栏 / 表格的 frame、inset 不一样了 → 不带动画换回，去掉微信加在上面的位移动画
static void WCGPMLockRestore(void) {
    UIView *tool = gPMLockTool;
    gPMLockTool = nil;
    UITableView *tv = gPMTable;
    NSMutableString *what = [NSMutableString string];
    WCGPMNoAnim(^{
        if (tool && !CGRectEqualToRect(tool.frame, gPMLockToolFrame)) { tool.frame = gPMLockToolFrame; [what appendString:@"tool,"]; }
        if (tool) [tool.layer removeAllAnimations];
        if (tv && !CGRectEqualToRect(tv.frame, gPMTableFrame)) { tv.frame = gPMTableFrame; [what appendString:@"table,"]; }
        if (tv && !UIEdgeInsetsEqualToEdgeInsets(tv.contentInset, gPMTableInset)) { tv.contentInset = gPMTableInset; [what appendString:@"inset,"]; }
        if (tv) [tv.layer removeAllAnimations];
    });
    if (what.length) WCGDiagOnChange([NSString stringWithFormat:@"plus fallback lock restored %@", what], nil);
}
static void WCGPMTableRestore(void) {
    if (gPMRunLocked) WCGPMLockRestore();
    UITableView *tv = gPMTable;
    gPMTable = nil;
    BOOL wasSuppress = gPMSuppressScroll;
    if (wasSuppress) gPMSuppressUntil = CACurrentMediaTime() + 0.5;
    gPMSuppressScroll = NO;
    if (!tv) return;
    CGPoint from = tv.contentOffset;
    BOOL moved = !CGPointEqualToPoint(tv.contentOffset, gPMTableOff);
    if (moved && CGSizeEqualToSize(tv.contentSize, gPMTableCS)) {
        CGFloat maxY = MAX(tv.contentSize.height + tv.adjustedContentInset.bottom - tv.bounds.size.height, -tv.adjustedContentInset.top);
        CGPoint o = CGPointMake(gPMTableOff.x, MIN(MAX(gPMTableOff.y, -tv.adjustedContentInset.top), maxY));
        WCGPMNoAnim(^{ [tv setContentOffset:o animated:NO]; });
        WCGDiagOnChange(@"plus fallback table offset restored", nil);
    }
    if (wasSuppress && (moved || gPMSuppressedN)) {
        static int n = 0;
        if (n++ < 20) WCGDiagLog([NSString stringWithFormat:@"plus fallback keep offset from=%.0f to=%.0f suppressed=%d", from.y, tv.contentOffset.y, gPMSuppressedN]);
    }
    gPMSuppressedN = 0;
}
static void WCGPMRestorePanelsLater(void) {   // 0.1-4g：微信收面板可能还有滑下去的动画：透明多留 0.6 秒再换回（之后面板已在屏幕外 / 收好）
    NSUInteger g = gPMGen;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (g == gPMGen && !gPMBusy) WCGPMRestorePanels(); });
}
static void WCGPMCoverOff(NSString *why);
static void WCGPMHarvestDone(NSString *then, UIView *tool) {
    BOOL pre = gPMRunLocked;
    WCGPMTableRestore();
    gPMBusy = NO;
    if (pre) WCGPMRestorePanelsLater(); else WCGPMRestorePanels();   // 0.1-4h：兜底时面板收起的滑下去动画也看不见
    gPMThenTitle = nil;
    WCGPMCoverOff(@"done");   // 0.1-4h 第 7 项：面板已收好（同一拍），先拿掉静态截图再触发这一项（弹出的页面动画看得见）
    if (then.length && tool.window) WCGPMFireTitle(tool, then, gPMThenT0, @"harvest");
}
// sync = 开面板的同一拍：找不到返回 NO（调用方再安排下一拍）
static BOOL WCGPMHarvestStep(UIView *tool, id sender, UIView *plus, BOOL kbUp, NSUInteger gen, int tries, int method, NSString *openVia, BOOL sync) {
    if (gen != gPMGen) return YES;
    if (!tool.window) { WCGPMFallbackLog(@"tool gone"); WCGPMLockedLog(NO, @"why=toolgone"); gPMBusy = NO; WCGPMRestorePanels(); return YES; }
    UIWindow *w = tool.window;
    if (!sync) WCGPMHidePanelsIn(w);
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    UITextView *input = [chat isKindOfClass:[UIViewController class]] ? WCGFindInputTextView(chat) : nil;
    NSArray *hits = nil;
    UIView *panel = nil;
    @try { panel = WCGPMFindPanel(w, plus, input, &hits); } @catch (__unused NSException *e) { panel = nil; }
    NSArray<WCGPlusItem *> *items = nil;
    NSString *kind = nil; NSInteger pages = 0;
    if (panel && gPMRunLocked) WCGPMHidePanelChain(panel, tool);   // 0.1-4g 第 2 项：预读时面板 + 它的容器一直透明
    if (panel) { @try { items = WCGPMCollect(panel, hits, &kind, &pages); } @catch (NSException *e) { items = nil; WCGPMFallbackLog([NSString stringWithFormat:@"collect EXC %@", e.reason]); } }
    if (items.count < 3) {
        if (sync) return NO;
        if (tries < 12) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMHarvestStep(tool, sender, plus, kbUp, gen, tries + 1, method, openVia, NO); });
            return YES;
        }
        if (!panel) {   // 这条路没开出面板：换下一条
            int next = WCGPMNextMethod(method, tool, plus);
            if (next >= 0) {
                __block NSString *v2 = nil;
                WCGPMNoAnim(^{ v2 = WCGPMNativeToggleWith(next, tool, plus, sender); [chat.view layoutIfNeeded]; });
                WCGDiagOnChange([NSString stringWithFormat:@"plus menu native try m=%d via=%@ (m=%d %@ opened nothing)", next, v2 ?: @"-", method, openVia ?: @"-"], nil);
                dispatch_async(dispatch_get_main_queue(), ^{ WCGPMHarvestStep(tool, sender, plus, kbUp, gen, 0, next, v2, NO); });
                return YES;
            }
        }
        WCGPMFallbackLog(panel ? [NSString stringWithFormat:@"fewitems n=%lu", (unsigned long)items.count] : [NSString stringWithFormat:@"nopanel last=%@", openVia ?: @"-"]);
        WCGPMLockedLog(NO, panel ? @"mode=async why=fewitems" : @"mode=async why=nopanel");
        if (gPMRunLocked && panel && !gPMThenTitle.length) { WCGPMNoAnim(^{ WCGPMNativeToggleWith(method, tool, plus, sender); [chat.view layoutIfNeeded]; }); WCGPMTableRestore(); }   // 预读读不到：收回去，不留原生面板
        gPMTable = nil; gPMSuppressScroll = NO; gPMLockTool = nil;
        gPMBusy = NO; gPMThenTitle = nil;
        WCGPMRestorePanels();   // 点项时读不到：原生面板就留着（= 微信原样）
        return YES;
    }
    if (gPMNativeMethod != method) { gPMNativeMethod = method; WCGDiagLog([NSString stringWithFormat:@"plus menu native ok m=%d via=%@", method, openVia ?: @"-"]); }
    if (gPMDumpPending) { WCGDiagLog(gPMDumpPending); gPMDumpPending = nil; }
    @try { WCGPMApiDump(chat, tool, items); } @catch (__unused NSException *e) {}
    @try { WCGPMIndexMapHarvest(panel, tool); } @catch (NSException *e) { WCGDiagOnChange(@"plus index skip why=exc", [NSString stringWithFormat:@"plus index skip why=exc %@", e.reason]); }   // 0.1-4i 第 7 项
    if (WCGShotSendEnabled()) { @try { WCGShotScan(@"panel"); } @catch (__unused NSException *e) {} }   // 0.1-4e 第 7 项：面板开着时微信的最近截图建议也许在
    WCGPMNoAnim(^{
        WCGPMNativeToggleWith(method, tool, plus, sender);
        if (!kbUp && input.isFirstResponder) [input resignFirstResponder];
        [chat.view layoutIfNeeded];
    });
    if (!WCGPMPanelShown(panel)) WCGPMTableRestore();   // 同一拍收好了就同一拍放回（用户看不到挪动）
    gPMItems = items; gPMTool = tool; gPMPanel = panel;
    WCGPMSaveHarvestOrder(items);
    NSString *pcls = NSStringFromClass(object_getClass(panel));
    NSString *mode = sync ? @"sync" : @"async";
    if (!WCGPMPanelShown(panel)) {   // 同一拍已经收好
        WCGDiagOnChange([NSString stringWithFormat:@"plus menu harvest n=%lu pages=%ld kind=%@ panel=%@ collapsed=1", (unsigned long)items.count, (long)pages, kind, pcls], nil);
        WCGPMLockedLog(YES, [NSString stringWithFormat:@"mode=%@ n=%lu", mode, (unsigned long)items.count]);
        WCGPMHarvestDone(gPMThenTitle, tool);
        return YES;
    }
    __weak UIView *wt = tool, *wpan = panel;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen != gPMGen) return;
        BOOL collapsed = !WCGPMPanelShown(wpan);
        WCGDiagOnChange([NSString stringWithFormat:@"plus menu harvest n=%lu pages=%ld kind=%@ panel=%@ collapsed=%d", (unsigned long)items.count, (long)pages, kind, pcls, collapsed], nil);
        WCGPMLockedLog(collapsed, [NSString stringWithFormat:@"mode=%@ n=%lu collapsed=%d", mode, (unsigned long)items.count, collapsed]);
        if (!collapsed) { WCGPMFallbackLog(@"collapse failed"); gPMTable = nil; gPMSuppressScroll = NO; gPMLockTool = nil; gPMBusy = NO; gPMThenTitle = nil; WCGPMRestorePanels(); return; }   // 收不起来：面板就留着（= 微信原样）
        WCGPMHarvestDone(gPMThenTitle, wt);
    });
    return YES;
}
static void WCGPMHarvestRun(UIView *tool, id sender, UIView *plus, NSString *thenTitle, CFTimeInterval t0, BOOL locked) {
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    UIWindow *w = tool.window;
    if (gPMBusy) { if (thenTitle.length) { gPMThenTitle = [thenTitle copy]; gPMThenT0 = t0; } return; }
    if (![chat isKindOfClass:[UIViewController class]] || !w) { WCGPMOpenNative(tool, @"nochat"); return; }
    int method = gPMNativeMethod >= 0 ? gPMNativeMethod : WCGPMNextMethod(-1, tool, plus);
    if (method < 0) { WCGPMFallbackLog(@"nonative"); return; }
    UITextView *input = WCGFindInputTextView(chat);
    BOOL kbUp = input.isFirstResponder;
    gPMThenTitle = [thenTitle copy]; gPMThenT0 = t0;
    gPMBusy = YES; gPMBusyAt = CACurrentMediaTime();
    gPMRunLocked = locked; gPMRunT0 = CACurrentMediaTime();
    WCGPMTableSave(chat);
    if (locked) {   // 0.1-4h 第 7 项（原 0.1-4g 预读那套）：兜底开原生面板时（静态截图盖着）已有的面板先透明、记下输入栏 frame、吞掉滚到底
        WCGPMHidePanelsIn(w);
        gPMLockTool = tool; gPMLockToolFrame = tool.frame;
        gPMSuppressScroll = YES; gPMSuppressedN = 0;
    }
    NSUInteger gen = ++gPMGen;
    __block NSString *via = nil;
    WCGPMNoAnim(^{
        via = WCGPMNativeToggleWith(method, tool, plus, sender);
        [chat.view layoutIfNeeded];
    });
    if (WCGPMHarvestStep(tool, sender, plus, kbUp, gen, 0, method, via, YES)) return;
    WCGPMHidePanelsIn(w);   // 同一拍没建好：先把（可能已经在的）面板设透明，下一拍再找
    dispatch_async(dispatch_get_main_queue(), ^{ WCGPMHarvestStep(tool, sender, plus, kbUp, gen, 0, method, via, NO); });
}

// 点了加号（不管从哪条路来）：已有菜单 = 收起；读面板中 = 吞掉；原生面板开着（兜底开的）= 照旧让微信收它；读过 = 直接弹；没读过 = 读
// ================= 0.1-4i 第 2 项：⊕系统菜单（tag 88，WCGlowPlusSysMenu，默认关，依赖 81）=================
// 点 ⊕（我们接管的那一下）→ 聊天页上 ⊕ 圆玻璃那块放一个透明 UIButton（不接触摸：hitTest 一律 nil，⊕ 自己的长按 / 左滑 / 下滑手势不受影响），
//   menu = 和我们菜单同样的项（保存的顺序 / 默认表，去掉隐藏项；SF Symbol 同），showsMenuAsPrimaryAction = YES，调公开的 performPrimaryAction（iOS 17.4+）弹出系统菜单。
//   点项 = 等菜单收起动画完（0.7 秒保底）→ 同我们菜单的那条路（固定方法名直接调 / 序号 / 读过的活项 / 截图兜底）。
//   没有 performPrimaryAction、或 0.35 秒内系统菜单没出来（willDisplayMenu 没回调）→ 这次退回我们的菜单。截图气泡 / 原图放不进系统菜单，也不浮在它上面（菜单在别的层）：跳过。
//   `sysmenu plus on= items=`（变了才记）、`sysmenu plus fallback why=noppa|noshow|exc`、`sysmenu plus shot=skip`（一次）、`sysmenu plus act= via=anim|timer`（≤20）
static BOOL WCGPlusSysMenuRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyPlusSysMenu]; }
BOOL WCGPlusSysMenuEnabled(void) { WCG_PREF_CACHED(BOOL, WCGPlusMenuRead() && WCGPlusSysMenuRead()); }
// 0.1-4n：宿主按钮长得像 ⊕（同 frame / 圆角、玻璃底 + ⊕ 图标快照 = wcgFace），系统菜单从它长出来；弹前结束 ⊕ 按下、真 ⊕ 藏起来，
//   菜单收完（willEnd 的 animator completion）同一拍 face 藏、真 ⊕ 换回；没弹出 / 异常 / 看门狗也换回。项顺序固定（照片在上）。`sysmenu plus src=glass`
@interface WCGPMSysHost : UIButton
@property (nonatomic) BOOL wcgShown;
@property (nonatomic, copy) void (^wcgPending)(void);
@property (nonatomic, strong) UIView *wcgFace;
@property (nonatomic, weak) UIVisualEffectView *wcgFaceGlass;
@property (nonatomic, weak) UIImageView *wcgFaceSym;
@end
@implementation WCGPMSysHost
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e { return nil; }
- (void)wcgFaceOff:(NSString *)why {
    [UIView performWithoutAnimation:^{ self.wcgFace.hidden = YES; WCGPMPlusRestoreFor(self, why); }];
}
- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willDisplayMenuForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:interaction willDisplayMenuForConfiguration:configuration animator:animator];
    self.wcgShown = YES;
    WCGPMPlusHideExtend(self, 120);
}
- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willEndForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:interaction willEndForConfiguration:configuration animator:animator];
    WCGPMPlusHideExtend(self, 1.5);
    void (^p)(void) = self.wcgPending;
    __weak WCGPMSysHost *ws = self;
    void (^run)(void) = ^{
        WCGPMSysHost *s = ws;
        if (!s) return;
        [s wcgFaceOff:@"sysend"];
        if (!p || s.wcgPending != p) return;
        s.wcgPending = nil; p();
    };
    if (animator) [animator addCompletion:run]; else dispatch_async(dispatch_get_main_queue(), run);
}
@end
static char kPMSysHostKey;
static int gPMSysActN = 0;
static BOOL WCGPMSysShow(UIView *tool, UIView *plus) {
    UIViewController *chat = [tool respondsToSelector:@selector(baseMsgContentViewController)] ? [(MMInputToolView *)tool baseMsgContentViewController] : nil;
    if (![chat isKindOfClass:[UIViewController class]] || !chat.view.window) return NO;
    UIView *root = chat.view;
    SEL ppa = NSSelectorFromString(@"performPrimaryAction");
    if (![UIButton instancesRespondToSelector:ppa]) { WCGDiagOnChange(@"sysmenu plus fallback why=noppa", nil); return NO; }
    NSArray<NSString *> *titles = WCGPMDisplayTitles(NULL);
    if (!titles.count) return NO;
    WCGPMSysHost *host = objc_getAssociatedObject(root, &kPMSysHostKey);
    if (!host) {
        host = [WCGPMSysHost buttonWithType:UIButtonTypeCustom];
        host.backgroundColor = [UIColor clearColor];
        host.clipsToBounds = YES;
        host.accessibilityElementsHidden = YES;
        objc_setAssociatedObject(root, &kPMSysHostKey, host, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGRect pr = (plus && plus.window) ? [plus convertRect:plus.bounds toView:root] : CGRectMake(root.bounds.size.width - 52, root.bounds.size.height - root.safeAreaInsets.bottom - 50, 40, 40);
    CGRect srcG = (plus && plus.window) ? WCGPMSourceGlassRect(plus, root, pr) : pr;
    if (host.superview != root) [root addSubview:host]; else [root bringSubviewToFront:host];
    host.frame = srcG;
    host.layer.cornerRadius = MIN(srcG.size.width, srcG.size.height) / 2.0;
    host.layer.cornerCurve = kCACornerCurveContinuous;
    // 0.1-4n：face = ⊕ 的样子（玻璃底 + 图标快照，藏真 ⊕ 之前拍）
    BOOL sf = NO;
    UIImage *symImg = (plus && plus.window) ? WCGPMPlusSnap(plus, &sf) : nil;
    @try {
        if (!host.wcgFace) {
            UIView *face = [[UIView alloc] initWithFrame:host.bounds];
            face.userInteractionEnabled = NO;
            face.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            UIVisualEffectView *fg = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
            fg.userInteractionEnabled = NO; fg.clipsToBounds = YES;
            fg.layer.cornerCurve = kCACornerCurveContinuous;
            fg.frame = face.bounds; fg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [face addSubview:fg];
            UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
            iv.userInteractionEnabled = NO; iv.contentMode = UIViewContentModeCenter;
            [face addSubview:iv];
            [host addSubview:face];
            host.wcgFace = face; host.wcgFaceGlass = fg; host.wcgFaceSym = iv;
        }
        [UIView performWithoutAnimation:^{
            host.wcgFace.frame = host.bounds;
            host.wcgFaceGlass.layer.cornerRadius = host.layer.cornerRadius;
            UIImageView *iv = host.wcgFaceSym, *tmp = WCGPMPlusSymView(symImg, plus, root, srcG);
            iv.image = symImg;
            if (tmp) { iv.bounds = tmp.bounds; iv.center = tmp.center; }
            host.wcgFace.hidden = (symImg == nil);
        }];
        if (symImg) WCGDiagOnChange([NSString stringWithFormat:@"sysmenu plus src=glass sym=%@", sf ? @"sf" : @"snap"], nil);
    } @catch (__unused NSException *e) { host.wcgFace.hidden = YES; }
    gPMShown = titles;
    [WCGPMTarget shared].tool = tool;
    NSMutableArray *acts = [NSMutableArray array];
    __weak UIView *wt = tool;
    __weak WCGPMSysHost *wh = host;
    for (NSString *t in titles) {
        NSString *title = [t copy];
        [acts addObject:[UIAction actionWithTitle:title image:WCGPlusMenuSymbol(title, 17) identifier:nil handler:^(__unused UIAction *a) {
            CFTimeInterval t0 = CACurrentMediaTime();
            void (^go)(void) = ^{ UIView *tl = wt; if (!tl.window) return; if (gPMSysActN++ < 20) WCGDiagLog([NSString stringWithFormat:@"sysmenu plus act=%@", title]); WCGPMRunTitle(tl, title, t0); };
            WCGPMSysHost *h = wh;
            if (!h) { go(); return; }
            h.wcgPending = go;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPMSysHost *h2 = wh; if (h2 && h2.wcgPending == go) { h2.wcgPending = nil; go(); } });
        }]];
    }
    host.menu = [UIMenu menuWithTitle:@"" children:acts];
    host.showsMenuAsPrimaryAction = YES;
    if (@available(iOS 16.0, *)) host.preferredMenuElementOrder = UIContextMenuConfigurationElementOrderFixed;   // 0.1-4n：照片在上（和我们的菜单一样）
    host.wcgShown = NO;
    if (!host.wcgFace.hidden && plus.window) {   // 0.1-4n：结束 ⊕ 按下、藏真 ⊕（face 顶替）
        UIView *hg = WCGInputGlassFor(plus);
        if (hg) WCGGlassMorphHold(hg, @"plus", @"sysmenu", 0.8);
        WCGPMPlusHide(plus, host, 1.0);
    }
    @try { ((void (*)(id, SEL))objc_msgSend)(host, ppa); }
    @catch (NSException *e) { [host wcgFaceOff:@"sys-exc"]; WCGDiagOnChange(@"sysmenu plus fallback why=exc", [NSString stringWithFormat:@"sysmenu plus fallback why=exc %@", e.reason]); return NO; }
    WCGHapticTick();
    WCGDiagOnChange([NSString stringWithFormat:@"sysmenu plus on=1 items=%lu", (unsigned long)titles.count], nil);
    if (WCGShotSendEnabled()) WCGDiagOnChange(@"sysmenu plus shot=skip", nil);
    __weak UIView *wp = plus;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        WCGPMSysHost *h = wh; UIView *tl = wt;
        if (h && !h.wcgShown) [h wcgFaceOff:@"noshow"];
        if (!h || h.wcgShown || !tl.window) return;
        WCGDiagOnChange(@"sysmenu plus fallback why=noshow", nil);
        @try { WCGPMShow(tl, wp, CACurrentMediaTime()); } @catch (__unused NSException *e) {}
    });
    return YES;
}
static BOOL WCGPMHandle(UIView *tool, UIView *plus, id sender) {
    if (gPMBusy && CACurrentMediaTime() - gPMBusyAt > 3.0) {   // 保险：读面板卡住了 → 放开、面板透明换回
        gPMBusy = NO; gPMGen++;
        WCGPMRestorePanels();
        WCGPMFallbackLog(@"busy timeout");
    }
    if (gPMOverlay) { WCGPMDismiss(YES); return YES; }   // 0.1-4e：菜单开着时再点 ⊕ 一定收（预读在跑也收）
    if (gPMBusy) return YES;   // 正在读面板：吞掉
    if (gPMTool == tool && WCGPMPanelShown(gPMPanel)) return NO;   // 微信面板正开着（兜底打开的）：照旧让 ⊕ 收它
    // 0.1-4d：马上弹（保存的标题 / 默认表），不再先开收微信面板；读面板挪到点菜单项时
    if (WCGPlusSysMenuEnabled()) {   // 0.1-4i 第 2 项：系统菜单（不行 = 下面我们的菜单）
        BOOL ok = NO;
        @try { ok = WCGPMSysShow(tool, plus); } @catch (NSException *e) { ok = NO; WCGPMPlusRestore(@"sys-exc"); WCGDiagOnChange(@"sysmenu plus fallback why=exc", [NSString stringWithFormat:@"sysmenu plus fallback why=exc %@", e.reason]); }
        if (ok) return YES;
    }
    @try { WCGPMShow(tool, plus, CACurrentMediaTime()); } @catch (NSException *e) { WCGPMFallbackLog([NSString stringWithFormat:@"show EXC %@", e.reason]); return NO; }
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
    // 0.1-4e 第 3 项：⊕ 按下缩到 0.92、抬起弹簧回（聊天页玻璃已经装了按下动画就只改比例，目标仍是 ⊕ + 它后面的圆玻璃）
    if (!WCGPressAnimInstalled(plus)) WCGPressAnimAttach(plus, @[plus]);
    WCGPressAnimSetScale(plus, 0.92);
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

// 0.1-4g 第 9 项：预读期间（+ 收起后 0.5 秒）吞掉微信的滚到底（两个方法设备 jump api dump 里有；只在标记在时不调原方法）
static BOOL WCGPMShouldSuppressScroll(void) {
    if (!(gPMSuppressScroll && gPMBusy) && CACurrentMediaTime() >= gPMSuppressUntil) return NO;
    gPMSuppressedN++;
    WCGDiagOnChange(@"plus fallback suppressed scroll", nil);
    return YES;
}
%hook BaseMsgContentViewController
- (void)ScrollToBottomAnimated:(BOOL)animated {
    if (WCGPMShouldSuppressScroll()) return;
    %orig;
}
- (void)ScrollToBottomAnimatedAndLoadMoreNode {
    if (WCGPMShouldSuppressScroll()) return;
    %orig;
}
%end
