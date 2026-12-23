// WCGlow · EmojiSearch
// 0.0-9：长按输入框右边的表情（笑脸）按钮 → 打开微信的表情搜索（表情面板标签栏最左边的放大镜）。
// 开关 tag 58（kWCGKeyEmojiLongPressSearch），默认关。
// 做法：输入栏 layoutSubviews / 自愈时给表情按钮挂一个我们的长按手势（记号 kWCGEmojiLPMarkKey，不碰微信自己的点按和「+」的手势）；
// 长按开始：表情面板没开就先对表情按钮 sendActions 打开它，排版完了在面板里找搜索按钮点一下。找不到就提示 + 诊断列候选。
// 微信这几个类名 / 属性名都没在头文件里核对过（是猜的），全部按运行时 respondsToSelector / 类名包含判断，找不到不会崩。

#import "WCG.h"

static char kWCGEmojiLPMarkKey;     // 手势上 / 按钮上：我们的长按
static char kWCGEmojiRefKey;        // 输入栏上：记着的表情按钮（弱引用盒子）
static char kWCGEmojiTimeKey;       // 输入栏上：上次核对时间
static int gWCGEmojiLogN = 0;

@interface WCGEmojiSearchHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onLongPress:(UILongPressGestureRecognizer *)g;
@end

// 输入框（MMGrowTextView）在输入栏里的范围
static CGRect WCGEmojiGrowRect(UIView *tool) {
    Class gc = NSClassFromString(@"MMGrowTextView");
    if (!gc) return CGRectNull;
    NSMutableArray *q = [NSMutableArray arrayWithObject:tool];
    NSUInteger i = 0;
    while (i < q.count && i < 300) {
        UIView *x = q[i++];
        if ([x isKindOfClass:gc] && !x.hidden) return [x convertRect:x.bounds toView:tool];
        [q addObjectsFromArray:x.subviews];
    }
    return CGRectNull;
}
// 找表情按钮：先试属性（名字是猜的），再按位置：「+」左边、输入框右边那颗能点的
static UIView *WCGEmojiFind(UIView *tool, NSString **via) {
    for (NSString *k in @[@"emoticonButton", @"expressionButton", @"faceButton", @"emojiButton"]) {
        BOOL has = [tool respondsToSelector:NSSelectorFromString(k)] || class_getInstanceVariable([tool class], [@"_" stringByAppendingString:k].UTF8String) != NULL;
        if (!has) continue;
        id o = nil;
        @try { o = [tool valueForKey:k]; } @catch (__unused NSException *e) { o = nil; }
        if ([o isKindOfClass:[UIView class]] && [(UIView *)o window] && !((UIView *)o).hidden && [(UIView *)o isDescendantOfView:tool]) { if (via) *via = k; return o; }
    }
    NSString *pv = nil;
    UIView *plus = WCGPlusFind(tool, &pv);
    if (!plus) return nil;
    CGRect pr = [plus convertRect:plus.bounds toView:tool];
    CGRect gr = WCGEmojiGrowRect(tool);
    CGFloat minX = CGRectIsNull(gr) ? tool.bounds.size.width * 0.5 : CGRectGetMaxX(gr) - 4;
    UIView *best = nil; CGFloat bestX = -1;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[tool, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 400) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != tool) {
            if (x.hidden || x.alpha < 0.01 || (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR26)) continue;
            if (x == plus || [plus isDescendantOfView:x] || [x isDescendantOfView:plus]) continue;
            if ([x isKindOfClass:[UIControl class]] && ![x isKindOfClass:[UITextField class]] && x.userInteractionEnabled) {
                CGSize z = x.bounds.size;
                CGRect r = [x convertRect:x.bounds toView:tool];
                BOOL sameRow = fabs(CGRectGetMidY(r) - CGRectGetMidY(pr)) < 12;
                if (z.width >= 20 && z.width <= 70 && z.height >= 20 && z.height <= 60 && sameRow && CGRectGetMidX(r) > minX && CGRectGetMaxX(r) <= CGRectGetMinX(pr) + 4 && CGRectGetMidX(r) > bestX) {
                    bestX = CGRectGetMidX(r); best = x;
                }
                continue;
            }
        }
        if (d < 6) for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    if (best && via) *via = @"pos";
    return best;
}
static BOOL WCGEmojiHasOurs(UIView *v) {
    for (UIGestureRecognizer *g in v.gestureRecognizers) if (objc_getAssociatedObject(g, &kWCGEmojiLPMarkKey)) { if (!g.enabled) g.enabled = YES; return YES; }
    return NO;
}
static void WCGEmojiRemoveOurs(UIView *v) {
    for (UIGestureRecognizer *g in [v.gestureRecognizers copy]) if (objc_getAssociatedObject(g, &kWCGEmojiLPMarkKey)) [v removeGestureRecognizer:g];
}
// 输入栏 layoutSubviews（1 秒节流）/ 自愈时调：开关开着就保证表情按钮上挂着我们的长按；关着就拿掉
void WCGEmojiSearchEnsure(UIView *tool, BOOL force) {
    if (!tool || !tool.window) return;
    WCGWeakBox *box = objc_getAssociatedObject(tool, &kWCGEmojiRefKey);
    UIView *cur = box.view;
    if (!WCGEmojiLongPressSearchEnabled()) {
        if (cur) { WCGEmojiRemoveOurs(cur); objc_setAssociatedObject(tool, &kWCGEmojiRefKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *last = objc_getAssociatedObject(tool, &kWCGEmojiTimeKey);
    BOOL ok = cur && cur.window == tool.window && [cur isDescendantOfView:tool] && WCGEmojiHasOurs(cur);
    if (!force && last && now - last.doubleValue < (ok ? 1.0 : 0.2)) return;
    objc_setAssociatedObject(tool, &kWCGEmojiTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *via = nil;
    UIView *found = WCGEmojiFind(tool, &via);
    if (!found) return;
    if (found == cur && ok) return;
    if (cur && cur != found) WCGEmojiRemoveOurs(cur);
    if (!WCGEmojiHasOurs(found)) {
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[WCGEmojiSearchHandler shared] action:@selector(onLongPress:)];
        lp.minimumPressDuration = 0.45;
        lp.delegate = [WCGEmojiSearchHandler shared];
        objc_setAssociatedObject(lp, &kWCGEmojiLPMarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [found addGestureRecognizer:lp];
    }
    WCGWeakBox *nb = [WCGWeakBox new];
    nb.view = found; nb.via = via;
    objc_setAssociatedObject(tool, &kWCGEmojiRefKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gWCGEmojiLogN++ < 12) WCGDiagLog([NSString stringWithFormat:@"emoji lp install via=%@ cls=%@ frame=%@", via ?: @"?", NSStringFromClass([found class]), NSStringFromCGRect([found convertRect:found.bounds toView:tool])]);
}

static BOOL WCGEmojiClsMatch(UIView *v, NSArray<NSString *> *needles) {
    NSString *cn = NSStringFromClass([v class]);
    for (NSString *n in needles) if ([cn rangeOfString:n options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}
// 窗口里看得见的表情面板（类名含 Emoticon / Expression 且含 Board / Panel / Keyboard / View，高 ≥ 150，取面积最大的）
static UIView *WCGEmojiPanelIn(UIWindow *win) {
    if (!win) return nil;
    UIView *best = nil; CGFloat area = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:win];
    NSUInteger i = 0;
    while (i < q.count && i < 4000) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01) continue;
        if (x != win && WCGEmojiClsMatch(x, @[@"Emoticon", @"Expression"]) && WCGEmojiClsMatch(x, @[@"Board", @"Panel", @"Keyboard"])) {
            CGRect r = [x convertRect:x.bounds toView:win];
            CGFloat a = r.size.width * r.size.height;
            if (r.size.height >= 150 && CGRectIntersectsRect(r, win.bounds) && a > area) { area = a; best = x; }
        }
        [q addObjectsFromArray:x.subviews];
    }
    return best;
}
// 所有窗口里找（键盘 / 表情面板可能在别的窗口）
static UIView *WCGEmojiPanelAny(UIWindow *pref) {
    UIView *p = WCGEmojiPanelIn(pref);
    if (p) return p;
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w != pref && !w.hidden && (p = WCGEmojiPanelIn(w))) return p;
    }
    return nil;
}
// 在面板里找搜索按钮：无障碍名含「搜索」/ 类名含 Search → 否则最上面或最下面那排（≥3 个小按钮的标签栏）最左边那个
static UIView *WCGEmojiSearchBtnIn(UIView *panel, NSString **via, NSMutableString *dump) {
    NSMutableArray *small = [NSMutableArray array];
    NSMutableArray *q = [NSMutableArray arrayWithObject:panel];
    NSUInteger i = 0;
    while (i < q.count && i < 1500) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01) continue;
        if (x != panel) {
            NSString *al = x.accessibilityLabel;
            BOOL tappable = [x isKindOfClass:[UIControl class]] || [x isKindOfClass:[UICollectionViewCell class]] || x.gestureRecognizers.count;
            if (tappable && ((al.length && [al containsString:@"搜索"]) || WCGEmojiClsMatch(x, @[@"Search"]))) { if (via) *via = al.length && [al containsString:@"搜索"] ? @"label" : @"cls"; return x; }
            CGSize z = x.bounds.size;
            if (tappable && z.width >= 16 && z.width <= 64 && z.height >= 16 && z.height <= 56) [small addObject:x];
            if (dump && dump.length < 900 && tappable) [dump appendFormat:@" %@%@%@", NSStringFromClass([x class]), al.length ? [NSString stringWithFormat:@"[%@]", al] : @"", NSStringFromCGRect([x convertRect:x.bounds toView:panel])];
        }
        [q addObjectsFromArray:x.subviews];
    }
    // 按行分组（中线差 < 8 算一排），留下 ≥3 个的排，取最靠上的（再不行最靠下的）那排的最左边
    NSMutableDictionary<NSNumber *, NSMutableArray *> *rows = [NSMutableDictionary dictionary];
    for (UIView *x in small) {
        CGFloat my = CGRectGetMidY([x convertRect:x.bounds toView:panel]);
        NSNumber *key = nil;
        for (NSNumber *k in rows) if (fabs(k.doubleValue - my) < 8) { key = k; break; }
        if (!key) { key = @(my); rows[key] = [NSMutableArray array]; }
        [rows[key] addObject:x];
    }
    NSArray *keys = [[rows allKeys] sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray *order = [NSMutableArray array];
    if (keys.count) { [order addObject:keys.firstObject]; if (keys.count > 1) [order addObject:keys.lastObject]; }
    for (NSNumber *k in order) {
        NSArray *r = rows[k];
        if (r.count < 3) continue;
        UIView *left = nil; CGFloat lx = CGFLOAT_MAX;
        for (UIView *x in r) { CGFloat mx = CGRectGetMinX([x convertRect:x.bounds toView:panel]); if (mx < lx) { lx = mx; left = x; } }
        if (left) { if (via) *via = k == keys.firstObject ? @"topRowLeft" : @"bottomRowLeft"; return left; }
    }
    return nil;
}
// 点一下：控件 sendActions；集合视图格子走 didSelectItem；带点按手势的调它的 target/action（私有 ivar，全在 @try 里）
static BOOL WCGEmojiTap(UIView *v) {
    if ([v isKindOfClass:[UIControl class]]) { [(UIControl *)v sendActionsForControlEvents:UIControlEventTouchUpInside]; return YES; }
    if ([v isKindOfClass:[UICollectionViewCell class]]) {
        UIView *cv = v.superview;
        while (cv && ![cv isKindOfClass:[UICollectionView class]]) cv = cv.superview;
        UICollectionView *col = (UICollectionView *)cv;
        NSIndexPath *ip = [col indexPathForCell:(UICollectionViewCell *)v];
        if (col && ip && [col.delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) {
            [col selectItemAtIndexPath:ip animated:NO scrollPosition:UICollectionViewScrollPositionNone];
            [col.delegate collectionView:col didSelectItemAtIndexPath:ip];
            return YES;
        }
    }
    for (UIView *x = v; x && x != v.superview.superview; x = x.superview) {
        for (UIGestureRecognizer *g in x.gestureRecognizers) {
            if (![g isKindOfClass:[UITapGestureRecognizer class]]) continue;
            @try {
                NSArray *ts = [g valueForKey:@"_targets"];
                for (id t in ts) {
                    Ivar it = class_getInstanceVariable([t class], "_target"), ia = class_getInstanceVariable([t class], "_action");
                    if (!it || !ia) continue;
                    id target = object_getIvar(t, it);
                    SEL action = *(SEL *)((uint8_t *)(__bridge void *)t + ivar_getOffset(ia));
                    if (target && action && [target respondsToSelector:action]) { ((void (*)(id, SEL, id))objc_msgSend)(target, action, g); return YES; }
                }
            } @catch (__unused NSException *e) {}
        }
    }
    return NO;
}
static void WCGEmojiTrySearch(UIWindow *win, int attempt) {
    UIView *panel = WCGEmojiPanelAny(win);
    NSMutableString *dump = attempt >= 4 ? [NSMutableString string] : nil;
    NSString *via = nil;
    UIView *btn = panel ? WCGEmojiSearchBtnIn(panel, &via, dump) : nil;
    if (btn) {
        BOOL ok = WCGEmojiTap(btn);
        WCGDiagLog([NSString stringWithFormat:@"emoji search tap via=%@ cls=%@ label=%@ ok=%d attempt=%d", via, NSStringFromClass([btn class]), btn.accessibilityLabel ?: @"", ok, attempt]);
        if (!ok) WCGShowToast(@"表情搜索按钮点不动，回传「功能诊断」给我");
        return;
    }
    if (attempt < 4) {
        __weak UIWindow *ww = win;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGEmojiTrySearch(ww, attempt + 1); });
        return;
    }
    WCGDiagLog([NSString stringWithFormat:@"emoji search not found panel=%@ cands=%@", panel ? NSStringFromClass([panel class]) : @"none", dump.length ? dump : @"-"]);
    WCGShowToast(@"没找到表情搜索，回传「功能诊断」给我");
}

@implementation WCGEmojiSearchHandler
+ (instancetype)shared { static WCGEmojiSearchHandler *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGEmojiSearchHandler new]; }); return s; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { return WCGEmojiLongPressSearchEnabled(); }
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    @try {
        UIView *btn = g.view;
        UIWindow *win = btn.window;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        BOOL open = WCGEmojiPanelAny(win) != nil;
        WCGDiagLog([NSString stringWithFormat:@"emoji lp fire panelOpen=%d btn=%@", open, NSStringFromClass([btn class])]);
        if (!open) {
            if ([btn isKindOfClass:[UIControl class]]) [(UIControl *)btn sendActionsForControlEvents:UIControlEventTouchUpInside];
            else WCGEmojiTap(btn);
        }
        __weak UIWindow *ww = win;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((open ? 0.05 : 0.35) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGEmojiTrySearch(ww, 0); });
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"emoji lp EXC %@", e.reason]); }
}
@end
