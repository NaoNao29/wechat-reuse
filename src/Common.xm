// WeChatReuse · Common
// 通用工具：取消息 wrap / 文本、找输入框 / VC / 表格、填入 / 清空输入框、提示条
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// ---------- 工具 ----------

// 从任意对象上用多个 key 尝试取 CMessageWrap（深度优先，最多 4 层，
// 8.0.79 的路径是 cell -> m_cellView -> ... -> wrap；已用 seen 集防环）。
CMessageWrap *ReuseWrapFromObjectDepth(id obj, int depth, NSMutableSet *seen) {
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

CMessageWrap *ReuseWrapFromObject(id obj) {
    return ReuseWrapFromObjectDepth(obj, 4, [NSMutableSet set]);
}

// 从一条消息里取可复用的文本
// 从一段 XML/appmsg 里抠出第一个 <tag>...</tag> 的纯文字（支持 CDATA）。
NSString *ReuseXMLFirstTag(NSString *xml, NSString *tag) {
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
NSString *ReuseTextFromWrap(CMessageWrap *wrap) {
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
        NSString *title = ReuseXMLFirstTag(probe, @"title");
        if (title.length) return title;
        NSString *des = ReuseXMLFirstTag(probe, @"des");
        if (des.length) return des;
    }
    return text;
}

// v10 头文件正路：从消息 cellView 上取文本。
// 顺序：getCurrentMessageWrap -> m_nsContent（图片/语音/表情包这里是空，
// 自然就不显示「复用」）-> cellView.getTextString -> RichTextView.textToCopy
// （「复制」用的就是它）-> getTextString -> getContent。
NSString *ReuseTextFromCellView(id cellView) {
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

// 关菜单：头文件正路是 MMMenuController 单例 setMenuVisible:NO，
// 再兜底把 MMMenuWindow 藏起来。
// v11：v10 只调 setMenuVisible:animated: 就 return，菜单没关掉；
// 现在三路都走一遍（animated 版 + 属性版 + 直接藏窗口），每步都记日志。
void ReuseHideMenu(void) {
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
UITextView *ReuseFindTextViewInView(UIView *view) {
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

UITextView *ReuseFindInputTextView(UIViewController *vc) {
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
void ReuseFillInputBox(NSString *text) {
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

// 左滑「+」清空输入框：把输入栏文本置空，走 fill 那套联动
// （发 UITextViewTextDidChangeNotification + 调 delegate 的 textViewDidChange:，
// 这样发送按钮变灰、占位文字回来）；只清文本，不动回复/草稿，不弹键盘。
// v22 教训：MMGrowTextView 不是 UITextView（它是 MMUIView，里面包着一个
// MMTextView）。v21 直接拿它当 UITextView 用，isKindOfClass 拦住了，什么都没做。
// 正路是钻到里面那个真正的 MMTextView 再置空；同时调 growView 自己的 setText:
// （头文件里有），让它内部状态也清掉。
void ReuseClearInputBoxFromToolView(id toolView) {
    if (!toolView) return;
    id growView = nil;
    @try { if ([toolView respondsToSelector:@selector(textView)]) growView = [toolView textView]; } @catch (__unused NSException *e) {}
    if (!growView) { @try { if ([toolView respondsToSelector:@selector(getGrowTextView)]) growView = [toolView getGrowTextView]; } @catch (__unused NSException *e) {} }
    if (!growView) { @try { growView = [toolView valueForKey:@"_textView"]; } @catch (__unused NSException *e) {} }
    if (!growView) return;
    UITextView *tv = nil;
    @try { id inner = [growView valueForKey:@"_textView"]; if ([inner isKindOfClass:[UITextView class]]) tv = inner; } @catch (__unused NSException *e) {}
    if (!tv && [growView isKindOfClass:[UIView class]]) tv = ReuseFindTextViewInView((UIView *)growView);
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
        ReuseHookLog(@"clear: done");
    });
}

// 诊断已移除（v14 正式版）：不再弹提示、不写剪贴板、不定时扫描。
// ReuseHookLog 保留为空操作，功能代码里的记日志调用不用动。
void ReuseHookLog(NSString *msg) { (void)msg; }

UIViewController *ReuseFindVC(UIViewController *vc, NSString *clsName) {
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

UITableView *ReuseFindTableView(UIView *view) {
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
NSString *ReuseCurrentLongPressedText(void) {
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

CMessageWrap *ReuseWrapForCellView(UIView *cellView) {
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
    return ReuseWrapFromObject(cellView);
}

void ReuseShowToast(NSString *text) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = nil;
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w.isKeyWindow) { win = w; break; }
        }
        if (!win) win = [UIApplication sharedApplication].windows.firstObject;
        if (!win) return;
        UILabel *l = [[UILabel alloc] init];
        l.text = text;
        l.font = [UIFont systemFontOfSize:13];
        l.textColor = [UIColor colorWithWhite:0.62 alpha:1];
        l.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.35];
        l.textAlignment = NSTextAlignmentCenter;
        l.layer.cornerRadius = 18;
        l.layer.masksToBounds = YES;
        CGSize sz = [l sizeThatFits:CGSizeMake(win.bounds.size.width - 80, 60)];
        CGFloat w = MIN(sz.width + 36, win.bounds.size.width - 40);
        l.frame = CGRectMake((win.bounds.size.width - w) / 2.0, win.bounds.size.height - 190, w, 30);
        l.alpha = 0;
        [win addSubview:l];
        [UIView animateWithDuration:0.25 animations:^{ l.alpha = 1; } completion:^(__unused BOOL fin) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [UIView animateWithDuration:0.3 animations:^{ l.alpha = 0; } completion:^(__unused BOOL f2) { [l removeFromSuperview]; }];
            });
        }];
    });
}
