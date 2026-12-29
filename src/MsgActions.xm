// WCGlow · MsgActions
// 消息动作：长按菜单「复用」「小丑」（TextMessageCellView）、小丑编辑页、复读、左右滑动作（WCGFeatureHelper）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static void WCGRefreshChatTableForClown(id richView, NSString *newText, id node);
static void WCGRefreshChatTableForClown(id richView, NSString *newText, id node);

// ---------- 插件自己的类（声明） ----------
// 小丑编辑页（v37）：系统 UIAlertController 只支持单行 UITextField，
// 长文本只能一直往右滚、不会换行；要换行必须用多行 UITextView，
// 就得用自定义页。v35 的自定义页被用户说样式不对（太宽了，300pt），
// 这次按系统弹窗的尺寸重做：卡片宽 270pt（跟系统弹窗一样）、
// 圆角 13、标题/说明/按钮的排布都照系统弹窗来；
// 输入框是多行 UITextView（3 行高），内容到一定长度自动换行；
// 键盘监听保留（键盘弹起时卡片上移，保存按钮留在键盘上面）。
// v39：输入框右下角加一键删除（x）按钮（跟系统输入框的清除按钮一样），
// 有内容时显示、没内容时隐藏，点一下清空；
// 弹窗背景透明度可调（磨砂透明），内容不再加到玻璃的 contentView 里，
// 而是直接加到卡片上，这样调玻璃透明度时文字按钮不受影响。
@interface WCGClownEditViewController : UIViewController <UITextViewDelegate>
@property (nonatomic, strong) CMessageWrap *clownWrap;
@property (nonatomic, copy) NSString *clownCurrentText;
@property (nonatomic, strong) id clownRichView;
@property (nonatomic, strong) UITextView *clownTextView;
@property (nonatomic, strong) UIButton *clownClearButton;
@property (nonatomic, strong) UIView *clownCardView;
@property (nonatomic, assign) CGFloat clownCardOriginalY;
@end

// ---------- 小丑改消息：取长按消息的 wrap、刷新聊天表、弹编辑框 ----------
// 取长按消息的 wrap（跟 WCGCurrentLongPressedText 同一路找 cell，
// 先认高亮 cell，再按离菜单框最近的取），给小丑编辑用。
CMessageWrap *WCGCurrentLongPressedWrap(void) {
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    UITableView *tv = WCGFindTableView(chatVC.view);
    if (!tv) return nil;
    for (UITableViewCell *cell in tv.visibleCells) {
        if (!cell.isHighlighted) continue;
        CMessageWrap *w = WCGWrapFromObject(cell);
        if (w) return w;
        id cellView = nil;
        @try { cellView = [cell valueForKey:@"m_cellView"]; } @catch (__unused NSException *e) {}
        if (cellView && [cellView respondsToSelector:@selector(getCurrentMessageWrap)]) {
            @try { w = [cellView getCurrentMessageWrap]; } @catch (__unused NSException *e) {}
            if (w) return w;
        }
    }
    CGRect menuFrame = CGRectZero;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if ([NSStringFromClass([w class]) isEqualToString:@"MMMenuWindow"]) {
                menuFrame = w.frame;
                @try {
                    NSValue *mf = [w valueForKey:@"menuFrame"];
                    if ([mf isKindOfClass:[NSValue class]]) menuFrame = [mf CGRectValue];
                } @catch (__unused NSException *e) {}
            }
        }
    }
    CMessageWrap *best = nil;
    CGFloat bestScore = CGFLOAT_MAX;
    for (UITableViewCell *cell in tv.visibleCells) {
        CMessageWrap *w = WCGWrapFromObject(cell);
        if (!w) continue;
        CGRect r = [cell convertRect:cell.bounds toView:nil];
        CGFloat score = fabs(CGRectGetMidY(r) - CGRectGetMidY(menuFrame));
        if (score < bestScore) { bestScore = score; best = w; }
    }
    return best;
}

// 取最顶层 VC（弹编辑框用）。
static UIViewController *WCGTopmostViewController(void) {
    UIWindow *keyWindow = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) { keyWindow = w; break; }
        }
        if (keyWindow) break;
    }
    UIViewController *vc = keyWindow ? keyWindow.rootViewController : nil;
    while (vc && vc.presentedViewController) vc = vc.presentedViewController;
    if ([vc isKindOfClass:[UINavigationController class]]) vc = ((UINavigationController *)vc).topViewController;
    return vc;
}

// 找当前高亮（被长按）的那条消息的 cell。
static UITableViewCell *WCGHighlightedMessageCell(void) {
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    UITableView *tv = WCGFindTableView(chatVC.view);
    if (!tv) return nil;
    for (UITableViewCell *cell in tv.visibleCells) {
        if (cell.isHighlighted) return cell;
    }
    return nil;
}

// 在 view 层级里递归找 RichTextView（getRichTextView / KVC 都拿不到时兜底）。
// 认两样：类名就是 RichTextView，或同时会 setContent: + forceDisplayInSync
// （异步富文本 view 的特征组合，普通 label 不会同时有这两个）。
static id WCGFindRichTextViewInView(UIView *view) {
    if (!view) return nil;
    Class richClass = NSClassFromString(@"RichTextView");
    if (richClass && [view isKindOfClass:richClass]) return view;
    if ([view respondsToSelector:@selector(setContent:)] && [view respondsToSelector:@selector(forceDisplayInSync)]) return view;
    for (UIView *sub in view.subviews) {
        id found = WCGFindRichTextViewInView(sub);
        if (found) return found;
    }
    return nil;
}

// 点按那一刻（菜单还开着，cell 还高亮）取被长按消息的 RichTextView。
// v23 教训：保存时再找就晚了——菜单一关、高亮一清，
// v22 那套“保存时找高亮 cell 再改显示”根本找不到 cell，什么都没改。
id WCGRichTextViewOfLongPressedMessage(void) {
    UITableViewCell *cell = WCGHighlightedMessageCell();
    if (!cell) return nil;
    id cellView = nil;
    @try { cellView = [cell valueForKey:@"m_cellView"]; } @catch (__unused NSException *e) {}
    id rich = nil;
    if (cellView && [cellView respondsToSelector:@selector(getRichTextView)]) {
        @try { rich = [cellView getRichTextView]; } @catch (__unused NSException *e) {}
    }
    if (!rich) { @try { rich = [cellView valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {} }
    if (!rich && [cellView isKindOfClass:[UIView class]]) rich = WCGFindRichTextViewInView((UIView *)cellView);
    return rich;
}

// 保存时找高亮 cell 再改显示（v22 的路；高亮没了就找不到，
// 所以 v23 起主要靠点按时抓住的 RichTextView，这里只当兜底）。
static void WCGApplyClownTextToVisibleCell(NSString *newText) {
    if (!newText) return;
    id rich = WCGRichTextViewOfLongPressedMessage();
    if (rich && [rich respondsToSelector:@selector(setContent:)]) {
        @try {
            [rich setContent:newText];
            if ([rich respondsToSelector:@selector(forceDisplayInSync)]) [rich forceDisplayInSync];
            if ([rich isKindOfClass:[UIView class]]) {
                [(UIView *)rich setNeedsLayout];
                [(UIView *)rich setNeedsDisplay];
            }
        } @catch (__unused NSException *e) {}
    }
}

// 直接改 RichTextView 的显示文本。
// setContent: 是头文件里 RichTextView 设文本的正路；改完调 forceDisplayInSync
// 强制同步显示（RichTextView 是异步渲染，光 setContent: + setNeedsDisplay
// 未必重绘——v22~v24 的显示就是这么没改过来的），再要一次 layout/display。
// richView 为空时退回保存时找高亮 cell 那条路（聊胜于无）。
// 用 view model 自己的 sizeForContent:layoutDelegate:outArrStyles:
// 把新文本解析成样式。这是 view model 原生算样式的入口——
// 它算尺寸时要先把文本解析成样式，样式就从 outArrStyles 出来。
// 比 v29/v30 用 RichTextView 的 getParserString: +
// setContent:TargetParserString: + getParsedStyles 那套可靠，
// 那套对纯文本可能悄悄返回旧样式（getParserString: 对纯文本
// 可能返回 nil，解析就被跳过）。只用实例方法，
// 不直接写类名，不会触发链接错（v28 的教训）。
static id WCGClownStylesForNode(id node, NSString *newText, CGSize *outSize) {
    if (!node || !newText.length) return nil;
    id styles = nil;
    CGSize size = CGSizeZero;
    @try {
        if ([node respondsToSelector:@selector(sizeForContent:layoutDelegate:outArrStyles:)]) {
            size = [node sizeForContent:newText layoutDelegate:node outArrStyles:&styles];
        }
    } @catch (__unused NSException *e) {}
    if (outSize) *outSize = size;
    return styles;
}

static void WCGSetClownTextOnRichView(id richView, NSString *newText, id node) {
    if (!newText) return;
    if (richView && [richView respondsToSelector:@selector(setContent:)]) {
        @try {
            // 样式优先用新 view model 里 init 时就解析好的（最准），
            // 拿不到再用 sizeForContent 现算。样式+内容一起设给可见的
            // RichTextView，再强制同步显示。光 setContent: 不重解析样式，
            // 纯文本改完还是旧显示。
            id styles = nil;
            if (node && [node respondsToSelector:@selector(contentTextStyles)]) {
                styles = [node contentTextStyles];
            }
            if (!styles) styles = WCGClownStylesForNode(node, newText, NULL);
            if (styles && [richView respondsToSelector:@selector(setArrStyles:withContent:)]) {
                [richView setArrStyles:styles withContent:newText];
            } else {
                [richView setContent:newText];
            }
            if ([richView respondsToSelector:@selector(forceDisplayInSync)]) [richView forceDisplayInSync];
            if ([richView isKindOfClass:[UIView class]]) {
                [(UIView *)richView setNeedsLayout];
                [(UIView *)richView setNeedsDisplay];
            }
        } @catch (__unused NSException *e) {}
        return;
    }
    WCGApplyClownTextToVisibleCell(newText);
}

// 取 wrap 的本地消息 ID（每条消息唯一，认消息比认文本稳——
// 文本重复时按文本认会认错/认不到）。
unsigned int WCGWrapLocalID(CMessageWrap *wrap) {
    if (!wrap) return 0;
    unsigned int localID = 0;
    @try { if ([wrap respondsToSelector:@selector(m_uiMesLocalID)]) localID = [wrap m_uiMesLocalID]; } @catch (__unused NSException *e) {}
    if (!localID) { @try { localID = [[wrap valueForKey:@"m_uiMesLocalID"] unsignedIntValue]; } @catch (__unused NSException *e) {} }
    return localID;
}

// 轻震一下（加号长按 / 左滑的触觉反馈，v27）。
void WCGHapticTick(void) {
    @try {
        UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [gen prepare];
        [gen impactOccurred];
    } @catch (__unused NSException *e) {}
}

// v22：光改 cell 的 wrap 不够——聊天 VC 的 m_arrMessageNodeData 里那份 wrap
// 可能不是同一个对象（reload 按节点数据重新渲染，就会把显示打回旧文本）。
// 所以也在节点数据里找：先按指针认（是同一个对象就不用再写），
// 找不到再按旧文本认——但只有恰好一条节点是旧文本时才写，避免改错重名消息。
static void WCGUpdateClownWrapInNodeData(CMessageWrap *wrap, NSString *oldText, NSString *newText) {
    if (!wrap || !oldText.length || !newText.length) return;
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return;
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    if (![nodes isKindOfClass:[NSArray class]]) return;
    unsigned int targetLocalID = WCGWrapLocalID(wrap);
    NSMutableArray *contentMatches = [NSMutableArray array];
    for (id node in nodes) {
        CMessageWrap *w = WCGWrapFromObject(node);
        if (!w) continue;
        if (w == wrap) return;  // 节点数据就是同一个 wrap，reload 会按新文本渲染
        if (targetLocalID && WCGWrapLocalID(w) == targetLocalID) {
            @try { [w setValue:newText forKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
            return;
        }
        NSString *t = nil;
        @try { t = w.m_nsContent; } @catch (__unused NSException *e) {}
        if (!t.length) { @try { t = [w valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {} }
        if ([t isEqualToString:oldText]) [contentMatches addObject:w];
    }
    if (contentMatches.count == 1) {
        @try { [contentMatches[0] setValue:newText forKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    }
}

// v31：v29/v30 还是不显示。从头重理后换了一条路——之前一直用
// RichTextView 的 getParserString: + setContent:TargetParserString: +
// getParsedStyles 解析样式，那套对纯文本可能悄悄返回旧样式。
// 现在改用 view model 自己的 sizeForContent:layoutDelegate:outArrStyles:
// 算样式（view model 原生算样式的入口，算尺寸时要先解析文本，
// 样式从 out 参数出来），样式和尺寸一起写回 view model。
// 另外几份缓存（原始样式、排版文本、折叠文本）也按新文本/新样式写一遍。
static void WCGApplyClownTextToViewModel(id node, NSString *newText) {
    if (!node || !newText.length) return;
    @try { [node setValue:newText forKey:@"m_contentText"]; } @catch (__unused NSException *e) {}
    @try { if ([node respondsToSelector:@selector(resetLayoutCache)]) [node resetLayoutCache]; } @catch (__unused NSException *e) {}
    @try { [node setValue:@0 forKey:@"m_cachedHeight"]; } @catch (__unused NSException *e) {}
    @try { [node setValue:@0 forKey:@"_contentHeight"]; } @catch (__unused NSException *e) {}
    CGSize size = CGSizeZero;
    id styles = WCGClownStylesForNode(node, newText, &size);
    if (styles) {
        @try { if ([node respondsToSelector:@selector(setContentTextStyles:)]) [node setContentTextStyles:styles]; } @catch (__unused NSException *e) {}
        @try { [node setValue:styles forKey:@"m_contentTextStyles"]; } @catch (__unused NSException *e) {}
        @try { [node setValue:styles forKey:@"_originContentTextStyles"]; } @catch (__unused NSException *e) {}
        @try { [node setValue:styles forKey:@"_originArrStyles"]; } @catch (__unused NSException *e) {}
    }
    if (!CGSizeEqualToSize(size, CGSizeZero)) {
        @try { if ([node respondsToSelector:@selector(setContentTextSize:)]) [node setContentTextSize:size]; } @catch (__unused NSException *e) {}
    }
    @try { [node setValue:newText forKey:@"m_contentPatternText"]; } @catch (__unused NSException *e) {}
    @try { [node setValue:newText forKey:@"_foldContentText"]; } @catch (__unused NSException *e) {}
    @try { if ([node respondsToSelector:@selector(calculateContentTextSize)]) [node calculateContentTextSize]; } @catch (__unused NSException *e) {}
}

// 改 TextMessageViewModel 里缓存的显示文本和样式。
// v26 根因：cell 的显示读的是 view model 缓存的 m_contentText / m_contentTextStyles，
// 不是 wrap 的 m_nsContent。光改 wrap，view model 还是旧文本，reload 也照旧显示。
// 所以改 view model：写 m_contentText（KVC，无 setter），
// 调 resetLayoutCache 清掉缓存的尺寸/样式，再调 calculateContentTextSize
// 按新文本重算尺寸和样式；之后 reload，cell 就按新文本重配。
// 找法：先按 wrap 指针认，再按本地消息 ID 认（每条消息唯一，文本重复也不怕），
// 最后按旧文本认（恰好一条才写）。返回找到并改过的 view model（没找到返回 nil），
// 调用方拿它给可见的 RichTextView 算样式。
static id WCGUpdateClownViewModel(CMessageWrap *wrap, NSString *oldText, NSString *newText) {
    if (!wrap || !oldText.length || !newText.length) return nil;
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    if (![nodes isKindOfClass:[NSArray class]]) return nil;
    unsigned int targetLocalID = WCGWrapLocalID(wrap);
    NSMutableArray *contentMatches = [NSMutableArray array];
    for (id node in nodes) {
        CMessageWrap *w = WCGWrapFromObject(node);
        if (!w) continue;
        if (w == wrap) { WCGApplyClownTextToViewModel(node, newText); return node; }
        if (targetLocalID && WCGWrapLocalID(w) == targetLocalID) { WCGApplyClownTextToViewModel(node, newText); return node; }
        NSString *t = nil;
        @try { if ([node respondsToSelector:@selector(contentText)]) t = [node contentText]; } @catch (__unused NSException *e) {}
        if (!t.length) { @try { t = [node valueForKey:@"m_contentText"]; } @catch (__unused NSException *e) {} }
        if ([t isEqualToString:oldText]) [contentMatches addObject:node];
    }
    if (contentMatches.count == 1) {
        WCGApplyClownTextToViewModel(contentMatches[0], newText);
        return contentMatches[0];
    }
    return nil;
}

// 用更新过的 wrap 新建一个 view model，把数组里旧的那个换掉。
// v32：之前 v22–v31 都是原地改旧 view model 的缓存（m_contentText、
// 样式、尺寸），再指望它重算——但重算那步对纯中文一直不对，
// 别的偶尔也失效（reload 时机一变就打回旧显示）。
// 新建就绕开这一整套：init 会按新文本把样式/尺寸全部重新解析一遍，
// 中文也一样（消息第一次加载时就是这么解析的，不会错）。
// 工厂方法按 wrap 的类型造对子类（文本消息就是 TextMessageViewModel），
// contact/chatContact 从旧 node 上拿（BaseMessageViewModel 有 contact，
// BaseChatViewModel 有 chatContact，TextMessageViewModel 两边都继承了）。
// 找不到旧 node、或新建失败时返回 nil，调用方退回原地改的那条路。
static id WCGReplaceClownViewModel(CMessageWrap *wrap, NSString *oldText, NSString *newText) {
    if (!wrap || !oldText.length || !newText.length) return nil;
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    NSMutableArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    if (![nodes isKindOfClass:[NSMutableArray class]]) return nil;
    unsigned int targetLocalID = WCGWrapLocalID(wrap);
    NSMutableArray *contentMatches = [NSMutableArray array];
    NSMutableArray *contentMatchIndexes = [NSMutableArray array];
    id foundNode = nil;
    NSUInteger foundIndex = NSNotFound;
    for (NSUInteger i = 0; i < nodes.count; i++) {
        id node = nodes[i];
        CMessageWrap *w = WCGWrapFromObject(node);
        if (!w) continue;
        if (w == wrap) { foundNode = node; foundIndex = i; break; }
        if (targetLocalID && WCGWrapLocalID(w) == targetLocalID) { foundNode = node; foundIndex = i; break; }
        NSString *t = nil;
        @try { if ([node respondsToSelector:@selector(contentText)]) t = [node contentText]; } @catch (__unused NSException *e) {}
        if (!t.length) { @try { t = [node valueForKey:@"m_contentText"]; } @catch (__unused NSException *e) {} }
        if ([t isEqualToString:oldText]) { [contentMatches addObject:node]; [contentMatchIndexes addObject:@(i)]; }
    }
    if (!foundNode && contentMatches.count == 1) {
        foundNode = contentMatches[0];
        foundIndex = [contentMatchIndexes[0] unsignedIntegerValue];
    }
    if (!foundNode || foundIndex == NSNotFound) return nil;
    // 从旧 node 拿 contact（发送者）和 chatContact（会话），造新的。
    id contact = nil, chatContact = nil;
    @try { if ([foundNode respondsToSelector:@selector(contact)]) contact = [foundNode contact]; } @catch (__unused NSException *e) {}
    if (!contact) { @try { contact = [foundNode valueForKey:@"m_contact"]; } @catch (__unused NSException *e) {} }
    @try { if ([foundNode respondsToSelector:@selector(chatContact)]) chatContact = [foundNode chatContact]; } @catch (__unused NSException *e) {}
    if (!chatContact) { @try { chatContact = [foundNode valueForKey:@"m_chatContact"]; } @catch (__unused NSException *e) {} }
    id newNode = nil;
    @try {
        Class vmClass = NSClassFromString(@"BaseMessageViewModel");
        if (vmClass && [vmClass respondsToSelector:@selector(createMessageViewModelWithMessageWrap:contact:chatContact:)]) {
            // 转成 id 再调类方法，避免编译器对 Class 类型的方法查找告警（-Werror）。
            newNode = [(id)vmClass createMessageViewModelWithMessageWrap:wrap contact:contact chatContact:chatContact];
        }
    } @catch (__unused NSException *e) {}
    if (!newNode) return nil;
    // 把数组里旧的换成新的。
    @try { [nodes replaceObjectAtIndex:foundIndex withObject:newNode]; } @catch (__unused NSException *e) { return nil; }
    // m_newArrMessageNodeData 里如果也有这条，同样换掉。
    @try {
        NSMutableArray *newNodes = [chatVC valueForKey:@"m_newArrMessageNodeData"];
        if ([newNodes isKindOfClass:[NSMutableArray class]]) {
            NSUInteger idx = [newNodes indexOfObjectIdenticalTo:foundNode];
            if (idx != NSNotFound) [newNodes replaceObjectAtIndex:idx withObject:newNode];
        }
    } @catch (__unused NSException *e) {}
    return newNode;
}

// 小丑保存的真正干活：改 wrap、节点数据里的 wrap、换 view model、
// 直接改可见的 RichTextView、刷新聊天表。编辑页的保存按钮调它。
static void WCGClownDoSave(CMessageWrap *wrap, NSString *currentText, NSString *newText, id richView) {
    if (!wrap || !currentText.length || !newText.length) return;
    // 1. 改 cell 的 wrap（v21 的路）。写失败也不 return——显示还要继续改。
    @try { [wrap setValue:newText forKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    // 2. 改节点数据里的 wrap（让 reload 按新文本渲染、高度重算也对）。
    WCGUpdateClownWrapInNodeData(wrap, currentText, newText);
    // 2b. 换 view model（v32：新建一个按新文本解析好的，替换旧的；
    // 换不成再退回原地改缓存的那条路）。
    id clownNode = WCGReplaceClownViewModel(wrap, currentText, newText);
    if (!clownNode) clownNode = WCGUpdateClownViewModel(wrap, currentText, newText);
    // 3. 直接改点按时抓住的 RichTextView（立即生效，不依赖 reload 和高亮）。
    WCGSetClownTextOnRichView(richView, newText, clownNode);
    // 4. 按更新过的 view model 把 cell 内容重配一遍（新文本），
    // 刷掉 layout，再补一次直接改。
    WCGRefreshChatTableForClown(richView, newText, clownNode);
}

@implementation WCGClownEditViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    // v42：用户截图圈出来的是弹窗外的背景变暗了，不是弹窗本身。
    // 之前 v41 理解错了（以为是弹窗暗，给卡片加了底色托亮；
    // 卡片本身其实是亮的，见截图）。真正变暗的是这层全屏黑色遮罩：
    // 原来是黑色 0.4，浅色下白底直接被压成灰。改成跟随模式——
    // 浅色下只用 0.2（轻微压暗、突出弹窗即可），深色下保持 0.4。
    // 切模式时 traitCollectionDidChange 会再调一遍。
    [self updateDimForCurrentMode];
    // 卡片宽 270pt，跟系统 UIAlertController 一样宽；圆角 13。
    // v40：用户给了 Figma 玻璃样式的参考图——要的是那种毛玻璃：
    // 背景透出来但被磨砂糊住、边缘有一圈淡淡的高光描边。
    // 所以磨砂改成超薄材质（SystemUltraThinMaterial，比之前的
    // SystemMaterial 透得多，背景看得见、但糊着），再给卡片加一圈
    // 1pt 的白边（35% 透明）当边缘高光；透明度滑杆照旧管玻璃层。
    // v75：iOS 26+ 换成系统液态玻璃（UIGlassEffect）：卡片 300 宽、连续曲率圆角 32，
    // 去掉手加的白边和底色托层（系统玻璃自带高光/折射）；按钮改成两个胶囊玻璃按钮
    // （取消 = 普通玻璃，保存 = 蓝色着色玻璃），去掉横竖分割线；输入框改成圆角 12
    // 的浅色填充底。透明度滑杆在玻璃上改管着色浓度（玻璃层不能调 alpha，会失效），
    // 滑到 30% 及以下用 clear 玻璃。iOS 26 以下走原来 v42 的毛玻璃样式，一点不变。
    // 全部用运行时调用，SDK 里没有这些类也能编过。
    Class glassCls = NSClassFromString(@"UIGlassEffect");
    BOOL useGlass = (glassCls != nil);
    CGFloat cardW = useGlass ? 300 : 270;
    CGFloat cardH = 300;
    CGFloat radius = useGlass ? 32 : 13;
    CGFloat cardX = (self.view.bounds.size.width - cardW) / 2;
    CGFloat cardY = (self.view.bounds.size.height - cardH) / 2;
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(cardX, cardY, cardW, cardH)];
    card.backgroundColor = [UIColor clearColor];
    card.layer.cornerRadius = radius;
    if (@available(iOS 13.0, *)) card.layer.cornerCurve = kCACornerCurveContinuous;
    card.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:card];
    self.clownCardView = card;
    self.clownCardOriginalY = cardY;
    CGFloat op = WCGClownPopupOpacity();
    if (useGlass) {
        // 玻璃要露出自己的边缘高光，卡片不裁边、不描边。
        card.layer.masksToBounds = NO;
        NSInteger glassStyle = (op <= 0.3) ? 1 : 0; // 0 = regular，1 = clear
        UIVisualEffect *effect = nil;
        SEL withStyle = sel_registerName("effectWithStyle:");
        if ([glassCls respondsToSelector:withStyle]) {
            effect = ((UIVisualEffect *(*)(id, SEL, NSInteger))objc_msgSend)(glassCls, withStyle, glassStyle);
        } else {
            effect = [[glassCls alloc] init];
        }
        // 着色：跟随模式的底色，浓度由滑杆决定（0.2→0，1.0→0.4）。
        SEL setTint = sel_registerName("setTintColor:");
        if ([effect respondsToSelector:setTint]) {
            CGFloat tintA = (op - 0.2) * 0.5;
            if (tintA < 0) tintA = 0;
            UIColor *tintC = [[UIColor systemBackgroundColor] colorWithAlphaComponent:tintA];
            ((void (*)(id, SEL, id))objc_msgSend)(effect, setTint, tintC);
        }
        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:effect];
        glass.frame = card.bounds;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        glass.layer.cornerRadius = radius;
        if (@available(iOS 13.0, *)) glass.layer.cornerCurve = kCACornerCurveContinuous;
        glass.clipsToBounds = YES;
        [card addSubview:glass];
    } else {
        card.layer.masksToBounds = YES;
        card.layer.borderWidth = 1.0;
        card.layer.borderColor = [[UIColor colorWithWhite:1.0 alpha:0.35] CGColor];
        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
        glass.frame = card.bounds;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        glass.layer.cornerRadius = 13;
        glass.layer.masksToBounds = YES;
        glass.alpha = op;
        [card addSubview:glass];
        UIView *tint = [[UIView alloc] initWithFrame:card.bounds];
        tint.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        tint.backgroundColor = [UIColor systemBackgroundColor];
        tint.alpha = 0.35;
        tint.layer.cornerRadius = 13;
        tint.layer.masksToBounds = YES;
        [card addSubview:tint];
    }
    UIView *content = card;
    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 20, cardW, 22)];
    titleLabel.text = @"小丑改消息";
    titleLabel.font = useGlass ? [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold] : [UIFont boldSystemFontOfSize:17];
    titleLabel.textAlignment = NSTextAlignmentCenter;
    [content addSubview:titleLabel];
    CGFloat sidePad = useGlass ? 20 : 16;
    UILabel *msgLabel = [[UILabel alloc] initWithFrame:CGRectMake(sidePad, 48, cardW - sidePad * 2, 40)];
    msgLabel.text = @"只改这条消息在你手机上的显示，不会发给对方，也不会改对方看到的内容。";
    msgLabel.font = [UIFont systemFontOfSize:13];
    msgLabel.textColor = [UIColor secondaryLabelColor];
    msgLabel.numberOfLines = 0;
    msgLabel.textAlignment = NSTextAlignmentCenter;
    [content addSubview:msgLabel];
    // 多行输入框：玻璃样式下是圆角 12 的浅色填充底、无描边；旧样式照旧细边框。
    CGFloat tvH = useGlass ? 100 : 90;
    UITextView *tv = [[UITextView alloc] initWithFrame:CGRectMake(sidePad, 96, cardW - sidePad * 2, tvH)];
    tv.text = self.clownCurrentText;
    tv.font = [UIFont systemFontOfSize:16];
    if (useGlass) {
        tv.backgroundColor = [UIColor tertiarySystemFillColor];
        tv.layer.cornerRadius = 12;
        if (@available(iOS 13.0, *)) tv.layer.cornerCurve = kCACornerCurveContinuous;
        tv.clipsToBounds = YES;
        tv.textContainerInset = UIEdgeInsetsMake(10, 8, 10, 8);
    } else {
        tv.backgroundColor = [UIColor clearColor];
        tv.layer.borderColor = [UIColor separatorColor].CGColor;
        tv.layer.borderWidth = 0.5;
        tv.layer.cornerRadius = 6;
        tv.textContainerInset = UIEdgeInsetsMake(8, 6, 8, 6);
    }
    [content addSubview:tv];
    self.clownTextView = tv;
    tv.delegate = self;
    [tv becomeFirstResponder];
    // 一键删除按钮，放在输入框右下角；有内容显示、没内容隐藏。
    UIButton *clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    clearBtn.frame = CGRectMake(sidePad + (cardW - sidePad * 2) - 6 - 24, 96 + tvH - 6 - 24, 24, 24);
    [clearBtn setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    clearBtn.tintColor = [UIColor systemGrayColor];
    clearBtn.hidden = (tv.text.length == 0);
    [clearBtn addTarget:self action:@selector(onClownEditClear) forControlEvents:UIControlEventTouchUpInside];
    [content addSubview:clearBtn];
    self.clownClearButton = clearBtn;
    SEL glassCfgSel = sel_registerName("glassButtonConfiguration");
    SEL prominentCfgSel = sel_registerName("prominentGlassButtonConfiguration");
    BOOL glassButtons = NO;
    if (useGlass) {
        if (@available(iOS 15.0, *)) {
            glassButtons = [UIButtonConfiguration respondsToSelector:glassCfgSel] && [UIButtonConfiguration respondsToSelector:prominentCfgSel];
        }
    }
    if (glassButtons) {
        if (@available(iOS 15.0, *)) {
            // 两个胶囊玻璃按钮并排：左取消（普通玻璃），右保存（蓝色着色玻璃）。
            CGFloat btnH = 48;
            CGFloat gap = 12;
            CGFloat btnW = (cardW - sidePad * 2 - gap) / 2;
            CGFloat btnY = cardH - sidePad - btnH;
            UIButtonConfiguration *cancelCfg = ((UIButtonConfiguration *(*)(id, SEL))objc_msgSend)([UIButtonConfiguration class], glassCfgSel);
            cancelCfg.title = @"取消";
            cancelCfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
            cancelCfg.baseForegroundColor = [UIColor labelColor];
            UIButton *cancelBtn = [UIButton buttonWithConfiguration:cancelCfg primaryAction:nil];
            cancelBtn.frame = CGRectMake(sidePad, btnY, btnW, btnH);
            [cancelBtn addTarget:self action:@selector(onClownEditCancel) forControlEvents:UIControlEventTouchUpInside];
            [content addSubview:cancelBtn];
            UIButtonConfiguration *saveCfg = ((UIButtonConfiguration *(*)(id, SEL))objc_msgSend)([UIButtonConfiguration class], prominentCfgSel);
            saveCfg.title = @"保存";
            saveCfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
            saveCfg.baseBackgroundColor = [UIColor systemBlueColor];
            saveCfg.baseForegroundColor = [UIColor whiteColor];
            saveCfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *attrs) {
                NSMutableDictionary *m = [attrs mutableCopy];
                m[NSFontAttributeName] = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
                return m;
            };
            UIButton *saveBtn = [UIButton buttonWithConfiguration:saveCfg primaryAction:nil];
            saveBtn.frame = CGRectMake(sidePad + btnW + gap, btnY, btnW, btnH);
            [saveBtn addTarget:self action:@selector(onClownEditSave) forControlEvents:UIControlEventTouchUpInside];
            [content addSubview:saveBtn];
        }
    } else {
        // 旧样式按钮行（跟系统老弹窗一样：44 高，左右两个按钮，中间竖线，上面横线）。
        CGFloat btnY = cardH - 44;
        UIView *sepH = [[UIView alloc] initWithFrame:CGRectMake(0, btnY, cardW, 0.5)];
        sepH.backgroundColor = [UIColor separatorColor];
        [content addSubview:sepH];
        UIView *sepV = [[UIView alloc] initWithFrame:CGRectMake(cardW / 2, btnY, 0.5, 44)];
        sepV.backgroundColor = [UIColor separatorColor];
        [content addSubview:sepV];
        UIButton *cancelBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        cancelBtn.frame = CGRectMake(0, btnY, cardW / 2, 44);
        [cancelBtn setTitle:@"取消" forState:UIControlStateNormal];
        [cancelBtn setTitleColor:[UIColor systemBlueColor] forState:UIControlStateNormal];
        [cancelBtn addTarget:self action:@selector(onClownEditCancel) forControlEvents:UIControlEventTouchUpInside];
        [content addSubview:cancelBtn];
        UIButton *saveBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        saveBtn.frame = CGRectMake(cardW / 2, btnY, cardW / 2, 44);
        [saveBtn setTitle:@"保存" forState:UIControlStateNormal];
        [saveBtn setTitleColor:[UIColor systemBlueColor] forState:UIControlStateNormal];
        saveBtn.titleLabel.font = [UIFont boldSystemFontOfSize:17];
        [saveBtn addTarget:self action:@selector(onClownEditSave) forControlEvents:UIControlEventTouchUpInside];
        [content addSubview:saveBtn];
    }
    // 键盘监听：弹起时卡片上移（保存按钮留在键盘上面），收起时卡片回原位。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onClownKeyboardWillShow:) name:UIKeyboardWillShowNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onClownKeyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// v42：背景遮罩跟随模式——浅色 0.2、深色 0.4。
- (void)updateDimForCurrentMode {
    BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    CGFloat dimAlpha = isDark ? 0.4 : 0.2;
    self.view.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:dimAlpha];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self updateDimForCurrentMode];
}

- (void)onClownKeyboardWillShow:(NSNotification *)note {
    if (!self.clownCardView) return;
    CGRect kbFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    // 键盘 frame 是屏幕坐标；本页是全屏 modal，view 的高就是屏幕高。
    CGFloat kbTop = self.view.bounds.size.height - kbFrame.size.height;
    CGFloat cardBottom = self.clownCardView.frame.origin.y + self.clownCardView.frame.size.height;
    CGFloat overlap = cardBottom - kbTop + 12;
    if (overlap <= 0) return;
    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions options = ([note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue] << 16);
    [UIView animateWithDuration:duration delay:0 options:options animations:^{
        CGRect f = self.clownCardView.frame;
        f.origin.y = self.clownCardOriginalY - overlap;
        self.clownCardView.frame = f;
    } completion:nil];
}

- (void)onClownKeyboardWillHide:(NSNotification *)note {
    if (!self.clownCardView) return;
    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions options = ([note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue] << 16);
    [UIView animateWithDuration:duration delay:0 options:options animations:^{
        CGRect f = self.clownCardView.frame;
        f.origin.y = self.clownCardOriginalY;
        self.clownCardView.frame = f;
    } completion:nil];
}

- (void)onClownEditCancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

// 一键删除：清空输入框，按钮随之隐藏，键盘保持弹着。
- (void)onClownEditClear {
    self.clownTextView.text = @"";
    self.clownClearButton.hidden = YES;
    [self.clownTextView becomeFirstResponder];
}

// 输入框内容一变就同步 x 按钮的显隐（有内容显示、没内容隐藏）。
- (void)textViewDidChange:(UITextView *)textView {
    self.clownClearButton.hidden = (textView.text.length == 0);
}

- (void)onClownEditSave {
    NSString *newText = self.clownTextView.text ?: @"";
    CMessageWrap *wrap = self.clownWrap;
    NSString *currentText = self.clownCurrentText;
    id richView = self.clownRichView;
    [self dismissViewControllerAnimated:YES completion:nil];
    if (!newText.length) return;
    WCGClownDoSave(wrap, currentText, newText, richView);
}

@end

void WCGShowClownEdit(CMessageWrap *wrap, NSString *currentText, id richView) {
    if (!wrap || !currentText.length) return;
    UIViewController *vc = WCGTopmostViewController();
    if (!vc) return;
    WCGClownEditViewController *editVC = [[WCGClownEditViewController alloc] init];
    editVC.clownWrap = wrap;
    editVC.clownCurrentText = currentText;
    editVC.clownRichView = richView;
    editVC.modalPresentationStyle = UIModalPresentationOverFullScreen;
    editVC.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [vc presentViewController:editVC animated:YES completion:nil];
}

// 小丑保存后刷新聊天表。
// v26：view model 已经改成新文本了，这里再用 reloadData 按 view model
// 把 cell 内容重配一遍（新文本），刷掉 layout，再补一次直接改。
// （v24 删 reloadData 是因为当时 view model 还是旧文本，reload 会打回旧文本；
//  现在 view model 是新的，reload 反而是让显示变新的正路。）
// 小丑编辑框：预填当前文本，保存就把 wrap 的 m_nsContent 改成新文本再刷新。
// 只改本机内存里的 wrap，不发给对方、不改对方看到的内容。
// 注意：头文件里 CMessageWrap 只有 m_nsContent 的 getter，没有 setter，
// 所以用 KVC 直接写 ivar（setValue:forKey: 找不到 setter 时会写 ivar）。
// richView 是点按那一刻抓住的 RichTextView（调用方点按时传进来）：
// 保存时高亮已经没了，必须靠点按时抓住的这个引用直接改显示。
// v37：用户反馈——弹窗样式改好了（v36 的系统弹窗），但自动换行没了。
// 系统 UIAlertController 只支持单行输入框，做不到换行；
// 所以改回自定义页，但这次按系统弹窗的尺寸重做（卡片宽 270pt，
// 跟系统弹窗一样宽，圆角 13，按钮 44 高），样子跟系统弹窗贴近，
// 里面的输入框是多行 UITextView，内容到一定长度自动换行。
static void WCGRefreshChatTableForClown(id richView, NSString *newText, id node) {
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return;
    UITableView *tv = WCGFindTableView(chatVC.view);
    if (!tv) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        // 按更新过的 view model 把 cell 内容重配一遍（新文本）。
        [tv reloadData];
        // 刷掉待处理的 layout，再补一次直接改。
        [tv layoutIfNeeded];
        WCGSetClownTextOnRichView(richView, newText, node);
    });
}

// MMMenuItem，菜单控制器再拿去显示。所以最正的插入点就是这个方法：
// %orig 拿回原数组，开关开、且本条消息有文本（getCurrentMessageWrap.m_nsContent
// 非空）时，追加一个 initWithTitle:@"复用" 的 MMMenuItem，点按走 actionBlock。
// 图片/语音/表情包的 cell 不是 TextMessageCellView，本来就不会走到这里，
// 天然只对纯文本消息生效。
// updateWithData: 的追加逻辑保留作兜底（已做去重，同一菜单不会出现两个「复用」）。

%hook TextMessageCellView
- (id)operationMenuItems {
    id origItems = %orig;
    @try {
        // 隐藏按钮：按名字把对应项拿掉（开关关了也照样隐藏，这是独立设置）。
        NSSet *hidden = WCGHiddenMenuTitles();
        NSMutableArray *arr = nil;
        if ([origItems isKindOfClass:[NSMutableArray class]]) arr = origItems;
        else if ([origItems isKindOfClass:[NSArray class]]) arr = [origItems mutableCopy];
        if (!arr) arr = [NSMutableArray array];
        if (hidden.count) {
            NSMutableArray *kept = [NSMutableArray array];
            for (id it in arr) {
                NSString *t = nil;
                @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                if (![hidden containsObject:t]) [kept addObject:it];
            }
            arr = kept;
        }
        NSString *text = WCGTextFromCellView(self);
        NSUInteger count = [arr respondsToSelector:@selector(count)] ? [arr count] : 0;
        WCGHookLog([NSString stringWithFormat:@"operationMenuItems: items=%lu textLen=%lu", (unsigned long)count, (unsigned long)text.length]);
        if (!text.length) return arr;
        // 「复制」那一项：复用和小丑的图标颜色都跟它取齐。
        id copyItem = nil;
        for (id it in arr) {
            NSString *t = nil;
            @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
            if ([t isEqualToString:@"复制"]) { copyItem = it; break; }
        }
        // 「复用」：开关开才加（已有就不再加）。
        if (WCGSwitchEnabled()) {
            BOOL hasReuse = NO;
            for (id it in arr) {
                NSString *t = nil;
                @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                if ([t isEqualToString:@"复用"]) hasReuse = YES;
            }
            if (!hasReuse && ![hidden containsObject:@"复用"]) {
                MMMenuItem *wcgItem = [[%c(MMMenuItem) alloc] initWithTitle:@"复用"];
                NSString *wcgText = [text copy];
                // 图标：SF Symbol 上下双箭头，拿不到再复用「复制」那一项的图标。
                UIImage *wcgIcon = WCGReuseMenuIcon(copyItem);
                if (wcgIcon) {
                    [wcgItem setValue:wcgIcon forKey:@"iconImage"];
                    WCGHookLog(@"operationMenuItems: reuse icon set");
                }
                // 让点按拦截那条路也有文本可用（updateWithData 不一定先跑）。
                gWCGPendingText = [text copy];
                [wcgItem setActionBlock:^(id item) {
                    WCGHookLog(@"actionBlock 复用: fired");
                    WCGHideMenu();
                    WCGFillInputBox(wcgText);
                }];
                // 兜底：万一点按不走 actionBlock 而是走 target/action 分发，
                // 下面 onWCGMenuItem: 会接住。
                [wcgItem setTarget:self];
                wcgItem.action = @selector(onWCGMenuItem:);
                [arr addObject:wcgItem];
                WCGHookLog(@"operationMenuItems: appended 复用");
            }
        }
        // 「小丑」：开关开才加（已有就不再加），点后弹编辑框改消息本地显示。
        if (WCGClownEnabled()) {
            BOOL hasClown = NO;
            for (id it in arr) {
                NSString *t = nil;
                @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                if ([t isEqualToString:@"小丑"]) hasClown = YES;
            }
            if (!hasClown && ![hidden containsObject:@"小丑"]) {
                CMessageWrap *clownWrap = nil;
                @try { if ([self respondsToSelector:@selector(getCurrentMessageWrap)]) clownWrap = [self getCurrentMessageWrap]; } @catch (__unused NSException *e) {}
                if (clownWrap) {
                    gWCGClownWrap = clownWrap;
                    NSString *clownText = [text copy];
                    // 点按时要直接改显示的 RichTextView：现在就抓住
                    // （self 就是这条消息的 cellView），保存时高亮已经没了，靠它改显示。
                    id clownRich = nil;
                    @try { if ([self respondsToSelector:@selector(getRichTextView)]) clownRich = [self getRichTextView]; } @catch (__unused NSException *e) {}
                    if (!clownRich) { @try { clownRich = [self valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {} }
                    if (!clownRich) clownRich = WCGFindRichTextViewInView(self);
                    MMMenuItem *clownItem = [[%c(MMMenuItem) alloc] initWithTitle:@"小丑"];
                    // 图标：SF Symbol 戏剧面具，颜色跟「复制」取齐。
                    UIImage *clownIcon = WCGClownMenuIcon(copyItem);
                    if (clownIcon) {
                        [clownItem setValue:clownIcon forKey:@"iconImage"];
                        WCGHookLog(@"operationMenuItems: clown icon set");
                    }
                    [clownItem setActionBlock:^(id item) {
                        WCGHookLog(@"actionBlock 小丑: fired");
                        WCGHideMenu();
                        WCGShowClownEdit(clownWrap, clownText, clownRich);
                    }];
                    // 兜底：万一点按不走 actionBlock 而是走 target/action 分发，
                    // 下面 onClownMenuItem: 会接住。
                    [clownItem setTarget:self];
                    clownItem.action = @selector(onClownMenuItem:);
                    [arr addObject:clownItem];
                    WCGHookLog(@"operationMenuItems: appended 小丑");
                }
            }
        }
        return arr;
    } @catch (NSException *e) {
        WCGHookLog([NSString stringWithFormat:@"operationMenuItems EXCEPTION: %@", e]);
        return origItems;
    }
}

// 兜底回调：菜单点按走 target/action 分发时调用。
- (void)onWCGMenuItem:(id)sender {
    @try {   // 0.0-8 A8
        WCGHookLog(@"onWCGMenuItem: fired");
        NSString *text = WCGTextFromCellView(self);
        if (!text.length) return;
        WCGHideMenu();
        WCGFillInputBox(text);
    } @catch (__unused NSException *e) {}
}

// 小丑回调：菜单点按走 target/action 分发时调用，弹编辑框改消息本地显示。
- (void)onClownMenuItem:(id)sender {
    @try {   // 0.0-8 A8
        WCGHookLog(@"onClownMenuItem: fired");
        CMessageWrap *wrap = nil;
        @try { if ([self respondsToSelector:@selector(getCurrentMessageWrap)]) wrap = [self getCurrentMessageWrap]; } @catch (__unused NSException *e) {}
        if (!wrap) wrap = WCGCurrentLongPressedWrap();
        if (!wrap) return;
        NSString *text = WCGTextFromWrap(wrap);
        if (!text.length) text = WCGTextFromCellView(self);
        if (!text.length) return;
        // self 就是这条消息的 cellView，直接拿它的 RichTextView（点按时抓住，保存时用）。
        id richView = nil;
        @try { if ([self respondsToSelector:@selector(getRichTextView)]) richView = [self getRichTextView]; } @catch (__unused NSException *e) {}
        if (!richView) { @try { richView = [self valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {} }
        if (!richView) richView = WCGFindRichTextViewInView(self);
        WCGHideMenu();
        WCGShowClownEdit(wrap, text, richView);
    } @catch (__unused NSException *e) {}
}
%end
NSString *WCGSwipeActionName(BOOL left) {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:left ? kWCGKeySwipeLeftAction : kWCGKeySwipeRightAction];
    if (v.length) return v;
    return left ? @"复读" : @"引用";
}

// ---------- 0.0-5 新增功能 ----------
// 圆角头像 + 消息滑动手势（左/右滑动作在设置里选）+ 快速定位引用回原位
// + 聊天页搜索按钮 + 隐藏备注下原群名 + 退出群聊提示。
char kWCGSwipeInstalledKey;
BOOL gWCGSearchNavWasHidden = NO;

// 滑动时要一起移动的视图：手指所在的那一行，加上同一条消息被切出来的其它行（长消息）。
UIView *WCGFindMsgCellViewIn(UIView *v, int depth) {
    static Class cls = nil;
    if (!cls) cls = NSClassFromString(@"CommonMessageCellView");
    if (!v || !cls || depth < 0) return nil;
    if ([v isKindOfClass:cls]) return v;
    for (UIView *sv in v.subviews) { UIView *f = WCGFindMsgCellViewIn(sv, depth - 1); if (f) return f; }
    return nil;
}
static NSArray *WCGSwipeMoveTargets(UIView *cellView) {
    UITableViewCell *tc = nil; UITableView *tv = nil;
    for (UIView *v = cellView; v; v = v.superview) {
        if (!tc && [v isKindOfClass:[UITableViewCell class]]) tc = (UITableViewCell *)v;
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    }
    if (!tc || !tv) return @[cellView];
    NSMutableArray *res = [NSMutableArray arrayWithObject:tc];
    CMessageWrap *w = WCGWrapForCellView(cellView);
    unsigned int loc = WCGWrapLocalID(w);
    for (UITableViewCell *c in tv.visibleCells) {
        if (c == tc) continue;
        UIView *cv = WCGFindMsgCellViewIn(c.contentView, 5);
        if (!cv) continue;
        CMessageWrap *w2 = WCGWrapForCellView(cv);
        if (!w2) continue;
        if (w2 == w || (loc && WCGWrapLocalID(w2) == loc)) [res addObject:c];
    }
    // 同一行里如果有多个消息视图（切片在同一 cell 里），整行已经一起动了
    WCGDiagLog([NSString stringWithFormat:@"swipe targets=%lu", (unsigned long)res.count]);
    return res;
}

// ---------- 复读（0.0-6 重做）----------
// 复读 = 把这条消息一模一样地再发到当前对话。0.0-6 第一版发送失败时会退回
// 「填入输入框」，看起来就成了复用——这个退路去掉了，失败只提示。
static id WCGMsgMgr(void) {
    @try { id center = [[%c(MMContext) currentContext] serviceCenter]; return [center getService:NSClassFromString(@"CMessageMgr")]; }
    @catch (__unused NSException *e) { return nil; }
}
static NSString *WCGSelfUserName(void) {
    id me = WCGSelfContact();
    @try { if ([me respondsToSelector:@selector(m_nsUsrName)]) return [me m_nsUsrName]; } @catch (__unused NSException *e) {}
    return nil;
}
static BOOL WCGSendTextVia(UIViewController *chatVC, NSString *chat, NSString *text) {
    SEL as = @selector(AsyncSendMessage:replyingMsg:referPartialInfo:isPasted:);
    if (chatVC && [chatVC respondsToSelector:as]) {
        @try { [(BaseMsgContentViewController *)chatVC AsyncSendMessage:text replyingMsg:nil referPartialInfo:nil isPasted:NO];
               WCGDiagLog(@"repeat text via AsyncSendMessage"); return YES; }
        @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"repeat AsyncSendMessage EXC %@", e.reason]); }
    } else WCGDiagLog(@"repeat: chatVC lacks AsyncSendMessage");
    // 退路：自己造一条文本消息交给 CMessageMgr 发
    id mgr = WCGMsgMgr();
    NSString *me = WCGSelfUserName();
    Class wc = NSClassFromString(@"CMessageWrap");
    SEL initT = NSSelectorFromString(@"initWithMsgType:");
    if (mgr && me.length && chat.length && wc && [wc instancesRespondToSelector:initT] && [mgr respondsToSelector:@selector(AddMsg:MsgWrap:)]) {
        @try {
            id nw = ((id (*)(id, SEL, int))objc_msgSend)([wc alloc], initT, 1);
            [nw setValue:me forKey:@"m_nsFromUsr"];
            [nw setValue:chat forKey:@"m_nsToUsr"];
            [nw setValue:text forKey:@"m_nsContent"];
            [nw setValue:@((unsigned int)[[NSDate date] timeIntervalSince1970]) forKey:@"m_uiCreateTime"];
            [nw setValue:@1 forKey:@"m_uiStatus"];
            [(CMessageMgr *)mgr AddMsg:chat MsgWrap:nw];
            WCGDiagLog(@"repeat text via CMessageMgr AddMsg");
            return YES;
        } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"repeat AddMsg EXC %@", e.reason]); }
    }
    return NO;
}
// 诊断（r5 定点版）：只扫微信自己的类。CMessageMgr 里和转发/重发/上传有关的方法，
// 加上类名像「转发逻辑」的类，带参数类型编码，给下一版接转发用。每次启动只扫一次。
static void WCGScanForwardAPIs(void) {
    static BOOL done = NO;
    if (done) return; done = YES;
    NSMutableArray *out = [NSMutableArray array];
    NSArray *mgrKeys = @[@"orward", @"esend", @"pload", @"AppMsg", @"SendMsg"];
    NSArray *clsKeys = @[@"ForwardMessageLogic", @"ForwardLogic", @"MsgForward", @"ForwardMgr", @"ForwardService", @"ForwardHelper", @"ForwardUtil"];
    void (^dump)(Class, NSArray *) = ^(Class cls, NSArray *keys) {
        NSMutableArray *ms = [NSMutableArray array];
        for (int meta = 0; meta < 2; meta++) {
            Class c = meta ? object_getClass((id)cls) : cls;
            unsigned int mc = 0; Method *ml = class_copyMethodList(c, &mc);
            for (unsigned int j = 0; j < mc && ms.count < 16; j++) {
                NSString *mn = NSStringFromSelector(method_getName(ml[j]));
                BOOL hit = NO;
                for (NSString *k in keys) if ([mn rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) { hit = YES; break; }
                if (!hit) continue;
                const char *enc = method_getTypeEncoding(ml[j]);
                [ms addObject:[NSString stringWithFormat:@"%@%@[%s]", meta ? @"+" : @"-", mn, enc ?: ""]];
            }
            free(ml);
        }
        if (ms.count) [out addObject:[NSString stringWithFormat:@"%s{%@}", class_getName(cls), [ms componentsJoinedByString:@" "]]];
    };
    Class mgr = NSClassFromString(@"CMessageMgr");
    if (mgr) dump(mgr, mgrKeys);
    unsigned int n = 0;
    Class *all = objc_copyClassList(&n);
    for (unsigned int i = 0; i < n && out.count < 24; i++) {
        const char *img = class_getImageName(all[i]);
        if (!img || !strstr(img, ".app/")) continue;   // 只要微信自己的二进制里的类
        NSString *cn = [NSString stringWithUTF8String:class_getName(all[i]) ?: ""];
        BOOL hit = NO;
        for (NSString *k in clsKeys) if ([cn containsString:k]) { hit = YES; break; }
        if (!hit || [cn hasPrefix:@"WC"] || [cn hasPrefix:@"WA"] || [cn hasPrefix:@"WWK"]) continue;
        dump(all[i], @[@"orward", @"send", @"Contact", @"init"]);
    }
    free(all);
    NSString *line = [NSString stringWithFormat:@"fwd scan2: %@", [out componentsJoinedByString:@" | "]];
    if (line.length > 3500) line = [line substringToIndex:3500];
    WCGDiagLog(line);
}
// 去掉群消息正文前面的「wxid_xxx:\n」
static NSString *WCGStripSenderPrefix(NSString *c) {
    if (![c isKindOfClass:[NSString class]]) return c;
    NSRange r = [c rangeOfString:@":\n"];
    if (r.location != NSNotFound && r.location > 0 && r.location < 64) {
        NSString *head = [c substringToIndex:r.location];
        if ([head rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location == NSNotFound &&
            [head rangeOfString:@"<"].location == NSNotFound)
            return [c substringFromIndex:r.location + 2];
    }
    return c;
}
// 方案 A：完整复制原消息（类型、原始 XML、附件路径等字段都不变），换成当前对话后交给 CMessageMgr 发
static BOOL WCGCloneAndSend(CMessageWrap *wrap, NSString *chat) {
    id mgr = WCGMsgMgr();
    NSString *me = WCGSelfUserName();
    if (!mgr || !me.length || !chat.length || ![mgr respondsToSelector:@selector(AddMsg:MsgWrap:)]) {
        WCGDiagLog(@"repeat clone: mgr/me/chat missing"); return NO;
    }
    id nw = nil;
    @try {
        if ([wrap respondsToSelector:@selector(copyWithZone:)]) nw = [wrap copy];
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"repeat copy EXC %@", e.reason]); nw = nil; }
    if (!nw) {
        // 不支持 copy：同类型新建一条，把 m_ 开头的字段逐个抄过去
        unsigned int type = 0;
        @try { type = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) {}
        SEL initT = NSSelectorFromString(@"initWithMsgType:");
        if (![[wrap class] instancesRespondToSelector:initT]) { WCGDiagLog(@"repeat clone: no initWithMsgType:"); return NO; }
        nw = ((id (*)(id, SEL, int))objc_msgSend)([[wrap class] alloc], initT, (int)type);
        NSSet *skip = [NSSet setWithArray:@[@"m_uiMesLocalID", @"m_n64MesSvrID", @"m_nsFromUsr", @"m_nsToUsr", @"m_uiCreateTime", @"m_uiStatus", @"m_nsRealChatUsr", @"m_uiMessageType"]];
        for (Class c = [wrap class]; c && c != [NSObject class]; c = class_getSuperclass(c)) {
            unsigned int ic = 0; Ivar *iv = class_copyIvarList(c, &ic);
            for (unsigned int i = 0; i < ic; i++) {
                const char *nm = ivar_getName(iv[i]);
                if (!nm) continue;
                NSString *key = [NSString stringWithUTF8String:nm];
                if ([key hasPrefix:@"_"]) key = [key substringFromIndex:1];
                if (![key hasPrefix:@"m_"] || [skip containsObject:key]) continue;
                @try { id val = [wrap valueForKey:key]; if (val) [nw setValue:val forKey:key]; } @catch (__unused NSException *e) {}
            }
            free(iv);
        }
    }
    @try {
        NSString *content = [wrap valueForKey:@"m_nsContent"];
        @try { [nw setValue:@0 forKey:@"m_uiMesLocalID"]; } @catch (__unused NSException *e) {}
        @try { [nw setValue:@0 forKey:@"m_n64MesSvrID"]; } @catch (__unused NSException *e) {}
        @try { [nw setValue:nil forKey:@"m_nsRealChatUsr"]; } @catch (__unused NSException *e) {}
        [nw setValue:me forKey:@"m_nsFromUsr"];
        [nw setValue:chat forKey:@"m_nsToUsr"];
        if ([content isKindOfClass:[NSString class]]) [nw setValue:WCGStripSenderPrefix(content) forKey:@"m_nsContent"];
        [nw setValue:@((unsigned int)[[NSDate date] timeIntervalSince1970]) forKey:@"m_uiCreateTime"];
        @try { [nw setValue:@1 forKey:@"m_uiStatus"]; } @catch (__unused NSException *e) {}
        [(CMessageMgr *)mgr AddMsg:chat MsgWrap:nw];
        WCGDiagLog(@"repeat via clone AddMsg");
        return YES;
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"repeat clone EXC %@", e.reason]); }
    return NO;
}
// 引用消息的退路：用微信自己的「引用发送」，正文 + 引用原消息
static BOOL WCGResendQuote(UIViewController *chatVC, CMessageWrap *wrap) {
    if (!chatVC || ![chatVC respondsToSelector:@selector(AsyncSendMessage:replyingMsg:referPartialInfo:isPasted:)]) return NO;
    NSString *content = nil;
    @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    if (![content isKindOfClass:[NSString class]]) return NO;
    NSString *refer = WCGXMLFirstTag(content, @"refermsg");
    long long sid = [WCGXMLFirstTag(refer ?: @"", @"svrid") longLongValue];
    NSString *text = WCGTextFromWrap(wrap);
    if (!text.length) return NO;
    id referWrap = nil;
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    for (id node in ([nodes isKindOfClass:[NSArray class]] ? nodes : @[])) {
        CMessageWrap *w = WCGWrapFromObject(node);
        long long s2 = 0;
        @try { s2 = [[w valueForKey:@"m_n64MesSvrID"] longLongValue]; } @catch (__unused NSException *e) {}
        if (sid && s2 == sid) { referWrap = w; break; }
    }
    if (!referWrap) { WCGDiagLog(@"repeat quote: refer msg not loaded"); return NO; }
    @try {
        [(BaseMsgContentViewController *)chatVC AsyncSendMessage:text replyingMsg:referWrap referPartialInfo:nil isPasted:NO];
        WCGDiagLog(@"repeat quote via AsyncSendMessage replyingMsg");
        return YES;
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"repeat quote EXC %@", e.reason]); }
    return NO;
}
// 0.0-6 r6：走微信自己的「直接转发（不弹确认）」：ForwardMessageLogicController
// -forwardNoConfirmForMsgList:toContacts:（诊断 fwd scan2 里扫到的，参数都是数组）。
// 文件、图片、视频等带附件的消息，由微信自己处理上传/秒传，对方收到的和原消息一样。
// 0.0-9：转发接口在不在（表情复读按它决定走转发还是克隆）
static BOOL WCGForwardAvailable(void) {
    Class fc = NSClassFromString(@"ForwardMessageLogicController");
    return fc && [fc instancesRespondToSelector:NSSelectorFromString(@"forwardNoConfirmForMsgList:toContacts:")];
}
static BOOL WCGForwardToChat(UIViewController *chatVC, CMessageWrap *wrap, NSString *chat) {
    Class fc = NSClassFromString(@"ForwardMessageLogicController");
    SEL sel = NSSelectorFromString(@"forwardNoConfirmForMsgList:toContacts:");
    if (!fc || ![fc instancesRespondToSelector:sel] || !wrap) { WCGDiagLog(@"repeat fwd: api missing"); return NO; }
    id contact = nil;
    SEL gcc = NSSelectorFromString(@"getChatContact");
    @try { if (chatVC && [chatVC respondsToSelector:gcc]) contact = ((id (*)(id, SEL))objc_msgSend)(chatVC, gcc); } @catch (__unused NSException *e) {}
    if (!contact && chat.length) {
        @try {
            id center = [[%c(MMContext) currentContext] serviceCenter];
            id mgr = [center getService:%c(CContactMgr)];
            if ([mgr respondsToSelector:@selector(getContactByName:)]) contact = [mgr getContactByName:chat];
        } @catch (__unused NSException *e) {}
    }
    if (!contact) { WCGDiagLog(@"repeat fwd: no contact"); return NO; }
    static id keep = nil;   // 转发是异步的，留住控制器直到下一次
    @try {
        id logic = [[fc alloc] init];
        keep = logic; (void)keep;
        (void)keep;
        ((void (*)(id, SEL, id, id))objc_msgSend)(logic, sel, @[wrap], @[contact]);
        WCGDiagLog(@"repeat via forwardNoConfirm");
        return YES;
    } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"repeat fwd EXC %@", e.reason]); }
    return NO;
}
static void WCGRepeatSend(UIViewController *chatVC, CMessageWrap *wrap) {
    unsigned int type = 0;
    @try { type = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) {}
    NSString *chat = WCGSortChatNameOfWrap(wrap);
    if (!chat.length && chatVC) chat = WCGSortChatNameForVC(chatVC);
    NSString *content = nil;
    @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    BOOL isQuote = [content isKindOfClass:[NSString class]] && [content containsString:@"<refermsg>"];
    WCGDiagLog([NSString stringWithFormat:@"repeat type=%u quote=%d chat=%@", type, isQuote, chat.length ? @"ok" : @"nil"]);
    BOOL ok = NO;
    if (type == 1) {
        NSString *t = WCGTextFromWrap(wrap);
        if (t.length) ok = WCGSendTextVia(chatVC, chat, t);
    } else if (type == 49 && [content isKindOfClass:[NSString class]] && [WCGXMLFirstTag(content, @"type") isEqualToString:@"6"]) {
        // 0.0-6 r5：文件克隆只发出了描述 XML、没传文件，对方看到乱码。r6 改走微信转发；转发不行就不发，不再克隆。
        ok = WCGForwardToChat(chatVC, wrap, chat);
        if (!ok) WCGScanForwardAPIs();
    } else if (type == 47 || (type == 49 && [content isKindOfClass:[NSString class]] && [WCGXMLFirstTag(content, @"type") isEqualToString:@"8"])) {
        // 0.0-9：GIF / 表情包（47）和 appmsg 表情（49 里 type=8）克隆后 AddMsg 不走上传，发出去就是红色感叹号。
        // 先走微信转发（微信自己处理表情上传 / 秒传）；转发接口不存在才退回克隆。
        BOOL fwdAvail = WCGForwardAvailable();
        if (fwdAvail) ok = WCGForwardToChat(chatVC, wrap, chat);
        else ok = WCGCloneAndSend(wrap, chat);
        WCGDiagLog([NSString stringWithFormat:@"repeat emoticon type=%u path=%@ ok=%d", type, fwdAvail ? @"forward" : @"clone(fwd missing)", ok]);   // 0.0-9
    } else {
        ok = WCGCloneAndSend(wrap, chat);
        if (!ok && isQuote) ok = WCGResendQuote(chatVC, wrap);
    }
    if (!ok) WCGShowToast(@"复读没发出去，回传「功能诊断」给我");
}

// 复用：只认文字。图片拷到剪贴板，其它类型提示。
static void WCGReuseFromCell(UIView *cellView, CMessageWrap *wrap) {
    unsigned int type = 0;
    @try { type = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) {}
    if (type == 3) {
        // r5：气泡里的图不一定是 UIImageView（微信有时直接画在图层上），两种都找，取面积最大的。
        UIImage *best = nil; CGFloat area = 0; int ivs = 0, layers = 0;
        NSMutableArray *stack = [NSMutableArray arrayWithObject:cellView];
        while (stack.count) {
            UIView *v = stack.lastObject; [stack removeLastObject];
            [stack addObjectsFromArray:v.subviews];
            if (v.hidden || v.alpha < 0.01) continue;
            CGFloat a = v.bounds.size.width * v.bounds.size.height;
            if (v.bounds.size.width < 30 || v.bounds.size.height < 30 || a <= area) continue;
            UIImage *im = nil;
            if ([v isKindOfClass:[UIImageView class]]) { im = [(UIImageView *)v image]; if (im) ivs++; }
            if (!im) {
                id c = v.layer.contents;
                if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) {
                    im = [UIImage imageWithCGImage:(__bridge CGImageRef)c scale:[UIScreen mainScreen].scale orientation:UIImageOrientationUp];
                    layers++;
                }
            }
            if (!im) {
                for (CALayer *sl in v.layer.sublayers) {
                    id c = sl.contents;
                    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID() && sl.bounds.size.width >= 30) {
                        im = [UIImage imageWithCGImage:(__bridge CGImageRef)c scale:[UIScreen mainScreen].scale orientation:UIImageOrientationUp];
                        layers++; break;
                    }
                }
            }
            if (im) { area = a; best = im; }
        }
        WCGDiagLog([NSString stringWithFormat:@"reuse img iv=%d layer=%d best=%@", ivs, layers,
            best ? NSStringFromCGSize(best.size) : @"nil"]);
        if (best) {
            NSData *png = UIImagePNGRepresentation(best);
            if (png.length) [[UIPasteboard generalPasteboard] setData:png forPasteboardType:@"public.png"];
            else [UIPasteboard generalPasteboard].image = best;
            WCGShowToast(@"图片已复制，右滑输入框即可粘贴");
        } else WCGShowToast(@"没拿到图片，回传「功能诊断」给我");
        return;
    }
    if (type != 1 && type != 49) { WCGShowToast(@"这类消息不能复用"); return; }
    NSString *t = WCGTextFromWrap(wrap);
    if (!t.length || [t hasPrefix:@"<"]) { WCGShowToast(@"这类消息不能复用"); return; }
    WCGFillInputBox(t);
}

// 执行滑动动作（复用/引用/复读）。从 onPan 结束、回弹之后调用。
static void WCGPerformSwipeAction(BOOL left, UIView *cellView) {
    NSString *action = WCGSwipeActionName(left);
    WCGDiagLog([NSString stringWithFormat:@"swipe left=%d action=%@", left, action]);
    if ([action isEqualToString:@"无"]) return;
    CMessageWrap *wrap = WCGWrapForCellView(cellView);
    if (!wrap) { WCGDiagLog(@"swipe wrap=nil"); return; }
    @try {
        if ([action isEqualToString:@"复用"]) { WCGReuseFromCell(cellView, wrap); return; }
        UIViewController *chatVC = WCGChatVCOfView(cellView);   // 0.1-2n：共用
        if ([action isEqualToString:@"复读"]) { WCGRepeatSend(chatVC, wrap); return; }
        if (!chatVC) return;
        if ([action isEqualToString:@"引用"]) {
            UIView *tool = nil;
            NSMutableArray *stack = [NSMutableArray arrayWithObject:chatVC.view];
            Class toolCls = WCGClsInputTool();
            while (stack.count && !tool) {
                UIView *v = stack.lastObject; [stack removeLastObject];
                if ([v isKindOfClass:toolCls]) { tool = v; break; }
                [stack addObjectsFromArray:v.subviews];
            }
            if (!tool) return;
            // 0.0-6 修：键盘弹出后又被收起。改为让微信自己弹键盘（becomeFirstResponder:YES），
            // 再在稍后补一次聚焦，防止列表回弹/滚动把键盘收掉。不加任何收键盘动作。
            if ([tool respondsToSelector:@selector(replyMessage:becomeFirstResponder:showDisplayName:)])
                [(MMInputToolView *)tool replyMessage:wrap becomeFirstResponder:YES showDisplayName:YES];
            else if ([tool respondsToSelector:@selector(replyMessage:)])
                [(MMInputToolView *)tool replyMessage:wrap];
            __weak UIView *wt = tool;
            void (^refocus)(void) = ^{
                UIView *t = wt; if (!t) return;
                UITextView *tv = WCGFindTextViewInView(t);
                if (tv && !tv.isFirstResponder) { [tv becomeFirstResponder]; WCGDiagLog(@"quote refocus"); }
            };
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), refocus);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), refocus);
        }
    } @catch (__unused NSException *e) {}
}

@implementation WCGFeatureHelper
+ (instancetype)shared {
    static WCGFeatureHelper *h = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [WCGFeatureHelper new]; });
    return h;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other { return YES; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    if ([g isKindOfClass:[UIPanGestureRecognizer class]]) {
        @try {
            UIView *cellView = g.view;
            CGPoint p = [touch locationInView:cellView];
            CGFloat w = cellView.bounds.size.width;
            // 放宽可滑区：左边躲开头像（40pt），右边躲开系统返回边缘（44pt），中间整条气泡都能滑。
            if (p.x < 40 || p.x > w - 44) return NO;
        } @catch (__unused NSException *e) {}
    }
    return YES;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if ([g isKindOfClass:[UIPanGestureRecognizer class]]) {
        CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:g.view];
        // 0.0-6 r3：1.2 倍太敏感，上下滑也常被当成横滑。改成水平速度是竖直的 2 倍以上才起手。
        BOOL ok = fabs(v.x) > fabs(v.y) * 2.0 && fabs(v.x) > 80;
        // 0.0-7：右边缘返回打开时，从屏幕右侧 24pt 以内起手的滑动让给返回手势
        if (ok && WCGEdgeBackEnabled()) {
            UIWindow *w = g.view.window;
            CGPoint p = [g locationInView:w];
            if (w && p.x > w.bounds.size.width - 24) return NO;
        }
        return ok;
    }
    return YES;
}
// 0.1-4k 及以前的打开方式（0.1-4l 起是方案 A 的兜底）：聊天截图盖住窗口，群详情页推进导航栈，点「查找聊天内容」那行
static void WCGSearchOpenViaInfoPush(UIViewController *vc, id contact, Class infoCls, UINavigationController *nav) {
    UIViewController *info = [[infoCls alloc] init];
    @try { [info setValue:contact forKey:@"m_chatRoomContact"]; } @catch (__unused NSException *e) { WCGDiagLog(@"search: set m_chatRoomContact failed"); }
    SEL ims = NSSelectorFromString(@"initMsgSearchHelper:");
    if ([info respondsToSelector:ims]) ((void (*)(id, SEL, int))objc_msgSend)(info, ims, 1);
    gWCGSearchInfoVC = info;
    gWCGSearchChatVC = vc;
    gWCGSearchShown = NO;
    gWCGSearchNavWasHidden = nav.navigationBarHidden;
    gWCGSearchIntercept = YES;
    // r6：先拿聊天页截图盖住整个窗口，群详情页在下面打开、点行，用户看不到这一页
    WCGSearchCoverForget();
    UIWindow *win = vc.view.window;
    UIView *snap = win ? (WCGStaticSnapshot(win, nil) ?: [win snapshotViewAfterScreenUpdates:NO]) : nil;   // r9：静态图，垫在面板下面也不会变白
    if (snap) { snap.frame = win.bounds; snap.userInteractionEnabled = YES; [win addSubview:snap]; gWCGSearchCover = snap; }
    gWCGSearchCoverImg = [snap isKindOfClass:[UIImageView class]] ? ((UIImageView *)snap).image : nil;
    if (snap && WCGSearchPanelEnabled()) WCGSearchCoverHoldStart();   // r18：一直盖在最上面，直到打开动画开始
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gWCGSearchCover.superview && !gWCGSearchShown) WCGSearchCoverForget();
    });
    [nav pushViewController:info animated:NO];
    // 0.0-6 r3：群详情的 onSearchButton: 是「搜群成员」。改成在群详情列表里找到
    // 文字为「查找聊天内容」的那一行，模拟点它（调列表 delegate 的 didSelectRow）。
    // 0.0-7：不再固定等 0.25 秒；推入后下一帧就点，列表还没出来就每 0.05 秒再试（最多 20 次）
    __block void (^tryTap)(int) = nil;
    __block BOOL called = NO;
    void (^tapOnce)(int) = ^(int n) {
        if (!gWCGSearchIntercept) return;
        [info.view layoutIfNeeded];
        called = WCGTapInfoRowWithText(info, @[@"查找聊天内容", @"查找聊天记录", @"Search Chat History"]);
        if (!called && n > 0) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (tryTap) tryTap(n - 1); });
        }
    };
    tryTap = tapOnce;
    dispatch_async(dispatch_get_main_queue(), ^{
        tryTap(20);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            tryTap = nil;
            if (!gWCGSearchIntercept) return;
            gWCGSearchIntercept = NO;
            WCGDiagLog([NSString stringWithFormat:@"search: no page from info (called=%d), fallback", called]);
            UIViewController *inf = gWCGSearchInfoVC;
            gWCGSearchInfoVC = nil;
            WCGSearchCoverForget();
            if (inf && inf.navigationController) {
                UINavigationController *n2 = inf.navigationController;
                [n2 popToViewController:vc animated:NO];
                [n2 setNavigationBarHidden:gWCGSearchNavWasHidden animated:NO];
            }
            if ([vc respondsToSelector:@selector(onSearchButton:)]) [(BaseMsgContentViewController *)vc onSearchButton:nil];
        });
    });
}
- (void)onChatSearchTap:(UIBarButtonItem *)item {
    @try { WCGSearchEmbedReset(@"tap"); } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"search embed reset exc=%@", e.name]); }   // 0.1-4m 第 2 项：每次点 🔍 先整个复位
    UIViewController *vc = gWCGSearchVC;
    if (!vc || ![vc isKindOfClass:[UIViewController class]] || !vc.view.window) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                UIViewController *f = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (f) vc = f;
            }
        }
    }
    if (!vc) return;
    // 0.0-6 修：聊天页自己的 onSearchButton: 只给出「按日期查找」的简版（图二）。
    // 要的是群详情里「查找聊天内容」那页（群成员/日期/图片与视频…）。
    // 做法：后台建一个透明的群详情页压栈，调它的搜索入口；它推/弹出搜索页的那一刻，
    // 把群详情页从栈里摘掉，用户只看到搜索页。
    NSString *chat = WCGSortChatNameForVC(vc);
    Class infoCls = NSClassFromString(@"ChatRoomInfoViewController");
    id contact = nil;
    SEL gcc = NSSelectorFromString(@"getChatContact");
    @try { if ([vc respondsToSelector:gcc]) contact = ((id (*)(id, SEL))objc_msgSend)(vc, gcc); } @catch (__unused NSException *e) {}
    if (!contact && chat.length) {
        @try {
            id center = [[%c(MMContext) currentContext] serviceCenter];
            id mgr = [center getService:%c(CContactMgr)];
            if ([mgr respondsToSelector:@selector(getContactByName:)]) contact = [mgr getContactByName:chat];
        } @catch (__unused NSException *e) {}
    }
    BOOL isRoom = [chat hasSuffix:@"@chatroom"];
    WCGDiagLog([NSString stringWithFormat:@"search tap vc=%@ room=%d contact=%d infoCls=%d", NSStringFromClass([vc class]), isRoom, contact != nil, infoCls != nil]);
    UINavigationController *nav = vc.navigationController;
    if (isRoom && infoCls && contact && nav) {
        // 诊断：列出群详情页里和搜索有关的方法名，入口不对时方便下次直接定位
        unsigned int mc = 0; Method *ms = class_copyMethodList(infoCls, &mc);
        NSMutableArray *names = [NSMutableArray array];
        for (unsigned int i = 0; i < mc; i++) {
            NSString *n = NSStringFromSelector(method_getName(ms[i]));
            if ([n rangeOfString:@"earch" options:NSCaseInsensitiveSearch].location != NSNotFound) [names addObject:n];
        }
        free(ms);
        WCGDiagLog([NSString stringWithFormat:@"search info methods=%@", [names componentsJoinedByString:@","]]);
        // 0.1-4l 第 1 项（方案 A）：先试在聊天页里开（群详情页做隐藏子控制器、不截图）；不行 / 1 秒没弹出 → 下面 0.1-4k 旧流程
        void (^legacy)(void) = ^{ if (vc.view.window && vc.navigationController == nav) WCGSearchOpenViaInfoPush(vc, contact, infoCls, nav); };
        BOOL embedStarted = NO;
        @try {
            UIViewController *einfo = [[infoCls alloc] init];
            @try { [einfo setValue:contact forKey:@"m_chatRoomContact"]; } @catch (__unused NSException *e) { einfo = nil; }
            SEL eims = NSSelectorFromString(@"initMsgSearchHelper:");
            if (einfo && [einfo respondsToSelector:eims]) ((void (*)(id, SEL, int))objc_msgSend)(einfo, eims, 1);
            if (einfo) embedStarted = WCGSearchEmbedTry(vc, einfo, nav, ^(__unused NSString *why) { legacy(); });
        } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"search embed ok=0 why=exc %@", e.name]); embedStarted = NO; }
        if (!embedStarted) legacy();
        return;
    }
    if ([vc respondsToSelector:@selector(onSearchButton:)])
        [(BaseMsgContentViewController *)vc onSearchButton:nil];
}
- (void)onPan:(UIPanGestureRecognizer *)g {
    UIView *cell = g.view;
    if (!cell) return;
    const CGFloat TRIG = 56.0;          // 滑过这段距离就触发
    CGPoint t = [g translationInView:cell];
    static char kTargetsKey;
    if (g.state == UIGestureRecognizerStateBegan) {
        objc_setAssociatedObject(g, &kTargetsKey, WCGSwipeMoveTargets(cell), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    NSArray *targets = objc_getAssociatedObject(g, &kTargetsKey);
    if (!targets.count) {
        targets = WCGSwipeMoveTargets(cell);
        objc_setAssociatedObject(g, &kTargetsKey, targets, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (g.state == UIGestureRecognizerStateChanged) {
        if (fabs(t.x) < fabs(t.y) * 1.5) return;   // 竖向为主，交给列表滚动
        // 整条消息跟手平移（长消息被微信切成几段时，几段一起动）；过触发线后加阻尼。
        CGFloat x = t.x;
        CGFloat over = fabs(x) - TRIG;
        if (over > 0) x = (x < 0 ? -1 : 1) * (TRIG + over * 0.35);
        for (UIView *v in targets) v.transform = CGAffineTransformMakeTranslation(x, 0);
        BOOL armed = fabs(t.x) >= TRIG;
        NSNumber *was = objc_getAssociatedObject(g, &kWCGSwipeInstalledKey);
        if (armed && !was.boolValue) { WCGHapticTick(); objc_setAssociatedObject(g, &kWCGSwipeInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        else if (!armed && was.boolValue) { objc_setAssociatedObject(g, &kWCGSwipeInstalledKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled || g.state == UIGestureRecognizerStateFailed) {
        objc_setAssociatedObject(g, &kWCGSwipeInstalledKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(g, &kTargetsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        BOOL fire = (g.state == UIGestureRecognizerStateEnded) && fabs(t.x) >= TRIG && fabs(t.x) >= fabs(t.y) * 1.5;
        BOOL left = t.x < 0;
        NSArray *moved = targets;
        // 先弹回原位，弹完再执行动作（引用要弹键盘，放在动画后面才不会被收掉）
        [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ for (UIView *v in moved) v.transform = CGAffineTransformIdentity; }
                         completion:nil];
        // 松手立即执行（键盘和回弹同时出来，不再等动画）
        if (fire) WCGPerformSwipeAction(left, cell);
        return;
    }
}
- (void)onReferTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    UIView *cellView = nil;
    Class cls = NSClassFromString(@"CommonMessageCellView");
    for (UIView *v = g.view; v; v = v.superview) if (cls && [v isKindOfClass:cls]) { cellView = v; break; }
    WCGDiagLog([NSString stringWithFormat:@"refer tap on %@", NSStringFromClass([g.view class])]);
    if (cellView) WCGQuoteLocate(cellView);
}
- (void)onReturnTap:(UIButton *)b {
    WCGQuoteReturnToAnchor();
    UIView *box = b;
    while (box.superview && ![box isKindOfClass:[UIVisualEffectView class]]) box = box.superview;
    [([box isKindOfClass:[UIVisualEffectView class]] ? box : b) removeFromSuperview];
}
@end
