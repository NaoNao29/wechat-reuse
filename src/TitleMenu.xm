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
// 0.1-4 第 2 项：「修改我的群昵称」改叫「我的昵称」；三项都改成无感：
//   点菜单项 → 窗口最上面盖一张当前样子的静态截图（tag 9509，挡触摸）→ 同 0.1-3a 的路在截图下面走（push 一律不带动画：UIKitHooks 的 push 钩子看 WCGTitleMenuQuietNav）；
//   - 修改备注 / 我的昵称：走到微信自己的编辑页（opEditRemarkName / showRemarkEdit / 「备注」行 /「我在本群的昵称」行，之后叫「已触发编辑」），
//     在新推进来 / 弹出来的页面里找第一个能编辑的 UITextField / UITextView（不算搜索栏里的；UIAlertController 用它的 textFields）读出现在的值，
//     截图上面弹我们自己的液态玻璃输入框（tag 9510，预填现在的值）；确定 → 把字填进微信的输入框（delegate shouldChange… / text / EditingChanged / 文字变了通知 / textViewDidChange:），
//     0.15 秒后点微信的保存（右上角 UIBarButtonItem：customView 里的控件 sendActions / target-action；没有就找页面里文字是 完成 / 保存 / 确定 的按钮；再没有 textFieldShouldReturn:），
//     等编辑页自己退掉（≤3.5 秒）→ 不带动画 popToViewController 回聊天页 → 拿掉截图 → toast「已修改」；任何一步不行 → 回聊天页、拿掉截图、toast 失败原因。
//     无感期间微信的输入框抢不到焦点（UITextField / UITextView becomeFirstResponder 钩子看 WCGTitleMenuBlocksFocus），键盘不会闪。
//     微信用系统 UIAlertController 让输入（没法公开地点它的按钮）→ 把字预填进去、拿掉截图留给用户点（why=native-alert）。
//     诊断 `title edit act=remark|nickname ok=0|1 via=… why=…`。
//   - 置顶聊天：截图下面拨「置顶聊天」开关（或 onTopSession:），马上不带动画回聊天页，toast「已置顶」/「已取消置顶」。诊断 `title menu act=top ok= via=`。
//   第一次弹菜单时一次性记 `title api dump`：仓库里已经引用过的联系人 / 群 / 会话管理类上名字含 remark / DisplayName / NickName / Top 的方法名（class_copyMethodList，只读名字，不调用）。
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
// 0.1-4：无感
static UIView *gTMCover = nil;           // 窗口最上面的截图（强引用）
static UIView *gTMAlert = nil;           // 我们的输入框弹窗
static int gTMStage = 0;                 // 0 走到编辑页 / 1 已触发编辑、找输入框 / 2 弹窗等用户 / 3 保存中
static __weak UIViewController *gTMEditVC = nil;
static __weak UIView *gTMField = nil;
static NSString *gTMOldText = nil;
static NSUInteger gTMGen = 0;
static BOOL gTMOpCalled = NO;          // 这次流程调过 opEditRemarkName / showRemarkEdit
// 0.1-4b 第 2b 项：确定后乐观更新
static CFTimeInterval gTMT0 = 0;       // 点「确定」的时刻（ms 从这里算）
static NSString *gTMTitleBefore = nil; // 乐观换标题前那个标签的字（失败换回）
static BOOL gTMToastShown = NO;        // 已经乐观地 toast「已修改」

BOOL WCGTitleMenuQuietNav(void) { return gTMCover != nil && gTMStage < 2; }
static BOOL WCGTMIsOurs(UIView *v) {
    for (UIView *x = v; x; x = x.superview) if (x.tag == kWCGTagTitleAlert) return YES;
    return NO;
}
BOOL WCGTitleMenuBlocksFocus(UIView *v) { return gTMCover != nil && v && !WCGTMIsOurs(v); }

static void WCGTMCoverBringFront(void) {
    UIView *c = gTMCover;
    UIWindow *w = c.window;
    if (!w) return;
    // 0.1-4b：截图上面只留我们的弹窗（含正在收起的）和我们的 toast
    NSUInteger ci = [w.subviews indexOfObject:c];
    BOOL needs = NO;
    for (NSUInteger i = ci + 1; i < w.subviews.count; i++) { NSInteger t = w.subviews[i].tag; if (t != kWCGTagTitleAlert && t != kWCGTagOwnToast) { needs = YES; break; } }
    if (needs) {
        [w bringSubviewToFront:c];
        for (UIView *x in [w.subviews copy]) if (x != c && (x.tag == kWCGTagTitleAlert || x.tag == kWCGTagOwnToast)) [w bringSubviewToFront:x];
    }
}
static void WCGTMCoverOn(UIViewController *chat) {
    UIWindow *w = chat.view.window;
    if (!w || gTMCover) return;
    UIImageView *iv = WCGStaticSnapshot(w, nil);
    if (!iv) return;
    iv.frame = w.bounds;
    iv.tag = kWCGTagTitleCover;
    iv.userInteractionEnabled = YES;   // 挡触摸
    [w addSubview:iv];
    gTMCover = iv;
}
static void WCGTMCoverOff(void) {
    UIView *a = gTMAlert, *c = gTMCover;
    gTMAlert = nil; gTMCover = nil;
    [a endEditing:YES];
    [a removeFromSuperview];
    if (c) dispatch_async(dispatch_get_main_queue(), ^{ [c removeFromSuperview]; });   // 这一轮回聊天页的布局先画到截图下面
}
static void WCGTMBackToChat(void) {
    UINavigationController *nav = gTMNav;
    UIViewController *chat = gTMChat;
    if (!nav || !chat || ![nav.viewControllers containsObject:chat]) return;
    @try {
        [UIView performWithoutAnimation:^{
            if (nav.presentedViewController && ![nav.presentedViewController isKindOfClass:[UIAlertController class]]) [nav dismissViewControllerAnimated:NO completion:nil];
            if (nav.topViewController != chat) [nav popToViewController:chat animated:NO];
            [nav.view layoutIfNeeded];
        }];
    } @catch (__unused NSException *e) {}
}
// 收尾：记一行；回聊天页（back）；拿掉截图 / 弹窗；toast
static void WCGTMFinish(BOOL ok, NSString *via, NSString *why, BOOL back, NSString *toast) {
    if (!gTMAct) { WCGTMCoverOff(); return; }
    NSString *act = gTMAct;
    if ([act isEqualToString:@"top"]) WCGDiagLog([NSString stringWithFormat:@"title menu act=top ok=%d via=%@%@", ok, via ?: @"-", why.length ? [@" why=" stringByAppendingString:why] : @""]);
    else WCGDiagLog([NSString stringWithFormat:@"title edit ok=%d ms=%.0f act=%@ via=%@ why=%@", ok, gTMT0 > 0 ? (CACurrentMediaTime() - gTMT0) * 1000.0 : -1.0, act, via ?: @"-", why ?: @"-"]);   // 0.1-4b：ms = 点确定到收尾
    UIViewController *chatForTitle = gTMChat;
    if (back) WCGTMBackToChat();
    WCGTMCoverOff();
    if (!ok && gTMTitleBefore && chatForTitle) { @try { WCGChatGlassTitleSet(chatForTitle, nil, gTMTitleBefore); } @catch (__unused NSException *e) {} }   // 0.1-4b：乐观换的标题换回去
    if (ok && gTMToastShown) toast = nil;   // 已经乐观地 toast 过
    gTMT0 = 0; gTMTitleBefore = nil; gTMToastShown = NO;
    gTMAct = nil; gTMRoom = nil; gTMVia = nil; gTMChat = nil; gTMTapped = nil; gTMScanned = nil; gTMScanN = 0; gTMNav = nil; gTMAvatarTapped = NO;
    gTMStage = 0; gTMEditVC = nil; gTMField = nil; gTMOldText = nil; gTMOpCalled = NO; gTMGen++;
    if (toast.length) WCGShowToast(toast);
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

// ---------------- 0.1-4：编辑页里的输入框 / 保存 ----------------
static BOOL WCGTMInSearchBar(UIView *v) {
    for (UIView *x = v.superview; x; x = x.superview) if ([x isKindOfClass:[UISearchBar class]]) return YES;
    return NO;
}
static BOOL WCGTMEditable(UIView *x) {
    if (x.hidden || x.alpha < 0.01 || !x.window || !x.userInteractionEnabled) return NO;
    if ([x isKindOfClass:[UITextField class]]) return ((UITextField *)x).enabled && !WCGTMInSearchBar(x);
    if ([x isKindOfClass:[UITextView class]]) return ((UITextView *)x).editable;
    return NO;
}
static UIView *WCGTMFieldIn(UIView *root) {
    UIView *best = nil; CGFloat by = CGFLOAT_MAX;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < 700) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01) continue;
        if (WCGTMEditable(x)) {
            CGFloat y = [x convertRect:x.bounds toView:nil].origin.y;
            if (y < by) { by = y; best = x; }
            continue;
        }
        [q addObjectsFromArray:x.subviews];
    }
    return best;
}
// 已触发编辑之后：新推进来 / 弹出来的页面里的输入框
static UIView *WCGTMFindEditField(UIViewController **vcOut) {
    UINavigationController *nav = gTMNav;
    UIViewController *chat = gTMChat;
    UIViewController *pres = nav.presentedViewController ?: chat.presentedViewController;
    while (pres.presentedViewController) pres = pres.presentedViewController;
    if (pres && !pres.isBeingDismissed) {
        if ([pres isKindOfClass:[UIAlertController class]]) {
            UITextField *tf = ((UIAlertController *)pres).textFields.firstObject;
            if (tf) { if (vcOut) *vcOut = pres; return tf; }
        } else {
            UIViewController *pv = [pres isKindOfClass:[UINavigationController class]] ? ((UINavigationController *)pres).topViewController : pres;
            UIView *f = pv.isViewLoaded ? WCGTMFieldIn(pv.view) : nil;
            if (f) { if (vcOut) *vcOut = pv; return f; }
        }
    }
    UIViewController *top = nav.topViewController;
    if (top && top != chat && nav.viewControllers.count > gTMNavN && top.isViewLoaded && top.view.window && !nav.transitionCoordinator) {
        UIView *f = WCGTMFieldIn(top.view);
        if (f) { if (vcOut) *vcOut = top; return f; }
    }
    return nil;
}
static NSString *WCGTMFieldText(UIView *f) {
    if ([f isKindOfClass:[UITextField class]]) return ((UITextField *)f).text ?: @"";
    if ([f isKindOfClass:[UITextView class]]) return ((UITextView *)f).text ?: @"";
    return @"";
}
static NSString *WCGTMFill(UIView *f, NSString *text) {
    NSString *how = @"set";
    if ([f isKindOfClass:[UITextField class]]) {
        UITextField *tf = (UITextField *)f;
        id<UITextFieldDelegate> d = tf.delegate;
        if ([d respondsToSelector:@selector(textField:shouldChangeCharactersInRange:replacementString:)]) {
            BOOL ok = [d textField:tf shouldChangeCharactersInRange:NSMakeRange(0, tf.text.length) replacementString:text];
            if (!ok) how = @"set(dlgNO)";
        }
        tf.text = text;
        [tf sendActionsForControlEvents:UIControlEventEditingChanged];
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextFieldTextDidChangeNotification object:tf];
    } else if ([f isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)f;
        id<UITextViewDelegate> d = tv.delegate;
        if ([d respondsToSelector:@selector(textView:shouldChangeTextInRange:replacementText:)]) {
            BOOL ok = [d textView:tv shouldChangeTextInRange:NSMakeRange(0, tv.text.length) replacementText:text];
            if (!ok) how = @"set(dlgNO)";
        }
        tv.text = text;
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification object:tv];
        if ([d respondsToSelector:@selector(textViewDidChange:)]) [d textViewDidChange:tv];
    }
    return how;
}
static BOOL WCGTMSaveTitle(NSString *t) {
    if (!t.length || t.length > 4) return NO;
    return [t isEqualToString:@"完成"] || [t isEqualToString:@"保存"] || [t isEqualToString:@"确定"] || [t isEqualToString:@"Done"] || [t isEqualToString:@"Save"] || [t isEqualToString:@"OK"];
}
static NSString *WCGTMCtlTitle(UIControl *c) {
    if ([c isKindOfClass:[UIButton class]]) { NSString *t = [(UIButton *)c titleForState:UIControlStateNormal] ?: ((UIButton *)c).titleLabel.text; if (t.length) return t; }
    for (UIView *x in c.subviews) if ([x isKindOfClass:[UILabel class]] && ((UILabel *)x).text.length) return ((UILabel *)x).text;
    return c.accessibilityLabel;
}
static UIControl *WCGTMSaveCtlIn(UIView *root) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < 700) {
        UIView *x = q[i++];
        if (x.hidden || x.alpha < 0.01) continue;
        if ([x isKindOfClass:[UIControl class]] && ![x isKindOfClass:[UITextField class]] && WCGTMSaveTitle(WCGTMCtlTitle((UIControl *)x))) return (UIControl *)x;
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
static NSString *WCGTMFireSave(UIViewController *vc, UIView *field) {
    NSMutableArray *items = [NSMutableArray array];
    if (vc.navigationItem.rightBarButtonItems.count) [items addObjectsFromArray:vc.navigationItem.rightBarButtonItems];
    else if (vc.navigationItem.rightBarButtonItem) [items addObject:vc.navigationItem.rightBarButtonItem];
    for (UIBarButtonItem *it in items) {
        if (it.customView) {
            UIControl *c = [it.customView isKindOfClass:[UIControl class]] ? (UIControl *)it.customView : WCGTMSaveCtlIn(it.customView);
            if (!c) { for (UIView *x in it.customView.subviews) if ([x isKindOfClass:[UIControl class]]) { c = (UIControl *)x; break; } }
            if (c && c.allTargets.count) { [c sendActionsForControlEvents:UIControlEventTouchUpInside]; return [NSString stringWithFormat:@"rightItem.cv:%@[%@]%@", NSStringFromClass([c class]), WCGTMCtlTitle(c) ?: @"-", c.enabled ? @"" : @"(disabled)"]; }
        } else if (it.target && it.action) {
            [[UIApplication sharedApplication] sendAction:it.action to:it.target from:it forEvent:nil];
            return [NSString stringWithFormat:@"rightItem:%@[%@]%@", NSStringFromSelector(it.action), it.title ?: @"-", it.enabled ? @"" : @"(disabled)"];
        }
    }
    UIControl *c = WCGTMSaveCtlIn(vc.view);
    if (!c && vc.navigationController.navigationBar.window) c = WCGTMSaveCtlIn(vc.navigationController.navigationBar);
    if (c) { [c sendActionsForControlEvents:UIControlEventTouchUpInside]; return [NSString stringWithFormat:@"btn:%@[%@]%@", NSStringFromClass([c class]), WCGTMCtlTitle(c) ?: @"-", c.enabled ? @"" : @"(disabled)"]; }
    if ([field isKindOfClass:[UITextField class]]) {
        id<UITextFieldDelegate> d = ((UITextField *)field).delegate;
        if ([d respondsToSelector:@selector(textFieldShouldReturn:)]) { [d textFieldShouldReturn:(UITextField *)field]; return @"return"; }
    }
    return nil;
}
static BOOL WCGTMEditVCGone(UIViewController *vc) {
    if (!vc) return YES;
    UINavigationController *nav = gTMNav;
    if ([nav.viewControllers containsObject:vc]) return NO;
    if (vc.presentingViewController && !vc.isBeingDismissed) return NO;
    if (vc.navigationController && vc.navigationController.presentingViewController && !vc.navigationController.isBeingDismissed) return NO;
    return YES;
}
static void WCGTMSaveWait(NSUInteger gen, NSString *via, CFTimeInterval until) {
    if (gen != gTMGen || !gTMAct) return;
    UIViewController *ev = gTMEditVC;
    WCGTMCoverBringFront();
    if (WCGTMEditVCGone(ev) || (gTMNav && gTMNav.topViewController != ev && ![gTMNav.viewControllers containsObject:ev])) { WCGTMFinish(YES, via, @"saved", YES, @"已修改"); return; }
    if (CACurrentMediaTime() > until) { WCGTMFinish(NO, via, @"stay", YES, @"修改可能没有成功"); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.03 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGTMSaveWait(gen, via, until); });   // 0.1-4b：0.1 → 0.03 秒看一次（编辑页一退就收尾）
}
// 0.1-4b 第 2b 项：点「确定」→ 弹窗马上收起（弹簧开着 = 缩小淡出）→ 修改备注：标题先乐观换成新名字 + 马上 toast「已修改」→
//   截图下面立刻填字、下一拍点保存（不再等 0.15 秒）、每 0.03 秒看编辑页退没退，一退就回聊天页拿掉截图；失败 = 标题换回 + 失败 toast。
static void WCGTMAlertDismiss(BOOL animated) {
    UIView *ov = gTMAlert;
    gTMAlert = nil;
    if (!ov) return;
    [ov endEditing:YES];
    UIView *card = nil;
    for (UIView *x in ov.subviews) if ([x isKindOfClass:[UIVisualEffectView class]]) { card = x; break; }
    if (!animated || !card) { [ov removeFromSuperview]; return; }
    if (WCGMenuSpringEnabled()) WCGSpringHide(card, CGPointMake(CGRectGetMidX(card.bounds), CGRectGetMidY(card.bounds)), ov, ^{ [ov removeFromSuperview]; });
    else [UIView animateWithDuration:0.15 animations:^{ ov.alpha = 0; } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
}
static void WCGTMApply(NSString *text) {
    if (!gTMAct || gTMStage != 2) return;
    gTMT0 = CACurrentMediaTime();
    UIView *f = gTMField;
    UIViewController *ev = gTMEditVC;
    WCGTMAlertDismiss(YES);
    if (!f || !f.window || !ev) { WCGTMFinish(NO, nil, @"fieldgone", YES, @"修改失败：编辑页不见了"); return; }
    if ([text isEqualToString:gTMOldText ?: @""]) { WCGTMFinish(YES, nil, @"unchanged", YES, nil); return; }
    gTMStage = 3;
    if ([gTMAct isEqualToString:@"remark"] && gTMChat) { @try { gTMTitleBefore = WCGChatGlassTitleSet(gTMChat, gTMOldText, text); } @catch (__unused NSException *e) { gTMTitleBefore = nil; } }
    WCGShowToast(@"已修改");   // 乐观（失败再提示）
    gTMToastShown = YES;
    NSString *fillHow = nil;
    @try { fillHow = WCGTMFill(f, text); } @catch (NSException *e) { WCGTMFinish(NO, nil, [NSString stringWithFormat:@"fill EXC %@", e.reason], YES, @"修改失败"); return; }
    NSUInteger gen = gTMGen;
    NSString *cls = NSStringFromClass([ev class]);
    dispatch_async(dispatch_get_main_queue(), ^{   // 下一拍（填字的通知 / 代理先跑完）就点保存
        if (gen != gTMGen || !gTMAct) return;
        NSString *sv = nil;
        @try { sv = WCGTMFireSave(ev, f); } @catch (NSException *e) { WCGTMFinish(NO, cls, [NSString stringWithFormat:@"save EXC %@", e.reason], YES, @"修改失败"); return; }
        if (!sv) { WCGTMFinish(NO, [NSString stringWithFormat:@"%@.%@", cls, fillHow], @"nosave", YES, @"修改失败：没找到保存按钮"); return; }
        WCGTMSaveWait(gen, [NSString stringWithFormat:@"%@.%@+%@", cls, fillHow, sv], CACurrentMediaTime() + 3.5);
    });
}
@interface WCGTMAlertTarget : NSObject <UITextFieldDelegate>
+ (instancetype)shared;
@property (nonatomic, weak) UITextField *field;
@end
@implementation WCGTMAlertTarget
+ (instancetype)shared { static WCGTMAlertTarget *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGTMAlertTarget new]; }); return s; }
- (void)cancel { WCGTMAlertDismiss(YES); WCGTMFinish(NO, nil, @"cancel", YES, nil); }
- (void)confirm { NSString *t = self.field.text ?: @""; [self.field resignFirstResponder]; WCGTMApply(t); }
- (BOOL)textFieldShouldReturn:(UITextField *)tf { [self confirm]; return NO; }
@end
// 我们的液态玻璃输入框（截图上面）
static void WCGTMShowAlert(NSString *title, NSString *text, NSString *placeholder) {
    UIWindow *w = gTMCover.window;
    if (!w) { WCGTMFinish(NO, nil, @"nowindow", YES, @"修改失败"); return; }
    UIView *ov = [[UIView alloc] initWithFrame:w.bounds];
    ov.tag = kWCGTagTitleAlert;
    ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    ov.backgroundColor = [UIColor colorWithWhite:0 alpha:0.22];
    const CGFloat W = MIN(300, w.bounds.size.width - 48), H = 170;
    UIVisualEffectView *card = WCGMakeGlassView(UIBlurEffectStyleSystemMaterial);
    card.frame = CGRectMake(round((w.bounds.size.width - W) / 2.0), round(w.bounds.size.height * 0.30 - H / 2.0), W, H);
    card.layer.cornerRadius = 26;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    [ov addSubview:card];
    UIView *cv = card.contentView;
    UILabel *tl = [[UILabel alloc] initWithFrame:CGRectMake(16, 16, W - 32, 22)];
    tl.text = title;
    tl.textAlignment = NSTextAlignmentCenter;
    tl.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    tl.textColor = [UIColor labelColor];
    [cv addSubview:tl];
    UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(16, 52, W - 32, 44)];
    tf.text = text;
    tf.placeholder = placeholder.length ? placeholder : title;
    tf.font = [UIFont systemFontOfSize:16];
    tf.textColor = [UIColor labelColor];
    tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    tf.returnKeyType = UIReturnKeyDone;
    tf.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.10] : [UIColor colorWithWhite:1 alpha:0.55]; }];
    tf.layer.cornerRadius = 12;
    tf.layer.cornerCurve = kCACornerCurveContinuous;
    tf.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 44)];
    tf.leftViewMode = UITextFieldViewModeAlways;
    WCGTMAlertTarget *tg = [WCGTMAlertTarget shared];
    tf.delegate = tg;
    tg.field = tf;
    [cv addSubview:tf];
    NSArray *bs = @[@[@"取消", @"cancel"], @[@"确定", @"confirm"]];
    CGFloat bw = (W - 16 * 2 - 10) / 2.0;
    for (NSUInteger i = 0; i < bs.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(16 + i * (bw + 10), H - 16 - 44, bw, 44);
        [b setTitle:bs[i][0] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:16 weight:i ? UIFontWeightSemibold : UIFontWeightRegular];
        [b setTitleColor:i ? [UIColor labelColor] : [UIColor secondaryLabelColor] forState:UIControlStateNormal];
        b.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.10] : [UIColor colorWithWhite:1 alpha:0.45]; }];
        b.layer.cornerRadius = 22;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        [b addTarget:tg action:NSSelectorFromString(bs[i][1]) forControlEvents:UIControlEventTouchUpInside];
        [cv addSubview:b];
    }
    [w addSubview:ov];
    gTMAlert = ov;
    if (WCGMenuSpringEnabled()) WCGSpringShow(card, CGPointMake(W / 2.0, H / 2.0), ov);   // 0.1-4b：tag 84
    else {
        ov.alpha = 0;
        card.transform = CGAffineTransformMakeScale(0.92, 0.92);
        [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:0 animations:^{ ov.alpha = 1; card.transform = CGAffineTransformIdentity; } completion:nil];
    }
    [tf becomeFirstResponder];
}
// 已触发编辑后找到了输入框：读现在的值，弹我们的框（UIAlertController = 原生弹窗，预填后留给用户）
static void WCGTMOnField(UIView *f, UIViewController *ev) {
    NSString *cls = NSStringFromClass([ev class]);
    if ([ev isKindOfClass:[UIAlertController class]]) {   // 系统弹窗没法公开地点它的按钮：拿掉截图，原生弹窗（微信预填的现在的值）留给用户
        WCGTMFinish(NO, [NSString stringWithFormat:@"%@.alert", gTMVia ?: @"-"], @"native-alert", NO, nil);
        return;
    }
    gTMStage = 2;
    gTMField = f; gTMEditVC = ev;
    gTMOldText = WCGTMFieldText(f);
    if ([f isFirstResponder]) [f resignFirstResponder];
    NSString *ph = [f isKindOfClass:[UITextField class]] ? ((UITextField *)f).placeholder : nil;
    gTMVia = [NSString stringWithFormat:@"%@>%@.%@", gTMVia ?: @"-", cls, NSStringFromClass([f class])];
    WCGTMShowAlert([gTMAct isEqualToString:@"remark"] ? @"修改备注" : @"我的昵称", gTMOldText, ph);
}
// 对当前最上面的页面做一步：1 = 不用再轮询（做完 / 等用户），0 = 等下一页 / 下一次
static int WCGTMRunOn(UIViewController *top) {
    NSString *act = gTMAct;
    BOOL group = [gTMRoom hasSuffix:@"@chatroom"];
    UITableView *tv = WCGTMTable(top);
    NSString *cls = NSStringFromClass([top class]);
    if ([act isEqualToString:@"remark"]) {
        // 有证实过的编辑方法就调（每次流程一次；输入框已经在这页上的话 WCGTMPoll 先找到它，不会走到这里）
        if (!gTMOpCalled && [top respondsToSelector:@selector(opEditRemarkName)]) { [(id)top performSelector:@selector(opEditRemarkName)]; gTMOpCalled = YES; gTMVia = [NSString stringWithFormat:@"%@%@.opEditRemarkName", gTMVia ? [gTMVia stringByAppendingString:@">"] : @"", cls]; gTMStage = 1; return 0; }
        if (!gTMOpCalled && group && [top respondsToSelector:@selector(showRemarkEdit)]) { [(id)top performSelector:@selector(showRemarkEdit)]; gTMOpCalled = YES; gTMVia = [cls stringByAppendingString:@".showRemarkEdit"]; gTMStage = 1; return 0; }
        if (gTMStage == 1) return 0;   // 已触发编辑：等输入框（WCGTMPoll 里找）
        if (gTMTapped == top) return 0;   // 点过这页的行 / 头像，等它推出下一页
        NSIndexPath *ip = nil; NSString *how = nil;
        UITableViewCell *c = tv ? WCGTMFindCell(tv, @[@"备注"], &ip, &how, WCGTMMayScroll(top)) : nil;
        if (c && WCGTMSelect(tv, ip)) { gTMTapped = top; gTMVia = [NSString stringWithFormat:@"%@.cell(备注,%@)", cls, how]; gTMStage = 1; return 0; }
        if (!group && !gTMAvatarTapped) {
            NSString *v = WCGTMTapAvatar(top);
            if (v) { gTMAvatarTapped = YES; gTMTapped = top; gTMVia = [NSString stringWithFormat:@"%@.%@", cls, v]; return 0; }
        }
        return 0;
    }
    if ([act isEqualToString:@"nickname"]) {
        if (gTMStage == 1 || !tv) return 0;
        NSIndexPath *ip = nil; NSString *how = nil;
        UITableViewCell *c = WCGTMFindCell(tv, @[@"我在本群的昵称", @"我在群里的昵称"], &ip, &how, WCGTMMayScroll(top));
        if (!c) return 0;
        if (!WCGTMSelect(tv, ip)) { WCGTMFinish(NO, [NSString stringWithFormat:@"%@.cell(%@)", cls, how], @"nodelegate", YES, @"修改失败"); return 1; }
        gTMTapped = top; gTMVia = [NSString stringWithFormat:@"%@.cell(昵称,%@)", cls, how]; gTMStage = 1;
        return 0;
    }
    if ([act isEqualToString:@"top"]) {
        if (!tv) return 0;
        NSIndexPath *ip = nil; NSString *how = nil;
        UITableViewCell *c = WCGTMFindCell(tv, @[@"置顶聊天"], &ip, &how, WCGTMMayScroll(top));
        if (!c) return 0;
        UISwitch *sw = WCGTMSwitchIn(c);
        NSString *via = nil;
        BOOL ok = NO, now = NO;
        if (sw) {
            now = !sw.isOn;
            [sw setOn:now animated:NO];
            [sw sendActionsForControlEvents:UIControlEventValueChanged];
            WCGTMSetTop(gTMRoom, now);
            ok = YES; via = [NSString stringWithFormat:@"%@.switch(%@)->%d", cls, how, now];
        } else if ([top respondsToSelector:@selector(onTopSession:)]) {
            now = ![gTMTopState[gTMRoom ?: @""] boolValue];
            ((void (*)(id, SEL, BOOL))objc_msgSend)(top, @selector(onTopSession:), now);
            WCGTMSetTop(gTMRoom, now);
            ok = YES; via = [NSString stringWithFormat:@"%@.onTopSession:%d", cls, now];
        } else via = [cls stringByAppendingString:@".noswitch"];
        if (!ok) { WCGTMFinish(NO, via, @"noswitch", YES, @"置顶失败"); return 1; }
        NSUInteger gen = gTMGen;
        gTMStage = 3;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{   // 开关动作先跑完
            if (gen != gTMGen) return;
            WCGTMFinish(YES, via, nil, YES, now ? @"已置顶" : @"已取消置顶");
        });
        return 1;
    }
    WCGTMFinish(NO, nil, @"unknown", YES, nil);
    return 1;
}
static void WCGTMPoll(BOOL chain) {
    if (!gTMAct || gTMStage >= 2) return;
    WCGTMCoverBringFront();
    if (CACurrentMediaTime() > gTMDeadline) {
        WCGTMFinish(NO, gTMVia, [NSString stringWithFormat:@"timeout stage=%d top=%@", gTMStage, gTMNav.topViewController ? NSStringFromClass([gTMNav.topViewController class]) : @"-"], YES,
                    [gTMAct isEqualToString:@"top"] ? @"置顶失败：没找到开关" : @"修改失败：没找到编辑页");
        return;
    }
    if (gTMStage == 1) {   // 已触发编辑：找输入框
        UIViewController *ev = nil;
        UIView *f = nil;
        @try { f = WCGTMFindEditField(&ev); } @catch (__unused NSException *e) { f = nil; }
        if (f && ev) { @try { WCGTMOnField(f, ev); } @catch (NSException *e) { WCGTMFinish(NO, gTMVia, [NSString stringWithFormat:@"EXC %@", e.reason], YES, @"修改失败"); } return; }
    }
    UINavigationController *nav = gTMNav;
    UIViewController *top = nav.topViewController;
    BOOL ready = top && top != gTMChat && nav.viewControllers.count > gTMNavN && !nav.transitionCoordinator && top.isViewLoaded && top.view.window && !top.presentedViewController;
    if (ready) {
        int r = 0;
        @try { r = WCGTMRunOn(top); } @catch (NSException *e) { WCGTMFinish(NO, gTMVia, [NSString stringWithFormat:@"EXC %@", e.reason], YES, @"操作失败"); r = 1; }
        if (r) return;
        if (gTMStage == 1) {   // 刚触发编辑（输入框可能就在这页 / 已经弹出来）
            UIViewController *ev = nil;
            UIView *f = nil;
            @try { f = WCGTMFindEditField(&ev); } @catch (__unused NSException *e) { f = nil; }
            if (f && ev) { @try { WCGTMOnField(f, ev); } @catch (NSException *e) { WCGTMFinish(NO, gTMVia, [NSString stringWithFormat:@"EXC %@", e.reason], YES, @"修改失败"); } return; }
        }
    }
    if (chain) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGTMPoll(YES); });   // 0.1-4b：0.1 → 0.05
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
        if (gTMAct) WCGTMPoll(NO);   // 只做一步；0.1 秒那条链照旧在跑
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
// 0.1-4：一次性：仓库里已引用过的联系人 / 群 / 会话类上名字相关的方法名（只读名字）
static void WCGTMApiDump(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSMutableString *m = [NSMutableString stringWithString:@"title api dump"];
    for (NSString *cn in @[@"CContactMgr", @"CGroupMgr", @"ChatRoomMgr", @"CChatRoomMgr", @"MainSessionMgr", @"CContact", @"ChatRoomInfoViewController", @"ContactSettingViewController"]) {
        Class c = NSClassFromString(cn);
        if (!c) { [m appendFormat:@" | %@=(none)", cn]; continue; }
        NSMutableArray *names = [NSMutableArray array];
        for (int meta = 0; meta < 2; meta++) {
            unsigned int n = 0;
            Method *ml = class_copyMethodList(meta ? object_getClass(c) : c, &n);
            for (unsigned int i = 0; i < n; i++) {
                NSString *s = NSStringFromSelector(method_getName(ml[i]));
                NSString *l = s.lowercaseString;
                if ([l containsString:@"remark"] || [l containsString:@"displayname"] || [l containsString:@"nickname"] || [s containsString:@"Top"])
                    [names addObject:meta ? [@"+" stringByAppendingString:s] : s];
            }
            if (ml) free(ml);
        }
        [names sortUsingSelector:@selector(compare:)];
        if (names.count > 60) names = [[names subarrayWithRange:NSMakeRange(0, 60)] mutableCopy];
        [m appendFormat:@" | %@(%lu): %@", cn, (unsigned long)names.count, [names componentsJoinedByString:@" "]];
        if (m.length > 3500) break;
    }
    WCGDiagLog(m.length > 3600 ? [m substringToIndex:3600] : m);
}
static void WCGTMStart(NSString *act, UIViewController *chat, NSString *room) {
    if (gTMAct) WCGTMFinish(NO, gTMVia, @"superseded", YES, nil);
    WCGTMInstallHooks();
    UINavigationController *nav = chat.navigationController;
    if (!chat || !nav) { gTMAct = act; WCGTMFinish(NO, nil, @"nonav", NO, @"没找到聊天页导航"); return; }
    gTMAct = act; gTMRoom = room; gTMChat = chat; gTMNav = nav; gTMVia = nil; gTMTapped = nil; gTMAvatarTapped = NO;
    gTMStage = 0; gTMEditVC = nil; gTMField = nil; gTMOldText = nil; gTMOpCalled = NO;
    gTMDeadline = CACurrentMediaTime() + 6.0;
    gTMNavN = nav.viewControllers.count;
    [chat.view endEditing:YES];
    WCGTMCoverOn(chat);   // 截图盖住，之后的页面切换都在下面
    NSString *via = nil;
    @try { via = WCGChatFireMore(chat); } @catch (__unused NSException *e) { via = nil; }
    if (!via) { WCGTMFinish(NO, nil, @"nomore", YES, @"没找到右上角「…」"); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGTMPoll(YES); });   // 0.1-4b：0.15 → 0.05
}

@interface WCGTitleMenuCtl : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@property (nonatomic, weak) UIView *overlay;
@property (nonatomic, copy) NSString *room;
@property (nonatomic, weak) UIViewController *chat;
@property (nonatomic) CGRect srcRect;   // 0.1-4d：标题胶囊在菜单层坐标里的位置（弹簧 84：从这里长出来 / 缩回这里）
@property (nonatomic, weak) UIVisualEffectView *wcgMorphPanel;   // 0.1-4f：融合模式的菜单玻璃（在导航栏容器里）
@end
static void WCGTMMorphRows(UIVisualEffectView *panel, CGFloat a) { for (UIView *x in panel.contentView.subviews) x.alpha = a; }
// 0.1-4f 第 1 项：标题菜单真玻璃融合：不做替身 / 快照。菜单玻璃放进标题胶囊玻璃所在的导航栏常驻容器（9518，插在胶囊玻璃下面），从胶囊那块长到下面，
//   收起缩回胶囊并入。菜单伸出导航浮层：WCGFusionOpen 解裁剪 / 扩容器 / 淡掉盖住的兄弟视图；触摸：菜单层（整屏）先把落在菜单玻璃里的点交给它。
//   不行（没容器 / 有遮罩…）→ 记原因，退回 0.1-4d 长出 / 缩回。诊断（每种一次）：`menu morph real type=title container= clip_fixed= fallback=`。
static char kWCGTMFusionKey, kWCGTMPanelKey, kWCGTMSrcGlassKey;
@interface WCGTMPassView : UIView
@property (nonatomic, weak) UIView *wcgFwd;
@end
static __weak UIView *gTMFusionOv = nil;
static void WCGTMTeardown(UIView *ov) {
    if (gTMFusionOv == ov) gTMFusionOv = nil;
    WCGFusion *f = objc_getAssociatedObject(ov, &kWCGTMFusionKey);
    if (!f) return;
    objc_setAssociatedObject(ov, &kWCGTMFusionKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGWeakBox *pb = objc_getAssociatedObject(ov, &kWCGTMPanelKey);
    [pb.view removeFromSuperview];
    WCGFusionClose(f);
}
@implementation WCGTMPassView
- (void)willMoveToSuperview:(UIView *)ns {
    [super willMoveToSuperview:ns];
    if (!ns) { @try { WCGTMTeardown(self); } @catch (__unused NSException *e) {} }
}
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    if (!self.userInteractionEnabled || self.hidden || self.alpha < 0.01) return nil;
    UIView *fw = self.wcgFwd;
    if (fw.window && !fw.hidden && fw.userInteractionEnabled) {
        CGPoint q = [self convertPoint:p toView:fw];
        if ([fw pointInside:q withEvent:e]) { UIView *h = [fw hitTest:q withEvent:e]; if (h) return h; }
    }
    return [super hitTest:p withEvent:e];
}
@end
static char kWCGTitleMenuLPKey;   // 胶囊上：长按手势
static char kWCGTitleMenuVCKey;   // 胶囊上：WCGWeakBox（view = 聊天页视图）

@implementation WCGTitleMenuCtl
+ (instancetype)shared { static WCGTitleMenuCtl *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGTitleMenuCtl new]; }); return s; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { return WCGTitleMenuEnabled() && !WCGTitleSysMenuActive(g.view); }   // 0.1-4i：系统菜单接管时我们的长按不开始
- (void)dismiss {
    UIView *ov = self.overlay;
    self.overlay = nil;
    if (!ov) return;
    UIVisualEffectView *mp = self.wcgMorphPanel;
    if (mp && mp.superview && objc_getAssociatedObject(ov, &kWCGTMFusionKey)) {   // 0.1-4f：缩回标题胶囊玻璃那块并入
        ov.userInteractionEnabled = NO;
        WCGWeakBox *sb = objc_getAssociatedObject(ov, &kWCGTMSrcGlassKey);
        UIView *sg = sb.view;
        if (sg) WCGGlassMorphHold(sg, @"title", @"fusion-close", 0.6);   // 0.1-4j 第 3 项
        CGRect to = mp.frame;
        if (sg && sg.superview == mp.superview) to = CGRectMake(sg.center.x - sg.bounds.size.width / 2.0, sg.center.y - sg.bounds.size.height / 2.0, sg.bounds.size.width, sg.bounds.size.height);
        else to = [ov convertRect:self.srcRect toView:mp.superview];
        [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ WCGTMMorphRows(mp, 0); } completion:nil];
        [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:1.0 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
            mp.frame = to; mp.layer.cornerRadius = to.size.height / 2.0;
        } completion:^(__unused BOOL f) {
            [UIView animateWithDuration:0.12 animations:^{ mp.effect = nil; } completion:^(__unused BOOL f2) { [ov removeFromSuperview]; }];
        }];
        return;
    }
    UIView *panel = nil;
    for (UIView *x in ov.subviews) if ([x isKindOfClass:[UIVisualEffectView class]]) { panel = x; break; }
    if (panel) { ov.userInteractionEnabled = NO; WCGGrowHide(panel, self.srcRect, ^{ [ov removeFromSuperview]; }); return; }   // 0.1-4d：缩回标题胶囊；0.1-4j 第 3 项：不管 tag 84 都缩回（开 = 从胶囊长出来）
    [UIView animateWithDuration:0.18 animations:^{ ov.alpha = 0; } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
}
- (void)itemTap:(UIButton *)b {
    NSString *item = b.accessibilityIdentifier ?: @"?";
    UIViewController *chat = self.chat;
    NSString *room = self.room;
    UIView *ov = self.overlay;
    self.overlay = nil;
    [ov removeFromSuperview];   // 0.1-4：马上拿掉（下一步要截图，不能把菜单拍进去）
    @try { WCGTMStart(item, chat, room); } @catch (NSException *e) { WCGTMFinish(NO, nil, [NSString stringWithFormat:@"EXC %@", e.reason], YES, @"操作失败"); }
}
static __weak UIView *gTMHoldGlass = nil;   // 0.1-4j 第 3 项：长按打开时结束按下的标题玻璃；手指抬起后 0.3 秒才换回可交互（手指还按着时不换回）
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    if ((g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) && gTMHoldGlass) {
        UIView *hg = gTMHoldGlass; gTMHoldGlass = nil;
        WCGGlassMorphHold(hg, @"title", @"lift", 0.3);
        return;
    }
    if (g.state != UIGestureRecognizerStateBegan || !WCGTitleMenuEnabled()) return;
    @try {
        UIView *pill = g.view;
        WCGWeakBox *box = objc_getAssociatedObject(pill, &kWCGTitleMenuVCKey);
        UIView *root = box.view;
        UIResponder *r = root.nextResponder;
        UIViewController *vc = [r isKindOfClass:[UIViewController class]] ? (UIViewController *)r : nil;
        if (!root || !pill.window || !vc) return;
        [self dismiss];
        UIView *holdG = WCGChatNavTitleGlass(pill);   // 0.1-4j 第 3 项：标题胶囊玻璃（长按时正被按着 = 抬起 / 放大）：先结束按下
        gTMHoldGlass = holdG;
        if (gTMFusionOv) [gTMFusionOv removeFromSuperview];   // 0.1-4f：上一个还在收起动画里：马上拿掉（换回），这次才能再融合
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        NSString *room = nil;
        @try { room = WCGSortChatNameForVC(vc); } @catch (__unused NSException *e) { room = nil; }
        self.room = room;
        self.chat = vc;
        BOOL group = [room hasSuffix:@"@chatroom"];
        WCGTMPassView *ov = [[WCGTMPassView alloc] initWithFrame:root.bounds];
        ov.tag = kWCGTagTitleMenu;
        ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        ov.backgroundColor = [UIColor clearColor];
        UIButton *bgBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        bgBtn.frame = ov.bounds;
        bgBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [bgBtn addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [ov addSubview:bgBtn];
        NSMutableArray *items = [NSMutableArray arrayWithObject:@[@"remark", @"修改备注", @"pencil"]];
        if (group) [items addObject:@[@"nickname", @"我的昵称", @"person.text.rectangle"]];   // 0.1-4：改名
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
        // 0.1-4f 第 1 项：融合目标 = 标题胶囊的玻璃（在导航栏常驻容器里）
        BOOL spring = WCGMenuSpringEnabled();
        UIView *srcGlass = nil;
        NSString *realWhy = nil;
        if (spring) {
            UIView *sg = WCGChatNavTitleGlass(pill);
            if (!WCGLiquidGlassEffect()) realWhy = @"noglass";
            else if (!sg || !sg.window || sg.hidden) realWhy = @"nosrc";
            else if (sg.superview.superview.tag != kWCGTagNavGlassCtr) realWhy = @"noctr";
            else srcGlass = sg;
        }
        self.wcgMorphPanel = nil;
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
        [root addSubview:ov];
        self.srcRect = pf;
        WCGFusion *fu = nil;
        if (srcGlass) { @try { fu = WCGFusionOpen(srcGlass.superview, root, mf, &realWhy); } @catch (NSException *e) { fu = nil; realWhy = [NSString stringWithFormat:@"exc:%@", e.reason]; } }
        if (fu) {
            UIView *content = srcGlass.superview;
            CGRect sf = CGRectMake(srcGlass.center.x - srcGlass.bounds.size.width / 2.0, srcGlass.center.y - srcGlass.bounds.size.height / 2.0, srcGlass.bounds.size.width, srcGlass.bounds.size.height);
            CGRect mfC = [root convertRect:mf toView:content];
            WCGGlassMorphHold(srcGlass, @"title", @"fusion", 3.0);   // 手指抬起时（上面 Ended）改成 0.3 秒后换回；3 秒保底
            [content insertSubview:panel aboveSubview:srcGlass];   // 0.1-4j 第 3 项：从胶囊那块长出来（不再从胶囊下面滑出来）
            objc_setAssociatedObject(ov, &kWCGTMFusionKey, fu, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            WCGWeakBox *pb = [WCGWeakBox new]; pb.view = panel;
            objc_setAssociatedObject(ov, &kWCGTMPanelKey, pb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            WCGWeakBox *sb = [WCGWeakBox new]; sb.view = srcGlass;
            objc_setAssociatedObject(ov, &kWCGTMSrcGlassKey, sb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ov.wcgFwd = panel;
            gTMFusionOv = ov;
            self.wcgMorphPanel = panel;
            WCGMorphGrowOpen(panel, panel, sf, mfC, 20, panel.contentView.subviews, @"title", @"fusion");   // 0.1-4i 第 4 项
            WCGDiagOnChange(@"menu morph type=title", [NSString stringWithFormat:@"menu morph type=title container=1 anchor=%@", NSStringFromCGRect(pf)]);
        } else {
            if (holdG) WCGGlassMorphHold(holdG, @"title", @"frame", 3.0);
            [ov addSubview:panel];
            WCGMorphGrowOpen(panel, panel, pf, mf, 20, panel.contentView.subviews, @"title", @"frame");   // 0.1-4i 第 4 项：不管 tag 84 都从标题胶囊那块长出来（收起照旧）
            if (spring) WCGDiagOnChange(@"menu morph type=title", [NSString stringWithFormat:@"menu morph type=title container=0 anchor=%@", NSStringFromCGRect(pf)]);
        }
        if (spring) {
            NSString *rk = [NSString stringWithFormat:@"menu morph real type=title container=%d fallback=%@", fu != nil, fu ? @"-" : (realWhy ?: @"?")];
            WCGDiagOnChange(rk, [NSString stringWithFormat:@"menu morph real type=title container=%d clip_fixed=%lu fallback=%@", fu != nil, (unsigned long)fu.clipFixed, fu ? @"-" : (realWhy ?: @"?")]);
        }
        self.overlay = ov;
        WCGTMApiDump();   // 0.1-4：一次性
        static int on = 0;
        if (on++ < 20) WCGDiagLog([NSString stringWithFormat:@"title menu show room=%@ items=%lu", room ?: @"-", (unsigned long)items.count]);
    } @catch (__unused NSException *e) {}
}
@end

// ================= 0.1-4i 第 1 项：标题系统菜单（tag 87，WCGlowTitleSysMenu，默认关，依赖 79）=================
// 标题胶囊里最底下垫一个透明 UIButton（盖满胶囊，字在它上面、不接触摸）：menu = UIMenu（UIDeferredMenuElement uncached：每次弹出时按当前会话 / 置顶状态现建，
//   项和我们的菜单一样：修改备注 / 我的昵称（群）/ 置顶聊天 | 取消置顶，SF Symbol 同），showsMenuAsPrimaryAction = NO → 长按 = 系统上下文菜单（iOS 26 从按钮 morph），
//   点按 = 照旧（转给胶囊 TouchUpInside → 微信标题动作）。iOS 26 有 UIButtonConfiguration glassButtonConfiguration（运行时 respondsToSelector）→ 按钮自己是玻璃
//   （系统 morph 从它出来），我们的标题玻璃藏掉、胶囊从玻璃里放回浮层（ChatGlass WCGCGGlassSync 看 WCGTitleSysMenuGlassOn）；没有 = 透明按钮，我们的玻璃照旧。
//   点了项：等系统菜单收起动画完（contextMenuInteraction:willEnd… animator completion；0.7 秒保底）再走原来的 WCGTMStart（截图要拍不到菜单）。
//   关开关 = 下一次布局拿掉按钮。`sysmenu title on= cfg=glass|prominentGlass|none`（一次）、`sysmenu title act= via=anim|timer`（≤20）
static BOOL WCGTitleSysMenuRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyTitleSysMenu]; }
BOOL WCGTitleSysMenuEnabled(void) { WCG_PREF_CACHED(BOOL, WCGTitleMenuRead() && WCGTitleSysMenuRead()); }
static char kWCGTitleSysBtnKey;
@interface WCGTitleSysButton : UIButton
@property (nonatomic, copy) void (^wcgPending)(void);
@property (nonatomic) BOOL wcgGlass;
// 0.1-4o 第 3 项：face = 标题胶囊的样子（按钮本身不是玻璃时加玻璃底 + 胶囊里字 / 图标的快照，同 frame / 圆角，不接触摸），系统菜单从它（连字）长出 / 缩回
@property (nonatomic, strong) UIView *wcgFace;
@property (nonatomic, strong) NSMapTable *wcgHid;   // 我们藏掉的真标题玻璃 / 字 → 原 alpha
@property (nonatomic) BOOL wcgShown;
@property (nonatomic) NSInteger wcgSeq;
@property (nonatomic) CFTimeInterval wcgDeadline;
@end
static int gTMSysActN = 0;
static int gTMSysRestoreN = 0;
@implementation WCGTitleSysButton
- (UIView *)wcgPill { return self.superview; }
// 胶囊里除了按钮自己以外看得见的视图（字 / 图标）按各自位置画进一张图（藏之前拍）
- (UIImage *)wcgPillSnap {
    UIView *pill = [self wcgPill];
    CGSize z = pill.bounds.size;
    if (z.width < 1 || z.height < 1) return nil;
    NSMutableArray *subs = [NSMutableArray array];
    for (UIView *x in pill.subviews) if (x != self && !x.hidden && x.alpha >= 0.01 && ![x isKindOfClass:[UIVisualEffectView class]]) [subs addObject:x];
    if (!subs.count) return nil;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:z];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        for (UIView *x in subs) {
            CGContextSaveGState(c.CGContext);
            CGContextTranslateCTM(c.CGContext, x.center.x - x.bounds.size.width * x.layer.anchorPoint.x, x.center.y - x.bounds.size.height * x.layer.anchorPoint.y);
            CGContextConcatCTM(c.CGContext, x.transform);
            CGContextSetAlpha(c.CGContext, x.alpha);
            [x.layer renderInContext:c.CGContext];
            CGContextRestoreGState(c.CGContext);
        }
    }];
}
- (void)wcgHideTick:(NSInteger)seq {
    if (seq != self.wcgSeq || !self.wcgHid) return;
    NSString *why = nil;
    if (!self.window || ![self wcgPill].window) why = @"safety-window";
    else if (CACurrentMediaTime() > self.wcgDeadline) why = @"safety-timeout";
    if (why) { [self wcgFaceOff:why]; return; }
    [UIView performWithoutAnimation:^{ for (UIView *x in [[self.wcgHid keyEnumerator] allObjects]) if (x.alpha > 0.001) x.alpha = 0; }];   // 别人设回来了：再藏
    __weak WCGTitleSysButton *ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws wcgHideTick:seq]; });
}
- (void)wcgFaceOn {
    UIView *pill = [self wcgPill];
    if (!pill.window) return;
    if (self.wcgHid) [self wcgFaceOff:@"again"];
    UIImage *img = [self wcgPillSnap];
    UIView *tg = WCGChatNavTitleGlass(pill);
    BOOL tgVis = tg && tg.window && !tg.hidden && tg.alpha >= 0.01;
    if (!img && !tgVis) return;
    CGFloat rad = pill.bounds.size.height / 2.0;
    if (!self.wcgFace) {
        UIView *face = [[UIView alloc] initWithFrame:self.bounds];
        face.userInteractionEnabled = NO;
        face.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.wcgFace = face;
    }
    UIView *face = self.wcgFace;
    for (UIView *x in [face.subviews copy]) [x removeFromSuperview];
    [UIView performWithoutAnimation:^{
        face.frame = self.bounds;
        face.layer.cornerRadius = rad;
        face.layer.cornerCurve = kCACornerCurveContinuous;
        if (!self.wcgGlass) {   // 按钮不是系统玻璃：face 自己带玻璃底（同 frame / 圆角）
            UIVisualEffectView *fg = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
            fg.userInteractionEnabled = NO; fg.clipsToBounds = YES;
            fg.frame = face.bounds; fg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            fg.layer.cornerRadius = rad; fg.layer.cornerCurve = kCACornerCurveContinuous;
            [face addSubview:fg];
        }
        if (img) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:img];
            iv.userInteractionEnabled = NO;
            iv.frame = [pill convertRect:pill.bounds toView:face];
            iv.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
            [face addSubview:iv];
        }
        if (face.superview != self) [self addSubview:face]; else [self bringSubviewToFront:face];
        face.hidden = NO;
        // 真标题玻璃 + 字藏起来（face 顶替；同一拍 = 不闪）
        NSMapTable *hid = [NSMapTable weakToStrongObjectsMapTable];
        if (tgVis) { [hid setObject:@(tg.alpha) forKey:tg]; tg.alpha = 0; }
        for (UIView *x in pill.subviews) if (x != self && !x.hidden && x.alpha >= 0.01) { [hid setObject:@(x.alpha) forKey:x]; x.alpha = 0; }
        self.wcgHid = hid;
    }];
    if (tgVis) WCGGlassMorphHold(tg, @"title", @"sysmenu", 0.8);   // 先结束标题玻璃按下
    self.wcgShown = NO;
    self.wcgSeq++;
    self.wcgDeadline = CACurrentMediaTime() + 1.2;
    NSInteger seq = self.wcgSeq;
    __weak WCGTitleSysButton *ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{   // 长按没弹出菜单（松手 / 取消）
        WCGTitleSysButton *s = ws;
        if (s && s.wcgSeq == seq && s.wcgHid && !s.wcgShown) [s wcgFaceOff:@"noshow"];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws wcgHideTick:seq]; });
    WCGDiagOnChange([NSString stringWithFormat:@"sysmenu title src=face glass=%d snap=%d", !self.wcgGlass, img != nil], nil);
}
- (void)wcgFaceOff:(NSString *)why {
    NSMapTable *hid = self.wcgHid;
    self.wcgHid = nil;
    self.wcgSeq++;
    UIView *face = self.wcgFace;
    if (!hid && (!face || face.hidden)) return;
    [UIView performWithoutAnimation:^{
        face.hidden = YES;
        for (UIView *x in [[hid keyEnumerator] allObjects]) { NSNumber *a = [hid objectForKey:x]; x.alpha = a ? a.doubleValue : 1; }
    }];
    if (hid && gTMSysRestoreN++ < 5) WCGDiagLog([NSString stringWithFormat:@"sysmenu title restore why=%@", why ?: @"-"]);
}
- (void)willMoveToSuperview:(UIView *)ns {
    if (!ns && self.wcgHid) { @try { [self wcgFaceOff:@"cleanup"]; } @catch (__unused NSException *e) {} }
    [super willMoveToSuperview:ns];
}
- (void)willMoveToWindow:(UIWindow *)nw {
    if (!nw && self.wcgHid) { @try { [self wcgFaceOff:@"cleanup"]; } @catch (__unused NSException *e) {} }
    [super willMoveToWindow:nw];
}
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configurationForMenuAtLocation:(CGPoint)location {
    UIContextMenuConfiguration *cfg = [super contextMenuInteraction:interaction configurationForMenuAtLocation:location];
    if (cfg) {   // 系统要从按钮长出菜单：在它拍来源之前换上 face、藏真标题
        @try { [self wcgFaceOn]; } @catch (NSException *e) { @try { [self wcgFaceOff:@"exc"]; } @catch (__unused NSException *e2) {} WCGDiagOnChange(@"sysmenu title face exc", [NSString stringWithFormat:@"sysmenu title face exc %@", e.reason]); }
    }
    return cfg;
}
- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willDisplayMenuForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:interaction willDisplayMenuForConfiguration:configuration animator:animator];
    self.wcgShown = YES;
    if (self.wcgHid) self.wcgDeadline = CACurrentMediaTime() + 120;
}
- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willEndForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:interaction willEndForConfiguration:configuration animator:animator];
    if (self.wcgHid) self.wcgDeadline = CACurrentMediaTime() + 1.5;
    void (^p)(void) = self.wcgPending;
    __weak WCGTitleSysButton *ws = self;
    void (^run)(void) = ^{
        WCGTitleSysButton *s = ws;
        if (!s) return;
        [s wcgFaceOff:@"sysend"];   // 菜单缩回 face 那一拍：真标题换回、face 藏（不闪）
        if (!p || s.wcgPending != p) return;
        s.wcgPending = nil; p();
    };
    if (animator) [animator addCompletion:run]; else dispatch_async(dispatch_get_main_queue(), run);
}
- (void)wcgTap { UIControl *pill = [self.superview isKindOfClass:[UIControl class]] ? (UIControl *)self.superview : nil; [pill sendActionsForControlEvents:UIControlEventTouchUpInside]; }
@end
static UIViewController *WCGTMChatOfPill(UIView *pill) {
    WCGWeakBox *box = objc_getAssociatedObject(pill, &kWCGTitleMenuVCKey);
    UIResponder *r = box.view.nextResponder;
    return [r isKindOfClass:[UIViewController class]] ? (UIViewController *)r : nil;
}
static NSArray<UIMenuElement *> *WCGTMSysItems(WCGTitleSysButton *b) {
    UIView *pill = b.superview;
    UIViewController *vc = WCGTMChatOfPill(pill);
    if (!vc) return @[];
    NSString *room = nil;
    @try { room = WCGSortChatNameForVC(vc); } @catch (__unused NSException *e) { room = nil; }
    BOOL group = [room hasSuffix:@"@chatroom"];
    NSMutableArray *items = [NSMutableArray arrayWithObject:@[@"remark", @"修改备注", @"pencil"]];
    if (group) [items addObject:@[@"nickname", @"我的昵称", @"person.text.rectangle"]];
    BOOL topOn = room.length && [gTMTopState[room] boolValue];
    [items addObject:topOn ? @[@"top", @"取消置顶", @"pin.slash"] : @[@"top", @"置顶聊天", @"pin"]];
    NSMutableArray *out = [NSMutableArray array];
    __weak WCGTitleSysButton *wb = b;
    __weak UIViewController *wvc = vc;
    for (NSArray *it in items) {
        NSString *act = it[0];
        [out addObject:[UIAction actionWithTitle:it[1] image:[UIImage systemImageNamed:it[2]] identifier:nil handler:^(__unused UIAction *a) {
            WCGTitleSysButton *sb = wb;
            void (^go)(void) = ^{
                UIViewController *chat = wvc;
                if (!chat.view.window) return;
                if (gTMSysActN++ < 20) WCGDiagLog([NSString stringWithFormat:@"sysmenu title act=%@", act]);
                @try { WCGTMStart(act, chat, room); } @catch (NSException *e) { WCGTMFinish(NO, nil, [NSString stringWithFormat:@"EXC %@", e.reason], YES, @"操作失败"); }
            };
            if (!sb) { go(); return; }
            sb.wcgPending = go;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{   // 保底：收起回调没来
                WCGTitleSysButton *s2 = wb;
                if (s2 && s2.wcgPending == go) { s2.wcgPending = nil; go(); }
            });
        }]];
    }
    WCGTMApiDump();
    return out;
}
BOOL WCGTitleSysMenuActive(UIView *pill) { return pill && objc_getAssociatedObject(pill, &kWCGTitleSysBtnKey) != nil; }
BOOL WCGTitleSysMenuGlassOn(UIView *pill) { WCGTitleSysButton *b = pill ? objc_getAssociatedObject(pill, &kWCGTitleSysBtnKey) : nil; return b.wcgGlass && b.superview == pill; }
void WCGTitleSysMenuSync(UIView *pill) {
    if (!pill) return;
    WCGTitleSysButton *b = objc_getAssociatedObject(pill, &kWCGTitleSysBtnKey);
    BOOL on = WCGTitleSysMenuEnabled();
    if (@available(iOS 15.0, *)) {} else on = NO;
    if (!on) {
        if (b) { [b removeFromSuperview]; objc_setAssociatedObject(pill, &kWCGTitleSysBtnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); WCGDiagOnChange(@"sysmenu title on=0", nil); }
        return;
    }
    if (!b) {
        if (@available(iOS 15.0, *)) {
            b = [WCGTitleSysButton buttonWithType:UIButtonTypeCustom];
            NSString *cfgName = @"none";
            Class C = [UIButtonConfiguration class];
            for (NSString *sn in @[@"glassButtonConfiguration", @"prominentGlassButtonConfiguration"]) {
                SEL sel = NSSelectorFromString(sn);
                if (![C respondsToSelector:sel]) continue;
                UIButtonConfiguration *cfg = nil;
                @try { cfg = ((id (*)(id, SEL))objc_msgSend)(C, sel); } @catch (__unused NSException *e) { cfg = nil; }
                if (![cfg isKindOfClass:C]) continue;
                cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
                cfg.title = nil; cfg.image = nil;
                cfg.contentInsets = NSDirectionalEdgeInsetsZero;
                b.configuration = cfg;
                b.wcgGlass = YES;
                cfgName = [sn isEqualToString:@"glassButtonConfiguration"] ? @"glass" : @"prominentGlass";
                break;
            }
            b.backgroundColor = [UIColor clearColor];
            b.frame = pill.bounds;
            b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            __weak WCGTitleSysButton *wb = b;
            b.menu = [UIMenu menuWithTitle:@"" children:@[[UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
                NSArray *els = @[];
                @try { WCGTitleSysButton *sb = wb; if (sb) els = WCGTMSysItems(sb); } @catch (__unused NSException *e) { els = @[]; }
                completion(els);
            }]]];
            b.showsMenuAsPrimaryAction = NO;
            b.contextMenuInteractionEnabled = YES;
            b.accessibilityLabel = @"标题";
            [b addTarget:b action:@selector(wcgTap) forControlEvents:UIControlEventTouchUpInside];
            [pill insertSubview:b atIndex:0];
            objc_setAssociatedObject(pill, &kWCGTitleSysBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            WCGDiagOnChange(@"sysmenu title on=1", [NSString stringWithFormat:@"sysmenu title on=1 cfg=%@", cfgName]);
        }
    }
    if (!b) return;
    if (b.superview != pill) [pill insertSubview:b atIndex:0];
    else if (pill.subviews.firstObject != b) [pill sendSubviewToBack:b];
    if (!CGRectEqualToRect(b.frame, pill.bounds)) b.frame = pill.bounds;
}
// ChatGlass 建标题胶囊时调：挂一次长按（开关关着手势不开始）
void WCGTitleMenuAttach(UIView *pill, UIViewController *vc) {
    if (!pill || !vc) return;
    WCGWeakBox *box = objc_getAssociatedObject(pill, &kWCGTitleMenuVCKey);
    if (!box) { box = [WCGWeakBox new]; objc_setAssociatedObject(pill, &kWCGTitleMenuVCKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    box.view = vc.view;
    WCGPressAnimSetScale(pill, 0.92);   // 0.1-4e 第 3 项：标题胶囊按下 0.92（按下动画是 ChatGlass 装的）
    if (objc_getAssociatedObject(pill, &kWCGTitleMenuLPKey)) return;
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[WCGTitleMenuCtl shared] action:@selector(onLongPress:)];
    lp.minimumPressDuration = 0.45;
    lp.delegate = [WCGTitleMenuCtl shared];
    [pill addGestureRecognizer:lp];
    objc_setAssociatedObject(pill, &kWCGTitleMenuLPKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
