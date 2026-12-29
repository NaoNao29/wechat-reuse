// WCGlow · PhotoPicker
// 0.1-4l 第 2 项：本进程第一次打开微信照片选择（MMImagePickerController「最近项目」）时停在中间、看不到最新的（录屏：之后再开就在最下面 = 最新）。
//   第一次出现（viewDidAppear）后：找顶层页里最大的竖向 UICollectionView，layoutIfNeeded，不在最底就 setContentOffset 到最底（不带动画，公开 API）。
//   照片可能异步加载、内容变高：0 / 0.15 / 0.4 / 0.8 秒各看一次，用户碰过（tracking / dragging / decelerating）或位置被挪过就停。每个进程只做一次。
//   诊断：`photo picker first offset from= to= max= n=`（一次；顶层页没有照片格子不记、下次出现再试）

#import "WCG.h"

@interface MMImagePickerController : UINavigationController
@end

static UICollectionView *WCGPPGrid(UIViewController *nav) {
    UIViewController *top = [nav isKindOfClass:[UINavigationController class]] ? ((UINavigationController *)nav).topViewController : nav;
    UIView *root = top.isViewLoaded ? top.view : nil;
    if (!root.window) return nil;
    UICollectionView *best = nil; CGFloat bestA = 0;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger i = 0;
    while (i < q.count && i < 400) {
        UIView *x = q[i++];
        if ([x isKindOfClass:[UICollectionView class]] && !x.hidden && x.alpha > 0.01) {
            CGFloat a = x.bounds.size.width * x.bounds.size.height;
            if (a > bestA) { bestA = a; best = (UICollectionView *)x; }
            continue;
        }
        [q addObjectsFromArray:x.subviews];
    }
    if (bestA < root.bounds.size.width * root.bounds.size.height * 0.4) return nil;
    return best;
}
static CGFloat WCGPPMaxY(UIScrollView *sv) {
    UIEdgeInsets in = sv.adjustedContentInset;
    return MAX(-in.top, sv.contentSize.height + in.bottom - sv.bounds.size.height);
}
static BOOL gPPLogged = NO;
static BOOL gPPDone = NO;   // 进程里做过一次（顶层页没有照片格子 = 不算，下次再试）
static void WCGPPCheck(__weak UIViewController *wnav, int step, CGFloat lastSet, CGFloat firstFrom) {
    static const double kAt[] = {0, 0.15, 0.4, 0.8};
    UIViewController *nav = wnav;
    UICollectionView *cv = nav ? WCGPPGrid(nav) : nil;
    CGFloat from = firstFrom, setTo = lastSet;
    BOOL stop = !nav;
    if (cv && !stop) {
        if (cv.isTracking || cv.isDragging || cv.isDecelerating) stop = YES;
        else if (!isnan(lastSet) && fabs(cv.contentOffset.y - lastSet) > 2) stop = YES;   // 位置被别的挪过（微信 / 用户）
        else {
            [cv layoutIfNeeded];
            CGFloat y = cv.contentOffset.y, maxY = WCGPPMaxY(cv);
            if (isnan(from)) from = y;
            if (cv.contentSize.height > cv.bounds.size.height && y < maxY - 2) {
                [cv setContentOffset:CGPointMake(cv.contentOffset.x, maxY) animated:NO];
                setTo = maxY;
                if (!gPPLogged) { gPPLogged = YES; WCGDiagLog([NSString stringWithFormat:@"photo picker first offset from=%.0f to=%.0f max=%.0f n=%d", y, maxY, maxY, step]); }
            } else if (isnan(setTo)) setTo = y;
        }
    }
    if (stop || step + 1 >= (int)(sizeof(kAt) / sizeof(kAt[0]))) {
        if (!cv && isnan(from)) { gPPDone = NO; return; }   // 没找到格子（不是「最近项目」页）：不记、下次出现再试
        if (!gPPLogged) {
            gPPLogged = YES;
            WCGDiagLog([NSString stringWithFormat:@"photo picker first offset from=%.0f to=%.0f max=%.0f n=%d%@", isnan(from) ? -1 : from, isnan(setTo) ? -1 : setTo, cv ? WCGPPMaxY(cv) : -1, step, cv ? (stop ? @" stop" : @"") : @" nogrid"]);
        }
        return;
    }
    double dt = kAt[step + 1] - kAt[step];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(dt * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ WCGPPCheck(wnav, step + 1, setTo, from); });
}

%hook MMImagePickerController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (gPPDone) return;
    gPPDone = YES;
    @try { WCGPPCheck(self, 0, NAN, NAN); } @catch (__unused NSException *e) {}
}
%end
