// ReuseTags.h - WeChatReuse 0.0-8
// 插件自己加的视图 tag（0.0-8 A6 起有名字；数值一个没改）。enum 常量不会触发 -Wunused。
// 跳过区间的上界有 8 个不同的值（9445/9460/9461/9466/9468/9471/9474/9480），每处原来用哪个就还用哪个，
// 不要合并（合并会改变哪些视图被跳过 = 行为改变）。
#pragma once

enum {
    // ---- 设置页 / 悬浮设置面板 ----
    kReuseTagPanelCellCard      = 9301,   // 面板行的小卡片底（backgroundView 外层）
    kReuseTagPanelBarTitle      = 9401,   // 面板顶栏标题
    kReuseTagPanelBarSubtitle   = 9402,   // 面板顶栏副标题
    kReuseTagPanelBarClose      = 9403,   // 面板顶栏 ✕
    kReuseTagPanelBarBack       = 9404,   // 面板顶栏 ‹
    kReuseTagPanelBarAvatar     = 9405,   // 面板首页顶栏头像
    kReuseTagPanelFooter        = 9501,   // 面板列表脚注容器

    // ---- 查找聊天内容面板（9431–9480）----
    kReuseTagSkipLo             = 9431,   // 跳过区间下界（所有区间都从这里开始）
    kReuseTagSheetBg            = 9432,   // 主面板大玻璃
    kReuseTagSheetGrab          = 9433,   // 主面板拖动条
    kReuseTagSearchFieldCap     = 9434,   // 搜索框玻璃胶囊（r11）
    kReuseTagSheetBack          = 9435,   // 主面板左上 ‹ / 设置
    kReuseTagSheetClose         = 9436,   // 子页 ✕
    kReuseTagSubBackdrop        = 9437,   // 早期子页下面垫的截图
    kReuseTagSubGlass           = 9438,   // 早期子页的玻璃底
    kReuseTagRowGlass           = 9440,   // 列表行玻璃（backgroundView）
    kReuseTagGridTile           = 9441,   // 功能格子后面的玻璃块
    kReuseTagGridIcon           = 9442,   // 功能格子的 SF 图标
    kReuseTagCardBackBtn        = 9450,   // 卡片页 ‹
    kReuseTagCardCloseBtn       = 9451,   // 卡片页 ✕
    kReuseTagChipGlass          = 9452,   // 筛选 / 标签胶囊玻璃
    kReuseTagCardChatSnap       = 9453,   // 卡片页下面垫的聊天截图
    kReuseTagCardDim            = 9454,   // 卡片页暗层
    kReuseTagCardGlass          = 9455,   // 卡片玻璃
    kReuseTagCardContent        = 9456,   // 卡片内容层（很多跳过区间的例外）
    kReuseTagCardTitle          = 9457,   // 卡片标题胶囊
    kReuseTagCardRight          = 9458,   // 卡片右胶囊（代理微信右上角）
    kReuseTagCardLeft           = 9459,   // 卡片左胶囊（多选「取消」）
    kReuseTagReopenBtn          = 9461,   // 重新打开按钮
    kReuseTagMemberCap          = 9462,   // 成员消息页搜索胶囊
    kReuseTagPanelSettings      = 9463,   // 面板设置小窗
    kReuseTagPanelSettingsDim   = 9464,   // 面板设置小窗外点击层
    kReuseTagRightProxy         = 9465,   // 早期子页右上角代理按钮
    kReuseTagEdgeTabUnderlay    = 9466,   // 右滑垫底的底栏图
    kReuseTagOwnCap             = 9467,   // 主面板自己的搜索胶囊
    kReuseTagOwnField           = 9468,   // 主面板自己的输入框
    kReuseTagCardOwnBack        = 9469,   // 卡片自带的不透明底
    kReuseTagPrevSnap           = 9470,   // 右滑 / 返回时垫的上一页截图
    kReuseTagNoteShadow         = 9471,   // 笔记模式 B 的阴影层
    kReuseTagPrevGlass          = 9472,   // 右滑时重建的上一页玻璃层
    kReuseTagInputBtnGlass      = 9473,   // 卡片聊天页输入栏按钮后的圆玻璃
    kReuseTagInputFieldGlass    = 9474,   // 卡片聊天页输入框后的胶囊玻璃
    kReuseTagNoteNative         = 9476,   // 笔记原生滚动视图
    kReuseTagPillGlass          = 9477,   // 新消息胶囊玻璃

    // 跳过区间上界：按引入的版本命名，数值原样保留
    kReuseTagSkipHiR13          = 9445,
    kReuseTagSkipHiR14          = 9460,
    kReuseTagSkipHiR16          = 9461,
    kReuseTagSkipHiR17          = 9466,
    kReuseTagSkipHiR21          = 9468,
    kReuseTagSkipHiR22          = 9471,
    kReuseTagSkipHiR25          = 9474,
    kReuseTagSkipHiR26          = 9480,

    // ---- 聊天页 ----
    kReuseAntiRecallLabelTag    = 987631, // 「← 已撤回」标签
    kReuseSortHandleTag         = 987640, // 旧版排序把柄（0.0-8 起不再创建，只在找多选圆圈时跳过）
    kReuseSortRestoreBtnTag     = 987650, // 多选工具栏「恢复原始排序」
    kReuseTagChatSearchBtn      = 987660, // 聊天页搜索按钮（防重复）
};
