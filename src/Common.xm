// WCGlow · Common
// 通用工具：取消息 wrap / 文本、找输入框 / VC / 表格、填入 / 清空输入框、提示条
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"
#import <UIKit/UIGestureRecognizerSubclass.h>

// ---------- 工具 ----------

// 从任意对象上用多个 key 尝试取 CMessageWrap（深度优先，最多 4 层，
// 8.0.79 的路径是 cell -> m_cellView -> ... -> wrap；已用 seen 集防环）。
CMessageWrap *WCGWrapFromObjectDepth(id obj, int depth, NSMutableSet *seen) {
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
        CMessageWrap *w = WCGWrapFromObjectDepth(v, depth - 1, seen);
        if (w) return w;
    }
    return nil;
}

CMessageWrap *WCGWrapFromObject(id obj) {
    return WCGWrapFromObjectDepth(obj, 4, [NSMutableSet set]);
}

// 从一条消息里取可复用的文本
// 从一段 XML/appmsg 里抠出第一个 <tag>...</tag> 的纯文字（支持 CDATA）。
NSString *WCGXMLFirstTag(NSString *xml, NSString *tag) {
    if (!xml.length || !tag.length) return nil;
    NSString *open = [NSString stringWithFormat:@"<%@>", tag];
    NSRange r = [xml rangeOfString:open];
    if (r.location == NSNotFound) {
        open = [NSString stringWithFormat:@"<%@ ", tag];   // 带属性的开标签
        NSRange ra = [xml rangeOfString:open];
        if (ra.location == NSNotFound) return nil;
        NSRange gt = [xml rangeOfString:@">" options:0 range:NSMakeRange(ra.location, xml.length - ra.location)];
        if (gt.location == NSNotFound) return nil;
        r = NSMakeRange(ra.location, gt.location + 1 - ra.location);
    }
    NSString *rest = [xml substringFromIndex:r.location + r.length];
    NSRange close = [rest rangeOfString:[NSString stringWithFormat:@"</%@>", tag]];
    NSString *inner = close.location == NSNotFound ? rest : [rest substringToIndex:close.location];
    inner = [inner stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([inner hasPrefix:@"<![CDATA["] ) {
        inner = [inner substringFromIndex:9];
        NSRange e = [inner rangeOfString:@"]]>"];
        if (e.location != NSNotFound) inner = [inner substringToIndex:e.location];
    }
    return inner.length ? inner : nil;
}

// 复用取文本：文本消息直接给内容；引用/链接这类 appmsg 内容其实是一段 XML，
// 直接填进输入框是乱码，所以这里抽 <title>（引用消息的正文就在这里）。
NSString *WCGTextFromWrap(CMessageWrap *wrap) {
    if (!wrap) return nil;
    NSString *text = nil;
    @try { text = wrap.m_nsContent; } @catch (__unused NSException *e) {}
    if (!text.length) {
        @try { text = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    }
    if (!text.length) return text;
    // 是 appmsg XML 时抽正文；群消息会带「wxid:\n<xml>」前缀，一并剥掉。
    NSString *probe = text;
    NSRange nl = [probe rangeOfString:@"\n"];
    if (nl.location != NSNotFound && nl.location < 60 && [[probe substringFromIndex:nl.location + 1] hasPrefix:@"<"])
        probe = [probe substringFromIndex:nl.location + 1];
    if ([probe hasPrefix:@"<"] && ([probe containsString:@"<appmsg"] || [probe containsString:@"<msg"] || [probe containsString:@"<refermsg"])) {
        NSString *title = WCGXMLFirstTag(probe, @"title");
        if (title.length) return title;
        NSString *des = WCGXMLFirstTag(probe, @"des");
        if (des.length) return des;
    }
    return text;
}

// v10 头文件正路：从消息 cellView 上取文本。
// 顺序：getCurrentMessageWrap -> m_nsContent（图片/语音/表情包这里是空，
// 自然就不显示「复用」）-> cellView.getTextString -> RichTextView.textToCopy
// （「复制」用的就是它）-> getTextString -> getContent。
NSString *WCGTextFromCellView(id cellView) {
    if (!cellView) return nil;
    if ([cellView respondsToSelector:@selector(getCurrentMessageWrap)]) {
        CMessageWrap *wrap = nil;
        @try { wrap = [cellView getCurrentMessageWrap]; } @catch (__unused NSException *e) {}
        NSString *t = WCGTextFromWrap(wrap);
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

// 关菜单：头文件正路是 MMMenuController 单例 setMenuVisible:NO，
// 再兜底把 MMMenuWindow 藏起来。
// v11：v10 只调 setMenuVisible:animated: 就 return，菜单没关掉；
// 现在三路都走一遍（animated 版 + 属性版 + 直接藏窗口），每步都记日志。
void WCGHideMenu(void) {
    @try {
        id mc = [%c(MMMenuController) sharedMenuController];
        BOOL visible = NO;
        @try { if ([mc respondsToSelector:@selector(isMenuVisible)]) visible = [mc isMenuVisible]; } @catch (__unused NSException *e) {}
        WCGHookLog([NSString stringWithFormat:@"hideMenu: mc=%@ visible=%d", mc ? NSStringFromClass([mc class]) : @"(nil)", visible]);
        if (mc) {
            if ([mc respondsToSelector:@selector(setMenuVisible:animated:)]) {
                [mc setMenuVisible:NO animated:YES];
                WCGHookLog(@"hideMenu: setMenuVisible:animated: called");
            }
            if ([mc respondsToSelector:@selector(setMenuVisible:)]) {
                [mc setMenuVisible:NO];
                WCGHookLog(@"hideMenu: setMenuVisible: called");
            }
        }
    } @catch (__unused NSException *e) {
        WCGHookLog([NSString stringWithFormat:@"hideMenu EXCEPTION: %@", e]);
    }
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if ([NSStringFromClass([w class]) isEqualToString:@"MMMenuWindow"]) {
                w.hidden = YES;
                WCGHookLog(@"hideMenu: MMMenuWindow hidden");
            }
        }
    }
}

// 递归找输入框：聊天页底部那个 UITextView
// 不依赖 MMInputView 的具体名字，只认「在屏幕下半区、且是当前聊天 VC 里的 UITextView」
UITextView *WCGFindTextViewInView(UIView *view) {
    if ([view isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)view;
        // 输入框一般可编辑、不是消息气泡里的只读文本
        if (tv.editable) return tv;
    }
    for (UIView *sub in view.subviews) {
        UITextView *found = WCGFindTextViewInView(sub);
        if (found) return found;
    }
    return nil;
}

UITextView *WCGFindInputTextView(UIViewController *vc) {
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
                return WCGFindTextViewInView((UIView *)inputView);
        }
    } @catch (__unused NSException *e) {}
    // 2) 兜底：遍历整个 VC.view，取最靠下的可编辑 UITextView
    return WCGFindTextViewInView(vc.view);
}

// 全窗口找最靠下的可编辑 UITextView（聊天输入框一般在屏幕最底部）
static void WCGFindLowestEditableTextViewInView(UIView *view, UITextView **best, CGFloat *bestY) {
    if (!view) return;
    if ([view isKindOfClass:[UITextView class]] && ((UITextView *)view).editable) {
        CGFloat y = CGRectGetMaxY([view convertRect:view.bounds toView:nil]);
        if (y > *bestY) { *bestY = y; *best = (UITextView *)view; }
    }
    for (UIView *sub in view.subviews) WCGFindLowestEditableTextViewInView(sub, best, bestY);
}

// 把文本填入输入框，光标移到末尾，弹出键盘，不发送
// v11：v10 用顶层 VC 拿到的只是 StatusBarMonitorNavigationController，
// 里面找不到输入框，文本被悄悄送进了剪贴板。现在先用 WCGFindVC 直找聊天 VC，
// 找不到再全窗口找最靠下的可编辑 UITextView，每步都记日志。
void WCGFillInputBox(NSString *text) {
    if (!text.length) return;
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    UITextView *tv = nil;
    if (chatVC) tv = WCGFindInputTextView(chatVC);
    if (!tv) {
        CGFloat bestY = -1;
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if ([NSStringFromClass([w class]) isEqualToString:@"MMMenuWindow"]) continue;
                WCGFindLowestEditableTextViewInView(w, &tv, &bestY);
            }
        }
    }
    WCGHookLog([NSString stringWithFormat:@"fill: chatVC=%@ tv=%@", chatVC ? NSStringFromClass([chatVC class]) : @"(nil)", tv ? NSStringFromClass([tv class]) : @"(nil)"]);
    if (!tv) {
        // 实在找不到输入框时，退而求其次：复制到剪贴板并提示
        [UIPasteboard generalPasteboard].string = text;
        WCGHookLog(@"fill: NO textView, copied to pasteboard");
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
        WCGHookLog([NSString stringWithFormat:@"fill: done len=%lu", (unsigned long)text.length]);
    });
}

// 左滑「+」清空输入框：把输入栏文本置空，走 fill 那套联动
// （发 UITextViewTextDidChangeNotification + 调 delegate 的 textViewDidChange:，
// 这样发送按钮变灰、占位文字回来）；只清文本，不动回复/草稿，不弹键盘。
// v22 教训：MMGrowTextView 不是 UITextView（它是 MMUIView，里面包着一个
// MMTextView）。v21 直接拿它当 UITextView 用，isKindOfClass 拦住了，什么都没做。
// 正路是钻到里面那个真正的 MMTextView 再置空；同时调 growView 自己的 setText:
// （头文件里有），让它内部状态也清掉。
void WCGClearInputBoxFromToolView(id toolView) {
    if (!toolView) return;
    id growView = nil;
    @try { if ([toolView respondsToSelector:@selector(textView)]) growView = [toolView textView]; } @catch (__unused NSException *e) {}
    if (!growView) { @try { if ([toolView respondsToSelector:@selector(getGrowTextView)]) growView = [toolView getGrowTextView]; } @catch (__unused NSException *e) {} }
    if (!growView) { @try { growView = [toolView valueForKey:@"_textView"]; } @catch (__unused NSException *e) {} }
    if (!growView) return;
    UITextView *tv = nil;
    @try { id inner = [growView valueForKey:@"_textView"]; if ([inner isKindOfClass:[UITextView class]]) tv = inner; } @catch (__unused NSException *e) {}
    if (!tv && [growView isKindOfClass:[UIView class]]) tv = WCGFindTextViewInView((UIView *)growView);
    if (!tv) {
        // 实在找不到里面的 textView，就只调 growView 自己的 setText: 尽力清掉。
        @try { if ([growView respondsToSelector:@selector(setText:)]) [growView setText:@""]; } @catch (__unused NSException *e) {}
        return;
    }
    if (!tv.text.length) return;
    @try { if ([growView respondsToSelector:@selector(setText:)]) [growView setText:@""]; } @catch (__unused NSException *e) {}
    dispatch_async(dispatch_get_main_queue(), ^{
        tv.text = @"";
        tv.selectedRange = NSMakeRange(0, 0);
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification object:tv];
        if ([tv.delegate respondsToSelector:@selector(textViewDidChange:)]) {
            [tv.delegate textViewDidChange:tv];
        }
        [tv setNeedsLayout];
        WCGHookLog(@"clear: done");
    });
}

// 诊断已移除（v14 正式版）：不再弹提示、不写剪贴板、不定时扫描。
// WCGHookLog 保留为空操作，功能代码里的记日志调用不用动。
void WCGHookLog(NSString *msg) { (void)msg; }

UIViewController *WCGFindVC(UIViewController *vc, NSString *clsName) {
    if (!vc) return nil;
    if ([NSStringFromClass([vc class]) isEqualToString:clsName]) return vc;
    for (UIViewController *child in vc.childViewControllers) {
        UIViewController *f = WCGFindVC(child, clsName);
        if (f) return f;
    }
    if (vc.presentedViewController) {
        UIViewController *f = WCGFindVC(vc.presentedViewController, clsName);
        if (f) return f;
    }
    if ([vc isKindOfClass:[UINavigationController class]]) {
        for (UIViewController *c in ((UINavigationController *)vc).viewControllers) {
            UIViewController *f = WCGFindVC(c, clsName);
            if (f) return f;
        }
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        for (UIViewController *c in ((UITabBarController *)vc).viewControllers) {
            UIViewController *f = WCGFindVC(c, clsName);
            if (f) return f;
        }
    }
    return nil;
}

UITableView *WCGFindTableView(UIView *view) {
    if (!view) return nil;
    if ([view isKindOfClass:[UITableView class]]) return (UITableView *)view;
    for (UIView *sub in view.subviews) {
        UITableView *f = WCGFindTableView(sub);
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
NSString *WCGCurrentLongPressedText(void) {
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
        NSString *text = WCGTextFromWrap(WCGWrapFromObject(cell));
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
            NSString *hdrText = WCGTextFromCellView(cellView);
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

CMessageWrap *WCGWrapForCellView(UIView *cellView) {
    @try {
        if ([cellView respondsToSelector:@selector(getCurrentMessageWrap)]) {
            id w = [cellView performSelector:@selector(getCurrentMessageWrap)];
            if (w) return w;
        }
    } @catch (__unused NSException *e) {}
    @try {
        id vm = [(CommonMessageCellView *)cellView viewModel];
        id w = [vm valueForKey:@"messageWrap"];
        if (w) return w;
    } @catch (__unused NSException *e) {}
    return WCGWrapFromObject(cellView);
}

// ================= 0.1-4b：菜单弹簧动画（tag 84）/ 提示液态玻璃（tag 85） =================
static BOOL WCGMenuSpringRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyMenuSpring]; }
BOOL WCGMenuSpringEnabled(void) { WCG_PREF_CACHED(BOOL, WCGMenuSpringRead()); }
static BOOL WCGToastGlassRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyToastGlass]; }
BOOL WCGToastGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGToastGlassRead()); }
// 以 v 的 bounds 里的点 p 为中心缩放 s（不改 anchorPoint，frame 不跳）
static CGAffineTransform WCGScaleAbout(UIView *v, CGPoint p, CGFloat s) {
    CGFloat ox = p.x - CGRectGetMidX(v.bounds), oy = p.y - CGRectGetMidY(v.bounds);
    CGAffineTransform t = CGAffineTransformMakeTranslation(ox, oy);
    t = CGAffineTransformScale(t, s, s);
    return CGAffineTransformTranslate(t, -ox, -oy);
}
void WCGSpringShow(UIView *v, CGPoint anchor, UIView *fade) {
    if (!v) return;
    v.transform = WCGScaleAbout(v, anchor, 0.85);
    v.alpha = 0;
    if (fade && fade != v) fade.alpha = 0;
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        v.transform = CGAffineTransformIdentity;
        if (fade && fade != v) fade.alpha = 1;
    } completion:nil];
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{ v.alpha = 1; } completion:nil];
}
void WCGSpringHide(UIView *v, CGPoint anchor, UIView *fade, void (^done)(void)) {
    if (!v) { if (done) done(); return; }
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn animations:^{
        v.transform = WCGScaleAbout(v, anchor, 0.88);
        v.alpha = 0;
        if (fade && fade != v) fade.alpha = 0;
    } completion:^(__unused BOOL f) { if (done) done(); }];
}
// ---- 0.1-4d：从来源长出来 / 缩回来源（tag 84；iOS 26 / 文件 App 长按菜单式）----
// 变换 = 平移到来源中心 + 等比缩到来源大小（0.06–0.6 倍），以视图中心为锚（anchorPoint 0.5）。不加背景暗层 / 模糊。
static CGAffineTransform WCGGrowXform(CGRect frame, CGRect src) {
    CGFloat W = MAX(frame.size.width, 1), H = MAX(frame.size.height, 1);
    CGFloat s = MIN(src.size.width / W, src.size.height / H);
    s = MIN(MAX(s, 0.06), 0.6);
    CGAffineTransform t = CGAffineTransformMakeTranslation(CGRectGetMidX(src) - CGRectGetMidX(frame), CGRectGetMidY(src) - CGRectGetMidY(frame));
    return CGAffineTransformScale(t, s, s);
}
static CGRect WCGGrowModelFrame(UIView *v) {   // 不算 transform 的 frame（父视图坐标）
    CGSize z = v.bounds.size;
    CGPoint ap = v.layer.anchorPoint, c = v.center;
    return CGRectMake(c.x - z.width * ap.x, c.y - z.height * ap.y, z.width, z.height);
}
void WCGGrowShow(UIView *v, CGRect src) {
    if (!v) return;
    v.layer.anchorPoint = CGPointMake(0.5, 0.5);   // 先放回中心锚（调用方 frame 已定好）
    v.transform = CGAffineTransformIdentity;
    v.transform = WCGGrowXform(WCGGrowModelFrame(v), src);
    v.alpha = 0;
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        v.transform = CGAffineTransformIdentity;
    } completion:nil];
    [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{ v.alpha = 1; } completion:nil];
}
void WCGGrowHide(UIView *v, CGRect src, void (^done)(void)) {
    if (!v) { if (done) done(); return; }
    v.userInteractionEnabled = NO;
    CGAffineTransform to = WCGGrowXform(WCGGrowModelFrame(v), src);
    [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:1.0 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        v.transform = to;
    } completion:^(__unused BOOL f) { if (done) done(); }];
    [UIView animateWithDuration:0.2 delay:0.1 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn animations:^{ v.alpha = 0; } completion:nil];
}
// 0.1-4i 第 4 项：菜单打开 = 关的反过来：菜单玻璃先摆在来源按钮那块（同一位置、同圆角 = 短边一半，重叠），提交一帧后
//   弹簧（0.5 秒、阻尼 0.8）长到最终位置 / 圆角，内容在 40%（0.2 秒）后淡入。v = 要动的视图（frame），cornerV = 带圆角的玻璃（可 = v），
//   src / fin 都是 v 父视图坐标。不看 tag 84（一直这样开）；收起照旧。`menu morph open grow type= mode=`（每种一次）
void WCGMorphGrowOpen(UIView *v, UIView *cornerV, CGRect src, CGRect fin, CGFloat finR, NSArray<UIView *> *content, NSString *type, NSString *mode) {
    if (!v) return;
    UIView *cv = cornerV ?: v;
    NSArray *cs = [content copy] ?: @[];
    [UIView performWithoutAnimation:^{
        [v.layer removeAllAnimations];
        v.transform = CGAffineTransformIdentity;
        v.layer.anchorPoint = CGPointMake(0.5, 0.5);
        v.frame = src;
        cv.layer.cornerRadius = MIN(src.size.width, src.size.height) / 2.0;
        v.alpha = 1;
        for (UIView *x in cs) x.alpha = 0;
        [v layoutIfNeeded];
    }];
    __weak UIView *wv = v, *wc = cv;
    dispatch_async(dispatch_get_main_queue(), ^{   // 来源那一帧先提交（不然同一拍里设的起点被合并掉，看起来直接全尺寸出现）
        UIView *sv = wv, *sc = wc;
        if (!sv.superview) return;
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
            sv.frame = fin; sc.layer.cornerRadius = finR; [sv layoutIfNeeded];
        } completion:nil];
        [UIView animateWithDuration:0.22 delay:0.2 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
            for (UIView *x in cs) x.alpha = 1;
        } completion:nil];
    });
    WCGDiagOnChange([NSString stringWithFormat:@"menu morph open grow type=%@ mode=%@", type ?: @"-", mode ?: @"-"],
                    [NSString stringWithFormat:@"menu morph open grow type=%@ mode=%@ src=%@ fin=%@", type ?: @"-", mode ?: @"-", NSStringFromCGRect(src), NSStringFromCGRect(fin)]);
}
// CA 版（只加动画、模型值不动：给微信的视图用）。src = v 自己 bounds 坐标里的来源；弹簧阻尼比 0.8、周期 0.45 秒：
// stiffness = (2π/0.45)²，damping = 2·0.8·√stiffness（质量 1）
void WCGGrowLayerShow(UIView *v, CGRect src) {
    CALayer *l = v.layer;
    if (!l) return;
    CATransform3D model = l.transform;
    CATransform3D from = CATransform3DMakeAffineTransform(WCGGrowXform(v.bounds, src));
    CASpringAnimation *sp = [CASpringAnimation animationWithKeyPath:@"transform"];
    sp.mass = 1;
    sp.stiffness = pow(2 * M_PI / 0.5, 2);       // 0.1-4m-bounce：周期 0.5 秒、阻尼比 0.69（≈ 5% 过冲）；只在 tag 84 开时被调（消息菜单）
    sp.damping = 2 * 0.69 * sqrt(sp.stiffness);
    sp.initialVelocity = 0;
    sp.fromValue = [NSValue valueWithCATransform3D:CATransform3DConcat(from, model)];
    sp.toValue = [NSValue valueWithCATransform3D:model];
    sp.duration = sp.settlingDuration;
    [l addAnimation:sp forKey:@"wcg.spring"];
    CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
    op.fromValue = @0;
    op.toValue = @(l.opacity);
    op.duration = 0.12;
    op.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [l addAnimation:op forKey:@"wcg.spring.op"];
}
// ================= 0.1-4m-bounce：菜单弹簧 + 过冲（tag 84 开时 ⊕ / 标题 / 消息菜单用；关 = 调用方走 0.1-4m 原样）=================
// 开：frame 从来源长到最终位置。layer anchorPoint 放在「来源那一侧」（来源中心在最终框里的相对位置，夹 0–1）：
//   位置（= 锚点）弹簧 bounce 0 不过冲，大小弹簧 bounce 0.35 过冲（≈ 1.05 再回 1）→ 过冲以来源那边为锚往外鼓，靠来源的边不离开来源。
//   UIKit +animateWithSpringDuration:bounce:…（iOS 17+，运行时核对，api=sys）；没有 = usingSpringWithDamping（bounce 0.35 → 0.6，api=damp）。
//   内容 0.06 秒后 0.12 秒淡入。完了 anchorPoint 放回 0.5（frame 不变；中途开始收起 = 代数变了不放）。
// 关：先放大到 1.03（0.08 秒，锚同上）→ 弹簧 bounce 0、0.3 秒缩回来源 frame / 圆角，最后 0.1 秒淡掉（fades）；落回来源 = landed（来源按钮弹一下）。
// 来源弹一下：0.94 → 1（CA 弹簧，bounce 0.4、0.35 秒，只加动画）。`menu bounce type= open|close api=sys|damp|ca`（每种 type+phase 一次）
static NSMutableSet *gWCGBounceLogged = nil;
void WCGBounceLog(NSString *type, NSString *phase, NSString *api) {
    NSString *k = [NSString stringWithFormat:@"%@|%@", type ?: @"-", phase ?: @"-"];
    if (!gWCGBounceLogged) gWCGBounceLogged = [NSMutableSet set];
    if ([gWCGBounceLogged containsObject:k]) return;
    [gWCGBounceLogged addObject:k];
    WCGDiagLog([NSString stringWithFormat:@"menu bounce type=%@ %@ api=%@", type ?: @"-", phase ?: @"-", api ?: @"-"]);
}
NSString *WCGBounceSpring(NSTimeInterval dur, CGFloat bounce, NSTimeInterval delay, UIViewAnimationOptions o, void (^anims)(void), void (^done)(BOOL)) {
    static int avail = -1;
    SEL s = NSSelectorFromString(@"animateWithSpringDuration:bounce:initialSpringVelocity:delay:options:animations:completion:");
    if (avail < 0) avail = [UIView respondsToSelector:s] ? 1 : 0;
    if (avail == 1) {
        @try {
            ((void (*)(id, SEL, NSTimeInterval, CGFloat, CGFloat, NSTimeInterval, UIViewAnimationOptions, void (^)(void), void (^)(BOOL)))objc_msgSend)([UIView class], s, dur, bounce, 0.0, delay, o, anims, done);
            return @"sys";
        } @catch (__unused NSException *e) { avail = 0; }
    }
    CGFloat damp = MIN(1.0, MAX(0.3, 1.0 - bounce * 1.15));
    [UIView animateWithDuration:dur delay:delay usingSpringWithDamping:damp initialSpringVelocity:0 options:o animations:anims completion:done];
    return @"damp";
}
static char kWCGBounceGenKey;
static NSInteger WCGBounceGenBump(UIView *v) {
    NSInteger g = [objc_getAssociatedObject(v, &kWCGBounceGenKey) integerValue] + 1;
    objc_setAssociatedObject(v, &kWCGBounceGenKey, @(g), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return g;
}
static CGPoint WCGBounceAnchor(CGRect src, CGRect fin) {
    CGFloat ax = fin.size.width > 1 ? (CGRectGetMidX(src) - CGRectGetMinX(fin)) / fin.size.width : 0.5;
    CGFloat ay = fin.size.height > 1 ? (CGRectGetMidY(src) - CGRectGetMinY(fin)) / fin.size.height : 0.5;
    return CGPointMake(MIN(MAX(ax, 0), 1), MIN(MAX(ay, 0), 1));
}
static CGPoint WCGBouncePos(CGRect r, CGPoint ap) { return CGPointMake(r.origin.x + r.size.width * ap.x, r.origin.y + r.size.height * ap.y); }
static void WCGBouncePlace(UIView *v, CGPoint ap, CGRect r) {   // anchorPoint = ap，frame = r（transform 当 identity）
    v.layer.anchorPoint = ap;
    CGRect b = v.bounds; b.size = r.size; v.bounds = b;
    v.center = WCGBouncePos(r, ap);
}
static void WCGBounceAnchorReset(NSArray<UIView *> *vs, NSInteger gen) {   // 放回 0.5，frame 不变（代数变了 = 别的动画接管，不动）
    [UIView performWithoutAnimation:^{
        for (UIView *v in vs) {
            if ([objc_getAssociatedObject(v, &kWCGBounceGenKey) integerValue] != gen) continue;
            CGPoint ap = v.layer.anchorPoint;
            if (fabs(ap.x - 0.5) < 0.001 && fabs(ap.y - 0.5) < 0.001) continue;
            CGRect b = v.bounds;
            CGRect f = CGRectMake(v.center.x - b.size.width * ap.x, v.center.y - b.size.height * ap.y, b.size.width, b.size.height);
            WCGBouncePlace(v, CGPointMake(0.5, 0.5), f);
        }
    }];
}
void WCGMorphBounceOpen(NSArray<UIView *> *frameViews, NSArray<UIView *> *cornerViews, CGRect src, CGFloat srcR, CGRect fin, CGFloat finR, NSArray<UIView *> *content, NSString *type, void (^done)(BOOL ok)) {
    NSArray<UIView *> *fv = [frameViews copy] ?: @[], *crn = [cornerViews copy] ?: @[], *cs = [content copy] ?: @[];
    UIView *v = fv.firstObject;
    if (!v) { if (done) done(NO); return; }
    CGPoint ap = WCGBounceAnchor(src, fin);
    CGFloat r0 = srcR >= 0 ? srcR : MIN(src.size.width, src.size.height) / 2.0;
    NSMutableArray *gens = [NSMutableArray array];
    [UIView performWithoutAnimation:^{
        for (UIView *x in fv) {
            [x.layer removeAllAnimations];
            x.transform = CGAffineTransformIdentity;
            WCGBouncePlace(x, ap, src);
            x.alpha = 1;
            [gens addObject:@(WCGBounceGenBump(x))];
        }
        for (UIView *x in crn) x.layer.cornerRadius = r0;
        for (UIView *x in cs) x.alpha = 0;
        [v layoutIfNeeded];
    }];
    NSInteger gen = [gens.firstObject integerValue];
    void (^snapFin)(void) = ^{
        [UIView performWithoutAnimation:^{
            for (UIView *x in fv) WCGBouncePlace(x, CGPointMake(0.5, 0.5), fin);
            for (UIView *x in crn) x.layer.cornerRadius = finR;
            for (UIView *x in cs) x.alpha = 1;
        }];
    };
    dispatch_async(dispatch_get_main_queue(), ^{   // 来源那一帧先提交（不然同一拍里设的起点被合并掉）
        if (!v.superview || !v.window) { snapFin(); if (done) done(NO); return; }
        if ([objc_getAssociatedObject(v, &kWCGBounceGenKey) integerValue] != gen) return;   // 还没开始就被收起接管
        UIViewAnimationOptions o = UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState;
        NSString *api = WCGBounceSpring(0.5, 0, 0, o, ^{
            for (UIView *x in fv) x.center = WCGBouncePos(fin, ap);
            for (UIView *x in crn) x.layer.cornerRadius = finR;
        }, nil);
        WCGBounceSpring(0.5, 0.35, 0, o, ^{
            for (UIView *x in fv) { CGRect b = x.bounds; b.size = fin.size; x.bounds = b; }
            for (UIView *x in fv) [x layoutIfNeeded];
        }, ^(__unused BOOL f) {
            WCGBounceAnchorReset(fv, gen);
            if (done) done(YES);
        });
        [UIView animateWithDuration:0.12 delay:0.06 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
            for (UIView *x in cs) x.alpha = 1;
        } completion:nil];
        WCGBounceLog(type, @"open", api);
    });
}
void WCGMorphBounceClose(NSArray<UIView *> *frameViews, NSArray<UIView *> *cornerViews, CGRect to, CGFloat toR, NSArray<UIView *> *content, NSArray<UIView *> *fades, NSString *type, void (^landed)(void)) {
    NSArray<UIView *> *fv = [frameViews copy] ?: @[], *crn = [cornerViews copy] ?: @[], *cs = [content copy] ?: @[], *fd = [fades copy] ?: @[];
    UIView *v = fv.firstObject;
    if (!v) { if (landed) landed(); return; }
    CALayer *pl = v.layer.presentationLayer;
    CGRect cur = pl ? pl.frame : v.frame;
    if (CGRectIsEmpty(cur)) cur = v.frame;
    CGPoint ap = WCGBounceAnchor(to, cur);
    NSMutableArray *gens = [NSMutableArray array];
    NSMutableArray *rs = [NSMutableArray array];
    for (UIView *x in crn) { CALayer *p = x.layer.presentationLayer; [rs addObject:@(p ? p.cornerRadius : x.layer.cornerRadius)]; }
    [UIView performWithoutAnimation:^{
        for (UIView *x in fv) {
            [x.layer removeAllAnimations];
            x.transform = CGAffineTransformIdentity;
            WCGBouncePlace(x, ap, cur);
            [gens addObject:@(WCGBounceGenBump(x))];
        }
        for (NSUInteger i = 0; i < crn.count; i++) { [crn[i].layer removeAllAnimations]; crn[i].layer.cornerRadius = [rs[i] doubleValue]; }
        for (UIView *x in fv) [x layoutIfNeeded];
    }];
    NSInteger gen = [gens.firstObject integerValue];
    [UIView animateWithDuration:0.1 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn animations:^{ for (UIView *x in cs) x.alpha = 0; } completion:nil];
    CGSize big = CGSizeMake(cur.size.width * 1.03, cur.size.height * 1.03);
    [UIView animateWithDuration:0.08 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        for (UIView *x in fv) { CGRect b = x.bounds; b.size = big; x.bounds = b; }
        for (UIView *x in fv) [x layoutIfNeeded];
    } completion:^(__unused BOOL f0) {
        if ([objc_getAssociatedObject(v, &kWCGBounceGenKey) integerValue] != gen) { if (landed) landed(); return; }
        NSString *api = WCGBounceSpring(0.3, 0, 0, UIViewAnimationOptionBeginFromCurrentState, ^{
            for (UIView *x in fv) { CGRect b = x.bounds; b.size = to.size; x.bounds = b; x.center = WCGBouncePos(to, ap); }
            for (UIView *x in crn) x.layer.cornerRadius = toR;
            for (UIView *x in fv) [x layoutIfNeeded];
        }, ^(__unused BOOL f) {
            WCGBounceAnchorReset(fv, gen);
            if (landed) landed();
        });
        if (fd.count) [UIView animateWithDuration:0.1 delay:0.2 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn animations:^{ for (UIView *x in fd) x.alpha = 0; } completion:nil];
        WCGBounceLog(type, @"close", api);
    }];
}
// transform 版收起（快照用）：放大到 1.03（0.08 秒）→ 弹簧 bounce 0、0.3 秒缩回来源，最后 0.1 秒淡掉
void WCGGrowBounceHide(UIView *v, CGRect src, NSString *type, void (^done)(void)) {
    if (!v) { if (done) done(); return; }
    v.userInteractionEnabled = NO;
    CGAffineTransform to = WCGGrowXform(WCGGrowModelFrame(v), src);
    [UIView animateWithDuration:0.08 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{
        v.transform = CGAffineTransformMakeScale(1.03, 1.03);
    } completion:^(__unused BOOL f0) {
        NSString *api = WCGBounceSpring(0.3, 0, 0, UIViewAnimationOptionBeginFromCurrentState, ^{ v.transform = to; }, ^(__unused BOOL f) { if (done) done(); });
        [UIView animateWithDuration:0.1 delay:0.2 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn animations:^{ v.alpha = 0; } completion:nil];
        WCGBounceLog(type, @"close", api);
    }];
}
// 来源按钮弹一下：0.94 → 1（bounce 0.4、0.35 秒：stiffness = (2π/0.35)²，damping = 4π(1−0.4)/0.35；只加动画，模型值不动）
void WCGBounceSourcePop(NSArray<UIView *> *views) {
    for (UIView *v in views) {
        if (![v isKindOfClass:[UIView class]] || !v.window) continue;
        CALayer *l = v.layer;
        CATransform3D model = l.transform;
        CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:@"transform"];
        a.mass = 1;
        a.stiffness = pow(2 * M_PI / 0.35, 2);
        a.damping = 4 * M_PI * (1 - 0.4) / 0.35;
        a.initialVelocity = 0;
        a.fromValue = [NSValue valueWithCATransform3D:CATransform3DScale(model, 0.94, 0.94, 1)];
        a.toValue = [NSValue valueWithCATransform3D:model];
        a.duration = MIN(0.7, a.settlingDuration);
        [l addAnimation:a forKey:@"wcg.bpop"];
    }
}

// 提示液态玻璃：给 v 贴一层玻璃（tag 9512，最底下），v 自己的底色清掉，深色模糊子视图藏掉，字跟浅深色走
static void WCGToastGlassify(UIView *v, CGFloat radius) {
    if (!v || [v viewWithTag:kWCGTagToastGlass]) return;
    if ([v isKindOfClass:[UIVisualEffectView class]]) {   // 本身是模糊视图：不往里直接加子视图，换它的效果
        UIVisualEffectView *ev = (UIVisualEffectView *)v;
        if (ev.tag == 0) ev.tag = kWCGTagToastGlass;
        ev.effect = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        ev.contentView.backgroundColor = [UIColor clearColor];
        for (UIView *x in ev.contentView.subviews) if ([x isKindOfClass:[UILabel class]]) ((UILabel *)x).textColor = [UIColor labelColor];
        return;
    }
    UIVisualEffectView *g = WCGMakeGlassView(UIBlurEffectStyleSystemMaterial);
    g.tag = kWCGTagToastGlass;
    g.userInteractionEnabled = NO;
    g.frame = v.bounds;
    g.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    g.layer.cornerRadius = radius;
    g.layer.cornerCurve = kCACornerCurveContinuous;
    g.clipsToBounds = YES;
    for (UIView *s in v.subviews) if ([s isKindOfClass:[UIVisualEffectView class]] && s != g) s.alpha = 0;
    v.backgroundColor = [UIColor clearColor];
    [v insertSubview:g atIndex:0];
    NSMutableArray *q = [NSMutableArray arrayWithArray:v.subviews];
    NSUInteger i = 0;
    while (i < q.count && i < 40) {
        UIView *x = q[i++];
        if (x == g) continue;
        if ([x isKindOfClass:[UILabel class]]) { ((UILabel *)x).textColor = [UIColor labelColor]; continue; }
        if ([x isKindOfClass:[UIImageView class]]) { x.tintColor = [UIColor labelColor]; continue; }
        if (x.backgroundColor && x.subviews.count) x.backgroundColor = [UIColor clearColor];
        [q addObjectsFromArray:x.subviews];
    }
}
void WCGShowToast(NSString *text) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = nil;
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w.isKeyWindow) { win = w; break; }
        }
        if (!win) win = [UIApplication sharedApplication].windows.firstObject;
        if (!win) return;
        BOOL glass = WCGToastGlassEnabled();   // 0.1-4b：tag 85
        UILabel *l = [[UILabel alloc] init];
        l.text = text;
        l.font = [UIFont systemFontOfSize:glass ? 14 : 13 weight:glass ? UIFontWeightMedium : UIFontWeightRegular];
        l.textColor = glass ? [UIColor labelColor] : [UIColor colorWithWhite:0.62 alpha:1];
        l.backgroundColor = glass ? [UIColor clearColor] : [[UIColor blackColor] colorWithAlphaComponent:0.35];
        l.textAlignment = NSTextAlignmentCenter;
        l.layer.cornerRadius = 18;
        l.layer.masksToBounds = YES;
        CGSize sz = [l sizeThatFits:CGSizeMake(win.bounds.size.width - 80, 60)];
        CGFloat w = MIN(sz.width + 36, win.bounds.size.width - 40), h = glass ? 36 : 30;
        CGRect fr = CGRectMake((win.bounds.size.width - w) / 2.0, win.bounds.size.height - 190, w, h);
        UIView *host = l;
        if (glass) {
            UIView *box = [[UIView alloc] initWithFrame:fr];
            box.userInteractionEnabled = NO;
            l.frame = box.bounds;
            l.layer.masksToBounds = NO;
            [box addSubview:l];
            WCGToastGlassify(box, h / 2.0);
            host = box;
        } else l.frame = fr;
        host.alpha = 0;
        host.tag = kWCGTagOwnToast;
        [win addSubview:host];
        [UIView animateWithDuration:0.25 animations:^{ host.alpha = 1; } completion:^(__unused BOOL fin) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [UIView animateWithDuration:0.3 animations:^{ host.alpha = 0; } completion:^(__unused BOOL f2) { [host removeFromSuperview]; }];
            });
        }];
    });
}
// 微信自己的深色 toast（类名不知道，运行时认）：tag 85 开着时 UIView -didMoveToWindow 钩子（第一次开时装，之后只看开关）。
//   候选：进窗口、40–320 × 24–120、不是标签 / 图片 / 控件 / 我们的视图、不在 cell / 导航栏里；下一拍再看（字可能后设）：
//   水平居中（离窗口中线 ≤ 24pt）、里面有 1–16 字的 UILabel，且（底色深 alpha>0.25 亮度<0.45 / 有模糊子视图 / 类名或父类名含 Toast / HUD / Tips）。
//   一次性 `toast dump cls= sup= frame= text= bg= r=`；之后同一个类直接认（类名记在内存里），换玻璃：只换底，字 labelColor，行为全是微信的。
static NSMutableSet<NSString *> *gWCGToastClasses = nil;
static BOOL WCGToastNameHint(Class c) {
    NSString *n = NSStringFromClass(c);
    return [n rangeOfString:@"Toast" options:NSCaseInsensitiveSearch].location != NSNotFound || [n rangeOfString:@"HUD"].location != NSNotFound || [n rangeOfString:@"Tips"].location != NSNotFound;
}
static NSString *WCGToastLabelText(UIView *v, int depth) {
    for (UIView *x in v.subviews) {
        if (x.hidden) continue;
        if ([x isKindOfClass:[UILabel class]]) { NSString *t = ((UILabel *)x).text ?: ((UILabel *)x).attributedText.string; if (t.length >= 1 && t.length <= 16) return t; continue; }
        if (depth < 2) { NSString *t = WCGToastLabelText(x, depth + 1); if (t) return t; }
    }
    return nil;
}
static BOOL WCGToastDarkBg(UIView *v, NSString **bgOut) {
    for (UIView *x in [@[v] arrayByAddingObjectsFromArray:v.subviews]) {
        if ([x isKindOfClass:[UIVisualEffectView class]]) { if (bgOut) *bgOut = @"blur"; return YES; }
        UIColor *c = x.backgroundColor;
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if (c && [c getRed:&r green:&g blue:&b alpha:&a] && a > 0.25 && (0.299 * r + 0.587 * g + 0.114 * b) < 0.45 && x.bounds.size.width >= v.bounds.size.width * 0.6) {
            if (bgOut) *bgOut = [NSString stringWithFormat:@"%.2f/%.2f", 0.299 * r + 0.587 * g + 0.114 * b, a];
            return YES;
        }
    }
    return NO;
}
static BOOL WCGToastQuickReject(UIView *v);
// 0.1-4e 第 1 项：通用 UIKit 类（UIView / UIVisualEffectView…）不当「认得的 toast 类」记，每次都要过深底 / 类名判断；
//   之前微信 toast 是普通 UIView 时 "UIView" 被记住 → 之后任何居中、带短标签的 UIView 都被贴玻璃（设置面板顶栏那块胶囊就是这么来的）。
static BOOL WCGToastGenericClass(NSString *cn) { return [cn hasPrefix:@"UI"] || [cn hasPrefix:@"_UI"]; }
static void WCGToastConsider(UIView *v) {
    if (!WCGToastGlassEnabled() || !v.window || [v viewWithTag:kWCGTagToastGlass]) return;
    if (WCGToastQuickReject(v)) return;   // 0.1-4e：下一拍再核一次（尺寸 / 祖先可能变了）
    UIWindow *w = v.window;
    CGRect r = [v convertRect:v.bounds toView:nil];
    if (fabs(CGRectGetMidX(r) - CGRectGetMidX(w.bounds)) > 24) return;
    NSString *cls = NSStringFromClass(object_getClass(v));
    BOOL generic = WCGToastGenericClass(cls);
    BOOL known = !generic && [gWCGToastClasses containsObject:cls];
    NSString *text = WCGToastLabelText(v, 0);
    if (!text) return;
    NSString *bg = @"-";
    BOOL dark = WCGToastDarkBg(v, &bg);
    BOOL hint = WCGToastNameHint(object_getClass(v)) || (v.superview && WCGToastNameHint(object_getClass(v.superview)));
    BOOL isEV = [v isKindOfClass:[UIVisualEffectView class]];
    if (!known && (isEV ? !hint : (!dark && !hint))) {   // 不认：只记候选（每个类一次、最多 8 个类），给下一轮认类用
        static int candN = 0;
        if (candN < 8 && WCGDiagChanged([@"toast.cand." stringByAppendingString:cls], @"1")) { candN++; WCGDiagLog([NSString stringWithFormat:@"toast cand cls=%@ sup=%@ frame=%@ text=%@ bg=%@ ev=%d", cls, v.superview ? NSStringFromClass(object_getClass(v.superview)) : @"-", NSStringFromCGRect(r), text, bg, isEV]); }
        return;
    }
    static BOOL dumped = NO;
    if (!dumped) {
        dumped = YES;
        NSMutableString *sub = [NSMutableString string];
        for (UIView *x in v.subviews) [sub appendFormat:@"%@%@", sub.length ? @"," : @"", NSStringFromClass(object_getClass(x))];
        WCGDiagLog([NSString stringWithFormat:@"toast dump cls=%@ sup=%@ win=%@ frame=%@ text=%@ bg=%@ r=%.1f hint=%d subs=%@", cls, v.superview ? NSStringFromClass(object_getClass(v.superview)) : @"-", NSStringFromClass(object_getClass(w)), NSStringFromCGRect(r), text, bg, v.layer.cornerRadius, hint, sub]);
    }
    if (!gWCGToastClasses) gWCGToastClasses = [NSMutableSet set];
    if (!generic) [gWCGToastClasses addObject:cls];
    CGFloat rad = v.layer.cornerRadius > 1 ? v.layer.cornerRadius : v.bounds.size.height / 2.0;
    for (UIView *x in v.subviews) if (x.layer.cornerRadius > 1 && x.bounds.size.width >= v.bounds.size.width * 0.6) { rad = x.layer.cornerRadius; x.backgroundColor = [UIColor clearColor]; }
    WCGToastGlassify(v, MIN(rad, v.bounds.size.height / 2.0));
    WCGDiagOnChange([NSString stringWithFormat:@"toast glass applied cls=%@", cls], nil);
}
static BOOL WCGToastQuickReject(UIView *v) {
    CGSize z = v.bounds.size;
    if (z.width < 40 || z.width > 320 || z.height < 24 || z.height > 120) return YES;
    if ([v isKindOfClass:[UILabel class]] || [v isKindOfClass:[UIImageView class]] || [v isKindOfClass:[UIControl class]] || [v isKindOfClass:[UIWindow class]] ||
        [v isKindOfClass:[UIScrollView class]]) return YES;
    if (![v isKindOfClass:[UIVisualEffectView class]] && (v.subviews.count == 0 || v.subviews.count > 6)) return YES;   // 模糊视图的子视图在 contentView 里，不按个数判断
    int k = 0;
    for (UIView *x = v; x && k < 10; x = x.superview, k++) {
        if (x.tag >= 9400 && x.tag <= 9999) return YES;   // 我们的视图
        if ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UICollectionViewCell class]] || [x isKindOfClass:[UINavigationBar class]]) return YES;
    }
    // 0.1-4e 第 1 项：插件自己的页面 / 视图（类名 WCG 开头，或属于 WCG 开头的视图控制器：设置悬浮面板首页 / 子页 / 加号菜单项目…）一律不碰
    k = 0;
    for (UIView *x = v; x && k < 40; x = x.superview, k++) {
        NSString *cn = NSStringFromClass(object_getClass(x));
        UIResponder *nr = x.nextResponder;
        NSString *vn = [nr isKindOfClass:[UIViewController class]] ? NSStringFromClass(object_getClass(nr)) : nil;
        if ([cn hasPrefix:@"WCG"] || [vn hasPrefix:@"WCG"]) {
            WCGDiagOnChange([NSString stringWithFormat:@"toast skip own vc=%@", vn ?: cn], nil);
            return YES;
        }
    }
    return NO;
}
static IMP gWCGToastOrigDMW = NULL;
static void WCGToastDMW(UIView *self, SEL _cmd) {
    if (gWCGToastOrigDMW) ((void (*)(id, SEL))gWCGToastOrigDMW)(self, _cmd);
    if (!WCGToastGlassEnabled() || !self.window) return;
    @try {
        if (WCGToastQuickReject(self)) return;
        __weak UIView *wv = self;
        dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGToastConsider(wv); } @catch (__unused NSException *e) {} });
    } @catch (__unused NSException *e) {}
}
void WCGToastGlassRefresh(void) {
    static BOOL done = NO;
    if (done || !WCGToastGlassEnabled()) return;
    done = YES;
    NSString *how = nil;
    gWCGToastOrigDMW = WCGHookOwnOrAdd([UIView class], @selector(didMoveToWindow), (IMP)WCGToastDMW, &how);
    WCGDiagLog([NSString stringWithFormat:@"toast hook how=%@ ok=%d", how ?: @"-", gWCGToastOrigDMW != NULL]);
}

// ================= 0.1-2c 第 6 项：玻璃按钮按下动画 =================
// 按下：目标 0.12 秒缩到 0.9 + 玻璃里一层白（alpha 0.18）；抬起 / 取消 / 拖出：弹簧回 1（阻尼比 ≈ 0.6，约 0.25 秒）、白层淡掉。
// 0.1-2d 第 5 项：设备上有的按钮只有图标在缩（0.1-2c 用 layer.sublayerTransform，液态玻璃的渲染不跟着祖先的 sublayerTransform 走，
// 只有标题胶囊看着对）。现在缩的是整个玻璃容器图层自己的 transform（玻璃 + 图标一起），而且只加动画（fillMode forwards、不移除），
// 模型值 transform 一直不动 → frame / 布局代码照常、点按区不变；抬起时弹簧动画从当前显示值回到模型值后自动移除。
// 白层：目标本身或它直接子视图里的玻璃 contentView 里（tag 9487）；没有玻璃的目标（胶囊里的表情、tab 项）在它自己最底下加一块圆角白层。
// 触发：UIControl 用 addTarget（TouchDown / DragEnter / UpInside / UpOutside / Cancel / DragExit）；别的视图加一个 0 秒长按手势
// （cancelsTouchesInView NO、不延迟、和别的手势同时识别），都不吞触摸。目标是弱引用，每次调用都可以换（玻璃重建了也跟得上）。
static char kWCGPressTargetsKey, kWCGPressInstalledKey;
@interface WCGPressAnim : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@end
static char kWCGPressDownKey, kWCGPressGRKey, kWCGPressScaleKey, kWCGPressNoHLKey;
static void WCGPressSet(UIView *trigger, BOOL down);
// 0.1-2e 第 1 项：按下后抬起事件可能没来（按钮被微信换图 / 挪走 / 手势被别的手势抢走），缩放动画 fillMode forwards 不移除 → 卡在 0.9。
// 按下后每 0.3 秒看一次：控件不在跟踪也不高亮、我们的手势不在 Began/Changed、或已不在窗口上 → 当抬起处理（最多 10 秒）。
static void WCGPressWatch(UIView *trigger, int left) {
    __weak UIView *wt = trigger;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *t = wt;
        if (!t || ![objc_getAssociatedObject(t, &kWCGPressDownKey) boolValue]) return;
        BOOL live = t.window != nil;
        if (live && [t isKindOfClass:[UIControl class]]) live = ((UIControl *)t).isTracking || ((UIControl *)t).isHighlighted;
        else if (live) { UIGestureRecognizer *g = objc_getAssociatedObject(t, &kWCGPressGRKey); live = g && (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged); }
        if (!live || left <= 0) { @try { WCGPressSet(t, NO); } @catch (__unused NSException *e) {} return; }
        WCGPressWatch(t, left - 1);
    });
}
static void WCGPressSet(UIView *trigger, BOOL down) {
    BOOL wasDown = [objc_getAssociatedObject(trigger, &kWCGPressDownKey) boolValue];
    objc_setAssociatedObject(trigger, &kWCGPressDownKey, @(down), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (down && !wasDown) WCGPressWatch(trigger, 33);
    NSPointerArray *pa = objc_getAssociatedObject(trigger, &kWCGPressTargetsKey);
    static int logN = 0;   // 0.1-2d：哪些按钮真的触发了（前 8 次按下）
    if (down && logN < 8) {
        logN++;
        NSMutableArray *ts = [NSMutableArray array];
        for (UIView *t in pa.allObjects) [ts addObject:[NSString stringWithFormat:@"%@%@", NSStringFromClass([t class]), NSStringFromCGRect(t.frame)]];
        WCGDiagLog([NSString stringWithFormat:@"press anim down trigger=%@ targets=%@", NSStringFromClass([trigger class]), [ts componentsJoinedByString:@","]]);
    }
    for (UIView *t in pa.allObjects) {
        if (![t isKindOfClass:[UIView class]]) continue;
        CALayer *l = t.layer;
        CATransform3D model = l.transform;
        NSNumber *scN = objc_getAssociatedObject(trigger, &kWCGPressScaleKey);   // 0.1-4e：可按按钮设（⊕ / 标题胶囊 0.92），没设 = 0.9
        CGFloat sc = scN ? scN.doubleValue : 0.9;
        CATransform3D to = down ? CATransform3DScale(model, sc, sc, 1) : model;
        CATransform3D from = l.presentationLayer ? l.presentationLayer.transform : model;
        if (!down && !t.window) { [l removeAnimationForKey:@"wcgPress"]; continue; }   // 0.1-2e：不在窗口上直接拿掉
        if (down) {
            CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform"];
            a.fromValue = [NSValue valueWithCATransform3D:from]; a.toValue = [NSValue valueWithCATransform3D:to];
            a.duration = 0.12; a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            a.fillMode = kCAFillModeForwards; a.removedOnCompletion = NO;
            [l addAnimation:a forKey:@"wcgPress"];
        } else {
            CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:@"transform"];
            a.fromValue = [NSValue valueWithCATransform3D:from]; a.toValue = [NSValue valueWithCATransform3D:to];
            a.mass = 1; a.stiffness = 600; a.damping = 0.6 * 2 * sqrt(600.0);   // 阻尼比 0.6
            a.duration = MIN(0.5, MAX(0.25, a.settlingDuration));
            [l addAnimation:a forKey:@"wcgPress"];
        }
        // 提亮：玻璃（目标本身或它的直接子视图里的 UIVisualEffectView）contentView 里一层白；没有玻璃就目标自己最底下一块圆角白层
        UIVisualEffectView *gv = [t isKindOfClass:[UIVisualEffectView class]] ? (UIVisualEffectView *)t : nil;
        if (!gv) for (UIView *s in t.subviews) if ([s isKindOfClass:[UIVisualEffectView class]] && !s.hidden) { gv = (UIVisualEffectView *)s; break; }
        NSNumber *nhl = objc_getAssociatedObject(t, &kWCGPressNoHLKey);
        if (nhl && (!gv || nhl.intValue == 2)) continue;   // 0.1-4f：玻璃挪进容器的按钮自己不加白层（玻璃那个目标加）；0.1-4j：2 = 玻璃也不加（右胶囊）
        UIView *host = gv ? gv.contentView : t;
        CGRect hf = gv ? host.bounds : CGRectInset(t.bounds, -4, -4);
        UIView *hl = [host viewWithTag:kWCGTagPressHL];
        if (hl && hl.superview != host) hl = nil;
        if (!hl && down) {
            hl = [[UIView alloc] initWithFrame:hf];
            hl.tag = kWCGTagPressHL; hl.userInteractionEnabled = NO; hl.alpha = 0;
            hl.backgroundColor = [UIColor whiteColor];
            if (gv) { hl.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [host addSubview:hl]; }
            else { hl.layer.cornerCurve = kCACornerCurveContinuous; [host insertSubview:hl atIndex:0]; }
        }
        if (!hl) continue;
        hl.frame = hf;
        if (!gv) hl.layer.cornerRadius = MIN(hf.size.width, hf.size.height) / 2.0;
        [UIView animateWithDuration:down ? 0.12 : 0.25 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ hl.alpha = down ? 0.18 : 0; } completion:nil];
    }
}
@implementation WCGPressAnim
+ (instancetype)shared { static WCGPressAnim *p; static dispatch_once_t o; dispatch_once(&o, ^{ p = [WCGPressAnim new]; }); return p; }
- (void)down:(UIControl *)c { @try { WCGPressSet(c, YES); } @catch (__unused NSException *e) {} }
- (void)up:(UIControl *)c { @try { WCGPressSet(c, NO); } @catch (__unused NSException *e) {} }
- (void)gr:(UILongPressGestureRecognizer *)g {
    UIGestureRecognizerState st = g.state;
    if (st == UIGestureRecognizerStateBegan) { @try { WCGPressSet(g.view, YES); } @catch (__unused NSException *e) {} }
    else if (st == UIGestureRecognizerStateEnded || st == UIGestureRecognizerStateCancelled || st == UIGestureRecognizerStateFailed) { @try { WCGPressSet(g.view, NO); } @catch (__unused NSException *e) {} }
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
@end
void WCGPressAnimSetScale(UIView *trigger, CGFloat scale) {
    if (trigger) objc_setAssociatedObject(trigger, &kWCGPressScaleKey, @(scale), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
BOOL WCGPressAnimInstalled(UIView *trigger) { return trigger && objc_getAssociatedObject(trigger, &kWCGPressInstalledKey) != nil; }
// 0.1-4e 第 3 项：来源「按一下」：缩到 scale（0.09 秒）再弹簧回来（只加动画，模型值不动）
void WCGPressPulse(UIView *v, CGFloat scale) {
    CALayer *l = v.layer;
    if (!l || !v.window) return;
    CATransform3D model = l.transform;
    CATransform3D to = CATransform3DScale(model, scale, scale, 1);
    CABasicAnimation *dn = [CABasicAnimation animationWithKeyPath:@"transform"];
    dn.fromValue = [NSValue valueWithCATransform3D:model]; dn.toValue = [NSValue valueWithCATransform3D:to];
    dn.duration = 0.09; dn.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    dn.fillMode = kCAFillModeForwards; dn.removedOnCompletion = NO;
    CASpringAnimation *up = [CASpringAnimation animationWithKeyPath:@"transform"];
    up.fromValue = [NSValue valueWithCATransform3D:to]; up.toValue = [NSValue valueWithCATransform3D:model];
    up.mass = 1; up.stiffness = 500; up.damping = 0.62 * 2 * sqrt(500.0);
    up.beginTime = 0.09; up.duration = MIN(0.55, up.settlingDuration);
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[dn, up];
    g.duration = up.beginTime + up.duration;
    [l addAnimation:g forKey:@"wcg.pulse"];
}
void WCGPressAnimNoHighlight(UIView *t) { if (t && ![objc_getAssociatedObject(t, &kWCGPressNoHLKey) isEqual:@2]) objc_setAssociatedObject(t, &kWCGPressNoHLKey, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
void WCGPressAnimNoHighlightAll(UIView *t) { if (t) objc_setAssociatedObject(t, &kWCGPressNoHLKey, @2, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }   // 0.1-4j 第 2 项：连玻璃也不加白层
// ================= 0.1-4g 第 7 项：系统可交互玻璃（iOS 26 UIGlassEffect.interactive，公开 API；运行时核对 setInteractive:）=================
// 触摸要落到玻璃里面它才会「果冻」：把按钮挪进玻璃的 contentView（WCGGlassAdopt）。为了不改任何人的坐标，contentView.bounds.origin 设成
// 「玻璃左上角在按钮原父视图里的坐标」→ contentView 的坐标系 = 原父视图坐标系：按钮 frame 数值不变、屏幕位置不变，微信 / 我们照旧按原父视图坐标设 frame。
// 玻璃挪了就 WCGGlassAlign 再对一次。按钮原父视图弱引用记在按钮上；玻璃 / 容器被拿掉（willMoveToSuperview:nil）或 WCGGlassRelease 时放回原父视图（最上面）。
static char kWCGAdoptSupKey, kWCGGlassNameKey;
static int gWCGGlassInterN = 0, gWCGGlassAdoptN = 0;
static NSHashTable *gWCGInterGlasses = nil;   // 0.1-4h：要可交互的玻璃（弱）：进窗口 / 聊天页出现 / 弹页收页时重新给效果
static NSHashTable *gWCGMorphHeld = nil;      // 0.1-4j 第 3 项：菜单 morph 期间暂时不可交互的来源玻璃（弱）：这时不重给可交互效果 / 不重置
static BOOL WCGGlassHeld(UIVisualEffectView *g) { return g && [gWCGMorphHeld containsObject:g]; }
static void WCGGlassInterLogSoon(void) {
    static BOOL sched = NO;
    if (sched) return;
    sched = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGDiagLog([NSString stringWithFormat:@"glass interactive n=%d reparent=%d", gWCGGlassInterN, gWCGGlassAdoptN]); });
}
BOOL WCGGlassInteractiveAvailable(void) {
    static int avail = -1;
    if (avail < 0) { UIVisualEffect *e = WCGLiquidGlassEffect(); avail = e && [e respondsToSelector:NSSelectorFromString(@"setInteractive:")] ? 1 : 0; }
    return avail == 1;
}
static UIVisualEffect *WCGGlassEffectInter(BOOL on) {
    UIVisualEffect *e = WCGLiquidGlassEffect();
    if (!e) return nil;
    @try { ((void (*)(id, SEL, BOOL))objc_msgSend)(e, NSSelectorFromString(@"setInteractive:"), on); } @catch (__unused NSException *x) { return nil; }
    return e;
}
static BOOL WCGGlassIsInter(UIVisualEffectView *g) {
    Class gc = NSClassFromString(@"UIGlassEffect");
    if (!gc || ![g.effect isKindOfClass:gc]) return NO;
    SEL gi = NSSelectorFromString(@"isInteractive");
    return [g.effect respondsToSelector:gi] && ((BOOL (*)(id, SEL))objc_msgSend)(g.effect, gi);
}
NSString *WCGGlassName(UIView *g) { NSString *n = g ? objc_getAssociatedObject(g, &kWCGGlassNameKey) : nil; return n ?: @"-"; }
void WCGGlassSetName(UIView *g, NSString *name) { if (g && name && ![WCGGlassName(g) isEqualToString:name]) objc_setAssociatedObject(g, &kWCGGlassNameKey, name, OBJC_ASSOCIATION_COPY_NONATOMIC); }
static CFTimeInterval gWCGGlassResetAt = 0;
static void WCGGlassLostLog(UIVisualEffectView *g, NSString *why) {
    if ([why isEqualToString:@"effect"] && CACurrentMediaTime() - gWCGGlassResetAt < 0.3) return;   // 我们自己在重置
    static int n = 0;
    static CFTimeInterval last = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (n < 12 || now - last > 5) { n++; last = now; WCGDiagLog([NSString stringWithFormat:@"glass interactive lost who=%@ why=%@ win=%d", WCGGlassName(g), why, g.window != nil]); }
}
BOOL WCGGlassMakeInteractive(UIVisualEffectView *g) {
    if (!g || !WCGGlassInteractiveAvailable()) return NO;
    if (WCGGlassHeld(g)) return YES;   // 0.1-4j 第 3 项：morph 中，morph 完再换回
    Class gc = NSClassFromString(@"UIGlassEffect");
    if (!gc || ![g.effect isKindOfClass:gc]) {
        if (![gWCGInterGlasses containsObject:g]) return NO;   // 从没是过玻璃效果：不动
        WCGGlassLostLog(g, @"effect");   // 0.1-4h：被换成了别的效果（主题 / 重用）
    }
    if (!WCGGlassIsInter(g)) {
        if ([gWCGInterGlasses containsObject:g] && g.effect && [g.effect isKindOfClass:gc]) WCGGlassLostLog(g, @"effect");
        UIVisualEffect *e = WCGGlassEffectInter(YES);
        if (!e) return NO;
        g.effect = e;
        gWCGGlassInterN++;
        WCGGlassInterLogSoon();
    }
    if (!gWCGInterGlasses) gWCGInterGlasses = [NSHashTable weakObjectsHashTable];
    [gWCGInterGlasses addObject:g];
    if (!g.userInteractionEnabled) g.userInteractionEnabled = YES;
    return YES;
}
// 0.1-4h 第 2 项：重新给可交互效果（effect = nil 再给新的 interactive）。进窗口时 / 推页动画中给的效果在设备上不果冻（回前台才好），过渡完再给一次
void WCGGlassReassert(UIVisualEffectView *g, NSString *who) {
    if (!g || !g.window || ![gWCGInterGlasses containsObject:g] || WCGGlassHeld(g)) return;   // 0.1-4j：morph 中不动
    UIVisualEffect *e = WCGGlassEffectInter(YES);
    if (!e) return;
    g.effect = nil;
    g.effect = e;
    if (!g.userInteractionEnabled) g.userInteractionEnabled = YES;
    WCGDiagOnChange([NSString stringWithFormat:@"glass interactive reassert who=%@ g=%@", who, WCGGlassName(g)], nil);
}
int WCGGlassReassertAll(UIWindow *w, NSString *who) {
    int n = 0;
    for (UIVisualEffectView *g in gWCGInterGlasses.allObjects) {
        if (!g.window || (w && g.window != w)) continue;
        WCGGlassReassert(g, who); n++;
    }
    return n;
}
// 0.1-4i 第 8 项：只重置「刚被按过的那一块」：探针手势记下最后按下的可交互玻璃 + 时间；present / dismiss / push 在按下后 1 秒内才算是它弹的，
//   只重置它（别的玻璃一概不动）；右胶囊（rightcap）不重置，换一块新玻璃（ChatGlass `WCGChatRightCapRenew`）。超过 1 秒 / 没按过 = 什么都不做。
static __weak UIVisualEffectView *gWCGLastTapGlass = nil;
static CFTimeInterval gWCGLastTapAt = 0;
void WCGGlassNoteTap(UIVisualEffectView *g) { if (!g) return; gWCGLastTapGlass = g; gWCGLastTapAt = CACurrentMediaTime(); }
static void WCGGlassResetOne(UIVisualEffectView *g, NSString *who) {
    if (!g.window || ![gWCGInterGlasses containsObject:g] || WCGGlassHeld(g)) return;   // 0.1-4j：morph 中的来源不重置
    UIVisualEffect *e = WCGGlassEffectInter(NO);
    if (!e) return;
    gWCGGlassResetAt = CACurrentMediaTime();
    g.effect = e;
    __weak UIVisualEffectView *wg = g;
    dispatch_async(dispatch_get_main_queue(), ^{ UIVisualEffectView *s = wg; if (s && [gWCGInterGlasses containsObject:s] && !WCGGlassHeld(s)) { UIVisualEffect *e2 = WCGGlassEffectInter(YES); if (e2) s.effect = e2; } });
    static int ln = 0;
    if (ln < 20) { ln++; WCGDiagLog([NSString stringWithFormat:@"glass reset who=%@ g=%@ n=1", who, WCGGlassName(g)]); }
}
void WCGGlassResetSoon(NSString *who) {
    UIVisualEffectView *g = gWCGLastTapGlass;
    if (!g || CACurrentMediaTime() - gWCGLastTapAt > 1.0) return;
    gWCGLastTapGlass = nil;   // 一次按下只认一次
    NSString *w = [who copy];
    if (![gWCGInterGlasses containsObject:g] || WCGGlassHeld(g)) return;   // 0.1-4j：右胶囊是静态玻璃（不在表里）；morph 中的来源不动
    __weak UIVisualEffectView *wg = g;
    dispatch_async(dispatch_get_main_queue(), ^{ WCGGlassResetOne(wg, w); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGGlassResetOne(wg, [w stringByAppendingString:@"+0.45"]); });
}
// 0.1-4j 第 2 项：静态玻璃（不可交互、不接触摸、不在可交互表里；挪进去过的按钮放回原父视图）。右胶囊用
void WCGGlassMakeStatic(UIVisualEffectView *g, UIView *ctl) {
    if (!g) return;
    if (ctl && ctl.superview == g.contentView && WCGGlassAdoptedSup(ctl)) WCGGlassRelease(ctl);
    [gWCGInterGlasses removeObject:g];
    [gWCGMorphHeld removeObject:g];
    if (WCGGlassIsInter(g)) { UIVisualEffect *e = WCGGlassEffectInter(NO); if (e) g.effect = e; }
    if (g.userInteractionEnabled) g.userInteractionEnabled = NO;
    if (gWCGLastTapGlass == g) gWCGLastTapGlass = nil;
}
// 0.1-4j 第 3 项：菜单开 / 关那一刻来源玻璃（可交互、可能正被按着 = 系统抬起 / 放大）先结束按下：效果换成同样的玻璃但不可交互（仍在 UIGlassContainerEffect 容器里），
//   morph 完（after 秒）再换回可交互。期间 MakeInteractive / Reassert / 重置都跳过它；也不算「刚按过的那块」（不走 0.1-4i 重置）。
//   返回 1 = 原来是可交互（按下被结束），0 = 本来就不可交互 / 没有。`menu morph src= pressed_end= inCtr= mode=`（每种一次）
static char kWCGMorphHoldSeqKey;
int WCGGlassMorphHold(UIView *gv, NSString *src, NSString *mode, CFTimeInterval after) {
    UIVisualEffectView *g = [gv isKindOfClass:[UIVisualEffectView class]] ? (UIVisualEffectView *)gv : nil;
    int ended = 0;
    Class gcc = NSClassFromString(@"UIGlassContainerEffect");
    BOOL inCtr = gcc && [g.superview.superview isKindOfClass:[UIVisualEffectView class]] && [((UIVisualEffectView *)g.superview.superview).effect isKindOfClass:gcc];
    if (g && [gWCGInterGlasses containsObject:g] && WCGGlassInteractiveAvailable()) {
        if (!gWCGMorphHeld) gWCGMorphHeld = [NSHashTable weakObjectsHashTable];
        if (WCGGlassIsInter(g)) { UIVisualEffect *e = WCGGlassEffectInter(NO); if (e) { gWCGGlassResetAt = CACurrentMediaTime(); g.effect = e; ended = 1; } }
        else if (WCGGlassHeld(g)) ended = 1;
        [gWCGMorphHeld addObject:g];
        if (gWCGLastTapGlass == g) gWCGLastTapGlass = nil;
        NSInteger seq = [objc_getAssociatedObject(g, &kWCGMorphHoldSeqKey) integerValue] + 1;
        objc_setAssociatedObject(g, &kWCGMorphHoldSeqKey, @(seq), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIVisualEffectView *wg = g;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(0.1, after) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIVisualEffectView *s = wg;
            if (!s || [objc_getAssociatedObject(s, &kWCGMorphHoldSeqKey) integerValue] != seq) return;   // 又 hold 了一次：等后面那次
            [gWCGMorphHeld removeObject:s];
            if ([gWCGInterGlasses containsObject:s] && !WCGGlassIsInter(s)) { UIVisualEffect *e2 = WCGGlassEffectInter(YES); if (e2) { gWCGGlassResetAt = CACurrentMediaTime(); s.effect = e2; } }
        });
    }
    WCGDiagOnChange([NSString stringWithFormat:@"menu morph src=%@ mode=%@", src ?: @"-", mode ?: @"-"],
                    [NSString stringWithFormat:@"menu morph src=%@ pressed_end=%d inCtr=%d mode=%@", src ?: @"-", ended, inCtr, mode ?: @"-"]);
    return ended;
}
// 0.1-4j 第 4 项：常驻容器融合距离：想要 14；容器里看得见的玻璃平时两两最小间隙 ≤ 14 时（不然一直粘在一起）用 max(0, 最小间隙 − 1)。
//   融合中（菜单开着）不改。值变了才换容器效果（新的 UIGlassContainerEffect + spacing）。一次性 `glass ctr spacing nav= bottom= menu= minGap=`
static char kWCGCtrSpacingKey;
static CGFloat gWCGSpNav = -1, gWCGSpBottom = -1, gWCGGapNav = -1, gWCGGapBottom = -1;
static void WCGCtrSpacingLog(void) {
    static BOOL done = NO, sched = NO;
    if (done) return;
    void (^emit)(void) = ^{
        if (done) return;
        done = YES;
        CGFloat menu = gWCGSpNav >= 0 && gWCGSpBottom >= 0 ? MIN(gWCGSpNav, gWCGSpBottom) : MAX(gWCGSpNav, gWCGSpBottom);
        WCGDiagLog([NSString stringWithFormat:@"glass ctr spacing nav=%.0f bottom=%.0f menu=%.0f(same ctr: title=nav plus=bottom) minGap=nav:%.1f,bottom:%.1f want=%.0f",
            gWCGSpNav, gWCGSpBottom, menu, gWCGGapNav, gWCGGapBottom, kWCGBarGlassSpacingWant]);
    };
    if (gWCGSpNav >= 0 && gWCGSpBottom >= 0) { emit(); return; }
    if (sched) return;
    sched = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), emit);
}
void WCGGlassCtrTuneSpacing(UIView *ctrV, NSString *who) {
    UIVisualEffectView *ctr = [ctrV isKindOfClass:[UIVisualEffectView class]] ? (UIVisualEffectView *)ctrV : nil;
    if (!ctr || !ctr.window || WCGFusionActive(ctr)) return;
    Class cc = NSClassFromString(@"UIGlassContainerEffect");
    if (!cc || ![ctr.effect isKindOfClass:cc]) return;
    NSMutableArray *rs = [NSMutableArray array];
    for (UIView *g in ctr.contentView.subviews) {
        if (![g isKindOfClass:[UIVisualEffectView class]] || g.hidden || g.alpha < 0.01 || g.bounds.size.width < 4 || g.tag == 1) continue;
        CGSize z = g.bounds.size;
        [rs addObject:[NSValue valueWithCGRect:CGRectMake(g.center.x - z.width / 2.0, g.center.y - z.height / 2.0, z.width, z.height)]];   // 不算按下缩放
    }
    if (rs.count < 2) return;
    CGFloat minGap = CGFLOAT_MAX;
    for (NSUInteger i = 0; i < rs.count; i++) for (NSUInteger j = i + 1; j < rs.count; j++) {
        CGRect a = [rs[i] CGRectValue], b = [rs[j] CGRectValue];
        CGFloat dx = MAX(0, MAX(a.origin.x, b.origin.x) - MIN(CGRectGetMaxX(a), CGRectGetMaxX(b)));
        CGFloat dy = MAX(0, MAX(a.origin.y, b.origin.y) - MIN(CGRectGetMaxY(a), CGRectGetMaxY(b)));
        minGap = MIN(minGap, sqrt(dx * dx + dy * dy));
    }
    CGFloat want = minGap > kWCGBarGlassSpacingWant ? kWCGBarGlassSpacingWant : MAX(0, floor(minGap) - 1);
    BOOL nav = [who isEqualToString:@"nav"];
    if (nav) { gWCGSpNav = want; gWCGGapNav = minGap; } else { gWCGSpBottom = want; gWCGGapBottom = minGap; }
    NSNumber *cur = objc_getAssociatedObject(ctr, &kWCGCtrSpacingKey);
    if (cur && fabs(cur.doubleValue - want) < 0.5) { WCGCtrSpacingLog(); return; }
    id eff = nil;
    @try { eff = [[cc alloc] init]; } @catch (__unused NSException *e) { eff = nil; }
    SEL ss = NSSelectorFromString(@"setSpacing:");
    if (![eff isKindOfClass:[UIVisualEffect class]] || ![eff respondsToSelector:ss]) return;
    @try { ((void (*)(id, SEL, CGFloat))objc_msgSend)(eff, ss, want); } @catch (__unused NSException *e) { return; }
    ctr.effect = eff;
    objc_setAssociatedObject(ctr, &kWCGCtrSpacingKey, @(want), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (cur) WCGDiagOnChange([NSString stringWithFormat:@"glass ctr spacing change who=%@ to=%.0f", who, want], [NSString stringWithFormat:@"glass ctr spacing change who=%@ from=%.0f to=%.0f minGap=%.1f", who, cur.doubleValue, want, minGap]);
    WCGCtrSpacingLog();
}
// 0.1-4j 第 2 项：按下不变灰 / 不出白圈的 UIButton（isa 换成它，不加 ivar）：高亮状态永远不传给 UIButton 自己（系统按钮的按下压暗 / 背景高亮都不出），跟踪 / TouchUpInside 照旧
@interface WCGNoHLButton : UIButton
@end
@implementation WCGNoHLButton
- (void)setHighlighted:(BOOL)h { [super setHighlighted:NO]; }
@end
void WCGButtonNoHighlight(UIButton *b) {
    if (![b isKindOfClass:[UIButton class]]) return;
    if (object_getClass(b) == [UIButton class]) object_setClass(b, [WCGNoHLButton class]);
    UIImage *n = [b imageForState:UIControlStateNormal];
    if (n && [b imageForState:UIControlStateHighlighted] != n) [b setImage:n forState:UIControlStateHighlighted];
    UIImage *bn = [b backgroundImageForState:UIControlStateNormal];
    if ([b backgroundImageForState:UIControlStateHighlighted] != bn) [b setBackgroundImage:bn forState:UIControlStateHighlighted];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if (b.adjustsImageWhenHighlighted) b.adjustsImageWhenHighlighted = NO;
#pragma clang diagnostic pop
}
UIView *WCGGlassAdoptedSup(UIView *ctl) { WCGWeakBox *b = ctl ? objc_getAssociatedObject(ctl, &kWCGAdoptSupKey) : nil; return b.view; }
void WCGGlassAlign(UIVisualEffectView *g, UIView *origSup) {
    UIView *host = g.superview, *cv = g.contentView;
    if (!host || !origSup || !cv || !g.window || origSup.window != g.window) return;
    CGSize z = g.bounds.size;
    CGPoint tl = CGPointMake(g.center.x - z.width / 2.0, g.center.y - z.height / 2.0);   // 不算按下缩放的 transform
    CGPoint o = [host convertPoint:tl toView:origSup];
    CGRect b = cv.bounds;
    if (fabs(b.origin.x - o.x) > 0.1 || fabs(b.origin.y - o.y) > 0.1) { b.origin = o; cv.bounds = b; }
}
BOOL WCGGlassAdopt(UIVisualEffectView *g, UIView *ctl) {
    if (!g || !ctl) return NO;
    UIView *cv = g.contentView;
    if (ctl.superview == cv) { WCGGlassAlign(g, WCGGlassAdoptedSup(ctl)); return YES; }
    UIView *sup = ctl.superview;
    if (WCGGlassAdoptedSup(ctl)) WCGGlassLostLog(g, @"parent");   // 0.1-4h：挪进去过、现在不在玻璃里（微信 addSubview 回去 / 别人挪走）
    // 0.1-4h 第 2 项：推页过渡中两边窗口不一样 → 不挪（以前这里静默失败，要等回前台才再来），过渡完 viewDidAppear / 进窗口会再来
    if (!sup || !g.superview || !g.window || sup.window != g.window || [g isDescendantOfView:ctl]) {
        WCGDiagOnChange([NSString stringWithFormat:@"glass adopt wait who=%@ why=%@", WCGGlassName(g), !sup ? @"nosup" : !g.window ? @"nowin" : sup.window != g.window ? @"win" : @"other"], nil);
        return NO;
    }
    WCGWeakBox *bx = [WCGWeakBox new]; bx.view = sup;
    objc_setAssociatedObject(ctl, &kWCGAdoptSupKey, bx, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGGlassAlign(g, sup);
    [cv addSubview:ctl];   // frame 数值不变（两个坐标系一样）
    gWCGGlassAdoptN++;
    WCGGlassInterLogSoon();
    return YES;
}
void WCGGlassRelease(UIView *ctl) {
    UIView *sup = WCGGlassAdoptedSup(ctl);
    objc_setAssociatedObject(ctl, &kWCGAdoptSupKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!sup || !ctl.superview || ctl.superview == sup) return;
    UIView *cur = ctl.superview;
    CGPoint c = [cur convertPoint:ctl.center toView:sup];
    [sup addSubview:ctl];
    ctl.center = c;
}
static void WCGGlassReleaseIn(UIView *root) {   // root 里面（玻璃 contentView 一层 / 容器里玻璃的 contentView 两层）挪进来的按钮放回去
    if (!root) return;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[root, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 200) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in [x.subviews copy]) {
            if (objc_getAssociatedObject(c, &kWCGAdoptSupKey)) { WCGGlassRelease(c); continue; }
            if (d < 4) [q addObject:@[c, @(d + 1)]];
        }
    }
}
// 0.1-4f：容器视图：点到容器自己 / contentView = 穿透（只有里面能交互的子视图接触摸），这样常驻容器不会吞输入栏 / 导航栏空白处的触摸
@interface WCGGlassCtrView : UIVisualEffectView
@end
@implementation WCGGlassCtrView
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *h = [super hitTest:p withEvent:e];
    return (h == self || h == self.contentView) ? nil : h;
}
- (void)willMoveToSuperview:(UIView *)ns {   // 0.1-4g：容器被拿掉前，挪进玻璃的按钮放回原父视图
    if (!ns) { @try { WCGGlassReleaseIn(self.contentView); } @catch (__unused NSException *e) {} }
    [super willMoveToSuperview:ns];
}
@end
// 0.1-4g：装了按钮的玻璃（isa 换成它）被拿掉前同样放回；0.1-4h：进窗口后（下一拍）重新给可交互效果
@interface WCGAdoptGlassView : UIVisualEffectView
@end
@implementation WCGAdoptGlassView
- (void)willMoveToSuperview:(UIView *)ns {
    if (!ns) { @try { WCGGlassReleaseIn(self.contentView); } @catch (__unused NSException *e) {} }
    [super willMoveToSuperview:ns];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || ![gWCGInterGlasses containsObject:self]) return;
    __weak UIVisualEffectView *ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGGlassReassert(ws, @"window"); } @catch (__unused NSException *e) {} });
}
@end
void WCGGlassMarkAdopter(UIVisualEffectView *g) {
    if (g && object_getClass(g) == [UIVisualEffectView class]) object_setClass(g, [WCGAdoptGlassView class]);
}
// 0.1-4h 第 1 项：每颗玻璃按钮一次性 `glass btn name= inter= adopted= path= hit=`：第一次按下时触摸真正落到的视图（探针手势：只看 touchesBegan，马上失败，不吞触摸）
@interface WCGHitProbe : UIGestureRecognizer <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIVisualEffectView *glass;
@property (nonatomic, weak) UIView *ctl;
@end
static NSMutableSet *gWCGHitLogged = nil;
@implementation WCGHitProbe
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    @try {
        UITouch *t = touches.anyObject;
        UIVisualEffectView *g = self.glass;
        UIView *c = self.ctl;
        if (g) WCGGlassNoteTap(g);   // 0.1-4i 第 8 项
        NSString *name = WCGGlassName(g ?: c);
        if (!gWCGHitLogged) gWCGHitLogged = [NSMutableSet set];
        if (![gWCGHitLogged containsObject:name] && gWCGHitLogged.count < 16) {
            [gWCGHitLogged addObject:name];
            UIView *hv = t.view;
            NSString *rel = !hv ? @"-" : (hv == c ? @"ctl" : (c && [hv isDescendantOfView:c]) ? @"inCtl" : (g && hv == g) ? @"glass" : (g && [hv isDescendantOfView:g]) ? @"inGlass" : @"other");
            BOOL adopted = g && c && c.superview == g.contentView;
            NSString *path = !g ? @"-" : ([g.superview.superview isKindOfClass:[UIVisualEffectView class]] ? @"ctr" : @"solo");
            WCGDiagLog([NSString stringWithFormat:@"glass btn name=%@ inter=%d adopted=%d path=%@ hit=%@(%@) uie=%d", name, g ? WCGGlassIsInter(g) : 0, adopted, path, hv ? NSStringFromClass(object_getClass(hv)) : @"-", rel, g.userInteractionEnabled]);
        }
    } @catch (__unused NSException *e) {}
    self.state = UIGestureRecognizerStateFailed;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
@end
static char kWCGHitProbeKey;
void WCGGlassBtnRegister(UIVisualEffectView *g, UIView *ctl, NSString *name) {
    if (!name) return;
    if (g) WCGGlassSetName(g, name);
    if (ctl) WCGGlassSetName(ctl, name);
    // 0.1-4i 第 8 项：探针一直挂着（记最后按下的玻璃）；一次性日志仍只记一次
    for (UIView *v in @[ctl ?: [NSNull null], g ?: [NSNull null]]) {
        if (![v isKindOfClass:[UIView class]]) continue;
        WCGHitProbe *old = objc_getAssociatedObject(v, &kWCGHitProbeKey);
        if (old) { if (g && old.glass != g) old.glass = g; if (ctl && old.ctl != ctl) old.ctl = ctl; continue; }   // 0.1-4i：换了新玻璃（右胶囊 renew）跟着换
        WCGHitProbe *p = [[WCGHitProbe alloc] initWithTarget:nil action:NULL];
        p.glass = g; p.ctl = ctl;
        p.cancelsTouchesInView = NO; p.delaysTouchesBegan = NO; p.delaysTouchesEnded = NO;
        p.delegate = p;
        [v addGestureRecognizer:p];
        objc_setAssociatedObject(v, &kWCGHitProbeKey, p, OBJC_ASSOCIATION_ASSIGN);
    }
}
// 0.1-4e 第 3 项：iOS 26 UIGlassContainerEffect（公开 API，运行时核对类 / init / spacing）：里面的玻璃靠近时融合、离开时分离；没有 = nil
UIVisualEffectView *WCGMakeGlassContainer(CGFloat spacing) {
    Class c = NSClassFromString(@"UIGlassContainerEffect");
    if (!c || !WCGLiquidGlassEffect()) return nil;
    id eff = nil;
    @try { eff = [[c alloc] init]; } @catch (__unused NSException *e) { eff = nil; }
    if (![eff isKindOfClass:[UIVisualEffect class]]) return nil;
    SEL ss = NSSelectorFromString(@"setSpacing:");
    if ([eff respondsToSelector:ss]) { @try { ((void (*)(id, SEL, CGFloat))objc_msgSend)(eff, ss, spacing); } @catch (__unused NSException *e) {} }
    UIVisualEffectView *v = [[WCGGlassCtrView alloc] initWithEffect:eff];
    v.backgroundColor = [UIColor clearColor];
    return v;
}
// ================= 0.1-4f 第 1 项：菜单玻璃和来源真玻璃在同一个常驻容器里融合 =================
// 打开：容器 contentView → … → root（不含）这一串上 clipsToBounds 关掉（记着，关时换回；有 layer.mask / maskView = 失败，什么都不改）；
//   容器 frame 扩到包住菜单（里面的玻璃按差值平移，看起来不动；容器标记「融合中」，常驻布局这时不再把它设回父视图 bounds）；
//   root 里排在来源那一支上面、和菜单相交的兄弟视图淡掉（不然盖在菜单上；我们自己的菜单层 / 截图 / 弹窗 / 渐变模糊不动）。
// 关：全部按原样换回（只做一次）。
@implementation WCGFusion
@end
static char kWCGFusionKey;
static NSHashTable *gWCGFusionFaded = nil;   // 融合时我们淡掉的视图（别处找视图时把它们当看得见）
BOOL WCGFusionFaded(UIView *v) { return v && [gWCGFusionFaded containsObject:v]; }
BOOL WCGFusionActive(UIView *ctr) { WCGFusion *f = ctr ? objc_getAssociatedObject(ctr, &kWCGFusionKey) : nil; return f && !f.closed; }
static void WCGFusionShift(UIVisualEffectView *ctr, CGFloat dx, CGFloat dy) {
    if (fabs(dx) < 0.01 && fabs(dy) < 0.01) return;
    for (UIView *g in ctr.contentView.subviews) { CGPoint c = g.center; g.center = CGPointMake(c.x + dx, c.y + dy); }
}
WCGFusion *WCGFusionOpen(UIView *content, UIView *root, CGRect menuInRoot, NSString **why) {
    UIView *cv = content.superview;
    UIVisualEffectView *ctr = [cv isKindOfClass:[UIVisualEffectView class]] ? (UIVisualEffectView *)cv : nil;
    if (!ctr || ctr.contentView != content) { if (why) *why = @"noctr"; return nil; }
    if (!root || ![ctr isDescendantOfView:root] || !ctr.window) { if (why) *why = @"chain"; return nil; }
    if (WCGFusionActive(ctr)) { if (why) *why = @"busy"; return nil; }
    for (UIView *v = content; v && v != root; v = v.superview) {
        if (v.layer.mask || v.maskView) { if (why) *why = [NSString stringWithFormat:@"mask:%@", NSStringFromClass(object_getClass(v))]; return nil; }
        if (!CATransform3DIsIdentity(v.layer.transform) && v == ctr) { if (why) *why = @"ctrxform"; return nil; }
    }
    WCGFusion *f = [WCGFusion new];
    f.ctr = ctr;
    f.clips = [NSHashTable weakObjectsHashTable];
    f.fades = [NSMapTable weakToStrongObjectsMapTable];
    for (UIView *v = content; v && v != root; v = v.superview) if (v.clipsToBounds) { v.clipsToBounds = NO; [f.clips addObject:v]; }
    f.clipFixed = f.clips.count;
    UIView *P = ctr.superview;
    CGRect m = [root convertRect:menuInRoot toView:P];
    CGRect old = ctr.frame;
    CGRect want = CGRectIntegral(CGRectUnion(old, CGRectInset(m, -24, -24)));
    f.frame0 = old;
    if (!CGRectEqualToRect(want, old)) {
        ctr.frame = want;
        WCGFusionShift(ctr, old.origin.x - want.origin.x, old.origin.y - want.origin.y);
        f.grew = YES;
    }
    // 这一串每一层里排在它上面、和菜单相交的兄弟视图（例：输入栏里伸出去的微信截图建议、聊天页上的胶囊按钮）
    for (UIView *v = ctr; v.superview && v != root; v = v.superview) {
        UIView *par = v.superview;
        NSArray *subs = [par.subviews copy];
        NSUInteger idx = [subs indexOfObject:v];
        if (idx == NSNotFound) continue;
        for (NSUInteger i = idx + 1; i < subs.count; i++) {
            UIView *s = subs[i];
            NSInteger t = s.tag;
            if (s.hidden || s.alpha < 0.01 || t == kWCGTagPlusMenu || t == kWCGTagTitleMenu || t == kWCGTagPlusCover || t == kWCGTagTitleCover || t == kWCGTagTitleAlert || t == kWCGTagOwnToast || t == kWCGTagEdgeBlur) continue;
            if ([s isKindOfClass:[UIScrollView class]]) continue;
            CGRect r = [par convertRect:s.frame toView:root];
            if (!CGRectIntersectsRect(r, menuInRoot)) continue;
            [f.fades setObject:@(s.alpha) forKey:s];
        }
        if (par == root) break;
    }
    if (f.fades.count) {
        NSArray *ks = [[f.fades keyEnumerator] allObjects];
        if (!gWCGFusionFaded) gWCGFusionFaded = [NSHashTable weakObjectsHashTable];
        for (UIView *x in ks) [gWCGFusionFaded addObject:x];
        [UIView animateWithDuration:0.15 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ for (UIView *s in ks) s.alpha = 0; } completion:nil];
    }
    objc_setAssociatedObject(ctr, &kWCGFusionKey, f, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return f;
}
void WCGFusionClose(WCGFusion *f) {
    if (!f || f.closed) return;
    f.closed = YES;
    UIVisualEffectView *ctr = f.ctr;
    if (ctr && f.grew) {
        CGRect cur = ctr.frame;
        CGRect back = f.frame0;
        if (ctr.superview && CGPointEqualToPoint(back.origin, CGPointZero)) back.size = ctr.superview.bounds.size;   // 常驻容器平时 = 父视图 bounds（开着时父视图变了大小也对）
        ctr.frame = back;
        WCGFusionShift(ctr, cur.origin.x - back.origin.x, cur.origin.y - back.origin.y);
    }
    for (UIView *v in f.clips.allObjects) v.clipsToBounds = YES;
    NSArray *ks = [[f.fades keyEnumerator] allObjects];
    NSMutableArray *as = [NSMutableArray array];
    for (UIView *s in ks) { [as addObject:[f.fades objectForKey:s] ?: @1]; [gWCGFusionFaded removeObject:s]; }
    if (ks.count) [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        for (NSUInteger i = 0; i < ks.count; i++) { UIView *s = ks[i]; if (s.alpha < 0.01) s.alpha = [as[i] doubleValue]; }
    } completion:nil];
    if (ctr) objc_setAssociatedObject(ctr, &kWCGFusionKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
void WCGPressAnimAttach(UIView *trigger, NSArray<UIView *> *targets) {
    if (!trigger) return;
    NSPointerArray *pa = [NSPointerArray weakObjectsPointerArray];
    for (UIView *t in targets) [pa addPointer:(__bridge void *)t];
    objc_setAssociatedObject(trigger, &kWCGPressTargetsKey, pa, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (objc_getAssociatedObject(trigger, &kWCGPressInstalledKey)) return;
    objc_setAssociatedObject(trigger, &kWCGPressInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGPressAnim *p = [WCGPressAnim shared];
    if ([trigger isKindOfClass:[UIControl class]]) {
        UIControl *c = (UIControl *)trigger;
        [c addTarget:p action:@selector(down:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
        [c addTarget:p action:@selector(up:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    } else {
        UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:p action:@selector(gr:)];
        g.minimumPressDuration = 0; g.allowableMovement = 10000;
        g.cancelsTouchesInView = NO; g.delaysTouchesBegan = NO; g.delaysTouchesEnded = NO;
        g.delegate = p;
        [trigger addGestureRecognizer:g];
        objc_setAssociatedObject(trigger, &kWCGPressGRKey, g, OBJC_ASSOCIATION_ASSIGN);   // 0.1-2e：看门狗用（手势挂在 trigger 上，跟它同生命周期）
    }
}

// ================= 0.1-2d：单个视图「钉住」（isa 换成动态子类，只影响这一个对象）=================
// 微信在布局之外（键盘弹起、切语音、滚动、tab 切换）会直接 setFrame / setCenter / setHidden 把我们排好的视图挪回去。
// 钉住：对象的 isa 换成 WCGPin_<原类>（KVO 同款做法；-class 仍返回原类），覆盖 setFrame: / setCenter: / setHidden: / setAlpha: / setBackgroundColor:：
//   • 位置钉：mask 里的分量（X / Y / W / H / 中心 X / 中心 Y）换成我们要的值，其余照微信给的；
//   • 隐身钉：hidden 永远 YES、alpha 0、底色透明，微信想要的值记着（解钉时换回它最后想要的）；
//   • hidden 变了回调（切语音 / 键盘时重排输入栏用）。
// 已经被 KVO 换过 isa 的对象不钉（返回 NO，调用方退回每次布局重排）。解钉后策略清空，isa 还是我们的子类时换回原类。
@interface WCGPinPolicy : NSObject
@property (nonatomic) NSUInteger mask;
@property (nonatomic) CGRect rect;
@property (nonatomic) BOOL invisible, wHidden;
@property (nonatomic) BOOL clearBg;   // 0.1-2f：只锁底色透明（+ 按钮的背景图 nil），不藏
@property (nonatomic) CGFloat wAlpha;
@property (nonatomic, strong) UIColor *wBg;
@property (nonatomic, strong) NSMutableDictionary *wBgImgs;   // 0.1-2f：状态 → 微信想要的背景图（NSNull = nil）
@property (nonatomic, copy) void (^onHidden)(UIView *v);
@end
@implementation WCGPinPolicy
@end
static char kWCGPinKey;
static Class WCGPinSuperOf(id self) {
    for (Class c = object_getClass(self); c; c = class_getSuperclass(c)) if (strncmp(class_getName(c), "WCGPin_", 7) == 0) return class_getSuperclass(c);
    return class_getSuperclass(object_getClass(self));
}
static CGRect WCGPinAdjust(WCGPinPolicy *p, CGRect f) {
    NSUInteger m = p.mask;
    CGRect r = p.rect;
    if (m & kWCGPinW) f.size.width = r.size.width;
    if (m & kWCGPinH) f.size.height = r.size.height;
    if (m & kWCGPinX) f.origin.x = r.origin.x;
    if (m & kWCGPinY) f.origin.y = r.origin.y;
    if (m & kWCGPinCX) f.origin.x = CGRectGetMidX(r) - f.size.width / 2.0;
    if (m & kWCGPinCY) f.origin.y = CGRectGetMidY(r) - f.size.height / 2.0;
    return f;
}
static Class WCGPinClassGet(UIView *self, SEL _cmd) { return WCGPinSuperOf(self); }
static void WCGPinSetFrame(UIView *self, SEL _cmd, CGRect f) {
    WCGPinPolicy *p = objc_getAssociatedObject(self, &kWCGPinKey);
    if (p.mask) f = WCGPinAdjust(p, f);
    ((void (*)(id, SEL, CGRect))class_getMethodImplementation(WCGPinSuperOf(self), _cmd))(self, _cmd, f);
}
static void WCGPinSetCenter(UIView *self, SEL _cmd, CGPoint c) {
    WCGPinPolicy *p = objc_getAssociatedObject(self, &kWCGPinKey);
    CGSize z = self.bounds.size;
    if (p.mask) {
        CGRect f = WCGPinAdjust(p, CGRectMake(c.x - z.width / 2.0, c.y - z.height / 2.0, z.width, z.height));
        c = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
        if (fabs(f.size.width - z.width) > 0.01 || fabs(f.size.height - z.height) > 0.01) { CGRect b = self.bounds; b.size = f.size; self.bounds = b; }
    }
    ((void (*)(id, SEL, CGPoint))class_getMethodImplementation(WCGPinSuperOf(self), _cmd))(self, _cmd, c);
}
static void WCGPinSetHidden(UIView *self, SEL _cmd, BOOL h) {
    WCGPinPolicy *p = objc_getAssociatedObject(self, &kWCGPinKey);
    BOOL was = self.hidden;
    if (p.invisible) { p.wHidden = h; h = YES; }
    ((void (*)(id, SEL, BOOL))class_getMethodImplementation(WCGPinSuperOf(self), _cmd))(self, _cmd, h);
    // 0.1-2e 第 1 项：回调改成同步（以前 dispatch_async → 晚一拍才排，切语音时先闪一下白底 / 原位置）；调用方自己防重入
    if (p.onHidden && was != h) { void (^cb)(UIView *) = p.onHidden; @try { cb(self); } @catch (__unused NSException *e) {} }
}
static void WCGPinSetAlpha(UIView *self, SEL _cmd, CGFloat a) {
    WCGPinPolicy *p = objc_getAssociatedObject(self, &kWCGPinKey);
    if (p.invisible) { p.wAlpha = a; a = 0; }
    ((void (*)(id, SEL, CGFloat))class_getMethodImplementation(WCGPinSuperOf(self), _cmd))(self, _cmd, a);
}
static void WCGPinSetBg(UIView *self, SEL _cmd, UIColor *c) {
    WCGPinPolicy *p = objc_getAssociatedObject(self, &kWCGPinKey);
    if (p.invisible || p.clearBg) { p.wBg = c; c = [UIColor clearColor]; }
    ((void (*)(id, SEL, UIColor *))class_getMethodImplementation(WCGPinSuperOf(self), _cmd))(self, _cmd, c);
}
// 0.1-2f 第 2 项：按钮背景图锁（底色锁开着时微信再设背景图 → 记下、实际设 nil）
static void WCGPinSetBgImg(UIButton *self, SEL _cmd, UIImage *img, UIControlState st) {
    WCGPinPolicy *p = objc_getAssociatedObject(self, &kWCGPinKey);
    if (p.clearBg) { if (!p.wBgImgs) p.wBgImgs = [NSMutableDictionary dictionary]; p.wBgImgs[@(st)] = img ?: (id)[NSNull null]; img = nil; }
    ((void (*)(id, SEL, UIImage *, UIControlState))class_getMethodImplementation(WCGPinSuperOf(self), _cmd))(self, _cmd, img, st);
}
static Class WCGPinSubclassFor(Class orig) {
    NSString *name = [@"WCGPin_" stringByAppendingString:NSStringFromClass(orig)];
    Class sc = NSClassFromString(name);
    if (sc) return class_getSuperclass(sc) == orig ? sc : Nil;
    sc = objc_allocateClassPair(orig, name.UTF8String, 0);
    if (!sc) return Nil;
    struct { SEL s; IMP i; } ms[] = {
        {@selector(class), (IMP)WCGPinClassGet}, {@selector(setFrame:), (IMP)WCGPinSetFrame}, {@selector(setCenter:), (IMP)WCGPinSetCenter},
        {@selector(setHidden:), (IMP)WCGPinSetHidden}, {@selector(setAlpha:), (IMP)WCGPinSetAlpha}, {@selector(setBackgroundColor:), (IMP)WCGPinSetBg},
    };
    for (size_t i = 0; i < sizeof(ms) / sizeof(ms[0]); i++) {
        Method m = class_getInstanceMethod(orig, ms[i].s);
        if (!m) { objc_disposeClassPair(sc); return Nil; }
        class_addMethod(sc, ms[i].s, ms[i].i, method_getTypeEncoding(m));
    }
    if ([orig isSubclassOfClass:[UIButton class]]) {   // 0.1-2f：按钮多一个背景图锁
        Method m = class_getInstanceMethod(orig, @selector(setBackgroundImage:forState:));
        if (m) class_addMethod(sc, @selector(setBackgroundImage:forState:), (IMP)WCGPinSetBgImg, method_getTypeEncoding(m));
    }
    objc_registerClassPair(sc);
    return sc;
}
// 有就返回策略（create = YES 时没有就换 isa 并新建；换不了返回 nil）
static WCGPinPolicy *WCGPinPolicyOf(UIView *v, BOOL create) {
    if (!v) return nil;
    WCGPinPolicy *p = objc_getAssociatedObject(v, &kWCGPinKey);
    if (p || !create) return p;
    Class cur = object_getClass(v);
    const char *cn = class_getName(cur);
    if (strncmp(cn, "WCGPin_", 7) != 0) {
        if (strncmp(cn, "NSKVONotifying_", 15) == 0 || cur != [v class]) return nil;   // 已经被 KVO / 别人换过 isa：不钉
        Class sc = WCGPinSubclassFor(cur);
        if (!sc) return nil;
        object_setClass(v, sc);
    }
    p = [WCGPinPolicy new];
    objc_setAssociatedObject(v, &kWCGPinKey, p, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return p;
}
static void WCGPinMaybeDrop(UIView *v, WCGPinPolicy *p) {
    if (p.mask || p.invisible || p.clearBg || p.onHidden) return;
    objc_setAssociatedObject(v, &kWCGPinKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    Class cur = object_getClass(v);
    if (strncmp(class_getName(cur), "WCGPin_", 7) == 0) object_setClass(v, class_getSuperclass(cur));
}
BOOL WCGPinFrame(UIView *v, NSUInteger mask, CGRect r) {
    WCGPinPolicy *p = WCGPinPolicyOf(v, mask != 0);
    if (!p) return NO;
    p.mask = mask; p.rect = r;
    if (!mask) WCGPinMaybeDrop(v, p);
    else { CGRect f = v.frame, nf = WCGPinAdjust(p, f); if (!CGRectEqualToRect(f, nf)) v.frame = nf; }
    return YES;
}
BOOL WCGPinInvisible(UIView *v, BOOL on) {
    WCGPinPolicy *p = WCGPinPolicyOf(v, on);
    if (!p) return !on;
    if (on && !p.invisible) {
        p.wHidden = v.hidden; p.wAlpha = v.alpha; p.wBg = v.backgroundColor;
        p.invisible = YES;
        v.hidden = YES; v.alpha = 0; v.backgroundColor = [UIColor clearColor];   // 经过覆盖的方法，记下的是上面那组原值
        v.layer.hidden = YES;
    } else if (!on && p.invisible) {
        p.invisible = NO;
        v.backgroundColor = p.wBg; v.alpha = p.wAlpha; v.hidden = p.wHidden;
        WCGPinMaybeDrop(v, p);
    }
    return YES;
}
// 0.1-2f 第 2 项：底色锁（不藏、不动 alpha）：底色永远透明；按钮另外锁普通 / 高亮 / 选中 / 禁用的背景图为 nil。
// 微信想要的值记着，解锁时换回它最后想要的。返回 NO = 钉不了（KVO 过），调用方自己清
BOOL WCGPinClearBg(UIView *v, BOOL on) {
    WCGPinPolicy *p = WCGPinPolicyOf(v, on);
    if (!p) return !on;
    if (on && !p.clearBg) {
        if (!p.invisible) p.wBg = v.backgroundColor;
        p.clearBg = YES;
        v.backgroundColor = [UIColor clearColor];
        if ([v isKindOfClass:[UIButton class]]) {
            UIButton *b = (UIButton *)v;
            for (NSNumber *st in @[@(UIControlStateNormal), @(UIControlStateHighlighted), @(UIControlStateSelected), @(UIControlStateDisabled)]) {
                UIImage *im = [b backgroundImageForState:st.unsignedIntegerValue];
                if (!im) continue;
                [b setBackgroundImage:im forState:st.unsignedIntegerValue];   // 经过覆盖的方法：记下、实际设 nil
            }
        }
    } else if (!on && p.clearBg) {
        p.clearBg = NO;
        if (!p.invisible) v.backgroundColor = p.wBg;
        if ([v isKindOfClass:[UIButton class]]) for (NSNumber *st in p.wBgImgs) { id im = p.wBgImgs[st]; [(UIButton *)v setBackgroundImage:[im isKindOfClass:[UIImage class]] ? im : nil forState:st.unsignedIntegerValue]; }
        p.wBgImgs = nil;
        WCGPinMaybeDrop(v, p);
    }
    return YES;
}
BOOL WCGPinIsClearBg(UIView *v) { WCGPinPolicy *p = v ? objc_getAssociatedObject(v, &kWCGPinKey) : nil; return p.clearBg; }
BOOL WCGPinIsInvisible(UIView *v) { WCGPinPolicy *p = v ? objc_getAssociatedObject(v, &kWCGPinKey) : nil; return p.invisible; }
// 0.1-2k：微信想不想让它看得见（钉成看不见时读微信最后想要的 hidden / alpha）
BOOL WCGPinWantsVisible(UIView *v) { WCGPinPolicy *p = v ? objc_getAssociatedObject(v, &kWCGPinKey) : nil; if (p.invisible) return !p.wHidden && p.wAlpha >= 0.01; return v && !v.hidden && v.alpha >= 0.01; }
BOOL WCGPinOnHidden(UIView *v, void (^cb)(UIView *v)) {
    WCGPinPolicy *p = WCGPinPolicyOf(v, cb != nil);
    if (!p) return cb == nil;
    p.onHidden = cb;
    if (!cb) WCGPinMaybeDrop(v, p);
    return YES;
}

// ================= 0.1-2n：共用小工具（原来各文件各有一份，行为一字不差） =================
// 类查找缓存：只缓存找到的（找不到下次再找），结果和每次 NSClassFromString 一样。
Class WCGClsBaseMsgVC(void) {
    static Class c = nil;
    if (!c) c = NSClassFromString(@"BaseMsgContentViewController");
    return c;
}
Class WCGClsInputTool(void) {
    static Class c = nil;
    if (!c) c = NSClassFromString(@"MMInputToolView");
    return c;
}
// 响应链上第一个 BaseMsgContentViewController（原 WCGEmojiChatOf / WCGPillChatVC / WCGSortChatVCForView / QuoteLocate、MsgActions 里的循环）
UIViewController *WCGChatVCOfView(UIResponder *v) {
    Class cc = WCGClsBaseMsgVC();
    if (!cc) return nil;
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:cc]) return (UIViewController *)r;
    return nil;
}
// 响应链上第一个 UIViewController（从 v 自己开始；v 是视图时和从 nextResponder 开始一样）
UIViewController *WCGOwnerVCOf(UIResponder *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:[UIViewController class]]) return (UIViewController *)r;
    return nil;
}
// 往上（含自己）第一个 MMInputToolView（原 WCGPlusToolOf / WCGEmojiToolOf）
UIView *WCGInputToolOfView(UIView *v) {
    Class tc = WCGClsInputTool();
    if (!tc) return nil;
    for (UIView *x = v; x; x = x.superview) if ([x isKindOfClass:tc]) return x;
    return nil;
}
// 往上（不含自己）第一个 UITableView（原 WCGBubbleTableOf 和几处循环）
UITableView *WCGTableAbove(UIView *v) {
    for (UIView *x = v.superview; x; x = x.superview) if ([x isKindOfClass:[UITableView class]]) return (UITableView *)x;
    return nil;
}
// 颜色 → "#RRGGBB"（nil → "nil"，取不到分量 → "?"；原 Bubble WCGColorHex / LeaveMonitor WCGLeaveHexOf）
NSString *WCGColorHexString(UIColor *c) {
    if (!c) return @"nil";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) { CGFloat w = 0; if ([c getWhite:&w alpha:&a]) { r = g = b = w; } else return @"?"; }
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}
// "#RRGGBB" → 颜色。strict（原 Bubble WCGHexColor）：正好 7 位、扫描失败 nil；
// 否则（原 LeaveMonitor WCGLeaveHexColor）：≥ 7 位、扫描失败按 0 算。
UIColor *WCGColorFromHex(NSString *hex, BOOL strict) {
    if (![hex hasPrefix:@"#"] || (strict ? hex.length != 7 : hex.length < 7)) return nil;
    unsigned int v = 0;
    BOOL ok = [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    if (strict && !ok) return nil;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}
// 类名是否含某段字（按类缓存，不再每次 NSStringFromClass 新建字符串）。needle 必须是常量字符串（按指针区分）。
// 结果和 [NSStringFromClass(c) rangeOfString:needle options:opt].location != NSNotFound 一样。
BOOL WCGClassNameHas(Class c, NSString *needle, NSStringCompareOptions opt) {
    if (!c || !needle) return NO;
    static NSMapTable *byNeedle = nil;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    os_unfair_lock_lock(&lock);
    if (!byNeedle) byNeedle = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality valueOptions:NSPointerFunctionsStrongMemory];
    uintptr_t nk = (uintptr_t)(__bridge void *)needle ^ (uintptr_t)opt;
    NSMapTable *m = [byNeedle objectForKey:(__bridge id)(void *)nk];
    if (!m) { m = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality valueOptions:NSPointerFunctionsStrongMemory]; [byNeedle setObject:m forKey:(__bridge id)(void *)nk]; }
    NSNumber *hit = [m objectForKey:(__bridge id)(__bridge void *)c];
    os_unfair_lock_unlock(&lock);
    if (hit) return hit.boolValue;
    BOOL yes = [NSStringFromClass(c) rangeOfString:needle options:opt].location != NSNotFound;
    os_unfair_lock_lock(&lock);
    [m setObject:@(yes) forKey:(__bridge id)(__bridge void *)c];
    os_unfair_lock_unlock(&lock);
    return yes;
}
// 手势的第一个能响应的 target/action 直接调（私有 _targets，@try；调到了返回 YES，异常 = NO）。原 ChatGlass WCGCGFireTapGR / EmojiSearch 点按里各一份。
BOOL WCGGRFireTargets(UIGestureRecognizer *g) {
    @try {
        NSArray *ts = [g valueForKey:@"_targets"];
        for (id t in ts) {
            Ivar it = class_getInstanceVariable([t class], "_target"), ia = class_getInstanceVariable([t class], "_action");
            if (!it || !ia) continue;
            id target = object_getIvar(t, it);
            SEL action = *(SEL *)((uint8_t *)(__bridge void *)t + ivar_getOffset(ia));
            if (target && action && [target respondsToSelector:action]) { ((void (*)(id, SEL, id))objc_msgSend)(target, action, g); return YES; }
        }
    } @catch (__unused NSException *e) {}
    return NO;
}
