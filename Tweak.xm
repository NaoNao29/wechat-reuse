// WeChatReuse - 微信聊天页长按菜单增加「复用」
// 目标版本：微信 iOS 8.0.79
// 功能：长按一条消息 -> 菜单出现「复用」-> 把该消息文本填入底部输入框（不发送）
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
// 不同版本二选一，下面的 %hook 会分别尝试，找不到的类 Logos 会跳过，不会崩。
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
@end

// 前置声明：开关状态函数定义在文件后半段，hook 里先用到。
static BOOL ReuseSwitchEnabled(void);

// ---------- 工具 ----------

static NSString * const kReuseCurrentTextKey = @"WeChatReuse_currentText";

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

static UIViewController *ReuseTopViewController(void) {
    UIWindow *window = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if (w.isKeyWindow) { window = w; break; }
            }
        }
    }
    if (!window) {
        // keyWindow 自 iOS 13 起废弃，但作为兜底在真机上仍可用；
        // 新 SDK 把废弃警告当错误处理，这里显式屏蔽该警告。
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        window = [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
    }
    UIViewController *vc = window.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    while ([vc isKindOfClass:[UINavigationController class]])
        vc = ((UINavigationController *)vc).topViewController;
    while ([vc isKindOfClass:[UITabBarController class]])
        vc = ((UITabBarController *)vc).selectedViewController;
    return vc;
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
// v11：v10 用 ReuseTopViewController 拿到的 VC 是 StatusBarMonitorNavigationController，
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

// ---------- 诊断（免 Mac 版，临时用）：长按后把菜单真相复制到剪贴板 ----------
// 8.0.79 的菜单是微信自定义面板（截图里是深色三排图标：复制/转发/收藏/删除/多选……），
// 不是系统 UIMenuController，所以往 UIMenuController 里加项不会显示。
// 诊断版在长按后 0.8 秒遍历当前窗口，把菜单面板的类名、按钮标题、
// 以及名字里带 Menu/Popover/MsgContent 的类都收集起来，复制到剪贴板，
// 再弹一个小提示。用户把剪贴板内容粘贴发回，就能知道该 hook 哪个类。

static void ReuseDiagDumpView(UIView *view, int depth, NSMutableString *out) {
    if (!view || depth > 6) return;
    NSString *cls = NSStringFromClass([view class]);
    @try {
        if ([view isKindOfClass:[UILabel class]]) {
            NSString *t = ((UILabel *)view).text;
            if (t.length) [out appendFormat:@"\n%@  label:%@", [@"" stringByPaddingToLength:depth withString:@"  " startingAtIndex:0], t];
        } else if ([view isKindOfClass:[UIButton class]]) {
            NSString *t = [((UIButton *)view) titleForState:UIControlStateNormal];
            if (t.length) [out appendFormat:@"\n%@  button:%@", [@"" stringByPaddingToLength:depth withString:@"  " startingAtIndex:0], t];
        }
        if ([cls rangeOfString:@"Menu" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [cls rangeOfString:@"Popover" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [cls rangeOfString:@"ActionSheet" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            [out appendFormat:@"\n%@  MENU-VIEW: %@", [@"" stringByPaddingToLength:depth withString:@"  " startingAtIndex:0], cls];
        }
    } @catch (__unused NSException *e) {}
    for (UIView *sub in view.subviews) ReuseDiagDumpView(sub, depth + 1, out);
}

// ---------- 诊断 v3：菜单类的方法表 + live 实例的 ivar ----------
// menu-detected 已经抓到菜单真身：MMMenuWindow -> MMMenuContentView -> 14 个 MMMenuItemView。
// 但还不知道往哪个方法里加一项、以及长按的那条消息存在哪。
// v3 在菜单出现时额外 dump：菜单相关类的方法名、正在显示的菜单实例的成员变量、
// 聊天页顶层 VC 的成员变量（看被按的消息存在哪个 ivar 里）。

// ---------- 诊断 v5：hook 调用日志 ----------
// v4 的「复用」没出现，但不知道卡在哪一步：是 updateWithData: 没被调，
// 还是文本没算出来，还是 item 加上了但没渲染。
// v5 把关键 hook 的调用和每一步的结果记下来，菜单出现时一起发回。

static NSMutableString *gReuseHookLog = nil;

static void ReuseHookLog(NSString *msg) {
    if (!gReuseHookLog) gReuseHookLog = [NSMutableString string];
    @synchronized (gReuseHookLog) {
        [gReuseHookLog appendFormat:@"%@\n", msg];
        if (gReuseHookLog.length > 4000) [gReuseHookLog deleteCharactersInRange:NSMakeRange(0, 2000)];
    }
}

static void ReuseDiagDumpMethods(Class cls, NSMutableString *out) {
    if (!cls) return;
    [out appendFormat:@"methods of %@:\n", NSStringFromClass(cls)];
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    unsigned int shown = 0;
    for (unsigned int i = 0; i < count && shown < 120; i++) {
        [out appendFormat:@"  - %@\n", NSStringFromSelector(method_getName(methods[i]))];
        shown++;
    }
    free(methods);
}

static void ReuseDiagDumpIvarsOfClass(id obj, Class cls, NSMutableString *out) {
    if (!obj || !cls) { [out appendString:@"(nil object)\n"]; return; }
    [out appendFormat:@"ivars of %@:\n", NSStringFromClass(cls)];
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList(cls, &count);
    for (unsigned int i = 0; i < count; i++) {
        const char *name = ivar_getName(ivars[i]);
        const char *type = ivar_getTypeEncoding(ivars[i]);
        if (!name) continue;
        // 只读对象类型 ivar（@ 开头），非对象 ivar 只打印类型，避免读野指针
        if (type && type[0] == '@') {
            id val = nil;
            @try { val = object_getIvar(obj, ivars[i]); } @catch (__unused NSException *e) {}
            NSString *desc = @"(nil)";
            if (val) {
                @try {
                    if ([val isKindOfClass:[NSString class]]) {
                        NSString *s = (NSString *)val;
                        desc = s.length > 120 ? [[s substringToIndex:120] stringByAppendingString:@"..."] : s;
                    } else if ([val isKindOfClass:[NSArray class]]) {
                        NSArray *arr = (NSArray *)val;
                        NSMutableString *elems = [NSMutableString stringWithFormat:@"NSArray count=%lu [", (unsigned long)arr.count];
                        for (NSUInteger j = 0; j < arr.count && j < 16; j++) {
                            [elems appendFormat:@"%@, ", NSStringFromClass([arr[j] class])];
                        }
                        [elems appendString:@"]"];
                        desc = elems;
                    } else {
                        desc = [NSString stringWithFormat:@"<%@>", NSStringFromClass([val class])];
                    }
                } @catch (__unused NSException *e) { desc = @"(unreadable)"; }
            }
            [out appendFormat:@"  %s = %@\n", name, desc];
        } else {
            [out appendFormat:@"  %s (%s)\n", name, type ? type : "?"];
        }
    }
    free(ivars);
}

static void ReuseDiagDumpIvars(id obj, NSMutableString *out) {
    ReuseDiagDumpIvarsOfClass(obj, object_getClass(obj), out);
}

static UIView *ReuseDiagFindView(UIView *view, NSString *clsName) {
    if (!view) return nil;
    if ([NSStringFromClass([view class]) isEqualToString:clsName]) return view;
    for (UIView *sub in view.subviews) {
        UIView *found = ReuseDiagFindView(sub, clsName);
        if (found) return found;
    }
    return nil;
}

static void ReuseDiagCollect(NSString *trigger) {
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"[WeChatReuse diag] %@\n", trigger];
    [out appendFormat:@"BaseMsgContentViewController: %@\n", NSClassFromString(@"BaseMsgContentViewController") ? @"YES" : @"NO"];
    [out appendFormat:@"CMessageContentViewController: %@\n", NSClassFromString(@"CMessageContentViewController") ? @"YES" : @"NO"];
    [out appendFormat:@"CMessageWrap: %@\n", NSClassFromString(@"CMessageWrap") ? @"YES" : @"NO"];
    @try {
        UIMenuController *menu = [UIMenuController sharedMenuController];
        [out appendFormat:@"UIMenuController visible: %@ items: %lu\n", menu.isMenuVisible ? @"YES" : @"NO", (unsigned long)menu.menuItems.count];
        for (UIMenuItem *it in menu.menuItems) [out appendFormat:@"  sys-item: %@\n", it.title];
    } @catch (__unused NSException *e) { [out appendString:@"UIMenuController: error\n"]; }
    // 枚举名字带 Menu / Popover / MsgContent 的类
    @try {
        int count = objc_getClassList(NULL, 0);
        Class *list = (Class *)malloc(sizeof(Class) * count);
        count = objc_getClassList(list, count);
        int shown = 0;
        for (int i = 0; i < count && shown < 80; i++) {
            const char *n = class_getName(list[i]);
            if (!n) continue;
            NSString *name = [NSString stringWithUTF8String:n];
            if ([name rangeOfString:@"Menu" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [name rangeOfString:@"Popover" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [name rangeOfString:@"MsgContent" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [out appendFormat:@"class: %@\n", name];
                shown++;
            }
        }
        free(list);
    } @catch (__unused NSException *e) {}
    // 遍历所有窗口的视图，找菜单面板
    @try {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                [out appendFormat:@"window: %@ key:%@\n", NSStringFromClass([w class]), w.isKeyWindow ? @"YES" : @"NO"];
                ReuseDiagDumpView(w, 0, out);
            }
        }
    } @catch (__unused NSException *e) {}
    // 诊断 v3：菜单出现时，额外 dump 菜单类的方法表 + live 实例的 ivar，
    // 才能知道往哪个方法里加「复用」，以及长按的那条消息存在哪。
    if ([trigger isEqualToString:@"menu-detected"]) {
        @try {
            [out appendString:@"\n--- v3 menu methods ---\n"];
            for (NSString *name in @[@"MMMenuWindow", @"MMMenuContentView", @"MMMenuItemView", @"MMMenuItemData", @"MMAnchoredMenu", @"MMAnchoredMenuItem", @"WCSelectableMenuItem", @"WCTBaseMenuModel"]) {
                ReuseDiagDumpMethods(NSClassFromString(name), out);
            }
            UIView *menuView = nil;
            for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                    if (!menuView) menuView = ReuseDiagFindView(w, @"MMMenuContentView");
                }
            }
            [out appendString:@"\n--- v3 live menu ivars ---\n"];
            if (menuView) {
                ReuseDiagDumpIvars(menuView, out);
                // 第一个菜单项的 ivar（看标题/回调存在哪）
                for (UIView *sub in menuView.subviews) {
                    if ([NSStringFromClass([sub class]) isEqualToString:@"MMMenuItemView"]) {
                        ReuseDiagDumpIvars(sub, out);
                        break;
                    }
                }
            } else {
                [out appendString:@"MMMenuContentView not found\n"];
            }
            [out appendString:@"\n--- v3 menu controller + data ---\n"];
            @try {
                id menuDelegate = [menuView valueForKey:@"delegate"];
                if (menuDelegate) {
                    // MMMenuController 常被 KVO 包装，沿着父类往上 dump 3 层才能看到真方法
                    Class mc = object_getClass(menuDelegate);
                    for (int i = 0; i < 3 && mc; i++) {
                        [out appendFormat:@"== MMMenuController level %d: %@ ==\n", i, NSStringFromClass(mc)];
                        ReuseDiagDumpMethods(mc, out);
                        ReuseDiagDumpIvarsOfClass(menuDelegate, mc, out);
                        mc = class_getSuperclass(mc);
                    }
                }
            } @catch (__unused NSException *e) {}
            @try {
                id menuData = [menuView valueForKey:@"menuData"];
                if (menuData) {
                    ReuseDiagDumpIvars(menuData, out);
                    NSArray *rows = [menuData valueForKey:@"itemRows"];
                    for (NSArray *row in rows) {
                        for (id it in row) {
                            NSString *t = nil;
                            @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                            [out appendFormat:@"  item: <%@> title=%@\n", NSStringFromClass([it class]), t ?: @"(nil)"];
                        }
                        break;
                    }
                }
            } @catch (__unused NSException *e) {}
            [out appendString:@"\n--- v3 top VC ivars ---\n"];
            ReuseDiagDumpIvars(ReuseTopViewController(), out);
        } @catch (__unused NSException *e) {}
    }
    [out appendString:@"\n--- hook log ---\n"];
    if (gReuseHookLog.length) [out appendString:gReuseHookLog];
    else [out appendString:@"(empty)\n"];
    NSString *text = [out copy];
    NSLog(@"%@", text);
    dispatch_async(dispatch_get_main_queue(), ^{
        [UIPasteboard generalPasteboard].string = text;
        UIViewController *vc = ReuseTopViewController();
        if (!vc) return;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"WeChatReuse 诊断"
            message:@"诊断信息已复制到剪贴板，请粘贴发给闹闹。菜单是微信自定义面板，不是系统菜单。"
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [vc presentViewController:alert animated:YES completion:nil];
    });
}

// ---------- 真功能用的查找工具 ----------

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

static UIViewController *ReuseFindVCBySubstring(UIViewController *vc, NSString *sub) {
    if (!vc) return nil;
    if ([NSStringFromClass([vc class]) rangeOfString:sub options:NSCaseInsensitiveSearch].location != NSNotFound) return vc;
    for (UIViewController *child in vc.childViewControllers) {
        UIViewController *f = ReuseFindVCBySubstring(child, sub);
        if (f) return f;
    }
    if (vc.presentedViewController) {
        UIViewController *f = ReuseFindVCBySubstring(vc.presentedViewController, sub);
        if (f) return f;
    }
    if ([vc isKindOfClass:[UINavigationController class]]) {
        for (UIViewController *c in ((UINavigationController *)vc).viewControllers) {
            UIViewController *f = ReuseFindVCBySubstring(c, sub);
            if (f) return f;
        }
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        for (UIViewController *c in ((UITabBarController *)vc).viewControllers) {
            UIViewController *f = ReuseFindVCBySubstring(c, sub);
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
static void ReuseHookLogChatVCArrays(UIViewController *chatVC) {
    Class cls = [chatVC class];
    for (int level = 0; level < 4 && cls; level++) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(cls, &count);
        for (unsigned int i = 0; i < count; i++) {
            const char *name = ivar_getName(ivars[i]);
            const char *type = ivar_getTypeEncoding(ivars[i]);
            if (!name || !type || type[0] != '@') continue;
            id val = nil;
            @try { val = object_getIvar(chatVC, ivars[i]); } @catch (__unused NSException *e) {}
            if (!val) continue;
            if ([val isKindOfClass:[NSArray class]]) {
                NSArray *arr = (NSArray *)val;
                NSString *firstCls = arr.count ? NSStringFromClass([arr[0] class]) : @"-";
                ReuseHookLog([NSString stringWithFormat:@"chatVC[%@] %s = NSArray count=%lu first=%@", NSStringFromClass(cls), name, (unsigned long)arr.count, firstCls]);
            } else if ([val isKindOfClass:%c(CMessageWrap)]) {
                ReuseHookLog([NSString stringWithFormat:@"chatVC[%@] %s = <CMessageWrap>", NSStringFromClass(cls), name]);
            }
        }
        free(ivars);
        cls = class_getSuperclass(cls);
    }
}

// 菜单弹出那一刻现算长按的文本：聊天页 tableView 里离菜单框最近的有文本 cell。
static NSString *ReuseCurrentLongPressedText(void) {
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) { ReuseHookLog(@"text: chatVC NOT FOUND"); return nil; }
    UITableView *tv = ReuseFindTableView(chatVC.view);
    if (!tv) { ReuseHookLog(@"text: tableView NOT FOUND"); return nil; }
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
    int cellsWithText = 0;
    int selCount = 0, hlCount = 0, idx = 0;
    for (UITableViewCell *cell in tv.visibleCells) {
        // v6：记下每个可见 cell 的类名和选中/高亮状态，并 dump 第一个 cell 的 ivar，
        // 看消息 wrap 到底挂在哪个成员上（v5 是 withText=0，9 个 cell 全没取到文本）。
        if (idx < 9) {
            ReuseHookLog([NSString stringWithFormat:@"cell[%d]=%@ sel=%d hl=%d", idx, NSStringFromClass([cell class]), cell.isSelected ? 1 : 0, cell.isHighlighted ? 1 : 0]);
            if (idx == 0) ReuseDiagDumpIvars(cell, gReuseHookLog);
            // v7：被高亮的那个就是长按的那条，把它的 m_cellView 的 ivar 也 dump 出来，
            // 确认 wrap 到底挂在哪一级（v6 已知 cell 只有 m_cellView 这一个对象成员）。
            if (cell.isHighlighted) {
                id cellView = nil;
                @try { cellView = [cell valueForKey:@"m_cellView"]; } @catch (__unused NSException *e) {}
                if (cellView) ReuseDiagDumpIvars(cellView, gReuseHookLog);
            }
        }
        idx++;
        if (cell.isSelected) selCount++;
        if (cell.isHighlighted) hlCount++;
        NSString *text = ReuseTextFromWrap(ReuseWrapFromObject(cell));
        if (!text.length) continue;
        cellsWithText++;
        CGRect r = [cell convertRect:cell.bounds toView:nil];
        CGFloat score = fabs(CGRectGetMidY(r) - CGRectGetMidY(menuFrame));
        if (cell.isSelected || cell.isHighlighted) score -= 10000;
        if (score < bestScore) { bestScore = score; bestText = text; }
    }
    // v8：高亮 cell 的 m_cellView 是 TextMessageCellView，wrap 不在它身上，
    // 文本在 m_richTextView 里。直接从 RichTextView 读文本，并 dump 聊天 VC 的消息数组。
    if (!bestText.length) {
        UITableViewCell *hlCell = nil;
        for (UITableViewCell *cell in tv.visibleCells) { if (cell.isHighlighted) { hlCell = cell; break; } }
        if (hlCell) {
            id cellView = nil;
            @try { cellView = [hlCell valueForKey:@"m_cellView"]; } @catch (__unused NSException *e) {}
            // v10 头文件正路：先走 getCurrentMessageWrap，命中就不用再翻 RichTextView。
            NSString *hdrText = ReuseTextFromCellView(cellView);
            if (hdrText.length) {
                ReuseHookLog([NSString stringWithFormat:@"headerText len=%lu", (unsigned long)hdrText.length]);
                bestText = hdrText;
                bestScore = -20000;
            }
            id rich = nil;
            if (!bestText.length && cellView) { @try { rich = [cellView valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {} }
            if (rich) {
                ReuseHookLog([NSString stringWithFormat:@"richTextView class=%@", NSStringFromClass([rich class])]);
                ReuseDiagDumpMethods(object_getClass(rich), gReuseHookLog);
                ReuseDiagDumpIvars(rich, gReuseHookLog);
                NSArray *textKeys = @[@"text", @"attributedText", @"string", @"m_nsText", @"m_text", @"plainText", @"content", @"m_attributedText"];
                for (NSString *k in textKeys) {
                    @try {
                        id v = [rich valueForKey:k];
                        NSString *s = nil;
                        if ([v isKindOfClass:[NSString class]]) s = v;
                        else if ([v isKindOfClass:[NSAttributedString class]]) s = [(NSAttributedString *)v string];
                        if (s.length) {
                            ReuseHookLog([NSString stringWithFormat:@"richText key=%@ len=%lu", k, (unsigned long)s.length]);
                            bestText = s;
                            bestScore = -20000;
                            break;
                        }
                    } @catch (__unused NSException *e) {}
                }
                if (!bestText.length && [rich respondsToSelector:@selector(getTextString)]) {
                    NSString *s = [(RichTextView *)rich getTextString];
                    if (s.length) {
                        ReuseHookLog([NSString stringWithFormat:@"richText getTextString len=%lu", (unsigned long)s.length]);
                        bestText = s;
                        bestScore = -20000;
                    }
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
                        if (joined.length) {
                            ReuseHookLog([NSString stringWithFormat:@"richText styles joined len=%lu", (unsigned long)joined.length]);
                            bestText = joined;
                            bestScore = -20000;
                        } else {
                            ReuseHookLog([NSString stringWithFormat:@"richText styles count=%lu joined=0", (unsigned long)styles.count]);
                        }
                    }
                }
                if (!bestText.length && [rich isKindOfClass:[UIView class]]) {
                    for (UIView *sub in [(UIView *)rich subviews]) {
                        if ([sub isKindOfClass:[UILabel class]]) {
                            NSString *s = ((UILabel *)sub).text;
                            if (s.length) {
                                ReuseHookLog([NSString stringWithFormat:@"richText sublabel len=%lu", (unsigned long)s.length]);
                                bestText = s;
                                bestScore = -20000;
                                break;
                            }
                        }
                    }
                }
            } else if (!bestText.length) {
                ReuseHookLog(@"richTextView NOT FOUND");
            }
        }
        ReuseHookLogChatVCArrays(chatVC);
        NSArray *nodes = nil;
        @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
        if ([nodes isKindOfClass:[NSArray class]]) {
            for (id node in nodes) {
                NSString *cn = NSStringFromClass([node class]);
                if ([cn containsString:@"Time"]) continue;
                ReuseHookLog([NSString stringWithFormat:@"node class=%@", cn]);
                ReuseDiagDumpIvars(node, gReuseHookLog);
                break;
            }
        }
        ReuseHookLog([NSString stringWithFormat:@"table rows=%ld", (long)[tv numberOfRowsInSection:0]]);
    }
    ReuseHookLog([NSString stringWithFormat:@"text: visibleCells=%lu withText=%d sel=%d hl=%d bestLen=%lu bestScore=%.0f menuFrame=%@", (unsigned long)tv.visibleCells.count, cellsWithText, selCount, hlCount, (unsigned long)bestText.length, (double)bestScore, NSStringFromCGRect(menuFrame)]);
    return bestText;
}

// ---------- 诊断 v2：定时扫描，不依赖长按入口 ----------
// v1 的长按诊断没反应，说明 8.0.79 里长按根本不走
// BaseMsgContentViewController 的 onLongPress:（这个方法可能不存在，
// hook 挂不上）。v2 改为每 1.5 秒扫一次窗口：只要菜单面板出现
// （认出「复制/转发/收藏/删除」等标题），就立刻收集一次并弹提示。
// 用户只要长按出菜单、等两秒，诊断就会自己弹出来。

static BOOL gReuseDiagMenuReported = NO;
static BOOL gReuseDiagSettingsReported = NO;

static void ReuseDiagScanForMenuTitles(UIView *view, NSSet *menuTitles, NSMutableString *foundTitles, int *hits) {
    if (!view) return;
    @try {
        if ([view isKindOfClass:[UILabel class]]) {
            NSString *t = ((UILabel *)view).text;
            if (t.length && [menuTitles containsObject:t]) {
                (*hits)++;
                if (foundTitles) [foundTitles appendFormat:@"%@ ", t];
            }
        } else if ([view isKindOfClass:[UIButton class]]) {
            NSString *t = [((UIButton *)view) titleForState:UIControlStateNormal];
            if (t.length && [menuTitles containsObject:t]) {
                (*hits)++;
                if (foundTitles) [foundTitles appendFormat:@"%@ ", t];
            }
        }
    } @catch (__unused NSException *e) {}
    for (UIView *sub in view.subviews) ReuseDiagScanForMenuTitles(sub, menuTitles, foundTitles, hits);
}

static BOOL ReuseDiagMenuVisible(NSMutableString *foundTitles) {
    static NSSet *menuTitles = nil;
    static dispatch_once_t once = 0;
    dispatch_once(&once, ^{
        menuTitles = [NSSet setWithObjects:@"复制", @"转发", @"收藏", @"删除", @"多选",
                      @"引用", @"提醒", @"翻译", @"搜一搜", @"置顶", @"连续朗读", nil];
    });
    int hits = 0;
    @try {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows)
                ReuseDiagScanForMenuTitles(w, menuTitles, foundTitles, &hits);
        }
    } @catch (__unused NSException *e) {}
    return hits >= 2;
}

static void ReuseDiagStartTimer(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:YES block:^(NSTimer * _Nonnull timer) {
            @try {
                NSMutableString *titles = [NSMutableString string];
                BOOL visible = ReuseDiagMenuVisible(titles);
                if (visible && !gReuseDiagMenuReported) {
                    gReuseDiagMenuReported = YES;
                    NSLog(@"[WeChatReuse diag] menu detected: %@", titles);
                    ReuseDiagCollect(@"menu-detected");
                } else if (!visible) {
                    gReuseDiagMenuReported = NO;
                }
                // 诊断 v4：顺带抓设置页结构（为开关入口定位）。
                // 用户进一次「我 -> 设置」，定时器看到类名含 Setting 的 VC 就 dump 它的方法表 + ivar。
                @try {
                    UIViewController *settingsVC = nil;
                    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                            if (!settingsVC) settingsVC = ReuseFindVCBySubstring(w.rootViewController, @"Setting");
                        }
                    }
                    if (settingsVC) {
                        if (!gReuseDiagSettingsReported) {
                            gReuseDiagSettingsReported = YES;
                            NSMutableString *s = [NSMutableString stringWithFormat:@"[WeChatReuse diag] settings-vc %@\n", NSStringFromClass([settingsVC class])];
                            // KVO 包装类本身没有 ivar，沿着父类往上 dump 3 层才能看到真成员
                            Class sc = [settingsVC class];
                            for (int i = 0; i < 4 && sc; i++) {
                                [s appendFormat:@"== level %d: %@ ==\n", i, NSStringFromClass(sc)];
                                ReuseDiagDumpMethods(sc, s);
                                ReuseDiagDumpIvarsOfClass(settingsVC, sc, s);
                                sc = class_getSuperclass(sc);
                            }
                            // 设置页表格结构相关的类（为开关入口定位）
                            for (NSString *name in @[@"MMTableViewInfo", @"MMTableViewCellInfo", @"MMTableViewSectionInfo"]) {
                                ReuseDiagDumpMethods(NSClassFromString(name), s);
                            }
                            NSString *txt = [s copy];
                            NSLog(@"%@", txt);
                            dispatch_async(dispatch_get_main_queue(), ^{
                                [UIPasteboard generalPasteboard].string = txt;
                                UIViewController *vc = ReuseTopViewController();
                                if (!vc) return;
                                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"WeChatReuse 诊断"
                                    message:@"设置页信息已复制到剪贴板，请粘贴发给闹闹。"
                                    preferredStyle:UIAlertControllerStyleAlert];
                                [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
                                [vc presentViewController:alert animated:YES completion:nil];
                            });
                        }
                    } else {
                        gReuseDiagSettingsReported = NO;
                    }
                } @catch (__unused NSException *e) {}
            } @catch (__unused NSException *e) {}
        }];
    });
}

// ---------- 真功能 v10：按头文件，在菜单项的源头加「复用」 ----------
// 头文件结论：长按菜单的 14 项是 TextMessageCellView.operationMenuItems 造出来的
// 取图片里最常见的非透明像素颜色（菜单图标是单色 glyph，
// 这个颜色就是它在屏幕上的显示色，深色/浅色模式各取各的）。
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
    BOOL dark = NO;
    @try { dark = [UITraitCollection currentTraitCollection].userInterfaceStyle == UIUserInterfaceStyleDark; } @catch (__unused NSException *e) {}
    BOOL suspicious = NO;
    if (color) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([color getRed:&r green:&g blue:&b alpha:&a]) {
            CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
            suspicious = (dark && lum < 0.15) || (!dark && lum > 0.85);
        } else {
            suspicious = YES;
        }
    } else {
        suspicious = YES;
    }
    if (suspicious) {
        @try {
            UIColor *label = [UIColor labelColor];
            if (@available(iOS 13.0, *)) label = [label resolvedColorWithTraitCollection:[UITraitCollection currentTraitCollection]];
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
        if (!ReuseSwitchEnabled()) return origItems;
        NSString *text = ReuseTextFromCellView(self);
        NSUInteger count = [origItems respondsToSelector:@selector(count)] ? [origItems count] : 0;
        ReuseHookLog([NSString stringWithFormat:@"operationMenuItems: items=%lu textLen=%lu", (unsigned long)count, (unsigned long)text.length]);
        if (!text.length) return origItems;
        for (id it in origItems) {
            NSString *t = nil;
            @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
            if ([t isEqualToString:@"复用"]) return origItems;
        }
        MMMenuItem *reuseItem = [[%c(MMMenuItem) alloc] initWithTitle:@"复用"];
        NSString *reuseText = [text copy];
        // 图标：SF Symbol 上下双箭头，拿不到再复用「复制」那一项的图标。
        id copyItem = nil;
        for (id it in origItems) {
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
        NSMutableArray *arr = nil;
        if ([origItems isKindOfClass:[NSMutableArray class]]) arr = origItems;
        else if ([origItems isKindOfClass:[NSArray class]]) arr = [origItems mutableCopy];
        if (!arr) arr = [NSMutableArray array];
        [arr addObject:reuseItem];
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
        BOOL exists = NO;
        NSArray *sections = nil;
        @try { sections = [mgr getAllSections]; } @catch (__unused NSException *e) {}
        for (id sec in sections) {
            NSString *h = nil;
            @try { h = [sec headerTitle]; } @catch (__unused NSException *e) {}
            if ([h isEqualToString:@"插件设置"]) { exists = YES; break; }
        }
        ReuseHookLog([NSString stringWithFormat:@"settings: sections=%lu exists=%d", (unsigned long)sections.count, exists]);
        if (!exists) {
            id cellMgr = [%c(WCTableViewCellManager) switchCellForSel:@selector(reuseSwitchChanged:) target:self title:@"消息复用" on:ReuseSwitchEnabled()];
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
                if (firstItem && !hasReuse) {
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

// ---------- 核心：拦截长按，记下当前消息 ----------

// 长按手势里，微信会把被按的消息存在 VC / cell 上。
// 这里在 %orig 之后，从手势的 view 往上找 cell，再从 cell 上取 wrap。
// 不同版本的长按方法名可能不同（onLongPress: / onLongPressMessage: 等），
// 如果你的版本方法名不一样，改下面 %hook 的方法名即可，逻辑不变。

%hook BaseMsgContentViewController

- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if (action == @selector(reuseMessage:)) {
        NSString *text = objc_getAssociatedObject(self, (__bridge const void *)kReuseCurrentTextKey);
        return text.length > 0;
    }
    return %orig;
}

- (void)reuseMessage:(id)sender {
    NSString *text = objc_getAssociatedObject(self, (__bridge const void *)kReuseCurrentTextKey);
    if (!text.length) return;
    // setMenuVisible: 自 iOS 13 起废弃，但点「复用」后关菜单仍可用；
    // 新 SDK 把废弃警告当错误处理，这里显式屏蔽该警告。
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    [UIMenuController sharedMenuController].menuVisible = NO;
#pragma clang diagnostic pop
    ReuseFillInputBox(text);
}

- (void)onLongPress:(UILongPressGestureRecognizer *)gesture {
    %orig;
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    // 诊断：长按 0.8 秒后（自定义菜单已弹出）收集菜单真相并复制到剪贴板
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        ReuseDiagCollect(@"long-press");
    });

    // 1) 从手势 view 找 cell -> wrap
    UIView *view = gesture.view;
    CMessageWrap *wrap = nil;
    UIView *v = view;
    while (v && !wrap) {
        wrap = ReuseWrapFromObject(v);
        // cell 上常有 m_messageWrap 这类属性，直接对 view 本身 KVC 也试一下
        if (!wrap && [v isKindOfClass:[UITableViewCell class]]) {
            wrap = ReuseWrapFromObject(v);
        }
        v = v.superview;
    }
    // 2) 兜底：从 tableView 的选中 cell 取
    if (!wrap) {
        for (UIView *sub in self.view.subviews) {
            if ([sub isKindOfClass:[UITableView class]]) {
                UITableView *tv = (UITableView *)sub;
                NSIndexPath *ip = tv.indexPathForSelectedRow;
                if (ip) {
                    UITableViewCell *cell = [tv cellForRowAtIndexPath:ip];
                    wrap = ReuseWrapFromObject(cell);
                }
                break;
            }
        }
    }

    NSString *text = ReuseTextFromWrap(wrap);
    // 注：如果 wrap 里没文本（图片/表情等），m_nsContent 为空，
    // 「复用」会因 canPerformAction 返回 NO 而不显示，这是有意为之，
    // 只复用纯文本消息最稳妥。

    if (text.length) {
        objc_setAssociatedObject(self, (__bridge const void *)kReuseCurrentTextKey,
                                 text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }

    // 4) 给系统菜单追加「复用」
    // 微信新版用的是自定义菜单（MMMenu / WCMenu），不是 UIMenuController，
    // 那时这段不生效，需要改 hook 自定义菜单的创建方法，见 README 第 3 节。
    // 老版 / 仍走 UIMenuController 的版本，这段直接生效：
    dispatch_async(dispatch_get_main_queue(), ^{
        UIMenuController *menu = [UIMenuController sharedMenuController];
        if (!menu.isMenuVisible) return;
        NSMutableArray *items = [menu.menuItems mutableCopy] ?: [NSMutableArray array];
        BOOL hasReuse = NO;
        for (UIMenuItem *it in items) {
            if ([it.title isEqualToString:@"复用"]) { hasReuse = YES; break; }
        }
        if (!hasReuse && text.length) {
            UIMenuItem *reuse = [[UIMenuItem alloc] initWithTitle:@"复用"
                                                           action:@selector(reuseMessage:)];
            [items addObject:reuse];
            menu.menuItems = items;
            [menu update];
        }
    });
}

%end

// 同一个逻辑再挂到另一个常见 VC 名上，避免版本换名导致完全失效。
// 如果你的版本只有一个，另一个 %hook 会被 Logos 静默跳过。
%hook CMessageContentViewController
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if (action == @selector(reuseMessage:)) return YES;
    return %orig;
}
- (void)reuseMessage:(id)sender {
    NSString *text = objc_getAssociatedObject(self, (__bridge const void *)kReuseCurrentTextKey);
    if (text.length) ReuseFillInputBox(text);
}
%end

%ctor {
    // 启动时打一条日志，方便在 Console / Frida 里确认插件已注入
    NSLog(@"[WeChatReuse] loaded, bundle=%@", [[NSBundle mainBundle] bundleIdentifier]);
    // 诊断 v2：启动定时扫描，长按出菜单后不用等 hook，定时器自己会发现菜单并弹提示。
    ReuseDiagStartTimer();
    // 诊断版：启动 3 秒后弹一次提示并复制诊断信息，确认 dylib 真的被加载了。
    // 如果连这个提示都没出现，说明 LCSign 注入本身没生效，不用再查菜单。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        ReuseDiagCollect(@"launch");
    });
}
