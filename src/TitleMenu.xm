// WCGlow · TitleMenu
// 0.1-2x 第 8 项：新开关「长按标题菜单」tag 79（WCGlowTitleMenu，默认关，消息功能组 @我提示下面）。
//   聊天页玻璃标题胶囊（ChatGlass 的 titlePill）上挂一个长按（0.45 秒，开关关着 = 手势不开始，点按照旧）；
//   长按 → 轻触觉 + 胶囊下面弹一块液态玻璃菜单（tag 9506，点外面收起）：修改备注 / 修改我的群昵称（只群聊）/ 置顶聊天。
//   这一版点菜单项只记 `title menu tap=<项> room=` + toast「下个版本接入」，不调任何微信方法（入口都还没证实）。
//   第一次弹菜单时一次性 `title menu api cls=<类> sels=…`：ChatRoomInfoViewController / ContactInfoViewController / ContactSettingViewController /
//   MainSessionMgr / CContactMgr / CGroupMgr 的实例 + 类方法里名字含 Top / Stick / Remark / NickName / Nickname 的（带签名，每类 ≤24 个），类不存在记 (none)。
#import "WCG.h"

static BOOL WCGTitleMenuRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyTitleMenu]; }
BOOL WCGTitleMenuEnabled(void) { WCG_PREF_CACHED(BOOL, WCGTitleMenuRead()); }

static void WCGTitleMenuApiDump(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSArray *kws = @[@"Top", @"Stick", @"Remark", @"NickName", @"Nickname"];
    for (NSString *cn in @[@"ChatRoomInfoViewController", @"ContactInfoViewController", @"ContactSettingViewController", @"MainSessionMgr", @"CContactMgr", @"CGroupMgr"]) {
        Class c = NSClassFromString(cn);
        if (!c) { WCGDiagLog([NSString stringWithFormat:@"title menu api cls=%@ (none)", cn]); continue; }
        NSMutableString *ms = [NSMutableString stringWithFormat:@"title menu api cls=%@ super=%@ sels=", cn, NSStringFromClass(class_getSuperclass(c))];
        int n = 0;
        for (int meta = 0; meta < 2; meta++) {
            Class k = meta ? object_getClass(c) : c;
            unsigned int cnt = 0;
            Method *ms2 = class_copyMethodList(k, &cnt);
            for (unsigned int i = 0; i < cnt && n < 24; i++) {
                NSString *sn = NSStringFromSelector(method_getName(ms2[i]));
                BOOL hit = NO;
                for (NSString *kw in kws) if ([sn containsString:kw]) { hit = YES; break; }
                if (!hit) continue;
                n++;
                const char *enc = method_getTypeEncoding(ms2[i]);
                [ms appendFormat:@" %c%@@%s", meta ? '+' : '-', sn, enc ?: "?"];
            }
            free(ms2);
        }
        if (!n) [ms appendString:@" -"];
        WCGDiagLog(ms.length > 900 ? [ms substringToIndex:900] : ms);
    }
}

@interface WCGTitleMenuCtl : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@property (nonatomic, weak) UIView *overlay;
@property (nonatomic, copy) NSString *room;
@end
static char kWCGTitleMenuLPKey;   // 胶囊上：长按手势
static char kWCGTitleMenuVCKey;   // 胶囊上：WCGWeakBox（view = 聊天页视图）

@implementation WCGTitleMenuCtl
+ (instancetype)shared { static WCGTitleMenuCtl *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGTitleMenuCtl new]; }); return s; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { return WCGTitleMenuEnabled(); }
- (void)dismiss {
    UIView *ov = self.overlay;
    self.overlay = nil;
    if (!ov) return;
    [UIView animateWithDuration:0.18 animations:^{ ov.alpha = 0; } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
}
- (void)itemTap:(UIButton *)b {
    NSString *item = b.accessibilityIdentifier ?: @"?";
    static int tn = 0;
    if (tn++ < 30) WCGDiagLog([NSString stringWithFormat:@"title menu tap=%@ room=%@", item, self.room ?: @"-"]);
    [self dismiss];
    WCGShowToast(@"下个版本接入");
}
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || !WCGTitleMenuEnabled()) return;
    @try {
        UIView *pill = g.view;
        WCGWeakBox *box = objc_getAssociatedObject(pill, &kWCGTitleMenuVCKey);
        UIView *root = box.view;
        UIResponder *r = root.nextResponder;
        UIViewController *vc = [r isKindOfClass:[UIViewController class]] ? (UIViewController *)r : nil;
        if (!root || !pill.window || !vc) return;
        [self dismiss];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        NSString *room = nil;
        @try { room = WCGSortChatNameForVC(vc); } @catch (__unused NSException *e) { room = nil; }
        self.room = room;
        BOOL group = [room hasSuffix:@"@chatroom"];
        WCGTitleMenuApiDump();
        UIView *ov = [[UIView alloc] initWithFrame:root.bounds];
        ov.tag = kWCGTagTitleMenu;
        ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        ov.backgroundColor = [UIColor clearColor];
        UIButton *bgBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        bgBtn.frame = ov.bounds;
        bgBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [bgBtn addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [ov addSubview:bgBtn];
        NSMutableArray *items = [NSMutableArray arrayWithObject:@[@"remark", @"修改备注", @"pencil"]];
        if (group) [items addObject:@[@"nickname", @"修改我的群昵称", @"person.text.rectangle"]];
        [items addObject:@[@"top", @"置顶聊天", @"pin"]];
        const CGFloat rowH = 48, W = 220;
        CGRect pf = [pill convertRect:pill.bounds toView:root];
        CGFloat x = round(MIN(MAX(12, CGRectGetMidX(pf) - W / 2.0), root.bounds.size.width - 12 - W));
        CGRect mf = CGRectMake(x, CGRectGetMaxY(pf) + 8, W, rowH * items.count);
        UIVisualEffectView *panel = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
        panel.frame = mf;
        panel.clipsToBounds = YES;
        panel.layer.cornerRadius = 20;
        panel.layer.cornerCurve = kCACornerCurveContinuous;
        [ov addSubview:panel];
        for (NSUInteger i = 0; i < items.count; i++) {
            NSArray *it = items[i];
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            b.frame = CGRectMake(0, rowH * i, W, rowH);
            b.accessibilityIdentifier = it[0];
            b.tintColor = [UIColor labelColor];
            [b setTitle:[@"  " stringByAppendingString:it[1]] forState:UIControlStateNormal];
            [b setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:16];
            [b setImage:[UIImage systemImageNamed:it[2]] forState:UIControlStateNormal];
            b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
            b.contentEdgeInsets = UIEdgeInsetsMake(0, 18, 0, 12);
            [b addTarget:self action:@selector(itemTap:) forControlEvents:UIControlEventTouchUpInside];
            [panel.contentView addSubview:b];
            if (i > 0) {
                UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(18, rowH * i, W - 36, 0.5)];
                sep.backgroundColor = [UIColor separatorColor];
                sep.userInteractionEnabled = NO;
                [panel.contentView addSubview:sep];
            }
        }
        ov.alpha = 0;
        [root addSubview:ov];
        panel.transform = CGAffineTransformMakeScale(0.9, 0.9);
        [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{ ov.alpha = 1; panel.transform = CGAffineTransformIdentity; } completion:nil];
        self.overlay = ov;
        static int on = 0;
        if (on++ < 20) WCGDiagLog([NSString stringWithFormat:@"title menu show room=%@ items=%lu", room ?: @"-", (unsigned long)items.count]);
    } @catch (__unused NSException *e) {}
}
@end

// ChatGlass 建标题胶囊时调：挂一次长按（开关关着手势不开始）
void WCGTitleMenuAttach(UIView *pill, UIViewController *vc) {
    if (!pill || !vc) return;
    WCGWeakBox *box = objc_getAssociatedObject(pill, &kWCGTitleMenuVCKey);
    if (!box) { box = [WCGWeakBox new]; objc_setAssociatedObject(pill, &kWCGTitleMenuVCKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    box.view = vc.view;
    if (objc_getAssociatedObject(pill, &kWCGTitleMenuLPKey)) return;
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[WCGTitleMenuCtl shared] action:@selector(onLongPress:)];
    lp.minimumPressDuration = 0.45;
    lp.delegate = [WCGTitleMenuCtl shared];
    [pill addGestureRecognizer:lp];
    objc_setAssociatedObject(pill, &kWCGTitleMenuLPKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
