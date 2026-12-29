// WCGlow · Settings
// 设置页（WCGSettingsViewController、行表 WCGSettingsSections、设置单元格）、玻璃底工具、悬浮面板（WCGPanel*）、微信设置入口（NewSettingViewController / WCTableViewManager）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

// 本文件内部的前置声明（原来在 Tweak.xm 开头）
static BOOL WCGViewHasLabelText(UIView *view, NSString *text);
static NSArray<NSDictionary *> *WCGSettingsSections(void);
static UIViewController *WCGPanelOwner(UIViewController *vc);

// 二级设置页：复用开关 + 隐藏菜单按钮都收在这里。
// 第 1 行：消息复用开关（标准 UISwitch，直接写 NSUserDefaults）。
// 第 2 行：隐藏菜单按钮，点一下弹输入框（UIAlertController + UITextField），
// 输入要隐藏的按钮名字，多个用中文逗号，分隔，点保存写入。
// v45：取当前登录账号的自己——昵称、微信号、头像链接。
// 路径：MMContext.currentContext -> serviceCenter -> getService:CContactMgr
// -> getSelfContact；都包在 @try 里，拿不到就返回 nil，外面用默认值兜底。
id WCGSelfContact(void) {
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
static NSString *WCGSelfNickName(void) {
    @try {
        id contact = WCGSelfContact();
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
static void WCGSelfHeadInfo(NSString **usrNameOut, NSString **headImgUrlOut) {
    if (usrNameOut) *usrNameOut = nil;
    if (headImgUrlOut) *headImgUrlOut = nil;
    @try {
        // 用户名直接拿——MMContext 有现成的类方法，比走联系人链路稳。
        NSString *userName = nil;
        if ([%c(MMContext) respondsToSelector:@selector(currentUserName)]) userName = [%c(MMContext) currentUserName];
        id contact = WCGSelfContact();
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
static UIImage *WCGAvatarImageFromSettingPage(UIView *view) {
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
        UIImage *img = WCGAvatarImageFromSettingPage(sub);
        if (img) return img;
    }
    return nil;
}

// v52：同步取自己的头像 UIImage。先找「我」页已加载好的那张
// （从设置页进插件页时，导航栈里就有 NewSettingViewController）；
// 找不到（比如从聊天页「+」长按进来）就用 MMHeadImageMgr 按用户名同步取；
// 再没有返回 nil，调用方回退蓝徽标。
// 定义在 WCGSettingsViewController 之前，viewDidLoad 里直接用，不用前置声明。
static UIImage *WCGSelfAvatarImage(UIViewController *selfVC, NSString *usrName) {
    @try {
        Class settingCls = %c(NewSettingViewController);
        if (settingCls && selfVC.navigationController) {
            for (UIViewController *vc in selfVC.navigationController.viewControllers) {
                if (![vc isKindOfClass:settingCls]) continue;
                UIImage *img = WCGAvatarImageFromSettingPage(vc.view);
                if (img) return img;
            }
        }
    } @catch (__unused NSException *e) {}
    return WCGHeadImageForUser(usrName, NULL);   // 0.1-2i：抽成共用（聊天页「…」头像也走这条）
}
// MMHeadImageMgr getUsrHeadImgForLogin:（类方法，按用户名同步取头像；面板顶栏头像 `panel avatar ok` 就是这条路）
UIImage *WCGHeadImageForUser(NSString *usr, NSString **via) {
    if (via) *via = @"none";
    if (!usr.length) return nil;
    @try {
        Class mgrCls = %c(MMHeadImageMgr);
        if (mgrCls && [mgrCls respondsToSelector:@selector(getUsrHeadImgForLogin:)]) {
            id img = [mgrCls getUsrHeadImgForLogin:usr];
            if ([img isKindOfClass:[UIImage class]]) { if (via) *via = @"MMHeadImageMgr.getUsrHeadImgForLogin"; return (UIImage *)img; }
            if (via) *via = img ? [NSString stringWithFormat:@"MMHeadImageMgr(%@)", NSStringFromClass([img class])] : @"MMHeadImageMgr(nil)";
        } else if (via) *via = @"no MMHeadImageMgr";
    } @catch (__unused NSException *e) { if (via) *via = @"exc"; }
    return nil;
}

// 设置页统一主色（微信绿）：图标、滑杆、数值胶囊全用这一个，不再每组一个颜色。
UIColor *WCGAccentColor(void) {
    return [UIColor colorWithRed:0.027 green:0.757 blue:0.376 alpha:1.0];
}

// ---------- 设置页图标（照抖音 DYGlow 的样子） ----------
// 没有彩色方块底，就是一个线条 SF Symbol，统一主色，
// 居中画在 29pt 固定框里，每行文字起点对齐。按图标名+颜色缓存。
static UIImage *WCGSettingsTile(NSString *symbol, UIColor *color) {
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
// 0.1-2i 第 4 项：8 组的分类图标（悬浮面板首页、微信设置里 WCGlow 首页共用）
static NSString *WCGCategorySymbol(NSString *name) {
    static NSDictionary *m = nil;
    if (!m) m = @{
        @"外观与玻璃": @"drop.fill",
        @"聊天页": @"bubble.left.and.bubble.right.fill",
        @"首页与底栏": @"house.fill",
        @"搜索面板": @"magnifyingglass",
        @"群聊工具": @"person.3.fill",
        @"消息功能": @"text.bubble.fill",
        @"手势": @"hand.draw.fill",
        @"关于": @"info.circle",   // 0.1-2k：原「诊断与关于」
    };
    return m[name] ?: @"gearshape";
}
static char kWCGRowIPKey;
static char kWCGRowKeyKey;   // 0.0-8 B8：开关上记着它那一行的设置键

// 按 tag 找开关行的设置键（只给拿不到行时兜底）
static NSArray<NSDictionary *> *WCGAllSwitchRows(void);   // 0.0-9
static NSString *WCGSettingsKeyForTag(NSInteger tag) {
    for (NSDictionary *r in WCGAllSwitchRows()) if ([r[@"tag"] integerValue] == tag) return r[@"key"];   // 0.0-9：含不在列表里的开关
    return nil;
}
static char kWCGBubblePickerSideKey;

@interface WCGSettingsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UIColorPickerViewControllerDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) CAGradientLayer *wcgBgGradient;
@property (nonatomic, strong) UIView *wcgBgMilk;
@property (nonatomic, assign) BOOL wcgEmbedded;   // 0.0-3：嵌在悬浮面板里（不用自己的背景和顶部留白）
@property (nonatomic, copy) NSString *wcgFilter;            // 0.0-8：设置页搜索框里的字
@property (nonatomic, strong) NSArray *wcgFilteredSections; // 0.0-8：按搜索筛过的行表
@property (nonatomic, strong) UITextField *wcgSearchField;
@end

// v49：设置页背景改成输入法那种奶白磨砂质感。
// 输入法键盘的底色是糊了一层奶白的粉彩——浅蓝、淡紫、浅粉混在一起，
// 颜色很淡、很匀，像隔着毛玻璃看。做法：底下一层柔和粉彩渐变，
// 上面飘三团淡淡的光晕，再盖一层奶白（浅色 0.42、深色 0.18），
// 把颜色压淡、压匀，就是输入法那个味。单元格还是半透明，
// 底色从卡片里透出来。
static void WCGRefreshSettingsBackground(WCGSettingsViewController *vc) {
    if (!vc.wcgBgGradient) return;
    BOOL isDark = (vc.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *bg = isDark ? [UIColor colorWithRed:0.07 green:0.07 blue:0.08 alpha:1]
                         : [UIColor colorWithRed:0.95 green:0.95 blue:0.97 alpha:1];
    vc.wcgBgGradient.colors = @[(id)bg.CGColor, (id)bg.CGColor];
    // v50：光晕移除了，颜色也不用换了。
    // 奶白层：浅色盖得多一点（0.42），深色盖得少一点（0.18），
    // 颜色压淡、压匀，就是输入法键盘那个磨砂质感。
    if (vc.wcgBgMilk) vc.wcgBgMilk.alpha = 0;
}

// ---------- 0.0-2：设置页统一单元格 ----------
// 所有行（开关 / 选择 / 滑杆）都用这一个类，布局写死：图标 16pt 起、29pt 方块，
// 文字 59pt 起，上下居中，图标和文字每一行都对齐。滑杆行多一行滑杆，
// 和文字左对齐；数值是分组色的小胶囊。
static const CGFloat kWCGCellIconX = 16, kWCGCellIconS = 29, kWCGCellTextX = 59, kWCGCellTopH = 52;
@interface WCGSettingCell : UITableViewCell
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *detailLabel;   // 选择行右侧的当前值
@property (nonatomic, strong) UILabel *badgeLabel;    // 滑杆行右侧的数值胶囊
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, assign) CGFloat contentYOffset;   // 0.0-3：面板里行是小卡片，内容下移 3pt 居中
@property (nonatomic, strong) UIView *wcgTileBg;        // 0.1-2i 第 4 项：微信设置里 WCGlow 子页的方块图标底（和首页同款，WCGHomeTileStyle）
@property (nonatomic, strong) UIImageView *wcgTileIcon;
@end
static const CGFloat kWCGHomeTileS = 36, kWCGHomeTileR = 9, kWCGHomeTileGlyph = 17, kWCGHomeTextX = 64;   // 0.1-2i：首页 / 子页方块图标同一尺寸
static void WCGSettingCellUseHomeTile(WCGSettingCell *c, NSString *symbol);   // 0.1-2k 第 4 项：悬浮面板也用（定义在微信设置首页那段）
@implementation WCGSettingCell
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
        self.separatorInset = UIEdgeInsetsMake(0, kWCGCellTextX, 0, 0);
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    _iconView.frame = CGRectMake(kWCGCellIconX, (kWCGCellTopH - kWCGCellIconS) / 2.0, kWCGCellIconS, kWCGCellIconS);
    BOOL tile = _wcgTileBg && !_wcgTileBg.hidden;   // 0.1-2i：方块图标（36pt，文字从 64 起，和首页一样）
    CGFloat kWCGCellTextX = tile ? kWCGHomeTextX : 59;
    if (tile) {
        _wcgTileBg.frame = CGRectMake(kWCGCellIconX, (kWCGCellTopH - kWCGHomeTileS) / 2.0 + _contentYOffset, kWCGHomeTileS, kWCGHomeTileS);
        _wcgTileIcon.frame = _wcgTileBg.bounds;
    }
    CGFloat right = w - 16;
    if (!_badgeLabel.hidden) {
        CGSize bs = [_badgeLabel sizeThatFits:CGSizeMake(200, 22)];
        CGFloat bw = MAX(bs.width + 18, 44);
        _badgeLabel.frame = CGRectMake(right - bw, (kWCGCellTopH - 22) / 2.0, bw, 22);
        right = CGRectGetMinX(_badgeLabel.frame) - 8;
    }
    if (!_detailLabel.hidden && _detailLabel.text.length) {
        CGSize ds = [_detailLabel sizeThatFits:CGSizeMake(160, 22)];
        CGFloat dw = MIN(ds.width, 160);
        _detailLabel.frame = CGRectMake(w - 4 - dw, (kWCGCellTopH - 22) / 2.0, dw, 22);
        right = CGRectGetMinX(_detailLabel.frame) - 8;
    }
    _titleLabel.frame = CGRectMake(kWCGCellTextX, (kWCGCellTopH - 22) / 2.0, MAX(right - kWCGCellTextX, 40), 22);
    _slider.frame = CGRectMake(kWCGCellTextX - 2, kWCGCellTopH - 6, w - kWCGCellTextX - 16 + 4, 30);
    if (_contentYOffset != 0) {
        for (UIView *v in @[_iconView, _titleLabel, _detailLabel, _badgeLabel, _slider]) v.frame = CGRectOffset(v.frame, 0, _contentYOffset);
    }
    // 面板里的小卡片背景跟着行高变
    for (UIView *h in @[self.backgroundView ?: [UIView new], self.selectedBackgroundView ?: [UIView new]]) {
        UIView *card = h.subviews.firstObject;
        if (h.tag == kWCGTagPanelCellCard && card) card.frame = CGRectInset(h.bounds, 0, 3);
    }
}
@end

// 滑杆外观：4pt 圆头细轨道（左侧分组色、右侧浅灰），白色小圆钮带柔和阴影。按颜色缓存。
// 0.0-4：滑杆美化——轨道 5pt，已选那段是分组色的浅→深渐变；
// 圆钮改小（直径 16pt），白底 + 分组色细圈 + 柔和阴影，按住时变成 19pt 并带一圈分组色光晕。
// 圆钮图外面留透明边，点按范围不变小。按颜色缓存。
// 滑杆轨道用系统默认样子、主色；圆点自己画：纯白小圆、细灰边、柔和阴影，
// 比系统那个大白球精致一点，按下时微微放大。
static UIImage *WCGThumbImage(BOOL highlighted) {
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
void WCGStyleSlider(UISlider *slider, UIColor *color) {
    [slider setMinimumTrackImage:nil forState:UIControlStateNormal];
    [slider setMaximumTrackImage:nil forState:UIControlStateNormal];
    // r3：iOS 26 系统滑杆自带胶囊圆点，拖动时是真的液态玻璃，图片做不出来，直接用系统的；更早系统用胶囊图
    NSOperatingSystemVersion v26 = {26, 0, 0};
    if ([[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:v26]) {
        [slider setThumbImage:nil forState:UIControlStateNormal];
        [slider setThumbImage:nil forState:UIControlStateHighlighted];
    } else {
        [slider setThumbImage:WCGThumbImage(NO) forState:UIControlStateNormal];
        [slider setThumbImage:WCGThumbImage(YES) forState:UIControlStateHighlighted];
    }
    slider.minimumTrackTintColor = color;
    slider.tintColor = color;
}

#define WCG_LEAVE_COLOR_ROWS 1   // 退群提示颜色行：布局时给原生系统消息文字上色
// 0.1-0：退群提示颜色预设（存 #RRGGBB；「默认」= 删键 = 微信原样）
static NSArray<NSArray<NSString *> *> *WCGLeaveColorPresets(void) {
    return @[@[@"微信绿", @"#07C160"], @[@"蓝色", @"#1485EE"], @[@"红色", @"#FA5151"], @[@"橙色", @"#FA9D3B"], @[@"紫色", @"#6467F0"], @[@"灰色", @"#8E8E93"], @[@"黑色", @"#000000"], @[@"白色", @"#FFFFFF"]];
}
#if WCG_LEAVE_COLOR_ROWS
static NSString *WCGLeaveColorDetail(NSInteger part, BOOL dark) {
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey:WCGLeaveColorKey(part, dark)];
    if (!hex.length) return @"默认";
    for (NSArray *p in WCGLeaveColorPresets()) if ([p[1] caseInsensitiveCompare:hex] == NSOrderedSame) return p[0];
    return hex;
}
#endif
// 0.1-2d：气泡文字颜色（玻璃模式）
static NSArray<NSArray<NSString *> *> *WCGBubbleTextColorPresets(void) { return @[@[@"黑色", @"#000000"], @[@"白色", @"#FFFFFF"]]; }
static NSString *WCGBubbleTextColorDetail(BOOL dark) {
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey:dark ? kWCGKeyBubbleTextColorDark : kWCGKeyBubbleTextColorLight];
    if (!hex.length) return @"自动";
    for (NSArray *p in WCGBubbleTextColorPresets()) if ([p[1] caseInsensitiveCompare:hex] == NSOrderedSame) return p[0];
    return hex;
}
// 0.1-2o：消息时间设置行的说明文字
static NSArray<NSString *> *WCGMsgTimePosNames(void) { return @[@"消息旁边", @"头像上方", @"头像下方"]; }
static NSArray<NSString *> *WCGSysTimeModeNames(void) { return @[@"不改", @"隐藏", @"移除"]; }   // 0.1-2p
static NSArray<NSString *> *WCGQuoteArrowLabelPosNames(void) { return @[@"线中间", @"箭头内侧"]; }   // 0.1-2r
static NSArray<NSString *> *WCGQuoteArrowStyleNames(void) { return @[@"箭头", @"仅文字"]; }   // 0.1-2z
static NSArray<NSString *> *WCGQuoteMaxLinesNames(void) { return @[@"1 行", @"2 行"]; }   // 0.1-2u
static NSArray<NSString *> *WCGMsgTimeFormatPresets(void) { return @[@"HH:mm", @"HH:mm:ss", @"M月d日 HH:mm", @"yyyy-MM-dd HH:mm"]; }
static NSString *WCGMsgTimeColorDetail(void) {
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyMsgTimeColor];
    if (!hex.length) return @"自动";
    for (NSArray *p in WCGLeaveColorPresets()) if ([p[1] caseInsensitiveCompare:hex] == NSOrderedSame) return p[0];
    return hex;
}
static NSArray<NSDictionary *> *WCGSettingsSections(void) {
    static NSArray *secs = nil;
    if (secs) return secs;
    UIColor *accent = WCGAccentColor();
    UIColor *green = accent, *red = accent, *orange = accent, *blue = accent,
            *purple = accent, *teal = accent, *indigo = accent;
    NSString *(^pct)(CGFloat) = ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%d%%", (int)lround(v * 100)]; };
    NSString *(^num)(CGFloat) = ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%d", (int)lround(v)]; };
    NSString *(^sec)(CGFloat) = ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%.2f 秒", v]; };
    BOOL (^antiOn)(void) = ^BOOL { return WCGAntiRecallEnabled(); };
    BOOL (^clownOn)(void) = ^BOOL { return WCGClownEnabled(); };
    BOOL (^cursorOn)(void) = ^BOOL { return WCGSmoothCursorEnabled(); };
    BOOL (^bubbleOn)(void) = ^BOOL { return WCGRoundBubbleEnabled() || WCGBubbleGlassEnabled(); };   // 0.1-2b：气泡玻璃也用圆角 / 颜色
    void (^antiRefresh)(void) = ^{ WCGAntiRecallRefreshVisibleLabels(); };
    BOOL (^menuTintOn)(void) = ^BOOL { return WCGMenuBgTintEnabled() && !WCGMsgMenuGlassEnabled(); };   // 0.1-4b
    void (^bubbleRefresh)(void) = ^{ WCGBubbleRefreshVisible(); };
    // 0.1-2i 第 4 项：8 组（外观与玻璃 / 聊天页 / 首页与底栏 / 搜索面板 / 群聊工具 / 消息功能 / 手势 / 诊断与关于），按常用程度排；
    //   每一行的类型、设置键、开关 tag、取值 / 依赖 / 刷新原样搬过来，只换了位置、图标，少数挪了组后看不懂的标题加了前缀（菜单背景…、撤回标签…、光标…）。
    secs = @[
        @{@"h": @"外观与玻璃", @"f": @"聊天页液态玻璃总开关、新消息提示玻璃、头像圆角、长按菜单的圆角和背景。深浅两档分别对应浅色和深色模式。「消息菜单液态玻璃」开着时菜单只用玻璃，背景着色不生效。", @"rows": @[
            @{@"k": @"sw", @"t": @"聊天页液态玻璃", @"i": @"drop.fill", @"c": teal, @"tag": @62, @"key": kWCGKeyChatGlass, @"on": ^BOOL { return WCGChatGlassEnabled(); }},   // 0.1-0，默认关
            // 0.1-2e 第 3 项：tab 胶囊尺寸（只在 tag 64 开着时显示；改了马上重排）
            @{@"k": @"sw", @"t": @"新消息提示玻璃", @"i": @"chevron.up.circle", @"c": teal, @"tag": @55, @"key": kWCGKeyNewMsgPillGlass, @"on": ^BOOL { return WCGNewMsgPillGlassEnabled(); }},
            @{@"k": @"sw", @"t": @"圆角头像", @"i": @"person.crop.circle", @"c": teal, @"tag": @43, @"key": kWCGKeyRoundAvatar, @"on": ^BOOL { return WCGRoundAvatarEnabled(); }},
            // 0.1-2w：同一个「头像圆角」也用在首页、通讯录、我、群成员、资料页（MMHeadImageView），默认关
            @{@"k": @"sw", @"t": @"全局头像圆角", @"i": @"person.2.crop.square.stack", @"c": teal, @"tag": @77, @"key": kWCGKeyGlobalAvatarCorner, @"on": ^BOOL { return WCGGlobalAvatarEnabled(); }},
            @{@"k": @"sl", @"t": @"头像圆角", @"i": @"circle", @"c": teal, @"key": kWCGKeyAvatarCornerRadius, @"min": @0, @"max": @20,
              @"get": ^CGFloat { return WCGAvatarCornerRadius(); }, @"fmt": num,
              @"dep": ^BOOL { return WCGRoundAvatarEnabled() || WCGGlobalAvatarEnabled(); },
              @"after": ^{ if (WCGGlobalAvatarEnabled()) WCGGlobalAvatarRefresh(); }},
            @{@"k": @"sl", @"t": @"长按菜单圆角", @"i": @"rectangle.roundedtop", @"c": purple, @"key": kWCGKeyMenuCornerRadius, @"min": @0, @"max": @40,
              @"get": ^CGFloat { return WCGMenuCornerRadius(); }, @"fmt": num},
            // 0.1-4b：菜单背景着色自己的开关（没存过 = 开，保留以前一直生效的样子）；消息菜单液态玻璃（82）开着时只用玻璃，下面三行变灰
            @{@"k": @"sw", @"t": @"菜单背景着色", @"i": @"paintbrush", @"c": purple, @"tag": @83, @"key": kWCGKeyMenuBgTint, @"on": ^BOOL { return WCGMenuBgTintEnabled(); }},
            @{@"k": @"sl", @"t": @"菜单背景 · 浅色模式", @"i": @"sun.max", @"c": purple, @"key": kWCGKeyMenuBgLightAlpha, @"min": @0, @"max": @0.9,
              @"get": ^CGFloat { return WCGMenuBgLightAlpha(); }, @"fmt": pct, @"dep": menuTintOn},
            @{@"k": @"sl", @"t": @"菜单背景 · 深色模式", @"i": @"moon", @"c": purple, @"key": kWCGKeyMenuBgDarkAlpha, @"min": @0, @"max": @0.9,
              @"get": ^CGFloat { return WCGMenuBgDarkAlpha(); }, @"fmt": pct, @"dep": menuTintOn},
            @{@"k": @"nav", @"t": @"菜单背景颜色", @"i": @"paintpalette", @"c": purple, @"sel": @"wcgShowMenuBgColorPicker",
              @"detail": ^NSString * { return WCGMenuBgColorName(); }, @"dep": menuTintOn},
            // 0.1-4b：消息菜单 / 标题菜单 / 改名弹窗 / 加号菜单出现和收起用弹簧，默认关
            @{@"k": @"sw", @"t": @"菜单弹簧动画", @"i": @"wand.and.rays", @"c": purple, @"tag": @84, @"key": kWCGKeyMenuSpring, @"on": ^BOOL { return WCGMenuSpringEnabled(); }},
            // 0.1-4b：微信自己的深色提示（如「已复制」）和插件的提示换液态玻璃，默认关
            @{@"k": @"sw", @"t": @"提示液态玻璃", @"i": @"text.bubble", @"c": teal, @"tag": @85, @"key": kWCGKeyToastGlass, @"on": ^BOOL { return WCGToastGlassEnabled(); }},
        ]},
        @{@"h": @"聊天页", @"f": @"气泡、输入栏、模糊。圆角气泡去掉小尖角，只对文字消息生效；浅色模式文字是黑的，选浅一点的气泡颜色，深色模式反之。光标参数改完下次打字生效。", @"rows": @[
            // 0.1-2i 第 6 项：右上胶囊「…」换成这个聊天的头像（动作不变），默认关；聊天页液态玻璃开着才有浮层
            @{@"k": @"sw", @"t": @"「…」换成聊天头像", @"i": @"person.crop.circle.fill", @"c": teal, @"tag": @66, @"key": kWCGKeyChatAvatarMore, @"on": ^BOOL { return WCGChatAvatarMoreEnabled(); },
              @"dep": ^BOOL { return WCGChatGlassEnabled(); }},
            @{@"k": @"sw", @"t": @"顶部/底部渐变模糊", @"i": @"aqi.medium", @"c": teal, @"tag": @65, @"key": kWCGKeyEdgeBlur, @"on": ^BOOL { return WCGEdgeBlurEnabled(); },
              @"dep": ^BOOL { return WCGChatGlassEnabled(); }},   // 0.1-2e，默认关；聊天页液态玻璃开着才可用
            // 0.1-2b：文字 / 引用文字气泡换成液态玻璃（圆角 = 气泡圆角；我的气泡带一点「我的气泡」颜色，对方的不带色），默认关
            @{@"k": @"sw", @"t": @"气泡液态玻璃", @"i": @"bubble.left.fill", @"c": teal, @"tag": @63, @"key": kWCGKeyBubbleGlass, @"on": ^BOOL { return WCGBubbleGlassEnabled(); }},
            // 0.1-2o：合并转发「聊天记录」卡片换液态玻璃（灰底 + 小尖角藏掉，文字不动），默认关
            @{@"k": @"sw", @"t": @"聊天记录卡片玻璃", @"i": @"text.bubble", @"c": teal, @"tag": @68, @"key": kWCGKeyFwdGlass, @"on": ^BOOL { return WCGFwdGlassEnabled(); }},
            // 0.1-2o：音乐卡片（QQ音乐等）的封面色底换液态玻璃（封面、歌名、歌手、播放键、下面的来源行不动），默认关
            @{@"k": @"sw", @"t": @"音乐卡片玻璃", @"i": @"music.note", @"c": teal, @"tag": @69, @"key": kWCGKeyMusicGlass, @"on": ^BOOL { return WCGMusicGlassEnabled(); }},
            // 0.1-2w：公众号文章 / 链接卡片的白底换液态玻璃（标题、缩略图、来源行不动），默认关
            @{@"k": @"sw", @"t": @"文章卡片玻璃", @"i": @"doc.richtext", @"c": teal, @"tag": @76, @"key": kWCGKeyArticleGlass, @"on": ^BOOL { return WCGArticleGlassEnabled(); }},
            @{@"k": @"sw", @"t": @"圆角气泡", @"i": @"bubble.left", @"c": teal, @"tag": @30, @"key": kWCGKeyRoundBubbleEnabled, @"on": ^BOOL { return WCGRoundBubbleEnabled(); }},
            @{@"k": @"sl", @"t": @"气泡圆角", @"i": @"app", @"c": teal, @"key": kWCGKeyBubbleCornerRadius, @"min": @0, @"max": @20,
              @"get": ^CGFloat { return WCGBubbleCornerRadius(); }, @"fmt": num, @"dep": bubbleOn, @"after": bubbleRefresh},
            // 0.1-2d：「我的气泡玻璃浓度」滑杆删掉；气泡文字颜色（玻璃模式，我的和对方的都管；自动 = 我的按亮度黑 / 白、对方微信原色）
            @{@"k": @"nav", @"t": @"气泡文字颜色（浅色模式）", @"i": @"textformat", @"c": teal, @"sel": @"wcgShowBubbleTextColorLight",
              @"detail": ^NSString * { return WCGBubbleTextColorDetail(NO); }},   // 0.1-2f：不再依赖气泡玻璃
            @{@"k": @"nav", @"t": @"气泡文字颜色（深色模式）", @"i": @"textformat", @"c": teal, @"sel": @"wcgShowBubbleTextColorDark",
              @"detail": ^NSString * { return WCGBubbleTextColorDetail(YES); }},   // 0.1-2f：不再依赖气泡玻璃
            @{@"k": @"nav", @"t": @"我的气泡 · 浅色", @"i": @"sun.max", @"c": teal, @"sel": @"wcgShowSelfLightBubbleColorPicker",
              @"detail": ^NSString * { return WCGBubbleColorName(YES, NO); }, @"dep": bubbleOn},
            @{@"k": @"nav", @"t": @"我的气泡 · 深色", @"i": @"moon", @"c": teal, @"sel": @"wcgShowSelfDarkBubbleColorPicker",
              @"detail": ^NSString * { return WCGBubbleColorName(YES, YES); }, @"dep": bubbleOn},
            @{@"k": @"nav", @"t": @"对方气泡 · 浅色", @"i": @"sun.max.fill", @"c": teal, @"sel": @"wcgShowOtherLightBubbleColorPicker",
              @"detail": ^NSString * { return WCGBubbleColorName(NO, NO); }, @"dep": bubbleOn},
            @{@"k": @"nav", @"t": @"对方气泡 · 深色", @"i": @"moon.fill", @"c": teal, @"sel": @"wcgShowOtherDarkBubbleColorPicker",
              @"detail": ^NSString * { return WCGBubbleColorName(NO, YES); }, @"dep": bubbleOn},
            @{@"k": @"sw", @"t": @"引用圆角", @"i": @"text.quote", @"c": teal, @"tag": @50, @"key": kWCGKeyQuoteRound, @"on": ^BOOL { return WCGQuoteRoundEnabled(); }},
            // 0.1-2o：引用块灰底换液态玻璃（文字不动，点引用跳转不变），默认关
            @{@"k": @"sw", @"t": @"引用液态玻璃", @"i": @"quote.bubble", @"c": teal, @"tag": @70, @"key": kWCGKeyQuoteGlass, @"on": ^BOOL { return WCGQuoteGlassEnabled(); }},
            // 0.1-2o：从回复气泡侧边往下拐进引用块的细 L 形箭头 + 小字「回复」（颜色跟引用文字，不挡点按），默认关
            @{@"k": @"sw", @"t": @"引用「回复」箭头", @"i": @"arrow.turn.down.right", @"c": teal, @"tag": @71, @"key": kWCGKeyQuoteArrow, @"on": ^BOOL { return WCGQuoteArrowEnabled(); }},
            // 0.1-2r：「回复」放横线中间（─ 回复 →）或箭头「[」里面（竖线内侧、横线上方）
            @{@"k": @"nav", @"t": @"回复位置", @"i": @"text.alignleft", @"c": teal, @"sel": @"wcgShowQuoteArrowLabelPosPicker",
              @"detail": ^NSString * { return WCGQuoteArrowLabelPosNames()[(NSUInteger)WCGQuoteArrowLabelPos()]; }, @"dep": ^BOOL { return WCGQuoteArrowEnabled(); }},
            @{@"k": @"nav", @"t": @"箭头样式", @"i": @"arrow.turn.down.right", @"c": teal, @"sel": @"wcgShowQuoteArrowStylePicker",
              @"detail": ^NSString * { return WCGQuoteArrowStyleNames()[(NSUInteger)WCGQuoteArrowStyle()]; }, @"dep": ^BOOL { return WCGQuoteArrowEnabled(); }},   // 0.1-2z
            // 0.1-2u：统一引用样式（每个引用块都换成我们自己的字、高度统一成微信一行引用块高），默认关；字号 / 行数也管箭头收窄时的字
            @{@"k": @"sw", @"t": @"统一引用样式", @"i": @"equal.square", @"c": teal, @"tag": @75, @"key": kWCGKeyQuoteUniform, @"on": ^BOOL { return WCGQuoteUniformEnabled(); }},
            @{@"k": @"sl", @"t": @"引用字号", @"i": @"textformat.size", @"c": teal, @"key": kWCGKeyQuoteFontSize, @"min": @10, @"max": @14, @"int": @YES,
              @"get": ^CGFloat { return WCGQuoteFontSize(); }, @"fmt": num, @"dep": ^BOOL { return WCGQuoteUniformEnabled() || WCGQuoteArrowEnabled(); },
              @"after": ^{ WCGMsgCellsRelayoutVisible(); }},
            @{@"k": @"nav", @"t": @"引用最多行数", @"i": @"text.justify.left", @"c": teal, @"sel": @"wcgShowQuoteMaxLinesPicker",
              @"detail": ^NSString * { return WCGQuoteMaxLinesNames()[(NSUInteger)(WCGQuoteMaxLines() - 1)]; }, @"dep": ^BOOL { return WCGQuoteUniformEnabled() || WCGQuoteArrowEnabled(); }},
            // 0.1-2o：每条消息显示发送时间（位置 / 格式 / 颜色 / 字号），默认关；微信居中的时间条不动
            @{@"k": @"sw", @"t": @"消息显示时间", @"i": @"clock", @"c": teal, @"tag": @72, @"key": kWCGKeyMsgTime, @"on": ^BOOL { return WCGMsgTimeEnabled(); }},
            @{@"k": @"nav", @"t": @"消息时间位置", @"i": @"arrow.left.and.right", @"c": teal, @"sel": @"wcgShowMsgTimePosPicker",
              @"detail": ^NSString * { return WCGMsgTimePosNames()[(NSUInteger)WCGMsgTimePos()]; }, @"dep": ^BOOL { return WCGMsgTimeEnabled(); }},
            @{@"k": @"nav", @"t": @"消息时间格式", @"i": @"textformat.123", @"c": teal, @"sel": @"wcgShowMsgTimeFormatPicker",
              @"detail": ^NSString * { return WCGMsgTimeFormat(); }, @"dep": ^BOOL { return WCGMsgTimeEnabled(); }},
            @{@"k": @"nav", @"t": @"消息时间颜色", @"i": @"paintpalette", @"c": teal, @"sel": @"wcgShowMsgTimeColorPicker",
              @"detail": ^NSString * { return WCGMsgTimeColorDetail(); }, @"dep": ^BOOL { return WCGMsgTimeEnabled(); }},
            @{@"k": @"sl", @"t": @"消息时间字号", @"i": @"textformat.size", @"c": teal, @"key": kWCGKeyMsgTimeFontSize, @"min": @1, @"max": @15, @"int": @YES,
              @"get": ^CGFloat { return WCGMsgTimeFontSize(); }, @"fmt": num, @"dep": ^BOOL { return WCGMsgTimeEnabled(); },
              @"after": ^{ WCGMsgCellsRelayoutVisible(); }},   // 0.1-2w：1–15（以前 9–16）
            // 0.1-2w：消息时间竖直偏移 −10…+10pt（向下为正），默认 0
            @{@"k": @"sl", @"t": @"消息时间上下偏移", @"i": @"arrow.up.and.down", @"c": teal, @"key": kWCGKeyMsgTimeYOffset, @"min": @-10, @"max": @10, @"int": @YES,
              @"get": ^CGFloat { return WCGMsgTimeYOffset(); }, @"fmt": ^NSString *(CGFloat v) { long n = lround(v); return n > 0 ? [NSString stringWithFormat:@"+%ld", n] : [NSString stringWithFormat:@"%ld", n]; },
              @"dep": ^BOOL { return WCGMsgTimeEnabled(); }, @"after": ^{ WCGMsgCellsRelayoutVisible(); }},
            // 0.1-2p：微信居中的时间条 不改 / 隐藏 / 移除（移除目前同隐藏，见 CODE_MAP 0.1-2p）
            @{@"k": @"nav", @"t": @"系统时间", @"i": @"clock.badge.xmark", @"c": teal, @"sel": @"wcgShowSysTimeModePicker",
              @"detail": ^NSString * { return WCGSysTimeModeNames()[(NSUInteger)WCGSysTimeMode()]; }},
            @{@"k": @"sl", @"t": @"表情包圆角", @"i": @"face.smiling", @"c": teal, @"key": kWCGKeyEmoticonCornerRadius, @"min": @0, @"max": @30,
              @"get": ^CGFloat { return WCGEmoticonCornerRadius(); }, @"fmt": num},
            // 0.0-9：图片 / 视频消息缩略图圆角，0 = 不动（全屏查看器不受影响）
            @{@"k": @"sl", @"t": @"图片视频圆角", @"i": @"photo", @"c": teal, @"key": kWCGKeyMediaCornerRadius, @"min": @0, @"max": @30,
              @"get": ^CGFloat { return WCGMediaCornerRadius(); }, @"fmt": ^NSString *(CGFloat v) { return lround(v) == 0 ? @"不动" : [NSString stringWithFormat:@"%d", (int)lround(v)]; },
              @"after": ^{ WCGMediaCornerRefreshVisible(); }},
            @{@"k": @"sl", @"t": @"输入框圆角", @"i": @"rectangle.roundedbottom", @"c": green, @"key": kWCGKeyInputBoxCornerRadius, @"min": @0, @"max": @30,
              @"get": ^CGFloat { return WCGInputBoxCornerRadius(); }, @"fmt": num},
            @{@"k": @"sw", @"t": @"光标平滑滑动", @"i": @"character.cursor.ibeam", @"c": blue, @"tag": @5, @"key": kWCGKeySmoothCursorEnabled, @"on": ^BOOL { return WCGSmoothCursorEnabled(); }},
            @{@"k": @"sl", @"t": @"光标轮询间隔", @"i": @"timer", @"c": blue, @"key": kWCGKeyCursorPollInterval, @"min": @0.02, @"max": @0.2,
              @"get": ^CGFloat { return WCGCursorPollInterval(); }, @"fmt": sec, @"dep": cursorOn},
            @{@"k": @"sl", @"t": @"光标滑动时长", @"i": @"move.3d", @"c": blue, @"key": kWCGKeyCursorAnimDuration, @"min": @0.05, @"max": @0.5,
              @"get": ^CGFloat { return WCGCursorAnimDuration(); }, @"fmt": sec, @"dep": cursorOn},
            @{@"k": @"sl", @"t": @"光标宽度", @"i": @"rectangle.portrait", @"c": blue, @"key": kWCGKeyCursorWidth, @"min": @1, @"max": @4,
              @"get": ^CGFloat { return WCGCursorWidth(); }, @"fmt": ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%.1f", v]; }, @"dep": cursorOn},
            @{@"k": @"sl", @"t": @"光标闪烁间隔", @"i": @"lightbulb", @"c": blue, @"key": kWCGKeyCursorBlinkInterval, @"min": @0.3, @"max": @1.0,
              @"get": ^CGFloat { return WCGCursorBlinkInterval(); }, @"fmt": sec, @"dep": cursorOn},
        ]},
        @{@"h": @"首页与底栏", @"f": @"置顶数量达到这个数就折叠，微信原版是 7 个。移除分割线关掉后，已隐藏的线重启微信恢复。", @"rows": @[
            @{@"k": @"sl", @"t": @"置顶折叠", @"i": @"pin.fill", @"c": indigo, @"key": kWCGKeyFoldTopCount, @"min": @1, @"max": @20, @"int": @YES,
              @"get": ^CGFloat { return (CGFloat)WCGFoldTopCount(); }, @"fmt": ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%d 个", (int)lround(v)]; },
              @"after": ^{
                  @try {
                      id context = [%c(MMContext) currentContext];
                      id center = context ? [context serviceCenter] : nil;
                      id mgr = center ? [center getService:%c(MainSessionMgr)] : nil;
                      if (mgr && [mgr respondsToSelector:@selector(updateMainSessionList)]) [mgr updateMainSessionList];
                  } @catch (__unused NSException *e) {}
              }},
            @{@"k": @"sw", @"t": @"移除分割线", @"i": @"minus", @"c": teal, @"tag": @49, @"key": kWCGKeyNoSeparator, @"on": ^BOOL { return WCGNoSeparatorEnabled(); }},
        ]},
        @{@"h": @"搜索面板", @"f": @"聊天页右上角的搜索按钮和查找聊天面板；面板圆角、动画也能在面板左上角的设置小窗里调。长按表情按钮直接搜表情。", @"rows": @[
            @{@"k": @"sw", @"t": @"聊天页搜索按钮", @"i": @"magnifyingglass", @"c": teal, @"tag": @45, @"key": kWCGKeyChatSearchButton, @"on": ^BOOL { return WCGChatSearchButtonEnabled(); }},
            @{@"k": @"sw", @"t": @"查找聊天面板", @"i": @"rectangle.bottomhalf.inset.filled", @"c": teal, @"tag": @51, @"key": kWCGKeySearchPanel, @"on": ^BOOL { return WCGSearchPanelEnabled(); },
              @"dep": ^BOOL { return WCGChatSearchButtonEnabled(); }},
            @{@"k": @"sw", @"t": @"定位时聊天放进面板（试验）", @"i": @"bubble.left.and.bubble.right", @"c": teal, @"tag": @52, @"key": kWCGKeySearchLocateEmbed, @"on": ^BOOL { return WCGSearchLocateEmbed(); },
              @"dep": ^BOOL { return WCGChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeySearchPanel]; }},
            // r17：查找聊天面板的三项（右滑返回默认关；圆角、动画也能在面板左上角的设置小窗里调）
            @{@"k": @"sw", @"t": @"面板右滑返回", @"i": @"hand.point.right", @"c": teal, @"tag": @53, @"key": kWCGKeySearchPanelSwipeBack, @"on": ^BOOL { return WCGSearchPanelSwipeBackEnabled(); },
              @"dep": ^BOOL { return WCGChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeySearchPanel]; }},
            @{@"k": @"nav", @"t": @"面板圆角", @"i": @"rectangle.roundedbottom", @"c": teal, @"sel": @"wcgShowSearchRadiusPicker",
              @"detail": ^NSString * { float r = [[NSUserDefaults standardUserDefaults] floatForKey:kWCGKeySearchPanelRadius]; return r > 0 ? [NSString stringWithFormat:@"%d", (int)lroundf(r)] : @"自动"; },
              @"dep": ^BOOL { return WCGChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeySearchPanel]; }},
            @{@"k": @"nav", @"t": @"面板打开/关闭动画", @"i": @"sparkles", @"c": teal, @"sel": @"wcgShowSearchAnimPicker",
              @"detail": ^NSString * { return [[NSUserDefaults standardUserDefaults] integerForKey:kWCGKeySearchPanelAnim] == 1 ? @"弹簧" : @"浮现"; },
              @"dep": ^BOOL { return WCGChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeySearchPanel]; }},
            // r26：笔记页在面板里用原生视图显示（默认关）；聊天页「N条新消息」等胶囊换液态玻璃（默认关）
            @{@"k": @"sw", @"t": @"笔记原生显示", @"i": @"note.text", @"c": teal, @"tag": @54, @"key": kWCGKeySearchNoteNative, @"on": ^BOOL { return WCGNoteNativeEnabled(); },
              @"dep": ^BOOL { return WCGChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeySearchPanel]; }},
            @{@"k": @"sw", @"t": @"长按表情按钮搜表情", @"i": @"face.smiling.inverse", @"c": teal, @"tag": @58, @"key": kWCGKeyEmojiLongPressSearch, @"on": ^BOOL { return WCGEmojiLongPressSearchEnabled(); }},   // 0.0-9，默认关
            @{@"k": @"sw", @"t": @"隐藏AI找表情", @"i": @"face.dashed", @"c": teal, @"tag": @60, @"key": kWCGKeyHideAIEmoji, @"on": ^BOOL { return WCGHideAIEmojiEnabled(); }},   // 0.1-0，默认关：表情搜索页底部「AI找表情」那条
        ]},
        @{@"h": @"群聊工具", @"f": @"退群监控：有人退出群聊时在聊天里插一条本地提示（不会发到群里）。", @"rows": @[
            // 0.1-1：退群监控的行都收进二级页「退群监控」（键 / tag 不变；行定义在 WCGLeaveSections）
            @{@"k": @"nav", @"t": @"退群监控", @"i": @"person.badge.minus", @"c": red, @"sel": @"wcgOpenLeavePage",
              @"detail": ^NSString * { return WCGLeaveMonitorEnabled() ? @"已开" : @"已关"; }},
            @{@"k": @"sw", @"t": @"隐藏备注下原群名", @"i": @"person.2", @"c": teal, @"tag": @42, @"key": kWCGKeyHideGroupOrigName, @"on": ^BOOL { return WCGHideGroupOrigNameEnabled(); }},
        ]},
        @{@"h": @"消息功能", @"f": @"对方撤回的消息照常保留，气泡旁标出「已撤回」；点引用可跳到原消息。往上翻超过一屏，输入栏右上方出现「回到最新消息」按钮。", @"rows": @[
            // 0.1-2u：聊天页右下（输入栏上面、和加号右边对齐）圆形玻璃按钮，往上翻超过一屏出现，点了回到最新消息，默认关
            @{@"k": @"sw", @"t": @"回到最新消息按钮", @"i": @"chevron.down.circle", @"c": red, @"tag": @74, @"key": kWCGKeyJumpLatest, @"on": ^BOOL { return WCGJumpLatestEnabled(); }},
            // 0.1-2w：群聊右下「@昵称 艾特你」玻璃胶囊，点了跳到最新一条没看的 @我（再点下一条更早的），跳过后「回到原位」，默认关
            @{@"k": @"sw", @"t": @"@我提示", @"i": @"at.circle", @"c": red, @"tag": @78, @"key": kWCGKeyAtMe, @"on": ^BOOL { return WCGAtMeEnabled(); }},
            // 0.1-2x：长按聊天页标题胶囊弹玻璃菜单（修改备注 / 修改我的群昵称 / 置顶聊天；这版点了只提示「下个版本接入」），默认关
            @{@"k": @"sw", @"t": @"长按标题菜单", @"i": @"list.bullet.rectangle", @"c": red, @"tag": @79, @"key": kWCGKeyTitleMenu, @"on": ^BOOL { return WCGTitleMenuEnabled(); }},
            // 0.1-4i：长按标题胶囊用系统菜单（iOS 26 从胶囊 morph；项 / 动作同上）；依赖 79，默认关
            @{@"k": @"sw", @"t": @"标题系统菜单", @"i": @"contextualmenu.and.cursorarrow", @"c": red, @"tag": @87, @"key": kWCGKeyTitleSysMenu, @"on": ^BOOL { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyTitleSysMenu]; },
              @"dep": ^BOOL { return WCGTitleMenuEnabled(); }},
            // 0.1-3c：微信顶部「⌃ N条新消息」按钮（跳到第一条未读）挪到聊天区里：上下位置 = 导航栏下边 → 输入栏上边的百分比（按钮中心），右边距 pt；宽按全部文字，默认关
            @{@"k": @"sw", @"t": @"顶部新消息按钮位置", @"i": @"arrow.up.and.down", @"c": red, @"tag": @80, @"key": kWCGKeyTopPill, @"on": ^BOOL { return WCGTopPillEnabled(); }},
            @{@"k": @"sl", @"t": @"上下位置", @"i": @"arrow.up.and.down.circle", @"c": red, @"key": kWCGKeyTopPillPos, @"min": @0, @"max": @1,
              @"get": ^CGFloat { return WCGTopPillPos(); }, @"fmt": pct, @"dep": ^BOOL { return WCGTopPillEnabled(); }, @"after": ^{ WCGTopPillRefresh(); }},
            @{@"k": @"sl", @"t": @"右边距", @"i": @"arrow.right.to.line", @"c": red, @"key": kWCGKeyTopPillRight, @"min": @0, @"max": @40,
              @"get": ^CGFloat { return WCGTopPillRight(); }, @"fmt": num, @"dep": ^BOOL { return WCGTopPillEnabled(); }, @"after": ^{ WCGTopPillRefresh(); }},
            @{@"k": @"sw", @"t": @"防撤回", @"i": @"arrow.uturn.backward", @"c": red, @"tag": @19, @"key": kWCGKeyAntiRecallEnabled, @"on": ^BOOL { return WCGAntiRecallEnabled(); }},
            @{@"k": @"sl", @"t": @"撤回标签字号", @"i": @"textformat.size", @"c": red, @"key": kWCGKeyAntiRecallLabelFontSize, @"min": @10, @"max": @24,
              @"get": ^CGFloat { return WCGAntiRecallLabelFontSize(); }, @"fmt": num, @"dep": antiOn, @"after": antiRefresh},
            @{@"k": @"nav", @"t": @"撤回标签颜色", @"i": @"paintpalette", @"c": red, @"sel": @"wcgShowAntiRecallColorPicker",
              @"detail": ^NSString * { return WCGAntiRecallLabelColorName(); }, @"dep": antiOn},
            @{@"k": @"sl", @"t": @"撤回标签粗细", @"i": @"bold", @"c": red, @"key": kWCGKeyAntiRecallLabelWeight, @"min": @0, @"max": @1,
              @"get": ^CGFloat { id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyAntiRecallLabelWeight]; return v ? [v floatValue] : 0.392f; },
              @"fmt": pct, @"dep": antiOn, @"after": antiRefresh},
            @{@"k": @"sw", @"t": @"快速定位引用", @"i": @"arrow.uturn.up", @"c": teal, @"tag": @44, @"key": kWCGKeyQuoteLocate, @"on": ^BOOL { return WCGQuoteLocateEnabled(); }},
            @{@"k": @"sw", @"t": @"多选拖动排序", @"i": @"line.3.horizontal", @"c": teal, @"tag": @40, @"key": kWCGKeyMsgSortEnabled, @"on": ^BOOL { return WCGMsgSortEnabled(); }},
            @{@"k": @"nav", @"t": @"隐藏长按菜单按钮", @"i": @"eye.slash", @"c": purple, @"sel": @"wcgShowHiddenMenuEditor",
              @"detail": ^NSString * { return WCGHiddenMenuSummary(); }},
            // 0.1-4：长按消息菜单换液态玻璃底（iOS 26 以下毛玻璃），图标 / 字 / 分隔线跟浅深色走，默认关
            @{@"k": @"sw", @"t": @"消息菜单液态玻璃", @"i": @"square.on.square", @"c": purple, @"tag": @82, @"key": kWCGKeyMsgMenuGlass, @"on": ^BOOL { return WCGMsgMenuGlassEnabled(); }},
            @{@"k": @"sw", @"t": @"隐藏转发截图", @"i": @"camera.viewfinder", @"c": teal, @"tag": @41, @"key": kWCGKeyHideScreenshotForward, @"on": ^BOOL { return WCGHideScreenshotForwardEnabled(); }},
            @{@"k": @"sw", @"t": @"移除截图AI处理", @"i": @"wand.and.stars", @"c": teal, @"tag": @61, @"key": kWCGKeyNoScreenshotAI, @"on": ^BOOL { return WCGNoScreenshotAIEnabled(); }},   // 0.1-0，默认关
            @{@"k": @"sw", @"t": @"消息复用", @"i": @"arrow.up.arrow.down", @"c": green, @"tag": @0, @"key": kWCGKeyEnabled, @"on": ^BOOL { return WCGSwitchEnabled(); }},
            @{@"k": @"sw", @"t": @"小丑改消息", @"i": @"theatermasks", @"c": orange, @"tag": @3, @"key": kWCGKeyClownEnabled, @"on": ^BOOL { return WCGClownEnabled(); }},
            @{@"k": @"sl", @"t": @"小丑弹窗透明度", @"i": @"circle.lefthalf.filled", @"c": orange, @"key": kWCGKeyClownPopupOpacity, @"min": @0.2, @"max": @1.0,
              @"get": ^CGFloat { return WCGClownPopupOpacity(); }, @"fmt": pct, @"dep": clownOn},
        ]},
        @{@"h": @"手势", @"f": @"左右滑消息执行的动作在这里选。左滑加号一键清空，加号下滑在光标处换行；输入框里右滑粘贴、左滑清空；右边缘左滑返回上一级；双指长按任意处打开本设置面板。", @"rows": @[
            @{@"k": @"nav", @"t": @"右滑消息", @"i": @"arrow.right", @"c": teal, @"sel": @"wcgShowSwipeRightPicker",
              @"detail": ^NSString * { return WCGSwipeActionName(NO); }},
            @{@"k": @"nav", @"t": @"左滑消息", @"i": @"arrow.left", @"c": teal, @"sel": @"wcgShowSwipeLeftPicker",
              @"detail": ^NSString * { return WCGSwipeActionName(YES); }},
            @{@"k": @"sw", @"t": @"长按加号进设置", @"i": @"plus.circle", @"c": green, @"tag": @1, @"key": kWCGKeyPlusLongPressEnabled, @"on": ^BOOL { return WCGPlusLongPressEnabled(); }},
            // 0.1-4：单击加号不展开微信底部功能面板，加号上方向上弹出液态玻璃菜单（项 = 微信面板里的照片 / 拍摄 / 位置 / 红包…，运行时读，点了触发微信自己的那一项），默认关
            @{@"k": @"sw", @"t": @"加号向上弹出菜单", @"i": @"rectangle.grid.2x2", @"c": green, @"tag": @81, @"key": kWCGKeyPlusMenu, @"on": ^BOOL { return WCGPlusMenuEnabled(); }},
            // 0.1-4b：加号菜单里显示哪些、什么顺序（第一次在聊天里点加号读到微信面板后才有）
            @{@"k": @"nav", @"t": @"加号菜单项目", @"i": @"list.number", @"c": green, @"sel": @"wcgOpenPlusMenuItems",
              @"detail": ^NSString * { NSUInteger n = WCGPlusMenuSavedOrder().count, h = WCGPlusMenuHiddenSet().count; return n ? (h ? [NSString stringWithFormat:@"%lu 项 · 隐藏 %lu", (unsigned long)n, (unsigned long)h] : [NSString stringWithFormat:@"%lu 项", (unsigned long)n]) : @"未读取"; }},
            // 0.1-4e：截图后点 ⊕，把微信的最近截图建议放到菜单左上方（玻璃气泡 + 原图），长按图片发送；依赖 81，默认关
            @{@"k": @"sw", @"t": @"长按截图发送", @"i": @"photo.badge.arrow.down", @"c": green, @"tag": @86, @"key": kWCGKeyShotSend, @"on": ^BOOL { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyShotSend]; },
              @"dep": ^BOOL { return WCGPlusMenuEnabled(); }},
            // 0.1-4i：点 ⊕ 弹系统菜单（项 / 动作同加号菜单；截图气泡不显示）；依赖 81，默认关
            @{@"k": @"sw", @"t": @"⊕系统菜单", @"i": @"plus.circle.fill", @"c": green, @"tag": @88, @"key": kWCGKeyPlusSysMenu, @"on": ^BOOL { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyPlusSysMenu]; },
              @"dep": ^BOOL { return WCGPlusMenuEnabled(); }},
            @{@"k": @"sw", @"t": @"双指长按打开设置", @"i": @"hand.point.up.left.and.text", @"c": green, @"tag": @67, @"key": kWCGKeyTwoFingerPanel, @"on": ^BOOL { return WCGTwoFingerPanelEnabled(); }},   // 0.1-2k 第 6 项，默认关
            @{@"k": @"sw", @"t": @"左滑加号清空输入框", @"i": @"delete.left", @"c": green, @"tag": @2, @"key": kWCGKeyPlusSwipeClearEnabled, @"on": ^BOOL { return WCGPlusSwipeClearEnabled(); }},
            @{@"k": @"sw", @"t": @"加号下滑换行", @"i": @"arrow.turn.down.left", @"c": green, @"tag": @73, @"key": kWCGKeyEmojiSwipeNewline, @"on": ^BOOL { return WCGEmojiSwipeNewlineEnabled(); }},   // 0.1-2s 表情按钮下滑换行 → 0.1-2t 挪到加号、挪进「手势」（键 / tag 不变，已开的照旧开），默认关：在加号上往下滑 = 输入框光标处插一个换行（不发送）
            @{@"k": @"sw", @"t": @"输入框右滑粘贴/左滑清空", @"i": @"hand.draw", @"c": teal, @"tag": @47, @"key": kWCGKeyInputSwipe, @"on": ^BOOL { return WCGInputSwipeEnabled(); }},
            @{@"k": @"sw", @"t": @"右边缘左滑返回", @"i": @"arrow.backward", @"c": teal, @"tag": @48, @"key": kWCGKeyEdgeBack, @"on": ^BOOL { return WCGEdgeBackEnabled(); }},
            // r26：右边缘返回改由系统原生跟手过渡驱动（底栏原生处理），默认关
            @{@"k": @"sw", @"t": @"边缘返回用系统过渡", @"i": @"rectangle.portrait.and.arrow.right", @"c": teal, @"tag": @56, @"key": kWCGKeyEdgeBackNative, @"on": ^BOOL { return WCGEdgeBackNativeEnabled(); },
              @"dep": ^BOOL { return WCGEdgeBackEnabled(); }},
        ]},
        // 0.1-2k 第 3 项：「诊断与关于」→「关于」，只留版本；诊断菜单只剩悬浮面板顶部插件名（长按）这一个入口，「详细诊断」（tag 57）回到隐藏行、开关在诊断菜单里
        @{@"h": @"关于", @"f": @"", @"rows": @[
            @{@"k": @"nav", @"t": @"版本", @"i": @"info.circle", @"c": accent, @"sel": @"wcgShowAbout", @"detail": ^NSString * { return kWCGPluginVersion; }},
        ]},
    ];
    return secs;
}
// 0.1-1：退群监控二级页（消息组里一行「退群监控」点进来；新样式页、悬浮面板、旧设置页都用这一份）。行、键、tag 和 0.1-0 一样，只是换了位置。
static NSArray<NSDictionary *> *WCGLeaveSections(void) {
    static NSArray *secs = nil;
    if (secs) return secs;
    UIColor *accent = WCGAccentColor();
    secs = @[
        @{@"h": @"退群监控", @"f": @"有人退出群聊时在聊天里插一条本地提示（不会发到群里）。提示模板可以多行（直接换行，或写 \\n）。提示是微信原生系统消息：名字点了打开资料页，颜色可在下面改。", @"rows": @[
            @{@"k": @"sw", @"t": @"退群监控", @"i": @"person.badge.minus", @"c": accent, @"tag": @59, @"key": kWCGKeyLeaveMonitor, @"on": ^BOOL { return WCGLeaveMonitorEnabled(); }},
            @{@"k": @"nav", @"t": @"监控范围", @"i": @"scope", @"c": accent, @"sel": @"wcgShowLeaveScopePicker",
              @"detail": ^NSString * { return WCGLeaveScope() == 1 ? @"仅白名单" : @"全部群"; }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
            @{@"k": @"nav", @"t": @"白名单", @"i": @"list.bullet", @"c": accent, @"sel": @"wcgShowLeaveWhitelist",
              @"detail": ^NSString * { NSUInteger n = WCGLeaveWhitelist().count; return n ? [NSString stringWithFormat:@"%lu 个群", (unsigned long)n] : @"未添加"; }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
            // 0.1-0：退群提示自定义：模板 / 时间格式 / 颜色（名字、时间、其他文字 × 浅色、深色；默认 = 微信原样）
            @{@"k": @"nav", @"t": @"提示模板", @"i": @"text.bubble", @"c": accent, @"sel": @"wcgEditLeaveTemplate",
              @"detail": ^NSString * { NSString *t = [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyLeaveTemplate]; return t.length ? [t stringByReplacingOccurrencesOfString:@"\n" withString:@" ⏎ "] : @"默认"; }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
            @{@"k": @"nav", @"t": @"时间格式", @"i": @"clock", @"c": accent, @"sel": @"wcgShowLeaveTimeFormatPicker",
              @"detail": ^NSString * { return WCGLeaveTimePattern(); }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
#if WCG_LEAVE_COLOR_ROWS   // 0.1-2c：暂不支持——退群提示改成微信原生系统模板消息，名字蓝色 / 可点都由微信自己画；颜色行先藏起来（键和取色器留着）
            @{@"k": @"nav", @"t": @"名字颜色 · 浅色", @"i": @"sun.max", @"c": accent, @"sel": @"wcgShowLeaveNameLightColor",
              @"detail": ^NSString * { return WCGLeaveColorDetail(0, NO); }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
            @{@"k": @"nav", @"t": @"名字颜色 · 深色", @"i": @"moon", @"c": accent, @"sel": @"wcgShowLeaveNameDarkColor",
              @"detail": ^NSString * { return WCGLeaveColorDetail(0, YES); }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
            @{@"k": @"nav", @"t": @"时间颜色 · 浅色", @"i": @"sun.max", @"c": accent, @"sel": @"wcgShowLeaveTimeLightColor",
              @"detail": ^NSString * { return WCGLeaveColorDetail(1, NO); }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
            @{@"k": @"nav", @"t": @"时间颜色 · 深色", @"i": @"moon", @"c": accent, @"sel": @"wcgShowLeaveTimeDarkColor",
              @"detail": ^NSString * { return WCGLeaveColorDetail(1, YES); }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
            @{@"k": @"nav", @"t": @"其他文字颜色 · 浅色", @"i": @"sun.max", @"c": accent, @"sel": @"wcgShowLeaveTextLightColor",
              @"detail": ^NSString * { return WCGLeaveColorDetail(2, NO); }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
            @{@"k": @"nav", @"t": @"其他文字颜色 · 深色", @"i": @"moon", @"c": accent, @"sel": @"wcgShowLeaveTextDarkColor",
              @"detail": ^NSString * { return WCGLeaveColorDetail(2, YES); }, @"dep": ^BOOL { return WCGLeaveMonitorEnabled(); }},
#endif
            // 0.1-2b：清空每个群的成员基线和已提示过的退群人（之后第一次见到的群只记基线、不提示）
            @{@"k": @"nav", @"t": @"重新开始记录", @"i": @"arrow.counterclockwise", @"c": accent, @"sel": @"wcgLeaveResetRecordConfirm",
              @"detail": ^NSString * { return @""; }},
        ]},
    ];
    return secs;
}
// 0.0-9：「诊断」组从设置列表里拿掉了，改成长按顶部插件名弹菜单（WCGShowDiagSheet）。
// 「详细诊断」开关（tag 57，键 kWCGKeyVerboseDiag）语义不变，仍算在开关状态串里，所以单独留一份行定义。
static NSArray<NSDictionary *> *WCGHiddenSwitchRows(void) {
    static NSArray *rows = nil;
    if (!rows) rows = @[
        // 0.1-2k 第 3 项：「详细诊断」（tag 57）从「诊断与关于」组搬回这里（列表里不再显示；开关在诊断菜单里，键 / tag / 行为不变）
        @{@"k": @"sw", @"t": @"详细诊断", @"i": @"doc.text.magnifyingglass", @"tag": @57, @"key": kWCGKeyVerboseDiag, @"on": ^BOOL { return WCGDiagVerbose(); }},
    ];
    return rows;
}
// 0.0-9：所有开关行（列表里的 + 不在列表里的），开关状态串 / 按 tag 找键共用
static NSArray<NSDictionary *> *WCGAllSwitchRows(void) {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *sec in [WCGSettingsSections() arrayByAddingObjectsFromArray:WCGLeaveSections()]) for (NSDictionary *r in sec[@"rows"]) if ([r[@"k"] isEqualToString:@"sw"] && r[@"on"]) [rows addObject:r];   // 0.1-1：含退群监控二级页
    [rows addObjectsFromArray:WCGHiddenSwitchRows()];
    return rows;
}
// ---------- 0.0-9：诊断菜单（长按设置页 / 悬浮面板顶部的插件名）----------
static void WCGDiagAlert(UIViewController *vc, NSString *title, NSString *msg) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}
static void WCGDiagCopy(UIViewController *vc) {
    [UIPasteboard generalPasteboard].string = [WCGDiagHeader() stringByAppendingString:WCGDiagSnapshot()];
    WCGDiagAlert(vc, @"已复制", @"粘贴发给我就行。");
}
// 0.0-8：导出诊断 = 头 + 日志写成 .txt，用系统分享面板发出去
static void WCGDiagExport(UIViewController *vc) {
    NSString *text = [WCGDiagHeader() stringByAppendingString:WCGDiagSnapshot()];
    NSString *dir = [WCGDiagFilePath() stringByDeletingLastPathComponent];
    NSString *path = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"WCGlow-%@-diag.txt", kWCGPluginVersion]];
    NSError *err = nil;
    if (![text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&err]) { WCGDiagAlert(vc, @"导出失败", err.localizedDescription); return; }
    UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
    avc.popoverPresentationController.sourceView = vc.view;
    avc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(vc.view.bounds), CGRectGetMidY(vc.view.bounds), 1, 1);
    [vc presentViewController:avc animated:YES completion:nil];
}
// 0.0-8：清空诊断（内存 + 文件），先确认
static void WCGDiagClearConfirm(UIViewController *vc) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"清空诊断？" message:@"已记的诊断内容会全部删掉。" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"清空" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x) {
        WCGDiagClear();
        WCGShowToast(@"诊断已清空");
    }]];
    [vc presentViewController:a animated:YES completion:nil];
}
static void WCGShowDiagSheet(UIViewController *vc, UIView *source) {
    if (!vc) return;
    BOOL verbose = WCGDiagVerbose();
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"诊断" message:@"出问题时复制或导出发给开发者。详细诊断打开后多记视图树等长内容。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak UIViewController *wvc = vc;
    [sheet addAction:[UIAlertAction actionWithTitle:@"复制功能诊断" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { if (wvc) WCGDiagCopy(wvc); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"导出诊断" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { if (wvc) WCGDiagExport(wvc); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"清空诊断" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) { if (wvc) WCGDiagClearConfirm(wvc); }]];
    NSString *vt = verbose ? @"详细诊断：已开（点按关闭）" : @"详细诊断：已关（点按打开）";
    [sheet addAction:[UIAlertAction actionWithTitle:vt style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *before = WCGSwitchStatesString();
        WCGSetPref(kWCGKeyVerboseDiag, @(!verbose));
        WCGDiagLog([NSString stringWithFormat:@"switch tag=57 -> %d (diag sheet)\n  before %@\n  after  %@", !verbose, before, WCGSwitchStatesString()]);
        WCGShowToast(!verbose ? @"详细诊断已打开" : @"详细诊断已关闭");
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UIView *sv = source ?: vc.view;
    sheet.popoverPresentationController.sourceView = sv;
    sheet.popoverPresentationController.sourceRect = sv.bounds;
    [vc presentViewController:sheet animated:YES completion:nil];
}
@interface WCGDiagSheetTarget : NSObject
+ (instancetype)shared;
- (void)onLongPress:(UILongPressGestureRecognizer *)g;
@end
@implementation WCGDiagSheetTarget
+ (instancetype)shared { static WCGDiagSheetTarget *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGDiagSheetTarget new]; }); return s; }
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIViewController *vc = WCGOwnerVCOf(g.view);   // 0.1-2n：共用
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) vc = vc.presentedViewController;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    WCGShowDiagSheet(vc, g.view);
}
@end
// 0.0-9：给插件名 / 标题挂长按（打开诊断菜单）
static void WCGAttachDiagLongPress(UIView *v) {
    if (!v) return;
    v.userInteractionEnabled = YES;
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[WCGDiagSheetTarget shared] action:@selector(onLongPress:)];
    lp.minimumPressDuration = 0.5;
    [v addGestureRecognizer:lp];
}
// 0.1-1：退群提示模板的多行编辑器（UITextView；真换行直接写进模板，也认字面的 \\n；清空 = 默认）
@interface WCGLeaveTemplateEditor : UIViewController
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, copy) void (^onSave)(void);
@end
@implementation WCGLeaveTemplateEditor
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"提示模板";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"取消" style:UIBarButtonItemStylePlain target:self action:@selector(wcgCancel)];
    UIBarButtonItem *save = [[UIBarButtonItem alloc] initWithTitle:@"保存" style:UIBarButtonItemStyleDone target:self action:@selector(wcgSave)];
    UIBarButtonItem *def = [[UIBarButtonItem alloc] initWithTitle:@"默认" style:UIBarButtonItemStylePlain target:self action:@selector(wcgDefault)];
    self.navigationItem.rightBarButtonItems = @[save, def];
    UILabel *tip = [UILabel new];
    tip.numberOfLines = 0;
    tip.font = [UIFont systemFontOfSize:13];
    tip.textColor = [UIColor secondaryLabelColor];
    tip.text = [NSString stringWithFormat:@"{name} = 退群的人（多人用「、」连），{time} = 时间。可以直接换行，也可以写 \\n。清空保存 = 默认：%@", kWCGLeaveDefaultTemplate];
    tip.tag = 1;
    [self.view addSubview:tip];
    UITextView *tv = [UITextView new];
    tv.font = [UIFont systemFontOfSize:16];
    tv.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    tv.layer.cornerRadius = 12;
    tv.layer.cornerCurve = kCACornerCurveContinuous;
    tv.textContainerInset = UIEdgeInsetsMake(10, 8, 10, 8);
    tv.autocorrectionType = UITextAutocorrectionTypeNo;
    tv.text = [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyLeaveTemplate] ?: kWCGLeaveDefaultTemplate;
    [self.view addSubview:tv];
    self.textView = tv;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIEdgeInsets sa = self.view.safeAreaInsets;
    CGFloat W = self.view.bounds.size.width;
    UIView *tip = [self.view viewWithTag:1];
    CGSize ts = [tip sizeThatFits:CGSizeMake(W - 40, CGFLOAT_MAX)];
    tip.frame = CGRectMake(20, sa.top + 12, W - 40, ts.height);
    self.textView.frame = CGRectMake(16, CGRectGetMaxY(tip.frame) + 12, W - 32, 160);
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [self.textView becomeFirstResponder]; }
- (void)wcgCancel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)wcgDefault { self.textView.text = kWCGLeaveDefaultTemplate; }
- (void)wcgSave {
    NSString *t = [self.textView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    WCGSetPref(kWCGKeyLeaveTemplate, (t.length && ![t isEqualToString:kWCGLeaveDefaultTemplate]) ? t : nil);
    void (^cb)(void) = self.onSave;
    [self dismissViewControllerAnimated:YES completion:^{ if (cb) cb(); }];
    WCGLeaveTipRefreshVisible();
}
@end

@implementation WCGSettingsViewController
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
    self.wcgBgGradient = grad;
    // v50：蓝、紫、粉三团光晕移除了——只留渐变 + 奶白，干净的输入法磨砂。
    // 奶白层：盖在渐变上，把颜色压淡、压匀，输入法键盘那个磨砂味就有了。
    UIView *milk = [[UIView alloc] initWithFrame:bgView.bounds];
    milk.backgroundColor = [UIColor whiteColor];
    milk.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    milk.userInteractionEnabled = NO;
    [bgView addSubview:milk];
    self.wcgBgMilk = milk;
    tv.backgroundView = bgView;
    WCGRefreshSettingsBackground(self);
    tv.dataSource = self;
    tv.delegate = self;
    // v45：头部改成账号本人——标题是微信昵称，图标是账号头像
    // （微信自己的 MMHeadImageView 画圆角头像；拿不到就回退到蓝圆徽标）。
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, 118 + 52)];   // 0.0-8：下面多一行搜索框
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.backgroundColor = [UIColor clearColor];
    UIView *avatarView = nil;
    NSString *usrName = nil;
    WCGSelfHeadInfo(&usrName, NULL);
    // v52：不再靠 MMHeadImageView 的异步加载——它要显式触发才加载，
    // 不触发就是透明的，所以之前一直不显示。改成同步取 UIImage
    // （优先用「我」页已加载好的那张头像，其次 MMHeadImageMgr 按用户名取），
    // 画在普通 UIImageView 里；取不到才回退蓝徽标。
    UIImage *avatarImg = WCGSelfAvatarImage(self, usrName);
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
        badge.backgroundColor = WCGAccentColor();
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
    NSString *nick = WCGSelfNickName();
    nameLabel.text = nick.length ? nick : @"WCGlow";
    nameLabel.font = [UIFont boldSystemFontOfSize:19];
    nameLabel.textAlignment = NSTextAlignmentCenter;
    nameLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:nameLabel];
    UILabel *verLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 104, header.bounds.size.width, 14)];
    verLabel.text = [NSString stringWithFormat:@"WCGlow · %@", kWCGPluginVersion];   // 0.1-0：显示名「微信聊天增强」→ WCGlow
    verLabel.font = [UIFont systemFontOfSize:12];
    verLabel.textColor = [UIColor secondaryLabelColor];
    verLabel.textAlignment = NSTextAlignmentCenter;
    verLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:verLabel];
    // 0.1-2k 第 3 项：这里（设置页头部）不再挂诊断长按，唯一入口是悬浮面板顶部插件名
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
    [sf addTarget:self action:@selector(wcgFilterChanged:) forControlEvents:UIControlEventEditingChanged];
    [header addSubview:sf];
    self.wcgSearchField = sf;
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
    if (self.wcgEmbedded) return;
    if (self.wcgBgGradient) self.wcgBgGradient.frame = self.tableView.backgroundView.bounds;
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
        WCGRefreshSettingsBackground(self);
    }
}
// 0.1-2e：行字典里 @"vis"（BOOL 块）返回 NO 的行不显示（区里没行就整区不显示）
static NSArray<NSDictionary *> *WCGSettingsVisible(NSArray<NSDictionary *> *secs) {
    BOOL any = NO;
    for (NSDictionary *sec in secs) for (NSDictionary *r in sec[@"rows"]) if (r[@"vis"]) { any = YES; break; }
    if (!any) return secs;
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *sec in secs) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSDictionary *r in sec[@"rows"]) { BOOL (^vis)(void) = r[@"vis"]; if (!vis || vis()) [rows addObject:r]; }
        if (!rows.count) continue;
        NSMutableDictionary *d = [sec mutableCopy]; d[@"rows"] = rows; [out addObject:d];
    }
    return out;
}
// ---------- 0.0-1：设置页按功能重新分组，声明式行表 ----------
// 每行一个字典：k=类型（sw 开关 / sl 滑杆 / nav 点进去选），t 标题，
// i 图标（SF Symbol，画在彩色圆角方块上，像系统设置），dep 依赖哪个开关
// （开关关掉时这一行变灰不可调）。设置键、开关 tag 全部沿用旧版，
// 已经调好的值不受影响。
// 0.0-8 B8：行表抽成 C 函数（设置页 / 诊断的开关状态串共用）；开关行自带设置键 key 和读取 on，不再按 tag 查表（tag 照旧设在 UISwitch 上）
- (NSArray<NSDictionary *> *)wcgSections {
    if (self.wcgFilter.length && self.wcgFilteredSections) return self.wcgFilteredSections;   // 0.0-8：搜索中
    return WCGSettingsVisible(WCGSettingsSections());   // 0.1-2e：带 vis 的行（tab 尺寸滑杆）不满足就不显示
}
// 0.0-8：设置页搜索：标题或分组名含关键字（不分大小写）的行留下，没行的分组不显示
- (void)wcgFilterChanged:(UITextField *)tf {
    NSString *q = [tf.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    self.wcgFilter = q.length ? q : nil;
    if (q.length) {
        NSMutableArray *out = [NSMutableArray array];
        for (NSDictionary *sec in WCGSettingsVisible([WCGSettingsSections() arrayByAddingObjectsFromArray:WCGLeaveSections()])) {   // 0.1-1：退群监控二级页的行也能搜到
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
        self.wcgFilteredSections = out;
    } else {
        self.wcgFilteredSections = nil;
    }
    [self.tableView reloadData];
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf { [tf resignFirstResponder]; return YES; }
- (NSDictionary *)wcgRowAt:(NSIndexPath *)ip { return [self wcgSections][ip.section][@"rows"][ip.row]; }
- (BOOL)wcgRowEnabled:(NSDictionary *)row {
    BOOL (^dep)(void) = row[@"dep"];
    return dep ? dep() : YES;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return (NSInteger)[self wcgSections].count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return [self wcgSections][s][@"h"]; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    NSString *f = [self wcgSections][s][@"f"];
    return f.length ? f : nil;
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)[[self wcgSections][s][@"rows"] count]; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return [[self wcgRowAt:ip][@"k"] isEqualToString:@"sl"] ? 86.0 : kWCGCellTopH;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = [self wcgRowAt:ip];
    NSString *k = row[@"k"];
    BOOL enabled = [self wcgRowEnabled:row];
    UIColor *tint = row[@"c"];
    NSString *rid = [k isEqualToString:@"sl"] ? @"wcgSliderCell" : ([k isEqualToString:@"sw"] ? @"wcgSwitchCell" : @"wcgNavCell");
    WCGSettingCell *c = [tv dequeueReusableCellWithIdentifier:rid];
    if (!c) {
        c = [[WCGSettingCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid];
        if ([k isEqualToString:@"sl"]) [c.slider addTarget:self action:@selector(onWCGRowSliderChanged:) forControlEvents:UIControlEventValueChanged];
        if ([k isEqualToString:@"sw"]) {
            UISwitch *sw = [[UISwitch alloc] init];
            [sw addTarget:self action:@selector(onWCGSettingSwitchFlipped:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = sw;
        }
    }
    c.backgroundColor = [[UIColor systemBackgroundColor] colorWithAlphaComponent:0.55];
    c.iconView.image = WCGSettingsTile(row[@"i"], tint);
    c.titleLabel.text = row[@"t"];
    c.contentView.alpha = enabled ? 1.0 : 0.4;
    c.userInteractionEnabled = enabled;
    c.slider.hidden = ![k isEqualToString:@"sl"];
    c.badgeLabel.hidden = c.slider.hidden;
    c.detailLabel.hidden = ![k isEqualToString:@"nav"];
    if ([k isEqualToString:@"sl"]) {
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        WCGStyleSlider(c.slider, tint);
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
        objc_setAssociatedObject(c.slider, &kWCGRowIPKey, ip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if ([k isEqualToString:@"sw"]) {
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = (UISwitch *)c.accessoryView;
        sw.tag = [row[@"tag"] integerValue];   // tag 照旧（诊断 / 附带刷新按它）
        BOOL (^on)(void) = row[@"on"];
        sw.on = on ? on() : NO;
        objc_setAssociatedObject(sw, &kWCGRowKeyKey, row[@"key"], OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // 0.0-8 B8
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
    NSDictionary *row = [self wcgRowAt:ip];
    if (![row[@"k"] isEqualToString:@"nav"] || ![self wcgRowEnabled:row]) return;
    SEL sel = NSSelectorFromString(row[@"sel"]);
    if ([self respondsToSelector:sel]) ((void (*)(id, SEL))objc_msgSend)(self, sel);
}
// 所有滑杆共用：夹在范围内、存、更新右侧数值，再跑这一行的附带刷新。
- (void)onWCGRowSliderChanged:(UISlider *)slider {
    NSIndexPath *ip = objc_getAssociatedObject(slider, &kWCGRowIPKey);
    if (!ip) return;
    NSDictionary *row = [self wcgRowAt:ip];
    CGFloat v = MIN(MAX(slider.value, [row[@"min"] floatValue]), [row[@"max"] floatValue]);
    if ([row[@"int"] boolValue]) WCGSetPref(row[@"key"], @((NSInteger)lround(v)));
    else WCGSetPref(row[@"key"], @((float)v));
    NSString *(^fmt)(CGFloat) = row[@"fmt"];
    UIView *cv = slider.superview;
    while (cv && ![cv isKindOfClass:[WCGSettingCell class]]) cv = cv.superview;
    WCGSettingCell *cell = (WCGSettingCell *)cv;
    cell.badgeLabel.text = fmt(v);
    [cell setNeedsLayout];
    void (^after)(void) = row[@"after"];
    if (after) after();
}
- (void)wcgShowHiddenMenuEditor {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"隐藏菜单按钮" message:@"输入要隐藏的按钮名字，多个用中文逗号，分隔，例如：转语，复读鸡" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyHiddenMenuTitles] ?: @"";
        tf.placeholder = @"例如：转语，复读鸡";
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = alert.textFields.firstObject.text ?: @"";
        WCGSetPref(kWCGKeyHiddenMenuTitles, text);
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)wcgShowSwipePickerLeft:(BOOL)left {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:left ? @"左滑消息" : @"右滑消息" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in @[@"无", @"引用", @"复读", @"复用"]) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            WCGSetPref(left ? kWCGKeySwipeLeftAction : kWCGKeySwipeRightAction, name);
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// r17：查找聊天面板的圆角 / 打开关闭动画（面板左上角设置小窗里的滑杆可以 16~56 任意调，这里给几个常用值）
- (void)wcgShowSearchRadiusPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"面板圆角" message:@"在面板左上角的设置按钮里可以用滑杆细调。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSNumber *n in @[@0, @16, @24, @32, @40, @48, @56]) {
        NSString *name = n.intValue == 0 ? @"自动" : [NSString stringWithFormat:@"%d", n.intValue];
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            WCGSetPref(kWCGKeySearchPanelRadius, @(n.floatValue));
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)wcgShowSearchAnimPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"打开/关闭动画" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = @[@"浮现", @"弹簧"];
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[(NSUInteger)i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            WCGSetPref(kWCGKeySearchPanelAnim, @(i));
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.0-9：退群监控范围
- (void)wcgShowLeaveScopePicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"监控范围" message:@"白名单在下一行管理。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = @[@"全部群", @"仅白名单"];
    for (NSInteger i = 0; i < 2; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[(NSUInteger)i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(kWCGKeyLeaveScope, @(i));
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.1-2b：退群监控「重新开始记录」（先确认）
- (void)wcgLeaveResetRecordConfirm {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"重新开始记录？" message:@"清空所有群的成员记录和已提示过的退群人。之后每个群第一次更新成员时只重新记录，不会提示。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"重新开始" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        WCGLeaveResetRecord();
        WCGShowToast(@"已清空退群记录");
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.0-9：退群监控白名单（简单菜单：添加当前群聊 / 逐个移除）
static NSString *WCGLeaveGroupTitle(NSString *g) {
    id c = nil;
    @try { id mgr = [[[%c(MMContext) currentContext] serviceCenter] getService:%c(CContactMgr)]; if ([mgr respondsToSelector:@selector(getContactByName:)]) c = [mgr getContactByName:g]; } @catch (__unused NSException *e) { c = nil; }
    NSString *n = nil;
    @try { if (c && [c respondsToSelector:@selector(m_nsNickName)]) n = [c valueForKey:@"m_nsNickName"]; } @catch (__unused NSException *e) { n = nil; }
    return [n isKindOfClass:[NSString class]] && n.length ? n : g;
}
- (void)wcgShowLeaveWhitelist {
    NSMutableArray *list = [WCGLeaveWhitelist() mutableCopy];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"白名单（%lu 个群）", (unsigned long)list.count] message:@"范围选「仅白名单」时只提示这些群。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSString *cur = nil;
    @try {
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            UIViewController *chat = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
            if (chat) { cur = WCGSortChatNameForVC(chat); break; }
        }
    } @catch (__unused NSException *e) { cur = nil; }
    if ([cur hasSuffix:@"@chatroom"] && ![list containsObject:cur]) {
        NSString *g = cur;
        [alert addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"添加当前群聊：%@", WCGLeaveGroupTitle(g)] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(kWCGKeyLeaveWhitelist, [list arrayByAddingObject:g]);
            [weakSelf.tableView reloadData];
        }]];
    }
    for (NSString *g in list) {
        [alert addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"移除 %@", WCGLeaveGroupTitle(g)] style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
            NSMutableArray *m = [WCGLeaveWhitelist() mutableCopy];
            [m removeObject:g];
            WCGSetPref(kWCGKeyLeaveWhitelist, m);
            [weakSelf.tableView reloadData];
        }]];
    }
    if (!alert.actions.count) alert.message = @"没有白名单。在群聊里长按加号打开面板，再到这里添加当前群聊。";
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.1-0：退群提示模板（{name} / {time}；清空 = 默认）；0.1-1：改成多行编辑器（页面表单）
- (void)wcgEditLeaveTemplate {
    WCGLeaveTemplateEditor *ed = [WCGLeaveTemplateEditor new];
    __weak typeof(self) weakSelf = self;
    ed.onSave = ^{ [weakSelf.tableView reloadData]; };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:ed];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sh = nav.sheetPresentationController;
        sh.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
        sh.prefersGrabberVisible = YES;
    }
    [self presentViewController:nav animated:YES completion:nil];
}
// 0.1-0：退群提示时间格式
- (void)wcgShowLeaveTimeFormatPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"时间格式" message:@"只影响之后插入的提示。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = @[@"HH:mm", @"MM-dd HH:mm", @"yyyy-MM-dd HH:mm:ss"];
    for (NSInteger i = 0; i < 3; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[(NSUInteger)i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(kWCGKeyLeaveTimeFormat, i ? @(i) : nil);
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"自定义…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *ia = [UIAlertController alertControllerWithTitle:@"自定义时间格式" message:@"NSDateFormatter 格式，例如 M月d日 HH:mm" preferredStyle:UIAlertControllerStyleAlert];
        [ia addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = [[NSUserDefaults standardUserDefaults] stringForKey:kWCGKeyLeaveTimeCustom] ?: @"HH:mm"; }];
        __weak UIAlertController *wi = ia;
        [ia addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [ia addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a2) {
            NSString *t = [wi.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            WCGSetPref(kWCGKeyLeaveTimeCustom, t.length ? t : nil);
            WCGSetPref(kWCGKeyLeaveTimeFormat, t.length ? @3 : nil);
            [weakSelf.tableView reloadData];
        }]];
        [weakSelf presentViewController:ia animated:YES completion:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.1-2o：消息时间位置 / 格式（预设 + 自定义…）/ 颜色（自动 + 预设 + 自定义… 系统取色器，保存走 wcgSaveBubbleColorFromPicker:）
- (void)wcgShowMsgTimePosPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"消息时间位置" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = WCGMsgTimePosNames();
    for (NSUInteger i = 0; i < names.count; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(kWCGKeyMsgTimePos, i ? @(i) : nil);
            [weakSelf.tableView reloadData];
            WCGMsgCellsRelayoutVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.1-2r：引用「回复」字的位置
- (void)wcgShowQuoteArrowLabelPosPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"回复位置" message:@"引用「回复」箭头上的字" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = WCGQuoteArrowLabelPosNames();
    for (NSUInteger i = 0; i < names.count; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(kWCGKeyQuoteArrowLabelPos, i ? @(i) : nil);
            [weakSelf.tableView reloadData];
            WCGMsgCellsRelayoutVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.1-2z：引用「回复」箭头样式（箭头 / 仅文字）
- (void)wcgShowQuoteArrowStylePicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"箭头样式" message:@"仅文字：不画线和箭头，「回复」留在原处" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = WCGQuoteArrowStyleNames();
    for (NSUInteger i = 0; i < names.count; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(kWCGKeyQuoteArrowStyle, i ? @(i) : nil);
            [weakSelf.tableView reloadData];
            WCGMsgCellsRelayoutVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.1-2u：引用最多行数（1 / 2）
- (void)wcgShowQuoteMaxLinesPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"引用最多行数" message:@"一行放得下就一行；放不下换到第二行，第二行末尾省略号" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = WCGQuoteMaxLinesNames();
    for (NSUInteger i = 0; i < names.count; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(kWCGKeyQuoteMaxLines, i == 0 ? @1 : nil);   // 默认 2：存 nil
            [weakSelf.tableView reloadData];
            WCGMsgCellsRelayoutVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.1-2p：系统时间（微信居中时间条）
- (void)wcgShowSysTimeModePicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"系统时间" message:@"微信居中的时间条" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = WCGSysTimeModeNames();
    for (NSUInteger i = 0; i < names.count; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(kWCGKeySysTimeMode, i ? @(i) : nil);
            if (i == 2) WCGSysTimeHooksInstall();   // 0.1-2q：重进聊天生效
            [weakSelf.tableView reloadData];
            WCGMsgCellsRelayoutVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)wcgShowMsgTimeFormatPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"消息时间格式" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *f in WCGMsgTimeFormatPresets()) {
        [alert addAction:[UIAlertAction actionWithTitle:f style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(kWCGKeyMsgTimeFormat, [f isEqualToString:@"HH:mm"] ? nil : f);
            [weakSelf.tableView reloadData];
            WCGMsgCellsRelayoutVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"自定义…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *ia = [UIAlertController alertControllerWithTitle:@"自定义时间格式" message:@"NSDateFormatter 格式，例如 M月d日 HH:mm、ah:mm、EEE HH:mm" preferredStyle:UIAlertControllerStyleAlert];
        [ia addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = WCGMsgTimeFormat(); tf.clearButtonMode = UITextFieldViewModeWhileEditing; }];
        __weak UIAlertController *wi = ia;
        [ia addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [ia addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a2) {
            NSString *t = [wi.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            WCGSetPref(kWCGKeyMsgTimeFormat, (t.length && ![t isEqualToString:@"HH:mm"]) ? t : nil);
            [weakSelf.tableView reloadData];
            WCGMsgCellsRelayoutVisible();
        }]];
        [weakSelf presentViewController:ia animated:YES completion:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)wcgShowMsgTimeColorPicker {
    NSString *key = kWCGKeyMsgTimeColor;
    NSString *title = @"消息时间颜色";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:@"自动 = 系统次要文字色（深浅模式自动跟）。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"自动" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        WCGSetPref(key, nil);
        [weakSelf.tableView reloadData];
        WCGMsgCellsRelayoutVisible();
    }]];
    for (NSArray *p in WCGLeaveColorPresets()) {
        NSString *hex = p[1];
        [alert addAction:[UIAlertAction actionWithTitle:p[0] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(key, hex);
            [weakSelf.tableView reloadData];
            WCGMsgCellsRelayoutVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"自定义…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIColorPickerViewController *p = [[UIColorPickerViewController alloc] init];
        p.supportsAlpha = NO;
        p.title = title;
        UIColor *cur = WCGMsgTimeColor();
        if (cur) p.selectedColor = cur;
        p.delegate = weakSelf;
        objc_setAssociatedObject(p, &kWCGBubblePickerSideKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [weakSelf presentViewController:p animated:YES completion:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)wcgShowLeaveNameLightColor { [self wcgShowLeaveColorPart:0 dark:NO]; }
- (void)wcgShowLeaveNameDarkColor { [self wcgShowLeaveColorPart:0 dark:YES]; }
- (void)wcgShowLeaveTimeLightColor { [self wcgShowLeaveColorPart:1 dark:NO]; }
- (void)wcgShowLeaveTimeDarkColor { [self wcgShowLeaveColorPart:1 dark:YES]; }
- (void)wcgShowLeaveTextLightColor { [self wcgShowLeaveColorPart:2 dark:NO]; }
- (void)wcgShowLeaveTextDarkColor { [self wcgShowLeaveColorPart:2 dark:YES]; }
// 0.1-0：和气泡颜色同一种选择方式（预设 + 自定义… 系统取色器；自定义存 #RRGGBB，保存走 wcgSaveBubbleColorFromPicker:）
- (void)wcgShowLeaveColorPart:(NSInteger)part dark:(BOOL)dark {
    NSString *key = WCGLeaveColorKey(part, dark);
    NSString *title = [NSString stringWithFormat:@"%@颜色 · %@", @[@"名字", @"时间", @"其他文字"][(NSUInteger)part], dark ? @"深色模式" : @"浅色模式"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"默认（微信原样）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        WCGSetPref(key, nil);
        [weakSelf.tableView reloadData];
        WCGLeaveTipRefreshVisible();
    }]];
    for (NSArray *p in WCGLeaveColorPresets()) {
        NSString *hex = p[1];
        [alert addAction:[UIAlertAction actionWithTitle:p[0] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(key, hex);
            [weakSelf.tableView reloadData];
            WCGLeaveTipRefreshVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"自定义…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIColorPickerViewController *p = [[UIColorPickerViewController alloc] init];
        p.supportsAlpha = NO;
        p.title = title;
        p.delegate = weakSelf;
        objc_setAssociatedObject(p, &kWCGBubblePickerSideKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [weakSelf presentViewController:p animated:YES completion:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// 0.1-2d：气泡文字颜色（自动 / 黑 / 白 / 自定义… 系统取色器，存 #RRGGBB，保存走 wcgSaveBubbleColorFromPicker: → 刷新气泡）
- (void)wcgShowBubbleTextColorLight { [self wcgShowBubbleTextColorDark:NO]; }
- (void)wcgShowBubbleTextColorDark { [self wcgShowBubbleTextColorDark:YES]; }
- (void)wcgShowBubbleTextColorDark:(BOOL)dark {
    NSString *key = dark ? kWCGKeyBubbleTextColorDark : kWCGKeyBubbleTextColorLight;
    NSString *title = dark ? @"气泡文字颜色（深色模式）" : @"气泡文字颜色（浅色模式）";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:@"文字消息里我的和对方的文字都用这个颜色（不管气泡玻璃开没开）。自动 = 微信原色。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"自动" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        WCGSetPref(key, nil);
        [weakSelf.tableView reloadData];
        WCGBubbleRefreshVisible(); WCGRichColorChanged();   // 0.1-2g
    }]];
    for (NSArray *p in WCGBubbleTextColorPresets()) {
        NSString *hex = p[1];
        [alert addAction:[UIAlertAction actionWithTitle:p[0] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            WCGSetPref(key, hex);
            [weakSelf.tableView reloadData];
            WCGBubbleRefreshVisible(); WCGRichColorChanged();   // 0.1-2g
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"自定义…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIColorPickerViewController *p = [[UIColorPickerViewController alloc] init];
        p.supportsAlpha = NO;
        p.title = title;
        NSString *cur = [[NSUserDefaults standardUserDefaults] stringForKey:key];
        if (cur.length == 7 && [cur hasPrefix:@"#"]) p.selectedColor = WCGColorFromHex(cur, NO);   // 0.1-2n：共用解析（长度已核对 = 7，扫描失败按 0，和原来一样）
        p.delegate = weakSelf;
        objc_setAssociatedObject(p, &kWCGBubblePickerSideKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [weakSelf presentViewController:p animated:YES completion:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)wcgShowSwipeRightPicker { [self wcgShowSwipePickerLeft:NO]; }
- (void)wcgShowSwipeLeftPicker { [self wcgShowSwipePickerLeft:YES]; }
- (void)wcgShowSelfLightBubbleColorPicker { [self wcgShowBubbleColorPickerForSelf:YES dark:NO]; }
- (void)wcgShowSelfDarkBubbleColorPicker { [self wcgShowBubbleColorPickerForSelf:YES dark:YES]; }
- (void)wcgShowOtherLightBubbleColorPicker { [self wcgShowBubbleColorPickerForSelf:NO dark:NO]; }
- (void)wcgShowOtherDarkBubbleColorPicker { [self wcgShowBubbleColorPickerForSelf:NO dark:YES]; }
- (void)wcgShowBubbleColorPickerForSelf:(BOOL)isSelf dark:(BOOL)dark {
    NSString *key = WCGBubbleColorKey(isSelf, dark);
    NSString *title = [NSString stringWithFormat:@"%@气泡 · %@", isSelf ? @"我的" : @"对方", dark ? @"深色模式" : @"浅色模式"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in (dark ? WCGBubbleDarkColorNames() : WCGBubbleColorNames())) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            WCGSetPref(key, name);
            [weakSelf.tableView reloadData];
            WCGBubbleRefreshVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"自定义…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIColorPickerViewController *p = [[UIColorPickerViewController alloc] init];
        p.supportsAlpha = NO;
        p.title = title;
        UIColor *cur = WCGBubbleCustomColor(isSelf, dark);
        if (cur) p.selectedColor = cur;
        p.delegate = weakSelf;
        objc_setAssociatedObject(p, &kWCGBubblePickerSideKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [weakSelf presentViewController:p animated:YES completion:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)wcgSaveBubbleColorFromPicker:(UIColorPickerViewController *)p {
    NSString *key = objc_getAssociatedObject(p, &kWCGBubblePickerSideKey);
    if (!key.length) return;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![p.selectedColor getRed:&r green:&g blue:&b alpha:&a]) return;
    NSString *hex = [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(MIN(MAX(r, 0), 1) * 255), (int)lround(MIN(MAX(g, 0), 1) * 255), (int)lround(MIN(MAX(b, 0), 1) * 255)];
    WCGSetPref(key, hex);
    [self.tableView reloadData];
    if ([key hasPrefix:@"WCGlowLeave"]) WCGLeaveTipRefreshVisible();   // 0.1-0：退群提示颜色也用这个取色器
    else WCGBubbleRefreshVisible();
    if ([key hasPrefix:@"WCGlowBubbleTextColor"]) WCGRichColorChanged();   // 0.1-2g：排版时改色，重排可见消息
    if ([key hasPrefix:@"WCGlowMsgTime"]) WCGMsgCellsRelayoutVisible();   // 0.1-2o：消息时间颜色
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)p { [self wcgSaveBubbleColorFromPicker:p]; }
- (void)colorPickerViewController:(UIColorPickerViewController *)p didSelectColor:(UIColor *)color continuously:(BOOL)continuously {
    if (!continuously) [self wcgSaveBubbleColorFromPicker:p];
}
- (void)onWCGSettingSwitchFlipped:(UISwitch *)sw {
    NSString *key = objc_getAssociatedObject(sw, &kWCGRowKeyKey);   // 0.0-8 B8：行自带的设置键
    if (!key.length) key = WCGSettingsKeyForTag(sw.tag);
    if (!key.length) return;
    NSString *before = WCGSwitchStatesString();
    WCGSetPref(key, @(sw.isOn));
    WCGDiagLog([NSString stringWithFormat:@"switch tag=%ld -> %d\n  before %@\n  after  %@", (long)sw.tag, sw.isOn, before, WCGSwitchStatesString()]);
    // 0.0-1：依赖这个开关的行跟着变灰/恢复（等开关动画走完再刷）。
    __weak typeof(self) weakSelf = self;
    // 0.0-7 r2：不再整表 reloadData（会把别的开关的外观一起重置），只刷依赖开关的非开关行（变灰/恢复）
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) ss = weakSelf;
        if (!ss) return;
        NSMutableArray *ips = [NSMutableArray array];
        NSArray *secs = [ss wcgSections];
        for (NSUInteger si = 0; si < secs.count; si++) {
            NSArray *rs = secs[si][@"rows"];
            for (NSUInteger ri = 0; ri < rs.count; ri++) {
                NSDictionary *r = rs[ri];
                if ((NSInteger)si >= ss.tableView.numberOfSections || (NSInteger)ri >= [ss.tableView numberOfRowsInSection:(NSInteger)si]) continue;   // 0.0-9：首页分组列表和行表行数不同，越界的不刷
                if (r[@"dep"] && ![r[@"k"] isEqualToString:@"sw"]) [ips addObject:[NSIndexPath indexPathForRow:(NSInteger)ri inSection:(NSInteger)si]];
            }
        }
        if (ips.count) [ss.tableView reloadRowsAtIndexPaths:ips withRowAnimation:UITableViewRowAnimationNone];
    });
    if (sw.tag == 30 || sw.tag == 63) WCGBubbleRefreshVisible();   // 0.1-2b：63 气泡液态玻璃
    if ((sw.tag >= 68 && sw.tag <= 72) || sw.tag == 75 || sw.tag == 76) WCGMsgCellsRelayoutVisible();   // 0.1-2w：76 文章卡片玻璃   // 0.1-2o：卡片 / 引用 / 消息时间，可见消息重排；0.1-2u：75 统一引用样式
    if (sw.tag == 81 && !sw.isOn) WCGPlusMenuDismissAll();   // 0.1-4：加号菜单开着时关开关 = 收起
    if (sw.tag == 80) WCGTopPillRefresh();   // 0.1-3c：顶部新消息按钮位置（抓住 / 放回）
    if (sw.tag == 74 || sw.tag == 78) WCGJumpLatestRefresh();   // 0.1-2u：回到最新消息按钮（装 / 拿掉）；0.1-2w：78 @我提示同一套
    if (sw.tag == 77) WCGGlobalAvatarRefresh();   // 0.1-2w：全局头像圆角（装钩子 / 换回）
    if (sw.tag == 67) WCGTwoFingerRefresh();   // 0.1-2k 第 6 项：双指长按（装 / 拆窗口上的手势）
    if (sw.tag == 65 || sw.tag == 62 || sw.tag == 66) WCGEdgeBlurRefresh();   // 0.1-2i：66「…」换头像也让聊天页重排   // 0.1-2e：渐变模糊
    // 防撤回开关切了立刻刷新可见消息的「已撤回」标签。
    if (sw.tag == 19) WCGAntiRecallRefreshVisibleLabels();
    // 平滑光标开关：切了立刻生效，不用等下次进聊天页。
    // 关：一次性拆掉所有窗口的光标（聊天、朋友圈、搜索、评论……）；
    // 开：聊天输入框立刻装上，其他窗口点进去打字时由通用 hook 装。
    if (sw.tag == 5) {
        if (sw.isOn) {
            UITextView *tv = WCGFindChatInputTextView();
            if (tv) WCGSmoothCursorSetup(tv);
        } else {
            WCGSmoothCursorTeardownAll();
        }
    }
}

// v48：菜单背景颜色选择——点 (3,4) 弹出 12 种预设，选了立刻存，
// 下次长按消息弹菜单就用新颜色（深浅还是上面两个滑杆管）。
- (void)wcgShowMenuBgColorPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"菜单背景颜色" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in WCGMenuBgColorNames()) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            WCGSetPref(kWCGKeyMenuBgColor, name);
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// v74：已撤回标签颜色选择——点 (0,6) 弹出预设，选了立刻存并刷新标签。
- (void)wcgShowAntiRecallColorPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已撤回标签颜色" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in WCGAntiRecallLabelColorNames()) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            WCGSetPref(kWCGKeyAntiRecallLabelColor, name);
            [weakSelf.tableView reloadData];
            WCGAntiRecallRefreshVisibleLabels();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

// 在窗口 VC 树里找设置页（NewSettingViewController）。
static UIViewController *WCGFindSettingsVC(void) {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            UIViewController *vc = WCGFindVC(w.rootViewController, @"NewSettingViewController");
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
static UIColor *WCGPanelDyn(UIColor *light, UIColor *dark) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark ? dark : light;
    }];
}

// 0.0-8：统一的玻璃视图——iOS 26 UIGlassEffect，没有就用调用处原来的模糊样式（每处传自己原来的样式，效果一样）
UIVisualEffectView *WCGMakeGlassView(UIBlurEffectStyle fallback) {
    UIVisualEffect *g = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:fallback];
    return [[UIVisualEffectView alloc] initWithEffect:g];
}
UIVisualEffect *WCGLiquidGlassEffect(void) {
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
static UIVisualEffect *gWCGSearchPanelEffect = nil;
static UIColor *gWCGSearchPanelTint = nil;
static const CGFloat kWCGSearchPanelGlassAlpha = 1.0;
UIVisualEffect *WCGSearchPanelGlassEffect(void) {
    if (!gWCGSearchPanelEffect) gWCGSearchPanelEffect = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    return gWCGSearchPanelEffect;
}
static UIColor *WCGSearchPanelGlassTint(void) {
    if (!gWCGSearchPanelTint) gWCGSearchPanelTint = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0 alpha:0.22] : [UIColor colorWithWhite:1 alpha:0.18];
    }];
    return gWCGSearchPanelTint;
}
// 返回改了几处（0 = 已经一样）
NSUInteger WCGSearchPanelGlassApply(UIView *v) {
    if (![v isKindOfClass:[UIVisualEffectView class]]) return 0;
    UIVisualEffectView *ev = (UIVisualEffectView *)v;
    NSUInteger n = 0;
    UIVisualEffect *e = WCGSearchPanelGlassEffect();
    if (ev.effect != e) { ev.effect = e; n++; }
    if (ev.backgroundColor) { ev.backgroundColor = nil; n++; }
    UIColor *t = WCGSearchPanelGlassTint();
    if (ev.contentView.backgroundColor != t) { ev.contentView.backgroundColor = t; n++; }
    if (fabs(ev.alpha - kWCGSearchPanelGlassAlpha) > 0.001 && ev.alpha > 0.5) { ev.alpha = kWCGSearchPanelGlassAlpha; n++; }   // 动画里淡出的（<0.5）不动
    return n;
}

static void WCGPanelStyleTable(UITableView *tv) {
    tv.backgroundColor = [UIColor clearColor];
    tv.backgroundView = nil;
    tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    tv.showsVerticalScrollIndicator = NO;
    tv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    tv.contentInset = UIEdgeInsetsMake(2, 0, 14, 0);
    if (@available(iOS 15.0, *)) tv.sectionHeaderTopPadding = 0;
}
// 每行一张 14pt 小圆角卡片，上下各留 3pt 缝。
static void WCGPanelStyleCell(WCGSettingCell *c) {
    c.backgroundColor = [UIColor clearColor];
    c.contentYOffset = 3;
    c.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);
    if (![c.backgroundView.subviews.firstObject isKindOfClass:[UIView class]] || c.backgroundView.tag != kWCGTagPanelCellCard) {
        UIView *holder = [[UIView alloc] init];
        holder.tag = kWCGTagPanelCellCard;
        // r6：iOS 26 每行也是液态玻璃卡片；更早的系统还是半透明白卡片
        UIVisualEffect *rowGlass = WCGLiquidGlassEffect();
        UIView *card = rowGlass ? [[UIVisualEffectView alloc] initWithEffect:rowGlass] : [[UIView alloc] init];
        card.userInteractionEnabled = NO;
        card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        card.layer.cornerRadius = 14;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        if (!rowGlass) card.backgroundColor = WCGPanelDyn([UIColor colorWithWhite:1 alpha:0.62], [UIColor colorWithWhite:1 alpha:0.10]);
        [holder addSubview:card];
        c.backgroundView = holder;
        UIView *selHolder = [[UIView alloc] init];
        selHolder.tag = kWCGTagPanelCellCard;
        UIView *selCard = [[UIView alloc] init];
        selCard.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        selCard.layer.cornerRadius = 14;
        selCard.layer.cornerCurve = kCACornerCurveContinuous;
        selCard.backgroundColor = WCGPanelDyn([UIColor colorWithWhite:0.85 alpha:0.7], [UIColor colorWithWhite:1 alpha:0.18]);
        [selHolder addSubview:selCard];
        c.selectedBackgroundView = selHolder;
    }
    for (UIView *h in @[c.backgroundView, c.selectedBackgroundView]) {
        UIView *card = h.subviews.firstObject;
        card.frame = CGRectInset(CGRectMake(0, 0, MAX(h.bounds.size.width, 1), MAX(h.bounds.size.height, 1)), 0, 3);
    }
}
// 页面顶栏：左返回（二级页）、中间标题（可带副标题）、右 ✕。
static UIButton *WCGPanelRoundButton(NSString *symbol, void (^handler)(void)) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithHandler:^(__unused UIAction *a) { if (handler) handler(); }]];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold];
    [b setImage:[UIImage systemImageNamed:symbol withConfiguration:cfg] forState:UIControlStateNormal];
    b.tintColor = [UIColor labelColor];
    b.layer.cornerRadius = 15;
    b.frame = CGRectMake(0, 0, 30, 30);
    UIVisualEffect *bg = WCGLiquidGlassEffect();   // r6：✕ / 返回按钮也用液态玻璃
    if (bg) {
        UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:bg];
        gv.frame = b.bounds;
        gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        gv.userInteractionEnabled = NO;
        gv.layer.cornerRadius = 15;
        [b insertSubview:gv atIndex:0];
        dispatch_async(dispatch_get_main_queue(), ^{ if (b.imageView) [b bringSubviewToFront:b.imageView]; });
    } else {
        b.backgroundColor = WCGPanelDyn([UIColor colorWithWhite:0 alpha:0.06], [UIColor colorWithWhite:1 alpha:0.14]);
    }
    return b;
}
static UIView *WCGPanelHeaderBar(UIViewController *vc, NSString *title, NSString *subtitle, BOOL showBack) {
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 340, 56)];
    bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UILabel *t = [[UILabel alloc] init];
    t.text = title;
    t.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    t.textAlignment = NSTextAlignmentCenter;
    t.tag = kWCGTagPanelBarTitle;
    [bar addSubview:t];
    if (subtitle.length) {
        UILabel *s = [[UILabel alloc] init];
        s.text = subtitle;
        s.font = [UIFont systemFontOfSize:11];
        s.textColor = [UIColor secondaryLabelColor];
        s.textAlignment = NSTextAlignmentCenter;
        s.tag = kWCGTagPanelBarSubtitle;
        [bar addSubview:s];
    }
    __weak UIViewController *weakVC = vc;
    UIButton *close = WCGPanelRoundButton(@"xmark", ^{
        UIViewController *owner = WCGPanelOwner(weakVC);
        [owner dismissViewControllerAnimated:YES completion:nil];
    });
    close.tag = kWCGTagPanelBarClose;
    [bar addSubview:close];
    if (showBack) {
        UIButton *back = WCGPanelRoundButton(@"chevron.left", ^{ [weakVC.navigationController popViewControllerAnimated:YES]; });
        back.tag = kWCGTagPanelBarBack;
        [bar addSubview:back];
    }
    return bar;
}
// r5：首页顶栏加自己的头像（tag 9405）：头像 + 右边两行左对齐文字，作为一个整体居中
static void WCGPanelHeaderAddAvatar(UIView *bar, UIImage *img) {
    if (!bar || !img) return;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    iv.layer.cornerRadius = MIN(WCGAvatarCornerRadius(), 20);
    iv.layer.cornerCurve = kCACornerCurveContinuous;
    iv.tag = kWCGTagPanelBarAvatar;
    [bar addSubview:iv];
    ((UILabel *)[bar viewWithTag:kWCGTagPanelBarTitle]).textAlignment = NSTextAlignmentLeft;
    ((UILabel *)[bar viewWithTag:kWCGTagPanelBarSubtitle]).textAlignment = NSTextAlignmentLeft;
}
static void WCGPanelLayoutHeaderBar(UIView *bar, CGFloat width) {
    bar.frame = CGRectMake(0, 0, width, 56);
    UILabel *t = (UILabel *)[bar viewWithTag:kWCGTagPanelBarTitle];
    UILabel *s = (UILabel *)[bar viewWithTag:kWCGTagPanelBarSubtitle];
    UIView *av = [bar viewWithTag:kWCGTagPanelBarAvatar];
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
    [bar viewWithTag:kWCGTagPanelBarClose].frame = CGRectMake(width - 16 - 30, 13, 30, 30);
    [bar viewWithTag:kWCGTagPanelBarBack].frame = CGRectMake(16, 13, 30, 30);
}
static UILabel *WCGPanelFooterLabel(NSString *text) {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.numberOfLines = 0;
    l.font = [UIFont systemFontOfSize:12];
    l.textColor = [UIColor secondaryLabelColor];
    return l;
}
static void WCGPanelLayoutFooter(UITableView *tv, UILabel *l) {
    if (!l) return;
    CGFloat w = tv.bounds.size.width;
    CGSize sz = [l sizeThatFits:CGSizeMake(w - 24, CGFLOAT_MAX)];
    CGFloat h = l.text.length ? ceil(sz.height) + 16 : 1;
    UIView *holder = tv.tableFooterView;
    if (!holder || holder.tag != kWCGTagPanelFooter) {
        holder = [[UIView alloc] init];
        holder.tag = kWCGTagPanelFooter;
        [holder addSubview:l];
    }
    if (fabs(holder.bounds.size.height - h) > 0.5 || fabs(holder.bounds.size.width - w) > 0.5 || tv.tableFooterView != holder) {
        holder.frame = CGRectMake(0, 0, w, h);
        l.frame = CGRectMake(12, 8, w - 24, h - 16);
        tv.tableFooterView = holder;
    }
}

// 二级页：设置页的子类，只显示一个分类，背景透明、行做成小卡片。
@interface WCGPanelPageController : WCGSettingsViewController
@property (nonatomic, assign) NSInteger wcgSectionIndex;
@property (nonatomic, assign) BOOL wcgLeave;   // 0.1-1：退群监控二级页
@property (nonatomic, strong) UIView *wcgHeaderBar;
@property (nonatomic, strong) UILabel *wcgFooterLabel;
@end
@implementation WCGPanelPageController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.wcgEmbedded = YES;
    self.wcgBgGradient = nil;
    self.wcgBgMilk = nil;
    [self.tableView removeFromSuperview];
    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    WCGPanelStyleTable(tv);
    tv.dataSource = self;
    tv.delegate = self;
    [self.view addSubview:tv];
    self.tableView = tv;
    self.view.backgroundColor = [UIColor clearColor];
    NSDictionary *sec = self.wcgLeave ? WCGLeaveSections().firstObject : [super wcgSections][self.wcgSectionIndex];
    self.wcgHeaderBar = WCGPanelHeaderBar(self, sec[@"h"], nil, YES);
    [self.view addSubview:self.wcgHeaderBar];
    self.wcgFooterLabel = WCGPanelFooterLabel(sec[@"f"]);
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    WCGPanelLayoutHeaderBar(self.wcgHeaderBar, b.size.width);
    self.tableView.frame = CGRectMake(12, 56, b.size.width - 24, b.size.height - 56);
    WCGPanelLayoutFooter(self.tableView, self.wcgFooterLabel);
}
- (NSArray<NSDictionary *> *)wcgSections {
    if (self.wcgLeave) return WCGLeaveSections();
    NSArray *all = [super wcgSections];
    if (self.wcgSectionIndex < 0 || self.wcgSectionIndex >= (NSInteger)all.count) return @[];
    return @[all[self.wcgSectionIndex]];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.isMovingToParentViewController) [self.tableView reloadData];   // 0.1-1：从退群监控二级页回来时摘要跟着变
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return nil; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s { return nil; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return [super tableView:tv heightForRowAtIndexPath:ip] + 6;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [super tableView:tv cellForRowAtIndexPath:ip];
    if ([c isKindOfClass:[WCGSettingCell class]]) {
        WCGPanelStyleCell((WCGSettingCell *)c);
        // 0.1-2k 第 4 项：悬浮面板子页每行也用微信设置同款方块图标（圆角方块、暗色调底、主色 SF 图标，WCGHomeTileStyle）
        NSString *sym = nil;
        @try { sym = [self wcgRowAt:ip][@"i"]; } @catch (__unused NSException *e) { sym = nil; }
        WCGSettingCellUseHomeTile((WCGSettingCell *)c, sym);
    }
    return c;
}
@end

// 首页：7 个分类，每行图标 + 名字 + 箭头。
@interface WCGPanelRootController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *wcgHeaderBar;
@property (nonatomic, strong) UILabel *wcgFooterLabel;
@property (nonatomic, strong) NSArray<NSDictionary *> *wcgSections;
@end
@implementation WCGPanelRootController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    WCGSettingsViewController *model = [[WCGSettingsViewController alloc] init];
    self.wcgSections = [model wcgSections];
    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    WCGPanelStyleTable(tv);
    tv.dataSource = self;
    tv.delegate = self;
    [self.view addSubview:tv];
    self.tableView = tv;
    NSString *nick = WCGSelfNickName();
    self.wcgHeaderBar = WCGPanelHeaderBar(self, nick.length ? nick : @"WCGlow",
        [NSString stringWithFormat:@"WCGlow · %@", kWCGPluginVersion], NO);   // 0.1-0：显示名改 WCGlow
    @try {
        NSString *usr = nil;
        WCGSelfHeadInfo(&usr, NULL);
        UIImage *av = WCGSelfAvatarImage(self, usr);
        WCGDiagLog([NSString stringWithFormat:@"panel avatar %@", av ? @"ok" : @"none"]);
        WCGPanelHeaderAddAvatar(self.wcgHeaderBar, av);
    } @catch (__unused NSException *e) {}
    [self.view addSubview:self.wcgHeaderBar];
    // 0.0-9：长按顶栏插件名 / 头像 → 诊断菜单
    WCGAttachDiagLongPress([self.wcgHeaderBar viewWithTag:kWCGTagPanelBarTitle]);
    WCGAttachDiagLongPress([self.wcgHeaderBar viewWithTag:kWCGTagPanelBarSubtitle]);
    WCGAttachDiagLongPress([self.wcgHeaderBar viewWithTag:kWCGTagPanelBarAvatar]);
    self.wcgFooterLabel = WCGPanelFooterLabel(@"所有设置即改即生效，无需重启微信");
    self.wcgFooterLabel.textAlignment = NSTextAlignmentCenter;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    WCGPanelLayoutHeaderBar(self.wcgHeaderBar, b.size.width);
    self.tableView.frame = CGRectMake(12, 56, b.size.width - 24, b.size.height - 56);
    WCGPanelLayoutFooter(self.tableView, self.wcgFooterLabel);
}
// 0.1-2i 第 4 项：分类图标跟着新 8 组（和微信设置里 WCGlow 首页同一套 SF 图标，见 WCGCategorySymbol）
+ (NSDictionary *)wcgCategoryIcon:(NSString *)name {
    return @{@"i": WCGCategorySymbol(name), @"c": WCGAccentColor()};
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.wcgSections.count; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip { return kWCGCellTopH + 6; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    WCGSettingCell *c = [tv dequeueReusableCellWithIdentifier:@"wcgPanelCat"];
    if (!c) c = [[WCGSettingCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"wcgPanelCat"];
    NSString *name = self.wcgSections[ip.row][@"h"];
    NSDictionary *icon = [[self class] wcgCategoryIcon:name];
    WCGSettingCellUseHomeTile(c, icon[@"i"]);   // 0.1-2k 第 4 项：分类行用微信设置同款方块图标（原 WCGSettingsTile 线条图标）
    c.titleLabel.text = name;
    c.slider.hidden = YES;
    c.badgeLabel.hidden = YES;
    c.detailLabel.hidden = YES;
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    WCGPanelStyleCell(c);
    [c setNeedsLayout];
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    WCGPanelPageController *page = [[WCGPanelPageController alloc] init];
    page.wcgSectionIndex = ip.row;
    [self.navigationController pushViewController:page animated:YES];
}
@end

// 卡片内推页动画：新页从右边滑进，旧页往左退 30% 并淡出（不露黑底）；
// 返回反过来，可以跟手。
@interface WCGPanelNavAnimator : NSObject <UIViewControllerAnimatedTransitioning>
@property (nonatomic, assign) BOOL push;
@end
@implementation WCGPanelNavAnimator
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
@interface WCGPanelController : UIViewController <UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning, UINavigationControllerDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *wcgDim;
@property (nonatomic, strong) UIView *wcgShadow;
@property (nonatomic, strong) UIView *wcgCard;
@property (nonatomic, strong) UIVisualEffectView *wcgGlass;   // r6：iOS 26 液态玻璃本体，放在卡片外面（不被裁）
@property (nonatomic, strong) UINavigationController *wcgNav;
@property (nonatomic, strong) UIPercentDrivenInteractiveTransition *wcgInteractive;
@property (nonatomic, assign) BOOL wcgPresenting;
@property (nonatomic, strong) UISelectionFeedbackGenerator *wcgBackTick;
@property (nonatomic, assign) BOOL wcgBackPastLine;
@end
static UIViewController *WCGPanelOwner(UIViewController *vc) {
    for (UIViewController *p = vc; p; p = p.parentViewController) {
        if ([p isKindOfClass:[WCGPanelController class]]) return p;
    }
    return nil;
}
@implementation WCGPanelController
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
    self.wcgDim = [[UIView alloc] initWithFrame:self.view.bounds];
    self.wcgDim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.wcgDim.backgroundColor = WCGPanelDyn([UIColor colorWithWhite:0 alpha:0.18], [UIColor colorWithWhite:0 alpha:0.35]);
    [self.wcgDim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(wcgClose)]];
    [self.view addSubview:self.wcgDim];
    // 阴影单独一层（卡片要裁圆角，裁了就没阴影）。
    self.wcgShadow = [[UIView alloc] init];
    self.wcgShadow.userInteractionEnabled = NO;
    self.wcgShadow.layer.shadowColor = [UIColor blackColor].CGColor;
    self.wcgShadow.layer.shadowOpacity = 0.22;
    self.wcgShadow.layer.shadowRadius = 24;
    self.wcgShadow.layer.shadowOffset = CGSizeMake(0, 10);
    [self.view addSubview:self.wcgShadow];
    // 卡片：圆角裁切容器（液态玻璃自己不认 layer 圆角，必须外面裁）。
    self.wcgCard = [[UIView alloc] init];
    self.wcgCard.layer.cornerRadius = 30;
    self.wcgCard.layer.cornerCurve = kCACornerCurveContinuous;
    self.wcgCard.clipsToBounds = YES;
    self.wcgCard.layer.borderWidth = 0.8;
    self.wcgCard.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
    [self.view addSubview:self.wcgCard];
    UIVisualEffect *glass = WCGLiquidGlassEffect();
    if (glass) {
        // r6：真液态玻璃。玻璃视图自己做圆角，不放进裁切容器、不加白边/白底/高光，边缘折射和高光才出得来。
        // 卡片只负责裁内容（表格滚动不出圆角），本身透明。
        self.wcgShadow.layer.shadowOpacity = 0.12;
        self.wcgCard.layer.borderWidth = 0;
        UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:glass];
        gv.userInteractionEnabled = NO;
        gv.layer.cornerRadius = 30;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        [self.view insertSubview:gv belowSubview:self.wcgCard];
        self.wcgGlass = gv;
    }
    UIVisualEffectView *bg = glass ? nil : [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
    if (bg) {
    bg.frame = self.wcgCard.bounds;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    bg.userInteractionEnabled = NO;
    // 淡淡一层底色 + 顶部高光，聊天背景花的时候字也看得清。
    UIView *tint = [[UIView alloc] initWithFrame:bg.bounds];
    tint.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tint.backgroundColor = WCGPanelDyn([UIColor colorWithWhite:1 alpha:0.28], [UIColor colorWithWhite:0 alpha:0.22]);
    CAGradientLayer *sheen = [CAGradientLayer layer];
    sheen.colors = @[(__bridge id)[UIColor colorWithWhite:1 alpha:0.22].CGColor, (__bridge id)[UIColor colorWithWhite:1 alpha:0].CGColor];
    sheen.startPoint = CGPointMake(0.5, 0);
    sheen.endPoint = CGPointMake(0.5, 0.3);
    sheen.frame = CGRectMake(0, 0, 2000, 2000);
    [tint.layer addSublayer:sheen];
    [bg.contentView addSubview:tint];
    [self.wcgCard addSubview:bg];
    }

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[[WCGPanelRootController alloc] init]];
    [nav setNavigationBarHidden:YES animated:NO];
    nav.delegate = self;
    nav.view.backgroundColor = [UIColor clearColor];
    nav.interactivePopGestureRecognizer.enabled = NO;
    [self addChildViewController:nav];
    nav.view.frame = self.wcgCard.bounds;
    nav.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.wcgCard addSubview:nav.view];
    [nav didMoveToParentViewController:self];
    self.wcgNav = nav;
    // 面板上任意位置右滑返回。
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(wcgBackPan:)];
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
    self.wcgCard.bounds = CGRectMake(0, 0, w, h);
    self.wcgCard.center = c;
    self.wcgShadow.bounds = self.wcgCard.bounds;
    self.wcgShadow.center = c;
    self.wcgShadow.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.wcgShadow.bounds cornerRadius:30].CGPath;
    if (self.wcgGlass && CGAffineTransformIsIdentity(self.wcgCard.transform)) {
        self.wcgGlass.bounds = self.wcgCard.bounds;
        self.wcgGlass.center = c;
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev];
    if (self.wcgGlass) return;
    self.wcgCard.layer.borderColor = [UIColor colorWithWhite:1 alpha:self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.22 : 0.45].CGColor;
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    // 长按加号前键盘开着的，关面板后弹回来（面板盖在聊天页上，聊天页不会再走 viewDidAppear）。
    if (gWCGRestoreKeyboard) {
        gWCGRestoreKeyboard = NO;
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                UITextView *tv = WCGFindChatInputTextView();
                if (tv) [tv becomeFirstResponder];
            } @catch (__unused NSException *e) {}
        });
    }
}
- (void)wcgClose { [self dismissViewControllerAnimated:YES completion:nil]; }

// 右滑返回
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    if (self.wcgNav.viewControllers.count < 2) return NO;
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
- (void)wcgBackPan:(UIPanGestureRecognizer *)pan {
    CGFloat w = MAX(pan.view.bounds.size.width, 1);
    CGFloat p = MIN(MAX([pan translationInView:pan.view].x / w, 0), 1);
    switch (pan.state) {
        case UIGestureRecognizerStateBegan: {
            // 0.0-4：右滑返回的振动——开始轻震，划过返回线再轻点一下，松手返回成功再震一下。
            UIImpactFeedbackGenerator *imp = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [imp impactOccurred];
            self.wcgBackTick = [UISelectionFeedbackGenerator new];
            [self.wcgBackTick prepare];
            self.wcgBackPastLine = NO;
            self.wcgInteractive = [[UIPercentDrivenInteractiveTransition alloc] init];
            [self.wcgNav popViewControllerAnimated:YES];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            [self.wcgInteractive updateInteractiveTransition:p];
            BOOL past = p > 0.35;
            if (past != self.wcgBackPastLine) {
                self.wcgBackPastLine = past;
                [self.wcgBackTick selectionChanged];
                [self.wcgBackTick prepare];
            }
            break;
        }
        case UIGestureRecognizerStateEnded: {
            CGFloat vx = [pan velocityInView:pan.view].x;
            if (p > 0.35 || vx > 600) {
                [self.wcgInteractive finishInteractiveTransition];
                UIImpactFeedbackGenerator *imp = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft];
                [imp impactOccurred];
            }
            else [self.wcgInteractive cancelInteractiveTransition];
            self.wcgInteractive = nil;
            break;
        }
        default:
            [self.wcgInteractive cancelInteractiveTransition];
            self.wcgInteractive = nil;
            break;
    }
}
- (id<UIViewControllerAnimatedTransitioning>)navigationController:(UINavigationController *)nc animationControllerForOperation:(UINavigationControllerOperation)op fromViewController:(UIViewController *)fromVC toViewController:(UIViewController *)toVC {
    if (op == UINavigationControllerOperationNone) return nil;
    WCGPanelNavAnimator *a = [WCGPanelNavAnimator new];
    a.push = (op == UINavigationControllerOperationPush);
    return a;
}
- (id<UIViewControllerInteractiveTransitioning>)navigationController:(UINavigationController *)nc interactionControllerForAnimationController:(id<UIViewControllerAnimatedTransitioning>)ac {
    return self.wcgInteractive;
}

// 面板弹出 / 收起
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForPresentedController:(UIViewController *)p presentingController:(UIViewController *)pc sourceController:(UIViewController *)s {
    self.wcgPresenting = YES; return self;
}
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForDismissedController:(UIViewController *)d {
    self.wcgPresenting = NO; return self;
}
- (NSTimeInterval)transitionDuration:(id<UIViewControllerContextTransitioning>)ctx { return self.wcgPresenting ? 0.5 : 0.28; }
- (void)animateTransition:(id<UIViewControllerContextTransitioning>)ctx {
    UIView *container = [ctx containerView];
    NSMutableArray *parts = [NSMutableArray arrayWithObjects:self.wcgCard, self.wcgShadow, nil];
    if (self.wcgGlass) [parts addObject:self.wcgGlass];
    if (self.wcgPresenting) {
        self.view.frame = container.bounds;
        [container addSubview:self.view];
        [self.view layoutIfNeeded];
        self.wcgDim.alpha = 0;
        for (UIView *v in parts) { v.alpha = 0; v.transform = CGAffineTransformMakeScale(0.88, 0.88); }
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.4 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self.wcgDim.alpha = 1;
            for (UIView *v in parts) { v.alpha = 1; v.transform = CGAffineTransformIdentity; }
        } completion:^(__unused BOOL f) { [ctx completeTransition:![ctx transitionWasCancelled]]; }];
    } else {
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            self.wcgDim.alpha = 0;
            for (UIView *v in parts) { v.alpha = 0; v.transform = CGAffineTransformMakeScale(0.9, 0.9); }
        } completion:^(__unused BOOL f) {
            [self.view removeFromSuperview];
            [ctx completeTransition:![ctx transitionWasCancelled]];
        }];
    }
}
@end
// ---------- 0.0-9：微信设置里进来的新样式设置页（参照「微信辣椒」）----------
// 分组卡片列表：左边 36pt 圆角方块（浅色底 + 主色 SF 图标）、标题、一行灰色摘要、箭头；点进去是该组原来的行（同一份行表 / 键 / tag / 值）。
// 长按加号的悬浮面板不变（WCGPushSettingsPage）；这里是 WCGOpenSettingsHome（push 到微信设置的导航里）。
// 搜索：首页搜索框有字时，直接按旧的筛选逻辑显示命中的行（开关 / 滑杆就地可用）。
typedef NS_ENUM(NSInteger, WCGSettingsMode) { WCGSettingsModeLegacy = 0, WCGSettingsModeHome = 1, WCGSettingsModePage = 2, WCGSettingsModeLeave = 3 };   // 0.1-1：3 = 退群监控二级页
static UIColor *WCGHomeAccent(void) {   // 辣椒红主色（深浅色同一个，图标用）
    return [UIColor colorWithRed:0.93 green:0.33 blue:0.29 alpha:1];
}
static UIColor *WCGHomeIconBg(void) {   // 图标方块底：浅色淡桃色，深色暗红褐
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithRed:0.29 green:0.15 blue:0.14 alpha:1]
                                                                 : [UIColor colorWithRed:1.0 green:0.92 blue:0.90 alpha:1];
    }];
}
// 0.1-2i 第 4 项：方块图标（首页分组行和子页每一行共用）：圆角方块 36pt / 9pt（深色暗红褐、浅色淡桃色底），中间主色 SF 图标 17pt medium
static void WCGHomeTileStyle(UIView *bg, UIImageView *icon) {
    bg.layer.cornerRadius = kWCGHomeTileR;
    bg.layer.cornerCurve = kCACornerCurveContinuous;
    bg.backgroundColor = WCGHomeIconBg();
    bg.userInteractionEnabled = NO;
    icon.contentMode = UIViewContentModeCenter;
    icon.tintColor = WCGHomeAccent();
}
static UIImage *WCGHomeTileGlyph(NSString *symbol) {
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:kWCGHomeTileGlyph weight:UIImageSymbolWeightMedium];
    return [UIImage systemImageNamed:symbol withConfiguration:cfg] ?: [UIImage systemImageNamed:@"gearshape" withConfiguration:cfg];
}
// 子页的一行换成方块图标（原来的线条图标 iconView 清空；cell 布局按 wcgTileBg 让出 36pt）
static void WCGSettingCellUseHomeTile(WCGSettingCell *c, NSString *symbol) {
    if (!c.wcgTileBg) {
        UIView *bg = [UIView new];
        UIImageView *ic = [UIImageView new];
        WCGHomeTileStyle(bg, ic);
        [bg addSubview:ic];
        [c.contentView addSubview:bg];
        c.wcgTileBg = bg;
        c.wcgTileIcon = ic;
        c.separatorInset = UIEdgeInsetsMake(0, kWCGHomeTextX, 0, 0);
    }
    c.wcgTileBg.hidden = NO;
    c.wcgTileIcon.image = WCGHomeTileGlyph(symbol.length ? symbol : @"gearshape");
    c.iconView.image = nil;
    [c setNeedsLayout];
}
// 首页分组：组名 + 每行（对应行表里的组名、SF 图标、摘要）
static NSArray<NSDictionary *> *WCGHomeGroups(void) {
    static NSArray *g = nil;
    if (!g) g = @[   // 0.1-2i 第 4 项：跟行表的 8 组一致（图标 WCGCategorySymbol）
        @{@"h": @"界面", @"rows": @[
            @{@"sec": @"外观与玻璃", @"s": @"液态玻璃、新消息玻璃、头像圆角、长按菜单外观"},
            @{@"sec": @"聊天页", @"s": @"气泡、输入栏、模糊、光标"},
            @{@"sec": @"首页与底栏", @"s": @"置顶折叠、分割线"},
        ]},
        @{@"h": @"功能", @"rows": @[
            @{@"sec": @"搜索面板", @"s": @"搜索按钮、查找面板、面板圆角与动画、表情搜索"},
            @{@"sec": @"群聊工具", @"s": @"退群监控、原群名"},
            @{@"sec": @"消息功能", @"s": @"防撤回、引用定位、拖动排序、截图、隐藏菜单按钮、小丑"},
            @{@"sec": @"手势", @"s": @"左右滑消息、长按 / 左滑加号、输入框滑动、边缘返回"},
        ]},
        @{@"h": @"其他", @"rows": @[
            @{@"sec": @"关于", @"s": @"版本"},   // 0.1-2k
        ]},
    ];
    return g;
}
static NSInteger WCGSectionIndexNamed(NSString *name) {
    NSArray *all = WCGSettingsSections();
    for (NSUInteger i = 0; i < all.count; i++) if ([all[i][@"h"] isEqualToString:name]) return (NSInteger)i;
    return -1;
}
@interface WCGHomeCell : UITableViewCell
@property (nonatomic, strong) UIView *iconBg;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *subtitle;
@end
@implementation WCGHomeCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid])) {
        _iconBg = [UIView new];
        _icon = [UIImageView new];
        WCGHomeTileStyle(_iconBg, _icon);   // 0.1-2i：和子页每行同一个方块图标样式
        [self.contentView addSubview:_iconBg];
        [_iconBg addSubview:_icon];
        _title = [UILabel new];
        _title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
        [self.contentView addSubview:_title];
        _subtitle = [UILabel new];
        _subtitle.font = [UIFont systemFontOfSize:12.5];
        _subtitle.textColor = [UIColor secondaryLabelColor];
        _subtitle.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_subtitle];
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        self.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        self.separatorInset = UIEdgeInsetsMake(0, 64, 0, 0);
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    _iconBg.frame = CGRectMake(16, (h - kWCGHomeTileS) / 2.0, kWCGHomeTileS, kWCGHomeTileS);
    _icon.frame = _iconBg.bounds;
    CGFloat tx = kWCGHomeTextX, tw = MAX(w - tx - 8, 40);
    _title.frame = CGRectMake(tx, h / 2.0 - 20, tw, 21);
    _subtitle.frame = CGRectMake(tx, h / 2.0 + 2, tw, 17);
}
@end

// 首页 / 子页都是设置页的子类（wcgMode 区分），行表、开关处理、滑杆、选择弹窗全部沿用。
@interface WCGStyledSettingsController : WCGSettingsViewController
@property (nonatomic, assign) NSInteger wcgMode;          // WCGSettingsMode
@property (nonatomic, assign) NSInteger wcgSectionIndex;  // 子页：显示哪一组
@end
@implementation WCGStyledSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    UITableView *tv = self.tableView;
    // 底色：系统分组底（深浅色自动）
    self.wcgBgGradient = nil;
    self.wcgBgMilk = nil;
    UIView *bg = [UIView new];
    bg.backgroundColor = [UIColor systemGroupedBackgroundColor];
    tv.backgroundView = bg;
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    tv.tableFooterView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 1, 16)];
    if (@available(iOS 15.0, *)) tv.sectionHeaderTopPadding = 6;
    if (self.wcgMode == WCGSettingsModeHome) {
        self.title = @"WCGlow";
        UILabel *tl = [UILabel new];
        tl.text = @"WCGlow";
        tl.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        [tl sizeToFit];
        // 0.1-2k 第 3 项：微信设置里 WCGlow 标题不再挂诊断长按（唯一入口：悬浮面板顶部插件名）
        self.navigationItem.titleView = tl;
        // 头部只留搜索框 + 一行版本
        UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, 70)];
        header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        UITextField *sf = self.wcgSearchField;
        [sf removeFromSuperview];
        sf.frame = CGRectMake(20, 10, header.bounds.size.width - 40, 36);
        sf.backgroundColor = [UIColor tertiarySystemFillColor];
        [header addSubview:sf];
        UILabel *ver = [[UILabel alloc] initWithFrame:CGRectMake(0, 50, header.bounds.size.width, 16)];
        ver.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        ver.text = [NSString stringWithFormat:@"WCGlow · %@ · 即改即生效", kWCGPluginVersion];   // 0.1-0：显示名改 WCGlow
        ver.font = [UIFont systemFontOfSize:12];
        ver.textColor = [UIColor secondaryLabelColor];
        ver.textAlignment = NSTextAlignmentCenter;
        // 0.1-2k 第 3 项：版本行不再挂诊断长按
        [header addSubview:ver];
        tv.tableHeaderView = header;
    } else if (self.wcgMode == WCGSettingsModeLeave) {
        self.title = @"退群监控";
        self.navigationItem.title = self.title;
        tv.tableHeaderView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 1, 8)];
        if (!self.navigationController.viewControllers.count || self.navigationController.viewControllers.firstObject == self)
            self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"关闭" style:UIBarButtonItemStylePlain target:self action:@selector(wcgCloseLeave)];
    } else {
        NSArray *all = WCGSettingsSections();
        self.title = (self.wcgSectionIndex >= 0 && self.wcgSectionIndex < (NSInteger)all.count) ? all[self.wcgSectionIndex][@"h"] : @"";
        self.navigationItem.title = self.title;
        tv.tableHeaderView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 1, 8)];
    }
}
- (BOOL)wcgHomeList { return self.wcgMode == WCGSettingsModeHome && !self.wcgFilter.length; }
- (void)wcgCloseLeave { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSArray<NSDictionary *> *)wcgSections {
    if (self.wcgMode == WCGSettingsModeLeave) return WCGLeaveSections();   // 0.1-1
    if (self.wcgMode == WCGSettingsModePage) {
        NSArray *all = WCGSettingsSections();
        if (self.wcgSectionIndex < 0 || self.wcgSectionIndex >= (NSInteger)all.count) return @[];
        return WCGSettingsVisible(@[all[self.wcgSectionIndex]]);   // 0.1-2e：vis 行
    }
    return [super wcgSections];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv {
    return [self wcgHomeList] ? (NSInteger)WCGHomeGroups().count : [super numberOfSectionsInTableView:tv];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return [self wcgHomeList] ? (NSInteger)[WCGHomeGroups()[s][@"rows"] count] : [super tableView:tv numberOfRowsInSection:s];
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if ([self wcgHomeList]) return WCGHomeGroups()[s][@"h"];
    if (self.wcgMode == WCGSettingsModePage || self.wcgMode == WCGSettingsModeLeave) return nil;   // 子页导航栏已有组名
    return [super tableView:tv titleForHeaderInSection:s];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return [self wcgHomeList] ? nil : [super tableView:tv titleForFooterInSection:s];
}
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return [self wcgHomeList] ? 64 : [super tableView:tv heightForRowAtIndexPath:ip];
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if ([self wcgHomeList]) {
        WCGHomeCell *c = [tv dequeueReusableCellWithIdentifier:@"wcgGlowHome"];
        if (!c) c = [[WCGHomeCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"wcgGlowHome"];
        NSDictionary *r = WCGHomeGroups()[ip.section][@"rows"][ip.row];
        c.icon.image = WCGHomeTileGlyph(WCGCategorySymbol(r[@"sec"]));
        c.title.text = r[@"sec"];
        c.subtitle.text = r[@"s"];
        return c;
    }
    UITableViewCell *c = [super tableView:tv cellForRowAtIndexPath:ip];
    c.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];   // 分组卡片底（原来是半透明白，配渐变底用）
    if ([c isKindOfClass:[WCGSettingCell class]]) {   // 0.1-2i 第 4 项：子页 / 退群页 / 搜索结果每行都用首页同款方块图标
        NSString *sym = nil;
        @try { sym = [self wcgRowAt:ip][@"i"]; } @catch (__unused NSException *e) { sym = nil; }
        WCGSettingCellUseHomeTile((WCGSettingCell *)c, sym);
    }
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (![self wcgHomeList]) { [super tableView:tv didSelectRowAtIndexPath:ip]; return; }
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSInteger idx = WCGSectionIndexNamed(WCGHomeGroups()[ip.section][@"rows"][ip.row][@"sec"]);
    if (idx < 0) return;
    WCGStyledSettingsController *page = [WCGStyledSettingsController new];
    page.wcgMode = WCGSettingsModePage;
    page.wcgSectionIndex = idx;
    [self.navigationController pushViewController:page animated:YES];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (self.wcgMode == WCGSettingsModePage || self.wcgMode == WCGSettingsModeLeave) [self.tableView reloadData];   // 回到子页时数值跟着变
}
@end
// 0.0-9：微信设置里的入口：push 新样式首页（1 秒内只推一次，sel 和 didSelect 两条路去重）
static void WCGOpenSettingsHome(UIViewController *fromVC) {
    UINavigationController *nav = fromVC.navigationController;
    if (!nav) { WCGPushSettingsPage(fromVC); return; }   // 拿不到导航就退回悬浮面板
    if ([nav.topViewController isKindOfClass:[WCGStyledSettingsController class]]) return;
    static NSTimeInterval lastPush = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - lastPush < 1.0) return;
    lastPush = now;
    WCGStyledSettingsController *home = [WCGStyledSettingsController new];
    home.wcgMode = WCGSettingsModeHome;
    home.hidesBottomBarWhenPushed = YES;
    [nav pushViewController:home animated:YES];
    WCGDiagLog(@"settings home push");
}
void WCGPushSettingsPage(UIViewController *fromVC) {
    // 0.0-3：两个入口（长按加号、设置里的神秘入口）都改成弹液态玻璃悬浮面板。
    if (!fromVC) return;
    UIViewController *top = fromVC.navigationController ?: fromVC;
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:[WCGPanelController class]]) return;
    static NSTimeInterval lastPush = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - lastPush < 1.0) return;
    lastPush = now;
    [top presentViewController:[[WCGPanelController alloc] init] animated:YES completion:nil];
}

// ================= 0.1-2k 第 6 项：双指长按任意处打开插件设置面板（开关 tag 67，键 WCGlowTwoFingerPanel，默认关）=================
// 开着时给 app 的每个窗口（键盘 / 文字效果窗口除外）装一个 UILongPressGestureRecognizer：2 指、0.6 秒、允许移动 12pt；
// cancelsTouchesInView = NO、delaysTouchesBegan/Ended = NO、和别的手势同时识别（单指点按 / 滑动 / 捏合照常），所以不抢微信的触摸。
// 触发：轻震 → WCGPushSettingsPage（和长按 + 同一个面板，它自己去重：面板已经开着 / 1 秒内不重复）。窗口变 key / 变可见时补装（通知，不钩方法）；
// 关掉开关把装过的拿掉。诊断 `two finger panel install n=` / `two finger panel fire top=`。
static char kWCGTwoFingerKey;   // 窗口上：我们的手势
@interface WCGTwoFingerTarget : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onLP:(UILongPressGestureRecognizer *)g;
@end
static UIViewController *WCGTwoFingerTopVC(UIWindow *w) {
    UIViewController *top = w.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}
@implementation WCGTwoFingerTarget
+ (instancetype)shared { static WCGTwoFingerTarget *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [WCGTwoFingerTarget new]; }); return s; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (!WCGTwoFingerPanelEnabled()) return NO;
    UIViewController *top = WCGTwoFingerTopVC((UIWindow *)g.view);
    return top && ![top isKindOfClass:[WCGPanelController class]];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (void)onLP:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || !WCGTwoFingerPanelEnabled()) return;
    UIWindow *w = [g.view isKindOfClass:[UIWindow class]] ? (UIWindow *)g.view : g.view.window;
    UIViewController *top = WCGTwoFingerTopVC(w);
    if (!top || [top isKindOfClass:[WCGPanelController class]]) return;
    WCGHapticTick();
    WCGDiagLog([NSString stringWithFormat:@"two finger panel fire top=%@", NSStringFromClass([top class])]);
    @try { WCGPushSettingsPage(top); } @catch (NSException *e) { WCGDiagLog([NSString stringWithFormat:@"two finger panel EXC %@", e.reason]); }
}
@end
// 0.1-4m-c 第 1b 项：只装在 app 的主窗口上（诊断：每次长按消息都装到新的 MMMenuWindow 上 ×3）。主窗口 = app 代理的 window；
//   拿不到时 = 普通层级、有根控制器、类名不带 Menu / Keyboard / TextEffects、不是 _ 开头的那个。同一个窗口只装一次（关联对象）。
static UIWindow *WCGTwoFingerMainWindow(void) {
    UIWindow *w = nil;
    @try {
        id<UIApplicationDelegate> d = [UIApplication sharedApplication].delegate;
        if ([d respondsToSelector:@selector(window)]) w = [d window];
    } @catch (__unused NSException *e) { w = nil; }
    return [w isKindOfClass:[UIWindow class]] ? w : nil;
}
static BOOL WCGTwoFingerWindowOK(UIWindow *w) {
    if (![w isKindOfClass:[UIWindow class]]) return NO;
    UIWindow *main = WCGTwoFingerMainWindow();
    if (main) return w == main;
    NSString *cn = NSStringFromClass([w class]);
    if ([cn containsString:@"Keyboard"] || [cn containsString:@"TextEffects"] || [cn containsString:@"Menu"] || [cn hasPrefix:@"_"]) return NO;
    return w.windowLevel == UIWindowLevelNormal && w.rootViewController != nil;
}
static NSArray<UIWindow *> *WCGTwoFingerWindows(void) {
    NSMutableArray *ws = [NSMutableArray array];
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (![ws containsObject:w]) [ws addObject:w];
    }
    return ws;
}
static BOOL WCGTwoFingerInstall(UIWindow *w) {
    if (!WCGTwoFingerWindowOK(w) || objc_getAssociatedObject(w, &kWCGTwoFingerKey)) return NO;
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[WCGTwoFingerTarget shared] action:@selector(onLP:)];
    lp.numberOfTouchesRequired = 2;
    lp.minimumPressDuration = 0.6;
    lp.allowableMovement = 12;
    lp.cancelsTouchesInView = NO;
    lp.delaysTouchesBegan = NO;
    lp.delaysTouchesEnded = NO;
    lp.delegate = [WCGTwoFingerTarget shared];
    [w addGestureRecognizer:lp];
    objc_setAssociatedObject(w, &kWCGTwoFingerKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}
void WCGTwoFingerRefresh(void) {
    BOOL on = WCGTwoFingerPanelEnabled();
    int n = 0, rm = 0;
    for (UIWindow *w in WCGTwoFingerWindows()) {
        UIGestureRecognizer *g = objc_getAssociatedObject(w, &kWCGTwoFingerKey);
        if (on && g && !WCGTwoFingerWindowOK(w)) { [w removeGestureRecognizer:g]; objc_setAssociatedObject(w, &kWCGTwoFingerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); rm++; continue; }   // 0.1-4m-c：不是主窗口的拿掉
        if (on) { if (WCGTwoFingerInstall(w)) n++; }
        else if (g) { [w removeGestureRecognizer:g]; objc_setAssociatedObject(w, &kWCGTwoFingerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); rm++; }
    }
    if (n || rm) WCGDiagLog([NSString stringWithFormat:@"two finger panel install n=%d removed=%d on=%d", n, rm, on]);
}
void WCGTwoFingerSetup(void) {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    void (^blk)(NSNotification *) = ^(NSNotification *n) {
        if (!WCGTwoFingerPanelEnabled()) return;
        UIWindow *w = [n.object isKindOfClass:[UIWindow class]] ? n.object : nil;
        if (w && WCGTwoFingerInstall(w)) WCGDiagLog([NSString stringWithFormat:@"two finger panel install n=1 win=%@", NSStringFromClass([w class])]);
    };
    [nc addObserverForName:UIWindowDidBecomeKeyNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:blk];
    [nc addObserverForName:UIWindowDidBecomeVisibleNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:blk];
    [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *n) { if (WCGTwoFingerPanelEnabled()) WCGTwoFingerRefresh(); }];
}

// ---------- 设置页 v16：只有一行「消息复用」，点进去是二级页 ----------
// v15 的教训：工厂 normalCellForSel 传的 sel 点了没反应，接线不可靠。
// v16 改成：设置页只放一行「消息复用」（带箭头），点按由
// WCTableViewManager 的 tableView:didSelectRowAtIndexPath: hook 接住，
// 推二级页 WCGSettingsViewController；复用开关和隐藏菜单按钮都收在二级页里，
// 隐藏用 UIAlertController 输入框（点二级页里「隐藏菜单按钮」那一行弹出来）。
// 做法：hook reloadTableData，%orig 建好表之后，追加一个「插件设置」分组，
// 每次先删掉已有的再重新加，保证状态每次都是最新的，不会重复加。

%hook NewSettingViewController
- (void)reloadTableData {
    %orig;
    @try {
        id mgr = [self valueForKey:@"m_tableViewMgr"];
        if (!mgr) { WCGHookLog(@"settings: tableViewMgr NOT FOUND"); return; }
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
        WCGHookLog([NSString stringWithFormat:@"settings: sections=%lu found=%d removed=%d", (unsigned long)sections.count, found, removed]);
        if (!found || removed) {
            // v45：入口改名「神秘入口」，右侧不再是「已开启/已关闭」，改成插件版本号。
            id cellMgr = [%c(WCTableViewNormalCellManager) normalCellForSel:@selector(onWCGSettingsEdit:) target:self title:@"WCGlow" rightValue:kWCGPluginVersion accessoryType:1];
            id sec = [%c(WCTableViewSectionManager) sectionWithHeader:@"插件设置"];
            [sec addCell:cellMgr];
            // v12：放顶部（insertSection:At:0），没有这个方法才回退到追加到底部。
            if ([mgr respondsToSelector:@selector(insertSection:At:)]) {
                [mgr insertSection:sec At:0];
                WCGHookLog(@"settings: reuse switch row added at top");
            } else {
                [mgr addSection:sec];
                WCGHookLog(@"settings: reuse switch row added");
            }
            [mgr reloadTableView];
        }
    } @catch (NSException *e) {
        WCGHookLog([NSString stringWithFormat:@"settings EXCEPTION: %@", e]);
    }
}

// 二级页入口：点「消息复用」那一行，推二级设置页。
// 注意：工厂的 sel 不一定会被调到（v15 的隐藏行点了没反应），
// 真正的点按由下面 WCTableViewManager 的 didSelectRow hook 接住，
// 这里留着是防重复触发的另一条路，去重在 WCGPushSettingsPage 里做。
- (void)onWCGSettingsEdit:(id)sender {
    @try { WCGOpenSettingsHome(self); } @catch (__unused NSException *e) {}   // 0.0-8 A8；0.0-9 新样式页
}
%end

// 在 view 树里找文字等于 text 的 UILabel（用来认出「消息复用」那一行）。

// ---------- 设置页点按：v15 的教训 ----------
// 工厂 normalCellForSel 传的 sel（onWCGSettingsEdit:）点了没反应，
// 说明这条路的接线不可靠。点按的真正入口是 WCTableViewManager 的
// tableView:didSelectRowAtIndexPath:，这里直接 hook 它：
// 认出标题是「消息复用」的那一行就推二级设置页，其他行原样放行。
// （sel 那条路如果也触发了，去重在 WCGPushSettingsPage 里做。）
%hook WCTableViewManager
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL isMine = NO;
    @try {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        isMine = cell && WCGViewHasLabelText(cell, @"WCGlow");   // 0.0-9：入口改名 WCGlow
    } @catch (__unused NSException *e) {}
    %orig;
    if (isMine) {
        @try {
            UIViewController *settingsVC = WCGFindSettingsVC();
            WCGOpenSettingsHome(settingsVC);   // 0.0-9：新样式页（长按加号仍是悬浮面板）
        } @catch (__unused NSException *e) {}
    }
}
%end
static BOOL WCGViewHasLabelText(UIView *view, NSString *text) {
    if (!view) return NO;
    if ([view isKindOfClass:[UILabel class]] && [((UILabel *)view).text isEqualToString:text]) return YES;
    for (UIView *sub in view.subviews) {
        if (WCGViewHasLabelText(sub, text)) return YES;
    }
    return NO;
}
// 0.0-7 r2：诊断用，所有开关当前状态（tag=值）
NSString *WCGSwitchStatesString(void) {
    // 0.0-8 B8：从行表取全部开关（按 tag 从小到大，格式还是「tag=值」，比以前多了 51/52/53）
    NSMutableArray *rows = [WCGAllSwitchRows() mutableCopy];   // 0.0-9：诊断组拿掉后 57 仍列出
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *x, NSDictionary *y) { return [x[@"tag"] compare:y[@"tag"]]; }];
    NSMutableString *out = [NSMutableString string];
    for (NSDictionary *r in rows) {
        BOOL (^on)(void) = r[@"on"];
        [out appendFormat:@"%@%@=%d", out.length ? @" " : @"", r[@"tag"], on() ? 1 : 0];
    }
    return out;
}

// 0.1-1：消息组「退群监控」一行 → 二级页。悬浮面板里推面板子页，别处推新样式页（拿不到导航就套一个导航弹出来）
@interface WCGSettingsViewController (WCGLeavePage)
- (void)wcgOpenLeavePage;
- (void)wcgShowAbout;
@end
@implementation WCGSettingsViewController (WCGLeavePage)
// 0.1-2k 第 3 项：「关于」组只剩版本（不再提示诊断入口；诊断菜单行删了）
- (void)wcgShowAbout { WCGDiagAlert(self, @"WCGlow", [NSString stringWithFormat:@"版本 %@", kWCGPluginVersion]); }
- (void)wcgOpenLeavePage {
    UINavigationController *nav = self.navigationController;
    if ([self isKindOfClass:[WCGPanelPageController class]] && nav) {
        WCGPanelPageController *p = [WCGPanelPageController new];
        p.wcgLeave = YES;
        [nav pushViewController:p animated:YES];
        return;
    }
    WCGStyledSettingsController *p = [WCGStyledSettingsController new];
    p.wcgMode = WCGSettingsModeLeave;
    if (nav) { [nav pushViewController:p animated:YES]; return; }
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:p];
    [self presentViewController:n animated:YES completion:nil];
}
@end

// ================= 0.1-4b 第 3 项：设置子页「加号菜单项目」 =================
// 列出读到过的加号菜单项（WCGlowPlusMenuOrder，第一次在聊天里点加号读微信面板后存；新项追加在后面），
// 拖右边把柄排顺序（表格一直在编辑模式、只排序不删除），每行右边开关 = 在菜单里显示 / 隐藏（WCGlowPlusMenuHidden）。改了马上存，下次弹菜单生效。
// 还没读到过：空表 + 提示「先在聊天里点一次加号」。
@interface WCGPlusItemsController : UITableViewController
@property (nonatomic, strong) NSMutableArray<NSString *> *order;
@property (nonatomic, strong) NSMutableSet<NSString *> *hidden;
@property (nonatomic, strong) UIVisualEffectView *wcgGlass;
@end
@implementation WCGPlusItemsController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"加号菜单项目";
    self.order = [WCGPlusMenuSavedOrder() mutableCopy] ?: [NSMutableArray array];
    self.hidden = [WCGPlusMenuHiddenSet() mutableCopy] ?: [NSMutableSet set];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"c"];
    // 0.1-4c：液态玻璃底（iOS 26 UIGlassEffect，旧系统模糊），行透明 + 淡色，分隔线淡，字跟浅深色
    self.view.backgroundColor = [UIColor clearColor];
    self.tableView.backgroundColor = [UIColor clearColor];
    UIVisualEffectView *g = WCGMakeGlassView(UIBlurEffectStyleSystemMaterial);
    g.contentView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0 alpha:0.18] : [UIColor colorWithWhite:1 alpha:0.14]; }];
    self.wcgGlass = g;
    self.tableView.separatorColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.10] : [UIColor colorWithWhite:0 alpha:0.10]; }];
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 58, 0, 0);
    self.tableView.editing = YES;
    self.tableView.allowsSelectionDuringEditing = NO;
    [self wcgEmptyState];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // 0.1-4c：自己弹出的导航不垫白底。0.1-4e：只动「我们自己弹出、根就是这一页」的导航；推进别人的导航（微信设置 / 悬浮面板）时外层一概不碰
    UINavigationController *nav = self.navigationController;
    if (nav && nav.viewControllers.firstObject == self && nav.presentingViewController) nav.view.backgroundColor = [UIColor clearColor];
}
- (void)wcgEmptyState {
    UIView *bg = [[UIView alloc] initWithFrame:self.tableView.bounds];
    bg.backgroundColor = [UIColor clearColor];
    self.wcgGlass.frame = bg.bounds;
    self.wcgGlass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [bg addSubview:self.wcgGlass];
    self.tableView.backgroundView = bg;
    if (self.order.count) return;
    UILabel *l = [UILabel new];
    l.text = @"先在聊天里点一次加号\n读到微信的功能面板后这里会列出全部项目";
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    l.textColor = [UIColor secondaryLabelColor];
    l.font = [UIFont systemFontOfSize:15];
    l.frame = bg.bounds;
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [bg addSubview:l];
}
- (void)wcgSave { WCGPlusMenuSaveOrder(self.order, self.hidden); }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.order.count; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s { return self.order.count ? @"拖右边的把柄调整顺序；关掉开关 = 不在加号菜单里显示。微信新增的项目会自动加在最后。" : nil; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"c" forIndexPath:ip];
    NSString *t = self.order[(NSUInteger)ip.row];
    c.textLabel.text = t;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    if (@available(iOS 14.0, *)) {   // 0.1-4c：行 = 透明底 + 很淡的一层（玻璃透出来）
        UIBackgroundConfiguration *bc = [UIBackgroundConfiguration clearConfiguration];
        bc.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.06] : [UIColor colorWithWhite:1 alpha:0.30]; }];
        c.backgroundConfiguration = bc;
    }
    c.imageView.image = WCGPlusMenuSymbol(t, 17);
    c.imageView.contentMode = UIViewContentModeCenter;
    UISwitch *sw = [c.editingAccessoryView isKindOfClass:[UISwitch class]] ? (UISwitch *)c.editingAccessoryView : nil;
    if (!sw) { sw = [UISwitch new]; [sw addTarget:self action:@selector(wcgFlip:) forControlEvents:UIControlEventValueChanged]; c.editingAccessoryView = sw; }
    sw.on = ![self.hidden containsObject:t];
    sw.accessibilityLabel = t;
    c.textLabel.textColor = sw.on ? [UIColor labelColor] : [UIColor secondaryLabelColor];
    c.imageView.tintColor = c.textLabel.textColor;
    return c;
}
- (void)wcgFlip:(UISwitch *)sw {
    NSString *t = sw.accessibilityLabel;
    if (!t.length) return;
    if (sw.on) [self.hidden removeObject:t]; else [self.hidden addObject:t];
    [self wcgSave];
    NSUInteger i = [self.order indexOfObject:t];
    if (i != NSNotFound) {
        UITableViewCell *c = [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)i inSection:0]];
        c.textLabel.textColor = sw.on ? [UIColor labelColor] : [UIColor secondaryLabelColor];
        c.imageView.tintColor = c.textLabel.textColor;
    }
}
- (UITableViewCellEditingStyle)tableView:(UITableView *)tv editingStyleForRowAtIndexPath:(NSIndexPath *)ip { return UITableViewCellEditingStyleNone; }
- (BOOL)tableView:(UITableView *)tv shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)ip { return NO; }
- (BOOL)tableView:(UITableView *)tv canMoveRowAtIndexPath:(NSIndexPath *)ip { return YES; }
- (void)tableView:(UITableView *)tv moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    if (from.row == to.row) return;
    NSString *t = self.order[(NSUInteger)from.row];
    [self.order removeObjectAtIndex:(NSUInteger)from.row];
    [self.order insertObject:t atIndex:(NSUInteger)to.row];
    [self wcgSave];
}
@end
@interface WCGSettingsViewController (WCGPlusItems)
- (void)wcgOpenPlusMenuItems;
@end
@implementation WCGSettingsViewController (WCGPlusItems)
- (void)wcgOpenPlusMenuItems {
    WCGPlusItemsController *p = [WCGPlusItemsController new];
    UINavigationController *nav = self.navigationController;
    if (nav) { [nav pushViewController:p animated:YES]; return; }
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:p];
    p.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:n action:@selector(wcgDismissSelf)];
    [self presentViewController:n animated:YES completion:nil];
}
@end
@interface UINavigationController (WCGPlusItemsDismiss)
- (void)wcgDismissSelf;
@end
@implementation UINavigationController (WCGPlusItemsDismiss)
- (void)wcgDismissSelf { [self dismissViewControllerAnimated:YES completion:nil]; }
@end
