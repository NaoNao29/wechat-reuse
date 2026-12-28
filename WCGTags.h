// WCGTags.h - WCGlow 0.0-8
// 插件自己加的视图 tag（0.0-8 A6 起有名字；数值一个没改）。enum 常量不会触发 -Wunused。
// 跳过区间的上界有 8 个不同的值（9445/9460/9461/9466/9468/9471/9474/9480），每处原来用哪个就还用哪个，
// 不要合并（合并会改变哪些视图被跳过 = 行为改变）。
#pragma once

enum {
    // ---- 设置页 / 悬浮设置面板 ----
    kWCGTagPanelCellCard      = 9301,   // 面板行的小卡片底（backgroundView 外层）
    kWCGTagPanelBarTitle      = 9401,   // 面板顶栏标题
    kWCGTagPanelBarSubtitle   = 9402,   // 面板顶栏副标题
    kWCGTagPanelBarClose      = 9403,   // 面板顶栏 ✕
    kWCGTagPanelBarBack       = 9404,   // 面板顶栏 ‹
    kWCGTagPanelBarAvatar     = 9405,   // 面板首页顶栏头像
    kWCGTagPanelFooter        = 9501,   // 面板列表脚注容器

    // ---- 查找聊天内容面板（9431–9480）----
    kWCGTagSkipLo             = 9431,   // 跳过区间下界（所有区间都从这里开始）
    kWCGTagSheetBg            = 9432,   // 主面板大玻璃
    kWCGTagSheetGrab          = 9433,   // 主面板拖动条
    kWCGTagSearchFieldCap     = 9434,   // 搜索框玻璃胶囊（r11）
    kWCGTagSheetBack          = 9435,   // 主面板左上 ‹ / 设置
    kWCGTagSheetClose         = 9436,   // 子页 ✕
    kWCGTagSubBackdrop        = 9437,   // 早期子页下面垫的截图
    kWCGTagSubGlass           = 9438,   // 早期子页的玻璃底
    kWCGTagRowGlass           = 9440,   // 列表行玻璃（backgroundView）
    kWCGTagGridTile           = 9441,   // 功能格子后面的玻璃块
    kWCGTagGridIcon           = 9442,   // 功能格子的 SF 图标
    kWCGTagCardBackBtn        = 9450,   // 卡片页 ‹
    kWCGTagCardCloseBtn       = 9451,   // 卡片页 ✕
    kWCGTagChipGlass          = 9452,   // 筛选 / 标签胶囊玻璃
    kWCGTagCardChatSnap       = 9453,   // 卡片页下面垫的聊天截图
    kWCGTagCardDim            = 9454,   // 卡片页暗层
    kWCGTagCardGlass          = 9455,   // 卡片玻璃
    kWCGTagCardContent        = 9456,   // 卡片内容层（很多跳过区间的例外）
    kWCGTagCardTitle          = 9457,   // 卡片标题胶囊
    kWCGTagCardRight          = 9458,   // 卡片右胶囊（代理微信右上角）
    kWCGTagCardLeft           = 9459,   // 卡片左胶囊（多选「取消」）
    kWCGTagReopenBtn          = 9461,   // 重新打开按钮
    kWCGTagMemberCap          = 9462,   // 成员消息页搜索胶囊
    kWCGTagPanelSettings      = 9463,   // 面板设置小窗
    kWCGTagPanelSettingsDim   = 9464,   // 面板设置小窗外点击层
    kWCGTagRightProxy         = 9465,   // 早期子页右上角代理按钮
    kWCGTagEdgeTabUnderlay    = 9466,   // 右滑垫底的底栏图
    kWCGTagOwnCap             = 9467,   // 主面板自己的搜索胶囊
    kWCGTagOwnField           = 9468,   // 主面板自己的输入框
    kWCGTagCardOwnBack        = 9469,   // 卡片自带的不透明底
    kWCGTagPrevSnap           = 9470,   // 右滑 / 返回时垫的上一页截图
    kWCGTagNoteShadow         = 9471,   // 笔记模式 B 的阴影层
    kWCGTagPrevGlass          = 9472,   // 右滑时重建的上一页玻璃层
    kWCGTagInputBtnGlass      = 9473,   // 卡片聊天页输入栏按钮后的圆玻璃
    kWCGTagInputFieldGlass    = 9474,   // 卡片聊天页输入框后的胶囊玻璃
    kWCGTagInputExpandGlass   = 9475,
    kWCGTagBottomGlassCtr     = 9478,   // 0.1-4f：聊天页底栏我们所有玻璃（输入框 / 按钮 / ⤢）的常驻 UIGlassContainerEffect 容器（在跳过区间里）   // 0.1-2k：输入栏左边「⤢」全屏输入按钮后的小圆玻璃（32pt）
    kWCGTagNoteNative         = 9476,   // 笔记原生滚动视图
    kWCGTagPillGlass          = 9477,   // 新消息胶囊玻璃
    kWCGTagNavGlass           = 9481,   // 0.1-0：聊天页液态玻璃：导航栏按钮 / 标题后面的玻璃（在所有跳过区间之外）；0.1-1 起不再创建（导航栏整个藏掉）
    kWCGTagChatOverlay        = 9482,   // 0.1-1：聊天页液态玻璃：聊天页顶上我们的浮层（‹ / 标题胶囊 / 🔍 / …）
    // 9483：0.1-1 退群提示盖的标签（0.1-2c 起不再创建，0.1-2n 删掉名字；数值不复用）
    kWCGTagBubbleGlass        = 9484,   // 0.1-2b：气泡液态玻璃：文字气泡后面的玻璃
    kWCGTagPressHL            = 9487,   // 0.1-2c：玻璃按钮按下时的提亮层（玻璃 contentView 里）
    kWCGTagPinGlass           = 9488,   // 0.1-2e：聊天页液态玻璃：置顶消息横幅后面的玻璃胶囊
    kWCGTagEdgeBlur           = 9489,   // 0.1-2e：顶部 / 底部渐变模糊层（tag 65）
    kWCGTagBubbleGrpHost      = 9490,   // 0.1-2f：长消息整条玻璃的容器（0.1-2t 起不再用，号保留不复用）
    kWCGTagPinPeekGlass       = 9491,   // 0.1-2i：多条置顶时卡片下面露出的叠层窄条（peek strip）里的小玻璃
    kWCGTagFwdGlass           = 9492,   // 0.1-2o：合并转发「聊天记录」卡片后面的玻璃（tag 68）
    kWCGTagMusicGlass         = 9493,   // 0.1-2o：音乐卡片后面的玻璃（tag 69）
    kWCGTagQuoteGlass         = 9494,   // 0.1-2o：引用块里最底下垫的玻璃（tag 70）
    kWCGTagQuoteArrow         = 9495,   // 0.1-2o：引用块「回复」L 形箭头容器（tag 71，加在消息 cell 上，不接触摸；里面一个 CAShapeLayer + 一个 UILabel）
    kWCGTagMsgTime            = 9496,   // 0.1-2o：每条消息的时间标签（tag 72，加在消息 cell 上，不接触摸）
    kWCGTagQuoteOwnText       = 9497,   // 0.1-2t：引用块收窄后我们自己的字（UILabel，加在引用块里，RichTextView alpha 0）
    kWCGTagJumpLatest         = 9498,   // 0.1-2u：聊天页「回到最新消息」圆形玻璃按钮（tag 74，加在聊天页视图上）
    kWCGTagSegClip            = 9499,   // 0.1-2w：长消息分段「整条拉伸」玻璃的裁剪容器（每段 cell 一个，里面是整条大小的 9484 玻璃）
    kWCGTagArticleGlass       = 9502,   // 0.1-2w：公众号文章 / 链接卡片后面的玻璃（tag 76）
    kWCGTagAtMeBtn            = 9503,   // 0.1-2w：「@xx 艾特你」玻璃胶囊按钮（tag 78，加在聊天页视图上）
    kWCGTagAtMeBack           = 9504,   // 0.1-2w：「回到原位」玻璃胶囊按钮（@我提示跳转后，加在聊天页视图上）
    kWCGTagSegOne             = 9505,   // 0.1-2x：长消息表格级「一整块」玻璃（每条消息一块，挂在 cell 父视图里、cell 下面）
    kWCGTagTitleMenu          = 9506,   // 0.1-2x：长按标题菜单（tag 79）玻璃面板
    kWCGTagPlusMenu           = 9507,   // 0.1-4：加号向上弹出菜单（tag 81）整屏透明层（点外面收起），里面是玻璃面板
    kWCGTagPlusCover          = 9508,   // 0.1-4：读微信功能面板时盖在窗口最上面的静态截图（挡触摸，读完拿掉）
    kWCGTagTitleCover         = 9509,   // 0.1-4：长按标题菜单无感改备注 / 昵称 / 置顶时盖在窗口最上面的静态截图
    kWCGTagTitleAlert         = 9510,   // 0.1-4：长按标题菜单「修改备注 / 我的昵称」我们自己的玻璃输入框弹窗（在截图上面）
    kWCGTagMsgMenuGlass       = 9511,   // 0.1-4：消息菜单液态玻璃（tag 82）的玻璃层（MMMenuContentView 里最底下）
    kWCGTagToastGlass         = 9512,   // 0.1-4b：提示液态玻璃（tag 85）：贴在微信 toast / 我们自己 toast 最底下的玻璃
    kWCGTagOwnToast           = 9514,   // 0.1-4b：插件自己的 toast（WCGShowToast，加在 key window 上；截图盖着时也放在截图上面）
    kWCGTagMenuGhost          = 9513,   // 0.1-4b：消息菜单收起时的弹簧动画替身（菜单的快照，加在主窗口上，动画完拿掉）
    kWCGTagShotBubble         = 9515,   // 0.1-4e：长按截图发送（tag 86）：⊕ 菜单左上方的最近截图玻璃气泡（加在加号菜单层里）
    kWCGTagShotOrig           = 9516,   // 0.1-4e：同上，气泡右边的「原图」玻璃胶囊
    kWCGTagMsgMenuSrcProxy    = 9517,
    kWCGTagNavGlassCtr        = 9518,   // 0.1-4f：聊天页顶栏（‹ / 标题胶囊 / 右胶囊）玻璃的常驻 UIGlassContainerEffect 容器（在 9482 浮层里最底下）   // 0.1-4e：消息菜单出现时盖在菜单上面的那条消息快照（菜单从它下面出来，动画完拿掉）

    // 跳过区间上界：按引入的版本命名，数值原样保留
    kWCGTagSkipHiR13          = 9445,
    kWCGTagSkipHiR14          = 9460,
    kWCGTagSkipHiR16          = 9461,
    kWCGTagSkipHiR17          = 9466,
    kWCGTagSkipHiR21          = 9468,
    kWCGTagSkipHiR22          = 9471,
    kWCGTagSkipHiR25          = 9474,
    kWCGTagSkipHiR26          = 9480,

    // ---- 聊天页 ----
    kWCGAntiRecallLabelTag    = 987631, // 「← 已撤回」标签
    kWCGSortHandleTag         = 987640, // 旧版排序把柄（0.0-8 起不再创建，只在找多选圆圈时跳过）
    kWCGSortRestoreBtnTag     = 987650, // 多选工具栏「恢复原始排序」
    kWCGTagChatSearchBtn      = 987660, // 聊天页搜索按钮（防重复）
};
