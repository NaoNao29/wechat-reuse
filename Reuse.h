// WeChatReuse 0.0-8 B1：各功能文件共用的声明（只有声明，没有定义）。
// 定义都在 Tweak.xm / src/*.xm 里各自唯一的一处；这里的 extern / 原型 / @interface 只为跨文件使用。
#pragma once

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import "WeChatHeaders.h"
#import "ReuseTags.h"
#import "ReuseKeys.h"

@class ReuseClownEditViewController, ReuseEdgeBackHelper, ReuseFeatureHelper, ReuseInputSwipeHandler, ReuseMirrorEdgePan, ReuseNoteNativeTarget, ReusePanelController, ReusePanelNavAnimator, ReusePanelPageController, ReusePanelRootController, ReusePlusHandler, ReuseSearchBarTarget, ReuseSearchCardHost, ReuseSearchCoverHolder, ReuseSearchGridPress, ReuseSearchOwnTarget, ReuseSearchPanelSettings, ReuseSearchReopen, ReuseSearchSheetPan, ReuseSearchSheetTicker, ReuseSearchSwipeBack, ReuseSettingCell, ReuseSettingsViewController, ReuseSmoothCursorManager, ReuseSortDragController, ReuseWeakBox, ReuseWeakProxyTick;

// ---------- 宏 ----------
#define REUSE_PREF_CACHED(T, expr) do { \
    static int64_t rpg_ = 0; static T rpv_; \
    int64_t rpc_ = __atomic_load_n(&gReusePrefGen, __ATOMIC_ACQUIRE); \
    if (__atomic_load_n(&rpg_, __ATOMIC_ACQUIRE) != rpc_) { rpv_ = (expr); __atomic_store_n(&rpg_, rpc_, __ATOMIC_RELEASE); } \
    return rpv_; \
} while (0)

// ---------- 插件自己的类（跨文件用到的） ----------
@interface ReuseSearchSheetTicker : NSObject
@property (nonatomic, strong) CADisplayLink *link;
+ (instancetype)shared;
- (void)start;
- (void)stop;
@end

// r15：CADisplayLink 会强引用 target，用一个弱引用的小对象转一下
@interface ReuseWeakProxyTick : NSObject
@property (nonatomic, weak) id owner;
+ (instancetype)tickFor:(id)owner;
- (void)tick;
@end

@interface ReuseSearchCardHost : UIViewController <UITextFieldDelegate>
@property (nonatomic, strong) UIViewController *inner;
@property (nonatomic, strong) UIImage *backdrop;
@property (nonatomic, strong) UIView *content, *bg, *rightGlass, *leftGlass, *titleGlass;
@property (nonatomic, strong) UIButton *backBtn, *closeBtn, *rightBtn, *leftBtn;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) CADisplayLink *link;     // r15：逐帧清底（原来 0.25 秒一次，白底会先闪一下）
@property (nonatomic, assign) CFTimeInterval appearAt;
@property (nonatomic, assign) NSUInteger frameN;
// 0.0-8 B2：refresh 节流（前 1.5 秒逐帧；之后约 8 次/秒；滚动 / 拖动、布局后 0.3 秒内逐帧）
@property (nonatomic, assign) CFTimeInterval lastRefreshAt, layoutAt, scrollersAt;
@property (nonatomic, strong) NSHashTable *scrollers;          // 卡片里的滚动视图（弱引用，0.5 秒重找一次）
@property (nonatomic, strong) NSMutableDictionary *everyLast;  // 「每 N 帧做一次」的上次帧号（按名字）
@property (nonatomic, assign) CGFloat topGap;          // r15：微信给子页顶部留的空（按全屏导航栏算的）
@property (nonatomic, copy) NSString *firstLeft;
@property (nonatomic, assign) BOOL firstLeftSet, navWasHidden, popWasEnabled, logged, plain;   // plain：套进来的聊天页，不改它的样式
// r17
@property (nonatomic, weak) UIView *fakeNav;            // 更深子页里微信自己画的导航栏（‹ 标题 ⋯），藏起来
@property (nonatomic, weak) UIButton *fakeRight;        // 它右边的按钮（⋯），代理成我们的玻璃圆按钮
@property (nonatomic, copy) NSString *fakeTitle;
@property (nonatomic, assign) BOOL deep, swiping, gapSet, navScanned;
@property (nonatomic, assign) CGFloat gapCand;
@property (nonatomic, assign) NSInteger gapCandN, jitterN;
@property (nonatomic, assign) NSUInteger navScanN;
@property (nonatomic, weak) UIImage *rightImgSrc;
// r20：成员消息列表：我们自己的整行玻璃胶囊（头像 + 「搜索 TA 说过的话」输入框），按关键字筛选消息
@property (nonatomic, strong) UIView *memberCap;
@property (nonatomic, strong) UIImageView *memberAvatar;
@property (nonatomic, strong) UITextField *memberField;
@property (nonatomic, weak) UITableView *memberTable;
@property (nonatomic, weak) id memberOwner;                 // 消息数组所在的对象（页面控制器 / 数据源）
@property (nonatomic, strong) NSArray *memberIvarPtrs;      // 要替换的数组实例变量（NSValue 指针；第一个是消息数组，其余是同长度的平行数组）
@property (nonatomic, strong) NSArray *memberFiltered;      // 我们写进去的筛选后数组（按顺序对应 memberIvarPtrs）
@property (nonatomic, copy) NSString *memberQuery, *memberPath, *memberDataDesc;
@property (nonatomic, strong) NSMutableDictionary *memberRowText;   // 兜底：每行的文字（看得见的行读出来缓存）
@property (nonatomic, strong) NSMutableSet *memberHiddenRows;
@property (nonatomic, assign) BOOL memberScanned, memberAvatarSet, memberBoxLogged, memberAvatarLogged;
@property (nonatomic, assign) NSUInteger memberFilterLogN;
// r21：头像读到非空为止（滚动 / 刷新时重读）；数据数组找不到时（当时 0 行）稍后重找；候选实例变量记一次日志
@property (nonatomic, weak) UIImage *memberAvatarSrc;
@property (nonatomic, assign) CFTimeInterval memberAvatarAt, memberAvatarCheckAt;
@property (nonatomic, assign) CGFloat memberAvatarOffY;
@property (nonatomic, assign) NSInteger memberScanRows;
@property (nonatomic, assign) NSUInteger memberRescanN;
@property (nonatomic, assign) BOOL memberCandLogged;
// r22：套进卡片的聊天页顶部清理；右滑/返回时垫「上一页」截图、卡片自带不透明底；成员消息数据读法日志
@property (nonatomic, assign) NSUInteger chatTopLogN, chatTopLastN;
@property (nonatomic, assign) CGFloat chatTopLastInset;
@property (nonatomic, strong) UIImage *prevSnap;          // 推进来那一刻窗口的样子（= 上一页）
@property (nonatomic, strong) UIView *cardBack;           // 卡片自带的不透明底（聊天截图 + 暗层，和下面一模一样，跟着卡片动）
@property (nonatomic, strong) UIImageView *prevView;      // 右滑 / 返回时垫在卡片下面的上一页
@property (nonatomic, assign) CGFloat noteCut;            // 笔记 Flutter 模式 B：页面上收量（顶部 98 点那条）
@property (nonatomic, assign) BOOL memberElLogged, sliding;
// r23：套进卡片的聊天页顶部那条模糊（MagicEmojiLayoutObserverView 的直接子视图）；右滑时上一页的玻璃底 + 只有内容的截图
@property (nonatomic, weak) UIView *chatEmo;                // 找到的 MagicEmojiLayoutObserverView
@property (nonatomic, assign) BOOL chatBandLast;            // 上次是否找到那条模糊（变了才记日志）
@property (nonatomic, copy) NSString *chatBandCls, *chatBandLogKey;   // r25：藏掉的那条的类名；上次记日志时的 band/parent
@property (nonatomic, assign) NSUInteger chatBandLogN, chatResLogN, chatResLastN;   // r25
@property (nonatomic, copy) NSString *subBgLogKey;          // r25：子页底和主面板一致（变了才记）
@property (nonatomic, assign) NSUInteger subBgLogN, subBgExtra;
@property (nonatomic, assign) BOOL rightEmptyLogged, noteDataLogged;   // r25
@property (nonatomic, weak) ReuseSearchCardHost *prevHost;  // 上一页是卡片页：右滑时把它真正的视图（真玻璃、真内容）临时放到下面
@property (nonatomic, assign) BOOL prevLive;                 // 这次右滑用的是上一页的真视图
@property (nonatomic, assign) CGRect prevLiveFrame;
@property (nonatomic, strong) UIImage *prevContent;          // 上一页是主面板：只有内容的截图（玻璃 effect 临时置空后拍，不含聊天截图、暗层、玻璃底）
@property (nonatomic, strong) NSArray *prevGlass;            // 主面板：大玻璃 + 内容里每块玻璃（同一个效果对象、窗口坐标、圆角、alpha、底色）
@property (nonatomic, copy) NSString *prevEffectCls;
@property (nonatomic, strong) UIView *prevBack;              // 右滑时垫在内容截图下面的真玻璃层（9472）
// r24：任何路径（通用卡片推入 / 更深推入 / 点搜索结果）进卡片的聊天页都当套进来的聊天页；聊天行底色、输入栏后面的灰底清掉
@property (nonatomic, assign) BOOL embedForce;               // 这一页是 BaseMsgContentViewController，按套进来的聊天页处理（不看「定位进面板」开关）
@property (nonatomic, copy) NSString *embedVia;              // deep / card / result
@property (nonatomic, weak) UIView *chatTool;                // 找到的 MMInputToolView
@property (nonatomic, assign) NSUInteger chatToolScanN, chatBgLogN, chatBgLastN, chatBgLastRG, chatRowGlassRemoved;
// r26
@property (nonatomic, strong) UIScrollView *noteNative;      // 笔记原生视图
@property (nonatomic, weak) UIView *noteFlutter;              // 藏起来的 FlutterView
@property (nonatomic, weak) UIViewController *noteVC;
@property (nonatomic, assign) BOOL noteNativeTried, noteNativeOff;
@property (nonatomic, assign) NSUInteger noteNativeTries;
@property (nonatomic, weak) id noteOpenTarget;
@property (nonatomic, copy) NSString *noteOpenSel;
@property (nonatomic, assign) CGFloat noteNativeW;
@property (nonatomic, strong) NSArray *noteModels;
@property (nonatomic, assign) BOOL chatGeomDumped;
@property (nonatomic, assign) BOOL prevMainLive, popNoCover;  // r26：主面板的真视图借过来了；pop 时不盖任何东西
@property (nonatomic, strong) NSArray *prevMainRecs;          // r26：借来的主面板各层（原父视图、位置、frame）
@property (nonatomic, strong) NSArray *prevParallax;          // r26：跟着视差动的上一页视图
@property (nonatomic, weak) UIView *subBottomEV;             // 子页底部那块空模糊
@property (nonatomic, assign) BOOL subBgDirty;
@property (nonatomic, assign) CGSize subBgLayoutSize;
@property (nonatomic, copy) NSString *subBgSig, *subUnifyKey;
@property (nonatomic, assign) NSUInteger subBgRuns, subBottomLogN, subUnifyLogN;            // 顶部 130 点内所有视图一次性 dump
@property (nonatomic, assign) NSUInteger chatGeomLogN;
@property (nonatomic, copy) NSString *chatGeomLastKey;
- (BOOL)isEmbedChat;
- (void)chatBgClear:(UITableView *)tbl;
- (void)chatCellClear:(UITableViewCell *)cl;
- (void)chatTopClear;
- (UIView *)chatEmoFind;                              // 0.0-8 B3：找 MagicEmojiLayoutObserverView（r23/r25），装 layoutSubviews 补丁
- (NSUInteger)chatTopGeom:(NSString **)listOut band:(NSUInteger *)bandN parent:(NSString **)parentCls residue:(NSUInteger *)resN resCls:(NSString **)resCls edge:(NSUInteger *)edgeN;   // r26 + 0.0-8 B3 合并
- (void)noteNativeTick:(UIViewController *)top;      // r26
- (BOOL)prevLiveBegin;                                  // r26：右滑时把真的上一页放到下面（卡片页：它的视图；主面板：它的各层）
- (void)prevLiveSetP:(CGFloat)p width:(CGFloat)W;       // r26：视差 −30% → 0
- (void)prevLiveCancel;                                 // r26
- (void)prevLiveCommitPop;                              // r26
- (BOOL)prevLiveActive;                                 // r26
- (void)prevMainPutBack;                                // r26
- (void)noteNativeRemove:(BOOL)showFlutter;           // r26
- (void)noteOpenItem:(NSDictionary *)model;            // r26
- (void)subBgMatch;   // r25
- (NSArray *)movingViews;
- (void)showPrev;
- (void)hidePrev;
- (UIView *)popCover:(BOOL *)skip;
- (void)slideBack;
- (void)memberRestore;
- (void)back;
- (void)closeAll;
- (void)tick;
- (void)refresh;
@end

@interface ReuseNoteNativeTarget : NSObject
+ (instancetype)shared;
- (void)textPress:(UILongPressGestureRecognizer *)g;
- (void)fileTap:(UITapGestureRecognizer *)g;
@end

@interface ReuseSearchBarTarget : NSObject
+ (instancetype)shared;
- (void)back;
- (void)close;
- (void)right;
@end

@interface ReuseSearchPanelSettings : NSObject
@property (nonatomic, strong) UIControl *catcher;
@property (nonatomic, strong) UIView *pop;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, strong) UISegmentedControl *seg;
+ (instancetype)shared;
- (void)show;
- (void)hide:(BOOL)animated;
- (void)onCatcher;
- (void)onSlider:(UISlider *)sl;
- (void)onSliderEnd:(UISlider *)sl;
- (void)onAuto;
- (void)onSeg:(UISegmentedControl *)sc;
@end

@interface ReuseFeatureHelper : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onPan:(UIPanGestureRecognizer *)g;
- (void)onReturnTap:(UIButton *)b;
- (void)onChatSearchTap:(UIBarButtonItem *)item;
- (void)onReferTap:(UITapGestureRecognizer *)g;
@end

// ---------- 跨文件共用的全局变量（定义各在一处） ----------
extern NSString * const kReusePluginVersion;
extern int64_t gReusePrefGen;
extern NSString *gReusePendingText;
extern CMessageWrap *gReuseClownWrap;
extern BOOL gReuseRestoreKeyboard;
extern char kReusePlusR21MarkKey;
extern char kReusePlusR21RefKey;
extern NSString * const kReuseSortDiagKey;
extern char kReuseSwipeInstalledKey;
extern __weak UIViewController *gReuseSearchVC;
extern BOOL gReuseSearchIntercept;
extern __weak UIViewController *gReuseSearchInfoVC;
extern __weak UIViewController *gReuseSearchChatVC;
extern BOOL gReuseSearchShown;
extern UIView *gReuseSearchCover;
extern UIImage *gReuseSearchCoverImg;
extern BOOL gReuseSearchNavWasHidden;
extern UIView *gReuseSearchOwnCap;
extern UITextField *gReuseSearchOwnField;
extern __weak UIViewController *gReuseSearchOwnVC;
extern BOOL gReuseSearchFocusHold;
extern BOOL gReuseSearchSheetAnimating;
extern BOOL gReuseSearchSheet;
extern __weak UIButton *gReuseSearchSheetCancel;
extern __weak UIViewController *gReuseSearchSheetVC;
extern __weak UIView *gReuseSearchSheetDim;
extern BOOL gReuseSearchSheetNative;
extern __weak UIView *gReuseSearchSheetBg;
extern UIView *gReuseSearchSheetGrab;
extern UIButton *gReuseSearchBack;
extern UIButton *gReuseSearchClose;
extern NSUInteger gReuseSearchRootCount;
extern __weak UIViewController *gReuseSearchSubVC;
extern __weak UIViewController *gReuseSearchLastSub;
extern UIView *gReuseSearchSubBg;
extern CGFloat gReuseSearchSubOY;
extern BOOL gReuseSearchSubOYSet;
extern char kReuseRowAppliedKey;
extern __weak UIViewController *gReuseSearchNavSub;
extern CFTimeInterval gReuseCardLayoutAt;
extern CFTimeInterval gReuseSearchResultTapAt;
extern BOOL gReuseSearchUserClosed;
extern NSString *gReuseSearchLastCategory;
extern char kReuseNoteTextKey;
extern char kReuseNoteItemKey;
extern UIButton *gReuseSearchRightProxy;
extern char kReuseSearchStashRightKey;
extern __weak UIViewController *gReuseSearchRightTop;
extern BOOL gReuseSearchFitBusy;
extern BOOL gReuseSearchPreClosed;
extern char kReuseEdgePrevSnapKey;
extern char kReuseEdgeTabSnapKey;
extern UIImage *gReuseTabSnapImg;
extern CFTimeInterval gReuseTabSnapAt;
extern char kReuseResTblKey;
extern char kReuseResDoneKey;

// ---------- 跨文件共用的函数 ----------
id ReusePrefCachedObject(NSString *key);
void ReuseSetPref(NSString *key, id value);
void ReusePrefsSetup(void);
BOOL ReuseNewMsgPillGlassEnabled(void);
BOOL ReuseEdgeBackNativeEnabled(void);
NSString *ReuseDiagFilePath(void);
void ReuseDiagSetup(void);
void ReuseDiagLog(NSString *line);
BOOL ReuseDiagVerbose(void);
void ReuseDiagClear(void);
NSString *ReuseDiagSnapshot(void);
NSString *ReuseDiagHeader(void);
CMessageWrap *ReuseWrapFromObjectDepth(id obj, int depth, NSMutableSet *seen);
CMessageWrap *ReuseWrapFromObject(id obj);
NSString *ReuseXMLFirstTag(NSString *xml, NSString *tag);
NSString *ReuseTextFromWrap(CMessageWrap *wrap);
NSString *ReuseTextFromCellView(id cellView);
void ReuseHideMenu(void);
UITextView *ReuseFindTextViewInView(UIView *view);
UITextView *ReuseFindInputTextView(UIViewController *vc);
void ReuseFillInputBox(NSString *text);
void ReuseClearInputBoxFromToolView(id toolView);
void ReuseHookLog(NSString *msg);
UIViewController *ReuseFindVC(UIViewController *vc, NSString *clsName);
UITableView *ReuseFindTableView(UIView *view);
NSString *ReuseCurrentLongPressedText(void);
CMessageWrap *ReuseCurrentLongPressedWrap(void);
id ReuseRichTextViewOfLongPressedMessage(void);
unsigned int ReuseWrapLocalID(CMessageWrap *wrap);
void ReuseHapticTick(void);
void ReuseShowClownEdit(CMessageWrap *wrap, NSString *currentText, id richView);
UIImage *ReuseReuseMenuIcon(id copyItem);
UIImage *ReuseClownMenuIcon(id copyItem);
BOOL ReuseAntiRecallWrapIsMine(id wrap);
void ReuseAntiRecallLayoutLabel(UIView *cellView);
void ReuseAntiRecallRefreshVisibleLabels(void);
NSSet *ReuseHiddenMenuTitles(void);
NSString *ReuseHiddenMenuSummary(void);
id ReuseSelfContact(void);
UIColor *ReuseAccentColor(void);
BOOL ReuseRoundBubbleEnabled(void);
CGFloat ReuseBubbleCornerRadius(void);
NSArray<NSString *> *ReuseBubbleColorNames(void);
NSArray<NSString *> *ReuseBubbleDarkColorNames(void);
NSString *ReuseBubbleColorKey(BOOL isSelf, BOOL dark);
NSString *ReuseBubbleColorName(BOOL isSelf, BOOL dark);
UIColor *ReuseBubbleCustomColor(BOOL isSelf, BOOL dark);
void ReuseBubbleApply(UIView *cell);
void ReuseBubbleRefreshVisible(void);
void ReuseStyleSlider(UISlider *slider, UIColor *color);
UIVisualEffectView *ReuseMakeGlassView(UIBlurEffectStyle fallback);
UIVisualEffect *ReuseSearchPanelGlassEffect(void);
NSUInteger ReuseSearchPanelGlassApply(UIView *v);
void ReusePushSettingsPage(UIViewController *fromVC);
UIView *ReusePlusRefGet(id owner, const void *key);
NSString *ReuseShortCls(id o);
UIView *ReusePlusFind(UIView *tool, NSString **via);
BOOL ReuseSwitchEnabled(void);
BOOL ReusePlusLongPressEnabled(void);
BOOL ReuseEdgeBackEnabled(void);
BOOL ReuseNoSeparatorEnabled(void);
BOOL ReuseQuoteRoundEnabled(void);
BOOL ReuseInputSwipeEnabled(void);
BOOL ReusePlusSwipeClearEnabled(void);
BOOL ReuseClownEnabled(void);
BOOL ReuseAntiRecallEnabled(void);
CGFloat ReuseAntiRecallLabelFontSize(void);
CGFloat ReuseAntiRecallLabelWeight(void);
NSArray<NSString *> *ReuseAntiRecallLabelColorNames(void);
NSString *ReuseAntiRecallLabelColorName(void);
UIColor *ReuseAntiRecallLabelColor(void);
CGFloat ReuseClownPopupOpacity(void);
CGFloat ReuseMenuBgLightAlpha(void);
CGFloat ReuseMenuBgDarkAlpha(void);
NSArray<NSString *> *ReuseMenuBgColorNames(void);
NSString *ReuseMenuBgColorName(void);
UIColor *ReuseMenuBgColor(void);
CGFloat ReuseMenuCornerRadius(void);
BOOL ReuseSmoothCursorEnabled(void);
CGFloat ReuseCursorPollInterval(void);
CGFloat ReuseCursorAnimDuration(void);
CGFloat ReuseCursorWidth(void);
CGFloat ReuseCursorBlinkInterval(void);
long long ReuseFoldTopCount(void);
CGFloat ReuseEmoticonCornerRadius(void);
CGFloat ReuseInputBoxCornerRadius(void);
void ReuseSmoothCursorSetup(UITextView *tv);
void ReuseSmoothCursorTeardownAll(void);
UITextView *ReuseFindChatInputTextView(void);
BOOL ReuseMsgSortEnabled(void);
BOOL ReuseHideScreenshotForwardEnabled(void);
BOOL ReuseHideGroupOrigNameEnabled(void);
BOOL ReuseRoundAvatarEnabled(void);
CGFloat ReuseAvatarCornerRadius(void);
BOOL ReuseQuoteLocateEnabled(void);
BOOL ReuseChatSearchButtonEnabled(void);
NSString *ReuseSwitchStatesString(void);
NSString *ReuseSwipeActionName(BOOL left);
NSString *ReuseSortChatNameOfWrap(CMessageWrap *w);
NSString *ReuseSortChatNameForVC(UIViewController *chatVC);
NSInteger ReuseSortCleanStaleShift(UIView *v);
UIImageView *ReuseStaticSnapshot(UIView *v, UIView *extra);
void ReuseSearchCoverRemove(void);
void ReuseSearchCoverForget(void);
void ReuseSearchCoverHoldStart(void);
BOOL ReuseSearchOwnActive(UIViewController *vc);
UITextField *ReuseFindTextField(UIView *v, int depth);
void ReuseSearchFixCursor(UIViewController *vc);
void ReuseSearchFocusHoldStart(UIViewController *vc);
BOOL ReuseSearchFocusHeld(UITextField *tf);
BOOL ReuseSearchPanelEnabled(void);
BOOL ReuseSearchPanelSwipeBackEnabled(void);
BOOL ReuseRectNear(CGRect a, CGRect b);
void ReuseSetFrameIfNeeded(UIView *v, CGRect f);
void ReuseSearchSheetStyle(UIViewController *vc);
BOOL ReuseSearchIsInfoPage(UIViewController *vc);
BOOL ReuseSearchLooksLikeChatSearch(UIViewController *vc);
CGRect ReuseSearchSheetPanelRect(UIView *c);
CGFloat ReuseSearchSheetRadius(void);
CGRect ReuseSearchMainCapsuleRect(UIView *c, CGFloat midY);
NSArray *ReuseSearchSheetLayers(UIViewController *vc);
void ReuseSearchSheetSetFx(UIViewController *vc, CGFloat s, CGFloat dx, CGFloat dy);
BOOL ReuseWhiteish(UIColor *c, CGFloat minComp, CGFloat minAlpha, BOOL inclusive);
BOOL ReuseColorNearWhite(CGColorRef cg);
BOOL ReuseViewNearWhiteBg(UIView *x);
BOOL ReuseSearchSectionHeaderClear(UIView *hf);
BOOL ReuseSearchViewInOurHost(UIView *v);
NSUInteger ReuseSearchHideScrollEdge(UIView *tv);
void ReuseSearchCardTablesClear(UIView *root);
void ReuseSearchSheetClear(UIViewController *vc);
BOOL ReuseSearchPushedSubOrCard(UIViewController *vc);
BOOL ReuseSearchIsMemMsgList(UIViewController *vc);
void ReuseSearchSheetField(UIViewController *vc);
UIColor *ReuseSearchTileColor(void);
UIColor *ReuseSearchTileBorder(void);
UIButton *ReuseSearchGlassButton(NSString *sym, NSInteger tag);
UINavigationController *ReuseSearchFindNav(UIViewController *vc);
UIViewController *ReuseSearchPushedSub(UIViewController *vc);
void ReuseSearchTreeDump(UIView *root, NSString *name);
void ReuseSearchSubNavStyle(UIViewController *top);
BOOL ReuseIsWhiteish(UIColor *c);
CGRect ReuseOrigFrame(UIView *v);
void ReuseSetFrameKeep(UIView *v, CGRect f);
NSUInteger ReuseRowOffsetRestore(UIView *root);
void ReuseSearchSheetRows(UIView *root);
NSString *ReuseSearchItemText(UIView *v);
void ReuseSearchSheetGrid(UIViewController *vc);
BOOL ReuseSearchAnyPanelUp(void);
UIImage *ReuseSearchBackdropImage(UIViewController *sheetVC);
UIView *ReuseSearchFadeBegin(UIWindow *w);
void ReuseSearchFadeEnd(UIView *ov);
NSString *ReuseSearchLabelIn(UIView *v, int depth);
NSString *ReuseSearchItemTitle(UIBarButtonItem *it);
void ReuseSearchItemFire(UIBarButtonItem *it);
BOOL ReuseSearchItemHasAction(UIBarButtonItem *it, UIButton *fr);
BOOL ReuseBarImageEmpty(UIImage *im);
void ReuseSearchChips(UIView *root);
void ReuseSearchLabelChipsGlass(UIView *root);
void ReuseSearchResultTapInstall(void);
BOOL ReuseColorVisible(UIColor *c);
BOOL ReuseIsWhiteishAny(UIColor *c);
NSString *ReuseColorKey(UIColor *c);
NSUInteger ReuseChatRowGlassRemove(UITableViewCell *cl);
BOOL ReuseChatBarKeep(UIView *x);
NSUInteger ReuseChatBarBgClear(UIView *x, CGFloat refW);
UIVisualEffectView *ReuseGlassFromRecord(NSDictionary *d, UIView *into);
NSString *ReuseEffectDesc(UIVisualEffect *e);
void ReuseSearchCardHostCapturePrev(ReuseSearchCardHost *host, UIWindow *w, UIView *srcBg, NSArray *contentViews);
BOOL ReuseIsEmoView(UIView *v);
void ReuseEmoLayoutInstall(Class cls);
void ReuseSearchClearWebIn(UIView *root);
void ReuseSearchClearWhite(UIView *root);
UIImage *ReuseSearchItemImage(UIBarButtonItem *it, UIButton *alt);
UIView *ReuseSearchGlassCapsule(void);
void ReuseSearchCardHostPop(ReuseSearchCardHost *h, BOOL all, void (^then)(void));
void ReuseSearchCardHostPopClean(ReuseSearchCardHost *h);
CGFloat ReuseSearchNoteFlutterClear(UIViewController *inr);
NSString *ReuseNoteKeysOf(id o);
NSString *ReuseNoteCap(NSString *s0);
void ReuseNoteDataDiag(UIViewController *vc);
BOOL ReuseNoteNativeEnabled(void);
id ReuseObjGet(id o, NSString *name);
NSArray *ReuseObjArr(id o, NSArray *names);
void ReuseNoteCollect(NSArray *list, NSMutableArray *out, int depth);
NSString *ReuseNoteSizeText(long long b);
NSDictionary *ReuseNoteItemModel(id el);
NSArray *ReuseNoteSelCands(id o, Class stop);
UIView *ReuseNoteFindFlutter(UIView *root);
BOOL ReuseSearchIsNoteList(UIViewController *inr);
void ReuseMainLiveReturnTry(UIView *holder, NSArray *sorted, UIView *sup, int tries);
BOOL ReuseSearchContentIsEmbedChat(UIView *content);
ReuseSearchCardHost *ReuseSearchEmbedChatHostFor(UIView *v);
BOOL ReuseChatInputGlassIsOn(UIView *tool);
BOOL ReuseChatInputLiveEmbed(UIView *tool);
void ReuseChatInputGlassStripIfStale(UIView *tool);
void ReuseChatInputGlassApplyEx(UIView *tool, NSString *forcedGate);
void ReuseChatInputGlassHook(UIView *tool);
BOOL ReuseSearchLocateEmbed(void);
BOOL ReuseSearchIsMediaViewer(UIViewController *vc);
BOOL ReuseSearchIsChatVC(UIViewController *vc);
void ReuseSearchReopenHide(void);
void ReuseSearchReopenShow(UIWindow *w, ReuseSearchCardHost *host);
BOOL ReuseSearchNavSubEdge(UINavigationController *nav);
void ReuseSearchSheetCloseAll(void);
void ReuseSearchCardLayout(UIView *v, UIView *bg, UIView *anchor, CGFloat wantOff, CGFloat *oy, BOOL *oySet);
BOOL ReuseSearchOwnBlocksNative(UITextField *tf);
void ReuseSearchOwnTeardown(BOOL restoreNative);
void ReuseSearchOwnFieldSetup(UIViewController *vc);
void ReuseSearchSheetBarLayout(UIViewController *vc);
void ReuseSearchSubRestyle(UIViewController *sub, UIImage *backdrop);
void ReuseSearchHideCancel(UIViewController *vc);
UITextField *ReuseSearchMainField(UIViewController *vc);
void ReuseSearchSheetFitRow(UIViewController *vc);
void ReuseSearchSheetKeep(int left);
void ReuseSearchSheetSlideOut(UIViewController *vc, void (^then)(void));
void ReuseSearchSheetPreClose(void (^go)(void));
void ReuseSearchPanelSettingsToggle(void);
void ReuseSearchPanelSettingsHide(BOOL animated);
void ReuseSearchPopTransitionWatch(UINavigationController *nav, NSString *via);
void ReuseSearchSwipeInstall(UIView *v);
void ReuseSearchSheetRestyle(UIViewController *vc, UIView *under, BOOL native);
void ReuseSearchSheetForget(void);
void ReuseSearchCloseToChatNav(UINavigationController *pn, NSString *why);
void ReuseSearchCloseToChat(NSString *why);
void ReuseSearchWatch(int left);
BOOL ReuseTapInfoRowWithText(UIViewController *page, NSArray *texts);
UIView *ReuseFindMsgCellViewIn(UIView *v, int depth);
CMessageWrap *ReuseWrapForCellView(UIView *cellView);
void ReuseApplyCellExtras(UIView *cellView);
void ReuseInstallChatSearchButton(UIViewController *vc);
void ReuseHideNavSubtitle(UIViewController *vc);
void ReuseShowToast(NSString *text);
BOOL ReuseQuoteReturnToAnchor(void);
void ReuseQuoteLocate(UIView *cellView);
BOOL ReuseEdgeTabShowing(UITabBar *tb);
void ReuseEdgeTabCache(UITabBar *tb, BOOL force);
UIImageView *ReuseEdgeTabCachedView(void);
CGFloat ReuseDisplayCornerRadius(void);
void ReuseHideHairlinesIn(UIView *root, int depth);
UITableView *ReuseCellTable(UIView *cl);
BOOL ReuseSearchResultTable(UITableView *tv);
void ReuseSearchResultTableKeep(UITableView *tv, NSString *via);
void ReuseSearchResultCellHook(UITableViewCell *cl, NSString *via);
void ReusePillCandLog(UIViewController *vc);
// 0.0-8 B6：按需装的钩子组（Pill.xm / Separator.xm 各自 %init 自己的组，只装一次）
void ReuseLazyHooksCheck(void);
void ReusePillHooksInstall(void);
void ReuseSepHooksInstall(void);
