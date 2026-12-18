// WeChatHeaders.h - WeChatReuse 0.0-8
// 微信类的声明（按 8.0.80 头文件，只写插件用到的成员），从 Tweak.xm 原样搬出来（0.0-8 A6）。
// 只有声明，没有定义；每个 .xm 都可以 #import。不要在这里放插件自己的类。
#pragma once
#import <UIKit/UIKit.h>

// ---------- 声明：按 8.0.80 头文件，只写我们用到的成员 ----------

@interface CMessageWrap : NSObject
@property (nonatomic, copy) NSString *m_nsContent;      // 文本消息内容
@property (nonatomic, assign) unsigned int m_uiMessageType; // 1 = 文本
@property (nonatomic, copy) NSString *m_nsFromUsr;
@property (nonatomic, assign) unsigned int m_uiMesLocalID; // 本地消息 ID，每条消息唯一
@property (nonatomic, assign) long long m_n64MesSvrID;       // 服务器消息 ID（防撤回对号用）
@end

// 聊天页 VC，8.x 常见名：BaseMsgContentViewController / CMessageContentViewController
// v14 起不再 hook 长按入口（8.0.79 的长按根本不走 onLongPress:），
// 只用 ReuseFindVC 按名在 VC 树里找聊天页。
// 注意：BaseMsgContentViewController.h（8.0.80）里根本没有 onLongPress:，
// v19 用它当手势动作是错的，已在 v20 删掉。
@interface BaseMsgContentViewController : UIViewController
- (void)onSearchButton:(id)sender;   // 查找聊天内容（头文件 BaseMsgContentViewController.h）
- (void)AsyncSendMessage:(id)text replyingMsg:(id)replyingMsg referPartialInfo:(id)info isPasted:(BOOL)isPasted;
@end

// 输入栏（头文件 MMInputToolView.h）：_attachmentButton 就是右下角的「+」；
// onAttachmentModeChangeButtonClicked: 是「+」的点按处理；
// baseMsgContentViewController 直接返回归属的聊天 VC；
// textView / getGrowTextView 是输入框（MMGrowTextView）。
@interface MMInputToolView : UIView
- (id)attachmentButton;
- (void)onAttachmentModeChangeButtonClicked:(id)sender;
- (id)baseMsgContentViewController;
- (id)textView;
- (id)getGrowTextView;
- (id)fakeTextBackgroundView;
- (void)replyMessage:(id)wrap;
- (void)replyMessage:(id)wrap becomeFirstResponder:(BOOL)b showDisplayName:(BOOL)s;   // 引用一条消息（头文件 MMInputToolView.h）
@end

@interface CMessageContentViewController : UIViewController
@end

// 文本消息 cell（头文件 TextMessageCellView.h）：
// getCurrentMessageWrap 是取 wrap 的正路（wrap 不在 ivar 里，KVC 找不到）；
// operationMenuItems 是长按菜单项的来源，菜单里 14 项就是它造的。
@interface TextMessageCellView : UIView
- (id)getCurrentMessageWrap;
- (NSString *)getTextString;
- (id)getRichTextView;
- (id)operationMenuItems;
- (void)onReuseMenuItem:(id)sender;
- (void)onClownMenuItem:(id)sender;
@end

// 文本消息的 view model（头文件 TextMessageViewModel.h）：
// cell 的显示读它缓存的 m_contentText / m_contentTextStyles，不是 wrap 的 m_nsContent。
// 所以小丑改显示必须改这里：写 m_contentText（KVC，无 setter），
// 调 resetLayoutCache 清掉缓存的尺寸/样式，再调 calculateContentTextSize 按新文本重算。
@interface TextMessageViewModel : NSObject
- (NSString *)contentText;
- (id)contentTextStyles;
- (void)resetLayoutCache;
- (CGSize)calculateContentTextSize;
- (void)setContentTextStyles:(id)styles;
- (void)setContentTextSize:(CGSize)size;
- (CGSize)sizeForContent:(id)content layoutDelegate:(id)delegate outArrStyles:(id *)outStyles;
@end

// view model 的基类（头文件 BaseMessageViewModel.h / BaseChatViewModel.h）：
// BaseMessageViewModel : BaseChatViewModel，存着发送者 contact（+0x28）
// 和会话 chatContact（+0x8，父类 BaseChatViewModel 的）。
// 工厂方法按 wrap 的类型造对子类（文本消息就是 TextMessageViewModel）。
@interface BaseChatViewModel : NSObject
- (id)chatContact;
@end
@interface BaseMessageViewModel : BaseChatViewModel
+ (id)createMessageViewModelWithMessageWrap:(id)wrap contact:(id)contact chatContact:(id)chatContact;
- (id)contact;
- (id)messageWrap;   // 防撤回：cell 显示的是哪条消息
- (BOOL)isSender;    // 防撤回：自己发的还是对方发的（标签贴哪边）
@end


// 富文本（头文件 RichTextView.h）：textToCopy 就是「复制」用的文本。
// setContent: 是设显示文本的正路（小丑改消息直接改显示用它）。
// 注意：RichTextView 是异步渲染（layerClass + newAsyncDisplayTask），
// 改完内容要调 forceDisplayInSync 强制同步显示，否则光 setContent: 未必重绘。
@interface RichTextView : UIView
- (NSString *)textToCopy;
- (NSString *)getTextString;
- (NSString *)getContent;
- (void)setContent:(id)content;
- (void)forceDisplayInSync;
- (id)getParserString:(id)content;
- (BOOL)setContent:(id)content TargetParserString:(id)parserString;
- (id)getParsedStyles;
- (void)setArrStyles:(id)styles withContent:(id)content;
@end

// 菜单项（头文件 MMMenuItem.h）：继承 UIMenuItem，initWithTitle: / actionBlock 齐全。
@interface MMMenuItem : UIMenuItem
- (id)initWithTitle:(NSString *)title;
- (void)setActionBlock:(id)block;
- (void)setTarget:(id)target;
@end

// 菜单数据（头文件 MMMenuItemData.h）
@interface MMMenuItemData : NSObject
- (NSArray *)itemRows;
- (void)setItemRows:(NSArray *)rows;
- (id)initWithItemRows:(id)rows screenWidth:(double)screenWidth maxCountPerLine:(long long)maxCountPerLine menuStyle:(long long)menuStyle customHeaderView:(id)customHeaderView minWidth:(double)minWidth menuItemInnerGap:(double)menuItemInnerGap menuItemWidth:(double)menuItemWidth;
@end

// 菜单内容视图（头文件 MMMenuContentView.h）
// 截图转发入口视图（头文件 MMScreenShotForwardView.h）
@interface MMScreenShotForwardView : UIView
- (void)configureWithEntries:(id)entries;
@end
@interface MMMenuContentView : UIView
- (void)updateWithData:(id)data animated:(BOOL)animated;
- (void)setCustomBackgroundColor:(id)color;
- (id)menuItemContainerView;
- (id)arrowImageView;
- (id)menuItemViews;
@end

// v51：主页置顶折叠（头文件 MainSessionMgr.h）
// _minTopCountToFold 是可写的属性，默认 7；hook getter 返回设置页的值。
@interface MainSessionMgr : NSObject
- (long long)minTopCountToFold;
- (void)setMinTopCountToFold:(long long)arg1;
- (void)updateMainSessionList;
- (void)onNeedReload;
@end

// v51：表情包、输入框（头文件 EmoticonMessageCellView.h、
@interface EmoticonMessageCellView : UIView
- (void)layoutContentView;
@end
@interface AppEmoticonMessageCellView : UIView
- (void)layoutContentView;
@end
@interface MMGrowTextView : UIView
- (void)setBackgroundImageCornerRadius:(double)arg1;
@end
// v57：听写图标（麦克风）——MMGrowTextView 里的 _dictationIcon。
@interface MMGrowDictationIconView : UIView
- (void)layoutSubviews;
@end
@interface MMInputTextViewInnerShadowView : UIView
- (void)setInnerShadowCornerRadius:(double)arg1;
@end

@interface MMMenuItemView : UIView
@property (nonatomic, strong) id menuItem;
@property (nonatomic, weak) id delegate;
- (void)onItemButtonClick:(id)sender;
- (id)getIconImageView;
- (id)textLabel;
@end

// 菜单控制器（头文件 MMMenuController.h）：单例 + 关菜单入口
@interface MMMenuController : UIViewController
+ (id)sharedMenuController;
- (void)setMenuVisible:(BOOL)visible animated:(BOOL)animated;
- (void)setTargetRect:(CGRect)rect inView:(id)view;
@end

// 时间条（头文件 ChatTimeCellView.h / ChatTimeViewModel.h）：
// 不是消息，没有 wrap，viewModel 里有 showingTime 和 m_timeText。
@interface ChatTimeCellView : UIView
- (id)viewModel;
@end

// 设置页（头文件 NewSettingViewController.h / WCTableView*.h）：
// 只放一行「消息复用」（WCTableViewNormalCellManager 的 normalCellForSel 造，
// 带箭头），点按由 WCTableViewManager 的 didSelectRow hook 接住，
// 推二级页；复用开关和隐藏菜单按钮都收在二级页里。
@interface NewSettingViewController : UIViewController
- (void)reloadTableData;
- (void)onReuseSettingsEdit:(id)sender;
@end

@interface WCTableViewManager : NSObject
- (void)addSection:(id)section;
- (void)insertSection:(id)section At:(unsigned int)index;
- (void)removeSectionAt:(unsigned long long)index;
- (id)getAllSections;
- (void)reloadTableView;
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath;
@end

@interface WCTableViewSectionManager : NSObject
+ (id)sectionWithHeader:(id)header;
- (void)addCell:(id)cell;
- (id)headerTitle;
@end

@interface WCTableViewCellManager : NSObject
@end

// 声明必须放在父类 WCTableViewCellManager 之后，否则编译器找不到父类。
@interface WCTableViewNormalCellManager : WCTableViewCellManager
+ (id)normalCellForSel:(SEL)sel target:(id)target title:(id)title rightValue:(id)rightValue accessoryType:(long long)accessoryType;
@end

// v45：当前账号（昵称 + 头像）——MMContext.currentContext -> serviceCenter
// -> getService:CContactMgr -> getSelfContact，昵称/微信号/头像链接都在
// CBaseContact 上；头像用微信自己的 MMHeadImageView 画（圆角头像）。
@interface MMContext : NSObject
+ (id)currentContext;
+ (id)currentUserName;
- (id)serviceCenter;
@end
@interface MMServiceCenter : NSObject
- (id)getService:(Class)serviceClass;
@end
@interface CContactMgr : NSObject
- (id)getSelfContact;
- (id)getContactByName:(id)name;
- (id)getContactByNameFromCache:(id)name;
- (id)getContactByNameFromDB:(id)name;
@end
@interface CBaseContact : NSObject
- (id)m_nsUsrName;
- (id)m_nsNickName;
- (id)m_nsHeadImgUrl;
@end
@interface MMHeadImageView : UIView
- (id)initWithUsrName:(id)usrName headImgUrl:(id)headImgUrl bAutoUpdate:(BOOL)autoUpdate bRoundCorner:(BOOL)roundCorner;
- (id)headImageView;
@end
// v52：头像图片管理器——getUsrHeadImgForLogin: 是类方法，按用户名同步取头像。
@interface MMHeadImageMgr : NSObject
+ (id)getUsrHeadImgForLogin:(id)userName;
+ (id)getDefaultHeadImage:(id)arg1;
@end

// v73 防撤回：MessageRevokeMgr 是撤回处理入口（头文件 MessageRevokeMgr.h）。
// onRevokeMsg: 是收到对方撤回时的入口；addRevokeWrap:... 是往聊天里加撤回提示，
// originMsgWrap 就是被撤回的原消息；replaceRevokedMsg: 是把原消息换成提示。
@interface MessageRevokeMgr : NSObject
- (void)onRevokeMsg:(id)wrap;
- (void)addRevokeWrap:(id)wrap toChat:(id)chat originMsgWrap:(id)origin;
- (void)addRevokeWrapNewFormat:(id)wrap toChat:(id)chat originMsgWrap:(id)origin;
- (void)addRevokeWrapLegacy:(id)wrap toChat:(id)chat originMsgWrap:(id)origin;
- (void)replaceRevokedMsg:(id)arg;
- (void)batchReplaceRevokedMsg:(id)arg;
@end

// v73 防撤回：CommonMessageCellView 是文本/图片等消息 cell 的公共父类
// （头文件 CommonMessageCellView.h），m_bubbleBorderFrame 是气泡边框的 frame
// （在 cell 坐标系里，KVC 读），viewModel 继承自 BaseChatCellView。
@interface CommonMessageCellView : UIView
- (id)viewModel;
- (id)getBgImageView;  // 气泡背景图，frame 就是气泡实际位置
- (id)getHeadImageView;
- (void)handleTapReferMessage;
@end
// 聊天页标题（头文件 MMTitleView.h）：setSubTitle: 是备注名下方那行小字
@interface MMTitleView : UIView
- (void)setSubTitle:(id)subTitle;
@end
// 消息管理（头文件 CMessageMgr.h）：新消息进来走 AsyncOnAddMsg:MsgWrap:
@interface CMessageMgr : NSObject
- (void)AsyncOnAddMsg:(id)session MsgWrap:(id)wrap;
- (void)AddMsg:(id)session MsgWrap:(id)wrap;
- (void)AsyncOnAddMsgForSession:(id)session MsgWrap:(id)wrap;
- (void)AsyncOnPreAddMsg:(id)session MsgWrap:(id)wrap;
@end
