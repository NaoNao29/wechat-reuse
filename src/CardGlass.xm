// WCGlow · CardGlass
// 0.1-2o：消息卡片换液态玻璃——合并转发「聊天记录」卡片（tag 68）、音乐卡片（tag 69），都默认关。
// 另外放 0.1-2o 几个功能共用的小工具（只记一次的诊断、一次性视图树 dump、消息 cell 的 wrap / 自己发的 / 气泡区、可见消息重排）。
//
// 哪种卡片（每条消息只判断一次，结果记在 wrap 上）：
//   • cell 类名含 Record（不含 Voice）→ 聊天记录；含 Music → 音乐（类名是猜的方向，设备诊断 `fwd glass cls=` / `music glass cls=` 回传真名）；
//   • 否则 wrap.m_uiMessageType == 49（app 消息）且 m_nsContent 里 <appmsg 之后第一个 <type> = 19 → 聊天记录；3 / 76 → 音乐。
//     m_uiMessageType / m_nsContent 在 WeChatHeaders.h 里（CMessageWrap），KVC 读，@try；19 / 3 / 76 是微信 appmsg 公开的类型号，没在本机核对过。
// 玻璃怎么放（照 0.1-2c / 0.1-2f 文件卡片，设备上证实过 `bubble glass file … via=content:AppFileMessageCellContentView bg=1 cardCls=YYAsyncImageView`）：
//   1. 内容视图 = 类名含 ContentView、≥ 120×40 的视图（4 层内最大的）；底图 = 它的兄弟里类名含 ImageView、看得见（或我们钉过）、
//      和它重合 ≥ 80% 的 → WCGPinInvisible（微信再设也出不来）；玻璃 = 内容视图的区（不带尖角），插在最底下那块底图下面；
//   2. 没有内容视图：getBgImageView（≥ 40×30）钉隐身，玻璃 = 它的区去掉尖角那侧 5.5pt；
//   3. 两样都没有 → 什么都不动（fail-safe），记一次视图树。
//   圆角 = 「气泡圆角」（同气泡玻璃），不染色，文字 / 封面 / 按钮不动。原值都记着，关掉 / cell 复用成别的消息就换回。
//   音乐卡片（tag 69）同一套，另外第 3 步把卡片区里整块的封面色底（大图 / 底色）也藏掉；来源行「QQ音乐」在卡片区外，不动。
// 诊断（同样的内容只记一次）：`fwd glass cls= via= apptype= ok=`、`music glass cls= bg= apptype= ok=`；第一次记 `card glass dump kind=`。
// 0.1-2p：音乐再认（apptype 92、音乐专有 XML 标签、按样子：来源行含「音乐」+ 封面色整片底）、兜底放法 fill:、`cell seen` / `music looks` / `card glass dump kind=music-cand` 诊断，见下面「音乐卡片再认一次」一节。

#import "WCG.h"
#import <substrate.h>

static BOOL WCGFwdGlassRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyFwdGlass]; }
BOOL WCGFwdGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGFwdGlassRead()); }
static BOOL WCGMusicGlassRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyMusicGlass]; }
BOOL WCGMusicGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGMusicGlassRead()); }
static BOOL WCGArticleGlassRead(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kWCGKeyArticleGlass]; }
BOOL WCGArticleGlassEnabled(void) { WCG_PREF_CACHED(BOOL, WCGArticleGlassRead()); }   // 0.1-2w：tag 76

// ================= 共用小工具 =================
void WCGDiagOnChange(NSString *key, NSString *line) {
    static NSMutableSet *seen = nil;
    static NSMutableArray *order = nil;
    if (!key.length) return;
    if (!seen) { seen = [NSMutableSet set]; order = [NSMutableArray array]; }
    if ([seen containsObject:key]) return;
    [seen addObject:key];
    [order addObject:key];
    if (order.count > 200) { [seen removeObject:order[0]]; [order removeObjectAtIndex:0]; }
    WCGDiagLog(line.length ? line : key);
}
// 0.1-2z 第 4 项：同一个 slot 上一行一样就不记（返回 NO）；变了才记、返回 YES。主线程用。
BOOL WCGDiagChanged(NSString *slot, NSString *sig) {
    static NSMutableDictionary<NSString *, NSString *> *last = nil;
    if (!slot.length) return YES;
    if (!last) last = [NSMutableDictionary dictionary];
    NSString *v = sig ?: @"";
    if ([last[slot] isEqualToString:v]) return NO;
    if (last.count > 200 && !last[slot]) [last removeAllObjects];
    last[slot] = v;
    return YES;
}
void WCGDiagViewDump(NSString *title, UIView *root, UIView *rel) {
    if (!root) return;
    if (!rel) rel = root;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"%@ cls=%@ frame=%@:", title, NSStringFromClass([root class]), NSStringFromCGRect(root.frame)];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int n = 0;
    while (st.count && n < 60 && ms.length < 3000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != root) {
            n++;
            CGFloat r = 0, g = 0, b = 0, a = 0;
            if (x.backgroundColor) [x.backgroundColor getRed:&r green:&g blue:&b alpha:&a];
            [ms appendFormat:@"\n  %*s%@%@%@%@%@%@%@", d * 2, "", NSStringFromClass([x class]), NSStringFromCGRect([x convertRect:x.bounds toView:rel]),
                x.hidden ? @" H" : @"", x.alpha < 0.99 ? [NSString stringWithFormat:@" a=%.2f", x.alpha] : @"",
                a > 0.01 ? [NSString stringWithFormat:@" bg=%02X%02X%02X/%.2f", (int)(r * 255), (int)(g * 255), (int)(b * 255), a] : @"",
                x.tag ? [NSString stringWithFormat:@" t=%ld", (long)x.tag] : @"",
                [x isKindOfClass:[UILabel class]] ? [NSString stringWithFormat:@" \"%@\"", [((UILabel *)x).text ?: @"" substringToIndex:MIN((NSUInteger)12, ((UILabel *)x).text.length)]] : @""];
        }
        if (d < 3) for (UIView *c in [x.subviews reverseObjectEnumerator]) [st addObject:@[c, @(d + 1)]];
    }
    // 候选 ivar：对象型、名字里有 view / bg / content / refer / time / label（不分大小写），只记名字和值的类
    [ms appendString:@"\n  ivars:"];
    int iv = 0;
    for (Class c = [root class]; c && c != [UIView class] && iv < 30; c = class_getSuperclass(c)) {
        unsigned int cnt = 0;
        Ivar *list = class_copyIvarList(c, &cnt);
        for (unsigned int i = 0; i < cnt && iv < 30; i++) {
            const char *nm = ivar_getName(list[i]), *ty = ivar_getTypeEncoding(list[i]);
            if (!nm || !ty || ty[0] != '@') continue;
            NSString *name = [NSString stringWithUTF8String:nm];
            NSString *low = name.lowercaseString;
            BOOL want = NO;
            for (NSString *w in @[@"view", @"bg", @"content", @"refer", @"time", @"label", @"music", @"record"]) if ([low containsString:w]) { want = YES; break; }
            if (!want) continue;
            id v = nil;
            @try { v = object_getIvar(root, list[i]); } @catch (__unused NSException *e) { v = nil; }
            [ms appendFormat:@" %@=%@", name, v ? NSStringFromClass([v class]) : @"nil"];
            iv++;
        }
        if (list) free(list);
    }
    WCGDiagLog(ms);
}
// ---- 0.1-2p：wrap 来源（表情 cell 设备上 vm.messageWrap 拿不到：`msg time … why=nowrap cls=AppEmoticonMessageCellView`）----
// 只读 respondsToSelector 过的 getter 和 ivar（object_getIvar），不盲调。结果都核对是 CMessageWrap。
// 0.1-2q：钩一个实例方法——类自己有这个方法 → MSHookMessageEx；是继承来的 → 只在这个类上 class_addMethod（orig = 父类当时的实现），
//   不碰父类（别的子类不受影响）。how = hook | add | missing | fail；返回 orig（NULL = 没装上）。调用方先核对类型编码。
IMP WCGHookOwnOrAdd(Class c, SEL s, IMP repl, NSString **how) {
    Method m = c ? class_getInstanceMethod(c, s) : NULL;
    if (!m) { if (how) *how = @"missing"; return NULL; }
    BOOL own = NO;
    unsigned int n = 0;
    Method *ml = class_copyMethodList(c, &n);
    for (unsigned int i = 0; i < n; i++) if (method_getName(ml[i]) == s) { own = YES; break; }
    if (ml) free(ml);
    IMP orig = NULL;
    if (own) {
        @try { MSHookMessageEx(c, s, repl, &orig); } @catch (__unused NSException *e) { orig = NULL; }
        if (how) *how = orig ? @"hook" : @"fail";
        return orig;
    }
    IMP sup = method_getImplementation(m);
    if (class_addMethod(c, s, repl, method_getTypeEncoding(m))) { if (how) *how = @"add"; return sup; }
    if (how) *how = @"fail";
    return NULL;
}
static BOOL WCGIsWrap(id w) {
    static Class wc = nil;
    if (!wc) wc = NSClassFromString(@"CMessageWrap");
    return w && (!wc || [w isKindOfClass:wc]);
}
// ivar 类型编码 @"X"：X 是 base 或它的子类
static BOOL WCGIvarTypeIs(Ivar iv, Class base) {
    const char *ty = ivar_getTypeEncoding(iv);
    if (!ty || ty[0] != '@' || ty[1] != '"' || !base) return NO;
    NSString *t = [NSString stringWithUTF8String:ty + 2];
    NSRange q = [t rangeOfString:@"\""];
    if (q.location == NSNotFound) return NO;
    NSRange lt = [t rangeOfString:@"<"];
    NSUInteger end = (lt.location != NSNotFound && lt.location < q.location) ? lt.location : q.location;
    Class c = NSClassFromString([t substringToIndex:end]);
    return c && (c == base || [c isSubclassOfClass:base]);
}
// 在 obj 的类链（到 NSObject / UIView 为止）里找第一个类型是 base 的 ivar，按类缓存（NSValue(Ivar) 或 NSNull）
static Ivar WCGIvarOfType(id obj, Class base, NSMutableDictionary *cache) {
    if (!obj || !base) return NULL;
    NSString *ck = NSStringFromClass([obj class]);
    id hit = cache[ck];
    if (hit) return [hit isKindOfClass:[NSValue class]] ? (Ivar)[hit pointerValue] : NULL;
    Ivar found = NULL;
    for (Class c = [obj class]; c && c != [NSObject class] && c != [UIView class] && !found; c = class_getSuperclass(c)) {
        unsigned int cnt = 0;
        Ivar *list = class_copyIvarList(c, &cnt);
        for (unsigned int i = 0; i < cnt; i++) if (WCGIvarTypeIs(list[i], base)) { found = list[i]; break; }
        if (list) free(list);
    }
    if (cache.count > 120) [cache removeAllObjects];
    cache[ck] = found ? [NSValue valueWithPointer:found] : [NSNull null];
    return found;
}
static id WCGIvarValue(id obj, Ivar iv) {
    if (!obj || !iv) return nil;
    const char *ty = ivar_getTypeEncoding(iv);
    if (!ty || ty[0] != '@') return nil;
    @try { return object_getIvar(obj, iv); } @catch (__unused NSException *e) { return nil; }
}
static id WCGIvarNamed(id obj, NSArray<NSString *> *names, NSString **got) {
    for (NSString *n in names) {
        Ivar iv = class_getInstanceVariable([obj class], n.UTF8String);
        id v = WCGIvarValue(obj, iv);
        if (v) { if (got) *got = n; return v; }
    }
    return nil;
}
id WCGMsgCellViewModel(UIView *cell) {
    id vm = nil;
    @try { vm = [cell respondsToSelector:@selector(viewModel)] ? [(CommonMessageCellView *)cell viewModel] : nil; } @catch (__unused NSException *e) { vm = nil; }
    if (vm) return vm;
    static NSMutableDictionary *c = nil;
    if (!c) c = [NSMutableDictionary dictionary];
    Class bvm = NSClassFromString(@"BaseMessageViewModel");
    return WCGIvarValue(cell, WCGIvarOfType(cell, bvm, c));
}
id WCGMsgCellWrapEx(UIView *cell, NSString **src) {
    if (src) *src = nil;
    id vm = WCGMsgCellViewModel(cell);
    @try {
        if (vm && [vm respondsToSelector:@selector(messageWrap)]) {
            id w = [(BaseMessageViewModel *)vm messageWrap];
            if (WCGIsWrap(w)) { if (src) *src = @"vm.messageWrap"; return w; }
        }
    } @catch (__unused NSException *e) {}
    @try {
        if ([cell respondsToSelector:@selector(getCurrentMessageWrap)]) {   // 文本 cell 设备上一直在用（Common.xm WCGWrapForCellView）
            id w = [cell performSelector:@selector(getCurrentMessageWrap)];
            if (WCGIsWrap(w)) { if (src) *src = @"cell.getCurrentMessageWrap"; return w; }
        }
    } @catch (__unused NSException *e) {}
    Class wc = NSClassFromString(@"CMessageWrap");
    static NSMutableDictionary *cellC = nil, *vmC = nil;
    if (!cellC) { cellC = [NSMutableDictionary dictionary]; vmC = [NSMutableDictionary dictionary]; }
    Ivar iv = WCGIvarOfType(cell, wc, cellC);
    id w = WCGIvarValue(cell, iv);
    if (WCGIsWrap(w)) { if (src) *src = [NSString stringWithFormat:@"cell.ivar:%s", ivar_getName(iv)]; return w; }
    if (!vm) return nil;
    iv = WCGIvarOfType(vm, wc, vmC);
    w = WCGIvarValue(vm, iv);
    if (WCGIsWrap(w)) { if (src) *src = [NSString stringWithFormat:@"vm.ivar:%s", ivar_getName(iv)]; return w; }
    NSString *got = nil;
    w = WCGIvarNamed(vm, @[@"m_msgWrap", @"_msgWrap", @"msgWrap", @"m_messageWrap", @"_messageWrap", @"messageWrap"], &got);
    if (WCGIsWrap(w)) { if (src) *src = [@"vm.ivarName:" stringByAppendingString:got]; return w; }
    @try {
        SEL mw = NSSelectorFromString(@"msgWrap");
        Method mm = class_getInstanceMethod([vm class], mw);
        if (mm && method_getNumberOfArguments(mm) == 2 && [vm respondsToSelector:mw]) {
            char rt[8] = {0};
            method_getReturnType(mm, rt, sizeof(rt));
            w = rt[0] == '@' ? ((id (*)(id, SEL))objc_msgSend)(vm, mw) : nil;
            if (WCGIsWrap(w)) { if (src) *src = @"vm.msgWrap"; return w; }
        }
    } @catch (__unused NSException *e) {}
    return nil;
}
id WCGMsgCellWrap(UIView *cell) { return WCGMsgCellWrapEx(cell, NULL); }
// 拿不到 wrap 时一次性记：viewModel 类 + 它的 ivar（名字:类型），cell 里类型带 Wrap / Model 的 ivar
void WCGMsgCellWrapDump(NSString *title, UIView *cell) {
    id vm = WCGMsgCellViewModel(cell);
    NSMutableString *ms = [NSMutableString stringWithFormat:@"%@ cell=%@ vm=%@", title, NSStringFromClass([cell class]), vm ? NSStringFromClass([vm class]) : @"nil"];
    int n = 0;
    if (vm) {
        [ms appendString:@"\n  vm ivars:"];
        for (Class c = [vm class]; c && c != [NSObject class] && n < 60; c = class_getSuperclass(c)) {
            unsigned int cnt = 0;
            Ivar *list = class_copyIvarList(c, &cnt);
            for (unsigned int i = 0; i < cnt && n < 60; i++, n++) [ms appendFormat:@" %s:%s", ivar_getName(list[i]) ?: "?", ivar_getTypeEncoding(list[i]) ?: "?"];
            if (list) free(list);
        }
    }
    [ms appendString:@"\n  cell ivars(Wrap/Model):"];
    n = 0;
    for (Class c = [cell class]; c && c != [UIView class] && n < 30; c = class_getSuperclass(c)) {
        unsigned int cnt = 0;
        Ivar *list = class_copyIvarList(c, &cnt);
        for (unsigned int i = 0; i < cnt && n < 30; i++) {
            const char *ty = ivar_getTypeEncoding(list[i]);
            if (!ty || ty[0] != '@') continue;
            NSString *t = [NSString stringWithUTF8String:ty];
            if (![t containsString:@"Wrap"] && ![t containsString:@"Model"]) continue;
            id v = WCGIvarValue(cell, list[i]);
            [ms appendFormat:@" %s:%@=%@", ivar_getName(list[i]) ?: "?", t, v ? NSStringFromClass([v class]) : @"nil"];
            n++;
        }
        if (list) free(list);
    }
    WCGDiagLog(ms);
}
BOOL WCGMsgCellIsSender(UIView *cell) {
    @try {
        id vm = [cell respondsToSelector:@selector(viewModel)] ? [(CommonMessageCellView *)cell viewModel] : nil;
        if (vm && [vm respondsToSelector:@selector(isSender)]) return [(BaseMessageViewModel *)vm isSender];
    } @catch (__unused NSException *e) {}
    return NO;
}
// ---- 气泡 / 内容区（cell 坐标）----
// 0.1-2p：设备上视频 cell 的 getBgImageView 换算出 {{0,0},{131,220}}（不在 cell 视图树里，convertRect 退化成自己的坐标）→
//   1. getBgImageView：必须在 cell 视图树里、看得见（或被我们钉隐身）、换算后不是贴 (0,0) 的；
//   2. 媒体（图片 / 视频 / 表情，或 1 不成立）：cell ivar 里名字像内容视图的（*emoticonView / *ImageView / *Thumb* / *VideoView / *contentView，
//      排除头像 / 底 / 遮罩 / 图标 / 状态 / 引用等），在 cell 视图树里、整条祖先链看得见、≥ 30×30、不包住头像、宽 < cell 的 85% → 取最大的；
//   3. 视图树 5 层内类名含 Emoticon / Thumb / Video / ImageView 的同样条件取最大；
//   4. m_bubbleBorderFrame（旧兜底）。
static BOOL WCGViewChainVisible(UIView *v, UIView *root) {
    for (UIView *x = v; x && x != root; x = x.superview) if (x.hidden || x.alpha < 0.01) return NO;
    return YES;
}
static UIView *WCGMsgCellHeadView(UIView *cell) {
    @try {
        UIView *hv = [cell respondsToSelector:@selector(getHeadImageView)] ? [(CommonMessageCellView *)cell getHeadImageView] : nil;
        if ([hv isKindOfClass:[UIView class]]) return hv;
    } @catch (__unused NSException *e) {}
    return nil;
}
static BOOL WCGMediaCandOK(UIView *v, UIView *cell, UIView *head, CGRect *outR) {
    if (![v isKindOfClass:[UIView class]] || ![v isDescendantOfView:cell] || v == cell) return NO;
    if (head && (v == head || [v isDescendantOfView:head] || [head isDescendantOfView:v])) return NO;
    if (v.tag >= 9400 && v.tag < 9600) return NO;   // 我们自己的视图
    if (!WCGViewChainVisible(v, cell)) return NO;
    CGRect r = [v convertRect:v.bounds toView:cell];
    if (r.size.width < 30 || r.size.height < 30 || r.size.width > cell.bounds.size.width * 0.85) return NO;
    if (outR) *outR = r;
    return YES;
}
CGRect WCGMsgCellBubbleRectEx(UIView *cell, NSString **via) {
    if (via) *via = nil;
    UIView *head = WCGMsgCellHeadView(cell);
    @try {
        UIView *bg = [cell respondsToSelector:@selector(getBgImageView)] ? [(CommonMessageCellView *)cell getBgImageView] : nil;
        // 气泡玻璃把底图 alpha 设 0（不 hidden）、文件卡片把底图钉隐身——位置都还对
        if ([bg isKindOfClass:[UIView class]] && bg.superview && [bg isDescendantOfView:cell] && !CGRectIsEmpty(bg.bounds) && (!bg.hidden || WCGPinIsInvisible(bg))) {
            CGRect r = [bg convertRect:bg.bounds toView:cell];
            if (!(CGRectGetMinX(r) < 1 && CGRectGetMinY(r) < 1)) { if (via) *via = @"bg"; return r; }
        }
    } @catch (__unused NSException *e) {}
    // 2. ivar
    UIView *best = nil; CGRect bestR = CGRectNull; NSString *bestN = nil;
    static NSArray *want = nil, *skip = nil;
    if (!want) {
        want = @[@"emoticonview", @"imageview", @"thumb", @"videoview", @"contentview", @"picview"];
        skip = @[@"head", @"bg", @"mask", @"bottom", @"icon", @"sending", @"state", @"status", @"avatar", @"tag", @"flag", @"play", @"sight", @"blur", @"source", @"reply", @"refer", @"name", @"label", @"select", @"check", @"progress", @"loading", @"warn"];
    }
    for (Class c = [cell class]; c && c != [UIView class]; c = class_getSuperclass(c)) {
        unsigned int cnt = 0;
        Ivar *list = class_copyIvarList(c, &cnt);
        for (unsigned int i = 0; i < cnt; i++) {
            const char *nm = ivar_getName(list[i]), *ty = ivar_getTypeEncoding(list[i]);
            if (!nm || !ty || ty[0] != '@') continue;
            NSString *low = [NSString stringWithUTF8String:nm].lowercaseString;
            BOOL ok = NO;
            for (NSString *w in want) if ([low containsString:w]) { ok = YES; break; }
            if (!ok) continue;
            for (NSString *w in skip) if ([low containsString:w]) { ok = NO; break; }
            if (!ok) continue;
            UIView *v = WCGIvarValue(cell, list[i]);
            CGRect r;
            if (!WCGMediaCandOK(v, cell, head, &r)) continue;
            if (!best || r.size.width * r.size.height > bestR.size.width * bestR.size.height) { best = v; bestR = r; bestN = [NSString stringWithUTF8String:nm]; }
        }
        if (list) free(list);
    }
    if (best) { if (via) *via = [@"ivar:" stringByAppendingString:bestN]; return bestR; }
    // 3. 视图树
    {
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 200) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != cell && (x.hidden || x.alpha < 0.01 || x == head)) continue;
            if (d < 5) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
            if (x == cell) continue;
            Class xc = [x class];
            if (!(WCGClassNameHas(xc, @"Emoticon", 0) || WCGClassNameHas(xc, @"Thumb", 0) || WCGClassNameHas(xc, @"Video", 0) || WCGClassNameHas(xc, @"ImageView", 0))) continue;
            if (WCGClassNameHas(xc, @"Head", 0)) continue;
            CGRect r;
            if (!WCGMediaCandOK(x, cell, head, &r) || r.size.width < 40 || r.size.height < 40) continue;
            if (!best || r.size.width * r.size.height > bestR.size.width * bestR.size.height) { best = x; bestR = r; }
        }
        if (best) { if (via) *via = [@"tree:" stringByAppendingString:NSStringFromClass([best class])]; return bestR; }
    }
    @try {
        NSValue *v = [cell valueForKey:@"m_bubbleBorderFrame"];
        if ([v isKindOfClass:[NSValue class]] && !CGRectIsEmpty([v CGRectValue])) { if (via) *via = @"borderFrame"; return [v CGRectValue]; }
    } @catch (__unused NSException *e) {}
    return CGRectNull;
}
CGRect WCGMsgCellBubbleRect(UIView *cell) { return WCGMsgCellBubbleRectEx(cell, NULL); }
void WCGMsgCellsRelayoutVisible(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIViewController *chatVC = nil;
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                chatVC = WCGFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (chatVC) break;
            }
            UITableView *tv = chatVC ? WCGFindTableView(chatVC.view) : nil;
            Class cc = NSClassFromString(@"CommonMessageCellView"), tc = NSClassFromString(@"ChatTimeCellView");   // 0.1-2p：时间条也重排（系统时间隐藏 / 换回）
            if (!tv || !cc) return;
            for (UITableViewCell *cell in tv.visibleCells) {
                NSMutableArray *q = [NSMutableArray arrayWithObject:cell.contentView];
                NSUInteger i = 0;
                while (i < q.count && i < 40) {
                    UIView *v = q[i++];
                    if ([v isKindOfClass:cc] || (tc && [v isKindOfClass:tc])) { [v setNeedsLayout]; continue; }
                    [q addObjectsFromArray:v.subviews];
                }
            }
        } @catch (__unused NSException *e) {}
    });
}

// ================= 卡片种类 =================
enum { WCGCardNone = 0, WCGCardFwd = 1, WCGCardMusic = 2, WCGCardArticle = 3 };   // 0.1-2w：3 = 公众号文章 / 链接卡片（appmsg type 5）
static char kWCGCardKindKey;   // wrap 上：@[kind, apptype]
// <appmsg 之后第一个 <type>N</type>；拿不到 = -1
static NSInteger WCGAppMsgType(id wrap) {
    NSString *c = nil;
    @try { c = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) { c = nil; }
    if (![c isKindOfClass:[NSString class]] || c.length < 20) return -1;
    NSRange a = [c rangeOfString:@"<appmsg"];
    if (a.location == NSNotFound) return -1;
    NSRange t = [c rangeOfString:@"<type>" options:0 range:NSMakeRange(a.location, c.length - a.location)];
    if (t.location == NSNotFound) return -1;
    NSUInteger s = NSMaxRange(t);
    NSRange e = [c rangeOfString:@"</type>" options:0 range:NSMakeRange(s, MIN((NSUInteger)12, c.length - s))];
    if (e.location == NSNotFound) return -1;
    NSString *num = [c substringWithRange:NSMakeRange(s, e.location - s)];
    NSInteger v = num.integerValue;
    return (v > 0 || [num isEqualToString:@"0"]) ? v : -1;
}
static NSInteger WCGCardKindOf(UIView *cell, id wrap, NSInteger *appType) {
    if (appType) *appType = -1;
    Class cls = [cell class];
    if (WCGClassNameHas(cls, @"Record", NSCaseInsensitiveSearch) && !WCGClassNameHas(cls, @"Voice", NSCaseInsensitiveSearch)) return WCGCardFwd;
    if (WCGClassNameHas(cls, @"Music", NSCaseInsensitiveSearch)) return WCGCardMusic;
    if (!wrap) return WCGCardNone;
    NSArray *cached = objc_getAssociatedObject(wrap, &kWCGCardKindKey);
    if (cached.count == 2) { if (appType) *appType = [cached[1] integerValue]; return [cached[0] integerValue]; }
    NSInteger kind = WCGCardNone, at = -1;
    unsigned int mt = 0;
    @try { mt = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) { mt = 0; }
    if (mt == 49) {
        at = WCGAppMsgType(wrap);
        if (at == 19) kind = WCGCardFwd;
        else if (at == 3 || at == 76 || at == 92) kind = WCGCardMusic;   // 0.1-2p：加 92
        else if (at == 5) kind = WCGCardArticle;   // 0.1-2w：公众号文章 / 网页链接（appmsg 公开类型号 5；类型号读法同 19 / 76，设备证实）
        else {
            // 0.1-2p：音乐 appmsg 才有的 XML 标签（不认域名，免得把普通网页链接卡当音乐）
            NSString *c = nil;
            @try { c = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) { c = nil; }
            if ([c isKindOfClass:[NSString class]])
                for (NSString *mk in @[@"<musicurl", @"<musicShareItem", @"<songalbumurl", @"<songlyric", @"<musiclowbandurl"])
                    if ([c rangeOfString:mk options:NSCaseInsensitiveSearch].location != NSNotFound) { kind = WCGCardMusic; break; }
        }
    }
    objc_setAssociatedObject(wrap, &kWCGCardKindKey, @[@(kind), @(at)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (appType) *appType = at;
    return kind;
}

// ================= 0.1-2p：音乐卡片再认一次（看得见的样子）=================
// 设备诊断里音乐卡片（QQ 音乐，封面色底、左边小尖角、下面来源行「QQ音乐」）一条 music glass 都没有 → 上面按类名 / appmsg type 没认出来。
// 再加一条按样子认（只在 app 消息 type 49、或拿不到 wrap 且类名含 App 的 cell 上试，文件 / 表情 / 聊天记录除外）：
//   a. 卡片区（WCGMsgCellBubbleRectEx）下面有来源行：UILabel 文字含「音乐」或 Music（不分大小写），上边 ≥ 卡片底 − 2；
//   b. 卡片区里有一块非灰的整片底（≥ 卡片 85%，不是文字类）：看得见的底色饱和度 ≥ 0.12，或者没子视图的图（UIImageView 的图 / 模板图的 tintColor /
//      layer.contents 的 CGImage）平均色饱和度 ≥ 0.12（画进 1×1 位图取平均色，按图缓存）。
//   a + b 都有 → 音乐（记在 wrap 上，不再判断）；没认出来每条消息最多试 6 次（图可能还没加载）。
//   只有 a 或者消息内容里有 music / 音乐 字样但没有 b → 一次性 `card glass dump kind=music-cand`，什么都不改。
// 诊断 `cell seen cls= type= apptype= wrap=`：开关 68 / 69 开着时每种 cell 类 + 类型记一次（最多 60 种），下一份诊断就能看到音乐 cell 的真名。
static void WCGCardSeenDiag(UIView *cell, id wrap, NSString *src) {
    static NSMutableSet *seen = nil;
    if (!seen) seen = [NSMutableSet set];
    if (seen.count >= 60) return;
    static char kSeenKey;   // wrap 上：这条消息记过了（免得每次排版都拼 key、解析内容）
    if (wrap && objc_getAssociatedObject(wrap, &kSeenKey)) return;
    if (wrap) objc_setAssociatedObject(wrap, &kSeenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    unsigned int mt = 0;
    if (wrap) { @try { mt = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) { mt = 0; } }
    NSInteger at = mt == 49 ? WCGAppMsgType(wrap) : -1;
    NSString *k = [NSString stringWithFormat:@"%@|%u|%ld", NSStringFromClass([cell class]), mt, (long)at];
    if ([seen containsObject:k]) return;
    [seen addObject:k];
    WCGDiagLog([NSString stringWithFormat:@"cell seen cls=%@ type=%u apptype=%ld wrap=%@", NSStringFromClass([cell class]), mt, (long)at, wrap ? (src ?: @"1") : @"0"]);
}
static CGFloat WCGColorSat(UIColor *c) {
    if (!c || CGColorGetAlpha(c.CGColor) < 0.5) return -1;
    CGFloat h = 0, sa = 0, b = 0, a = 0;
    if (![c getHue:&h saturation:&sa brightness:&b alpha:&a]) return 0;
    if (b < 0.08) return 0;   // 近黑当灰
    return sa;
}
static char kWCGImgSatKey;   // UIImage / CGImage 宿主上：NSNumber 平均色饱和度
static CGFloat WCGCGImageSat(CGImageRef cg) {
    if (!cg) return -1;
    unsigned char px[4] = {0, 0, 0, 0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, 1, 1, 8, 4, cs, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) return -1;
    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
    CGContextDrawImage(ctx, CGRectMake(0, 0, 1, 1), cg);
    CGContextRelease(ctx);
    if (px[3] < 128) return -1;
    CGFloat a = px[3] / 255.0;
    return WCGColorSat([UIColor colorWithRed:MIN(1, px[0] / 255.0 / a) green:MIN(1, px[1] / 255.0 / a) blue:MIN(1, px[2] / 255.0 / a) alpha:1]);
}
static CGFloat WCGViewImageSat(UIView *x) {
    if ([x isKindOfClass:[UIImageView class]]) {
        UIImage *img = ((UIImageView *)x).image;
        if (!img) return -1;
        if (img.renderingMode == UIImageRenderingModeAlwaysTemplate) return WCGColorSat(x.tintColor);
        NSNumber *n = objc_getAssociatedObject(img, &kWCGImgSatKey);
        if (!n) { n = @(WCGCGImageSat(img.CGImage)); objc_setAssociatedObject(img, &kWCGImgSatKey, n, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return n.doubleValue;
    }
    id c = x.layer.contents;
    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) {
        NSNumber *n = objc_getAssociatedObject(x.layer, &kWCGImgSatKey);
        NSArray *st = (NSArray *)n;   // @[contents 指针, sat]
        if ([st isKindOfClass:[NSArray class]] && st.count == 2 && [st[0] unsignedLongValue] == (unsigned long)(__bridge void *)c) return [st[1] doubleValue];
        CGFloat v = WCGCGImageSat((__bridge CGImageRef)c);
        objc_setAssociatedObject(x.layer, &kWCGImgSatKey, @[@((unsigned long)(__bridge void *)c), @(v)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return v;
    }
    return -1;
}
// 卡片区里非灰的整片底；返回那个视图（cell 坐标区在 outR），how = @"bg"（底色）| @"img"（图，没子视图）
static UIView *WCGCardColorFill(UIView *cell, CGRect card, CGRect *outR, NSString **how) {
    if (CGRectIsNull(card) || card.size.width < 60 || card.size.height < 30) return nil;
    CGRect lim = CGRectInset(card, -4, -4);
    CGFloat need = card.size.width * card.size.height * 0.85;
    UIView *best = nil; CGFloat bestA = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 300) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != cell && (x.tag >= 9400 && x.tag < 9600)) continue;
        if (x != cell && (x.hidden || x.alpha < 0.01) && !WCGPinIsInvisible(x)) continue;
        if (d < 6) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        if (x == cell || WCGPinIsInvisible(x)) continue;
        if ([x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UITextView class]] || WCGClassNameHas([x class], @"Text", 0) || WCGClassNameHas([x class], @"Label", 0)) continue;
        CGRect f = [x convertRect:x.bounds toView:cell];
        CGFloat ar = f.size.width * f.size.height;
        if (!CGRectContainsRect(lim, f) || ar < need) continue;
        NSString *h = nil;
        if (WCGColorSat(x.backgroundColor) >= 0.12) h = @"bg";
        else if (x.subviews.count == 0 && WCGViewImageSat(x) >= 0.12) h = @"img";
        if (!h || ar <= bestA) continue;
        best = x; bestA = ar;
        if (outR) *outR = f;
        if (how) *how = h;
    }
    return best;
}
static BOOL WCGCardMusicSourceRow(UIView *cell, CGRect card) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 300) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != cell && (x.hidden || x.alpha < 0.01)) continue;
        if ([x isKindOfClass:[UILabel class]]) {
            NSString *t = ((UILabel *)x).text;
            if (t.length && ([t containsString:@"音乐"] || [t rangeOfString:@"music" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
                CGRect f = [x convertRect:x.bounds toView:cell];
                if (CGRectGetMinY(f) >= CGRectGetMaxY(card) - 2) return YES;
            }
            continue;
        }
        if (d < 6) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    return NO;
}
static char kWCGCardTryKey;   // wrap（没有 wrap 就 cell）上：NSNumber 已试次数
static BOOL WCGCardLooksMusic(UIView *cell, id wrap, NSInteger at) {
    Class cls = [cell class];
    if (WCGClassNameHas(cls, @"AppFile", 0) || WCGClassNameHas(cls, @"Emoticon", 0) || WCGClassNameHas(cls, @"Voice", 0)) return NO;
    if (!wrap && !WCGClassNameHas(cls, @"App", 0)) return NO;
    id holder = wrap ?: cell;
    NSInteger tries = [objc_getAssociatedObject(holder, &kWCGCardTryKey) integerValue];
    if (tries >= 6) return NO;
    objc_setAssociatedObject(holder, &kWCGCardTryKey, @(tries + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGRect card = WCGMsgCellBubbleRectEx(cell, NULL);
    if (CGRectIsNull(card)) return NO;
    BOOL src = WCGCardMusicSourceRow(cell, card);
    CGRect fr = CGRectNull; NSString *how = nil;
    UIView *fill = src ? WCGCardColorFill(cell, card, &fr, &how) : nil;
    if (src && fill) {
        if (wrap) objc_setAssociatedObject(wrap, &kWCGCardKindKey, @[@(WCGCardMusic), @(at)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGDiagOnChange([NSString stringWithFormat:@"music looks cls=%@ fill=%@:%@", NSStringFromClass(cls), how, NSStringFromClass([fill class])], nil);
        return YES;
    }
    BOOL word = src;
    if (!word && wrap) {
        NSString *c = nil;
        @try { c = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) { c = nil; }
        word = [c isKindOfClass:[NSString class]] && ([c rangeOfString:@"music" options:NSCaseInsensitiveSearch].location != NSNotFound || [c containsString:@"音乐"]);
    }
    static BOOL dumped = NO;
    if (word && !dumped && tries >= 2) {   // 给图加载留两次
        dumped = YES;
        WCGDiagViewDump([NSString stringWithFormat:@"card glass dump kind=music-cand apptype=%ld src=%d fill=0 card=%@", (long)at, src, NSStringFromCGRect(card)], cell, cell);
    }
    return NO;
}

// ================= 放玻璃 / 换回 =================
static char kWCGCardMapKey;     // cell 上：NSMapTable 视图(weak) → @"pin" | @"bg" | UIColor/NSNull（直接清过的底色原值）
static char kWCGCardGlassKey;   // cell 上：我们的玻璃
static void WCGCardTingRestoreOfCell(UIView *cell);   // 0.1-2q（下面音乐卡片那节）
// ================= 0.1-2x 第 2 项：文章卡片字色 / 缩略图圆角（tag 76）=================
// 玻璃放好（r = 卡片区，cell 坐标）后：卡片区里的 UILabel —— 字号最大的（标题）→ labelColor，其它（摘要 / 来源「艾橙互动」）→ secondaryLabelColor；
//   卡片区里没子视图、有图、40–140pt、近方形、不是已藏的底图的 UIImageView（缩略图）→ cornerRadius 8 + masksToBounds。原值记在 cell 上，WCGCardRestore 换回。
static char kWCGArtStyleKey;   // cell 上：NSMapTable 视图 → @{tc | r, m}
static void WCGArtStyleRestore(UIView *cell) {
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGArtStyleKey);
    if (!m) return;
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        NSDictionary *d = [m objectForKey:x];
        if ([x isKindOfClass:[UILabel class]] && [d[@"tc"] isKindOfClass:[UIColor class]]) ((UILabel *)x).textColor = d[@"tc"];
        if (d[@"r"]) { x.layer.cornerRadius = [d[@"r"] doubleValue]; x.layer.masksToBounds = [d[@"m"] boolValue]; }
    }
    objc_setAssociatedObject(cell, &kWCGArtStyleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static NSString *WCGArtStyle(UIView *cell, CGRect r) {
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGArtStyleKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(cell, &kWCGArtStyleKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    NSMutableArray<UIImageView *> *thumbs = [NSMutableArray array];
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
    NSUInteger i = 0;
    CGRect lim = CGRectInset(r, -2, -2);
    while (i < q.count && i < 300) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag == kWCGTagArticleGlass || [x isKindOfClass:[UIVisualEffectView class]]) continue;
        if (x != cell && !x.hidden && x.alpha > 0.01) {
            CGRect f = [x convertRect:x.bounds toView:cell];
            if (CGRectContainsRect(lim, f)) {
                if ([x isKindOfClass:[UILabel class]] && ((UILabel *)x).text.length) [labels addObject:(UILabel *)x];
                else if ([x isKindOfClass:[UIImageView class]] && !x.subviews.count && ((UIImageView *)x).image) {
                    CGSize z = f.size;
                    if (z.width >= 40 && z.width <= 140 && z.height >= 40 && z.height <= 140 && fabs(z.width - z.height) <= z.width * 0.25) [thumbs addObject:(UIImageView *)x];
                }
            }
        }
        if (d < 7) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    UILabel *title = nil;
    for (UILabel *l in labels) if (!title || l.font.pointSize > title.font.pointSize) title = l;
    for (UILabel *l in labels) {
        if (![m objectForKey:l]) [m setObject:@{@"tc": l.textColor ?: [NSNull null]} forKey:l];
        UIColor *want = l == title ? [UIColor labelColor] : [UIColor secondaryLabelColor];
        if (![l.textColor isEqual:want]) l.textColor = want;
    }
    for (UIImageView *t in thumbs) {
        if (![m objectForKey:t]) [m setObject:@{@"r": @(t.layer.cornerRadius), @"m": @(t.layer.masksToBounds)} forKey:t];
        if (fabs(t.layer.cornerRadius - 8) > 0.01) t.layer.cornerRadius = 8;
        if (!t.layer.masksToBounds) t.layer.masksToBounds = YES;
    }
    return [NSString stringWithFormat:@"labels=%lu thumbs=%lu", (unsigned long)labels.count, (unsigned long)thumbs.count];
}
static void WCGCardRestore(UIView *cell) {
    WCGCardTingRestoreOfCell(cell);
    WCGArtStyleRestore(cell);   // 0.1-2x
    UIView *g = objc_getAssociatedObject(cell, &kWCGCardGlassKey);
    if (g) { [g removeFromSuperview]; objc_setAssociatedObject(cell, &kWCGCardGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGCardMapKey);
    if (!m) return;
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        id how = [m objectForKey:x];
        if ([how isEqual:@"pin"]) WCGPinInvisible(x, NO);
        else if ([how isEqual:@"bg"]) WCGPinClearBg(x, NO);
        else x.backgroundColor = [how isKindOfClass:[UIColor class]] ? how : nil;
    }
    objc_setAssociatedObject(cell, &kWCGCardMapKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGCardPinHide(NSMapTable *m, UIView *x) {
    if ([m objectForKey:x]) return;
    if (WCGPinIsInvisible(x)) return;   // 别人钉的不碰
    if (WCGPinInvisible(x, YES)) [m setObject:@"pin" forKey:x];
}
static void WCGCardClearBg(NSMapTable *m, UIView *x) {
    if ([m objectForKey:x] || WCGPinIsClearBg(x)) return;
    id orig = x.backgroundColor ?: [NSNull null];
    if (WCGPinClearBg(x, YES)) [m setObject:@"bg" forKey:x];
    else { [m setObject:orig forKey:x]; x.backgroundColor = [UIColor clearColor]; }   // 钉不了（KVO 过）：直接清，记原值
}
// ================= 0.1-2q：音乐卡片（TingSharedAudioView）去棕色底 =================
// 设备 dump（WCGlow-0.1-2-diag-726cef0e5aa7）：AppTingMessageCellView(type 49 / apptype 76) > UIView{{65,18},{275,88}} > TingSharedAudioView（同区）>
//   [UIImageView、UIView bg=998264/1.00（棕色底，dump 时还没排版 = 0 大小）、UIImageView a=0]；cell ivar _audioContentView = TingSharedAudioView。
//   0.1-2p 的 fill 兜底玻璃加上了但底色还在（用户：没变化）——TingSharedAudioView 自己排版时会再给子视图上色 / 排位。
// 现在：开关 69 开着时钩 -[TingSharedAudioView layoutSubviews]（objc_getClass 核对；自己有 → MSHookMessageEx，继承的 → 只给它 class_addMethod），
//   orig 之后：直接子视图里「纯 UIView（类正好是 UIView）、底色看得见、盖住 ≥ 80% bounds」→ 底色锁透明；
//   「UIImageView、盖住 ≥ 80%、不是封面（封面 = 左边小方图：宽高比 ≈ 1 且高 < bounds 高）」→ 钉隐身（alpha 0）；
//   自己的底色看得见 → 锁透明；没设 backgroundColor 但 layer.backgroundColor 不透明 → 清掉（原值记着）。原值都记在 TingSharedAudioView 上，开关关掉换回。
//   玻璃（tag 9493）放在 TingSharedAudioView 最底下（index 0），区 = 它的 bounds（卡片区），圆角 = 它 / 父视图的 layer.cornerRadius，没有 = 气泡圆角（≤ 高/2）；
//   这张卡片没有气泡底图（m_bgImageView = nil），没有尖角，不用去 5.5pt。
// 诊断：`music tint cleared n= views=`（变了记）；排版后一个都没清到 → 一次 `music tint dump`（子视图 3 层 + 自己的 sublayers）。
static char kWCGTingMapKey;    // TingSharedAudioView 上：NSMapTable 视图(weak) → @"pin" | @"bg" | UIColor/NSNull
static char kWCGTingLayerKey;  // TingSharedAudioView 上：UIColor（清掉的 layer.backgroundColor 原值）
static char kWCGCardTingKey;   // cell 上：WCGWeakBox（我们动过的 TingSharedAudioView）
static Class WCGTingClass(void) {
    static Class c = Nil;
    static BOOL looked = NO;
    if (!looked) { looked = YES; c = objc_getClass("TingSharedAudioView"); }
    return c;
}
// 0.1-2r：玻璃开着时卡片看得清——设备（WCGlow-0.1-2-diag-5ca6ff8c8866 + IMG_2916）：玻璃出来了但直角、歌名 / 歌手 / 播放键是白的（原来压在棕底上），
//   浅色玻璃上看不见。TingSharedAudioView ivar（dump 证实）：_imageView（封面）、_titleLabel / _subtitleLabel（MMUILabel）、_contentView（棕底）、
//   _chatBubbleView / _arrowView（UIImageView）。开着：歌名 labelColor、歌手 secondaryLabelColor；播放键（子视图里类名 TingSharePlayButton）tintColor = labelColor，
//   它是 UIButton 时 normal / selected 的图（有图才）换成模板图，里面别的 UIImageView 有图才换模板图；卡片 layer.cornerRadius = 气泡玻璃同半径
//   （WCGTingCardRadius = min(气泡圆角, 高/2)）+ masksToBounds；封面 cornerRadius = max(卡片半径 − 封面到卡片边最近距离, 4) + masksToBounds；
//   _chatBubbleView / _arrowView alpha 0。原值都记在 TingSharedAudioView 上（视图弱引用 → 原值，只记第一次），关掉 / 换 cell 全换回。
// 诊断：`music fit title= sub= play= r= coverR=`（变了记）。
static char kWCGTingFitKey;   // TingSharedAudioView 上：NSMapTable 视图(weak) → NSMutableDictionary 原值（tc / tint / cr / mtb / a / imgs / ivimg）
static CGFloat WCGTingCardRadius(UIView *ting) { return MAX(0, MIN(WCGBubbleCornerRadius(), ting.bounds.size.height / 2.0)); }
static id WCGTingIvarView(UIView *ting, const char *name) {
    Ivar iv = class_getInstanceVariable([ting class], name);
    const char *t = iv ? ivar_getTypeEncoding(iv) : NULL;
    if (!t || t[0] != '@') return nil;
    id v = nil;
    @try { v = object_getIvar(ting, iv); } @catch (__unused NSException *e) { v = nil; }
    return ([v isKindOfClass:[UIView class]] && [(UIView *)v isDescendantOfView:ting]) ? v : nil;
}
static NSMutableDictionary *WCGTingFitOrig(NSMapTable *m, UIView *x) {
    NSMutableDictionary *d = [m objectForKey:x];
    if (!d) { d = [NSMutableDictionary dictionary]; [m setObject:d forKey:x]; }
    return d;
}
static UIView *WCGTingPlayButton(UIView *ting) {
    NSMutableArray *q = [NSMutableArray arrayWithArray:ting.subviews];
    NSUInteger i = 0;
    while (i < q.count && i < 80) {
        UIView *x = q[i++];
        if (WCGClassNameHas([x class], @"PlayButton", 0)) return x;
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}
static void WCGTingFitRestore(UIView *ting) {
    NSMapTable *m = objc_getAssociatedObject(ting, &kWCGTingFitKey);
    if (!m) return;
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        NSDictionary *d = [m objectForKey:x];
        id v;
        if ((v = d[@"tc"]) && [x isKindOfClass:[UILabel class]]) ((UILabel *)x).textColor = [v isKindOfClass:[UIColor class]] ? v : nil;
        if ((v = d[@"tint"])) x.tintColor = [v isKindOfClass:[UIColor class]] ? v : nil;
        if ((v = d[@"cr"])) x.layer.cornerRadius = [v doubleValue];
        if ((v = d[@"mtb"])) x.layer.masksToBounds = [v boolValue];
        if ((v = d[@"a"])) x.alpha = [v doubleValue];
        if ((v = d[@"imgs"]) && [x isKindOfClass:[UIButton class]]) for (NSNumber *stN in (NSDictionary *)v) [(UIButton *)x setImage:((NSDictionary *)v)[stN] forState:(UIControlState)stN.unsignedIntegerValue];
        if ((v = d[@"ivimg"]) && [x isKindOfClass:[UIImageView class]] && [v isKindOfClass:[UIImage class]]) ((UIImageView *)x).image = v;
    }
    objc_setAssociatedObject(ting, &kWCGTingFitKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGTingFitApply(UIView *ting) {
    NSMapTable *m = objc_getAssociatedObject(ting, &kWCGTingFitKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(ting, &kWCGTingFitKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSString *tS = @"-", *sS = @"-", *pS = @"-";
    // 歌名 / 歌手
    UILabel *tl = WCGTingIvarView(ting, "_titleLabel"), *sub = WCGTingIvarView(ting, "_subtitleLabel");
    if ([tl isKindOfClass:[UILabel class]]) {
        NSMutableDictionary *d = WCGTingFitOrig(m, tl);
        if (!d[@"tc"]) d[@"tc"] = tl.textColor ?: [NSNull null];
        if (![tl.textColor isEqual:[UIColor labelColor]]) tl.textColor = [UIColor labelColor];
        tS = @"label";
    }
    if ([sub isKindOfClass:[UILabel class]]) {
        NSMutableDictionary *d = WCGTingFitOrig(m, sub);
        if (!d[@"tc"]) d[@"tc"] = sub.textColor ?: [NSNull null];
        if (![sub.textColor isEqual:[UIColor secondaryLabelColor]]) sub.textColor = [UIColor secondaryLabelColor];
        sS = @"secondaryLabel";
    }
    // 播放键
    UIView *pb = WCGTingPlayButton(ting);
    if (pb) {
        NSMutableDictionary *d = WCGTingFitOrig(m, pb);
        if (!d[@"tint"]) d[@"tint"] = pb.tintColor ?: [NSNull null];
        if (![pb.tintColor isEqual:[UIColor labelColor]]) pb.tintColor = [UIColor labelColor];
        NSUInteger nimg = 0;
        UIImageView *own = nil;
        if ([pb isKindOfClass:[UIButton class]]) {
            UIButton *b = (UIButton *)pb;
            own = b.imageView;
            NSMutableDictionary *imgs = d[@"imgs"];   // 状态 → 微信最近一次给的原图（播放 / 暂停换图时跟着更新）
            if (!imgs) { imgs = [NSMutableDictionary dictionary]; d[@"imgs"] = imgs; }
            for (NSNumber *stN in @[@(UIControlStateNormal), @(UIControlStateSelected)]) {
                UIControlState st = (UIControlState)stN.unsignedIntegerValue;
                UIImage *im = [b imageForState:st];
                if (!im) continue;
                if (st != UIControlStateNormal && im == [b imageForState:UIControlStateNormal]) continue;   // 没单独设的状态不碰
                if (im.renderingMode != UIImageRenderingModeAlwaysTemplate) {
                    imgs[stN] = im;
                    [b setImage:[im imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:st];
                }
                nimg++;
            }
        }
        NSMutableArray *q = [NSMutableArray arrayWithArray:pb.subviews];
        NSUInteger i = 0;
        while (i < q.count && i < 40) {
            UIView *x = q[i++];
            [q addObjectsFromArray:x.subviews];
            if (x == own || ![x isKindOfClass:[UIImageView class]]) continue;
            UIImageView *iv = (UIImageView *)x;
            if (!iv.image) continue;
            if (iv.image.renderingMode != UIImageRenderingModeAlwaysTemplate) {
                NSMutableDictionary *dd = WCGTingFitOrig(m, iv);
                dd[@"ivimg"] = iv.image;   // 微信最近一次给的原图
                iv.image = [iv.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            }
            nimg++;
        }
        pS = [NSString stringWithFormat:@"%@:%@:img%lu", NSStringFromClass([pb class]), [pb isKindOfClass:[UIButton class]] ? @"btn" : @"view", (unsigned long)nimg];
    }
    // 卡片圆角（和玻璃同半径）
    CGFloat r = WCGTingCardRadius(ting);
    {
        NSMutableDictionary *d = WCGTingFitOrig(m, ting);
        if (!d[@"cr"]) { d[@"cr"] = @(ting.layer.cornerRadius); d[@"mtb"] = @(ting.layer.masksToBounds); }
        if (fabs(ting.layer.cornerRadius - r) > 0.01) ting.layer.cornerRadius = r;
        if (!ting.layer.masksToBounds) ting.layer.masksToBounds = YES;
        if (@available(iOS 13.0, *)) { if (ting.layer.cornerCurve != kCACornerCurveContinuous) ting.layer.cornerCurve = kCACornerCurveContinuous; }
    }
    // 封面
    CGFloat coverR = -1;
    UIView *cover = WCGTingIvarView(ting, "_imageView");
    if (cover && !cover.hidden && cover.bounds.size.width >= 8) {
        CGRect cf = [cover convertRect:cover.bounds toView:ting];
        CGSize B = ting.bounds.size;
        CGFloat inset = MAX(0, MIN(MIN(CGRectGetMinX(cf), CGRectGetMinY(cf)), MIN(B.width - CGRectGetMaxX(cf), B.height - CGRectGetMaxY(cf))));
        coverR = MIN(MAX(r - inset, 4), MIN(cf.size.width, cf.size.height) / 2.0);
        NSMutableDictionary *d = WCGTingFitOrig(m, cover);
        if (!d[@"cr"]) { d[@"cr"] = @(cover.layer.cornerRadius); d[@"mtb"] = @(cover.layer.masksToBounds); }
        if (fabs(cover.layer.cornerRadius - coverR) > 0.01) cover.layer.cornerRadius = coverR;
        if (!cover.layer.masksToBounds) cover.layer.masksToBounds = YES;
    }
    // 气泡底图 / 尖角
    for (NSString *nm in @[@"_chatBubbleView", @"_arrowView"]) {
        UIView *x = WCGTingIvarView(ting, nm.UTF8String);
        if (!x || x == cover || WCGPinIsInvisible(x)) continue;
        NSMutableDictionary *d = WCGTingFitOrig(m, x);
        if (!d[@"a"]) d[@"a"] = @(x.alpha);
        if (x.alpha > 0) x.alpha = 0;
    }
    NSString *k = [NSString stringWithFormat:@"music fit title=%@ sub=%@ play=%@ r=%.1f coverR=%.1f", tS, sS, pS, r, coverR];
    WCGDiagOnChange(k, [k stringByAppendingFormat:@" card=%@ cover=%@", NSStringFromCGRect(ting.bounds), cover ? NSStringFromCGRect([cover convertRect:cover.bounds toView:ting]) : @"-"]);
}
static void WCGTingRestore(UIView *ting) {
    WCGTingFitRestore(ting);
    NSMapTable *m = objc_getAssociatedObject(ting, &kWCGTingMapKey);
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        id how = [m objectForKey:x];
        if ([how isEqual:@"pin"]) WCGPinInvisible(x, NO);
        else if ([how isEqual:@"bg"]) WCGPinClearBg(x, NO);
        else if ([how isKindOfClass:[NSDictionary class]]) x.alpha = [how[@"a"] doubleValue];
        else x.backgroundColor = [how isKindOfClass:[UIColor class]] ? how : nil;
    }
    UIColor *lc = objc_getAssociatedObject(ting, &kWCGTingLayerKey);
    if (lc && !ting.layer.backgroundColor) ting.layer.backgroundColor = lc.CGColor;
    objc_setAssociatedObject(ting, &kWCGTingMapKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(ting, &kWCGTingLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void WCGTingDumpOnce(UIView *ting) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    WCGDiagViewDump(@"music tint dump (nothing cleared after layout)", ting, ting);
    NSMutableString *ms = [NSMutableString stringWithFormat:@"music tint dump layers: self.bg=%@ layer.bg=%@", WCGColorHexString(ting.backgroundColor) ?: @"-",
                           ting.layer.backgroundColor ? (WCGColorHexString([UIColor colorWithCGColor:ting.layer.backgroundColor]) ?: @"?") : @"-"];
    int n = 0;
    for (CALayer *l in ting.layer.sublayers) {
        if (n++ >= 12) break;
        [ms appendFormat:@" [%@ %@%@%@%@]", NSStringFromClass([l class]), NSStringFromCGRect(l.frame), l.backgroundColor ? @" bg" : @"", l.contents ? @" contents" : @"", l.delegate ? @"" : @" nodelegate"];
    }
    WCGDiagLog(ms);
}
// 开 / 关；返回动过的个数（含以前动过的），views = 种类清单
static NSUInteger WCGTingTintApply(UIView *ting, BOOL on, NSString **views) {
    if (!on) { if (objc_getAssociatedObject(ting, &kWCGTingMapKey) || objc_getAssociatedObject(ting, &kWCGTingLayerKey) || objc_getAssociatedObject(ting, &kWCGTingFitKey)) WCGTingRestore(ting); return 0; }
    CGRect B = ting.bounds;
    if (B.size.width < 40 || B.size.height < 30) return 0;
    NSMapTable *m = objc_getAssociatedObject(ting, &kWCGTingMapKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(ting, &kWCGTingMapKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSMutableString *vs = [NSMutableString string];
    NSUInteger n = 0;
    if ([m objectForKey:ting] || (WCGColorVisible(ting.backgroundColor) && !WCGPinIsClearBg(ting))) { WCGCardClearBg(m, ting); n++; [vs appendString:@"self:bg"]; }
    else if (!ting.backgroundColor && ting.layer.backgroundColor && CGColorGetAlpha(ting.layer.backgroundColor) > 0.01) {
        if (!objc_getAssociatedObject(ting, &kWCGTingLayerKey)) objc_setAssociatedObject(ting, &kWCGTingLayerKey, [UIColor colorWithCGColor:ting.layer.backgroundColor], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ting.layer.backgroundColor = NULL;
    }
    if (objc_getAssociatedObject(ting, &kWCGTingLayerKey)) { n++; [vs appendFormat:@"%@self:layer", vs.length ? @"," : @""]; }
    CGFloat need = B.size.width * B.size.height * 0.8;
    for (UIView *x in ting.subviews) {
        if (x.tag >= 9400 && x.tag < 9600) continue;
        if ([m objectForKey:x]) { n++; [vs appendFormat:@"%@%@:had", vs.length ? @"," : @"", NSStringFromClass([x class])]; continue; }
        CGRect in = CGRectIntersection(x.frame, B);
        if (CGRectIsNull(in) || in.size.width * in.size.height < need) continue;
        if ([x class] == [UIView class]) {
            if (WCGColorVisible(x.backgroundColor) && !WCGPinIsClearBg(x)) { WCGCardClearBg(m, x); n++; [vs appendFormat:@"%@UIView:bg", vs.length ? @"," : @""]; }
        } else if ([x isKindOfClass:[UIImageView class]]) {
            CGSize z = x.frame.size;
            BOOL coverLike = z.height > 0 && fabs(z.width / z.height - 1.0) < 0.15 && z.height < B.size.height - 0.5;
            if (!coverLike && !x.hidden && x.alpha > 0.01 && !WCGPinIsInvisible(x)) {
                if (WCGPinInvisible(x, YES)) [m setObject:@"pin" forKey:x];
                else { [m setObject:@{@"a": @(x.alpha)} forKey:x]; x.alpha = 0; }   // 钉不了（KVO 过）：alpha 0，记原值
                n++; [vs appendFormat:@"%@%@:img", vs.length ? @"," : @"", NSStringFromClass([x class])];
            }
        }
    }
    if (views) *views = vs;
    @try { WCGTingFitApply(ting); } @catch (__unused NSException *e) {}   // 0.1-2r：字 / 播放键看得清、圆角
    return n;
}
// 玻璃放进 TingSharedAudioView 最底下，区 = bounds
static void WCGTingGlassPlace(UIView *cell, UIView *ting) {
    UIVisualEffectView *g = objc_getAssociatedObject(cell, &kWCGCardGlassKey);
    if (g && (g.superview != ting || g.tag != kWCGTagMusicGlass)) { [g removeFromSuperview]; g = nil; }
    if (!g) {
        UIVisualEffect *eff = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        g = [[UIVisualEffectView alloc] initWithEffect:eff];
        g.tag = kWCGTagMusicGlass;
        g.userInteractionEnabled = NO;
        g.clipsToBounds = YES;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        [ting insertSubview:g atIndex:0];
        objc_setAssociatedObject(cell, &kWCGCardGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (ting.subviews.firstObject != g) [ting insertSubview:g atIndex:0];
    WCGSetFrameIfNeeded(g, ting.bounds);
    CGFloat rad = WCGTingCardRadius(ting);   // 0.1-2r：和卡片同半径（卡片自己也切这个圆角）
    if (fabs(g.layer.cornerRadius - rad) > 0.01) g.layer.cornerRadius = rad;
}
static void WCGTingDiag(UIView *ting, NSUInteger n, NSString *views) {
    WCGDiagOnChange([NSString stringWithFormat:@"music tint cleared n=%lu views=%@", (unsigned long)n, views.length ? views : @"-"],
                    [NSString stringWithFormat:@"music tint cleared n=%lu views=%@ frame=%@", (unsigned long)n, views.length ? views : @"-", NSStringFromCGRect(ting.frame)]);
    if (!n && ting.window && ting.bounds.size.width >= 40) WCGTingDumpOnce(ting);
}
static IMP gWCGTingOrigLayout = NULL;
static void WCGTingHookLayout(UIView *self, SEL _cmd) {
    if (gWCGTingOrigLayout) ((void (*)(id, SEL))gWCGTingOrigLayout)(self, _cmd);
    @try {
        BOOL on = WCGMusicGlassEnabled();
        if (!on && !objc_getAssociatedObject(self, &kWCGTingMapKey) && !objc_getAssociatedObject(self, &kWCGTingLayerKey) && !objc_getAssociatedObject(self, &kWCGTingFitKey)) return;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        NSString *views = nil;
        NSUInteger n = WCGTingTintApply(self, on, &views);
        if (on) {
            for (UIView *x in self.subviews) if (x.tag == kWCGTagMusicGlass) {
                if (self.subviews.firstObject != x) [self insertSubview:x atIndex:0];
                WCGSetFrameIfNeeded(x, self.bounds);
                CGFloat rad = WCGTingCardRadius(self);
                if (fabs(x.layer.cornerRadius - rad) > 0.01) x.layer.cornerRadius = rad;
                break;
            }
        }
        [CATransaction commit];
        if (on && self.window) WCGTingDiag(self, n, views);
    } @catch (__unused NSException *e) {}
}
static void WCGTingHookInstall(void) {
    static BOOL done = NO;
    if (done || ![NSThread isMainThread]) return;
    done = YES;
    Class c = WCGTingClass();
    if (!c) return;
    Method m = class_getInstanceMethod(c, @selector(layoutSubviews));
    const char *e = m ? method_getTypeEncoding(m) : NULL;
    NSString *how = nil;
    if (e && e[0] == 'v' && method_getNumberOfArguments(m) == 2) gWCGTingOrigLayout = WCGHookOwnOrAdd(c, @selector(layoutSubviews), (IMP)WCGTingHookLayout, &how);
    WCGDiagLog([NSString stringWithFormat:@"music tint hook TingSharedAudioView layoutSubviews=%@", how ?: (e ? [NSString stringWithFormat:@"badenc(%s)", e] : @"missing")]);
}
// cell 里的 TingSharedAudioView：ivar _audioContentView（dump 证实）→ 视图树 4 层按类找
static UIView *WCGTingOfCell(UIView *cell) {
    Class tc = WCGTingClass();
    if (!tc) return nil;
    id v = WCGIvarNamed(cell, @[@"_audioContentView"], NULL);
    if ([v isKindOfClass:tc] && [(UIView *)v isDescendantOfView:cell]) return v;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 120) {
        NSArray *e = q[i++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != cell && [x isKindOfClass:tc]) return x;
        if (d < 4) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    return nil;
}
static NSString *WCGCardGlassPlaceTing(UIView *cell, CGRect *outR, NSUInteger *outFills) {
    UIView *ting = WCGTingOfCell(cell);
    if (!ting || ting.hidden || ting.bounds.size.width < 60 || ting.bounds.size.height < 30) return nil;
    WCGTingHookInstall();
    WCGWeakBox *box = objc_getAssociatedObject(cell, &kWCGCardTingKey);
    if (box.view && box.view != ting) WCGTingRestore(box.view);
    if (!box) { box = [WCGWeakBox new]; objc_setAssociatedObject(cell, &kWCGCardTingKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    box.view = ting;
    NSString *views = nil;
    NSUInteger n = WCGTingTintApply(ting, YES, &views);
    WCGTingGlassPlace(cell, ting);
    WCGTingDiag(ting, n, views);
    if (outFills) *outFills = n;
    if (outR) *outR = [ting convertRect:ting.bounds toView:cell];
    return [NSString stringWithFormat:@"ting:%@", NSStringFromClass([ting class])];
}
static void WCGCardTingRestoreOfCell(UIView *cell) {
    WCGWeakBox *box = objc_getAssociatedObject(cell, &kWCGCardTingKey);
    if (box.view) WCGTingRestore(box.view);
    box.view = nil;
}
// 找卡片、藏底、放玻璃。成功返回 via，r = 玻璃区（cell 坐标）；找不到返回 nil，什么都不动
static NSString *WCGCardGlassPlace(UIView *cell, NSInteger kind, BOOL isSender, NSInteger glassTag, CGRect *outR, NSUInteger *outFills) {
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGCardMapKey);
    UIView *g0 = objc_getAssociatedObject(cell, &kWCGCardGlassKey);
    UIView *low = nil;
    CGRect r = CGRectNull;
    NSString *via = nil;
    // 1. 内容视图 + 兄弟底图
    UIView *cv = nil;
    {
        CGFloat best = 0;
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 200) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x == g0) continue;
            if (x != cell && !x.hidden && WCGClassNameHas([x class], @"ContentView", 0)) {
                CGSize z = x.bounds.size;
                if (z.width >= 120 && z.height >= 40 && z.width * z.height > best) { best = z.width * z.height; cv = x; }
            }
            if (d < 4) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
    }
    NSMutableArray *bgs = [NSMutableArray array];
    if (cv.superview) {
        CGRect cr = cv.frame;
        for (UIView *sib in cv.superview.subviews) {
            if (sib == cv || sib == g0) continue;
            if (!WCGClassNameHas([sib class], @"ImageView", 0)) continue;
            BOOL ours = m && [m objectForKey:sib] != nil;
            if (!ours && (sib.hidden || sib.alpha < 0.01)) continue;
            CGRect in = CGRectIntersection(sib.frame, cr);
            if (CGRectIsNull(in) || in.size.width * in.size.height < cr.size.width * cr.size.height * 0.8) continue;
            [bgs addObject:sib];
        }
        if (bgs.count) {
            via = [NSString stringWithFormat:@"content:%@ bg=%lu", NSStringFromClass([cv class]), (unsigned long)bgs.count];
            // 玻璃区 = 内容视图 ∩ 底图并集：内容视图比卡片高（例如音乐卡片下面的来源行「QQ音乐」也在里面）时只垫卡片那块
            CGRect u = CGRectNull;
            for (UIView *b in bgs) u = CGRectUnion(u, b.frame);
            CGRect in = CGRectIntersection(cr, u);
            r = [cv.superview convertRect:(CGRectIsNull(in) ? cr : in) toView:cell];
        }
    }
    // 2. getBgImageView
    if (!bgs.count) {
        UIView *bg = nil;
        @try { if ([cell respondsToSelector:@selector(getBgImageView)]) bg = [(CommonMessageCellView *)cell getBgImageView]; } @catch (__unused NSException *e) { bg = nil; }
        BOOL ours = m && bg && [m objectForKey:bg] != nil;
        if ([bg isKindOfClass:[UIView class]] && bg.superview && bg.bounds.size.width >= 40 && bg.bounds.size.height >= 30 && (ours || (!bg.hidden && bg.alpha >= 0.01))) {
            [bgs addObject:bg];
            via = [NSString stringWithFormat:@"bgimg:%@", NSStringFromClass([bg class])];
            CGRect u = [bg convertRect:bg.bounds toView:cell];
            const CGFloat tail = 5.5;   // 同 Bubble.xm kWCGBubbleTail
            r = isSender ? CGRectMake(u.origin.x, u.origin.y, u.size.width - tail, u.size.height) : CGRectMake(u.origin.x + tail, u.origin.y, u.size.width - tail, u.size.height);
        }
    }
    if (!bgs.count || CGRectIsNull(r) || r.size.width < 40 || r.size.height < 24) return nil;
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(cell, &kWCGCardMapKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    UIView *host = ((UIView *)bgs[0]).superview;
    for (UIView *b in bgs) {
        if (b.superview == host && (!low || [host.subviews indexOfObject:b] < [host.subviews indexOfObject:low])) low = b;
        WCGCardPinHide(m, b);
        if (b.alpha > 0.001 && !WCGPinIsInvisible(b)) b.alpha = 0;   // 钉不了（KVO 过）兜底
    }
    if (!low) return nil;
    // 3. 卡片区里整块的底（音乐卡片的封面色底、卡片自己的灰底）：在卡片区里、面积 ≥ 85% 的视图——
    //    类名含 ImageView 且没有子视图 → 钉隐身；有看得见的底色 → 底色锁透明。文字类（UILabel / UITextView / 类名含 Text / Label）不碰。
    NSUInteger fills = 0;
    {
        CGRect lim = CGRectInset(r, -4, -4);
        CGFloat need = r.size.width * r.size.height * 0.85;
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[cell, @0]];
        NSUInteger i = 0;
        while (i < q.count && i < 300) {
            NSArray *e = q[i++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x == g0 || x.tag == glassTag) continue;
            if (d < 6) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
            if (x == cell || [bgs containsObject:x]) continue;
            BOOL ours = [m objectForKey:x] != nil;
            if (ours) { fills++; continue; }
            if (x.hidden || x.alpha < 0.01) continue;
            if ([x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UITextView class]] || WCGClassNameHas([x class], @"Text", 0) || WCGClassNameHas([x class], @"Label", 0)) continue;
            CGRect f = [x convertRect:x.bounds toView:cell];
            if (!CGRectContainsRect(lim, f) || f.size.width * f.size.height < need) continue;
            if (WCGClassNameHas([x class], @"ImageView", 0) && x.subviews.count == 0) { WCGCardPinHide(m, x); fills++; }
            else if (WCGColorVisible(x.backgroundColor)) { WCGCardClearBg(m, x); fills++; }
        }
    }
    if (outFills) *outFills = fills;
    // 玻璃：插在最底下那块底图下面
    UIVisualEffectView *g = (UIVisualEffectView *)g0;
    if (g && (g.superview != host || g.tag != glassTag)) { [g removeFromSuperview]; g = nil; }
    if (!g) {
        UIVisualEffect *eff = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        g = [[UIVisualEffectView alloc] initWithEffect:eff];
        g.tag = glassTag;
        g.userInteractionEnabled = NO;
        g.clipsToBounds = YES;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        [host insertSubview:g belowSubview:low];
        objc_setAssociatedObject(cell, &kWCGCardGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        NSUInteger gi = [host.subviews indexOfObject:g], li = [host.subviews indexOfObject:low];
        if (gi != NSNotFound && li != NSNotFound && gi > li) [host insertSubview:g belowSubview:low];
    }
    WCGSetFrameIfNeeded(g, [cell convertRect:r toView:host]);
    CGFloat rad = MIN(WCGBubbleCornerRadius(), r.size.height / 2.0);
    if (fabs(g.layer.cornerRadius - rad) > 0.01) g.layer.cornerRadius = rad;
    if (outR) *outR = r;
    return via;
}
// 0.1-2p：音乐卡片的兜底放法——上面两步都没找到底图时，用 WCGCardColorFill 找到的封面色整片底：底色锁透明 / 没子视图的图钉隐身，
//   玻璃 = 它的区（它就是 getBgImageView 时照文件卡片去掉尖角那侧 5.5pt），插在它下面。
static NSString *WCGCardGlassPlaceFill(UIView *cell, BOOL isSender, NSInteger glassTag, CGRect *outR) {
    CGRect card = WCGMsgCellBubbleRectEx(cell, NULL);
    CGRect fr = CGRectNull; NSString *how = nil;
    UIView *fill = WCGCardColorFill(cell, card, &fr, &how);
    if (!fill || !fill.superview) return nil;
    NSMapTable *m = objc_getAssociatedObject(cell, &kWCGCardMapKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(cell, &kWCGCardMapKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if ([how isEqualToString:@"bg"]) WCGCardClearBg(m, fill);
    else WCGCardPinHide(m, fill);
    UIView *bg = nil;
    @try { if ([cell respondsToSelector:@selector(getBgImageView)]) bg = [(CommonMessageCellView *)cell getBgImageView]; } @catch (__unused NSException *e) { bg = nil; }
    CGRect r = fr;
    if (fill == bg) { const CGFloat tail = 5.5; r = isSender ? CGRectMake(r.origin.x, r.origin.y, r.size.width - tail, r.size.height) : CGRectMake(r.origin.x + tail, r.origin.y, r.size.width - tail, r.size.height); }
    UIView *host = fill.superview;
    UIVisualEffectView *g = objc_getAssociatedObject(cell, &kWCGCardGlassKey);
    if (g && (g.superview != host || g.tag != glassTag)) { [g removeFromSuperview]; g = nil; }
    if (!g) {
        UIVisualEffect *eff = WCGLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        g = [[UIVisualEffectView alloc] initWithEffect:eff];
        g.tag = glassTag;
        g.userInteractionEnabled = NO;
        g.clipsToBounds = YES;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        [host insertSubview:g belowSubview:fill];
        objc_setAssociatedObject(cell, &kWCGCardGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        NSUInteger gi = [host.subviews indexOfObject:g], li = [host.subviews indexOfObject:fill];
        if (gi != NSNotFound && li != NSNotFound && gi > li) [host insertSubview:g belowSubview:fill];
    }
    WCGSetFrameIfNeeded(g, [cell convertRect:r toView:host]);
    CGFloat rad = MIN(WCGBubbleCornerRadius(), r.size.height / 2.0);
    if (fabs(g.layer.cornerRadius - rad) > 0.01) g.layer.cornerRadius = rad;
    if (outR) *outR = r;
    return [NSString stringWithFormat:@"fill:%@:%@", how, NSStringFromClass([fill class])];
}
void WCGCardGlassApply(UIView *cell) {
    BOOL fwdOn = WCGFwdGlassEnabled(), musOn = WCGMusicGlassEnabled(), artOn = WCGArticleGlassEnabled();
    BOOL had = objc_getAssociatedObject(cell, &kWCGCardMapKey) != nil || objc_getAssociatedObject(cell, &kWCGCardGlassKey) != nil;
    if (!fwdOn && !musOn && !artOn) { if (had) WCGCardRestore(cell); return; }
    // 文件卡片归气泡玻璃（tag 63）管
    if (WCGClassNameHas([cell class], @"AppFile", 0)) { if (had) WCGCardRestore(cell); return; }
    NSString *wsrc = nil;
    id wrap = WCGMsgCellWrapEx(cell, &wsrc);
    if (cell.window) WCGCardSeenDiag(cell, wrap, wsrc);   // 0.1-2p
    NSInteger at = -1;
    NSInteger kind = WCGCardKindOf(cell, wrap, &at);
    if (kind == WCGCardNone && musOn && cell.window) {   // 0.1-2p：按样子再认一次（type 49 或没 wrap 的 App cell）
        unsigned int mt = 0;
        if (wrap) { @try { mt = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) { mt = 0; } }
        if ((mt == 49 || !wrap) && WCGCardLooksMusic(cell, wrap, at)) kind = WCGCardMusic;
    }
    // 0.1-2w 第 6 项：文章卡片只在已知的消息 cell 基类上做（CommonMessageCellView 子类、有 getBgImageView），文字 / 图片 / 表情 / 文件 / 聊天记录 / 音乐 cell 不算；
    //   类名还没在设备上见过（以前的诊断里没有 apptype=5 的 cell seen）→ 第一次记一次视图树 `card glass dump kind=article`，玻璃走和聊天记录卡片
    //   同一条已证实的路（内容视图 + 兄弟底图 / getBgImageView，两样都没有 = 什么都不动）。
    // 0.1-2x 第 2 项：0.1-2w 的类名过滤去掉（设备诊断一条 article glass 都没有）。apptype 5 的 cell 不管什么类，第一次先记
    //   `article dump cls= chain= bg=` + 视图树（一次）；能放玻璃的条件 = 和聊天记录卡片（tag 68）同一条已证实的放法找得到底（内容视图 + 兄弟底图 / getBgImageView），找不到 = 不动。
    if (kind == WCGCardArticle && artOn && cell.window) {
        static BOOL artDumped = NO;
        if (!artDumped) {
            artDumped = YES;
            NSMutableString *chain = [NSMutableString string];
            int ci = 0;
            for (Class c = [cell class]; c && ci < 6; c = class_getSuperclass(c), ci++) [chain appendFormat:@"%@%@", ci ? @">" : @"", NSStringFromClass(c)];
            UIView *bg = nil;
            @try { if ([cell respondsToSelector:@selector(getBgImageView)]) bg = [(CommonMessageCellView *)cell getBgImageView]; } @catch (__unused NSException *e) { bg = nil; }
            WCGDiagViewDump([NSString stringWithFormat:@"article dump chain=%@ bg=%@%@", chain, bg ? NSStringFromClass([bg class]) : @"-", bg ? NSStringFromCGRect([bg convertRect:bg.bounds toView:cell]) : @""], cell, cell);
        }
    }
    BOOL on = (kind == WCGCardFwd && fwdOn) || (kind == WCGCardMusic && musOn) || (kind == WCGCardArticle && artOn);
    if (!on) { if (had) WCGCardRestore(cell); return; }
    if (!cell.window || cell.bounds.size.height < 20) return;
    static BOOL dumped[4];
    if (!dumped[kind] && kind != WCGCardArticle) { dumped[kind] = YES; WCGDiagViewDump([NSString stringWithFormat:@"card glass dump kind=%@ apptype=%ld", kind == WCGCardFwd ? @"fwd" : kind == WCGCardArticle ? @"article" : @"music", (long)at], cell, cell); }
    BOOL isSender = WCGMsgCellIsSender(cell);
    CGRect r = CGRectNull;
    NSUInteger fills = 0;
    NSString *via = nil;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (kind == WCGCardMusic) { @try { via = WCGCardGlassPlaceTing(cell, &r, &fills); } @catch (__unused NSException *e) { via = nil; } }   // 0.1-2q：TingSharedAudioView 卡片
    if (!via) { @try { via = WCGCardGlassPlace(cell, kind, isSender, kind == WCGCardMusic ? kWCGTagMusicGlass : kind == WCGCardArticle ? kWCGTagArticleGlass : kWCGTagFwdGlass, &r, &fills); } @catch (__unused NSException *e) { via = nil; } }
    if (!via && kind == WCGCardMusic) { @try { via = WCGCardGlassPlaceFill(cell, isSender, kWCGTagMusicGlass, &r); } @catch (__unused NSException *e) { via = nil; } }   // 0.1-2p
    [CATransaction commit];
    if (!via) WCGCardRestore(cell);   // fail-safe：找不到卡片就什么都不留
    NSString *artSt = nil;
    if (via && kind == WCGCardArticle) { @try { artSt = WCGArtStyle(cell, r); } @catch (__unused NSException *e) { artSt = nil; } }   // 0.1-2x
    NSString *cls = NSStringFromClass([cell class]);
    NSString *key = kind == WCGCardFwd ? [NSString stringWithFormat:@"fwd glass cls=%@ via=%@ apptype=%ld ok=%d", cls, via ?: @"-", (long)at, via != nil]
                  : kind == WCGCardArticle ? [NSString stringWithFormat:@"article glass cls=%@ via=%@ fills=%lu apptype=%ld ok=%d %@", cls, via ?: @"-", (unsigned long)fills, (long)at, via != nil, artSt ?: @""]
                                       : [NSString stringWithFormat:@"music glass cls=%@ bg=%@ fills=%lu apptype=%ld ok=%d", cls, via ?: @"-", (unsigned long)fills, (long)at, via != nil];
    WCGDiagOnChange(key, [key stringByAppendingFormat:@" self=%d frame=%@", isSender, NSStringFromCGRect(r)]);
}
