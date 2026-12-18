// WeChatReuse · AntiRecall
// 防撤回：撤回 ID 记录、「← 已撤回」标签（MessageRevokeMgr）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// v73 防撤回：对方撤回时拦下处理流程，原消息保留、不出撤回提示，
// 并把被撤回消息的 ID 记下来，聊天页给它的气泡旁贴红色「已撤回」标签
// （跟用户给的参考图一样：对方发的贴气泡右边「← 已撤回」）。
// ID 存 NSUserDefaults，微信重启后标签还在。svrID 和 localID 都存，
// 哪个对上都算（XML 里抠到的是 svrID，originMsgWrap 上两个都有）。
static NSMutableSet *ReuseAntiRecallIDSet(void) {
    static NSMutableSet *set = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSMutableSet set];
        NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kReuseKeyAntiRecallIDs];
        for (id s in saved) {
            if ([s isKindOfClass:[NSString class]]) [set addObject:s];
        }
    });
    return set;
}
static void ReuseAntiRecallSaveIDs(void) {
    NSMutableSet *set = ReuseAntiRecallIDSet();
    NSArray *arr = nil;
    @synchronized (set) { arr = [set allObjects]; }
    if (arr.count > 4000) arr = [arr subarrayWithRange:NSMakeRange(arr.count - 4000, 4000)];
    ReuseSetPref(kReuseKeyAntiRecallIDs, arr);
}
static void ReuseAntiRecallRecordIDs(long long svrID, unsigned int localID) {
    if (svrID == 0 && localID == 0) return;
    NSMutableSet *set = ReuseAntiRecallIDSet();
    @synchronized (set) {
        if (svrID != 0) [set addObject:[NSString stringWithFormat:@"s:%lld", svrID]];
        if (localID != 0) [set addObject:[NSString stringWithFormat:@"l:%u", localID]];
    }
    ReuseAntiRecallSaveIDs();
}
static void ReuseAntiRecallRecordWrap(id wrap) {
    if (!wrap) return;
    long long svr = 0;
    unsigned int loc = 0;
    @try { svr = [(CMessageWrap *)wrap m_n64MesSvrID]; } @catch (__unused id e) {}
    @try { loc = [(CMessageWrap *)wrap m_uiMesLocalID]; } @catch (__unused id e) {}
    ReuseAntiRecallRecordIDs(svr, loc);
}
// 从撤回 sysmsg 的 XML 里抠原消息的 svrID（<newmsgid>）和 localID（<msgid>）。
static void ReuseAntiRecallRecordFromRevokeXML(NSString *xml) {
    if (![xml isKindOfClass:[NSString class]] || xml.length == 0) return;
    long long svr = 0;
    unsigned int loc = 0;
    NSRange r = [xml rangeOfString:@"<newmsgid>"];
    if (r.location != NSNotFound) {
        svr = [[xml substringFromIndex:r.location + r.length] longLongValue];
    }
    r = [xml rangeOfString:@"<msgid>"];
    if (r.location != NSNotFound) {
        loc = (unsigned int)[[xml substringFromIndex:r.location + r.length] longLongValue];
    }
    ReuseAntiRecallRecordIDs(svr, loc);
}
static BOOL ReuseAntiRecallIsRecalledWrap(id wrap) {
    if (!wrap) return NO;
    NSMutableSet *set = ReuseAntiRecallIDSet();
    if (set.count == 0) return NO;
    long long svr = 0;
    unsigned int loc = 0;
    @try { svr = [(CMessageWrap *)wrap m_n64MesSvrID]; } @catch (__unused id e) {}
    @try { loc = [(CMessageWrap *)wrap m_uiMesLocalID]; } @catch (__unused id e) {}
    @synchronized (set) {
        if (svr != 0 && [set containsObject:[NSString stringWithFormat:@"s:%lld", svr]]) return YES;
        if (loc != 0 && [set containsObject:[NSString stringWithFormat:@"l:%u", loc]]) return YES;
    }
    return NO;
}
// 这条消息是不是我自己发的（自己撤回的不拦，照常出提示）。
BOOL ReuseAntiRecallWrapIsMine(id wrap) {
    if (!wrap) return NO;
    @try {
        NSString *from = [(CMessageWrap *)wrap m_nsFromUsr];
        NSString *me = [%c(MMContext) currentUserName];
        if (from.length && me.length && [from isEqualToString:me]) return YES;
    } @catch (__unused id e) {}
    return NO;
}
// 气泡在 cell 坐标系里的实际 frame。v73 用 m_bubbleBorderFrame 算，
// 结果标签贴到气泡左上角去了（那个 frame 原点不是 cell 坐标），
// v74 改成拿气泡背景图/图片本体的实际 frame 换算到 cell 坐标。
static CGRect ReuseAntiRecallBubbleFrame(UIView *cellView) {
    // 气泡背景图（文本等）和图片本体（图片消息）都试，取面积大的那个——
    // 真正的气泡/内容是大的，小尾巴/缩略图是小的，这样两种消息都不会贴错。
    CGRect best = CGRectZero;
    @try {
        UIView *bg = [(CommonMessageCellView *)cellView getBgImageView];
        if ([bg isKindOfClass:[UIView class]] && !bg.hidden && !CGRectIsEmpty(bg.bounds)) {
            CGRect f = [bg convertRect:bg.bounds toView:cellView];
            if (f.size.width * f.size.height > best.size.width * best.size.height) best = f;
        }
    } @catch (__unused id e) {}
    @try {
        UIView *img = [cellView valueForKey:@"m_imageView"];
        if ([img isKindOfClass:[UIView class]] && !img.hidden && !CGRectIsEmpty(img.bounds)) {
            CGRect f = [img convertRect:img.bounds toView:cellView];
            if (f.size.width * f.size.height > best.size.width * best.size.height) best = f;
        }
    } @catch (__unused id e) {}
    if (!CGRectIsEmpty(best)) return best;
    @try {
        NSValue *v = [cellView valueForKey:@"m_bubbleBorderFrame"];
        if ([v isKindOfClass:[NSValue class]]) return [v CGRectValue];
    } @catch (__unused id e) {}
    return CGRectZero;
}
// 给一个消息 cell 贴/藏「已撤回」标签：对方发的贴气泡右边垂直居中，
// 自己发的贴气泡左边垂直居中。字号/颜色/粗细读设置，每次排版都套用。
void ReuseAntiRecallLayoutLabel(UIView *cellView) {
    UILabel *label = (UILabel *)[cellView viewWithTag:kReuseAntiRecallLabelTag];
    if (!ReuseAntiRecallEnabled() || ReuseAntiRecallIDSet().count == 0) {
        if (label) label.hidden = YES;
        return;
    }
    BOOL show = NO;
    BOOL isSender = NO;
    CGRect bubble = CGRectZero;
    @try {
        id vm = [(CommonMessageCellView *)cellView viewModel];
        id wrap = vm ? [(BaseMessageViewModel *)vm messageWrap] : nil;
        if (wrap && ReuseAntiRecallIsRecalledWrap(wrap)) {
            isSender = [(BaseMessageViewModel *)vm isSender];
            bubble = ReuseAntiRecallBubbleFrame(cellView);
            if (!CGRectIsEmpty(bubble)) show = YES;
        }
    } @catch (__unused id e) { show = NO; }
    if (!show) {
        if (label) label.hidden = YES;
        return;
    }
    if (!label) {
        label = [[UILabel alloc] init];
        label.tag = kReuseAntiRecallLabelTag;
        label.backgroundColor = [UIColor clearColor];
        [cellView addSubview:label];
    }
    label.font = [UIFont systemFontOfSize:ReuseAntiRecallLabelFontSize()
                                   weight:ReuseAntiRecallLabelWeight()];
    label.textColor = ReuseAntiRecallLabelColor();
    label.text = isSender ? @"已撤回 →" : @"← 已撤回";
    [label sizeToFit];
    CGFloat w = label.bounds.size.width;
    CGFloat h = label.bounds.size.height;
    CGFloat x = isSender ? (bubble.origin.x - w - 8)
                         : (bubble.origin.x + bubble.size.width + 8);
    CGFloat y = bubble.origin.y + (bubble.size.height - h) / 2.0;
    CGRect lf = CGRectMake(x, y, w, h);
    // 0.0-6 修：语音消息气泡旁边有「转文字」小胶囊（以及未读红点/时长等），标签会叠上去。
    // 把气泡同侧、和标签重叠的可见小控件找出来，标签挪到它们外侧；挪出屏幕就改放气泡下方。
    @try {
        NSMutableArray *stack = [NSMutableArray arrayWithArray:cellView.subviews];
        CGFloat cellW = cellView.bounds.size.width;
        for (int pass = 0; pass < 4; pass++) {
            BOOL moved = NO;
            [stack setArray:cellView.subviews];
            while (stack.count) {
                UIView *v = stack.lastObject; [stack removeLastObject];
                if (v == label || v.hidden || v.alpha < 0.05) continue;
                [stack addObjectsFromArray:v.subviews];
                if (!v.window && !cellView.window) continue;
                CGRect f = [v convertRect:v.bounds toView:cellView];
                if (CGRectIsEmpty(f) || f.size.width > cellW * 0.6) continue;     // 容器/整行不算
                if (CGRectContainsRect(CGRectInset(bubble, -1, -1), f)) continue;  // 气泡里面的内容不算
                if (!CGRectIntersectsRect(f, lf)) continue;
                // 有东西挡住：沿离开气泡的方向挪到它外侧
                if (isSender) lf.origin.x = f.origin.x - w - 6;
                else          lf.origin.x = CGRectGetMaxX(f) + 6;
                moved = YES;
            }
            if (!moved) break;
        }
        if (lf.origin.x < 2 || CGRectGetMaxX(lf) > cellW - 2) {
            // 侧边放不下：贴气泡下方，靠气泡外侧那条边
            lf.origin.y = CGRectGetMaxY(bubble) + 2;
            lf.origin.x = isSender ? CGRectGetMaxX(bubble) - w : bubble.origin.x;
            label.text = @"已撤回";
            [label sizeToFit];
            lf.size = label.bounds.size;
            if (isSender) lf.origin.x = CGRectGetMaxX(bubble) - lf.size.width;
        }
    } @catch (__unused id e) {}
    label.frame = lf;
    label.hidden = NO;
    [cellView bringSubviewToFront:label];
}
static void ReuseAntiRecallLayoutInView(UIView *view) {
    Class cls = NSClassFromString(@"CommonMessageCellView");
    if (cls && [view isKindOfClass:cls]) ReuseAntiRecallLayoutLabel(view);
    for (UIView *sub in view.subviews) ReuseAntiRecallLayoutInView(sub);
}
// 撤回刚被拦下时，当前聊天页可见消息的标签立刻贴上，不用等滑动/重进。
void ReuseAntiRecallRefreshVisibleLabels(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIViewController *chatVC = nil;
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (chatVC) break;
            }
            if (!chatVC) return;
            UITableView *tv = ReuseFindTableView(chatVC.view);
            if (!tv) return;
            for (UITableViewCell *cell in tv.visibleCells) {
                ReuseAntiRecallLayoutInView(cell.contentView);
            }
        } @catch (__unused id e) {}
    });
}

// v73 防撤回：拦下对方撤回的处理——原消息保留、不出撤回提示，
// 只记下被撤回消息的 ID，聊天页贴红色「已撤回」标签。
// 自己撤回的不拦（照常出提示）。几层都拦，任一层生效都保住原消息：
// onRevokeMsg: 是入口，addRevokeWrap:... 带原消息（记 ID 最准），
// replaceRevokedMsg:/batchReplaceRevokedMsg: 是把原消息换成提示那一步。
%hook MessageRevokeMgr
- (void)onRevokeMsg:(id)wrap {
    BOOL take = NO;   // 0.0-8 A8：判断放进 @try（出异常就照常走微信的）
    @try { take = ReuseAntiRecallEnabled() && !ReuseAntiRecallWrapIsMine(wrap); } @catch (__unused NSException *e) {}
    if (!take) { %orig; return; }
    @try {
        ReuseAntiRecallRecordFromRevokeXML([(CMessageWrap *)wrap m_nsContent]);
    } @catch (__unused id e) {}
    @try { ReuseAntiRecallRefreshVisibleLabels(); } @catch (__unused NSException *e) {}
    // 不调 %orig：原消息保留，不出撤回提示。
}
- (void)addRevokeWrap:(id)wrap toChat:(id)chat originMsgWrap:(id)origin {
    BOOL take = NO;   // 0.0-8 A8
    @try { take = ReuseAntiRecallEnabled() && !ReuseAntiRecallWrapIsMine(origin); } @catch (__unused NSException *e) {}
    if (!take) { %orig; return; }
    @try { ReuseAntiRecallRecordWrap(origin); ReuseAntiRecallRefreshVisibleLabels(); } @catch (__unused NSException *e) {}
}
- (void)addRevokeWrapNewFormat:(id)wrap toChat:(id)chat originMsgWrap:(id)origin {
    BOOL take = NO;   // 0.0-8 A8
    @try { take = ReuseAntiRecallEnabled() && !ReuseAntiRecallWrapIsMine(origin); } @catch (__unused NSException *e) {}
    if (!take) { %orig; return; }
    @try { ReuseAntiRecallRecordWrap(origin); ReuseAntiRecallRefreshVisibleLabels(); } @catch (__unused NSException *e) {}
}
- (void)addRevokeWrapLegacy:(id)wrap toChat:(id)chat originMsgWrap:(id)origin {
    BOOL take = NO;   // 0.0-8 A8
    @try { take = ReuseAntiRecallEnabled() && !ReuseAntiRecallWrapIsMine(origin); } @catch (__unused NSException *e) {}
    if (!take) { %orig; return; }
    @try { ReuseAntiRecallRecordWrap(origin); ReuseAntiRecallRefreshVisibleLabels(); } @catch (__unused NSException *e) {}
}
- (void)replaceRevokedMsg:(id)arg {
    BOOL take = NO;   // 0.0-8 A8
    @try { take = ReuseAntiRecallEnabled() && !([arg isKindOfClass:%c(CMessageWrap)] && ReuseAntiRecallWrapIsMine(arg)); } @catch (__unused NSException *e) {}
    if (!take) { %orig; return; }
    @try {
        if ([arg isKindOfClass:%c(CMessageWrap)]) ReuseAntiRecallRecordWrap(arg);
        ReuseAntiRecallRefreshVisibleLabels();
    } @catch (__unused NSException *e) {}
}
- (void)batchReplaceRevokedMsg:(id)arg {
    BOOL take = NO;   // 0.0-8 A8
    @try { take = ReuseAntiRecallEnabled(); } @catch (__unused NSException *e) {}
    if (!take) { %orig; return; }
    @try {
        if ([arg isKindOfClass:[NSArray class]]) {
            for (id item in (NSArray *)arg) {
                if ([item isKindOfClass:%c(CMessageWrap)] && !ReuseAntiRecallWrapIsMine(item)) {
                    ReuseAntiRecallRecordWrap(item);
                }
            }
        }
        ReuseAntiRecallRefreshVisibleLabels();
    } @catch (__unused NSException *e) {}
}
%end
