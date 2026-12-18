// WeChatReuse · Sort
// 多选拖动排序 + 恢复原顺序（ReuseSortDragController、CommonMessageCellView / ChatTimeCellView layoutSubviews）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static BOOL ReuseSortInputBarVisible(UIViewController *vc);
static UIView *ReuseSortFindToolbarContainer(UIView *v, UIView *root, int depth);
static BOOL ReuseSortMultiSelectActiveTitleFirstRaw(UIViewController *vc);
static NSString *ReuseSortMove(UIViewController *chatVC, UITableView *tv, CMessageWrap *src, CMessageWrap *next, CMessageWrap *prevHint, NSInteger barSide);
static NSString *ReuseSortMoveTime(UIViewController *chatVC, UITableView *tv, id timeNode, CMessageWrap *next, CMessageWrap *prevHint);
static id ReuseSortTimeNodeForCell(UITableViewCell *cell);
static NSString *ReuseSortRestoreChat(UIViewController *chatVC, UITableView *tv);
static void ReuseSortRecordOriginals(NSString *chat, NSArray *wraps);
static void ReuseSortReapplyVisible(UIViewController *chatVC);
static UIView *ReuseSortFindCheckbox(UIView *root, UITableViewCell *cell, int depth);
static void ReuseSortReapplyVisible(UIViewController *chatVC);

// v73 防撤回标签：消息 cell 排版完，照气泡位置贴/藏红色「已撤回」。
// ---------- 0.0-4：多选界面拖动排序 ----------
// 多选界面每条消息最左边加一个拖动把柄（只是画出来的竖排小点，不挡点按）。
// 按住把柄那一条（左边 26pt）就能拖：消息截图浮起跟手，绿线标出落点，
// 换落点轻震，松手按新位置改这条消息的发送时间（微信按时间排序），
// 前后同一秒就把后面几条往后挤 1 秒，再写本机数据库、刷新列表。
// 写库的方法在运行时找；没找到或出错时，诊断信息存起来，
// 设置面板「聊天页面」里「复制排序诊断」能复制出来发给我。
NSString * const kReuseSortDiagKey = kReuseKeySortDiag;
static __weak UIView *gReuseSortBar = nil;   // 0.0-6：多选底部工具栏
static UIViewController *ReuseSortChatVCForView(UIView *v) {
    Class c1 = NSClassFromString(@"BaseMsgContentViewController");
    if (!c1) return nil;
    for (UIResponder *r = v; r; r = r.nextResponder) {
        if ([r isKindOfClass:c1]) return (UIViewController *)r;
    }
    return nil;
}
static BOOL ReuseSortLabelHasPrefix(UIView *v, int depth) {
    // 0.0-5：只认看得见的（隐藏或透明的旧标题不算）
    if (!v || depth < 0 || v.hidden || v.alpha < 0.01 || !v.window) return NO;
    if ([v isKindOfClass:[UILabel class]]) {
        NSString *t = ((UILabel *)v).text;
        if ([t hasPrefix:@"已选择"] || [t hasPrefix:@"选择消息"]) return YES;
    }
    for (UIView *s in v.subviews) if (ReuseSortLabelHasPrefix(s, depth - 1)) return YES;
    return NO;
}
// 是否在多选：先试几个常见的属性名（找到能用的就记住），再看标题是不是「已选择…」。
static BOOL ReuseSortMultiSelectActive(UIViewController *vc) {
    if (!vc) return NO;
    static NSMutableDictionary *workingKey = nil;
    if (!workingKey) workingKey = [NSMutableDictionary dictionary];
    NSString *cls = NSStringFromClass([vc class]);
    NSString *known = workingKey[cls];
    NSArray *keys = known ? (known.length ? @[known] : @[]) : @[@"isMultiSelectMode", @"isInMultiSelectMode", @"m_bIsMultiSelectMode",
        @"m_isMultiSelectMode", @"m_bMultiSelect", @"m_bMultiSelectMode", @"isMultiSelect", @"multiSelectMode", @"m_bIsInMultiSelect"];
    for (NSString *k in keys) {
        id v = nil;
        @try { v = [vc valueForKey:k]; } @catch (__unused NSException *e) { continue; }
        if (![v respondsToSelector:@selector(boolValue)]) continue;
        if (!known) { workingKey[cls] = k; known = k; }
        if ([v boolValue]) return YES;
        break;
    }
    if (!known) workingKey[cls] = @"";
    return NO;
}
static NSString *gReuseSortModeVia = @"";

// 0.0-6：结果缓存 0.15 秒（滚动时每个 cell 排版都会问，不能每次都遍历视图树）。
static BOOL ReuseSortMultiSelectActiveTitleFirst(UIViewController *vc) {
    static __weak UIViewController *lastVC = nil;
    static CFTimeInterval lastT = 0;
    static BOOL lastV = NO;
    CFTimeInterval now = CACurrentMediaTime();
    if (vc && vc == lastVC && now - lastT < 0.15) return lastV;
    lastV = ReuseSortMultiSelectActiveTitleFirstRaw(vc);
    lastVC = vc;
    lastT = now;
    return lastV;
}
static BOOL ReuseSortMultiSelectActiveTitleFirstRaw(UIViewController *vc) {
    if (!vc) return NO;
    // 0.0-6：底部输入栏看得见就不算多选（退出多选后标题/属性可能还残留）；
    // 但如果多选工具栏也找得到（微信把工具栏盖在输入栏上面的情况），以工具栏为准。
    if (ReuseSortInputBarVisible(vc) && !ReuseSortFindToolbarContainer(vc.view, vc.view, 8)) return NO;
    // 0.0-5：标题优先。看到过一次「已选择…」标题，以后就只认标题，
    // 属性名那条路只在从没见过标题时兜底（防止属性一直是 YES 导致退出后把柄不消失）。
    static BOOL titleSeen = NO;
    BOOL t = [vc.navigationItem.title hasPrefix:@"已选择"] ||
             ReuseSortLabelHasPrefix(vc.navigationItem.titleView, 3) ||
             ReuseSortLabelHasPrefix(vc.navigationController.navigationBar, 5);
    if (t) { titleSeen = YES; gReuseSortModeVia = @"title"; return YES; }
    if (titleSeen) return NO;
    BOOL k = ReuseSortMultiSelectActive(vc);
    if (k) gReuseSortModeVia = @"key";
    return k;
}
static UIView *ReuseSortMessageCellView(UIView *v, int depth) {
    static Class cmc = nil;
    if (!cmc) cmc = NSClassFromString(@"CommonMessageCellView");
    if (!v || depth < 0) return nil;
    if (cmc && [v isKindOfClass:cmc]) return v;
    for (UIView *s in v.subviews) { UIView *f = ReuseSortMessageCellView(s, depth - 1); if (f) return f; }
    return nil;
}
static char kReuseSortWrapCacheKey;
static CMessageWrap *ReuseSortWrapForCellView(UIView *cellView) {
    if (!cellView) return nil;
    id vm = nil;
    @try { vm = [(CommonMessageCellView *)cellView viewModel]; } @catch (__unused NSException *e) {}
    id holder = vm ?: cellView;
    CMessageWrap *w = objc_getAssociatedObject(holder, &kReuseSortWrapCacheKey);
    if (w) return w;
    for (NSString *s in @[@"messageWrap", @"msgWrap"]) {
        SEL sel = NSSelectorFromString(s);
        if (vm && [vm respondsToSelector:sel]) {
            @try { id x = ((id (*)(id, SEL))objc_msgSend)(vm, sel); if ([x isKindOfClass:%c(CMessageWrap)]) { w = x; break; } } @catch (__unused NSException *e) {}
        }
    }
    if (!w) w = ReuseWrapFromObject(vm ?: cellView);
    if (w) objc_setAssociatedObject(holder, &kReuseSortWrapCacheKey, w, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return w;
}
static CMessageWrap *ReuseSortWrapForTableCell(UITableViewCell *cell) {
    return ReuseSortWrapForCellView(ReuseSortMessageCellView(cell, 6));
}
static unsigned int ReuseSortTime(CMessageWrap *w) {
    @try { return [[w valueForKey:@"m_uiCreateTime"] unsignedIntValue]; } @catch (__unused NSException *e) {}
    return 0;
}

@interface ReuseSortDragController : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UITableView *tableView;
@property (nonatomic, weak) UIViewController *chatVC;
@property (nonatomic, weak) UITableViewCell *sourceCell;
@property (nonatomic, strong) CMessageWrap *sourceWrap;
@property (nonatomic, strong) id sourceTimeNode;   // 拖的是时间条时，它的 ChatTimeViewModel
@property (nonatomic, strong) UIView *snapshot;
@property (nonatomic, strong) UIView *indicator;
@property (nonatomic, assign) CGFloat touchOffsetY;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, assign) CGFloat lastY;
@property (nonatomic, strong) CMessageWrap *targetNext;   // 落在它前面；nil = 落在 targetPrev 后面
@property (nonatomic, strong) CMessageWrap *targetPrev;
@property (nonatomic, assign) BOOL hasTarget;
@property (nonatomic, assign) NSInteger barSide;   // 0 普通；1 落在时间条正上方（归前一段）；2 落在时间条正下方（归后一段）
@property (nonatomic, strong) UISelectionFeedbackGenerator *tick;
+ (instancetype)shared;
@end

@implementation ReuseSortDragController
+ (instancetype)shared { static ReuseSortDragController *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [self new]; }); return s; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    if (!ReuseMsgSortEnabled() || self.snapshot) return NO;
    UIView *cell = g.view;
    if (![cell isKindOfClass:[UITableViewCell class]]) return NO;
    if (!ReuseSortMultiSelectActiveTitleFirst(ReuseSortChatVCForView(cell))) return NO;
    // 时间条没有圆圈，整行都能长按拖。
    if (ReuseSortTimeNodeForCell((UITableViewCell *)cell)) return YES;
    // 0.0-7：只认按在多选圆圈上（四周放宽 10pt）；找不到圆圈就认最左边 40pt。
    CGPoint pt = [touch locationInView:cell];
    UIView *cb = ReuseSortFindCheckbox(cell, (UITableViewCell *)cell, 4);
    if (cb) return CGRectContainsPoint(CGRectInset([cb.superview convertRect:cb.frame toView:cell], -10, -10), pt);
    return pt.x <= 40;
}
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    switch (g.state) {
        case UIGestureRecognizerStateBegan: [self beginWith:g]; break;
        case UIGestureRecognizerStateChanged: self.lastY = [g locationInView:self.tableView].y; [self moveTo:self.lastY]; break;
        case UIGestureRecognizerStateEnded: [self finish:YES]; break;
        default: [self finish:NO]; break;
    }
}
- (void)beginWith:(UILongPressGestureRecognizer *)g {
    UITableViewCell *cell = (UITableViewCell *)g.view;
    UITableView *tv = nil;
    for (UIView *v = cell.superview; v; v = v.superview) if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    CMessageWrap *w = ReuseSortWrapForTableCell(cell);
    id timeNode = w ? nil : ReuseSortTimeNodeForCell(cell);
    if (!tv || (!w && !timeNode)) return;
    self.tableView = tv;
    self.chatVC = ReuseSortChatVCForView(tv);
    self.sourceCell = cell;
    self.sourceWrap = w;
    self.sourceTimeNode = timeNode;
    self.hasTarget = NO;
    UIView *snap = [cell snapshotViewAfterScreenUpdates:NO];
    snap.frame = [cell convertRect:cell.bounds toView:tv];
    snap.layer.shadowColor = [UIColor blackColor].CGColor;
    snap.layer.shadowOpacity = 0.25;
    snap.layer.shadowRadius = 12;
    snap.layer.shadowOffset = CGSizeMake(0, 6);
    [tv addSubview:snap];
    self.snapshot = snap;
    CGFloat y = [g locationInView:tv].y;
    self.touchOffsetY = y - snap.center.y;
    self.lastY = y;
    [UIView animateWithDuration:0.2 animations:^{
        snap.transform = CGAffineTransformMakeScale(1.03, 1.03);
        cell.alpha = 0.3;
    }];
    UIView *ind = [[UIView alloc] initWithFrame:CGRectMake(30, 0, tv.bounds.size.width - 42, 3)];
    ind.backgroundColor = [UIColor colorWithRed:0.03 green:0.76 blue:0.38 alpha:1];
    ind.layer.cornerRadius = 1.5;
    ind.hidden = YES;
    [tv addSubview:ind];
    self.indicator = ind;
    tv.scrollEnabled = NO;
    UIImpactFeedbackGenerator *imp = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [imp impactOccurred];
    self.tick = [UISelectionFeedbackGenerator new];
    [self.tick prepare];
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(onLink)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    [self moveTo:y];
}
// 手指靠近上下边缘时自动滚动。
- (void)onLink {
    UITableView *tv = self.tableView;
    if (!tv || !self.snapshot) return;
    CGFloat top = tv.contentOffset.y + tv.adjustedContentInset.top;
    CGFloat bottom = tv.contentOffset.y + tv.bounds.size.height - tv.adjustedContentInset.bottom;
    CGFloat dy = 0, edge = 70;
    if (self.lastY < top + edge) dy = -MAX(2, (top + edge - self.lastY) / 6);
    else if (self.lastY > bottom - edge) dy = MAX(2, (self.lastY - (bottom - edge)) / 6);
    if (dy == 0) return;
    CGFloat minY = -tv.adjustedContentInset.top;
    CGFloat maxY = MAX(minY, tv.contentSize.height - tv.bounds.size.height + tv.adjustedContentInset.bottom);
    CGFloat ny = MIN(MAX(tv.contentOffset.y + dy, minY), maxY);
    CGFloat real = ny - tv.contentOffset.y;
    if (fabs(real) < 0.1) return;
    tv.contentOffset = CGPointMake(tv.contentOffset.x, ny);
    self.lastY += real;
    [self moveTo:self.lastY];
}
- (void)moveTo:(CGFloat)y {
    UITableView *tv = self.tableView;
    if (!tv || !self.snapshot) return;
    self.snapshot.center = CGPointMake(self.snapshot.center.x, y - self.touchOffsetY);
    // 可见消息按位置排好，同一条消息拆成的几段合成一组。
    NSArray *cells = [tv.visibleCells sortedArrayUsingComparator:^NSComparisonResult(UITableViewCell *a, UITableViewCell *b) {
        return a.frame.origin.y < b.frame.origin.y ? NSOrderedAscending : (a.frame.origin.y > b.frame.origin.y ? NSOrderedDescending : NSOrderedSame);
    }];
    unsigned int srcID = ReuseWrapLocalID(self.sourceWrap);
    // 时间条也算一行：绿线能停在时间条上下，落点按它前后的消息算。
    NSMutableArray *groups = [NSMutableArray array];   // @[wrap或时间节点, minY, maxY, 是否时间条]
    for (UITableViewCell *c in cells) {
        CMessageWrap *w = ReuseSortWrapForTableCell(c);
        if (!w) {
            id tn = ReuseSortTimeNodeForCell(c);
            if (tn && tn != self.sourceTimeNode)
                [groups addObject:[@[tn, @(CGRectGetMinY(c.frame)), @(CGRectGetMaxY(c.frame)), @YES] mutableCopy]];
            continue;
        }
        unsigned int lid = ReuseWrapLocalID(w);
        if (lid == srcID) continue;
        NSMutableArray *last = groups.lastObject;
        if (last && ![last[3] boolValue] && ReuseWrapLocalID(last[0]) == lid) { last[2] = @(CGRectGetMaxY(c.frame)); continue; }
        [groups addObject:[@[w, @(CGRectGetMinY(c.frame)), @(CGRectGetMaxY(c.frame)), @NO] mutableCopy]];
    }
    CMessageWrap *next = nil, *prev = nil;
    CGFloat lineY = 0;
    NSInteger dropAt = (NSInteger)groups.count;
    for (NSInteger gi = 0; gi < (NSInteger)groups.count; gi++) {
        NSArray *g = groups[(NSUInteger)gi];
        CGFloat mid = ([g[1] doubleValue] + [g[2] doubleValue]) / 2.0;
        if (mid > y) { dropAt = gi; break; }
    }
    for (NSInteger gi = dropAt; gi < (NSInteger)groups.count; gi++) {
        if (![groups[(NSUInteger)gi][3] boolValue]) { next = groups[(NSUInteger)gi][0]; break; }
    }
    for (NSInteger gi = dropAt - 1; gi >= 0; gi--) {
        if (![groups[(NSUInteger)gi][3] boolValue]) { prev = groups[(NSUInteger)gi][0]; break; }
    }
    if (dropAt < (NSInteger)groups.count) lineY = [groups[(NSUInteger)dropAt][1] doubleValue];
    else if (groups.count) lineY = [groups.lastObject[2] doubleValue];
    // 落在时间条正上方归前一段、正下方归后一段，不然消息永远只能落到时间条下面。
    NSInteger side = 0;
    BOOL belowIsBar = dropAt < (NSInteger)groups.count && [groups[(NSUInteger)dropAt][3] boolValue];
    BOOL aboveIsBar = dropAt > 0 && [groups[(NSUInteger)dropAt - 1][3] boolValue];
    if (belowIsBar && prev) { side = 1; next = nil; }
    else if (aboveIsBar && next) side = 2;
    if (!next && !prev) return;
    BOOL changed = !self.hasTarget || self.targetNext != next || self.barSide != side || (!next && self.targetPrev != prev) ||
                   fabs((self.indicator.frame.origin.y + 1.5) - lineY) > 0.5;
    self.barSide = side;
    self.targetNext = next;
    self.targetPrev = prev;
    self.hasTarget = YES;
    self.indicator.hidden = NO;
    self.indicator.frame = CGRectMake(30, lineY - 1.5, tv.bounds.size.width - 42, 3);
    [tv bringSubviewToFront:self.indicator];
    [tv bringSubviewToFront:self.snapshot];
    if (changed) { [self.tick selectionChanged]; [self.tick prepare]; }
}
- (void)onRestoreTap:(UIButton *)sender {
    UIViewController *vc = ReuseSortChatVCForView(sender);
    if (!vc) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"恢复原顺序" message:@"把这个聊天里拖动过的消息改回原来的时间（只限已加载的消息）。" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"恢复" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
        NSString *err = ReuseSortRestoreChat(vc, ReuseFindTableView(vc.view));
        NSString *old = [[NSUserDefaults standardUserDefaults] stringForKey:kReuseSortDiagKey] ?: @"";
        ReuseSetPref(kReuseSortDiagKey, [old stringByAppendingFormat:@"\nrestore: %@ toolbar=%@\n", err ?: @"ok", gReuseSortBar ? NSStringFromClass([gReuseSortBar class]) : @"nil"]);
        UINotificationFeedbackGenerator *n = [UINotificationFeedbackGenerator new];
        [n notificationOccurred:err ? UINotificationFeedbackTypeWarning : UINotificationFeedbackTypeSuccess];
        if (err && [err hasPrefix:@"partial"]) {
            UIAlertController *b = [UIAlertController alertControllerWithTitle:@"还有没恢复的" message:@"有些拖过的消息还没加载，往上翻一翻再点一次恢复。" preferredStyle:UIAlertControllerStyleAlert];
            [b addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
            [vc presentViewController:b animated:YES completion:nil];
        }
    }]];
    [vc presentViewController:a animated:YES completion:nil];
}
- (void)finish:(BOOL)commit {
    [self.link invalidate];
    self.link = nil;
    UITableView *tv = self.tableView;
    UITableViewCell *cell = self.sourceCell;
    UIView *snap = self.snapshot, *ind = self.indicator;
    self.snapshot = nil;
    self.indicator = nil;
    tv.scrollEnabled = YES;
    [ind removeFromSuperview];
    [UIView animateWithDuration:0.2 animations:^{
        snap.alpha = 0;
        snap.transform = CGAffineTransformIdentity;
        cell.alpha = 1;
    } completion:^(__unused BOOL f) { [snap removeFromSuperview]; }];
    if (!commit || !self.hasTarget || (!self.sourceWrap && !self.sourceTimeNode)) return;
    NSString *err = self.sourceTimeNode
        ? ReuseSortMoveTime(self.chatVC, tv, self.sourceTimeNode, self.targetNext, self.targetPrev)
        : ReuseSortMove(self.chatVC, tv, self.sourceWrap, self.targetNext, self.targetPrev, self.barSide);
    UINotificationFeedbackGenerator *n = [UINotificationFeedbackGenerator new];
    [n notificationOccurred:err ? UINotificationFeedbackTypeError : UINotificationFeedbackTypeSuccess];
    self.sourceWrap = nil;
    self.sourceTimeNode = nil;
}
@end

// 在一个数组里把 src 那条挪到 next 前面（next 为 nil 就挪到 prev 后面）。按本地 ID 认。
static NSInteger ReuseSortIndexOf(NSArray *arr, unsigned int lid) {
    if (!lid) return NSNotFound;
    for (NSUInteger i = 0; i < arr.count; i++) {
        CMessageWrap *w = [arr[i] isKindOfClass:%c(CMessageWrap)] ? arr[i] : ReuseWrapFromObjectDepth(arr[i], 2, [NSMutableSet set]);
        if (w && ReuseWrapLocalID(w) == lid) return (NSInteger)i;
    }
    return NSNotFound;
}
static NSArray *ReuseSortReordered(NSArray *arr, unsigned int srcID, unsigned int nextID, unsigned int prevID) {
    NSInteger s = ReuseSortIndexOf(arr, srcID);
    if (s == NSNotFound) return nil;
    NSMutableArray *m = [arr mutableCopy];
    id obj = m[(NSUInteger)s];
    [m removeObjectAtIndex:(NSUInteger)s];
    NSInteger at = NSNotFound;
    if (nextID) at = ReuseSortIndexOf(m, nextID);
    else if (prevID) { NSInteger p = ReuseSortIndexOf(m, prevID); if (p != NSNotFound) at = p + 1; }
    if (at == NSNotFound) return nil;
    [m insertObject:obj atIndex:(NSUInteger)at];
    return m;
}
static NSString *ReuseSortMove(UIViewController *chatVC, UITableView *tv, CMessageWrap *src, CMessageWrap *next, CMessageWrap *prevHint, NSInteger barSide) {
    NSMutableString *diag = [NSMutableString stringWithFormat:@"WeChatReuse %@ 排序诊断\n", kReusePluginVersion];
    NSString *err = nil;
    @try { do {
        NSArray *nodes = nil;
        @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
        NSMutableArray *W = [NSMutableArray array];
        for (id node in ([nodes isKindOfClass:[NSArray class]] ? nodes : @[])) {
            CMessageWrap *w = [node isKindOfClass:%c(CMessageWrap)] ? node : ReuseWrapFromObjectDepth(node, 2, [NSMutableSet set]);
            if (w) [W addObject:w];
        }
        [diag appendFormat:@"nodes=%lu wraps=%lu\n", (unsigned long)nodes.count, (unsigned long)W.count];
        unsigned int srcID = ReuseWrapLocalID(src), nextID = ReuseWrapLocalID(next), prevID = ReuseWrapLocalID(prevHint);
        NSInteger si = ReuseSortIndexOf(W, srcID);
        if (si == NSNotFound) { err = @"src not in nodes"; [diag appendString:err]; break; }
        CMessageWrap *srcW = W[(NSUInteger)si];
        [W removeObjectAtIndex:(NSUInteger)si];
        NSInteger i = NSNotFound;
        if (nextID) i = ReuseSortIndexOf(W, nextID);
        else { NSInteger p = ReuseSortIndexOf(W, prevID); if (p != NSNotFound) i = p + 1; }
        if (i == NSNotFound) { err = @"target not in nodes"; [diag appendString:err]; break; }
        if (i == si && barSide == 0) { [diag appendString:@"same place, nothing to do"]; break; }
        CMessageWrap *prev = i > 0 ? W[(NSUInteger)i - 1] : nil;
        CMessageWrap *nx = i < (NSInteger)W.count ? W[(NSUInteger)i] : nil;
        // 算新时间
        NSMutableArray *changedWraps = [NSMutableArray array];
        NSMutableArray *changedTimes = [NSMutableArray array];
        unsigned int tp = prev ? ReuseSortTime(prev) : 0, tn = nx ? ReuseSortTime(nx) : 0, t = 0;
        // 时间条旁边：上方归前一段（紧跟前一条），下方归后一段（紧贴后一条），
        // 这样重新进聊天微信按时间重画时间条时位置不变。
        if (barSide == 1 && prev && (!nx || tn >= tp + 2)) t = tp + 1;
        else if (barSide == 2 && nx && (!prev || tn >= tp + 2) && tn > 1) t = tn - 1;
        else if (prev && nx && tn >= tp + 2) t = tp + (tn - tp) / 2;
        else if (prev) t = tp + 1;
        else if (nx && tn > 0) t = tn - 1;
        else { err = @"no neighbour time"; [diag appendString:err]; break; }
        [changedWraps addObject:srcW]; [changedTimes addObject:@(t)];
        if (prev && nx && !(tn >= tp + 2)) {
            unsigned int cur = t;
            for (NSInteger j = i; j < (NSInteger)W.count && j < i + 200; j++) {
                unsigned int tj = ReuseSortTime(W[(NSUInteger)j]);
                if (tj > cur) break;
                cur = cur + 1;
                [changedWraps addObject:W[(NSUInteger)j]]; [changedTimes addObject:@(cur)];
            }
        }
        [diag appendFormat:@"prev=%u next=%u new=%u changed=%lu bar=%ld\n", tp, tn, t, (unsigned long)changedWraps.count, (long)barSide];
        // 0.0-6：先记下原时间，恢复按钮要用
        ReuseSortRecordOriginals(ReuseSortChatNameOfWrap(srcW), changedWraps);
        // 写内存里的 wrap
        for (NSUInteger k = 0; k < changedWraps.count; k++) {
            @try { [changedWraps[k] setValue:changedTimes[k] forKey:@"m_uiCreateTime"]; } @catch (NSException *e) { [diag appendFormat:@"set time EXC %@\n", e.reason]; }
        }
        // 写数据库
        id mgr = nil;
        @try { id center = [[%c(MMContext) currentContext] serviceCenter]; mgr = [center getService:NSClassFromString(@"CMessageMgr")]; } @catch (__unused NSException *e) {}
        [diag appendFormat:@"mgr=%@\n", mgr ? NSStringFromClass([mgr class]) : @"nil"];
        NSString *used = nil;
        if (mgr) {
            // 0.0-5：8.x 没有 ModifyMsg 之类，改用微信自己修正消息时间的
            // batchUpdateAbnormalCreateTimeMsg:arrMsg:（会话名 + wrap 数组）。
            // 先核对参数是两个对象，不对就不调，免得崩。
            SEL bs = NSSelectorFromString(@"batchUpdateAbnormalCreateTimeMsg:arrMsg:");
            Method bm = class_getInstanceMethod([mgr class], bs);
            const char *enc = bm ? method_getTypeEncoding(bm) : NULL;
            [diag appendFormat:@"batch enc=%s\n", enc ?: "nil"];
            BOOL okSig = NO;
            if (bm && method_getNumberOfArguments(bm) == 4) {
                char a2[64] = {0}, a3[64] = {0};
                method_getArgumentType(bm, 2, a2, sizeof(a2));
                method_getArgumentType(bm, 3, a3, sizeof(a3));
                okSig = a2[0] == '@' && a3[0] == '@';
            }
            NSString *chat = nil;
            @try {
                CMessageWrap *w0 = changedWraps.firstObject;
                chat = ReuseAntiRecallWrapIsMine(w0) ? [w0 valueForKey:@"m_nsToUsr"] : w0.m_nsFromUsr;
            } @catch (__unused NSException *e) {}
            [diag appendFormat:@"chat=%@\n", chat.length ? @"ok" : @"nil"];
            if (okSig && chat.length) {
                @try {
                    ((void (*)(id, SEL, id, id))objc_msgSend)(mgr, bs, chat, [changedWraps copy]);
                    used = @"batchUpdateAbnormalCreateTimeMsg:arrMsg:";
                } @catch (NSException *e) { [diag appendFormat:@"write EXC %@\n", e.reason]; err = @"write exception"; }
            }
            [diag appendFormat:@"write=%@\n", used ?: @"none"];
            if (!used) err = @"no write selector";
            // 候选方法清单（对不上时下一版按这个对准）
            unsigned int mc = 0;
            Method *ms = class_copyMethodList([mgr class], &mc);
            NSMutableArray *cands = [NSMutableArray array];
            for (unsigned int k = 0; k < mc; k++) {
                NSString *n = NSStringFromSelector(method_getName(ms[k]));
                NSString *low = n.lowercaseString;
                if ([low containsString:@"modify"] || [low containsString:@"update"] || [low containsString:@"todb"]) [cands addObject:n];
            }
            if (ms) free(ms);
            [diag appendFormat:@"mgr methods: %@\n", [cands componentsJoinedByString:@" | "]];
        } else err = @"no CMessageMgr";
        // 改屏幕：聊天 VC 里装着这条消息的数组都按新顺序排
        unsigned int nxID = barSide == 1 ? 0 : ReuseWrapLocalID(nx), pvID = ReuseWrapLocalID(prev);   // 时间条上方：接在前一条后面（时间条之前）
        NSMutableArray *moved = [NSMutableArray array];
        for (Class c = [chatVC class]; c && c != [UIViewController class]; c = class_getSuperclass(c)) {
            unsigned int ic = 0;
            Ivar *ivs = class_copyIvarList(c, &ic);
            for (unsigned int k = 0; k < ic; k++) {
                const char *type = ivar_getTypeEncoding(ivs[k]);
                if (!type || type[0] != '@') continue;
                id v = object_getIvar(chatVC, ivs[k]);
                if (![v isKindOfClass:[NSArray class]] || [(NSArray *)v count] == 0 || [(NSArray *)v count] > 5000) continue;
                NSArray *re = ReuseSortReordered(v, srcID, nxID, pvID);
                if (!re) continue;
                NSString *name = [NSString stringWithUTF8String:ivar_getName(ivs[k])];
                if ([v isKindOfClass:[NSMutableArray class]]) [(NSMutableArray *)v setArray:re];
                else object_setIvar(chatVC, ivs[k], [re copy]);
                [moved addObject:name];
            }
            if (ivs) free(ivs);
        }
        [diag appendFormat:@"arrays moved: %@\nmode via: %@\n", [moved componentsJoinedByString:@", "], gReuseSortModeVia];
        [tv reloadData];
        dispatch_async(dispatch_get_main_queue(), ^{ ReuseSortReapplyVisible(chatVC); });   // 0.0-6：刷新后马上补回右移
    } while (0); } @catch (NSException *e) {
        err = @"exception";
        [diag appendFormat:@"EXC %@\n", e.reason];
    }
    ReuseSetPref(kReuseSortDiagKey, diag);
    return err;
}

// ---------- 0.0-6：恢复原顺序 + 多选底部工具栏按钮 + 输入栏判断退出 ----------
static NSString * const kReuseSortOrigKey = kReuseKeySortOrig;   // {会话: {本地ID: 原时间}}
NSString *ReuseSortChatNameOfWrap(CMessageWrap *w) {
    if (!w) return nil;
    NSString *chat = nil;
    @try { chat = ReuseAntiRecallWrapIsMine(w) ? [w valueForKey:@"m_nsToUsr"] : w.m_nsFromUsr; } @catch (__unused NSException *e) {}
    return [chat isKindOfClass:[NSString class]] && chat.length ? chat : nil;
}
// 每条消息第一次被改时间时记下原来的时间（之后再拖不覆盖）。
static void ReuseSortRecordOriginals(NSString *chat, NSArray *wraps) {
    if (!chat.length || !wraps.count) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *all = [[ud dictionaryForKey:kReuseSortOrigKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary *m = [all[chat] mutableCopy] ?: [NSMutableDictionary dictionary];
    for (CMessageWrap *w in wraps) {
        NSString *k = [NSString stringWithFormat:@"%u", ReuseWrapLocalID(w)];
        if (ReuseWrapLocalID(w) && !m[k]) m[k] = @(ReuseSortTime(w));
    }
    all[chat] = m;
    ReuseSetPref(kReuseSortOrigKey, all);
}
static NSArray *ReuseSortNodeWraps(UIViewController *chatVC) {
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    NSMutableArray *W = [NSMutableArray array];
    for (id node in ([nodes isKindOfClass:[NSArray class]] ? nodes : @[])) {
        CMessageWrap *w = [node isKindOfClass:%c(CMessageWrap)] ? node : ReuseWrapFromObjectDepth(node, 2, [NSMutableSet set]);
        if (w) [W addObject:w];
    }
    return W;
}
NSString *ReuseSortChatNameForVC(UIViewController *chatVC) {
    for (CMessageWrap *w in ReuseSortNodeWraps(chatVC)) { NSString *c = ReuseSortChatNameOfWrap(w); if (c) return c; }
    return nil;
}
static BOOL ReuseSortChatHasOriginals(UIViewController *chatVC) {
    NSString *chat = ReuseSortChatNameForVC(chatVC);
    if (!chat) return NO;
    return [[[NSUserDefaults standardUserDefaults] dictionaryForKey:kReuseSortOrigKey][chat] count] > 0;
}
// 写库（和拖动用同一个微信方法，先核对参数是两个对象）。
static NSString *ReuseSortWriteTimes(NSString *chat, NSArray *wraps) {
    id mgr = nil;
    @try { id center = [[%c(MMContext) currentContext] serviceCenter]; mgr = [center getService:NSClassFromString(@"CMessageMgr")]; } @catch (__unused NSException *e) {}
    if (!mgr) return @"no CMessageMgr";
    SEL bs = NSSelectorFromString(@"batchUpdateAbnormalCreateTimeMsg:arrMsg:");
    Method bm = class_getInstanceMethod([mgr class], bs);
    if (!bm || method_getNumberOfArguments(bm) != 4) return @"no batch method";
    char a2[64] = {0}, a3[64] = {0};
    method_getArgumentType(bm, 2, a2, sizeof(a2));
    method_getArgumentType(bm, 3, a3, sizeof(a3));
    if (a2[0] != '@' || a3[0] != '@') return @"bad signature";
    if (!chat.length) return @"no chat";
    @try { ((void (*)(id, SEL, id, id))objc_msgSend)(mgr, bs, chat, [wraps copy]); }
    @catch (NSException *e) { return [NSString stringWithFormat:@"write EXC %@", e.reason]; }
    return nil;
}

// 时间条节点：cell 里找 ChatTimeCellView，拿它的 ChatTimeViewModel。
static UIView *ReuseSortFindTimeCellView(UIView *v, int depth) {
    static Class cls = nil;
    if (!cls) cls = NSClassFromString(@"ChatTimeCellView");
    if (!v || depth < 0 || !cls) return nil;
    if ([v isKindOfClass:cls]) return v;
    for (UIView *sv in v.subviews) { UIView *f = ReuseSortFindTimeCellView(sv, depth - 1); if (f) return f; }
    return nil;
}
static id ReuseSortTimeNodeForCell(UITableViewCell *cell) {
    UIView *cv = ReuseSortFindTimeCellView(cell, 4);
    if (!cv) return nil;
    id vm = nil;
    @try { vm = [(ChatTimeCellView *)cv viewModel]; } @catch (__unused NSException *e) {}
    Class tc = NSClassFromString(@"ChatTimeViewModel");
    return (vm && tc && [vm isKindOfClass:tc]) ? vm : nil;
}
// 拖时间条：把时间节点在聊天 VC 的数组里挪到 next 消息前面（或 prev 后面）。
// 时间条本身不是消息、没法写库；能对齐时把 next 消息的时间改成时间条显示的
// 时间并写库，这样退出重进时微信按时间间隔重新生成的时间条还在这里；
// 对不齐（显示时间不比 prev 晚）就只挪屏幕上的位置，重进聊天会恢复。
static NSString *ReuseSortMoveTime(UIViewController *chatVC, UITableView *tv, id timeNode, CMessageWrap *next, CMessageWrap *prevHint) {
    NSMutableString *diag = [NSMutableString stringWithFormat:@"WeChatReuse %@ 排序诊断（时间条）\n", kReusePluginVersion];
    NSString *err = nil;
    @try { do {
        unsigned int nextID = ReuseWrapLocalID(next), prevID = ReuseWrapLocalID(prevHint);
        // 记时间条原位置：它下面第一条消息的本地ID（只记第一次，恢复时放回它前面）。
        @try {
            double showing0 = [[timeNode valueForKey:@"showingTime"] doubleValue];
            NSArray *nodes0 = [chatVC valueForKey:@"m_arrMessageNodeData"];
            unsigned int anchorID = 0;
            BOOL pastBar = NO;
            for (id node in ([nodes0 isKindOfClass:[NSArray class]] ? nodes0 : @[])) {
                if (node == timeNode) { pastBar = YES; continue; }
                if (!pastBar) continue;
                CMessageWrap *w = [node isKindOfClass:%c(CMessageWrap)] ? node : ReuseWrapFromObjectDepth(node, 2, [NSMutableSet set]);
                if (w) { anchorID = ReuseWrapLocalID(w); break; }
            }
            NSString *chat0 = ReuseSortChatNameOfWrap(next ?: prevHint);
            if (showing0 > 0 && anchorID && chat0.length) {
                NSUserDefaults *ud0 = [NSUserDefaults standardUserDefaults];
                NSMutableDictionary *all0 = [[ud0 dictionaryForKey:kReuseSortOrigKey] mutableCopy] ?: [NSMutableDictionary dictionary];
                NSMutableDictionary *m0 = [all0[chat0] mutableCopy] ?: [NSMutableDictionary dictionary];
                NSString *bk = [NSString stringWithFormat:@"bar:%u", (unsigned int)showing0];
                if (!m0[bk]) { m0[bk] = @(anchorID); all0[chat0] = m0; ReuseSetPref(kReuseSortOrigKey, all0); }
            }
        } @catch (__unused NSException *e) {}
        NSMutableArray *moved = [NSMutableArray array];
        for (Class c = [chatVC class]; c && c != [UIViewController class]; c = class_getSuperclass(c)) {
            unsigned int ic = 0;
            Ivar *ivs = class_copyIvarList(c, &ic);
            for (unsigned int k = 0; k < ic; k++) {
                const char *type = ivar_getTypeEncoding(ivs[k]);
                if (!type || type[0] != '@') continue;
                id v = object_getIvar(chatVC, ivs[k]);
                if (![v isKindOfClass:[NSArray class]] || [(NSArray *)v count] == 0 || [(NSArray *)v count] > 5000) continue;
                NSUInteger at = [(NSArray *)v indexOfObjectIdenticalTo:timeNode];
                if (at == NSNotFound) continue;
                NSMutableArray *m = [(NSArray *)v mutableCopy];
                [m removeObjectAtIndex:at];
                NSInteger ins = NSNotFound;
                if (nextID) ins = ReuseSortIndexOf(m, nextID);
                else if (prevID) { NSInteger p = ReuseSortIndexOf(m, prevID); if (p != NSNotFound) ins = p + 1; }
                if (ins == NSNotFound) continue;
                [m insertObject:timeNode atIndex:(NSUInteger)ins];
                if ([v isKindOfClass:[NSMutableArray class]]) [(NSMutableArray *)v setArray:m];
                else object_setIvar(chatVC, ivs[k], [m copy]);
                [moved addObject:[NSString stringWithUTF8String:ivar_getName(ivs[k])]];
            }
            if (ivs) free(ivs);
        }
        [diag appendFormat:@"arrays moved: %@\n", [moved componentsJoinedByString:@", "]];
        if (!moved.count) { err = @"time node not in arrays"; break; }
        double showing = 0;
        @try { showing = [[timeNode valueForKey:@"showingTime"] doubleValue]; } @catch (__unused NSException *e) {}
        unsigned int tp = prevHint ? ReuseSortTime(prevHint) : 0;
        [diag appendFormat:@"showing=%.0f prev=%u next=%u\n", showing, tp, next ? ReuseSortTime(next) : 0];
        if (next && showing > 0 && showing > tp) {
            NSArray *W = ReuseSortNodeWraps(chatVC);
            NSInteger ni = ReuseSortIndexOf(W, nextID);
            NSMutableArray *changedWraps = [NSMutableArray array];
            NSMutableArray *changedTimes = [NSMutableArray array];
            if (ni != NSNotFound) {
                unsigned int cur = (unsigned int)showing;
                [changedWraps addObject:W[(NSUInteger)ni]]; [changedTimes addObject:@(cur)];
                for (NSInteger j = ni + 1; j < (NSInteger)W.count && j < ni + 200; j++) {
                    if (ReuseSortTime(W[(NSUInteger)j]) > cur) break;
                    cur = cur + 1;
                    [changedWraps addObject:W[(NSUInteger)j]]; [changedTimes addObject:@(cur)];
                }
            }
            if (changedWraps.count) {
                ReuseSortRecordOriginals(ReuseSortChatNameOfWrap(changedWraps[0]), changedWraps);
                for (NSUInteger k = 0; k < changedWraps.count; k++) {
                    @try { [changedWraps[k] setValue:changedTimes[k] forKey:@"m_uiCreateTime"]; } @catch (__unused NSException *e) {}
                }
                NSString *werr = ReuseSortWriteTimes(ReuseSortChatNameOfWrap(changedWraps[0]), changedWraps);
                [diag appendFormat:@"time write: %@ changed=%lu\n", werr ?: @"ok", (unsigned long)changedWraps.count];
            }
        } else {
            [diag appendString:@"time write skipped, in-memory only\n"];
        }
        [tv reloadData];
        dispatch_async(dispatch_get_main_queue(), ^{ ReuseSortReapplyVisible(chatVC); });
    } while (0); } @catch (NSException *e) {
        err = @"exception";
        [diag appendFormat:@"EXC %@\n", e.reason];
    }
    ReuseSetPref(kReuseSortDiagKey, diag);
    return err;
}
// 数组里带消息的那些位置按（时间, 本地ID）重排，不带消息的节点（时间条等）留在原位。
static NSArray *ReuseSortResortedSlots(NSArray *arr) {
    NSMutableArray *slots = [NSMutableArray array], *objs = [NSMutableArray array];
    for (NSUInteger i = 0; i < arr.count; i++) {
        CMessageWrap *w = [arr[i] isKindOfClass:%c(CMessageWrap)] ? arr[i] : ReuseWrapFromObjectDepth(arr[i], 2, [NSMutableSet set]);
        if (!w) continue;
        [slots addObject:@(i)];
        [objs addObject:@[arr[i], @(ReuseSortTime(w)), @(ReuseWrapLocalID(w))]];
    }
    if (objs.count < 2) return nil;
    NSArray *sorted = [objs sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSComparisonResult r = [a[1] compare:b[1]];
        return r != NSOrderedSame ? r : [a[2] compare:b[2]];
    }];
    NSMutableArray *m = [arr mutableCopy];
    for (NSUInteger k = 0; k < slots.count; k++) m[[slots[k] unsignedIntegerValue]] = sorted[k][0];
    return m;
}
// 恢复用：消息按（时间, 本地ID）重排，时间条按它自己显示的时间（showingTime）
// 放回第一条时间 ≥ showingTime 的消息前面——这是微信重新进聊天时生成时间条的
// 位置。之前按「下面第一条消息」记锚点，消息一跨段锚点就错，时间条总回错地方。
static NSArray *ReuseSortRebuildWithBars(NSArray *arr, NSSet *restoredIDs) {
    NSMutableArray *msgs = [NSMutableArray array];      // @[obj, time, lid]
    NSMutableArray *bars = [NSMutableArray array];      // @[obj, anchorTime, 原顺序]
    NSMutableArray *pending = [NSMutableArray array];   // 没有 showingTime 的非消息节点，锚 = 后面第一条消息的时间
    Class tc = NSClassFromString(@"ChatTimeViewModel");
    NSUInteger seq = 0;
    for (id o in arr) {
        CMessageWrap *w = [o isKindOfClass:%c(CMessageWrap)] ? o : ReuseWrapFromObjectDepth(o, 2, [NSMutableSet set]);
        if (!w) {
            unsigned int showing = 0;
            if (tc && [o isKindOfClass:tc]) {
                @try { showing = (unsigned int)[[o valueForKey:@"showingTime"] doubleValue]; } @catch (__unused NSException *e) {}
            }
            if (showing) [bars addObject:@[o, @(showing), @(seq++)]];
            else [pending addObject:@[o, @(seq++)]];
            continue;
        }
        unsigned int lid = ReuseWrapLocalID(w), t = ReuseSortTime(w);
        [msgs addObject:@[o, @(t), @(lid)]];
        for (NSArray *p in pending) [bars addObject:@[p[0], @(t), p[1]]];
        [pending removeAllObjects];
    }
    if (msgs.count < 2) return nil;
    NSArray *sorted = [msgs sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSComparisonResult r = [a[1] compare:b[1]];
        return r != NSOrderedSame ? r : [a[2] compare:b[2]];
    }];
    NSArray *sortedBars = [bars sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSComparisonResult r = [a[1] compare:b[1]];
        return r != NSOrderedSame ? r : [a[2] compare:b[2]];
    }];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:arr.count];
    NSUInteger bi = 0;
    for (NSArray *m in sorted) {
        while (bi < sortedBars.count && [sortedBars[bi][1] unsignedIntValue] <= [m[1] unsignedIntValue]) { [out addObject:sortedBars[bi][0]]; bi++; }
        [out addObject:m[0]];
    }
    for (; bi < sortedBars.count; bi++) [out addObject:sortedBars[bi][0]];
    for (NSArray *p in pending) [out addObject:p[0]];   // 最后一条消息之后的非消息节点留在最后
    return out.count == arr.count ? out : nil;
}

static NSString *ReuseSortRestoreChat(UIViewController *chatVC, UITableView *tv) {
    NSString *chat = ReuseSortChatNameForVC(chatVC);
    if (!chat) return @"no chat";
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *all = [[ud dictionaryForKey:kReuseSortOrigKey] mutableCopy];
    NSMutableDictionary *m = [all[chat] mutableCopy];
    if (!m.count) return @"nothing to restore";
    NSMutableArray *changed = [NSMutableArray array];
    NSMutableSet *restoredIDs = [NSMutableSet set];
    for (CMessageWrap *w in ReuseSortNodeWraps(chatVC)) {
        NSString *k = [NSString stringWithFormat:@"%u", ReuseWrapLocalID(w)];
        NSNumber *orig = m[k];
        if (!orig) continue;
        @try { [w setValue:orig forKey:@"m_uiCreateTime"]; [changed addObject:w]; [restoredIDs addObject:@(ReuseWrapLocalID(w))]; [m removeObjectForKey:k]; } @catch (__unused NSException *e) {}
    }
    NSMutableArray *barKeys = [NSMutableArray array];
    for (NSString *k in m.allKeys) if ([k hasPrefix:@"bar:"]) [barKeys addObject:k];
    if (!changed.count && !barKeys.count) return @"none loaded";
    if (changed.count) {
        NSString *err = ReuseSortWriteTimes(chat, changed);
        if (err) return err;
    }
    // 屏幕上也按时间排回去
    for (Class c = [chatVC class]; c && c != [UIViewController class]; c = class_getSuperclass(c)) {
        unsigned int ic = 0;
        Ivar *ivs = class_copyIvarList(c, &ic);
        for (unsigned int k = 0; k < ic; k++) {
            const char *type = ivar_getTypeEncoding(ivs[k]);
            if (!type || type[0] != '@') continue;
            id v = object_getIvar(chatVC, ivs[k]);
            if (![v isKindOfClass:[NSArray class]] || [(NSArray *)v count] < 2 || [(NSArray *)v count] > 5000) continue;
            if (changed.count && ReuseSortIndexOf(v, ReuseWrapLocalID(changed[0])) == NSNotFound) continue;
            NSString *ivName = [NSString stringWithUTF8String:ivar_getName(ivs[k])];
            NSArray *re = [ivName isEqualToString:@"m_arrMessageNodeData"] ? ReuseSortRebuildWithBars(v, restoredIDs) : nil;
            if (!re) re = ReuseSortResortedSlots(v);
            if (!re) continue;
            if ([v isKindOfClass:[NSMutableArray class]]) [(NSMutableArray *)v setArray:re];
            else object_setIvar(chatVC, ivs[k], [re copy]);
        }
        if (ivs) free(ivs);
    }
    // 时间条位置已按 showingTime 在上面排好，这里只清掉拖动记录
    // （旧锚点记法会记错，不再用它放位置；时间条节点没加载就留着记录）。
    if (barKeys.count) {
        @try {
            NSArray *nodes = [chatVC valueForKey:@"m_arrMessageNodeData"];
            Class tc = NSClassFromString(@"ChatTimeViewModel");
            if ([nodes isKindOfClass:[NSArray class]] && tc) {
                for (NSString *bk in barKeys) {
                    unsigned int showing = (unsigned int)[[bk substringFromIndex:4] longLongValue];
                    for (id node in nodes) {
                        if ([node isKindOfClass:tc] &&
                            (unsigned int)[[node valueForKey:@"showingTime"] doubleValue] == showing) {
                            [m removeObjectForKey:bk];
                            break;
                        }
                    }
                }
            }
        } @catch (__unused NSException *e) {}
    }
    if (m.count) all[chat] = m; else [all removeObjectForKey:chat];
    ReuseSetPref(kReuseSortOrigKey, all);
    [tv reloadData];
    dispatch_async(dispatch_get_main_queue(), ^{ ReuseSortReapplyVisible(chatVC); });
    return m.count ? [NSString stringWithFormat:@"partial %lu left", (unsigned long)m.count] : nil;
}

static UIView *ReuseSortFindKind(UIView *v, Class cls, int depth) {
    if (!v || depth < 0 || [v isKindOfClass:[UITableView class]]) return nil;
    if ([v isKindOfClass:cls]) return v;
    for (UIView *sv in v.subviews) { UIView *f = ReuseSortFindKind(sv, cls, depth - 1); if (f) return f; }
    return nil;
}
// 输入栏看得见 = 不在多选。
static BOOL ReuseSortInputBarVisible(UIViewController *vc) {
    static Class cls = nil;
    if (!cls) cls = NSClassFromString(@"MMInputToolView");
    if (!cls || !vc.isViewLoaded) return NO;
    UIView *found = ReuseSortFindKind(vc.view, cls, 8);
    if (!found || !found.window) return NO;
    for (UIView *x = found; x && x != vc.view; x = x.superview) if (x.hidden || x.alpha < 0.01) return NO;
    CGRect f = [found convertRect:found.bounds toView:nil];
    return f.size.height > 10 && CGRectGetMinY(f) < found.window.bounds.size.height - 10;
}
// 多选底部工具栏：聊天页底部一排（≥4 个）差不多大、同一高度的小视图，不在输入栏里。
static char kReuseSortItemOrigCenterKey;
static UIView *ReuseSortFindToolbarContainer(UIView *v, UIView *root, int depth) {
    static Class inputCls = nil;
    if (!inputCls) inputCls = NSClassFromString(@"MMInputToolView");
    if (!v || depth < 0 || v.hidden || v.alpha < 0.01 || [v isKindOfClass:[UITableView class]] || (inputCls && [v isKindOfClass:inputCls])) return nil;
    NSInteger n = 0;
    CGFloat y0 = -1;
    for (UIView *s in v.subviews) {
        if (s.hidden || s.alpha < 0.01 || s.tag == kReuseSortRestoreBtnTag) continue;
        CGSize z = s.frame.size;
        if (z.width < 24 || z.width > 100 || z.height < 24 || z.height > 100) continue;
        if (y0 < 0) y0 = CGRectGetMinY(s.frame);
        if (fabs(CGRectGetMinY(s.frame) - y0) <= 6) n++;
    }
    if (n >= 4) {
        CGRect f = [v convertRect:v.bounds toView:root];
        if (CGRectGetMaxY(f) >= root.bounds.size.height - 140 && f.size.width >= root.bounds.size.width * 0.8) return v;
    }
    for (UIView *s in v.subviews.reverseObjectEnumerator) {
        UIView *x = ReuseSortFindToolbarContainer(s, root, depth - 1);
        if (x) return x;
    }
    return nil;
}
static NSArray *ReuseSortToolbarItems(UIView *bar) {
    NSMutableArray *items = [NSMutableArray array];
    CGFloat y0 = -1;
    for (UIView *s in bar.subviews) {
        if (s.hidden || s.alpha < 0.01 || s.tag == kReuseSortRestoreBtnTag) continue;
        CGSize z = s.frame.size;
        if (z.width < 24 || z.width > 100 || z.height < 24 || z.height > 100) continue;
        if (y0 < 0) y0 = CGRectGetMinY(s.frame);
        if (fabs(CGRectGetMinY(s.frame) - y0) <= 6) [items addObject:s];
    }
    return [items sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        return CGRectGetMinX(a.frame) < CGRectGetMinX(b.frame) ? NSOrderedAscending : NSOrderedDescending;
    }];
}
static void ReuseSortRemoveRestoreButton(void) {
    UIView *bar = gReuseSortBar;
    if (!bar) return;
    [[bar viewWithTag:kReuseSortRestoreBtnTag] removeFromSuperview];
    for (UIView *s in bar.subviews) {
        NSValue *c = objc_getAssociatedObject(s, &kReuseSortItemOrigCenterKey);
        if (c) { s.center = [c CGPointValue]; objc_setAssociatedObject(s, &kReuseSortItemOrigCenterKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
    gReuseSortBar = nil;
}
static void ReuseSortEnsureRestoreButton(UIViewController *vc) {
    UIView *bar = gReuseSortBar;
    if (!bar || !bar.window || bar.hidden) {
        ReuseSortRemoveRestoreButton();
        bar = ReuseSortFindToolbarContainer(vc.view, vc.view, 8);
        if (!bar) return;
        gReuseSortBar = bar;
    }
    NSArray *items = ReuseSortToolbarItems(bar);
    if (items.count < 3) return;
    UIView *ref = items.lastObject;
    UIButton *btn = (UIButton *)[bar viewWithTag:kReuseSortRestoreBtnTag];
    if (!btn) {
        btn = [UIButton buttonWithType:UIButtonTypeSystem];
        btn.tag = kReuseSortRestoreBtnTag;
        // 0.0-7：不要外圈，图标大小和颜色照旁边的按钮来。
        UIImage *refImg = nil;
        for (UIView *it in items) {
            UIImageView *iv = [it isKindOfClass:[UIButton class]] ? [(UIButton *)it imageView] : ([it isKindOfClass:[UIImageView class]] ? (UIImageView *)it : nil);
            if (!iv) for (UIView *sv in it.subviews) if ([sv isKindOfClass:[UIImageView class]]) { iv = (UIImageView *)sv; break; }
            if (iv.image) { refImg = iv.image; break; }
        }
        CGSize box = refImg ? refImg.size : CGSizeMake(24, 24);
        if (box.width < 12 || box.width > 40 || box.height < 12 || box.height > 40) box = CGSizeMake(24, 24);
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:box.height * 0.82 weight:UIImageSymbolWeightRegular];
        UIImage *sym = [UIImage systemImageNamed:@"arrow.uturn.backward" withConfiguration:cfg];
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:box];
        UIImage *img = [[r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
            CGSize z = sym.size;
            CGFloat k = MIN(box.width / MAX(z.width, 1), box.height / MAX(z.height, 1));
            k = MIN(k, 1.0);
            CGSize d = CGSizeMake(z.width * k, z.height * k);
            [sym drawInRect:CGRectMake((box.width - d.width) / 2, (box.height - d.height) / 2, d.width, d.height)];
        }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        [btn setImage:img forState:UIControlStateNormal];
        [btn addTarget:[ReuseSortDragController shared] action:@selector(onRestoreTap:) forControlEvents:UIControlEventTouchUpInside];
        [bar addSubview:btn];
    }
    // 图标颜色照旁边按钮的图标/文字色，找不到就按深色/浅色给（每次维护都刷，切模式也跟上）。
    @try {
        UIColor *tint = nil;
        for (UIView *it in items) {
            UIImageView *iv = [it isKindOfClass:[UIButton class]] ? [(UIButton *)it imageView] : ([it isKindOfClass:[UIImageView class]] ? (UIImageView *)it : nil);
            if (!iv) for (UIView *sv in it.subviews) if ([sv isKindOfClass:[UIImageView class]]) { iv = (UIImageView *)sv; break; }
            if (iv.image && iv.image.renderingMode == UIImageRenderingModeAlwaysTemplate && iv.tintColor) { tint = iv.tintColor; break; }
            UILabel *lab = [it isKindOfClass:[UILabel class]] ? (UILabel *)it : nil;
            if (!lab) for (UIView *sv in it.subviews) if ([sv isKindOfClass:[UILabel class]]) { lab = (UILabel *)sv; break; }
            if (lab.textColor) { tint = lab.textColor; break; }
        }
        if (!tint) {
            BOOL dark = (bar.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
            tint = [UIColor colorWithWhite:dark ? 0.85 : 0.2 alpha:1.0];
        }
        btn.tintColor = tint;
    } @catch (__unused NSException *e) {}
    // 原来的按钮加上恢复键一起平均分布（记住原位置，退出多选时放回去）。
    NSUInteger n = items.count + 1;
    CGFloat slot = bar.bounds.size.width / n;
    for (NSUInteger i = 0; i < items.count; i++) {
        UIView *s = items[i];
        if (!objc_getAssociatedObject(s, &kReuseSortItemOrigCenterKey)) objc_setAssociatedObject(s, &kReuseSortItemOrigCenterKey, [NSValue valueWithCGPoint:s.center], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGPoint want = CGPointMake(slot * (i + 0.5), s.center.y);
        if (fabs(s.center.x - want.x) > 0.5) s.center = want;
    }
    btn.frame = CGRectMake(0, 0, ref.bounds.size.width, ref.bounds.size.height);
    btn.center = CGPointMake(slot * (n - 0.5), ref.center.y);
    BOOL has = ReuseSortChatHasOriginals(vc);
    btn.enabled = has;
    btn.alpha = has ? 1.0 : 0.35;
    [bar bringSubviewToFront:btn];
}

// 0.0-5：位移改成「在微信自己的位置上叠加」，记住自己写进去的 transform，
// 微信改过就以它的为底重新叠加，不再覆盖（0.0-4 覆盖了微信多选时的右移，越拖越往左）。
static char kReuseSortGestureKey;
// 多选圆圈：cell 里最左边那个 16~34pt 见方的小视图。
static UIView *ReuseSortFindCheckbox(UIView *root, UITableViewCell *cell, int depth) {
    if (!root || depth < 0) return nil;
    for (UIView *sv in root.subviews) {
        if (sv.tag == kReuseSortHandleTag || sv.hidden) continue;
        CGRect f = [root convertRect:sv.frame toView:cell];
        if (CGRectGetMinX(f) < 30 && f.size.width >= 16 && f.size.width <= 34 && f.size.height >= 16 && f.size.height <= 34) return sv;
        UIView *x = ReuseSortFindCheckbox(sv, cell, depth - 1);
        if (x) return x;
    }
    return nil;
}
// 退出多选时有的 cell 不重新排版，每 0.3 秒看一眼，退出了就把可见 cell 全部复原。
static NSTimer *gReuseSortWatch = nil;
static __weak UIViewController *gReuseSortWatchVC = nil;
static void ReuseSortStartWatch(UIViewController *vc) {
    gReuseSortWatchVC = vc;
    // 刚进多选就先排一次，再在工具栏滑入动画期间密一点重试，
    // 不然恢复键要等 0.3 秒的定时器才出现、按钮布局有延迟。
    ReuseSortEnsureRestoreButton(vc);
    for (NSNumber *d in @[@0.05, @0.1, @0.2, @0.35]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([d doubleValue] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *cvc = gReuseSortWatchVC;
            if (cvc && cvc.view.window && ReuseSortMultiSelectActiveTitleFirst(cvc)) ReuseSortEnsureRestoreButton(cvc);
        });
    }
    if (gReuseSortWatch) return;
    gReuseSortWatch = [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *t) {
        UIViewController *cvc = gReuseSortWatchVC;
        BOOL still = cvc && cvc.view.window && ReuseMsgSortEnabled() && ReuseSortMultiSelectActiveTitleFirst(cvc);
        if (still) {
            ReuseSortEnsureRestoreButton(cvc);   // 0.0-7：只维护工具栏恢复键
            return;
        }
        ReuseSortRemoveRestoreButton();
        [t invalidate];
        gReuseSortWatch = nil;
    }];
}

// 清掉旧版排序留下的纯右移 transform。微信长按菜单按消息原位置锚定，
// 气泡被右移留住时菜单就会离消息很远。只清纯水平右移，不碰左滑回复
// （左移）和缩放/旋转。
NSInteger ReuseSortCleanStaleShift(UIView *v) {
    if (!v) return 0;
    CGAffineTransform t = v.transform;
    if (t.a == 1 && t.b == 0 && t.c == 0 && t.d == 1 && t.tx > 0.5 && fabs(t.ty) < 0.5) {
        v.transform = CGAffineTransformIdentity;
        return 1;
    }
    return 0;
}
// 每次消息 cell 排版时：多选中装长按拖动；不在多选就复原并摘掉手势，
// 不干扰微信自己的长按菜单。
static void ReuseSortApplyToCellView(UIView *cellView) {
    UITableViewCell *cell = nil;
    for (UIView *v = cellView.superview; v; v = v.superview) if ([v isKindOfClass:[UITableViewCell class]]) { cell = (UITableViewCell *)v; break; }
    if (!cell) return;
    // 0.0-8：排序关着、这一行也没装过拖动手势：不往上找聊天页（结果就是下面 !multi 那一支，没有手势可摘）
    if (!ReuseMsgSortEnabled() && !objc_getAssociatedObject(cell, &kReuseSortGestureKey)) return;
    UIViewController *vc = ReuseSortChatVCForView(cell);
    BOOL multi = ReuseMsgSortEnabled() && vc && ReuseSortMultiSelectActiveTitleFirst(vc);
    if (!multi) {
        // 0.0-8 B5：不再每次排版清「旧版排序留下的纯右移」——那是 0.0-4 写的 transform，只在那个进程里存在（transform 不落盘，
        // 0.0-5 起不再右移），装新版重启后不可能还有；留着反而会在右滑消息（整行 cell 右移跟手）途中 cell 重排时把跟手位移清掉，
        // 排序关着时还可能清掉微信自己多选时的右移。长按菜单前那一次清理（MMMenuController setTargetRect:inView:）保留。
        UIGestureRecognizer *lp = objc_getAssociatedObject(cell, &kReuseSortGestureKey);
        if (lp) {
            [cell removeGestureRecognizer:lp];
            objc_setAssociatedObject(cell, &kReuseSortGestureKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!objc_getAssociatedObject(cell, &kReuseSortGestureKey)) {
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[ReuseSortDragController shared] action:@selector(onLongPress:)];
        lp.minimumPressDuration = 0.3;
        lp.delegate = [ReuseSortDragController shared];
        [cell addGestureRecognizer:lp];
        objc_setAssociatedObject(cell, &kReuseSortGestureKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    ReuseSortStartWatch(vc);   // 只为工具栏恢复键
}

static void ReuseSortReapplyVisible(UIViewController *chatVC) {
    UITableView *tv = chatVC ? ReuseFindTableView(chatVC.view) : nil;
    for (UITableViewCell *c in tv.visibleCells) {
        UIView *cv = ReuseSortMessageCellView(c, 6);
        if (cv) ReuseSortApplyToCellView(cv);
    }
}

%hook CommonMessageCellView
- (void)layoutSubviews {
    %orig;
    @try { ReuseSortApplyToCellView(self); } @catch (__unused NSException *e) {}   // 拖动排序
    @try { ReuseAntiRecallLayoutLabel(self); } @catch (__unused NSException *e) {}   // 0.0-8 A8
    @try { ReuseBubbleApply(self); } @catch (__unused NSException *e) {}   // 0.0-1 圆角气泡
    @try { ReuseApplyCellExtras(self); } @catch (__unused NSException *e) {}
}
%end

// 时间条也能拖：排版时给它所在的 cell 装同一个长按（多选里才装）。
%hook ChatTimeCellView
- (void)layoutSubviews {
    %orig;
    @try { ReuseSortApplyToCellView(self); } @catch (__unused NSException *e) {}
}
%end
