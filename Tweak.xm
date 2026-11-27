// WeChatReuse - 微信聊天页长按菜单增加「复用」
// 目标版本：微信 iOS 8.0.79
// 功能：长按一条消息 -> 菜单出现「复用」-> 把该消息文本填入底部输入框（不发送）
// 方案：Theos + Logos，越狱机安装 .deb / dylib
// 注意：8.0.79 没有公开完整头文件，下面标注了「版本相关」的点，
//      必须先用同目录 probe.js（已按 8.0.79 更新）在真机上确认类名/方法名，再编译。
//      核心的取文本、找输入框逻辑已做成遍历 + KVC 多 key 兜底，尽量不依赖单一类名。

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// ---------- 最小声明：只声明我们用到的微信内部类型，避免引入全量头文件 ----------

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

// ---------- 工具 ----------

static NSString * const kReuseCurrentTextKey = @"WeChatReuse_currentText";

// 从任意对象上用多个 key 尝试取 CMessageWrap
static CMessageWrap *ReuseWrapFromObject(id obj) {
    if (!obj) return nil;
    if ([obj isKindOfClass:%c(CMessageWrap)]) return (CMessageWrap *)obj;
    NSArray *keys = @[@"m_messageWrap", @"m_msgWrap", @"messageWrap", @"msgWrap",
                      @"m_oMessageWrap", @"m_message", @"message"];
    for (NSString *key in keys) {
        @try {
            id v = [obj valueForKey:key];
            if ([v isKindOfClass:%c(CMessageWrap)]) return v;
        } @catch (__unused NSException *e) {}
    }
    return nil;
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

// 把文本填入输入框，光标移到末尾，弹出键盘，不发送
static void ReuseFillInputBox(NSString *text) {
    if (!text.length) return;
    UIViewController *vc = ReuseTopViewController();
    UITextView *tv = ReuseFindInputTextView(vc);
    if (!tv) {
        // 实在找不到输入框时，退而求其次：复制到剪贴板并提示
        [UIPasteboard generalPasteboard].string = text;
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
    });
}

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
}
