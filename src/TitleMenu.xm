// WCGlow · TitleMenu
// 0.1-2x 第 8 项：新开关「长按标题菜单」tag 79（WCGlowTitleMenu，默认关，消息功能组 @我提示下面）。
//   聊天页玻璃标题胶囊（ChatGlass 的 titlePill）上挂一个长按（0.45 秒，开关关着 = 手势不开始，点按照旧）；
//   长按 → 轻触觉 + 胶囊下面弹一块液态玻璃菜单（tag 9506，点外面收起）：修改备注 / 修改我的群昵称（只群聊）/ 置顶聊天（已置顶 = 取消置顶）。
// 0.1-3a 第 3 项：菜单项真的做事（以前只 toast「下个版本接入」）。用设备诊断 `title menu api` 证实过的方法：
//   ChatRoomInfoViewController -showRemarkEdit、-onTopSession:(BOOL)；ContactSettingViewController -opEditRemarkName；
//   聊天页右上「…」= WCGChatFireMore（玻璃浮层 more 同一条路，`chat glass overlay … more={… cv=MMBarItemCustomView}`）。
//   点菜单项 → 记下待办（动作 + 会话 + 聊天页 + 导航，5 秒内有效）→ 点微信的「…」→ 每 0.12 秒看导航最上面的页面（转场结束、在窗口里、不是聊天页本身），
//   ChatRoomInfoViewController viewDidAppear:（钩子，第一次用菜单时装）也马上看一次：
//   - 修改备注：页面有 opEditRemarkName → 调；群聊且有 showRemarkEdit → 调；否则找文字含「备注」的行 → 表格 delegate tableView:didSelectRowAtIndexPath:
//     （单聊：资料页「设置备注和标签」→ 推出 ContactSettingViewController → opEditRemarkName）；单聊详情页没有这一行 → 点页面里第一个联系人头像
//     （MMHeadImageView 所在的 collection / table 行走 delegate didSelect，否则往上 ≤4 层的控件 sendActions / 点按手势）进资料页，再接着找。
//   - 修改我的群昵称：找「我在本群的昵称」/「我在群里的昵称」行 → didSelect。
//   - 置顶聊天：找「置顶聊天」行里的 UISwitch → setOn:!isOn animated:YES + sendActions(ValueChanged)（没开关 = onTopSession:!当前）→ 0.3 秒后 pop 回聊天页。
//   找行：先 visibleCells（行里 ≤4 层的 UILabel 文字 / 行的 textLabel / accessibilityLabel，≤20 字），没有 → 从表格顶起按一屏一屏 setContentOffset + layoutIfNeeded 再看
//     （不直接调 dataSource cellForRow，免得同一行出两次队的异常），找到滚到中间。
//   成功 / 5 秒到了清掉待办；每次动作记一行 `title menu act=<remark|nickname|top> ok=<0|1> via=<…>`。
//   置顶状态：我们拨过的、或打开过群聊详情页时看见的「置顶聊天」开关，按会话记在内存里（菜单项字跟着变；不知道 = 「置顶聊天」）。
#import "WCG.h"

static BOOL WCGTitleMenuRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyTitleMenu]; }
BOOL WCGTitleMenuEnabled(void) { WCG_PREF_CACHED(BOOL, WCGTitleMenuRead()); }

// ---------------- 待办 ----------------
static NSString *gTMAct = nil, *gTMRoom = nil, *gTMVia = nil;   // gTMVia：已点过的行（还在等下一页）
static __weak UIViewController *gTMChat = nil, *gTMTapped = nil, *gTMScanned = nil;
static int gTMScanN = 0;                 // 对 gTMScanned 这页翻页找过几次（≤2，间隔 ≥1 秒）
static CFTimeInterval gTMScanAt = 0;
static __weak UINavigationController *gTMNav = nil;
static CFTimeInterval gTMDeadline = 0;
static NSUInteger gTMNavN = 0;           // 开始时导航里的页数：只处理之后推进来的页（不会在聊天页自己的消息表格里找）
static BOOL gTMAvatarTapped = NO;
static NSMutableDictionary<NSString *, NSNumber *> *gTMTopState = nil;   // 会话 → 置顶（YES / NO）

static void WCGTMDone(BOOL ok, NSString *via) {
    if (!gTMAct) return;
    WCGDiagLog([NSString stringWithFormat:@"title menu act=%@ ok=%d via=%@", gTMAct, ok, via ?: @"-"]);
    gTMAct = nil; gTMRoom = nil; gTMVia = nil; gTMChat = nil; gTMTapped = nil; gTMScanned = nil; gTMScanN = 0; gTMNav = nil; gTMAvatarTapped = NO;
}
static void WCGTMSetTop(NSString *room, BOOL on) {
    if (!room.length) return;
    if (!gTMTopState) gTMTopState = [NSMutableDictionary dictionary];
    gTMTopState[room] = @(on);
}
static UITableView *WCGTMTable(UIViewController *vc) {
    UIView *root = vc.view;
    UITableView *best = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[root, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 500) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.hidden || x.alpha < 0.01) continue;
        if ([x isKindOfClass:[UITableView class]]) {
            if (!best || x.bounds.size.height * x.bounds.size.width > best.bounds.size.height * best.bounds.size.width) best = (UITableView *)x;
            continue;
        }
        if (d < 6) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    return best;
}
static BOOL WCGTMCellHas(UITableViewCell *cell, NSArray<NSString *> *kws) {
    NSMutableArray *texts = [NSMutableArray array];
    if (cell.accessibilityLabel.length) [texts addObject:cell.accessibilityLabel];
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.hidden) continue;
        if ([x isKindOfClass:[UILabel class]]) { NSString *t = ((UILabel *)x).text ?: ((UILabel *)x).attributedText.string; if (t.length) [texts addObject:t]; continue; }
        if (d < 4) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    for (NSString *t in texts) {
        if (t.length > 20) continue;
        for (NSString *k in kws) if ([t containsString:k]) return YES;
    }
    return NO;
}
// 找文字含 kws 的行（看得见的先；没有就一屏一屏往下翻）；找到滚到看得见
static UITableViewCell *WCGTMFindCell(UITableView *tv, NSArray<NSString *> *kws, NSIndexPath **ipOut, NSString **how, BOOL allowScroll) {
    for (UITableViewCell *c in tv.visibleCells) {
        if (!WCGTMCellHas(c, kws)) continue;
        if (ipOut) *ipOut = [tv indexPathForCell:c];
        if (how) *how = @"visible";
        return c;
    }
    if (!allowScroll) return nil;
    CGFloat top = -tv.adjustedContentInset.top, h = MAX(tv.bounds.size.height - tv.adjustedContentInset.top - tv.adjustedContentInset.bottom, 120);
    CGFloat maxY = MAX(top, tv.contentSize.height + tv.adjustedContentInset.bottom - tv.bounds.size.height);
    CGPoint saved = tv.contentOffset;
    for (CGFloat y = top; y <= maxY + 0.5; ) {
        [tv setContentOffset:CGPointMake(tv.contentOffset.x, y) animated:NO];
        [tv layoutIfNeeded];
        for (UITableViewCell *c in tv.visibleCells) {
            if (!WCGTMCellHas(c, kws)) continue;
            NSIndexPath *ip = [tv indexPathForCell:c];
            UITableViewCell *hit = c;
            if (ip) { [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:NO]; [tv layoutIfNeeded]; hit = [tv cellForRowAtIndexPath:ip] ?: c; }
            if (ipOut) *ipOut = ip;
            if (how) *how = @"scroll";
            return hit;
        }
        if (y >= maxY) break;
        y = MIN(maxY, y + h * 0.8);
    }
    [tv setContentOffset:saved animated:NO];
    return nil;
}
static BOOL WCGTMSelect(UITableView *tv, NSIndexPath *ip) {
    id<UITableViewDelegate> d = tv.delegate;
    if (!ip || ![d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) return NO;
    [d tableView:tv didSelectRowAtIndexPath:ip];
    return YES;
}
static UISwitch *WCGTMSwitchIn(UIView *cell) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:cell];
    NSUInteger i = 0;
    while (i < q.count && i < 120) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UISwitch class]]) return (UISwitch *)x;
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
// 单聊详情页：点第一个联系人头像进资料页
static NSString *WCGTMTapAvatar(UIViewController *vc) {
    Class hc = NSClassFromString(@"MMHeadImageView");
    if (!hc) return nil;
    UIView *av = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:vc.view];
    NSUInteger i = 0;
    while (i < q.count && i < 800 && !av) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01) continue;
        if ([x isKindOfClass:hc] && x.window && x.bounds.size.width >= 24) { av = x; break; }
        [q addObjectsFromArray:x.subviews];
    }
    if (!av) return nil;
    for (UIView *y = av.superview; y; y = y.superview) {
        if ([y isKindOfClass:[UICollectionViewCell class]]) {
            UIView *cvv = y.superview;
            while (cvv && ![cvv isKindOfClass:[UICollectionView class]]) cvv = cvv.superview;
            UICollectionView *cv = (UICollectionView *)cvv;
            NSIndexPath *ip = cv ? [cv indexPathForCell:(UICollectionViewCell *)y] : nil;
            if (ip && [cv.delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) { [cv.delegate collectionView:cv didSelectItemAtIndexPath:ip]; return @"avatar:collection"; }
            break;
        }
        if ([y isKindOfClass:[UITableViewCell class]]) {
            UIView *tvv = y.superview;
            while (tvv && ![tvv isKindOfClass:[UITableView class]]) tvv = tvv.superview;
            UITableView *tv = (UITableView *)tvv;
            NSIndexPath *ip = tv ? [tv indexPathForCell:(UITableViewCell *)y] : nil;
            if (ip && WCGTMSelect(tv, ip)) return @"avatar:table";
            break;
        }
        if (y == vc.view) break;
    }
    int k = 0;
    for (UIView *y = av; y && y != vc.view && k < 5; y = y.superview, k++) {
        if ([y isKindOfClass:[UIControl class]] && ((UIControl *)y).allTargets.count) { [(UIControl *)y sendActionsForControlEvents:UIControlEventTouchUpInside]; return [NSString stringWithFormat:@"avatar:ctl:%@", NSStringFromClass([y class])]; }
        for (UIGestureRecognizer *g in y.gestureRecognizers) {
            if ([g isKindOfClass:[UITapGestureRecognizer class]] && g.enabled && WCGGRFireTargets(g)) return [NSString stringWithFormat:@"avatar:gr:%@", NSStringFromClass([y class])];
        }
    }
    return nil;
}
// 这页还能不能翻页找（每页最多 2 次、间隔 ≥ 1 秒；其余只看看得见的行）
static BOOL WCGTMMayScroll(UIViewController *top) {
    CFTimeInterval now = CACurrentMediaTime();
    if (gTMScanned != top) { gTMScanned = top; gTMScanN = 0; }
    if (gTMScanN >= 2 || (gTMScanN > 0 && now - gTMScanAt < 1.0)) return NO;
    gTMScanN++; gTMScanAt = now;
    return YES;
}
// 对当前最上面的页面做一步：1 = 做完（成功 / 失败都已记），0 = 等下一页 / 下一次
static int WCGTMRunOn(UIViewController *top) {
    NSString *act = gTMAct;
    BOOL group = [gTMRoom hasSuffix:@"@chatroom"];
    UITableView *tv = WCGTMTable(top);
    NSString *cls = NSStringFromClass([top class]);
    if ([act isEqualToString:@"remark"]) {
        if ([top respondsToSelector:@selector(opEditRemarkName)]) { [(id)top performSelector:@selector(opEditRemarkName)]; WCGTMDone(YES, [cls stringByAppendingString:@".opEditRemarkName"]); return 1; }
        if (group && [top respondsToSelector:@selector(showRemarkEdit)]) { [(id)top performSelector:@selector(showRemarkEdit)]; WCGTMDone(YES, [cls stringByAppendingString:@".showRemarkEdit"]); return 1; }
        if (gTMTapped == top) return 0;   // 点过这页的行 / 头像，等它推出下一页
        NSIndexPath *ip = nil; NSString *how = nil;
        UITableViewCell *c = tv ? WCGTMFindCell(tv, @[@"备注"], &ip, &how, WCGTMMayScroll(top)) : nil;
        if (c && WCGTMSelect(tv, ip)) { gTMTapped = top; gTMVia = [NSString stringWithFormat:@"%@.cell(备注,%@)", cls, how]; return 0; }
        if (!group && !gTMAvatarTapped) {
            NSString *v = WCGTMTapAvatar(top);
            if (v) { gTMAvatarTapped = YES; gTMTapped = top; gTMVia = [NSString stringWithFormat:@"%@.%@", cls, v]; return 0; }
        }
        return 0;
    }
    if ([act isEqualToString:@"nickname"]) {
        if (!tv) return 0;
        NSIndexPath *ip = nil; NSString *how = nil;
        UITableViewCell *c = WCGTMFindCell(tv, @[@"我在本群的昵称", @"我在群里的昵称"], &ip, &how, WCGTMMayScroll(top));
        if (!c) return 0;
        BOOL ok = WCGTMSelect(tv, ip);
        WCGTMDone(ok, [NSString stringWithFormat:@"%@.cell(%@)%@", cls, how, ok ? @"" : @"!nodelegate"]);
        return 1;
    }
    if ([act isEqualToString:@"top"]) {
        if (!tv) return 0;
        NSIndexPath *ip = nil; NSString *how = nil;
        UITableViewCell *c = WCGTMFindCell(tv, @[@"置顶聊天"], &ip, &how, WCGTMMayScroll(top));
        if (!c) return 0;
        UISwitch *sw = WCGTMSwitchIn(c);
        NSString *via = nil;
        BOOL ok = NO;
        if (sw) {
            BOOL now = !sw.isOn;
            [sw setOn:now animated:YES];
            [sw sendActionsForControlEvents:UIControlEventValueChanged];
            WCGTMSetTop(gTMRoom, now);
            ok = YES; via = [NSString stringWithFormat:@"%@.switch(%@)->%d", cls, how, now];
        } else if ([top respondsToSelector:@selector(onTopSession:)]) {
            BOOL now = ![gTMTopState[gTMRoom ?: @""] boolValue];
            ((void (*)(id, SEL, BOOL))objc_msgSend)(top, @selector(onTopSession:), now);
            WCGTMSetTop(gTMRoom, now);
            ok = YES; via = [NSString stringWithFormat:@"%@.onTopSession:%d", cls, now];
        } else via = [cls stringByAppendingString:@".noswitch"];
        UIViewController *chat = gTMChat;
        UINavigationController *nav = gTMNav;
        WCGTMDone(ok, via);
        if (ok && chat && nav) {
            __weak UIViewController *wc = chat, *wt = top;
            __weak UINavigationController *wn = nav;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                @try {
                    UINavigationController *n = wn; UIViewController *cv = wc;
                    if (n && cv && n.topViewController == wt && !wt.presentedViewController && [n.viewControllers containsObject:cv]) [n popToViewController:cv animated:YES];
                } @catch (__unused NSException *e) {}
            });
        }
        return 1;
    }
    WCGTMDone(NO, @"unknown");
    return 1;
}
static void WCGTMPoll(BOOL chain) {
    if (!gTMAct) return;
    if (CACurrentMediaTime() > gTMDeadline) {
        if (gTMVia) WCGTMDone(YES, [gTMVia stringByAppendingString:@"(stay)"]);   // 点了行但没推新页（编辑框直接弹在这页）
        else WCGTMDone(NO, [NSString stringWithFormat:@"timeout top=%@", gTMNav.topViewController ? NSStringFromClass([gTMNav.topViewController class]) : @"-"]);
        return;
    }
    UINavigationController *nav = gTMNav;
    UIViewController *top = nav.topViewController;
    BOOL ready = top && top != gTMChat && nav.viewControllers.count > gTMNavN && !nav.transitionCoordinator && top.isViewLoaded && top.view.window && !top.presentedViewController;
    if (ready) {
        int r = 0;
        @try { r = WCGTMRunOn(top); } @catch (NSException *e) { WCGTMDone(NO, [NSString stringWithFormat:@"EXC %@", e.reason]); r = 1; }
        if (r) return;
    }
    if (chain) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGTMPoll(YES); });
}
// ChatRoomInfoViewController viewDidAppear:：有待办马上做；顺便看一眼「置顶聊天」开关记状态（只看看得见的行，不翻）
static IMP gTMOrigInfoAppear = NULL;
static void WCGTMInfoAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    if (gTMOrigInfoAppear) ((void (*)(id, SEL, BOOL))gTMOrigInfoAppear)(self, _cmd, animated);
    if (!WCGTitleMenuEnabled()) return;
    @try {
        UINavigationController *nav = self.navigationController;
        NSArray *vcs = nav.viewControllers;
        NSUInteger idx = [vcs indexOfObject:self];
        UIViewController *prev = (idx != NSNotFound && idx > 0) ? vcs[idx - 1] : nil;
        Class bc = WCGClsBaseMsgVC();
        if (prev && bc && [prev isKindOfClass:bc]) {
            NSString *room = WCGSortChatNameForVC(prev);
            UITableView *tv = WCGTMTable(self);
            for (UITableViewCell *c in tv.visibleCells) {
                if (!WCGTMCellHas(c, @[@"置顶聊天"])) continue;
                UISwitch *sw = WCGTMSwitchIn(c);
                if (sw && !(gTMAct && [gTMAct isEqualToString:@"top"])) WCGTMSetTop(room, sw.isOn);
                break;
            }
        }
        if (gTMAct) WCGTMPoll(NO);   // 只做一步；0.12 秒那条链照旧在跑
    } @catch (__unused NSException *e) {}
}
static void WCGTMInstallHooks(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    Class c = NSClassFromString(@"ChatRoomInfoViewController");
    NSString *how = nil;
    if (c) gTMOrigInfoAppear = WCGHookOwnOrAdd(c, @selector(viewDidAppear:), (IMP)WCGTMInfoAppear, &how);
    if (!gTMOrigInfoAppear) WCGDiagLog([NSString stringWithFormat:@"title menu hook fail cls=%@ how=%@", c ? @"ChatRoomInfoViewController" : @"(none)", how ?: @"-"]);
}
static void WCGTMStart(NSString *act, UIViewController *chat, NSString *room) {
    if (gTMAct) WCGTMDone(NO, @"superseded");
    WCGTMInstallHooks();
    UINavigationController *nav = chat.navigationController;
    if (!chat || !nav) { gTMAct = act; WCGTMDone(NO, @"nonav"); WCGShowToast(@"没找到聊天页导航"); return; }
    gTMAct = act; gTMRoom = room; gTMChat = chat; gTMNav = nav; gTMVia = nil; gTMTapped = nil; gTMAvatarTapped = NO;
    gTMDeadline = CACurrentMediaTime() + 5.0;
    gTMNavN = nav.viewControllers.count;
    NSString *via = WCGChatFireMore(chat);
    if (!via) { WCGTMDone(NO, @"nomore"); WCGShowToast(@"没找到右上角「…」"); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGTMPoll(YES); });
}

@interface WCGTitleMenuCtl : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@property (nonatomic, weak) UIView *overlay;
@property (nonatomic, copy) NSString *room;
@property (nonatomic, weak) UIViewController *chat;
@end
static char kWCGTitleMenuLPKey;   // 胶囊上：长按手势
static char kWCGTitleMenuVCKey;   // 胶囊上：WCGWeakBox（view = 聊天页视图）

@implementation WCGTitleMenuCtl
+ (instancetype)shared { static WCGTitleMenuCtl *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGTitleMenuCtl new]; }); return s; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { return WCGTitleMenuEnabled(); }
- (void)dismiss {
    UIView *ov = self.overlay;
    self.overlay = nil;
    if (!ov) return;
    [UIView animateWithDuration:0.18 animations:^{ ov.alpha = 0; } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
}
- (void)itemTap:(UIButton *)b {
    NSString *item = b.accessibilityIdentifier ?: @"?";
    UIViewController *chat = self.chat;
    NSString *room = self.room;
    [self dismiss];
    @try { WCGTMStart(item, chat, room); } @catch (NSException *e) { WCGTMDone(NO, [NSString stringWithFormat:@"EXC %@", e.reason]); }
}
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || !WCGTitleMenuEnabled()) return;
    @try {
        UIView *pill = g.view;
        WCGWeakBox *box = objc_getAssociatedObject(pill, &kWCGTitleMenuVCKey);
        UIView *root = box.view;
        UIResponder *r = root.nextResponder;
        UIViewController *vc = [r isKindOfClass:[UIViewController class]] ? (UIViewController *)r : nil;
        if (!root || !pill.window || !vc) return;
        [self dismiss];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        NSString *room = nil;
        @try { room = WCGSortChatNameForVC(vc); } @catch (__unused NSException *e) { room = nil; }
        self.room = room;
        self.chat = vc;
        BOOL group = [room hasSuffix:@"@chatroom"];
        UIView *ov = [[UIView alloc] initWithFrame:root.bounds];
        ov.tag = kWCGTagTitleMenu;
        ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        ov.backgroundColor = [UIColor clearColor];
        UIButton *bgBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        bgBtn.frame = ov.bounds;
        bgBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [bgBtn addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [ov addSubview:bgBtn];
        NSMutableArray *items = [NSMutableArray arrayWithObject:@[@"remark", @"修改备注", @"pencil"]];
        if (group) [items addObject:@[@"nickname", @"修改我的群昵称", @"person.text.rectangle"]];
        BOOL topOn = room.length && [gTMTopState[room] boolValue];   // 0.1-3a：知道已置顶 = 取消置顶
        [items addObject:topOn ? @[@"top", @"取消置顶", @"pin.slash"] : @[@"top", @"置顶聊天", @"pin"]];
        const CGFloat rowH = 48, W = 220;
        CGRect pf = [pill convertRect:pill.bounds toView:root];
        CGFloat x = round(MIN(MAX(12, CGRectGetMidX(pf) - W / 2.0), root.bounds.size.width - 12 - W));
        CGRect mf = CGRectMake(x, CGRectGetMaxY(pf) + 8, W, rowH * items.count);
        UIVisualEffectView *panel = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        panel.frame = mf;
        panel.clipsToBounds = YES;
        panel.layer.cornerRadius = 20;
        panel.layer.cornerCurve = kCACornerCurveContinuous;
        [ov addSubview:panel];
        for (NSUInteger i = 0; i < items.count; i++) {
            NSArray *it = items[i];
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            b.frame = CGRectMake(0, rowH * i, W, rowH);
            b.accessibilityIdentifier = it[0];
            b.tintColor = [UIColor labelColor];
            [b setTitle:[@"  " stringByAppendingString:it[1]] forState:UIControlStateNormal];
            [b setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:16];
            [b setImage:[UIImage systemImageNamed:it[2]] forState:UIControlStateNormal];
            b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
            b.contentEdgeInsets = UIEdgeInsetsMake(0, 18, 0, 12);
            [b addTarget:self action:@selector(itemTap:) forControlEvents:UIControlEventTouchUpInside];
            [panel.contentView addSubview:b];
            if (i > 0) {
                UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(18, rowH * i, W - 36, 0.5)];
                sep.backgroundColor = [UIColor separatorColor];
                sep.userInteractionEnabled = NO;
                [panel.contentView addSubview:sep];
            }
        }
        ov.alpha = 0;
        [root addSubview:ov];
        panel.transform = CGAffineTransformMakeScale(0.9, 0.9);
        [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{ ov.alpha = 1; panel.transform = CGAffineTransformIdentity; } completion:nil];
        self.overlay = ov;
        static int on = 0;
        if (on++ < 20) WCGDiagLog([NSString stringWithFormat:@"title menu show room=%@ items=%lu", room ?: @"-", (unsigned long)items.count]);
    } @catch (__unused NSException *e) {}
}
@end

// ChatGlass 建标题胶囊时调：挂一次长按（开关关着手势不开始）
void WCGTitleMenuAttach(UIView *pill, UIViewController *vc) {
    if (!pill || !vc) return;
    WCGWeakBox *box = objc_getAssociatedObject(pill, &kWCGTitleMenuVCKey);
    if (!box) { box = [WCGWeakBox new]; objc_setAssociatedObject(pill, &kWCGTitleMenuVCKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    box.view = vc.view;
    if (objc_getAssociatedObject(pill, &kWCGTitleMenuLPKey)) return;
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[WCGTitleMenuCtl shared] action:@selector(onLongPress:)];
    lp.minimumPressDuration = 0.45;
    lp.delegate = [WCGTitleMenuCtl shared];
    [pill addGestureRecognizer:lp];
    objc_setAssociatedObject(pill, &kWCGTitleMenuLPKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
