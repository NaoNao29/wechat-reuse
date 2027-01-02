// WCGlow 0.0-8 B1：各功能文件共用的声明（只有声明，没有定义）。
// 定义都在 Tweak.xm / src/*.xm 里各自唯一的一处；这里的 extern / 原型 / @interface 只为跨文件使用。
#pragma once

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import "WeChatHeaders.h"
#import "WCGTags.h"
#import "WCGKeys.h"

@class WCGClownEditViewController, WCGEdgeBackHelper, WCGFeatureHelper, WCGInputSwipeHandler, WCGMirrorEdgePan, WCGNoteNativeTarget, WCGPanelController, WCGPanelNavAnimator, WCGPanelPageController, WCGPanelRootController, WCGPlusHandler, WCGSearchBarTarget, WCGSearchCardHost, WCGSearchCoverHolder, WCGSearchGridPress, WCGSearchOwnTarget, WCGSearchPanelSettings, WCGSearchReopen, WCGSearchSheetPan, WCGSearchSheetTicker, WCGSearchSwipeBack, WCGSettingCell, WCGSettingsViewController, WCGSmoothCursorManager, WCGSortDragController, WCGWeakBox, WCGWeakProxyTick;

// ---------- 宏 ----------
#define WCG_PREF_CACHED(T, expr) do { \
    static int64_t rpg_ = 0; static T rpv_; \
    int64_t rpc_ = __atomic_load_n(&gWCGPrefGen, __ATOMIC_ACQUIRE); \
    if (__atomic_load_n(&rpg_, __ATOMIC_ACQUIRE) != rpc_) { rpv_ = (expr); __atomic_store_n(&rpg_, rpc_, __ATOMIC_RELEASE); } \
    return rpv_; \
} while (0)

// ---------- 插件自己的类（跨文件用到的） ----------
// 0.0-9：弱引用盒子（InputBar.xm 实现；EmojiSearch.xm 记表情按钮也用）
@interface WCGWeakBox : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, copy) NSString *via;
@end
@interface WCGSearchSheetTicker : NSObject
@property (nonatomic, strong) CADisplayLink *link;
+ (instancetype)shared;
- (void)start;
- (void)stop;
@end

// r15：CADisplayLink 会强引用 target，用一个弱引用的小对象转一下
@interface WCGWeakProxyTick : NSObject
@property (nonatomic, weak) id owner;
+ (instancetype)tickFor:(id)owner;
- (void)tick;
@end

@interface WCGSearchCardHost : UIViewController <UITextFieldDelegate>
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
@property (nonatomic, weak) WCGSearchCardHost *prevHost;  // 上一页是卡片页：右滑时把它真正的视图（真玻璃、真内容）临时放到下面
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

@interface WCGNoteNativeTarget : NSObject
+ (instancetype)shared;
- (void)textPress:(UILongPressGestureRecognizer *)g;
- (void)fileTap:(UITapGestureRecognizer *)g;
@end

@interface WCGSearchBarTarget : NSObject
+ (instancetype)shared;
- (void)back;
- (void)close;
- (void)right;
@end

@interface WCGSearchPanelSettings : NSObject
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

@interface WCGFeatureHelper : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onPan:(UIPanGestureRecognizer *)g;
- (void)onReturnTap:(UIButton *)b;
- (void)onChatSearchTap:(UIBarButtonItem *)item;
- (void)onReferTap:(UITapGestureRecognizer *)g;
@end

// ---------- 跨文件共用的全局变量（定义各在一处） ----------
extern NSString * const kWCGPluginVersion;
extern int64_t gWCGPrefGen;
extern NSString *gWCGPendingText;
extern CMessageWrap *gWCGClownWrap;
extern BOOL gWCGRestoreKeyboard;
extern char kWCGPlusR21MarkKey;
extern char kWCGPlusR21RefKey;
extern char kWCGSwipeInstalledKey;
extern __weak UIViewController *gWCGSearchVC;
extern BOOL gWCGSearchIntercept;
extern __weak UIViewController *gWCGSearchInfoVC;
extern __weak UIViewController *gWCGSearchChatVC;
extern BOOL gWCGSearchShown;
extern UIView *gWCGSearchCover;
extern UIImage *gWCGSearchCoverImg;
extern BOOL gWCGSearchNavWasHidden;
extern UIView *gWCGSearchOwnCap;
extern UITextField *gWCGSearchOwnField;
extern __weak UIViewController *gWCGSearchOwnVC;
extern BOOL gWCGSearchFocusHold;
extern BOOL gWCGSearchSheetAnimating;
extern BOOL gWCGSearchSheet;
extern __weak UIButton *gWCGSearchSheetCancel;
extern __weak UIViewController *gWCGSearchSheetVC;
extern __weak UIView *gWCGSearchSheetDim;
extern BOOL gWCGSearchSheetNative;
extern __weak UIView *gWCGSearchSheetBg;
extern UIView *gWCGSearchSheetGrab;
extern UIButton *gWCGSearchBack;
extern UIButton *gWCGSearchClose;
extern NSUInteger gWCGSearchRootCount;
extern __weak UIViewController *gWCGSearchSubVC;
extern __weak UIViewController *gWCGSearchLastSub;
extern UIView *gWCGSearchSubBg;
extern CGFloat gWCGSearchSubOY;
extern BOOL gWCGSearchSubOYSet;
extern char kWCGRowAppliedKey;
extern __weak UIViewController *gWCGSearchNavSub;
extern CFTimeInterval gWCGCardLayoutAt;
extern CFTimeInterval gWCGSearchResultTapAt;
extern BOOL gWCGSearchUserClosed;
extern NSString *gWCGSearchLastCategory;
extern char kWCGNoteTextKey;
extern char kWCGNoteItemKey;
extern UIButton *gWCGSearchRightProxy;
extern char kWCGSearchStashRightKey;
extern __weak UIViewController *gWCGSearchRightTop;
extern BOOL gWCGSearchFitBusy;
extern BOOL gWCGSearchPreClosed;
extern char kWCGEdgePrevSnapKey;
extern char kWCGEdgeTabSnapKey;
extern UIImage *gWCGTabSnapImg;
extern CFTimeInterval gWCGTabSnapAt;
extern char kWCGResTblKey;
extern char kWCGResDoneKey;

// ---------- 跨文件共用的函数 ----------
id WCGPrefCachedObject(NSString *key);
void WCGSetPref(NSString *key, id value);
void WCGPrefsSetup(void);
BOOL WCGNewMsgPillGlassEnabled(void);
BOOL WCGEdgeBackNativeEnabled(void);
NSString *WCGDiagFilePath(void);
void WCGDiagSetup(void);
void WCGDiagLog(NSString *line);
BOOL WCGDiagVerbose(void);
void WCGDiagClear(void);
NSString *WCGDiagSnapshot(void);
NSString *WCGDiagHeader(void);
CMessageWrap *WCGWrapFromObjectDepth(id obj, int depth, NSMutableSet *seen);
CMessageWrap *WCGWrapFromObject(id obj);
NSString *WCGXMLFirstTag(NSString *xml, NSString *tag);
NSString *WCGTextFromWrap(CMessageWrap *wrap);
NSString *WCGTextFromCellView(id cellView);
void WCGHideMenu(void);
UITextView *WCGFindTextViewInView(UIView *view);
UITextView *WCGFindInputTextView(UIViewController *vc);
void WCGFillInputBox(NSString *text);
void WCGClearInputBoxFromToolView(id toolView);
void WCGHookLog(NSString *msg);
UIViewController *WCGFindVC(UIViewController *vc, NSString *clsName);
UITableView *WCGFindTableView(UIView *view);
NSString *WCGCurrentLongPressedText(void);
CMessageWrap *WCGCurrentLongPressedWrap(void);
id WCGRichTextViewOfLongPressedMessage(void);
unsigned int WCGWrapLocalID(CMessageWrap *wrap);
void WCGHapticTick(void);
void WCGShowClownEdit(CMessageWrap *wrap, NSString *currentText, id richView);
UIImage *WCGReuseMenuIcon(id copyItem);
UIImage *WCGClownMenuIcon(id copyItem);
BOOL WCGAntiRecallWrapIsMine(id wrap);
void WCGAntiRecallLayoutLabel(UIView *cellView);
void WCGAntiRecallRefreshVisibleLabels(void);
NSSet *WCGHiddenMenuTitles(void);
NSString *WCGHiddenMenuSummary(void);
id WCGSelfContact(void);
UIColor *WCGAccentColor(void);
BOOL WCGRoundBubbleEnabled(void);
BOOL WCGBubbleGlassEnabled(void);   // 0.1-2b：tag 63
CGFloat WCGBubbleCornerRadius(void);
NSArray<NSString *> *WCGBubbleColorNames(void);
NSArray<NSString *> *WCGBubbleDarkColorNames(void);
NSString *WCGBubbleColorKey(BOOL isSelf, BOOL dark);
NSString *WCGBubbleColorName(BOOL isSelf, BOOL dark);
UIColor *WCGBubbleCustomColor(BOOL isSelf, BOOL dark);
void WCGBubbleApply(UIView *cell);
void WCGBubbleRefreshVisible(void);
void WCGStyleSlider(UISlider *slider, UIColor *color);
UIVisualEffectView *WCGMakeGlassView(UIBlurEffectStyle fallback);
BOOL WCGGlassInteractiveAvailable(void);                    // 0.1-4g 第 7 项（Common.xm）：iOS 26 UIGlassEffect 有 setInteractive:
BOOL WCGGlassMakeInteractive(UIVisualEffectView *g);        // 换成 interactive 的玻璃效果 + 接触摸
BOOL WCGGlassAdopt(UIVisualEffectView *g, UIView *ctl);      // 控件挪进玻璃 contentView（坐标系对齐原父视图）
void WCGGlassAlign(UIVisualEffectView *g, UIView *origSup);
void WCGGlassRelease(UIView *ctl);
UIView *WCGGlassAdoptedSup(UIView *ctl);
void WCGGlassMarkAdopter(UIVisualEffectView *g);
void WCGGlassReassert(UIVisualEffectView *g, NSString *who);   // 0.1-4h：effect = nil 再给可交互效果
int WCGGlassReassertAll(UIWindow *w, NSString *who);            // 0.1-4h：窗口里所有要可交互的玻璃（w nil = 全部）
void WCGGlassResetSoon(NSString *who);                          // 0.1-4i：只重置 1 秒内刚按过的那块（下一拍 + 0.45 秒）；0.1-4j：右胶囊静态玻璃不重置
void WCGGlassNoteTap(UIVisualEffectView *g);                    // 0.1-4i 第 8 项：探针记最后按下的玻璃
void WCGSearchMorphNoteSource(UIView *b);   // 0.1-4i 第 6 项（SearchSheet.xm）：点 🔍 时记它在窗口里的位置（搜索面板从这里长出来）
BOOL WCGChatRightCapViews(UIView *anyInCap, UIView **cap, UIView **glass);   // 0.1-4l 第 1 项（ChatGlass.xm）：🔍 所在右胶囊和它的玻璃
// 0.1-4l 第 1 项（SearchEmbed.xm）：搜索在聊天页里开：群详情页做聊天页的隐藏子控制器（不推、不截图盖），搜索页照原样弹出，聊天页在下面一直活着
extern BOOL gWCGSearchEmbed;
void WCGSearchEmbedNoteSource(UIView *b);
BOOL WCGSearchEmbedTry(UIViewController *chat, UIViewController *info, UINavigationController *nav, void (^fallback)(NSString *why));
void WCGSearchEmbedPresenting(UIViewController *sv);
UIView *WCGSearchEmbedPresented(UIViewController *sv);
void WCGSearchEmbedOpenResult(BOOL ok, NSString *why);
void WCGSearchEmbedCapHide(BOOL hide);
CGRect WCGSearchEmbedCapRectIn(UIView *c);
void WCGSearchEmbedCloseBegin(void);
void WCGSearchEmbedDetach(NSString *why);
BOOL WCGSearchEmbedOwnsDismiss(UIViewController *vc);
BOOL WCGSearchEmbedCovered(void);
// 0.1-4m（SearchEmbed.xm）：可见性修正 / 0.3 s 核对（看不见回旧流程）、整个复位、聊天页离开、ChatGlass 浮层排序
NSString *WCGSearchEmbedVisFix(UIViewController *sv);
void WCGSearchEmbedVisArm(UIViewController *sv);
void WCGSearchEmbedReset(NSString *why);
void WCGSearchEmbedChatWillDisappear(UIViewController *chat);
UIView *WCGSearchEmbedFrontView(UIView *chatView);
void WCGGlassSetName(UIView *g, NSString *name);
NSString *WCGGlassName(UIView *g);
void WCGGlassBtnRegister(UIVisualEffectView *g, UIView *ctl, NSString *name);   // 0.1-4h 第 1 项：名字 + 一次性按下命中探针
void WCGChatGlassReadopt(UIViewController *chat, NSString *who);   // 0.1-4h 第 2 项（ChatGlass.xm）：导航 + 输入栏按钮重新挪进玻璃并重给可交互效果
// 0.1-2d：单个视图钉住（isa 动态子类；mask 分量换成我们的值 / 隐身 / hidden 变了回调）。KVO 过的对象钉不了返回 NO。mask 0 / NO / nil = 解钉
enum { kWCGPinX = 1, kWCGPinY = 2, kWCGPinW = 4, kWCGPinH = 8, kWCGPinCX = 16, kWCGPinCY = 32 };
BOOL WCGPinFrame(UIView *v, NSUInteger mask, CGRect r);
BOOL WCGPinInvisible(UIView *v, BOOL on);
BOOL WCGPinIsInvisible(UIView *v);
BOOL WCGPinWantsVisible(UIView *v);   // 0.1-2k
BOOL WCGPinClearBg(UIView *v, BOOL on);   // 0.1-2f：底色锁（+ 按钮背景图锁），不藏
BOOL WCGPinIsClearBg(UIView *v);          // 0.1-2f
BOOL WCGPinOnHidden(UIView *v, void (^cb)(UIView *v));
void WCGPressAnimAttach(UIView *trigger, NSArray<UIView *> *targets);   // 0.1-2c：玻璃按钮按下缩放 + 提亮（不吞触摸）
void WCGPressAnimSetScale(UIView *trigger, CGFloat scale);   // 0.1-4e：按下缩到多少（没设 = 0.9）
BOOL WCGPressAnimInstalled(UIView *trigger);
void WCGPressPulse(UIView *v, CGFloat scale);              // 0.1-4e：来源按一下（缩 → 弹簧回，只加动画）
UIVisualEffectView *WCGMakeGlassContainer(CGFloat spacing); // 0.1-4e：iOS 26 UIGlassContainerEffect 容器（没有 = nil）
void WCGPressAnimNoHighlight(UIView *t);                  // 0.1-4f：这个目标没有自己的玻璃时不加白层
// 0.1-4f：真玻璃融合（菜单玻璃放进来源所在的常驻容器）：解裁剪链 / 扩容器 / 淡掉盖住菜单的兄弟视图；关时全部换回
@interface WCGFusion : NSObject
@property (nonatomic, weak) UIVisualEffectView *ctr;
@property (nonatomic) CGRect frame0;
@property (nonatomic) BOOL grew, closed;
@property (nonatomic) NSUInteger clipFixed;
@property (nonatomic, strong) NSHashTable *clips;
@property (nonatomic, strong) NSMapTable *fades;
@end
WCGFusion *WCGFusionOpen(UIView *content, UIView *root, CGRect menuInRoot, NSString **why);
void WCGFusionClose(WCGFusion *f);
BOOL WCGFusionActive(UIView *ctr);
BOOL WCGFusionFaded(UIView *v);   // 融合时我们淡掉的（找微信视图时当看得见）
static const CGFloat kWCGBarGlassSpacing = 4;   // 0.1-4f：新消息胶囊容器的融合距离（0.1-4j 起导航栏 / 底栏用下面的 14）（平时各自分开，靠近 / 菜单才融）
static const CGFloat kWCGBarGlassSpacingWant = 14;   // 0.1-4j 第 4 项：导航栏（9518）/ 底栏（9478）常驻容器（= 菜单融合容器）的融合距离；平时间隙 ≤ 14 时降到 最小间隙 − 1（WCGGlassCtrTuneSpacing）
void WCGGlassCtrTuneSpacing(UIView *ctr, NSString *who);   // 0.1-4j 第 4 项（Common.xm）
int WCGGlassMorphHold(UIView *g, NSString *src, NSString *mode, CFTimeInterval after);   // 0.1-4j 第 3 项（Common.xm）：菜单 morph 前结束来源玻璃的按下（暂时不可交互，after 秒后换回）
void WCGGlassMakeStatic(UIVisualEffectView *g, UIView *ctl);   // 0.1-4j 第 2 项（Common.xm）：静态玻璃（不可交互，按钮放回原父视图）
void WCGPressAnimNoHighlightAll(UIView *t);                    // 0.1-4j 第 2 项：按下连玻璃也不加白层
void WCGButtonNoHighlight(UIButton *b);                        // 0.1-4j 第 2 项：UIButton 按下不压暗 / 不出高亮
UIView *WCGChatNavTitleGlass(UIView *pill);
BOOL WCGTitleSysMenuEnabled(void);            // 0.1-4i（TitleMenu.xm）：tag 87 标题系统菜单（依赖 79）
BOOL WCGTitleSysMenuActive(UIView *pill);     // 胶囊里有系统菜单按钮
BOOL WCGTitleSysMenuGlassOn(UIView *pill);    // 系统菜单按钮自己是系统玻璃（我们的标题玻璃藏掉）
void WCGTitleSysMenuSync(UIView *pill);       // ChatGlass 布局时调：按开关加 / 拿掉按钮
BOOL WCGPlusSysMenuEnabled(void);             // 0.1-4i（PlusMenu.xm）：tag 88 ⊕系统菜单（依赖 81）    // 0.1-4f：标题胶囊的玻璃（容器模式在导航容器里）
UIView *WCGInputGlassFor(UIView *v);            // 0.1-4f：输入栏按钮后面我们的玻璃（没有 = nil）
UIVisualEffect *WCGSearchPanelGlassEffect(void);
NSUInteger WCGSearchPanelGlassApply(UIView *v);
void WCGPushSettingsPage(UIViewController *fromVC);
UIView *WCGPlusRefGet(id owner, const void *key);
NSString *WCGShortCls(id o);
UIView *WCGPlusFind(UIView *tool, NSString **via);
BOOL WCGSwitchEnabled(void);
BOOL WCGPlusLongPressEnabled(void);
BOOL WCGEdgeBackEnabled(void);
BOOL WCGNoSeparatorEnabled(void);
BOOL WCGQuoteRoundEnabled(void);
BOOL WCGInputSwipeEnabled(void);
BOOL WCGPlusSwipeClearEnabled(void);
BOOL WCGClownEnabled(void);
BOOL WCGAntiRecallEnabled(void);
CGFloat WCGAntiRecallLabelFontSize(void);
CGFloat WCGAntiRecallLabelWeight(void);
NSArray<NSString *> *WCGAntiRecallLabelColorNames(void);
NSString *WCGAntiRecallLabelColorName(void);
UIColor *WCGAntiRecallLabelColor(void);
CGFloat WCGClownPopupOpacity(void);
CGFloat WCGMenuBgLightAlpha(void);
CGFloat WCGMenuBgDarkAlpha(void);
NSArray<NSString *> *WCGMenuBgColorNames(void);
NSString *WCGMenuBgColorName(void);
UIColor *WCGMenuBgColor(void);
CGFloat WCGMenuCornerRadius(void);
BOOL WCGSmoothCursorEnabled(void);
CGFloat WCGCursorPollInterval(void);
CGFloat WCGCursorAnimDuration(void);
CGFloat WCGCursorWidth(void);
CGFloat WCGCursorBlinkInterval(void);
long long WCGFoldTopCount(void);
CGFloat WCGEmoticonCornerRadius(void);
CGFloat WCGInputBoxCornerRadius(void);
void WCGSmoothCursorSetup(UITextView *tv);
void WCGSmoothCursorTeardownAll(void);
UITextView *WCGFindChatInputTextView(void);
BOOL WCGMsgSortEnabled(void);
BOOL WCGHideScreenshotForwardEnabled(void);
BOOL WCGHideGroupOrigNameEnabled(void);
BOOL WCGRoundAvatarEnabled(void);
CGFloat WCGAvatarCornerRadius(void);
BOOL WCGQuoteLocateEnabled(void);
BOOL WCGChatSearchButtonEnabled(void);
NSString *WCGSwitchStatesString(void);
NSString *WCGSwipeActionName(BOOL left);
NSString *WCGSortChatNameOfWrap(CMessageWrap *w);
NSString *WCGSortChatNameForVC(UIViewController *chatVC);
NSInteger WCGSortCleanStaleShift(UIView *v);
UIImageView *WCGStaticSnapshot(UIView *v, UIView *extra);
BOOL WCGEmojiQuietCoverIs(UIView *v);   // 0.1-2k
void WCGSearchCoverRemove(void);
void WCGSearchCoverForget(void);
void WCGSearchCoverHoldStart(void);
BOOL WCGSearchOwnActive(UIViewController *vc);
UITextField *WCGFindTextField(UIView *v, int depth);
void WCGSearchFixCursor(UIViewController *vc);
void WCGSearchFocusHoldStart(UIViewController *vc);
BOOL WCGSearchFocusHeld(UITextField *tf);
BOOL WCGSearchPanelEnabled(void);
BOOL WCGSearchPanelSwipeBackEnabled(void);
BOOL WCGRectNear(CGRect a, CGRect b);
void WCGSetFrameIfNeeded(UIView *v, CGRect f);
void WCGSearchSheetStyle(UIViewController *vc);
BOOL WCGSearchIsInfoPage(UIViewController *vc);
BOOL WCGSearchLooksLikeChatSearch(UIViewController *vc);
CGRect WCGSearchSheetPanelRect(UIView *c);
CGFloat WCGSearchSheetRadius(void);
CGRect WCGSearchMainCapsuleRect(UIView *c, CGFloat midY);
NSArray *WCGSearchSheetLayers(UIViewController *vc);
void WCGSearchSheetSetFx(UIViewController *vc, CGFloat s, CGFloat dx, CGFloat dy);
BOOL WCGWhiteish(UIColor *c, CGFloat minComp, CGFloat minAlpha, BOOL inclusive);
BOOL WCGColorNearWhite(CGColorRef cg);
BOOL WCGViewNearWhiteBg(UIView *x);
BOOL WCGSearchSectionHeaderClear(UIView *hf);
BOOL WCGSearchViewInOurHost(UIView *v);
NSUInteger WCGSearchHideScrollEdge(UIView *tv);
void WCGSearchCardTablesClear(UIView *root);
void WCGSearchSheetClear(UIViewController *vc);
BOOL WCGSearchPushedSubOrCard(UIViewController *vc);
BOOL WCGSearchIsMemMsgList(UIViewController *vc);
void WCGSearchSheetField(UIViewController *vc);
UIColor *WCGSearchTileColor(void);
UIColor *WCGSearchTileBorder(void);
UIButton *WCGSearchGlassButton(NSString *sym, NSInteger tag);
UINavigationController *WCGSearchFindNav(UIViewController *vc);
UIViewController *WCGSearchPushedSub(UIViewController *vc);
void WCGSearchTreeDump(UIView *root, NSString *name);
void WCGSearchSubNavStyle(UIViewController *top);
BOOL WCGIsWhiteish(UIColor *c);
CGRect WCGOrigFrame(UIView *v);
void WCGSetFrameKeep(UIView *v, CGRect f);
NSUInteger WCGRowOffsetRestore(UIView *root);
void WCGSearchSheetRows(UIView *root);
NSString *WCGSearchItemText(UIView *v);
void WCGSearchSheetGrid(UIViewController *vc);
BOOL WCGSearchAnyPanelUp(void);
UIImage *WCGSearchBackdropImage(UIViewController *sheetVC);
UIView *WCGSearchFadeBegin(UIWindow *w);
void WCGSearchFadeEnd(UIView *ov);
NSString *WCGSearchLabelIn(UIView *v, int depth);
NSString *WCGSearchItemTitle(UIBarButtonItem *it);
void WCGSearchItemFire(UIBarButtonItem *it);
BOOL WCGSearchItemHasAction(UIBarButtonItem *it, UIButton *fr);
NSString *WCGChatFireMore(UIViewController *vc);   // 0.1-3a ChatGlass.xm：点聊天页微信自己的「…」，返回 via，没找到 = nil
BOOL WCGBarImageEmpty(UIImage *im);
void WCGSearchChips(UIView *root);
void WCGSearchLabelChipsGlass(UIView *root);
void WCGSearchResultTapInstall(void);
BOOL WCGColorVisible(UIColor *c);
BOOL WCGIsWhiteishAny(UIColor *c);
NSString *WCGColorKey(UIColor *c);
NSUInteger WCGChatRowGlassRemove(UITableViewCell *cl);
BOOL WCGChatBarKeep(UIView *x);
NSUInteger WCGChatBarBgClear(UIView *x, CGFloat refW);
UIVisualEffectView *WCGGlassFromRecord(NSDictionary *d, UIView *into);
NSString *WCGEffectDesc(UIVisualEffect *e);
void WCGSearchCardHostCapturePrev(WCGSearchCardHost *host, UIWindow *w, UIView *srcBg, NSArray *contentViews);
BOOL WCGIsEmoView(UIView *v);
void WCGEmoLayoutInstall(Class cls);
void WCGSearchClearWebIn(UIView *root);
void WCGSearchClearWhite(UIView *root);
UIImage *WCGSearchItemImage(UIBarButtonItem *it, UIButton *alt);
UIView *WCGSearchGlassCapsule(void);
void WCGSearchCardHostPop(WCGSearchCardHost *h, BOOL all, void (^then)(void));
void WCGSearchCardHostPopClean(WCGSearchCardHost *h);
CGFloat WCGSearchNoteFlutterClear(UIViewController *inr);
NSString *WCGNoteKeysOf(id o);
NSString *WCGNoteCap(NSString *s0);
void WCGNoteDataDiag(UIViewController *vc);
BOOL WCGNoteNativeEnabled(void);
id WCGObjGet(id o, NSString *name);
NSArray *WCGObjArr(id o, NSArray *names);
void WCGNoteCollect(NSArray *list, NSMutableArray *out, int depth);
NSString *WCGNoteSizeText(long long b);
NSDictionary *WCGNoteItemModel(id el);
NSArray *WCGNoteSelCands(id o, Class stop);
UIView *WCGNoteFindFlutter(UIView *root);
BOOL WCGSearchIsNoteList(UIViewController *inr);
void WCGMainLiveReturnTry(UIView *holder, NSArray *sorted, UIView *sup, int tries);
BOOL WCGSearchContentIsEmbedChat(UIView *content);
WCGSearchCardHost *WCGSearchEmbedChatHostFor(UIView *v);
BOOL WCGChatInputGlassIsOn(UIView *tool);
BOOL WCGChatInputLiveEmbed(UIView *tool);
void WCGChatInputGlassStripIfStale(UIView *tool);
void WCGChatInputGlassApplyEx(UIView *tool, NSString *forcedGate);
void WCGInputBarGrowHeightChanged(UIView *grow, CGFloat oldH, CGFloat newH);   // 0.1-4o 第 2 项（SearchChatEmbed.xm）：输入框高度变了 → 底栏玻璃重排
void WCGInputBarTextSet(UIView *tv);                                            // 0.1-4o 第 2 项：输入框文字被程序改（发送清空 / 粘贴）→ 重排
BOOL WCGMsgMenuActive(void);   // 0.1-4m-c 第 1c 项（Menu.xm）：消息菜单开着 / 刚长按
void WCGEdgeGuardStop(void);   // 0.1-4m-c 第 1c 项（JumpLatest.xm）：聊天页离开 → 胶囊每帧守卫停
void WCGChatInputGlassHook(UIView *tool);
BOOL WCGSearchLocateEmbed(void);
BOOL WCGSearchIsMediaViewer(UIViewController *vc);
BOOL WCGSearchIsChatVC(UIViewController *vc);
void WCGSearchReopenHide(void);
void WCGSearchReopenShow(UIWindow *w, WCGSearchCardHost *host);
BOOL WCGSearchNavSubEdge(UINavigationController *nav);
void WCGSearchSheetCloseAll(void);
void WCGSearchCardLayout(UIView *v, UIView *bg, UIView *anchor, CGFloat wantOff, CGFloat *oy, BOOL *oySet);
BOOL WCGSearchOwnBlocksNative(UITextField *tf);
void WCGSearchOwnTeardown(BOOL restoreNative);
void WCGSearchOwnFieldSetup(UIViewController *vc);
void WCGSearchSheetBarLayout(UIViewController *vc);
void WCGSearchSubRestyle(UIViewController *sub, UIImage *backdrop);
void WCGSearchHideCancel(UIViewController *vc);
UITextField *WCGSearchMainField(UIViewController *vc);
void WCGSearchSheetFitRow(UIViewController *vc);
void WCGSearchSheetKeep(int left);
void WCGSearchSheetSlideOut(UIViewController *vc, void (^then)(void));
void WCGSearchSheetPreClose(void (^go)(void));
void WCGSearchPanelSettingsToggle(void);
void WCGSearchPanelSettingsHide(BOOL animated);
void WCGSearchPopTransitionWatch(UINavigationController *nav, NSString *via);
void WCGSearchSwipeInstall(UIView *v);
void WCGSearchSheetRestyle(UIViewController *vc, UIView *under, BOOL native);
extern BOOL gWCGSearchSheetZoom;                                   // 0.1-4j 第 1 项（SearchSheet.xm）：这次面板是系统 sheet + zoom 过渡
BOOL WCGSearchNativeZoomPrepare(UIViewController *vc);             // 0.1-4j 第 1 项：弹出前把搜索页设成 pageSheet + 自定义高度 + 从 🔍 zoom（不行返回 NO = 原来的面板）
void WCGSearchSheetRestyleZoom(UIViewController *vc);              // 0.1-4j 第 1 项：系统 sheet 弹完后只改内容（不加我们的玻璃 / 暗层 / 拖动条 / 下拉手势 / 开关动画）
void WCGSearchSheetZoomWillDismiss(UIViewController *vc);          // 0.1-4j 第 1 项：系统缩回 🔍 之前（收键盘）
void WCGSearchZoomPrelayout(UIViewController *vc);                 // 0.1-4k 第 2 项：zoom 弹出前把搜索页排好（loadView + layoutIfNeeded + 清底）
void WCGSearchSheetRestyleZoomEx(UIViewController *vc, BOOL final); // 0.1-4k 第 2 项：NO = 过渡第一帧改内容，YES = 弹完（聚焦 / 日志；第一帧没做到就全做）
void WCGSearchZoomSrcRemove(void);                                  // 0.1-4k 第 1 项：关的过渡完拿掉 🔍 替身
void WCGSearchSheetForget(void);
void WCGSearchCloseToChatNav(UINavigationController *pn, NSString *why);
void WCGSearchCloseToChat(NSString *why);
void WCGSearchWatch(int left);
BOOL WCGTapInfoRowWithText(UIViewController *page, NSArray *texts);
UIView *WCGFindMsgCellViewIn(UIView *v, int depth);
CMessageWrap *WCGWrapForCellView(UIView *cellView);
void WCGApplyCellExtras(UIView *cellView);
void WCGInstallChatSearchButton(UIViewController *vc);
void WCGHideNavSubtitle(UIViewController *vc);
void WCGShowToast(NSString *text);
BOOL WCGQuoteReturnToAnchor(void);
void WCGQuoteLocate(UIView *cellView);
BOOL WCGEdgeTabShowing(UITabBar *tb);
void WCGEdgeTabCache(UITabBar *tb, BOOL force);
UIImageView *WCGEdgeTabCachedView(void);
CGFloat WCGDisplayCornerRadius(void);
void WCGHideHairlinesIn(UIView *root, int depth);
UITableView *WCGCellTable(UIView *cl);
BOOL WCGSearchResultTable(UITableView *tv);
void WCGSearchResultTableKeep(UITableView *tv, NSString *via);
void WCGSearchResultCellHook(UITableViewCell *cl, NSString *via);
// 0.0-8 B6：按需装的钩子组（Pill.xm / Separator.xm 各自 %init 自己的组，只装一次）
void WCGLazyHooksCheck(void);
void WCGPillHooksInstall(void);
void WCGStackPillContentChanged(UIView *v);   // 0.1-3b：JumpLatest.xm，新消息胶囊字 / 字体变了重量宽（Pill.xm 调）
void WCGSepHooksInstall(void);

// 0.0-9：长按表情按钮打开表情搜索（src/EmojiSearch.xm；开关 tag 58）
BOOL WCGEmojiLongPressSearchEnabled(void);
BOOL WCGEmojiSearchEnsure(UIView *tool, BOOL force);   // 0.1-4m-e：返回 YES = 这次真的装了
BOOL WCGEmojiSwipeNewlineEnabled(void);   // 0.1-2s：tag 73
BOOL WCGPlusSwipeNLEnsure(UIView *tool, BOOL force);   // 0.1-2s 表情按钮 → 0.1-2t 加号上的下滑换行手势（开关关着只拿掉）；0.1-4m-e：返回 YES = 这次真的装了
// 0.1-4m-e：底栏手势（src/InputBar.xm）：自愈 / 诊断 / 手势子类（识别不到 = 记 `bottom gr lost`）
@interface WCGBottomLPGR : UILongPressGestureRecognizer
@property (nonatomic, copy) NSString *wcgKind;
@end
@interface WCGBottomSwipeGR : UISwipeGestureRecognizer
@property (nonatomic, copy) NSString *wcgKind;
@end
BOOL WCGBottomInTool(UIView *v, UIView *tool);          // 在输入栏里（挪进玻璃的按钮按原父视图算）
UIView *WCGBottomToolOf(UIView *v);                     // 视图所在的输入栏（挪进玻璃的按钮按原父视图 / 手势记着的输入栏）
void WCGBottomGRSetTool(UIGestureRecognizer *g, UIView *tool);
BOOL WCGBottomFirstLog(UIView *tool, int bit);          // 每个输入栏实例每种第一次 = YES（装手势日志必记）
void WCGBottomHeal(UIView *tool, NSString *from);       // 不节流：核对 / 重装底栏我们所有的手势
void WCGBottomHealTick(UIView *tool, NSString *from);   // 同上，1 秒最多一次（聊天页玻璃布局时调）
void WCGBottomTouchHeal(UIView *tool, UIView *hit, NSString *from);   // 输入栏触摸路径（hitTest / 边缘返回收到触摸）
UIView *WCGEmojiRefOf(UIView *tool);                    // src/EmojiSearch.xm：记着的表情按钮
BOOL WCGEmojiIsOurLP(UIGestureRecognizer *g);
BOOL WCGEmojiIsOurNL(UIGestureRecognizer *g);
BOOL WCGPlusMenuIsOurTap(UIGestureRecognizer *g);       // src/PlusMenu.xm：⊕ 菜单我们的点按（只读）

// 0.0-9：图片视频圆角（src/MiscUI.xm；读取在 src/Prefs.xm）
CGFloat WCGMediaCornerRadius(void);
void WCGMediaCornerApply(UIView *cellView);
void WCGMediaCornerRefreshVisible(void);

// 0.0-9：WeChatReuse* → WCGlow* 偏好一次性迁移（src/Prefs.xm）
NSInteger WCGMigrateLegacyPrefs(void);

// 0.0-9：退群监控（src/LeaveMonitor.xm；开关 tag 59）
BOOL WCGLeaveMonitorEnabled(void);
NSArray<NSString *> *WCGLeaveWhitelist(void);
NSInteger WCGLeaveScope(void);
void WCGLeaveHooksInstall(void);
void WCGLeaveTitleFromLabels(UIViewController *vc, NSArray *labels);   // 0.1-2w：WCGHideNavSubtitle 收集的导航栏 UILabel 里的「(N)」= 权威群人数（替 0.1-2v WCGLeaveNoteTitleCount）
void WCGLeaveRoomAppear(UIViewController *chat);   // 0.1-2i：进群聊记时间 + 一次性列刷新成员候选方法（不调用）

// 0.1-0：隐藏「AI找表情」（src/EmojiSearch.xm；开关 tag 60）
BOOL WCGHideAIEmojiEnabled(void);
void WCGEmojiSearchVCSeen(UIViewController *vc);
void WCGEmojiAIHooksInstallLearned(void);
void WCGEmojiPresentSeen(UIViewController *presenter, UIViewController *vc);   // 0.1-1
BOOL WCGEmojiSheetWantsOwnAnim(UIViewController *presenter, UIViewController *vc, BOOL animated);   // 0.1-2k
void WCGEmojiSheetPrepare(UIViewController *vc);   // 0.1-2k
void WCGEmojiSheetAnimIn(UIViewController *vc);    // 0.1-2k
BOOL WCGEmojiSheetAnimOut(UIViewController *caller, BOOL animated, void (^fin)(void (^restore)(void)));   // 0.1-2k

// 0.1-0：移除截图「AI处理」（src/ScreenshotAI.xm；开关 tag 61）
BOOL WCGNoScreenshotAIEnabled(void);
void WCGShotAIInstall(void);

// 0.1-0：退群提示自定义（src/LeaveMonitor.xm）
extern NSString * const kWCGLeaveDefaultTemplate;
NSString *WCGLeaveTimePattern(void);
NSString *WCGLeaveColorKey(NSInteger part, BOOL dark);
void WCGLeaveTipCellApply(UITableViewCell *cell);
void WCGLeaveTipRefreshVisible(void);
void WCGLeaveResetRecord(void);   // 0.1-2b：清空退群监控的持久基线 + 已报名单
// 0.1-2h：RichTextView 颜色槽改色（src/Bubble.xm：oTextColor / linkColor getter+setter、_oTextColor / _linkColor、_arrStyles 样式颜色）
void WCGRichColorInstall(void);
NSString *WCGRichV2Mark(UIView *rich, NSDictionary *spec);   // spec @{k: b|l, c: 正文色, l: 链接色, t: 时间色, ts: 时间串}；nil = 取消
void WCGRichColorInstallIfNeeded(void);
void WCGRichColorChanged(void);

// 0.1-0：聊天页液态玻璃（src/ChatGlass.xm；开关 tag 62）
extern NSUInteger gWCGChatGlassTouchedN;
BOOL WCGChatGlassEnabled(void);
BOOL WCGEdgeBlurEnabled(void);         // 0.1-2e：tag 65
BOOL WCGChatAvatarMoreEnabled(void);   // 0.1-2i：tag 66
BOOL WCGTwoFingerPanelEnabled(void);   // 0.1-2k：tag 67
void WCGTwoFingerSetup(void);          // 0.1-2k：%ctor 调
void WCGTwoFingerRefresh(void);        // 0.1-2k：开关切换时调
UIImage *WCGHeadImageForUser(NSString *usr, NSString **via);
UIView *WCGHeadViewIn(UIView *root);                       // 0.1-2k
UIImage *WCGHeadViewImage(UIView *hv, NSString **via);     // 0.1-2k
BOOL WCGImageLooksPlaceholder(UIImage *im);                // 0.1-2k   // 0.1-2i：MMHeadImageMgr getUsrHeadImgForLogin:（面板头像同一条路）
void WCGEdgeBlurRefresh(void);         // 0.1-2e：开关切了让聊天页重排
BOOL WCGChatGlassWantsTool(UIView *tool);
void WCGChatGlassBarHook(UIView *tool);
void WCGChatGlassTableTick(UITableView *tv);
void WCGChatGlassInstall(void);
CGFloat WCGInGrowExtra(UIView *tool);   // 0.1-2h：输入框自动长高加的量（src/SearchChatEmbed.xm），表格底部 inset 跟着加


// 0.1-2n：共用小工具（src/Common.xm 末尾；原来各文件各一份）
Class WCGClsBaseMsgVC(void);
Class WCGClsInputTool(void);
UIViewController *WCGChatVCOfView(UIResponder *v);
UIViewController *WCGOwnerVCOf(UIResponder *v);
UIView *WCGInputToolOfView(UIView *v);
UITableView *WCGTableAbove(UIView *v);
NSString *WCGColorHexString(UIColor *c);
UIColor *WCGColorFromHex(NSString *hex, BOOL strict);
BOOL WCGClassNameHas(Class c, NSString *needle, NSStringCompareOptions opt);
UIVisualEffect *WCGLiquidGlassEffect(void);   // src/Settings.xm：iOS 26 UIGlassEffect(style 0)，没有 = nil
BOOL WCGGRFireTargets(UIGestureRecognizer *g);
// ---------- 0.1-2o ----------
// src/CardGlass.xm：共用小工具 + 卡片玻璃
void WCGDiagOnChange(NSString *key, NSString *line);   // 同一个 key 只记一次（最多记住 200 个，按先后淘汰）
BOOL WCGDiagChanged(NSString *slot, NSString *sig);   // 0.1-2z：slot 上的签名变了 → YES（并记下）；一样 → NO
void WCGDiagViewDump(NSString *title, UIView *root, UIView *rel);   // 一次性：类 + 子视图树 3 层 + 候选 ivar（≤ 3500 字）
IMP WCGHookOwnOrAdd(Class c, SEL s, IMP repl, NSString **how);   // 0.1-2q：类自己有 → MSHookMessageEx；继承来的 → 只在这个类 class_addMethod（orig = 父类实现）
id WCGMsgCellWrap(UIView *cell);   // = WCGMsgCellWrapEx(cell, NULL)
id WCGMsgCellWrapEx(UIView *cell, NSString **src);   // 0.1-2p：vm.messageWrap → cell getCurrentMessageWrap → cell / vm 里 CMessageWrap 类型的 ivar → vm 名字 msgWrap 的 ivar / getter；src = 哪条路
id WCGMsgCellViewModel(UIView *cell);   // cell.viewModel（respondsToSelector），没有就 cell 里 BaseMessageViewModel 类型的 ivar
void WCGMsgCellWrapDump(NSString *title, UIView *cell);   // 一次性诊断：vm 类 + ivar 类型
BOOL WCGMsgCellIsSender(UIView *cell);
CGRect WCGMsgCellBubbleRect(UIView *cell);   // = WCGMsgCellBubbleRectEx(cell, NULL)
CGRect WCGMsgCellBubbleRectEx(UIView *cell, NSString **via);   // 0.1-2p：cell 坐标；getBgImageView（在 cell 树里、不贴 0,0）→ 媒体内容视图 ivar → 视图树 → m_bubbleBorderFrame；拿不到 = CGRectNull
void WCGMsgCellsRelayoutVisible(void);   // 当前聊天页可见消息 cell setNeedsLayout
BOOL WCGFwdGlassEnabled(void);   // tag 68
BOOL WCGMusicGlassEnabled(void);   // tag 69
BOOL WCGArticleGlassEnabled(void);   // 0.1-2w：tag 76 文章 / 链接卡片玻璃
BOOL WCGGlobalAvatarEnabled(void);   // 0.1-2w：tag 77 全局头像圆角（src/MiscUI.xm）
void WCGGlobalAvatarRefresh(void);   // 0.1-2w：装钩子 + 窗口里的头像重排 / 换回
// 0.1-2w 第 9 项：@我提示（src/AtMe.xm，tag 78）+ 借用的已证实路径
BOOL WCGAtMeEnabled(void);
BOOL WCGTitleMenuEnabled(void);   // 0.1-2x：tag 79（src/TitleMenu.xm）
BOOL WCGTopPillEnabled(void);      // 0.1-3c：tag 80（src/JumpLatest.xm）
CGFloat WCGTopPillPos(void);       // 0.1-3c：0–1
CGFloat WCGTopPillRight(void);     // 0.1-3c：pt（没设 = @我胶囊右边距）
void WCGTopPillRefresh(void);      // 0.1-3c：拨开关 / 拖滑杆
void WCGTopPillContentChanged(UIView *v);   // 0.1-3c：Pill.xm 字 / 字体变了
void WCGTitleMenuAttach(UIView *pill, UIViewController *vc);   // ChatGlass 建标题胶囊时调
void WCGAtMeLayout(UIViewController *vc, UITableView *tv, CGFloat bottomY, CGFloat right, CGFloat (^between)(CGFloat y));   // 0.1-2y：between(@我胶囊上边−8 或 bottomY) 放微信新消息胶囊、返回它上边−8   // JumpLatest.xm 每次定位时调：@我胶囊底边放在 bottomY、右边对齐 right
void WCGAtMeRemove(UIViewController *vc);
NSIndexPath *WCGChatRowForSvrId(UIViewController *chatVC, UITableView *tv, long long svrId);   // src/QuoteLocate.xm（快速定位同一套）
void WCGChatFlashRow(UITableView *tv, NSIndexPath *ip);
NSString *WCGMyUserName(void);   // src/LeaveMonitor.xm（MsgActions.xm 里另有一个 static WCGSelfUserName）
NSString *WCGContactDisplayName(NSString *usr);
void WCGCardGlassApply(UIView *cell);
// src/QuoteDecor.xm：引用块玻璃 / 「回复」箭头
BOOL WCGQuoteGlassEnabled(void);   // tag 70
BOOL WCGQuoteArrowEnabled(void);   // tag 71
NSInteger WCGQuoteArrowLabelPos(void);   // 0.1-2r：「回复」位置 0 线中间 / 1 箭头内侧
NSInteger WCGQuoteArrowStyle(void);   // 0.1-2z：0 箭头 / 1 仅文字
BOOL WCGQuoteUniformEnabled(void);   // 0.1-2u：tag 75 统一引用样式
CGFloat WCGQuoteFontSize(void);      // 0.1-2u：引用字号 10–14（默认 12）
NSInteger WCGQuoteMaxLines(void);    // 0.1-2u：引用最多行数 1 / 2（默认 2）
BOOL WCGJumpLatestEnabled(void);     // 0.1-2u：tag 74 回到最新消息按钮
void WCGJumpLatestAppear(UIViewController *vc);   // src/JumpLatest.xm：聊天页 viewDidAppear
void WCGJumpLatestRefresh(void);     // 拨开关
void WCGJumpTableTick(UITableView *tv);
extern BOOL gWCGSegOneUsed;   // 0.1-2x Bubble.xm：用过长消息一整块玻璃才调下面的 Tick
void WCGSegOneTableTick(UITableView *tv);
void WCGMeTabAvatarTick(UITableView *tv);   // 0.1-3a MiscUI.xm：「我」页每个 MMHeadImageView 圆角（全局头像圆角开着）   // UITableView layoutSubviews（限频 0.1 秒）   // UITableView layoutSubviews（只管记过号的聊天页消息表格）
void WCGJumpToolTick(UIView *tool);       // MMInputToolView layoutSubviews
UIView *WCGChatToolOf(UIViewController *vc);   // src/InputBar.xm（0.1-2u 起不再 static）
void WCGQuoteDecorApply(UIView *cell);
CGRect WCGQuoteArrowRectInCell(UIView *cell);   // 0.1-2p：「回复」箭头 + 字的外框（cell 坐标），没画 = CGRectNull（消息时间让开用）
// src/MsgTime.xm：每条消息的时间
BOOL WCGMsgTimeEnabled(void);   // tag 72
NSInteger WCGMsgTimePos(void);   // 0 消息旁边 / 1 头像上方 / 2 头像下方
NSString *WCGMsgTimeFormat(void);   // 空 = HH:mm
UIColor *WCGMsgTimeColor(void);   // nil = 自动
CGFloat WCGMsgTimeFontSize(void);   // 0.1-2w：1–15，默认 11
CGFloat WCGMsgTimeYOffset(void);    // 0.1-2w：−10…+10pt，默认 0
void WCGMsgTimeApply(UIView *cell);
NSInteger WCGSysTimeMode(void);   // 0.1-2p：0 不改 / 1 隐藏 / 2 移除（0.1-2q：移除 = ChatTimeViewModel measure: / rowHeight 返回 0.01 + 隐藏，重进聊天生效）
void WCGSysTimeHooksInstall(void);   // 0.1-2q：装一次 measure: / rowHeight 钩子（主线程；钩子里按模式决定）
void WCGSysTimeApply(UIView *timeCellView);   // ChatTimeCellView layoutSubviews 里调
// 0.1-4
BOOL WCGPlusMenuEnabled(void);        // src/PlusMenu.xm：tag 81 加号向上弹出菜单
void WCGPlusMenuDismissAll(void);     // 拨开关关掉
BOOL WCGPlusMenuIntercept(UIView *tool, id sender);   // MMInputToolView onAttachmentModeChangeButtonClicked: 钩子里调：YES = 我们接管（不调微信原方法）
BOOL WCGMsgMenuGlassEnabled(void);    // src/Menu.xm：tag 82 消息菜单液态玻璃
// ---- 0.1-4b ----
BOOL WCGMenuBgTintEnabled(void);      // src/Menu.xm：tag 83 菜单背景着色（没存过 = 开）
BOOL WCGMenuSpringEnabled(void);      // src/Common.xm：tag 84 菜单弹簧动画
BOOL WCGToastGlassEnabled(void);      // src/Common.xm：tag 85 提示液态玻璃
void WCGToastGlassRefresh(void);      // src/Common.xm：拨 85 时装钩子
// 弹簧：v 从 0.85 → 1、透明 → 不透明（UIView 动画，改 v.transform，只给我们自己的视图用）；anchor = v 自己 bounds 里的点（往这里缩 / 从这里长出来）
void WCGSpringShow(UIView *v, CGPoint anchor, UIView *fade);
void WCGSpringHide(UIView *v, CGPoint anchor, UIView *fade, void (^done)(void));
// 0.1-4d：从来源长出来 / 缩回来源（src = v 父视图坐标里的来源矩形；平移 + 等比缩 0.06–0.6，弹簧阻尼 0.8 / 0.45 秒；收起阻尼 1.0）
void WCGGrowShow(UIView *v, CGRect src);
void WCGGrowHide(UIView *v, CGRect src, void (^done)(void));
void WCGMorphGrowOpen(UIView *v, UIView *cornerV, CGRect src, CGRect fin, CGFloat finR, NSArray<UIView *> *content, NSString *type, NSString *mode);   // 0.1-4i 第 4 项：从来源按钮那块（同圆角）长到最终位置，内容 40% 后淡入
// 同上的 CA 版（只加动画、模型值不动：给微信的视图用）；src = v 自己 bounds 坐标
void WCGGrowLayerShow(UIView *v, CGRect src);
NSArray<NSString *> *WCGPlusMenuSavedOrder(void);   // src/PlusMenu.xm：设置子页用
NSSet<NSString *> *WCGPlusMenuHiddenSet(void);
void WCGPlusMenuSaveOrder(NSArray<NSString *> *order, NSSet<NSString *> *hidden);
NSString *WCGPlusMenuSymbolName(NSString *title);              // 0.1-4c src/PlusMenu.xm：标题 → SF Symbol 名（包含匹配，没对上 = nil）
UIImage *WCGPlusMenuSymbol(NSString *title, CGFloat pointSize);  // 0.1-4c：模板图（medium），没对上 / 系统没有 = square.grid.2x2（记一次 nosym）
void WCGPlusMenuTapEnsure(UIView *tool, UIView *plus);   // src/PlusMenu.xm：InputBar 找到 / 核对加号时调
void WCGPlusMenuToolLeft(UIView *tool);    // 0.1-4e：输入栏出窗口时调（聊天页已出导航栈 = 清掉记住的 ⊕ 菜单滚动位置）
void WCGPlusMenuCloseAnimated(void);         // 0.1-4e：收起 ⊕ 菜单（截图发送用）
BOOL WCGShotSendEnabled(void);               // 0.1-4e src/PlusShot.xm：tag 86 长按截图发送
void WCGShotMenuShown(UIView *overlay, CGRect cardInOverlay, UIView *tool);
void WCGShotMenuHiding(void);
void WCGShotScan(NSString *phase);
void WCGShotNativeCheck(UIView *tool);       // 0.1-4g 第 6 项：MMInputToolView layoutSubviews 调（tag 86 开 = 钉住微信截图建议按钮）
BOOL WCGShotPreviewIntercept(UIViewController *host, UIViewController *vc, BOOL push);   // 0.1-4g 第 1 项：present / push 钩子最前面调；YES = 不带动画
// src/ScrollChase.xm（0.1-4b 第 4 / 5 项）：追到底 / 追到某一行（等懒加载、行高变化），见文件头
@interface WCGChaseSpec : NSObject
@property (nonatomic, copy) NSString *slot;            // 同一个 slot 再开 = 旧的停
@property (nonatomic, weak) UITableView *tv;
@property (nonatomic) int mode;                        // 0 底部 / 1 行
@property (nonatomic) int dir;                         // 行模式没加载时往哪头加载：-1 更早（顶）/ +1 更新（底）
@property (nonatomic, copy) NSIndexPath *(^find)(void);              // 目标行（nil = 还没加载）
@property (nonatomic, copy) BOOL (^isTarget)(NSIndexPath *ip);       // 屏幕上那格是不是目标
@property (nonatomic, copy) CGFloat (^wantY)(CGRect rowRect, UITableView *tv);   // 想要的 contentOffset.y（默认行居中）
@property (nonatomic, copy) void (^done)(BOOL ok, NSIndexPath *ip, NSString *why, double ms);
@property (nonatomic) double maxSec, growWait;
@property (nonatomic) int maxRounds;
// 运行状态
@property (nonatomic) int rounds, loads, stable, stuck, misses;
@property (nonatomic) NSUInteger gen;
@property (nonatomic) BOOL finished;
@property (nonatomic) CFTimeInterval t0, scrollAt, nudgeAt;
@property (nonatomic) CGFloat lastY, nudgeH;
@property (nonatomic) NSInteger nudgeRows;
@property (nonatomic, strong) NSIndexPath *cachedIP;
@end
void WCGScrollNudge(UIScrollView *sv);
CGFloat WCGChaseBottomY(UITableView *tv);
void WCGChaseStart(WCGChaseSpec *sp);
void WCGChaseCancel(NSString *slot);
NSString *WCGChaseMethodNames(Class c, NSArray<NSString *> *kws, NSUInteger cap);
NSString *WCGChatGlassTitleSet(UIViewController *vc, NSString *oldText, NSString *newText);   // src/ChatGlass.xm：改备注后乐观地换标题（返回换之前那个标签的字，nil = 没换）
BOOL WCGTitleMenuBlocksFocus(UIView *v);   // src/TitleMenu.xm：无感改备注 / 昵称期间挡住微信输入框抢焦点（我们自己的弹窗输入框除外）
BOOL WCGTitleMenuQuietNav(void);      // src/TitleMenu.xm：无感流程期间 push 一律不带动画
void WCGQuoteReferRadiusHook(UIView *refer);   // src/QuoteDecor.xm：引用块类第一次见到时装 layoutSubviews / setFrame: 钩子（尺寸变了重算圆角）
