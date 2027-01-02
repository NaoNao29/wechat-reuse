// WCGlow · SearchChatEmbed
// 卡片里的聊天页：输入栏玻璃、更深子页、定位到聊天位置、重开按钮、顶栏按钮
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"
#import <substrate.h>   // 0.1-2i 第 5 项：pointInside 钩子

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static void WCGChatInputGlassApply(UIView *tool);  // r25
static void WCGInMsgUnpin(UIView *tool);   // 0.1-2d
static void WCGInTalkRestore(UIView *tool);   // 0.1-2d
static NSString *WCGInHitExtUpdate(UIView *R, BOOL on);   // 0.1-2i 第 5 项
static char kWCGInModeKey;        // 0.1-2f：输入栏上：@1 文字 / @2 语音（只在变了时做事）
static char kWCGInLastPillKey;    // 0.1-2f：输入栏上：上次排好的胶囊（输入栏坐标；过渡中排不出时沿用）

NSString *gWCGSearchLastCategory = nil;   // r16：最近打开的第一层功能子页标题（回到查找时重新打开）
// r24：卡片内容层（9456）属于套进来的聊天页吗
// r19：是不是在我们的主面板或卡片页里（UITableViewHeaderFooterView layoutSubviews 用）
BOOL WCGSearchContentIsEmbedChat(UIView *content) {
    id r = content.superview.nextResponder;
    if (![r isKindOfClass:[WCGSearchCardHost class]]) return NO;
    return [(WCGSearchCardHost *)r isEmbedChat];
}
// r24：这个视图在当前套进卡片的聊天页里吗（是就返回卡片页）
WCGSearchCardHost *WCGSearchEmbedChatHostFor(UIView *v) {
    UIViewController *cur = gWCGSearchNavSub;
    if (!cur || ![cur isKindOfClass:[WCGSearchCardHost class]]) return nil;
    WCGSearchCardHost *h = (WCGSearchCardHost *)cur;
    if (!h.content || ![h isEmbedChat] || ![v isDescendantOfView:h.content]) return nil;
    return h;
}
// ================= r25：卡片里的聊天页输入栏：液态玻璃 =================
// 只在套进卡片的聊天页（往上有内容层 9456、它的卡片页 isEmbedChat）：语音 / 表情 / + 三个按钮后面各垫一个圆形玻璃（tag 9473，
// iOS 26 UIGlassEffect，更早用 UIBlurEffect），按钮本身、它的手势和动作（按住说话、表情 / + 面板、+ 长按）都不动；
// 输入框（MMGrowTextView）后面垫胶囊玻璃（tag 9474，frame 跟着它，长成多行时圆角 = min(高/2, 20)），白底（_backgroundView、fakeTextBackgroundView、
// 内阴影）alpha 0、里面 UITextView 底色透明。改过的原值记在输入栏上，不在卡片里了（正常聊天页）就全部换回、玻璃拿掉。
static char kWCGInGlassKey, kWCGInGlassOnKey;
static int gWCGInGlassLogN = 0;
static BOOL WCGToolInPanelChat(UIView *tool) {
    for (UIView *x = tool.superview; x; x = x.superview) if (x.tag == kWCGTagCardContent) return WCGSearchContentIsEmbedChat(x);
    return NO;
}
// 0.1-4f 第 2 项：底栏我们所有的玻璃（输入框胶囊 9474 / 按钮圆 9473 / ⤢ 9475）放进同一个常驻 UIGlassContainerEffect 容器（tag 9478，输入栏上强引用）：
//   容器放在这些按钮 / 输入框的最近公共父视图 P 里（第一块玻璃的父视图起，有按钮不在里面就往上找公共祖先，不出输入栏），排在包含它们的那几支最下面一支的下面
//   （= 原来每块玻璃在自己按钮正下面的层次），frame = P.bounds（融合中不动）。每块玻璃的 frame 按父视图坐标换算到容器里；tag、跟随 hidden、按下缩放都照旧。
//   没有 UIGlassContainerEffect = 原来的放法（玻璃在按钮的父视图里、按钮正下面）。0.5pt 描边去掉。
static char kWCGInCtrKey, kWCGInCtrFailKey;
UIView *WCGInputGlassFor(UIView *v) { return v ? objc_getAssociatedObject(v, &kWCGInGlassKey) : nil; }
static UIView *WCGInCtrContent(UIView *tool, UIView *v) {
    if (!tool || !v.superview || v == tool || ![v isDescendantOfView:tool]) return nil;
    if (objc_getAssociatedObject(tool, &kWCGInCtrFailKey)) return nil;
    UIVisualEffectView *ctr = objc_getAssociatedObject(tool, &kWCGInCtrKey);
    if (!ctr) {
        ctr = WCGMakeGlassContainer(kWCGBarGlassSpacingWant);   // 0.1-4j 第 4 项：4 → 14（平时间隙不够时再降）
        if (!ctr) { objc_setAssociatedObject(tool, &kWCGInCtrFailKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); WCGDiagOnChange(@"chat glass ctr bottom", @"chat glass ctr bottom=0 why=noeffect"); return nil; }
        ctr.tag = kWCGTagBottomGlassCtr;
        ctr.clipsToBounds = NO;
        ctr.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(tool, &kWCGInCtrKey, ctr, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *sup = v.superview;
    UIView *P = ctr.superview;
    if (!P || P == v || ![P isDescendantOfView:tool] || !ctr.contentView.subviews.count) P = sup;
    else if (![sup isDescendantOfView:P]) {
        UIView *a = P;
        while (a && ![sup isDescendantOfView:a]) a = a.superview;
        if (!a || ![a isDescendantOfView:tool]) a = tool;
        P = a;
    }
    UIView *c = v;
    while (c && c.superview != P) c = c.superview;
    if (!c) return nil;
    if (ctr.superview != P) {
        if (WCGFusionActive(ctr)) return ctr.superview ? ctr.contentView : nil;   // 菜单融合中不挪容器
        NSMutableArray *keep = [NSMutableArray array];
        UIWindow *w = ctr.window;
        if (w) for (UIView *g in ctr.contentView.subviews) [keep addObject:@[g, [NSValue valueWithCGPoint:[ctr.contentView convertPoint:g.center toView:w]]]];
        [ctr removeFromSuperview];
        [P insertSubview:ctr belowSubview:c];
        ctr.frame = P.bounds;
        if (w && ctr.window == w) for (NSArray *e in keep) ((UIView *)e[0]).center = [ctr.contentView convertPoint:[e[1] CGPointValue] fromView:w];
        WCGDiagOnChange(@"chat glass ctr bottom", [NSString stringWithFormat:@"chat glass ctr bottom=1 host=%@ tool=%d", NSStringFromClass(object_getClass(P)), P == tool]);
    } else if ([P.subviews indexOfObject:ctr] > [P.subviews indexOfObject:c]) [P insertSubview:ctr belowSubview:c];
    if (!WCGFusionActive(ctr)) WCGSetFrameIfNeeded(ctr, P.bounds);
    return ctr.contentView;
}
// 容器还要在某个微信视图（语音模式「按住 说话」）下面
static void WCGInCtrEnsureBelow(UIView *tool, UIView *v) {
    UIVisualEffectView *ctr = objc_getAssociatedObject(tool, &kWCGInCtrKey);
    UIView *P = ctr.superview;
    if (!P || !v || ![v isDescendantOfView:P] || v == P) return;
    UIView *c = v;
    while (c && c.superview != P) c = c.superview;
    if (c && c != ctr && [P.subviews indexOfObject:ctr] > [P.subviews indexOfObject:c]) [P insertSubview:ctr belowSubview:c];
}
static void WCGInCtrRemove(UIView *tool) {
    UIVisualEffectView *ctr = objc_getAssociatedObject(tool, &kWCGInCtrKey);
    if (ctr) { [ctr removeFromSuperview]; objc_setAssociatedObject(tool, &kWCGInCtrKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
}
static char kWCGInAdoptedKey;   // 0.1-4g 第 7 项：输入栏上：挪进玻璃的按钮（弱）
static NSHashTable *WCGInAdopted(UIView *tool, BOOL create) {
    NSHashTable *t = objc_getAssociatedObject(tool, &kWCGInAdoptedKey);
    if (!t && create) { t = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(tool, &kWCGInAdoptedKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    return t;
}
static void WCGInBtnNoHL(UIButton *b);   // 0.1-4h
static UIVisualEffectView *WCGInputGlassBehind(UIView *tool, UIView *v, NSInteger tag, CGRect fr, CGFloat radius) {
    UIView *sup = WCGGlassAdoptedSup(v) ?: v.superview;   // 0.1-4g：挪进玻璃的按钮按原父视图算
    if (!sup) return nil;
    UIVisualEffectView *gv = objc_getAssociatedObject(v, &kWCGInGlassKey);
    if (!gv) {
        gv = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        gv.tag = tag; gv.userInteractionEnabled = NO; gv.clipsToBounds = YES;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(v, &kWCGInGlassKey, gv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (gv.layer.borderWidth > 0) gv.layer.borderWidth = 0;   // 0.1-4f：不要 0.5pt 描边
    UIView *host = nil;
    @try { host = WCGInCtrContent(tool, v); } @catch (__unused NSException *e) { host = nil; }
    if (host) {
        if (gv.superview != host) { [gv removeFromSuperview]; [host addSubview:gv]; }
        CGRect f2 = [sup convertRect:fr toView:host];
        // 按下缩放时 layer 有 transform：按 bounds + center 设（不走 frame）
        CGRect b = CGRectMake(0, 0, f2.size.width, f2.size.height);
        if (!CGRectEqualToRect(gv.bounds, b)) gv.bounds = b;
        CGPoint c = CGPointMake(CGRectGetMidX(f2), CGRectGetMidY(f2));
        if (fabs(gv.center.x - c.x) > 0.25 || fabs(gv.center.y - c.y) > 0.25) gv.center = c;
        // 0.1-4g 第 7 项：按钮圆玻璃（语音 / ⊕ / 不在胶囊里的表情）：系统可交互玻璃 + 按钮挪进玻璃（坐标系对齐原父视图，位置不变）
        if (tag == kWCGTagInputBtnGlass && WCGGlassInteractiveAvailable() && [v isKindOfClass:[UIControl class]]) {
            WCGGlassMarkAdopter(gv);
            if (WCGGlassMakeInteractive(gv) && WCGGlassAdopt(gv, v)) [WCGInAdopted(tool, YES) addObject:v];
            if ([v isKindOfClass:[UIButton class]]) { @try { WCGInBtnNoHL((UIButton *)v); } @catch (__unused NSException *e) {} }   // 0.1-4h 第 5 项：挪进玻璃的按钮直接做
        }
    } else {
        if (WCGGlassAdoptedSup(v)) { WCGGlassRelease(v); [WCGInAdopted(tool, NO) removeObject:v]; }   // 0.1-4g：没有容器 = 放回原处
        if (gv.superview != sup) { [gv removeFromSuperview]; [sup insertSubview:gv belowSubview:v]; }
        else if ([sup.subviews indexOfObject:gv] > [sup.subviews indexOfObject:v]) [sup insertSubview:gv belowSubview:v];
        WCGSetFrameIfNeeded(gv, fr);
    }
    if (fabs(gv.layer.cornerRadius - radius) > 0.1) gv.layer.cornerRadius = radius;
    BOOL hid = v.hidden || v.alpha < 0.01;
    if (gv.hidden != hid) gv.hidden = hid;
    return gv;
}
static UIView *WCGInputGrowView(UIView *tool) {
    id g = nil;
    @try {
        if ([tool respondsToSelector:@selector(getGrowTextView)]) g = [(MMInputToolView *)tool getGrowTextView];
        if (![g isKindOfClass:[UIView class]] && [tool respondsToSelector:@selector(textView)]) g = [(MMInputToolView *)tool textView];
        if (![g isKindOfClass:[UIView class]]) g = [tool valueForKey:@"_textView"];
    } @catch (__unused NSException *e) { g = nil; }
    if (![g isKindOfClass:[UIView class]]) return nil;
    UIView *v = g;
    if ([v isKindOfClass:[UITextView class]]) {
        UIView *u = v.superview;
        for (int i = 0; i < 3 && u && u != tool; i++, u = u.superview) if (WCGClassNameHas([u class], @"GrowTextView", 0)) { v = u; break; }
    }
    return [v isDescendantOfView:tool] ? v : nil;
}
// 改之前的值（alpha / 底色）记在输入栏上：view -> @{a, c}
static NSMapTable *WCGInGlassSaved(UIView *tool) {
    NSMapTable *m = objc_getAssociatedObject(tool, &kWCGInGlassOnKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(tool, &kWCGInGlassOnKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    return m;
}
static void WCGInGlassSave(UIView *x, NSMapTable *m) {
    if (!x || [m objectForKey:x]) return;
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:@{@"a": @(x.alpha), @"c": x.backgroundColor ?: [NSNull null]}];
    if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image) d[@"i"] = ((UIImageView *)x).image;
    [m setObject:d forKey:x];
}
static void WCGInGlassClearBg(UIView *x, NSMapTable *m) {
    if (!x || (!WCGColorVisible(x.backgroundColor) && !WCGPinIsClearBg(x))) return;
    WCGInGlassSave(x, m);
    // 0.1-2f 第 2 项：锁住（微信切语音 / 键盘时再设白底也设不上），钉不了才直接清；关掉时 WCGChatInputGlassOff 解锁
    if (!WCGPinClearBg(x, YES)) x.backgroundColor = [UIColor clearColor];
}
// r27：只清底色 / 底图，alpha 不动（有子视图的、或者是 + / 语音 / 表情 / 输入框本身或它们的祖先）
static void WCGInGlassClearBgImg(UIView *x, NSMapTable *m) {
    if (!x) return;
    WCGInGlassClearBg(x, m);
    if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image) { WCGInGlassSave(x, m); ((UIImageView *)x).image = nil; }
}
// r26 的 WCGInGlassFade 会把视图 alpha 设 0（alpha < 0.01 不接触摸、WCGPlusUsable 也不认）。
// r27：只淡掉没有子视图的装饰视图；受保护的视图（+ / 语音 / 表情 / 输入框 / 输入框里的文字视图）本身和它们的祖先永远不淡，只清底。
static void WCGInGlassFadeSafe(UIView *x, NSMapTable *m, NSArray *prot) {
    if (!x) return;
    for (UIView *p in prot) if (p == x || [p isDescendantOfView:x]) { WCGInGlassClearBgImg(x, m); return; }
    if (x.subviews.count || [x isKindOfClass:[UIControl class]] || [x isKindOfClass:[UITextView class]]) { WCGInGlassClearBgImg(x, m); return; }
    WCGInGlassSave(x, m);
    // 0.1-2f 第 2 项：输入框白底 / 边框图 / 内阴影钉成隐身（微信切语音 / 键盘时 setAlpha / setHidden 也出不来），钉不了才只 alpha 0
    if (!WCGPinIsInvisible(x) && !WCGPinInvisible(x, YES)) { if (x.alpha > 0.001) x.alpha = 0; }
}
static char kWCGInGlassTouchedKey;   // r27：输入栏上：我们装过玻璃 / 改过值（Off 之前一直在）
BOOL WCGChatInputGlassIsOn(UIView *tool) {
    return tool && (objc_getAssociatedObject(tool, &kWCGInGlassOnKey) || objc_getAssociatedObject(tool, &kWCGInGlassTouchedKey));
}
static void WCGChatInputGlassOff(UIView *tool) {
    NSMapTable *m = objc_getAssociatedObject(tool, &kWCGInGlassOnKey);
    BOOL touched = objc_getAssociatedObject(tool, &kWCGInGlassTouchedKey) != nil;
    if (!m && !touched) return;
    objc_setAssociatedObject(tool, &kWCGInGlassTouchedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGInTalkRestore(tool);   // 0.1-2d 第 2 项
    WCGInMsgUnpin(tool);   // 0.1-2d
    objc_setAssociatedObject(tool, &kWCGInModeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);       // 0.1-2f
    objc_setAssociatedObject(tool, &kWCGInLastPillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // 0.1-2f
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        NSDictionary *d = [m objectForKey:x];
        WCGPinInvisible(x, NO); WCGPinClearBg(x, NO);   // 0.1-2f：先解锁，再换回记下的原值
        x.alpha = [d[@"a"] doubleValue];
        id c = d[@"c"];
        x.backgroundColor = [c isKindOfClass:[UIColor class]] ? c : nil;
        id im = d[@"i"];
        if ([x isKindOfClass:[UIImageView class]] && [im isKindOfClass:[UIImage class]] && !((UIImageView *)x).image) ((UIImageView *)x).image = im;
    }
    objc_setAssociatedObject(tool, &kWCGInGlassOnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGInCtrRemove(tool);   // 0.1-4f：常驻容器（里面的玻璃跟着走）
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tool, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in [x.subviews copy]) {
            if (c.tag == kWCGTagInputBtnGlass || c.tag == kWCGTagInputFieldGlass || c.tag == kWCGTagInputExpandGlass || c.tag == kWCGTagBottomGlassCtr) { [c removeFromSuperview]; continue; }
            objc_setAssociatedObject(c, &kWCGInGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (d < 4) [st addObject:@[c, @(d + 1)]];
        }
    }
    WCGDiagLog(@"search chat input glass off (left panel chat)");
}
// r26：r25 设备上从来没记过 `search chat input glass`（门槛「往上有 9456 且卡片 isEmbedChat」不成立），而 chatBgClear 的 `chat cell bg cleared … tool=MMInputToolView` 有。
// 门槛改为：当前卡片页 isEmbedChat（和 chat cell bg cleared 同一个条件），且输入栏的 baseMsgContentViewController 就是它的聊天页（或输入栏在聊天页视图里）；
// 都不是再看老的 9456 祖先。chatBgClear 里找到的输入栏直接按 forced 走。
static NSString *WCGChatInputGate(UIView *tool) {
    UIViewController *cur = gWCGSearchNavSub;
    if ([cur isKindOfClass:[WCGSearchCardHost class]]) {
        WCGSearchCardHost *h = (WCGSearchCardHost *)cur;
        if ([h isEmbedChat] && h.inner) {
            if (h.chatTool == tool) return @"host";   // chatBgClear 找到的就是它（两条路一致，不会一边装一边拆）
            id vc = nil;
            @try { if ([tool respondsToSelector:@selector(baseMsgContentViewController)]) vc = [(MMInputToolView *)tool baseMsgContentViewController]; } @catch (__unused NSException *e) { vc = nil; }
            if (vc && vc == h.inner) return @"vc";
            if (h.inner.isViewLoaded && [tool isDescendantOfView:h.inner.view]) return @"view";
        }
    }
    if (WCGToolInPanelChat(tool)) return @"content";
    return nil;
}
// r27：每次装玻璃前都重新核对：输入栏就在「现在这张、在窗口里的」套进卡片的聊天页里（卡片内容层 9456 下面、同一个窗口、
// 聊天页视图在内容层里时也要在聊天页视图里）。r26 把 chatBgClear 缓存的 chatTool 直接当 gate=host（它可能是不在窗口里的那个输入栏，
// 进了普通聊天页后照样被装玻璃 / 清底 / alpha 0，而换回只在 gate 为空时做）。不满足 → 一律 Off。
BOOL WCGChatInputLiveEmbed(UIView *tool) {
    if (!tool || !tool.window || tool.hidden) return NO;
    UIViewController *cur = gWCGSearchNavSub;
    if (![cur isKindOfClass:[WCGSearchCardHost class]]) return NO;
    WCGSearchCardHost *h = (WCGSearchCardHost *)cur;
    if (![h isEmbedChat] || !h.inner || !h.content || !h.isViewLoaded || h.view.window != tool.window) return NO;
    if (![tool isDescendantOfView:h.content]) return NO;
    if (h.inner.isViewLoaded && [h.inner.view isDescendantOfView:h.content] && ![tool isDescendantOfView:h.inner.view]) return NO;
    return YES;
}
// r27：输入栏不在面板卡片聊天页里：改过的值换回、9473 / 9474 拿掉（没记过也扫一遍我们的玻璃，自愈 / 聊天页出现时调）
void WCGChatInputGlassStripIfStale(UIView *tool) {
    if (!tool || WCGChatInputLiveEmbed(tool) || WCGChatGlassWantsTool(tool)) return;   // 0.1-0：聊天页液态玻璃开着的普通聊天页也留着
    if (WCGChatInputGlassIsOn(tool)) { WCGChatInputGlassOff(tool); return; }
    NSUInteger n = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tool, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in [x.subviews copy]) {
            if (c.tag == kWCGTagInputBtnGlass || c.tag == kWCGTagInputFieldGlass || c.tag == kWCGTagInputExpandGlass || c.tag == kWCGTagBottomGlassCtr) { [c removeFromSuperview]; n++; continue; }
            if (d < 4) [st addObject:@[c, @(d + 1)]];
        }
    }
    if (n) WCGDiagLog([NSString stringWithFormat:@"search chat input glass stale removed n=%lu tool=%p", (unsigned long)n, (__bridge void *)tool]);
}

// ================= 0.1-2c 第 3 项：聊天页底部照 iOS 26「信息」排：语音圆 | 输入框胶囊（表情按钮挪进胶囊右端）| + 圆 =================
// 只在 gate=chatglass（聊天页液态玻璃开着的普通聊天页）、输入框看得见、认到了表情按钮时做；按钮还是微信原来的那几个对象（表情长按搜索、
// + 长按 / 滑动、输入框滑动手势都在原对象上），只挪 center / 改输入框 frame；图标大小不动，只有后面的玻璃变大（圆 48pt、胶囊高 48pt）。
// 微信每次 layoutSubviews 会排回去：MMInputToolView layoutSubviews %orig 之后这里再排一次（同一轮布局里，不会闪）。
// 0.1-2d 第 1 项：设备截图（键盘弹起）：光标贴着胶囊左边、听写麦克风和表情跑到胶囊右边外面——微信在 layoutSubviews 之外（键盘弹起 / 打字）
// 又把表情和输入框直接 setFrame 回原位（表情中心回到 362，诊断里我们排的是 350）。现在：
//   • 表情右边离胶囊右边 10pt（中心 = 胶囊右 − 10 − 宽/2），输入框左边 = 胶囊左 + 10、右边 = 表情左 − 4（听写麦克风在文字视图里面靠右，跟着输入框宽度留在胶囊里）；
//   • 文字视图（MMTextView）：右边不超过输入框；textContainerInset.left 调到光标离胶囊左边约 16pt（原值记着，换回）；
//   • 表情（中心 X/Y）、输入框（X / 宽）、文字视图（宽）用 WCGPinFrame 钉住，微信布局之外再设 frame 也挪不走；KVO 过钉不了就照旧每次布局排。
static char kWCGInPinnedKey;   // 输入栏上：钉过 / 改过 inset 的视图（弱）
static char kWCGInInsetKey;    // 文字视图上：原 textContainerInset
static void WCGInPinNote(UIView *tool, UIView *v) {
    NSHashTable *h = objc_getAssociatedObject(tool, &kWCGInPinnedKey);
    if (!h) { h = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(tool, &kWCGInPinnedKey, h, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    [h addObject:v];
}
// 解钉、inset 换回，让微信重新排（关掉 / 不再用「信息」排法时）
static void WCGInMsgUnpin(UIView *tool) {
    NSHashTable *h = objc_getAssociatedObject(tool, &kWCGInPinnedKey);
    if (!h.count) return;
    for (UIView *v in h.allObjects) {
        WCGPinFrame(v, 0, CGRectZero);
        WCGPinOnHidden(v, nil);
        NSValue *iv = objc_getAssociatedObject(v, &kWCGInInsetKey);
        if (iv && [v isKindOfClass:[UITextView class]]) ((UITextView *)v).textContainerInset = iv.UIEdgeInsetsValue;
        objc_setAssociatedObject(v, &kWCGInInsetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [h removeAllObjects];
    [tool setNeedsLayout];
}
// 钉住（钉不了就直接设）：r 是父视图坐标
static void WCGInPinOrSet(UIView *tool, UIView *v, NSUInteger mask, CGRect r) {
    if (!v) return;
    if (WCGPinFrame(v, mask, r)) { WCGInPinNote(tool, v); return; }
    CGRect f = v.frame;
    if (mask & kWCGPinX) f.origin.x = r.origin.x;
    if (mask & kWCGPinW) f.size.width = r.size.width;
    if (mask & kWCGPinCX) f.origin.x = CGRectGetMidX(r) - f.size.width / 2.0;
    if (mask & kWCGPinCY) f.origin.y = CGRectGetMidY(r) - f.size.height / 2.0;
    WCGSetFrameIfNeeded(v, f);
}
// 文字视图：右边不出输入框；光标离胶囊左边 16pt
static void WCGInTextInset(UIView *tool, UIView *grow, CGRect pill) {
    UITextView *tv = WCGFindTextViewInView(grow);
    if (!tv || !tv.superview) return;
    CGRect tr = [tv.superview convertRect:tv.frame toView:grow];
    if (CGRectGetMaxX(tr) > grow.bounds.size.width + 0.5 && tr.origin.x < grow.bounds.size.width - 40) {
        CGRect w = [grow convertRect:CGRectMake(tr.origin.x, tr.origin.y, grow.bounds.size.width - tr.origin.x, tr.size.height) toView:tv.superview];
        WCGInPinOrSet(tool, tv, kWCGPinW, w);
    }
    if (!objc_getAssociatedObject(tv, &kWCGInInsetKey)) objc_setAssociatedObject(tv, &kWCGInInsetKey, [NSValue valueWithUIEdgeInsets:tv.textContainerInset], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGInPinNote(tool, tv);
    CGFloat tvX = [tv convertPoint:CGPointZero toView:tool].x;
    UIEdgeInsets in = tv.textContainerInset;
    CGFloat want = MAX(0, round(pill.origin.x + 16 - tvX - tv.textContainer.lineFragmentPadding));
    if (fabs(in.left - want) > 0.5) { in.left = want; tv.textContainerInset = in; }
}
// 返回胶囊（输入栏坐标）；不排返回 CGRectNull
// ================= 0.1-2d 第 2 项：语音模式（按住 说话）=================
// 设备截图：切到语音后「按住 说话」按钮带着自己的白色圆角底、原 frame，歪着压在我们的玻璃胶囊上；表情也压在右边。
// 认法：输入栏下 ≤ 3 层、看得见、不是输入框 / 三颗按钮 / 我们的视图：宽 ≥ 100、高 28–64、竖直中心和语音按钮差 ≤ 24；
// 类名含 Record / Voice / Talk / Speak / Hold 或按钮标题含「说话」优先，再按宽。找到了 = 语音模式（不看输入框 hidden，微信可能只是挪走 / 盖住它）。
// 语音模式：它的底色 / 边框 / 阴影 / 背景图 / 按钮 configuration 的背景 / 铺满它的图片子视图清掉（原值记在它身上），标题居中，frame 钉成胶囊去掉表情区；
// 触摸处理一概不碰。切回键盘（它不见了）/ 关掉：原值和原 frame 换回、解钉。切换时机：语音按钮 TouchUpInside（马上 + 0.3 秒）、
// 输入框 / 它的 hidden 变了（WCGPinOnHidden）、MMInputToolView layoutSubviews（照旧）。
static char kWCGInTalkSavedKey;   // 按住说话按钮上：@{bg, bw, so, f, imgs(NSMapTable 视图 → alpha), bgi(状态 → 图), al, cfg}
static char kWCGInTalkRefKey;     // 输入栏上：WCGWeakBox（现在处理着的按住说话按钮）
static char kWCGInVoiceTrigKey;   // 语音按钮上：WCGWeakBox（它的输入栏）
static UIView *WCGInTalkFind(UIView *tool, UIView *grow, NSArray *skip, UIView *voice) {
    UIView *best = nil;
    int bestScore = -1;
    CGFloat refY = voice ? [voice.superview convertPoint:voice.center toView:tool].y : NAN;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[tool, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 400) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != tool) {
            if (x.hidden || x.alpha < 0.01 || (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR26) || x == grow || [skip containsObject:x]) continue;
            if ([x isKindOfClass:[UIScrollView class]] || [x isKindOfClass:[UITextView class]]) continue;
            BOOL holder = grow && [grow isDescendantOfView:x];   // 包着输入框 / 按钮的容器不算，往里找
            for (UIView *k in skip) if (!holder && [k isDescendantOfView:x]) holder = YES;
            CGRect r = [x.superview convertRect:x.frame toView:tool];
            BOOL row = isnan(refY) ? YES : fabs(CGRectGetMidY(r) - refY) <= 24;
            if (!holder && row && r.size.width >= 100 && r.size.width <= tool.bounds.size.width - 60 && r.size.height >= 28 && r.size.height <= 64) {
                NSString *cn = NSStringFromClass([x class]);
                int sc = 0;
                for (NSString *k in @[@"Record", @"Voice", @"Talk", @"Speak", @"Hold"]) if ([cn rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) { sc += 2; break; }
                if ([x isKindOfClass:[UIButton class]]) {
                    NSString *t = nil;
                    @try { t = [(UIButton *)x titleForState:UIControlStateNormal] ?: ((UIButton *)x).titleLabel.text; } @catch (__unused NSException *ex) { t = nil; }
                    if ([t containsString:@"说话"] || [t containsString:@"说"]) sc += 3;
                }
                if (!sc) for (UIView *c in x.subviews) if ([c isKindOfClass:[UILabel class]] && [((UILabel *)c).text containsString:@"说话"]) { sc += 3; break; }
                if ([x isKindOfClass:[UIControl class]]) sc += 1;
                if (sc < 1) continue;   // 普通容器 / 装饰视图不算
                if (sc > bestScore || (sc == bestScore && r.size.width > best.bounds.size.width)) { best = x; bestScore = sc; }
                continue;   // 不进它里面
            }
        }
        if (d < 3) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    return best;
}
static void WCGInTalkStyle(UIView *t) {
    NSMutableDictionary *d = objc_getAssociatedObject(t, &kWCGInTalkSavedKey);
    UIButton *b = [t isKindOfClass:[UIButton class]] ? (UIButton *)t : nil;
    if (!d) {
        d = [NSMutableDictionary dictionary];
        d[@"bg"] = t.backgroundColor ?: [NSNull null];
        d[@"bw"] = @(t.layer.borderWidth); d[@"so"] = @(t.layer.shadowOpacity);
        d[@"f"] = [NSValue valueWithCGRect:t.frame];
        d[@"imgs"] = [NSMapTable weakToStrongObjectsMapTable];
        if (b) {
            NSMutableDictionary *bi = [NSMutableDictionary dictionary];
            for (NSNumber *st in @[@(UIControlStateNormal), @(UIControlStateHighlighted), @(UIControlStateSelected)]) { UIImage *im = [b backgroundImageForState:st.unsignedIntegerValue]; if (im) bi[st] = im; }
            d[@"bgi"] = bi;
            d[@"al"] = @(b.contentHorizontalAlignment);
            if (@available(iOS 15.0, *)) { if (b.configuration) d[@"cfg"] = b.configuration; }
        }
        objc_setAssociatedObject(t, &kWCGInTalkSavedKey, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // 0.1-2f 第 2 项：底色 / 背景图用锁（WCGPinClearBg：微信切换时再设白底 / 底图也设不上），切回文字模式也不解锁，只有关掉才换回
    if (!d[@"lock"]) d[@"lock"] = @(WCGPinClearBg(t, YES));
    if (![d[@"lock"] boolValue] && WCGColorVisible(t.backgroundColor)) t.backgroundColor = [UIColor clearColor];
    if (t.layer.borderWidth > 0) t.layer.borderWidth = 0;
    if (t.layer.shadowOpacity > 0) t.layer.shadowOpacity = 0;
    if (b) {
        if (![d[@"lock"] boolValue]) for (NSNumber *st in @[@(UIControlStateNormal), @(UIControlStateHighlighted), @(UIControlStateSelected)]) if ([b backgroundImageForState:st.unsignedIntegerValue]) [b setBackgroundImage:nil forState:st.unsignedIntegerValue];
        if (b.contentHorizontalAlignment != UIControlContentHorizontalAlignmentCenter) b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
        if (@available(iOS 15.0, *)) {
            UIButtonConfiguration *c = b.configuration;
            if (c && (WCGColorVisible(c.background.backgroundColor) || c.background.image || c.background.strokeWidth > 0)) {
                c = [c copy];
                c.background.backgroundColor = [UIColor clearColor]; c.background.image = nil; c.background.strokeWidth = 0;
                b.configuration = c;
            }
        }
    }
    // 铺满它的底（图片 / 有底色的普通视图）：图片 alpha 0、底色清；文字 / 按钮自己的 titleLabel / imageView 不碰
    NSMapTable *imgs = d[@"imgs"];
    CGSize z = t.bounds.size;
    UILabel *lab = nil;
    for (UIView *c in t.subviews) {
        if ([c isKindOfClass:[UILabel class]]) { if (!lab) lab = (UILabel *)c; continue; }
        if (b && (c == b.titleLabel || c == b.imageView)) continue;
        if (c.bounds.size.width < z.width * 0.8 || c.bounds.size.height < z.height * 0.6) continue;
        if ([c isKindOfClass:[UIImageView class]] || (!c.subviews.count && WCGColorVisible(c.backgroundColor))) {
            if (![imgs objectForKey:c]) [imgs setObject:@[@(c.alpha), c.backgroundColor ?: [NSNull null]] forKey:c];
            if (!WCGPinIsInvisible(c) && !WCGPinInvisible(c, YES) && c.alpha > 0.001) c.alpha = 0;   // 0.1-2f：钉成隐身（钉不了才 alpha 0）
        }
    }
    if (!b && lab) {   // 不是按钮：标签居中
        if (lab.textAlignment != NSTextAlignmentCenter) lab.textAlignment = NSTextAlignmentCenter;
        CGPoint c = CGPointMake(CGRectGetMidX(t.bounds), CGRectGetMidY(t.bounds));
        if (fabs(lab.center.x - c.x) > 0.5 || fabs(lab.center.y - c.y) > 0.5) lab.center = c;
    }
}
static void WCGInTalkRestore(UIView *tool) {
    WCGWeakBox *bx = objc_getAssociatedObject(tool, &kWCGInTalkRefKey);
    UIView *t = bx.view;
    objc_setAssociatedObject(tool, &kWCGInTalkRefKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!t) return;
    WCGPinFrame(t, 0, CGRectZero);
    WCGPinOnHidden(t, nil);
    NSDictionary *d = objc_getAssociatedObject(t, &kWCGInTalkSavedKey);
    if (!d) return;
    if ([d[@"lock"] boolValue]) WCGPinClearBg(t, NO);   // 0.1-2f：先解锁（换回微信最后想要的底色 / 底图）
    id bg = d[@"bg"];
    t.backgroundColor = [bg isKindOfClass:[UIColor class]] ? bg : nil;
    t.layer.borderWidth = [d[@"bw"] doubleValue]; t.layer.shadowOpacity = [d[@"so"] floatValue];
    t.frame = [d[@"f"] CGRectValue];
    if ([t isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)t;
        NSDictionary *bi = [d[@"lock"] boolValue] ? nil : d[@"bgi"];
        for (NSNumber *st in bi) [b setBackgroundImage:bi[st] forState:st.unsignedIntegerValue];
        b.contentHorizontalAlignment = (UIControlContentHorizontalAlignment)[d[@"al"] integerValue];
        if (@available(iOS 15.0, *)) { if (d[@"cfg"]) b.configuration = d[@"cfg"]; }
    }
    NSMapTable *imgs = d[@"imgs"];
    for (UIView *c in [[imgs keyEnumerator] allObjects]) { NSArray *v = [imgs objectForKey:c]; WCGPinInvisible(c, NO); c.alpha = [v[0] doubleValue]; }
    UIView *g = d[@"ga"] ? WCGInputGrowView(tool) : nil;
    if (g && [d[@"gv"] pointerValue] == (__bridge void *)g) g.alpha = [d[@"ga"] doubleValue];
    objc_setAssociatedObject(t, &kWCGInTalkSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [t setNeedsLayout];
    WCGDiagLog([NSString stringWithFormat:@"chat input voice restore (feature off) talk=%@", NSStringFromClass([t class])]);   // 0.1-2f：只在关掉 / 换了按钮时才走这里
}
@interface WCGInVoiceTrig : NSObject
+ (instancetype)shared;
@end
@implementation WCGInVoiceTrig
+ (instancetype)shared { static WCGInVoiceTrig *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [WCGInVoiceTrig new]; }); return t; }
- (void)tap:(UIView *)b {
    // 0.1-2e 第 1 项：不再 0.3 秒后再排（录屏里的跳就是它）：微信的点按处理先跑（它的 target 先加），这里紧跟着同步排一次，
    // 再在本轮 runloop 末尾（提交渲染前）补一次，按住说话的样式 / 位置在第一帧就是对的，不会先闪白底
    WCGWeakBox *bx = objc_getAssociatedObject(b, &kWCGInVoiceTrigKey);
    __weak UIView *wt = bx.view;
    UIView *t0 = wt;
    if (t0) { @try { WCGChatInputGlassApplyEx(t0, nil); } @catch (__unused NSException *e) {} }
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *t = wt; if (t) { @try { WCGChatInputGlassApplyEx(t, nil); } @catch (__unused NSException *e) {} } });
}
@end
// 0.1-2d 第 2 项：talk = 「按住 说话」按钮（语音模式）：胶囊高 48、竖直中心跟着它；它铺满胶囊去掉右边表情区（钉 X/Y/宽/高），输入框不动
// 0.1-2e 第 1 项：录屏：点语音 / 表情 / + 时图标跳、错位，面板弹出时胶囊和图标位置不对。改成：
//   • 只用按钮那一行自己的容器（表情按钮的父视图，通常是 InputToolContainerView）的 bounds 算，不经过窗口 / 整个输入栏坐标；
//     容器被微信挪（面板弹出 / 键盘）时我们的东西都是它的子视图，跟着一起动；
//   • 竖直中心：键盘模式单行时记下这一行的中心（kWCGInRowCYKey，容器坐标），语音模式 / 面板模式都用它，不再跟着按住说话的 frame 漂；
//   • 语音 / + 也钉中心（以前只在 layoutSubviews 里挪，微信布局之外 setFrame 回去 → 下一轮布局我们再挪 = 跳）；微信换图标（键盘↔语音、表情↔键盘）只换图，frame 不动；
//   • 都在 MMInputToolView layoutSubviews %orig 之后同一轮做；微信在动画块里布局时我们的改动也在同一个动画块里，一起动。
static char kWCGInRowCYKey;   // 输入栏上：@(这一行的竖直中心，行容器坐标)
static UIView *WCGInRowOf(UIView *tool, UIView *emoji) {
    UIView *r = emoji.superview;
    if (r && r != tool && r.bounds.size.width >= 300 && [r isDescendantOfView:tool]) return r;
    return tool;
}
static CGRect WCGInMsgLayout(UIView *tool, UIView *voice, UIView *emoji, UIView *plus, UIView *grow, UIView *talk) {
    UIView *fv = talk ?: grow;
    if (!fv.superview || !emoji.superview) return CGRectNull;
    UIView *R = WCGInRowOf(tool, emoji);   // 0.1-2e：行容器
    CGFloat W = R.bounds.size.width, side = 48, m = 10, gap = 8;
    CGRect g = [grow.superview convertRect:grow.frame toView:R];
    NSNumber *rc = objc_getAssociatedObject(tool, &kWCGInRowCYKey);
    if (!talk && g.size.height >= 20 && g.size.height <= 42) {   // 键盘模式单行：记这一行的中心
        CGFloat cy0 = CGRectGetMidY(g);
        if (!rc || fabs(rc.doubleValue - cy0) > 0.5) { rc = @(cy0); objc_setAssociatedObject(tool, &kWCGInRowCYKey, rc, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
    if (talk) {   // 语音模式：用记着的行中心（没有就用按住说话原 frame）
        NSDictionary *td = objc_getAssociatedObject(talk, &kWCGInTalkSavedKey);
        CGRect tf = td[@"f"] ? [talk.superview convertRect:[td[@"f"] CGRectValue] toView:R] : [talk.superview convertRect:talk.frame toView:R];
        CGFloat cy0 = rc ? rc.doubleValue : CGRectGetMidY(tf);
        g = CGRectMake(tf.origin.x, cy0 - 20, tf.size.width, 40);
    } else if (g.size.height < 20) return CGRectNull;
    CGFloat pillH = MAX(side, g.size.height + 8);
    CGFloat pillY = (g.size.height + 8 <= side) ? (rc && !talk && g.size.height <= 42 ? rc.doubleValue : CGRectGetMidY(g)) - side / 2.0 : g.origin.y - 4;
    CGFloat leftX = voice ? m + side + gap : m;
    CGFloat rightX = plus ? W - m - side - gap : W - m;
    if (rightX - leftX < 120) return CGRectNull;
    CGRect pill = CGRectMake(leftX, pillY, rightX - leftX, pillH);   // 行容器坐标
    CGFloat cy = CGRectGetMaxY(pill) - side / 2.0;   // 多行时按钮跟最后一行
    // 0.1-2e：语音 / + 钉中心（行容器坐标 → 各自父视图坐标）
    if (voice) { CGPoint c = [R convertPoint:CGPointMake(m + side / 2.0, cy) toView:voice.superview]; WCGInPinOrSet(tool, voice, kWCGPinCX | kWCGPinCY, CGRectMake(c.x, c.y, 0, 0)); }
    if (plus) { CGPoint c = [R convertPoint:CGPointMake(W - m - side / 2.0, cy) toView:plus.superview]; WCGInPinOrSet(tool, plus, kWCGPinCX | kWCGPinCY, CGRectMake(c.x, c.y, 0, 0)); }
    // 0.1-2d：表情右边离胶囊右边 10pt（钉住）
    CGFloat ew = MAX(20, emoji.bounds.size.width);
    CGPoint ec = [R convertPoint:CGPointMake(CGRectGetMaxX(pill) - 10 - ew / 2.0, cy) toView:emoji.superview];
    WCGInPinOrSet(tool, emoji, kWCGPinCX | kWCGPinCY, CGRectMake(ec.x, ec.y, 0, 0));
    CGRect pillT = [R convertRect:pill toView:tool];   // 返回值照旧是输入栏坐标（调用方再换到各自父视图）
    if (talk) {   // 0.1-2d 第 2 项：按住说话铺满胶囊（去掉表情区）
        CGRect tr = [R convertRect:CGRectMake(pill.origin.x, pill.origin.y, CGRectGetMaxX(pill) - 10 - ew - 4 - pill.origin.x, pill.size.height) toView:talk.superview];
        WCGInPinOrSet(tool, talk, kWCGPinX | kWCGPinY | kWCGPinW | kWCGPinH, tr);
        if (!(talk.frame.size.width == tr.size.width && talk.frame.size.height == tr.size.height)) WCGSetFrameIfNeeded(talk, tr);   // 钉不了：直接设
        return pillT;
    }
    // 输入框：左 = 胶囊左 + 10，右 = 表情左 − 4（字和听写麦克风不会跑到表情底下 / 胶囊外面；钉住 X 和宽）
    CGFloat gl = pill.origin.x + 10, gr = CGRectGetMaxX(pill) - 10 - ew - 4;
    CGRect ngs = [R convertRect:CGRectMake(gl, g.origin.y, gr - gl, g.size.height) toView:grow.superview];
    WCGInPinOrSet(tool, grow, kWCGPinX | kWCGPinW, ngs);
    WCGInTextInset(tool, grow, pillT);
    return pillT;
}
// ================= 0.1-2h 第 3 项：多行输入框自动长高 v2（tag 62「信息」排法）=================
// 0.1-2g 设备诊断 + 截图：`chat input msg-style … pill={{66, 870}, {308, 48}} grow={{76, 8}, {252, 40}} tv={{6, 5}, {246, 30}}`，
// 打 4 行字时字跑出 48pt 的胶囊外面，一行 `chat input grow lines=` 都没有（0.1-2g 那套等微信长 / 调 refreshHeight / 代理，全没发生）。
// 诊断证实 MMGrowTextView 有 measureHeight（d@:）、getTextViewHeight（d@:）、keepHeightWhenTextChange / setKeepHeightWhenTextChange:，
// 没有代理（del=-）。现在高度由我们自己定，不等微信：
//   • 量：文字视图 sizeThatFits（按当前、我们钉窄了的宽度）→ 行数 = (高 − 上下 inset) / 行高；measureHeight / getTextViewHeight 只记进诊断；
//   • 一行时记下微信的输入框高 / 文字视图 y、高（kWCGInG2OneKey，默认 40 / 5 / 30）；想要的输入框高 = clamp(一行高 + (min(行数,5) − 1) × 行高, 40, 一行高 + 4 × 行高)；
//     微信自己的高已经够了（引用条等更高）就不加；
//   • 加的量 d：按钮那一行的容器（InputToolContainerView，表情的父视图）往上长 d、底边不动；输入框 y 不变、高 = 一行高 + d；文字视图高跟着加 d；
//     胶囊 = 输入框高 + 8、按钮贴最后一行（WCGInMsgLayout 本来就按输入框 frame 算）；容器 / 输入框每次都按「微信的底 + d」重设（微信改回 = 以它的新值为底）；
//   • 超过 5 行：文字视图 scrollEnabled = YES，里面滚；没超过：内容偏移归零；
//   • keepHeightWhenTextChange 是 YES 就设 NO（诊断记原值）；
//   • 文字变化通知（UITextViewTextDidChangeNotification，文字视图）→ 整个输入栏重排一次；表格底部 inset 加 d（ChatGlass.xm 读 WCGInGrowExtra），
//     底部边缘模糊跟着胶囊（输入栏 / 表格 setNeedsLayout）。语音模式 / 不再是「信息」排法 / 关掉：还原。
// 诊断 `chat input grow v2 measure= getH= textH= lines= lineH= want= base= d= pill= bar= tv= kh=`（行数或 d 变了才记，1 秒最多一行）。
static char kWCGInG2OneKey;    // 输入栏上：@[一行时输入框高, 文字视图 y, 文字视图高]
static char kWCGInG2StKey;     // 输入栏上：NSMutableDictionary {d, rSet, rBase, row(weak box), gH, tH}
static char kWCGInG2ObsKey;    // 文字视图上：装过文字变化通知
static char kWCGInG2RowYKey;   // 0.1-4m-c 第 2 项：输入栏上：一行、我们没加高时按钮行容器在父视图里的 y（正常底位）
static int gWCGInShrinkLogN = 0;
static CGFloat WCGInG2Num(UIView *v, NSString *sn) {
    SEL s = NSSelectorFromString(sn);
    Method m = v ? class_getInstanceMethod([v class], s) : NULL;
    if (!m || strcmp(method_getTypeEncoding(m) ?: "", "d16@0:8") != 0) return -1;
    double r = -1;
    @try { r = ((double (*)(id, SEL))objc_msgSend)(v, s); } @catch (__unused NSException *e) { r = -1; }
    return r;
}
CGFloat WCGInGrowExtra(UIView *tool) {
    NSDictionary *st = tool ? objc_getAssociatedObject(tool, &kWCGInG2StKey) : nil;
    return [st[@"d"] doubleValue];
}
static void WCGInGrowRelayout(UIView *tool) {
    [tool setNeedsLayout];
    UIViewController *vc = WCGOwnerVCOf(tool);   // 0.1-2n：共用
    UITableView *tv = vc.isViewLoaded ? WCGFindTableView(vc.view) : nil;
    [tv setNeedsLayout];
}
// 还原我们加的高度（语音模式 / 退出「信息」排法 / 关掉）
static void WCGInGrowReset(UIView *tool, UIView *grow) {
    NSMutableDictionary *st = objc_getAssociatedObject(tool, &kWCGInG2StKey);
    if (!st) return;
    CGFloat d = [st[@"d"] doubleValue];
    WCGWeakBox *rb = st[@"row"];
    UIView *R = rb.view;
    if (R && st[@"rSet"] && CGRectEqualToRect(R.frame, [st[@"rSet"] CGRectValue])) R.frame = [st[@"rBase"] CGRectValue];
    if (R) { @try { WCGInHitExtUpdate(R, NO); } @catch (__unused NSException *e) {} }   // 0.1-2i 第 5 项：清触摸扩展标
    if (grow && d > 0.5) {
        CGRect gf = grow.frame;
        if (fabs(gf.size.height - [st[@"gH"] doubleValue]) < 0.5) { gf.size.height -= d; if (st[@"gY"]) gf.origin.y = [st[@"gY"] doubleValue]; grow.frame = gf; }
        UITextView *tv = WCGFindTextViewInView(grow);
        if (tv && fabs(tv.frame.size.height - [st[@"tH"] doubleValue]) < 0.5) { CGRect tf = tv.frame; tf.size.height -= d; tv.frame = tf; }
    }
    objc_setAssociatedObject(tool, &kWCGInG2StKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (d > 0.5) { WCGInGrowRelayout(tool); WCGDiagLog([NSString stringWithFormat:@"chat input grow v2 reset d=%.0f", d]); }
}
// ================= 0.1-2i 第 5 项：长高后输入栏点不到 =================
// 设备诊断 a7d78e91c04b：微信自己会长（base 40→57→77→98→118，我们只多加 d=3–4），但按钮行容器（InputToolContainerView）在父视图里
// 跑到负 y：`bar={{0, -92}, {440, 114}}`、`{{0, -128}, {440, 134}}`（barBase 是微信自己设的值），父视图高度没变 → 容器整个在父视图 bounds 外面，
// 输入框 / 语音 / 表情 / + 都点不到；`input audit … hit=EmoticonMessageCellView(OTHER)`：点按穿到消息表格。
// 改：① 微信已经长到位（想要 − 微信的高 ≤ 4）就不再加 d（d=0），只有微信没长才补；
//     ② 让触摸进得去：从容器的父视图往上，每个「容器（在它坐标里）不完全在它 bounds 里」的祖先打标 kWCGInHitExtKey，
//        给它的真实类（object_getClass，非 UI / _UI 开头的类；可能是 WCGPin_ 子类）装 pointInside:withEvent:：
//        原来的结果 NO 且打了标 → 点落在看得见、能交互的子视图里（打了标的子视图再往里看，≤ 4 层）就算 YES，
//        UIView 默认 hitTest 就会往下找到真正的按钮 / 输入框。祖先是 UIView 等系统类 → 不钩，诊断 chain= 里记 skip。
//     不去改微信容器 / 父视图的 frame（微信每轮自己重排，barBase 就是它设的负 y；改了只会和它来回打架）。
// 诊断 `chat input grow v3 bar=<容器在父视图里> super=<父视图类 frame> superBase=<第一次看到的父视图 frame> chain=<打标的祖先类:hooked|skip> hit=<窗口在输入框中心 hitTest 到的类>`（变了才记，1 秒最多一行）。
static char kWCGInHitExtKey;
static NSMutableDictionary<NSString *, NSValue *> *gWCGInHitExtOrig;
static BOOL WCGInHitExtContains(UIView *v, CGPoint p, int depth) {
    for (UIView *c in v.subviews) {
        if (c.hidden || c.alpha < 0.01 || !c.userInteractionEnabled) continue;
        CGPoint q = [v convertPoint:p toView:c];
        if (CGRectContainsPoint(c.bounds, q)) return YES;
        if (depth < 4 && objc_getAssociatedObject(c, &kWCGInHitExtKey) && WCGInHitExtContains(c, q, depth + 1)) return YES;
    }
    return NO;
}
static BOOL WCGInHitExtPointInside(UIView *self, SEL _cmd, CGPoint p, UIEvent *e) {
    IMP o = NULL;
    for (Class c = object_getClass(self); c && !o; c = class_getSuperclass(c)) { NSValue *v = gWCGInHitExtOrig[NSStringFromClass(c)]; if (v) o = (IMP)v.pointerValue; }
    BOOL r = o ? ((BOOL (*)(id, SEL, CGPoint, UIEvent *))o)(self, _cmd, p, e) : CGRectContainsPoint(self.bounds, p);
    if (r || !objc_getAssociatedObject(self, &kWCGInHitExtKey)) return r;
    return WCGInHitExtContains(self, p, 0);
}
// 装到一个类上（和已装的类有父子关系就不装，免得原 IMP 查表转圈）；返回 hooked / skip(原因)
static NSString *WCGInHitExtHook(Class c) {
    if (!gWCGInHitExtOrig) gWCGInHitExtOrig = [NSMutableDictionary dictionary];
    NSString *cn = NSStringFromClass(c);
    if (gWCGInHitExtOrig[cn]) return @"hooked";
    if ([cn hasPrefix:@"UI"] || [cn hasPrefix:@"_UI"]) return @"skip(system)";
    for (NSString *k in gWCGInHitExtOrig) { Class h = NSClassFromString(k); if (h && ([c isSubclassOfClass:h] || [h isSubclassOfClass:c])) return @"skip(related)"; }
    SEL sel = @selector(pointInside:withEvent:);
    Method m = class_getInstanceMethod(c, sel);
    if (!m || !strstr(method_getTypeEncoding(m) ?: "", "{CGPoint")) return @"skip(enc)";
    IMP orig = NULL;
    MSHookMessageEx(c, sel, (IMP)WCGInHitExtPointInside, &orig);
    if (!orig) return @"skip(hook)";
    gWCGInHitExtOrig[cn] = [NSValue valueWithPointer:(const void *)orig];
    return @"hooked";
}
// 容器 R 往上：不完全装得下 R 的祖先打标 + 装钩子；装得下的祖先清标。返回 chain 诊断串
static NSString *WCGInHitExtUpdate(UIView *R, BOOL on) {
    NSMutableArray *ch = [NSMutableArray array];
    int n = 0;
    for (UIView *a = R.superview; a && n < 6; a = a.superview, n++) {
        CGRect rr = [R convertRect:R.bounds toView:a];
        BOOL out = on && !CGRectContainsRect(CGRectInset(a.bounds, -0.5, -0.5), rr);
        BOOL had = objc_getAssociatedObject(a, &kWCGInHitExtKey) != nil;
        if (out) {
            if (!had) objc_setAssociatedObject(a, &kWCGInHitExtKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [ch addObject:[NSString stringWithFormat:@"%@:%@", NSStringFromClass(object_getClass(a)), WCGInHitExtHook(object_getClass(a))]];
        } else {
            if (had) objc_setAssociatedObject(a, &kWCGInHitExtKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (on) break;   // 装得下：再往上的祖先也装得下这块（窗口 / 聊天页视图）
        }
    }
    return ch.count ? [ch componentsJoinedByString:@","] : @"-";
}
// 0.1-2k 第 1 项：诊断 2a9306308461 `chat input grow v3 … super=InputToolContainerView{{0,514},{440,442}} chain=- hit=UIImageView(OTHER)` 三次都紧跟 `emoji lp fire`：
// 那是长按表情无感打开时我们盖在聊天页上、故意挡触摸的截图（gWCGEmojiQuietCover），诊断现在写 hit=UIImageView(cover)。
// 另外加一层保险：输入栏容器（R 的父视图，诊断证实是 InputToolContainerView）的真实类装 hitTest:withEvent:（MSHookMessageEx，一个类一次，非 UI/_UI 开头），
// 原结果是没挂手势的 UIImageView（背景图）且点在输入栏里 → 改问输入栏自己 hitTest，拿到的不是这种背景图就用它（我们的按钮 / MMTextView 优先）；
// 聊天页液态玻璃关着、容器没打标（kWCGInContToolKey 记着它的输入栏）一律原样返回。
static char kWCGInContToolKey;
static IMP gWCGInContHitOrig = NULL;
static NSString *gWCGInContHitCls = nil;
static BOOL WCGInIsBgImage(UIView *v) { return [v isKindOfClass:[UIImageView class]] && !v.gestureRecognizers.count && !v.subviews.count; }
static UIView *WCGInContHitTest(UIView *self, SEL _cmd, CGPoint p, UIEvent *e) {
    UIView *r = gWCGInContHitOrig ? ((UIView *(*)(id, SEL, CGPoint, UIEvent *))gWCGInContHitOrig)(self, _cmd, p, e) : nil;
    if (r && e && e.type == UIEventTypeTouches) {   // 0.1-4m-e 第 1 项：底栏手势触摸路径（只核对 / 重装手势，不改命中结果）
        @try { WCGWeakBox *tb0 = objc_getAssociatedObject(self, &kWCGInContToolKey); UIView *t0 = tb0.view ?: WCGInputToolOfView(self); if (t0) WCGBottomTouchHeal(t0, r, @"conthit"); } @catch (__unused NSException *x) {}
    }
    if (!r || !WCGInIsBgImage(r) || !WCGChatGlassEnabled()) return r;
    WCGWeakBox *tb = objc_getAssociatedObject(self, &kWCGInContToolKey);
    UIView *tool = tb.view;
    if (!tool || !tool.window || tool.hidden || ![tool isDescendantOfView:self] || WCGEmojiQuietCoverIs(r)) return r;
    CGPoint q = [self convertPoint:p toView:tool];
    if (!CGRectContainsPoint(tool.bounds, q)) return r;
    UIView *t = [tool hitTest:q withEvent:e];
    if (t && t != r && !WCGInIsBgImage(t)) {
        static int n = 0;
        if (n < 3) { n++; WCGDiagLog([NSString stringWithFormat:@"chat input hit fwd from=%@ to=%@", NSStringFromClass([r class]), NSStringFromClass([t class])]); }
        return t;
    }
    return r;
}
static void WCGInContHitInstall(UIView *S, UIView *tool) {
    if (!S || !tool) return;
    WCGWeakBox *tb = objc_getAssociatedObject(S, &kWCGInContToolKey);
    if (tb.view != tool) { WCGWeakBox *nb = [WCGWeakBox new]; nb.view = tool; objc_setAssociatedObject(S, &kWCGInContToolKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (gWCGInContHitCls) return;   // 只装一个类（诊断证实只有 InputToolContainerView）
    Class c = object_getClass(S);
    NSString *cn = NSStringFromClass(c);
    if ([cn hasPrefix:@"UI"] || [cn hasPrefix:@"_UI"] || [cn hasPrefix:@"WCGPin_"]) return;
    Method m = class_getInstanceMethod(c, @selector(hitTest:withEvent:));
    if (!m || !strstr(method_getTypeEncoding(m) ?: "", "{CGPoint")) return;
    IMP orig = NULL;
    MSHookMessageEx(c, @selector(hitTest:withEvent:), (IMP)WCGInContHitTest, &orig);
    if (!orig) return;
    gWCGInContHitOrig = orig;
    gWCGInContHitCls = cn;
    WCGDiagLog([NSString stringWithFormat:@"chat input hit hook cls=%@", cn]);
}
// 文字模式、「信息」排法、WCGInMsgLayout 之前调：定输入框 / 容器 / 文字视图的高
static void WCGInGrowV2(UIView *tool, UIView *grow, UIView *emoji) {
    UITextView *tv = grow ? WCGFindTextViewInView(grow) : nil;
    UIView *R = emoji ? WCGInRowOf(tool, emoji) : nil;
    if (!tv || !R || R == tool || tv.bounds.size.width < 40 || !tool.window) return;
    if (!objc_getAssociatedObject(tv, &kWCGInG2ObsKey)) {   // 打字时微信不一定重排输入栏：自己排
        objc_setAssociatedObject(tv, &kWCGInG2ObsKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *wtool = tool;
        [[NSNotificationCenter defaultCenter] addObserverForName:UITextViewTextDidChangeNotification object:tv queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *n) {
            UIView *t = wtool;
            if (t && t.window && WCGChatGlassEnabled()) WCGChatInputGlassApplyEx(t, nil);
        }];
    }
    NSString *kh = @"-";
    if ([grow respondsToSelector:NSSelectorFromString(@"keepHeightWhenTextChange")] && [grow respondsToSelector:NSSelectorFromString(@"setKeepHeightWhenTextChange:")]) {
        BOOL k0 = ((BOOL (*)(id, SEL))objc_msgSend)(grow, NSSelectorFromString(@"keepHeightWhenTextChange"));
        kh = k0 ? @"1->0" : @"0";
        if (k0) ((void (*)(id, SEL, BOOL))objc_msgSend)(grow, NSSelectorFromString(@"setKeepHeightWhenTextChange:"), NO);
    }
    NSMutableDictionary *st = objc_getAssociatedObject(tool, &kWCGInG2StKey);
    if (!st) { st = [NSMutableDictionary dictionary]; objc_setAssociatedObject(tool, &kWCGInG2StKey, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    CGFloat dOld = [st[@"d"] doubleValue];
    // 微信的底：现在的值是我们设的 → 用记着的底；不是 → 微信改过，以现在的为底
    CGRect curR = R.frame;
    WCGWeakBox *rb = st[@"row"];
    BOOL rSame = rb.view == R && st[@"rSet"] && st[@"rBase"];
    CGRect rSetOld = rSame ? [st[@"rSet"] CGRectValue] : CGRectZero;
    BOOL rOurs = rSame && CGRectEqualToRect(curR, rSetOld);
    CGRect rBase = rOurs ? [st[@"rBase"] CGRectValue] : curR;
    // 0.1-4m-c 第 2 项：设备诊断 cc9cb6fe3f51 发完多行字 `chat input grow v3 bar={{0, -26}, …}` 一直 y=-26，`inputbar relayout h=179->118->98->77->57->40`：
    //   微信改高时沿用了我们上移过的 y，我们又把它当成微信的底 → 上移量留在那里，缩回一行后整行高 26pt。
    //   微信只改了尺寸、y 还是我们设的 → 底的 y 用我们记着的（去掉我们的上移）；下面再按一行时的正常 y 兜底。
    NSString *yWhy = rOurs ? @"ours" : @"wechat";
    if (!rOurs && rSame && fabs(curR.origin.y - rSetOld.origin.y) < 0.5) { rBase.origin.y = [st[@"rBase"] CGRectValue].origin.y; yWhy = @"undo"; }
    CGFloat gCur = grow.frame.size.height, tCur = tv.frame.size.height;
    BOOL gOurs = st[@"gH"] && fabs(gCur - [st[@"gH"] doubleValue]) < 0.5;
    CGFloat gBase = gOurs ? gCur - dOld : gCur;
    BOOL tOurs = st[@"tH"] && fabs(tCur - [st[@"tH"] doubleValue]) < 0.5;
    CGFloat lineH = tv.font.lineHeight > 1 ? tv.font.lineHeight : 20;
    UIEdgeInsets in = tv.textContainerInset;
    CGFloat pad = in.top + in.bottom;
    CGFloat textH = ceil([tv sizeThatFits:CGSizeMake(tv.bounds.size.width, CGFLOAT_MAX)].height);
    int lines = MAX(1, (int)lround((textH - pad) / lineH));
    NSArray *one = objc_getAssociatedObject(tool, &kWCGInG2OneKey);
    if (lines <= 1 && dOld < 0.5 && gBase >= 30 && gBase <= 48) {   // 一行、我们没加：记微信的一行高
        CGFloat ty = [tv.superview convertPoint:tv.frame.origin toView:grow].y;
        NSArray *n1 = @[@(gBase), @(ty), @(tOurs ? tCur - dOld : tCur)];
        if (![one isEqualToArray:n1]) { one = n1; objc_setAssociatedObject(tool, &kWCGInG2OneKey, one, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
    CGFloat oneH = one ? [one[0] doubleValue] : 40, oneTY = one ? [one[1] doubleValue] : 5, oneTH = one ? [one[2] doubleValue] : 30;
    BOOL over = lines > 5;
    CGFloat want = oneH + (MIN(lines, 5) - 1) * lineH;
    want = round(MAX(40, MIN(want, oneH + 4 * lineH)));
    CGFloat d = MAX(0, want - gBase);
    if (d <= 4.5) d = 0;   // 0.1-2i 第 5 项：微信自己长到位了（差 ≤ 4）就不再加
    // 0.1-4m-c 第 2 项：回到一行（微信的输入框高 ≈ 一行高）= 上移 0、按钮行回正常底位（一行时记下的 y；没记过且是负的 = 0）
    {
        BOOL oneLine = lines <= 1 && fabs(gBase - oneH) <= 4;
        NSNumber *oneY = objc_getAssociatedObject(tool, &kWCGInG2RowYKey);
        if (oneLine && d < 0.5 && dOld < 0.5 && rBase.origin.y > -0.5 && (!oneY || fabs(oneY.doubleValue - rBase.origin.y) > 0.5)) {
            oneY = @(rBase.origin.y);
            objc_setAssociatedObject(tool, &kWCGInG2RowYKey, oneY, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CGFloat normY = oneY ? oneY.doubleValue : 0;
        if (d > 0.5 || dOld > 0.5) st[@"taint"] = @YES;   // 我们上移过：之后微信的 y 可能沿用了我们的上移（引用条等微信自己的负 y 没上移过就不碰）
        if (oneLine && d < 0.5 && [st[@"taint"] boolValue]) {
            if (fabs(rBase.origin.y - normY) > 0.5 && (oneY || rBase.origin.y < -0.5)) { rBase.origin.y = normY; yWhy = @"one"; }
            [st removeObjectForKey:@"taint"];
        }
        CGFloat gLast = st[@"gLast"] ? [st[@"gLast"] doubleValue] : gCur;
        BOOL shrink = gCur < gLast - 0.5;
        st[@"gLast"] = @(gCur);
        if ((shrink || [yWhy isEqualToString:@"one"]) && gWCGInShrinkLogN < 20) {
            gWCGInShrinkLogN++;
            WCGDiagLog([NSString stringWithFormat:@"inputbar shrink h=%.0f->%.0f bar=%.0f,%.0f->%.0f,%.0f d=%.0f why=%@", gLast, gCur, curR.origin.y, curR.size.height, rBase.origin.y - d, rBase.size.height + d, d, yWhy]);
        }
    }
    // 容器往上长 d（底边不动）
    CGRect wantR = CGRectMake(rBase.origin.x, rBase.origin.y - d, rBase.size.width, rBase.size.height + d);
    if (!CGRectEqualToRect(R.frame, wantR)) R.frame = wantR;
    WCGWeakBox *nb = [WCGWeakBox new]; nb.view = R;
    st[@"row"] = nb; st[@"rSet"] = [NSValue valueWithCGRect:R.frame]; st[@"rBase"] = [NSValue valueWithCGRect:rBase];
    // 输入框：y = 我们没加时微信的 y（容器整体往上长了 d，容器坐标里的 y 不变 = 底边跟着容器底边不动；微信按容器底边重排把它往下挪了也拉回来），高 = 底 + d
    CGRect gf = grow.frame;
    if (dOld < 0.5 || !st[@"gY"]) st[@"gY"] = @(gf.origin.y);
    CGFloat gy0 = [st[@"gY"] doubleValue];
    if (fabs(gf.size.height - (gBase + d)) > 0.5 || (d > 0.5 && fabs(gf.origin.y - gy0) > 0.5)) { gf.size.height = gBase + d; if (d > 0.5) gf.origin.y = gy0; grow.frame = gf; }
    st[@"gH"] = @(grow.frame.size.height);
    // 文字视图：y = 一行时的 y，高 = 一行时的高 + (输入框高 − 一行输入框高)
    CGFloat tWant = MAX(oneTH, oneTH + (grow.frame.size.height - oneH));
    CGRect tf = tv.frame;
    CGFloat tyNow = [tv.superview convertPoint:tf.origin toView:grow].y;
    if (lines > 1 || d > 0.5 || dOld > 0.5) {
        BOOL ch = NO;
        if (fabs(tf.size.height - tWant) > 0.5) { tf.size.height = tWant; ch = YES; }
        if (tv.superview == grow && fabs(tyNow - oneTY) > 0.5) { tf.origin.y = oneTY; ch = YES; }
        if (ch) tv.frame = tf;
    }
    st[@"tH"] = @(tv.frame.size.height);
    if (over) { if (!tv.scrollEnabled) tv.scrollEnabled = YES; }
    else if (tv.contentOffset.y > 0.5 && textH <= tv.bounds.size.height + 0.5) tv.contentOffset = CGPointZero;
    st[@"d"] = @(d);
    if (fabs(d - dOld) > 0.5) WCGInGrowRelayout(tool);
    // 0.1-2i 第 5 项：容器跑出父视图时让触摸进得去 + 诊断
    NSString *chain = @"-";
    @try { chain = WCGInHitExtUpdate(R, YES); } @catch (__unused NSException *e) { chain = @"exc"; }
    {
        UIView *S = R.superview;
        if (S && !st[@"sBase"]) st[@"sBase"] = [NSValue valueWithCGRect:S.frame];
        CGPoint gc = [grow convertPoint:CGPointMake(CGRectGetMidX(grow.bounds), CGRectGetMidY(grow.bounds)) toView:nil];
        UIView *hv = [tool.window hitTest:gc withEvent:nil];
        @try { WCGInContHitInstall(S, tool); } @catch (__unused NSException *e) {}   // 0.1-2k 第 1 项
        NSString *hit = WCGEmojiQuietCoverIs(hv) ? @"UIImageView(cover)" : hv ? ([hv isDescendantOfView:tool] ? [NSString stringWithFormat:@"%@(in)", NSStringFromClass([hv class])] : [NSString stringWithFormat:@"%@(OTHER)", NSStringFromClass([hv class])]) : @"nil";
        NSString *l3 = [NSString stringWithFormat:@"chat input grow v3 bar=%@ super=%@%@ superBase=%@ chain=%@ hit=%@ d=%.0f", NSStringFromCGRect(R.frame), S ? NSStringFromClass([S class]) : @"-", S ? NSStringFromCGRect(S.frame) : @"",
            st[@"sBase"] ? NSStringFromCGRect([st[@"sBase"] CGRectValue]) : @"-", chain, hit, d];
        static NSString *last3 = nil; static CFTimeInterval lastT3 = 0;
        CFTimeInterval n3 = CACurrentMediaTime();
        if (![l3 isEqualToString:last3 ?: @""] && n3 - lastT3 > 1) { last3 = l3; lastT3 = n3; WCGDiagLog(l3); }
    }
    // 诊断：行数或 d 变了才记，1 秒最多一行
    static int lastLines = -1; static CGFloat lastD = -1; static CFTimeInterval lastT = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if ((lines != lastLines || fabs(d - lastD) > 0.5) && now - lastT > 1) {
        lastLines = lines; lastD = d; lastT = now;
        WCGDiagLog([NSString stringWithFormat:@"chat input grow v2 measure=%.1f getH=%.1f textH=%.0f lines=%d%@ lineH=%.1f want=%.0f base=%.0f one=%.0f/%.0f/%.0f d=%.0f pill=%.0f bar=%@ barBase=%@ tv=%@ kh=%@",
            WCGInG2Num(grow, @"measureHeight"), WCGInG2Num(grow, @"getTextViewHeight"), textH, lines, over ? @"+scroll" : @"", lineH, want, gBase, oneH, oneTY, oneTH, d, grow.frame.size.height + 8,
            NSStringFromCGRect(R.frame), NSStringFromCGRect(rBase), NSStringFromCGRect(tv.frame), kh]);
    }
}
// ================= 0.1-2k 第 1 项：「⤢」全屏输入按钮（多行时微信放在输入框左边、语音上面）=================
// 截图 IMG_2894：多行时输入框左边、语音按钮上面有个小「⤢」（约 x24 y530pt），没有玻璃。类名没核对过 → 按位置找：
// 输入栏下 ≤ 4 层（不进输入框 / 滚动视图 / 我们的 9431–9480）、看得见、能交互，是 UIControl 或挂着手势、或类名含 Button；宽高 12–48；
// 中心在输入框左边（窗口 x < 输入框左边），不是语音 / 表情 / +、也不是包着它们的容器；中心比语音中心高 ≥ 8pt（语音不在 = 在输入框竖直范围里）。
// 取 UIControl 优先、再取最靠上的。找到：后面垫一个 32pt 圆玻璃（tag 9475，和语音 / + 同一个 WCGInputGlassBehind，跟着它的 hidden / alpha），
// UIButton 自己的底色清掉，按下动画同语音（按钮 + 玻璃一起缩）；动作是微信自己的（我们不碰 target / 手势）。
// 上次的「⤢」这次找不到（微信藏了 / 单行）：它的玻璃跟着藏。诊断（一次性）：`chat input expand cls= frame= ctl= grs= via=`；
// 多行（输入框高 ≥ 60）还找不到：`chat input expand none left=<输入框左边的视图 类 frame ctl grs>`（一次）
static char kWCGInExpandRefKey;   // 输入栏上：WCGWeakBox（上次认到的「⤢」）
static BOOL WCGInExpandLooksTappable(UIView *c) {
    if ([c isKindOfClass:[UIControl class]]) return ((UIControl *)c).enabled;
    if (c.gestureRecognizers.count) return YES;
    return WCGClassNameHas([c class], @"Button", 0);
}
static void WCGInExpandApply(UIView *tool, UIView *grow, UIView *voice, UIView *emoji, UIView *plus, NSMapTable *m) {
    WCGWeakBox *ob = objc_getAssociatedObject(tool, &kWCGInExpandRefKey);
    UIView *last = ob.view;
    UIView *found = nil;
    if (grow && grow.window && !grow.hidden) {
        CGRect gw = [grow convertRect:grow.bounds toView:nil];
        CGFloat vcy = voice ? CGRectGetMidY([voice convertRect:voice.bounds toView:nil]) : CGFLOAT_MAX;
        NSMutableArray *st = [NSMutableArray arrayWithObject:@[tool, @0]];
        NSMutableString *left = nil;
        BOOL multi = grow.bounds.size.height >= 60;
        static BOOL loggedNone = NO, loggedHit = NO;
        if (multi && !loggedNone) left = [NSMutableString string];
        int gd = 0, bestCtl = -1; CGFloat bestY = CGFLOAT_MAX;
        while (st.count && gd++ < 300) {
            NSArray *e = st.lastObject; [st removeLastObject];
            UIView *x = e[0]; int d = [e[1] intValue];
            for (UIView *c in x.subviews) {
                if (c.hidden || c.alpha < 0.01 || c == grow || [c isKindOfClass:[UIScrollView class]]) continue;
                if (c.tag >= kWCGTagSkipLo && c.tag <= kWCGTagSkipHiR26) continue;
                CGRect cw = [c convertRect:c.bounds toView:nil];
                CGFloat cx = CGRectGetMidX(cw), cy = CGRectGetMidY(cw);
                CGSize z = c.bounds.size;
                BOOL isBtn = c == voice || c == emoji || c == plus;
                BOOL container = (voice && [voice isDescendantOfView:c]) || (emoji && [emoji isDescendantOfView:c]) || (plus && [plus isDescendantOfView:c]);
                if (left && cx < gw.origin.x && z.width <= 80 && left.length < 900)
                    [left appendFormat:@"%@%@%@ ctl=%d grs=%lu ui=%d;", left.length ? @" " : @"", NSStringFromClass([c class]), NSStringFromCGRect(cw), [c isKindOfClass:[UIControl class]], (unsigned long)c.gestureRecognizers.count, c.userInteractionEnabled];
                if (!isBtn && !container && c.userInteractionEnabled && z.width >= 12 && z.width <= 48 && z.height >= 12 && z.height <= 48 && cx < gw.origin.x &&
                    (voice ? cy < vcy - 8 : (cy >= gw.origin.y && cy <= CGRectGetMaxY(gw))) && WCGInExpandLooksTappable(c)) {
                    int ctl = [c isKindOfClass:[UIControl class]] ? 1 : 0;
                    if (ctl > bestCtl || (ctl == bestCtl && cy < bestY)) { found = c; bestCtl = ctl; bestY = cy; }
                    continue;
                }
                if (d < 4 && !isBtn) [st addObject:@[c, @(d + 1)]];
            }
        }
        if (found && !loggedHit) {
            loggedHit = YES;
            NSMutableArray *gn = [NSMutableArray array];
            for (UIGestureRecognizer *g in found.gestureRecognizers) [gn addObject:NSStringFromClass([g class])];
            NSString *acts = @"-";
            if ([found isKindOfClass:[UIControl class]]) { NSMutableArray *a = [NSMutableArray array]; for (id t in [(UIControl *)found allTargets]) for (NSString *sn in [(UIControl *)found actionsForTarget:t forControlEvent:UIControlEventTouchUpInside] ?: @[]) [a addObject:[NSString stringWithFormat:@"%@.%@", NSStringFromClass([t class]), sn]]; if (a.count) acts = [a componentsJoinedByString:@","]; }
            WCGDiagLog([NSString stringWithFormat:@"chat input expand cls=%@ frame=%@ win=%@ super=%@ ctl=%d grs=%@ acts=%@", NSStringFromClass([found class]), NSStringFromCGRect(found.frame), NSStringFromCGRect([found convertRect:found.bounds toView:nil]),
                NSStringFromClass([found.superview class]), [found isKindOfClass:[UIControl class]], gn.count ? [gn componentsJoinedByString:@","] : @"-", acts]);
        }
        if (!found && left && !loggedNone) { loggedNone = YES; WCGDiagLog([NSString stringWithFormat:@"chat input expand none growH=%.0f left=%@", grow.bounds.size.height, left.length ? left : @"-"]); }
    }
    if (last && last != found) {   // 上次的不是这次的：它的玻璃藏起来（还在就留着对象，下次认回来复用）
        UIView *og = objc_getAssociatedObject(last, &kWCGInGlassKey);
        if (og.tag == kWCGTagInputExpandGlass && !og.hidden) og.hidden = YES;
    }
    if (!found) { if (last && (!last.window || last.hidden || last.alpha < 0.01)) objc_setAssociatedObject(tool, &kWCGInExpandRefKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    WCGWeakBox *nb = [WCGWeakBox new]; nb.view = found;
    objc_setAssociatedObject(tool, &kWCGInExpandRefKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat side = 32;
    CGRect fr = CGRectMake(CGRectGetMidX(found.frame) - side / 2.0, CGRectGetMidY(found.frame) - side / 2.0, side, side);
    if (CGAffineTransformIsIdentity(found.transform)) fr = CGRectMake(found.center.x - side / 2.0, found.center.y - side / 2.0, side, side);
    UIView *og = objc_getAssociatedObject(found, &kWCGInGlassKey);
    if (og && og.tag != kWCGTagInputExpandGlass) { [og removeFromSuperview]; objc_setAssociatedObject(found, &kWCGInGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    UIView *gv = WCGInputGlassBehind(tool, found, kWCGTagInputExpandGlass, fr, side / 2.0);
    WCGPressAnimAttach(found, gv ? @[found, gv] : @[found]);
    if ([found isKindOfClass:[UIButton class]] && WCGColorVisible(found.backgroundColor)) WCGInGlassClearBg(found, m);
}
static void WCGChatInputGlassApply(UIView *tool) { WCGChatInputGlassApplyEx(tool, nil); }
static int gWCGInApplyDepth = 0;   // 0.1-2e：hidden 回调改成同步后防重入
static void WCGChatInputGlassApplyEx0(UIView *tool, NSString *forcedGate);
// 0.1-4g 第 5 项：语音 / 表情 / ⊕（微信 UIButton）按下不再变灰：高亮图 = 普通图、选中+高亮图 = 选中图，高亮背景图 = 对应状态的背景图，不自动压暗；
//   微信换图（切语音 / 键盘）后下一次布局再对齐（只在不一样时设）。一次性 `input btn hl dump` 记改之前每个状态的图尺寸。
static NSString *WCGInImgSz(UIImage *i) { return i ? [NSString stringWithFormat:@"%.0fx%.0f", i.size.width, i.size.height] : @"-"; }
static void WCGInBtnNoHL(UIButton *b) {
    static int dumped = 0;
    static char kDumpKey;
    if (dumped < 3 && !objc_getAssociatedObject(b, &kDumpKey)) {
        objc_setAssociatedObject(b, &kDumpKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        dumped++;
        UIControlState sh = UIControlStateSelected | UIControlStateHighlighted;
        WCGDiagLog([NSString stringWithFormat:@"input btn hl dump cls=%@ frame=%@ img n=%@ h=%@ s=%@ sh=%@ bg n=%@ h=%@ s=%@ sh=%@ sel=%d", NSStringFromClass(object_getClass(b)), NSStringFromCGRect(b.frame),
            WCGInImgSz([b imageForState:UIControlStateNormal]), WCGInImgSz([b imageForState:UIControlStateHighlighted]), WCGInImgSz([b imageForState:UIControlStateSelected]), WCGInImgSz([b imageForState:sh]),
            WCGInImgSz([b backgroundImageForState:UIControlStateNormal]), WCGInImgSz([b backgroundImageForState:UIControlStateHighlighted]), WCGInImgSz([b backgroundImageForState:UIControlStateSelected]), WCGInImgSz([b backgroundImageForState:sh]), b.selected]);
    }
    UIControlState sh = UIControlStateSelected | UIControlStateHighlighted;
    UIImage *n = [b imageForState:UIControlStateNormal], *sel = [b imageForState:UIControlStateSelected];
    int ch = 0;
    if (n && [b imageForState:UIControlStateHighlighted] != n) { [b setImage:n forState:UIControlStateHighlighted]; ch++; }
    if (sel && [b imageForState:sh] != sel) { [b setImage:sel forState:sh]; ch++; }
    UIImage *bn = [b backgroundImageForState:UIControlStateNormal], *bs = [b backgroundImageForState:UIControlStateSelected];
    if ([b backgroundImageForState:UIControlStateHighlighted] != bn) { [b setBackgroundImage:bn forState:UIControlStateHighlighted]; ch++; }
    if ([b backgroundImageForState:sh] != (bs ?: bn)) { [b setBackgroundImage:(bs ?: bn) forState:sh]; ch++; }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if (b.adjustsImageWhenHighlighted) { b.adjustsImageWhenHighlighted = NO; ch++; }
#pragma clang diagnostic pop
    if (ch) WCGDiagOnChange([NSString stringWithFormat:@"input btn hl applied cls=%@", NSStringFromClass(object_getClass(b))], nil);
}
void WCGChatInputGlassApplyEx(UIView *tool, NSString *forcedGate) {
    if (!tool || gWCGInApplyDepth > 0) return;
    gWCGInApplyDepth++;
    @try { WCGChatInputGlassApplyEx0(tool, forcedGate); } @catch (__unused NSException *e) {}
    @try { UIView *ctr = objc_getAssociatedObject(tool, &kWCGInCtrKey); if (ctr.superview) WCGGlassCtrTuneSpacing(ctr, @"bottom"); } @catch (__unused NSException *e) {}   // 0.1-4j 第 4 项
    gWCGInApplyDepth--;
}
static char kWCGInEmojiRefKey;   // 0.1-4o 第 2 项：输入栏上：上次认到的表情按钮（WCGWeakBox）
static void WCGChatInputGlassApplyEx0(UIView *tool, NSString *forcedGate) {
    if (!tool) return;
    NSString *gate = nil;
    if (WCGChatInputLiveEmbed(tool)) gate = forcedGate ?: (WCGChatInputGate(tool) ?: @"content");   // r27：forced 也要先过核对
    else if (WCGChatGlassWantsTool(tool)) gate = @"chatglass";   // 0.1-0：聊天页液态玻璃（开关 tag 62）：普通聊天页同一套按钮圆玻璃 + 输入框胶囊
    if (!gate) { if (WCGChatInputGlassIsOn(tool)) WCGChatInputGlassOff(tool); return; }
    objc_setAssociatedObject(tool, &kWCGInGlassTouchedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMapTable *m = WCGInGlassSaved(tool);
    UIView *grow = WCGInputGrowView(tool);
    // r26：按钮按位置认：最左 = 语音，最右 = +（MMUIButton，r21 的 WCGPlusFind），+ 左边那个 = 表情。不只看尺寸。
    // 候选：输入栏下 1–3 层、看得见、能点的控件（我们的 9431–9480、输入框里面的不算），高 20–60、宽 ≤ 70，和输入框同一行（中线落在输入栏下半 / 输入框高度范围里）
    NSUInteger nb = 0;
    NSMutableArray *cands = [NSMutableArray array];
    NSMutableArray *bst = [NSMutableArray arrayWithObject:@[tool, @0]];
    int bgd = 0;
    while (bst.count && bgd++ < 200) {
        NSArray *e = bst.lastObject; [bst removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in x.subviews) {
            if (c.hidden || c.alpha < 0.01 || (c.tag >= kWCGTagSkipLo && c.tag <= kWCGTagSkipHiR26) || c == grow || (grow && [c isDescendantOfView:grow])) continue;
            if ([c isKindOfClass:[UIControl class]] && ![c isKindOfClass:[UITextField class]]) {
                CGSize z = c.bounds.size;
                if (z.height >= 20 && z.height <= 60 && z.width >= 20 && z.width <= 70 && c.userInteractionEnabled) [cands addObject:c];
                continue;
            }
            if (d < 2 && ![c isKindOfClass:[UIScrollView class]]) [bst addObject:@[c, @(d + 1)]];
        }
    }
    for (UIView *c in WCGInAdopted(tool, NO).allObjects) {   // 0.1-4g：挪进容器玻璃里的按钮（容器在跳过区间里，上面扫不到）
        if (c.window && !c.hidden && c.alpha >= 0.01 && [c isDescendantOfView:tool] && ![cands containsObject:c]) [cands addObject:c];
    }
    CGRect growR = grow ? [grow.superview convertRect:grow.frame toView:tool] : CGRectNull;
    NSMutableArray *row = [NSMutableArray array];
    for (UIView *c in cands) {
        CGRect r = [c.superview convertRect:c.frame toView:tool];
        BOOL sameRow = CGRectIsNull(growR) ? (CGRectGetMidY(r) >= tool.bounds.size.height * 0.3) : (CGRectGetMidY(r) >= growR.origin.y - 8 && CGRectGetMidY(r) <= CGRectGetMaxY(growR) + 8);
        if (sameRow) [row addObject:c];
    }
    NSString *pvia = nil;
    UIView *plus = WCGPlusFind(tool, &pvia);
    if (plus && (plus.hidden || !plus.superview || (grow && [plus isDescendantOfView:grow]))) plus = nil;
    if (plus && ![row containsObject:plus]) [row addObject:plus];   // + 的点按宿主不一定是 UIControl
    [row sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat ax = [a.superview convertPoint:a.center toView:tool].x, bx = [b.superview convertPoint:b.center toView:tool].x;
        return ax < bx ? NSOrderedAscending : (ax > bx ? NSOrderedDescending : NSOrderedSame);
    }];
    if (plus && plus != row.lastObject) {   // + 应该是最右边：不是就以最右边的为准
        UIView *rm = row.lastObject;
        if ([rm.superview convertPoint:rm.center toView:tool].x > [plus.superview convertPoint:plus.center toView:tool].x + 4) { plus = rm; pvia = @"rightmost"; }
    }
    if (!plus && row.count) { plus = row.lastObject; pvia = @"rightmost"; }
    UIView *voice = nil, *emoji = nil;
    CGFloat growMinX = CGRectIsNull(growR) ? tool.bounds.size.width * 0.3 : growR.origin.x;
    CGFloat growMaxX = CGRectIsNull(growR) ? tool.bounds.size.width * 0.7 : CGRectGetMaxX(growR);
    // 0.1-2k 第 1 项：输入框左边可能有两个控件（多行时微信在语音上面加「⤢」全屏输入）：语音 = 左边最靠下的那个（以前取最左，x 一样时会认成「⤢」）
    for (UIView *f in row) {
        if (f == plus) continue;
        CGPoint fc = [f.superview convertPoint:f.center toView:tool];
        if (fc.x >= growMinX) continue;
        if (!voice || fc.y > [voice.superview convertPoint:voice.center toView:tool].y + 4) voice = f;
    }
    NSUInteger pi = plus ? [row indexOfObject:plus] : NSNotFound;
    if (pi != NSNotFound && pi > 0) {
        UIView *e2 = row[pi - 1];
        if (e2 != voice && [e2.superview convertPoint:e2.center toView:tool].x > growMaxX - 4) emoji = e2;
        // 0.1-4o 第 2 项：发完多行字后微信把输入框设回自己的宽（伸到表情底下）→ 按位置认不出表情 → 整个退出「信息」排法、表情长出自己的圆玻璃、
        //   盖住输入框尾巴和麦克风。上次认到的表情还在、还是 + 左边那颗 → 照样认它（下面再按胶囊把输入框钉回窄的）
        if (!emoji) {
            WCGWeakBox *eb = objc_getAssociatedObject(tool, &kWCGInEmojiRefKey);
            if (eb.view && eb.view == e2 && e2 != voice) { emoji = e2; WCGDiagOnChange(@"inputbar emoji keep", @"inputbar emoji keep via=last (grow wide)"); }
        }
    }
    if (emoji) { WCGWeakBox *eb = objc_getAssociatedObject(tool, &kWCGInEmojiRefKey); if (eb.view != emoji) { eb = [WCGWeakBox new]; eb.view = emoji; objc_setAssociatedObject(tool, &kWCGInEmojiRefKey, eb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } }
    NSMutableArray *glassBtns = [NSMutableArray array];
    if (voice) [glassBtns addObject:voice];
    if (emoji) [glassBtns addObject:emoji];
    if (plus) [glassBtns addObject:plus];
    // 以前垫过、这次不是三颗之一的：玻璃拿掉
    for (UIView *c in cands) if (![glassBtns containsObject:c]) {
        UIView *og = objc_getAssociatedObject(c, &kWCGInGlassKey);
        if (og.tag == kWCGTagInputBtnGlass) { [og removeFromSuperview]; objc_setAssociatedObject(c, &kWCGInGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
    // 0.1-2c：聊天页液态玻璃：iOS 26「信息」式排法
    CGRect msgPill = CGRectNull;
    UIView *talk = nil;   // 0.1-2d 第 2 项：语音模式的「按住 说话」
    if ([gate isEqualToString:@"chatglass"] && grow && emoji) {
        @try {
            NSMutableArray *skip = [NSMutableArray arrayWithArray:glassBtns];
            for (UIView *c in cands) [skip addObject:c];
            talk = WCGInTalkFind(tool, grow, skip, voice);
            // 0.1-2f 第 2 项：状态驱动。诊断里「chat input voice restore talk=MMRecordButton」连着 4 次，录屏：切回文字时按住说话先带着白底、
            // 原 frame 闪一下（以前一认不到它就整个换回：白底 + 原 frame，微信再藏），有时还留着；输入框被我们 alpha 0 时认不到按钮也会整个换回。
            // 现在：模式（语音 = 认到看得见的按住说话；文字 = 没有）记在输入栏上，只在变了的那一下做事，重复回调什么都不换：
            //   • 进语音：按住说话加底色 / 背景图锁、铺满的底图钉隐身（都不解）、frame 钉成胶囊；输入框 alpha 0；
            //   • 回文字：按住说话保持锁着 / 钉着（藏着也不会白），只把输入框 alpha 换回；
            //   • 只有关掉（不再是 chatglass 排法 / 输入栏玻璃 Off）才 WCGInTalkRestore 全部换回。
            //   排不出胶囊（过渡中输入框暂时藏着 / 高 0）沿用上一次的胶囊，不整个换回。
            WCGWeakBox *ob = objc_getAssociatedObject(tool, &kWCGInTalkRefKey);
            UIView *lt = ob.view;
            if (!talk && lt && !lt.hidden && lt.alpha >= 0.01 && lt.window && [lt isDescendantOfView:tool] && !CGRectIsEmpty(lt.bounds)) talk = lt;   // 自己锁着的那个还看得见：仍是语音
            if (talk && lt && lt != talk) { WCGInTalkRestore(tool); lt = nil; }   // 换了一个按钮对象：旧的换回
            int mode = talk ? 2 : 1, old = [objc_getAssociatedObject(tool, &kWCGInModeKey) intValue];
            if (mode != old) {
                objc_setAssociatedObject(tool, &kWCGInModeKey, @(mode), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                UIView *tk = talk ?: lt;
                NSMutableDictionary *td0 = tk ? objc_getAssociatedObject(tk, &kWCGInTalkSavedKey) : nil;
                if (mode == 1 && td0[@"ga"]) {   // 回文字：输入框 alpha 换回（按住说话不动）
                    if ([td0[@"gv"] pointerValue] == (__bridge void *)grow) grow.alpha = [td0[@"ga"] doubleValue];
                    [td0 removeObjectForKey:@"ga"]; [td0 removeObjectForKey:@"gv"];
                }
                static CFTimeInterval lastL = 0; static int nL = 0;
                CFTimeInterval now = CACurrentMediaTime();
                if ((nL < 6 || now - lastL > 2) && WCGDiagChanged(@"chat.inmode", [NSString stringWithFormat:@"%d>%d|%@", old, mode, tk ? NSStringFromClass([tk class]) : @"-"])) { nL++; lastL = now; WCGDiagLog([NSString stringWithFormat:@"chat input mode %d->%d talk=%@ lock=%d growA=%.2f", old, mode, tk ? NSStringFromClass([tk class]) : @"-", tk ? WCGPinIsClearBg(tk) : 0, grow.alpha]); }
            }
            if (talk) {
                WCGInTalkStyle(talk);   // 幂等：锁已经在就不再动
                // 按住说话没了白底：盖在下面的输入框（草稿字 / 光标）淡掉，回文字换回（只动 alpha，不动 hidden，微信切回时 becomeFirstResponder 不受影响）
                NSMutableDictionary *td = objc_getAssociatedObject(talk, &kWCGInTalkSavedKey);
                if (td && !td[@"ga"] && grow.alpha >= 0.01) { td[@"ga"] = @(grow.alpha); td[@"gv"] = [NSValue valueWithPointer:(__bridge const void *)grow]; }
                if (td[@"ga"] && grow.alpha > 0.001) grow.alpha = 0;
                WCGWeakBox *nb2 = [WCGWeakBox new]; nb2.view = talk;
                objc_setAssociatedObject(tool, &kWCGInTalkRefKey, nb2, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                WCGInGrowReset(tool, grow);   // 0.1-2h：语音模式不长高
                msgPill = WCGInMsgLayout(tool, voice, emoji, plus, grow, talk);
                static int vn = 0;
                if (vn < 4) { vn++; WCGDiagLog([NSString stringWithFormat:@"chat input voice on talk=%@ frame=%@ pill=%@ pinned=%d growHid=%d growA=%.2f", NSStringFromClass([talk class]), NSStringFromCGRect(talk.frame), NSStringFromCGRect(msgPill),
                    objc_getAssociatedObject(talk, &kWCGInTalkSavedKey) != nil && [(NSHashTable *)objc_getAssociatedObject(tool, &kWCGInPinnedKey) containsObject:talk], grow.hidden, grow.alpha]); }
            } else {
                @try { WCGInGrowV2(tool, grow, emoji); } @catch (__unused NSException *e) {}   // 0.1-2h 第 3 项：先定高，胶囊 / 按钮按定好的输入框排
                msgPill = WCGInMsgLayout(tool, voice, emoji, plus, grow, nil);
            }
            if (CGRectIsNull(msgPill)) { NSValue *lp = objc_getAssociatedObject(tool, &kWCGInLastPillKey); if (lp) msgPill = lp.CGRectValue; }
            else objc_setAssociatedObject(tool, &kWCGInLastPillKey, [NSValue valueWithCGRect:msgPill], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } @catch (__unused NSException *e) { msgPill = CGRectNull; }
    }
    BOOL msgStyle = !CGRectIsNull(msgPill);
    if (!msgStyle) {   // 0.1-2d：不再用「信息」排法：解钉、inset 换回、按住说话换回；0.1-2f：模式 / 上次胶囊清掉
        WCGInTalkRestore(tool); WCGInMsgUnpin(tool);
        WCGInGrowReset(tool, grow);   // 0.1-2h：我们加的高度还回去
        objc_setAssociatedObject(tool, &kWCGInModeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(tool, &kWCGInLastPillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (msgStyle) {   // 0.1-2d 第 2 项：切语音 / 键盘的时机；0.1-2e：表情 / + 也一样（表情↔键盘、面板弹出）：点完同步排
        for (UIView *tb in @[voice ?: [NSNull null], emoji ?: [NSNull null], plus ?: [NSNull null]]) {
            if (![tb isKindOfClass:[UIControl class]]) continue;
            if (!objc_getAssociatedObject(tb, &kWCGInVoiceTrigKey)) [(UIControl *)tb addTarget:[WCGInVoiceTrig shared] action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
            WCGWeakBox *vb = [WCGWeakBox new]; vb.view = tool;
            objc_setAssociatedObject(tb, &kWCGInVoiceTrigKey, vb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        __weak UIView *wtool = tool;
        void (^cb)(UIView *) = ^(__unused UIView *v) { UIView *t = wtool; if (t) WCGChatInputGlassApplyEx(t, nil); };
        if (WCGPinOnHidden(grow, cb)) WCGInPinNote(tool, grow);
        if (talk && WCGPinOnHidden(talk, cb)) WCGInPinNote(tool, talk);
    }
    static int msgLogN = 0;
    if (msgLogN < 3 && [gate isEqualToString:@"chatglass"]) { msgLogN++; UITextView *ltv = grow ? WCGFindTextViewInView(grow) : nil;
        WCGDiagLog([NSString stringWithFormat:@"chat input msg-style on=%d pill=%@ grow=%@ emoji=%@ tv=%@ inset=%@ pinned=%lu", msgStyle, NSStringFromCGRect(msgPill), grow ? NSStringFromCGRect(grow.frame) : @"-", emoji ? NSStringFromCGRect(emoji.frame) : @"-",
            ltv ? NSStringFromCGRect(ltv.frame) : @"-", ltv ? NSStringFromUIEdgeInsets(ltv.textContainerInset) : @"-", (unsigned long)[(NSHashTable *)objc_getAssociatedObject(tool, &kWCGInPinnedKey) count]]); }
    // 0.1-4g 第 5 项；0.1-4h：上面按位置认的三颗 + 挪进玻璃的按钮（WCGInAdopted）+ 认得出的「+」都直接做（挪进玻璃 contentView 后位置认法可能漏）
    {
        NSMutableArray *hlBtns = [NSMutableArray arrayWithArray:glassBtns];
        for (UIView *c in WCGInAdopted(tool, NO).allObjects) if (![hlBtns containsObject:c]) [hlBtns addObject:c];
        if (plus && ![hlBtns containsObject:plus]) [hlBtns addObject:plus];
        if (emoji && ![hlBtns containsObject:emoji]) [hlBtns addObject:emoji];
        for (UIView *b in hlBtns) if ([b isKindOfClass:[UIButton class]]) { @try { WCGInBtnNoHL((UIButton *)b); } @catch (__unused NSException *e) {} }
    }
    for (UIView *b in glassBtns) {
        CGSize z = b.bounds.size;
        CGFloat side = MAX(36, MAX(z.width, z.height));
        if (msgStyle && b == emoji) {   // 0.1-2c：表情在胶囊里：不要自己的圆玻璃
            UIView *og = objc_getAssociatedObject(b, &kWCGInGlassKey);
            if (og.tag == kWCGTagInputBtnGlass) { [og removeFromSuperview]; objc_setAssociatedObject(b, &kWCGInGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            if ([b isKindOfClass:[UIButton class]] && WCGColorVisible(b.backgroundColor)) WCGInGlassClearBg(b, m);
            WCGPressAnimAttach(b, @[b]);   // 0.1-2c 第 6 项；0.1-2d：没有自己的玻璃 → 缩整个按钮 + 它最底下一块圆形白层
            continue;
        }
        if (msgStyle) side = 48;   // 0.1-2c：玻璃圆 48pt，图标原大小居中
        CGRect fr = CGRectMake(CGRectGetMidX(b.frame) - side / 2.0, CGRectGetMidY(b.frame) - side / 2.0, side, side);
        if (CGAffineTransformIsIdentity(b.transform)) fr = CGRectMake(b.center.x - side / 2.0, b.center.y - side / 2.0, side, side);
        UIView *bgl = WCGInputGlassBehind(tool, b, kWCGTagInputBtnGlass, fr, side / 2.0);
        if (bgl && !b.hidden && b.alpha >= 0.01) nb++;
        if ([bgl isKindOfClass:[UIVisualEffectView class]]) WCGGlassBtnRegister((UIVisualEffectView *)bgl, b, b == plus ? @"plus" : (b == voice ? @"voice" : @"emoji"));   // 0.1-4h 第 1 项
        if (bgl && b.superview == ((UIVisualEffectView *)bgl).contentView) WCGPressAnimAttach(b, @[]);   // 0.1-4g：系统可交互玻璃自己会缩，不再叠我们的 0.92
        else WCGPressAnimAttach(b, bgl ? @[b, bgl] : @[b]);   // 0.1-2c 第 6 项：按钮和它后面的玻璃一起缩（0.1-2d：各自图层 transform，中心重合 = 整体缩）
        // 按钮自己的底图 / 底色（白圆）去掉，图标留着
        if ([b isKindOfClass:[UIButton class]]) {
            UIButton *bb = (UIButton *)b;
            if (WCGColorVisible(bb.backgroundColor)) WCGInGlassClearBg(bb, m);
        }
    }
    @try { WCGInExpandApply(tool, grow, voice, emoji, plus, m); } @catch (__unused NSException *e) {}   // 0.1-2k 第 1 项：「⤢」全屏输入按钮的小圆玻璃
    // r27：受保护的视图（本身和祖先永远不淡成 alpha 0）：+ / 语音 / 表情、r21 记着的「+」、输入框和它里面的文字视图
    NSMutableArray *prot = [NSMutableArray arrayWithArray:glassBtns];
    UIView *plusRef = WCGPlusRefGet(tool, &kWCGPlusR21RefKey);
    if (plusRef) [prot addObject:plusRef];
    for (UIView *c in row) if (![prot containsObject:c]) [prot addObject:c];
    if (grow) {
        [prot addObject:grow];
        UITextView *gtv = WCGFindTextViewInView(grow);
        if (gtv) [prot addObject:gtv];
    }
    // 输入框：胶囊玻璃跟着 MMGrowTextView 的 frame（多行时变高）
    BOOL field = NO;
    if (grow && grow.superview) {
        CGRect fr = grow.frame;
        CGFloat r = MIN(fr.size.height / 2.0, 20);
        if (msgStyle) { fr = [tool convertRect:msgPill toView:grow.superview]; r = MIN(fr.size.height / 2.0, 24); }   // 0.1-2c：胶囊包住输入框 + 表情
        if (fr.size.width > 40 && fr.size.height > 20) field = WCGInputGlassBehind(tool, grow, kWCGTagInputFieldGlass, fr, r) != nil && !grow.hidden && grow.alpha >= 0.01;
        if (talk && msgStyle) {   // 0.1-2d 第 2 项：语音模式胶囊玻璃照样显示，并且在按住说话下面
            UIView *fg = objc_getAssociatedObject(grow, &kWCGInGlassKey);
            if (fg.hidden) fg.hidden = NO;
            if (fg.superview && fg.superview == talk.superview && [fg.superview.subviews indexOfObject:fg] > [fg.superview.subviews indexOfObject:talk]) [fg.superview insertSubview:fg belowSubview:talk];
            WCGInCtrEnsureBelow(tool, talk);   // 0.1-4f：容器模式：整个容器在按住说话下面
            field = fg != nil;
        }
        WCGInGlassClearBg(grow, m);
        UIView *bgv = nil;
        @try { bgv = [grow valueForKey:@"_backgroundView"]; } @catch (__unused NSException *e) { bgv = nil; }
        if ([bgv isKindOfClass:[UIView class]]) WCGInGlassFadeSafe(bgv, m, prot);
        NSMutableArray *st = [NSMutableArray arrayWithObject:@[grow, @0]];
        int gd = 0;
        while (st.count && gd++ < 80) {
            NSArray *e = st.lastObject; [st removeLastObject];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != grow) {
                if ([x isKindOfClass:[UITextView class]]) WCGInGlassClearBg(x, m);
                else if (WCGClassNameHas([x class], @"InnerShadow", 0)) WCGInGlassFadeSafe(x, m, prot);
                else if ([x isKindOfClass:[UIImageView class]] && !x.subviews.count && x.bounds.size.width >= grow.bounds.size.width * 0.8 && x.bounds.size.height >= grow.bounds.size.height * 0.6) WCGInGlassFadeSafe(x, m, prot);   // 输入框的白底图
            }
            if (d < 2 && ![x isKindOfClass:[UITextView class]]) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
        }
    }
    UIView *fake = nil;
    @try { if ([tool respondsToSelector:@selector(fakeTextBackgroundView)]) fake = [(MMInputToolView *)tool fakeTextBackgroundView]; } @catch (__unused NSException *e) { fake = nil; }
    if ([fake isKindOfClass:[UIView class]] && fake != grow) WCGInGlassFadeSafe(fake, m, prot);
    for (UIView *c in tool.subviews) if (WCGClassNameHas([c class], @"InnerShadow", 0)) WCGInGlassFadeSafe(c, m, prot);
    // 0.1-2c：胶囊玻璃要在表情按钮下面（同一个父视图时）
    if (msgStyle) {
        UIView *fg = objc_getAssociatedObject(grow, &kWCGInGlassKey);
        if (fg.superview && fg.superview == emoji.superview && [fg.superview.subviews indexOfObject:fg] > [fg.superview.subviews indexOfObject:emoji]) [fg.superview insertSubview:fg belowSubview:emoji];
    }
    NSString *key = [NSString stringWithFormat:@"%lu|%d|%@", (unsigned long)nb, field, gate];
    static NSString *lastKey = nil;
    if (![key isEqualToString:lastKey ?: @""] && gWCGInGlassLogN < 6) {
        gWCGInGlassLogN++;
        WCGDiagLog([NSString stringWithFormat:@"search chat input glass btn=%lu field=%d gate=%@ voice=%@ emoji=%@ plus=%@(%@) cands=%lu grow=%@ h=%.0f", (unsigned long)nb, field, gate,
            voice ? NSStringFromClass([voice class]) : @"none", emoji ? NSStringFromClass([emoji class]) : @"none", plus ? NSStringFromClass([plus class]) : @"none", pvia ?: @"-",
            (unsigned long)cands.count, grow ? NSStringFromClass([grow class]) : @"none", grow.bounds.size.height]);
    }
    lastKey = key;
}
// ================= 0.1-4o 第 2 项：输入框高度变了就重排底栏玻璃 =================
// 录屏 11-44-58：多行（字段胶囊窄、☺ 在胶囊尾、⊕ 单独一圈、麦克风在输入框里）→ 发送后文字视图缩回一行，我们的玻璃没重排（只在输入栏 layoutSubviews /
//   打字通知 / 键盘面板高度时排；程序清空文字没有打字通知，微信缩高也不一定再排输入栏）→ ☺ 玻璃盖住输入框尾巴和麦克风、⊕ 位置不对。
// 现在：MMGrowTextView layoutSubviews 看到自己高度变了（InputBar.xm）/ 输入框文字视图 setText:（发送清空、粘贴、程序改字）→ 整个底栏玻璃同步重排一次
//   （在当前调用里做 = 微信在动画块里改高时我们的改动在同一个动画块里一起动；setText: 再在下一拍补一次，等微信改完高）。
// `inputbar relayout dump`（一次：第一次变高前后 field / ☺ / ⊕ / mic 的窗口 frame）、`inputbar relayout h=old->new`（≤20）
static UIView *WCGInToolOf(UIView *v) {
    Class tc = NSClassFromString(@"MMInputToolView");
    if (!tc) return nil;
    int n = 0;
    for (UIView *x = v.superview; x && n < 10; x = x.superview, n++) if ([x isKindOfClass:tc]) return x;
    return nil;
}
static NSString *WCGInWinRect(UIView *v) {
    if (!v || !v.window || !v.superview) return @"-";
    CGRect r = [v.superview convertRect:v.frame toView:nil];
    return [NSString stringWithFormat:@"%.0f,%.0f,%.0f,%.0f%@", r.origin.x, r.origin.y, r.size.width, r.size.height, (v.hidden || v.alpha < 0.01) ? @"(h)" : @""];
}
static NSString *WCGInRelayFrames(UIView *tool, UIView *grow) {
    UIView *fg = grow ? objc_getAssociatedObject(grow, &kWCGInGlassKey) : nil;
    WCGWeakBox *eb = objc_getAssociatedObject(tool, &kWCGInEmojiRefKey);
    UIView *emoji = eb.view;
    UIView *eg = emoji ? objc_getAssociatedObject(emoji, &kWCGInGlassKey) : nil;
    UIView *plus = WCGPlusFind(tool, NULL);
    UIView *pg = plus ? WCGInputGlassFor(plus) : nil;
    UIView *mic = nil;
    @try { id d = [grow valueForKey:@"_dictationIcon"]; if ([d isKindOfClass:[UIView class]]) mic = d; } @catch (__unused NSException *e) { mic = nil; }
    return [NSString stringWithFormat:@"grow=%@ field=%@ emoji=%@ eg=%@ plus=%@ pg=%@ mic=%@", WCGInWinRect(grow), WCGInWinRect(fg), WCGInWinRect(emoji), WCGInWinRect(eg), WCGInWinRect(plus), WCGInWinRect(pg), WCGInWinRect(mic)];
}
static int gWCGInRelayN = 0;
static BOOL gWCGInRelayDumped = NO;
// 0.1-4m-b 第 1 项：`inputbar relayout h=old->new why=grow|settext|settext+1 anim=`（≤20，同一原因 0.3 s 内只记一条）
static void WCGInRelayLog(UIView *grow, NSString *why, CGFloat oldH, CGFloat newH) {
    static CFTimeInterval lastT = 0; static NSString *lastWhy = nil;
    CFTimeInterval now = CACurrentMediaTime();
    if (gWCGInRelayN >= 20 || ([why isEqualToString:lastWhy ?: @""] && now - lastT < 0.3)) return;
    gWCGInRelayN++; lastT = now; lastWhy = why;
    WCGDiagLog([NSString stringWithFormat:@"inputbar relayout h=%.0f->%.0f why=%@ anim=%.2f", oldH, newH < 0 ? grow.bounds.size.height : newH, why, [UIView inheritedAnimationDuration]]);
}
static BOOL WCGInRelayWanted(UIView *tool) { return tool && tool.window && (WCGChatInputGlassIsOn(tool) || WCGChatGlassEnabled()); }
void WCGInputBarGrowHeightChanged(UIView *grow, CGFloat oldH, CGFloat newH) {
    if (!grow.window || gWCGInApplyDepth > 0) return;
    UIView *tool = WCGInToolOf(grow);
    if (!WCGInRelayWanted(tool) || WCGInputGrowView(tool) != grow) return;
    BOOL dump = !gWCGInRelayDumped;
    NSString *before = dump ? WCGInRelayFrames(tool, grow) : nil;
    @try { WCGChatInputGlassApplyEx(tool, nil); } @catch (__unused NSException *e) {}
    WCGInRelayLog(grow, @"grow", oldH, newH);
    if (dump) { gWCGInRelayDumped = YES; WCGDiagLog([NSString stringWithFormat:@"inputbar relayout dump before: %@ | after: %@", before, WCGInRelayFrames(tool, grow)]); }
}
void WCGInputBarTextSet(UIView *tv) {
    if (!tv.window || gWCGInApplyDepth > 0) return;
    UIView *tool = WCGInToolOf(tv);
    if (!WCGInRelayWanted(tool)) return;
    UIView *grow = WCGInputGrowView(tool);
    if (!grow || ![tv isDescendantOfView:grow]) return;
    CGFloat h0 = grow.bounds.size.height;
    @try { WCGChatInputGlassApplyEx(tool, nil); } @catch (__unused NSException *e) {}
    WCGInRelayLog(grow, @"settext", h0, -1);
    __weak UIView *wt = tool;
    __weak UIView *wg = grow;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *t = wt; UIView *g = wg; if (WCGInRelayWanted(t)) { CGFloat h1 = g.bounds.size.height; @try { WCGChatInputGlassApplyEx(t, nil); } @catch (__unused NSException *e) {} if (g && fabs(h1 - h0) > 0.5) WCGInRelayLog(g, @"settext+1", h0, h1); } });
}
void WCGChatInputGlassHook(UIView *tool) {
    if (!gWCGSearchNavSub && !WCGChatInputGlassIsOn(tool) && !WCGChatGlassEnabled()) return;   // 面板没开过：正常聊天页什么都不做（r27：装过的照样换回；0.1-0：聊天页液态玻璃开着时照做）
    @try { WCGChatInputGlassApply(tool); } @catch (__unused NSException *e) {}
}
// ================= r16：更深的子页、定位到聊天位置 =================
static BOOL WCGSearchLocateEmbedRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeySearchLocateEmbed]; }
BOOL WCGSearchLocateEmbed(void) { WCG_PREF_CACHED(BOOL, WCGSearchLocateEmbedRead()); }   // 0.0-8：缓存，WCGSetPref / 偏好变化通知时失效
// 图片/视频全屏查看器保持微信原样
BOOL WCGSearchIsMediaViewer(UIViewController *vc) {
    NSString *n = NSStringFromClass([vc class]);
    for (NSString *k in @[@"ImageBrowse", @"MediaBrowse", @"PhotoBrowse", @"VideoBrowse", @"ImageViewer", @"MediaViewer", @"PhotoViewer", @"VideoPlayer", @"Gallery", @"ImageScan", @"MMImageBrowse"])
        if ([n rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}
BOOL WCGSearchIsChatVC(UIViewController *vc) {
    Class c = WCGClsBaseMsgVC();
    return c && [vc isKindOfClass:c];
}
static __weak UIView *gWCGSearchReopenBtn = nil;   // 0.0-8 B7：弱引用（挂在窗口上，8 秒后自己拿掉）
static __weak WCGSearchCardHost *gWCGSearchReopenHost = nil;
@interface WCGSearchReopen : NSObject
+ (instancetype)shared;
- (void)tap;
@end
void WCGSearchReopenHide(void) {
    UIView *b = gWCGSearchReopenBtn;
    gWCGSearchReopenBtn = nil;
    if (!b) return;
    [UIView animateWithDuration:0.2 animations:^{ b.alpha = 0; } completion:^(__unused BOOL f) { [b removeFromSuperview]; }];
}
// 聊天页上方的小玻璃按钮「回到查找」，8 秒后自动消失
void WCGSearchReopenShow(UIWindow *w, WCGSearchCardHost *host) {
    if (!w) return;
    [gWCGSearchReopenBtn removeFromSuperview];
    gWCGSearchReopenHost = host;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.tag = kWCGTagReopenBtn;
    CGFloat bw = 132, bh = 44;
    b.frame = CGRectMake((w.bounds.size.width - bw) / 2.0, w.safeAreaInsets.top + 54, bw, bh);
    UIView *gv = WCGSearchGlassCapsule();
    gv.frame = b.bounds; gv.layer.cornerRadius = bh / 2.0;
    gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b addSubview:gv];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
    [b setImage:[UIImage systemImageNamed:@"chevron.up" withConfiguration:cfg] forState:UIControlStateNormal];
    [b setTitle:@" 回到查找" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    b.tintColor = [UIColor labelColor];
    if (b.imageView) [b bringSubviewToFront:b.imageView];
    if (b.titleLabel) [b bringSubviewToFront:b.titleLabel];
    [b addTarget:[WCGSearchReopen shared] action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
    b.alpha = 0;
    b.transform = CGAffineTransformMakeTranslation(0, -12);
    [w addSubview:b];
    gWCGSearchReopenBtn = b;
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{ b.alpha = 1; b.transform = CGAffineTransformIdentity; } completion:nil];
    __weak UIView *wb = b;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (wb && wb == gWCGSearchReopenBtn) WCGSearchReopenHide(); });
    WCGDiagLog([NSString stringWithFormat:@"search locate: reopen button host=%d cat=%@", host != nil, gWCGSearchLastCategory]);
}
// 面板重新打开后，找到和上次功能子页标题对应的功能项（「按群成员查找」->「群成员」），模拟点它
static BOOL WCGSearchTapItemView(UIView *it) {
    for (UIView *p = it; p; p = p.superview) {
        if ([p isKindOfClass:[UIControl class]] && p.userInteractionEnabled) { [(UIControl *)p sendActionsForControlEvents:UIControlEventTouchUpInside]; return YES; }
        if ([p isKindOfClass:[UITableViewCell class]]) {
            UIView *t = p.superview; while (t && ![t isKindOfClass:[UITableView class]]) t = t.superview;
            UITableView *tv = (UITableView *)t;
            NSIndexPath *ip = [tv indexPathForCell:(UITableViewCell *)p];
            if (tv && ip && [tv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) { [tv.delegate tableView:tv didSelectRowAtIndexPath:ip]; return YES; }
            return NO;
        }
        if ([p isKindOfClass:[UICollectionViewCell class]]) {
            UIView *t = p.superview; while (t && ![t isKindOfClass:[UICollectionView class]]) t = t.superview;
            UICollectionView *cv = (UICollectionView *)t;
            NSIndexPath *ip = [cv indexPathForCell:(UICollectionViewCell *)p];
            if (cv && ip && [cv.delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) { [cv.delegate collectionView:cv didSelectItemAtIndexPath:ip]; return YES; }
            return NO;
        }
    }
    return NO;
}
static void WCGSearchReopenCategory(NSString *cat, int left) {
    UIViewController *vc = gWCGSearchSheetVC;
    if (!cat.length) return;
    if (!vc || !vc.view.window || gWCGSearchNavSub) {
        if (left > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGSearchReopenCategory(cat, left - 1); });
        return;
    }
    UIView *best = nil; NSUInteger bestLen = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:vc.view];
    int gd = 0;
    while (st.count && gd++ < 2000) {
        UIView *x = st.lastObject; [st removeLastObject];
        if (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR16) continue;
        if ([x isKindOfClass:[UITextField class]] || WCGClassNameHas([x class], @"SearchBar", 0)) continue;
        NSString *t = WCGSearchItemText(x);
        if (t.length >= 2 && t.length <= 8 && t.length > bestLen && [cat containsString:t] && !x.hidden) { best = x; bestLen = t.length; continue; }
        [st addObjectsFromArray:x.subviews];
    }
    BOOL ok = best && WCGSearchTapItemView(best);
    if (!ok && left > 0 && !best) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGSearchReopenCategory(cat, left - 1); }); return; }
    WCGDiagLog([NSString stringWithFormat:@"search locate: reopen category %@ item=%@ ok=%d", cat, WCGSearchItemText(best), ok]);
}
@implementation WCGSearchReopen
+ (instancetype)shared { static WCGSearchReopen *r; static dispatch_once_t o; dispatch_once(&o, ^{ r = [WCGSearchReopen new]; }); return r; }
- (void)tap {
    WCGSearchReopenHide();
    WCGSearchCardHost *host = gWCGSearchReopenHost;
    UINavigationController *nav = host.navigationController;
    if (host && nav && [nav.viewControllers containsObject:host]) {
        // 聊天页是推在卡片子页上面的：直接退回那一层，滚动位置都还在
        WCGDiagLog(@"search locate: back to card");
        [nav popToViewController:host animated:YES];
        return;
    }
    // 面板已经关掉：重新打开，再进上次的功能子页
    NSString *cat = gWCGSearchLastCategory;
    Class hc = NSClassFromString(@"WCGFeatureHelper");
    SEL sel = NSSelectorFromString(@"onChatSearchTap:");
    id helper = [hc respondsToSelector:NSSelectorFromString(@"shared")] ? ((id (*)(id, SEL))objc_msgSend)(hc, NSSelectorFromString(@"shared")) : nil;
    if (helper && [helper respondsToSelector:sel]) {
        WCGDiagLog([NSString stringWithFormat:@"search locate: reopen panel cat=%@", cat]);
        ((void (*)(id, SEL, id))objc_msgSend)(helper, sel, nil);
        if (cat.length) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGSearchReopenCategory(cat, 20); });
    }
}
@end
// 右边缘左滑：在卡片子页里 = ‹ 回面板（不走我们的跟手返回，那张截图是群详情页）
BOOL WCGSearchNavSubEdge(UINavigationController *nav) {
    if (![nav.topViewController isKindOfClass:[WCGSearchCardHost class]]) return NO;
    [(WCGSearchCardHost *)nav.topViewController back];
    return YES;
}
__weak UIViewController *gWCGSearchRightTop = nil;

void WCGSearchSheetCloseAll(void) {
    gWCGSearchUserClosed = YES;
    UIViewController *vc = gWCGSearchSheetVC;
    UIButton *b = gWCGSearchSheetCancel;
    void (^go)(void) = ^{
        if (b) [b sendActionsForControlEvents:UIControlEventTouchUpInside];
        else [vc.presentingViewController dismissViewControllerAnimated:YES completion:nil];
    };
    // r22：先自己播完收起动画（打开的反过来），再交给微信的「取消」；微信的取消一来就不带动画关、直接回聊天页
    void (^go2)(void) = ^{ WCGSearchSheetPreClose(go); };
    UIViewController *sub = gWCGSearchSubVC;
    if (sub && sub.view.window) [sub dismissViewControllerAnimated:NO completion:go2];
    else go2();
}
@implementation WCGSearchBarTarget
+ (instancetype)shared { static WCGSearchBarTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [WCGSearchBarTarget new]; }); return t; }
- (void)back {
    UIViewController *sub = gWCGSearchSubVC;
    if (sub && sub.view.window) {
        UINavigationController *sn = WCGSearchFindNav(sub);
        if (sn && sn.viewControllers.count > 1) { [sn popViewControllerAnimated:YES]; return; }
        WCGDiagLog(@"search sub page back: dismiss");
        [sub dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    UIViewController *ps = WCGSearchPushedSub(gWCGSearchSheetVC);
    if (ps) { WCGDiagLog(@"search sub page back: pop"); [ps.navigationController popViewControllerAnimated:YES]; return; }
    // r17：主面板左上角是设置按钮：开/关设置小窗（原来这里是关面板）
    WCGSearchPanelSettingsToggle();
}
- (void)close { WCGSearchSheetCloseAll(); }
- (void)right {
    UIViewController *top = gWCGSearchRightTop;
    NSArray *items = top ? objc_getAssociatedObject(top, &kWCGSearchStashRightKey) : nil;
    UIBarButtonItem *it = items.firstObject;
    WCGDiagLog([NSString stringWithFormat:@"search sub page right proxy tap %@ item=%d", NSStringFromClass([top class]), it != nil]);
    if (it) WCGSearchItemFire(it);
}
@end
// 子页用的卡片外形（和主面板同一个位置），anchor = 子页导航栏，让它贴在卡片顶部
void WCGSearchCardLayout(UIView *v, UIView *bg, UIView *anchor, CGFloat wantOff, CGFloat *oy, BOOL *oySet) {
    UIView *c = v.superview;
    if (!c || !CGAffineTransformIsIdentity(v.transform)) return;
    CGRect P = WCGSearchSheetPanelRect(c);
    CGFloat R = WCGSearchSheetRadius();
    if (!*oySet) { *oy = P.origin.y; *oySet = YES; }
    for (int it = 0; it < 3; it++) {
        CGRect want = CGRectMake(P.origin.x, *oy, P.size.width, CGRectGetMaxY(P) - *oy);
        if (!CGRectEqualToRect(v.frame, want)) { v.frame = want; [v layoutIfNeeded]; }
        if (!anchor || !anchor.window || anchor.hidden) break;
        CGFloat top = [anchor convertRect:anchor.bounds toView:c].origin.y;
        CGFloat diff = (P.origin.y + wantOff) - top;
        if (fabs(diff) < 1) break;
        *oy = MIN(P.origin.y + 40, *oy + diff);
    }
    CGRect mr = CGRectMake(0, P.origin.y - v.frame.origin.y, P.size.width, P.size.height);
    CAShapeLayer *m = [v.layer.mask isKindOfClass:[CAShapeLayer class]] ? (CAShapeLayer *)v.layer.mask : nil;
    if (!m) { m = [CAShapeLayer layer]; v.layer.mask = m; }
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:mr cornerRadius:R];
    if (!m.path || !CGPathEqualToPath(m.path, path.CGPath)) { m.frame = v.bounds; m.path = path.CGPath; }
    if (bg && !CGRectEqualToRect(bg.frame, P)) bg.frame = P;
    if (bg && fabs(bg.layer.cornerRadius - R) > 0.1) bg.layer.cornerRadius = R;   // r17
}
