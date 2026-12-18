// WeChatReuse · SearchOwnField
// 主面板自己的搜索框、搜索栏按胶囊重放（FitRow）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static UISearchBar *ReuseSearchMainBar(UIViewController *vc, UITextField **outTf);   // 定义在 FitRow 那段

// 0.0-6 r5：搜索页在真的群详情页上弹出（和原生一样）。搜索页关掉、回到群详情那一刻，
// 自动退回聊天页，用户感觉不到中间那页。
// 0.0-7：搜索框在布局前就拿到了焦点，光标停在最左边。弹出完成后先布局，再重新聚焦一次。
// r21：主面板自己的搜索框（顶栏中间、⚙ 和 ✕ 之间）。微信打开后约 0.5 秒让 UISearchController 进入搜索状态，
// 原生搜索栏往上跳约 105 点、frame 被它重设（诊断 bar {8,71,424,48}，+1s 还是 424 宽）。改为：原生搜索栏留着但透明、不接触摸，
// 我们的胶囊（9467）+ 输入框（9468）放在面板容器里（和 ⚙ / ✕ 同层），文字转给原生搜索栏走微信原来的搜索；
// 竖直位置在打开时量一次就锁住，面板整页上移量（gReuseSearchSheetOY）也锁住，原生那边怎么跳都不再带动布局。
UIView *gReuseSearchOwnCap = nil;
UITextField *gReuseSearchOwnField = nil;
__weak UIViewController *gReuseSearchOwnVC = nil;
static __weak UISearchBar *gReuseSearchOwnBar = nil;
static __weak UITextField *gReuseSearchOwnNativeTf = nil;
static __weak UIView *gReuseSearchOwnNativeHost = nil;   // 被藏起来的那一层（UISearchBar，或类名含 SearchBar 的容器 / 输入框本身）
static __weak UISearchController *gReuseSearchOwnSC = nil;
static CGFloat gReuseSearchOwnMidY = 0;
static BOOL gReuseSearchOwnHiddenLogged = NO;
static int gReuseSearchOwnLogN = 0;
static NSUInteger gReuseSearchOwnSeq = 0;
// r13：我们自己的顶栏（返回 ‹ / 子页 ✕），放在面板容器里，跟着面板一起移动
UIButton *gReuseSearchBack = nil, *gReuseSearchClose = nil;
// r17：主面板左上角 = 设置按钮（‹ 只在子页）；早期两种子页（搜索页自己 push / present 的）右上角按钮代理成 ✕ 左边的玻璃圆按钮
static NSInteger gReuseSearchBackMode = 0;   // 0 = ‹，1 = 设置
UIButton *gReuseSearchRightProxy = nil;
char kReuseSearchStashRightKey;
// 顶栏：主页面 = ‹（关面板）+ 搜索胶囊 + 微信的 ✕；子页 = ‹（回功能格子）+ 微信标题/右上角 + 我们的 ✕（没有右上角按钮时）
// ================= r21：主面板自己的搜索框 =================

@interface ReuseSearchOwnTarget : NSObject <UITextFieldDelegate>
+ (instancetype)shared;
- (void)changed:(UITextField *)tf;
- (void)editBegan:(UITextField *)tf;
- (void)editEnded:(UITextField *)tf;
- (void)capTap:(UITapGestureRecognizer *)g;
@end
// r22：放大镜 +「搜索」占位字整组在胶囊里水平、竖直居中（没字且没在编辑时）；编辑中或有字时输入框铺满、文字和光标靠左（放大镜在最左）。
// 状态变了才带一个轻动画（0.22 秒）。输入框变窄时点胶囊空白处也能聚焦（胶囊上的点按手势）。
static int gReuseSearchOwnCenterState = -1;   // -1 未知 0 靠左 1 居中 2 编辑中（r26）
static NSAttributedString *gReuseSearchOwnPlaceholderSaved = nil;   // r26：编辑时清掉占位，结束时放回
static BOOL gReuseSearchOwnCenterLogged = NO;
static void ReuseSearchOwnPlaceholderFit(BOOL animated) {
    UIView *cap = gReuseSearchOwnCap;
    UITextField *tf = gReuseSearchOwnField;
    if (!cap || !tf) return;
    CGSize cs = cap.bounds.size;
    if (cs.width < 60 || cs.height < 20) return;
    CGRect full = CGRectMake(6, 4, MAX(40, cs.width - 16), cs.height - 8);
    // r26：编辑中（第一响应者）不管有没有字，放大镜和「搜索」占位都完全不显示，光标在最左；不编辑时照旧（没字居中、有字靠左带放大镜）
    BOOL editing = tf.isFirstResponder;
    if (!gReuseSearchOwnPlaceholderSaved && tf.attributedPlaceholder.string.length) gReuseSearchOwnPlaceholderSaved = [tf.attributedPlaceholder copy];
    if (editing) {
        if (tf.leftViewMode != UITextFieldViewModeNever) tf.leftViewMode = UITextFieldViewModeNever;
        if (tf.leftView && !tf.leftView.hidden) tf.leftView.hidden = YES;
        if (tf.attributedPlaceholder.string.length) tf.attributedPlaceholder = nil;
        full = CGRectMake(14, 4, MAX(40, cs.width - 24), cs.height - 8);
    } else {
        if (tf.leftViewMode != UITextFieldViewModeAlways) tf.leftViewMode = UITextFieldViewModeAlways;
        if (tf.leftView.hidden) tf.leftView.hidden = NO;
        if (!tf.attributedPlaceholder.string.length && gReuseSearchOwnPlaceholderSaved) tf.attributedPlaceholder = gReuseSearchOwnPlaceholderSaved;
    }
    BOOL centered = !editing && tf.text.length == 0;
    CGRect want = full;
    if (centered) {
        NSString *ph = tf.attributedPlaceholder.string.length ? tf.attributedPlaceholder.string : @"搜索";
        UIFont *f = tf.font ?: [UIFont systemFontOfSize:17];
        CGFloat tw = ceil([ph sizeWithAttributes:@{NSFontAttributeName: f}].width);
        CGFloat lw = tf.leftView ? tf.leftView.bounds.size.width : 0;
        CGFloat gw = MIN(full.size.width, lw + tw + 6);
        want = CGRectMake(floor((cs.width - gw) / 2.0), full.origin.y, gw, full.size.height);
    }
    int st = editing ? 2 : (centered ? 1 : 0);
    BOOL changed = gReuseSearchOwnCenterState != st;
    gReuseSearchOwnCenterState = st;
    if (ReuseRectNear(tf.frame, want)) return;
    if (editing && changed) animated = NO;   // r26：进编辑时直接到最左（放大镜 / 占位已藏，不需要滑过去）
    if (animated && changed && tf.window) {
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            tf.frame = want;
            [tf layoutIfNeeded];
        } completion:nil];
    } else tf.frame = want;
    if (!gReuseSearchOwnCenterLogged || changed) {
        static int nlog = 0;
        if (nlog < 12) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search own placeholder centered=%d editing=%d tf=%@ cap=%@ anim=%d", st == 1 ? 1 : 0, editing ? 1 : 0, NSStringFromCGRect(want), NSStringFromCGSize(cs), (animated && changed) ? 1 : 0]); }
        gReuseSearchOwnCenterLogged = YES;
    }
}
static UISearchController *ReuseSearchOwnFindSC(UIViewController *vc, UISearchBar *bar) {
    UISearchController *sc = nil;
    @try {
        id x = vc.navigationItem.searchController;
        if ([x isKindOfClass:[UISearchController class]]) sc = (UISearchController *)x;
    } @catch (__unused NSException *e) { sc = nil; }
    if (!sc) {
        for (NSString *k in @[@"searchController", @"m_searchController", @"mSearchController", @"m_oSearchController"]) {
            BOOL has = [vc respondsToSelector:NSSelectorFromString(k)] || class_getInstanceVariable([vc class], k.UTF8String) != NULL ||
                       class_getInstanceVariable([vc class], [@"_" stringByAppendingString:k].UTF8String) != NULL;
            if (!has) continue;
            id x = nil;
            @try { x = [vc valueForKey:k]; } @catch (__unused NSException *e) { x = nil; }
            if ([x isKindOfClass:[UISearchController class]]) { sc = (UISearchController *)x; break; }
        }
    }
    if (!sc) {
        for (Class k = [vc class]; k && k != [UIViewController class] && !sc; k = class_getSuperclass(k)) {
            unsigned int n = 0;
            Ivar *list = class_copyIvarList(k, &n);
            for (unsigned int i = 0; i < n && !sc; i++) {
                const char *ty = ivar_getTypeEncoding(list[i]);
                if (!ty || ty[0] != '@' || !strstr(ty, "SearchController")) continue;   // 只读类型名里带 SearchController 的实例变量
                id o = nil;
                @try { o = object_getIvar(vc, list[i]); } @catch (__unused NSException *e) { o = nil; }
                if ([o isKindOfClass:[UISearchController class]]) sc = (UISearchController *)o;
            }
            if (list) free(list);
        }
    }
    if (!sc) {
        for (UIViewController *ch in vc.childViewControllers) {
            if ([ch isKindOfClass:[UISearchController class]]) { sc = (UISearchController *)ch; break; }
        }
    }
    if (!sc && [vc.presentedViewController isKindOfClass:[UISearchController class]]) sc = (UISearchController *)vc.presentedViewController;
    if (!sc && bar) {
        id d = bar.delegate;
        if ([d isKindOfClass:[UISearchController class]]) sc = (UISearchController *)d;
    }
    return sc;
}
static NSInteger ReuseSearchOwnResultCount(UIViewController *vc) {
    NSInteger n = 0;
    NSMutableArray *roots = [NSMutableArray array];
    if (vc.isViewLoaded) [roots addObject:vc.view];
    UISearchController *sc = gReuseSearchOwnSC;
    UIViewController *rc = sc.searchResultsController;
    if (rc && rc.isViewLoaded && rc.view.window && vc.isViewLoaded && ![rc.view isDescendantOfView:vc.view]) [roots addObject:rc.view];
    for (UIView *root in roots) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:root];
        NSUInteger i = 0;
        while (i < q.count && i < 500) {
            UIView *x = q[i++];
            if (x.hidden || x.alpha < 0.01) continue;
            if ([x isKindOfClass:[UITableView class]]) {
                UITableView *tv = (UITableView *)x;
                @try {
                    NSInteger ns = tv.numberOfSections;
                    for (NSInteger s2 = 0; s2 < ns; s2++) n += [tv numberOfRowsInSection:s2];
                } @catch (__unused NSException *e) {}
                continue;
            }
            if ([x isKindOfClass:[UICollectionView class]]) {
                UICollectionView *cv = (UICollectionView *)x;
                @try {
                    NSInteger ns = cv.numberOfSections;
                    for (NSInteger s2 = 0; s2 < ns; s2++) n += [cv numberOfItemsInSection:s2];
                } @catch (__unused NSException *e) {}
                continue;
            }
            [q addObjectsFromArray:x.subviews];
        }
    }
    return n;
}
// 文字转给原生搜索：搜索栏 / 输入框 text，再走原生的「文字变了」：
//  输入框上有搜索栏挂的 EditingChanged 动作 → 直接发这个事件（和键盘打字一样）；
//  否则调搜索栏代理 searchBar:textDidChange: + UISearchController 的 updateSearchResultsForSearchController:；都没有就发事件 + 通知。
// UISearchController 有结果更新器、还没进搜索状态、要搜的字不为空：先进搜索状态（导航栏不收起；原生栏是透明的、布局锁住，看不到跳）。
static void ReuseSearchOwnForward(NSString *q, BOOL submit) {
    UIViewController *vc = gReuseSearchOwnVC;
    if (!vc) return;
    UISearchBar *bar = gReuseSearchOwnBar;
    UITextField *ntf = gReuseSearchOwnNativeTf;
    NSString *text = q ?: @"";
    NSMutableString *path = [NSMutableString string];
    BOOL act = NO;
    @try {
        if (bar && ![(bar.text ?: @"") isEqualToString:text]) bar.text = text;
        if (ntf && ![(ntf.text ?: @"") isEqualToString:text]) ntf.text = text;
        UISearchController *sc = gReuseSearchOwnSC;
        if (!submit && text.length && sc && !sc.active && sc.searchResultsUpdater) {
            if (sc.hidesNavigationBarDuringPresentation) sc.hidesNavigationBarDuringPresentation = NO;
            sc.active = YES;
            act = YES;
        }
        if (submit) {
            id<UISearchBarDelegate> d = bar.delegate;
            if (bar && [d respondsToSelector:@selector(searchBarSearchButtonClicked:)]) { [d searchBarSearchButtonClicked:bar]; [path appendString:@"submit-delegate"]; }
            else if (ntf) { [ntf sendActionsForControlEvents:UIControlEventEditingDidEndOnExit]; [path appendString:@"submit-action"]; }
        } else {
            BOOL nativeAction = NO;
            if (ntf && bar) {
                NSArray *acts = [ntf actionsForTarget:bar forControlEvent:UIControlEventEditingChanged];
                nativeAction = acts.count > 0;
            }
            if (nativeAction) {
                [ntf sendActionsForControlEvents:UIControlEventEditingChanged];
                [path appendString:@"native"];
            } else {
                id<UISearchBarDelegate> d = bar.delegate;
                if (bar && [d respondsToSelector:@selector(searchBar:textDidChange:)]) { [d searchBar:bar textDidChange:text]; [path appendString:@"delegate"]; }
                id<UISearchResultsUpdating> up = sc.searchResultsUpdater;
                if (sc && up && [up respondsToSelector:@selector(updateSearchResultsForSearchController:)]) {
                    [up updateSearchResultsForSearchController:sc];
                    [path appendString:(path.length ? @"+updater" : @"updater")];
                }
                if (!path.length && ntf) {
                    [ntf sendActionsForControlEvents:UIControlEventEditingChanged];
                    [[NSNotificationCenter defaultCenter] postNotificationName:UITextFieldTextDidChangeNotification object:ntf];
                    [path appendString:@"action"];
                }
            }
        }
    } @catch (NSException *e) {
        [path appendFormat:@" exc=%@", e.name];
    }
    if (gReuseSearchOwnLogN >= 40) return;
    NSUInteger seq = ++gReuseSearchOwnSeq;
    NSUInteger len = text.length;
    NSString *pth = [path copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (seq != gReuseSearchOwnSeq || gReuseSearchOwnLogN >= 40) return;   // 连续打字只记最后一次
        gReuseSearchOwnLogN++;
        UIViewController *v2 = gReuseSearchOwnVC;
        NSInteger n = -1;
        @try { if (v2) n = ReuseSearchOwnResultCount(v2); } @catch (__unused NSException *e) { n = -1; }
        UISearchController *sc2 = gReuseSearchOwnSC;
        ReuseDiagLog([NSString stringWithFormat:@"search own field q=%lu results=%ld path=%@ act=%d active=%d submit=%d", (unsigned long)len, (long)n, pth.length ? pth : @"none", act ? 1 : 0, sc2.active ? 1 : 0, submit ? 1 : 0]);
    });
}
@implementation ReuseSearchOwnTarget
+ (instancetype)shared { static ReuseSearchOwnTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [ReuseSearchOwnTarget new]; }); return t; }
- (void)changed:(UITextField *)tf { ReuseSearchOwnForward(tf.text, NO); ReuseSearchOwnPlaceholderFit(YES); }
- (void)editBegan:(UITextField *)tf { (void)tf; ReuseSearchOwnPlaceholderFit(YES); }
- (void)editEnded:(UITextField *)tf { (void)tf; ReuseSearchOwnPlaceholderFit(YES); }
- (void)capTap:(UITapGestureRecognizer *)g {
    (void)g;
    UITextField *tf = gReuseSearchOwnField;
    if (tf.window && !tf.isFirstResponder && !gReuseSearchFocusHold) [tf becomeFirstResponder];
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    ReuseSearchOwnForward(tf.text, YES);
    [tf resignFirstResponder];
    return YES;
}
- (BOOL)textFieldShouldClear:(UITextField *)tf {
    dispatch_async(dispatch_get_main_queue(), ^{ ReuseSearchOwnForward(@"", NO); });
    return YES;
}
@end
// 原生搜索栏：透明、不接触摸、无障碍隐藏（不移除、不设 hidden，微信和 UISearchController 照常用它）
static void ReuseSearchOwnHideNative(UIViewController *vc) {
    if (!ReuseSearchOwnActive(vc)) return;
    UIView *hv = gReuseSearchOwnNativeHost;
    if (!hv) {
        UITextField *t2 = nil;
        UISearchBar *b2 = ReuseSearchMainBar(vc, &t2);
        if (b2) { gReuseSearchOwnBar = b2; hv = b2; }
        if (t2) gReuseSearchOwnNativeTf = t2;
        if (!hv) hv = gReuseSearchOwnNativeTf;
        gReuseSearchOwnNativeHost = hv;
    }
    if (!hv) return;
    if (hv.alpha > 0.001) hv.alpha = 0;
    if (hv.userInteractionEnabled) hv.userInteractionEnabled = NO;
    if (!hv.accessibilityElementsHidden) hv.accessibilityElementsHidden = YES;
    UITextField *ntf = gReuseSearchOwnNativeTf;
    if (ntf.isFirstResponder && gReuseSearchOwnField.window && !gReuseSearchOwnCap.hidden) {
        [ntf resignFirstResponder];
        [gReuseSearchOwnField becomeFirstResponder];
    }
    if (!gReuseSearchOwnHiddenLogged) {
        gReuseSearchOwnHiddenLogged = YES;
        UIView *c = vc.view.superview;
        ReuseDiagLog([NSString stringWithFormat:@"search native bar hidden cls=%@ frame=%@ sc=%d", NSStringFromClass([hv class]), c ? NSStringFromCGRect([hv convertRect:hv.bounds toView:c]) : @"?", gReuseSearchOwnSC != nil ? 1 : 0]);
    }
}
// 原生输入框要拿焦点（微信自动聚焦 / UISearchController 进搜索状态）：挡掉，焦点给我们的输入框
BOOL ReuseSearchOwnBlocksNative(UITextField *tf) {
    UIViewController *vc = gReuseSearchOwnVC;
    UITextField *own = gReuseSearchOwnField;
    if (!tf || !own || tf == own || !vc || vc != gReuseSearchSheetVC) return NO;
    if (!own.window || gReuseSearchOwnCap.hidden) return NO;
    UIView *host = gReuseSearchOwnNativeHost;
    BOOL native = tf == gReuseSearchOwnNativeTf || (host && [tf isDescendantOfView:host]);
    if (!native) return NO;
    if (!own.isFirstResponder && !gReuseSearchFocusHold) {
        dispatch_async(dispatch_get_main_queue(), ^{
            UITextField *o2 = gReuseSearchOwnField;
            if (o2.window && !o2.isFirstResponder) [o2 becomeFirstResponder];
        });
    }
    static int nRedir = 0;
    if (nRedir < 5) { nRedir++; ReuseDiagLog(@"search own field: native focus redirected"); }
    return YES;
}
static void ReuseSearchOwnFieldLayout(UIViewController *vc, BOOL show) {
    UIView *cap = gReuseSearchOwnCap;
    if (!cap || !ReuseSearchOwnActive(vc)) return;
    UIView *c = vc.view.superview;
    if (!c) return;
    if (cap.superview != c) { [cap removeFromSuperview]; cap.transform = vc.view.transform; [c addSubview:cap]; }
    else if ([c.subviews indexOfObject:cap] < [c.subviews indexOfObject:vc.view]) [c bringSubviewToFront:cap];
    if (cap.hidden == show) cap.hidden = !show;
    if (!show) {
        if (gReuseSearchOwnField.isFirstResponder) [gReuseSearchOwnField resignFirstResponder];
        return;
    }
    CGRect cr = ReuseSearchMainCapsuleRect(c, gReuseSearchOwnMidY);
    if (CGAffineTransformIsIdentity(cap.transform) && !ReuseRectNear(cap.frame, cr)) cap.frame = cr;
    ReuseSearchOwnPlaceholderFit(NO);   // r22：没字没编辑时放大镜 + 占位字居中，否则铺满靠左（状态变化的动画由编辑事件带）
}
void ReuseSearchOwnTeardown(BOOL restoreNative) {
    if (restoreNative) {
        UIView *hv = gReuseSearchOwnNativeHost;
        if (hv) { hv.alpha = 1; hv.userInteractionEnabled = YES; hv.accessibilityElementsHidden = NO; }
    }
    if (gReuseSearchOwnField.isFirstResponder) [gReuseSearchOwnField resignFirstResponder];
    gReuseSearchOwnField.text = @"";
    [gReuseSearchOwnCap removeFromSuperview];
    gReuseSearchOwnCap.transform = CGAffineTransformIdentity;
    gReuseSearchOwnCap.alpha = 1;
    gReuseSearchOwnVC = nil;
    gReuseSearchOwnBar = nil;
    gReuseSearchOwnNativeTf = nil;
    gReuseSearchOwnNativeHost = nil;
    gReuseSearchOwnSC = nil;
}
// 打开时（Restyle 里第一次 ApplyFrame 之后、打开动画之前，vc.view 还没有变换）：量原生输入框的竖直中线并锁住，建胶囊和输入框，藏原生栏
void ReuseSearchOwnFieldSetup(UIViewController *vc) {
    UIView *c = vc.view.superview;
    if (!vc || !c) return;
    if (ReuseSearchPushedSub(vc)) return;
    UITextField *ntf = nil;
    UISearchBar *bar = ReuseSearchMainBar(vc, &ntf);
    if (!ntf) ntf = ReuseFindTextField(vc.view, 14);
    if (!bar && !ntf) { ReuseDiagLog(@"search own field skip: no native bar"); return; }
    UIView *hostV = bar;
    if (!hostV) {
        hostV = ntf;
        UIView *up = ntf.superview;
        for (int lv = 0; lv < 4 && up && up != vc.view; lv++, up = up.superview) {
            if ([NSStringFromClass([up class]) containsString:@"SearchBar"]) { hostV = up; break; }
        }
    }
    CGRect P = ReuseSearchSheetPanelRect(c);
    CGFloat mid = P.origin.y + 48;
    UIView *ref = ntf ?: (UIView *)bar;
    if (ref.window && CGAffineTransformIsIdentity(vc.view.transform)) {
        CGFloat m = CGRectGetMidY([ref convertRect:ref.bounds toView:c]);
        if (m > P.origin.y + 10 && m < P.origin.y + 160) mid = m;
    }
    gReuseSearchOwnVC = vc;
    gReuseSearchOwnBar = bar;
    gReuseSearchOwnNativeTf = ntf;
    gReuseSearchOwnNativeHost = hostV;
    gReuseSearchOwnSC = ReuseSearchOwnFindSC(vc, bar);
    gReuseSearchOwnMidY = mid;
    gReuseSearchOwnHiddenLogged = NO;
    gReuseSearchOwnLogN = 0;
    gReuseSearchOwnCenterState = -1;   // r22
    gReuseSearchOwnCenterLogged = NO;
    if (!gReuseSearchOwnCap) {
        UIVisualEffectView *gv = ReuseMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        gv.tag = kReuseTagOwnCap;
        gv.clipsToBounds = YES;
        gv.layer.cornerRadius = 24;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        gv.layer.borderWidth = 0.5;
        gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
        UITextField *tf = [[UITextField alloc] initWithFrame:CGRectZero];
        tf.tag = kReuseTagOwnField;
        tf.borderStyle = UITextBorderStyleNone;
        tf.backgroundColor = [UIColor clearColor];
        tf.font = [UIFont systemFontOfSize:17];
        tf.textColor = [UIColor labelColor];
        tf.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"搜索" attributes:@{NSForegroundColorAttributeName: [UIColor secondaryLabelColor]}];
        UIImageView *mg = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightMedium]]];
        mg.tintColor = [UIColor secondaryLabelColor];
        mg.contentMode = UIViewContentModeCenter;
        mg.frame = CGRectMake(0, 0, 30, 32);
        tf.leftView = mg;
        tf.leftViewMode = UITextFieldViewModeAlways;
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        tf.returnKeyType = UIReturnKeySearch;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.delegate = [ReuseSearchOwnTarget shared];
        [tf addTarget:[ReuseSearchOwnTarget shared] action:@selector(changed:) forControlEvents:UIControlEventEditingChanged];
        [tf addTarget:[ReuseSearchOwnTarget shared] action:@selector(editBegan:) forControlEvents:UIControlEventEditingDidBegin];   // r22
        [tf addTarget:[ReuseSearchOwnTarget shared] action:@selector(editEnded:) forControlEvents:UIControlEventEditingDidEnd];
        [gv.contentView addSubview:tf];
        UITapGestureRecognizer *capTap = [[UITapGestureRecognizer alloc] initWithTarget:[ReuseSearchOwnTarget shared] action:@selector(capTap:)];   // r22：输入框居中变窄时点胶囊空白处也聚焦
        capTap.cancelsTouchesInView = NO;
        [gv addGestureRecognizer:capTap];
        gReuseSearchOwnCap = gv;
        gReuseSearchOwnField = tf;
    }
    NSString *pre = ntf.text.length ? ntf.text : bar.text;
    gReuseSearchOwnField.text = pre ?: @"";
    gReuseSearchOwnCap.hidden = NO;
    gReuseSearchOwnCap.alpha = 1;
    if (gReuseSearchOwnCap.superview != c) { [gReuseSearchOwnCap removeFromSuperview]; [c addSubview:gReuseSearchOwnCap]; }
    gReuseSearchOwnCap.transform = vc.view.transform;
    ReuseSearchOwnFieldLayout(vc, YES);
    ReuseSearchOwnHideNative(vc);
    UISearchController *sc = gReuseSearchOwnSC;
    ReuseDiagLog([NSString stringWithFormat:@"search own field setup mid=%.1f cap=%@ bar=%@ tf=%@ sc=%d updater=%d active=%d", mid,
        NSStringFromCGRect(gReuseSearchOwnCap.frame), bar ? NSStringFromClass([bar class]) : @"none", ntf ? NSStringFromClass([ntf class]) : @"none",
        sc != nil ? 1 : 0, sc.searchResultsUpdater != nil ? 1 : 0, sc.active ? 1 : 0]);
    __weak UIViewController *wvc = vc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *sv = wvc;
        if (!sv || !ReuseSearchOwnActive(sv) || !sv.view.superview) return;
        UIView *cc = sv.view.superview;
        UIView *hv = gReuseSearchOwnNativeHost;
        UISearchController *sc2 = gReuseSearchOwnSC;
        ReuseDiagLog([NSString stringWithFormat:@"search own field +1s cap=%@ want=%@ native=%@ nativeAlpha=%.2f active=%d fr=%d", NSStringFromCGRect([gReuseSearchOwnCap convertRect:gReuseSearchOwnCap.bounds toView:cc]),
            NSStringFromCGRect(ReuseSearchMainCapsuleRect(cc, gReuseSearchOwnMidY)), hv ? NSStringFromCGRect([hv convertRect:hv.bounds toView:cc]) : @"none", hv ? (double)hv.alpha : -1.0,
            sc2.active ? 1 : 0, gReuseSearchOwnField.isFirstResponder ? 1 : 0]);
    });
}
void ReuseSearchSheetBarLayout(UIViewController *vc) {
    UIView *c = vc.view.superview;
    if (!c) return;
    UIViewController *sub = gReuseSearchSubVC;
    BOOL presentedSub = sub && sub.view.window && sub.view.superview;
    UIViewController *pushed = presentedSub ? nil : ReuseSearchPushedSub(vc);
    UIView *host = presentedSub ? sub.view.superview : c;
    if (!gReuseSearchBack) {
        gReuseSearchBack = ReuseSearchGlassButton(@"chevron.left", kReuseTagSheetBack);
        [gReuseSearchBack addTarget:[ReuseSearchBarTarget shared] action:@selector(back) forControlEvents:UIControlEventTouchUpInside];
        gReuseSearchClose = ReuseSearchGlassButton(@"xmark", kReuseTagSheetClose);
        [gReuseSearchClose addTarget:[ReuseSearchBarTarget shared] action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    }
    if (!gReuseSearchRightProxy) {
        gReuseSearchRightProxy = ReuseSearchGlassButton(@"ellipsis", kReuseTagRightProxy);
        [gReuseSearchRightProxy addTarget:[ReuseSearchBarTarget shared] action:@selector(right) forControlEvents:UIControlEventTouchUpInside];
        gReuseSearchRightProxy.hidden = YES;
    }
    for (UIButton *b in @[gReuseSearchBack, gReuseSearchClose, gReuseSearchRightProxy]) {
        if (b.superview != host) { [b removeFromSuperview]; b.transform = presentedSub ? CGAffineTransformIdentity : vc.view.transform; [host addSubview:b]; }
        else if (host.subviews.lastObject != b && host.subviews.lastObject != gReuseSearchBack && host.subviews.lastObject != gReuseSearchClose) [host bringSubviewToFront:b];
    }
    CGRect P = ReuseSearchSheetPanelRect(host);
    UIViewController *top = presentedSub ? (ReuseSearchFindNav(sub).topViewController ?: sub) : pushed;
    CGFloat midY = P.origin.y + 44;
    BOOL hasRight = NO;
    if (top) {
        UINavigationBar *nb = top.navigationController.navigationBar;
        if (nb.window && !nb.hidden && !top.navigationController.navigationBarHidden) midY = CGRectGetMidY([nb convertRect:nb.bounds toView:host]);
        hasRight = top.navigationItem.rightBarButtonItems.count > 0 || top.navigationItem.rightBarButtonItem != nil;
        // r17：✕ 一直在：微信导航栏右上角的按钮收起来（存着），换成 ✕ 左边的玻璃圆按钮代理点击
        if (hasRight) {
            NSArray *items = top.navigationItem.rightBarButtonItems.count ? top.navigationItem.rightBarButtonItems : @[top.navigationItem.rightBarButtonItem];
            objc_setAssociatedObject(top, &kReuseSearchStashRightKey, items, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            top.navigationItem.rightBarButtonItems = nil;
            UIImage *im = ReuseSearchItemImage(items.firstObject, nil);
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
            [gReuseSearchRightProxy setImage:(im ? [im imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] : [UIImage systemImageNamed:@"ellipsis" withConfiguration:cfg]) forState:UIControlStateNormal];
            static int nRP = 0;
            if (nRP++ < 8) ReuseDiagLog([NSString stringWithFormat:@"search sub page right proxy %@ n=%lu img=%d", NSStringFromClass([top class]), (unsigned long)items.count, im != nil]);
        }
        gReuseSearchRightTop = top;
        hasRight = [(NSArray *)objc_getAssociatedObject(top, &kReuseSearchStashRightKey) count] > 0;
        if (top != gReuseSearchLastSub) {
            gReuseSearchLastSub = top;
            ReuseDiagLog([NSString stringWithFormat:@"search sub page show %@ via=%@ title=%@ right=%d", NSStringFromClass([top class]), presentedSub ? @"present" : @"push", top.navigationItem.title ?: top.title, hasRight]);
            __weak UIViewController *wt = top;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchTreeDump(wt.view, NSStringFromClass([wt class])); });
        }
        ReuseSearchSubNavStyle(top);
    } else if (ReuseSearchOwnActive(vc)) {
        midY = gReuseSearchOwnMidY;   // r21：打开时量好锁住，原生栏跳动不带动顶栏
    } else {
        UITextField *tf = ReuseFindTextField(vc.view, 14);
        if (tf.window) midY = CGRectGetMidY([tf convertRect:tf.bounds toView:host]);
    }
    CGRect bf = CGRectMake(P.origin.x + 16, midY - 24, 48, 48);   // r15：两侧 16 点、48 点
    if (CGAffineTransformIsIdentity(gReuseSearchBack.transform) && !CGRectEqualToRect(gReuseSearchBack.frame, bf)) gReuseSearchBack.frame = bf;
    CGRect cf = CGRectMake(CGRectGetMaxX(P) - 64, midY - 24, 48, 48);
    if (CGAffineTransformIsIdentity(gReuseSearchClose.transform) && !CGRectEqualToRect(gReuseSearchClose.frame, cf)) gReuseSearchClose.frame = cf;
    BOOL showClose = YES;   // r17：每一层都显示 ✕（r16 子页有右上角按钮时藏起）
    if (gReuseSearchClose.hidden == showClose) gReuseSearchClose.hidden = !showClose;
    BOOL showRight = top != nil && hasRight;
    CGRect rf = CGRectMake(cf.origin.x - 12 - 48, midY - 24, 48, 48);
    if (CGAffineTransformIsIdentity(gReuseSearchRightProxy.transform) && !CGRectEqualToRect(gReuseSearchRightProxy.frame, rf)) gReuseSearchRightProxy.frame = rf;
    if (gReuseSearchRightProxy.hidden == showRight) gReuseSearchRightProxy.hidden = !showRight;
    // r17：主面板左上角换成设置按钮（slider.horizontal.3，没有就 gearshape）；子页还是 ‹ 返回
    NSInteger mode = top ? 0 : 1;
    if (mode != gReuseSearchBackMode) {
        gReuseSearchBackMode = mode;
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
        UIImage *im = mode == 1 ? ([UIImage systemImageNamed:@"slider.horizontal.3" withConfiguration:cfg] ?: [UIImage systemImageNamed:@"gearshape" withConfiguration:cfg]) : [UIImage systemImageNamed:@"chevron.left" withConfiguration:cfg];
        [gReuseSearchBack setImage:im forState:UIControlStateNormal];
    }
    if (top) ReuseSearchPanelSettingsHide(NO);
    @try { ReuseSearchOwnFieldLayout(vc, top == nil && !presentedSub); } @catch (__unused NSException *e) {}   // r21
}
// 子页是 present 出来的：同样做成卡片，下面垫聊天页（打开前截的图，不含主面板）
void ReuseSearchSubRestyle(UIViewController *sub, UIImage *backdrop) {
    UIView *v = sub.view, *c = v.superview;
    if (!v || !c) { ReuseDiagLog(@"search sub page: no container"); return; }
    @try {
        gReuseSearchSubVC = sub;
        gReuseSearchSubOYSet = NO;
        if (backdrop) {
            UIImageView *bd = [[UIImageView alloc] initWithImage:backdrop];
            bd.frame = c.bounds; bd.tag = kReuseTagSubBackdrop; bd.userInteractionEnabled = YES;
            [c insertSubview:bd belowSubview:v];
        }
        [gReuseSearchSubBg removeFromSuperview];
        UIVisualEffectView *bg = ReuseMakeGlassView(UIBlurEffectStyleSystemMaterial);
        bg.tag = kReuseTagSubGlass; bg.userInteractionEnabled = NO; bg.clipsToBounds = YES;
        bg.layer.cornerCurve = kCACornerCurveContinuous;
        [c insertSubview:bg belowSubview:v];
        gReuseSearchSubBg = bg;
        UINavigationController *sn = ReuseSearchFindNav(sub);
        ReuseSearchCardLayout(v, bg, sn.navigationBar, 6, &gReuseSearchSubOY, &gReuseSearchSubOYSet);
        ReuseSearchSheetClear(sub);
        ReuseSearchSwipeInstall(v);   // r17
        ReuseDiagLog([NSString stringWithFormat:@"search sub page card %@ frame=%@", NSStringFromClass([sub class]), NSStringFromCGRect(v.frame)]);
    } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"search sub page card fail %@", e.reason]); }
}
// r16：主面板顶栏不再缩放整行（r15 缩到约 0.76，三个控件大小不一、错位）。
// 微信的「取消」藏起来，右上角用我们自己的 48 点 ✕；搜索胶囊固定画在 ‹ 和 ✕ 之间（各空 12 点），
// 微信的输入框横向挪进胶囊里（右边离 ✕ 再空 8 点），竖直位置不动。
// r17：微信的「取消」每帧找一次（可能被重建、换了一个按钮），藏起来；按钮本身保留（✕ 关面板还是发它的点击）
static BOOL ReuseSearchIsCancelBtn(UIView *v) {
    if (![v isKindOfClass:[UIButton class]]) return NO;
    NSString *t = [(UIButton *)v titleForState:UIControlStateNormal] ?: ((UIButton *)v).titleLabel.text;
    return [t isEqualToString:@"取消"] || [t isEqualToString:@"Cancel"];
}
static void ReuseSearchHideCancelBtn(UIButton *b) {
    if (!b) return;
    if (b.alpha > 0.001) b.alpha = 0;
    if (!b.hidden) b.hidden = YES;
    if (b.userInteractionEnabled) b.userInteractionEnabled = NO;
}
void ReuseSearchHideCancel(UIViewController *vc) {
    UIView *v = vc.view;
    if (!v) return;
    UITextField *tf = ReuseFindTextField(v, 14);
    UIView *scope = tf ?: v;
    for (int lv = 0; lv < 4 && scope != v && scope.superview; lv++) scope = scope.superview;
    NSMutableArray *st = [NSMutableArray arrayWithObject:scope];
    int gd = 0;
    UIButton *found = nil;
    while (st.count && gd++ < 300) {
        UIView *x = st.lastObject; [st removeLastObject];
        if (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR17) continue;
        if ([x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;   // 列表里的不算
        if (ReuseSearchIsCancelBtn(x)) { found = (UIButton *)x; ReuseSearchHideCancelBtn(found); continue; }
        [st addObjectsFromArray:x.subviews];
    }
    if (found && found != gReuseSearchSheetCancel) {
        gReuseSearchSheetCancel = found;
        ReuseDiagLog(@"search sheet: cancel found by tick, hidden");
    }
    ReuseSearchHideCancelBtn(gReuseSearchSheetCancel);
}
// r20：主面板搜索栏进胶囊（重做）。r19 静态排查：
//  1) 只按 ReuseFindTextField（深度优先第一个 UITextField，含隐藏的）找输入框，不一定是 WCSearchController 搜索栏里那个 UISearchBarTextField；
//  2) gReuseSearchFitBusy 置 YES 后中途抛异常就永远不复位（调用方的 @try 接住了），之后每次都直接 return，整个挪动再也不跑；
//  3) 只改输入框和它父层的 frame：UISearchBar 自己（含 _UISearchBarSearchContainerView）在每次布局时按自己的 bounds 把输入框放回原生位置，
//     UISearchBar layoutSubviews 的 hook 在父层布局之后、容器布局之前跑，改完又被容器盖回；
//  4) 诊断只在第一次调用（常常是打开动画里、vc.view 带缩放时）记一次，很快被子页树挤掉。
// 改为：找 WCSearchController 的 UISearchBar（searchBar 属性 → 视图树里看得见的 UISearchBar），把 UISearchBar 自己的 frame 设成胶囊（换到它父层坐标），
// 输入框和中间各层容器铺满搜索栏 bounds（输入框四边缩 4）；UISearchBar / UISearchTextField layoutSubviews 后 + Ticker 每帧重做；藏掉原生搜索栏底（背景图、_UISearchBarBackground、模糊）。
// 找不到 UISearchBar 就走 r19 的老办法。每个早退都记 `search bar fit skip reason=`（每次打开每个原因一次）。
static char kReuseSearchFitLogKey, kReuseSearchFitSkipKey;
BOOL gReuseSearchFitBusy = NO;
static void ReuseSearchFitSkip(UIViewController *vc, NSString *reason) {
    if (!vc) return;
    NSMutableSet *done = objc_getAssociatedObject(vc, &kReuseSearchFitSkipKey);
    if (!done) { done = [NSMutableSet set]; objc_setAssociatedObject(vc, &kReuseSearchFitSkipKey, done, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if ([done containsObject:reason] || done.count > 12) return;
    [done addObject:reason];
    ReuseDiagLog([NSString stringWithFormat:@"search bar fit skip reason=%@", reason]);
}
// 主面板的 UISearchBar（以及它的输入框）
static UISearchBar *ReuseSearchMainBar(UIViewController *vc, UITextField **outTf) {
    UIView *v = vc.view;
    UISearchBar *bar = nil;
    @try {
        if ([vc respondsToSelector:NSSelectorFromString(@"searchBar")]) {
            id b = [vc valueForKey:@"searchBar"];
            if ([b isKindOfClass:[UISearchBar class]] && [(UIView *)b isDescendantOfView:v]) bar = b;
        }
    } @catch (__unused NSException *e) {}
    if (!bar) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:v];
        NSUInteger i = 0;
        while (i < q.count && i < 600) {
            UIView *x = q[i++];
            if (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR17) continue;
            if ([x isKindOfClass:[UISearchBar class]] && !x.hidden && x.alpha > 0.01) { bar = (UISearchBar *)x; break; }
            if ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UICollectionViewCell class]]) continue;
            [q addObjectsFromArray:x.subviews];
        }
    }
    UITextField *tf = nil;
    if (bar) {
        tf = bar.searchTextField;   // iOS 13+（目标 iOS 14）
        if (!tf || tf.hidden || tf.alpha < 0.01 || ![tf isDescendantOfView:bar]) {
            // 微信自己的 MMUISearchBar 可能藏了系统输入框、放了自己的：取看得见的那个
            UITextField *alt = nil;
            NSMutableArray *q2 = [NSMutableArray arrayWithObject:bar];
            NSUInteger j = 0;
            while (j < q2.count && j < 200) {
                UIView *x = q2[j++];
                if ([x isKindOfClass:[UITextField class]]) { if (!x.hidden && x.alpha > 0.01) { alt = (UITextField *)x; break; } continue; }
                [q2 addObjectsFromArray:x.subviews];
            }
            if (alt) tf = alt;
            else if (!tf || ![tf isDescendantOfView:bar]) tf = ReuseFindTextField(bar, 8);
        }
    }
    if (outTf) *outTf = tf;
    return bar;
}
// 搜索框：白色方块换成玻璃胶囊（和 ✕ 一样高）
UITextField *ReuseSearchMainField(UIViewController *vc) {
    UITextField *tf = nil;
    if (ReuseSearchMainBar(vc, &tf) && tf) return tf;
    return ReuseFindTextField(vc.view, 14);
}
// 原生搜索栏底：背景图、_UISearchBarBackground、大块模糊（我们的胶囊 9434 不碰，输入框里面不进）
static void ReuseSearchHideNativeBarBg(UISearchBar *bar, UITextField *tf) {
    if (bar.backgroundImage.size.width > 0 || !bar.backgroundImage) bar.backgroundImage = [UIImage new];
    if (bar.backgroundColor && CGColorGetAlpha(bar.backgroundColor.CGColor) > 0.01) bar.backgroundColor = [UIColor clearColor];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[bar, @0]];
    int gd = 0;
    while (st.count && gd++ < 120) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag >= kReuseTagSkipLo && x.tag <= kReuseTagSkipHiR17) continue;
        if (x == tf) continue;
        if (x != bar) {
            NSString *cn = NSStringFromClass([x class]);
            BOOL wide = x.bounds.size.width >= bar.bounds.size.width * 0.6;
            BOOL holdsTf = tf && [tf isDescendantOfView:x];
            if (!holdsTf && ([cn containsString:@"SearchBarBackground"] || [x isKindOfClass:[UIVisualEffectView class]] || (wide && [x isKindOfClass:[UIImageView class]]))) {
                if (!x.hidden) x.hidden = YES;
                continue;
            }
            if (wide && x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.01) x.backgroundColor = [UIColor clearColor];
        }
        if (d < 4) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
}
static void ReuseSearchFitLogNow(UIViewController *vc, NSString *when) {
    UIView *c = vc.view.superview;
    UITextField *tf = nil;
    UISearchBar *bar = ReuseSearchMainBar(vc, &tf);
    if (!c) { ReuseDiagLog([NSString stringWithFormat:@"search bar fit %@ no superview", when]); return; }
    UIView *cap = tf.superview ? [tf.superview viewWithTag:kReuseTagSearchFieldCap] : nil;
    CGFloat midY = tf ? CGRectGetMidY([tf convertRect:tf.bounds toView:c]) : 0;
    ReuseDiagLog([NSString stringWithFormat:@"search bar fit %@ tf=%@ bar=%@ cap=%@ want=%@ barCls=%@ tfCls=%@ sup=%@ fr=%d vcT=%d",
        when, tf ? NSStringFromCGRect([tf convertRect:tf.bounds toView:c]) : @"none", bar ? NSStringFromCGRect([bar convertRect:bar.bounds toView:c]) : @"none",
        cap ? NSStringFromCGRect([cap convertRect:cap.bounds toView:c]) : @"none", NSStringFromCGRect(ReuseSearchMainCapsuleRect(c, midY)),
        bar ? NSStringFromClass([bar class]) : @"none", tf ? NSStringFromClass([tf class]) : @"none", tf.superview ? NSStringFromClass([tf.superview class]) : @"none",
        tf.isFirstResponder, !CGAffineTransformIsIdentity(vc.view.transform)]);
}
// r19 的老办法（找不到 UISearchBar 时用）：输入框铺满胶囊内部，搜索栏容器横向也铺到胶囊
static void ReuseSearchSheetFitRowLegacy(UIViewController *vc, UITextField *tf) {
    UIView *v = vc.view, *c = v.superview;
    UIView *sup = tf.superview;
    CGRect tr = [tf convertRect:tf.bounds toView:c];
    CGRect cap = ReuseSearchMainCapsuleRect(c, CGRectGetMidY(tr));
    CGFloat th = MIN(tr.size.height, cap.size.height);
    CGRect want = CGRectMake(cap.origin.x + 4, CGRectGetMidY(cap) - th / 2.0, cap.size.width - 8, th);
    NSString *scn = NSStringFromClass([sup class]);
    if (sup != v && sup.superview && ([scn containsString:@"SearchContainer"] || [scn containsString:@"SearchField"] || [scn containsString:@"SearchBar"])) {
        CGRect so = ReuseOrigFrame(sup);
        CGRect sr = [sup.superview convertRect:so toView:c];
        BOOL fits = sr.origin.x <= want.origin.x + 0.5 && CGRectGetMaxX(sr) >= CGRectGetMaxX(want) - 0.5;
        if (!fits || sup.clipsToBounds) {
            CGRect nsr = CGRectMake(cap.origin.x, sr.origin.y, cap.size.width, sr.size.height);
            CGRect ns = [c convertRect:nsr toView:sup.superview];
            ns.origin.y = so.origin.y; ns.size.height = so.size.height;
            if (!ReuseRectNear(sup.frame, ns)) ReuseSetFrameKeep(sup, ns);
        }
    }
    CGRect ws = [c convertRect:want toView:sup];
    if (!ReuseRectNear(tf.frame, ws)) tf.frame = ws;
    UIView *up = sup;
    for (int lv = 0; lv < 3 && up && up != v; lv++, up = up.superview) if (up.clipsToBounds) up.clipsToBounds = NO;
}
void ReuseSearchSheetFitRow(UIViewController *vc) {
    if (!vc) return;
    if (ReuseSearchOwnActive(vc)) {   // r21：主面板用我们自己的搜索框：原生栏不挪，只保持透明 / 不接触摸
        @try { ReuseSearchOwnHideNative(vc); } @catch (__unused NSException *e) {}
        return;
    }
    UIView *v = vc.view, *c = v.superview;
    if (!c) { ReuseSearchFitSkip(vc, @"no superview"); return; }
    if (gReuseSearchFitBusy) return;   // 自己改 frame 引起的重入（不记）
    UITextField *tf = nil;
    UISearchBar *bar = ReuseSearchMainBar(vc, &tf);
    if (!bar) tf = ReuseFindTextField(v, 14);
    if (!tf) { ReuseSearchFitSkip(vc, bar ? @"bar without text field" : @"no text field"); return; }
    if (!tf.superview) { ReuseSearchFitSkip(vc, @"text field without superview"); return; }
    gReuseSearchFitBusy = YES;
    @try {
        UIButton *btn = gReuseSearchSheetCancel;
        if (btn) { if (btn.alpha > 0.001) btn.alpha = 0; if (btn.userInteractionEnabled) btn.userInteractionEnabled = NO; }
        // r15 留下的整行收窄/缩放撤掉
        UIView *row = tf.superview;
        for (int lv = 0; lv < 5 && row && row != v; lv++, row = row.superview) {
            if (!CGAffineTransformIsIdentity(row.transform)) row.transform = CGAffineTransformIdentity;
        }
        if (!bar || !bar.superview) {
            ReuseSearchFitSkip(vc, bar ? @"bar without superview, legacy" : @"no UISearchBar, legacy");
            ReuseSearchSheetFitRowLegacy(vc, tf);
        } else {
            // 1) 搜索栏自己 = 胶囊（竖直中线保持搜索栏现在的中线）
            CGRect br = [bar convertRect:bar.bounds toView:c];
            CGRect cap = ReuseSearchMainCapsuleRect(c, CGRectGetMidY(br));
            CGRect bw = [c convertRect:cap toView:bar.superview];
            if (!ReuseRectNear(bar.frame, bw)) bar.frame = bw;
            if (bar.clipsToBounds) bar.clipsToBounds = NO;
            // 2) 输入框和搜索栏之间的各层容器铺满搜索栏
            NSMutableArray *mids = [NSMutableArray array];
            for (UIView *x = tf.superview; x && x != bar; x = x.superview) [mids addObject:x];
            for (UIView *x in [mids reverseObjectEnumerator]) {
                if (!x.superview) continue;
                CGRect wf = [bar convertRect:bar.bounds toView:x.superview];
                if (!CGAffineTransformIsIdentity(x.transform)) x.transform = CGAffineTransformIdentity;
                if (!ReuseRectNear(x.frame, wf)) x.frame = wf;
                if (x.clipsToBounds) x.clipsToBounds = NO;
            }
            // 3) 输入框 = 搜索栏 bounds 四边缩 4
            CGRect tw = [bar convertRect:CGRectInset(bar.bounds, 4, 4) toView:tf.superview];
            if (!ReuseRectNear(tf.frame, tw)) tf.frame = tw;
            // 4) 原生搜索栏底藏掉
            ReuseSearchHideNativeBarBg(bar, tf);
        }
    } @catch (NSException *e) {
        ReuseSearchFitSkip(vc, [NSString stringWithFormat:@"exception %@", e.name]);
    } @finally {
        gReuseSearchFitBusy = NO;
    }
    if (!objc_getAssociatedObject(vc, &kReuseSearchFitLogKey)) {
        objc_setAssociatedObject(vc, &kReuseSearchFitLogKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ReuseSearchFitLogNow(vc, @"open");
        __weak UIViewController *wvc = vc;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *sv = wvc;
            if (sv && sv == gReuseSearchSheetVC) { @try { ReuseSearchFitLogNow(sv, @"+1s"); } @catch (__unused NSException *e) {} }
        });
    }
}
