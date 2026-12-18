// WeChatReuse · Pill
// 聊天页「N条新消息」/「有人@我」胶囊玻璃（UILabel / UIButton 钩子）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// ================= r26：聊天页「N条新消息」/「有人@我」等跳转胶囊 → 液态玻璃（开关「新消息提示玻璃」，默认关）=================
// 文字（UILabel setText / setAttributedText，UIButton setTitle）含「条新消息」「有人@我」「@了你」「@我」、且不在消息列表（滚动视图 / 单元格）里时，找它所在的胶囊（自己是按钮就是它，
// 否则往上 ≤3 层、高 22–56、宽 ≤ 280 的视图；要在 BaseMsgContentViewController 里）：微信的底图 / 底色去掉（记下来，关掉开关时放回），
// 胶囊里面最底下垫一层玻璃（tag 9477，iOS 26 UIGlassEffect，以前 UIBlurEffect，圆角 = 高/2，跟着胶囊尺寸），文字 / 图标（绿色）和点按动作不动。
// 第一次进聊天页 1.5 秒后记一次候选（类名含 Unread/NewMsg/Tips/Jump/Remind/At 的视图）。
static BOOL ReuseNewMsgPillGlassOn(void) { return ReuseNewMsgPillGlassEnabled(); }   // 0.0-8：r26 的 1 秒缓存换成统一开关缓存（拨开关马上生效）
static BOOL ReusePillText(NSString *t) {
    if (t.length == 0 || t.length > 24) return NO;
    return [t containsString:@"条新消息"] || [t containsString:@"有人@我"] || [t containsString:@"@了你"] || [t containsString:@"@我"];
}
static char kReusePillSavedKey;
static int gReusePillLogN = 0;
static UIViewController *ReusePillChatVC(UIView *v) {
    Class bc = NSClassFromString(@"BaseMsgContentViewController");
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:[UIViewController class]]) { if (bc && [r isKindOfClass:bc]) return (UIViewController *)r; }
    return nil;
}
static UIView *ReusePillHost(UIView *textView) {
    Class itc = NSClassFromString(@"MMInputToolView");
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
static void ReusePillRestore(UIView *pill) {
    NSDictionary *sv = objc_getAssociatedObject(pill, &kReusePillSavedKey);
    if (!sv) return;
    for (UIView *g in [pill.subviews copy]) if (g.tag == kReuseTagPillGlass) [g removeFromSuperview];
    id c = sv[@"c"]; pill.backgroundColor = [c isKindOfClass:[UIColor class]] ? c : nil;
    id im = sv[@"img"];
    if ([pill isKindOfClass:[UIButton class]] && [im isKindOfClass:[UIImage class]]) [(UIButton *)pill setBackgroundImage:im forState:UIControlStateNormal];
    for (UIView *h in sv[@"hid"] ?: @[]) h.hidden = NO;
    objc_setAssociatedObject(pill, &kReusePillSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void ReusePillStyle(UIView *textView) {
    if (!textView.window) return;
    UIView *pill = ReusePillHost(textView);
    if (!pill || !ReusePillChatVC(pill)) return;
    if (!ReuseNewMsgPillGlassOn()) { ReusePillRestore(pill); return; }
    NSMutableDictionary *saved = objc_getAssociatedObject(pill, &kReusePillSavedKey);
    if (!saved) {
        saved = [NSMutableDictionary dictionary];
        saved[@"c"] = pill.backgroundColor ?: [NSNull null];
        if ([pill isKindOfClass:[UIButton class]]) { UIImage *im = [(UIButton *)pill backgroundImageForState:UIControlStateNormal]; if (im) saved[@"img"] = im; }
        saved[@"hid"] = [NSMutableArray array];
        objc_setAssociatedObject(pill, &kReusePillSavedKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGSize z = pill.bounds.size;
    // 微信的底：底色、按钮底图、和胶囊差不多大的底图（没有子视图的 UIImageView）
    if (ReuseColorVisible(pill.backgroundColor)) pill.backgroundColor = [UIColor clearColor];
    if (pill.layer.backgroundColor) pill.layer.backgroundColor = NULL;
    if ([pill isKindOfClass:[UIButton class]] && [(UIButton *)pill backgroundImageForState:UIControlStateNormal]) [(UIButton *)pill setBackgroundImage:nil forState:UIControlStateNormal];
    for (UIView *c in pill.subviews) {
        if (c.tag == kReuseTagPillGlass || ![c isKindOfClass:[UIImageView class]] || c.subviews.count || c.hidden) continue;
        if (c.bounds.size.width >= z.width * 0.8 && c.bounds.size.height >= z.height * 0.7 && ((UIImageView *)c).image) {
            if ([pill isKindOfClass:[UIButton class]] && c == ((UIButton *)pill).imageView) continue;
            c.hidden = YES; [saved[@"hid"] addObject:c];
        }
    }
    UIVisualEffectView *gv = nil;
    for (UIView *c in pill.subviews) if (c.tag == kReuseTagPillGlass && [c isKindOfClass:[UIVisualEffectView class]]) gv = (UIVisualEffectView *)c;
    BOOL created = NO;
    if (!gv) {
        gv = ReuseMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        gv.tag = kReuseTagPillGlass; gv.userInteractionEnabled = NO; gv.clipsToBounds = YES;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        gv.layer.borderWidth = 0.5;
        gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
        gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [pill insertSubview:gv atIndex:0];
        created = YES;
    } else if (pill.subviews.firstObject != gv) [pill sendSubviewToBack:gv];
    ReuseSetFrameIfNeeded(gv, pill.bounds);
    CGFloat r = z.height / 2.0;
    if (fabs(gv.layer.cornerRadius - r) > 0.1) gv.layer.cornerRadius = r;
    if (fabs(pill.layer.cornerRadius - r) > 0.1 && pill.layer.cornerRadius > 0) pill.layer.cornerRadius = r;
    if (created && gReusePillLogN < 12) {
        gReusePillLogN++;
        UIWindow *w = pill.window;
        ReuseDiagLog([NSString stringWithFormat:@"chat new msg pill glass cls=%@ frame=%@ text=%@", NSStringFromClass(object_getClass(pill)), w ? NSStringFromCGRect([pill convertRect:pill.bounds toView:w]) : NSStringFromCGRect(pill.frame),
            [textView isKindOfClass:[UILabel class]] ? ((UILabel *)textView).text : ([textView isKindOfClass:[UIButton class]] ? [(UIButton *)textView titleForState:UIControlStateNormal] : @"?")]);
    }
}
static void ReusePillSoon(UIView *textView) {
    __weak UIView *wt = textView;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { ReusePillStyle(wt); } @catch (__unused NSException *e) {} });
}
static NSMutableSet *gReusePillCandLogged = nil;
void ReusePillCandLog(UIViewController *vc) {
    if (!vc.isViewLoaded || !ReuseNewMsgPillGlassOn() || !ReuseDiagVerbose()) return;   // 0.0-8：详细诊断
    if (!gReusePillCandLogged) gReusePillCandLogged = [NSMutableSet set];
    NSString *k = [NSString stringWithFormat:@"%p", (__bridge void *)vc];
    if ([gReusePillCandLogged containsObject:k] || gReusePillCandLogged.count > 20) return;
    [gReusePillCandLogged addObject:k];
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
    ReuseDiagLog(ms.length > 300 ? [ms substringToIndex:300] : ms);   // r27：≤300 字
}

// 0.0-8 B6：UILabel setText / setAttributedText、UIButton setTitle:forState: / layoutSubviews 是全 App 最热的几个方法。
// 现在放进 %group，启动时「新消息提示玻璃」（tag 55，WeChatReuseNewMsgPillGlass）开着才装；启动时关着、之后在设置里打开，ReuseSetPref 写完马上装（只装一次）。
// 装上以后再关开关：钩子还在，函数体照旧先看开关，所以关掉也马上生效。
%group ReusePillHooks

%hook UILabel
- (void)setText:(NSString *)text {
    %orig;
    @try { if (ReuseNewMsgPillGlassOn() && ReusePillText(text)) ReusePillSoon(self); } @catch (__unused NSException *e) {}   // 0.0-8：先看开关（缓存）再扫文字
}
- (void)setAttributedText:(NSAttributedString *)t {
    %orig;
    @try { if (ReuseNewMsgPillGlassOn() && ReusePillText(t.string)) ReusePillSoon(self); } @catch (__unused NSException *e) {}
}
%end
%hook UIButton
- (void)setTitle:(NSString *)title forState:(UIControlState)state {
    %orig;
    @try { if (ReuseNewMsgPillGlassOn() && ReusePillText(title)) ReusePillSoon(self); } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    // 胶囊按钮重排（尺寸变了）时玻璃跟着
    @try { if (objc_getAssociatedObject(self, &kReusePillSavedKey)) {
        for (UIView *g in self.subviews) if (g.tag == kReuseTagPillGlass) { ReuseSetFrameIfNeeded(g, self.bounds); g.layer.cornerRadius = self.bounds.size.height / 2.0; }
    } } @catch (__unused NSException *e) {}
}
%end

%end

// 开关开着才装；dispatch_once = 只装一次
void ReusePillHooksInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ %init(ReusePillHooks); });
}
