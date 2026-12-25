// WCGlow · MsgTime
// 0.1-2o：每条消息旁边显示发送时间（tag 72，默认关）。
// 时间 = 消息 cell 的 viewModel.messageWrap（WeChatHeaders.h BaseMessageViewModel -messageWrap，防撤回 / 排序设备上一直在用）的
//   m_uiCreateTime（KVC；排序 / 快速定位也读写它，设备证实）。拿不到（没有 wrap / 读到 0）→ 不显示，记一次 cell 视图树 + ivar（`msg time … ok=0 why=`）。
// 位置（kWCGKeyMsgTimePos）：0 消息旁边 = 气泡底边外侧（对方消息在气泡右边、自己的在左边；碰到「已撤回」标签挪到它外面；放不下就贴气泡下面）；
//   1 / 2 头像上方 / 下方 = 以头像水平居中（拿不到头像按 0），碰到别的文字（群聊里的发送人名字）就往上 / 往下让开。
// 格式（kWCGKeyMsgTimeFormat，NSDateFormatter，按格式缓存 formatter）、颜色（kWCGKeyMsgTimeColor，空 = 次要文字色）、字号（0.1-2w：1–15，默认 11，等宽数字）、竖直偏移（0.1-2w）。
// 标签（tag 9496）每个 cell 一个，复用；同一条消息、同一格式不重新格式化；frame 一样不写。微信居中的时间条（ChatTimeCellView）不碰；类名含 System 的系统消息不加。
// 诊断（同样的内容只记一次）：`msg time via=vm.messageWrap field=m_uiCreateTime pos= ok= side=`。
// 0.1-2p：wrap 走 WCGMsgCellWrapEx（表情 cell 的 vm.messageWrap 拿不到时依次试 getCurrentMessageWrap / CMessageWrap 类型 ivar / vm 的 msgWrap），
//   气泡区走 WCGMsgCellBubbleRectEx（getBgImageView 不在 cell 树里或贴 0,0 → 媒体内容视图：表情 m_emoticonView、图片 / 视频缩略图），
//   消息旁边 = 那块区底边外侧 4pt。诊断改成 `msg time src=<wrap 来源> via=<气泡来源> pos= ok= side= cls=`；全都拿不到记一次 `msg time wrap dump`。
// 0.1-2s：头像拿不到 / 藏着 / frame 非有限（长消息后续分段）→ 不放时间、拿掉已有的；任何位置设置都不再退回气泡旁边。加标签前先把 cell 里别的 tag 9496 全拿掉（一个 cell 只一个）。
//   诊断（变了才记）：`msg time cls= pos= n=<找到的 9496 个数> skip=0|noAvatar`。

#import "WCG.h"

static BOOL WCGMsgTimeRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyMsgTime]; }
BOOL WCGMsgTimeEnabled(void) { WCG_PREF_CACHED(BOOL, WCGMsgTimeRead()); }
static NSInteger WCGMsgTimePosRead(void) { NSInteger v = [[NSUserDefaults standardUserDefaults] integerForKey:kWCGKeyMsgTimePos]; return (v >= 0 && v <= 2) ? v : 0; }
NSInteger WCGMsgTimePos(void) { WCG_PREF_CACHED(NSInteger, WCGMsgTimePosRead()); }
NSString *WCGMsgTimeFormat(void) {
    NSString *f = WCGPrefCachedObject(kWCGKeyMsgTimeFormat);
    return ([f isKindOfClass:[NSString class]] && f.length) ? f : @"HH:mm";
}
UIColor *WCGMsgTimeColor(void) {
    NSString *h = WCGPrefCachedObject(kWCGKeyMsgTimeColor);
    return [h isKindOfClass:[NSString class]] ? WCGColorFromHex(h, YES) : nil;
}
// 0.1-2w 第 7 项：字号范围 1–15（以前 9–16；默认 11 不变；存过的值夹进范围，16 → 15）；竖直偏移 −10…+10pt（WCGlowMsgTimeYOffset，默认 0，向下为正，
//   加在算好的位置上，最后再夹回 cell 里）。
static CGFloat WCGMsgTimeFontSizeRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyMsgTimeFontSize];
    CGFloat f = [v respondsToSelector:@selector(floatValue)] ? [v floatValue] : 11.0;
    if (!isfinite(f)) f = 11.0;
    return MIN(MAX(round(f), 1), 15);
}
CGFloat WCGMsgTimeFontSize(void) { WCG_PREF_CACHED(CGFloat, WCGMsgTimeFontSizeRead()); }
static CGFloat WCGMsgTimeYOffsetRead(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kWCGKeyMsgTimeYOffset];
    CGFloat f = [v respondsToSelector:@selector(floatValue)] ? [v floatValue] : 0;
    if (!isfinite(f)) f = 0;
    return MIN(MAX(round(f), -10), 10);
}
CGFloat WCGMsgTimeYOffset(void) { WCG_PREF_CACHED(CGFloat, WCGMsgTimeYOffsetRead()); }

static NSDateFormatter *WCGMsgTimeFormatter(NSString *fmt) {
    static NSMutableDictionary *cache = nil;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSDateFormatter *df = cache[fmt];
    if (df) return df;
    if (cache.count >= 8) [cache removeAllObjects];
    df = [[NSDateFormatter alloc] init];
    df.locale = [NSLocale currentLocale];
    df.timeZone = [NSTimeZone localTimeZone];
    df.dateFormat = fmt;
    cache[fmt] = df;
    return df;
}

static char kWCGMTLabelKey;   // cell 上：时间标签
static char kWCGMTStateKey;   // 标签上：@[时间, 格式]（一样就不重新格式化）
// 0.1-2s：cell 里（直接子视图 + 下一层）tag 9496 的标签，除了 keep 全部拿掉；返回拿掉前一共几个
static NSUInteger WCGMsgTimePurge(UIView *cell, UIView *keep) {
    NSMutableArray *found = [NSMutableArray array];
    for (UIView *x in cell.subviews) {
        if (x.tag == kWCGTagMsgTime) [found addObject:x];
        for (UIView *y in x.subviews) if (y.tag == kWCGTagMsgTime) [found addObject:y];
    }
    for (UIView *x in found) if (x != keep) [x removeFromSuperview];
    return found.count;
}
static void WCGMsgTimeLog(UIView *cell, NSInteger pos, NSUInteger n, NSString *skip) {
    WCGDiagOnChange([NSString stringWithFormat:@"msg time cls=%@ pos=%ld n=%lu skip=%@", NSStringFromClass([cell class]), (long)pos, (unsigned long)n, skip ?: @"0"], nil);
}
static void WCGMsgTimeHide(UIView *cell) {
    UILabel *lb = objc_getAssociatedObject(cell, &kWCGMTLabelKey);
    if (lb && !lb.hidden) lb.hidden = YES;
}
static void WCGMsgTimeFail(UIView *cell, NSString *why, NSString *src, NSString *bvia) {
    WCGMsgTimeHide(cell);
    static BOOL dumped = NO, wdumped = NO;
    if ([why isEqualToString:@"nowrap"]) {
        // 0.1-2p：所有来源都拿不到 → 记一次 vm 类 + ivar 类型，标签保持藏着
        if (!wdumped) { wdumped = YES; WCGMsgCellWrapDump(@"msg time wrap dump", cell); }
    } else if (!dumped) { dumped = YES; WCGDiagViewDump([NSString stringWithFormat:@"msg time dump why=%@", why], cell, cell); }
    WCGDiagOnChange([NSString stringWithFormat:@"msg time src=%@ via=%@ pos=%ld ok=0 why=%@ cls=%@", src ?: @"-", bvia ?: @"-", (long)WCGMsgTimePos(), why, NSStringFromClass([cell class])], nil);
}
void WCGMsgTimeApply(UIView *cell) {
    if (!WCGMsgTimeEnabled()) { WCGMsgTimeHide(cell); return; }
    if (!cell.window) return;
    if (WCGClassNameHas([cell class], @"System", 0)) { WCGMsgTimeHide(cell); return; }
    NSString *src = nil;
    id wrap = WCGMsgCellWrapEx(cell, &src);
    if (!wrap) { WCGMsgTimeFail(cell, @"nowrap", nil, nil); return; }
    unsigned int t = 0;
    @try { t = [[wrap valueForKey:@"m_uiCreateTime"] unsignedIntValue]; } @catch (__unused NSException *e) { t = 0; }
    if (!t) { WCGMsgTimeFail(cell, @"zero", src, nil); return; }
    NSString *bvia = nil;
    CGRect bubble = WCGMsgCellBubbleRectEx(cell, &bvia);
    if (CGRectIsNull(bubble) || CGRectIsEmpty(bubble)) { WCGMsgTimeFail(cell, @"nobubble", src, nil); return; }
    BOOL isSender = WCGMsgCellIsSender(cell);
    // 0.1-2s：头像拿不到 / 藏着 / frame 不是有限值 = 长消息的后续分段（设备：avatar={{inf, inf}, {0, 0}}）→ 这个 cell 不放时间，已有的 9496 全拿掉；
    //   不再退回「气泡旁边」（以前设成头像下方时后续分段会冒出好几个 09:17）
    CGRect avatar = CGRectNull;
    @try {
        UIView *hv = [cell respondsToSelector:@selector(getHeadImageView)] ? [(CommonMessageCellView *)cell getHeadImageView] : nil;
        if ([hv isKindOfClass:[UIView class]] && !hv.hidden && hv.alpha > 0.01 && hv.superview && [hv isDescendantOfView:cell] && !CGRectIsEmpty(hv.bounds)) avatar = [hv convertRect:hv.bounds toView:cell];
    } @catch (__unused NSException *e) {}
    if (!CGRectIsNull(avatar) && !(isfinite(avatar.origin.x) && isfinite(avatar.origin.y) && isfinite(avatar.size.width) && isfinite(avatar.size.height) && avatar.size.width >= 1 && avatar.size.height >= 1)) avatar = CGRectNull;
    NSInteger pos = WCGMsgTimePos();
    UILabel *lb = objc_getAssociatedObject(cell, &kWCGMTLabelKey);
    if (CGRectIsNull(avatar)) {
        NSUInteger n0 = WCGMsgTimePurge(cell, nil);
        if (lb) { [lb removeFromSuperview]; objc_setAssociatedObject(cell, &kWCGMTLabelKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        WCGMsgTimeLog(cell, pos, n0, @"noAvatar");
        return;
    }
    if (lb && lb.superview != cell) { [lb removeFromSuperview]; lb = nil; }
    NSUInteger nFound = WCGMsgTimePurge(cell, lb);   // 0.1-2s：每个 cell 只留一个
    BOOL changed = NO;
    if (!lb) {
        lb = [[UILabel alloc] init];
        lb.tag = kWCGTagMsgTime;
        lb.userInteractionEnabled = NO;
        lb.backgroundColor = [UIColor clearColor];
        lb.numberOfLines = 1;
        objc_setAssociatedObject(cell, &kWCGMTLabelKey, lb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cell addSubview:lb];
        changed = YES;
    }
    CGFloat fs = WCGMsgTimeFontSize();
    if (!lb.font || fabs(lb.font.pointSize - fs) > 0.01) { lb.font = [UIFont monospacedDigitSystemFontOfSize:fs weight:UIFontWeightRegular]; changed = YES; }
    UIColor *col = WCGMsgTimeColor() ?: [UIColor secondaryLabelColor];
    if (![lb.textColor isEqual:col]) lb.textColor = col;
    NSString *fmt = WCGMsgTimeFormat();
    NSArray *st = objc_getAssociatedObject(lb, &kWCGMTStateKey);
    if (!(st.count == 2 && [st[0] unsignedIntValue] == t && [st[1] isEqualToString:fmt])) {
        NSString *s = nil;
        @try { s = [WCGMsgTimeFormatter(fmt) stringFromDate:[NSDate dateWithTimeIntervalSince1970:t]]; } @catch (__unused NSException *e) { s = nil; }
        lb.text = s.length ? s : @"";
        objc_setAssociatedObject(lb, &kWCGMTStateKey, @[@(t), fmt], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        changed = YES;
    }
    if (changed) [lb sizeToFit];
    if (!lb.text.length) { WCGMsgTimeHide(cell); return; }
    CGSize z = lb.bounds.size;
    CGFloat W = cell.bounds.size.width;
    CGRect lf;
    if (pos == 0) {
        lf = CGRectMake(isSender ? CGRectGetMinX(bubble) - 4 - z.width : CGRectGetMaxX(bubble) + 4, CGRectGetMaxY(bubble) - z.height - 1, z.width, z.height);
        UIView *ar = [cell viewWithTag:kWCGAntiRecallLabelTag];
        if (ar && !ar.hidden && ar.superview == cell && CGRectIntersectsRect(ar.frame, lf))
            lf.origin.x = isSender ? CGRectGetMinX(ar.frame) - 4 - z.width : CGRectGetMaxX(ar.frame) + 4;
        if (lf.origin.x < 2 || CGRectGetMaxX(lf) > W - 2) {
            lf.origin.y = CGRectGetMaxY(bubble) + 1;
            lf.origin.x = isSender ? CGRectGetMaxX(bubble) - z.width : CGRectGetMinX(bubble);
        }
    } else {
        lf = CGRectMake(CGRectGetMidX(avatar) - z.width / 2.0, pos == 1 ? CGRectGetMinY(avatar) - z.height - 1 : CGRectGetMaxY(avatar) + 1, z.width, z.height);
        lf.origin.x = MIN(MAX(lf.origin.x, 2), W - z.width - 2);
        // 让开别的文字（发送人名字等）：3 层内看得见、有字的 UILabel，不在气泡里
        NSMutableArray *obs = [NSMutableArray array];
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 120) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x == lb || x.tag == kWCGAntiRecallLabelTag || x.tag == kWCGTagQuoteArrow) continue;
            if (x != cell && (x.hidden || x.alpha < 0.05)) continue;
            if ([x isKindOfClass:[UILabel class]] && ((UILabel *)x).text.length) {
                CGRect f = [x convertRect:x.bounds toView:cell];
                if (!CGRectContainsRect(CGRectInset(bubble, -2, -2), f)) [obs addObject:[NSValue valueWithCGRect:f]];
                continue;
            }
            if (d < 3) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
        for (int pass = 0; pass < 3; pass++) {
            BOOL moved = NO;
            for (NSValue *v in obs) {
                CGRect f = v.CGRectValue;
                if (!CGRectIntersectsRect(f, lf)) continue;
                lf.origin.y = pos == 1 ? CGRectGetMinY(f) - z.height - 1 : CGRectGetMaxY(f) + 1;
                moved = YES;
            }
            if (!moved) break;
        }
    }
    // 0.1-2p：让开「回复」箭头 + 字（IMG_2912 右边头像旁重叠）：碰到就挪到它下面（头像上方时挪到它上面）
    CGRect arw = WCGQuoteArrowRectInCell(cell);
    if (!CGRectIsNull(arw) && CGRectIntersectsRect(arw, lf)) {
        lf.origin.y = pos == 1 ? CGRectGetMinY(arw) - z.height - 1 : CGRectGetMaxY(arw) + 1;
        if (lf.origin.y < 0 || CGRectGetMaxY(lf) > cell.bounds.size.height) {   // 上下放不下：横向挪出箭头外
            lf.origin.y = MIN(MAX(lf.origin.y, 0), cell.bounds.size.height - z.height);
            lf.origin.x = isSender ? MAX(CGRectGetMaxX(arw) + 1, lf.origin.x) : MIN(CGRectGetMinX(arw) - 1 - z.width, lf.origin.x);
            if (isSender && CGRectGetMaxX(lf) > W - 2) lf.origin.x = W - 2 - z.width;
            if (!isSender && lf.origin.x < 2) lf.origin.x = 2;
        }
    }
    CGFloat yo = WCGMsgTimeYOffset();   // 0.1-2w：竖直偏移，夹在 cell 里
    if (fabs(yo) > 0.01) lf.origin.y = MIN(MAX(lf.origin.y + yo, 0), MAX(0, cell.bounds.size.height - z.height));
    WCGSetFrameIfNeeded(lb, lf);
    if (lb.hidden) lb.hidden = NO;
    // 只在最上面是微信自己的视图时才提到最上（和「已撤回」标签 / 引用箭头互相不抢，免得来回换顺序）
    NSInteger lt = cell.subviews.lastObject.tag;
    if (lt != kWCGTagMsgTime && lt != kWCGTagQuoteArrow && lt != kWCGAntiRecallLabelTag) [cell bringSubviewToFront:lb];
    WCGMsgTimeLog(cell, pos, nFound, nil);
    NSString *k = [NSString stringWithFormat:@"msg time src=%@ via=%@ pos=%ld ok=1 side=%@ cls=%@", src, bvia, (long)pos, isSender ? @"R" : @"L", NSStringFromClass([cell class])];
    WCGDiagOnChange(k, [k stringByAppendingFormat:@" text=%@ frame=%@ bubble=%@ avatar=%@", lb.text, NSStringFromCGRect(lf), NSStringFromCGRect(bubble), NSStringFromCGRect(avatar)]);
}

// ================= 0.1-2p：微信居中时间条（ChatTimeCellView）=================
// 设置「系统时间」：0 不改（默认）/ 1 隐藏 / 2 移除。
//   隐藏：ChatTimeCellView layoutSubviews 之后把它的直接子视图钉隐身（WCGPinInvisible，微信再设 alpha / hidden 也出不来；钉不了就 alpha 0 并记原值），
//     行高不变（留一条空白）；改回 0 换回原样。我们自己的视图（tag 9400–9599）不碰。
//   移除（收起行高）：repo 里没有设备证实过的时间条行高路径（没 hook 过 BaseMsgContentViewController tableView:heightForRowAtIndexPath:，
//     ChatTimeViewModel 的量高方法也没用过），按规矩不盲调 → 先按隐藏处理，另记一次 `sys time remove dump`：ChatTimeViewModel / ChatTimeCellView
//     名字里带 height / size / measure 的方法（实例 + 类方法，带类型编码），下一轮据此决定。
// 诊断（同样内容只记一次）：`sys time mode= via= ok=`。
static NSInteger WCGSysTimeModeRead(void) { NSInteger v = [[NSUserDefaults standardUserDefaults] integerForKey:kWCGKeySysTimeMode]; return (v >= 0 && v <= 2) ? v : 0; }
NSInteger WCGSysTimeMode(void) { WCG_PREF_CACHED(NSInteger, WCGSysTimeModeRead()); }
static char kWCGSTMapKey;   // 时间条 view 上：NSMapTable 子视图(weak) → @"pin" | NSNumber(原 alpha)
static void WCGSysTimeRestore(UIView *tv) {
    NSMapTable *m = objc_getAssociatedObject(tv, &kWCGSTMapKey);
    if (!m) return;
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        id how = [m objectForKey:x];
        if ([how isEqual:@"pin"]) WCGPinInvisible(x, NO);
        else if ([how isKindOfClass:[NSNumber class]]) x.alpha = [how doubleValue];
    }
    objc_setAssociatedObject(tv, &kWCGSTMapKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGSysTimeRemoveDump(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSMutableString *ms = [NSMutableString stringWithString:@"sys time remove dump (height/size/measure methods):"];
    for (NSString *cn in @[@"ChatTimeViewModel", @"ChatTimeCellView"]) {
        Class c0 = NSClassFromString(cn);
        if (!c0) { [ms appendFormat:@"\n  %@ = (no class)", cn]; continue; }
        for (int meta = 0; meta < 2; meta++) {
            int n = 0;
            [ms appendFormat:@"\n  %@%@:", meta ? @"+" : @"-", cn];
            for (Class c = meta ? object_getClass(c0) : c0; c && n < 40; c = class_getSuperclass(c)) {
                NSString *cname = NSStringFromClass(c);
                if ([cname isEqualToString:@"NSObject"] || [cname isEqualToString:@"UIView"] || [cname isEqualToString:@"UIResponder"]) break;
                unsigned int cnt = 0;
                Method *ml = class_copyMethodList(c, &cnt);
                for (unsigned int i = 0; i < cnt && n < 40; i++) {
                    NSString *sn = NSStringFromSelector(method_getName(ml[i]));
                    NSString *low = sn.lowercaseString;
                    if (![low containsString:@"height"] && ![low containsString:@"size"] && ![low containsString:@"measure"]) continue;
                    [ms appendFormat:@" %@[%s]@%@", sn, method_getTypeEncoding(ml[i]) ?: "?", cname];
                    n++;
                }
                if (ml) free(ml);
            }
        }
    }
    WCGDiagLog(ms);
}
// 0.1-2q：移除（模式 2）= 时间条行高收起。设备 dump（WCGlow-0.1-2-diag-726cef0e5aa7）证实：
//   -[ChatTimeViewModel measure:]  {CGSize=dd}32@0:8{CGSize=dd}16（ChatTimeViewModel 自己的）
//   -[BaseChatViewModel rowHeight] d16@0:8（ChatTimeViewModel 继承来的）
// 钩法（WCGHookOwnOrAdd，先核对类存在 + 类型编码）：measure: 是 ChatTimeViewModel 自己的 → MSHookMessageEx；rowHeight 是继承的 → 只给 ChatTimeViewModel
//   class_addMethod（父类 BaseChatViewModel 和别的消息 vm 不受影响），实现里再核对 isKindOfClass:ChatTimeViewModel。
// 模式 2 时 measure: 返回 (原宽, 0.01)、rowHeight 返回 0.01（不用 0：避免「0 = 还没量」被反复重量）；别的模式调原实现。
// 微信会缓存行高 → 改模式后重进聊天生效。隐藏子视图那条路照旧（行高收起后时间条也不会露出来）。
// 量高可能在后台线程跑：钩子里只做算术 + 读缓存偏好，诊断丢回主线程（WCGDiagOnChange 不是线程安全的），每次模式变化各记一次。
static const CGFloat kWCGSysTimeRemovedH = 0.01;
static IMP gWCGSTOrigMeasure = NULL, gWCGSTOrigRowHeight = NULL;
static Class gWCGSTVMClass = Nil;
static void WCGSysTimeDiagAsync(NSString *via, double h, NSInteger mode) {
    static int64_t lastGen[2] = {-1, -1};
    int idx = [via isEqualToString:@"measure"] ? 0 : 1;
    int64_t g = __atomic_load_n(&gWCGPrefGen, __ATOMIC_ACQUIRE);   // 偏好代号变了（改过模式）才再记
    if (__atomic_load_n(&lastGen[idx], __ATOMIC_ACQUIRE) == g) return;
    __atomic_store_n(&lastGen[idx], g, __ATOMIC_RELEASE);
    dispatch_async(dispatch_get_main_queue(), ^{
        WCGDiagOnChange([NSString stringWithFormat:@"sys time remove via=%@ mode=%ld", via, (long)mode],
                        [NSString stringWithFormat:@"sys time remove via=%@ mode=%ld h=%.2f->%.2f", via, (long)mode, h, mode == 2 ? kWCGSysTimeRemovedH : h]);
    });
}
static CGSize WCGSTHookMeasure(id self, SEL _cmd, CGSize arg) {
    CGSize r = gWCGSTOrigMeasure ? ((CGSize (*)(id, SEL, CGSize))gWCGSTOrigMeasure)(self, _cmd, arg) : arg;
    NSInteger mode = WCGSysTimeMode();
    if (mode == 2) { WCGSysTimeDiagAsync(@"measure", r.height, mode); return CGSizeMake(arg.width, kWCGSysTimeRemovedH); }
    return r;
}
static double WCGSTHookRowHeight(id self, SEL _cmd) {
    double h = gWCGSTOrigRowHeight ? ((double (*)(id, SEL))gWCGSTOrigRowHeight)(self, _cmd) : 0;
    NSInteger mode = WCGSysTimeMode();
    if (mode == 2 && gWCGSTVMClass && [self isKindOfClass:gWCGSTVMClass]) { WCGSysTimeDiagAsync(@"rowHeight", h, mode); return kWCGSysTimeRemovedH; }
    return h;
}
void WCGSysTimeHooksInstall(void) {
    static BOOL done = NO;
    if (done) return;
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ WCGSysTimeHooksInstall(); }); return; }
    done = YES;
    Class c = objc_getClass("ChatTimeViewModel");
    if (!c) { WCGDiagLog(@"sys time remove hooks: no ChatTimeViewModel class"); return; }
    gWCGSTVMClass = c;
    NSMutableString *ms = [NSMutableString stringWithString:@"sys time remove hooks:"];
    SEL sm = NSSelectorFromString(@"measure:"), sr = NSSelectorFromString(@"rowHeight");
    Method mm = class_getInstanceMethod(c, sm), mr = class_getInstanceMethod(c, sr);
    const char *em = mm ? method_getTypeEncoding(mm) : NULL, *er = mr ? method_getTypeEncoding(mr) : NULL;
    NSString *how = nil;
    if (em && strncmp(em, "{CGSize=dd}", 11) == 0 && method_getNumberOfArguments(mm) == 3) {
        char a2[32] = {0};
        method_getArgumentType(mm, 2, a2, sizeof(a2));
        if (strncmp(a2, "{CGSize=dd}", 11) == 0) {
            gWCGSTOrigMeasure = WCGHookOwnOrAdd(c, sm, (IMP)WCGSTHookMeasure, &how);
            [ms appendFormat:@" measure:=%@", how];
        } else [ms appendFormat:@" measure:=badarg(%s)", a2];
    } else [ms appendFormat:@" measure:=%@", em ? [NSString stringWithFormat:@"badenc(%s)", em] : @"missing"];
    if (er && er[0] == 'd' && method_getNumberOfArguments(mr) == 2) {
        how = nil;
        gWCGSTOrigRowHeight = WCGHookOwnOrAdd(c, sr, (IMP)WCGSTHookRowHeight, &how);
        [ms appendFormat:@" rowHeight=%@", how];
    } else [ms appendFormat:@" rowHeight=%@", er ? [NSString stringWithFormat:@"badenc(%s)", er] : @"missing"];
    WCGDiagLog(ms);
}
void WCGSysTimeApply(UIView *tv) {
    NSInteger mode = WCGSysTimeMode();
    if (mode == 0) { WCGSysTimeRestore(tv); return; }
    if (mode == 2) { WCGSysTimeRemoveDump(); WCGSysTimeHooksInstall(); }   // 0.1-2q：钩子在这里兜底装（启动时 WCGLazyHooksCheck、设置页选「移除」也装）
    NSMapTable *m = objc_getAssociatedObject(tv, &kWCGSTMapKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(tv, &kWCGSTMapKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSUInteger n = 0, pinned = 0;
    for (UIView *x in tv.subviews) {
        if (x.tag >= 9400 && x.tag < 9600) continue;
        n++;
        id how = [m objectForKey:x];
        if ([how isEqual:@"pin"]) { pinned++; continue; }
        if ([how isKindOfClass:[NSNumber class]]) { if (x.alpha > 0.001) x.alpha = 0; continue; }
        if (WCGPinIsInvisible(x)) continue;   // 别人钉的不碰
        if (WCGPinInvisible(x, YES)) { [m setObject:@"pin" forKey:x]; pinned++; }
        else { [m setObject:@(x.alpha) forKey:x]; x.alpha = 0; }
    }
    WCGDiagOnChange([NSString stringWithFormat:@"sys time mode=%ld via=%@ ok=%d", (long)mode, mode == 2 ? (gWCGSTOrigMeasure || gWCGSTOrigRowHeight ? @"hide+height" : @"hide(no height hook)") : @"hide", n > 0],
                    [NSString stringWithFormat:@"sys time mode=%ld via=%@ ok=%d subviews=%lu pinned=%lu cls=%@ frame=%@", (long)mode, mode == 2 ? (gWCGSTOrigMeasure || gWCGSTOrigRowHeight ? @"hide+height" : @"hide(no height hook)") : @"hide", n > 0, (unsigned long)n, (unsigned long)pinned, NSStringFromClass([tv class]), NSStringFromCGRect(tv.frame)]);
}
