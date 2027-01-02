// WCGlow · InputBar
// 输入栏：「+」长按 / 左滑、输入框左右滑、输入栏自愈审计、平滑光标、输入框圆角 / 听写图标（MMInputToolView / MMGrowTextView / BaseMsgContentViewController / UITextView / UITextField）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"
#import <UIKit/UIGestureRecognizerSubclass.h>   // 0.1-4m-e：WCGBottomLPGR / WCGBottomSwipeGR 看 setState:

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static void WCGSetupSmoothCursorFromToolView(id toolView);
static void WCGSmoothCursorSetupForInputView(UIView *view);

// 平滑光标管理器（v35，SmoothCursor 风格）：
// 系统光标是瞬间跳过去的，这里藏起系统光标，自己画一个细竖条当光标，
// 光标位置变了就用 UIView 动画平滑滑过去，再让它像系统光标一样闪烁。
// 挂在输入框（UITextView）上，输入框销毁时管理器跟着销毁，自动取消监听。
// v44：泛化到所有打字窗口——inputView 可以是 UITextView 也可以是 UITextField，
// 两个都是 UIView 且都遵守 UITextInput（有 selectedTextRange / caretRectForPosition:），
// 所以光标逻辑不用改，只要类型放宽、通知两种都监听。
@interface WCGSmoothCursorManager : NSObject
@property (nonatomic, weak) UIView<UITextInput> *inputView;
@property (nonatomic, strong) UIView *caretView;
@property (nonatomic, strong) UIColor *origTintColor;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, strong) NSTimer *blinkResumeTimer;
- (instancetype)initWithInputView:(UIView<UITextInput> *)input;
- (void)start;
- (void)stop;
@end
static char kWCGSmoothCursorManagerKey;

// v52：输入框内阴影（MMInputTextViewInnerShadowView，在 drawRect 里按自己的
// 圆角画内阴影）可能嵌在里面的 MMTextView 里，不递归扫子树找不到；
// setter 也未必触发重画，找到后补 setNeedsDisplay 强制按新圆角重画。
// 定义在 tools 区，MMGrowTextView 的 hook 在文件末尾才用到，不用前置声明。
static void WCGSyncInputInnerShadow(UIView *view, CGFloat r) {
    if (!view) return;
    Class shadowCls = %c(MMInputTextViewInnerShadowView);
    if (shadowCls && [view isKindOfClass:shadowCls]) {
        if ([view respondsToSelector:@selector(setInnerShadowCornerRadius:)]) {
            [(MMInputTextViewInnerShadowView *)view setInnerShadowCornerRadius:(double)r];
            [view setNeedsDisplay];
        }
        return;
    }
    for (UIView *sub in view.subviews) WCGSyncInputInnerShadow(sub, r);
}

// v57：麦克风（听写图标）后面的白色遮罩盖住了输入框右边圆角——
// 麦克风是 MMGrowTextView 里的听写图标（MMGrowDictationIconView，
// _dictationIcon），它后面有一块白色“文字遮罩”（_textMaskView +
// _maskImageView），本意是挡住图标下面的输入文字，实际上盖到了
// 输入框右边圆角上，圆角被遮成直角。听写图标只在输入框为空时才显示
// （有字就自动藏），所以遮罩那层本来就是多余的——没字可挡。
// 清法：图标自身底色清掉；_textMaskView 底色清掉；_maskImageView 的图
// 清掉（它不是麦克风图标本身，图标在父类 MMDictationIconView 里，
// 清它不影响麦克风显示）。定义在 tools 区，跟上面那个 helper 一样，
// MMGrowTextView 的 hook 在文件末尾才用到，不用前置声明。
static void WCGClearDictationIconBackground(UIView *icon) {
    if (!icon) return;
    @try {
        icon.backgroundColor = [UIColor clearColor];
        UIView *textMaskView = nil;
        @try { textMaskView = [icon valueForKey:@"_textMaskView"]; } @catch (__unused NSException *e) {}
        if (textMaskView) textMaskView.backgroundColor = [UIColor clearColor];
        UIImageView *maskImageView = nil;
        @try { maskImageView = [icon valueForKey:@"_maskImageView"]; } @catch (__unused NSException *e) {}
        if (maskImageView) {
            maskImageView.image = nil;
            maskImageView.backgroundColor = [UIColor clearColor];
        }
    } @catch (__unused NSException *e) {}
}

@implementation WCGSmoothCursorManager

- (instancetype)initWithInputView:(UIView<UITextInput> *)input {
    self = [super init];
    if (self) {
        _inputView = input;
        _origTintColor = input.tintColor ?: [UIColor systemBlueColor];
        _caretView = [[UIView alloc] initWithFrame:CGRectZero];
        _caretView.backgroundColor = _origTintColor;
        _caretView.layer.cornerRadius = 1.0;
        _caretView.userInteractionEnabled = NO;
        [input addSubview:_caretView];
    }
    return self;
}

- (void)start {
    UIView<UITextInput> *input = self.inputView;
    if (!input) return;
    // 藏起系统光标（tintColor 透明），只留自己画的这条。
    input.tintColor = [UIColor clearColor];
    self.caretView.hidden = !input.isFirstResponder;
    [self moveCaretAnimated:NO];
    [self startBlinking];
    // v37：选区变化改走轮询——KVO 不触发，hook setSelectedTextRange: 也不触发
    // （微信的输入框可能不走这个公开方法）。轮询直接读当前光标位置，
    // 不依赖任何通知、KVO 或 hook，只要光标动了就一定能抓到。
    // 只在正在编辑时轮询，省电；开始/结束编辑时启停。
    [self startPolling];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothBeginEditing:) name:UITextViewTextDidBeginEditingNotification object:input];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothEndEditing:) name:UITextViewTextDidEndEditingNotification object:input];
    // v38：打字时光标不闪烁——文本一变（打字/粘贴/删除）就停掉闪烁、保持常亮，
    // 停下 0.8 秒没再打字，才恢复闪烁。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothTextDidChange:) name:UITextViewTextDidChangeNotification object:input];
    // v44：UITextField 用另一套通知名（Begin/End/DidChange 各一套），都注册上，
    // 只跟 object 是这个输入框的才会触发，跟它是 UITextView 还是 UITextField 无关。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothBeginEditing:) name:UITextFieldTextDidBeginEditingNotification object:input];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothEndEditing:) name:UITextFieldTextDidEndEditingNotification object:input];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothTextDidChange:) name:UITextFieldTextDidChangeNotification object:input];
}

- (void)stop {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stopPolling];
    [self.blinkResumeTimer invalidate];
    self.blinkResumeTimer = nil;
    [self stopBlinking];
    UIView<UITextInput> *input = self.inputView;
    if (input) input.tintColor = self.origTintColor;
    [self.caretView removeFromSuperview];
}

- (void)dealloc {
    [self stop];
}

- (void)onSmoothBeginEditing:(NSNotification *)note {
    self.caretView.hidden = NO;
    [self moveCaretAnimated:NO];
    [self startBlinking];
    [self startPolling];
}

- (void)onSmoothEndEditing:(NSNotification *)note {
    self.caretView.hidden = YES;
    [self stopBlinking];
    [self stopPolling];
}

// 打字时光标不闪烁：文本一变就停掉闪烁、保持常亮；
// 每次按键都把恢复计时器重置，停下 0.8 秒没再打字，才恢复闪烁。
- (void)onSmoothTextDidChange:(NSNotification *)note {
    [self stopBlinking];
    [self.blinkResumeTimer invalidate];
    self.blinkResumeTimer = nil;
    __weak typeof(self) weakSelf = self;
    self.blinkResumeTimer = [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:NO block:^(NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf && strongSelf.inputView.isFirstResponder) [strongSelf startBlinking];
    }];
}

// 轮询：每 0.05 秒读一次当前光标位置，变了就平滑滑过去。
// 只在正在编辑时跑，退出编辑就停，不耗电。
// v47：60fps 轮询撤回——v45 把轮询提到 60fps 后，打字时动画被反复打断、
// 一下一下顿；v44 的 0.05 秒才是舒服的那个版本，动画 0.15 秒 ease-out
// 不变，轮询也改回 0.05 秒，整套回到 v44。
- (void)startPolling {
    [self stopPolling];
    if (!self.inputView.isFirstResponder) return;
    __weak typeof(self) weakSelf = self;
    self.pollTimer = [NSTimer scheduledTimerWithTimeInterval:WCGCursorPollInterval() repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if ([UIApplication sharedApplication].applicationState == UIApplicationStateBackground) return;   // 0.1-2n：后台看不见，不轮询
        if (strongSelf) [strongSelf checkCaretPosition];
    }];
}

- (void)stopPolling {
    [self.pollTimer invalidate];
    self.pollTimer = nil;
}

- (void)checkCaretPosition {
    UIView<UITextInput> *input = self.inputView;
    if (!input || !input.isFirstResponder || !input.selectedTextRange) return;
    CGRect r = CGRectZero;
    @try { r = [input caretRectForPosition:input.selectedTextRange.start]; } @catch (__unused NSException *e) {}
    if (CGRectIsEmpty(r) || r.size.height <= 0) return;
    // 0.0-7 r2：caretRect 是 textInputView 坐标；UITextField（带放大镜的搜索框）里它不是输入框本身，要换算
    @try { UIView *tiv = input.textInputView; if (tiv && tiv != input) r = [tiv convertRect:r toView:input]; } @catch (__unused NSException *e) {}
    CGRect target = CGRectMake(r.origin.x, r.origin.y, WCGCursorWidth(), r.size.height);
    // 位置没变就不动，免得反复起动画。
    if (CGRectEqualToRect(target, self.caretView.frame)) return;
    [input bringSubviewToFront:self.caretView];
    // v47：整套回到 v44——0.05 秒轮询 + 0.15 秒 ease-out，打字最舒服。
    // v48：轮询间隔、滑动时长、光标宽度都进设置页了，用户自己拖滑杆调。
    [UIView animateWithDuration:WCGCursorAnimDuration() delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.caretView.frame = target;
    } completion:nil];
}

// 把自定义光标移到当前光标位置；animated=YES 时平滑滑动过去。
- (void)moveCaretAnimated:(BOOL)animated {
    UIView<UITextInput> *input = self.inputView;
    if (!input || !input.selectedTextRange) return;
    CGRect r = CGRectZero;
    @try { r = [input caretRectForPosition:input.selectedTextRange.start]; } @catch (__unused NSException *e) {}
    if (CGRectIsEmpty(r) || r.size.height <= 0) return;
    // 0.0-7 r2：caretRect 是 textInputView 坐标；UITextField（带放大镜的搜索框）里它不是输入框本身，要换算
    @try { UIView *tiv = input.textInputView; if (tiv && tiv != input) r = [tiv convertRect:r toView:input]; } @catch (__unused NSException *e) {}
    // 光标条：2pt 宽，高度跟行高走；位置就是系统光标的位置。
    // 提到最前面，免得被输入框里的其他子视图盖住。
    [input bringSubviewToFront:self.caretView];
    // 光标条：宽度跟设置页的滑杆走，高度跟行高走；位置就是系统光标的位置。
    CGRect target = CGRectMake(r.origin.x, r.origin.y, WCGCursorWidth(), r.size.height);
    if (animated) {
        // v47：跟上面一样，回到 v44 的 0.22 秒 ease-out。
        // v48：时长也跟设置页走。
        [UIView animateWithDuration:WCGCursorAnimDuration() delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{
            self.caretView.frame = target;
        } completion:nil];
    } else {
        self.caretView.frame = target;
    }
}

// 闪烁：跟系统光标一样一明一暗（用 layer 动画，不跟位置动画打架）。
- (void)startBlinking {
    [self.caretView.layer removeAnimationForKey:@"wcgBlink"];
    CABasicAnimation *blink = [CABasicAnimation animationWithKeyPath:@"opacity"];
    blink.fromValue = @(1.0);
    blink.toValue = @(0.0);
    blink.duration = WCGCursorBlinkInterval();
    blink.autoreverses = YES;
    blink.repeatCount = HUGE_VALF;
    [self.caretView.layer addAnimation:blink forKey:@"wcgBlink"];
}

- (void)stopBlinking {
    [self.caretView.layer removeAnimationForKey:@"wcgBlink"];
    self.caretView.alpha = 1.0;
}

@end

// 推二级设置页（带去重：一次点按可能同时走 sel 和 didSelectRow 两条路）。
BOOL gWCGRestoreKeyboard = NO;  // v43：长按+推设置页前键盘是不是开着，返回时要不要弹回来。

// ---------- 聊天页右下角「+」：长按进设置、左滑清空输入框 ----------
// 「+」是输入栏最右边的附件按钮（MMInputToolView.attachmentButton），
// 正常点按是打开功能面板；长按 0.5 秒就直接推插件的二级设置页；
// 左滑一下清空输入框里的内容（只清文本，不弹键盘）。
// 头文件里的发现（8.0.80，MMInputToolView.h）：
//   ① 输入栏有 didMoveToWindow（进窗口时才调，装手势最稳的点；
//      layoutSubviews 可能在进窗口前就跑，那时响应链还没接好）；
//   ② 输入栏有 baseMsgContentViewController（直接拿聊天 VC，不用走响应链）；
//   ③ 「+」的点按处理就是输入栏自己的 onAttachmentModeChangeButtonClicked:；
//   ④ BaseMsgContentViewController.h 里根本没有 onLongPress:——
//      v19 拿它当手势动作是错的，方法不存在，手势装不上/调不到，才一直没反应。
// v20 的做法（只用微信已有的方法，不往类上加新方法）：
//   在 didMoveToWindow 里给「+」装 UILongPressGestureRecognizer，
//   目标就是输入栏自己，动作复用它自己的 onAttachmentModeChangeButtonClicked:，
//   hook 里认出参数是打了我方标记的长按手势就推设置页、
//   参数是按钮本身（正常点按）就原样放行开面板。
// v21：长按进设置加独立开关（WCGlowPlusLongPressEnabled，默认开），
//   关了长按就什么都不做；再装一个左滑手势（UISwipeGestureRecognizer，方向左），
//   动作同样复用 onAttachmentModeChangeButtonClicked:，hook 里认出是我方标记的
//   左滑手势就清输入框（开关 WCGlowPlusSwipeClearEnabled，默认开）。
// r27：弱引用盒子（输入栏上记「+」/ 输入框是哪个）
// 0.0-9：WCGWeakBox 的 @interface 挪到 WCG.h（EmojiSearch.xm 也用）
@implementation WCGWeakBox
@end
static void WCGPlusRefSet(id owner, const void *key, UIView *v) {
    if (!owner) return;
    WCGWeakBox *b = objc_getAssociatedObject(owner, key);
    if (!b) { b = [WCGWeakBox new]; objc_setAssociatedObject(owner, key, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (b.view != v) b.view = v;
}
UIView *WCGPlusRefGet(id owner, const void *key) {
    WCGWeakBox *b = owner ? objc_getAssociatedObject(owner, key) : nil;
    return b.view;
}
// r27：诊断计数（按输入栏实例；总数另有上限，防日志被灌满）
static int gWCGBarLogTotal = 0;
static BOOL WCGBarLogTake(id owner, const void *key, int cap) {
    if (!owner || gWCGBarLogTotal >= 400) return NO;
    int n = [objc_getAssociatedObject(owner, key) intValue];
    if (n >= cap) return NO;
    objc_setAssociatedObject(owner, key, @(n + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gWCGBarLogTotal++;
    return YES;
}
NSString *WCGShortCls(id o) {
    NSString *n = o ? NSStringFromClass(object_getClass(o)) : @"nil";
    n = [n stringByReplacingOccurrencesOfString:@"GestureRecognizer" withString:@"GR"];
    return n.length > 40 ? [n substringToIndex:40] : n;
}
// ================= 0.1-4m-e：底栏手势（⊕ 长按 / 左滑 / 下滑换行、表情长按、输入框左右滑）公共部分 =================
// 设备诊断 d5fc5a1ef168（微信 8.0.81.35 热更新后、iOS 27.0.1）：碰到的 ⊕ 一直 `plusMarked=0`，没有任何 plus find / lp install / input audit / emoji lp 行。
// ① 在输入栏里：挪进玻璃 contentView 的按钮按原父视图（WCGGlassAdoptedSup）算；
// ② 视图所在的输入栏：往上找 → 原父视图往上找 → 手势上记着的输入栏；
// ③ 我们的手势类：WCGBottomLPGR / WCGBottomSwipeGR（只多记「哪一种」和按下时刻；setState: 看到被取消 / 被别的手势抢掉失败就记 `bottom gr lost`）。
static char kWCGBottomGRToolKey;   // 手势上：装它时的输入栏（弱引用盒子）
static char kWCGBottomLogBitsKey;  // 输入栏上：已经记过第一次装的种类（位）
BOOL WCGBottomInTool(UIView *v, UIView *tool) {
    if (!v || !tool || v == tool) return NO;
    if ([v isDescendantOfView:tool]) return YES;
    UIView *sup = WCGGlassAdoptedSup(v);
    return sup && (sup == tool || [sup isDescendantOfView:tool]) && v.window && v.window == tool.window;
}
void WCGBottomGRSetTool(UIGestureRecognizer *g, UIView *tool) {
    if (!g) return;
    WCGWeakBox *b = objc_getAssociatedObject(g, &kWCGBottomGRToolKey);
    if (!b) { b = [WCGWeakBox new]; objc_setAssociatedObject(g, &kWCGBottomGRToolKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (b.view != tool) b.view = tool;
}
UIView *WCGBottomToolOf(UIView *v) {
    if (!v) return nil;
    UIView *t = WCGInputToolOfView(v);
    if (!t) { UIView *sup = WCGGlassAdoptedSup(v); if (sup) t = WCGInputToolOfView(sup); }
    if (!t) for (UIGestureRecognizer *g in v.gestureRecognizers) { WCGWeakBox *b = objc_getAssociatedObject(g, &kWCGBottomGRToolKey); if (b.view.window) { t = b.view; break; } }
    return t;
}
BOOL WCGBottomFirstLog(UIView *tool, int bit) {
    if (!tool) return NO;
    NSUInteger bits = [objc_getAssociatedObject(tool, &kWCGBottomLogBitsKey) unsignedIntegerValue];
    NSUInteger m = (NSUInteger)1 << bit;
    if (bits & m) return NO;
    objc_setAssociatedObject(tool, &kWCGBottomLogBitsKey, @(bits | m), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}
static NSString *WCGGRStateName(UIGestureRecognizerState st);
static BOOL WCGBottomIsOurGR(UIGestureRecognizer *g);
// 我们的手势被取消（开始后）/ 失败时旁边有别的手势正在识别（或长按按够了时间却失败）：记是谁抢的（每个进程最多 30 行，连着一样的只记一次）
static void WCGBottomGRStateNote(UIGestureRecognizer *g, UIGestureRecognizerState old, UIGestureRecognizerState st, UITouch *touch, CFTimeInterval t0, NSString *kind) {
    if (st != UIGestureRecognizerStateCancelled && st != UIGestureRecognizerStateFailed) return;
    if (old == st) return;
    static int n = 0;
    if (n >= 30) return;
    BOOL lp = [g isKindOfClass:[UILongPressGestureRecognizer class]];
    CFTimeInterval held = t0 > 0 ? CACurrentMediaTime() - t0 : 0;
    UIGestureRecognizer *who = nil;
    @try {
        for (UIGestureRecognizer *o in touch.gestureRecognizers) {
            if (o == g || WCGBottomIsOurGR(o) || [o isKindOfClass:NSClassFromString(@"WCGHitProbe")] || [NSStringFromClass(object_getClass(o.delegate)) isEqualToString:@"WCGPressAnim"]) continue;   // 探针 / 按下动画都不挡人
            UIGestureRecognizerState os = o.state;
            if (os == UIGestureRecognizerStateBegan || os == UIGestureRecognizerStateChanged || os == UIGestureRecognizerStateEnded) { who = o; break; }
        }
    } @catch (__unused NSException *e) { who = nil; }
    BOOL cancelled = st == UIGestureRecognizerStateCancelled && (old == UIGestureRecognizerStateBegan || old == UIGestureRecognizerStateChanged);
    BOOL stolen = st == UIGestureRecognizerStateFailed && who && (![who isKindOfClass:[UITapGestureRecognizer class]] || (lp && held >= 0.3));
    BOOL starved = st == UIGestureRecognizerStateFailed && lp && !who && held >= ((UILongPressGestureRecognizer *)g).minimumPressDuration + 0.05;
    if (!cancelled && !stolen && !starved) return;
    NSString *line = [NSString stringWithFormat:@"bottom gr lost who=%@ whoView=%@ kind=%@ st=%@->%@ held=%.2f view=%@(%p) touch=%@ en=%d", who ? WCGShortCls(who) : (starved ? @"none(starved)" : @"none"),
        who ? WCGShortCls(who.view) : @"-", kind ?: @"?", WCGGRStateName(old), WCGGRStateName(st), held, WCGShortCls(g.view), (__bridge void *)g.view, touch ? WCGShortCls(touch.view) : @"-", g.enabled ? 1 : 0];
    if (!WCGDiagChanged(@"bottom.gr.lost", [NSString stringWithFormat:@"%@|%@|%@|%@", kind, who ? WCGShortCls(who) : @"-", WCGGRStateName(st), WCGShortCls(g.view)])) return;
    n++;
    WCGDiagLog(line);
}
@interface WCGBottomLPGR ()
@property (nonatomic) CFTimeInterval wcgT0;
@property (nonatomic, weak) UITouch *wcgTouch;
@end
@implementation WCGBottomLPGR
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.state == UIGestureRecognizerStatePossible) { self.wcgT0 = CACurrentMediaTime(); self.wcgTouch = touches.anyObject; }
    [super touchesBegan:touches withEvent:event];
}
- (void)setState:(UIGestureRecognizerState)state {
    UIGestureRecognizerState old = self.state;
    [super setState:state];
    @try { WCGBottomGRStateNote(self, old, state, self.wcgTouch, self.wcgT0, self.wcgKind); } @catch (__unused NSException *e) {}
}
- (void)reset { [super reset]; self.wcgT0 = 0; self.wcgTouch = nil; }
@end
@interface WCGBottomSwipeGR ()
@property (nonatomic) CFTimeInterval wcgT0;
@property (nonatomic, weak) UITouch *wcgTouch;
@end
@implementation WCGBottomSwipeGR
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.state == UIGestureRecognizerStatePossible) { self.wcgT0 = CACurrentMediaTime(); self.wcgTouch = touches.anyObject; }
    [super touchesBegan:touches withEvent:event];
}
- (void)setState:(UIGestureRecognizerState)state {
    UIGestureRecognizerState old = self.state;
    [super setState:state];
    @try { WCGBottomGRStateNote(self, old, state, self.wcgTouch, self.wcgT0, self.wcgKind); } @catch (__unused NSException *e) {}
}
- (void)reset { [super reset]; self.wcgT0 = 0; self.wcgTouch = nil; }
@end
// 0.0-6 r5：输入框左右滑。右滑＝粘贴剪贴板，左滑＝清空输入框文字。
// 手势挂在输入框（MMGrowTextView）上，和输入框自带的滚动/选字手势同时识别，互不抢。
static char kWCGInputSwipeToolKey;
static char kWCGInputSwipeInstalledKey;
@interface WCGInputSwipeHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onSwipe:(UISwipeGestureRecognizer *)g;
@end
@implementation WCGInputSwipeHandler
+ (instancetype)shared {
    static WCGInputSwipeHandler *h = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [WCGInputSwipeHandler new]; });
    return h;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other { return YES; }
// 0.1-4m-e 第 2 项：不等别人失败、也不让别人等我们
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
// r27：诊断：我们的输入框滑动手势到底有没有收到触摸（每个进程前 10 次）
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    static int n = 0;
    if (n < 10 && [g isKindOfClass:[UISwipeGestureRecognizer class]] && ((UISwipeGestureRecognizer *)g).direction == UISwipeGestureRecognizerDirectionLeft) {
        n++;
        WCGDiagLog([NSString stringWithFormat:@"input swipe gr touch view=%@ on=%@ en=%d", WCGShortCls(touch.view), WCGShortCls(g.view), WCGInputSwipeEnabled() ? 1 : 0]);
    }
    return YES;
}
- (void)onSwipe:(UISwipeGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded || !WCGInputSwipeEnabled()) return;
    @try {
        id tool = objc_getAssociatedObject(g, &kWCGInputSwipeToolKey);
        UIView *grow = g.view;
        if (g.direction == UISwipeGestureRecognizerDirectionLeft) {
            WCGHapticTick();
            if (tool) WCGClearInputBoxFromToolView(tool);
            WCGDiagLog(@"input swipe left: clear");
            return;
        }
        UIPasteboard *pb = [UIPasteboard generalPasteboard];
        if (!pb.hasStrings && !pb.hasImages && !pb.hasURLs) { WCGShowToast(@"剪贴板是空的"); return; }
        UITextView *tv = nil;
        @try { id inner = [grow valueForKey:@"_textView"]; if ([inner isKindOfClass:[UITextView class]]) tv = inner; } @catch (__unused NSException *e) {}
        if (!tv) tv = WCGFindTextViewInView(grow);
        if (!tv) { WCGDiagLog(@"input swipe right: no textView"); return; }
        WCGHapticTick();
        if (!tv.isFirstResponder) [tv becomeFirstResponder];
        // 走输入框自己的 paste:，图片也由微信自己处理（会弹它的发图确认）
        dispatch_async(dispatch_get_main_queue(), ^{
            @try { [tv paste:nil]; } @catch (__unused NSException *e) {}
            WCGDiagLog([NSString stringWithFormat:@"input swipe right: paste str=%d img=%d", pb.hasStrings, pb.hasImages]);
        });
    } @catch (__unused NSException *e) {}
}
@end
// r27：自愈。不再只看输入框上的「装过」记号：每次都核对这个输入框上真的挂着我们的左 / 右两个滑动手势、
// 而且它们记的输入栏就是现在这个；缺了 / 换了输入栏 / 被关掉就把我们的旧手势拿掉重装。返回 YES = 这次装了。
static char kWCGInputSwipeGRKey;      // 手势上：我们的输入框滑动手势
static char kWCGInputSwipeGrowKey;    // 输入栏上：装着滑动手势的输入框（弱引用盒子，审计用）
static id WCGInputSwipeGrowOf(id toolView) {
    id grow = nil;
    @try { if ([toolView respondsToSelector:@selector(textView)]) grow = [toolView textView]; } @catch (__unused NSException *e) { grow = nil; }
    if (![grow isKindOfClass:[UIView class]]) { grow = nil; @try { if ([toolView respondsToSelector:@selector(getGrowTextView)]) grow = [toolView getGrowTextView]; } @catch (__unused NSException *e) { grow = nil; } }
    if (![grow isKindOfClass:[UIView class]]) { grow = nil; @try { grow = [toolView valueForKey:@"_textView"]; } @catch (__unused NSException *e) { grow = nil; } }
    return [grow isKindOfClass:[UIView class]] ? grow : nil;
}
static BOOL WCGInputSwipeHealthy(UIView *gv, id toolView) {
    BOOL l = NO, r = NO;
    for (UIGestureRecognizer *g in gv.gestureRecognizers) {
        if (!objc_getAssociatedObject(g, &kWCGInputSwipeGRKey) || ![g isKindOfClass:[UISwipeGestureRecognizer class]]) continue;
        if (objc_getAssociatedObject(g, &kWCGInputSwipeToolKey) != toolView) return NO;
        if (!g.enabled) g.enabled = YES;
        if (g.delegate != [WCGInputSwipeHandler shared]) g.delegate = [WCGInputSwipeHandler shared];   // 0.1-4m-e
        UISwipeGestureRecognizerDirection d = ((UISwipeGestureRecognizer *)g).direction;
        if (d == UISwipeGestureRecognizerDirectionLeft) l = YES;
        else if (d == UISwipeGestureRecognizerDirectionRight) r = YES;
    }
    return l && r;
}
static BOOL WCGInstallInputSwipe(id toolView) {
    if (!toolView) return NO;
    id grow = WCGInputSwipeGrowOf(toolView);
    if (!grow) return NO;
    UIView *gv = (UIView *)grow;
    // 0.1-4m-e：不看「装过」记号，只看手势真的挂着（记号还在但手势没了照样重装）
    if (WCGInputSwipeHealthy(gv, toolView)) {
        WCGPlusRefSet(toolView, &kWCGInputSwipeGrowKey, gv);
        return NO;
    }
    UIView *oldGrow = WCGPlusRefGet(toolView, &kWCGInputSwipeGrowKey);
    BOOL had = objc_getAssociatedObject(gv, &kWCGInputSwipeInstalledKey) != nil;
    for (UIGestureRecognizer *g in [gv.gestureRecognizers copy]) if (objc_getAssociatedObject(g, &kWCGInputSwipeGRKey)) [gv removeGestureRecognizer:g];
    WCGInputSwipeHandler *h = [WCGInputSwipeHandler shared];
    for (NSNumber *dir in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight)]) {
        WCGBottomSwipeGR *sw = [[WCGBottomSwipeGR alloc] initWithTarget:h action:@selector(onSwipe:)];
        sw.wcgKind = dir.unsignedIntegerValue == UISwipeGestureRecognizerDirectionLeft ? @"fieldL" : @"fieldR";
        WCGBottomGRSetTool(sw, toolView);
        sw.direction = (UISwipeGestureRecognizerDirection)dir.unsignedIntegerValue;
        sw.delegate = h;
        sw.cancelsTouchesInView = NO;
        objc_setAssociatedObject(sw, &kWCGInputSwipeToolKey, toolView, OBJC_ASSOCIATION_ASSIGN);
        objc_setAssociatedObject(sw, &kWCGInputSwipeGRKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [gv addGestureRecognizer:sw];
    }
    objc_setAssociatedObject(gv, &kWCGInputSwipeInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGPlusRefSet(toolView, &kWCGInputSwipeGrowKey, gv);
    static int nInst = 0;
    if (WCGBottomFirstLog(toolView, 1) || nInst < 12) {
        nInst++;
        WCGDiagLog([NSString stringWithFormat:@"input swipe install grow=%@(%p) healed=%d replaced=%d tool=%p", WCGShortCls(gv), (__bridge void *)gv, had ? 1 : 0, (oldGrow && oldGrow != gv) ? 1 : 0, (__bridge void *)toolView]);
    }
    return YES;
}
// ---------- r21：「+」重新找（微信热更新后「+」可能换了类 / 换了实例 / 不是 UIButton） ----------
// 旧做法只在 didMoveToWindow 里认 attachmentButton 且必须是 UIButton，手势目标是输入栏自己；
// 按钮被重建或换类以后长按、左滑都没了。r21：
//  按顺序找：(a) attachmentButton / _attachmentButton（KVC、实例变量，任何 UIView 类）
//           (b) 输入栏里 target-action 含 onAttachmentModeChangeButtonClicked: 的 UIControl
//           (c) accessibilityLabel 「更多功能」/ More
//           (d) 输入栏里最右边可点的控件
//  didMoveToWindow + layoutSubviews（节流）都装；找到的视图换了就装到新的上；同一个视图只装一次（关联对象标记）。
//  手势目标是我们自己的 WCGPlusHandler：长按直接开设置面板，左滑直接清输入框；短按不碰（还是微信的）。
char kWCGPlusR21MarkKey;   // 视图 / 手势上：我们装的
char kWCGPlusR21RefKey;    // 输入栏上：当前「+」（弱引用盒子）
static char kWCGPlusR21TimeKey;   // 输入栏上：上次查找时间
// r27：日志上限按输入栏实例（不再是整个进程 12 条）；树每个输入栏记一次
static char kWCGPlusLogFindKey, kWCGPlusLogInstKey, kWCGPlusTreeKey;
@interface WCGPlusHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onLongPress:(UILongPressGestureRecognizer *)g;
- (void)onSwipe:(UISwipeGestureRecognizer *)g;
@end
@implementation WCGPlusHandler
+ (instancetype)shared {
    static WCGPlusHandler *h = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [WCGPlusHandler new]; });
    return h;
}
// r27：诊断：「+」上我们的手势收到触摸没有（每个进程前 10 次；收到了却没有 fire = 被别的手势抢走 / 提前失败）
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    static int n = 0;
    if (n < 10 && [g isKindOfClass:[UILongPressGestureRecognizer class]]) {
        n++;
        WCGDiagLog([NSString stringWithFormat:@"plus gr touch view=%@ on=%@(%p) en=%d", WCGShortCls(touch.view), WCGShortCls(g.view), (__bridge void *)g.view, WCGPlusLongPressEnabled() ? 1 : 0]);
    }
    return YES;
}
// 0.1-4m-e 第 2 项：不被挡住：除了点按都同时识别（长按开始时点按照常失败 = 松手不再开面板 / 菜单；左滑认出来时点按本来就失败），
//   不等别人失败、也不让别人（微信 / ⊕ 菜单的点按）等我们
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return ![o isKindOfClass:[UITapGestureRecognizer class]]; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if ([g isKindOfClass:[UILongPressGestureRecognizer class]]) {
        BOOL en = WCGPlusLongPressEnabled();
        WCGDiagLog([NSString stringWithFormat:@"plus lp fire enabled=%d", en ? 1 : 0]);
        return en;   // 关着：不开始，短按/长按都还是微信自己的
    }
    if ([g isKindOfClass:[UISwipeGestureRecognizer class]]) return WCGPlusSwipeClearEnabled();
    return YES;
}
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    @try {
        if (!WCGPlusLongPressEnabled()) return;
        UIView *pv = g.view;
        // 同一个视图上微信自己的点按手势取消掉（不然松手时还会打开「+」面板）
        for (UIGestureRecognizer *o in pv.gestureRecognizers) {
            if (o == g || objc_getAssociatedObject(o, &kWCGPlusR21MarkKey)) continue;
            if (o.enabled) { o.enabled = NO; o.enabled = YES; }
        }
        if ([pv isKindOfClass:[UIControl class]]) [(UIControl *)pv cancelTrackingWithEvent:nil];
        WCGHapticTick();
        UIView *tool = WCGBottomToolOf(pv);   // 0.1-4m-e：挪进玻璃的按原父视图 / 手势记着的输入栏
        UIViewController *chatVC = nil;
        if (tool && [tool respondsToSelector:@selector(baseMsgContentViewController)]) {
            id vc = [(MMInputToolView *)tool baseMsgContentViewController];
            if ([vc isKindOfClass:[UIViewController class]]) chatVC = (UIViewController *)vc;
        }
        if (!chatVC) {
            chatVC = WCGOwnerVCOf(pv);   // 0.1-2n：共用
        }
        if (!chatVC) { WCGDiagLog(@"plus lp push top=none"); return; }
        UIViewController *top = chatVC.navigationController ?: chatVC;
        while (top.presentedViewController) top = top.presentedViewController;
        WCGDiagLog([NSString stringWithFormat:@"plus lp push top=%@", NSStringFromClass([top class])]);
        // v43：键盘开着先收起，返回时再弹回来
        UITextView *inputTV = WCGFindInputTextView(chatVC);
        gWCGRestoreKeyboard = (inputTV && [inputTV isFirstResponder]);
        if (gWCGRestoreKeyboard) [inputTV resignFirstResponder];
        WCGPushSettingsPage(chatVC);
    } @catch (NSException *e) {
        WCGDiagLog([NSString stringWithFormat:@"plus lp exception %@", e.name]);
    }
}
- (void)onSwipe:(UISwipeGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    @try {
        if (!WCGPlusSwipeClearEnabled()) return;
        UIView *tool = WCGBottomToolOf(g.view);   // 0.1-4m-e
        if (!tool) { WCGDiagLog(@"plus swipe clear: no input bar"); return; }
        WCGHapticTick();
        WCGClearInputBoxFromToolView(tool);
        WCGDiagLog(@"plus swipe clear");
    } @catch (NSException *e) {
        WCGDiagLog([NSString stringWithFormat:@"plus swipe exception %@", e.name]);
    }
}
@end
static BOOL WCGPlusUsable(UIView *v, UIView *tool) {
    if (!v || !tool || v == tool || ![v isKindOfClass:[UIView class]]) return NO;
    if (!WCGBottomInTool(v, tool)) return NO;   // 0.1-4m-e：挪进玻璃的按原父视图算
    if (v.hidden || v.alpha < 0.01) return NO;
    return v.bounds.size.width >= 10 && v.bounds.size.height >= 10;
}
static BOOL WCGPlusHasAttachAction(UIControl *c) {
    BOOL hit = NO;
    @try {
        for (id t in [c allTargets]) {
            NSArray *acts = [c actionsForTarget:t forControlEvent:UIControlEventAllEvents];
            for (NSString *a in acts) {
                if ([a isKindOfClass:[NSString class]] && [a containsString:@"AttachmentModeChange"]) { hit = YES; break; }
            }
            if (hit) break;
        }
    } @catch (__unused NSException *e) { hit = NO; }
    return hit;
}
static BOOL WCGPlusLabelMatch(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || !s.length) return NO;
    if ([s containsString:@"更多功能"]) return YES;
    return [s isEqualToString:@"More"] || [s hasPrefix:@"More "];
}
static BOOL WCGPlusSkipSubtree(UIView *x) {
    if ([x isKindOfClass:[UITextView class]] || [x isKindOfClass:[UITextField class]]) return YES;
    return WCGClassNameHas([x class], @"GrowTextView", 0);
}
static BOOL WCGPlusTappable(UIView *x) {
    if ([x isKindOfClass:[UIControl class]]) return ((UIControl *)x).enabled;
    for (UIGestureRecognizer *g in x.gestureRecognizers) {
        if ([g isKindOfClass:[UITapGestureRecognizer class]] && !objc_getAssociatedObject(g, &kWCGPlusR21MarkKey)) return YES;
    }
    return NO;
}
// 找到的视图不接触摸（装饰图）：往上找一个接触摸、不太大的祖先
static UIView *WCGPlusTouchHost(UIView *v, UIView *tool) {
    UIView *x = v;
    while (x && x != tool && !x.userInteractionEnabled) x = x.superview;
    if (!x || x == tool || x.bounds.size.width > 90 || x.bounds.size.height > 90) return nil;
    return x;
}
// 0.1-4m-e：玻璃代码认的 ⊕（WCGGlassBtnRegister 名字 plus；它在 WCGPlusFind 的结果右边还有更靠右的就用那颗）和我们认的可能不是同一颗。
//   触摸 / 自愈时看到「玻璃叫 plus 的那颗」不是我们记着的 ⊕ → 记成提示（输入栏上弱引用）；找 ⊕ 时提示还能用、在 (a) 右边（> 4pt）或 (a) 不能用 → 用它（via=g）。
static char kWCGBottomPlusHintKey;
static UIView *WCGBottomGlassNamed(UIView *tool, NSString *name) {
    if (!tool || !name) return nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[tool, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 800) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != tool) {
            if (x.hidden || x.alpha < 0.01) continue;
            if (![x isKindOfClass:[UIVisualEffectView class]] && x.userInteractionEnabled && [WCGGlassName(x) isEqualToString:name] && x.window) return x;
        }
        if (d < 10) for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    return nil;
}
static BOOL WCGPlusUsable(UIView *v, UIView *tool);
static UIView *WCGPlusHintGet(UIView *tool, UIView *a) {
    UIView *hint = WCGPlusRefGet(tool, &kWCGBottomPlusHintKey);
    if (!hint || hint == a || !hint.window || hint.window != tool.window || !hint.userInteractionEnabled || !WCGPlusUsable(hint, tool)) return nil;
    if (![WCGGlassName(hint) isEqualToString:@"plus"]) return nil;
    if (a && a.window) {
        CGFloat hx = CGRectGetMidX([hint convertRect:hint.bounds toView:tool]), ax = CGRectGetMidX([a convertRect:a.bounds toView:tool]);
        if (hx <= ax + 4) return nil;
    }
    return hint;
}
UIView *WCGPlusFind(UIView *tool, NSString **via) {
    if (!tool) return nil;
    UIView *v = nil;
    // (a) attachmentButton / _attachmentButton
    @try {
        if ([tool respondsToSelector:@selector(attachmentButton)]) {
            id b = [(MMInputToolView *)tool attachmentButton];
            if ([b isKindOfClass:[UIView class]]) v = (UIView *)b;
        }
    } @catch (__unused NSException *e) { v = nil; }
    if (!WCGPlusUsable(v, tool)) {
        v = nil;
        @try { id b = [tool valueForKey:@"_attachmentButton"]; if ([b isKindOfClass:[UIView class]]) v = (UIView *)b; } @catch (__unused NSException *e) { v = nil; }
    }
    if (!WCGPlusUsable(v, tool)) {
        v = nil;
        @try {
            Ivar iv = class_getInstanceVariable([tool class], "_attachmentButton");
            if (!iv) iv = class_getInstanceVariable([tool class], "attachmentButton");
            const char *ty = iv ? ivar_getTypeEncoding(iv) : NULL;
            if (ty && ty[0] == '@') {
                id b = object_getIvar(tool, iv);
                if ([b isKindOfClass:[UIView class]]) v = (UIView *)b;
            }
        } @catch (__unused NSException *e) { v = nil; }
    }
    if (WCGPlusUsable(v, tool)) {
        UIView *h = v.userInteractionEnabled ? v : WCGPlusTouchHost(v, tool);
        if (h) {
            UIView *hint = WCGPlusHintGet(tool, h);   // 0.1-4m-e
            if (hint) { if (via) *via = @"g"; return hint; }
            if (via) *via = @"a"; return h;
        }
    }
    { UIView *hint = WCGPlusHintGet(tool, nil); if (hint) { if (via) *via = @"g"; return hint; } }   // 0.1-4m-e：(a) 不能用
    // (b)(c)(d) 一次遍历
    // 0.1-4m-e：深度 6 → 10、最多 800 个（挪进玻璃 contentView 的按钮在深度 7：输入栏 → 容器 → 按钮行 → 玻璃容器 → contentView → 圆玻璃 → contentView → 按钮）；
    //   我们自己的视图（tag 9431–9480：玻璃 / ⤢）不当候选，但往里找
    UIView *byAction = nil, *byLabel = nil, *rightmost = nil;
    CGFloat bestX = -1;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[tool, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 800) {
        NSArray *e = q[i++];
        UIView *x = e[0];
        int d = [e[1] intValue];
        if (x != tool && !(x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR26)) {
            if (x.hidden || x.alpha < 0.01) continue;
            if (WCGPlusSkipSubtree(x)) continue;
            if (!byAction && [x isKindOfClass:[UIControl class]] && WCGPlusUsable(x, tool) && WCGPlusHasAttachAction((UIControl *)x)) byAction = x;
            if (!byLabel && WCGPlusUsable(x, tool) && WCGPlusLabelMatch(x.accessibilityLabel)) byLabel = x;
            if (WCGPlusUsable(x, tool) && x.userInteractionEnabled && WCGPlusTappable(x) && x.bounds.size.width <= 80 && x.bounds.size.height <= 80) {
                CGRect r = [x convertRect:x.bounds toView:tool];
                if (CGRectGetMaxX(r) > bestX + 0.5) { bestX = CGRectGetMaxX(r); rightmost = x; }
            }
        }
        else if (x != tool && (x.hidden || x.alpha < 0.01)) continue;
        if (d < 10) for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    if (byAction) { if (via) *via = @"b"; return byAction; }
    if (byLabel) {
        UIView *h = byLabel.userInteractionEnabled ? byLabel : WCGPlusTouchHost(byLabel, tool);
        if (h) { if (via) *via = @"c"; return h; }
    }
    if (rightmost) { if (via) *via = @"d"; return rightmost; }
    return nil;
}
static void WCGPlusLogTree(UIView *tool) {
    if (!WCGDiagVerbose()) return;   // 0.0-8：详细诊断
    NSMutableString *ms = [NSMutableString stringWithFormat:@"plus tree %@ %@:", NSStringFromClass([tool class]), NSStringFromCGRect(tool.frame)];
    NSMutableArray *st = [NSMutableArray array];
    for (UIView *sv in [tool.subviews reverseObjectEnumerator]) [st addObject:@[sv, @1]];
    int n = 0;
    while (st.count && n < 80 && ms.length < 3000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0];
        int d = [e[1] intValue];
        n++;
        [ms appendFormat:@" | L%d %@%@%@ %@", d, NSStringFromClass([x class]), x.hidden ? @"(h)" : @"", x.accessibilityLabel.length ? [NSString stringWithFormat:@"[%@]", x.accessibilityLabel] : @"", NSStringFromCGRect(x.frame)];
        if (d < 3) for (UIView *sv in [x.subviews reverseObjectEnumerator]) [st addObject:@[sv, @(d + 1)]];
    }
    WCGDiagLog(ms);
}
// r27：我们的两个手势（长按 + 左滑，kWCGPlusR21MarkKey）是不是真的还挂在这个视图上、开着。
// r21–r26 只看视图上的记号：手势被拿掉 / 视图被重用后记号还在，就再也不装了。
static void WCGPlusOurGRs(UIView *v, BOOL *lp, BOOL *sw) {
    BOOL a = NO, b = NO;
    for (UIGestureRecognizer *g in v.gestureRecognizers) {
        if (!objc_getAssociatedObject(g, &kWCGPlusR21MarkKey)) continue;
        if (!g.enabled) g.enabled = YES;
        if (g.delegate != [WCGPlusHandler shared]) g.delegate = [WCGPlusHandler shared];
        if ([g isKindOfClass:[UILongPressGestureRecognizer class]]) a = YES;
        else if ([g isKindOfClass:[UISwipeGestureRecognizer class]]) b = YES;
    }
    if (lp) *lp = a;
    if (sw) *sw = b;
}
static BOOL WCGPlusHealthy(UIView *v) {
    if (!v || !objc_getAssociatedObject(v, &kWCGPlusR21MarkKey)) return NO;
    BOOL a = NO, b = NO;
    WCGPlusOurGRs(v, &a, &b);
    return a && b;
}
static void WCGPlusRemoveOurs(UIView *v) {
    if (!v) return;
    for (UIGestureRecognizer *g in [v.gestureRecognizers copy]) if (objc_getAssociatedObject(g, &kWCGPlusR21MarkKey)) [v removeGestureRecognizer:g];
    objc_setAssociatedObject(v, &kWCGPlusR21MarkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// 返回 YES = 这次真的装了（没装过 / 缺了一个 / 记号在但手势没了）
// 0.1-4m-e：手势类换成 WCGBottomLPGR / WCGBottomSwipeGR（记「哪一种」、识别不到记 `bottom gr lost`），手势上记着输入栏
static BOOL WCGPlusInstallOn(UIView *v, UIView *tool) {
    if (!v) return NO;
    if (WCGPlusHealthy(v)) { for (UIGestureRecognizer *g in v.gestureRecognizers) if (objc_getAssociatedObject(g, &kWCGPlusR21MarkKey)) WCGBottomGRSetTool(g, tool); return NO; }
    WCGPlusRemoveOurs(v);   // 只剩半套的先拿掉，避免重复
    WCGPlusHandler *h = [WCGPlusHandler shared];
    WCGBottomLPGR *lp = [[WCGBottomLPGR alloc] initWithTarget:h action:@selector(onLongPress:)];
    lp.wcgKind = @"plusLP";
    lp.minimumPressDuration = 0.5;
    lp.delegate = h;
    objc_setAssociatedObject(lp, &kWCGPlusR21MarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGBottomGRSetTool(lp, tool);
    [v addGestureRecognizer:lp];
    WCGBottomSwipeGR *sw = [[WCGBottomSwipeGR alloc] initWithTarget:h action:@selector(onSwipe:)];
    sw.wcgKind = @"plusSW";
    sw.direction = UISwipeGestureRecognizerDirectionLeft;
    sw.delegate = h;
    objc_setAssociatedObject(sw, &kWCGPlusR21MarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGBottomGRSetTool(sw, tool);
    [v addGestureRecognizer:sw];
    objc_setAssociatedObject(v, &kWCGPlusR21MarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}
// 现在记着的「+」还能用吗：在这个输入栏里、在窗口里、看得见、整条往上都接触摸、手势都在
static BOOL WCGPlusCurOK(UIView *tool, UIView *cur) {
    if (!cur || !cur.window || cur.window != tool.window || !WCGBottomInTool(cur, tool)) return NO;   // 0.1-4m-e：挪进玻璃的按原父视图算
    for (UIView *x = cur; x && x != tool; x = x.superview) if (x.hidden || x.alpha < 0.01 || !x.userInteractionEnabled) return NO;
    return WCGPlusHealthy(cur);
}
// 0.1-4m-e：返回 YES = 这次真的装了（或换到了新的 ⊕ 上）；每个输入栏实例第一次找到 / 第一次装必记（不受 r27 的 400 行总上限）
static BOOL WCGPlusEnsure(UIView *tool, NSString *from) {
    if (!tool || !tool.window) return NO;
    UIView *cur = WCGPlusRefGet(tool, &kWCGPlusR21RefKey);
    NSString *via = nil;
    UIView *found = WCGPlusFind(tool, &via);
    if (!found) {
        if (!objc_getAssociatedObject(tool, &kWCGPlusTreeKey)) { objc_setAssociatedObject(tool, &kWCGPlusTreeKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); WCGPlusLogTree(tool); }
        if (WCGBottomFirstLog(tool, 4)) WCGDiagLog([NSString stringWithFormat:@"plus find none from=%@ tool=%p", from ?: @"?", (__bridge void *)tool]);
        return NO;
    }
    @try { WCGPlusMenuTapEnsure(tool, found); } @catch (__unused NSException *e) {}   // 0.1-4b：tag 81 认加号实例（我们的点按 / 停用微信的点按；关着 = 换回）
    BOOL marked = objc_getAssociatedObject(found, &kWCGPlusR21MarkKey) != nil;
    BOOL healthy = WCGPlusHealthy(found);
    if (found == cur && healthy) return NO;
    if (cur && cur != found) WCGPlusRemoveOurs(cur);   // r27：换了视图：旧视图上的手势和记号拿掉（它可能被重用到别处）
    if (found != cur && (WCGBottomFirstLog(tool, 5) || WCGBarLogTake(tool, &kWCGPlusLogFindKey, 12))) {
        WCGDiagLog([NSString stringWithFormat:@"plus find via=%@ cls=%@ frame=%@ tool=%p", via ?: @"?", NSStringFromClass([found class]), NSStringFromCGRect([found convertRect:found.bounds toView:tool]), (__bridge void *)tool]);
    }
    BOOL inst = WCGPlusInstallOn(found, tool);
    WCGPlusRefSet(tool, &kWCGPlusR21RefKey, found);
    WCGWeakBox *box = objc_getAssociatedObject(tool, &kWCGPlusR21RefKey);
    box.via = via;
    if (inst && (WCGBottomFirstLog(tool, 0) || WCGBarLogTake(tool, &kWCGPlusLogInstKey, 12))) {
        WCGDiagLog([NSString stringWithFormat:@"plus lp install from=%@ via=%@ cls=%@(%p) replaced=%d healed=%d adopted=%d tool=%p", from ?: @"?", via ?: @"?", NSStringFromClass([found class]), (__bridge void *)found, (cur != nil && cur != found) ? 1 : 0, marked ? 1 : 0, WCGGlassAdoptedSup(found) ? 1 : 0, (__bridge void *)tool]);
    }
    return inst || (cur && cur != found);
}
// layoutSubviews 里：「+」好好的 → 1 秒一次；不好（没记着 / 不可见 / 手势没了）→ 0.1 秒一次，节流不再挡住该装的
static void WCGPlusEnsureThrottled(UIView *tool) {
    if (!tool || !tool.window) return;
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *last = objc_getAssociatedObject(tool, &kWCGPlusR21TimeKey);
    BOOL have = WCGPlusCurOK(tool, WCGPlusRefGet(tool, &kWCGPlusR21RefKey));
    if (last && now - [last doubleValue] < (have ? 1.0 : 0.1)) return;
    objc_setAssociatedObject(tool, &kWCGPlusR21TimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WCGPlusEnsure(tool, @"layout");
    WCGInstallInputSwipe(tool);   // r27：输入框滑动也一起核对（换了输入框 / 手势没了就重装）
}

// r27：自愈：「+」手势、输入框滑动手势都核对一遍（不节流）。didMoveToWindow、聊天页 viewDidAppear 调。
// 0.1-4m-e：手势部分挪到 WCGBottomHeal（不节流、不看旧记号、每样都核对真的挂在现在这个视图上，修了记 `bottom gr heal`）
static void WCGInputBarHeal(UIView *tool, NSString *from) {
    if (!tool || !tool.window) return;
    @try { WCGChatInputGlassStripIfStale(tool); } @catch (__unused NSException *e) {}
    WCGBottomHeal(tool, from);
}
// r27：聊天页里看得见的输入栏（先问聊天页自己，再按层找；要在窗口里）
UIView *WCGChatToolOf(UIViewController *vc) {
    Class tc = WCGClsInputTool();
    if (!tc || !vc.isViewLoaded) return nil;
    for (NSString *k in @[@"inputToolView", @"m_inputToolView", @"toolView", @"m_toolView"]) {
        BOOL has = [vc respondsToSelector:NSSelectorFromString(k)] || class_getInstanceVariable([vc class], k.UTF8String) != NULL ||
                   class_getInstanceVariable([vc class], [@"_" stringByAppendingString:k].UTF8String) != NULL;
        if (!has) continue;
        id o = nil;
        @try { o = [vc valueForKey:k]; } @catch (__unused NSException *e) { o = nil; }
        if ([o isKindOfClass:tc] && [(UIView *)o window] && [(UIView *)o isDescendantOfView:vc.view]) return o;
    }
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[vc.view, @0]];
    NSUInteger qi = 0;
    while (qi < q.count && qi < 1500) {
        NSArray *e = q[qi++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if ([x isKindOfClass:tc]) { if (x.window && !x.hidden) return x; continue; }
        if (d >= 8 || [x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;
        for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    return nil;
}
static NSString *WCGGRStateName(UIGestureRecognizerState st) {
    switch (st) {
        case UIGestureRecognizerStatePossible: return @"P";
        case UIGestureRecognizerStateBegan: return @"B";
        case UIGestureRecognizerStateChanged: return @"C";
        case UIGestureRecognizerStateEnded: return @"E";
        case UIGestureRecognizerStateCancelled: return @"X";
        case UIGestureRecognizerStateFailed: return @"F";
        default: return @"?";
    }
}
// r27：审计（每次聊天页出现、每个输入栏一条，不设上限）
static void WCGInputBarAudit(UIView *tool, NSString *from) {
    if (!tool) return;
    UIView *plus = WCGPlusRefGet(tool, &kWCGPlusR21RefKey);
    WCGWeakBox *box = objc_getAssociatedObject(tool, &kWCGPlusR21RefKey);
    NSMutableString *grs = [NSMutableString string];
    for (UIGestureRecognizer *g in plus.gestureRecognizers) {
        if (grs.length > 220) { [grs appendString:@",…"]; break; }
        [grs appendFormat:@"%@%@%@:%d:%@", grs.length ? @"," : @"", objc_getAssociatedObject(g, &kWCGPlusR21MarkKey) ? @"*" : @"", WCGShortCls(g), g.enabled ? 1 : 0, WCGGRStateName(g.state)];
    }
    NSString *chain = plus ? @"ok" : @"none";
    for (UIView *x = plus; x; x = x.superview) {
        if (x.hidden || x.alpha < 0.01 || !x.userInteractionEnabled) {
            chain = [NSString stringWithFormat:@"%@(a=%.2f h=%d ui=%d)", WCGShortCls(x), x.alpha, x.hidden ? 1 : 0, x.userInteractionEnabled ? 1 : 0];
            break;
        }
        if (x == tool) break;
    }
    // 输入栏里我们自己的视图（tag 9431–9480）
    NSCountedSet *tags = [NSCountedSet set];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tool, @0]];
    int gd = 0;
    while (st.count && gd++ < 400) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != tool && x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR26) [tags addObject:@(x.tag)];
        if (d < 6) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
    }
    NSMutableString *ours = [NSMutableString string];
    for (NSNumber *t in [[tags allObjects] sortedArrayUsingSelector:@selector(compare:)]) [ours appendFormat:@"%@%@x%lu", ours.length ? @"," : @"", t, (unsigned long)[tags countForObject:t]];
    // 点在「+」/ 输入框中心时窗口实际命中的视图
    NSString *hit = @"-", *hitT = @"-";
    UIWindow *w = tool.window;
    UIView *grow = WCGPlusRefGet(tool, &kWCGInputSwipeGrowKey);
    @try {
        if (w && plus.window == w) {
            UIView *hv = [w hitTest:[plus convertPoint:CGPointMake(CGRectGetMidX(plus.bounds), CGRectGetMidY(plus.bounds)) toView:w] withEvent:nil];
            hit = [NSString stringWithFormat:@"%@%@", WCGShortCls(hv), (hv == plus || [hv isDescendantOfView:plus]) ? @"(=plus)" : @"(OTHER)"];
        }
        if (w && grow.window == w) {
            UIView *hv = [w hitTest:[grow convertPoint:CGPointMake(CGRectGetMidX(grow.bounds), CGRectGetMidY(grow.bounds)) toView:w] withEvent:nil];
            hitT = [NSString stringWithFormat:@"%@%@", WCGShortCls(hv), (hv == grow || [hv isDescendantOfView:grow]) ? @"(=field)" : @"(OTHER)"];
        }
    } @catch (__unused NSException *e) {}
    NSUInteger swN = 0;
    for (UIGestureRecognizer *g in grow.gestureRecognizers) if (objc_getAssociatedObject(g, &kWCGInputSwipeGRKey)) swN++;
    if (!WCGDiagChanged(@"input.audit", [NSString stringWithFormat:@"%@|%@|%@|%d|%@|%@|%@|%@|%d|%lu|%@", from ?: @"?", plus ? WCGShortCls(plus) : @"none", box.via ?: @"-",
        objc_getAssociatedObject(plus, &kWCGPlusR21MarkKey) ? 1 : 0, grs.length ? grs : @"-", chain, hit, ours.length ? ours : @"-", WCGChatInputGlassIsOn(tool) ? 1 : 0, (unsigned long)swN, hitT])) return;   // 0.1-2z：变了才记（不看指针）
    WCGDiagLog([NSString stringWithFormat:@"input audit from=%@ tool=%p win=%d plus=%@(%p) via=%@ marked=%d grs=%@ chain=%@ hit=%@ ours=%@ glassOn=%d swipe=%@ swN=%lu hitT=%@",
        from ?: @"?", (__bridge void *)tool, tool.window ? 1 : 0, plus ? WCGShortCls(plus) : @"none", (__bridge void *)plus, box.via ?: @"-",
        objc_getAssociatedObject(plus, &kWCGPlusR21MarkKey) ? 1 : 0, grs.length ? grs : @"-", chain, hit, ours.length ? ours : @"-",
        WCGChatInputGlassIsOn(tool) ? 1 : 0, (grow && swN) ? WCGShortCls(grow) : @"none", (unsigned long)swN, hitT]);
}
// ================= 0.1-4m-e：底栏手势自愈 + 诊断 =================
// 我们的手势（记号认）：⊕ 长按 / 左滑（kWCGPlusR21MarkKey）、⊕ 下滑换行、表情长按、输入框左右滑。⊕ 菜单的点按另算（pmTap）。
static BOOL WCGBottomIsOurGR(UIGestureRecognizer *g) {
    if (!g) return NO;
    return objc_getAssociatedObject(g, &kWCGPlusR21MarkKey) || objc_getAssociatedObject(g, &kWCGInputSwipeGRKey) || WCGEmojiIsOurLP(g) || WCGEmojiIsOurNL(g);
}
static NSString *WCGBottomGRKind(UIGestureRecognizer *g) {
    if ([g isKindOfClass:[WCGBottomLPGR class]] && ((WCGBottomLPGR *)g).wcgKind) return ((WCGBottomLPGR *)g).wcgKind;
    if ([g isKindOfClass:[WCGBottomSwipeGR class]] && ((WCGBottomSwipeGR *)g).wcgKind) return ((WCGBottomSwipeGR *)g).wcgKind;
    if (objc_getAssociatedObject(g, &kWCGPlusR21MarkKey)) return [g isKindOfClass:[UILongPressGestureRecognizer class]] ? @"plusLP(old)" : @"plusSW(old)";
    if (objc_getAssociatedObject(g, &kWCGInputSwipeGRKey)) return @"field(old)";
    if (WCGEmojiIsOurLP(g)) return @"emojiLP(old)";
    if (WCGEmojiIsOurNL(g)) return @"plusNL(old)";
    if (WCGPlusMenuIsOurTap(g)) return @"pmTap";
    return nil;
}
static NSString *WCGBottomGRDesc(UIGestureRecognizer *g) {
    NSString *dl = g.delegate ? NSStringFromClass(object_getClass(g.delegate)) : @"-";
    if (dl.length > 24) dl = [dl substringToIndex:24];
    return [NSString stringWithFormat:@"%@:en%d:%@:c%d:d%d:%@", WCGShortCls(g), g.enabled ? 1 : 0, WCGGRStateName(g.state), g.cancelsTouchesInView ? 1 : 0, g.delaysTouchesBegan ? 1 : 0, dl];
}
static char kWCGBottomHealAtKey, kWCGBottomTouchAtKey, kWCGBottomDumpKey, kWCGBottomDisagreeKey;
// 玻璃代码叫 plus 的那颗（或这次碰到的玻璃 plus）不是我们记着的 ⊕ → 记成提示（WCGPlusHintGet 再判能不能用）
static void WCGBottomPlusHintUpdate(UIView *tool, UIView *touched) {
    UIView *gp = touched ?: WCGBottomGlassNamed(tool, @"plus");
    if (!gp || ![WCGGlassName(gp) isEqualToString:@"plus"] || !WCGBottomInTool(gp, tool)) return;
    UIView *cur = WCGPlusRefGet(tool, &kWCGPlusR21RefKey);
    if (gp == cur) return;
    WCGPlusRefSet(tool, &kWCGBottomPlusHintKey, gp);
    if (!objc_getAssociatedObject(tool, &kWCGBottomDisagreeKey)) {
        objc_setAssociatedObject(tool, &kWCGBottomDisagreeKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGWeakBox *box = objc_getAssociatedObject(tool, &kWCGPlusR21RefKey);
        WCGDiagLog([NSString stringWithFormat:@"bottom gr plus disagree glass=%@(%p) ours=%@(%p) via=%@ touched=%d tool=%p", WCGShortCls(gp), (__bridge void *)gp, cur ? WCGShortCls(cur) : @"none", (__bridge void *)cur, box.via ?: @"-", touched ? 1 : 0, (__bridge void *)tool]);
    }
}
void WCGBottomHeal(UIView *tool, NSString *from) {
    if (!tool || !tool.window) return;
    objc_setAssociatedObject(tool, &kWCGBottomHealAtKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableArray *fixed = [NSMutableArray array];
    UIView *plus0 = WCGPlusRefGet(tool, &kWCGPlusR21RefKey);
    @try { WCGBottomPlusHintUpdate(tool, nil); } @catch (__unused NSException *e) {}
    @try { if (WCGPlusEnsure(tool, from)) [fixed addObject:@"plus"]; } @catch (__unused NSException *e) {}
    @try { if (WCGInstallInputSwipe(tool)) [fixed addObject:@"field"]; } @catch (__unused NSException *e) {}
    @try { if (WCGEmojiSearchEnsure(tool, YES)) [fixed addObject:@"emoji"]; } @catch (__unused NSException *e) {}   // 0.0-9
    @try { if (WCGPlusSwipeNLEnsure(tool, YES)) [fixed addObject:@"nl"]; } @catch (__unused NSException *e) {}   // 0.1-2t：加号下滑换行
    objc_setAssociatedObject(tool, &kWCGPlusR21TimeKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!fixed.count) return;
    static int n = 0;
    if (n >= 60) return;
    n++;
    UIView *plus = WCGPlusRefGet(tool, &kWCGPlusR21RefKey);
    WCGWeakBox *box = objc_getAssociatedObject(tool, &kWCGPlusR21RefKey);
    WCGDiagLog([NSString stringWithFormat:@"bottom gr heal from=%@ fixed=%@ plus=%@(%p) via=%@ movedPlus=%d adopted=%d tool=%p", from ?: @"?", [fixed componentsJoinedByString:@","], plus ? WCGShortCls(plus) : @"none", (__bridge void *)plus, box.via ?: @"-",
        (plus0 && plus != plus0) ? 1 : 0, WCGGlassAdoptedSup(plus) ? 1 : 0, (__bridge void *)tool]);
}
// 节流版（聊天页玻璃布局时调：输入栏自己的 layoutSubviews / didMoveToWindow 没被调到也能装上）
void WCGBottomHealTick(UIView *tool, NSString *from) {
    if (!tool || !tool.window) return;
    NSNumber *last = objc_getAssociatedObject(tool, &kWCGBottomHealAtKey);
    if (last && CACurrentMediaTime() - last.doubleValue < 1.0) return;
    WCGBottomHeal(tool, from);
}
// 语音按钮：玻璃叫 voice 的那颗；没有 = 和 ⊕ 同一行最左边的小控件
static UIView *WCGBottomVoiceGuess(UIView *tool, UIView *plus) {
    UIView *v = WCGBottomGlassNamed(tool, @"voice");
    if (v || !plus) return v;
    CGRect pr = [plus convertRect:plus.bounds toView:tool];
    UIView *best = nil; CGFloat bx = CGFLOAT_MAX;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[tool, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 800) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != tool) {
            if (x.hidden || x.alpha < 0.01 || WCGPlusSkipSubtree(x)) continue;
            BOOL oursTag = x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR26;
            if (!oursTag && x != plus && [x isKindOfClass:[UIControl class]] && x.userInteractionEnabled) {
                CGRect r = [x convertRect:x.bounds toView:tool];
                if (r.size.width >= 20 && r.size.width <= 70 && r.size.height >= 20 && r.size.height <= 60 && fabs(CGRectGetMidY(r) - CGRectGetMidY(pr)) < 12 && CGRectGetMinX(r) < bx) { bx = CGRectGetMinX(r); best = x; }
                continue;
            }
        }
        if (d < 10) for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    return best;
}
static void WCGBottomDumpOne(UIView *tool, NSString *from, NSString *name, UIView *v, NSString *via, NSString *extra) {
    if (!v) { WCGDiagLog([NSString stringWithFormat:@"bottom gr dump from=%@ btn=%@ view=none tool=%p", from, name, (__bridge void *)tool]); return; }
    NSMutableString *ours = [NSMutableString string], *grs = [NSMutableString string];
    for (UIGestureRecognizer *g in v.gestureRecognizers) {
        NSString *k = WCGBottomGRKind(g);
        if (k) [ours appendFormat:@"%@%@=%@", ours.length ? @"," : @"", k, WCGBottomGRDesc(g)];
        else if (grs.length < 700) [grs appendFormat:@"%@%@", grs.length ? @"," : @"", WCGBottomGRDesc(g)];
    }
    NSMutableString *anc = [NSMutableString string];
    int n = 0, quiet = 0;
    for (UIView *x = v.superview; x && n < 14 && anc.length < 1400; x = x.superview, n++) {
        if (!x.gestureRecognizers.count) { quiet++; if (x == tool) { [anc appendFormat:@"%@>%@(tool)", anc.length ? @" " : @"", WCGShortCls(x)]; break; } continue; }
        NSMutableString *gl = [NSMutableString string];
        for (UIGestureRecognizer *g in x.gestureRecognizers) if (gl.length < 500) [gl appendFormat:@"%@%@", gl.length ? @"," : @"", WCGBottomGRDesc(g)];
        [anc appendFormat:@"%@>%@%@{%@}", anc.length ? @" " : @"", WCGShortCls(x), x == tool ? @"(tool)" : @"", gl];
        if (x == tool) break;
    }
    NSString *hit = @"-";
    @try {
        UIWindow *w = v.window;
        if (w) {
            UIView *hv = [w hitTest:[v convertPoint:CGPointMake(CGRectGetMidX(v.bounds), CGRectGetMidY(v.bounds)) toView:w] withEvent:nil];
            hit = [NSString stringWithFormat:@"%@(%@)", WCGShortCls(hv), hv == v ? @"self" : ([hv isDescendantOfView:v] ? @"in" : @"OTHER")];
        }
    } @catch (__unused NSException *e) {}
    BOOL vis = v.window && !v.hidden && v.alpha >= 0.01 && v.userInteractionEnabled;
    for (UIView *x = v.superview; x && vis; x = x.superview) { if (x.hidden || x.alpha < 0.01 || !x.userInteractionEnabled) vis = NO; if (x == tool) break; }
    WCGDiagLog([NSString stringWithFormat:@"bottom gr dump from=%@ btn=%@ view=%@(%p) via=%@ win=%d vis=%d inTool=%d adopted=%d%@ ours=%@ grs=%@ anc=%@ quiet=%d hit=%@ tool=%p", from, name, WCGShortCls(v), (__bridge void *)v, via ?: @"-",
        v.window ? 1 : 0, vis ? 1 : 0, WCGBottomInTool(v, tool) ? 1 : 0, WCGGlassAdoptedSup(v) ? 1 : 0, extra ?: @"", ours.length ? ours : @"none", grs.length ? grs : @"-", anc.length ? anc : @"-", quiet, hit, (__bridge void *)tool]);
}
// 每个聊天页一次（不受 WCGDiagChanged / 环形缓冲的 dedupe）：语音 / 表情 / ⊕ / 输入框各一行
static void WCGBottomDumpOnce(UIView *tool, NSString *from) {
    if (!tool || !tool.window) return;
    id owner = nil;
    @try { if ([tool respondsToSelector:@selector(baseMsgContentViewController)]) owner = [(MMInputToolView *)tool baseMsgContentViewController]; } @catch (__unused NSException *e) { owner = nil; }
    if (![owner isKindOfClass:[UIViewController class]]) owner = WCGOwnerVCOf(tool);
    if (!owner) owner = tool;
    if (objc_getAssociatedObject(owner, &kWCGBottomDumpKey)) return;
    objc_setAssociatedObject(owner, &kWCGBottomDumpKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIView *plus = WCGPlusRefGet(tool, &kWCGPlusR21RefKey);
    WCGWeakBox *pbox = objc_getAssociatedObject(tool, &kWCGPlusR21RefKey);
    NSString *fv = nil;
    UIView *fnow = WCGPlusFind(tool, &fv);
    UIView *gp = WCGBottomGlassNamed(tool, @"plus");
    NSString *px = [NSString stringWithFormat:@" find=%@(%p)/%@ glassPlus=%@(%p) agree=%d hint=%d", fnow ? WCGShortCls(fnow) : @"none", (__bridge void *)fnow, fv ?: @"-", gp ? WCGShortCls(gp) : @"none", (__bridge void *)gp,
        (!gp || gp == plus) ? 1 : 0, WCGPlusRefGet(tool, &kWCGBottomPlusHintKey) ? 1 : 0];
    UIView *emoji = WCGEmojiRefOf(tool);
    UIView *grow = WCGPlusRefGet(tool, &kWCGInputSwipeGrowKey) ?: WCGInputSwipeGrowOf(tool);
    NSString *f = [NSString stringWithFormat:@"%@ vc=%@", from ?: @"?", NSStringFromClass([owner class])];
    WCGBottomDumpOne(tool, f, @"voice", WCGBottomVoiceGuess(tool, plus ?: fnow), nil, nil);
    WCGBottomDumpOne(tool, f, @"emoji", emoji, WCGEmojiLongPressSearchEnabled() ? @"ref" : @"off", nil);
    WCGBottomDumpOne(tool, f, @"plus", plus ?: fnow, pbox.via, px);
    WCGBottomDumpOne(tool, f, @"field", grow, nil, nil);
}
static BOOL WCGBottomHasKind(UIView *v, BOOL (^test)(UIGestureRecognizer *)) {
    for (UIGestureRecognizer *g in v.gestureRecognizers) if (test(g) && g.enabled) return YES;
    return NO;
}
// 输入栏触摸路径（hitTest：手势在这之后才收集，这时装上这次触摸就能用；边缘返回 shouldReceiveTouch：下一次起）：
//   每个输入栏实例第一次碰 = 完整自愈 + 诊断；之后碰到的是 ⊕ / 表情 / 输入框而我们的手势不在 = 再自愈（0.3 秒最多一次）
void WCGBottomTouchHeal(UIView *tool, UIView *hit, NSString *from) {
    if (!tool || !tool.window || !hit) return;
    static NSHashTable *seen = nil;
    if (!seen) seen = [NSHashTable weakObjectsHashTable];
    BOOL first = ![seen containsObject:tool];
    NSString *why = first ? @"first" : nil;
    UIView *touchedPlus = nil;
    for (UIView *x = hit; x && x != tool; x = x.superview) {
        if ([x isKindOfClass:[UIVisualEffectView class]]) continue;
        if ([WCGGlassName(x) isEqualToString:@"plus"]) { touchedPlus = x; break; }
        if ([x isKindOfClass:[UIControl class]]) break;
    }
    if (!first) {
        UIView *plus = WCGPlusRefGet(tool, &kWCGPlusR21RefKey);
        BOOL inPlus = plus && (hit == plus || [hit isDescendantOfView:plus]);
        if (touchedPlus && touchedPlus != plus) why = @"glassplus";
        else if (inPlus && !WCGPlusHealthy(plus)) why = @"plus";
        else if (inPlus && WCGEmojiSwipeNewlineEnabled() && !WCGBottomHasKind(plus, ^BOOL(UIGestureRecognizer *g) { return WCGEmojiIsOurNL(g); })) why = @"nl";
        else {
            UIView *emoji = WCGEmojiRefOf(tool);
            UIView *grow = WCGPlusRefGet(tool, &kWCGInputSwipeGrowKey);
            if (WCGEmojiLongPressSearchEnabled() && emoji && (hit == emoji || [hit isDescendantOfView:emoji]) && !WCGBottomHasKind(emoji, ^BOOL(UIGestureRecognizer *g) { return WCGEmojiIsOurLP(g); })) why = @"emoji";
            else if (grow && (hit == grow || [hit isDescendantOfView:grow]) && !WCGInputSwipeHealthy(grow, tool)) why = @"field";
        }
        if (!why) return;
        CFTimeInterval now = CACurrentMediaTime();
        NSNumber *last = objc_getAssociatedObject(tool, &kWCGBottomTouchAtKey);
        if (last && now - last.doubleValue < 0.3) return;
    }
    objc_setAssociatedObject(tool, &kWCGBottomTouchAtKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (first) [seen addObject:tool];
    if (touchedPlus) { @try { WCGBottomPlusHintUpdate(tool, touchedPlus); } @catch (__unused NSException *e) {} }
    WCGBottomHeal(tool, [NSString stringWithFormat:@"touch-%@:%@", why, from ?: @"?"]);
    if (first) {   // 诊断放下一拍（dump 里要 hitTest，不在微信这次 hitTest 里面套着做）
        __weak UIView *wt = tool;
        NSString *df = [@"touch:" stringByAppendingString:from ?: @"?"];
        dispatch_async(dispatch_get_main_queue(), ^{ UIView *t = wt; if (t) { @try { WCGBottomDumpOnce(t, df); } @catch (__unused NSException *e) {} } });
    }
}
// r27：聊天页出现：自愈 + 审计（每次出现每个输入栏一条）
static void WCGChatAppearHealAudit(UIViewController *vc) {
    UIView *tool = WCGChatToolOf(vc);
    if (!tool) { static int nNo = 0; if (nNo < 5) { nNo++; WCGDiagLog([NSString stringWithFormat:@"input audit tool=none vc=%@", NSStringFromClass([vc class])]); } return; }
    WCGInputBarHeal(tool, @"appear+0.7");
    @try { WCGBottomDumpOnce(tool, @"appear+0.7"); } @catch (__unused NSException *e) {}   // 0.1-4m-e
    // 0.0-8：详细诊断关着时每个聊天页只记第一条 input audit
    static NSHashTable *sAudited = nil;
    if (!sAudited) sAudited = [NSHashTable weakObjectsHashTable];
    if ([sAudited containsObject:vc] && !WCGDiagVerbose()) return;
    [sAudited addObject:vc];
    WCGInputBarAudit(tool, @"appear");
}

%hook MMInputToolView
// 0.1-4m-e 第 1 项：触摸路径（手势在 hitTest 之后才收集）：每个输入栏实例第一次碰 = 完整自愈；之后碰到的按钮 / 输入框缺我们的手势 = 自愈
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *r = %orig;
    if (r && event && event.type == UIEventTypeTouches) { @try { WCGBottomTouchHeal(self, r, @"toolhit"); } @catch (__unused NSException *e) {} }
    return r;
}
// 0.1-4 第 1 项：「加号向上弹出菜单」开着时，单击加号（sender = 加号）不展开微信底部功能面板，改弹我们的菜单（src/PlusMenu.xm）。
//   关着 / sender 不是加号（微信自己内部调）/ 我们自己要调原方法（读面板、兜底）时照旧。
- (void)onAttachmentModeChangeButtonClicked:(id)sender {
    BOOL mine = NO;
    @try { mine = WCGPlusMenuIntercept(self, sender); } @catch (__unused NSException *e) { mine = NO; }
    if (mine) return;
    %orig;
}
- (void)didMoveToWindow {
    %orig;
    @try {
        if (!self.window) { @try { WCGPlusMenuToolLeft(self); } @catch (__unused NSException *e) {} return; }   // 0.1-4e 第 5 项：离开聊天页清 ⊕ 菜单滚动位置
        // v35：给输入框装平滑光标（SmoothCursor 风格，光标平滑滑动），
        // 跟「+」按钮无关，放前面，免得按钮没找到就直接 return 跳过了。
        // v36：输入框可能还没建好，0.5 秒后再试一次（Setup 自带去重，重复调没事）。
        WCGSetupSmoothCursorFromToolView(self);
        __weak typeof(self) weakToolView = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakToolView) strongToolView = weakToolView;
            if (strongToolView) WCGSetupSmoothCursorFromToolView(strongToolView);
            if (strongToolView) { @try { WCGInstallInputSwipe(strongToolView); } @catch (__unused NSException *e) {} }
        });
        @try { WCGInstallInputSwipe(self); } @catch (__unused NSException *e) {}
        // r21：「+」按顺序重新找（a 属性/实例变量 → b target-action → c 无障碍标签 → d 最右边可点的），手势目标是 WCGPlusHandler。
        // 旧的「必须是 UIButton、目标是输入栏自己」装法去掉（onAttachmentModeChangeButtonClicked: 里旧标记的分流保留，无害）。
        // r27：自愈（「+」手势 + 输入框滑动 + 不在面板卡片里就把我们的玻璃拿掉），不节流
        WCGInputBarHeal(self, @"window");
        __weak UIView *weakTool2 = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *t2 = weakTool2;
            if (t2) WCGInputBarHeal(t2, @"window+0.6");
        });
    } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    if (WCGNoSeparatorEnabled()) { @try { WCGHideHairlinesIn(self, 2); } @catch (__unused NSException *e) {} }   // 0.0-7：输入栏上边的线
    @try { WCGChatInputGlassHook(self); } @catch (__unused NSException *e) {}   // 0.0-8 A8；r25：只在套进卡片的聊天页（里面自己判断）；r27：先于「+」自愈，玻璃不会再挡住它；0.1-0：聊天页液态玻璃开着的普通聊天页也做
    if (gWCGChatGlassTouchedN || WCGChatGlassEnabled()) { @try { WCGChatGlassBarHook(self); } @catch (__unused NSException *e) {} }   // 0.1-0：聊天页液态玻璃：输入栏灰底（关掉时换回）
    @try { WCGEmojiSearchEnsure(self, NO); } @catch (__unused NSException *e) {}   // 0.0-9：表情按钮长按（开关关着时只拿掉我们的手势）
    @try { WCGPlusSwipeNLEnsure(self, NO); } @catch (__unused NSException *e) {}   // 0.1-2t：加号下滑换行（开关关着时只拿掉我们的手势）
    @try { WCGShotNativeCheck(self); } @catch (__unused NSException *e) {}   // 0.1-4g 第 6 项：tag 86 开着时微信截图建议按钮一直看不见
    @try { WCGPlusEnsureThrottled(self); } @catch (__unused NSException *e) {}   // r21：「+」被重建 / 换了也能重新装（节流）；r27：手势缺了不受 1 秒节流
    if (WCGJumpLatestEnabled() || WCGAtMeEnabled() || WCGTopPillEnabled()) { @try { WCGJumpToolTick(self); } @catch (__unused NSException *e) {} }   // 0.1-2w：@我提示同一套   // 0.1-2u：回到最新消息按钮跟着输入栏（变高）
    @try {
        // v52：工具栏上还有一层“假背景” _fakeTextBackgroundView，
        // 不知道它在哪个状态下可见，藏它可能破坏那个状态；只同步圆角。
        CGFloat r = WCGInputBoxCornerRadius();
        UIView *fake = nil;
        if ([self respondsToSelector:@selector(fakeTextBackgroundView)]) fake = [self fakeTextBackgroundView];
        if (fake) {
            fake.layer.cornerRadius = r;
            fake.layer.masksToBounds = YES;
            // v54：假背景那层如果有边框也清掉（防它也是框的来源之一），
            // 但不要藏它（不知道它服务哪个状态）。
            fake.layer.borderWidth = 0;
        }
        // v53：内阴影视图如果不是挂在 MMGrowTextView 里面，而是直接挂在
        // 工具栏上（头文件全树只有它自己的头文件提到它，挂在哪一层没有证据），
        // 只从 MMGrowTextView 递归找就永远找不到；从工具栏根上再扫一遍。
        WCGSyncInputInnerShadow(self, r);
        // v53：工具栏这边也把输入框背景图的 layer 圆角对齐（与 MMGrowTextView
        // 那个 hook 做同一件事，两边都跑就不怕某一边没排版到）。
        @try {
            id grow = nil;
            if ([self respondsToSelector:@selector(textView)]) grow = [self textView];
            if (!grow && [self respondsToSelector:@selector(getGrowTextView)]) grow = [self getGrowTextView];
            if (!grow) { @try { grow = [self valueForKey:@"_textView"]; } @catch (__unused NSException *e) {} }
            if ([grow isKindOfClass:[UIView class]]) {
                UIView *bg2 = nil;
                @try { bg2 = [(UIView *)grow valueForKey:@"_backgroundView"]; } @catch (__unused NSException *e) {}
                if (bg2) {
                    bg2.layer.cornerRadius = r;
                    bg2.layer.masksToBounds = YES;
                }
            }
        } @catch (__unused NSException *e) {}
    } @catch (__unused NSException *e) {}
}
%end

// v43：从设置页返回聊天页时，把推设置页前收起的键盘弹回来。
// 只在长按+进过设置页的情况下才动（gWCGRestoreKeyboard 标记），
// 其他时候进聊天页一律原样放行；放主队列下一轮再弹，等 pop 动画彻底完了。
%hook BaseMsgContentViewController
// 0.0-6 r6：搜索按钮在页面将要出现时就装好，和导航栏一起出来（viewDidAppear 里的补装保留）
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    @try { WCGInstallChatSearchButton(self); } @catch (__unused NSException *e) {}
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { WCGInstallChatSearchButton(self); } @catch (__unused NSException *e) {}
    @try { WCGLeaveRoomAppear(self); } @catch (__unused NSException *e) {}   // 0.1-2i 第 3 项：只记时间 + 一次性列候选，不调没证实的刷新方法
    @try { WCGJumpLatestAppear(self); } @catch (__unused NSException *e) {}
    __weak typeof(self) weakChat = self;   // 0.1-4h 第 7 项：⊕ 预读整个去掉（不再在聊天页出现后开收原生面板）
    // 0.1-4h 第 2 项：过渡完：导航 / 输入栏按钮重新挪进玻璃、可交互效果重给（推页过渡中给的不果冻）；0.35 秒后再一次（输入栏晚一拍布局）
    @try { WCGChatGlassReadopt(self, @"appear"); } @catch (__unused NSException *e) {}
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakChat) sc = weakChat;
        if (sc && sc.view.window) { @try { WCGChatGlassReadopt(sc, @"appear+0.35"); } @catch (__unused NSException *e) {} }
    });   // 0.1-2t：分段整条玻璃的补一遍已删（每段 cell 自己一块玻璃）
    // r27：输入栏自愈 + 审计（「+」长按 / 左滑、输入框滑动的手势是否在看得见的视图上）
    @try { UIView *t0 = WCGChatToolOf(self); if (t0) WCGInputBarHeal(t0, @"appear0"); } @catch (__unused NSException *e) {}
    // 0.1-4m-e 第 1 项：+0.35 秒再强制核对一次（输入栏晚一拍布局、玻璃挪按钮之后）；+0.7 秒那次在 WCGChatAppearHealAudit（含每聊天页一次 `bottom gr dump`）
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakChat) sc = weakChat;
        if (!sc || !sc.view.window) return;
        @try { UIView *t1 = WCGChatToolOf(sc); if (t1) WCGInputBarHeal(t1, @"appear+0.35"); } @catch (__unused NSException *e) {}
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakChat) sc = weakChat;
        if (sc && sc.view.window) { @try { WCGChatAppearHealAudit(sc); } @catch (__unused NSException *e) {} }
    });
    for (NSNumber *d in @[@0.1, @0.4, @1.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakChat) strongChat = weakChat;
            if (!strongChat) return;
            @try { WCGInstallChatSearchButton(strongChat); } @catch (__unused NSException *e) {}
            @try { WCGHideNavSubtitle(strongChat); } @catch (__unused NSException *e) {}   // 0.1-2w：里面也给退群监控读标题人数
        });
    }
    if (!gWCGRestoreKeyboard) return;
    gWCGRestoreKeyboard = NO;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        @try {
            UITextView *tv = WCGFindInputTextView(strongSelf);
            if (tv) [tv becomeFirstResponder];
        } @catch (__unused NSException *e) {}
    });
}
%end

// v44：光标适配所有打字窗口——不止聊天输入框。
// 任何 UITextView / UITextField 进窗口、或点进去开始打字时，
// 只要是能编辑的、开关开着，就装上平滑光标（去重靠 associated object，
// 同一个输入框反复进出窗口也不会重复装）。
// 聊天输入框那条老路（MMInputToolView 的 didMoveToWindow）留着，
// 两条路装的是同一个管理器，不会冲突。
// 0.1-4m-c 第 1c 项：全局 UITextView setText: 钩子收窄：第一句只比指针（聊天输入框的文字视图，MMGrowTextView 排版时记下），不是它 = 只调原方法
static void *gWCGChatInputTVRaw = NULL;
static __weak UITextView *gWCGChatInputTV = nil;
static void *gWCGChatInputGrowRaw = NULL;
%hook UITextView
- (void)setText:(NSString *)text {
    if ((__bridge void *)self != gWCGChatInputTVRaw) { %orig; return; }
    %orig;
    if (WCGChatGlassEnabled()) { @try { WCGInputBarTextSet(self); } @catch (__unused NSException *e) {} }   // 0.1-4o 第 2 项：发送清空 / 程序改字没有打字通知
}
- (void)didMoveToWindow {
    %orig;
    @try {
        if (self.window) WCGSmoothCursorSetupForInputView(self);
    } @catch (__unused NSException *e) {}
}
- (BOOL)becomeFirstResponder {
    BOOL block = NO;
    @try { block = WCGTitleMenuBlocksFocus(self); } @catch (__unused NSException *e) {}   // 0.1-4：长按标题菜单无感改名期间微信输入框不抢焦点
    if (block) return NO;
    BOOL r = %orig;
    @try {
        if (r) WCGSmoothCursorSetupForInputView(self);
    } @catch (__unused NSException *e) {}
    return r;
}
%end

%hook UITextField
- (void)didMoveToWindow {
    %orig;
    @try {
        if (self.window) WCGSmoothCursorSetupForInputView(self);
    } @catch (__unused NSException *e) {}
}
- (BOOL)becomeFirstResponder {
    BOOL block = NO;   // 0.0-8 A8
    @try { block = WCGSearchFocusHeld(self) || WCGSearchOwnBlocksNative(self) || WCGTitleMenuBlocksFocus(self); } @catch (__unused NSException *e) {}   // r18：动画完了在 openDone 里再聚焦；r21；0.1-4 长按标题菜单无感改名
    if (block) return NO;
    BOOL r = %orig;
    @try {
        if (r) WCGSmoothCursorSetupForInputView(self);
    } @catch (__unused NSException *e) {}
    return r;
}
%end

// ---------- 平滑光标（SmoothCursor 风格） ----------
// 给聊天输入框装平滑光标：管理器挂在输入框上（associated object），
// 输入框销毁时管理器跟着销毁，自动取消监听、恢复系统光标。
// （kWCGSmoothCursorManagerKey 的前置声明在文件顶部，%hook 里要用。）
// v44：泛化到所有打字窗口——不止聊天输入框，朋友圈、评论、搜索、
// 备注这些能打字的地方都是 UITextView / UITextField，都走同一个通用入口。
// 注册表（弱引用）记下所有装过光标的输入框，开关关闭时一次性全拆掉。
static NSHashTable *gWCGSmoothCursorInputs = nil;

// v44：通用装光标——任何能打字的 UITextView / UITextField 都能装；
// 注册表用来在开关关闭时一次性拆掉所有窗口的光标。
static void WCGSmoothCursorSetupForInputView(UIView *view) {
    if (!view || !WCGSmoothCursorEnabled()) return;
    // 只给真正能打字的装：UITextView 要 editable，UITextField 要 enabled；
    // 只读展示用的文本框不装，免得白白挂管理器。
    if ([view isKindOfClass:[UITextView class]]) {
        if (!((UITextView *)view).editable) return;
    } else if ([view isKindOfClass:[UITextField class]]) {
        if (!((UITextField *)view).enabled) return;
    } else {
        return;
    }
    if (objc_getAssociatedObject(view, &kWCGSmoothCursorManagerKey)) return;
    WCGSmoothCursorManager *mgr = [[WCGSmoothCursorManager alloc] initWithInputView:(UIView<UITextInput> *)view];
    objc_setAssociatedObject(view, &kWCGSmoothCursorManagerKey, mgr, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!gWCGSmoothCursorInputs) gWCGSmoothCursorInputs = [NSHashTable weakObjectsHashTable];
    [gWCGSmoothCursorInputs addObject:view];
    [mgr start];
}

void WCGSmoothCursorSetup(UITextView *tv) {
    WCGSmoothCursorSetupForInputView(tv);
}

// 开关关闭时一次性拆掉所有窗口的光标（聊天、朋友圈、搜索、评论……都在内）。
void WCGSmoothCursorTeardownAll(void) {
    if (!gWCGSmoothCursorInputs) return;
    NSArray *all = [gWCGSmoothCursorInputs allObjects];
    for (UIView *view in all) {
        WCGSmoothCursorManager *mgr = objc_getAssociatedObject(view, &kWCGSmoothCursorManagerKey);
        if (!mgr) continue;
        [mgr stop];
        objc_setAssociatedObject(view, &kWCGSmoothCursorManagerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [gWCGSmoothCursorInputs removeAllObjects];
}

// 从输入栏（MMInputToolView）挖出里面真正的 UITextView（MMTextView），
// 给它装平滑光标。输入栏的 textView 是 MMGrowTextView（不是 UITextView），
// 真正可编辑的是它里面 KVC _textView 那个 MMTextView。
static void WCGSetupSmoothCursorFromToolView(id toolView) {
    if (!toolView || !WCGSmoothCursorEnabled()) return;
    UIView *growView = nil;
    @try { if ([toolView respondsToSelector:@selector(textView)]) growView = [toolView textView]; } @catch (__unused NSException *e) {}
    if (!growView) { @try { if ([toolView respondsToSelector:@selector(getGrowTextView)]) growView = [toolView getGrowTextView]; } @catch (__unused NSException *e) {} }
    if (!growView) { @try { growView = [toolView valueForKey:@"_textView"]; } @catch (__unused NSException *e) {} }
    if (!growView) return;
    UITextView *tv = nil;
    if ([growView isKindOfClass:[UITextView class]]) tv = (UITextView *)growView;
    else tv = WCGFindTextViewInView(growView);
    if (!tv) return;
    WCGSmoothCursorSetup(tv);
}

// 在窗口树里找当前聊天页的输入框（开关切换时立即生效用）。
UITextView *WCGFindChatInputTextView(void) {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            UIViewController *chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
            if (!chatVC) continue;
            UITextView *tv = WCGFindInputTextView(chatVC);
            if (tv) return tv;
        }
    }
    return nil;
}

// v62：判断一个输入框是不是聊天页底部的那个——顺着 superview 链往上找，
//      找到 MMInputToolView 就是聊天输入框；搜索框里的输入框不在工具栏里，
//      那圈黑框就出在它身上，聊天输入框才画边框，搜索框里不画。
static char kWCGGrowLastHKey;   // 0.1-4o 第 2 项：MMGrowTextView 上次的高
static BOOL WCGIsInsideInputToolView(UIView *view) {
    Class toolClass = WCGClsInputTool();
    if (!toolClass) return YES;
    UIView *v = view;
    while (v) {
        if ([v isKindOfClass:toolClass]) return YES;
        v = v.superview;
    }
    return NO;
}

// v51：底部输入框圆角——输入框的圆角是 MMGrowTextView 的背景图，
// 微信自己有 setBackgroundImageCornerRadius: 这个接口，
// 直接调它，圆角能调大也能调小；每次排版都重调一次，
// 多行变高也不会丢。里面的内阴影视图（如果有）也同步调。
%hook MMGrowTextView
- (void)layoutSubviews {
    %orig;
    @try {
        CGFloat r = WCGInputBoxCornerRadius();
        [self setBackgroundImageCornerRadius:(double)r];
        // v54：外框是输入框自身图层（MMGrowTextView 自己那层）的边框——
        // 前三版同步的都是别的层（背景图层、假背景、内阴影），所以框从来没动过。
        // 像素证据：外框直边跟白盒子基本重合（只差 1px 描边宽度），
        // 圆角是原始值（约 10pt），白盒子是滑杆值。直接把这层边框清掉，
        // 再在背景图层上按新圆角重画一圈（颜色粗细沿用微信原来那圈，
        // 浅色深色都对）；不要只改 self.layer.cornerRadius——
        // 框的位置在 grow view 的边界上，比白盒子大 1px，改圆角不改位置，
        // 框还是会以“光晕”形式留在白盒子外面。
        CGFloat oldBorderWidth = self.layer.borderWidth;
        CGColorRef oldBorderColor = self.layer.borderColor;
        self.layer.borderWidth = 0;
        UIView *bgView = nil;
        @try { bgView = [self valueForKey:@"_backgroundView"]; } @catch (__unused NSException *e) {}
        if (bgView) {
            bgView.layer.cornerRadius = r;
            bgView.layer.masksToBounds = YES;
            bgView.backgroundColor = [UIColor clearColor];
            // v62：背景图层上按新圆角重画一圈边框，只画在聊天输入框上。
            // 搜索框里的输入框也是 MMGrowTextView，之前不分青红皂白都画，
            // 那圈就成了搜索框里那圈黑框，还跟着圆角滑杆变；搜索框里不该有框。
            if (WCGIsInsideInputToolView(self)) {
                CGFloat w = oldBorderWidth > 0 ? oldBorderWidth : (1.0 / [UIScreen mainScreen].scale);
                bgView.layer.borderWidth = w;
                bgView.layer.borderColor = oldBorderColor ? oldBorderColor : [UIColor separatorColor].CGColor;
            } else {
                bgView.layer.borderWidth = 0;
            }
            bgView.layer.cornerRadius = r;
        }
        // v52 的递归同步保留（内阴影若在子树里，它就是对的）。
        WCGSyncInputInnerShadow(self, r);
        // v57：麦克风（听写图标）后面的白色遮罩盖住了输入框右边圆角，
        // 在这里也清一次（图标自己的排版里也会清，双保险）。
        UIView *dictationIcon = nil;
        @try { dictationIcon = [self valueForKey:@"_dictationIcon"]; } @catch (__unused NSException *e) {}
        WCGClearDictationIconBackground(dictationIcon);
    } @catch (__unused NSException *e) {}
    @try {   // 0.1-4m-c 第 1c 项：记下聊天输入框的文字视图（setText: 钩子只认它）
        UITextView *ctv = gWCGChatInputTV;
        if ((__bridge void *)self != gWCGChatInputGrowRaw || !ctv || ![ctv isDescendantOfView:self]) {
            if (WCGIsInsideInputToolView(self)) {
                UITextView *tv = WCGFindTextViewInView(self);
                if (tv) { gWCGChatInputGrowRaw = (__bridge void *)self; gWCGChatInputTV = tv; gWCGChatInputTVRaw = (__bridge void *)tv; }
            }
        }
    } @catch (__unused NSException *e) {}
    @try {   // 0.1-4o 第 2 项：高度变了（发送后缩回一行、粘贴、删字）→ 底栏玻璃跟着重排（同一个调用 = 同一个动画块）
        CGFloat h = self.bounds.size.height;
        NSNumber *oh = objc_getAssociatedObject(self, &kWCGGrowLastHKey);
        if (!oh || fabs(oh.doubleValue - h) > 0.5) {
            objc_setAssociatedObject(self, &kWCGGrowLastHKey, @(h), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (oh && WCGChatGlassEnabled() && WCGIsInsideInputToolView(self)) WCGInputBarGrowHeightChanged(self, oh.doubleValue, h);
        }
    } @catch (__unused NSException *e) {}
}
%end

// v57：听写图标自己的排版——updateMask 会在排版时重设遮罩，
// 在它后面清才盖得住，圆角就不会再被白底遮成直角。
%hook MMGrowDictationIconView
- (void)layoutSubviews {
    %orig;
    @try {
        WCGClearDictationIconBackground(self);
    } @catch (__unused NSException *e) {}
}
%end
