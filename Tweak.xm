// WeChatReuse - 微信聊天页长按菜单增加「复用」
// 目标版本：微信 iOS 8.0.79
// 功能：长按一条消息 -> 菜单出现「复用」-> 把该消息文本填入底部输入框（不发送）
//       设置页顶部「插件设置」分组只有一行「消息复用」，点进去是二级页：
//       里面有复用开关 + 「隐藏菜单按钮」（点一下弹输入框，输名字隐藏，中文逗号，分隔）
//       隐藏后菜单自动重排、行数少了面板自动缩小；聊天页长按右下角「+」直达二级设置页
// 方案：Theos + Logos，越狱机安装 .deb / dylib
// v10：按 8.0.80 完整头文件（本地 8.0.80/Main/WeChat/）重写核心逻辑。
//      头文件是 8.0.80 的，真机是 8.0.79，方法名已用真机诊断交叉验证过，
//      关键入口（operationMenuItems / getCurrentMessageWrap / textToCopy /
//      switchCellForSel）以运行时 respondsToSelector 兜底，不会因版本差一级就崩。

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// ---------- 声明：按 8.0.80 头文件，只写我们用到的成员 ----------

@interface CMessageWrap : NSObject
@property (nonatomic, copy) NSString *m_nsContent;      // 文本消息内容
@property (nonatomic, assign) unsigned int m_uiMessageType; // 1 = 文本
@property (nonatomic, copy) NSString *m_nsFromUsr;
@end

// 聊天页 VC，8.x 常见名：BaseMsgContentViewController / CMessageContentViewController
// v14 起不再 hook 长按入口（8.0.79 的长按根本不走 onLongPress:），
// 只用 ReuseFindVC 按名在 VC 树里找聊天页。
// v17：hook viewDidAppear / viewDidLayoutSubviews，给右下角「+」装长按手势。
@interface BaseMsgContentViewController : UIViewController
- (void)onLongPress:(UILongPressGestureRecognizer *)gesture;
- (void)viewDidAppear:(BOOL)animated;
- (void)viewDidLayoutSubviews;
- (id)getInputToolView;
- (void)onReusePlusLongPress:(UILongPressGestureRecognizer *)gr;
@end

// 输入栏（头文件 MMInputToolView.h）：_attachmentButton 就是右下角的「+」。
@interface MMInputToolView : UIView
- (id)attachmentButton;
@end

@interface CMessageContentViewController : UIViewController
@end

// 文本消息 cell（头文件 TextMessageCellView.h）：
// getCurrentMessageWrap 是取 wrap 的正路（wrap 不在 ivar 里，KVC 找不到）；
// operationMenuItems 是长按菜单项的来源，菜单里 14 项就是它造的。
@interface TextMessageCellView : UIView
- (id)getCurrentMessageWrap;
- (NSString *)getTextString;
- (id)getRichTextView;
- (id)operationMenuItems;
- (void)onReuseMenuItem:(id)sender;
@end

// 富文本（头文件 RichTextView.h）：textToCopy 就是「复制」用的文本。
@interface RichTextView : UIView
- (NSString *)textToCopy;
- (NSString *)getTextString;
- (NSString *)getContent;
@end

// 菜单项（头文件 MMMenuItem.h）：继承 UIMenuItem，initWithTitle: / actionBlock 齐全。
@interface MMMenuItem : UIMenuItem
- (id)initWithTitle:(NSString *)title;
- (void)setActionBlock:(id)block;
- (void)setTarget:(id)target;
@end

// 菜单数据（头文件 MMMenuItemData.h）
@interface MMMenuItemData : NSObject
- (NSArray *)itemRows;
- (void)setItemRows:(NSArray *)rows;
@end

// 菜单内容视图（头文件 MMMenuContentView.h）
@interface MMMenuContentView : UIView
- (void)updateWithData:(id)data animated:(BOOL)animated;
@end

@interface MMMenuItemView : UIView
@property (nonatomic, strong) id menuItem;
@property (nonatomic, weak) id delegate;
- (void)onItemButtonClick:(id)sender;
@end

// 菜单控制器（头文件 MMMenuController.h）：单例 + 关菜单入口
@interface MMMenuController : UIViewController
+ (id)sharedMenuController;
- (void)setMenuVisible:(BOOL)visible animated:(BOOL)animated;
@end

// 设置页（头文件 NewSettingViewController.h / WCTableView*.h）：
// 只放一行「消息复用」（WCTableViewNormalCellManager 的 normalCellForSel 造，
// 带箭头），点按由 WCTableViewManager 的 didSelectRow hook 接住，
// 推二级页；复用开关和隐藏菜单按钮都收在二级页里。
@interface NewSettingViewController : UIViewController
- (void)reloadTableData;
- (void)onReuseSettingsEdit:(id)sender;
@end

@interface WCTableViewManager : NSObject
- (void)addSection:(id)section;
- (void)insertSection:(id)section At:(unsigned int)index;
- (void)removeSectionAt:(unsigned long long)index;
- (id)getAllSections;
- (void)reloadTableView;
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath;
@end

@interface WCTableViewSectionManager : NSObject
+ (id)sectionWithHeader:(id)header;
- (void)addCell:(id)cell;
- (id)headerTitle;
@end

@interface WCTableViewCellManager : NSObject
@end

// 声明必须放在父类 WCTableViewCellManager 之后，否则编译器找不到父类。
@interface WCTableViewNormalCellManager : WCTableViewCellManager
+ (id)normalCellForSel:(SEL)sel target:(id)target title:(id)title rightValue:(id)rightValue accessoryType:(long long)accessoryType;
@end

// 前置声明：开关状态函数定义在文件后半段，hook 里先用到。
static BOOL ReuseSwitchEnabled(void);
static NSSet *ReuseHiddenMenuTitles(void);
static NSString *ReuseHiddenMenuSummary(void);
static BOOL ReuseViewHasLabelText(UIView *view, NSString *text);

// ---------- 工具 ----------


// 从任意对象上用多个 key 尝试取 CMessageWrap（深度优先，最多 4 层，
// 8.0.79 的路径是 cell -> m_cellView -> ... -> wrap；已用 seen 集防环）。
static CMessageWrap *ReuseWrapFromObjectDepth(id obj, int depth, NSMutableSet *seen) {
    if (!obj || depth < 0) return nil;
    if ([obj isKindOfClass:%c(CMessageWrap)]) return (CMessageWrap *)obj;
    if (depth == 0) return nil;
    if ([obj isKindOfClass:[NSString class]] || [obj isKindOfClass:[NSNumber class]] ||
        [obj isKindOfClass:[NSData class]] || [obj isKindOfClass:[NSArray class]] ||
        [obj isKindOfClass:[NSDictionary class]] || [obj isKindOfClass:[NSDate class]]) return nil;
    NSValue *ptr = [NSValue valueWithPointer:(__bridge const void *)obj];
    if ([seen containsObject:ptr]) return nil;
    [seen addObject:ptr];
    NSArray *keys = @[@"m_messageWrap", @"m_msgWrap", @"messageWrap", @"msgWrap",
                      @"m_oMessageWrap", @"m_message", @"message",
                      @"m_cellView", @"cellView", @"m_oCellView",
                      @"m_data", @"data", @"m_oMsg", @"m_msgData", @"m_cellData",
                      @"m_messageData", @"m_oMessage", @"m_msg", @"m_oMsgWrap"];
    for (NSString *key in keys) {
        id v = nil;
        @try { v = [obj valueForKey:key]; } @catch (__unused NSException *e) {}
        if (!v || v == obj) continue;
        CMessageWrap *w = ReuseWrapFromObjectDepth(v, depth - 1, seen);
        if (w) return w;
    }
    return nil;
}

static CMessageWrap *ReuseWrapFromObject(id obj) {
    return ReuseWrapFromObjectDepth(obj, 4, [NSMutableSet set]);
}

// 从一条消息里取可复用的文本
static NSString *ReuseTextFromWrap(CMessageWrap *wrap) {
    if (!wrap) return nil;
    NSString *text = nil;
    @try { text = wrap.m_nsContent; } @catch (__unused NSException *e) {}
    if (!text.length) {
        @try { text = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    }
    return text;
}

// v10 头文件正路：从消息 cellView 上取文本。
// 顺序：getCurrentMessageWrap -> m_nsContent（图片/语音/表情包这里是空，
// 自然就不显示「复用」）-> cellView.getTextString -> RichTextView.textToCopy
// （「复制」用的就是它）-> getTextString -> getContent。
static NSString *ReuseTextFromCellView(id cellView) {
    if (!cellView) return nil;
    if ([cellView respondsToSelector:@selector(getCurrentMessageWrap)]) {
        CMessageWrap *wrap = nil;
        @try { wrap = [cellView getCurrentMessageWrap]; } @catch (__unused NSException *e) {}
        NSString *t = ReuseTextFromWrap(wrap);
        unsigned int type = 0;
        @try { type = wrap.m_uiMessageType; } @catch (__unused NSException *e) {}
        if (t.length) return t;
        (void)type;
    }
    if ([cellView respondsToSelector:@selector(getTextString)]) {
        NSString *s = nil;
        @try { s = [(TextMessageCellView *)cellView getTextString]; } @catch (__unused NSException *e) {}
        if ([s isKindOfClass:[NSString class]] && s.length) return s;
    }
    id rich = nil;
    @try { rich = [cellView valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {}
    if (!rich && [cellView respondsToSelector:@selector(getRichTextView)]) {
        @try { rich = [(TextMessageCellView *)cellView getRichTextView]; } @catch (__unused NSException *e) {}
    }
    if (rich) {
        if ([rich respondsToSelector:@selector(textToCopy)]) {
            NSString *s = nil;
            @try { s = [(RichTextView *)rich textToCopy]; } @catch (__unused NSException *e) {}
            if ([s isKindOfClass:[NSString class]] && s.length) return s;
        }
        if ([rich respondsToSelector:@selector(getTextString)]) {
            NSString *s = nil;
            @try { s = [(RichTextView *)rich getTextString]; } @catch (__unused NSException *e) {}
            if ([s isKindOfClass:[NSString class]] && s.length) return s;
        }
        if ([rich respondsToSelector:@selector(getContent)]) {
            NSString *s = nil;
            @try { s = [(RichTextView *)rich getContent]; } @catch (__unused NSException *e) {}
            if ([s isKindOfClass:[NSString class]] && s.length) return s;
        }
    }
    return nil;
}

// 前向声明：下面的 helper 用到后面才定义的诊断日志、VC 查找和待填文本。
static void ReuseHookLog(NSString *msg);
static UIViewController *ReuseFindVC(UIViewController *vc, NSString *clsName);
static NSString *gReusePendingText = nil;

// 关菜单：头文件正路是 MMMenuController 单例 setMenuVisible:NO，
// 再兜底把 MMMenuWindow 藏起来。
// v11：v10 只调 setMenuVisible:animated: 就 return，菜单没关掉；
// 现在三路都走一遍（animated 版 + 属性版 + 直接藏窗口），每步都记日志。
static void ReuseHideMenu(void) {
    @try {
        id mc = [%c(MMMenuController) sharedMenuController];
        BOOL visible = NO;
        @try { if ([mc respondsToSelector:@selector(isMenuVisible)]) visible = [mc isMenuVisible]; } @catch (__unused NSException *e) {}
        ReuseHookLog([NSString stringWithFormat:@"hideMenu: mc=%@ visible=%d", mc ? NSStringFromClass([mc class]) : @"(nil)", visible]);
        if (mc) {
            if ([mc respondsToSelector:@selector(setMenuVisible:animated:)]) {
                [mc setMenuVisible:NO animated:YES];
                ReuseHookLog(@"hideMenu: setMenuVisible:animated: called");
            }
            if ([mc respondsToSelector:@selector(setMenuVisible:)]) {
                [mc setMenuVisible:NO];
                ReuseHookLog(@"hideMenu: setMenuVisible: called");
            }
        }
    } @catch (__unused NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"hideMenu EXCEPTION: %@", e]);
    }
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if ([NSStringFromClass([w class]) isEqualToString:@"MMMenuWindow"]) {
                w.hidden = YES;
                ReuseHookLog(@"hideMenu: MMMenuWindow hidden");
            }
        }
    }
}

// 递归找输入框：聊天页底部那个 UITextView
// 不依赖 MMInputView 的具体名字，只认「在屏幕下半区、且是当前聊天 VC 里的 UITextView」
static UITextView *ReuseFindTextViewInView(UIView *view) {
    if ([view isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)view;
        // 输入框一般可编辑、不是消息气泡里的只读文本
        if (tv.editable) return tv;
    }
    for (UIView *sub in view.subviews) {
        UITextView *found = ReuseFindTextViewInView(sub);
        if (found) return found;
    }
    return nil;
}

static UITextView *ReuseFindInputTextView(UIViewController *vc) {
    if (!vc) return nil;
    // 1) 先试 KVC：m_inputView -> m_textView / textView
    @try {
        id inputView = [vc valueForKey:@"m_inputView"];
        if (!inputView) inputView = [vc valueForKey:@"inputView"];
        if (inputView) {
            id tv = nil;
            @try { tv = [inputView valueForKey:@"m_textView"]; } @catch (__unused NSException *e) {}
            if (!tv) { @try { tv = [inputView valueForKey:@"textView"]; } @catch (__unused NSException *e) {} }
            if ([tv isKindOfClass:[UITextView class]]) return tv;
            if ([inputView isKindOfClass:[UIView class]])
                return ReuseFindTextViewInView((UIView *)inputView);
        }
    } @catch (__unused NSException *e) {}
    // 2) 兜底：遍历整个 VC.view，取最靠下的可编辑 UITextView
    return ReuseFindTextViewInView(vc.view);
}

// 全窗口找最靠下的可编辑 UITextView（聊天输入框一般在屏幕最底部）
static void ReuseFindLowestEditableTextViewInView(UIView *view, UITextView **best, CGFloat *bestY) {
    if (!view) return;
    if ([view isKindOfClass:[UITextView class]] && ((UITextView *)view).editable) {
        CGFloat y = CGRectGetMaxY([view convertRect:view.bounds toView:nil]);
        if (y > *bestY) { *bestY = y; *best = (UITextView *)view; }
    }
    for (UIView *sub in view.subviews) ReuseFindLowestEditableTextViewInView(sub, best, bestY);
}

// 把文本填入输入框，光标移到末尾，弹出键盘，不发送
// v11：v10 用顶层 VC 拿到的只是 StatusBarMonitorNavigationController，
// 里面找不到输入框，文本被悄悄送进了剪贴板。现在先用 ReuseFindVC 直找聊天 VC，
// 找不到再全窗口找最靠下的可编辑 UITextView，每步都记日志。
static void ReuseFillInputBox(NSString *text) {
    if (!text.length) return;
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    UITextView *tv = nil;
    if (chatVC) tv = ReuseFindInputTextView(chatVC);
    if (!tv) {
        CGFloat bestY = -1;
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if ([NSStringFromClass([w class]) isEqualToString:@"MMMenuWindow"]) continue;
                ReuseFindLowestEditableTextViewInView(w, &tv, &bestY);
            }
        }
    }
    ReuseHookLog([NSString stringWithFormat:@"fill: chatVC=%@ tv=%@", chatVC ? NSStringFromClass([chatVC class]) : @"(nil)", tv ? NSStringFromClass([tv class]) : @"(nil)"]);
    if (!tv) {
        // 实在找不到输入框时，退而求其次：复制到剪贴板并提示
        [UIPasteboard generalPasteboard].string = text;
        ReuseHookLog(@"fill: NO textView, copied to pasteboard");
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        tv.text = text;
        [tv becomeFirstResponder];
        tv.selectedRange = NSMakeRange(text.length, 0);
        // 让微信内部监听到文本变化（否则发送按钮可能还是灰的）
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification object:tv];
        // 部分版本输入框用 UITextViewDelegate 做联动，再手动调一次
        if ([tv.delegate respondsToSelector:@selector(textViewDidChange:)]) {
            [tv.delegate textViewDidChange:tv];
        }
        [tv setNeedsLayout];
        ReuseHookLog([NSString stringWithFormat:@"fill: done len=%lu", (unsigned long)text.length]);
    });
}

// 诊断已移除（v14 正式版）：不再弹提示、不写剪贴板、不定时扫描。
// ReuseHookLog 保留为空操作，功能代码里的记日志调用不用动。
static void ReuseHookLog(NSString *msg) { (void)msg; }

static UIViewController *ReuseFindVC(UIViewController *vc, NSString *clsName) {
    if (!vc) return nil;
    if ([NSStringFromClass([vc class]) isEqualToString:clsName]) return vc;
    for (UIViewController *child in vc.childViewControllers) {
        UIViewController *f = ReuseFindVC(child, clsName);
        if (f) return f;
    }
    if (vc.presentedViewController) {
        UIViewController *f = ReuseFindVC(vc.presentedViewController, clsName);
        if (f) return f;
    }
    if ([vc isKindOfClass:[UINavigationController class]]) {
        for (UIViewController *c in ((UINavigationController *)vc).viewControllers) {
            UIViewController *f = ReuseFindVC(c, clsName);
            if (f) return f;
        }
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        for (UIViewController *c in ((UITabBarController *)vc).viewControllers) {
            UIViewController *f = ReuseFindVC(c, clsName);
            if (f) return f;
        }
    }
    return nil;
}

static UITableView *ReuseFindTableView(UIView *view) {
    if (!view) return nil;
    if ([view isKindOfClass:[UITableView class]]) return (UITableView *)view;
    for (UIView *sub in view.subviews) {
        UITableView *f = ReuseFindTableView(sub);
        if (f) return f;
    }
    return nil;
}

// v8：dump 聊天 VC 各层父类的成员，只记数组（消息列表）和 CMessageWrap，
// 用来找消息数组、验证 indexPath.row 能不能直接对应到 wrap。
// 菜单弹出那一刻现算长按的文本：聊天页 tableView 里离菜单框最近的有文本 cell。
// 菜单弹出那一刻现算长按的文本：先看高亮 cell（长按的那条）的
// getCurrentMessageWrap.m_nsContent，再翻 RichTextView；
// 再不行就按离菜单框最近的有文本 cell 取。
static NSString *ReuseCurrentLongPressedText(void) {
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    UITableView *tv = ReuseFindTableView(chatVC.view);
    if (!tv) return nil;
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
    NSString *bestText = nil;
    CGFloat bestScore = CGFLOAT_MAX;
    for (UITableViewCell *cell in tv.visibleCells) {
        NSString *text = ReuseTextFromWrap(ReuseWrapFromObject(cell));
        if (!text.length) continue;
        CGRect r = [cell convertRect:cell.bounds toView:nil];
        CGFloat score = fabs(CGRectGetMidY(r) - CGRectGetMidY(menuFrame));
        if (cell.isSelected || cell.isHighlighted) score -= 10000;
        if (score < bestScore) { bestScore = score; bestText = text; }
    }
    if (!bestText.length) {
        UITableViewCell *hlCell = nil;
        for (UITableViewCell *cell in tv.visibleCells) { if (cell.isHighlighted) { hlCell = cell; break; } }
        if (hlCell) {
            id cellView = nil;
            @try { cellView = [hlCell valueForKey:@"m_cellView"]; } @catch (__unused NSException *e) {}
            NSString *hdrText = ReuseTextFromCellView(cellView);
            if (hdrText.length) {
                bestText = hdrText;
                bestScore = -20000;
            }
            id rich = nil;
            if (!bestText.length && cellView) { @try { rich = [cellView valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {} }
            if (rich) {
                NSArray *textKeys = @[@"text", @"attributedText", @"string", @"m_nsText", @"m_text", @"plainText", @"content", @"m_attributedText"];
                for (NSString *k in textKeys) {
                    @try {
                        id v = [rich valueForKey:k];
                        NSString *s = nil;
                        if ([v isKindOfClass:[NSString class]]) s = v;
                        else if ([v isKindOfClass:[NSAttributedString class]]) s = [(NSAttributedString *)v string];
                        if (s.length) { bestText = s; bestScore = -20000; break; }
                    } @catch (__unused NSException *e) {}
                }
                if (!bestText.length && [rich respondsToSelector:@selector(getTextString)]) {
                    NSString *s = [(RichTextView *)rich getTextString];
                    if (s.length) { bestText = s; bestScore = -20000; }
                }
                if (!bestText.length) {
                    NSArray *styles = nil;
                    @try { styles = [rich valueForKey:@"_arrStyles"]; } @catch (__unused NSException *e) {}
                    if ([styles isKindOfClass:[NSArray class]]) {
                        NSMutableString *joined = [NSMutableString string];
                        for (id st in styles) {
                            NSString *s = nil;
                            for (NSString *k in @[@"text", @"m_nsText", @"string", @"content"]) {
                                @try {
                                    id v = [st valueForKey:k];
                                    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) { s = v; break; }
                                } @catch (__unused NSException *e) {}
                            }
                            if (s.length) [joined appendString:s];
                        }
                        if (joined.length) { bestText = joined; bestScore = -20000; }
                    }
                }
                if (!bestText.length && [rich isKindOfClass:[UIView class]]) {
                    for (UIView *sub in [(UIView *)rich subviews]) {
                        if ([sub isKindOfClass:[UILabel class]]) {
                            NSString *s = ((UILabel *)sub).text;
                            if (s.length) { bestText = s; bestScore = -20000; break; }
                        }
                    }
                }
            }
        }
    }
    return bestText;
}

static UIColor *ReuseDominantColorOfImage(UIImage *image) {
    CGImageRef cg = image.CGImage;
    if (!cg) return nil;
    size_t w = CGImageGetWidth(cg), h = CGImageGetHeight(cg);
    if (w == 0 || h == 0 || w > 512 || h > 512) return nil;
    size_t bytesPerRow = w * 4;
    NSMutableData *data = [NSMutableData dataWithLength:h * bytesPerRow];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(data.mutableBytes, w, h, 8, bytesPerRow, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(ctx);
    const unsigned char *px = (const unsigned char *)data.bytes;
    NSCountedSet *counts = [NSCountedSet set];
    NSMutableDictionary *sample = [NSMutableDictionary dictionary];
    for (size_t i = 0; i < w * h; i++) {
        unsigned char r = px[i * 4], g = px[i * 4 + 1], b = px[i * 4 + 2], a = px[i * 4 + 3];
        if (a < 128) continue;
        int key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
        NSNumber *n = @(key);
        [counts addObject:n];
        if (!sample[n]) sample[n] = @[@(r), @(g), @(b)];
    }
    NSNumber *best = nil;
    NSUInteger bestCount = 0;
    for (NSNumber *n in counts) {
        NSUInteger c = [counts countForObject:n];
        if (c > bestCount) { bestCount = c; best = n; }
    }
    if (!best) return nil;
    NSArray *rgb = sample[best];
    return [UIColor colorWithRed:[rgb[0] floatValue] / 255.0 green:[rgb[1] floatValue] / 255.0 blue:[rgb[2] floatValue] / 255.0 alpha:1.0];
}

// 把 SF Symbol 按给定颜色实心渲染出来（颜色直接 bake 进图片，
// 不走模板 tint，所以显示色就是传进来的颜色；菜单每次长按都重建，
// 模式切换后下一次长按自动取到新模式的颜色）。
static UIImage *ReuseSymbolImageWithColor(NSString *name, UIColor *color) {
    if (!name || !color) return nil;
    UIImage *symbol = nil;
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightRegular];
        symbol = [UIImage systemImageNamed:name withConfiguration:cfg];
    }
    if (!symbol) return nil;
    CGSize size = symbol.size;
    if (size.width <= 0 || size.height <= 0) return nil;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        [symbol drawInRect:CGRectMake(0, 0, size.width, size.height)];
        [color setFill];
        CGContextSetBlendMode(c, kCGBlendModeSourceIn);
        CGContextFillRect(c, CGRectMake(0, 0, size.width, size.height));
    }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

// 「复用」的图标：SF Symbol 上下双箭头（arrow.up.arrow.down），
// 颜色跟「复制」那一项在屏幕上的实际显示色取齐：
// 先采样复制图标的主色；采出来是纯黑/纯白（模板图的位图本来就是黑的，
// 真实颜色靠 tint）或采不到时，按当前深色/浅色模式取 labelColor。
// 画不出来才回退到直接用「复制」的图标。
static UIImage *ReuseReuseMenuIcon(id copyItem) {
    UIColor *color = nil;
    @try {
        id icon = [copyItem valueForKey:@"iconImage"];
        if ([icon isKindOfClass:[UIImage class]]) color = ReuseDominantColorOfImage(icon);
    } @catch (__unused NSException *e) {}
    // 只在深色模式下怀疑“纯黑采样”：模板图的位图本来就是黑的，
    // 真实显示色靠 tint，这时按当前模式取 labelColor。
    // 浅色模式采到的颜色直接信任——v13 在浅色模式把采到的白色
    // 当成可疑、硬换成 labelColor 的黑色，结果在深色面板上反了。
    // 模式取 keyWindow 的 trait（跟微信自己的深色设置走），拿不到再用 current。
    UITraitCollection *tc = nil;
    @try {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (tc) break;
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if (w.isKeyWindow) { tc = w.traitCollection; break; }
            }
        }
    } @catch (__unused NSException *e) {}
    if (!tc) tc = [UITraitCollection currentTraitCollection];
    BOOL dark = tc.userInterfaceStyle == UIUserInterfaceStyleDark;
    BOOL suspicious = NO;
    if (color) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([color getRed:&r green:&g blue:&b alpha:&a]) {
            CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
            suspicious = (dark && lum < 0.15);
        } else {
            suspicious = YES;
        }
    } else {
        suspicious = YES;
    }
    if (suspicious) {
        @try {
            UIColor *label = [UIColor labelColor];
            if (@available(iOS 13.0, *)) label = [label resolvedColorWithTraitCollection:tc];
            color = label;
        } @catch (__unused NSException *e) {}
    }
    UIImage *img = ReuseSymbolImageWithColor(@"arrow.up.arrow.down", color);
    if (img) {
        ReuseHookLog(@"reuse icon: symbol rendered with matched color");
        return img;
    }
    @try {
        id icon = [copyItem valueForKey:@"iconImage"];
        if ([icon isKindOfClass:[UIImage class]]) return icon;
    } @catch (__unused NSException *e) {}
    return nil;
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
        NSSet *hidden = ReuseHiddenMenuTitles();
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
        if (!ReuseSwitchEnabled()) return arr;
        NSString *text = ReuseTextFromCellView(self);
        NSUInteger count = [arr respondsToSelector:@selector(count)] ? [arr count] : 0;
        ReuseHookLog([NSString stringWithFormat:@"operationMenuItems: items=%lu textLen=%lu", (unsigned long)count, (unsigned long)text.length]);
        if (!text.length) return arr;
        for (id it in arr) {
            NSString *t = nil;
            @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
            if ([t isEqualToString:@"复用"]) return arr;
        }
        MMMenuItem *reuseItem = [[%c(MMMenuItem) alloc] initWithTitle:@"复用"];
        NSString *reuseText = [text copy];
        // 图标：SF Symbol 上下双箭头，拿不到再复用「复制」那一项的图标。
        id copyItem = nil;
        for (id it in arr) {
            NSString *t = nil;
            @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
            if ([t isEqualToString:@"复制"]) { copyItem = it; break; }
        }
        UIImage *reuseIcon = ReuseReuseMenuIcon(copyItem);
        if (reuseIcon) {
            [reuseItem setValue:reuseIcon forKey:@"iconImage"];
            ReuseHookLog(@"operationMenuItems: reuse icon set");
        }
        // 让点按拦截那条路也有文本可用（updateWithData 不一定先跑）。
        gReusePendingText = [text copy];
        [reuseItem setActionBlock:^(id item) {
            ReuseHookLog(@"actionBlock 复用: fired");
            ReuseHideMenu();
            ReuseFillInputBox(reuseText);
        }];
        // 兜底：万一点按不走 actionBlock 而是走 target/action 分发，
        // 下面 onReuseMenuItem: 会接住。
        [reuseItem setTarget:self];
        reuseItem.action = @selector(onReuseMenuItem:);
        if (![hidden containsObject:@"复用"]) [arr addObject:reuseItem];
        ReuseHookLog(@"operationMenuItems: appended 复用");
        return arr;
    } @catch (NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"operationMenuItems EXCEPTION: %@", e]);
        return origItems;
    }
}

// 兜底回调：菜单点按走 target/action 分发时调用。
- (void)onReuseMenuItem:(id)sender {
    ReuseHookLog(@"onReuseMenuItem: fired");
    NSString *text = ReuseTextFromCellView(self);
    if (!text.length) return;
    ReuseHideMenu();
    ReuseFillInputBox(text);
}
%end

// ---------- 隐藏菜单按钮：按名字隐藏长按菜单里的项 ----------
// 二级设置页里的「隐藏菜单按钮」那一行，点一下弹输入框。
// 输入要隐藏的按钮名字，多个用中文逗号，分隔，例如：转语，复读鸡。
// 存在 NSUserDefaults 的 WeChatReuseHiddenMenuTitles（原始输入串）。
static NSSet *ReuseHiddenMenuTitles(void) {
    NSString *raw = [[NSUserDefaults standardUserDefaults] stringForKey:@"WeChatReuseHiddenMenuTitles"];
    if (!raw.length) return nil;
    NSMutableSet *set = [NSMutableSet set];
    NSCharacterSet *seps = [NSCharacterSet characterSetWithCharactersInString:@",，\n"];
    for (NSString *part in [raw componentsSeparatedByCharactersInSet:seps]) {
        NSString *t = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length) [set addObject:t];
    }
    return set.count ? set : nil;
}

// 设置行右边显示的摘要：没填显示「未隐藏」，太长截断。
static NSString *ReuseHiddenMenuSummary(void) {
    NSString *raw = [[NSUserDefaults standardUserDefaults] stringForKey:@"WeChatReuseHiddenMenuTitles"];
    NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!t.length) return @"未隐藏";
    if (t.length > 12) return [[t substringToIndex:12] stringByAppendingString:@"…"];
    return t;
}

// 二级设置页：复用开关 + 隐藏菜单按钮都收在这里。
// 第 1 行：消息复用开关（标准 UISwitch，直接写 NSUserDefaults）。
// 第 2 行：隐藏菜单按钮，点一下弹输入框（UIAlertController + UITextField），
// 输入要隐藏的按钮名字，多个用中文逗号，分隔，点保存写入。
@interface ReuseSettingsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UISwitch *reuseSwitch;
@end

@implementation ReuseSettingsViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"消息复用";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.dataSource = self;
    tv.delegate = self;
    [self.view addSubview:tv];
    self.tableView = tv;
    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = ReuseSwitchEnabled();
    [sw addTarget:self action:@selector(onReuseSwitchFlipped:) forControlEvents:UIControlEventValueChanged];
    self.reuseSwitch = sw;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 1; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return 2; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row == 0) {
        UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"reuseSwitch"];
        if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"reuseSwitch"];
        c.textLabel.text = @"消息复用";
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        c.accessoryView = self.reuseSwitch;
        return c;
    }
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"hideRow"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"hideRow"];
    c.textLabel.text = @"隐藏菜单按钮";
    c.detailTextLabel.text = ReuseHiddenMenuSummary();
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.row != 1) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"隐藏菜单按钮" message:@"输入要隐藏的按钮名字，多个用中文逗号，分隔，例如：转语，复读鸡" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [[NSUserDefaults standardUserDefaults] stringForKey:@"WeChatReuseHiddenMenuTitles"] ?: @"";
        tf.placeholder = @"例如：转语，复读鸡";
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = alert.textFields.firstObject.text ?: @"";
        [[NSUserDefaults standardUserDefaults] setObject:text forKey:@"WeChatReuseHiddenMenuTitles"];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)onReuseSwitchFlipped:(UISwitch *)sw {
    [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:@"WeChatReuseEnabled"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}
@end

// 在窗口 VC 树里找设置页（NewSettingViewController）。
static UIViewController *ReuseFindSettingsVC(void) {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            UIViewController *vc = ReuseFindVC(w.rootViewController, @"NewSettingViewController");
            if (vc) return vc;
        }
    }
    return nil;
}

// 推二级设置页（带去重：一次点按可能同时走 sel 和 didSelectRow 两条路）。
static void ReusePushSettingsPage(UIViewController *fromVC) {
    if (!fromVC || !fromVC.navigationController) return;
    if ([fromVC.navigationController.topViewController isKindOfClass:[ReuseSettingsViewController class]]) return;
    static NSTimeInterval lastPush = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - lastPush < 1.0) return;
    lastPush = now;
    ReuseSettingsViewController *vc = [[ReuseSettingsViewController alloc] init];
    [fromVC.navigationController pushViewController:vc animated:YES];
}

// ---------- 设置页 v16：只有一行「消息复用」，点进去是二级页 ----------
// v15 的教训：工厂 normalCellForSel 传的 sel 点了没反应，接线不可靠。
// v16 改成：设置页只放一行「消息复用」（带箭头），点按由
// WCTableViewManager 的 tableView:didSelectRowAtIndexPath: hook 接住，
// 推二级页 ReuseSettingsViewController；复用开关和隐藏菜单按钮都收在二级页里，
// 隐藏用 UIAlertController 输入框（点二级页里「隐藏菜单按钮」那一行弹出来）。
// 做法：hook reloadTableData，%orig 建好表之后，追加一个「插件设置」分组，
// 每次先删掉已有的再重新加，保证状态每次都是最新的，不会重复加。

%hook NewSettingViewController
- (void)reloadTableData {
    %orig;
    @try {
        id mgr = [self valueForKey:@"m_tableViewMgr"];
        if (!mgr) { ReuseHookLog(@"settings: tableViewMgr NOT FOUND"); return; }
        // 每次重建：先删掉已有的“插件设置”分组再重新加，
        // 这样开关状态和隐藏列表摘要每次都是最新的，也不会重复加。
        NSArray *sections = nil;
        @try { sections = [mgr getAllSections]; } @catch (__unused NSException *e) {}
        BOOL found = NO;
        BOOL removed = NO;
        for (NSUInteger i = 0; i < sections.count; i++) {
            NSString *h = nil;
            @try { h = [[sections objectAtIndex:i] headerTitle]; } @catch (__unused NSException *e) {}
            if ([h isEqualToString:@"插件设置"]) {
                found = YES;
                @try {
                    if ([mgr respondsToSelector:@selector(removeSectionAt:)]) {
                        [mgr removeSectionAt:(unsigned long long)i];
                        removed = YES;
                    }
                } @catch (__unused NSException *e) {}
                break;
            }
        }
        ReuseHookLog([NSString stringWithFormat:@"settings: sections=%lu found=%d removed=%d", (unsigned long)sections.count, found, removed]);
        if (!found || removed) {
            // 只有一行「消息复用」，点进去是二级页（开关 + 隐藏菜单按钮都在里面）。
            NSString *state = ReuseSwitchEnabled() ? @"已开启" : @"已关闭";
            id cellMgr = [%c(WCTableViewNormalCellManager) normalCellForSel:@selector(onReuseSettingsEdit:) target:self title:@"消息复用" rightValue:state accessoryType:1];
            id sec = [%c(WCTableViewSectionManager) sectionWithHeader:@"插件设置"];
            [sec addCell:cellMgr];
            // v12：放顶部（insertSection:At:0），没有这个方法才回退到追加到底部。
            if ([mgr respondsToSelector:@selector(insertSection:At:)]) {
                [mgr insertSection:sec At:0];
                ReuseHookLog(@"settings: reuse switch row added at top");
            } else {
                [mgr addSection:sec];
                ReuseHookLog(@"settings: reuse switch row added");
            }
            [mgr reloadTableView];
        }
    } @catch (NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"settings EXCEPTION: %@", e]);
    }
}

// 二级页入口：点「消息复用」那一行，推二级设置页。
// 注意：工厂的 sel 不一定会被调到（v15 的隐藏行点了没反应），
// 真正的点按由下面 WCTableViewManager 的 didSelectRow hook 接住，
// 这里留着是防重复触发的另一条路，去重在 ReusePushSettingsPage 里做。
- (void)onReuseSettingsEdit:(id)sender {
    ReusePushSettingsPage(self);
}
%end

// 在 view 树里找文字等于 text 的 UILabel（用来认出「消息复用」那一行）。

// ---------- 设置页点按：v15 的教训 ----------
// 工厂 normalCellForSel 传的 sel（onReuseSettingsEdit:）点了没反应，
// 说明这条路的接线不可靠。点按的真正入口是 WCTableViewManager 的
// tableView:didSelectRowAtIndexPath:，这里直接 hook 它：
// 认出标题是「消息复用」的那一行就推二级设置页，其他行原样放行。
// （sel 那条路如果也触发了，去重在 ReusePushSettingsPage 里做。）
%hook WCTableViewManager
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL isMine = NO;
    @try {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        isMine = cell && ReuseViewHasLabelText(cell, @"消息复用");
    } @catch (__unused NSException *e) {}
    %orig;
    if (isMine) {
        @try {
            UIViewController *settingsVC = ReuseFindSettingsVC();
            ReusePushSettingsPage(settingsVC);
        } @catch (__unused NSException *e) {}
    }
}
%end
static BOOL ReuseViewHasLabelText(UIView *view, NSString *text) {
    if (!view) return NO;
    if ([view isKindOfClass:[UILabel class]] && [((UILabel *)view).text isEqualToString:text]) return YES;
    for (UIView *sub in view.subviews) {
        if (ReuseViewHasLabelText(sub, text)) return YES;
    }
    return NO;
}

// ---------- 聊天页右下角「+」长按：直达插件设置 ----------
// 「+」是输入栏最右边的附件按钮（MMInputToolView.attachmentButton），
// 正常点按是打开功能面板；长按 0.5 秒就直接推插件的二级设置页。
// 装在 BaseMsgContentViewController 的 viewDidAppear / viewDidLayoutSubviews 里
// （输入栏可能重建，用关联对象去重，保证每个按钮只装一次）。
static void ReuseInstallPlusLongPress(BaseMsgContentViewController *chatVC) {
    @try {
        id toolView = nil;
        if ([chatVC respondsToSelector:@selector(getInputToolView)]) toolView = [chatVC getInputToolView];
        if (!toolView) { @try { toolView = [chatVC valueForKey:@"_inputToolView"]; } @catch (__unused NSException *e) {} }
        if (!toolView) return;
        id plusBtn = nil;
        if ([toolView respondsToSelector:@selector(attachmentButton)]) plusBtn = [toolView attachmentButton];
        if (!plusBtn) { @try { plusBtn = [toolView valueForKey:@"_attachmentButton"]; } @catch (__unused NSException *e) {} }
        if (![plusBtn isKindOfClass:[UIButton class]]) return;
        static char kReusePlusLongPressKey;
        if (objc_getAssociatedObject(plusBtn, &kReusePlusLongPressKey)) return;
        UILongPressGestureRecognizer *gr = [[UILongPressGestureRecognizer alloc] initWithTarget:chatVC action:@selector(onReusePlusLongPress:)];
        gr.minimumPressDuration = 0.5;
        [plusBtn addGestureRecognizer:gr];
        objc_setAssociatedObject(plusBtn, &kReusePlusLongPressKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *e) {}
}

%hook BaseMsgContentViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    ReuseInstallPlusLongPress(self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    ReuseInstallPlusLongPress(self);
}
- (void)onReusePlusLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state == UIGestureRecognizerStateBegan) {
        ReusePushSettingsPage(self);
    }
}
%end

// ---------- 真功能：往 MMMenuContentView 里加「复用」（兜底） ----------
// v3 诊断结论：长按菜单是 MMMenuWindow -> MMMenuContentView -> MMMenuItemView，
// 内容由 MMMenuItemData.itemRows（行数组）驱动，updateWithData:animated: 是渲染入口。
// v10 起主插入点改到 operationMenuItems，这里只保留兜底：万一菜单不是从
// operationMenuItems 来的，渲染前仍能追加一个「复用」（已做去重检查）。
// 开关：NSUserDefaults 的 WeChatReuseEnabled，默认开；设置页入口见上面 v10。

static BOOL ReuseSwitchEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseEnabled"];
    if (!v) return YES;
    return [v boolValue];
}

// ---------- 长按菜单：隐藏后自动重排 + 面板缩小 ----------
// 截图结论：只改 itemRows 能去掉被隐藏的项，但剩下的项还占着原来的格子
// （面板仍是 3 行高，行里留着空白），因为布局是按原数据算好的缓存位置。
// 所以这里在渲染完之后直接动手：把可见的按钮按顺序重新排进紧凑的格子，
// 行数少了就把面板高度缩掉，箭头那一边不动（箭头继续指着被长按的消息）。
// 只在确实隐藏了东西时才跑；已经是紧凑布局时什么都不做（幂等）。
static void ReuseCompactMenuLayout(UIView *contentView) {
    if (!contentView) return;
    @try {
        NSSet *hidden = ReuseHiddenMenuTitles();
        if (!hidden.count) return;
        NSArray *views = nil;
        @try { views = [contentView valueForKey:@"menuItemViews"]; } @catch (__unused NSException *e) {}
        if (!views.count) return;
        // 1. 先按当前 frame 量出格子：列 = 不同的 centerX，行 = 不同的 centerY。
        NSMutableArray *xs = [NSMutableArray array];
        NSMutableArray *ys = [NSMutableArray array];
        CGFloat itemH = 0;
        for (UIView *v in views) {
            if (itemH == 0 && v.bounds.size.height > 0) itemH = v.bounds.size.height;
            NSNumber *cx = @(llround(v.center.x));
            NSNumber *cy = @(llround(v.center.y));
            if (![xs containsObject:cx]) [xs addObject:cx];
            if (![ys containsObject:cy]) [ys addObject:cy];
        }
        [xs sortUsingSelector:@selector(compare:)];
        [ys sortUsingSelector:@selector(compare:)];
        NSUInteger cols = xs.count;
        NSUInteger oldRows = ys.count;
        // 格子量不出来（还没排好）就先不动，等下一次布局再说。
        if (cols < 2 || oldRows < 1 || itemH <= 0) return;
        if ([xs.lastObject doubleValue] - [xs.firstObject doubleValue] < itemH) return;
        // 2. 先数可见的按钮（不动界面），行数反而变多说明不是规则网格，不碰。
        NSUInteger visibleCount = 0;
        for (UIView *v in views) {
            NSString *t = nil;
            @try { t = [[v valueForKey:@"menuItem"] valueForKey:@"title"]; } @catch (__unused NSException *e) {}
            if (![hidden containsObject:t]) visibleCount++;
        }
        if (!visibleCount) return;
        NSUInteger newRows = (visibleCount + cols - 1) / cols;
        if (newRows > oldRows) return;
        // 3. 可见的按钮（按原来的顺序），被隐藏的从界面上拿掉。
        NSMutableArray *visible = [NSMutableArray array];
        for (UIView *v in views) {
            NSString *t = nil;
            @try { t = [[v valueForKey:@"menuItem"] valueForKey:@"title"]; } @catch (__unused NSException *e) {}
            if ([hidden containsObject:t]) [v removeFromSuperview];
            else [visible addObject:v];
        }
        // 4. 按顺序填进紧凑的格子（用最上面那几行的 Y）。
        for (NSUInteger i = 0; i < visible.count; i++) {
            UIView *v = visible[i];
            CGFloat cx = [xs[i % cols] doubleValue];
            CGFloat cy = [ys[i / cols] doubleValue];
            v.center = CGPointMake(cx, cy);
        }
        // 5. 更新 menuItemViews（去掉已隐藏的）；分隔线只留新行数需要的。
        @try { [contentView setValue:[visible copy] forKey:@"menuItemViews"]; } @catch (__unused NSException *e) {}
        NSArray *seps = nil;
        @try { seps = [contentView valueForKey:@"separatorViews"]; } @catch (__unused NSException *e) {}
        if (seps.count && newRows < oldRows) {
            NSMutableArray *keptSeps = [NSMutableArray array];
            for (NSUInteger i = 0; i < seps.count; i++) {
                UIView *s = seps[i];
                if (i + 1 < newRows) [keptSeps addObject:s];
                else [s removeFromSuperview];
            }
            @try { [contentView setValue:[keptSeps copy] forKey:@"separatorViews"]; } @catch (__unused NSException *e) {}
        }
        // 6. 行数少了就缩面板：箭头在下边就底边不动（顶边往下收），箭头在上边就顶边不动。
        if (newRows < oldRows) {
            CGFloat H = contentView.bounds.size.height;
            if (H > 0) {
                CGFloat bottomPad = H - ([ys[oldRows-1] doubleValue] + itemH / 2.0);
                CGFloat newH = [ys[newRows-1] doubleValue] + itemH / 2.0 + bottomPad;
                if (newH > 0 && newH < H - 0.5) {
                    UIView *arrow = nil;
                    @try { arrow = [contentView valueForKey:@"arrowImageView"]; } @catch (__unused NSException *e) {}
                    BOOL arrowAtBottom = arrow && arrow.center.y > H / 2.0;
                    if (arrowAtBottom && arrow) {
                        CGRect af = arrow.frame;
                        af.origin.y -= (H - newH);
                        arrow.frame = af;
                    }
                    CGRect b = contentView.bounds;
                    b.size.height = newH;
                    contentView.bounds = b;
                    CGPoint c = contentView.center;
                    if (arrowAtBottom) c.y += (H - newH) / 2.0;
                    contentView.center = c;
                }
            }
        }
    } @catch (__unused NSException *e) {}
}

%hook MMMenuContentView
- (id)initWithFrame:(CGRect)frame {
    ReuseHookLog(@"MMMenuContentView initWithFrame");
    return %orig;
}
- (void)setMenuData:(id)data {
    ReuseHookLog([NSString stringWithFormat:@"setMenuData: %@", NSStringFromClass([data class])]);
    %orig;
}
- (void)makeItemsView {
    ReuseHookLog(@"makeItemsView");
    %orig;
}
- (void)updateWithData:(id)data animated:(BOOL)animated {
    @try {
        // 隐藏按钮：不管开关开不开，按名字把对应项从行里拿掉，
        // 再把剩下的按每行 maxCountPerLine 重新排成紧凑的行（不留空行）。
        // （只改数据还不够：截图里剩下的项仍占着原来的格子，
        //  所以渲染完还要再走一遍下面的 ReuseCompactMenuLayout 直接重排。）
        NSSet *hidden = ReuseHiddenMenuTitles();
        if (hidden.count) {
            NSArray *rows = nil;
            @try { rows = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
            if (rows.count) {
                NSMutableArray *flat = [NSMutableArray array];
                NSUInteger total = 0;
                for (NSArray *row in rows) {
                    total += row.count;
                    for (id it in row) {
                        NSString *t = nil;
                        @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                        if (![hidden containsObject:t]) [flat addObject:it];
                    }
                }
                if (flat.count < total) {
                    long long perLine = 5;
                    @try { NSNumber *n = [data valueForKey:@"maxCountPerLine"]; if (n) perLine = [n longLongValue]; } @catch (__unused NSException *e) {}
                    if (perLine <= 0) perLine = 5;
                    NSMutableArray *newRows = [NSMutableArray array];
                    for (NSUInteger i = 0; i < flat.count; i += (NSUInteger)perLine) {
                        NSRange range = NSMakeRange(i, MIN((NSUInteger)perLine, flat.count - i));
                        [newRows addObject:[flat subarrayWithRange:range]];
                    }
                    if ([data respondsToSelector:@selector(setItemRows:)]) {
                        [data performSelector:@selector(setItemRows:) withObject:newRows];
                    }
                    // 让布局按新的行数重新算一次面板尺寸。
                    if ([data respondsToSelector:@selector(calculateMenuLayout)]) {
                        [data performSelector:@selector(calculateMenuLayout)];
                    }
                }
            }
        }
        if (ReuseSwitchEnabled()) {
            NSString *text = ReuseCurrentLongPressedText();
            NSArray *itemRows = nil;
            @try { itemRows = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
            ReuseHookLog([NSString stringWithFormat:@"updateWithData: data=%@ rows=%lu textLen=%lu switch=ON", NSStringFromClass([data class]), (unsigned long)itemRows.count, (unsigned long)text.length]);
            if (text.length) {
                gReusePendingText = [text copy];
                id firstItem = nil;
                for (NSArray *row in itemRows) { if (row.count) { firstItem = row[0]; break; } }
                BOOL hasReuse = NO;
                for (NSArray *row in itemRows) for (id it in row) {
                    NSString *t = nil;
                    @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    if ([t isEqualToString:@"复用"]) hasReuse = YES;
                }
                ReuseHookLog([NSString stringWithFormat:@"  firstItem=%@ hasReuse=%d", NSStringFromClass([firstItem class]), hasReuse]);
                if (firstItem && !hasReuse && ![hidden containsObject:@"复用"]) {
                    // v10 头文件：MMMenuItem 有 initWithTitle:，点按走 actionBlock。
                    MMMenuItem *newItem = [[%c(MMMenuItem) alloc] initWithTitle:@"复用"];
                    if (!newItem) {
                        newItem = [[[firstItem class] alloc] init];
                        @try { [newItem setValue:@"复用" forKey:@"title"]; } @catch (__unused NSException *e) {}
                    }
                    // 图标：SF Symbol 上下双箭头，拿不到再复用第一项（复制）的图标。
                    UIImage *reuseIcon = ReuseReuseMenuIcon(firstItem);
                    if (reuseIcon) [newItem setValue:reuseIcon forKey:@"iconImage"];
                    NSString *reuseText = [text copy];
                    [newItem setActionBlock:^(id item) {
                        ReuseHideMenu();
                        ReuseFillInputBox(reuseText);
                    }];
                    NSString *nt = nil;
                    @try { nt = [newItem valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    ReuseHookLog([NSString stringWithFormat:@"  newItem=%@ title=%@", NSStringFromClass([newItem class]), nt ?: @"(nil)"]);
                    NSMutableArray *newRows = [itemRows mutableCopy];
                    NSMutableArray *lastRow = nil;
                    if (newRows.count) lastRow = [[newRows lastObject] mutableCopy];
                    if (!lastRow) {
                        lastRow = [NSMutableArray array];
                        [newRows addObject:lastRow];
                    } else {
                        [newRows replaceObjectAtIndex:newRows.count - 1 withObject:lastRow];
                    }
                    [lastRow addObject:newItem];
                    if ([data respondsToSelector:@selector(setItemRows:)]) {
                        [data performSelector:@selector(setItemRows:) withObject:newRows];
                        NSArray *rowsAfter = nil;
                        @try { rowsAfter = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
                        NSUInteger total = 0;
                        for (NSArray *r in rowsAfter) total += r.count;
                        ReuseHookLog([NSString stringWithFormat:@"  appended 复用 to last row, rowsAfter=%lu totalItems=%lu", (unsigned long)rowsAfter.count, (unsigned long)total]);
                    } else {
                        ReuseHookLog(@"  setItemRows NOT FOUND");
                    }
                }
            } else {
                gReusePendingText = nil;
            }
        } else {
            ReuseHookLog(@"updateWithData: switch=OFF");
        }
    } @catch (__unused NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"updateWithData EXCEPTION: %@", e]);
    }
    %orig;
    // 隐藏后重排 + 缩面板（只在确实隐藏了东西时才动，见函数内判断）。
    ReuseCompactMenuLayout(self);
}
- (void)updateSubviewsFrame {
    %orig;
    // 布局可能在动画里再跑一次，把重排再应用一遍（幂等）。
    ReuseCompactMenuLayout(self);
}
%end

%hook MMMenuItemView
- (void)onItemButtonClick:(id)sender {
    NSString *title = nil;
    @try { title = [[self valueForKey:@"menuItem"] valueForKey:@"title"]; } @catch (__unused NSException *e) {}
    ReuseHookLog([NSString stringWithFormat:@"onItemButtonClick: title=%@", title ?: @"(nil)"]);
    if ([title isEqualToString:@"复用"]) {
        // v11：不要只依赖 gReusePendingText——v10 点按到了这里却没反应，
        // 很可能就是它在点按时是空的（或关菜单/填框悄悄失败）。
        // 没有就现算，再没有才交给 %orig（让 actionBlock 再试一次）。
        NSString *text = gReusePendingText;
        gReusePendingText = nil;
        if (!text.length) text = ReuseCurrentLongPressedText();
        if (text.length) {
            ReuseHookLog([NSString stringWithFormat:@"onItemButtonClick 复用: fill len=%lu", (unsigned long)text.length]);
            ReuseHideMenu();
            ReuseFillInputBox(text);
        } else {
            ReuseHookLog(@"onItemButtonClick 复用: NO TEXT, fall back to %orig");
            %orig;
        }
        return;
    }
    %orig;
}
%end

%ctor {
    // 只打一条日志确认插件已注入，不弹任何提示。
    NSLog(@"[WeChatReuse] loaded, bundle=%@", [[NSBundle mainBundle] bundleIdentifier]);
}
