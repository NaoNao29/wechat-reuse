// WCGlow · Pill
// 聊天页「N条新消息」/「有人@我」胶囊玻璃（UILabel / UIButton 钩子）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

// ================= r26：聊天页「N条新消息」/「有人@我」等跳转胶囊 → 液态玻璃（开关「新消息提示玻璃」，默认关）=================
// 文字（UILabel setText / setAttributedText，UIButton setTitle）含「条新消息」「有人@我」「@了你」「@我」、且不在消息列表（滚动视图 / 单元格）里时，找它所在的胶囊（自己是按钮就是它，
// 否则往上 ≤3 层、高 22–56、宽 ≤ 280 的视图；要在 BaseMsgContentViewController 里）：微信的底图 / 底色去掉（记下来，关掉开关时放回），
// 胶囊里面最底下垫一层玻璃（tag 9477，iOS 26 UIGlassEffect，以前 UIBlurEffect，圆角 = 高/2，跟着胶囊尺寸），文字 / 图标（绿色）和点按动作不动。
// 第一次进聊天页 1.5 秒后记一次候选（类名含 Unread/NewMsg/Tips/Jump/Remind/At 的视图）。
static BOOL WCGNewMsgPillGlassOn(void) { return WCGNewMsgPillGlassEnabled(); }   // 0.0-8：r26 的 1 秒缓存换成统一开关缓存（拨开关马上生效）
static BOOL WCGPillText(NSString *t) {
    if (t.length == 0 || t.length > 24) return NO;
    return [t containsString:@"条新消息"] || [t containsString:@"有人@我"] || [t containsString:@"@了你"] || [t containsString:@"@我"];
}
static char kWCGPillSavedKey;
static int gWCGPillLogN = 0;
static UIView *WCGPillHost(UIView *textView) {
    Class itc = WCGClsInputTool();
    for (UIView *y = textView; y; y = y.superview) {
        if ([y isKindOfClass:[UIScrollView class]] || [y isKindOfClass:[UITableViewCell class]]) return nil;   // 消息列表里的（「以下为新消息」分隔条、气泡）不算
        if (itc && [y isKindOfClass:itc]) return nil;   // r27：输入栏里的一律不碰
    }
    if ([textView isKindOfClass:[UIButton class]]) {
        CGSize z = textView.bounds.size;
        if (z.height >= 22 && z.height <= 56 && z.width <= 280) return textView;
    }
    UIView *x = textView.superview;
    for (int i = 0; x && i < 3; i++, x = x.superview) {
        CGSize z = x.bounds.size;
        if ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UIScrollView class]]) return nil;   // 消息气泡里的文字不算
        if (z.height >= 22 && z.height <= 56 && z.width >= 40 && z.width <= 280) return x;
    }
    return nil;
}
// 0.1-2x 第 3 项：胶囊文字 + 箭头从微信绿换成 labelColor（和 @我胶囊一样）。原值记在 saved[@"tint"]，关开关换回。
//   UIButton：普通态标题色 / 带属性标题的前景色、按钮图标改模板图 + tintColor；胶囊里（≤2 层）的 UILabel 文字色、小图标（≤24pt）改模板图 + tintColor。
static void WCGPillTintRestore(UIView *pill, NSDictionary *sv) {
    NSMapTable *m = sv[@"tint"];
    if (![m isKindOfClass:[NSMapTable class]]) return;
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        NSDictionary *d = [m objectForKey:x];
        if ([x isKindOfClass:[UIButton class]]) {
            UIButton *b = (UIButton *)x;
            if ([d[@"tc"] isKindOfClass:[UIColor class]]) [b setTitleColor:d[@"tc"] forState:UIControlStateNormal];
            if ([d[@"at"] isKindOfClass:[NSAttributedString class]]) [b setAttributedTitle:d[@"at"] forState:UIControlStateNormal];
            if ([d[@"im"] isKindOfClass:[UIImage class]]) [b setImage:d[@"im"] forState:UIControlStateNormal];
            if ([d[@"font"] isKindOfClass:[UIFont class]]) b.titleLabel.font = d[@"font"];   // 0.1-2z
            if ([d[@"cha"] isKindOfClass:[NSNumber class]]) b.contentHorizontalAlignment = (UIControlContentHorizontalAlignment)[d[@"cha"] integerValue];
        } else if ([x isKindOfClass:[UILabel class]]) {
            if ([d[@"tc"] isKindOfClass:[UIColor class]]) ((UILabel *)x).textColor = d[@"tc"];
            if ([d[@"font"] isKindOfClass:[UIFont class]]) ((UILabel *)x).font = d[@"font"];   // 0.1-2z
        } else if ([x isKindOfClass:[UIImageView class]]) {
            if ([d[@"im"] isKindOfClass:[UIImage class]]) ((UIImageView *)x).image = d[@"im"];
        }
        if ([d[@"tint"] isKindOfClass:[UIColor class]]) x.tintColor = d[@"tint"];
    }
    (void)pill;
}
static void WCGPillTint(UIView *pill, NSMutableDictionary *saved) {
    NSMapTable *m = saved[@"tint"];
    if (![m isKindOfClass:[NSMapTable class]]) { m = [NSMapTable weakToStrongObjectsMapTable]; saved[@"tint"] = m; }
    UIColor *lc = [UIColor labelColor];
    UIFont *pf = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];   // 0.1-2z：= @我胶囊（AtMe.xm WCGAtMeCapsule）
    NSMutableArray *views = [NSMutableArray arrayWithObject:pill];
    for (UIView *c in pill.subviews) { [views addObject:c]; [views addObjectsFromArray:c.subviews]; }
    for (UIView *x in views) {
        if (x.tag == kWCGTagPillGlass || [x isKindOfClass:[UIVisualEffectView class]] || x.hidden) continue;
        if ([x isKindOfClass:[UIButton class]]) {
            UIButton *b = (UIButton *)x;
            if (![m objectForKey:b]) {
                NSMutableDictionary *d = [NSMutableDictionary dictionary];
                UIColor *tc = [b titleColorForState:UIControlStateNormal]; if (tc) d[@"tc"] = tc;
                NSAttributedString *at = [b attributedTitleForState:UIControlStateNormal]; if (at) d[@"at"] = at;
                UIImage *im = [b imageForState:UIControlStateNormal]; if (im) d[@"im"] = im;
                if (b.tintColor) d[@"tint"] = b.tintColor;
                if (b.titleLabel.font) d[@"font"] = b.titleLabel.font;   // 0.1-2z
                d[@"cha"] = @(b.contentHorizontalAlignment);
                [m setObject:d forKey:b];
            }
            if (![[b titleColorForState:UIControlStateNormal] isEqual:lc]) [b setTitleColor:lc forState:UIControlStateNormal];
            // 0.1-2z 第 2 项：字号字重 = @我胶囊（15 Medium），内容居中
            if (![b.titleLabel.font isEqual:pf]) b.titleLabel.font = pf;
            if (b.contentHorizontalAlignment != UIControlContentHorizontalAlignmentCenter) b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
            NSAttributedString *at = [b attributedTitleForState:UIControlStateNormal];
            if (at.length) {
                UIColor *fc = [at attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
                UIFont *ff = [at attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
                if (![fc isEqual:lc] || (ff && ![ff isEqual:pf])) { NSMutableAttributedString *ma = [at mutableCopy]; [ma addAttribute:NSForegroundColorAttributeName value:lc range:NSMakeRange(0, ma.length)]; if (ff) [ma addAttribute:NSFontAttributeName value:pf range:NSMakeRange(0, ma.length)]; [b setAttributedTitle:ma forState:UIControlStateNormal]; }
            }
            UIImage *im = [b imageForState:UIControlStateNormal];
            if (im && im.renderingMode != UIImageRenderingModeAlwaysTemplate) [b setImage:[im imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
            if (![b.tintColor isEqual:lc]) b.tintColor = lc;
        } else if ([x isKindOfClass:[UILabel class]]) {
            UILabel *l = (UILabel *)x;
            if ([l.superview isKindOfClass:[UIButton class]] && l == ((UIButton *)l.superview).titleLabel) continue;   // 按钮的标题走上面
            if (![m objectForKey:l]) { NSMutableDictionary *d = [NSMutableDictionary dictionary]; if (l.textColor) d[@"tc"] = l.textColor; if (l.font && WCGPillText(l.text)) d[@"font"] = l.font; [m setObject:d forKey:l]; }
            if (![l.textColor isEqual:lc]) l.textColor = lc;
            if (WCGPillText(l.text) && ![l.font isEqual:pf]) l.font = pf;   // 0.1-2z：胶囊文字（不是按钮标题时）同样 15 Medium
        } else if ([x isKindOfClass:[UIImageView class]]) {
            UIImageView *iv = (UIImageView *)x;
            if (!iv.image || iv.bounds.size.width > 24 || iv.bounds.size.height > 24) continue;   // 只管小箭头，底图（已藏）不管
            if ([iv.superview isKindOfClass:[UIButton class]] && iv == ((UIButton *)iv.superview).imageView) continue;
            if (![m objectForKey:iv]) { NSMutableDictionary *d = [NSMutableDictionary dictionary]; d[@"im"] = iv.image; if (iv.tintColor) d[@"tint"] = iv.tintColor; [m setObject:d forKey:iv]; }
            if (iv.image.renderingMode != UIImageRenderingModeAlwaysTemplate) iv.image = [iv.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            if (![iv.tintColor isEqual:lc]) iv.tintColor = lc;
        }
    }
}
static void WCGPillRestore(UIView *pill) {
    NSDictionary *sv = objc_getAssociatedObject(pill, &kWCGPillSavedKey);
    if (!sv) return;
    for (UIView *g in [pill.subviews copy]) if (g.tag == kWCGTagPillGlass) [g removeFromSuperview];
    id c = sv[@"c"]; pill.backgroundColor = [c isKindOfClass:[UIColor class]] ? c : nil;
    id im = sv[@"img"];
    if ([pill isKindOfClass:[UIButton class]] && [im isKindOfClass:[UIImage class]]) [(UIButton *)pill setBackgroundImage:im forState:UIControlStateNormal];
    for (UIView *h in sv[@"hid"] ?: @[]) h.hidden = NO;
    WCGPillTintRestore(pill, sv);   // 0.1-2x
    objc_setAssociatedObject(pill, &kWCGPillSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGPillStyle(UIView *textView) {
    if (!textView.window) return;
    UIView *pill = WCGPillHost(textView);
    if (!pill || !WCGChatVCOfView(pill)) return;
    if (!WCGNewMsgPillGlassOn()) { WCGPillRestore(pill); return; }
    NSMutableDictionary *saved = objc_getAssociatedObject(pill, &kWCGPillSavedKey);
    if (!saved) {
        saved = [NSMutableDictionary dictionary];
        saved[@"c"] = pill.backgroundColor ?: [NSNull null];
        if ([pill isKindOfClass:[UIButton class]]) { UIImage *im = [(UIButton *)pill backgroundImageForState:UIControlStateNormal]; if (im) saved[@"img"] = im; }
        saved[@"hid"] = [NSMutableArray array];
        objc_setAssociatedObject(pill, &kWCGPillSavedKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGSize z = pill.bounds.size;
    // 微信的底：底色、按钮底图、和胶囊差不多大的底图（没有子视图的 UIImageView）
    if (WCGColorVisible(pill.backgroundColor)) pill.backgroundColor = [UIColor clearColor];
    if (pill.layer.backgroundColor) pill.layer.backgroundColor = NULL;
    if ([pill isKindOfClass:[UIButton class]] && [(UIButton *)pill backgroundImageForState:UIControlStateNormal]) [(UIButton *)pill setBackgroundImage:nil forState:UIControlStateNormal];
    for (UIView *c in pill.subviews) {
        if (c.tag == kWCGTagPillGlass || ![c isKindOfClass:[UIImageView class]] || c.subviews.count || c.hidden) continue;
        if (c.bounds.size.width >= z.width * 0.8 && c.bounds.size.height >= z.height * 0.7 && ((UIImageView *)c).image) {
            if ([pill isKindOfClass:[UIButton class]] && c == ((UIButton *)pill).imageView) continue;
            c.hidden = YES; [saved[@"hid"] addObject:c];
        }
    }
    UIVisualEffectView *gv = nil;
    for (UIView *c in pill.subviews) if (c.tag == kWCGTagPillGlass && [c isKindOfClass:[UIVisualEffectView class]]) gv = (UIVisualEffectView *)c;
    BOOL created = NO;
    if (!gv) {
        gv = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        gv.tag = kWCGTagPillGlass; gv.userInteractionEnabled = NO; gv.clipsToBounds = YES;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        gv.layer.borderWidth = 0.5;
        gv.layer.borderColor = WCGSearchTileBorder().CGColor;
        gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [pill insertSubview:gv atIndex:0];
        created = YES;
    } else if (pill.subviews.firstObject != gv) [pill sendSubviewToBack:gv];
    WCGSetFrameIfNeeded(gv, pill.bounds);
    @try { WCGPillTint(pill, saved); } @catch (__unused NSException *e) {}   // 0.1-2x
    CGFloat r = z.height / 2.0;
    if (fabs(gv.layer.cornerRadius - r) > 0.1) gv.layer.cornerRadius = r;
    if (fabs(pill.layer.cornerRadius - r) > 0.1 && pill.layer.cornerRadius > 0) pill.layer.cornerRadius = r;
    if (created && gWCGPillLogN < 12) {
        gWCGPillLogN++;
        UIWindow *w = pill.window;
        WCGDiagLog([NSString stringWithFormat:@"chat new msg pill glass cls=%@ frame=%@ text=%@", NSStringFromClass(object_getClass(pill)), w ? NSStringFromCGRect([pill convertRect:pill.bounds toView:w]) : NSStringFromCGRect(pill.frame),
            [textView isKindOfClass:[UILabel class]] ? ((UILabel *)textView).text : ([textView isKindOfClass:[UIButton class]] ? [(UIButton *)textView titleForState:UIControlStateNormal] : @"?")]);
    }
}
static void WCGPillSoon(UIView *textView) {
    __weak UIView *wt = textView;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { WCGPillStyle(wt); } @catch (__unused NSException *e) {} });
}
static NSMutableSet *gWCGPillCandLogged = nil;
void WCGPillCandLog(UIViewController *vc) {
    if (!vc.isViewLoaded || !WCGNewMsgPillGlassOn() || !WCGDiagVerbose()) return;   // 0.0-8：详细诊断
    if (!gWCGPillCandLogged) gWCGPillCandLogged = [NSMutableSet set];
    NSString *k = [NSString stringWithFormat:@"%p", (__bridge void *)vc];
    if ([gWCGPillCandLogged containsObject:k] || gWCGPillCandLogged.count > 20) return;
    [gWCGPillCandLogged addObject:k];
    NSMutableString *ms = [NSMutableString stringWithString:@"chat new msg pill cands"];
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[vc.view, @0]];
    NSUInteger qi = 0, n = 0;
    while (qi < q.count && qi < 1500 && n < 12) {
        NSArray *e = q[qi++];
        UIView *x = e[0]; int d = [e[1] intValue];
        NSString *cn = NSStringFromClass(object_getClass(x));
        BOOL hit = NO;
        for (NSString *kw in @[@"Unread", @"NewMsg", @"Tips", @"Jump", @"Remind"]) if ([cn containsString:kw]) hit = YES;
        if (!hit && [cn containsString:@"At"] && ![cn containsString:@"Attach"] && ![cn containsString:@"Attribut"]) hit = YES;
        if (hit) { n++; [ms appendFormat:@" | %@%@ h=%d", cn, NSStringFromCGRect(x.frame), x.hidden ? 1 : 0]; }
        if (d >= 8 || [x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;
        for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    if (n == 0) [ms appendString:@" none"];
    WCGDiagLog(ms.length > 300 ? [ms substringToIndex:300] : ms);   // r27：≤300 字
}

// 0.0-8 B6：UILabel setText / setAttributedText、UIButton setTitle:forState: / layoutSubviews 是全 App 最热的几个方法。
// 现在放进 %group，启动时「新消息提示玻璃」（tag 55，WCGlowNewMsgPillGlass）开着才装；启动时关着、之后在设置里打开，WCGSetPref 写完马上装（只装一次）。
// 装上以后再关开关：钩子还在，函数体照旧先看开关，所以关掉也马上生效。
%group WCGPillHooks

%hook UILabel
- (void)setText:(NSString *)text {
    %orig;
    @try { if (WCGNewMsgPillGlassOn() && WCGPillText(text)) WCGPillSoon(self); } @catch (__unused NSException *e) {}   // 0.0-8：先看开关（缓存）再扫文字
}
- (void)setAttributedText:(NSAttributedString *)t {
    %orig;
    @try { if (WCGNewMsgPillGlassOn() && WCGPillText(t.string)) WCGPillSoon(self); } @catch (__unused NSException *e) {}
}
%end
%hook UIButton
- (void)setTitle:(NSString *)title forState:(UIControlState)state {
    %orig;
    @try { if (WCGNewMsgPillGlassOn() && WCGPillText(title)) WCGPillSoon(self); } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    // 胶囊按钮重排（尺寸变了）时玻璃跟着
    @try { if (objc_getAssociatedObject(self, &kWCGPillSavedKey)) {
        for (UIView *g in self.subviews) if (g.tag == kWCGTagPillGlass) { WCGSetFrameIfNeeded(g, self.bounds); CGFloat cr = self.bounds.size.height / 2.0; if (g.layer.cornerRadius != cr) g.layer.cornerRadius = cr; }   // 0.1-2n：值一样不写
    } } @catch (__unused NSException *e) {}
}
%end

%end

// 开关开着才装；dispatch_once = 只装一次
void WCGPillHooksInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ %init(WCGPillHooks); });
}
