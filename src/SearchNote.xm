// WeChatReuse · SearchNote
// 笔记页：Flutter 清底、数据摸底、原生显示（开关 54）
// 0.0-8 B1：从 Tweak.xm 原样搬出（代码、顺序不变）；跨文件用到的声明在 Reuse.h。

#import "Reuse.h"

// r19：笔记详情页 WeNoteFlutterViewController（0:UIView 1:UIView(98 高) 1:FlutterView）整页白：Flutter 自己画白底，CSS 管不到。
// 只在我们的卡片页里：根视图和那条 98 点的视图清底，FlutterView opaque = NO、底色透明，控制器响应 setViewOpaque: 就设 NO；
// 再把 FlutterView 的 layer.compositingFilter 设成 multiplyBlendMode（正片叠底：白色像素透出下面的玻璃，文字图片照常；代价是彩色玻璃上颜色略暗）。
// r22：r21 日志 mode=B why=type missing（这台系统没有 multiplyBlendMode 滤镜），A 用不了，页面还是白。改为：
//  1) 控制器 setViewOpaque:NO（记下读回的 viewOpaque），FlutterView opaque = NO、底色透明、layer.opaque = NO，CAMetalLayer 子图层也 opaque = NO；98 点那条清底；
//  2) 0.6 秒后对 FlutterView 拍一张小图（drawViewHierarchyInRect afterScreenUpdates:NO）看几个点是不是近白且不透明：
//     不白（透明了）= clear，什么都不再做；还白 = 模式 B：左右各 10 点、20 点圆角卡片 + 淡阴影，顶部 98 点那条（透明）切掉、页面上收到只留 8 点。
//  A 还是先判断（有滤镜的系统上照旧用）。返回卡片页要上收的量（模式 B 才 >0）。
static char kReuseNoteFlutterKey;
static char kReuseNoteFlutterModeKey, kReuseNoteFlutterFilterKey;   // r21
static char kReuseNoteFlutterCutKey;                                 // r22
static NSString *ReuseNoteViewOpaqueDesc(NSArray *vcs) {
    SEL go = NSSelectorFromString(@"viewOpaque");
    for (UIViewController *c in vcs) {
        if (![c respondsToSelector:go]) continue;
        BOOL v = NO;
        @try { v = ((BOOL (*)(id, SEL))objc_msgSend)(c, go); } @catch (__unused NSException *e) { return @"exc"; }
        return v ? @"1" : @"0";
    }
    return @"n/a";
}
// FlutterView 小图采样：1 = 近白不透明（还是白页），0 = 不白 / 透明，-1 = 拍不到（全透明，当作白处理）
static int ReuseNoteFlutterWhite(UIView *fv) {
    if (!fv || !fv.window || fv.bounds.size.width < 40 || fv.bounds.size.height < 80) return -1;
    const size_t w = 24, h = 48;
    uint8_t *buf = (uint8_t *)calloc(w * h * 4, 1);
    if (!buf) return -1;
    int white = 0, empty = 0, total = 0;
    @try {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(buf, w, h, 8, w * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGColorSpaceRelease(cs);
        if (ctx) {
            CGContextTranslateCTM(ctx, 0, (CGFloat)h);
            CGContextScaleCTM(ctx, 1, -1);
            UIGraphicsPushContext(ctx);
            [fv drawViewHierarchyInRect:CGRectMake(0, 0, (CGFloat)w, (CGFloat)h) afterScreenUpdates:NO];
            UIGraphicsPopContext();
            CGContextRelease(ctx);
            // 右边缘、左下、底部中间、中间偏右：通常是页面底色（不是文字）
            const double pts[6][2] = {{0.94, 0.30}, {0.94, 0.55}, {0.94, 0.80}, {0.06, 0.92}, {0.50, 0.97}, {0.80, 0.45}};
            for (int k = 0; k < 6; k++) {
                size_t px = (size_t)(pts[k][0] * (double)(w - 1)), py = (size_t)(pts[k][1] * (double)(h - 1));
                uint8_t *p = buf + (py * w + px) * 4;
                total++;
                if (p[3] < 8) { empty++; continue; }
                if (p[3] >= 250 && p[0] >= 240 && p[1] >= 240 && p[2] >= 240) white++;
            }
        }
    } @catch (__unused NSException *e) { total = 0; }
    free(buf);
    if (total == 0 || empty == total) return -1;
    return white * 2 >= total ? 1 : 0;
}
CGFloat ReuseSearchNoteFlutterClear(UIViewController *inr) {
    if (!inr || !inr.isViewLoaded) return 0;
    UIViewController *top = [inr isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)inr topViewController] : inr;
    if (!top || !top.isViewLoaded) return 0;
    // 找 FlutterView（类名含 FlutterView），最多 4 层
    UIView *root = top.view, *fv = nil;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int gd = 0;
    while (st.count && gd++ < 200 && !fv) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if ([NSStringFromClass([x class]) containsString:@"FlutterView"]) { fv = x; break; }
        if (d < 4) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    if (!fv) return 0;
    if (root.backgroundColor && CGColorGetAlpha(root.backgroundColor.CGColor) > 0.01) root.backgroundColor = [UIColor clearColor];
    if (root.layer.backgroundColor) root.layer.backgroundColor = NULL;
    if (root.opaque) root.opaque = NO;
    // 根视图下面那条 98 点（以及别的不是 FlutterView 的整宽视图）清底；记下顶部那条的下沿（模式 B 切掉）
    CGFloat W = root.bounds.size.width, barBottom = 0;
    for (UIView *sv in root.subviews) {
        if (sv == fv || [fv isDescendantOfView:sv] || (sv.tag >= kReuseTagSkipLo && sv.tag <= kReuseTagSkipHiR22)) continue;
        if (sv.bounds.size.width < W * 0.6) continue;
        if (sv.backgroundColor && CGColorGetAlpha(sv.backgroundColor.CGColor) > 0.01) sv.backgroundColor = [UIColor clearColor];
        if (sv.layer.backgroundColor) sv.layer.backgroundColor = NULL;
        if (sv.opaque) sv.opaque = NO;
        if (sv.layer.opaque) sv.layer.opaque = NO;
        if (sv.frame.origin.y <= 4 && sv.frame.size.height >= 40 && sv.frame.size.height <= 140) barBottom = MAX(barBottom, CGRectGetMaxY(sv.frame));
    }
    for (UIView *u = fv.superview; u && u != root; u = u.superview) {
        if (u.backgroundColor && CGColorGetAlpha(u.backgroundColor.CGColor) > 0.01) u.backgroundColor = [UIColor clearColor];
        if (u.opaque) u.opaque = NO;
    }
    if (fv.opaque) fv.opaque = NO;
    if (fv.layer.opaque) fv.layer.opaque = NO;
    if (fv.backgroundColor && CGColorGetAlpha(fv.backgroundColor.CGColor) > 0.01) fv.backgroundColor = [UIColor clearColor];
    if (!fv.backgroundColor) fv.backgroundColor = [UIColor clearColor];
    NSString *metalCls = nil;
    for (CALayer *l in fv.layer.sublayers) {
        if (![NSStringFromClass([l class]) containsString:@"Metal"]) continue;
        if (!metalCls) metalCls = NSStringFromClass([l class]);
        if (l.opaque) l.opaque = NO;
    }
    BOOL first = !objc_getAssociatedObject(fv, &kReuseNoteFlutterKey);
    NSMutableArray *vcs = [NSMutableArray arrayWithObject:top];
    for (UIViewController *ch in top.childViewControllers) [vcs addObject:ch];
    if (first) {
        objc_setAssociatedObject(fv, &kReuseNoteFlutterKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // 控制器（以及它的子控制器）有 setViewOpaque: 就设 NO（FlutterViewController.viewOpaque）
        SEL so = NSSelectorFromString(@"setViewOpaque:");
        for (UIViewController *c in vcs) {
            if ([c respondsToSelector:so]) { @try { ((void (*)(id, SEL, BOOL))objc_msgSend)(c, so, NO); } @catch (__unused NSException *e) {} }
        }
        ReuseDiagLog([NSString stringWithFormat:@"search note flutter clear opaque=%d viewOpaque=%@", (int)fv.opaque, ReuseNoteViewOpaqueDesc(vcs)]);
    }
    NSString *mode = objc_getAssociatedObject(fv, &kReuseNoteFlutterModeKey);
    UIView *host = fv.superview && fv.superview != root.superview ? fv.superview : fv;
    if (!mode) {
        NSString *why = @"ok";
        BOOL okA = YES;
        Class fc = NSClassFromString(@"CAFilter");
        id filt = nil;
        if (top.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) { okA = NO; why = @"dark"; }
        if (okA && !fc) { okA = NO; why = @"no CAFilter"; }
        if (okA) {
            SEL ft = NSSelectorFromString(@"filterTypes");
            if ([fc respondsToSelector:ft]) {
                id types = ((id (*)(id, SEL))objc_msgSend)(fc, ft);
                if ([types isKindOfClass:[NSArray class]] && ![(NSArray *)types containsObject:@"multiplyBlendMode"]) { okA = NO; why = @"type missing"; }
            }
        }
        if (okA && ![host.layer respondsToSelector:NSSelectorFromString(@"setCompositingFilter:")]) { okA = NO; why = @"layer no filter"; }
        if (okA) {
            SEL fw = NSSelectorFromString(@"filterWithType:");
            @try { if ([fc respondsToSelector:fw]) filt = ((id (*)(id, SEL, id))objc_msgSend)(fc, fw, @"multiplyBlendMode"); } @catch (__unused NSException *e) { filt = nil; }
            @try {
                [host.layer setValue:(filt ?: @"multiplyBlendMode") forKey:@"compositingFilter"];
                if (host != fv) [fv.layer setValue:nil forKey:@"compositingFilter"];
                if (![host.layer valueForKey:@"compositingFilter"]) { okA = NO; why = @"filter not kept"; }
            } @catch (__unused NSException *e) { okA = NO; why = @"exception"; }
        }
        if (okA) {
            mode = @"A";
            objc_setAssociatedObject(fv, &kReuseNoteFlutterFilterKey, filt ?: @"multiplyBlendMode", OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else {
            mode = @"pending";   // r22：先看透明设置有没有用，0.6 秒后采样再定 B / clear
            @try { [fv.layer setValue:nil forKey:@"compositingFilter"]; if (host != fv) [host.layer setValue:nil forKey:@"compositingFilter"]; } @catch (__unused NSException *e) {}
            __weak UIView *wfv = fv;
            NSArray *wvcs = [vcs copy];
            NSString *why2 = why;
            NSString *mcls = metalCls;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIView *f2 = wfv;
                if (!f2) return;
                int wt = ReuseNoteFlutterWhite(f2);
                NSString *m2 = wt == 0 ? @"clear" : @"B";
                objc_setAssociatedObject(f2, &kReuseNoteFlutterModeKey, m2, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                ReuseDiagLog([NSString stringWithFormat:@"search note flutter opaque=%@ layer=%@%@ white=%d mode=%@ why=%@%@", ReuseNoteViewOpaqueDesc(wvcs), NSStringFromClass([f2.layer class]),
                    mcls ? [@"+" stringByAppendingString:mcls] : @"", wt == 0 ? 0 : 1, m2, why2, wt < 0 ? @" snap=empty" : @""]);
            });
        }
        objc_setAssociatedObject(fv, &kReuseNoteFlutterModeKey, mode, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ReuseDiagLog([NSString stringWithFormat:@"search note flutter mode=%@ why=%@ host=%@ filt=%@", mode, why, NSStringFromClass([host class]), filt ? NSStringFromClass([filt class]) : @"string"]);
    }
    if ([mode isEqualToString:@"A"]) {
        id want = objc_getAssociatedObject(fv, &kReuseNoteFlutterFilterKey);
        @try {
            id cur = [host.layer valueForKey:@"compositingFilter"];
            if (want && cur != want && ![cur isEqual:want]) [host.layer setValue:want forKey:@"compositingFilter"];
        } @catch (__unused NSException *e) {}
        return 0;
    }
    if (![mode isEqualToString:@"B"]) return 0;   // pending / clear
    // B：卡片（左右各 10、20 点连续圆角、下边也留 10，淡阴影；顶部那条切掉）
    UIView *sup = fv.superview;
    if (!sup) return 0;
    CGFloat cut = barBottom;
    NSNumber *oc = objc_getAssociatedObject(fv, &kReuseNoteFlutterCutKey);
    if (cut <= 0 && oc) cut = oc.doubleValue;
    if (cut > 0 && (!oc || fabs(oc.doubleValue - cut) > 0.5)) objc_setAssociatedObject(fv, &kReuseNoteFlutterCutKey, @(cut), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // r25：白卡片右边被切（不对称）：FlutterView / 根视图比卡片宽（按屏幕宽排），左右各缩 10 是按它自己的宽算的。
    // 改为按卡片内容层（9456）里看得见的那段算：左右边 = 它和内容层的交集，各留 10 点（两边一样）。
    UIView *cardC = nil;
    for (UIView *u = fv.superview; u; u = u.superview) if (u.tag == kReuseTagCardContent) { cardC = u; break; }
    CGRect mr;
    if (fv == root) {
        CGFloat L = 0, R = fv.bounds.size.width;
        if (cardC) {
            CGRect cr = [cardC convertRect:cardC.bounds toView:fv];
            L = MAX(L, cr.origin.x); R = MIN(R, CGRectGetMaxX(cr));
        }
        mr = CGRectMake(L + 10, cut, R - L - 20, fv.bounds.size.height - cut - 10);
    } else {
        CGRect of = ReuseOrigFrame(fv);
        if (of.size.width > 40) {
            CGFloat L = of.origin.x, R = CGRectGetMaxX(of);
            if (cardC) {
                CGRect cr = [cardC convertRect:cardC.bounds toView:sup];
                L = MAX(L, cr.origin.x); R = MIN(R, CGRectGetMaxX(cr));
            }
            CGRect wf = CGRectMake(L + 10, of.origin.y, R - L - 20, of.size.height);
            if (wf.size.width > 40 && !ReuseRectNear(fv.frame, wf)) {
                ReuseSetFrameKeep(fv, wf);
                static int nsym = 0;
                if (nsym < 4) {
                    nsym++;
                    ReuseDiagLog([NSString stringWithFormat:@"search note flutter frame sym of=%@ card=%@ fv=%@", NSStringFromCGRect(of), cardC ? NSStringFromCGRect([cardC convertRect:cardC.bounds toView:sup]) : @"none", NSStringFromCGRect(fv.frame)]);
                }
            }
        }
        CGFloat ct = MAX(0, cut - fv.frame.origin.y);
        mr = CGRectMake(0, ct, fv.bounds.size.width, fv.bounds.size.height - ct - 10);
    }
    if (mr.size.width < 40 || mr.size.height < 40) return 0;
    if (fv.layer.cornerRadius > 0.1) fv.layer.cornerRadius = 0;   // 圆角改由遮罩给（顶上要切掉一截）
    if (fv.layer.masksToBounds) fv.layer.masksToBounds = NO;
    CAShapeLayer *m = [fv.layer.mask isKindOfClass:[CAShapeLayer class]] ? (CAShapeLayer *)fv.layer.mask : nil;
    if (!m) { m = [CAShapeLayer layer]; fv.layer.mask = m; }
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:mr cornerRadius:20];
    if (!m.path || !CGPathEqualToPath(m.path, path.CGPath) || !CGRectEqualToRect(m.frame, fv.bounds)) { m.frame = fv.bounds; m.path = path.CGPath; }
    // 阴影：FlutterView 下面一层（tag 9471，只画阴影路径）
    if (fv != root) {
        UIView *shv = nil;
        for (UIView *x in sup.subviews) if (x.tag == kReuseTagNoteShadow) { shv = x; break; }
        if (!shv) {
            shv = [[UIView alloc] initWithFrame:CGRectZero];
            shv.tag = kReuseTagNoteShadow; shv.userInteractionEnabled = NO; shv.backgroundColor = [UIColor clearColor];
            shv.layer.shadowColor = [UIColor blackColor].CGColor;
            shv.layer.shadowOpacity = 0.10;
            shv.layer.shadowRadius = 12;
            shv.layer.shadowOffset = CGSizeMake(0, 3);
            [sup insertSubview:shv belowSubview:fv];
        }
        CGRect sf = CGRectOffset(mr, fv.frame.origin.x, fv.frame.origin.y);
        if (!ReuseRectNear(shv.frame, sf)) {
            shv.frame = sf;
            shv.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:shv.bounds cornerRadius:20].CGPath;
        }
        if ([sup.subviews indexOfObject:shv] > [sup.subviews indexOfObject:fv]) [sup insertSubview:shv belowSubview:fv];
    }
    return cut;
}
// ================= r25：笔记页（WeNoteFlutterViewController）数据摸底（只记日志，还不原生渲染） =================
// 第 1 条：控制器各层类（到 UIViewController 为止）的实例变量 名:类型(当前值的类)；之后最多 5 条：名字含 note/fav/item/data/content/message
// 的对象实例变量 / 属性：值的类，数组 / 字典 / 集合再进一层（个数 + 第一个元素的类 + 它的键）。每条最多 900 字，共最多 6 条。
static BOOL ReuseNoteNameHit(NSString *n) {
    NSString *l = n.lowercaseString;
    for (NSString *k in @[@"note", @"fav", @"item", @"data", @"content", @"message"]) if ([l containsString:k]) return YES;
    return NO;
}
NSString *ReuseNoteKeysOf(id o) {
    if (!o) return @"-";
    NSMutableArray *ks = [NSMutableArray array];
    if ([o isKindOfClass:[NSDictionary class]]) {
        for (id k in [(NSDictionary *)o allKeys]) { [ks addObject:[[k description] substringToIndex:MIN((NSUInteger)40, [[k description] length])]]; if (ks.count >= 20) break; }
        return [ks componentsJoinedByString:@","];
    }
    for (Class c = object_getClass(o); c && c != [NSObject class] && ks.count < 24; c = class_getSuperclass(c)) {
        unsigned int n = 0;
        Ivar *ivs = class_copyIvarList(c, &n);
        for (unsigned int i = 0; i < n && ks.count < 24; i++) { const char *nm = ivar_getName(ivs[i]); if (nm) [ks addObject:@(nm)]; }
        if (ivs) free(ivs);
        if (!n) {
            unsigned int pn = 0;
            objc_property_t *ps = class_copyPropertyList(c, &pn);
            for (unsigned int i = 0; i < pn && ks.count < 24; i++) { const char *nm = property_getName(ps[i]); if (nm) [ks addObject:[@"." stringByAppendingString:@(nm)]]; }
            if (ps) free(ps);
        }
    }
    return ks.count ? [ks componentsJoinedByString:@","] : @"-";
}
static NSString *ReuseNoteValDesc(id v, NSString **keysOut) {
    if (keysOut) *keysOut = @"-";
    if (!v) return @"nil";
    NSString *cn = NSStringFromClass(object_getClass(v));
    if ([v isKindOfClass:[NSArray class]] || [v isKindOfClass:[NSOrderedSet class]]) {
        NSArray *arr = [v isKindOfClass:[NSArray class]] ? (NSArray *)v : [(NSOrderedSet *)v array];
        NSUInteger n = arr.count;
        id first = n ? arr[0] : nil;
        if (keysOut) *keysOut = ReuseNoteKeysOf(first);
        return [NSString stringWithFormat:@"%@ n=%lu el=%@", cn, (unsigned long)n, first ? NSStringFromClass(object_getClass(first)) : @"-"];
    }
    if ([v isKindOfClass:[NSSet class]]) {
        id first = [(NSSet *)v anyObject];
        if (keysOut) *keysOut = ReuseNoteKeysOf(first);
        return [NSString stringWithFormat:@"%@ n=%lu el=%@", cn, (unsigned long)[(NSSet *)v count], first ? NSStringFromClass(object_getClass(first)) : @"-"];
    }
    if ([v isKindOfClass:[NSDictionary class]]) {
        NSDictionary *d = v;
        id first = d.count ? d[d.allKeys.firstObject] : nil;
        if (keysOut) *keysOut = [NSString stringWithFormat:@"%@ | el=%@ %@", ReuseNoteKeysOf(d), first ? NSStringFromClass(object_getClass(first)) : @"-", ReuseNoteKeysOf(first)];
        return [NSString stringWithFormat:@"%@ n=%lu", cn, (unsigned long)d.count];
    }
    if ([v isKindOfClass:[NSString class]]) return [NSString stringWithFormat:@"%@ len=%lu", cn, (unsigned long)[(NSString *)v length]];
    if ([v isKindOfClass:[NSNumber class]] || [v isKindOfClass:[UIView class]] || [v isKindOfClass:[UIViewController class]]) return cn;
    if (keysOut) *keysOut = ReuseNoteKeysOf(v);
    return cn;
}
NSString *ReuseNoteCap(NSString *s0) { return s0.length > 890 ? [s0 substringToIndex:890] : s0; }
void ReuseNoteDataDiag(UIViewController *vc) {
    if (!vc || !ReuseDiagVerbose()) return;   // 0.0-8：详细诊断
    static BOOL sNoteDataLogged = NO;   // r27：search note data / item 整个进程只记一次
    if (sNoteDataLogged) return;
    sNoteDataLogged = YES;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"search note data cls=%@ ivars=", NSStringFromClass([vc class])];
    NSMutableArray *hits = [NSMutableArray array];   // @[名字, 值]
    NSMutableSet *seen = [NSMutableSet set];
    for (Class c = object_getClass(vc); c && c != [UIViewController class]; c = class_getSuperclass(c)) {
        unsigned int n = 0;
        Ivar *ivs = class_copyIvarList(c, &n);
        for (unsigned int i = 0; i < n; i++) {
            const char *nm = ivar_getName(ivs[i]), *ty = ivar_getTypeEncoding(ivs[i]);
            NSString *name = nm ? @(nm) : @"?";
            NSString *type = ty ? @(ty) : @"?";
            id val = nil;
            BOOL obj = ty && ty[0] == '@';
            if (obj) { @try { val = object_getIvar(vc, ivs[i]); } @catch (__unused NSException *e) { val = nil; } }
            if (ms.length < 890) [ms appendFormat:@"%@:%@%@,", name, type, obj ? [NSString stringWithFormat:@"(%@)", val ? NSStringFromClass(object_getClass(val)) : @"nil"] : @""];
            NSString *bare = [name hasPrefix:@"_"] ? [name substringFromIndex:1] : name;
            [seen addObject:bare];
            if (obj && val && ReuseNoteNameHit(name)) [hits addObject:@[[NSString stringWithFormat:@"%@.%@", NSStringFromClass(c), name], val]];
        }
        if (ivs) free(ivs);
        unsigned int pn = 0;
        objc_property_t *ps = class_copyPropertyList(c, &pn);
        for (unsigned int i = 0; i < pn; i++) {
            const char *pnm = property_getName(ps[i]), *attr = property_getAttributes(ps[i]);
            if (!pnm || !attr || strncmp(attr, "T@", 2) != 0) continue;
            NSString *name = @(pnm);
            if ([seen containsObject:name] || !ReuseNoteNameHit(name)) continue;
            [seen addObject:name];
            id val = nil;
            @try { val = [vc valueForKey:name]; } @catch (__unused NSException *e) { val = nil; }
            if (val) [hits addObject:@[[NSString stringWithFormat:@"%@.%@(prop)", NSStringFromClass(c), name], val]];
        }
        if (ps) free(ps);
    }
    ReuseDiagLog(ReuseNoteCap(ms));
    NSUInteger lines = 0;
    for (NSArray *h in hits) {
        if (lines >= 5) break;
        NSString *keys = nil;
        NSString *desc = ReuseNoteValDesc(h[1], &keys);
        ReuseDiagLog(ReuseNoteCap([NSString stringWithFormat:@"search note data item cls=%@ name=%@ keys=%@", desc, h[0], keys ?: @"-"]));
        lines++;
    }
    if (!hits.count) ReuseDiagLog(@"search note data item cls=none name=- keys=-");
}
// ================= r26：笔记页原生显示（开关「笔记原生显示」，默认关；只在面板卡片里）=================
// WeNoteFlutterViewController 是 FlutterView（FlutterOffscreenMetalLayer），深色模式下整块不透明黑底，背景和内容分不开。
// 数据读得到：_favItem（FavoritesItem）._dataList → 退回 _dataWrap.m_dataList → m_lazyDownloadDatas（控制器 / dataWrap / favItem 上）。
// 每一项读类型、标题、描述、发送人（chatName…）、格式、大小、本地路径 / 缩略图；元素自己还有子列表（聊天记录）就展开成子项。
// 在卡片内容层里建透明底的 UIScrollView：发送人一行、文字（长按复制）、文件玻璃卡片（名字、格式 · 大小、图标；点按调微信自己的打开方法，
// 找不到就退回显示 Flutter 页）、图片有本地图就显示缩略图。FlutterView 藏起来。读不到 / 空列表 → 保持现在的 Flutter 卡片。
static BOOL ReuseNoteNativeEnabledRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kReuseKeySearchNoteNative]; }
// r26：新开关（都默认关）
BOOL ReuseNoteNativeEnabled(void) { REUSE_PREF_CACHED(BOOL, ReuseNoteNativeEnabledRead()); }   // 0.0-8：缓存，ReuseSetPref / 偏好变化通知时失效
static id ReuseObjIvarBoxed(id o, Ivar iv) {
    const char *ty = ivar_getTypeEncoding(iv);
    if (!ty) return nil;
    if (ty[0] == '@') { id v = nil; @try { v = object_getIvar(o, iv); } @catch (__unused NSException *e) { v = nil; } return v; }
    uint8_t *base = (uint8_t *)(__bridge void *)o;
    ptrdiff_t off = ivar_getOffset(iv);
    void *p = base + off;
    switch (ty[0]) {
        case 'c': return @(*(signed char *)p);
        case 'C': return @(*(unsigned char *)p);
        case 'B': return @(*(bool *)p ? YES : NO);
        case 's': return @(*(short *)p);
        case 'S': return @(*(unsigned short *)p);
        case 'i': return @(*(int *)p);
        case 'I': return @(*(unsigned int *)p);
        case 'l': return @(*(long *)p);
        case 'L': return @(*(unsigned long *)p);
        case 'q': return @(*(long long *)p);
        case 'Q': return @(*(unsigned long long *)p);
        case 'f': return @(*(float *)p);
        case 'd': return @(*(double *)p);
        default: return nil;
    }
}
// 按名字读：实例变量 名 / _名 / m_名（对象或数字），再有同名 getter 才 KVC
id ReuseObjGet(id o, NSString *name) {
    if (!o || !name.length) return nil;
    if ([o isKindOfClass:[NSDictionary class]]) return ((NSDictionary *)o)[name];
    NSString *bare = [name hasPrefix:@"_"] ? [name substringFromIndex:1] : name;
    NSArray *cands = @[bare, [@"_" stringByAppendingString:bare], [@"m_" stringByAppendingString:bare], [@"_m_" stringByAppendingString:bare]];
    for (NSString *n in cands) {
        Ivar iv = class_getInstanceVariable(object_getClass(o), n.UTF8String);
        if (iv) return ReuseObjIvarBoxed(o, iv);
    }
    SEL g = NSSelectorFromString(bare);
    if ([o respondsToSelector:g]) {
        Method m = class_getInstanceMethod(object_getClass(o), g);
        if (m && method_getNumberOfArguments(m) == 2) {
            id v = nil;
            @try { v = [o valueForKey:bare]; } @catch (__unused NSException *e) { v = nil; }
            return v;
        }
    }
    return nil;
}
static NSString *ReuseObjStr(id o, NSArray *names) {
    for (NSString *n in names) {
        id v = ReuseObjGet(o, n);
        if ([v isKindOfClass:[NSAttributedString class]]) v = [(NSAttributedString *)v string];
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
    }
    return nil;
}
static long long ReuseObjNum(id o, NSArray *names, BOOL *found) {
    if (found) *found = NO;
    for (NSString *n in names) {
        id v = ReuseObjGet(o, n);
        if ([v isKindOfClass:[NSNumber class]]) { if (found) *found = YES; return [(NSNumber *)v longLongValue]; }
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] && [(NSString *)v longLongValue] != 0) { if (found) *found = YES; return [(NSString *)v longLongValue]; }
    }
    return 0;
}
NSArray *ReuseObjArr(id o, NSArray *names) {
    for (NSString *n in names) {
        id v = ReuseObjGet(o, n);
        if ([v isKindOfClass:[NSOrderedSet class]]) v = [(NSOrderedSet *)v array];
        if ([v isKindOfClass:[NSArray class]] && [(NSArray *)v count]) return v;
    }
    return nil;
}
void ReuseNoteCollect(NSArray *list, NSMutableArray *out, int depth) {
    for (id el in list) {
        if (out.count >= 300) return;
        NSArray *kids = depth < 2 ? ReuseObjArr(el, @[@"dataList", @"subDataList", @"recordDataList", @"dataItems", @"m_dataList", @"recordItems"]) : nil;
        if (kids.count && kids != list) ReuseNoteCollect(kids, out, depth + 1);
        else [out addObject:el];
    }
}
NSString *ReuseNoteSizeText(long long b) {
    if (b <= 0) return nil;
    if (b >= 1024LL * 1024LL) return [NSString stringWithFormat:@"%.2fMB", (double)b / (1024.0 * 1024.0)];
    if (b >= 1024LL) return [NSString stringWithFormat:@"%.1fKB", (double)b / 1024.0];
    return [NSString stringWithFormat:@"%lldB", b];
}
// 一项 → @{kind: text/file/image/video, text, title, sender, fmt, size, path, thumb, type, obj}
NSDictionary *ReuseNoteItemModel(id el) {
    if (!el) return nil;
    BOOL tf = NO;
    long long type = ReuseObjNum(el, @[@"dataType", @"type", @"favType", @"msgType"], &tf);
    NSString *title = ReuseObjStr(el, @[@"dataTitle", @"title", @"dataName", @"fileName"]);
    NSString *desc = ReuseObjStr(el, @[@"dataDesc", @"desc", @"content", @"text", @"nsContent"]);
    NSString *sender = ReuseObjStr(el, @[@"chatName", @"dataSourceName", @"sourceName", @"srcChatName", @"senderName", @"nickName", @"displayName"]);
    NSString *fmt = ReuseObjStr(el, @[@"dataFmt", @"fmt", @"fileExt", @"fileType"]);
    long long size = ReuseObjNum(el, @[@"fullSize", @"dataSize", @"fullsize", @"fileSize", @"size", @"totalLen", @"uiTotalLen", @"dataLength"], NULL);
    NSString *path = ReuseObjStr(el, @[@"dataPath", @"localPath", @"filePath", @"fullPath", @"localDataPath"]);
    NSString *thumb = ReuseObjStr(el, @[@"thumbPath", @"localThumbPath", @"thumbLocalPath", @"thumbFilePath", @"localThumbFilePath"]);
    NSString *lf = fmt.lowercaseString ?: @"";
    NSString *kind = @"text";
    BOOL imgFmt = [@[@"jpg", @"jpeg", @"png", @"gif", @"heic", @"webp"] containsObject:lf];
    if (type == 2 || imgFmt) kind = @"image";
    else if (type == 4 || type == 15 || [@[@"mp4", @"mov"] containsObject:lf]) kind = @"video";
    else if (type == 8 || (size > 0 && lf.length && title.length)) kind = @"file";
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"kind"] = kind; d[@"type"] = @(type); d[@"obj"] = el; d[@"size"] = @(size);
    if (title) d[@"title"] = title;
    if (desc) d[@"desc"] = desc;
    if (sender) d[@"sender"] = sender;
    if (fmt) d[@"fmt"] = fmt;
    if (path) d[@"path"] = path;
    if (thumb) d[@"thumb"] = thumb;
    NSString *text = desc.length ? desc : title;
    if ([kind isEqualToString:@"text"] && !text.length) return nil;
    if (text) d[@"text"] = text;
    return d;
}
// 打开方法候选：控制器各层、m_affDelegateLogic、m_flutterInstance 上名字含 open / File / Attach / preview 的选择器
NSArray *ReuseNoteSelCands(id o, Class stop) {
    NSMutableArray *out = [NSMutableArray array];
    for (Class c = object_getClass(o); c && c != stop && c != [NSObject class] && out.count < 40; c = class_getSuperclass(c)) {
        unsigned int n = 0;
        Method *ms = class_copyMethodList(c, &n);
        for (unsigned int i = 0; i < n && out.count < 40; i++) {
            NSString *sn = NSStringFromSelector(method_getName(ms[i]));
            NSString *l = sn.lowercaseString;
            if ([l containsString:@"open"] || [l containsString:@"preview"] || [sn containsString:@"File"] || [sn containsString:@"Attach"]) [out addObject:@[sn, @(method_getNumberOfArguments(ms[i]))]];
        }
        if (ms) free(ms);
    }
    return out;
}
UIView *ReuseNoteFindFlutter(UIView *root) {
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if ([NSStringFromClass([x class]) containsString:@"FlutterView"]) return x;
        if (d < 4) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return nil;
}
@implementation ReuseNoteNativeTarget
+ (instancetype)shared { static ReuseNoteNativeTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [ReuseNoteNativeTarget new]; }); return t; }
- (void)textPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSString *t = objc_getAssociatedObject(g.view, &kReuseNoteTextKey);
    if (!t.length) return;
    [UIPasteboard generalPasteboard].string = t;
    ReuseHapticTick();
    ReuseShowToast(@"已复制");
}
- (void)fileTap:(UITapGestureRecognizer *)g {
    NSDictionary *m = objc_getAssociatedObject(g.view, &kReuseNoteItemKey);
    UIResponder *r = g.view;
    while (r && ![r isKindOfClass:[ReuseSearchCardHost class]]) r = r.nextResponder;
    if ([r isKindOfClass:[ReuseSearchCardHost class]] && m) [(ReuseSearchCardHost *)r noteOpenItem:m];
}
@end
// r19：笔记列表页 MsgBrowserTabController：和其他卡片页一样做原生近白清底（白色单元格 / 整宽白块）
BOOL ReuseSearchIsNoteList(UIViewController *inr) {
    UIViewController *top = [inr isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)inr topViewController] : inr;
    return top && [NSStringFromClass([top class]) containsString:@"MsgBrowserTab"];
}
// r26：主面板真视图从窗口上的那一组放回 presentation 容器（容器回到窗口里，或最多 40 帧）
void ReuseMainLiveReturnTry(UIView *holder, NSArray *sorted, UIView *sup, int tries) {
    BOOL ready = sup && sup.window;
    if (!ready && tries < 40 && sup) {
        __weak UIView *wsup = sup;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(NSEC_PER_SEC / 60)), dispatch_get_main_queue(), ^{ ReuseMainLiveReturnTry(holder, sorted, wsup, tries + 1); });
        return;
    }
    for (NSDictionary *d in sorted) {
        UIView *x = d[@"v"], *sp = d[@"sup"];
        if (!x || !sp) continue;
        NSUInteger i = MIN([d[@"i"] unsignedIntegerValue], sp.subviews.count);
        [sp insertSubview:x atIndex:(NSInteger)i];
        x.transform = CGAffineTransformIdentity;
        x.frame = [d[@"f"] CGRectValue];
        x.alpha = [d[@"a"] doubleValue];
        x.hidden = [d[@"h"] boolValue];
    }
    [holder removeFromSuperview];
    ReuseDiagLog([NSString stringWithFormat:@"search pop live return main ready=%d wait=%d", ready ? 1 : 0, tries]);
}
