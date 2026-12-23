// WCGlow · EmojiSearch
// 0.0-9：长按输入框右边的表情（笑脸）按钮 → 打开微信的表情搜索（表情面板标签栏最左边的放大镜）。
// 开关 tag 58（kWCGKeyEmojiLongPressSearch），默认关。
// 做法：输入栏 layoutSubviews / 自愈时给表情按钮挂一个我们的长按手势（记号 kWCGEmojiLPMarkKey，不碰微信自己的点按和「+」的手势）；
// 长按开始：表情面板没开就先对表情按钮 sendActions 打开它，排版完了在面板里找搜索按钮点一下。找不到就提示 + 诊断列候选。
// 微信这几个类名 / 属性名都没在头文件里核对过（是猜的），全部按运行时 respondsToSelector / 类名包含判断，找不到不会崩。

#import "WCG.h"
#import <substrate.h>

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
        if (x != panel && (x.hidden || x.alpha < 0.01)) continue;   // 0.1-0：面板本身可能被我们设成 alpha 0（无感打开），不跳过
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
// ================= 0.1-0：无感打开表情面板 =================
// 0.0-9 设备反馈：长按后表情面板先明显弹出来，再弹出表情搜索页。0.1-0：
//   面板没开时：先在聊天页视图最上面盖一张聊天页当前样子的静态截图（gWCGEmojiQuietCover，挡触摸），
//   再在 [UIView performWithoutAnimation:] + CATransaction 关隐式动画里点表情按钮（输入栏升高、面板出现都不带动画），
//   之后 0.6 秒内逐帧（CADisplayLink）把截图提到最前、把面板 alpha 设 0（原值记着）；照旧在面板里找搜索按钮点。
//   看到搜索页出来了（窗口最上层的控制器变了 / 聊天页不在窗口里）→ 等用户回到聊天页（每 0.25 秒看一次；pageSheet 不会调聊天页 viewWillAppear，所以用轮询）：
//   在截图下面不带动画把面板收回到长按前的状态（键盘原来开着 = 回键盘，原来没开 = 都收起），恢复面板 alpha，拿掉截图。
//   用户看到的只有搜索页弹出来。3 秒内搜索页没出来 / 没找到搜索按钮：恢复 alpha、拿掉截图，面板照 0.0-9 那样留着。
// 收面板：先试输入栏上的无参方法（名字都是猜的，逐个核对 respondsToSelector + 0 参数 + 返回 void），调完面板还在就再点一次表情按钮（切到键盘），原来没开键盘再收键盘。
static int gWCGEmojiQuietPhase = 0;                  // 0 空闲 / 1 已打开面板、等搜索页 / 2 搜索页已出来、等回到聊天页
static CFTimeInterval gWCGEmojiQuietAt = 0;
static UIView *gWCGEmojiQuietCover = nil;            // 聊天页截图（强引用，结束时拿掉）
static __weak UIView *gWCGEmojiQuietPanel = nil;     // 我们设成 alpha 0 的面板
static CGFloat gWCGEmojiQuietPanelAlpha = 1;
static __weak UIViewController *gWCGEmojiQuietChat = nil;
static __weak UIView *gWCGEmojiQuietBtn = nil;
static __weak UIViewController *gWCGEmojiQuietTopBefore = nil;
static BOOL gWCGEmojiQuietKbWasUp = NO;
static CADisplayLink *gWCGEmojiQuietLink = nil;
static NSTimer *gWCGEmojiQuietTimer = nil;

// 窗口最上层的控制器（presented → 导航栈顶 → tab 选中）
static UIViewController *WCGEmojiTopVC(UIViewController *root) {
    UIViewController *v = root;
    for (int i = 0; v && i < 12; i++) {
        if (v.presentedViewController && !v.presentedViewController.isBeingDismissed) { v = v.presentedViewController; continue; }
        if ([v isKindOfClass:[UINavigationController class]] && ((UINavigationController *)v).topViewController) { v = ((UINavigationController *)v).topViewController; continue; }
        if ([v isKindOfClass:[UITabBarController class]] && ((UITabBarController *)v).selectedViewController) { v = ((UITabBarController *)v).selectedViewController; continue; }
        break;
    }
    return v;
}
static UIViewController *WCGEmojiChatOf(UIView *v) {
    Class cc = NSClassFromString(@"BaseMsgContentViewController");
    for (UIResponder *r = v; r; r = r.nextResponder) if (cc && [r isKindOfClass:cc]) return (UIViewController *)r;
    return nil;
}
static UIView *WCGEmojiToolOf(UIView *v) {
    Class tc = NSClassFromString(@"MMInputToolView");
    for (UIView *x = v; x; x = x.superview) if (tc && [x isKindOfClass:tc]) return x;
    return nil;
}
static void WCGEmojiNoAnim(void (^blk)(void)) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [UIView performWithoutAnimation:blk];
    [CATransaction commit];
}
// 逐帧：截图提到最前，面板 alpha 0
@interface WCGEmojiQuietTicker : NSObject
- (void)tick;
- (void)poll;
@end
static void WCGEmojiQuietHidePanelNow(void) {
    UIViewController *chat = gWCGEmojiQuietChat;
    UIView *cov = gWCGEmojiQuietCover;
    if (chat.isViewLoaded && cov.superview == chat.view && chat.view.subviews.lastObject != cov) [chat.view bringSubviewToFront:cov];
    UIView *p = gWCGEmojiQuietPanel;
    if (!p) {
        p = WCGEmojiPanelAny(chat.view.window);
        if (p) { gWCGEmojiQuietPanel = p; gWCGEmojiQuietPanelAlpha = p.alpha; }
    }
    if (p && p.alpha > 0.001) WCGEmojiNoAnim(^{ p.alpha = 0; });
}
static void WCGEmojiQuietStopLink(void) { [gWCGEmojiQuietLink invalidate]; gWCGEmojiQuietLink = nil; }
static void WCGEmojiQuietStopTimer(void) { [gWCGEmojiQuietTimer invalidate]; gWCGEmojiQuietTimer = nil; }
// 收回到长按前的状态（在截图下面、不带动画）
static NSString *WCGEmojiQuietCollapse(void) {
    UIView *p = gWCGEmojiQuietPanel;
    UIViewController *chat = gWCGEmojiQuietChat;
    UIView *btn = gWCGEmojiQuietBtn;
    UIView *tool = WCGEmojiToolOf(btn);
    if (!p || !p.window || p.hidden) return @"already";
    __block NSString *via = nil;
    WCGEmojiNoAnim(^{
        // 名字都是猜的：只认 0 参数、返回 void 的
        for (NSString *sn in @[@"hideAllPanel", @"hideAllPanels", @"hidePanelAndKeyboard", @"hideKeyboardAndPanel", @"resetInputToolViewState"]) {
            SEL sel = NSSelectorFromString(sn);
            if (!tool || ![tool respondsToSelector:sel]) continue;
            Method m = class_getInstanceMethod([tool class], sel);
            char rt[8] = {0};
            if (m) method_getReturnType(m, rt, sizeof(rt));
            if (!m || method_getNumberOfArguments(m) != 2 || rt[0] != 'v') continue;
            @try { ((void (*)(id, SEL))objc_msgSend)(tool, sel); via = sn; } @catch (__unused NSException *e) { via = nil; }
            break;
        }
        BOOL still = p.window && !p.hidden && CGRectIntersectsRect([p convertRect:p.bounds toView:nil], p.window.bounds);
        if (still || !via) {
            // 兜底：再点一次表情按钮（面板 → 键盘），原来没开键盘就收起
            if ([btn isKindOfClass:[UIControl class]]) [(UIControl *)btn sendActionsForControlEvents:UIControlEventTouchUpInside];
            else if (btn) WCGEmojiTap(btn);
            via = via ? [via stringByAppendingString:@"+btn"] : @"btn";
            if (!gWCGEmojiQuietKbWasUp) {
                UITextView *tv = chat ? WCGFindInputTextView(chat) : nil;
                if (tv.isFirstResponder) [tv resignFirstResponder];
                via = [via stringByAppendingString:@"+resign"];
            }
        }
        [chat.view layoutIfNeeded];
    });
    return via;
}
static void WCGEmojiQuietEnd(NSString *why, BOOL collapse) {
    if (!gWCGEmojiQuietPhase) return;
    WCGEmojiQuietStopLink();
    WCGEmojiQuietStopTimer();
    NSString *how = nil;
    @try { if (collapse) how = WCGEmojiQuietCollapse(); } @catch (NSException *e) { how = [NSString stringWithFormat:@"EXC %@", e.reason]; }
    UIView *p = gWCGEmojiQuietPanel;
    if (p && p.alpha < gWCGEmojiQuietPanelAlpha) { CGFloat a = gWCGEmojiQuietPanelAlpha; WCGEmojiNoAnim(^{ p.alpha = a; }); }
    UIView *cov = gWCGEmojiQuietCover;
    gWCGEmojiQuietCover = nil;
    gWCGEmojiQuietPanel = nil;
    gWCGEmojiQuietPhase = 0;
    WCGDiagLog([NSString stringWithFormat:@"emoji quiet end why=%@ collapse=%@ t=%.2f", why, how ?: @"-", CACurrentMediaTime() - gWCGEmojiQuietAt]);
    // 等这一轮布局提交了再拿掉截图（收面板的变化先画到截图下面）
    dispatch_async(dispatch_get_main_queue(), ^{ [cov removeFromSuperview]; });
}
static WCGEmojiQuietTicker *WCGEmojiQuietTickerShared(void) {
    static WCGEmojiQuietTicker *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [WCGEmojiQuietTicker new]; }); return t;
}
// 点了搜索按钮之后：每 0.05 秒看搜索页出来没有（3 秒），出来了每 0.25 秒看是否回到聊天页（最多 30 分钟）
static void WCGEmojiQuietWatchStart(void) {
    WCGEmojiQuietStopTimer();
    gWCGEmojiQuietTimer = [NSTimer scheduledTimerWithTimeInterval:0.05 target:WCGEmojiQuietTickerShared() selector:@selector(poll) userInfo:nil repeats:YES];
}
void WCGEmojiSearchVCSeen(UIViewController *vc);
@implementation WCGEmojiQuietTicker
- (void)tick {
    if (gWCGEmojiQuietPhase != 1 || CACurrentMediaTime() - gWCGEmojiQuietAt > 0.6) { WCGEmojiQuietStopLink(); if (gWCGEmojiQuietPhase == 1) WCGEmojiQuietHidePanelNow(); return; }
    @try { WCGEmojiQuietHidePanelNow(); } @catch (__unused NSException *e) {}
}
- (void)poll {
    UIViewController *chat = gWCGEmojiQuietChat;
    if (!chat) { WCGEmojiQuietEnd(@"chat gone", NO); return; }
    CFTimeInterval dt = CACurrentMediaTime() - gWCGEmojiQuietAt;
    UIWindow *w = chat.view.window;
    UIViewController *top = w ? WCGEmojiTopVC(w.rootViewController) : nil;
    if (gWCGEmojiQuietPhase == 1) {
        WCGEmojiQuietHidePanelNow();
        BOOL shown = !w || (top && top != chat && top != gWCGEmojiQuietTopBefore);
        if (shown) {
            gWCGEmojiQuietPhase = 2;
            WCGDiagLog([NSString stringWithFormat:@"emoji quiet search shown top=%@ presented=%@ t=%.2f", top ? NSStringFromClass([top class]) : @"(chat off window)",
                chat.navigationController.presentedViewController ? NSStringFromClass([chat.navigationController.presentedViewController class]) : @"-", dt]);
            if (top) WCGEmojiSearchVCSeen(top);
            WCGEmojiQuietStopTimer();
            gWCGEmojiQuietTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(poll) userInfo:nil repeats:YES];
        } else if (dt > 3.0) WCGEmojiQuietEnd(@"search page not shown in 3s", NO);
        return;
    }
    if (gWCGEmojiQuietPhase == 2) {
        if (chat.isViewLoaded && gWCGEmojiQuietCover.superview == chat.view && chat.view.subviews.lastObject != gWCGEmojiQuietCover) [chat.view bringSubviewToFront:gWCGEmojiQuietCover];
        UIView *qp = gWCGEmojiQuietPanel;
        if (qp && qp.alpha > 0.001) WCGEmojiNoAnim(^{ qp.alpha = 0; });
        if (w && (top == chat || top == gWCGEmojiQuietTopBefore)) WCGEmojiQuietEnd(@"back to chat", YES);
        else if (dt > 1800) WCGEmojiQuietEnd(@"timeout", NO);
    }
}
@end
// 长按开始、面板没开：盖截图 + 无动画打开
static void WCGEmojiQuietOpen(UIView *btn) {
    if (gWCGEmojiQuietPhase) WCGEmojiQuietEnd(@"restart", NO);
    UIViewController *chat = WCGEmojiChatOf(btn);
    UIImageView *cov = (chat.isViewLoaded && chat.view.window) ? WCGStaticSnapshot(chat.view, nil) : nil;
    if (cov) {
        cov.userInteractionEnabled = YES;   // 挡住触摸（等搜索页 / 回来时拿掉）
        cov.frame = chat.view.bounds;
        [chat.view addSubview:cov];
        gWCGEmojiQuietCover = cov;
        gWCGEmojiQuietChat = chat;
        gWCGEmojiQuietBtn = btn;
        gWCGEmojiQuietTopBefore = WCGEmojiTopVC(chat.view.window.rootViewController);
        gWCGEmojiQuietKbWasUp = WCGFindInputTextView(chat).isFirstResponder;
        gWCGEmojiQuietPanel = nil;
        gWCGEmojiQuietPhase = 1;
        gWCGEmojiQuietAt = CACurrentMediaTime();
    }
    WCGEmojiNoAnim(^{
        if ([btn isKindOfClass:[UIControl class]]) [(UIControl *)btn sendActionsForControlEvents:UIControlEventTouchUpInside];
        else WCGEmojiTap(btn);
        if (cov) { [chat.view layoutIfNeeded]; WCGEmojiQuietHidePanelNow(); }
    });
    if (cov) {
        WCGEmojiQuietStopLink();
        gWCGEmojiQuietLink = [CADisplayLink displayLinkWithTarget:WCGEmojiQuietTickerShared() selector:@selector(tick)];
        [gWCGEmojiQuietLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        WCGEmojiQuietStopTimer();
        // 3 秒兜底（搜索按钮一直没点成）：poll 在 phase 1 会处理超时
        gWCGEmojiQuietTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 target:WCGEmojiQuietTickerShared() selector:@selector(poll) userInfo:nil repeats:YES];
    }
    WCGDiagLog([NSString stringWithFormat:@"emoji quiet open cover=%d chat=%@ kb=%d panel=%@", cov != nil, chat ? NSStringFromClass([chat class]) : @"none", gWCGEmojiQuietKbWasUp,
        gWCGEmojiQuietPanel ? NSStringFromClass([gWCGEmojiQuietPanel class]) : @"(later)"]);
}

static void WCGEmojiQuietWatchStart(void);
static void WCGEmojiQuietEnd(NSString *why, BOOL collapse);
static void WCGEmojiTrySearch(UIWindow *win, int attempt) {
    UIView *panel = gWCGEmojiQuietPanel.window ? gWCGEmojiQuietPanel : WCGEmojiPanelAny(win);   // 0.1-0：无感打开时面板是 alpha 0，用记着的
    NSMutableString *dump = attempt >= 4 ? [NSMutableString string] : nil;
    NSString *via = nil;
    UIView *btn = panel ? WCGEmojiSearchBtnIn(panel, &via, dump) : nil;
    if (btn) {
        BOOL ok = WCGEmojiTap(btn);
        WCGDiagLog([NSString stringWithFormat:@"emoji search tap via=%@ cls=%@ label=%@ ok=%d attempt=%d", via, NSStringFromClass([btn class]), btn.accessibilityLabel ?: @"", ok, attempt]);
        if (!ok) WCGShowToast(@"表情搜索按钮点不动，回传「功能诊断」给我");
        if (gWCGEmojiQuietPhase == 1) { if (ok) WCGEmojiQuietWatchStart(); else WCGEmojiQuietEnd(@"tap failed", NO); }   // 0.1-0
        return;
    }
    if (attempt < 4) {
        __weak UIWindow *ww = win;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGEmojiTrySearch(ww, attempt + 1); });
        return;
    }
    WCGDiagLog([NSString stringWithFormat:@"emoji search not found panel=%@ cands=%@", panel ? NSStringFromClass([panel class]) : @"none", dump.length ? dump : @"-"]);
    WCGEmojiQuietEnd(@"search btn not found", NO);   // 0.1-0：找不到就把面板露出来（和 0.0-9 一样）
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
        if (!open) WCGEmojiQuietOpen(btn);   // 0.1-0：盖截图 + 无动画打开，面板 alpha 0
        __weak UIWindow *ww = win;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((open ? 0.05 : 0.35) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGEmojiTrySearch(ww, 0); });
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"emoji lp EXC %@", e.reason]); }
}
@end

// ================= 0.1-0：隐藏「AI找表情」（开关 tag 60，kWCGKeyHideAIEmoji，默认关）=================
// 表情搜索页（全部表情 / 合成表情）底部有一条「•• AI找表情」+ 下面一行小字。开关开着时把这条（和小字）藏掉，别的不动。
// 搜索页的类名没核对过：只认类名同时含 Emoticon/Emoji 和 Search 的控制器（不区分大小写）。
// 认到的途径：我们的长按流程看到的最上层控制器、UIViewController presentViewController（UIKitHooks.xm）弹出的控制器（导航控制器看它的栈顶 / 根）。
// 认到后：类名记进 kWCGKeyEmojiSearchVCClass（下次启动开关开着就直接装），运行时给这个类装 viewWillAppear: / viewDidLayoutSubviews 钩子
// （MSHookMessageEx，先核对方法存在、签名 v@: / v@:B），钩子里开关开着才藏；开关关了把我们藏过的放回来。诊断 `emoji ai vc=` / `emoji ai hide`。
static BOOL WCGHideAIEmojiEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyHideAIEmoji]; }
BOOL WCGHideAIEmojiEnabled(void) { WCG_PREF_CACHED(BOOL, WCGHideAIEmojiEnabledRead()); }
static char kWCGEmojiAIHiddenKey;      // 控制器上：我们藏过的视图（NSHashTable 弱引用）
static NSMutableDictionary<NSString *, NSValue *> *gWCGEmojiAIOrig = nil;   // 「类名|方法」→ 原 IMP
static NSMutableSet<NSString *> *gWCGEmojiAILogged = nil;
static BOOL WCGEmojiIsSearchVCName(NSString *cn) {
    if (!cn.length) return NO;
    BOOL e = [cn rangeOfString:@"Emoticon" options:NSCaseInsensitiveSearch].location != NSNotFound || [cn rangeOfString:@"Emoji" options:NSCaseInsensitiveSearch].location != NSNotFound;
    return e && [cn rangeOfString:@"Search" options:NSCaseInsensitiveSearch].location != NSNotFound;
}
static NSString *WCGEmojiViewText(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text ?: ((UILabel *)v).attributedText.string;
    if ([v isKindOfClass:[UIButton class]]) return [(UIButton *)v currentTitle] ?: [(UIButton *)v currentAttributedTitle].string;
    return nil;
}
static NSString *WCGEmojiClassChain(UIView *v, UIView *stop) {
    NSMutableArray *a = [NSMutableArray array];
    for (UIView *x = v; x && x != stop && a.count < 8; x = x.superview) [a addObject:NSStringFromClass([x class])];
    return [a componentsJoinedByString:@"<"];
}
static void WCGEmojiAIApply(UIViewController *vc) {
    if (!vc.isViewLoaded) return;
    NSHashTable *hid = objc_getAssociatedObject(vc, &kWCGEmojiAIHiddenKey);
    if (!WCGHideAIEmojiEnabled()) {   // 开关关了：放回来
        if (hid.count) { for (UIView *x in hid.allObjects) x.hidden = NO; [hid removeAllObjects]; }
        return;
    }
    UIView *root = vc.view;
    if (!root.window) return;
    for (UIView *x in hid.allObjects) if (!x.hidden) x.hidden = YES;   // 微信重排时又显示了：再藏
    if (hid.count) return;
    static char kWCGEmojiAIScanAtKey;   // 没找到时 0.3 秒内不重扫（布局很频繁）
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *last = objc_getAssociatedObject(vc, &kWCGEmojiAIScanAtKey);
    if (last && now - last.doubleValue < 0.3) return;
    objc_setAssociatedObject(vc, &kWCGEmojiAIScanAtKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIView *label = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < 3000) {
        UIView *x = q[i++];
        if (x.hidden) continue;
        NSString *t = WCGEmojiViewText(x);
        if (!t.length) t = x.accessibilityLabel;
        if ([t containsString:@"AI找表情"]) { label = x; break; }
        [q addObjectsFromArray:x.subviews];
    }
    if (!label) return;
    for (UIView *x = label.superview; x && x != root; x = x.superview) if ([x isKindOfClass:[UIScrollView class]]) return;   // 在列表内容里的不算（只要底部固定的那条）
    CGFloat H = root.bounds.size.height, W = root.bounds.size.width;
    CGFloat maxH = MAX(160, H * 0.22);
    // 容器：从文字往上，最上面一个「高 ≤ maxH、宽 ≤ 屏宽、在屏幕下半部分」的祖先（同一条里的小字一般也在里面）
    UIView *bar = label;
    for (UIView *x = label.superview; x && x != root; x = x.superview) {
        CGRect r = [x convertRect:x.bounds toView:root];
        if (r.size.height > maxH || r.size.width > W + 1 || CGRectGetMidY(r) < H * 0.5) break;
        bar = x;
    }
    if (!hid) { hid = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(vc, &kWCGEmojiAIHiddenKey, hid, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    bar.hidden = YES;
    [hid addObject:bar];
    // 小字不在容器里时：容器正下方 44 点内、横向重叠、字号 ≤ 13 的标签一起藏
    CGRect br = [bar convertRect:bar.bounds toView:root];
    NSUInteger caps = 0;
    [q removeAllObjects]; [q addObject:root]; i = 0;
    while (i < q.count && i < 3000) {
        UIView *x = q[i++];
        if (x == bar || x.hidden || [x isKindOfClass:[UIScrollView class]]) continue;
        if ([x isKindOfClass:[UILabel class]] && ((UILabel *)x).font.pointSize <= 13.5 && ((UILabel *)x).text.length) {
            CGRect r = [x convertRect:x.bounds toView:root];
            if (r.origin.y >= CGRectGetMaxY(br) - 4 && r.origin.y <= CGRectGetMaxY(br) + 44 && CGRectGetMaxX(r) > br.origin.x && r.origin.x < CGRectGetMaxX(br)) { x.hidden = YES; [hid addObject:x]; caps++; continue; }
        }
        [q addObjectsFromArray:x.subviews];
    }
    WCGDiagLog([NSString stringWithFormat:@"emoji ai hide vc=%@ bar=%@ frame=%@ label=%@ chain=%@ caps=%lu", NSStringFromClass([vc class]), NSStringFromClass([bar class]),
        NSStringFromCGRect(br), NSStringFromClass([label class]), WCGEmojiClassChain(label, root), (unsigned long)caps]);
}
static IMP WCGEmojiAIOrigFor(id self, SEL _cmd) {
    for (Class c = object_getClass(self); c; c = class_getSuperclass(c)) {
        NSValue *v = gWCGEmojiAIOrig[[NSString stringWithFormat:@"%s|%s", class_getName(c), sel_getName(_cmd)]];
        if (v) return (IMP)v.pointerValue;
    }
    return NULL;
}
static void WCGEmojiAIHookLayout(id self, SEL _cmd) {
    IMP o = WCGEmojiAIOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL))o)(self, _cmd);
    @try { WCGEmojiAIApply(self); } @catch (__unused NSException *e) {}
}
static void WCGEmojiAIHookAppear(id self, SEL _cmd, BOOL animated) {
    IMP o = WCGEmojiAIOrigFor(self, _cmd);
    if (o) ((void (*)(id, SEL, BOOL))o)(self, _cmd, animated);
    @try { WCGEmojiAIApply(self); } @catch (__unused NSException *e) {}
}
// 给认到的搜索页类装钩子（每个类一次；主线程调）
static void WCGEmojiAIHookClass(Class c) {
    if (!c || ![c isSubclassOfClass:[UIViewController class]] || !WCGEmojiIsSearchVCName(NSStringFromClass(c))) return;
    if (!gWCGEmojiAIOrig) gWCGEmojiAIOrig = [NSMutableDictionary dictionary];
    NSString *cn = NSStringFromClass(c);
    NSMutableArray *done = [NSMutableArray array];
    for (NSArray *e in @[@[@"viewDidLayoutSubviews", @"v"], @[@"viewWillAppear:", @"B"]]) {
        NSString *k = [NSString stringWithFormat:@"%@|%@", cn, e[0]];
        if (gWCGEmojiAIOrig[k]) continue;
        SEL sel = NSSelectorFromString(e[0]);
        Method m = class_getInstanceMethod(c, sel);
        char rt[8] = {0};
        if (m) method_getReturnType(m, rt, sizeof(rt));
        if (!m || rt[0] != 'v' || method_getNumberOfArguments(m) != ([e[1] isEqualToString:@"B"] ? 3 : 2)) continue;
        IMP orig = NULL;
        MSHookMessageEx(c, sel, [e[1] isEqualToString:@"B"] ? (IMP)WCGEmojiAIHookAppear : (IMP)WCGEmojiAIHookLayout, &orig);
        if (!orig) continue;
        gWCGEmojiAIOrig[k] = [NSValue valueWithPointer:(const void *)orig];
        [done addObject:e[0]];
    }
    if (done.count) WCGDiagLog([NSString stringWithFormat:@"emoji ai hooks %@: %@", cn, [done componentsJoinedByString:@","]]);
}
// 看到一个控制器（我们的长按流程 / present 钩子）：是表情搜索页就记诊断，开关开着就记类名 + 装钩子 + 马上藏一次
void WCGEmojiSearchVCSeen(UIViewController *vc) {
    if (!vc) return;
    UIViewController *t = vc;
    if ([t isKindOfClass:[UINavigationController class]]) t = ((UINavigationController *)t).topViewController ?: ((UINavigationController *)t).viewControllers.firstObject;
    NSString *cn = t ? NSStringFromClass([t class]) : nil;
    if (!WCGEmojiIsSearchVCName(cn)) return;
    if (!gWCGEmojiAILogged) gWCGEmojiAILogged = [NSMutableSet set];
    if (![gWCGEmojiAILogged containsObject:cn]) {
        [gWCGEmojiAILogged addObject:cn];
        NSMutableArray *sup = [NSMutableArray array];
        for (Class c = class_getSuperclass([t class]); c && sup.count < 4; c = class_getSuperclass(c)) [sup addObject:NSStringFromClass(c)];
        WCGDiagLog([NSString stringWithFormat:@"emoji ai vc=%@ super=%@ via=%@ on=%d", cn, [sup componentsJoinedByString:@"<"], t == vc ? @"vc" : @"nav", WCGHideAIEmojiEnabled()]);
    }
    if (!WCGHideAIEmojiEnabled()) return;
    if (![[[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyEmojiSearchVCClass] isEqualToString:cn]) WCGSetPref(kWCGKeyEmojiSearchVCClass, cn);
    WCGEmojiAIHookClass([t class]);
    __weak UIViewController *wt = t;
    for (NSNumber *d in @[@0.05, @0.4]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ @try { WCGEmojiAIApply(wt); } @catch (__unused NSException *e) {} });
}
// 开关开着时（WCGLazyHooksCheck 调）：上次记下的类名还在就直接装
void WCGEmojiAIHooksInstallLearned(void) {
    NSString *cn = [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyEmojiSearchVCClass];
    if (!cn.length) return;
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ WCGEmojiAIHooksInstallLearned(); }); return; }
    WCGEmojiAIHookClass(NSClassFromString(cn));
}
