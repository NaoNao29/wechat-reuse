// WCGlow · EmojiSearch
// 0.0-9：长按输入框右边的表情（笑脸）按钮 → 打开微信的表情搜索（表情面板标签栏最左边的放大镜）。
// 开关 tag 58（kWCGKeyEmojiLongPressSearch），默认关。
// 做法：输入栏 layoutSubviews / 自愈时给表情按钮挂一个我们的长按手势（记号 kWCGEmojiLPMarkKey，不碰微信自己的点按和「+」的手势）；
// 长按开始：表情面板没开就先对表情按钮 sendActions 打开它，排版完了在面板里找搜索按钮点一下。找不到就提示 + 诊断列候选。
// 微信这几个类名 / 属性名都没在头文件里核对过（是猜的），全部按运行时 respondsToSelector / 类名包含判断，找不到不会崩。
// 0.1-1：长按 0.3 秒；无感打开后马上点搜索（不再等 0.35 秒，找不到每 0.1 秒再试）；无感期间学搜索页怎么弹出来（WCGEmojiPresentSeen），
//        学到的每一块都对得上时直接弹搜索页、不开面板（WCGEmojiDirectTry），否则照旧走无感面板。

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
        if ([o isKindOfClass:[UIView class]] && [(UIView *)o window] && !((UIView *)o).hidden && WCGBottomInTool((UIView *)o, tool)) { if (via) *via = k; return o; }   // 0.1-4m-e：挪进玻璃的按原父视图算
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
    // 0.1-4m-e：我们的玻璃（tag 9431–9480：底栏容器 / 按钮圆玻璃）自己不当候选，但要往里找（挪进玻璃 contentView 的按钮在里面，深度到 7）；深度 6 → 10
    while (i < q.count && i < 800) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != tool) {
            if (x.hidden || x.alpha < 0.01) continue;
            BOOL oursTag = x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR26;
            if (x == plus || [x isDescendantOfView:plus]) continue;
            if (!oursTag && ![plus isDescendantOfView:x] && [x isKindOfClass:[UIControl class]] && ![x isKindOfClass:[UITextField class]] && x.userInteractionEnabled) {
                CGSize z = x.bounds.size;
                CGRect r = [x convertRect:x.bounds toView:tool];
                BOOL sameRow = fabs(CGRectGetMidY(r) - CGRectGetMidY(pr)) < 12;
                if (z.width >= 20 && z.width <= 70 && z.height >= 20 && z.height <= 60 && sameRow && CGRectGetMidX(r) > minX && CGRectGetMaxX(r) <= CGRectGetMinX(pr) + 4 && CGRectGetMidX(r) > bestX) {
                    bestX = CGRectGetMidX(r); best = x;
                }
                continue;
            }
        }
        if (d < 10) for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    if (best && via) *via = @"pos";
    return best;
}
static BOOL WCGEmojiHasOurs(UIView *v) {
    for (UIGestureRecognizer *g in v.gestureRecognizers) if (objc_getAssociatedObject(g, &kWCGEmojiLPMarkKey)) {
        if (!g.enabled) g.enabled = YES;
        if ([g isKindOfClass:[UILongPressGestureRecognizer class]] && fabs(((UILongPressGestureRecognizer *)g).minimumPressDuration - 0.3) > 0.01) ((UILongPressGestureRecognizer *)g).minimumPressDuration = 0.3;   // 0.1-1：旧手势也改 0.3 秒
        return YES;
    }
    return NO;
}
static void WCGEmojiRemoveOurs(UIView *v) {
    for (UIGestureRecognizer *g in [v.gestureRecognizers copy]) if (objc_getAssociatedObject(g, &kWCGEmojiLPMarkKey)) [v removeGestureRecognizer:g];
}
// 输入栏 layoutSubviews（1 秒节流）/ 自愈时调：开关开着就保证表情按钮上挂着我们的长按；关着就拿掉
// 0.1-4m-e：返回 YES = 这次真的装了手势；核对按手势真的挂在现在这个视图上（不看记号），挪进玻璃的按钮按原父视图算在输入栏里；
//   手势换成 WCGBottomLPGR（识别不到记 `bottom gr lost`）；每个输入栏实例第一次装必记 `emoji lp install`
BOOL WCGEmojiSearchEnsure(UIView *tool, BOOL force) {
    if (!tool || !tool.window) return NO;
    WCGWeakBox *box = objc_getAssociatedObject(tool, &kWCGEmojiRefKey);
    UIView *cur = box.view;
    if (!WCGEmojiLongPressSearchEnabled()) {
        if (cur) { WCGEmojiRemoveOurs(cur); objc_setAssociatedObject(tool, &kWCGEmojiRefKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return NO;
    }
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *last = objc_getAssociatedObject(tool, &kWCGEmojiTimeKey);
    BOOL ok = cur && cur.window == tool.window && WCGBottomInTool(cur, tool) && WCGEmojiHasOurs(cur);
    if (!force && last && now - last.doubleValue < (ok ? 1.0 : 0.2)) return NO;
    objc_setAssociatedObject(tool, &kWCGEmojiTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *via = nil;
    UIView *found = WCGEmojiFind(tool, &via);
    if (!found) return NO;
    if (found == cur && ok) return NO;
    if (cur && cur != found) WCGEmojiRemoveOurs(cur);
    BOOL inst = NO;
    if (!WCGEmojiHasOurs(found)) {
        WCGBottomLPGR *lp = [[WCGBottomLPGR alloc] initWithTarget:[WCGEmojiSearchHandler shared] action:@selector(onLongPress:)];
        lp.wcgKind = @"emojiLP";
        lp.minimumPressDuration = 0.3;   // 0.1-1：0.45 → 0.3
        lp.delegate = [WCGEmojiSearchHandler shared];
        objc_setAssociatedObject(lp, &kWCGEmojiLPMarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGBottomGRSetTool(lp, tool);
        [found addGestureRecognizer:lp];
        inst = YES;
    }
    WCGWeakBox *nb = [WCGWeakBox new];
    nb.view = found; nb.via = via;
    objc_setAssociatedObject(tool, &kWCGEmojiRefKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (WCGBottomFirstLog(tool, 2) || gWCGEmojiLogN++ < 12) WCGDiagLog([NSString stringWithFormat:@"emoji lp install via=%@ cls=%@(%p) frame=%@ new=%d replaced=%d tool=%p", via ?: @"?", NSStringFromClass([found class]), (__bridge void *)found, NSStringFromCGRect([found convertRect:found.bounds toView:tool]), inst, (cur && cur != found) ? 1 : 0, (__bridge void *)tool]);
    return inst;
}
UIView *WCGEmojiRefOf(UIView *tool) { WCGWeakBox *b = tool ? objc_getAssociatedObject(tool, &kWCGEmojiRefKey) : nil; return b.view; }
BOOL WCGEmojiIsOurLP(UIGestureRecognizer *g) { return g && objc_getAssociatedObject(g, &kWCGEmojiLPMarkKey) != nil; }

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
            if (WCGGRFireTargets(g)) return YES;   // 0.1-2n：共用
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
static void WCGEmojiNoAnim(void (^blk)(void)) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [UIView performWithoutAnimation:blk];
    [CATransaction commit];
}
// ================= 0.1-2l：长按表情整个流程里冻住聊天输入栏 =================
// 设备反馈（IMG_2900）：长按表情 → 搜索页的搜索框弹键盘，聊天页的输入栏（InputToolContainerView）跟着键盘升上去，关的时候从那个高度一下掉回来。
// 做法：长按开始（点表情按钮 / 弹搜索页之前）记下：聊天输入框是不是第一响应者（kb）、输入栏容器（MMInputToolView 往上 ≤ 6 层类名含 InputToolContainer）
// 和 MMInputToolView 自己的 center / bounds / transform、聊天表格（聊天页视图里面积最大的 UITableView，类名非 UI 开头）的 contentInset / contentOffset。
// 冻住期间给这几个对象的真实类运行时装 setFrame: / setCenter: / setBounds: / setTransform:（表格：setContentInset: / setContentOffset: / setContentOffset:animated:），
// 是冻住的那个对象就不调原方法（微信想要的值记下），别的对象原样（MSHookMessageEx，每个类每个方法一次；同一方法不钩有父子关系的两个类，免得递归）。
// 关：长按无感流程结束（WCGEmojiQuietEnd，收面板之后）或直接弹路回到聊天页时 WCGEmojiFrzClose：
//   原来键盘开着 → 聊天输入框不是第一响应者就 becomeFirstResponder，等 keyboardDidShow（或 0.35 秒）放开；
//   原来没开 → 是第一响应者就 resign，键盘还在就等 keyboardDidHide（或 0.35 秒），已经收了下一拍放开。
// 放开：微信最后想要的值和现在冻住的值不一样 → 用键盘的时长 / 曲线动画到它想要的（不跳）；一样就什么都不做。
// 保险：聊天页不在了（释放 / 导航栈顶换了且不在窗口）、3 秒内搜索页没出来、关了 3 秒还没放开、30 分钟 → 直接放开。
// 诊断 `emoji freeze on kb= bar= cont= tool= table=`、`emoji freeze off reason= dy= blk=`。
@interface WCGFrzItem : NSObject
@property (nonatomic, weak) UIView *v;
@property (nonatomic) BOOL isScroll;
@property (nonatomic) BOOL hasC, hasB, hasT, hasI, hasO;
@property (nonatomic) CGPoint wc, wo;
@property (nonatomic) CGRect wb;
@property (nonatomic) CGAffineTransform wt;
@property (nonatomic) UIEdgeInsets wi;
@property (nonatomic) int blk;
@property (nonatomic) int role;   // 0.1-2m：0 tool / 1 cont / 2 mid / 3 table
@end
@implementation WCGFrzItem
@end
typedef struct { Class c; SEL s; IMP o; } WCGFrzHook;
static WCGFrzHook gWCGFrzHooks[32];   // 0.1-2m：16 → 32（容器 + 中间层）
static int gWCGFrzHookN = 0;
static BOOL gWCGFrzActive = NO;
static int gWCGFrzState = 0;                         // 0 等搜索页 / 1 搜索页在 / 2 关了、等键盘放开
static unsigned gWCGFrzGen = 0;
static NSMutableArray<WCGFrzItem *> *gWCGFrzItems = nil;
static __weak UIViewController *gWCGFrzChat = nil;
static __weak UIViewController *gWCGFrzTop0 = nil, *gWCGFrzNavTop0 = nil;
static BOOL gWCGFrzKbWasUp = NO, gWCGFrzWaitShow = NO, gWCGFrzWaitHide = NO, gWCGFrzKbVisible = NO;
static CFTimeInterval gWCGFrzAt = 0, gWCGFrzCloseAt = 0;
static NSTimeInterval gWCGFrzKbDur = 0.25;
static NSInteger gWCGFrzKbCurve = 7;
static NSTimer *gWCGFrzTimer = nil;
static __weak UIView *gWCGFrzBoard = nil;            // 0.1-2m：无感流程交过来的表情面板（冻住期间 alpha 0，放开后恢复）
static CGFloat gWCGFrzBoardAlpha = 1;
static BOOL gWCGFrzBoardHeld = NO;
static IMP WCGFrzOrig(id self, SEL s) {
    for (Class c = object_getClass(self); c; c = class_getSuperclass(c))
        for (int i = 0; i < gWCGFrzHookN; i++) if (gWCGFrzHooks[i].c == c && gWCGFrzHooks[i].s == s) return gWCGFrzHooks[i].o;
    return NULL;
}
static WCGFrzItem *WCGFrzItemOf(id self) {
    if (!gWCGFrzActive) return nil;
    for (WCGFrzItem *it in gWCGFrzItems) if (it.v == self) return it;
    return nil;
}
static void WCGFrzSetFrame(UIView *self, SEL _cmd, CGRect f) {
    WCGFrzItem *it = WCGFrzItemOf(self);
    if (it) {
        it.wc = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f)); it.hasC = YES;
        if (CGAffineTransformIsIdentity(self.transform)) { CGRect b = it.hasB ? it.wb : self.bounds; b.size = f.size; it.wb = b; it.hasB = YES; }
        it.blk++; return;
    }
    IMP o = WCGFrzOrig(self, _cmd); if (o) ((void (*)(id, SEL, CGRect))o)(self, _cmd, f);
}
static void WCGFrzSetCenter(UIView *self, SEL _cmd, CGPoint c) {
    WCGFrzItem *it = WCGFrzItemOf(self);
    if (it) { it.wc = c; it.hasC = YES; it.blk++; return; }
    IMP o = WCGFrzOrig(self, _cmd); if (o) ((void (*)(id, SEL, CGPoint))o)(self, _cmd, c);
}
static void WCGFrzSetBounds(UIView *self, SEL _cmd, CGRect b) {
    WCGFrzItem *it = WCGFrzItemOf(self);
    if (it) { it.wb = b; it.hasB = YES; it.blk++; return; }
    IMP o = WCGFrzOrig(self, _cmd); if (o) ((void (*)(id, SEL, CGRect))o)(self, _cmd, b);
}
static void WCGFrzSetTransform(UIView *self, SEL _cmd, CGAffineTransform t) {
    WCGFrzItem *it = WCGFrzItemOf(self);
    if (it) { it.wt = t; it.hasT = YES; it.blk++; return; }
    IMP o = WCGFrzOrig(self, _cmd); if (o) ((void (*)(id, SEL, CGAffineTransform))o)(self, _cmd, t);
}
static void WCGFrzSetInset(UIScrollView *self, SEL _cmd, UIEdgeInsets i) {
    WCGFrzItem *it = WCGFrzItemOf(self);
    if (it) { it.wi = i; it.hasI = YES; it.blk++; return; }
    IMP o = WCGFrzOrig(self, _cmd); if (o) ((void (*)(id, SEL, UIEdgeInsets))o)(self, _cmd, i);
}
static void WCGFrzSetOffset(UIScrollView *self, SEL _cmd, CGPoint p) {
    WCGFrzItem *it = WCGFrzItemOf(self);
    if (it) { it.wo = p; it.hasO = YES; it.blk++; return; }
    IMP o = WCGFrzOrig(self, _cmd); if (o) ((void (*)(id, SEL, CGPoint))o)(self, _cmd, p);
}
static void WCGFrzSetOffsetAnim(UIScrollView *self, SEL _cmd, CGPoint p, BOOL a) {
    WCGFrzItem *it = WCGFrzItemOf(self);
    if (it) { it.wo = p; it.hasO = YES; it.blk++; return; }
    IMP o = WCGFrzOrig(self, _cmd); if (o) ((void (*)(id, SEL, CGPoint, BOOL))o)(self, _cmd, p, a);
}
static BOOL WCGFrzHookOne(Class c, SEL s, IMP rep) {
    for (int i = 0; i < gWCGFrzHookN; i++) {
        if (gWCGFrzHooks[i].s != s) continue;
        if (gWCGFrzHooks[i].c == c) return YES;
        // 0.1-2m：父类已钩、子类没自己覆盖（实现就是我们的）→ 已经管到
        if ([c isSubclassOfClass:gWCGFrzHooks[i].c] && class_getMethodImplementation(c, s) == rep) return YES;
        if ([c isSubclassOfClass:gWCGFrzHooks[i].c] || [gWCGFrzHooks[i].c isSubclassOfClass:c]) return NO;
    }
    if (gWCGFrzHookN >= (int)(sizeof(gWCGFrzHooks) / sizeof(gWCGFrzHooks[0])) || !class_getInstanceMethod(c, s)) return NO;
    IMP o = NULL;
    @try { MSHookMessageEx(c, s, rep, &o); } @catch (__unused NSException *e) { o = NULL; }
    if (!o) return NO;
    gWCGFrzHooks[gWCGFrzHookN++] = (WCGFrzHook){c, s, o};
    return YES;
}
// 要钩的类：真实类，我们 / KVO 换过的 isa 往上取原类；UI / _UI 开头（系统类）不钩
static Class WCGFrzClassFor(UIView *v) {
    Class c = object_getClass(v);
    while (c && (strncmp(class_getName(c), "WCGPin_", 7) == 0 || strncmp(class_getName(c), "NSKVONotifying_", 15) == 0)) c = class_getSuperclass(c);
    if (!c) return Nil;
    const char *n = class_getName(c);
    if (strncmp(n, "UI", 2) == 0 || strncmp(n, "_UI", 3) == 0) return Nil;
    return c;
}
static NSString *WCGFrzAdd(UIView *v, BOOL scroll, int role) {
    if (!v) return @"none";
    Class c = WCGFrzClassFor(v);
    NSString *cn = NSStringFromClass([v class]);
    if (!c) return [@"skip:" stringByAppendingString:cn];
    BOOL ok;
    if (scroll) {
        ok = WCGFrzHookOne(c, @selector(setContentInset:), (IMP)WCGFrzSetInset);
        ok = WCGFrzHookOne(c, @selector(setContentOffset:), (IMP)WCGFrzSetOffset) && ok;
        ok = WCGFrzHookOne(c, @selector(setContentOffset:animated:), (IMP)WCGFrzSetOffsetAnim) && ok;
    } else {
        ok = WCGFrzHookOne(c, @selector(setFrame:), (IMP)WCGFrzSetFrame);
        ok = WCGFrzHookOne(c, @selector(setCenter:), (IMP)WCGFrzSetCenter) && ok;
        ok = WCGFrzHookOne(c, @selector(setBounds:), (IMP)WCGFrzSetBounds) && ok;
        ok = WCGFrzHookOne(c, @selector(setTransform:), (IMP)WCGFrzSetTransform) && ok;
    }
    if (!ok) return [@"nohook:" stringByAppendingString:cn];
    WCGFrzItem *it = [WCGFrzItem new];
    it.v = v; it.isScroll = scroll; it.role = role;
    [gWCGFrzItems addObject:it];
    return [NSString stringWithFormat:@"%@%@", cn, NSStringFromCGRect(scroll ? CGRectMake(0, ((UIScrollView *)v).contentInset.bottom, 0, ((UIScrollView *)v).contentOffset.y) : v.frame)];
}
static UITableView *WCGFrzTableIn(UIView *root) {
    UITableView *best = nil; CGFloat area = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < 6 && q.count; d++) {
        NSMutableArray *nq = [NSMutableArray array];
        for (UIView *x in q) for (UIView *c in x.subviews) {
            if ([c isKindOfClass:[UITableView class]] && !c.hidden) { CGFloat a = c.bounds.size.width * c.bounds.size.height; if (a > area) { area = a; best = (UITableView *)c; } continue; }
            [nq addObject:c];
        }
        q = nq;
    }
    return best;
}
static void WCGFrzRelease(NSString *why) {
    if (!gWCGFrzActive) return;
    gWCGFrzActive = NO;   // 先关：下面的设置走原方法
    gWCGFrzState = 0;
    gWCGFrzGen++;
    gWCGFrzWaitShow = gWCGFrzWaitHide = NO;
    [gWCGFrzTimer invalidate]; gWCGFrzTimer = nil;
    NSArray *items = [gWCGFrzItems copy];
    [gWCGFrzItems removeAllObjects];
    CGFloat dy = 0; int blk = 0; BOOL dyDone = NO;
    int blkR[4] = {0, 0, 0, 0};
    NSString *contS = @"none";
    NSMutableArray *todo = [NSMutableArray array];
    for (WCGFrzItem *it in items) {
        UIView *v = it.v;
        blk += it.blk;
        if (it.role >= 0 && it.role < 4) blkR[it.role] += it.blk;
        if (it.role == 1 && v) contS = [NSString stringWithFormat:@"%@%@", NSStringFromClass([v class]), NSStringFromCGRect(v.frame)];
        if (!v) continue;
        BOOL diff = NO;
        if (it.isScroll) {
            UIScrollView *s = (UIScrollView *)v;
            if (it.hasI && !UIEdgeInsetsEqualToEdgeInsets(it.wi, s.contentInset)) diff = YES;
            if (it.hasO && (fabs(it.wo.x - s.contentOffset.x) > 0.5 || fabs(it.wo.y - s.contentOffset.y) > 0.5)) diff = YES;
        } else {
            if (it.hasC && (fabs(it.wc.x - v.center.x) > 0.5 || fabs(it.wc.y - v.center.y) > 0.5)) diff = YES;
            if (it.hasB && !CGRectEqualToRect(CGRectIntegral(it.wb), CGRectIntegral(v.bounds)) && (fabs(it.wb.size.width - v.bounds.size.width) > 0.5 || fabs(it.wb.size.height - v.bounds.size.height) > 0.5 || fabs(it.wb.origin.y - v.bounds.origin.y) > 0.5)) diff = YES;
            if (it.hasT && !CGAffineTransformEqualToTransform(it.wt, v.transform)) diff = YES;
            if (!dyDone && it.role != 0) { dyDone = YES; CGFloat h = it.hasB ? it.wb.size.height : v.bounds.size.height; dy = ((it.hasC ? it.wc.y : v.center.y) - h / 2.0) - CGRectGetMinY(v.frame); }
        }
        if (diff) [todo addObject:it];
    }
    if (todo.count) {
        void (^apply)(void) = ^{
            for (WCGFrzItem *it in todo) {
                UIView *v = it.v;
                if (!v) continue;
                if (it.isScroll) {
                    UIScrollView *s = (UIScrollView *)v;
                    if (it.hasI) s.contentInset = it.wi;
                    if (it.hasO) s.contentOffset = it.wo;
                } else {
                    if (it.hasT) v.transform = it.wt;
                    if (it.hasB) v.bounds = it.wb;
                    if (it.hasC) v.center = it.wc;
                }
            }
        };
        NSTimeInterval dur = gWCGFrzKbDur > 0.05 ? gWCGFrzKbDur : 0.25;
        [UIView animateWithDuration:dur delay:0 options:((UIViewAnimationOptions)gWCGFrzKbCurve << 16) | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:apply completion:nil];
    }
    // 0.1-2m：表情面板此时已收起，恢复它的 alpha（不带动画）
    NSString *boardS = @"none";
    if (gWCGFrzBoardHeld) {
        UIView *bd = gWCGFrzBoard;
        CGFloat a = gWCGFrzBoardAlpha;
        if (bd) { WCGEmojiNoAnim(^{ bd.alpha = a; }); boardS = @"restored"; } else boardS = @"gone";
        gWCGFrzBoardHeld = NO; gWCGFrzBoard = nil;
    }
    WCGDiagLog([NSString stringWithFormat:@"emoji freeze v2 off reason=%@ cont=%@ blkCont=%d blkMid=%d blkTool=%d blkTable=%d board=%@ dy=%.1f blk=%d anim=%lu t=%.2f", why, contS, blkR[1], blkR[2], blkR[0], blkR[3], boardS, dy, blk, (unsigned long)todo.count, CACurrentMediaTime() - gWCGFrzAt]);
}
@interface WCGFrzObs : NSObject
- (void)kb:(NSNotification *)n;
- (void)tick;
@end
static void WCGFrzDoClose(NSString *why);
@implementation WCGFrzObs
- (void)kb:(NSNotification *)n {
    NSDictionary *u = n.userInfo;
    if (u[UIKeyboardAnimationDurationUserInfoKey]) gWCGFrzKbDur = [u[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    if (u[UIKeyboardAnimationCurveUserInfoKey]) gWCGFrzKbCurve = [u[UIKeyboardAnimationCurveUserInfoKey] integerValue];
    NSString *nm = n.name;
    if (u[UIKeyboardFrameEndUserInfoKey]) {
        CGRect e = [u[UIKeyboardFrameEndUserInfoKey] CGRectValue];
        CGFloat H = UIScreen.mainScreen.bounds.size.height;
        gWCGFrzKbVisible = e.size.height > 1 && CGRectGetMinY(e) < H - 1;
    }
    if ([nm isEqualToString:UIKeyboardDidHideNotification]) gWCGFrzKbVisible = NO;
    if (!gWCGFrzActive || gWCGFrzState != 2) return;
    if (gWCGFrzWaitShow && [nm isEqualToString:UIKeyboardDidShowNotification]) WCGFrzRelease(@"didShow");
    else if (gWCGFrzWaitHide && [nm isEqualToString:UIKeyboardDidHideNotification]) WCGFrzRelease(@"didHide");
}
- (void)tick {
    if (!gWCGFrzActive) { [gWCGFrzTimer invalidate]; gWCGFrzTimer = nil; return; }
    UIViewController *chat = gWCGFrzChat;
    CFTimeInterval now = CACurrentMediaTime();
    BOOL gone = !chat || !chat.isViewLoaded;
    if (!gone && !chat.view.window) {
        UINavigationController *nav = chat.navigationController;
        if (nav && nav.topViewController != gWCGFrzNavTop0) gone = YES;
        if (!chat.presentedViewController && !nav.presentedViewController && !chat.tabBarController.presentedViewController) gone = YES;
    }
    if (gone) { WCGFrzRelease(@"chat gone"); return; }
    { UIView *bd = gWCGFrzBoard; if (gWCGFrzBoardHeld && bd && bd.alpha > 0.001) WCGEmojiNoAnim(^{ bd.alpha = 0; }); }   // 0.1-2m
    if (now - gWCGFrzAt > 1800) { WCGFrzRelease(@"timeout"); return; }
    UIWindow *w = chat.view.window;
    UIViewController *top = w ? WCGEmojiTopVC(w.rootViewController) : nil;
    BOOL atChat = w && (top == chat || top == gWCGFrzTop0);
    if (gWCGFrzState == 0) {
        if (!atChat) gWCGFrzState = 1;
        else if (now - gWCGFrzAt > 3.0) WCGFrzRelease(@"no sheet 3s");
    } else if (gWCGFrzState == 1) {
        if (atChat && !gWCGEmojiQuietPhase) WCGFrzDoClose(@"back");   // 直接弹路；无感流程由 WCGEmojiQuietEnd 收面板后调
    } else if (gWCGFrzState == 2 && now - gWCGFrzCloseAt > 3.0) WCGFrzRelease(@"close 3s");
}
@end
static WCGFrzObs *WCGFrzObsShared(void) {
    static WCGFrzObs *o; static dispatch_once_t once;
    dispatch_once(&once, ^{
        o = [WCGFrzObs new];
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        for (NSString *nm in @[UIKeyboardWillShowNotification, UIKeyboardDidShowNotification, UIKeyboardWillHideNotification, UIKeyboardDidHideNotification, UIKeyboardWillChangeFrameNotification])
            [nc addObserver:o selector:@selector(kb:) name:nm object:nil];
    });
    return o;
}
// 长按开始（点表情按钮 / 弹搜索页之前）调
static void WCGEmojiFrzOn(UIView *btn) {
    if (gWCGFrzActive) WCGFrzRelease(@"restart");
    UIViewController *chat = WCGChatVCOfView(btn);
    UIView *tool = WCGInputToolOfView(btn);
    if (!chat || !chat.isViewLoaded || !chat.view.window || !tool) { WCGDiagLog([NSString stringWithFormat:@"emoji freeze on skip chat=%d tool=%d", chat != nil, tool != nil]); return; }
    WCGFrzObs *obs = WCGFrzObsShared();
    // 0.1-2m：MMInputToolView 是铺满屏的容器，升降的是它里面的 InputToolContainerView → 往下找（≤ 6 层）
    UIView *cont = nil;
    NSString *contVia = @"none";
    {
        NSMutableArray *q = [NSMutableArray arrayWithObject:tool];
        for (int d = 0; d < 6 && q.count && !cont; d++) {
            NSMutableArray *nq = [NSMutableArray array];
            for (UIView *x in q) for (UIView *c in x.subviews) {
                if (!cont && WCGClassNameHas([c class], @"InputToolContainer", 0)) cont = c;
                [nq addObject:c];
            }
            q = nq;
        }
        if (cont) contVia = @"desc";
    }
    UITextView *tv = WCGFindInputTextView(chat);
    if (!cont) {   // 兜底：从输入框 / 表情按钮往上，tool 的直接子视图
        for (UIView *start in @[tv ?: btn, btn]) {
            for (UIView *x = start; x && x.superview; x = x.superview) if (x.superview == tool) { cont = x; break; }
            if (cont) { contVia = start == btn ? @"btn" : @"tv"; break; }
        }
    }
    if (!cont) { int lv = 0; for (UIView *x = tool.superview; x && lv < 6; x = x.superview, lv++) if (WCGClassNameHas([x class], @"InputToolContainer", 0)) { cont = x; contVia = @"anc"; break; } }   // 0.1-2l 的老路
    // 中间层：表情按钮 / 输入框到容器之间（不含两端，≤ 4 层，不铺满屏的）
    NSMutableArray<UIView *> *mids = [NSMutableArray array];
    if (cont) for (UIView *start in @[btn, tv ?: btn]) {
        int n = 0;
        for (UIView *x = start.superview; x && x != cont && n < 4; x = x.superview, n++) {
            if (x == tool || ![x isDescendantOfView:cont]) break;
            if (x.bounds.size.height >= UIScreen.mainScreen.bounds.size.height - 1) continue;
            if (![mids containsObject:x]) [mids addObject:x];
        }
    }
    if (!gWCGFrzItems) gWCGFrzItems = [NSMutableArray array];
    [gWCGFrzItems removeAllObjects];
    gWCGFrzKbWasUp = tv.isFirstResponder;
    gWCGFrzChat = chat;
    gWCGFrzTop0 = WCGEmojiTopVC(chat.view.window.rootViewController);
    gWCGFrzNavTop0 = chat.navigationController.topViewController;
    gWCGFrzAt = CACurrentMediaTime();
    gWCGFrzState = 0;
    gWCGFrzWaitShow = gWCGFrzWaitHide = NO;
    gWCGFrzBoardHeld = NO; gWCGFrzBoard = nil;
    NSString *cs = cont ? WCGFrzAdd(cont, NO, 1) : @"none";   // 容器放第一个（放开时 dy 按它算）
    NSMutableString *ms = [NSMutableString string];
    for (UIView *m in mids) [ms appendFormat:@"%@%@", ms.length ? @"," : @"", WCGFrzAdd(m, NO, 2)];
    NSString *ts = WCGFrzAdd(tool, NO, 0);
    UITableView *tb = WCGFrzTableIn(chat.view);
    NSString *bs = tb ? WCGFrzAdd(tb, YES, 3) : @"none";
    UIView *bar = cont ?: tool;
    NSString *barS = bar.window ? NSStringFromCGRect([bar convertRect:bar.bounds toView:nil]) : @"-";
    gWCGFrzActive = gWCGFrzItems.count > 0;
    if (gWCGFrzActive) {
        gWCGFrzGen++;
        [gWCGFrzTimer invalidate];
        gWCGFrzTimer = [NSTimer scheduledTimerWithTimeInterval:0.1 target:obs selector:@selector(tick) userInfo:nil repeats:YES];
    }
    WCGDiagLog([NSString stringWithFormat:@"emoji freeze v2 on kb=%d kbVis=%d bar=%@ cont=%@ via=%@ mids=%@ tool=%@ table=%@ super=%@ on=%d", gWCGFrzKbWasUp, gWCGFrzKbVisible, barS, cs, contVia, ms.length ? ms : @"-", ts, bs,
        bar.superview ? NSStringFromClass([bar.superview class]) : @"-", gWCGFrzActive]);
}
static void WCGFrzDoClose(NSString *why) {
    if (!gWCGFrzActive || gWCGFrzState == 2) return;
    gWCGFrzState = 2;
    gWCGFrzCloseAt = CACurrentMediaTime();
    UIViewController *chat = gWCGFrzChat;
    UITextView *tv = chat ? WCGFindInputTextView(chat) : nil;
    unsigned gen = gWCGFrzGen;
    NSString *act = @"-";
    CFTimeInterval wait = 0.35;
    if (gWCGFrzKbWasUp) {
        if (tv && !tv.isFirstResponder) { act = [tv becomeFirstResponder] ? @"become" : @"become-fail"; }
        gWCGFrzWaitShow = YES;
    } else {
        if (tv.isFirstResponder) { [tv resignFirstResponder]; act = @"resign"; }
        if (gWCGFrzKbVisible) gWCGFrzWaitHide = YES; else wait = 0.05;
    }
    WCGDiagLog([NSString stringWithFormat:@"emoji freeze close why=%@ kb=%d act=%@ kbVis=%d wait=%.2f", why, gWCGFrzKbWasUp, act, gWCGFrzKbVisible, wait]);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen == gWCGFrzGen && gWCGFrzActive && gWCGFrzState == 2) WCGFrzRelease(wait < 0.1 ? @"kb already down" : @"timeout 0.35");
    });
}
// 无感流程结束时调（收面板之后）：没在冻 / 已经在关就不管
static void WCGEmojiFrzClose(NSString *why) {
    if (!gWCGFrzActive) return;
    if ([why isEqualToString:@"back to chat"]) WCGFrzDoClose(why);
    else if (gWCGFrzState == 1) WCGFrzDoClose(why);
    else if (gWCGFrzState == 0) WCGFrzRelease(why);   // 搜索页没出来（找不到按钮 / 超时）：直接放开（面板留着 → 动画到微信想要的位置）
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
BOOL WCGEmojiQuietCoverIs(UIView *v) { return v && v == gWCGEmojiQuietCover; }   // 0.1-2k：输入栏诊断 / 点按转发认我们的无感截图
static void WCGEmojiQuietStopLink(void) { [gWCGEmojiQuietLink invalidate]; gWCGEmojiQuietLink = nil; }
static void WCGEmojiQuietStopTimer(void) { [gWCGEmojiQuietTimer invalidate]; gWCGEmojiQuietTimer = nil; }
// 收回到长按前的状态（在截图下面、不带动画）
static NSString *WCGEmojiQuietCollapse(void) {
    UIView *p = gWCGEmojiQuietPanel;
    UIViewController *chat = gWCGEmojiQuietChat;
    UIView *btn = gWCGEmojiQuietBtn;
    UIView *tool = WCGInputToolOfView(btn);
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
    if (p && gWCGFrzActive) {   // 0.1-2m：还冻着 → 面板保持 alpha 0，交给 WCGFrzRelease 放开后恢复
        if (!gWCGFrzBoardHeld) { gWCGFrzBoard = p; gWCGFrzBoardAlpha = gWCGEmojiQuietPanelAlpha; gWCGFrzBoardHeld = YES; }
        if (p.alpha > 0.001) WCGEmojiNoAnim(^{ p.alpha = 0; });
    } else if (p && p.alpha < gWCGEmojiQuietPanelAlpha) { CGFloat a = gWCGEmojiQuietPanelAlpha; WCGEmojiNoAnim(^{ p.alpha = a; }); }
    UIView *cov = gWCGEmojiQuietCover;
    gWCGEmojiQuietCover = nil;
    gWCGEmojiQuietPanel = nil;
    gWCGEmojiQuietPhase = 0;
    WCGDiagLog([NSString stringWithFormat:@"emoji quiet end why=%@ collapse=%@ t=%.2f", why, how ?: @"-", CACurrentMediaTime() - gWCGEmojiQuietAt]);
    @try { WCGEmojiFrzClose(why); } @catch (__unused NSException *e) { WCGFrzRelease(@"close EXC"); }   // 0.1-2l：收完面板再放开输入栏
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
static CGFloat gWCGEmojiSheetFromY = -1;   // 0.1-2k 第 5 项：长按那一刻输入栏顶边（窗口 y），搜索页从这里升起
static void WCGEmojiQuietOpen(UIView *btn) {
    if (gWCGEmojiQuietPhase) WCGEmojiQuietEnd(@"restart", NO);
    @try { UIView *tl = WCGInputToolOfView(btn) ?: btn; gWCGEmojiSheetFromY = tl.window ? CGRectGetMinY([tl convertRect:tl.bounds toView:nil]) : -1; } @catch (__unused NSException *e) { gWCGEmojiSheetFromY = -1; }
    UIViewController *chat = WCGChatVCOfView(btn);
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
    NSMutableString *dump = attempt >= 8 ? [NSMutableString string] : nil;   // 0.1-1：每 0.1 秒试一次，最多 8 次（原来 0.25 秒 × 4）
    NSString *via = nil;
    UIView *btn = panel ? WCGEmojiSearchBtnIn(panel, &via, dump) : nil;
    if (btn) {
        BOOL ok = WCGEmojiTap(btn);
        WCGDiagLog([NSString stringWithFormat:@"emoji search tap via=%@ cls=%@ label=%@ ok=%d attempt=%d", via, NSStringFromClass([btn class]), btn.accessibilityLabel ?: @"", ok, attempt]);
        if (!ok) WCGShowToast(@"表情搜索按钮点不动，回传「功能诊断」给我");
        if (gWCGEmojiQuietPhase == 1) { if (ok) WCGEmojiQuietWatchStart(); else WCGEmojiQuietEnd(@"tap failed", NO); }   // 0.1-0
        return;
    }
    if (attempt < 8) {
        __weak UIWindow *ww = win;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGEmojiTrySearch(ww, attempt + 1); });
        return;
    }
    WCGDiagLog([NSString stringWithFormat:@"emoji search not found panel=%@ cands=%@", panel ? NSStringFromClass([panel class]) : @"none", dump.length ? dump : @"-"]);
    WCGEmojiQuietEnd(@"search btn not found", NO);   // 0.1-0：找不到就把面板露出来（和 0.0-9 一样）
    WCGShowToast(@"没找到表情搜索，回传「功能诊断」给我");
}

// ================= 0.1-2k 第 5 项：表情搜索页自己做进出动画 =================
// 录屏 19-11-59：长按表情后搜索页（MMUINavigationController → MMPageSheetContainerViewController，style 4 自定义弹出，诊断 `emoji learn present` 证实）
// 暗层一下子全黑、页面约 0.3 秒弹上来；关的时候一帧就没了。现在只在我们的长按无感流程里（gWCGEmojiQuietPhase == 1、弹出者是聊天页 / 它的导航、
// 弹的是导航控制器且根类名含 PageSheet、带动画）接管：UIKitHooks 的 present 钩子改成不带动画弹（弹之前 vc.view.alpha = 0，免得闪一帧），
// 弹完（completion）拆部件：从导航视图往下，铺满窗口的视图里半透明底色 = 暗层（底色从透明渐变回原色），铺满且没子视图的半透明视图 / 毛玻璃 = 暗层（alpha 0→原值），
// 没铺满的 = 页面本体；转场容器里和它并列的铺满半透明视图也算暗层。暗层 0.25 秒淡入；页面从长按时输入栏顶边（gWCGEmojiSheetFromY，拿不到 = 屏幕底）
// 弹簧升起（0.5 秒、阻尼 0.86，和键盘同节奏）+ 0.2 秒淡入。拆不出页面 = 整个导航视图一起升起淡入。键盘是微信自己弹的，不碰。
// 关：dismiss 钩子里（带动画、关的就是这张）先收键盘，页面往下回到输入栏位置 + 淡出、暗层淡出（0.25 秒），完了再不带动画 dismiss（原 completion 照调），
// 之后把我们改过的 transform / alpha / 底色换回。普通点表情面板里的搜索（不是长按流程）完全不碰。诊断 `emoji sheet anim in dims= sheets= dy=`、`emoji sheet anim out`、
// 一次性 `emoji sheet tree …`（导航视图往下 4 层）。
static __weak UIViewController *gWCGEmojiSheetVC = nil;
static BOOL gWCGEmojiSheetOut = NO;
BOOL WCGEmojiSheetWantsOwnAnim(UIViewController *presenter, UIViewController *vc, BOOL animated) {
    if (!animated || gWCGEmojiQuietPhase != 1 || ![vc isKindOfClass:[UINavigationController class]]) return NO;
    UIViewController *chat = gWCGEmojiQuietChat;
    if (!chat || !(presenter == chat || presenter == chat.navigationController || presenter == chat.tabBarController)) return NO;
    UIViewController *root = [(UINavigationController *)vc viewControllers].firstObject;
    return root && WCGClassNameHas([root class], @"PageSheet", 0);
}
static BOOL WCGEmojiFull(UIView *v, CGRect wb) {
    if (!v.window) return NO;
    CGRect r = [v convertRect:v.bounds toView:nil];
    return r.size.width >= wb.size.width * 0.95 && r.size.height >= wb.size.height * 0.9;
}
static BOOL WCGEmojiTranslucent(UIColor *c) {
    if (!c) return NO;
    CGFloat a = CGColorGetAlpha(c.CGColor);
    return a > 0.02 && a < 0.98;
}
static void WCGEmojiSheetParts(UIView *v, CGRect wb, int depth, NSMutableArray *dims, NSMutableArray *sheets) {
    if (WCGEmojiTranslucent(v.backgroundColor)) [dims addObject:@[v, @"bg"]];
    for (UIView *c in v.subviews) {
        if (c.hidden || c.alpha < 0.01) continue;
        if (WCGEmojiFull(c, wb)) {
            BOOL leafDim = (!c.subviews.count && WCGEmojiTranslucent(c.backgroundColor)) || [c isKindOfClass:[UIVisualEffectView class]];
            if (leafDim) [dims addObject:@[c, @"alpha"]];
            else if (depth < 6) WCGEmojiSheetParts(c, wb, depth + 1, dims, sheets);
            continue;
        }
        [sheets addObject:c];
    }
}
static void WCGEmojiSheetTree(UIView *v, int d, NSMutableString *o) {
    if (d > 4 || o.length > 1500) return;
    [o appendFormat:@" %d:%@%@a=%.2f bg=%.2f", d, NSStringFromClass([v class]), NSStringFromCGRect(v.frame), v.alpha, v.backgroundColor ? CGColorGetAlpha(v.backgroundColor.CGColor) : 0];
    for (UIView *c in v.subviews) WCGEmojiSheetTree(c, d + 1, o);
}
static void WCGEmojiSheetCollect(UIViewController *vc, NSMutableArray *dims, NSMutableArray *sheets) {
    UIView *root = vc.view;
    CGRect wb = root.window.bounds;
    WCGEmojiSheetParts(root, wb, 0, dims, sheets);
    for (UIView *sib in root.superview.subviews) {
        if (sib == root || sib.hidden || ![sib isKindOfClass:[UIView class]]) continue;
        if (WCGEmojiFull(sib, wb) && (WCGEmojiTranslucent(sib.backgroundColor) || [sib isKindOfClass:[UIVisualEffectView class]] || sib.alpha < 0.98)) [dims addObject:@[sib, @"alpha"]];
    }
    if (!sheets.count) [sheets addObject:root];
}
static CGFloat WCGEmojiSheetDY(NSArray *sheets) {
    CGFloat top = CGFLOAT_MAX, H = 0;
    for (UIView *v in sheets) { CGRect r = [v convertRect:v.bounds toView:nil]; top = MIN(top, r.origin.y); H = v.window.bounds.size.height; }
    if (top == CGFLOAT_MAX) return 0;
    CGFloat dy = gWCGEmojiSheetFromY > 0 ? gWCGEmojiSheetFromY - top : 0;
    if (dy < 40) dy = MAX(40, H - top);
    return dy;
}
void WCGEmojiSheetPrepare(UIViewController *vc) {
    gWCGEmojiSheetVC = vc;
    gWCGEmojiSheetOut = NO;
    vc.view.alpha = 0;   // 不带动画弹出那一帧先不露
}
void WCGEmojiSheetAnimIn(UIViewController *vc) {
    if (!vc.view.window) { vc.view.alpha = 1; return; }
    NSMutableArray *dims = [NSMutableArray array], *sheets = [NSMutableArray array];
    WCGEmojiSheetCollect(vc, dims, sheets);
    static BOOL treeLogged = NO;
    if (!treeLogged) { treeLogged = YES; NSMutableString *o = [NSMutableString string]; WCGEmojiSheetTree(vc.view, 0, o); WCGDiagLog([@"emoji sheet tree" stringByAppendingString:o]); }
    CGFloat dy = WCGEmojiSheetDY(sheets);
    NSMutableArray *dimEnd = [NSMutableArray array];
    [UIView performWithoutAnimation:^{
        for (NSArray *d in dims) {
            UIView *v = d[0];
            if ([d[1] isEqualToString:@"bg"]) { [dimEnd addObject:v.backgroundColor ?: [UIColor clearColor]]; v.backgroundColor = [v.backgroundColor colorWithAlphaComponent:0]; }
            else { [dimEnd addObject:@(v.alpha)]; v.alpha = 0; }
        }
        for (UIView *v in sheets) { v.transform = CGAffineTransformMakeTranslation(0, dy); if (v != vc.view) v.alpha = 0; }
        vc.view.alpha = 1;
        if ([sheets containsObject:vc.view]) vc.view.alpha = 0;
    }];
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        for (NSUInteger i = 0; i < dims.count; i++) {
            UIView *v = dims[i][0];
            if ([dims[i][1] isEqualToString:@"bg"]) v.backgroundColor = dimEnd[i]; else v.alpha = [dimEnd[i] doubleValue];
        }
    } completion:nil];
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{ for (UIView *v in sheets) v.alpha = 1; } completion:nil];
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        for (UIView *v in sheets) v.transform = CGAffineTransformIdentity;
    } completion:nil];
    NSMutableArray *dn = [NSMutableArray array], *sn = [NSMutableArray array];
    for (NSArray *d in dims) [dn addObject:[NSString stringWithFormat:@"%@:%@", NSStringFromClass([d[0] class]), d[1]]];
    for (UIView *v in sheets) [sn addObject:[NSString stringWithFormat:@"%@%@", NSStringFromClass([v class]), NSStringFromCGRect(v.frame)]];
    WCGDiagLog([NSString stringWithFormat:@"emoji sheet anim in dims=%@ sheets=%@ dy=%.0f fromY=%.0f", dn.count ? [dn componentsJoinedByString:@","] : @"-", [sn componentsJoinedByString:@","], dy, gWCGEmojiSheetFromY]);
}
// dismiss 钩子调：是我们接管的那张、带动画 → 自己收，收完调 fin（里面不带动画 dismiss）；返回 YES = 接管了
BOOL WCGEmojiSheetAnimOut(UIViewController *caller, BOOL animated, void (^fin)(void (^restore)(void))) {
    UIViewController *sv = gWCGEmojiSheetVC;
    if (!sv || !animated || gWCGEmojiSheetOut || !sv.view.window || sv.presentedViewController || sv.isBeingDismissed) return NO;
    BOOL tgt = caller == sv || caller.presentedViewController == sv || (caller.navigationController == sv && !caller.presentedViewController);
    if (!tgt) return NO;
    gWCGEmojiSheetOut = YES;
    [sv.view endEditing:YES];
    NSMutableArray *dims = [NSMutableArray array], *sheets = [NSMutableArray array];
    WCGEmojiSheetCollect(sv, dims, sheets);
    CGFloat dy = WCGEmojiSheetDY(sheets);
    NSMutableArray *orig = [NSMutableArray array];
    for (NSArray *d in dims) [orig addObject:[d[1] isEqualToString:@"bg"] ? (((UIView *)d[0]).backgroundColor ?: [UIColor clearColor]) : @(((UIView *)d[0]).alpha)];
    NSMutableArray *sAlpha = [NSMutableArray array];
    for (UIView *v in sheets) [sAlpha addObject:@(v.alpha)];
    void (^restore)(void) = ^{
        for (NSUInteger i = 0; i < dims.count; i++) { UIView *v = dims[i][0]; if ([dims[i][1] isEqualToString:@"bg"]) v.backgroundColor = orig[i]; else v.alpha = [orig[i] doubleValue]; }
        for (NSUInteger i = 0; i < sheets.count; i++) { UIView *v = sheets[i]; v.transform = CGAffineTransformIdentity; v.alpha = [sAlpha[i] doubleValue]; }
        gWCGEmojiSheetOut = NO;
    };
    WCGDiagLog([NSString stringWithFormat:@"emoji sheet anim out dims=%lu sheets=%lu dy=%.0f caller=%@", (unsigned long)dims.count, (unsigned long)sheets.count, dy, NSStringFromClass([caller class])]);
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
        for (NSUInteger i = 0; i < dims.count; i++) { UIView *v = dims[i][0]; if ([dims[i][1] isEqualToString:@"bg"]) v.backgroundColor = [v.backgroundColor colorWithAlphaComponent:0]; else v.alpha = 0; }
        for (UIView *v in sheets) { v.transform = CGAffineTransformMakeTranslation(0, dy); v.alpha = 0; }
    } completion:^(__unused BOOL f) {
        gWCGEmojiSheetVC = nil;
        fin(restore);
    }];
    return YES;
}

// ================= 0.1-1：学表情搜索页怎么弹出来，能直接弹就不开面板 =================
// 0.1-0 设备诊断：表情搜索页是 MMPageSheetContainerViewController → MMUINavigationController → 根控制器，长按到出现 0.45–0.65 秒。
// 学（只在我们的无感打开期间，UIViewController presentViewController: 钩子调 WCGEmojiPresentSeen）：记弹出者、容器、导航、根控制器类名，
// 根控制器 / 容器的 init 开头方法（名字 + 签名），根控制器上不为空的对象实例变量里「来自聊天页现场」的那些（聊天页、输入栏、表情面板、
// 面板的 delegate、聊天对象用户名、弹出者），表情面板（EmoticonBoardView）的 delegate 类和它名字含 search 的方法（只记名字）。
// 记进 kWCGKeyEmojiDirectLearn。诊断 `emoji learn present / root / ctx / board`。
// 直接弹（WCGEmojiDirectTry）：只有每一块都对得上才用：根类在、它自己没有 initWith… 方法（有就说明微信用带参数的 init 建它，我们不知道参数，不猜）、
// 记下的现场变量都能在这次的聊天页里找回来（面板本身找不回来 = 不行）、导航类是 UINavigationController 子类；容器类有已知的单参数 init 才用容器
// （名字猜的：initWithContentViewController: / initWithRootViewController: / initWithViewController:，核对 1 个对象参数、返回对象），否则导航直接 pageSheet。
// 弹出后把输入框里的字（去首尾空白、1–30 字）填进搜索页的搜索框。任何一块不行 → 记 `emoji direct skip why=` 走原来的无感面板路。
static NSString *WCGEmojiCtxKind(id o, UIViewController *chat, UIView *tool, UIView *board, id boardDg, UIViewController *presenter, NSString *chatUsr) {
    if (!o) return nil;
    if (o == chat) return @"chat";
    if (tool && o == tool) return @"tool";
    if (board && o == board) return @"board";
    if (boardDg && o == boardDg) return @"boardDelegate";
    if (presenter && o == presenter) return @"presenter";
    if (chat.navigationController && o == chat.navigationController) return @"nav";
    if ([o isKindOfClass:[NSString class]] && chatUsr.length && [o isEqualToString:chatUsr]) return @"chatUsr";
    return nil;
}
static NSString *WCGEmojiChatUsr(UIViewController *chat) {
    for (NSString *k in @[@"m_nsUsrName", @"chatUsrName", @"m_nsChatUsrName"]) {   // 聊天页 / 它的联系人上的用户名（名字猜的，核对后读）
        @try {
            if ([chat respondsToSelector:NSSelectorFromString(k)]) { id v = [chat valueForKey:k]; if ([v isKindOfClass:[NSString class]] && [v length]) return v; }
        } @catch (__unused NSException *e) {}
    }
    @try {
        for (NSString *ck in @[@"m_contact", @"contact"]) {
            if (![chat respondsToSelector:NSSelectorFromString(ck)]) continue;
            id c = [chat valueForKey:ck];
            if ([c respondsToSelector:NSSelectorFromString(@"m_nsUsrName")]) { id v = [c valueForKey:@"m_nsUsrName"]; if ([v isKindOfClass:[NSString class]] && [v length]) return v; }
        }
    } @catch (__unused NSException *e) {}
    return nil;
}
static NSArray<NSString *> *WCGEmojiInitNames(Class c) {
    NSMutableArray *a = [NSMutableArray array];
    unsigned int n = 0;
    Method *ms = c ? class_copyMethodList(c, &n) : NULL;
    for (unsigned int i = 0; i < n && a.count < 12; i++) {
        NSString *sn = NSStringFromSelector(method_getName(ms[i]));
        if ([sn hasPrefix:@"init"]) [a addObject:[NSString stringWithFormat:@"%@%s", sn, method_getTypeEncoding(ms[i]) ?: ""]];
    }
    if (ms) free(ms);
    return a;
}
static NSString *WCGEmojiShortVal(id v) {
    if ([v isKindOfClass:[NSString class]]) return [(NSString *)v length] > 30 ? [[(NSString *)v substringToIndex:30] stringByAppendingString:@"…"] : v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    return NSStringFromClass([v class]);
}
// 根控制器的对象实例变量（类链到 UIViewController 为止）：全部记诊断（名字=类），现场的记进学习表
static void WCGEmojiIvarScan(id obj, Class stop, NSMutableString *dump, NSMutableDictionary *ctx, NSMutableDictionary *consts, UIViewController *chat, UIView *tool, UIView *board, id boardDg, UIViewController *presenter, NSString *chatUsr) {
    for (Class k = [obj class]; k && k != stop && k != [NSObject class]; k = class_getSuperclass(k)) {
        unsigned int n = 0;
        Ivar *iv = class_copyIvarList(k, &n);
        for (unsigned int i = 0; i < n; i++) {
            const char *ty = ivar_getTypeEncoding(iv[i]);
            if (!ty || ty[0] != '@') continue;
            id v = nil;
            @try { v = object_getIvar(obj, iv[i]); } @catch (__unused NSException *e) { v = nil; }
            if (!v) continue;
            NSString *name = [NSString stringWithUTF8String:ivar_getName(iv[i])];
            NSString *kind = WCGEmojiCtxKind(v, chat, tool, board, boardDg, presenter, chatUsr);
            if (kind) ctx[name] = kind;
            else if (consts && ([v isKindOfClass:[NSNumber class]] || ([v isKindOfClass:[NSString class]] && [(NSString *)v length] <= 64))) consts[name] = v;   // 常量（数字 / 短字符串）：直接弹时照设
            if (dump.length < 1800) [dump appendFormat:@" %@=%@%@", name, WCGEmojiShortVal(v), kind ? [NSString stringWithFormat:@"[%@]", kind] : @""];
        }
        free(iv);
    }
}
static NSMutableSet *gWCGEmojiLearnLogged = nil;
// UIViewController presentViewController:animated:completion: 钩子调（UIKitHooks.xm，%orig 之后）
void WCGEmojiPresentSeen(UIViewController *presenter, UIViewController *vc) {
    if (gWCGEmojiQuietPhase != 1 || !vc) return;
    @try {
        UIViewController *chat = gWCGEmojiQuietChat;
        UIView *board = gWCGEmojiQuietPanel;
        UIView *tool = WCGInputToolOfView(gWCGEmojiQuietBtn);
        id boardDg = nil;
        @try { if ([board respondsToSelector:@selector(delegate)]) boardDg = [board valueForKey:@"delegate"]; } @catch (__unused NSException *e) { boardDg = nil; }
        NSString *chatUsr = WCGEmojiChatUsr(chat);
        UINavigationController *nav = [vc isKindOfClass:[UINavigationController class]] ? (UINavigationController *)vc : nil;
        UIViewController *container = nav ? nil : vc;
        if (!nav) for (UIViewController *ch in vc.childViewControllers) if ([ch isKindOfClass:[UINavigationController class]]) { nav = (UINavigationController *)ch; break; }
        UIViewController *root = nav.viewControllers.firstObject ?: (container ? container.childViewControllers.firstObject : nil);
        if (!root) root = vc;
        NSMutableDictionary *ctx = [NSMutableDictionary dictionary], *consts = [NSMutableDictionary dictionary];
        NSMutableString *rootDump = [NSMutableString string];
        WCGEmojiIvarScan(root, [UIViewController class], rootDump, ctx, consts, chat, tool, board, boardDg, presenter, chatUsr);
        NSMutableString *contDump = [NSMutableString string];
        if (container) { NSMutableDictionary *cctx = [NSMutableDictionary dictionary]; WCGEmojiIvarScan(container, [UIViewController class], contDump, cctx, nil, chat, tool, board, boardDg, presenter, chatUsr); }
        NSString *presKind = presenter == chat ? @"chat" : (presenter == chat.navigationController ? @"nav" : NSStringFromClass([presenter class]));
        NSMutableDictionary *learn = [@{@"root": NSStringFromClass([root class]), @"nav": nav ? NSStringFromClass([nav class]) : @"", @"container": container ? NSStringFromClass([container class]) : @"",
            @"presenter": presKind, @"style": @(vc.modalPresentationStyle), @"ctx": ctx, @"consts": consts, @"rootInits": WCGEmojiInitNames([root class])} mutableCopy];
        if (boardDg) learn[@"boardDelegate"] = NSStringFromClass([boardDg class]);
        if (![[[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyEmojiDirectLearn] isEqual:learn]) WCGSetPref(kWCGKeyEmojiDirectLearn, learn);
        if (!gWCGEmojiLearnLogged) gWCGEmojiLearnLogged = [NSMutableSet set];
        NSString *lk = NSStringFromClass([root class]);
        if ([gWCGEmojiLearnLogged containsObject:lk] && !WCGDiagVerbose()) return;
        [gWCGEmojiLearnLogged addObject:lk];
        NSMutableArray *sup = [NSMutableArray array];
        for (Class c = class_getSuperclass([root class]); c && sup.count < 4; c = class_getSuperclass(c)) [sup addObject:NSStringFromClass(c)];
        WCGDiagLog([NSString stringWithFormat:@"emoji learn present presenter=%@(%@) vc=%@ style=%ld container=%@ nav=%@ root=%@ super=%@ chatUsr=%@", NSStringFromClass([presenter class]), presKind,
            NSStringFromClass([vc class]), (long)vc.modalPresentationStyle, container ? NSStringFromClass([container class]) : @"-", nav ? NSStringFromClass([nav class]) : @"-",
            NSStringFromClass([root class]), [sup componentsJoinedByString:@"<"], chatUsr ? @"yes" : @"no"]);
        WCGDiagLog([NSString stringWithFormat:@"emoji learn root inits=%@ containerInits=%@", [WCGEmojiInitNames([root class]) componentsJoinedByString:@" "] ?: @"-",
            container ? [WCGEmojiInitNames([container class]) componentsJoinedByString:@" "] : @"-"]);
        WCGDiagLog([NSString stringWithFormat:@"emoji learn ctx=%@ rootIvars:%@", ctx.count ? ctx : @"{}", rootDump.length ? rootDump : @" -"]);
        if (contDump.length) WCGDiagLog([NSString stringWithFormat:@"emoji learn container ivars:%@", contDump]);
        // 表情面板的 delegate：类 + 名字含 search 的方法（只记名字，类链到 NSObject，最多 30 个）
        NSMutableArray *sm = [NSMutableArray array];
        for (Class c = [boardDg class]; c && c != [NSObject class] && c != [UIViewController class] && c != [UIView class] && sm.count < 30; c = class_getSuperclass(c)) {
            unsigned int n = 0;
            Method *ms = class_copyMethodList(c, &n);
            for (unsigned int i = 0; i < n && sm.count < 30; i++) {
                NSString *sn = NSStringFromSelector(method_getName(ms[i]));
                if ([sn rangeOfString:@"search" options:NSCaseInsensitiveSearch].location != NSNotFound) [sm addObject:sn];
            }
            free(ms);
        }
        WCGDiagLog([NSString stringWithFormat:@"emoji learn board=%@ delegate=%@ searchMethods=%@", board ? NSStringFromClass([board class]) : @"-", boardDg ? NSStringFromClass([boardDg class]) : @"-",
            sm.count ? [sm componentsJoinedByString:@","] : @"-"]);
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"emoji learn EXC %@", e.reason]); }
}
// 搜索页里的搜索框填字
static void WCGEmojiPrefill(UIViewController *root, NSString *text, int attempt) {
    if (!text.length || !root.isViewLoaded) return;
    UIView *field = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root.view];
    NSUInteger i = 0;
    while (i < q.count && i < 600 && !field) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UISearchBar class]] || [x isKindOfClass:[UITextField class]]) { field = x; break; }
        [q addObjectsFromArray:x.subviews];
    }
    if (!field) {
        if (attempt < 3) { __weak UIViewController *wr = root; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGEmojiPrefill(wr, text, attempt + 1); }); }
        else WCGDiagLog(@"emoji direct prefill: no field");
        return;
    }
    @try {
        if ([field isKindOfClass:[UISearchBar class]]) {
            UISearchBar *sb = (UISearchBar *)field;
            sb.text = text;
            if ([sb.delegate respondsToSelector:@selector(searchBar:textDidChange:)]) [sb.delegate searchBar:sb textDidChange:text];
        } else {
            UITextField *tf = (UITextField *)field;
            tf.text = text;
            [tf sendActionsForControlEvents:UIControlEventEditingChanged];
            [[NSNotificationCenter defaultCenter] postNotificationName:UITextFieldTextDidChangeNotification object:tf];
        }
        WCGDiagLog([NSString stringWithFormat:@"emoji direct prefill field=%@ len=%lu", NSStringFromClass([field class]), (unsigned long)text.length]);
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"emoji direct prefill EXC %@", e.reason]); }
}
// 现场变量找回来
static id WCGEmojiCtxResolve(NSString *kind, UIViewController *chat, UIView *tool, Class boardDgCls) {
    if ([kind isEqualToString:@"chat"]) return chat;
    if ([kind isEqualToString:@"tool"]) return tool;
    if ([kind isEqualToString:@"nav"]) return chat.navigationController;
    if ([kind isEqualToString:@"presenter"]) return nil;   // 弹出者是谁按 learn[presenter] 定，这里不设
    if ([kind isEqualToString:@"chatUsr"]) return WCGEmojiChatUsr(chat);
    if ([kind isEqualToString:@"boardDelegate"] && boardDgCls) {
        if ([chat isKindOfClass:boardDgCls]) return chat;
        if ([tool isKindOfClass:boardDgCls]) return tool;
        for (id owner in @[chat ?: [NSNull null], tool ?: [NSNull null]]) {
            if (owner == [NSNull null]) continue;
            for (Class k = [owner class]; k && k != [UIViewController class] && k != [UIView class]; k = class_getSuperclass(k)) {
                unsigned int n = 0;
                Ivar *iv = class_copyIvarList(k, &n);
                id hit = nil;
                for (unsigned int i = 0; i < n && !hit; i++) {
                    const char *ty = ivar_getTypeEncoding(iv[i]);
                    if (!ty || ty[0] != '@') continue;
                    id v = nil;
                    @try { v = object_getIvar(owner, iv[i]); } @catch (__unused NSException *e) { v = nil; }
                    if ([v isKindOfClass:boardDgCls]) hit = v;
                }
                free(iv);
                if (hit) return hit;
            }
        }
    }
    return nil;   // board 等：这次没有（没开面板）
}
// 长按时先试：成功返回 YES（不再开面板）
static BOOL WCGEmojiDirectTry(UIView *btn) {
    NSDictionary *L = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kWCGKeyEmojiDirectLearn];
    NSString *why = nil;
    UIViewController *chat = WCGChatVCOfView(btn);
    UIView *tool = WCGInputToolOfView(btn);
    Class rc = NSClassFromString(L[@"root"] ?: @"");
    Class nc = NSClassFromString(L[@"nav"] ?: @"");
    Class cc = [L[@"container"] length] ? NSClassFromString(L[@"container"]) : Nil;
    Class dgc = [L[@"boardDelegate"] length] ? NSClassFromString(L[@"boardDelegate"]) : Nil;
    NSDictionary *ctx = [L[@"ctx"] isKindOfClass:[NSDictionary class]] ? L[@"ctx"] : @{};
    if (!L) why = @"not learned yet";
    else if (!chat || !chat.view.window) why = @"no chat";
    else if (!rc || ![rc isSubclassOfClass:[UIViewController class]]) why = @"root class missing";
    else if (!nc || ![nc isSubclassOfClass:[UINavigationController class]]) why = @"nav class missing";
    if (!why) {
        for (NSString *s in WCGEmojiInitNames(rc)) if ([s hasPrefix:@"initWith"]) { why = [NSString stringWithFormat:@"root has %@ (unknown args)", [s componentsSeparatedByString:@"@"].firstObject ?: s]; break; }
    }
    NSMutableDictionary *vals = [NSMutableDictionary dictionary];
    if (!why) for (NSString *iv in ctx) {
        NSString *kind = ctx[iv];
        if ([kind isEqualToString:@"presenter"]) continue;
        id v = WCGEmojiCtxResolve(kind, chat, tool, dgc);
        if (!v) { why = [NSString stringWithFormat:@"ctx %@=%@ unresolved", iv, kind]; break; }
        vals[iv] = v;
    }
    if (why) { static NSString *lastWhy = nil; if (![why isEqualToString:lastWhy ?: @""]) { lastWhy = why; WCGDiagLog([NSString stringWithFormat:@"emoji direct skip why=%@", why]); } return NO; }
    CFTimeInterval t0 = CACurrentMediaTime();
    UIViewController *root = nil;
    @try {
        root = [rc new];
        for (NSString *iv in vals) {
            NSString *base = iv;
            if ([base hasPrefix:@"_"]) base = [base substringFromIndex:1];
            NSString *setter = base.length ? [NSString stringWithFormat:@"set%@%@:", [[base substringToIndex:1] uppercaseString], [base substringFromIndex:1]] : nil;
            SEL ss = setter ? NSSelectorFromString(setter) : NULL;
            Method m = ss ? class_getInstanceMethod(rc, ss) : NULL;
            char at[8] = {0};
            if (m && method_getNumberOfArguments(m) == 3) method_getArgumentType(m, 2, at, sizeof(at));
            if (m && at[0] == '@') ((void (*)(id, SEL, id))objc_msgSend)(root, ss, vals[iv]);
            else [root setValue:vals[iv] forKey:iv];   // 没有 setter：KVC 直接写实例变量（内存管理由 KVC 处理）
        }
        NSDictionary *consts = [L[@"consts"] isKindOfClass:[NSDictionary class]] ? L[@"consts"] : @{};
        for (NSString *iv in consts) { @try { [root setValue:consts[iv] forKey:iv]; } @catch (__unused NSException *e) {} }
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"emoji direct build EXC %@ -> panel", e.reason]); return NO; }
    if (![root isKindOfClass:[UIViewController class]]) return NO;
    UINavigationController *nav = [(UINavigationController *)[nc alloc] initWithRootViewController:root];
    UIViewController *top = nav;
    NSString *wrapVia = @"nav";
    if (cc) {
        for (NSString *sn in @[@"initWithContentViewController:", @"initWithRootViewController:", @"initWithViewController:"]) {   // 猜的名字，核对签名
            SEL sel = NSSelectorFromString(sn);
            Method m = class_getInstanceMethod(cc, sel);
            char rt[8] = {0}, at[8] = {0};
            if (m) { method_getReturnType(m, rt, sizeof(rt)); if (method_getNumberOfArguments(m) == 3) method_getArgumentType(m, 2, at, sizeof(at)); }
            if (!m || rt[0] != '@' || at[0] != '@') continue;
            @try {
                id c = ((id (*)(id, SEL, id))objc_msgSend)([cc alloc], sel, nav);
                if ([c isKindOfClass:[UIViewController class]]) { top = c; wrapVia = sn; }
            } @catch (__unused NSException *e) {}
            break;
        }
    }
    if (top == nav) { nav.modalPresentationStyle = UIModalPresentationPageSheet; }
    else { NSNumber *st = L[@"style"]; if (st) top.modalPresentationStyle = (UIModalPresentationStyle)st.integerValue; }
    UIViewController *presenter = [L[@"presenter"] isEqualToString:@"chat"] ? chat : (chat.navigationController ?: chat);
    NSString *draft = [WCGFindInputTextView(chat).text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (draft.length > 30) draft = nil;
    __weak UIViewController *wr = root;
    @try {
        [presenter presentViewController:top animated:YES completion:^{ WCGEmojiPrefill(wr, draft, 0); }];
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"emoji direct present EXC %@ -> panel", e.reason]); return NO; }
    WCGDiagLog([NSString stringWithFormat:@"emoji direct shown root=%@ wrap=%@ ctx=%lu presenter=%@ prefill=%lu t=%.2f", NSStringFromClass(rc), wrapVia, (unsigned long)vals.count,
        NSStringFromClass([presenter class]), (unsigned long)draft.length, CACurrentMediaTime() - t0]);
    WCGEmojiSearchVCSeen(nav);
    return YES;
}

@implementation WCGEmojiSearchHandler
+ (instancetype)shared { static WCGEmojiSearchHandler *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGEmojiSearchHandler new]; }); return s; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { return WCGEmojiLongPressSearchEnabled(); }
// 0.1-4m-e 第 2 项：不被别的手势（可交互玻璃 / 微信 / 按下动画）挡住：除了点按（长按开始时照常让点按失败）都同时识别；不等别人失败
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return ![o isKindOfClass:[UITapGestureRecognizer class]]; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    @try {
        UIView *btn = g.view;
        UIWindow *win = btn.window;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        BOOL open = WCGEmojiPanelAny(win) != nil;
        WCGDiagLog([NSString stringWithFormat:@"emoji lp fire panelOpen=%d btn=%@", open, NSStringFromClass([btn class])]);
        // 0.1-2l：先结束上一轮无感流程，再冻住输入栏（点表情按钮 / 弹搜索页之前记位置）
        if (gWCGEmojiQuietPhase) WCGEmojiQuietEnd(@"restart", NO);
        @try { WCGEmojiFrzOn(btn); } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"emoji freeze on EXC %@", e.reason]); }
        // 0.1-1：学到的路齐全就直接弹搜索页（不开面板）
        BOOL direct = NO;
        @try { direct = WCGEmojiDirectTry(btn); } @catch (NSException *e) { direct = NO; WCGDiagLog([NSString stringWithFormat:@"emoji direct EXC %@", e.reason]); }
        if (direct) return;
        if (!open) {
            WCGEmojiQuietOpen(btn);   // 0.1-0：盖截图 + 无动画打开，面板 alpha 0
            WCGEmojiTrySearch(win, 0);   // 0.1-1：面板在 WCGEmojiQuietOpen 里已经同步排好版，马上找搜索按钮点（不再等 0.35 秒）
            return;
        }
        __weak UIWindow *ww = win;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGEmojiTrySearch(ww, 0); });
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

// ================= 0.1-2s 第 5 项：表情按钮下滑换行（tag 73，kWCGKeyEmojiSwipeNewline，默认关）=================
// 在长按搜表情挂的同一颗表情按钮（WCGEmojiFind，设备 `emoji lp install via=expressionButton cls=MMUIButton`）上挂一个 UISwipeGestureRecognizer（向下）：
//   • 和微信的点按（UIControl 自己的 touch 跟踪，打开表情面板）并存：下滑没认出来，按钮照常收到 touchUpInside；认出来了 cancelsTouchesInView 取消这次点按；
//   • 和我们的长按（kWCGEmojiLPMarkKey）可以同时跟踪（delegate 允许），长按一挪就失败，下滑不受影响；
//   • 下滑：从表情按钮往上找到输入栏（WCGClsInputTool），里面第一个可编辑的 UITextView（WCGFindTextViewInView = MMGrowTextView 里的 MMTextView）；
//     输入框空 / 看不见（语音模式：输入框被藏 / alpha 0）/ 不在窗口里 → 什么都不做；
//     否则在 selectedRange 处插 "\n"：直接改 textStorage（不走 shouldChangeTextInRange——微信在那里把回车当发送），光标放到换行后面，
//     再调输入框 delegate 的 textViewDidChange:（响应才调）+ 发 UITextViewTextDidChangeNotification，让输入框长高；轻触感。
//   • 只用 UIKit 公开 API。装手势幂等（记号 kWCGEmojiNLMarkKey，有就不再加；换了按钮先拿掉旧的）。
// 诊断：`emoji swipe nl install via= cls=`（变了才记）；`emoji swipe nl ok= len= sel=`（前 6 次，之后 3 秒最多一行）。
// ================= 0.1-2t 第 4 项：下滑换行从表情按钮挪到右下角加号（开关改名「加号下滑换行」，放进「手势」；键 WCGlowEmojiSwipeNewline / tag 73 不变）=================
// 加号 = WCGPlusFind（设备 `plus find via=a cls=MMUIButton`，钉成 WCGPin_MMUIButton），上面已经有微信的点按（UITapGR）+ 我们的长按 / 左滑清空（kWCGPlusR21MarkKey）。
//   我们的向下 UISwipe 另一个记号（kWCGEmojiNLMarkKey），WCGPlusInstallOn / WCGPlusRemoveOurs 只认自己的记号，互不拿掉；和我们的长按 / 左滑可以同时跟踪；
//   点按照常打开「+」面板（下滑认出来才 cancelsTouchesInView）。表情按钮上以前装的下滑每次核对都拿掉。换行逻辑不变。
// 诊断：`plus swipe nl install via= cls=`（变了才记）；`plus swipe nl ok= len= sel= why=`（前 6 次，之后 3 秒最多一行）。
static char kWCGEmojiNLMarkKey;   // 手势上：我们的下滑
static char kWCGEmojiNLRefKey;    // 输入栏上：挂着下滑的表情按钮（弱引用盒子）
static char kWCGEmojiNLTimeKey;   // 输入栏上：上次核对时间
@interface WCGEmojiSwipeNLHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onSwipe:(UISwipeGestureRecognizer *)g;
@end
static void WCGEmojiNLLog(BOOL ok, NSString *why, NSUInteger len, NSRange sel) {
    static int n = 0;
    static CFTimeInterval last = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (!(n < 6 || now - last > 3)) return;
    n++; last = now;
    WCGDiagLog([NSString stringWithFormat:@"plus swipe nl ok=%d len=%lu sel=%lu,%lu why=%@", ok, (unsigned long)len, (unsigned long)sel.location, (unsigned long)sel.length, why ?: @"-"]);
}
static BOOL WCGEmojiNLHasOurs(UIView *v) {
    for (UIGestureRecognizer *g in v.gestureRecognizers) if (objc_getAssociatedObject(g, &kWCGEmojiNLMarkKey)) { if (!g.enabled) g.enabled = YES; return YES; }
    return NO;
}
static void WCGEmojiNLRemoveOurs(UIView *v) {
    for (UIGestureRecognizer *g in [v.gestureRecognizers copy]) if (objc_getAssociatedObject(g, &kWCGEmojiNLMarkKey)) [v removeGestureRecognizer:g];
}
// 0.1-4m-e：返回 YES = 这次真的装了；挪进玻璃的按原父视图算；WCGBottomSwipeGR；每个输入栏实例第一次必记 `plus nl install`
BOOL WCGPlusSwipeNLEnsure(UIView *tool, BOOL force) {
    if (!tool || !tool.window) return NO;
    WCGWeakBox *box = objc_getAssociatedObject(tool, &kWCGEmojiNLRefKey);
    UIView *cur = box.view;
    if (!WCGEmojiSwipeNewlineEnabled()) {
        if (cur) { WCGEmojiNLRemoveOurs(cur); objc_setAssociatedObject(tool, &kWCGEmojiNLRefKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return NO;
    }
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *last = objc_getAssociatedObject(tool, &kWCGEmojiNLTimeKey);
    BOOL ok = cur && cur.window == tool.window && WCGBottomInTool(cur, tool) && WCGEmojiNLHasOurs(cur);
    if (!force && last && now - last.doubleValue < (ok ? 1.0 : 0.2)) return NO;
    objc_setAssociatedObject(tool, &kWCGEmojiNLTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *via = nil;
    UIView *emoji = WCGEmojiFind(tool, NULL);   // 0.1-2t：表情按钮上不再有下滑
    UIView *found = WCGPlusFind(tool, &via);
    if (emoji && emoji != found) WCGEmojiNLRemoveOurs(emoji);
    if (!found) return NO;
    if (found == cur && ok) return NO;
    if (cur && cur != found) WCGEmojiNLRemoveOurs(cur);
    BOOL inst = NO;
    if (!WCGEmojiNLHasOurs(found)) {
        WCGBottomSwipeGR *sw = [[WCGBottomSwipeGR alloc] initWithTarget:[WCGEmojiSwipeNLHandler shared] action:@selector(onSwipe:)];
        sw.wcgKind = @"plusNL";
        sw.direction = UISwipeGestureRecognizerDirectionDown;
        sw.cancelsTouchesInView = YES;
        sw.delegate = [WCGEmojiSwipeNLHandler shared];
        objc_setAssociatedObject(sw, &kWCGEmojiNLMarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGBottomGRSetTool(sw, tool);
        [found addGestureRecognizer:sw];
        inst = YES;
    }
    WCGWeakBox *nb = [WCGWeakBox new];
    nb.view = found; nb.via = via;
    objc_setAssociatedObject(tool, &kWCGEmojiNLRefKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGDiagOnChange([NSString stringWithFormat:@"plus swipe nl install via=%@ cls=%@", via ?: @"?", NSStringFromClass([found class])], nil);
    if (WCGBottomFirstLog(tool, 3)) WCGDiagLog([NSString stringWithFormat:@"plus nl install via=%@ cls=%@(%p) new=%d replaced=%d tool=%p", via ?: @"?", NSStringFromClass([found class]), (__bridge void *)found, inst, (cur && cur != found) ? 1 : 0, (__bridge void *)tool]);
    return inst;
}
BOOL WCGEmojiIsOurNL(UIGestureRecognizer *g) { return g && objc_getAssociatedObject(g, &kWCGEmojiNLMarkKey) != nil; }
@implementation WCGEmojiSwipeNLHandler
+ (instancetype)shared { static WCGEmojiSwipeNLHandler *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGEmojiSwipeNLHandler new]; }); return s; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { return WCGEmojiSwipeNewlineEnabled(); }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o {
    // 0.1-2t：微信的点按不并存：下滑认出来就取消这次点按。
    // 0.1-4m-e 第 2 项：除了点按，别的（我们的长按 / 左滑、可交互玻璃、按下动画、微信别的手势）都同时识别，不被挡住
    return ![o isKindOfClass:[UITapGestureRecognizer class]];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (void)onSwipe:(UISwipeGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateRecognized) return;
    @try {
        UIView *btn = g.view;
        Class tc = WCGClsInputTool();
        UIView *tool = nil;
        for (UIView *x = btn.superview; x; x = x.superview) if (tc && [x isKindOfClass:tc]) { tool = x; break; }
        if (!tool) tool = WCGBottomToolOf(btn);   // 0.1-4m-e：挪进不在输入栏里的玻璃 / 手势记着的输入栏
        UITextView *tv = tool ? WCGFindTextViewInView(tool) : nil;
        if (!tv) { WCGEmojiNLLog(NO, @"nofield", 0, NSMakeRange(0, 0)); return; }
        NSUInteger len = tv.text.length;
        BOOL visible = tv.window != nil;
        for (UIView *x = tv; x && visible; x = x.superview) { if (x.hidden || x.alpha < 0.01) visible = NO; if (x == tool) break; }
        if (!visible) { WCGEmojiNLLog(NO, @"voice", len, tv.selectedRange); return; }
        if (!len) { WCGEmojiNLLog(NO, @"empty", 0, tv.selectedRange); return; }
        NSRange sel = tv.selectedRange;
        if (sel.location == NSNotFound || sel.location > len) sel = NSMakeRange(len, 0);
        if (NSMaxRange(sel) > len) sel.length = len - sel.location;
        NSTextStorage *ts = tv.textStorage;
        if (ts.length != len) { WCGEmojiNLLog(NO, @"storageMismatch", len, sel); return; }
        [ts beginEditing];
        [ts replaceCharactersInRange:sel withString:@"\n"];
        [ts endEditing];
        tv.selectedRange = NSMakeRange(sel.location + 1, 0);
        id<UITextViewDelegate> d = tv.delegate;
        if ([d respondsToSelector:@selector(textViewDidChange:)]) [d textViewDidChange:tv];
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification object:tv];
        [tv scrollRangeToVisible:tv.selectedRange];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        WCGEmojiNLLog(YES, nil, tv.text.length, tv.selectedRange);
    } @catch (NSException *e) { WCGEmojiNLLog(NO, [@"exc:" stringByAppendingString:e.reason ?: @"?"], 0, NSMakeRange(0, 0)); }
}
@end
