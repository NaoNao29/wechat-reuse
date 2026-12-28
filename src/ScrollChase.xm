// WCGlow · ScrollChase
// 0.1-4b 第 4 / 5 项：共用的「追到底 / 追到某一行」（回到最新消息 tag 74、快速定位引用 tag 44 + 回原位）。
//   根因：微信的消息是分页、懒加载的（只有用户拖动 / 滚到边才去拿下一页），行高是估算的，所以一次 setContentOffset / scrollToRow 常停在半路：
//   contentSize 还会长、行的位置还会变。做法：每 0.05 秒看一次——
//   - 还在动（offset 变了 / 减速中）：等；
//   - 底部模式（回到最新）：没到当前真底（contentSize.h − bounds.h + 下内边距）→ 再滚一轮（前 3 轮带动画）；到了且连着两次不动 →
//     「装作用户拖完」（WCGScrollNudge：表格 delegate 的公开 UIScrollViewDelegate 方法 scrollViewWillBeginDragging: / scrollViewDidScroll: /
//     scrollViewDidEndDragging:willDecelerate:NO / scrollViewDidEndDecelerating:，响应才调）→ 等 ≤0.4 秒看 contentSize / 行数长没长：长了 = 加载了一页，再滚到新底；没长 = 真到底，成功；
//   - 行模式（引用原消息 / 回原位锚点）：find() 给出目标行（nil = 还没加载）：没加载 → 滚到加载方向那头（更早 = 顶 / 更新 = 底）+ 装作拖完 + 等长；
//     加载了 → 滚到想要的位置（前 2 轮带动画）→ 停下后再算一次行的位置（行高变了 offset 会漂）、漂了再滚；目标格子在屏幕上、核对是它、连着两次不动 = 成功；
//   - 用户手指碰到表格（isTracking / isDragging）马上停；超过轮数 / 秒数停；同一个 slot 再开一次 = 旧的停（why=superseded）。
//   不调任何没证实过的私有方法，只调表格 delegate 响应的公开 UIScrollViewDelegate 方法。
#import "WCG.h"

@implementation WCGChaseSpec
@end

void WCGScrollNudge(UIScrollView *sv) {
    id<UIScrollViewDelegate> d = sv.delegate;
    if (!d) return;
    @try {
        if ([d respondsToSelector:@selector(scrollViewWillBeginDragging:)]) [d scrollViewWillBeginDragging:sv];
        if ([d respondsToSelector:@selector(scrollViewDidScroll:)]) [d scrollViewDidScroll:sv];
        if ([d respondsToSelector:@selector(scrollViewDidEndDragging:willDecelerate:)]) [d scrollViewDidEndDragging:sv willDecelerate:NO];
        if ([d respondsToSelector:@selector(scrollViewDidEndDecelerating:)]) [d scrollViewDidEndDecelerating:sv];
    } @catch (__unused NSException *e) {}
}
CGFloat WCGChaseBottomY(UITableView *tv) {
    UIEdgeInsets in = tv.adjustedContentInset;
    return MAX(-in.top, tv.contentSize.height - tv.bounds.size.height + in.bottom);
}
static CGFloat WCGChaseClampY(UITableView *tv, CGFloat y) {
    return MIN(MAX(y, -tv.adjustedContentInset.top), WCGChaseBottomY(tv));
}
static NSInteger WCGChaseRows(UITableView *tv) {
    NSInteger n = 0, s = tv.numberOfSections;
    for (NSInteger i = 0; i < s; i++) n += [tv numberOfRowsInSection:i];
    return n;
}

static NSMutableDictionary<NSString *, NSNumber *> *gWCGChaseGens = nil;
static NSMutableDictionary<NSString *, WCGChaseSpec *> *gWCGChaseLive = nil;

static void WCGChaseEnd(WCGChaseSpec *sp, BOOL ok, NSIndexPath *ip, NSString *why) {
    if (sp.finished) return;
    sp.finished = YES;
    if (gWCGChaseLive[sp.slot] == sp) [gWCGChaseLive removeObjectForKey:sp.slot];
    double ms = (CACurrentMediaTime() - sp.t0) * 1000.0;
    void (^done)(BOOL, NSIndexPath *, NSString *, double) = sp.done;
    sp.done = nil;
    if (done) done(ok, ip, why, ms);
}
static void WCGChaseTick(WCGChaseSpec *sp);
static void WCGChaseNext(WCGChaseSpec *sp) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { WCGChaseTick(sp); } @catch (NSException *e) { WCGChaseEnd(sp, NO, nil, [@"exc " stringByAppendingString:e.reason ?: @"-"]); }
    });
}
static void WCGChaseStartNudge(WCGChaseSpec *sp, UITableView *tv) {
    WCGScrollNudge(tv);
    sp.nudgeH = tv.contentSize.height;
    sp.nudgeRows = WCGChaseRows(tv);
    sp.nudgeAt = CACurrentMediaTime();
}
static void WCGChaseScroll(WCGChaseSpec *sp, UITableView *tv, CGFloat y, BOOL animated) {
    sp.rounds++;
    sp.stable = 0;
    sp.scrollAt = CACurrentMediaTime();
    [tv setContentOffset:CGPointMake(tv.contentOffset.x, y) animated:animated];
}
static void WCGChaseTick(WCGChaseSpec *sp) {
    if (sp.finished) return;
    if ([gWCGChaseGens[sp.slot] unsignedIntegerValue] != sp.gen) { WCGChaseEnd(sp, NO, nil, @"superseded"); return; }
    UITableView *tv = sp.tv;
    if (!tv || !tv.window) { WCGChaseEnd(sp, NO, nil, @"gone"); return; }
    if (tv.isTracking || tv.isDragging) { WCGChaseEnd(sp, NO, nil, @"user"); return; }
    CFTimeInterval now = CACurrentMediaTime();
    if (now - sp.t0 > sp.maxSec || sp.rounds >= sp.maxRounds) { WCGChaseEnd(sp, NO, nil, sp.rounds >= sp.maxRounds ? @"rounds" : @"time"); return; }
    CGFloat y = tv.contentOffset.y;
    BOOL moving = fabs(y - sp.lastY) > 0.5 || tv.isDecelerating;
    sp.lastY = y;
    if (moving && now - sp.scrollAt < 1.5) { sp.stable = 0; WCGChaseNext(sp); return; }
    if (sp.nudgeAt > 0) {   // 装作拖完了，等它加载
        if (tv.contentSize.height > sp.nudgeH + 1 || WCGChaseRows(tv) != sp.nudgeRows) {
            sp.loads++; sp.nudgeAt = 0; sp.stuck = 0; sp.cachedIP = nil;
            [tv layoutIfNeeded];
        } else if (now - sp.nudgeAt < sp.growWait) { WCGChaseNext(sp); return; }
        else {
            sp.nudgeAt = 0;
            if (sp.mode == 0) { WCGChaseEnd(sp, YES, nil, @"nogrow"); return; }
            if (++sp.stuck >= 3) { WCGChaseEnd(sp, NO, nil, @"noload"); return; }
        }
    }
    if (sp.mode == 0) {   // 底部
        CGFloat target = WCGChaseBottomY(tv);
        if (fabs(y - target) > 1.0) { WCGChaseScroll(sp, tv, target, sp.rounds < 3); WCGChaseNext(sp); return; }
        if (++sp.stable < 2) { WCGChaseNext(sp); return; }
        WCGChaseStartNudge(sp, tv);
        WCGChaseNext(sp);
        return;
    }
    // 行
    NSIndexPath *ip = sp.cachedIP;
    BOOL valid = ip && ip.section < tv.numberOfSections && ip.row < [tv numberOfRowsInSection:ip.section];
    if (!valid) { ip = sp.find ? sp.find() : nil; sp.cachedIP = ip; tv.contentOffset = CGPointMake(tv.contentOffset.x, y); }   // find 可能同步摸过（放回原值）
    if (!ip) {
        CGFloat edge = sp.dir < 0 ? -tv.adjustedContentInset.top : WCGChaseBottomY(tv);
        if (fabs(y - edge) > 1.0) { WCGChaseScroll(sp, tv, edge, NO); [tv layoutIfNeeded]; }
        else sp.rounds++;
        WCGChaseStartNudge(sp, tv);
        WCGChaseNext(sp);
        return;
    }
    CGRect rr = [tv rectForRowAtIndexPath:ip];
    CGFloat want = WCGChaseClampY(tv, sp.wantY ? sp.wantY(rr, tv) : CGRectGetMidY(rr) - tv.bounds.size.height / 2.0);
    if (fabs(y - want) > 2.0) { WCGChaseScroll(sp, tv, want, sp.rounds < 2); WCGChaseNext(sp); return; }
    UITableViewCell *cell = [tv cellForRowAtIndexPath:ip];
    if (!cell) { [tv layoutIfNeeded]; cell = [tv cellForRowAtIndexPath:ip]; }
    if (!cell) { sp.rounds++; sp.cachedIP = nil; WCGChaseNext(sp); return; }
    if (sp.isTarget && !sp.isTarget(ip)) { sp.rounds++; sp.cachedIP = nil; sp.misses++; WCGChaseNext(sp); return; }   // 行号对不上了（插了行 / 换了数据）：重新找
    if (++sp.stable < 2) { WCGChaseNext(sp); return; }   // 连着两次不动（行高定了）
    WCGChaseEnd(sp, YES, ip, @"visible");
}
void WCGChaseStart(WCGChaseSpec *sp) {
    if (!sp.slot.length || !sp.tv) return;
    if (!gWCGChaseGens) { gWCGChaseGens = [NSMutableDictionary dictionary]; gWCGChaseLive = [NSMutableDictionary dictionary]; }
    WCGChaseSpec *old = gWCGChaseLive[sp.slot];
    NSUInteger gen = [gWCGChaseGens[sp.slot] unsignedIntegerValue] + 1;
    gWCGChaseGens[sp.slot] = @(gen);
    if (old) WCGChaseEnd(old, NO, nil, @"superseded");
    sp.gen = gen;
    gWCGChaseLive[sp.slot] = sp;
    if (sp.t0 <= 0) sp.t0 = CACurrentMediaTime();
    if (sp.maxSec <= 0) sp.maxSec = 4;
    if (sp.maxRounds <= 0) sp.maxRounds = 25;
    if (sp.growWait <= 0) sp.growWait = 0.4;
    sp.lastY = sp.tv.contentOffset.y;
    sp.scrollAt = CACurrentMediaTime();
    WCGChaseNext(sp);
}
void WCGChaseCancel(NSString *slot) {
    if (!slot.length || !gWCGChaseGens) return;
    gWCGChaseGens[slot] = @([gWCGChaseGens[slot] unsignedIntegerValue] + 1);
    WCGChaseSpec *old = gWCGChaseLive[slot];
    if (old) WCGChaseEnd(old, NO, nil, @"cancel");
}
// 一次性：类上（含父类，到 UIKit 为止）名字含关键词的方法名（只读名字，不调用）
NSString *WCGChaseMethodNames(Class c, NSArray<NSString *> *kws, NSUInteger cap) {
    NSMutableArray *out = [NSMutableArray array];
    for (Class k = c; k && out.count < cap; k = class_getSuperclass(k)) {
        const char *cn = class_getName(k);
        if (strncmp(cn, "UI", 2) == 0 || strncmp(cn, "NS", 2) == 0 || strncmp(cn, "_UI", 3) == 0) break;
        unsigned int n = 0;
        Method *ml = class_copyMethodList(k, &n);
        for (unsigned int i = 0; i < n && out.count < cap; i++) {
            NSString *s = NSStringFromSelector(method_getName(ml[i]));
            for (NSString *kw in kws) if ([s rangeOfString:kw options:NSCaseInsensitiveSearch].location != NSNotFound) { if (![out containsObject:s]) [out addObject:s]; break; }
        }
        if (ml) free(ml);
    }
    [out sortUsingSelector:@selector(compare:)];
    return out.count ? [out componentsJoinedByString:@" "] : @"-";
}
