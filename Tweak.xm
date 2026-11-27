// WeChatReuse - 微信聊天页长按菜单增加「复用」
// 目标版本：微信 iOS 8.0.79
// 功能：长按一条消息 -> 菜单出现「复用」-> 把该消息文本填入底部输入框（不发送）
//       设置页顶部「插件设置」分组：消息复用开关 + 二级菜单「隐藏菜单按钮」
//       （输入按钮名字，中文逗号，分隔，可写多个，对应菜单按钮隐藏）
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
@interface BaseMsgContentViewController : UIViewController
- (void)onLongPress:(UILongPressGestureRecognizer *)gesture;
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
// 开关行用 WCTableViewCellManager 的 switchCellForSel:target:title:on: 造，
// 挂到 WCTableViewSectionManager 的新分组里。
@interface NewSettingViewController : UIViewController
- (void)reloadTableData;
- (void)reuseSwitchChanged:(id)sender;
@end

@interface WCTableViewManager : NSObject
- (void)addSection:(id)section;
- (void)insertSection:(id)section At:(unsigned int)index;
- (void)removeSectionAt:(unsigned long long)index;
- (id)getAllSections;
- (void)reloadTableView;
@end

@interface WCTableViewSectionManager : NSObject
+ (id)sectionWithHeader:(id)header;
- (void)addCell:(id)cell;
- (id)headerTitle;
@end

@interface WCTableViewCellManager : NSObject
+ (id)switchCellForSel:(SEL)sel target:(id)target title:(id)title on:(BOOL)on;
@end

// 声明必须放在父类 WCTableViewCellManager 之后，否则编译器找不到父类。
@interface WCTableViewNormalCellManager : WCTableViewCellManager
- (void)switchDidChanged:(id)sender;
+ (id)normalCellForSel:(SEL)sel target:(id)target title:(id)title rightValue:(id)rightValue accessoryType:(long long)accessoryType;
@end

// 前置声明：开关状态函数定义在文件后半段，hook 里先用到。
static BOOL ReuseSwitchEnabled(void);
static NSSet *ReuseHiddenMenuTitles(void);
static NSString *ReuseHiddenMenuSummary(void);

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
// 设置页「插件设置」分组第二行「隐藏菜单按钮」，点进去是二级菜单编辑页。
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

// 二级菜单编辑页：一个多行输入框 + 右上角「保存」。
@interface ReuseHideMenuEditViewController : UIViewController
@property (nonatomic, strong) UITextView *inputView;
@end

@implementation ReuseHideMenuEditViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"隐藏菜单按钮";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"保存" style:UIBarButtonItemStyleDone target:self action:@selector(onReuseHideSave:)];
    UILabel *hint = [[UILabel alloc] init];
    hint.text = @"输入要隐藏的按钮名字，多个用中文逗号，分隔，例如：转语，复读鸡";
    hint.font = [UIFont systemFontOfSize:13];
    hint.textColor = [UIColor secondaryLabelColor];
    hint.numberOfLines = 0;
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:hint];
    UITextView *tv = [[UITextView alloc] init];
    tv.font = [UIFont systemFontOfSize:17];
    tv.text = [[NSUserDefaults standardUserDefaults] stringForKey:@"WeChatReuseHiddenMenuTitles"] ?: @"";
    tv.layer.borderColor = [UIColor separatorColor].CGColor;
    tv.layer.borderWidth = 1.0 / [UIScreen mainScreen].scale;
    tv.layer.cornerRadius = 8;
    tv.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:tv];
    self.inputView = tv;
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [hint.topAnchor constraintEqualToAnchor:g.topAnchor constant:16],
        [hint.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [hint.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [tv.topAnchor constraintEqualToAnchor:hint.bottomAnchor constant:12],
        [tv.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [tv.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [tv.heightAnchor constraintEqualToConstant:120],
    ]];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.inputView becomeFirstResponder];
}
- (void)onReuseHideSave:(id)sender {
    NSString *text = self.inputView.text ?: @"";
    [[NSUserDefaults standardUserDefaults] setObject:text forKey:@"WeChatReuseHiddenMenuTitles"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self.inputView resignFirstResponder];
    [self.navigationController popViewControllerAnimated:YES];
}
@end

// ---------- 设置页开关 v10：按头文件，在设置里加一行「消息复用」 ----------
// 头文件结论：设置页是 NewSettingViewController + WCTableViewManager，
// 开关行有现成工厂 WCTableViewCellManager.switchCellForSel:target:title:on:。
// 做法：hook reloadTableData，%orig 建好表之后，追加一个「插件设置」分组，
// 里面放一行开关，状态读写 NSUserDefaults 的 WeChatReuseEnabled（默认开）。
// 用分组标题去重，reloadTableData 多次调用也不会重复加。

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
            id cellMgr = [%c(WCTableViewCellManager) switchCellForSel:@selector(reuseSwitchChanged:) target:self title:@"消息复用" on:ReuseSwitchEnabled()];
            id sec = [%c(WCTableViewSectionManager) sectionWithHeader:@"插件设置"];
            [sec addCell:cellMgr];
            // 二级菜单：隐藏菜单按钮，点进去输入要隐藏的按钮名字。
            id hideCell = [%c(WCTableViewNormalCellManager) normalCellForSel:@selector(onReuseHideMenuEdit:) target:self title:@"隐藏菜单按钮" rightValue:ReuseHiddenMenuSummary() accessoryType:1];
            [sec addCell:hideCell];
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

- (void)reuseSwitchChanged:(id)sender {
    ReuseHookLog([NSString stringWithFormat:@"reuseSwitchChanged: sender=%@", sender ? NSStringFromClass([sender class]) : @"(nil)"]);
    if ([sender isKindOfClass:[UISwitch class]]) {
        BOOL on = ((UISwitch *)sender).isOn;
        [[NSUserDefaults standardUserDefaults] setBool:on forKey:@"WeChatReuseEnabled"];
        [[NSUserDefaults standardUserDefaults] synchronize];
        ReuseHookLog([NSString stringWithFormat:@"settings: switch -> %@", on ? @"ON" : @"OFF"]);
    }
    // sender 不是 UISwitch 时不知道新状态，不盲目取反；
    // 真正的写值由下面 WCTableViewNormalCellManager.switchDidChanged: 做。
}

// 二级菜单入口：点「隐藏菜单按钮」那一行，推编辑页。
- (void)onReuseHideMenuEdit:(id)sender {
    ReuseHookLog(@"onReuseHideMenuEdit: fired");
    ReuseHideMenuEditViewController *vc = [[ReuseHideMenuEditViewController alloc] init];
    UINavigationController *nav = self.navigationController;
    if (nav) [nav pushViewController:vc animated:YES];
}
%end

// 在 view 树里找文字等于 text 的 UILabel（用来认出「消息复用」那一行）。
static BOOL ReuseViewHasLabelText(UIView *view, NSString *text) {
    if (!view) return NO;
    if ([view isKindOfClass:[UILabel class]] && [((UILabel *)view).text isEqualToString:text]) return YES;
    for (UIView *sub in view.subviews) {
        if (ReuseViewHasLabelText(sub, text)) return YES;
    }
    return NO;
}

// ---------- 开关真正生效：hook 开关行的 change 回调 ----------
// v11 的开关拨了没反应：工厂 switchCellForSel 的 sel（reuseSwitchChanged:）
// 疑似根本没被调到。开关值变化时，WCTableViewNormalCellManager.switchDidChanged:
// 是 cell 内部的回调，这里直接 hook 它：认出「消息复用」那一行就把
// UISwitch.isOn 写进 NSUserDefaults，不依赖工厂的 sel/target 接线。
%hook WCTableViewNormalCellManager
- (void)switchDidChanged:(id)sender {
    %orig;
    @try {
        UISwitch *sw = nil;
        if ([sender isKindOfClass:[UISwitch class]]) sw = (UISwitch *)sender;
        UITableViewCell *cell = nil;
        if ([sender isKindOfClass:[UIView class]]) {
            UIView *v = (UIView *)sender;
            while (v && ![v isKindOfClass:[UITableViewCell class]]) v = v.superview;
            if ([v isKindOfClass:[UITableViewCell class]]) cell = (UITableViewCell *)v;
        }
        BOOL isMine = cell ? ReuseViewHasLabelText(cell, @"消息复用") : NO;
        ReuseHookLog([NSString stringWithFormat:@"switchDidChanged: sender=%@ isOn=%d isMine=%d", sender ? NSStringFromClass([sender class]) : @"(nil)", sw ? (int)sw.isOn : -1, isMine]);
        if (isMine && sw) {
            [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:@"WeChatReuseEnabled"];
            [[NSUserDefaults standardUserDefaults] synchronize];
            ReuseHookLog([NSString stringWithFormat:@"settings: switch -> %@", sw.isOn ? @"ON" : @"OFF"]);
        }
    } @catch (NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"switchDidChanged EXCEPTION: %@", e]);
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
        // 隐藏按钮：不管开关开不开，按名字把对应项从行里拿掉。
        NSSet *hidden = ReuseHiddenMenuTitles();
        if (hidden.count) {
            NSArray *rows = nil;
            @try { rows = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
            if (rows.count) {
                NSMutableArray *newRows = [NSMutableArray array];
                BOOL changed = NO;
                for (NSArray *row in rows) {
                    NSMutableArray *kept = [NSMutableArray array];
                    for (id it in row) {
                        NSString *t = nil;
                        @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                        if ([hidden containsObject:t]) changed = YES;
                        else [kept addObject:it];
                    }
                    [newRows addObject:kept];
                }
                if (changed && [data respondsToSelector:@selector(setItemRows:)]) {
                    [data performSelector:@selector(setItemRows:) withObject:newRows];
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
