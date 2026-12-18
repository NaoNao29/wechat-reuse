// WeChatReuse - 微信聊天页长按菜单增加「复用」
// 目标版本：微信 iOS 8.0.79
// 功能：长按一条消息 -> 菜单出现「复用」-> 把该消息文本填入底部输入框（不发送）
//       设置页顶部「插件设置」分组只有一行「消息复用」，点进去是二级页：
//       里面有复用开关 + 「隐藏菜单按钮」（点一下弹输入框，输名字隐藏，中文逗号，分隔）
//       隐藏后菜单自动重排、行数少了面板自动缩小；聊天页长按右下角「+」直达二级设置页
// v21：二级设置页加三个开关——「长按加号进设置」「左滑加号清空输入框」「小丑改消息」；
//      左滑「+」清空输入框；长按菜单新增「小丑」，点后弹编辑框改消息本地显示（不发给对方）。
// v22：修左滑清空（MMGrowTextView 不是 UITextView，得钻到里面那个 MMTextView 再置空）；
//      修小丑保存不显示（光改 wrap + reload 不够：再改节点数据里的 wrap，
//      直接用 RichTextView.setContent: 改可见 cell 的显示，刷新完再补一次）。
// v23：小丑还是不显示——根因是保存时高亮已经没了，v22“保存时找高亮 cell”
//      根本找不到 cell。改成点按那一刻就抓住 RichTextView 传进编辑框，
//      保存时直接改这个引用（再要 layout/display 立刻重绘），刷新完再补一次。
// v24：还是没效果——这次改了两处：① KVC 写 wrap 失败时不再提前 return
//     （之前写失败就直接 return，后面改显示、刷新全都不跑）；
//      ② 不再用 reloadData（它按节点数据把 cell 内容重配成旧文本，
//      而重配发生在 layout 那一步，比补改晚，补改还是被打回去），
//      改成只重算行高（beginUpdates/endUpdates 不动 cell 内容），
//      再刷掉 layout、补一次直接改，保证改显示是最后一手。
// v25：用户关键反馈——wrap 其实已经改通了（再开小丑编辑框、复用填入框
//      都是改后的文本），只是那条消息的显示没变。根因在渲染：
//      RichTextView 是异步渲染（头文件里 layerClass + newAsyncDisplayTask），
//      光 setContent: + setNeedsDisplay 未必重绘。改成 setContent: 后调
//      forceDisplayInSync 强制同步显示；另加一层兜底——
//      getRichTextView / KVC 拿不到时，递归扫 cell 的 subview 找 RichTextView。
// v26：还是没效果。头文件再挖一层：cell 的显示读的是 TextMessageViewModel
//      缓存的 m_contentText / m_contentTextStyles，不是 wrap 的 m_nsContent，
//      也不是 RichTextView 的 setContent:（cell 配 RichTextView 时用的是
//      view model 里预算好的样式）。所以光改 wrap 和 RichTextView 都没用，
//      必须改 view model：写 m_contentText，调 resetLayoutCache 清缓存，
//      再调 calculateContentTextSize 按新文本重算，然后 reload 重配。
// v27：小丑部分有效果了，但有的不显示、有的气泡异常。两处：
//      ① 认消息改按本地消息 ID（m_uiMesLocalID，每条唯一）——
//      文本重复时按文本认会认错/认不到；② 气泡异常是样式/高度没按新文本
//      重算干净——把缓存行高清掉（m_cachedHeight / _contentHeight 置 0，
//      逼它重算），再调 calculateContentTextSize 按新文本重算。
//      另加：加号长按进设置、左滑清空都加轻震反馈（UIImpactFeedbackGenerator）。
// v28：v27 构建失败（run #36，链接错：_OBJC_CLASS_$_RichTextView 未找到）。
//      根因是 v27 里直接写 [RichTextView sizeForContent:...] 调类方法——
//      链接器要去找 RichTextView 的类符号，但 RichTextView 是微信里的类、
//      只在运行时存在，编不过。删了那段显式算样式的代码，
//      只靠 view model 自己的 resetLayoutCache + calculateContentTextSize
//      重算（算尺寸要先把文本解析成样式，样式也跟着重算了），
//      本地 ID 认消息、清行高、震动反馈都保留。
// v51：六件事。① 设置页头像不显示——之前要求用户名和头像地址都非空才画
//      头像，地址取不到就一直 fallback 蓝徽标；现在用户名直接从 MMContext
//      拿，联系人链路拿不到就按用户名从通讯录缓存、数据库再找，
//      只要有用户名就画头像，地址为空也行（头像组件开了自动更新，
//      会按用户名自己去取）。② 设置页顶部文字改插件名 WeChatReuse
//      （导航栏标题和头部昵称的 fallback；里面那个「消息复用」功能开关不动）。
//      ③ 主页置顶折叠可调——MainSessionMgr 的 minTopCountToFold 本来就是
//      可写的属性，默认 7；hook getter 返回设置页的值（1～20），
//      拖完滑杆立刻刷新主页。④ 消息图片和表情包圆角分开调——图片在
//      ImageMessageCellView 的 m_imageView，表情在 EmoticonMessageCellView
//      的 m_emoticonView 里那个 m_animatedImageView，各 0～30，默认 8。
//      ⑤ 菜单高度继续修——优先用菜单项容器的 frame（就是原版面板那块），
//      拿不到再按按钮算。⑥ 底部输入框圆角可调——调 MMGrowTextView 的
//      setBackgroundImageCornerRadius:，0～30，默认 10，每次排版都重调。
// v52：四件事，都是 v51 的反馈。① 输入框圆角后残留一圈原尺寸的描边框——
//      输入框的圆角框由两层画：背景图（v51 已调）和内阴影视图
//      MMInputTextViewInnerShadowView（在 drawRect 里按自己的圆角画内阴影，
//      不跟背景图走）；v51 只扫直接子视图（内阴影嵌在里面的 MMTextView 里）
//      且 setter 未必触发重画。改成递归找 + 调半径 + setNeedsDisplay 强制重画；
//      工具栏那层 _fakeTextBackgroundView 也同步圆角（不隐藏，不知道它服务哪个状态）。
//      ② 图片圆角后四个角发白——图片是预裁好的气泡图，角本身就是透明的；
//      圆角调得比原生小，透明角透出了图片视图自身的白色底。底色清掉 +
//      保证位图带 alpha，背后垫底的那几层也按同一半径裁圆、底色清掉；
//      m_imageMaskView 是遮罩本身，不要碰。③ 设置页头像依旧不显示——
//      MMHeadImageView 的图片是异步加载，要显式触发才加载，不触发就是透明的。
//      改成同步取 UIImage：优先复制「我」页已加载好的那张头像，
//      否则 MMHeadImageMgr 按用户名取，画在普通 UIImageView 里。
//      ④ 复用/小丑图标比别的图标暗——颜色采样读的是复制图标模板图的位图色
//      （黑），而菜单面板是深色的、别的图标实际显示是靠 tint 染成的白色。
//      近黑采样在浅色模式也当模板图处理，改用现场图标真正的显示色来染
//      （菜单排版时从第一个图标读到的 tint），没有就用白色。
// v53：v52 的三处修法有两处没生效，用户反馈继续。① 图标依旧不够亮——
//      截图看得清楚：微信原生图标是实心粗体（填满的形状），我方 SF Symbol
//      是 Regular 细描边，颜色已经是白的了，暗是因为笔画太细。改成 Black
//      粗体，小丑优先用实心版 theatermasks.fill，颜色逻辑抽成
//      ReuseMenuIconColorForItem 复用。② 图片白角——v52 的清底色是错的，
//      白不是底色：照片是 YYAsyncImageView，内容是后台画好的缓存位图，
//      改底色不触发重画，烤着白角的旧位图一直留在屏幕上；气泡背景的白
//      是图片内容（白气泡图），清底色对它无效。改成底色清掉后强制重画
//      （setNeedsDisplay），气泡背景图置空 + 藏掉，背后磨砂也藏掉，
//      m_imageMaskView 还是不要碰。③ 输入框描边——v52 的内阴影理论也是错的，
//      真凶很可能是 _backgroundView 自己的 layer：setBackgroundImageCornerRadius:
//      只重生成图片（填充），不挪 layer 的边框/圆角，边框还留在旧圆角上。
//      直接把 _backgroundView 的 layer 圆角也改成新值，内阴影搜索再从工具栏根
//      上扫一遍（它可能挂在工具栏上，不在 MMGrowTextView 子树里）；
//      不要 borderWidth = 0（会让输入框整个没边框），不要藏假背景。
// v54：v53 的三处修法有两处又没生效，用户反馈继续。① 图标浅色模式依旧偏灰——
//      复制图标位图在浅色模式是灰色模板图，采样出来是中灰，直接用就发灰；
//      现场 tint 也可能带灰或带透明度。现在只有近白（亮度 ≥ 0.85）且不透明
//      （alpha ≥ 0.99）的采样才可信，其他一律用纯白。② 输入框外框——
//      像素量出来了：外框圆角是原始默认值 10，白盒子是滑杆值，直边只差 1px，
//      白盒子边缘本身没有描边；外框是 MMGrowTextView 自己那层的边框，
//      前三版同步的都是别的层，所以框从来没动过。改成把 self.layer 的边框清掉，
//      再在 _backgroundView 层上按新圆角重画一圈（颜色粗细沿用微信原来那圈）。
//      ③ 图片白角——v53 的强制重画理论本身就是错的：位图的角是什么颜色，
//      只取决于画进去的那张预裁图，图把上下文盖满了，重画多少次角还是白的；
//      而 layoutContentView 里藏/清的白底视图，微信排版/状态刷新（updateStatus，
//      发图完成时跑一次）会在它之后恢复，这正是发出去的图片露白的原因。
//      改成两层：中和抽成 helper，layoutContentView / layoutSubviews /
//      updateStatus 三处都调（跑得比微信晚，就盖不掉）；再用未遮罩的原缩略图
//      thumbImage 按滑杆半径重裁一张气泡图（圆角 r + 小尾巴），白无论烤在图里
//      还是背后透出来，都被新图盖掉。m_imageMaskView 还是不要碰。
// v55：图片圆角依旧有白角，而且 v54 把聊天页滑动弄卡了。卡的原因：
//      重裁的缓存要求当前图片必须等于裁好的图才跳过，cell 复用或微信重设图片
//      时当前图变回原图，条件一破就整张重裁；滚动时 cell 不断复用，整张重裁
//      不断跑，就卡了。改成原图和半径没变就不用重裁，微信若把图片重置回原图，
//      直接把裁好的图贴回去即可（只是赋值，不画图）；另外 layoutSubviews
//      那处 hook 也去掉了（滚动时跑得太勤），只留 layoutContentView 和
//      updateStatus。白角若还在，下一步单独探 m_imageMaskView。
// v56：消息图片圆角整项删了——白角四版都没修好（v52 清底色、v53 强制重画、
//      v54 重裁 + 中和、v55 修缓存），还把聊天页滑动拖卡了。按用户要求，
//      图片圆角相关的代码全删：ImageMessageCellView 的 hook（layoutContentView /
//      updateStatus）、三个 helper（中和、重裁、气泡裁剪）、ReuseImageCornerRadius、
//      设置页里那行滑杆（聊天页面组只剩表情包圆角和输入框圆角两行）、
//      ImageMessageViewModel / isSender / viewModel / updateStatus 的声明。
//      表情包圆角和输入框圆角不动（它们不卡、没白角）；其他功能一律不动。
// v57：输入框右边圆角被麦克风的白底挡住了——麦克风是 MMGrowTextView 里的
//      听写图标（MMGrowDictationIconView，_dictationIcon），它后面有一块白色
//      “文字遮罩”（_textMaskView + _maskImageView），本意是挡住图标下面的
//      输入文字，实际上盖到了输入框右边圆角上，圆角被遮成直角。听写图标只在
//      输入框为空时才显示（有字就自动藏），所以遮罩那层本来就是多余的。
//      新 helper ReuseClearDictationIconBackground 把图标自身底色、遮罩底色
//      清掉、遮罩图清掉（图标本身在父类里，不受影响）；在图标自己的排版
//      后清（updateMask 会重设遮罩），输入框排版时也再清一次。
// v62：搜索框那圈黑框就是 v54 在 MMGrowTextView 背景图层上重画的边框，
//      它会跟着输入框圆角滑杆变。聊天输入框才画这圈，搜索框里不画。
//      v41 理解错了（以为是弹窗暗，给卡片加了底色托亮；卡片本身是亮的，
//      截图里看得出来）。真正变暗的是全屏那层黑色遮罩：原来黑色 0.4，
//      浅色下白底直接被压成灰。改成跟随模式——浅色下只用 0.2
//      （轻微压暗、突出弹窗即可），深色下保持 0.4；切模式时再调一遍。
//      v41 加的那层卡片底色留着（卡片在浅色下本来就该亮着）。
// v75：小丑改消息弹窗换成 iOS 26+ 液态玻璃样式（UIGlassEffect 卡片、胶囊玻璃按钮、
//      填充式输入框），透明度滑杆改管玻璃着色浓度；iOS 26 以下保持 v42 样式。
// 方案：Theos + Logos，越狱机安装 .deb / dylib
// v10：按 8.0.80 完整头文件（本地 8.0.80/Main/WeChat/）重写核心逻辑。
//      头文件是 8.0.80 的，真机是 8.0.79，方法名已用真机诊断交叉验证过，
//      关键入口（operationMenuItems / getCurrentMessageWrap / textToCopy /
//      switchCellForSel）以运行时 respondsToSelector 兜底，不会因版本差一级就崩。

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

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

// 小丑编辑页（v37）：系统 UIAlertController 只支持单行 UITextField，
// 长文本只能一直往右滚、不会换行；要换行必须用多行 UITextView，
// 就得用自定义页。v35 的自定义页被用户说样式不对（太宽了，300pt），
// 这次按系统弹窗的尺寸重做：卡片宽 270pt（跟系统弹窗一样）、
// 圆角 13、标题/说明/按钮的排布都照系统弹窗来；
// 输入框是多行 UITextView（3 行高），内容到一定长度自动换行；
// 键盘监听保留（键盘弹起时卡片上移，保存按钮留在键盘上面）。
// v39：输入框右下角加一键删除（x）按钮（跟系统输入框的清除按钮一样），
// 有内容时显示、没内容时隐藏，点一下清空；
// 弹窗背景透明度可调（磨砂透明），内容不再加到玻璃的 contentView 里，
// 而是直接加到卡片上，这样调玻璃透明度时文字按钮不受影响。
@interface ReuseClownEditViewController : UIViewController <UITextViewDelegate>
@property (nonatomic, strong) CMessageWrap *clownWrap;
@property (nonatomic, copy) NSString *clownCurrentText;
@property (nonatomic, strong) id clownRichView;
@property (nonatomic, strong) UITextView *clownTextView;
@property (nonatomic, strong) UIButton *clownClearButton;
@property (nonatomic, strong) UIView *clownCardView;
@property (nonatomic, assign) CGFloat clownCardOriginalY;
@end

// 平滑光标管理器（v35，SmoothCursor 风格）：
// 系统光标是瞬间跳过去的，这里藏起系统光标，自己画一个细竖条当光标，
// 光标位置变了就用 UIView 动画平滑滑过去，再让它像系统光标一样闪烁。
// 挂在输入框（UITextView）上，输入框销毁时管理器跟着销毁，自动取消监听。
// v44：泛化到所有打字窗口——inputView 可以是 UITextView 也可以是 UITextField，
// 两个都是 UIView 且都遵守 UITextInput（有 selectedTextRange / caretRectForPosition:），
// 所以光标逻辑不用改，只要类型放宽、通知两种都监听。
@interface ReuseSmoothCursorManager : NSObject
@property (nonatomic, weak) UIView<UITextInput> *inputView;
@property (nonatomic, strong) UIView *caretView;
@property (nonatomic, strong) UIColor *origTintColor;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, strong) NSTimer *blinkResumeTimer;
- (instancetype)initWithInputView:(UIView<UITextInput> *)input;
- (void)start;
- (void)stop;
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

// 插件版本号（设置页入口右侧和二级页头部共用，升级时只改这里）。
static NSString * const kReusePluginVersion = @"0.0-7";   // 版本：主.次-补丁，补丁到 9 后次版本+1（拖动排序几版都在修同一个问题，用户要求改回 0.0-4）

// 前置声明：开关状态函数定义在文件后半段，hook 里先用到。
static BOOL ReuseSwitchEnabled(void);
static BOOL ReusePlusLongPressEnabled(void);
static BOOL ReusePlusSwipeClearEnabled(void);
static BOOL ReuseClownEnabled(void);
static BOOL ReuseAntiRecallEnabled(void);
static BOOL ReuseMsgSortEnabled(void);
static BOOL ReuseHideScreenshotForwardEnabled(void);
static BOOL ReuseHideGroupOrigNameEnabled(void);
static BOOL ReuseRoundAvatarEnabled(void);
static CGFloat ReuseAvatarCornerRadius(void);
static BOOL ReuseQuoteLocateEnabled(void);
static BOOL ReuseChatSearchButtonEnabled(void);
static BOOL ReuseInputSwipeEnabled(void);
static BOOL ReuseEdgeBackEnabled(void);
static BOOL ReuseNoSeparatorEnabled(void);
static NSString *ReuseSwitchStatesString(void);
// r26：新开关（都默认关）
static BOOL ReuseNoteNativeEnabled(void);        // 笔记原生显示 WeChatReuseSearchNoteNative（tag 54）
static BOOL ReuseNewMsgPillGlassEnabled(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseNewMsgPillGlass"]; }   // 新消息提示玻璃（tag 55）
static BOOL ReuseEdgeBackNativeEnabled(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseEdgeBackNative"]; }    // 边缘返回用系统过渡（tag 56）
static void ReusePillCandLog(UIViewController *vc);
static BOOL ReuseQuoteRoundEnabled(void);
static BOOL ReuseRoundBubbleEnabled(void);
static BOOL ReuseQuoteReturnToAnchor(void);
static void ReuseHideHairlinesIn(UIView *root, int depth);
static NSString *ReuseSwipeActionName(BOOL left);
static void ReuseDiagLog(NSString *line);
static void ReuseShowToast(NSString *text);
static long long ReuseWrapSvrId(id w);
static CMessageWrap *ReuseWrapForCellView(UIView *cellView);
static void ReuseApplyCellExtras(UIView *cellView);
static void ReuseQuoteTapWillJump(UIView *cellView);
static void ReuseQuoteLocate(UIView *cellView);
static void ReuseInstallChatSearchButton(UIViewController *vc);
static void ReuseHideNavSubtitle(UIViewController *vc);
static void ReuseAntiRecallRefreshVisibleLabels(void);
static CGFloat ReuseAntiRecallLabelFontSize(void);
static CGFloat ReuseAntiRecallLabelWeight(void);
static NSArray<NSString *> *ReuseAntiRecallLabelColorNames(void);
static NSString *ReuseAntiRecallLabelColorName(void);
static UIColor *ReuseAntiRecallLabelColor(void);
static CGFloat ReuseClownPopupOpacity(void);
static CGFloat ReuseMenuCornerRadius(void);
static CGFloat ReuseMenuBgLightAlpha(void);
static CGFloat ReuseMenuBgDarkAlpha(void);
static NSArray<NSString *> *ReuseMenuBgColorNames(void);
static UIColor *ReuseMenuBgColorForName(NSString *name);
static NSString *ReuseMenuBgColorName(void);
static UIColor *ReuseMenuBgColor(void);
static BOOL ReuseSmoothCursorEnabled(void);
static CGFloat ReuseCursorPollInterval(void);
static CGFloat ReuseCursorAnimDuration(void);
static CGFloat ReuseCursorWidth(void);
static CGFloat ReuseCursorBlinkInterval(void);
// v51：置顶折叠阈值、表情包圆角、输入框圆角。
static long long ReuseFoldTopCount(void);
static CGFloat ReuseEmoticonCornerRadius(void);
static CGFloat ReuseInputBoxCornerRadius(void);
static void ReuseSetupSmoothCursorFromToolView(id toolView);
static UITextView *ReuseFindChatInputTextView(void);
static void ReuseSmoothCursorSetup(UITextView *tv);
// v44：通用装光标——任何能打字的 UITextView / UITextField 都能装；
// 注册表用来在开关关闭时一次性拆掉所有窗口的光标。
static void ReuseSmoothCursorSetupForInputView(UIView *view);
static void ReuseSmoothCursorTeardownAll(void);
static char kReuseSmoothCursorManagerKey;
static NSString *gReuseMenuDiag = nil;   // 最近一次长按菜单的几何信息，诊断里带上
static CGRect gReuseMenuTargetWin = {{0, 0}, {0, 0}};   // 长按目标在窗口里的位置，菜单贴多近按它算
static NSTimeInterval gReuseMenuTargetAt = 0;
static CGFloat gReuseMenuShiftApplied = 0;   // 这次菜单已经挪了多少（挪 frame 不用 transform，不然第二排按钮点不到）
static char kReuseMenuGlassKey;
static char kReuseMenuTintKey;
// v52：菜单现场图标真正的显示色（从第一个菜单项的图标 tint 读到，
// 见 ReuseStyleMenuContentView）；复用/小丑图标用它来染，跟别的图标一样亮。
static UIColor *gReuseMenuIconColor;
static NSSet *ReuseHiddenMenuTitles(void);
static NSString *ReuseHiddenMenuSummary(void);
static BOOL ReuseViewHasLabelText(UIView *view, NSString *text);

// ---------- 工具 ----------


// 从任意对象上用多个 key 尝试取 CMessageWrap（深度优先，最多 4 层，
// 8.0.79 的路径是 cell -> m_cellView -> ... -> wrap；已用 seen 集防环）。
static CMessageWrap *ReuseWrapFromObjectDepth(id obj, int depth, NSMutableSet *seen) {
    if (!obj || depth < 0) return nil;
    if ([obj isKindOfClass:%c(CMessageWrap)]) return (CMessageWrap *)obj;
    if (depth == 0) return nil;
    if ([obj isKindOfClass:[NSString class]] || [obj isKindOfClass:[NSNumber class]] ||
        [obj isKindOfClass:[NSData class]] || [obj isKindOfClass:[NSArray class]] ||
        [obj isKindOfClass:[NSDictionary class]] || [obj isKindOfClass:[NSDate class]]) return nil;
    NSValue *ptr = [NSValue valueWithPointer:(__bridge const void *)obj];
    if ([seen containsObject:ptr]) return nil;
    [seen addObject:ptr];
    NSArray *keys = @[@"m_messageWrap", @"m_msgWrap", @"messageWrap", @"msgWrap",
                      @"m_oMessageWrap", @"m_message", @"message",
                      @"m_cellView", @"cellView", @"m_oCellView",
                      @"m_data", @"data", @"m_oMsg", @"m_msgData", @"m_cellData",
                      @"m_messageData", @"m_oMessage", @"m_msg", @"m_oMsgWrap"];
    for (NSString *key in keys) {
        id v = nil;
        @try { v = [obj valueForKey:key]; } @catch (__unused NSException *e) {}
        if (!v || v == obj) continue;
        CMessageWrap *w = ReuseWrapFromObjectDepth(v, depth - 1, seen);
        if (w) return w;
    }
    return nil;
}

static CMessageWrap *ReuseWrapFromObject(id obj) {
    return ReuseWrapFromObjectDepth(obj, 4, [NSMutableSet set]);
}

// 从一条消息里取可复用的文本
// 从一段 XML/appmsg 里抠出第一个 <tag>...</tag> 的纯文字（支持 CDATA）。
static NSString *ReuseXMLFirstTag(NSString *xml, NSString *tag) {
    if (!xml.length || !tag.length) return nil;
    NSString *open = [NSString stringWithFormat:@"<%@>", tag];
    NSRange r = [xml rangeOfString:open];
    if (r.location == NSNotFound) {
        open = [NSString stringWithFormat:@"<%@ ", tag];   // 带属性的开标签
        NSRange ra = [xml rangeOfString:open];
        if (ra.location == NSNotFound) return nil;
        NSRange gt = [xml rangeOfString:@">" options:0 range:NSMakeRange(ra.location, xml.length - ra.location)];
        if (gt.location == NSNotFound) return nil;
        r = NSMakeRange(ra.location, gt.location + 1 - ra.location);
    }
    NSString *rest = [xml substringFromIndex:r.location + r.length];
    NSRange close = [rest rangeOfString:[NSString stringWithFormat:@"</%@>", tag]];
    NSString *inner = close.location == NSNotFound ? rest : [rest substringToIndex:close.location];
    inner = [inner stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([inner hasPrefix:@"<![CDATA["] ) {
        inner = [inner substringFromIndex:9];
        NSRange e = [inner rangeOfString:@"]]>"];
        if (e.location != NSNotFound) inner = [inner substringToIndex:e.location];
    }
    return inner.length ? inner : nil;
}

// 复用取文本：文本消息直接给内容；引用/链接这类 appmsg 内容其实是一段 XML，
// 直接填进输入框是乱码，所以这里抽 <title>（引用消息的正文就在这里）。
static NSString *ReuseTextFromWrap(CMessageWrap *wrap) {
    if (!wrap) return nil;
    NSString *text = nil;
    @try { text = wrap.m_nsContent; } @catch (__unused NSException *e) {}
    if (!text.length) {
        @try { text = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    }
    if (!text.length) return text;
    // 是 appmsg XML 时抽正文；群消息会带「wxid:\n<xml>」前缀，一并剥掉。
    NSString *probe = text;
    NSRange nl = [probe rangeOfString:@"\n"];
    if (nl.location != NSNotFound && nl.location < 60 && [[probe substringFromIndex:nl.location + 1] hasPrefix:@"<"])
        probe = [probe substringFromIndex:nl.location + 1];
    if ([probe hasPrefix:@"<"] && ([probe containsString:@"<appmsg"] || [probe containsString:@"<msg"] || [probe containsString:@"<refermsg"])) {
        NSString *title = ReuseXMLFirstTag(probe, @"title");
        if (title.length) return title;
        NSString *des = ReuseXMLFirstTag(probe, @"des");
        if (des.length) return des;
    }
    return text;
}

// v10 头文件正路：从消息 cellView 上取文本。
// 顺序：getCurrentMessageWrap -> m_nsContent（图片/语音/表情包这里是空，
// 自然就不显示「复用」）-> cellView.getTextString -> RichTextView.textToCopy
// （「复制」用的就是它）-> getTextString -> getContent。
static NSString *ReuseTextFromCellView(id cellView) {
    if (!cellView) return nil;
    if ([cellView respondsToSelector:@selector(getCurrentMessageWrap)]) {
        CMessageWrap *wrap = nil;
        @try { wrap = [cellView getCurrentMessageWrap]; } @catch (__unused NSException *e) {}
        NSString *t = ReuseTextFromWrap(wrap);
        unsigned int type = 0;
        @try { type = wrap.m_uiMessageType; } @catch (__unused NSException *e) {}
        if (t.length) return t;
        (void)type;
    }
    if ([cellView respondsToSelector:@selector(getTextString)]) {
        NSString *s = nil;
        @try { s = [(TextMessageCellView *)cellView getTextString]; } @catch (__unused NSException *e) {}
        if ([s isKindOfClass:[NSString class]] && s.length) return s;
    }
    id rich = nil;
    @try { rich = [cellView valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {}
    if (!rich && [cellView respondsToSelector:@selector(getRichTextView)]) {
        @try { rich = [(TextMessageCellView *)cellView getRichTextView]; } @catch (__unused NSException *e) {}
    }
    if (rich) {
        if ([rich respondsToSelector:@selector(textToCopy)]) {
            NSString *s = nil;
            @try { s = [(RichTextView *)rich textToCopy]; } @catch (__unused NSException *e) {}
            if ([s isKindOfClass:[NSString class]] && s.length) return s;
        }
        if ([rich respondsToSelector:@selector(getTextString)]) {
            NSString *s = nil;
            @try { s = [(RichTextView *)rich getTextString]; } @catch (__unused NSException *e) {}
            if ([s isKindOfClass:[NSString class]] && s.length) return s;
        }
        if ([rich respondsToSelector:@selector(getContent)]) {
            NSString *s = nil;
            @try { s = [(RichTextView *)rich getContent]; } @catch (__unused NSException *e) {}
            if ([s isKindOfClass:[NSString class]] && s.length) return s;
        }
    }
    return nil;
}

// 前向声明：下面的 helper 用到后面才定义的诊断日志、VC 查找和待填文本。
static void ReuseHookLog(NSString *msg);
static UIViewController *ReuseFindVC(UIViewController *vc, NSString *clsName);
static NSString *gReusePendingText = nil;
static CMessageWrap *gReuseClownWrap = nil;

// 关菜单：头文件正路是 MMMenuController 单例 setMenuVisible:NO，
// 再兜底把 MMMenuWindow 藏起来。
// v11：v10 只调 setMenuVisible:animated: 就 return，菜单没关掉；
// 现在三路都走一遍（animated 版 + 属性版 + 直接藏窗口），每步都记日志。
static void ReuseHideMenu(void) {
    @try {
        id mc = [%c(MMMenuController) sharedMenuController];
        BOOL visible = NO;
        @try { if ([mc respondsToSelector:@selector(isMenuVisible)]) visible = [mc isMenuVisible]; } @catch (__unused NSException *e) {}
        ReuseHookLog([NSString stringWithFormat:@"hideMenu: mc=%@ visible=%d", mc ? NSStringFromClass([mc class]) : @"(nil)", visible]);
        if (mc) {
            if ([mc respondsToSelector:@selector(setMenuVisible:animated:)]) {
                [mc setMenuVisible:NO animated:YES];
                ReuseHookLog(@"hideMenu: setMenuVisible:animated: called");
            }
            if ([mc respondsToSelector:@selector(setMenuVisible:)]) {
                [mc setMenuVisible:NO];
                ReuseHookLog(@"hideMenu: setMenuVisible: called");
            }
        }
    } @catch (__unused NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"hideMenu EXCEPTION: %@", e]);
    }
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if ([NSStringFromClass([w class]) isEqualToString:@"MMMenuWindow"]) {
                w.hidden = YES;
                ReuseHookLog(@"hideMenu: MMMenuWindow hidden");
            }
        }
    }
}

// 递归找输入框：聊天页底部那个 UITextView
// 不依赖 MMInputView 的具体名字，只认「在屏幕下半区、且是当前聊天 VC 里的 UITextView」
static UITextView *ReuseFindTextViewInView(UIView *view) {
    if ([view isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)view;
        // 输入框一般可编辑、不是消息气泡里的只读文本
        if (tv.editable) return tv;
    }
    for (UIView *sub in view.subviews) {
        UITextView *found = ReuseFindTextViewInView(sub);
        if (found) return found;
    }
    return nil;
}

static UITextView *ReuseFindInputTextView(UIViewController *vc) {
    if (!vc) return nil;
    // 1) 先试 KVC：m_inputView -> m_textView / textView
    @try {
        id inputView = [vc valueForKey:@"m_inputView"];
        if (!inputView) inputView = [vc valueForKey:@"inputView"];
        if (inputView) {
            id tv = nil;
            @try { tv = [inputView valueForKey:@"m_textView"]; } @catch (__unused NSException *e) {}
            if (!tv) { @try { tv = [inputView valueForKey:@"textView"]; } @catch (__unused NSException *e) {} }
            if ([tv isKindOfClass:[UITextView class]]) return tv;
            if ([inputView isKindOfClass:[UIView class]])
                return ReuseFindTextViewInView((UIView *)inputView);
        }
    } @catch (__unused NSException *e) {}
    // 2) 兜底：遍历整个 VC.view，取最靠下的可编辑 UITextView
    return ReuseFindTextViewInView(vc.view);
}

// 全窗口找最靠下的可编辑 UITextView（聊天输入框一般在屏幕最底部）
static void ReuseFindLowestEditableTextViewInView(UIView *view, UITextView **best, CGFloat *bestY) {
    if (!view) return;
    if ([view isKindOfClass:[UITextView class]] && ((UITextView *)view).editable) {
        CGFloat y = CGRectGetMaxY([view convertRect:view.bounds toView:nil]);
        if (y > *bestY) { *bestY = y; *best = (UITextView *)view; }
    }
    for (UIView *sub in view.subviews) ReuseFindLowestEditableTextViewInView(sub, best, bestY);
}

// 把文本填入输入框，光标移到末尾，弹出键盘，不发送
// v11：v10 用顶层 VC 拿到的只是 StatusBarMonitorNavigationController，
// 里面找不到输入框，文本被悄悄送进了剪贴板。现在先用 ReuseFindVC 直找聊天 VC，
// 找不到再全窗口找最靠下的可编辑 UITextView，每步都记日志。
static void ReuseFillInputBox(NSString *text) {
    if (!text.length) return;
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    UITextView *tv = nil;
    if (chatVC) tv = ReuseFindInputTextView(chatVC);
    if (!tv) {
        CGFloat bestY = -1;
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if ([NSStringFromClass([w class]) isEqualToString:@"MMMenuWindow"]) continue;
                ReuseFindLowestEditableTextViewInView(w, &tv, &bestY);
            }
        }
    }
    ReuseHookLog([NSString stringWithFormat:@"fill: chatVC=%@ tv=%@", chatVC ? NSStringFromClass([chatVC class]) : @"(nil)", tv ? NSStringFromClass([tv class]) : @"(nil)"]);
    if (!tv) {
        // 实在找不到输入框时，退而求其次：复制到剪贴板并提示
        [UIPasteboard generalPasteboard].string = text;
        ReuseHookLog(@"fill: NO textView, copied to pasteboard");
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        tv.text = text;
        [tv becomeFirstResponder];
        tv.selectedRange = NSMakeRange(text.length, 0);
        // 让微信内部监听到文本变化（否则发送按钮可能还是灰的）
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification object:tv];
        // 部分版本输入框用 UITextViewDelegate 做联动，再手动调一次
        if ([tv.delegate respondsToSelector:@selector(textViewDidChange:)]) {
            [tv.delegate textViewDidChange:tv];
        }
        [tv setNeedsLayout];
        ReuseHookLog([NSString stringWithFormat:@"fill: done len=%lu", (unsigned long)text.length]);
    });
}

// 左滑「+」清空输入框：把输入栏文本置空，走 fill 那套联动
// （发 UITextViewTextDidChangeNotification + 调 delegate 的 textViewDidChange:，
// 这样发送按钮变灰、占位文字回来）；只清文本，不动回复/草稿，不弹键盘。
// v22 教训：MMGrowTextView 不是 UITextView（它是 MMUIView，里面包着一个
// MMTextView）。v21 直接拿它当 UITextView 用，isKindOfClass 拦住了，什么都没做。
// 正路是钻到里面那个真正的 MMTextView 再置空；同时调 growView 自己的 setText:
// （头文件里有），让它内部状态也清掉。
static void ReuseClearInputBoxFromToolView(id toolView) {
    if (!toolView) return;
    id growView = nil;
    @try { if ([toolView respondsToSelector:@selector(textView)]) growView = [toolView textView]; } @catch (__unused NSException *e) {}
    if (!growView) { @try { if ([toolView respondsToSelector:@selector(getGrowTextView)]) growView = [toolView getGrowTextView]; } @catch (__unused NSException *e) {} }
    if (!growView) { @try { growView = [toolView valueForKey:@"_textView"]; } @catch (__unused NSException *e) {} }
    if (!growView) return;
    UITextView *tv = nil;
    @try { id inner = [growView valueForKey:@"_textView"]; if ([inner isKindOfClass:[UITextView class]]) tv = inner; } @catch (__unused NSException *e) {}
    if (!tv && [growView isKindOfClass:[UIView class]]) tv = ReuseFindTextViewInView((UIView *)growView);
    if (!tv) {
        // 实在找不到里面的 textView，就只调 growView 自己的 setText: 尽力清掉。
        @try { if ([growView respondsToSelector:@selector(setText:)]) [growView setText:@""]; } @catch (__unused NSException *e) {}
        return;
    }
    if (!tv.text.length) return;
    @try { if ([growView respondsToSelector:@selector(setText:)]) [growView setText:@""]; } @catch (__unused NSException *e) {}
    dispatch_async(dispatch_get_main_queue(), ^{
        tv.text = @"";
        tv.selectedRange = NSMakeRange(0, 0);
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification object:tv];
        if ([tv.delegate respondsToSelector:@selector(textViewDidChange:)]) {
            [tv.delegate textViewDidChange:tv];
        }
        [tv setNeedsLayout];
        ReuseHookLog(@"clear: done");
    });
}

// 诊断已移除（v14 正式版）：不再弹提示、不写剪贴板、不定时扫描。
// ReuseHookLog 保留为空操作，功能代码里的记日志调用不用动。
static void ReuseHookLog(NSString *msg) { (void)msg; }

static UIViewController *ReuseFindVC(UIViewController *vc, NSString *clsName) {
    if (!vc) return nil;
    if ([NSStringFromClass([vc class]) isEqualToString:clsName]) return vc;
    for (UIViewController *child in vc.childViewControllers) {
        UIViewController *f = ReuseFindVC(child, clsName);
        if (f) return f;
    }
    if (vc.presentedViewController) {
        UIViewController *f = ReuseFindVC(vc.presentedViewController, clsName);
        if (f) return f;
    }
    if ([vc isKindOfClass:[UINavigationController class]]) {
        for (UIViewController *c in ((UINavigationController *)vc).viewControllers) {
            UIViewController *f = ReuseFindVC(c, clsName);
            if (f) return f;
        }
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        for (UIViewController *c in ((UITabBarController *)vc).viewControllers) {
            UIViewController *f = ReuseFindVC(c, clsName);
            if (f) return f;
        }
    }
    return nil;
}

static UITableView *ReuseFindTableView(UIView *view) {
    if (!view) return nil;
    if ([view isKindOfClass:[UITableView class]]) return (UITableView *)view;
    for (UIView *sub in view.subviews) {
        UITableView *f = ReuseFindTableView(sub);
        if (f) return f;
    }
    return nil;
}

// v8：dump 聊天 VC 各层父类的成员，只记数组（消息列表）和 CMessageWrap，
// 用来找消息数组、验证 indexPath.row 能不能直接对应到 wrap。
// 菜单弹出那一刻现算长按的文本：聊天页 tableView 里离菜单框最近的有文本 cell。
// 菜单弹出那一刻现算长按的文本：先看高亮 cell（长按的那条）的
// getCurrentMessageWrap.m_nsContent，再翻 RichTextView；
// 再不行就按离菜单框最近的有文本 cell 取。
static NSString *ReuseCurrentLongPressedText(void) {
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    UITableView *tv = ReuseFindTableView(chatVC.view);
    if (!tv) return nil;
    CGRect menuFrame = CGRectZero;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if ([NSStringFromClass([w class]) isEqualToString:@"MMMenuWindow"]) {
                menuFrame = w.frame;
                @try {
                    NSValue *mf = [w valueForKey:@"menuFrame"];
                    if ([mf isKindOfClass:[NSValue class]]) menuFrame = [mf CGRectValue];
                } @catch (__unused NSException *e) {}
            }
        }
    }
    NSString *bestText = nil;
    CGFloat bestScore = CGFLOAT_MAX;
    for (UITableViewCell *cell in tv.visibleCells) {
        NSString *text = ReuseTextFromWrap(ReuseWrapFromObject(cell));
        if (!text.length) continue;
        CGRect r = [cell convertRect:cell.bounds toView:nil];
        CGFloat score = fabs(CGRectGetMidY(r) - CGRectGetMidY(menuFrame));
        if (cell.isSelected || cell.isHighlighted) score -= 10000;
        if (score < bestScore) { bestScore = score; bestText = text; }
    }
    if (!bestText.length) {
        UITableViewCell *hlCell = nil;
        for (UITableViewCell *cell in tv.visibleCells) { if (cell.isHighlighted) { hlCell = cell; break; } }
        if (hlCell) {
            id cellView = nil;
            @try { cellView = [hlCell valueForKey:@"m_cellView"]; } @catch (__unused NSException *e) {}
            NSString *hdrText = ReuseTextFromCellView(cellView);
            if (hdrText.length) {
                bestText = hdrText;
                bestScore = -20000;
            }
            id rich = nil;
            if (!bestText.length && cellView) { @try { rich = [cellView valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {} }
            if (rich) {
                NSArray *textKeys = @[@"text", @"attributedText", @"string", @"m_nsText", @"m_text", @"plainText", @"content", @"m_attributedText"];
                for (NSString *k in textKeys) {
                    @try {
                        id v = [rich valueForKey:k];
                        NSString *s = nil;
                        if ([v isKindOfClass:[NSString class]]) s = v;
                        else if ([v isKindOfClass:[NSAttributedString class]]) s = [(NSAttributedString *)v string];
                        if (s.length) { bestText = s; bestScore = -20000; break; }
                    } @catch (__unused NSException *e) {}
                }
                if (!bestText.length && [rich respondsToSelector:@selector(getTextString)]) {
                    NSString *s = [(RichTextView *)rich getTextString];
                    if (s.length) { bestText = s; bestScore = -20000; }
                }
                if (!bestText.length) {
                    NSArray *styles = nil;
                    @try { styles = [rich valueForKey:@"_arrStyles"]; } @catch (__unused NSException *e) {}
                    if ([styles isKindOfClass:[NSArray class]]) {
                        NSMutableString *joined = [NSMutableString string];
                        for (id st in styles) {
                            NSString *s = nil;
                            for (NSString *k in @[@"text", @"m_nsText", @"string", @"content"]) {
                                @try {
                                    id v = [st valueForKey:k];
                                    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) { s = v; break; }
                                } @catch (__unused NSException *e) {}
                            }
                            if (s.length) [joined appendString:s];
                        }
                        if (joined.length) { bestText = joined; bestScore = -20000; }
                    }
                }
                if (!bestText.length && [rich isKindOfClass:[UIView class]]) {
                    for (UIView *sub in [(UIView *)rich subviews]) {
                        if ([sub isKindOfClass:[UILabel class]]) {
                            NSString *s = ((UILabel *)sub).text;
                            if (s.length) { bestText = s; bestScore = -20000; break; }
                        }
                    }
                }
            }
        }
    }
    return bestText;
}

// ---------- 小丑改消息：取长按消息的 wrap、刷新聊天表、弹编辑框 ----------
// 取长按消息的 wrap（跟 ReuseCurrentLongPressedText 同一路找 cell，
// 先认高亮 cell，再按离菜单框最近的取），给小丑编辑用。
static CMessageWrap *ReuseCurrentLongPressedWrap(void) {
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    UITableView *tv = ReuseFindTableView(chatVC.view);
    if (!tv) return nil;
    for (UITableViewCell *cell in tv.visibleCells) {
        if (!cell.isHighlighted) continue;
        CMessageWrap *w = ReuseWrapFromObject(cell);
        if (w) return w;
        id cellView = nil;
        @try { cellView = [cell valueForKey:@"m_cellView"]; } @catch (__unused NSException *e) {}
        if (cellView && [cellView respondsToSelector:@selector(getCurrentMessageWrap)]) {
            @try { w = [cellView getCurrentMessageWrap]; } @catch (__unused NSException *e) {}
            if (w) return w;
        }
    }
    CGRect menuFrame = CGRectZero;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if ([NSStringFromClass([w class]) isEqualToString:@"MMMenuWindow"]) {
                menuFrame = w.frame;
                @try {
                    NSValue *mf = [w valueForKey:@"menuFrame"];
                    if ([mf isKindOfClass:[NSValue class]]) menuFrame = [mf CGRectValue];
                } @catch (__unused NSException *e) {}
            }
        }
    }
    CMessageWrap *best = nil;
    CGFloat bestScore = CGFLOAT_MAX;
    for (UITableViewCell *cell in tv.visibleCells) {
        CMessageWrap *w = ReuseWrapFromObject(cell);
        if (!w) continue;
        CGRect r = [cell convertRect:cell.bounds toView:nil];
        CGFloat score = fabs(CGRectGetMidY(r) - CGRectGetMidY(menuFrame));
        if (score < bestScore) { bestScore = score; best = w; }
    }
    return best;
}

// 取最顶层 VC（弹编辑框用）。
static UIViewController *ReuseTopmostViewController(void) {
    UIWindow *keyWindow = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) { keyWindow = w; break; }
        }
        if (keyWindow) break;
    }
    UIViewController *vc = keyWindow ? keyWindow.rootViewController : nil;
    while (vc && vc.presentedViewController) vc = vc.presentedViewController;
    if ([vc isKindOfClass:[UINavigationController class]]) vc = ((UINavigationController *)vc).topViewController;
    return vc;
}

// 找当前高亮（被长按）的那条消息的 cell。
static UITableViewCell *ReuseHighlightedMessageCell(void) {
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    UITableView *tv = ReuseFindTableView(chatVC.view);
    if (!tv) return nil;
    for (UITableViewCell *cell in tv.visibleCells) {
        if (cell.isHighlighted) return cell;
    }
    return nil;
}

// 在 view 层级里递归找 RichTextView（getRichTextView / KVC 都拿不到时兜底）。
// 认两样：类名就是 RichTextView，或同时会 setContent: + forceDisplayInSync
// （异步富文本 view 的特征组合，普通 label 不会同时有这两个）。
static id ReuseFindRichTextViewInView(UIView *view) {
    if (!view) return nil;
    Class richClass = NSClassFromString(@"RichTextView");
    if (richClass && [view isKindOfClass:richClass]) return view;
    if ([view respondsToSelector:@selector(setContent:)] && [view respondsToSelector:@selector(forceDisplayInSync)]) return view;
    for (UIView *sub in view.subviews) {
        id found = ReuseFindRichTextViewInView(sub);
        if (found) return found;
    }
    return nil;
}

// v52：输入框内阴影（MMInputTextViewInnerShadowView，在 drawRect 里按自己的
// 圆角画内阴影）可能嵌在里面的 MMTextView 里，不递归扫子树找不到；
// setter 也未必触发重画，找到后补 setNeedsDisplay 强制按新圆角重画。
// 定义在 tools 区，MMGrowTextView 的 hook 在文件末尾才用到，不用前置声明。
static void ReuseSyncInputInnerShadow(UIView *view, CGFloat r) {
    if (!view) return;
    Class shadowCls = %c(MMInputTextViewInnerShadowView);
    if (shadowCls && [view isKindOfClass:shadowCls]) {
        if ([view respondsToSelector:@selector(setInnerShadowCornerRadius:)]) {
            [(MMInputTextViewInnerShadowView *)view setInnerShadowCornerRadius:(double)r];
            [view setNeedsDisplay];
        }
        return;
    }
    for (UIView *sub in view.subviews) ReuseSyncInputInnerShadow(sub, r);
}

// v57：麦克风（听写图标）后面的白色遮罩盖住了输入框右边圆角——
// 麦克风是 MMGrowTextView 里的听写图标（MMGrowDictationIconView，
// _dictationIcon），它后面有一块白色“文字遮罩”（_textMaskView +
// _maskImageView），本意是挡住图标下面的输入文字，实际上盖到了
// 输入框右边圆角上，圆角被遮成直角。听写图标只在输入框为空时才显示
// （有字就自动藏），所以遮罩那层本来就是多余的——没字可挡。
// 清法：图标自身底色清掉；_textMaskView 底色清掉；_maskImageView 的图
// 清掉（它不是麦克风图标本身，图标在父类 MMDictationIconView 里，
// 清它不影响麦克风显示）。定义在 tools 区，跟上面那个 helper 一样，
// MMGrowTextView 的 hook 在文件末尾才用到，不用前置声明。
static void ReuseClearDictationIconBackground(UIView *icon) {
    if (!icon) return;
    @try {
        icon.backgroundColor = [UIColor clearColor];
        UIView *textMaskView = nil;
        @try { textMaskView = [icon valueForKey:@"_textMaskView"]; } @catch (__unused NSException *e) {}
        if (textMaskView) textMaskView.backgroundColor = [UIColor clearColor];
        UIImageView *maskImageView = nil;
        @try { maskImageView = [icon valueForKey:@"_maskImageView"]; } @catch (__unused NSException *e) {}
        if (maskImageView) {
            maskImageView.image = nil;
            maskImageView.backgroundColor = [UIColor clearColor];
        }
    } @catch (__unused NSException *e) {}
}

// 点按那一刻（菜单还开着，cell 还高亮）取被长按消息的 RichTextView。
// v23 教训：保存时再找就晚了——菜单一关、高亮一清，
// v22 那套“保存时找高亮 cell 再改显示”根本找不到 cell，什么都没改。
static id ReuseRichTextViewOfLongPressedMessage(void) {
    UITableViewCell *cell = ReuseHighlightedMessageCell();
    if (!cell) return nil;
    id cellView = nil;
    @try { cellView = [cell valueForKey:@"m_cellView"]; } @catch (__unused NSException *e) {}
    id rich = nil;
    if (cellView && [cellView respondsToSelector:@selector(getRichTextView)]) {
        @try { rich = [cellView getRichTextView]; } @catch (__unused NSException *e) {}
    }
    if (!rich) { @try { rich = [cellView valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {} }
    if (!rich && [cellView isKindOfClass:[UIView class]]) rich = ReuseFindRichTextViewInView((UIView *)cellView);
    return rich;
}

// 保存时找高亮 cell 再改显示（v22 的路；高亮没了就找不到，
// 所以 v23 起主要靠点按时抓住的 RichTextView，这里只当兜底）。
static void ReuseApplyClownTextToVisibleCell(NSString *newText) {
    if (!newText) return;
    id rich = ReuseRichTextViewOfLongPressedMessage();
    if (rich && [rich respondsToSelector:@selector(setContent:)]) {
        @try {
            [rich setContent:newText];
            if ([rich respondsToSelector:@selector(forceDisplayInSync)]) [rich forceDisplayInSync];
            if ([rich isKindOfClass:[UIView class]]) {
                [(UIView *)rich setNeedsLayout];
                [(UIView *)rich setNeedsDisplay];
            }
        } @catch (__unused NSException *e) {}
    }
}

// 直接改 RichTextView 的显示文本。
// setContent: 是头文件里 RichTextView 设文本的正路；改完调 forceDisplayInSync
// 强制同步显示（RichTextView 是异步渲染，光 setContent: + setNeedsDisplay
// 未必重绘——v22~v24 的显示就是这么没改过来的），再要一次 layout/display。
// richView 为空时退回保存时找高亮 cell 那条路（聊胜于无）。
// 用 view model 自己的 sizeForContent:layoutDelegate:outArrStyles:
// 把新文本解析成样式。这是 view model 原生算样式的入口——
// 它算尺寸时要先把文本解析成样式，样式就从 outArrStyles 出来。
// 比 v29/v30 用 RichTextView 的 getParserString: +
// setContent:TargetParserString: + getParsedStyles 那套可靠，
// 那套对纯文本可能悄悄返回旧样式（getParserString: 对纯文本
// 可能返回 nil，解析就被跳过）。只用实例方法，
// 不直接写类名，不会触发链接错（v28 的教训）。
static id ReuseClownStylesForNode(id node, NSString *newText, CGSize *outSize) {
    if (!node || !newText.length) return nil;
    id styles = nil;
    CGSize size = CGSizeZero;
    @try {
        if ([node respondsToSelector:@selector(sizeForContent:layoutDelegate:outArrStyles:)]) {
            size = [node sizeForContent:newText layoutDelegate:node outArrStyles:&styles];
        }
    } @catch (__unused NSException *e) {}
    if (outSize) *outSize = size;
    return styles;
}

static void ReuseSetClownTextOnRichView(id richView, NSString *newText, id node) {
    if (!newText) return;
    if (richView && [richView respondsToSelector:@selector(setContent:)]) {
        @try {
            // 样式优先用新 view model 里 init 时就解析好的（最准），
            // 拿不到再用 sizeForContent 现算。样式+内容一起设给可见的
            // RichTextView，再强制同步显示。光 setContent: 不重解析样式，
            // 纯文本改完还是旧显示。
            id styles = nil;
            if (node && [node respondsToSelector:@selector(contentTextStyles)]) {
                styles = [node contentTextStyles];
            }
            if (!styles) styles = ReuseClownStylesForNode(node, newText, NULL);
            if (styles && [richView respondsToSelector:@selector(setArrStyles:withContent:)]) {
                [richView setArrStyles:styles withContent:newText];
            } else {
                [richView setContent:newText];
            }
            if ([richView respondsToSelector:@selector(forceDisplayInSync)]) [richView forceDisplayInSync];
            if ([richView isKindOfClass:[UIView class]]) {
                [(UIView *)richView setNeedsLayout];
                [(UIView *)richView setNeedsDisplay];
            }
        } @catch (__unused NSException *e) {}
        return;
    }
    ReuseApplyClownTextToVisibleCell(newText);
}

// 取 wrap 的本地消息 ID（每条消息唯一，认消息比认文本稳——
// 文本重复时按文本认会认错/认不到）。
static unsigned int ReuseWrapLocalID(CMessageWrap *wrap) {
    if (!wrap) return 0;
    unsigned int localID = 0;
    @try { if ([wrap respondsToSelector:@selector(m_uiMesLocalID)]) localID = [wrap m_uiMesLocalID]; } @catch (__unused NSException *e) {}
    if (!localID) { @try { localID = [[wrap valueForKey:@"m_uiMesLocalID"] unsignedIntValue]; } @catch (__unused NSException *e) {} }
    return localID;
}

// 轻震一下（加号长按 / 左滑的触觉反馈，v27）。
static void ReuseHapticTick(void) {
    @try {
        UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [gen prepare];
        [gen impactOccurred];
    } @catch (__unused NSException *e) {}
}

// v22：光改 cell 的 wrap 不够——聊天 VC 的 m_arrMessageNodeData 里那份 wrap
// 可能不是同一个对象（reload 按节点数据重新渲染，就会把显示打回旧文本）。
// 所以也在节点数据里找：先按指针认（是同一个对象就不用再写），
// 找不到再按旧文本认——但只有恰好一条节点是旧文本时才写，避免改错重名消息。
static void ReuseUpdateClownWrapInNodeData(CMessageWrap *wrap, NSString *oldText, NSString *newText) {
    if (!wrap || !oldText.length || !newText.length) return;
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return;
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    if (![nodes isKindOfClass:[NSArray class]]) return;
    unsigned int targetLocalID = ReuseWrapLocalID(wrap);
    NSMutableArray *contentMatches = [NSMutableArray array];
    for (id node in nodes) {
        CMessageWrap *w = ReuseWrapFromObject(node);
        if (!w) continue;
        if (w == wrap) return;  // 节点数据就是同一个 wrap，reload 会按新文本渲染
        if (targetLocalID && ReuseWrapLocalID(w) == targetLocalID) {
            @try { [w setValue:newText forKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
            return;
        }
        NSString *t = nil;
        @try { t = w.m_nsContent; } @catch (__unused NSException *e) {}
        if (!t.length) { @try { t = [w valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {} }
        if ([t isEqualToString:oldText]) [contentMatches addObject:w];
    }
    if (contentMatches.count == 1) {
        @try { [contentMatches[0] setValue:newText forKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    }
}

// v31：v29/v30 还是不显示。从头重理后换了一条路——之前一直用
// RichTextView 的 getParserString: + setContent:TargetParserString: +
// getParsedStyles 解析样式，那套对纯文本可能悄悄返回旧样式。
// 现在改用 view model 自己的 sizeForContent:layoutDelegate:outArrStyles:
// 算样式（view model 原生算样式的入口，算尺寸时要先解析文本，
// 样式从 out 参数出来），样式和尺寸一起写回 view model。
// 另外几份缓存（原始样式、排版文本、折叠文本）也按新文本/新样式写一遍。
static void ReuseApplyClownTextToViewModel(id node, NSString *newText) {
    if (!node || !newText.length) return;
    @try { [node setValue:newText forKey:@"m_contentText"]; } @catch (__unused NSException *e) {}
    @try { if ([node respondsToSelector:@selector(resetLayoutCache)]) [node resetLayoutCache]; } @catch (__unused NSException *e) {}
    @try { [node setValue:@0 forKey:@"m_cachedHeight"]; } @catch (__unused NSException *e) {}
    @try { [node setValue:@0 forKey:@"_contentHeight"]; } @catch (__unused NSException *e) {}
    CGSize size = CGSizeZero;
    id styles = ReuseClownStylesForNode(node, newText, &size);
    if (styles) {
        @try { if ([node respondsToSelector:@selector(setContentTextStyles:)]) [node setContentTextStyles:styles]; } @catch (__unused NSException *e) {}
        @try { [node setValue:styles forKey:@"m_contentTextStyles"]; } @catch (__unused NSException *e) {}
        @try { [node setValue:styles forKey:@"_originContentTextStyles"]; } @catch (__unused NSException *e) {}
        @try { [node setValue:styles forKey:@"_originArrStyles"]; } @catch (__unused NSException *e) {}
    }
    if (!CGSizeEqualToSize(size, CGSizeZero)) {
        @try { if ([node respondsToSelector:@selector(setContentTextSize:)]) [node setContentTextSize:size]; } @catch (__unused NSException *e) {}
    }
    @try { [node setValue:newText forKey:@"m_contentPatternText"]; } @catch (__unused NSException *e) {}
    @try { [node setValue:newText forKey:@"_foldContentText"]; } @catch (__unused NSException *e) {}
    @try { if ([node respondsToSelector:@selector(calculateContentTextSize)]) [node calculateContentTextSize]; } @catch (__unused NSException *e) {}
}

// 改 TextMessageViewModel 里缓存的显示文本和样式。
// v26 根因：cell 的显示读的是 view model 缓存的 m_contentText / m_contentTextStyles，
// 不是 wrap 的 m_nsContent。光改 wrap，view model 还是旧文本，reload 也照旧显示。
// 所以改 view model：写 m_contentText（KVC，无 setter），
// 调 resetLayoutCache 清掉缓存的尺寸/样式，再调 calculateContentTextSize
// 按新文本重算尺寸和样式；之后 reload，cell 就按新文本重配。
// 找法：先按 wrap 指针认，再按本地消息 ID 认（每条消息唯一，文本重复也不怕），
// 最后按旧文本认（恰好一条才写）。返回找到并改过的 view model（没找到返回 nil），
// 调用方拿它给可见的 RichTextView 算样式。
static id ReuseUpdateClownViewModel(CMessageWrap *wrap, NSString *oldText, NSString *newText) {
    if (!wrap || !oldText.length || !newText.length) return nil;
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    if (![nodes isKindOfClass:[NSArray class]]) return nil;
    unsigned int targetLocalID = ReuseWrapLocalID(wrap);
    NSMutableArray *contentMatches = [NSMutableArray array];
    for (id node in nodes) {
        CMessageWrap *w = ReuseWrapFromObject(node);
        if (!w) continue;
        if (w == wrap) { ReuseApplyClownTextToViewModel(node, newText); return node; }
        if (targetLocalID && ReuseWrapLocalID(w) == targetLocalID) { ReuseApplyClownTextToViewModel(node, newText); return node; }
        NSString *t = nil;
        @try { if ([node respondsToSelector:@selector(contentText)]) t = [node contentText]; } @catch (__unused NSException *e) {}
        if (!t.length) { @try { t = [node valueForKey:@"m_contentText"]; } @catch (__unused NSException *e) {} }
        if ([t isEqualToString:oldText]) [contentMatches addObject:node];
    }
    if (contentMatches.count == 1) {
        ReuseApplyClownTextToViewModel(contentMatches[0], newText);
        return contentMatches[0];
    }
    return nil;
}

// 用更新过的 wrap 新建一个 view model，把数组里旧的那个换掉。
// v32：之前 v22–v31 都是原地改旧 view model 的缓存（m_contentText、
// 样式、尺寸），再指望它重算——但重算那步对纯中文一直不对，
// 别的偶尔也失效（reload 时机一变就打回旧显示）。
// 新建就绕开这一整套：init 会按新文本把样式/尺寸全部重新解析一遍，
// 中文也一样（消息第一次加载时就是这么解析的，不会错）。
// 工厂方法按 wrap 的类型造对子类（文本消息就是 TextMessageViewModel），
// contact/chatContact 从旧 node 上拿（BaseMessageViewModel 有 contact，
// BaseChatViewModel 有 chatContact，TextMessageViewModel 两边都继承了）。
// 找不到旧 node、或新建失败时返回 nil，调用方退回原地改的那条路。
static id ReuseReplaceClownViewModel(CMessageWrap *wrap, NSString *oldText, NSString *newText) {
    if (!wrap || !oldText.length || !newText.length) return nil;
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return nil;
    NSMutableArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    if (![nodes isKindOfClass:[NSMutableArray class]]) return nil;
    unsigned int targetLocalID = ReuseWrapLocalID(wrap);
    NSMutableArray *contentMatches = [NSMutableArray array];
    NSMutableArray *contentMatchIndexes = [NSMutableArray array];
    id foundNode = nil;
    NSUInteger foundIndex = NSNotFound;
    for (NSUInteger i = 0; i < nodes.count; i++) {
        id node = nodes[i];
        CMessageWrap *w = ReuseWrapFromObject(node);
        if (!w) continue;
        if (w == wrap) { foundNode = node; foundIndex = i; break; }
        if (targetLocalID && ReuseWrapLocalID(w) == targetLocalID) { foundNode = node; foundIndex = i; break; }
        NSString *t = nil;
        @try { if ([node respondsToSelector:@selector(contentText)]) t = [node contentText]; } @catch (__unused NSException *e) {}
        if (!t.length) { @try { t = [node valueForKey:@"m_contentText"]; } @catch (__unused NSException *e) {} }
        if ([t isEqualToString:oldText]) { [contentMatches addObject:node]; [contentMatchIndexes addObject:@(i)]; }
    }
    if (!foundNode && contentMatches.count == 1) {
        foundNode = contentMatches[0];
        foundIndex = [contentMatchIndexes[0] unsignedIntegerValue];
    }
    if (!foundNode || foundIndex == NSNotFound) return nil;
    // 从旧 node 拿 contact（发送者）和 chatContact（会话），造新的。
    id contact = nil, chatContact = nil;
    @try { if ([foundNode respondsToSelector:@selector(contact)]) contact = [foundNode contact]; } @catch (__unused NSException *e) {}
    if (!contact) { @try { contact = [foundNode valueForKey:@"m_contact"]; } @catch (__unused NSException *e) {} }
    @try { if ([foundNode respondsToSelector:@selector(chatContact)]) chatContact = [foundNode chatContact]; } @catch (__unused NSException *e) {}
    if (!chatContact) { @try { chatContact = [foundNode valueForKey:@"m_chatContact"]; } @catch (__unused NSException *e) {} }
    id newNode = nil;
    @try {
        Class vmClass = NSClassFromString(@"BaseMessageViewModel");
        if (vmClass && [vmClass respondsToSelector:@selector(createMessageViewModelWithMessageWrap:contact:chatContact:)]) {
            // 转成 id 再调类方法，避免编译器对 Class 类型的方法查找告警（-Werror）。
            newNode = [(id)vmClass createMessageViewModelWithMessageWrap:wrap contact:contact chatContact:chatContact];
        }
    } @catch (__unused NSException *e) {}
    if (!newNode) return nil;
    // 把数组里旧的换成新的。
    @try { [nodes replaceObjectAtIndex:foundIndex withObject:newNode]; } @catch (__unused NSException *e) { return nil; }
    // m_newArrMessageNodeData 里如果也有这条，同样换掉。
    @try {
        NSMutableArray *newNodes = [chatVC valueForKey:@"m_newArrMessageNodeData"];
        if ([newNodes isKindOfClass:[NSMutableArray class]]) {
            NSUInteger idx = [newNodes indexOfObjectIdenticalTo:foundNode];
            if (idx != NSNotFound) [newNodes replaceObjectAtIndex:idx withObject:newNode];
        }
    } @catch (__unused NSException *e) {}
    return newNode;
}

// 前置声明：ReuseClownDoSave 里要调它，定义在后面，先声明。
static void ReuseRefreshChatTableForClown(id richView, NSString *newText, id node);

// 小丑保存的真正干活：改 wrap、节点数据里的 wrap、换 view model、
// 直接改可见的 RichTextView、刷新聊天表。编辑页的保存按钮调它。
static void ReuseClownDoSave(CMessageWrap *wrap, NSString *currentText, NSString *newText, id richView) {
    if (!wrap || !currentText.length || !newText.length) return;
    // 1. 改 cell 的 wrap（v21 的路）。写失败也不 return——显示还要继续改。
    @try { [wrap setValue:newText forKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    // 2. 改节点数据里的 wrap（让 reload 按新文本渲染、高度重算也对）。
    ReuseUpdateClownWrapInNodeData(wrap, currentText, newText);
    // 2b. 换 view model（v32：新建一个按新文本解析好的，替换旧的；
    // 换不成再退回原地改缓存的那条路）。
    id clownNode = ReuseReplaceClownViewModel(wrap, currentText, newText);
    if (!clownNode) clownNode = ReuseUpdateClownViewModel(wrap, currentText, newText);
    // 3. 直接改点按时抓住的 RichTextView（立即生效，不依赖 reload 和高亮）。
    ReuseSetClownTextOnRichView(richView, newText, clownNode);
    // 4. 按更新过的 view model 把 cell 内容重配一遍（新文本），
    // 刷掉 layout，再补一次直接改。
    ReuseRefreshChatTableForClown(richView, newText, clownNode);
}


@implementation ReuseClownEditViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    // v42：用户截图圈出来的是弹窗外的背景变暗了，不是弹窗本身。
    // 之前 v41 理解错了（以为是弹窗暗，给卡片加了底色托亮；
    // 卡片本身其实是亮的，见截图）。真正变暗的是这层全屏黑色遮罩：
    // 原来是黑色 0.4，浅色下白底直接被压成灰。改成跟随模式——
    // 浅色下只用 0.2（轻微压暗、突出弹窗即可），深色下保持 0.4。
    // 切模式时 traitCollectionDidChange 会再调一遍。
    [self updateDimForCurrentMode];
    // 卡片宽 270pt，跟系统 UIAlertController 一样宽；圆角 13。
    // v40：用户给了 Figma 玻璃样式的参考图——要的是那种毛玻璃：
    // 背景透出来但被磨砂糊住、边缘有一圈淡淡的高光描边。
    // 所以磨砂改成超薄材质（SystemUltraThinMaterial，比之前的
    // SystemMaterial 透得多，背景看得见、但糊着），再给卡片加一圈
    // 1pt 的白边（35% 透明）当边缘高光；透明度滑杆照旧管玻璃层。
    // v75：iOS 26+ 换成系统液态玻璃（UIGlassEffect）：卡片 300 宽、连续曲率圆角 32，
    // 去掉手加的白边和底色托层（系统玻璃自带高光/折射）；按钮改成两个胶囊玻璃按钮
    // （取消 = 普通玻璃，保存 = 蓝色着色玻璃），去掉横竖分割线；输入框改成圆角 12
    // 的浅色填充底。透明度滑杆在玻璃上改管着色浓度（玻璃层不能调 alpha，会失效），
    // 滑到 30% 及以下用 clear 玻璃。iOS 26 以下走原来 v42 的毛玻璃样式，一点不变。
    // 全部用运行时调用，SDK 里没有这些类也能编过。
    Class glassCls = NSClassFromString(@"UIGlassEffect");
    BOOL useGlass = (glassCls != nil);
    CGFloat cardW = useGlass ? 300 : 270;
    CGFloat cardH = 300;
    CGFloat radius = useGlass ? 32 : 13;
    CGFloat cardX = (self.view.bounds.size.width - cardW) / 2;
    CGFloat cardY = (self.view.bounds.size.height - cardH) / 2;
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(cardX, cardY, cardW, cardH)];
    card.backgroundColor = [UIColor clearColor];
    card.layer.cornerRadius = radius;
    if (@available(iOS 13.0, *)) card.layer.cornerCurve = kCACornerCurveContinuous;
    card.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:card];
    self.clownCardView = card;
    self.clownCardOriginalY = cardY;
    CGFloat op = ReuseClownPopupOpacity();
    if (useGlass) {
        // 玻璃要露出自己的边缘高光，卡片不裁边、不描边。
        card.layer.masksToBounds = NO;
        NSInteger glassStyle = (op <= 0.3) ? 1 : 0; // 0 = regular，1 = clear
        UIVisualEffect *effect = nil;
        SEL withStyle = sel_registerName("effectWithStyle:");
        if ([glassCls respondsToSelector:withStyle]) {
            effect = ((UIVisualEffect *(*)(id, SEL, NSInteger))objc_msgSend)(glassCls, withStyle, glassStyle);
        } else {
            effect = [[glassCls alloc] init];
        }
        // 着色：跟随模式的底色，浓度由滑杆决定（0.2→0，1.0→0.4）。
        SEL setTint = sel_registerName("setTintColor:");
        if ([effect respondsToSelector:setTint]) {
            CGFloat tintA = (op - 0.2) * 0.5;
            if (tintA < 0) tintA = 0;
            UIColor *tintC = [[UIColor systemBackgroundColor] colorWithAlphaComponent:tintA];
            ((void (*)(id, SEL, id))objc_msgSend)(effect, setTint, tintC);
        }
        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:effect];
        glass.frame = card.bounds;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        glass.layer.cornerRadius = radius;
        if (@available(iOS 13.0, *)) glass.layer.cornerCurve = kCACornerCurveContinuous;
        glass.clipsToBounds = YES;
        [card addSubview:glass];
    } else {
        card.layer.masksToBounds = YES;
        card.layer.borderWidth = 1.0;
        card.layer.borderColor = [[UIColor colorWithWhite:1.0 alpha:0.35] CGColor];
        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
        glass.frame = card.bounds;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        glass.layer.cornerRadius = 13;
        glass.layer.masksToBounds = YES;
        glass.alpha = op;
        [card addSubview:glass];
        UIView *tint = [[UIView alloc] initWithFrame:card.bounds];
        tint.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        tint.backgroundColor = [UIColor systemBackgroundColor];
        tint.alpha = 0.35;
        tint.layer.cornerRadius = 13;
        tint.layer.masksToBounds = YES;
        [card addSubview:tint];
    }
    UIView *content = card;
    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 20, cardW, 22)];
    titleLabel.text = @"小丑改消息";
    titleLabel.font = useGlass ? [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold] : [UIFont boldSystemFontOfSize:17];
    titleLabel.textAlignment = NSTextAlignmentCenter;
    [content addSubview:titleLabel];
    CGFloat sidePad = useGlass ? 20 : 16;
    UILabel *msgLabel = [[UILabel alloc] initWithFrame:CGRectMake(sidePad, 48, cardW - sidePad * 2, 40)];
    msgLabel.text = @"只改这条消息在你手机上的显示，不会发给对方，也不会改对方看到的内容。";
    msgLabel.font = [UIFont systemFontOfSize:13];
    msgLabel.textColor = [UIColor secondaryLabelColor];
    msgLabel.numberOfLines = 0;
    msgLabel.textAlignment = NSTextAlignmentCenter;
    [content addSubview:msgLabel];
    // 多行输入框：玻璃样式下是圆角 12 的浅色填充底、无描边；旧样式照旧细边框。
    CGFloat tvH = useGlass ? 100 : 90;
    UITextView *tv = [[UITextView alloc] initWithFrame:CGRectMake(sidePad, 96, cardW - sidePad * 2, tvH)];
    tv.text = self.clownCurrentText;
    tv.font = [UIFont systemFontOfSize:16];
    if (useGlass) {
        tv.backgroundColor = [UIColor tertiarySystemFillColor];
        tv.layer.cornerRadius = 12;
        if (@available(iOS 13.0, *)) tv.layer.cornerCurve = kCACornerCurveContinuous;
        tv.clipsToBounds = YES;
        tv.textContainerInset = UIEdgeInsetsMake(10, 8, 10, 8);
    } else {
        tv.backgroundColor = [UIColor clearColor];
        tv.layer.borderColor = [UIColor separatorColor].CGColor;
        tv.layer.borderWidth = 0.5;
        tv.layer.cornerRadius = 6;
        tv.textContainerInset = UIEdgeInsetsMake(8, 6, 8, 6);
    }
    [content addSubview:tv];
    self.clownTextView = tv;
    tv.delegate = self;
    [tv becomeFirstResponder];
    // 一键删除按钮，放在输入框右下角；有内容显示、没内容隐藏。
    UIButton *clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    clearBtn.frame = CGRectMake(sidePad + (cardW - sidePad * 2) - 6 - 24, 96 + tvH - 6 - 24, 24, 24);
    [clearBtn setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    clearBtn.tintColor = [UIColor systemGrayColor];
    clearBtn.hidden = (tv.text.length == 0);
    [clearBtn addTarget:self action:@selector(onClownEditClear) forControlEvents:UIControlEventTouchUpInside];
    [content addSubview:clearBtn];
    self.clownClearButton = clearBtn;
    SEL glassCfgSel = sel_registerName("glassButtonConfiguration");
    SEL prominentCfgSel = sel_registerName("prominentGlassButtonConfiguration");
    BOOL glassButtons = NO;
    if (useGlass) {
        if (@available(iOS 15.0, *)) {
            glassButtons = [UIButtonConfiguration respondsToSelector:glassCfgSel] && [UIButtonConfiguration respondsToSelector:prominentCfgSel];
        }
    }
    if (glassButtons) {
        if (@available(iOS 15.0, *)) {
            // 两个胶囊玻璃按钮并排：左取消（普通玻璃），右保存（蓝色着色玻璃）。
            CGFloat btnH = 48;
            CGFloat gap = 12;
            CGFloat btnW = (cardW - sidePad * 2 - gap) / 2;
            CGFloat btnY = cardH - sidePad - btnH;
            UIButtonConfiguration *cancelCfg = ((UIButtonConfiguration *(*)(id, SEL))objc_msgSend)([UIButtonConfiguration class], glassCfgSel);
            cancelCfg.title = @"取消";
            cancelCfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
            cancelCfg.baseForegroundColor = [UIColor labelColor];
            UIButton *cancelBtn = [UIButton buttonWithConfiguration:cancelCfg primaryAction:nil];
            cancelBtn.frame = CGRectMake(sidePad, btnY, btnW, btnH);
            [cancelBtn addTarget:self action:@selector(onClownEditCancel) forControlEvents:UIControlEventTouchUpInside];
            [content addSubview:cancelBtn];
            UIButtonConfiguration *saveCfg = ((UIButtonConfiguration *(*)(id, SEL))objc_msgSend)([UIButtonConfiguration class], prominentCfgSel);
            saveCfg.title = @"保存";
            saveCfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
            saveCfg.baseBackgroundColor = [UIColor systemBlueColor];
            saveCfg.baseForegroundColor = [UIColor whiteColor];
            saveCfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *attrs) {
                NSMutableDictionary *m = [attrs mutableCopy];
                m[NSFontAttributeName] = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
                return m;
            };
            UIButton *saveBtn = [UIButton buttonWithConfiguration:saveCfg primaryAction:nil];
            saveBtn.frame = CGRectMake(sidePad + btnW + gap, btnY, btnW, btnH);
            [saveBtn addTarget:self action:@selector(onClownEditSave) forControlEvents:UIControlEventTouchUpInside];
            [content addSubview:saveBtn];
        }
    } else {
        // 旧样式按钮行（跟系统老弹窗一样：44 高，左右两个按钮，中间竖线，上面横线）。
        CGFloat btnY = cardH - 44;
        UIView *sepH = [[UIView alloc] initWithFrame:CGRectMake(0, btnY, cardW, 0.5)];
        sepH.backgroundColor = [UIColor separatorColor];
        [content addSubview:sepH];
        UIView *sepV = [[UIView alloc] initWithFrame:CGRectMake(cardW / 2, btnY, 0.5, 44)];
        sepV.backgroundColor = [UIColor separatorColor];
        [content addSubview:sepV];
        UIButton *cancelBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        cancelBtn.frame = CGRectMake(0, btnY, cardW / 2, 44);
        [cancelBtn setTitle:@"取消" forState:UIControlStateNormal];
        [cancelBtn setTitleColor:[UIColor systemBlueColor] forState:UIControlStateNormal];
        [cancelBtn addTarget:self action:@selector(onClownEditCancel) forControlEvents:UIControlEventTouchUpInside];
        [content addSubview:cancelBtn];
        UIButton *saveBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        saveBtn.frame = CGRectMake(cardW / 2, btnY, cardW / 2, 44);
        [saveBtn setTitle:@"保存" forState:UIControlStateNormal];
        [saveBtn setTitleColor:[UIColor systemBlueColor] forState:UIControlStateNormal];
        saveBtn.titleLabel.font = [UIFont boldSystemFontOfSize:17];
        [saveBtn addTarget:self action:@selector(onClownEditSave) forControlEvents:UIControlEventTouchUpInside];
        [content addSubview:saveBtn];
    }
    // 键盘监听：弹起时卡片上移（保存按钮留在键盘上面），收起时卡片回原位。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onClownKeyboardWillShow:) name:UIKeyboardWillShowNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onClownKeyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// v42：背景遮罩跟随模式——浅色 0.2、深色 0.4。
- (void)updateDimForCurrentMode {
    BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    CGFloat dimAlpha = isDark ? 0.4 : 0.2;
    self.view.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:dimAlpha];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self updateDimForCurrentMode];
}

- (void)onClownKeyboardWillShow:(NSNotification *)note {
    if (!self.clownCardView) return;
    CGRect kbFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    // 键盘 frame 是屏幕坐标；本页是全屏 modal，view 的高就是屏幕高。
    CGFloat kbTop = self.view.bounds.size.height - kbFrame.size.height;
    CGFloat cardBottom = self.clownCardView.frame.origin.y + self.clownCardView.frame.size.height;
    CGFloat overlap = cardBottom - kbTop + 12;
    if (overlap <= 0) return;
    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions options = ([note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue] << 16);
    [UIView animateWithDuration:duration delay:0 options:options animations:^{
        CGRect f = self.clownCardView.frame;
        f.origin.y = self.clownCardOriginalY - overlap;
        self.clownCardView.frame = f;
    } completion:nil];
}

- (void)onClownKeyboardWillHide:(NSNotification *)note {
    if (!self.clownCardView) return;
    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions options = ([note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue] << 16);
    [UIView animateWithDuration:duration delay:0 options:options animations:^{
        CGRect f = self.clownCardView.frame;
        f.origin.y = self.clownCardOriginalY;
        self.clownCardView.frame = f;
    } completion:nil];
}

- (void)onClownEditCancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

// 一键删除：清空输入框，按钮随之隐藏，键盘保持弹着。
- (void)onClownEditClear {
    self.clownTextView.text = @"";
    self.clownClearButton.hidden = YES;
    [self.clownTextView becomeFirstResponder];
}

// 输入框内容一变就同步 x 按钮的显隐（有内容显示、没内容隐藏）。
- (void)textViewDidChange:(UITextView *)textView {
    self.clownClearButton.hidden = (textView.text.length == 0);
}

- (void)onClownEditSave {
    NSString *newText = self.clownTextView.text ?: @"";
    CMessageWrap *wrap = self.clownWrap;
    NSString *currentText = self.clownCurrentText;
    id richView = self.clownRichView;
    [self dismissViewControllerAnimated:YES completion:nil];
    if (!newText.length) return;
    ReuseClownDoSave(wrap, currentText, newText, richView);
}

@end

@implementation ReuseSmoothCursorManager

- (instancetype)initWithInputView:(UIView<UITextInput> *)input {
    self = [super init];
    if (self) {
        _inputView = input;
        _origTintColor = input.tintColor ?: [UIColor systemBlueColor];
        _caretView = [[UIView alloc] initWithFrame:CGRectZero];
        _caretView.backgroundColor = _origTintColor;
        _caretView.layer.cornerRadius = 1.0;
        _caretView.userInteractionEnabled = NO;
        [input addSubview:_caretView];
    }
    return self;
}

- (void)start {
    UIView<UITextInput> *input = self.inputView;
    if (!input) return;
    // 藏起系统光标（tintColor 透明），只留自己画的这条。
    input.tintColor = [UIColor clearColor];
    self.caretView.hidden = !input.isFirstResponder;
    [self moveCaretAnimated:NO];
    [self startBlinking];
    // v37：选区变化改走轮询——KVO 不触发，hook setSelectedTextRange: 也不触发
    // （微信的输入框可能不走这个公开方法）。轮询直接读当前光标位置，
    // 不依赖任何通知、KVO 或 hook，只要光标动了就一定能抓到。
    // 只在正在编辑时轮询，省电；开始/结束编辑时启停。
    [self startPolling];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothBeginEditing:) name:UITextViewTextDidBeginEditingNotification object:input];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothEndEditing:) name:UITextViewTextDidEndEditingNotification object:input];
    // v38：打字时光标不闪烁——文本一变（打字/粘贴/删除）就停掉闪烁、保持常亮，
    // 停下 0.8 秒没再打字，才恢复闪烁。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothTextDidChange:) name:UITextViewTextDidChangeNotification object:input];
    // v44：UITextField 用另一套通知名（Begin/End/DidChange 各一套），都注册上，
    // 只跟 object 是这个输入框的才会触发，跟它是 UITextView 还是 UITextField 无关。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothBeginEditing:) name:UITextFieldTextDidBeginEditingNotification object:input];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothEndEditing:) name:UITextFieldTextDidEndEditingNotification object:input];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onSmoothTextDidChange:) name:UITextFieldTextDidChangeNotification object:input];
}

- (void)stop {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stopPolling];
    [self.blinkResumeTimer invalidate];
    self.blinkResumeTimer = nil;
    [self stopBlinking];
    UIView<UITextInput> *input = self.inputView;
    if (input) input.tintColor = self.origTintColor;
    [self.caretView removeFromSuperview];
}

- (void)dealloc {
    [self stop];
}

- (void)onSmoothBeginEditing:(NSNotification *)note {
    self.caretView.hidden = NO;
    [self moveCaretAnimated:NO];
    [self startBlinking];
    [self startPolling];
}

- (void)onSmoothEndEditing:(NSNotification *)note {
    self.caretView.hidden = YES;
    [self stopBlinking];
    [self stopPolling];
}

// 打字时光标不闪烁：文本一变就停掉闪烁、保持常亮；
// 每次按键都把恢复计时器重置，停下 0.8 秒没再打字，才恢复闪烁。
- (void)onSmoothTextDidChange:(NSNotification *)note {
    [self stopBlinking];
    [self.blinkResumeTimer invalidate];
    self.blinkResumeTimer = nil;
    __weak typeof(self) weakSelf = self;
    self.blinkResumeTimer = [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:NO block:^(NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf && strongSelf.inputView.isFirstResponder) [strongSelf startBlinking];
    }];
}

// 轮询：每 0.05 秒读一次当前光标位置，变了就平滑滑过去。
// 只在正在编辑时跑，退出编辑就停，不耗电。
// v47：60fps 轮询撤回——v45 把轮询提到 60fps 后，打字时动画被反复打断、
// 一下一下顿；v44 的 0.05 秒才是舒服的那个版本，动画 0.15 秒 ease-out
// 不变，轮询也改回 0.05 秒，整套回到 v44。
- (void)startPolling {
    [self stopPolling];
    if (!self.inputView.isFirstResponder) return;
    __weak typeof(self) weakSelf = self;
    self.pollTimer = [NSTimer scheduledTimerWithTimeInterval:ReuseCursorPollInterval() repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) [strongSelf checkCaretPosition];
    }];
}

- (void)stopPolling {
    [self.pollTimer invalidate];
    self.pollTimer = nil;
}

- (void)checkCaretPosition {
    UIView<UITextInput> *input = self.inputView;
    if (!input || !input.isFirstResponder || !input.selectedTextRange) return;
    CGRect r = CGRectZero;
    @try { r = [input caretRectForPosition:input.selectedTextRange.start]; } @catch (__unused NSException *e) {}
    if (CGRectIsEmpty(r) || r.size.height <= 0) return;
    // 0.0-7 r2：caretRect 是 textInputView 坐标；UITextField（带放大镜的搜索框）里它不是输入框本身，要换算
    @try { UIView *tiv = input.textInputView; if (tiv && tiv != input) r = [tiv convertRect:r toView:input]; } @catch (__unused NSException *e) {}
    CGRect target = CGRectMake(r.origin.x, r.origin.y, ReuseCursorWidth(), r.size.height);
    // 位置没变就不动，免得反复起动画。
    if (CGRectEqualToRect(target, self.caretView.frame)) return;
    [input bringSubviewToFront:self.caretView];
    // v47：整套回到 v44——0.05 秒轮询 + 0.15 秒 ease-out，打字最舒服。
    // v48：轮询间隔、滑动时长、光标宽度都进设置页了，用户自己拖滑杆调。
    [UIView animateWithDuration:ReuseCursorAnimDuration() delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.caretView.frame = target;
    } completion:nil];
}

// 把自定义光标移到当前光标位置；animated=YES 时平滑滑动过去。
- (void)moveCaretAnimated:(BOOL)animated {
    UIView<UITextInput> *input = self.inputView;
    if (!input || !input.selectedTextRange) return;
    CGRect r = CGRectZero;
    @try { r = [input caretRectForPosition:input.selectedTextRange.start]; } @catch (__unused NSException *e) {}
    if (CGRectIsEmpty(r) || r.size.height <= 0) return;
    // 0.0-7 r2：caretRect 是 textInputView 坐标；UITextField（带放大镜的搜索框）里它不是输入框本身，要换算
    @try { UIView *tiv = input.textInputView; if (tiv && tiv != input) r = [tiv convertRect:r toView:input]; } @catch (__unused NSException *e) {}
    // 光标条：2pt 宽，高度跟行高走；位置就是系统光标的位置。
    // 提到最前面，免得被输入框里的其他子视图盖住。
    [input bringSubviewToFront:self.caretView];
    // 光标条：宽度跟设置页的滑杆走，高度跟行高走；位置就是系统光标的位置。
    CGRect target = CGRectMake(r.origin.x, r.origin.y, ReuseCursorWidth(), r.size.height);
    if (animated) {
        // v47：跟上面一样，回到 v44 的 0.22 秒 ease-out。
        // v48：时长也跟设置页走。
        [UIView animateWithDuration:ReuseCursorAnimDuration() delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{
            self.caretView.frame = target;
        } completion:nil];
    } else {
        self.caretView.frame = target;
    }
}

// 闪烁：跟系统光标一样一明一暗（用 layer 动画，不跟位置动画打架）。
- (void)startBlinking {
    [self.caretView.layer removeAnimationForKey:@"reuseBlink"];
    CABasicAnimation *blink = [CABasicAnimation animationWithKeyPath:@"opacity"];
    blink.fromValue = @(1.0);
    blink.toValue = @(0.0);
    blink.duration = ReuseCursorBlinkInterval();
    blink.autoreverses = YES;
    blink.repeatCount = HUGE_VALF;
    [self.caretView.layer addAnimation:blink forKey:@"reuseBlink"];
}

- (void)stopBlinking {
    [self.caretView.layer removeAnimationForKey:@"reuseBlink"];
    self.caretView.alpha = 1.0;
}

@end

// 小丑编辑框：预填当前文本，保存就把 wrap 的 m_nsContent 改成新文本再刷新。
// 只改本机内存里的 wrap，不发给对方、不改对方看到的内容。
// 注意：头文件里 CMessageWrap 只有 m_nsContent 的 getter，没有 setter，
// 所以用 KVC 直接写 ivar（setValue:forKey: 找不到 setter 时会写 ivar）。
// richView 是点按那一刻抓住的 RichTextView（调用方点按时传进来）：
// 保存时高亮已经没了，必须靠点按时抓住的这个引用直接改显示。
// v37：用户反馈——弹窗样式改好了（v36 的系统弹窗），但自动换行没了。
// 系统 UIAlertController 只支持单行输入框，做不到换行；
// 所以改回自定义页，但这次按系统弹窗的尺寸重做（卡片宽 270pt，
// 跟系统弹窗一样宽，圆角 13，按钮 44 高），样子跟系统弹窗贴近，
// 里面的输入框是多行 UITextView，内容到一定长度自动换行。
static void ReuseRefreshChatTableForClown(id richView, NSString *newText, id node);
static void ReuseShowClownEdit(CMessageWrap *wrap, NSString *currentText, id richView) {
    if (!wrap || !currentText.length) return;
    UIViewController *vc = ReuseTopmostViewController();
    if (!vc) return;
    ReuseClownEditViewController *editVC = [[ReuseClownEditViewController alloc] init];
    editVC.clownWrap = wrap;
    editVC.clownCurrentText = currentText;
    editVC.clownRichView = richView;
    editVC.modalPresentationStyle = UIModalPresentationOverFullScreen;
    editVC.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [vc presentViewController:editVC animated:YES completion:nil];
}

// 小丑保存后刷新聊天表。
// v26：view model 已经改成新文本了，这里再用 reloadData 按 view model
// 把 cell 内容重配一遍（新文本），刷掉 layout，再补一次直接改。
// （v24 删 reloadData 是因为当时 view model 还是旧文本，reload 会打回旧文本；
//  现在 view model 是新的，reload 反而是让显示变新的正路。）
static void ReuseRefreshChatTableForClown(id richView, NSString *newText, id node) {
    UIViewController *chatVC = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!chatVC) chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
        }
    }
    if (!chatVC) return;
    UITableView *tv = ReuseFindTableView(chatVC.view);
    if (!tv) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        // 按更新过的 view model 把 cell 内容重配一遍（新文本）。
        [tv reloadData];
        // 刷掉待处理的 layout，再补一次直接改。
        [tv layoutIfNeeded];
        ReuseSetClownTextOnRichView(richView, newText, node);
    });
}

static UIColor *ReuseDominantColorOfImage(UIImage *image) {
    CGImageRef cg = image.CGImage;
    if (!cg) return nil;
    size_t w = CGImageGetWidth(cg), h = CGImageGetHeight(cg);
    if (w == 0 || h == 0 || w > 512 || h > 512) return nil;
    size_t bytesPerRow = w * 4;
    NSMutableData *data = [NSMutableData dataWithLength:h * bytesPerRow];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(data.mutableBytes, w, h, 8, bytesPerRow, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(ctx);
    const unsigned char *px = (const unsigned char *)data.bytes;
    NSCountedSet *counts = [NSCountedSet set];
    NSMutableDictionary *sample = [NSMutableDictionary dictionary];
    for (size_t i = 0; i < w * h; i++) {
        unsigned char r = px[i * 4], g = px[i * 4 + 1], b = px[i * 4 + 2], a = px[i * 4 + 3];
        if (a < 128) continue;
        int key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
        NSNumber *n = @(key);
        [counts addObject:n];
        if (!sample[n]) sample[n] = @[@(r), @(g), @(b)];
    }
    NSNumber *best = nil;
    NSUInteger bestCount = 0;
    for (NSNumber *n in counts) {
        NSUInteger c = [counts countForObject:n];
        if (c > bestCount) { bestCount = c; best = n; }
    }
    if (!best) return nil;
    NSArray *rgb = sample[best];
    return [UIColor colorWithRed:[rgb[0] floatValue] / 255.0 green:[rgb[1] floatValue] / 255.0 blue:[rgb[2] floatValue] / 255.0 alpha:1.0];
}

// 把 SF Symbol 按给定颜色实心渲染出来（颜色直接 bake 进图片，
// 不走模板 tint，所以显示色就是传进来的颜色；菜单每次长按都重建，
// 模式切换后下一次长按自动取到新模式的颜色）。
static UIImage *ReuseSymbolImageWithColor(NSString *name, UIColor *color) {
    if (!name || !color) return nil;
    UIImage *symbol = nil;
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightBlack];
        symbol = [UIImage systemImageNamed:name withConfiguration:cfg];
    }
    if (!symbol) return nil;
    CGSize size = symbol.size;
    if (size.width <= 0 || size.height <= 0) return nil;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        [symbol drawInRect:CGRectMake(0, 0, size.width, size.height)];
        [color setFill];
        CGContextSetBlendMode(c, kCGBlendModeSourceIn);
        CGContextFillRect(c, CGRectMake(0, 0, size.width, size.height));
    }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

// 菜单图标的颜色：跟「复制」那一项在屏幕上的实际显示色取齐。
// v54：面板在浅色/深色模式都是深色的，别的图标都是白色。
// 复制图标的位图在浅色模式是灰色模板图，采样出来是中灰（亮度 0.15～0.85），
// 直接用就会让图标发灰；现场读到的 tint 也可能带灰或带透明度。
// 所以：只有近白（亮度 ≥ 0.85）且不透明（alpha ≥ 0.99）的采样才可信，
// 其他一律用纯白——面板是深色的，纯白就是别的图标那个亮度。
// v13 的教训别反过来：近白采样是可信的（位图本身就是白的），不要换掉。
static UIColor *ReuseMenuIconColorForItem(id copyItem) {
    UIColor *color = nil;
    @try {
        id icon = [copyItem valueForKey:@"iconImage"];
        if ([icon isKindOfClass:[UIImage class]]) color = ReuseDominantColorOfImage(icon);
    } @catch (__unused NSException *e) {}
    if (color) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([color getRed:&r green:&g blue:&b alpha:&a]) {
            CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
            if (lum >= 0.85 && a >= 0.99) return color;
        }
    }
    UIColor *cached = gReuseMenuIconColor;
    if (cached) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([cached getRed:&r green:&g blue:&b alpha:&a]) {
            CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
            if (lum >= 0.85 && a >= 0.99) return cached;
        }
    }
    return [UIColor whiteColor];
}

// 菜单图标：按给定的 SF Symbol 名字渲染，画不出来才回退到直接用「复制」的图标。
// 复用用上下双箭头（arrow.up.arrow.down），小丑用戏剧面具（theatermasks）。
// v53：微信的菜单图标是实心粗体（填满的形状），SF Symbol 默认的 Regular
// 细描边看着就暗一截——改成 Black 粗体（见 ReuseSymbolImageWithColor），
// 小丑再优先用实心版 theatermasks.fill，跟别的图标一个质感。
static UIImage *ReuseMatchedSymbolIcon(NSString *symbolName, id copyItem) {
    UIColor *color = ReuseMenuIconColorForItem(copyItem);
    UIImage *img = ReuseSymbolImageWithColor(symbolName, color);
    if (img) {
        ReuseHookLog(@"reuse icon: symbol rendered with matched color");
        return img;
    }
    @try {
        id icon = [copyItem valueForKey:@"iconImage"];
        if ([icon isKindOfClass:[UIImage class]]) return icon;
    } @catch (__unused NSException *e) {}
    return nil;
}

static UIImage *ReuseReuseMenuIcon(id copyItem) {
    return ReuseMatchedSymbolIcon(@"arrow.up.arrow.down", copyItem);
}

static UIImage *ReuseClownMenuIcon(id copyItem) {
    // 先试实心版 theatermasks.fill，没有（老系统没有这个符号）再试描边版 theatermasks。
    UIColor *color = ReuseMenuIconColorForItem(copyItem);
    UIImage *img = ReuseSymbolImageWithColor(@"theatermasks.fill", color);
    if (img) return img;
    return ReuseMatchedSymbolIcon(@"theatermasks", copyItem);
}

// v73 防撤回：对方撤回时拦下处理流程，原消息保留、不出撤回提示，
// 并把被撤回消息的 ID 记下来，聊天页给它的气泡旁贴红色「已撤回」标签
// （跟用户给的参考图一样：对方发的贴气泡右边「← 已撤回」）。
// ID 存 NSUserDefaults，微信重启后标签还在。svrID 和 localID 都存，
// 哪个对上都算（XML 里抠到的是 svrID，originMsgWrap 上两个都有）。
static NSMutableSet *ReuseAntiRecallIDSet(void) {
    static NSMutableSet *set = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSMutableSet set];
        NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:@"WeChatReuseAntiRecallIDs"];
        for (id s in saved) {
            if ([s isKindOfClass:[NSString class]]) [set addObject:s];
        }
    });
    return set;
}
static void ReuseAntiRecallSaveIDs(void) {
    NSMutableSet *set = ReuseAntiRecallIDSet();
    NSArray *arr = nil;
    @synchronized (set) { arr = [set allObjects]; }
    if (arr.count > 4000) arr = [arr subarrayWithRange:NSMakeRange(arr.count - 4000, 4000)];
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:@"WeChatReuseAntiRecallIDs"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}
static void ReuseAntiRecallRecordIDs(long long svrID, unsigned int localID) {
    if (svrID == 0 && localID == 0) return;
    NSMutableSet *set = ReuseAntiRecallIDSet();
    @synchronized (set) {
        if (svrID != 0) [set addObject:[NSString stringWithFormat:@"s:%lld", svrID]];
        if (localID != 0) [set addObject:[NSString stringWithFormat:@"l:%u", localID]];
    }
    ReuseAntiRecallSaveIDs();
}
static void ReuseAntiRecallRecordWrap(id wrap) {
    if (!wrap) return;
    long long svr = 0;
    unsigned int loc = 0;
    @try { svr = [(CMessageWrap *)wrap m_n64MesSvrID]; } @catch (__unused id e) {}
    @try { loc = [(CMessageWrap *)wrap m_uiMesLocalID]; } @catch (__unused id e) {}
    ReuseAntiRecallRecordIDs(svr, loc);
}
// 从撤回 sysmsg 的 XML 里抠原消息的 svrID（<newmsgid>）和 localID（<msgid>）。
static void ReuseAntiRecallRecordFromRevokeXML(NSString *xml) {
    if (![xml isKindOfClass:[NSString class]] || xml.length == 0) return;
    long long svr = 0;
    unsigned int loc = 0;
    NSRange r = [xml rangeOfString:@"<newmsgid>"];
    if (r.location != NSNotFound) {
        svr = [[xml substringFromIndex:r.location + r.length] longLongValue];
    }
    r = [xml rangeOfString:@"<msgid>"];
    if (r.location != NSNotFound) {
        loc = (unsigned int)[[xml substringFromIndex:r.location + r.length] longLongValue];
    }
    ReuseAntiRecallRecordIDs(svr, loc);
}
static BOOL ReuseAntiRecallIsRecalledWrap(id wrap) {
    if (!wrap) return NO;
    NSMutableSet *set = ReuseAntiRecallIDSet();
    if (set.count == 0) return NO;
    long long svr = 0;
    unsigned int loc = 0;
    @try { svr = [(CMessageWrap *)wrap m_n64MesSvrID]; } @catch (__unused id e) {}
    @try { loc = [(CMessageWrap *)wrap m_uiMesLocalID]; } @catch (__unused id e) {}
    @synchronized (set) {
        if (svr != 0 && [set containsObject:[NSString stringWithFormat:@"s:%lld", svr]]) return YES;
        if (loc != 0 && [set containsObject:[NSString stringWithFormat:@"l:%u", loc]]) return YES;
    }
    return NO;
}
// 这条消息是不是我自己发的（自己撤回的不拦，照常出提示）。
static BOOL ReuseAntiRecallWrapIsMine(id wrap) {
    if (!wrap) return NO;
    @try {
        NSString *from = [(CMessageWrap *)wrap m_nsFromUsr];
        NSString *me = [%c(MMContext) currentUserName];
        if (from.length && me.length && [from isEqualToString:me]) return YES;
    } @catch (__unused id e) {}
    return NO;
}
static const NSInteger kReuseAntiRecallLabelTag = 987631;
// 气泡在 cell 坐标系里的实际 frame。v73 用 m_bubbleBorderFrame 算，
// 结果标签贴到气泡左上角去了（那个 frame 原点不是 cell 坐标），
// v74 改成拿气泡背景图/图片本体的实际 frame 换算到 cell 坐标。
static CGRect ReuseAntiRecallBubbleFrame(UIView *cellView) {
    // 气泡背景图（文本等）和图片本体（图片消息）都试，取面积大的那个——
    // 真正的气泡/内容是大的，小尾巴/缩略图是小的，这样两种消息都不会贴错。
    CGRect best = CGRectZero;
    @try {
        UIView *bg = [(CommonMessageCellView *)cellView getBgImageView];
        if ([bg isKindOfClass:[UIView class]] && !bg.hidden && !CGRectIsEmpty(bg.bounds)) {
            CGRect f = [bg convertRect:bg.bounds toView:cellView];
            if (f.size.width * f.size.height > best.size.width * best.size.height) best = f;
        }
    } @catch (__unused id e) {}
    @try {
        UIView *img = [cellView valueForKey:@"m_imageView"];
        if ([img isKindOfClass:[UIView class]] && !img.hidden && !CGRectIsEmpty(img.bounds)) {
            CGRect f = [img convertRect:img.bounds toView:cellView];
            if (f.size.width * f.size.height > best.size.width * best.size.height) best = f;
        }
    } @catch (__unused id e) {}
    if (!CGRectIsEmpty(best)) return best;
    @try {
        NSValue *v = [cellView valueForKey:@"m_bubbleBorderFrame"];
        if ([v isKindOfClass:[NSValue class]]) return [v CGRectValue];
    } @catch (__unused id e) {}
    return CGRectZero;
}
// 给一个消息 cell 贴/藏「已撤回」标签：对方发的贴气泡右边垂直居中，
// 自己发的贴气泡左边垂直居中。字号/颜色/粗细读设置，每次排版都套用。
static void ReuseAntiRecallLayoutLabel(UIView *cellView) {
    UILabel *label = (UILabel *)[cellView viewWithTag:kReuseAntiRecallLabelTag];
    if (!ReuseAntiRecallEnabled() || ReuseAntiRecallIDSet().count == 0) {
        if (label) label.hidden = YES;
        return;
    }
    BOOL show = NO;
    BOOL isSender = NO;
    CGRect bubble = CGRectZero;
    @try {
        id vm = [(CommonMessageCellView *)cellView viewModel];
        id wrap = vm ? [(BaseMessageViewModel *)vm messageWrap] : nil;
        if (wrap && ReuseAntiRecallIsRecalledWrap(wrap)) {
            isSender = [(BaseMessageViewModel *)vm isSender];
            bubble = ReuseAntiRecallBubbleFrame(cellView);
            if (!CGRectIsEmpty(bubble)) show = YES;
        }
    } @catch (__unused id e) { show = NO; }
    if (!show) {
        if (label) label.hidden = YES;
        return;
    }
    if (!label) {
        label = [[UILabel alloc] init];
        label.tag = kReuseAntiRecallLabelTag;
        label.backgroundColor = [UIColor clearColor];
        [cellView addSubview:label];
    }
    label.font = [UIFont systemFontOfSize:ReuseAntiRecallLabelFontSize()
                                   weight:ReuseAntiRecallLabelWeight()];
    label.textColor = ReuseAntiRecallLabelColor();
    label.text = isSender ? @"已撤回 →" : @"← 已撤回";
    [label sizeToFit];
    CGFloat w = label.bounds.size.width;
    CGFloat h = label.bounds.size.height;
    CGFloat x = isSender ? (bubble.origin.x - w - 8)
                         : (bubble.origin.x + bubble.size.width + 8);
    CGFloat y = bubble.origin.y + (bubble.size.height - h) / 2.0;
    CGRect lf = CGRectMake(x, y, w, h);
    // 0.0-6 修：语音消息气泡旁边有「转文字」小胶囊（以及未读红点/时长等），标签会叠上去。
    // 把气泡同侧、和标签重叠的可见小控件找出来，标签挪到它们外侧；挪出屏幕就改放气泡下方。
    @try {
        NSMutableArray *stack = [NSMutableArray arrayWithArray:cellView.subviews];
        CGFloat cellW = cellView.bounds.size.width;
        for (int pass = 0; pass < 4; pass++) {
            BOOL moved = NO;
            [stack setArray:cellView.subviews];
            while (stack.count) {
                UIView *v = stack.lastObject; [stack removeLastObject];
                if (v == label || v.hidden || v.alpha < 0.05) continue;
                [stack addObjectsFromArray:v.subviews];
                if (!v.window && !cellView.window) continue;
                CGRect f = [v convertRect:v.bounds toView:cellView];
                if (CGRectIsEmpty(f) || f.size.width > cellW * 0.6) continue;     // 容器/整行不算
                if (CGRectContainsRect(CGRectInset(bubble, -1, -1), f)) continue;  // 气泡里面的内容不算
                if (!CGRectIntersectsRect(f, lf)) continue;
                // 有东西挡住：沿离开气泡的方向挪到它外侧
                if (isSender) lf.origin.x = f.origin.x - w - 6;
                else          lf.origin.x = CGRectGetMaxX(f) + 6;
                moved = YES;
            }
            if (!moved) break;
        }
        if (lf.origin.x < 2 || CGRectGetMaxX(lf) > cellW - 2) {
            // 侧边放不下：贴气泡下方，靠气泡外侧那条边
            lf.origin.y = CGRectGetMaxY(bubble) + 2;
            lf.origin.x = isSender ? CGRectGetMaxX(bubble) - w : bubble.origin.x;
            label.text = @"已撤回";
            [label sizeToFit];
            lf.size = label.bounds.size;
            if (isSender) lf.origin.x = CGRectGetMaxX(bubble) - lf.size.width;
        }
    } @catch (__unused id e) {}
    label.frame = lf;
    label.hidden = NO;
    [cellView bringSubviewToFront:label];
}
static void ReuseAntiRecallLayoutInView(UIView *view) {
    Class cls = NSClassFromString(@"CommonMessageCellView");
    if (cls && [view isKindOfClass:cls]) ReuseAntiRecallLayoutLabel(view);
    for (UIView *sub in view.subviews) ReuseAntiRecallLayoutInView(sub);
}
// 撤回刚被拦下时，当前聊天页可见消息的标签立刻贴上，不用等滑动/重进。
static void ReuseAntiRecallRefreshVisibleLabels(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIViewController *chatVC = nil;
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (chatVC) break;
            }
            if (!chatVC) return;
            UITableView *tv = ReuseFindTableView(chatVC.view);
            if (!tv) return;
            for (UITableViewCell *cell in tv.visibleCells) {
                ReuseAntiRecallLayoutInView(cell.contentView);
            }
        } @catch (__unused id e) {}
    });
}

// MMMenuItem，菜单控制器再拿去显示。所以最正的插入点就是这个方法：
// %orig 拿回原数组，开关开、且本条消息有文本（getCurrentMessageWrap.m_nsContent
// 非空）时，追加一个 initWithTitle:@"复用" 的 MMMenuItem，点按走 actionBlock。
// 图片/语音/表情包的 cell 不是 TextMessageCellView，本来就不会走到这里，
// 天然只对纯文本消息生效。
// updateWithData: 的追加逻辑保留作兜底（已做去重，同一菜单不会出现两个「复用」）。

%hook TextMessageCellView
- (id)operationMenuItems {
    id origItems = %orig;
    @try {
        // 隐藏按钮：按名字把对应项拿掉（开关关了也照样隐藏，这是独立设置）。
        NSSet *hidden = ReuseHiddenMenuTitles();
        NSMutableArray *arr = nil;
        if ([origItems isKindOfClass:[NSMutableArray class]]) arr = origItems;
        else if ([origItems isKindOfClass:[NSArray class]]) arr = [origItems mutableCopy];
        if (!arr) arr = [NSMutableArray array];
        if (hidden.count) {
            NSMutableArray *kept = [NSMutableArray array];
            for (id it in arr) {
                NSString *t = nil;
                @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                if (![hidden containsObject:t]) [kept addObject:it];
            }
            arr = kept;
        }
        NSString *text = ReuseTextFromCellView(self);
        NSUInteger count = [arr respondsToSelector:@selector(count)] ? [arr count] : 0;
        ReuseHookLog([NSString stringWithFormat:@"operationMenuItems: items=%lu textLen=%lu", (unsigned long)count, (unsigned long)text.length]);
        if (!text.length) return arr;
        // 「复制」那一项：复用和小丑的图标颜色都跟它取齐。
        id copyItem = nil;
        for (id it in arr) {
            NSString *t = nil;
            @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
            if ([t isEqualToString:@"复制"]) { copyItem = it; break; }
        }
        // 「复用」：开关开才加（已有就不再加）。
        if (ReuseSwitchEnabled()) {
            BOOL hasReuse = NO;
            for (id it in arr) {
                NSString *t = nil;
                @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                if ([t isEqualToString:@"复用"]) hasReuse = YES;
            }
            if (!hasReuse && ![hidden containsObject:@"复用"]) {
                MMMenuItem *reuseItem = [[%c(MMMenuItem) alloc] initWithTitle:@"复用"];
                NSString *reuseText = [text copy];
                // 图标：SF Symbol 上下双箭头，拿不到再复用「复制」那一项的图标。
                UIImage *reuseIcon = ReuseReuseMenuIcon(copyItem);
                if (reuseIcon) {
                    [reuseItem setValue:reuseIcon forKey:@"iconImage"];
                    ReuseHookLog(@"operationMenuItems: reuse icon set");
                }
                // 让点按拦截那条路也有文本可用（updateWithData 不一定先跑）。
                gReusePendingText = [text copy];
                [reuseItem setActionBlock:^(id item) {
                    ReuseHookLog(@"actionBlock 复用: fired");
                    ReuseHideMenu();
                    ReuseFillInputBox(reuseText);
                }];
                // 兜底：万一点按不走 actionBlock 而是走 target/action 分发，
                // 下面 onReuseMenuItem: 会接住。
                [reuseItem setTarget:self];
                reuseItem.action = @selector(onReuseMenuItem:);
                [arr addObject:reuseItem];
                ReuseHookLog(@"operationMenuItems: appended 复用");
            }
        }
        // 「小丑」：开关开才加（已有就不再加），点后弹编辑框改消息本地显示。
        if (ReuseClownEnabled()) {
            BOOL hasClown = NO;
            for (id it in arr) {
                NSString *t = nil;
                @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                if ([t isEqualToString:@"小丑"]) hasClown = YES;
            }
            if (!hasClown && ![hidden containsObject:@"小丑"]) {
                CMessageWrap *clownWrap = nil;
                @try { if ([self respondsToSelector:@selector(getCurrentMessageWrap)]) clownWrap = [self getCurrentMessageWrap]; } @catch (__unused NSException *e) {}
                if (clownWrap) {
                    gReuseClownWrap = clownWrap;
                    NSString *clownText = [text copy];
                    // 点按时要直接改显示的 RichTextView：现在就抓住
                    // （self 就是这条消息的 cellView），保存时高亮已经没了，靠它改显示。
                    id clownRich = nil;
                    @try { if ([self respondsToSelector:@selector(getRichTextView)]) clownRich = [self getRichTextView]; } @catch (__unused NSException *e) {}
                    if (!clownRich) { @try { clownRich = [self valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {} }
                    if (!clownRich) clownRich = ReuseFindRichTextViewInView(self);
                    MMMenuItem *clownItem = [[%c(MMMenuItem) alloc] initWithTitle:@"小丑"];
                    // 图标：SF Symbol 戏剧面具，颜色跟「复制」取齐。
                    UIImage *clownIcon = ReuseClownMenuIcon(copyItem);
                    if (clownIcon) {
                        [clownItem setValue:clownIcon forKey:@"iconImage"];
                        ReuseHookLog(@"operationMenuItems: clown icon set");
                    }
                    [clownItem setActionBlock:^(id item) {
                        ReuseHookLog(@"actionBlock 小丑: fired");
                        ReuseHideMenu();
                        ReuseShowClownEdit(clownWrap, clownText, clownRich);
                    }];
                    // 兜底：万一点按不走 actionBlock 而是走 target/action 分发，
                    // 下面 onClownMenuItem: 会接住。
                    [clownItem setTarget:self];
                    clownItem.action = @selector(onClownMenuItem:);
                    [arr addObject:clownItem];
                    ReuseHookLog(@"operationMenuItems: appended 小丑");
                }
            }
        }
        return arr;
    } @catch (NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"operationMenuItems EXCEPTION: %@", e]);
        return origItems;
    }
}

// 兜底回调：菜单点按走 target/action 分发时调用。
- (void)onReuseMenuItem:(id)sender {
    ReuseHookLog(@"onReuseMenuItem: fired");
    NSString *text = ReuseTextFromCellView(self);
    if (!text.length) return;
    ReuseHideMenu();
    ReuseFillInputBox(text);
}

// 小丑回调：菜单点按走 target/action 分发时调用，弹编辑框改消息本地显示。
- (void)onClownMenuItem:(id)sender {
    ReuseHookLog(@"onClownMenuItem: fired");
    CMessageWrap *wrap = nil;
    @try { if ([self respondsToSelector:@selector(getCurrentMessageWrap)]) wrap = [self getCurrentMessageWrap]; } @catch (__unused NSException *e) {}
    if (!wrap) wrap = ReuseCurrentLongPressedWrap();
    if (!wrap) return;
    NSString *text = ReuseTextFromWrap(wrap);
    if (!text.length) text = ReuseTextFromCellView(self);
    if (!text.length) return;
    // self 就是这条消息的 cellView，直接拿它的 RichTextView（点按时抓住，保存时用）。
    id richView = nil;
    @try { if ([self respondsToSelector:@selector(getRichTextView)]) richView = [self getRichTextView]; } @catch (__unused NSException *e) {}
    if (!richView) { @try { richView = [self valueForKey:@"m_richTextView"]; } @catch (__unused NSException *e) {} }
    if (!richView) richView = ReuseFindRichTextViewInView(self);
    ReuseHideMenu();
    ReuseShowClownEdit(wrap, text, richView);
}
%end

// ---------- 隐藏菜单按钮：按名字隐藏长按菜单里的项 ----------
// 二级设置页里的「隐藏菜单按钮」那一行，点一下弹输入框。
// 输入要隐藏的按钮名字，多个用中文逗号，分隔，例如：转语，复读鸡。
// 存在 NSUserDefaults 的 WeChatReuseHiddenMenuTitles（原始输入串）。
static NSSet *ReuseHiddenMenuTitles(void) {
    NSString *raw = [[NSUserDefaults standardUserDefaults] stringForKey:@"WeChatReuseHiddenMenuTitles"];
    if (!raw.length) return nil;
    NSMutableSet *set = [NSMutableSet set];
    NSCharacterSet *seps = [NSCharacterSet characterSetWithCharactersInString:@",，\n"];
    for (NSString *part in [raw componentsSeparatedByCharactersInSet:seps]) {
        NSString *t = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length) [set addObject:t];
    }
    return set.count ? set : nil;
}

// 设置行右边显示的摘要：没填显示「未隐藏」，太长截断。
static NSString *ReuseHiddenMenuSummary(void) {
    NSString *raw = [[NSUserDefaults standardUserDefaults] stringForKey:@"WeChatReuseHiddenMenuTitles"];
    NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!t.length) return @"未隐藏";
    if (t.length > 12) return [[t substringToIndex:12] stringByAppendingString:@"…"];
    return t;
}

// 二级设置页：复用开关 + 隐藏菜单按钮都收在这里。
// 第 1 行：消息复用开关（标准 UISwitch，直接写 NSUserDefaults）。
// 第 2 行：隐藏菜单按钮，点一下弹输入框（UIAlertController + UITextField），
// 输入要隐藏的按钮名字，多个用中文逗号，分隔，点保存写入。
// v45：取当前登录账号的自己——昵称、微信号、头像链接。
// 路径：MMContext.currentContext -> serviceCenter -> getService:CContactMgr
// -> getSelfContact；都包在 @try 里，拿不到就返回 nil，外面用默认值兜底。
static id ReuseSelfContact(void) {
    @try {
        id context = [%c(MMContext) currentContext];
        if (!context) return nil;
        id center = [context serviceCenter];
        if (!center) return nil;
        id mgr = [center getService:%c(CContactMgr)];
        if (!mgr) return nil;
        return [mgr getSelfContact];
    } @catch (__unused NSException *e) {
        return nil;
    }
}

// 当前账号昵称（拿不到就返回 nil，调用方用「消息复用」兜底）。
static NSString *ReuseSelfNickName(void) {
    @try {
        id contact = ReuseSelfContact();
        NSString *nick = nil;
        if (contact && [contact respondsToSelector:@selector(m_nsNickName)]) nick = [contact m_nsNickName];
        if (nick.length) return nick;
        // 昵称没取到就用微信号，再没有就返回 nil。
        NSString *usr = nil;
        if (contact && [contact respondsToSelector:@selector(m_nsUsrName)]) usr = [contact m_nsUsrName];
        if (usr.length) return usr;
    } @catch (__unused NSException *e) {}
    return nil;
}

// 当前账号的微信号 + 头像链接（头像 view 用）。
static void ReuseSelfHeadInfo(NSString **usrNameOut, NSString **headImgUrlOut) {
    if (usrNameOut) *usrNameOut = nil;
    if (headImgUrlOut) *headImgUrlOut = nil;
    @try {
        // 用户名直接拿——MMContext 有现成的类方法，比走联系人链路稳。
        NSString *userName = nil;
        if ([%c(MMContext) respondsToSelector:@selector(currentUserName)]) userName = [%c(MMContext) currentUserName];
        id contact = ReuseSelfContact();
        // 联系人链路没拿到，就按用户名从通讯录里再找一次（先缓存、再查库）。
        if (!contact && userName.length) {
            id context = [%c(MMContext) currentContext];
            id center = context ? [context serviceCenter] : nil;
            id mgr = center ? [center getService:%c(CContactMgr)] : nil;
            if (mgr) {
                if ([mgr respondsToSelector:@selector(getContactByNameFromCache:)]) contact = [mgr getContactByNameFromCache:userName];
                if (!contact && [mgr respondsToSelector:@selector(getContactByName:)]) contact = [mgr getContactByName:userName];
                if (!contact && [mgr respondsToSelector:@selector(getContactByNameFromDB:)]) contact = [mgr getContactByNameFromDB:userName];
            }
        }
        NSString *headUrl = nil;
        if (contact) {
            if (!userName.length && [contact respondsToSelector:@selector(m_nsUsrName)]) userName = [contact m_nsUsrName];
            if ([contact respondsToSelector:@selector(m_nsHeadImgUrl)]) headUrl = [contact m_nsHeadImgUrl];
        }
        if (usrNameOut) *usrNameOut = userName;
        if (headImgUrlOut) *headImgUrlOut = headUrl;
    } @catch (__unused NSException *e) {}
}

// v52：在「我」页的 view 层级里递归找 MMHeadImageView，取它里面那张已加载好的头像。
// 「我」页的头像本身就是 MMHeadImageView，内层图已经加载好，像素级就是
// 用户在「我」页看到的那张。
static UIImage *ReuseAvatarImageFromSettingPage(UIView *view) {
    if (!view) return nil;
    Class headCls = %c(MMHeadImageView);
    if (headCls && [view isKindOfClass:headCls]) {
        id inner = nil;
        if ([view respondsToSelector:@selector(headImageView)]) inner = [(MMHeadImageView *)view headImageView];
        if ([inner isKindOfClass:[UIImageView class]]) {
            UIImage *img = ((UIImageView *)inner).image;
            if (img) return img;
        }
    }
    for (UIView *sub in view.subviews) {
        UIImage *img = ReuseAvatarImageFromSettingPage(sub);
        if (img) return img;
    }
    return nil;
}

// v52：同步取自己的头像 UIImage。先找「我」页已加载好的那张
// （从设置页进插件页时，导航栈里就有 NewSettingViewController）；
// 找不到（比如从聊天页「+」长按进来）就用 MMHeadImageMgr 按用户名同步取；
// 再没有返回 nil，调用方回退蓝徽标。
// 定义在 ReuseSettingsViewController 之前，viewDidLoad 里直接用，不用前置声明。
static UIImage *ReuseSelfAvatarImage(UIViewController *selfVC, NSString *usrName) {
    @try {
        Class settingCls = %c(NewSettingViewController);
        if (settingCls && selfVC.navigationController) {
            for (UIViewController *vc in selfVC.navigationController.viewControllers) {
                if (![vc isKindOfClass:settingCls]) continue;
                UIImage *img = ReuseAvatarImageFromSettingPage(vc.view);
                if (img) return img;
            }
        }
    } @catch (__unused NSException *e) {}
    @try {
        Class mgrCls = %c(MMHeadImageMgr);
        if (mgrCls && usrName.length && [mgrCls respondsToSelector:@selector(getUsrHeadImgForLogin:)]) {
            id img = [mgrCls getUsrHeadImgForLogin:usrName];
            if ([img isKindOfClass:[UIImage class]]) return (UIImage *)img;
        }
    } @catch (__unused NSException *e) {}
    return nil;
}

// 设置页统一主色（微信绿）：图标、滑杆、数值胶囊全用这一个，不再每组一个颜色。
static UIColor *ReuseAccentColor(void) {
    return [UIColor colorWithRed:0.027 green:0.757 blue:0.376 alpha:1.0];
}

// ---------- 设置页图标（照抖音 DYGlow 的样子） ----------
// 没有彩色方块底，就是一个线条 SF Symbol，统一主色，
// 居中画在 29pt 固定框里，每行文字起点对齐。按图标名+颜色缓存。
static UIImage *ReuseSettingsTile(NSString *symbol, UIColor *color) {
    static NSCache *cache = nil;
    if (!cache) cache = [NSCache new];
    NSString *ck = [NSString stringWithFormat:@"%@|%@", symbol, color];
    UIImage *hit = [cache objectForKey:ck];
    if (hit) return hit;
    CGFloat s = 29;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium];
    UIImage *g = [[UIImage systemImageNamed:symbol withConfiguration:cfg] imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(s, s)];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        if (g) {
            CGSize gs = g.size;
            CGFloat k = MIN(1, MIN(s / MAX(gs.width, 1), s / MAX(gs.height, 1)));
            CGSize d = CGSizeMake(gs.width * k, gs.height * k);
            [g drawInRect:CGRectMake((s - d.width) / 2.0, (s - d.height) / 2.0, d.width, d.height)];
        }
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    [cache setObject:img forKey:ck];
    return img;
}
static char kReuseRowIPKey;
static char kReuseBubblePickerSideKey;

// ---------- 0.0-1：圆角气泡 + 气泡颜色 ----------
// 文字消息的气泡是 getBgImageView 里一张带小尖角的拉伸图。做法：
// 不换微信的图，在图层上面盖一块同色圆角矩形（去掉尖角那一侧约 5.5pt），
// 再用同样的圆角矩形做 mask，把尖角裁掉。文字、点按、长按都不受影响。
// 颜色：默认取原气泡图中心的颜色（深浅模式、按下变暗都跟着微信），
// 也可以选预设或自定义颜色。
static const CGFloat kReuseBubbleTail = 5.5;
static BOOL ReuseRoundBubbleEnabled(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseRoundBubbleEnabled"]; }
static CGFloat ReuseBubbleCornerRadius(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseBubbleCornerRadius"];
    CGFloat r = v ? [v floatValue] : 12.0;
    return MIN(MAX(r, 0), 20);
}
// 0.0-2：颜色分浅色/深色两套。浅色：默认（跟随微信）/预设/自定义；
// 深色：自动（浅色选了预设就用它的深色版，自定义就自动压暗，默认就跟随微信）
// /深色预设/自定义。存法：预设名，或 "#RRGGBB"。
static NSArray<NSString *> *ReuseBubbleColorNames(void) {
    return @[@"默认", @"微信绿", @"浅蓝", @"天蓝", @"淡紫", @"樱粉", @"奶黄", @"薄荷", @"浅灰", @"纯白"];
}
static NSArray<NSString *> *ReuseBubbleDarkColorNames(void) {
    return @[@"自动", @"墨绿", @"深蓝", @"海蓝", @"暗紫", @"酒红", @"暗金", @"深青", @"深灰", @"纯黑"];
}
static NSDictionary *ReuseBubblePresetHex(void) {
    return @{@"微信绿": @"#95EC69", @"浅蓝": @"#CDE6FF", @"天蓝": @"#7CC8F8", @"淡紫": @"#DCCFFF",
             @"樱粉": @"#FFD1E0", @"奶黄": @"#FFF1B8", @"薄荷": @"#C2F0DA", @"浅灰": @"#E9E9EB", @"纯白": @"#FFFFFF",
             @"墨绿": @"#3EB575", @"深蓝": @"#2F4F7A", @"海蓝": @"#1F6E9C", @"暗紫": @"#4B3F78",
             @"酒红": @"#7A3E55", @"暗金": @"#6B5A2A", @"深青": @"#2F6B55", @"深灰": @"#3A3A3C", @"纯黑": @"#1C1C1E"};
}
// 浅色预设对应的深色版（深色选「自动」时用）。
static NSDictionary *ReuseBubbleAutoDarkHex(void) {
    return @{@"微信绿": @"#3EB575", @"浅蓝": @"#2F4F7A", @"天蓝": @"#1F6E9C", @"淡紫": @"#4B3F78",
             @"樱粉": @"#7A3E55", @"奶黄": @"#6B5A2A", @"薄荷": @"#2F6B55", @"浅灰": @"#3A3A3C", @"纯白": @"#2C2C2E"};
}
static UIColor *ReuseHexColor(NSString *hex) {
    if (![hex hasPrefix:@"#"] || hex.length != 7) return nil;
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v]) return nil;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}
static NSString *ReuseBubbleColorKey(BOOL isSelf, BOOL dark) {
    return [NSString stringWithFormat:@"WeChatReuseBubbleColor%@%@", isSelf ? @"Self" : @"Other", dark ? @"Dark" : @""];
}
static NSString *ReuseBubbleColorRaw(BOOL isSelf, BOOL dark) {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:ReuseBubbleColorKey(isSelf, dark)];
    return v.length ? v : (dark ? @"自动" : @"默认");
}
static NSString *ReuseBubbleColorName(BOOL isSelf, BOOL dark) {
    NSString *v = ReuseBubbleColorRaw(isSelf, dark);
    return [v hasPrefix:@"#"] ? @"自定义" : v;
}
static UIColor *ReuseBubbleRawToColor(NSString *v) {
    if ([v hasPrefix:@"#"]) return ReuseHexColor(v);
    NSString *hex = ReuseBubblePresetHex()[v];
    return hex ? ReuseHexColor(hex) : nil;
}
// 自定义颜色的深色版：亮度压到约 45%，饱和度略降。
static UIColor *ReuseBubbleDimmed(UIColor *c) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    if (![c getHue:&h saturation:&s brightness:&b alpha:&a]) return c;
    return [UIColor colorWithHue:h saturation:s * 0.85 brightness:b * 0.45 alpha:1];
}
// 浅色/深色各自最终用的颜色；nil = 跟随微信原气泡色。
static UIColor *ReuseBubbleCustomColor(BOOL isSelf, BOOL dark) {
    NSString *light = ReuseBubbleColorRaw(isSelf, NO);
    if (!dark) return ReuseBubbleRawToColor(light);
    NSString *d = ReuseBubbleColorRaw(isSelf, YES);
    if (![d isEqualToString:@"自动"]) return ReuseBubbleRawToColor(d);
    if ([light hasPrefix:@"#"]) { UIColor *c = ReuseHexColor(light); return c ? ReuseBubbleDimmed(c) : nil; }
    NSString *hex = ReuseBubbleAutoDarkHex()[light];
    return hex ? ReuseHexColor(hex) : nil;
}
// 取拉伸图正中一个像素的颜色，按图片对象缓存（同一张图只取一次）。
static UIColor *ReuseImageCenterColor(UIImage *img) {
    if (!img) return nil;
    static NSMapTable *cache = nil;
    if (!cache) cache = [NSMapTable weakToStrongObjectsMapTable];
    UIColor *hit = [cache objectForKey:img];
    if (hit) return hit;
    unsigned char px[4] = {0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, 1, 1, 8, 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;
    UIGraphicsPushContext(ctx);
    CGContextTranslateCTM(ctx, 0, 1);
    CGContextScaleCTM(ctx, 1, -1);
    [img drawAtPoint:CGPointMake(-floor(img.size.width / 2.0), -floor(img.size.height / 2.0))];
    UIGraphicsPopContext();
    CGContextRelease(ctx);
    if (px[3] < 200) return nil;   // 中心不是实色，说明不是普通气泡图，不取
    UIColor *c = [UIColor colorWithRed:px[0] / 255.0 green:px[1] / 255.0 blue:px[2] / 255.0 alpha:1];
    [cache setObject:c forKey:img];
    return c;
}
// 0.0-2：长气泡微信是好几块图拼的，逐块圆角会断成几段。改成：
// 以 getBgImageView 为准，把 cell 里所有横向和它重合 80% 以上的图片块
// （就是同一个气泡的各段）都找出来，透明度设 0 藏起来（不删，关掉开关就恢复），
// 再按这些块的并集画「一整块」圆角底，放在最底下那块的下面一层。
static char kReuseBubbleFillKey;
static char kReuseBubbleHiddenKey;
static NSHashTable *ReuseBubbleHiddenSet(UIView *cell) {
    NSHashTable *t = objc_getAssociatedObject(cell, &kReuseBubbleHiddenKey);
    if (!t) {
        t = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(cell, &kReuseBubbleHiddenKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return t;
}
static void ReuseBubbleRestore(UIView *cell) {
    CALayer *fill = objc_getAssociatedObject(cell, &kReuseBubbleFillKey);
    if (fill) {
        [fill removeFromSuperlayer];
        objc_setAssociatedObject(cell, &kReuseBubbleFillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSHashTable *t = objc_getAssociatedObject(cell, &kReuseBubbleHiddenKey);
    for (UIView *v in t.allObjects) v.alpha = 1;
    [t removeAllObjects];
}
// ---------- 0.0-3：微信把长文字拆成好几个 cell，每段约 4 行 ----------
// 判断这段是不是长消息的一部分：同一个表格里，同一边、横向重合、上下缝隙 ≤3pt 的
// 相邻文字 cell 算同一个气泡。第一段只圆上面两个角，中间段不圆，最后一段只圆下面；
// 接缝处各多画 1pt 补平。段号直接读微信的数据（实机探测确认：
// TextMessageSubViewModel，_splitPosition 1=第一 2=中间 3=最后），不看邻居。
static id ReuseIvarObject(id obj, const char *name) {
    if (!obj) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (!iv) return nil;
    const char *t = ivar_getTypeEncoding(iv);
    if (!t || t[0] != '@') return nil;
    return object_getIvar(obj, iv);
}
// 0.0-4：这段在长消息里的位置，只问微信自己，不看邻居。
// 返回 0 整条（没拆）、1 第一段、2 中间段、3 最后一段、-1 不知道。
// 先查父消息的分段列表（m_subViewModels）里自己排第几；查不到再用 _splitPosition。
static NSInteger ReuseBubbleSplitPos(UIView *cell, NSInteger *outIdx, NSInteger *outCount, NSInteger *outRaw) {
    *outIdx = -1; *outCount = 0; *outRaw = -1;
    id vm = nil;
    @try { vm = [(CommonMessageCellView *)cell viewModel]; } @catch (__unused id e) { return -1; }
    if (!vm) return -1;
    static Class subCls = nil;
    if (!subCls) subCls = NSClassFromString(@"TextMessageSubViewModel");
    if (!subCls || ![vm isKindOfClass:subCls]) return 0;
    @try {
        id parent = ReuseIvarObject(vm, "_parentModel");
        id subs = ReuseIvarObject(parent, "m_subViewModels");
        if ([subs isKindOfClass:[NSArray class]]) {
            NSArray *arr = subs;
            NSUInteger idx = [arr indexOfObjectIdenticalTo:vm];
            *outCount = (NSInteger)arr.count;
            if (idx != NSNotFound) *outIdx = (NSInteger)idx;
        }
    } @catch (__unused id e) {}
    @try {
        id raw = [vm valueForKey:@"splitPosition"];
        if ([raw isKindOfClass:[NSNumber class]]) *outRaw = [raw integerValue];
    } @catch (__unused id e) {}
    if (*outIdx >= 0 && *outCount > 1) {
        if (*outIdx == 0) return 1;
        if (*outIdx == *outCount - 1) return 3;
        return 2;
    }
    if (*outIdx == 0 && *outCount == 1) return 0;
    if (*outRaw >= 1 && *outRaw <= 3) return *outRaw;   // 1/2/3 已实机确认
    return -1;
}
static void ReuseBubbleApplyEx(UIView *cell, BOOL propagate);
static void ReuseBubbleApply(UIView *cell) { ReuseBubbleApplyEx(cell, YES); }
static void ReuseBubbleApplyEx(UIView *cell, __unused BOOL propagate) {
    static Class textCls = nil;
    if (!textCls) textCls = NSClassFromString(@"TextMessageCellView");
    if (!textCls || ![cell isKindOfClass:textCls]) return;
    if (!ReuseRoundBubbleEnabled()) { ReuseBubbleRestore(cell); return; }
    UIImageView *bg = nil;
    @try { bg = [(CommonMessageCellView *)cell getBgImageView]; } @catch (__unused id e) { return; }
    if (![bg isKindOfClass:[UIImageView class]] || !bg.superview || CGRectIsEmpty(bg.bounds)) return;
    UIImage *bgImage = bg.image;
    CGRect bgF = [bg convertRect:bg.bounds toView:cell];
    // 找同一个气泡的所有图片块：图片视图、横向和 bg 重合 ≥80%、不在文字视图里面。
    NSMutableArray<UIImageView *> *pieces = [NSMutableArray arrayWithObject:bg];
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:cell];
    while (stack.count) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        for (UIView *sub in v.subviews) {
            if ([sub isKindOfClass:[UITextView class]] || [NSStringFromClass([sub class]) containsString:@"RichText"]) continue;
            if (sub != bg && [sub isKindOfClass:[UIImageView class]] && ((UIImageView *)sub).image) {
                CGRect f = [sub convertRect:sub.bounds toView:cell];
                CGFloat overlap = MIN(CGRectGetMaxX(f), CGRectGetMaxX(bgF)) - MAX(CGRectGetMinX(f), CGRectGetMinX(bgF));
                if (overlap >= bgF.size.width * 0.8 && f.size.width <= bgF.size.width * 1.2) [pieces addObject:(UIImageView *)sub];
            }
            [stack addObject:sub];
        }
    }
    // 只并入和气泡上下相连（缝隙 ≤2pt）的块，引用消息那种分开的灰框不算。
    NSMutableArray<UIImageView *> *cands = [pieces mutableCopy];
    [cands removeObject:bg];
    [pieces removeAllObjects];
    [pieces addObject:bg];
    CGRect u = bgF;
    BOOL grew = YES;
    while (grew) {
        grew = NO;
        for (UIImageView *p in [cands copy]) {
            CGRect f = [p convertRect:p.bounds toView:cell];
            if (CGRectGetMinY(f) <= CGRectGetMaxY(u) + 2 && CGRectGetMaxY(f) >= CGRectGetMinY(u) - 2) {
                u = CGRectUnion(u, f);
                [pieces addObject:p];
                [cands removeObject:p];
                grew = YES;
            }
        }
    }
    if (u.size.width < 2 * kReuseBubbleTail + 4 || u.size.height < 8) return;
    BOOL isSender = NO;
    @try {
        id vm = [(CommonMessageCellView *)cell viewModel];
        if (vm) isSender = [(BaseMessageViewModel *)vm isSender];
    } @catch (__unused id e) {}
    BOOL dark = (cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *color = ReuseBubbleCustomColor(isSender, dark) ?: ReuseImageCenterColor(bgImage);
    if (!color) return;
    CGRect r = isSender ? CGRectMake(u.origin.x, u.origin.y, u.size.width - kReuseBubbleTail, u.size.height)
                        : CGRectMake(u.origin.x + kReuseBubbleTail, u.origin.y, u.size.width - kReuseBubbleTail, u.size.height);
    NSInteger sIdx = -1, sCount = 0, sRaw = -1;
    NSInteger pos = ReuseBubbleSplitPos(cell, &sIdx, &sCount, &sRaw);
    BOOL joinUp = (pos == 2 || pos == 3);     // 不知道位置（-1）就当整条处理
    BOOL joinDown = (pos == 1 || pos == 2);
    CACornerMask corners = 0;
    if (!joinUp) corners |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    if (!joinDown) corners |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    CGRect drawR = r;
    if (joinUp) { drawR.origin.y -= 1; drawR.size.height += 1; }
    if (joinDown) { drawR.size.height += 1; }
    CGFloat rad = MIN(ReuseBubbleCornerRadius(), (joinUp || joinDown) ? r.size.height : r.size.height / 2.0);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CALayer *fill = objc_getAssociatedObject(cell, &kReuseBubbleFillKey);
    UIView *host = bg.superview;
    if (!fill || fill.superlayer != host.layer) {
        [fill removeFromSuperlayer];
        fill = [CALayer layer];
        objc_setAssociatedObject(cell, &kReuseBubbleFillKey, fill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // 放在同层最底下那块气泡图的下面：原来气泡图在文字下面，这样文字一定在圆角底上面。
    CALayer *lowest = bg.layer;
    NSUInteger lowestIdx = [host.layer.sublayers indexOfObject:bg.layer];
    for (UIImageView *p in pieces) {
        if (p.superview != host) continue;
        NSUInteger idx = [host.layer.sublayers indexOfObject:p.layer];
        if (idx < lowestIdx) { lowestIdx = idx; lowest = p.layer; }
    }
    NSUInteger fillIdx = [host.layer.sublayers indexOfObject:fill];
    if (fill.superlayer != host.layer || fillIdx == NSNotFound || fillIdx > lowestIdx) {
        [host.layer insertSublayer:fill below:lowest];
    }
    fill.frame = [cell convertRect:drawR toView:host];
    fill.cornerRadius = corners ? rad : 0;
    fill.maskedCorners = corners ? corners : (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner);
    fill.backgroundColor = color.CGColor;
    [CATransaction commit];
    NSHashTable *hidden = ReuseBubbleHiddenSet(cell);
    for (UIView *v in hidden.allObjects) if (![pieces containsObject:(UIImageView *)v]) v.alpha = 1;  // cell 复用后不再是气泡块的，恢复
    [hidden removeAllObjects];
    for (UIImageView *p in pieces) { p.alpha = 0; [hidden addObject:p]; }
}
static void ReuseBubbleRefreshVisible(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIViewController *chatVC = nil;
            for (UIWindow *w in [UIApplication sharedApplication].windows) {
                chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (chatVC) break;
            }
            UITableView *tv = chatVC ? ReuseFindTableView(chatVC.view) : nil;
            for (UITableViewCell *cell in tv.visibleCells) {
                NSMutableArray *stack = [NSMutableArray arrayWithObject:cell.contentView];
                while (stack.count) {
                    UIView *v = stack.lastObject; [stack removeLastObject];
                    if ([v isKindOfClass:%c(CommonMessageCellView)]) { ReuseBubbleApply(v); continue; }
                    [stack addObjectsFromArray:v.subviews];
                }
            }
        } @catch (__unused id e) {}
    });
}

@interface ReuseSettingsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UIColorPickerViewControllerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) CAGradientLayer *reuseBgGradient;
@property (nonatomic, strong) UIView *reuseBgMilk;
@property (nonatomic, assign) BOOL reuseEmbedded;   // 0.0-3：嵌在悬浮面板里（不用自己的背景和顶部留白）
@end

// v49：设置页背景改成输入法那种奶白磨砂质感。
// 输入法键盘的底色是糊了一层奶白的粉彩——浅蓝、淡紫、浅粉混在一起，
// 颜色很淡、很匀，像隔着毛玻璃看。做法：底下一层柔和粉彩渐变，
// 上面飘三团淡淡的光晕，再盖一层奶白（浅色 0.42、深色 0.18），
// 把颜色压淡、压匀，就是输入法那个味。单元格还是半透明，
// 底色从卡片里透出来。
static void ReuseRefreshSettingsBackground(ReuseSettingsViewController *vc) {
    if (!vc.reuseBgGradient) return;
    BOOL isDark = (vc.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *bg = isDark ? [UIColor colorWithRed:0.07 green:0.07 blue:0.08 alpha:1]
                         : [UIColor colorWithRed:0.95 green:0.95 blue:0.97 alpha:1];
    vc.reuseBgGradient.colors = @[(id)bg.CGColor, (id)bg.CGColor];
    // v50：光晕移除了，颜色也不用换了。
    // 奶白层：浅色盖得多一点（0.42），深色盖得少一点（0.18），
    // 颜色压淡、压匀，就是输入法键盘那个磨砂质感。
    if (vc.reuseBgMilk) vc.reuseBgMilk.alpha = 0;
}

// ---------- 0.0-2：设置页统一单元格 ----------
// 所有行（开关 / 选择 / 滑杆）都用这一个类，布局写死：图标 16pt 起、29pt 方块，
// 文字 59pt 起，上下居中，图标和文字每一行都对齐。滑杆行多一行滑杆，
// 和文字左对齐；数值是分组色的小胶囊。
static const CGFloat kReuseCellIconX = 16, kReuseCellIconS = 29, kReuseCellTextX = 59, kReuseCellTopH = 52;
@interface ReuseSettingCell : UITableViewCell
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *detailLabel;   // 选择行右侧的当前值
@property (nonatomic, strong) UILabel *badgeLabel;    // 滑杆行右侧的数值胶囊
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, assign) CGFloat contentYOffset;   // 0.0-3：面板里行是小卡片，内容下移 3pt 居中
@end
@implementation ReuseSettingCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid])) {
        _iconView = [[UIImageView alloc] init];
        [self.contentView addSubview:_iconView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont systemFontOfSize:16];
        [self.contentView addSubview:_titleLabel];
        _detailLabel = [[UILabel alloc] init];
        _detailLabel.font = [UIFont systemFontOfSize:15];
        _detailLabel.textColor = [UIColor secondaryLabelColor];
        _detailLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_detailLabel];
        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        _badgeLabel.layer.cornerRadius = 11;
        _badgeLabel.layer.masksToBounds = YES;
        [self.contentView addSubview:_badgeLabel];
        _slider = [[UISlider alloc] init];
        [self.contentView addSubview:_slider];
        self.separatorInset = UIEdgeInsetsMake(0, kReuseCellTextX, 0, 0);
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    _iconView.frame = CGRectMake(kReuseCellIconX, (kReuseCellTopH - kReuseCellIconS) / 2.0, kReuseCellIconS, kReuseCellIconS);
    CGFloat right = w - 16;
    if (!_badgeLabel.hidden) {
        CGSize bs = [_badgeLabel sizeThatFits:CGSizeMake(200, 22)];
        CGFloat bw = MAX(bs.width + 18, 44);
        _badgeLabel.frame = CGRectMake(right - bw, (kReuseCellTopH - 22) / 2.0, bw, 22);
        right = CGRectGetMinX(_badgeLabel.frame) - 8;
    }
    if (!_detailLabel.hidden && _detailLabel.text.length) {
        CGSize ds = [_detailLabel sizeThatFits:CGSizeMake(160, 22)];
        CGFloat dw = MIN(ds.width, 160);
        _detailLabel.frame = CGRectMake(w - 4 - dw, (kReuseCellTopH - 22) / 2.0, dw, 22);
        right = CGRectGetMinX(_detailLabel.frame) - 8;
    }
    _titleLabel.frame = CGRectMake(kReuseCellTextX, (kReuseCellTopH - 22) / 2.0, MAX(right - kReuseCellTextX, 40), 22);
    _slider.frame = CGRectMake(kReuseCellTextX - 2, kReuseCellTopH - 6, w - kReuseCellTextX - 16 + 4, 30);
    if (_contentYOffset != 0) {
        for (UIView *v in @[_iconView, _titleLabel, _detailLabel, _badgeLabel, _slider]) v.frame = CGRectOffset(v.frame, 0, _contentYOffset);
    }
    // 面板里的小卡片背景跟着行高变
    for (UIView *h in @[self.backgroundView ?: [UIView new], self.selectedBackgroundView ?: [UIView new]]) {
        UIView *card = h.subviews.firstObject;
        if (h.tag == 9301 && card) card.frame = CGRectInset(h.bounds, 0, 3);
    }
}
@end

// 滑杆外观：4pt 圆头细轨道（左侧分组色、右侧浅灰），白色小圆钮带柔和阴影。按颜色缓存。
// 0.0-4：滑杆美化——轨道 5pt，已选那段是分组色的浅→深渐变；
// 圆钮改小（直径 16pt），白底 + 分组色细圈 + 柔和阴影，按住时变成 19pt 并带一圈分组色光晕。
// 圆钮图外面留透明边，点按范围不变小。按颜色缓存。
// 滑杆轨道用系统默认样子、主色；圆点自己画：纯白小圆、细灰边、柔和阴影，
// 比系统那个大白球精致一点，按下时微微放大。
static UIImage *ReuseThumbImage(BOOL highlighted) {
    static UIImage *normal = nil, *pressed = nil;
    if (highlighted && pressed) return pressed;
    if (!highlighted && normal) return normal;
    // 0.0-7 r2：圆点改成胶囊（长方形 + 最大圆角），按下稍微放大
    CGFloat sw = 44, s = 32, dw = highlighted ? 36 : 34, dh = highlighted ? 24 : 22;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(sw, s)];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGRect circle = CGRectMake((sw - dw) / 2.0, (s - dh) / 2.0, dw, dh);
        CGContextSetShadowWithColor(c, CGSizeMake(0, 1.5), 4, [UIColor colorWithWhite:0 alpha:0.18].CGColor);
        [[UIColor whiteColor] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:circle cornerRadius:dh / 2.0] fill];
        CGContextSetShadowWithColor(c, CGSizeZero, 0, NULL);
        CGRect inner = CGRectInset(circle, 0.5, 0.5);
        UIBezierPath *ring = [UIBezierPath bezierPathWithRoundedRect:inner cornerRadius:inner.size.height / 2.0];
        ring.lineWidth = 1;
        [[UIColor colorWithWhite:0 alpha:0.08] setStroke];
        [ring stroke];
    }];
    if (highlighted) pressed = img; else normal = img;
    return img;
}
static void ReuseStyleSlider(UISlider *slider, UIColor *color) {
    [slider setMinimumTrackImage:nil forState:UIControlStateNormal];
    [slider setMaximumTrackImage:nil forState:UIControlStateNormal];
    // r3：iOS 26 系统滑杆自带胶囊圆点，拖动时是真的液态玻璃，图片做不出来，直接用系统的；更早系统用胶囊图
    NSOperatingSystemVersion v26 = {26, 0, 0};
    if ([[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:v26]) {
        [slider setThumbImage:nil forState:UIControlStateNormal];
        [slider setThumbImage:nil forState:UIControlStateHighlighted];
    } else {
        [slider setThumbImage:ReuseThumbImage(NO) forState:UIControlStateNormal];
        [slider setThumbImage:ReuseThumbImage(YES) forState:UIControlStateHighlighted];
    }
    slider.minimumTrackTintColor = color;
    slider.tintColor = color;
}

@implementation ReuseSettingsViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"";   // 0.0-2：导航栏不显示标题，头部已经有昵称了，免得重叠
    self.navigationItem.title = @"";
    // v48：背景彻底重做——磨砂不要了，改成自己画的渐变 + 三团彩色光晕。
    // 磨砂糊的是背后那页白色的微信设置页，糊完还是白，所以怎么修都白；
    // 自己画的底色不依赖背后是什么，浅色粉彩、深色深空，稳稳地好看。
    self.view.backgroundColor = [UIColor clearColor];
    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.backgroundColor = [UIColor clearColor];
    UIView *bgView = [[UIView alloc] initWithFrame:tv.bounds];
    bgView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = bgView.bounds;
    grad.startPoint = CGPointMake(0, 0);
    grad.endPoint = CGPointMake(1, 1);
    [bgView.layer addSublayer:grad];
    self.reuseBgGradient = grad;
    // v50：蓝、紫、粉三团光晕移除了——只留渐变 + 奶白，干净的输入法磨砂。
    // 奶白层：盖在渐变上，把颜色压淡、压匀，输入法键盘那个磨砂味就有了。
    UIView *milk = [[UIView alloc] initWithFrame:bgView.bounds];
    milk.backgroundColor = [UIColor whiteColor];
    milk.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    milk.userInteractionEnabled = NO;
    [bgView addSubview:milk];
    self.reuseBgMilk = milk;
    tv.backgroundView = bgView;
    ReuseRefreshSettingsBackground(self);
    tv.dataSource = self;
    tv.delegate = self;
    // v45：头部改成账号本人——标题是微信昵称，图标是账号头像
    // （微信自己的 MMHeadImageView 画圆角头像；拿不到就回退到蓝圆徽标）。
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, 118)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.backgroundColor = [UIColor clearColor];
    UIView *avatarView = nil;
    NSString *usrName = nil;
    ReuseSelfHeadInfo(&usrName, NULL);
    // v52：不再靠 MMHeadImageView 的异步加载——它要显式触发才加载，
    // 不触发就是透明的，所以之前一直不显示。改成同步取 UIImage
    // （优先用「我」页已加载好的那张头像，其次 MMHeadImageMgr 按用户名取），
    // 画在普通 UIImageView 里；取不到才回退蓝徽标。
    UIImage *avatarImg = ReuseSelfAvatarImage(self, usrName);
    if (avatarImg) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:avatarImg];
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        avatarView = iv;
    }
    if (avatarView) {
        avatarView.frame = CGRectMake(0, 16, 60, 60);
        avatarView.center = CGPointMake(header.bounds.size.width / 2.0, 46);
        avatarView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        avatarView.layer.cornerRadius = 30;
        avatarView.layer.masksToBounds = YES;
        [header addSubview:avatarView];
    } else {
        UIView *badge = [[UIView alloc] initWithFrame:CGRectMake(0, 16, 60, 60)];
        badge.backgroundColor = ReuseAccentColor();
        badge.layer.cornerRadius = 30;
        badge.center = CGPointMake(header.bounds.size.width / 2.0, 46);
        badge.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        UIImageView *badgeIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.up.arrow.down"]];
        badgeIcon.tintColor = [UIColor whiteColor];
        badgeIcon.frame = CGRectMake(15, 15, 30, 30);
        badgeIcon.contentMode = UIViewContentModeScaleAspectFit;
        [badge addSubview:badgeIcon];
        [header addSubview:badge];
    }
    UILabel *nameLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 82, header.bounds.size.width, 22)];
    NSString *nick = ReuseSelfNickName();
    nameLabel.text = nick.length ? nick : @"WeChatReuse";
    nameLabel.font = [UIFont boldSystemFontOfSize:19];
    nameLabel.textAlignment = NSTextAlignmentCenter;
    nameLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:nameLabel];
    UILabel *verLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 104, header.bounds.size.width, 14)];
    verLabel.text = [NSString stringWithFormat:@"微信聊天增强 · %@", kReusePluginVersion];
    verLabel.font = [UIFont systemFontOfSize:12];
    verLabel.textColor = [UIColor secondaryLabelColor];
    verLabel.textAlignment = NSTextAlignmentCenter;
    verLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:verLabel];
    tv.tableHeaderView = header;
    UILabel *footer = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, 30)];
    footer.text = @"所有设置即改即生效，无需重启微信";
    footer.font = [UIFont systemFontOfSize:12];
    footer.textColor = [UIColor secondaryLabelColor];
    footer.textAlignment = NSTextAlignmentCenter;
    footer.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    tv.tableFooterView = footer;
    [self.view addSubview:tv];
    self.tableView = tv;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // v48：底色不用再反复确认了（渐变是自己画的，系统刷不掉）；
    // 只让渐变层跟上表格大小。
    if (self.reuseEmbedded) return;
    if (self.reuseBgGradient) self.reuseBgGradient.frame = self.tableView.backgroundView.bounds;
    // 0.0-2：微信这页表格会钻到导航栏下面，头部被导航栏压住。
    // 自己按安全区留出顶部，第一次排版时滚到最顶。
    UITableView *tv = self.tableView;
    CGFloat top = self.view.safeAreaInsets.top, bottom = self.view.safeAreaInsets.bottom;
    if (top > 0 && tv.contentInsetAdjustmentBehavior != UIScrollViewContentInsetAdjustmentNever) {
        tv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    }
    if (fabs(tv.contentInset.top - top) > 0.5 || fabs(tv.contentInset.bottom - bottom) > 0.5) {
        BOOL atTop = tv.contentOffset.y <= -tv.contentInset.top + 1;
        tv.contentInset = UIEdgeInsetsMake(top, 0, bottom, 0);
        tv.scrollIndicatorInsets = tv.contentInset;
        if (atTop) tv.contentOffset = CGPointMake(0, -top);
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    // v48：深浅模式一切换，渐变和光晕的颜色跟着换。
    if (self.traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle) {
        ReuseRefreshSettingsBackground(self);
    }
}
// ---------- 0.0-1：设置页按功能重新分组，声明式行表 ----------
// 每行一个字典：k=类型（sw 开关 / sl 滑杆 / nav 点进去选），t 标题，
// i 图标（SF Symbol，画在彩色圆角方块上，像系统设置），dep 依赖哪个开关
// （开关关掉时这一行变灰不可调）。设置键、开关 tag 全部沿用旧版，
// 已经调好的值不受影响。
- (NSArray<NSDictionary *> *)reuseSections {
    static NSArray *secs = nil;
    if (secs) return secs;
    UIColor *accent = ReuseAccentColor();
    UIColor *green = accent, *red = accent, *orange = accent, *blue = accent,
            *purple = accent, *teal = accent, *indigo = accent;
    NSString *(^pct)(CGFloat) = ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%d%%", (int)lround(v * 100)]; };
    NSString *(^num)(CGFloat) = ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%d", (int)lround(v)]; };
    NSString *(^sec)(CGFloat) = ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%.2f 秒", v]; };
    BOOL (^antiOn)(void) = ^BOOL { return ReuseAntiRecallEnabled(); };
    BOOL (^clownOn)(void) = ^BOOL { return ReuseClownEnabled(); };
    BOOL (^cursorOn)(void) = ^BOOL { return ReuseSmoothCursorEnabled(); };
    BOOL (^bubbleOn)(void) = ^BOOL { return ReuseRoundBubbleEnabled(); };
    void (^antiRefresh)(void) = ^{ ReuseAntiRecallRefreshVisibleLabels(); };
    void (^bubbleRefresh)(void) = ^{ ReuseBubbleRefreshVisible(); };
    // 0.0-7 r3：精简成 7 组（设置键、开关 tag 不变）
    secs = @[
        @{@"h": @"通用", @"f": @"长按输入框右侧加号进入本页。右边缘左滑返回上一级；移除分割线关掉后，已隐藏的线重启微信恢复。", @"rows": @[
            @{@"k": @"sw", @"t": @"消息复用", @"i": @"arrow.up.arrow.down", @"c": green, @"tag": @0},
            @{@"k": @"sw", @"t": @"长按加号进设置", @"i": @"plus.circle", @"c": green, @"tag": @1},
            @{@"k": @"sw", @"t": @"右边缘左滑返回", @"i": @"arrow.backward", @"c": teal, @"tag": @48},
            // r26：右边缘返回改由系统原生跟手过渡驱动（底栏原生处理），默认关
            @{@"k": @"sw", @"t": @"边缘返回用系统过渡", @"i": @"rectangle.portrait.and.arrow.right", @"c": teal, @"tag": @56,
              @"dep": ^BOOL { return ReuseEdgeBackEnabled(); }},
            @{@"k": @"sw", @"t": @"移除分割线", @"i": @"minus", @"c": teal, @"tag": @49},
        ]},
        @{@"h": @"输入框与光标", @"f": @"左滑加号一键清空；输入框里右滑粘贴、左滑清空。光标在输入框里平滑移动；下面的参数改完下次打字生效。", @"rows": @[
            @{@"k": @"sw", @"t": @"左滑加号清空输入框", @"i": @"delete.left", @"c": green, @"tag": @2},
            @{@"k": @"sw", @"t": @"输入框右滑粘贴/左滑清空", @"i": @"hand.draw", @"c": teal, @"tag": @47},
            @{@"k": @"sl", @"t": @"输入框圆角", @"i": @"rectangle.roundedbottom", @"c": green, @"key": @"WeChatReuseInputBoxCornerRadius", @"min": @0, @"max": @30,
              @"get": ^CGFloat { return ReuseInputBoxCornerRadius(); }, @"fmt": num},
            @{@"k": @"sw", @"t": @"光标平滑滑动", @"i": @"text.cursor", @"c": blue, @"tag": @5},
            @{@"k": @"sl", @"t": @"轮询间隔", @"i": @"timer", @"c": blue, @"key": @"WeChatReuseCursorPollInterval", @"min": @0.02, @"max": @0.2,
              @"get": ^CGFloat { return ReuseCursorPollInterval(); }, @"fmt": sec, @"dep": cursorOn},
            @{@"k": @"sl", @"t": @"滑动时长", @"i": @"move.3d", @"c": blue, @"key": @"WeChatReuseCursorAnimDuration", @"min": @0.05, @"max": @0.5,
              @"get": ^CGFloat { return ReuseCursorAnimDuration(); }, @"fmt": sec, @"dep": cursorOn},
            @{@"k": @"sl", @"t": @"光标宽度", @"i": @"rectangle.portrait", @"c": blue, @"key": @"WeChatReuseCursorWidth", @"min": @1, @"max": @4,
              @"get": ^CGFloat { return ReuseCursorWidth(); }, @"fmt": ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%.1f", v]; }, @"dep": cursorOn},
            @{@"k": @"sl", @"t": @"闪烁间隔", @"i": @"lightbulb", @"c": blue, @"key": @"WeChatReuseCursorBlinkInterval", @"min": @0.3, @"max": @1.0,
              @"get": ^CGFloat { return ReuseCursorBlinkInterval(); }, @"fmt": sec, @"dep": cursorOn},
        ]},
        @{@"h": @"消息", @"f": @"左右滑消息执行的动作在这里选；点引用可跳到原消息。对方撤回的消息照常保留，气泡旁标出「已撤回」。", @"rows": @[
            @{@"k": @"nav", @"t": @"右滑消息", @"i": @"arrow.right", @"c": teal, @"sel": @"reuseShowSwipeRightPicker",
              @"detail": ^NSString * { return ReuseSwipeActionName(NO); }},
            @{@"k": @"nav", @"t": @"左滑消息", @"i": @"arrow.left", @"c": teal, @"sel": @"reuseShowSwipeLeftPicker",
              @"detail": ^NSString * { return ReuseSwipeActionName(YES); }},
            @{@"k": @"sw", @"t": @"快速定位引用", @"i": @"arrow.uturn.up", @"c": teal, @"tag": @44},
            @{@"k": @"sw", @"t": @"多选拖动排序", @"i": @"line.3.horizontal", @"c": teal, @"tag": @40},
            @{@"k": @"sw", @"t": @"防撤回", @"i": @"arrow.uturn.backward", @"c": red, @"tag": @19},
            @{@"k": @"sl", @"t": @"标签字号", @"i": @"textformat.size", @"c": red, @"key": @"WeChatReuseAntiRecallLabelFontSize", @"min": @10, @"max": @24,
              @"get": ^CGFloat { return ReuseAntiRecallLabelFontSize(); }, @"fmt": num, @"dep": antiOn, @"after": antiRefresh},
            @{@"k": @"nav", @"t": @"标签颜色", @"i": @"paintpalette", @"c": red, @"sel": @"reuseShowAntiRecallColorPicker",
              @"detail": ^NSString * { return ReuseAntiRecallLabelColorName(); }, @"dep": antiOn},
            @{@"k": @"sl", @"t": @"标签粗细", @"i": @"bold", @"c": red, @"key": @"WeChatReuseAntiRecallLabelWeight", @"min": @0, @"max": @1,
              @"get": ^CGFloat { id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseAntiRecallLabelWeight"]; return v ? [v floatValue] : 0.392f; },
              @"fmt": pct, @"dep": antiOn, @"after": antiRefresh},
            @{@"k": @"sw", @"t": @"小丑改消息", @"i": @"theatermasks", @"c": orange, @"tag": @3},
            @{@"k": @"sl", @"t": @"弹窗透明度", @"i": @"circle.lefthalf.filled", @"c": orange, @"key": @"WeChatReuseClownPopupOpacity", @"min": @0.2, @"max": @1.0,
              @"get": ^CGFloat { return ReuseClownPopupOpacity(); }, @"fmt": pct, @"dep": clownOn},
        ]},
        @{@"h": @"气泡与头像", @"f": @"圆角气泡去掉小尖角，只对文字消息生效。浅色模式文字是黑的，选浅一点的颜色；深色模式文字是白的，选深一点的。深色选「自动」会跟着浅色的选择自动配深色版。", @"rows": @[
            @{@"k": @"sw", @"t": @"圆角气泡", @"i": @"bubble.left", @"c": teal, @"tag": @30},
            @{@"k": @"sl", @"t": @"气泡圆角", @"i": @"app", @"c": teal, @"key": @"WeChatReuseBubbleCornerRadius", @"min": @0, @"max": @20,
              @"get": ^CGFloat { return ReuseBubbleCornerRadius(); }, @"fmt": num, @"dep": bubbleOn, @"after": bubbleRefresh},
            @{@"k": @"nav", @"t": @"我的气泡 · 浅色", @"i": @"sun.max", @"c": teal, @"sel": @"reuseShowSelfLightBubbleColorPicker",
              @"detail": ^NSString * { return ReuseBubbleColorName(YES, NO); }, @"dep": bubbleOn},
            @{@"k": @"nav", @"t": @"我的气泡 · 深色", @"i": @"moon", @"c": teal, @"sel": @"reuseShowSelfDarkBubbleColorPicker",
              @"detail": ^NSString * { return ReuseBubbleColorName(YES, YES); }, @"dep": bubbleOn},
            @{@"k": @"nav", @"t": @"对方气泡 · 浅色", @"i": @"sun.max.fill", @"c": teal, @"sel": @"reuseShowOtherLightBubbleColorPicker",
              @"detail": ^NSString * { return ReuseBubbleColorName(NO, NO); }, @"dep": bubbleOn},
            @{@"k": @"nav", @"t": @"对方气泡 · 深色", @"i": @"moon.fill", @"c": teal, @"sel": @"reuseShowOtherDarkBubbleColorPicker",
              @"detail": ^NSString * { return ReuseBubbleColorName(NO, YES); }, @"dep": bubbleOn},
            @{@"k": @"sl", @"t": @"表情包圆角", @"i": @"face.smiling", @"c": teal, @"key": @"WeChatReuseEmoticonCornerRadius", @"min": @0, @"max": @30,
              @"get": ^CGFloat { return ReuseEmoticonCornerRadius(); }, @"fmt": num},
            @{@"k": @"sw", @"t": @"引用圆角", @"i": @"text.quote", @"c": teal, @"tag": @50},
            @{@"k": @"sw", @"t": @"圆角头像", @"i": @"person.crop.circle", @"c": teal, @"tag": @43},
            @{@"k": @"sl", @"t": @"头像圆角", @"i": @"circle", @"c": teal, @"key": @"WeChatReuseAvatarCornerRadius", @"min": @0, @"max": @20,
              @"get": ^CGFloat { return ReuseAvatarCornerRadius(); }, @"fmt": num,
              @"dep": ^BOOL { return ReuseRoundAvatarEnabled(); }},
        ]},
        @{@"h": @"聊天页与会话列表", @"f": @"置顶数量达到这个数就折叠，微信原版是 7 个。", @"rows": @[
            @{@"k": @"sw", @"t": @"聊天页搜索按钮", @"i": @"magnifyingglass", @"c": teal, @"tag": @45},
            @{@"k": @"sw", @"t": @"查找聊天面板", @"i": @"rectangle.bottomhalf.inset.filled", @"c": teal, @"tag": @51,
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled(); }},
            @{@"k": @"sw", @"t": @"定位时聊天放进面板（试验）", @"i": @"bubble.left.and.bubble.right", @"c": teal, @"tag": @52,
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchPanel"]; }},
            // r17：查找聊天面板的三项（右滑返回默认关；圆角、动画也能在面板左上角的设置小窗里调）
            @{@"k": @"sw", @"t": @"面板右滑返回", @"i": @"hand.point.right", @"c": teal, @"tag": @53,
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchPanel"]; }},
            @{@"k": @"nav", @"t": @"面板圆角", @"i": @"rectangle.roundedbottom", @"c": teal, @"sel": @"reuseShowSearchRadiusPicker",
              @"detail": ^NSString * { float r = [[NSUserDefaults standardUserDefaults] floatForKey:@"WeChatReuseSearchPanelRadius"]; return r > 0 ? [NSString stringWithFormat:@"%d", (int)lroundf(r)] : @"自动"; },
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchPanel"]; }},
            @{@"k": @"nav", @"t": @"打开/关闭动画", @"i": @"sparkles", @"c": teal, @"sel": @"reuseShowSearchAnimPicker",
              @"detail": ^NSString * { return [[NSUserDefaults standardUserDefaults] integerForKey:@"WeChatReuseSearchPanelAnim"] == 1 ? @"弹簧" : @"浮现"; },
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchPanel"]; }},
            // r26：笔记页在面板里用原生视图显示（默认关）；聊天页「N条新消息」等胶囊换液态玻璃（默认关）
            @{@"k": @"sw", @"t": @"笔记原生显示", @"i": @"note.text", @"c": teal, @"tag": @54,
              @"dep": ^BOOL { return ReuseChatSearchButtonEnabled() && [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchPanel"]; }},
            @{@"k": @"sw", @"t": @"新消息提示玻璃", @"i": @"chevron.up.circle", @"c": teal, @"tag": @55},
            @{@"k": @"sw", @"t": @"隐藏转发截图", @"i": @"eye.slash", @"c": teal, @"tag": @41},
            @{@"k": @"sw", @"t": @"隐藏备注下原群名", @"i": @"person.2", @"c": teal, @"tag": @42},
            @{@"k": @"sl", @"t": @"置顶折叠", @"i": @"pin.fill", @"c": indigo, @"key": @"WeChatReuseFoldTopCount", @"min": @1, @"max": @20, @"int": @YES,
              @"get": ^CGFloat { return (CGFloat)ReuseFoldTopCount(); }, @"fmt": ^NSString *(CGFloat v) { return [NSString stringWithFormat:@"%d 个", (int)lround(v)]; },
              @"after": ^{
                  @try {
                      id context = [%c(MMContext) currentContext];
                      id center = context ? [context serviceCenter] : nil;
                      id mgr = center ? [center getService:%c(MainSessionMgr)] : nil;
                      if (mgr && [mgr respondsToSelector:@selector(updateMainSessionList)]) [mgr updateMainSessionList];
                  } @catch (__unused NSException *e) {}
              }},
        ]},
        @{@"h": @"长按菜单", @"f": @"长按消息弹出的菜单；深浅两档分别对应浅色和深色模式。", @"rows": @[
            @{@"k": @"nav", @"t": @"隐藏菜单按钮", @"i": @"eye.slash", @"c": purple, @"sel": @"reuseShowHiddenMenuEditor",
              @"detail": ^NSString * { return ReuseHiddenMenuSummary(); }},
            @{@"k": @"sl", @"t": @"菜单圆角", @"i": @"rectangle.roundedtop", @"c": purple, @"key": @"WeChatReuseMenuCornerRadius", @"min": @0, @"max": @40,
              @"get": ^CGFloat { return ReuseMenuCornerRadius(); }, @"fmt": num},
            @{@"k": @"sl", @"t": @"背景深浅 · 浅色模式", @"i": @"sun.max", @"c": purple, @"key": @"WeChatReuseMenuBgLightAlpha", @"min": @0, @"max": @0.9,
              @"get": ^CGFloat { return ReuseMenuBgLightAlpha(); }, @"fmt": pct},
            @{@"k": @"sl", @"t": @"背景深浅 · 深色模式", @"i": @"moon", @"c": purple, @"key": @"WeChatReuseMenuBgDarkAlpha", @"min": @0, @"max": @0.9,
              @"get": ^CGFloat { return ReuseMenuBgDarkAlpha(); }, @"fmt": pct},
            @{@"k": @"nav", @"t": @"背景颜色", @"i": @"paintpalette", @"c": purple, @"sel": @"reuseShowMenuBgColorPicker",
              @"detail": ^NSString * { return ReuseMenuBgColorName(); }},
        ]},
        @{@"h": @"诊断", @"f": @"出问题时复制发给开发者。", @"rows": @[
            @{@"k": @"nav", @"t": @"复制功能诊断", @"i": @"doc.on.doc", @"c": teal, @"sel": @"reuseCopyFeatureDiag"},
        ]},
    ];
    return secs;
}
- (NSDictionary *)reuseRowAt:(NSIndexPath *)ip { return [self reuseSections][ip.section][@"rows"][ip.row]; }
- (BOOL)reuseRowEnabled:(NSDictionary *)row {
    BOOL (^dep)(void) = row[@"dep"];
    return dep ? dep() : YES;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return (NSInteger)[self reuseSections].count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return [self reuseSections][s][@"h"]; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    NSString *f = [self reuseSections][s][@"f"];
    return f.length ? f : nil;
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)[[self reuseSections][s][@"rows"] count]; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return [[self reuseRowAt:ip][@"k"] isEqualToString:@"sl"] ? 86.0 : kReuseCellTopH;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = [self reuseRowAt:ip];
    NSString *k = row[@"k"];
    BOOL enabled = [self reuseRowEnabled:row];
    UIColor *tint = row[@"c"];
    NSString *rid = [k isEqualToString:@"sl"] ? @"reuseSliderCell" : ([k isEqualToString:@"sw"] ? @"reuseSwitchCell" : @"reuseNavCell");
    ReuseSettingCell *c = [tv dequeueReusableCellWithIdentifier:rid];
    if (!c) {
        c = [[ReuseSettingCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid];
        if ([k isEqualToString:@"sl"]) [c.slider addTarget:self action:@selector(onReuseRowSliderChanged:) forControlEvents:UIControlEventValueChanged];
        if ([k isEqualToString:@"sw"]) {
            UISwitch *sw = [[UISwitch alloc] init];
            [sw addTarget:self action:@selector(onReuseSettingSwitchFlipped:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = sw;
        }
    }
    c.backgroundColor = [[UIColor systemBackgroundColor] colorWithAlphaComponent:0.55];
    c.iconView.image = ReuseSettingsTile(row[@"i"], tint);
    c.titleLabel.text = row[@"t"];
    c.contentView.alpha = enabled ? 1.0 : 0.4;
    c.userInteractionEnabled = enabled;
    c.slider.hidden = ![k isEqualToString:@"sl"];
    c.badgeLabel.hidden = c.slider.hidden;
    c.detailLabel.hidden = ![k isEqualToString:@"nav"];
    if ([k isEqualToString:@"sl"]) {
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        ReuseStyleSlider(c.slider, tint);
        c.slider.minimumValue = [row[@"min"] floatValue];
        c.slider.maximumValue = [row[@"max"] floatValue];
        CGFloat (^get)(void) = row[@"get"];
        CGFloat v = get();
        c.slider.value = v;
        c.slider.enabled = enabled;
        NSString *(^fmt)(CGFloat) = row[@"fmt"];
        c.badgeLabel.text = fmt(v);
        c.badgeLabel.textColor = tint;
        c.badgeLabel.backgroundColor = [tint colorWithAlphaComponent:0.14];
        objc_setAssociatedObject(c.slider, &kReuseRowIPKey, ip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if ([k isEqualToString:@"sw"]) {
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = (UISwitch *)c.accessoryView;
        NSInteger tag = [row[@"tag"] integerValue];
        sw.tag = tag;
        switch (tag) {
            case 0: sw.on = ReuseSwitchEnabled(); break;
            case 1: sw.on = ReusePlusLongPressEnabled(); break;
            case 2: sw.on = ReusePlusSwipeClearEnabled(); break;
            case 3: sw.on = ReuseClownEnabled(); break;
            case 5: sw.on = ReuseSmoothCursorEnabled(); break;
            case 19: sw.on = ReuseAntiRecallEnabled(); break;
            case 30: sw.on = ReuseRoundBubbleEnabled(); break;
            case 40: sw.on = ReuseMsgSortEnabled(); break;
            case 41: sw.on = ReuseHideScreenshotForwardEnabled(); break;
            case 42: sw.on = ReuseHideGroupOrigNameEnabled(); break;
            case 43: sw.on = ReuseRoundAvatarEnabled(); break;
            case 44: sw.on = ReuseQuoteLocateEnabled(); break;
            case 45: sw.on = ReuseChatSearchButtonEnabled(); break;
            case 47: sw.on = ReuseInputSwipeEnabled(); break;
            case 48: sw.on = ReuseEdgeBackEnabled(); break;
            case 49: sw.on = ReuseNoSeparatorEnabled(); break;
            case 50: sw.on = ReuseQuoteRoundEnabled(); break;
            case 51: sw.on = [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchPanel"]; break;
            case 52: sw.on = [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchLocateEmbed"]; break;
            case 53: sw.on = [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchPanelSwipeBack"]; break;   // r17
            case 54: sw.on = ReuseNoteNativeEnabled(); break;         // r26
            case 55: sw.on = ReuseNewMsgPillGlassEnabled(); break;    // r26
            case 56: sw.on = ReuseEdgeBackNativeEnabled(); break;     // r26
            default: break;
        }
    } else {
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        c.selectionStyle = enabled ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
        NSString *(^detail)(void) = row[@"detail"];
        c.detailLabel.text = detail ? detail() : nil;
    }
    [c setNeedsLayout];
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = [self reuseRowAt:ip];
    if (![row[@"k"] isEqualToString:@"nav"] || ![self reuseRowEnabled:row]) return;
    SEL sel = NSSelectorFromString(row[@"sel"]);
    if ([self respondsToSelector:sel]) ((void (*)(id, SEL))objc_msgSend)(self, sel);
}
// 所有滑杆共用：夹在范围内、存、更新右侧数值，再跑这一行的附带刷新。
- (void)onReuseRowSliderChanged:(UISlider *)slider {
    NSIndexPath *ip = objc_getAssociatedObject(slider, &kReuseRowIPKey);
    if (!ip) return;
    NSDictionary *row = [self reuseRowAt:ip];
    CGFloat v = MIN(MAX(slider.value, [row[@"min"] floatValue]), [row[@"max"] floatValue]);
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    if ([row[@"int"] boolValue]) [d setInteger:(NSInteger)lround(v) forKey:row[@"key"]];
    else [d setFloat:v forKey:row[@"key"]];
    NSString *(^fmt)(CGFloat) = row[@"fmt"];
    UIView *cv = slider.superview;
    while (cv && ![cv isKindOfClass:[ReuseSettingCell class]]) cv = cv.superview;
    ReuseSettingCell *cell = (ReuseSettingCell *)cv;
    cell.badgeLabel.text = fmt(v);
    [cell setNeedsLayout];
    void (^after)(void) = row[@"after"];
    if (after) after();
}
- (void)reuseShowHiddenMenuEditor {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"隐藏菜单按钮" message:@"输入要隐藏的按钮名字，多个用中文逗号，分隔，例如：转语，复读鸡" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [[NSUserDefaults standardUserDefaults] stringForKey:@"WeChatReuseHiddenMenuTitles"] ?: @"";
        tf.placeholder = @"例如：转语，复读鸡";
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = alert.textFields.firstObject.text ?: @"";
        [[NSUserDefaults standardUserDefaults] setObject:text forKey:@"WeChatReuseHiddenMenuTitles"];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)reuseCopyFeatureDiag {
    NSString *d = [[NSUserDefaults standardUserDefaults] stringForKey:@"WeChatReuseFeatureDiag"] ?: @"";
    NSString *head = [NSString stringWithFormat:@"WeChatReuse %@ 功能诊断\n开关 原群名=%d 头像=%d 定位=%d 搜索=%d 右滑=%@ 左滑=%@\n",
        kReusePluginVersion, ReuseHideGroupOrigNameEnabled(), ReuseRoundAvatarEnabled(), ReuseQuoteLocateEnabled(),
        ReuseChatSearchButtonEnabled(), ReuseSwipeActionName(NO), ReuseSwipeActionName(YES)];
    [UIPasteboard generalPasteboard].string = [head stringByAppendingString:d];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"已复制" message:@"粘贴发给我就行。" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)reuseShowSwipePickerLeft:(BOOL)left {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:left ? @"左滑消息" : @"右滑消息" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in @[@"无", @"引用", @"复读", @"复用"]) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[NSUserDefaults standardUserDefaults] setObject:name forKey:left ? @"WeChatReuseSwipeLeftAction" : @"WeChatReuseSwipeRightAction"];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// r17：查找聊天面板的圆角 / 打开关闭动画（面板左上角设置小窗里的滑杆可以 16~56 任意调，这里给几个常用值）
- (void)reuseShowSearchRadiusPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"面板圆角" message:@"在面板左上角的设置按钮里可以用滑杆细调。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSNumber *n in @[@0, @16, @24, @32, @40, @48, @56]) {
        NSString *name = n.intValue == 0 ? @"自动" : [NSString stringWithFormat:@"%d", n.intValue];
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [[NSUserDefaults standardUserDefaults] setFloat:n.floatValue forKey:@"WeChatReuseSearchPanelRadius"];
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)reuseShowSearchAnimPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"打开/关闭动画" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = @[@"浮现", @"弹簧"];
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:names[(NSUInteger)i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [[NSUserDefaults standardUserDefaults] setInteger:i forKey:@"WeChatReuseSearchPanelAnim"];
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)reuseShowSwipeRightPicker { [self reuseShowSwipePickerLeft:NO]; }
- (void)reuseShowSwipeLeftPicker { [self reuseShowSwipePickerLeft:YES]; }
- (void)reuseShowSelfLightBubbleColorPicker { [self reuseShowBubbleColorPickerForSelf:YES dark:NO]; }
- (void)reuseShowSelfDarkBubbleColorPicker { [self reuseShowBubbleColorPickerForSelf:YES dark:YES]; }
- (void)reuseShowOtherLightBubbleColorPicker { [self reuseShowBubbleColorPickerForSelf:NO dark:NO]; }
- (void)reuseShowOtherDarkBubbleColorPicker { [self reuseShowBubbleColorPickerForSelf:NO dark:YES]; }
- (void)reuseShowBubbleColorPickerForSelf:(BOOL)isSelf dark:(BOOL)dark {
    NSString *key = ReuseBubbleColorKey(isSelf, dark);
    NSString *title = [NSString stringWithFormat:@"%@气泡 · %@", isSelf ? @"我的" : @"对方", dark ? @"深色模式" : @"浅色模式"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in (dark ? ReuseBubbleDarkColorNames() : ReuseBubbleColorNames())) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[NSUserDefaults standardUserDefaults] setObject:name forKey:key];
            [weakSelf.tableView reloadData];
            ReuseBubbleRefreshVisible();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"自定义…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIColorPickerViewController *p = [[UIColorPickerViewController alloc] init];
        p.supportsAlpha = NO;
        p.title = title;
        UIColor *cur = ReuseBubbleCustomColor(isSelf, dark);
        if (cur) p.selectedColor = cur;
        p.delegate = weakSelf;
        objc_setAssociatedObject(p, &kReuseBubblePickerSideKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [weakSelf presentViewController:p animated:YES completion:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)reuseSaveBubbleColorFromPicker:(UIColorPickerViewController *)p {
    NSString *key = objc_getAssociatedObject(p, &kReuseBubblePickerSideKey);
    if (!key.length) return;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![p.selectedColor getRed:&r green:&g blue:&b alpha:&a]) return;
    NSString *hex = [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(MIN(MAX(r, 0), 1) * 255), (int)lround(MIN(MAX(g, 0), 1) * 255), (int)lround(MIN(MAX(b, 0), 1) * 255)];
    [[NSUserDefaults standardUserDefaults] setObject:hex forKey:key];
    [self.tableView reloadData];
    ReuseBubbleRefreshVisible();
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)p { [self reuseSaveBubbleColorFromPicker:p]; }
- (void)colorPickerViewController:(UIColorPickerViewController *)p didSelectColor:(UIColor *)color continuously:(BOOL)continuously {
    if (!continuously) [self reuseSaveBubbleColorFromPicker:p];
}
- (void)onReuseSettingSwitchFlipped:(UISwitch *)sw {
    NSString *key = nil;
    switch (sw.tag) {
        case 0: key = @"WeChatReuseEnabled"; break;
        case 1: key = @"WeChatReusePlusLongPressEnabled"; break;
        case 2: key = @"WeChatReusePlusSwipeClearEnabled"; break;
        case 3: key = @"WeChatReuseClownEnabled"; break;
        case 5: key = @"WeChatReuseSmoothCursorEnabled"; break;
        case 19: key = @"WeChatReuseAntiRecallEnabled"; break;
        case 30: key = @"WeChatReuseRoundBubbleEnabled"; break;
        case 40: key = @"WeChatReuseMsgSortEnabled"; break;
        case 41: key = @"WeChatReuseHideScreenshotForward"; break;
        case 42: key = @"WeChatReuseHideGroupOrigName"; break;
        case 43: key = @"WeChatReuseRoundAvatar"; break;
        case 44: key = @"WeChatReuseQuoteLocate"; break;
        case 45: key = @"WeChatReuseChatSearchButton"; break;
        case 47: key = @"WeChatReuseInputSwipe"; break;
        case 48: key = @"WeChatReuseEdgeBack"; break;
        case 49: key = @"WeChatReuseNoSeparator"; break;
        case 50: key = @"WeChatReuseQuoteRound"; break;
        case 51: key = @"WeChatReuseSearchPanel"; break;
        case 52: key = @"WeChatReuseSearchLocateEmbed"; break;   // r16：定位到聊天位置时把聊天页套进卡片（默认关 = 面板下滑收起）
        case 53: key = @"WeChatReuseSearchPanelSwipeBack"; break;   // r17：面板右滑返回（默认关）
        case 54: key = @"WeChatReuseSearchNoteNative"; break;       // r26：笔记原生显示（默认关）
        case 55: key = @"WeChatReuseNewMsgPillGlass"; break;        // r26：新消息提示玻璃（默认关）
        case 56: key = @"WeChatReuseEdgeBackNative"; break;         // r26：边缘返回用系统过渡（默认关）
        default: return;
    }
    NSString *before = ReuseSwitchStatesString();
    [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:key];
    [[NSUserDefaults standardUserDefaults] synchronize];
    ReuseDiagLog([NSString stringWithFormat:@"switch tag=%ld -> %d\n  before %@\n  after  %@", (long)sw.tag, sw.isOn, before, ReuseSwitchStatesString()]);
    // 0.0-1：依赖这个开关的行跟着变灰/恢复（等开关动画走完再刷）。
    __weak typeof(self) weakSelf = self;
    // 0.0-7 r2：不再整表 reloadData（会把别的开关的外观一起重置），只刷依赖开关的非开关行（变灰/恢复）
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) ss = weakSelf;
        if (!ss) return;
        NSMutableArray *ips = [NSMutableArray array];
        NSArray *secs = [ss reuseSections];
        for (NSUInteger si = 0; si < secs.count; si++) {
            NSArray *rs = secs[si][@"rows"];
            for (NSUInteger ri = 0; ri < rs.count; ri++) {
                NSDictionary *r = rs[ri];
                if (r[@"dep"] && ![r[@"k"] isEqualToString:@"sw"]) [ips addObject:[NSIndexPath indexPathForRow:(NSInteger)ri inSection:(NSInteger)si]];
            }
        }
        if (ips.count) [ss.tableView reloadRowsAtIndexPaths:ips withRowAnimation:UITableViewRowAnimationNone];
    });
    if (sw.tag == 30) ReuseBubbleRefreshVisible();
    // 防撤回开关切了立刻刷新可见消息的「已撤回」标签。
    if (sw.tag == 19) ReuseAntiRecallRefreshVisibleLabels();
    // 平滑光标开关：切了立刻生效，不用等下次进聊天页。
    // 关：一次性拆掉所有窗口的光标（聊天、朋友圈、搜索、评论……）；
    // 开：聊天输入框立刻装上，其他窗口点进去打字时由通用 hook 装。
    if (sw.tag == 5) {
        if (sw.isOn) {
            UITextView *tv = ReuseFindChatInputTextView();
            if (tv) ReuseSmoothCursorSetup(tv);
        } else {
            ReuseSmoothCursorTeardownAll();
        }
    }
}

// v48：菜单背景颜色选择——点 (3,4) 弹出 12 种预设，选了立刻存，
// 下次长按消息弹菜单就用新颜色（深浅还是上面两个滑杆管）。
- (void)reuseShowMenuBgColorPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"菜单背景颜色" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in ReuseMenuBgColorNames()) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[NSUserDefaults standardUserDefaults] setObject:name forKey:@"WeChatReuseMenuBgColor"];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
// v74：已撤回标签颜色选择——点 (0,6) 弹出预设，选了立刻存并刷新标签。
- (void)reuseShowAntiRecallColorPicker {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已撤回标签颜色" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *name in ReuseAntiRecallLabelColorNames()) {
        [alert addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[NSUserDefaults standardUserDefaults] setObject:name forKey:@"WeChatReuseAntiRecallLabelColor"];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [weakSelf.tableView reloadData];
            ReuseAntiRecallRefreshVisibleLabels();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

// 在窗口 VC 树里找设置页（NewSettingViewController）。
static UIViewController *ReuseFindSettingsVC(void) {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            UIViewController *vc = ReuseFindVC(w.rootViewController, @"NewSettingViewController");
            if (vc) return vc;
        }
    }
    return nil;
}

// 推二级设置页（带去重：一次点按可能同时走 sel 和 didSelectRow 两条路）。
static BOOL gReuseRestoreKeyboard = NO;  // v43：长按+推设置页前键盘是不是开着，返回时要不要弹回来。

// ---------- 0.0-3：长按加号 / 神秘入口 → 液态玻璃悬浮面板 ----------
// 参照抖音插件的双指面板：聊天页中间弹一张悬浮卡片，卡片本身是系统液态玻璃
// （UIGlassEffect，iOS 26 起，运行时查找；更低的系统用系统材质毛玻璃）。
// 卡片里自带导航：首页 7 个分类，点进去在卡片里推二级页，面板上任意位置右滑返回。
// 打开从 88% 弹性放大，点外面或 ✕ 关闭。二级页直接复用设置页的行表和单元格，
// 设置键全部不变。
static UIColor *ReusePanelDyn(UIColor *light, UIColor *dark) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark ? dark : light;
    }];
}
static UIVisualEffect *ReuseLiquidGlassEffect(void) {
    Class gc = NSClassFromString(@"UIGlassEffect");
    SEL sel = NSSelectorFromString(@"effectWithStyle:");
    if (gc && [gc respondsToSelector:sel]) {
        @try {
            id eff = ((id (*)(id, SEL, NSInteger))objc_msgSend)(gc, sel, 0);
            if ([eff isKindOfClass:[UIVisualEffect class]]) return eff;
        } @catch (__unused NSException *e) {}
    }
    return nil;
}
// ================= r26：主面板和所有子页卡片同一套玻璃底 =================
// 设备上主面板比子页透：子页里微信留下的整块底色（深色模式下不是近白，r25 不清）叠在玻璃上更密。
// 统一：同一个效果对象、同一个淡色（contentView 底色）、alpha 1、玻璃自己不加底色；子页里整块底色（不只近白）都清掉，密度全由这一个淡色给。
static UIVisualEffect *gReuseSearchPanelEffect = nil;
static UIColor *gReuseSearchPanelTint = nil;
static const CGFloat kReuseSearchPanelGlassAlpha = 1.0;
static UIVisualEffect *ReuseSearchPanelGlassEffect(void) {
    if (!gReuseSearchPanelEffect) gReuseSearchPanelEffect = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    return gReuseSearchPanelEffect;
}
static UIColor *ReuseSearchPanelGlassTint(void) {
    if (!gReuseSearchPanelTint) gReuseSearchPanelTint = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0 alpha:0.22] : [UIColor colorWithWhite:1 alpha:0.18];
    }];
    return gReuseSearchPanelTint;
}
// 返回改了几处（0 = 已经一样）
static NSUInteger ReuseSearchPanelGlassApply(UIView *v) {
    if (![v isKindOfClass:[UIVisualEffectView class]]) return 0;
    UIVisualEffectView *ev = (UIVisualEffectView *)v;
    NSUInteger n = 0;
    UIVisualEffect *e = ReuseSearchPanelGlassEffect();
    if (ev.effect != e) { ev.effect = e; n++; }
    if (ev.backgroundColor) { ev.backgroundColor = nil; n++; }
    UIColor *t = ReuseSearchPanelGlassTint();
    if (ev.contentView.backgroundColor != t) { ev.contentView.backgroundColor = t; n++; }
    if (fabs(ev.alpha - kReuseSearchPanelGlassAlpha) > 0.001 && ev.alpha > 0.5) { ev.alpha = kReuseSearchPanelGlassAlpha; n++; }   // 动画里淡出的（<0.5）不动
    return n;
}
static UIViewController *ReusePanelOwner(UIViewController *vc);
static void ReusePanelStyleTable(UITableView *tv) {
    tv.backgroundColor = [UIColor clearColor];
    tv.backgroundView = nil;
    tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    tv.showsVerticalScrollIndicator = NO;
    tv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    tv.contentInset = UIEdgeInsetsMake(2, 0, 14, 0);
    if (@available(iOS 15.0, *)) tv.sectionHeaderTopPadding = 0;
}
// 每行一张 14pt 小圆角卡片，上下各留 3pt 缝。
static void ReusePanelStyleCell(ReuseSettingCell *c) {
    c.backgroundColor = [UIColor clearColor];
    c.contentYOffset = 3;
    c.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);
    if (![c.backgroundView.subviews.firstObject isKindOfClass:[UIView class]] || c.backgroundView.tag != 9301) {
        UIView *holder = [[UIView alloc] init];
        holder.tag = 9301;
        // r6：iOS 26 每行也是液态玻璃卡片；更早的系统还是半透明白卡片
        UIVisualEffect *rowGlass = ReuseLiquidGlassEffect();
        UIView *card = rowGlass ? [[UIVisualEffectView alloc] initWithEffect:rowGlass] : [[UIView alloc] init];
        card.userInteractionEnabled = NO;
        card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        card.layer.cornerRadius = 14;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        if (!rowGlass) card.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:1 alpha:0.62], [UIColor colorWithWhite:1 alpha:0.10]);
        [holder addSubview:card];
        c.backgroundView = holder;
        UIView *selHolder = [[UIView alloc] init];
        selHolder.tag = 9301;
        UIView *selCard = [[UIView alloc] init];
        selCard.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        selCard.layer.cornerRadius = 14;
        selCard.layer.cornerCurve = kCACornerCurveContinuous;
        selCard.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:0.85 alpha:0.7], [UIColor colorWithWhite:1 alpha:0.18]);
        [selHolder addSubview:selCard];
        c.selectedBackgroundView = selHolder;
    }
    for (UIView *h in @[c.backgroundView, c.selectedBackgroundView]) {
        UIView *card = h.subviews.firstObject;
        card.frame = CGRectInset(CGRectMake(0, 0, MAX(h.bounds.size.width, 1), MAX(h.bounds.size.height, 1)), 0, 3);
    }
}
// 页面顶栏：左返回（二级页）、中间标题（可带副标题）、右 ✕。
static UIButton *ReusePanelRoundButton(NSString *symbol, void (^handler)(void)) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithHandler:^(__unused UIAction *a) { if (handler) handler(); }]];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold];
    [b setImage:[UIImage systemImageNamed:symbol withConfiguration:cfg] forState:UIControlStateNormal];
    b.tintColor = [UIColor labelColor];
    b.layer.cornerRadius = 15;
    b.frame = CGRectMake(0, 0, 30, 30);
    UIVisualEffect *bg = ReuseLiquidGlassEffect();   // r6：✕ / 返回按钮也用液态玻璃
    if (bg) {
        UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:bg];
        gv.frame = b.bounds;
        gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        gv.userInteractionEnabled = NO;
        gv.layer.cornerRadius = 15;
        [b insertSubview:gv atIndex:0];
        dispatch_async(dispatch_get_main_queue(), ^{ if (b.imageView) [b bringSubviewToFront:b.imageView]; });
    } else {
        b.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:0 alpha:0.06], [UIColor colorWithWhite:1 alpha:0.14]);
    }
    return b;
}
static UIView *ReusePanelHeaderBar(UIViewController *vc, NSString *title, NSString *subtitle, BOOL showBack) {
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 340, 56)];
    bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UILabel *t = [[UILabel alloc] init];
    t.text = title;
    t.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    t.textAlignment = NSTextAlignmentCenter;
    t.tag = 9401;
    [bar addSubview:t];
    if (subtitle.length) {
        UILabel *s = [[UILabel alloc] init];
        s.text = subtitle;
        s.font = [UIFont systemFontOfSize:11];
        s.textColor = [UIColor secondaryLabelColor];
        s.textAlignment = NSTextAlignmentCenter;
        s.tag = 9402;
        [bar addSubview:s];
    }
    __weak UIViewController *weakVC = vc;
    UIButton *close = ReusePanelRoundButton(@"xmark", ^{
        UIViewController *owner = ReusePanelOwner(weakVC);
        [owner dismissViewControllerAnimated:YES completion:nil];
    });
    close.tag = 9403;
    [bar addSubview:close];
    if (showBack) {
        UIButton *back = ReusePanelRoundButton(@"chevron.left", ^{ [weakVC.navigationController popViewControllerAnimated:YES]; });
        back.tag = 9404;
        [bar addSubview:back];
    }
    return bar;
}
// r5：首页顶栏加自己的头像（tag 9405）：头像 + 右边两行左对齐文字，作为一个整体居中
static void ReusePanelHeaderAddAvatar(UIView *bar, UIImage *img) {
    if (!bar || !img) return;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    iv.layer.cornerRadius = MIN(ReuseAvatarCornerRadius(), 20);
    iv.layer.cornerCurve = kCACornerCurveContinuous;
    iv.tag = 9405;
    [bar addSubview:iv];
    ((UILabel *)[bar viewWithTag:9401]).textAlignment = NSTextAlignmentLeft;
    ((UILabel *)[bar viewWithTag:9402]).textAlignment = NSTextAlignmentLeft;
}
static void ReusePanelLayoutHeaderBar(UIView *bar, CGFloat width) {
    bar.frame = CGRectMake(0, 0, width, 56);
    UILabel *t = (UILabel *)[bar viewWithTag:9401];
    UILabel *s = (UILabel *)[bar viewWithTag:9402];
    UIView *av = [bar viewWithTag:9405];
    if (av) {
        CGFloat avS = 40, gap = 10, maxText = width - 112 - avS - gap;
        CGFloat tw = MIN(maxText, ceil([t sizeThatFits:CGSizeMake(CGFLOAT_MAX, 21)].width));
        CGFloat sw2 = s ? MIN(maxText, ceil([s sizeThatFits:CGSizeMake(CGFLOAT_MAX, 14)].width)) : 0;
        CGFloat textW = MAX(tw, sw2);
        CGFloat x0 = floor((width - (avS + gap + textW)) / 2.0);
        av.frame = CGRectMake(x0, 8, avS, avS);
        CGFloat tx = x0 + avS + gap;
        // r6：按两行字体的实际行高 + 2pt 行距算整块高度，整块中线对准头像中线
        CGFloat midY = CGRectGetMidY(av.frame);
        CGFloat th = ceil(t.font.lineHeight), sh = s ? ceil(s.font.lineHeight) : 0, lg = s ? 2 : 0;
        CGFloat top = round(midY - (th + lg + sh) / 2.0);
        t.frame = CGRectMake(tx, top, textW, th);
        if (s) s.frame = CGRectMake(tx, top + th + lg, textW, sh);
    } else if (s) {
        t.frame = CGRectMake(56, 11, width - 112, 21);
        s.frame = CGRectMake(56, 32, width - 112, 14);
    } else {
        t.frame = CGRectMake(56, 17, width - 112, 22);
    }
    [bar viewWithTag:9403].frame = CGRectMake(width - 16 - 30, 13, 30, 30);
    [bar viewWithTag:9404].frame = CGRectMake(16, 13, 30, 30);
}
static UILabel *ReusePanelFooterLabel(NSString *text) {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.numberOfLines = 0;
    l.font = [UIFont systemFontOfSize:12];
    l.textColor = [UIColor secondaryLabelColor];
    return l;
}
static void ReusePanelLayoutFooter(UITableView *tv, UILabel *l) {
    if (!l) return;
    CGFloat w = tv.bounds.size.width;
    CGSize sz = [l sizeThatFits:CGSizeMake(w - 24, CGFLOAT_MAX)];
    CGFloat h = l.text.length ? ceil(sz.height) + 16 : 1;
    UIView *holder = tv.tableFooterView;
    if (!holder || holder.tag != 9501) {
        holder = [[UIView alloc] init];
        holder.tag = 9501;
        [holder addSubview:l];
    }
    if (fabs(holder.bounds.size.height - h) > 0.5 || fabs(holder.bounds.size.width - w) > 0.5 || tv.tableFooterView != holder) {
        holder.frame = CGRectMake(0, 0, w, h);
        l.frame = CGRectMake(12, 8, w - 24, h - 16);
        tv.tableFooterView = holder;
    }
}

// 二级页：设置页的子类，只显示一个分类，背景透明、行做成小卡片。
@interface ReusePanelPageController : ReuseSettingsViewController
@property (nonatomic, assign) NSInteger reuseSectionIndex;
@property (nonatomic, strong) UIView *reuseHeaderBar;
@property (nonatomic, strong) UILabel *reuseFooterLabel;
@end
@implementation ReusePanelPageController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.reuseEmbedded = YES;
    self.reuseBgGradient = nil;
    self.reuseBgMilk = nil;
    [self.tableView removeFromSuperview];
    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    ReusePanelStyleTable(tv);
    tv.dataSource = self;
    tv.delegate = self;
    [self.view addSubview:tv];
    self.tableView = tv;
    self.view.backgroundColor = [UIColor clearColor];
    NSDictionary *sec = [super reuseSections][self.reuseSectionIndex];
    self.reuseHeaderBar = ReusePanelHeaderBar(self, sec[@"h"], nil, YES);
    [self.view addSubview:self.reuseHeaderBar];
    self.reuseFooterLabel = ReusePanelFooterLabel(sec[@"f"]);
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    ReusePanelLayoutHeaderBar(self.reuseHeaderBar, b.size.width);
    self.tableView.frame = CGRectMake(12, 56, b.size.width - 24, b.size.height - 56);
    ReusePanelLayoutFooter(self.tableView, self.reuseFooterLabel);
}
- (NSArray<NSDictionary *> *)reuseSections {
    NSArray *all = [super reuseSections];
    if (self.reuseSectionIndex < 0 || self.reuseSectionIndex >= (NSInteger)all.count) return @[];
    return @[all[self.reuseSectionIndex]];
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return nil; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s { return nil; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return [super tableView:tv heightForRowAtIndexPath:ip] + 6;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [super tableView:tv cellForRowAtIndexPath:ip];
    if ([c isKindOfClass:[ReuseSettingCell class]]) ReusePanelStyleCell((ReuseSettingCell *)c);
    return c;
}
@end

// 首页：7 个分类，每行图标 + 名字 + 箭头。
@interface ReusePanelRootController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *reuseHeaderBar;
@property (nonatomic, strong) UILabel *reuseFooterLabel;
@property (nonatomic, strong) NSArray<NSDictionary *> *reuseSections;
@end
@implementation ReusePanelRootController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    ReuseSettingsViewController *model = [[ReuseSettingsViewController alloc] init];
    self.reuseSections = [model reuseSections];
    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    ReusePanelStyleTable(tv);
    tv.dataSource = self;
    tv.delegate = self;
    [self.view addSubview:tv];
    self.tableView = tv;
    NSString *nick = ReuseSelfNickName();
    self.reuseHeaderBar = ReusePanelHeaderBar(self, nick.length ? nick : @"WeChatReuse",
        [NSString stringWithFormat:@"微信聊天增强 · %@", kReusePluginVersion], NO);
    @try {
        NSString *usr = nil;
        ReuseSelfHeadInfo(&usr, NULL);
        UIImage *av = ReuseSelfAvatarImage(self, usr);
        ReuseDiagLog([NSString stringWithFormat:@"panel avatar %@", av ? @"ok" : @"none"]);
        ReusePanelHeaderAddAvatar(self.reuseHeaderBar, av);
    } @catch (__unused NSException *e) {}
    [self.view addSubview:self.reuseHeaderBar];
    self.reuseFooterLabel = ReusePanelFooterLabel(@"所有设置即改即生效，无需重启微信");
    self.reuseFooterLabel.textAlignment = NSTextAlignmentCenter;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    ReusePanelLayoutHeaderBar(self.reuseHeaderBar, b.size.width);
    self.tableView.frame = CGRectMake(12, 56, b.size.width - 24, b.size.height - 56);
    ReusePanelLayoutFooter(self.tableView, self.reuseFooterLabel);
}
+ (NSDictionary *)reuseCategoryIcon:(NSString *)name {
    static NSDictionary *m = nil;
    if (!m) m = @{
        @"输入框": @[@"keyboard", ReuseAccentColor()],
        @"防撤回": @[@"arrow.uturn.backward.circle", ReuseAccentColor()],
        @"小丑改消息": @[@"theatermasks", ReuseAccentColor()],
        @"光标": @[@"character.cursor.ibeam", ReuseAccentColor()],
        @"长按菜单": @[@"hand.tap", ReuseAccentColor()],
        @"聊天页面": @[@"bubble.left.and.bubble.right", ReuseAccentColor()],
        @"会话列表": @[@"list.bullet.rectangle", ReuseAccentColor()],
    };
    NSArray *v = m[name];
    return v ? @{@"i": v[0], @"c": v[1]} : @{@"i": @"gearshape", @"c": ReuseAccentColor()};
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.reuseSections.count; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip { return kReuseCellTopH + 6; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    ReuseSettingCell *c = [tv dequeueReusableCellWithIdentifier:@"reusePanelCat"];
    if (!c) c = [[ReuseSettingCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"reusePanelCat"];
    NSString *name = self.reuseSections[ip.row][@"h"];
    NSDictionary *icon = [[self class] reuseCategoryIcon:name];
    c.iconView.image = ReuseSettingsTile(icon[@"i"], icon[@"c"]);
    c.titleLabel.text = name;
    c.slider.hidden = YES;
    c.badgeLabel.hidden = YES;
    c.detailLabel.hidden = YES;
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    ReusePanelStyleCell(c);
    [c setNeedsLayout];
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    ReusePanelPageController *page = [[ReusePanelPageController alloc] init];
    page.reuseSectionIndex = ip.row;
    [self.navigationController pushViewController:page animated:YES];
}
@end

// 卡片内推页动画：新页从右边滑进，旧页往左退 30% 并淡出（不露黑底）；
// 返回反过来，可以跟手。
@interface ReusePanelNavAnimator : NSObject <UIViewControllerAnimatedTransitioning>
@property (nonatomic, assign) BOOL push;
@end
@implementation ReusePanelNavAnimator
- (NSTimeInterval)transitionDuration:(id<UIViewControllerContextTransitioning>)ctx { return 0.34; }
- (void)animateTransition:(id<UIViewControllerContextTransitioning>)ctx {
    UIView *container = [ctx containerView];
    UIViewController *fromVC = [ctx viewControllerForKey:UITransitionContextFromViewControllerKey];
    UIViewController *toVC = [ctx viewControllerForKey:UITransitionContextToViewControllerKey];
    UIView *from = fromVC.view, *to = toVC.view;
    CGFloat w = container.bounds.size.width;
    to.frame = [ctx finalFrameForViewController:toVC];
    if (self.push) {
        [container addSubview:to];
        to.transform = CGAffineTransformMakeTranslation(w, 0);
    } else {
        [container insertSubview:to belowSubview:from];
        to.transform = CGAffineTransformMakeTranslation(-w * 0.3, 0);
        to.alpha = 0;
    }
    BOOL interactive = [ctx isInteractive];
    UIViewAnimationOptions opt = interactive ? UIViewAnimationOptionCurveLinear : UIViewAnimationOptionCurveEaseOut;
    BOOL push = self.push;
    [UIView animateWithDuration:[self transitionDuration:ctx] delay:0 options:opt animations:^{
        if (push) {
            from.transform = CGAffineTransformMakeTranslation(-w * 0.3, 0);
            from.alpha = 0;
            to.transform = CGAffineTransformIdentity;
        } else {
            from.transform = CGAffineTransformMakeTranslation(w, 0);
            to.transform = CGAffineTransformIdentity;
            to.alpha = 1;
        }
    } completion:^(__unused BOOL f) {
        BOOL cancelled = [ctx transitionWasCancelled];
        from.transform = CGAffineTransformIdentity;
        from.alpha = 1;
        to.transform = CGAffineTransformIdentity;
        to.alpha = 1;
        if (cancelled) [to removeFromSuperview];
        [ctx completeTransition:!cancelled];
    }];
}
@end

// 悬浮面板本体。
@interface ReusePanelController : UIViewController <UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning, UINavigationControllerDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *reuseDim;
@property (nonatomic, strong) UIView *reuseShadow;
@property (nonatomic, strong) UIView *reuseCard;
@property (nonatomic, strong) UIVisualEffectView *reuseGlass;   // r6：iOS 26 液态玻璃本体，放在卡片外面（不被裁）
@property (nonatomic, strong) UINavigationController *reuseNav;
@property (nonatomic, strong) UIPercentDrivenInteractiveTransition *reuseInteractive;
@property (nonatomic, assign) BOOL reusePresenting;
@property (nonatomic, strong) UISelectionFeedbackGenerator *reuseBackTick;
@property (nonatomic, assign) BOOL reuseBackPastLine;
@end
static UIViewController *ReusePanelOwner(UIViewController *vc) {
    for (UIViewController *p = vc; p; p = p.parentViewController) {
        if ([p isKindOfClass:[ReusePanelController class]]) return p;
    }
    return nil;
}
@implementation ReusePanelController
- (instancetype)init {
    if ((self = [super init])) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.transitioningDelegate = self;
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.reuseDim = [[UIView alloc] initWithFrame:self.view.bounds];
    self.reuseDim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.reuseDim.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:0 alpha:0.18], [UIColor colorWithWhite:0 alpha:0.35]);
    [self.reuseDim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(reuseClose)]];
    [self.view addSubview:self.reuseDim];
    // 阴影单独一层（卡片要裁圆角，裁了就没阴影）。
    self.reuseShadow = [[UIView alloc] init];
    self.reuseShadow.userInteractionEnabled = NO;
    self.reuseShadow.layer.shadowColor = [UIColor blackColor].CGColor;
    self.reuseShadow.layer.shadowOpacity = 0.22;
    self.reuseShadow.layer.shadowRadius = 24;
    self.reuseShadow.layer.shadowOffset = CGSizeMake(0, 10);
    [self.view addSubview:self.reuseShadow];
    // 卡片：圆角裁切容器（液态玻璃自己不认 layer 圆角，必须外面裁）。
    self.reuseCard = [[UIView alloc] init];
    self.reuseCard.layer.cornerRadius = 30;
    self.reuseCard.layer.cornerCurve = kCACornerCurveContinuous;
    self.reuseCard.clipsToBounds = YES;
    self.reuseCard.layer.borderWidth = 0.8;
    self.reuseCard.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
    [self.view addSubview:self.reuseCard];
    UIVisualEffect *glass = ReuseLiquidGlassEffect();
    if (glass) {
        // r6：真液态玻璃。玻璃视图自己做圆角，不放进裁切容器、不加白边/白底/高光，边缘折射和高光才出得来。
        // 卡片只负责裁内容（表格滚动不出圆角），本身透明。
        self.reuseShadow.layer.shadowOpacity = 0.12;
        self.reuseCard.layer.borderWidth = 0;
        UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:glass];
        gv.userInteractionEnabled = NO;
        gv.layer.cornerRadius = 30;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        [self.view insertSubview:gv belowSubview:self.reuseCard];
        self.reuseGlass = gv;
    }
    UIVisualEffectView *bg = glass ? nil : [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
    if (bg) {
    bg.frame = self.reuseCard.bounds;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    bg.userInteractionEnabled = NO;
    // 淡淡一层底色 + 顶部高光，聊天背景花的时候字也看得清。
    UIView *tint = [[UIView alloc] initWithFrame:bg.bounds];
    tint.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tint.backgroundColor = ReusePanelDyn([UIColor colorWithWhite:1 alpha:0.28], [UIColor colorWithWhite:0 alpha:0.22]);
    CAGradientLayer *sheen = [CAGradientLayer layer];
    sheen.colors = @[(__bridge id)[UIColor colorWithWhite:1 alpha:0.22].CGColor, (__bridge id)[UIColor colorWithWhite:1 alpha:0].CGColor];
    sheen.startPoint = CGPointMake(0.5, 0);
    sheen.endPoint = CGPointMake(0.5, 0.3);
    sheen.frame = CGRectMake(0, 0, 2000, 2000);
    [tint.layer addSublayer:sheen];
    [bg.contentView addSubview:tint];
    [self.reuseCard addSubview:bg];
    }

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[[ReusePanelRootController alloc] init]];
    [nav setNavigationBarHidden:YES animated:NO];
    nav.delegate = self;
    nav.view.backgroundColor = [UIColor clearColor];
    nav.interactivePopGestureRecognizer.enabled = NO;
    [self addChildViewController:nav];
    nav.view.frame = self.reuseCard.bounds;
    nav.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.reuseCard addSubview:nav.view];
    [nav didMoveToParentViewController:self];
    self.reuseNav = nav;
    // 面板上任意位置右滑返回。
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(reuseBackPan:)];
    pan.delegate = self;
    [nav.view addGestureRecognizer:pan];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    UIEdgeInsets sa = self.view.safeAreaInsets;
    CGFloat w = MIN(CGRectGetWidth(b) - 40, 340);
    CGFloat h = MIN(CGRectGetHeight(b) - sa.top - sa.bottom - 160, 560);
    h = MAX(h, 340);
    CGPoint c = CGPointMake(CGRectGetMidX(b), sa.top + (CGRectGetHeight(b) - sa.top - sa.bottom) / 2.0);
    self.reuseCard.bounds = CGRectMake(0, 0, w, h);
    self.reuseCard.center = c;
    self.reuseShadow.bounds = self.reuseCard.bounds;
    self.reuseShadow.center = c;
    self.reuseShadow.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.reuseShadow.bounds cornerRadius:30].CGPath;
    if (self.reuseGlass && CGAffineTransformIsIdentity(self.reuseCard.transform)) {
        self.reuseGlass.bounds = self.reuseCard.bounds;
        self.reuseGlass.center = c;
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev];
    if (self.reuseGlass) return;
    self.reuseCard.layer.borderColor = [UIColor colorWithWhite:1 alpha:self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.22 : 0.45].CGColor;
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    // 长按加号前键盘开着的，关面板后弹回来（面板盖在聊天页上，聊天页不会再走 viewDidAppear）。
    if (gReuseRestoreKeyboard) {
        gReuseRestoreKeyboard = NO;
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                UITextView *tv = ReuseFindChatInputTextView();
                if (tv) [tv becomeFirstResponder];
            } @catch (__unused NSException *e) {}
        });
    }
}
- (void)reuseClose { [self dismissViewControllerAnimated:YES completion:nil]; }

// 右滑返回
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    if (self.reuseNav.viewControllers.count < 2) return NO;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:g.view];
    return v.x > 0 && fabs(v.x) > fabs(v.y) * 1.2;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    for (UIView *v = touch.view; v && v != g.view; v = v.superview) {
        if ([v isKindOfClass:[UISlider class]] || [v isKindOfClass:[UISwitch class]]) return NO;
    }
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return [other.view isKindOfClass:[UITableView class]];
}
- (void)reuseBackPan:(UIPanGestureRecognizer *)pan {
    CGFloat w = MAX(pan.view.bounds.size.width, 1);
    CGFloat p = MIN(MAX([pan translationInView:pan.view].x / w, 0), 1);
    switch (pan.state) {
        case UIGestureRecognizerStateBegan: {
            // 0.0-4：右滑返回的振动——开始轻震，划过返回线再轻点一下，松手返回成功再震一下。
            UIImpactFeedbackGenerator *imp = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [imp impactOccurred];
            self.reuseBackTick = [UISelectionFeedbackGenerator new];
            [self.reuseBackTick prepare];
            self.reuseBackPastLine = NO;
            self.reuseInteractive = [[UIPercentDrivenInteractiveTransition alloc] init];
            [self.reuseNav popViewControllerAnimated:YES];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            [self.reuseInteractive updateInteractiveTransition:p];
            BOOL past = p > 0.35;
            if (past != self.reuseBackPastLine) {
                self.reuseBackPastLine = past;
                [self.reuseBackTick selectionChanged];
                [self.reuseBackTick prepare];
            }
            break;
        }
        case UIGestureRecognizerStateEnded: {
            CGFloat vx = [pan velocityInView:pan.view].x;
            if (p > 0.35 || vx > 600) {
                [self.reuseInteractive finishInteractiveTransition];
                UIImpactFeedbackGenerator *imp = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft];
                [imp impactOccurred];
            }
            else [self.reuseInteractive cancelInteractiveTransition];
            self.reuseInteractive = nil;
            break;
        }
        default:
            [self.reuseInteractive cancelInteractiveTransition];
            self.reuseInteractive = nil;
            break;
    }
}
- (id<UIViewControllerAnimatedTransitioning>)navigationController:(UINavigationController *)nc animationControllerForOperation:(UINavigationControllerOperation)op fromViewController:(UIViewController *)fromVC toViewController:(UIViewController *)toVC {
    if (op == UINavigationControllerOperationNone) return nil;
    ReusePanelNavAnimator *a = [ReusePanelNavAnimator new];
    a.push = (op == UINavigationControllerOperationPush);
    return a;
}
- (id<UIViewControllerInteractiveTransitioning>)navigationController:(UINavigationController *)nc interactionControllerForAnimationController:(id<UIViewControllerAnimatedTransitioning>)ac {
    return self.reuseInteractive;
}

// 面板弹出 / 收起
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForPresentedController:(UIViewController *)p presentingController:(UIViewController *)pc sourceController:(UIViewController *)s {
    self.reusePresenting = YES; return self;
}
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForDismissedController:(UIViewController *)d {
    self.reusePresenting = NO; return self;
}
- (NSTimeInterval)transitionDuration:(id<UIViewControllerContextTransitioning>)ctx { return self.reusePresenting ? 0.5 : 0.28; }
- (void)animateTransition:(id<UIViewControllerContextTransitioning>)ctx {
    UIView *container = [ctx containerView];
    NSMutableArray *parts = [NSMutableArray arrayWithObjects:self.reuseCard, self.reuseShadow, nil];
    if (self.reuseGlass) [parts addObject:self.reuseGlass];
    if (self.reusePresenting) {
        self.view.frame = container.bounds;
        [container addSubview:self.view];
        [self.view layoutIfNeeded];
        self.reuseDim.alpha = 0;
        for (UIView *v in parts) { v.alpha = 0; v.transform = CGAffineTransformMakeScale(0.88, 0.88); }
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.4 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self.reuseDim.alpha = 1;
            for (UIView *v in parts) { v.alpha = 1; v.transform = CGAffineTransformIdentity; }
        } completion:^(__unused BOOL f) { [ctx completeTransition:![ctx transitionWasCancelled]]; }];
    } else {
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            self.reuseDim.alpha = 0;
            for (UIView *v in parts) { v.alpha = 0; v.transform = CGAffineTransformMakeScale(0.9, 0.9); }
        } completion:^(__unused BOOL f) {
            [self.view removeFromSuperview];
            [ctx completeTransition:![ctx transitionWasCancelled]];
        }];
    }
}
@end
static void ReusePushSettingsPage(UIViewController *fromVC) {
    // 0.0-3：两个入口（长按加号、设置里的神秘入口）都改成弹液态玻璃悬浮面板。
    if (!fromVC) return;
    UIViewController *top = fromVC.navigationController ?: fromVC;
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:[ReusePanelController class]]) return;
    static NSTimeInterval lastPush = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - lastPush < 1.0) return;
    lastPush = now;
    [top presentViewController:[[ReusePanelController alloc] init] animated:YES completion:nil];
}

// ---------- 设置页 v16：只有一行「消息复用」，点进去是二级页 ----------
// v15 的教训：工厂 normalCellForSel 传的 sel 点了没反应，接线不可靠。
// v16 改成：设置页只放一行「消息复用」（带箭头），点按由
// WCTableViewManager 的 tableView:didSelectRowAtIndexPath: hook 接住，
// 推二级页 ReuseSettingsViewController；复用开关和隐藏菜单按钮都收在二级页里，
// 隐藏用 UIAlertController 输入框（点二级页里「隐藏菜单按钮」那一行弹出来）。
// 做法：hook reloadTableData，%orig 建好表之后，追加一个「插件设置」分组，
// 每次先删掉已有的再重新加，保证状态每次都是最新的，不会重复加。

%hook NewSettingViewController
- (void)reloadTableData {
    %orig;
    @try {
        id mgr = [self valueForKey:@"m_tableViewMgr"];
        if (!mgr) { ReuseHookLog(@"settings: tableViewMgr NOT FOUND"); return; }
        // 每次重建：先删掉已有的“插件设置”分组再重新加，
        // 这样开关状态和隐藏列表摘要每次都是最新的，也不会重复加。
        NSArray *sections = nil;
        @try { sections = [mgr getAllSections]; } @catch (__unused NSException *e) {}
        BOOL found = NO;
        BOOL removed = NO;
        for (NSUInteger i = 0; i < sections.count; i++) {
            NSString *h = nil;
            @try { h = [[sections objectAtIndex:i] headerTitle]; } @catch (__unused NSException *e) {}
            if ([h isEqualToString:@"插件设置"]) {
                found = YES;
                @try {
                    if ([mgr respondsToSelector:@selector(removeSectionAt:)]) {
                        [mgr removeSectionAt:(unsigned long long)i];
                        removed = YES;
                    }
                } @catch (__unused NSException *e) {}
                break;
            }
        }
        ReuseHookLog([NSString stringWithFormat:@"settings: sections=%lu found=%d removed=%d", (unsigned long)sections.count, found, removed]);
        if (!found || removed) {
            // v45：入口改名「神秘入口」，右侧不再是「已开启/已关闭」，改成插件版本号。
            id cellMgr = [%c(WCTableViewNormalCellManager) normalCellForSel:@selector(onReuseSettingsEdit:) target:self title:@"神秘入口" rightValue:kReusePluginVersion accessoryType:1];
            id sec = [%c(WCTableViewSectionManager) sectionWithHeader:@"插件设置"];
            [sec addCell:cellMgr];
            // v12：放顶部（insertSection:At:0），没有这个方法才回退到追加到底部。
            if ([mgr respondsToSelector:@selector(insertSection:At:)]) {
                [mgr insertSection:sec At:0];
                ReuseHookLog(@"settings: reuse switch row added at top");
            } else {
                [mgr addSection:sec];
                ReuseHookLog(@"settings: reuse switch row added");
            }
            [mgr reloadTableView];
        }
    } @catch (NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"settings EXCEPTION: %@", e]);
    }
}

// 二级页入口：点「消息复用」那一行，推二级设置页。
// 注意：工厂的 sel 不一定会被调到（v15 的隐藏行点了没反应），
// 真正的点按由下面 WCTableViewManager 的 didSelectRow hook 接住，
// 这里留着是防重复触发的另一条路，去重在 ReusePushSettingsPage 里做。
- (void)onReuseSettingsEdit:(id)sender {
    ReusePushSettingsPage(self);
}
%end

// 在 view 树里找文字等于 text 的 UILabel（用来认出「消息复用」那一行）。

// ---------- 设置页点按：v15 的教训 ----------
// 工厂 normalCellForSel 传的 sel（onReuseSettingsEdit:）点了没反应，
// 说明这条路的接线不可靠。点按的真正入口是 WCTableViewManager 的
// tableView:didSelectRowAtIndexPath:，这里直接 hook 它：
// 认出标题是「消息复用」的那一行就推二级设置页，其他行原样放行。
// （sel 那条路如果也触发了，去重在 ReusePushSettingsPage 里做。）
%hook WCTableViewManager
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL isMine = NO;
    @try {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        isMine = cell && ReuseViewHasLabelText(cell, @"神秘入口");
    } @catch (__unused NSException *e) {}
    %orig;
    if (isMine) {
        @try {
            UIViewController *settingsVC = ReuseFindSettingsVC();
            ReusePushSettingsPage(settingsVC);
        } @catch (__unused NSException *e) {}
    }
}
%end
static BOOL ReuseViewHasLabelText(UIView *view, NSString *text) {
    if (!view) return NO;
    if ([view isKindOfClass:[UILabel class]] && [((UILabel *)view).text isEqualToString:text]) return YES;
    for (UIView *sub in view.subviews) {
        if (ReuseViewHasLabelText(sub, text)) return YES;
    }
    return NO;
}

// ---------- 聊天页右下角「+」：长按进设置、左滑清空输入框 ----------
// 「+」是输入栏最右边的附件按钮（MMInputToolView.attachmentButton），
// 正常点按是打开功能面板；长按 0.5 秒就直接推插件的二级设置页；
// 左滑一下清空输入框里的内容（只清文本，不弹键盘）。
// 头文件里的发现（8.0.80，MMInputToolView.h）：
//   ① 输入栏有 didMoveToWindow（进窗口时才调，装手势最稳的点；
//      layoutSubviews 可能在进窗口前就跑，那时响应链还没接好）；
//   ② 输入栏有 baseMsgContentViewController（直接拿聊天 VC，不用走响应链）；
//   ③ 「+」的点按处理就是输入栏自己的 onAttachmentModeChangeButtonClicked:；
//   ④ BaseMsgContentViewController.h 里根本没有 onLongPress:——
//      v19 拿它当手势动作是错的，方法不存在，手势装不上/调不到，才一直没反应。
// v20 的做法（只用微信已有的方法，不往类上加新方法）：
//   在 didMoveToWindow 里给「+」装 UILongPressGestureRecognizer，
//   目标就是输入栏自己，动作复用它自己的 onAttachmentModeChangeButtonClicked:，
//   hook 里认出参数是打了我方标记的长按手势就推设置页、
//   参数是按钮本身（正常点按）就原样放行开面板。
// v21：长按进设置加独立开关（WeChatReusePlusLongPressEnabled，默认开），
//   关了长按就什么都不做；再装一个左滑手势（UISwipeGestureRecognizer，方向左），
//   动作同样复用 onAttachmentModeChangeButtonClicked:，hook 里认出是我方标记的
//   左滑手势就清输入框（开关 WeChatReusePlusSwipeClearEnabled，默认开）。
// r27：弱引用盒子（输入栏上记「+」/ 输入框是哪个）
@interface ReuseWeakBox : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, copy) NSString *via;
@end
@implementation ReuseWeakBox
@end
static void ReusePlusRefSet(id owner, const void *key, UIView *v) {
    if (!owner) return;
    ReuseWeakBox *b = objc_getAssociatedObject(owner, key);
    if (!b) { b = [ReuseWeakBox new]; objc_setAssociatedObject(owner, key, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (b.view != v) b.view = v;
}
static UIView *ReusePlusRefGet(id owner, const void *key) {
    ReuseWeakBox *b = owner ? objc_getAssociatedObject(owner, key) : nil;
    return b.view;
}
// r27：诊断计数（按输入栏实例；总数另有上限，防日志被灌满）
static int gReuseBarLogTotal = 0;
static BOOL ReuseBarLogTake(id owner, const void *key, int cap) {
    if (!owner || gReuseBarLogTotal >= 400) return NO;
    int n = [objc_getAssociatedObject(owner, key) intValue];
    if (n >= cap) return NO;
    objc_setAssociatedObject(owner, key, @(n + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gReuseBarLogTotal++;
    return YES;
}
static NSString *ReuseShortCls(id o) {
    NSString *n = o ? NSStringFromClass(object_getClass(o)) : @"nil";
    n = [n stringByReplacingOccurrencesOfString:@"GestureRecognizer" withString:@"GR"];
    return n.length > 40 ? [n substringToIndex:40] : n;
}
static char kReusePlusRecognizerKey;
static char kReusePlusSwipeKey;
// 0.0-6 r5：输入框左右滑。右滑＝粘贴剪贴板，左滑＝清空输入框文字。
// 手势挂在输入框（MMGrowTextView）上，和输入框自带的滚动/选字手势同时识别，互不抢。
static char kReuseInputSwipeToolKey;
static char kReuseInputSwipeInstalledKey;
@interface ReuseInputSwipeHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onSwipe:(UISwipeGestureRecognizer *)g;
@end
@implementation ReuseInputSwipeHandler
+ (instancetype)shared {
    static ReuseInputSwipeHandler *h = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [ReuseInputSwipeHandler new]; });
    return h;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other { return YES; }
// r27：诊断：我们的输入框滑动手势到底有没有收到触摸（每个进程前 10 次）
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    static int n = 0;
    if (n < 10 && [g isKindOfClass:[UISwipeGestureRecognizer class]] && ((UISwipeGestureRecognizer *)g).direction == UISwipeGestureRecognizerDirectionLeft) {
        n++;
        ReuseDiagLog([NSString stringWithFormat:@"input swipe gr touch view=%@ on=%@ en=%d", ReuseShortCls(touch.view), ReuseShortCls(g.view), ReuseInputSwipeEnabled() ? 1 : 0]);
    }
    return YES;
}
- (void)onSwipe:(UISwipeGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded || !ReuseInputSwipeEnabled()) return;
    @try {
        id tool = objc_getAssociatedObject(g, &kReuseInputSwipeToolKey);
        UIView *grow = g.view;
        if (g.direction == UISwipeGestureRecognizerDirectionLeft) {
            ReuseHapticTick();
            if (tool) ReuseClearInputBoxFromToolView(tool);
            ReuseDiagLog(@"input swipe left: clear");
            return;
        }
        UIPasteboard *pb = [UIPasteboard generalPasteboard];
        if (!pb.hasStrings && !pb.hasImages && !pb.hasURLs) { ReuseShowToast(@"剪贴板是空的"); return; }
        UITextView *tv = nil;
        @try { id inner = [grow valueForKey:@"_textView"]; if ([inner isKindOfClass:[UITextView class]]) tv = inner; } @catch (__unused NSException *e) {}
        if (!tv) tv = ReuseFindTextViewInView(grow);
        if (!tv) { ReuseDiagLog(@"input swipe right: no textView"); return; }
        ReuseHapticTick();
        if (!tv.isFirstResponder) [tv becomeFirstResponder];
        // 走输入框自己的 paste:，图片也由微信自己处理（会弹它的发图确认）
        dispatch_async(dispatch_get_main_queue(), ^{
            @try { [tv paste:nil]; } @catch (__unused NSException *e) {}
            ReuseDiagLog([NSString stringWithFormat:@"input swipe right: paste str=%d img=%d", pb.hasStrings, pb.hasImages]);
        });
    } @catch (__unused NSException *e) {}
}
@end
// r27：自愈。不再只看输入框上的「装过」记号：每次都核对这个输入框上真的挂着我们的左 / 右两个滑动手势、
// 而且它们记的输入栏就是现在这个；缺了 / 换了输入栏 / 被关掉就把我们的旧手势拿掉重装。返回 YES = 这次装了。
static char kReuseInputSwipeGRKey;      // 手势上：我们的输入框滑动手势
static char kReuseInputSwipeGrowKey;    // 输入栏上：装着滑动手势的输入框（弱引用盒子，审计用）
static id ReuseInputSwipeGrowOf(id toolView) {
    id grow = nil;
    @try { if ([toolView respondsToSelector:@selector(textView)]) grow = [toolView textView]; } @catch (__unused NSException *e) { grow = nil; }
    if (![grow isKindOfClass:[UIView class]]) { grow = nil; @try { if ([toolView respondsToSelector:@selector(getGrowTextView)]) grow = [toolView getGrowTextView]; } @catch (__unused NSException *e) { grow = nil; } }
    if (![grow isKindOfClass:[UIView class]]) { grow = nil; @try { grow = [toolView valueForKey:@"_textView"]; } @catch (__unused NSException *e) { grow = nil; } }
    return [grow isKindOfClass:[UIView class]] ? grow : nil;
}
static BOOL ReuseInputSwipeHealthy(UIView *gv, id toolView) {
    BOOL l = NO, r = NO;
    for (UIGestureRecognizer *g in gv.gestureRecognizers) {
        if (!objc_getAssociatedObject(g, &kReuseInputSwipeGRKey) || ![g isKindOfClass:[UISwipeGestureRecognizer class]]) continue;
        if (objc_getAssociatedObject(g, &kReuseInputSwipeToolKey) != toolView) return NO;
        if (!g.enabled) g.enabled = YES;
        UISwipeGestureRecognizerDirection d = ((UISwipeGestureRecognizer *)g).direction;
        if (d == UISwipeGestureRecognizerDirectionLeft) l = YES;
        else if (d == UISwipeGestureRecognizerDirectionRight) r = YES;
    }
    return l && r;
}
static BOOL ReuseInstallInputSwipe(id toolView) {
    if (!toolView) return NO;
    id grow = ReuseInputSwipeGrowOf(toolView);
    if (!grow) return NO;
    UIView *gv = (UIView *)grow;
    if (objc_getAssociatedObject(gv, &kReuseInputSwipeInstalledKey) && ReuseInputSwipeHealthy(gv, toolView)) {
        ReusePlusRefSet(toolView, &kReuseInputSwipeGrowKey, gv);
        return NO;
    }
    for (UIGestureRecognizer *g in [gv.gestureRecognizers copy]) if (objc_getAssociatedObject(g, &kReuseInputSwipeGRKey)) [gv removeGestureRecognizer:g];
    ReuseInputSwipeHandler *h = [ReuseInputSwipeHandler shared];
    for (NSNumber *dir in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight)]) {
        UISwipeGestureRecognizer *sw = [[UISwipeGestureRecognizer alloc] initWithTarget:h action:@selector(onSwipe:)];
        sw.direction = (UISwipeGestureRecognizerDirection)dir.unsignedIntegerValue;
        sw.delegate = h;
        sw.cancelsTouchesInView = NO;
        objc_setAssociatedObject(sw, &kReuseInputSwipeToolKey, toolView, OBJC_ASSOCIATION_ASSIGN);
        objc_setAssociatedObject(sw, &kReuseInputSwipeGRKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [gv addGestureRecognizer:sw];
    }
    objc_setAssociatedObject(gv, &kReuseInputSwipeInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ReusePlusRefSet(toolView, &kReuseInputSwipeGrowKey, gv);
    return YES;
}
// ---------- r21：「+」重新找（微信热更新后「+」可能换了类 / 换了实例 / 不是 UIButton） ----------
// 旧做法只在 didMoveToWindow 里认 attachmentButton 且必须是 UIButton，手势目标是输入栏自己；
// 按钮被重建或换类以后长按、左滑都没了。r21：
//  按顺序找：(a) attachmentButton / _attachmentButton（KVC、实例变量，任何 UIView 类）
//           (b) 输入栏里 target-action 含 onAttachmentModeChangeButtonClicked: 的 UIControl
//           (c) accessibilityLabel 「更多功能」/ More
//           (d) 输入栏里最右边可点的控件
//  didMoveToWindow + layoutSubviews（节流）都装；找到的视图换了就装到新的上；同一个视图只装一次（关联对象标记）。
//  手势目标是我们自己的 ReusePlusHandler：长按直接开设置面板，左滑直接清输入框；短按不碰（还是微信的）。
static char kReusePlusR21MarkKey;   // 视图 / 手势上：我们装的
static char kReusePlusR21RefKey;    // 输入栏上：当前「+」（弱引用盒子）
static char kReusePlusR21TimeKey;   // 输入栏上：上次查找时间
// r27：日志上限按输入栏实例（不再是整个进程 12 条）；树每个输入栏记一次
static char kReusePlusLogFindKey, kReusePlusLogInstKey, kReusePlusTreeKey;
static UIView *ReusePlusToolOf(UIView *v) {
    Class tc = NSClassFromString(@"MMInputToolView");
    if (!tc) return nil;
    for (UIView *x = v; x; x = x.superview) {
        if ([x isKindOfClass:tc]) return x;
    }
    return nil;
}
@interface ReusePlusHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onLongPress:(UILongPressGestureRecognizer *)g;
- (void)onSwipe:(UISwipeGestureRecognizer *)g;
@end
@implementation ReusePlusHandler
+ (instancetype)shared {
    static ReusePlusHandler *h = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [ReusePlusHandler new]; });
    return h;
}
// r27：诊断：「+」上我们的手势收到触摸没有（每个进程前 10 次；收到了却没有 fire = 被别的手势抢走 / 提前失败）
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    static int n = 0;
    if (n < 10 && [g isKindOfClass:[UILongPressGestureRecognizer class]]) {
        n++;
        ReuseDiagLog([NSString stringWithFormat:@"plus gr touch view=%@ on=%@(%p) en=%d", ReuseShortCls(touch.view), ReuseShortCls(g.view), (__bridge void *)g.view, ReusePlusLongPressEnabled() ? 1 : 0]);
    }
    return YES;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if ([g isKindOfClass:[UILongPressGestureRecognizer class]]) {
        BOOL en = ReusePlusLongPressEnabled();
        ReuseDiagLog([NSString stringWithFormat:@"plus lp fire enabled=%d", en ? 1 : 0]);
        return en;   // 关着：不开始，短按/长按都还是微信自己的
    }
    if ([g isKindOfClass:[UISwipeGestureRecognizer class]]) return ReusePlusSwipeClearEnabled();
    return YES;
}
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    @try {
        if (!ReusePlusLongPressEnabled()) return;
        UIView *pv = g.view;
        // 同一个视图上微信自己的点按手势取消掉（不然松手时还会打开「+」面板）
        for (UIGestureRecognizer *o in pv.gestureRecognizers) {
            if (o == g || objc_getAssociatedObject(o, &kReusePlusR21MarkKey)) continue;
            if (o.enabled) { o.enabled = NO; o.enabled = YES; }
        }
        if ([pv isKindOfClass:[UIControl class]]) [(UIControl *)pv cancelTrackingWithEvent:nil];
        ReuseHapticTick();
        UIView *tool = ReusePlusToolOf(pv);
        UIViewController *chatVC = nil;
        if (tool && [tool respondsToSelector:@selector(baseMsgContentViewController)]) {
            id vc = [(MMInputToolView *)tool baseMsgContentViewController];
            if ([vc isKindOfClass:[UIViewController class]]) chatVC = (UIViewController *)vc;
        }
        if (!chatVC) {
            UIResponder *r = pv;
            while (r && ![r isKindOfClass:[UIViewController class]]) r = [r nextResponder];
            if ([r isKindOfClass:[UIViewController class]]) chatVC = (UIViewController *)r;
        }
        if (!chatVC) { ReuseDiagLog(@"plus lp push top=none"); return; }
        UIViewController *top = chatVC.navigationController ?: chatVC;
        while (top.presentedViewController) top = top.presentedViewController;
        ReuseDiagLog([NSString stringWithFormat:@"plus lp push top=%@", NSStringFromClass([top class])]);
        // v43：键盘开着先收起，返回时再弹回来
        UITextView *inputTV = ReuseFindInputTextView(chatVC);
        gReuseRestoreKeyboard = (inputTV && [inputTV isFirstResponder]);
        if (gReuseRestoreKeyboard) [inputTV resignFirstResponder];
        ReusePushSettingsPage(chatVC);
    } @catch (NSException *e) {
        ReuseDiagLog([NSString stringWithFormat:@"plus lp exception %@", e.name]);
    }
}
- (void)onSwipe:(UISwipeGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    @try {
        if (!ReusePlusSwipeClearEnabled()) return;
        UIView *tool = ReusePlusToolOf(g.view);
        if (!tool) { ReuseDiagLog(@"plus swipe clear: no input bar"); return; }
        ReuseHapticTick();
        ReuseClearInputBoxFromToolView(tool);
        ReuseDiagLog(@"plus swipe clear");
    } @catch (NSException *e) {
        ReuseDiagLog([NSString stringWithFormat:@"plus swipe exception %@", e.name]);
    }
}
@end
static BOOL ReusePlusUsable(UIView *v, UIView *tool) {
    if (!v || !tool || v == tool || ![v isKindOfClass:[UIView class]]) return NO;
    if (![v isDescendantOfView:tool]) return NO;
    if (v.hidden || v.alpha < 0.01) return NO;
    return v.bounds.size.width >= 10 && v.bounds.size.height >= 10;
}
static BOOL ReusePlusHasAttachAction(UIControl *c) {
    BOOL hit = NO;
    @try {
        for (id t in [c allTargets]) {
            NSArray *acts = [c actionsForTarget:t forControlEvent:UIControlEventAllEvents];
            for (NSString *a in acts) {
                if ([a isKindOfClass:[NSString class]] && [a containsString:@"AttachmentModeChange"]) { hit = YES; break; }
            }
            if (hit) break;
        }
    } @catch (__unused NSException *e) { hit = NO; }
    return hit;
}
static BOOL ReusePlusLabelMatch(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || !s.length) return NO;
    if ([s containsString:@"更多功能"]) return YES;
    return [s isEqualToString:@"More"] || [s hasPrefix:@"More "];
}
static BOOL ReusePlusSkipSubtree(UIView *x) {
    if ([x isKindOfClass:[UITextView class]] || [x isKindOfClass:[UITextField class]]) return YES;
    return [NSStringFromClass([x class]) containsString:@"GrowTextView"];
}
static BOOL ReusePlusTappable(UIView *x) {
    if ([x isKindOfClass:[UIControl class]]) return ((UIControl *)x).enabled;
    for (UIGestureRecognizer *g in x.gestureRecognizers) {
        if ([g isKindOfClass:[UITapGestureRecognizer class]] && !objc_getAssociatedObject(g, &kReusePlusR21MarkKey)) return YES;
    }
    return NO;
}
// 找到的视图不接触摸（装饰图）：往上找一个接触摸、不太大的祖先
static UIView *ReusePlusTouchHost(UIView *v, UIView *tool) {
    UIView *x = v;
    while (x && x != tool && !x.userInteractionEnabled) x = x.superview;
    if (!x || x == tool || x.bounds.size.width > 90 || x.bounds.size.height > 90) return nil;
    return x;
}
static UIView *ReusePlusFind(UIView *tool, NSString **via) {
    if (!tool) return nil;
    UIView *v = nil;
    // (a) attachmentButton / _attachmentButton
    @try {
        if ([tool respondsToSelector:@selector(attachmentButton)]) {
            id b = [(MMInputToolView *)tool attachmentButton];
            if ([b isKindOfClass:[UIView class]]) v = (UIView *)b;
        }
    } @catch (__unused NSException *e) { v = nil; }
    if (!ReusePlusUsable(v, tool)) {
        v = nil;
        @try { id b = [tool valueForKey:@"_attachmentButton"]; if ([b isKindOfClass:[UIView class]]) v = (UIView *)b; } @catch (__unused NSException *e) { v = nil; }
    }
    if (!ReusePlusUsable(v, tool)) {
        v = nil;
        @try {
            Ivar iv = class_getInstanceVariable([tool class], "_attachmentButton");
            if (!iv) iv = class_getInstanceVariable([tool class], "attachmentButton");
            const char *ty = iv ? ivar_getTypeEncoding(iv) : NULL;
            if (ty && ty[0] == '@') {
                id b = object_getIvar(tool, iv);
                if ([b isKindOfClass:[UIView class]]) v = (UIView *)b;
            }
        } @catch (__unused NSException *e) { v = nil; }
    }
    if (ReusePlusUsable(v, tool)) {
        UIView *h = v.userInteractionEnabled ? v : ReusePlusTouchHost(v, tool);
        if (h) { if (via) *via = @"a"; return h; }
    }
    // (b)(c)(d) 一次遍历
    UIView *byAction = nil, *byLabel = nil, *rightmost = nil;
    CGFloat bestX = -1;
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[tool, @0]];
    NSUInteger i = 0;
    while (i < q.count && i < 400) {
        NSArray *e = q[i++];
        UIView *x = e[0];
        int d = [e[1] intValue];
        if (x != tool) {
            if (x.hidden || x.alpha < 0.01) continue;
            if (ReusePlusSkipSubtree(x)) continue;
            if (!byAction && [x isKindOfClass:[UIControl class]] && ReusePlusUsable(x, tool) && ReusePlusHasAttachAction((UIControl *)x)) byAction = x;
            if (!byLabel && ReusePlusUsable(x, tool) && ReusePlusLabelMatch(x.accessibilityLabel)) byLabel = x;
            if (ReusePlusUsable(x, tool) && x.userInteractionEnabled && ReusePlusTappable(x) && x.bounds.size.width <= 80 && x.bounds.size.height <= 80) {
                CGRect r = [x convertRect:x.bounds toView:tool];
                if (CGRectGetMaxX(r) > bestX + 0.5) { bestX = CGRectGetMaxX(r); rightmost = x; }
            }
        }
        if (d < 6) for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    if (byAction) { if (via) *via = @"b"; return byAction; }
    if (byLabel) {
        UIView *h = byLabel.userInteractionEnabled ? byLabel : ReusePlusTouchHost(byLabel, tool);
        if (h) { if (via) *via = @"c"; return h; }
    }
    if (rightmost) { if (via) *via = @"d"; return rightmost; }
    return nil;
}
static void ReusePlusLogTree(UIView *tool) {
    NSMutableString *ms = [NSMutableString stringWithFormat:@"plus tree %@ %@:", NSStringFromClass([tool class]), NSStringFromCGRect(tool.frame)];
    NSMutableArray *st = [NSMutableArray array];
    for (UIView *sv in [tool.subviews reverseObjectEnumerator]) [st addObject:@[sv, @1]];
    int n = 0;
    while (st.count && n < 80 && ms.length < 3000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0];
        int d = [e[1] intValue];
        n++;
        [ms appendFormat:@" | L%d %@%@%@ %@", d, NSStringFromClass([x class]), x.hidden ? @"(h)" : @"", x.accessibilityLabel.length ? [NSString stringWithFormat:@"[%@]", x.accessibilityLabel] : @"", NSStringFromCGRect(x.frame)];
        if (d < 3) for (UIView *sv in [x.subviews reverseObjectEnumerator]) [st addObject:@[sv, @(d + 1)]];
    }
    ReuseDiagLog(ms);
}
// r27：我们的两个手势（长按 + 左滑，kReusePlusR21MarkKey）是不是真的还挂在这个视图上、开着。
// r21–r26 只看视图上的记号：手势被拿掉 / 视图被重用后记号还在，就再也不装了。
static void ReusePlusOurGRs(UIView *v, BOOL *lp, BOOL *sw) {
    BOOL a = NO, b = NO;
    for (UIGestureRecognizer *g in v.gestureRecognizers) {
        if (!objc_getAssociatedObject(g, &kReusePlusR21MarkKey)) continue;
        if (!g.enabled) g.enabled = YES;
        if (g.delegate != [ReusePlusHandler shared]) g.delegate = [ReusePlusHandler shared];
        if ([g isKindOfClass:[UILongPressGestureRecognizer class]]) a = YES;
        else if ([g isKindOfClass:[UISwipeGestureRecognizer class]]) b = YES;
    }
    if (lp) *lp = a;
    if (sw) *sw = b;
}
static BOOL ReusePlusHealthy(UIView *v) {
    if (!v || !objc_getAssociatedObject(v, &kReusePlusR21MarkKey)) return NO;
    BOOL a = NO, b = NO;
    ReusePlusOurGRs(v, &a, &b);
    return a && b;
}
static void ReusePlusRemoveOurs(UIView *v) {
    if (!v) return;
    for (UIGestureRecognizer *g in [v.gestureRecognizers copy]) if (objc_getAssociatedObject(g, &kReusePlusR21MarkKey)) [v removeGestureRecognizer:g];
    objc_setAssociatedObject(v, &kReusePlusR21MarkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// 返回 YES = 这次真的装了（没装过 / 缺了一个 / 记号在但手势没了）
static BOOL ReusePlusInstallOn(UIView *v) {
    if (!v || ReusePlusHealthy(v)) return NO;
    ReusePlusRemoveOurs(v);   // 只剩半套的先拿掉，避免重复
    ReusePlusHandler *h = [ReusePlusHandler shared];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:h action:@selector(onLongPress:)];
    lp.minimumPressDuration = 0.5;
    lp.delegate = h;
    objc_setAssociatedObject(lp, &kReusePlusR21MarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [v addGestureRecognizer:lp];
    UISwipeGestureRecognizer *sw = [[UISwipeGestureRecognizer alloc] initWithTarget:h action:@selector(onSwipe:)];
    sw.direction = UISwipeGestureRecognizerDirectionLeft;
    sw.delegate = h;
    objc_setAssociatedObject(sw, &kReusePlusR21MarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [v addGestureRecognizer:sw];
    objc_setAssociatedObject(v, &kReusePlusR21MarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}
// 现在记着的「+」还能用吗：在这个输入栏里、在窗口里、看得见、整条往上都接触摸、手势都在
static BOOL ReusePlusCurOK(UIView *tool, UIView *cur) {
    if (!cur || !cur.window || cur.window != tool.window || ![cur isDescendantOfView:tool]) return NO;
    for (UIView *x = cur; x && x != tool; x = x.superview) if (x.hidden || x.alpha < 0.01 || !x.userInteractionEnabled) return NO;
    return ReusePlusHealthy(cur);
}
static void ReusePlusEnsure(UIView *tool, NSString *from) {
    if (!tool || !tool.window) return;
    UIView *cur = ReusePlusRefGet(tool, &kReusePlusR21RefKey);
    NSString *via = nil;
    UIView *found = ReusePlusFind(tool, &via);
    if (!found) {
        if (!objc_getAssociatedObject(tool, &kReusePlusTreeKey)) { objc_setAssociatedObject(tool, &kReusePlusTreeKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); ReusePlusLogTree(tool); }
        return;
    }
    BOOL marked = objc_getAssociatedObject(found, &kReusePlusR21MarkKey) != nil;
    BOOL healthy = ReusePlusHealthy(found);
    if (found == cur && healthy) return;
    if (cur && cur != found) ReusePlusRemoveOurs(cur);   // r27：换了视图：旧视图上的手势和记号拿掉（它可能被重用到别处）
    if (found != cur && ReuseBarLogTake(tool, &kReusePlusLogFindKey, 12)) {
        ReuseDiagLog([NSString stringWithFormat:@"plus find via=%@ cls=%@ frame=%@ tool=%p", via ?: @"?", NSStringFromClass([found class]), NSStringFromCGRect([found convertRect:found.bounds toView:tool]), (__bridge void *)tool]);
    }
    BOOL inst = ReusePlusInstallOn(found);
    ReusePlusRefSet(tool, &kReusePlusR21RefKey, found);
    ReuseWeakBox *box = objc_getAssociatedObject(tool, &kReusePlusR21RefKey);
    box.via = via;
    if (inst && ReuseBarLogTake(tool, &kReusePlusLogInstKey, 12)) {
        ReuseDiagLog([NSString stringWithFormat:@"plus lp install from=%@ via=%@ cls=%@ replaced=%d healed=%d tool=%p", from ?: @"?", via ?: @"?", NSStringFromClass([found class]), (cur != nil && cur != found) ? 1 : 0, marked ? 1 : 0, (__bridge void *)tool]);
    }
}
// layoutSubviews 里：「+」好好的 → 1 秒一次；不好（没记着 / 不可见 / 手势没了）→ 0.1 秒一次，节流不再挡住该装的
static void ReusePlusEnsureThrottled(UIView *tool) {
    if (!tool || !tool.window) return;
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *last = objc_getAssociatedObject(tool, &kReusePlusR21TimeKey);
    BOOL have = ReusePlusCurOK(tool, ReusePlusRefGet(tool, &kReusePlusR21RefKey));
    if (last && now - [last doubleValue] < (have ? 1.0 : 0.1)) return;
    objc_setAssociatedObject(tool, &kReusePlusR21TimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ReusePlusEnsure(tool, @"layout");
    ReuseInstallInputSwipe(tool);   // r27：输入框滑动也一起核对（换了输入框 / 手势没了就重装）
}
static BOOL ReuseChatInputGlassIsOn(UIView *tool);        // r27（定义在后面）
static void ReuseChatInputGlassStripIfStale(UIView *tool); // r27：不在面板卡片聊天页里的输入栏：我们的玻璃 / 改过的值全部拿掉、换回
// r27：自愈：「+」手势、输入框滑动手势都核对一遍（不节流）。didMoveToWindow、聊天页 viewDidAppear 调。
static void ReuseInputBarHeal(UIView *tool, NSString *from) {
    if (!tool || !tool.window) return;
    @try { ReuseChatInputGlassStripIfStale(tool); } @catch (__unused NSException *e) {}
    @try { ReusePlusEnsure(tool, from); } @catch (__unused NSException *e) {}
    @try { ReuseInstallInputSwipe(tool); } @catch (__unused NSException *e) {}
    objc_setAssociatedObject(tool, &kReusePlusR21TimeKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// r27：聊天页里看得见的输入栏（先问聊天页自己，再按层找；要在窗口里）
static UIView *ReuseChatToolOf(UIViewController *vc) {
    Class tc = NSClassFromString(@"MMInputToolView");
    if (!tc || !vc.isViewLoaded) return nil;
    for (NSString *k in @[@"inputToolView", @"m_inputToolView", @"toolView", @"m_toolView"]) {
        BOOL has = [vc respondsToSelector:NSSelectorFromString(k)] || class_getInstanceVariable([vc class], k.UTF8String) != NULL ||
                   class_getInstanceVariable([vc class], [@"_" stringByAppendingString:k].UTF8String) != NULL;
        if (!has) continue;
        id o = nil;
        @try { o = [vc valueForKey:k]; } @catch (__unused NSException *e) { o = nil; }
        if ([o isKindOfClass:tc] && [(UIView *)o window] && [(UIView *)o isDescendantOfView:vc.view]) return o;
    }
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[vc.view, @0]];
    NSUInteger qi = 0;
    while (qi < q.count && qi < 1500) {
        NSArray *e = q[qi++];
        UIView *x = e[0]; int d = [e[1] intValue];
        if ([x isKindOfClass:tc]) { if (x.window && !x.hidden) return x; continue; }
        if (d >= 8 || [x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;
        for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
    }
    return nil;
}
static NSString *ReuseGRStateName(UIGestureRecognizerState st) {
    switch (st) {
        case UIGestureRecognizerStatePossible: return @"P";
        case UIGestureRecognizerStateBegan: return @"B";
        case UIGestureRecognizerStateChanged: return @"C";
        case UIGestureRecognizerStateEnded: return @"E";
        case UIGestureRecognizerStateCancelled: return @"X";
        case UIGestureRecognizerStateFailed: return @"F";
        default: return @"?";
    }
}
// r27：审计（每次聊天页出现、每个输入栏一条，不设上限）
static void ReuseInputBarAudit(UIView *tool, NSString *from) {
    if (!tool) return;
    UIView *plus = ReusePlusRefGet(tool, &kReusePlusR21RefKey);
    ReuseWeakBox *box = objc_getAssociatedObject(tool, &kReusePlusR21RefKey);
    NSMutableString *grs = [NSMutableString string];
    for (UIGestureRecognizer *g in plus.gestureRecognizers) {
        if (grs.length > 220) { [grs appendString:@",…"]; break; }
        [grs appendFormat:@"%@%@%@:%d:%@", grs.length ? @"," : @"", objc_getAssociatedObject(g, &kReusePlusR21MarkKey) ? @"*" : @"", ReuseShortCls(g), g.enabled ? 1 : 0, ReuseGRStateName(g.state)];
    }
    NSString *chain = plus ? @"ok" : @"none";
    for (UIView *x = plus; x; x = x.superview) {
        if (x.hidden || x.alpha < 0.01 || !x.userInteractionEnabled) {
            chain = [NSString stringWithFormat:@"%@(a=%.2f h=%d ui=%d)", ReuseShortCls(x), x.alpha, x.hidden ? 1 : 0, x.userInteractionEnabled ? 1 : 0];
            break;
        }
        if (x == tool) break;
    }
    // 输入栏里我们自己的视图（tag 9431–9480）
    NSCountedSet *tags = [NSCountedSet set];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tool, @0]];
    int gd = 0;
    while (st.count && gd++ < 400) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != tool && x.tag >= 9431 && x.tag <= 9480) [tags addObject:@(x.tag)];
        if (d < 6) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
    }
    NSMutableString *ours = [NSMutableString string];
    for (NSNumber *t in [[tags allObjects] sortedArrayUsingSelector:@selector(compare:)]) [ours appendFormat:@"%@%@x%lu", ours.length ? @"," : @"", t, (unsigned long)[tags countForObject:t]];
    // 点在「+」/ 输入框中心时窗口实际命中的视图
    NSString *hit = @"-", *hitT = @"-";
    UIWindow *w = tool.window;
    UIView *grow = ReusePlusRefGet(tool, &kReuseInputSwipeGrowKey);
    @try {
        if (w && plus.window == w) {
            UIView *hv = [w hitTest:[plus convertPoint:CGPointMake(CGRectGetMidX(plus.bounds), CGRectGetMidY(plus.bounds)) toView:w] withEvent:nil];
            hit = [NSString stringWithFormat:@"%@%@", ReuseShortCls(hv), (hv == plus || [hv isDescendantOfView:plus]) ? @"(=plus)" : @"(OTHER)"];
        }
        if (w && grow.window == w) {
            UIView *hv = [w hitTest:[grow convertPoint:CGPointMake(CGRectGetMidX(grow.bounds), CGRectGetMidY(grow.bounds)) toView:w] withEvent:nil];
            hitT = [NSString stringWithFormat:@"%@%@", ReuseShortCls(hv), (hv == grow || [hv isDescendantOfView:grow]) ? @"(=field)" : @"(OTHER)"];
        }
    } @catch (__unused NSException *e) {}
    NSUInteger swN = 0;
    for (UIGestureRecognizer *g in grow.gestureRecognizers) if (objc_getAssociatedObject(g, &kReuseInputSwipeGRKey)) swN++;
    ReuseDiagLog([NSString stringWithFormat:@"input audit from=%@ tool=%p win=%d plus=%@(%p) via=%@ marked=%d grs=%@ chain=%@ hit=%@ ours=%@ glassOn=%d swipe=%@ swN=%lu hitT=%@",
        from ?: @"?", (__bridge void *)tool, tool.window ? 1 : 0, plus ? ReuseShortCls(plus) : @"none", (__bridge void *)plus, box.via ?: @"-",
        objc_getAssociatedObject(plus, &kReusePlusR21MarkKey) ? 1 : 0, grs.length ? grs : @"-", chain, hit, ours.length ? ours : @"-",
        ReuseChatInputGlassIsOn(tool) ? 1 : 0, (grow && swN) ? ReuseShortCls(grow) : @"none", (unsigned long)swN, hitT]);
}
// r27：聊天页出现：自愈 + 审计（每次出现每个输入栏一条）
static void ReuseChatAppearHealAudit(UIViewController *vc) {
    UIView *tool = ReuseChatToolOf(vc);
    if (!tool) { static int nNo = 0; if (nNo < 5) { nNo++; ReuseDiagLog([NSString stringWithFormat:@"input audit tool=none vc=%@", NSStringFromClass([vc class])]); } return; }
    ReuseInputBarHeal(tool, @"appear");
    ReuseInputBarAudit(tool, @"appear");
}
static void ReuseChatInputGlassHook(UIView *tool);   // r25：卡片里的聊天页输入栏玻璃（定义在后面）
static void ReuseChatInputGlassApply(UIView *tool);  // r25
static void ReuseChatInputGlassApplyEx(UIView *tool, NSString *forcedGate);
static void ReuseChatInputGlassApplyEx(UIView *tool, NSString *forcedGate);   // r27：前置声明（chatBgClear 在定义前就调用了）
static BOOL ReuseChatInputLiveEmbed(UIView *tool);                          // r27
%hook MMInputToolView
- (void)didMoveToWindow {
    %orig;
    @try {
        if (!self.window) return;
        // v35：给输入框装平滑光标（SmoothCursor 风格，光标平滑滑动），
        // 跟「+」按钮无关，放前面，免得按钮没找到就直接 return 跳过了。
        // v36：输入框可能还没建好，0.5 秒后再试一次（Setup 自带去重，重复调没事）。
        ReuseSetupSmoothCursorFromToolView(self);
        __weak typeof(self) weakToolView = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakToolView) strongToolView = weakToolView;
            if (strongToolView) ReuseSetupSmoothCursorFromToolView(strongToolView);
            if (strongToolView) { @try { ReuseInstallInputSwipe(strongToolView); } @catch (__unused NSException *e) {} }
        });
        @try { ReuseInstallInputSwipe(self); } @catch (__unused NSException *e) {}
        // r21：「+」按顺序重新找（a 属性/实例变量 → b target-action → c 无障碍标签 → d 最右边可点的），手势目标是 ReusePlusHandler。
        // 旧的「必须是 UIButton、目标是输入栏自己」装法去掉（onAttachmentModeChangeButtonClicked: 里旧标记的分流保留，无害）。
        // r27：自愈（「+」手势 + 输入框滑动 + 不在面板卡片里就把我们的玻璃拿掉），不节流
        ReuseInputBarHeal(self, @"window");
        __weak UIView *weakTool2 = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *t2 = weakTool2;
            if (t2) ReuseInputBarHeal(t2, @"window+0.6");
        });
    } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    if (ReuseNoSeparatorEnabled()) { @try { ReuseHideHairlinesIn(self, 2); } @catch (__unused NSException *e) {} }   // 0.0-7：输入栏上边的线
    ReuseChatInputGlassHook(self);   // r25：只在套进卡片的聊天页（里面自己判断）；r27：先于「+」自愈，玻璃不会再挡住它
    @try { ReusePlusEnsureThrottled(self); } @catch (__unused NSException *e) {}   // r21：「+」被重建 / 换了也能重新装（节流）；r27：手势缺了不受 1 秒节流
    @try {
        // v52：工具栏上还有一层“假背景” _fakeTextBackgroundView，
        // 不知道它在哪个状态下可见，藏它可能破坏那个状态；只同步圆角。
        CGFloat r = ReuseInputBoxCornerRadius();
        UIView *fake = nil;
        if ([self respondsToSelector:@selector(fakeTextBackgroundView)]) fake = [self fakeTextBackgroundView];
        if (fake) {
            fake.layer.cornerRadius = r;
            fake.layer.masksToBounds = YES;
            // v54：假背景那层如果有边框也清掉（防它也是框的来源之一），
            // 但不要藏它（不知道它服务哪个状态）。
            fake.layer.borderWidth = 0;
        }
        // v53：内阴影视图如果不是挂在 MMGrowTextView 里面，而是直接挂在
        // 工具栏上（头文件全树只有它自己的头文件提到它，挂在哪一层没有证据），
        // 只从 MMGrowTextView 递归找就永远找不到；从工具栏根上再扫一遍。
        ReuseSyncInputInnerShadow(self, r);
        // v53：工具栏这边也把输入框背景图的 layer 圆角对齐（与 MMGrowTextView
        // 那个 hook 做同一件事，两边都跑就不怕某一边没排版到）。
        @try {
            id grow = nil;
            if ([self respondsToSelector:@selector(textView)]) grow = [self textView];
            if (!grow && [self respondsToSelector:@selector(getGrowTextView)]) grow = [self getGrowTextView];
            if (!grow) { @try { grow = [self valueForKey:@"_textView"]; } @catch (__unused NSException *e) {} }
            if ([grow isKindOfClass:[UIView class]]) {
                UIView *bg2 = nil;
                @try { bg2 = [(UIView *)grow valueForKey:@"_backgroundView"]; } @catch (__unused NSException *e) {}
                if (bg2) {
                    bg2.layer.cornerRadius = r;
                    bg2.layer.masksToBounds = YES;
                }
            }
        } @catch (__unused NSException *e) {}
    } @catch (__unused NSException *e) {}
}
- (void)onAttachmentModeChangeButtonClicked:(id)sender {
    @try {
        // 参数是打了我方标记的左滑手势 → 清输入框，不开面板。
        if ([sender isKindOfClass:[UISwipeGestureRecognizer class]] && objc_getAssociatedObject(sender, &kReusePlusSwipeKey)) {
            if ([(UISwipeGestureRecognizer *)sender state] == UIGestureRecognizerStateEnded) {
                if (ReusePlusSwipeClearEnabled()) { ReuseHapticTick(); ReuseClearInputBoxFromToolView(self); }
            }
            return;
        }
        // 参数是打了我方标记的长按手势 → 推设置页，不开面板。
        if ([sender isKindOfClass:[UILongPressGestureRecognizer class]] && objc_getAssociatedObject(sender, &kReusePlusRecognizerKey)) {
            if ([(UILongPressGestureRecognizer *)sender state] == UIGestureRecognizerStateBegan) {
                // v21：长按进设置有独立开关，关了长按就什么都不做。
                if (!ReusePlusLongPressEnabled()) return;
                ReuseHapticTick();
                UIViewController *chatVC = nil;
                id vc = nil;
                if ([self respondsToSelector:@selector(baseMsgContentViewController)]) vc = [self baseMsgContentViewController];
                if ([vc isKindOfClass:[UIViewController class]]) chatVC = vc;
                if (!chatVC) {
                    UIResponder *r = self;
                    while (r && ![r isKindOfClass:[UIViewController class]]) r = [r nextResponder];
                    chatVC = (UIViewController *)r;
                }
                // v43：键盘开着时长按+进设置、返回后输入框上方会多出一节。
                // 原因是键盘开着时推设置页，返回时键盘/输入栏的布局没算对，
                // 表格底部多出一节输入栏高度的空白。修法：推设置页前先收起键盘
                // （让输入栏回到键盘收起的状态再推），返回时再把键盘弹回来，
                // 布局就是干净的，键盘状态也保住了。
                UITextView *inputTV = ReuseFindInputTextView(chatVC);
                gReuseRestoreKeyboard = (inputTV && [inputTV isFirstResponder]);
                if (gReuseRestoreKeyboard) [inputTV resignFirstResponder];
                if (chatVC) ReusePushSettingsPage(chatVC);
            }
            return;
        }
    } @catch (__unused NSException *e) {}
    %orig;
}
%end

// v43：从设置页返回聊天页时，把推设置页前收起的键盘弹回来。
// 只在长按+进过设置页的情况下才动（gReuseRestoreKeyboard 标记），
// 其他时候进聊天页一律原样放行；放主队列下一轮再弹，等 pop 动画彻底完了。
%hook BaseMsgContentViewController
// 0.0-6 r6：搜索按钮在页面将要出现时就装好，和导航栏一起出来（viewDidAppear 里的补装保留）
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    @try { ReuseInstallChatSearchButton(self); } @catch (__unused NSException *e) {}
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { ReuseInstallChatSearchButton(self); } @catch (__unused NSException *e) {}
    __weak typeof(self) weakChat = self;
    // r27：输入栏自愈 + 审计（「+」长按 / 左滑、输入框滑动的手势是否在看得见的视图上）
    @try { UIView *t0 = ReuseChatToolOf(self); if (t0) ReuseInputBarHeal(t0, @"appear0"); } @catch (__unused NSException *e) {}
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakChat) sc = weakChat;
        if (sc && sc.view.window) { @try { ReuseChatAppearHealAudit(sc); } @catch (__unused NSException *e) {} }
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{   // r26：新消息胶囊候选（开关开着才记）
        __strong typeof(weakChat) sc = weakChat;
        if (sc) { @try { ReusePillCandLog(sc); } @catch (__unused NSException *e) {} }
    });
    for (NSNumber *d in @[@0.1, @0.4, @1.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakChat) strongChat = weakChat;
            if (!strongChat) return;
            @try { ReuseInstallChatSearchButton(strongChat); } @catch (__unused NSException *e) {}
            @try { ReuseHideNavSubtitle(strongChat); } @catch (__unused NSException *e) {}
        });
    }
    if (!gReuseRestoreKeyboard) return;
    gReuseRestoreKeyboard = NO;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        @try {
            UITextView *tv = ReuseFindInputTextView(strongSelf);
            if (tv) [tv becomeFirstResponder];
        } @catch (__unused NSException *e) {}
    });
}
%end

// v44：光标适配所有打字窗口——不止聊天输入框。
// 任何 UITextView / UITextField 进窗口、或点进去开始打字时，
// 只要是能编辑的、开关开着，就装上平滑光标（去重靠 associated object，
// 同一个输入框反复进出窗口也不会重复装）。
// 聊天输入框那条老路（MMInputToolView 的 didMoveToWindow）留着，
// 两条路装的是同一个管理器，不会冲突。
%hook UITextView
- (void)didMoveToWindow {
    %orig;
    @try {
        if (self.window) ReuseSmoothCursorSetupForInputView(self);
    } @catch (__unused NSException *e) {}
}
- (BOOL)becomeFirstResponder {
    BOOL r = %orig;
    @try {
        if (r) ReuseSmoothCursorSetupForInputView(self);
    } @catch (__unused NSException *e) {}
    return r;
}
%end

static BOOL ReuseSearchFocusHeld(UITextField *tf);   // r18：面板打开动画期间先不让搜索框拿焦点（定义在搜索面板那段）
static BOOL ReuseSearchOwnBlocksNative(UITextField *tf);   // r21：主面板原生输入框不拿焦点，交给我们的输入框（定义在搜索面板那段）
%hook UITextField
- (void)didMoveToWindow {
    %orig;
    @try {
        if (self.window) ReuseSmoothCursorSetupForInputView(self);
    } @catch (__unused NSException *e) {}
}
- (BOOL)becomeFirstResponder {
    if (ReuseSearchFocusHeld(self)) return NO;   // r18：动画完了在 openDone 里再聚焦
    if (ReuseSearchOwnBlocksNative(self)) return NO;   // r21
    BOOL r = %orig;
    @try {
        if (r) ReuseSmoothCursorSetupForInputView(self);
    } @catch (__unused NSException *e) {}
    return r;
}
%end

// ---------- 真功能：往 MMMenuContentView 里加「复用」（兜底） ----------
// v3 诊断结论：长按菜单是 MMMenuWindow -> MMMenuContentView -> MMMenuItemView，
// 内容由 MMMenuItemData.itemRows（行数组）驱动，updateWithData:animated: 是渲染入口。
// v10 起主插入点改到 operationMenuItems，这里只保留兜底：万一菜单不是从
// operationMenuItems 来的，渲染前仍能追加一个「复用」（已做去重检查）。
// 开关：NSUserDefaults 的 WeChatReuseEnabled，默认开；设置页入口见上面 v10。

static BOOL ReuseSwitchEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseEnabled"];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}

// v21 起的开关；0.0-7 起全部默认关（没存过就当关）。
static BOOL ReusePlusLongPressEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReusePlusLongPressEnabled"];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
// 0.0-7：右边缘左滑返回、移除分割线，默认关
static BOOL ReuseEdgeBackEnabled(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseEdgeBack"]; }
static BOOL ReuseNoSeparatorEnabled(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseNoSeparator"]; }
// r4：引用块灰底圆角（值跟随「气泡圆角」），默认关
static BOOL ReuseQuoteRoundEnabled(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseQuoteRound"]; }
static BOOL ReuseInputSwipeEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseInputSwipe"];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
static BOOL ReusePlusSwipeClearEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReusePlusSwipeClearEnabled"];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
static BOOL ReuseClownEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseClownEnabled"];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
static BOOL ReuseAntiRecallEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseAntiRecallEnabled"];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
// v74：防撤回标签字号，10～24，默认 15。
static CGFloat ReuseAntiRecallLabelFontSize(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseAntiRecallLabelFontSize"];
    if (!v) return 15;
    CGFloat f = [v floatValue];
    if (f < 10) f = 10;
    if (f > 24) f = 24;
    return f;
}
// v74：防撤回标签粗细，存 0～1，映射到字重 Light(-0.4)～Black(0.62)，
// 默认存的值对应 Regular(0)。
static CGFloat ReuseAntiRecallLabelWeight(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseAntiRecallLabelWeight"];
    CGFloat t = v ? [v floatValue] : 0.392f;
    if (t < 0) t = 0;
    if (t > 1) t = 1;
    return -0.4f + t * 1.02f;
}
// v74：防撤回标签颜色，预设选，默认红色，存颜色名。
static NSArray<NSString *> *ReuseAntiRecallLabelColorNames(void) {
    return @[@"红色", @"橙色", @"黄色", @"绿色", @"蓝色", @"紫色", @"粉色", @"黑色", @"灰色", @"白色"];
}
static UIColor *ReuseAntiRecallLabelColorForName(NSString *name) {
    if ([name isEqualToString:@"橙色"]) return [UIColor colorWithRed:0.95 green:0.55 blue:0.10 alpha:1];
    if ([name isEqualToString:@"黄色"]) return [UIColor colorWithRed:0.90 green:0.70 blue:0.05 alpha:1];
    if ([name isEqualToString:@"绿色"]) return [UIColor colorWithRed:0.15 green:0.70 blue:0.30 alpha:1];
    if ([name isEqualToString:@"蓝色"]) return [UIColor colorWithRed:0.10 green:0.45 blue:0.95 alpha:1];
    if ([name isEqualToString:@"紫色"]) return [UIColor colorWithRed:0.55 green:0.30 blue:0.90 alpha:1];
    if ([name isEqualToString:@"粉色"]) return [UIColor colorWithRed:0.95 green:0.40 blue:0.65 alpha:1];
    if ([name isEqualToString:@"黑色"]) return [UIColor blackColor];
    if ([name isEqualToString:@"灰色"]) return [UIColor colorWithRed:0.55 green:0.55 blue:0.55 alpha:1];
    if ([name isEqualToString:@"白色"]) return [UIColor whiteColor];
    return [UIColor colorWithRed:0.90 green:0.22 blue:0.20 alpha:1];  // 默认「红色」。
}
static NSString *ReuseAntiRecallLabelColorName(void) {
    NSString *name = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseAntiRecallLabelColor"];
    if (!name || ![ReuseAntiRecallLabelColorNames() containsObject:name]) return @"红色";
    return name;
}
static UIColor *ReuseAntiRecallLabelColor(void) {
    return ReuseAntiRecallLabelColorForName(ReuseAntiRecallLabelColorName());
}

// v39：小丑弹窗背景透明度（磨砂透明可调），默认 0.7；
// 存的是 0.2～1.0 的浮点，0.2 最透、1.0 最不透，夹在范围内防越界。
static CGFloat ReuseClownPopupOpacity(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseClownPopupOpacity"];
    if (!v) return 0.7;
    CGFloat f = [v floatValue];
    if (f < 0.2) f = 0.2;
    if (f > 1.0) f = 1.0;
    return f;
}

// v47：长按菜单背景深浅——浅色模式和深色模式分开调，
// 其实是盖在磨砂上的一层黑色，越不透明菜单越暗（白字越清楚）。
// 浅色默认 0.5，深色默认 0.2，范围 0～0.9。
static CGFloat ReuseMenuBgLightAlpha(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseMenuBgLightAlpha"];
    if (!v) return 0.5;
    CGFloat f = [v floatValue];
    if (f < 0) f = 0;
    if (f > 0.9) f = 0.9;
    return f;
}
static CGFloat ReuseMenuBgDarkAlpha(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseMenuBgDarkAlpha"];
    if (!v) return 0.2;
    CGFloat f = [v floatValue];
    if (f < 0) f = 0;
    if (f > 0.9) f = 0.9;
    return f;
}
// v48：长按菜单背景颜色——用户自己选，不再是死板的黑色。
// 存在 NSUserDefaults，key 是 WeChatReuseMenuBgColor，存颜色名。
static NSArray<NSString *> *ReuseMenuBgColorNames(void) {
    return @[@"黑色", @"石墨", @"深蓝", @"深绿", @"深紫", @"酒红", @"白色", @"浅灰", @"天蓝", @"薄荷", @"粉色", @"橙色"];
}
static UIColor *ReuseMenuBgColorForName(NSString *name) {
    if ([name isEqualToString:@"石墨"]) return [UIColor colorWithRed:0.17 green:0.17 blue:0.18 alpha:1];
    if ([name isEqualToString:@"深蓝"]) return [UIColor colorWithRed:0.11 green:0.18 blue:0.29 alpha:1];
    if ([name isEqualToString:@"深绿"]) return [UIColor colorWithRed:0.12 green:0.23 blue:0.18 alpha:1];
    if ([name isEqualToString:@"深紫"]) return [UIColor colorWithRed:0.18 green:0.12 blue:0.24 alpha:1];
    if ([name isEqualToString:@"酒红"]) return [UIColor colorWithRed:0.24 green:0.12 blue:0.14 alpha:1];
    if ([name isEqualToString:@"白色"]) return [UIColor whiteColor];
    if ([name isEqualToString:@"浅灰"]) return [UIColor colorWithRed:0.82 green:0.82 blue:0.84 alpha:1];
    if ([name isEqualToString:@"天蓝"]) return [UIColor colorWithRed:0.66 green:0.85 blue:0.92 alpha:1];
    if ([name isEqualToString:@"薄荷"]) return [UIColor colorWithRed:0.66 green:0.90 blue:0.81 alpha:1];
    if ([name isEqualToString:@"粉色"]) return [UIColor colorWithRed:1.0 green:0.83 blue:0.88 alpha:1];
    if ([name isEqualToString:@"橙色"]) return [UIColor colorWithRed:1.0 green:0.83 blue:0.66 alpha:1];
    return [UIColor blackColor];  // 默认「黑色」，name 为空或不认得也回黑色。
}
static NSString *ReuseMenuBgColorName(void) {
    NSString *name = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseMenuBgColor"];
    if (!name || ![ReuseMenuBgColorNames() containsObject:name]) return @"黑色";
    return name;
}
static UIColor *ReuseMenuBgColor(void) {
    return ReuseMenuBgColorForName(ReuseMenuBgColorName());
}

// v45：长按菜单圆角（0～24，默认 12），设置页「菜单」组里滑杆调。
static CGFloat ReuseMenuCornerRadius(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseMenuCornerRadius"];
    if (!v) return 12;
    CGFloat r = [v floatValue];
    if (r < 0) r = 0;
    if (r > 40) r = 40;
    return r;
}

// v35：平滑光标开关，默认开（没存过就当开，跟其他开关同一路）。
static BOOL ReuseSmoothCursorEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseSmoothCursorEnabled"];
    if (!v) return NO;   // 0.0-7：所有开关默认关（只影响没设过的新用户）
    return [v boolValue];
}
// v48：光标可调参数——放进设置页「输入体验」组，用户自己拖滑杆试效果。
// 轮询间隔（0.02～0.2 秒，默认 0.05）：越短光标跟得越快，太短了反而顿。
// 滑动时长（0.05～0.5 秒，默认 0.15）：越短越跟手，越长越丝滑。
// 光标宽度（1～4pt，默认 2）：越粗越显眼。
// 闪烁间隔（0.3～1.0 秒，默认 0.53）：一次亮暗循环的时间。
static CGFloat ReuseCursorPollInterval(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseCursorPollInterval"];
    if (!v) return 0.05;
    CGFloat f = [v floatValue];
    if (f < 0.02) f = 0.02;
    if (f > 0.2) f = 0.2;
    return f;
}
static CGFloat ReuseCursorAnimDuration(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseCursorAnimDuration"];
    if (!v) return 0.15;
    CGFloat f = [v floatValue];
    if (f < 0.05) f = 0.05;
    if (f > 0.5) f = 0.5;
    return f;
}
static CGFloat ReuseCursorWidth(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseCursorWidth"];
    if (!v) return 2.0;
    CGFloat f = [v floatValue];
    if (f < 1) f = 1;
    if (f > 4) f = 4;
    return f;
}
static CGFloat ReuseCursorBlinkInterval(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseCursorBlinkInterval"];
    if (!v) return 0.53;
    CGFloat f = [v floatValue];
    if (f < 0.3) f = 0.3;
    if (f > 1.0) f = 1.0;
    return f;
}

// v51：主页置顶折叠——几个置顶就触发折叠，默认 7（微信原版），范围 1～20。
static long long ReuseFoldTopCount(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseFoldTopCount"];
    if (!v) return 7;
    long long n = [v longLongValue];
    if (n < 1) n = 1;
    if (n > 20) n = 20;
    return n;
}

// v51：表情包圆角，默认 8，范围 0～30（大部分表情包是透明底 PNG，
// 圆角只在方形表情包上看得出来，这是正常的）。
static CGFloat ReuseEmoticonCornerRadius(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseEmoticonCornerRadius"];
    if (!v) return 8;
    CGFloat r = [v floatValue];
    if (r < 0) r = 0;
    if (r > 30) r = 30;
    return r;
}

// v51：底部输入框圆角，默认 10，范围 0～30。
static CGFloat ReuseInputBoxCornerRadius(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseInputBoxCornerRadius"];
    if (!v) return 10;
    CGFloat r = [v floatValue];
    if (r < 0) r = 0;
    if (r > 30) r = 30;
    return r;
}

// ---------- 平滑光标（SmoothCursor 风格） ----------
// 给聊天输入框装平滑光标：管理器挂在输入框上（associated object），
// 输入框销毁时管理器跟着销毁，自动取消监听、恢复系统光标。
// （kReuseSmoothCursorManagerKey 的前置声明在文件顶部，%hook 里要用。）
// v44：泛化到所有打字窗口——不止聊天输入框，朋友圈、评论、搜索、
// 备注这些能打字的地方都是 UITextView / UITextField，都走同一个通用入口。
// 注册表（弱引用）记下所有装过光标的输入框，开关关闭时一次性全拆掉。
static NSHashTable *gReuseSmoothCursorInputs = nil;

static void ReuseSmoothCursorSetupForInputView(UIView *view) {
    if (!view || !ReuseSmoothCursorEnabled()) return;
    // 只给真正能打字的装：UITextView 要 editable，UITextField 要 enabled；
    // 只读展示用的文本框不装，免得白白挂管理器。
    if ([view isKindOfClass:[UITextView class]]) {
        if (!((UITextView *)view).editable) return;
    } else if ([view isKindOfClass:[UITextField class]]) {
        if (!((UITextField *)view).enabled) return;
    } else {
        return;
    }
    if (objc_getAssociatedObject(view, &kReuseSmoothCursorManagerKey)) return;
    ReuseSmoothCursorManager *mgr = [[ReuseSmoothCursorManager alloc] initWithInputView:(UIView<UITextInput> *)view];
    objc_setAssociatedObject(view, &kReuseSmoothCursorManagerKey, mgr, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!gReuseSmoothCursorInputs) gReuseSmoothCursorInputs = [NSHashTable weakObjectsHashTable];
    [gReuseSmoothCursorInputs addObject:view];
    [mgr start];
}

static void ReuseSmoothCursorSetup(UITextView *tv) {
    ReuseSmoothCursorSetupForInputView(tv);
}


// 开关关闭时一次性拆掉所有窗口的光标（聊天、朋友圈、搜索、评论……都在内）。
static void ReuseSmoothCursorTeardownAll(void) {
    if (!gReuseSmoothCursorInputs) return;
    NSArray *all = [gReuseSmoothCursorInputs allObjects];
    for (UIView *view in all) {
        ReuseSmoothCursorManager *mgr = objc_getAssociatedObject(view, &kReuseSmoothCursorManagerKey);
        if (!mgr) continue;
        [mgr stop];
        objc_setAssociatedObject(view, &kReuseSmoothCursorManagerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [gReuseSmoothCursorInputs removeAllObjects];
}

// 从输入栏（MMInputToolView）挖出里面真正的 UITextView（MMTextView），
// 给它装平滑光标。输入栏的 textView 是 MMGrowTextView（不是 UITextView），
// 真正可编辑的是它里面 KVC _textView 那个 MMTextView。
static void ReuseSetupSmoothCursorFromToolView(id toolView) {
    if (!toolView || !ReuseSmoothCursorEnabled()) return;
    UIView *growView = nil;
    @try { if ([toolView respondsToSelector:@selector(textView)]) growView = [toolView textView]; } @catch (__unused NSException *e) {}
    if (!growView) { @try { if ([toolView respondsToSelector:@selector(getGrowTextView)]) growView = [toolView getGrowTextView]; } @catch (__unused NSException *e) {} }
    if (!growView) { @try { growView = [toolView valueForKey:@"_textView"]; } @catch (__unused NSException *e) {} }
    if (!growView) return;
    UITextView *tv = nil;
    if ([growView isKindOfClass:[UITextView class]]) tv = (UITextView *)growView;
    else tv = ReuseFindTextViewInView(growView);
    if (!tv) return;
    ReuseSmoothCursorSetup(tv);
}

// 在窗口树里找当前聊天页的输入框（开关切换时立即生效用）。
static UITextView *ReuseFindChatInputTextView(void) {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            UIViewController *chatVC = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
            if (!chatVC) continue;
            UITextView *tv = ReuseFindInputTextView(chatVC);
            if (tv) return tv;
        }
    }
    return nil;
}

// ---------- 长按菜单：隐藏后自动重排 + 面板缩小（v18，换成数据层做法） ----------
// v17 的教训：渲染完再动手改 view（删 view、换 _menuItemViews、改 bounds/center）
// 有两个坏处——① 面板位置算错了（第一次重排时箭头还没建出来，底边没守住，
// 面板整体偏高一格）；② 第二次长按直接闪退（删掉的 view 还被控制器那边引用着，
// 再长按就踩到已释放的 view）。
// v18 改成在数据出生时就过滤：hook MMMenuItemData 的 initWithItemRows:...，
// 把要隐藏的项在布局算出来之前就拿掉，再按 maxCountPerLine 重新排成紧凑行，
// 微信自己的布局按紧凑数据算尺寸和位置，面板自然就小了、位置也是对的，
// 不动任何 view，也就不会闪退。只对长按菜单动手（里面有「复制」或「转发」才过滤）。
%hook MMMenuItemData
- (id)initWithItemRows:(id)rows screenWidth:(double)screenWidth maxCountPerLine:(long long)maxCountPerLine menuStyle:(long long)menuStyle customHeaderView:(id)customHeaderView minWidth:(double)minWidth menuItemInnerGap:(double)menuItemInnerGap menuItemWidth:(double)menuItemWidth {
    id useRows = rows;
    @try {
        NSSet *hidden = ReuseHiddenMenuTitles();
        if (hidden.count && [rows isKindOfClass:[NSArray class]]) {
            NSMutableArray *flat = [NSMutableArray array];
            NSUInteger total = 0;
            BOOL isLongPressMenu = NO;
            for (NSArray *row in (NSArray *)rows) {
                if (![row isKindOfClass:[NSArray class]]) continue;
                total += row.count;
                for (id it in row) {
                    NSString *t = nil;
                    @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    if ([t isEqualToString:@"复制"] || [t isEqualToString:@"转发"]) isLongPressMenu = YES;
                    if (![hidden containsObject:t]) [flat addObject:it];
                }
            }
            if (isLongPressMenu && flat.count > 0 && flat.count < total) {
                long long perLine = maxCountPerLine > 0 ? maxCountPerLine : 5;
                NSMutableArray *newRows = [NSMutableArray array];
                for (NSUInteger i = 0; i < flat.count; i += (NSUInteger)perLine) {
                    NSRange range = NSMakeRange(i, MIN((NSUInteger)perLine, flat.count - i));
                    [newRows addObject:[flat subarrayWithRange:range]];
                }
                useRows = newRows;
            }
        }
    } @catch (__unused NSException *e) {}
    return %orig(useRows, screenWidth, maxCountPerLine, menuStyle, customHeaderView, minWidth, menuItemInnerGap, menuItemWidth);
}
%end

// v50：长按菜单磨砂透明 + 圆角可调 + 背景深浅可调 + 去小三角。
// 面板底色清掉（customBackgroundColor 负责填底色），背后贴一层深色磨砂，
// 再盖一层用户选的颜色（深浅按模式分开调），圆角按设置页的滑杆来；
// 磨砂和黑层只建一次，之后只改尺寸、圆角和透明度。
// 小三角（arrowImageView）只清透明度、不改 hidden，还占着位置。
// 面板自适应高度——按按钮的外接矩形算，有多少按钮就多高；
// contentView 本身不开 masksToBounds，只裁磨砂和黑层。
// 磨砂/黑层被微信清掉过就重新贴回。
static void ReuseStyleMenuContentView(MMMenuContentView *contentView) {
    if (!contentView) return;
    @try {
        CGFloat r = ReuseMenuCornerRadius();
        contentView.layer.cornerRadius = r;
        contentView.backgroundColor = [UIColor clearColor];
        if ([contentView respondsToSelector:@selector(setCustomBackgroundColor:)]) {
            [contentView setCustomBackgroundColor:[UIColor clearColor]];
        }
        // 小三角藏掉——只把透明度清零，不改 hidden，这样它还占着位置、
        // 面板底部就不会往上缩（v47 用 hidden 藏，面板底部比原版高了一截）。
        if ([contentView respondsToSelector:@selector(arrowImageView)]) {
            UIView *arrow = [contentView arrowImageView];
            if (arrow) arrow.alpha = 0;
        }
        // 面板区域：自适应高度——按按钮多少算，不用固定高度。
        // 优先用菜单项容器的 frame——它就是原版面板那块（带原版的内边距），
        // 最准；容器拿不到或跟内容视图一样大时，再按按钮的外接矩形算
        // （上下左右各留一点边）；按钮还没排好位时回退到抠小三角的算法。
        // 小三角那截本来就不在容器/按钮框里，自然被抠掉。
        CGRect panelRect = contentView.bounds;
        UIView *containerView = nil;
        if ([contentView respondsToSelector:@selector(menuItemContainerView)]) containerView = [contentView menuItemContainerView];
        if (containerView && !CGRectIsEmpty(containerView.frame) && containerView.frame.size.height < contentView.bounds.size.height - 1) {
            panelRect = containerView.frame;
        } else {
            NSArray *itemViews = nil;
            if ([contentView respondsToSelector:@selector(menuItemViews)]) itemViews = [contentView menuItemViews];
            CGRect box = CGRectNull;
            for (UIView *iv in itemViews) {
                if (!iv || iv.hidden) continue;
                CGRect f = [iv convertRect:iv.bounds toView:contentView];
                if (CGRectIsEmpty(f)) continue;
                box = CGRectIsNull(box) ? f : CGRectUnion(box, f);
            }
            if (!CGRectIsNull(box) && box.size.height > 0) {
                panelRect = CGRectInset(box, -8, -8);
                panelRect = CGRectIntersection(panelRect, contentView.bounds);
            } else {
                UIView *arrowView = nil;
                if ([contentView respondsToSelector:@selector(arrowImageView)]) arrowView = [contentView arrowImageView];
                if (arrowView && !CGRectIsEmpty(arrowView.frame)) {
                    CGRect af = arrowView.frame;
                    if (af.origin.y + af.size.height >= contentView.bounds.size.height - 1) {
                        panelRect = CGRectMake(0, 0, contentView.bounds.size.width, af.origin.y);
                    } else if (af.origin.y <= 1) {
                        CGFloat top = af.origin.y + af.size.height;
                        panelRect = CGRectMake(0, top, contentView.bounds.size.width, contentView.bounds.size.height - top);
                    }
                }
            }
        }
        UIVisualEffectView *glass = objc_getAssociatedObject(contentView, &kReuseMenuGlassKey);
        if (!glass) {
            glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
            glass.userInteractionEnabled = NO;
            objc_setAssociatedObject(contentView, &kReuseMenuGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (glass.superview != contentView) [contentView insertSubview:glass atIndex:0];
        else [contentView sendSubviewToBack:glass];
        glass.frame = panelRect;
        glass.layer.cornerRadius = r;
        glass.layer.masksToBounds = YES;
        // 黑层：盖在磨砂上，调菜单背景深浅；颜色用户自己选，深浅按模式分开记。
        UIView *tint = objc_getAssociatedObject(contentView, &kReuseMenuTintKey);
        if (!tint) {
            tint = [[UIView alloc] init];
            tint.userInteractionEnabled = NO;
            objc_setAssociatedObject(contentView, &kReuseMenuTintKey, tint, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (tint.superview != contentView) [contentView insertSubview:tint atIndex:1];
        tint.frame = panelRect;
        tint.layer.cornerRadius = r;
        tint.layer.masksToBounds = YES;
        BOOL isDark = (contentView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        tint.backgroundColor = ReuseMenuBgColor();
        tint.alpha = isDark ? ReuseMenuBgDarkAlpha() : ReuseMenuBgLightAlpha();
        // 菜单项容器本身也要透明，不然会把磨砂盖住。
        UIView *container = nil;
        if ([contentView respondsToSelector:@selector(menuItemContainerView)]) container = [contentView menuItemContainerView];
        if (container) container.backgroundColor = [UIColor clearColor];
        // 修菜单离消息远（微信 8.0.81 菜单布局变了）：面板（磨砂那块）跟
        // 小三角所在的那一边之间如果空出一截，就把整个菜单往消息那边挪
        // 过去补上（用 transform，不跟微信抢 frame）。
        @try {
            UIView *arrowV = [contentView respondsToSelector:@selector(arrowImageView)] ? [contentView arrowImageView] : nil;
            CGFloat H = contentView.bounds.size.height;
            CGFloat dy = 0, strip = 0;
            NSString *side = @"?";
            if (arrowV && !CGRectIsEmpty(arrowV.frame) && panelRect.size.height < H - 1) {
                CGRect af = arrowV.frame;
                if (CGRectGetMidY(af) > H / 2) {          // 小三角在下：菜单在消息上方
                    side = @"above";
                    CGFloat gap = CGRectGetMinY(af) - CGRectGetMaxY(panelRect);
                    if (gap > 12) dy = gap;
                    // 8.0.81：小三角下面还空出一截（诊断实测 H=167、箭头底=151，空 16），
                    // 这截就是菜单离消息多出来的距离，往下挪补上。
                    strip = H - CGRectGetMaxY(af);
                    if (strip > 6 && strip > dy) dy = strip;
                } else {                                  // 小三角在上：菜单在消息下方
                    side = @"below";
                    CGFloat gap = CGRectGetMinY(panelRect) - CGRectGetMaxY(af);
                    if (gap > 12) dy = -gap;
                    strip = CGRectGetMinY(af);
                    if (strip > 6 && -strip < dy) dy = -strip;
                }
            } else if (!arrowV && panelRect.size.height < H - 1) {
                side = @"noarrow";
            }
            if (fabs(dy) > 200) dy = 0;
            CGRect win = contentView.window ? [contentView convertRect:contentView.bounds toView:nil] : CGRectZero;
            // 按长按目标的实际位置算距离：面板边离目标边留 8pt，多远挪多少
            // （8.0.81 光补小三角下面那截还不够，锚点本身也离得远）。
            CGFloat gapNow = -999;
            BOOL targetFresh = gReuseMenuTargetAt > 0 &&
                [NSDate timeIntervalSinceReferenceDate] - gReuseMenuTargetAt < 3 &&
                !CGRectIsEmpty(gReuseMenuTargetWin) && contentView.window;
            if (targetFresh && ([side isEqualToString:@"above"] || [side isEqualToString:@"below"])) {
                CGFloat add = 0;
                if ([side isEqualToString:@"above"]) {
                    CGFloat panelBottomWin = win.origin.y + CGRectGetMaxY(panelRect);
                    gapNow = CGRectGetMinY(gReuseMenuTargetWin) - panelBottomWin;
                    add = gapNow - 8;
                } else {
                    CGFloat panelTopWin = win.origin.y + CGRectGetMinY(panelRect);
                    gapNow = panelTopWin - CGRectGetMaxY(gReuseMenuTargetWin);
                    add = -(gapNow - 8);
                }
                if (fabs(add) > 2) {
                    CGFloat total = gReuseMenuShiftApplied + add;
                    if (fabs(total) <= 220) dy = total;   // 靠近屏幕底部的消息菜单能离 160 多，上限给足
                    else dy = gReuseMenuShiftApplied;
                } else dy = gReuseMenuShiftApplied;
            }
            // 挪 frame 不用 transform：transform 挪完第二排按钮的点击落点对不上，
            // 点了没反应还把菜单关掉。frame 挪了点击区域跟着走。
            if (!CGAffineTransformIsIdentity(contentView.transform)) contentView.transform = CGAffineTransformIdentity;
            CGFloat delta = dy - gReuseMenuShiftApplied;
            if (fabs(delta) > 0.5 && contentView.superview) {
                CGRect f = contentView.frame;
                f.origin.y += delta;
                contentView.frame = f;
                gReuseMenuShiftApplied = dy;
            }
            // 菜单窗口自己记着一份 menuFrame 做点击判定，不同步的话第二排
            // 落在原 frame 外面，点了被当成点外面把菜单关掉（第一排还在里面所以没事）。
            if (contentView.window && [contentView.window respondsToSelector:NSSelectorFromString(@"setMenuFrame:")]) {
                CGRect mf = [contentView convertRect:contentView.bounds toView:nil];
                ((void (*)(id, SEL, CGRect))objc_msgSend)(contentView.window, NSSelectorFromString(@"setMenuFrame:"), mf);
            }
            gReuseMenuDiag = [NSString stringWithFormat:@"menu: side=%@ H=%.1f panel=%@ arrow=%@ strip=%.1f dy=%.1f win=%@ target=%@ gap=%.1f",
                side, H, NSStringFromCGRect(panelRect), arrowV ? NSStringFromCGRect(arrowV.frame) : @"nil", strip, dy, NSStringFromCGRect(win),
                NSStringFromCGRect(gReuseMenuTargetWin), gapNow];
        } @catch (__unused NSException *e) {}
        // v52：记下现场图标真正的显示色——复用/小丑图标的染法要用这个
        // （见 ReuseMatchedSymbolIcon）。读第一个可见菜单项的图标 tint，
        // 没有就读它的文字色；读到就缓存，下次长按图标就用这个色。
        @try {
            NSArray *menuViews = nil;
            if ([contentView respondsToSelector:@selector(menuItemViews)]) menuViews = [contentView menuItemViews];
            for (UIView *iv in menuViews) {
                if (!iv || iv.hidden) continue;
                UIColor *t = nil;
                if ([iv respondsToSelector:@selector(getIconImageView)]) {
                    id iconIV = [(MMMenuItemView *)iv getIconImageView];
                    if ([iconIV isKindOfClass:[UIImageView class]]) t = ((UIImageView *)iconIV).tintColor;
                }
                if (!t && [iv respondsToSelector:@selector(textLabel)]) {
                    id lab = [(MMMenuItemView *)iv textLabel];
                    if ([lab isKindOfClass:[UILabel class]]) t = ((UILabel *)lab).textColor;
                }
                if (t) { gReuseMenuIconColor = t; break; }
            }
        } @catch (__unused NSException *e) {}
    } @catch (__unused NSException *e) {}
}

%hook MMMenuContentView
- (id)initWithFrame:(CGRect)frame {
    ReuseHookLog(@"MMMenuContentView initWithFrame");
    return %orig;
}
- (void)layoutSubviews {
    %orig;
    // v45：每次排版都把磨砂和圆角贴回最新尺寸（菜单尺寸随内容变）。
    ReuseStyleMenuContentView(self);
}
- (void)setMenuData:(id)data {
    ReuseHookLog([NSString stringWithFormat:@"setMenuData: %@", NSStringFromClass([data class])]);
    %orig;
}
- (void)makeItemsView {
    ReuseHookLog(@"makeItemsView");
    %orig;
}
- (void)updateWithData:(id)data animated:(BOOL)animated {
    @try {
        // 隐藏按钮：不管开关开不开，按名字把对应项从行里拿掉，
        // 再把剩下的按每行 maxCountPerLine 重新排成紧凑的行（不留空行）。
        // （主过滤在 MMMenuItemData 的 init 里，数据出生时就已经是紧凑的；
        //  这里只是兜底，防数据不是走 init 建出来的情况。）
        NSSet *hidden = ReuseHiddenMenuTitles();
        if (hidden.count) {
            NSArray *rows = nil;
            @try { rows = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
            if (rows.count) {
                NSMutableArray *flat = [NSMutableArray array];
                NSUInteger total = 0;
                for (NSArray *row in rows) {
                    total += row.count;
                    for (id it in row) {
                        NSString *t = nil;
                        @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                        if (![hidden containsObject:t]) [flat addObject:it];
                    }
                }
                if (flat.count < total) {
                    long long perLine = 5;
                    @try { NSNumber *n = [data valueForKey:@"maxCountPerLine"]; if (n) perLine = [n longLongValue]; } @catch (__unused NSException *e) {}
                    if (perLine <= 0) perLine = 5;
                    NSMutableArray *newRows = [NSMutableArray array];
                    for (NSUInteger i = 0; i < flat.count; i += (NSUInteger)perLine) {
                        NSRange range = NSMakeRange(i, MIN((NSUInteger)perLine, flat.count - i));
                        [newRows addObject:[flat subarrayWithRange:range]];
                    }
                    if ([data respondsToSelector:@selector(setItemRows:)]) {
                        [data performSelector:@selector(setItemRows:) withObject:newRows];
                    }
                    // 让布局按新的行数重新算一次面板尺寸。
                    if ([data respondsToSelector:@selector(calculateMenuLayout)]) {
                        [data performSelector:@selector(calculateMenuLayout)];
                    }
                }
            }
        }
        if (ReuseSwitchEnabled() || ReuseClownEnabled()) {
            NSString *text = ReuseCurrentLongPressedText();
            NSArray *itemRows = nil;
            @try { itemRows = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
            ReuseHookLog([NSString stringWithFormat:@"updateWithData: data=%@ rows=%lu textLen=%lu switch=ON", NSStringFromClass([data class]), (unsigned long)itemRows.count, (unsigned long)text.length]);
            if (text.length) {
                if (ReuseSwitchEnabled()) gReusePendingText = [text copy];
                id firstItem = nil;
                for (NSArray *row in itemRows) { if (row.count) { firstItem = row[0]; break; } }
                BOOL hasReuse = NO;
                for (NSArray *row in itemRows) for (id it in row) {
                    NSString *t = nil;
                    @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    if ([t isEqualToString:@"复用"]) hasReuse = YES;
                }
                ReuseHookLog([NSString stringWithFormat:@"  firstItem=%@ hasReuse=%d", NSStringFromClass([firstItem class]), hasReuse]);
                if (ReuseSwitchEnabled() && firstItem && !hasReuse && ![hidden containsObject:@"复用"]) {
                    // v10 头文件：MMMenuItem 有 initWithTitle:，点按走 actionBlock。
                    MMMenuItem *newItem = [[%c(MMMenuItem) alloc] initWithTitle:@"复用"];
                    if (!newItem) {
                        newItem = [[[firstItem class] alloc] init];
                        @try { [newItem setValue:@"复用" forKey:@"title"]; } @catch (__unused NSException *e) {}
                    }
                    // 图标：SF Symbol 上下双箭头，拿不到再复用第一项（复制）的图标。
                    UIImage *reuseIcon = ReuseReuseMenuIcon(firstItem);
                    if (reuseIcon) [newItem setValue:reuseIcon forKey:@"iconImage"];
                    NSString *reuseText = [text copy];
                    [newItem setActionBlock:^(id item) {
                        ReuseHideMenu();
                        ReuseFillInputBox(reuseText);
                    }];
                    NSString *nt = nil;
                    @try { nt = [newItem valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                    ReuseHookLog([NSString stringWithFormat:@"  newItem=%@ title=%@", NSStringFromClass([newItem class]), nt ?: @"(nil)"]);
                    NSMutableArray *newRows = [itemRows mutableCopy];
                    NSMutableArray *lastRow = nil;
                    if (newRows.count) lastRow = [[newRows lastObject] mutableCopy];
                    if (!lastRow) {
                        lastRow = [NSMutableArray array];
                        [newRows addObject:lastRow];
                    } else {
                        [newRows replaceObjectAtIndex:newRows.count - 1 withObject:lastRow];
                    }
                    [lastRow addObject:newItem];
                    if ([data respondsToSelector:@selector(setItemRows:)]) {
                        [data performSelector:@selector(setItemRows:) withObject:newRows];
                        NSArray *rowsAfter = nil;
                        @try { rowsAfter = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
                        NSUInteger total = 0;
                        for (NSArray *r in rowsAfter) total += r.count;
                        ReuseHookLog([NSString stringWithFormat:@"  appended 复用 to last row, rowsAfter=%lu totalItems=%lu", (unsigned long)rowsAfter.count, (unsigned long)total]);
                    } else {
                        ReuseHookLog(@"  setItemRows NOT FOUND");
                    }
                }
                // 「小丑」兜底：跟「复用」同一路，点按走 actionBlock / onItemButtonClick。
                if (ReuseClownEnabled() && firstItem && ![hidden containsObject:@"小丑"]) {
                    BOOL hasClown = NO;
                    NSArray *rowsNow = nil;
                    @try { rowsNow = [data valueForKey:@"itemRows"]; } @catch (__unused NSException *e) {}
                    if (!rowsNow) rowsNow = itemRows;
                    for (NSArray *row in rowsNow) for (id it in row) {
                        NSString *t = nil;
                        @try { t = [it valueForKey:@"title"]; } @catch (__unused NSException *e) {}
                        if ([t isEqualToString:@"小丑"]) hasClown = YES;
                    }
                    if (!hasClown) {
                        MMMenuItem *clownItem = [[%c(MMMenuItem) alloc] initWithTitle:@"小丑"];
                        if (!clownItem) {
                            clownItem = [[[firstItem class] alloc] init];
                            @try { [clownItem setValue:@"小丑" forKey:@"title"]; } @catch (__unused NSException *e) {}
                        }
                        UIImage *clownIcon = ReuseClownMenuIcon(firstItem);
                        if (clownIcon) [clownItem setValue:clownIcon forKey:@"iconImage"];
                        CMessageWrap *clownWrap = ReuseCurrentLongPressedWrap();
                        NSString *clownText = [text copy];
                        if (clownWrap) gReuseClownWrap = clownWrap;
                        [clownItem setActionBlock:^(id item) {
                            ReuseHideMenu();
                            if (clownWrap) ReuseShowClownEdit(clownWrap, clownText, ReuseRichTextViewOfLongPressedMessage());
                        }];
                        // 追加到最后一行；满了（>= maxCountPerLine）就另起一行。
                        long long maxPerLine = 5;
                        @try { id v = [data valueForKey:@"maxCountPerLine"]; if ([v respondsToSelector:@selector(longLongValue)]) maxPerLine = [v longLongValue]; } @catch (__unused NSException *e) {}
                        NSMutableArray *newRows2 = [rowsNow mutableCopy];
                        NSMutableArray *lastRow2 = nil;
                        if (newRows2.count) lastRow2 = [[newRows2 lastObject] mutableCopy];
                        if (!lastRow2) {
                            lastRow2 = [NSMutableArray array];
                            [newRows2 addObject:lastRow2];
                        } else if ((long long)lastRow2.count >= maxPerLine) {
                            lastRow2 = [NSMutableArray array];
                            [newRows2 addObject:lastRow2];
                        } else {
                            [newRows2 replaceObjectAtIndex:newRows2.count - 1 withObject:lastRow2];
                        }
                        [lastRow2 addObject:clownItem];
                        if ([data respondsToSelector:@selector(setItemRows:)]) {
                            [data performSelector:@selector(setItemRows:) withObject:newRows2];
                        }
                        ReuseHookLog(@"updateWithData: appended 小丑 (fallback)");
                    }
                }
            } else {
                gReusePendingText = nil;
            }
        } else {
            ReuseHookLog(@"updateWithData: switch=OFF");
        }
    } @catch (__unused NSException *e) {
        ReuseHookLog([NSString stringWithFormat:@"updateWithData EXCEPTION: %@", e]);
    }
    %orig;
    // v45：菜单搭好后立刻贴磨砂和圆角（排版时 layoutSubviews 还会再贴一次）。
    ReuseStyleMenuContentView(self);
}
%end

%hook MMMenuItemView
- (void)onItemButtonClick:(id)sender {
    NSString *title = nil;
    @try { title = [[self valueForKey:@"menuItem"] valueForKey:@"title"]; } @catch (__unused NSException *e) {}
    ReuseHookLog([NSString stringWithFormat:@"onItemButtonClick: title=%@", title ?: @"(nil)"]);
    if ([title isEqualToString:@"复用"]) {
        // v11：不要只依赖 gReusePendingText——v10 点按到了这里却没反应，
        // 很可能就是它在点按时是空的（或关菜单/填框悄悄失败）。
        // 没有就现算，再没有才交给 %orig（让 actionBlock 再试一次）。
        NSString *text = gReusePendingText;
        gReusePendingText = nil;
        if (!text.length) text = ReuseCurrentLongPressedText();
        if (text.length) {
            ReuseHookLog([NSString stringWithFormat:@"onItemButtonClick 复用: fill len=%lu", (unsigned long)text.length]);
            ReuseHideMenu();
            ReuseFillInputBox(text);
        } else {
            ReuseHookLog(@"onItemButtonClick 复用: NO TEXT, fall back to %orig");
            %orig;
        }
        return;
    }
    if ([title isEqualToString:@"小丑"]) {
        // 同复用一路：先用建菜单时存的 wrap，拿不到就现算；
        // 再没有才交给 %orig（让 actionBlock 再试一次）。
        CMessageWrap *wrap = gReuseClownWrap;
        gReuseClownWrap = nil;
        if (!wrap) wrap = ReuseCurrentLongPressedWrap();
        NSString *text = wrap ? ReuseTextFromWrap(wrap) : nil;
        if (!text.length) text = ReuseCurrentLongPressedText();
        if (wrap && text.length) {
            ReuseHookLog(@"onItemButtonClick 小丑: show edit");
            ReuseHideMenu();
            ReuseShowClownEdit(wrap, text, ReuseRichTextViewOfLongPressedMessage());
        } else {
            ReuseHookLog(@"onItemButtonClick 小丑: NO WRAP/TEXT, fall back to %orig");
            %orig;
        }
        return;
    }
    %orig;
}
%end

// v51：主页置顶折叠——阈值是 MainSessionMgr 上的可写属性，默认 7。
// 直接 hook getter 返回设置页的值，微信每次判断折不折都走这里，
// 不怕实现里别处又把它改回 7。
%hook MainSessionMgr
- (long long)minTopCountToFold {
    return ReuseFoldTopCount();
}
%end

// v51：表情包圆角——表情在 EmoticonMessageCellView 的 m_emoticonView 里，
// 真正的图片是它里面那个 m_animatedImageView（UIImageView）。
// 应用内分享的表情包是 AppEmoticonMessageCellView，自己也有一份
// m_emoticonView 和 layoutContentView，单独再 hook 一次。
%hook EmoticonMessageCellView
- (void)layoutContentView {
    %orig;
    @try {
        UIView *emoView = [self valueForKey:@"m_emoticonView"];
        UIView *imgView = emoView ? [emoView valueForKey:@"m_animatedImageView"] : nil;
        if (imgView) {
            // v52：底色清掉，防透明表情的角透出白色（跟图片消息同理）。
            imgView.backgroundColor = [UIColor clearColor];
            imgView.layer.cornerRadius = ReuseEmoticonCornerRadius();
            imgView.layer.masksToBounds = YES;
        }
    } @catch (__unused NSException *e) {}
}
%end
%hook AppEmoticonMessageCellView
- (void)layoutContentView {
    %orig;
    @try {
        UIView *emoView = [self valueForKey:@"m_emoticonView"];
        UIView *imgView = emoView ? [emoView valueForKey:@"m_animatedImageView"] : nil;
        if (imgView) {
            // v52：底色清掉，防透明表情的角透出白色（跟图片消息同理）。
            imgView.backgroundColor = [UIColor clearColor];
            imgView.layer.cornerRadius = ReuseEmoticonCornerRadius();
            imgView.layer.masksToBounds = YES;
        }
    } @catch (__unused NSException *e) {}
}
%end

// v62：判断一个输入框是不是聊天页底部的那个——顺着 superview 链往上找，
//      找到 MMInputToolView 就是聊天输入框；搜索框里的输入框不在工具栏里，
//      那圈黑框就出在它身上，聊天输入框才画边框，搜索框里不画。
static BOOL ReuseIsInsideInputToolView(UIView *view) {
    Class toolClass = NSClassFromString(@"MMInputToolView");
    if (!toolClass) return YES;
    UIView *v = view;
    while (v) {
        if ([v isKindOfClass:toolClass]) return YES;
        v = v.superview;
    }
    return NO;
}

// v51：底部输入框圆角——输入框的圆角是 MMGrowTextView 的背景图，
// 微信自己有 setBackgroundImageCornerRadius: 这个接口，
// 直接调它，圆角能调大也能调小；每次排版都重调一次，
// 多行变高也不会丢。里面的内阴影视图（如果有）也同步调。
%hook MMGrowTextView
- (void)layoutSubviews {
    %orig;
    @try {
        CGFloat r = ReuseInputBoxCornerRadius();
        [self setBackgroundImageCornerRadius:(double)r];
        // v54：外框是输入框自身图层（MMGrowTextView 自己那层）的边框——
        // 前三版同步的都是别的层（背景图层、假背景、内阴影），所以框从来没动过。
        // 像素证据：外框直边跟白盒子基本重合（只差 1px 描边宽度），
        // 圆角是原始值（约 10pt），白盒子是滑杆值。直接把这层边框清掉，
        // 再在背景图层上按新圆角重画一圈（颜色粗细沿用微信原来那圈，
        // 浅色深色都对）；不要只改 self.layer.cornerRadius——
        // 框的位置在 grow view 的边界上，比白盒子大 1px，改圆角不改位置，
        // 框还是会以“光晕”形式留在白盒子外面。
        CGFloat oldBorderWidth = self.layer.borderWidth;
        CGColorRef oldBorderColor = self.layer.borderColor;
        self.layer.borderWidth = 0;
        UIView *bgView = nil;
        @try { bgView = [self valueForKey:@"_backgroundView"]; } @catch (__unused NSException *e) {}
        if (bgView) {
            bgView.layer.cornerRadius = r;
            bgView.layer.masksToBounds = YES;
            bgView.backgroundColor = [UIColor clearColor];
            // v62：背景图层上按新圆角重画一圈边框，只画在聊天输入框上。
            // 搜索框里的输入框也是 MMGrowTextView，之前不分青红皂白都画，
            // 那圈就成了搜索框里那圈黑框，还跟着圆角滑杆变；搜索框里不该有框。
            if (ReuseIsInsideInputToolView(self)) {
                CGFloat w = oldBorderWidth > 0 ? oldBorderWidth : (1.0 / [UIScreen mainScreen].scale);
                bgView.layer.borderWidth = w;
                bgView.layer.borderColor = oldBorderColor ? oldBorderColor : [UIColor separatorColor].CGColor;
            } else {
                bgView.layer.borderWidth = 0;
            }
            bgView.layer.cornerRadius = r;
        }
        // v52 的递归同步保留（内阴影若在子树里，它就是对的）。
        ReuseSyncInputInnerShadow(self, r);
        // v57：麦克风（听写图标）后面的白色遮罩盖住了输入框右边圆角，
        // 在这里也清一次（图标自己的排版里也会清，双保险）。
        UIView *dictationIcon = nil;
        @try { dictationIcon = [self valueForKey:@"_dictationIcon"]; } @catch (__unused NSException *e) {}
        ReuseClearDictationIconBackground(dictationIcon);
    } @catch (__unused NSException *e) {}
}
%end

// v57：听写图标自己的排版——updateMask 会在排版时重设遮罩，
// 在它后面清才盖得住，圆角就不会再被白底遮成直角。
%hook MMGrowDictationIconView
- (void)layoutSubviews {
    %orig;
    @try {
        ReuseClearDictationIconBackground(self);
    } @catch (__unused NSException *e) {}
}
%end

// v73 防撤回：拦下对方撤回的处理——原消息保留、不出撤回提示，
// 只记下被撤回消息的 ID，聊天页贴红色「已撤回」标签。
// 自己撤回的不拦（照常出提示）。几层都拦，任一层生效都保住原消息：
// onRevokeMsg: 是入口，addRevokeWrap:... 带原消息（记 ID 最准），
// replaceRevokedMsg:/batchReplaceRevokedMsg: 是把原消息换成提示那一步。
%hook MessageRevokeMgr
- (void)onRevokeMsg:(id)wrap {
    if (!ReuseAntiRecallEnabled() || ReuseAntiRecallWrapIsMine(wrap)) { %orig; return; }
    @try {
        ReuseAntiRecallRecordFromRevokeXML([(CMessageWrap *)wrap m_nsContent]);
    } @catch (__unused id e) {}
    ReuseAntiRecallRefreshVisibleLabels();
    // 不调 %orig：原消息保留，不出撤回提示。
}
- (void)addRevokeWrap:(id)wrap toChat:(id)chat originMsgWrap:(id)origin {
    if (!ReuseAntiRecallEnabled() || ReuseAntiRecallWrapIsMine(origin)) { %orig; return; }
    ReuseAntiRecallRecordWrap(origin);
    ReuseAntiRecallRefreshVisibleLabels();
}
- (void)addRevokeWrapNewFormat:(id)wrap toChat:(id)chat originMsgWrap:(id)origin {
    if (!ReuseAntiRecallEnabled() || ReuseAntiRecallWrapIsMine(origin)) { %orig; return; }
    ReuseAntiRecallRecordWrap(origin);
    ReuseAntiRecallRefreshVisibleLabels();
}
- (void)addRevokeWrapLegacy:(id)wrap toChat:(id)chat originMsgWrap:(id)origin {
    if (!ReuseAntiRecallEnabled() || ReuseAntiRecallWrapIsMine(origin)) { %orig; return; }
    ReuseAntiRecallRecordWrap(origin);
    ReuseAntiRecallRefreshVisibleLabels();
}
- (void)replaceRevokedMsg:(id)arg {
    if (!ReuseAntiRecallEnabled()) { %orig; return; }
    if ([arg isKindOfClass:%c(CMessageWrap)]) {
        if (ReuseAntiRecallWrapIsMine(arg)) { %orig; return; }
        ReuseAntiRecallRecordWrap(arg);
    }
    ReuseAntiRecallRefreshVisibleLabels();
}
- (void)batchReplaceRevokedMsg:(id)arg {
    if (!ReuseAntiRecallEnabled()) { %orig; return; }
    if ([arg isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)arg) {
            if ([item isKindOfClass:%c(CMessageWrap)] && !ReuseAntiRecallWrapIsMine(item)) {
                ReuseAntiRecallRecordWrap(item);
            }
        }
    }
    ReuseAntiRecallRefreshVisibleLabels();
}
%end

// v73 防撤回标签：消息 cell 排版完，照气泡位置贴/藏红色「已撤回」。
// ---------- 0.0-4：多选界面拖动排序 ----------
// 多选界面每条消息最左边加一个拖动把柄（只是画出来的竖排小点，不挡点按）。
// 按住把柄那一条（左边 26pt）就能拖：消息截图浮起跟手，绿线标出落点，
// 换落点轻震，松手按新位置改这条消息的发送时间（微信按时间排序），
// 前后同一秒就把后面几条往后挤 1 秒，再写本机数据库、刷新列表。
// 写库的方法在运行时找；没找到或出错时，诊断信息存起来，
// 设置面板「聊天页面」里「复制排序诊断」能复制出来发给我。
static const NSInteger kReuseSortHandleTag = 987640;
static NSString * const kReuseSortDiagKey = @"WeChatReuseSortDiag";
static __weak UIView *gReuseSortBar = nil;   // 0.0-6：多选底部工具栏
static BOOL ReuseMsgSortEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseMsgSortEnabled"];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
static BOOL ReuseHideScreenshotForwardEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseHideScreenshotForward"];
}
static BOOL ReuseHideGroupOrigNameEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseHideGroupOrigName"];
}
static BOOL ReuseRoundAvatarEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseRoundAvatar"];
}
static CGFloat ReuseAvatarCornerRadius(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseAvatarCornerRadius"];
    CGFloat r = v ? [v floatValue] : 8.0;
    return MIN(MAX(r, 0), 20);
}
static BOOL ReuseQuoteLocateEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseQuoteLocate"];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
static BOOL ReuseChatSearchButtonEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:@"WeChatReuseChatSearchButton"];
    return v ? [v boolValue] : NO;   // 0.0-7：默认关
}
// 0.0-7 r2：诊断用，所有开关当前状态（tag=值）
static NSString *ReuseSwitchStatesString(void) {
    return [NSString stringWithFormat:@"0=%d 1=%d 2=%d 3=%d 5=%d 19=%d 30=%d 40=%d 41=%d 42=%d 43=%d 44=%d 45=%d 47=%d 48=%d 49=%d 50=%d 54=%d 55=%d 56=%d",
        ReuseSwitchEnabled(), ReusePlusLongPressEnabled(), ReusePlusSwipeClearEnabled(), ReuseClownEnabled(), ReuseSmoothCursorEnabled(),
        ReuseAntiRecallEnabled(), ReuseRoundBubbleEnabled(), ReuseMsgSortEnabled(), ReuseHideScreenshotForwardEnabled(), ReuseHideGroupOrigNameEnabled(),
        ReuseRoundAvatarEnabled(), ReuseQuoteLocateEnabled(), ReuseChatSearchButtonEnabled(), ReuseInputSwipeEnabled(), ReuseEdgeBackEnabled(), ReuseNoSeparatorEnabled(), ReuseQuoteRoundEnabled(),
        ReuseNoteNativeEnabled(), ReuseNewMsgPillGlassEnabled(), ReuseEdgeBackNativeEnabled()];
}
static void ReuseDiagLog(NSString *line) {
    @try {
        NSString *old = [[NSUserDefaults standardUserDefaults] stringForKey:@"WeChatReuseFeatureDiag"] ?: @"";
        NSString *all = [old stringByAppendingFormat:@"%@\n", line];
        // r20：40000 字，子页树不再把需要的行挤掉
        if (all.length > 40000) all = [all substringFromIndex:all.length - 40000];
        [[NSUserDefaults standardUserDefaults] setObject:all forKey:@"WeChatReuseFeatureDiag"];
        [[NSUserDefaults standardUserDefaults] synchronize];
    } @catch (__unused NSException *e) {}
}
static NSString *ReuseSwipeActionName(BOOL left) {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:left ? @"WeChatReuseSwipeLeftAction" : @"WeChatReuseSwipeRightAction"];
    if (v.length) return v;
    return left ? @"复读" : @"引用";
}
static UIViewController *ReuseSortChatVCForView(UIView *v) {
    Class c1 = NSClassFromString(@"BaseMsgContentViewController");
    if (!c1) return nil;
    for (UIResponder *r = v; r; r = r.nextResponder) {
        if ([r isKindOfClass:c1]) return (UIViewController *)r;
    }
    return nil;
}
static BOOL ReuseSortLabelHasPrefix(UIView *v, int depth) {
    // 0.0-5：只认看得见的（隐藏或透明的旧标题不算）
    if (!v || depth < 0 || v.hidden || v.alpha < 0.01 || !v.window) return NO;
    if ([v isKindOfClass:[UILabel class]]) {
        NSString *t = ((UILabel *)v).text;
        if ([t hasPrefix:@"已选择"] || [t hasPrefix:@"选择消息"]) return YES;
    }
    for (UIView *s in v.subviews) if (ReuseSortLabelHasPrefix(s, depth - 1)) return YES;
    return NO;
}
// 是否在多选：先试几个常见的属性名（找到能用的就记住），再看标题是不是「已选择…」。
static BOOL ReuseSortMultiSelectActive(UIViewController *vc) {
    if (!vc) return NO;
    static NSMutableDictionary *workingKey = nil;
    if (!workingKey) workingKey = [NSMutableDictionary dictionary];
    NSString *cls = NSStringFromClass([vc class]);
    NSString *known = workingKey[cls];
    NSArray *keys = known ? (known.length ? @[known] : @[]) : @[@"isMultiSelectMode", @"isInMultiSelectMode", @"m_bIsMultiSelectMode",
        @"m_isMultiSelectMode", @"m_bMultiSelect", @"m_bMultiSelectMode", @"isMultiSelect", @"multiSelectMode", @"m_bIsInMultiSelect"];
    for (NSString *k in keys) {
        id v = nil;
        @try { v = [vc valueForKey:k]; } @catch (__unused NSException *e) { continue; }
        if (![v respondsToSelector:@selector(boolValue)]) continue;
        if (!known) { workingKey[cls] = k; known = k; }
        if ([v boolValue]) return YES;
        break;
    }
    if (!known) workingKey[cls] = @"";
    return NO;
}
static NSString *gReuseSortModeVia = @"";
static BOOL ReuseSortInputBarVisible(UIViewController *vc);
static UIView *ReuseSortFindToolbarContainer(UIView *v, UIView *root, int depth);
static BOOL ReuseSortMultiSelectActiveTitleFirstRaw(UIViewController *vc);
// 0.0-6：结果缓存 0.15 秒（滚动时每个 cell 排版都会问，不能每次都遍历视图树）。
static BOOL ReuseSortMultiSelectActiveTitleFirst(UIViewController *vc) {
    static __weak UIViewController *lastVC = nil;
    static CFTimeInterval lastT = 0;
    static BOOL lastV = NO;
    CFTimeInterval now = CACurrentMediaTime();
    if (vc && vc == lastVC && now - lastT < 0.15) return lastV;
    lastV = ReuseSortMultiSelectActiveTitleFirstRaw(vc);
    lastVC = vc;
    lastT = now;
    return lastV;
}
static BOOL ReuseSortMultiSelectActiveTitleFirstRaw(UIViewController *vc) {
    if (!vc) return NO;
    // 0.0-6：底部输入栏看得见就不算多选（退出多选后标题/属性可能还残留）；
    // 但如果多选工具栏也找得到（微信把工具栏盖在输入栏上面的情况），以工具栏为准。
    if (ReuseSortInputBarVisible(vc) && !ReuseSortFindToolbarContainer(vc.view, vc.view, 8)) return NO;
    // 0.0-5：标题优先。看到过一次「已选择…」标题，以后就只认标题，
    // 属性名那条路只在从没见过标题时兜底（防止属性一直是 YES 导致退出后把柄不消失）。
    static BOOL titleSeen = NO;
    BOOL t = [vc.navigationItem.title hasPrefix:@"已选择"] ||
             ReuseSortLabelHasPrefix(vc.navigationItem.titleView, 3) ||
             ReuseSortLabelHasPrefix(vc.navigationController.navigationBar, 5);
    if (t) { titleSeen = YES; gReuseSortModeVia = @"title"; return YES; }
    if (titleSeen) return NO;
    BOOL k = ReuseSortMultiSelectActive(vc);
    if (k) gReuseSortModeVia = @"key";
    return k;
}
static UIView *ReuseSortMessageCellView(UIView *v, int depth) {
    static Class cmc = nil;
    if (!cmc) cmc = NSClassFromString(@"CommonMessageCellView");
    if (!v || depth < 0) return nil;
    if (cmc && [v isKindOfClass:cmc]) return v;
    for (UIView *s in v.subviews) { UIView *f = ReuseSortMessageCellView(s, depth - 1); if (f) return f; }
    return nil;
}
static char kReuseSortWrapCacheKey;
static CMessageWrap *ReuseSortWrapForCellView(UIView *cellView) {
    if (!cellView) return nil;
    id vm = nil;
    @try { vm = [(CommonMessageCellView *)cellView viewModel]; } @catch (__unused NSException *e) {}
    id holder = vm ?: cellView;
    CMessageWrap *w = objc_getAssociatedObject(holder, &kReuseSortWrapCacheKey);
    if (w) return w;
    for (NSString *s in @[@"messageWrap", @"msgWrap"]) {
        SEL sel = NSSelectorFromString(s);
        if (vm && [vm respondsToSelector:sel]) {
            @try { id x = ((id (*)(id, SEL))objc_msgSend)(vm, sel); if ([x isKindOfClass:%c(CMessageWrap)]) { w = x; break; } } @catch (__unused NSException *e) {}
        }
    }
    if (!w) w = ReuseWrapFromObject(vm ?: cellView);
    if (w) objc_setAssociatedObject(holder, &kReuseSortWrapCacheKey, w, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return w;
}
static CMessageWrap *ReuseSortWrapForTableCell(UITableViewCell *cell) {
    return ReuseSortWrapForCellView(ReuseSortMessageCellView(cell, 6));
}
static unsigned int ReuseSortTime(CMessageWrap *w) {
    @try { return [[w valueForKey:@"m_uiCreateTime"] unsignedIntValue]; } @catch (__unused NSException *e) {}
    return 0;
}

// 把柄外观：两列三行小圆点，跟随文字颜色。
@interface ReuseSortHandleView : UIView
@property (nonatomic, assign) CGFloat gripCenterY;
@end
@implementation ReuseSortHandleView
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        self.tag = kReuseSortHandleTag;
    }
    return self;
}
- (void)setGripCenterY:(CGFloat)y { if (fabs(_gripCenterY - y) > 0.5) { _gripCenterY = y; [self setNeedsDisplay]; } }
- (void)drawRect:(CGRect)rect {
    [[UIColor colorWithWhite:0.55 alpha:0.75] setFill];
    CGFloat d = 2.6, stepX = 4.6, stepY = 4.8, x0 = 9;
    CGFloat y0 = self.gripCenterY - stepY - d / 2.0;
    for (int r = 0; r < 3; r++) for (int c = 0; c < 2; c++) {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x0 + c * stepX, y0 + r * stepY, d, d)] fill];
    }
}
@end

@interface ReuseSortDragController : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UITableView *tableView;
@property (nonatomic, weak) UIViewController *chatVC;
@property (nonatomic, weak) UITableViewCell *sourceCell;
@property (nonatomic, strong) CMessageWrap *sourceWrap;
@property (nonatomic, strong) id sourceTimeNode;   // 拖的是时间条时，它的 ChatTimeViewModel
@property (nonatomic, strong) UIView *snapshot;
@property (nonatomic, strong) UIView *indicator;
@property (nonatomic, assign) CGFloat touchOffsetY;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, assign) CGFloat lastY;
@property (nonatomic, strong) CMessageWrap *targetNext;   // 落在它前面；nil = 落在 targetPrev 后面
@property (nonatomic, strong) CMessageWrap *targetPrev;
@property (nonatomic, assign) BOOL hasTarget;
@property (nonatomic, assign) NSInteger barSide;   // 0 普通；1 落在时间条正上方（归前一段）；2 落在时间条正下方（归后一段）
@property (nonatomic, strong) UISelectionFeedbackGenerator *tick;
+ (instancetype)shared;
@end

static NSString *ReuseSortMove(UIViewController *chatVC, UITableView *tv, CMessageWrap *src, CMessageWrap *next, CMessageWrap *prevHint, NSInteger barSide);
static NSString *ReuseSortMoveTime(UIViewController *chatVC, UITableView *tv, id timeNode, CMessageWrap *next, CMessageWrap *prevHint);
static id ReuseSortTimeNodeForCell(UITableViewCell *cell);

static NSString *ReuseSortRestoreChat(UIViewController *chatVC, UITableView *tv);
static NSString *ReuseSortChatNameOfWrap(CMessageWrap *w);
static void ReuseSortRecordOriginals(NSString *chat, NSArray *wraps);
static void ReuseSortReapplyVisible(UIViewController *chatVC);
static UIView *ReuseSortFindCheckbox(UIView *root, UITableViewCell *cell, int depth);
@implementation ReuseSortDragController
+ (instancetype)shared { static ReuseSortDragController *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [self new]; }); return s; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    if (!ReuseMsgSortEnabled() || self.snapshot) return NO;
    UIView *cell = g.view;
    if (![cell isKindOfClass:[UITableViewCell class]]) return NO;
    if (!ReuseSortMultiSelectActiveTitleFirst(ReuseSortChatVCForView(cell))) return NO;
    // 时间条没有圆圈，整行都能长按拖。
    if (ReuseSortTimeNodeForCell((UITableViewCell *)cell)) return YES;
    // 0.0-7：只认按在多选圆圈上（四周放宽 10pt）；找不到圆圈就认最左边 40pt。
    CGPoint pt = [touch locationInView:cell];
    UIView *cb = ReuseSortFindCheckbox(cell, (UITableViewCell *)cell, 4);
    if (cb) return CGRectContainsPoint(CGRectInset([cb.superview convertRect:cb.frame toView:cell], -10, -10), pt);
    return pt.x <= 40;
}
- (void)onLongPress:(UILongPressGestureRecognizer *)g {
    switch (g.state) {
        case UIGestureRecognizerStateBegan: [self beginWith:g]; break;
        case UIGestureRecognizerStateChanged: self.lastY = [g locationInView:self.tableView].y; [self moveTo:self.lastY]; break;
        case UIGestureRecognizerStateEnded: [self finish:YES]; break;
        default: [self finish:NO]; break;
    }
}
- (void)beginWith:(UILongPressGestureRecognizer *)g {
    UITableViewCell *cell = (UITableViewCell *)g.view;
    UITableView *tv = nil;
    for (UIView *v = cell.superview; v; v = v.superview) if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    CMessageWrap *w = ReuseSortWrapForTableCell(cell);
    id timeNode = w ? nil : ReuseSortTimeNodeForCell(cell);
    if (!tv || (!w && !timeNode)) return;
    self.tableView = tv;
    self.chatVC = ReuseSortChatVCForView(tv);
    self.sourceCell = cell;
    self.sourceWrap = w;
    self.sourceTimeNode = timeNode;
    self.hasTarget = NO;
    UIView *snap = [cell snapshotViewAfterScreenUpdates:NO];
    snap.frame = [cell convertRect:cell.bounds toView:tv];
    snap.layer.shadowColor = [UIColor blackColor].CGColor;
    snap.layer.shadowOpacity = 0.25;
    snap.layer.shadowRadius = 12;
    snap.layer.shadowOffset = CGSizeMake(0, 6);
    [tv addSubview:snap];
    self.snapshot = snap;
    CGFloat y = [g locationInView:tv].y;
    self.touchOffsetY = y - snap.center.y;
    self.lastY = y;
    [UIView animateWithDuration:0.2 animations:^{
        snap.transform = CGAffineTransformMakeScale(1.03, 1.03);
        cell.alpha = 0.3;
    }];
    UIView *ind = [[UIView alloc] initWithFrame:CGRectMake(30, 0, tv.bounds.size.width - 42, 3)];
    ind.backgroundColor = [UIColor colorWithRed:0.03 green:0.76 blue:0.38 alpha:1];
    ind.layer.cornerRadius = 1.5;
    ind.hidden = YES;
    [tv addSubview:ind];
    self.indicator = ind;
    tv.scrollEnabled = NO;
    UIImpactFeedbackGenerator *imp = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [imp impactOccurred];
    self.tick = [UISelectionFeedbackGenerator new];
    [self.tick prepare];
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(onLink)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    [self moveTo:y];
}
// 手指靠近上下边缘时自动滚动。
- (void)onLink {
    UITableView *tv = self.tableView;
    if (!tv || !self.snapshot) return;
    CGFloat top = tv.contentOffset.y + tv.adjustedContentInset.top;
    CGFloat bottom = tv.contentOffset.y + tv.bounds.size.height - tv.adjustedContentInset.bottom;
    CGFloat dy = 0, edge = 70;
    if (self.lastY < top + edge) dy = -MAX(2, (top + edge - self.lastY) / 6);
    else if (self.lastY > bottom - edge) dy = MAX(2, (self.lastY - (bottom - edge)) / 6);
    if (dy == 0) return;
    CGFloat minY = -tv.adjustedContentInset.top;
    CGFloat maxY = MAX(minY, tv.contentSize.height - tv.bounds.size.height + tv.adjustedContentInset.bottom);
    CGFloat ny = MIN(MAX(tv.contentOffset.y + dy, minY), maxY);
    CGFloat real = ny - tv.contentOffset.y;
    if (fabs(real) < 0.1) return;
    tv.contentOffset = CGPointMake(tv.contentOffset.x, ny);
    self.lastY += real;
    [self moveTo:self.lastY];
}
- (void)moveTo:(CGFloat)y {
    UITableView *tv = self.tableView;
    if (!tv || !self.snapshot) return;
    self.snapshot.center = CGPointMake(self.snapshot.center.x, y - self.touchOffsetY);
    // 可见消息按位置排好，同一条消息拆成的几段合成一组。
    NSArray *cells = [tv.visibleCells sortedArrayUsingComparator:^NSComparisonResult(UITableViewCell *a, UITableViewCell *b) {
        return a.frame.origin.y < b.frame.origin.y ? NSOrderedAscending : (a.frame.origin.y > b.frame.origin.y ? NSOrderedDescending : NSOrderedSame);
    }];
    unsigned int srcID = ReuseWrapLocalID(self.sourceWrap);
    // 时间条也算一行：绿线能停在时间条上下，落点按它前后的消息算。
    NSMutableArray *groups = [NSMutableArray array];   // @[wrap或时间节点, minY, maxY, 是否时间条]
    for (UITableViewCell *c in cells) {
        CMessageWrap *w = ReuseSortWrapForTableCell(c);
        if (!w) {
            id tn = ReuseSortTimeNodeForCell(c);
            if (tn && tn != self.sourceTimeNode)
                [groups addObject:[@[tn, @(CGRectGetMinY(c.frame)), @(CGRectGetMaxY(c.frame)), @YES] mutableCopy]];
            continue;
        }
        unsigned int lid = ReuseWrapLocalID(w);
        if (lid == srcID) continue;
        NSMutableArray *last = groups.lastObject;
        if (last && ![last[3] boolValue] && ReuseWrapLocalID(last[0]) == lid) { last[2] = @(CGRectGetMaxY(c.frame)); continue; }
        [groups addObject:[@[w, @(CGRectGetMinY(c.frame)), @(CGRectGetMaxY(c.frame)), @NO] mutableCopy]];
    }
    CMessageWrap *next = nil, *prev = nil;
    CGFloat lineY = 0;
    NSInteger dropAt = (NSInteger)groups.count;
    for (NSInteger gi = 0; gi < (NSInteger)groups.count; gi++) {
        NSArray *g = groups[(NSUInteger)gi];
        CGFloat mid = ([g[1] doubleValue] + [g[2] doubleValue]) / 2.0;
        if (mid > y) { dropAt = gi; break; }
    }
    for (NSInteger gi = dropAt; gi < (NSInteger)groups.count; gi++) {
        if (![groups[(NSUInteger)gi][3] boolValue]) { next = groups[(NSUInteger)gi][0]; break; }
    }
    for (NSInteger gi = dropAt - 1; gi >= 0; gi--) {
        if (![groups[(NSUInteger)gi][3] boolValue]) { prev = groups[(NSUInteger)gi][0]; break; }
    }
    if (dropAt < (NSInteger)groups.count) lineY = [groups[(NSUInteger)dropAt][1] doubleValue];
    else if (groups.count) lineY = [groups.lastObject[2] doubleValue];
    // 落在时间条正上方归前一段、正下方归后一段，不然消息永远只能落到时间条下面。
    NSInteger side = 0;
    BOOL belowIsBar = dropAt < (NSInteger)groups.count && [groups[(NSUInteger)dropAt][3] boolValue];
    BOOL aboveIsBar = dropAt > 0 && [groups[(NSUInteger)dropAt - 1][3] boolValue];
    if (belowIsBar && prev) { side = 1; next = nil; }
    else if (aboveIsBar && next) side = 2;
    if (!next && !prev) return;
    BOOL changed = !self.hasTarget || self.targetNext != next || self.barSide != side || (!next && self.targetPrev != prev) ||
                   fabs((self.indicator.frame.origin.y + 1.5) - lineY) > 0.5;
    self.barSide = side;
    self.targetNext = next;
    self.targetPrev = prev;
    self.hasTarget = YES;
    self.indicator.hidden = NO;
    self.indicator.frame = CGRectMake(30, lineY - 1.5, tv.bounds.size.width - 42, 3);
    [tv bringSubviewToFront:self.indicator];
    [tv bringSubviewToFront:self.snapshot];
    if (changed) { [self.tick selectionChanged]; [self.tick prepare]; }
}
- (void)onRestoreTap:(UIButton *)sender {
    UIViewController *vc = ReuseSortChatVCForView(sender);
    if (!vc) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"恢复原顺序" message:@"把这个聊天里拖动过的消息改回原来的时间（只限已加载的消息）。" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"恢复" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
        NSString *err = ReuseSortRestoreChat(vc, ReuseFindTableView(vc.view));
        NSString *old = [[NSUserDefaults standardUserDefaults] stringForKey:kReuseSortDiagKey] ?: @"";
        [[NSUserDefaults standardUserDefaults] setObject:[old stringByAppendingFormat:@"\nrestore: %@ toolbar=%@\n", err ?: @"ok", gReuseSortBar ? NSStringFromClass([gReuseSortBar class]) : @"nil"] forKey:kReuseSortDiagKey];
        UINotificationFeedbackGenerator *n = [UINotificationFeedbackGenerator new];
        [n notificationOccurred:err ? UINotificationFeedbackTypeWarning : UINotificationFeedbackTypeSuccess];
        if (err && [err hasPrefix:@"partial"]) {
            UIAlertController *b = [UIAlertController alertControllerWithTitle:@"还有没恢复的" message:@"有些拖过的消息还没加载，往上翻一翻再点一次恢复。" preferredStyle:UIAlertControllerStyleAlert];
            [b addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
            [vc presentViewController:b animated:YES completion:nil];
        }
    }]];
    [vc presentViewController:a animated:YES completion:nil];
}
- (void)finish:(BOOL)commit {
    [self.link invalidate];
    self.link = nil;
    UITableView *tv = self.tableView;
    UITableViewCell *cell = self.sourceCell;
    UIView *snap = self.snapshot, *ind = self.indicator;
    self.snapshot = nil;
    self.indicator = nil;
    tv.scrollEnabled = YES;
    [ind removeFromSuperview];
    [UIView animateWithDuration:0.2 animations:^{
        snap.alpha = 0;
        snap.transform = CGAffineTransformIdentity;
        cell.alpha = 1;
    } completion:^(__unused BOOL f) { [snap removeFromSuperview]; }];
    if (!commit || !self.hasTarget || (!self.sourceWrap && !self.sourceTimeNode)) return;
    NSString *err = self.sourceTimeNode
        ? ReuseSortMoveTime(self.chatVC, tv, self.sourceTimeNode, self.targetNext, self.targetPrev)
        : ReuseSortMove(self.chatVC, tv, self.sourceWrap, self.targetNext, self.targetPrev, self.barSide);
    UINotificationFeedbackGenerator *n = [UINotificationFeedbackGenerator new];
    [n notificationOccurred:err ? UINotificationFeedbackTypeError : UINotificationFeedbackTypeSuccess];
    self.sourceWrap = nil;
    self.sourceTimeNode = nil;
}
@end

// 在一个数组里把 src 那条挪到 next 前面（next 为 nil 就挪到 prev 后面）。按本地 ID 认。
static NSInteger ReuseSortIndexOf(NSArray *arr, unsigned int lid) {
    if (!lid) return NSNotFound;
    for (NSUInteger i = 0; i < arr.count; i++) {
        CMessageWrap *w = [arr[i] isKindOfClass:%c(CMessageWrap)] ? arr[i] : ReuseWrapFromObjectDepth(arr[i], 2, [NSMutableSet set]);
        if (w && ReuseWrapLocalID(w) == lid) return (NSInteger)i;
    }
    return NSNotFound;
}
static NSArray *ReuseSortReordered(NSArray *arr, unsigned int srcID, unsigned int nextID, unsigned int prevID) {
    NSInteger s = ReuseSortIndexOf(arr, srcID);
    if (s == NSNotFound) return nil;
    NSMutableArray *m = [arr mutableCopy];
    id obj = m[(NSUInteger)s];
    [m removeObjectAtIndex:(NSUInteger)s];
    NSInteger at = NSNotFound;
    if (nextID) at = ReuseSortIndexOf(m, nextID);
    else if (prevID) { NSInteger p = ReuseSortIndexOf(m, prevID); if (p != NSNotFound) at = p + 1; }
    if (at == NSNotFound) return nil;
    [m insertObject:obj atIndex:(NSUInteger)at];
    return m;
}
static NSString *ReuseSortMove(UIViewController *chatVC, UITableView *tv, CMessageWrap *src, CMessageWrap *next, CMessageWrap *prevHint, NSInteger barSide) {
    NSMutableString *diag = [NSMutableString stringWithFormat:@"WeChatReuse %@ 排序诊断\n", kReusePluginVersion];
    NSString *err = nil;
    @try { do {
        NSArray *nodes = nil;
        @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
        NSMutableArray *W = [NSMutableArray array];
        for (id node in ([nodes isKindOfClass:[NSArray class]] ? nodes : @[])) {
            CMessageWrap *w = [node isKindOfClass:%c(CMessageWrap)] ? node : ReuseWrapFromObjectDepth(node, 2, [NSMutableSet set]);
            if (w) [W addObject:w];
        }
        [diag appendFormat:@"nodes=%lu wraps=%lu\n", (unsigned long)nodes.count, (unsigned long)W.count];
        unsigned int srcID = ReuseWrapLocalID(src), nextID = ReuseWrapLocalID(next), prevID = ReuseWrapLocalID(prevHint);
        NSInteger si = ReuseSortIndexOf(W, srcID);
        if (si == NSNotFound) { err = @"src not in nodes"; [diag appendString:err]; break; }
        CMessageWrap *srcW = W[(NSUInteger)si];
        [W removeObjectAtIndex:(NSUInteger)si];
        NSInteger i = NSNotFound;
        if (nextID) i = ReuseSortIndexOf(W, nextID);
        else { NSInteger p = ReuseSortIndexOf(W, prevID); if (p != NSNotFound) i = p + 1; }
        if (i == NSNotFound) { err = @"target not in nodes"; [diag appendString:err]; break; }
        if (i == si && barSide == 0) { [diag appendString:@"same place, nothing to do"]; break; }
        CMessageWrap *prev = i > 0 ? W[(NSUInteger)i - 1] : nil;
        CMessageWrap *nx = i < (NSInteger)W.count ? W[(NSUInteger)i] : nil;
        // 算新时间
        NSMutableArray *changedWraps = [NSMutableArray array];
        NSMutableArray *changedTimes = [NSMutableArray array];
        unsigned int tp = prev ? ReuseSortTime(prev) : 0, tn = nx ? ReuseSortTime(nx) : 0, t = 0;
        // 时间条旁边：上方归前一段（紧跟前一条），下方归后一段（紧贴后一条），
        // 这样重新进聊天微信按时间重画时间条时位置不变。
        if (barSide == 1 && prev && (!nx || tn >= tp + 2)) t = tp + 1;
        else if (barSide == 2 && nx && (!prev || tn >= tp + 2) && tn > 1) t = tn - 1;
        else if (prev && nx && tn >= tp + 2) t = tp + (tn - tp) / 2;
        else if (prev) t = tp + 1;
        else if (nx && tn > 0) t = tn - 1;
        else { err = @"no neighbour time"; [diag appendString:err]; break; }
        [changedWraps addObject:srcW]; [changedTimes addObject:@(t)];
        if (prev && nx && !(tn >= tp + 2)) {
            unsigned int cur = t;
            for (NSInteger j = i; j < (NSInteger)W.count && j < i + 200; j++) {
                unsigned int tj = ReuseSortTime(W[(NSUInteger)j]);
                if (tj > cur) break;
                cur = cur + 1;
                [changedWraps addObject:W[(NSUInteger)j]]; [changedTimes addObject:@(cur)];
            }
        }
        [diag appendFormat:@"prev=%u next=%u new=%u changed=%lu bar=%ld\n", tp, tn, t, (unsigned long)changedWraps.count, (long)barSide];
        // 0.0-6：先记下原时间，恢复按钮要用
        ReuseSortRecordOriginals(ReuseSortChatNameOfWrap(srcW), changedWraps);
        // 写内存里的 wrap
        for (NSUInteger k = 0; k < changedWraps.count; k++) {
            @try { [changedWraps[k] setValue:changedTimes[k] forKey:@"m_uiCreateTime"]; } @catch (NSException *e) { [diag appendFormat:@"set time EXC %@\n", e.reason]; }
        }
        // 写数据库
        id mgr = nil;
        @try { id center = [[%c(MMContext) currentContext] serviceCenter]; mgr = [center getService:NSClassFromString(@"CMessageMgr")]; } @catch (__unused NSException *e) {}
        [diag appendFormat:@"mgr=%@\n", mgr ? NSStringFromClass([mgr class]) : @"nil"];
        NSString *used = nil;
        if (mgr) {
            // 0.0-5：8.x 没有 ModifyMsg 之类，改用微信自己修正消息时间的
            // batchUpdateAbnormalCreateTimeMsg:arrMsg:（会话名 + wrap 数组）。
            // 先核对参数是两个对象，不对就不调，免得崩。
            SEL bs = NSSelectorFromString(@"batchUpdateAbnormalCreateTimeMsg:arrMsg:");
            Method bm = class_getInstanceMethod([mgr class], bs);
            const char *enc = bm ? method_getTypeEncoding(bm) : NULL;
            [diag appendFormat:@"batch enc=%s\n", enc ?: "nil"];
            BOOL okSig = NO;
            if (bm && method_getNumberOfArguments(bm) == 4) {
                char a2[64] = {0}, a3[64] = {0};
                method_getArgumentType(bm, 2, a2, sizeof(a2));
                method_getArgumentType(bm, 3, a3, sizeof(a3));
                okSig = a2[0] == '@' && a3[0] == '@';
            }
            NSString *chat = nil;
            @try {
                CMessageWrap *w0 = changedWraps.firstObject;
                chat = ReuseAntiRecallWrapIsMine(w0) ? [w0 valueForKey:@"m_nsToUsr"] : w0.m_nsFromUsr;
            } @catch (__unused NSException *e) {}
            [diag appendFormat:@"chat=%@\n", chat.length ? @"ok" : @"nil"];
            if (okSig && chat.length) {
                @try {
                    ((void (*)(id, SEL, id, id))objc_msgSend)(mgr, bs, chat, [changedWraps copy]);
                    used = @"batchUpdateAbnormalCreateTimeMsg:arrMsg:";
                } @catch (NSException *e) { [diag appendFormat:@"write EXC %@\n", e.reason]; err = @"write exception"; }
            }
            [diag appendFormat:@"write=%@\n", used ?: @"none"];
            if (!used) err = @"no write selector";
            // 候选方法清单（对不上时下一版按这个对准）
            unsigned int mc = 0;
            Method *ms = class_copyMethodList([mgr class], &mc);
            NSMutableArray *cands = [NSMutableArray array];
            for (unsigned int k = 0; k < mc; k++) {
                NSString *n = NSStringFromSelector(method_getName(ms[k]));
                NSString *low = n.lowercaseString;
                if ([low containsString:@"modify"] || [low containsString:@"update"] || [low containsString:@"todb"]) [cands addObject:n];
            }
            if (ms) free(ms);
            [diag appendFormat:@"mgr methods: %@\n", [cands componentsJoinedByString:@" | "]];
        } else err = @"no CMessageMgr";
        // 改屏幕：聊天 VC 里装着这条消息的数组都按新顺序排
        unsigned int nxID = barSide == 1 ? 0 : ReuseWrapLocalID(nx), pvID = ReuseWrapLocalID(prev);   // 时间条上方：接在前一条后面（时间条之前）
        NSMutableArray *moved = [NSMutableArray array];
        for (Class c = [chatVC class]; c && c != [UIViewController class]; c = class_getSuperclass(c)) {
            unsigned int ic = 0;
            Ivar *ivs = class_copyIvarList(c, &ic);
            for (unsigned int k = 0; k < ic; k++) {
                const char *type = ivar_getTypeEncoding(ivs[k]);
                if (!type || type[0] != '@') continue;
                id v = object_getIvar(chatVC, ivs[k]);
                if (![v isKindOfClass:[NSArray class]] || [(NSArray *)v count] == 0 || [(NSArray *)v count] > 5000) continue;
                NSArray *re = ReuseSortReordered(v, srcID, nxID, pvID);
                if (!re) continue;
                NSString *name = [NSString stringWithUTF8String:ivar_getName(ivs[k])];
                if ([v isKindOfClass:[NSMutableArray class]]) [(NSMutableArray *)v setArray:re];
                else object_setIvar(chatVC, ivs[k], [re copy]);
                [moved addObject:name];
            }
            if (ivs) free(ivs);
        }
        [diag appendFormat:@"arrays moved: %@\nmode via: %@\n", [moved componentsJoinedByString:@", "], gReuseSortModeVia];
        [tv reloadData];
        dispatch_async(dispatch_get_main_queue(), ^{ ReuseSortReapplyVisible(chatVC); });   // 0.0-6：刷新后马上补回右移
    } while (0); } @catch (NSException *e) {
        err = @"exception";
        [diag appendFormat:@"EXC %@\n", e.reason];
    }
    [[NSUserDefaults standardUserDefaults] setObject:diag forKey:kReuseSortDiagKey];
    return err;
}

// ---------- 0.0-6：恢复原顺序 + 多选底部工具栏按钮 + 输入栏判断退出 ----------
static NSString * const kReuseSortOrigKey = @"WeChatReuseSortOrig";   // {会话: {本地ID: 原时间}}
static NSString *ReuseSortChatNameOfWrap(CMessageWrap *w) {
    if (!w) return nil;
    NSString *chat = nil;
    @try { chat = ReuseAntiRecallWrapIsMine(w) ? [w valueForKey:@"m_nsToUsr"] : w.m_nsFromUsr; } @catch (__unused NSException *e) {}
    return [chat isKindOfClass:[NSString class]] && chat.length ? chat : nil;
}
// 每条消息第一次被改时间时记下原来的时间（之后再拖不覆盖）。
static void ReuseSortRecordOriginals(NSString *chat, NSArray *wraps) {
    if (!chat.length || !wraps.count) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *all = [[ud dictionaryForKey:kReuseSortOrigKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary *m = [all[chat] mutableCopy] ?: [NSMutableDictionary dictionary];
    for (CMessageWrap *w in wraps) {
        NSString *k = [NSString stringWithFormat:@"%u", ReuseWrapLocalID(w)];
        if (ReuseWrapLocalID(w) && !m[k]) m[k] = @(ReuseSortTime(w));
    }
    all[chat] = m;
    [ud setObject:all forKey:kReuseSortOrigKey];
}
static NSArray *ReuseSortNodeWraps(UIViewController *chatVC) {
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    NSMutableArray *W = [NSMutableArray array];
    for (id node in ([nodes isKindOfClass:[NSArray class]] ? nodes : @[])) {
        CMessageWrap *w = [node isKindOfClass:%c(CMessageWrap)] ? node : ReuseWrapFromObjectDepth(node, 2, [NSMutableSet set]);
        if (w) [W addObject:w];
    }
    return W;
}
static NSString *ReuseSortChatNameForVC(UIViewController *chatVC) {
    for (CMessageWrap *w in ReuseSortNodeWraps(chatVC)) { NSString *c = ReuseSortChatNameOfWrap(w); if (c) return c; }
    return nil;
}
static BOOL ReuseSortChatHasOriginals(UIViewController *chatVC) {
    NSString *chat = ReuseSortChatNameForVC(chatVC);
    if (!chat) return NO;
    return [[[NSUserDefaults standardUserDefaults] dictionaryForKey:kReuseSortOrigKey][chat] count] > 0;
}
// 写库（和拖动用同一个微信方法，先核对参数是两个对象）。
static NSString *ReuseSortWriteTimes(NSString *chat, NSArray *wraps) {
    id mgr = nil;
    @try { id center = [[%c(MMContext) currentContext] serviceCenter]; mgr = [center getService:NSClassFromString(@"CMessageMgr")]; } @catch (__unused NSException *e) {}
    if (!mgr) return @"no CMessageMgr";
    SEL bs = NSSelectorFromString(@"batchUpdateAbnormalCreateTimeMsg:arrMsg:");
    Method bm = class_getInstanceMethod([mgr class], bs);
    if (!bm || method_getNumberOfArguments(bm) != 4) return @"no batch method";
    char a2[64] = {0}, a3[64] = {0};
    method_getArgumentType(bm, 2, a2, sizeof(a2));
    method_getArgumentType(bm, 3, a3, sizeof(a3));
    if (a2[0] != '@' || a3[0] != '@') return @"bad signature";
    if (!chat.length) return @"no chat";
    @try { ((void (*)(id, SEL, id, id))objc_msgSend)(mgr, bs, chat, [wraps copy]); }
    @catch (NSException *e) { return [NSString stringWithFormat:@"write EXC %@", e.reason]; }
    return nil;
}

// 时间条节点：cell 里找 ChatTimeCellView，拿它的 ChatTimeViewModel。
static UIView *ReuseSortFindTimeCellView(UIView *v, int depth) {
    static Class cls = nil;
    if (!cls) cls = NSClassFromString(@"ChatTimeCellView");
    if (!v || depth < 0 || !cls) return nil;
    if ([v isKindOfClass:cls]) return v;
    for (UIView *sv in v.subviews) { UIView *f = ReuseSortFindTimeCellView(sv, depth - 1); if (f) return f; }
    return nil;
}
static id ReuseSortTimeNodeForCell(UITableViewCell *cell) {
    UIView *cv = ReuseSortFindTimeCellView(cell, 4);
    if (!cv) return nil;
    id vm = nil;
    @try { vm = [(ChatTimeCellView *)cv viewModel]; } @catch (__unused NSException *e) {}
    Class tc = NSClassFromString(@"ChatTimeViewModel");
    return (vm && tc && [vm isKindOfClass:tc]) ? vm : nil;
}
// 拖时间条：把时间节点在聊天 VC 的数组里挪到 next 消息前面（或 prev 后面）。
// 时间条本身不是消息、没法写库；能对齐时把 next 消息的时间改成时间条显示的
// 时间并写库，这样退出重进时微信按时间间隔重新生成的时间条还在这里；
// 对不齐（显示时间不比 prev 晚）就只挪屏幕上的位置，重进聊天会恢复。
static NSString *ReuseSortMoveTime(UIViewController *chatVC, UITableView *tv, id timeNode, CMessageWrap *next, CMessageWrap *prevHint) {
    NSMutableString *diag = [NSMutableString stringWithFormat:@"WeChatReuse %@ 排序诊断（时间条）\n", kReusePluginVersion];
    NSString *err = nil;
    @try { do {
        unsigned int nextID = ReuseWrapLocalID(next), prevID = ReuseWrapLocalID(prevHint);
        // 记时间条原位置：它下面第一条消息的本地ID（只记第一次，恢复时放回它前面）。
        @try {
            double showing0 = [[timeNode valueForKey:@"showingTime"] doubleValue];
            NSArray *nodes0 = [chatVC valueForKey:@"m_arrMessageNodeData"];
            unsigned int anchorID = 0;
            BOOL pastBar = NO;
            for (id node in ([nodes0 isKindOfClass:[NSArray class]] ? nodes0 : @[])) {
                if (node == timeNode) { pastBar = YES; continue; }
                if (!pastBar) continue;
                CMessageWrap *w = [node isKindOfClass:%c(CMessageWrap)] ? node : ReuseWrapFromObjectDepth(node, 2, [NSMutableSet set]);
                if (w) { anchorID = ReuseWrapLocalID(w); break; }
            }
            NSString *chat0 = ReuseSortChatNameOfWrap(next ?: prevHint);
            if (showing0 > 0 && anchorID && chat0.length) {
                NSUserDefaults *ud0 = [NSUserDefaults standardUserDefaults];
                NSMutableDictionary *all0 = [[ud0 dictionaryForKey:kReuseSortOrigKey] mutableCopy] ?: [NSMutableDictionary dictionary];
                NSMutableDictionary *m0 = [all0[chat0] mutableCopy] ?: [NSMutableDictionary dictionary];
                NSString *bk = [NSString stringWithFormat:@"bar:%u", (unsigned int)showing0];
                if (!m0[bk]) { m0[bk] = @(anchorID); all0[chat0] = m0; [ud0 setObject:all0 forKey:kReuseSortOrigKey]; }
            }
        } @catch (__unused NSException *e) {}
        NSMutableArray *moved = [NSMutableArray array];
        for (Class c = [chatVC class]; c && c != [UIViewController class]; c = class_getSuperclass(c)) {
            unsigned int ic = 0;
            Ivar *ivs = class_copyIvarList(c, &ic);
            for (unsigned int k = 0; k < ic; k++) {
                const char *type = ivar_getTypeEncoding(ivs[k]);
                if (!type || type[0] != '@') continue;
                id v = object_getIvar(chatVC, ivs[k]);
                if (![v isKindOfClass:[NSArray class]] || [(NSArray *)v count] == 0 || [(NSArray *)v count] > 5000) continue;
                NSUInteger at = [(NSArray *)v indexOfObjectIdenticalTo:timeNode];
                if (at == NSNotFound) continue;
                NSMutableArray *m = [(NSArray *)v mutableCopy];
                [m removeObjectAtIndex:at];
                NSInteger ins = NSNotFound;
                if (nextID) ins = ReuseSortIndexOf(m, nextID);
                else if (prevID) { NSInteger p = ReuseSortIndexOf(m, prevID); if (p != NSNotFound) ins = p + 1; }
                if (ins == NSNotFound) continue;
                [m insertObject:timeNode atIndex:(NSUInteger)ins];
                if ([v isKindOfClass:[NSMutableArray class]]) [(NSMutableArray *)v setArray:m];
                else object_setIvar(chatVC, ivs[k], [m copy]);
                [moved addObject:[NSString stringWithUTF8String:ivar_getName(ivs[k])]];
            }
            if (ivs) free(ivs);
        }
        [diag appendFormat:@"arrays moved: %@\n", [moved componentsJoinedByString:@", "]];
        if (!moved.count) { err = @"time node not in arrays"; break; }
        double showing = 0;
        @try { showing = [[timeNode valueForKey:@"showingTime"] doubleValue]; } @catch (__unused NSException *e) {}
        unsigned int tp = prevHint ? ReuseSortTime(prevHint) : 0;
        [diag appendFormat:@"showing=%.0f prev=%u next=%u\n", showing, tp, next ? ReuseSortTime(next) : 0];
        if (next && showing > 0 && showing > tp) {
            NSArray *W = ReuseSortNodeWraps(chatVC);
            NSInteger ni = ReuseSortIndexOf(W, nextID);
            NSMutableArray *changedWraps = [NSMutableArray array];
            NSMutableArray *changedTimes = [NSMutableArray array];
            if (ni != NSNotFound) {
                unsigned int cur = (unsigned int)showing;
                [changedWraps addObject:W[(NSUInteger)ni]]; [changedTimes addObject:@(cur)];
                for (NSInteger j = ni + 1; j < (NSInteger)W.count && j < ni + 200; j++) {
                    if (ReuseSortTime(W[(NSUInteger)j]) > cur) break;
                    cur = cur + 1;
                    [changedWraps addObject:W[(NSUInteger)j]]; [changedTimes addObject:@(cur)];
                }
            }
            if (changedWraps.count) {
                ReuseSortRecordOriginals(ReuseSortChatNameOfWrap(changedWraps[0]), changedWraps);
                for (NSUInteger k = 0; k < changedWraps.count; k++) {
                    @try { [changedWraps[k] setValue:changedTimes[k] forKey:@"m_uiCreateTime"]; } @catch (__unused NSException *e) {}
                }
                NSString *werr = ReuseSortWriteTimes(ReuseSortChatNameOfWrap(changedWraps[0]), changedWraps);
                [diag appendFormat:@"time write: %@ changed=%lu\n", werr ?: @"ok", (unsigned long)changedWraps.count];
            }
        } else {
            [diag appendString:@"time write skipped, in-memory only\n"];
        }
        [tv reloadData];
        dispatch_async(dispatch_get_main_queue(), ^{ ReuseSortReapplyVisible(chatVC); });
    } while (0); } @catch (NSException *e) {
        err = @"exception";
        [diag appendFormat:@"EXC %@\n", e.reason];
    }
    [[NSUserDefaults standardUserDefaults] setObject:diag forKey:kReuseSortDiagKey];
    return err;
}
// 数组里带消息的那些位置按（时间, 本地ID）重排，不带消息的节点（时间条等）留在原位。
static NSArray *ReuseSortResortedSlots(NSArray *arr) {
    NSMutableArray *slots = [NSMutableArray array], *objs = [NSMutableArray array];
    for (NSUInteger i = 0; i < arr.count; i++) {
        CMessageWrap *w = [arr[i] isKindOfClass:%c(CMessageWrap)] ? arr[i] : ReuseWrapFromObjectDepth(arr[i], 2, [NSMutableSet set]);
        if (!w) continue;
        [slots addObject:@(i)];
        [objs addObject:@[arr[i], @(ReuseSortTime(w)), @(ReuseWrapLocalID(w))]];
    }
    if (objs.count < 2) return nil;
    NSArray *sorted = [objs sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSComparisonResult r = [a[1] compare:b[1]];
        return r != NSOrderedSame ? r : [a[2] compare:b[2]];
    }];
    NSMutableArray *m = [arr mutableCopy];
    for (NSUInteger k = 0; k < slots.count; k++) m[[slots[k] unsignedIntegerValue]] = sorted[k][0];
    return m;
}
// 恢复用：消息按（时间, 本地ID）重排，时间条按它自己显示的时间（showingTime）
// 放回第一条时间 ≥ showingTime 的消息前面——这是微信重新进聊天时生成时间条的
// 位置。之前按「下面第一条消息」记锚点，消息一跨段锚点就错，时间条总回错地方。
static NSArray *ReuseSortRebuildWithBars(NSArray *arr, NSSet *restoredIDs) {
    NSMutableArray *msgs = [NSMutableArray array];      // @[obj, time, lid]
    NSMutableArray *bars = [NSMutableArray array];      // @[obj, anchorTime, 原顺序]
    NSMutableArray *pending = [NSMutableArray array];   // 没有 showingTime 的非消息节点，锚 = 后面第一条消息的时间
    Class tc = NSClassFromString(@"ChatTimeViewModel");
    NSUInteger seq = 0;
    for (id o in arr) {
        CMessageWrap *w = [o isKindOfClass:%c(CMessageWrap)] ? o : ReuseWrapFromObjectDepth(o, 2, [NSMutableSet set]);
        if (!w) {
            unsigned int showing = 0;
            if (tc && [o isKindOfClass:tc]) {
                @try { showing = (unsigned int)[[o valueForKey:@"showingTime"] doubleValue]; } @catch (__unused NSException *e) {}
            }
            if (showing) [bars addObject:@[o, @(showing), @(seq++)]];
            else [pending addObject:@[o, @(seq++)]];
            continue;
        }
        unsigned int lid = ReuseWrapLocalID(w), t = ReuseSortTime(w);
        [msgs addObject:@[o, @(t), @(lid)]];
        for (NSArray *p in pending) [bars addObject:@[p[0], @(t), p[1]]];
        [pending removeAllObjects];
    }
    if (msgs.count < 2) return nil;
    NSArray *sorted = [msgs sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSComparisonResult r = [a[1] compare:b[1]];
        return r != NSOrderedSame ? r : [a[2] compare:b[2]];
    }];
    NSArray *sortedBars = [bars sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSComparisonResult r = [a[1] compare:b[1]];
        return r != NSOrderedSame ? r : [a[2] compare:b[2]];
    }];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:arr.count];
    NSUInteger bi = 0;
    for (NSArray *m in sorted) {
        while (bi < sortedBars.count && [sortedBars[bi][1] unsignedIntValue] <= [m[1] unsignedIntValue]) { [out addObject:sortedBars[bi][0]]; bi++; }
        [out addObject:m[0]];
    }
    for (; bi < sortedBars.count; bi++) [out addObject:sortedBars[bi][0]];
    for (NSArray *p in pending) [out addObject:p[0]];   // 最后一条消息之后的非消息节点留在最后
    return out.count == arr.count ? out : nil;
}
static void ReuseSortReapplyVisible(UIViewController *chatVC);
static NSString *ReuseSortRestoreChat(UIViewController *chatVC, UITableView *tv) {
    NSString *chat = ReuseSortChatNameForVC(chatVC);
    if (!chat) return @"no chat";
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *all = [[ud dictionaryForKey:kReuseSortOrigKey] mutableCopy];
    NSMutableDictionary *m = [all[chat] mutableCopy];
    if (!m.count) return @"nothing to restore";
    NSMutableArray *changed = [NSMutableArray array];
    NSMutableSet *restoredIDs = [NSMutableSet set];
    for (CMessageWrap *w in ReuseSortNodeWraps(chatVC)) {
        NSString *k = [NSString stringWithFormat:@"%u", ReuseWrapLocalID(w)];
        NSNumber *orig = m[k];
        if (!orig) continue;
        @try { [w setValue:orig forKey:@"m_uiCreateTime"]; [changed addObject:w]; [restoredIDs addObject:@(ReuseWrapLocalID(w))]; [m removeObjectForKey:k]; } @catch (__unused NSException *e) {}
    }
    NSMutableArray *barKeys = [NSMutableArray array];
    for (NSString *k in m.allKeys) if ([k hasPrefix:@"bar:"]) [barKeys addObject:k];
    if (!changed.count && !barKeys.count) return @"none loaded";
    if (changed.count) {
        NSString *err = ReuseSortWriteTimes(chat, changed);
        if (err) return err;
    }
    // 屏幕上也按时间排回去
    for (Class c = [chatVC class]; c && c != [UIViewController class]; c = class_getSuperclass(c)) {
        unsigned int ic = 0;
        Ivar *ivs = class_copyIvarList(c, &ic);
        for (unsigned int k = 0; k < ic; k++) {
            const char *type = ivar_getTypeEncoding(ivs[k]);
            if (!type || type[0] != '@') continue;
            id v = object_getIvar(chatVC, ivs[k]);
            if (![v isKindOfClass:[NSArray class]] || [(NSArray *)v count] < 2 || [(NSArray *)v count] > 5000) continue;
            if (changed.count && ReuseSortIndexOf(v, ReuseWrapLocalID(changed[0])) == NSNotFound) continue;
            NSString *ivName = [NSString stringWithUTF8String:ivar_getName(ivs[k])];
            NSArray *re = [ivName isEqualToString:@"m_arrMessageNodeData"] ? ReuseSortRebuildWithBars(v, restoredIDs) : nil;
            if (!re) re = ReuseSortResortedSlots(v);
            if (!re) continue;
            if ([v isKindOfClass:[NSMutableArray class]]) [(NSMutableArray *)v setArray:re];
            else object_setIvar(chatVC, ivs[k], [re copy]);
        }
        if (ivs) free(ivs);
    }
    // 时间条位置已按 showingTime 在上面排好，这里只清掉拖动记录
    // （旧锚点记法会记错，不再用它放位置；时间条节点没加载就留着记录）。
    if (barKeys.count) {
        @try {
            NSArray *nodes = [chatVC valueForKey:@"m_arrMessageNodeData"];
            Class tc = NSClassFromString(@"ChatTimeViewModel");
            if ([nodes isKindOfClass:[NSArray class]] && tc) {
                for (NSString *bk in barKeys) {
                    unsigned int showing = (unsigned int)[[bk substringFromIndex:4] longLongValue];
                    for (id node in nodes) {
                        if ([node isKindOfClass:tc] &&
                            (unsigned int)[[node valueForKey:@"showingTime"] doubleValue] == showing) {
                            [m removeObjectForKey:bk];
                            break;
                        }
                    }
                }
            }
        } @catch (__unused NSException *e) {}
    }
    if (m.count) all[chat] = m; else [all removeObjectForKey:chat];
    [ud setObject:all forKey:kReuseSortOrigKey];
    [tv reloadData];
    dispatch_async(dispatch_get_main_queue(), ^{ ReuseSortReapplyVisible(chatVC); });
    return m.count ? [NSString stringWithFormat:@"partial %lu left", (unsigned long)m.count] : nil;
}

static UIView *ReuseSortFindKind(UIView *v, Class cls, int depth) {
    if (!v || depth < 0 || [v isKindOfClass:[UITableView class]]) return nil;
    if ([v isKindOfClass:cls]) return v;
    for (UIView *sv in v.subviews) { UIView *f = ReuseSortFindKind(sv, cls, depth - 1); if (f) return f; }
    return nil;
}
// 输入栏看得见 = 不在多选。
static BOOL ReuseSortInputBarVisible(UIViewController *vc) {
    static Class cls = nil;
    if (!cls) cls = NSClassFromString(@"MMInputToolView");
    if (!cls || !vc.isViewLoaded) return NO;
    UIView *found = ReuseSortFindKind(vc.view, cls, 8);
    if (!found || !found.window) return NO;
    for (UIView *x = found; x && x != vc.view; x = x.superview) if (x.hidden || x.alpha < 0.01) return NO;
    CGRect f = [found convertRect:found.bounds toView:nil];
    return f.size.height > 10 && CGRectGetMinY(f) < found.window.bounds.size.height - 10;
}
// 多选底部工具栏：聊天页底部一排（≥4 个）差不多大、同一高度的小视图，不在输入栏里。
static const NSInteger kReuseSortRestoreBtnTag = 987650;
static char kReuseSortItemOrigCenterKey;
static UIView *ReuseSortFindToolbarContainer(UIView *v, UIView *root, int depth) {
    static Class inputCls = nil;
    if (!inputCls) inputCls = NSClassFromString(@"MMInputToolView");
    if (!v || depth < 0 || v.hidden || v.alpha < 0.01 || [v isKindOfClass:[UITableView class]] || (inputCls && [v isKindOfClass:inputCls])) return nil;
    NSInteger n = 0;
    CGFloat y0 = -1;
    for (UIView *s in v.subviews) {
        if (s.hidden || s.alpha < 0.01 || s.tag == kReuseSortRestoreBtnTag) continue;
        CGSize z = s.frame.size;
        if (z.width < 24 || z.width > 100 || z.height < 24 || z.height > 100) continue;
        if (y0 < 0) y0 = CGRectGetMinY(s.frame);
        if (fabs(CGRectGetMinY(s.frame) - y0) <= 6) n++;
    }
    if (n >= 4) {
        CGRect f = [v convertRect:v.bounds toView:root];
        if (CGRectGetMaxY(f) >= root.bounds.size.height - 140 && f.size.width >= root.bounds.size.width * 0.8) return v;
    }
    for (UIView *s in v.subviews.reverseObjectEnumerator) {
        UIView *x = ReuseSortFindToolbarContainer(s, root, depth - 1);
        if (x) return x;
    }
    return nil;
}
static NSArray *ReuseSortToolbarItems(UIView *bar) {
    NSMutableArray *items = [NSMutableArray array];
    CGFloat y0 = -1;
    for (UIView *s in bar.subviews) {
        if (s.hidden || s.alpha < 0.01 || s.tag == kReuseSortRestoreBtnTag) continue;
        CGSize z = s.frame.size;
        if (z.width < 24 || z.width > 100 || z.height < 24 || z.height > 100) continue;
        if (y0 < 0) y0 = CGRectGetMinY(s.frame);
        if (fabs(CGRectGetMinY(s.frame) - y0) <= 6) [items addObject:s];
    }
    return [items sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        return CGRectGetMinX(a.frame) < CGRectGetMinX(b.frame) ? NSOrderedAscending : NSOrderedDescending;
    }];
}
static void ReuseSortRemoveRestoreButton(void) {
    UIView *bar = gReuseSortBar;
    if (!bar) return;
    [[bar viewWithTag:kReuseSortRestoreBtnTag] removeFromSuperview];
    for (UIView *s in bar.subviews) {
        NSValue *c = objc_getAssociatedObject(s, &kReuseSortItemOrigCenterKey);
        if (c) { s.center = [c CGPointValue]; objc_setAssociatedObject(s, &kReuseSortItemOrigCenterKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
    gReuseSortBar = nil;
}
static void ReuseSortEnsureRestoreButton(UIViewController *vc) {
    UIView *bar = gReuseSortBar;
    if (!bar || !bar.window || bar.hidden) {
        ReuseSortRemoveRestoreButton();
        bar = ReuseSortFindToolbarContainer(vc.view, vc.view, 8);
        if (!bar) return;
        gReuseSortBar = bar;
    }
    NSArray *items = ReuseSortToolbarItems(bar);
    if (items.count < 3) return;
    UIView *ref = items.lastObject;
    UIButton *btn = (UIButton *)[bar viewWithTag:kReuseSortRestoreBtnTag];
    if (!btn) {
        btn = [UIButton buttonWithType:UIButtonTypeSystem];
        btn.tag = kReuseSortRestoreBtnTag;
        // 0.0-7：不要外圈，图标大小和颜色照旁边的按钮来。
        UIImage *refImg = nil;
        for (UIView *it in items) {
            UIImageView *iv = [it isKindOfClass:[UIButton class]] ? [(UIButton *)it imageView] : ([it isKindOfClass:[UIImageView class]] ? (UIImageView *)it : nil);
            if (!iv) for (UIView *sv in it.subviews) if ([sv isKindOfClass:[UIImageView class]]) { iv = (UIImageView *)sv; break; }
            if (iv.image) { refImg = iv.image; break; }
        }
        CGSize box = refImg ? refImg.size : CGSizeMake(24, 24);
        if (box.width < 12 || box.width > 40 || box.height < 12 || box.height > 40) box = CGSizeMake(24, 24);
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:box.height * 0.82 weight:UIImageSymbolWeightRegular];
        UIImage *sym = [UIImage systemImageNamed:@"arrow.uturn.backward" withConfiguration:cfg];
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:box];
        UIImage *img = [[r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
            CGSize z = sym.size;
            CGFloat k = MIN(box.width / MAX(z.width, 1), box.height / MAX(z.height, 1));
            k = MIN(k, 1.0);
            CGSize d = CGSizeMake(z.width * k, z.height * k);
            [sym drawInRect:CGRectMake((box.width - d.width) / 2, (box.height - d.height) / 2, d.width, d.height)];
        }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        [btn setImage:img forState:UIControlStateNormal];
        [btn addTarget:[ReuseSortDragController shared] action:@selector(onRestoreTap:) forControlEvents:UIControlEventTouchUpInside];
        [bar addSubview:btn];
    }
    // 图标颜色照旁边按钮的图标/文字色，找不到就按深色/浅色给（每次维护都刷，切模式也跟上）。
    @try {
        UIColor *tint = nil;
        for (UIView *it in items) {
            UIImageView *iv = [it isKindOfClass:[UIButton class]] ? [(UIButton *)it imageView] : ([it isKindOfClass:[UIImageView class]] ? (UIImageView *)it : nil);
            if (!iv) for (UIView *sv in it.subviews) if ([sv isKindOfClass:[UIImageView class]]) { iv = (UIImageView *)sv; break; }
            if (iv.image && iv.image.renderingMode == UIImageRenderingModeAlwaysTemplate && iv.tintColor) { tint = iv.tintColor; break; }
            UILabel *lab = [it isKindOfClass:[UILabel class]] ? (UILabel *)it : nil;
            if (!lab) for (UIView *sv in it.subviews) if ([sv isKindOfClass:[UILabel class]]) { lab = (UILabel *)sv; break; }
            if (lab.textColor) { tint = lab.textColor; break; }
        }
        if (!tint) {
            BOOL dark = (bar.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
            tint = [UIColor colorWithWhite:dark ? 0.85 : 0.2 alpha:1.0];
        }
        btn.tintColor = tint;
    } @catch (__unused NSException *e) {}
    // 原来的按钮加上恢复键一起平均分布（记住原位置，退出多选时放回去）。
    NSUInteger n = items.count + 1;
    CGFloat slot = bar.bounds.size.width / n;
    for (NSUInteger i = 0; i < items.count; i++) {
        UIView *s = items[i];
        if (!objc_getAssociatedObject(s, &kReuseSortItemOrigCenterKey)) objc_setAssociatedObject(s, &kReuseSortItemOrigCenterKey, [NSValue valueWithCGPoint:s.center], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGPoint want = CGPointMake(slot * (i + 0.5), s.center.y);
        if (fabs(s.center.x - want.x) > 0.5) s.center = want;
    }
    btn.frame = CGRectMake(0, 0, ref.bounds.size.width, ref.bounds.size.height);
    btn.center = CGPointMake(slot * (n - 0.5), ref.center.y);
    BOOL has = ReuseSortChatHasOriginals(vc);
    btn.enabled = has;
    btn.alpha = has ? 1.0 : 0.35;
    [bar bringSubviewToFront:btn];
}

// 0.0-5：位移改成「在微信自己的位置上叠加」，记住自己写进去的 transform，
// 微信改过就以它的为底重新叠加，不再覆盖（0.0-4 覆盖了微信多选时的右移，越拖越往左）。
static char kReuseSortGestureKey;
static char kReuseSortWrittenKey;
static char kReuseSortBaseKey;
static char kReuseSortCheckboxKey;
static void ReuseSortUnshiftView(UIView *v) {
    if (!v) return;
    NSValue *written = objc_getAssociatedObject(v, &kReuseSortWrittenKey);
    NSValue *baseV = objc_getAssociatedObject(v, &kReuseSortBaseKey);
    if (!written) return;
    if (baseV && CGAffineTransformEqualToTransform(v.transform, [written CGAffineTransformValue])) v.transform = [baseV CGAffineTransformValue];
    objc_setAssociatedObject(v, &kReuseSortWrittenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(v, &kReuseSortBaseKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// 多选圆圈：cell 里最左边那个 16~34pt 见方的小视图。
static UIView *ReuseSortFindCheckbox(UIView *root, UITableViewCell *cell, int depth) {
    if (!root || depth < 0) return nil;
    for (UIView *sv in root.subviews) {
        if (sv.tag == kReuseSortHandleTag || sv.hidden) continue;
        CGRect f = [root convertRect:sv.frame toView:cell];
        if (CGRectGetMinX(f) < 30 && f.size.width >= 16 && f.size.width <= 34 && f.size.height >= 16 && f.size.height <= 34) return sv;
        UIView *x = ReuseSortFindCheckbox(sv, cell, depth - 1);
        if (x) return x;
    }
    return nil;
}
static void ReuseSortRestoreCell(UITableViewCell *cell) {
    UIView *h = [cell viewWithTag:kReuseSortHandleTag];
    h.hidden = YES;
    ReuseSortUnshiftView(cell.contentView);
    UIView *cb = objc_getAssociatedObject(cell, &kReuseSortCheckboxKey);
    ReuseSortUnshiftView(cb);
    objc_setAssociatedObject(cell, &kReuseSortCheckboxKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// 退出多选时有的 cell 不重新排版，每 0.3 秒看一眼，退出了就把可见 cell 全部复原。
static NSTimer *gReuseSortWatch = nil;
static __weak UIViewController *gReuseSortWatchVC = nil;
static void ReuseSortStartWatch(UIViewController *vc) {
    gReuseSortWatchVC = vc;
    // 刚进多选就先排一次，再在工具栏滑入动画期间密一点重试，
    // 不然恢复键要等 0.3 秒的定时器才出现、按钮布局有延迟。
    ReuseSortEnsureRestoreButton(vc);
    for (NSNumber *d in @[@0.05, @0.1, @0.2, @0.35]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([d doubleValue] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *cvc = gReuseSortWatchVC;
            if (cvc && cvc.view.window && ReuseSortMultiSelectActiveTitleFirst(cvc)) ReuseSortEnsureRestoreButton(cvc);
        });
    }
    if (gReuseSortWatch) return;
    gReuseSortWatch = [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *t) {
        UIViewController *cvc = gReuseSortWatchVC;
        BOOL still = cvc && cvc.view.window && ReuseMsgSortEnabled() && ReuseSortMultiSelectActiveTitleFirst(cvc);
        if (still) {
            ReuseSortEnsureRestoreButton(cvc);   // 0.0-7：只维护工具栏恢复键
            return;
        }
        ReuseSortRemoveRestoreButton();
        [t invalidate];
        gReuseSortWatch = nil;
    }];
}

// 清掉旧版排序留下的纯右移 transform。微信长按菜单按消息原位置锚定，
// 气泡被右移留住时菜单就会离消息很远。只清纯水平右移，不碰左滑回复
// （左移）和缩放/旋转。
static NSInteger ReuseSortCleanStaleShift(UIView *v) {
    if (!v) return 0;
    CGAffineTransform t = v.transform;
    if (t.a == 1 && t.b == 0 && t.c == 0 && t.d == 1 && t.tx > 0.5 && fabs(t.ty) < 0.5) {
        v.transform = CGAffineTransformIdentity;
        return 1;
    }
    return 0;
}
// 每次消息 cell 排版时：多选中装长按拖动；不在多选就复原并摘掉手势，
// 不干扰微信自己的长按菜单。
static void ReuseSortApplyToCellView(UIView *cellView) {
    UITableViewCell *cell = nil;
    for (UIView *v = cellView.superview; v; v = v.superview) if ([v isKindOfClass:[UITableViewCell class]]) { cell = (UITableViewCell *)v; break; }
    if (!cell) return;
    [[cell viewWithTag:kReuseSortHandleTag] removeFromSuperview];
    ReuseSortRestoreCell(cell);   // 清掉旧版本留下的右移记录（没有就什么都不做）
    UIViewController *vc = ReuseSortChatVCForView(cell);
    BOOL multi = ReuseMsgSortEnabled() && vc && ReuseSortMultiSelectActiveTitleFirst(vc);
    if (!multi) {
        ReuseSortCleanStaleShift(cell);
        ReuseSortCleanStaleShift(cell.contentView);
        ReuseSortCleanStaleShift(cellView);
        UIGestureRecognizer *lp = objc_getAssociatedObject(cell, &kReuseSortGestureKey);
        if (lp) {
            [cell removeGestureRecognizer:lp];
            objc_setAssociatedObject(cell, &kReuseSortGestureKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!objc_getAssociatedObject(cell, &kReuseSortGestureKey)) {
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[ReuseSortDragController shared] action:@selector(onLongPress:)];
        lp.minimumPressDuration = 0.3;
        lp.delegate = [ReuseSortDragController shared];
        [cell addGestureRecognizer:lp];
        objc_setAssociatedObject(cell, &kReuseSortGestureKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    ReuseSortStartWatch(vc);   // 只为工具栏恢复键
}

static void ReuseSortReapplyVisible(UIViewController *chatVC) {
    UITableView *tv = chatVC ? ReuseFindTableView(chatVC.view) : nil;
    for (UITableViewCell *c in tv.visibleCells) {
        UIView *cv = ReuseSortMessageCellView(c, 6);
        if (cv) ReuseSortApplyToCellView(cv);
    }
}

%hook CommonMessageCellView
- (void)layoutSubviews {
    %orig;
    @try { ReuseSortApplyToCellView(self); } @catch (__unused NSException *e) {}   // 拖动排序
    ReuseAntiRecallLayoutLabel(self);
    ReuseBubbleApply(self);   // 0.0-1 圆角气泡
    @try { ReuseApplyCellExtras(self); } @catch (__unused NSException *e) {}
}
%end

// 时间条也能拖：排版时给它所在的 cell 装同一个长按（多选里才装）。
%hook ChatTimeCellView
- (void)layoutSubviews {
    %orig;
    @try { ReuseSortApplyToCellView(self); } @catch (__unused NSException *e) {}
}
%end

// 菜单弹出前再清一遍残留右移，并把锚点记进排序诊断，
// 万一菜单还是远，复制诊断就能看到锚点对不对。
%hook MMMenuController
- (void)setTargetRect:(CGRect)rect inView:(id)view {
    @try {
        NSInteger cleaned = 0;
        UIView *v = [view isKindOfClass:[UIView class]] ? (UIView *)view : nil;
        int depth = 0;
        for (UIView *x = v; x && depth < 8; x = x.superview, depth++) {
            if ([x isKindOfClass:[UITableView class]]) break;
            cleaned += ReuseSortCleanStaleShift(x);
            if ([x isKindOfClass:[UITableViewCell class]]) {
                cleaned += ReuseSortCleanStaleShift(((UITableViewCell *)x).contentView);
                break;
            }
        }
        if (v && v.window) {
            gReuseMenuTargetWin = [v convertRect:rect toView:nil];
            gReuseMenuTargetAt = [NSDate timeIntervalSinceReferenceDate];
        }
        gReuseMenuShiftApplied = 0;
        NSString *old = [[NSUserDefaults standardUserDefaults] stringForKey:kReuseSortDiagKey] ?: @"";
        NSString *line = [NSString stringWithFormat:@"menu target=%@ in=%@ cleaned=%ld\n", NSStringFromCGRect(rect), NSStringFromClass([view class]), (long)cleaned];
        NSString *all = [old stringByAppendingString:line];
        if (all.length > 4000) all = [all substringFromIndex:all.length - 4000];
        [[NSUserDefaults standardUserDefaults] setObject:all forKey:kReuseSortDiagKey];
    } @catch (__unused NSException *e) {}
    %orig;
}
%end

// 截图后右下角的「转发截图」入口（MMScreenShotForwardView 装着 entries，
// 每项 MMScreenShotEntry 有 title）。开关打开时把标题带「转发」的项拿掉，
// 拿完没有了就整块藏起来，其他入口（AI 等）不受影响。
%hook MMScreenShotForwardView
- (void)configureWithEntries:(id)entries {
    if (ReuseHideScreenshotForwardEnabled() && [entries isKindOfClass:[NSArray class]]) {
        NSMutableArray *kept = [NSMutableArray array];
        for (id e in (NSArray *)entries) {
            NSString *title = nil;
            @try { title = [e valueForKey:@"title"]; } @catch (__unused NSException *ex) {}
            if ([title isKindOfClass:[NSString class]] && [title containsString:@"转发"]) continue;
            [kept addObject:e];
        }
        %orig(kept);
        if (!kept.count) ((UIView *)self).hidden = YES;
        return;
    }
    %orig;
}
- (void)layoutSubviews {
    %orig;
    if (ReuseHideScreenshotForwardEnabled()) {
        NSArray *entries = nil;
        @try { entries = [self valueForKey:@"entries"]; } @catch (__unused NSException *e) {}
        BOOL anyVisible = NO;
        for (id e in ([entries isKindOfClass:[NSArray class]] ? entries : @[])) {
            NSString *title = nil;
            @try { title = [e valueForKey:@"title"]; } @catch (__unused NSException *ex) {}
            if (!([title isKindOfClass:[NSString class]] && [title containsString:@"转发"])) { anyVisible = YES; break; }
        }
        if (!anyVisible) ((UIView *)self).hidden = YES;
    }
}
%end


// ---------- 0.0-5 新增功能 ----------
// 圆角头像 + 消息滑动手势（左/右滑动作在设置里选）+ 快速定位引用回原位
// + 聊天页搜索按钮 + 隐藏备注下原群名 + 退出群聊提示。
static char kReuseSwipeInstalledKey;
static char kReuseReturnBtnKey;
static CGPoint gReuseQuoteReturnOffset;
static __weak UITableView *gReuseQuoteTable = nil;
static __weak UIViewController *gReuseQuoteChatVC = nil;
static long long gReuseQuoteAnchorSvrId = 0;
static CGFloat gReuseQuoteAnchorY = 0;
static __weak UIViewController *gReuseSearchVC = nil;
static BOOL gReuseSearchIntercept = NO;
static __weak UIViewController *gReuseSearchInfoVC = nil;
static __weak UIViewController *gReuseSearchChatVC = nil;
static BOOL gReuseSearchShown = NO;
// r9：系统 snapshotView 是「镜像」，原页面离开屏幕后就变空白。需要长时间显示的截图一律画成静态图片。
static UIImageView *ReuseStaticSnapshot(UIView *v, UIView *extra) {
    if (!v || v.bounds.size.width < 1 || v.bounds.size.height < 1) return nil;
    @try {
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
        fmt.opaque = NO;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:v.bounds format:fmt];
        UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [v drawViewHierarchyInRect:v.bounds afterScreenUpdates:NO];
            if (extra && extra.window && !extra.hidden && extra.alpha > 0.01) {
                CGRect er = [extra convertRect:extra.bounds toView:v];
                [extra drawViewHierarchyInRect:er afterScreenUpdates:NO];
            }
        }];
        if (!img) return nil;
        UIImageView *iv = [[UIImageView alloc] initWithImage:img];
        iv.frame = v.bounds;
        return iv;
    } @catch (__unused NSException *e) { return nil; }
}
static UIView *gReuseSearchCover = nil;   // r6：聊天页截图，盖住中间的群详情页
// r18：打开时截图一直盖在窗口最上面（群详情页推入、搜索页弹出的原生横向滑动都看不到），
// 直到我们的打开动画开始，再和暗层一起淡出。关闭时再用同一张图垫在面板下面。
static UIImage *gReuseSearchCoverImg = nil;
static BOOL gReuseSearchCoverHold = NO;
static CFTimeInterval gReuseSearchCoverAt = 0;
static void ReuseSearchCoverRemove(void) {
    gReuseSearchCoverHold = NO;
    [gReuseSearchCover removeFromSuperview];
}
static void ReuseSearchCoverForget(void) {
    gReuseSearchCoverHold = NO;
    [gReuseSearchCover removeFromSuperview];
    gReuseSearchCover = nil;
}
@interface ReuseSearchCoverHolder : NSObject
@property (nonatomic, strong) CADisplayLink *link;
+ (instancetype)shared;
- (void)start;
- (void)stop;
- (void)tick;
@end
@implementation ReuseSearchCoverHolder
+ (instancetype)shared { static ReuseSearchCoverHolder *h; static dispatch_once_t o; dispatch_once(&o, ^{ h = [ReuseSearchCoverHolder new]; }); return h; }
- (void)start {
    if (self.link) return;
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}
- (void)stop { [self.link invalidate]; self.link = nil; }
- (void)tick {
    UIView *cv = gReuseSearchCover;
    if (!gReuseSearchCoverHold || !cv || !cv.superview) { [self stop]; return; }
    if (CACurrentMediaTime() - gReuseSearchCoverAt > 3.0) {   // 兜底：3 秒还没开始打开动画，淡出去掉（不会一直盖着）
        gReuseSearchCoverHold = NO;
        [self stop];
        ReuseDiagLog([NSString stringWithFormat:@"search open cover held=%.2f timeout", CACurrentMediaTime() - gReuseSearchCoverAt]);
        [UIView animateWithDuration:0.2 animations:^{ cv.alpha = 0; } completion:^(__unused BOOL f) { if (gReuseSearchCover == cv) ReuseSearchCoverForget(); else [cv removeFromSuperview]; }];
        return;
    }
    // 弹出的过渡层可能加在窗口最上面：每帧把截图提到最上面；搜索页在别的窗口就搬过去
    UIWindow *w = cv.window;
    UIViewController *info = gReuseSearchInfoVC;
    UIViewController *pv = info.presentedViewController ?: info.navigationController.presentedViewController;
    UIWindow *pw = pv.isViewLoaded ? pv.view.window : nil;
    if (pw && pw != w) { cv.frame = pw.bounds; [pw addSubview:cv]; w = pw; }
    if (w && w.subviews.lastObject != cv) [w bringSubviewToFront:cv];
}
@end
static void ReuseSearchCoverHoldStart(void) {
    UIView *cv = gReuseSearchCover;
    if (!cv) return;
    gReuseSearchCoverHold = YES;
    gReuseSearchCoverAt = CACurrentMediaTime();
    cv.userInteractionEnabled = NO;
    [[ReuseSearchCoverHolder shared] start];
}
static BOOL gReuseSearchNavWasHidden = NO;
// 0.0-6 r5：搜索页在真的群详情页上弹出（和原生一样）。搜索页关掉、回到群详情那一刻，
// 自动退回聊天页，用户感觉不到中间那页。
// 0.0-7：搜索框在布局前就拿到了焦点，光标停在最左边。弹出完成后先布局，再重新聚焦一次。
// r21：主面板自己的搜索框（顶栏中间、⚙ 和 ✕ 之间）。微信打开后约 0.5 秒让 UISearchController 进入搜索状态，
// 原生搜索栏往上跳约 105 点、frame 被它重设（诊断 bar {8,71,424,48}，+1s 还是 424 宽）。改为：原生搜索栏留着但透明、不接触摸，
// 我们的胶囊（9467）+ 输入框（9468）放在面板容器里（和 ⚙ / ✕ 同层），文字转给原生搜索栏走微信原来的搜索；
// 竖直位置在打开时量一次就锁住，面板整页上移量（gReuseSearchSheetOY）也锁住，原生那边怎么跳都不再带动布局。
static UIView *gReuseSearchOwnCap = nil;
static UITextField *gReuseSearchOwnField = nil;
static __weak UIViewController *gReuseSearchOwnVC = nil;
static __weak UISearchBar *gReuseSearchOwnBar = nil;
static __weak UITextField *gReuseSearchOwnNativeTf = nil;
static __weak UIView *gReuseSearchOwnNativeHost = nil;   // 被藏起来的那一层（UISearchBar，或类名含 SearchBar 的容器 / 输入框本身）
static __weak UISearchController *gReuseSearchOwnSC = nil;
static CGFloat gReuseSearchOwnMidY = 0;
static BOOL gReuseSearchOwnHiddenLogged = NO;
static int gReuseSearchOwnLogN = 0;
static NSUInteger gReuseSearchOwnSeq = 0;
static BOOL ReuseSearchOwnActive(UIViewController *vc) {
    return vc != nil && gReuseSearchOwnField != nil && gReuseSearchOwnVC == vc;
}
static UITextField *ReuseFindTextField(UIView *v, int depth) {
    if (!v || depth < 0) return nil;
    if ([v isKindOfClass:[UITextField class]]) return (UITextField *)v;
    for (UIView *sv in v.subviews) { UITextField *f = ReuseFindTextField(sv, depth - 1); if (f) return f; }
    return nil;
}
static void ReuseSearchFixCursor(UIViewController *vc) {
    if (!vc) return;
    @try {
        // r21：主面板有我们自己的输入框：聚焦它（原来聚焦原生输入框会让 UISearchController 进搜索状态，原生栏跳约 105 点）
        if (ReuseSearchOwnActive(vc) && gReuseSearchOwnField.window && !gReuseSearchOwnCap.hidden) {
            if (!gReuseSearchOwnField.isFirstResponder) [gReuseSearchOwnField becomeFirstResponder];
            ReuseDiagLog(@"search cursor refocus own field");
            return;
        }
        [vc.view setNeedsLayout];
        [vc.view layoutIfNeeded];
        UITextField *tf = ReuseFindTextField(vc.view, 12);
        if (!tf) return;
        [tf layoutIfNeeded];
        if (tf.isFirstResponder) [tf resignFirstResponder];
        [tf becomeFirstResponder];
        UITextPosition *end = tf.endOfDocument;
        if (end) tf.selectedTextRange = [tf textRangeFromPosition:end toPosition:end];
        ReuseDiagLog(@"search cursor refocus");
    } @catch (__unused NSException *e) {}
}
// r18：微信一弹出就让搜索框拿焦点，键盘跟着面板动画一起升起。打开动画结束前挡住 becomeFirstResponder，openDone 里再聚焦。
static BOOL gReuseSearchFocusHold = NO;
static int gReuseSearchFocusBlocked = 0;
static CFTimeInterval gReuseSearchFocusAt = 0;
static __weak UIViewController *gReuseSearchFocusVC = nil;
static void ReuseSearchFocusHoldStart(UIViewController *vc) {
    gReuseSearchFocusHold = YES;
    gReuseSearchFocusBlocked = 0;
    gReuseSearchFocusAt = CACurrentMediaTime();
    gReuseSearchFocusVC = vc;
}
static BOOL ReuseSearchFocusHeld(UITextField *tf) {
    if (!gReuseSearchFocusHold) return NO;
    if (CACurrentMediaTime() - gReuseSearchFocusAt > 2.5) { gReuseSearchFocusHold = NO; return NO; }   // 兜底：最多挡 2.5 秒
    UIViewController *vc = gReuseSearchFocusVC;
    if (!vc || !vc.isViewLoaded || ![tf isDescendantOfView:vc.view]) return NO;
    gReuseSearchFocusBlocked++;
    return YES;
}
// r3：从搜索页回聊天页（不带动画，直接越过群详情页）
// r7：「查找聊天内容」做成浮动面板（iOS 26 系统液态玻璃 sheet）。开关默认关。
static BOOL ReuseSearchPanelEnabled(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchPanel"]; }
// r17：面板右滑返回（默认关）、面板圆角（0 = 自动）、打开/关闭动画（0 浮现 / 1 弹簧）
static BOOL ReuseSearchPanelSwipeBackEnabled(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchPanelSwipeBack"]; }
static CGFloat ReuseSearchPanelSavedRadius(void) { return (CGFloat)[[NSUserDefaults standardUserDefaults] floatForKey:@"WeChatReuseSearchPanelRadius"]; }
static NSInteger ReuseSearchPanelAnimStyle(void) { return [[NSUserDefaults standardUserDefaults] integerForKey:@"WeChatReuseSearchPanelAnim"] == 1 ? 1 : 0; }
static void ReuseSearchPanelSettingsToggle(void);
static void ReuseSearchPanelSettingsHide(BOOL animated);
static void ReuseSearchSwipeInstall(UIView *v);
static BOOL gReuseSearchSheetAnimating = NO;   // r17：开/关动画进行中（逐帧保持暂停，免得按缩放后的坐标写 frame）
static BOOL gReuseSearchDragClose = NO;        // r17：下拉关闭保持原来的往下收
// r17：只在真变了的时候才写 frame（抖动修正）
static BOOL ReuseRectNear(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.5 && fabs(a.origin.y - b.origin.y) < 0.5 && fabs(a.size.width - b.size.width) < 0.5 && fabs(a.size.height - b.size.height) < 0.5;
}
static void ReuseSetFrameIfNeeded(UIView *v, CGRect f) {
    if (v && !ReuseRectNear(v.frame, f)) v.frame = f;
}
static BOOL gReuseSearchSheet = NO;
// 页面自己的大块底色去掉，让面板玻璃透出来；「取消」换成玻璃 ✕（位置不变，不影响微信布局）
static __weak UIButton *gReuseSearchSheetCancel = nil;   // r12：提前声明（Style 里要用）
static void ReuseSearchSheetStyle(UIViewController *vc) {
    if (!vc.view) return;
    @try {
        CGSize big = vc.view.bounds.size;
        NSMutableArray *stack = [NSMutableArray arrayWithObject:vc.view];
        int guard = 0;
        while (stack.count && guard++ < 800) {
            UIView *v = stack.lastObject; [stack removeLastObject];
            [stack addObjectsFromArray:v.subviews];
            if ([v isKindOfClass:[UITextField class]] || [v isKindOfClass:NSClassFromString(@"UISearchTextField")]) continue;
            if ([v isKindOfClass:[UIButton class]]) {
                UIButton *b = (UIButton *)v;
                NSString *tt = [b titleForState:UIControlStateNormal];
                if ([tt isEqualToString:@"取消"] || [tt isEqualToString:@"Cancel"] || b == gReuseSearchSheetCancel) {
                    // r16：微信的「取消」保留（关面板还是走它），但不显示、不接点击；右上角换成我们自己的 48 点玻璃 ✕
                    if (b != gReuseSearchSheetCancel) ReuseDiagLog(@"search sheet: cancel hidden, own glass xmark");
                    gReuseSearchSheetCancel = b;
                    if (b.alpha > 0.001) b.alpha = 0;
                    if (b.userInteractionEnabled) b.userInteractionEnabled = NO;
                }
                continue;
            }
            if (v.bounds.size.width >= big.width * 0.8 && v.bounds.size.height >= 120 && v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.01)
                v.backgroundColor = [UIColor clearColor];
        }
    } @catch (__unused NSException *e) {}
}
// r9：WCSearchController 用自己的自定义弹出（style=4），不能改方式、也不能换地方弹（r7 闪退、r8 空面板）。
// 改为：照原样从群详情页弹出，弹出后只改外观——顶部留出一截、上方圆角、玻璃底、拖动条，往下拖或 ✕ 关闭。
static BOOL gReuseSearchSheetBusy = NO;
static __weak UIViewController *gReuseSearchSheetVC = nil;     // 当前做成面板样式的搜索页
static UIView *gReuseSearchSheetDim = nil;
static BOOL gReuseSearchSheetNative = NO;                       // 原生入口（不需要回聊天页）
static BOOL ReuseSearchIsInfoPage(UIViewController *vc) {
    UIViewController *v = [vc isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)vc topViewController] : vc;
    NSString *n = NSStringFromClass([v class]);
    return [n containsString:@"ChatRoomInfo"] || [n containsString:@"ContactInfo"] || [n containsString:@"ChatInfo"];
}
static BOOL ReuseSearchLooksLikeChatSearch(UIViewController *vc) {
    NSString *n = NSStringFromClass([vc class]);
    BOOL hit = [n isEqualToString:@"WCSearchController"] || [vc isKindOfClass:[UISearchController class]];
    if (hit) ReuseDiagLog([NSString stringWithFormat:@"search sheet: native candidate %@", n]);
    return hit;
}
// r11：面板做成悬浮卡片（左右下各留 8 点，四角圆角），透明玻璃，去掉顶部空白，搜索框玻璃胶囊。
static CGFloat ReuseDisplayCornerRadius(void);
static UIView *gReuseSearchSheetBg = nil, *gReuseSearchSheetGrab = nil;
static CGFloat gReuseSearchSheetOY = 0;
static char kReuseSearchRowScaleKey;
static char kReuseSearchSubNavKey;
// r13：我们自己的顶栏（返回 ‹ / 子页 ✕），放在面板容器里，跟着面板一起移动
static UIButton *gReuseSearchBack = nil, *gReuseSearchClose = nil;
static NSUInteger gReuseSearchRootCount = 0;
static __weak UIViewController *gReuseSearchSubVC = nil;        // 从搜索页 present 出来的功能子页
static __weak UIViewController *gReuseSearchLastSub = nil;      // 上次看到的子页（只用于诊断/设置一次）
static UIView *gReuseSearchSubBg = nil;
static CGFloat gReuseSearchSubOY = 0;
static BOOL gReuseSearchSubOYSet = NO;
static BOOL gReuseSearchSheetOYSet = NO;
static CGRect ReuseSearchSheetPanelRect(UIView *c) {
    UIEdgeInsets sa = c.window ? c.window.safeAreaInsets : c.safeAreaInsets;
    CGFloat top = MAX(20, sa.top) + 4;
    CGFloat W = c.bounds.size.width, H = c.bounds.size.height;
    return CGRectMake(8, top, W - 16, H - top - top);   // r16：底部留的距离和顶部一样
}
static CGFloat ReuseSearchSheetAutoRadius(void) { return MAX(20, ReuseDisplayCornerRadius() - 8); }
// r17：设置了面板圆角（>0）就用设置的值，否则自动
static CGFloat ReuseSearchSheetRadius(void) {
    CGFloat saved = ReuseSearchPanelSavedRadius();
    if (saved > 0) return MIN(56, MAX(16, saved));
    return ReuseSearchSheetAutoRadius();
}
static CGRect ReuseSearchMainCapsuleRect(UIView *c, CGFloat midY) {
    CGRect P = ReuseSearchSheetPanelRect(c);
    // r17：搜索栏右边离 ✕ 8 点（原来 12）
    CGFloat x0 = P.origin.x + 16 + 48 + 12, x1 = CGRectGetMaxX(P) - 16 - 48 - 8;
    return CGRectMake(x0, midY - 24, MAX(80, x1 - x0), 48);
}
static void ReuseSearchSheetSetTY(UIViewController *vc, CGFloat ty) {
    CGAffineTransform t = CGAffineTransformMakeTranslation(0, ty);
    vc.view.transform = t; gReuseSearchSheetBg.transform = t; gReuseSearchSheetGrab.transform = t;
    if (gReuseSearchBack.superview == vc.view.superview) gReuseSearchBack.transform = t;
    if (gReuseSearchClose.superview == vc.view.superview) gReuseSearchClose.transform = t;
    if (gReuseSearchOwnCap.superview == vc.view.superview) gReuseSearchOwnCap.transform = t;   // r21
}
// r17：开/关动画、右滑：面板各层按「整张卡片的中心」缩放 + 平移（每层绕自己的中心变换，换算成绕卡片中心）
static NSArray *ReuseSearchSheetLayers(UIViewController *vc) {
    UIView *c = vc.view.superview;
    NSMutableArray *vs = [NSMutableArray array];
    if (!c) return vs;
    [vs addObject:vc.view];
    if (gReuseSearchSheetBg.superview == c) [vs addObject:gReuseSearchSheetBg];
    if (gReuseSearchSheetGrab.superview == c) [vs addObject:gReuseSearchSheetGrab];
    if (gReuseSearchBack.superview == c) [vs addObject:gReuseSearchBack];
    if (gReuseSearchClose.superview == c) [vs addObject:gReuseSearchClose];
    if (gReuseSearchOwnCap.superview == c) [vs addObject:gReuseSearchOwnCap];   // r21：我们的搜索胶囊跟着开/关动画
    return vs;
}
static void ReuseSearchSheetSetFx(UIViewController *vc, CGFloat s, CGFloat dx, CGFloat dy) {
    UIView *c = vc.view.superview;
    if (!c) return;
    CGRect P = ReuseSearchSheetPanelRect(c);
    CGPoint pc = CGPointMake(CGRectGetMidX(P), CGRectGetMidY(P));
    for (UIView *x in ReuseSearchSheetLayers(vc)) {
        CGPoint cv = x.center;
        x.transform = CGAffineTransformMake(s, 0, 0, s, (1 - s) * (pc.x - cv.x) + dx, (1 - s) * (pc.y - cv.y) + dy);
    }
}
static void ReuseSearchSheetSetAlpha(UIViewController *vc, CGFloat a) {
    for (UIView *x in ReuseSearchSheetLayers(vc)) x.alpha = a;
}
static char kReuseSearchBarClearKey;   // r15
// r18：接近白色（每个通道 ≥245、不透明度 ≥0.9）
static BOOL ReuseColorNearWhite(CGColorRef cg) {
    if (!cg || CGColorGetAlpha(cg) < 0.9) return NO;
    UIColor *c = [UIColor colorWithCGColor:cg];
    CGFloat r = 0, g = 0, b = 0, a = 0, w = 0;
    if ([c getRed:&r green:&g blue:&b alpha:&a]) return r >= 245.0 / 255.0 && g >= 245.0 / 255.0 && b >= 245.0 / 255.0;
    if ([c getWhite:&w alpha:&a]) return w >= 245.0 / 255.0;
    return NO;
}
static BOOL ReuseViewNearWhiteBg(UIView *x) {
    if (x.backgroundColor) {
        UIColor *rc = [x.backgroundColor resolvedColorWithTraitCollection:x.traitCollection];
        if (ReuseColorNearWhite(rc.CGColor)) return YES;
    }
    return x.layer.backgroundColor && ReuseColorNearWhite(x.layer.backgroundColor);
}
// r18：「本周」这种整行宽的白条（可能就是一个带白底的文字标签）：清底色，文字不动。返回 YES = 清了
static BOOL ReuseSearchBandClear(UIView *x, CGFloat W) {
    if (!x || (x.tag >= 9431 && x.tag <= 9466)) return NO;
    CGSize z = x.bounds.size;
    if (z.width < W * 0.6 || z.height > 60 || z.height < 1 || !ReuseViewNearWhiteBg(x)) return NO;
    x.backgroundColor = [UIColor clearColor];
    if (x.layer.backgroundColor) x.layer.backgroundColor = NULL;
    static int nlog = 0;
    if (nlog < 6) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search header band cls=%@ frame=%@", NSStringFromClass([x class]), NSStringFromCGRect(x.frame)]); }
    return YES;
}
// r17：分组标题/脚注（「本周」这类）：整条底色、整条模糊或图片底去掉，文字保留
static void ReuseSearchClearHeaderBand(UIView *hf) {
    CGFloat hw = hf.bounds.size.width;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[hf, @0]];
    int gd = 0;
    while (st.count && gd++ < 80) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag >= 9431 && x.tag <= 9466) continue;
        if (x != hf && ([x isKindOfClass:[UIVisualEffectView class]] || ([x isKindOfClass:[UIImageView class]] && x.subviews.count == 0)) && x.bounds.size.width >= hw * 0.6) { if (!x.hidden) x.hidden = YES; continue; }
        ReuseSearchBandClear(x, hw);   // r18：近白的先清（带诊断）
        if (x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.01) x.backgroundColor = [UIColor clearColor];
        if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) x.layer.backgroundColor = NULL;
        if ([x isKindOfClass:[UILabel class]]) continue;
        if (d < 3) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
}
// r19：「本周」白条真正画白的是分组标题里的 _UISystemBackgroundView（MMTableSectionHeaderView 424x28 -> _UISystemBackgroundView 424x28）。
// 每次都检查：backgroundConfiguration 不是透明就换成 clearConfiguration、backgroundView = nil、contentView 透明、_UISystemBackgroundView 藏掉。
// 只在值不对时才写（layoutSubviews 里也调用，不会来回触发布局）。
static BOOL ReuseSearchSectionHeaderClear(UIView *hf) {
    if (!hf || (hf.tag >= 9431 && hf.tag <= 9466)) return NO;
    BOOL did = NO;
    if ([hf isKindOfClass:[UITableViewHeaderFooterView class]]) {
        UITableViewHeaderFooterView *h = (UITableViewHeaderFooterView *)hf;
        UIBackgroundConfiguration *bc = h.backgroundConfiguration;
        if (!bc || bc.customView || bc.visualEffect || !bc.backgroundColor || CGColorGetAlpha(bc.backgroundColor.CGColor) > 0.01) {
            h.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
            did = YES;
        }
        if (h.backgroundView) { h.backgroundView = nil; did = YES; }
        if (h.contentView.backgroundColor && CGColorGetAlpha(h.contentView.backgroundColor.CGColor) > 0.01) { h.contentView.backgroundColor = [UIColor clearColor]; did = YES; }
    }
    NSUInteger nsys = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[hf, @0]];
    int gd = 0;
    while (st.count && gd++ < 40) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != hf && [NSStringFromClass([x class]) containsString:@"SystemBackgroundView"]) {
            nsys++;
            if (!x.hidden) { x.hidden = YES; did = YES; }
            if (x.alpha > 0.001) { x.alpha = 0; did = YES; }
            continue;
        }
        if (d < 2) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    if (did) {
        static NSMutableSet *logged = nil;
        if (!logged) logged = [NSMutableSet set];
        NSString *cn = NSStringFromClass([hf class]);
        if (logged.count < 8 && ![logged containsObject:cn]) {
            [logged addObject:cn];
            ReuseDiagLog([NSString stringWithFormat:@"search section header cleared cls=%@ frame=%@ sys=%lu", cn, NSStringFromCGRect(hf.frame), (unsigned long)nsys]);
        }
    }
    return did;
}
// r19：是不是在我们的主面板或卡片页里（UITableViewHeaderFooterView layoutSubviews 用）
static BOOL ReuseSearchContentIsEmbedChat(UIView *content);   // r24：定义在卡片页后面
static BOOL ReuseSearchViewInOurHost(UIView *v) {
    UIView *sv = gReuseSearchSheetVC.isViewLoaded ? gReuseSearchSheetVC.view : nil;
    int n = 0;
    for (UIView *x = v.superview; x && n < 40; x = x.superview, n++) {
        if (sv && x == sv) return YES;
        if (x.tag == 9456) return !ReuseSearchContentIsEmbedChat(x);   // r24：套进卡片的聊天页不做分组标题清底
    }
    return NO;
}
// r18：表格当前显示的分组标题/脚注（headerViewForSection:，不管是什么类）逐个清底
static void ReuseSearchClearHF(UIView *hf, CGFloat W) {
    if (!hf || (hf.tag >= 9431 && hf.tag <= 9466)) return;
    ReuseSearchSectionHeaderClear(hf);   // r19
    ReuseSearchBandClear(hf, W);
    if (hf.backgroundColor && CGColorGetAlpha(hf.backgroundColor.CGColor) > 0.01) hf.backgroundColor = [UIColor clearColor];
    ReuseSearchClearHeaderBand(hf);
}
static void ReuseSearchClearTableHeaders(UITableView *tv, CGFloat W) {
    @try {
        NSMutableIndexSet *secs = [NSMutableIndexSet indexSet];
        for (NSIndexPath *ip in tv.indexPathsForVisibleRows) [secs addIndex:(NSUInteger)ip.section];
        if (!secs.count) { NSInteger ns = MIN((NSInteger)20, tv.numberOfSections); if (ns > 0) [secs addIndexesInRange:NSMakeRange(0, (NSUInteger)ns)]; }
        NSUInteger first = secs.firstIndex;
        if (first != NSNotFound && first > 0) [secs addIndex:first - 1];   // 顶上浮着的那个标题可能属于上一组
        [secs enumerateIndexesUsingBlock:^(NSUInteger s, __unused BOOL *stop) {
            if ((NSInteger)s >= tv.numberOfSections) return;
            ReuseSearchClearHF([tv headerViewForSection:(NSInteger)s], W);
            ReuseSearchClearHF([tv footerViewForSection:(NSInteger)s], W);
        }];
    } @catch (__unused NSException *e) {}
}
// r18：iOS 26 列表顶部的滚动边缘效果（一条白色渐隐带）在玻璃卡片里藏掉（老系统没有这个属性，不做任何事）
static char kReuseEdgeEffectKey;
static void ReuseSearchHideEdgeEffect(UIScrollView *sv) {
    if (objc_getAssociatedObject(sv, &kReuseEdgeEffectKey)) return;
    objc_setAssociatedObject(sv, &kReuseEdgeEffectKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (![sv respondsToSelector:NSSelectorFromString(@"topEdgeEffect")]) return;
    @try {
        id fx = [sv valueForKey:@"topEdgeEffect"];
        if (fx && [fx respondsToSelector:NSSelectorFromString(@"setHidden:")]) {
            [fx setValue:@YES forKey:@"hidden"];
            static int nlog = 0;
            if (nlog++ < 3) ReuseDiagLog([NSString stringWithFormat:@"search edge effect hidden %@", NSStringFromClass([sv class])]);
        }
    } @catch (__unused NSException *e) {}
}
// r20：「图片与视频」的「本周」白条：分组标题在 IntelligentMsgBrowseView 里那个嵌套 MMTableView 上，
// r19 的清法走不到（ReuseSearchSheetClear 遇到 UITableViewCell 就不往下走、1500 个视图上限；而且 viewForHeaderInSection: 给的普通 UIView
// headerViewForSection: 拿不到）。这里把卡片里所有表格（递归，含嵌套、含单元格里面的）找出来：可见分组 headerViewForSection:，
// 再加上表格直接子视图里 frame 对得上 rectForHeaderInSection:（含浮在顶上的）的任何类，清底色（文字留着）。
// 同时 iOS 26 的滚动边缘白色渐隐（类名含 ScrollEdgeEffect，包括它的 BackdropView）藏掉。只在卡片子页调用，主面板不做。
static char kReuseCardTablesKey, kReuseCardTablesAtKey;
static NSString *ReuseBgDesc(UIView *x) {
    UIColor *c = x.backgroundColor;
    if (c) { CGFloat r = 0, g = 0, b = 0, a = 0; if ([[c resolvedColorWithTraitCollection:x.traitCollection] getRed:&r green:&g blue:&b alpha:&a]) return [NSString stringWithFormat:@"%.2f,%.2f,%.2f,%.2f", r, g, b, a]; return @"color"; }
    if (x.layer.backgroundColor) return [NSString stringWithFormat:@"layer a=%.2f", CGColorGetAlpha(x.layer.backgroundColor)];
    return @"none";
}
static BOOL ReuseSearchNestedHeaderClear(UIView *hf, CGFloat W) {
    if (!hf || (hf.tag >= 9431 && hf.tag <= 9466)) return NO;
    BOOL had = (hf.backgroundColor && CGColorGetAlpha(hf.backgroundColor.CGColor) > 0.01) || (hf.layer.backgroundColor && CGColorGetAlpha(hf.layer.backgroundColor) > 0.01);
    NSString *bg = had ? ReuseBgDesc(hf) : nil;
    BOOL did = ReuseSearchSectionHeaderClear(hf);   // HeaderFooterView：backgroundConfiguration / backgroundView / _UISystemBackgroundView
    if (hf.backgroundColor && CGColorGetAlpha(hf.backgroundColor.CGColor) > 0.01) { hf.backgroundColor = [UIColor clearColor]; did = YES; }
    if (hf.layer.backgroundColor && CGColorGetAlpha(hf.layer.backgroundColor) > 0.01) { hf.layer.backgroundColor = NULL; did = YES; }
    ReuseSearchClearHeaderBand(hf);   // 子树：底色清掉、整条模糊/图片底藏掉，UILabel 文字不动
    if (did || had) {
        static int nlog = 0;
        if (nlog < 5) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search header band nested cls=%@ frame=%@ bg=%@", NSStringFromClass([hf class]), NSStringFromCGRect(hf.frame), bg ?: @"sys"]); }
    }
    (void)W;
    return did || had;
}
static NSUInteger ReuseSearchHideScrollEdge(UIView *tv) {
    NSUInteger n = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tv, @0]];
    int gd = 0;
    while (st.count && gd++ < 400) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != tv && [NSStringFromClass([x class]) containsString:@"ScrollEdgeEffect"]) {
            if (!x.hidden || x.alpha > 0.001) n++;
            if (!x.hidden) x.hidden = YES;
            if (x.alpha > 0.001) x.alpha = 0;
            continue;   // 它里面的 BackdropView 跟着藏
        }
        if (x != tv && ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UITableViewHeaderFooterView class]])) continue;
        if (d < 4) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return n;
}
static void ReuseSearchCardTablesClear(UIView *root) {
    if (!root) return;
    CGFloat W = root.bounds.size.width;
    NSHashTable *tabs = objc_getAssociatedObject(root, &kReuseCardTablesKey);
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *at = objc_getAssociatedObject(root, &kReuseCardTablesAtKey);
    if (!tabs || !at || now - at.doubleValue > 0.5) {   // 表格列表每 0.5 秒重新找一次（整棵树，含单元格里面），清底每次都做
        tabs = [NSHashTable weakObjectsHashTable];
        NSMutableArray *q = [NSMutableArray arrayWithObject:root];
        NSUInteger i = 0;
        while (i < q.count && i < 4000) {
            UIView *x = q[i++];
            if (x.tag >= 9431 && x.tag <= 9466) continue;
            if ([x isKindOfClass:[UITableView class]]) [tabs addObject:x];
            if ([x isKindOfClass:[UIImageView class]] || [x isKindOfClass:[UILabel class]]) continue;
            [q addObjectsFromArray:x.subviews];
        }
        objc_setAssociatedObject(root, &kReuseCardTablesKey, tabs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(root, &kReuseCardTablesAtKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSUInteger nEdge = 0;
    for (UITableView *tv in tabs.allObjects) {
        if (!tv.window) continue;
        @try {
            NSInteger ns = tv.numberOfSections;
            NSMutableIndexSet *secs = [NSMutableIndexSet indexSet];
            for (NSIndexPath *ip in tv.indexPathsForVisibleRows) [secs addIndex:(NSUInteger)ip.section];
            if (!secs.count && ns > 0) [secs addIndexesInRange:NSMakeRange(0, (NSUInteger)MIN((NSInteger)20, ns))];
            NSUInteger first = secs.firstIndex;
            if (first != NSNotFound && first > 0) [secs addIndex:first - 1];
            NSMutableArray *rects = [NSMutableArray array];
            [secs enumerateIndexesUsingBlock:^(NSUInteger sct, __unused BOOL *stop) {
                if ((NSInteger)sct >= ns) return;
                ReuseSearchNestedHeaderClear([tv headerViewForSection:(NSInteger)sct], W);
                CGRect hr = [tv rectForHeaderInSection:(NSInteger)sct];
                if (hr.size.height >= 1) [rects addObject:@[[NSValue valueWithCGRect:hr], [NSValue valueWithCGRect:[tv rectForSection:(NSInteger)sct]]]];
            }];
            if (rects.count) for (UIView *sv in tv.subviews) {
                if ([sv isKindOfClass:[UITableViewCell class]] || sv.hidden || (sv.tag >= 9431 && sv.tag <= 9466)) continue;
                CGRect f = sv.frame;
                for (NSArray *pr in rects) {
                    CGRect hr = [pr[0] CGRectValue], sr = [pr[1] CGRectValue];
                    // 高、宽、左边对得上；y 在本组标题原位到本组底（浮在顶上的标题）之间
                    if (fabs(f.size.height - hr.size.height) <= 1 && fabs(f.size.width - hr.size.width) <= 1 && fabs(f.origin.x - hr.origin.x) <= 1 &&
                        f.origin.y >= hr.origin.y - 1 && f.origin.y <= MAX(hr.origin.y, CGRectGetMaxY(sr) - hr.size.height) + 1) {
                        ReuseSearchNestedHeaderClear(sv, W);
                        break;
                    }
                }
            }
        } @catch (__unused NSException *e) {}
        nEdge += ReuseSearchHideScrollEdge(tv);
    }
    if (nEdge) {
        static int nlog = 0;
        if (nlog < 4) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search scroll edge hidden n=%lu", (unsigned long)nEdge]); }
    }
}
static BOOL ReuseSearchPushedSubOrCard(UIViewController *vc);   // r19：前置声明
// 清掉微信搜索页自己的底色（会被微信重设，所以面板开着时反复清）
static void ReuseSearchSheetClear(UIViewController *vc) {
    UIView *root = vc.view;
    if (!root) return;
    BOOL mainPanel = vc == gReuseSearchSheetVC && !ReuseSearchPushedSubOrCard(vc);
    root.backgroundColor = [UIColor clearColor];
    CGFloat W = root.bounds.size.width;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
    int guard = 0;
    while (stack.count && guard++ < 1500) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if (v.tag >= 9431 && v.tag <= 9445) continue;
        // r19：主面板恢复 r17 的清法（r18 的近白条清除、topEdgeEffect 隐藏让顶部那条颜色变浅）；卡片子页照旧
        if (!mainPanel && v != root) ReuseSearchBandClear(v, W);   // r18：任何类（含 UILabel / UIButton）的整行宽矮白条
        if ([v isKindOfClass:[UITableView class]]) ReuseSearchClearTableHeaders((UITableView *)v, W);   // r18/r19：分组标题（主面板也做）
        if (!mainPanel && [v isKindOfClass:[UIScrollView class]]) ReuseSearchHideEdgeEffect((UIScrollView *)v);
        BOOL big = v != root && v.bounds.size.width >= W * 0.6 && v.bounds.size.height >= MAX(100, root.bounds.size.height * 0.5);   // r13：只动整页大小的底（子页里的地图/封面不碰）
        if ([v isKindOfClass:[UIVisualEffectView class]]) { if (big && !v.hidden) v.hidden = YES; continue; }   // 微信自己的大块模糊底
        if (big && [v isKindOfClass:[UIImageView class]] && ((UIImageView *)v).image && !v.hidden) { v.hidden = YES; continue; }   // 背景图
        if (big && v.layer.contents && ![v isKindOfClass:[UIImageView class]] && v.subviews.count == 0 && ![v isKindOfClass:[UILabel class]]) v.layer.contents = nil;
        [stack addObjectsFromArray:v.subviews];
        if ([v isKindOfClass:[UIButton class]] && big && v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.01) v.backgroundColor = [UIColor clearColor];   // r14：MsgSearchGuideBackgroundButton 整页灰底
        // r16：「本周」那条白条是一个整行宽的文字标签自己的白底：只清底色，文字不动（表情页同理）
        if ([v isKindOfClass:[UILabel class]] && v.bounds.size.width >= W * 0.6 && v.bounds.size.height <= 60) {
            if (v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.01) v.backgroundColor = [UIColor clearColor];
            if (v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.01) v.layer.backgroundColor = NULL;
        }
        if ([v isKindOfClass:[UIButton class]] || [v isKindOfClass:[UILabel class]]) continue;
        if ([v isKindOfClass:[UITableView class]]) { ((UITableView *)v).backgroundView = nil; }
        if ([v isKindOfClass:[UICollectionView class]]) { ((UICollectionView *)v).backgroundView = nil; }
        if ([v isKindOfClass:[UISearchBar class]]) { ((UISearchBar *)v).backgroundImage = [UIImage new]; }
        if ([v isKindOfClass:[UITableViewCell class]]) { UITableViewCell *cl = (UITableViewCell *)v; if (cl.backgroundView.tag != 9440) cl.backgroundView = nil; cl.backgroundColor = [UIColor clearColor]; cl.contentView.backgroundColor = [UIColor clearColor]; continue; }
        // r15：分组标题（「本周」那条白底）
        if ([v isKindOfClass:[UITableViewHeaderFooterView class]] || [NSStringFromClass([v class]) containsString:@"SectionHeader"]) {
            ReuseSearchSectionHeaderClear(v);   // r19：每次都查（含 _UISystemBackgroundView）
            ReuseSearchClearHeaderBand(v);
        }
        if ([v isKindOfClass:[UICollectionReusableView class]] && ![v isKindOfClass:[UICollectionViewCell class]]) ReuseSearchClearHeaderBand(v);   // r17：集合视图的分组标题
        if (v.bounds.size.width >= W * 0.6 && v.bounds.size.height >= 16) {   // r15：28 -> 16，「本周」这类矮标题条也清
            if (v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.01) v.backgroundColor = [UIColor clearColor];
            else if (v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.01) v.layer.backgroundColor = NULL;
        }
    }
}
static UIColor *ReuseSearchTileBorder(void);
// r15：是不是我们卡片里的功能子页（卡片类在后面定义，按类名判断）
static BOOL ReuseSearchPushedSubOrCard(UIViewController *vc) {
    return vc && [NSStringFromClass([vc.parentViewController class]) isEqualToString:@"ReuseSearchCardHost"];
}
// r15：微信搜索栏（MMUISearchBar / UISearchBar）自带的灰底条清掉，输入框本身不动
static void ReuseSearchBarClear(UIView *bar) {
    if (!bar) return;
    if ([bar isKindOfClass:[UISearchBar class]]) {
        UISearchBar *sb = (UISearchBar *)bar;
        if (!objc_getAssociatedObject(sb, &kReuseSearchBarClearKey)) {
            objc_setAssociatedObject(sb, &kReuseSearchBarClearKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            sb.backgroundImage = [UIImage new];
            sb.barTintColor = [UIColor clearColor];
        }
    }
    if (bar.backgroundColor && CGColorGetAlpha(bar.backgroundColor.CGColor) > 0.01) bar.backgroundColor = [UIColor clearColor];
    CGFloat bw = bar.bounds.size.width;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[bar, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != bar) {
            if ([x isKindOfClass:[UITextField class]] || [x isKindOfClass:[UIButton class]] || (x.tag >= 9431 && x.tag <= 9460)) continue;
            if ([x isKindOfClass:[UIImageView class]]) { if (x.bounds.size.width >= bw * 0.6 && !x.hidden) x.hidden = YES; continue; }
            if (x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.01) x.backgroundColor = [UIColor clearColor];
            if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) x.layer.backgroundColor = NULL;
        }
        if (d < 4) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
}
// r18：只认「按群成员查找」后的成员消息列表 ChatRoomMemMsgListViewController（类名含 MemMsgList）。
// r17 误把选成员页 RoomContactSelectViewController 也当成了它（日志 avatar=none），那一页恢复 r17 之前的样子。
static BOOL ReuseSearchIsMemMsgList(UIViewController *vc) {
    UIViewController *t = [vc isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)vc topViewController] : vc;
    return t && [NSStringFromClass([t class]) containsString:@"MemMsgList"];
}
// 搜索框：白色方块换成玻璃胶囊（和 ✕ 一样高）
static UITextField *ReuseSearchMainField(UIViewController *vc);   // r20：前置声明
static void ReuseSearchSheetField(UIViewController *vc) {
    if (vc == gReuseSearchSheetVC && ReuseSearchOwnActive(vc) && !ReuseSearchPushedSubOrCard(vc)) return;   // r21：主面板用我们自己的搜索框
    // r20：主面板用 UISearchBar 里那个输入框（和 FitRow 同一个），卡片页照旧
    UITextField *tf = (vc == gReuseSearchSheetVC && !ReuseSearchPushedSubOrCard(vc)) ? ReuseSearchMainField(vc) : ReuseFindTextField(vc.view, 14);
    if (ReuseSearchIsMemMsgList(vc)) return;   // r20：成员消息列表用我们自己的胶囊和输入框
    UIView *sup = tf.superview;
    if (!tf || !sup) return;
    tf.borderStyle = UITextBorderStyleNone;
    tf.backgroundColor = [UIColor clearColor];
    if ([tf respondsToSelector:@selector(setBackground:)]) tf.background = nil;
    // 搜索框背后的白底图（同一行的大块图片）藏掉
    CGRect tr = [tf convertRect:tf.bounds toView:vc.view];
    UIView *row = sup;
    for (int lv = 0; lv < 3 && row; lv++, row = row.superview) {
        for (UIView *sv in row.subviews) {
            if (![sv isKindOfClass:[UIImageView class]] || sv.tag == 9434) continue;
            CGRect r = [sv convertRect:sv.bounds toView:vc.view];
            if (r.size.width >= tr.size.width * 0.8 && fabs(CGRectGetMidY(r) - CGRectGetMidY(tr)) < 8 && r.size.height < 70) sv.hidden = YES;
        }
    }
    UIView *cap = [sup viewWithTag:9434];
    if (!cap) {
        UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:g];
        gv.tag = 9434;
        gv.userInteractionEnabled = NO;
        gv.clipsToBounds = YES;
        [sup insertSubview:gv belowSubview:tf];
        cap = gv;
    }
    CGFloat h = 48;   // r15：和 ‹ / ✕ 一样高
    CGRect f = tf.frame;
    CGRect want = CGRectMake(f.origin.x - 4, CGRectGetMidY(f) - h / 2.0, f.size.width + 8, h);
    // r15：子页里的整行搜索框：左右和下面的列表卡片对齐（各缩进 10 点）
    UIView *vr = vc.view;
    CGRect fr = [sup convertRect:f toView:vr];
    // r16：主面板：胶囊固定在 ‹ 和 ✕ 之间
    if (vc == gReuseSearchSheetVC && vr.superview && !ReuseSearchPushedSubOrCard(vc)) {
        UIView *cc = vr.superview;
        // r19：恢复 r17 的算法（r18 的 ToC/FromC 让胶囊空了、字留在原处）
        CGRect cr = ReuseSearchMainCapsuleRect(cc, CGRectGetMidY([sup convertRect:f toView:cc]));
        want = [cc convertRect:cr toView:sup];
    }
    if (vr && fr.size.width >= vr.bounds.size.width * 0.75 && ReuseSearchPushedSubOrCard(vc)) {
        CGRect wr = CGRectMake(10, CGRectGetMidY(fr) - h / 2.0, vr.bounds.size.width - 20, h);
        want = [vr convertRect:wr toView:sup];
    }
    if (!CGRectEqualToRect(cap.frame, want)) { cap.frame = want; cap.layer.cornerRadius = h / 2.0; cap.layer.cornerCurve = kCACornerCurveContinuous; cap.layer.borderWidth = 0.5; cap.layer.borderColor = ReuseSearchTileBorder().CGColor; }
    // r15：搜索栏自己的灰底清掉，并放到同层最上面（表情页那层灰底压住了搜索框下半截）
    UIView *bar = tf;
    while (bar && bar != vr && ![bar isKindOfClass:[UISearchBar class]] && ![NSStringFromClass([bar class]) containsString:@"SearchBar"]) bar = bar.superview;
    if (bar && bar != vr) {
        ReuseSearchBarClear(bar);
        if (bar.superview && bar.superview.subviews.lastObject != bar && ReuseSearchPushedSubOrCard(vc)) [bar.superview bringSubviewToFront:bar];
    }
    // 搜索框所在那一行往上几层的整行灰底
    UIView *up = sup;
    for (int lv = 0; lv < 4 && up && up != vr; lv++, up = up.superview) {
        if (up.bounds.size.width >= vr.bounds.size.width * 0.6 && up.bounds.size.height <= 140) {
            if (up.backgroundColor && CGColorGetAlpha(up.backgroundColor.CGColor) > 0.01) up.backgroundColor = [UIColor clearColor];
            if (up.layer.backgroundColor && CGColorGetAlpha(up.layer.backgroundColor) > 0.01) up.layer.backgroundColor = NULL;
            for (UIView *sv in up.subviews) {
                if (sv.tag == 9434 || sv == tf || [tf isDescendantOfView:sv]) continue;
                CGRect r = [sv convertRect:sv.bounds toView:vr];
                if ([sv isKindOfClass:[UIImageView class]] && r.size.width >= vr.bounds.size.width * 0.6 && r.size.height <= 140 && !sv.hidden) sv.hidden = YES;
            }
        }
    }
}
// ================= r13：液态玻璃面板（功能格子、子页、顶栏） =================
static UIColor *ReuseSearchTileColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.10] : [UIColor colorWithWhite:1 alpha:0.42];
    }];
}
static UIColor *ReuseSearchTileBorder(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.14] : [UIColor colorWithWhite:1 alpha:0.65];
    }];
}
static void ReuseSearchTileLook(UIView *t, CGFloat r) {
    t.backgroundColor = ReuseSearchTileColor();
    t.layer.cornerRadius = r;
    t.layer.cornerCurve = kCACornerCurveContinuous;
    t.layer.borderWidth = 0.5;
    t.layer.borderColor = ReuseSearchTileBorder().CGColor;
    t.userInteractionEnabled = NO;
}
static UIButton *ReuseSearchGlassButton(NSString *sym, NSInteger tag) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.tag = tag;
    b.frame = CGRectMake(0, 0, 48, 48);   // r15：40 -> 48
    UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
    UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:g];
    gv.frame = b.bounds;
    gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    gv.layer.cornerRadius = 24;
    gv.layer.cornerCurve = kCACornerCurveContinuous;
    gv.layer.borderWidth = 0.5;
    gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
    gv.clipsToBounds = YES;
    gv.userInteractionEnabled = NO;
    [b addSubview:gv];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
    [b setImage:[UIImage systemImageNamed:sym withConfiguration:cfg] forState:UIControlStateNormal];
    b.tintColor = [UIColor labelColor];
    if (b.imageView) [b bringSubviewToFront:b.imageView];
    return b;
}
static UINavigationController *ReuseSearchFindNav(UIViewController *vc) {
    if (!vc) return nil;
    if ([vc isKindOfClass:[UINavigationController class]]) return (UINavigationController *)vc;
    for (UIViewController *ch in vc.childViewControllers) {
        if ([ch isKindOfClass:[UINavigationController class]]) return (UINavigationController *)ch;
        for (UIViewController *g2 in ch.childViewControllers) if ([g2 isKindOfClass:[UINavigationController class]]) return (UINavigationController *)g2;
    }
    return nil;
}
// 当前在面板里显示的功能子页（搜索页自己导航里推进来的那种）
static UIViewController *ReuseSearchPushedSub(UIViewController *vc) {
    UINavigationController *nav = ReuseSearchFindNav(vc);
    if (nav && gReuseSearchRootCount > 0 && nav.viewControllers.count > gReuseSearchRootCount) return nav.topViewController;
    return nil;
}
static void ReuseSearchTreeDump(UIView *root, NSString *name) {
    if (!root) return;
    NSMutableString *ms = [NSMutableString stringWithFormat:@"search sub page tree %@:", name];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int n = 0, gd = 0;
    while (st.count && n < 45 && gd++ < 2000) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (d < 7) for (UIView *sv in [x.subviews reverseObjectEnumerator]) [st addObject:@[sv, @(d + 1)]];
        if (x.hidden || x.bounds.size.width < 30 || x.bounds.size.height < 20) continue;
        if ([x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UIImageView class]]) continue;
        [ms appendFormat:@" %d:%@(%.0fx%.0f)", d, NSStringFromClass([x class]), x.bounds.size.width, x.bounds.size.height]; n++;
        if (ms.length > 1500) break;
    }
    // r20：每条最多 1500 字
    if (ms.length > 1500) [ms deleteCharactersInRange:NSMakeRange(1500, ms.length - 1500)];
    ReuseDiagLog(ms);
}
// 子页导航栏：底透明，微信自己的返回藏掉（用我们的 ‹），标题和右上角按钮保留
static void ReuseSearchSubNavStyle(UIViewController *top) {
    UINavigationItem *it = top.navigationItem;
    if (!it || objc_getAssociatedObject(top, &kReuseSearchSubNavKey)) return;
    objc_setAssociatedObject(top, &kReuseSearchSubNavKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithTransparentBackground];
    it.standardAppearance = ap; it.scrollEdgeAppearance = ap; it.compactAppearance = ap;
    it.hidesBackButton = YES;
    it.leftBarButtonItems = nil;
    UINavigationBar *nb = top.navigationController.navigationBar;
    [nb setBackgroundImage:[UIImage new] forBarMetrics:UIBarMetricsDefault];
    nb.shadowImage = [UIImage new];
    nb.backgroundColor = [UIColor clearColor];
    nb.barTintColor = nil;
}
// r15：格子行（日期圆一行 7 个、图片一行 3 张）：一行里 ≥3 个差不多大的方块/圆，同一高度。
// 这种行不垫玻璃行底（行底比微信的格子窄，左右两个会被切），方块自己处理。
static BOOL ReuseIsWhiteish(UIColor *c) {
    if (!c) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0, w = 0;
    if ([c getRed:&r green:&g blue:&b alpha:&a]) return a > 0.5 && r > 0.9 && g > 0.9 && b > 0.9;
    if ([c getWhite:&w alpha:&a]) return a > 0.5 && w > 0.9;
    return NO;
}
static NSArray *ReuseSearchGridCandidates(UIView *cell, CGFloat W) {
    NSMutableArray *sq = [NSMutableArray array];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[cell, @0]];
    int gd = 0;
    while (st.count && gd++ < 160) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.hidden || (x.tag >= 9431 && x.tag <= 9460)) continue;
        CGSize z = x.bounds.size;
        if (x != cell && ![x isKindOfClass:[UILabel class]] && z.width >= 24 && z.height >= 24 && z.width <= W * 0.4 && fabs(z.width - z.height) <= MAX(6, z.width * 0.15)) { [sq addObject:x]; continue; }
        if (d < 3) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return sq;
}
static NSArray *ReuseSearchGridSquares(UIView *cell, CGFloat W) {
    NSArray *sq = ReuseSearchGridCandidates(cell, W);
    if (sq.count < 3) return nil;
    // 同一尺寸、同一高度的至少 3 个
    NSMutableArray *best = nil;
    for (UIView *a in sq) {
        NSMutableArray *grp = [NSMutableArray array];
        CGRect ra = [a convertRect:a.bounds toView:cell];
        for (UIView *b in sq) {
            CGRect rb = [b convertRect:b.bounds toView:cell];
            if (fabs(rb.size.width - ra.size.width) < 4 && fabs(CGRectGetMidY(rb) - CGRectGetMidY(ra)) < 4) [grp addObject:b];
        }
        if (grp.count > best.count) best = grp;
    }
    return best.count >= 3 ? best : nil;
}
// r16：最后一行只有 1~2 个（图片页最后一张、日期页 29/30）：按这个列表已知的格子尺寸找
static NSArray *ReuseSearchGridSquaresSized(UIView *cell, CGFloat W, CGFloat size) {
    NSMutableArray *out = [NSMutableArray array];
    for (UIView *q in ReuseSearchGridCandidates(cell, W)) if (fabs(q.bounds.size.width - size) < 4) [out addObject:q];
    return out.count ? out : nil;
}
// r16：白色圆形底图（角上透明、靠上的地方是白的）。照片四角不透明，不会误判。
static BOOL ReuseImageLooksWhiteCircle(CGImageRef img) {
    if (!img) return NO;
    size_t w = CGImageGetWidth(img), h = CGImageGetHeight(img);
    if (w < 8 || h < 8) return NO;
    unsigned char px[4] = {0, 0, 0, 0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, 1, 1, 8, 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) return NO;
    BOOL ok = NO;
    // 角（左下 1,1）
    CGContextClearRect(ctx, CGRectMake(0, 0, 1, 1));
    CGContextDrawImage(ctx, CGRectMake(-1, -1, (CGFloat)w, (CGFloat)h), img);
    BOOL cornerClear = px[3] < 30;
    if (cornerClear) {
        px[0] = px[1] = px[2] = px[3] = 0;
        CGContextClearRect(ctx, CGRectMake(0, 0, 1, 1));
        CGContextDrawImage(ctx, CGRectMake(-(CGFloat)w * 0.5, -(CGFloat)h * 0.8, (CGFloat)w, (CGFloat)h), img);
        ok = px[3] > 200 && px[0] > 225 && px[1] > 225 && px[2] > 225;
    }
    CGContextRelease(ctx);
    return ok;
}
static char kReuseGridRefKey, kReuseCircleImgKey, kReuseCircleLogKey;
static void ReuseSearchGlassCircle(UIView *q) {
    CGFloat w = q.bounds.size.width;
    q.backgroundColor = ReuseSearchTileColor();
    q.layer.cornerRadius = w / 2.0;
    q.layer.cornerCurve = kCACornerCurveCircular;
    q.layer.borderWidth = 0.5;
    q.layer.borderColor = ReuseSearchTileBorder().CGColor;
    q.clipsToBounds = YES;
}
// 返回 YES = 这是白色圆底（已换成玻璃圆），不要再当缩略图处理
static BOOL ReuseSearchFixWhiteCircle(UIView *q) {
    CGFloat w = q.bounds.size.width;
    CGImageRef img = NULL; UIView *holder = nil; int kind = 0;
    if ([q isKindOfClass:[UIButton class]]) {
        UIImage *bi = [(UIButton *)q backgroundImageForState:UIControlStateNormal];
        if (bi.CGImage) { img = bi.CGImage; kind = 1; }
    } else if ([q isKindOfClass:[UIImageView class]] && ((UIImageView *)q).image.CGImage) { img = ((UIImageView *)q).image.CGImage; kind = 2; }
    if (!img) for (UIView *sv in q.subviews) {
        if ([sv isKindOfClass:[UIImageView class]] && !sv.hidden && sv.bounds.size.width >= w * 0.85 && ((UIImageView *)sv).image.CGImage) { img = ((UIImageView *)sv).image.CGImage; holder = sv; kind = 3; break; }
    }
    if (!img && q.layer.contents && CFGetTypeID((__bridge CFTypeRef)q.layer.contents) == CGImageGetTypeID()) { img = (__bridge CGImageRef)q.layer.contents; kind = 4; }
    if (!objc_getAssociatedObject(q, &kReuseCircleLogKey)) {
        objc_setAssociatedObject(q, &kReuseCircleLogKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static int nlog = 0;
        if (nlog++ < 4) ReuseDiagLog([NSString stringWithFormat:@"search grid circle cls=%@ w=%.0f r=%.1f kind=%d bg=%@ subs=%lu", NSStringFromClass([q class]), w, q.layer.cornerRadius, kind, q.backgroundColor, (unsigned long)q.subviews.count]);
    }
    if (!img) return NO;
    NSValue *seen = objc_getAssociatedObject(q, &kReuseCircleImgKey);
    BOOL white;
    if (seen && seen.pointerValue == img) white = NO;   // 这张图看过了，不是白圆
    else {
        white = ReuseImageLooksWhiteCircle(img);
        if (!white) objc_setAssociatedObject(q, &kReuseCircleImgKey, [NSValue valueWithPointer:img], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!white) return NO;
    if (kind == 1) [(UIButton *)q setBackgroundImage:nil forState:UIControlStateNormal];
    else if (kind == 2) ((UIImageView *)q).image = nil;
    else if (kind == 3) holder.hidden = YES;
    else if (kind == 4) q.layer.contents = nil;
    ReuseSearchGlassCircle(q);
    return YES;
}
static void ReuseSearchGridRowStyle(UIView *cell, UIView *contentView, NSArray *squares, UIView *root, NSArray *ref) {
    for (UIView *q in squares) {
        CGFloat w = q.bounds.size.width;
        BOOL circle = q.layer.cornerRadius >= w / 2.0 - 2;
        if (ReuseSearchFixWhiteCircle(q)) continue;
        if (circle) {
            // 日期圆：白色的换成浅玻璃，今天的绿色不动
            UIColor *bc = q.backgroundColor ?: (q.layer.backgroundColor ? [UIColor colorWithCGColor:q.layer.backgroundColor] : nil);
            if (ReuseIsWhiteish(bc)) ReuseSearchGlassCircle(q);
        } else if (q.layer.cornerRadius < 9.9) {
            // 缩略图：圆角（时长角标在里面，一起裁）
            q.layer.cornerRadius = 10;
            q.layer.cornerCurve = kCACornerCurveContinuous;
            q.clipsToBounds = YES;
        }
    }
    // r16：整行按「一整行」量出的左右边界映射到卡片内（左右各 10 点）。r15 是绕中心缩放，微信按 440 排的行放进 422 的卡片后整体偏左。
    // 同一个列表的每一行用同一个映射，最后只有 1~2 张的那行也一样对齐。
    if (!contentView || ref.count < 3) return;
    CGFloat cw = contentView.bounds.size.width;
    CGFloat L = [ref[1] doubleValue], R = [ref[2] doubleValue];
    CGAffineTransform t = CGAffineTransformIdentity;
    if (cw > 100 && R - L > 100) {
        // r17：放得下就整行居中（左右至少 10 点），放不下才按比例缩到左右各 10 点
        CGFloat sc = MIN(1.0, (cw - 20) / (R - L));
        CGFloat cx = cw / 2.0;
        CGFloat wantL = MAX(10, (cw - sc * (R - L)) / 2.0);
        CGFloat tx = wantL - cx - sc * (L - cx);
        if (sc < 0.999 || fabs(tx) > 0.5) t = CGAffineTransformMake(sc, 0, 0, sc, tx, 0);
    }
    if (!CGAffineTransformEqualToTransform(contentView.transform, t)) contentView.transform = t;
}
static UIView *ReuseCellContent(UIView *cl) {
    if ([cl isKindOfClass:[UITableViewCell class]]) return ((UITableViewCell *)cl).contentView;
    if ([cl isKindOfClass:[UICollectionViewCell class]]) return ((UICollectionViewCell *)cl).contentView;
    return nil;
}
// r16：一个列表里只要有一行是格子行（≥3 个同尺寸方块/圆），整个列表都不垫行底；记下一整行的左右边界给每行用
static NSArray *ReuseSearchGridRef(UIView *list, NSArray *cells, CGFloat W) {
    NSArray *ref = objc_getAssociatedObject(list, &kReuseGridRefKey);
    for (UIView *cl in cells) {
        UIView *cv = ReuseCellContent(cl);
        if (!cv || cl.bounds.size.height > 200) continue;
        NSArray *sq = ReuseSearchGridSquares(cv, W);
        if (!sq) continue;
        CGFloat L = 9999, R = -9999;
        for (UIView *q in sq) { CGRect r = [q convertRect:q.bounds toView:cv]; L = MIN(L, r.origin.x); R = MAX(R, CGRectGetMaxX(r)); }
        CGFloat size = [(UIView *)sq.firstObject bounds].size.width;
        if (!ref || sq.count > [ref[3] unsignedIntegerValue] || (sq.count == [ref[3] unsignedIntegerValue] && R - L > [ref[2] doubleValue] - [ref[1] doubleValue] + 1)) {
            ref = @[@(size), @(L), @(R), @(sq.count)];
            objc_setAssociatedObject(list, &kReuseGridRefKey, ref, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ReuseDiagLog([NSString stringWithFormat:@"search grid list %@ size=%.0f L=%.1f R=%.1f n=%lu cw=%.0f", NSStringFromClass([list class]), size, L, R, (unsigned long)sq.count, cv.bounds.size.width]);
        }
    }
    return ref;
}
// 格子列表里的一行：去行底、方块处理、按 ref 对齐。返回 YES = 已处理
static NSString *ReuseSearchGridSig(UIView *cl, NSArray *ref);
static char kReuseGridSigKey;
static BOOL ReuseSearchGridCell(UIView *cl, NSArray *ref, CGFloat W, UIView *root) {
    UIView *cv = ReuseCellContent(cl);
    if (!cv || !ref || cl.bounds.size.height > 200) return NO;
    // r17：同一个格子行（尺寸、对齐参数、第一张图都没变）只完整处理一次
    NSString *sig = ReuseSearchGridSig(cl, ref);
    if ([objc_getAssociatedObject(cl, &kReuseGridSigKey) isEqualToString:sig]) return YES;
    if ([cl isKindOfClass:[UITableViewCell class]]) {
        UITableViewCell *tc = (UITableViewCell *)cl;
        if (tc.backgroundView.tag == 9440) tc.backgroundView = nil;
        if (tc.selectedBackgroundView.tag == 9440) tc.selectedBackgroundView = nil;
    } else if ([cl isKindOfClass:[UICollectionViewCell class]]) {
        UICollectionViewCell *cc = (UICollectionViewCell *)cl;
        if (cc.backgroundView.tag == 9440) cc.backgroundView = nil;
    }
    cl.backgroundColor = [UIColor clearColor];
    cv.backgroundColor = [UIColor clearColor];
    NSArray *sq = ReuseSearchGridSquares(cv, W) ?: ReuseSearchGridSquaresSized(cv, W, [ref[0] doubleValue]);
    if (sq) ReuseSearchGridRowStyle(cl, cv, sq, root, ref);
    if (sq) objc_setAssociatedObject(cl, &kReuseGridSigKey, sig, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}
// ================= r17：行内容缩进、时间居中、格子居中 =================
// 记住微信自己给的 frame（orig）和我们改成的 frame（set）：当前 frame 还是我们改的 => 按 orig 重算；
// 微信重新布局过（当前 frame 不是我们改的）=> 当前的就是新的 orig。这样逐帧调用也不会越挪越远。
static char kReuseOrigFrameKey, kReuseSetFrameKey;
static CGRect ReuseOrigFrame(UIView *v) {
    NSValue *sv = objc_getAssociatedObject(v, &kReuseSetFrameKey);
    NSValue *ov = objc_getAssociatedObject(v, &kReuseOrigFrameKey);
    if (sv && ov && ReuseRectNear(v.frame, sv.CGRectValue)) return ov.CGRectValue;
    if (!sv && ov && ReuseRectNear(v.frame, ov.CGRectValue)) return v.frame;   // 没改过、也没变：不用再写
    objc_setAssociatedObject(v, &kReuseOrigFrameKey, [NSValue valueWithCGRect:v.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(v, &kReuseSetFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return v.frame;
}
static void ReuseSetFrameKeep(UIView *v, CGRect f) {
    ReuseSetFrameIfNeeded(v, f);
    objc_setAssociatedObject(v, &kReuseSetFrameKey, [NSValue valueWithCGRect:v.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// r25：ReuseLooksLikeTimeText 删掉（时间标签不再挪）；r27：ReuseSearchRowSignificant 随 stable 诊断一起删掉
// r17：玻璃行里的内容离行胶囊左右边至少 14 点；右侧时间标签竖直对齐行中线
// r25：设备上文字在不同行偏 0 / 1 / 2 倍的 14 点（微信重排时按已经挪过的邻居 frame 算，ReuseOrigFrame 把挪过的当成新原值，复用 / 重排后再挪一次）。
// 改为：不再挪微信的任何子视图、不动内容层；以前挪过的（记着 kReuseSetFrameKey / kReuseOrigFrameKey）当前还是我们写的那个 frame 就换回原 frame，
// 记号全部清掉。内容由微信自己排，我们只有 9440 行玻璃（backgroundView，单元格 bounds 左右各缩 10）。不加位移（shift=0）。
// 返回换回的个数（moved）。
static char kReuseRowRestoredKey;
static NSUInteger ReuseSearchRowRestore(UIView *cl) {
    UIView *cv = ReuseCellContent(cl);
    if (!cv || objc_getAssociatedObject(cl, &kReuseRowRestoredKey)) return 0;   // 每个单元格只换回一次（以后不再写，复用也不会再有记号）
    objc_setAssociatedObject(cl, &kReuseRowRestoredKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSUInteger moved = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[cv, @0]];
    int gd = 0;
    while (st.count && gd++ < 160) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != cv && !(x.tag >= 9431 && x.tag <= 9474)) {
            NSValue *sv = objc_getAssociatedObject(x, &kReuseSetFrameKey), *ov = objc_getAssociatedObject(x, &kReuseOrigFrameKey);
            if (sv || ov) {
                if (sv && ov && ReuseRectNear(x.frame, sv.CGRectValue) && !ReuseRectNear(x.frame, ov.CGRectValue)) { x.frame = ov.CGRectValue; moved++; }
                objc_setAssociatedObject(x, &kReuseSetFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                objc_setAssociatedObject(x, &kReuseOrigFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        if (d < 4) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
    }
    if (moved) [cl setNeedsLayout];
    return moved;
}
// ================= r26：面板列表行内容右移 14、时间左移 14 并竖直居中（幂等）=================
// 每个子视图记两样：微信自己给的 base（kReuseRowBaseKey）和我们写的 set（kReuseRowSetKey）。
// 当前 frame == set → 微信这次没动它，base 照用；否则当前 frame 就是微信新给的 base。永远写 base + 偏移，不在当前 frame 上加。
// 挂在单元格 / 行内容视图（如 ChatRoomMemMsgListItemView）各自类的 layoutSubviews 之后（运行时，按真实类），%orig 之后立刻算。
// 不动 contentView 的 frame / 宽度。不在面板列表（没有 9440 行玻璃）时把写过的换回 base、记号清掉。
static char kReuseRowBaseKey, kReuseRowSetKey, kReuseRowAppliedKey;
static const CGFloat kReuseRowShift = 14;
static NSMutableSet *gReuseRowLayoutHooked = nil;
static NSMutableDictionary *gReuseRowLogCount = nil;
static int gReuseRowLogTotal = 0;
static BOOL ReuseRowLooksLikeTime(NSString *t) {
    if (!t.length || t.length > 12) return NO;
    for (NSString *k in @[@"昨天", @"前天", @"星期", @"周", @"刚刚", @"分钟", @"小时", @"天前", @"年", @"月", @":", @"/", @"-"]) if ([t containsString:k]) return YES;
    return NO;
}
static BOOL ReuseRowSkipView(UIView *x) {
    return x.hidden || x.alpha <= 0.01 || x.bounds.size.width <= 0.5 || x.bounds.size.height <= 0.5 || !CGAffineTransformIsIdentity(x.transform) || (x.tag >= 9431 && x.tag <= 9480);
}
// base：当前 frame 是我们写的就用记下的 base，否则当前就是 base（*reuse = YES 表示沿用）
static CGRect ReuseRowBaseFrame(UIView *x, BOOL *reuse) {
    NSValue *sv = objc_getAssociatedObject(x, &kReuseRowSetKey), *bv = objc_getAssociatedObject(x, &kReuseRowBaseKey);
    if (sv && bv && ReuseRectNear(x.frame, sv.CGRectValue)) { if (reuse) *reuse = YES; return bv.CGRectValue; }
    if (reuse) *reuse = NO;
    objc_setAssociatedObject(x, &kReuseRowBaseKey, [NSValue valueWithCGRect:x.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(x, &kReuseRowSetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return x.frame;
}
static void ReuseRowSetFrame(UIView *x, CGRect n) {
    if (!ReuseRectNear(x.frame, n)) x.frame = n;
    objc_setAssociatedObject(x, &kReuseRowSetKey, [NSValue valueWithCGRect:x.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static UILabel *ReuseRowTimeLabelIn(UIView *x, int depth) {
    for (UIView *c in x.subviews) {
        if (ReuseRowSkipView(c)) continue;
        if ([c isKindOfClass:[UILabel class]] && ReuseRowLooksLikeTime(((UILabel *)c).text)) return (UILabel *)c;
        if (depth > 0 && ![c isKindOfClass:[UILabel class]]) { UILabel *l = ReuseRowTimeLabelIn(c, depth - 1); if (l) return l; }
    }
    return nil;
}
static UIView *ReuseRowOwnerCell(UIView *v) {
    UIView *x = v;
    for (int i = 0; x && i < 5; i++, x = x.superview) if ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UICollectionViewCell class]]) return x;
    return nil;
}
static BOOL ReuseRowCellHasGlass(UIView *cl) {
    if ([cl isKindOfClass:[UITableViewCell class]]) return ((UITableViewCell *)cl).backgroundView.tag == 9440;
    if ([cl isKindOfClass:[UICollectionViewCell class]]) return ((UICollectionViewCell *)cl).backgroundView.tag == 9440;
    return NO;
}
// 行内容的排版容器：内容层；只有一个整宽子视图（不是文字 / 图片）时往里走，最多 2 层
static UIView *ReuseRowBaseView(UIView *cl) {
    UIView *base = ReuseCellContent(cl);
    for (int lv = 0; base && lv < 2; lv++) {
        UIView *only = nil; NSUInteger n = 0;
        for (UIView *x in base.subviews) if (!ReuseRowSkipView(x)) { n++; only = x; }
        if (n == 1 && only.subviews.count && only.bounds.size.width >= base.bounds.size.width * 0.9 && ![only isKindOfClass:[UILabel class]] && ![only isKindOfClass:[UIImageView class]]) base = only;
        else break;
    }
    return base;
}
// 写过的换回 base，记号清掉（行不在面板列表了 / 行玻璃被拿掉）
static NSUInteger ReuseRowOffsetRestore(UIView *root) {
    if (!root) return 0;
    NSUInteger n = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        NSValue *sv = objc_getAssociatedObject(x, &kReuseRowSetKey), *bv = objc_getAssociatedObject(x, &kReuseRowBaseKey);
        if (sv || bv) {
            if (sv && bv && ReuseRectNear(x.frame, sv.CGRectValue)) { x.frame = bv.CGRectValue; n++; }
            objc_setAssociatedObject(x, &kReuseRowSetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(x, &kReuseRowBaseKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (d < 5) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
    }
    objc_setAssociatedObject(root, &kReuseRowAppliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return n;
}
// base 容器里每个直接子视图：时间（右半边、≤40% 宽的时间文字，或只装着时间文字的右侧小容器）x − 14、竖直对齐行中线；其他 x + 14
static void ReuseRowOffsetApplyBase(UIView *cl, UIView *base) {
    if (!cl || !base || base.bounds.size.width < 120 || base.bounds.size.height < 24) return;
    CGFloat w = base.bounds.size.width;
    CGFloat midY = [cl convertPoint:CGPointMake(0, CGRectGetMidY(cl.bounds)) toView:base].y;
    CGRect capR = [cl convertRect:CGRectInset(cl.bounds, 10, 3) toView:base];
    NSMutableArray *subs = [NSMutableArray array], *bases = [NSMutableArray array], *kinds = [NSMutableArray array];
    NSUInteger reuseN = 0;
    CGFloat timeMinX = 9999;
    for (UIView *x in base.subviews) {
        if (ReuseRowSkipView(x)) continue;
        BOOL ru = NO;
        CGRect b = ReuseRowBaseFrame(x, &ru);
        if (b.size.width >= w - 2 && b.origin.x <= 1) continue;   // 整行宽的底 / 线不是内容
        if (ru) reuseN++;
        int kind = 0;   // 0 内容 1 时间文字 2 时间小容器 3 右侧其他
        BOOL right = b.origin.x >= w * 0.5 && b.size.width <= w * 0.4;
        if (right && [x isKindOfClass:[UILabel class]] && ReuseRowLooksLikeTime(((UILabel *)x).text)) kind = 1;
        else if (right && ![x isKindOfClass:[UILabel class]] && ![x isKindOfClass:[UIControl class]] && ReuseRowTimeLabelIn(x, 1)) kind = 2;
        if (!kind && b.origin.x >= w * 0.5 && b.size.width <= w * 0.45) kind = 3;   // 右侧别的小东西（链接缩略图等）：也往里收 14，不贴行玻璃右边
        if (kind == 1 || kind == 2) timeMinX = MIN(timeMinX, b.origin.x - kReuseRowShift);
        [subs addObject:x]; [bases addObject:[NSValue valueWithCGRect:b]]; [kinds addObject:@(kind)];
    }
    if (!subs.count) return;
    CGRect firstBase = CGRectNull, firstSet = CGRectNull;
    for (NSUInteger i = 0; i < subs.count; i++) {
        UIView *x = subs[i];
        CGRect b = [bases[i] CGRectValue], n = b;
        int kind = [kinds[i] intValue];
        if (kind == 3) {
            n.origin.x = b.origin.x - kReuseRowShift;
        } else if (kind) {
            n.origin.x = b.origin.x - kReuseRowShift;
            n.origin.y = round((midY - b.size.height / 2.0) * 2) / 2.0;
        } else {
            n.origin.x = b.origin.x + kReuseRowShift;
            if ([x isKindOfClass:[UILabel class]]) {
                CGFloat lim = CGRectGetMaxX(capR) - kReuseRowShift;
                if (timeMinX < 9999 && CGRectGetMaxX(b) <= timeMinX + kReuseRowShift + 1) lim = MIN(lim, timeMinX - 6);
                if (CGRectGetMaxX(n) > lim) n.size.width = MAX(8, lim - n.origin.x);
            } else {
                // 内容里的容器：它里面的时间文字净左移 14（容器本身右移了 14，所以局部 −28），竖直对齐行中线
                UILabel *tl = (CGRectGetMaxX(b) > w * 0.6) ? ReuseRowTimeLabelIn(x, 1) : nil;
                if (tl && tl.superview == x) {
                    CGRect tb = ReuseRowBaseFrame(tl, NULL), tn = tb;
                    CGRect tInBase = CGRectOffset(tb, b.origin.x, b.origin.y);
                    if (tInBase.origin.x >= w * 0.5) {
                        tn.origin.x = tb.origin.x - 2 * kReuseRowShift;
                        tn.origin.y = round((midY - n.origin.y - tb.size.height / 2.0) * 2) / 2.0;
                        ReuseRowSetFrame(tl, tn);
                    }
                }
            }
        }
        ReuseRowSetFrame(x, n);
        if (CGRectIsNull(firstBase)) { firstBase = b; firstSet = n; }
    }
    objc_setAssociatedObject(cl, &kReuseRowAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // 诊断（节流）：每种 base 类最多 3 条，总共最多 30 条
    if (gReuseRowLogTotal < 6) {   // r27：共 6 条
        NSString *cn = NSStringFromClass(object_getClass(base));
        if (!gReuseRowLogCount) gReuseRowLogCount = [NSMutableDictionary dictionary];
        int c = [gReuseRowLogCount[cn] intValue];
        if (c < 3) {
            gReuseRowLogCount[cn] = @(c + 1);
            gReuseRowLogTotal++;
            ReuseDiagLog([NSString stringWithFormat:@"search row inset applied cls=%@ cell=%@ base=%@ set=%@ reuse=%lu/%lu time=%d midY=%.1f", cn, NSStringFromClass(object_getClass(cl)),
                NSStringFromCGRect(firstBase), NSStringFromCGRect(firstSet), (unsigned long)reuseN, (unsigned long)subs.count, timeMinX < 9999 ? 1 : 0, midY]);
        }
    }
}
static void ReuseRowOffsetInstall(Class cls);
static BOOL ReuseSearchAnyPanelUp(void);   // r26：定义在 gReuseSearchNavSub 后面
// layoutSubviews 之后：v 是单元格或行内容视图
static void ReuseRowOffsetAfterLayout(UIView *v) {
    if (!ReuseSearchAnyPanelUp() && !objc_getAssociatedObject(v, &kReuseRowAppliedKey)) return;
    UIView *cl = ReuseRowOwnerCell(v);
    if (!cl) return;
    BOOL on = ReuseSearchPanelEnabled() && cl.window && ReuseRowCellHasGlass(cl);
    if (!on) {
        if (objc_getAssociatedObject(cl, &kReuseRowAppliedKey)) ReuseRowOffsetRestore(cl);
        return;
    }
    UIView *base = (v == cl) ? ReuseRowBaseView(cl) : v;
    if (v != cl) {   // 行内容视图自己布局：只在它就是这一行的 base 时排
        if (ReuseRowBaseView(cl) != v) return;
    }
    @try { ReuseRowOffsetApplyBase(cl, base); } @catch (__unused NSException *e) {}
}
static BOOL ReuseRowClassIsSystem(Class cls) {
    NSString *n = NSStringFromClass(cls);
    return [n hasPrefix:@"UI"] || [n hasPrefix:@"_UI"] || [n hasPrefix:@"NSKVONotifying_"];
}
static void ReuseRowOffsetInstall(Class cls) {
    while (cls && [NSStringFromClass(cls) hasPrefix:@"NSKVONotifying_"]) cls = class_getSuperclass(cls);
    if (!cls || ReuseRowClassIsSystem(cls)) return;
    // r27：不给通用基类 / 控件 / 输入栏相关的类加 layoutSubviews 补丁：输入栏（MMInputToolView）或输入框的父类（如 MMUIView）、
    // UIControl 子类（MMUIButton 等「+」按钮类）、类名含 InputTool / GrowTextView / Button 的。只给单元格类和行内容专用类加。
    {
        Class itc = NSClassFromString(@"MMInputToolView"), gtc = NSClassFromString(@"MMGrowTextView");
        NSString *cn0 = NSStringFromClass(cls);
        BOOL bad = (itc && [itc isSubclassOfClass:cls]) || (gtc && [gtc isSubclassOfClass:cls]) || [cls isSubclassOfClass:[UIControl class]] ||
                   [cn0 containsString:@"InputTool"] || [cn0 containsString:@"GrowTextView"] || [cn0 containsString:@"Button"];
        if (bad) {
            static int nSkip = 0;
            if (nSkip < 4) { nSkip++; ReuseDiagLog([NSString stringWithFormat:@"search row layout hook skip cls=%@ (base/control)", cn0]); }
            return;
        }
    }
    NSString *ck = NSStringFromClass(cls);
    if (!gReuseRowLayoutHooked) gReuseRowLayoutHooked = [NSMutableSet set];
    if ([gReuseRowLayoutHooked containsObject:ck]) return;
    [gReuseRowLayoutHooked addObject:ck];
    SEL sel = @selector(layoutSubviews);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *types = method_getTypeEncoding(m);
    Class sup = class_getSuperclass(cls);
    __block IMP orig = NULL;
    IMP superImp = sup ? class_getMethodImplementation(sup, sel) : NULL;
    IMP nimp = imp_implementationWithBlock(^(UIView *me) {
        IMP o = orig ?: superImp;
        if (o) ((void (*)(id, SEL))o)(me, sel);
        ReuseRowOffsetAfterLayout(me);
    });
    if (class_addMethod(cls, sel, nimp, types)) orig = superImp;
    else orig = method_setImplementation(class_getInstanceMethod(cls, sel), nimp);
    ReuseDiagLog([NSString stringWithFormat:@"search row layout hook cls=%@", ck]);
}
// 面板列表行（已垫 9440）：装好单元格类、行内容类的 layoutSubviews 钩子，并立刻排一次
static void ReuseRowOffsetEnsure(UIView *cl) {
    if (!cl || !ReuseRowCellHasGlass(cl)) return;
    ReuseRowOffsetInstall(object_getClass(cl));
    UIView *base = ReuseRowBaseView(cl);
    if (base && base != ReuseCellContent(cl)) ReuseRowOffsetInstall(object_getClass(base));
    ReuseRowOffsetAfterLayout(cl);
}
static void ReuseSearchRowInset(UIView *cl) {
    ReuseSearchRowRestore(cl);
    @try { ReuseRowOffsetEnsure(cl); } @catch (__unused NSException *e) {}   // r26：base + 偏移（14）
    // r27：r25 的 `search result cell layout stable shift=0` 诊断删掉（r26 起有偏移，这行说的不对）
}
// r17：集合视图格子（图片与视频…）：按真实格子跨度用 contentInset 居中，左右至少 10 点；只在真变了时写
static void ReuseSearchGridCenter(UICollectionView *cv, NSArray *small, UIView *root) {
    if (small.count < 3 || cv.bounds.size.width < 120) return;
    if ([cv.collectionViewLayout isKindOfClass:[UICollectionViewFlowLayout class]] && ((UICollectionViewFlowLayout *)cv.collectionViewLayout).scrollDirection == UICollectionViewScrollDirectionHorizontal) return;
    if (cv.contentSize.width > cv.bounds.size.width + 1) return;   // 横向滚动的（胶囊条）不动
    CGFloat minX = 9999, maxX = -9999;
    for (UICollectionViewCell *c in small) { minX = MIN(minX, c.frame.origin.x); maxX = MAX(maxX, CGRectGetMaxX(c.frame)); }
    if (maxX - minX < 60) return;
    UIEdgeInsets ins = cv.contentInset;
    CGFloat adjL = cv.adjustedContentInset.left;
    CGFloat bw = cv.bounds.size.width;
    // r18：按「集合视图和卡片可见区域的交集」量左右留边（不是 cv.bounds，集合视图可能比卡片宽）
    CGRect vr = cv.bounds;
    if (root) {
        CGRect rr = CGRectIntersection(cv.bounds, [root convertRect:root.bounds toView:cv]);
        if (!CGRectIsNull(rr) && rr.size.width >= 100) vr = rr;
    }
    CGFloat visL = minX - vr.origin.x, visR = CGRectGetMaxX(vr) - maxX;
    CGFloat delta = (visR - visL) / 2.0;
    UIEdgeInsets want = ins;
    want.left += delta; want.right -= delta;
    CGFloat m = (visL + visR) / 2.0;
    if (m < 10) { want.left += 10 - m; want.right += 10 - m; }   // 只会加宽留边，不会来回跳
    if (fabs(want.left - ins.left) < 0.5 && fabs(want.right - ins.right) < 0.5) return;
    BOOL atLeft = fabs(cv.contentOffset.x + adjL) < 1;
    cv.contentInset = want;
    if (atLeft) cv.contentOffset = CGPointMake(-cv.adjustedContentInset.left, cv.contentOffset.y);
    static int nlog = 0;
    if (nlog++ < 6) ReuseDiagLog([NSString stringWithFormat:@"search grid center %@ span=%.0f..%.0f bw=%.0f inset %.1f/%.1f -> %.1f/%.1f", NSStringFromClass([cv class]), minX, maxX, bw, ins.left, ins.right, want.left, want.right]);
}
// r18：「图片与视频」不是集合视图：MMTableView -> MMTableViewCell(424) -> 内容层(441，比行还宽) -> IntelligenGridImageView(424) -> 缩略图。
// 量出缩略图的左右跨度，按卡片里看得见的宽度把整块格子平移到左右留边一样（至少 10 点）；内容层比行宽时收回行宽；缩略图 10 点圆角。
// 只在变了时写，每行记签名（行复用后重新算）。返回 YES = 是这种格子行，已处理。
static char kReuseGridRowSigKey;
static UIView *ReuseSearchFindGridImageView(UIView *cv) {
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[cv, @0]];
    int gd = 0;
    UIView *fallback = nil;
    while (st.count && gd++ < 80) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x != cv && [NSStringFromClass([x class]) containsString:@"GridImageView"]) return x;
        if (x != cv && !fallback && x.subviews.count >= 2 && x.bounds.size.width >= cv.bounds.size.width * 0.6) {
            // 兜底：一个子视图里有 ≥2 个同尺寸的图片方块
            NSUInteger same = 0; CGSize z0 = CGSizeZero;
            for (UIView *t in x.subviews) {
                BOOL img = [t isKindOfClass:[UIImageView class]] || [t isKindOfClass:[UIButton class]] || t.layer.contents != nil || t.subviews.count;
                CGSize z = t.bounds.size;
                if (!img || t.hidden || z.width < 60 || fabs(z.width - z.height) > MAX(6, z.width * 0.15)) continue;
                if (!same) { z0 = z; same = 1; } else if (fabs(z.width - z0.width) < 2) same++;
            }
            if (same >= 2) fallback = x;
        }
        if (d < 2) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return fallback;
}
// r20：设备诊断 r19：原生缩略图跨度 2..422（格子 424 宽）、每行 delta=+6 不缩放 -> 整块右移、第三列被裁。
// 改为：不再单独平移、不写 frame。整行（≥3 张）跨度 fullW 缩放进可见宽度，左右各留 10 点：s = (visW − 20) / fullW（最多 1），
// 用 CGAffineTransform 加在 IntelligenGridImageView 上（绕中心缩放 + 平移，让跨度在可见范围居中）；不满一行的最后一行用同一个 s 和同一个左边。
// 触摸照常（hitTest 走变换）。r19 写过的 frame 先恢复成记下的原 frame。只在变换变了时写。
static char kReuseGridFitKey, kReuseGridLogKey, kReuseGridBoundsKey;
static int ReuseSearchGridLogTake(id holder, int idx) {
    // 每次打开（每个列表/根视图一份）各诊断最多 3 条：idx 0 = row center，1 = fit
    if (!holder) return 0;
    NSMutableArray *a = objc_getAssociatedObject(holder, &kReuseGridLogKey);
    if (!a) { a = [NSMutableArray arrayWithObjects:@0, @0, nil]; objc_setAssociatedObject(holder, &kReuseGridLogKey, a, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    int n = [a[idx] intValue];
    if (n >= 3) return 0;
    a[idx] = @(n + 1);
    return 1;
}
static BOOL ReuseSearchGridViewRow(UITableViewCell *cl, UIView *root) {
    UIView *cv = cl.contentView;
    if (!cv || !root || cl.bounds.size.height > 400 || cl.bounds.size.height < 24) return NO;
    UIView *gv = ReuseSearchFindGridImageView(cv);
    if (!gv || !gv.superview) return NO;
    NSMutableArray *tiles = [NSMutableArray array];
    for (UIView *t in gv.subviews) {
        CGSize z = t.bounds.size;
        if (t.hidden || t.alpha < 0.01 || z.width < 24 || z.width > gv.bounds.size.width * 0.5 || fabs(z.width - z.height) > MAX(6, z.width * 0.15)) continue;
        [tiles addObject:t];
    }
    if (!tiles.count) return NO;
    // 内容层的变换（r17 加过）撤掉
    if (!CGAffineTransformIsIdentity(cv.transform)) cv.transform = CGAffineTransformIdentity;
    // r19 写过格子视图的 frame：先去掉变换、恢复记下的原 frame，清掉记录（以后不再写 frame）
    NSValue *setV = objc_getAssociatedObject(gv, &kReuseSetFrameKey);
    NSValue *origV = objc_getAssociatedObject(gv, &kReuseOrigFrameKey);
    if (setV && origV) {
        if (!CGAffineTransformIsIdentity(gv.transform)) gv.transform = CGAffineTransformIdentity;
        if (ReuseRectNear(gv.frame, setV.CGRectValue) && !ReuseRectNear(gv.frame, origV.CGRectValue)) gv.frame = origV.CGRectValue;
        objc_setAssociatedObject(gv, &kReuseSetFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(gv, &kReuseOrigFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // 微信在有变换时重设 frame 会把 bounds 放大（frame = 变换后的外框）：记下没变换时的 bounds 尺寸，变了就先撤变换、恢复 bounds 尺寸（不写 frame）
    NSValue *nb = objc_getAssociatedObject(gv, &kReuseGridBoundsKey);
    if (CGAffineTransformIsIdentity(gv.transform)) {
        if (!nb || !CGSizeEqualToSize(nb.CGSizeValue, gv.bounds.size)) objc_setAssociatedObject(gv, &kReuseGridBoundsKey, [NSValue valueWithCGSize:gv.bounds.size], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (nb && (fabs(nb.CGSizeValue.width - gv.bounds.size.width) > 0.5 || fabs(nb.CGSizeValue.height - gv.bounds.size.height) > 0.5)) {
        gv.transform = CGAffineTransformIdentity;
        CGRect bb = gv.bounds; bb.size = nb.CGSizeValue; gv.bounds = bb;
    }
    // 卡片可见范围（根视图坐标）：根视图和卡片内容层（tag 9456）的交集
    CGRect vis = root.bounds;
    for (UIView *x = root; x; x = x.superview) {
        if (x.tag == 9456) { CGRect k = CGRectIntersection(root.bounds, [x convertRect:x.bounds toView:root]); if (!CGRectIsNull(k) && k.size.width >= 100) vis = k; break; }
    }
    UITableView *tv = nil;
    for (UIView *x = cl.superview; x && !tv; x = x.superview) if ([x isKindOfClass:[UITableView class]]) tv = (UITableView *)x;
    id logHolder = tv ?: (id)root;
    // 原生跨度（格子视图自己的坐标，不受它的变换影响）
    CGFloat L0 = 9999, R0 = -9999;
    for (UIView *t in tiles) { L0 = MIN(L0, t.frame.origin.x); R0 = MAX(R0, CGRectGetMaxX(t.frame)); }
    CGFloat gw = gv.bounds.size.width;
    CGFloat fullW;
    NSNumber *stored = tv ? objc_getAssociatedObject(tv, &kReuseGridFitKey) : nil;
    if (tiles.count >= 3) {
        fullW = R0 - L0;
        if (tv && (!stored || fabs(stored.doubleValue - fullW) > 0.5)) objc_setAssociatedObject(tv, &kReuseGridFitKey, @(fullW), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (stored) {
        fullW = stored.doubleValue;          // 最后一行：用整行的跨度
    } else {
        fullW = gw - 2 * L0;                 // 还没见过整行：按原生左右对称估
    }
    if (fullW < 40) return YES;
    NSString *sig = [NSString stringWithFormat:@"%.0fx%.0f|%@|%@|%@|%lu|%.1f|%.1f|%.1f|%.1f|%p", cl.bounds.size.width, cl.bounds.size.height, NSStringFromCGRect(cv.frame),
                     NSStringFromCGRect(gv.frame), NSStringFromCGAffineTransform(gv.transform), (unsigned long)tiles.count, vis.origin.x, vis.size.width, fullW, L0,
                     (__bridge const void *)[(UIView *)tiles.firstObject layer].contents];
    if ([objc_getAssociatedObject(cl, &kReuseGridRowSigKey) isEqualToString:sig]) return YES;
    // 行底不垫玻璃
    if (cl.backgroundView.tag == 9440) cl.backgroundView = nil;
    if (cl.selectedBackgroundView.tag == 9440) cl.selectedBackgroundView = nil;
    cl.backgroundColor = [UIColor clearColor];
    cv.backgroundColor = [UIColor clearColor];
    for (UIView *t in tiles) if (t.layer.cornerRadius < 9.9) { t.layer.cornerRadius = 10; t.layer.cornerCurve = kCACornerCurveContinuous; t.clipsToBounds = YES; }
    CGFloat sc = (vis.size.width - 20) / fullW;
    if (sc > 1) sc = 1;
    if (sc < 0.5) sc = 0.5;
    // 目标左边（根视图坐标）：整行跨度缩放后在可见范围居中；最后一行同一个左边
    CGFloat targetL = CGRectGetMidX(vis) - sc * fullW / 2.0;
    // 格子视图中心（不含变换）在根视图里的位置；变换绕中心：x = c + s·(p − midX) + tx
    CGPoint c = [gv.superview convertPoint:gv.center toView:root];
    CGFloat tx = targetL - c.x - sc * (L0 - CGRectGetMidX(gv.bounds));
    if (fabs(tx) < 0.25) tx = 0;
    CGAffineTransform want = CGAffineTransformMake(sc, 0, 0, sc, tx, 0);
    CGAffineTransform cur = gv.transform;
    BOOL changed = fabs(cur.a - want.a) > 0.001 || fabs(cur.d - want.d) > 0.001 || fabs(cur.b) > 0.001 || fabs(cur.c) > 0.001 || fabs(cur.tx - want.tx) > 0.25 || fabs(cur.ty) > 0.25;
    if (changed) gv.transform = want;
    objc_setAssociatedObject(cl, &kReuseGridRowSigKey, [NSString stringWithFormat:@"%.0fx%.0f|%@|%@|%@|%lu|%.1f|%.1f|%.1f|%.1f|%p", cl.bounds.size.width, cl.bounds.size.height, NSStringFromCGRect(cv.frame),
                     NSStringFromCGRect(gv.frame), NSStringFromCGAffineTransform(gv.transform), (unsigned long)tiles.count, vis.origin.x, vis.size.width, fullW, L0,
                     (__bridge const void *)[(UIView *)tiles.firstObject layer].contents], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (ReuseSearchGridLogTake(logHolder, 0))
        ReuseDiagLog([NSString stringWithFormat:@"search grid row center span=%.1f..%.1f n=%lu vis=%.0f..%.0f cv=%@ gv=%@ fullW=%.1f", L0, R0, (unsigned long)tiles.count, vis.origin.x, CGRectGetMaxX(vis), NSStringFromCGRect(cv.frame), NSStringFromCGRect(gv.frame), fullW]);
    if (changed && ReuseSearchGridLogTake(logHolder, 1))
        ReuseDiagLog([NSString stringWithFormat:@"search grid fit s=%.3f tx=%.1f span=%@", sc, tx, [NSString stringWithFormat:@"%.1f..%.1f n=%lu L=%.1f vis=%.0f..%.0f", L0, R0, (unsigned long)tiles.count, targetL, vis.origin.x, CGRectGetMaxX(vis)]]);
    return YES;
}
// r17：每个格子行只完整处理一次（记签名：尺寸 + 列表对齐参数 + 第一张图），之后跳过
static NSString *ReuseSearchGridSig(UIView *cl, NSArray *ref) {
    UIView *cv = ReuseCellContent(cl);
    NSMutableString *ms = [NSMutableString stringWithFormat:@"%.0fx%.0f|%.1f|%.1f|%lu", cl.bounds.size.width, cl.bounds.size.height, [ref[1] doubleValue], [ref[2] doubleValue], (unsigned long)cv.subviews.count];
    NSMutableArray *st = [NSMutableArray array];
    if (cv) [st addObject:@[cv, @0]];
    int gd = 0, ni = 0, nt = 0;
    while (st.count && gd++ < 60) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (ni < 3) {
            UIImage *im = nil;
            if ([x isKindOfClass:[UIImageView class]]) im = ((UIImageView *)x).image;
            else if ([x isKindOfClass:[UIButton class]]) im = [(UIButton *)x backgroundImageForState:UIControlStateNormal] ?: [(UIButton *)x imageForState:UIControlStateNormal];
            if (im) { [ms appendFormat:@"|%p", (__bridge const void *)im]; ni++; }
        }
        if (nt < 3) {
            NSString *t = [x isKindOfClass:[UILabel class]] ? ((UILabel *)x).text : ([x isKindOfClass:[UIButton class]] ? [(UIButton *)x titleForState:UIControlStateNormal] : nil);
            if (t.length) { [ms appendFormat:@"|%@", t]; nt++; }
        }
        if (d < 3) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return ms;
}
// r24：表格的一行（原来写在 ReuseSearchSheetRows 循环里）：格子行 / 大格 / 已垫过 → 返回 0；这次新垫上行玻璃 → 返回 1
static int ReuseSearchRowsTableCell(UITableViewCell *cl, NSArray *ref, CGFloat W, UIView *root) {
    if (!cl || cl.bounds.size.height < 1 || cl.bounds.size.width < 1) return 0;
    if (ReuseSearchGridViewRow(cl, root)) return 0;   // r18：图片与视频（IntelligenGridImageView）
    // r16：格子列表整表不垫行底（2 个圆的 29/30 行、只有 1 张的最后一行都算）
    if (ReuseSearchGridCell(cl, ref, W, root)) return 0;
    if (cl.bounds.size.height > 160) {   // 整块的大格（主面板功能区）
        if (cl.backgroundView.tag == 9440) cl.backgroundView = nil;
        if (cl.selectedBackgroundView.tag == 9440) cl.selectedBackgroundView = nil;
        cl.backgroundColor = [UIColor clearColor];
        cl.contentView.backgroundColor = [UIColor clearColor];
        return 0;
    }
    if (cl.backgroundView.tag == 9440) { ReuseSearchRowInset(cl); return 0; }   // r17：已经垫过行底：只保持内容缩进
    UIView *bv = [[UIView alloc] initWithFrame:cl.bounds];
    bv.tag = 9440;
    bv.backgroundColor = [UIColor clearColor];
    UIView *t = [[UIView alloc] initWithFrame:CGRectInset(bv.bounds, 10, 3)];
    t.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    ReuseSearchTileLook(t, 14);
    [bv addSubview:t];
    cl.backgroundView = bv;
    cl.backgroundColor = [UIColor clearColor];
    cl.contentView.backgroundColor = [UIColor clearColor];
    UIView *sel = [[UIView alloc] initWithFrame:cl.bounds];
    UIView *st2 = [[UIView alloc] initWithFrame:CGRectInset(sel.bounds, 10, 3)];
    st2.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    st2.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.18];
    st2.layer.cornerRadius = 14; st2.layer.cornerCurve = kCACornerCurveContinuous;
    [sel addSubview:st2];
    sel.tag = 9440;
    cl.selectedBackgroundView = sel;
    ReuseSearchRowInset(cl);
    return 1;
}
// 列表行 -> 带间距的玻璃圆角块；小格子（缩略图）-> 圆角
static void ReuseSearchSheetRows(UIView *root) {
    if (!root) return;
    int lateFixed = 0;   // r24：主面板这一遍（兜底）还新垫了几行
    CGFloat W = root.bounds.size.width;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
    int guard = 0;
    while (stack.count && guard++ < 1500) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if (v.hidden || (v.tag >= 9431 && v.tag <= 9445)) continue;
        if ([v isKindOfClass:[UITableView class]]) {
            UITableView *tv = (UITableView *)v;
            if (tv.separatorStyle != UITableViewCellSeparatorStyleNone) tv.separatorStyle = UITableViewCellSeparatorStyleNone;
            NSArray *ref = ReuseSearchGridRef(tv, tv.visibleCells, W);
            for (UITableViewCell *cl in tv.visibleCells) lateFixed += ReuseSearchRowsTableCell(cl, ref, W, root);   // r24：单元格处理挪进函数（显示时同步做也用它）
        } else if ([v isKindOfClass:[UICollectionView class]]) {
            UICollectionView *cv = (UICollectionView *)v;
            NSMutableArray *wide = [NSMutableArray array];
            for (UICollectionViewCell *cl in cv.visibleCells) if (cl.bounds.size.width >= W * 0.8) [wide addObject:cl];
            NSArray *ref = ReuseSearchGridRef(cv, wide, W);
            NSMutableArray *small = [NSMutableArray array];
            for (UICollectionViewCell *cl in cv.visibleCells) {
                CGFloat w = cl.bounds.size.width;
                if (w < W * 0.5) {
                    [small addObject:cl];
                    // r17：缩略图 10 点圆角（原 8 点）
                    if (cl.contentView.layer.cornerRadius < 9.9) { cl.contentView.layer.cornerRadius = 10; cl.contentView.layer.cornerCurve = kCACornerCurveContinuous; cl.contentView.clipsToBounds = YES; }
                } else if (w >= W * 0.8) {
                    if (ReuseSearchGridCell(cl, ref, W, root)) continue;
                    if (cl.bounds.size.height > 160) {
                        if (cl.backgroundView.tag == 9440) cl.backgroundView = nil;
                        cl.backgroundColor = [UIColor clearColor];
                        cl.contentView.backgroundColor = [UIColor clearColor];
                        continue;
                    }
                    if (cl.backgroundView.tag == 9440) { ReuseSearchRowInset(cl); continue; }
                    UIView *bv = [[UIView alloc] initWithFrame:cl.bounds];
                    bv.tag = 9440;
                    UIView *t = [[UIView alloc] initWithFrame:CGRectInset(bv.bounds, 10, 3)];
                    t.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                    ReuseSearchTileLook(t, 14);
                    [bv addSubview:t];
                    cl.backgroundView = bv;
                    cl.backgroundColor = [UIColor clearColor];
                    cl.contentView.backgroundColor = [UIColor clearColor];
                    ReuseSearchRowInset(cl);
                }
            }
            ReuseSearchGridCenter(cv, small, root);
        } else if (v != root && v.bounds.size.height > 0 && v.bounds.size.height <= 1.01 && v.bounds.size.width >= W * 0.5 && ![v isKindOfClass:[UILabel class]]) {
            v.hidden = YES;   // r15：整行细线（星期标题下、分组之间）
            continue;
        }
        [stack addObjectsFromArray:v.subviews];
    }
    // r24：主面板的兜底遍历还要新垫的行数（显示时同步那条路漏掉的）
    if (lateFixed > 0 && gReuseSearchSheetVC.isViewLoaded && root == gReuseSearchSheetVC.view) {
        static int nLate = 0;
        if (nLate < 40) { nLate++; ReuseDiagLog([NSString stringWithFormat:@"search result late restyle n=%d", lateFixed]); }
    }
}
// 功能格子：微信原来的每一项保留（点击还是微信自己的），后面垫玻璃块、加图标、去掉竖线
static NSString *ReuseSearchGridSymbol(NSString *t) {
    static NSDictionary *m;
    static dispatch_once_t o;
    dispatch_once(&o, ^{
        m = @{ @"群成员": @"person.2", @"日期": @"calendar", @"图片与视频": @"photo.on.rectangle", @"图片及视频": @"photo.on.rectangle",
               @"文件": @"doc", @"链接": @"link", @"音乐与音频": @"music.note", @"音乐": @"music.note", @"交易": @"yensign.circle",
               @"小程序": @"square.grid.2x2", @"视频号": @"play.rectangle", @"名片": @"person.crop.rectangle", @"位置": @"mappin.and.ellipse",
               @"笔记": @"note.text", @"商品与小店": @"bag", @"礼物": @"gift", @"表情": @"face.smiling", @"聊天记录": @"bubble.left.and.bubble.right" };
    });
    return m[t] ?: @"magnifyingglass";
}
static char kReuseGridTileKey;
@interface ReuseSearchGridPress : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onPress:(UILongPressGestureRecognizer *)g;
@end
@implementation ReuseSearchGridPress
+ (instancetype)shared { static ReuseSearchGridPress *h; static dispatch_once_t o; dispatch_once(&o, ^{ h = [ReuseSearchGridPress new]; }); return h; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)a shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)b { return YES; }
- (void)onPress:(UILongPressGestureRecognizer *)g {
    UIView *tile = objc_getAssociatedObject(g.view, &kReuseGridTileKey);
    if (!tile) return;
    BOOL down = g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged;
    CGFloat sc = down ? 0.94 : 1.0;
    [UIView animateWithDuration:down ? 0.12 : 0.3 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        tile.transform = CGAffineTransformMakeScale(sc, sc);
        g.view.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(sc, sc), CGAffineTransformMakeTranslation(11, 0));
    } completion:nil];
}
@end
static NSString *ReuseSearchItemText(UIView *v) {
    if ([v isKindOfClass:[UIButton class]]) return [(UIButton *)v titleForState:UIControlStateNormal] ?: ((UIButton *)v).titleLabel.text;
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text;
    return nil;
}
static BOOL ReuseSearchInBar(UIView *x, UIView *root) {
    for (UIView *p = x; p && p != root; p = p.superview)
        if ([p isKindOfClass:[UISearchBar class]] || [p isKindOfClass:[UITextField class]] || [NSStringFromClass([p class]) containsString:@"SearchBar"]) return YES;   // r15：功能格子就在结果列表里，列表不再排除
    return NO;
}
static void ReuseSearchSheetGrid(UIViewController *vc) {
    UIView *root = vc.view;
    if (!root || !root.window) return;
    // r14：只认功能名（群成员、日期、图片与视频…），并且不在搜索栏/结果列表里（r13 把搜索栏里的字当成了功能项）
    UILabel *hint = nil;
    NSMutableArray *items = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
    int guard = 0;
    while (stack.count && guard++ < 2000) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if (v.tag >= 9431 && v.tag <= 9460) continue;
        if ([v isKindOfClass:[UISearchBar class]] || [v isKindOfClass:[UITextField class]] || [NSStringFromClass([v class]) containsString:@"SearchBar"]) continue;
        if ([v isKindOfClass:[UITableViewCell class]] && v.bounds.size.height < 160) continue;   // r15：普通结果行里的字不算功能项
        NSString *t = ReuseSearchItemText(v);
        if ([v isKindOfClass:[UILabel class]] && t && !hint && ([t containsString:@"快速搜索"] || ([t containsString:@"搜索"] && [t containsString:@"内容"] && t.length <= 12))) hint = (UILabel *)v;
        if (t.length >= 1 && t.length <= 8 && ![ReuseSearchGridSymbol(t) isEqualToString:@"magnifyingglass"] && ![v.superview isKindOfClass:[UIButton class]] && !ReuseSearchInBar(v, root)) { [items addObject:v]; continue; }
        [stack addObjectsFromArray:v.subviews];
    }
    // r16：诊断：功能项数量（不够 6 个时记下扫到了哪些字、停在哪一步）
    static NSInteger lastN = -1;
    if ((NSInteger)items.count != lastN) {
        lastN = (NSInteger)items.count;
        NSMutableArray *ts = [NSMutableArray array];
        for (UIView *it in items) { if (ts.count >= 16) break; [ts addObject:[NSString stringWithFormat:@"%@<%@>", ReuseSearchItemText(it) ?: @"", NSStringFromClass([it.superview class])]]; }
        ReuseDiagLog([NSString stringWithFormat:@"search grid scan items=%lu guard=%d hint=%d %@", (unsigned long)items.count, guard, hint != nil, [ts componentsJoinedByString:@","]]);
    }
    if (items.count < 6) return;
    // 装着所有功能项的最小那一层
    UIView *box = [(UIView *)items.firstObject superview];
    while (box && box != root) {
        BOOL all = YES;
        for (UIView *it in items) if (![it isDescendantOfView:box]) { all = NO; break; }
        if (all) break;
        box = box.superview;
    }
    if (!box) { static BOOL lb = NO; if (!lb) { lb = YES; ReuseDiagLog(@"search grid: no common box"); } return; }
    // 竖线去掉
    NSMutableArray *st = [NSMutableArray arrayWithObject:box];
    int gd = 0;
    while (st.count && gd++ < 600) {
        UIView *x = st.lastObject; [st removeLastObject];
        if ([x isKindOfClass:[UISearchBar class]] || [x isKindOfClass:[UITextField class]] || [x isKindOfClass:[UIScrollView class]]) continue;
        [st addObjectsFromArray:x.subviews];
        if (x.bounds.size.width <= 1.5 && x.bounds.size.height >= 8 && x.bounds.size.height <= 60 && !x.hidden) x.hidden = YES;
    }
    if (hint) hint.textColor = [UIColor secondaryLabelColor];
    // 行距：同一列相邻两项的最小竖直距离
    CGFloat pitch = 999;
    for (UIView *a in items) for (UIView *b in items) {
        if (a == b) continue;
        CGPoint pa = [a.superview convertPoint:a.center toView:box], pb = [b.superview convertPoint:b.center toView:box];
        if (fabs(pa.x - pb.x) < 20 && fabs(pa.y - pb.y) > 10) pitch = MIN(pitch, fabs(pa.y - pb.y));
    }
    CGFloat th = MIN(46, (pitch < 999 ? pitch : 52) - 8);
    CGFloat tw = MIN(126, box.bounds.size.width / 3.0 - 10);
    for (UIView *it in items) {
        UIView *tile = objc_getAssociatedObject(it, &kReuseGridTileKey);
        if (!tile || tile.superview != it.superview) {
            [tile removeFromSuperview];
            tile = [[UIView alloc] initWithFrame:CGRectZero];
            tile.tag = 9441;
            ReuseSearchTileLook(tile, 16);
            UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(12, 0, 18, 18)];
            iv.tag = 9442;
            iv.contentMode = UIViewContentModeScaleAspectFit;
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightMedium];
            iv.image = [UIImage systemImageNamed:ReuseSearchGridSymbol(ReuseSearchItemText(it)) withConfiguration:cfg];
            [tile addSubview:iv];
            [it.superview insertSubview:tile belowSubview:it];
            objc_setAssociatedObject(it, &kReuseGridTileKey, tile, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (it.userInteractionEnabled) {
                UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[ReuseSearchGridPress shared] action:@selector(onPress:)];
                lp.minimumPressDuration = 0;
                lp.cancelsTouchesInView = NO;
                lp.delaysTouchesBegan = NO;
                lp.delaysTouchesEnded = NO;
                lp.delegate = [ReuseSearchGridPress shared];
                [it addGestureRecognizer:lp];
            }
        }
        UIColor *tc = [it isKindOfClass:[UIButton class]] ? [(UIButton *)it titleColorForState:UIControlStateNormal] : ((UILabel *)it).textColor;
        UIImageView *iv = (UIImageView *)[tile viewWithTag:9442];
        iv.tintColor = tc ?: [UIColor labelColor];
        // 文字右移一点给图标让位置
        if (CGAffineTransformIsIdentity(it.transform)) it.transform = CGAffineTransformMakeTranslation(11, 0);
        CGPoint cen = it.center;
        CGRect want = CGRectMake(cen.x - tw / 2.0, cen.y - th / 2.0, tw, th);
        if (CGAffineTransformIsIdentity(tile.transform) && !CGRectEqualToRect(tile.frame, want)) tile.frame = want;
        CGFloat textW = MIN(tw - 40, [ReuseSearchItemText(it) sizeWithAttributes:@{NSFontAttributeName: ([it isKindOfClass:[UILabel class]] ? ((UILabel *)it).font : ((UIButton *)it).titleLabel.font) ?: [UIFont systemFontOfSize:16]}].width);
        CGFloat groupW = 18 + 6 + textW;
        iv.frame = CGRectMake((tw - groupW) / 2.0, (th - 18) / 2.0, 18, 18);
        BOOL hide = it.hidden || it.alpha < 0.01;
        if (tile.hidden != hide) tile.hidden = hide;
    }
    static BOOL logged = NO;
    if (!logged) { logged = YES; ReuseDiagLog([NSString stringWithFormat:@"search grid items=%lu first=%@ tap=%d pitch=%.0f", (unsigned long)items.count, NSStringFromClass([items.firstObject class]), [(UIView *)items.firstObject isUserInteractionEnabled], pitch]); }
}
static void ReuseSearchSheetKeep(int left);
@interface ReuseSearchSheetTicker : NSObject
@property (nonatomic, strong) CADisplayLink *link;
+ (instancetype)shared;
- (void)start;
- (void)stop;
@end
// ================= r14：功能子页放进卡片 =================
// 微信把功能子页推到聊天页的导航里（搜索面板跟着群详情页一起被推走），所以子页是全屏原生的。
// 改为：推的时候把子页包进我们的卡片页（同一位置的玻璃卡片，下面垫聊天页截图），不带动画推，交叉淡入。
// 子页里再打开的页面（看大图、打开文件等）照常全屏。
static __weak UIViewController *gReuseSearchNavSub = nil;
static BOOL ReuseSearchAnyPanelUp(void) { return gReuseSearchSheetVC != nil || gReuseSearchNavSub != nil; }   // r26
static UIImage *ReuseSearchBackdropImage(UIViewController *sheetVC) {
    UIWindow *w = sheetVC.view.window;
    if (!w) return nil;
    UIImage *bd = nil;
    @try {
        NSArray *hideV = @[sheetVC.view, gReuseSearchSheetBg ?: [NSNull null], gReuseSearchSheetGrab ?: [NSNull null], gReuseSearchBack ?: [NSNull null], gReuseSearchClose ?: [NSNull null], gReuseSearchSheetDim ?: [NSNull null]];
        NSMutableArray *was = [NSMutableArray array];
        for (id x in hideV) { if (x == [NSNull null]) { [was addObject:@NO]; continue; } [was addObject:@([(UIView *)x isHidden])]; [(UIView *)x setHidden:YES]; }
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:w.bounds];
        bd = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) { [w drawViewHierarchyInRect:w.bounds afterScreenUpdates:YES]; }];
        for (NSUInteger i = 0; i < hideV.count; i++) { id x = hideV[i]; if (x != [NSNull null]) [(UIView *)x setHidden:[was[i] boolValue]]; }
    } @catch (__unused NSException *e) {}
    return bd;
}
static UIView *ReuseSearchFadeBegin(UIWindow *w) {
    UIImageView *ov = w ? ReuseStaticSnapshot(w, nil) : nil;
    if (ov) { ov.userInteractionEnabled = YES; [w addSubview:ov]; }
    return ov;
}
static void ReuseSearchFadeEnd(UIView *ov) {
    if (!ov) return;
    [UIView animateWithDuration:0.22 delay:0.03 options:UIViewAnimationOptionCurveEaseOut animations:^{ ov.alpha = 0; } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
}
static NSString *ReuseSearchLabelIn(UIView *v, int depth) {
    if (!v || depth < 0 || v.hidden) return nil;
    if ([v isKindOfClass:[UILabel class]] && ((UILabel *)v).text.length) return ((UILabel *)v).text;
    if ([v isKindOfClass:[UIButton class]]) { NSString *t = [(UIButton *)v titleForState:UIControlStateNormal]; if (t.length) return t; }
    for (UIView *sv in v.subviews) { NSString *t = ReuseSearchLabelIn(sv, depth - 1); if (t) return t; }
    return nil;
}
static NSString *ReuseSearchItemTitle(UIBarButtonItem *it) {
    if (!it) return nil;
    if (it.title.length) return it.title;
    return ReuseSearchLabelIn(it.customView, 4);
}
static void ReuseSearchItemFire(UIBarButtonItem *it) {
    if (!it) return;
    UIView *cv = it.customView;
    UIControl *ctl = [cv isKindOfClass:[UIControl class]] ? (UIControl *)cv : nil;
    if (!ctl) for (UIView *sv in cv.subviews) if ([sv isKindOfClass:[UIControl class]]) { ctl = (UIControl *)sv; break; }
    if (ctl) { [ctl sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    if (it.action) [[UIApplication sharedApplication] sendAction:it.action to:it.target from:it forEvent:nil];
}
// r25：右上角按钮有没有动作（item 的 action、customView 里控件的 target、手势；微信自己画的按钮的 target / 手势）
static BOOL ReuseSearchItemHasAction(UIBarButtonItem *it, UIButton *fr) {
    if (fr && (fr.allTargets.count || fr.gestureRecognizers.count)) return YES;
    if (!it) return NO;
    if (it.action) return YES;
    if (@available(iOS 14.0, *)) { if (it.menu || it.primaryAction) return YES; }
    UIView *cv = it.customView;
    if (cv.gestureRecognizers.count) return YES;
    if ([cv isKindOfClass:[UIControl class]] && ((UIControl *)cv).allTargets.count) return YES;
    for (UIView *sv in cv.subviews) {
        if ([sv isKindOfClass:[UIControl class]] && ((UIControl *)sv).allTargets.count) return YES;
        if (sv.gestureRecognizers.count) return YES;
    }
    return NO;
}
// r25：按钮图是不是空的（有位图才采样：8×8 里没有不透明点 = 空；SF 符号 / 没有位图的矢量图当作不空）。结果记在图上
static char kReuseBarImgEmptyKey;
static BOOL ReuseBarImageEmpty(UIImage *im) {
    if (![im isKindOfClass:[UIImage class]]) return YES;
    NSNumber *c = objc_getAssociatedObject(im, &kReuseBarImgEmptyKey);
    if (c) return c.boolValue;
    BOOL empty = NO;
    if (im.size.width < 2 || im.size.height < 2) empty = YES;
    else if (!im.isSymbolImage && im.CGImage) {
        unsigned char px[8 * 8 * 4];
        memset(px, 0, sizeof(px));
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = cs ? CGBitmapContextCreate(px, 8, 8, 8, 8 * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast) : NULL;
        if (cs) CGColorSpaceRelease(cs);
        if (ctx) {
            CGContextDrawImage(ctx, CGRectMake(0, 0, 8, 8), im.CGImage);
            CGContextRelease(ctx);
            int opaque = 0;
            for (int i = 0; i < 8 * 8; i++) if (px[i * 4 + 3] > 16) opaque++;
            empty = opaque == 0;
        }
    }
    objc_setAssociatedObject(im, &kReuseBarImgEmptyKey, @(empty), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return empty;
}
// 子页里的小胶囊（图片页的 证件/银行卡/二维码…）-> 玻璃小胶囊（仍可点）
static char kReuseChipKey;
static UIView *ReuseSearchGlassCapsule(void);   // r17：胶囊玻璃在后面定义
static void ReuseSearchChips(UIView *root) {
    if (!root) return;
    NSMutableArray *st = [NSMutableArray arrayWithObject:root];
    int gd = 0;
    while (st.count && gd++ < 1500) {
        UIView *v = st.lastObject; [st removeLastObject];
        if (v.hidden || (v.tag >= 9431 && v.tag <= 9460)) continue;
        [st addObjectsFromArray:v.subviews];
        if ([v isKindOfClass:[UIImageView class]] || [v isKindOfClass:[UILabel class]] || [v isKindOfClass:[UIScrollView class]]) continue;
        if ([v isKindOfClass:NSClassFromString(@"UISearchTextField")] || [v isKindOfClass:[UITextField class]]) continue;
        CGSize s = v.bounds.size;
        if (s.height < 22 || s.height > 44 || s.width < 36 || s.width > 170 || v.layer.cornerRadius < 6) continue;
        if (objc_getAssociatedObject(v, &kReuseChipKey)) continue;
        UIColor *bc = v.backgroundColor;
        if (!bc || CGColorGetAlpha(bc.CGColor) < 0.3) continue;
        if (!ReuseSearchLabelIn(v, 3)) continue;
        objc_setAssociatedObject(v, &kReuseChipKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // r17：和 ‹ / ✕ 一样的玻璃胶囊（玻璃垫在最底层，文字/图标在上面，点击还是微信的）
        v.backgroundColor = [UIColor clearColor];
        v.layer.cornerRadius = s.height / 2.0;
        v.layer.cornerCurve = kCACornerCurveContinuous;
        v.layer.borderWidth = 0;
        UIView *gv = ReuseSearchGlassCapsule();
        gv.frame = v.bounds;
        gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        gv.layer.cornerRadius = s.height / 2.0;
        [v insertSubview:gv atIndex:0];
        // 胶囊所在那一条的底色带清掉
        UIView *up = v.superview;
        CGFloat RW = root.bounds.size.width;
        for (int lv = 0; lv < 3 && up && up != root; lv++, up = up.superview) {
            if (up.bounds.size.width < RW * 0.6 || up.bounds.size.height > 90) continue;
            if (up.backgroundColor && CGColorGetAlpha(up.backgroundColor.CGColor) > 0.01) up.backgroundColor = [UIColor clearColor];
            if (up.layer.backgroundColor && CGColorGetAlpha(up.layer.backgroundColor) > 0.01) up.layer.backgroundColor = NULL;
            for (UIView *sv in up.subviews) {
                if (sv == v || [v isDescendantOfView:sv] || (sv.tag >= 9431 && sv.tag <= 9466)) continue;
                if (([sv isKindOfClass:[UIImageView class]] || [sv isKindOfClass:[UIVisualEffectView class]]) && sv.bounds.size.width >= RW * 0.6 && !sv.hidden) sv.hidden = YES;
            }
        }
        static int nlog = 0;
        if (nlog++ < 6) ReuseDiagLog([NSString stringWithFormat:@"search chip glass %@ %@", ReuseSearchLabelIn(v, 3), NSStringFromCGSize(s)]);
    }
}
// r21：「证件 / 银行卡 / 二维码 / 截图 / 人物」（IntelligentMsgImgLabelListView 里的标签）和「本周」做成 iOS 26 玻璃胶囊
// （UIGlassEffect，没有就系统模糊材质；ReuseSearchGlassCapsule）。标签的底色不丢：并进玻璃里当淡色（选中态还看得出来），
// 浅色模式下接近白色的文字改成 labelColor 保证看得清。点击还是微信的（玻璃不接触摸，垫在最底层）。
static char kReuseLabelChipKey, kReuseLabelChipGlassKey, kReuseWeekChipKey, kReuseLabelChipTimeKey;
static NSInteger gReuseLabelChipLastN = -1;
static int gReuseLabelChipLogN = 0;
static void ReuseSearchLabelChipReadable(UIView *chip) {
    if (chip.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) return;
    NSMutableArray *st = [NSMutableArray arrayWithObject:chip];
    int gd = 0;
    while (st.count && gd++ < 40) {
        UIView *x = st.lastObject; [st removeLastObject];
        if ([x isKindOfClass:[UILabel class]]) {
            UILabel *l = (UILabel *)x;
            UIColor *tc = [l.textColor resolvedColorWithTraitCollection:l.traitCollection];
            if (tc && ReuseColorNearWhite(tc.CGColor)) l.textColor = [UIColor labelColor];
            continue;
        }
        [st addObjectsFromArray:x.subviews];
    }
}
// 标签自己的底色（微信选中 / 未选中时设的）挪进玻璃当淡色。标签底色换成一个几乎透明的「记号色」，
// 下一遍看到不是记号色 = 微信又改了（选中态变了），再挪一次；改成透明就把淡色也去掉。
static UIColor *ReuseSearchChipSentinel(void) {
    static UIColor *c = nil;
    static dispatch_once_t o;
    dispatch_once(&o, ^{ c = [UIColor colorWithRed:0 green:0 blue:0 alpha:0.002]; });
    return c;
}
static void ReuseSearchLabelChipAbsorbBg(UIView *chip, UIView *glass) {
    UIView *tintV = [glass isKindOfClass:[UIVisualEffectView class]] ? [(UIVisualEffectView *)glass contentView] : glass;
    UIColor *sen = ReuseSearchChipSentinel();
    NSMutableArray *srcs = [NSMutableArray arrayWithObject:chip];
    if ([chip isKindOfClass:[UICollectionViewCell class]]) {
        UICollectionViewCell *cc = (UICollectionViewCell *)chip;
        [srcs addObject:cc.contentView];
        if (cc.backgroundView) [srcs addObject:cc.backgroundView];
    }
    BOOL changed = NO, chipChanged = NO;
    UIColor *tint = nil;
    for (UIView *x in srcs) {
        if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01 && !x.backgroundColor) x.layer.backgroundColor = NULL;
        UIColor *bc = x.backgroundColor;
        if (bc && CGColorEqualToColor(bc.CGColor, sen.CGColor)) continue;   // 还是我们设的
        changed = YES;
        if (x == chip) chipChanged = YES;
        CGFloat a = bc ? CGColorGetAlpha(bc.CGColor) : 0;
        if (a > 0.01 && !tint) tint = [bc colorWithAlphaComponent:MIN((CGFloat)0.45, a * (CGFloat)0.45)];
        x.backgroundColor = sen;
    }
    if (!changed) return;
    if (tint) tintV.backgroundColor = tint;
    else if (chipChanged) tintV.backgroundColor = [UIColor clearColor];
}
static void ReuseSearchLabelChipStyle(UIView *chip) {
    UIView *glass = objc_getAssociatedObject(chip, &kReuseLabelChipGlassKey);
    CGSize s = chip.bounds.size;
    if (!glass && objc_getAssociatedObject(chip, &kReuseChipKey)) {   // r17 的 ReuseSearchChips 已经垫过玻璃：用它那块
        for (UIView *sv in chip.subviews) {
            if (sv.tag == 9452 && [sv isKindOfClass:[UIVisualEffectView class]]) { glass = sv; objc_setAssociatedObject(chip, &kReuseLabelChipGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC); break; }
        }
    }
    if (!glass || glass.superview != chip) {
        glass = ReuseSearchGlassCapsule();
        glass.frame = chip.bounds;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [chip insertSubview:glass atIndex:0];
        objc_setAssociatedObject(chip, &kReuseLabelChipGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(chip, &kReuseLabelChipKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        chip.layer.borderWidth = 0;
        // 和标签一样大的背景图 / 模糊藏掉（小图标不动）
        for (UIView *sv in chip.subviews) {
            if (sv == glass || (sv.tag >= 9431 && sv.tag <= 9466)) continue;
            BOOL big = sv.bounds.size.width >= s.width * 0.8 && sv.bounds.size.height >= s.height * 0.8;
            if (big && ([sv isKindOfClass:[UIImageView class]] || [sv isKindOfClass:[UIVisualEffectView class]]) && !sv.hidden) sv.hidden = YES;
        }
    }
    CGFloat r = s.height / 2.0;
    if (fabs(chip.layer.cornerRadius - r) > 0.1) chip.layer.cornerRadius = r;
    if (fabs(glass.layer.cornerRadius - r) > 0.1) glass.layer.cornerRadius = r;
    if (!ReuseRectNear(glass.frame, chip.bounds)) glass.frame = chip.bounds;
    ReuseSearchLabelChipAbsorbBg(chip, glass);
    ReuseSearchLabelChipReadable(chip);
}
static BOOL ReuseSearchIsWeekLabel(UILabel *l) {
    NSString *t = l.text ?: l.attributedText.string;
    if (!t.length) return NO;
    if ([t isEqualToString:@"本周"]) return YES;
    // 同类的分组标题（本月 / 2026年11月…）：在分组标题视图里、字很短
    if (t.length > 12) return NO;
    for (UIView *u = l.superview; u; u = u.superview) {
        if ([u isKindOfClass:[UITableViewHeaderFooterView class]] || [u isKindOfClass:[UICollectionReusableView class]]) {
            return ![u isKindOfClass:[UICollectionViewCell class]];
        }
        if ([u isKindOfClass:[UITableViewCell class]] || [u isKindOfClass:[UIScrollView class]]) return NO;
    }
    return NO;
}
static void ReuseSearchWeekChip(UILabel *l) {
    UIView *sup = l.superview;
    UIView *glass = objc_getAssociatedObject(l, &kReuseWeekChipKey);
    BOOL want = sup && !l.hidden && l.alpha > 0.01 && ReuseSearchIsWeekLabel(l);
    if (!want) { if (glass && !glass.hidden) glass.hidden = YES; return; }
    if (!glass || glass.superview != sup) {
        [glass removeFromSuperview];
        glass = ReuseSearchGlassCapsule();
        [sup insertSubview:glass belowSubview:l];
        objc_setAssociatedObject(l, &kReuseWeekChipKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (glass.hidden) glass.hidden = NO;
    CGRect lf = l.frame;
    CGSize ts = [l sizeThatFits:CGSizeMake(CGFLOAT_MAX, lf.size.height)];
    CGFloat tw = MIN(ts.width, lf.size.width > 0 ? lf.size.width : ts.width);
    CGFloat h = MAX((CGFloat)26, ts.height + 10);
    CGFloat w = tw + 24;
    CGFloat x0 = lf.origin.x - 12;
    if (l.textAlignment == NSTextAlignmentCenter) x0 = CGRectGetMidX(lf) - w / 2.0;
    else if (l.textAlignment == NSTextAlignmentRight) x0 = CGRectGetMaxX(lf) - tw - 12;
    if (x0 < 2) x0 = 2;
    CGRect gf = CGRectMake(x0, CGRectGetMidY(lf) - h / 2.0, w, h);
    if (!ReuseRectNear(glass.frame, gf)) glass.frame = gf;
    if (fabs(glass.layer.cornerRadius - h / 2.0) > 0.1) glass.layer.cornerRadius = h / 2.0;
    if (l.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark) {
        UIColor *tc = [l.textColor resolvedColorWithTraitCollection:l.traitCollection];
        if (tc && ReuseColorNearWhite(tc.CGColor)) l.textColor = [UIColor labelColor];
    }
}
static void ReuseSearchLabelChipsGlass(UIView *root) {
    if (!root || !root.window) return;
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *last = objc_getAssociatedObject(root, &kReuseLabelChipTimeKey);
    if (last && now - [last doubleValue] < 0.3) return;   // 节流：每 0.3 秒一遍
    objc_setAssociatedObject(root, &kReuseLabelChipTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableArray *lists = [NSMutableArray array];
    NSMutableArray *weeks = [NSMutableArray array];
    NSMutableArray *st = [NSMutableArray arrayWithObject:root];
    int gd = 0;
    while (st.count && gd++ < 1500) {
        UIView *v = st.lastObject; [st removeLastObject];
        if (v.hidden || (v.tag >= 9431 && v.tag <= 9468)) continue;
        NSString *cn = NSStringFromClass([v class]);
        if ([cn containsString:@"ImgLabelList"]) { [lists addObject:v]; continue; }
        if ([v isKindOfClass:[UILabel class]]) {
            NSString *t = ((UILabel *)v).text;
            if (t.length && t.length <= 12) [weeks addObject:v];
            continue;
        }
        [st addObjectsFromArray:v.subviews];
    }
    NSInteger n = 0;
    for (UIView *L in lists) {
        NSMutableArray *q = [NSMutableArray arrayWithArray:L.subviews];
        int g2 = 0;
        while (q.count && g2++ < 300) {
            UIView *x = q.lastObject; [q removeLastObject];
            if (x.hidden || (x.tag >= 9431 && x.tag <= 9468)) continue;
            if ([x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UIImageView class]]) continue;
            CGSize z = x.bounds.size;
            BOOL sized = z.height >= 22 && z.height <= 48 && z.width >= 28 && z.width <= 220;
            BOOL chipLike = sized && ![x isKindOfClass:[UIScrollView class]] && ([x isKindOfClass:[UICollectionViewCell class]] || [x isKindOfClass:[UIControl class]] || ReuseSearchLabelIn(x, 3) != nil);
            if (chipLike) {
                @try { ReuseSearchLabelChipStyle(x); n++; } @catch (__unused NSException *e) {}
                continue;
            }
            [q addObjectsFromArray:x.subviews];
        }
    }
    for (UILabel *l in weeks) {
        BOOL isWeek = ReuseSearchIsWeekLabel(l);
        if (isWeek) n++;
        if (isWeek || objc_getAssociatedObject(l, &kReuseWeekChipKey)) { @try { ReuseSearchWeekChip(l); } @catch (__unused NSException *e) {} }
    }
    if (n != gReuseLabelChipLastN && gReuseLabelChipLogN < 8) {
        gReuseLabelChipLastN = n;
        gReuseLabelChipLogN++;
        ReuseDiagLog([NSString stringWithFormat:@"search label chip glass n=%ld lists=%lu", (long)n, (unsigned long)lists.count]);
    }
}
// r15：CADisplayLink 会强引用 target，用一个弱引用的小对象转一下
@interface ReuseWeakProxyTick : NSObject
@property (nonatomic, weak) id owner;
+ (instancetype)tickFor:(id)owner;
- (void)tick;
@end
@implementation ReuseWeakProxyTick
+ (instancetype)tickFor:(id)owner { ReuseWeakProxyTick *t = [ReuseWeakProxyTick new]; t.owner = owner; return t; }
- (void)tick {
    id o = self.owner;
    if (o && o != self && [o respondsToSelector:@selector(tick)]) [(ReuseWeakProxyTick *)o tick];
}
@end
static BOOL ReuseSearchIsChatVC(UIViewController *vc);   // r22：前置声明（定义在 r16 那段）
static BOOL ReuseSearchLocateEmbed(void);
static void ReuseSearchSheetCloseAll(void);
// r24：点主面板搜索结果（WCSearchController -didSelectSearchResultForMessageWrap:indexPath:arrKeyword:）记个时间，
// 接下来推入的聊天页日志记 via=result（不靠它判断要不要当套进来的聊天页：任何路径进卡片的聊天页都当）。
// 运行时只在方法存在、返回 void、三个参数都是对象时才包一层，否则不动。
static CFTimeInterval gReuseSearchResultTapAt = 0;
static void ReuseSearchResultTapInstall(void) {
    static BOOL done = NO;
    if (done) return;
    Class cls = NSClassFromString(@"WCSearchController");
    if (!cls) return;
    done = YES;
    SEL sel = NSSelectorFromString(@"didSelectSearchResultForMessageWrap:indexPath:arrKeyword:");
    Method m = class_getInstanceMethod(cls, sel);
    if (!m || method_getNumberOfArguments(m) != 5) { ReuseDiagLog(@"search result tap hook skip: no method"); return; }
    char rt[8] = {0};
    method_getReturnType(m, rt, sizeof(rt));
    BOOL ok = rt[0] == 'v';
    for (unsigned i = 2; ok && i < 5; i++) {
        char at[8] = {0};
        method_getArgumentType(m, i, at, sizeof(at));
        if (at[0] != '@') ok = NO;
    }
    if (!ok) { ReuseDiagLog(@"search result tap hook skip: types"); return; }
    const char *types = method_getTypeEncoding(m);
    IMP inherited = method_getImplementation(m);
    __block IMP orig = NULL;
    IMP nimp = imp_implementationWithBlock(^(id me, id a, id b, id c) {
        gReuseSearchResultTapAt = CACurrentMediaTime();
        IMP o = orig ?: inherited;
        if (o) ((void (*)(id, SEL, id, id, id))o)(me, sel, a, b, c);
    });
    if (class_addMethod(cls, sel, nimp, types)) orig = inherited;   // 这个类自己没实现（继承来的）：调继承的
    else orig = method_setImplementation(class_getInstanceMethod(cls, sel), nimp);
    ReuseDiagLog(@"search result tap hook installed");
}
static void ReuseSearchPopTransitionWatch(UINavigationController *nav, NSString *via);   // r22：定义在右滑返回那段后面

// r24：聊天行 / 表格 / 输入栏后面的底色清成透明（只在套进卡片的聊天页；输入框和按钮本身不动）
static BOOL ReuseColorVisible(UIColor *c) { return c && CGColorGetAlpha(c.CGColor) > 0.01; }
// r25：白色（不管透明度）：半透明白也算（子页上「更白」的来源）
static BOOL ReuseIsWhiteishAny(UIColor *c) {
    if (!c) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0, w = 0;
    if ([c getRed:&r green:&g blue:&b alpha:&a]) return a > 0.01 && r > 0.9 && g > 0.9 && b > 0.9;
    if ([c getWhite:&w alpha:&a]) return a > 0.01 && w > 0.9;
    return NO;
}
static NSString *ReuseColorKey(UIColor *c) {
    if (!ReuseColorVisible(c)) return nil;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) { CGFloat w = 0; if ([c getWhite:&w alpha:&a]) { r = g = b = w; } }
    return [NSString stringWithFormat:@"%.0f,%.0f,%.0f,%.0f", r * 255, g * 255, b * 255, a * 255];
}
// 通用子页行玻璃（tag 9440 的 backgroundView / selectedBackgroundView）拿掉，ReuseSearchRowInset 挪过的内容 frame 换回原样
static NSUInteger ReuseChatRowGlassRemove(UITableViewCell *cl) {
    NSUInteger n = 0;
    if (objc_getAssociatedObject(cl, &kReuseRowAppliedKey)) ReuseRowOffsetRestore(cl);   // r26：行偏移换回
    if (cl.backgroundView.tag == 9440) { cl.backgroundView = nil; n++; }
    if (cl.selectedBackgroundView.tag == 9440) { cl.selectedBackgroundView = nil; n++; }
    if (!n) return 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[cl.contentView, @0]];
    int gd = 0;
    while (st.count && gd++ < 120) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        NSValue *sv = objc_getAssociatedObject(x, &kReuseSetFrameKey), *ov = objc_getAssociatedObject(x, &kReuseOrigFrameKey);
        if (sv && ov && ReuseRectNear(x.frame, sv.CGRectValue)) x.frame = ov.CGRectValue;
        if (sv || ov) {
            objc_setAssociatedObject(x, &kReuseSetFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(x, &kReuseOrigFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (d < 3) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
    }
    [cl setNeedsLayout];
    return 1;
}
// 输入栏里 / 后面的底：整宽的背景图、空的模糊层藏掉，整宽的普通容器底色清掉；输入框、按钮、文字不碰
static BOOL ReuseChatBarKeep(UIView *x) {
    if (x.tag == 9473 || x.tag == 9474) return YES;   // r25：我们的输入栏玻璃
    if ([x isKindOfClass:[UIControl class]] || [x isKindOfClass:[UITextView class]] || [x isKindOfClass:[UILabel class]]) return YES;
    NSString *cn = NSStringFromClass([x class]);
    return [cn containsString:@"TextView"] || [cn containsString:@"TextField"] || [cn containsString:@"Button"];
}
static NSUInteger ReuseChatBarBgClear(UIView *x, CGFloat refW) {
    if (ReuseChatBarKeep(x) || x.bounds.size.width < refW * 0.9) return 0;
    NSUInteger n = 0;
    if ([x isKindOfClass:[UIVisualEffectView class]]) {
        if (((UIVisualEffectView *)x).contentView.subviews.count == 0 && !x.hidden) { x.hidden = YES; n++; }
        return n;
    }
    if ([x isKindOfClass:[UIImageView class]]) {
        if (((UIImageView *)x).image && x.subviews.count == 0 && !x.hidden) { x.hidden = YES; n++; }
        return n;
    }
    if (ReuseColorVisible(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; n++; }
    if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) { x.layer.backgroundColor = NULL; n++; }
    return n;
}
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
- (NSUInteger)chatBandHide:(BOOL *)found parent:(NSString **)parentCls;
- (NSUInteger)chatTopResidue:(NSString **)clsOut;   // r25
- (NSUInteger)chatTopGeom:(NSString **)listOut;      // r26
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
// r23：右滑返回时的「上一页」。截图拍不到 UIVisualEffectView 的实时模糊（r22 右滑时上一页模糊明显变弱、松手 pop 后又变回重模糊）。
//  1) 上一页是卡片页（ReuseSearchCardHost）：右滑时把它真正的 view 临时放到当前卡片下面（真玻璃、真内容，模糊是实时的），
//     提交后导航 pop 自己把它放回，取消时我们拿掉。
//  2) 上一页是主面板（它的视图在卡片显示时不在屏幕上，拿不来）：推入那一刻记下主面板大玻璃和内容里每块玻璃
//     （同一个效果对象、窗口坐标、圆角、alpha、底色、描边），内容截图在这些玻璃 effect 临时置空时拍（只拍内容）；
//     右滑时按记下的重建真 UIVisualEffectView，内容截图叠在上面。
static NSDictionary *ReuseGlassRecord(UIVisualEffectView *ev, UIWindow *w) {
    if (!ev || !ev.effect || !w) return nil;
    CGRect r = [ev convertRect:ev.bounds toView:w];
    if (r.size.width < 1 || r.size.height < 1) return nil;
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"eff"] = ev.effect;   // 同一个效果对象（不拷贝）
    d[@"rect"] = [NSValue valueWithCGRect:r];
    d[@"r"] = @(ev.layer.cornerRadius);
    d[@"mask"] = @((NSUInteger)ev.layer.maskedCorners);
    d[@"cont"] = @([ev.layer.cornerCurve isEqualToString:kCACornerCurveContinuous] ? 1 : 0);
    d[@"a"] = @(ev.alpha);
    d[@"clip"] = @(ev.clipsToBounds ? 1 : 0);
    d[@"bw"] = @(ev.layer.borderWidth);
    if (ev.layer.borderColor) d[@"bc"] = [UIColor colorWithCGColor:ev.layer.borderColor];
    if (ev.backgroundColor) d[@"bg"] = ev.backgroundColor;
    if (ev.contentView.backgroundColor) d[@"cbg"] = ev.contentView.backgroundColor;
    return d;
}
static UIVisualEffectView *ReuseGlassFromRecord(NSDictionary *d, UIView *into) {
    UIVisualEffect *e = d[@"eff"];
    if (!e || !into) return nil;
    UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:e];
    v.userInteractionEnabled = NO;
    v.frame = [into convertRect:[(NSValue *)d[@"rect"] CGRectValue] fromView:nil];
    v.layer.cornerRadius = [d[@"r"] doubleValue];
    v.layer.maskedCorners = (CACornerMask)[d[@"mask"] unsignedIntegerValue];
    if ([d[@"cont"] intValue]) v.layer.cornerCurve = kCACornerCurveContinuous;
    v.alpha = [d[@"a"] doubleValue];
    v.clipsToBounds = [d[@"clip"] intValue] != 0;
    v.layer.borderWidth = [d[@"bw"] doubleValue];
    UIColor *bc = d[@"bc"];
    if (bc) v.layer.borderColor = bc.CGColor;
    v.backgroundColor = d[@"bg"];
    v.contentView.backgroundColor = d[@"cbg"];
    return v;
}
static void ReuseCollectGlass(UIView *v, UIWindow *w, NSMutableArray *recs, NSMutableArray *evs, int depth, int *budget) {
    if (!v || v.hidden || v.alpha < 0.01 || depth > 12 || --(*budget) < 0) return;
    if ([v isKindOfClass:[UIVisualEffectView class]]) {
        UIVisualEffectView *ev = (UIVisualEffectView *)v;
        NSDictionary *d = ReuseGlassRecord(ev, w);
        if (d) { [recs addObject:d]; [evs addObject:ev]; }
        for (UIView *sv in ev.contentView.subviews) ReuseCollectGlass(sv, w, recs, evs, depth + 1, budget);
        return;
    }
    for (UIView *sv in v.subviews) ReuseCollectGlass(sv, w, recs, evs, depth + 1, budget);
}
static NSString *ReuseEffectDesc(UIVisualEffect *e) {
    if (!e) return @"none";
    return NSStringFromClass([e class]);
}
// 主面板：记下玻璃、只拍内容（拍的时候内容里的玻璃 effect 置空，拍完放回同一个对象）
static void ReuseSearchCardHostCapturePrev(ReuseSearchCardHost *host, UIWindow *w, UIView *srcBg, NSArray *contentViews) {
    if (!host || !w || ![srcBg isKindOfClass:[UIVisualEffectView class]]) return;
    @try {
        NSMutableArray *recs = [NSMutableArray array];
        NSDictionary *big = ReuseGlassRecord((UIVisualEffectView *)srcBg, w);
        if (!big) return;
        [recs addObject:big];
        NSMutableArray *vs = [NSMutableArray array];
        for (id o in contentViews) {
            if (![o isKindOfClass:[UIView class]]) continue;
            UIView *v = (UIView *)o;
            if (v.window != w || v.hidden || v.alpha < 0.01 || v.bounds.size.width < 1 || v.bounds.size.height < 1) continue;
            [vs addObject:v];
        }
        if (!vs.count) return;
        NSMutableArray *evs = [NSMutableArray array];
        int budget = 3000;
        for (UIView *v in vs) ReuseCollectGlass(v, w, recs, evs, 0, &budget);
        NSMutableArray *effs = [NSMutableArray array];
        for (UIVisualEffectView *ev in evs) [effs addObject:ev.effect];
        UIImage *img = nil;
        @try {
            for (UIVisualEffectView *ev in evs) ev.effect = nil;
            UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
            fmt.opaque = NO;
            UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:w.bounds format:fmt];
            img = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
                for (UIView *v in vs) {
                    CGRect vr = [v convertRect:v.bounds toView:w];
                    [v drawViewHierarchyInRect:vr afterScreenUpdates:YES];
                }
            }];
        } @catch (__unused NSException *e2) { img = nil; }
        for (NSUInteger i = 0; i < evs.count && i < effs.count; i++) [(UIVisualEffectView *)evs[i] setEffect:effs[i]];
        if (!img) return;
        host.prevContent = img;
        host.prevGlass = recs;
        host.prevEffectCls = ReuseEffectDesc(big[@"eff"]);
    } @catch (__unused NSException *e) {}
}
// r23：MagicEmojiLayoutObserverView 每次 layoutSubviews 后（只在当前卡片是套进来的聊天页、且这个视图在卡片里时）再藏一遍顶部那条模糊
static NSMutableSet *gReuseEmoLayoutHooked = nil;   // r25：按类记（object_getClass 拿到的真实类），不再是一个全局 BOOL
static BOOL ReuseIsEmoView(UIView *v) { return v && [NSStringFromClass(object_getClass(v)) containsString:@"MagicEmojiLayoutObserverView"]; }
static void ReuseEmoLayoutAfter(UIView *v) {
    UIViewController *cur = gReuseSearchNavSub;
    if (![cur isKindOfClass:[ReuseSearchCardHost class]]) return;
    ReuseSearchCardHost *h = (ReuseSearchCardHost *)cur;
    if (h.swiping || !v.window || !h.content || ![h isEmbedChat]) return;   // r24：点搜索结果进来的聊天页不是 plain，也要藏
    if (![v isDescendantOfView:h.content]) return;
    @try { [h chatBandHide:NULL parent:NULL]; [h chatTopResidue:NULL]; [h chatTopGeom:NULL]; } @catch (__unused NSException *e) {}   // r25：剩下的灰底也一起；r26：按几何
}
static void ReuseEmoLayoutInstall(Class cls) {
    if (!cls) return;
    NSString *ck = NSStringFromClass(cls);
    if (!gReuseEmoLayoutHooked) gReuseEmoLayoutHooked = [NSMutableSet set];
    if ([gReuseEmoLayoutHooked containsObject:ck]) return;
    [gReuseEmoLayoutHooked addObject:ck];
    SEL sel = @selector(layoutSubviews);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *types = method_getTypeEncoding(m);
    Class sup = class_getSuperclass(cls);
    __block IMP orig = NULL;
    IMP superImp = sup ? class_getMethodImplementation(sup, sel) : NULL;
    IMP nimp = imp_implementationWithBlock(^(UIView *me) {
        IMP o = orig ?: superImp;
        if (o) ((void (*)(id, SEL))o)(me, sel);
        ReuseEmoLayoutAfter(me);
    });
    if (class_addMethod(cls, sel, nimp, types)) orig = superImp;   // 这个类自己没实现：调父类的
    else orig = method_setImplementation(class_getInstanceMethod(cls, sel), nimp);
    ReuseDiagLog([NSString stringWithFormat:@"search chat band layout hook cls=%@", NSStringFromClass(cls)]);
}
// r17：更深的子页（笔记等）白底换成卡片的玻璃底；WKWebView 设成不透明 = NO、页面白底改透明。找不到就保持原样。
// r18：链接文章 / 笔记页还是整页白：r17 只在加载完后按 URL 清一次 html/body。
// 改为：注入 <style id="wxr-clear">（文章/笔记常见容器全部透明），再遍历把「接近白、宽 ≥60% 窗口」的元素底色改透明（跳过图片/视频/画布/svg），
// 装一个 300 毫秒节流的 MutationObserver 反复做（window.__wxrClear 保证每个文档只装一次）。
// URL 变了、文档重新加载完、页面出现后 0.5 / 1.5 / 3 秒各再注入一次；不再等「没在加载」。
// 原生这边：webview 周围（祖先、兄弟）宽 ≥60% 的近白容器、scrollView 和它里面的内容层底色清掉。所有卡片页里只要有 WKWebView 都做。
static char kReuseWebClearKey;
static NSString *ReuseSearchWebClearJS(void) {
    return @"(function(){try{var d=document,de=d.documentElement;if(!de)return -1;"
            "var css='html,body,#js_article,#page-content,.rich_media,.rich_media_area_primary,.rich_media_area_primary_inner,.rich_media_wrp,.rich_media_content,.weui-article,.note_container,[class*=\"note\"]{background:transparent!important;background-color:transparent!important}';"
            "var st=d.getElementById('wxr-clear');if(!st){st=d.createElement('style');st.id='wxr-clear';st.textContent=css;(d.head||de).appendChild(st);}"
            "var wh=function(c){if(!c)return false;var i=c.indexOf('('),j=c.indexOf(')');if(i<0||j<i)return false;var p=c.substring(i+1,j).split(',');if(p.length<3)return false;"
            "var a=p.length>3?parseFloat(p[3]):1;return parseFloat(p[0])>=245&&parseFloat(p[1])>=245&&parseFloat(p[2])>=245&&a>=0.9;};"
            "var skip={IMG:1,VIDEO:1,CANVAS:1,SVG:1,PICTURE:1,IFRAME:1};"
            "var walk=function(){var n=0,lim=window.innerWidth*0.6,els=d.getElementsByTagName('*');"
            "for(var i=0;i<els.length&&i<5000;i++){var e=els[i];if(skip[String(e.tagName).toUpperCase()]||(window.SVGElement&&e instanceof SVGElement))continue;"
            "if(e.getBoundingClientRect().width<lim)continue;if(wh(getComputedStyle(e).backgroundColor)){e.style.setProperty('background-color','transparent','important');n++;}}return n;};"
            "window.__wxrWalk=walk;window.__wxrWh=wh;var n=walk();"
            "if(!window.__wxrClear){window.__wxrClear=1;var tm=0;try{new MutationObserver(function(){if(tm)return;tm=setTimeout(function(){tm=0;try{walk();}catch(x){}},300);})"
            ".observe(de,{childList:true,subtree:true,attributes:true,attributeFilter:['class']});}catch(x){}}"
            "return n;}catch(err){return 'err '+err;}})()";
}
static NSString *ReuseSearchWebWhiteJS(void) {
    return @"(function(){try{var wh=window.__wxrWh;if(!wh)return 'no helper';var out=[],lim=window.innerWidth*0.3,els=document.getElementsByTagName('*');"
            "for(var i=0;i<els.length&&i<5000&&out.length<5;i++){var e=els[i];var r=e.getBoundingClientRect();if(r.width<lim||r.height<20)continue;"
            "if(!wh(getComputedStyle(e).backgroundColor))continue;var c=(typeof e.className==='string'&&e.className)?'.'+e.className.trim().split(/\\s+/).slice(0,2).join('.'):'';"
            "out.push(String(e.tagName).toLowerCase()+(e.id?'#'+e.id:'')+c+' '+Math.round(r.width)+'x'+Math.round(r.height));}"
            "return out.length?out.join(' | '):'none';}catch(err){return 'err '+err;}})()";
}
static void ReuseSearchWebEval(UIView *wk, NSString *js, NSString *tag) {
    SEL ev = NSSelectorFromString(@"evaluateJavaScript:completionHandler:");
    if (![wk respondsToSelector:ev]) return;
    void (^done)(id, NSError *) = ^(id r, NSError *err) {
        if ([tag isEqualToString:@"white"]) ReuseDiagLog([NSString stringWithFormat:@"search web white: %@%@", r, err ? [@" err=" stringByAppendingString:err.localizedDescription ?: @""] : @""]);
        else ReuseDiagLog([NSString stringWithFormat:@"search web clear n=%@ at=%@%@", r, tag, err ? [@" err=" stringByAppendingString:err.localizedDescription ?: @""] : @""]);
    };
    ((void (*)(id, SEL, NSString *, id))objc_msgSend)(wk, ev, js, done);
}
static void ReuseSearchWebClearNative(UIView *wk, UIView *root) {
    CGFloat W = root.bounds.size.width;
    if (wk.opaque) wk.opaque = NO;
    if (wk.backgroundColor && CGColorGetAlpha(wk.backgroundColor.CGColor) > 0.01) wk.backgroundColor = [UIColor clearColor];
    UIScrollView *sv = nil;
    @try { id x = [wk valueForKey:@"scrollView"]; if ([x isKindOfClass:[UIScrollView class]]) sv = x; } @catch (__unused NSException *e) {}
    if (sv) {
        if (sv.backgroundColor && CGColorGetAlpha(sv.backgroundColor.CGColor) > 0.01) sv.backgroundColor = [UIColor clearColor];
        if (sv.opaque) sv.opaque = NO;
        for (UIView *x in sv.subviews) if (x.bounds.size.width >= W * 0.6 && ReuseViewNearWhiteBg(x)) { x.backgroundColor = [UIColor clearColor]; if (x.layer.backgroundColor) x.layer.backgroundColor = NULL; }
    }
    // 微信包在 webview 外面的白色容器（祖先、兄弟）
    for (UIView *a = wk; a && a != root.superview; a = a.superview) {
        if (a != wk && a.bounds.size.width >= W * 0.6 && ReuseViewNearWhiteBg(a)) { a.backgroundColor = [UIColor clearColor]; if (a.layer.backgroundColor) a.layer.backgroundColor = NULL; }
        for (UIView *sib in a.superview.subviews) {
            if (sib == a || (sib.tag >= 9431 && sib.tag <= 9466) || [sib isKindOfClass:[UILabel class]] || [sib isKindOfClass:[UIButton class]]) continue;
            if (sib.bounds.size.width >= W * 0.6 && ReuseViewNearWhiteBg(sib)) { sib.backgroundColor = [UIColor clearColor]; if (sib.layer.backgroundColor) sib.layer.backgroundColor = NULL; }
        }
        if (a == root) break;
    }
}
// 每个 webview 一份状态：url、是否在加载、第一次看到/换页的时间、0.5/1.5/3 秒那几次做了没有
static void ReuseSearchWebClear(UIView *wk, UIView *root) {
    ReuseSearchWebClearNative(wk, root);
    NSMutableDictionary *stt = objc_getAssociatedObject(wk, &kReuseWebClearKey);
    if (![stt isKindOfClass:[NSMutableDictionary class]]) { stt = [NSMutableDictionary dictionary]; objc_setAssociatedObject(wk, &kReuseWebClearKey, stt, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (!stt[@"under"]) {
        stt[@"under"] = @YES;
        @try { [wk setValue:[UIColor clearColor] forKey:@"underPageBackgroundColor"]; } @catch (__unused NSException *e) {}   // iOS 15+ 才有，旧系统抛异常就算了
    }
    NSString *url = nil; BOOL loading = NO;
    @try { url = [[wk valueForKey:@"URL"] description]; loading = [[wk valueForKey:@"loading"] boolValue]; } @catch (__unused NSException *e) {}
    CFTimeInterval now = CACurrentMediaTime();
    BOOL wasLoading = [stt[@"loading"] boolValue];
    stt[@"loading"] = @(loading);
    NSString *why = nil;
    if (!stt[@"t0"]) why = @"appear";
    else if (url.length && ![stt[@"url"] isEqualToString:url]) why = @"url";
    else if (wasLoading && !loading) why = @"loaded";
    if (why) {
        stt[@"t0"] = @(now); stt[@"done"] = @0; stt[@"url"] = url ?: @"";
        if (url.length) ReuseSearchWebEval(wk, ReuseSearchWebClearJS(), why);
        return;
    }
    if (!url.length) { if (!stt[@"t0"]) stt[@"t0"] = @(now); return; }
    double dt = now - [stt[@"t0"] doubleValue];
    NSInteger done = [stt[@"done"] integerValue];
    double stages[3] = {0.5, 1.5, 3.0};
    for (int i = 0; i < 3; i++) {
        if ((done & (1 << i)) || dt < stages[i]) continue;
        done |= (1 << i);
        stt[@"done"] = @(done);
        ReuseSearchWebEval(wk, ReuseSearchWebClearJS(), [NSString stringWithFormat:@"%.1fs", stages[i]]);
        if (i == 2) ReuseSearchWebEval(wk, ReuseSearchWebWhiteJS(), @"white");
        break;
    }
}
// 第一层功能子页等：只找 WKWebView 处理，别的不动
static void ReuseSearchClearWebIn(UIView *root) {
    if (!root) return;
    Class wk = NSClassFromString(@"WKWebView");
    if (!wk) return;
    NSMutableArray *st = [NSMutableArray arrayWithObject:root];
    int gd = 0;
    while (st.count && gd++ < 800) {
        UIView *v = st.lastObject; [st removeLastObject];
        if (v.hidden || (v.tag >= 9431 && v.tag <= 9466)) continue;
        if ([v isKindOfClass:wk]) { ReuseSearchWebClear(v, root); continue; }
        if ([v isKindOfClass:[UITableViewCell class]] || [v isKindOfClass:[UICollectionViewCell class]]) continue;
        [st addObjectsFromArray:v.subviews];
    }
}
static void ReuseSearchClearWhite(UIView *root) {
    if (!root) return;
    CGFloat W = root.bounds.size.width;
    Class wk = NSClassFromString(@"WKWebView");
    NSMutableArray *st = [NSMutableArray arrayWithObject:root];
    int gd = 0;
    while (st.count && gd++ < 1500) {
        UIView *v = st.lastObject; [st removeLastObject];
        if (v.hidden || (v.tag >= 9431 && v.tag <= 9466)) continue;
        if (wk && [v isKindOfClass:wk]) { ReuseSearchWebClear(v, root); continue; }   // r18
        [st addObjectsFromArray:v.subviews];
        if ([v isKindOfClass:[UILabel class]] || [v isKindOfClass:[UIButton class]] || [v isKindOfClass:[UIImageView class]] || [v isKindOfClass:[UITextField class]] || [v isKindOfClass:[UITextView class]]) continue;
        if (v == root || v.bounds.size.width < W * 0.6 || v.bounds.size.height < 44) continue;
        if (ReuseIsWhiteish(v.backgroundColor)) v.backgroundColor = [UIColor clearColor];
        else if (v.layer.backgroundColor && ReuseIsWhiteish([UIColor colorWithCGColor:v.layer.backgroundColor])) v.layer.backgroundColor = NULL;
    }
}
// r17：右上角按钮的图：customView 里的 UIButton 的图 > 里面的图片 > item.image
static UIImage *ReuseSearchItemImage(UIBarButtonItem *it, UIButton *alt) {
    UIButton *b = alt;
    UIView *cv = it.customView;
    if (!b && [cv isKindOfClass:[UIButton class]]) b = (UIButton *)cv;
    if (!b) for (UIView *sv in cv.subviews) if ([sv isKindOfClass:[UIButton class]]) { b = (UIButton *)sv; break; }
    UIImage *im = [b imageForState:UIControlStateNormal] ?: b.currentImage;
    if (!im && cv) for (UIView *sv in cv.subviews) if ([sv isKindOfClass:[UIImageView class]] && ((UIImageView *)sv).image) { im = ((UIImageView *)sv).image; break; }
    if (!im && alt) for (UIView *sv in alt.subviews) if ([sv isKindOfClass:[UIImageView class]] && ((UIImageView *)sv).image) { im = ((UIImageView *)sv).image; break; }
    return im ?: it.image;
}
static UIView *ReuseSearchGlassCapsule(void) {
    UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
    UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:g];
    gv.userInteractionEnabled = NO; gv.clipsToBounds = YES; gv.tag = 9452;
    gv.layer.cornerCurve = kCACornerCurveContinuous;
    gv.layer.borderWidth = 0.5;
    gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
    return gv;
}
static BOOL gReuseSearchUserClosed = NO;   // r16：是我们的 ✕ / ‹ / 下拉关的（不是「定位到聊天位置」）
static NSString *gReuseSearchLastCategory = nil;   // r16：最近打开的第一层功能子页标题（回到查找时重新打开）
// r22：clean = 右滑 / 滑出返回：上一页已经满不透明度露出来了，盖一张当前截图、无动画 pop、两帧后直接拿掉（不交叉淡入）
// r25：设备上收尾闪一下（r24 日志 `search pop backing live=0 effect=UIGlassEffect snap=1 glass=4`、`live=0 effect=none snap=1 full=1`）：
// 0.05 秒后就拿掉垫的那组，真上一页这时还没画出来（一帧空档 / 合成不对）。改为：pop 之后马上把上一页真视图（导航顶上那页；回主面板时还有
// 面板根视图、它的容器、大玻璃）取消隐藏、layoutIfNeeded；下一轮（pop 的 CATransaction 已经提交）确认它在窗口里、看得见、有尺寸
// （不行就每帧再看，最多 8 帧），再在一个 CATransaction 里 0.12 秒淡出拿掉垫的那组。诊断 `search pop end swap gap= bgMatch= wait=`。
static UIView *ReuseSearchPopPrevView(UINavigationController *nav) {
    UIViewController *top = nav.topViewController;
    return top.isViewLoaded ? top.view : nil;
}
static void ReuseSearchPopEndPrepare(UINavigationController *nav) {
    if (!nav) return;
    NSMutableArray *views = [NSMutableArray array];
    UIViewController *top = nav.topViewController;
    if (top.isViewLoaded) [views addObject:top.view];
    if (![top isKindOfClass:[ReuseSearchCardHost class]]) {
        UIViewController *sv = gReuseSearchSheetVC;
        if (sv.isViewLoaded) { [views addObject:sv.view]; if (sv.view.superview) [views addObject:sv.view.superview]; }
        if (gReuseSearchSheetBg) [views addObject:gReuseSearchSheetBg];
    }
    [nav.view setNeedsLayout];
    [nav.view layoutIfNeeded];
    for (UIView *v in views) { if (v.hidden) v.hidden = NO; [v layoutIfNeeded]; }
}
static void ReuseSearchPopEndSwapTry(UIView *ov, UINavigationController *nav, NSString *bgMatch, int tries) {
    UIView *pv = ReuseSearchPopPrevView(nav);
    BOOL ready = pv && pv.window && !pv.hidden && pv.alpha > 0.01 && pv.bounds.size.width > 1 && pv.bounds.size.height > 1;
    if (!ready && tries < 8 && nav && (!ov || ov.superview)) {
        __weak UINavigationController *wnav = nav;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(NSEC_PER_SEC / 60)), dispatch_get_main_queue(), ^{
            ReuseSearchPopEndSwapTry(ov, wnav, bgMatch, tries + 1);
        });
        return;
    }
    static int nlog = 0;
    if (nlog < 30) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search pop end swap gap=%d bgMatch=%@ wait=%d cover=%d prev=%@", ready ? 0 : 1, bgMatch ?: @"?", tries, ov != nil, pv ? NSStringFromClass([nav.topViewController class]) : @"none"]); }
    if (!ov) return;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [ov removeFromSuperview]; }];
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{ ov.alpha = 0; } completion:nil];
    [CATransaction commit];
}
static void ReuseSearchPopEndSwap(UIView *ov, UINavigationController *nav, NSString *bgMatch) {
    ReuseSearchPopEndPrepare(nav);
    __weak UINavigationController *wnav = nav;
    dispatch_async(dispatch_get_main_queue(), ^{ ReuseSearchPopEndSwapTry(ov, wnav, bgMatch, 0); });
}
static void ReuseSearchCardHostPopEx(ReuseSearchCardHost *h, BOOL all, BOOL clean, void (^then)(void));
static void ReuseSearchCardHostPop(ReuseSearchCardHost *h, BOOL all, void (^then)(void)) { ReuseSearchCardHostPopEx(h, all, NO, then); }
static void ReuseSearchCardHostPopClean(ReuseSearchCardHost *h) {
    ReuseDiagLog([NSString stringWithFormat:@"search pop transition clean dim=0 shadow=0 via=card prev=%d cls=%@", h.prevSnap != nil ? 1 : 0, NSStringFromClass([h.inner class])]);
    ReuseSearchCardHostPopEx(h, NO, YES, nil);
}
static void ReuseSearchCardHostPopEx(ReuseSearchCardHost *h, BOOL all, BOOL clean, void (^then)(void)) {
    UINavigationController *nav = h.navigationController;
    if (!nav) { if (then) then(); return; }
    // r23：右滑 / 滑出返回（clean）：下面已经是上一页的真视图（或同样的真玻璃重建）时不盖截图（截图的模糊比实时的弱，会跳一下）
    BOOL skipCover = NO;
    // r25：垫的和真上一页的玻璃是不是同一种（live = 用的就是真视图；main 面板比 effect 类；整窗截图 = snap）
    NSString *bgMatch = @"na";
    if (clean) {
        if (h.prevLive) bgMatch = @"live";
        else if (h.prevBack && h.prevBack.superview == h.view) {
            NSString *cur = [gReuseSearchSheetBg isKindOfClass:[UIVisualEffectView class]] ? ReuseEffectDesc(((UIVisualEffectView *)gReuseSearchSheetBg).effect) : @"none";
            bgMatch = [cur isEqualToString:h.prevEffectCls ?: @""] ? @"1" : [NSString stringWithFormat:@"0(%@/%@)", h.prevEffectCls ?: @"?", cur];
        } else if (h.prevView.superview == h.view) bgMatch = @"snap";
    }
    UIView *ov = clean ? [h popCover:&skipCover] : nil;
    if (clean && h.popNoCover) { skipCover = YES; ov = nil; bgMatch = @"live-main"; }   // r26：主面板真视图已经搬到窗口上，什么都不盖
    if (!skipCover) ov = ReuseSearchFadeBegin(h.view.window);
    ReuseDiagLog([NSString stringWithFormat:@"search sub page back: card pop all=%d depth=%lu", all, (unsigned long)nav.viewControllers.count]);
    NSArray *vcs = nav.viewControllers;
    UIViewController *target = nil;
    if (all) {
        // r16：子页里还有更深的页（也在卡片里）：一次退到第一层卡片之前
        for (NSUInteger i = 0; i < vcs.count; i++) if ([vcs[i] isKindOfClass:[ReuseSearchCardHost class]]) { if (i > 0) target = vcs[i - 1]; break; }
    }
    if (target) [nav popToViewController:target animated:NO];
    else {
        if ([vcs containsObject:h] && nav.topViewController != h) [nav popToViewController:h animated:NO];
        [nav popViewControllerAnimated:NO];
    }
    if ([nav.topViewController isKindOfClass:[ReuseSearchCardHost class]]) {
        // 回到上一层卡片子页
        gReuseSearchNavSub = nav.topViewController;
        if (clean) ReuseSearchPopEndSwap(ov, nav, bgMatch); else ReuseSearchFadeEnd(ov);   // r25
        if (then) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), then);
        return;
    }
    gReuseSearchNavSub = nil;
    UIViewController *sv = gReuseSearchSheetVC;
    if (sv) { ReuseSearchSheetKeep(1000000); [[ReuseSearchSheetTicker shared] start]; }
    if (clean) ReuseSearchPopEndSwap(ov, nav, bgMatch); else ReuseSearchFadeEnd(ov);   // r25
    if (then) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), then);
}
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
static CGFloat ReuseSearchNoteFlutterClear(UIViewController *inr) {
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
        if (sv == fv || [fv isDescendantOfView:sv] || (sv.tag >= 9431 && sv.tag <= 9471)) continue;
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
    for (UIView *u = fv.superview; u; u = u.superview) if (u.tag == 9456) { cardC = u; break; }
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
        for (UIView *x in sup.subviews) if (x.tag == 9471) { shv = x; break; }
        if (!shv) {
            shv = [[UIView alloc] initWithFrame:CGRectZero];
            shv.tag = 9471; shv.userInteractionEnabled = NO; shv.backgroundColor = [UIColor clearColor];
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
static NSString *ReuseNoteKeysOf(id o) {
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
static NSString *ReuseNoteCap(NSString *s0) { return s0.length > 890 ? [s0 substringToIndex:890] : s0; }
static void ReuseNoteDataDiag(UIViewController *vc) {
    if (!vc) return;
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
static BOOL ReuseNoteNativeEnabled(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchNoteNative"]; }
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
static id ReuseObjGet(id o, NSString *name) {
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
static NSArray *ReuseObjArr(id o, NSArray *names) {
    for (NSString *n in names) {
        id v = ReuseObjGet(o, n);
        if ([v isKindOfClass:[NSOrderedSet class]]) v = [(NSOrderedSet *)v array];
        if ([v isKindOfClass:[NSArray class]] && [(NSArray *)v count]) return v;
    }
    return nil;
}
static void ReuseNoteCollect(NSArray *list, NSMutableArray *out, int depth) {
    for (id el in list) {
        if (out.count >= 300) return;
        NSArray *kids = depth < 2 ? ReuseObjArr(el, @[@"dataList", @"subDataList", @"recordDataList", @"dataItems", @"m_dataList", @"recordItems"]) : nil;
        if (kids.count && kids != list) ReuseNoteCollect(kids, out, depth + 1);
        else [out addObject:el];
    }
}
static NSString *ReuseNoteSizeText(long long b) {
    if (b <= 0) return nil;
    if (b >= 1024LL * 1024LL) return [NSString stringWithFormat:@"%.2fMB", (double)b / (1024.0 * 1024.0)];
    if (b >= 1024LL) return [NSString stringWithFormat:@"%.1fKB", (double)b / 1024.0];
    return [NSString stringWithFormat:@"%lldB", b];
}
// 一项 → @{kind: text/file/image/video, text, title, sender, fmt, size, path, thumb, type, obj}
static NSDictionary *ReuseNoteItemModel(id el) {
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
static NSArray *ReuseNoteSelCands(id o, Class stop) {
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
@interface ReuseNoteNativeTarget : NSObject
+ (instancetype)shared;
- (void)textPress:(UILongPressGestureRecognizer *)g;
- (void)fileTap:(UITapGestureRecognizer *)g;
@end
static char kReuseNoteTextKey, kReuseNoteItemKey;
static UIView *ReuseNoteFindFlutter(UIView *root) {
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
static BOOL ReuseSearchIsNoteList(UIViewController *inr) {
    UIViewController *top = [inr isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)inr topViewController] : inr;
    return top && [NSStringFromClass([top class]) containsString:@"MsgBrowserTab"];
}
// r26：主面板真视图从窗口上的那一组放回 presentation 容器（容器回到窗口里，或最多 40 帧）
static void ReuseMainLiveReturnTry(UIView *holder, NSArray *sorted, UIView *sup, int tries) {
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
@implementation ReuseSearchCardHost
- (instancetype)init { if ((self = [super init])) { self.hidesBottomBarWhenPushed = YES; } return self; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.navigationItem.hidesBackButton = YES;
    UIImageView *bd = [[UIImageView alloc] initWithImage:self.backdrop];
    bd.frame = self.view.bounds; bd.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    bd.userInteractionEnabled = YES; bd.tag = 9453;
    [self.view addSubview:bd];
    UIView *dim = [[UIView alloc] initWithFrame:self.view.bounds];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.22]; dim.tag = 9454;
    [self.view addSubview:dim];
    // r22：卡片自带一层不透明底（同一张聊天截图 + 同样的暗层，按屏幕位置对齐，静止时和下面完全一样），跟着卡片右滑移动：
    // 右滑 / 返回时下面垫的上一页不会从半透明的玻璃里透出来
    if (!self.plain) {
        UIView *cb = [[UIView alloc] initWithFrame:CGRectZero];
        cb.tag = 9469; cb.userInteractionEnabled = NO; cb.clipsToBounds = YES;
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
    UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:ReuseSearchPanelGlassEffect()];
    ReuseSearchPanelGlassApply(bg);   // r26：和主面板同一套
    bg.userInteractionEnabled = NO; bg.clipsToBounds = YES; bg.tag = 9455;
    bg.layer.cornerCurve = kCACornerCurveContinuous;
    [self.view addSubview:bg]; self.bg = bg;
    UIView *content = [[UIView alloc] initWithFrame:CGRectZero];
    content.clipsToBounds = YES; content.tag = 9456;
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
    self.backBtn = ReuseSearchGlassButton(@"chevron.left", 9450);
    [self.backBtn addTarget:self action:@selector(back) forControlEvents:UIControlEventTouchUpInside];
    self.closeBtn = ReuseSearchGlassButton(@"xmark", 9451);
    [self.closeBtn addTarget:self action:@selector(closeAll) forControlEvents:UIControlEventTouchUpInside];
    UILabel *tl = [UILabel new];
    tl.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    tl.textColor = [UIColor labelColor]; tl.textAlignment = NSTextAlignmentCenter; tl.tag = 9457;
    self.titleLabel = tl;
    self.titleGlass = ReuseSearchGlassCapsule();   // r16：标题后面也垫玻璃胶囊
    self.rightGlass = ReuseSearchGlassCapsule();
    self.rightBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.rightBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.rightBtn.tintColor = [UIColor labelColor]; self.rightBtn.tag = 9458;
    [self.rightBtn addTarget:self action:@selector(right) forControlEvents:UIControlEventTouchUpInside];
    self.leftGlass = ReuseSearchGlassCapsule();
    self.leftBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.leftBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.leftBtn.tintColor = [UIColor labelColor]; self.leftBtn.tag = 9459;
    [self.leftBtn addTarget:self action:@selector(left) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *x in @[self.titleGlass, tl, self.rightGlass, self.rightBtn, self.leftGlass, self.leftBtn, self.backBtn, self.closeBtn]) [self.view addSubview:x];
    if (!self.plain) ReuseSearchSwipeInstall(self.view);   // r17：面板右滑返回（开关默认关，关着时手势不接触摸）
    [self refresh];
}
- (NSString *)title { return self.inner.title; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.swiping) return;   // r17：右滑跟手时不重写 frame（会把平移抵消掉）
    CGRect P = ReuseSearchSheetPanelRect(self.view);
    CGFloat R = ReuseSearchSheetRadius();
    ReuseSetFrameIfNeeded(self.bg, P);
    if (fabs(self.bg.layer.cornerRadius - R) > 0.1) self.bg.layer.cornerRadius = R;
    UIView *cb = self.cardBack;
    if (cb) {
        ReuseSetFrameIfNeeded(cb, P);
        if (fabs(cb.layer.cornerRadius - R) > 0.1) cb.layer.cornerRadius = R;
        CGRect bf = CGRectOffset(self.view.bounds, -P.origin.x, -P.origin.y);
        for (UIView *x in cb.subviews) ReuseSetFrameIfNeeded(x, bf);
    }
    CGFloat barH = 68;   // r15：顶栏按钮 48 点，上下各 10
    BOOL embedChat = [self isEmbedChat];
    // r22：套进来的聊天页铺满整张卡片（顶栏那一截不再是玻璃底的灰条，只留浮着的玻璃按钮），四角都圆
    CGRect cf = embedChat ? P : CGRectMake(P.origin.x, P.origin.y + barH, P.size.width, P.size.height - barH);
    ReuseSetFrameIfNeeded(self.content, cf);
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
        if (!ReuseRectNear(iv.frame, nw)) iv.frame = nw;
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
            ReuseDiagLog([NSString stringWithFormat:@"search sub page gap %.0f safe=%.0f", gap, iv.safeAreaInsets.top]);
        }
    } else if (fabs(gap - self.topGap) > 2) {
        if (self.gapCandN > 0 && fabs(gap - self.gapCand) <= 2) self.gapCandN++;
        else { self.gapCand = gap; self.gapCandN = 1; }
        if (self.gapCandN >= 3) {
            if (self.jitterN++ < 8) ReuseDiagLog([NSString stringWithFormat:@"search sub jitter gap %.0f -> %.0f (held 3 ticks) %@", self.topGap, gap, NSStringFromClass([inr class])]);
            self.topGap = gap; self.gapCandN = 0;
        }
    } else self.gapCandN = 0;
    CGRect want = CGRectMake(0, -self.topGap, cs.width, cs.height + self.topGap);
    if (!ReuseRectNear(iv.frame, want)) iv.frame = want;
}
- (void)layoutBar {
    CGRect P = ReuseSearchSheetPanelRect(self.view);
    // r15：三个控件 48 点高，两侧 16 点，同一条中线
    CGFloat midY = P.origin.y + 34, B = 48, M = 16;
    if (self.swiping) return;   // r17：右滑跟手时不重写 frame
    ReuseSetFrameIfNeeded(self.backBtn, CGRectMake(P.origin.x + M, midY - B / 2.0, B, B));
    ReuseSetFrameIfNeeded(self.leftBtn, self.backBtn.frame);
    // r17：✕ 每一层都在；微信右上角有按钮时，做成 ✕ 左边的玻璃圆按钮（只有文字时是胶囊）
    CGRect xf = CGRectMake(CGRectGetMaxX(P) - M - B, midY - B / 2.0, B, B);
    ReuseSetFrameIfNeeded(self.closeBtn, xf);
    CGFloat rw = 0;
    if (!self.rightBtn.hidden) {
        BOOL textOnly = [self.rightBtn titleForState:UIControlStateNormal].length > 0 && ![self.rightBtn imageForState:UIControlStateNormal];
        if (textOnly) { CGSize s = [self.rightBtn sizeThatFits:CGSizeMake(160, B)]; rw = MAX(64, MIN(140, s.width + 32)); }
        else rw = B;
        ReuseSetFrameIfNeeded(self.rightBtn, CGRectMake(xf.origin.x - 12 - rw, midY - B / 2.0, rw, B));
        ReuseSetFrameIfNeeded(self.rightGlass, self.rightBtn.frame);
        if (fabs(self.rightGlass.layer.cornerRadius - B / 2.0) > 0.1) self.rightGlass.layer.cornerRadius = B / 2.0;
    }
    if (self.rightGlass.hidden != self.rightBtn.hidden) self.rightGlass.hidden = self.rightBtn.hidden;
    if (!self.leftBtn.hidden) {
        CGSize s = [self.leftBtn sizeThatFits:CGSizeMake(160, B)];
        CGFloat lw = MAX(64, MIN(120, s.width + 32));
        ReuseSetFrameIfNeeded(self.leftBtn, CGRectMake(P.origin.x + M, midY - B / 2.0, lw, B));
        ReuseSetFrameIfNeeded(self.leftGlass, self.leftBtn.frame);
        if (fabs(self.leftGlass.layer.cornerRadius - B / 2.0) > 0.1) self.leftGlass.layer.cornerRadius = B / 2.0;
    }
    if (self.leftGlass.hidden != self.leftBtn.hidden) self.leftGlass.hidden = self.leftBtn.hidden;
    if (self.backBtn.hidden != !self.leftBtn.hidden) self.backBtn.hidden = !self.leftBtn.hidden;
    CGFloat rightSide = self.rightBtn.hidden ? B : B + 12 + rw;
    CGFloat side = MAX(rightSide, self.leftBtn.hidden ? B : self.leftBtn.frame.size.width) + M + 12;
    ReuseSetFrameIfNeeded(self.titleLabel, CGRectMake(P.origin.x + side, midY - 14, P.size.width - side * 2, 28));
    // r16：标题胶囊：48 点高、和 ‹ ✕ 同一中线，宽 = 文字 + 32，左右离两边按钮至少 12 点
    NSString *tt = self.titleLabel.text;
    if (tt.length) {
        CGFloat avail = MAX(48, P.size.width - side * 2);
        CGFloat tw = [tt sizeWithAttributes:@{NSFontAttributeName: self.titleLabel.font}].width;
        CGFloat gw = MIN(avail, ceil(tw) + 32);
        CGRect gf = CGRectMake(CGRectGetMidX(P) - gw / 2.0, midY - B / 2.0, gw, B);
        if (!CGRectEqualToRect(self.titleGlass.frame, gf)) { self.titleGlass.frame = gf; self.titleGlass.layer.cornerRadius = B / 2.0; }
        CGRect lf = CGRectInset(gf, 14, 0); lf.origin.y = midY - 14; lf.size.height = 28;
        ReuseSetFrameIfNeeded(self.titleLabel, lf);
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
        if (x.tag >= 9431 && x.tag <= 9466) continue;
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
        ReuseDiagLog([NSString stringWithFormat:@"search sub nav hidden %@ in %@ title=%@ right=%d", NSStringFromClass([found class]), NSStringFromClass([inr class]), self.fakeTitle, self.fakeRight != nil]);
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
static char kReuseMemOrigKey;
// r22：r21 日志 ChatRoomMemMsgListViewController.m_arrMsg(__NSArrayM n=21 el=MainFrameCellData txt=0)：元素是 MainFrameCellData，
// r20/r21 的键（content/msgContent/text…）一个都读不到。改为：属性能响应就 KVC 读，否则按实例变量名（含下划线前缀）直接读对象类型的实例变量；
// 先读直接文字（m_nsContent / m_nsMessage / m_attrString / m_nsDetail / content / detail …），再进一层消息对象（m_msgWrap / msgWrap …）读 m_nsContent / m_nsPushContent。
// 群消息内容开头的「wxid_xxx:\n」去掉；看着像 XML 的（<msg / <?xml）先试别的键。
static NSString *gReuseMemTextVia = nil;   // 最近一次读到文字用的键（诊断）
static id ReuseMemReadKey(id o, NSString *k) {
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
static NSString *ReuseMemCleanText(NSString *t) {
    if (!t.length) return nil;
    NSRange r = [t rangeOfString:@":\n"];
    if (r.location != NSNotFound && r.location > 0 && r.location <= 64) {
        NSString *pre = [t substringToIndex:r.location];
        if ([pre rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location == NSNotFound) t = [t substringFromIndex:r.location + r.length];
    }
    return t.length ? t : nil;
}
static BOOL ReuseMemLooksXML(NSString *t) {
    NSString *h = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [h hasPrefix:@"<msg"] || [h hasPrefix:@"<?xml"] || [h hasPrefix:@"<sysmsg"] || [h hasPrefix:@"<voipmsg"];
}
static NSString *ReuseMemStr(id v) {
    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
    if ([v isKindOfClass:[NSAttributedString class]] && [(NSAttributedString *)v length]) return [(NSAttributedString *)v string];
    return nil;
}
// r23：设备上 MainFrameCellData 的文字在 _m_textForMessageLabel / _m_textForNameLabel（__NSCFString）。
// 按实例变量名直接读（object_getIvar，先带下划线、再不带），必须是 NSString / NSAttributedString（取 .string）；
// 读不到再试同名属性（响应选择器才 KVC，@try 包着）。via 返回用的名字。
static NSString *ReuseMemLabelField(id o, NSString *name, NSString **via) {
    if (!o || !name.length) return nil;
    if ([o isKindOfClass:[NSString class]] || [o isKindOfClass:[UIView class]] || [o isKindOfClass:[NSNumber class]] || [o isKindOfClass:[NSArray class]] || [o isKindOfClass:[NSDictionary class]]) return nil;
    for (NSString *ivn in @[[@"_" stringByAppendingString:name], name]) {
        Ivar iv = class_getInstanceVariable([o class], ivn.UTF8String);
        if (!iv) continue;
        const char *ty = ivar_getTypeEncoding(iv);
        if (!ty || ty[0] != '@') continue;
        id v = nil;
        @try { v = object_getIvar(o, iv); } @catch (__unused NSException *e) { v = nil; }
        NSString *t = ReuseMemStr(v);
        if (t.length) { if (via) *via = ivn; return t; }
    }
    if ([o respondsToSelector:NSSelectorFromString(name)]) {
        id v = nil;
        @try { v = [o valueForKey:name]; } @catch (__unused NSException *e) { v = nil; }
        NSString *t = ReuseMemStr(v);
        if (t.length) { if (via) *via = [name stringByAppendingString:@"(kvc)"]; return t; }
    }
    return nil;
}
static NSString *ReuseMemItemTextVia(id o, int depth, NSString **via) {
    if (!o || depth > 1) return nil;
    if ([o isKindOfClass:[NSString class]]) { if (via) *via = @"self"; return o; }
    if ([o isKindOfClass:[UIView class]] || [o isKindOfClass:[NSNumber class]] || [o isKindOfClass:[NSArray class]] || [o isKindOfClass:[NSDictionary class]]) return nil;
    if (depth == 0) {
        // r23：放最前面：消息文字，再名字
        for (NSString *k in @[@"m_textForMessageLabel", @"m_textForNameLabel"]) {
            NSString *lv = nil;
            NSString *t = ReuseMemCleanText(ReuseMemLabelField(o, k, &lv));
            if (t.length) { if (via) *via = lv ?: k; return t; }
        }
    }
    NSArray *direct = depth == 0 ? @[@"m_nsContent", @"m_nsMessage", @"m_attrString", @"m_nsDetail", @"content", @"detail", @"msgContent", @"text", @"summary"]
                                 : @[@"m_nsContent", @"m_nsPushContent", @"m_nsMessage", @"content", @"msgContent", @"text", @"summary"];
    NSString *xmlFallback = nil, *xmlVia = nil;
    for (NSString *k in direct) {
        NSString *t = ReuseMemCleanText(ReuseMemStr(ReuseMemReadKey(o, k)));
        if (!t.length) continue;
        if (ReuseMemLooksXML(t)) { if (!xmlFallback) { xmlFallback = t; xmlVia = k; } continue; }
        if (via) *via = k;
        return t;
    }
    if (depth == 0) for (NSString *k in @[@"m_msgWrap", @"msgWrap", @"m_wrap", @"wrap", @"messageWrap", @"m_oMsgWrap", @"message", @"msg", @"msgData"]) {
        id v = ReuseMemReadKey(o, k);
        if (!v || [v isKindOfClass:[NSString class]]) continue;
        NSString *sub = nil;
        NSString *t = ReuseMemItemTextVia(v, depth + 1, &sub);
        if (t.length) { if (via) *via = [NSString stringWithFormat:@"%@.%@", k, sub ?: @"?"]; return t; }
    }
    if (xmlFallback.length) { if (via) *via = [xmlVia stringByAppendingString:@"(xml)"]; return xmlFallback; }
    return nil;
}
static NSString *ReuseMemItemText(id o, int depth) {
    NSString *via = nil;
    NSString *t = ReuseMemItemTextVia(o, depth, &via);
    if (t.length && via) gReuseMemTextVia = via;
    return t;
}
// r23：筛选：消息文字或名字（_m_textForMessageLabel / _m_textForNameLabel）任一包含关键字（不分大小写）；
// 两个都读不到才用老键（ReuseMemItemText）。via 返回读到文字用的键。
static BOOL ReuseMemItemMatches(id o, NSString *q, NSString **via) {
    if (!q.length) return YES;
    NSString *mv = nil, *nv = nil;
    NSString *msg = ReuseMemCleanText(ReuseMemLabelField(o, @"m_textForMessageLabel", &mv));
    NSString *name = ReuseMemLabelField(o, @"m_textForNameLabel", &nv);
    if (msg.length || name.length) {
        if (via) *via = msg.length ? mv : nv;
        if (msg.length && [msg rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
        if (name.length && [name rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) { if (via) *via = nv; return YES; }
        return NO;
    }
    NSString *ov = nil;
    NSString *t = ReuseMemItemTextVia(o, 0, &ov);
    if (via) *via = ov;
    return t.length && [t rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound;
}
// 第一个元素的实例变量名和类（每次打开成员消息页记一次）
static NSString *ReuseMemIvarDump(id o) {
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
static BOOL ReuseMemArrayUsable(NSArray *a) {
    if (![a isKindOfClass:[NSArray class]] || !a.count) return NO;
    NSUInteger n = MIN((NSUInteger)8, a.count), ok = 0;
    for (NSUInteger i = 0; i < n; i++) {
        id o = a[i];
        if ([o isKindOfClass:[UIView class]]) return NO;
        if (ReuseMemItemText(o, 0).length) ok++;
    }
    return ok > 0;
}
static void ReuseMemObjectArrays(id owner, NSMutableArray *out) {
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
static NSArray *ReuseMemPlainOwners(id top, UITableView *tbl) {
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
static NSString *ReuseMemCellText(UITableViewCell *cl) {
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
static UIImage *ReuseMemHeadImage(UIView *hv) {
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
static BOOL ReuseImageNonEmpty(UIImage *im) {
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
static UIImage *ReuseLayerImage(CALayer *ly, int depth) {
    if (!ly || depth > 2) return nil;
    id c = ly.contents;
    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) {
        UIImage *im = [UIImage imageWithCGImage:(__bridge CGImageRef)c];
        if (ReuseImageNonEmpty(im)) return im;
    }
    for (CALayer *sl in ly.sublayers) {
        UIImage *im = ReuseLayerImage(sl, depth + 1);
        if (im) return im;
    }
    return nil;
}
// r21：头像按顺序取：① MMHeadImageView 里 UIImageView 子视图的图（非空）② 图层 contents（含 2 层子图层）③ 把头像视图截一张图
static UIImage *ReuseMemHeadImageR21(UIView *hv, NSString **via) {
    if (!hv) return nil;
    NSMutableArray *st = [NSMutableArray arrayWithObject:hv];
    int gd = 0;
    while (st.count && gd++ < 40) {
        UIView *x = st.lastObject; [st removeLastObject];
        if ([x isKindOfClass:[UIImageView class]] && !x.hidden && x.alpha > 0.01) {
            UIImage *im = ((UIImageView *)x).image;
            if (ReuseImageNonEmpty(im) && x.bounds.size.width >= 12) { if (via) *via = @"imageview"; return im; }
        }
        [st addObjectsFromArray:x.subviews];
    }
    UIImage *li = ReuseLayerImage(hv.layer, 0);
    if (li) { if (via) *via = @"layer"; return li; }
    if (hv.window && hv.bounds.size.width >= 12 && hv.bounds.size.height >= 12) {
        UIImage *snap = nil;
        @try {
            UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:hv.bounds.size];
            snap = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
                [hv drawViewHierarchyInRect:hv.bounds afterScreenUpdates:NO];
            }];
        } @catch (__unused NSException *e) { snap = nil; }
        if (ReuseImageNonEmpty(snap)) { if (via) *via = @"snapshot"; return snap; }
    }
    // r20 的老办法（image 属性 / 按钮图）兜底，同样要非空
    UIImage *old = ReuseMemHeadImage(hv);
    if (ReuseImageNonEmpty(old)) { if (via) *via = @"legacy"; return old; }
    return nil;
}
static UIView *ReuseSearchFindAvatarIn(UIView *root) {
    if (!root) return nil;
    Class hc = NSClassFromString(@"MMHeadImageView");
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
    int gd = 0;
    UIView *sq = nil;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag >= 9431 && x.tag <= 9466) continue;
        if ((hc && [x isKindOfClass:hc]) || [NSStringFromClass([x class]) containsString:@"HeadImage"]) return x;
        CGSize z = x.bounds.size;
        if (!sq && x != root && [x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image && z.width >= 20 && z.width <= 64 && fabs(z.width - z.height) <= 4) sq = x;
        if (d < 5) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
    return sq;
}
// 兜底路径：hook 表格代理类的 tableView:heightForRowAtIndexPath:
static __weak ReuseSearchCardHost *gReuseMemFBHost = nil;
static NSMutableDictionary *gReuseMemHeightOrig = nil;   // 类名 -> 原实现（NSValue 指针）
static CGFloat ReuseMemHeightHook(id self_, SEL cmd, UITableView *tv, NSIndexPath *ip) {
    ReuseSearchCardHost *h = gReuseMemFBHost;
    if (h && tv == h.memberTable && h.memberQuery.length && [h.memberHiddenRows containsObject:ip]) return 0;
    IMP orig = NULL;
    for (Class k = object_getClass(self_); k && !orig; k = class_getSuperclass(k)) orig = (IMP)[gReuseMemHeightOrig[NSStringFromClass(k)] pointerValue];
    if (orig && orig != (IMP)&ReuseMemHeightHook) return ((CGFloat (*)(id, SEL, UITableView *, NSIndexPath *))orig)(self_, cmd, tv, ip);
    return tv.rowHeight != 0 ? tv.rowHeight : 44;   // 没有原实现：表格自己的行高（含自动行高）
}
static BOOL ReuseMemInstallHeightHook(UITableView *tbl) {
    id d = tbl.delegate;
    if (!d) return NO;
    if (!gReuseMemHeightOrig) gReuseMemHeightOrig = [NSMutableDictionary dictionary];
    Class cls = object_getClass(d);
    NSString *cn = NSStringFromClass(cls);
    if (gReuseMemHeightOrig[cn]) return YES;
    SEL sel = @selector(tableView:heightForRowAtIndexPath:);
    BOOL responded = [d respondsToSelector:sel];
    // 这个类自己实现了：直接换实现；继承来的：在这个类上加一个，原实现 = 父类的；都没有：加一个，再把代理重设一次让表格重新查询
    BOOL own = NO;
    unsigned int mc = 0;
    Method *ml = class_copyMethodList(cls, &mc);
    for (unsigned int i = 0; i < mc; i++) if (method_getName(ml[i]) == sel) { own = YES; gReuseMemHeightOrig[cn] = [NSValue valueWithPointer:(const void *)method_setImplementation(ml[i], (IMP)&ReuseMemHeightHook)]; break; }
    if (ml) free(ml);
    if (!own) {
        Method sm = responded ? class_getInstanceMethod(class_getSuperclass(cls), sel) : NULL;
        IMP orig = sm ? method_getImplementation(sm) : NULL;
        if (!class_addMethod(cls, sel, (IMP)&ReuseMemHeightHook, sm ? method_getTypeEncoding(sm) : "d@:@@")) return NO;
        gReuseMemHeightOrig[cn] = [NSValue valueWithPointer:(const void *)orig];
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
        [owners addObjectsFromArray:ReuseMemPlainOwners(top, tbl)];
        // r21：再往下一层：数据源 / 逻辑对象自己的普通对象实例变量（消息数组常在它们里面）
        NSArray *lvl1 = [owners copy];
        for (id o in lvl1) {
            if (o == top || owners.count >= 40) continue;
            for (id o2 in ReuseMemPlainOwners(o, nil)) { if (owners.count < 40 && ![owners containsObject:o2]) [owners addObject:o2]; }
        }
        for (id o in owners) ReuseMemObjectArrays(o, cands);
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
            [ms appendFormat:@" %@.%s(%@ n=%lu el=%@ txt=%d)", NSStringFromClass([c[0] class]), nm ? nm : "?", NSStringFromClass([arr class]), (unsigned long)arr.count, first ? NSStringFromClass([first class]) : @"-", ReuseMemArrayUsable(arr) ? 1 : 0];
        }
        ReuseDiagLog(ms.length > 2500 ? [ms substringToIndex:2500] : ms);
    }
    // r22：m_arrMsg（元素 MainFrameCellData）的第一个元素：实例变量名和类记一次
    if (!self.memberElLogged) {
        for (NSArray *c in cands) {
            const char *nm0 = ivar_getName((Ivar)[(NSValue *)c[1] pointerValue]);
            NSArray *arr0 = c[2];
            if (!nm0 || strcmp(nm0, "m_arrMsg") != 0 || !arr0.count) continue;
            self.memberElLogged = YES;
            NSString *dump = nil;
            @try { dump = ReuseMemIvarDump(arr0[0]); } @catch (__unused NSException *e) { dump = @"exc"; }
            NSString *line = [@"search member el ivars " stringByAppendingString:dump ?: @"?"];
            ReuseDiagLog(line.length > 2000 ? [line substringToIndex:2000] : line);
            break;
        }
    }
    NSArray *best = nil; BOOL bestMatch = NO, bestNamed = NO;
    for (NSArray *c in cands) {
        NSArray *arr = c[2];
        if (!ReuseMemArrayUsable(arr)) continue;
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
    objc_setAssociatedObject(owner, &kReuseMemOrigKey, origs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    self.memberPath = @"data";
    const char *nm = ivar_getName(iv);
    self.memberDataDesc = [NSString stringWithFormat:@"%@.%s n=%lu rows=%ld match=%d par=%lu", NSStringFromClass([owner class]), nm ? nm : "?", (unsigned long)arr.count, (long)rows, bestMatch, (unsigned long)(ptrs.count - 1)];
    NSUInteger okN = 0;
    for (id o in arr) if (ReuseMemItemText(o, 0).length) okN++;
    ReuseDiagLog([NSString stringWithFormat:@"search member data via=%@ n=%lu hit=- txt=%lu (scan %@)", gReuseMemTextVia ?: @"?", (unsigned long)arr.count, (unsigned long)okN, self.memberDataDesc]);
}
// 把当前实例变量里的值换回原数组（我们写进去的还在才换；微信自己换过就留它的）
- (void)memberPutBack {
    id owner = self.memberOwner;
    NSArray *origs = owner ? objc_getAssociatedObject(owner, &kReuseMemOrigKey) : nil;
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
        if (gReuseMemFBHost == self) { gReuseMemFBHost = nil; [self.memberHiddenRows removeAllObjects]; [self.memberTable reloadData]; }
        for (UITableViewCell *cl in self.memberTable.visibleCells) if (cl.hidden) cl.hidden = NO;
    } @catch (__unused NSException *e) {}
    self.memberQuery = nil;
}
- (BOOL)memberFilterData:(NSString *)q {
    id owner = self.memberOwner;
    UITableView *tbl = self.memberTable;
    NSArray *origs = owner ? objc_getAssociatedObject(owner, &kReuseMemOrigKey) : nil;
    if (!owner || !tbl || !origs.count) return NO;
    Ivar iv0 = (Ivar)[(NSValue *)self.memberIvarPtrs[0] pointerValue];
    id cur = object_getIvar(owner, iv0);
    if (cur && cur != origs[0] && (!self.memberFiltered || cur != self.memberFiltered[0]) && [cur isKindOfClass:[NSArray class]]) {
        // 微信自己换了数组（加载更多 / 刷新）：现在的就是新的原数组
        NSMutableArray *no = [NSMutableArray arrayWithObject:cur];
        for (NSUInteger i = 1; i < self.memberIvarPtrs.count; i++) { id c = object_getIvar(owner, (Ivar)[(NSValue *)self.memberIvarPtrs[i] pointerValue]); [no addObject:[c isKindOfClass:[NSArray class]] ? c : @[]]; }
        origs = no;
        objc_setAssociatedObject(owner, &kReuseMemOrigKey, origs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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
        BOOL hit = ReuseMemItemMatches(base[i], q, &v1);   // r23：消息文字或名字
        if (v1.length && (!useVia || hit)) useVia = v1;
        if (hit) [keep addIndex:i];
    }
    if (useVia.length) gReuseMemTextVia = useVia;
    static int nData = 0;
    if (nData < 30) { nData++; ReuseDiagLog([NSString stringWithFormat:@"search member data via=%@ n=%lu hit=%lu", gReuseMemTextVia ?: @"none", (unsigned long)base.count, (unsigned long)keep.count]); }   // r23：写回前就记（行数校验不对回兜底也有这条）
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
        ReuseDiagLog([NSString stringWithFormat:@"search member filter data mismatch rows=%ld want=%lu -> rows path", (long)n, (unsigned long)keep.count]);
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
    ReuseDiagLog([NSString stringWithFormat:@"search member filter q=%@ n=%lu/%lu path=%@", q ?: @"", (unsigned long)n, (unsigned long)total, self.memberPath ?: @"?"]);
}
- (void)memberCacheVisible {
    UITableView *tbl = self.memberTable;
    if (!tbl) return;
    if (!self.memberRowText) self.memberRowText = [NSMutableDictionary dictionary];
    for (UITableViewCell *cl in tbl.visibleCells) {
        NSIndexPath *ip = [tbl indexPathForCell:cl];
        if (!ip || cl.hidden || [self.memberHiddenRows containsObject:ip]) continue;
        NSString *t = ReuseMemCellText(cl);
        if (t.length) self.memberRowText[ip] = t;
    }
}
- (void)memberFilterRows:(NSString *)q {
    UITableView *tbl = self.memberTable;
    if (!tbl) return;
    if (!self.memberHiddenRows) self.memberHiddenRows = [NSMutableSet set];
    if (!ReuseMemInstallHeightHook(tbl)) { self.memberPath = @"none(hook failed)"; [self memberLogFilter:q shown:0 total:0]; return; }
    gReuseMemFBHost = self;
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
                    t = cl ? ReuseMemCellText(cl) : nil;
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
        if (!q.length && gReuseMemFBHost == self) {
            for (UITableViewCell *cl in self.memberTable.visibleCells) if (cl.hidden) cl.hidden = NO;
            gReuseMemFBHost = nil;
        }
    } @catch (__unused NSException *e) {}
}
- (BOOL)textFieldShouldReturn:(UITextField *)textField { [textField resignFirstResponder]; return YES; }
- (void)memberBuild {
    UIView *g = ReuseSearchGlassCapsule();
    g.tag = 9462;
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
    if (!inr || self.plain || !ReuseSearchIsMemMsgList(inr)) return;
    if (self.swiping) return;
    CGRect C = self.content.frame;
    if (C.size.width < 100 || C.size.height < 100) return;
    if (!self.memberCap) [self memberBuild];
    if (self.memberCap.superview != self.view) [self.view insertSubview:self.memberCap aboveSubview:self.content];
    // 胶囊：卡片顶栏正下方，整行（左右各 10）
    CGRect cap = CGRectMake(C.origin.x + 10, C.origin.y + 4, C.size.width - 20, 48);
    ReuseSetFrameIfNeeded(self.memberCap, cap);
    if (self.memberCap.hidden) self.memberCap.hidden = NO;
    ReuseSetFrameIfNeeded(self.memberAvatar, CGRectMake(8, 8, 32, 32));
    ReuseSetFrameIfNeeded(self.memberField, CGRectMake(48, 4, cap.size.width - 48 - 10, 40));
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
        if (!ReuseRectNear(f, nf)) tbl.frame = nf;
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
    } else if (self.memberScanned && tbl.window && !self.memberQuery.length && self.memberScanRows <= 0 && self.memberRescanN < 4 && ![self.memberPath isEqualToString:@"data"] && !(self.frameN % 15)) {
        NSInteger nr1 = 0;
        @try { if (tbl.numberOfSections > 0) nr1 = [tbl numberOfRowsInSection:0]; } @catch (__unused NSException *e) { nr1 = 0; }
        if (nr1 > 0) {
            self.memberRescanN++;
            [self memberScanData];
            ReuseDiagLog([NSString stringWithFormat:@"search member rescan rows=%ld data=%@ path=%@", (long)nr1, self.memberDataDesc ?: @"?", self.memberPath ?: @"?"]);
        }
    }
    // 头像：第一行（没有就最上面看得见的那行）的 MMHeadImageView。r21：图要非空（r20 读到的是空图）；
    // 没读到每 6 帧 / 一滚动就重读；读到后 10 秒内图换了（占位图 → 真头像）也跟着换
    CFTimeInterval nowA = CACurrentMediaTime();
    BOOL scrolled = fabs(tbl.contentOffset.y - self.memberAvatarOffY) > 20;
    BOOL due = !self.memberAvatarSet ? (scrolled || !(self.frameN % 6)) : ((nowA - self.memberAvatarAt) < 10 && (scrolled || nowA - self.memberAvatarCheckAt > 1.0));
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
        @try { im = ReuseMemHeadImageR21(ReuseSearchFindAvatarIn(c0.contentView ?: c0), &via); } @catch (__unused NSException *e) { im = nil; }
        BOOL firstSet = !self.memberAvatarSet;
        if (im && im != self.memberAvatarSrc && (firstSet || ![via isEqualToString:@"snapshot"])) {   // 已有头像后不再用截图替换（每次截图都是新图）
            self.memberAvatar.image = im;
            self.memberAvatarSrc = im;
            if (firstSet) self.memberAvatarAt = nowA;
            self.memberAvatarSet = YES;
            ReuseDiagLog([NSString stringWithFormat:@"search member avatar via=%@ size=%@ first=%d", via ?: @"?", NSStringFromCGSize(im.size), firstSet ? 1 : 0]);
            if (self.memberBoxLogged && !self.memberAvatarLogged) {
                self.memberAvatarLogged = YES;
                ReuseDiagLog([NSString stringWithFormat:@"search member box avatar=1 data=%@ path=%@", self.memberDataDesc ?: @"?", self.memberPath ?: @"?"]);
            }
        }
    }
    if (!self.memberBoxLogged && self.memberScanned) {
        self.memberBoxLogged = YES;
        if (self.memberAvatarSet) self.memberAvatarLogged = YES;
        ReuseDiagLog([NSString stringWithFormat:@"search member box avatar=%d data=%@ path=%@", self.memberAvatarSet, self.memberDataDesc ?: @"?", self.memberPath ?: @"?"]);
    }
    // 兜底路径：被筛掉的行单元格藏起来（高度 0 也可能露出内容）
    if (gReuseMemFBHost == self) {
        if (!self.memberQuery.length) [self memberCacheVisible];
        for (UITableViewCell *cl in tbl.visibleCells) {
            NSIndexPath *ip = [tbl indexPathForCell:cl];
            BOOL h = ip && self.memberQuery.length && [self.memberHiddenRows containsObject:ip];
            if (cl.hidden != h) cl.hidden = h;
        }
    } else if (!self.memberQuery.length && !(self.frameN % 10) && (CACurrentMediaTime() - self.appearAt) < 30) {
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
        if (!self.firstLeftSet) { self.firstLeftSet = YES; self.firstLeft = ReuseSearchItemTitle([self innerLeft]) ?: @""; }
        if (!self.plain) [self hideNativeBar];
        NSString *t = inr.navigationItem.title.length ? inr.navigationItem.title : (inr.title.length ? inr.title : ReuseSearchLabelIn(inr.navigationItem.titleView, 5));
        if (!t.length && self.fakeTitle.length) t = self.fakeTitle;   // r17：微信自己画的导航栏里的标题
        if (![self.titleLabel.text isEqualToString:t ?: @""]) self.titleLabel.text = t ?: @"";
        UIBarButtonItem *ri = [self innerRight];
        UIButton *fr = (self.fakeNav && !ri) ? self.fakeRight : nil;
        NSString *rt = ri ? ReuseSearchItemTitle(ri) : [fr titleForState:UIControlStateNormal];
        BOOL hasR = (ri != nil && !ri.customView.hidden) || fr != nil;
        // r25：笔记页中间那个玻璃圆是空的：微信给的图是透明的 / 标题只有空白 → 当作没有图、没有字，用 ⋯；它连动作都没有就不显示
        UIImage *im = hasR ? ReuseSearchItemImage(ri, fr) : nil;
        if (im && ReuseBarImageEmpty(im)) im = nil;
        NSString *rtt = [rt stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (hasR && !im && !rtt.length) {
            BOOL act = ReuseSearchItemHasAction(ri, fr);
            if (!act) hasR = NO;
            if (!self.rightEmptyLogged) {
                self.rightEmptyLogged = YES;
                ReuseDiagLog([NSString stringWithFormat:@"search sub page right btn empty -> %@ action=%d cls=%@", act ? @"ellipsis" : @"hidden", act, NSStringFromClass([inr class])]);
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
        NSString *lt = ReuseSearchItemTitle([self innerLeft]);
        BOOL showL = lt.length && ![lt isEqualToString:self.firstLeft];
        if (showL) [self.leftBtn setTitle:lt forState:UIControlStateNormal];
        self.leftBtn.hidden = !showL;
        [self layoutBar];
        [self fitInner];
        [self chatTopClear];   // r22：只对套进卡片的聊天页（plain + 定位进面板开关 + BaseMsgContentViewController）
        if (!self.plain && ![self isEmbedChat]) {   // r24：聊天页（任何路径）不做通用子页的行玻璃 / 分组标题 / 标签胶囊 / 格子
            ReuseSearchSheetClear(inr);
            ReuseSearchCardTablesClear(inr.view);   // r20：嵌套表格的分组标题 + 滚动边缘白色渐隐
            inr.view.backgroundColor = [UIColor clearColor];
            ReuseSearchSheetRows(inr.view);
            ReuseSearchSheetField(inr);
            ReuseSearchChips(inr.view);
            ReuseSearchLabelChipsGlass(inr.view);   // r21：图片标签（证件/银行卡…）和「本周」玻璃胶囊
            [self memberNav];   // r18：成员消息列表的头像 + 搜索栏
            if (self.deep || ReuseSearchIsNoteList(inr)) ReuseSearchClearWhite(inr.view);   // r17：更深的子页（笔记…）白底；r19：笔记列表页也做
            else ReuseSearchClearWebIn(inr.view);             // r18：别的卡片页里有 WKWebView 也清
            CGFloat nc = ReuseSearchNoteFlutterClear(inr);    // r19：笔记详情（Flutter）透明；r22：白底采样 + 模式 B 卡片（返回上收量）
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
                        if (n2) { @try { ReuseNoteDataDiag(n2); } @catch (__unused NSException *e) {} }
                    });
                }
            }
        }
        if (!self.logged && inr.view.window) {
            self.logged = YES;
            ReuseDiagLog([NSString stringWithFormat:@"search sub page card %@ title=%@ right=%@ left=%@ frame=%@ safe=%@", NSStringFromClass([inr class]), t, rt, self.firstLeft, NSStringFromCGRect(self.content.frame), NSStringFromUIEdgeInsets(inr.view.safeAreaInsets)]);
            __weak UIViewController *wi = inr;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchTreeDump(wi.view, NSStringFromClass([wi class])); });
        }
    } @catch (__unused NSException *e) {}
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    UINavigationController *nav = self.navigationController;
    if (self.transitionCoordinator && !self.isMovingToParentViewController) { @try { ReuseSearchPopTransitionWatch(nav, @"reveal"); } @catch (__unused NSException *e) {} }   // r22：被 pop 露出来的那一页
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
    // 目标用弱代理，避免显示链路强引用卡片页
    self.link = [CADisplayLink displayLinkWithTarget:[ReuseWeakProxyTick tickFor:self] selector:@selector(tick)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}
- (void)tick {
    self.frameN++;
    // 刚打开的 1.5 秒逐帧清；之后隔一帧（列表加载出来的新行最多白 1~2 帧）
    if (CACurrentMediaTime() - self.appearAt > 1.5 && (self.frameN % 2)) return;
    if (self.swiping) return;   // r17：右滑跟手时暂停
    [self refresh];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    gReuseSearchNavSub = self;
    NSArray *vcs = self.navigationController.viewControllers;
    NSUInteger i = [vcs indexOfObject:self];
    if (i != NSNotFound && i > 0 && ![vcs[i - 1] isKindOfClass:[ReuseSearchCardHost class]] && self.titleLabel.text.length) gReuseSearchLastCategory = [self.titleLabel.text copy];
    [self refresh];
    // r23：套进来的聊天页：微信可能在出现后又把顶部那条模糊显示出来，0.3 / 1 秒后再藏一遍
    if ([self isEmbedChat]) {
        __weak ReuseSearchCardHost *wh = self;
        for (NSNumber *d in @[@0.3, @1.0]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                ReuseSearchCardHost *h = wh;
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
            ReuseSearchPopTransitionWatch(self.navigationController, @"host");
            __weak ReuseSearchCardHost *wh = self;
            [tc animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> ctx) {
                ReuseSearchCardHost *h = wh;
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
    if (gReuseMemFBHost == self) gReuseMemFBHost = nil;
}
// r22：套进卡片的聊天页（只在 plain + 「定位时聊天放进面板」开关 + BaseMsgContentViewController；正常打开的聊天页不经过这里）
// r24：embedForce（任何路径进卡片的聊天页）也算；正常打开的聊天页不经过卡片，不受影响
- (BOOL)isEmbedChat { return ReuseSearchIsChatVC(self.inner) && (self.embedForce || (self.plain && ReuseSearchLocateEmbed())); }
// r23：r22 的通用遍历（从 iv 往下 3 层、最多 300 次出栈、后进先出）没碰到那条模糊（日志 n=0）。
// 改为先直接找 MagicEmojiLayoutObserverView（iv 自己就是，或往下按层找），只看它的直接子视图：
// UIVisualEffectView、frame.origin.y ≤ 1、宽 ≥ 父视图 90%、高 60–130 → hidden + alpha 0（只在值不对时写）。
- (NSUInteger)chatBandHide:(BOOL *)found parent:(NSString **)parentCls {
    // r25：r24 设备日志 band=none parent=none（树里 1:_TtC6WeChat…28MagicEmojiLayoutObserverView(424x824) > 2:UIVisualEffectView(424x90)）。
    // 类名是 Swift 改编名：一律 containsString:@"MagicEmojiLayoutObserverView"；先看 iv 自己，再从卡片内容层 9456（含 iv）按层找（≤8 层、≤1500 个），
    // 运行时 layoutSubviews 补丁装在 object_getClass(找到的视图) 上。条件放宽：直接子视图及再下一层里的 UIVisualEffectView，
    // 在它坐标里顶 ≤ 4、宽 ≥ 80%、高 30–160 → hidden + alpha 0。band 记类名。
    if (found) *found = NO;
    if (parentCls) *parentCls = @"none";
    if (![self isEmbedChat]) return 0;
    UIViewController *inr = self.inner;
    if (!inr.isViewLoaded) return 0;
    UIView *iv = inr.view;
    UIView *emo = self.chatEmo;
    UIView *scope = self.content ?: iv;
    if (emo && emo != iv && ![emo isDescendantOfView:scope]) emo = nil;
    if (!emo) {
        if (ReuseIsEmoView(iv)) emo = iv;
        else {
            NSMutableArray *q = [NSMutableArray arrayWithObject:@[scope, @0]];
            NSUInteger qi = 0;
            while (qi < q.count && qi < 1500 && !emo) {
                NSArray *e = q[qi++];
                UIView *x = e[0]; int d = [e[1] intValue];
                if (x != scope && ReuseIsEmoView(x)) { emo = x; break; }
                if (d >= 8 || [x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;
                for (UIView *sv in x.subviews) [q addObject:@[sv, @(d + 1)]];
            }
        }
        self.chatEmo = emo;
        if (emo) ReuseEmoLayoutInstall(object_getClass(emo));
    }
    if (!emo) return 0;
    if (parentCls) *parentCls = NSStringFromClass([emo class]);
    CGFloat PW = emo.bounds.size.width;
    NSUInteger n = 0;
    NSString *bandCls = nil;
    NSMutableArray *cands = [NSMutableArray array];
    for (UIView *x in emo.subviews) {
        [cands addObject:x];
        if (![x isKindOfClass:[UIVisualEffectView class]] && !(x.tag >= 9431 && x.tag <= 9474)) for (UIView *y in x.subviews) [cands addObject:y];
    }
    for (UIView *x in cands) {
        if (![x isKindOfClass:[UIVisualEffectView class]] || (x.tag >= 9431 && x.tag <= 9474)) continue;
        CGRect f = [x.superview convertRect:x.frame toView:emo];
        if (f.origin.y > 4 || f.size.width < PW * 0.8 || f.size.height < 30 || f.size.height > 160) continue;
        if (!x.hidden) x.hidden = YES;
        if (x.alpha > 0.001) x.alpha = 0;
        if (!bandCls) bandCls = NSStringFromClass([x class]);
        n++;
    }
    self.chatBandCls = bandCls;
    if (found) *found = n > 0;
    return n;
}
// r25：顶栏（标题、玻璃按钮）后面剩下的灰底 / 模糊：MagicEmojiLayoutObserverView 自己、聊天根视图、卡片内容层的直接子视图（再下一层）里，
// 顶 ≤ 4、宽 ≥ 80%、高 ≤ 160 的：空的 UIVisualEffectView 藏掉；没有子视图的有图 UIImageView 藏掉；普通视图（里面没有按钮 / 文字）底色清掉。
// 5 个玻璃 UIButton、标题、我们自己的（9431–9474）不碰。全尺寸的 emo / 根视图自己只清底色。
- (NSUInteger)chatTopResidue:(NSString **)clsOut {
    if (clsOut) *clsOut = nil;
    if (![self isEmbedChat]) return 0;
    UIView *iv = self.inner.isViewLoaded ? self.inner.view : nil;
    if (!iv || !self.content) return 0;
    NSUInteger n = 0;
    NSMutableString *cls = [NSMutableString string];
    NSMutableArray *roots = [NSMutableArray array];
    if (self.chatEmo) [roots addObject:self.chatEmo];
    [roots addObject:iv];
    for (UIView *r in roots) {
        if (r.backgroundColor && CGColorGetAlpha(r.backgroundColor.CGColor) > 0.01) { r.backgroundColor = [UIColor clearColor]; n++; if (cls.length < 200) [cls appendFormat:@"%@bg,", NSStringFromClass([r class])]; }
    }
    CGFloat W = self.content.bounds.size.width;
    NSMutableArray *cands = [NSMutableArray array];
    for (UIView *r in roots) for (UIView *x in r.subviews) {
        [cands addObject:x];
        if (![x isKindOfClass:[UIVisualEffectView class]] && ![x isKindOfClass:[UIControl class]] && !(x.tag >= 9431 && x.tag <= 9474)) for (UIView *y in x.subviews) [cands addObject:y];
    }
    for (UIView *x in cands) {
        if (x.hidden || (x.tag >= 9431 && x.tag <= 9474) || x == self.chatEmo) continue;
        if ([x isKindOfClass:[UIControl class]] || [x isKindOfClass:[UILabel class]] || [x isKindOfClass:[UIScrollView class]]) continue;
        CGRect r = [x.superview convertRect:x.frame toView:self.content];
        if (r.origin.y > 4 || r.size.width < W * 0.8 || r.size.height > 160 || r.size.height < 1) continue;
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
        if (did) { n++; if (cls.length < 200) [cls appendFormat:@"%@(%.0fx%.0f),", NSStringFromClass([x class]), r.size.width, r.size.height]; }
    }
    if (clsOut) *clsOut = cls.length ? [cls copy] : nil;
    return n;
}
// r26：顶部那条按几何藏（不再认类名）。r25 设备日志 band=none parent=MagicEmojiLayoutObserverView：父视图找到了，424x90 的模糊没对上；
// 设备上玻璃按钮后面仍有约 117 点高的灰条。改为：从卡片根视图（含内容层 9456、聊天根视图、它往上到卡片的各层，以及卡片里的聊天页导航栏）往下走，
// 换到卡片内容层坐标里：顶在上面 130 点内（≥ −40）、宽 ≥ 卡片宽 70%、高 ≤ 220 的：
//   UIVisualEffectView → hidden + alpha 0；有图没子视图的 UIImageView → hidden；类名含 Backdrop / BarBackground / ScrollEdge / Pocket / Shadow → hidden + alpha 0；
//   其他有不透明 / 灰底色的 → 底色清掉（layer 底色也清）。
// 不碰：UIControl（5 个玻璃按钮）、UILabel、UITextView、滚动视图本身、里面有按钮 / 文字的（标题胶囊）、我们自己的（9431–9480，内容层 9456 除外，往里走）。
// 表格 / 集合视图不往里走；iOS 26 的 topEdgeEffect（有就设 hidden）。第一次额外 dump 顶部 130 点内所有视图（类、frame、hidden、alpha、底色）。
static BOOL ReuseGeomHasCtl(UIView *x) {
    NSMutableArray *st = [NSMutableArray arrayWithArray:x.subviews];
    int gd = 0;
    while (st.count && gd++ < 120) {
        UIView *y = st.lastObject; [st removeLastObject];
        if (y.hidden) continue;
        if ([y isKindOfClass:[UIControl class]] || [y isKindOfClass:[UILabel class]] || [y isKindOfClass:[UITextView class]]) return YES;
        NSString *cn = NSStringFromClass([y class]);
        if ([cn containsString:@"Button"] || [cn containsString:@"Label"]) return YES;
        if (y.tag >= 9431 && y.tag <= 9480 && y.tag != 9456) return YES;   // 里面有我们的玻璃 = 不是那条底
        [st addObjectsFromArray:y.subviews];
    }
    return NO;
}
static void ReuseScrollTopEdgeHide(UIScrollView *sv) {
    SEL s = NSSelectorFromString(@"topEdgeEffect");
    if (!sv || ![sv respondsToSelector:s]) return;
    id eff = nil;
    @try { eff = ((id (*)(id, SEL))objc_msgSend)(sv, s); } @catch (__unused NSException *e) { eff = nil; }
    SEL hs = NSSelectorFromString(@"setHidden:"), gs = NSSelectorFromString(@"isHidden");
    if (!eff || ![eff respondsToSelector:hs]) return;
    BOOL hid = [eff respondsToSelector:gs] ? ((BOOL (*)(id, SEL))objc_msgSend)(eff, gs) : NO;
    if (!hid) ((void (*)(id, SEL, BOOL))objc_msgSend)(eff, hs, YES);
}
- (NSUInteger)chatTopGeom:(NSString **)listOut {
    if (listOut) *listOut = nil;
    if (![self isEmbedChat] || !self.content || !self.isViewLoaded) return 0;
    UIView *ref = self.content;
    CGFloat W = ref.bounds.size.width;
    if (W < 100) return 0;
    UIView *iv = self.inner.isViewLoaded ? self.inner.view : nil;
    // 只走卡片自己的视图树（聊天页的导航栏要在卡片里才算，已经包含在里面）；微信全局的导航栏不碰（离开面板后会坏）
    NSMutableArray *roots = [NSMutableArray arrayWithObject:self.view];
    BOOL dump = !self.chatGeomDumped && self.view.window;
    NSMutableArray *dumpLines = dump ? [NSMutableArray array] : nil;
    NSMutableString *list = [NSMutableString string];
    NSUInteger n = 0, listN = 0;
    for (UIView *root in roots) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:@[root, @0]];
        NSUInteger qi = 0;
        while (qi < q.count && qi < 2500) {
            NSArray *e = q[qi++];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != root && x.tag >= 9431 && x.tag <= 9480 && x.tag != 9456) continue;   // 我们自己的玻璃 / 截图
            UIView *ps = x.superview;
            CGRect r = ps ? [ps convertRect:x.frame toView:ref] : x.frame;
            BOOL top = r.origin.y < 130 && r.origin.y >= -40 && r.size.height >= 1;
            if (dump && top && dumpLines.count < 80 && x != root) {
                [dumpLines addObject:[NSString stringWithFormat:@"%d:%@%@ h=%d a=%.2f bg=%@", d, NSStringFromClass(object_getClass(x)), NSStringFromCGRect(r), x.hidden ? 1 : 0, x.alpha,
                    ReuseColorKey(x.backgroundColor) ?: (x.layer.backgroundColor ? @"layer" : @"-")]];
            }
            if ([x isKindOfClass:[UIScrollView class]]) {
                if (top && r.size.width >= W * 0.7) ReuseScrollTopEdgeHide((UIScrollView *)x);
                if ([x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;   // 不进行里
            }
            BOOL skipSelf = x == root || x == ref || x == iv || x == self.chatEmo || [x isKindOfClass:[UIControl class]] || [x isKindOfClass:[UILabel class]] ||
                            [x isKindOfClass:[UITextView class]] || [x isKindOfClass:[UIScrollView class]] || x.hidden;
            if (!skipSelf && top && r.size.width >= W * 0.7 && r.size.height <= 220 && !ReuseGeomHasCtl(x)) {
                NSString *cn = NSStringFromClass([x class]);
                BOOL did = NO;
                if ([x isKindOfClass:[UIVisualEffectView class]] || [cn containsString:@"Backdrop"] || [cn containsString:@"BarBackground"] ||
                    [cn containsString:@"ScrollEdge"] || [cn containsString:@"Pocket"] || [cn containsString:@"Shadow"]) {
                    x.hidden = YES; if (x.alpha > 0.001) x.alpha = 0; did = YES;
                } else if ([x isKindOfClass:[UIImageView class]]) {
                    if (((UIImageView *)x).image && !x.subviews.count) { x.hidden = YES; did = YES; }
                } else {
                    if (ReuseColorVisible(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; did = YES; }
                    if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) { x.layer.backgroundColor = NULL; did = YES; }
                }
                if (did) {
                    n++;
                    if (listN < 6) { listN++; [list appendFormat:@"%@%@@%@", list.length ? @"," : @"", NSStringFromClass(object_getClass(x)), NSStringFromCGRect(r)]; }
                }
                if ([x isKindOfClass:[UIVisualEffectView class]]) continue;
            }
            if (d < 10) for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
        }
    }
    if (dump) {
        self.chatGeomDumped = YES;
        // r27：整个进程只记一次、最多 600 字（r26 每页多条 1400 字，把 40000 字的诊断缓冲挤满）
        static BOOL sDumped = NO;
        if (!sDumped) {
            sDumped = YES;
            NSMutableString *line = [NSMutableString stringWithString:@"search chat top dump"];
            for (NSString *l in dumpLines) {
                if (line.length + l.length + 3 > 600) break;
                [line appendFormat:@" | %@", l];
            }
            ReuseDiagLog(line);
        }
    }
    if (listOut) *listOut = list.length ? [list copy] : @"";
    return n;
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
    @try { n += [self chatBandHide:&band parent:&bandParent]; } @catch (__unused NSException *e) {}   // r23
    NSString *geomList = nil;
    NSUInteger gn = 0;
    @try { gn = [self chatTopGeom:&geomList]; n += gn; } @catch (__unused NSException *e) {}   // r26：按几何藏
    NSString *gk = [NSString stringWithFormat:@"%lu|%@", (unsigned long)gn, geomList ?: @""];
    if (gn > 0 && ![gk isEqualToString:self.chatGeomLastKey ?: @""] && self.chatGeomLogN < 8) {
        self.chatGeomLogN++;
        ReuseDiagLog([NSString stringWithFormat:@"search chat top cleared n=%lu list=%@", (unsigned long)gn, geomList.length ? geomList : @"-"]);
    }
    if (gn > 0) self.chatGeomLastKey = gk;
    @try {
        // 顶部那条约 90 点高、整宽的模糊（MagicEmojiLayoutObserverView 的直接子视图）、导航栏底、滚动边缘渐隐：藏掉（微信会重新加，每次布局 / 每帧再做）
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
                if (edge || blur) {
                    if (!x.hidden) { x.hidden = YES; }
                    if (x.alpha > 0.001) { x.alpha = 0; }
                    n++;
                    continue;
                }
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
                if (!ReuseRectNear(f, nf)) best.frame = nf;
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
            n += ReuseSearchHideScrollEdge(best);
            inset = best.adjustedContentInset.top;
        }
    } @catch (__unused NSException *e) {}
    @try { [self chatBgClear:best]; } @catch (__unused NSException *e) {}   // r24：行底色、表格底、输入栏后面的灰底
    // r25：顶栏后面剩下的灰底 / 模糊
    NSUInteger rn = 0;
    NSString *rcls = nil;
    @try { rn = [self chatTopResidue:&rcls]; } @catch (__unused NSException *e) {}
    if (rn > 0 && rn != self.chatResLastN && self.chatResLogN < 6) {
        self.chatResLogN++;
        ReuseDiagLog([NSString stringWithFormat:@"search chat top residue cleared n=%lu cls=%@", (unsigned long)rn, rcls ?: @"?"]);
    }
    self.chatResLastN = rn;
    // r25：band 记类名（不是 found/none）；band / parent 变了单独记（不受 n / inset 来回变的 8 条上限影响）
    NSString *bandDesc = (band && self.chatBandCls) ? self.chatBandCls : @"none";
    NSString *bk = [NSString stringWithFormat:@"%@|%@", bandDesc, bandParent ?: @"none"];
    BOOL bandChanged = ![bk isEqualToString:self.chatBandLogKey ?: @""];
    if (((n != self.chatTopLastN || fabs(inset - self.chatTopLastInset) > 0.5) && self.chatTopLogN < 8) || (bandChanged && self.chatBandLogN < 8)) {
        if (bandChanged) self.chatBandLogN++; else self.chatTopLogN++;
        ReuseDiagLog([NSString stringWithFormat:@"search chat top cleared n=%lu band=%@ parent=%@ inset=%.0f table=%@", (unsigned long)n, bandDesc, bandParent ?: @"none", inset, best ? NSStringFromCGRect(best.frame) : @"none"]);
    }
    self.chatBandLogKey = bk;
    self.chatTopLastN = n;
    self.chatTopLastInset = inset;
    self.chatBandLast = band;
}
// r26：笔记原生显示（见 ReuseNoteNativeEnabled 上面的说明）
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
    ReuseDiagLog([NSString stringWithFormat:@"search note native open sel=%@ ok=%d kind=%@", sn ?: @"none", ok ? 1 : 0, model[@"kind"] ?: @"?"]);
    if (!ok) {   // 没有打开方法：退回 Flutter 页（用户在 Flutter 里点）
        self.noteNativeOff = YES;
        [self noteNativeRemove:YES];
        ReuseShowToast(@"已切回原笔记页");
    }
}
- (void)noteNativeTick:(UIViewController *)top {
    BOOL isNote = top && [NSStringFromClass([top class]) containsString:@"WeNoteFlutter"];
    if (!ReuseNoteNativeEnabled() || !isNote || self.noteNativeOff || !self.content) {
        if (self.noteNative) [self noteNativeRemove:YES];
        if (!isNote) { self.noteNativeTried = NO; self.noteNativeTries = 0; self.noteNativeOff = NO; }
        return;
    }
    if (top != self.noteVC) { [self noteNativeRemove:YES]; self.noteVC = top; self.noteNativeTried = NO; self.noteNativeTries = 0; }
    UIView *fv = self.noteFlutter;
    if (!fv || ![fv isDescendantOfView:top.view]) { fv = top.isViewLoaded ? ReuseNoteFindFlutter(top.view) : nil; self.noteFlutter = fv; }
    if (self.noteNative) {
        // 已建：保持 FlutterView 藏着、视图在内容层最上面、宽度变了重建
        if (fv && !fv.hidden) fv.hidden = YES;
        if (self.noteNative.superview != self.content) [self.content addSubview:self.noteNative];
        else if (self.content.subviews.lastObject != self.noteNative) [self.content bringSubviewToFront:self.noteNative];
        ReuseSetFrameIfNeeded(self.noteNative, self.content.bounds);
        if (fabs(self.content.bounds.size.width - self.noteNativeW) < 0.5) return;
        [self noteNativeRemove:NO];
    }
    if (self.noteNativeTried && !self.noteModels) {
        if (self.noteNativeTries >= 6 || (self.frameN % 20)) return;   // 数据可能还没好：每 20 帧再试，最多 6 次
    }
    self.noteNativeTried = YES;
    self.noteNativeTries++;
    // 数据：_favItem._dataList → _dataWrap.m_dataList → m_lazyDownloadDatas
    id fav = ReuseObjGet(top, @"favItem");
    id wrap = ReuseObjGet(top, @"dataWrap");
    NSString *src = @"none";
    NSArray *list = ReuseObjArr(fav, @[@"dataList"]);
    if (list) src = @"favItem.dataList";
    if (!list) { list = ReuseObjArr(wrap, @[@"m_dataList", @"dataList"]); if (list) src = @"dataWrap.m_dataList"; }
    if (!list) {
        for (id o in @[top, wrap ?: [NSNull null], fav ?: [NSNull null]]) {
            if (o == [NSNull null]) continue;
            list = ReuseObjArr(o, @[@"m_lazyDownloadDatas", @"lazyDownloadDatas"]);
            if (list) { src = [NSString stringWithFormat:@"%@.m_lazyDownloadDatas", NSStringFromClass([o class])]; break; }
        }
    }
    NSMutableArray *flat = [NSMutableArray array];
    if (list) ReuseNoteCollect(list, flat, 0);
    if (self.noteNativeTries == 1 || (flat.count && !self.noteModels)) {
        id first = flat.firstObject ?: list.firstObject;
        ReuseDiagLog(ReuseNoteCap([NSString stringWithFormat:@"search note data field src=%@ n=%lu/%lu cls=%@ keys=%@", src, (unsigned long)list.count, (unsigned long)flat.count,
            first ? NSStringFromClass(object_getClass(first)) : @"-", ReuseNoteKeysOf(first)]));
    }
    NSMutableArray *models = [NSMutableArray array];
    for (id el in flat) { NSDictionary *m = ReuseNoteItemModel(el); if (m) [models addObject:m]; }
    if (!models.count) {
        if (self.noteNativeTries >= 6) ReuseDiagLog([NSString stringWithFormat:@"search note native items=0 types=- opener=- src=%@ (keep flutter)", src]);
        return;   // 读不到 / 空：保持 Flutter 卡片
    }
    // 打开方法
    NSMutableString *cl = [NSMutableString string];
    id best = nil; NSString *bestSel = nil; int bestScore = 0;
    id aff = ReuseObjGet(top, @"affDelegateLogic"), fi = ReuseObjGet(top, @"flutterInstance");
    NSArray *owners = @[@[@"vc", top], @[@"aff", aff ?: [NSNull null]], @[@"flutter", fi ?: [NSNull null]]];
    for (NSArray *ow in owners) {
        id o = ow[1];
        if (o == [NSNull null]) continue;
        NSArray *cs = ReuseNoteSelCands(o, [o isKindOfClass:[UIViewController class]] ? [UIViewController class] : [NSObject class]);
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
        if (!sOpenerLogged) {
            sOpenerLogged = YES;
            NSString *ol = [NSString stringWithFormat:@"search note opener cands %@", cl];
            ReuseDiagLog(ol.length > 300 ? [ol substringToIndex:300] : ol);
        }
    }
    // 建视图
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:self.content.bounds];
    sv.backgroundColor = [UIColor clearColor];
    sv.alwaysBounceVertical = YES;
    sv.tag = 9476;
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
            UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
            UIVisualEffectView *card = [[UIVisualEffectView alloc] initWithEffect:g];
            card.frame = CGRectMake(x0, y, cw, 72);
            card.layer.cornerRadius = 18; card.layer.cornerCurve = kCACornerCurveContinuous; card.clipsToBounds = YES;
            card.layer.borderWidth = 0.5; card.layer.borderColor = ReuseSearchTileBorder().CGColor;
            UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"doc.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightRegular]]];
            ic.tintColor = ReuseAccentColor(); ic.contentMode = UIViewContentModeCenter;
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
            NSString *sz = ReuseNoteSizeText([m[@"size"] longLongValue]);
            ml.text = fmt.length && sz.length ? [NSString stringWithFormat:@"%@ · %@", fmt, sz] : (fmt.length ? fmt : (sz ?: @""));
            [card.contentView addSubview:ml];
            objc_setAssociatedObject(card, &kReuseNoteItemKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [card addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[ReuseNoteNativeTarget shared] action:@selector(fileTap:)]];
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
                objc_setAssociatedObject(iv2, &kReuseNoteItemKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                iv2.userInteractionEnabled = YES;
                [iv2 addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[ReuseNoteNativeTarget shared] action:@selector(fileTap:)]];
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
        objc_setAssociatedObject(tl, &kReuseNoteTextKey, text, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [tl addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:[ReuseNoteNativeTarget shared] action:@selector(textPress:)]];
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
    ReuseDiagLog([NSString stringWithFormat:@"search note native items=%lu types=%@ opener=%@ src=%@ flutter=%@", (unsigned long)models.count,
        [[types allObjects] componentsJoinedByString:@","], bestSel ?: @"none", src, fv ? @"hidden" : @"none"]);
}
// r25：子页（MsgBrowserTabController 文件/链接/笔记/音乐 等）比主面板白：
// 1) 卡片玻璃 self.bg 用和主面板大玻璃 gReuseSearchSheetBg 同一个 effect 对象，底色 / contentView 底色 / alpha 也一样；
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
        if (self.subBottomLogN < 4) { self.subBottomLogN++; ReuseDiagLog(@"search sub page bottom effect re-hidden"); }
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
    UIVisualEffectView *mb = [gReuseSearchSheetBg isKindOfClass:[UIVisualEffectView class]] ? (UIVisualEffectView *)gReuseSearchSheetBg : nil;
    UIVisualEffectView *cb = [self.bg isKindOfClass:[UIVisualEffectView class]] ? (UIVisualEffectView *)self.bg : nil;
    if (cb) {
        extra += ReuseSearchPanelGlassApply(cb);   // r26：同一个函数（效果、淡色、alpha）
        if (mb) extra += ReuseSearchPanelGlassApply(mb);
        effDesc = ReuseEffectDesc(cb.effect);
        tint = ReuseColorKey(cb.contentView.backgroundColor) ?: (ReuseColorKey(cb.backgroundColor) ?: @"none");
        if (mb && cb.effect == mb.effect) effDesc = [effDesc stringByAppendingString:@"(=main)"];
        NSString *uk = [NSString stringWithFormat:@"%@|%@|%@|%@", ReuseEffectDesc(mb.effect), ReuseColorKey(mb.contentView.backgroundColor) ?: @"-", effDesc, tint];
        if (![uk isEqualToString:self.subUnifyKey ?: @""] && self.subUnifyLogN < 6) {
            self.subUnifyLogN++;
            ReuseDiagLog([NSString stringWithFormat:@"search bg unify main=%@/%@ sub=%@/%@ alpha=%.2f/%.2f tint=%@ mainBg=%@ subBg=%@", mb ? ReuseEffectDesc(mb.effect) : @"none",
                mb ? (ReuseColorKey(mb.contentView.backgroundColor) ?: @"-") : @"-", ReuseEffectDesc(cb.effect), tint, mb ? (double)mb.alpha : -1.0, (double)cb.alpha, tint,
                ReuseColorKey(mb.backgroundColor) ?: @"-", ReuseColorKey(cb.backgroundColor) ?: @"-"]);
        }
        self.subUnifyKey = uk;
    }
    UIView *back = self.cardBack;
    if (back && ReuseColorVisible(back.backgroundColor)) {
        BOOL hasImg = NO;
        for (UIView *x in back.subviews) if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image) hasImg = YES;
        if (hasImg) { back.backgroundColor = [UIColor clearColor]; extra++; }
    }
    if (ReuseColorVisible(self.content.backgroundColor)) { self.content.backgroundColor = [UIColor clearColor]; extra++; }
    UIView *iv = inr.view;
    CGFloat W = self.content.bounds.size.width, H = self.content.bounds.size.height;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[iv, @0]];
    int gd = 0;
    while (st.count && gd++ < 400) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag >= 9431 && x.tag <= 9474) continue;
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
                    if (p && p != iv && p.subviews.count == 1 && ReuseColorVisible(p.backgroundColor)) p.backgroundColor = [UIColor clearColor];
                }
            }
            continue;
        }
        if ([x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) {
            if (ReuseColorVisible(x.backgroundColor) && ReuseIsWhiteishAny(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; extra++; }
            continue;   // 里面的单元格不碰
        }
        if (r.size.width >= W * 0.9 && r.size.height >= H * 0.3) {
            // r26：整块底色不管什么颜色都清（主面板也是全清），密度只由统一的淡色给
            if (ReuseColorVisible(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; extra++; }
            if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.01) { x.layer.backgroundColor = NULL; extra++; }
        }
        if (d < 5) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
    }
    self.subBgExtra += extra;
    NSString *key = [NSString stringWithFormat:@"%@|%@|%lu", effDesc, tint, (unsigned long)bottom];
    if (extra > 0 && self.subBgLogN < 3) {   // r27：只在这一遍真清掉了东西时记，每页最多 3 条
        self.subBgLogN++;
        // r26：extraRemoved 是这一遍清掉的个数（不再累计）；run= 第几遍，total= 累计
        ReuseDiagLog([NSString stringWithFormat:@"search sub page bg match effect=%@ tint=%@ extraRemoved=%lu bottomHidden=%lu run=%lu total=%lu cls=%@", effDesc, tint, (unsigned long)extra, (unsigned long)bottom,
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
        if (ReuseColorVisible(tbl.backgroundColor)) { tbl.backgroundColor = [UIColor clearColor]; n++; }
        UIView *bv = tbl.backgroundView;
        if (bv && ReuseColorVisible(bv.backgroundColor)) { bv.backgroundColor = [UIColor clearColor]; n++; }
        if ([tbl isDescendantOfView:iv]) for (UIView *x = tbl.superview; x && x != self.content; x = x.superview) {
            if (ReuseColorVisible(x.backgroundColor)) { x.backgroundColor = [UIColor clearColor]; n++; }
            if (x == iv) break;
        }
        NSArray *cells = tbl.visibleCells;
        NSCountedSet *ck = [NSCountedSet set], *vk = [NSCountedSet set];
        if (early) for (UITableViewCell *cl in cells) {
            NSString *a = ReuseColorKey(cl.backgroundColor), *b = ReuseColorKey(cl.contentView.backgroundColor);
            if (a) [ck addObject:a];
            if (b) [vk addObject:b];
        }
        for (UITableViewCell *cl in cells) {
            NSUInteger r = ReuseChatRowGlassRemove(cl);
            rg += r;
            if (cl.layer.animationKeys.count || cl.contentView.layer.animationKeys.count) continue;   // 微信的高亮动画正在播
            NSString *a = ReuseColorKey(cl.backgroundColor), *b = ReuseColorKey(cl.contentView.backgroundColor);
            if (a && !(early && cells.count >= 3 && [ck countForObject:a] == 1)) { cl.backgroundColor = [UIColor clearColor]; n++; }
            if (b && !(early && cells.count >= 3 && [vk countForObject:b] == 1)) { cl.contentView.backgroundColor = [UIColor clearColor]; n++; }
        }
    }
    self.chatRowGlassRemoved += rg;
    // 输入栏（MMInputToolView）：找到缓存；它自己和往上到根视图之间整宽的容器、以及容器里在它这一截（及下面）的整宽底
    UIView *tool = self.chatTool;
    if (tool && (![tool isDescendantOfView:iv] || !tool.window || tool.hidden)) { tool = nil; self.chatTool = nil; }   // r26：不在窗口里的（微信留着的另一个）不算；r27：缓存也清掉
    if (!tool && self.chatToolScanN < 60 && !(self.frameN % 6)) {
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
    if (tool && !ReuseChatInputLiveEmbed(tool)) tool = nil;   // r27：清底 / 玻璃只给「现在这张、在窗口里的」卡片聊天页的输入栏
    NSUInteger bar = 0;
    if (tool) {
        CGFloat TW = tool.bounds.size.width;
        @try { ReuseChatInputGlassApplyEx(tool, @"host"); } @catch (__unused NSException *e) {}   // r25：按钮圆玻璃 + 输入框胶囊玻璃；r26：卡片页就是套进来的聊天页 → gate=host
        if (ReuseColorVisible(tool.backgroundColor)) { tool.backgroundColor = [UIColor clearColor]; bar++; }
        if (tool.layer.backgroundColor && CGColorGetAlpha(tool.layer.backgroundColor) > 0.01) { tool.layer.backgroundColor = NULL; bar++; }
        for (UIView *c in tool.subviews) {
            bar += ReuseChatBarBgClear(c, TW);
            if (!ReuseChatBarKeep(c) && ![c isKindOfClass:[UIVisualEffectView class]]) for (UIView *c2 in c.subviews) bar += ReuseChatBarBgClear(c2, TW);
        }
        UIView *child = tool;
        int lv = 0;
        for (UIView *A = tool.superview; A && lv < 4; A = A.superview, lv++) {
            if (A == iv || A.bounds.size.height >= iv.bounds.size.height * 0.6) break;
            if (A.bounds.size.width >= TW * 0.9) {
                if (ReuseColorVisible(A.backgroundColor)) { A.backgroundColor = [UIColor clearColor]; bar++; }
                for (UIView *c in A.subviews) {
                    if (c == child || c.frame.origin.y < child.frame.origin.y - 2) continue;
                    bar += ReuseChatBarBgClear(c, TW);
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
                bar += ReuseChatBarBgClear(c, TW);
            }
        }
    }
    n += bar;
    if ((n != self.chatBgLastN || rg != self.chatBgLastRG) && (n || rg) && self.chatBgLogN < 8) {
        self.chatBgLogN++;
        ReuseDiagLog([NSString stringWithFormat:@"search chat cell bg cleared n=%lu rowGlassRemoved=%lu bar=%lu tool=%@ early=%d", (unsigned long)n, (unsigned long)self.chatRowGlassRemoved, (unsigned long)bar, tool ? NSStringFromClass([tool class]) : @"none", early]);
    }
    self.chatBgLastN = n;
    self.chatBgLastRG = rg;
}
// r24：单元格自己布局 / 重用时马上清（高亮那 1.6 秒内交给 chatBgClear 判断）
- (void)chatCellClear:(UITableViewCell *)cl {
    if (![self isEmbedChat] || !cl) return;
    NSUInteger r = ReuseChatRowGlassRemove(cl);
    self.chatRowGlassRemoved += r;
    if ((CACurrentMediaTime() - self.appearAt) < 1.6) return;
    if (cl.layer.animationKeys.count || cl.contentView.layer.animationKeys.count) return;
    if (ReuseColorVisible(cl.backgroundColor)) cl.backgroundColor = [UIColor clearColor];
    if (ReuseColorVisible(cl.contentView.backgroundColor)) cl.contentView.backgroundColor = [UIColor clearColor];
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
    ReuseSearchCardHost *ph = self.prevHost;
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
            ReuseDiagLog([NSString stringWithFormat:@"search pop backing live=1 effect=%@ snap=0 prev=%@", ReuseEffectDesc(pe), NSStringFromClass([ph.inner class])]);
            return;
        }
    }
    if (self.prevContent && self.prevGlass.count) {
        UIView *pg = self.prevBack;
        if (!pg) { pg = [[UIView alloc] initWithFrame:CGRectZero]; pg.userInteractionEnabled = NO; pg.backgroundColor = [UIColor clearColor]; pg.tag = 9472; self.prevBack = pg; }
        pg.frame = w ? [self.view convertRect:w.bounds fromView:w] : self.view.bounds;
        for (UIView *x in [pg.subviews copy]) [x removeFromSuperview];
        if (below2) [self.view insertSubview:pg belowSubview:below];
        else [self.view insertSubview:pg atIndex:(NSInteger)MIN((NSUInteger)2, self.view.subviews.count)];
        NSUInteger made = 0;
        for (NSDictionary *d in self.prevGlass) { UIVisualEffectView *gv = ReuseGlassFromRecord(d, pg); if (gv) { [pg addSubview:gv]; made++; } }
        UIImageView *pv = self.prevView;
        if (!pv) { pv = [[UIImageView alloc] initWithImage:self.prevContent]; pv.userInteractionEnabled = NO; pv.tag = 9470; self.prevView = pv; }
        else if (pv.image != self.prevContent) pv.image = self.prevContent;
        pv.frame = pg.bounds; pv.alpha = 1; pv.hidden = NO;
        [pg addSubview:pv];
        ReuseDiagLog([NSString stringWithFormat:@"search pop backing live=0 effect=%@ snap=1 glass=%lu r=%.0f", self.prevEffectCls ?: @"?", (unsigned long)made, [self.prevGlass.firstObject[@"r"] doubleValue]]);
        return;
    }
    if (!self.prevSnap) return;
    UIImageView *pv = self.prevView;
    if (!pv) { pv = [[UIImageView alloc] initWithImage:self.prevSnap]; pv.userInteractionEnabled = NO; pv.tag = 9470; self.prevView = pv; }
    else if (pv.image != self.prevSnap) pv.image = self.prevSnap;
    pv.frame = w ? [self.view convertRect:w.bounds fromView:w] : self.view.bounds;
    pv.alpha = 1; pv.hidden = NO;
    if (below2) [self.view insertSubview:pv belowSubview:below];
    else [self.view insertSubview:pv atIndex:(NSInteger)MIN((NSUInteger)2, self.view.subviews.count)];
    ReuseDiagLog(@"search pop backing live=0 effect=none snap=1 full=1");
}
// r23：提交或取消后：截图、重建的玻璃拿掉；借来的上一页真视图：还在我们这里（取消）就拿掉、frame 复原，
// 已经被导航收回去（提交 pop）就不动。卡片自己的层右滑只改 transform，复位在调用处。
- (void)hidePrev {
    [self.prevView removeFromSuperview];
    [self.prevBack removeFromSuperview];
    if (self.prevLive) {
        ReuseSearchCardHost *ph = self.prevHost;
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
    ReuseSearchCardHost *ph = self.prevHost;
    NSUInteger me = [vcs indexOfObject:self];
    if ((!ph || ![vcs containsObject:ph]) && me != NSNotFound && me > 0 && [vcs[me - 1] isKindOfClass:[ReuseSearchCardHost class]]) ph = vcs[me - 1];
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
            ReuseDiagLog([NSString stringWithFormat:@"search pop live prev=%@ snap=0 anim=spring via=card", NSStringFromClass([ph.inner class])]);
            return YES;
        }
        why = @"card-insert-fail";
    }
    UIViewController *sv = gReuseSearchSheetVC;
    UIView *c = sv.isViewLoaded ? sv.view.superview : nil;
    if (!why && !ph && sv && c) {
        CGRect hv = [self.view convertRect:self.view.bounds toView:nil];
        if (sv.view.window) why = @"main-on-screen";
        else if (fabs(c.bounds.size.width - self.view.bounds.size.width) > 1 || fabs(c.bounds.size.height - self.view.bounds.size.height) > 1) why = @"main-size";
        else if (fabs(hv.origin.x) > 0.5 || fabs(hv.origin.y) > 0.5) why = @"host-offset";
        if (!why) {
            UIView *dim = gReuseSearchSheetDim;
            NSUInteger di = (dim && dim.superview == c) ? [c.subviews indexOfObject:dim] : NSNotFound;
            NSMutableArray *layers = [NSMutableArray array];
            for (NSUInteger i = 0; i < c.subviews.count; i++) {
                UIView *x = c.subviews[i];
                if (di != NSNotFound && i <= di) continue;            // 聊天图和暗层留在容器里
                if (di == NSNotFound && ![ReuseSearchSheetLayers(sv) containsObject:x]) continue;
                if (x.tag == 9463 || x.tag == 9464) continue;        // 设置小窗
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
                    ReuseDiagLog([NSString stringWithFormat:@"search pop live prev=%@ snap=0 anim=spring via=main n=%lu", NSStringFromClass([sv class]), (unsigned long)layers.count]);
                    return YES;
                }
                [self prevMainPutBack];
            }
        }
    }
    if (!why) why = ph ? @"card-?" : @"no-prev";
    static int nlog = 0;
    if (nlog < 10) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search pop live unavailable why=%@ -> r25 backing", why]); }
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
        ReuseSearchCardHost *ph = self.prevHost;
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
        ReuseSearchCardHostPopClean(self);
        // 保险：导航没把它收回去（还挂在已经 pop 掉的这一页上）→ 放回这一页原来的位置，不留空白
        if (pvw && pvw.superview == self.view && hostSup) {
            [hostSup addSubview:pvw];
            pvw.frame = hostFrame;
            ReuseDiagLog(@"search pop live prev re-parented (nav did not take it back)");
        }
        return;
    }
    if (!self.prevMainLive) { ReuseSearchCardHostPopClean(self); return; }
    // (b) 聊天图 + 暗层 + 借来的主面板各层整组搬到窗口上（真视图），pop，等容器回到窗口里再放回去
    UIWindow *w = self.view.window;
    NSArray *recs = self.prevMainRecs;
    self.prevMainLive = NO;
    self.prevParallax = nil;
    if (!w) { [self prevMainPutBack]; ReuseSearchCardHostPopClean(self); return; }
    UIView *holder = [[UIView alloc] initWithFrame:w.bounds];
    holder.userInteractionEnabled = NO;   // r27：只是暂放主面板各层的容器，不接任何触摸
    holder.backgroundColor = [UIColor clearColor];
    UIView *bd = [self.view viewWithTag:9453], *dm = [self.view viewWithTag:9454];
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
    @try { ReuseSearchCardHostPopClean(self); } @catch (__unused NSException *e) {}
    self.popNoCover = NO;
    UIView *sup = [recs.firstObject objectForKey:@"sup"];
    dispatch_async(dispatch_get_main_queue(), ^{ ReuseMainLiveReturnTry(holder, sorted, sup, 0); });
}
// r22：成员消息页（和右滑）返回：卡片滑出去露出上一页，再无动画 pop、不交叉淡入
- (void)slideBack {
    if (self.sliding) return;
    UINavigationController *nav = self.navigationController;
    if (!nav || !self.prevSnap) { ReuseSearchCardHostPop(self, NO, nil); return; }
    self.sliding = YES;
    self.swiping = YES;
    BOOL live = [self prevLiveBegin];   // r26：真的上一页（不再垫截图）
    if (!live) [self showPrev];
    NSArray *mv = [self movingViews];
    CGFloat W = self.view.bounds.size.width > 0 ? self.view.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
    [self prevLiveSetP:0 width:W];
    __weak ReuseSearchCardHost *wh = self;
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        for (UIView *x in mv) x.transform = CGAffineTransformMakeTranslation(W, 0);
        [wh prevLiveSetP:1 width:W];
    } completion:^(__unused BOOL f) {
        ReuseSearchCardHost *h = wh;
        @try { if (h && live) [h prevLiveCommitPop]; else if (h) ReuseSearchCardHostPopClean(h); } @catch (__unused NSException *e) {}
        for (UIView *x in mv) x.transform = CGAffineTransformIdentity;
        h.swiping = NO; h.sliding = NO;
        [h hidePrev];
    }];
}
- (void)back {
    // r22：成员消息页（按群成员查找）返回不再截图交叉淡入：卡片滑出、露出上一页
    if (!self.plain && self.prevSnap && ReuseSearchIsMemMsgList(self.inner)) { [self slideBack]; return; }
    ReuseSearchCardHostPop(self, NO, nil);
}
- (void)left { ReuseSearchItemFire([self innerLeft]); }
- (void)right {
    UIBarButtonItem *ri = [self innerRight];
    if (ri) { ReuseSearchItemFire(ri); return; }
    UIButton *fr = self.fakeRight;   // r17：微信自己画的导航栏右边按钮
    if (fr) [fr sendActionsForControlEvents:UIControlEventTouchUpInside];
}
- (void)closeAll {
    ReuseDiagLog(@"search sub page close all");
    gReuseSearchUserClosed = YES;
    ReuseSearchCardHostPop(self, YES, ^{
        ReuseSearchSheetCloseAll();   // r22：回到面板后走和主面板 ✕ 一样的关闭（先自己播收起动画，再无动画关、直接回聊天页）
    });
}
@end
// r24：卡片内容层（9456）属于套进来的聊天页吗
static BOOL ReuseSearchContentIsEmbedChat(UIView *content) {
    id r = content.superview.nextResponder;
    if (![r isKindOfClass:[ReuseSearchCardHost class]]) return NO;
    return [(ReuseSearchCardHost *)r isEmbedChat];
}
// r24：这个视图在当前套进卡片的聊天页里吗（是就返回卡片页）
static ReuseSearchCardHost *ReuseSearchEmbedChatHostFor(UIView *v) {
    UIViewController *cur = gReuseSearchNavSub;
    if (!cur || ![cur isKindOfClass:[ReuseSearchCardHost class]]) return nil;
    ReuseSearchCardHost *h = (ReuseSearchCardHost *)cur;
    if (!h.content || ![h isEmbedChat] || ![v isDescendantOfView:h.content]) return nil;
    return h;
}
// ================= r25：卡片里的聊天页输入栏：液态玻璃 =================
// 只在套进卡片的聊天页（往上有内容层 9456、它的卡片页 isEmbedChat）：语音 / 表情 / + 三个按钮后面各垫一个圆形玻璃（tag 9473，
// iOS 26 UIGlassEffect，更早用 UIBlurEffect），按钮本身、它的手势和动作（按住说话、表情 / + 面板、+ 长按）都不动；
// 输入框（MMGrowTextView）后面垫胶囊玻璃（tag 9474，frame 跟着它，长成多行时圆角 = min(高/2, 20)），白底（_backgroundView、fakeTextBackgroundView、
// 内阴影）alpha 0、里面 UITextView 底色透明。改过的原值记在输入栏上，不在卡片里了（正常聊天页）就全部换回、玻璃拿掉。
static char kReuseInGlassKey, kReuseInGlassOnKey;
static int gReuseInGlassLogN = 0;
static BOOL ReuseToolInPanelChat(UIView *tool) {
    for (UIView *x = tool.superview; x; x = x.superview) if (x.tag == 9456) return ReuseSearchContentIsEmbedChat(x);
    return NO;
}
static UIVisualEffectView *ReuseInputGlassBehind(UIView *v, NSInteger tag, CGRect fr, CGFloat radius) {
    UIView *sup = v.superview;
    if (!sup) return nil;
    UIVisualEffectView *gv = objc_getAssociatedObject(v, &kReuseInGlassKey);
    if (!gv) {
        UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        gv = [[UIVisualEffectView alloc] initWithEffect:g];
        gv.tag = tag; gv.userInteractionEnabled = NO; gv.clipsToBounds = YES;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        gv.layer.borderWidth = 0.5;
        gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
        objc_setAssociatedObject(v, &kReuseInGlassKey, gv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (gv.superview != sup) { [gv removeFromSuperview]; [sup insertSubview:gv belowSubview:v]; }
    else if ([sup.subviews indexOfObject:gv] > [sup.subviews indexOfObject:v]) [sup insertSubview:gv belowSubview:v];
    ReuseSetFrameIfNeeded(gv, fr);
    if (fabs(gv.layer.cornerRadius - radius) > 0.1) gv.layer.cornerRadius = radius;
    BOOL hid = v.hidden || v.alpha < 0.01;
    if (gv.hidden != hid) gv.hidden = hid;
    return gv;
}
static UIView *ReuseInputGrowView(UIView *tool) {
    id g = nil;
    @try {
        if ([tool respondsToSelector:@selector(getGrowTextView)]) g = [(MMInputToolView *)tool getGrowTextView];
        if (![g isKindOfClass:[UIView class]] && [tool respondsToSelector:@selector(textView)]) g = [(MMInputToolView *)tool textView];
        if (![g isKindOfClass:[UIView class]]) g = [tool valueForKey:@"_textView"];
    } @catch (__unused NSException *e) { g = nil; }
    if (![g isKindOfClass:[UIView class]]) return nil;
    UIView *v = g;
    if ([v isKindOfClass:[UITextView class]]) {
        UIView *u = v.superview;
        for (int i = 0; i < 3 && u && u != tool; i++, u = u.superview) if ([NSStringFromClass([u class]) containsString:@"GrowTextView"]) { v = u; break; }
    }
    return [v isDescendantOfView:tool] ? v : nil;
}
// 改之前的值（alpha / 底色）记在输入栏上：view -> @{a, c}
static NSMapTable *ReuseInGlassSaved(UIView *tool) {
    NSMapTable *m = objc_getAssociatedObject(tool, &kReuseInGlassOnKey);
    if (!m) { m = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(tool, &kReuseInGlassOnKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    return m;
}
static void ReuseInGlassSave(UIView *x, NSMapTable *m) {
    if (!x || [m objectForKey:x]) return;
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:@{@"a": @(x.alpha), @"c": x.backgroundColor ?: [NSNull null]}];
    if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image) d[@"i"] = ((UIImageView *)x).image;
    [m setObject:d forKey:x];
}
static void ReuseInGlassClearBg(UIView *x, NSMapTable *m) {
    if (!x || !ReuseColorVisible(x.backgroundColor)) return;
    ReuseInGlassSave(x, m);
    x.backgroundColor = [UIColor clearColor];
}
// r27：只清底色 / 底图，alpha 不动（有子视图的、或者是 + / 语音 / 表情 / 输入框本身或它们的祖先）
static void ReuseInGlassClearBgImg(UIView *x, NSMapTable *m) {
    if (!x) return;
    ReuseInGlassClearBg(x, m);
    if ([x isKindOfClass:[UIImageView class]] && ((UIImageView *)x).image) { ReuseInGlassSave(x, m); ((UIImageView *)x).image = nil; }
}
// r26 的 ReuseInGlassFade 会把视图 alpha 设 0（alpha < 0.01 不接触摸、ReusePlusUsable 也不认）。
// r27：只淡掉没有子视图的装饰视图；受保护的视图（+ / 语音 / 表情 / 输入框 / 输入框里的文字视图）本身和它们的祖先永远不淡，只清底。
static void ReuseInGlassFadeSafe(UIView *x, NSMapTable *m, NSArray *prot) {
    if (!x) return;
    for (UIView *p in prot) if (p == x || [p isDescendantOfView:x]) { ReuseInGlassClearBgImg(x, m); return; }
    if (x.subviews.count || [x isKindOfClass:[UIControl class]] || [x isKindOfClass:[UITextView class]]) { ReuseInGlassClearBgImg(x, m); return; }
    ReuseInGlassSave(x, m);
    if (x.alpha > 0.001) x.alpha = 0;
}
static char kReuseInGlassTouchedKey;   // r27：输入栏上：我们装过玻璃 / 改过值（Off 之前一直在）
static BOOL ReuseChatInputGlassIsOn(UIView *tool) {
    return tool && (objc_getAssociatedObject(tool, &kReuseInGlassOnKey) || objc_getAssociatedObject(tool, &kReuseInGlassTouchedKey));
}
static void ReuseChatInputGlassOff(UIView *tool) {
    NSMapTable *m = objc_getAssociatedObject(tool, &kReuseInGlassOnKey);
    BOOL touched = objc_getAssociatedObject(tool, &kReuseInGlassTouchedKey) != nil;
    if (!m && !touched) return;
    objc_setAssociatedObject(tool, &kReuseInGlassTouchedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIView *x in [[m keyEnumerator] allObjects]) {
        NSDictionary *d = [m objectForKey:x];
        x.alpha = [d[@"a"] doubleValue];
        id c = d[@"c"];
        x.backgroundColor = [c isKindOfClass:[UIColor class]] ? c : nil;
        id im = d[@"i"];
        if ([x isKindOfClass:[UIImageView class]] && [im isKindOfClass:[UIImage class]] && !((UIImageView *)x).image) ((UIImageView *)x).image = im;
    }
    objc_setAssociatedObject(tool, &kReuseInGlassOnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tool, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in [x.subviews copy]) {
            if (c.tag == 9473 || c.tag == 9474) { [c removeFromSuperview]; continue; }
            objc_setAssociatedObject(c, &kReuseInGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (d < 4) [st addObject:@[c, @(d + 1)]];
        }
    }
    ReuseDiagLog(@"search chat input glass off (left panel chat)");
}
// r26：r25 设备上从来没记过 `search chat input glass`（门槛「往上有 9456 且卡片 isEmbedChat」不成立），而 chatBgClear 的 `chat cell bg cleared … tool=MMInputToolView` 有。
// 门槛改为：当前卡片页 isEmbedChat（和 chat cell bg cleared 同一个条件），且输入栏的 baseMsgContentViewController 就是它的聊天页（或输入栏在聊天页视图里）；
// 都不是再看老的 9456 祖先。chatBgClear 里找到的输入栏直接按 forced 走。
static NSString *ReuseChatInputGate(UIView *tool) {
    UIViewController *cur = gReuseSearchNavSub;
    if ([cur isKindOfClass:[ReuseSearchCardHost class]]) {
        ReuseSearchCardHost *h = (ReuseSearchCardHost *)cur;
        if ([h isEmbedChat] && h.inner) {
            if (h.chatTool == tool) return @"host";   // chatBgClear 找到的就是它（两条路一致，不会一边装一边拆）
            id vc = nil;
            @try { if ([tool respondsToSelector:@selector(baseMsgContentViewController)]) vc = [(MMInputToolView *)tool baseMsgContentViewController]; } @catch (__unused NSException *e) { vc = nil; }
            if (vc && vc == h.inner) return @"vc";
            if (h.inner.isViewLoaded && [tool isDescendantOfView:h.inner.view]) return @"view";
        }
    }
    if (ReuseToolInPanelChat(tool)) return @"content";
    return nil;
}
// r27：每次装玻璃前都重新核对：输入栏就在「现在这张、在窗口里的」套进卡片的聊天页里（卡片内容层 9456 下面、同一个窗口、
// 聊天页视图在内容层里时也要在聊天页视图里）。r26 把 chatBgClear 缓存的 chatTool 直接当 gate=host（它可能是不在窗口里的那个输入栏，
// 进了普通聊天页后照样被装玻璃 / 清底 / alpha 0，而换回只在 gate 为空时做）。不满足 → 一律 Off。
static BOOL ReuseChatInputLiveEmbed(UIView *tool) {
    if (!tool || !tool.window || tool.hidden) return NO;
    UIViewController *cur = gReuseSearchNavSub;
    if (![cur isKindOfClass:[ReuseSearchCardHost class]]) return NO;
    ReuseSearchCardHost *h = (ReuseSearchCardHost *)cur;
    if (![h isEmbedChat] || !h.inner || !h.content || !h.isViewLoaded || h.view.window != tool.window) return NO;
    if (![tool isDescendantOfView:h.content]) return NO;
    if (h.inner.isViewLoaded && [h.inner.view isDescendantOfView:h.content] && ![tool isDescendantOfView:h.inner.view]) return NO;
    return YES;
}
// r27：输入栏不在面板卡片聊天页里：改过的值换回、9473 / 9474 拿掉（没记过也扫一遍我们的玻璃，自愈 / 聊天页出现时调）
static void ReuseChatInputGlassStripIfStale(UIView *tool) {
    if (!tool || ReuseChatInputLiveEmbed(tool)) return;
    if (ReuseChatInputGlassIsOn(tool)) { ReuseChatInputGlassOff(tool); return; }
    NSUInteger n = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[tool, @0]];
    int gd = 0;
    while (st.count && gd++ < 200) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in [x.subviews copy]) {
            if (c.tag == 9473 || c.tag == 9474) { [c removeFromSuperview]; n++; continue; }
            if (d < 4) [st addObject:@[c, @(d + 1)]];
        }
    }
    if (n) ReuseDiagLog([NSString stringWithFormat:@"search chat input glass stale removed n=%lu tool=%p", (unsigned long)n, (__bridge void *)tool]);
}
static UIView *ReusePlusFind(UIView *tool, NSString **via);
static void ReuseChatInputGlassApplyEx(UIView *tool, NSString *forcedGate);
static void ReuseChatInputGlassApply(UIView *tool) { ReuseChatInputGlassApplyEx(tool, nil); }
static void ReuseChatInputGlassApplyEx(UIView *tool, NSString *forcedGate) {
    if (!tool) return;
    NSString *gate = nil;
    if (ReuseChatInputLiveEmbed(tool)) gate = forcedGate ?: (ReuseChatInputGate(tool) ?: @"content");   // r27：forced 也要先过核对
    if (!gate) { if (ReuseChatInputGlassIsOn(tool)) ReuseChatInputGlassOff(tool); return; }
    objc_setAssociatedObject(tool, &kReuseInGlassTouchedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMapTable *m = ReuseInGlassSaved(tool);
    UIView *grow = ReuseInputGrowView(tool);
    // r26：按钮按位置认：最左 = 语音，最右 = +（MMUIButton，r21 的 ReusePlusFind），+ 左边那个 = 表情。不只看尺寸。
    // 候选：输入栏下 1–3 层、看得见、能点的控件（我们的 9431–9480、输入框里面的不算），高 20–60、宽 ≤ 70，和输入框同一行（中线落在输入栏下半 / 输入框高度范围里）
    NSUInteger nb = 0;
    NSMutableArray *cands = [NSMutableArray array];
    NSMutableArray *bst = [NSMutableArray arrayWithObject:@[tool, @0]];
    int bgd = 0;
    while (bst.count && bgd++ < 200) {
        NSArray *e = bst.lastObject; [bst removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        for (UIView *c in x.subviews) {
            if (c.hidden || c.alpha < 0.01 || (c.tag >= 9431 && c.tag <= 9480) || c == grow || (grow && [c isDescendantOfView:grow])) continue;
            if ([c isKindOfClass:[UIControl class]] && ![c isKindOfClass:[UITextField class]]) {
                CGSize z = c.bounds.size;
                if (z.height >= 20 && z.height <= 60 && z.width >= 20 && z.width <= 70 && c.userInteractionEnabled) [cands addObject:c];
                continue;
            }
            if (d < 2 && ![c isKindOfClass:[UIScrollView class]]) [bst addObject:@[c, @(d + 1)]];
        }
    }
    CGRect growR = grow ? [grow.superview convertRect:grow.frame toView:tool] : CGRectNull;
    NSMutableArray *row = [NSMutableArray array];
    for (UIView *c in cands) {
        CGRect r = [c.superview convertRect:c.frame toView:tool];
        BOOL sameRow = CGRectIsNull(growR) ? (CGRectGetMidY(r) >= tool.bounds.size.height * 0.3) : (CGRectGetMidY(r) >= growR.origin.y - 8 && CGRectGetMidY(r) <= CGRectGetMaxY(growR) + 8);
        if (sameRow) [row addObject:c];
    }
    NSString *pvia = nil;
    UIView *plus = ReusePlusFind(tool, &pvia);
    if (plus && (plus.hidden || !plus.superview || (grow && [plus isDescendantOfView:grow]))) plus = nil;
    if (plus && ![row containsObject:plus]) [row addObject:plus];   // + 的点按宿主不一定是 UIControl
    [row sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat ax = [a.superview convertPoint:a.center toView:tool].x, bx = [b.superview convertPoint:b.center toView:tool].x;
        return ax < bx ? NSOrderedAscending : (ax > bx ? NSOrderedDescending : NSOrderedSame);
    }];
    if (plus && plus != row.lastObject) {   // + 应该是最右边：不是就以最右边的为准
        UIView *rm = row.lastObject;
        if ([rm.superview convertPoint:rm.center toView:tool].x > [plus.superview convertPoint:plus.center toView:tool].x + 4) { plus = rm; pvia = @"rightmost"; }
    }
    if (!plus && row.count) { plus = row.lastObject; pvia = @"rightmost"; }
    UIView *voice = nil, *emoji = nil;
    CGFloat growMinX = CGRectIsNull(growR) ? tool.bounds.size.width * 0.3 : growR.origin.x;
    CGFloat growMaxX = CGRectIsNull(growR) ? tool.bounds.size.width * 0.7 : CGRectGetMaxX(growR);
    if (row.count && row.firstObject != plus) {
        UIView *f = row.firstObject;
        if ([f.superview convertPoint:f.center toView:tool].x < growMinX) voice = f;
    }
    NSUInteger pi = plus ? [row indexOfObject:plus] : NSNotFound;
    if (pi != NSNotFound && pi > 0) {
        UIView *e2 = row[pi - 1];
        if (e2 != voice && [e2.superview convertPoint:e2.center toView:tool].x > growMaxX - 4) emoji = e2;
    }
    NSMutableArray *glassBtns = [NSMutableArray array];
    if (voice) [glassBtns addObject:voice];
    if (emoji) [glassBtns addObject:emoji];
    if (plus) [glassBtns addObject:plus];
    // 以前垫过、这次不是三颗之一的：玻璃拿掉
    for (UIView *c in cands) if (![glassBtns containsObject:c]) {
        UIView *og = objc_getAssociatedObject(c, &kReuseInGlassKey);
        if (og.tag == 9473) { [og removeFromSuperview]; objc_setAssociatedObject(c, &kReuseInGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
    for (UIView *b in glassBtns) {
        CGSize z = b.bounds.size;
        CGFloat side = MAX(36, MAX(z.width, z.height));
        CGRect fr = CGRectMake(CGRectGetMidX(b.frame) - side / 2.0, CGRectGetMidY(b.frame) - side / 2.0, side, side);
        if (CGAffineTransformIsIdentity(b.transform)) fr = CGRectMake(b.center.x - side / 2.0, b.center.y - side / 2.0, side, side);
        if (ReuseInputGlassBehind(b, 9473, fr, side / 2.0) && !b.hidden && b.alpha >= 0.01) nb++;
        // 按钮自己的底图 / 底色（白圆）去掉，图标留着
        if ([b isKindOfClass:[UIButton class]]) {
            UIButton *bb = (UIButton *)b;
            if (ReuseColorVisible(bb.backgroundColor)) ReuseInGlassClearBg(bb, m);
        }
    }
    // r27：受保护的视图（本身和祖先永远不淡成 alpha 0）：+ / 语音 / 表情、r21 记着的「+」、输入框和它里面的文字视图
    NSMutableArray *prot = [NSMutableArray arrayWithArray:glassBtns];
    UIView *plusRef = ReusePlusRefGet(tool, &kReusePlusR21RefKey);
    if (plusRef) [prot addObject:plusRef];
    for (UIView *c in row) if (![prot containsObject:c]) [prot addObject:c];
    if (grow) {
        [prot addObject:grow];
        UITextView *gtv = ReuseFindTextViewInView(grow);
        if (gtv) [prot addObject:gtv];
    }
    // 输入框：胶囊玻璃跟着 MMGrowTextView 的 frame（多行时变高）
    BOOL field = NO;
    if (grow && grow.superview) {
        CGRect fr = grow.frame;
        CGFloat r = MIN(fr.size.height / 2.0, 20);
        if (fr.size.width > 40 && fr.size.height > 20) field = ReuseInputGlassBehind(grow, 9474, fr, r) != nil && !grow.hidden && grow.alpha >= 0.01;
        ReuseInGlassClearBg(grow, m);
        UIView *bgv = nil;
        @try { bgv = [grow valueForKey:@"_backgroundView"]; } @catch (__unused NSException *e) { bgv = nil; }
        if ([bgv isKindOfClass:[UIView class]]) ReuseInGlassFadeSafe(bgv, m, prot);
        NSMutableArray *st = [NSMutableArray arrayWithObject:@[grow, @0]];
        int gd = 0;
        while (st.count && gd++ < 80) {
            NSArray *e = st.lastObject; [st removeLastObject];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != grow) {
                if ([x isKindOfClass:[UITextView class]]) ReuseInGlassClearBg(x, m);
                else if ([NSStringFromClass([x class]) containsString:@"InnerShadow"]) ReuseInGlassFadeSafe(x, m, prot);
                else if ([x isKindOfClass:[UIImageView class]] && !x.subviews.count && x.bounds.size.width >= grow.bounds.size.width * 0.8 && x.bounds.size.height >= grow.bounds.size.height * 0.6) ReuseInGlassFadeSafe(x, m, prot);   // 输入框的白底图
            }
            if (d < 2 && ![x isKindOfClass:[UITextView class]]) for (UIView *c in x.subviews) [st addObject:@[c, @(d + 1)]];
        }
    }
    UIView *fake = nil;
    @try { if ([tool respondsToSelector:@selector(fakeTextBackgroundView)]) fake = [(MMInputToolView *)tool fakeTextBackgroundView]; } @catch (__unused NSException *e) { fake = nil; }
    if ([fake isKindOfClass:[UIView class]] && fake != grow) ReuseInGlassFadeSafe(fake, m, prot);
    for (UIView *c in tool.subviews) if ([NSStringFromClass([c class]) containsString:@"InnerShadow"]) ReuseInGlassFadeSafe(c, m, prot);
    NSString *key = [NSString stringWithFormat:@"%lu|%d|%@", (unsigned long)nb, field, gate];
    static NSString *lastKey = nil;
    if (![key isEqualToString:lastKey ?: @""] && gReuseInGlassLogN < 6) {
        gReuseInGlassLogN++;
        ReuseDiagLog([NSString stringWithFormat:@"search chat input glass btn=%lu field=%d gate=%@ voice=%@ emoji=%@ plus=%@(%@) cands=%lu grow=%@ h=%.0f", (unsigned long)nb, field, gate,
            voice ? NSStringFromClass([voice class]) : @"none", emoji ? NSStringFromClass([emoji class]) : @"none", plus ? NSStringFromClass([plus class]) : @"none", pvia ?: @"-",
            (unsigned long)cands.count, grow ? NSStringFromClass([grow class]) : @"none", grow.bounds.size.height]);
    }
    lastKey = key;
}
static void ReuseChatInputGlassHook(UIView *tool) {
    if (!gReuseSearchNavSub && !ReuseChatInputGlassIsOn(tool)) return;   // 面板没开过：正常聊天页什么都不做（r27：装过的照样换回）
    @try { ReuseChatInputGlassApply(tool); } @catch (__unused NSException *e) {}
}
// ================= r16：更深的子页、定位到聊天位置 =================
static BOOL ReuseSearchLocateEmbed(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:@"WeChatReuseSearchLocateEmbed"]; }
// 图片/视频全屏查看器保持微信原样
static BOOL ReuseSearchIsMediaViewer(UIViewController *vc) {
    NSString *n = NSStringFromClass([vc class]);
    for (NSString *k in @[@"ImageBrowse", @"MediaBrowse", @"PhotoBrowse", @"VideoBrowse", @"ImageViewer", @"MediaViewer", @"PhotoViewer", @"VideoPlayer", @"Gallery", @"ImageScan", @"MMImageBrowse"])
        if ([n rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}
static BOOL ReuseSearchIsChatVC(UIViewController *vc) {
    Class c = NSClassFromString(@"BaseMsgContentViewController");
    return c && [vc isKindOfClass:c];
}
static UIView *gReuseSearchReopenBtn = nil;
static __weak ReuseSearchCardHost *gReuseSearchReopenHost = nil;
@interface ReuseSearchReopen : NSObject
+ (instancetype)shared;
- (void)tap;
@end
static void ReuseSearchReopenHide(void) {
    UIView *b = gReuseSearchReopenBtn;
    gReuseSearchReopenBtn = nil;
    if (!b) return;
    [UIView animateWithDuration:0.2 animations:^{ b.alpha = 0; } completion:^(__unused BOOL f) { [b removeFromSuperview]; }];
}
// 聊天页上方的小玻璃按钮「回到查找」，8 秒后自动消失
static void ReuseSearchReopenShow(UIWindow *w, ReuseSearchCardHost *host) {
    if (!w) return;
    [gReuseSearchReopenBtn removeFromSuperview];
    gReuseSearchReopenHost = host;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.tag = 9461;
    CGFloat bw = 132, bh = 44;
    b.frame = CGRectMake((w.bounds.size.width - bw) / 2.0, w.safeAreaInsets.top + 54, bw, bh);
    UIView *gv = ReuseSearchGlassCapsule();
    gv.frame = b.bounds; gv.layer.cornerRadius = bh / 2.0;
    gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b addSubview:gv];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
    [b setImage:[UIImage systemImageNamed:@"chevron.up" withConfiguration:cfg] forState:UIControlStateNormal];
    [b setTitle:@" 回到查找" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    b.tintColor = [UIColor labelColor];
    if (b.imageView) [b bringSubviewToFront:b.imageView];
    if (b.titleLabel) [b bringSubviewToFront:b.titleLabel];
    [b addTarget:[ReuseSearchReopen shared] action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
    b.alpha = 0;
    b.transform = CGAffineTransformMakeTranslation(0, -12);
    [w addSubview:b];
    gReuseSearchReopenBtn = b;
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{ b.alpha = 1; b.transform = CGAffineTransformIdentity; } completion:nil];
    __weak UIView *wb = b;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (wb && wb == gReuseSearchReopenBtn) ReuseSearchReopenHide(); });
    ReuseDiagLog([NSString stringWithFormat:@"search locate: reopen button host=%d cat=%@", host != nil, gReuseSearchLastCategory]);
}
// 面板重新打开后，找到和上次功能子页标题对应的功能项（「按群成员查找」->「群成员」），模拟点它
static BOOL ReuseSearchTapItemView(UIView *it) {
    for (UIView *p = it; p; p = p.superview) {
        if ([p isKindOfClass:[UIControl class]] && p.userInteractionEnabled) { [(UIControl *)p sendActionsForControlEvents:UIControlEventTouchUpInside]; return YES; }
        if ([p isKindOfClass:[UITableViewCell class]]) {
            UIView *t = p.superview; while (t && ![t isKindOfClass:[UITableView class]]) t = t.superview;
            UITableView *tv = (UITableView *)t;
            NSIndexPath *ip = [tv indexPathForCell:(UITableViewCell *)p];
            if (tv && ip && [tv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) { [tv.delegate tableView:tv didSelectRowAtIndexPath:ip]; return YES; }
            return NO;
        }
        if ([p isKindOfClass:[UICollectionViewCell class]]) {
            UIView *t = p.superview; while (t && ![t isKindOfClass:[UICollectionView class]]) t = t.superview;
            UICollectionView *cv = (UICollectionView *)t;
            NSIndexPath *ip = [cv indexPathForCell:(UICollectionViewCell *)p];
            if (cv && ip && [cv.delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) { [cv.delegate collectionView:cv didSelectItemAtIndexPath:ip]; return YES; }
            return NO;
        }
    }
    return NO;
}
static void ReuseSearchReopenCategory(NSString *cat, int left) {
    UIViewController *vc = gReuseSearchSheetVC;
    if (!cat.length) return;
    if (!vc || !vc.view.window || gReuseSearchNavSub) {
        if (left > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchReopenCategory(cat, left - 1); });
        return;
    }
    UIView *best = nil; NSUInteger bestLen = 0;
    NSMutableArray *st = [NSMutableArray arrayWithObject:vc.view];
    int gd = 0;
    while (st.count && gd++ < 2000) {
        UIView *x = st.lastObject; [st removeLastObject];
        if (x.tag >= 9431 && x.tag <= 9461) continue;
        if ([x isKindOfClass:[UITextField class]] || [NSStringFromClass([x class]) containsString:@"SearchBar"]) continue;
        NSString *t = ReuseSearchItemText(x);
        if (t.length >= 2 && t.length <= 8 && t.length > bestLen && [cat containsString:t] && !x.hidden) { best = x; bestLen = t.length; continue; }
        [st addObjectsFromArray:x.subviews];
    }
    BOOL ok = best && ReuseSearchTapItemView(best);
    if (!ok && left > 0 && !best) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchReopenCategory(cat, left - 1); }); return; }
    ReuseDiagLog([NSString stringWithFormat:@"search locate: reopen category %@ item=%@ ok=%d", cat, ReuseSearchItemText(best), ok]);
}
@implementation ReuseSearchReopen
+ (instancetype)shared { static ReuseSearchReopen *r; static dispatch_once_t o; dispatch_once(&o, ^{ r = [ReuseSearchReopen new]; }); return r; }
- (void)tap {
    ReuseSearchReopenHide();
    ReuseSearchCardHost *host = gReuseSearchReopenHost;
    UINavigationController *nav = host.navigationController;
    if (host && nav && [nav.viewControllers containsObject:host]) {
        // 聊天页是推在卡片子页上面的：直接退回那一层，滚动位置都还在
        ReuseDiagLog(@"search locate: back to card");
        [nav popToViewController:host animated:YES];
        return;
    }
    // 面板已经关掉：重新打开，再进上次的功能子页
    NSString *cat = gReuseSearchLastCategory;
    Class hc = NSClassFromString(@"ReuseFeatureHelper");
    SEL sel = NSSelectorFromString(@"onChatSearchTap:");
    id helper = [hc respondsToSelector:NSSelectorFromString(@"shared")] ? ((id (*)(id, SEL))objc_msgSend)(hc, NSSelectorFromString(@"shared")) : nil;
    if (helper && [helper respondsToSelector:sel]) {
        ReuseDiagLog([NSString stringWithFormat:@"search locate: reopen panel cat=%@", cat]);
        ((void (*)(id, SEL, id))objc_msgSend)(helper, sel, nil);
        if (cat.length) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchReopenCategory(cat, 20); });
    }
}
@end
// 右边缘左滑：在卡片子页里 = ‹ 回面板（不走我们的跟手返回，那张截图是群详情页）
static BOOL ReuseSearchNavSubEdge(UINavigationController *nav) {
    if (![nav.topViewController isKindOfClass:[ReuseSearchCardHost class]]) return NO;
    [(ReuseSearchCardHost *)nav.topViewController back];
    return YES;
}
@interface ReuseSearchBarTarget : NSObject
+ (instancetype)shared;
- (void)back;
- (void)close;
- (void)right;
@end
// r17：主面板左上角 = 设置按钮（‹ 只在子页）；早期两种子页（搜索页自己 push / present 的）右上角按钮代理成 ✕ 左边的玻璃圆按钮
static NSInteger gReuseSearchBackMode = 0;   // 0 = ‹，1 = 设置
static UIButton *gReuseSearchRightProxy = nil;
static char kReuseSearchStashRightKey;
static __weak UIViewController *gReuseSearchRightTop = nil;
static void ReuseSearchSheetPreClose(void (^go)(void));   // r22：定义在 SlideOut 后面
static void ReuseSearchSheetCloseAll(void) {
    gReuseSearchUserClosed = YES;
    UIViewController *vc = gReuseSearchSheetVC;
    UIButton *b = gReuseSearchSheetCancel;
    void (^go)(void) = ^{
        if (b) [b sendActionsForControlEvents:UIControlEventTouchUpInside];
        else [vc.presentingViewController dismissViewControllerAnimated:YES completion:nil];
    };
    // r22：先自己播完收起动画（打开的反过来），再交给微信的「取消」；微信的取消一来就不带动画关、直接回聊天页
    void (^go2)(void) = ^{ ReuseSearchSheetPreClose(go); };
    UIViewController *sub = gReuseSearchSubVC;
    if (sub && sub.view.window) [sub dismissViewControllerAnimated:NO completion:go2];
    else go2();
}
@implementation ReuseSearchBarTarget
+ (instancetype)shared { static ReuseSearchBarTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [ReuseSearchBarTarget new]; }); return t; }
- (void)back {
    UIViewController *sub = gReuseSearchSubVC;
    if (sub && sub.view.window) {
        UINavigationController *sn = ReuseSearchFindNav(sub);
        if (sn && sn.viewControllers.count > 1) { [sn popViewControllerAnimated:YES]; return; }
        ReuseDiagLog(@"search sub page back: dismiss");
        [sub dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    UIViewController *ps = ReuseSearchPushedSub(gReuseSearchSheetVC);
    if (ps) { ReuseDiagLog(@"search sub page back: pop"); [ps.navigationController popViewControllerAnimated:YES]; return; }
    // r17：主面板左上角是设置按钮：开/关设置小窗（原来这里是关面板）
    ReuseSearchPanelSettingsToggle();
}
- (void)close { ReuseSearchSheetCloseAll(); }
- (void)right {
    UIViewController *top = gReuseSearchRightTop;
    NSArray *items = top ? objc_getAssociatedObject(top, &kReuseSearchStashRightKey) : nil;
    UIBarButtonItem *it = items.firstObject;
    ReuseDiagLog([NSString stringWithFormat:@"search sub page right proxy tap %@ item=%d", NSStringFromClass([top class]), it != nil]);
    if (it) ReuseSearchItemFire(it);
}
@end
// 子页用的卡片外形（和主面板同一个位置），anchor = 子页导航栏，让它贴在卡片顶部
static void ReuseSearchCardLayout(UIView *v, UIView *bg, UIView *anchor, CGFloat wantOff, CGFloat *oy, BOOL *oySet) {
    UIView *c = v.superview;
    if (!c || !CGAffineTransformIsIdentity(v.transform)) return;
    CGRect P = ReuseSearchSheetPanelRect(c);
    CGFloat R = ReuseSearchSheetRadius();
    if (!*oySet) { *oy = P.origin.y; *oySet = YES; }
    for (int it = 0; it < 3; it++) {
        CGRect want = CGRectMake(P.origin.x, *oy, P.size.width, CGRectGetMaxY(P) - *oy);
        if (!CGRectEqualToRect(v.frame, want)) { v.frame = want; [v layoutIfNeeded]; }
        if (!anchor || !anchor.window || anchor.hidden) break;
        CGFloat top = [anchor convertRect:anchor.bounds toView:c].origin.y;
        CGFloat diff = (P.origin.y + wantOff) - top;
        if (fabs(diff) < 1) break;
        *oy = MIN(P.origin.y + 40, *oy + diff);
    }
    CGRect mr = CGRectMake(0, P.origin.y - v.frame.origin.y, P.size.width, P.size.height);
    CAShapeLayer *m = [v.layer.mask isKindOfClass:[CAShapeLayer class]] ? (CAShapeLayer *)v.layer.mask : nil;
    if (!m) { m = [CAShapeLayer layer]; v.layer.mask = m; }
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:mr cornerRadius:R];
    if (!m.path || !CGPathEqualToPath(m.path, path.CGPath)) { m.frame = v.bounds; m.path = path.CGPath; }
    if (bg && !CGRectEqualToRect(bg.frame, P)) bg.frame = P;
    if (bg && fabs(bg.layer.cornerRadius - R) > 0.1) bg.layer.cornerRadius = R;   // r17
}
// 顶栏：主页面 = ‹（关面板）+ 搜索胶囊 + 微信的 ✕；子页 = ‹（回功能格子）+ 微信标题/右上角 + 我们的 ✕（没有右上角按钮时）
// ================= r21：主面板自己的搜索框 =================
static UISearchBar *ReuseSearchMainBar(UIViewController *vc, UITextField **outTf);   // 定义在 FitRow 那段
@interface ReuseSearchOwnTarget : NSObject <UITextFieldDelegate>
+ (instancetype)shared;
- (void)changed:(UITextField *)tf;
- (void)editBegan:(UITextField *)tf;
- (void)editEnded:(UITextField *)tf;
- (void)capTap:(UITapGestureRecognizer *)g;
@end
// r22：放大镜 +「搜索」占位字整组在胶囊里水平、竖直居中（没字且没在编辑时）；编辑中或有字时输入框铺满、文字和光标靠左（放大镜在最左）。
// 状态变了才带一个轻动画（0.22 秒）。输入框变窄时点胶囊空白处也能聚焦（胶囊上的点按手势）。
static int gReuseSearchOwnCenterState = -1;   // -1 未知 0 靠左 1 居中 2 编辑中（r26）
static NSAttributedString *gReuseSearchOwnPlaceholderSaved = nil;   // r26：编辑时清掉占位，结束时放回
static BOOL gReuseSearchOwnCenterLogged = NO;
static void ReuseSearchOwnPlaceholderFit(BOOL animated) {
    UIView *cap = gReuseSearchOwnCap;
    UITextField *tf = gReuseSearchOwnField;
    if (!cap || !tf) return;
    CGSize cs = cap.bounds.size;
    if (cs.width < 60 || cs.height < 20) return;
    CGRect full = CGRectMake(6, 4, MAX(40, cs.width - 16), cs.height - 8);
    // r26：编辑中（第一响应者）不管有没有字，放大镜和「搜索」占位都完全不显示，光标在最左；不编辑时照旧（没字居中、有字靠左带放大镜）
    BOOL editing = tf.isFirstResponder;
    if (!gReuseSearchOwnPlaceholderSaved && tf.attributedPlaceholder.string.length) gReuseSearchOwnPlaceholderSaved = [tf.attributedPlaceholder copy];
    if (editing) {
        if (tf.leftViewMode != UITextFieldViewModeNever) tf.leftViewMode = UITextFieldViewModeNever;
        if (tf.leftView && !tf.leftView.hidden) tf.leftView.hidden = YES;
        if (tf.attributedPlaceholder.string.length) tf.attributedPlaceholder = nil;
        full = CGRectMake(14, 4, MAX(40, cs.width - 24), cs.height - 8);
    } else {
        if (tf.leftViewMode != UITextFieldViewModeAlways) tf.leftViewMode = UITextFieldViewModeAlways;
        if (tf.leftView.hidden) tf.leftView.hidden = NO;
        if (!tf.attributedPlaceholder.string.length && gReuseSearchOwnPlaceholderSaved) tf.attributedPlaceholder = gReuseSearchOwnPlaceholderSaved;
    }
    BOOL centered = !editing && tf.text.length == 0;
    CGRect want = full;
    if (centered) {
        NSString *ph = tf.attributedPlaceholder.string.length ? tf.attributedPlaceholder.string : @"搜索";
        UIFont *f = tf.font ?: [UIFont systemFontOfSize:17];
        CGFloat tw = ceil([ph sizeWithAttributes:@{NSFontAttributeName: f}].width);
        CGFloat lw = tf.leftView ? tf.leftView.bounds.size.width : 0;
        CGFloat gw = MIN(full.size.width, lw + tw + 6);
        want = CGRectMake(floor((cs.width - gw) / 2.0), full.origin.y, gw, full.size.height);
    }
    int st = editing ? 2 : (centered ? 1 : 0);
    BOOL changed = gReuseSearchOwnCenterState != st;
    gReuseSearchOwnCenterState = st;
    if (ReuseRectNear(tf.frame, want)) return;
    if (editing && changed) animated = NO;   // r26：进编辑时直接到最左（放大镜 / 占位已藏，不需要滑过去）
    if (animated && changed && tf.window) {
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            tf.frame = want;
            [tf layoutIfNeeded];
        } completion:nil];
    } else tf.frame = want;
    if (!gReuseSearchOwnCenterLogged || changed) {
        static int nlog = 0;
        if (nlog < 12) { nlog++; ReuseDiagLog([NSString stringWithFormat:@"search own placeholder centered=%d editing=%d tf=%@ cap=%@ anim=%d", st == 1 ? 1 : 0, editing ? 1 : 0, NSStringFromCGRect(want), NSStringFromCGSize(cs), (animated && changed) ? 1 : 0]); }
        gReuseSearchOwnCenterLogged = YES;
    }
}
static UISearchController *ReuseSearchOwnFindSC(UIViewController *vc, UISearchBar *bar) {
    UISearchController *sc = nil;
    @try {
        id x = vc.navigationItem.searchController;
        if ([x isKindOfClass:[UISearchController class]]) sc = (UISearchController *)x;
    } @catch (__unused NSException *e) { sc = nil; }
    if (!sc) {
        for (NSString *k in @[@"searchController", @"m_searchController", @"mSearchController", @"m_oSearchController"]) {
            BOOL has = [vc respondsToSelector:NSSelectorFromString(k)] || class_getInstanceVariable([vc class], k.UTF8String) != NULL ||
                       class_getInstanceVariable([vc class], [@"_" stringByAppendingString:k].UTF8String) != NULL;
            if (!has) continue;
            id x = nil;
            @try { x = [vc valueForKey:k]; } @catch (__unused NSException *e) { x = nil; }
            if ([x isKindOfClass:[UISearchController class]]) { sc = (UISearchController *)x; break; }
        }
    }
    if (!sc) {
        for (Class k = [vc class]; k && k != [UIViewController class] && !sc; k = class_getSuperclass(k)) {
            unsigned int n = 0;
            Ivar *list = class_copyIvarList(k, &n);
            for (unsigned int i = 0; i < n && !sc; i++) {
                const char *ty = ivar_getTypeEncoding(list[i]);
                if (!ty || ty[0] != '@' || !strstr(ty, "SearchController")) continue;   // 只读类型名里带 SearchController 的实例变量
                id o = nil;
                @try { o = object_getIvar(vc, list[i]); } @catch (__unused NSException *e) { o = nil; }
                if ([o isKindOfClass:[UISearchController class]]) sc = (UISearchController *)o;
            }
            if (list) free(list);
        }
    }
    if (!sc) {
        for (UIViewController *ch in vc.childViewControllers) {
            if ([ch isKindOfClass:[UISearchController class]]) { sc = (UISearchController *)ch; break; }
        }
    }
    if (!sc && [vc.presentedViewController isKindOfClass:[UISearchController class]]) sc = (UISearchController *)vc.presentedViewController;
    if (!sc && bar) {
        id d = bar.delegate;
        if ([d isKindOfClass:[UISearchController class]]) sc = (UISearchController *)d;
    }
    return sc;
}
static NSInteger ReuseSearchOwnResultCount(UIViewController *vc) {
    NSInteger n = 0;
    NSMutableArray *roots = [NSMutableArray array];
    if (vc.isViewLoaded) [roots addObject:vc.view];
    UISearchController *sc = gReuseSearchOwnSC;
    UIViewController *rc = sc.searchResultsController;
    if (rc && rc.isViewLoaded && rc.view.window && vc.isViewLoaded && ![rc.view isDescendantOfView:vc.view]) [roots addObject:rc.view];
    for (UIView *root in roots) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:root];
        NSUInteger i = 0;
        while (i < q.count && i < 500) {
            UIView *x = q[i++];
            if (x.hidden || x.alpha < 0.01) continue;
            if ([x isKindOfClass:[UITableView class]]) {
                UITableView *tv = (UITableView *)x;
                @try {
                    NSInteger ns = tv.numberOfSections;
                    for (NSInteger s2 = 0; s2 < ns; s2++) n += [tv numberOfRowsInSection:s2];
                } @catch (__unused NSException *e) {}
                continue;
            }
            if ([x isKindOfClass:[UICollectionView class]]) {
                UICollectionView *cv = (UICollectionView *)x;
                @try {
                    NSInteger ns = cv.numberOfSections;
                    for (NSInteger s2 = 0; s2 < ns; s2++) n += [cv numberOfItemsInSection:s2];
                } @catch (__unused NSException *e) {}
                continue;
            }
            [q addObjectsFromArray:x.subviews];
        }
    }
    return n;
}
// 文字转给原生搜索：搜索栏 / 输入框 text，再走原生的「文字变了」：
//  输入框上有搜索栏挂的 EditingChanged 动作 → 直接发这个事件（和键盘打字一样）；
//  否则调搜索栏代理 searchBar:textDidChange: + UISearchController 的 updateSearchResultsForSearchController:；都没有就发事件 + 通知。
// UISearchController 有结果更新器、还没进搜索状态、要搜的字不为空：先进搜索状态（导航栏不收起；原生栏是透明的、布局锁住，看不到跳）。
static void ReuseSearchOwnForward(NSString *q, BOOL submit) {
    UIViewController *vc = gReuseSearchOwnVC;
    if (!vc) return;
    UISearchBar *bar = gReuseSearchOwnBar;
    UITextField *ntf = gReuseSearchOwnNativeTf;
    NSString *text = q ?: @"";
    NSMutableString *path = [NSMutableString string];
    BOOL act = NO;
    @try {
        if (bar && ![(bar.text ?: @"") isEqualToString:text]) bar.text = text;
        if (ntf && ![(ntf.text ?: @"") isEqualToString:text]) ntf.text = text;
        UISearchController *sc = gReuseSearchOwnSC;
        if (!submit && text.length && sc && !sc.active && sc.searchResultsUpdater) {
            if (sc.hidesNavigationBarDuringPresentation) sc.hidesNavigationBarDuringPresentation = NO;
            sc.active = YES;
            act = YES;
        }
        if (submit) {
            id<UISearchBarDelegate> d = bar.delegate;
            if (bar && [d respondsToSelector:@selector(searchBarSearchButtonClicked:)]) { [d searchBarSearchButtonClicked:bar]; [path appendString:@"submit-delegate"]; }
            else if (ntf) { [ntf sendActionsForControlEvents:UIControlEventEditingDidEndOnExit]; [path appendString:@"submit-action"]; }
        } else {
            BOOL nativeAction = NO;
            if (ntf && bar) {
                NSArray *acts = [ntf actionsForTarget:bar forControlEvent:UIControlEventEditingChanged];
                nativeAction = acts.count > 0;
            }
            if (nativeAction) {
                [ntf sendActionsForControlEvents:UIControlEventEditingChanged];
                [path appendString:@"native"];
            } else {
                id<UISearchBarDelegate> d = bar.delegate;
                if (bar && [d respondsToSelector:@selector(searchBar:textDidChange:)]) { [d searchBar:bar textDidChange:text]; [path appendString:@"delegate"]; }
                id<UISearchResultsUpdating> up = sc.searchResultsUpdater;
                if (sc && up && [up respondsToSelector:@selector(updateSearchResultsForSearchController:)]) {
                    [up updateSearchResultsForSearchController:sc];
                    [path appendString:(path.length ? @"+updater" : @"updater")];
                }
                if (!path.length && ntf) {
                    [ntf sendActionsForControlEvents:UIControlEventEditingChanged];
                    [[NSNotificationCenter defaultCenter] postNotificationName:UITextFieldTextDidChangeNotification object:ntf];
                    [path appendString:@"action"];
                }
            }
        }
    } @catch (NSException *e) {
        [path appendFormat:@" exc=%@", e.name];
    }
    if (gReuseSearchOwnLogN >= 40) return;
    NSUInteger seq = ++gReuseSearchOwnSeq;
    NSUInteger len = text.length;
    NSString *pth = [path copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (seq != gReuseSearchOwnSeq || gReuseSearchOwnLogN >= 40) return;   // 连续打字只记最后一次
        gReuseSearchOwnLogN++;
        UIViewController *v2 = gReuseSearchOwnVC;
        NSInteger n = -1;
        @try { if (v2) n = ReuseSearchOwnResultCount(v2); } @catch (__unused NSException *e) { n = -1; }
        UISearchController *sc2 = gReuseSearchOwnSC;
        ReuseDiagLog([NSString stringWithFormat:@"search own field q=%lu results=%ld path=%@ act=%d active=%d submit=%d", (unsigned long)len, (long)n, pth.length ? pth : @"none", act ? 1 : 0, sc2.active ? 1 : 0, submit ? 1 : 0]);
    });
}
@implementation ReuseSearchOwnTarget
+ (instancetype)shared { static ReuseSearchOwnTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [ReuseSearchOwnTarget new]; }); return t; }
- (void)changed:(UITextField *)tf { ReuseSearchOwnForward(tf.text, NO); ReuseSearchOwnPlaceholderFit(YES); }
- (void)editBegan:(UITextField *)tf { (void)tf; ReuseSearchOwnPlaceholderFit(YES); }
- (void)editEnded:(UITextField *)tf { (void)tf; ReuseSearchOwnPlaceholderFit(YES); }
- (void)capTap:(UITapGestureRecognizer *)g {
    (void)g;
    UITextField *tf = gReuseSearchOwnField;
    if (tf.window && !tf.isFirstResponder && !gReuseSearchFocusHold) [tf becomeFirstResponder];
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    ReuseSearchOwnForward(tf.text, YES);
    [tf resignFirstResponder];
    return YES;
}
- (BOOL)textFieldShouldClear:(UITextField *)tf {
    dispatch_async(dispatch_get_main_queue(), ^{ ReuseSearchOwnForward(@"", NO); });
    return YES;
}
@end
// 原生搜索栏：透明、不接触摸、无障碍隐藏（不移除、不设 hidden，微信和 UISearchController 照常用它）
static void ReuseSearchOwnHideNative(UIViewController *vc) {
    if (!ReuseSearchOwnActive(vc)) return;
    UIView *hv = gReuseSearchOwnNativeHost;
    if (!hv) {
        UITextField *t2 = nil;
        UISearchBar *b2 = ReuseSearchMainBar(vc, &t2);
        if (b2) { gReuseSearchOwnBar = b2; hv = b2; }
        if (t2) gReuseSearchOwnNativeTf = t2;
        if (!hv) hv = gReuseSearchOwnNativeTf;
        gReuseSearchOwnNativeHost = hv;
    }
    if (!hv) return;
    if (hv.alpha > 0.001) hv.alpha = 0;
    if (hv.userInteractionEnabled) hv.userInteractionEnabled = NO;
    if (!hv.accessibilityElementsHidden) hv.accessibilityElementsHidden = YES;
    UITextField *ntf = gReuseSearchOwnNativeTf;
    if (ntf.isFirstResponder && gReuseSearchOwnField.window && !gReuseSearchOwnCap.hidden) {
        [ntf resignFirstResponder];
        [gReuseSearchOwnField becomeFirstResponder];
    }
    if (!gReuseSearchOwnHiddenLogged) {
        gReuseSearchOwnHiddenLogged = YES;
        UIView *c = vc.view.superview;
        ReuseDiagLog([NSString stringWithFormat:@"search native bar hidden cls=%@ frame=%@ sc=%d", NSStringFromClass([hv class]), c ? NSStringFromCGRect([hv convertRect:hv.bounds toView:c]) : @"?", gReuseSearchOwnSC != nil ? 1 : 0]);
    }
}
// 原生输入框要拿焦点（微信自动聚焦 / UISearchController 进搜索状态）：挡掉，焦点给我们的输入框
static BOOL ReuseSearchOwnBlocksNative(UITextField *tf) {
    UIViewController *vc = gReuseSearchOwnVC;
    UITextField *own = gReuseSearchOwnField;
    if (!tf || !own || tf == own || !vc || vc != gReuseSearchSheetVC) return NO;
    if (!own.window || gReuseSearchOwnCap.hidden) return NO;
    UIView *host = gReuseSearchOwnNativeHost;
    BOOL native = tf == gReuseSearchOwnNativeTf || (host && [tf isDescendantOfView:host]);
    if (!native) return NO;
    if (!own.isFirstResponder && !gReuseSearchFocusHold) {
        dispatch_async(dispatch_get_main_queue(), ^{
            UITextField *o2 = gReuseSearchOwnField;
            if (o2.window && !o2.isFirstResponder) [o2 becomeFirstResponder];
        });
    }
    static int nRedir = 0;
    if (nRedir < 5) { nRedir++; ReuseDiagLog(@"search own field: native focus redirected"); }
    return YES;
}
static void ReuseSearchOwnFieldLayout(UIViewController *vc, BOOL show) {
    UIView *cap = gReuseSearchOwnCap;
    if (!cap || !ReuseSearchOwnActive(vc)) return;
    UIView *c = vc.view.superview;
    if (!c) return;
    if (cap.superview != c) { [cap removeFromSuperview]; cap.transform = vc.view.transform; [c addSubview:cap]; }
    else if ([c.subviews indexOfObject:cap] < [c.subviews indexOfObject:vc.view]) [c bringSubviewToFront:cap];
    if (cap.hidden == show) cap.hidden = !show;
    if (!show) {
        if (gReuseSearchOwnField.isFirstResponder) [gReuseSearchOwnField resignFirstResponder];
        return;
    }
    CGRect cr = ReuseSearchMainCapsuleRect(c, gReuseSearchOwnMidY);
    if (CGAffineTransformIsIdentity(cap.transform) && !ReuseRectNear(cap.frame, cr)) cap.frame = cr;
    ReuseSearchOwnPlaceholderFit(NO);   // r22：没字没编辑时放大镜 + 占位字居中，否则铺满靠左（状态变化的动画由编辑事件带）
}
static void ReuseSearchOwnTeardown(BOOL restoreNative) {
    if (restoreNative) {
        UIView *hv = gReuseSearchOwnNativeHost;
        if (hv) { hv.alpha = 1; hv.userInteractionEnabled = YES; hv.accessibilityElementsHidden = NO; }
    }
    if (gReuseSearchOwnField.isFirstResponder) [gReuseSearchOwnField resignFirstResponder];
    gReuseSearchOwnField.text = @"";
    [gReuseSearchOwnCap removeFromSuperview];
    gReuseSearchOwnCap.transform = CGAffineTransformIdentity;
    gReuseSearchOwnCap.alpha = 1;
    gReuseSearchOwnVC = nil;
    gReuseSearchOwnBar = nil;
    gReuseSearchOwnNativeTf = nil;
    gReuseSearchOwnNativeHost = nil;
    gReuseSearchOwnSC = nil;
}
// 打开时（Restyle 里第一次 ApplyFrame 之后、打开动画之前，vc.view 还没有变换）：量原生输入框的竖直中线并锁住，建胶囊和输入框，藏原生栏
static void ReuseSearchOwnFieldSetup(UIViewController *vc) {
    UIView *c = vc.view.superview;
    if (!vc || !c) return;
    if (ReuseSearchPushedSub(vc)) return;
    UITextField *ntf = nil;
    UISearchBar *bar = ReuseSearchMainBar(vc, &ntf);
    if (!ntf) ntf = ReuseFindTextField(vc.view, 14);
    if (!bar && !ntf) { ReuseDiagLog(@"search own field skip: no native bar"); return; }
    UIView *hostV = bar;
    if (!hostV) {
        hostV = ntf;
        UIView *up = ntf.superview;
        for (int lv = 0; lv < 4 && up && up != vc.view; lv++, up = up.superview) {
            if ([NSStringFromClass([up class]) containsString:@"SearchBar"]) { hostV = up; break; }
        }
    }
    CGRect P = ReuseSearchSheetPanelRect(c);
    CGFloat mid = P.origin.y + 48;
    UIView *ref = ntf ?: (UIView *)bar;
    if (ref.window && CGAffineTransformIsIdentity(vc.view.transform)) {
        CGFloat m = CGRectGetMidY([ref convertRect:ref.bounds toView:c]);
        if (m > P.origin.y + 10 && m < P.origin.y + 160) mid = m;
    }
    gReuseSearchOwnVC = vc;
    gReuseSearchOwnBar = bar;
    gReuseSearchOwnNativeTf = ntf;
    gReuseSearchOwnNativeHost = hostV;
    gReuseSearchOwnSC = ReuseSearchOwnFindSC(vc, bar);
    gReuseSearchOwnMidY = mid;
    gReuseSearchOwnHiddenLogged = NO;
    gReuseSearchOwnLogN = 0;
    gReuseSearchOwnCenterState = -1;   // r22
    gReuseSearchOwnCenterLogged = NO;
    if (!gReuseSearchOwnCap) {
        UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        UIVisualEffectView *gv = [[UIVisualEffectView alloc] initWithEffect:g];
        gv.tag = 9467;
        gv.clipsToBounds = YES;
        gv.layer.cornerRadius = 24;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        gv.layer.borderWidth = 0.5;
        gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
        UITextField *tf = [[UITextField alloc] initWithFrame:CGRectZero];
        tf.tag = 9468;
        tf.borderStyle = UITextBorderStyleNone;
        tf.backgroundColor = [UIColor clearColor];
        tf.font = [UIFont systemFontOfSize:17];
        tf.textColor = [UIColor labelColor];
        tf.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"搜索" attributes:@{NSForegroundColorAttributeName: [UIColor secondaryLabelColor]}];
        UIImageView *mg = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightMedium]]];
        mg.tintColor = [UIColor secondaryLabelColor];
        mg.contentMode = UIViewContentModeCenter;
        mg.frame = CGRectMake(0, 0, 30, 32);
        tf.leftView = mg;
        tf.leftViewMode = UITextFieldViewModeAlways;
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        tf.returnKeyType = UIReturnKeySearch;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.delegate = [ReuseSearchOwnTarget shared];
        [tf addTarget:[ReuseSearchOwnTarget shared] action:@selector(changed:) forControlEvents:UIControlEventEditingChanged];
        [tf addTarget:[ReuseSearchOwnTarget shared] action:@selector(editBegan:) forControlEvents:UIControlEventEditingDidBegin];   // r22
        [tf addTarget:[ReuseSearchOwnTarget shared] action:@selector(editEnded:) forControlEvents:UIControlEventEditingDidEnd];
        [gv.contentView addSubview:tf];
        UITapGestureRecognizer *capTap = [[UITapGestureRecognizer alloc] initWithTarget:[ReuseSearchOwnTarget shared] action:@selector(capTap:)];   // r22：输入框居中变窄时点胶囊空白处也聚焦
        capTap.cancelsTouchesInView = NO;
        [gv addGestureRecognizer:capTap];
        gReuseSearchOwnCap = gv;
        gReuseSearchOwnField = tf;
    }
    NSString *pre = ntf.text.length ? ntf.text : bar.text;
    gReuseSearchOwnField.text = pre ?: @"";
    gReuseSearchOwnCap.hidden = NO;
    gReuseSearchOwnCap.alpha = 1;
    if (gReuseSearchOwnCap.superview != c) { [gReuseSearchOwnCap removeFromSuperview]; [c addSubview:gReuseSearchOwnCap]; }
    gReuseSearchOwnCap.transform = vc.view.transform;
    ReuseSearchOwnFieldLayout(vc, YES);
    ReuseSearchOwnHideNative(vc);
    UISearchController *sc = gReuseSearchOwnSC;
    ReuseDiagLog([NSString stringWithFormat:@"search own field setup mid=%.1f cap=%@ bar=%@ tf=%@ sc=%d updater=%d active=%d", mid,
        NSStringFromCGRect(gReuseSearchOwnCap.frame), bar ? NSStringFromClass([bar class]) : @"none", ntf ? NSStringFromClass([ntf class]) : @"none",
        sc != nil ? 1 : 0, sc.searchResultsUpdater != nil ? 1 : 0, sc.active ? 1 : 0]);
    __weak UIViewController *wvc = vc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *sv = wvc;
        if (!sv || !ReuseSearchOwnActive(sv) || !sv.view.superview) return;
        UIView *cc = sv.view.superview;
        UIView *hv = gReuseSearchOwnNativeHost;
        UISearchController *sc2 = gReuseSearchOwnSC;
        ReuseDiagLog([NSString stringWithFormat:@"search own field +1s cap=%@ want=%@ native=%@ nativeAlpha=%.2f active=%d fr=%d", NSStringFromCGRect([gReuseSearchOwnCap convertRect:gReuseSearchOwnCap.bounds toView:cc]),
            NSStringFromCGRect(ReuseSearchMainCapsuleRect(cc, gReuseSearchOwnMidY)), hv ? NSStringFromCGRect([hv convertRect:hv.bounds toView:cc]) : @"none", hv ? (double)hv.alpha : -1.0,
            sc2.active ? 1 : 0, gReuseSearchOwnField.isFirstResponder ? 1 : 0]);
    });
}
static void ReuseSearchSheetBarLayout(UIViewController *vc) {
    UIView *c = vc.view.superview;
    if (!c) return;
    UIViewController *sub = gReuseSearchSubVC;
    BOOL presentedSub = sub && sub.view.window && sub.view.superview;
    UIViewController *pushed = presentedSub ? nil : ReuseSearchPushedSub(vc);
    UIView *host = presentedSub ? sub.view.superview : c;
    if (!gReuseSearchBack) {
        gReuseSearchBack = ReuseSearchGlassButton(@"chevron.left", 9435);
        [gReuseSearchBack addTarget:[ReuseSearchBarTarget shared] action:@selector(back) forControlEvents:UIControlEventTouchUpInside];
        gReuseSearchClose = ReuseSearchGlassButton(@"xmark", 9436);
        [gReuseSearchClose addTarget:[ReuseSearchBarTarget shared] action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    }
    if (!gReuseSearchRightProxy) {
        gReuseSearchRightProxy = ReuseSearchGlassButton(@"ellipsis", 9465);
        [gReuseSearchRightProxy addTarget:[ReuseSearchBarTarget shared] action:@selector(right) forControlEvents:UIControlEventTouchUpInside];
        gReuseSearchRightProxy.hidden = YES;
    }
    for (UIButton *b in @[gReuseSearchBack, gReuseSearchClose, gReuseSearchRightProxy]) {
        if (b.superview != host) { [b removeFromSuperview]; b.transform = presentedSub ? CGAffineTransformIdentity : vc.view.transform; [host addSubview:b]; }
        else if (host.subviews.lastObject != b && host.subviews.lastObject != gReuseSearchBack && host.subviews.lastObject != gReuseSearchClose) [host bringSubviewToFront:b];
    }
    CGRect P = ReuseSearchSheetPanelRect(host);
    UIViewController *top = presentedSub ? (ReuseSearchFindNav(sub).topViewController ?: sub) : pushed;
    CGFloat midY = P.origin.y + 44;
    BOOL hasRight = NO;
    if (top) {
        UINavigationBar *nb = top.navigationController.navigationBar;
        if (nb.window && !nb.hidden && !top.navigationController.navigationBarHidden) midY = CGRectGetMidY([nb convertRect:nb.bounds toView:host]);
        hasRight = top.navigationItem.rightBarButtonItems.count > 0 || top.navigationItem.rightBarButtonItem != nil;
        // r17：✕ 一直在：微信导航栏右上角的按钮收起来（存着），换成 ✕ 左边的玻璃圆按钮代理点击
        if (hasRight) {
            NSArray *items = top.navigationItem.rightBarButtonItems.count ? top.navigationItem.rightBarButtonItems : @[top.navigationItem.rightBarButtonItem];
            objc_setAssociatedObject(top, &kReuseSearchStashRightKey, items, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            top.navigationItem.rightBarButtonItems = nil;
            UIImage *im = ReuseSearchItemImage(items.firstObject, nil);
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
            [gReuseSearchRightProxy setImage:(im ? [im imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] : [UIImage systemImageNamed:@"ellipsis" withConfiguration:cfg]) forState:UIControlStateNormal];
            static int nRP = 0;
            if (nRP++ < 8) ReuseDiagLog([NSString stringWithFormat:@"search sub page right proxy %@ n=%lu img=%d", NSStringFromClass([top class]), (unsigned long)items.count, im != nil]);
        }
        gReuseSearchRightTop = top;
        hasRight = [(NSArray *)objc_getAssociatedObject(top, &kReuseSearchStashRightKey) count] > 0;
        if (top != gReuseSearchLastSub) {
            gReuseSearchLastSub = top;
            ReuseDiagLog([NSString stringWithFormat:@"search sub page show %@ via=%@ title=%@ right=%d", NSStringFromClass([top class]), presentedSub ? @"present" : @"push", top.navigationItem.title ?: top.title, hasRight]);
            __weak UIViewController *wt = top;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchTreeDump(wt.view, NSStringFromClass([wt class])); });
        }
        ReuseSearchSubNavStyle(top);
    } else if (ReuseSearchOwnActive(vc)) {
        midY = gReuseSearchOwnMidY;   // r21：打开时量好锁住，原生栏跳动不带动顶栏
    } else {
        UITextField *tf = ReuseFindTextField(vc.view, 14);
        if (tf.window) midY = CGRectGetMidY([tf convertRect:tf.bounds toView:host]);
    }
    CGRect bf = CGRectMake(P.origin.x + 16, midY - 24, 48, 48);   // r15：两侧 16 点、48 点
    if (CGAffineTransformIsIdentity(gReuseSearchBack.transform) && !CGRectEqualToRect(gReuseSearchBack.frame, bf)) gReuseSearchBack.frame = bf;
    CGRect cf = CGRectMake(CGRectGetMaxX(P) - 64, midY - 24, 48, 48);
    if (CGAffineTransformIsIdentity(gReuseSearchClose.transform) && !CGRectEqualToRect(gReuseSearchClose.frame, cf)) gReuseSearchClose.frame = cf;
    BOOL showClose = YES;   // r17：每一层都显示 ✕（r16 子页有右上角按钮时藏起）
    if (gReuseSearchClose.hidden == showClose) gReuseSearchClose.hidden = !showClose;
    BOOL showRight = top != nil && hasRight;
    CGRect rf = CGRectMake(cf.origin.x - 12 - 48, midY - 24, 48, 48);
    if (CGAffineTransformIsIdentity(gReuseSearchRightProxy.transform) && !CGRectEqualToRect(gReuseSearchRightProxy.frame, rf)) gReuseSearchRightProxy.frame = rf;
    if (gReuseSearchRightProxy.hidden == showRight) gReuseSearchRightProxy.hidden = !showRight;
    // r17：主面板左上角换成设置按钮（slider.horizontal.3，没有就 gearshape）；子页还是 ‹ 返回
    NSInteger mode = top ? 0 : 1;
    if (mode != gReuseSearchBackMode) {
        gReuseSearchBackMode = mode;
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
        UIImage *im = mode == 1 ? ([UIImage systemImageNamed:@"slider.horizontal.3" withConfiguration:cfg] ?: [UIImage systemImageNamed:@"gearshape" withConfiguration:cfg]) : [UIImage systemImageNamed:@"chevron.left" withConfiguration:cfg];
        [gReuseSearchBack setImage:im forState:UIControlStateNormal];
    }
    if (top) ReuseSearchPanelSettingsHide(NO);
    @try { ReuseSearchOwnFieldLayout(vc, top == nil && !presentedSub); } @catch (__unused NSException *e) {}   // r21
}
// 子页是 present 出来的：同样做成卡片，下面垫聊天页（打开前截的图，不含主面板）
static void ReuseSearchSubRestyle(UIViewController *sub, UIImage *backdrop) {
    UIView *v = sub.view, *c = v.superview;
    if (!v || !c) { ReuseDiagLog(@"search sub page: no container"); return; }
    @try {
        gReuseSearchSubVC = sub;
        gReuseSearchSubOYSet = NO;
        if (backdrop) {
            UIImageView *bd = [[UIImageView alloc] initWithImage:backdrop];
            bd.frame = c.bounds; bd.tag = 9437; bd.userInteractionEnabled = YES;
            [c insertSubview:bd belowSubview:v];
        }
        [gReuseSearchSubBg removeFromSuperview];
        UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:g];
        bg.tag = 9438; bg.userInteractionEnabled = NO; bg.clipsToBounds = YES;
        bg.layer.cornerCurve = kCACornerCurveContinuous;
        [c insertSubview:bg belowSubview:v];
        gReuseSearchSubBg = bg;
        UINavigationController *sn = ReuseSearchFindNav(sub);
        ReuseSearchCardLayout(v, bg, sn.navigationBar, 6, &gReuseSearchSubOY, &gReuseSearchSubOYSet);
        ReuseSearchSheetClear(sub);
        ReuseSearchSwipeInstall(v);   // r17
        ReuseDiagLog([NSString stringWithFormat:@"search sub page card %@ frame=%@", NSStringFromClass([sub class]), NSStringFromCGRect(v.frame)]);
    } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"search sub page card fail %@", e.reason]); }
}
// r16：主面板顶栏不再缩放整行（r15 缩到约 0.76，三个控件大小不一、错位）。
// 微信的「取消」藏起来，右上角用我们自己的 48 点 ✕；搜索胶囊固定画在 ‹ 和 ✕ 之间（各空 12 点），
// 微信的输入框横向挪进胶囊里（右边离 ✕ 再空 8 点），竖直位置不动。
// r17：微信的「取消」每帧找一次（可能被重建、换了一个按钮），藏起来；按钮本身保留（✕ 关面板还是发它的点击）
static BOOL ReuseSearchIsCancelBtn(UIView *v) {
    if (![v isKindOfClass:[UIButton class]]) return NO;
    NSString *t = [(UIButton *)v titleForState:UIControlStateNormal] ?: ((UIButton *)v).titleLabel.text;
    return [t isEqualToString:@"取消"] || [t isEqualToString:@"Cancel"];
}
static void ReuseSearchHideCancelBtn(UIButton *b) {
    if (!b) return;
    if (b.alpha > 0.001) b.alpha = 0;
    if (!b.hidden) b.hidden = YES;
    if (b.userInteractionEnabled) b.userInteractionEnabled = NO;
}
static void ReuseSearchHideCancel(UIViewController *vc) {
    UIView *v = vc.view;
    if (!v) return;
    UITextField *tf = ReuseFindTextField(v, 14);
    UIView *scope = tf ?: v;
    for (int lv = 0; lv < 4 && scope != v && scope.superview; lv++) scope = scope.superview;
    NSMutableArray *st = [NSMutableArray arrayWithObject:scope];
    int gd = 0;
    UIButton *found = nil;
    while (st.count && gd++ < 300) {
        UIView *x = st.lastObject; [st removeLastObject];
        if (x.tag >= 9431 && x.tag <= 9466) continue;
        if ([x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;   // 列表里的不算
        if (ReuseSearchIsCancelBtn(x)) { found = (UIButton *)x; ReuseSearchHideCancelBtn(found); continue; }
        [st addObjectsFromArray:x.subviews];
    }
    if (found && found != gReuseSearchSheetCancel) {
        gReuseSearchSheetCancel = found;
        ReuseDiagLog(@"search sheet: cancel found by tick, hidden");
    }
    ReuseSearchHideCancelBtn(gReuseSearchSheetCancel);
}
// r20：主面板搜索栏进胶囊（重做）。r19 静态排查：
//  1) 只按 ReuseFindTextField（深度优先第一个 UITextField，含隐藏的）找输入框，不一定是 WCSearchController 搜索栏里那个 UISearchBarTextField；
//  2) gReuseSearchFitBusy 置 YES 后中途抛异常就永远不复位（调用方的 @try 接住了），之后每次都直接 return，整个挪动再也不跑；
//  3) 只改输入框和它父层的 frame：UISearchBar 自己（含 _UISearchBarSearchContainerView）在每次布局时按自己的 bounds 把输入框放回原生位置，
//     UISearchBar layoutSubviews 的 hook 在父层布局之后、容器布局之前跑，改完又被容器盖回；
//  4) 诊断只在第一次调用（常常是打开动画里、vc.view 带缩放时）记一次，很快被子页树挤掉。
// 改为：找 WCSearchController 的 UISearchBar（searchBar 属性 → 视图树里看得见的 UISearchBar），把 UISearchBar 自己的 frame 设成胶囊（换到它父层坐标），
// 输入框和中间各层容器铺满搜索栏 bounds（输入框四边缩 4）；UISearchBar / UISearchTextField layoutSubviews 后 + Ticker 每帧重做；藏掉原生搜索栏底（背景图、_UISearchBarBackground、模糊）。
// 找不到 UISearchBar 就走 r19 的老办法。每个早退都记 `search bar fit skip reason=`（每次打开每个原因一次）。
static char kReuseSearchFitLogKey, kReuseSearchFitSkipKey;
static BOOL gReuseSearchFitBusy = NO;
static void ReuseSearchFitSkip(UIViewController *vc, NSString *reason) {
    if (!vc) return;
    NSMutableSet *done = objc_getAssociatedObject(vc, &kReuseSearchFitSkipKey);
    if (!done) { done = [NSMutableSet set]; objc_setAssociatedObject(vc, &kReuseSearchFitSkipKey, done, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if ([done containsObject:reason] || done.count > 12) return;
    [done addObject:reason];
    ReuseDiagLog([NSString stringWithFormat:@"search bar fit skip reason=%@", reason]);
}
// 主面板的 UISearchBar（以及它的输入框）
static UISearchBar *ReuseSearchMainBar(UIViewController *vc, UITextField **outTf) {
    UIView *v = vc.view;
    UISearchBar *bar = nil;
    @try {
        if ([vc respondsToSelector:NSSelectorFromString(@"searchBar")]) {
            id b = [vc valueForKey:@"searchBar"];
            if ([b isKindOfClass:[UISearchBar class]] && [(UIView *)b isDescendantOfView:v]) bar = b;
        }
    } @catch (__unused NSException *e) {}
    if (!bar) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:v];
        NSUInteger i = 0;
        while (i < q.count && i < 600) {
            UIView *x = q[i++];
            if (x.tag >= 9431 && x.tag <= 9466) continue;
            if ([x isKindOfClass:[UISearchBar class]] && !x.hidden && x.alpha > 0.01) { bar = (UISearchBar *)x; break; }
            if ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UICollectionViewCell class]]) continue;
            [q addObjectsFromArray:x.subviews];
        }
    }
    UITextField *tf = nil;
    if (bar) {
        tf = bar.searchTextField;   // iOS 13+（目标 iOS 14）
        if (!tf || tf.hidden || tf.alpha < 0.01 || ![tf isDescendantOfView:bar]) {
            // 微信自己的 MMUISearchBar 可能藏了系统输入框、放了自己的：取看得见的那个
            UITextField *alt = nil;
            NSMutableArray *q2 = [NSMutableArray arrayWithObject:bar];
            NSUInteger j = 0;
            while (j < q2.count && j < 200) {
                UIView *x = q2[j++];
                if ([x isKindOfClass:[UITextField class]]) { if (!x.hidden && x.alpha > 0.01) { alt = (UITextField *)x; break; } continue; }
                [q2 addObjectsFromArray:x.subviews];
            }
            if (alt) tf = alt;
            else if (!tf || ![tf isDescendantOfView:bar]) tf = ReuseFindTextField(bar, 8);
        }
    }
    if (outTf) *outTf = tf;
    return bar;
}
static UITextField *ReuseSearchMainField(UIViewController *vc) {
    UITextField *tf = nil;
    if (ReuseSearchMainBar(vc, &tf) && tf) return tf;
    return ReuseFindTextField(vc.view, 14);
}
// 原生搜索栏底：背景图、_UISearchBarBackground、大块模糊（我们的胶囊 9434 不碰，输入框里面不进）
static void ReuseSearchHideNativeBarBg(UISearchBar *bar, UITextField *tf) {
    if (bar.backgroundImage.size.width > 0 || !bar.backgroundImage) bar.backgroundImage = [UIImage new];
    if (bar.backgroundColor && CGColorGetAlpha(bar.backgroundColor.CGColor) > 0.01) bar.backgroundColor = [UIColor clearColor];
    NSMutableArray *st = [NSMutableArray arrayWithObject:@[bar, @0]];
    int gd = 0;
    while (st.count && gd++ < 120) {
        NSArray *e = st.lastObject; [st removeLastObject];
        UIView *x = e[0]; int d = [e[1] intValue];
        if (x.tag >= 9431 && x.tag <= 9466) continue;
        if (x == tf) continue;
        if (x != bar) {
            NSString *cn = NSStringFromClass([x class]);
            BOOL wide = x.bounds.size.width >= bar.bounds.size.width * 0.6;
            BOOL holdsTf = tf && [tf isDescendantOfView:x];
            if (!holdsTf && ([cn containsString:@"SearchBarBackground"] || [x isKindOfClass:[UIVisualEffectView class]] || (wide && [x isKindOfClass:[UIImageView class]]))) {
                if (!x.hidden) x.hidden = YES;
                continue;
            }
            if (wide && x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.01) x.backgroundColor = [UIColor clearColor];
        }
        if (d < 4) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
    }
}
static void ReuseSearchFitLogNow(UIViewController *vc, NSString *when) {
    UIView *c = vc.view.superview;
    UITextField *tf = nil;
    UISearchBar *bar = ReuseSearchMainBar(vc, &tf);
    if (!c) { ReuseDiagLog([NSString stringWithFormat:@"search bar fit %@ no superview", when]); return; }
    UIView *cap = tf.superview ? [tf.superview viewWithTag:9434] : nil;
    CGFloat midY = tf ? CGRectGetMidY([tf convertRect:tf.bounds toView:c]) : 0;
    ReuseDiagLog([NSString stringWithFormat:@"search bar fit %@ tf=%@ bar=%@ cap=%@ want=%@ barCls=%@ tfCls=%@ sup=%@ fr=%d vcT=%d",
        when, tf ? NSStringFromCGRect([tf convertRect:tf.bounds toView:c]) : @"none", bar ? NSStringFromCGRect([bar convertRect:bar.bounds toView:c]) : @"none",
        cap ? NSStringFromCGRect([cap convertRect:cap.bounds toView:c]) : @"none", NSStringFromCGRect(ReuseSearchMainCapsuleRect(c, midY)),
        bar ? NSStringFromClass([bar class]) : @"none", tf ? NSStringFromClass([tf class]) : @"none", tf.superview ? NSStringFromClass([tf.superview class]) : @"none",
        tf.isFirstResponder, !CGAffineTransformIsIdentity(vc.view.transform)]);
}
// r19 的老办法（找不到 UISearchBar 时用）：输入框铺满胶囊内部，搜索栏容器横向也铺到胶囊
static void ReuseSearchSheetFitRowLegacy(UIViewController *vc, UITextField *tf) {
    UIView *v = vc.view, *c = v.superview;
    UIView *sup = tf.superview;
    CGRect tr = [tf convertRect:tf.bounds toView:c];
    CGRect cap = ReuseSearchMainCapsuleRect(c, CGRectGetMidY(tr));
    CGFloat th = MIN(tr.size.height, cap.size.height);
    CGRect want = CGRectMake(cap.origin.x + 4, CGRectGetMidY(cap) - th / 2.0, cap.size.width - 8, th);
    NSString *scn = NSStringFromClass([sup class]);
    if (sup != v && sup.superview && ([scn containsString:@"SearchContainer"] || [scn containsString:@"SearchField"] || [scn containsString:@"SearchBar"])) {
        CGRect so = ReuseOrigFrame(sup);
        CGRect sr = [sup.superview convertRect:so toView:c];
        BOOL fits = sr.origin.x <= want.origin.x + 0.5 && CGRectGetMaxX(sr) >= CGRectGetMaxX(want) - 0.5;
        if (!fits || sup.clipsToBounds) {
            CGRect nsr = CGRectMake(cap.origin.x, sr.origin.y, cap.size.width, sr.size.height);
            CGRect ns = [c convertRect:nsr toView:sup.superview];
            ns.origin.y = so.origin.y; ns.size.height = so.size.height;
            if (!ReuseRectNear(sup.frame, ns)) ReuseSetFrameKeep(sup, ns);
        }
    }
    CGRect ws = [c convertRect:want toView:sup];
    if (!ReuseRectNear(tf.frame, ws)) tf.frame = ws;
    UIView *up = sup;
    for (int lv = 0; lv < 3 && up && up != v; lv++, up = up.superview) if (up.clipsToBounds) up.clipsToBounds = NO;
}
static void ReuseSearchSheetFitRow(UIViewController *vc) {
    if (!vc) return;
    if (ReuseSearchOwnActive(vc)) {   // r21：主面板用我们自己的搜索框：原生栏不挪，只保持透明 / 不接触摸
        @try { ReuseSearchOwnHideNative(vc); } @catch (__unused NSException *e) {}
        return;
    }
    UIView *v = vc.view, *c = v.superview;
    if (!c) { ReuseSearchFitSkip(vc, @"no superview"); return; }
    if (gReuseSearchFitBusy) return;   // 自己改 frame 引起的重入（不记）
    UITextField *tf = nil;
    UISearchBar *bar = ReuseSearchMainBar(vc, &tf);
    if (!bar) tf = ReuseFindTextField(v, 14);
    if (!tf) { ReuseSearchFitSkip(vc, bar ? @"bar without text field" : @"no text field"); return; }
    if (!tf.superview) { ReuseSearchFitSkip(vc, @"text field without superview"); return; }
    gReuseSearchFitBusy = YES;
    @try {
        UIButton *btn = gReuseSearchSheetCancel;
        if (btn) { if (btn.alpha > 0.001) btn.alpha = 0; if (btn.userInteractionEnabled) btn.userInteractionEnabled = NO; }
        // r15 留下的整行收窄/缩放撤掉
        UIView *row = tf.superview;
        for (int lv = 0; lv < 5 && row && row != v; lv++, row = row.superview) {
            if (objc_getAssociatedObject(row, &kReuseSearchRowScaleKey)) { objc_setAssociatedObject(row, &kReuseSearchRowScaleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); [row setNeedsLayout]; }
            if (!CGAffineTransformIsIdentity(row.transform)) row.transform = CGAffineTransformIdentity;
        }
        if (!bar || !bar.superview) {
            ReuseSearchFitSkip(vc, bar ? @"bar without superview, legacy" : @"no UISearchBar, legacy");
            ReuseSearchSheetFitRowLegacy(vc, tf);
        } else {
            // 1) 搜索栏自己 = 胶囊（竖直中线保持搜索栏现在的中线）
            CGRect br = [bar convertRect:bar.bounds toView:c];
            CGRect cap = ReuseSearchMainCapsuleRect(c, CGRectGetMidY(br));
            CGRect bw = [c convertRect:cap toView:bar.superview];
            if (!ReuseRectNear(bar.frame, bw)) bar.frame = bw;
            if (bar.clipsToBounds) bar.clipsToBounds = NO;
            // 2) 输入框和搜索栏之间的各层容器铺满搜索栏
            NSMutableArray *mids = [NSMutableArray array];
            for (UIView *x = tf.superview; x && x != bar; x = x.superview) [mids addObject:x];
            for (UIView *x in [mids reverseObjectEnumerator]) {
                if (!x.superview) continue;
                CGRect wf = [bar convertRect:bar.bounds toView:x.superview];
                if (!CGAffineTransformIsIdentity(x.transform)) x.transform = CGAffineTransformIdentity;
                if (!ReuseRectNear(x.frame, wf)) x.frame = wf;
                if (x.clipsToBounds) x.clipsToBounds = NO;
            }
            // 3) 输入框 = 搜索栏 bounds 四边缩 4
            CGRect tw = [bar convertRect:CGRectInset(bar.bounds, 4, 4) toView:tf.superview];
            if (!ReuseRectNear(tf.frame, tw)) tf.frame = tw;
            // 4) 原生搜索栏底藏掉
            ReuseSearchHideNativeBarBg(bar, tf);
        }
    } @catch (NSException *e) {
        ReuseSearchFitSkip(vc, [NSString stringWithFormat:@"exception %@", e.name]);
    } @finally {
        gReuseSearchFitBusy = NO;
    }
    if (!objc_getAssociatedObject(vc, &kReuseSearchFitLogKey)) {
        objc_setAssociatedObject(vc, &kReuseSearchFitLogKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ReuseSearchFitLogNow(vc, @"open");
        __weak UIViewController *wvc = vc;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *sv = wvc;
            if (sv && sv == gReuseSearchSheetVC) { @try { ReuseSearchFitLogNow(sv, @"+1s"); } @catch (__unused NSException *e) {} }
        });
    }
}
// r18：搜索栏进胶囊 + 清底（不写 vc.view.frame，动画中也能做）
static void ReuseSearchSheetOpenPrep(UIViewController *vc) {
    ReuseSearchHideCancel(vc);
    ReuseSearchSheetFitRow(vc);
    ReuseSearchSheetField(vc);
    ReuseSearchSheetClear(vc);
}
@implementation ReuseSearchSheetTicker
+ (instancetype)shared { static ReuseSearchSheetTicker *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [ReuseSearchSheetTicker new]; }); return t; }
- (void)start { if (self.link) return; self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)]; [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes]; }
- (void)stop { [self.link invalidate]; self.link = nil; }
- (void)tick {
    UIViewController *vc = gReuseSearchSheetVC;
    if (!vc) { [self stop]; return; }
    if (gReuseSearchOwnCap && !gReuseSearchOwnCap.hidden && (!vc.view.superview || gReuseSearchNavSub)) gReuseSearchOwnCap.hidden = YES;   // r21：卡片子页显示时我们的搜索胶囊也收起
    if (!vc.view.superview) { if (!gReuseSearchNavSub) [self stop]; return; }   // r14：卡片子页显示时面板暂时不在屏幕上
    if (gReuseSearchNavSub) return;
    if (gReuseSearchSheetAnimating || !CGAffineTransformIsIdentity(vc.view.transform)) {
        // r17：开/关动画、右滑/下拉跟手中不写 vc.view / 容器里的 frame。
        // r18：但搜索栏这几步（藏取消、挪进胶囊、胶囊、清底）照常做：它们按面板自己的坐标算，不然动画里搜索栏停在原生位置还带白条
        @try { if (!ReuseSearchPushedSub(vc)) ReuseSearchSheetOpenPrep(vc); } @catch (__unused NSException *e) {}
        return;
    }
    @try {
        if (!ReuseSearchPushedSub(vc)) { ReuseSearchHideCancel(vc); ReuseSearchSheetFitRow(vc); ReuseSearchSheetField(vc); }
        ReuseSearchSheetBarLayout(vc);
        UIViewController *sub = gReuseSearchSubVC;
        if (sub.view.window) ReuseSearchCardLayout(sub.view, gReuseSearchSubBg, ReuseSearchFindNav(sub).navigationBar, 6, &gReuseSearchSubOY, &gReuseSearchSubOYSet);
    } @catch (__unused NSException *e) {}
}
@end
static void ReuseSearchSheetApplyFrame(UIViewController *vc) {
    UIView *v = vc.view, *c = v.superview;
    if (!v || !c) return;
    if (!CGAffineTransformIsIdentity(v.transform)) return;
    CGRect P = ReuseSearchSheetPanelRect(c);
    CGFloat R = ReuseSearchSheetRadius();
    if (!gReuseSearchSheetOYSet) { gReuseSearchSheetOY = P.origin.y; gReuseSearchSheetOYSet = YES; }
    // 微信仍按全屏给状态栏留位置：量出搜索框实际位置，整页上移，让搜索框在拖动条下方约 16 点
    BOOL onSub = ReuseSearchPushedSub(vc) != nil;   // r13：子页显示时不按搜索框重新量
    if (ReuseSearchOwnActive(vc) && gReuseSearchSheetOYSet) onSub = YES;   // r21：有自己的搜索框后整页上移量锁住（原生栏跳动不再带动面板）
    for (int it = 0; it < 3; it++) {
        CGRect want = CGRectMake(P.origin.x, gReuseSearchSheetOY, P.size.width, CGRectGetMaxY(P) - gReuseSearchSheetOY);
        if (!CGRectEqualToRect(v.frame, want)) { v.frame = want; [v layoutIfNeeded]; }
        UITextField *tf = onSub ? nil : ReuseFindTextField(v, 14);
        if (!tf || !tf.window) break;
        CGFloat tfTop = [tf convertRect:tf.bounds toView:c].origin.y;
        CGFloat diff = (P.origin.y + 24) - tfTop;
        if (fabs(diff) < 1) break;
        gReuseSearchSheetOY = MIN(P.origin.y + 40, gReuseSearchSheetOY + diff);
    }
    // 裁成卡片形状（顶部多出来的部分裁掉）
    CGRect mr = CGRectMake(0, P.origin.y - v.frame.origin.y, P.size.width, P.size.height);
    CAShapeLayer *m = [v.layer.mask isKindOfClass:[CAShapeLayer class]] ? (CAShapeLayer *)v.layer.mask : nil;
    if (!m) { m = [CAShapeLayer layer]; v.layer.mask = m; }
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:mr cornerRadius:R];
    if (!m.path || !CGPathEqualToPath(m.path, path.CGPath)) { m.frame = v.bounds; m.path = path.CGPath; }
    v.layer.cornerRadius = 0; v.layer.masksToBounds = NO;
    if (!CGRectEqualToRect(gReuseSearchSheetBg.frame, P)) gReuseSearchSheetBg.frame = P;
    if (fabs(gReuseSearchSheetBg.layer.cornerRadius - R) > 0.1) gReuseSearchSheetBg.layer.cornerRadius = R;   // r17：圆角可在设置小窗里实时改
    gReuseSearchSheetGrab.frame = CGRectMake(CGRectGetMidX(P) - 18, P.origin.y + 6, 36, 5);
    if (gReuseSearchSheetGrab.superview == c) [c bringSubviewToFront:gReuseSearchSheetGrab];
}
static void ReuseSearchSheetKeep(int left) {
    UIViewController *vc = gReuseSearchSheetVC;
    if (!vc || vc.isBeingDismissed) return;
    if (!vc.view.superview || gReuseSearchNavSub) {   // r14：卡片子页显示时等它回来
        if (!vc.view.superview && !gReuseSearchNavSub) return;
        if (left > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchSheetKeep(left - 1); });
        return;
    }
    if (gReuseSearchSheetAnimating || !CGAffineTransformIsIdentity(vc.view.transform)) {   // r17：开/关动画、跟手中只清底色，不按变换后的坐标写 frame
        @try { ReuseSearchSheetClear(vc); } @catch (__unused NSException *e) {}
        if (left > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchSheetKeep(left - 1); });
        return;
    }
    @try {
        ReuseSearchSheetApplyFrame(vc);
        ReuseSearchSheetClear(vc);
        ReuseSearchSheetField(vc);
        if (!ReuseSearchPushedSub(vc)) ReuseSearchSheetGrid(vc);
        ReuseSearchSheetRows(vc.view);
        UIViewController *sub = gReuseSearchSubVC;
        if (sub.view.window) { ReuseSearchSheetClear(sub); ReuseSearchSheetRows(sub.view); }
    } @catch (__unused NSException *e) {}
    if (left <= 0) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchSheetKeep(left - 1); });
}
// 关闭：先自己把面板往下收，再交给微信自己的「取消」
// r17：✕ / 取消 / 主面板右滑关闭：按「打开/关闭动画」设置收起（浮现 = 缩到 0.94 下移 30 淡出；弹簧 = 先鼓一下再缩到 0.8 淡出），
// 收完再不带动画关掉。下拉关闭照旧往下收。
// r18：关闭一开始就把聊天页截图垫在暗层/面板正下面（淡出露出来的是聊天页，不是隐藏的「聊天信息」页）。
// 只有从聊天页进来（中间隔着群详情页）才垫；原生入口本来就在群详情页上，不垫。
// r18：关闭第一步先收键盘（[v endEditing:YES] 收不到微信的输入框），键盘和面板一起下去
static void ReuseSearchCloseKeyboard(UIViewController *vc) {
    gReuseSearchFocusHold = NO;
    UITextField *tf = ReuseFindTextField(vc.view, 14);
    BOOL was = tf.isFirstResponder || gReuseSearchOwnField.isFirstResponder;
    [tf resignFirstResponder];
    [gReuseSearchOwnField resignFirstResponder];   // r21
    [[UIApplication sharedApplication] sendAction:@selector(resignFirstResponder) to:nil from:nil forEvent:nil];
    ReuseDiagLog([NSString stringWithFormat:@"search close kb=%d", was ? 1 : 0]);
}
// r22：关闭时不再把聊天截图重新插到暗层正下面（日志 close cover in below=dim）。打开时垫的那张本来就在面板容器最底下，
// 留在原处（不在就补到最底下，index 0），暗层、玻璃、面板淡出时露出来的就是它，不会盖住收起动画。
static NSString *gReuseSearchCloseAnim = nil;
static void ReuseSearchCloseUnderlayBottom(UIViewController *vc) {
    if (gReuseSearchSheetNative || !gReuseSearchInfoVC) return;
    UIView *c = vc.view.superview;
    if (!c) return;
    gReuseSearchCoverHold = NO;
    UIView *cov = gReuseSearchCover;
    if (cov && cov.superview == c) { ReuseDiagLog(@"search close underlay kept bottom"); return; }
    if (!cov && gReuseSearchCoverImg) { cov = [[UIImageView alloc] initWithImage:gReuseSearchCoverImg]; gReuseSearchCover = cov; }
    if (!cov) return;
    [cov.layer removeAllAnimations];
    cov.alpha = 1; cov.hidden = NO; cov.userInteractionEnabled = NO;
    cov.frame = c.bounds;
    [cov removeFromSuperview];
    [c insertSubview:cov atIndex:0];
    ReuseDiagLog(@"search close underlay added bottom");
}
static void ReuseSearchSheetSlideOut(UIViewController *vc, void (^then)(void)) {
    UIView *v = vc.view;
    if (!v.superview) { if (then) then(); return; }
    ReuseSearchCloseKeyboard(vc);   // r18
    ReuseSearchCloseUnderlayBottom(vc);   // r22：只保证最底下有聊天页（不再插到暗层正下面）
    [v endEditing:YES];
    ReuseSearchPanelSettingsHide(NO);
    UIView *dim = gReuseSearchSheetDim;
    if (gReuseSearchDragClose) {
        // r22：下拉关闭也是打开的反过来：从手指松开的位置再往下 40、缩到 0.94、淡出，暗层一起淡出
        gReuseSearchDragClose = NO;
        CGFloat ty0 = v.transform.ty;
        gReuseSearchCloseAnim = @"drag";
        ReuseDiagLog([NSString stringWithFormat:@"search sheet close anim=drag ty=%.0f", ty0]);
        gReuseSearchSheetAnimating = YES;
        [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
            ReuseSearchSheetSetFx(vc, 0.94, 0, ty0 + 40);
            ReuseSearchSheetSetAlpha(vc, 0);
            dim.alpha = 0;
        } completion:^(__unused BOOL f) { gReuseSearchSheetAnimating = NO; if (then) then(); }];
        return;
    }
    CGFloat dx = v.transform.tx;   // 右滑关闭：从手指松开的位置接着收
    NSInteger style = ReuseSearchPanelAnimStyle();
    gReuseSearchCloseAnim = style == 1 ? @"spring" : @"fade";
    ReuseDiagLog([NSString stringWithFormat:@"search sheet close anim=%ld dx=%.0f", (long)style, dx]);
    gReuseSearchSheetAnimating = YES;
    void (^fin)(BOOL) = ^(__unused BOOL f) { gReuseSearchSheetAnimating = NO; if (then) then(); };
    if (style == 1) {
        [UIView animateWithDuration:0.08 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{
            ReuseSearchSheetSetFx(vc, 1.03, dx, 0);
        } completion:^(__unused BOOL f0) {
            [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
                ReuseSearchSheetSetFx(vc, 0.8, dx, 0);
                ReuseSearchSheetSetAlpha(vc, 0);
                dim.alpha = 0;
            } completion:fin];
        }];
    } else {
        [UIView animateWithDuration:0.24 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
            ReuseSearchSheetSetFx(vc, 0.94, dx, 30);
            ReuseSearchSheetSetAlpha(vc, 0);
            dim.alpha = 0;
        } completion:fin];
    }
}
// r22：✕ / 右滑 / 下拉 / 卡片页 ✕：先在面板上播完收起动画，然后才调微信的「取消」（微信取消时会改搜索状态，之前动画被它打断看不到）。
// 动画完 gReuseSearchPreClosed = YES，dismiss hook 看到它就不再播一遍、直接无动画关 + 回聊天页。1.2 秒内微信没来关，就自己关。
static BOOL gReuseSearchPreClosed = NO;
static NSUInteger gReuseSearchPreCloseSeq = 0;
static void ReuseSearchSheetPreClose(void (^go)(void)) {
    UIViewController *vc = gReuseSearchSheetVC;
    if (!vc || !vc.view.superview || gReuseSearchSheetAnimating || !gReuseSearchSheet) { if (go) go(); return; }
    NSUInteger seq = ++gReuseSearchPreCloseSeq;
    __weak UIViewController *wvc = vc;
    ReuseSearchSheetSlideOut(vc, ^{
        gReuseSearchPreClosed = YES;
        gReuseSearchSheetAnimating = YES;   // 等微信来关的这一小段里 Ticker 不重写 frame / 变换（面板保持收起后的样子），Forget 里复位
        if (go) go();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (seq != gReuseSearchPreCloseSeq || !gReuseSearchPreClosed) return;
            UIViewController *sv = wvc;
            if (sv && sv.view.window && sv == gReuseSearchSheetVC && sv.presentingViewController) {
                ReuseDiagLog(@"search close fallback: wechat cancel did not dismiss");
                [sv.presentingViewController dismissViewControllerAnimated:NO completion:nil];
            } else { gReuseSearchPreClosed = NO; if (!sv || sv != gReuseSearchSheetVC) gReuseSearchSheetAnimating = NO; }
        });
    });
}
// ================= r17：设置小窗（主面板左上角）=================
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
// 圆角改了：主面板、present 出来的子页卡片马上重排（push 进来的卡片页下次出现时重排）
static void ReuseSearchPanelRadiusChanged(void) {
    UIViewController *vc = gReuseSearchSheetVC;
    @try {
        if (vc.view.superview) ReuseSearchSheetApplyFrame(vc);
        UIViewController *sub = gReuseSearchSubVC;
        if (sub.view.window) ReuseSearchCardLayout(sub.view, gReuseSearchSubBg, ReuseSearchFindNav(sub).navigationBar, 6, &gReuseSearchSubOY, &gReuseSearchSubOYSet);
        ReuseSearchCardHost *h = [gReuseSearchNavSub isKindOfClass:[ReuseSearchCardHost class]] ? (ReuseSearchCardHost *)gReuseSearchNavSub : nil;
        if (h.isViewLoaded) { [h.view setNeedsLayout]; [h.view layoutIfNeeded]; }
    } @catch (__unused NSException *e) {}
}
static CGFloat ReuseSearchSliderAutoValue(void) { return MIN(56, MAX(16, ReuseSearchSheetAutoRadius())); }
@implementation ReuseSearchPanelSettings
+ (instancetype)shared { static ReuseSearchPanelSettings *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [ReuseSearchPanelSettings new]; }); return s; }
- (void)updateValue {
    CGFloat saved = ReuseSearchPanelSavedRadius();
    self.valueLabel.text = saved > 0 ? [NSString stringWithFormat:@"%d", (int)lround(MIN(56, MAX(16, saved)))] : [NSString stringWithFormat:@"自动 %d", (int)lround(ReuseSearchSheetAutoRadius())];
}
- (void)show {
    UIViewController *vc = gReuseSearchSheetVC;
    UIView *c = vc.view.superview;
    UIButton *gear = gReuseSearchBack;
    if (!c || gear.superview != c) return;
    [self hide:NO];
    CGRect P = ReuseSearchSheetPanelRect(c);
    UIControl *ca = [[UIControl alloc] initWithFrame:c.bounds];
    ca.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    ca.backgroundColor = [UIColor clearColor];
    ca.tag = 9464;
    [ca addTarget:self action:@selector(onCatcher) forControlEvents:UIControlEventTouchDown];
    [c addSubview:ca];
    self.catcher = ca;
    CGFloat pw = MIN(300, P.size.width - 32), ph = 166;
    CGRect gf = gear.frame;
    UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    UIVisualEffectView *pv = [[UIVisualEffectView alloc] initWithEffect:g];
    pv.frame = CGRectMake(gf.origin.x, CGRectGetMaxY(gf) + 8, pw, ph);
    pv.layer.cornerRadius = 24;
    pv.layer.cornerCurve = kCACornerCurveContinuous;
    pv.layer.borderWidth = 0.5;
    pv.layer.borderColor = ReuseSearchTileBorder().CGColor;
    pv.clipsToBounds = YES;
    pv.tag = 9463;
    UIView *cv = pv.contentView;
    UILabel *t1 = [[UILabel alloc] initWithFrame:CGRectMake(16, 14, pw - 32 - 80, 20)];
    t1.text = @"面板圆角";
    t1.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    t1.textColor = [UIColor labelColor];
    [cv addSubview:t1];
    UILabel *val = [[UILabel alloc] initWithFrame:CGRectMake(pw - 16 - 80, 14, 80, 20)];
    val.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightMedium];
    val.textColor = [UIColor secondaryLabelColor];
    val.textAlignment = NSTextAlignmentRight;
    [cv addSubview:val];
    self.valueLabel = val;
    UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(16, 42, pw - 32 - 66, 30)];
    sl.minimumValue = 16; sl.maximumValue = 56;
    ReuseStyleSlider(sl, ReuseAccentColor());
    CGFloat saved = ReuseSearchPanelSavedRadius();
    sl.value = (float)(saved > 0 ? MIN(56, MAX(16, saved)) : ReuseSearchSliderAutoValue());
    [sl addTarget:self action:@selector(onSlider:) forControlEvents:UIControlEventValueChanged];
    [sl addTarget:self action:@selector(onSliderEnd:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [cv addSubview:sl];
    self.slider = sl;
    UIButton *au = [UIButton buttonWithType:UIButtonTypeSystem];
    au.frame = CGRectMake(pw - 16 - 56, 42, 56, 30);
    [au setTitle:@"自动" forState:UIControlStateNormal];
    au.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    au.tintColor = [UIColor labelColor];
    au.backgroundColor = ReuseSearchTileColor();
    au.layer.cornerRadius = 15;
    au.layer.cornerCurve = kCACornerCurveContinuous;
    au.layer.borderWidth = 0.5;
    au.layer.borderColor = ReuseSearchTileBorder().CGColor;
    [au addTarget:self action:@selector(onAuto) forControlEvents:UIControlEventTouchUpInside];
    [cv addSubview:au];
    UILabel *t2 = [[UILabel alloc] initWithFrame:CGRectMake(16, 86, pw - 32, 20)];
    t2.text = @"打开/关闭动画";
    t2.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    t2.textColor = [UIColor labelColor];
    [cv addSubview:t2];
    UISegmentedControl *sg = [[UISegmentedControl alloc] initWithItems:@[@"浮现", @"弹簧"]];
    sg.frame = CGRectMake(16, 114, pw - 32, 36);
    sg.selectedSegmentIndex = ReuseSearchPanelAnimStyle();
    [sg addTarget:self action:@selector(onSeg:) forControlEvents:UIControlEventValueChanged];
    [cv addSubview:sg];
    self.seg = sg;
    [c addSubview:pv];
    self.pop = pv;
    [self updateValue];
    pv.alpha = 0;
    pv.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        pv.alpha = 1;
        pv.transform = CGAffineTransformIdentity;
    } completion:nil];
    ReuseDiagLog([NSString stringWithFormat:@"search panel settings open radius=%.0f anim=%ld", ReuseSearchSheetRadius(), (long)ReuseSearchPanelAnimStyle()]);
}
- (void)hide:(BOOL)animated {
    UIView *pv = self.pop, *ca = self.catcher;
    self.pop = nil; self.catcher = nil; self.slider = nil; self.valueLabel = nil; self.seg = nil;
    [ca removeFromSuperview];
    if (!pv) return;
    if (!animated) { [pv removeFromSuperview]; return; }
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        pv.alpha = 0;
        pv.transform = CGAffineTransformMakeScale(0.95, 0.95);
    } completion:^(__unused BOOL f) { [pv removeFromSuperview]; }];
}
- (void)onCatcher { [self hide:YES]; }
- (void)onSlider:(UISlider *)sl {
    CGFloat v = (CGFloat)lroundf(sl.value);
    if (fabs(v - ReuseSearchPanelSavedRadius()) < 0.5) return;
    [[NSUserDefaults standardUserDefaults] setFloat:(float)v forKey:@"WeChatReuseSearchPanelRadius"];
    [self updateValue];
    ReuseSearchPanelRadiusChanged();
}
- (void)onSliderEnd:(UISlider *)sl {
    ReuseDiagLog([NSString stringWithFormat:@"search panel radius set %.0f", (double)sl.value]);
}
- (void)onAuto {
    [[NSUserDefaults standardUserDefaults] setFloat:0 forKey:@"WeChatReuseSearchPanelRadius"];
    self.slider.value = (float)ReuseSearchSliderAutoValue();
    [self updateValue];
    ReuseSearchPanelRadiusChanged();
    ReuseDiagLog(@"search panel radius auto");
}
- (void)onSeg:(UISegmentedControl *)sc {
    [[NSUserDefaults standardUserDefaults] setInteger:sc.selectedSegmentIndex == 1 ? 1 : 0 forKey:@"WeChatReuseSearchPanelAnim"];
    ReuseDiagLog([NSString stringWithFormat:@"search panel anim set %ld", (long)sc.selectedSegmentIndex]);
}
@end
static void ReuseSearchPanelSettingsToggle(void) {
    ReuseSearchPanelSettings *ps = [ReuseSearchPanelSettings shared];
    if (ps.pop) [ps hide:YES];
    else [ps show];
}
static void ReuseSearchPanelSettingsHide(BOOL animated) {
    ReuseSearchPanelSettings *ps = [ReuseSearchPanelSettings shared];
    if (ps.pop || ps.catcher) [ps hide:animated];
}
// ================= r17：面板右滑返回（开关「面板右滑返回」，默认关）=================
// 跟手：卡片随手指右移，过 1/3 宽或速度够快就返回，否则弹回。主面板（第一层）右滑 = 和 ✕ 一样关面板。
// 手指按在横向滚动条（没到最左）、输入框、滑杆上不触发。
@interface ReuseSearchSwipeBack : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *touchView;
@property (nonatomic, weak) UIViewController *target;
@property (nonatomic, assign) NSInteger level;   // 1 主面板 2 卡片子页 3 present 子页 4 搜索页里 push 的子页
@property (nonatomic, strong) NSArray *moving;
@property (nonatomic, strong) UIImpactFeedbackGenerator *haptic;   // r22：开始时 prepare，真返回时轻震一下（取消不震）
+ (instancetype)shared;
- (void)onPan:(UIPanGestureRecognizer *)g;
@end
@implementation ReuseSearchSwipeBack
+ (instancetype)shared { static ReuseSearchSwipeBack *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [ReuseSearchSwipeBack new]; }); return s; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)t {
    if (!ReuseSearchPanelSwipeBackEnabled() || !ReuseSearchPanelEnabled()) return NO;
    self.touchView = t.view;
    return YES;
}
- (UIViewController *)levelFor:(UIView *)gv level:(NSInteger *)lv {
    *lv = 0;
    UIResponder *r = gv.nextResponder;
    if ([r isKindOfClass:[ReuseSearchCardHost class]]) { *lv = 2; return (UIViewController *)r; }
    UIViewController *sub = gReuseSearchSubVC;
    if (sub && gv == sub.view) { *lv = 3; return sub; }
    UIViewController *vc = gReuseSearchSheetVC;
    if (vc && gv == vc.view) {
        UIViewController *ps = ReuseSearchPushedSub(vc);
        if (ps) { *lv = 4; return ps; }
        *lv = 1; return vc;
    }
    return nil;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]] || !ReuseSearchPanelSwipeBackEnabled() || gReuseSearchSheetAnimating) return NO;
    UIPanGestureRecognizer *p = (UIPanGestureRecognizer *)g;
    CGPoint vel = [p velocityInView:p.view];
    if (vel.x <= 0 || vel.x < fabs(vel.y) * 1.2) return NO;
    for (UIView *x = self.touchView; x && x != p.view.superview; x = x.superview) {
        if ([x isKindOfClass:[UITextField class]] || [x isKindOfClass:[UISlider class]] || [x isKindOfClass:[UISwitch class]]) return NO;
        if ([x isKindOfClass:[UIScrollView class]]) {
            UIScrollView *sv = (UIScrollView *)x;
            BOOL horiz = sv.contentSize.width > sv.bounds.size.width + 1;
            if (horiz && sv.contentOffset.x > -sv.adjustedContentInset.left + 1) return NO;   // 横向条没到最左：让它自己滚
        }
    }
    NSInteger lv = 0;
    UIViewController *t = [self levelFor:p.view level:&lv];
    if (!t || lv == 0) return NO;
    if (lv == 2 && ((ReuseSearchCardHost *)t).plain) return NO;
    if (lv == 1 && ([ReuseSearchPanelSettings shared].pop || gReuseSearchNavSub || !CGAffineTransformIsIdentity(t.view.transform))) return NO;
    self.level = lv;
    self.target = t;
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
// 面板里的列表/滚动条要等右滑先判定失败（竖着拖时右滑马上失败，列表照常滚）
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o {
    if (!ReuseSearchPanelSwipeBackEnabled()) return NO;
    if (![o.view isKindOfClass:[UIScrollView class]] || o != ((UIScrollView *)o.view).panGestureRecognizer) return NO;
    return [o.view isDescendantOfView:g.view];
}
- (void)apply:(CGFloat)tx width:(CGFloat)W {
    if (self.level == 1) {
        UIViewController *vc = self.target;
        ReuseSearchSheetSetFx(vc, 1, tx, 0);
        gReuseSearchSheetDim.alpha = 1 - 0.5 * MIN(1, tx / MAX(1, W));
        return;
    }
    CGAffineTransform t = CGAffineTransformMakeTranslation(tx, 0);
    for (UIView *x in self.moving) x.transform = t;
    if (self.level == 2 && [self.target isKindOfClass:[ReuseSearchCardHost class]]) [(ReuseSearchCardHost *)self.target prevLiveSetP:tx / MAX(1, W) width:W];   // r26：视差
}
- (void)onPan:(UIPanGestureRecognizer *)g {
    UIView *ref = g.view.window ?: g.view;
    CGFloat tx = MAX(0, [g translationInView:ref].x), vx = [g velocityInView:ref].x;
    CGFloat W = ref.bounds.size.width > 0 ? ref.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
    NSInteger lv = self.level;
    UIGestureRecognizerState st = g.state;
    if (st == UIGestureRecognizerStateBegan) {
        NSMutableArray *mv = [NSMutableArray array];
        UIImpactFeedbackGenerator *hg = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];   // r22
        [hg prepare];
        self.haptic = hg;
        if (lv == 2) {
            ReuseSearchCardHost *h = (ReuseSearchCardHost *)self.target;
            h.swiping = YES;
            [mv addObjectsFromArray:[h movingViews]];   // r22：含卡片自带的不透明底（r20：头像和输入框都在胶囊里）
            // r26：真的上一页一开始就在下面（卡片页的视图 / 主面板各层），视差 −30% → 0；放不进来才走 r25 的 showPrev
            if (![h prevLiveBegin]) [h showPrev];
        } else if (lv == 3) {
            UIViewController *sub = self.target;
            UIView *c = sub.view.superview;
            if (sub.view) [mv addObject:sub.view];
            if (gReuseSearchSubBg.superview == c && c) [mv addObject:gReuseSearchSubBg];
            for (UIView *b in @[gReuseSearchBack ?: [NSNull null], gReuseSearchClose ?: [NSNull null], gReuseSearchRightProxy ?: [NSNull null]])
                if ((id)b != [NSNull null] && b.superview == c && c) [mv addObject:b];
        } else if (lv == 4) {
            UIViewController *ps = self.target;
            if (ps.view) [mv addObject:ps.view];
        }
        self.moving = mv;
        ReuseDiagLog([NSString stringWithFormat:@"search swipe back begin level=%ld views=%lu", (long)lv, (unsigned long)mv.count]);
        [self apply:tx width:W];
        return;
    }
    if (st == UIGestureRecognizerStateChanged) { [self apply:tx width:W]; return; }
    if (st != UIGestureRecognizerStateEnded && st != UIGestureRecognizerStateCancelled && st != UIGestureRecognizerStateFailed) return;
    BOOL commit = st == UIGestureRecognizerStateEnded && (tx > W / 3.0 || vx > 800) && vx > -200;
    ReuseDiagLog([NSString stringWithFormat:@"search swipe back %@ level=%ld p=%.2f v=%.0f", commit ? @"commit" : @"cancel", (long)lv, tx / W, vx]);
    if (commit) {
        UIImpactFeedbackGenerator *hg = self.haptic ?: [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [hg impactOccurred];
        ReuseDiagLog([NSString stringWithFormat:@"search pop haptic via=swipe level=%ld", (long)lv]);
    }
    self.haptic = nil;
    if (lv == 1) {
        UIViewController *vc = self.target;
        if (commit && vc) { ReuseSearchSheetCloseAll(); return; }   // 和 ✕ 一样（收起动画从当前位置接着走）
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            ReuseSearchSheetSetFx(vc, 1, 0, 0);
            gReuseSearchSheetDim.alpha = 1;
        } completion:nil];
        return;
    }
    NSArray *mv = self.moving;
    self.moving = nil;
    UIViewController *t = self.target;
    ReuseSearchCardHost *host = lv == 2 ? (ReuseSearchCardHost *)t : nil;
    void (^reset)(void) = ^{
        for (UIView *x in mv) x.transform = CGAffineTransformIdentity;
        host.swiping = NO;
    };
    if (host && [host prevLiveActive]) {
        // r26：真上一页：弹簧收尾（阻尼 0.9、0.35 秒），提交 = 卡片滑出、上一页视差回 0，再无动画 pop（不盖截图、不淡入）；取消 = 弹回
        CGFloat rem = commit ? MAX(1, W - tx) : MAX(1, tx);
        CGFloat iv = MIN(30, (commit ? MAX(0, vx) : MAX(0, -vx)) / rem);   // 只接同方向的手指速度
        ReuseDiagLog([NSString stringWithFormat:@"search pop live %@ snap=0 anim=spring p=%.2f", commit ? @"commit" : @"cancel", tx / MAX(1, W)]);
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:iv options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            for (UIView *x in mv) x.transform = commit ? CGAffineTransformMakeTranslation(W, 0) : CGAffineTransformIdentity;
            [host prevLiveSetP:commit ? 1 : 0 width:W];
        } completion:^(__unused BOOL f) {
            if (!commit) { [host prevLiveCancel]; reset(); return; }
            @try { [host prevLiveCommitPop]; } @catch (__unused NSException *e) {}
            reset();
            [host hidePrev];
        }];
        return;
    }
    if (!commit) {
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            for (UIView *x in mv) x.transform = CGAffineTransformIdentity;
        } completion:^(__unused BOOL f) { host.swiping = NO; [host hidePrev]; }];   // r22：取消：上一页拿掉，状态复原
        return;
    }
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{
        for (UIView *x in mv) x.transform = CGAffineTransformMakeTranslation(W, 0);
    } completion:^(__unused BOOL f) {
        @try {
            if (lv == 2) { ReuseSearchCardHostPopClean(host); reset(); [host hidePrev]; }   // r22：无交叉淡入
            else if (lv == 3) {
                UINavigationController *sn = ReuseSearchFindNav(t);
                if (sn && sn.viewControllers.count > 1) { reset(); [sn popViewControllerAnimated:NO]; }
                else [t dismissViewControllerAnimated:NO completion:reset];
            } else {
                UINavigationController *pn = t.navigationController;
                [pn popViewControllerAnimated:NO];
                reset();
            }
        } @catch (__unused NSException *e) { reset(); }
    }];
}
@end
// ================= r22：面板里的系统 pop 过渡：去掉 UIKit 暗层 / 阴影，跟手完成时轻震 =================
static char kReusePopWatchKey;
static UIImpactFeedbackGenerator *gReusePopHaptic = nil;
static NSUInteger ReuseSearchPopDimClean(UIView *root, NSUInteger *shadowOut) {
    NSUInteger dim = 0, sh = 0;
    if (root) {
        NSMutableArray *st = [NSMutableArray arrayWithObject:@[root, @0]];
        int gd = 0;
        while (st.count && gd++ < 200) {
            NSArray *e = st.lastObject; [st removeLastObject];
            UIView *x = e[0]; int d = [e[1] intValue];
            if (x != root) {
                NSString *cn = NSStringFromClass([x class]);
                if ([cn containsString:@"ParallaxDimming"] || [cn containsString:@"DimmingView"]) {
                    dim++;
                    if (!x.hidden) { x.hidden = YES; }
                    if (x.alpha > 0.001) { x.alpha = 0; }
                    for (UIView *y in x.subviews) { if (!y.hidden) { y.hidden = YES; sh++; } }   // 里面那张阴影图
                    continue;
                }
                if ([cn hasPrefix:@"_UI"] && [cn containsString:@"Shadow"]) {
                    sh++;
                    if (!x.hidden) { x.hidden = YES; }
                    if (x.alpha > 0.001) { x.alpha = 0; }
                    continue;
                }
            }
            if (d < 2) for (UIView *sv in x.subviews) [st addObject:@[sv, @(d + 1)]];
        }
    }
    if (shadowOut) *shadowOut = sh;
    return dim;
}
static BOOL ReuseSearchNavInPanel(UINavigationController *nav) {
    if (!nav || !ReuseSearchPanelEnabled()) return NO;
    UIViewController *sv = gReuseSearchSheetVC;
    if (!sv) return NO;
    for (UIViewController *x in nav.viewControllers) if ([x isKindOfClass:[ReuseSearchCardHost class]]) return YES;
    if (nav == sv || nav == sv.navigationController) return YES;
    if (sv.isViewLoaded && nav.isViewLoaded && [nav.view isDescendantOfView:sv.view]) return YES;
    UIViewController *sub = gReuseSearchSubVC;
    if (sub && (nav == sub || nav == sub.navigationController || (sub.isViewLoaded && nav.isViewLoaded && [nav.view isDescendantOfView:sub.view]))) return YES;
    return NO;
}
static void ReuseSearchPopTransitionWatch(UINavigationController *nav, NSString *via) {
    if (!ReuseSearchNavInPanel(nav)) return;
    id<UIViewControllerTransitionCoordinator> tc = nav.transitionCoordinator;
    if (!tc) return;
    id tco = (id)tc;
    if (objc_getAssociatedObject(tco, &kReusePopWatchKey)) return;   // 同一次过渡只装一次
    objc_setAssociatedObject(tco, &kReusePopWatchKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (tc.isInteractive) {
        gReusePopHaptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [gReusePopHaptic prepare];
    }
    NSString *v2 = [via copy] ?: @"?";
    __block NSUInteger dimN = 0, shN = 0;
    void (^clean)(UIView *) = ^(UIView *cv) {
        NSUInteger s2 = 0;
        NSUInteger d2 = ReuseSearchPopDimClean(cv, &s2);
        dimN += d2; shN += s2;
    };
    clean(tc.containerView);
    __weak UIView *wcv = tc.containerView;
    dispatch_async(dispatch_get_main_queue(), ^{ clean(wcv); });
    [tc animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> ctx) {
        clean(ctx.containerView);
    } completion:^(id<UIViewControllerTransitionCoordinatorContext> ctx) {
        BOOL cancelled = ctx.isCancelled;
        BOOL inter = ctx.initiallyInteractive;
        if (!cancelled && inter) {
            UIImpactFeedbackGenerator *hg = gReusePopHaptic ?: [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [hg impactOccurred];
            ReuseDiagLog([NSString stringWithFormat:@"search pop haptic via=interactive %@", v2]);
        }
        gReusePopHaptic = nil;
        ReuseDiagLog([NSString stringWithFormat:@"search pop transition clean dim=%lu shadow=%lu via=%@ interactive=%d cancelled=%d", (unsigned long)dimN, (unsigned long)shN, v2, inter ? 1 : 0, cancelled ? 1 : 0]);
    }];
}
static void ReuseSearchSwipeInstall(UIView *v) {
    if (!v || objc_getAssociatedObject(v, &kReuseSwipeInstalledKey)) return;
    UIPanGestureRecognizer *p = [[UIPanGestureRecognizer alloc] initWithTarget:[ReuseSearchSwipeBack shared] action:@selector(onPan:)];
    p.delegate = [ReuseSearchSwipeBack shared];
    p.maximumNumberOfTouches = 1;
    [v addGestureRecognizer:p];
    objc_setAssociatedObject(v, &kReuseSwipeInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@interface ReuseSearchSheetPan : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onPan:(UIPanGestureRecognizer *)g;
@end
@implementation ReuseSearchSheetPan
+ (instancetype)shared { static ReuseSearchSheetPan *h; static dispatch_once_t o; dispatch_once(&o, ^{ h = [ReuseSearchSheetPan new]; }); return h; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]]) return NO;
    UIPanGestureRecognizer *p = (UIPanGestureRecognizer *)g;
    UIView *c = p.view.superview;
    if (!c) return NO;
    CGPoint loc = [p locationInView:c], vel = [p velocityInView:c];
    CGRect P = ReuseSearchSheetPanelRect(c);
    return loc.y < P.origin.y + 64 && vel.y > fabs(vel.x);   // 只从顶部拖动条那一带往下拖
}
- (void)onPan:(UIPanGestureRecognizer *)g {
    UIViewController *vc = gReuseSearchSheetVC;
    UIView *v = vc.view;
    if (!v.superview) return;
    CGFloat ty = MAX(0, [g translationInView:v.superview].y);
    CGFloat vy = [g velocityInView:v.superview].y;
    CGFloat h = v.superview.bounds.size.height;
    if (g.state == UIGestureRecognizerStateChanged) {
        ReuseSearchSheetSetTY(vc, ty);
        gReuseSearchSheetDim.alpha = MAX(0, 1 - ty / (h * 0.6));
        return;
    }
    if (g.state != UIGestureRecognizerStateEnded && g.state != UIGestureRecognizerStateCancelled) return;
    if (g.state == UIGestureRecognizerStateEnded && (ty > 120 || vy > 900)) {
        ReuseDiagLog(@"search sheet: drag close");
        gReuseSearchUserClosed = YES;
        gReuseSearchDragClose = YES;   // r17：下拉关闭保持往下收；r22：往下 + 缩小 + 淡出
        UIButton *b = gReuseSearchSheetCancel;
        __weak UIViewController *wvc = vc;
        ReuseSearchSheetPreClose(^{   // r22：先播完动画再交给微信
            if (b) [b sendActionsForControlEvents:UIControlEventTouchUpInside];
            else [wvc.presentingViewController dismissViewControllerAnimated:YES completion:nil];
        });
        return;
    }
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:1.0 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        ReuseSearchSheetSetTY(vc, 0);
        gReuseSearchSheetDim.alpha = 1;
    } completion:nil];
}
@end
// 弹出完成后调用：把整页搜索改成悬浮卡片。under = 垫在面板下面的图（聊天页截图），可为空。
static void ReuseSearchSheetRestyle(UIViewController *vc, UIView *under, BOOL native) {
    @try { ReuseSearchResultTapInstall(); } @catch (__unused NSException *e) {}   // r24
    UIView *v = vc.view, *c = v.superview;
    if (!v || !c) { ReuseDiagLog(@"search sheet: no container, keep full page"); return; }
    UIView *topCover = nil;   // r18
    @try {
        ReuseDiagLog([NSString stringWithFormat:@"search sheet restyle %@ container=%@", NSStringFromClass([vc class]), NSStringFromClass([c class])]);
        gReuseSearchSheetVC = vc;
        gReuseSearchSheetNative = native;
        gReuseSearchUserClosed = NO;
        ReuseSearchReopenHide();
        gReuseSearchSheetOYSet = NO;
        ReuseSearchOwnTeardown(NO);   // r21：上一次的自己搜索框状态清掉（这次重新量）
        [gReuseSearchSheetDim removeFromSuperview];
        [gReuseSearchSheetBg removeFromSuperview];
        [gReuseSearchSheetGrab removeFromSuperview];
        // r18：截图还盖在窗口最上面（打开前一直盖着）：面板下面垫一张同样的图，上面那张等打开动画开始时淡出
        if (under && under == gReuseSearchCover && gReuseSearchCoverHold && under.window && [under isKindOfClass:[UIImageView class]] && ((UIImageView *)under).image) {
            topCover = under;
            under = [[UIImageView alloc] initWithImage:((UIImageView *)topCover).image];
        }
        if (under) { [under removeFromSuperview]; under.frame = c.bounds; under.userInteractionEnabled = NO; [c insertSubview:under belowSubview:v]; }
        UIView *dim = [[UIView alloc] initWithFrame:c.bounds];
        dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.22];
        dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        dim.userInteractionEnabled = YES;   // 挡住面板外的点击
        [c insertSubview:dim belowSubview:v];
        gReuseSearchSheetDim = dim;
        // 玻璃卡片放在搜索页后面（不在搜索页里面，不会被微信重设/清掉）
        UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:ReuseSearchPanelGlassEffect()];
        ReuseSearchPanelGlassApply(bg);   // r26：和子页卡片同一套
        bg.tag = 9432;
        bg.userInteractionEnabled = NO;
        bg.clipsToBounds = YES;
        bg.layer.cornerCurve = kCACornerCurveContinuous;
        [c insertSubview:bg belowSubview:v];
        gReuseSearchSheetBg = bg;
        UIView *grab = [[UIView alloc] initWithFrame:CGRectZero];
        grab.tag = 9433;
        grab.backgroundColor = [UIColor tertiaryLabelColor];
        grab.layer.cornerRadius = 2.5;
        grab.userInteractionEnabled = NO;
        [c addSubview:grab];
        gReuseSearchSheetGrab = grab;
        BOOL hasPan = NO;
        for (UIGestureRecognizer *gr in v.gestureRecognizers) if (gr.delegate == (id)[ReuseSearchSheetPan shared]) hasPan = YES;
        if (!hasPan) {
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:[ReuseSearchSheetPan shared] action:@selector(onPan:)];
            pan.delegate = [ReuseSearchSheetPan shared];
            pan.cancelsTouchesInView = YES;
            [v addGestureRecognizer:pan];
        }
        ReuseSearchSheetStyle(vc);   // 取消 -> 玻璃 ✕
        gReuseSearchRootCount = ReuseSearchFindNav(vc).viewControllers.count;
        gReuseSearchLastSub = nil;
        ReuseSearchSheetBarLayout(vc);
        ReuseSearchSheetClear(vc);
        ReuseSearchSheetApplyFrame(vc);
        @try { [v layoutIfNeeded]; ReuseSearchOwnFieldSetup(vc); } @catch (NSException *eo) { ReuseDiagLog([NSString stringWithFormat:@"search own field setup fail %@", eo.name]); ReuseSearchOwnTeardown(YES); }   // r21
        ReuseSearchSheetField(vc);
        ReuseSearchSwipeInstall(v);   // r17：面板右滑返回（开关默认关，关着时手势不接触摸）
        @try { ReuseSearchHideCancel(vc); ReuseSearchSheetFitRow(vc); ReuseSearchSheetBarLayout(vc); } @catch (__unused NSException *e2) {}
        // r18：动画开始前同步做一遍搜索栏进胶囊/清底（先让微信布局完），键盘先收着
        @try {
            [v layoutIfNeeded];
            UITextField *ftf = ReuseFindTextField(v, 14);
            if (ftf.isFirstResponder) { [ftf resignFirstResponder]; ReuseDiagLog(@"search open focus held (resigned)"); }
            ReuseSearchSheetOpenPrep(vc);
        } @catch (__unused NSException *e3) {}
        // r17：进场按「打开/关闭动画」：浮现 = 从 0.92、下移 40、透明弹出；弹簧 = 从 0.7 带回弹放大。暗层一起淡入。
        NSInteger style = ReuseSearchPanelAnimStyle();
        gReuseSearchSheetAnimating = YES;
        dim.alpha = 0;
        __weak UIViewController *wvc = vc;
        BOOL focusHeld = gReuseSearchFocusHold;
        void (^openDone)(BOOL) = ^(__unused BOOL f) {
            gReuseSearchSheetAnimating = NO;
            UIViewController *sv = wvc;
            if (sv) { ReuseSearchSheetSetFx(sv, 1, 0, 0); ReuseSearchSheetSetAlpha(sv, 1); }
            // r18：动画完了才聚焦（键盘这时才升起）
            if (focusHeld) {
                int blocked = gReuseSearchFocusBlocked;
                gReuseSearchFocusHold = NO;
                if (sv && sv.view.window && !sv.isBeingDismissed && gReuseSearchSheetVC == sv) ReuseSearchFixCursor(sv);
                ReuseDiagLog([NSString stringWithFormat:@"search open focus after anim blocked=%d", blocked]);
            }
        };
        // r18：上面那张截图和暗层淡入一起淡出（约 0.2 秒）后去掉；之后 gReuseSearchCover 指向面板下面垫的那张
        if (topCover) {
            gReuseSearchCoverHold = NO;
            CFTimeInterval held = CACurrentMediaTime() - gReuseSearchCoverAt;
            ReuseDiagLog([NSString stringWithFormat:@"search open cover held=%.2f", held]);
            UIView *u2 = under;
            gReuseSearchCover = u2;
            [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ topCover.alpha = 0; } completion:^(__unused BOOL f) { [topCover removeFromSuperview]; }];
        }
        if (style == 1) {
            ReuseSearchSheetSetFx(vc, 0.7, 0, 0);
            ReuseSearchSheetSetAlpha(vc, 0);
            [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
                ReuseSearchSheetSetAlpha(vc, 1);
            } completion:nil];
            [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{ dim.alpha = 1; } completion:nil];
            [UIView animateWithDuration:0.55 delay:0 usingSpringWithDamping:0.62 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                ReuseSearchSheetSetFx(vc, 1, 0, 0);
            } completion:openDone];
        } else {
            ReuseSearchSheetSetFx(vc, 0.92, 0, 40);
            ReuseSearchSheetSetAlpha(vc, 0);
            [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                ReuseSearchSheetSetFx(vc, 1, 0, 0);
                ReuseSearchSheetSetAlpha(vc, 1);
                dim.alpha = 1;
            } completion:openDone];
        }
        // r18：兜底（1 秒）：动画完成回调没来也放开焦点、去掉上面的截图
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (topCover.superview) { [topCover removeFromSuperview]; ReuseDiagLog(@"search open cover fallback removed"); }
            UIViewController *sv = wvc;
            if (focusHeld && gReuseSearchFocusHold && gReuseSearchFocusVC == sv) {
                gReuseSearchFocusHold = NO;
                if (sv.view.window && gReuseSearchSheetVC == sv) ReuseSearchFixCursor(sv);
                ReuseDiagLog(@"search open focus fallback");
            }
        });
        ReuseDiagLog([NSString stringWithFormat:@"search sheet open anim=%ld radius=%.0f", (long)style, ReuseSearchSheetRadius()]);
        ReuseDiagLog([NSString stringWithFormat:@"search sheet frame=%@ oy=%.1f", NSStringFromCGRect(v.frame), gReuseSearchSheetOY]);
        ReuseSearchSheetKeep(1000000);   // r13：面板开着就一直保持（关掉自动停）
        [[ReuseSearchSheetTicker shared] start];
        // 诊断：列出还可能挡住玻璃的大块视图
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *rv = gReuseSearchSheetVC.view;
            if (!rv) return;
            NSMutableString *ms = [NSMutableString stringWithString:@"search sheet layers:"];
            NSMutableArray *st = [NSMutableArray arrayWithObject:rv]; int n = 0, gd = 0;
            while (st.count && n < 14 && gd++ < 1500) {
                UIView *x = st.lastObject; [st removeLastObject];
                [st addObjectsFromArray:x.subviews];
                if (x.hidden || x.bounds.size.width < rv.bounds.size.width * 0.6 || x.bounds.size.height < 100) continue;
                CGFloat a = x.backgroundColor ? CGColorGetAlpha(x.backgroundColor.CGColor) : 0;
                [ms appendFormat:@" %@(%.0fx%.0f a=%.2f%@)", NSStringFromClass([x class]), x.bounds.size.width, x.bounds.size.height, a, x.layer.contents ? @" img" : @""]; n++;
            }
            ReuseDiagLog(ms);
        });
    } @catch (NSException *e) {
        ReuseDiagLog([NSString stringWithFormat:@"search sheet restyle fail %@", e.reason]);
        ReuseSearchOwnTeardown(YES);   // r21
        gReuseSearchSheetAnimating = NO;   // r17
        gReuseSearchFocusHold = NO;        // r18：焦点、截图都放开
        if (gReuseSearchCoverHold) ReuseSearchCoverForget();
        if (topCover) { if (under && under != topCover) [under removeFromSuperview]; [topCover removeFromSuperview]; if (gReuseSearchCover != topCover) ReuseSearchCoverForget(); }
        ReuseSearchSheetSetAlpha(vc, 1);
        ReuseSearchSheetSetTY(vc, 0);
        v.layer.mask = nil;
        v.frame = c.bounds;
        [gReuseSearchSheetDim removeFromSuperview]; gReuseSearchSheetDim = nil;
        [gReuseSearchSheetBg removeFromSuperview]; gReuseSearchSheetBg = nil;
        [gReuseSearchSheetGrab removeFromSuperview]; gReuseSearchSheetGrab = nil;
        gReuseSearchSheetVC = nil;
    }
}
static void ReuseSearchSheetForget(void) {
    // r16：面板不是我们关的（「定位到聊天位置」时微信自己退回聊天页）：聊天页上给一个「回到查找」
    if (gReuseSearchSheetVC && !gReuseSearchUserClosed && gReuseSearchLastCategory.length && ReuseSearchPanelEnabled()) {
        UIWindow *w = gReuseSearchSheetVC.view.window ?: gReuseSearchChatVC.view.window;
        if (!w) for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) if ([sc isKindOfClass:[UIWindowScene class]]) { for (UIWindow *x in ((UIWindowScene *)sc).windows) if (x.isKeyWindow) w = x; }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchReopenShow(w, nil); });
    }
    [gReuseSearchSheetDim removeFromSuperview];
    gReuseSearchSheetDim = nil;
    [gReuseSearchSheetBg removeFromSuperview]; gReuseSearchSheetBg = nil;
    [gReuseSearchSheetGrab removeFromSuperview]; gReuseSearchSheetGrab = nil;
    [[ReuseSearchSheetTicker shared] stop];
    ReuseSearchPanelSettingsHide(NO);   // r17
    gReuseSearchSheetAnimating = NO; gReuseSearchDragClose = NO;
    gReuseSearchFocusHold = NO;   // r18
    [gReuseSearchBack removeFromSuperview]; [gReuseSearchClose removeFromSuperview]; [gReuseSearchRightProxy removeFromSuperview];
    gReuseSearchBack.transform = CGAffineTransformIdentity; gReuseSearchClose.transform = CGAffineTransformIdentity; gReuseSearchRightProxy.transform = CGAffineTransformIdentity;
    gReuseSearchBack.alpha = 1; gReuseSearchClose.alpha = 1; gReuseSearchRightProxy.alpha = 1; gReuseSearchRightProxy.hidden = YES;
    [gReuseSearchSubBg removeFromSuperview]; gReuseSearchSubBg = nil;
    gReuseSearchSubVC = nil; gReuseSearchLastSub = nil; gReuseSearchRootCount = 0;
    ReuseSearchOwnTeardown(NO);   // r21
    gReuseSearchSheetVC = nil;
    gReuseSearchSheetNative = NO;
}
// r22：关完直接落在聊天页：在弹出搜索页的那个导航（presenting 的导航，没有就群详情所在的导航）里从上往下找 BaseMsgContentViewController，
// popToViewController:animated:NO 过去（聊天信息页照常被 pop 掉）。找不到才走原来的（记下的聊天页 / pop 一层）。
// 这一步在 dismiss 的完成回调里做（之前紧跟在无动画 dismiss 后面同步 pop，搜索页还没关完，pop 没生效 → 停在「聊天信息」页）。
static void ReuseSearchCloseToChatNav(UINavigationController *pn, NSString *why) {
    UIViewController *info = gReuseSearchInfoVC;
    UIViewController *chat = gReuseSearchChatVC;
    UINavigationController *nav = pn ?: info.navigationController;
    gReuseSearchShown = NO;
    gReuseSearchInfoVC = nil;
    gReuseSearchSheet = NO;
    gReuseSearchPreClosed = NO;
    ReuseSearchSheetForget();
    if (!nav) { ReuseSearchCoverForget(); return; }   // r18：截图不能留在窗口上
    ReuseDiagLog(why);
    NSArray *vcs = nav.viewControllers;
    NSUInteger before = vcs.count;
    UIViewController *target = nil;
    for (NSInteger i = (NSInteger)vcs.count - 1; i >= 0 && !target; i--) if (ReuseSearchIsChatVC(vcs[(NSUInteger)i])) target = vcs[(NSUInteger)i];
    if (!target && chat && [vcs containsObject:chat]) target = chat;
    @try {
        if (target) { if (nav.topViewController != target) [nav popToViewController:target animated:NO]; }
        else if (info && [vcs containsObject:info]) [nav popViewControllerAnimated:NO];
    } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"search close pop fail %@", e.reason]); }
    NSUInteger popped = before >= nav.viewControllers.count ? before - nav.viewControllers.count : 0;
    ReuseDiagLog([NSString stringWithFormat:@"search close target=%@ popped=%lu anim=%@ top=%@", target ? NSStringFromClass([target class]) : @"none(fallback)", (unsigned long)popped,
        gReuseSearchCloseAnim ?: @"none", NSStringFromClass([nav.topViewController class])]);
    gReuseSearchCloseAnim = nil;
    if (target && nav.topViewController != target) {
        // 还在过渡里没 pop 掉：下一轮再试一次（截图还盖着）
        __weak UINavigationController *wn = nav; __weak UIViewController *wt = target;
        dispatch_async(dispatch_get_main_queue(), ^{
            UINavigationController *n2 = wn; UIViewController *t2 = wt;
            if (n2 && t2 && n2.topViewController != t2 && [n2.viewControllers containsObject:t2]) {
                [n2 popToViewController:t2 animated:NO];
                ReuseDiagLog([NSString stringWithFormat:@"search close target retry top=%@", NSStringFromClass([n2.topViewController class])]);
            }
        });
    }
    [nav setNavigationBarHidden:gReuseSearchNavWasHidden animated:NO];
    dispatch_async(dispatch_get_main_queue(), ^{ dispatch_async(dispatch_get_main_queue(), ^{ ReuseSearchCoverForget(); gReuseSearchCoverImg = nil; ReuseDiagLog(@"search close cover removed"); }); });   // r22：等重试那一轮之后再拿掉
}
static void ReuseSearchCloseToChat(NSString *why) { ReuseSearchCloseToChatNav(nil, why); }
static void ReuseSearchWatch(int left) {
    UIViewController *info = gReuseSearchInfoVC;
    UINavigationController *nav = info.navigationController;
    if (!info || !nav || ![nav.viewControllers containsObject:info]) { gReuseSearchShown = NO; return; }
    BOOL covered = info.presentedViewController != nil || nav.presentedViewController != nil || nav.topViewController != info;
    if (gReuseSearchShown && !covered && !nav.transitionCoordinator) {
        ReuseSearchCloseToChat(@"search closed, back to chat");
        return;
    }
    if (left <= 0) { ReuseSearchCoverForget(); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchWatch(left - 1); });
}
// 在页面里的列表中找到某行（任一 label 文字包含给定文字之一），模拟点击。
static BOOL ReuseTapInfoRowWithText(UIViewController *page, NSArray *texts) {
    UITableView *tv = nil;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:page.view];
    while (stack.count && !tv) {
        UIView *v = stack.firstObject; [stack removeObjectAtIndex:0];
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
        [stack addObjectsFromArray:v.subviews];
    }
    if (!tv) { ReuseDiagLog(@"search: info has no tableView"); return NO; }
    [tv reloadData];
    [tv layoutIfNeeded];
    NSInteger secs = tv.numberOfSections, total = 0;
    for (NSInteger sct = 0; sct < secs; sct++) {
        NSInteger rows = [tv numberOfRowsInSection:sct];
        for (NSInteger r = 0; r < rows; r++, total++) {
            NSIndexPath *ip = [NSIndexPath indexPathForRow:r inSection:sct];
            UITableViewCell *c = [tv cellForRowAtIndexPath:ip];
            if (!c) {
                [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                [tv layoutIfNeeded];
                c = [tv cellForRowAtIndexPath:ip];
            }
            if (!c) continue;
            NSMutableArray *ls = [NSMutableArray arrayWithObject:c];
            BOOL hit = NO;
            while (ls.count && !hit) {
                UIView *v = ls.lastObject; [ls removeLastObject];
                [ls addObjectsFromArray:v.subviews];
                if (![v isKindOfClass:[UILabel class]]) continue;
                NSString *t = [(UILabel *)v text];
                for (NSString *want in texts) if (t.length && [t containsString:want]) { hit = YES; break; }
            }
            if (!hit) continue;
            ReuseDiagLog([NSString stringWithFormat:@"search: tap info row s=%ld r=%ld", (long)sct, (long)r]);
            if ([tv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
                [tv.delegate tableView:tv didSelectRowAtIndexPath:ip];
                return YES;
            }
            ReuseDiagLog(@"search: delegate lacks didSelectRow");
            return NO;
        }
    }
    ReuseDiagLog([NSString stringWithFormat:@"search: row not found secs=%ld rows=%ld", (long)secs, (long)total]);
    return NO;
}

@interface ReuseFeatureHelper : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onPan:(UIPanGestureRecognizer *)g;
- (void)onReturnTap:(UIButton *)b;
- (void)onChatSearchTap:(UIBarButtonItem *)item;
- (void)onReferTap:(UITapGestureRecognizer *)g;
@end

// 滑动时要一起移动的视图：手指所在的那一行，加上同一条消息被切出来的其它行（长消息）。
static UIView *ReuseFindMsgCellViewIn(UIView *v, int depth) {
    static Class cls = nil;
    if (!cls) cls = NSClassFromString(@"CommonMessageCellView");
    if (!v || !cls || depth < 0) return nil;
    if ([v isKindOfClass:cls]) return v;
    for (UIView *sv in v.subviews) { UIView *f = ReuseFindMsgCellViewIn(sv, depth - 1); if (f) return f; }
    return nil;
}
static NSArray *ReuseSwipeMoveTargets(UIView *cellView) {
    UITableViewCell *tc = nil; UITableView *tv = nil;
    for (UIView *v = cellView; v; v = v.superview) {
        if (!tc && [v isKindOfClass:[UITableViewCell class]]) tc = (UITableViewCell *)v;
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    }
    if (!tc || !tv) return @[cellView];
    NSMutableArray *res = [NSMutableArray arrayWithObject:tc];
    CMessageWrap *w = ReuseWrapForCellView(cellView);
    unsigned int loc = ReuseWrapLocalID(w);
    for (UITableViewCell *c in tv.visibleCells) {
        if (c == tc) continue;
        UIView *cv = ReuseFindMsgCellViewIn(c.contentView, 5);
        if (!cv) continue;
        CMessageWrap *w2 = ReuseWrapForCellView(cv);
        if (!w2) continue;
        if (w2 == w || (loc && ReuseWrapLocalID(w2) == loc)) [res addObject:c];
    }
    // 同一行里如果有多个消息视图（切片在同一 cell 里），整行已经一起动了
    ReuseDiagLog([NSString stringWithFormat:@"swipe targets=%lu", (unsigned long)res.count]);
    return res;
}

// ---------- 复读（0.0-6 重做）----------
// 复读 = 把这条消息一模一样地再发到当前对话。0.0-6 第一版发送失败时会退回
// 「填入输入框」，看起来就成了复用——这个退路去掉了，失败只提示。
static id ReuseMsgMgr(void) {
    @try { id center = [[%c(MMContext) currentContext] serviceCenter]; return [center getService:NSClassFromString(@"CMessageMgr")]; }
    @catch (__unused NSException *e) { return nil; }
}
static NSString *ReuseSelfUserName(void) {
    id me = ReuseSelfContact();
    @try { if ([me respondsToSelector:@selector(m_nsUsrName)]) return [me m_nsUsrName]; } @catch (__unused NSException *e) {}
    return nil;
}
static BOOL ReuseSendTextVia(UIViewController *chatVC, NSString *chat, NSString *text) {
    SEL as = @selector(AsyncSendMessage:replyingMsg:referPartialInfo:isPasted:);
    if (chatVC && [chatVC respondsToSelector:as]) {
        @try { [(BaseMsgContentViewController *)chatVC AsyncSendMessage:text replyingMsg:nil referPartialInfo:nil isPasted:NO];
               ReuseDiagLog(@"repeat text via AsyncSendMessage"); return YES; }
        @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"repeat AsyncSendMessage EXC %@", e.reason]); }
    } else ReuseDiagLog(@"repeat: chatVC lacks AsyncSendMessage");
    // 退路：自己造一条文本消息交给 CMessageMgr 发
    id mgr = ReuseMsgMgr();
    NSString *me = ReuseSelfUserName();
    Class wc = NSClassFromString(@"CMessageWrap");
    SEL initT = NSSelectorFromString(@"initWithMsgType:");
    if (mgr && me.length && chat.length && wc && [wc instancesRespondToSelector:initT] && [mgr respondsToSelector:@selector(AddMsg:MsgWrap:)]) {
        @try {
            id nw = ((id (*)(id, SEL, int))objc_msgSend)([wc alloc], initT, 1);
            [nw setValue:me forKey:@"m_nsFromUsr"];
            [nw setValue:chat forKey:@"m_nsToUsr"];
            [nw setValue:text forKey:@"m_nsContent"];
            [nw setValue:@((unsigned int)[[NSDate date] timeIntervalSince1970]) forKey:@"m_uiCreateTime"];
            [nw setValue:@1 forKey:@"m_uiStatus"];
            [(CMessageMgr *)mgr AddMsg:chat MsgWrap:nw];
            ReuseDiagLog(@"repeat text via CMessageMgr AddMsg");
            return YES;
        } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"repeat AddMsg EXC %@", e.reason]); }
    }
    return NO;
}
// 诊断（r5 定点版）：只扫微信自己的类。CMessageMgr 里和转发/重发/上传有关的方法，
// 加上类名像「转发逻辑」的类，带参数类型编码，给下一版接转发用。每次启动只扫一次。
static void ReuseScanForwardAPIs(void) {
    static BOOL done = NO;
    if (done) return; done = YES;
    NSMutableArray *out = [NSMutableArray array];
    NSArray *mgrKeys = @[@"orward", @"esend", @"pload", @"AppMsg", @"SendMsg"];
    NSArray *clsKeys = @[@"ForwardMessageLogic", @"ForwardLogic", @"MsgForward", @"ForwardMgr", @"ForwardService", @"ForwardHelper", @"ForwardUtil"];
    void (^dump)(Class, NSArray *) = ^(Class cls, NSArray *keys) {
        NSMutableArray *ms = [NSMutableArray array];
        for (int meta = 0; meta < 2; meta++) {
            Class c = meta ? object_getClass((id)cls) : cls;
            unsigned int mc = 0; Method *ml = class_copyMethodList(c, &mc);
            for (unsigned int j = 0; j < mc && ms.count < 16; j++) {
                NSString *mn = NSStringFromSelector(method_getName(ml[j]));
                BOOL hit = NO;
                for (NSString *k in keys) if ([mn rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) { hit = YES; break; }
                if (!hit) continue;
                const char *enc = method_getTypeEncoding(ml[j]);
                [ms addObject:[NSString stringWithFormat:@"%@%@[%s]", meta ? @"+" : @"-", mn, enc ?: ""]];
            }
            free(ml);
        }
        if (ms.count) [out addObject:[NSString stringWithFormat:@"%s{%@}", class_getName(cls), [ms componentsJoinedByString:@" "]]];
    };
    Class mgr = NSClassFromString(@"CMessageMgr");
    if (mgr) dump(mgr, mgrKeys);
    unsigned int n = 0;
    Class *all = objc_copyClassList(&n);
    for (unsigned int i = 0; i < n && out.count < 24; i++) {
        const char *img = class_getImageName(all[i]);
        if (!img || !strstr(img, ".app/")) continue;   // 只要微信自己的二进制里的类
        NSString *cn = [NSString stringWithUTF8String:class_getName(all[i]) ?: ""];
        BOOL hit = NO;
        for (NSString *k in clsKeys) if ([cn containsString:k]) { hit = YES; break; }
        if (!hit || [cn hasPrefix:@"WC"] || [cn hasPrefix:@"WA"] || [cn hasPrefix:@"WWK"]) continue;
        dump(all[i], @[@"orward", @"send", @"Contact", @"init"]);
    }
    free(all);
    NSString *line = [NSString stringWithFormat:@"fwd scan2: %@", [out componentsJoinedByString:@" | "]];
    if (line.length > 3500) line = [line substringToIndex:3500];
    ReuseDiagLog(line);
}
// 去掉群消息正文前面的「wxid_xxx:\n」
static NSString *ReuseStripSenderPrefix(NSString *c) {
    if (![c isKindOfClass:[NSString class]]) return c;
    NSRange r = [c rangeOfString:@":\n"];
    if (r.location != NSNotFound && r.location > 0 && r.location < 64) {
        NSString *head = [c substringToIndex:r.location];
        if ([head rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location == NSNotFound &&
            [head rangeOfString:@"<"].location == NSNotFound)
            return [c substringFromIndex:r.location + 2];
    }
    return c;
}
// 方案 A：完整复制原消息（类型、原始 XML、附件路径等字段都不变），换成当前对话后交给 CMessageMgr 发
static BOOL ReuseCloneAndSend(CMessageWrap *wrap, NSString *chat) {
    id mgr = ReuseMsgMgr();
    NSString *me = ReuseSelfUserName();
    if (!mgr || !me.length || !chat.length || ![mgr respondsToSelector:@selector(AddMsg:MsgWrap:)]) {
        ReuseDiagLog(@"repeat clone: mgr/me/chat missing"); return NO;
    }
    id nw = nil;
    @try {
        if ([wrap respondsToSelector:@selector(copyWithZone:)]) nw = [wrap copy];
    } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"repeat copy EXC %@", e.reason]); nw = nil; }
    if (!nw) {
        // 不支持 copy：同类型新建一条，把 m_ 开头的字段逐个抄过去
        unsigned int type = 0;
        @try { type = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) {}
        SEL initT = NSSelectorFromString(@"initWithMsgType:");
        if (![[wrap class] instancesRespondToSelector:initT]) { ReuseDiagLog(@"repeat clone: no initWithMsgType:"); return NO; }
        nw = ((id (*)(id, SEL, int))objc_msgSend)([[wrap class] alloc], initT, (int)type);
        NSSet *skip = [NSSet setWithArray:@[@"m_uiMesLocalID", @"m_n64MesSvrID", @"m_nsFromUsr", @"m_nsToUsr", @"m_uiCreateTime", @"m_uiStatus", @"m_nsRealChatUsr", @"m_uiMessageType"]];
        for (Class c = [wrap class]; c && c != [NSObject class]; c = class_getSuperclass(c)) {
            unsigned int ic = 0; Ivar *iv = class_copyIvarList(c, &ic);
            for (unsigned int i = 0; i < ic; i++) {
                const char *nm = ivar_getName(iv[i]);
                if (!nm) continue;
                NSString *key = [NSString stringWithUTF8String:nm];
                if ([key hasPrefix:@"_"]) key = [key substringFromIndex:1];
                if (![key hasPrefix:@"m_"] || [skip containsObject:key]) continue;
                @try { id val = [wrap valueForKey:key]; if (val) [nw setValue:val forKey:key]; } @catch (__unused NSException *e) {}
            }
            free(iv);
        }
    }
    @try {
        NSString *content = [wrap valueForKey:@"m_nsContent"];
        @try { [nw setValue:@0 forKey:@"m_uiMesLocalID"]; } @catch (__unused NSException *e) {}
        @try { [nw setValue:@0 forKey:@"m_n64MesSvrID"]; } @catch (__unused NSException *e) {}
        @try { [nw setValue:nil forKey:@"m_nsRealChatUsr"]; } @catch (__unused NSException *e) {}
        [nw setValue:me forKey:@"m_nsFromUsr"];
        [nw setValue:chat forKey:@"m_nsToUsr"];
        if ([content isKindOfClass:[NSString class]]) [nw setValue:ReuseStripSenderPrefix(content) forKey:@"m_nsContent"];
        [nw setValue:@((unsigned int)[[NSDate date] timeIntervalSince1970]) forKey:@"m_uiCreateTime"];
        @try { [nw setValue:@1 forKey:@"m_uiStatus"]; } @catch (__unused NSException *e) {}
        [(CMessageMgr *)mgr AddMsg:chat MsgWrap:nw];
        ReuseDiagLog(@"repeat via clone AddMsg");
        return YES;
    } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"repeat clone EXC %@", e.reason]); }
    return NO;
}
// 引用消息的退路：用微信自己的「引用发送」，正文 + 引用原消息
static BOOL ReuseResendQuote(UIViewController *chatVC, CMessageWrap *wrap) {
    if (!chatVC || ![chatVC respondsToSelector:@selector(AsyncSendMessage:replyingMsg:referPartialInfo:isPasted:)]) return NO;
    NSString *content = nil;
    @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    if (![content isKindOfClass:[NSString class]]) return NO;
    NSString *refer = ReuseXMLFirstTag(content, @"refermsg");
    long long sid = [ReuseXMLFirstTag(refer ?: @"", @"svrid") longLongValue];
    NSString *text = ReuseTextFromWrap(wrap);
    if (!text.length) return NO;
    id referWrap = nil;
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    for (id node in ([nodes isKindOfClass:[NSArray class]] ? nodes : @[])) {
        CMessageWrap *w = ReuseWrapFromObject(node);
        long long s2 = 0;
        @try { s2 = [[w valueForKey:@"m_n64MesSvrID"] longLongValue]; } @catch (__unused NSException *e) {}
        if (sid && s2 == sid) { referWrap = w; break; }
    }
    if (!referWrap) { ReuseDiagLog(@"repeat quote: refer msg not loaded"); return NO; }
    @try {
        [(BaseMsgContentViewController *)chatVC AsyncSendMessage:text replyingMsg:referWrap referPartialInfo:nil isPasted:NO];
        ReuseDiagLog(@"repeat quote via AsyncSendMessage replyingMsg");
        return YES;
    } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"repeat quote EXC %@", e.reason]); }
    return NO;
}
// 0.0-6 r6：走微信自己的「直接转发（不弹确认）」：ForwardMessageLogicController
// -forwardNoConfirmForMsgList:toContacts:（诊断 fwd scan2 里扫到的，参数都是数组）。
// 文件、图片、视频等带附件的消息，由微信自己处理上传/秒传，对方收到的和原消息一样。
static BOOL ReuseForwardToChat(UIViewController *chatVC, CMessageWrap *wrap, NSString *chat) {
    Class fc = NSClassFromString(@"ForwardMessageLogicController");
    SEL sel = NSSelectorFromString(@"forwardNoConfirmForMsgList:toContacts:");
    if (!fc || ![fc instancesRespondToSelector:sel] || !wrap) { ReuseDiagLog(@"repeat fwd: api missing"); return NO; }
    id contact = nil;
    SEL gcc = NSSelectorFromString(@"getChatContact");
    @try { if (chatVC && [chatVC respondsToSelector:gcc]) contact = ((id (*)(id, SEL))objc_msgSend)(chatVC, gcc); } @catch (__unused NSException *e) {}
    if (!contact && chat.length) {
        @try {
            id center = [[%c(MMContext) currentContext] serviceCenter];
            id mgr = [center getService:%c(CContactMgr)];
            if ([mgr respondsToSelector:@selector(getContactByName:)]) contact = [mgr getContactByName:chat];
        } @catch (__unused NSException *e) {}
    }
    if (!contact) { ReuseDiagLog(@"repeat fwd: no contact"); return NO; }
    static id keep = nil;   // 转发是异步的，留住控制器直到下一次
    @try {
        id logic = [[fc alloc] init];
        keep = logic; (void)keep;
        ((void (*)(id, SEL, id, id))objc_msgSend)(logic, sel, @[wrap], @[contact]);
        ReuseDiagLog(@"repeat via forwardNoConfirm");
        return YES;
    } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"repeat fwd EXC %@", e.reason]); }
    return NO;
}
static void ReuseRepeatSend(UIViewController *chatVC, CMessageWrap *wrap) {
    unsigned int type = 0;
    @try { type = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) {}
    NSString *chat = ReuseSortChatNameOfWrap(wrap);
    if (!chat.length && chatVC) chat = ReuseSortChatNameForVC(chatVC);
    NSString *content = nil;
    @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    BOOL isQuote = [content isKindOfClass:[NSString class]] && [content containsString:@"<refermsg>"];
    ReuseDiagLog([NSString stringWithFormat:@"repeat type=%u quote=%d chat=%@", type, isQuote, chat.length ? @"ok" : @"nil"]);
    BOOL ok = NO;
    if (type == 1) {
        NSString *t = ReuseTextFromWrap(wrap);
        if (t.length) ok = ReuseSendTextVia(chatVC, chat, t);
    } else if (type == 49 && [content isKindOfClass:[NSString class]] && [ReuseXMLFirstTag(content, @"type") isEqualToString:@"6"]) {
        // 0.0-6 r5：文件克隆只发出了描述 XML、没传文件，对方看到乱码。r6 改走微信转发；转发不行就不发，不再克隆。
        ok = ReuseForwardToChat(chatVC, wrap, chat);
        if (!ok) ReuseScanForwardAPIs();
    } else {
        ok = ReuseCloneAndSend(wrap, chat);
        if (!ok && isQuote) ok = ReuseResendQuote(chatVC, wrap);
    }
    if (!ok) ReuseShowToast(@"复读没发出去，回传「功能诊断」给我");
}

// 复用：只认文字。图片拷到剪贴板，其它类型提示。
static void ReuseReuseFromCell(UIView *cellView, CMessageWrap *wrap) {
    unsigned int type = 0;
    @try { type = [[wrap valueForKey:@"m_uiMessageType"] unsignedIntValue]; } @catch (__unused NSException *e) {}
    if (type == 3) {
        // r5：气泡里的图不一定是 UIImageView（微信有时直接画在图层上），两种都找，取面积最大的。
        UIImage *best = nil; CGFloat area = 0; int ivs = 0, layers = 0;
        NSMutableArray *stack = [NSMutableArray arrayWithObject:cellView];
        while (stack.count) {
            UIView *v = stack.lastObject; [stack removeLastObject];
            [stack addObjectsFromArray:v.subviews];
            if (v.hidden || v.alpha < 0.01) continue;
            CGFloat a = v.bounds.size.width * v.bounds.size.height;
            if (v.bounds.size.width < 30 || v.bounds.size.height < 30 || a <= area) continue;
            UIImage *im = nil;
            if ([v isKindOfClass:[UIImageView class]]) { im = [(UIImageView *)v image]; if (im) ivs++; }
            if (!im) {
                id c = v.layer.contents;
                if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) {
                    im = [UIImage imageWithCGImage:(__bridge CGImageRef)c scale:[UIScreen mainScreen].scale orientation:UIImageOrientationUp];
                    layers++;
                }
            }
            if (!im) {
                for (CALayer *sl in v.layer.sublayers) {
                    id c = sl.contents;
                    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID() && sl.bounds.size.width >= 30) {
                        im = [UIImage imageWithCGImage:(__bridge CGImageRef)c scale:[UIScreen mainScreen].scale orientation:UIImageOrientationUp];
                        layers++; break;
                    }
                }
            }
            if (im) { area = a; best = im; }
        }
        ReuseDiagLog([NSString stringWithFormat:@"reuse img iv=%d layer=%d best=%@", ivs, layers,
            best ? NSStringFromCGSize(best.size) : @"nil"]);
        if (best) {
            NSData *png = UIImagePNGRepresentation(best);
            if (png.length) [[UIPasteboard generalPasteboard] setData:png forPasteboardType:@"public.png"];
            else [UIPasteboard generalPasteboard].image = best;
            ReuseShowToast(@"图片已复制，右滑输入框即可粘贴");
        } else ReuseShowToast(@"没拿到图片，回传「功能诊断」给我");
        return;
    }
    if (type != 1 && type != 49) { ReuseShowToast(@"这类消息不能复用"); return; }
    NSString *t = ReuseTextFromWrap(wrap);
    if (!t.length || [t hasPrefix:@"<"]) { ReuseShowToast(@"这类消息不能复用"); return; }
    ReuseFillInputBox(t);
}

// 执行滑动动作（复用/引用/复读）。从 onPan 结束、回弹之后调用。
static void ReusePerformSwipeAction(BOOL left, UIView *cellView) {
    NSString *action = ReuseSwipeActionName(left);
    ReuseDiagLog([NSString stringWithFormat:@"swipe left=%d action=%@", left, action]);
    if ([action isEqualToString:@"无"]) return;
    CMessageWrap *wrap = ReuseWrapForCellView(cellView);
    if (!wrap) { ReuseDiagLog(@"swipe wrap=nil"); return; }
    @try {
        if ([action isEqualToString:@"复用"]) { ReuseReuseFromCell(cellView, wrap); return; }
        UIViewController *chatVC = nil;
        for (UIResponder *r = cellView; r; r = r.nextResponder) {
            if ([r isKindOfClass:NSClassFromString(@"BaseMsgContentViewController")]) { chatVC = (UIViewController *)r; break; }
        }
        if ([action isEqualToString:@"复读"]) { ReuseRepeatSend(chatVC, wrap); return; }
        if (!chatVC) return;
        if ([action isEqualToString:@"引用"]) {
            UIView *tool = nil;
            NSMutableArray *stack = [NSMutableArray arrayWithObject:chatVC.view];
            Class toolCls = NSClassFromString(@"MMInputToolView");
            while (stack.count && !tool) {
                UIView *v = stack.lastObject; [stack removeLastObject];
                if ([v isKindOfClass:toolCls]) { tool = v; break; }
                [stack addObjectsFromArray:v.subviews];
            }
            if (!tool) return;
            // 0.0-6 修：键盘弹出后又被收起。改为让微信自己弹键盘（becomeFirstResponder:YES），
            // 再在稍后补一次聚焦，防止列表回弹/滚动把键盘收掉。不加任何收键盘动作。
            if ([tool respondsToSelector:@selector(replyMessage:becomeFirstResponder:showDisplayName:)])
                [(MMInputToolView *)tool replyMessage:wrap becomeFirstResponder:YES showDisplayName:YES];
            else if ([tool respondsToSelector:@selector(replyMessage:)])
                [(MMInputToolView *)tool replyMessage:wrap];
            __weak UIView *wt = tool;
            void (^refocus)(void) = ^{
                UIView *t = wt; if (!t) return;
                UITextView *tv = ReuseFindTextViewInView(t);
                if (tv && !tv.isFirstResponder) { [tv becomeFirstResponder]; ReuseDiagLog(@"quote refocus"); }
            };
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), refocus);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), refocus);
        }
    } @catch (__unused NSException *e) {}
}

@implementation ReuseFeatureHelper
+ (instancetype)shared {
    static ReuseFeatureHelper *h = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [ReuseFeatureHelper new]; });
    return h;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other { return YES; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    if ([g isKindOfClass:[UIPanGestureRecognizer class]]) {
        @try {
            UIView *cellView = g.view;
            CGPoint p = [touch locationInView:cellView];
            CGFloat w = cellView.bounds.size.width;
            // 放宽可滑区：左边躲开头像（40pt），右边躲开系统返回边缘（44pt），中间整条气泡都能滑。
            if (p.x < 40 || p.x > w - 44) return NO;
        } @catch (__unused NSException *e) {}
    }
    return YES;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if ([g isKindOfClass:[UIPanGestureRecognizer class]]) {
        CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:g.view];
        // 0.0-6 r3：1.2 倍太敏感，上下滑也常被当成横滑。改成水平速度是竖直的 2 倍以上才起手。
        BOOL ok = fabs(v.x) > fabs(v.y) * 2.0 && fabs(v.x) > 80;
        // 0.0-7：右边缘返回打开时，从屏幕右侧 24pt 以内起手的滑动让给返回手势
        if (ok && ReuseEdgeBackEnabled()) {
            UIWindow *w = g.view.window;
            CGPoint p = [g locationInView:w];
            if (w && p.x > w.bounds.size.width - 24) return NO;
        }
        return ok;
    }
    return YES;
}
- (void)onChatSearchTap:(UIBarButtonItem *)item {
    UIViewController *vc = gReuseSearchVC;
    if (!vc || ![vc isKindOfClass:[UIViewController class]] || !vc.view.window) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                UIViewController *f = ReuseFindVC(w.rootViewController, @"BaseMsgContentViewController");
                if (f) vc = f;
            }
        }
    }
    if (!vc) return;
    // 0.0-6 修：聊天页自己的 onSearchButton: 只给出「按日期查找」的简版（图二）。
    // 要的是群详情里「查找聊天内容」那页（群成员/日期/图片与视频…）。
    // 做法：后台建一个透明的群详情页压栈，调它的搜索入口；它推/弹出搜索页的那一刻，
    // 把群详情页从栈里摘掉，用户只看到搜索页。
    NSString *chat = ReuseSortChatNameForVC(vc);
    Class infoCls = NSClassFromString(@"ChatRoomInfoViewController");
    id contact = nil;
    SEL gcc = NSSelectorFromString(@"getChatContact");
    @try { if ([vc respondsToSelector:gcc]) contact = ((id (*)(id, SEL))objc_msgSend)(vc, gcc); } @catch (__unused NSException *e) {}
    if (!contact && chat.length) {
        @try {
            id center = [[%c(MMContext) currentContext] serviceCenter];
            id mgr = [center getService:%c(CContactMgr)];
            if ([mgr respondsToSelector:@selector(getContactByName:)]) contact = [mgr getContactByName:chat];
        } @catch (__unused NSException *e) {}
    }
    BOOL isRoom = [chat hasSuffix:@"@chatroom"];
    ReuseDiagLog([NSString stringWithFormat:@"search tap vc=%@ room=%d contact=%d infoCls=%d", NSStringFromClass([vc class]), isRoom, contact != nil, infoCls != nil]);
    UINavigationController *nav = vc.navigationController;
    if (isRoom && infoCls && contact && nav) {
        // 诊断：列出群详情页里和搜索有关的方法名，入口不对时方便下次直接定位
        unsigned int mc = 0; Method *ms = class_copyMethodList(infoCls, &mc);
        NSMutableArray *names = [NSMutableArray array];
        for (unsigned int i = 0; i < mc; i++) {
            NSString *n = NSStringFromSelector(method_getName(ms[i]));
            if ([n rangeOfString:@"earch" options:NSCaseInsensitiveSearch].location != NSNotFound) [names addObject:n];
        }
        free(ms);
        ReuseDiagLog([NSString stringWithFormat:@"search info methods=%@", [names componentsJoinedByString:@","]]);
        UIViewController *info = [[infoCls alloc] init];
        @try { [info setValue:contact forKey:@"m_chatRoomContact"]; } @catch (__unused NSException *e) { ReuseDiagLog(@"search: set m_chatRoomContact failed"); }
        SEL ims = NSSelectorFromString(@"initMsgSearchHelper:");
        if ([info respondsToSelector:ims]) ((void (*)(id, SEL, int))objc_msgSend)(info, ims, 1);
        gReuseSearchInfoVC = info;
        gReuseSearchChatVC = vc;
        gReuseSearchShown = NO;
        gReuseSearchNavWasHidden = nav.navigationBarHidden;
        gReuseSearchIntercept = YES;
        // r6：先拿聊天页截图盖住整个窗口，群详情页在下面打开、点行，用户看不到这一页
        ReuseSearchCoverForget();
        UIWindow *win = vc.view.window;
        UIView *snap = win ? (ReuseStaticSnapshot(win, nil) ?: [win snapshotViewAfterScreenUpdates:NO]) : nil;   // r9：静态图，垫在面板下面也不会变白
        if (snap) { snap.frame = win.bounds; snap.userInteractionEnabled = YES; [win addSubview:snap]; gReuseSearchCover = snap; }
        gReuseSearchCoverImg = [snap isKindOfClass:[UIImageView class]] ? ((UIImageView *)snap).image : nil;
        if (snap && ReuseSearchPanelEnabled()) ReuseSearchCoverHoldStart();   // r18：一直盖在最上面，直到打开动画开始
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gReuseSearchCover.superview && !gReuseSearchShown) ReuseSearchCoverForget();
        });
        [nav pushViewController:info animated:NO];
        // 0.0-6 r3：群详情的 onSearchButton: 是「搜群成员」。改成在群详情列表里找到
        // 文字为「查找聊天内容」的那一行，模拟点它（调列表 delegate 的 didSelectRow）。
        // 0.0-7：不再固定等 0.25 秒；推入后下一帧就点，列表还没出来就每 0.05 秒再试（最多 20 次）
        __block void (^tryTap)(int) = nil;
        __block BOOL called = NO;
        void (^tapOnce)(int) = ^(int n) {
            if (!gReuseSearchIntercept) return;
            [info.view layoutIfNeeded];
            called = ReuseTapInfoRowWithText(info, @[@"查找聊天内容", @"查找聊天记录", @"Search Chat History"]);
            if (!called && n > 0) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (tryTap) tryTap(n - 1); });
            }
        };
        tryTap = tapOnce;
        dispatch_async(dispatch_get_main_queue(), ^{
            tryTap(20);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                tryTap = nil;
                if (!gReuseSearchIntercept) return;
                gReuseSearchIntercept = NO;
                ReuseDiagLog([NSString stringWithFormat:@"search: no page from info (called=%d), fallback", called]);
                UIViewController *inf = gReuseSearchInfoVC;
                gReuseSearchInfoVC = nil;
                ReuseSearchCoverForget();
                if (inf && inf.navigationController) {
                    UINavigationController *n2 = inf.navigationController;
                    [n2 popToViewController:vc animated:NO];
                    [n2 setNavigationBarHidden:gReuseSearchNavWasHidden animated:NO];
                }
                if ([vc respondsToSelector:@selector(onSearchButton:)]) [(BaseMsgContentViewController *)vc onSearchButton:nil];
            });
        });
        return;
    }
    if ([vc respondsToSelector:@selector(onSearchButton:)])
        [(BaseMsgContentViewController *)vc onSearchButton:nil];
}
- (void)onPan:(UIPanGestureRecognizer *)g {
    UIView *cell = g.view;
    if (!cell) return;
    const CGFloat TRIG = 56.0;          // 滑过这段距离就触发
    CGPoint t = [g translationInView:cell];
    static char kTargetsKey;
    if (g.state == UIGestureRecognizerStateBegan) {
        objc_setAssociatedObject(g, &kTargetsKey, ReuseSwipeMoveTargets(cell), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    NSArray *targets = objc_getAssociatedObject(g, &kTargetsKey);
    if (!targets.count) {
        targets = ReuseSwipeMoveTargets(cell);
        objc_setAssociatedObject(g, &kTargetsKey, targets, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (g.state == UIGestureRecognizerStateChanged) {
        if (fabs(t.x) < fabs(t.y) * 1.5) return;   // 竖向为主，交给列表滚动
        // 整条消息跟手平移（长消息被微信切成几段时，几段一起动）；过触发线后加阻尼。
        CGFloat x = t.x;
        CGFloat over = fabs(x) - TRIG;
        if (over > 0) x = (x < 0 ? -1 : 1) * (TRIG + over * 0.35);
        for (UIView *v in targets) v.transform = CGAffineTransformMakeTranslation(x, 0);
        BOOL armed = fabs(t.x) >= TRIG;
        NSNumber *was = objc_getAssociatedObject(g, &kReuseSwipeInstalledKey);
        if (armed && !was.boolValue) { ReuseHapticTick(); objc_setAssociatedObject(g, &kReuseSwipeInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        else if (!armed && was.boolValue) { objc_setAssociatedObject(g, &kReuseSwipeInstalledKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled || g.state == UIGestureRecognizerStateFailed) {
        objc_setAssociatedObject(g, &kReuseSwipeInstalledKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(g, &kTargetsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        BOOL fire = (g.state == UIGestureRecognizerStateEnded) && fabs(t.x) >= TRIG && fabs(t.x) >= fabs(t.y) * 1.5;
        BOOL left = t.x < 0;
        NSArray *moved = targets;
        // 先弹回原位，弹完再执行动作（引用要弹键盘，放在动画后面才不会被收掉）
        [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ for (UIView *v in moved) v.transform = CGAffineTransformIdentity; }
                         completion:nil];
        // 松手立即执行（键盘和回弹同时出来，不再等动画）
        if (fire) ReusePerformSwipeAction(left, cell);
        return;
    }
}
- (void)onReferTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    UIView *cellView = nil;
    Class cls = NSClassFromString(@"CommonMessageCellView");
    for (UIView *v = g.view; v; v = v.superview) if (cls && [v isKindOfClass:cls]) { cellView = v; break; }
    ReuseDiagLog([NSString stringWithFormat:@"refer tap on %@", NSStringFromClass([g.view class])]);
    if (cellView) ReuseQuoteLocate(cellView);
}
- (void)onReturnTap:(UIButton *)b {
    ReuseQuoteReturnToAnchor();
    UIView *box = b;
    while (box.superview && ![box isKindOfClass:[UIVisualEffectView class]]) box = box.superview;
    [([box isKindOfClass:[UIVisualEffectView class]] ? box : b) removeFromSuperview];
}
@end

static CMessageWrap *ReuseWrapForCellView(UIView *cellView) {
    @try {
        if ([cellView respondsToSelector:@selector(getCurrentMessageWrap)]) {
            id w = [cellView performSelector:@selector(getCurrentMessageWrap)];
            if (w) return w;
        }
    } @catch (__unused NSException *e) {}
    @try {
        id vm = [(CommonMessageCellView *)cellView viewModel];
        id w = [vm valueForKey:@"messageWrap"];
        if (w) return w;
    } @catch (__unused NSException *e) {}
    return ReuseWrapFromObject(cellView);
}
static void ReuseApplyCellExtras(UIView *cellView) {
    if (ReuseRoundAvatarEnabled()) {
        id head = nil;
        @try { head = [(CommonMessageCellView *)cellView getHeadImageView]; } @catch (__unused NSException *e) {}
        if ([head isKindOfClass:[UIView class]]) {
            UIView *hv = (UIView *)head;
            hv.layer.cornerRadius = ReuseAvatarCornerRadius();
            hv.layer.masksToBounds = YES;
            for (UIView *sub in hv.subviews) {
                sub.layer.cornerRadius = ReuseAvatarCornerRadius();
                sub.layer.masksToBounds = YES;
            }
        }
    }
    if (!objc_getAssociatedObject(cellView, &kReuseSwipeInstalledKey)) {
        objc_setAssociatedObject(cellView, &kReuseSwipeInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:[ReuseFeatureHelper shared] action:@selector(onPan:)];
        // 横滑一旦被认定，就取消这次触摸，不会再「点进」图片/视频/文件
        pan.cancelsTouchesInView = YES;
        pan.delegate = [ReuseFeatureHelper shared];
        [cellView addGestureRecognizer:pan];
    }
    // 0.0-6 修：快速定位。8.0.81 点引用块不一定走 handleTapReferMessage（有时直接打开/放大），
    // 所以在引用块上挂我们自己的点按，并让微信原来的点按等我们失败后才生效。
    UIView *referView = nil;
    if (ReuseQuoteLocateEnabled() || ReuseQuoteRoundEnabled()) {
        NSMutableArray *stack = [NSMutableArray arrayWithArray:cellView.subviews];
        int guard = 0;
        while (stack.count && guard++ < 400) {
            UIView *v = stack.firstObject; [stack removeObjectAtIndex:0];
            if (!v.hidden && [NSStringFromClass([v class]) rangeOfString:@"Refer" options:NSCaseInsensitiveSearch].location != NSNotFound) { referView = v; break; }
            [stack addObjectsFromArray:v.subviews];
        }
    }
    // r4：引用块灰底圆角，值跟随「气泡圆角」。灰底可能在引用块本身，也可能是铺满它的子视图（背景图）
    if (referView && ReuseQuoteRoundEnabled()) {
        CGFloat qr = ReuseBubbleCornerRadius();
        if (referView.bounds.size.height > 0) qr = MIN(qr, referView.bounds.size.height / 2.0);
        referView.layer.cornerRadius = qr;
        referView.layer.cornerCurve = kCACornerCurveContinuous;
        referView.layer.masksToBounds = YES;
        for (UIView *sub in referView.subviews) {
            if (sub.bounds.size.width >= referView.bounds.size.width - 2 && sub.bounds.size.height >= referView.bounds.size.height - 2) {
                sub.layer.cornerRadius = qr;
                sub.layer.cornerCurve = kCACornerCurveContinuous;
                sub.layer.masksToBounds = YES;
            }
        }
    }
    if (ReuseQuoteLocateEnabled()) {
        static char kReferTapKey;
        UIView *refer = referView;
        if (refer) {
            UITapGestureRecognizer *mine = objc_getAssociatedObject(refer, &kReferTapKey);
            if (!mine) {
                mine = [[UITapGestureRecognizer alloc] initWithTarget:[ReuseFeatureHelper shared] action:@selector(onReferTap:)];
                refer.userInteractionEnabled = YES;
                [refer addGestureRecognizer:mine];
                objc_setAssociatedObject(refer, &kReferTapKey, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                ReuseDiagLog([NSString stringWithFormat:@"refer view=%@", NSStringFromClass([refer class])]);
            }
            // 引用块及其上层直到消息视图的其它点按，都排在我们后面
            for (UIView *v = refer; v; v = v.superview) {
                for (UIGestureRecognizer *gr in v.gestureRecognizers) {
                    if (gr == mine || ![gr isKindOfClass:[UITapGestureRecognizer class]]) continue;
                    if ([(UITapGestureRecognizer *)gr numberOfTapsRequired] != 1) continue;
                    [gr requireGestureRecognizerToFail:mine];
                }
                if (v == cellView) break;
            }
        }
    }
}

// 点引用跳走之前记下位置，右边出一个「回原位」按钮
static void ReuseQuoteTapWillJump(UIView *cellView) {
    if (!ReuseQuoteLocateEnabled()) return;
    UITableView *tv = nil;
    for (UIView *v = cellView; v; v = v.superview) {
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    }
    if (!tv) return;
    gReuseQuoteReturnOffset = tv.contentOffset;
    gReuseQuoteTable = tv;
    // 0.0-7 r2：记下点的那条引用消息 + 它所在行在屏幕上的高度
    gReuseQuoteAnchorSvrId = 0; gReuseQuoteAnchorY = 0;
    @try {
        CMessageWrap *aw = ReuseWrapForCellView(cellView);
        gReuseQuoteAnchorSvrId = aw ? ReuseWrapSvrId(aw) : 0;
        UIView *rowCell = cellView;
        while (rowCell && ![rowCell isKindOfClass:[UITableViewCell class]]) rowCell = rowCell.superview;
        if (rowCell) gReuseQuoteAnchorY = rowCell.frame.origin.y - tv.contentOffset.y;
    } @catch (__unused NSException *e) {}
    for (UIResponder *r = cellView; r; r = r.nextResponder) {
        if ([r isKindOfClass:NSClassFromString(@"BaseMsgContentViewController")]) { gReuseQuoteChatVC = (UIViewController *)r; break; }
    }
    UIView *host = nil;
    for (UIResponder *r = cellView; r; r = r.nextResponder) {
        if ([r isKindOfClass:[UIViewController class]]) { host = [(UIViewController *)r view]; break; }
    }
    if (!host) host = tv.superview;
    if (!host) return;
    UIView *old = objc_getAssociatedObject(host, &kReuseReturnBtnKey);
    [old removeFromSuperview];
    // 0.0-7 r2：iOS 26 液态玻璃（UIGlassEffect，可交互）；更早的系统用磨砂
    UIVisualEffect *eff = nil;
    Class glassCls = NSClassFromString(@"UIGlassEffect");
    SEL glassSel = NSSelectorFromString(@"effectWithStyle:");
    if (glassCls && [glassCls respondsToSelector:glassSel]) {
        @try {
            eff = ((id (*)(id, SEL, NSInteger))objc_msgSend)(glassCls, glassSel, 0);
            SEL inter = NSSelectorFromString(@"setInteractive:");
            if ([eff respondsToSelector:inter]) ((void (*)(id, SEL, BOOL))objc_msgSend)(eff, inter, YES);
        } @catch (__unused NSException *e) { eff = nil; }
    }
    if (!eff) eff = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
    UIVisualEffectView *box = [[UIVisualEffectView alloc] initWithEffect:eff];
    box.frame = CGRectMake(host.bounds.size.width - 96, host.bounds.size.height * 0.55, 80, 38);
    box.layer.cornerRadius = 19;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.clipsToBounds = !glassCls;
    box.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:@"回原位" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [b setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    b.frame = box.bounds;
    b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b addTarget:[ReuseFeatureHelper shared] action:@selector(onReturnTap:) forControlEvents:UIControlEventTouchUpInside];
    [box.contentView addSubview:b];
    [host addSubview:box];
    [host bringSubviewToFront:box];
    objc_setAssociatedObject(host, &kReuseReturnBtnKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *wbox = box;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [wbox removeFromSuperview];
    });
}

static void ReuseInstallChatSearchButton(UIViewController *vc) {
    if (!ReuseChatSearchButtonEnabled()) return;
    if (![vc respondsToSelector:@selector(onSearchButton:)]) return;
    NSMutableArray *items = [NSMutableArray arrayWithArray:vc.navigationItem.rightBarButtonItems ?: @[]];
    for (UIBarButtonItem *it in items) if (it.tag == 987660) return;
    ReuseDiagLog([NSString stringWithFormat:@"search install items=%lu vc=%@", (unsigned long)items.count, NSStringFromClass([vc class])]);
    // 0.0-7：「…」的 tintColor 继承的是系统蓝，不能照抄。直接用动态色：浅色黑、深色白，切模式自动跟。
    UIColor *tint = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor whiteColor] : [UIColor blackColor];
    }];
    // r6：不再用自定义视图（iOS 26 导航栏会把它拉大发糊）。改成和「…」一样的普通图片按钮，尺寸由系统定。
    // 颜色写进符号本身（palette + 原色渲染，动态色浅黑深白），微信的蓝色 tint 改不到它。
    UIImage *glyph = nil; NSString *srcName = nil;
    for (NSString *nm in @[@"icons_outlined_search", @"icons_outlined_search_new", @"icons_filled_search"]) {
        UIImage *im = [UIImage imageNamed:nm];
        if (im && im.size.width > 0 && im.size.width <= 30) { glyph = [im imageWithTintColor:tint renderingMode:UIImageRenderingModeAlwaysOriginal]; srcName = nm; break; }
    }
    if (!glyph) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular scale:UIImageSymbolScaleMedium];
        if (@available(iOS 15.0, *)) cfg = [cfg configurationByApplyingConfiguration:[UIImageSymbolConfiguration configurationWithPaletteColors:@[tint]]];
        glyph = [[UIImage systemImageNamed:@"magnifyingglass" withConfiguration:cfg] imageWithTintColor:tint renderingMode:UIImageRenderingModeAlwaysOriginal];
        srcName = @"sf:magnifyingglass@17";
    }
    ReuseDiagLog([NSString stringWithFormat:@"search icon src=%@ size=%.1fx%.1f", srcName, glyph.size.width, glyph.size.height]);
    UIBarButtonItem *search = [[UIBarButtonItem alloc] initWithImage:glyph style:UIBarButtonItemStylePlain
                                                              target:[ReuseFeatureHelper shared] action:@selector(onChatSearchTap:)];
    search.tintColor = tint;
    search.tag = 987660;
    gReuseSearchVC = vc;
    [items addObject:search];
    vc.navigationItem.rightBarButtonItems = items;
}
// 备注名下方原群名：扫导航栏标题区，小字那行藏起来
static void ReuseHideNavSubtitle(UIViewController *vc) {
    if (!ReuseHideGroupOrigNameEnabled()) return;
    UIView *bar = vc.navigationController.navigationBar;
    if (!bar) return;
    NSMutableArray *labels = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithObject:bar];
    if (vc.navigationItem.titleView) [stack addObject:vc.navigationItem.titleView];
    ReuseDiagLog([NSString stringWithFormat:@"subtitle titleView=%@ navTitle=%@",
        vc.navigationItem.titleView ? NSStringFromClass([vc.navigationItem.titleView class]) : @"nil",
        vc.navigationItem.title ?: @"nil"]);
    while (stack.count) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if ([v isKindOfClass:[UILabel class]] && [(UILabel *)v text].length) [labels addObject:v];
        [stack addObjectsFromArray:v.subviews];
    }
    {
        NSMutableString *info = [NSMutableString stringWithFormat:@"subtitle labels=%lu", (unsigned long)labels.count];
        for (UILabel *l in labels) [info appendFormat:@" [%@ %.0f]", l.text, l.font.pointSize];
        ReuseDiagLog(info);
    }
    if (labels.count < 2) return;
    CGFloat maxFont = 0;
    for (UILabel *l in labels) maxFont = MAX(maxFont, l.font.pointSize);
    for (UILabel *l in labels) {
        if (l.font.pointSize < maxFont - 1 && ![l.text containsString:@"正在输入"]) l.hidden = YES;
    }
}

static void ReuseShowToast(NSString *text);
static void ReuseShowToast(NSString *text) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = nil;
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w.isKeyWindow) { win = w; break; }
        }
        if (!win) win = [UIApplication sharedApplication].windows.firstObject;
        if (!win) return;
        UILabel *l = [[UILabel alloc] init];
        l.text = text;
        l.font = [UIFont systemFontOfSize:13];
        l.textColor = [UIColor colorWithWhite:0.62 alpha:1];
        l.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.35];
        l.textAlignment = NSTextAlignmentCenter;
        l.layer.cornerRadius = 18;
        l.layer.masksToBounds = YES;
        CGSize sz = [l sizeThatFits:CGSizeMake(win.bounds.size.width - 80, 60)];
        CGFloat w = MIN(sz.width + 36, win.bounds.size.width - 40);
        l.frame = CGRectMake((win.bounds.size.width - w) / 2.0, win.bounds.size.height - 190, w, 30);
        l.alpha = 0;
        [win addSubview:l];
        [UIView animateWithDuration:0.25 animations:^{ l.alpha = 1; } completion:^(__unused BOOL fin) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [UIView animateWithDuration:0.3 animations:^{ l.alpha = 0; } completion:^(__unused BOOL f2) { [l removeFromSuperview]; }];
            });
        }];
    });
}

// ---------- 快速定位引用（0.0-7 重做）----------
// 取被引用消息的 svrid
static long long ReuseQuoteReferSvrId(UIView *cellView) {
    CMessageWrap *wrap = ReuseWrapForCellView(cellView);
    NSString *content = nil;
    @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
    if (![content isKindOfClass:[NSString class]]) return 0;
    NSString *refer = ReuseXMLFirstTag(content, @"refermsg");
    NSString *sid = refer.length ? ReuseXMLFirstTag(refer, @"svrid") : nil;
    if (!sid.length) sid = ReuseXMLFirstTag(content, @"svrid");
    if (!sid.length) sid = ReuseXMLFirstTag(content, @"svrId");
    sid = [sid stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return sid.longLongValue;
}
// 在已加载的消息里找 svrid，找到就滚过去并闪一下。
// 0.0-6 r3：节点下标 ≠ 行号（时间条等也占行），之前三次都跳到第 0 行。
// 改成：按下标比例估一个行号滚过去，再读屏幕上可见行的消息核对 svrid；
// 没对上就按创建时间判断往上还是往下，一屏一屏挪，最多 40 次。
static long long ReuseWrapSvrId(id w) {
    long long sid = 0;
    @try { sid = [[w valueForKey:@"m_n64MesSvrID"] longLongValue]; } @catch (__unused NSException *e) {}
    return sid;
}
static unsigned int ReuseWrapTime(id w) {
    unsigned int t = 0;
    @try { t = [[w valueForKey:@"m_uiCreateTime"] unsignedIntValue]; } @catch (__unused NSException *e) {}
    return t;
}
static void ReuseQuoteFlash(UITableView *tv, NSIndexPath *ip) {
    [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UITableViewCell *c = [tv cellForRowAtIndexPath:ip];
        if (!c) return;
        UIView *flash = [[UIView alloc] initWithFrame:c.bounds];
        flash.backgroundColor = [[UIColor systemGrayColor] colorWithAlphaComponent:0.25];   // r3：黄改灰
        flash.userInteractionEnabled = NO;
        [c addSubview:flash];
        [UIView animateWithDuration:0.9 delay:0.3 options:0 animations:^{ flash.alpha = 0; }
                         completion:^(__unused BOOL f) { [flash removeFromSuperview]; }];
    });
}
static NSIndexPath *ReuseQuoteFindRow(UIViewController *chatVC, UITableView *tv, long long svrId) {
    NSArray *nodes = nil;
    @try { nodes = [chatVC valueForKey:@"m_arrMessageNodeData"]; } @catch (__unused NSException *e) {}
    if (![nodes isKindOfClass:[NSArray class]]) return nil;
    NSInteger idx = -1; unsigned int targetTime = 0;
    for (NSUInteger i = 0; i < nodes.count; i++) {
        CMessageWrap *w = ReuseWrapFromObject(nodes[i]);
        if (ReuseWrapSvrId(w) == svrId) { idx = (NSInteger)i; targetTime = ReuseWrapTime(w); break; }
    }
    if (idx < 0) return nil;   // 还没加载
    NSInteger sections = tv.numberOfSections, total = 0;
    for (NSInteger sct = 0; sct < sections; sct++) total += [tv numberOfRowsInSection:sct];
    ReuseDiagLog([NSString stringWithFormat:@"quote idx=%ld nodes=%lu rows=%ld secs=%ld", (long)idx, (unsigned long)nodes.count, (long)total, (long)sections]);
    if (total <= 0) return nil;
    NSIndexPath *(^ipForFlat)(NSInteger) = ^NSIndexPath *(NSInteger flat) {
        if (flat < 0) flat = 0;
        if (flat >= total) flat = total - 1;
        for (NSInteger sct = 0; sct < sections; sct++) {
            NSInteger rows = [tv numberOfRowsInSection:sct];
            if (flat < rows) return [NSIndexPath indexPathForRow:flat inSection:sct];
            flat -= rows;
        }
        return nil;
    };
    CGPoint saved = tv.contentOffset;
    NSInteger flat = nodes.count ? (NSInteger)((double)idx * (double)total / (double)nodes.count) : idx;
    for (int step = 0; step < 40; step++) {
        NSIndexPath *ip = ipForFlat(flat);
        if (!ip) break;
        [tv scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
        [tv layoutIfNeeded];
        NSArray *vis = [tv.indexPathsForVisibleRows sortedArrayUsingSelector:@selector(compare:)];
        unsigned int minT = UINT_MAX, maxT = 0;
        for (NSIndexPath *vip in vis) {
            UITableViewCell *c = [tv cellForRowAtIndexPath:vip];
            UIView *cv = ReuseFindMsgCellViewIn(c.contentView, 5);
            CMessageWrap *w = cv ? ReuseWrapForCellView(cv) : nil;
            if (!w) continue;
            if (ReuseWrapSvrId(w) == svrId) {
                ReuseDiagLog([NSString stringWithFormat:@"quote jump row=%ld sec=%ld step=%d", (long)vip.row, (long)vip.section, step]);
                return vip;
            }
            unsigned int t = ReuseWrapTime(w);
            if (t) { if (t < minT) minT = t; if (t > maxT) maxT = t; }
        }
        NSInteger page = MAX((NSInteger)vis.count, 3);
        if (targetTime && minT != UINT_MAX && targetTime < minT) flat -= page;       // 目标更早：往上
        else if (targetTime && targetTime > maxT) flat += page;                      // 目标更晚：往下
        else flat += (step % 2 ? -(step + 1) : (step + 1));                          // 时间相同/读不到：左右摆着找
        if (flat < 0 && step > 0 && targetTime < minT) break;
    }
    tv.contentOffset = saved;
    ReuseDiagLog(@"quote: loaded but row not matched");
    return nil;
}
// 0.0-7 r2：找到后先回到起点，再平滑滚过去，滚到再闪高亮
static void ReuseQuoteAnimateTo(UITableView *tv, CGPoint from, CGPoint target, NSIndexPath *flashIP) {
    CGFloat minY = -tv.adjustedContentInset.top;
    CGFloat maxY = MAX(minY, tv.contentSize.height - tv.bounds.size.height + tv.adjustedContentInset.bottom);
    target.y = MIN(MAX(target.y, minY), maxY);
    tv.contentOffset = from;
    BOOL needScroll = fabs(target.y - from.y) > 2;
    if (needScroll) [tv setContentOffset:target animated:YES];
    if (!flashIP) return;
    __weak UITableView *wtv = tv;
    // r3：不用滚就立刻亮；要滚就在系统滚动动画（约 0.3 秒）停下时亮
    double wait = needScroll ? 0.3 : 0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UITableView *t = wtv;
        if (t && flashIP.section < t.numberOfSections && flashIP.row < [t numberOfRowsInSection:flashIP.section]) ReuseQuoteFlash(t, flashIP);
    });
}
static BOOL ReuseQuoteTryScroll(UIViewController *chatVC, UITableView *tv, long long svrId) {
    CGPoint from = tv.contentOffset;
    NSIndexPath *ip = ReuseQuoteFindRow(chatVC, tv, svrId);
    if (!ip) return NO;
    CGPoint target = tv.contentOffset;
    ReuseQuoteAnimateTo(tv, from, target, ip);
    return YES;
}
// 「回原位」：按记下的那条引用消息重新找行，滚回它当时在屏幕上的高度（加载了更早消息也不会错）
static BOOL ReuseQuoteReturnToAnchor(void) {
    UITableView *tv = gReuseQuoteTable;
    UIViewController *chatVC = gReuseQuoteChatVC;
    if (!tv) return NO;
    CGPoint from = tv.contentOffset;
    NSIndexPath *ip = (chatVC && gReuseQuoteAnchorSvrId) ? ReuseQuoteFindRow(chatVC, tv, gReuseQuoteAnchorSvrId) : nil;
    if (ip) {
        CGRect rr = [tv rectForRowAtIndexPath:ip];
        ReuseDiagLog([NSString stringWithFormat:@"quote return anchor row=%ld sec=%ld", (long)ip.row, (long)ip.section]);
        ReuseQuoteAnimateTo(tv, from, CGPointMake(from.x, rr.origin.y - gReuseQuoteAnchorY), nil);
        return YES;
    }
    ReuseDiagLog(@"quote return: anchor not found, use offset");
    ReuseQuoteAnimateTo(tv, from, gReuseQuoteReturnOffset, nil);
    return YES;
}
// 没加载到：把列表推到顶，让微信自己加载更早的消息，再找；最多 10 轮。
static void ReuseQuoteLoadAndFind(UIViewController *chatVC, UITableView *tv, long long svrId, int round) {
    if (ReuseQuoteTryScroll(chatVC, tv, svrId)) return;
    if (round >= 10) {
        ReuseDiagLog(@"quote: not found after loading");
        ReuseShowToast(@"原消息太早了，没找到");
        return;
    }
    [tv setContentOffset:CGPointMake(tv.contentOffset.x, -tv.adjustedContentInset.top) animated:NO];
    // 触发微信的下拉加载（它在 scrollViewDidScroll / DidEndDragging 里判断到顶）
    @try {
        id<UIScrollViewDelegate> d = tv.delegate;
        if ([d respondsToSelector:@selector(scrollViewDidScroll:)]) [d scrollViewDidScroll:tv];
        if ([d respondsToSelector:@selector(scrollViewDidEndDragging:willDecelerate:)]) [d scrollViewDidEndDragging:tv willDecelerate:NO];
    } @catch (__unused NSException *e) {}
    __weak UIViewController *wvc = chatVC; __weak UITableView *wtv = tv;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (wvc && wtv) ReuseQuoteLoadAndFind(wvc, wtv, svrId, round + 1);
    });
}
static void ReuseQuoteLocate(UIView *cellView) {
    long long svrId = ReuseQuoteReferSvrId(cellView);
    UIViewController *chatVC = nil;
    UITableView *tv = nil;
    for (UIView *v = cellView; v; v = v.superview) {
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
    }
    for (UIResponder *r = cellView; r; r = r.nextResponder) {
        if ([r isKindOfClass:NSClassFromString(@"BaseMsgContentViewController")]) { chatVC = (UIViewController *)r; break; }
    }
    ReuseDiagLog([NSString stringWithFormat:@"quote locate svrId=%lld vc=%d tv=%d", svrId, chatVC != nil, tv != nil]);
    if (!svrId || !chatVC || !tv) { ReuseShowToast(@"没找到被引用的消息"); return; }
    ReuseQuoteTapWillJump(cellView);   // 记下位置 + 出「回原位」
    ReuseQuoteLoadAndFind(chatVC, tv, svrId, 0);
}

%hook CommonMessageCellView
- (void)handleTapReferMessage {
    if (!ReuseQuoteLocateEnabled()) { %orig; return; }
    @try { ReuseQuoteLocate(self); } @catch (__unused NSException *e) { %orig; }
}
%end

// 标题栏：把「人数(21)」小字按主标题（备注名/群名）那行的中线垂直对齐；免打扰铃铛隐藏（r7）。
// 微信有时让它们贴着标题顶或底，看着没对齐。只动小字标签和小图标，不碰主标题和大容器。



// 群详情「查找聊天内容」拦截：只在点了我们的搜索按钮那一下生效
// r5：右边缘跟手返回要用到「上一页」的样子。进新页面那一刻上一页还在屏幕上，先拍一张存在新页面身上。
static char kReuseEdgePrevSnapKey;
static char kReuseEdgeTabSnapKey;
// r17：全局缓存一张底栏静态图（最多 1 秒拍一次，切换 tab 时立刻重拍）。右滑返回时垫在上一页截图上、pop 后盖在底栏位置。
static UIImage *gReuseTabSnapImg = nil;
static CGRect gReuseTabSnapFrame;
static CFTimeInterval gReuseTabSnapAt = 0;
static char kReuseEdgeTabOvStartKey;
static BOOL ReuseEdgeTabShowing(UITabBar *tb) {
    if (!tb || !tb.window || tb.hidden || tb.alpha < 0.99) return NO;
    CALayer *pl = tb.layer.presentationLayer ?: tb.layer;
    if (pl.opacity < 0.99 || tb.layer.animationKeys.count) return NO;
    CGRect fr = [tb convertRect:tb.bounds toView:nil];
    return fr.size.height > 1 && fr.origin.y < tb.window.bounds.size.height - 1;
}
static void ReuseEdgeTabCache(UITabBar *tb, BOOL force) {
    if (!ReuseEdgeBackEnabled()) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (!force && now - gReuseTabSnapAt < 1.0) return;
    if (!ReuseEdgeTabShowing(tb)) return;
    gReuseTabSnapAt = now;
    UIImageView *iv = ReuseStaticSnapshot(tb, nil);
    if (iv.image) { gReuseTabSnapImg = iv.image; gReuseTabSnapFrame = [tb convertRect:tb.bounds toView:nil]; }
}
static UIImageView *ReuseEdgeTabCachedView(void) {
    if (!gReuseTabSnapImg || CGRectIsEmpty(gReuseTabSnapFrame)) return nil;
    UIImageView *iv = [[UIImageView alloc] initWithImage:gReuseTabSnapImg];
    iv.frame = gReuseTabSnapFrame;
    iv.userInteractionEnabled = NO;
    return iv;
}
static void ReuseEdgeTabOverlayWatch(UIView *ov, UITabBarController *tbc, int n, int minTicks) {
    if (!ov.superview) return;
    NSNumber *t0 = objc_getAssociatedObject(ov, &kReuseEdgeTabOvStartKey);
    if (!t0) { t0 = @(CACurrentMediaTime()); objc_setAssociatedObject(ov, &kReuseEdgeTabOvStartKey, t0, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    CFTimeInterval held = CACurrentMediaTime() - t0.doubleValue;
    UITabBar *tb = tbc.tabBar;
    CALayer *pl = tb.layer.presentationLayer ?: tb.layer;
    // r17：真底栏的显示层不透明度 ≥ 0.99、没有动画、并且已经盖了 ≥ 0.25 秒才拿掉
    BOOL ready = tb && !tb.hidden && tb.alpha > 0.99 && pl.opacity >= 0.99 && tb.layer.animationKeys.count == 0 && tb.window &&
                 fabs([tb convertRect:tb.bounds toView:nil].origin.y - ov.frame.origin.y) < 1;
    if (ready) for (UIView *sv in tb.subviews) {
        CALayer *sp = sv.layer.presentationLayer ?: sv.layer;
        if (!sv.hidden && (sp.opacity < 0.99 || sv.layer.animationKeys.count)) { ready = NO; break; }
    }
    if (ready && held < 0.25) ready = NO;
    if ((ready && minTicks <= 0) || n <= 0) {
        ReuseDiagLog([NSString stringWithFormat:@"edge tab overlay held=%.2f ready=%d left=%d", held, ready, n]);
        if (ready) ReuseEdgeTabCache(tb, YES);
        ReuseDiagLog([NSString stringWithFormat:@"edge back tab overlay off ready=%d", ready]);
        [UIView animateWithDuration:0.08 animations:^{ ov.alpha = 0; } completion:^(__unused BOOL f) { [ov removeFromSuperview]; }];
        return;
    }
    __weak UIView *wo = ov; __weak UITabBarController *wt = tbc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseEdgeTabOverlayWatch(wo, wt, n - 1, minTicks - 1); });
}
%hook UINavigationController
- (void)pushViewController:(UIViewController *)vc animated:(BOOL)animated {
    UIViewController *sheetVC = gReuseSearchSheetVC;
    if (sheetVC && sheetVC.view.window && vc) {
        BOOL inCard = self == sheetVC || [self.view isDescendantOfView:sheetVC.view] || (gReuseSearchSubVC && [self.view isDescendantOfView:gReuseSearchSubVC.view]);
        ReuseDiagLog([NSString stringWithFormat:@"search sub page push %@ on %@ %@", NSStringFromClass([vc class]), NSStringFromClass([self class]), inCard ? @"(in card)" : @"(elsewhere)"]);
    }
    // r16：卡片子页里再点进去的更深的页（文件预览、链接网页…）也放进卡片；图片/视频查看器保持原样
    ReuseSearchCardHost *curHost = [gReuseSearchNavSub isKindOfClass:[ReuseSearchCardHost class]] ? (ReuseSearchCardHost *)gReuseSearchNavSub : nil;
    if (curHost && vc && self == curHost.navigationController && self.topViewController == curHost && ReuseSearchPanelEnabled() &&
        ![vc isKindOfClass:[ReuseSearchCardHost class]] && !ReuseSearchIsMediaViewer(vc)) {
        BOOL isChat = ReuseSearchIsChatVC(vc);
        ReuseDiagLog([NSString stringWithFormat:@"search deep push %@ chat=%d embed=%d", NSStringFromClass([vc class]), isChat, ReuseSearchLocateEmbed()]);
        BOOL slide = isChat && !ReuseSearchLocateEmbed();
        if (!slide) {
            BOOL ok = NO;
            @try {
                ReuseSearchCardHost *host = [ReuseSearchCardHost new];
                host.inner = vc;
                host.plain = isChat;
                host.deep = !isChat;   // r17
                if (isChat) {   // r24
                    host.embedForce = YES;
                    host.embedVia = @"deep";
                    ReuseDiagLog(@"search chat via=deep embed=1");
                }
                host.backdrop = curHost.backdrop;
                host.prevHost = curHost;   // r23：右滑时把上一层卡片真正的视图临时放到下面（实时模糊）
                UIView *ov = ReuseSearchFadeBegin(self.view.window);
                if ([ov isKindOfClass:[UIImageView class]]) host.prevSnap = ((UIImageView *)ov).image;   // r22：上一页的样子（右滑 / 返回时垫在下面）
                gReuseSearchNavSub = host;
                %orig(host, NO);
                ok = [self.viewControllers containsObject:host];
                @try { [host.view layoutIfNeeded]; [host.inner.view layoutIfNeeded]; [host refresh]; } @catch (__unused NSException *e3) {}
                __weak ReuseSearchCardHost *wh = host;
                dispatch_async(dispatch_get_main_queue(), ^{
                    @try { [wh.inner.view layoutIfNeeded]; [wh refresh]; } @catch (__unused NSException *e4) {}
                    ReuseSearchFadeEnd(ov);
                });
            } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"search deep card fail %@", e.reason]); ok = NO; }
            if (ok) return;
            gReuseSearchNavSub = curHost;
            if (!isChat) { %orig; return; }
            slide = YES;   // 聊天页套不进卡片：退回「下滑收起」方式
            if ([self.viewControllers containsObject:vc]) { ReuseSearchReopenShow(self.view.window, curHost); return; }
        }
        // 定位到聊天位置（默认）：面板往下收起，聊天页正常推出来，上面给「回到查找」（点了退回这一层卡片）
        UIView *hv = curHost.view;
        CGFloat H = hv.bounds.size.height;
        __weak ReuseSearchCardHost *wc = curHost;
        __weak UINavigationController *wn = self;
        [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            hv.transform = CGAffineTransformMakeTranslation(0, H);
        } completion:^(__unused BOOL f) {
            UINavigationController *sn = wn;
            if (!sn) return;
            @try { %orig(vc, NO); } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"search locate push fail %@", e.reason]); }
            wc.view.transform = CGAffineTransformIdentity;
            UIWindow *w = sn.view.window;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchReopenShow(w, wc); });
        }];
        return;
    }
    // r14：从面板点进功能子页（推到群详情所在的导航里）：包进卡片页，不带动画推，交叉淡入
    if (sheetVC && sheetVC.view.window && vc && !gReuseSearchNavSub && ReuseSearchPanelEnabled() && ![vc isKindOfClass:[ReuseSearchCardHost class]] &&
        ![self.view isDescendantOfView:sheetVC.view] && (sheetVC.presentingViewController == self.topViewController || sheetVC.presentingViewController == self || ReuseSearchIsInfoPage(self.topViewController))) {
        @try {
            ReuseSearchCardHost *host = [ReuseSearchCardHost new];
            host.inner = vc;
            host.backdrop = ReuseSearchBackdropImage(sheetVC);
            ReuseDiagLog([NSString stringWithFormat:@"search sub page card push %@ backdrop=%d", NSStringFromClass([vc class]), host.backdrop != nil]);
            // r24：点搜索结果（或别的通用卡片路径）进来的聊天页：当套进来的聊天页（顶部那条模糊、导航栏底、铺到顶、不做行玻璃）
            if (ReuseSearchIsChatVC(vc)) {
                host.embedForce = YES;
                host.embedVia = (gReuseSearchResultTapAt > 0 && CACurrentMediaTime() - gReuseSearchResultTapAt < 3.0) ? @"result" : @"card";
                gReuseSearchResultTapAt = 0;
                ReuseDiagLog([NSString stringWithFormat:@"search chat via=%@ embed=%d", host.embedVia, [host isEmbedChat]]);
            }
            @try {   // r23：主面板只拍内容（搜索页、把手、‹ ✕、搜索胶囊、⋯），玻璃底和暗层不拍
                NSMutableArray *pcv = [NSMutableArray arrayWithArray:ReuseSearchSheetLayers(sheetVC)];
                if (gReuseSearchSheetBg) [pcv removeObject:gReuseSearchSheetBg];
                if (gReuseSearchRightProxy && gReuseSearchRightProxy.superview && gReuseSearchRightProxy.superview == sheetVC.view.superview) [pcv addObject:gReuseSearchRightProxy];
                ReuseSearchCardHostCapturePrev(host, sheetVC.view.window ?: self.view.window, gReuseSearchSheetBg, pcv);
            } @catch (__unused NSException *e5) {}
            UIView *ov = ReuseSearchFadeBegin(self.view.window);
            if ([ov isKindOfClass:[UIImageView class]]) host.prevSnap = ((UIImageView *)ov).image;   // r22
            gReuseSearchNavSub = host;
            @try { %orig(host, NO); } @catch (NSException *e2) { ReuseDiagLog([NSString stringWithFormat:@"search sub page card push fail %@", e2.reason]); }
            // r15：淡入前先把子页清干净（原来先露出微信白底再被清，闪一下）
            @try { [host.view layoutIfNeeded]; [host.inner.view layoutIfNeeded]; [host refresh]; } @catch (__unused NSException *e3) {}
            __weak ReuseSearchCardHost *wh = host;
            dispatch_async(dispatch_get_main_queue(), ^{
                @try { [wh.inner.view layoutIfNeeded]; [wh refresh]; } @catch (__unused NSException *e4) {}
                ReuseSearchFadeEnd(ov);
            });
            return;
        } @catch (NSException *e) { ReuseDiagLog([NSString stringWithFormat:@"search sub page card fail %@", e.reason]); gReuseSearchNavSub = nil; }
    }
    @try {
        if (vc && ReuseEdgeBackEnabled() && !ReuseEdgeBackNativeEnabled() && self.viewControllers.count >= 1 && self.view.window) {   // r26：系统过渡时不拍上一页 / 底栏图
                        // r9：画成静态图片（系统镜像截图在页面离开屏幕后会变空白），底栏一起画进去
            UITabBar *tb = self.tabBarController.tabBar;
            BOOL withTab = tb && !self.topViewController.hidesBottomBarWhenPushed;
            UIView *ps = ReuseStaticSnapshot(self.view, withTab ? tb : nil);
            if (ps) objc_setAssociatedObject(vc, &kReuseEdgePrevSnapKey, ps, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            // r11：底栏单独再画一张，返回后盖在底栏位置，等真底栏显示好再拿掉（微信自己的底栏会淡入，看起来像延迟）
            // r17：底栏正常显示着就现拍（顺便更新全局缓存），否则用缓存的那张
            if (withTab) {
                NSString *src = @"none";
                UIImageView *ti = nil;
                if (ReuseEdgeTabShowing(tb)) {
                    ReuseEdgeTabCache(tb, YES);
                    ti = ReuseEdgeTabCachedView();
                    if (ti) src = @"live";
                }
                if (!ti) { ti = ReuseEdgeTabCachedView(); if (ti) src = @"cache"; }
                if (!ti && tb.window && !tb.hidden && tb.alpha > 0.01) {
                    ti = ReuseStaticSnapshot(tb, nil);
                    if (ti) { ti.frame = [tb convertRect:tb.bounds toView:nil]; src = @"fallback"; }
                }
                if (ti) objc_setAssociatedObject(vc, &kReuseEdgeTabSnapKey, ti, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                static NSString *lastSrc = nil; static int nSrc = 0;
                if (![lastSrc isEqualToString:src] || nSrc < 4) { nSrc++; lastSrc = src; ReuseDiagLog([NSString stringWithFormat:@"edge tab snap src=%@ push %@", src, NSStringFromClass([vc class])]); }
            }
        }
    } @catch (__unused NSException *e) {}
    if (gReuseSearchSheet && vc && gReuseSearchInfoVC && self.presentingViewController && self != gReuseSearchInfoVC.navigationController) {
        ReuseDiagLog([NSString stringWithFormat:@"search sheet push %@", NSStringFromClass([vc class])]);
        __weak UIViewController *wv = vc;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchSheetStyle(wv); });
    }
    if (gReuseSearchIntercept && gReuseSearchInfoVC && vc != gReuseSearchInfoVC && self == gReuseSearchInfoVC.navigationController) {
        gReuseSearchIntercept = NO;
        ReuseDiagLog([NSString stringWithFormat:@"search push %@", NSStringFromClass([vc class])]);
        %orig(vc, animated);
        gReuseSearchShown = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ReuseSearchCoverRemove(); });
        ReuseSearchWatch(2000);
        return;
    }
    %orig;
}
// r22：面板里的系统动画 pop：去掉 UIKit 的暗层 / 阴影（ReuseSearchPopTransitionWatch 只认面板相关的导航）
- (UIViewController *)popViewControllerAnimated:(BOOL)animated {
    UIViewController *r = %orig;
    if (animated && gReuseSearchSheetVC) { @try { ReuseSearchPopTransitionWatch(self, @"pop"); } @catch (__unused NSException *e) {} }
    return r;
}
- (NSArray *)popToViewController:(UIViewController *)vc animated:(BOOL)animated {
    NSArray *r = %orig;
    if (animated && gReuseSearchSheetVC) { @try { ReuseSearchPopTransitionWatch(self, @"popTo"); } @catch (__unused NSException *e) {} }
    return r;
}
%end

%hook UIViewController
- (void)presentViewController:(UIViewController *)vc animated:(BOOL)animated completion:(void (^)(void))completion {
    // r13：从面板里的搜索页打开的功能子页，也放进卡片（只接搜索页自己打开的那一层；子页再打开的，比如看大图，保持原样）
    UIViewController *sheetVC = gReuseSearchSheetVC;
    if (sheetVC && vc && !gReuseSearchSubVC.view.window && sheetVC.view.window && !vc.isBeingPresented &&
        (self == sheetVC || [self.view isDescendantOfView:sheetVC.view]) &&
        ![vc isKindOfClass:[UIAlertController class]] && vc.modalPresentationStyle != UIModalPresentationPopover &&
        ![NSStringFromClass([vc class]) containsString:@"Alert"] && ![NSStringFromClass([vc class]) containsString:@"ActionSheet"]) {
        ReuseDiagLog([NSString stringWithFormat:@"search sub page present %@ style=%ld", NSStringFromClass([vc class]), (long)vc.modalPresentationStyle]);
        UIImage *bd = nil;
        UIWindow *w = sheetVC.view.window;
        @try {
            NSArray *hideV = @[sheetVC.view, gReuseSearchSheetBg ?: [NSNull null], gReuseSearchSheetGrab ?: [NSNull null], gReuseSearchBack ?: [NSNull null], gReuseSearchClose ?: [NSNull null]];
            NSMutableArray *was = [NSMutableArray array];
            for (id x in hideV) { if (x == [NSNull null]) { [was addObject:@NO]; continue; } [was addObject:@([(UIView *)x isHidden])]; [(UIView *)x setHidden:YES]; }
            UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithBounds:w.bounds];
            bd = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) { [w drawViewHierarchyInRect:w.bounds afterScreenUpdates:YES]; }];
            for (NSUInteger i = 0; i < hideV.count; i++) { id x = hideV[i]; if (x != [NSNull null]) [(UIView *)x setHidden:[was[i] boolValue]]; }
        } @catch (__unused NSException *e) {}
        __weak UIViewController *wv = vc;
        %orig(vc, animated, ^{
            if (completion) completion();
            ReuseSearchSubRestyle(wv, bd);
        });
        return;
    }
    // r9：群详情里原生「查找聊天内容」：照原样弹出，弹完改成面板样子
    if (!gReuseSearchSheetBusy && !gReuseSearchIntercept && vc && ReuseSearchPanelEnabled() && !vc.isBeingPresented && ReuseSearchIsInfoPage(self) && ReuseSearchLooksLikeChatSearch(vc)) {
        __weak UIViewController *wv = vc;
        ReuseDiagLog(@"search sheet: native entry");
        ReuseSearchFocusHoldStart(vc);   // r18：打开动画完再聚焦
        %orig(vc, NO, ^{
            if (completion) completion();
            ReuseSearchSheetRestyle(wv, nil, YES);
            if (!gReuseSearchSheetVC) gReuseSearchFocusHold = NO;
            if (!gReuseSearchFocusHold) ReuseSearchFixCursor(wv);   // r18：有打开动画时在 openDone 里聚焦
        });
        return;
    }
    if (gReuseSearchIntercept && gReuseSearchInfoVC && (self == gReuseSearchInfoVC || self == gReuseSearchInfoVC.navigationController)) {
        gReuseSearchIntercept = NO;
        ReuseDiagLog([NSString stringWithFormat:@"search present %@", NSStringFromClass([vc class])]);
        __weak UIViewController *wvc = vc;
        BOOL sheet = NO;
        if (ReuseSearchPanelEnabled() && !vc.isBeingPresented) {
            if (@available(iOS 16.0, *)) sheet = YES;
        }
        gReuseSearchSheet = sheet;
        if (sheet) {
            // r9：照原样不带动画弹出，聊天页截图挪到面板下面垫着，再改成面板样子
            // r18：截图一直盖在窗口最上面（原生横向滑入看不到），Restyle 开始打开动画时才和暗层一起淡出；键盘等动画完
            ReuseSearchFocusHoldStart(vc);
            %orig(vc, NO, ^{
                if (completion) completion();
                UIView *cover = gReuseSearchCover;
                ReuseSearchSheetRestyle(wvc, cover, NO);
                if (!gReuseSearchSheetVC) { ReuseSearchCoverRemove(); gReuseSearchFocusHold = NO; }
                if (!gReuseSearchFocusHold) ReuseSearchFixCursor(wvc);
            });
            gReuseSearchShown = YES;
            ReuseSearchWatch(2000);
            return;
        }
        void (^done)(void) = ^{
            if (completion) completion();
            ReuseSearchFixCursor(wvc);
            ReuseSearchCoverRemove();
        };
        // 0.0-7：不带动画弹出，点了立刻出来
        %orig(vc, NO, done);
        gReuseSearchShown = YES;
        ReuseSearchWatch(2000);
        return;
    }
    %orig;
}
// r6：搜索页关掉时，把聊天页截图垫在搜索页下面，收起动画露出来的是聊天页而不是群详情页
- (void)dismissViewControllerAnimated:(BOOL)animated completion:(void (^)(void))completion {
    UIViewController *nsv = gReuseSearchSheetVC;
    if (gReuseSearchSheetNative && nsv && nsv.view.superview && (self == nsv || self.presentedViewController == nsv)) {
        gReuseSearchSheetNative = NO;
        void (^nfin)(void) = ^{
            [self dismissViewControllerAnimated:NO completion:completion];
            ReuseSearchSheetForget();
        };
        if (gReuseSearchPreClosed) { gReuseSearchPreClosed = NO; nfin(); }   // r22：收起动画已经播完
        else ReuseSearchSheetSlideOut(nsv, nfin);
        return;
    }
    UIViewController *info = gReuseSearchInfoVC;
    // r3：点「取消」关搜索页：不带动画关掉，同一刻直接回聊天页，不再露出过渡页
    if (gReuseSearchShown && info && (self == info || self == info.navigationController || self == info.presentedViewController)) {
        UIViewController *sv = gReuseSearchSheetVC;
        if (gReuseSearchSheet && sv && sv.view.superview) {
            // r9：面板自己往下收，收完不带动画关掉，再越过群详情回聊天页（聊天页截图一直垫在下面）
            // r18：截图在 SlideOut 一开始就垫到暗层/面板正下面（ReuseSearchCloseUnderlay），这里不再先盖到窗口最上面（会把收起动画整个挡住）
            // r22：动画播完（面板已经全透明）才把聊天截图盖到窗口最上面（不挡动画），无动画关搜索页，
            // 在关完的回调里 pop 到聊天页（0.6 秒兜底），截图再过两轮拿掉：中间看不到「聊天信息」页
            UIViewController *pr = sv.presentingViewController;
            UINavigationController *pn = [pr isKindOfClass:[UINavigationController class]] ? (UINavigationController *)pr : pr.navigationController;
            if (!pn) pn = info.navigationController;
            __weak UINavigationController *wpn = pn;
            void (^fin)(void) = ^{
                if (!gReuseSearchCover && gReuseSearchCoverImg) gReuseSearchCover = [[UIImageView alloc] initWithImage:gReuseSearchCoverImg];
                if (gReuseSearchCover) { UIWindow *w = info.view.window ?: sv.view.window; if (w) { [gReuseSearchCover.layer removeAllAnimations]; gReuseSearchCover.alpha = 1; gReuseSearchCover.hidden = NO; gReuseSearchCover.frame = w.bounds; [w addSubview:gReuseSearchCover]; } }
                __block BOOL landed = NO;
                void (^land)(void) = ^{
                    if (landed) return;
                    landed = YES;
                    ReuseSearchCloseToChatNav(wpn, @"search sheet dismiss: back to chat");
                };
                [self dismissViewControllerAnimated:NO completion:^{
                    if (completion) completion();
                    land();
                }];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (!landed) ReuseDiagLog(@"search close land fallback"); land(); });
            };
            gReuseSearchShown = NO;   // 防止上面再次进入本分支（r22：要在 fin 同步执行之前设，fin 里的无动画 dismiss 会再进这个 hook）
            if (gReuseSearchPreClosed) { gReuseSearchPreClosed = NO; fin(); }
            else ReuseSearchSheetSlideOut(sv, fin);
            return;
        }
        if (gReuseSearchCover && !gReuseSearchCover.superview) {
            UIWindow *win = info.view.window;
            if (win) { gReuseSearchCover.frame = win.bounds; [win addSubview:gReuseSearchCover]; }
        }
        %orig(NO, completion);
        ReuseSearchCloseToChat(@"search dismiss: direct back to chat");
        return;
    }
    if (gReuseSearchShown && info && gReuseSearchCover && !gReuseSearchCover.superview &&
        (self == info || self == info.navigationController || self == info.presentedViewController)) {
        @try {
            UIViewController *pvc = info.presentedViewController ?: info.navigationController.presentedViewController;
            UIWindow *win = info.view.window ?: pvc.view.window;
            UIView *top = pvc.view;
            while (top.superview && top.superview != win) top = top.superview;
            if (win) {
                gReuseSearchCover.frame = win.bounds;
                if (top.superview == win) [win insertSubview:gReuseSearchCover belowSubview:top];
                else [win addSubview:gReuseSearchCover];
                ReuseDiagLog(@"search dismiss: cover in");
            }
        } @catch (__unused NSException *e) {}
    }
    %orig;
}
%end

// 图片不透明部分的竖直中心，相对图片显示框中心的偏移（pt，向下为正）。结果按图片缓存。
__attribute__((unused)) static CGFloat ReuseImageVisualCenterOffset(UIImage *img, CGFloat viewH) {
    if (!img || viewH <= 0) return 0;
    static NSMapTable *cache = nil;
    if (!cache) cache = [NSMapTable weakToStrongObjectsMapTable];
    NSNumber *c = [cache objectForKey:img];
    CGFloat frac = 0;   // 偏移占图片高度的比例
    if (c) frac = c.doubleValue;
    else {
        @try {
            CGImageRef cg = img.CGImage;
            size_t W = cg ? CGImageGetWidth(cg) : 0, H = cg ? CGImageGetHeight(cg) : 0;
            if (W && H && W <= 256 && H <= 256) {
                uint8_t *buf = (uint8_t *)calloc(W * H, 1);
                CGContextRef ctx = CGBitmapContextCreate(buf, W, H, 8, W, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
                if (ctx) {
                    CGContextDrawImage(ctx, CGRectMake(0, 0, W, H), cg);
                    long top = -1, bot = -1;
                    for (size_t yy = 0; yy < H; yy++) {
                        BOOL any = NO;
                        for (size_t xx = 0; xx < W; xx++) if (buf[yy * W + xx] > 40) { any = YES; break; }
                        if (any) { if (top < 0) top = (long)yy; bot = (long)yy; }
                    }
                    CGContextRelease(ctx);
                    // 位图第 0 行就是图片顶行
                    if (top >= 0) frac = (((top + bot + 1) / 2.0) - H / 2.0) / (double)H;
                }
                free(buf);
            }
        } @catch (__unused NSException *e) {}
        [cache setObject:@(frac) forKey:img];
    }
    return frac * viewH;
}

// r7：免打扰铃铛不再对齐，直接隐藏（用户要求）。在整个导航栏里找标题右边 0~44pt、和标题同一行、不超过 32pt 的小图。
static void ReuseHideBell(UIView *titleView, UILabel *title) {
    UIView *bar = titleView;
    while (bar && ![bar isKindOfClass:[UINavigationBar class]]) bar = bar.superview;
    if (!bar) bar = titleView.superview ?: titleView;
    CGRect tt = [title convertRect:title.bounds toView:bar];
    CGFloat textMid = CGRectGetMidY(tt);
    NSMutableArray *ls = [NSMutableArray arrayWithArray:titleView.subviews];
    int lg = 0;
    while (ls.count && lg++ < 200) {
        UIView *v = ls.lastObject; [ls removeLastObject];
        [ls addObjectsFromArray:v.subviews];
        if (v.hidden || ![v isKindOfClass:[UILabel class]] || v == title) continue;
        UILabel *l = (UILabel *)v;
        if (!l.text.length || fabs(l.font.pointSize - title.font.pointSize) > 1) continue;
        CGRect lf = [l convertRect:l.bounds toView:bar];
        if (fabs(CGRectGetMidY(lf) - textMid) > 6) continue;
        tt = CGRectUnion(tt, lf);
    }
    NSMutableArray *stack = [NSMutableArray arrayWithArray:bar.subviews];
    int guard = 0;
    while (stack.count && guard++ < 600) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        if (v.hidden || v.alpha < 0.01) continue;
        [stack addObjectsFromArray:v.subviews];
        UIImage *img = nil;
        if ([v isKindOfClass:[UIImageView class]]) img = [(UIImageView *)v image];
        else if ([v isKindOfClass:[UIButton class]]) img = [(UIButton *)v currentImage];
        if (!img) continue;
        CGRect f = [v convertRect:v.bounds toView:bar];
        if (f.size.width <= 0 || f.size.width > 32 || f.size.height > 32) continue;
        if (CGRectGetMinX(f) < CGRectGetMaxX(tt) - 6 || CGRectGetMinX(f) > CGRectGetMaxX(tt) + 44) continue;
        if (CGRectGetMaxY(f) < CGRectGetMinY(tt) || CGRectGetMinY(f) > CGRectGetMaxY(tt)) continue;
        v.hidden = YES;
        ReuseDiagLog([NSString stringWithFormat:@"bell hide %@ frame=%@", NSStringFromClass([v class]), NSStringFromCGRect(f)]);
        break;
    }
}
static void ReuseCenterTitleAux(UIView *titleView) {
    @try {
        NSMutableArray *labels = [NSMutableArray array];
        NSMutableArray *stack = [NSMutableArray arrayWithArray:titleView.subviews];
        while (stack.count) {
            UIView *v = stack.lastObject; [stack removeLastObject];
            if (v.hidden) continue;
            if ([v isKindOfClass:[UILabel class]] && [(UILabel *)v text].length) [labels addObject:v];
            [stack addObjectsFromArray:v.subviews];
        }
        if (!labels.count) return;
        UILabel *title = nil;
        CGFloat maxFont = 0;
        for (UILabel *l in labels) {
            if ([l.text containsString:@"正在输入"]) continue;
            if (l.font.pointSize > maxFont) { maxFont = l.font.pointSize; title = l; }
        }
        if (!title) return;
        // 主标题在标题栏坐标系里的中线
        // 0.0-6 修：对齐「文字本身」的视觉中线，不是 label 框的中线。
        // 单行 label 文字在框里垂直居中：基线 = 框中线 - lineHeight/2 + ascender；
        // 汉字/数字的视觉中心大约在基线上方 capHeight/2 处。
        UIFont *tf = title.font;
        CGFloat baseline = CGRectGetMidY(title.bounds) - tf.lineHeight / 2.0 + tf.ascender;
        CGFloat glyphMid = baseline - tf.capHeight / 2.0;
        CGPoint tc = [titleView convertPoint:CGPointMake(0, glyphMid) fromView:title];
        CGFloat midY = tc.y;
        for (UILabel *l in labels) {
            if (l == title || l.hidden) continue;
            if (l.font.pointSize > maxFont - 1) continue;         // 和主标题一样大的不动（可能是双行标题）
            CGPoint want = [l.superview convertPoint:CGPointMake(0, midY) fromView:titleView];
            if (fabs(l.center.y - want.y) > 0.5) l.center = CGPointMake(l.center.x, want.y);
        }
        ReuseHideBell(titleView, title);
    } @catch (__unused NSException *e) {}
}

%hook MMTitleView
- (void)layoutSubviews {
    %orig;
    ReuseCenterTitleAux(self);
    // 微信有时在 layoutSubviews 之后才摆铃铛，下一轮 runloop 再对一次；用标记防止反复排队。
    static char kTitleCenterPendingKey;
    if (!objc_getAssociatedObject(self, &kTitleCenterPendingKey)) {
        objc_setAssociatedObject(self, &kTitleCenterPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *wself = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIView *sv = wself;
            if (!sv) return;
            ReuseCenterTitleAux(sv);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (wself) objc_setAssociatedObject(wself, &kTitleCenterPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            });
        });
    }
    if (!ReuseHideGroupOrigNameEnabled()) return;
    @try {
        NSMutableArray *labels = [NSMutableArray array];
        NSMutableArray *stack = [NSMutableArray arrayWithObject:self];
        while (stack.count) {
            UIView *v = stack.lastObject; [stack removeLastObject];
            if ([v isKindOfClass:[UILabel class]]) [labels addObject:v];
            [stack addObjectsFromArray:v.subviews];
        }
        CGFloat maxFont = 0;
        for (UILabel *l in labels) maxFont = MAX(maxFont, l.font.pointSize);
        BOOL hid = NO;
        for (UILabel *l in labels) {
            if (l.font.pointSize < maxFont - 1 && l.text.length &&
                ![l.text containsString:@"正在输入"]) { l.hidden = YES; hid = YES; }
        }
        if (hid) {
            CGFloat cy = self.bounds.size.height / 2;
            NSMutableArray *all = [NSMutableArray array];
            NSMutableArray *st = [NSMutableArray arrayWithArray:self.subviews];
            while (st.count) {
                UIView *v = st.lastObject; [st removeLastObject];
                [all addObject:v];
                [st addObjectsFromArray:v.subviews];
            }
            for (UIView *v in all) {
                if (v.hidden || v == self) continue;
                if (v.bounds.size.height <= 0 || v.bounds.size.height > self.bounds.size.height) continue;
                CGPoint c = [v.superview convertPoint:CGPointMake(0, cy) fromView:self];
                if ([v isKindOfClass:[UILabel class]]) {
                    UILabel *l = (UILabel *)v;
                    CGRect f = l.frame;
                    CGFloat baseline = c.y + l.font.ascender - l.font.lineHeight / 2;
                    f.origin.y = baseline - l.font.ascender + (f.size.height - l.font.lineHeight) / 2;
                    l.frame = f;
                } else {
                    CGPoint ctr = v.center;
                    ctr.y = c.y;
                    v.center = ctr;
                }
            }
        }
    } @catch (__unused NSException *e) {}
}
- (void)setSubTitle:(id)subTitle {
    ReuseDiagLog([NSString stringWithFormat:@"MMTitleView setSubTitle=%@", subTitle ?: @"nil"]);
    if (ReuseHideGroupOrigNameEnabled() && [subTitle isKindOfClass:[NSString class]] &&
        [(NSString *)subTitle length] && ![(NSString *)subTitle containsString:@"正在输入"]) {
        %orig(nil);
        return;
    }
    %orig;
}
%end



// ---------- 0.0-7：右边缘左滑返回 ----------
// r26：开关「边缘返回用系统过渡」（默认关）：聊天页 → 微信首页这类普通返回不再用我们自己的 transform 跟手（底栏晚出现修了很多轮）。
// 改为自己的 UIScreenEdgePanGestureRecognizer 子类（ReuseMirrorEdgePan）加上导航 interactivePopGestureRecognizer.delegate 的
// handleNavigationTransition:（_UINavigationInteractiveTransition 的老办法，先 respondsToSelector），由 UIKit 原生的跟手 pop 驱动，底栏也是原生处理；
// 子类的 translationInView: / velocityInView: 把 x 取反，用户原来的手势方向（右边缘往左）对上原生过渡。
// 只在 viewControllers.count > 1、没有过渡在跑时开始，原来的跳过规则（输入栏上的触摸、消息左右滑、面板开着 / 卡片子页）照旧。
// handleNavigationTransition: 拿不到才退回老的 transform 跟手（老代码保留）。
@interface ReuseMirrorEdgePan : UIScreenEdgePanGestureRecognizer
@property (nonatomic, assign) BOOL mirror;
- (CGPoint)reuseRawTranslationInView:(UIView *)v;
- (CGPoint)reuseRawVelocityInView:(UIView *)v;
@end
@implementation ReuseMirrorEdgePan
// 只在手势已经开始后取反（还在识别阶段时系统自己读到的是原始方向，右边缘判定不受影响）
- (CGPoint)translationInView:(UIView *)v { CGPoint p = [super translationInView:v]; if (self.mirror && self.state != UIGestureRecognizerStatePossible) p.x = -p.x; return p; }
- (CGPoint)velocityInView:(UIView *)v { CGPoint p = [super velocityInView:v]; if (self.mirror && self.state != UIGestureRecognizerStatePossible) p.x = -p.x; return p; }
- (CGPoint)reuseRawTranslationInView:(UIView *)v { return [super translationInView:v]; }
- (CGPoint)reuseRawVelocityInView:(UIView *)v { return [super velocityInView:v]; }
@end
static int gReuseEdgeNativeLogN = 0;
static BOOL ReuseEdgeIsNative(UIGestureRecognizer *g) { return [g isKindOfClass:[ReuseMirrorEdgePan class]] && ((ReuseMirrorEdgePan *)g).mirror; }
@interface ReuseEdgeBackHelper : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)onEdge:(UIScreenEdgePanGestureRecognizer *)g;
@end
@implementation ReuseEdgeBackHelper
+ (instancetype)shared { static ReuseEdgeBackHelper *h; static dispatch_once_t o; dispatch_once(&o, ^{ h = [ReuseEdgeBackHelper new]; }); return h; }
static UINavigationController *ReuseNavOfView(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:[UINavigationController class]]) return (UINavigationController *)r;
    return nil;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (!ReuseEdgeBackEnabled()) return NO;
    UINavigationController *nav = ReuseNavOfView(g.view);
    if (!nav || nav.presentedViewController) return NO;   // 上面还盖着弹出页，交给那一层
    if (ReuseSearchNavSubEdge(nav)) return NO;   // r14：卡片子页里右滑 = 回面板
    if (ReuseEdgeIsNative(g)) {   // r26：系统过渡只在能 pop、没有过渡在跑时开始；presented 的单页导航照旧按距离关
        BOOL busy = nav.transitionCoordinator != nil;
        BOOL okN = (nav.viewControllers.count > 1 && !busy) || (nav.viewControllers.count <= 1 && nav.presentingViewController != nil);
        if (gReuseEdgeNativeLogN < 20) { gReuseEdgeNativeLogN++; ReuseDiagLog([NSString stringWithFormat:@"edge back native ok=%d mirrored=1 depth=%lu busy=%d", okN, (unsigned long)nav.viewControllers.count, busy]); }
        return okN;
    }
    BOOL ok = nav.viewControllers.count > 1 || nav.presentingViewController != nil;
    ReuseDiagLog([NSString stringWithFormat:@"edge back begin ok=%d depth=%lu", ok, (unsigned long)nav.viewControllers.count]);
    return ok;
}
// r21：手指落在聊天输入栏（MMInputToolView，含右下角「+」）上时右边缘返回不接这次触摸，「+」长按 / 左滑交给输入栏
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    if (![g isKindOfClass:[UIScreenEdgePanGestureRecognizer class]]) return YES;
    Class tc = NSClassFromString(@"MMInputToolView");
    if (!tc) return YES;
    for (UIView *x = touch.view; x; x = x.superview) {
        if ([x isKindOfClass:tc]) {
            static int nSkip = 0;
            if (nSkip < 5) { nSkip++; ReuseDiagLog(@"edge back skip: touch on input bar"); }
            // r27：输入栏里前 10 次触摸：实际命中的视图（看触摸是落在「+」/ 输入框上，还是被别的视图接走）
            static int nTouch = 0;
            if (nTouch < 10 && touch.phase == UITouchPhaseBegan) {
                nTouch++;
                UIView *tv = touch.view;
                UIWindow *w = tv.window;
                ReuseDiagLog([NSString stringWithFormat:@"input touch view=%@(%p) frame=%@ tool=%p plusMarked=%d", ReuseShortCls(tv), (__bridge void *)tv,
                    w ? NSStringFromCGRect([tv convertRect:tv.bounds toView:w]) : NSStringFromCGRect(tv.frame), (__bridge void *)x, objc_getAssociatedObject(tv, &kReusePlusR21MarkKey) ? 1 : 0]);
            }
            return NO;
        }
    }
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o {
    return [o.view isKindOfClass:[UIScrollView class]] || [o isKindOfClass:[UIPanGestureRecognizer class]];
}
// r6：跟手返回。直接移动真实页面（nav.view，GPU 合成，不再现拍截图），按屏幕圆角裁切；
// 底下垫「上一页」截图（进页面时拍的），带一点视差和变暗；阴影单独一层、固定路径。
// 松手过线：弹簧动画滑走后才无动画 pop；没过线：弹回，导航栈从头到尾没动。
static UIView *gReuseEdgePrev = nil, *gReuseEdgeDim = nil, *gReuseEdgeShadow = nil, *gReuseEdgeBacking = nil;
static CACornerMask gReuseEdgeOldCorners = 0;
// r10 根因：页面本身(nav.view)是用 transform 平移的，但它的父容器(底栏控制器)是按 frame 摆放它的。
// 平移还没复位时一旦触发布局（pop、底栏显隐、r7 起主动 layoutIfNeeded），UIKit 会把平移量折算进 frame，
// transform 复位后页面就停在偏移的位置：回首页整页移出屏幕只剩底栏(空白)，弹回时偏几点露出左侧白边。
// 修法：开始时记下原 frame；结束时先复位 transform 并把 frame 放回原位，再 pop / 布局；之后再校正一次。
static CGRect gReuseEdgeOrigFrame;
static __weak UINavigationController *gReuseEdgeNav = nil;
static BOOL gReuseEdgeLive = NO;
static CGFloat gReuseEdgeOldRadius = 0;
static BOOL gReuseEdgeOldMask = NO;
static CGFloat ReuseDisplayCornerRadius(void) {
    static CGFloat r = -1;
    if (r < 0) {
        r = 44;
        @try { id v = [[UIScreen mainScreen] valueForKey:@"_displayCornerRadius"]; if ([v respondsToSelector:@selector(doubleValue)] && [v doubleValue] > 0) r = [v doubleValue]; } @catch (__unused NSException *e) {}
    }
    return r;
}
static void ReuseEdgeApply(UINavigationController *nav, CGFloat x) {
    CGFloat w = nav.view.bounds.size.width;
    CGFloat p = w > 0 ? MIN(1, MAX(0, -x / w)) : 0;
    nav.view.transform = CGAffineTransformMakeTranslation(x, 0);
    gReuseEdgeShadow.transform = CGAffineTransformMakeTranslation(x, 0);
    gReuseEdgePrev.transform = CGAffineTransformMakeTranslation(w * 0.3 * (1 - p), 0);
    gReuseEdgeDim.alpha = 0.12 * (1 - p);
}
static void ReuseEdgeResetFrame(UINavigationController *nav) {
    if (!nav.view) return;
    nav.view.transform = CGAffineTransformIdentity;
    UIView *sup = nav.view.superview;
    CGRect want = CGRectIsEmpty(gReuseEdgeOrigFrame) ? (sup ? sup.bounds : nav.view.frame) : gReuseEdgeOrigFrame;
    if (!CGRectEqualToRect(nav.view.frame, want)) {
        ReuseDiagLog([NSString stringWithFormat:@"edge back fix frame %@ -> %@", NSStringFromCGRect(nav.view.frame), NSStringFromCGRect(want)]);
        nav.view.frame = want;
    }
}
static void ReuseEdgeCleanup(UINavigationController *nav) {
    if (nav) {
        ReuseEdgeResetFrame(nav);
        nav.view.layer.cornerRadius = gReuseEdgeOldRadius;
        nav.view.layer.masksToBounds = gReuseEdgeOldMask;
        nav.view.layer.maskedCorners = gReuseEdgeOldCorners;
    }
    [gReuseEdgeBacking removeFromSuperview]; gReuseEdgeBacking = nil;
    [gReuseEdgeShadow removeFromSuperview]; gReuseEdgeShadow = nil;
    [gReuseEdgeDim removeFromSuperview]; gReuseEdgeDim = nil;
    if (gReuseEdgePrev) { [gReuseEdgePrev removeFromSuperview]; gReuseEdgePrev.transform = CGAffineTransformIdentity; }
    gReuseEdgePrev = nil;
    gReuseEdgeLive = NO;
}
- (void)onEdge:(UIScreenEdgePanGestureRecognizer *)g {
    UIGestureRecognizerState st = g.state;
    UIView *ref = g.view.window ?: g.view;   // 页面本身在动，手指位移按窗口坐标算
    BOOL native = ReuseEdgeIsNative(g);
    CGFloat tx = native ? [(ReuseMirrorEdgePan *)g reuseRawTranslationInView:ref].x : [g translationInView:ref].x;   // r26：系统过渡时自己读原始方向
    CGFloat vx = native ? [(ReuseMirrorEdgePan *)g reuseRawVelocityInView:ref].x : [g velocityInView:ref].x;
    if (native) {
        // r26：跟手、提交 / 取消、底栏全交给 UIKit（handleNavigationTransition:）。这里只管轻震、日志，以及 presented 单页导航的按距离关闭
        UINavigationController *nn = ReuseNavOfView(g.view);
        if (st == UIGestureRecognizerStateBegan) {
            UIImpactFeedbackGenerator *fb = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [fb impactOccurred];
            ReuseDiagLog([NSString stringWithFormat:@"edge back native begin depth=%lu mirrored=1", (unsigned long)nn.viewControllers.count]);
            return;
        }
        if (st != UIGestureRecognizerStateEnded && st != UIGestureRecognizerStateCancelled && st != UIGestureRecognizerStateFailed) return;
        CGFloat w0 = ref.bounds.size.width > 0 ? ref.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
        BOOL commitN = st == UIGestureRecognizerStateEnded && (MAX(0, -tx) / w0 > 0.25 || vx < -300) && vx < 300;
        ReuseDiagLog([NSString stringWithFormat:@"edge back native end commit=%d p=%.2f v=%.0f", commitN, MAX(0, -tx) / w0, vx]);
        if (commitN && nn && nn.viewControllers.count <= 1 && nn.presentingViewController) { ReuseDiagLog(@"edge back dismiss"); [nn dismissViewControllerAnimated:YES completion:nil]; }
        return;
    }
    if (st == UIGestureRecognizerStateBegan) {
        UIImpactFeedbackGenerator *fb = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [fb impactOccurred];
        if (gReuseEdgeLive) ReuseEdgeCleanup(gReuseEdgeNav);
        UINavigationController *nav = ReuseNavOfView(g.view);
        gReuseEdgeNav = nav;
        if (!nav || nav.viewControllers.count < 2) return;   // 弹出页：松手时按距离关闭
        UIView *prev = objc_getAssociatedObject(nav.topViewController, &kReuseEdgePrevSnapKey);
        UIView *host = nav.view.superview;
        if (!prev || !host) { ReuseDiagLog(@"edge back no snapshot, fallback"); return; }
        nav.view.transform = CGAffineTransformIdentity;
        CGRect fr = nav.view.frame;
        if (nav.view.superview && fabs(fr.origin.x) > 0.5 && CGSizeEqualToSize(fr.size, nav.view.superview.bounds.size)) fr.origin = CGPointZero;   // 之前残留的偏移顺手修掉
        nav.view.frame = fr;
        gReuseEdgeOrigFrame = fr;
        CGFloat R = ReuseDisplayCornerRadius();
        [prev removeFromSuperview];
        prev.transform = CGAffineTransformIdentity;
        prev.frame = fr;
        // r9：上一页下面垫一层深色底，任何缝隙都不会露出白色
        UIView *bk = [[UIView alloc] initWithFrame:fr];
        bk.backgroundColor = [UIColor blackColor];
        bk.userInteractionEnabled = NO;
        [host insertSubview:bk belowSubview:nav.view];
        gReuseEdgeBacking = bk;
        [host insertSubview:prev belowSubview:nav.view];
        // r17：上一页要显示底栏：把底栏静态图垫在截图上（截图里的底栏可能是空的/半透明的）
        [[prev viewWithTag:9466] removeFromSuperview];
        UITabBarController *utbc = nav.tabBarController;
        UIViewController *dest = nav.viewControllers.count >= 2 ? nav.viewControllers[nav.viewControllers.count - 2] : nil;
        if (utbc && dest && !dest.hidesBottomBarWhenPushed) {
            UIImageView *pushed = objc_getAssociatedObject(nav.topViewController, &kReuseEdgeTabSnapKey);
            UIImageView *uv = pushed.image ? [[UIImageView alloc] initWithImage:pushed.image] : ReuseEdgeTabCachedView();
            NSString *src = pushed.image ? @"push" : (uv ? @"cache" : @"none");
            if (uv) {
                CGRect wr = pushed.image ? pushed.frame : gReuseTabSnapFrame;
                uv.frame = [prev convertRect:wr fromView:nil];
                uv.tag = 9466;
                uv.userInteractionEnabled = NO;
                [prev addSubview:uv];
            }
            ReuseDiagLog([NSString stringWithFormat:@"edge tab snap src=%@ underlay", src]);
        }
        UIView *dim = [[UIView alloc] initWithFrame:prev.bounds];
        dim.backgroundColor = [UIColor blackColor];
        dim.userInteractionEnabled = NO;
        [prev addSubview:dim];
        UIView *sh = [[UIView alloc] initWithFrame:fr];
        sh.userInteractionEnabled = NO;
        sh.backgroundColor = [UIColor clearColor];
        sh.layer.shadowColor = [UIColor blackColor].CGColor;
        sh.layer.shadowOpacity = 0.22;
        sh.layer.shadowRadius = 12;
        sh.layer.shadowOffset = CGSizeZero;
        sh.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:sh.bounds cornerRadius:R].CGPath;
        sh.layer.shouldRasterize = YES;
        sh.layer.rasterizationScale = [UIScreen mainScreen].scale;
        [host insertSubview:sh belowSubview:nav.view];
        gReuseEdgeOldRadius = nav.view.layer.cornerRadius;
        gReuseEdgeOldMask = nav.view.layer.masksToBounds;
        gReuseEdgeOldCorners = nav.view.layer.maskedCorners;
        nav.view.layer.cornerRadius = R;
        nav.view.layer.maskedCorners = kCALayerMaxXMinYCorner | kCALayerMaxXMaxYCorner;   // r9：只圆右边（滑出去那侧），左边直角，不再露白缝
        nav.view.layer.cornerCurve = kCACornerCurveContinuous;
        nav.view.layer.masksToBounds = YES;
        gReuseEdgePrev = prev; gReuseEdgeDim = dim; gReuseEdgeShadow = sh;
        gReuseEdgeLive = YES;
        ReuseEdgeApply(nav, MIN(0, tx));
        ReuseDiagLog(@"edge back interactive begin");
        return;
    }
    UINavigationController *nav = gReuseEdgeNav;
    if (st == UIGestureRecognizerStateChanged) {
        if (gReuseEdgeLive && nav) ReuseEdgeApply(nav, MIN(0, tx));
        return;
    }
    if (st != UIGestureRecognizerStateEnded && st != UIGestureRecognizerStateCancelled && st != UIGestureRecognizerStateFailed) return;
    CGFloat w = nav.view.bounds.size.width > 0 ? nav.view.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
    CGFloat progress = MAX(0, -tx) / w;
    BOOL commit = st == UIGestureRecognizerStateEnded && (progress > 0.25 || vx < -300) && vx < 300;
    if (!gReuseEdgeLive || !nav) {   // 弹出页 / 没截到图：按旧方式，过线就关
        if (commit && nav) {
            if (nav.viewControllers.count > 1) { ReuseDiagLog(@"edge back pop"); [nav popViewControllerAnimated:YES]; }
            else if (nav.presentingViewController) { ReuseDiagLog(@"edge back dismiss"); [nav dismissViewControllerAnimated:YES completion:nil]; }
        }
        return;
    }
    CGFloat cur = MIN(0, tx);
    CGFloat target = commit ? -(w + 24) : 0;
    CGFloat dist = target - cur;
    CGFloat v0 = fabs(dist) > 1 ? MAX(0, vx / dist) : 0;   // 接上手指速度（同方向才有）
    ReuseDiagLog([NSString stringWithFormat:@"edge back %@ p=%.2f v=%.0f", commit ? @"commit" : @"cancel", progress, vx]);
    void (^anim)(void) = ^{ ReuseEdgeApply(nav, target); };
    void (^fin)(BOOL) = ^(__unused BOOL f) {
        UIImageView *tabOv = commit ? objc_getAssociatedObject(nav.topViewController, &kReuseEdgeTabSnapKey) : nil;
        if (commit && !tabOv) tabOv = ReuseEdgeTabCachedView();   // r17：push 时没拍到就用全局缓存
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        ReuseEdgeResetFrame(nav);   // r10：先复位，再 pop / 布局（同一帧提交，看不到闪回）
        if (commit && nav.viewControllers.count > 1) [nav popViewControllerAnimated:NO];
        UITabBarController *tbc = nav.tabBarController;
        if (commit && tbc && !nav.topViewController.hidesBottomBarWhenPushed) {
            // r7：底栏同一帧直接显示，去掉系统的延迟/淡入
            tbc.tabBar.hidden = NO;
            tbc.tabBar.alpha = 1;
            tbc.tabBar.transform = CGAffineTransformIdentity;
            [tbc.view setNeedsLayout];
            [tbc.view layoutIfNeeded];
            [tbc.tabBar.layer removeAllAnimations];
            for (UIView *sv in tbc.tabBar.subviews) [sv.layer removeAllAnimations];
        }
        UIWindow *ow = nav.view.window;
        if (tabOv && tbc && ow && !nav.topViewController.hidesBottomBarWhenPushed) {
            [tabOv removeFromSuperview];
            tabOv.alpha = 1;
            tabOv.userInteractionEnabled = NO;
            [ow addSubview:tabOv];
        } else tabOv = nil;
        ReuseEdgeCleanup(nav);
        [CATransaction commit];
        if (tabOv) { objc_setAssociatedObject(tabOv, &kReuseEdgeTabOvStartKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); ReuseEdgeTabOverlayWatch(tabOv, tbc, 30, 2); }
        dispatch_async(dispatch_get_main_queue(), ^{ if (!gReuseEdgeLive) { ReuseEdgeResetFrame(nav); gReuseEdgeOrigFrame = CGRectZero; } });
        if (commit && tbc) dispatch_async(dispatch_get_main_queue(), ^{
            [tbc.tabBar.layer removeAllAnimations];
            if (!nav.topViewController.hidesBottomBarWhenPushed) { tbc.tabBar.hidden = NO; tbc.tabBar.alpha = 1; }
        });
    };
    if (commit) {
        // 滑走：弹簧接上手指速度（终点在屏幕外，弹过头也看不见）
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:1.0 initialSpringVelocity:MIN(v0, 20)
                            options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:anim completion:fin];
    } else {
        // r8：弹回不带速度、不用弹簧，保证不越过原位（之前弹过头，左边露出一条白边）
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:anim completion:^(BOOL f) {
                fin(f);
        }];
    }
}
@end

// 0.0-7 r2：装在每个导航控制器的 view 上（窗口上会被微信自己的滑动手势抢走）；
// 微信 view 上已有的拖动手势都要等它先判定失败，右边缘始终优先。
static char kReuseEdgeBackNavKey;
static void ReuseInstallEdgeBackOnNav(UINavigationController *nav) {
    if (!nav.isViewLoaded) return;
    UIView *v = nav.view;
    UIScreenEdgePanGestureRecognizer *g = objc_getAssociatedObject(nav, &kReuseEdgeBackNavKey);
    // r26：系统过渡开关和现在装的不一致：换掉（开关改了以后，导航下次出现时生效）
    BOOL wantNative = ReuseEdgeBackNativeEnabled();
    if (g && ReuseEdgeIsNative(g) != wantNative) {
        [g.view removeGestureRecognizer:g];
        objc_setAssociatedObject(nav, &kReuseEdgeBackNavKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        g = nil;
    }
    if (!g) {
        id nativeTarget = nil;
        SEL hs = NSSelectorFromString(@"handleNavigationTransition:");
        if (wantNative) {
            // 先从系统返回手势自己的 targets 里取（微信可能换掉了它的 delegate），再看 delegate
            UIGestureRecognizer *ip = nav.interactivePopGestureRecognizer;
            @try {
                NSArray *ts = [ip valueForKey:@"targets"];
                for (id t in ts) {
                    id tg = nil;
                    @try { tg = [t valueForKey:@"target"]; } @catch (__unused NSException *e2) { tg = nil; }
                    if (tg && [tg respondsToSelector:hs]) { nativeTarget = tg; break; }
                }
            } @catch (__unused NSException *e) { nativeTarget = nil; }
            id d = ip.delegate;
            if (!nativeTarget && d && [d respondsToSelector:hs]) nativeTarget = d;
        }
        if (nativeTarget) {
            ReuseMirrorEdgePan *mg = [[ReuseMirrorEdgePan alloc] initWithTarget:[ReuseEdgeBackHelper shared] action:@selector(onEdge:)];
            mg.mirror = YES;
            [mg addTarget:nativeTarget action:hs];
            g = mg;
        } else {
            g = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:[ReuseEdgeBackHelper shared] action:@selector(onEdge:)];
            if (wantNative) ReuseDiagLog([NSString stringWithFormat:@"edge back native unavailable (no handleNavigationTransition:) %@ -> old path", NSStringFromClass([nav class])]);
        }
        g.edges = UIRectEdgeRight;
        g.delegate = [ReuseEdgeBackHelper shared];
        [v addGestureRecognizer:g];
        objc_setAssociatedObject(nav, &kReuseEdgeBackNavKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ReuseDiagLog([NSString stringWithFormat:@"edge back install %@ native=%d", NSStringFromClass([nav class]), nativeTarget != nil]);
    }
    for (UIGestureRecognizer *o in v.gestureRecognizers) {
        if (o == g || ![o isKindOfClass:[UIPanGestureRecognizer class]]) continue;
        [o requireGestureRecognizerToFail:g];
    }
    if (nav.interactivePopGestureRecognizer && nav.interactivePopGestureRecognizer != (UIGestureRecognizer *)g)
        [nav.interactivePopGestureRecognizer requireGestureRecognizerToFail:g];
}

%hook UINavigationController
- (void)viewDidLoad {
    %orig;
    @try { ReuseInstallEdgeBackOnNav(self); } @catch (__unused NSException *e) {}
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { ReuseInstallEdgeBackOnNav(self); } @catch (__unused NSException *e) {}
}
%end

// ---------- 0.0-7：移除分割线 ----------
// 只隐藏「纯」UIView / UIImageView：厚度 ≤ 1pt、没有子视图、够长（横线 ≥ 40pt，竖线 ≥ 12pt）。
static void ReuseHideHairlinesIn(UIView *root, int depth) {
    if (!root || depth < 0) return;
    for (UIView *v in root.subviews) {
        Class c = [v class];
        if ((c == [UIView class] || c == [UIImageView class]) && v.subviews.count == 0 && !v.hidden) {
            CGSize sz = v.bounds.size;
            BOOL hLine = sz.height > 0 && sz.height <= 1.0 && sz.width >= 40;
            BOOL vLine = sz.width > 0 && sz.width <= 1.0 && sz.height >= 12;
            if (c == [UIImageView class] && [(UIImageView *)v image] && !hLine && !vLine) continue;
            if (hLine || vLine) {
                v.hidden = YES;
                static char kHid; objc_setAssociatedObject(v, &kHid, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                continue;
            }
        }
        ReuseHideHairlinesIn(v, depth - 1);
    }
}

// ---------- r24：主面板搜索结果列表在显示时同步排成玻璃行 ----------
// 原来只有 ReuseSearchSheetKeep 每 0.25 秒一遍：行先以微信的白底出现，过一会儿才变玻璃；滚动 / 加载更多时新行和表格闪白。
// 改为：单元格进窗口 / 布局 / 重用时、表格 reloadData / insertRows / endUpdates / performBatchUpdates 之后马上做（同一个 ReuseSearchRowsTableCell），
// 表格和单元格的 setBackgroundColor: 在主面板里一律写透明。0.25 秒那一遍留着兜底（日志 search result late restyle n=）。
static char kReuseResTblKey, kReuseResPendKey, kReuseResDoneKey;
static BOOL gReuseResBusy = NO;
static NSMutableDictionary *gReuseResCounts = nil;
static BOOL gReuseResFlushQueued = NO;
static int gReuseResLogN = 0;
static UITableView *ReuseCellTable(UIView *cl) {
    int n = 0;
    for (UIView *x = cl.superview; x && n < 4; x = x.superview, n++) if ([x isKindOfClass:[UITableView class]]) return (UITableView *)x;
    return nil;
}
static BOOL ReuseSearchResultTable(UITableView *tv) {
    UIViewController *svc = gReuseSearchSheetVC;
    if (!svc || !tv || !svc.isViewLoaded) return NO;
    UIView *sv = svc.view;
    if (!sv.window || ![tv isDescendantOfView:sv]) return NO;
    if (!ReuseSearchPanelEnabled()) return NO;
    NSNumber *c = objc_getAssociatedObject(tv, &kReuseResTblKey);
    if (!c) {
        BOOL ok = YES;   // 选成员页（RoomContactSelectViewController）不碰
        for (UIResponder *r = tv.nextResponder; r; r = r.nextResponder) {
            if (![r isKindOfClass:[UIViewController class]]) continue;
            if ([NSStringFromClass([r class]) containsString:@"RoomContactSelect"]) ok = NO;
            break;
        }
        c = @(ok);
        objc_setAssociatedObject(tv, &kReuseResTblKey, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return c.boolValue;
}
static void ReuseSearchResultCount(NSString *via, int n) {
    if (n <= 0 || gReuseResLogN >= 60) return;
    if (!gReuseResCounts) gReuseResCounts = [NSMutableDictionary dictionary];
    gReuseResCounts[via] = @([gReuseResCounts[via] intValue] + n);
    if (gReuseResFlushQueued) return;
    gReuseResFlushQueued = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        gReuseResFlushQueued = NO;
        NSDictionary *d = [gReuseResCounts copy];
        [gReuseResCounts removeAllObjects];
        for (NSString *k in d) if (gReuseResLogN < 60) { gReuseResLogN++; ReuseDiagLog([NSString stringWithFormat:@"search result cell styled via=%@ n=%@", k, d[k]]); }
    });
}
// 一行：底色透明 + 行玻璃（新垫上返回 1）。light = 表格滚动时每帧的那次：同尺寸做过的行只看底色，不再走格子 / 缩进
static int ReuseSearchResultStyleCell(UITableViewCell *cl, UITableView *tv, BOOL light) {
    if (gReuseResBusy || !cl || !tv) return 0;
    UIView *root = gReuseSearchSheetVC.view;
    if (!root) return 0;
    gReuseResBusy = YES;
    int n = 0;
    @try {
        if (ReuseColorVisible(cl.backgroundColor)) cl.backgroundColor = [UIColor clearColor];
        if (ReuseColorVisible(cl.contentView.backgroundColor)) cl.contentView.backgroundColor = [UIColor clearColor];
        if (cl.backgroundView && cl.backgroundView.tag != 9440) cl.backgroundView = nil;
        NSValue *done = objc_getAssociatedObject(cl, &kReuseResDoneKey);
        if (light && done && CGSizeEqualToSize(done.CGSizeValue, cl.bounds.size)) { gReuseResBusy = NO; return 0; }
        CGFloat W = root.bounds.size.width;
        NSArray *vis = tv.visibleCells;
        if (![vis containsObject:cl]) vis = [vis arrayByAddingObject:cl];
        NSArray *ref = ReuseSearchGridRef(tv, vis, W);
        n = ReuseSearchRowsTableCell(cl, ref, W, root);
        objc_setAssociatedObject(cl, &kReuseResDoneKey, [NSValue valueWithCGSize:cl.bounds.size], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *e) {
    } @finally { gReuseResBusy = NO; }
    return n;
}
// 表格：底色透明、backgroundView 去掉、到主面板根视图之间的整宽容器底色透明；via 不为空就把看得见的行都做一遍
static void ReuseSearchResultTableKeep(UITableView *tv, NSString *via) {
    UIView *root = gReuseSearchSheetVC.view;
    if (!root) return;
    if (ReuseColorVisible(tv.backgroundColor)) tv.backgroundColor = [UIColor clearColor];
    if (tv.backgroundView) tv.backgroundView = nil;
    CGFloat W = root.bounds.size.width;
    int lv = 0;
    for (UIView *x = tv.superview; x && x != root && lv < 12; x = x.superview, lv++) {
        if (x.bounds.size.width >= W * 0.6 && x.bounds.size.height >= 16 && ReuseColorVisible(x.backgroundColor)) x.backgroundColor = [UIColor clearColor];
    }
    if (!via) return;
    int n = 0;
    BOOL light = [via isEqualToString:@"willDisplay"];
    for (UITableViewCell *cl in tv.visibleCells) n += ReuseSearchResultStyleCell(cl, tv, light);
    ReuseSearchResultCount(via, n);
}
static void ReuseSearchResultCellHook(UITableViewCell *cl, NSString *via) {
    if (gReuseSearchSheetVC) {
        UITableView *tv = ReuseCellTable(cl);
        if (tv && ReuseSearchResultTable(tv)) { ReuseSearchResultCount(via, ReuseSearchResultStyleCell(cl, tv, NO)); return; }
    }
    if (gReuseSearchNavSub) {   // 套进卡片的聊天页：行底色 / 行玻璃马上清
        ReuseSearchCardHost *h = ReuseSearchEmbedChatHostFor(cl);
        if (h) [h chatCellClear:cl];
    }
}

// ================= r26：聊天页「N条新消息」/「有人@我」等跳转胶囊 → 液态玻璃（开关「新消息提示玻璃」，默认关）=================
// 文字（UILabel setText / setAttributedText，UIButton setTitle）含「条新消息」「有人@我」「@了你」「@我」、且不在消息列表（滚动视图 / 单元格）里时，找它所在的胶囊（自己是按钮就是它，
// 否则往上 ≤3 层、高 22–56、宽 ≤ 280 的视图；要在 BaseMsgContentViewController 里）：微信的底图 / 底色去掉（记下来，关掉开关时放回），
// 胶囊里面最底下垫一层玻璃（tag 9477，iOS 26 UIGlassEffect，以前 UIBlurEffect，圆角 = 高/2，跟着胶囊尺寸），文字 / 图标（绿色）和点按动作不动。
// 第一次进聊天页 1.5 秒后记一次候选（类名含 Unread/NewMsg/Tips/Jump/Remind/At 的视图）。
static BOOL gReusePillOn = NO;
static CFTimeInterval gReusePillAt = 0;
static BOOL ReuseNewMsgPillGlassOn(void) {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - gReusePillAt > 1.0) { gReusePillAt = now; gReusePillOn = ReuseNewMsgPillGlassEnabled(); }
    return gReusePillOn;
}
static BOOL ReusePillText(NSString *t) {
    if (t.length == 0 || t.length > 24) return NO;
    return [t containsString:@"条新消息"] || [t containsString:@"有人@我"] || [t containsString:@"@了你"] || [t containsString:@"@我"];
}
static char kReusePillSavedKey;
static int gReusePillLogN = 0;
static UIViewController *ReusePillChatVC(UIView *v) {
    Class bc = NSClassFromString(@"BaseMsgContentViewController");
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:[UIViewController class]]) { if (bc && [r isKindOfClass:bc]) return (UIViewController *)r; }
    return nil;
}
static UIView *ReusePillHost(UIView *textView) {
    Class itc = NSClassFromString(@"MMInputToolView");
    for (UIView *y = textView; y; y = y.superview) {
        if ([y isKindOfClass:[UIScrollView class]] || [y isKindOfClass:[UITableViewCell class]]) return nil;   // 消息列表里的（「以下为新消息」分隔条、气泡）不算
        if (itc && [y isKindOfClass:itc]) return nil;   // r27：输入栏里的一律不碰
    }
    if ([textView isKindOfClass:[UIButton class]]) {
        CGSize z = textView.bounds.size;
        if (z.height >= 22 && z.height <= 56 && z.width <= 280) return textView;
    }
    UIView *x = textView.superview;
    for (int i = 0; x && i < 3; i++, x = x.superview) {
        CGSize z = x.bounds.size;
        if ([x isKindOfClass:[UITableViewCell class]] || [x isKindOfClass:[UIScrollView class]]) return nil;   // 消息气泡里的文字不算
        if (z.height >= 22 && z.height <= 56 && z.width >= 40 && z.width <= 280) return x;
    }
    return nil;
}
static void ReusePillRestore(UIView *pill) {
    NSDictionary *sv = objc_getAssociatedObject(pill, &kReusePillSavedKey);
    if (!sv) return;
    for (UIView *g in [pill.subviews copy]) if (g.tag == 9477) [g removeFromSuperview];
    id c = sv[@"c"]; pill.backgroundColor = [c isKindOfClass:[UIColor class]] ? c : nil;
    id im = sv[@"img"];
    if ([pill isKindOfClass:[UIButton class]] && [im isKindOfClass:[UIImage class]]) [(UIButton *)pill setBackgroundImage:im forState:UIControlStateNormal];
    for (UIView *h in sv[@"hid"] ?: @[]) h.hidden = NO;
    objc_setAssociatedObject(pill, &kReusePillSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void ReusePillStyle(UIView *textView) {
    if (!textView.window) return;
    UIView *pill = ReusePillHost(textView);
    if (!pill || !ReusePillChatVC(pill)) return;
    if (!ReuseNewMsgPillGlassOn()) { ReusePillRestore(pill); return; }
    NSMutableDictionary *saved = objc_getAssociatedObject(pill, &kReusePillSavedKey);
    if (!saved) {
        saved = [NSMutableDictionary dictionary];
        saved[@"c"] = pill.backgroundColor ?: [NSNull null];
        if ([pill isKindOfClass:[UIButton class]]) { UIImage *im = [(UIButton *)pill backgroundImageForState:UIControlStateNormal]; if (im) saved[@"img"] = im; }
        saved[@"hid"] = [NSMutableArray array];
        objc_setAssociatedObject(pill, &kReusePillSavedKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGSize z = pill.bounds.size;
    // 微信的底：底色、按钮底图、和胶囊差不多大的底图（没有子视图的 UIImageView）
    if (ReuseColorVisible(pill.backgroundColor)) pill.backgroundColor = [UIColor clearColor];
    if (pill.layer.backgroundColor) pill.layer.backgroundColor = NULL;
    if ([pill isKindOfClass:[UIButton class]] && [(UIButton *)pill backgroundImageForState:UIControlStateNormal]) [(UIButton *)pill setBackgroundImage:nil forState:UIControlStateNormal];
    for (UIView *c in pill.subviews) {
        if (c.tag == 9477 || ![c isKindOfClass:[UIImageView class]] || c.subviews.count || c.hidden) continue;
        if (c.bounds.size.width >= z.width * 0.8 && c.bounds.size.height >= z.height * 0.7 && ((UIImageView *)c).image) {
            if ([pill isKindOfClass:[UIButton class]] && c == ((UIButton *)pill).imageView) continue;
            c.hidden = YES; [saved[@"hid"] addObject:c];
        }
    }
    UIVisualEffectView *gv = nil;
    for (UIView *c in pill.subviews) if (c.tag == 9477 && [c isKindOfClass:[UIVisualEffectView class]]) gv = (UIVisualEffectView *)c;
    BOOL created = NO;
    if (!gv) {
        UIVisualEffect *g = ReuseLiquidGlassEffect() ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        gv = [[UIVisualEffectView alloc] initWithEffect:g];
        gv.tag = 9477; gv.userInteractionEnabled = NO; gv.clipsToBounds = YES;
        gv.layer.cornerCurve = kCACornerCurveContinuous;
        gv.layer.borderWidth = 0.5;
        gv.layer.borderColor = ReuseSearchTileBorder().CGColor;
        gv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [pill insertSubview:gv atIndex:0];
        created = YES;
    } else if (pill.subviews.firstObject != gv) [pill sendSubviewToBack:gv];
    ReuseSetFrameIfNeeded(gv, pill.bounds);
    CGFloat r = z.height / 2.0;
    if (fabs(gv.layer.cornerRadius - r) > 0.1) gv.layer.cornerRadius = r;
    if (fabs(pill.layer.cornerRadius - r) > 0.1 && pill.layer.cornerRadius > 0) pill.layer.cornerRadius = r;
    if (created && gReusePillLogN < 12) {
        gReusePillLogN++;
        UIWindow *w = pill.window;
        ReuseDiagLog([NSString stringWithFormat:@"chat new msg pill glass cls=%@ frame=%@ text=%@", NSStringFromClass(object_getClass(pill)), w ? NSStringFromCGRect([pill convertRect:pill.bounds toView:w]) : NSStringFromCGRect(pill.frame),
            [textView isKindOfClass:[UILabel class]] ? ((UILabel *)textView).text : ([textView isKindOfClass:[UIButton class]] ? [(UIButton *)textView titleForState:UIControlStateNormal] : @"?")]);
    }
}
static void ReusePillSoon(UIView *textView) {
    __weak UIView *wt = textView;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { ReusePillStyle(wt); } @catch (__unused NSException *e) {} });
}
static NSMutableSet *gReusePillCandLogged = nil;
static void ReusePillCandLog(UIViewController *vc) {
    if (!vc.isViewLoaded || !ReuseNewMsgPillGlassOn()) return;
    if (!gReusePillCandLogged) gReusePillCandLogged = [NSMutableSet set];
    NSString *k = [NSString stringWithFormat:@"%p", (__bridge void *)vc];
    if ([gReusePillCandLogged containsObject:k] || gReusePillCandLogged.count > 20) return;
    [gReusePillCandLogged addObject:k];
    NSMutableString *ms = [NSMutableString stringWithString:@"chat new msg pill cands"];
    NSMutableArray *q = [NSMutableArray arrayWithObject:@[vc.view, @0]];
    NSUInteger qi = 0, n = 0;
    while (qi < q.count && qi < 1500 && n < 12) {
        NSArray *e = q[qi++];
        UIView *x = e[0]; int d = [e[1] intValue];
        NSString *cn = NSStringFromClass(object_getClass(x));
        BOOL hit = NO;
        for (NSString *kw in @[@"Unread", @"NewMsg", @"Tips", @"Jump", @"Remind"]) if ([cn containsString:kw]) hit = YES;
        if (!hit && [cn containsString:@"At"] && ![cn containsString:@"Attach"] && ![cn containsString:@"Attribut"]) hit = YES;
        if (hit) { n++; [ms appendFormat:@" | %@%@ h=%d", cn, NSStringFromCGRect(x.frame), x.hidden ? 1 : 0]; }
        if (d >= 8 || [x isKindOfClass:[UITableView class]] || [x isKindOfClass:[UICollectionView class]]) continue;
        for (UIView *c in x.subviews) [q addObject:@[c, @(d + 1)]];
    }
    if (n == 0) [ms appendString:@" none"];
    ReuseDiagLog(ms.length > 300 ? [ms substringToIndex:300] : ms);   // r27：≤300 字
}

%hook UILabel
- (void)setText:(NSString *)text {
    %orig;
    if (ReusePillText(text) && ReuseNewMsgPillGlassOn()) ReusePillSoon(self);
}
- (void)setAttributedText:(NSAttributedString *)t {
    %orig;
    if (ReusePillText(t.string) && ReuseNewMsgPillGlassOn()) ReusePillSoon(self);
}
%end
%hook UIButton
- (void)setTitle:(NSString *)title forState:(UIControlState)state {
    %orig;
    if (ReusePillText(title) && ReuseNewMsgPillGlassOn()) ReusePillSoon(self);
}
- (void)layoutSubviews {
    %orig;
    // 胶囊按钮重排（尺寸变了）时玻璃跟着
    if (objc_getAssociatedObject(self, &kReusePillSavedKey)) {
        for (UIView *g in self.subviews) if (g.tag == 9477) { ReuseSetFrameIfNeeded(g, self.bounds); g.layer.cornerRadius = self.bounds.size.height / 2.0; }
    }
}
%end


%hook UITableView
- (void)setSeparatorStyle:(UITableViewCellSeparatorStyle)style {
    %orig(ReuseNoSeparatorEnabled() ? UITableViewCellSeparatorStyleNone : style);
}
- (void)layoutSubviews {
    %orig;
    if (ReuseNoSeparatorEnabled() && self.separatorStyle != UITableViewCellSeparatorStyleNone) self.separatorStyle = UITableViewCellSeparatorStyleNone;
    // r24：主面板结果列表：每次布局（新行就是这时加进来的）马上做
    if (gReuseSearchSheetVC && ReuseSearchResultTable(self)) {
        @try {
            BOOL pend = [objc_getAssociatedObject(self, &kReuseResPendKey) boolValue];
            if (pend) objc_setAssociatedObject(self, &kReuseResPendKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ReuseSearchResultTableKeep(self, pend ? @"reload" : @"willDisplay");
        } @catch (__unused NSException *e) {}
    }
}
- (void)setBackgroundColor:(UIColor *)c {
    if (gReuseSearchSheetVC && ReuseSearchResultTable(self)) { %orig([UIColor clearColor]); return; }   // r24
    %orig;
}
- (void)reloadData {
    %orig;
    if (gReuseSearchSheetVC && ReuseSearchResultTable(self)) {   // r24：新单元格要到下一次布局才有，记下来
        objc_setAssociatedObject(self, &kReuseResPendKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { ReuseSearchResultTableKeep(self, nil); } @catch (__unused NSException *e) {}
    }
}
- (void)insertRowsAtIndexPaths:(NSArray *)ips withRowAnimation:(UITableViewRowAnimation)a {
    %orig;
    if (gReuseSearchSheetVC && ReuseSearchResultTable(self)) {
        objc_setAssociatedObject(self, &kReuseResPendKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { ReuseSearchResultTableKeep(self, @"reload"); } @catch (__unused NSException *e) {}
    }
}
- (void)endUpdates {
    %orig;
    if (gReuseSearchSheetVC && ReuseSearchResultTable(self)) {
        objc_setAssociatedObject(self, &kReuseResPendKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { ReuseSearchResultTableKeep(self, @"reload"); } @catch (__unused NSException *e) {}
    }
}
- (void)performBatchUpdates:(void (^)(void))updates completion:(void (^)(BOOL))completion {
    %orig;
    if (gReuseSearchSheetVC && ReuseSearchResultTable(self)) {
        objc_setAssociatedObject(self, &kReuseResPendKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { ReuseSearchResultTableKeep(self, @"reload"); } @catch (__unused NSException *e) {}
    }
}
%end

%hook UITableViewCell
- (void)layoutSubviews {
    %orig;
    if (ReuseNoSeparatorEnabled()) { @try { ReuseHideHairlinesIn(self, 3); } @catch (__unused NSException *e) {} }
    if (gReuseSearchSheetVC || gReuseSearchNavSub) { @try { ReuseSearchResultCellHook(self, @"willDisplay"); } @catch (__unused NSException *e) {} }   // r24
}
- (void)didMoveToWindow {
    %orig;
    if (self.window && (gReuseSearchSheetVC || gReuseSearchNavSub)) { @try { ReuseSearchResultCellHook(self, @"willDisplay"); } @catch (__unused NSException *e) {} }   // r24
}
- (void)prepareForReuse {
    %orig;
    if (gReuseSearchSheetVC || gReuseSearchNavSub) { @try { ReuseSearchResultCellHook(self, @"reuse"); } @catch (__unused NSException *e) {} }   // r24
}
- (void)setBackgroundColor:(UIColor *)c {
    if (gReuseSearchSheetVC) {   // r24：主面板结果行一律透明（微信 cellForRow 里设的白底不出现）
        UITableView *tv = ReuseCellTable(self);
        if (tv && ReuseSearchResultTable(tv)) { %orig([UIColor clearColor]); return; }
    }
    %orig;
}
%end

%hook UITableViewHeaderFooterView
- (void)layoutSubviews {
    %orig;
    if (ReuseNoSeparatorEnabled()) { @try { ReuseHideHairlinesIn(self, 3); } @catch (__unused NSException *e) {} }
    // r19：主面板 / 卡片页里的分组标题（「本周」）：微信重排后马上再清一次
    if (ReuseSearchPanelEnabled() && ReuseSearchViewInOurHost(self)) { @try { ReuseSearchSectionHeaderClear(self); } @catch (__unused NSException *e) {} }
}
%end

%hook UISearchBar
- (void)layoutSubviews {
    %orig;
    // r19：主面板搜索栏重排后马上按胶囊重放输入框（不等下一帧）
    UIViewController *vc = gReuseSearchSheetVC;
    if (!vc || !vc.isViewLoaded || !vc.view.superview || ![self isDescendantOfView:vc.view]) return;
    @try { if (!ReuseSearchPushedSub(vc) && !ReuseSearchPushedSubOrCard(vc)) ReuseSearchSheetFitRow(vc); } @catch (__unused NSException *e) {}
}
%end

%hook UISearchTextField
- (void)layoutSubviews {
    %orig;
    // r20：搜索栏的容器重排会把输入框放回原生位置，输入框自己布局时马上按胶囊再放一次（只在我们的主面板）
    UIViewController *vc = gReuseSearchSheetVC;
    if (!vc || gReuseSearchFitBusy || !vc.isViewLoaded || !vc.view.superview || ![self isDescendantOfView:vc.view]) return;
    @try { if (!ReuseSearchPushedSub(vc) && !ReuseSearchPushedSubOrCard(vc)) ReuseSearchSheetFitRow(vc); } @catch (__unused NSException *e) {}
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

%hook UITabBar
- (void)layoutSubviews {
    %orig;
    // r17：右滑返回用的底栏缓存图（最多 1 秒一次，排到下一轮再拍）
    if (ReuseEdgeBackEnabled() && !ReuseEdgeBackNativeEnabled() && CACurrentMediaTime() - gReuseTabSnapAt >= 1.0) {   // r26：系统过渡时不用缓存图
        __weak UITabBar *wtb = self;
        dispatch_async(dispatch_get_main_queue(), ^{ @try { ReuseEdgeTabCache(wtb, NO); } @catch (__unused NSException *e) {} });
    }
    if (!ReuseNoSeparatorEnabled()) return;
    @try {
        if (self.standardAppearance.shadowColor) {
            UITabBarAppearance *a = [self.standardAppearance copy]; a.shadowColor = [UIColor clearColor]; a.shadowImage = nil; self.standardAppearance = a;
        }
        ReuseHideHairlinesIn(self, 3);
    } @catch (__unused NSException *e) {}
}
%end


// r17：切换 tab 后重拍底栏缓存图
static void ReuseEdgeTabCacheSoon(UITabBarController *tbc) {
    if (!ReuseEdgeBackEnabled() || ReuseEdgeBackNativeEnabled()) return;
    __weak UITabBarController *wt = tbc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { ReuseEdgeTabCache(wt.tabBar, YES); } @catch (__unused NSException *e) {}
    });
}
%hook UITabBarController
- (void)setSelectedIndex:(NSUInteger)i {
    %orig;
    ReuseEdgeTabCacheSoon(self);
}
- (void)setSelectedViewController:(UIViewController *)vc {
    %orig;
    ReuseEdgeTabCacheSoon(self);
}
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
    %orig;
    ReuseEdgeTabCacheSoon(self);
}
%end

%ctor {
    // 只打一条日志确认插件已注入，不弹任何提示。
    NSLog(@"[WeChatReuse] loaded, bundle=%@", [[NSBundle mainBundle] bundleIdentifier]);
    // 退群监控已移除：清掉旧版本留下的名单数据和开关
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    for (NSString *k in @[@"WeChatReuseRoomMembers", @"WeChatReuseRoomPending", @"WeChatReuseGroupLeaveTip"]) [ud removeObjectForKey:k];
}
