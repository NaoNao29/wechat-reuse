// WeChatReuse · Settings
// 设置页（ReuseSettingsViewController、行表 ReuseSettingsSections、设置单元格）、玻璃底工具、悬浮面板（ReusePanel*）、微信设置入口（NewSettingViewController / WCTableViewManager）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static BOOL ReuseViewHasLabelText(UIView *view, NSString *text);
static NSArray<NSDictionary *> *ReuseSettingsSections(void);
static UIVisualEffect *ReuseLiquidGlassEffect(void);
static UIViewController *ReusePanelOwner(UIViewController *vc);

// 二级设置页：复用开关 + 隐藏菜单按钮都收在这里。
// 第 1 行：消息复用开关（标准 UISwitch，直接写 NSUserDefaults）。
// 第 2 行：隐藏菜单按钮，点一下弹输入框（UIAlertController + UITextField），
// 输入要隐藏的按钮名字，多个用中文逗号，分隔，点保存写入。
// v45：取当前登录账号的自己——昵称、微信号、头像链接。
// 路径：MMContext.currentContext -> serviceCenter -> getService:CContactMgr
// -> getSelfContact；都包在 @try 里，拿不到就返回 nil，外面用默认值兜底。
id ReuseSelfContact(void) {
    @try {
        id context = [%c(MMContext) currentContext];
        if (!context) return nil;
        id center = [context serviceCenter];
        if (!center) return nil;
        id mgr = [center getService:%c(CContactMgr)];
        if (!mgr) return nil;
        return [mgr getSelfContact];
    } @catch (__unused NSException *e) {
        return nil;
    }
}

// 当前账号昵称（拿不到就返回 nil，调用方用「消息复用」兜底）。
static NSString *ReuseSelfNickName(void) {
    @try {
        id contact = ReuseSelfContact();
        NSString *nick = nil;
        if (contact && [contact respondsToSelector:@selector(m_nsNickName)]) nick = [contact m_nsNickName];
        if (nick.length) return nick;
        // 昵称没取到就用微信号，再没有就返回 nil。
        NSString *usr = nil;
        if (contact && [contact respondsToSelector:@selector(m_nsUsrName)]) usr = [contact m_nsUsrName];
        if (usr.length) return usr;
    } @catch (__unused NSException *e) {}
    return nil;
}

// 当前账号的微信号 + 头像链接（头像 view 用）。
static void ReuseSelfHeadInfo(NSString **usrNameOut, NSString **headImgUrlOut) {
    if (usrNameOut) *usrNameOut = nil;
    if (headImgUrlOut) *headImgUrlOut = nil;
    @try {
        // 用户名直接拿——MMContext 有现成的类方法，比走联系人链路稳。
        NSString *userName = nil;
        if ([%c(MMContext) respondsToSelector:@selector(currentUserName)]) userName = [%c(MMContext) currentUserName];
        id contact = ReuseSelfContact();
        // 联系人链路没拿到，就按用户名从通讯录里再找一次（先缓存、再查库）。
        if (!contact && userName.length) {
            id context = [%c(MMContext) currentContext];
            id center = context ? [context serviceCenter] : nil;
            id mgr = center ? [center getService:%c(CContactMgr)] : nil;
            if (mgr) {
                if ([mgr respondsToSelector:@selector(getContactByNameFromCache:)]) contact = [mgr getContactByNameFromCache:userName];
                if (!contact && [mgr respondsToSelector:@selector(getContactByName:)]) contact = [mgr getContactByName:userName];
                if (!contact && [mgr respondsToSelector:@selector(getContactByNameFromDB:)]) contact = [mgr getContactByNameFromDB:userName];
            }
        }
        NSString *headUrl = nil;
        if (contact) {
            if (!userName.length && [contact respondsToSelector:@selector(m_nsUsrName)]) userName = [contact m_nsUsrName];
            if ([contact respondsToSelector:@selector(m_nsHeadImgUrl)]) headUrl = [contact m_nsHeadImgUrl];
        }
        if (usrNameOut) *usrNameOut = userName;
        if (headImgUrlOut) *headImgUrlOut = headUrl;
    } @catch (__unused NSException *e) {}
}

// v52：在「我」页的 view 层级里递归找 MMHeadImageView，取它里面那张已加载好的头像。
// 「我」页的头像本身就是 MMHeadImageView，内层图已经加载好，像素级就是
// 用户在「我」页看到的那张。
static UIImage *ReuseAvatarImageFromSettingPage(UIView *view) {
    if (!view) return nil;
    Class headCls = %c(MMHeadImageView);
    if (headCls && [view isKindOfClass:headCls]) {
        id inner = nil;
        if ([view respondsToSelector:@selector(headImageView)]) inner = [(MMHeadImageView *)view headImageView];
        if ([inner isKindOfClass:[UIImageView class]]) {
            UIImage *img = ((UIImageView *)inner).image;
            if (img) return img;
        }
    }
    for (UIView *sub in view.subviews) {
        UIImage *img = ReuseAvatarImageFromSettingPage(sub);
        if (img) return img;
    }
    return nil;
}

// v52：同步取自己的头像 UIImage。先找「我」页已加载好的那张
// （从设置页进插件页时，导航栈里就有 NewSettingViewController）；
// 找不到（比如从聊天页「+」长按进来）就用 MMHeadImageMgr 按用户名同步取；
// 再没有返回 nil，调用方回退蓝徽标。
// 定义在 ReuseSettingsViewController 之前，viewDidLoad 里直接用，不用前置声明。
static UIImage *ReuseSelfAvatarImage(UIViewController *selfVC, NSString *usrName) {
    @try {
        Class settingCls = %c(NewSettingViewController);
        if (settingCls && selfVC.navigationController) {
            for (UIViewController *vc in selfVC.navigationController.viewControllers) {
                if (![vc isKindOfClass:settingCls]) continue;
                UIImage *img = ReuseAvatarImageFromSettingPage(vc.view);
                if (img) return img;
            }
        }
    } @catch (__unused NSException *e) {}
    @try {
        Class mgrCls = %c(MMHeadImageMgr);
        if (mgrCls && usrName.length && [mgrCls respondsToSelector:@selector(getUsrHeadImgForLogin:)]) {
            id img = [mgrCls getUsrHeadImgForLogin:usrName];
            if ([img isKindOfClass:[UIImage class]]) return (UIImage *)img;
        }
    } @catch (__unused NSException *e) {}
    return nil;
}

// 设置页统一主色（微信绿）：图标、滑杆、数值胶囊全用这一个，不再每组一个颜色。
UIColor *ReuseAccentColor(void) {
    return [UIColor colorWithRed:0.027 green:0.757 blue:0.376 alpha:1.0];
}

// ---------- 设置页图标（照抖音 DYGlow 的样子） ----------
// 没有彩色方块底，就是一个线条 SF Symbol，统一主色，
// 居中画在 29pt 固定框里，每行文字起点对齐。按图标名+颜色缓存。
static UIImage *ReuseSettingsTile(NSString *symbol, UIColor *color) {
    static NSCache *cache = nil;
    if (!cache) cache = [NSCache new];
    NSString *ck = [NSString stringWithFormat:@"%@|%@", symbol, color];
    UIImage *hit = [cache objectForKey:ck];
    if (hit) return hit;
    CGFloat s = 29;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium];
    UIImage *g = [[UIImage systemImageNamed:symbol withConfiguration:cfg] imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(s, s)];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        if (g) {
            CGSize gs = g.size;
            CGFloat k = MIN(1, MIN(s / MAX(gs.width, 1), s / MAX(gs.height, 1)));
            CGSize d = CGSizeMake(gs.width * k, gs.height * k);
            [g drawInRect:CGRectMake((s - d.width) / 2.0, (s - d.height) / 2.0, d.width, d.height)];
        }
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    [cache setObject:img forKey:ck];
    return img;
}
static char kReuseRowIPKey;
static char kReuseRowKeyKey;   // 0.0-8 B8：开关上记着它那一行的设置键

// 按 tag 找开关行的设置键（只给拿不到行时兜底）
static NSString *ReuseSettingsKeyForTag(NSInteger tag) {
    for (NSDictionary *sec in ReuseSettingsSections()) for (NSDictionary *r in sec[@"rows"]) {
        if ([r[@"k"] isEqualToString:@"sw"] && [r[@"tag"] integerValue] == tag) return r[@"key"];
    }
    return nil;
}
static char kReuseBubblePickerSideKey;

@interface ReuseSettingsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UIColorPickerViewControllerDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) CAGradientLayer *reuseBgGradient;
@property (nonatomic, strong) UIView *reuseBgMilk;
@property (nonatomic, assign) BOOL reuseEmbedded;   // 0.0-3：嵌在悬浮面板里（不用自己的背景和顶部留白）
@property (nonatomic, copy) NSString *reuseFilter;            // 0.0-8：设置页搜索框里的字
@property (nonatomic, strong) NSArray *reuseFilteredSections; // 0.0-8：按搜索筛过的行表
@property (nonatomic, strong) UITextField *reuseSearchField;
@end

// v49：设置页背景改成输入法那种奶白磨砂质感。
// 输入法键盘的底色是糊了一层奶白的粉彩——浅蓝、淡紫、浅粉混在一起，
// 颜色很淡、很匀，像隔着毛玻璃看。做法：底下一层柔和粉彩渐变，
// 上面飘三团淡淡的光晕，再盖一层奶白（浅色 0.42、深色 0.18），
// 把颜色压淡、压匀，就是输入法那个味。单元格还是半透明，
// 底色从卡片里透出来。
static void ReuseRefreshSettingsBackground(ReuseSettingsViewController *vc) {
    if (!vc.reuseBgGradient) return;
    BOOL isDark = (vc.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *bg = isDark ? [UIColor colorWithRed:0.07 green:0.07 blue:0.08 alpha:1]
                         : [UIColor colorWithRed:0.95 green:0.95 blue:0.97 alpha:1];
    vc.reuseBgGradient.colors = @[(id)bg.CGColor, (id)bg.CGColor];
    // v50：光晕移除了，颜色也不用换了。
    // 奶白层：浅色盖得多一点（0.42），深色盖得少一点（0.18），
    // 颜色压淡、压匀，就是输入法键盘那个磨砂质感。
    if (vc.reuseBgMilk) vc.reuseBgMilk.alpha = 0;
}

// ---------- 0.0-2：设置页统一单元格 ----------
// 所有行（开关 / 选择 / 滑杆）都用这一个类，布局写死：图标 16pt 起、29pt 方块，
// 文字 59pt 起，上下居中，图标和文字每一行都对齐。滑杆行多一行滑杆，
// 和文字左对齐；数值是分组色的小胶囊。
static const CGFloat kReuseCellIconX = 16, kReuseCellIconS = 29, kReuseCellTextX = 59, kReuseCellTopH = 52;
@interface ReuseSettingCell : UITableViewCell
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *detailLabel;   // 选择行右侧的当前值
@property (nonatomic, strong) UILabel *badgeLabel;    // 滑杆行右侧的数值胶囊
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, assign) CGFloat contentYOffset;   // 0.0-3：面板里行是小卡片，内容下移 3pt 居中
@end
@implementation ReuseSettingCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid])) {
        _iconView = [[UIImageView alloc] init];
        [self.contentView addSubview:_iconView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont systemFontOfSize:16];
        [self.contentView addSubview:_titleLabel];
        _detailLabel = [[UILabel alloc] init];
        _detailLabel.font = [UIFont systemFontOfSize:15];
        _detailLabel.textColor = [UIColor secondaryLabelColor];
        _detailLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_detailLabel];
        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        _badgeLabel.layer.cornerRadius = 11;
        _badgeLabel.layer.masksToBounds = YES;
        [self.contentView addSubview:_badgeLabel];
        _slider = [[UISlider alloc] init];
        [self.contentView addSubview:_slider];
        self.separatorInset = UIEdgeInsetsMake(0, kReuseCellTextX, 0, 0);
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    _iconView.frame = CGRectMake(kReuseCellIconX, (kReuseCellTopH - kReuseCellIconS) / 2.0, kReuseCellIconS, kReuseCellIconS);
    CGFloat right = w - 16;
    if (!_badgeLabel.hidden) {
        CGSize bs = [_badgeLabel sizeThatFits:CGSizeMake(200, 22)];
        CGFloat bw = MAX(bs.width + 18, 44);
        _badgeLabel.frame = CGRectMake(right - bw, (kReuseCellTopH - 22) / 2.0, bw, 22);
        right = CGRectGetMinX(_badgeLabel.frame) - 8;
    }
    if (!_detailLabel.hidden && _detailLabel.text.length) {
        CGSize ds = [_detailLabel sizeThatFits:CGSizeMake(160, 22)];
        CGFloat dw = MIN(ds.width, 160);
        _detailLabel.frame = CGRectMake(w - 4 - dw, (kReuseCellTopH - 22) / 2.0, dw, 22);
        right = CGRectGetMinX(_detailLabel.frame) - 8;
    }
    _titleLabel.frame = CGRectMake(kReuseCellTextX, (kReuseCellTopH - 22) / 2.0, MAX(right - kReuseCellTextX, 40), 22);
    _slider.frame = CGRectMake(kReuseCellTextX - 2, kReuseCellTopH - 6, w - kReuseCellTextX - 16 + 4, 30);
    if (_contentYOffset != 0) {
        for (UIView *v in @[_iconView, _titleLabel, _detailLabel, _badgeLabel, _slider]) v.frame = CGRectOffset(v.frame, 0, _contentYOffset);
    }
    // 面板里的小卡片背景跟着行高变
    for (UIView *h in @[self.backgroundView ?: [UIView new], self.selectedBackgroundView ?: [UIView new]]) {
        UIView *card = h.subviews.firstObject;
        if (h.tag == kReuseTagPanelCellCard && card) card.frame = CGRectInset(h.bounds, 0, 3);
    }
}
@end

// 滑杆外观：4pt 圆头细轨道（左侧分组色、右侧浅灰），白色小圆钮带柔和阴影。按颜色缓存。
// 0.0-4：滑杆美化——轨道 5pt，已选那段是分组色的浅→深渐变；
// 圆钮改小（直径 16pt），白底 + 分组色细圈 + 柔和阴影，按住时变成 19pt 并带一圈分组色光晕。
// 圆钮图外面留透明边，点按范围不变小。按颜色缓存。
// 滑杆轨道用系统默认样子、主色；圆点自己画：纯白小圆、细灰边、柔和阴影，
// 比系统那个大白球精致一点，按下时微微放大。
static UIImage *ReuseThumbImage(BOOL highlighted) {
    static UIImage *normal = nil, *pressed = nil;
    if (highlighted && pressed) return pressed;
    if (!highlighted && normal) return normal;
    // 0.0-7 r2：圆点改成胶囊（长方形 + 最大圆角），按下稍微放大
    CGFloat sw = 44, s = 32, dw = highlighted ? 36 : 34, dh = highlighted ? 24 : 22;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(sw, s)];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGRect circle = CGRectMake((sw - dw) / 2.0, (s - dh) / 2.0, dw, dh);
        CGContextSetShadowWithColor(c, CGSizeMake(0, 1.5), 4, [UIColor colorWithWhite:0 alpha:0.18].CGColor);
        [[UIColor whiteColor] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:circle cornerRadius:dh / 2.0] fill];
        CGContextSetShadowWithColor(c, CGSizeZero, 0, NULL);
        CGRect inner = CGRectInset(circle, 0.5, 0.5);
        UIBezierPath *ring = [UIBezierPath bezierPathWithRoundedRect:inner cornerRadius:inner.size.height / 2.0];
        ring.lineWidth = 1;
        [[UIColor colorWithWhite:0 alpha:0.08] setStroke];
        [ring stroke];
    }];
    if (highlighted) pressed = img; else normal = img;
    return img;
}
void ReuseStyleSlider(UISlider *slider, UIColor *color) {
    [slider setMinimumTrackImage:nil forState:UIControlStateNormal];
    [slider setMaximumTrackImage:nil forState:UIControlStateNormal];
    // r3：iOS 26 系统滑杆自带胶囊圆点，拖动时是真的液态玻璃，图片做不出来，直接用系统的；更早系统用胶囊图
    NSOperatingSystemVersion v26 = {26, 0, 0};
    if ([[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:v26]) {
        [slider setThumbImage:nil forState:UIControlStateNormal];
        [slider setThumbImage:nil forState:UIControlStateHighlighted];
    } else {
        [slider setThumbImage:ReuseThumbImage(NO) forState:UIControlStateNormal];
        [slider setThumbImage:ReuseThumbImage(YES) forState:UIControlStateHighlighted];
    }
    slider.minimumTrackTintColor = color;
    slider.tintColor = color;
}

static NSArray<NSDictionary *> *ReuseSettingsSections(void) {
    static NSArray *secs = nil;
    if (secs) return secs;
    UIColor *accent = ReuseAccentColor();
    UIColor *green = accent, *red = accent, *orange = accent, *blue = accent,
            *purple = accent, *teal = accent, *indigo = accent;
    NSString *(^pct)(CGFloat) = ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%d%%", (int)lround(v * 100)]; };
    NSString *(^num)(CGFloat) = ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%d", (int)lround(v)]; };
    NSString *(^sec)(CGFloat) = ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%.2f 秒", v]; };
    BOOL (^antiOn)(void) = ^BOOL { return ReuseAntiRecallEnabled(); };
    BOOL (^clownOn)(void) = ^BOOL { return ReuseClownEnabled(); };
    BOOL (^cursorOn)(void) = ^BOOL { return ReuseSmoothCursorEnabled(); };
    BOOL (^bubbleOn)(void) = ^BOOL { return ReuseRoundBubbleEnabled(); };
    void (^antiRefresh)(void) = ^{ ReuseAntiRecallRefreshVisibleLabels(); };
    void (^bubbleRefresh)(void) = ^{ ReuseBubbleRefreshVisible(); };
    // 0.0-7 r3：精简成 7 组（设置键、开关 tag 不变）
    secs = @[
        @{@"h": @"通用", @"f": @"长按输入框右侧加号进入本页。右边缘左滑返回上一级；移除分割线关掉后，已隐藏的线重启微信恢复。", @"rows": @[
            @{@"k": @"sw", @"t": @"消息复用", @"i": @"arrow.up.arrow.down", @"c": green, @"tag": @0, @"key": kReuseKeyEnabled, @"on": ^BOOL { return ReuseSwitchEnabled(); }},
            @{@"k": @"sw", @"t": @"长按加号进设置", @"i": @"plus.circle", @"c": green, @"tag": @1, @"key": kReuseKeyPlusLongPressEnabled, @"on": ^BOOL { return ReusePlusLongPressEnabled(); }},
            @{@"k": @"sw", @"t": @"右边缘左滑返回", @"i": @"arrow.backward", @"c": teal, @"tag": @48, @"key": kReuseKeyEdgeBack, @"on": ^BOOL { return ReuseEdgeBackEnabled(); }},
            // r26：右边缘返回改由系统原生跟手过渡驱动（底栏原生处理），默认关
            @{@"k": @"sw", @"t": @"边缘返回用系统过渡", @"i": @"rectangle.portrait.and.arrow.right", @"c": teal, @"tag": @56, @"key": kReuseKeyEdgeBackNative, @"on": ^BOOL { return ReuseEdgeBackNativeEnabled(); },
              @"dep": ^BOOL { return ReuseEdgeBackEnabled(); }},
            @{@"k": @"sw", @"t": @"移除分割线", @"i": @"minus", @"c": teal, @"tag": @49, @"key": kReuseKeyNoSeparator, @"on": ^BOOL { return ReuseNoSeparatorEnabled(); }},
        ]},
        @{@"h": @"输入框与光标", @"f": @"左滑加号一键清空；输入框里右滑粘贴、左滑清空。光标在输入框里平滑移动；下面的参数改完下次打字生效。", @"rows": @[
            @{@"k": @"sw", @"t": @"左滑加号清空输入框", @"i": @"delete.left", @"c": green, @"tag": @2, @"key": kReuseKeyPlusSwipeClearEnabled, @"on": ^BOOL { return ReusePlusSwipeClearEnabled(); }},
            @{@"k": @"sw", @"t": @"输入框右滑粘贴/左滑清空", @"i": @"hand.draw", @"c": teal, @"tag": @47, @"key": kReuseKeyInputSwipe, @"on": ^BOOL { return ReuseInputSwipeEnabled(); }},
            @{@"k": @"sl", @"t": @"输入框圆角", @"i": @"rectangle.roundedbottom", @"c": green, @"key": kReuseKeyInputBoxCornerRadius, @"min": @0, @"max": @30,
              @"get": ^CGFloat { return ReuseInputBoxCornerRadius(); }, @"fmt": num},
            @{@"k": @"sw", @"t": @"光标平滑滑动", @"i": @"text.cursor", @"c": blue, @"tag": @5, @"key": kReuseKeySmoothCursorEnabled, @"on": ^BOOL { return ReuseSmoothCursorEnabled(); }},
            @{@"k": @"sl", @"t": @"轮询间隔", @"i": @"timer", @"c": blue, @"key": kReuseKeyCursorPollInterval, @"min": @0.02, @"max": @0.2,
              @"get": ^CGFloat { return ReuseCursorPollInterval(); }, @"fmt": sec, @"dep": cursorOn},
            @{@"k": @"sl", @"t": @"滑动时长", @"i": @"move.3d", @"c": blue, @"key": kReuseKeyCursorAnimDuration, @"min": @0.05, @"max": @0.5,
              @"get": ^CGFloat { return ReuseCursorAnimDuration(); }, @"fmt": sec, @"dep": cursorOn},
            @{@"k": @"sl", @"t": @"光标宽度", @"i": @"rectangle.portrait", @"c": blue, @"key": kReuseKeyCursorWidth, @"min": @1, @"max": @4,
              @"get": ^CGFloat { return ReuseCursorWidth(); }, @"fmt": ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%.1f", v]; }, @"dep": cursorOn},
            @{@"k": @"sl", @"t": @"闪烁间隔", @"i": @"lightbulb", @"c": blue, @"key": kReuseKeyCursorBlinkInterval, @"min": @0.3, @"max": @1.0,
              @"get": ^CGFloat { return ReuseCursorBlinkInterval(); }, @"fmt": sec, @"dep": cursorOn},
        ]},
        @{@"h": @"消息", @"f": @"左右滑消息执行的动作在这里选；点引用可跳到原消息。对方撤回的消息照常保留，气泡旁标出「已撤回」。", @"rows": @[
            @{@"k": @"nav", @"t": @"右滑消息", @"i": @"arrow.right", @"c": teal, @"sel": @"reuseShowSwipeRightPicker",
              @"detail": ^NSString * { return ReuseSwipeActionName(NO); }},
            @{@"k": @"nav", @"t": @"左滑消息", @"i": @"arrow.left", @"c": teal, @"sel": @"reuseShowSwipeLeftPicker",
              @"detail": ^NSString * { return ReuseSwipeActionName(YES); }},
            @{@"k": @"sw", @"t": @"快速定位引用", @"i": @"arrow.uturn.up", @"c": teal, @"tag": @44, @"key": kReuseKeyQuoteLocate, @"on": ^BOOL { return ReuseQuoteLocateEnabled(); }},
            @{@"k": @"sw", @"t": @"多选拖动排序", @"i": @"line.3.horizontal", @"c": teal, @"tag": @40, @"key": kReuseKeyMsgSortEnabled, @"on": ^BOOL { return ReuseMsgSortEnabled(); }},
            @{@"k": @"sw", @"t": @"防撤回", @"i": @"arrow.uturn.backward", @"c": red, @"tag": @19, @"key": kReuseKeyAntiRecallEnabled, @"on": ^BOOL { return ReuseAntiRecallEnabled(); }},
            @{@"k": @"sl", @"t": @"标签字号", @"i": @"textformat.size", @"c": red, @"key": kReuseKeyAntiRecallLabelFontSize, @"min": @10, @"max": @24,
              @"get": ^CGFloat { return ReuseAntiRecallLabelFontSize(); }, @"fmt": num, @"dep": antiOn, @"after": antiRefresh},
            @{@"k": @"nav", @"t": @"标签颜色", @"i": @"paintpalette", @"c": red, @"sel": @"reuseShowAntiRecallColorPicker",
              @"detail": ^NSString * { return ReuseAntiRecallLabelColorName(); }, @"dep": antiOn},
            @{@"k": @"sl", @"t": @"标签粗细", @"i": @"bold", @"c": red, @"key": kReuseKeyAntiRecallLabelWeight, @"min": @0, @"max": @1,
              @"get": ^CGFloat { id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReuseKeyAntiRecallLabelWeight]; return v ? [v floatValue] : 0.392f; },
              @"fmt": pct, @"dep": antiOn, @"after": antiRefresh},
            @{@"k": @"sw", @"t": @"小丑改消息", @"i": @"theatermasks", @"c": orange, @"tag": @3, @"key": kReuseKeyClownEnabled, @"on": ^BOOL { return ReuseClownEnabled(); }},
            @{@"k": @"sl", @"t": @"弹窗透明度", @"i": @"circle.lefthalf.filled", @"c": orange, @"key": kReuseKeyClownPopupOpacity, @"min": @0.2, @"max": @1.0,
              @"get": ^CGFloat { return ReuseClownPopupOpacity(); }, @"fmt": pct, @"dep": clownOn},
        ]},
        @{@"h": @"气泡与头像", @"f": @"圆角气泡去掉小尖角，只对文字消息生效。浅色模式文字是黑的，选浅一点的颜色；深色模式文字是白的，选深一点的。深色选「自动」会跟着浅色的选择自动配深色版。", @"rows": @[
            @{@"k": @"sw", @"t": @"圆角气泡", @"i": @"bubble.left", @"c": teal, @"tag": @30, @"key": kReuseKeyRoundBubbleEnabled, @"on": ^BOOL { return ReuseRoundBubbleEnabled(); }},
            @{@"k": @"sl", @"t": @"气泡圆角", @"i": @"app", @"c": teal, @"key": kReuseKeyBubbleCornerRadius, @"min": @0, @"max": @20,
              @"get": ^CGFloat { return ReuseBubbleCornerRadius(); }, @"fmt": num, @"dep": bubbleOn, @"after": bubbleRefresh},
            @{@"k": @"nav", @"t": @"我的气泡 · 浅色", @"i": @"sun.max", @"c": teal, @"sel": @"reuseShowSelfLightBubbleColorPicker",
              @"detail": ^NSString * { return ReuseBubbleColorName(YES, NO); }, @"dep": bubbleOn},
            @{@"k": @"nav", @"t": @"我的气泡 · 深色", @"i": @"moon", @"c": teal, @"sel": @"reuseShowSelfDarkBubbleColorPicker",
              @"detail": ^NSString * { return ReuseBubbleColorName(YES, YES); }, @"dep": bubbleOn},
            @{@"k": @"nav", @"t": @"对方气泡 · 浅色", @"i": @"sun.max.fill", @"c": teal, @"sel": @"reuseShowOtherLightBubbleColorPicker",
              @"detail": ^NSString * { return ReuseBubbleColorName(NO, NO); }, @"dep": bubbleOn},
            @{@"k": @"nav", @"t": @"对方气泡 · 深色", @"i": @"moon.fill", @"c": teal, @"sel": @"reuseShowOtherDarkBubbleColorPicker",
              @"detail": ^NSString * { return ReuseBubbleColorName(NO, YES); }, @"dep": bubbleOn},
            @{@"k": @"sl", @"t": @"表情包圆角", @"i": @"face.smiling", @"c": teal, @"key": kReuseKeyEmoticonCornerRadius, @"min": @0, @"max": @30,
              @"get": ^CGFloat { return ReuseEmoticonCornerRadius(); }, @"fmt": num},
            @{@"k": @"sw", @"t": @"引用圆角", @"i": @"text.quote", @"c": teal, @"tag": @50, @"key": kReuseKeyQuoteRound, @"on": ^BOOL { return ReuseQuoteRoundEnabled(); }},
            @{@"k": @"sw", @"t": @"圆角头像", @"i": @"person.crop.circle", @"c": teal, @"tag": @43, @"key": kReuseKeyRoundAvatar, @"on": ^BOOL { return ReuseRoundAvatarEnabled(); }},
            @{@"k": @"sl", @"t": @"头像圆角", @"i": @"circle", @"c": teal, @"key": kReuseKeyAvatarCornerRadius, @"min": @0, @"max": @20,
              @"get": ^CGFloat { return ReuseAvatarCornerRadius(); }, @"fmt": num,
              @"dep": ^BOOL { return ReuseRoundAvatarEnabled(); }},
        ]},
        @{@"h": @"聊天页与会话列表", @"f": @"置顶数量达到这个数就折叠，微信原版是 7 个。", @"rows": @[
            @{@"k": @"sw", @"t": @"聊天页搜索按钮", @"i": @"magnifyingglass", @"c": teal, @"tag": @45, @"key": kReuseKeyChatSearchButton, @"on": ^BOOL { return ReuseChatSearchButtonEnabled(); }},
            @{@"k": @"sw", @"t": @"查找聊天面板", @"i": @"rectangle.bottomhalf.inset.filled", @"c": teal, @"tag": @51, @"key": kReuseKeySearchPanel, @"on": ^BOOL { return ReuseSearchPanelEnabled(); },
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled(); }},
            @{@"k": @"sw", @"t": @"定位时聊天放进面板（试验）", @"i": @"bubble.left.and.bubble.right", @"c": teal, @"tag": @52, @"key": kReuseKeySearchLocateEmbed, @"on": ^BOOL { return ReuseSearchLocateEmbed(); },
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeySearchPanel]; }},
            // r17：查找聊天面板的三项（右滑返回默认关；圆角、动画也能在面板左上角的设置小窗里调）
            @{@"k": @"sw", @"t": @"面板右滑返回", @"i": @"hand.point.right", @"c": teal, @"tag": @53, @"key": kReuseKeySearchPanelSwipeBack, @"on": ^BOOL { return ReuseSearchPanelSwipeBackEnabled(); },
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeySearchPanel]; }},
            @{@"k": @"nav", @"t": @"面板圆角", @"i": @"rectangle.roundedbottom", @"c": teal, @"sel": @"reuseShowSearchRadiusPicker",
              @"detail": ^NSString * { float r = [[NSUserDefaults standardUserDefaults] floatForKey:kReuseKeySearchPanelRadius]; return r > 0 ? [NSString stringWithFormat:@"%d", (int)lroundf(r)] : @"自动"; },
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeySearchPanel]; }},
            @{@"k": @"nav", @"t": @"打开/关闭动画", @"i": @"sparkles", @"c": teal, @"sel": @"reuseShowSearchAnimPicker",
              @"detail": ^NSString * { return [[NSUserDefaults standardUserDefaults] integerForKey:kReuseKeySearchPanelAnim] == 1 ? @"弹簧" : @"浮现"; },
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeySearchPanel]; }},
            // r26：笔记页在面板里用原生视图显示（默认关）；聊天页「N条新消息」等胶囊换液态玻璃（默认关）
            @{@"k": @"sw", @"t": @"笔记原生显示", @"i": @"note.text", @"c": teal, @"tag": @54, @"key": kReuseKeySearchNoteNative, @"on": ^BOOL { return ReuseNoteNativeEnabled(); },
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeySearchPanel]; }},
            @{@"k": @"sw", @"t": @"新消息提示玻璃", @"i": @"chevron.up.circle", @"c": teal, @"tag": @55, @"key": kReuseKeyNewMsgPillGlass, @"on": ^BOOL { return ReuseNewMsgPillGlassEnabled(); }},
            @{@"k": @"sw", @"t": @"隐藏转发截图", @"i": @"eye.slash", @"c": teal, @"tag": @41, @"key": kReuseKeyHideScreenshotForward, @"on": ^BOOL { return ReuseHideScreenshotForwardEnabled(); }},
            @{@"k": @"sw", @"t": @"隐藏备注下原群名", @"i": @"person.2", @"c": teal, @"tag": @42, @"key": kReuseKeyHideGroupOrigName, @"on": ^BOOL { return ReuseHideGroupOrigNameEnabled(); }},
            @{@"k": @"sl", @"t": @"置顶折叠", @"i": @"pin.fill", @"c": indigo, @"key": kReuseKeyFoldTopCount, @"min": @1, @"max": @20, @"int": @YES,
              @"get": ^CGFloat { return (CGFloat)ReuseFoldTopCount(); }, @"fmt": ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%d 个", (int)lround(v)]; },
              @"after": ^{
                  @try {
                      id context = [%c(MMContext) currentContext];
                      id center = context ? [context serviceCenter] : nil;
                      id mgr = center ? [center getService:%c(MainSessionMgr)] : nil;
                      if (mgr && [mgr respondsToSelector:@selector(updateMainSessionList)]) [mgr updateMainSessionList];
                  } @catch (__unused NSException *e) {}
              }},
        ]},
        @{@"h": @"长按菜单", @"f": @"长按消息弹出的菜单；深浅两档分别对应浅色和深色模式。", @"rows": @[
            @{@"k": @"nav", @"t": @"隐藏菜单按钮", @"i": @"eye.slash", @"c": purple, @"sel": @"reuseShowHiddenMenuEditor",
              @"detail": ^NSString * { return ReuseHiddenMenuSummary(); }},
            @{@"k": @"sl", @"t": @"菜单圆角", @"i": @"rectangle.roundedtop", @"c": purple, @"key": kReuseKeyMenuCornerRadius, @"min": @0, @"max": @40,
              @"get": ^CGFloat { return ReuseMenuCornerRadius(); }, @"fmt": num},
            @{@"k": @"sl", @"t": @"背景深浅 · 浅色模式", @"i": @"sun.max", @"c": purple, @"key": kReuseKeyMenuBgLightAlpha, @"min": @0, @"max": @0.9,
              @"get": ^CGFloat { return ReuseMenuBgLightAlpha(); }, @"fmt": pct},
            @{@"k": @"sl", @"t": @"背景深浅 · 深色模式", @"i": @"moon", @"c": purple, @"key": kReuseKeyMenuBgDarkAlpha, @"min": @0, @"max": @0.9,
              @"get": ^CGFloat { return ReuseMenuBgDarkAlpha(); }, @"fmt": pct},
            @{@"k": @"nav", @"t": @"背景颜色", @"i": @"paintpalette", @"c": purple, @"sel": @"reuseShowMenuBgColorPicker",
              @"detail": ^NSString * { return ReuseMenuBgColorName(); }},
        ]},
        @{@"h": @"诊断", @"f": @"出问题时复制或导出发给开发者。详细诊断打开后多记视图树等长内容（默认关）。", @"rows": @[
            @{@"k": @"nav", @"t": @"复制功能诊断", @"i": @"doc.on.doc", @"c": teal, @"sel": @"reuseCopyFeatureDiag"},
            @{@"k": @"nav", @"t": @"导出诊断", @"i": @"square.and.arrow.up", @"c": teal, @"sel": @"reuseExportFeatureDiag"},       // 0.0-8
            @{@"k": @"nav", @"t": @"清空诊断", @"i": @"trash", @"c": teal, @"sel": @"reuseClearFeatureDiag"},                         // 0.0-8
            @{@"k": @"sw", @"t": @"详细诊断", @"i": @"text.magnifyingglass", @"c": teal, @"tag": @57, @"key": kReuseKeyVerboseDiag, @"on": ^BOOL { return ReuseDiagVerbose(); }},   // 0.0-8，默认关
        ]},
    ];
    return secs;
}
@implementation ReuseSettingsViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"";   // 0.0-2：导航栏不显示标题，头部已经有昵称了，免得重叠
    self.navigationItem.title = @"";
    // v48：背景彻底重做——磨砂不要了，改成自己画的渐变 + 三团彩色光晕。
    // 磨砂糊的是背后那页白色的微信设置页，糊完还是白，所以怎么修都白；
    // 自己画的底色不依赖背后是什么，浅色粉彩、深色深空，稳稳地好看。
    self.view.backgroundColor = [UIColor clearColor];
    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.backgroundColor = [UIColor clearColor];
    UIView *bgView = [[UIView alloc] initWithFrame:tv.bounds];
    bgView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = bgView.bounds;
    grad.startPoint = CGPointMake(0, 0);
    grad.endPoint = CGPointMake(1, 1);
    [bgView.layer addSublayer:grad];
    self.reuseBgGradient = grad;
    // v50：蓝、紫、粉三团光晕移除了——只留渐变 + 奶白，干净的输入法磨砂。
    // 奶白层：盖在渐变上，把颜色压淡、压匀，输入法键盘那个磨砂味就有了。
    UIView *milk = [[UIView alloc] initWithFrame:bgView.bounds];
    milk.backgroundColor = [UIColor whiteColor];
    milk.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    milk.userInteractionEnabled = NO;
    [bgView addSubview:milk];
    self.reuseBgMilk = milk;
    tv.backgroundView = bgView;
    ReuseRefreshSettingsBackground(self);
    tv.dataSource = self;
    tv.delegate = self;
    // v45：头部改成账号本人——标题是微信昵称，图标是账号头像
    // （微信自己的 MMHeadImageView 画圆角头像；拿不到就回退到蓝圆徽标）。
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, 118 + 52)];   // 0.0-8：下面多一行搜索框
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.backgroundColor = [UIColor clearColor];
    UIView *avatarView = nil;
    NSString *usrName = nil;
    ReuseSelfHeadInfo(&usrName, NULL);
    // v52：不再靠 MMHeadImageView 的异步加载——它要显式触发才加载，
    // 不触发就是透明的，所以之前一直不显示。改成同步取 UIImage
    // （优先用「我」页已加载好的那张头像，其次 MMHeadImageMgr 按用户名取），
    // 画在普通 UIImageView 里；取不到才回退蓝徽标。
    UIImage *avatarImg = ReuseSelfAvatarImage(self, usrName);
    if (avatarImg) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:avatarImg];
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        avatarView = iv;
    }
    if (avatarView) {
        avatarView.frame = CGRectMake(0, 16, 60, 60);
        avatarView.center = CGPointMake(header.bounds.size.width / 2.0, 46);
        avatarView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        avatarView.layer.cornerRadius = 30;
        avatarView.layer.masksToBounds = YES;
        [header addSubview:avatarView];
    } else {
        UIView *badge = [[UIView alloc] initWithFrame:CGRectMake(0, 16, 60, 60)];
        badge.backgroundColor = ReuseAccentColor();
        badge.layer.cornerRadius = 30;
        badge.center = CGPointMake(header.bounds.size.width / 2.0, 46);
        badge.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        UIImageView *badgeIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.up.arrow.down"]];
        badgeIcon.tintColor = [UIColor whiteColor];
        badgeIcon.frame = CGRectMake(15, 15, 30, 30);
        badgeIcon.contentMode = UIViewContentModeScaleAspectFit;
        [badge addSubview:badgeIcon];
        [header addSubview:badge];
    }
    UILabel *nameLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 82, header.bounds.size.width, 22)];
    NSString *nick = ReuseSelfNickName();
    nameLabel.text = nick.length ? nick : @"WeChatReuse";
    nameLabel.font = [UIFont boldSystemFontOfSize:19];
    nameLabel.textAlignment = NSTextAlignmentCenter;
    nameLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:nameLabel];
    UILabel *verLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 104, header.bounds.size.width, 14)];
    verLabel.text = [NSString stringWithFormat:@"微信聊天增强 · %@", kReusePluginVersion];
    verLabel.font = [UIFont systemFontOfSize:12];
    verLabel.textColor = [UIColor secondaryLabelColor];
    verLabel.textAlignment = NSTextAlignmentCenter;
    verLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:verLabel];
    // 0.0-8：搜索框（普通 UITextField，不用 UISearchBar，免得被查找聊天面板的 UISearchBar 钩子碰到）
    UITextField *sf = [[UITextField alloc] initWithFrame:CGRectMake(20, 128, header.bounds.size.width - 40, 36)];
    sf.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    sf.backgroundColor = [UIColor tertiarySystemFillColor];
    sf.layer.cornerRadius = 10;
    sf.layer.cornerCurve = kCACornerCurveContinuous;
    sf.placeholder = @"搜索设置";
    sf.font = [UIFont systemFontOfSize:16];
    sf.clearButtonMode = UITextFieldViewModeWhileEditing;
    sf.returnKeyType = UIReturnKeyDone;
    sf.autocorrectionType = UITextAutocorrectionTypeNo;
    UIImageView *mag = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    mag.tintColor = [UIColor secondaryLabelColor];
    mag.contentMode = UIViewContentModeCenter;
    mag.frame = CGRectMake(0, 0, 34, 36);
    sf.leftView = mag;
    sf.leftViewMode = UITextFieldViewModeAlways;
    sf.delegate = self;
    [sf addTarget:self action:@selector(reuseFilterChanged:) forControlEvents:UIControlEventEditingChanged];
    [header addSubview:sf];
    self.reuseSearchField = sf;
    tv.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    tv.tableHeaderView = header;
    UILabel *footer = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, 30)];
    footer.text = @"所有设置即改即生效，无需重启微信";
    footer.font = [UIFont systemFontOfSize:12];
    footer.textColor = [UIColor secondaryLabelColor];
    footer.textAlignment = NSTextAlignmentCenter;
    footer.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    tv.tableFooterView = footer;
    [self.view addSubview:tv];
    self.tableView = tv;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // v48：底色不用再反复确认了（渐变是自己画的，系统刷不掉）；
    // 只让渐变层跟上表格大小。
    if (self.reuseEmbedded) return;
    if (self.reuseBgGradient) self.reuseBgGradient.frame = self.tableView.backgroundView.bounds;
    // 0.0-2：微信这页表格会钻到导航栏下面，头部被导航栏压住。
    // 自己按安全区留出顶部，第一次排版时滚到最顶。
    UITableView *tv = self.tableView;
    CGFloat top = self.view.safeAreaInsets.top, bottom = self.view.safeAreaInsets.bottom;
    if (top > 0 && tv.contentInsetAdjustmentBehavior != UIScrollViewContentInsetAdjustmentNever) {
        tv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    }
    if (fabs(tv.contentInset.top - top) > 0.5 || fabs(tv.contentInset.bottom - bottom) > 0.5) {
        BOOL atTop = tv.contentOffset.y <= -tv.contentInset.top + 1;
        tv.contentInset = UIEdgeInsetsMake(top, 0, bottom, 0);
        tv.scrollIndicatorInsets = tv.contentInset;
        if (atTop) tv.contentOffset = CGPointMake(0, -top);
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    // v48：深浅模式一切换，渐变和光晕的颜色跟着换。
    if (self.traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle) {
        ReuseRefreshSettingsBackground(self);
    }
}
// ---------- 0.0-1：设置页按功能重新分组，声明式行表 ----------
// 每行一个字典：k=类型（sw 开关 / sl 滑杆 / nav 点进去选），t 标题，
// i 图标（SF Symbol，画在彩色圆角方块上，像系统设置），dep 依赖哪个开关
// （开关关掉时这一行变灰不可调）。设置键、开关 tag 全部沿用旧版，
// 已经调好的值不受影响。
// 0.0-8 B8：行表抽成 C 函数（设置页 / 诊断的开关状态串共用）；开关行自带设置键 key 和读取 on，不再按 tag 查表（tag 照旧设在 UISwitch 上）
- (NSArray<NSDictionary *> *)reuseSections {
    if (self.reuseFilter.length && self.reuseFilteredSections) return self.reuseFilteredSections;   // 0.0-8：搜索中
    return ReuseSettingsSections();
}
// 0.0-8：设置页搜索：标题或分组名含关键字（不分大小写）的行留下，没行的分组不显示
- (void)reuseFilterChanged:(UITextField *)tf {
    NSString *q = [tf.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    self.reuseFilter = q.length ? q : nil;
    if (q.length) {
        NSMutableArray *out = [NSMutableArray array];
        for (NSDictionary *sec in ReuseSettingsSections()) {
            BOOL secHit = [sec[@"h"] rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound;
            NSMutableArray *rows = [NSMutableArray array];
            for (NSDictionary *r in sec[@"rows"]) {
                if (secHit || [r[@"t"] rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) [rows addObject:r];
            }
            if (!rows.count) continue;
            NSMutableDictionary *d = [sec mutableCopy];
            d[@"rows"] = rows;
            [out addObject:d];
        }
        self.reuseFilteredSections = out;
    } else {
        self.reuseFilteredSections = nil;
    }
    [self.tableView reloadData];
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf { [tf resignFirstResponder]; return YES; }
- (NSDictionary *)reuseRowAt:(NSIndexPath *)ip { return [self reuseSections][ip.section][@"rows"][ip.row]; }
- (BOOL)reuseRowEnabled:(NSDictionary *)row {
    BOOL (^dep)(void) = row[@"dep"];
    return dep ? dep() : YES;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return (NSInteger)[self reuseSections].count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return [self reuseSections][s][@"h"]; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    NSString *f = [self reuseSections][s][@"f"];
    return f.length ? f : nil;
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)[[self reuseSections][s][@"rows"] count]; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return [[self reuseRowAt:ip][@"k"] isEqualToString:@"sl"] ? 86.0 : kReuseCellTopH;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = [self reuseRowAt:ip];
    NSString *k = row[@"k"];
    BOOL enabled = [self reuseRowEnabled:row];
    UIColor *tint = row[@"c"];
    NSString *rid = [k isEqualToString:@"sl"] ? @"reuseSliderCell" : ([k isEqualToString:@"sw"] ? @"reuseSwitchCell" : @"reuseNavCell");
    ReuseSettingCell *c = [tv dequeueReusableCellWithIdentifier:rid];
    if (!c) {
        c = [[ReuseSettingCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid];
        if ([k isEqualToString:@"sl"]) [c.slider addTarget:self action:@selector(onReuseRowSliderChanged:) forControlEvents:UIControlEventValueChanged];
        if ([k isEqualToString:@"sw"]) {
            UISwitch *sw = [[UISwitch alloc] init];
            [sw addTarget:self action:@selector(onReuseSettingSwitchFlipped:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = sw;
        }
    }
    c.backgroundColor = [[UIColor systemBackgroundColor] colorWithAlphaComponent:0.55];
    c.iconView.image = ReuseSettingsTile(row[@"i"], tint);
    c.titleLabel.text = row[@"t"];
    c.contentView.alpha = enabled ? 1.0 : 0.4;
    c.userInteractionEnabled = enabled;
    c.slider.hidden = ![k isEqualToString:@"sl"];
    c.badgeLabel.hidden = c.slider.hidden;
    c.detailLabel.hidden = ![k isEqualToString:@"nav"];
    if ([k isEqualToString:@"sl"]) {
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        ReuseStyleSlider(c.slider, tint);
        c.slider.minimumValue = [row[@"min"] floatValue];
        c.slider.maximumValue = [row[@"max"] floatValue];
        CGFloat (^get)(void) = row[@"get"];
        CGFloat v = get();
        c.slider.value = v;
        c.slider.enabled = enabled;
        NSString *(^fmt)(CGFloat) = row[@"fmt"];
        c.badgeLabel.text = fmt(v);
        c.badgeLabel.textColor = tint;
        c.badgeLabel.backgroundColor = [tint colorWithAlphaComponent:0.14];
        objc_setAssociatedObject(c.slider, &kReuseRowIPKey, ip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if ([k isEqualToString:@"sw"]) {
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = (UISwitch *)c.accessoryView;
        sw.tag = [row[@"tag"] integerValue];   // tag 照旧（诊断 / 附带刷新按它）
        BOOL (^on)(void) = row[@"on"];
        sw.on = on ? on() : NO;
        objc_setAssociatedObject(sw, &kReuseRowKeyKey, row[@"key"], OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // 0.0-8 B8
    } else {
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        c.selectionStyle = enabled ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
        NSString *(^detail)(void) = row[@"detail"];
        c.detailLabel.text = detail ? detail() : nil;
    }
    [c setNeedsLayout];
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = [self reuseRowAt:ip];
    if (![row[@"k"] isEqualToString:@"nav"] || ![self reuseRowEnabled:row]) return;
    SEL sel = NSSelectorFromString(row[@"sel"]);
    if ([self respondsToSelector:sel]) ((void (*)(id, SEL))objc_msgSend)(self, sel);
}
// 所有滑杆共用：夹在范围内、存、更新右侧数值，再跑这一行的附带刷新。
- (void)onReuseRowSliderChanged:(UISlider *)slider {
    NSIndexPath *ip = objc_getAssociatedObject(slider, &kReuseRowIPKey);
    if (!ip) return;
    NSDictionary *row = [self reuseRowAt:ip];
    CGFloat v = MIN(MAX(slider.value, [row[@"min"] floatValue]), [row[@"max"] floatValue]);
    if ([row[@"int"] boolValue]) ReuseSetPref(row[@"key"], @((NSInteger)lround(v)));
    else ReuseSetPref(row[@"key"], @((float)v));
    NSString *(^fmt)(CGFloat) = row[@"fmt"];
    UIView *cv = slider.superview;
    while (cv && ![cv isKindOfClass:[ReuseSettingCell class]]) cv = cv.superview;
    ReuseSettingCell *cell = (ReuseSettingCell *)cv;
    cell.badgeLabel.text = fmt(v);
    [cell setNeedsLayout];
    void (^after)(void) = row[@"after"];
    if (after) after();
}
- (void)reuseShowHiddenMenuEditor {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"隐藏菜单按钮" message:@"输入要隐藏的按钮名字，多个用中文逗号，分隔，例如：转语，复读鸡" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [[NSUserDefaults standardUserDefaults] stringForKey:kReuseKeyHiddenMenuTitles] ?: @"";
        tf.placeholder = @"例如：转语，复读鸡";
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = alert.textFields.firstObject.text ?: @"";
        ReuseSetPref(kReuseKeyHiddenMenuTitles, text);
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.0-8：导出诊断 = 头 + 日志写成 .txt，用系统分享面板发出去
- (void)reuseExportFeatureDiag {
    NSString *text = [ReuseDiagHeader() stringByAppendingString:ReuseDiagSnapshot()];
    NSString *dir = [ReuseDiagFilePath() stringByDeletingLastPathComponent];
    NSString *path = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"WeChatReuse-%@-diag.txt", kReusePluginVersion]];
    NSError *err = nil;
    if (![text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&err]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"导出失败" message:err.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
    avc.popoverPresentationController.sourceView = self.view;
    avc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:avc animated:YES completion:nil];
}
// 0.0-8：清空诊断（内存 + 文件），先确认
- (void)reuseClearFeatureDiag {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"清空诊断？" message:@"已记的诊断内容会全部删掉。" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"清空" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x) {
        ReuseDiagClear();
        ReuseShowToast(@"诊断已清空");
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)reuseCopyFeatureDiag {
    [UIPasteboard generalPasteboard].string = [ReuseDiagHeader() stringByAppendingString:ReuseDiagSnapshot()];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"已复制" message:@"粘贴发给我就行。" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)reuseShowSwipePickerLeft:(BOOL)left {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:left ? @"左滑消息" : @"右滑消息" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in @[@"无", @"引用", @"复读", @"复用"]) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            ReuseSetPref(left ? kReuseKeySwipeLeftAction : kReuseKeySwipeRightAction, name);
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// r17：查找聊天面板的圆角 / 打开关闭动画（面板左上角设置小窗里的滑杆可以 16~56 任意调，这里给几个常用值）
- (void)reuseShowSearchRadiusPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"面板圆角" message:@"在面板左上角的设置按钮里可以用滑杆细调。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSNumber *n in @[@0, @16, @24, @32, @40, @48, @56]) {
        NSString *name = n.intValue == 0 ? @"自动" : [NSString stringWithFormat:@"%d", n.intValue];
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            ReuseSetPref(kReuseKeySearchPanelRadius, @(n.floatValue));
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)reuseShowSearchAnimPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"打开/关闭动画" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = @[@"浮现", @"弹簧"];
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[(NSUInteger)i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            ReuseSetPref(kReuseKeySearchPanelAnim, @(i));
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)reuseShowSwipeRightPicker { [self reuseShowSwipePickerLeft:NO]; }
- (void)reuseShowSwipeLeftPicker { [self reuseShowSwipePickerLeft:YES]; }
- (void)reuseShowSelfLightBubbleColorPicker { [self reuseShowBubbleColorPickerForSelf:YES dark:NO]; }
- (void)reuseShowSelfDarkBubbleColorPicker { [self reuseShowBubbleColorPickerForSelf:YES dark:YES]; }
- (void)reuseShowOtherLightBubbleColorPicker { [self reuseShowBubbleColorPickerForSelf:NO dark:NO]; }
- (void)reuseShowOtherDarkBubbleColorPicker { [self reuseShowBubbleColorPickerForSelf:NO dark:YES]; }
- (void)reuseShowBubbleColorPickerForSelf:(BOOL)isSelf dark:(BOOL)dark {
    NSString *key = ReuseBubbleColorKey(isSelf, dark);
    NSString *title = [NSString stringWithFormat:@"%@气泡 · %@", isSelf ? @"我的" : @"对方", dark ? @"深色模式" : @"浅色模式"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in (dark ? ReuseBubbleDarkColorNames() : ReuseBubbleColorNames())) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            ReuseSetPref(key, name);
            [weakSelf.tableView reloadData];
            ReuseBubbleRefreshVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"自定义…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIColorPickerViewController *p = [[UIColorPickerViewController alloc] init];
        p.supportsAlpha = NO;
        p.title = title;
        UIColor *cur = ReuseBubbleCustomColor(isSelf, dark);
        if (cur) p.selectedColor = cur;
        p.delegate = weakSelf;
        objc_setAssociatedObject(p, &kReuseBubblePickerSideKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [weakSelf presentViewController:p animated:YES completion:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)reuseSaveBubbleColorFromPicker:(UIColorPickerViewController *)p {
    NSString *key = objc_getAssociatedObject(p, &kReuseBubblePickerSideKey);
    if (!key.length) return;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![p.selectedColor getRed:&r green:&g blue:&b alpha:&a]) return;
    NSString *hex = [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(MIN(MAX(r, 0), 1) * 255), (int)lround(MIN(MAX(g, 0), 1) * 255), (int)lround(MIN(MAX(b, 0), 1) * 255)];
    ReuseSetPref(key, hex);
    [self.tableView reloadData];
    ReuseBubbleRefreshVisible();
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)p { [self reuseSaveBubbleColorFromPicker:p]; }
- (void)colorPickerViewController:(UIColorPickerViewController *)p didSelectColor:(UIColor *)color continuously:(BOOL)continuously {
    if (!continuously) [self reuseSaveBubbleColorFromPicker:p];
}
- (void)onReuseSettingSwitchFlipped:(UISwitch *)sw {
    NSString *key = objc_getAssociatedObject(sw, &kReuseRowKeyKey);   // 0.0-8 B8：行自带的设置键
    if (!key.length) key = ReuseSettingsKeyForTag(sw.tag);
    if (!key.length) return;
    NSString *before = ReuseSwitchStatesString();
    ReuseSetPref(key, @(sw.isOn));
    ReuseDiagLog([NSString stringWithFormat:@"switch tag=%ld -> %d\n  before %@\n  after  %@", (long)sw.tag, sw.isOn, before, ReuseSwitchStatesString()]);
    // 0.0-1：依赖这个开关的行跟着变灰/恢复（等开关动画走完再刷）。
    __weak typeof(self) weakSelf = self;
    // 0.0-7 r2：不再整表 reloadData（会把别的开关的外观一起重置），只刷依赖开关的非开关行（变灰/恢复）
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) ss = weakSelf;
        if (!ss) return;
        NSMutableArray *ips = [NSMutableArray array];
        NSArray *secs = [ss reuseSections];
        for (NSUInteger si = 0; si < secs.count; si++) {
            NSArray *rs = secs[si][@"rows"];
            for (NSUInteger ri = 0; ri < rs.count; ri++) {
                NSDictionary *r = rs[ri];
                if (r[@"dep"] && ![r[@"k"] isEqualToString:@"sw"]) [ips addObject:[NSIndexPath indexPathForRow:(NSInteger)ri inSection:(NSInteger)si]];
            }
        }
        if (ips.count) [ss.tableView reloadRowsAtIndexPaths:ips withRowAnimation:UITableViewRowAnimationNone];
    });
    if (sw.tag == 30) ReuseBubbleRefreshVisible();
    // 防撤回开关切了立刻刷新可见消息的「已撤回」标签。
    if (sw.tag == 19) ReuseAntiRecallRefreshVisibleLabels();
    // 平滑光标开关：切了立刻生效，不用等下次进聊天页。
    // 关：一次性拆掉所有窗口的光标（聊天、朋友圈、搜索、评论……）；
    // 开：聊天输入框立刻装上，其他窗口点进去打字时由通用 hook 装。
    if (sw.tag == 5) {
        if (sw.isOn) {
            UITextView *tv = ReuseFindChatInputTextView();
            if (tv) ReuseSmoothCursorSetup(tv);
        } else {
            ReuseSmoothCursorTeardownAll();
        }
    }
}

// v48：菜单背景颜色选择——点 (3,4) 弹出 12 种预设，选了立刻存，
// 下次长按消息弹菜单就用新颜色（深浅还是上面两个滑杆管）。
- (void)reuseShowMenuBgColorPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"菜单背景颜色" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in ReuseMenuBgColorNames()) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            ReuseSetPref(kReuseKeyMenuBgColor, name);
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// v74：已撤回标签颜色选择——点 (0,6) 弹出预设，选了立刻存并刷新标签。
- (void)reuseShowAntiRecallColorPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已撤回标签颜色" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in ReuseAntiRecallLabelColorNames()) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            ReuseSetPref(kReuseKeyAntiRecallLabelColor, name);
            [weakSelf.tableView reloadData];
            ReuseAntiRecallRefreshVisibleLabels();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

// 在窗口 VC 树里找设置页（NewSettingViewController）。
static UIViewController *ReuseFindSettingsVC(void) {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            UIViewController *vc = ReuseFindVC(w.rootViewController, @"NewSettingViewController");
            if (vc) return vc;
        }
    }
    return nil;
}

// ---------- 0.0-3：长按加号 / 神秘入口 → 液态玻璃悬浮面板 ----------
// 参照抖音插件的双指面板：聊天页中间弹一张悬浮卡片，卡片本身是系统液态玻璃
// （UIGlassEffect，iOS 26 起，运行时查找；更低的系统用系统材质毛玻璃）。
// 卡片里自带导航：首页 7 个分类，点进去在卡片里推二级页，面板上任意位置右滑返回。
// 打开从 88% 弹性放大，点外面或 ✕ 关闭。二级页直接复用设置页的行表和单元格，
// 设置键全部不变。
static UIColor *ReusePanelDyn(UIColor *light, UIColor *dark) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark ? dark : light;
    }];
}

// 0.0-8：统一的玻璃视图——iOS 26 UIGlassEffect，没有就用调用处原来的模糊样式（每处传自己原来的样式，效果一样）
UIVisualEffectView *ReuseMakeGlassView(UIBlurEffectStyle fallback) {
    UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:fallback];
    return [[UIVisualEffectView alloc] initWithEffect:g];
}
static UIVisualEffect *ReuseLiquidGlassEffect(void) {
    Class gc = NSClassFromString(@"UIGlassEffect");
    SEL sel = NSSelectorFromString(@"effectWithStyle:");
    if (gc && [gc respondsToSelector:sel]) {
        @try {
            id eff = ((id (*)(id, SEL, NSInteger))objc_msgSend)(gc, sel, 0);
            if ([eff isKindOfClass:[UIVisualEffect class]]) return eff;
        } @catch (__unused NSException *e) {}
    }
    return nil;
}
// ================= r26：主面板和所有子页卡片同一套玻璃底 =================
// 设备上主面板比子页透：子页里微信留下的整块底色（深色模式下不是近白，r25 不清）叠在玻璃上更密。
// 统一：同一个效果对象、同一个淡色（contentView 底色）、alpha 1、玻璃自己不加底色；子页里整块底色（不只近白）都清掉，密度全由这一个淡色给。
static UIVisualEffect *gReuseSearchPanelEffect = nil;
static UIColor *gReuseSearchPanelTint = nil;
static const CGFloat kReuseSearchPanelGlassAlpha = 1.0;
UIVisualEffect *ReuseSearchPanelGlassEffect(void) {
    if (!gReuseSearchPanelEffect) gReuseSearchPanelEffect = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    return gReuseSearchPanelEffect;
}
static UIColor *ReuseSearchPanelGlassTint(void) {
    if (!gReuseSearchPanelTint) gReuseSearchPanelTint = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0 alpha:0.22] : [UIColor colorWithWhite:1 alpha:0.18];
    }];
    return gReuseSearchPanelTint;
}
// 返回改了几处（0 = 已经一样）
NSUInteger ReuseSearchPanelGlassApply(UIView *v) {
    if (![v isKindOfClass:[UIVisualEffectView class]]) return 0;
    UIVisualEffectView *ev = (UIVisualEffectView *)v;
    NSUInteger n = 0;
    UIVisualEffect *e = ReuseSearchPanelGlassEffect();
    if (ev.effect != e) { ev.effect = e; n++; }
    if (ev.backgroundColor) { ev.backgroundColor = nil; n++; }
    UIColor *t = ReuseSearchPanelGlassTint();
    if (ev.contentView.backgroundColor != t) { ev.contentView.backgroundColor = t; n++; }
    if (fabs(ev.alpha - kReuseSearchPanelGlassAlpha) > 0.001 && ev.alpha > 0.5) { ev.alpha = kReuseSearchPanelGlassAlpha; n++; }   // 动画里淡出的（<0.5）不动
    return n;
}

static void ReusePanelStyleTable(UITableView *tv) {
    tv.backgroundColor = [UIColor clearColor];
    tv.backgroundView = nil;
    tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    tv.showsVerticalScrollIndicator = NO;
    tv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    tv.contentInset = UIEdgeInsetsMake(2, 0, 14, 0);
    if (@available(iOS 15.0, *)) tv.sectionHeaderTopPadding = 0;
}
// 每行一张 14pt 小圆角卡片，上下各留 3pt 缝。
static void ReusePanelStyleCell(ReuseSettingCell *c) {
    c.backgroundColor = [UIColor clearColor];
    c.contentYOffset = 3;
    c.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);
    if (![c.backgroundView.subviews.firstObject isKindOfClass:[UIView class]] || c.backgroundView.tag != kReuseTagPanelCellCard) {
        UIView *holder = [[UIView alloc] init];
        holder.tag = kReuseTagPanelCellCard;
        // r6：iOS 26 每行也是液态玻璃卡片；更早的系统还是半透明白卡片
        UIVisualEffect *rowGlass = ReuseLiquidGlassEffect();
        UIView *card = rowGlass ? [[UIVisualEffectView alloc] initWithEffect:rowGlass] : [[UIView alloc] init];
        card.userInteractionEnabled = NO;
        card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        card.layer.cornerRadius = 14;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        if (!rowGlass) card.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:1 alpha:0.62], [UIColor colorWithWhite:1 alpha:0.10]);
        [holder addSubview:card];
        c.backgroundView = holder;
        UIView *selHolder = [[UIView alloc] init];
        selHolder.tag = kReuseTagPanelCellCard;
        UIView *selCard = [[UIView alloc] init];
        selCard.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        selCard.layer.cornerRadius = 14;
        selCard.layer.cornerCurve = kCACornerCurveContinuous;
        selCard.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:0.85 alpha:0.7], [UIColor colorWithWhite:1 alpha:0.18]);
        [selHolder addSubview:selCard];
        c.selectedBackgroundView = selHolder;
    }
    for (UIView *h in @[c.backgroundView, c.selectedBackgroundView]) {
        UIView *card = h.subviews.firstObject;
        card.frame = CGRectInset(CGRectMake(0, 0, MAX(h.bounds.size.width, 1), MAX(h.bounds.size.height, 1)), 0, 3);
    }
}
// 页面顶栏：左返回（二级页）、中间标题（可带副标题）、右 ✕。
static UIButton *ReusePanelRoundButton(NSString *symbol, void (^handler)(void)) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithHandler:^(__unused UIAction *a) { if (handler) handler(); }]];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold];
    [b setImage:[UIImage systemImageNamed:symbol withConfiguration:cfg] forState:UIControlStateNormal];
    b.tintColor = [UIColor labelColor];
    b.layer.cornerRadius = 15;
    b.frame = CGRectMake(0, 0, 30, 30);
    UIVisualEffect *bg = ReuseLiquidGlassEffect();   // r6：✕ / 返回按钮也用液态玻璃
    if (bg) {
        UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:bg];
        gv.frame = b.bounds;
        gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        gv.userInteractionEnabled = NO;
        gv.layer.cornerRadius = 15;
        [b insertSubview:gv atIndex:0];
        dispatch_async(dispatch_get_main_queue(), ^{ if (b.imageView) [b bringSubviewToFront:b.imageView]; });
    } else {
        b.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:0 alpha:0.06], [UIColor colorWithWhite:1 alpha:0.14]);
    }
    return b;
}
static UIView *ReusePanelHeaderBar(UIViewController *vc, NSString *title, NSString *subtitle, BOOL showBack) {
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 340, 56)];
    bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UILabel *t = [[UILabel alloc] init];
    t.text = title;
    t.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    t.textAlignment = NSTextAlignmentCenter;
    t.tag = kReuseTagPanelBarTitle;
    [bar addSubview:t];
    if (subtitle.length) {
        UILabel *s = [[UILabel alloc] init];
        s.text = subtitle;
        s.font = [UIFont systemFontOfSize:11];
        s.textColor = [UIColor secondaryLabelColor];
        s.textAlignment = NSTextAlignmentCenter;
        s.tag = kReuseTagPanelBarSubtitle;
        [bar addSubview:s];
    }
    __weak UIViewController *weakVC = vc;
    UIButton *close = ReusePanelRoundButton(@"xmark", ^{
        UIViewController *owner = ReusePanelOwner(weakVC);
        [owner dismissViewControllerAnimated:YES completion:nil];
    });
    close.tag = kReuseTagPanelBarClose;
    [bar addSubview:close];
    if (showBack) {
        UIButton *back = ReusePanelRoundButton(@"chevron.left", ^{ [weakVC.navigationController popViewControllerAnimated:YES]; });
        back.tag = kReuseTagPanelBarBack;
        [bar addSubview:back];
    }
    return bar;
}
// r5：首页顶栏加自己的头像（tag 9405）：头像 + 右边两行左对齐文字，作为一个整体居中
static void ReusePanelHeaderAddAvatar(UIView *bar, UIImage *img) {
    if (!bar || !img) return;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    iv.layer.cornerRadius = MIN(ReuseAvatarCornerRadius(), 20);
    iv.layer.cornerCurve = kCACornerCurveContinuous;
    iv.tag = kReuseTagPanelBarAvatar;
    [bar addSubview:iv];
    ((UILabel *)[bar viewWithTag:kReuseTagPanelBarTitle]).textAlignment = NSTextAlignmentLeft;
    ((UILabel *)[bar viewWithTag:kReuseTagPanelBarSubtitle]).textAlignment = NSTextAlignmentLeft;
}
static void ReusePanelLayoutHeaderBar(UIView *bar, CGFloat width) {
    bar.frame = CGRectMake(0, 0, width, 56);
    UILabel *t = (UILabel *)[bar viewWithTag:kReuseTagPanelBarTitle];
    UILabel *s = (UILabel *)[bar viewWithTag:kReuseTagPanelBarSubtitle];
    UIView *av = [bar viewWithTag:kReuseTagPanelBarAvatar];
    if (av) {
        CGFloat avS = 40, gap = 10, maxText = width - 112 - avS - gap;
        CGFloat tw = MIN(maxText, ceil([t sizeThatFits:CGSizeMake(CGFLOAT_MAX, 21)].width));
        CGFloat sw2 = s ? MIN(maxText, ceil([s sizeThatFits:CGSizeMake(CGFLOAT_MAX, 14)].width)) : 0;
        CGFloat textW = MAX(tw, sw2);
        CGFloat x0 = floor((width - (avS + gap + textW)) / 2.0);
        av.frame = CGRectMake(x0, 8, avS, avS);
        CGFloat tx = x0 + avS + gap;
        // r6：按两行字体的实际行高 + 2pt 行距算整块高度，整块中线对准头像中线
        CGFloat midY = CGRectGetMidY(av.frame);
        CGFloat th = ceil(t.font.lineHeight), sh = s ? ceil(s.font.lineHeight) : 0, lg = s ? 2 : 0;
        CGFloat top = round(midY - (th + lg + sh) / 2.0);
        t.frame = CGRectMake(tx, top, textW, th);
        if (s) s.frame = CGRectMake(tx, top + th + lg, textW, sh);
    } else if (s) {
        t.frame = CGRectMake(56, 11, width - 112, 21);
        s.frame = CGRectMake(56, 32, width - 112, 14);
    } else {
        t.frame = CGRectMake(56, 17, width - 112, 22);
    }
    [bar viewWithTag:kReuseTagPanelBarClose].frame = CGRectMake(width - 16 - 30, 13, 30, 30);
    [bar viewWithTag:kReuseTagPanelBarBack].frame = CGRectMake(16, 13, 30, 30);
}
static UILabel *ReusePanelFooterLabel(NSString *text) {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.numberOfLines = 0;
    l.font = [UIFont systemFontOfSize:12];
    l.textColor = [UIColor secondaryLabelColor];
    return l;
}
static void ReusePanelLayoutFooter(UITableView *tv, UILabel *l) {
    if (!l) return;
    CGFloat w = tv.bounds.size.width;
    CGSize sz = [l sizeThatFits:CGSizeMake(w - 24, CGFLOAT_MAX)];
    CGFloat h = l.text.length ? ceil(sz.height) + 16 : 1;
    UIView *holder = tv.tableFooterView;
    if (!holder || holder.tag != kReuseTagPanelFooter) {
        holder = [[UIView alloc] init];
        holder.tag = kReuseTagPanelFooter;
        [holder addSubview:l];
    }
    if (fabs(holder.bounds.size.height - h) > 0.5 || fabs(holder.bounds.size.width - w) > 0.5 || tv.tableFooterView != holder) {
        holder.frame = CGRectMake(0, 0, w, h);
        l.frame = CGRectMake(12, 8, w - 24, h - 16);
        tv.tableFooterView = holder;
    }
}

// 二级页：设置页的子类，只显示一个分类，背景透明、行做成小卡片。
@interface ReusePanelPageController : ReuseSettingsViewController
@property (nonatomic, assign) NSInteger reuseSectionIndex;
@property (nonatomic, strong) UIView *reuseHeaderBar;
@property (nonatomic, strong) UILabel *reuseFooterLabel;
@end
@implementation ReusePanelPageController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.reuseEmbedded = YES;
    self.reuseBgGradient = nil;
    self.reuseBgMilk = nil;
    [self.tableView removeFromSuperview];
    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    ReusePanelStyleTable(tv);
    tv.dataSource = self;
    tv.delegate = self;
    [self.view addSubview:tv];
    self.tableView = tv;
    self.view.backgroundColor = [UIColor clearColor];
    NSDictionary *sec = [super reuseSections][self.reuseSectionIndex];
    self.reuseHeaderBar = ReusePanelHeaderBar(self, sec[@"h"], nil, YES);
    [self.view addSubview:self.reuseHeaderBar];
    self.reuseFooterLabel = ReusePanelFooterLabel(sec[@"f"]);
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    ReusePanelLayoutHeaderBar(self.reuseHeaderBar, b.size.width);
    self.tableView.frame = CGRectMake(12, 56, b.size.width - 24, b.size.height - 56);
    ReusePanelLayoutFooter(self.tableView, self.reuseFooterLabel);
}
- (NSArray<NSDictionary *> *)reuseSections {
    NSArray *all = [super reuseSections];
    if (self.reuseSectionIndex < 0 || self.reuseSectionIndex >= (NSInteger)all.count) return @[];
    return @[all[self.reuseSectionIndex]];
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return nil; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s { return nil; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return [super tableView:tv heightForRowAtIndexPath:ip] + 6;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [super tableView:tv cellForRowAtIndexPath:ip];
    if ([c isKindOfClass:[ReuseSettingCell class]]) ReusePanelStyleCell((ReuseSettingCell *)c);
    return c;
}
@end

// 首页：7 个分类，每行图标 + 名字 + 箭头。
@interface ReusePanelRootController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *reuseHeaderBar;
@property (nonatomic, strong) UILabel *reuseFooterLabel;
@property (nonatomic, strong) NSArray<NSDictionary *> *reuseSections;
@end
@implementation ReusePanelRootController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    ReuseSettingsViewController *model = [[ReuseSettingsViewController alloc] init];
    self.reuseSections = [model reuseSections];
    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    ReusePanelStyleTable(tv);
    tv.dataSource = self;
    tv.delegate = self;
    [self.view addSubview:tv];
    self.tableView = tv;
    NSString *nick = ReuseSelfNickName();
    self.reuseHeaderBar = ReusePanelHeaderBar(self, nick.length ? nick : @"WeChatReuse",
        [NSString stringWithFormat:@"微信聊天增强 · %@", kReusePluginVersion], NO);
    @try {
        NSString *usr = nil;
        ReuseSelfHeadInfo(&usr, NULL);
        UIImage *av = ReuseSelfAvatarImage(self, usr);
        ReuseDiagLog([NSString stringWithFormat:@"panel avatar %@", av ? @"ok" : @"none"]);
        ReusePanelHeaderAddAvatar(self.reuseHeaderBar, av);
    } @catch (__unused NSException *e) {}
    [self.view addSubview:self.reuseHeaderBar];
    self.reuseFooterLabel = ReusePanelFooterLabel(@"所有设置即改即生效，无需重启微信");
    self.reuseFooterLabel.textAlignment = NSTextAlignmentCenter;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    ReusePanelLayoutHeaderBar(self.reuseHeaderBar, b.size.width);
    self.tableView.frame = CGRectMake(12, 56, b.size.width - 24, b.size.height - 56);
    ReusePanelLayoutFooter(self.tableView, self.reuseFooterLabel);
}
+ (NSDictionary *)reuseCategoryIcon:(NSString *)name {
    static NSDictionary *m = nil;
    if (!m) m = @{
        @"输入框": @[@"keyboard", ReuseAccentColor()],
        @"防撤回": @[@"arrow.uturn.backward.circle", ReuseAccentColor()],
        @"小丑改消息": @[@"theatermasks", ReuseAccentColor()],
        @"光标": @[@"character.cursor.ibeam", ReuseAccentColor()],
        @"长按菜单": @[@"hand.tap", ReuseAccentColor()],
        @"聊天页面": @[@"bubble.left.and.bubble.right", ReuseAccentColor()],
        @"会话列表": @[@"list.bullet.rectangle", ReuseAccentColor()],
    };
    NSArray *v = m[name];
    return v ? @{@"i": v[0], @"c": v[1]} : @{@"i": @"gearshape", @"c": ReuseAccentColor()};
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.reuseSections.count; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip { return kReuseCellTopH + 6; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    ReuseSettingCell *c = [tv dequeueReusableCellWithIdentifier:@"reusePanelCat"];
    if (!c) c = [[ReuseSettingCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"reusePanelCat"];
    NSString *name = self.reuseSections[ip.row][@"h"];
    NSDictionary *icon = [[self class] reuseCategoryIcon:name];
    c.iconView.image = ReuseSettingsTile(icon[@"i"], icon[@"c"]);
    c.titleLabel.text = name;
    c.slider.hidden = YES;
    c.badgeLabel.hidden = YES;
    c.detailLabel.hidden = YES;
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    ReusePanelStyleCell(c);
    [c setNeedsLayout];
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    ReusePanelPageController *page = [[ReusePanelPageController alloc] init];
    page.reuseSectionIndex = ip.row;
    [self.navigationController pushViewController:page animated:YES];
}
@end

// 卡片内推页动画：新页从右边滑进，旧页往左退 30% 并淡出（不露黑底）；
// 返回反过来，可以跟手。
@interface ReusePanelNavAnimator : NSObject <UIViewControllerAnimatedTransitioning>
@property (nonatomic, assign) BOOL push;
@end
@implementation ReusePanelNavAnimator
- (NSTimeInterval)transitionDuration:(id<UIViewControllerContextTransitioning>)ctx { return 0.34; }
- (void)animateTransition:(id<UIViewControllerContextTransitioning>)ctx {
    UIView *container = [ctx containerView];
    UIViewController *fromVC = [ctx viewControllerForKey:UITransitionContextFromViewControllerKey];
    UIViewController *toVC = [ctx viewControllerForKey:UITransitionContextToViewControllerKey];
    UIView *from = fromVC.view, *to = toVC.view;
    CGFloat w = container.bounds.size.width;
    to.frame = [ctx finalFrameForViewController:toVC];
    if (self.push) {
        [container addSubview:to];
        to.transform = CGAffineTransformMakeTranslation(w, 0);
    } else {
        [container insertSubview:to belowSubview:from];
        to.transform = CGAffineTransformMakeTranslation(-w * 0.3, 0);
        to.alpha = 0;
    }
    BOOL interactive = [ctx isInteractive];
    UIViewAnimationOptions opt = interactive ? UIViewAnimationOptionCurveLinear : UIViewAnimationOptionCurveEaseOut;
    BOOL push = self.push;
    [UIView animateWithDuration:[self transitionDuration:ctx] delay:0 options:opt animations:^{
        if (push) {
            from.transform = CGAffineTransformMakeTranslation(-w * 0.3, 0);
            from.alpha = 0;
            to.transform = CGAffineTransformIdentity;
        } else {
            from.transform = CGAffineTransformMakeTranslation(w, 0);
            to.transform = CGAffineTransformIdentity;
            to.alpha = 1;
        }
    } completion:^(__unused BOOL f) {
        BOOL cancelled = [ctx transitionWasCancelled];
        from.transform = CGAffineTransformIdentity;
        from.alpha = 1;
        to.transform = CGAffineTransformIdentity;
        to.alpha = 1;
        if (cancelled) [to removeFromSuperview];
        [ctx completeTransition:!cancelled];
    }];
}
@end

// 悬浮面板本体。
@interface ReusePanelController : UIViewController <UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning, UINavigationControllerDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *reuseDim;
@property (nonatomic, strong) UIView *reuseShadow;
@property (nonatomic, strong) UIView *reuseCard;
@property (nonatomic, strong) UIVisualEffectView *reuseGlass;   // r6：iOS 26 液态玻璃本体，放在卡片外面（不被裁）
@property (nonatomic, strong) UINavigationController *reuseNav;
@property (nonatomic, strong) UIPercentDrivenInteractiveTransition *reuseInteractive;
@property (nonatomic, assign) BOOL reusePresenting;
@property (nonatomic, strong) UISelectionFeedbackGenerator *reuseBackTick;
@property (nonatomic, assign) BOOL reuseBackPastLine;
@end
static UIViewController *ReusePanelOwner(UIViewController *vc) {
    for (UIViewController *p = vc; p; p = p.parentViewController) {
        if ([p isKindOfClass:[ReusePanelController class]]) return p;
    }
    return nil;
}
@implementation ReusePanelController
- (instancetype)init {
    if ((self = [super init])) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.transitioningDelegate = self;
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.reuseDim = [[UIView alloc] initWithFrame:self.view.bounds];
    self.reuseDim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.reuseDim.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:0 alpha:0.18], [UIColor colorWithWhite:0 alpha:0.35]);
    [self.reuseDim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(reuseClose)]];
    [self.view addSubview:self.reuseDim];
    // 阴影单独一层（卡片要裁圆角，裁了就没阴影）。
    self.reuseShadow = [[UIView alloc] init];
    self.reuseShadow.userInteractionEnabled = NO;
    self.reuseShadow.layer.shadowColor = [UIColor blackColor].CGColor;
    self.reuseShadow.layer.shadowOpacity = 0.22;
    self.reuseShadow.layer.shadowRadius = 24;
    self.reuseShadow.layer.shadowOffset = CGSizeMake(0, 10);
    [self.view addSubview:self.reuseShadow];
    // 卡片：圆角裁切容器（液态玻璃自己不认 layer 圆角，必须外面裁）。
    self.reuseCard = [[UIView alloc] init];
    self.reuseCard.layer.cornerRadius = 30;
    self.reuseCard.layer.cornerCurve = kCACornerCurveContinuous;
    self.reuseCard.clipsToBounds = YES;
    self.reuseCard.layer.borderWidth = 0.8;
    self.reuseCard.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
    [self.view addSubview:self.reuseCard];
    UIVisualEffect *glass = ReuseLiquidGlassEffect();
    if (glass) {
        // r6：真液态玻璃。玻璃视图自己做圆角，不放进裁切容器、不加白边/白底/高光，边缘折射和高光才出得来。
        // 卡片只负责裁内容（表格滚动不出圆角），本身透明。
        self.reuseShadow.layer.shadowOpacity = 0.12;
        self.reuseCard.layer.borderWidth = 0;
        UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:glass];
        gv.userInteractionEnabled = NO;
        gv.layer.cornerRadius = 30;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        [self.view insertSubview:gv belowSubview:self.reuseCard];
        self.reuseGlass = gv;
    }
    UIVisualEffectView *bg = glass ? nil : [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
    if (bg) {
    bg.frame = self.reuseCard.bounds;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    bg.userInteractionEnabled = NO;
    // 淡淡一层底色 + 顶部高光，聊天背景花的时候字也看得清。
    UIView *tint = [[UIView alloc] initWithFrame:bg.bounds];
    tint.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tint.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:1 alpha:0.28], [UIColor colorWithWhite:0 alpha:0.22]);
    CAGradientLayer *sheen = [CAGradientLayer layer];
    sheen.colors = @[(__bridge id)[UIColor colorWithWhite:1 alpha:0.22].CGColor, (__bridge id)[UIColor colorWithWhite:1 alpha:0].CGColor];
    sheen.startPoint = CGPointMake(0.5, 0);
    sheen.endPoint = CGPointMake(0.5, 0.3);
    sheen.frame = CGRectMake(0, 0, 2000, 2000);
    [tint.layer addSublayer:sheen];
    [bg.contentView addSubview:tint];
    [self.reuseCard addSubview:bg];
    }

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[[ReusePanelRootController alloc] init]];
    [nav setNavigationBarHidden:YES animated:NO];
    nav.delegate = self;
    nav.view.backgroundColor = [UIColor clearColor];
    nav.interactivePopGestureRecognizer.enabled = NO;
    [self addChildViewController:nav];
    nav.view.frame = self.reuseCard.bounds;
    nav.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.reuseCard addSubview:nav.view];
    [nav didMoveToParentViewController:self];
    self.reuseNav = nav;
    // 面板上任意位置右滑返回。
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(reuseBackPan:)];
    pan.delegate = self;
    [nav.view addGestureRecognizer:pan];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    UIEdgeInsets sa = self.view.safeAreaInsets;
    CGFloat w = MIN(CGRectGetWidth(b) - 40, 340);
    CGFloat h = MIN(CGRectGetHeight(b) - sa.top - sa.bottom - 160, 560);
    h = MAX(h, 340);
    CGPoint c = CGPointMake(CGRectGetMidX(b), sa.top + (CGRectGetHeight(b) - sa.top - sa.bottom) / 2.0);
    self.reuseCard.bounds = CGRectMake(0, 0, w, h);
    self.reuseCard.center = c;
    self.reuseShadow.bounds = self.reuseCard.bounds;
    self.reuseShadow.center = c;
    self.reuseShadow.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.reuseShadow.bounds cornerRadius:30].CGPath;
    if (self.reuseGlass && CGAffineTransformIsIdentity(self.reuseCard.transform)) {
        self.reuseGlass.bounds = self.reuseCard.bounds;
        self.reuseGlass.center = c;
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev];
    if (self.reuseGlass) return;
    self.reuseCard.layer.borderColor = [UIColor colorWithWhite:1 alpha:self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.22 : 0.45].CGColor;
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    // 长按加号前键盘开着的，关面板后弹回来（面板盖在聊天页上，聊天页不会再走 viewDidAppear）。
    if (gReuseRestoreKeyboard) {
        gReuseRestoreKeyboard = NO;
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                UITextView *tv = ReuseFindChatInputTextView();
                if (tv) [tv becomeFirstResponder];
            } @catch (__unused NSException *e) {}
        });
    }
}
- (void)reuseClose { [self dismissViewControllerAnimated:YES completion:nil]; }

// 右滑返回
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    if (self.reuseNav.viewControllers.count < 2) return NO;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:g.view];
    return v.x > 0 && fabs(v.x) > fabs(v.y) * 1.2;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    for (UIView *v = touch.view; v && v != g.view; v = v.superview) {
        if ([v isKindOfClass:[UISlider class]] || [v isKindOfClass:[UISwitch class]]) return NO;
    }
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return [other.view isKindOfClass:[UITableView class]];
}
- (void)reuseBackPan:(UIPanGestureRecognizer *)pan {
    CGFloat w = MAX(pan.view.bounds.size.width, 1);
    CGFloat p = MIN(MAX([pan translationInView:pan.view].x / w, 0), 1);
    switch (pan.state) {
        case UIGestureRecognizerStateBegan: {
            // 0.0-4：右滑返回的振动——开始轻震，划过返回线再轻点一下，松手返回成功再震一下。
            UIImpactFeedbackGenerator *imp = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [imp impactOccurred];
            self.reuseBackTick = [UISelectionFeedbackGenerator new];
            [self.reuseBackTick prepare];
            self.reuseBackPastLine = NO;
            self.reuseInteractive = [[UIPercentDrivenInteractiveTransition alloc] init];
            [self.reuseNav popViewControllerAnimated:YES];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            [self.reuseInteractive updateInteractiveTransition:p];
            BOOL past = p > 0.35;
            if (past != self.reuseBackPastLine) {
                self.reuseBackPastLine = past;
                [self.reuseBackTick selectionChanged];
                [self.reuseBackTick prepare];
            }
            break;
        }
        case UIGestureRecognizerStateEnded: {
            CGFloat vx = [pan velocityInView:pan.view].x;
            if (p > 0.35 || vx > 600) {
                [self.reuseInteractive finishInteractiveTransition];
                UIImpactFeedbackGenerator *imp = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft];
                [imp impactOccurred];
            }
            else [self.reuseInteractive cancelInteractiveTransition];
            self.reuseInteractive = nil;
            break;
        }
        default:
            [self.reuseInteractive cancelInteractiveTransition];
            self.reuseInteractive = nil;
            break;
    }
}
- (id<UIViewControllerAnimatedTransitioning>)navigationController:(UINavigationController *)nc animationControllerForOperation:(UINavigationControllerOperation)op fromViewController:(UIViewController *)fromVC toViewController:(UIViewController *)toVC {
    if (op == UINavigationControllerOperationNone) return nil;
    ReusePanelNavAnimator *a = [ReusePanelNavAnimator new];
    a.push = (op == UINavigationControllerOperationPush);
    return a;
}
- (id<UIViewControllerInteractiveTransitioning>)navigationController:(UINavigationController *)nc interactionControllerForAnimationController:(id<UIViewControllerAnimatedTransitioning>)ac {
    return self.reuseInteractive;
}

// 面板弹出 / 收起
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForPresentedController:(UIViewController *)p presentingController:(UIViewController *)pc sourceController:(UIViewController *)s {
    self.reusePresenting = YES; return self;
}
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForDismissedController:(UIViewController *)d {
    self.reusePresenting = NO; return self;
}
- (NSTimeInterval)transitionDuration:(id<UIViewControllerContextTransitioning>)ctx { return self.reusePresenting ? 0.5 : 0.28; }
- (void)animateTransition:(id<UIViewControllerContextTransitioning>)ctx {
    UIView *container = [ctx containerView];
    NSMutableArray *parts = [NSMutableArray arrayWithObjects:self.reuseCard, self.reuseShadow, nil];
    if (self.reuseGlass) [parts addObject:self.reuseGlass];
    if (self.reusePresenting) {
        self.view.frame = container.bounds;
        [container addSubview:self.view];
        [self.view layoutIfNeeded];
        self.reuseDim.alpha = 0;
        for (UIView *v in parts) { v.alpha = 0; v.transform = CGAffineTransformMakeScale(0.88, 0.88); }
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.4 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self.reuseDim.alpha = 1;
            for (UIView *v in parts) { v.alpha = 1; v.transform = CGAffineTransformIdentity; }
        } completion:^(__unused BOOL f) { [ctx completeTransition:![ctx transitionWasCancelled]]; }];
    } else {
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            self.reuseDim.alpha = 0;
            for (UIView *v in parts) { v.alpha = 0; v.transform = CGAffineTransformMakeScale(0.9, 0.9); }
        } completion:^(__unused BOOL f) {
            [self.view removeFromSuperview];
            [ctx completeTransition:![ctx transitionWasCancelled]];
        }];
    }
}
@end
void ReusePushSettingsPage(UIViewController *fromVC) {
    // 0.0-3：两个入口（长按加号、设置里的神秘入口）都改成弹液态玻璃悬浮面板。
    if (!fromVC) return;
    UIViewController *top = fromVC.navigationController ?: fromVC;
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:[ReusePanelController class]]) return;
    static NSTimeInterval lastPush = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - lastPush < 1.0) return;
    lastPush = now;
    [top presentViewController:[[ReusePanelController alloc] init] animated:YES completion:nil];
}

// ---------- 设置页 v16：只有一行「消息复用」，点进去是二级页 ----------
// v15 的教训：工厂 normalCellForSel 传的 sel 点了没反应，接线不可靠。
// v16 改成：设置页只放一行「消息复用」（带箭头），点按由
// WCTableViewManager 的 tableView:didSelectRowAtIndexPath: hook 接住，
// 推二级页 ReuseSettingsViewController；复用开关和隐藏菜单按钮都收在二级页里，
// 隐藏用 UIAlertController 输入框（点二级页里「隐藏菜单按钮」那一行弹出来）。
// 做法：hook reloadTableData，%orig 建好表之后，追加一个「插件设置」分组，
// 每次先删掉已有的再重新加，保证状态每次都是最新的，不会重复加。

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
            // v45：入口改名「神秘入口」，右侧不再是「已开启/已关闭」，改成插件版本号。
            id cellMgr = [%c(WCTableViewNormalCellManager) normalCellForSel:@selector(onReuseSettingsEdit:) target:self title:@"神秘入口" rightValue:kReusePluginVersion accessoryType:1];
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

// 二级页入口：点「消息复用」那一行，推二级设置页。
// 注意：工厂的 sel 不一定会被调到（v15 的隐藏行点了没反应），
// 真正的点按由下面 WCTableViewManager 的 didSelectRow hook 接住，
// 这里留着是防重复触发的另一条路，去重在 ReusePushSettingsPage 里做。
- (void)onReuseSettingsEdit:(id)sender {
    @try { ReusePushSettingsPage(self); } @catch (__unused NSException *e) {}   // 0.0-8 A8
}
%end

// 在 view 树里找文字等于 text 的 UILabel（用来认出「消息复用」那一行）。

// ---------- 设置页点按：v15 的教训 ----------
// 工厂 normalCellForSel 传的 sel（onReuseSettingsEdit:）点了没反应，
// 说明这条路的接线不可靠。点按的真正入口是 WCTableViewManager 的
// tableView:didSelectRowAtIndexPath:，这里直接 hook 它：
// 认出标题是「消息复用」的那一行就推二级设置页，其他行原样放行。
// （sel 那条路如果也触发了，去重在 ReusePushSettingsPage 里做。）
%hook WCTableViewManager
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL isMine = NO;
    @try {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        isMine = cell && ReuseViewHasLabelText(cell, @"神秘入口");
    } @catch (__unused NSException *e) {}
    %orig;
    if (isMine) {
        @try {
            UIViewController *settingsVC = ReuseFindSettingsVC();
            ReusePushSettingsPage(settingsVC);
        } @catch (__unused NSException *e) {}
    }
}
%end
static BOOL ReuseViewHasLabelText(UIView *view, NSString *text) {
    if (!view) return NO;
    if ([view isKindOfClass:[UILabel class]] && [((UILabel *)view).text isEqualToString:text]) return YES;
    for (UIView *sub in view.subviews) {
        if (ReuseViewHasLabelText(sub, text)) return YES;
    }
    return NO;
}
// 0.0-7 r2：诊断用，所有开关当前状态（tag=值）
NSString *ReuseSwitchStatesString(void) {
    // 0.0-8 B8：从行表取全部开关（按 tag 从小到大，格式还是「tag=值」，比以前多了 51/52/53）
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *sec in ReuseSettingsSections()) for (NSDictionary *r in sec[@"rows"]) if ([r[@"k"] isEqualToString:@"sw"] && r[@"on"]) [rows addObject:r];
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *x, NSDictionary *y) { return [x[@"tag"] compare:y[@"tag"]]; }];
    NSMutableString *out = [NSMutableString string];
    for (NSDictionary *r in rows) {
        BOOL (^on)(void) = r[@"on"];
        [out appendFormat:@"%@%@=%d", out.length ? @" " : @"", r[@"tag"], on() ? 1 : 0];
    }
    return out;
}
