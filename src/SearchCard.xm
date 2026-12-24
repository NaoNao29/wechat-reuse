// WCGlow · SearchCard
// 卡片子页 WCGSearchCardHost 的实现（成员消息、聊天页顶带、刷新节流）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 WCG.h。

#import "WCG.h"

char kWCGNoteTextKey, kWCGNoteItemKey;
@implementation WCGSearchCardHost
- (instancetype)init { if ((self = [super init])) { self.hidesBottomBarWhenPushed = YES; } return self; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.navigationItem.hidesBackButton = YES;
    UIImageView *bd = [[UIImageView alloc] initWithImage:self.backdrop];
    bd.frame = self.view.bounds; bd.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    bd.userInteractionEnabled = YES; bd.tag = kWCGTagCardChatSnap;
    [self.view addSubview:bd];
    UIView *dim = [[UIView alloc] initWithFrame:self.view.bounds];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.22]; dim.tag = kWCGTagCardDim;
    [self.view addSubview:dim];
    // r22：卡片自带一层不透明底（同一张聊天截图 + 同样的暗层，按屏幕位置对齐，静止时和下面完全一样），跟着卡片右滑移动：
    // 右滑 / 返回时下面垫的上一页不会从半透明的玻璃里透出来
    if (!self.plain) {
        UIView *cb = [[UIView alloc] initWithFrame:CGRectZero];
        cb.tag = kWCGTagCardOwnBack; cb.userInteractionEnabled = NO; cb.clipsToBounds = YES;
        cb.layer.cornerCurve = kCACornerCurveContinuous;
        cb.backgroundColor = [UIColor systemBackgroundColor];
        UIImageView *cbi = [[UIImageView alloc] initWithImage:self.backdrop];
        cbi.userInteractionEnabled = NO;
        [cb addSubview:cbi];
        UIView *cbd = [[UIView alloc] initWithFrame:CGRectZero];
        cbd.userInteractionEnabled = NO;
        cbd.backgroundColor = [UIColor colorWithWhite:0 alpha:0.22];
        [cb addSubview:cbd];
        [self.view addSubview:cb];
        self.cardBack = cb;
    }
    UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:WCGSearchPanelGlassEffect()];
    WCGSearchPanelGlassApply(bg);   // r26：和主面板同一套
    bg.userInteractionEnabled = NO; bg.clipsToBounds = YES; bg.tag = kWCGTagCardGlass;
    bg.layer.cornerCurve = kCACornerCurveContinuous;
    [self.view addSubview:bg]; self.bg = bg;
    UIView *content = [[UIView alloc] initWithFrame:CGRectZero];
    content.clipsToBounds = YES; content.tag = kWCGTagCardContent;
    content.layer.cornerCurve = kCACornerCurveContinuous;
    content.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    [self.view addSubview:content]; self.content = content;
    if (self.inner) {
        [self addChildViewController:self.inner];
        self.inner.view.frame = content.bounds;
        self.inner.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [content addSubview:self.inner.view];
        [self.inner didMoveToParentViewController:self];
    }
    self.backBtn = WCGSearchGlassButton(@"chevron.left", kWCGTagCardBackBtn);
    [self.backBtn addTarget:self action:@selector(back) forControlEvents:UIControlEventTouchUpInside];
    self.closeBtn = WCGSearchGlassButton(@"xmark", kWCGTagCardCloseBtn);
    [self.closeBtn addTarget:self action:@selector(closeAll) forControlEvents:UIControlEventTouchUpInside];
    UILabel *tl = [UILabel new];
    tl.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    tl.textColor = [UIColor labelColor]; tl.textAlignment = NSTextAlignmentCenter; tl.tag = kWCGTagCardTitle;
    self.titleLabel = tl;
    self.titleGlass = WCGSearchGlassCapsule();   // r16：标题后面也垫玻璃胶囊
    self.rightGlass = WCGSearchGlassCapsule();
    self.rightBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.rightBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.rightBtn.tintColor = [UIColor labelColor]; self.rightBtn.tag = kWCGTagCardRight;
    [self.rightBtn addTarget:self action:@selector(right) forControlEvents:UIControlEventTouchUpInside];
    self.leftGlass = WCGSearchGlassCapsule();
    self.leftBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.leftBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.leftBtn.tintColor = [UIColor labelColor]; self.leftBtn.tag = kWCGTagCardLeft;
    [self.leftBtn addTarget:self action:@selector(left) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *x in @[self.titleGlass, tl, self.rightGlass, self.rightBtn, self.leftGlass, self.leftBtn, self.backBtn, self.closeBtn]) [self.view addSubview:x];
    if (!self.plain) WCGSearchSwipeInstall(self.view);   // r17：面板右滑返回（开关默认关，关着时手势不接触摸）
    [self refresh];
}
- (NSString *)title { return self.inner.title; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.layoutAt = CACurrentMediaTime();   // 0.0-8 B2：布局后 0.3 秒内 refresh 逐帧
    if (self.swiping) return;   // r17：右滑跟手时不重写 frame（会把平移抵消掉）
    CGRect P = WCGSearchSheetPanelRect(self.view);
    CGFloat R = WCGSearchSheetRadius();
    WCGSetFrameIfNeeded(self.bg, P);
    if (fabs(self.bg.layer.cornerRadius - R) > 0.1) self.bg.layer.cornerRadius = R;
    UIView *cb = self.cardBack;
    if (cb) {
        WCGSetFrameIfNeeded(cb, P);
        if (fabs(cb.layer.cornerRadius - R) > 0.1) cb.layer.cornerRadius = R;
        CGRect bf = CGRectOffset(self.view.bounds, -P.origin.x, -P.origin.y);
        for (UIView *x in cb.subviews) WCGSetFrameIfNeeded(x, bf);
    }
    CGFloat barH = 68;   // r15：顶栏按钮 48 点，上下各 10
    BOOL embedChat = [self isEmbedChat];
    // r22：套进来的聊天页铺满整张卡片（顶栏那一截不再是玻璃底的灰条，只留浮着的玻璃按钮），四角都圆
    CGRect cf = embedChat ? P : CGRectMake(P.origin.x, P.origin.y + barH, P.size.width, P.size.height - barH);
    WCGSetFrameIfNeeded(self.content, cf);
    if (fabs(self.content.layer.cornerRadius - R) > 0.1) self.content.layer.cornerRadius = R;
    CACornerMask cm = embedChat ? (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner) : (kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner);
    if (self.content.layer.maskedCorners != cm) self.content.layer.maskedCorners = cm;
    [self fitInner];
    [self chatTopClear];   // r22
    [self layoutBar];
    if (!self.plain && ![self isEmbedChat]) [self memberNav];   // r20：成员消息列表的胶囊和表格上沿在第一次显示前就排好
    if (!CGSizeEqualToSize(self.content.bounds.size, self.subBgLayoutSize)) { self.subBgLayoutSize = self.content.bounds.size; self.subBgDirty = YES; }   // r26：布局真变了，下一次 refresh 再跑一遍底色统一
}
// r15：子页顶部空一大截：微信还按「状态栏 + 导航栏」留位置（日志 safe top=106、内容从 98 点开始）。
// 1) 安全区抵消成 0；2) 还空着的，量出第一层内容的最上沿，把整页往上收（卡片裁掉上面空的部分）。
- (void)fitInner {
    UIViewController *inr = self.inner;
    if (!inr || !inr.isViewLoaded) return;
    UIView *iv = inr.view;
    UIEdgeInsets add = inr.additionalSafeAreaInsets;
    CGFloat natural = iv.safeAreaInsets.top - add.top;
    if (fabs(add.top + natural) > 0.5) { add.top = -natural; inr.additionalSafeAreaInsets = add; }
    CGSize cs = self.content.bounds.size;
    if (self.noteCut > 0) {
        // r22：笔记 Flutter 模式 B：顶部 98 点那条（透明）收到卡片上沿外，只留 8 点
        CGFloat up = MAX(0, self.noteCut - 8);
        CGRect nw = CGRectMake(0, -up, cs.width, cs.height + up);
        if (!WCGRectNear(iv.frame, nw)) iv.frame = nw;
        return;
    }
    CGFloat gap = 0, minY = 9999;
    for (UIView *sv in iv.subviews) {
        if (sv.hidden || sv.alpha < 0.01 || sv.bounds.size.width < cs.width * 0.6 || sv.bounds.size.height < 20) continue;
        minY = MIN(minY, sv.frame.origin.y);
    }
    if (minY < 9999 && minY > 4 && minY < 160) gap = minY;
    else if (minY <= 4) gap = 0;
    else gap = self.topGap;
    // r17：顶部空白锁住：第一次量到直接用；之后要连续 3 次都差 2 点以上才改（微信布局来回跳时不跟着抖）
    if (!self.gapSet) {
        self.gapSet = YES;
        if (fabs(gap - self.topGap) > 0.5) {
            self.topGap = gap;
            WCGDiagLog([NSString stringWithFormat:@"search sub page gap %.0f safe=%.0f", gap, iv.safeAreaInsets.top]);
        }
    } else if (fabs(gap - self.topGap) > 2) {
        if (self.gapCandN > 0 && fabs(gap - self.gapCand) <= 2) self.gapCandN++;
        else { self.gapCand = gap; self.gapCandN = 1; }
        if (self.gapCandN >= 3) {
            if (self.jitterN++ < 8) WCGDiagLog([NSString stringWithFormat:@"search sub jitter gap %.0f -> %.0f (held 3 ticks) %@", self.topGap, gap, NSStringFromClass([inr class])]);
            self.topGap = gap; self.gapCandN = 0;
        }
    } else self.gapCandN = 0;
    CGRect want = CGRectMake(0, -self.topGap, cs.width, cs.height + self.topGap);
    if (!WCGRectNear(iv.frame, want)) iv.frame = want;
}
- (void)layoutBar {
    CGRect P = WCGSearchSheetPanelRect(self.view);
    // r15：三个控件 48 点高，两侧 16 点，同一条中线
    CGFloat midY = P.origin.y + 34, B = 48, M = 16;
    if (self.swiping) return;   // r17：右滑跟手时不重写 frame
    WCGSetFrameIfNeeded(self.backBtn, CGRectMake(P.origin.x + M, midY - B / 2.0, B, B));
    WCGSetFrameIfNeeded(self.leftBtn, self.backBtn.frame);
    // r17：✕ 每一层都在；微信右上角有按钮时，做成 ✕ 左边的玻璃圆按钮（只有文字时是胶囊）
    CGRect xf = CGRectMake(CGRectGetMaxX(P) - M - B, midY - B / 2.0, B, B);
    WCGSetFrameIfNeeded(self.closeBtn, xf);
    CGFloat rw = 0;
    if (!self.rightBtn.hidden) {
        BOOL textOnly = [self.rightBtn titleForState:UIControlStateNormal].length > 0 && ![self.rightBtn imageForState:UIControlStateNormal];
        if (textOnly) { CGSize s = [self.rightBtn sizeThatFits:CGSizeMake(160, B)]; rw = MAX(64, MIN(140, s.width + 32)); }
        else rw = B;
        WCGSetFrameIfNeeded(self.rightBtn, CGRectMake(xf.origin.x - 12 - rw, midY - B / 2.0, rw, B));
        WCGSetFrameIfNeeded(self.rightGlass, self.rightBtn.frame);
        if (fabs(self.rightGlass.layer.cornerRadius - B / 2.0) > 0.1) self.rightGlass.layer.cornerRadius = B / 2.0;
    }
    if (self.rightGlass.hidden != self.rightBtn.hidden) self.rightGlass.hidden = self.rightBtn.hidden;
    if (!self.leftBtn.hidden) {
        CGSize s = [self.leftBtn sizeThatFits:CGSizeMake(160, B)];
        CGFloat lw = MAX(64, MIN(120, s.width + 32));
        WCGSetFrameIfNeeded(self.leftBtn, CGRectMake(P.origin.x + M, midY - B / 2.0, lw, B));
        WCGSetFrameIfNeeded(self.leftGlass, self.leftBtn.frame);
        if (fabs(self.leftGlass.layer.cornerRadius - B / 2.0) > 0.1) self.leftGlass.layer.cornerRadius = B / 2.0;
    }
    if (self.leftGlass.hidden != self.leftBtn.hidden) self.leftGlass.hidden = self.leftBtn.hidden;
    if (self.backBtn.hidden != !self.leftBtn.hidden) self.backBtn.hidden = !self.leftBtn.hidden;
    CGFloat rightSide = self.rightBtn.hidden ? B : B + 12 + rw;
    CGFloat side = MAX(rightSide, self.leftBtn.hidden ? B : self.leftBtn.frame.size.width) + M + 12;
    WCGSetFrameIfNeeded(self.titleLabel, CGRectMake(P.origin.x + side, midY - 14, P.size.width - side * 2, 28));
    // r16：标题胶囊：48 点高、和 ‹ ✕ 同一中线，宽 = 文字 + 32，左右离两边按钮至少 12 点
    NSString *tt = self.titleLabel.text;
    if (tt.length) {
        CGFloat avail = MAX(48, P.size.width - side * 2);
        CGFloat tw = [tt sizeWithAttributes:@{NSFontAttributeName: self.titleLabel.font}].width;
        CGFloat gw = MIN(avail, ceil(tw) + 32);
        CGRect gf = CGRectMake(CGRectGetMidX(P) - gw / 2.0, midY - B / 2.0, gw, B);
        if (!CGRectEqualToRect(self.titleGlass.frame, gf)) { self.titleGlass.frame = gf; self.titleGlass.layer.cornerRadius = B / 2.0; }
        CGRect lf = CGRectInset(gf, 14, 0); lf.origin.y = midY - 14; lf.size.height = 28;
        WCGSetFrameIfNeeded(self.titleLabel, lf);
        if (!self.titleLabel.adjustsFontSizeToFitWidth) { self.titleLabel.adjustsFontSizeToFitWidth = YES; self.titleLabel.minimumScaleFactor = 0.8; }
    }
    if (self.titleGlass.hidden != (tt.length == 0)) self.titleGlass.hidden = tt.length == 0;
}
// r17：更深子页里微信自己画的导航栏（‹ 标题 ⋯）：藏起来，标题进我们的标题胶囊，右边按钮进玻璃圆按钮
- (void)hideNativeBar {
    UIViewController *inr = self.inner;
    UIView *iv = inr.view;
    if (!iv || self.plain || !self.deep) return;   // 只管更深的子页（第一层功能子页没有微信自己的导航栏，日期页的月份条不能动）
    UIView *fn = self.fakeNav;
    if (fn && fn.superview) { if (!fn.hidden) fn.hidden = YES; return; }
    if ([inr isKindOfClass:[UINavigationController class]]) {
        UINavigationController *n2 = (UINavigationController *)inr;
        if (!n2.navigationBarHidden) [n2 setNavigationBarHidden:YES animated:NO];
    }
    // 前 2 秒每帧找，之后每 30 帧找一次
    self.navScanN++;
    if (self.navScanned && CACurrentMediaTime() - self.appearAt > 2.0 && (self.navScanN % 30)) return;
    self.navScanned = YES;
    CGFloat W = iv.bounds.size.width;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[iv, @0]];
    int gd = 0;
    UIView *found = nil;
    while (st.count && gd++ < 400 && !found) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR17) continue;
        if (x != iv && !x.hidden && x.bounds.size.width >= W * 0.8 && x.bounds.size.height >= 30 && x.bounds.size.height <= 110 && ![x isKindOfClass:[UIScrollView class]] && ![x isKindOfClass:[UILabel class]]) {
            CGRect r = [x convertRect:x.bounds toView:iv];
            NSString *cn = NSStringFromClass([x class]);
            BOOL named = [x isKindOfClass:[UINavigationBar class]] || [cn rangeOfString:@"NavigationBar" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                         [cn rangeOfString:@"NavBar" options:NSCaseInsensitiveSearch].location != NSNotFound || [cn rangeOfString:@"TitleBar" options:NSCaseInsensitiveSearch].location != NSNotFound;
            if (r.origin.y < 140 && CGRectGetMaxY(r) > 0) {
                BOOL hasField = NO, leftBtn = NO; UILabel *mid = nil;
                NSMutableArray *s2 = [NSMutableArray arrayWithObject:x]; int g2 = 0;
                while (s2.count && g2++ < 60) {
                    UIView *y = s2.lastObject; [s2 removeLastObject];
                    if ([y isKindOfClass:[UITextField class]] || [y isKindOfClass:[UIScrollView class]]) { hasField = YES; break; }
                    if (y != x && !y.hidden) {
                        CGRect yr = [y convertRect:y.bounds toView:x];
                        if ([y isKindOfClass:[UIButton class]] && yr.origin.x < 70) leftBtn = YES;
                        if ([y isKindOfClass:[UILabel class]] && ((UILabel *)y).text.length && fabs(CGRectGetMidX(yr) - x.bounds.size.width / 2.0) < 40) mid = (UILabel *)y;
                    }
                    [s2 addObjectsFromArray:y.subviews];
                }
                if (!hasField && (named || (leftBtn && mid))) {
                    found = x;
                    self.fakeTitle = mid.text;
                    UIButton *rb = nil;
                    NSMutableArray *s3 = [NSMutableArray arrayWithObject:x]; int g3 = 0;
                    while (s3.count && g3++ < 60) {
                        UIView *y = s3.lastObject; [s3 removeLastObject];
                        [s3 addObjectsFromArray:y.subviews];
                        if (![y isKindOfClass:[UIButton class]] || y.hidden) continue;
                        CGRect yr = [y convertRect:y.bounds toView:x];
                        if (yr.origin.x > x.bounds.size.width * 0.6 && (!rb || yr.origin.x > [rb convertRect:rb.bounds toView:x].origin.x)) rb = (UIButton *)y;
                    }
                    self.fakeRight = rb;
                    break;
                }
            }
        }
        if (d < 4) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    if (found) {
        self.fakeNav = found;
        found.hidden = YES;
        WCGDiagLog([NSString stringWithFormat:@"search sub nav hidden %@ in %@ title=%@ right=%d", NSStringFromClass([found class]), NSStringFromClass([inr class]), self.fakeTitle, self.fakeRight != nil]);
    }
}
// r20：成员消息列表（ChatRoomMemMsgListViewController）：不再找微信原生的搜索栏（r19 的实例变量扫描 / WCCustomNavigationBar 查找去掉），
// 卡片顶栏下面放我们自己的整行 48 点玻璃胶囊（卡片宽减左右各 10）：左边 32 点圆头像（取第一行 MMHeadImageView 的图，没有图就下次再读），
// 右边输入框「搜索 TA 说过的话」（放大镜、清除按钮、回车 = 搜索）。打字就筛选：
//  1) 优先：在页面控制器（及数据源、它们的普通对象实例变量）里找消息数组（个数 = 第 0 组行数的数组；没有就取最大的、元素能读出文字的数组），
//     原数组存成关联对象，实例变量换成筛选后的数组（同一个对象里同长度的平行数组按同样的下标一起筛），reloadData；
//     写进去后先直接问数据源行数，对不上就马上换回原数组、改走 2)。
//  2) 兜底：hook 这个表格代理类的 tableView:heightForRowAtIndexPath:，不匹配的行高度 0、单元格隐藏（行文字从单元格里的文字读出来缓存）。
// 关页面时换回原数组。表格上沿在第一次显示前就让到胶囊下面（viewDidLayoutSubviews 里做，不再等 45 帧）。
static char kWCGMemOrigKey;
// r22：r21 日志 ChatRoomMemMsgListViewController.m_arrMsg(__NSArrayM n=21 el=MainFrameCellData txt=0)：元素是 MainFrameCellData，
// r20/r21 的键（content/msgContent/text…）一个都读不到。改为：属性能响应就 KVC 读，否则按实例变量名（含下划线前缀）直接读对象类型的实例变量；
// 先读直接文字（m_nsContent / m_nsMessage / m_attrString / m_nsDetail / content / detail …），再进一层消息对象（m_msgWrap / msgWrap …）读 m_nsContent / m_nsPushContent。
// 群消息内容开头的「wxid_xxx:\n」去掉；看着像 XML 的（<msg / <?xml）先试别的键。
static NSString *gWCGMemTextVia = nil;   // 最近一次读到文字用的键（诊断）
static id WCGMemReadKey(id o, NSString *k) {
    if (!o || !k.length) return nil;
    id v = nil;
    if ([o respondsToSelector:NSSelectorFromString(k)]) {
        @try { v = [o valueForKey:k]; } @catch (__unused NSException *e) { v = nil; }
        if (v) return v;
    }
    Ivar iv = class_getInstanceVariable([o class], k.UTF8String);
    if (!iv) iv = class_getInstanceVariable([o class], [@"_" stringByAppendingString:k].UTF8String);
    if (!iv) return nil;
    const char *ty = ivar_getTypeEncoding(iv);
    if (!ty || ty[0] != '@') return nil;
    @try { v = object_getIvar(o, iv); } @catch (__unused NSException *e) { v = nil; }
    return v;
}
static NSString *WCGMemCleanText(NSString *t) {
    if (!t.length) return nil;
    NSRange r = [t rangeOfString:@":\n"];
    if (r.location != NSNotFound && r.location > 0 && r.location <= 64) {
        NSString *pre = [t substringToIndex:r.location];
        if ([pre rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location == NSNotFound) t = [t substringFromIndex:r.location + r.length];
    }
    return t.length ? t : nil;
}
static BOOL WCGMemLooksXML(NSString *t) {
    NSString *h = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [h hasPrefix:@"<msg"] || [h hasPrefix:@"<?xml"] || [h hasPrefix:@"<sysmsg"] || [h hasPrefix:@"<voipmsg"];
}
static NSString *WCGMemStr(id v) {
    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
    if ([v isKindOfClass:[NSAttributedString class]] && [(NSAttributedString *)v length]) return [(NSAttributedString *)v string];
    return nil;
}
// r23：设备上 MainFrameCellData 的文字在 _m_textForMessageLabel / _m_textForNameLabel（__NSCFString）。
// 按实例变量名直接读（object_getIvar，先带下划线、再不带），必须是 NSString / NSAttributedString（取 .string）；
// 读不到再试同名属性（响应选择器才 KVC，@try 包着）。via 返回用的名字。
static NSString *WCGMemLabelField(id o, NSString *name, NSString **via) {
    if (!o || !name.length) return nil;
    if ([o isKindOfClass:[NSString class]] || [o isKindOfClass:[UIView class]] || [o isKindOfClass:[NSNumber class]] || [o isKindOfClass:[NSArray class]] || [o isKindOfClass:[NSDictionary class]]) return nil;
    for (NSString *ivn in @[[@"_" stringByAppendingString:name], name]) {
        Ivar iv = class_getInstanceVariable([o class], ivn.UTF8String);
        if (!iv) continue;
        const char *ty = ivar_getTypeEncoding(iv);
        if (!ty || ty[0] != '@') continue;
        id v = nil;
        @try { v = object_getIvar(o, iv); } @catch (__unused NSException *e) { v = nil; }
        NSString *t = WCGMemStr(v);
        if (t.length) { if (via) *via = ivn; return t; }
    }
    if ([o respondsToSelector:NSSelectorFromString(name)]) {
        id v = nil;
        @try { v = [o valueForKey:name]; } @catch (__unused NSException *e) { v = nil; }
        NSString *t = WCGMemStr(v);
        if (t.length) { if (via) *via = [name stringByAppendingString:@"(kvc)"]; return t; }
    }
    return nil;
}
static NSString *WCGMemItemTextVia(id o, int depth, NSString **via) {
    if (!o || depth > 1) return nil;
    if ([o isKindOfClass:[NSString class]]) { if (via) *via = @"self"; return o; }
    if ([o isKindOfClass:[UIView class]] || [o isKindOfClass:[NSNumber class]] || [o isKindOfClass:[NSArray class]] || [o isKindOfClass:[NSDictionary class]]) return nil;
    if (depth == 0) {
        // r23：放最前面：消息文字，再名字
        for (NSString *k in @[@"m_textForMessageLabel", @"m_textForNameLabel"]) {
            NSString *lv = nil;
            NSString *t = WCGMemCleanText(WCGMemLabelField(o, k, &lv));
            if (t.length) { if (via) *via = lv ?: k; return t; }
        }
    }
    NSArray *direct = depth == 0 ? @[@"m_nsContent", @"m_nsMessage", @"m_attrString", @"m_nsDetail", @"content", @"detail", @"msgContent", @"text", @"summary"]
                                 : @[@"m_nsContent", @"m_nsPushContent", @"m_nsMessage", @"content", @"msgContent", @"text", @"summary"];
    NSString *xmlFallback = nil, *xmlVia = nil;
    for (NSString *k in direct) {
        NSString *t = WCGMemCleanText(WCGMemStr(WCGMemReadKey(o, k)));
        if (!t.length) continue;
        if (WCGMemLooksXML(t)) { if (!xmlFallback) { xmlFallback = t; xmlVia = k; } continue; }
        if (via) *via = k;
        return t;
    }
    if (depth == 0) for (NSString *k in @[@"m_msgWrap", @"msgWrap", @"m_wrap", @"wrap", @"messageWrap", @"m_oMsgWrap", @"message", @"msg", @"msgData"]) {
        id v = WCGMemReadKey(o, k);
        if (!v || [v isKindOfClass:[NSString class]]) continue;
        NSString *sub = nil;
        NSString *t = WCGMemItemTextVia(v, depth + 1, &sub);
        if (t.length) { if (via) *via = [NSString stringWithFormat:@"%@.%@", k, sub ?: @"?"]; return t; }
    }
    if (xmlFallback.length) { if (via) *via = [xmlVia stringByAppendingString:@"(xml)"]; return xmlFallback; }
    return nil;
}
static NSString *WCGMemItemText(id o, int depth) {
    NSString *via = nil;
    NSString *t = WCGMemItemTextVia(o, depth, &via);
    if (t.length && via) gWCGMemTextVia = via;
    return t;
}
// r23：筛选：消息文字或名字（_m_textForMessageLabel / _m_textForNameLabel）任一包含关键字（不分大小写）；
// 两个都读不到才用老键（WCGMemItemText）。via 返回读到文字用的键。
static BOOL WCGMemItemMatches(id o, NSString *q, NSString **via) {
    if (!q.length) return YES;
    NSString *mv = nil, *nv = nil;
    NSString *msg = WCGMemCleanText(WCGMemLabelField(o, @"m_textForMessageLabel", &mv));
    NSString *name = WCGMemLabelField(o, @"m_textForNameLabel", &nv);
    if (msg.length || name.length) {
        if (via) *via = msg.length ? mv : nv;
        if (msg.length && [msg rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
        if (name.length && [name rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) { if (via) *via = nv; return YES; }
        return NO;
    }
    NSString *ov = nil;
    NSString *t = WCGMemItemTextVia(o, 0, &ov);
    if (via) *via = ov;
    return t.length && [t rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound;
}
// 第一个元素的实例变量名和类（每次打开成员消息页记一次）
static NSString *WCGMemIvarDump(id o) {
    if (!o) return @"nil";
    NSMutableString *ms = [NSMutableString stringWithFormat:@"%@:", NSStringFromClass([o class])];
    int cnt = 0;
    for (Class k = [o class]; k && k != [NSObject class] && cnt < 60; k = class_getSuperclass(k)) {
        unsigned int n = 0;
        Ivar *list = class_copyIvarList(k, &n);
        for (unsigned int i = 0; i < n && cnt < 60; i++, cnt++) {
            const char *nm = ivar_getName(list[i]);
            const char *ty = ivar_getTypeEncoding(list[i]);
            NSString *vc = @"";
            if (ty && ty[0] == '@') {
                id v = nil;
                @try { v = object_getIvar(o, list[i]); } @catch (__unused NSException *e) { v = nil; }
                vc = v ? NSStringFromClass([v class]) : @"nil";
            } else vc = ty ? [NSString stringWithUTF8String:ty] : @"?";
            [ms appendFormat:@" %s=%@", nm ? nm : "?", vc];
        }
        if (list) free(list);
    }
    return ms;
}
static BOOL WCGMemArrayUsable(NSArray *a) {
    if (![a isKindOfClass:[NSArray class]] || !a.count) return NO;
    NSUInteger n = MIN((NSUInteger)8, a.count), ok = 0;
    for (NSUInteger i = 0; i < n; i++) {
        id o = a[i];
        if ([o isKindOfClass:[UIView class]]) return NO;
        if (WCGMemItemText(o, 0).length) ok++;
    }
    return ok > 0;
}
static void WCGMemObjectArrays(id owner, NSMutableArray *out) {
    // out 里放 @[owner, NSValue(Ivar), NSArray]
    for (Class k = [owner class]; k && k != [UIViewController class] && k != [NSObject class] && k != [UIResponder class]; k = class_getSuperclass(k)) {
        unsigned int n = 0;
        Ivar *list = class_copyIvarList(k, &n);
        for (unsigned int i = 0; i < n; i++) {
            const char *ty = ivar_getTypeEncoding(list[i]);
            if (!ty || ty[0] != '@') continue;
            id o = nil;
            @try { o = object_getIvar(owner, list[i]); } @catch (__unused NSException *e) { o = nil; }
            if ([o isKindOfClass:[NSArray class]]) [out addObject:@[owner, [NSValue valueWithPointer:list[i]], o]];
        }
        if (list) free(list);
    }
}
static NSArray *WCGMemPlainOwners(id top, UITableView *tbl) {
    NSMutableArray *owners = [NSMutableArray arrayWithObject:top];
    id ds = tbl.dataSource;
    if (ds && ds != top && ![ds isKindOfClass:[UIView class]]) [owners addObject:ds];
    // 再往下一层：页面控制器的普通对象实例变量（逻辑 / 数据源类），系统类不进
    for (Class k = [top class]; k && k != [UIViewController class] && k != [NSObject class]; k = class_getSuperclass(k)) {
        unsigned int n = 0;
        Ivar *list = class_copyIvarList(k, &n);
        for (unsigned int i = 0; i < n && owners.count < 24; i++) {
            const char *ty = ivar_getTypeEncoding(list[i]);
            if (!ty || ty[0] != '@') continue;
            id o = nil;
            @try { o = object_getIvar(top, list[i]); } @catch (__unused NSException *e) { o = nil; }
            if (!o || o == top || [owners containsObject:o]) continue;
            NSString *cn = NSStringFromClass([o class]);
            if ([o isKindOfClass:[UIView class]] || [o isKindOfClass:[UIViewController class]] || [o isKindOfClass:[NSArray class]] || [o isKindOfClass:[NSDictionary class]] ||
                [o isKindOfClass:[NSString class]] || [o isKindOfClass:[NSSet class]] || [cn hasPrefix:@"NS"] || [cn hasPrefix:@"UI"] || [cn hasPrefix:@"_"] || [cn hasPrefix:@"CA"] || [cn hasPrefix:@"__"] || [cn hasPrefix:@"OS_"]) continue;
            [owners addObject:o];
        }
        if (list) free(list);
    }
    return owners;
}
static NSString *WCGMemCellText(UITableViewCell *cl) {
    NSMutableString *ms = [NSMutableString string];
    NSMutableArray *st = [NSMutableArray arrayWithObject:cl.contentView ?: cl];
    int gd = 0;
    while (st.count && gd++ < 120) {
        UIView *x = st.lastObject; [st removeLastObject];
        NSString *t = nil;
        if ([x isKindOfClass:[UILabel class]]) t = ((UILabel *)x).text ?: ((UILabel *)x).attributedText.string;
        else if ([x isKindOfClass:[UITextView class]]) t = ((UITextView *)x).text;
        if (t.length) { [ms appendString:t]; [ms appendString:@"\n"]; }
        [st addObjectsFromArray:x.subviews];
    }
    if (cl.accessibilityLabel.length) [ms appendString:cl.accessibilityLabel];
    return ms;
}
static UIImage *WCGMemHeadImage(UIView *hv) {
    if (!hv) return nil;
    if ([hv isKindOfClass:[UIImageView class]] && ((UIImageView *)hv).image) return ((UIImageView *)hv).image;
    @try { if ([hv respondsToSelector:@selector(image)]) { id im = [hv valueForKey:@"image"]; if ([im isKindOfClass:[UIImage class]]) return im; } } @catch (__unused NSException *e) {}
    NSMutableArray *st = [NSMutableArray arrayWithObject:hv];
    int gd = 0;
    while (st.count && gd++ < 30) {
        UIView *x = st.lastObject; [st removeLastObject];
        if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image && x.bounds.size.width >= 16) return ((UIImageView *)x).image;
        if ([x isKindOfClass:[UIButton class]]) { UIImage *im = [(UIButton *)x imageForState:UIControlStateNormal] ?: [(UIButton *)x backgroundImageForState:UIControlStateNormal]; if (im) return im; }
        [st addObjectsFromArray:x.subviews];
    }
    id c = hv.layer.contents;
    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) return [UIImage imageWithCGImage:(__bridge CGImageRef)c];
    return nil;
}
// r21：头像图是不是空的（透明 / 没有像素）：缩到 8×8 画一遍，看有没有不透明的点
static BOOL WCGImageNonEmpty(UIImage *im) {
    if (![im isKindOfClass:[UIImage class]]) return NO;
    if (im.size.width < 4 || im.size.height < 4) return NO;
    CGImageRef cg = im.CGImage;
    if (!cg) return im.CIImage != nil;
    unsigned char px[8 * 8 * 4];
    memset(px, 0, sizeof(px));
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    if (!cs) return YES;
    CGContextRef ctx = CGBitmapContextCreate(px, 8, 8, 8, 8 * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) return YES;
    CGContextDrawImage(ctx, CGRectMake(0, 0, 8, 8), cg);
    CGContextRelease(ctx);
    int opaque = 0;
    for (int i = 0; i < 8 * 8; i++) if (px[i * 4 + 3] > 16) opaque++;
    return opaque >= 4;
}
static UIImage *WCGLayerImage(CALayer *ly, int depth) {
    if (!ly || depth > 2) return nil;
    id c = ly.contents;
    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) {
        UIImage *im = [UIImage imageWithCGImage:(__bridge CGImageRef)c];
        if (WCGImageNonEmpty(im)) return im;
    }
    for (CALayer *sl in ly.sublayers) {
        UIImage *im = WCGLayerImage(sl, depth + 1);
        if (im) return im;
    }
    return nil;
}
// r21：头像按顺序取：① MMHeadImageView 里 UIImageView 子视图的图（非空）② 图层 contents（含 2 层子图层）③ 把头像视图截一张图
static UIImage *WCGMemHeadImageR21(UIView *hv, NSString **via) {
    if (!hv) return nil;
    NSMutableArray *st = [NSMutableArray arrayWithObject:hv];
    int gd = 0;
    while (st.count && gd++ < 40) {
        UIView *x = st.lastObject; [st removeLastObject];
        if ([x isKindOfClass:[UIImageView class]] && !x.hidden && x.alpha > 0.01) {
            UIImage *im = ((UIImageView *)x).image;
            if (WCGImageNonEmpty(im) && x.bounds.size.width >= 12) { if (via) *via = @"imageview"; return im; }
        }
        [st addObjectsFromArray:x.subviews];
    }
    UIImage *li = WCGLayerImage(hv.layer, 0);
    if (li) { if (via) *via = @"layer"; return li; }
    if (hv.window && hv.bounds.size.width >= 12 && hv.bounds.size.height >= 12) {
        UIImage *snap = nil;
        @try {
            UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:hv.bounds.size];
            snap = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
                [hv drawViewHierarchyInRect:hv.bounds afterScreenUpdates:NO];
            }];
        } @catch (__unused NSException *e) { snap = nil; }
        if (WCGImageNonEmpty(snap)) { if (via) *via = @"snapshot"; return snap; }
    }
    // r20 的老办法（image 属性 / 按钮图）兜底，同样要非空
    UIImage *old = WCGMemHeadImage(hv);
    if (WCGImageNonEmpty(old)) { if (via) *via = @"legacy"; return old; }
    return nil;
}
static UIView *WCGSearchFindAvatarIn(UIView *root) {
    if (!root) return nil;
    Class hc = NSClassFromString(@"MMHeadImageView");
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int gd = 0;
    UIView *sq = nil;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR17) continue;
        if ((hc && [x isKindOfClass:hc]) || [NSStringFromClass([x class]) containsString:@"HeadImage"]) return x;
        CGSize z = x.bounds.size;
        if (!sq && x != root && [x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image && z.width >= 20 && z.width <= 64 && fabs(z.width - z.height) <= 4) sq = x;
        if (d < 5) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return sq;
}
// 0.1-2k 第 2 项：导出给聊天页「…」头像用：root 里的头像视图（MMHeadImageView / 方形图）和它已经画好的图（同 r21 取法）
UIView *WCGHeadViewIn(UIView *root) { return WCGSearchFindAvatarIn(root); }
UIImage *WCGHeadViewImage(UIView *hv, NSString **via) { return WCGMemHeadImageR21(hv, via); }
// 默认头像（灰底白人影）判断：缩到 16×16，几乎没有彩色（每点 max−min 通道均值 < 10）且亮度标准差 < 60 → 当成占位图
BOOL WCGImageLooksPlaceholder(UIImage *im) {
    if (![im isKindOfClass:[UIImage class]] || !im.CGImage) return YES;
    unsigned char px[16 * 16 * 4];
    memset(px, 0, sizeof(px));
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    if (!cs) return NO;
    CGContextRef ctx = CGBitmapContextCreate(px, 16, 16, 8, 16 * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) return NO;
    CGContextDrawImage(ctx, CGRectMake(0, 0, 16, 16), im.CGImage);
    CGContextRelease(ctx);
    double chroma = 0, sum = 0, sum2 = 0; int n = 0;
    for (int i = 0; i < 256; i++) {
        unsigned char *q = px + i * 4;
        if (q[3] < 16) continue;
        int mx = MAX(q[0], MAX(q[1], q[2])), mn = MIN(q[0], MIN(q[1], q[2]));
        double l = 0.299 * q[0] + 0.587 * q[1] + 0.114 * q[2];
        chroma += mx - mn; sum += l; sum2 += l * l; n++;
    }
    if (n < 16) return YES;
    chroma /= n;
    double mean = sum / n, sd = sqrt(MAX(0, sum2 / n - mean * mean));
    return chroma < 10 && sd < 60;
}
// 兜底路径：hook 表格代理类的 tableView:heightForRowAtIndexPath:
static __weak WCGSearchCardHost *gWCGMemFBHost = nil;
static NSMutableDictionary *gWCGMemHeightOrig = nil;   // 类名 -> 原实现（NSValue 指针）
static CGFloat WCGMemHeightHook(id self_, SEL cmd, UITableView *tv, NSIndexPath *ip) {
    WCGSearchCardHost *h = gWCGMemFBHost;
    if (h && tv == h.memberTable && h.memberQuery.length && [h.memberHiddenRows containsObject:ip]) return 0;
    IMP orig = NULL;
    for (Class k = object_getClass(self_); k && !orig; k = class_getSuperclass(k)) orig = (IMP)[gWCGMemHeightOrig[NSStringFromClass(k)] pointerValue];
    if (orig && orig != (IMP)&WCGMemHeightHook) return ((CGFloat (*)(id, SEL, UITableView *, NSIndexPath *))orig)(self_, cmd, tv, ip);
    return tv.rowHeight != 0 ? tv.rowHeight : 44;   // 没有原实现：表格自己的行高（含自动行高）
}
static BOOL WCGMemInstallHeightHook(UITableView *tbl) {
    id d = tbl.delegate;
    if (!d) return NO;
    if (!gWCGMemHeightOrig) gWCGMemHeightOrig = [NSMutableDictionary dictionary];
    Class cls = object_getClass(d);
    NSString *cn = NSStringFromClass(cls);
    if (gWCGMemHeightOrig[cn]) return YES;
    SEL sel = @selector(tableView:heightForRowAtIndexPath:);
    BOOL responded = [d respondsToSelector:sel];
    // 这个类自己实现了：直接换实现；继承来的：在这个类上加一个，原实现 = 父类的；都没有：加一个，再把代理重设一次让表格重新查询
    BOOL own = NO;
    unsigned int mc = 0;
    Method *ml = class_copyMethodList(cls, &mc);
    for (unsigned int i = 0; i < mc; i++) if (method_getName(ml[i]) == sel) { own = YES; gWCGMemHeightOrig[cn] = [NSValue valueWithPointer:(const void *)method_setImplementation(ml[i], (IMP)&WCGMemHeightHook)]; break; }
    if (ml) free(ml);
    if (!own) {
        Method sm = responded ? class_getInstanceMethod(class_getSuperclass(cls), sel) : NULL;
        IMP orig = sm ? method_getImplementation(sm) : NULL;
        if (!class_addMethod(cls, sel, (IMP)&WCGMemHeightHook, sm ? method_getTypeEncoding(sm) : "d@:@@")) return NO;
        gWCGMemHeightOrig[cn] = [NSValue valueWithPointer:(const void *)orig];
    }
    if (!responded) { tbl.delegate = nil; tbl.delegate = d; }
    return YES;
}
- (UITableView *)memberFindTable {
    UIViewController *inr = self.inner;
    UIViewController *top = [inr isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)inr topViewController] : inr;
    UITableView *tbl = nil;
    for (UIView *x in top.view.subviews) if ([x isKindOfClass:[UITableView class]]) { tbl = (UITableView *)x; break; }
    if (!tbl) for (UIView *x in inr.view.subviews) if ([x isKindOfClass:[UITableView class]]) { tbl = (UITableView *)x; break; }
    if (!tbl) {
        @try { id t = [top respondsToSelector:@selector(tableView)] ? [top valueForKey:@"tableView"] : nil; if ([t isKindOfClass:[UITableView class]]) tbl = t; } @catch (__unused NSException *e) {}
    }
    return tbl;
}
- (void)memberScanData {
    self.memberScanned = YES;
    UIViewController *inr = self.inner;
    UIViewController *top = [inr isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)inr topViewController] : inr;
    UITableView *tbl = self.memberTable;
    NSInteger rows = -1;
    @try { if (tbl.dataSource && tbl.numberOfSections > 0) rows = [tbl.dataSource tableView:tbl numberOfRowsInSection:0]; } @catch (__unused NSException *e) { rows = -1; }
    self.memberScanRows = rows;
    NSMutableArray *cands = [NSMutableArray array];
    NSMutableArray *owners = [NSMutableArray array];
    @try {
        [owners addObjectsFromArray:WCGMemPlainOwners(top, tbl)];
        // r21：再往下一层：数据源 / 逻辑对象自己的普通对象实例变量（消息数组常在它们里面）
        NSArray *lvl1 = [owners copy];
        for (id o in lvl1) {
            if (o == top || owners.count >= 40) continue;
            for (id o2 in WCGMemPlainOwners(o, nil)) { if (owners.count < 40 && ![owners containsObject:o2]) [owners addObject:o2]; }
        }
        for (id o in owners) WCGMemObjectArrays(o, cands);
    } @catch (__unused NSException *e) {}
    if (!self.memberCandLogged) {
        self.memberCandLogged = YES;
        NSMutableString *ms = [NSMutableString stringWithFormat:@"search member cands rows=%ld owners=", (long)rows];
        for (id o in owners) [ms appendFormat:@"%@,", NSStringFromClass([o class])];
        [ms appendString:@" arrays="];
        NSUInteger k = 0;
        for (NSArray *c in cands) {
            if (k++ >= 24) break;
            const char *nm = ivar_getName((Ivar)[(NSValue *)c[1] pointerValue]);
            NSArray *arr = c[2];
            id first = arr.count ? arr[0] : nil;
            [ms appendFormat:@" %@.%s(%@ n=%lu el=%@ txt=%d)", NSStringFromClass([c[0] class]), nm ? nm : "?", NSStringFromClass([arr class]), (unsigned long)arr.count, first ? NSStringFromClass([first class]) : @"-", WCGMemArrayUsable(arr) ? 1 : 0];
        }
        WCGDiagLog(ms.length > 2500 ? [ms substringToIndex:2500] : ms);
    }
    // r22：m_arrMsg（元素 MainFrameCellData）的第一个元素：实例变量名和类记一次
    if (!self.memberElLogged) {
        for (NSArray *c in cands) {
            const char *nm0 = ivar_getName((Ivar)[(NSValue *)c[1] pointerValue]);
            NSArray *arr0 = c[2];
            if (!nm0 || strcmp(nm0, "m_arrMsg") != 0 || !arr0.count) continue;
            self.memberElLogged = YES;
            NSString *dump = nil;
            @try { dump = WCGMemIvarDump(arr0[0]); } @catch (__unused NSException *e) { dump = @"exc"; }
            NSString *line = [@"search member el ivars " stringByAppendingString:dump ?: @"?"];
            WCGDiagLog(line.length > 2000 ? [line substringToIndex:2000] : line);
            break;
        }
    }
    NSArray *best = nil; BOOL bestMatch = NO, bestNamed = NO;
    for (NSArray *c in cands) {
        NSArray *arr = c[2];
        if (!WCGMemArrayUsable(arr)) continue;
        BOOL match = rows >= 0 && (NSInteger)arr.count == rows;
        const char *cn0 = ivar_getName((Ivar)[(NSValue *)c[1] pointerValue]);
        BOOL named = cn0 && strcmp(cn0, "m_arrMsg") == 0;   // r22：成员消息页的消息数组优先
        BOOL better = !best || (named && !bestNamed) || (named == bestNamed && ((match && !bestMatch) || (match == bestMatch && arr.count > [(NSArray *)best[2] count])));
        if (better) { best = c; bestMatch = match; bestNamed = named; }
    }
    if (!best) {
        self.memberPath = @"rows";
        self.memberDataDesc = [NSString stringWithFormat:@"none arrays=%lu rows=%ld", (unsigned long)cands.count, (long)rows];
        return;
    }
    id owner = best[0];
    Ivar iv = (Ivar)[(NSValue *)best[1] pointerValue];
    NSArray *arr = best[2];
    NSMutableArray *ptrs = [NSMutableArray arrayWithObject:best[1]];
    NSMutableArray *origs = [NSMutableArray arrayWithObject:arr];
    // 同一个对象里同长度的平行数组（行高缓存之类）一起筛
    for (NSArray *c in cands) {
        if (c[0] != owner || c == best || [(NSArray *)c[2] count] != arr.count || c[2] == arr) continue;
        [ptrs addObject:c[1]]; [origs addObject:c[2]];
    }
    self.memberOwner = owner;
    self.memberIvarPtrs = ptrs;
    objc_setAssociatedObject(owner, &kWCGMemOrigKey, origs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    self.memberPath = @"data";
    const char *nm = ivar_getName(iv);
    self.memberDataDesc = [NSString stringWithFormat:@"%@.%s n=%lu rows=%ld match=%d par=%lu", NSStringFromClass([owner class]), nm ? nm : "?", (unsigned long)arr.count, (long)rows, bestMatch, (unsigned long)(ptrs.count - 1)];
    NSUInteger okN = 0;
    for (id o in arr) if (WCGMemItemText(o, 0).length) okN++;
    WCGDiagLog([NSString stringWithFormat:@"search member data via=%@ n=%lu hit=- txt=%lu (scan %@)", gWCGMemTextVia ?: @"?", (unsigned long)arr.count, (unsigned long)okN, self.memberDataDesc]);
}
// 把当前实例变量里的值换回原数组（我们写进去的还在才换；微信自己换过就留它的）
- (void)memberPutBack {
    id owner = self.memberOwner;
    NSArray *origs = owner ? objc_getAssociatedObject(owner, &kWCGMemOrigKey) : nil;
    if (!owner || !origs.count || !self.memberFiltered) { self.memberFiltered = nil; return; }
    for (NSUInteger i = 0; i < self.memberIvarPtrs.count && i < origs.count && i < self.memberFiltered.count; i++) {
        Ivar iv = (Ivar)[(NSValue *)self.memberIvarPtrs[i] pointerValue];
        id cur = object_getIvar(owner, iv);
        if (cur == self.memberFiltered[i]) object_setIvar(owner, iv, origs[i]);
    }
    self.memberFiltered = nil;
}
- (void)memberRestore {
    @try {
        if (self.memberFiltered) { [self memberPutBack]; [self.memberTable reloadData]; }
        if (gWCGMemFBHost == self) { gWCGMemFBHost = nil; [self.memberHiddenRows removeAllObjects]; [self.memberTable reloadData]; }
        for (UITableViewCell *cl in self.memberTable.visibleCells) if (cl.hidden) cl.hidden = NO;
    } @catch (__unused NSException *e) {}
    self.memberQuery = nil;
}
- (BOOL)memberFilterData:(NSString *)q {
    id owner = self.memberOwner;
    UITableView *tbl = self.memberTable;
    NSArray *origs = owner ? objc_getAssociatedObject(owner, &kWCGMemOrigKey) : nil;
    if (!owner || !tbl || !origs.count) return NO;
    Ivar iv0 = (Ivar)[(NSValue *)self.memberIvarPtrs[0] pointerValue];
    id cur = object_getIvar(owner, iv0);
    if (cur && cur != origs[0] && (!self.memberFiltered || cur != self.memberFiltered[0]) && [cur isKindOfClass:[NSArray class]]) {
        // 微信自己换了数组（加载更多 / 刷新）：现在的就是新的原数组
        NSMutableArray *no = [NSMutableArray arrayWithObject:cur];
        for (NSUInteger i = 1; i < self.memberIvarPtrs.count; i++) { id c = object_getIvar(owner, (Ivar)[(NSValue *)self.memberIvarPtrs[i] pointerValue]); [no addObject:[c isKindOfClass:[NSArray class]] ? c : @[]]; }
        origs = no;
        objc_setAssociatedObject(owner, &kWCGMemOrigKey, origs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        self.memberFiltered = nil;
    }
    if (!q.length) {
        [self memberPutBack];
        [tbl reloadData];
        [self memberLogFilter:q shown:[(NSArray *)origs[0] count] total:[(NSArray *)origs[0] count]];
        return YES;
    }
    NSArray *base = origs[0];
    NSMutableIndexSet *keep = [NSMutableIndexSet indexSet];
    NSString *useVia = nil;
    for (NSUInteger i = 0; i < base.count; i++) {
        NSString *v1 = nil;
        BOOL hit = WCGMemItemMatches(base[i], q, &v1);   // r23：消息文字或名字
        if (v1.length && (!useVia || hit)) useVia = v1;
        if (hit) [keep addIndex:i];
    }
    if (useVia.length) gWCGMemTextVia = useVia;
    static int nData = 0;
    if (nData < 30) { nData++; WCGDiagLog([NSString stringWithFormat:@"search member data via=%@ n=%lu hit=%lu", gWCGMemTextVia ?: @"none", (unsigned long)base.count, (unsigned long)keep.count]); }   // r23：写回前就记（行数校验不对回兜底也有这条）
    NSMutableArray *filtered = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.memberIvarPtrs.count && i < origs.count; i++) {
        NSArray *o = origs[i];
        NSArray *f = o.count == base.count ? [o objectsAtIndexes:keep] : o;
        if ([o isKindOfClass:[NSMutableArray class]]) f = [f mutableCopy];
        [filtered addObject:f];
    }
    for (NSUInteger i = 0; i < filtered.count; i++) object_setIvar(owner, (Ivar)[(NSValue *)self.memberIvarPtrs[i] pointerValue], filtered[i]);
    self.memberFiltered = filtered;
    // 先直接问数据源行数：和筛选后的个数对不上（行数不是从这个数组来的）就换回去，改走兜底
    NSInteger n = -1;
    @try { n = [tbl.dataSource tableView:tbl numberOfRowsInSection:0]; } @catch (__unused NSException *e) { n = -1; }
    if (n != (NSInteger)keep.count) {
        [self memberPutBack];
        WCGDiagLog([NSString stringWithFormat:@"search member filter data mismatch rows=%ld want=%lu -> rows path", (long)n, (unsigned long)keep.count]);
        self.memberPath = @"rows(fallback)";
        return NO;
    }
    [tbl reloadData];
    [self memberLogFilter:q shown:keep.count total:base.count];
    return YES;
}
- (void)memberLogFilter:(NSString *)q shown:(NSUInteger)n total:(NSUInteger)total {
    if (self.memberFilterLogN >= 30) return;
    self.memberFilterLogN++;
    WCGDiagLog([NSString stringWithFormat:@"search member filter q=%@ n=%lu/%lu path=%@", q ?: @"", (unsigned long)n, (unsigned long)total, self.memberPath ?: @"?"]);
}
- (void)memberCacheVisible {
    UITableView *tbl = self.memberTable;
    if (!tbl) return;
    if (!self.memberRowText) self.memberRowText = [NSMutableDictionary dictionary];
    for (UITableViewCell *cl in tbl.visibleCells) {
        NSIndexPath *ip = [tbl indexPathForCell:cl];
        if (!ip || cl.hidden || [self.memberHiddenRows containsObject:ip]) continue;
        NSString *t = WCGMemCellText(cl);
        if (t.length) self.memberRowText[ip] = t;
    }
}
- (void)memberFilterRows:(NSString *)q {
    UITableView *tbl = self.memberTable;
    if (!tbl) return;
    if (!self.memberHiddenRows) self.memberHiddenRows = [NSMutableSet set];
    if (!WCGMemInstallHeightHook(tbl)) { self.memberPath = @"none(hook failed)"; [self memberLogFilter:q shown:0 total:0]; return; }
    gWCGMemFBHost = self;
    [self memberCacheVisible];
    NSUInteger total = 0, shown = 0;
    NSMutableSet *hid = [NSMutableSet set];
    @try {
        NSInteger ns = tbl.numberOfSections;
        for (NSInteger sct = 0; sct < ns; sct++) {
            NSInteger nr = [tbl numberOfRowsInSection:sct];
            for (NSInteger r = 0; r < nr && total < 3000; r++, total++) {
                if (!q.length) { shown++; continue; }
                NSIndexPath *ip = [NSIndexPath indexPathForRow:r inSection:sct];
                NSString *t = self.memberRowText[ip];
                if (!t && total < 300 && [tbl.dataSource respondsToSelector:@selector(tableView:cellForRowAtIndexPath:)]) {
                    // 还没显示过的行：问数据源要一个单元格读文字（不显示）
                    UITableViewCell *cl = nil;
                    @try { cl = [tbl.dataSource tableView:tbl cellForRowAtIndexPath:ip]; } @catch (__unused NSException *e) { cl = nil; }
                    t = cl ? WCGMemCellText(cl) : nil;
                    if (t.length) self.memberRowText[ip] = t;
                }
                if (t.length && [t rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) shown++;
                else [hid addObject:ip];
            }
        }
    } @catch (__unused NSException *e) {}
    [self.memberHiddenRows setSet:hid];
    [tbl reloadData];
    [self memberLogFilter:q shown:shown total:total];
}
- (void)memberTextChanged:(UITextField *)tf {
    NSString *q = [tf.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.memberQuery = q.length ? q : nil;
    @try {
        if ([self.memberPath isEqualToString:@"data"] && [self memberFilterData:q]) return;
        [self memberFilterRows:q];
        if (!q.length && gWCGMemFBHost == self) {
            for (UITableViewCell *cl in self.memberTable.visibleCells) if (cl.hidden) cl.hidden = NO;
            gWCGMemFBHost = nil;
        }
    } @catch (__unused NSException *e) {}
}
- (BOOL)textFieldShouldReturn:(UITextField *)textField { [textField resignFirstResponder]; return YES; }
- (void)memberBuild {
    UIView *g = WCGSearchGlassCapsule();
    g.tag = kWCGTagMemberCap;
    g.layer.cornerRadius = 24;
    g.layer.cornerCurve = kCACornerCurveContinuous;
    g.userInteractionEnabled = YES;
    self.memberCap = g;
    UIImageView *av = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 32, 32)];
    av.contentMode = UIViewContentModeScaleAspectFill;
    av.clipsToBounds = YES;
    av.layer.cornerRadius = 16;
    av.layer.cornerCurve = kCACornerCurveCircular;
    av.tintColor = [UIColor secondaryLabelColor];
    av.image = [UIImage systemImageNamed:@"person.crop.circle.fill"];
    self.memberAvatar = av;
    UITextField *tf = [[UITextField alloc] initWithFrame:CGRectZero];
    tf.borderStyle = UITextBorderStyleNone;
    tf.backgroundColor = [UIColor clearColor];
    tf.font = [UIFont systemFontOfSize:16];
    tf.textColor = [UIColor labelColor];
    tf.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"搜索 TA 说过的话" attributes:@{NSForegroundColorAttributeName: [UIColor secondaryLabelColor]}];
    UIImageView *mg = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium]]];
    mg.tintColor = [UIColor secondaryLabelColor];
    mg.contentMode = UIViewContentModeCenter;
    mg.frame = CGRectMake(0, 0, 26, 32);
    tf.leftView = mg;
    tf.leftViewMode = UITextFieldViewModeAlways;
    tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    tf.returnKeyType = UIReturnKeySearch;
    tf.autocorrectionType = UITextAutocorrectionTypeNo;
    tf.delegate = self;
    [tf addTarget:self action:@selector(memberTextChanged:) forControlEvents:UIControlEventEditingChanged];
    self.memberField = tf;
    UIView *box = [g isKindOfClass:[UIVisualEffectView class]] ? [(UIVisualEffectView *)g contentView] : g;   // 玻璃里加子视图要加到 contentView
    [box addSubview:av];
    [box addSubview:tf];
}
- (void)memberNav {
    UIViewController *inr = self.inner;
    if (!inr || self.plain || !WCGSearchIsMemMsgList(inr)) return;
    if (self.swiping) return;
    CGRect C = self.content.frame;
    if (C.size.width < 100 || C.size.height < 100) return;
    if (!self.memberCap) [self memberBuild];
    if (self.memberCap.superview != self.view) [self.view insertSubview:self.memberCap aboveSubview:self.content];
    // 胶囊：卡片顶栏正下方，整行（左右各 10）
    CGRect cap = CGRectMake(C.origin.x + 10, C.origin.y + 4, C.size.width - 20, 48);
    WCGSetFrameIfNeeded(self.memberCap, cap);
    if (self.memberCap.hidden) self.memberCap.hidden = NO;
    WCGSetFrameIfNeeded(self.memberAvatar, CGRectMake(8, 8, 32, 32));
    WCGSetFrameIfNeeded(self.memberField, CGRectMake(48, 4, cap.size.width - 48 - 10, 40));
    UITableView *tbl = self.memberTable;
    if (!tbl || !tbl.window) {
        [inr.view layoutIfNeeded];   // 第一次显示前让表格先排好，下面按它的真实位置让开
        tbl = [self memberFindTable];
        if (tbl != self.memberTable) { self.memberTable = tbl; self.memberScanned = NO; }
    }
    if (!tbl) return;
    // 表格内容从胶囊下面 6 点开始（第一次显示前就做好，之后幂等）
    CGFloat wantY = CGRectGetMaxY(cap) + 6 - C.origin.y;   // 卡片内容层坐标
    CGFloat top = [tbl.superview convertRect:tbl.frame toView:self.content].origin.y;
    if (top > wantY + 0.5) {
        CGRect f = tbl.frame; CGFloat d = top - wantY;
        CGRect nf = CGRectMake(f.origin.x, f.origin.y - d, f.size.width, f.size.height + d);
        if (!WCGRectNear(f, nf)) tbl.frame = nf;
        top = wantY;
    }
    CGFloat adjWant = wantY - top, adj = tbl.adjustedContentInset.top;
    if (fabs(adjWant - adj) > 0.5) {
        BOOL atTop = tbl.contentOffset.y <= -adj + 1;
        UIEdgeInsets ci = tbl.contentInset; ci.top += adjWant - adj; tbl.contentInset = ci;
        if (atTop) tbl.contentOffset = CGPointMake(tbl.contentOffset.x, -tbl.adjustedContentInset.top);
    }
    // r21：表格还是 0 行时先不扫（数据是异步来的），最多等 2 秒；扫的时候是 0 行、现在有行了就重扫（最多 4 次，筛选中不重扫）
    if (!self.memberScanned && tbl.window) {
        NSInteger nr0 = 0;
        @try { if (tbl.numberOfSections > 0) nr0 = [tbl numberOfRowsInSection:0]; } @catch (__unused NSException *e) { nr0 = 0; }
        if (nr0 > 0 || CACurrentMediaTime() - self.appearAt > 2.0) [self memberScanData];
    } else if (self.memberScanned && tbl.window && !self.memberQuery.length && self.memberScanRows <= 0 && self.memberRescanN < 4 && ![self.memberPath isEqualToString:@"data"] && [self every:15 name:@"memberRescan"]) {
        NSInteger nr1 = 0;
        @try { if (tbl.numberOfSections > 0) nr1 = [tbl numberOfRowsInSection:0]; } @catch (__unused NSException *e) { nr1 = 0; }
        if (nr1 > 0) {
            self.memberRescanN++;
            [self memberScanData];
            WCGDiagLog([NSString stringWithFormat:@"search member rescan rows=%ld data=%@ path=%@", (long)nr1, self.memberDataDesc ?: @"?", self.memberPath ?: @"?"]);
        }
    }
    // 头像：第一行（没有就最上面看得见的那行）的 MMHeadImageView。r21：图要非空（r20 读到的是空图）；
    // 没读到每 6 帧 / 一滚动就重读；读到后 10 秒内图换了（占位图 → 真头像）也跟着换
    CFTimeInterval nowA = CACurrentMediaTime();
    BOOL scrolled = fabs(tbl.contentOffset.y - self.memberAvatarOffY) > 20;
    BOOL due = !self.memberAvatarSet ? (scrolled || [self every:6 name:@"memberAvatar"]) : ((nowA - self.memberAvatarAt) < 10 && (scrolled || nowA - self.memberAvatarCheckAt > 1.0));
    if (due) {
        self.memberAvatarCheckAt = nowA;
        self.memberAvatarOffY = tbl.contentOffset.y;
        UITableViewCell *c0 = nil;
        @try { if (tbl.numberOfSections > 0 && [tbl numberOfRowsInSection:0] > 0) c0 = [tbl cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]]; } @catch (__unused NSException *e) { c0 = nil; }
        if (!c0) {
            NSIndexPath *best = nil;
            for (UITableViewCell *cl in tbl.visibleCells) { NSIndexPath *ip = [tbl indexPathForCell:cl]; if (ip && (!best || [ip compare:best] == NSOrderedAscending)) { best = ip; c0 = cl; } }
        }
        NSString *via = nil;
        UIImage *im = nil;
        @try { im = WCGMemHeadImageR21(WCGSearchFindAvatarIn(c0.contentView ?: c0), &via); } @catch (__unused NSException *e) { im = nil; }
        BOOL firstSet = !self.memberAvatarSet;
        if (im && im != self.memberAvatarSrc && (firstSet || ![via isEqualToString:@"snapshot"])) {   // 已有头像后不再用截图替换（每次截图都是新图）
            self.memberAvatar.image = im;
            self.memberAvatarSrc = im;
            if (firstSet) self.memberAvatarAt = nowA;
            self.memberAvatarSet = YES;
            WCGDiagLog([NSString stringWithFormat:@"search member avatar via=%@ size=%@ first=%d", via ?: @"?", NSStringFromCGSize(im.size), firstSet ? 1 : 0]);
            if (self.memberBoxLogged && !self.memberAvatarLogged) {
                self.memberAvatarLogged = YES;
                WCGDiagLog([NSString stringWithFormat:@"search member box avatar=1 data=%@ path=%@", self.memberDataDesc ?: @"?", self.memberPath ?: @"?"]);
            }
        }
    }
    if (!self.memberBoxLogged && self.memberScanned) {
        self.memberBoxLogged = YES;
        if (self.memberAvatarSet) self.memberAvatarLogged = YES;
        WCGDiagLog([NSString stringWithFormat:@"search member box avatar=%d data=%@ path=%@", self.memberAvatarSet, self.memberDataDesc ?: @"?", self.memberPath ?: @"?"]);
    }
    // 兜底路径：被筛掉的行单元格藏起来（高度 0 也可能露出内容）
    if (gWCGMemFBHost == self) {
        if (!self.memberQuery.length) [self memberCacheVisible];
        for (UITableViewCell *cl in tbl.visibleCells) {
            NSIndexPath *ip = [tbl indexPathForCell:cl];
            BOOL h = ip && self.memberQuery.length && [self.memberHiddenRows containsObject:ip];
            if (cl.hidden != h) cl.hidden = h;
        }
    } else if (!self.memberQuery.length && [self every:10 name:@"memberData"] && (CACurrentMediaTime() - self.appearAt) < 30) {
        [self memberCacheVisible];   // 先把看过的行文字记下（万一要走兜底）
    }
}
- (UIBarButtonItem *)innerRight { UINavigationItem *it = self.inner.navigationItem; return it.rightBarButtonItem ?: it.rightBarButtonItems.firstObject; }
- (UIBarButtonItem *)innerLeft { UINavigationItem *it = self.inner.navigationItem; return it.leftBarButtonItem ?: it.leftBarButtonItems.firstObject; }
- (void)refresh {
    UIViewController *inr = self.inner;
    if (!inr) return;
    // r25：套进来的聊天页顶部那条还没藏掉时，先单独做一次（不受后面别的步骤抛异常影响）
    if (!self.chatBandLast && !self.swiping) { @try { if ([self isEmbedChat]) [self chatTopClear]; } @catch (__unused NSException *e) {} }
    @try {
        UINavigationController *nav = self.navigationController;
        if (nav.topViewController == self && !nav.navigationBarHidden) [nav setNavigationBarHidden:YES animated:NO];
        if (!self.firstLeftSet) { self.firstLeftSet = YES; self.firstLeft = WCGSearchItemTitle([self innerLeft]) ?: @""; }
        if (!self.plain) [self hideNativeBar];
        NSString *t = inr.navigationItem.title.length ? inr.navigationItem.title : (inr.title.length ? inr.title : WCGSearchLabelIn(inr.navigationItem.titleView, 5));
        if (!t.length && self.fakeTitle.length) t = self.fakeTitle;   // r17：微信自己画的导航栏里的标题
        if (![self.titleLabel.text isEqualToString:t ?: @""]) self.titleLabel.text = t ?: @"";
        UIBarButtonItem *ri = [self innerRight];
        UIButton *fr = (self.fakeNav && !ri) ? self.fakeRight : nil;
        NSString *rt = ri ? WCGSearchItemTitle(ri) : [fr titleForState:UIControlStateNormal];
        BOOL hasR = (ri != nil && !ri.customView.hidden) || fr != nil;
        // r25：笔记页中间那个玻璃圆是空的：微信给的图是透明的 / 标题只有空白 → 当作没有图、没有字，用 ⋯；它连动作都没有就不显示
        UIImage *im = hasR ? WCGSearchItemImage(ri, fr) : nil;
        if (im && WCGBarImageEmpty(im)) im = nil;
        NSString *rtt = [rt stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (hasR && !im && !rtt.length) {
            BOOL act = WCGSearchItemHasAction(ri, fr);
            if (!act) hasR = NO;
            if (!self.rightEmptyLogged) {
                self.rightEmptyLogged = YES;
                WCGDiagLog([NSString stringWithFormat:@"search sub page right btn empty -> %@ action=%d cls=%@", act ? @"ellipsis" : @"hidden", act, NSStringFromClass([inr class])]);
            }
        }
        if (hasR) {
            // r17：有图就用图（玻璃圆），只有文字才是胶囊，都没有用 ⋯
            if (im) {
                if (im != self.rightImgSrc) {
                    self.rightImgSrc = im;
                    [self.rightBtn setTitle:nil forState:UIControlStateNormal];
                    [self.rightBtn setImage:[im imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
                }
            } else if (rtt.length) {
                if (![[self.rightBtn titleForState:UIControlStateNormal] isEqualToString:rt]) { [self.rightBtn setTitle:rt forState:UIControlStateNormal]; [self.rightBtn setImage:nil forState:UIControlStateNormal]; self.rightImgSrc = nil; }
            } else if (![self.rightBtn imageForState:UIControlStateNormal] || self.rightImgSrc) {
                self.rightImgSrc = nil;
                UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
                [self.rightBtn setTitle:nil forState:UIControlStateNormal];
                [self.rightBtn setImage:[UIImage systemImageNamed:@"ellipsis" withConfiguration:cfg] forState:UIControlStateNormal];
            }
            BOOL en = ri ? ri.enabled : fr.enabled;
            if (self.rightBtn.enabled != en) self.rightBtn.enabled = en;
        }
        if (self.rightBtn.hidden != !hasR) self.rightBtn.hidden = !hasR;
        if (self.closeBtn.hidden) self.closeBtn.hidden = NO;
        // 左边：微信左上角换成了别的（比如多选时的「取消」）才显示它，平时用我们的 ‹
        NSString *lt = WCGSearchItemTitle([self innerLeft]);
        BOOL showL = lt.length && ![lt isEqualToString:self.firstLeft];
        if (showL) [self.leftBtn setTitle:lt forState:UIControlStateNormal];
        self.leftBtn.hidden = !showL;
        [self layoutBar];
        [self fitInner];
        [self chatTopClear];   // r22：只对套进卡片的聊天页（plain + 定位进面板开关 + BaseMsgContentViewController）
        if (!self.plain && ![self isEmbedChat]) {   // r24：聊天页（任何路径）不做通用子页的行玻璃 / 分组标题 / 标签胶囊 / 格子
            WCGSearchSheetClear(inr);
            WCGSearchCardTablesClear(inr.view);   // r20：嵌套表格的分组标题 + 滚动边缘白色渐隐
            inr.view.backgroundColor = [UIColor clearColor];
            WCGSearchSheetRows(inr.view);
            WCGSearchSheetField(inr);
            WCGSearchChips(inr.view);
            WCGSearchLabelChipsGlass(inr.view);   // r21：图片标签（证件/银行卡…）和「本周」玻璃胶囊
            [self memberNav];   // r18：成员消息列表的头像 + 搜索栏
            if (self.deep || WCGSearchIsNoteList(inr)) WCGSearchClearWhite(inr.view);   // r17：更深的子页（笔记…）白底；r19：笔记列表页也做
            else WCGSearchClearWebIn(inr.view);             // r18：别的卡片页里有 WKWebView 也清
            CGFloat nc = WCGSearchNoteFlutterClear(inr);    // r19：笔记详情（Flutter）透明；r22：白底采样 + 模式 B 卡片（返回上收量）
            if (fabs(nc - self.noteCut) > 0.5) { self.noteCut = nc; [self fitInner]; }
            @try {   // r26：笔记原生显示（开关默认关；关着 / 不是笔记页时把原生视图拿掉、FlutterView 放回）
                UIViewController *ntop2 = [inr isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)inr topViewController] : inr;
                [self noteNativeTick:ntop2];
            } @catch (__unused NSException *e) {}
            [self subBgMatch];   // r25：卡片玻璃和主面板一致、多出来的白底 / 底部空模糊去掉
            if (!self.noteDataLogged) {   // r25：笔记页数据摸底（只记日志）：出现 1.2 秒后记一次
                UIViewController *ntop = [inr isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)inr topViewController] : inr;
                if ([NSStringFromClass([ntop class]) containsString:@"WeNoteFlutter"]) {
                    self.noteDataLogged = YES;
                    __weak UIViewController *wn = ntop;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        UIViewController *n2 = wn;
                        if (n2) { @try { WCGNoteDataDiag(n2); } @catch (__unused NSException *e) {} }
                    });
                }
            }
        }
        if (!self.logged && inr.view.window) {
            self.logged = YES;
            WCGDiagLog([NSString stringWithFormat:@"search sub page card %@ title=%@ right=%@ left=%@ frame=%@ safe=%@", NSStringFromClass([inr class]), t, rt, self.firstLeft, NSStringFromCGRect(self.content.frame), NSStringFromUIEdgeInsets(inr.view.safeAreaInsets)]);
            __weak UIViewController *wi = inr;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGSearchTreeDump(wi.view, NSStringFromClass([wi class])); });
        }
    } @catch (__unused NSException *e) {}
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    UINavigationController *nav = self.navigationController;
    if (self.transitionCoordinator && !self.isMovingToParentViewController) { @try { WCGSearchPopTransitionWatch(nav, @"reveal"); } @catch (__unused NSException *e) {} }   // r22：被 pop 露出来的那一页
    self.navWasHidden = nav.navigationBarHidden;
    [nav setNavigationBarHidden:YES animated:NO];
    self.popWasEnabled = nav.interactivePopGestureRecognizer.enabled;
    nav.interactivePopGestureRecognizer.enabled = NO;
    [self.timer invalidate]; self.timer = nil;
    [self startLink];
    [self.view setNeedsLayout];   // r17：面板圆角可能改过
    [self.view layoutIfNeeded];
    [self refresh];
}
- (void)startLink {
    [self.link invalidate];
    self.appearAt = CACurrentMediaTime();
    self.frameN = 0;
    self.everyLast = [NSMutableDictionary dictionary];
    self.lastRefreshAt = 0;
    // 目标用弱代理，避免显示链路强引用卡片页
    self.link = [CADisplayLink displayLinkWithTarget:[WCGWeakProxyTick tickFor:self] selector:@selector(tick)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}
// 0.0-8 B2：refresh 里「每 N 帧做一次」改成按帧号差（节流后 refresh 不是每帧都跑，取模会漏掉）
- (BOOL)every:(NSUInteger)n name:(NSString *)name {
    NSNumber *last = self.everyLast[name];
    if (last && self.frameN >= last.unsignedLongValue && self.frameN - last.unsignedLongValue < n) return NO;
    if (!self.everyLast) self.everyLast = [NSMutableDictionary dictionary];
    self.everyLast[name] = @(self.frameN);
    return YES;
}
- (BOOL)anyScrolling:(CFTimeInterval)now {
    if (!self.scrollers || now - self.scrollersAt > 0.5) {
        self.scrollersAt = now;
        NSHashTable *h = [NSHashTable weakObjectsHashTable];
        UIView *root = self.content ?: self.view;
        NSMutableArray *q = root ? [NSMutableArray arrayWithObject:@[root, @0]] : [NSMutableArray array];
        NSUInteger qi = 0;
        while (qi < q.count && qi < 600) {
            NSArray *e = q[qi++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if ([x isKindOfClass:[UIScrollView class]]) [h addObject:x];
            if (d >= 8 || [x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UICollectionViewCell class]]) continue;
            for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
        self.scrollers = h;
    }
    for (UIScrollView *sv in self.scrollers) if (sv.window && (sv.isTracking || sv.isDragging || sv.isDecelerating)) return YES;
    return NO;
}
- (void)tick {
    self.frameN++;
    if (self.swiping) return;   // r17：右滑跟手时暂停（照旧）
    // r15：刚打开的 1.5 秒逐帧清。0.0-8 B2：之后约 8 次/秒（r15 起是隔一帧 = 30/60 次/秒）；
    // 列表在滚 / 惯性中、卡片或里面的表格 0.3 秒内刚布局过（新行出来就是这时）、成员页滑出动画中 → 还是逐帧
    CFTimeInterval now = CACurrentMediaTime();
    BOOL hot = (now - self.appearAt <= 1.5) || (now - MAX(self.layoutAt, gWCGCardLayoutAt) < 0.3) || self.sliding || [self anyScrolling:now];
    if (!hot && now - self.lastRefreshAt < 0.125) return;
    self.lastRefreshAt = now;
    [self refresh];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    gWCGSearchNavSub = self;
    NSArray *vcs = self.navigationController.viewControllers;
    NSUInteger i = [vcs indexOfObject:self];
    if (i != NSNotFound && i > 0 && ![vcs[i - 1] isKindOfClass:[WCGSearchCardHost class]] && self.titleLabel.text.length) gWCGSearchLastCategory = [self.titleLabel.text copy];
    [self refresh];
    // r23：套进来的聊天页：微信可能在出现后又把顶部那条模糊显示出来，0.3 / 1 秒后再藏一遍
    if ([self isEmbedChat]) {
        __weak WCGSearchCardHost *wh = self;
        for (NSNumber *d in @[@0.3, @1.0]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                WCGSearchCardHost *h = wh;
                if (!h || ![h isEmbedChat]) return;
                @try { [h chatTopClear]; } @catch (__unused NSException *e) {}
            });
        }
    }
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    // r22：系统动画 / 跟手 pop（微信自己调 popViewControllerAnimated:YES 等）：去掉 UIKit 的暗层和阴影，跟手完成时轻震；
    // 取消了（页面留下）把成员筛选重新做一遍（下面 memberRestore 已经换回了原数组）
    id<UIViewControllerTransitionCoordinator> tc = self.transitionCoordinator;
    if (tc && self.navigationController) {
        @try {
            WCGSearchPopTransitionWatch(self.navigationController, @"host");
            __weak WCGSearchCardHost *wh = self;
            [tc animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> ctx) {
                WCGSearchCardHost *h = wh;
                if (!ctx.isCancelled || !h) return;
                [h hidePrev];
                h.swiping = NO;
                if (h.memberField.text.length) { @try { [h memberTextChanged:h.memberField]; } @catch (__unused NSException *e2) {} }
            }];
        } @catch (__unused NSException *e) {}
    }
    // r20：成员消息列表关掉时把消息数组换回原样
    if (self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed) [self memberRestore];
    [self.timer invalidate]; self.timer = nil;
    [self.link invalidate]; self.link = nil;
    UINavigationController *nav = self.navigationController;
    [nav setNavigationBarHidden:self.navWasHidden animated:NO];
    nav.interactivePopGestureRecognizer.enabled = self.popWasEnabled;
}
- (void)dealloc {
    [_timer invalidate]; [_link invalidate];
    if (_memberFiltered) { @try { [self memberPutBack]; } @catch (__unused NSException *e) {} }   // r20：兜底再换回一次
    if (gWCGMemFBHost == self) gWCGMemFBHost = nil;
}
// r22：套进卡片的聊天页（只在 plain + 「定位时聊天放进面板」开关 + BaseMsgContentViewController；正常打开的聊天页不经过这里）
// r24：embedForce（任何路径进卡片的聊天页）也算；正常打开的聊天页不经过卡片，不受影响
- (BOOL)isEmbedChat { return WCGSearchIsChatVC(self.inner) && (self.embedForce || (self.plain && WCGSearchLocateEmbed())); }
// r23：r22 的通用遍历（从 iv 往下 3 层、最多 300 次出栈、后进先出）没碰到那条模糊（日志 n=0）。
// 改为先直接找 MagicEmojiLayoutObserverView（iv 自己就是，或往下按层找），只看它的直接子视图：
// UIVisualEffectView、frame.origin.y ≤ 1、宽 ≥ 父视图 90%、高 60–130 → hidden + alpha 0（只在值不对时写）。
// r25：顶栏（标题、玻璃按钮）后面剩下的灰底 / 模糊：MagicEmojiLayoutObserverView 自己、聊天根视图、卡片内容层的直接子视图（再下一层）里，
// 顶 ≤ 4、宽 ≥ 80%、高 ≤ 160 的：空的 UIVisualEffectView 藏掉；没有子视图的有图 UIImageView 藏掉；普通视图（里面没有按钮 / 文字）底色清掉。
// 5 个玻璃 UIButton、标题、我们自己的（9431–9474）不碰。全尺寸的 emo / 根视图自己只清底色。
// r26：顶部那条按几何藏（不再认类名）。r25 设备日志 band=none parent=MagicEmojiLayoutObserverView：父视图找到了，424x90 的模糊没对上；
// 设备上玻璃按钮后面仍有约 117 点高的灰条。改为：从卡片根视图（含内容层 9456、聊天根视图、它往上到卡片的各层，以及卡片里的聊天页导航栏）往下走，
// 换到卡片内容层坐标里：顶在上面 130 点内（≥ −40）、宽 ≥ 卡片宽 70%、高 ≤ 220 的：
//   UIVisualEffectView → hidden + alpha 0；有图没子视图的 UIImageView → hidden；类名含 Backdrop / BarBackground / ScrollEdge / Pocket / Shadow → hidden + alpha 0；
//   其他有不透明 / 灰底色的 → 底色清掉（layer 底色也清）。
// 不碰：UIControl（5 个玻璃按钮）、UILabel、UITextView、滚动视图本身、里面有按钮 / 文字的（标题胶囊）、我们自己的（9431–9480，内容层 9456 除外，往里走）。
// 表格 / 集合视图不往里走；iOS 26 的 topEdgeEffect（有就设 hidden）。第一次额外 dump 顶部 130 点内所有视图（类、frame、hidden、alpha、底色）。
static BOOL WCGGeomHasCtl(UIView *x) {
    NSMutableArray *st = [NSMutableArray arrayWithArray:x.subviews];
    int gd = 0;
    while (st.count && gd++ < 120) {
        UIView *y = st.lastObject; [st removeLastObject];
        if (y.hidden) continue;
        if ([y isKindOfClass:[UIControl class]] || [y isKindOfClass:[UILabel class]] || [y isKindOfClass:[UITextView class]]) return YES;
        NSString *cn = NSStringFromClass([y class]);
        if ([cn containsString:@"Button"] || [cn containsString:@"Label"]) return YES;
        if (y.tag >= kWCGTagSkipLo && y.tag <= kWCGTagSkipHiR26 && y.tag != kWCGTagCardContent) return YES;   // 里面有我们的玻璃 = 不是那条底
        [st addObjectsFromArray:y.subviews];
    }
    return NO;
}
static void WCGScrollTopEdgeHide(UIScrollView *sv) {
    SEL s = NSSelectorFromString(@"topEdgeEffect");
    if (!sv || ![sv respondsToSelector:s]) return;
    id eff = nil;
    @try { eff = ((id (*)(id, SEL))objc_msgSend)(sv, s); } @catch (__unused NSException *e) { eff = nil; }
    SEL hs = NSSelectorFromString(@"setHidden:"), gs = NSSelectorFromString(@"isHidden");
    if (!eff || ![eff respondsToSelector:hs]) return;
    BOOL hid = [eff respondsToSelector:gs] ? ((BOOL (*)(id, SEL))objc_msgSend)(eff, gs) : NO;
    if (!hid) ((void (*)(id, SEL, BOOL))objc_msgSend)(eff, hs, YES);
}
// 0.0-8 B3：r23/r25 chatBandHide 里找 MagicEmojiLayoutObserverView 的部分（找到缓存在 chatEmo，运行时 layoutSubviews 补丁装在它的真实类上）
- (UIView *)chatEmoFind {
    UIViewController *inr = self.inner;
    if (!inr.isViewLoaded) return nil;
    UIView *iv = inr.view;
    UIView *emo = self.chatEmo;
    UIView *scope = self.content ?: iv;
    if (emo && emo != iv && ![emo isDescendantOfView:scope]) emo = nil;
    if (!emo) {
        if (WCGIsEmoView(iv)) emo = iv;
        else {
            NSMutableArray *q = [NSMutableArray arrayWithObject:@[scope, @0]];
            NSUInteger qi = 0;
            while (qi < q.count && qi < 1500 && !emo) {
                NSArray *e = q[qi++];
                UIView *x = e[0]; int d = [e[1] intValue];
                if (x != scope && WCGIsEmoView(x)) { emo = x; break; }
                if (d >= 8 || [x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;
                for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
            }
        }
        self.chatEmo = emo;
        if (emo) WCGEmoLayoutInstall(object_getClass(emo));
    }
    return emo;
}
// r26：套进卡片的聊天页顶部按几何清。0.0-8 B3：r22 的通用遍历（藏部分）、r23/r25 chatBandHide、r25 chatTopResidue 合进这一遍：
// 同一次遍历里每个视图依次过四条规则（顺序和以前四遍的顺序一样：band → 几何 → r22 → residue），每条规则的条件、坐标系、阈值原样照搬；
// 根视图（聊天页根视图 / MagicEmoji 视图）底色清掉（r25 residue 第一步）。r22 的表格查找（表格拉到顶 + inset）留在 chatTopClear 里。
// 不碰：UIControl（5 个玻璃按钮）、UILabel（标题）、我们自己的视图（9431–9480，内容层 9456 例外）。
- (NSUInteger)chatTopGeom:(NSString **)listOut band:(NSUInteger *)bandOut parent:(NSString **)parentCls residue:(NSUInteger *)resOut resCls:(NSString **)resClsOut edge:(NSUInteger *)edgeOut {
    if (listOut) *listOut = nil;
    if (edgeOut) *edgeOut = 0;
    if (bandOut) *bandOut = 0;
    if (parentCls) *parentCls = @"none";
    if (resOut) *resOut = 0;
    if (resClsOut) *resClsOut = nil;
    if (![self isEmbedChat] || !self.content || !self.isViewLoaded) return 0;
    UIView *ref = self.content;
    CGFloat W = ref.bounds.size.width;
    if (W < 100) return 0;
    UIView *iv = self.inner.isViewLoaded ? self.inner.view : nil;
    UIView *emo = nil;
    @try { emo = [self chatEmoFind]; } @catch (__unused NSException *e) { emo = nil; }
    if (emo && parentCls) *parentCls = NSStringFromClass([emo class]);
    CGFloat PW = emo.bounds.size.width;
    CGFloat IW = iv.bounds.size.width;
    // r25 residue 第一步：emo / 聊天根视图自己的底色
    NSUInteger rn = 0;
    NSMutableString *rcls = [NSMutableString string];
    NSMutableArray *rroots = [NSMutableArray array];
    if (emo) [rroots addObject:emo];
    if (iv) [rroots addObject:iv];
    for (UIView *r in rroots) {
        if (r.backgroundColor && CGColorGetAlpha(r.backgroundColor.CGColor) > 0.01) { r.backgroundColor = [UIColor clearColor]; rn++; if (rcls.length < 200) [rcls appendFormat:@"%@bg,", NSStringFromClass([r class])]; }
    }
    NSUInteger bandN = 0, r22N = 0;
    NSString *bandCls = nil;
    // 只走卡片自己的视图树（聊天页的导航栏要在卡片里才算，已经包含在里面）；微信全局的导航栏不碰（离开面板后会坏）
    UIView *root = self.view;
    BOOL dump = !self.chatGeomDumped && self.view.window;
    NSMutableArray *dumpLines = dump ? [NSMutableArray array] : nil;
    NSMutableString *list = [NSMutableString string];
    NSUInteger n = 0, listN = 0;
    // 元素：@[视图, 离卡片根视图层数, 离聊天根视图 iv 层数（不在 iv 下 = -1）]
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[root, @0, @(root == iv ? 0 : -1)]];
    NSUInteger qi = 0;
    while (qi < q.count && qi < 2500) {
        NSArray *e = q[qi++];
        UIView *x = e[0]; int d = [e[1] intValue]; int ivd = [e[2] intValue];
        if (x != root && x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR26 && x.tag != kWCGTagCardContent) continue;   // 我们自己的玻璃 / 截图
        UIView *ps = x.superview;
        BOOL ours474 = x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR25;
        // ---- 规则 1（r23/r25 chatBandHide）：emo 的直接子视图、或非玻璃子视图的子视图里的 UIVisualEffectView，emo 坐标顶 ≤4、宽 ≥80%、高 30–160 ----
        if (emo && x != emo && [x isKindOfClass:[UIVisualEffectView class]] && !ours474) {
            BOOL cand = ps == emo || (ps.superview == emo && ![ps isKindOfClass:[UIVisualEffectView class]] && !(ps.tag >= kWCGTagSkipLo && ps.tag <= kWCGTagSkipHiR25));
            if (cand) {
                CGRect f = [ps convertRect:x.frame toView:emo];
                if (!(f.origin.y > 4 || f.size.width < PW * 0.8 || f.size.height < 30 || f.size.height > 160)) {
                    if (!x.hidden) x.hidden = YES;
                    if (x.alpha > 0.001) x.alpha = 0;
                    if (!bandCls) bandCls = NSStringFromClass([x class]);
                    bandN++;
                }
            }
        }
        // ---- 规则 2（r26 几何）----
        CGRect r = ps ? [ps convertRect:x.frame toView:ref] : x.frame;
        BOOL top = r.origin.y < 130 && r.origin.y >= -40 && r.size.height >= 1;
        if (dump && top && dumpLines.count < 80 && x != root) {
            [dumpLines addObject:[NSString stringWithFormat:@"%d:%@%@ h=%d a=%.2f bg=%@", d, NSStringFromClass(object_getClass(x)), NSStringFromCGRect(r), x.hidden ? 1 : 0, x.alpha,
                WCGColorKey(x.backgroundColor) ?: (x.layer.backgroundColor ? @"layer" : @"-")]];
        }
        BOOL noDescend = NO;
        if ([x isKindOfClass:[UIScrollView class]]) {
            if (top && r.size.width >= W * 0.7) WCGScrollTopEdgeHide((UIScrollView *)x);
            if ([x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) noDescend = YES;   // 不进行里
        }
        if (!noDescend) {
            BOOL skipSelf = x == root || x == ref || x == iv || x == emo || [x isKindOfClass:[UIControl class]] || [x isKindOfClass:[UILabel class]] ||
                            [x isKindOfClass:[UITextView class]] || [x isKindOfClass:[UIScrollView class]] || x.hidden;
            if (!skipSelf && top && r.size.width >= W * 0.7 && r.size.height <= 220 && !WCGGeomHasCtl(x)) {
                NSString *cn = NSStringFromClass([x class]);
                BOOL did = NO;
                if ([x isKindOfClass:[UIVisualEffectView class]] || [cn containsString:@"Backdrop"] || [cn containsString:@"BarBackground"] ||
                    [cn containsString:@"ScrollEdge"] || [cn containsString:@"Pocket"] || [cn containsString:@"Shadow"]) {
                    x.hidden = YES; if (x.alpha > 0.001) x.alpha = 0; did = YES;
                } else if ([x isKindOfClass:[UIImageView class]]) {
                    if (((UIImageView *)x).image && !x.subviews.count) { x.hidden = YES; did = YES; }
                } else {
                    if (WCGColorVisible(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; did = YES; }
                    if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) { x.layer.backgroundColor = NULL; did = YES; }
                }
                if (did) {
                    n++;
                    if (listN < 6) { listN++; [list appendFormat:@"%@%@@%@", list.length ? @"," : @"", NSStringFromClass(object_getClass(x)), NSStringFromCGRect(r)]; }
                }
                if ([x isKindOfClass:[UIVisualEffectView class]]) noDescend = YES;
            }
        }
        // ---- 规则 3（r22 通用遍历的藏部分）：iv 下 1–3 层，iv 坐标；表格不算 ----
        if (iv && ivd >= 1 && ivd <= 3 && ![x isKindOfClass:[UITableView class]]) {
            NSString *cn = NSStringFromClass([x class]);
            CGRect ri = [x convertRect:x.bounds toView:iv];
            BOOL topBand = ri.origin.y <= 4 && ri.size.width >= IW * 0.9 && ri.size.height >= 30 && ri.size.height <= 140;
            BOOL edge = ([cn containsString:@"ScrollEdgeEffect"] || [cn containsString:@"BarBackground"]) && ri.origin.y < 10;
            BOOL blur = [x isKindOfClass:[UIVisualEffectView class]] && topBand &&
                        (ps == iv || [NSStringFromClass([ps class]) containsString:@"MagicEmojiLayoutObserverView"]);
            if (edge || blur) {
                if (!x.hidden) x.hidden = YES;
                if (x.alpha > 0.001) x.alpha = 0;
                r22N++;
            }
        }
        // ---- 规则 4（r25 chatTopResidue）：emo / iv 的直接子视图、及非玻璃 / 非控件子视图的子视图；内容层坐标顶 ≤4、宽 ≥80%、高 ≤160 ----
        if (rroots.count && !x.hidden && !ours474 && x != emo) {
            BOOL cand = [rroots containsObject:ps];
            if (!cand && ps.superview && [rroots containsObject:ps.superview]) cand = ![ps isKindOfClass:[UIVisualEffectView class]] && ![ps isKindOfClass:[UIControl class]] && !(ps.tag >= kWCGTagSkipLo && ps.tag <= kWCGTagSkipHiR25);
            if (cand && ![x isKindOfClass:[UIControl class]] && ![x isKindOfClass:[UILabel class]] && ![x isKindOfClass:[UIScrollView class]]) {
                CGRect rr = [ps convertRect:x.frame toView:ref];
                if (!(rr.origin.y > 4 || rr.size.width < W * 0.8 || rr.size.height > 160 || rr.size.height < 1)) {
                    BOOL hasCtl = NO;
                    NSMutableArray *st = [NSMutableArray arrayWithObject:x];
                    int gd = 0;
                    while (st.count && gd++ < 60 && !hasCtl) {
                        UIView *y = st.lastObject; [st removeLastObject];
                        if (y != x && ([y isKindOfClass:[UIControl class]] || [y isKindOfClass:[UILabel class]])) { hasCtl = YES; break; }
                        [st addObjectsFromArray:y.subviews];
                    }
                    BOOL did = NO;
                    if ([x isKindOfClass:[UIVisualEffectView class]]) {
                        if (!hasCtl) { x.hidden = YES; x.alpha = 0; did = YES; }
                    } else if ([x isKindOfClass:[UIImageView class]]) {
                        if (((UIImageView *)x).image && !x.subviews.count) { x.hidden = YES; did = YES; }
                    } else if (!hasCtl) {
                        if (x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.01) { x.backgroundColor = [UIColor clearColor]; did = YES; }
                        if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) { x.layer.backgroundColor = NULL; did = YES; }
                    }
                    if (did) { rn++; if (rcls.length < 200) [rcls appendFormat:@"%@(%.0fx%.0f),", NSStringFromClass([x class]), rr.size.width, rr.size.height]; }
                }
            }
        }
        if (noDescend) continue;
        if (d < 10) {
            int cd = x == iv ? 1 : (ivd >= 0 ? ivd + 1 : -1);
            for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1), @(c == iv ? 0 : cd)]];
        }
    }
    if (dump) {
        self.chatGeomDumped = YES;
        // r27：整个进程只记一次、最多 600 字（r26 每页多条 1400 字，把 40000 字的诊断缓冲挤满）
        static BOOL sDumped = NO;
        if (!sDumped && WCGDiagVerbose()) {   // 0.0-8：详细诊断
            sDumped = YES;
            NSMutableString *line = [NSMutableString stringWithString:@"search chat top dump"];
            for (NSString *l in dumpLines) {
                if (line.length + l.length + 3 > 600) break;
                [line appendFormat:@" | %@", l];
            }
            WCGDiagLog(line);
        }
    }
    self.chatBandCls = bandCls;
    if (bandOut) *bandOut = bandN;
    if (resOut) *resOut = rn;
    if (resClsOut) *resClsOut = rcls.length ? [rcls copy] : nil;
    if (listOut) *listOut = list.length ? [list copy] : @"";
    if (edgeOut) *edgeOut = r22N;
    return n;   // 规则 2 的个数（`search chat top cleared n= list=` 照 r26/r27）；规则 1 / 3 / 4 的个数从参数带出
}
- (void)chatTopClear {
    if (![self isEmbedChat] || self.swiping) return;
    UIViewController *inr = self.inner;
    if (!inr.isViewLoaded) return;
    UIView *iv = inr.view;
    CGFloat W = iv.bounds.size.width;
    if (W < 100) return;
    NSUInteger n = 0;
    UITableView *best = nil;
    BOOL band = NO;
    NSString *bandParent = @"none";
    NSString *geomList = nil;
    NSUInteger gn = 0, bandN = 0, rn = 0, edgeN = 0;
    NSString *rcls = nil;
    // 0.0-8 B3：r23 band / r26 几何 / r22 藏顶部 / r25 residue 一遍做完（各自的条件不变）
    @try { gn = [self chatTopGeom:&geomList band:&bandN parent:&bandParent residue:&rn resCls:&rcls edge:&edgeN]; } @catch (__unused NSException *e) {}
    band = bandN > 0;
    n += bandN + gn + edgeN;
    NSString *gk = [NSString stringWithFormat:@"%lu|%@", (unsigned long)gn, geomList ?: @""];
    if (gn > 0 && ![gk isEqualToString:self.chatGeomLastKey ?: @""] && self.chatGeomLogN < 8) {
        self.chatGeomLogN++;
        WCGDiagLog([NSString stringWithFormat:@"search chat top cleared n=%lu list=%@", (unsigned long)gn, geomList.length ? geomList : @"-"]);
    }
    if (gn > 0) self.chatGeomLastKey = gk;
    @try {
        // r22：找整宽最大的表格（藏顶部那几样的部分 0.0-8 起在 chatTopGeom 里一起做）；遍历范围、次数不变
        NSMutableArray *st = [NSMutableArray arrayWithObject:@[iv, @0]];
        int gd = 0;
        while (st.count && gd++ < 300) {
            NSArray *e = st.lastObject; [st removeLastObject];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != iv) {
                if ([x isKindOfClass:[UITableView class]]) {
                    UITableView *t = (UITableView *)x;
                    if (t.bounds.size.width >= W * 0.9 && (!best || t.bounds.size.height > best.bounds.size.height)) best = t;
                    continue;
                }
                NSString *cn = NSStringFromClass([x class]);
                CGRect r = [x convertRect:x.bounds toView:iv];
                BOOL topBand = r.origin.y <= 4 && r.size.width >= W * 0.9 && r.size.height >= 30 && r.size.height <= 140;
                BOOL edge = ([cn containsString:@"ScrollEdgeEffect"] || [cn containsString:@"BarBackground"]) && r.origin.y < 10;
                BOOL blur = [x isKindOfClass:[UIVisualEffectView class]] && topBand &&
                            (x.superview == iv || [NSStringFromClass([x.superview class]) containsString:@"MagicEmojiLayoutObserverView"]);
                if (edge || blur) continue;   // r22：这些不往里走（已在 chatTopGeom 里藏了）
            }
            if (d < 3) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
        }
    } @catch (__unused NSException *e) {}
    CGFloat inset = -1;
    @try {
        if (best && best.superview) {
            // 表格铺到卡片顶（消息从浮着的按钮下面滚过），上边 inset 让第一条消息在顶栏（68 点）下面 6 点
            CGRect tr = [best.superview convertRect:best.frame toView:self.content];
            if (tr.origin.y > 0.5 && tr.origin.y < 160) {
                CGRect f = best.frame;
                CGFloat dd = tr.origin.y;
                CGRect nf = CGRectMake(f.origin.x, f.origin.y - dd, f.size.width, f.size.height + dd);
                if (!WCGRectNear(f, nf)) best.frame = nf;
                tr = [best.superview convertRect:best.frame toView:self.content];
            }
            CGFloat want = MAX(0, 68 + 6 - tr.origin.y);
            CGFloat adj = best.adjustedContentInset.top;
            if (fabs(want - adj) > 0.5) {
                BOOL atTop = best.contentOffset.y <= -adj + 1;
                UIEdgeInsets ci = best.contentInset;
                ci.top += want - adj;
                best.contentInset = ci;
                if (atTop) best.contentOffset = CGPointMake(best.contentOffset.x, -best.adjustedContentInset.top);
            }
            UIEdgeInsets si = best.verticalScrollIndicatorInsets;
            if (fabs(si.top - best.contentInset.top) > 0.5) { si.top = best.contentInset.top; best.verticalScrollIndicatorInsets = si; }
            n += WCGSearchHideScrollEdge(best);
            inset = best.adjustedContentInset.top;
        }
    } @catch (__unused NSException *e) {}
    @try { [self chatBgClear:best]; } @catch (__unused NSException *e) {}   // r24：行底色、表格底、输入栏后面的灰底
    // r25：顶栏后面剩下的灰底 / 模糊（0.0-8 起在 chatTopGeom 里一起做，这里只记日志）
    if (rn > 0 && rn != self.chatResLastN && self.chatResLogN < 6) {
        self.chatResLogN++;
        WCGDiagLog([NSString stringWithFormat:@"search chat top residue cleared n=%lu cls=%@", (unsigned long)rn, rcls ?: @"?"]);
    }
    self.chatResLastN = rn;
    // r25：band 记类名（不是 found/none）；band / parent 变了单独记（不受 n / inset 来回变的 8 条上限影响）
    NSString *bandDesc = (band && self.chatBandCls) ? self.chatBandCls : @"none";
    NSString *bk = [NSString stringWithFormat:@"%@|%@", bandDesc, bandParent ?: @"none"];
    BOOL bandChanged = ![bk isEqualToString:self.chatBandLogKey ?: @""];
    if (((n != self.chatTopLastN || fabs(inset - self.chatTopLastInset) > 0.5) && self.chatTopLogN < 8) || (bandChanged && self.chatBandLogN < 8)) {
        if (bandChanged) self.chatBandLogN++; else self.chatTopLogN++;
        WCGDiagLog([NSString stringWithFormat:@"search chat top cleared n=%lu band=%@ parent=%@ inset=%.0f table=%@", (unsigned long)n, bandDesc, bandParent ?: @"none", inset, best ? NSStringFromCGRect(best.frame) : @"none"]);
    }
    self.chatBandLogKey = bk;
    self.chatTopLastN = n;
    self.chatTopLastInset = inset;
    self.chatBandLast = band;
}
// r26：笔记原生显示（见 WCGNoteNativeEnabled 上面的说明）
- (void)noteNativeRemove:(BOOL)showFlutter {
    [self.noteNative removeFromSuperview];
    self.noteNative = nil;
    self.noteModels = nil;
    if (showFlutter) {
        UIView *fv = self.noteFlutter;
        if (fv.hidden) fv.hidden = NO;
    }
}
- (void)noteOpenItem:(NSDictionary *)model {
    id obj = model[@"obj"];
    id tgt = self.noteOpenTarget;
    NSString *sn = self.noteOpenSel;
    BOOL ok = NO;
    if (tgt && sn.length && obj) {
        SEL sel = NSSelectorFromString(sn);
        if ([tgt respondsToSelector:sel]) {
            @try { ((void (*)(id, SEL, id))objc_msgSend)(tgt, sel, obj); ok = YES; } @catch (__unused NSException *e) { ok = NO; }
        }
    }
    WCGDiagLog([NSString stringWithFormat:@"search note native open sel=%@ ok=%d kind=%@", sn ?: @"none", ok ? 1 : 0, model[@"kind"] ?: @"?"]);
    if (!ok) {   // 没有打开方法：退回 Flutter 页（用户在 Flutter 里点）
        self.noteNativeOff = YES;
        [self noteNativeRemove:YES];
        WCGShowToast(@"已切回原笔记页");
    }
}
- (void)noteNativeTick:(UIViewController *)top {
    BOOL isNote = top && [NSStringFromClass([top class]) containsString:@"WeNoteFlutter"];
    if (!WCGNoteNativeEnabled() || !isNote || self.noteNativeOff || !self.content) {
        if (self.noteNative) [self noteNativeRemove:YES];
        if (!isNote) { self.noteNativeTried = NO; self.noteNativeTries = 0; self.noteNativeOff = NO; }
        return;
    }
    if (top != self.noteVC) { [self noteNativeRemove:YES]; self.noteVC = top; self.noteNativeTried = NO; self.noteNativeTries = 0; }
    UIView *fv = self.noteFlutter;
    if (!fv || ![fv isDescendantOfView:top.view]) { fv = top.isViewLoaded ? WCGNoteFindFlutter(top.view) : nil; self.noteFlutter = fv; }
    if (self.noteNative) {
        // 已建：保持 FlutterView 藏着、视图在内容层最上面、宽度变了重建
        if (fv && !fv.hidden) fv.hidden = YES;
        if (self.noteNative.superview != self.content) [self.content addSubview:self.noteNative];
        else if (self.content.subviews.lastObject != self.noteNative) [self.content bringSubviewToFront:self.noteNative];
        WCGSetFrameIfNeeded(self.noteNative, self.content.bounds);
        if (fabs(self.content.bounds.size.width - self.noteNativeW) < 0.5) return;
        [self noteNativeRemove:NO];
    }
    if (self.noteNativeTried && !self.noteModels) {
        if (self.noteNativeTries >= 6 || ![self every:20 name:@"noteNative"]) return;   // 数据可能还没好：每 20 帧再试，最多 6 次
    }
    self.noteNativeTried = YES;
    self.noteNativeTries++;
    // 数据：_favItem._dataList → _dataWrap.m_dataList → m_lazyDownloadDatas
    id fav = WCGObjGet(top, @"favItem");
    id wrap = WCGObjGet(top, @"dataWrap");
    NSString *src = @"none";
    NSArray *list = WCGObjArr(fav, @[@"dataList"]);
    if (list) src = @"favItem.dataList";
    if (!list) { list = WCGObjArr(wrap, @[@"m_dataList", @"dataList"]); if (list) src = @"dataWrap.m_dataList"; }
    if (!list) {
        for (id o in @[top, wrap ?: [NSNull null], fav ?: [NSNull null]]) {
            if (o == [NSNull null]) continue;
            list = WCGObjArr(o, @[@"m_lazyDownloadDatas", @"lazyDownloadDatas"]);
            if (list) { src = [NSString stringWithFormat:@"%@.m_lazyDownloadDatas", NSStringFromClass([o class])]; break; }
        }
    }
    NSMutableArray *flat = [NSMutableArray array];
    if (list) WCGNoteCollect(list, flat, 0);
    if (self.noteNativeTries == 1 || (flat.count && !self.noteModels)) {
        id first = flat.firstObject ?: list.firstObject;
        WCGDiagLog(WCGNoteCap([NSString stringWithFormat:@"search note data field src=%@ n=%lu/%lu cls=%@ keys=%@", src, (unsigned long)list.count, (unsigned long)flat.count,
            first ? NSStringFromClass(object_getClass(first)) : @"-", WCGNoteKeysOf(first)]));
    }
    NSMutableArray *models = [NSMutableArray array];
    for (id el in flat) { NSDictionary *m = WCGNoteItemModel(el); if (m) [models addObject:m]; }
    if (!models.count) {
        if (self.noteNativeTries >= 6) WCGDiagLog([NSString stringWithFormat:@"search note native items=0 types=- opener=- src=%@ (keep flutter)", src]);
        return;   // 读不到 / 空：保持 Flutter 卡片
    }
    // 打开方法
    NSMutableString *cl = [NSMutableString string];
    id best = nil; NSString *bestSel = nil; int bestScore = 0;
    id aff = WCGObjGet(top, @"affDelegateLogic"), fi = WCGObjGet(top, @"flutterInstance");
    NSArray *owners = @[@[@"vc", top], @[@"aff", aff ?: [NSNull null]], @[@"flutter", fi ?: [NSNull null]]];
    for (NSArray *ow in owners) {
        id o = ow[1];
        if (o == [NSNull null]) continue;
        NSArray *cs = WCGNoteSelCands(o, [o isKindOfClass:[UIViewController class]] ? [UIViewController class] : [NSObject class]);
        if (cl.length < 700) [cl appendFormat:@"%@(%@):", ow[0], NSStringFromClass([o class])];
        for (NSArray *c in cs) {
            NSString *sn = c[0];
            if (cl.length < 700) [cl appendFormat:@"%@,", sn];
            if ([c[1] intValue] != 3) continue;   // 只认一个参数的
            Method m = class_getInstanceMethod(object_getClass(o), NSSelectorFromString(sn));
            char at[16] = {0};
            if (m) method_getArgumentType(m, 2, at, sizeof(at));
            if (at[0] != '@') continue;
            NSString *l = sn.lowercaseString;
            if (!([l containsString:@"open"] || [l containsString:@"preview"])) continue;
            int sc = 0;
            if ([l containsString:@"item"]) sc += 3;
            if ([l containsString:@"data"]) sc += 2;
            if ([l containsString:@"file"] || [l containsString:@"attach"]) sc += 1;
            if (sc > bestScore) { bestScore = sc; best = o; bestSel = sn; }
        }
        if (cl.length < 700) [cl appendString:@" "];
    }
    self.noteOpenTarget = best; self.noteOpenSel = bestSel;
    {   // r27：整个进程一次、≤300 字
        static BOOL sOpenerLogged = NO;
        if (!sOpenerLogged && WCGDiagVerbose()) {   // 0.0-8：详细诊断
            sOpenerLogged = YES;
            NSString *ol = [NSString stringWithFormat:@"search note opener cands %@", cl];
            WCGDiagLog(ol.length > 300 ? [ol substringToIndex:300] : ol);
        }
    }
    // 建视图
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:self.content.bounds];
    sv.backgroundColor = [UIColor clearColor];
    sv.alwaysBounceVertical = YES;
    sv.tag = kWCGTagNoteNative;
    sv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    CGFloat W = self.content.bounds.size.width, x0 = 18, cw = W - 36, y = 12;
    NSString *lastSender = nil;
    NSMutableSet *types = [NSMutableSet set];
    for (NSDictionary *m in models) {
        NSString *kind = m[@"kind"];
        [types addObject:[NSString stringWithFormat:@"%@%@", kind, m[@"type"]]];
        NSString *sender = m[@"sender"];
        if (sender.length && ![sender isEqualToString:lastSender ?: @""]) {
            UILabel *sl = [[UILabel alloc] initWithFrame:CGRectMake(x0, y, cw, 18)];
            sl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
            sl.textColor = [UIColor secondaryLabelColor];
            sl.text = [sender hasSuffix:@":"] || [sender hasSuffix:@"："] ? sender : [sender stringByAppendingString:@":"];
            [sv addSubview:sl];
            y += 22;
            lastSender = sender;
        }
        if ([kind isEqualToString:@"file"]) {
            UIVisualEffectView *card = WCGMakeGlassView(UIBlurEffectStyleSystemThinMaterial);
            card.frame = CGRectMake(x0, y, cw, 72);
            card.layer.cornerRadius = 18; card.layer.cornerCurve = kCACornerCurveContinuous; card.clipsToBounds = YES;
            card.layer.borderWidth = 0.5; card.layer.borderColor = WCGSearchTileBorder().CGColor;
            UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"doc.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightRegular]]];
            ic.tintColor = WCGAccentColor(); ic.contentMode = UIViewContentModeCenter;
            ic.frame = CGRectMake(12, 14, 44, 44);
            [card.contentView addSubview:ic];
            UILabel *nl = [[UILabel alloc] initWithFrame:CGRectMake(64, 14, cw - 76, 22)];
            nl.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium]; nl.textColor = [UIColor labelColor];
            nl.lineBreakMode = NSLineBreakByTruncatingMiddle;
            nl.text = m[@"title"] ?: (m[@"desc"] ?: @"文件");
            [card.contentView addSubview:nl];
            UILabel *ml = [[UILabel alloc] initWithFrame:CGRectMake(64, 38, cw - 76, 18)];
            ml.font = [UIFont systemFontOfSize:13]; ml.textColor = [UIColor secondaryLabelColor];
            NSString *fmt = [m[@"fmt"] uppercaseString];
            NSString *sz = WCGNoteSizeText([m[@"size"] longLongValue]);
            ml.text = fmt.length && sz.length ? [NSString stringWithFormat:@"%@ · %@", fmt, sz] : (fmt.length ? fmt : (sz ?: @""));
            [card.contentView addSubview:ml];
            objc_setAssociatedObject(card, &kWCGNoteItemKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [card addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[WCGNoteNativeTarget shared] action:@selector(fileTap:)]];
            [sv addSubview:card];
            y += 72 + 12;
            continue;
        }
        if ([kind isEqualToString:@"image"] || [kind isEqualToString:@"video"]) {
            UIImage *im = nil;
            for (NSString *pk in @[@"thumb", @"path"]) {
                NSString *pp = m[pk];
                if (!im && pp.length && [[NSFileManager defaultManager] fileExistsAtPath:pp]) im = [UIImage imageWithContentsOfFile:pp];
            }
            if (im && im.size.width > 1 && im.size.height > 1) {
                CGFloat iw = MIN(cw, 240), ih = MIN(320, iw * im.size.height / im.size.width);
                UIImageView *iv2 = [[UIImageView alloc] initWithFrame:CGRectMake(x0, y, iw, ih)];
                iv2.image = im; iv2.contentMode = UIViewContentModeScaleAspectFill; iv2.clipsToBounds = YES;
                iv2.layer.cornerRadius = 12; iv2.layer.cornerCurve = kCACornerCurveContinuous;
                if ([kind isEqualToString:@"video"]) {
                    UIImageView *pl = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.circle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:34 weight:UIImageSymbolWeightRegular]]];
                    pl.tintColor = [UIColor whiteColor]; pl.frame = iv2.bounds; pl.contentMode = UIViewContentModeCenter;
                    [iv2 addSubview:pl];
                }
                objc_setAssociatedObject(iv2, &kWCGNoteItemKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                iv2.userInteractionEnabled = YES;
                [iv2 addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[WCGNoteNativeTarget shared] action:@selector(fileTap:)]];
                [sv addSubview:iv2];
                y += ih + 12;
                continue;
            }
        }
        NSString *text = m[@"text"];
        if (!text.length) text = [kind isEqualToString:@"image"] ? @"[图片]" : ([kind isEqualToString:@"video"] ? @"[视频]" : nil);
        if (!text.length) continue;
        UILabel *tl = [[UILabel alloc] init];
        tl.numberOfLines = 0;
        tl.font = [UIFont systemFontOfSize:16];
        tl.textColor = [UIColor labelColor];
        tl.text = text;
        CGSize fs = [tl sizeThatFits:CGSizeMake(cw, CGFLOAT_MAX)];
        tl.frame = CGRectMake(x0, y, cw, ceil(fs.height));
        tl.userInteractionEnabled = YES;
        objc_setAssociatedObject(tl, &kWCGNoteTextKey, text, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [tl addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:[WCGNoteNativeTarget shared] action:@selector(textPress:)]];
        [sv addSubview:tl];
        y += ceil(fs.height) + 12;
    }
    sv.contentSize = CGSizeMake(W, y + 24);
    [self.content addSubview:sv];
    self.noteNative = sv;
    self.noteNativeW = W;
    self.noteModels = models;
    if (fv) fv.hidden = YES;
    if (!self.titleLabel.text.length) self.titleLabel.text = @"笔记";
    WCGDiagLog([NSString stringWithFormat:@"search note native items=%lu types=%@ opener=%@ src=%@ flutter=%@", (unsigned long)models.count,
        [[types allObjects] componentsJoinedByString:@","], bestSel ?: @"none", src, fv ? @"hidden" : @"none"]);
}
// r25：子页（MsgBrowserTabController 文件/链接/笔记/音乐 等）比主面板白：
// 1) 卡片玻璃 self.bg 用和主面板大玻璃 gWCGSearchSheetBg 同一个 effect 对象，底色 / contentView 底色 / alpha 也一样；
// 2) 卡片自带的不透明底 9469 上有图时它自己的白底色去掉；内容层、子页里整宽（≥90%）且高 ≥30% 的容器上的白 / 半透明白底去掉（单元格、表格里面不碰）；
// 3) 微信在子页底部加的 UIView(424x84) > UIVisualEffectView(424x84)：只在它是空的（里面没有控件、按钮、文字、有图的图片）时藏掉，外面那层只清底色。
- (void)subBgMatch {
    if (self.plain || [self isEmbedChat] || !self.content) return;
    UIViewController *inr = self.inner;
    if (!inr.isViewLoaded) return;
    // r26：底部那块空模糊（MsgBrowser 的 UIView(424x84) > UIVisualEffectView）记住了：每次都看，又出现且还是空的就再藏（便宜）
    UIView *bev = self.subBottomEV;
    if (bev && bev.window && !bev.hidden && [bev isDescendantOfView:inr.view]) {
        bev.hidden = YES; bev.alpha = 0;
        if (self.subBottomLogN < 4) { self.subBottomLogN++; WCGDiagLog(@"search sub page bottom effect re-hidden"); }
    }
    // r26：整遍只在布局变了时跑（内容层尺寸、页面类、根视图下 2 层的子视图个数、顶上的控制器；viewDidLayoutSubviews 置脏）
    UIViewController *stop = [inr isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)inr topViewController] : inr;
    NSUInteger cnt = 0;
    for (UIView *a in inr.view.subviews) { cnt++; cnt += a.subviews.count; }
    NSString *sig = [NSString stringWithFormat:@"%@|%p|%lu|%.0fx%.0f|%d", NSStringFromClass([stop class]), (__bridge void *)stop, (unsigned long)cnt,
        self.content.bounds.size.width, self.content.bounds.size.height, (int)self.traitCollection.userInterfaceStyle];
    if (!self.subBgDirty && [sig isEqualToString:self.subBgSig ?: @""]) return;
    self.subBgDirty = NO;
    self.subBgSig = sig;
    self.subBgRuns++;
    NSUInteger extra = 0, bottom = 0;
    NSString *effDesc = @"none", *tint = @"none";
    UIVisualEffectView *mb = [gWCGSearchSheetBg isKindOfClass:[UIVisualEffectView class]] ? (UIVisualEffectView *)gWCGSearchSheetBg : nil;
    UIVisualEffectView *cb = [self.bg isKindOfClass:[UIVisualEffectView class]] ? (UIVisualEffectView *)self.bg : nil;
    if (cb) {
        extra += WCGSearchPanelGlassApply(cb);   // r26：同一个函数（效果、淡色、alpha）
        if (mb) extra += WCGSearchPanelGlassApply(mb);
        effDesc = WCGEffectDesc(cb.effect);
        tint = WCGColorKey(cb.contentView.backgroundColor) ?: (WCGColorKey(cb.backgroundColor) ?: @"none");
        if (mb && cb.effect == mb.effect) effDesc = [effDesc stringByAppendingString:@"(=main)"];
        NSString *uk = [NSString stringWithFormat:@"%@|%@|%@|%@", WCGEffectDesc(mb.effect), WCGColorKey(mb.contentView.backgroundColor) ?: @"-", effDesc, tint];
        if (![uk isEqualToString:self.subUnifyKey ?: @""] && self.subUnifyLogN < 6) {
            self.subUnifyLogN++;
            WCGDiagLog([NSString stringWithFormat:@"search bg unify main=%@/%@ sub=%@/%@ alpha=%.2f/%.2f tint=%@ mainBg=%@ subBg=%@", mb ? WCGEffectDesc(mb.effect) : @"none",
                mb ? (WCGColorKey(mb.contentView.backgroundColor) ?: @"-") : @"-", WCGEffectDesc(cb.effect), tint, mb ? (double)mb.alpha : -1.0, (double)cb.alpha, tint,
                WCGColorKey(mb.backgroundColor) ?: @"-", WCGColorKey(cb.backgroundColor) ?: @"-"]);
        }
        self.subUnifyKey = uk;
    }
    UIView *back = self.cardBack;
    if (back && WCGColorVisible(back.backgroundColor)) {
        BOOL hasImg = NO;
        for (UIView *x in back.subviews) if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image) hasImg = YES;
        if (hasImg) { back.backgroundColor = [UIColor clearColor]; extra++; }
    }
    if (WCGColorVisible(self.content.backgroundColor)) { self.content.backgroundColor = [UIColor clearColor]; extra++; }
    UIView *iv = inr.view;
    CGFloat W = self.content.bounds.size.width, H = self.content.bounds.size.height;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[iv, @0]];
    int gd = 0;
    while (st.count && gd++ < 400) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag >= kWCGTagSkipLo && x.tag <= kWCGTagSkipHiR25) continue;
        if ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UICollectionViewCell class]] || [x isKindOfClass:[UIControl class]] ||
            [x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UIImageView class]]) continue;
        UIView *ps = x.superview ?: iv;
        CGRect r = [ps convertRect:x.frame toView:self.content];
        if ([x isKindOfClass:[UIVisualEffectView class]]) {
            BOOL atBottom = CGRectGetMaxY(r) >= H - 4 && r.size.width >= W * 0.9 && r.size.height >= 30 && r.size.height <= 140;
            if (atBottom && !x.hidden) {
                BOOL empty = YES;
                NSMutableArray *s2 = [NSMutableArray arrayWithArray:((UIVisualEffectView *)x).contentView.subviews];
                int g2 = 0;
                while (s2.count && g2++ < 80 && empty) {
                    UIView *y = s2.lastObject; [s2 removeLastObject];
                    if (y.hidden) continue;
                    if ([y isKindOfClass:[UIControl class]] || [y isKindOfClass:[UILabel class]] || [y isKindOfClass:[UITextView class]] ||
                        ([y isKindOfClass:[UIImageView class]] && ((UIImageView *)y).image) || [NSStringFromClass([y class]) containsString:@"Button"]) { empty = NO; break; }
                    [s2 addObjectsFromArray:y.subviews];
                }
                if (empty) {
                    x.hidden = YES; x.alpha = 0; bottom++;
                    self.subBottomEV = x;   // r26：记住，再出现就再藏
                    UIView *p = x.superview;
                    if (p && p != iv && p.subviews.count == 1 && WCGColorVisible(p.backgroundColor)) p.backgroundColor = [UIColor clearColor];
                }
            }
            continue;
        }
        if ([x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) {
            if (WCGColorVisible(x.backgroundColor) && WCGIsWhiteishAny(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; extra++; }
            continue;   // 里面的单元格不碰
        }
        if (r.size.width >= W * 0.9 && r.size.height >= H * 0.3) {
            // r26：整块底色不管什么颜色都清（主面板也是全清），密度只由统一的淡色给
            if (WCGColorVisible(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; extra++; }
            if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) { x.layer.backgroundColor = NULL; extra++; }
        }
        if (d < 5) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
    }
    self.subBgExtra += extra;
    NSString *key = [NSString stringWithFormat:@"%@|%@|%lu", effDesc, tint, (unsigned long)bottom];
    if (extra > 0 && self.subBgLogN < 3) {   // r27：只在这一遍真清掉了东西时记，每页最多 3 条
        self.subBgLogN++;
        // r26：extraRemoved 是这一遍清掉的个数（不再累计）；run= 第几遍，total= 累计
        WCGDiagLog([NSString stringWithFormat:@"search sub page bg match effect=%@ tint=%@ extraRemoved=%lu bottomHidden=%lu run=%lu total=%lu cls=%@", effDesc, tint, (unsigned long)extra, (unsigned long)bottom,
            (unsigned long)self.subBgRuns, (unsigned long)self.subBgExtra, NSStringFromClass([inr class])]);
    }
    self.subBgLogKey = key;
}
// r24：套进卡片的聊天页：行玻璃拿掉，单元格 / contentView / 表格 / 表格 backgroundView / 表格到根视图的容器底色清掉，输入栏后面的灰底清掉。
// 微信定位后那一条消息的短暂高亮保留：出现后 1.6 秒内，只有一行和别的行颜色不同（独一份）的不动；正在做动画的单元格不动；过了 1.6 秒还留着的灰底清掉。
- (void)chatBgClear:(UITableView *)tbl {
    if (![self isEmbedChat]) return;
    UIView *iv = self.inner.isViewLoaded ? self.inner.view : nil;
    if (!iv) return;
    NSUInteger n = 0, rg = 0;
    BOOL early = (CACurrentMediaTime() - self.appearAt) < 1.6;
    if (tbl) {
        if (WCGColorVisible(tbl.backgroundColor)) { tbl.backgroundColor = [UIColor clearColor]; n++; }
        UIView *bv = tbl.backgroundView;
        if (bv && WCGColorVisible(bv.backgroundColor)) { bv.backgroundColor = [UIColor clearColor]; n++; }
        if ([tbl isDescendantOfView:iv]) for (UIView *x = tbl.superview; x && x != self.content; x = x.superview) {
            if (WCGColorVisible(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; n++; }
            if (x == iv) break;
        }
        NSArray *cells = tbl.visibleCells;
        NSCountedSet *ck = [NSCountedSet set], *vk = [NSCountedSet set];
        if (early) for (UITableViewCell *cl in cells) {
            NSString *a = WCGColorKey(cl.backgroundColor), *b = WCGColorKey(cl.contentView.backgroundColor);
            if (a) [ck addObject:a];
            if (b) [vk addObject:b];
        }
        for (UITableViewCell *cl in cells) {
            NSUInteger r = WCGChatRowGlassRemove(cl);
            rg += r;
            if (cl.layer.animationKeys.count || cl.contentView.layer.animationKeys.count) continue;   // 微信的高亮动画正在播
            NSString *a = WCGColorKey(cl.backgroundColor), *b = WCGColorKey(cl.contentView.backgroundColor);
            if (a && !(early && cells.count >= 3 && [ck countForObject:a] == 1)) { cl.backgroundColor = [UIColor clearColor]; n++; }
            if (b && !(early && cells.count >= 3 && [vk countForObject:b] == 1)) { cl.contentView.backgroundColor = [UIColor clearColor]; n++; }
        }
    }
    self.chatRowGlassRemoved += rg;
    // 输入栏（MMInputToolView）：找到缓存；它自己和往上到根视图之间整宽的容器、以及容器里在它这一截（及下面）的整宽底
    UIView *tool = self.chatTool;
    if (tool && (![tool isDescendantOfView:iv] || !tool.window || tool.hidden)) { tool = nil; self.chatTool = nil; }   // r26：不在窗口里的（微信留着的另一个）不算；r27：缓存也清掉
    if (!tool && self.chatToolScanN < 60 && [self every:6 name:@"chatTool"]) {
        self.chatToolScanN++;
        Class tc = NSClassFromString(@"MMInputToolView");
        // r26：先问聊天页自己（常见键 / 实例变量），再从聊天页视图按层找（≤8 层），要在窗口里、看得见的
        for (NSString *k in @[@"inputToolView", @"m_inputToolView", @"toolView", @"m_toolView"]) {
            if (tool) break;
            BOOL has = [self.inner respondsToSelector:NSSelectorFromString(k)] || class_getInstanceVariable([self.inner class], k.UTF8String) != NULL ||
                       class_getInstanceVariable([self.inner class], [@"_" stringByAppendingString:k].UTF8String) != NULL;
            if (!has) continue;
            id o = nil;
            @try { o = [self.inner valueForKey:k]; } @catch (__unused NSException *e) { o = nil; }
            if (tc && [o isKindOfClass:tc] && [(UIView *)o window] && [(UIView *)o isDescendantOfView:iv]) tool = o;   // r27：也要在这张卡片的聊天页里
        }
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[iv, @0]];
        NSUInteger qi = 0;
        while (qi < q.count && qi < 1500 && !tool) {
            NSArray *e = q[qi++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (tc && [x isKindOfClass:tc]) { if (x.window && !x.hidden) { tool = x; break; } continue; }   // r27：不在窗口里的不要（r26 把它缓存成 chatTool）
            if (d >= 8 || [x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;
            for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
        }
        self.chatTool = tool;   // r27：只缓存在窗口里的
    }
    if (tool && !WCGChatInputLiveEmbed(tool)) tool = nil;   // r27：清底 / 玻璃只给「现在这张、在窗口里的」卡片聊天页的输入栏
    NSUInteger bar = 0;
    if (tool) {
        CGFloat TW = tool.bounds.size.width;
        @try { WCGChatInputGlassApplyEx(tool, @"host"); } @catch (__unused NSException *e) {}   // r25：按钮圆玻璃 + 输入框胶囊玻璃；r26：卡片页就是套进来的聊天页 → gate=host
        if (WCGColorVisible(tool.backgroundColor)) { tool.backgroundColor = [UIColor clearColor]; bar++; }
        if (tool.layer.backgroundColor && CGColorGetAlpha(tool.layer.backgroundColor) > 0.01) { tool.layer.backgroundColor = NULL; bar++; }
        for (UIView *c in tool.subviews) {
            bar += WCGChatBarBgClear(c, TW);
            if (!WCGChatBarKeep(c) && ![c isKindOfClass:[UIVisualEffectView class]]) for (UIView *c2 in c.subviews) bar += WCGChatBarBgClear(c2, TW);
        }
        UIView *child = tool;
        int lv = 0;
        for (UIView *A = tool.superview; A && lv < 4; A = A.superview, lv++) {
            if (A == iv || A.bounds.size.height >= iv.bounds.size.height * 0.6) break;
            if (A.bounds.size.width >= TW * 0.9) {
                if (WCGColorVisible(A.backgroundColor)) { A.backgroundColor = [UIColor clearColor]; bar++; }
                for (UIView *c in A.subviews) {
                    if (c == child || c.frame.origin.y < child.frame.origin.y - 2) continue;
                    bar += WCGChatBarBgClear(c, TW);
                }
            }
            child = A;
        }
        // 输入栏所在的那一层（tool 往上第一个是根视图 / 大视图的层）：tool 同层、在它下面的整宽底条（安全区那截）
        UIView *P = child.superview;
        if (P && (P == iv || P.bounds.size.height >= iv.bounds.size.height * 0.6)) {
            for (UIView *c in P.subviews) {
                if (c == child || [c isKindOfClass:[UITableView class]] || c.frame.origin.y < child.frame.origin.y - 2) continue;
                if (c.bounds.size.height > child.bounds.size.height * 3) continue;
                bar += WCGChatBarBgClear(c, TW);
            }
        }
    }
    n += bar;
    if ((n != self.chatBgLastN || rg != self.chatBgLastRG) && (n || rg) && self.chatBgLogN < 8) {
        self.chatBgLogN++;
        WCGDiagLog([NSString stringWithFormat:@"search chat cell bg cleared n=%lu rowGlassRemoved=%lu bar=%lu tool=%@ early=%d", (unsigned long)n, (unsigned long)self.chatRowGlassRemoved, (unsigned long)bar, tool ? NSStringFromClass([tool class]) : @"none", early]);
    }
    self.chatBgLastN = n;
    self.chatBgLastRG = rg;
}
// r24：单元格自己布局 / 重用时马上清（高亮那 1.6 秒内交给 chatBgClear 判断）
- (void)chatCellClear:(UITableViewCell *)cl {
    if (![self isEmbedChat] || !cl) return;
    NSUInteger r = WCGChatRowGlassRemove(cl);
    self.chatRowGlassRemoved += r;
    if ((CACurrentMediaTime() - self.appearAt) < 1.6) return;
    if (cl.layer.animationKeys.count || cl.contentView.layer.animationKeys.count) return;
    if (WCGColorVisible(cl.backgroundColor)) cl.backgroundColor = [UIColor clearColor];
    if (WCGColorVisible(cl.contentView.backgroundColor)) cl.contentView.backgroundColor = [UIColor clearColor];
}
// r22：右滑 / 返回时一起移动的视图（卡片自带底、玻璃、内容、顶栏按钮、成员搜索胶囊）
- (NSArray *)movingViews {
    NSMutableArray *mv = [NSMutableArray array];
    for (UIView *x in @[self.cardBack ?: [NSNull null], self.bg ?: [NSNull null], self.content ?: [NSNull null], self.backBtn ?: [NSNull null], self.closeBtn ?: [NSNull null], self.rightBtn ?: [NSNull null],
                        self.rightGlass ?: [NSNull null], self.leftBtn ?: [NSNull null], self.leftGlass ?: [NSNull null], self.titleGlass ?: [NSNull null], self.titleLabel ?: [NSNull null],
                        self.memberCap ?: [NSNull null]])
        if ((id)x != [NSNull null]) [mv addObject:x];
    return mv;
}
// r22：上一页（推进来那一刻拍的窗口图）满不透明度垫在卡片下面、暗层上面；卡片自己的不透明底挡住它，不会透出来
// r23：1) 上一页是卡片页：它真正的 view（真玻璃 + 真内容）临时放到当前卡片下面，模糊是实时的；提交后导航 pop 自己把它收回去，取消时拿掉。
//      2) 主面板：按推入时记下的重建真 UIVisualEffectView（同一个效果对象、同 frame、同圆角），只有内容的截图叠在上面。
//      3) 都不行才用 r22 的整窗截图。不加暗层、阴影、交叉淡入。
- (void)showPrev {
    if (!self.isViewLoaded) return;
    UIWindow *w = self.view.window;
    UIView *below = self.cardBack ?: self.bg;
    BOOL below2 = below && below.superview == self.view;
    self.prevLive = NO;
    WCGSearchCardHost *ph = self.prevHost;
    UINavigationController *nav = self.navigationController;
    if (ph && ph != self && ph.isViewLoaded && nav && [nav.viewControllers containsObject:ph] && !ph.view.window && below2) {
        @try {
            UIView *pvw = ph.view;
            self.prevLiveFrame = pvw.frame;
            pvw.transform = CGAffineTransformIdentity;
            pvw.frame = self.view.bounds;
            pvw.alpha = 1; pvw.hidden = NO;
            [self.view insertSubview:pvw belowSubview:below];
            [pvw layoutIfNeeded];
            self.prevLive = pvw.superview == self.view;
        } @catch (__unused NSException *e) { self.prevLive = NO; }
        if (self.prevLive) {
            UIVisualEffect *pe = [ph.bg isKindOfClass:[UIVisualEffectView class]] ? ((UIVisualEffectView *)ph.bg).effect : nil;
            WCGDiagLog([NSString stringWithFormat:@"search pop backing live=1 effect=%@ snap=0 prev=%@", WCGEffectDesc(pe), NSStringFromClass([ph.inner class])]);
            return;
        }
    }
    if (self.prevContent && self.prevGlass.count) {
        UIView *pg = self.prevBack;
        if (!pg) { pg = [[UIView alloc] initWithFrame:CGRectZero]; pg.userInteractionEnabled = NO; pg.backgroundColor = [UIColor clearColor]; pg.tag = kWCGTagPrevGlass; self.prevBack = pg; }
        pg.frame = w ? [self.view convertRect:w.bounds fromView:w] : self.view.bounds;
        for (UIView *x in [pg.subviews copy]) [x removeFromSuperview];
        if (below2) [self.view insertSubview:pg belowSubview:below];
        else [self.view insertSubview:pg atIndex:(NSInteger)MIN((NSUInteger)2, self.view.subviews.count)];
        NSUInteger made = 0;
        for (NSDictionary *d in self.prevGlass) { UIVisualEffectView *gv = WCGGlassFromRecord(d, pg); if (gv) { [pg addSubview:gv]; made++; } }
        UIImageView *pv = self.prevView;
        if (!pv) { pv = [[UIImageView alloc] initWithImage:self.prevContent]; pv.userInteractionEnabled = NO; pv.tag = kWCGTagPrevSnap; self.prevView = pv; }
        else if (pv.image != self.prevContent) pv.image = self.prevContent;
        pv.frame = pg.bounds; pv.alpha = 1; pv.hidden = NO;
        [pg addSubview:pv];
        WCGDiagLog([NSString stringWithFormat:@"search pop backing live=0 effect=%@ snap=1 glass=%lu r=%.0f", self.prevEffectCls ?: @"?", (unsigned long)made, [self.prevGlass.firstObject[@"r"] doubleValue]]);
        return;
    }
    if (!self.prevSnap) return;
    UIImageView *pv = self.prevView;
    if (!pv) { pv = [[UIImageView alloc] initWithImage:self.prevSnap]; pv.userInteractionEnabled = NO; pv.tag = kWCGTagPrevSnap; self.prevView = pv; }
    else if (pv.image != self.prevSnap) pv.image = self.prevSnap;
    pv.frame = w ? [self.view convertRect:w.bounds fromView:w] : self.view.bounds;
    pv.alpha = 1; pv.hidden = NO;
    if (below2) [self.view insertSubview:pv belowSubview:below];
    else [self.view insertSubview:pv atIndex:(NSInteger)MIN((NSUInteger)2, self.view.subviews.count)];
    WCGDiagLog(@"search pop backing live=0 effect=none snap=1 full=1");
}
// r23：提交或取消后：截图、重建的玻璃拿掉；借来的上一页真视图：还在我们这里（取消）就拿掉、frame 复原，
// 已经被导航收回去（提交 pop）就不动。卡片自己的层右滑只改 transform，复位在调用处。
- (void)hidePrev {
    [self.prevView removeFromSuperview];
    [self.prevBack removeFromSuperview];
    if (self.prevLive) {
        WCGSearchCardHost *ph = self.prevHost;
        if (ph.isViewLoaded && ph.view.superview == self.view) {
            [ph.view removeFromSuperview];
            ph.view.frame = self.prevLiveFrame;
        }
        self.prevLive = NO;
    }
}
// r23：提交（无动画 pop）时盖在窗口上的东西：用真视图时什么都不盖（盖截图会让模糊变弱一下）；
// 用重建玻璃时把聊天截图 + 暗层 + 重建的玻璃 + 内容截图整组搬到窗口上（玻璃下面是同样的东西，模糊一样），0.05 秒后拿掉；都没有就 r22 的截图。
- (UIView *)popCover:(BOOL *)skip {
    if (skip) *skip = NO;
    if (self.prevLive) { if (skip) *skip = YES; return nil; }
    UIWindow *w = self.view.window;
    UIView *pg = self.prevBack;
    if (!w || !pg || pg.superview != self.view) return nil;
    UIView *cv = [[UIView alloc] initWithFrame:w.bounds];
    cv.userInteractionEnabled = YES;
    UIImageView *bd = [[UIImageView alloc] initWithImage:self.backdrop];
    bd.frame = cv.bounds;
    [cv addSubview:bd];
    UIView *dim = [[UIView alloc] initWithFrame:cv.bounds];
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.22];
    [cv addSubview:dim];
    CGRect pr = [self.view convertRect:pg.frame toView:w];
    [pg removeFromSuperview];
    pg.frame = pr;
    [cv addSubview:pg];
    [w addSubview:cv];
    self.prevBack = nil; self.prevView = nil;   // 已经交给窗口上的这一组了，hidePrev 不再碰它们（0.05 秒后整组拿掉）
    if (skip) *skip = YES;
    return cv;
}
// ================= r26：面板里右滑返回不再换截图 =================
// r25 设备：上一页是卡片页（聊天 / 笔记 / 文件）时日志 `live=0 effect=none snap=1 full=1` + `end swap bgMatch=snap`（截图收尾就是那一下闪），
// 主面板 `live=0 effect=UIGlassEffect snap=1 glass=4`。改为一开始就把真的上一页放进来（布局好、alpha 1、同样的玻璃底），跟手时上一页视差 −30% → 0，
// 松手弹簧（阻尼 0.9、约 0.35 秒）收尾，取消弹回；没有截图、不淡入淡出、不换，也不加暗层 / 阴影。
//  (a) 上一页是卡片页：它的 view（prevHost，没有就取导航里自己下面那一个）临时插到当前卡片的 cardBack 下面；提交 = 无动画 pop，导航自己收回去。
//  (b) 上一页是主面板（卡片显示时它在 presentation 容器里、不在窗口上）：容器里暗层上面的各层（搜索页、大玻璃、把手、‹ ✕、搜索胶囊、⋯）
//      原样搬到当前卡片 cardBack 下面（下面是同一张聊天图 + 同样 0.22 暗层）；提交时连同这张聊天图 + 暗层整组搬到窗口上（还是真视图），
//      无动画 pop，等容器回到窗口里再原位放回去、整组拿掉。取消 = 原位放回。
//  都不行才走 r25 的 showPrev（截图）。
- (BOOL)prevLiveActive { return self.prevLive || self.prevMainLive; }
- (BOOL)prevLiveBegin {
    self.prevLive = NO; self.prevMainLive = NO; self.prevParallax = nil; self.prevMainRecs = nil; self.popNoCover = NO;
    if (!self.isViewLoaded || !self.view.window) return NO;
    UIView *below = self.cardBack ?: self.bg;
    NSString *why = nil;
    if (!below || below.superview != self.view) why = @"no-below";
    UINavigationController *nav = self.navigationController;
    NSArray *vcs = nav.viewControllers;
    WCGSearchCardHost *ph = self.prevHost;
    NSUInteger me = [vcs indexOfObject:self];
    if ((!ph || ![vcs containsObject:ph]) && me != NSNotFound && me > 0 && [vcs[me - 1] isKindOfClass:[WCGSearchCardHost class]]) ph = vcs[me - 1];
    if (!why && ph && ph != self && [vcs containsObject:ph]) {
        @try {
            UIView *pvw = ph.view;
            self.prevLiveFrame = pvw.frame;
            pvw.transform = CGAffineTransformIdentity;
            pvw.frame = self.view.bounds;
            pvw.alpha = 1; pvw.hidden = NO;
            [self.view insertSubview:pvw belowSubview:below];
            [pvw setNeedsLayout];
            [pvw layoutIfNeeded];
            @try { [ph refresh]; } @catch (__unused NSException *e2) {}
            self.prevLive = pvw.superview == self.view;
        } @catch (__unused NSException *e) { self.prevLive = NO; }
        if (self.prevLive) {
            self.prevParallax = @[ph.view];
            WCGDiagLog([NSString stringWithFormat:@"search pop live prev=%@ snap=0 anim=spring via=card", NSStringFromClass([ph.inner class])]);
            return YES;
        }
        why = @"card-insert-fail";
    }
    UIViewController *sv = gWCGSearchSheetVC;
    UIView *c = sv.isViewLoaded ? sv.view.superview : nil;
    if (!why && !ph && sv && c) {
        CGRect hv = [self.view convertRect:self.view.bounds toView:nil];
        if (sv.view.window) why = @"main-on-screen";
        else if (fabs(c.bounds.size.width - self.view.bounds.size.width) > 1 || fabs(c.bounds.size.height - self.view.bounds.size.height) > 1) why = @"main-size";
        else if (fabs(hv.origin.x) > 0.5 || fabs(hv.origin.y) > 0.5) why = @"host-offset";
        if (!why) {
            UIView *dim = gWCGSearchSheetDim;
            NSUInteger di = (dim && dim.superview == c) ? [c.subviews indexOfObject:dim] : NSNotFound;
            NSMutableArray *layers = [NSMutableArray array];
            for (NSUInteger i = 0; i < c.subviews.count; i++) {
                UIView *x = c.subviews[i];
                if (di != NSNotFound && i <= di) continue;            // 聊天图和暗层留在容器里
                if (di == NSNotFound && ![WCGSearchSheetLayers(sv) containsObject:x]) continue;
                if (x.tag == kWCGTagPanelSettings || x.tag == kWCGTagPanelSettingsDim) continue;        // 设置小窗
                if (!CGAffineTransformIsIdentity(x.transform)) { why = @"main-transform"; break; }
                [layers addObject:x];
            }
            if (!why && ![layers containsObject:sv.view]) why = @"main-no-view";
            if (!why) {
                NSMutableArray *recs = [NSMutableArray array];
                for (UIView *x in layers) [recs addObject:@{@"v": x, @"sup": c, @"i": @([c.subviews indexOfObject:x]), @"f": [NSValue valueWithCGRect:x.frame], @"a": @(x.alpha), @"h": @(x.hidden)}];
                @try {
                    for (UIView *x in layers) { CGRect f = x.frame; [self.view insertSubview:x belowSubview:below]; x.frame = f; }
                    [sv.view setNeedsLayout];
                    [sv.view layoutIfNeeded];
                } @catch (__unused NSException *e) { why = @"main-move-exc"; }
                self.prevMainRecs = recs;
                if (!why) {
                    self.prevMainLive = YES;
                    self.prevParallax = layers;
                    WCGDiagLog([NSString stringWithFormat:@"search pop live prev=%@ snap=0 anim=spring via=main n=%lu", NSStringFromClass([sv class]), (unsigned long)layers.count]);
                    return YES;
                }
                [self prevMainPutBack];
            }
        }
    }
    if (!why) why = ph ? @"card-?" : @"no-prev";
    static int nlog = 0;
    if (nlog < 10) { nlog++; WCGDiagLog([NSString stringWithFormat:@"search pop live unavailable why=%@ -> r25 backing", why]); }
    return NO;
}
- (void)prevMainPutBack {
    NSArray *recs = self.prevMainRecs;
    self.prevMainRecs = nil;
    NSArray *sorted = [recs sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [a[@"i"] compare:b[@"i"]]; }];
    for (NSDictionary *d in sorted) {
        UIView *x = d[@"v"], *sup = d[@"sup"];
        if (!x || !sup) continue;
        x.transform = CGAffineTransformIdentity;
        NSUInteger i = MIN([d[@"i"] unsignedIntegerValue], sup.subviews.count);
        if (x.superview != sup) [sup insertSubview:x atIndex:(NSInteger)i];
        x.frame = [d[@"f"] CGRectValue];
        x.alpha = [d[@"a"] doubleValue];
        x.hidden = [d[@"h"] boolValue];
    }
}
- (void)prevLiveSetP:(CGFloat)p width:(CGFloat)W {
    if (![self prevLiveActive]) return;
    CGFloat q = MIN(1, MAX(0, p));
    CGAffineTransform t = q >= 0.999 ? CGAffineTransformIdentity : CGAffineTransformMakeTranslation(-0.3 * W * (1 - q), 0);
    for (UIView *x in self.prevParallax) x.transform = t;
}
- (void)prevLiveCancel {
    for (UIView *x in self.prevParallax) x.transform = CGAffineTransformIdentity;
    if (self.prevMainLive) { [self prevMainPutBack]; self.prevMainLive = NO; }
    if (self.prevLive) {
        WCGSearchCardHost *ph = self.prevHost;
        UIView *pvw = nil;
        for (UIView *x in self.prevParallax) if (x.superview == self.view) pvw = x;
        if (pvw) { [pvw removeFromSuperview]; pvw.frame = self.prevLiveFrame; }
        else if (ph.isViewLoaded && ph.view.superview == self.view) { [ph.view removeFromSuperview]; ph.view.frame = self.prevLiveFrame; }
        self.prevLive = NO;
    }
    self.prevParallax = nil;
}
- (void)prevLiveCommitPop {
    for (UIView *x in self.prevParallax) x.transform = CGAffineTransformIdentity;
    if (self.prevLive) {   // (a) 导航 pop 自己把它收回去
        UIView *pvw = nil;
        for (UIView *x in self.prevParallax) if (x.superview == self.view) pvw = x;
        UIView *hostSup = self.view.superview;
        CGRect hostFrame = self.view.frame;
        self.prevParallax = nil;
        WCGSearchCardHostPopClean(self);
        // 保险：导航没把它收回去（还挂在已经 pop 掉的这一页上）→ 放回这一页原来的位置，不留空白
        if (pvw && pvw.superview == self.view && hostSup) {
            [hostSup addSubview:pvw];
            pvw.frame = hostFrame;
            WCGDiagLog(@"search pop live prev re-parented (nav did not take it back)");
        }
        return;
    }
    if (!self.prevMainLive) { WCGSearchCardHostPopClean(self); return; }
    // (b) 聊天图 + 暗层 + 借来的主面板各层整组搬到窗口上（真视图），pop，等容器回到窗口里再放回去
    UIWindow *w = self.view.window;
    NSArray *recs = self.prevMainRecs;
    self.prevMainLive = NO;
    self.prevParallax = nil;
    if (!w) { [self prevMainPutBack]; WCGSearchCardHostPopClean(self); return; }
    UIView *holder = [[UIView alloc] initWithFrame:w.bounds];
    holder.userInteractionEnabled = NO;   // r27：只是暂放主面板各层的容器，不接任何触摸
    holder.backgroundColor = [UIColor clearColor];
    UIView *bd = [self.view viewWithTag:kWCGTagCardChatSnap], *dm = [self.view viewWithTag:kWCGTagCardDim];
    NSMutableArray *order = [NSMutableArray array];
    if (bd.superview == self.view) [order addObject:bd];
    if (dm.superview == self.view) [order addObject:dm];
    NSArray *sorted = [recs sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [a[@"i"] compare:b[@"i"]]; }];
    for (NSDictionary *d in sorted) if (d[@"v"]) [order addObject:d[@"v"]];
    for (UIView *x in order) {
        CGRect f = [self.view convertRect:x.frame toView:w];
        [holder addSubview:x];
        x.frame = f;
    }
    [w addSubview:holder];
    self.popNoCover = YES;
    @try { WCGSearchCardHostPopClean(self); } @catch (__unused NSException *e) {}
    self.popNoCover = NO;
    UIView *sup = [recs.firstObject objectForKey:@"sup"];
    dispatch_async(dispatch_get_main_queue(), ^{ WCGMainLiveReturnTry(holder, sorted, sup, 0); });
}
// r22：成员消息页（和右滑）返回：卡片滑出去露出上一页，再无动画 pop、不交叉淡入
- (void)slideBack {
    if (self.sliding) return;
    UINavigationController *nav = self.navigationController;
    if (!nav || !self.prevSnap) { WCGSearchCardHostPop(self, NO, nil); return; }
    self.sliding = YES;
    self.swiping = YES;
    BOOL live = [self prevLiveBegin];   // r26：真的上一页（不再垫截图）
    if (!live) [self showPrev];
    NSArray *mv = [self movingViews];
    CGFloat W = self.view.bounds.size.width > 0 ? self.view.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
    [self prevLiveSetP:0 width:W];
    __weak WCGSearchCardHost *wh = self;
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        for (UIView *x in mv) x.transform = CGAffineTransformMakeTranslation(W, 0);
        [wh prevLiveSetP:1 width:W];
    } completion:^(__unused BOOL f) {
        WCGSearchCardHost *h = wh;
        @try { if (h && live) [h prevLiveCommitPop]; else if (h) WCGSearchCardHostPopClean(h); } @catch (__unused NSException *e) {}
        for (UIView *x in mv) x.transform = CGAffineTransformIdentity;
        h.swiping = NO; h.sliding = NO;
        [h hidePrev];
    }];
}
- (void)back {
    // r22：成员消息页（按群成员查找）返回不再截图交叉淡入：卡片滑出、露出上一页
    if (!self.plain && self.prevSnap && WCGSearchIsMemMsgList(self.inner)) { [self slideBack]; return; }
    WCGSearchCardHostPop(self, NO, nil);
}
- (void)left { WCGSearchItemFire([self innerLeft]); }
- (void)right {
    UIBarButtonItem *ri = [self innerRight];
    if (ri) { WCGSearchItemFire(ri); return; }
    UIButton *fr = self.fakeRight;   // r17：微信自己画的导航栏右边按钮
    if (fr) [fr sendActionsForControlEvents:UIControlEventTouchUpInside];
}
- (void)closeAll {
    WCGDiagLog(@"search sub page close all");
    gWCGSearchUserClosed = YES;
    WCGSearchCardHostPop(self, YES, ^{
        WCGSearchSheetCloseAll();   // r22：回到面板后走和主面板 ✕ 一样的关闭（先自己播收起动画，再无动画关、直接回聊天页）
    });
}
@end
