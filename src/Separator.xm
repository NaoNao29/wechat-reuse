// WeChatReuse · Separator
// 移除分割线：只管分割线的三个钩子（%group ReuseSepHooks，开关开了才装）
// 0.0-8 B6：这三个钩子原来在 UIKitHooks.xm（之前在 Tweak.xm 末尾），每次表格 / 格子 / 导航栏设样式或布局都要先进钩子再看开关。
// 现在放进 %group，启动时开关（「移除分割线」WeChatReuseNoSeparator）是开的才装；启动时关着、之后在设置里打开，ReuseSetPref 写完马上装（只装一次）。
// 装上以后再关开关：钩子还在，函数体里照旧先看开关（关了就原样放行），所以开 / 关都马上生效，跟以前一样。
// 同一类的其他方法（UITableView layoutSubviews、UITableViewCell / HeaderFooterView / UITabBar 里顺带去分割线的那几行）还在 UIKitHooks.xm，照旧一直装着。

#import "Reuse.h"

%group ReuseSepHooks

%hook UITableView
- (void)setSeparatorStyle:(UITableViewCellSeparatorStyle)style {
    %orig(ReuseNoSeparatorEnabled() ? UITableViewCellSeparatorStyleNone : style);
}
%end

%hook UICollectionViewCell
- (void)layoutSubviews {
    %orig;
    if (ReuseNoSeparatorEnabled()) { @try { ReuseHideHairlinesIn(self, 3); } @catch (__unused NSException *e) {} }
}
%end

%hook UINavigationBar
- (void)layoutSubviews {
    %orig;
    if (!ReuseNoSeparatorEnabled()) return;
    @try {
        if (self.standardAppearance.shadowColor) {
            UINavigationBarAppearance *a = [self.standardAppearance copy]; a.shadowColor = [UIColor clearColor]; a.shadowImage = nil; self.standardAppearance = a;
        }
        if (self.scrollEdgeAppearance.shadowColor) {
            UINavigationBarAppearance *a = [self.scrollEdgeAppearance copy]; a.shadowColor = [UIColor clearColor]; a.shadowImage = nil; self.scrollEdgeAppearance = a;
        }
        ReuseHideHairlinesIn(self, 3);
    } @catch (__unused NSException *e) {}
}
%end

%end

// 开关开着才装；dispatch_once = 只装一次
void ReuseSepHooksInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ %init(ReuseSepHooks); });
}
