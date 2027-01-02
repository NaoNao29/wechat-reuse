# WCGlow 代码地图

当前版本 **0.1-2**（control 0.12.0，基于 0.1-1 `eecee75`；新增 / 改动见文末「0.1-2」一节；**0.1-2b** 是同一版本号上的修补 + 两个新开关，基于 0.1-2 `5f3f94f`，见文末「0.1-2b」一节；**0.1-2c** 同一版本号，基于 0.1-2b `01a88ea`，见文末「0.1-2c」一节；**0.1-2d** 基于 `5670a72`、**0.1-2e** 基于 `2c08db1`、**0.1-2f** 基于 `5f63757`、**0.1-2g** 基于用户上传源码导入提交 `5fa5d9b`、**0.1-2h** 基于 `9a2256a`、**0.1-2i** 基于 `75b1417`、**0.1-2k** 基于 `5628ce6`、**0.1-2l** 基于 `90b4083`、**0.1-2m** 基于 `0c1acbd`、**0.1-2n**（代码优化轮，不改功能）基于 `ca1d531`、**0.1-2o**（卡片 / 引用 / 消息时间 5 个新开关）基于 `d9ed694`、**0.1-2p** 基于 `17b9841`、**0.1-2q** 基于 `9b99c26`，同一版本号，各见文末一节）。0.1-1（control 0.11.0，基于 0.1-0 `f00cf9b`）见「0.1-1」一节。0.1-0（control 0.10.0，基于 0.0-9 `b90e905`）见「0.1-0」一节。0.0-9：插件改名 **WCGlow**（control `com.naonao29.wcglow` 0.9.0；基于 WeChatReuse 0.0-8 r1 `f975537`）。0.0-9 起所有自己的标识符前缀 `Reuse` → `WCG`（函数 / 类 / 全局 `gWCG*` / 常量 `kWCG*` / 宏 `WCG_*` / 方法 `wcg*`、`onWCG*`），头文件 `WCG.h` / `WCGTags.h` / `WCGKeys.h`，偏好键 `WeChatReuse*` → `WCGlow*`（%ctor 一次性迁移）；**本文件里 0.0-8 及更早各节的名字已经跟着脚本换成了新名字**（键名写的 `WCGlow*` 在那些版本里实际是 `WeChatReuse*`）。代码分到多个文件：`Tweak.xm` 只留版本号常量和唯一的 `%ctor`，功能代码在 `src/*.xm`（26 个功能文件，全是 ObjC++ + Logos），跨文件声明在 `WCG.h`，微信类声明 / tag / 偏好键在 `WeChatHeaders.h` / `WCGTags.h` / `WCGKeys.h`；文件分布见「0.0-8 r1」一节，0.0-9 新增 / 改动见文末「0.0-9」一节。**0.0-7 及更早各节里的 `Tweak.xm:行号` 是当时单文件的行号，已经对不上**：按函数名在 `src/` 里搜。改代码先查本表，改完同步更新。微信方法名以 `8.0.80/` 头文件为准，不凭猜测（0.0-9 里没核对过的类名 / 方法名在「0.0-9」一节逐条标了「猜的」）。编号：主.次-补丁，补丁到 9 后次版本+1。

## 版本与配置

| 功能 | 位置 |
|---|---|
| 版本号常量 `kWCGPluginVersion`（唯一来源，0.0-8） | Tweak.xm:156 |
| 菜单几何诊断 `gWCGMenuDiag` | 0.0-8 A2 已删（只写不读） |
| 全部开关/滑杆的读取函数（0.0-8 起带缓存） | src/Prefs.xm（少数跟功能走，见 0.0-8 r1 一节） |

## 消息复用 / 小丑改消息

| 功能 | 位置 |
|---|---|
| 长按菜单加「复用」「小丑」入口 | Tweak.xm:2148 起（`%hook TextMessageCellView`） |
| 复用：把文本填入输入框 | Tweak.xm:693 `WCGFillInputBox`，入口 2200、2264 |
| 小丑：改文本写回 viewModel/wrap 并刷新 | Tweak.xm:1078-1340（`WCGClownDoSave` 1323） |
| 小丑编辑弹窗（v75 液态玻璃，iOS 26 以下毛玻璃） | Tweak.xm:1341 起（`WCGClownEditViewController`），呈现 1785 |
| 菜单图标匹配（复用/小丑图标跟随邻近图标） | Tweak.xm:1885-1940 |

## 防撤回（v73 起）

| 功能 | 位置 |
|---|---|
| 拦截撤回（不调 %orig，自己发的不拦） | Tweak.xm:5080 起（`%hook MessageRevokeMgr`） |
| 被撤回 ID 记录/持久化（NSUserDefaults `WCGlowAntiRecallIDs`） | Tweak.xm:1941-2020 |
| 「← 已撤回」标签定位（照气泡实际 frame，右边垂直居中） | Tweak.xm:2021-2124 |
| 标签/圆角挂载点 | Tweak.xm:6224 起（`%hook CommonMessageCellView`） |

## 圆角气泡 + 气泡颜色（0.0-1 起，默认关）

| 功能 | 位置 |
|---|---|
| 气泡颜色/圆角 helper（预设+自定义 hex、浅/深两套、长气泡合并、长文字按微信段号分段） | Tweak.xm:2438-2719，`WCGBubbleApply` 在 2601 |
| 设置行（开关 tag 30、圆角滑杆、我的/对方 × 浅/深颜色） | 行表 `wcgSections` 3000 起 |

## 设置页（二级页，所有新功能都收纳于此）

| 功能 | 位置 |
|---|---|
| 统一主色 `WCGAccentColor`（微信绿，图标/滑杆/数值胶囊全用它） | Tweak.xm:2426
| 设置页图标 `WCGSettingsTile`（照抖音 DYGlow：无线条方块底、线条 SF Symbol 统一主色、29pt 框居中） | Tweak.xm:2433 起
| 统一单元格 `WCGSettingCell` | Tweak.xm:2773 起（实现 2781）
| 滑杆外观 `WCGThumbImage`/`WCGStyleSlider`（系统默认轨道、18×18 正方形圆角拉满小点，按下 20×20，不要花哨渐变/椭圆） | Tweak.xm:2847 / 2868 起 |
| 设置页本体（声明式行表 `wcgSections` 3000 起，7 组；背景浅灰/近黑、无粉彩渐变，`WCGRefreshSettingsBackground` 2733） | Tweak.xm:2849 起（`WCGSettingsViewController` 实现） |
| 液态玻璃悬浮面板 | `WCGPanelController` 实现 3710 起；分类图标 3609 起同为统一绿线条图标 |
| 微信设置页加「神秘入口」 | Tweak.xm:3931 起（`%hook NewSettingViewController`）、3995 `%hook WCTableViewManager` |
| 隐藏转发截图开关行（tag 41，key `WCGlowHideScreenshotForward`，默认关） | 行表 3077 一带，开关处理 3172 一带 |

## 输入框 / 光标 / 菜单样式

| 功能 | 位置 |
|---|---|
| 输入栏 hook（+ 长按、滑动清空、光标挂载） | Tweak.xm:4042 起（`%hook MMInputToolView`） |
| 平滑光标管理器 | Tweak.xm:1631 起（`WCGSmoothCursorManager`） |
| 光标 hook 入口 | Tweak.xm:4155 `%hook BaseMsgContentViewController`（0.0-5 在此装聊天页搜索按钮）、4179 `UITextView`、4195 `UITextField` |
| 长按菜单样式 + 8.0.81 菜单距离补偿（量面板边到目标边挪到剩 8pt、挪 frame 并同步菜单窗口记录位置、第二排点击） | Tweak.xm:4517 `%hook MMMenuItemData`、4736 `%hook MMMenuContentView`、4912 `%hook MMMenuItemView` |
| 置顶折叠阈值 | Tweak.xm:4959 起（`%hook MainSessionMgr`） |
| 表情包圆角 | Tweak.xm:4969、4984 |
| 输入框圆角/内阴影/听写图标 | Tweak.xm:5018 起一带 |

## 多选拖动排序 / 时间条

| 功能 | 位置 |
|---|---|
| 拖动控制器（长按多选圆圈拖、不画把柄不右移；barSide 时间条上/下落点归段） | Tweak.xm:5301 起（`WCGSortDragController`） |
| 排序写入（跨时间条不提前退出、时间条上接前一条后） | Tweak.xm:5541 起 `WCGSortMove` |
| 时间条拖动与恢复原始排序（恢复时时间条按 showingTime 放回、`WCGSortRebuildWithBars` 5861、恢复图标深/浅色） | Tweak.xm:5671 起一带 |
| 时间条 cell hook | Tweak.xm:6235 起（`%hook ChatTimeCellView`） |

## 其他

| 功能 | 位置 |
|---|---|
| 隐藏截图「转发截图」入口 | Tweak.xm:6276 起（`%hook MMScreenShotForwardView`），读取函数 5140 |
| 启动入口 `%ctor` | Tweak.xm:6713 |

## 0.0-5 新增（聊天页面组，行表 3078-3094，读取函数 5179 起一带）

| 功能 | 位置 |
|---|---|
| 隐藏备注下原群名（tag 42，默认关）/ 圆角头像（tag 43，默认关）+头像圆角滑杆 / 快速定位引用（tag 44，默认开）/ 聊天页搜索按钮（tag 45，默认开）/ 退出群聊提示（tag 46，默认开）/ 右滑·左滑消息动作（无/引用/复读/复用，默认右滑引用、左滑复读；20:50 诊断里左右滑当时都设为引用）/ 复制功能诊断（第三版新增，定版后按用户确认再删，不要与已删的「复制排序诊断」混淆） | 设置行 3078-3094，`wcgCopyFeatureDiag` 3237，`WCGDiagLog` 5191 |
| 手势/搜索/回原位 helper | Tweak.xm:6352 起 `WCGFeatureHelper`（`onChatSearchTap:` 6376 记 `gWCGSearchVC` 并调 `onSearchButton:nil`；`onPan:` 6382 横移>70 触发；`onSwipe:` 6399） |
| 取消息（第四版关键修复：先 `getCurrentMessageWrap`，再 viewModel.messageWrap） | Tweak.xm:6439 `WCGWrapForCellView`；滑动与快速定位共用 |
| 圆角头像 + 装滑动手势 | Tweak.xm:6453 `WCGApplyCellExtras`，挂载在 6258 `%hook CommonMessageCellView` layout |
| 引用回原位按钮 | Tweak.xm:6477 `WCGQuoteTapWillJump` |
| 聊天页搜索按钮安装（记住 vc、防重复 tag 987660） | Tweak.xm:6511 `WCGInstallChatSearchButton`，调用点 4174-4181（viewDidAppear 后重试，并同处扫原群名） |
| 隐藏备注下原群名（扫导航栏+titleView 全部 UILabel，藏比最大字号小 1pt 以上的非「正在输入」小字；20:50 诊断已找到 MMTitleView 三标签、原群名 10pt） | Tweak.xm:6527 `WCGHideNavSubtitle`；另有 6686 `%hook MMTitleView setSubTitle:` 兜底 |
| 快速定位引用（不调 %orig 放大；从 wrap content 抠 refermsg/svrid，在 m_arrMessageNodeData 按 m_n64MesSvrID 找行滚动；没找到 toast 提示往上翻） | Tweak.xm:6627 `%hook CommonMessageCellView handleTapReferMessage`，诊断行 6678 `quote svrId=…` |

## 已删除、不要恢复

- 小丑改图片（v63-v72，版本号已跳过防重号）
- 图片圆角（影响聊天页滑动流畅度；0.0-1 的圆角气泡是文字气泡去尖角，另一回事）——**0.0-9 按用户要求以滑杆「图片视频圆角」重新加回**（默认 0 = 不动，只在值变了才写 layer，见「0.0-9」一节）
- 聊天页顶部/底部渐变
- 「复制气泡探测信息」行
- 「复制排序诊断」入口（0.0-5 按用户要求删除）
- 0.0-7 第二版改法（已被回退取代；其菜单空隙补偿思路已在 0.0-4 第四版起以新算法重做）


> 2026-12-17：退群监控（tag 46 及全部相关代码）已按用户要求移除。

> 2026-12-17 r5：搜索改为在真群详情页上弹 WCSearchController，`WCGSearchWatch` 轮询到搜索关闭后 pop 回聊天页（删 `WCGSearchDropInfoVC`）；文件（appmsg type 6）复读停发并跑定点扫描 `fwd scan2`；复用图片加图层 contents 读取；新增输入框左右滑 `WCGInputSwipeHandler`/`WCGInstallInputSwipe`（tag 47，`WCGlowInputSwipe`，默认开，挂在 MMInputToolView didMoveToWindow）。

> 2026-12-17 r6：搜索按钮 viewWillAppear 即装，颜色取「…」模板色否则动态色（深浅色自适应）；搜索流程用聊天页截图 `gWCGSearchCover` 盖住群详情过渡页，dismiss hook 把截图垫回；文件复读走 `WCGForwardToChat`（ForwardMessageLogicController -forwardNoConfirmForMsgList:toContacts:）。

> 2026-12-17 0.0-7（control 0.7.0）：所有开关默认关（未设过的才受影响）；搜索按钮固定动态黑/白；搜索流程即点即开（下一帧点行 + 无动画弹出）并 `WCGSearchFixCursor` 重新聚焦；铃铛按框中线对汉字中线（基线上 0.38×字号）；新开关 48 `WCGlowEdgeBack`（`WCGEdgeBackHelper`，窗口右边缘 UIScreenEdgePan，pop/dismiss）、49 `WCGlowNoSeparator`（`WCGHideHairlinesIn` + 系统分割线/导航栏/tab 栏阴影）。

> 2026-12-17 0.0-7 r2（版本不变）：开关拨动只刷依赖行 + 诊断记前后状态（`WCGSwitchStatesString`）；右边缘返回改装在每个 UINavigationController.view（`WCGInstallEdgeBackOnNav`），微信拖动手势 requireToFail；引用定位拆成 `WCGQuoteFindRow` + `WCGQuoteAnimateTo`（平滑滚动），「回原位」按锚点消息（`gWCGQuoteAnchorSvrId/Y`）找回，按钮 UIGlassEffect；滑杆胶囊 thumb；设置页重新分组（通用/输入框/光标/消息操作/防撤回/小丑/气泡与头像/聊天页面/长按菜单/界面/会话列表/诊断）；搜索按钮 customView + UIImageAsset 黑白原色图；平滑光标 caretRect 从 textInputView 换算。
> 2026-12-17 0.0-7 r3：搜索图标改位图（UIImageAsset 黑白）、取消搜索不带动画直接回聊天页（WCGSearchCloseToChat）、定位高亮改灰并在滚动停时亮、边缘返回轻振、设置精简 7 组、iOS 26 滑杆用系统胶囊玻璃圆点。
> 2026-12-17 0.0-7 r4：搜索图标 15pt Regular 画进 17×17；新开关 tag 50 WCGlowQuoteRound（引用块灰底圆角=气泡圆角）；右边缘返回跟手（截图+无动画 pop，取消时重新 push），阈值 1/4 屏宽或 300pt/s。
> 2026-12-17 0.0-7 r5：搜索图标优先微信原生 icons_outlined_search，按「…」大小烘焙+宽高约束；铃铛对齐标题框中线；边缘返回改为松手才 pop（push 时拍上一页截图 kWCGEdgePrevSnapKey）；面板顶栏头像 tag 9405。
> 2026-12-17 0.0-7 r6：搜索按钮改普通 UIBarButtonItem(initWithImage, SF 17 palette 原色)；铃铛 WCGAlignBell 在整个 UINavigationBar 找、按墨迹外框对齐；边缘返回移动真实 nav.view + 屏幕圆角 + 上一页视差变暗 + 弹簧；面板 wcgGlass 放卡片外、行和圆按钮也是 UIGlassEffect；顶栏文字块按行高居中对头像。
> 2026-12-17 0.0-7 r7：右滑返回上一页截图改拍整个窗口(含底栏)，pop 同帧显示底栏；「查找聊天面板」开关(tag 51, WCGlowSearchPanel, 默认关)：搜索页以 pageSheet 自定义 detent 弹出、去底色、取消换玻璃✕；铃铛改为 WCGHideBell 直接隐藏，删除对齐/墨迹代码。
> 2026-12-17 0.0-7 r8：查找聊天面板改为自建 pageSheet host(WCGSearchPresentInSheet)，搜索页在 host 里弹出、不改其样式(r7 闪退原因)，异常回退整页；原生群详情入口也接入(WCGSearchIsInfoPage/LooksLikeChatSearch)；host 在搜索页关闭后自收；右滑上一页截图改回 nav.view + 底栏单独截图；取消返回改 easeOut 无速度防过冲白边。
> 2026-12-17 0.0-7 r9：右滑上一页/搜索垫底截图改静态图片(WCGStaticSnapshot，含底栏)；右滑只圆右侧两角+黑色垫底(去白缝)；查找聊天面板不再套系统 sheet：WCSearchController 原样弹出后 WCGSearchSheetRestyle 改外观(顶部留空、上圆角、玻璃底、拖动条、下拖/✕ 收起)，原生入口同样处理。
> 2026-12-17 0.0-7 r10：右滑返回根因——nav.view 用 transform 平移而父容器按 frame 布局，平移未复位时 pop/底栏布局把偏移写进 frame（回首页整页移出只剩底栏、弹回偏几点露白边，r6 起存在、r7 主动 layoutIfNeeded 后必现）。改为开始记原 frame，结束先复位 transform+frame 再 pop/布局，异步再校正(WCGEdgeResetFrame)。
> 2026-12-17 0.0-7 r11：返回首页底栏用静态图覆盖(kWCGEdgeTabSnapKey + WCGEdgeTabOverlayWatch)直到真底栏显示完；搜索面板改悬浮卡片(左右下 8 点、四角圆角、玻璃卡片放在搜索页后面、mask 裁形、按搜索框实测位置上移去顶部空白 gWCGSearchSheetOY)、持续清微信底色(WCGSearchSheetClear)、搜索框玻璃胶囊(tag 9434)、✕ 40pt。
> 2026-12-17 0.0-7 r12：搜索行收进卡片(WCGSearchSheetFitRow：改 bounds 宽度，排不进就整体缩放)，CADisplayLink(WCGSearchSheetTicker)逐帧保持；清底色加强(隐藏大块 UIVisualEffectView/背景图、清 layer 底色)；搜索框距卡片顶 24 点；修正 gWCGSearchSheetCancel 声明顺序；诊断 search sheet layers / row。
> 2026-12-17 0.0-7 r13：液态玻璃面板。左上玻璃返回键 ‹(gWCGSearchBack, tag 9435)，子页 ✕(9436)；功能格子保留微信原项(点击仍是微信的)，后垫玻璃块(9441)+SF 图标(9442)+按压缩放，去竖线；列表行->带间距玻璃圆角块(9440)，缩略图圆角；子页：搜索导航内 push 的直接在卡片里(导航栏透明、隐藏微信返回)，搜索页 present 的子页也做成卡片(WCGSearchSubRestyle，下面垫不含主面板的截图)；面板开着就一直保持；诊断 search sub page push/present/show/tree、search grid。

## r14 (0.0-7)
- 功能子页进卡片：`WCGSearchCardHost`（包住微信子页的卡片页，聊天截图垫底 tag 9453、暗层 9454、玻璃卡 9455、内容 9456、‹ 9450、✕ 9451、标题 9457、右胶囊 9458 代理微信右上角、左胶囊 9459 代理多选「取消」）。在 `UINavigationController pushViewController` 里：面板开着、推到群详情所在导航时包进去，不带动画推 + `WCGSearchFadeBegin/End` 交叉淡入。`WCGSearchCardHostPop` 返回面板。右边缘左滑 = 返回（`WCGSearchNavSubEdge`）。
- `WCGSearchChips`：子页小胶囊变玻璃。`WCGSearchBackdropImage`：去掉面板后的窗口截图。
- 功能格子只认功能名、跳过搜索栏/结果列表（`WCGSearchInBar`）。`MsgSearchGuideBackgroundButton` 灰底清掉。
- 搜索栏按 ✕ 超出量收窄（`kWCGSearchRowScaleKey` 存超出量），不再缩放。
- 诊断：`search sub page card push`、`search sub page card <类> title= right= left= frame= safe=`、`search sub page back: card pop`、`search sub page close all`、`search sheet row ... -> narrow`。
> 2026-12-17 0.0-7 r15：卡片子页逐帧清底（WCGWeakProxyTick + CADisplayLink，前 1.5 秒每帧、之后隔帧），推入后淡入前先同步清一遍（去白块闪）；子页顶部空白：fitInner 抵消安全区 + 量第一层内容上沿整页上收（日志 `search sub page gap`）；顶栏 ‹/搜索/✕ 统一 48 点、两侧 16 点、间距 12（WCGSearchGlassButton 48、取消玻璃 48、FitRow tw=P.w-92）；WCGSearchBarClear 清搜索栏灰底+整行灰底、子页搜索框与列表卡片对齐并置顶；分组标题（UITableViewHeaderFooterView、≥16 点宽条）清底；格子行识别（WCGSearchGridSquares：≥3 个同尺寸同高度方块/圆）不垫行底——日期白圆改浅玻璃、缩略图 10 点圆角并整行收进卡片；整行细线隐藏；功能格子不再排除结果列表（只跳过 <160 点普通行），大格行不垫行底。

## r17 (0.0-7，版本号不变；Tweak.xm 共 11,176 行)
新设置键（新功能开关默认关）：`WCGlowSearchPanelSwipeBack`（tag 53「面板右滑返回」，BOOL）、`WCGlowSearchPanelRadius`（float，0 = 自动，16~56）、`WCGlowSearchPanelAnim`（int，0 浮现 / 1 弹簧）。设置页「聊天页与会话列表」组 tag 52 后面三行（开关 + 两个 nav 行，选项弹 action sheet：`wcgShowSearchRadiusPicker` 3383、`wcgShowSearchAnimPicker`），开关 case 53 在 3305 / 3476 一带。新 tag：9462 预留、9463 设置小窗、9464 小窗外点击层、9465 早期子页右上角代理按钮、9466 右滑垫底的底栏图。

| 功能 | 位置 |
|---|---|
| 读取函数 + 前置声明 + `WCGRectNear`/`WCGSetFrameIfNeeded`（只在真变了才写 frame） | Tweak.xm:6739 起 |
| `WCGSearchSheetRadius`：保存值 >0 用保存值，否则 `WCGSearchSheetAutoRadius`；`WCGSearchMainCapsuleRect` 右边离 ✕ 8 点 | 6824 起 |
| `WCGSearchSheetSetFx/SetAlpha/Layers`：主面板各层绕卡片中心缩放+平移（开关动画、右滑跟手） | 6853 起 |
| 分组标题/脚注清底 `WCGSearchClearHeaderBand`（UITableViewHeaderFooterView + UICollectionReusableView） | 6868，挂在 `WCGSearchSheetClear` |
| 按群成员查找头像栏 `WCGSearchMemberBar`（48 点胶囊、32 点圆头像、左右 10、占位「搜索 TA 说过的话」，诊断 `search member bar`），在 `WCGSearchSheetField` 里调用 | 6960 |
| 行内容缩进 14 点 + 右侧时间竖直居中 `WCGSearchRowInset`（`WCGOrigFrame`/`WCGSetFrameKeep` 记 orig/set，逐帧幂等） | 7386 起 |
| 集合格子居中 `WCGSearchGridCenter`（contentInset 按真实格子跨度、≥10 点、只加不减；诊断 `search grid center`）；缩略图 10 点圆角；格子行签名 `WCGSearchGridSig` + `kWCGGridSigKey` 只完整处理一次；表格格子行放得下时整行居中 | 7449 / `WCGSearchGridCell` / `WCGSearchGridRowStyle` |
| 筛选胶囊（证件/银行卡…）换 `WCGSearchGlassCapsule` 玻璃并清整条底色带（诊断 `search chip glass`） | 7777 `WCGSearchChips` |
| 更深子页清白底/WKWebView 透明 `WCGSearchClearWhite`（诊断 `search deep web clear`，只在 `host.deep`） | 7862 |
| 卡片页：`hideNativeBar` 藏微信自画导航栏（‹ 标题 ⋯，诊断 `search sub nav hidden`），标题进标题胶囊，右边按钮 = `fakeRight`；✕ 每层都显示，右上角按钮变 ✕ 左边玻璃圆（`WCGSearchItemImage`，否则 ellipsis，点按 sendActions / target-action） | 8102 / `refresh` / `layoutBar` / `right` |
| fitInner 顶部空白锁定（差 >2 点连续 3 帧才改，诊断 `search sub jitter`）；frame/圆角只在变化时写；`swiping` 时暂停布局 | 8021 |
| 早期子页（搜索页 push/present）右上角按钮收起存到 `kWCGSearchStashRightKey`，代理按钮 `gWCGSearchRightProxy`；主面板左上角 = 设置按钮（`gWCGSearchBackMode`，slider.horizontal.3 / gearshape），`WCGSearchBarTarget back` 在主面板开设置小窗 | 8494 `WCGSearchSheetBarLayout` |
| 微信「取消」逐帧找到并隐藏 `WCGSearchHideCancel`（诊断 `search sheet: cancel found by tick`） | 8609，挂在 Ticker |
| 关闭动画 `WCGSearchSheetSlideOut`：浮现（0.94、+30、淡出 0.24s）/ 弹簧（1.03 0.08s → 0.8 淡出 0.22s），再无动画关；下拉关闭 `gWCGSearchDragClose` 仍往下收；`gWCGSearchSheetAnimating` 期间 Ticker/Keep 不写 frame | 8734 |
| 设置小窗 `WCGSearchPanelSettings`（圆角滑杆 16~56 + 自动、动画分段；点外面关；`WCGSearchPanelRadiusChanged` 实时重排） | 8773 起 |
| 面板右滑返回 `WCGSearchSwipeBack` + `WCGSearchSwipeInstall`（装在主面板 vc.view、present 子页、卡片页 view；level 1 主面板 = 关面板，2 卡片 = back，3/4 早期子页；诊断 `search swipe back`） | 8932 起 |
| 打开动画（浮现 0.92/+40/透明 0.42s；弹簧 0.7、damping 0.62、0.55s），诊断 `search sheet open anim=` | 9128 `WCGSearchSheetRestyle` |
| 底栏全局缓存图 `gWCGTabSnapImg`/`WCGEdgeTabCache`（1 秒节流，UITabBar layoutSubviews + `%hook UITabBarController` 切 tab 重拍），push 时 `edge tab snap src=live/cache/fallback/none`，拖动时垫在上一页截图上（`edge tab snap src=… underlay`），pop 后盖住直到显示层 ≥0.99、无动画、≥0.25 秒（`edge tab overlay held=`） | 10319 起、`WCGEdgeTabOverlayWatch` 10346、11155 |

## r18 (0.0-7，版本号不变；Tweak.xm 共 11,861 行)
没有新开关、新设置键（都在「查找聊天内容面板」`WCGlowSearchPanel` 里）。新 tag：9462（原预留）= 成员消息列表顶部的头像搜索胶囊。

| 功能 | 位置 |
|---|---|
| 打开时截图一直盖在窗口最上面（不接触摸）：`gWCGSearchCoverImg/Hold/At`、`WCGSearchCoverHolder`（每帧提到最上面，搜索页在别的窗口就搬过去，3 秒兜底淡出）、`WCGSearchCoverHoldStart`（群详情页推入前，面板开着才 hold）。Restyle 开始打开动画时：面板下面垫一张同图，上面那张和暗层一起 0.2 秒淡出后去掉（诊断 `search open cover held=`，兜底 `search open cover fallback removed` / `... held=… timeout`）；Restyle 失败、`!nav`、1.4 秒回退等都会去掉 | 6704–6760、9761 Restyle、`WCGSearchCloseToChat` |
| 打开动画期间不让搜索框拿焦点：`gWCGSearchFocusHold` + `WCGSearchFocusHeld`（`%hook UITextField becomeFirstResponder` 里直接返回 NO，最多 2.5 秒），present hook 两条路（我们拦截的 / 原生入口）在 `%orig` 前开始；openDone 里放开并 `WCGSearchFixCursor`（诊断 `search open focus after anim blocked=`；1 秒兜底 `search open focus fallback`） | 6780 起、4533、11203 / 11224 |
| 面板自己的坐标换算 `WCGSearchSheetToC/FromC`（不受 vc.view 缩放/平移影响），FitRow、Field 主面板胶囊改用它 | 6829 |
| 动画/跟手中 Ticker 也做 `WCGSearchSheetOpenPrep`（藏取消 + FitRow + Field + SheetClear，不写 vc.view.frame）；Restyle 动画前先 `layoutIfNeeded` 再同步做一遍 | 9244、Ticker tick |
| 搜索栏「搜索」占位字 + 放大镜进胶囊 `WCGSearchPlaceholderFit`（输入框所在层及往上 2 层、竖直中线差 ≤8；放大镜取最左、≤30 点；放到胶囊 +14，文字再 +6；`WCGOrigFrame/WCGSetFrameKeep` 防累加；输入框文字从放大镜后开始；诊断 `search bar placeholder moved` 一次） | 9151，FitRow 调用 |
| 关闭：`WCGSearchCloseKeyboard`（真输入框 resign + sendAction resignFirstResponder，诊断 `search close kb=`）、`WCGSearchCloseUnderlay`（聊天截图插到暗层/面板最下面那层正下方，诊断 `search close cover in below=`），都在 `WCGSearchSheetSlideOut` 第一步（✕ / 取消 / 右滑 / 下拉都走）。dismiss hook 不再先把截图盖到窗口最上面（只在非面板路径）。关完 `search close cover removed` | 9334 / 9356 / SlideOut、dismiss hook |
| 链接文章 / 笔记白底：`WCGSearchWebClearJS`（`<style id="wxr-clear">` + 近白宽元素遍历 + 300ms 节流 MutationObserver，`window.__wxrClear` 每文档一次）、`WCGSearchWebWhiteJS`（3 秒后列剩下的近白元素），`WCGSearchWebClear` 每个 webview 一份状态（出现/换 URL/重新加载完立即注入，之后 0.5/1.5/3 秒），`WCGSearchWebClearNative`（webview、scrollView 及内容层、祖先/兄弟 ≥60% 宽近白容器、underPageBackgroundColor）。`WCGSearchClearWebIn` 用于非 deep 卡片页。诊断 `search web clear n=… at=…`、`search web white:` | 8128–8240 |
| 「本周」白条：`WCGColorNearWhite/WCGViewNearWhiteBg/WCGSearchBandClear`（任何类含 UILabel、≥60% 宽、≤60 高、近白 → 清底色留文字，不碰 9431–9466），`WCGSearchClearTableHeaders`（可见分组的 headerViewForSection/footerViewForSection 逐个清）、`WCGSearchHideEdgeEffect`（iOS 26 列表顶部 topEdgeEffect 藏掉，KVC，旧系统无操作，诊断 `search edge effect hidden`）。诊断 `search header band cls= frame=` | 6950–7040，SheetClear / ClearHeaderBand |
| 图片与视频格子：`WCGSearchFindGridImageView`（类名含 GridImageView，兜底 ≥2 个 ≥60 点同尺寸方块）+ `WCGSearchGridViewRow`（内容层宽于行时收回、撤掉 r17 内容层变换、按卡片可见宽度平移格子视图使左右留边相等 ≥10、最后一行按整行跨度左对齐、10 点圆角、签名 `kWCGGridRowSigKey`；诊断 `search grid row center span= shift=`）。集合视图路径 `WCGSearchGridCenter(cv, small, root)` 改按 cv 与卡片可见区域交集量 | 7640–7740、7614 |
| 成员消息列表：`WCGSearchIsMemMsgList`（只认类名含 MemMsgList；选成员页 RoomContactSelectViewController 恢复 r17 之前），卡片 `memberNav`：从 navigationItem.titleView / searchController.searchBar / 导航栏子树找输入框和头像，搬进卡片顶部那一截（48 点玻璃胶囊 tag 9462、32 点圆头像、左右 10、输入框占其余、空占位「搜索 TA 说过的话」；表格上沿不够 60 点时加 contentInset）；找不到（约 45 帧后）就只在这一页显示原生导航栏（透明外观）放在那一截。诊断 `search member nav tv= sc= host= tf= avatar= band= tree=`、`search member bar host=…`、`search member nav fallback: native bar shown` | 7119、8530–8690 |

## r19 (0.0-7，版本号不变；Tweak.xm 共 11,988 行)
没有新开关、新设置键、新 tag（笔记页正片叠底默认就开，不做开关）。

| 功能 | 位置 |
|---|---|
| 「本周」白条：`WCGSearchSectionHeaderClear`（UITableViewHeaderFooterView：backgroundConfiguration 不透明就换 clearConfiguration、backgroundView = nil、contentView 透明；子树里 `_UISystemBackgroundView` 隐藏 + alpha 0；只在值不对时写）；`WCGSearchViewInOurHost`（在主面板 vc.view 或卡片内容层 9456 里）。`WCGSearchClearHF`、`WCGSearchSheetClear`（类是 HeaderFooterView 或类名含 SectionHeader）每帧调用，`%hook UITableViewHeaderFooterView layoutSubviews` 里也调用。诊断 `search section header cleared cls= frame= sys=` | 6984 / 7023、hook 11898 |
| 主面板清底恢复 r17：`WCGSearchSheetClear` 里 `mainPanel`（vc == gWCGSearchSheetVC 且不是卡片）时不做 r18 的 `WCGSearchBandClear`、`WCGSearchHideEdgeEffect`；卡片子页照旧；分组标题清底两边都做 | 7073 |
| 图片与视频格子 `WCGSearchGridViewRow` 重写：撤掉内容层/格子视图的变换，不再收窄内容层（内容层原 frame 记 `kWCGGridCvOrigKey`，不动它）；格子视图原 frame 用 `WCGOrigFrame`，每张缩略图 frame 换到根视图坐标量跨度（减去当前平移）；可见宽 = 根视图 ∩ 卡片内容层 9456；左右留边相等、至少 8；frame = 原 frame + delta（`WCGSetFrameKeep`，不累加）；整行（≥3 张）的目标左边记在表上 `kWCGGridFullLKey`，最后一行左对齐它。诊断 `search grid row center span=… delta=`（每个签名一次，最多 40 条） | 7706 |
| 主面板搜索栏回到 r17 几何：删掉 r18 的 `WCGSearchSheetToC/FromC/Origin` 和 `WCGSearchPlaceholderFit`；`WCGSearchSheetField` 主面板胶囊恢复 r17 换算；`WCGSearchSheetFitRow`：输入框铺满胶囊内部（左右各缩 4、竖直居中），父层是 SearchContainer/SearchBar 类且装不下或裁剪时，容器横向也铺到胶囊（`WCGOrigFrame/WCGSetFrameKeep`）；`%hook UISearchBar layoutSubviews` 里主面板马上重做；r18 的「动画中也做 OpenPrep」保留。诊断 `search bar fit tf= cap= sup=`（每次打开一次，记在 vc 上） | 9316、hook 11907 |
| 成员消息列表 `memberNav` 重写：删掉原生导航栏兜底（`memberNavShown` 整个去掉）；按顺序找 titleView → searchController.searchBar → 控制器各层类的实例变量（`class_copyIvarList` 到 UIViewController：UITextField / UISearchBar / 类名含 HeadImage、Search）→ tableHeaderView 子树 → WCCustomNavigationBar 整个子树（含隐藏）→ 导航栏；找到就搬进 48 点玻璃胶囊（9462），头像 32 点圆，取消隐藏；找不到 `memberNoBar:` 只把表格上沿/inset 收到卡片顶下 6 点，不加任何界面。诊断 `search member nav … band=`、`search member ivars=`、`search member header=`、`search member navtree=`、`search member nobar band removed top= adj=` | 8656 / 8676 |
| 笔记详情（WeNoteFlutterViewController）`WCGSearchNoteFlutterClear`：只在卡片页 refresh 里；根视图、98 点那条、FlutterView 祖先清底；FlutterView opaque = NO、底色透明；控制器/子控制器响应 `setViewOpaque:` 就设 NO；`layer.compositingFilter = multiplyBlendMode`（KVC，每帧检查）。诊断 `search note flutter clear opaque= blend=1`。笔记列表页 `WCGSearchIsNoteList`（MsgBrowserTab）也走 `WCGSearchClearWhite`（近白清底 + 网页清白） | 8348 / 8399、refresh |

## r20 (0.0-7，版本号不变；Tweak.xm 共 12,463 行)
没有新开关、新设置键；tag 9462 改为我们自己的成员消息搜索胶囊。

| 功能 | 位置 |
|---|---|
| 诊断日志上限 6000 → 40000 字（`WCGDiagLog`）；`search sub page tree` 每条最多 1500 字（`WCGSearchTreeDump`） | 5517 / 7380 |
| 图片与视频格子 `WCGSearchGridViewRow` 重写：删掉 r19 的 frame + delta；整行（≥3 张）原生跨度 fullW 记在表上（`kWCGGridFitKey`），s = (可见宽 − 20) / fullW（≤1），CGAffineTransform 加在 IntelligenGridImageView 上（绕中心缩放 + tx 让跨度在可见范围居中），最后一行同一个 s、同一个左边；r19 写过的 frame 换回原 frame、不再写 frame；微信在有变换时重设 frame 把 bounds 放大时撤变换恢复 bounds 尺寸（`kWCGGridBoundsKey`）；只在变换变了时写；缩略图 10 点圆角。诊断 `search grid row center …`、`search grid fit s= tx= span=`（每次打开各最多 3 条，`WCGSearchGridLogTake`，计数挂在表格上） | 7756 / 7766 |
| 「本周」白条（嵌套表格）：`WCGSearchCardTablesClear`（卡片页 refresh 里，只卡片子页）：整棵树（含单元格里面）找所有 UITableView（0.5 秒重找一次）；可见分组 `headerViewForSection:` + 表格直接子视图里 frame 对得上 `rectForHeaderInSection:`（含浮在顶上的）任何类 → `WCGSearchNestedHeaderClear`（底色、layer 底色、backgroundConfiguration、`_UISystemBackgroundView`，文字留着）；表格子树里类名含 ScrollEdgeEffect 的（含 BackdropView）hidden + alpha 0（`WCGSearchHideScrollEdge`）。诊断 `search header band nested cls= frame= bg=`（最多 5）、`search scroll edge hidden n=` | 7081–7170、refresh |
| 主面板搜索栏重做：`WCGSearchMainBar`（WCSearchController.searchBar → 视图树里看得见的 UISearchBar；输入框 = searchTextField，被藏就取看得见的）、`WCGSearchMainField`（Field 主面板也用它）；`WCGSearchSheetFitRow`：UISearchBar 自己 frame = 胶囊（换到它父层坐标，中线不变），中间容器铺满搜索栏，输入框 = 搜索栏 bounds 缩 4；`WCGSearchHideNativeBarBg` 藏原生底；busy 标记改 @finally 复位；找不到 UISearchBar 走 `WCGSearchSheetFitRowLegacy`（r19）。`%hook UISearchBar layoutSubviews` + 新 `%hook UISearchTextField layoutSubviews` + Ticker。诊断 `search bar fit open/+1s tf= bar= cap= want= barCls= tfCls= sup= fr= vcT=`、`search bar fit skip reason=`（每次打开每个原因一次） | 9646–9830、hooks 12372 / 12382 |
| 成员消息列表（只 ChatRoomMemMsgListViewController）：`memberBuild` 自己的 48 点玻璃胶囊（9462，卡片顶栏下 4 点、左右 10）+ 32 点圆头像（第一行 MMHeadImageView 的图，`WCGMemHeadImage`，读到为止）+ UITextField「搜索 TA 说过的话」（放大镜、清除、回车 = 搜索）；`memberNav` 在 viewDidLayoutSubviews / refresh 里排好胶囊并让表格上沿到胶囊下 6 点（contentInset，首帧前）；筛选 `memberTextChanged:`：`memberScanData` 找消息数组（页面控制器 / 数据源 / 它们的普通对象实例变量，个数 = 第 0 组行数优先，元素用 content/msgContent/m_nsContent/text/summary 读文字，`kWCGMemOrigKey` 存原数组，同对象同长度平行数组一起筛）→ `memberFilterData:`（写入后直接问数据源行数校验，不对就换回改兜底）；兜底 `memberFilterRows:` + `WCGMemInstallHeightHook`（运行时换/加代理类的 heightForRow，不匹配行 0 高 + 单元格隐藏）；`memberRestore`（关页时 / dealloc 换回）。删掉 r17–r19 的 `WCGSearchMemberBar`、实例变量找原生输入框、WCCustomNavigationBar 查找、`memberNoBar`。诊断 `search member box avatar= data= path=`、`search member filter q= n=/ path=`、`search member filter data mismatch` | 8719–9180（`memberRestore` 8933）|

## r21 (0.0-7，版本号不变；Tweak.xm 共 13,468 行)
没有新开关、新设置键。1–4 在「查找聊天内容面板」`WCGlowSearchPanel` 里，5–6 在 `WCGlowPlusLongPressEnabled` / `WCGlowPlusSwipeClearEnabled` 里。新 tag：9467 主面板自己的搜索胶囊、9468 它里面的输入框（都在面板容器里，和 ⚙ / ✕ 同层）。r20 的 `gWCGSearchFitBusy` @finally 复位保留。

| 功能 | 位置 |
|---|---|
| 「+」重新找 `WCGPlusFind`：(a) attachmentButton / `_attachmentButton`（KVC、实例变量，任何 UIView）→ (b) target-action 含 onAttachmentModeChangeButtonClicked: 的 UIControl → (c) accessibilityLabel「更多功能」/ More → (d) 最右边可点的控件；`WCGPlusEnsure`（didMoveToWindow + 0.6 秒后）、`WCGPlusEnsureThrottled`（MMInputToolView layoutSubviews，有按钮 1 秒 / 没有 0.3 秒一次）；找到的视图换了就装新的，`kWCGPlusR21MarkKey` 防重复；手势目标 `WCGPlusHandler`（长按直接 `WCGPushSettingsPage`，左滑直接 `WCGClearInputBoxFromToolView`，开关关着 shouldBegin 返回 NO，短按不碰）。旧的「必须 UIButton、目标是输入栏」装法删掉（hook 里旧标记分流留着）。诊断 `plus find via= cls= frame=`、`plus lp install from= via= cls= replaced=`、`plus lp fire enabled=`、`plus lp push top=`、`plus swipe clear`、找不到时一次 `plus tree`（输入栏 3 层类名 + frame） | 4362–4626、hook 4627 起 |
| 右边缘返回不接输入栏上的触摸：`WCGEdgeBackHelper gestureRecognizer:shouldReceiveTouch:`（触点在 MMInputToolView 里 → NO，诊断 `edge back skip: touch on input bar` 最多 5 条） | 13080 |
| 主面板自己的搜索框：全局状态 `gWCGSearchOwnCap/Field/VC/Bar/NativeTf/NativeHost/SC/MidY`、`WCGSearchOwnActive` | 7030 |
| `WCGSearchFixCursor` 有自己的输入框时聚焦它（原来聚焦原生输入框 → UISearchController 进搜索状态 → 原生栏跳约 105 点，就是那个「约 0.5 秒后」的自动激活），诊断 `search cursor refocus own field`；`%hook UITextField becomeFirstResponder` 里 `WCGSearchOwnBlocksNative` 挡住原生输入框拿焦点、焦点给我们的（诊断 `search own field: native focus redirected`） | 7050、4801、10337 |
| `WCGSearchOwnFieldSetup`（Restyle 里第一次 ApplyFrame 后、动画前）：量原生输入框中线锁成 `gWCGSearchOwnMidY`，建 9467 玻璃胶囊 + 9468 输入框（放大镜、占位「搜索」、清除、回车 = 搜索），`WCGSearchOwnFindSC` 找 UISearchController（navigationItem / KVC 常见键 / 类型名含 SearchController 的实例变量 / 子控制器 / 代理）。`WCGSearchOwnHideNative`：原生 UISearchBar（或类名含 SearchBar 的容器）alpha 0、不接触摸、无障碍隐藏，不移除。`WCGSearchOwnFieldLayout`：胶囊 = `WCGSearchMainCapsuleRect(c, 锁定中线)`（⚙ 和 ✕ 之间，{84,y,276,48}），子页 / 卡片时收起；BarLayout 主面板中线也用锁定值；ApplyFrame 有自己搜索框后不再按原生输入框重新量整页上移量；SheetLayers/SetTY 带上胶囊（开关动画、右滑）；FitRow / SheetField 主面板改为只藏原生栏。诊断 `search own field setup mid= cap= bar= tf= sc= updater= active=`、`search own field +1s cap= want= native= nativeAlpha= active= fr=`、`search native bar hidden cls= frame= sc=` | 10148–10474 |
| 文字转发 `WCGSearchOwnForward`：设原生 searchBar.text / 输入框 text；输入框上挂着搜索栏的 EditingChanged 动作就发这个事件（和打字一样，path=native），否则调代理 `searchBar:textDidChange:` + `updateSearchResultsForSearchController:`（path=delegate/updater），都没有就发事件 + 通知（path=action）；UISearchController 有结果更新器且没激活、字不为空 → 先 `hidesNavigationBarDuringPresentation = NO` 再激活（原生栏透明、布局锁住）。回车 `searchBarSearchButtonClicked:`。诊断 `search own field q=<长度> results=<可见表格/集合视图总行数> path= act= active= submit=`（0.5 秒后记最后一次，每次打开最多 40 条） | 10234 |
| 笔记 Flutter `WCGSearchNoteFlutterClear` 模式 A/B（每个 FlutterView 定一次）：A = 正片叠底加在 FlutterView 外层（fv.superview），用 `CAFilter filterWithType:`（没有就字符串），条件：浅色模式、有 CAFilter、filterTypes 含 multiplyBlendMode（或查不到）、图层响应 setCompositingFilter:、能读回；否则 B = FlutterView 左右各缩 10 点 + 20 点连续圆角（fv 就是根视图时改用圆角遮罩）。诊断 `search note flutter mode=A|B why= host= filt=` | 8909 起函数，8991 |
| 图片标签 / 「本周」玻璃胶囊 `WCGSearchLabelChipsGlass`（卡片页 refresh，0.3 秒节流）：类名含 ImgLabelList 的视图里 22–48 高的标签 → `WCGSearchLabelChipStyle`（`WCGSearchGlassCapsule` 垫底，r17 已垫过就复用；同尺寸背景图藏掉；`WCGSearchLabelChipAbsorbBg` 把微信设的底色并进玻璃当淡色，标签底色换成几乎透明的记号色以便看出选中态变化；浅色模式近白文字改 labelColor）；「本周」以及分组标题里 ≤12 字的标签 → `WCGSearchWeekChip`（标签后面垫按文字宽 +24 的胶囊）。诊断 `search label chip glass n= lists=`（数量变了才记，最多 8 条） | 8491–8660，调用 9863 |
| 成员消息页头像：`WCGImageNonEmpty`（8×8 采样有不透明像素）、`WCGLayerImage`、`WCGMemHeadImageR21`（UIImageView 子视图 → layer.contents（含 2 层子图层）→ 截图 → r20 老办法，都要非空）；memberNav 里没读到每 6 帧 / 一滚动重读，读到后 10 秒内换图也跟（截图不替换已有的）。诊断 `search member avatar via= size= first=` | 9357–9420、memberNav |
| 成员消息页数据：表格 0 行时先不扫（最多等 2 秒）；扫时 0 行、后来有行就重扫（最多 4 次，筛选中不扫）；候选对象再往下一层（数据源/逻辑对象的普通对象实例变量，最多 40 个）；候选实例变量和类名记一次。筛选规则不变（按输入筛、清空全部恢复，行数校验后的兜底保留）。诊断 `search member cands rows= owners= arrays= Owner.ivar(类 n= el= txt=)`、`search member rescan rows= data= path=` | 9481 `memberScanData`、9760 |

## r22 (0.0-7，版本号不变；Tweak.xm 共 14,090 行)
没有新开关、新设置键（全在「查找聊天内容面板」`WCGlowSearchPanel` 里）。新 tag：9469 卡片自带的不透明底、9470 右滑/返回时垫的上一页截图、9471 笔记模式 B 的阴影层（都不在 9431–9466 跳过区间里，清底函数会看到它们，但它们本来就是透明底/图片）。r20 `gWCGSearchFitBusy` @finally 复位、r21 自己的搜索框 9467/9468、「+」重新找、玻璃胶囊、成员头像、右边缘返回跳过输入栏都保留。不碰 RoomContactSelectViewController，全屏图片/视频查看器照旧原生。

| 功能 | 位置 |
|---|---|
| 1 主面板胶囊：`WCGSearchOwnPlaceholderFit(animated)`：没字且没在编辑 → 输入框宽 = 放大镜 + 占位字宽 + 6，在胶囊里水平居中（竖直本来就居中）；编辑中或有字 → 铺满（{6,4,w-16,h-8}）、文字和光标靠左。状态变化时 0.22 秒动画（EditingDidBegin / EditingDidEnd / EditingChanged 触发），`WCGSearchOwnFieldLayout` 里无动画幂等调用；胶囊上加点按手势 `capTap:`（输入框变窄时点空白处也聚焦）。诊断 `search own placeholder centered= tf= cap= anim=`（每次打开前 12 条） | 10554、`WCGSearchOwnTarget`、Setup |
| 2 套进卡片的聊天页（只在 `isEmbedChat` = plain + `WCGlowSearchLocateEmbed` + BaseMsgContentViewController，正常打开的聊天页不经过）：内容层铺满整张卡片 P（不再从顶栏 68 点下开始 → 顶栏那条灰玻璃底没了，只剩浮着的玻璃按钮），四角圆；`chatTopClear`（viewDidLayoutSubviews + 每次 refresh/tick）：iv 下 3 层内、顶部 ≤4 点、整宽、30–140 高、父视图是 iv 或 MagicEmojiLayoutObserverView 的 UIVisualEffectView，以及顶部类名含 ScrollEdgeEffect / BarBackground 的 → hidden + alpha 0；最大的整宽 UITableView 上沿拉到卡片顶，contentInset.top 补到 adjustedContentInset.top = 74 − 表格顶（第一条消息在顶栏下 6 点），verticalScrollIndicatorInsets.top 跟着，表格里的 ScrollEdgeEffect 也藏。诊断 `search chat top cleared n= inset= table=`（n/inset 变了才记，最多 6 条） | 10201 / 10202、viewDidLayoutSubviews |
| 3 笔记 Flutter：`WCGSearchNoteFlutterClear` 改为返回 CGFloat（模式 B 的上收量）。setViewOpaque:NO 后读回 `viewOpaque`；根视图、98 点那条、FlutterView 及 layer.opaque = NO，CAMetalLayer（类名含 Metal 的子图层）opaque = NO。A（有 multiplyBlendMode 才用）不变；否则 mode=pending，0.6 秒后 `WCGNoteFlutterWhite`（24×48 位图上 drawViewHierarchyInRect afterScreenUpdates:NO，6 个边缘点 ≥240 且 α≥250 过半 = 白；全透明 = 拍不到当白）→ 不白 = clear（不再动）/ 白 = B：FlutterView 左右各缩 10（WCGSetFrameKeep）、CAShapeLayer 遮罩 20 点圆角、顶部那条（根视图下 y≤4、40–140 高的整宽视图下沿）切掉、底部留 10，FlutterView 下面 9471 阴影层（opacity 0.10、radius 12、offset 0,3，shadowPath）；卡片页 `noteCut` → `fitInner` 把整页上收 cut−8（只留 8 点）。诊断 `search note flutter clear opaque= viewOpaque=`、`search note flutter mode=pending why=`、`search note flutter opaque=<viewOpaque> layer=<cls>[+Metal类] white=<0/1> mode=<B/clear> why=[ snap=empty]` | 8956 / 8988、refresh、fitInner 9263 |
| 4 返回过渡：卡片推入时 FadeBegin 那张窗口截图存成 `prevSnap`（上一页的样子）；卡片 viewDidLoad 加 `cardBack`（9469：同一张聊天截图 + 同样 0.22 暗层，按屏幕对齐，静止时和下面一样），`movingViews` 含它。右滑（level 2）开始 `showPrev`：上一页满不透明度插在 cardBack 下面、暗层上面；取消弹回后 `hidePrev`；提交滑走后 `WCGSearchCardHostPopClean` → `WCGSearchCardHostPopEx(clean=YES)`：盖当前截图、无动画 pop、0.05 秒后直接拿掉（`WCGSearchFadeEndQuick`，不交叉淡入）。成员消息页 ‹ 走 `slideBack`（卡片 0.26 秒滑出露出上一页，再 clean pop）。系统动画 pop：`%hook UINavigationController popViewControllerAnimated: / popToViewController:animated:`（animated）、卡片 viewWillDisappear / 被露出的 viewWillAppear → `WCGSearchPopTransitionWatch`（只认面板相关导航 `WCGSearchNavInPanel`；每个过渡一次）：containerView 下 2 层内类名含 ParallaxDimming/DimmingView 的 hidden+alpha 0（里面阴影图也藏）、`_UI…Shadow…` 藏；alongside 里再做一遍；取消时卡片 `hidePrev`、成员筛选重做。诊断 `search pop transition clean dim= shadow= via=card prev= cls=`（自己的 clean pop）、`search pop transition clean dim= shadow= via=pop/popTo/host/reveal interactive= cancelled=` | 8899、10284 / 10297、11759 / 11800、hook 13335 |
| 5 轻震：`WCGSearchSwipeBack` 开始时 `UIImpactFeedbackGenerator(Light) prepare`，commit 时 `impactOccurred`（所有 level，含主面板右滑关），取消不震；系统跟手 pop 完成（`initiallyInteractive` 且没取消）也震。诊断 `search pop haptic via=swipe level=` / `search pop haptic via=interactive <via>` | 11712、Watch completion |
| 6 关闭：`WCGSearchSheetCloseAll`（✕、右滑关、卡片页 ✕ 回面板后）和下拉关闭都先 `WCGSearchSheetPreClose`：自己播收起动画（浮现 0.94/+30/淡出；弹簧 1.03→0.8；下拉 = 从手指位置再 +40、0.94、淡出；暗层、玻璃一起淡出），完了 `gWCGSearchPreClosed = YES`、保持 `gWCGSearchSheetAnimating`，才调微信「取消」；dismiss hook 看到 preClosed 不再播：聊天截图（打开时垫在容器最底下那张）这时才盖到窗口最上面，`dismissViewControllerAnimated:NO`，完成回调里（0.6 秒兜底）`WCGSearchCloseToChatNav(presenting 的导航)`：从上往下找 BaseMsgContentViewController → `popToViewController:animated:NO`，没 pop 掉下一轮重试一次，截图再过两轮去掉；找不到才走老办法（记下的聊天页 / pop 一层）。1.2 秒内微信没来关就自己无动画关（`search close fallback: wechat cancel did not dismiss`）。r18 的 `WCGSearchCloseUnderlay`（插到暗层正下面，日志 below=dim）删掉，换 `WCGSearchCloseUnderlayBottom`（已经在容器里就不动，不在才放到 index 0）。诊断 `search sheet close anim=<0/1>` / `anim=drag ty=`、`search close underlay kept bottom / added bottom`、`search close target=<cls> popped=<n> anim=<fade/spring/drag> top=<cls>`、`search close target retry`、`search close land fallback` | 11359 / 11425、12078、dismiss hook |
| 7 成员消息页数据：`WCGMemReadKey`（响应选择器就 KVC，否则按实例变量名 / 下划线名读对象类型实例变量）、`WCGMemItemTextVia`：直接键 m_nsContent / m_nsMessage / m_attrString / m_nsDetail / content / detail / msgContent / text / summary，再进一层 m_msgWrap / msgWrap / m_wrap / wrap / messageWrap / m_oMsgWrap / message / msg / msgData 读 m_nsContent / m_nsPushContent / …；去掉「wxid:\n」前缀，像 XML 的最后才用；`gWCGMemTextVia` 记用的键。`memberScanData`：m_arrMsg 第一个元素的实例变量名和类记一次（`WCGMemIvarDump`），候选里实例变量名 m_arrMsg 优先。筛选照旧（原数组留着、筛后的 NSMutableArray 写回 m_arrMsg、reloadData、清空换回、写后行数校验不对就回兜底）。诊断 `search member el ivars MainFrameCellData: …`、`search member data via= n= hit=- txt= (scan …)`、`search member data via=<key> n=<count> hit=<n>` | 9422–9500、9712 |

## r23 (0.0-7，版本号不变；Tweak.xm 共 14,433 行)
r22 之上的小修，三处，全在「查找聊天内容面板」`WCGlowSearchPanel` 里。没有新开关、新设置键。新 tag：9472 右滑时重建的上一页玻璃层（9470 仍是上一页截图，只在主面板 / 兜底时用）。不碰 RoomContactSelectViewController，正常打开的聊天页不变。

| 功能 | 位置 |
|---|---|
| 1 套进卡片的聊天页顶部那条模糊：r22 日志 `n=0 inset=74`，树里 `MagicEmojiLayoutObserverView(424x824) > UIVisualEffectView(424x90)`。424x824 正是卡片内容大小，即聊天页根视图（或同大的子视图），那条模糊在第 1 层、条件本该满足；r22 漏掉是因为它靠一次通用遍历（从 iv 后进先出、往下 3 层、最多 300 次出栈，表格跳过但集合视图 / 输入栏 / 表情面板不跳过），后面兄弟视图的子树把预算先用完，没轮到那条模糊（设备日志不能 100% 区分是这个还是层级更深，新诊断的 parent= 会说明）。`chatBandHide:parent:`：先认 MagicEmojiLayoutObserverView（iv 自己，或从 iv 按层 BFS 找，≤6 层、≤600 个，跳过表格/集合视图，找到缓存在 `chatEmo`），只看它的直接子视图：UIVisualEffectView、frame.origin.y ≤ 1、宽 ≥ 父视图 90%、高 60–130 → hidden = YES + alpha 0（只在值不对时写）。`chatTopClear` 先调它（r22 的遍历留着管导航栏底 / ScrollEdgeEffect / 表格）；第一次找到时运行时给这个类的 layoutSubviews 加一层（`WCGEmoLayoutInstall`，类自己没实现就 class_addMethod 调父类，否则 method_setImplementation 调原实现），每次布局后只在当前卡片是套进来的聊天页、且视图在卡片内容层里时再藏（`WCGEmoLayoutAfter`）；卡片 viewDidLayoutSubviews / 每帧 refresh 照旧，viewDidAppear 后 0.3 / 1 秒再做一次。诊断 `search chat top cleared n= inset= table= band=<found/none> parent=<cls>`（n/inset/band 变了才记，最多 8 条）、`search chat band layout hook cls=` | 10412 / 10452、8865、viewDidAppear 10364 |
| 2 成员消息页数据（ChatRoomMemMsgListViewController.m_arrMsg，元素 MainFrameCellData）：`WCGMemLabelField`：按名字找实例变量（`_m_textForMessageLabel` / `_m_textForNameLabel`，再不带下划线），类型 '@' 才 object_getIvar，要 NSString / NSAttributedString（.string）；读不到且响应选择器才 KVC `m_textForMessageLabel` / `m_textForNameLabel`（@try）。`WCGMemItemTextVia` 第 0 层最先试这两个，r22 的键都留着作后备。筛选 `WCGMemItemMatches`：消息文字或名字任一包含关键字（不分大小写），两个都没有才用老键。完整拷贝、reloadData、写回后行数校验、兜底照旧。`m_nsRealUsrName` 没用（是 wxid，不拿来匹配）。诊断 `search member data via=<键> n= hit=` 在写回前就记（行数校验失败回兜底时也有），via 例如 `_m_textForMessageLabel` | 9600、9661、memberFilterData 10008 |
| 3 面板右滑返回：r22 上一页用整窗截图（9470），截图拍不到 UIVisualEffectView 的实时模糊，右滑时上一页模糊弱、聊天里的图和绿气泡更清楚，松手 pop 后真面板回来又变重，背景「跳」一下。改为：(a) 上一页是卡片页（`host.prevHost` = 推入时的当前卡片）：右滑开始把它真正的 view 临时插到当前卡片的 cardBack 下面（frame = 整页、transform 复原、alpha 1），真玻璃、真内容、实时模糊；提交 = 无动画 pop，导航自己把这个 view 收回去，`popCover` 让 clean pop 不再盖截图；取消 / 跟手 pop 取消 → `hidePrev` 把它拿掉、frame 复原。(b) 上一页是主面板（卡片显示时它的视图不在屏幕上，拿不来）：推入时 `WCGSearchCardHostCapturePrev` 记下主面板大玻璃 gWCGSearchSheetBg 和内容（搜索页、把手、‹ ✕、搜索胶囊、⋯）里每块 UIVisualEffectView：同一个效果对象（不拷贝）、窗口坐标、圆角（面板 40）、maskedCorners、alpha、底色、描边；内容截图在这些 effect 临时置空时拍（afterScreenUpdates:YES，只有内容），拍完放回同一个对象。右滑时 9472 层里按记录重建真 UIVisualEffectView（玻璃下面是卡片页同样的聊天截图 + 0.22 暗层），内容截图 9470 叠在上面；提交时 `popCover` 把聊天截图 + 暗层 + 这层整组搬到窗口上（不用截图），pop 后 0.05 秒拿掉。(c) 都没有才用 r22 整窗截图。不加暗层、阴影、交叉淡入。诊断 `search pop backing live=<0/1> effect=<cls> snap=<0/1>`（live=1 带 prev=<类>；live=0 带 glass=<块数> r=<圆角>；兜底 `effect=none snap=1 full=1`） | 8763–8860、showPrev 10541、hidePrev 10595、popCover 10609、PopEx 9047、push hook 13569 / 13613 |

## r24 (0.0-7，版本号不变；Tweak.xm 共 14,820 行)
r23 之上两处，全在「查找聊天内容面板」`WCGlowSearchPanel` 里。没有新开关、新设置键、新 tag。不碰 RoomContactSelectViewController（同步样式那条路按表格所在控制器类名含 RoomContactSelect 跳过），正常打开的聊天页不变，r23 的右滑实时玻璃、成员筛选、顶部模糊 layoutSubviews 钩子都保留。

| 功能 | 位置 |
|---|---|
| 1 点搜索结果进来的聊天页（r22 日志 `search sub page push BaseMsgContentViewController on MainFrameNavigationController (elsewhere)` → `search sub page card push`）走的是 r14 通用卡片路径：没有 embed，`chatTopClear` 不跑，通用子页的行玻璃（9440，树里 ChatTableViewCell 下 UIView(424xH) > UIView(404xH-6)）垫到每一行。改为：卡片页新属性 `embedForce` / `embedVia`；`isEmbedChat` = BaseMsgContentViewController 且（`embedForce` 或 r22 的 plain + 定位进面板开关）。r14 通用卡片推入时 vc 是聊天页 → `embedForce = YES`，via = 3 秒内点过搜索结果就 `result` 否则 `card`；r16 更深推入的聊天页也设 `embedForce`、via=`deep`。于是同一套：内容层铺满卡片、四角圆、r23 顶部模糊（含 `WCGEmoLayoutAfter`，去掉了 plain 条件）、导航栏底 / ScrollEdgeEffect、表格拉到顶 + inset。refresh 里通用子页那一整段（SheetClear / CardTablesClear / SheetRows / SheetField / Chips / LabelChipsGlass / memberNav / ClearWhite / Note Flutter）和 viewDidLayoutSubviews 的 memberNav 在 `isEmbedChat` 时不做；`WCGSearchViewInOurHost` 遇到属于套进来的聊天页的 9456 返回 NO（UITableViewHeaderFooterView 钩子不清它的分组标题，`WCGSearchContentIsEmbedChat`）。result / card 路径不是 plain，所以 cardBack（9469）和面板右滑返回（r23 实时玻璃）照旧有；deep 路径仍是 plain（和 r22/r23 一样没有右滑）。诊断 `search chat via=<deep\|card\|result> embed=1` | `embedForce` 8842、`isEmbedChat` 10514、r14 推入 13845、r16 推入 13793、`WCGSearchContentIsEmbedChat` / `WCGSearchEmbedChatHostFor` 10881 / 10887、refresh 10411 |
| 点搜索结果记时间：`WCGSearchResultTapInstall`（`WCGSearchSheetRestyle` 一开始调一次）运行时包 `WCSearchController -didSelectSearchResultForMessageWrap:indexPath:arrKeyword:`，只在方法存在、返回 void、三个参数都是对象（'@'）时才包（类自己没实现就 class_addMethod 调继承的，否则 method_setImplementation 调原实现），只记 `gWCGSearchResultTapAt`，只影响日志里的 via。诊断 `search result tap hook installed` / `... skip: no method` / `... skip: types` | 8698、12449 |
| 聊天页底色 `chatBgClear:`（`chatTopClear` 每次最后调，带上找到的表格）：行玻璃 `WCGChatRowGlassRemove`（9440 的 backgroundView / selectedBackgroundView 拿掉，`WCGSearchRowInset` 挪过的 contentView 子视图按 kWCGOrigFrameKey/kWCGSetFrameKey 换回原 frame 并清掉记号）；表格底色、表格 backgroundView 底色、表格往上到聊天根视图的容器底色 → 透明；可见单元格 / contentView 底色 → 透明。高亮：出现后 1.6 秒内只有一行是这个颜色（≥3 行时）的不动，layer / contentView.layer 有动画的不动，过了 1.6 秒还留着的清掉。输入栏：在聊天根视图里按层找 `MMInputToolView`（≤6 层、≤600 个，不进表格 / 集合视图，缓存在 `chatTool`，每 6 帧最多找 40 次）；它自己底色、它下面 1–2 层整宽（≥90%）的底（`WCGChatBarBgClear`：空 UIVisualEffectView / 有图没子视图的 UIImageView 藏，其余清底色）、往上最多 4 层整宽容器底色及容器里它这一截以下的整宽底、它所在大层里在它下面且不高于 3 倍的整宽底条；`WCGChatBarKeep` 跳过 UIControl / UITextView / UILabel / 类名含 TextView、TextField、Button 的。`chatCellClear:`（UITableViewCell layoutSubviews / didMoveToWindow / prepareForReuse 里，`WCGSearchEmbedChatHostFor`）：行玻璃马上拿掉，1.6 秒后底色马上清。诊断 `search chat cell bg cleared n= rowGlassRemoved=<累计> bar= tool=<类> early=`（n/rowGlass 变了才记，最多 8 条） | 8731–8780 helpers、10637、10726、`chatTopClear` 10626 |
| 2 主面板搜索结果列表同步样式：`WCGSearchSheetRows` 的表格单元格那段抽成 `WCGSearchRowsTableCell`（新垫行玻璃返回 1），兜底那一遍（`WCGSearchSheetKeep` 0.25 秒）在主面板根视图上新垫了行就记 `search result late restyle n=`（最多 40 条）。`WCGSearchResultTable`（主面板 vc.view 在窗口里、表格在它下面、开关开、不是 RoomContactSelect，结果缓存在表格上）。`WCGSearchResultStyleCell(cl, tv, light)`：单元格 / contentView 底色透明、非 9440 backgroundView 去掉、`WCGSearchGridRef` + `WCGSearchRowsTableCell`，做过记尺寸（kWCGResDoneKey），light（表格每帧布局）同尺寸做过的只看底色。`WCGSearchResultTableKeep`：表格底色透明、backgroundView 去掉、到主面板根视图之间 ≥60% 宽 ≥16 高的容器底色透明，再做可见行。钩子：`UITableView layoutSubviews`（有 reloadData 记号 → via=reload 全做，否则 via=willDisplay light）、`setBackgroundColor:`（主面板表格写透明）、`reloadData`（记号 + 表格底）、`insertRowsAtIndexPaths:withRowAnimation:` / `endUpdates` / `performBatchUpdates:completion:`（via=reload）；`UITableViewCell layoutSubviews` / `didMoveToWindow`（via=willDisplay）、`prepareForReuse`（via=reuse）、`setBackgroundColor:`（主面板结果行写透明）。`gWCGResBusy` 防重入。诊断 `search result cell styled via=<willDisplay\|reload\|reuse> n=`（同一轮合并，每种一条，最多 60 条） | 8166、8258、14550–14650、hooks 14650 起 |

## r25 (0.0-7，版本号不变；Tweak.xm 共 15,371 行)
r24 之上六处，全在「查找聊天内容面板」`WCGlowSearchPanel` 里。没有新开关、新设置键。新 tag：9473 卡片聊天页输入栏按钮后面的圆玻璃、9474 输入框后面的胶囊玻璃。不碰 RoomContactSelectViewController，正常打开的聊天页不变（输入栏玻璃只在往上有 9456 且卡片 isEmbedChat 时装，离开就全部换回），r23/r24 的右滑实时玻璃、成员筛选、结果列表同步样式都保留。

| 功能 | 位置 |
|---|---|
| 1 聊天页顶部灰条（deep/card/result 都是）：r24 日志 `band=none parent=none`，类名是 Swift 改编名 `_TtC6WeChatP33_…28MagicEmojiLayoutObserverView`。`WCGIsEmoView`（`object_getClass` 的类名 containsString:@"MagicEmojiLayoutObserverView"）；`chatBandHide:` 先看 iv，再从卡片内容层 9456 按层找（≤8 层、≤1500 个），条件放宽为直接子视图及再下一层的 UIVisualEffectView、顶 ≤4、宽 ≥80%、高 30–160 → hidden + alpha 0，记 `chatBandCls`；`WCGEmoLayoutInstall(object_getClass(emo))`，已装的类记在集合里（不再是一个全局 BOOL）。新 `chatTopResidue:`：emo / 聊天根视图自己的底色清掉，它们的直接子视图（再下一层）里顶 ≤4、宽 ≥80%、高 ≤160 的：空 UIVisualEffectView 藏、没子视图的有图 UIImageView 藏、里面没有控件/文字的普通视图清底色；UIControl（5 个玻璃 UIButton）、UILabel、滚动视图、9431–9474 不碰。refresh 开头在还没藏掉时单独先跑一次 `chatTopClear`（不受后面步骤异常影响）；`WCGEmoLayoutAfter` 也做 residue。诊断 `search chat top cleared n= band=<cls> parent=<cls> inset= table=`（band/parent 变了单独记，最多 8 条）、`search chat top residue cleared n= cls=`（最多 6 条） | 9005 / 9014、`chatBandHide:` 10764、`chatTopResidue:` 10820、refresh 10590 |
| 2 卡片聊天页液态玻璃输入栏：`WCGChatInputGlassApply`（`chatBgClear` 找到输入栏后每次 refresh + `%hook MMInputToolView layoutSubviews` 经 `WCGChatInputGlassHook`，面板没开过直接返回）。`WCGToolInPanelChat`：往上有 9456 且 `WCGSearchContentIsEmbedChat`。输入栏下 1–2 层 24–56 点、近正方形、看得见的 UIButton（语音 / 表情 / +）后面各插一个圆 UIVisualEffectView（9473，`WCGLiquidGlassEffect` 没有就 SystemThinMaterial，边长 max(36, 按钮)，不接触摸，跟按钮显隐）；按钮本身、手势、动作（按住说话、表情/+ 面板、+ 长按 r21）不动。`WCGInputGrowView`（getGrowTextView / textView / _textView，UITextView 往上找 GrowTextView）后面插胶囊（9474，frame = 它的 frame，圆角 min(h/2, 20)，多行时跟着长高）；白底：MMGrowTextView 底色透明、`_backgroundView`、fakeTextBackgroundView、InnerShadow、它里面整宽的底图 alpha 0，UITextView 底色透明。改之前的 alpha / 底色记在输入栏（`NSMapTable` weak→strong），不在面板聊天页时 `WCGChatInputGlassOff` 全部换回、玻璃拿掉。`WCGChatBarKeep` 跳过 9473/9474。诊断 `search chat input glass btn= field= grow= h=`（变了才记，最多 6 条）、`search chat input glass off (left panel chat)` | 11306–11450、hook 4659、`chatBgClear` |
| 3 列表文字跳（主面板结果、ChatRoomMemMsgListViewController、MsgBrowserTabController 文件/链接/笔记/音乐）：删掉 r17 `WCGSearchRowInset` 的全部挪动（内容左右 14 点缩进、时间标签竖直居中、`WCGLooksLikeTimeText`），不再写微信子视图 / 内容层 frame。`WCGSearchRowRestore`：每个单元格一次，内容层下 4 层里还记着 kWCGSetFrameKey/kWCGOrigFrameKey 且当前就是我们写的 frame 的换回原 frame，记号清掉。行玻璃 9440 照旧是单元格 bounds 左右各缩 10 的 backgroundView，内容位置全由微信排；不加位移（shift=0，日志里 L= 是微信内容离单元格左边多少，留给以后判断是否要加一次性位移）。格子行（图片与视频）的变换不变。诊断 `search result cell layout stable shift=0 moved= cls= cell= cv= L= glass=10`（每种单元格类一条，换回过 frame 另记，共最多 20 条） | 7927 / 7950 |
| 4 右滑返回收尾闪：`WCGSearchFadeEndQuick`（0.05 秒后直接拿掉）删掉，clean pop 改 `WCGSearchPopEndSwap`：pop 后马上 `WCGSearchPopEndPrepare`（导航顶上那页的 view；回主面板时还有面板根视图、它的容器、大玻璃 → 取消隐藏、nav.view / 各自 layoutIfNeeded），下一轮 `WCGSearchPopEndSwapTry`：上一页在窗口里、没隐藏、alpha>0.01、有尺寸才收（不行每 1/60 秒再看，最多 8 次），在一个 CATransaction 里 0.12 秒淡出、完成块里拿掉垫的那组（主面板重建玻璃组 / 整窗截图）。实时真视图（live=1）没有垫的，只记日志。取消照旧 `hidePrev`。诊断 `search pop end swap gap=<0/1> bgMatch=<live/1/0(记录/当前)/snap/na> wait=<帧> cover= prev=` | 9194–9235、PopEx 9243 |
| 5 子页比主面板白：`subBgMatch`（卡片 refresh 里非 plain、非聊天页）：卡片玻璃 self.bg 用主面板 gWCGSearchSheetBg 同一个 effect 对象，底色 / contentView 底色 / alpha 一样；卡片自带底 9469 有图时它的 systemBackground 底色去掉；内容层底色去掉；子页树里（≤5 层、不进单元格 / 表格里面）宽 ≥90%、高 ≥30% 的白或半透明白底（`WCGIsWhiteishAny`）去掉，表格 / 集合视图自己的白底去掉；底部（贴内容层下沿、宽 ≥90%、高 30–140）的 UIVisualEffectView 只在里面没有控件 / 文字 / 有图图片 / 类名含 Button 的视图时 hidden + alpha 0，外面只包它一个的那层清底色。诊断 `search sub page bg match effect=<cls>(=main) tint= extraRemoved=<累计> bottomHidden= cls=`（变了或有新清掉的才记，最多 8 条） | 10961、refresh 10658、8760 |
| 6 笔记页：模式 B 白卡片左右按卡片内容层 9456 里看得见的那段算（和 FlutterView / 根视图的交集，各留 10），不再按 FlutterView 自己的宽（比卡片宽时右边被切），诊断 `search note flutter frame sym of= card= fv=`（最多 4 条）。右上（‹ 和 ✕ 中间）那个空玻璃圆：`WCGBarImageEmpty`（有位图才 8×8 采样，SF 符号 / 矢量当不空，结果记在图上）+ 标题去空白；空的就用 SF `ellipsis`，动作照旧（`right` → item / 微信自己画的按钮），`WCGSearchItemHasAction` 一个动作都没有就不显示；诊断 `search sub page right btn empty -> ellipsis/hidden action= cls=`（每页一次）。数据摸底 `WCGNoteDataDiag`（WeNoteFlutterViewController 出现 1.2 秒后一次，不原生渲染）：`search note data cls= ivars=名:类型(值类),…`（到 UIViewController 为止各层），之后最多 5 条 `search note data item cls=<值类 [n= el=]> name=<类.实例变量/属性> keys=<元素或值的实例变量名 / 字典键>`，名字含 note/fav/item/data/content/message，数组 / 有序集 / 集合 / 字典进一层；每条 ≤890 字 | 9452、10604、9571、8442 / 8458 |

## r26 (0.0-7，版本号不变；Tweak.xm 共 16,718 行)
r25 设备诊断（iOS 26、440 宽）之上九处。新开关 3 个（都默认关）：tag 54「笔记原生显示」`WCGlowSearchNoteNative`（聊天页与会话列表组，依赖查找聊天面板）、tag 55「新消息提示玻璃」`WCGlowNewMsgPillGlass`（同组）、tag 56「边缘返回用系统过渡」`WCGlowEdgeBackNative`（通用组，依赖右边缘左滑返回）；读取函数在 474 一带（`WCGNoteNativeEnabled` 定义在 9914），`WCGSwitchStatesString` 带上 54/55/56。新 tag：9476 笔记原生滚动视图、9477 新消息胶囊玻璃。r26 跳过区间按 9431–9480 算（内容层 9456 例外）。不碰 RoomContactSelectViewController；所有旧开关、设置键照旧。

| 功能 | 位置 |
|---|---|
| 1 主面板自己的搜索框：`WCGSearchOwnPlaceholderFit` 编辑中（第一响应者）不管有没有字：leftViewMode=Never + 放大镜 hidden、占位 attributedPlaceholder 清掉（原值存 `gWCGSearchOwnPlaceholderSaved`）、输入框 {14,4,w-24,h-8} 光标靠左、进编辑不带动画；不编辑：放大镜、占位放回，没字居中 / 有字靠左（同 r22）。状态 0 靠左 1 居中 2 编辑中。诊断 `search own placeholder centered= editing= tf= cap= anim=` | 12752 |
| 2 面板列表行（主面板结果、ChatRoomMemMsgListItemView、MsgBrowserCell…，有 9440 行玻璃的）：内容右移 14、时间左移 14 并竖直对齐单元格 midY、右侧其他小东西（缩略图）左移 14、文字宽度收到时间左边 6 / 行玻璃右边 14。幂等：`WCGRowBaseFrame`（kWCGRowBaseKey 微信给的 base、kWCGRowSetKey 我们写的；当前 == set 就沿用 base，否则当前就是新 base），永远 base + 偏移。`WCGRowOffsetInstall` 运行时给单元格真实类、行内容视图真实类（非 UI/_UI 前缀，跳过 KVO 子类）的 layoutSubviews 加后置（%orig 之后 `WCGRowOffsetAfterLayout`），`WCGSearchRowInset` 里 `WCGRowOffsetEnsure` 装好并立刻排一次。不动 contentView frame / 宽度。行不在面板（没 9440 / 面板关）或聊天行玻璃拿掉（`WCGChatRowGlassRemove`）时 `WCGRowOffsetRestore` 换回 base。r25 的 `WCGSearchRowRestore` 留着（旧 r17 记号）。诊断 `search row inset applied cls= cell= base= set= reuse=<沿用数>/<总数> time= midY=`（每个 base 类 3 条、共 30 条）、`search row layout hook cls=` | 8002–8200、调用 8206 |
| 3 套进卡片的聊天页顶部：`chatTopGeom:`（chatTopClear 里在 chatBandHide 之后、`WCGEmoLayoutAfter` 也调，即 MagicEmoji 父视图真实类的 layoutSubviews 补丁里再做）：从卡片根视图按层走（≤10 层、≤2500 个，表格 / 集合视图不进，9431–9480 除 9456 外整枝跳过），换到内容层坐标顶 <130（≥ −40）、宽 ≥70%、高 ≤220、里面没有按钮 / 文字 / 我们玻璃的：UIVisualEffectView 或类名含 Backdrop/BarBackground/ScrollEdge/Pocket/Shadow → hidden + alpha 0；有图没子视图的 UIImageView → hidden；其他 → 底色 / layer 底色清掉。UIControl（5 个玻璃按钮）、UILabel、UITextView、滚动视图本身、emo / 根视图 / 内容层自己不碰；顶部的宽滚动视图 iOS 26 `topEdgeEffect` 设 hidden（`WCGScrollTopEdgeHide`，运行时）。不走微信全局导航栏。诊断 `search chat top cleared n= list=<cls@frame,…≤6>`（变了才记，≤8 条）、一次性 `search chat top dump | 层:类{frame} h= a= bg=`（顶 <130 的全部，≤80 条，按 1400 字分行） | 11385、chatTopClear 11451 |
| 4 卡片聊天页玻璃输入栏：门槛 `WCGChatInputGate`：当前卡片 isEmbedChat 且（输入栏就是 chatBgClear 找到的 `chatTool` → host / `baseMsgContentViewController == inner` → vc / 在聊天页视图里 → view），都不是再看老的 9456 祖先（content）；chatBgClear 里直接 `WCGChatInputGlassApplyEx(tool, @"host")`，找输入栏先问聊天页（inputToolView 等键）再从聊天页视图按层找（≤8 层，要在窗口里，不在窗口的不缓存成功）。按钮按位置认：输入栏下 ≤3 层看得见的控件（高 20–60、宽 20–70，和输入框同一行），+ = `WCGPlusFind`（不在候选里也加进来，最右边优先），最左（在输入框左边）= 语音，+ 左边那个（在输入框右边）= 表情；只这三颗垫圆玻璃 9473（别的以前垫的拿掉），按钮自己的底色清（记原值）。输入框胶囊 9474、白底处理同 r25。窗口外 / 门槛不过照旧 `WCGChatInputGlassOff`。诊断 `search chat input glass btn= field= gate=<host/vc/view/content> voice= emoji= plus=<类>(<via>) cands= grow= h=`、`search chat input glass skip gate= win=0` | 12392 / 12411、chatBgClear |
| 5 笔记原生显示（tag 54，只在面板卡片里）：`noteNativeTick:`（refresh 里 NoteFlutterClear 之后）。数据 `WCGObjGet`（实例变量 名/_名/m_名/_m_名，对象或数字装箱；再有无参 getter 才 KVC）：`_favItem._dataList` → `_dataWrap.m_dataList` → 控制器 / dataWrap / favItem 的 `m_lazyDownloadDatas`；元素有子列表（dataList/subDataList/recordDataList/…）就展开（`WCGNoteCollect`，≤2 层）。每项 `WCGNoteItemModel`：类型 dataType/type、标题 dataTitle/title、描述 dataDesc/desc、发送人 chatName/…、格式 dataFmt、大小 fullSize/dataSize/…、本地路径 / 缩略图 → text / file / image / video。内容层里建 9476 透明 UIScrollView：发送人变了加一行「名字:」、文字 UILabel（长按复制 + 轻震 + 「已复制」）、文件 72 高玻璃卡片（doc.fill 绿图标、名字、`IPA · 123.43MB`）、图片 / 视频有本地文件就缩略图（否则「[图片]」「[视频]」）。FlutterView 藏（每次 refresh 保持），标题空时写「笔记」。打开：控制器各层、`m_affDelegateLogic`、`m_flutterInstance` 上名字含 open/File/Attach/preview 的选择器都记日志，只挑「一个对象参数、名字含 open/preview」的按 item/data/file 打分，点文件 / 图片时传元素对象调用；没有 / 失败 → 拿掉原生视图、FlutterView 放回、提示「已切回原笔记页」（这一页不再建）。读不到 / 0 项（最多试 6 次，每 20 帧）保持 Flutter 卡片。开关关 / 离开笔记页 → 拿掉并放回 FlutterView。诊断 `search note data field src= n=<原>/<展开> cls= keys=`、`search note opener cands vc(类):…`、`search note native items= types=<kind+type,…> opener=<sel/none> src= flutter=`、`search note native open sel= ok= kind=` | helpers 9908–10060、11579 |
| 6 主面板和子页同一底：`WCGSearchPanelGlassEffect`（一个共用效果对象）+ `WCGSearchPanelGlassTint`（动态色：浅 白 0.18 / 深 黑 0.22，作 contentView 底色）+ `kWCGSearchPanelGlassAlpha` 1，`WCGSearchPanelGlassApply` 主面板大玻璃（Restyle 建时）和卡片玻璃 9455（viewDidLoad）都用它，玻璃自己不加底色。`subBgMatch`：两块都再套一遍；子页整宽 ≥90%、高 ≥30% 的容器底色不管什么颜色都清（r25 只清近白）。整遍只在签名变了时跑（顶上控制器类 + 指针、根视图下 2 层子视图数、内容层尺寸、深浅色；viewDidLayoutSubviews 里内容层尺寸真变了才置脏），extraRemoved 改成这一遍的数（run= 第几遍、total= 累计）。底部那块空模糊记成 `subBottomEV`，每次 refresh 便宜地看一下，又出现就再藏。诊断 `search bg unify main=<效果>/<淡色> sub=<效果>/<淡色> alpha=<主>/<子> tint= mainBg= subBg=`（变了才记，≤6）、`search sub page bg match effect= tint= extraRemoved= bottomHidden= run= total= cls=`、`search sub page bottom effect re-hidden` | 3603、11763 |
| 7 面板里右滑返回不换截图：`prevLiveBegin`（右滑开始 / 成员页 ‹ slideBack）：(a) 上一页是卡片页（prevHost，没有就取导航里自己下面那个 CardHost，不再要求它不在窗口里）：它的 view 插到当前卡片 cardBack 下面（identity、整页、alpha 1、layoutIfNeeded、refresh 一次）；(b) 上一页是主面板（主面板视图不在窗口里、容器和卡片同尺寸、卡片在窗口原点）：presentation 容器里暗层之上的各层（搜索页、大玻璃、把手、‹ ✕、胶囊、⋯，设置小窗除外，要 identity）原 frame 搬进卡片 cardBack 下面（下面就是卡片自己的同一张聊天图 9453 + 0.22 暗层 9454），记原父视图 / 位置 / frame / alpha / hidden。跟手 `prevLiveSetP:` 视差 −0.3W·(1−p) → 0。松手：弹簧 0.35 秒阻尼 0.9（初速只接同方向），提交 = 卡片到 W、上一页到 0，`prevLiveCommitPop`：(a) 无动画 pop（popCover 跳过，bgMatch=live；导航没收回就放回原位置，日志 `search pop live prev re-parented`）；(b) 聊天图 + 暗层 + 主面板各层整组（真视图）搬到窗口上的 holder，`popNoCover` 让 PopEx 什么都不盖（bgMatch=live-main），pop 后 `WCGMainLiveReturnTry` 等容器回到窗口（≤40 帧）原位放回、holder 拿掉。取消 = 弹回、`prevLiveCancel` 原位放回。没有截图、淡入淡出、暗层、阴影；提交轻震、✕ / 下拉关闭不变。放不进来 → r25 的 showPrev / PopClean。诊断 `search pop live prev=<类> snap=0 anim=spring via=card|main [n=]`、`search pop live commit|cancel snap=0 anim=spring p=`、`search pop live return main ready= wait=`、`search pop live unavailable why=<原因> -> r25 backing` | 12081–12245、slideBack 12246、onPan 13947 |
| 8 边缘返回用系统过渡（tag 56，默认关）：`WCGMirrorEdgePan`（UIScreenEdgePanGestureRecognizer 子类，右边缘；手势开始后 translationInView:/velocityInView: 的 x 取反，识别阶段不取反）；`WCGInstallEdgeBackOnNav` 开关开时从 interactivePopGestureRecognizer 的 targets（valueForKey targets/target）或它的 delegate 里找响应 `handleNavigationTransition:` 的对象，addTarget 上去，由 UIKit 原生跟手 pop（底栏原生）；开关和已装的不一致时换掉（导航下次出现生效）。shouldBegin：viewControllers.count > 1 且 transitionCoordinator 为空（presented 单页导航仍按距离 dismiss），输入栏触摸、presentedViewController、卡片子页（WCGSearchNavSubEdge）照旧跳过。onEdge 在系统过渡下只轻震 / 记日志 / presented 单页关闭。push 时拍上一页 / 底栏图、UITabBar 缓存图、切 tab 重拍在系统过渡开时都不做（老代码保留，开关关时照旧）。拿不到 handleNavigationTransition: 退回老路径。诊断 `edge back install <nav> native=<0/1>`、`edge back native ok= mirrored=1 depth= busy=`、`edge back native begin depth= mirrored=1`、`edge back native end commit= p= v=`、`edge back native unavailable (no handleNavigationTransition:) <nav> -> old path` | 15938、shouldBegin 15967、16214 |
| 9 新消息提示玻璃（tag 55，默认关，普通聊天页）：`%hook UILabel setText:/setAttributedText:`、`%hook UIButton setTitle:forState:` 文字含「条新消息」「有人@我」「@了你」「@我」（≤24 字）且不在滚动视图 / 单元格里 → 下一轮 `WCGPillStyle`：胶囊 = 按钮自己（22–56 高、≤280 宽）或往上 ≤3 层同尺寸视图，要在 BaseMsgContentViewController 里；底色 / layer 底色 / 按钮底图 / 胶囊大小的底图去掉（原值存 kWCGPillSavedKey，开关关后下次设字时放回），最底下插 9477 玻璃（UIGlassEffect，旧系统 SystemThinMaterial，圆角 h/2，跟尺寸；`%hook UIButton layoutSubviews` 跟着），文字 / 图标颜色和点按不动；开关值 1 秒缓存。`WCGPillCandLog`（聊天页 viewDidAppear 1.5 秒后，每个页面一次，开关开着）：类名含 Unread/NewMsg/Tips/Jump/Remind/At（排除 Attach/Attribut）的视图。诊断 `chat new msg pill glass cls= frame= text=`（≤12）、`chat new msg pill cands | 类{frame} h=`（≤12 个） | 16394–16540 |

## r27 (0.0-7，版本号不变；Tweak.xm 共 17,014 行)
修 r25 → r26 回归：普通聊天页输入栏（MMInputToolView）上插件手势全失效（「+」长按 / 「+」左滑 / 输入框左右滑；微信自己的点按都正常）。没有新开关、新设置键、新 tag；所有功能和键照旧。不碰 RoomContactSelectViewController。

**原因（代码证据）**：r26 把面板卡片聊天页的输入栏玻璃从「往上有 9456 才装」（r25 `WCGToolInPanelChat`）改成 chatBgClear 直接 `WCGChatInputGlassApplyEx(tool, @"host")`（forced，不再核对输入栏在不在卡片里），而 chatBgClear 的 `tool` 来自 `self.chatTool`（弱引用缓存）/ `self.inner` 的 inputToolView 键（没要求在 iv 里）/ 找不到在窗口里的就用 `offWin`（`self.chatTool = tool ?: offWin`）。`WCGChatInputGate` 里 `h.chatTool == tool` 也直接给 host。只要卡片页对象还在（gWCGSearchNavSub 没清）、它缓存 / 找到的输入栏后来出现在普通聊天页里（静态推断的路径，设备未证实），这个 MMInputToolView 就会在普通聊天页里被：装 9473/9474 玻璃、`WCGInGlassFade` 把 _backgroundView / fakeTextBackgroundView / 内阴影 / 输入框底图 alpha 设 0（alpha<0.01 的视图和它的子视图不接触摸，`WCGPlusUsable` 也不认）、chatBgClear 隐藏整宽模糊 / 底图。换回只在 gate 为空时做，forced 路径永远不为空 → 不换回。另外 r21 的 `WCGPlusEnsure` 只看视图上的 kWCGPlusR21MarkKey：记号在、手势没了（或「+」换了实例）就 `found == cur && marked` 直接返回，永远不重装；找 / 装的日志整个进程只 12 条，设备上看不出来。chatBgClear 在 r26 里调用 ApplyEx 时它还没声明（只在后面 12409 声明），r27 补了前置声明。

| 功能 | 位置 |
|---|---|
| 1 输入栏玻璃只给活的卡片聊天页：`WCGChatInputLiveEmbed`（输入栏在窗口里、没隐藏；gWCGSearchNavSub 是 isEmbedChat 的卡片、卡片视图和输入栏同一个窗口、输入栏在卡片内容层 9456 里、聊天页视图在内容层里时还要在聊天页视图里）。`WCGChatInputGlassApplyEx` 每次先过它（forced 也要过），不过 → `WCGChatInputGlassOff`（改过的 alpha / 底色 / 底图换回，9473/9474 拿掉）。新记号 kWCGInGlassTouchedKey（装过就有，Off 清掉），`WCGChatInputGlassIsOn`；`WCGChatInputGlassHook` 面板没开时只要装过照样换回。`WCGChatInputGlassStripIfStale`（自愈 / 聊天页出现时）：不在活卡片里的输入栏装过就 Off，没记过也扫掉 9473/9474（诊断 `search chat input glass stale removed n= tool=`） | 12656、12667、ApplyEx 12686、Off 12608、Hook 12813 |
| 2 淡出不再碰按钮 / 输入框：`WCGInGlassFadeSafe(x, m, prot)`：prot = 语音 / 表情 / +、r21 记着的「+」、同一行的候选控件、MMGrowTextView 和它里面的 UITextView；x 是它们本身或祖先、或有子视图 / 是控件 / UITextView → 只清底色（`WCGInGlassClearBgImg`，UIImageView 底图置空，原图存 "i"，Off 放回）；只有没子视图的装饰视图 alpha 0。r26 的 `WCGInGlassFade` 删掉 | 12575–12606、ApplyEx 里 prot 12766 一带 |
| 3 chatBgClear 找输入栏：缓存的 chatTool 不在 iv 里 / 不在窗口 / 隐藏 → 清缓存；inner 的 inputToolView 键也要在 iv 里；不在窗口的不再当 offWin 缓存（`self.chatTool = tool` 只存在窗口里的）；清底 / 玻璃前再过 `WCGChatInputLiveEmbed` | 12089 起（tool 段 12121–12147） |
| 4 「+」手势自愈：`WCGPlusOurGRs` / `WCGPlusHealthy`（视图上真的挂着我们开着的长按 + 左滑，delegate 是 WCGPlusHandler；关掉的打开）、`WCGPlusRemoveOurs`、`WCGPlusInstallOn` 返回是否真装了（半套先拿掉再装）、`WCGPlusCurOK`（在这个输入栏、同窗口、往上到输入栏都看得见且接触摸、手势都在）。`WCGPlusEnsure`：`found == cur && healthy` 才返回；「+」换了视图 → 旧视图上的手势和记号拿掉。`WCGPlusEnsureThrottled`：好好的 1 秒一次，不好 0.1 秒一次，顺带 `WCGInstallInputSwipe`。记「+」用 `WCGWeakBox`（view 弱引用 + via）。`WCGPlusRef` 类删掉 | 4697–4780、盒子 4345 |
| 5 输入框滑动自愈：`WCGInstallInputSwipe` 返回 BOOL；`WCGInputSwipeGrowOf`（textView → getGrowTextView → _textView，每步要 UIView）、`WCGInputSwipeHealthy`（输入框上有我们的左、右两个滑动手势（kWCGInputSwipeGRKey）、记的输入栏就是这个、开着）；不健康 → 我们的旧手势拿掉重装；输入栏上记输入框（kWCGInputSwipeGrowKey，审计用） | 4426–4477 |
| 6 自愈入口：`WCGInputBarHeal(tool, from)`（StripIfStale → PlusEnsure → InstallInputSwipe，不节流，重置节流时间）：MMInputToolView didMoveToWindow（`window`、`window+0.6`）、BaseMsgContentViewController viewDidAppear（马上 `appear0`，0.7 秒后 `WCGChatAppearHealAudit` 再来一次并审计）。layoutSubviews 里玻璃 hook 挪到「+」自愈之前。`WCGChatToolOf(vc)`：聊天页 inputToolView 等键 → 按层找（≤8 层、≤1500，在窗口里、没隐藏） | 4782–4880、hook 4885 / 4996 |
| 7 r26 其他可疑点：`WCGRowOffsetInstall` 不给 MMInputToolView / MMGrowTextView 的父类（如通用基类）、UIControl 子类、类名含 InputTool / GrowTextView / Button 的类加 layoutSubviews 补丁（诊断 `search row layout hook skip cls= (base/control)` ≤4）；右滑主面板 holder `userInteractionEnabled = NO`；`WCGPillHost` 往上任何一层是 MMInputToolView 就返回 nil | 8386、12447、16709 |
| 8 诊断（新）：`input audit from= tool=%p win= plus=<类>(%p) via= marked= grs=<*我们的 类:开:状态 P/B/C/E/X/F,…> chain=<从 + 到输入栏第一个 alpha<0.01 / 隐藏 / 不接触摸的视图 或 ok> hit=<+ 中心点窗口命中视图 (=plus)/(OTHER)> ours=<输入栏里 9431–9480 的 tag×个数> glassOn= swipe=<装着滑动的输入框类 或 none> swN= hitT=<输入框中心命中>`（每次聊天页出现每个输入栏一条，不设上限；找不到输入栏 `input audit tool=none vc=` ≤5）；`input touch view=<类>(%p) frame=<窗口坐标> tool= plusMarked=`（右边缘返回 shouldReceiveTouch 里，输入栏内 began 的前 10 次）；`plus gr touch view= on=<类>(%p) en=`（「+」长按手势 shouldReceiveTouch，前 10 次：有它没 `plus lp fire` = 被别的手势抢掉 / 提前失败）；`input swipe gr touch view= on= en=`（前 10 次）。`plus find … tool=`、`plus lp install … healed= tool=` 改为每个输入栏 12 条（总共 ≤400），`plus tree` 每个输入栏一次 | 4824、16275、4516、4399 |
| 9 诊断瘦身：`chat new msg pill cands` ≤300 字；`search chat top dump` 整个进程一次、≤600 字；`search note opener cands` 整个进程一次、≤300 字；`search note data` / `search note data item` 整个进程一次；`search row inset applied` 共 6 条；`search sub page bg match` 只在这一遍 extraRemoved>0 时记、每页 ≤3 条；r25 `search result cell layout stable shift=0` 删掉（连同只给它用的 `WCGSearchRowSignificant`、`gWCGRowStableLogN/Seen`） | 16798、11656、11879、10070、8352、12079、8430 |

## 0.0-8 r1（版本号 0.0-8，control 0.8.0；基于 0.0-7 r27 `4960daa`）
Phase A（A1–A8）+ B2 B3 B4 B5 B7 B8 + 可选三项（设置搜索、导出 / 清空诊断、详细诊断）+ **B1 拆文件** + **B6 钩子按需装** + CI 钉 Theos。所有键名、tag 值、默认值、调好的数值都没改；新开关只有 tag 57。

### 文件分布（B1）
- `Makefile`：`WCGlow_FILES = Tweak.xm $(wildcard src/*.xm)`，CFLAGS 照旧 `-fobjc-arc`（对所有文件）。全部 `.xm`（ObjC++，`@catch` 在 ARC 下不漏引用）。
- 代码是从单文件原样搬的，每个文件里顺序和原来一样；只改了两样：跨文件用到的函数 / 全局变量去掉 `static`（296 个，在 `WCG.h` 里各声明一次，定义各在一处）；原来开头那一大串前置声明，跨文件的删掉（`WCG.h` 有），只在本文件用的挪到该文件顶上。只在一个文件里用到的仍是 `static`，全局变量跟着用它的代码走。
- `Tweak.xm` 只有唯一的 `%ctor`；别的文件没有 `%ctor`，Logos 给有钩子的文件各自生成初始化（`_ungrouped`）。每个 class+方法只在一个文件里 `%hook`（71 个方法，跟拆之前同一组）。`UINavigationController`、`CommonMessageCellView`、`UITableView` 分在两个文件里钩，但方法不重复。
- 用 `%group` 的文件自己 `%init`：`src/Pill.xm`（`WCGPillHooks`）、`src/Separator.xm`（`WCGSepHooks`），这两个文件里没有不分组的钩子。
- `WCG.h`：只有声明——`#import`（UIKit / runtime / message / os/lock + 三个 A6 头）、全部插件类的 `@class`、`WCG_PREF_CACHED` 宏、跨文件用到的 7 个插件类 `@interface`（WCGSearchSheetTicker、WCGWeakProxyTick、WCGSearchCardHost、WCGNoteNativeTarget、WCGSearchBarTarget、WCGSearchPanelSettings、WCGFeatureHelper；其余类的 @interface 留在各自实现的文件里）、`extern` 全局变量、函数原型。不放定义，所以 `-Wunused-function` 不会因为头文件报。
- 新头文件（A6，0.0-8 前几个提交）：`WeChatHeaders.h`（微信类声明，原样搬出）、`WCGTags.h`（tag enum，值和区间上界一个没改）、`WCGKeys.h`（全部 `WCGlow*` 偏好键 `#define`，键名没改）。
- 注意：`gWCGSearchSheetBg, *gWCGSearchSheetGrab` 写在同一行 `__weak UIView *a = nil, *b = nil;`，在 ARC 下 `__weak` 只作用于第一个，`gWCGSearchSheetGrab` 实际是强引用（B7 写的时候就是这样，拆文件时按编译器的实际类型声明 extern，没改行为）。

| 文件 | 行数 | 管什么 | %hook（类 方法:行） |
|---|---|---|---|
| Tweak.xm | 167 | 历史注释、文件分布说明、版本号常量 `kWCGPluginVersion`、唯一的 `%ctor` | — |
| WCG.h | 504 | 跨文件声明（extern 变量 / 函数原型 / 7 个插件类 @interface / `WCG_PREF_CACHED` 宏），只有声明 | — |
| WeChatHeaders.h | 272 | 微信类声明（A6） | — |
| WCGTags.h | 71 | tag 常量 enum（A6） | — |
| WCGKeys.h | 61 | 偏好键名 #define（A6） | — |
| src/AntiRecall.xm | 276 | 防撤回：撤回 ID 记录、「← 已撤回」标签（MessageRevokeMgr） | `MessageRevokeMgr` onRevokeMsg: 224, addRevokeWrap:toChat:originMsgWrap: 234, addRevokeWrapNewFormat:toChat:originMsgWrap: 240, addRevokeWrapLegacy:toChat:originMsgWrap: 246, replaceRevokedMsg: 252, batchReplaceRevokedMsg: 261 |
| src/Bubble.xm | 297 | 圆角气泡 + 气泡颜色 | — |
| src/Common.xm | 478 | 通用工具：取消息 wrap / 文本、找输入框 / VC / 表格、填入 / 清空输入框、提示条 | — |
| src/Diag.xm | 126 | 诊断日志：内存环 + Caches/WCGlow/diag.log、复制 / 导出 / 清空用的快照和头部 | — |
| src/EdgeBack.xm | 420 | 右边缘左滑返回（WCGEdgeBackHelper、底栏缓存图、UINavigationController viewDidLoad / viewDidAppear:） | `UINavigationController` viewDidLoad 412, viewDidAppear: 416 |
| src/InputBar.xm | 1108 | 输入栏：「+」长按 / 左滑、输入框左右滑、输入栏自愈审计、平滑光标、输入框圆角 / 听写图标（MMInputToolView / MMGrowTextView / BaseMsgContentViewController / UITextView / UITextField） | `MMInputToolView` didMoveToWindow 803, layoutSubviews 829；`BaseMsgContentViewController` viewWillAppear: 876, viewDidAppear: 880；`UITextView` didMoveToWindow 923, becomeFirstResponder 929；`UITextField` didMoveToWindow 939, becomeFirstResponder 945；`MMGrowTextView` layoutSubviews 1054；`MMGrowDictationIconView` layoutSubviews 1102 |
| src/Menu.xm | 638 | 长按菜单样式：图标颜色、隐藏菜单项、重排 + 面板缩小、菜单位置（MMMenuItemData / MMMenuContentView / MMMenuItemView / MMMenuController） | `MMMenuItemData` initWithItemRows:screenWidth:maxCountPerLine:menuStyle:customHeaderView:minWidth:menuItemInnerGap:menuItemWidth: 174；`MMMenuContentView` initWithFrame: 390, layoutSubviews 394, setMenuData: 399, makeItemsView 403, updateWithData:animated: 407；`MMMenuItemView` onItemButtonClick: 566；`MMMenuController` setTargetRect:inView: 612 |
| src/MiscUI.xm | 435 | 其他界面：置顶折叠、表情包圆角、截图转发隐藏、头像圆角 / 隐藏原群名（WCGApplyCellExtras）、聊天页搜索按钮、副标题、铃铛、标题居中（MMTitleView）、分割线工具 WCGHideHairlinesIn | `MainSessionMgr` minTopCountToFold 11；`EmoticonMessageCellView` layoutContentView 21；`AppEmoticonMessageCellView` layoutContentView 36；`MMScreenShotForwardView` configureWithEntries: 55, layoutSubviews 75；`MMTitleView` layoutSubviews 338, setSubTitle: 401 |
| src/MsgActions.xm | 1453 | 消息动作：长按菜单「复用」「小丑」（TextMessageCellView）、小丑编辑页、复读、左右滑动作（WCGFeatureHelper） | `TextMessageCellView` operationMenuItems 762, onWCGMenuItem: 872, onClownMenuItem: 883 |
| src/Pill.xm | 165 | 聊天页「N条新消息」/「有人@我」胶囊玻璃（UILabel / UIButton 钩子） | `UILabel` setText: 136, setAttributedText: 140；`UIButton` setTitle:forState: 146, layoutSubviews 150 |
| src/Prefs.xm | 345 | 开关 / 滑杆读取函数和缓存（WCG_PREF_CACHED、gWCGPrefGen、WCGSetPref、WCGPrefsSetup） | — |
| src/QuoteLocate.xm | 262 | 快速定位引用 + 回原位（CommonMessageCellView handleTapReferMessage） | `CommonMessageCellView` handleTapReferMessage 258 |
| src/SearchCard.xm | 2250 | 卡片子页 WCGSearchCardHost 的实现（成员消息、聊天页顶带、刷新节流） | — |
| src/SearchCardKit.xm | 771 | 卡片子页的零件：标签胶囊、结果点按、聊天行玻璃、卡片宿主 WCGSearchCardHost 用的辅助函数（截图 / 玻璃记录 / 表情布局）、网页清底、卡片 pop 收尾 | — |
| src/SearchChatEmbed.xm | 509 | 卡片里的聊天页：输入栏玻璃、更深子页、定位到聊天位置、重开按钮、顶栏按钮 | — |
| src/SearchNote.xm | 541 | 笔记页：Flutter 清底、数据摸底、原生显示（开关 54） | — |
| src/SearchOwnField.xm | 759 | 主面板自己的搜索框、搜索栏按胶囊重放（FitRow） | — |
| src/SearchRows.xm | 1027 | 面板玻璃格子 / 结果行：行内容右移、格子居中、结果列表玻璃行（r24） | — |
| src/SearchSheet.xm | 1348 | 搜索面板主体：打开 / 关闭 / 拖动、面板样式与清底、设置小窗、关闭回聊天、全局复位 | — |
| src/SearchSwipeBack.xm | 266 | 面板右滑返回、系统 pop 过渡去暗层 | — |
| src/Separator.xm | 47 | 移除分割线：只管分割线的三个钩子（%group WCGSepHooks，开关开了才装） | `UITableView` setSeparatorStyle: 13；`UICollectionViewCell` layoutSubviews 19；`UINavigationBar` layoutSubviews 26 |
| src/Settings.xm | 1689 | 设置页（WCGSettingsViewController、行表 WCGSettingsSections、设置单元格）、玻璃底工具、悬浮面板（WCGPanel*）、微信设置入口（NewSettingViewController / WCTableViewManager） | `NewSettingViewController` reloadTableData 1590, onWCGSettingsEdit: 1640；`WCTableViewManager` tableView:didSelectRowAtIndexPath: 1654 |
| src/Sort.xm | 1042 | 多选拖动排序 + 恢复原顺序（WCGSortDragController、CommonMessageCellView / ChatTimeCellView layoutSubviews） | `CommonMessageCellView` layoutSubviews 1027；`ChatTimeCellView` layoutSubviews 1038 |
| src/UIKitHooks.xm | 479 | UIKit 全局钩子：push / pop / present / dismiss，UITableView / Cell / HeaderFooter / UISearchBar / UISearchTextField / UITabBar / UITabBarController | `UINavigationController` pushViewController:animated: 22, popViewControllerAnimated: 164, popToViewController:animated: 169；`UIViewController` presentViewController:animated:completion: 177, dismissViewControllerAnimated:completion: 253；`UITableView` layoutSubviews 332, setBackgroundColor: 345, reloadData 351, insertRowsAtIndexPaths:withRowAnimation: 358, endUpdates 365, performBatchUpdates:completion: 372；`UITableViewCell` layoutSubviews 382, didMoveToWindow 388, prepareForReuse 392, setBackgroundColor: 396；`UITableViewHeaderFooterView` layoutSubviews 410；`UISearchBar` layoutSubviews 419；`UISearchTextField` layoutSubviews 429；`UITabBar` layoutSubviews 439；`UITabBarController` setSelectedIndex: 467, setSelectedViewController: 471, tabBar:didSelectItem: 475 |

### 开关缓存（A4）+ `WCGSetPref`
- `src/Prefs.xm`：`gWCGPrefGen`（全局代号）、`WCG_PREF_CACHED(T, expr)`（宏在 `WCG.h`：每个读取函数自己的 static 值 + 代号，代号变了才重读 NSUserDefaults）、`WCGPrefCachedObject(key)`（字符串型偏好按键缓存，os_unfair_lock）、`WCGSetPref(key, value)`（插件里**所有**写偏好的地方都走它，value 为 nil = 删键；写完 `WCGPrefsInvalidate()`）、`WCGPrefsSetup()`（`NSUserDefaultsDidChangeNotification` 兜底失效，%ctor 里调）。读取函数的默认值 / 取值范围都没改。
- 读取函数大多在 `src/Prefs.xm`；跟着功能走的几个：搜索面板（`WCGSearchPanelEnabled` 等）在 `src/SearchSheet.xm`，`WCGNoteNativeEnabled` 在 `src/SearchNote.xm`，`WCGSearchLocateEmbed` 在 `src/SearchChatEmbed.xm`，气泡在 `src/Bubble.xm`，`WCGDiagVerbose` 在 `src/Diag.xm`。
- 新加读取函数：照 `BOOL WCGXxx(void) { WCG_PREF_CACHED(BOOL, WCGXxxRead()); }` 写；写偏好一律 `WCGSetPref`，不要直接 `setObject:forKey:`（否则缓存要等兜底通知才失效）。

### 诊断日志（A3 + 可选项）
- `src/Diag.xm`：内存环 `gWCGDiagRing`（最多 `kWCGDiagCap` = 40000 字，按字符边界裁），`WCGDiagLog(line)` 只往内存追加，脏了 1 秒后在串行队列 `com.naonao29.wcglow.diag` 上原子写 `Library/Caches/WCGlow/diag.log`（`WCGDiagFilePath`，每秒最多一次）；进后台 / 退出（`UIApplicationDidEnterBackgroundNotification` / `WillTerminate`）马上写（`WCGDiagFlushNow`）。
- `WCGDiagSetup()`（%ctor 里调，也在第一次记日志时调）：旧版本留在 NSUserDefaults 的 `WCGlowFeatureDiag` 读进内存最前面后删键（只一次），再接上 diag.log 的内容。
- `WCGDiagSnapshot()`（内存环；空才读文件）、`WCGDiagHeader()`（版本、iOS / 机型、微信版本、`WCGSwitchStatesString()` 全部开关）、`WCGDiagClear()`（内存 + 文件）。
- 设置页诊断组（`src/Settings.xm` 行表 `WCGSettingsSections`）：「复制功能诊断」`wcgCopyFeatureDiag`、「导出诊断」`wcgExportFeatureDiag`（头 + 日志写成 `WCGlow-0.0-8-diag.txt`，系统分享面板）、「清空诊断」`wcgClearFeatureDiag`（先确认）、「详细诊断」开关。

### 新开关 tag 57「详细诊断」
- 键 `WCGlowVerboseDiag`（`kWCGKeyVerboseDiag`，WCGKeys.h），默认关；读取 `WCGDiagVerbose()`（`src/Diag.xm`）。行在设置页诊断组，`WCGSwitchStatesString` 也列出它。
- 关着时不记的长内容：视图树 dump（`src/SearchRows.xm` `WCGSearchTreeDump`）、笔记数据 / 打开方法（`src/SearchNote.xm` `WCGNoteDataDiag`、`src/SearchCard.xm` 笔记 opener）、卡片聊天顶部 dump（`src/SearchCard.xm`）、新消息胶囊候选（`src/Pill.xm` `WCGPillCandLog`）、面板层 dump（`src/SearchSheet.xm`）、同一聊天页第二次起的 `input audit` 和「+」树（`src/InputBar.xm`）。短的关键行照记。

### 钩子按需装（B6）
- `WCGLazyHooksCheck()`（`src/Prefs.xm`）：%ctor 在 `WCGPrefsSetup()` 之后调一次；`WCGSetPref` 写 `WCGlowNewMsgPillGlass` 或 `WCGlowNoSeparator` 时再调。开关开着才装，各自 `dispatch_once` 只装一次。
- `WCGPillHooksInstall()`（`src/Pill.xm`，`%group WCGPillHooks`）：UILabel setText: / setAttributedText:、UIButton setTitle:forState: / layoutSubviews。
- `WCGSepHooksInstall()`（`src/Separator.xm`，`%group WCGSepHooks`）：UITableView setSeparatorStyle:、UICollectionViewCell layoutSubviews、UINavigationBar layoutSubviews。
- 装上后再关开关：钩子还在，函数体里照旧先看开关，所以开 / 关都马上生效。`UITableView layoutSubviews`、`UITableViewCell` / `HeaderFooterView` / `UITabBar` 里顺带去分割线的几行和别的功能共用钩子，仍在 `src/UIKitHooks.xm` 一直装着。

### CI
- `.github/workflows/build.yml`：Theos 钉在 `bdd2cd1d2fb7b749d43e4bd97df2e36fa2343bdd`（clone → detached checkout → submodule update），不再每次拉 HEAD。`build-dylib.sh`、README 用同一个提交。

## 0.0-9（WCGlow；基于 0.0-8 r1 `f975537`）
8 项，每项一个提交；每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。新功能都带开关 / 滑杆，默认关 / 0；旧键的值、tag、调好的数值都没变。新 tag：58、59（57 之后；旧 tag 46 不复用）。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 复读表情 | type 47（GIF / 表情包）和 appmsg type 8（应用表情）先走 `WCGForwardToChat`（ForwardMessageLogicController `-forwardNoConfirmForMsgList:toContacts:`），转发接口不存在才 `WCGCloneAndSend`（克隆 AddMsg 不上传 = 红色感叹号）。诊断 `repeat emoticon type= path=forward/clone(fwd missing) ok=` | src/MsgActions.xm `WCGRepeatSend`、`WCGForwardAvailable` |
| 2 引用定位重写 | 按 svrId 在 `m_arrMessageNodeData` 找下标（不滚动）→ 下标转行：先试聊天页 / 数据源上的方法（`indexPathForNode:` 等 8 个名字，**猜的**，只认 1 对象参数、返回对象，结果要在表格范围内），再按表格结构（分组数 = 节点数 / 行数 = 节点数 + ≤3），每种都滚一次核对 svrId；都不行才用旧的「比例估行 + 按时间挪」摸（≤40 步，同步做）。没加载：盖上聊天页截图（`gWCGQuoteCover`，不透明，裁到表格范围）+ 顶部「正在找原消息…」（点截图任意处取消，回到原来位置），推到顶 + 假装 scrollViewDidScroll / DidEndDragging，并调聊天页上第一个存在的无参 void 方法（`loadMoreMessage` 等 6 个名字，**猜的**），每 0.15 秒看节点数有没有变多（每轮最多 17 次 ≈2.5 秒，每 4 次再推一下），连续 2 轮不变 = 到顶。轮数上限按 refermsg `createtime` 和已加载最早一条的时间差：每 6 小时 +1，8～60（拿不到时间 30）；已加载到比原消息还早仍没有 = 多半被删。找到：按锚点（点的那条引用消息 + 当时屏幕高度）把表格放回用户原来看到的位置 → 拿掉截图 → 一次平滑滚动 + 闪灰。「回原位」照旧（同一个找行函数）。诊断 `quote locate … referTime=`、`quote map cands cls=`（每个类一次）、`quote find idx= nodes= secs= via=sel:/sections/flat/probe steps= -> row=`、`quote map … verify fail`、`quote load kick= nodes= cap=`、`quote found rounds= time=`、`quote give up rounds= cap= stuck= passed= nodes= time=`、`quote cancelled by user` | src/QuoteLocate.xm（`WCGQuoteFindRow`、`WCGQuoteMapBySelector`、`WCGQuoteMapByShape`、`WCGQuoteProbe`、`WCGQuoteCoverShow/Remove`、`WCGQuoteCoverTarget`、`WCGQuoteRound`、`WCGQuoteRoundCap`、`WCGQuoteFinish`、`WCGQuoteKickLoad`） |
| 3 长按表情按钮搜表情 | 开关 **tag 58** `WCGlowEmojiLongPressSearch`（`kWCGKeyEmojiLongPressSearch`），在「输入框与光标」。表情按钮：先试输入栏属性 `emoticonButton / expressionButton / faceButton / emojiButton`（**猜的**），否则按位置（「+」左边、输入框右边、同一行的小控件）。挂我们自己的长按（0.45 秒，记号 `kWCGEmojiLPMarkKey`，不碰「+」和微信的点按）；MMInputToolView layoutSubviews（好的 1 秒 / 不好 0.2 秒节流）和输入栏自愈时核对，开关关掉就拿掉。长按开始：窗口里找不到表情面板（类名含 Emoticon/Expression 且含 Board/Panel/Keyboard、高 ≥150，**猜的**）就对表情按钮 sendActions 打开，0.35 秒后在面板里找搜索按钮：无障碍名含「搜索」/ 类名含 Search → 否则最上（再最下）一排 ≥3 个小按钮里最左那个；点：控件 sendActions / 集合视图格子 didSelectItem / 点按手势的 target-action（私有 `_targets`，@try）。找不到重试 4 次（0.25 秒）后提示 + 诊断 `emoji search not found panel= cands=`。其他诊断 `emoji lp install via= cls=`、`emoji lp fire panelOpen=`、`emoji search tap via= cls= label= ok=` | src/EmojiSearch.xm；挂载 src/InputBar.xm（layoutSubviews、`WCGInputBarHeal`）；`WCGWeakBox` 的 @interface 挪到 WCG.h |
| 4 改名 WCGlow | control Package `com.naonao29.wcglow`、Name `WCGlow`、Version 0.9.0，加 `Conflicts/Replaces: com.carolina.wechatreuse`（防新旧两个 dylib 同时装）；`kWCGPluginVersion` = 0.0-9；Makefile `TWEAK_NAME = WCGlow`；`WCGlow.plist`；CI 产物 `WCGlow.dylib` / `WCGlow-dylib-8.0.79`；诊断目录 `Library/Caches/WCGlow/diag.log`（旧 `Caches/WeChatReuse/diag.log` 在而新的没有时抄一份）；导出文件 `WCGlow-<版本>-diag.txt`；诊断队列 `com.naonao29.wcglow.diag`；NSLog `[WCGlow]`。代码改名用脚本 `wxr-bld/py/rename_wcg.py`（只改自己的标识符：`\bReuse`/`gReuse`/`kReuse`/`REUSE_`/`\breuse[A-Z]`（跳过 `reuseIdentifier`）、`onReuse*`；`prepareForReuse`、`dequeueReusable…` 等系统名不受影响）。偏好迁移 `WCGMigrateLegacyPrefs()`（src/Prefs.xm，%ctor 第一件事）：没有 `WCGlowMigrated` 时，每个键「新键没有、旧键 `WeChatReuse<同后缀>` 有」就抄值，写标记，旧键不删；已移除的退群旧键（RoomMembers/RoomPending/GroupLeaveTip）不迁。诊断 `prefs migrated from WeChatReuse: N keys`。没有自定义通知名；只有 NSUserDefaults 键和 Caches 目录 | Tweak.xm、src/Prefs.xm、src/Diag.xm、control、Makefile、build.yml、build-dylib.sh |
| 5 诊断改长按 | 设置列表的「诊断」组删了；长按设置页头部插件名 / 版本、悬浮面板首页顶栏标题 / 副标题 / 头像、新样式页导航标题 / 版本行 → 动作表「复制功能诊断 / 导出诊断 / 清空诊断 / 详细诊断：已开·已关」。tag 57 `WCGlowVerboseDiag` 语义不变，行定义留在 `WCGHiddenSwitchRows()`，开关状态串 / 按 tag 找键用 `WCGAllSwitchRows()`（仍列出 57） | src/Settings.xm `WCGShowDiagSheet`、`WCGDiagSheetTarget`、`WCGAttachDiagLongPress`、`WCGDiagCopy/Export/ClearConfirm` |
| 6 图片视频圆角 | 滑杆「图片视频圆角」（气泡与头像，表情包圆角下面）`WCGlowMediaCornerRadius`，0 = 不动，0～30。CommonMessageCellView layoutSubviews → `WCGMediaCornerApply`：类名含 ImageMessageCellView / VideoMessageCellView 且不含 Emoticon（**按包含判断，具体类名没核对**），缩略图 = cell 里面积最大的 UIImageView（≥44pt，跳过类名含 Head 的），弱引用记在 cell 上，值变了才写 cornerRadius / masksToBounds / continuous；改之前的值记在视图上，滑回 0 恢复。全屏查看器不碰。滑杆拖动刷新可见 cell。诊断 `media corner cell= thumb=`（前 6 条） | src/MiscUI.xm；挂载 src/Sort.xm（CommonMessageCellView layoutSubviews） |
| 7 新样式设置页 | 微信设置里的入口改名 **WCGlow**（右侧版本号），点按 push `WCGStyledSettingsController`（`wcgMode`：1 首页 / 2 子页；悬浮面板不变，长按加号仍走 `WCGPushSettingsPage`）。首页：分组卡片（聊天增强：消息 / 长按菜单 / 输入框与光标；界面与外观：气泡与头像 / 聊天页与会话列表；通用：通用），行 = 36pt 圆角方块（浅桃色 / 深色暗红褐底，`WCGHomeIconBg`）+ 辣椒红 SF 图标（`WCGHomeAccent`）+ 标题 + 一行灰色摘要 + 箭头（`WCGHomeCell`、`WCGHomeGroups`）；顶部搜索框（有字时按旧逻辑显示命中的行，开关滑杆就地可用）+ 版本行；导航标题 WCGlow。子页：该组原来的行（同一份行表、单元格、键、tag、值），分组底色。拿不到导航时退回悬浮面板。0.0-9 还给依赖行刷新加了越界保护（首页分组数和行表不同） | src/Settings.xm `WCGOpenSettingsHome`、`WCGStyledSettingsController`；入口 NewSettingViewController reloadTableData / onWCGSettingsEdit: / WCTableViewManager didSelectRow |
| 8 退群监控 | 开关 **tag 59** `WCGlowLeaveMonitor`（消息组，防撤回后面）+「监控范围」`WCGlowLeaveScope`（0 全部群 / 1 仅白名单；没设过：白名单非空 = 仅白名单）+「白名单」`WCGlowLeaveWhitelist`（动作表：添加当前群聊 / 逐个移除）。开关开着才装钩子（`WCGLeaveHooksInstall`，`WCGLazyHooksCheck` 调，dispatch_once）；**只钩不调**，候选全是猜的：CContact `setM_nsChatRoomMemList: / setChatRoomMemList: / setM_chatRoomData: / setChatRoomData: / setM_nsChatRoomData:`，CContactMgr `updateContact: / updateChatRoomContact: / updateContactInDB: / onModifyContact:`；每个先核对类、方法、签名（1 个对象参数，返回 void / BOOL），用 MSHookMessageEx 装、原 IMP 按「类|方法」记表。setter：之前读自己的成员、之后再读；管理器：参数是 CContact 群时，之前读 `getContactByName:` 里的旧对象，之后读参数。旧列表空就用上次见到的（进程内缓存）。规范化：分号串 / NSData(UTF-8) / 数组 / 集合 / 字典键 / 带成员的对象（键名猜的）→ 去重非空用户名。旧 > 新 > 0 才算 旧 − 新、去掉自己；一次少 >10 且 >50% 视为半份列表跳过。去重「群|排序后的人」2 秒、最多 64 条。提示「<备注或昵称> 退出了群聊 HH:mm」（多人「、」），主线程异步插本地 10000 消息（status 4，from = to = 群）：`AddLocalMsg:MsgWrap:fixTime:NewMsgArriveNotify:` → `AddLocalMsg:MsgWrap:`（核对参数个数），**不用 AddMsg:MsgWrap:**（发送路径）。重入保护 `gWCGLeaveDepth`（线程局部）。可点资料链接、给自己的提示高亮：没做。诊断 `leave hooks installed:`、`leave hit src= group= old= new= left= dup=`、`leave skip partial`、`leave tip group= n= via=` | src/LeaveMonitor.xm；行在 src/Settings.xm（`wcgShowLeaveScopePicker`、`wcgShowLeaveWhitelist`） |

### 0.0-9 文件变动
- 新文件：`src/EmojiSearch.xm`（253 行）、`src/LeaveMonitor.xm`（292 行，没有 %hook，运行时 MSHookMessageEx）。
- 改名：`Reuse.h` → `WCG.h`、`ReuseTags.h` → `WCGTags.h`、`ReuseKeys.h` → `WCGKeys.h`、`WeChatReuse.plist` → `WCGlow.plist`。
- 新键（WCGKeys.h）：`WCGlowEmojiLongPressSearch`（58）、`WCGlowLeaveMonitor`（59）、`WCGlowLeaveScope`、`WCGlowLeaveWhitelist`、`WCGlowMediaCornerRadius`、`WCGlowMigrated`。
- %hook 集合没变（新功能挂在已有钩子里：MMInputToolView layoutSubviews、CommonMessageCellView layoutSubviews）；退群监控的钩子是运行时按需装的。
- 本地编译工具：`/workspace/work/wxr-bld/setup.sh`（重建 /tmp 工具链）、`full.sh`（检查 + 编 .o + 链接）。

## 0.1-0（control 0.10.0；基于 0.0-9 `b90e905`）
5 项 + 版本号，每项一个提交；每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。新功能都带开关，默认关；开关关着时不装钩子（运行时 MSHookMessageEx，开关打开时 `WCGLazyHooksCheck` 装，只装一次），已有钩子里只多读一个开关，行为和 0.0-9 一样。新 tag：60、61、62（59 之后）。版本：`kWCGPluginVersion` = 0.1-0，control 0.10.0（对应规则 0.0-N ↔ 0.N.0，0.1-0 ↔ 0.10.0）。

| 项 | 内容 | 位置 |
|---|---|---|
| 1a 长按表情搜表情：无感打开 | 不是新开关（tag 58 原功能的修正）。面板没开时：聊天页视图最上面盖一张当前样子的静态截图（`WCGStaticSnapshot`，挡触摸，`gWCGEmojiQuietCover`），在 `performWithoutAnimation` + `CATransaction setDisableActions` 里点表情按钮，0.6 秒内逐帧（CADisplayLink）把截图提到最前、面板 alpha 设 0（原值记着）；在 alpha 0 的面板里照旧找搜索按钮（`WCGEmojiSearchBtnIn` 不再跳过面板本身）。点了之后每 0.05 秒看窗口最上层控制器变没变（3 秒）→ 出来了每 0.25 秒看是否回到聊天页（pageSheet 不调聊天页 viewWillAppear，所以轮询，最多 30 分钟）→ 回来时在截图下面无动画收面板：先试输入栏无参 void 方法 `hideAllPanel / hideAllPanels / hidePanelAndKeyboard / hideKeyboardAndPanel / resetInputToolViewState`（**猜的**，核对 respondsToSelector + 0 参数 + 返回 v），面板还在就再点一次表情按钮（切键盘），长按前没开键盘就 resign；恢复 alpha、下一轮拿掉截图。3 秒没出来 / 没找到 / 点不动：恢复 alpha、拿掉截图（面板照 0.0-9 留着）。键盘原来开着时，键盘收起是系统窗口里的动画，盖不住。诊断 `emoji quiet open / search shown top= / end why= collapse=` | src/EmojiSearch.xm `WCGEmojiQuietOpen`、`WCGEmojiQuietTicker`、`WCGEmojiQuietCollapse`、`WCGEmojiQuietEnd`、`WCGEmojiTopVC` |
| 1b 隐藏AI找表情 | 开关 **tag 60** `WCGlowHideAIEmoji`（输入框与光标，长按表情下面）。表情搜索页类：类名同时含 Emoticon/Emoji 和 Search（**类名没核对，按包含判断**），从长按流程看到的最上层控制器、`UIViewController presentViewController:` 钩子（UIKitHooks.xm，开关开着才看）认，记进 `WCGlowEmojiSearchVCClass`（下次启动开关开着直接装）；给这个类运行时装 `viewDidLayoutSubviews` / `viewWillAppear:`（核对签名）。钩子里：找文字 / 标题 / 无障碍名含「AI找表情」的视图（不在滚动视图里），往上取最上面一个「高 ≤ max(160, 22% 屏高)、宽 ≤ 屏宽、中线在下半屏」的祖先藏掉，再藏容器正下方 44 点内、横向重叠、字号 ≤ 13.5 的标签（小字）；藏过的记在控制器上，微信重显示再藏，开关关了放回；没找到时 0.3 秒内不重扫。诊断 `emoji ai vc= super=`、`emoji ai hooks`、`emoji ai hide vc= bar= frame= chain= caps=` | src/EmojiSearch.xm `WCGEmojiSearchVCSeen`、`WCGEmojiAIApply`、`WCGEmojiAIHookClass`、`WCGEmojiAIHooksInstallLearned` |
| 2 移除截图AI处理 | 开关 **tag 61** `WCGlowNoScreenshotAI`（聊天页与会话列表，隐藏转发截图下面）。开关开着才注册 `UIApplicationUserDidTakeScreenshotNotification`：2 秒内每 0.1 秒扫所有窗口，文字（UILabel.text / UIButton 标题 / accessibilityLabel，去首尾空白）正好「AI处理」→ 往上找最小的浮动小视图（UIVisualEffectView / 可见底色 / 圆角 > 2 / 阴影，宽 ≤ 0.8 屏宽、高 ≤ 0.5 屏高；到全屏就停）藏掉，找不到只藏它自己。链上第一个非 UIKit、非标签 / 按钮、非全屏的类名记进 `WCGlowScreenshotAIClass`，运行时给它装 `didMoveToWindow`（核对签名，只装一个类），进窗口就在它子树里找并藏（0.05 / 0.15 / 0.3 秒再看）。**如果「AI处理」和「转发截图」在同一个没有单独底的浮窗里，会一起藏**（看诊断里的容器类链再收窄）。诊断 `shot ai hide via= hit= container= chain=`、`shot ai learned cls=`、`shot ai hook didMoveToWindow cls=`、`shot ai: not found in 2s` | src/ScreenshotAI.xm（新文件，没有 %hook） |
| 3 显示名 | 「微信聊天增强 · 版本」→「WCGlow · 版本」：旧设置页头部版本行、悬浮面板首页顶栏副标题、新样式首页版本行（control 的 Description 本来就以 WCGlow 开头，没改） | src/Settings.xm |
| 4 退群监控自定义 | 消息组「退群监控 / 监控范围 / 白名单」下面加（新样式子页是同一份行表，自动有）：**提示模板** `WCGlowLeaveTemplate`（文本框，默认 `{name} 退出了群聊 {time}`，多人「、」连，清空 = 默认）、**时间格式** `WCGlowLeaveTimeFormat`（0 HH:mm / 1 MM-dd HH:mm / 2 yyyy-MM-dd HH:mm:ss / 3 自定义 = `WCGlowLeaveTimeCustom`）、**名字 / 时间 / 其他文字颜色 × 浅 / 深**（`WCGlowLeave{Name,Time,Text}Color[Dark]`，#RRGGBB；选择方式和气泡颜色一样：预设 + 自定义… 系统取色器，存色走同一个 `wcgSaveBubbleColorFromPicker:`；「默认」= 删键 = 微信原样）。默认值下插入的文字和 0.0-9 一字不差。插提示时记「内容 → 群、用户名、每个名字的范围、时间范围」到 `Library/Caches/WCGlow/leave_tips.plist`（≤ 300 条，按时间丢最旧；消息内容仍是纯文本）。显示：UITableViewCell layoutSubviews（UIKitHooks.xm，**退群监控开着才进**，只在聊天页）在 cell 里 ≤ 6 层找文字命中记录、或命中当前模板正则（{name} = `(.+?)`，{time} = 时间格式里的字母串换 `\d+`）的 UILabel → 以它原来的 attributedText 为底上色、`NSLayoutManager` 按标签宽 / 行数 / 对齐 / 垂直居中算每个名字的位置，盖透明按钮（只有记录里有用户名的能点；旧提示只上色）。**没有 hook 系统消息 cell 的具体类**（类名没核对；用 UILabel 文字匹配代替），提示不是 UILabel 画的就不生效——看诊断 `leave tip cell styled … touchable= chain=`。点名字：`CContactMgr getContactByName:` → `getContactForSearchByName:` / `getContactByNameFromCache:`（前一个**猜的**，核对 1 参数返回对象）→ 只有用户名的 CContact（KVC `m_nsUsrName`，群号写 `m_nsChatRoomUsrName` **猜的**）；资料页 `ContactInfoViewController`（**猜的**）`initWithContact:` / `setM_contact:` / KVC `m_contact`，再 `setM_nsChatRoomUsrName:` / `setChatRoomUsrName:`（**猜的**），push 到聊天页的导航；失败提示 + 诊断 `leave profile usr= contact= via= open=` | src/LeaveMonitor.xm（`WCGLeaveBuildText`、`WCGLeaveTipsRecord/Load/Save`、`WCGLeaveTemplateRegex`、`WCGLeaveTipInfo`、`WCGLeaveTipApplyLabel`、`WCGLeaveGlyphRects`、`WCGLeaveTipCellApply`、`WCGLeaveOpenProfile`）；行在 src/Settings.xm（`wcgEditLeaveTemplate`、`wcgShowLeaveTimeFormatPicker`、`wcgShowLeaveColorPart:dark:`、`WCGLeaveColorPresets`、`WCGLeaveColorDetail`） |
| 5 聊天页液态玻璃 | 开关 **tag 62** `WCGlowChatGlass`（聊天页与会话列表，新消息提示玻璃上面）。开关开着才运行时装 BaseMsgContentViewController `viewDidLayoutSubviews` / `viewWillAppear:` / `viewDidDisappear:`（核对签名；viewWillAppear: 已有 Logos 钩子，运行时钩子包在它外面）。**底部**（先做）：SearchChatEmbed.xm `WCGChatInputGlassApplyEx` 加 gate `chatglass`（`WCGChatGlassWantsTool`：开关开着、输入栏在普通聊天页、不在查找面板卡片里），语音 / 表情 / + 后面圆玻璃（9473）、输入框胶囊玻璃（9474），和面板里同一套；`WCGChatInputGlassStripIfStale` / `WCGChatInputGlassHook` 跟着放行。输入栏整宽灰底 / 底图 / 空模糊、往上整宽容器底色、同层下面的安全区底条可逆清掉（`WCGChatGlassBarHook`，MMInputToolView layoutSubviews；表情 / 加号面板自己的底不碰）。消息表格（聊天页里最高的整宽 UITableView）frame 往下伸到输入栏底边、往上伸到窗口顶，`contentInset` 按 `adjustedContentInset` 补同样的量（扣掉系统自动加的安全区部分），往上伸时 contentOffset 跟着减，内容在屏幕上不动；记微信设的 base / 我们设的 set，当前值不等于 set 就当微信改过、以它为新的 base（键盘 / 表情面板升降时 UITableView layoutSubviews 钩子里重算，只管记过号的表格）。**顶部**：聊天页 `navigationItem` 的 standard / scrollEdge / compact 外观换成透明（原值记着，关掉换回；只作用这一页）；**原来的导航按钮不替换**（没有转发 target/action，点的就是原按钮）：导航栏里左（中线 < 35% 宽）右（> 65%）的 UIControl（高 20–54）和 `titleView`（标签并集）后面垫玻璃（tag **9481** `kWCGTagNavGlass`，在按钮里面最底层，按钮剪裁时放到父视图它下面；≤ 40 宽圆、宽的胶囊）。顶部灰条：聊天页视图 3 层内顶边 ≤ 4、宽 ≥ 80%、高 30–160 的 UIVisualEffectView 藏掉（记着）。查找面板卡片里的聊天页不碰。关掉 / 离开：布局钩子里全部换回（表格回 base、inset 回 base、外观回原值、灰条放回、导航栏玻璃拿掉）；viewDidDisappear 时栈顶不是聊天页就拿掉导航栏里的玻璃。**没真机验证**：微信要是自己按表格高度算「滚到最底」，最后一条可能被输入栏挡住一截；表格父视图要是剪裁，顶部不会透；导航栏要是微信自绘的底（不是系统外观），透明外观不起作用——看诊断。诊断 `chat glass hooks:`、`chat glass bar cleared n=`、`chat glass table et= eb= base= frame= inset=`、`chat glass nav left= right= title= ctrls=`、`chat glass top band hidden n=`、`chat glass restored`、`search chat input glass … gate=chatglass` | src/ChatGlass.xm（新文件，没有 %hook）；挂载 src/InputBar.xm（MMInputToolView layoutSubviews）、src/UIKitHooks.xm（UITableView layoutSubviews）、src/SearchChatEmbed.xm（gate） |

### 0.1-0 文件变动
- 新文件：`src/ScreenshotAI.xm`、`src/ChatGlass.xm`（都没有 %hook，运行时 MSHookMessageEx）。
- 新 tag：60 `WCGlowHideAIEmoji`、61 `WCGlowNoScreenshotAI`、62 `WCGlowChatGlass`；视图 tag `kWCGTagNavGlass` = 9481（所有跳过区间之外）。
- 新键（WCGKeys.h）：`WCGlowHideAIEmoji`、`WCGlowEmojiSearchVCClass`、`WCGlowNoScreenshotAI`、`WCGlowScreenshotAIClass`、`WCGlowChatGlass`、`WCGlowLeaveTemplate`、`WCGlowLeaveTimeFormat`、`WCGlowLeaveTimeCustom`、`WCGlowLeaveNameColor`、`WCGlowLeaveNameColorDark`、`WCGlowLeaveTimeColor`、`WCGlowLeaveTimeColorDark`、`WCGlowLeaveTextColor`、`WCGlowLeaveTextColorDark`。新缓存文件 `Library/Caches/WCGlow/leave_tips.plist`。
- %hook 集合没变；已有钩子里新加的调用：UIViewController presentViewController:（tag 60 开着时认表情搜索页）、UITableViewCell layoutSubviews（退群监控开着时）、UITableView layoutSubviews（tag 62 开着 / 改过时）、MMInputToolView layoutSubviews（tag 62）。`WCGSetPref` 写 60 / 61 / 62 的键时调 `WCGLazyHooksCheck`。
- 猜的名字（全部运行时核对后才调）：输入栏 `hideAllPanel` / `hideAllPanels` / `hidePanelAndKeyboard` / `hideKeyboardAndPanel` / `resetInputToolViewState`；`CContactMgr getContactForSearchByName:`；`ContactInfoViewController` 及其 `initWithContact:` / `setM_contact:` / `m_contact` / `setM_nsChatRoomUsrName:` / `setChatRoomUsrName:`；CContact 键 `m_nsChatRoomUsrName`；表情搜索页类名规则（含 Emoticon/Emoji + Search）；「AI找表情」「AI处理」的容器都是运行时按几何认的。

## 0.1-1（control 0.11.0；基于 0.1-0 `f00cf9b`）
3 项 + 版本号，每项一个提交；每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。没有新开关；新钩子都是运行时 MSHookMessageEx、开关开着才装（tag 62 / tag 59 / tag 58 原来的开关）。版本：`kWCGPluginVersion` = 0.1-1，control 0.11.0（0.1-0 ↔ 0.10.0，0.1-1 ↔ 0.11.0）。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 聊天页液态玻璃重做（tag 62） | 0.1-0 设备诊断：导航栏是微信自己的 `WCCustomNavigationBar`（nav.navigationBar 的类），透明外观无效、栏里找不到 UIControl（`ctrls=-`），按钮后垫玻璃落空；表格伸到栏下，消息在原标题 / 按钮后面透出来；底部 `glassOn=0`。**顶部**：开关开着、聊天页是栈顶：导航栏（nav.navigationBar + 聊天页视图 3 层内顶边 ≤ 4、类名含 NavigationBar 的整宽视图）alpha 0（原值记在聊天页上；viewWillAppear: 跟转场淡出，viewWillDisappear: 跟转场换回，取消的右滑在 completion 里再藏；关开关 / 进查找卡片换回）。聊天页视图最上面加浮层 `WCGCGOverlay`（tag **9482** `kWCGTagChatOverlay`，hitTest 点到自己返回 nil = 空白处穿透）：顶部安全区下一排 44pt 玻璃圆 / 胶囊（`WCGSearchGlassButton`）——‹ → `leftBarButtonItems` 第一个有动作的（`WCGSearchItemFire`）→ 栏里最左有 target / 手势的控件 → `popViewControllerAnimated:`；标题胶囊 → 文字取 `navigationItem.titleView`（MMTitleView）里看得见的标签：大字（≥ 最大字号 − 1）按 x 连一行（最后一段像「(22)」就当人数后缀，名字过长截名字保留人数），小字一行副标题；每秒刷新；点 → titleView 是控件就 sendActions、子控件 / 点按手势（私有 `_targets`，@try）调 target/action、都没有不动；🔍（`WCGChatSearchButtonEnabled` 且聊天页 responds `onSearchButton:` 才显示）→ `[[WCGFeatureHelper shared] onChatSearchTap:nil]`（先设 `gWCGSearchVC`）；… → `rightBarButtonItems` 里不是 `kWCGTagChatSearchBtn` 的第一个有动作的 → 栏里最右的 UIButton。长按表情的静态截图在最上面时浮层放到它下面。表格：照 0.1-0 伸到窗口顶 / 输入栏底，`contentInset.top` 改成可见区从浮层底边开始（聊天页记 `ovB` = 浮层底边窗口 y）。**底部**：`WCGChatGlassWantsTool` 改为 `WCGChatGlassToolWhyNot` 逐条给原因（off / noWindow / hidden / embedHost / liveEmbed / noChatVC / notLoaded / notInVC(类) / cardHost），聊天页布局时 `WCGCGBottomApply` 自己找输入栏、在输入栏上记它属于哪个聊天页（`kWCGCGToolChatKey`，门槛优先认它，不只靠 `baseMsgContentViewController` / 响应链），直接调 `WCGChatInputGlassApplyEx` + `WCGChatGlassBarHook`。0.1-0 的透明外观、导航按钮后垫玻璃（9481）、viewDidDisappear: 钩子去掉。诊断：每次启动一次 `chat glass bar tree <类><frame>:`（栏子树每行：类、frame、H/A0、文字、`tgt=类:action`、`gr=n`；再列 left / right item 的 tag/title/target/action/customView、titleView 类）；`chat glass overlay on bar= bars= ovB= back= more= search= title=`；`chat glass tap back/title/search/more via=`；`chat glass gate no why=`；`chat glass bottom glassOn= why= tool=`；`chat glass hooks: viewDidLayoutSubviews,viewWillAppear:,viewWillDisappear:` | src/ChatGlass.xm（`WCGCGOverlay`、`WCGCGActions`、`WCGCGOverlayOf/Layout/RefreshTitle`、`WCGCGTitleTexts`、`WCGCGFitTitle`、`WCGCGBarsOf/Hide/Restore`、`WCGCGBarTreeDump`、`WCGCGBarControl`、`WCGCGFireTapGR`、`WCGCGBottomApply`、`WCGChatGlassToolWhyNot`、`WCGCGHookWillDisappear`） |
| 2 退群提示认系统消息 cell + 设置二级页（tag 59） | 0.1-0 设备上提示插进去了（灰色居中一行），但从没出现 `leave tip cell styled`：文字不是 UILabel。**显示**：UITableViewCell layoutSubviews（退群监控开着）先找 contentView 下 ≤ 3 层 responds `viewModel` → `messageWrap` 的消息视图（`WCGLeaveMsgViewOf`）；`m_uiMessageType` == 10000 且 `m_nsContent` 命中记录 / 模板才处理，别的 type 直接跳过（不再逐个扫 UILabel；认不出消息视图才走 0.1-0 的 UILabel 扫描）。每个消息视图类第一次记 `leave tip sys cell cls= super= frame= content=:` + 整棵子树（类、frame、H/A0、`text"…"` / `attr"…"`；只对 UILabel / UITextView 和类名含 Label/Text/Rich/CoreText 的视图 respondsToSelector 后 KVC 读 text / attributedText）。文字视图（`WCGLeaveFindTextView`：文字和内容对得上的，UILabel 优先 → 类名像文字视图、没读到字、面积最大的；结果记在消息视图上）是 UILabel → 0.1-0 上色；否则原视图 alpha 0（原值记在它上面）、contentView 同位置盖 UILabel（tag **9483** `kWCGTagLeaveOverlay`，居中、numberOfLines 0、字体 / 颜色取原视图 font / textColor / attributedText 首字，没有用 12pt 灰；比原视图宽到左右各留 16；内容需要的高比原视图高就上下撑开），再走 `WCGLeaveTipApplyLabel`（上色 + 名字按钮）；cell 复用成别的消息就拿掉盖的标签、原视图 alpha 换回。诊断 `leave tip sys overlay tv= via= frame= font=`、`leave tip sys cell no text view cls=`、`leave tip cell styled … overlay=`。**多行**：模板里真换行保留，字面 `\n` 换成真换行写进消息内容（微信按内容算行高）。**旧提示**（0.1-0 插的、没记用户名）：有群号（记录或 wrap 的 `m_nsFromUsr`）就按「、」拆名字，用群成员（`WCGLeaveMembersOfContact`）每人的 `m_nsRemark` / `m_nsNickName` 对回用户名（缓存「群\|名字」，≤ 300），诊断 `leave tip resolve names= ok= group=`。**点名字 → 资料页**：学微信点头像的路：退群监控开着时给 `CommonMessageCellView`、`BaseMsgContentViewController`、消息视图的 `delegate` 类（cell 钩子里第一次见到）装记录钩子——只挑类自己的方法里名字同时含 head/avatar 和 click/tap/touch/press、不含 long、返回 void、0～2 个对象参数的（每类 ≤ 12，同名方法已装在父 / 子类上跳过，≤ 9 个类），钩子只记 `leave learn avatar fire cls= hooked= sel= args= usr=` 再原样调原方法；触发者不是视图、1 个参数且是 CContact / CMessageWrap / NSString → 存 `WCGlowLeaveProfileLearn`（「类\|方法\|种类」，诊断 `leave learn avatar saved`）。点名字先 `WCGLeaveOpenViaLearned`：目标 = 聊天页本身是这个类 → 聊天页对象实例变量里这个类的 → 可见消息视图的 delegate；核对 responds + 3 参数 + 对象参数 + 返回 void；参数现造（NSString = 用户名；CContact = `WCGLeaveContactFor`；CMessageWrap = `initWithMsgType:1`，from = 群、to = 自己、`m_nsRealChatUsr` = 用户名）；没用上再走 0.1-0 的 ContactInfoViewController；诊断 `leave profile … open= learned=`。**设置**：消息组（新样式子页同一行表）只留一行「退群监控」（摘要 已开 / 已关，sel `wcgOpenLeavePage`）→ 二级页（行表 `WCGLeaveSections()`：开关 tag 59、监控范围、白名单、提示模板、时间格式、名字 / 时间 / 其他文字颜色 × 浅 / 深，键 / tag 不变）：新样式页 push `WCGStyledSettingsController`（`WCGSettingsModeLeave` = 3），悬浮面板 push `WCGPanelPageController`（`wcgLeave`），没有导航就套导航弹出（左上「关闭」）。开关状态串（`WCGAllSwitchRows`）和设置搜索都包含这页。提示模板改成多行编辑页 `WCGLeaveTemplateEditor`（UITextView，pageSheet 中 / 大两档，取消 / 默认 / 保存；清空 = 默认；行摘要里换行显示「⏎」） | src/LeaveMonitor.xm（`WCGLeaveMsgViewOf`、`WCGLeaveSysStyle/Unstyle`、`WCGLeaveFindTextView`、`WCGLeaveViewText`、`WCGLeaveTreeDump`、`WCGLeaveTextStyle`、`WCGLeaveResolveName/Ranges`、`WCGLeaveAvHookClass`、`WCGLeaveAvSeen`、`WCGLeaveAvHook0/1/2`、`WCGLeaveOpenViaLearned`）；src/Settings.xm（`WCGLeaveSections`、`WCGLeaveTemplateEditor`、`WCGSettingsViewController (WCGLeavePage) wcgOpenLeavePage`） |
| 3 长按表情搜表情更快（tag 58） | 长按 `minimumPressDuration` 0.45 → **0.3**（已装的手势在核对时改）。无感打开（`WCGEmojiQuietOpen`）后同步马上 `WCGEmojiTrySearch`（去掉 0.35 秒等待；找不到每 0.1 秒再试，最多 8 次）。**学**：无感打开期间（phase 1）UIKitHooks.xm 的 `presentViewController:animated:completion:` 钩子 %orig 后调 `WCGEmojiPresentSeen`：记弹出者（chat / nav / 类名）、presented 类和 style、容器（非导航的 presented，如 MMPageSheetContainerViewController）、导航、根控制器（导航第一个）类和父类链、根 / 容器自己的 `init*` 方法名 + 类型编码、根控制器（类链到 UIViewController）不为空的对象实例变量：值是现场对象的记种类（chat / tool / board / boardDelegate / presenter / nav / chatUsr），数字和 ≤ 64 字字符串记常量；表情面板 delegate 类和它名字含 search 的方法（只记名字）。存 `WCGlowEmojiDirectLearn`（字典：root / nav / container / presenter / style / ctx / consts / rootInits / boardDelegate）。诊断 `emoji learn present … / root inits= containerInits= / ctx= rootIvars: / container ivars: / board= delegate= searchMethods=`（每个根类一次，详细诊断开着每次）。**直接弹**（`WCGEmojiDirectTry`，长按一开始就试，面板开没开都试）：学过、根类是 UIViewController 子类、导航类是 UINavigationController 子类、**根类自己没有 initWith… 方法**（有 = 微信用带参数的 init，不猜参数）、ctx 每个都能找回（chat / tool / nav / chatUsr / boardDelegate = 聊天页或输入栏本身或它们实例变量里那个类的对象；board 找不回 = 不行）→ `[根类 new]`，现场变量按 `set<Name>:`（核对 1 个对象参数）否则 KVC 写实例变量，常量 KVC（@try），导航 `initWithRootViewController:`；容器类有猜的单参数 init（`initWithContentViewController:` / `initWithRootViewController:` / `initWithViewController:`，核对签名）才包容器并用学到的 style，否则导航 `UIModalPresentationPageSheet`；从学到的弹出者（聊天页或它的导航）present，完成后把输入框里的字（去首尾空白、1–30 字）填进搜索页第一个 UISearchBar / UITextField（发 textDidChange / EditingChanged）。诊断 `emoji direct shown root= wrap= ctx= presenter= prefill= t=`、`emoji direct skip why=`（同样的原因只记一次）、`emoji direct prefill field= len=`、`emoji direct build/present EXC … -> panel`。任何一块不行走原来的无感面板路 | src/EmojiSearch.xm（`WCGEmojiPresentSeen`、`WCGEmojiIvarScan`、`WCGEmojiCtxKind`、`WCGEmojiChatUsr`、`WCGEmojiInitNames`、`WCGEmojiDirectTry`、`WCGEmojiCtxResolve`、`WCGEmojiPrefill`）；挂载 src/UIKitHooks.xm（presentViewController:） |

### 0.1-1 文件变动
- 新 tag：视图 `kWCGTagChatOverlay` = 9482、`kWCGTagLeaveOverlay` = 9483（都在跳过区间之外）；`kWCGTagNavGlass` 9481 不再创建（enum 留着）。没有新开关 tag。
- 新键（WCGKeys.h）：`WCGlowLeaveProfileLearn`、`WCGlowEmojiDirectLearn`（都是学习结果，不是设置）。
- %hook 集合没变；UIViewController presentViewController: 里多一个调用（`WCGEmojiPresentSeen`，不在无感打开期间直接返回）。运行时钩子：BaseMsgContentViewController `viewWillDisappear:`（替换 0.1-0 的 viewDidDisappear:）；退群监控的头像点按记录钩子（类 / 方法运行时按名字和签名挑）。
- 猜的名字（全部运行时核对后才调 / 读）：聊天页 / 联系人上的 `m_nsUsrName` / `chatUsrName` / `m_nsChatUsrName` / `m_contact` / `contact`（只读，给表情搜索页现场变量对比用）；容器 init `initWithContentViewController:` / `initWithRootViewController:` / `initWithViewController:`；头像点按方法是按名字规则挑的（不是猜一个具体名字），学到之后才调；CMessageWrap 键 `m_nsRealChatUsr`（造参数时写，@try）。

## 0.1-2（control 0.12.0；基于 0.1-1 `eecee75`）
2 项 + 版本号，每项一个提交；每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。没有新开关 / 新键 / 新 tag；表情没改；聊天页液态玻璃（0.1-1 设备上顶 / 底都好了）没碰。版本：`kWCGPluginVersion` = 0.1-2，control 0.12.0（0.1-N ↔ 0.1N.0）。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 图片缩略图白角（滑杆「图片视频圆角」） | 0.1-1 设备诊断：视频好了；图片 `media corner cell=ImageMessageCellView thumb=YYAsyncImageView {101, 220}`，缩略图圆了但四角白。只对类名含 `ImageMessageCellView` 的 cell、滑杆 > 0（视频照 0.0-9 只圆缩略图）：①缩略图往上的父视图链，frame（换到 cell 坐标）和缩略图每边差 ≤ 2pt 的一路 cornerRadius + masksToBounds + continuous，遇到对不上的停（不含 cell）；②cell 子树（≤ 8 层、≤ 300 个视图，跳过缩略图子孙、父视图链、我们的 tag 区间、类名含 Head）里别的视图和它们的纯图层（两层），frame 差 ≤ 2pt 的：同样圆角 + 剪裁、非透明底色清掉；③缩略图、直接父视图（不论大小）、匹配的父视图 / 兄弟视图上有 `layer.mask`（不是我们的）就换成我们的 `CAShapeLayer`（圆角矩形 = 缩略图在那一层里的位置，路径按「bounds\|rect\|r」签名才重算）。原值（cr / mtb / cornerCurve / 底色 / 原遮罩；`rounded` / `bgSet` 标记只换回改过的部分）记在各图层上（关联对象），改过的图层列表记在 cell 上；滑回 0、缩略图换了（复用）都 `WCGMediaXRestore` 全部换回。每次 layoutSubviews 都重跑（幂等，值相同不写），微信重设遮罩 / 底色会再盖。诊断：每次启动一次 `media corner image tree cell= thumb= <缩略图在 cell 里的 frame>:`（整棵子树：视图类 + frame + H/op/a + bg=RRGGBB/alpha + cr + mtb + mask=类(img) + border=宽/色 + contents + img 尺寸，纯图层行首 `L`，CAShapeLayer 加 fill / stroke；缩略图行首 `*`）；`media corner image extras chain= sib= masks= r= thumb=`（每 cell 计数变了才记，共 6 条） | src/MiscUI.xm（`WCGMediaXApply`、`WCGMediaXRestore`、`WCGMediaXRound`、`WCGMediaXClearBg`、`WCGMediaXMask`、`WCGMediaXRemember`、`WCGMediaXNear`、`WCGMediaXTreeDump` / `WCGMediaXDumpView` / `WCGMediaXDumpLayers` / `WCGMediaXLayerDesc` / `WCGMediaXColorStr`）；挂在 `WCGMediaCornerApply`（CommonMessageCellView layoutSubviews，src/Sort.xm） |
| 2 退群提示布局后处理 + 点名字开资料（tag 59） | 0.1-1 设备诊断：`leave tip sys cell cls=SystemMessageCellView super=BaseMessageCellView<BaseChatCellView<UIView frame={{0,0},{0,0}}` 然后 `no text view`——UITableViewCell layoutSubviews 时消息视图还没布局。**布局后**：退群监控开着时（`WCGLeaveHooksInstall` 的主线程块）运行时给 `SystemMessageCellView` 装 `layoutSubviews` / `didMoveToWindow`（`WCGLeaveSysHookClass`：核对返回 v、0 参数；`WCGLeaveTipCellApply` 见到 type 10000 的消息视图类也装；≤ 5 类，和已装类有父子关系就跳过，免得原 IMP 查表转圈）：%orig 后消息视图有大小、在窗口里 → 往上 ≤ 8 层找 UITableViewCell → `WCGLeaveTipCellApply`（`gWCGLeaveSysBusy` 防重入）；didMoveToWindow 下一轮再看。`WCGLeaveSysStyle` 见到消息视图 {0,0} 就 `WCGLeaveSysLater`（下一轮 + 0.2 秒各一次，每段「没大小」最多两次，有大小时清零）。**找字**：`WCGLeaveViewText` 改为任何 responds `text` / `attributedText` 的视图都 KVC 读（@try），不再限类名；UILabel → 0.1-0 上色；别的文字视图 → 0.1-1 藏它 + 盖标签；**都没有**：图层树（≤ 9 层）里字对得上的 `CATextLayer` → 取它的字体（富文本第一个字 / fontSize）、颜色、位置（`WCGLeaveFindTextLayer`、`WCGLeaveLayerTextStyle`）；然后 `WCGLeaveSysHideAll`：消息视图的子视图（原来就 hidden 的不管）和纯图层全部 hidden、消息视图自己有 contents（自绘）就 alpha 0，原值记在 cell 上（`kWCGLeaveHiddenAllKey`，[对象, 原值, v/l/a]），微信重新显示 / 新加的再藏；`WCGLeaveSysUnstyle`（复用成别的消息 / 内容不再命中）全部换回。盖的标签照旧（tag 9483 居中多行，区域 = CATextLayer 位置 → 原内容并集 → 消息视图左右缩 16；左右放宽到 contentView 留 16；高不够上下撑开；字体默认改 13），`WCGLeaveTipApplyLabel` 上色 + NSLayoutManager 名字按钮。诊断：`leave tip sys cell post-layout cls= super= frame= contents= content=:`（每类一次，布局后才记；子树每行：类 + frame + H/A0 + contents + text/attr；纯图层 `L 类 frame H op0 str"…" fs= contents bg`）、`leave sys hooks cls=: layoutSubviews,didMoveToWindow`、`leave tip sys overlay tv= via=text/cls/textLayer/hideAll hid= frame= font=`。**点名字**：`WCGLeaveOpenProfile` 在响应链里找 `BaseMsgContentViewController`（没有才用第一个控制器）；联系人 `WCGLeaveContactFor`：`getContactByName:` → `getContactForSearchByName:` / `getContactByNameFromCache:` → **群成员查找**（CContactMgr、`CGroupMgr`（MMServiceCenter getService:，**猜的类**）、群联系人的 `m_chatRoomData` 上，名字以 get 开头且含 member、返回对象、1～2 个对象参数的方法，每对象 ≤ 6 个，参数 (用户名) / (用户名, 群) / (群, 用户名)；结果必须是 CContact 且 `m_nsUsrName` 对得上；via 记「mgr/group/roomData.方法」）→ `[[CContact alloc] init]` + KVC `m_nsUsrName`（+ 猜的 `m_nsChatRoomUsrName`）。打开顺序：学到的路（设备学到 `BaseMsgContentViewController\|headerImageClicked:\|CContact`，`WCGLeaveOpenViaLearned`）→ **直接试聊天页 `headerImageClicked:`**（核对 3 参数、对象参数、返回 v）→ 0.1-0 ContactInfoViewController。诊断 `leave profile open via= usr= ok= chat=`（新）+ 原来的 `leave profile usr= contact= via= open=` | src/LeaveMonitor.xm（`WCGLeaveSysHookClass`、`WCGLeaveSysLayoutHook`、`WCGLeaveSysWindowHook`、`WCGLeaveSysPing`、`WCGLeaveSysOrigFor`、`WCGLeaveSysLater`、`WCGLeaveSysHideAll`、`WCGLeaveFindTextLayer`、`WCGLeaveLayerTextStyle`、`WCGLeaveLayerDesc` / `WCGLeaveDumpLayers` / `WCGLeaveDumpView` / `WCGLeaveTreeDump`、`WCGLeaveSysStyle`、`WCGLeaveSysUnstyle`、`WCGLeaveContactFor`、`WCGLeaveOpenProfile`） |

### 0.1-2 文件变动
- 只改了 `src/MiscUI.xm`、`src/LeaveMonitor.xm`、`Tweak.xm`（版本号）、`control`（0.12.0）、文档。没有新文件 / 新键 / 新 tag；%hook 集合没变。
- 新运行时钩子（退群监控开着才装）：`SystemMessageCellView` `layoutSubviews` / `didMoveToWindow`（以及 type 10000 消息视图的其它类，父子类不重复）。
- 猜的名字（全部运行时核对后才调 / 读）：`CGroupMgr`（服务类）；群成员查找是按名字规则（get…member…）挑方法，不是具体名字；`m_chatRoomData`（读，0.0-9 起就在候选里）；`headerImageClicked:` 来自设备学习结果（不是猜的），调用前核对签名。

## 0.1-2b（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2 `5f3f94f`）
7 项，每项一个提交；每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。用户要求版本号不动。新开关 tag 63、64（62 之后）默认关；新视图 tag 9484–9486（跳过区间之外）；新运行时钩子只在开关开着时装。代码里的说明注释带「0.1-2b」。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 顶部细线（tag 62） | 0.1-2 截图：浮层正下方一条 1px 整宽线。浮层布局后（`WCGCGNavApply`，0.5 秒节流）在**导航控制器视图**（≤ 7 层；不进滚动视图 / 我们的浮层 / 已藏的栏（alpha 0）/ 9431–9482 的我们的视图）找：看得见、高 ≤ 1.5pt、宽 ≥ 90% 屏宽、窗口 y 在 [0, 浮层底边 + 60] 的视图和纯图层（每个视图两层）→ `hidden = YES`，原值记在聊天页 `sv[@"hair"]`；系统导航栏 `shadowImage` 换空图、`standardAppearance.shadowColor` 清（原值记 `sv[@"navShadow"]`）。换回：关开关 / 进卡片（`WCGCGVCRestore`）、`viewWillDisappear:`（导航控制器视图是共用的；之后布局再藏）。诊断 `chat glass hairline hid= maxY= root= <类frame / L 图层类frame …>`（每个聊天页一次，最多 8 条）——**hid=0 就是线不在导航控制器视图里**，回传整行 | src/ChatGlass.xm `WCGCGHairGeom`、`WCGCGHairApply`、`WCGCGHairRestore` |
| 2 标题胶囊（tag 62） | 胶囊可用宽 = ‹ 右边 +8 到 🔍（没有就 …）左边 −8；放得下时仍居中（左右对称宽），放不下就铺满这段。名字 + 人数按 16pt 量，放不下每次 −0.5 直到 12pt（75%）；12pt 还放不下：名字放进剪裁框 `nameClip` 跑马灯（`CAKeyframeAnimation` `transform.translation.x`：停 1.5 秒 → 25pt/秒滚到末尾 → 停 1.5 秒 → 滚回，无限循环，`removedOnCompletion = NO`；动画被系统拿掉时每秒的标题刷新补上），人数「(22)」`tailLabel` 固定在胶囊右边；副标题照旧截断。原来截名字的 `WCGCGFitTitle` 删了；`titleLabel` 留着只给诊断用（隐藏）。诊断 `chat glass title marquee fs= name= tail= clip= pill=`（最多 4 条） | src/ChatGlass.xm `WCGCGOverlayRefreshTitle`、`WCGCGMarqueeEnsure`；`WCGCGOverlay` 新属性 `nameClip / nameLabel / tailLabel / marquee / marqueeDist` |
| 3 气泡液态玻璃（新开关 **tag 63**） | 键 `WCGlowBubbleGlass`（`kWCGKeyBubbleGlass`），「气泡与头像」组「圆角气泡」下面；读取 `WCGBubbleGlassEnabled()`。挂在原来的 `WCGBubbleApplyEx`（CommonMessageCellView layoutSubviews，src/Sort.xm）：只认 `TextMessageCellView`（引用回复也是这个类；**没核对有没有单独的引用 cell 类**），图片 / 视频 / 文件 / 表情不进来。同一气泡的图片块照圆角气泡的规则找（`getBgImageView` + 横向重合 + 上下相连），alpha 0（同一份 `WCGBubbleHiddenSet`）；在同层最底那块图下面插玻璃（tag **9484** `kWCGTagBubbleGlass`，记在 cell 上）：`UIGlassEffect` `effectWithStyle:0`（类和方法运行时核对），我的气泡 `setTintColor:`（核对 responds）= 「我的气泡」颜色（没设 = #95EC69 / 深色 #3EB575）alpha 0.35 / 0.42，对方不染；没有 UIGlassEffect → `UIBlurEffect systemThinMaterial` + contentView 底色。去掉尖角那侧 5.5pt，圆角 = 「气泡圆角」滑杆，长消息分段按 `WCGBubbleSplitPos` 接缝不圆；深浅 / 设置变了（`gWCGPrefGen`）重建。开了玻璃就拿掉圆角色块；只开圆角气泡就拿掉玻璃；两个都关 `WCGBubbleRestore` 全换回。「气泡圆角」和四个颜色行在两个开关任一开着时可用；切 tag 30 / 63 刷新可见 cell。诊断 `bubble glass cell= via=glass+tint/glass/blur self= r=`（最多 4 条） | src/Bubble.xm `WCGBubbleGlassEnabled`、`WCGBubbleGlassTint`、`WCGBubbleGlassMake`、`WCGBubbleGlassPlace`、`WCGBubbleGlassRemove`；行在 src/Settings.xm |
| 4 底部tab悬浮玻璃（新开关 **tag 64**） | 键 `WCGlowTabGlass`（`kWCGKeyTabGlass`），「聊天页与会话列表」组「聊天页液态玻璃」下面；读取 `WCGTabGlassEnabled()`。新文件 src/TabGlass.xm（没有 %hook）。挂载：src/UIKitHooks.xm 本来就装着的 `UITabBar layoutSubviews`，%orig 之后、开关开着或改过（`gWCGTabGlassTouchedN`）才调 `WCGTabGlassLayout`。只认主 tab 栏（`WCGTabIsMain`：栏的 delegate 是 UITabBarController、它的视图铺满窗口、栏和窗口同宽）。①栏子视图里类名含 Background / 宽 ≥ 90% 的非按钮 / 高 ≤ 1.5 宽 ≥ 50% 的细线 → hidden（原值记在栏上，原来就藏的不管）；`translucent = YES`（原值记着）。②最底层胶囊玻璃（tag **9485** `kWCGTagTabGlass`，`WCGMakeGlassView(systemChromeMaterial)`，0.5pt 边）：x 16、宽 W−32，底边离栏底 `max(8, safeBottom−13)`（Face ID 机 ≈ 21pt，home 指示条上约 8pt），高 = 按钮区（H − safeBottom）+ 10；上面一块浅色选中胶囊（tag **9486** `kWCGTagTabPill`，浅色 黑 7% / 深色 白 16%）。③按钮不换不重建：类名含 `TabBarButton` 的直接子视图（没有就宽 < 一半的直接子 UIControl），按 x 排序、在胶囊内（左右各缩 6）等分挪 frame，%orig 排的 frame 记着（换回用）；角标 / 红点是按钮子视图跟着走，点的还是原按钮。④开关开着时运行时钩 `UITabBar setSelectedItem:`（`WCGTabGlassInstall`，核对 v@:@，只装一次，`WCGLazyHooksCheck` 调），选中胶囊弹簧动画挪过去。关掉：拿掉两块、藏的放回、按钮 frame / translucent 换回、`setNeedsLayout`；切 tag 64 时 `WCGTabGlassRefresh` 让所有 UITabBar 重新布局。诊断：每次启动一次 `tab glass tree cls=<类链> frame= safeB= translucent= items= delegate=:`（子树 3 层）、`tab glass on cls= btns= btnCls= hid= cap= sel=`、`tab glass skip not-main cls= delegate=`、`tab glass: no buttons`、`tab glass hooks:`、`tab glass restored`、`tab glass EXC`；3 秒没布局过主 UITabBar 记 `tab glass: no main UITabBar laid out in 3s; tabbar-like=`（窗口里类名含 TabBar 但不是 UITabBar 的视图）。**没真机验证**：translucent 打开后会话列表最后一行会不会被玻璃挡住取决于微信是否按 safeArea / adjustedContentInset 留底 | src/TabGlass.xm（`WCGTabIsMain`、`WCGTabButtons`、`WCGTabTreeDump`、`WCGTabCapsule`、`WCGTabPillMove`、`WCGTabApply`、`WCGTabRestore`、`WCGTabGlassLayout`、`WCGTabHookSetSel`、`WCGTabGlassInstall`、`WCGTabGlassRefresh`）；挂载 src/UIKitHooks.xm；行在 src/Settings.xm |
| 5 退群监控去重（tag 59 本身，一直生效） | 0.1-2 设备诊断：每次启动同样的命中（471→470、500→498 left=16、361→354、23→22），同一批人重复提示——微信启动先给缓存成员列表、再给服务器列表。`WCGLeaveCompare` 重写：**持久基线** `Library/Caches/WCGlow/leave_members.plist`（群 → `{m: 用户名数组, r: 已报退群人, t0: 建基线时间}`，脏了 2 秒后后台原子写）；只记监控范围内的群。规则：第一次见到群 = 只建基线（`leave baseline`，前 12 个群记诊断）；建基线 60 秒内的减少只更新基线（`leave settle`）；候选 = 基线 − 新列表 − 自己 − 已报；一次少 > 10 且 > 50% = 半份列表，跳过且**不动基线**；60 秒内刚加进基线又不见的 = 瞬时，不算（`transient=`）；已报的人重新出现要在之后的更新里连续 ≥ 60 秒才移出已报名单，期间又不见 = 瞬时；候选挂起 3 秒（主线程 `WCGLeaveFlush`），到时还不在最新列表、也没报过才插提示（`WCGLeaveInsertTip` 不变）并加进已报；回来的取消（`leave transient cancelled`）。基线 = 处理后的最新列表。保留进程内 2 秒去重；去掉 0.0-9 的进程内旧列表缓存（`gWCGLeaveCache`）和 hook 前旧列表的作用（旧列表只记进诊断 old=）。退群监控页加行「重新开始记录」（`wcgLeaveResetRecordConfirm` → 确认 → `WCGLeaveResetRecord`：清基线 / 已报 / 挂起，删文件）。诊断 `leave hit src= group= old= base= new= left= reported= transient= pend=`、`leave confirm group= n= dup=`、`leave skip partial … base=`、`leave record reset groups=`、`leave members save failed` | src/LeaveMonitor.xm（`WCGLeaveStoreLoadLocked`、`WCGLeaveStoreSaveSoon`、`WCGLeaveResetRecord`、`WCGLeaveFlush`、`WCGLeaveCompare`）；行在 src/Settings.xm |
| 6 退群提示 RichTextView（tag 59） | 0.1-2 设备诊断：`SystemMessageCellView {0,0,440,33} > UIView{440,21} > [UIView 灰底胶囊 {101.5,0,237,21}, RichTextView {111.5,2,217,17}(字), UIView 同大小 hidden]`，之后没有 overlay / styled 行。`WCGLeaveFindTextView`：类名含 `RichText` 的视图直接当文字视图（UILabel 字对得上仍优先），via=`richtext`；照 0.1-1 藏它（alpha 0，原值记着，复用 / 不命中换回）。**胶囊**：`WCGLeavePillFor`（cell 上记着的那块优先；否则同父视图、看得见、frame 包住文字视图（容差 1pt）的兄弟里面积最小的）→ `WCGLeavePillLayout`：内边距 = 原胶囊和文字视图的差（10 / 2），按我们的字（字体：文字视图 `font` KVC 核对，否则 13）算多行大小（宽 ≤ 父视图宽 − 32），胶囊宽 = 字宽 + 2×内边距、高 = max(原高, 字高 + 2×内边距)，中线不变、左右不出父视图 16pt、上下不出 cell（往上挪 / 截高）；原 frame 记在 cell（`kWCGLeavePillKey`：orig / set，胶囊当前 frame 不是我们设的 = 微信重排过，以它为新原值），`WCGLeaveSysUnstyle` 换回。标签（tag 9483）frame = 胶囊内区换到 contentView 坐标（在 contentView 里，名字按钮能点），胶囊模式不再走「放宽到两边 16 / 撑高」。点名字照 0.1-2（学到的 `headerImageClicked:` 等）。`WCGLeaveSysStyle` 外面接异常记 `leave tip sys EXC stage=style`（0.1-2 设备上树记完就没下文，多半是中途异常被吞了），胶囊排版异常 `stage=pill`。诊断 `leave tip sys overlay tv= via=richtext hid= frame= font= pill=类frame`（最多 6 条）、`leave tip cell styled … overlay=1`、`leave profile open via= usr= ok= chat=` | src/LeaveMonitor.xm（`WCGLeaveFindTextView`、`WCGLeavePillFor`、`WCGLeavePillLayout`、`WCGLeaveSysStyle`、`WCGLeaveSysUnstyle`、`WCGLeaveTipCellApply`） |
| 7 图片白角（滑杆「图片视频圆角」） | 0.1-2 设备诊断：`ImageMessageCellView > UIView{{65,18},{100,220}} bg=FFFFFF cr=4 mtb border=0.3/000000/0.10 > *YYAsyncImageView`。父视图链里：对得上的视图（每边差 ≤ 2pt）和**直接父视图（大小差 ≤ 6pt）**都清底色（`WCGMediaXClearBg`）、`borderWidth = 0`（新 `WCGMediaXClearBorder`，原值 `bw` 记在图层上）、圆角 = 滑杆 + 剪裁；`WCGMediaXRestore` 也换回 borderWidth。诊断 `media corner image extras chain= sib= masks= pfix= r= thumb=` | src/MiscUI.xm（`WCGMediaXClearBorder`、`WCGMediaXApply`、`WCGMediaXRestore`） |

### 0.1-2b 文件变动
- 新文件：`src/TabGlass.xm`（没有 %hook；Makefile 按通配符收进来）。改：`src/ChatGlass.xm`、`src/Bubble.xm`、`src/LeaveMonitor.xm`、`src/MiscUI.xm`、`src/Settings.xm`、`src/Prefs.xm`、`src/UIKitHooks.xm`、`WCG.h`、`WCGTags.h`、`WCGKeys.h`、文档。`Tweak.xm` / `control` 没动（版本号不变）。
- 新开关 tag：63 `WCGlowBubbleGlass`（气泡液态玻璃）、64 `WCGlowTabGlass`（底部tab悬浮玻璃），都默认关；`WCGSetPref` 写 `WCGlowTabGlass` 时调 `WCGLazyHooksCheck`。
- 新视图 tag：`kWCGTagBubbleGlass` 9484、`kWCGTagTabGlass` 9485、`kWCGTagTabPill` 9486（都在跳过区间之外）。
- 新缓存文件：`Library/Caches/WCGlow/leave_members.plist`。
- %hook 集合没变；已有钩子里新加的调用：UITabBar layoutSubviews（tag 64 开着 / 改过）；CommonMessageCellView layoutSubviews 的 `WCGBubbleApply` 里多了 tag 63 分支。新运行时钩子：`UITabBar setSelectedItem:`（tag 64 开着才装）。
- 猜的名字 / 规则（全部运行时核对）：`UIGlassEffect` `effectWithStyle:` / `setTintColor:`；tab 按钮类名规则（含 `TabBarButton`）、栏底类名规则（含 `Background`）；系统消息文字视图类名规则（含 `RichText`，来自设备诊断）、灰底胶囊按几何认；引用回复是不是 `TextMessageCellView` 没核对。

### 0.1-2b 下次诊断要看
- `chat glass hairline hid=`：hid=0 说明线不在导航控制器视图 / 不是 ≤ 1.5pt 的视图或图层（可能是表格顶部或窗口里别的层）；hid>0 但截图还有线就看列出的 frame 对不对。
- `chat glass title marquee`：长群名时有没有出现、fs 是不是 12。
- `bubble glass … via=`：iOS 27 上应是 `glass+tint`（我的）/ `glass`（对方）；`blur` = 没拿到 UIGlassEffect。
- `tab glass tree` + `tab glass on btns= btnCls= sel=`：确认微信的 tab 栏类、按钮类、个数；`skip not-main` / `no buttons` / `no main UITabBar` 任一出现都回传整行。
- `leave baseline` / `leave hit … reported= transient= pend=` / `leave confirm` / `leave transient cancelled`：重启后同一批人不应再 `leave confirm`。
- `leave tip sys overlay … via=richtext pill=` 和 `leave tip cell styled … overlay=1`；有 `leave tip sys EXC` 就回传；点名字后 `leave profile open via= ok=1`。
- `media corner image extras … pfix=1`。

## 0.1-2c（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2b `01a88ea`）
8 项，每项一个提交；每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。用户要求版本号不动。没有新开关 tag；新键 2 个、新视图 tag 1 个（9487）；新运行时钩子只在开关开着时装。代码里的说明注释带「0.1-2c」。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 退群提示 = 微信原生系统模板消息（tag 59） | 用户想法：照微信自己的「你邀请"xx"加入了群聊」做（名字蓝色、能点）。插 type **10002**，内容 `<sysmsg type="sysmsgtemplate"><sysmsgtemplate><content_template type="tmpl_type_profile"><plain/><template>模板</template><link_list><link name="names" type="link_profile"><memberlist><member><username/><nickname/></member>…</memberlist><separator>、</separator></link></link_list>…`：模板里 `{name}` → `$names$`、`{time}` → 按时间格式的时间，CDATA（`]]>` 拆开），真换行保留；昵称 = 备注 / 昵称（`WCGLeaveDisplayName`）；不加「发送者:\n」前缀；from = to = 群、status 4、`AddLocalMsg:MsgWrap:fixTime:NewMsgArriveNotify:` → `AddLocalMsg:MsgWrap:`（`WCGLeaveAddLocal`）。插不进去（没接口 / 异常）→ 10000 纯文字（`WCGLeaveInsertPlain`，0.1-2b 原样）。**显示检查**：插的内容记在 `leave_tips.plist`（内容 → 群、名字、时间串）；cell（UITableViewCell layoutSubviews + 消息视图类 layoutSubviews 运行时钩子）里 type 10002 且是我们记着的：布局后找看得见的字（类名含 Label/Text/Rich/CoreText、有 contents 或 CATextLayer，≥ 8×8）；两次（隔 0.6 秒）都没有 = 显示成空 → 写 `WCGlowLeave10002Empty`（以后直接插 10000）并给这条补插 10000。0.1-0～0.1-2b 的盖标签 / 上色 / 胶囊排版 / 名字按钮 / 学点头像 / 开资料页**整段删了**（LeaveMonitor.xm 约 −1000 行）；退群监控页颜色 6 行用 `#if WCG_LEAVE_COLOR_ROWS`（= 0）藏起来（暂不支持，键和取色器还在）。**假退群**：0.1-2b 设备上同一个群在两份不同列表之间来回（354↔361、498↔500）→ 假 `leave confirm n=14`；现在只有新列表是基线的真子集（有人少、没有基线以外的人）才算，有新增 = 换了一份列表，静默换基线（`leave replace (not subset)`）。3 秒挂起、已报名单、「重新开始记录」保留（重新开始也清 `WCGlowLeave10002Empty`） | src/LeaveMonitor.xm（`WCGLeaveFill`、`WCGLeaveCData`、`WCGLeaveTemplateXML`、`WCGLeaveAddLocal`、`WCGLeaveInsertPlain`、`WCGLeaveInsertTip`、`WCGLeaveCompare`、`WCGLeaveHasVisibleText`、`WCGLeaveRenderVerdict`、`WCGLeaveTipCellApply`）；src/Settings.xm |
| 2 顶部（tag 62） | **细线**：0.1-2b 的扫描跳过 alpha 0 的视图，可线就在已藏（alpha 0）的 `WCCustomNavigationBar` 里（栏树 `UIView{{0,44},{440,0.33}}`，窗口 y≈98，有时后加）。新 `WCGCGHair2Apply`（在 `WCGCGHairApply` 里调，0.5 秒节流）：只看导航栏（`WCGCGBarsOf`）、聊天页视图里类名含 NavBar / NavigationBar 的（`MMNewMsgContentNavBar`）、聊天页视图直接子视图（只看自己）；不看 alpha；视图和图层递归 ≤ 6 层：高 ≤ 1.5、宽 ≥ 300、底边在栏底（栏的窗口 maxY，没有 = 安全区顶 + 44）±4 → hidden；图层 shadowOpacity > 0 → 0；borderWidth > 0（高 ≤ 120）→ 0；原值记 `sv[@"hair"]`（种类 v / l / so / bw），`WCGCGHairRestore` 换回。**🔍 + …** 合成一个玻璃胶囊（`WCGCGOverlay.rightCap` 容器 + `rightGlass`；两个按钮自己的玻璃藏掉，左 🔍 右 … 各 44pt 点按区，没 🔍 时缩成一个圆）。**标题胶囊**永远屏幕居中：可用宽 = 屏宽 − 2 × max(‹ 右边 + 8, 屏宽 − 右胶囊左边 + 8)；缩字号 + 跑马灯照旧 | src/ChatGlass.xm（`WCGCGHair2Near/Layer/View/Dump/Apply`、`WCGCGOverlayLayout`、`WCGCGOverlayRefreshTitle`、`WCGCGOverlayOf`） |
| 3 底部照 iOS 26「信息」（tag 62） | gate=chatglass、输入框看得见、认到表情按钮时 `WCGInMsgLayout`（MMInputToolView layoutSubviews %orig 后经 `WCGChatInputGlassApplyEx` 每次重排）：语音圆（左 10）\| 输入框胶囊（高 48；多行 = 输入框高 + 8）\| + 圆（右 10），间距 8；**表情按钮（同一个对象）挪进胶囊右端**（中心距胶囊右边 24），没有自己的圆玻璃；输入框 frame 缩短（右边留 46pt），y / 高照微信；按钮只挪 center，**图标原大小**，只有玻璃变大（圆 48pt，胶囊圆角 min(h/2, 24)）；多行时按钮跟最后一行；胶囊玻璃放到表情按钮下面。卡片聊天页（gate host/vc/view/content）不变 | src/SearchChatEmbed.xm（`WCGInSetCenter`、`WCGInMsgLayout`、`WCGChatInputGlassApplyEx`） |
| 4 tab 悬浮玻璃认微信自己的 tab 栏（tag 64） | 0.1-2b 诊断：没有主 UITabBar 布局，tab 项是 `MMMainTabBarItemView<WCTabBarItemView`。容器 = 类名含 `TabBarItemView` 的视图（≥ 2，同父视图）的父视图（`WCGTabCFindIn`）。容器往上到 UITabBar（≤ 3 层）清底色、藏 Background / 整宽无子视图 / 细线（在 UITabBar 里 translucent = YES）；容器最底层胶囊玻璃 9485 + 选中胶囊 9486（几何同 0.1-2b）；tab 项等分挪进胶囊（原 frame 记着），容器高 < 30 不动；选中 = `UITabBarController.selectedIndex`（项数对得上）→ 项的 `isSelected` / `selected`（核对返回 BOOL）；每项加不挡触摸的点按手势，点后 0.05 秒重算（弹簧）。再排：UIKitHooks 的 UITabBar layoutSubviews（栏里有自定义项走这套）+ 运行时钩**容器类** `layoutSubviews`（开关开着才装，UI / _UI 开头不钩）；开关切换 / 装钩子 3 秒后扫窗口。关掉全部换回。0.1-2b 的 UITabBar 按钮那套保留（栏里没有自定义项时） | src/TabGlass.xm（`WCGTabCItems`、`WCGTabCFindIn`、`WCGTabCBarOf`、`WCGTabCController`、`WCGTabCItemSelected`、`WCGTabCSelIndex`、`WCGTabCCapsule`、`WCGTabCPillMove`、`WCGTabCTap`、`WCGTabCTreeDump`、`WCGTabCRestore`、`WCGTabCApply`、`WCGTabCLayout`、`WCGTabCHookLayout`、`WCGTabCHookClass`、`WCGTabCScan`） |
| 5 我的玻璃气泡好认（tag 63） | 新滑杆「我的气泡玻璃浓度」（`WCGlowBubbleGlassAlpha`，0.2–1.0 默认 0.7，气泡液态玻璃下面，玻璃开着才可用）替换写死的 0.35 / 0.42。文字色：只在玻璃模式的我的气泡：浓度 × 染色亮度 + (1 − 浓度) × 底（浅 0.92 / 深 0.15）> 0.55 → 黑，否则白；`getRichTextView`（核对）→ `setTextColor:`（核对）否则实例变量 `_textColor` / `m_textColor`；原色记在文字视图上，别的情况换回 | src/Bubble.xm（`WCGBubbleGlassAlpha`、`WCGBubbleGlassTint`、`WCGBubbleTextSet/Get`、`WCGBubbleTextColor`）；src/Settings.xm |
| 6 玻璃按钮按下动画 | `WCGPressAnimAttach(trigger, targets)`：按下 0.12 秒缩到 0.9 + 玻璃 contentView 里白层（tag **9487** `kWCGTagPressHL`，alpha 0.18）；抬起 / 取消 / 拖出弹簧（阻尼比 0.6）回 1。缩放用 `layer.sublayerTransform`（frame / transform 不动，点按区不变）。UIControl 用 addTarget；别的视图 0 秒长按手势（cancelsTouchesInView NO、同时识别）——都不吞触摸。接上：顶部 ‹ / 标题 / 右胶囊（🔍 和 … 都让整个胶囊动）、底部语音 / +（按钮 + 后面的玻璃）/ 表情、tab 项 | src/Common.xm（`WCGPressAnim`、`WCGPressSet`、`WCGPressAnimAttach`）；ChatGlass.xm / SearchChatEmbed.xm / TabGlass.xm 调用 |
| 7 分段长消息一块玻璃（tag 63） | 截图：长多行消息微信拆成几个 `TextMessageCellView`（`TextMessageSubViewModel`），每段一块玻璃 → 一摞矩形片和接缝。分段（`WCGBubbleSplitPos` 1/2/3 且有 `_parentModel`）：每段只把气泡区 + 父消息指针 + 段号记在 cell 上；**一块**玻璃（tag 9484）放在消息表格里（cell 下面、backgroundView 上面），frame = 可见分段并集，第一 / 最后一段可见才圆上 / 下角；每段布局 + `UITableView layoutSubviews`（`WCGBubbleGroupTick`）重算，没有可见分段拿掉。cell 到 UITableViewCell 有不透明底色 → 退回每段一块（诊断）。单条气泡：同层多余的 9484 拿掉 | src/Bubble.xm（`WCGBubbleTableOf`、`WCGBubbleGrpBlocked`、`WCGBubbleMsgCellIn`、`WCGBubbleGrpUpdate`、`WCGBubbleGroupTick`、`WCGBubbleGrpLeave`）；挂载 src/UIKitHooks.xm |
| 8 文件消息卡片玻璃（tag 63） | 类名含 `AppFile` 的 cell（`AppFileMessageCellView`，设备诊断见过）：`getBgImageView`（有图 ≥ 40×30）→ alpha 0，玻璃 = 去掉尖角侧；否则 cell 里最大的不透明底色视图（≥ 150×50）→ 底色清、borderWidth 0，玻璃垫下面。一块、圆角 = 气泡圆角、不染色；原值记在 cell 上，关掉换回 | src/Bubble.xm（`WCGBubbleFileApply`、`WCGBubbleFileRestore`、`WCGBubbleFileSave`、`WCGBubbleFileDump`） |

### 0.1-2c 文件变动
- 改：`src/LeaveMonitor.xm`、`src/ChatGlass.xm`、`src/SearchChatEmbed.xm`、`src/TabGlass.xm`、`src/Bubble.xm`、`src/Common.xm`、`src/Settings.xm`、`src/UIKitHooks.xm`、`WCG.h`、`WCGKeys.h`、`WCGTags.h`、文档。`Tweak.xm` / `control` 没动（版本号不变）。没有新文件。
- 新键：`WCGlowLeave10002Empty`（`kWCGKeyLeave10002Empty`，学习结果：10002 显示成空）、`WCGlowBubbleGlassAlpha`（`kWCGKeyBubbleGlassAlpha`，滑杆）。`WCGlowLeaveProfileLearn` 不再用（键留着）。
- 新视图 tag：`kWCGTagPressHL` 9487（跳过区间之外）。`kWCGTagLeaveOverlay` 9483 不再创建（enum 留着）。
- %hook 集合没变；已有钩子里新加的调用：UITableView layoutSubviews → `WCGBubbleGroupTick`。新运行时钩子：微信 tab 容器类 `layoutSubviews`（tag 64 开着才装）。退群监控：不再装点头像记录钩子；`SystemMessageCellView`（和 10002 消息视图类）只钩 `layoutSubviews`（去掉 didMoveToWindow）。
- 猜的名字 / 规则（全部运行时核对）：10002 系统模板消息由微信渲染（**没真机验证**，有空白兜底）；tab 项类名规则 `TabBarItemView`、项的 `isSelected` / `selected`；RichTextView `setTextColor:` / `_textColor` / `m_textColor`；文件 cell 类名规则 `AppFile`、卡片按几何 / 底色认。

### 0.1-2c 下次诊断要看
- `leave tip group= n= type=10002 via=`；`leave tip 10002 render ok/EMPTY …`（EMPTY 带树）；`leave tip 10002 empty -> 10000 fallback`；`leave replace (not subset)` 是否取代了以前的假 `leave confirm`。截图：名字是否蓝色、点了能不能开资料。
- `chat glass hairline hid= total= y0= …`（应列出 `UIView{{0,98},{440,0.33}}` 一类）或 `chat glass hairline2 none y0= tree:`——后者回传整段。
- `chat input msg-style on=1 pill= grow= emoji=`；截图看表情在不在输入框里、字会不会跑到表情下面；表情长按搜索、+ 长按 / 滑动、输入框滑动还灵不灵。
- `tab glass custom tree …` / `tab glass custom hook cls=` / `tab glass custom on cont= items= sel= via=`；没有这些行而有 `tab glass: no main UITabBar …` 就回传。
- `bubble glass text cls= via= color=`（via=none = 改不了字色）；`bubble glass group segs= tblGlass= perCellDup=`（perCellDup 应为 0）或 `bubble glass group blocked by opaque cell bg`；`bubble glass file tree` / `bubble glass file cls= via=`。

## 0.1-2d（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2c `5670a72`）
6 项，每项一个提交；每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。用户要求版本号不动。没有新开关 tag、没有新视图 tag；新键 2 个、删掉 1 个滑杆（键宏留着给 %ctor 清值）。代码里的说明注释带「0.1-2d」。

| 项 | 内容 | 位置 |
|---|---|---|
| 共用：单个视图钉住 | `WCGPinFrame(v, mask, rect)` / `WCGPinInvisible(v, on)` / `WCGPinIsInvisible` / `WCGPinOnHidden(v, cb)`：对象 isa 换成动态子类 `WCGPin_<原类>`（KVO 同款；`-class` 仍返回原类；已被 KVO / 别人换过 isa 的对象不钉，返回 NO，调用方退回每次布局设），覆盖 `setFrame:` / `setCenter:` / `setHidden:` / `setAlpha:` / `setBackgroundColor:`。mask（`kWCGPinX/Y/W/H/CX/CY`）里的分量换成我们的值；隐身 = hidden YES、alpha 0、底色透明（微信想要的值记着，解钉换回它最后想要的）；hidden 变了异步回调。策略全空就把 isa 换回原类。策略对象 `WCGPinPolicy`（关联对象） | src/Common.xm 末尾；WCG.h |
| 1 输入框胶囊内边距（tag 62） | 设备截图：键盘弹起时表情 / 输入框被微信在 layoutSubviews 之外 setFrame 回原位（表情中心 362 vs 我们排的 350），光标贴胶囊左边、听写麦克风和表情出了胶囊。`WCGInMsgLayout`：表情右边离胶囊右 10pt（钉中心 CX/CY）；输入框 左 = 胶囊 + 10、右 = 表情左 − 4（钉 X / 宽）；`WCGInTextInset`：文字视图（MMTextView）右边超出输入框就钉宽，`textContainerInset.left` 调到光标离胶囊左约 16pt（= 胶囊左 + 16 − 文字视图 x − lineFragmentPadding，原值记在文字视图上）。不用「信息」排法 / 关掉 → `WCGInMsgUnpin`（解钉、inset 换回、setNeedsLayout） | src/SearchChatEmbed.xm（`WCGInPinNote`、`WCGInMsgUnpin`、`WCGInPinOrSet`、`WCGInTextInset`、`WCGInMsgLayout`） |
| 2 语音模式（按住 说话） | 截图：切语音后按住说话按钮带白圆角底、原 frame 歪在胶囊上。`WCGInTalkFind`：输入栏下 ≤ 3 层、看得见、不是输入框 / 三颗按钮 / 包着它们的容器，宽 ≥ 100、高 28–64、竖直中心和语音按钮差 ≤ 24；类名含 Record/Voice/Talk/Speak/Hold +2，按钮标题 / 子标签含「说话」+3，UIControl +1，得分 ≥ 1 才算，取最高分再最宽。**找到 = 语音模式**（不看输入框 hidden——0.1-2c 截图里语音模式下胶囊玻璃照在，说明输入框没被藏）。`WCGInTalkStyle`：底色 / 边框 / 阴影 / 背景图（普通 / 高亮 / 选中）/ `configuration.background` / 铺满它的图片或底色子视图清掉，按钮 `contentHorizontalAlignment` 居中（非按钮：标签居中），原值和原 frame 记在它身上；输入框 alpha 0（草稿字 / 光标不透出来；只动 alpha 不动 hidden，切回时 becomeFirstResponder 不受影响）。`WCGInMsgLayout(…, talk)`：胶囊高 48、竖直中心按它原 frame；它钉成胶囊去掉表情区（X/Y/宽/高）；胶囊玻璃强制显示并放在它下面。触摸处理不碰。时机：语音按钮 TouchUpInside（`WCGInVoiceTrig`，马上 + 0.3 秒）、输入框 / 它的 hidden 变了（`WCGPinOnHidden`）、MMInputToolView layoutSubviews。键盘模式 / 关掉 → `WCGInTalkRestore` | src/SearchChatEmbed.xm（`WCGInTalkFind`、`WCGInTalkStyle`、`WCGInTalkRestore`、`WCGInVoiceTrig`） |
| 3 细线不再回来（tag 62） | 截图：滚动后 y≈98 的线（`UIView{{0,98},{440,0.33}}`）又出来。两遍扫描找到的线视图都 `WCGCGHairStick` → `WCGPinInvisible`（sv[@"hair"] 记录第 3 项 = 钉住了），全局弱表 `gWCGCGHairViews`；换回时解钉。兜底：`WCGChatGlassTableTick`（聊天表格 layoutSubviews，滚动每帧）→ `WCGCGHairScrollTick`：0.25 秒一次 `WCGCGHairReassert`（记着的线 / 图层 / 阴影 / 边框再藏），1.5 秒一次整个 `WCGCGHairApply`；导航栏类（非 UIKit，如 WCCustomNavigationBar）运行时钩 `layoutSubviews`（`WCGCGHookBarLayout`，%orig 后再藏）；viewWillDisappear 转场 cancelled（右滑返回松手）→ 马上重扫重藏 | src/ChatGlass.xm（`WCGCGHairStick`、`WCGCGHairHookBar`、`WCGCGHookBarLayout`、`WCGCGHairReassert`、`WCGCGHairScrollTick`） |
| 4 气泡文字颜色（tag 63） | 「我的气泡玻璃浓度」滑杆整个删掉（`WCGBubbleGlassAlpha` 删），我的气泡染色回到 0.1-2b 的 0.35 / 深色 0.42；%ctor 清掉存过的 `WCGlowBubbleGlassAlpha`。设置页气泡液态玻璃下两行「气泡文字颜色（浅色模式）」「气泡文字颜色（深色模式）」：弹单 自动 / 黑色 / 白色 / 自定义…（系统取色器，存 #RRGGBB，保存走 `wcgSaveBubbleColorFromPicker:`）。`WCGBubbleTextColor(cell, want, dark, isSelf)`：设了颜色（按 cell 的 userInterfaceStyle 选浅 / 深，和玻璃染色同一个 dark）→ 我的和对方的文字都用它；自动 → 我的照 0.1-2c 按亮度黑 / 白（浓度固定），对方换回原色；关掉 / 只开圆角 / 复用换回 | src/Bubble.xm（`WCGBubbleTextCustomRead/Light/Dark`、`WCGBubbleTextColor`）；src/Settings.xm（`WCGBubbleTextColorPresets`、`WCGBubbleTextColorDetail`、`wcgShowBubbleTextColorDark:`）；Tweak.xm %ctor |
| 5 按下动画整块一致 | 0.1-2c 用 `layer.sublayerTransform`，液态玻璃渲染不跟祖先的 sublayerTransform → 有的按钮只缩图标。`WCGPressSet` 改为缩目标图层自己的 `transform`：按下 `CABasicAnimation`（0.12 秒到 0.9，fillMode forwards、不移除），抬起 `CASpringAnimation`（阻尼比 0.6）从当前显示值回模型值后移除；**模型 transform 不动**（frame / 布局 / 点按区照常）。白层 9487：玻璃 contentView 里；没玻璃的目标（胶囊里的表情、tab 项）在它自己最底下加圆角白层（外扩 4pt）。目标：‹（整个按钮）、标题胶囊、🔍/…（整个右胶囊）、语音 / +（按钮 + 后面玻璃）、表情、tab 项。触发方式不变 | src/Common.xm（`WCGPressSet`） |
| 6 tab 悬浮玻璃看得见（tag 64） | 诊断树：`WCTabBarView{0,866,440,90}` > `UIView(440x90) > UIVisualEffectView`（底）、4 × `MMMainTabBarItemView 110x90`、顶上 `UIView 0.33`（细线）；0.1-2c 没认出有子视图的底，胶囊插在 index 0 被压住；cap 高 59 / 66 交替。现在：容器里整宽且高 ≥ 60% 的视图和 UIVisualEffectView 也算底，底和细线 hidden + `WCGPinInvisible`（sv[@"pinBg"]）；顺序 = …底（藏）, 玻璃 9485, 选中胶囊 9486, tab 项…；玻璃 hidden NO / alpha 1；容器 clipsToBounds NO（原值 sv[@"clip"]）；`WCGTabCCapsule` 固定高（有 home 条 62 / 没有 56，只看窗口安全区，贴容器底）；tab 项高 = 胶囊高，`WCGPinFrame` 钉 X/Y/宽/高（sv[@"pinItems"]；等同 tag 64 下守 `MMMainTabBarItemView setFrame:`，只钉这几个对象）。仍在容器 layoutSubviews %orig 之后排。关掉全部换回 | src/TabGlass.xm（`WCGTabCCapsule`、`WCGTabCApply`、`WCGTabCRestore`、`WCGTabCPostDump`） |

### 0.1-2d 文件变动
- 改：`src/Common.xm`、`src/SearchChatEmbed.xm`、`src/ChatGlass.xm`、`src/Bubble.xm`、`src/Settings.xm`、`src/TabGlass.xm`、`WCG.h`、`WCGKeys.h`、`Tweak.xm`（只 %ctor 加一行清值，版本号不动）、文档。`control` 没动。没有新文件。
- 新键：`WCGlowBubbleTextColorLight`（`kWCGKeyBubbleTextColorLight`）、`WCGlowBubbleTextColorDark`（`kWCGKeyBubbleTextColorDark`）：空 = 自动，否则 #RRGGBB。删：`WCGlowBubbleGlassAlpha` 滑杆（键宏留着，%ctor 删存值）。
- %hook 集合没变。新运行时改动：`WCGPin_<类>` 动态子类（只在被钉的对象上：表情按钮、MMGrowTextView、MMTextView、按住说话按钮、聊天页细线 UIView、tab 底 / 细线、MMMainTabBarItemView；开关开着时才钉，关掉解钉换回 isa）；导航栏类 `layoutSubviews` 运行时钩（tag 62 开着、第一次扫细线时装）。
- 猜的名字 / 规则（运行时核对）：按住说话按钮靠几何 + 类名关键词 + 「说话」标题认（**没真机验证**）；它的白底是 背景图 / configuration / 底色 / 铺满子视图 之一；微信在布局之外 setFrame 表情 / 输入框（从截图推断）；`WCTabBarView` 容器高在 90 / 83 间来回（从 cap 交替推断）。

### 0.1-2d 下次诊断要看
- `chat input msg-style on=1 pill= grow= emoji= tv= inset= pinned=`：emoji 应 ≈ `{{x,…},{32,32}}` 且右边 = 胶囊右 − 10；grow x = 胶囊左 + 10；pinned ≥ 2（0 = 钉不了，KVO）。截图（键盘弹起）：光标离胶囊左边约 16pt，麦克风 / 表情都在胶囊里。
- `chat input voice on talk=<类> frame= pill= pinned= growHid= growA=`——没有这行而截图里按住说话还是白的 = 没认出按钮，回传 `search chat input glass` 附近的输入栏树；`chat input voice restore talk=`（切回键盘时）。截图：按住说话无白底、铺满胶囊、字居中，按住说话 / 上滑取消照常。
- `chat glass hairline sticky via=isa`（plain = KVO 钉不了）；`chat glass hairline bar hook cls=WCCustomNavigationBar ok=1`；右滑返回松手后 `chat glass hairline re-hide after cancelled pop n=`。截图：滚动后 y≈98 没线。
- `bubble glass text … src=custom self=0/1 dark= color=#…`（选了颜色后）；设置页没有「我的气泡玻璃浓度」。
- `press anim down trigger= targets=`：‹ / 标题 / 🔍 / … / 语音 / 表情 / + / tab 项各按一下应都有，录屏看是不是整块缩。
- `tab glass custom post tree`：底 `UIView{{0,0},{440,90}}` 和 0.33 线带 ` H a=0.00 pin`，9485 玻璃在 tab 项前面、不带 H、a=1；`tab glass custom on … cap=` 每次同一个高度（62）。截图：底栏是浮起的玻璃胶囊。

## 0.1-2e（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2d `2c08db1`）
7 项，每项一个提交（第 7 项是用户中途加的）；每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。新开关 1 个（tag 65）、新键 4 个、新视图 tag 2 个（9488、9489）；新功能默认关（tag 65）或挂在原开关下。代码里的说明注释带「0.1-2e」。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 底栏稳定（tag 62） | 录屏：点语音 / 表情 / + 图标跳、错位，「按住说话」先闪白底，面板弹出胶囊 / 图标歪。`WCGInMsgLayout` 只按**行容器**（`WCGInRowOf` = 表情按钮父视图，宽 ≥ 300，通常 InputToolContainerView）的 bounds 算，不经窗口坐标；行中心在键盘单行时记 `kWCGInRowCYKey`（行容器坐标），语音 / 面板模式沿用（不跟按住说话的 frame 漂）；**语音 / + 也钉中心**（`WCGInPinOrSet` CX/CY，以前只 layoutSubviews 里 center，`WCGInSetCenter` 删）——微信换图标只换图，frame 被钉住；返回值仍是输入栏坐标。仍在 MMInputToolView layoutSubviews %orig 之后同一轮（微信在动画块里布局时我们也在同一块里）。语音 / 表情 / + `TouchUpInside`（`WCGInVoiceTrig tap:`）：同步排一次 + `dispatch_async` 本轮末一次，**删掉 0.3 秒再排**。`WCGPinOnHidden` 回调改**同步**（Common.xm `WCGPinSetHidden`），`WCGChatInputGlassApplyEx` 加防重入（`gWCGInApplyDepth`，实体改名 `WCGChatInputGlassApplyEx0`）。按下动画看门狗 `WCGPressWatch`：按下后每 0.3 秒看控件 isTracking/isHighlighted 或我们 0 秒长按手势状态、是否还在窗口，不在按就弹回（≤ 10 秒）；不在窗口时抬起直接移除动画 | src/SearchChatEmbed.xm（`WCGInRowOf`、`WCGInMsgLayout`、`WCGInVoiceTrig`、`WCGChatInputGlassApplyEx`）；src/Common.xm（`WCGPinSetHidden`、`WCGPressWatch`、`WCGPressSet`、`WCGPressAnimAttach`） |
| 2 气泡文字颜色真的变（tag 63） | 0.1-2d 诊断 `via=setTextColor color=#FFFFFF` 但画面不变：RichTextView 按自己存的富文本画。`WCGRichColorize(rich, want)`：`WCGRichAttrGet` 先找属性（attributedText / attributedString / attrString / contentAttributedString / attributeString，getter 返回 @ 且有 setter），再找类链（到 UIView）里当前值是 NSAttributedString 的 @ 实例变量；`WCGAttrMainHex` 正文色 = 覆盖字数最多的颜色（NSColor 或 `CTForegroundColor`，无色段算 "nil"）；`WCGAttrRecolor` 只改正文色段（有 NSLink 的、别的颜色的不动），NSColor + `CTForegroundColor`（CGColor，字符串键，不链 CoreText）都写；`WCGRichAttrSet` 走 setter 或写 ivar（原来可变就给可变），再 setNeedsLayout / setNeedsDisplay / layer setNeedsDisplay。原正文色记 `kWCGBubbleAttrOrigKey`，want = nil 换回。`WCGRichHookSetters`：第一次给 rich 类运行时钩 setText: / setRichText: / 上面属性的 set*（签名 `v24@0:8@16`，钩方法真正定义的类，UI/_UI/NS 开头不钩），%orig 后视图上记着要的颜色（`kWCGBubbleAttrWantKey`）就重改。设置改了照旧 `WCGBubbleRefreshVisible`。setTextColor 路照旧也走 | src/Bubble.xm（`WCGAttrColorAt`、`WCGColorHex`、`WCGAttrMainHex`、`WCGAttrRecolor`、`WCGRichAttrProps/Get/Set`、`WCGRichDumpOnce`、`WCGRichAttrApply`、`WCGRichSetHook`、`WCGRichHookSetters`、`WCGRichColorize`、`WCGBubbleTextColor`） |
| 3 tab iOS 26 式选中（tag 64） | 选中变了（布局里比 `sv[@"si"]`）→ 选中胶囊弹簧滑过去（0.45 秒、阻尼 0.72）。`WCGTabCDrag`：容器上长按（0.25 秒，allowableMovement 大）+ 横向拖（`velocity` 横 > 竖 × 1.2）两个手势，开始点要在胶囊里；拖动中 `kWCGTabCDragKey` = YES（`WCGTabCPillMove` 不动胶囊）；胶囊 transform 1.15 跟手（中心夹在第一 / 最后一格之间），`WCGTabCLens` 手指下的 tab 项按距离放大 ≤ 1.12（**图层 sublayerTransform**，frame / transform / 钉都不动），松手 lens 动画回 1、算最近一格 → `WCGTabCSelect`：项是 UIControl → sendActions(TouchUpInside)；项上非我们的 UITapGestureRecognizer → 读 `_targets` 里的 `_target` / `_action` 直接调（0 或 1 个 @ 参数）；容器 `selectItemAtIndex:` / `setSelectedIndex:` / `selectIndex:`（整数参数，核对）；tab 控制器 shouldSelect → setSelectedIndex → didSelect。然后胶囊弹簧回 1 并吸到真正选中的那格（没选上 = 回原来那格）。单击照旧（我们的手势和别的同时识别）。**尺寸滑杆**：`WCGTabCCapsule` 宽 = 屏宽 × `WCGlowTabWidthPct`%（60–100，没存 = 屏宽 − 32）水平居中；高 `WCGlowTabHeight`（44–80，没存 62 / 56）；离底 `WCGlowTabBottom`（0–40，没存 max(8, 安全区 − 13)）；高 + 离底超过容器高时顶贴容器顶。设置页三行 `vis` = tag 64 开着才显示（新 `WCGSettingsVisible`，所有设置页 / 搜索 / 子页都过滤；切 tag 64 reloadData），改了 `WCGTabGlassRefresh` | src/TabGlass.xm（`WCGTabSafeBottom`、`WCGTabPrefOr`、`WCGTabWidthPctFor/HeightFor/BottomFor`、`WCGTab*Get`、`WCGTabCCapsule`、`WCGTabCPillMove`、`WCGTabCSelect`、`WCGTabCLens`、`WCGTabCDrag`、`WCGTabCDragInstall`、`WCGTabCRestore`）；src/Settings.xm；WCG.h；WCGKeys.h |
| 4 置顶消息横幅（tag 62） | 截图：横幅白底、顶部整块不透明。树：`MMNewMsgContentNavBar{0,0,440,165}` > `UIView>UIVisualEffectView`（高 165，超过 band 160 上限没藏）+ 0.33 线；`MMMsgCommonTipsView > UIView{424x45}`（横幅）。`WCGCGPinBarApply`（`WCGCGLayout` + 滚动 1.5 秒一次）：栏（类名含 NewMsgContentNavBar，聊天页视图 3 层内）里整宽、高 ≥ max(30, 60%)、是 / 含模糊或有底色、不包横幅的直接子视图 → `WCGPinInvisible`（不行就 hidden）；栏和横幅祖先底色清；横幅 = 类名含 TipsView / TopMsg / PinMsg / Notice / Pinned / TopBar 的视图里看得见、高 30–70、宽 ≥ 200 的最大子视图（或它自己）：`WCGPinFrame` X/宽 = 窗口 16 … 屏宽 − 16；自己 / 铺满子视图底色和背景图清（铺满的图片钉隐身）、阴影边框 0；最底下玻璃胶囊 **9488**（圆角 min(高/2, 24)，autoresizing）；盖满的控件（UIButton）挂按下动画缩整个横幅。原值 `sv[@"pin"]`，`WCGCGVCRestore` → `WCGCGPinBarRestore` | src/ChatGlass.xm（`WCGCGPinBarFind`、`WCGCGPinIsTipsCls`、`WCGCGPinBannerIn`、`WCGCGPinSaved`、`WCGCGPinClearBg`、`WCGCGPinBarApply`、`WCGCGPinBarRestore`）；WCGTags.h |
| 5 长消息玻璃不闪（tag 63） | 0.1-2c 没可见分段就拿掉玻璃、下次新建（液态玻璃淡入）→ 闪 / 没了。表格上的表：键（`WCGBubbleGrpKeyFor`：分段 cell viewModel / 父消息的 `messageWrap.m_uiMesLocalID` → "L<id>"，拿不到 "P<父消息指针>"）→ `{g, segs: 段号 → 区域(表格坐标), seen, n, rad}`；每段看到就更新自己的区（同一段 y 变了 = 整条挪了 → 没看见的段一起平移）；frame = segs 并集，记过第 0 段才圆上角、记过最后一段才圆下角；没可见分段时不动它，1 秒以上没见且完全在 `tv.bounds` 外才回收；签名（深浅色 / 偏好代）变了只换 `effect`。从不 hidden / 重插 | src/Bubble.xm（`WCGBubbleGrpKeyFor`、`WCGBubbleGrpLog`、`WCGBubbleGrpUpdate`、`WCGBubbleGroupTick`） |
| 6 顶部 / 底部渐变模糊（新开关 tag **65**「顶部/底部渐变模糊」，键 `WCGlowEdgeBlur`，默认关，dep tag 62） | 两块 `WCGEdgeBlurMake`（容器 tag **9489**，不接触摸，里面 UIVisualEffectView Regular）。顶部：聊天页视图里，消息表格那层正上方（置顶横幅栏 / 浮层 / 输入栏都在它上面），y 0 … 浮层底（`sv[@"ovB"]`）+ 20。底部：输入框胶囊玻璃 9474 的父视图（裁剪就再上一层）index 0，胶囊顶 − 28 … 屏幕底 + 400（跟着输入栏动；遮罩渐变只铺看得见那截，其余全模糊）。`WCGEdgeBlurShape`：私有 `CAFilter filterWithType:@"variableBlur"`（核对），inputRadius 20、inputMaskImage（`WCGEdgeMask` 竖向渐变 CGImage，边缘 alpha 1）、inputNormalizeEdges YES，KVC 设到 backdrop 子视图（类名含 Backdrop，否则第一个）图层的 `filters`，其余子视图 alpha 0；不行 → 普通模糊 + 渐变 `maskView`。尺寸 / 渐变长度变了重做。更新：`WCGCGLayout`（底部玻璃之后）、`WCGChatGlassBarHook`（输入栏布局）、开关 62 / 65 切了 `WCGEdgeBlurRefresh`；关掉 / 换回 `WCGCGEdgeBlurRemove`。band 藏法、输入栏清底跳过 9489 | src/ChatGlass.xm（`WCGEdgeBlurEnabled`、`WCGEdgeMask`、`WCGEdgeVariableFilter`、`WCGEdgeBackdropOf`、`WCGEdgeBlurShape`、`WCGEdgeBlurMake`、`WCGCGEdgeBlurRemove`、`WCGCGEdgeLog`、`WCGCGEdgeBlurUpdate`、`WCGEdgeBlurRefresh`）；src/Settings.xm；WCG.h；WCGKeys.h；WCGTags.h |
| 7 我的玻璃气泡和对方一样（tag 63，用户中途决定） | `WCGBubbleGlassTint` 永远 nil：玻璃模式两边同一套玻璃配置 / 边框 / alpha（诊断 `via=glass`）；「我的气泡」颜色只在圆角色块模式用。`WCGBubbleTextColor`：设了颜色 → 两边都用（第 2 项富文本路径）；自动 → 两边都是微信原色（0.1-2c/d 的「我的按染色亮度选黑 / 白」删掉） | src/Bubble.xm（`WCGBubbleGlassTint`、`WCGBubbleTextColor`） |

### 0.1-2e 文件变动
- 改：`src/SearchChatEmbed.xm`、`src/Common.xm`、`src/Bubble.xm`、`src/TabGlass.xm`、`src/Settings.xm`、`src/ChatGlass.xm`、`WCG.h`、`WCGKeys.h`、`WCGTags.h`、文档。`Tweak.xm` / `control` 没动（版本号不变）。没有新文件。
- 新开关：tag **65**「顶部/底部渐变模糊」（`kWCGKeyEdgeBlur` = `WCGlowEdgeBlur`，默认关）。新键：`WCGlowTabWidthPct`、`WCGlowTabHeight`、`WCGlowTabBottom`（没存 = 自动）。新视图 tag：`kWCGTagPinGlass` 9488、`kWCGTagEdgeBlur` 9489（跳过区间之外）。设置行新字段 `vis`（BOOL 块，NO = 不显示）。
- %hook 集合没变。新运行时钩子：RichTextView（第一次改色时的类）的 setText: / setRichText: / set*AttributedString 类 setter（只在气泡玻璃 + 设了文字颜色时第一次装）。新手势：tab 容器上的长按 + 横拖（`WCGTabCDrag`，tag 64 关掉时拿掉）。`WCGPinOnHidden` 回调从异步改为同步（只有输入栏用）。
- 猜的名字 / 规则（运行时核对）：RichTextView 富文本属性名 / 实例变量（按值类型找）、setter 名单；tab 选中路径（微信点 tab 走哪条未知，按顺序试，诊断记 via）；置顶横幅类名关键词（TipsView 见过，其余猜）；私有 `CAFilter variableBlur` 键名（inputRadius / inputMaskImage / inputNormalizeEdges，社区公开用法，iOS 27 上没验证）；`messageWrap.m_uiMesLocalID` 在分段 viewModel 上可用（父消息兜底）。

### 0.1-2e 下次诊断要看
- 底栏：`chat input msg-style on=1 pill= … pinned=`（pinned 应 ≥ 5：语音、+、表情、输入框、文字视图）；`chat input voice on talk=`。录屏：点语音 / 表情 / + 图标不跳、按住说话没白闪、面板弹出时胶囊和按钮一起上去；`press anim down` 后按钮都回到原大小。
- 文字颜色：`bubble text rich dump cls=RichTextView methods=… ivars=…`（一次，回传整行）、`bubble text rich setter hooks …`、`bubble text attr path=p:…|i:… want=#…`、`bubble text attr stuck=1 main=#…`（stuck=0 或 path=none → 回传 dump 行）。
- tab：`tab drag paths item= control= grs= cont sel=`、`tab drag select idx= via= sel=`（via=none / sel≠idx = 选不上，回传）；滑杆改了 `tab glass custom post tree` 里 9485 的 frame 跟着变。
- 置顶横幅：`chat glass pinbar bar=MMNewMsgContentNavBar banner=UIView{…} bgInv=1 cleared= pinned=1 cover=UIButton`（第一次带树）；没有这行而截图还白 → 回传 `chat glass hairline2 none … tree`。
- 长消息：`bubble glass group create/recycle creates= removes= live=`（滚动时 creates 不应一直涨）、`bubble glass group key=L… segs= known=`（key 是 P… = 没拿到本地 ID）。
- 渐变模糊：`edge blur via=variableBlur top=… host=UIView`、`edge blur via=… bot=… host=InputToolContainerView clip=0`（via=mask = 私有滤镜不可用，退回普通模糊遮罩）。

## 0.1-2f（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2e `5f63757`）
6 项，每项一个提交；每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。没有新开关、没有新键；新视图 tag 1 个（9490）。代码里的说明注释带「0.1-2f」。
**诊断环注意**：诊断是 40000 字的环（`kWCGDiagCap`），这次设备诊断从中间开始，所有「启动后前 N 次」的行（`edge blur`、`bubble glass cell=`、`bubble text …`）都被挤掉了——不是没跑。本版新加 / 改的诊断行都改成「变了就记 + 几秒最多一行」。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 渐变模糊只铺屏幕边缘（tag 65） | 截图 IMG_2849：顶部模糊铺到浮层底 + 20、底部从胶囊顶 − 28 开始，均匀模糊 + 硬边。推断：UIKit 在视图进窗口 / 特征变了时把 backdrop 的 filters 换回普通高斯（0.1-2e 只设一次）。范围：顶部 y 0 … 窗口 `safeAreaInsets.top`（≈ 61pt，0 时 20）；底部 = 胶囊玻璃（9474）底边 + 2 … 屏幕底（≈ 912 … 956；不到 6pt 就拿掉）。遮罩 `WCGEdgeRamp`：4×256 竖向渐变（拉伸到层大小），里边 0 → 屏幕边 1，ease-in（t²）。新 `WCGEdgeBlurEV`（UIVisualEffectView 子类）：`didMoveToWindow` / `layoutSubviews` / `traitCollectionDidChange:` 里 `wcgReapply`：backdrop 图层 `filters`（KVC）不是我们的 / type 不是 variableBlur 就重设（计数 `gWCGEdgeReapplyN`），非 backdrop 子视图 alpha 0。没有 variableBlur → `stack4`：4 层普通模糊（Regular），maskView 渐变起点 0 / ¼ / ½ / ¾，叠起来越靠边越模糊。`WCGEdgeBlurShape` 只在第一次 / 换路径时建子视图（返回 YES 时记日志） | src/ChatGlass.xm（`WCGEdgeRamp`、`WCGEdgeIsVariable`、`WCGEdgeBlurEV`、`WCGEdgeEV`、`WCGEdgeBlurShape`、`WCGCGEdgeLog`、`WCGCGEdgeBlurUpdate`；删 `WCGEdgeMask`） |
| 2 语音 / 文字切换不闪（tag 62） | 诊断 `chat input voice restore talk=MMRecordButton` ×4；录屏：切回文字时按住说话带白底、原 frame 闪一下，有时留着。原因：一认不到按住说话（或输入框被我们 alpha 0 → 排不出胶囊 → `!msgStyle`）就 `WCGInTalkRestore` 全部换回。现在状态驱动：输入栏上 `kWCGInModeKey`（1 文字 / 2 语音；认到看得见的按住说话 = 语音，`kWCGInTalkRefKey` 里锁着的那个还看得见也算），只在变了那一下做事：进语音 → `WCGInTalkStyle`（锁 + 钉）+ 输入框 alpha 0；回文字 → 只换回输入框 alpha，按住说话保持锁着 / 钉着（藏着也不会白）；重复回调不换。排不出胶囊沿用 `kWCGInLastPillKey`。只有 `!msgStyle`（不再是 chatglass 排法）/ `WCGChatInputGlassOff` / 换了按钮对象才全部换回（同时清模式 / 上次胶囊）。**锁**：新 `WCGPinClearBg(v, on)` / `WCGPinIsClearBg`（Common.xm）：策略 `clearBg`，`setBackgroundColor:` 记微信想要的、实际透明；UIButton 子类的钉子类另外覆盖 `setBackgroundImage:forState:`（记下、实际 nil；开锁时把当前普通 / 高亮 / 选中 / 禁用底图收进记录）；解锁换回微信最后想要的。用在：按住说话本身（`d[@"lock"]`）、`WCGInGlassClearBg`（输入框 / 按钮 / 文字视图的底色）；铺满按住说话的底图和 `WCGInGlassFadeSafe` 的装饰视图（输入框白底 / 边框图 / 内阴影 / fakeTextBackgroundView）改 `WCGPinInvisible`（钉不了才 alpha 0）。Off 先解锁 / 解钉再换回原值 | src/SearchChatEmbed.xm（`kWCGInModeKey`、`kWCGInLastPillKey`、`WCGInGlassClearBg`、`WCGInGlassFadeSafe`、`WCGChatInputGlassOff`、`WCGInTalkStyle`、`WCGInTalkRestore`、`WCGChatInputGlassApplyEx0`）；src/Common.xm（`WCGPinPolicy.clearBg/wBgImgs`、`WCGPinSetBgImg`、`WCGPinSubclassFor`、`WCGPinClearBg`、`WCGPinIsClearBg`）；WCG.h |
| 3 长消息玻璃在字下面（tag 63） | 截图 IMG_2851：整块玻璃盖住字。0.1-2e 玻璃直接插在表格 backgroundView 上面，之后加 / 复用的 cell 排到它下面（推断）。现在表格里一个容器 **9490**（`kWCGTagBubbleGrpHost`，0×0、不裁剪、不接触摸），长消息玻璃都是它的子视图（坐标仍是表格坐标）。`WCGBubbleGrpSink`：紧贴 backgroundView 上面（没有就最底下），没有看得见的 backgroundView → 容器图层 zPosition −1；核对后还有 UITableViewCell 在它下面 → 返回 NO → 表格记 `kWCGBubbleGrpZFailKey`，之后分段消息走每段一块（接缝直角，0.1-2b 的 joinUp/joinDown）。每次更新 + 每次表格布局（`WCGBubbleGroupTick`）都核对。回收进表格复用池（`kWCGBubbleGrpPoolKey`，≤ 4，藏着），新的一条先从池里拿（`reuses` 计数）；回收条件：1 秒没见且离可见区超过一屏高，或这张表记着 > 12 条 | src/Bubble.xm（`WCGBubbleGrpSink`、`WCGBubbleGrpHost`、`WCGBubbleGrpZFailed`、`WCGBubbleGrpRecycle`、`WCGBubbleGrpUpdate`、`WCGBubbleGroupTick`、`WCGBubbleApplyEx`）；WCGTags.h |
| 4 气泡文字颜色不挂在玻璃下面 | 0.1-2e 改色只在 `WCGBubbleApplyEx` 玻璃分支末尾（玻璃关着 / 只开圆角 / 提前 return 都到不了），日志又全是前 4 次（被诊断环挤掉）。现在文字 cell 进 `WCGBubbleApplyEx` 先 `WCGBubbleTextSync`（任何 return 之前）：设了 `WCGlowBubbleTextColorLight/Dark`（按 cell userInterfaceStyle）→ 我的和对方的都改（0.1-2e 富文本正文色 + setTextColor），没设 → 换回；玻璃 / 圆角分支、`WCGBubbleRestore` 不再碰文字色。文字视图 `WCGBubbleRichOf`：getRichTextView → `m_richTextView`（KVC）→ 4 层内 RichTextView 类。设置页两行去掉 dep（不用先开气泡玻璃），说明改了 | src/Bubble.xm（`WCGBubbleRichOf`、`WCGBubbleTextCfgLog`、`WCGBubbleTextLogOK`、`WCGBubbleTextColor`、`WCGBubbleTextSync`）；src/Settings.xm |
| 5 文件消息卡片玻璃（tag 63） | 诊断 `bubble glass file no card cls=AppFileMessageCellView`，树 `UIView{65,18,275,81.7} > [YYAsyncImageView{60,18,280,81.7}, AppFileMessageCellContentView{65,18,275,81.7}, YYAsyncImageView H]`：YYAsyncImageView 不是 UIImageView、没底色。现在：内容视图 = 4 层内类名含 ContentView、≥ 150×50 的最大视图；底图 = 它的兄弟里类名含 ImageView、看得见（或我们钉过）、和它重合 ≥ 80% 的 → `WCGPinInvisible`（`WCGBubbleFileRestore` 解钉换回）；玻璃 = 内容视图区（不带尖角），圆角 = 气泡圆角，插在最底下那块底图下面。没有内容视图再走 getBgImageView（任何 UIView ≥ 40×30，钉隐身）→ 不透明底色卡片 | src/Bubble.xm（`WCGBubbleFileApply`、`WCGBubbleFileRestore`） |
| 6 tab 选中胶囊 = 液态玻璃（tag 64） | 截图 IMG_2853：选中胶囊平灰。`WCGTabPillMake`：9486 = 透明容器（0.5pt 边框 白 0.6 / 深色 0.28，阴影 0.12 / 6pt，shadowPath），里面一块玻璃（UIGlassEffect，`setInteractive:` 有就开；没有 → systemUltraThinMaterial + 白 0.25 / 深色 0.12 染色）；`WCGTabPillStyle(pill, lit)` 圆角 = 高 / 2、玻璃 frame、阴影路径，lit 1 = 拖动中（边框白 0.9、1pt，阴影 0.2 / 10pt）/ 0 平常 / −1 只同步形状。`WCGTabCPillMove` 每次排完调；拖动开始 lit 1，松手 lit 0（弹簧回去后再同步）。旧的平灰胶囊（没有玻璃关联）自动换掉 | src/TabGlass.xm（`WCGTabPillBorder`、`WCGTabPillMake`、`WCGTabPillStyle`、`WCGTabCPillMove`、`WCGTabCDrag`） |

### 0.1-2f 文件变动
- 改：`src/ChatGlass.xm`、`src/SearchChatEmbed.xm`、`src/Common.xm`、`src/Bubble.xm`、`src/Settings.xm`、`src/TabGlass.xm`、`WCG.h`、`WCGTags.h`、`README.md`、本文件。`Tweak.xm` / `control` / `WCGKeys.h` 没动（版本号不变，没有新键）。没有新文件。
- 新视图 tag：`kWCGTagBubbleGrpHost` 9490（跳过区间之外）。新类：`WCGEdgeBlurEV`（UIVisualEffectView 子类，只在 tag 65 用）。
- %hook 集合没变。运行时：`WCGPin_<类>` 动态子类在 UIButton 子类上多覆盖 `setBackgroundImage:forState:`（只在底色锁开着时起作用）；被钉 / 锁的对象多了：按住说话（底色锁）、它的铺满底图、输入框装饰视图（隐身钉）、输入框 / 按钮 / 文字视图（底色锁）、文件消息底图（隐身钉）。
- 猜的（运行时核对 / 没真机验证）：UIKit 换回 backdrop filters 是硬边的原因（从截图推断）；`CAFilter` 的 `type` 键；variableBlur 遮罩图是拉伸到层大小（社区用法是固定 100×100 图）；UITableView 把新 cell 排到我们的玻璃下面（推断）；文件消息底图类名含 ImageView、内容视图类名含 ContentView（只见过 AppFileMessageCellView 一种）；`m_richTextView` 键名（KVC 兜底）；`UIGlassEffect setInteractive:`。

### 0.1-2f 下次诊断要看
- 渐变模糊：`edge blur via=variableBlur top={{0, 0}, {440, 61…}} host=UIView … reapply=n`、`edge blur via=… bot={{0, 91x}, {440, 4x}} host=…`（via=stack4 = 没有 variableBlur）。reapply 一直涨 = UIKit 一直在换回（截图看边缘还硬不硬）。截图：顶部只有状态栏那截模糊、底部只在胶囊下面，都看不出起点那条线。
- 语音 / 文字：`chat input mode 1->2 talk=MMRecordButton lock=1 growA=0.00`、`chat input mode 2->1 … growA=1.00` 交替；**不应再有** `chat input voice restore`（只有关掉才有 `(feature off)`）。lock=0 = 钉不了（KVO），退回直接清。录屏：来回切换没有白框闪 / 留下。
- 长消息：`bubble glass group key=L… … hostIdx=k firstCellIdx=m z=…`（hostIdx < firstCellIdx，或 z=-1）；`bubble glass group z fail -> per-segment` 出现 = 压不下去，改每段一块了（回传）；`group create/reuse creates= reuses=` 来回滚动 creates 不该涨。截图：字看得见。
- 文字颜色：`bubble text cfg light=#… dark=#… dark-mode= parsedL= parsedD= glass=`、`bubble text apply cls=RichTextView self= dark= want=#… path=p:…|i:… main=#前->#后 tc=setTextColor`（main 后 = want 才算改到）；`bubble text no rich cell=` = 找不到文字视图（回传）。没有 cfg 行 = 两个键都没存。
- 文件消息：`bubble glass file cls=AppFileMessageCellView via=content:AppFileMessageCellContentView bg=1 cardCls=YYAsyncImageView frame={{65, 18}, {275, 81.…}}`；截图：文件卡片是玻璃、字看得清。
- tab：`tab pill glass via=glass`（一次，可能被挤掉）；`tab drag select idx= via=control`。截图 / 录屏：选中胶囊是玻璃、拖动时变亮放大。

## 0.1-2g（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于用户上传源码 `5fa5d9b`）
先导入用户上传的源码（`WCGlow-source-89e70e91d44c.zip`，0.1-2f 之上用户自己的改动）作为基线提交 `5fa5d9b`「0.1-2g base: import user source」，以用户代码为准；仓库独有的 PUSH_GUIDE.md / README.md / build-dylib.sh / probe.js / push-to-github.sh 保留。导入后原样编译链接通过，**没有改任何代码**。之后 3 项，每项一个提交，每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。没有新开关、没有新键、没有新视图 tag。代码里的说明注释带「0.1-2g」。

**用户源码里的改动（导入时看到的，非本次所写）**：tab 悬浮玻璃（tag 64）整套拿掉——`WCGKeys.h` 删 `WCGlowTabGlass/TabWidthPct/TabHeight/TabBottom`、`WCGTags.h` 删 9485/9486、`WCG.h` 删 `WCGTabGlass*` 声明（`WCGTab*Get` 三个留着）、`TabGlass.xm` 只剩少量、设置页四行、`UIKitHooks.xm` / `Prefs.xm` 调用删；`LeaveMonitor.xm` 加 `WCGLeaveHexColor` / `WCGLeavePartColor` / `WCGLeaveRecolor`（布局后上色）并在 `WCGLeaveTipCellApply` 调；`Settings.xm` `WCG_LEAVE_COLOR_ROWS 1`（退群颜色行回来）+ 说明改；`ChatGlass.xm` 渐变模糊：`WCGEdgeRamp` N=512 + 15% 死区 + smootherstep、variableBlur 半径 15，新 `WCGEdgeSystemOK` / `WCGEdgeSystemApply`（iOS 26 `UIScrollEdgeEffect softStyle` + `UIScrollEdgeElementContainerInteraction`；顶部挂 9489 容器、底部挂输入栏本身；注释里标 0.1-2h～2l 是用户那边的编号）；`MsgActions.xm` 一处 `(void)keep`；`UIKitHooks.xm` 一行注释；`.github/workflows/build.yml` 取 dylib 时排除 dSYM、按大小取。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 气泡文字颜色在排版时改 | 0.1-2f 布局后改 RichTextView 富文本 / textColor，微信重画（异步绘制按 content + styles 重新排版）就盖回。现在 **RichTextView 排版入口挂上色上下文**：`setContent:`、`setAttributedText:`、`setArrStyles:withContent:`、`setContent:TargetParserString:`（B/c）、`layoutSubviews`、`forceDisplayInSync`、`newAsyncDisplayTask`（返回的任务 `display` 块按 Block ABI 签名核对含 CGContext 才包一层，后台画时同样挂着）、`drawRect:`、`displayLayer:`——签名去掉数字后比对，方法真正定义的类是 UI/_UI/NS/CA 开头不钩（`WCGRCHookOne`）。上下文是本线程 `__thread` 指针（`gWCGRCCtx` / 入口名 `gWCGRCVia`），挂着时 **CoreText** `CTFramesetterCreateWithAttributedString` / `CTTypesetterCreateWithAttributedString` / `CTLineCreateWithAttributedString`（`dlsym` + `MSHookFunction`，不链 CoreText）拿到的富文本先改色再交原函数（`WCGRCCTCall`，改色期间清掉上下文防重入）。上下文（`WCGRCCtxFor`，主线程）：祖先 8 层内是 TextMessageCellView 且设了 `WCGlowBubbleTextColorLight/Dark`（按 cell 深浅）→ `{k:b, c, self, dark}`：正文色（字数最多的颜色，无色段算 "nil"）段换掉，NSLink 段 / 别的颜色（@、网址）不动（`WCGAttrRecolor`）；否则退群颜色设了 → `WCGLeaveRichCtx`（第 2 项）。我的 / 对方同一颜色（只有这两个键）。0.1-2f 布局后路径（`WCGBubbleTextSync`）留作后备。设置改了 → `WCGRichColorChanged()`：没装且有颜色就装，否则发 `kWCGRichColorChangedNote` → `WCGRCReloadVisible`：聊天页可见 RichTextView 标脏（`kWCGRCDirtyKey`，下次 `setContent:` / `setAttributedText:` 先喂一次 " " 破排版缓存）+ setNeedsLayout/Display + 表格 `reloadData`。启动：`WCGLazyHooksCheck` → `WCGRichColorInstallIfNeeded`（设过颜色才装）；`WCGBubbleTextSync` 有颜色时也装 | src/Bubble.xm（`gWCGRCCtx`、`WCGRCCtxFor`、`WCGRCRecolor`、`WCGRCCTCall`、`WCG_RC_WITH`、`WCGRCHookSet1/Pass1/Set2/Set2B/Void0/DrawRect/Task`、`WCGRCBlockSig`、`WCGRCHookOne`、`WCGRCReloadVisible`、`WCGRichColorInstall`、`WCGRichColorChanged`、`WCGRichColorInstallIfNeeded`）；src/Settings.xm；src/Prefs.xm；WCG.h |
| 2 退群提示颜色在排版时上 | 用户的 `WCGLeaveRecolor` 布局后改（重画盖回，蓝色认名字不可靠）。走第 1 项的钩子：`WCGLeaveRichCtx(rich)`：退群监控开着、祖先 10 层内有类名含 SystemMessage 的视图和 UITableViewCell、cell 的消息是 10002 且内容在 `gWCGLeaveTips` → `{k:l, names: 记录 n, ts: 记录 t, nc/tc/xc 三色}`（按 rich 深浅，深色没设退回浅色；三色都没设 = nil）。`WCGLeaveRecolorAS`：名字 = 每个名字的所有出现 ∪ 带 NSLink 的段 ∪（都没命中）非多数色段；时间 = 时间串所有出现（从名字里扣掉）；其他 = 剩下；没设的颜色不动；NSColor + CTForegroundColor 都写。`WCGLeaveRecolor` 留作布局后后备，UILabel 分支改用同一 `WCGLeaveRecolorAS`（多传 names）。`WCGLeaveTipCellApply` 里 `WCGRichColorInstallIfNeeded`。改颜色 / 模板 → `WCGLeaveTipRefreshVisible` → `WCGRichColorChanged` | src/LeaveMonitor.xm（`WCGLeaveHexOf`、`WCGLeaveAttrColor`、`WCGLeavePartColorDark`、`WCGLeaveRichCtx`、`WCGLeaveRangesOf`、`WCGLeavePaint`、`WCGLeaveSplit`、`WCGLeaveRecolorAS`、`WCGLeaveRecolor`、`WCGLeaveTipRefreshVisible`）；WCG.h |
| 3 多行输入框自动长高（tag 62） | 高度我们从没钉（WCGPin 只钉 X / 宽 / 中心；胶囊高 = 输入框高 + 8，按钮跟最后一行）。推断：微信按自己更宽的宽度量行数，我们把输入框钉窄 → 字折行但微信不长高。`WCGInAutoGrow`（「信息」排法、非语音，每次排完 + 文字视图 `UITextViewTextDidChangeNotification`）：行数 = 文字视图 `sizeThatFits`（当前宽）÷ 行高，最多 5 行；一行时记 `kWCGInGrow1Key` = [输入框高, 一行的量]；想要 = 一行高 + (min(量, 5 行量) − 一行量)；微信自己到了（≤ 2pt）不管；比想要高且不是我们长的不缩。不够 → 下一轮 `WCGInGrowDrive`：`refreshHeight`（v@:）→ 代理 `growingTextView:willChangeHeight:`（@d / @f）+ 设高 + `didChangeHeight:` → 自己长 `WCGInGrowOwn`（输入栏往上长、底边不动，输入框高跟着；`kWCGInGrowOursKey` = [量, 设的输入框高]，输入框高不再等于它 = 微信改回、作废）；同一目标最多 3 次（`kWCGInGrowTryKey`）。>5 行文字视图 `scrollEnabled`。之后 `WCGInGrowRelayout`：输入栏 + 聊天表格 setNeedsLayout（胶囊 / 玻璃 / 按钮 / tag 65 底部模糊 / 表格底 inset 跟上）。退出「信息」排法时我们长的还回去。0.1-2f 语音 / 文字切换锁不动 | src/SearchChatEmbed.xm（`WCGInGrowApiDump`、`WCGInGrowLog`、`WCGInGrowOursGet`、`WCGInGrowRelayout`、`WCGInGrowOwn`、`WCGInGrowDrive`、`WCGInAutoGrow`、`WCGChatInputGlassApplyEx0`） |

### 0.1-2g 文件变动
- 基线 `5fa5d9b`：用户上传源码（见上）。之后改：`src/Bubble.xm`、`src/LeaveMonitor.xm`、`src/SearchChatEmbed.xm`、`src/Settings.xm`、`src/Prefs.xm`、`WCG.h`、本文件。`Tweak.xm` / `control` / `WCGKeys.h` / `WCGTags.h` 没动（版本号不变）。没有新文件。
- %hook 集合没变。新运行时钩子（设过气泡文字颜色或退群颜色才装，一次）：RichTextView 上面列的入口（`MSHookMessageEx`）；CoreText 三个 C 函数（`MSHookFunction`，挂着上下文才改，否则直通）。新通知 `kWCGRichColorChangedNote`。**本地链接脚本** `wxr-bld/link.sh` 加了 `-U _MSHookFunction`（Theos 正式编译链 CydiaSubstrate，本来就有）。
- 猜的（运行时核对 / 没真机验证）：RichTextView 排版走 CoreText 那三个函数之一（YYText 式，没 dump 证实）；排版发生在上面这些入口执行期间（不在入口外的别的线程 / 方法里提前排好）；异步任务有 `display` / `setDisplay:` 块属性、签名带 CGContext；RichTextView 有缓存时喂一次 " " 能破掉；系统消息 cell 类名含 SystemMessage（诊断见过 SystemMessageCellView）；微信显示的名字 = 我们模板里的 nickname；微信按自己宽度量行数是不长高的原因；`refreshHeight` / `growingTextView:willChangeHeight:` 这两个名字（HPGrowingTextView 那套）；自己长输入栏 frame 微信下一轮会不会改回去。

### 0.1-2g 下次诊断要看
- `rich color hooks ct=FramesetterCreateWithAttributedString,TypesetterCreateWithAttributedString,LineCreateWithAttributedString rv=RichTextView|setContent:,…`（装的时候一次，回传整行；rv 里没有 newAsyncDisplayTask / 有 `(enc …)` = 签名对不上）；`rich color task display sig=… (not wrapped)` 出现 = 异步块没包上（回传）。
- 气泡：`bubble text cfg …`；`bubble text apply via=<入口> self= dark= main=#原->#要的 len=`（via 是哪个入口很关键：asyncDisplay / setContent: / layoutSubviews…）。截图：文字消息正文变色、@ / 链接原色。**没有任何 `bubble text apply via=` 行而 hooks 行 ct 不是 none** = 排版不经过这三个 CoreText 函数或不在这些入口里（回传 hooks 行 + 0.1-2e 的 `bubble text rich dump` 行）。
- 退群：`leave tip color via=<入口> names=1 nameHit=… nameIdx=… tsHit=… len= dark= name=#… time=#… text=#…`（nameHit 0 而 nameIdx>0 = 名字没对上、按颜色认的）。改了设置后可见的提示立刻变色（不用退出聊天）。
- 输入框：`chat input grow api grow=… del=MMInputToolView:…`（一次，回传整行——下一版据此改正路）；打 2～6 行字看 `chat input grow lines=2 … want= grow=40->… via=wechat|refreshHeight|delegate|own|fail tool= ours=`。via=own 之后又回到 40 = 微信把输入栏改回去（回传）。录屏：输入框跟着行数长高到 5 行，之后里面滚；胶囊 / 按钮 / 底部模糊跟着；语音 / 文字切换照常。

## 0.1-2h（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2g `9a2256a`）
起因：用户实测 0.1-2g 四项都没生效。这一轮**只按设备诊断（`WCGlow-0.1-2-diag-d45f69bd540e.txt`）和截图（IMG_2886、置顶横幅截图）里证实的方法 / 实例变量改**；还不知道的地方加一次性诊断，下一份诊断能定论。5 项，每项一个提交，每个提交本地 Logos + clang19 `-Werror` arm64（SDK 16.5）编过并链接。没有新开关、没有新键、没有新视图 tag。代码里的说明注释带「0.1-2h」。

**诊断证实的事实（本轮依据）**
- `rich color hooks ct=none rv=…`：0.1-2g 的 CoreText 函数钩子一个都没装上；每条 `bubble text apply … path=none main=-->- tc=setTextColor` = RichTextView 不存富文本，0.1-2e～2g 改富文本 / setTextColor 的路全是空的。
- `bubble text rich dump cls=RichTextView`：有 `oTextColor` / `setOTextColor:`、`linkColor` / `setLinkColor:`、`drawLayer:inContext:`、`DrawRect:userInteractionEnabled:`、`setContent:`、`setArrStyles:withContent:`、`setContent:TargetParserString:`、`calculateAndUpdateFrame`；实例变量 `_oTextColor:UIColor`、`_linkColor:UIColor`、`_arrStyles:NSMutableArray`、`_textAttributeObj:TextStyleAttributeObj`、`_nsContent:NSString`。`bubble text rich setter hooks MMUILabel|…` = RichTextView 的父类是 MMUILabel（推断）。
- `chat input grow api grow=…`：MMGrowTextView 有 `measureHeight`(d@:)、`getTextViewHeight`(d@:)、`keepHeightWhenTextChange` / `setKeepHeightWhenTextChange:`、`textViewMinHeight`…；`del=-`（没代理）。`chat input msg-style … pill={{66, 870}, {308, 48}} grow={{76, 8}, {252, 40}} tv={{6, 5}, {246, 30}}`；截图 4 行字溢出 48pt 胶囊；一行 `chat input grow lines=` 都没有。`input touch view=InputToolContainerView … frame={{0, 866}, {440, 90}}`（窗口坐标）。
- 退群：`leave tip 10002 render ok cls=SystemMessageCellView … RichTextView{{169, 2}, {102, 40}}`；一行 `leave tip color` 都没有。群 43103601046 同一人退了又进再退：`leave hit … left=1 reported=0 transient=1 pend=0` 反复出现。
- 置顶横幅：诊断里没有置顶的行（被挤掉）；截图：玻璃约 107–150pt 压着标题胶囊下沿，下面一条灰色窄条约 145–157pt。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 气泡文字颜色（键 `WCGlowBubbleTextColorLight/Dark`） | 0.1-2g 的排版上下文 + CoreText 钩子 + 异步任务包装 + 0.1-2e/f 富文本 / setTextColor 路**整套删掉**。新 `WCGRichV2Mark(rich, spec)`（Bubble.xm，导出）：给 RichTextView 打标（关联对象 spec：`k` b/l、`c` 正文色、`l` 链接色、`t` 时间色、`ts` 时间串），只用证实的：钩 `oTextColor` / `linkColor` getter（打了标返回我们的色）、`setOTextColor:` / `setLinkColor:`（记下微信给的、实际设我们的）；直接写 `_oTextColor` / `_linkColor`（原值记着）；`drawLayer:inContext:` / `DrawRect:userInteractionEnabled:` 入口、`setContent:` / `setArrStyles:withContent:` / `setContent:TargetParserString:` 之后遍历 `_arrStyles` 每个元素 + `_textAttributeObj`：类型 `@"UIColor"`、名字含 olor、不含 link/HL/BG/shadow/highlight 的实例变量换色（等于微信链接色的不换），原值记在样式对象上；改了 `setNeedsDisplay` + `layer setNeedsDisplay`。钩子签名去数字核对、方法真正定义在非系统类上才钩（`WCGRV2HookOne`）。取消打标 = 全部换回。气泡：`WCGBubbleTextSync` → `WCGBubbleTextColor` → 文字视图（`WCGBubbleRichOf`，诊断证实找得到 RichTextView）打标 `{k:b, c}`，我的 / 对方同一色。设置改了 `WCGRichColorChanged`：装钩子 + 可见 cell setNeedsLayout + reloadData | src/Bubble.xm（`WCGColorHex`、`WCGRV2*`、`WCGRichColorInstall`、`WCGRichV2Mark`、`WCGBubbleTextColor`、`WCGRichColorChanged`、`WCGRichColorInstallIfNeeded`）；WCG.h |
| 2 退群提示颜色 | 删 0.1-2g `WCGLeaveRichCtx` / 用户的 `WCGLeaveRecolor` / `WCGLeavePartColor`。`WCGLeaveTipCellApply`（布局时，10002 + 记录里有）→ `WCGLeaveRecolorV2`：RichTextView 打标 `{k:l, c: 正文色(第 2 项), l: 名字色(第 0 项), t: 时间色(第 1 项), ts}`（深色没设退回浅色，三色全没设 = 取消打标）；名字靠 linkColor 槽 + 样式里等于微信链接色的颜色；时间 = 样式对象的文字（第一个 NSString 实例变量，否则第一个 NSRange 截 `_nsContent`）含时间串的那张样式换时间色。UILabel（富文本）照旧按记录名字 / 时间串分段（`WCGLeaveRecolorAS` 改 static） | src/LeaveMonitor.xm（`WCGLeaveRecolorV2`、`WCGLeaveRecolorAS`）；src/Bubble.xm（`WCGRichV2Mark` 的 tsStyles） |
| 3 多行输入框自动长高（tag 62「信息」排法） | 删 0.1-2g `WCGInAutoGrow` / `WCGInGrowDrive` / `WCGInGrowOwn` / `WCGInGrowApiDump`。新 `WCGInGrowV2`（在 `WCGInMsgLayout` 之前调，文字模式）：行数 = 文字视图 `sizeThatFits`（当前、钉窄的宽）÷ 行高；一行时记微信的输入框高 / 文字视图 y、高（默认 40 / 5 / 30）；想要 = clamp(一行高 + (min(行数,5)−1) × 行高, 40, 一行高 + 4 行)；d = 想要 − 微信的底。按钮行容器（表情父视图，InputToolContainerView）往上长 d、底边不动；输入框 y 拉回没加时的 y、高 = 底 + d；文字视图高跟着；「现在的值是我们设的 → 用记着的底，否则微信改过 → 以现在为底」。>5 行 `scrollEnabled`。`keepHeightWhenTextChange` YES → NO。文字变化通知 → `WCGChatInputGlassApplyEx` 整个重排（胶囊 = 输入框 + 8，按钮贴最后一行，底部模糊跟着）。表格底 inset 加 d（`WCGInGrowExtra`，ChatGlass `WCGCGTableApply`）。语音模式 / 退出排法 / 关掉 → `WCGInGrowReset` 还原。`measureHeight` / `getTextViewHeight` 只记诊断 | src/SearchChatEmbed.xm（`kWCGInG2*`、`WCGInG2Num`、`WCGInGrowExtra`、`WCGInGrowRelayout`、`WCGInGrowReset`、`WCGInGrowV2`、`WCGChatInputGlassApplyEx0`）；src/ChatGlass.xm；WCG.h |
| 4 同一个人再次退群也提示 | 原：新加的人 60 秒内不见 = 瞬时；已报的人要在「之后某次回调」时回来满 60 秒才拿出已报名单（微信只在列表变时回调，下一次往往就是他又退）。现在：在场 < 3 秒才算瞬时；已报的人回来满 3 秒（回调时，或又不见的那次回调时按回来时间算）→ 拿出已报名单，当新候选再挂起 3 秒确认。严格子集规则不变。`gWCGLeaveAdded` 清理放宽到 600 秒 | src/LeaveMonitor.xm（`WCGLeaveCompare`） |
| 5 置顶横幅玻璃（tag 9488） | 删 `WCGCGPinBannerIn`。`WCGCGPinCards`：栏里每个横幅类视图（类名关键词同 0.1-2e，不再往里套）的直接子视图中高 30–70、宽 ≥ 200 的每一块都是卡片（多条置顶叠着时每张都处理）。`WCGCGPinCardApply`：底色 / 铺满底图（钉隐身）/ 阴影 / 边框去掉，玻璃 frame 每次 = 卡片现在的 bounds，左右窗口 16pt 保持相对最宽那张的缩进（按第一次看到时的窗口坐标）。不在现有卡片上的玻璃拿掉。最外层横幅类视图 `transform` 下移到 卡片上沿 ≥ 浮层底（`sv[@"ovB"]`）+ 6；transform 不是我们设的（微信动画）不动；关掉还原（只在还是我们设的那个时）。滚动 tick 每 0.25 秒重排（原 1.5 秒） | src/ChatGlass.xm（`WCGCGPinDump`、`WCGCGPinCards`、`WCGCGPinSaved`、`WCGCGPinCardApply`、`WCGCGPinBarApply`、`WCGCGPinBarRestore`、`WCGCGHairScrollTick`） |

### 0.1-2h 文件变动
- 改：`src/Bubble.xm`、`src/LeaveMonitor.xm`、`src/SearchChatEmbed.xm`、`src/ChatGlass.xm`、`WCG.h`、本文件。`Tweak.xm` / `control` / `WCGKeys.h` / `WCGTags.h` / `src/Settings.xm` / `src/Prefs.xm` 没动（版本号不变；Settings / Prefs 调的 `WCGRichColorChanged` / `WCGRichColorInstallIfNeeded` 名字保留、内容换成 v2）。没有新文件。
- %hook 集合没变。运行时钩子：删 CoreText 三个 `MSHookFunction` 和 0.1-2g RichTextView 入口钩子；新 RichTextView（`MSHookMessageEx`，设过颜色才装，一次）：`oTextColor`、`linkColor`、`setOTextColor:`、`setLinkColor:`、`drawLayer:inContext:`、`DrawRect:userInteractionEnabled:`、`setContent:`、`setArrStyles:withContent:`、`setContent:TargetParserString:`。删通知 `kWCGRichColorChangedNote`。WCG.h：加 `WCGRichV2Mark`、`WCGInGrowExtra`；删 `WCGLeaveRichCtx`、`WCGLeaveRecolorAS`。

### 0.1-2h 证实的 vs 猜的
- **证实（诊断）**：上面「诊断证实的事实」列的方法 / 实例变量 / 视图类和 frame 都存在；气泡 cell 里找得到 RichTextView；退群提示是 SystemMessageCellView 里的 RichTextView。
- **猜的（没真机验证）**：RichTextView 画字时读的是 `oTextColor`（getter 或 `_oTextColor`）还是样式对象里的颜色——两条都做了，诊断 via 会说哪条改到了；样式对象（`_arrStyles` 元素、TextStyleAttributeObj）的颜色实例变量名 / 类型（按 `@"UIColor"` + 名字含 olor 找，没 dump 过，下份 `rich v2 dump` 定论）；名字段用的是 linkColor（退群）；样式对象怎么记它覆盖的文字（NSString 或 NSRange 实例变量，tsStyles 会说）；`setNeedsDisplay` 足够让异步绘制重画；输入栏按钮行容器 = 表情父视图（诊断 frame 推断）、改它的 frame 微信下一轮会不会改回（按「是不是我们设的」处理）、容器往上长出原范围后触摸还能不能到（MMInputToolView 坐标原点在窗口 0，推断能到）；`keepHeightWhenTextChange` 设 NO 后微信会不会自己也长（按「微信的底」处理，会叠就看 base=）；置顶横幅外层 transform 下移后点按照常（推断：hitTest 会换算 transform）、叠在后面的灰条就是第二张卡片（从截图推断）。

### 0.1-2h 下次诊断要看
- 气泡 / 退群共用：`rich v2 hooks rv=RichTextView|oTextColor,RichTextView|linkColor,…,RichTextView|DrawRect:userInteractionEnabled:,… ivars oText=1 link=1 styles=1 attr=1 content=1`（一次；有 `(enc …)` / `(owner …)` / `(missing)` = 没钩上，回传整行）；`rich v2 dump tag=b styles= cls= style=<类> ivars=… attr=TextStyleAttributeObj ivars=…`、`rich v2 dump tag=l …`（各一次，**整行回传**，下一版据此只改真正的颜色槽）。
- 气泡：`bubble text v2 via=ivar:_oTextColor,style:<实例变量> main=#原->#要的 self= dark= want=`；`bubble text v2 via=getter sel=oTextColor want= thread=`；`bubble text v2 at=drawLayer|DrawRect via=… main=…`（画时才改到的 = 微信在画之前重设过）。截图：正文变色、@ / 链接原色。`bubble text v2 not RichTextView` / `bubble text no rich` = 找错视图。
- 退群：`leave tip color v2 cls=RichTextView dark= text=#… name=#… time=#… ts=… via=… main=… styles=n tsInContent=1 tsStyles=idx:类:文字`（tsStyles=none 而 tsInContent=1 = 样式对象不带文字，时间色这一版上不了，回传 dump）。截图：三段颜色。
- 输入框：打 1→6 行看 `chat input grow v2 measure= getH= textH= lines=k lineH= want= base=40 one=40/5/30 d= pill= bar={{0, 866−d}, {440, 90+d}} barBase= tv= kh=`；d 一直 0 而 base 变大 = 微信自己长了；bar 一直回到 barBase = 微信每轮改回（我们每轮再设）。`chat input grow v2 reset d=`（切语音 / 关掉）。录屏：胶囊 / 按钮跟着长到 5 行，之后里面滚；消息底部不被挡。
- 退群再退：同一人进来 ≥3 秒后再退 → `leave hit … rejoin=1 pend=1 | leave decide xxxxxx… back=…s->unreport; xxxxxx… in=…s->cand` → `leave confirm` → `leave tip`。只想看对瞬时的判断：`in=0.xs->transient`。
- 置顶横幅：`pin banner v2 dump bar=MMNewMsgContentNavBar tips= cards=: …`（一次，**整段回传**：灰条是谁）；`pin banner v2 cls=MMMsgCommonTipsView content=UIView{{16, 1xx}, {408, 45}} … glass=n stale= nav=114 pins=n ty=… via=translate`。截图：玻璃在标题胶囊下面不压着、每张卡片一块玻璃、没有灰条。


## 0.1-2i（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2h `75b1417`）
起因：0.1-2h 真机结果——气泡文字色、退群提示名字 / 正文色**生效**（本轮不碰那条路）；退群时间色没生效（IMG_2888）、多条置顶窄条错位（IMG_2889）、退群提示慢、设置要重新分组、长高后输入栏点不到（诊断 a7d78e91c04b）、新功能「…」换头像（IMG_2892）。依据诊断 `WCGlow-0.1-2-diag-f9698f2c55ff.txt` / `…-a7d78e91c04b.txt`。6 项，每项一个提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。代码说明注释带「0.1-2i」。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 退群提示时间色 | 诊断证实时间 = `TextStyle[0]`（`tsStyles=0:TextStyle:12/24 18:18`），TextStyle 的颜色槽 `_oTextColor` / `_oDrawColor` / `_oDrawHLColor`（`rich v2 dump tag=l`）。0.1-2h 只改了时间样式的 `_oDrawColor`（`at=DrawRect via=style:_oDrawColor=time` 每次画都要重改）、它的 `_oTextColor` 是 nil（跟视图正文色）→ 截图时间是正文色。现在 `WCGRV2TsCase`：样式文字去空白 = 时间串（exact）/ 是时间串的一截（part）→ 时间样式，只走时间一路：`_oTextColor` + `_oDrawColor` 都设时间色（nil 也设，原值 NSNull 记着，还原换回 nil），不进名字 / 正文判断；含时间还有别的字（mixed）拆不开 → 不当时间。`_oDrawHLColor` 不碰。名字 / 正文路径不变 | src/Bubble.xm（`WCGRV2TsCase`、`WCGRV2TsCaseName`、`WCGRV2Style`、`WCGRichV2Mark` 的 tsStyles） |
| 2 多条置顶窄条 | 诊断 `pin banner v2 dump`：栏 > `UIView{0,0,440,0}` 下 `UIView{{16,47},{408,12}} bg=#2C2C2C/0.50`（叠层窄条，`MMMsgCommonTipsView` 的兄弟、排在它前面）+ `MMMsgCommonTipsView{{0,120}}`（我们 ty=112）。微信原位卡片 8–53、窄条 47–59。`WCGCGPinPeekApply`：窄条 = 最外层横幅兄弟里看得见、高 4–20、宽 ≥ 200、非横幅类；最外层 transform 是我们设的时窄条 transform = 同一平移（同父视图 → 保持微信的相对位置），记在 `ps[@"tf"]` 一起还原；底色清掉；小玻璃 tag **9491**（`kWCGTagPinPeekGlass`）左右各缩 14、从卡片底上 3pt 到窄条底、只圆下两角，卡片全盖住就藏；没窄条 / 换了 → 旧玻璃拿掉。卡片里藏着的 `{16,120,424,45}` 不碰 | src/ChatGlass.xm（`WCGCGPinPeekApply`、`WCGCGPinBarApply`、`WCGCGPinBarRestore`、`WCGCGPinSaved`）；WCGTags.h |
| 3 退群提示即时 | 检测仍在 `CContact.setM_nsChatRoomMemList:`。干净严格子集（这一支没有新增的人、不是 partial）且只少 1–3 人、都不是瞬时 → `WCGLeaveFlush` 马上（主线程 async），去重照旧（已报名单 + 2 秒）；少得多的照旧 3 秒确认。**刷新群成员**：代码 / CODE_MAP / probe.js 里没有证实的 API → 不调任何方法，只加诊断 `WCGLeaveRoomAppear`（聊天页 viewDidAppear，@chatroom、监控开着）：进群时间 + 一次性列候选类 / 方法（不调 getService:，免得新建服务实例）。hit / confirm / tip 行加 `t=`（单调钟秒） | src/LeaveMonitor.xm（`WCGLeaveCompare`、`WCGLeaveFlush`、`WCGLeaveInsertTip`、`WCGLeaveRoomAppear`）；src/InputBar.xm（viewDidAppear）；WCG.h |
| 4 设置重新分组 + 方块图标 | 行表 `WCGSettingsSections` 改成 8 组：外观与玻璃 / 聊天页（气泡、输入栏、模糊、光标）/ 首页与底栏 / 搜索面板 / 群聊工具 / 消息功能 / 手势 / 诊断与关于；原 59 行原样搬（类型 / 键 / tag / 取值 / 依赖 / 刷新不变），只换位置和图标；挪组后看不懂的标题加前缀（菜单背景…、长按菜单圆角、撤回标签…、光标轮询 / 滑动 / 闪烁间隔、小丑弹窗透明度、面板打开/关闭动画、隐藏长按菜单按钮）。诊断与关于：诊断菜单（`wcgShowDiagMenu`）、详细诊断（tag 57 从 `WCGHiddenSwitchRows` 搬来，隐藏行清空免重复）、版本（`wcgShowAbout`）。分类图标 `WCGCategorySymbol` 共用：悬浮面板首页（`wcgCategoryIcon:`）+ 微信设置 WCGlow 首页（`WCGHomeGroups` 分 界面 / 功能 / 其他）。微信设置里的子页 / 退群页 / 搜索结果每行 = 首页同款方块图标：`WCGHomeTileStyle` / `WCGHomeTileGlyph`（36pt、圆角 9、暗红褐 / 淡桃底、辣椒红 17pt medium），`WCGSettingCellUseHomeTile`，`WCGSettingCell.wcgTileBg/wcgTileIcon`（有方块时文字从 64 起）。悬浮面板行样式不变 | src/Settings.xm |
| 5 长高后输入栏点不到 | 诊断 a7d78e91c04b：微信自己会长（base 40→57→77→98→118，我们多 d=3–4），按钮行容器 `InputToolContainerView` 在父视图里到负 y（`bar={{0,-92},{440,114}}`、`{{0,-128},{440,134}}`，barBase 是微信设的），父视图没长 → 点不到，`input audit … hit=EmoticonMessageCellView(OTHER)`。改：想要 − 微信的高 ≤ 4.5 → d = 0；`WCGInHitExtUpdate`：容器往上每个装不下它的祖先打标 `kWCGInHitExtKey`，给它的真实类（非 UI / _UI 开头、和已装类无父子关系）装 `pointInside:withEvent:`（`WCGInHitExtPointInside`：原结果 NO 且打标 → 点在看得见能交互的子视图里（打标子视图再往里 ≤ 4 层）算 YES），默认 hitTest 就往下找到按钮 / 输入框；装得下 / 还原时清标。**没有**改微信容器 / 父视图的 frame（微信每轮自己重排，改了只会互相打架）；表格底 inset 仍按 d（WeChat 长时 d=0） | src/SearchChatEmbed.xm（`kWCGInHitExtKey`、`WCGInHitExtContains`、`WCGInHitExtPointInside`、`WCGInHitExtHook`、`WCGInHitExtUpdate`、`WCGInGrowV2`、`WCGInGrowReset`） |
| 6 「…」换成聊天头像（新，tag 66，默认关） | 键 `WCGlowChatAvatarMore`（`kWCGKeyChatAvatarMore`），设置「聊天页」组一行「「…」换成聊天头像」，依赖聊天页液态玻璃（浮层只在那时有）。只换样子：浮层 `ov.more` 按钮和 `more:` 动作（微信导航项 target/action → 栏里最右按钮）不动。头像：`WCGSortChatNameForVC` → `WCGHeadImageForUser`（从 `WCGSelfAvatarImage` 抽出的 `MMHeadImageMgr getUsrHeadImgForLogin:`，面板顶栏头像同一条路）；30pt 圆居中盖在 44pt 按钮上、按钮图标清空；拿不到 / 关掉 → 换回 ellipsis；会话名变了重取；取不到 2 秒一次、最多 10 次（浮层布局 + 1 秒标题计时器里调）。开关切换 → `WCGEdgeBlurRefresh` | src/ChatGlass.xm（`WCGChatAvatarMoreEnabled`、`WCGCGMoreGlyph`、`WCGCGMoreAvatarApply`、`WCGCGOverlayLayout`、`WCGCGOverlay`）；src/Settings.xm（`WCGHeadImageForUser`、行、开关处理）；WCGKeys.h；WCG.h |

### 0.1-2i 文件变动
- 改：`src/Bubble.xm`、`src/ChatGlass.xm`、`src/LeaveMonitor.xm`、`src/InputBar.xm`、`src/SearchChatEmbed.xm`、`src/Settings.xm`、`WCG.h`、`WCGKeys.h`、`WCGTags.h`、本文件。`Tweak.xm` / `control` / `src/Prefs.xm` 没动（版本号不变）。没有新文件。
- 新键 `WCGlowChatAvatarMore`（tag 66，默认关）；新视图 tag 9491。%hook 集合没变。新运行时钩子：输入栏容器祖先真实类上的 `pointInside:withEvent:`（`MSHookMessageEx`，只在容器跑出祖先 bounds 时装，按实例打标才起作用）。新导出：`WCGLeaveRoomAppear`、`WCGChatAvatarMoreEnabled`、`WCGHeadImageForUser`。

### 0.1-2i 证实的 vs 猜的
- **证实（诊断）**：时间是 TextStyle[0]、TextStyle 颜色 ivar 名；名字 / 正文 / 气泡颜色路径生效（真机）；窄条 frame / 底色 / 和 MMMsgCommonTipsView 是兄弟；容器 InputToolContainerView 在父视图里负 y、微信自己长（base 序列）、hit 穿到表格；`MMHeadImageMgr getUsrHeadImgForLogin:` 对自己的用户名返回图（`panel avatar ok`）；`WCGSortChatNameForVC` 给出会话名（排序 / 搜索在用）。
- **猜的**：时间样式 `_oTextColor` 设了以后微信画时按它算 `_oDrawColor`（由 0.1-2h 每次 DrawRect 重改推断）；窄条和卡片同父视图，同一平移就对齐（dump 坐标推断）；1–3 人的严格子集不是瞬时列表抖动（以前抖动都是「有增有减」或大批，见 `leave replace (not subset)`）；容器的父视图就是 MMInputToolView（非系统类、能钩）——如果是 UIView，chain= 会写 `skip(system)`，那就还点不到（回传）；`getUsrHeadImgForLogin:` 对别人 / 群也给图、群给的是拼图头像（看 `chat more avatar` 行）。

### 0.1-2i 下次诊断要看
- 退群时间：`leave tip color v2 … via=…style:_oTextColor=time(nil),style:_oDrawColor=time … tsStyles=0:TextStyle:exact:12/24 …`；之后 `at=DrawRect` 行应**不再**反复出现 `_oDrawColor=time`（说明微信按 `_oTextColor` 算出来就是时间色）。截图：时间是时间色、名字 / 正文照旧。`tsStyles=…:mixed:…` = 时间和别的字在同一张样式里，这一版拆不开（回传）。
- 置顶：`pin banner v3 peek=UIView{{16, 1xx}, {408, 12}} glass={{30, …}, {380, 9}} ty=112 tf=translate cardMaxY=6.0`（peek 的 y 应 = 卡片底 − 6）；`peek=none` = 这次没有窄条；`tf=skip(wechat transform)` = 微信在动画。截图：窄条在卡片正下方、比卡片窄、是玻璃。
- 退群即时：`leave hit … left=1 … imm=1 t=123.45` → `leave confirm … t=123.4x` → `leave tip … t=123.5x`（差 < 0.5 秒）；`imm=0` 的照旧 3 秒。`leave room appear group= base= t=`；`leave room api cls=… super= protos= sels=…`（一次，**整段回传**：下一版据此挑证实的刷新方法）。
- 设置：微信设置 → WCGlow：首页 3 组 8 行；每个子页每行都是方块图标；悬浮面板首页 8 个分类、图标对得上；搜索「撤回」「光标」「菜单」能搜到改名的行。
- 输入栏：打 1→6 行，`chat input grow v3 bar={{0, -…}, …} super=MMInputToolView{{…}} superBase= chain=MMInputToolView:hooked hit=WCGPin_MMTextView(in) d=0`；`chain=…:skip(system)` 或 `hit=…(OTHER)` = 还点不到（回传整行）。`chat input grow v2 … d=0`（微信长到位时）。录屏：多行时点输入框 / 语音 / 表情 / + 都有反应。
- 「…」头像：开 tag 66，进单聊 / 群：`chat more avatar via=MMHeadImageMgr.getUsrHeadImgForLogin ok=1 size={…} usr=wxid_… group=0|1`；`ok=0 via=MMHeadImageMgr(nil)` = 这条路拿不到别人 / 群的头像（回传，下一版换证实的来源）。点头像照旧进聊天信息 / 群详情（`chat glass tap more via=`）。

## 0.1-2k（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2i `5628ce6`）
起因：0.1-2i 真机结果——气泡文字色、退群提示名字 / 正文 / 时间色、输入栏长高、置顶横幅都生效（本轮不碰那些路）；「…」头像是灰色默认人影（诊断 `chat more avatar … ok=1 size={80,80} group=1`）、
多条置顶叠层仍错位（IMG_2897）、返回键未读数丢了（IMG_2898）、输入栏「⤢」没玻璃（IMG_2894）、长按表情搜索页弹出生硬（录屏 19-11-59）。依据诊断 `WCGlow-0.1-2-diag-2a9306308461.txt`。
8 项，每项一个提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。新功能默认关（tag 67）。代码说明注释带「0.1-2k」。

| 项 | 内容 | 位置 |
|---|---|---|
| 1 「⤢」全屏输入玻璃 + 点按保险 | `WCGInExpandApply`：类名没核对 → 按位置找（输入栏下 ≤ 4 层，不进输入框 / 滚动视图 / 9431–9480；能交互、UIControl / 挂手势 / 类名含 Button；12–48pt；窗口中心在输入框左边；比语音中心高 ≥ 8pt；UIControl 优先、再最靠上）；后面垫 32pt 圆玻璃 **tag 9475**（`kWCGTagInputExpandGlass`，`WCGInputGlassBehind` 同语音 / +，跟它的 hidden / alpha），按下动画按钮 + 玻璃；动作不碰；上次认到这次没认到 → 它的玻璃藏；`WCGChatInputGlassOff` / `StripIfStale` 也拿掉 9475。语音改认「输入框左边最靠下的控件」（以前取最左，x 相同时可能认成 ⤢）。**点按**：诊断里 `hit=UIImageView(OTHER)` 三次都紧跟 `emoji lp fire` = 长按表情无感流程盖的截图（故意挡触摸）→ 诊断改写 `hit=UIImageView(cover)`（`WCGEmojiQuietCoverIs`）；另给容器（R 的父视图，诊断证实 `InputToolContainerView`）真实类装 `hitTest:withEvent:`（`WCGInContHitTest`，一个类，非 UI/_UI/WCGPin_）：原结果是没手势没子视图的 UIImageView 且点在输入栏里 → 用输入栏自己的 hitTest（不是背景图才用），聊天页液态玻璃关着原样 | src/SearchChatEmbed.xm（`WCGInExpandApply`、`WCGInExpandLooksTappable`、`WCGInContHitTest`、`WCGInContHitInstall`、语音挑选）；src/EmojiSearch.xm（`WCGEmojiQuietCoverIs`）；WCGTags.h |
| 2 「…」头像真图 | 按顺序取微信已画好的头像：① 会话列表（导航栈里聊天页以外 + 各 tab 导航根控制器的已加载视图里表格 / 集合可见 cell，cell 里一个 UILabel 字 = 聊天标题名字（`WCGCGTitleTexts` head，去人数）且唯一）的头像视图（`WCGHeadViewIn` = `WCGSearchFindAvatarIn`）的图（`WCGHeadViewImage` = r21 取法）② 单聊：可见消息 cell 里屏幕左半边的头像 ③ MMHeadImageMgr（0.1-2i）。每个结果过 `WCGImageLooksPlaceholder`（16×16：彩色度均值 < 10 且亮度标准差 < 60 = 灰色默认人影）；占位 = 没拿到 → 显示「…」继续重试（前 10 次 2 秒、之后 10 秒、不封顶，换会话重来）。不调新私有方法；没有实例化 MMHeadImageView（v52 记录它不触发就不加载，触发方法未证实）| src/ChatGlass.xm（`WCGCGMoreFromSessionList`、`WCGCGMoreFromMsgCells`、`WCGCGMoreCandDump`、`WCGCGMoreAvatarApply`）；src/SearchCard.xm（`WCGHeadViewIn`、`WCGHeadViewImage`、`WCGImageLooksPlaceholder`）；WCG.h |
| 3 去掉诊断入口 | 「诊断与关于」组 → 「关于」只留版本（图标 info.circle；微信设置首页「其他」组同步）；删「诊断菜单」行和 `wcgShowDiagMenu`；关于弹窗不再提入口；「详细诊断」tag 57 回 `WCGHiddenSwitchRows`（键 / 行为 / 开关状态串不变，开关在诊断菜单里本来就有）；设置页头部昵称 / 版本、微信设置 WCGlow 标题 / 版本行不再挂长按。**唯一入口 = 悬浮面板顶栏插件名 / 副标题 / 头像长按**（`WCGAttachDiagLongPress` → `WCGShowDiagSheet`，原样） | src/Settings.xm |
| 4 悬浮面板方块图标 | 面板首页分类行和子页每行改 `WCGSettingCellUseHomeTile`（微信设置同款 36pt 圆角 9、暗色调底、主色 SF 图标；前置声明）；面板表格本来无分隔线 | src/Settings.xm（`WCGPanelRootController`、`WCGPanelPageController` cellForRow） |
| 5 表情搜索页进出动画 | 只在长按无感流程（`gWCGEmojiQuietPhase == 1`、弹出者 = 聊天页 / 导航 / tab、弹的是导航控制器且根类名含 PageSheet（诊断证实 `MMPageSheetContainerViewController`）、带动画）：present 钩子改不带动画弹（先 `vc.view.alpha = 0`），完成后 `WCGEmojiSheetAnimIn`：拆部件（导航视图往下，铺满窗口的视图半透明底色 = 暗层 bg、铺满的叶子半透明视图 / 毛玻璃 = 暗层 alpha、不铺满 = 页面；转场容器里并列的铺满半透明视图也算暗层；拆不出页面 = 整个导航视图）；暗层 0.25s 淡入；页面从长按时输入栏顶边（`gWCGEmojiSheetFromY`，拿不到 / < 40 = 屏幕底）弹簧升起（0.5s 阻尼 0.86）+ 0.2s 淡入。dismiss 钩子 `WCGEmojiSheetAnimOut`：带动画关这张 → 收键盘、页面下沉 + 淡出、暗层淡出 0.25s，完了不带动画 dismiss（completion 照调）再换回 transform / alpha / 底色。普通点表情面板里的搜索不碰 | src/EmojiSearch.xm（`WCGEmojiSheetWantsOwnAnim`、`WCGEmojiSheetParts`、`WCGEmojiSheetCollect`、`WCGEmojiSheetDY`、`WCGEmojiSheetPrepare`、`WCGEmojiSheetAnimIn`、`WCGEmojiSheetAnimOut`）；src/UIKitHooks.xm（present / dismiss）；WCG.h |
| 6 双指长按开面板（新，tag 67，默认关）| 键 `WCGlowTwoFingerPanel`（`kWCGKeyTwoFingerPanel`，`WCGTwoFingerPanelEnabled`），「手势」组一行。开着：每个 app 窗口（类名含 Keyboard / TextEffects / 下划线开头的除外）装 `UILongPressGestureRecognizer`（2 指、0.6s、移动 12pt、cancelsTouchesInView / delaysTouchesBegan / Ended NO、delegate 全部同时识别；shouldBegin = 开关开 && 最上层不是 `WCGPanelController`）→ 轻震 + `WCGPushSettingsPage`（同长按 +，自带 1 秒去重）。装：`WCGTwoFingerSetup`（%ctor 注册 UIWindowDidBecomeKey / DidBecomeVisible / app DidBecomeActive 通知，关着直接返回）、开关切换 `WCGTwoFingerRefresh`（开装 / 关拆）。没有新 %hook | src/Settings.xm（`WCGTwoFingerTarget`、`WCGTwoFingerInstall`、`WCGTwoFingerRefresh`、`WCGTwoFingerSetup`、行、开关处理）；src/Prefs.xm；Tweak.xm %ctor；WCGKeys.h；WCG.h |
| 7 多条置顶叠层贴卡片 | `WCGCGPinPeekApply(ps, outer, cards, glasses)` 重写：叠层玻璃 9491 挂在最下面那张卡片里、插在卡片玻璃 9488 下面，frame = 卡片玻璃 frame（卡片坐标）：x + 12、宽 − 24、y = 底 − 8、高 14、下两角圆 7。微信窄条只用来判断「多条置顶」（`WCGPinWantsVisible`：钉成看不见时读微信最后想要的 hidden / alpha），它和外层兄弟里的细线（高 ≤ 1.5、宽 ≥ 200）一直 `WCGPinInvisible`（重排 / 滚动改不回；Restore 里 inv 表还原）；不再平移窄条 | src/ChatGlass.xm（`WCGCGPinPeekApply`、`WCGCGPinBarApply`）；src/Common.xm（`WCGPinWantsVisible`）；WCG.h |
| 8 ‹ 未读数小圆标 | `WCGCGBackBadgeRead`：左导航项（诊断证实 customView = `MMBarItemCustomView`）子树（BFS ≤ 6 层）里看得见的 UILabel / UIButton 字，`^(?:非数字*[(（])?数字(+)?[)）]?$`（「3」「(3)」「微信(3)」「99+」，≤ 10 字）；其次 item.title、上一页 backBarButtonItem.title / backButtonTitle。setter 未证实 → 不钩，浮层 1 秒计时器 + 布局时读。`WCGCGBackBadgeApply`：浮层里 UILabel（不接触摸），‹ 圆右上 45° 点、高 18 圆角 9、多位胶囊（+10）、> 99 = 99+、粗体 12、深色白底黑字 / 浅色黑底白字（动态色）；0 / 读不到藏 | src/ChatGlass.xm（`WCGCGBadgeParse`、`WCGCGBackBadgeRead`、`WCGCGBackBadgeApply`） |

### 0.1-2k 文件变动
- 改：`src/SearchChatEmbed.xm`、`src/EmojiSearch.xm`、`src/ChatGlass.xm`、`src/SearchCard.xm`、`src/Settings.xm`、`src/UIKitHooks.xm`、`src/Prefs.xm`、`src/Common.xm`、`Tweak.xm`（%ctor 一行）、`WCG.h`、`WCGKeys.h`、`WCGTags.h`、本文件。`control` / 版本号没动。没有新文件。
- 新键 `WCGlowTwoFingerPanel`（tag 67，默认关）；新视图 tag 9475。%hook 集合没变（present / dismiss 钩子里加分支）。新运行时钩子：`InputToolContainerView`（输入栏容器真实类）的 `hitTest:withEvent:`（`MSHookMessageEx`，聊天页液态玻璃下输入栏布局时装一次）。新通知观察者：窗口 key / 可见、app 前台（双指手势，关着不做事）。新导出：`WCGEmojiQuietCoverIs`、`WCGEmojiSheet*`、`WCGHeadViewIn`、`WCGHeadViewImage`、`WCGImageLooksPlaceholder`、`WCGPinWantsVisible`、`WCGTwoFinger*`。

### 0.1-2k 证实的 vs 猜的
- **证实（诊断 / 代码）**：`hit=UIImageView(OTHER)` 那几行紧跟 `emoji lp fire`（= 我们的无感截图）；容器类 InputToolContainerView；`MMHeadImageMgr` 对群给出 80×80 图但屏幕是默认人影（截图）；会话 / 消息 cell 里是 `MMHeadImageView`、r21 取图法（查找面板成员头像在用）；表情搜索页 = MMUINavigationController + MMPageSheetContainerViewController、style 4；左导航项 customView = MMBarItemCustomView；面板入口 `WCGPushSettingsPage`；置顶卡片玻璃 9488 = 卡片 bounds。
- **猜的**：「⤢」在输入栏子树里、按位置规则认得出（看 `chat input expand cls=` / `expand none left=`）；会话列表 cell 的名字标签和聊天标题一样（群标题去掉人数后）、可见 cell 里有（看 `chat more avatar v2 via=session:…`，`session(match=0)` = 对不上）；占位判断阈值（黑白真头像会被当占位 → 一直「…」）；不带动画弹出后 MMPageSheet 的页面位置正确、暗层在导航视图内或转场容器里（看 `emoji sheet tree` / `anim in dims= sheets=`；如果微信在自己的 viewWillAppear 里另做页面动画，会和我们叠加）；微信关搜索页走带动画的 `dismissViewControllerAnimated:`；返回项子树里有数字标签（看 `chat back badge dump`）；窄条在微信想显示时 = 多条置顶。

### 0.1-2k 下次诊断要看
- ⤢：多行时 `chat input expand cls=… frame=… win={{~10,~515},{~28,~28}} super=… ctl= grs= acts=`；`chat input expand none growH= left=…` = 没认到（回传整行）。截图：⤢ 后面一个 32pt 玻璃圆、点了照样全屏输入。`chat input grow v3 … hit=UIImageView(cover)` = 无感截图（正常）；`chat input hit fwd from=UIImageView to=…` = 保险起作用了；`chat input hit hook cls=InputToolContainerView`。
- 头像：`chat more avatar v2 via=session:MMHeadImageView:imageview ok=1 placeholder=0 …`（群 / 单聊都应是 session 或 msgcell）；`… ok=0 placeholder=1` 一直 = 所有来源都是默认图 / 对不上（回传 via 全串）；`chat more avatar cand cls=MMHeadImageView sels=…`（一次，回传：下一版据此挑证实的加载方法）。
- 设置：长按面板首页 8 组最后一组叫「关于」只有版本；微信设置 → WCGlow「其他」组「关于」；只有长按面板顶部插件名能开诊断菜单，菜单里「详细诊断」能切。面板每行都是方块图标。
- 表情：`emoji sheet tree …`（一次）、`emoji sheet anim in dims=<类:bg|alpha,…> sheets=<类frame> dy= fromY=`、关闭时 `emoji sheet anim out dims= sheets= dy= caller=`。录屏：暗层渐显、页面从输入栏升起，关时下沉渐隐。`dims=-` 且暗层还是硬切 = 暗层不在我们找的地方（回传 tree）。
- 双指：开 tag 67 后 `two finger panel install n=…`，双指按住 0.6 秒 `two finger panel fire top=…`，面板弹出；单指点按 / 滑动 / 双指捏合不受影响。
- 置顶：`pin banner v4 card={{16,130},{408,46}} peek={{28,168},{384,14}} gap=-8.0 strip=UIView lines=0|1`；`peek=none … strip=none` = 只有一条置顶。截图：卡片下面露一截更窄的玻璃，没有灰条 / 细线。
- 未读：`chat back badge dump cv=MMBarItemCustomView tree=… title= backTitle=`（一次，**整段回传**）；`chat back badge src=cv:UILabel n=3`；`src=none n=-` 而微信其实有未读 = 数不在这些地方（回传 dump）。截图：‹ 右上角小圆标。

## 0.1-2l（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2k `90b4083`）
起因：真机——长按表情开搜索页，搜索框弹键盘时聊天输入栏（InputToolContainerView，IMG_2900）跟着键盘升上去，关时从那个高度一下掉回来。一个提交，本地 `-Werror` 编过并链接。

| 项 | 内容 | 位置 |
|---|---|---|
| 长按表情流程冻住输入栏 | 长按开始（`onLongPress:` 里，先结束上一轮无感流程，在直接弹 / 无感开面板之前）`WCGEmojiFrzOn`：记 kb = 聊天输入框是否第一响应者；冻住的对象 = 输入栏容器（MMInputToolView 往上 ≤ 6 层类名含 InputToolContainer）+ MMInputToolView + 聊天表格（聊天页视图里面积最大的 UITableView）。各自真实类（WCGPin_ / KVO 子类往上取原类；UI / _UI 开头不钩）运行时装 `setFrame:` / `setCenter:` / `setBounds:` / `setTransform:`（表格：`setContentInset:` / `setContentOffset:` / `setContentOffset:animated:`），冻住期间是这几个对象就不调原方法、记下微信想要的值（同一方法不钩有父子关系的两个类）。关：无感流程 `WCGEmojiQuietEnd` 收完面板后 `WCGEmojiFrzClose`（搜索页没出来 = 直接放开），直接弹路由 0.1 秒计时器看到回到聊天页。kb 原来开 → 输入框 becomeFirstResponder，等 keyboardDidShow / 0.35 秒；原来关 → resign，键盘还在等 keyboardDidHide / 0.35 秒，已收下一拍。放开 `WCGFrzRelease`：微信最后想要的值 ≠ 现在 → 用最近一次键盘通知的时长 / 曲线动画过去。保险：聊天页释放 / 不在窗口且导航栈顶换了或没有弹出页、3 秒没看到搜索页、关后 3 秒、30 分钟 | src/EmojiSearch.xm（`WCGFrzItem`、`WCGFrzHookOne`、`WCGFrzAdd`、`WCGFrzTableIn`、`WCGFrzRelease`、`WCGFrzObs`、`WCGEmojiFrzOn`、`WCGFrzDoClose`、`WCGEmojiFrzClose`；`WCGEmojiQuietEnd` 和 `onLongPress:` 各加一处调用） |

- 文件：只改 `src/EmojiSearch.xm`、本文件。没有新 %hook / 新键 / 新 tag；新运行时钩子见上（第一次长按表情时装）；新通知观察者：键盘 will/did show/hide、will change frame（第一次长按时注册）。
- **猜的**：微信靠改容器 / MMInputToolView 自己的 frame / center / transform 让输入栏跟键盘（如果它改的是更上层父视图或用 layer，冻不住——看 `blk=0` 而录屏还在动）；聊天表格类不是 UI 开头（是 UITableView 本身就 `table=skip:UITableView`，表格不冻）；无感流程收面板时点表情按钮会让输入框回到第一响应者（不行的话 close 里再 become）。
- **下次诊断要看**：`emoji freeze on kb=0|1 kbVis= bar={{0,y},{w,h}} cont=InputToolContainerView{…} tool=MMInputToolView{…} table=<类>{{0,inset},{0,offset}} super=<容器父视图类> on=1`；`emoji freeze close why=back to chat|back kb= act=become|resign|- kbVis= wait=`；`emoji freeze off reason=didShow|didHide|timeout 0.35|kb already down|chat gone|no sheet 3s dy=<放开时微信想要 − 冻住的 y，应≈0> blk=<挡掉的设置次数，应 > 0> anim=<要动画的对象数，应 0>`。`cont=nohook:` / `skip:` = 类没钩上（回传）；`blk=0` 且输入栏还在跟键盘动 = 微信动的不是这几个对象（回传 `super=`）；`dy` 很大且 anim > 0 = 放开时有一段动画（不是跳）。录屏：开 / 关搜索页时输入栏不动；原来键盘开着关搜索页后键盘回来。

## 0.1-2m（版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2l `0c1acbd`）
起因：真机诊断 cb6ab5e6a007 + 录屏 20-18-23——0.1-2l 冻错了对象：`emoji freeze on … cont=none tool=MMInputToolView{{0,0},{440,956}}`，MMInputToolView 是铺满屏的容器，升降的是它的**子孙** `InputToolContainerView`（`{{0,866},{440,90}}` → 开表情面板 `{{0,514},{440,442}}` / 搜索页 `{{0,552},{440,404}}`）；0.1-2l 往上找所以 `cont=none`，`blk=8–12` 全挡在不动的对象上。无感流程先在聊天页开 EmoticonBoardView（这一步把输入栏顶上去），再点「搜索表情」，关时 `collapse=btn+resign` 收面板。一个提交，本地 `-Werror` 编过并链接。

| 项 | 内容 | 位置 |
|---|---|---|
| 找对容器 | `WCGEmojiFrzOn`：在 MMInputToolView 的子孙里（≤ 6 层广度优先）找类名含 `InputToolContainer` 的（`via=desc`）；兜底：输入框（`WCGFindInputTextView`）/ 表情按钮往上、父视图是 MMInputToolView 的那一层（`via=tv|btn`）；再兜底 0.1-2l 的往上找（`via=anc`） | src/EmojiSearch.xm `WCGEmojiFrzOn` |
| 中间层也冻 | 表情按钮 / 输入框到容器之间（不含两端，各 ≤ 4 层，跳过铺满屏的）也装同一套 setFrame/setCenter/setBounds/setTransform 冻住（role 2）；MMInputToolView（role 0）、表格 inset/offset（role 3）照旧。容器（role 1）放第一个，放开时 `dy` 按它算 | 同上；`WCGFrzItem.role`、`WCGFrzAdd(v, scroll, role)` |
| 钩子 | 槽位 16 → 32；`WCGFrzHookOne`：父类已钩且子类没自己覆盖（`class_getMethodImplementation == rep`）算已管到，不再报 `nohook:` | `WCGFrzHookOne` |
| 面板一直藏着 | `WCGEmojiQuietEnd` 收完面板时如果还冻着：面板不恢复 alpha，交给冻结（`gWCGFrzBoard` / 原 alpha），冻结计时器每 0.1 秒保持 alpha 0；`WCGFrzRelease` 放开后（面板已收起）不带动画恢复原 alpha。不用 `hidden`（收面板逻辑看 `p.hidden` 判断已收） | `WCGEmojiQuietEnd`、`WCGFrzObs tick`、`WCGFrzRelease` |
| 放开 | 照 0.1-2l：恢复原键盘状态，微信最后想要的值 ≠ 冻住的才按键盘曲线动画 | `WCGFrzRelease` |

- 文件：只改 `src/EmojiSearch.xm`、本文件。没有新 %hook / 新键 / 新 tag。
- **猜的**：微信靠改 InputToolContainerView 自己的 frame/center 升降（诊断里它 y 和高度一起变，像 setFrame）；面板在容器里面，容器冻成 90 高时面板落在屏幕下方，加上 alpha 0 看不到；按钮 → 容器之间的层（输入栏条 `{{0,0},{440,56}}`）类名不是 UI 开头才钩得上（是就 `skip:`，无妨，它在容器里 y=0 不动）。
- **下次诊断要看**：`emoji freeze v2 on kb= kbVis= bar=<容器窗口坐标，应 {{0,866},{440,90}}> cont=InputToolContainerView{{0,866},{440,90}} via=desc mids=<类{frame},…> tool=MMInputToolView{…} table=… on=1`；`emoji freeze v2 off reason= cont=<放开时容器类 frame，应仍 y=866> blkCont=<应 > 0> blkMid= blkTool= blkTable= board=restored|none|gone dy=<应≈0> anim=<应 0>`；同一轮里 `chat input grow v3 … super=InputToolContainerView{{0,866},{440,90}}`（不再出现 514 / 552）。`cont=none` / `nohook:` / `skip:` = 没冻上（回传）；`blkCont=0` 而录屏输入栏还在动 = 微信动的是 layer / 约束（回传）。录屏：长按到关搜索页，输入栏和消息都不动，面板全程看不到。

## 0.1-2n（代码优化轮；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2m `ca1d531`）
用户要求：整体优化、删冗余、提流畅度和性能、省资源，**每个功能、样子都和 0.1-2m 一样**。做法：很多个小的、行为不变的提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。没有新开关 / 新键 / 新 tag / 新 %hook；设置行、键名、默认值、调好的数值都没动。设备证实过的难路（气泡 / 退群颜色 v2 钩子、表情冻结、输入栏长高 / 触摸转发、置顶横幅、搜索面板截图 / 盖图流程、右边缘返回）只做纯机械的同义替换。

### 审计（第 1 步，动手前）
**死代码**
- `kWCGKeySortDiag`（`WCGlowSortDiag`）：0.0-5 起「复制排序诊断」入口已删，没有任何地方再读它，但还在写——`MMMenuController setTargetRect:inView:`（**每次长按菜单**：读出 ≤4000 字、拼一行、`WCGSetPref` 写回 → cfprefs 写盘 + 全部开关缓存代号失效）、恢复原顺序、拖动排序 `WCGSortMove` / 时间条 `WCGSortMoveBar`（各拼一整段诊断，`WCGSortMove` 还 `class_copyMethodList` 列 CMessageMgr 候选方法）。全部只写不读。
- `WCG.h` 里 `WCGTabWidthPctGet / WCGTabHeightGet / WCGTabBottomGet` 三个原型：0.1-2g 用户删了 tab 悬浮玻璃后没有定义也没有调用。`src/TabGlass.xm` 只剩一行注释 + import。
- `WCGTags.h` `kWCGTagLeaveOverlay`（9483）：0.1-2c 起不再创建，没有任何引用（数值区间都是写死的数字，不靠这个名字）。
- `kWCGKeyLeaveProfileLearn`（`WCGlowLeaveProfileLearn`）：0.1-2c 起不读不写，存过的学习结果一直留在微信的偏好里。
- 编译器层面：`-Werror -Wunused-function` 已保证没有没人调的 static；目标文件重定位表核对：所有导出函数都有引用。

**重复 helper**
- 颜色：`WCGColorHex`（Bubble）≡ `WCGLeaveHexOf`（LeaveMonitor）一字不差；`WCGHexColor`（Bubble，严格：正好 7 位、扫描失败 nil）与 `WCGLeaveHexColor`（LeaveMonitor，宽松：≥7 位、扫描失败当 0）。
- 从视图找聊天页（响应链上第一个 `BaseMsgContentViewController`）：`WCGEmojiChatOf`、`WCGPillChatVC`、`WCGSortChatVCForView`、`WCGCGChatOfTool` 后半、QuoteLocate 两处、MsgActions 一处，各自 `NSClassFromString`。
- 响应链上第一个 UIViewController：ChatGlass 两处（含聊天表格每帧布局的 `WCGChatGlassTableTick`）、LeaveMonitor、SearchChatEmbed、Settings。
- 往上找 `MMInputToolView`：`WCGPlusToolOf` ≡ `WCGEmojiToolOf`。
- 往上找 UITableView：`WCGBubbleTableOf`、Sort / QuoteLocate 里的循环。
- 液态玻璃效果：`WCGLiquidGlassEffect`（Settings）、`WCGBubbleGlassMake`、QuoteLocate「回原位」按钮各自 `NSClassFromString(@"UIGlassEffect")` + `effectWithStyle:`。

**热路径**
- 消息 cell 每次 layoutSubviews（`CommonMessageCellView`，滚动时每帧多次）：`WCGBubbleApplyEx` 每次 `NSStringFromClass` + `containsString:@"AppFile"`；`WCGMediaCornerApply` 每次 `NSStringFromClass` 判断图片；`WCGApplyCellExtras` 开着「快速定位 / 引用圆角」时每次广度遍历 ≤400 个子视图、每个都 `NSStringFromClass` + 不分大小写查找，队列 `removeObjectAtIndex:0`（O(n)）；圆角头像每次无条件写 cornerRadius / masksToBounds（头像和它的子视图）。
- 诊断环：满 40000 字后每记一行都把整段前移（`deleteCharactersInRange` 头部）。
- `WCGCGOverlay` 1 秒标题 / 头像 / 未读计时器：离开窗口会停，但 App 在后台（微信常驻后台）时照跑。
- `UIButton layoutSubviews`（新消息胶囊玻璃开着时）：每次无条件写玻璃 cornerRadius。
- 偏好：读取函数早已缓存（0.0-8 `WCG_PREF_CACHED`）；唯一的失效风暴源是上面的排序诊断写盘。
- 已经合理、不动的：光标轮询只在编辑时跑；排序 0.1 秒看门狗只在多选时；面板 / 卡片 CADisplayLink 只在面板开着时（后台不触发）；置顶 / 细线滚动兜底已 0.25 / 1.5 秒节流；表情无感 / 冻结计时器是短流程（设备证实的难路，不碰）。

### 做了什么（第 2–5 步，每步一个提交，每个提交 `-Werror` 编过并链接）
| 步 | 内容 | 位置 |
|---|---|---|
| 2 删死代码 | 排序诊断 `WCGlowSortDiag` 全部写入删掉：长按菜单（`MMMenuController setTargetRect:inView:` 里读 ≤4000 字 + 拼 + `WCGSetPref`，`cleaned` 计数随之去掉，`WCGSortCleanStaleShift` 照调）、恢复原顺序弹窗、`WCGSortMove` / `WCGSortMoveTime` 里的整段诊断字符串（`err` 逻辑、写库、写内存、挪数组一行没动；`WCGSortMove` 的 CMessageMgr 方法列表、只给诊断用的 `moved` 去掉；时间条那支 `moved` 还管 `err` 留着；`WCGSortWriteTimes` 照调，返回值不再用）、只给诊断用的 `gWCGSortModeVia`、`kWCGSortDiagKey` 常量和 WCG.h extern。`WCG.h` 删三个没有定义的 `WCGTab*Get` 原型；`WCGTags.h` 删 `kWCGTagLeaveOverlay` 名字（注释留 9483 不复用）；删只剩注释的 `src/TabGlass.xm`（Makefile 按通配符收文件）。`%ctor` 清掉存过的 `WCGlowSortDiag`、`WCGlowLeaveProfileLearn`（键宏都留着，迁移表照旧） | src/Menu.xm、src/Sort.xm、Tweak.xm、WCG.h、WCGTags.h、WCGKeys.h |
| 3 合并 helper | Common.xm 末尾新共用：`WCGClsBaseMsgVC` / `WCGClsInputTool`（类查找缓存，只缓存找到的；全部 `NSClassFromString(@"BaseMsgContentViewController" / @"MMInputToolView")` 换成它们）、`WCGChatVCOfView`、`WCGOwnerVCOf`、`WCGInputToolOfView`、`WCGTableAbove`、`WCGColorHexString`、`WCGColorFromHex(hex, strict)`（strict = 原气泡规则；NO = 原退群规则，设置页取色器预选也用它，长度先核对 = 7 照旧）、`WCGClassNameHas`、`WCGGRFireTargets`；`WCGLiquidGlassEffect`（Settings.xm）去掉 static 给气泡玻璃 / 「回原位」按钮用（「回原位」的 `glassCls` 判断剪裁照旧留着）。删掉的本地副本：`WCGColorHex`、`WCGHexColor`（Bubble）、`WCGLeaveHexColor`、`WCGLeaveHexOf`（LeaveMonitor）、`WCGEmojiChatOf`、`WCGEmojiToolOf`（EmojiSearch）、`WCGPillChatVC`（Pill）、`WCGSortChatVCForView`（Sort）、`WCGPlusToolOf`（InputBar）、`WCGBubbleTableOf`（Bubble）；QuoteLocate 两处、MsgActions 一处、`WCGCGChatOfTool` 后半的响应链循环；ChatGlass 两处、LeaveMonitor、SearchChatEmbed、Settings、InputBar 的「第一个 UIViewController」循环；ChatGlass `WCGCGFireTapGR` / EmojiSearch 点按里的 `_targets` 调用体；UIKitHooks 三段一样的结果表格处理 → static `WCGResTableChanged` | src/Common.xm 末尾、WCG.h 末尾、各调用文件 |
| 4a 消息 cell 布局 | 47 处 `[NSStringFromClass([x class]) containsString:/rangeOfString:@"常量"]` → `WCGClassNameHas([x class], @"常量", opt)`（按类指针缓存结果，同样的 `[x class]`，结果一样；含气泡 `AppFile`、图片圆角 `ImageMessageCellView`、引用块 `Refer`（不分大小写）、`WCGMediaCellClass`）；`WCGApplyCellExtras` 引用块广度遍历按下标出队（同顺序、同 400 上限）；圆角头像（头像 + 子视图）、引用块圆角（cornerRadius / cornerCurve / masksToBounds）、新消息胶囊玻璃（`UIButton layoutSubviews`）的圆角值一样就不写 | src/MiscUI.xm、src/Bubble.xm、src/Pill.xm 等 12 个文件 |
| 4b 诊断环 | 内存环多出 8000 字才裁（不再每记一行就把 40000 字前移），写盘 / 快照前先裁到 40000，文件和复制 / 导出内容不变；每行少建一个临时字符串（nil / 非字符串照旧按 `%@` 转） | src/Diag.xm |
| 4c 后台 | `WCGCGOverlay` 1 秒计时器（标题 / 头像重试 / 未读数）、平滑光标 0.05 秒轮询在 App 后台时直接返回（离开窗口 / 结束编辑照旧停，回前台下一拍照常） | src/ChatGlass.xm、src/InputBar.xm |

### 钩子核对（第 5 步）
- `%hook` 方法：编译后 `_logos_method$…` 符号集合（去掉 block 编号）0.1-2m 和 0.1-2n **完全一样**（`/workspace/work/out/wcglow-0.1-2n/logos-before.txt` / `logos-after.txt`）。`%hook` 块 37 个不变。
- 运行时钩子调用点（`MSHookMessageEx` / `MSHookFunction` / `class_addMethod` / `method_setImplementation`）：20 处，逐行一样。**没有删掉任何钩子**。
- 设置行：行表里 tag / key / 标题串前后 md5 一样；`WCGKeys.h` / `WCGTags.h` 只改了注释和一个没人用的 tag 名字。

### 故意没动的（风险大或要真机才能证实）
- 偏好缓存的兜底失效（`NSUserDefaultsDidChangeNotification` 只要微信自己写任何偏好就让全部开关缓存重读）：要么每次通知把 ~90 个键全读一遍比对（不一定更省），要么去掉兜底（外部改键就不马上生效）——都不是零风险，没做。
- 表情无感打开 / 冻结的 0.05 / 0.1 / 0.25 秒计时器（最长 30 分钟保险）：设备证实过的难路，按要求不碰；理论上搜索页开很久时它们一直跑。
- 置顶横幅 0.25 秒、细线 1.5 秒滚动兜底，输入栏长高 / 触摸转发、气泡 / 退群颜色 v2 钩子、搜索面板截图流程、右边缘返回：只碰了同义替换（类名缓存、共用 helper），逻辑和时机没动。
- 退群提示 cell 布局（退群监控开着时所有表格 cell 都进 `WCGLeaveTipCellApply`）的消息视图查找没加缓存：缓存后「第一个符合的视图」可能变，要真机核对。
- `WCGHideHairlinesIn` 每次 cell 布局 3 层遍历（移除分割线开着）、`WCGCGToolOf` / `WCGChatToolOf` 两个规则略不同的输入栏查找：没合并 / 没缓存（规则不同，合了就不是同义）。
- 用户删掉的 tab 悬浮玻璃留下的 `WCGlowTabGlass` / `TabWidthPct` / `TabHeight` / `TabBottom` 存值没清（用户可能把功能加回去）。
- 诊断：日志一直开着（内存环），没有「关」的状态，所以没加惰性格式化宏；长内容早已按「详细诊断」和计数器门控。

### 下次真机看什么
- 行为应和 0.1-2m 完全一样。重点点一遍：长按消息菜单（距离补偿、复用 / 小丑）、拖动排序 + 恢复原顺序、快速定位引用 / 回原位、圆角头像 / 引用圆角 / 图片圆角、气泡玻璃 + 文件卡片、新消息胶囊玻璃、聊天页浮层标题 / 未读数 / 头像（进后台再回来 1 秒内刷新）、平滑光标、退群提示颜色、长按表情搜索、「+」长按 / 左滑。
- 诊断：复制 / 导出的诊断仍是最后 40000 字。


## 0.1-2o（新功能轮；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2n `d9ed694`）
用户要求：聊天记录卡片 / 音乐卡片 / 引用块换液态玻璃、引用「回复」箭头、每条消息显示时间。5 个新开关**全部默认关**，都在设置页「聊天页」组、挨着气泡 / 引用那几行，自动进诊断开关列表（`WCGSwitchStatesString` 从行表取）。每个功能一个提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。设备证实过的难路（气泡 / 退群颜色 v2、表情冻结、输入栏长高、置顶横幅、搜索面板、右边缘返回、文件卡片玻璃）**一行没改**；唯一挂钩点是 `src/Sort.xm` `%hook CommonMessageCellView layoutSubviews` 末尾加三行调用（`WCGCardGlassApply` / `WCGQuoteDecorApply` / `WCGMsgTimeApply`，各自 `@try`）。没有新 `%hook` / 运行时钩子。

**没有微信头文件 dump**：仓库 / 工具链里只有 `WeChatHeaders.h`（手写的那几个类），没有 8.0.80/81 的完整头文件，所以卡片 cell 类名没法从头文件证实。做法：认卡片先看类名、再看消息内容（下表），每个功能第一次遇到都记一次 cell 视图树 3 层 + 候选 ivar（`WCGDiagViewDump`），认不到 / 找不到底就什么都不动（fail-safe）。

| 开关 | tag | 键 | 文件 / 入口 | 用了什么（可信度） | 视图 tag |
|---|---|---|---|---|---|
| 聊天记录卡片玻璃 | 68 | `WCGlowFwdGlass` | src/CardGlass.xm `WCGCardGlassApply` | 认卡片：cell 类名含 `Record`（不含 Voice）**猜的方向**；否则 `vm.messageWrap`（头文件 + 设备证实）的 `m_uiMessageType == 49` 且 `m_nsContent` 里 `<appmsg` 后第一个 `<type>` = 19（字段在 WeChatHeaders.h；19 是公开的 appmsg 类型号，**本机没核对**），结果按 wrap 缓存。藏底：照文件卡片（设备证实 `via=content:AppFileMessageCellContentView bg=1 cardCls=YYAsyncImageView`）——类名含 ContentView ≥120×40 的内容视图、兄弟里类名含 ImageView 重合 ≥80% 的底图 `WCGPinInvisible`；没有就 `getBgImageView` 去尖角 5.5pt；卡片区里 ≥85% 的整块底（没子视图的 ImageView 钉隐身 / 有底色的 `WCGPinClearBg`，文字类不碰）。玻璃 `WCGLiquidGlassEffect`，插在最底下底图下面，圆角 = `WCGBubbleCornerRadius()`，玻璃区 = 内容视图 ∩ 底图并集 | 9492 `kWCGTagFwdGlass` |
| 音乐卡片玻璃 | 69 | `WCGlowMusicGlass` | 同上 | 认卡片：类名含 `Music` **猜的**；否则 type 49 + appmsg type 3 / 76（**没核对**，76 是新版音乐分享卡片的号，设备诊断 `apptype=` 回传）。藏底同上，封面色底若是底图 / 整块底色就会被藏，封面（小方图）、歌名、歌手、播放键、卡片外的来源行「QQ音乐」不动 | 9493 `kWCGTagMusicGlass` |
| 引用液态玻璃 | 70 | `WCGlowQuoteGlass` | src/QuoteDecor.xm `WCGQuoteDecorApply` → `WCGQuoteGlassApply` | 引用块 = cell 里第一个类名含 `Refer` 的视图（同 MiscUI 快速定位 / 引用圆角的规则，设备见过 `refer view=MMInputMsgReferView`），弱引用缓存在 cell（`WCGWeakBox`）。灰底 = 引用块自己的底色或 2 层内铺满它的视图（没子视图的 ImageView 钉隐身 / 底色锁透明），**哪个是灰底没在本机证实**——一个都没有就不放玻璃、记树。玻璃插在引用块 index 0，不接触摸，圆角 = 气泡圆角（≤ 高/2，和引用圆角同值） | 9494 `kWCGTagQuoteGlass` |
| 引用「回复」箭头 | 71 | `WCGlowQuoteArrow` | 同上 → `WCGQuoteArrowApply` | 气泡区 `WCGMsgCellBubbleRect`（getBgImageView，看得见或被钉隐身；没有用 `m_bubbleBorderFrame`），头像 `getHeadImageView`（头文件），左右按 `isSender`（头文件）。竖线在气泡 / 引用块外侧 6pt（不进头像），从 `max(气泡中线, 气泡底 − 12)` 往下到引用块 `上边 + min(高/2, 12)`，圆角 3 拐向引用块，箭头尖进引用块 5pt；颜色 = 引用块里第一个有字的 UILabel / UITextView 的 textColor，拿不到 `secondaryLabelColor`；「回复」9pt 放竖线外侧，碰头像挪到头像下面（≤ 横线下 6pt），放不下不显示字。容器加在 cell 上、`userInteractionEnabled NO`，签名（气泡 / 引用 / 头像区、左右、深浅、颜色）没变不重画；引用块不在气泡下面（上边 < 气泡底 − 4）不画 | 9495 `kWCGTagQuoteArrow` |
| 消息显示时间 | 72 | `WCGlowMsgTime`（+ `WCGlowMsgTimePos` 0/1/2、`WCGlowMsgTimeFormat`、`WCGlowMsgTimeColor`、`WCGlowMsgTimeFontSize`） | src/MsgTime.xm `WCGMsgTimeApply` | `vm.messageWrap`（头文件，防撤回 / 排序在用）的 `m_uiCreateTime`（KVC；排序 / 快速定位设备上已读写）——**可信**。位置：消息旁边 = 气泡底边外侧（对方右 / 自己左，让开「已撤回」标签，放不下贴气泡下面）；头像上方 / 下方 = 头像水平居中，碰到 3 层内有字的 UILabel（发送人名字）往上 / 往下让。formatter 按格式缓存（≤8）；标签每 cell 一个复用，同时间同格式不重格式化，frame 一样不写；系统消息（类名含 System）、ChatTimeCellView 不碰 | 9496 `kWCGTagMsgTime` |

- 设置行（`src/Settings.xm` `WCGSettingsSections`「聊天页」组）：气泡液态玻璃下面 68、69；引用圆角下面 70、71、72 + 「消息时间位置 / 格式 / 颜色」三个 nav（`wcgShowMsgTimePosPicker` / `wcgShowMsgTimeFormatPicker`（HH:mm、HH:mm:ss、M月d日 HH:mm、yyyy-MM-dd HH:mm + 自定义…）/ `wcgShowMsgTimeColorPicker`（自动 + 退群颜色那 8 个预设 + 系统取色器，保存走 `wcgSaveBubbleColorFromPicker:`，加了 `WCGlowMsgTime` 前缀的重排））+ 「消息时间字号」滑杆 9–16（整数）。依赖 72 的行在 72 关着时变灰。拨 68–72 → `WCGMsgCellsRelayoutVisible()`。
- 共用小工具（src/CardGlass.xm，WCG.h 末尾声明）：`WCGDiagOnChange(key, line)`（同一个 key 只记一次，记住 200 个）、`WCGDiagViewDump(title, root, rel)`（一次性：子视图树 3 层 ≤60 个 + 名字含 view/bg/content/refer/time/label/music/record 的对象型 ivar 和值的类，≤3000 字）、`WCGMsgCellWrap`、`WCGMsgCellIsSender`、`WCGMsgCellBubbleRect`、`WCGMsgCellsRelayoutVisible`。
- 换回：每个功能把动过的视图记在 cell 上（`NSMapTable` 弱键 → `pin` / `bg` / 原底色），开关关掉、cell 复用成别的消息、找不到卡片 / 灰底时全部换回、玻璃拿掉；箭头 / 时间标签藏起来留着复用。
- 叠放顺序：箭头容器 / 时间标签只在 cell 最上面是微信自己的视图时才 `bringSubviewToFront`（和「已撤回」标签、彼此不抢，免得每次布局来回换顺序）。
- 性能：都只在消息 cell 布局时跑，没有计时器；开关全关时各入口第一行就返回（有记录才先换回）。卡片种类按 wrap 缓存（只解析一次 XML）；引用块弱引用缓存；箭头签名不变不重画；时间不变不重格式化。

### 0.1-2o 诊断（同样内容只记一次；第一次另记一棵树）
- `fwd glass cls=<cell 类> via=content:<内容视图类> bg=<n>|bgimg:<类>|- apptype=<n> ok=1|0 self= frame=`；`card glass dump kind=fwd apptype= cls=…`（树 + ivars）。
- `music glass cls= bg=<同 via> fills=<藏掉的整块底个数> apptype= ok=`；`card glass dump kind=music …`。
- `quote glass cls=<引用块类> bg=<n>（pin= clear=）ok=1 frame=`；`bg=0 ok=0` + `quote decor dump why=glass no bg`。
- `quote arrow side=L|R ok=1 label=side|belowAvatar|none col=label|textview|fallback refer=<类> bubble= quote= avatar= x= y0= y1=`；`ok=0 why=nobubble|overlap|noroom` + `quote decor dump why=arrow …`。
- `msg time via=vm.messageWrap field=m_uiCreateTime pos=0|1|2 ok=1 side=L|R cls=<cell 类> text= frame= bubble= avatar=`；`ok=0 why=nowrap|zero|nobubble` + `msg time dump why=`。

### 0.1-2o 风险 / 要真机看的
- 卡片类名、appmsg 类型号没证实：`fwd glass` / `music glass` 一行都没有 = 没认到（回传 `card glass dump` 不会出现；需要聊天记录 / 音乐消息时 cell 的类名——可以临时开一下引用 / 时间看 `msg time … cls=`）；`ok=0` = 认到了但没找到底（回传 dump 树）。
- 音乐卡片的封面色底如果不是底图 / 整块底色（比如画在 layer contents 或渐变层上），玻璃会垫在它下面、看不到效果（`ok=1` 但截图没变 → 回传 dump）。
- 引用块灰底位置没证实（`bg=0` → 回传 dump）；引用圆角（tag 50）同时开着没问题，圆角同值。
- 「回复」字在头像那一列：头像下面空间够才显示；单行气泡 + 单行引用时大多 `label=belowAvatar`。引用块离气泡很近（< 6pt 竖线）不画。
- 时间「头像上方」会伸进 cell 上边距，前一条消息很近时可能和它的内容挨着；「消息旁边」在很宽的气泡（接近满屏）旁放不下时贴到气泡下面，可能碰到下一条消息。
- 时间颜色只有一个（不分深浅）；自动 = 次要文字色（自动跟深浅）。

## 0.1-2p（修补 + 1 个新设置；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2o `17b9841`）
依据设备诊断 `WCGlow-0.1-2-diag-e787cc49bf70.txt` + 截图 IMG_2908–2912。4 个功能提交 + 本文档提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。设备证实过的难路（气泡 / 退群颜色 v2、表情冻结、输入栏长高、置顶横幅、搜索面板、右边缘返回、文件卡片玻璃）**没改**。新挂钩点只有一处：`src/Sort.xm` 已有的 `%hook ChatTimeCellView layoutSubviews` 末尾加一行 `WCGSysTimeApply(self)`（`@try`）。没有新 `%hook`，没有盲调私有方法（getter 都先 `respondsToSelector` / 查方法签名，其余只读 ivar）。

| 项 | 文件 / 函数 | 改了什么 | 可信度 |
|---|---|---|---|
| 1a 气泡区 | src/CardGlass.xm `WCGMsgCellBubbleRectEx(cell, &via)`（`WCGMsgCellBubbleRect` = Ex(cell, NULL)，箭头 / 时间都用它） | 设备：视频 cell `bubble={{0,0},{131,220}}`（getBgImageView 不在 cell 树里，convertRect 退化）。现在：① getBgImageView 必须 `isDescendantOfView:cell`、换算后不贴 (0,0) → `via=bg`；② cell ivar（类链到 UIView）名字含 emoticonview / imageview / thumb / videoview / contentview / picview、不含 head/bg/mask/bottom/icon/sending/state/status/avatar/tag/flag/play/sight/blur/source/reply/refer/name/label/select/check/progress/loading/warn 的，在 cell 树里、祖先链都看得见、≥30×30、宽 < cell 85%、不是 / 不包头像、不是我们的视图（tag 9400–9599）→ 取最大 `via=ivar:<名>`（表情 = `m_emoticonView` 132×132，dump 证实存在）；③ 视图树 5 层内类名含 Emoticon/Thumb/Video/ImageView（不含 Head）≥40×40 → `via=tree:<类>`；④ `m_bubbleBorderFrame` → `via=borderFrame` | 表情：高（ivar 名 / 尺寸来自 dump）；视频 / 图片：中（ivar 名没见过，靠名字规则 + 视图树兜底） |
| 1b wrap 来源 | src/CardGlass.xm `WCGMsgCellWrapEx(cell, &src)`（`WCGMsgCellWrap` = Ex(cell, NULL)，卡片玻璃也用）、`WCGMsgCellViewModel`、`WCGMsgCellWrapDump` | 顺序：`vm.messageWrap` → `cell.getCurrentMessageWrap`（respondsToSelector；Common.xm 一直在用）→ cell 里类型编码 `@"CMessageWrap"`（含子类）的 ivar → vm 里同类型 ivar → vm 名为 m_msgWrap/_msgWrap/msgWrap/m_messageWrap/_messageWrap/messageWrap 的 ivar → vm `msgWrap` getter（respondsToSelector + 方法 2 参数且返回 `@`）；结果都核对 `isKindOfClass:CMessageWrap`。vm 本身：`cell.viewModel`，nil 时取 cell 里 `BaseMessageViewModel` 类型的 ivar。ivar 查找按类缓存 | 中：诊断里表情 cell 既有 `why=nowrap` 也有 `why=nobubble`（后者说明 wrap 有时拿得到，nowrap 可能是 cell 复用时数据还没设）；下一份诊断的 `msg time src=` 会说明走了哪条 |
| 1c 消息旁边位置 | src/MsgTime.xm | 位置公式不变（区底边外侧 4pt），区换成 1a 的结果，所以图片 / 视频 / 表情的时间贴着可见内容。碰到「回复」箭头外框（`WCGQuoteArrowRectInCell`）就上 / 下让开，上下放不下横向挪出 | 高（依赖 1a） |
| 2 系统时间 | 键 `WCGlowSysTimeMode`（0 不改默认 / 1 隐藏 / 2 移除）；src/MsgTime.xm `WCGSysTimeMode` / `WCGSysTimeApply`；设置行「系统时间」（引用 / 消息时间那几行下面，`wcgShowSysTimeModePicker` action sheet） | 隐藏：ChatTimeCellView 直接子视图 `WCGPinInvisible`（钉不了 alpha 0 记原值），行高不变；改回 0 换回。**移除 = 隐藏**：repo 里没有证实过的时间条行高路径（没 hook 过 `BaseMsgContentViewController tableView:heightForRowAtIndexPath:`，没用过 ChatTimeViewModel 的量高方法），按规矩不盲调，另记一次 `sys time remove dump`。`WCGMsgCellsRelayoutVisible` 现在也给 ChatTimeCellView `setNeedsLayout` | 隐藏：中高（ChatTimeCellView hook 设备在用，子视图结构没 dump 过）；移除：**只是隐藏** |
| 3 引用块 + 箭头 | src/QuoteDecor.xm `WCGQuoteShiftApply` / `WCGQuoteShiftRestore` / `WCGQuoteFitChildren`、`WCGQuoteArrowApply`、`WCGQuoteArrowRectInCell` | 箭头开着（71）时引用块缩短 22pt（`kWCGQuoteShift`）：对方消息左边右收、自己的右边左收；引用块上记 @[原, 设] frame，当前 ≈ 设 = 已缩，否则当新原 frame；宽 −22 < 60 不缩。超出新宽的子视图（直接子视图 + 铺满容器再一层）：铺满的收宽、文字类收宽（保留原右边距，<16 不动）、其它（缩略图）左移；原 / 设记在引用块 `NSMapTable`，箭头关掉 / 换了引用块换回。箭头「[」：起点 = 气泡可见边（via=bg 时去尖角 5.5pt）、`ys = max(气泡中线, 气泡底 − 16)`；竖线 x = 边外 8pt（不进头像，头像边 + 2）；拐进 `y1 = 引用块上边 + min(高/2, 22)`，箭头尖 = 引用块边外 1pt、两笔 ≤4pt；圆角 3。「回复」9pt 在括号里（竖线 +3 到箭头尖 −4 之间），横线上方，碰气泡改横线下方，宽不够 / 碰头像不显示。外框（路径 + 字）记在容器上给消息时间让开 | 几何：中（按 diag 里的气泡 / 头像坐标推的，没真机看）；引用块内容收窄：中低（内容怎么排没 dump 过，引用圆角 50 开着时 masksToBounds 会兜住溢出） |
| 4 音乐卡片 | src/CardGlass.xm `WCGCardSeenDiag`、`WCGCardKindOf`（放宽）、`WCGCardLooksMusic` / `WCGCardColorFill` / `WCGCardMusicSourceRow`、`WCGCardGlassPlaceFill` | 认：类名含 Music；type 49 + appmsg type 3 / 76 / **92**；**内容里有音乐专有 XML 标签**（`<musicurl` `<musicShareItem` `<songalbumurl` `<songlyric` `<musiclowbandurl`）；**按样子**（type 49 或没 wrap 且类名含 App，排除 AppFile/Emoticon/Voice）：卡片下方有文字含「音乐」/Music 的 UILabel + 卡片区内 ≥85% 的非灰整片底（底色饱和度 ≥0.12，或没子视图的图 / 模板图 tintColor / layer.contents CGImage 的 1×1 平均色饱和度 ≥0.12，按图缓存），每条消息最多试 6 次。放：先走原来的内容视图 / 底图路径；都没找到 → `fill:` 兜底（那块整片底：底色锁透明 / 图钉隐身，玻璃同区，是 getBgImageView 时去尖角 5.5pt）。只有来源行或内容带 music/音乐字样但没整片底 → 一次 `card glass dump kind=music-cand`，不改 | 认：中（XML 标签 / 样子规则都没在本机核对；下一份 `cell seen` 会给出真类名和 apptype） |

### 0.1-2p 诊断前缀（同样内容只记一次）
- `msg time src=<wrap 来源> via=<bg|ivar:名|tree:类|borderFrame> pos= ok=1 side= cls= text= frame= bubble= avatar=`；`ok=0 why=nowrap|zero|nobubble`；全拿不到 wrap 一次 `msg time wrap dump cell= vm=`（vm ivar 名:类型 + cell 里类型含 Wrap/Model 的 ivar）。
- `sys time mode=1|2 via=hide|hide(no proven height path) ok= subviews= pinned= cls= frame=`；mode 2 一次 `sys time remove dump (height/size/measure methods):`（±ChatTimeViewModel / ±ChatTimeCellView 名字含 height/size/measure 的方法 + 类型编码）。
- `quote shift side=L|R d=22 ok=1 fixed=0|1 n= orig= set= refer=`；`ok=0 why=narrow`。
- `quote arrow side=L|R ok=1 label=above|below|none col= refer= bubble=(via) quote= avatar= x= edge= tip= ys= y1=`；`ok=0 why=nobubble|overlap|noroom`。
- `cell seen cls= type= apptype= wrap=<src|0>`（68/69 开着时，最多 60 种）；`music looks cls= fill=bg|img:<类>`；`music glass cls= bg=<…|fill:bg|img:类> fills= apptype= ok=`；`card glass dump kind=music-cand apptype= src= fill=0 card=`。

### 0.1-2p 风险 / 要真机看的
- 视频 / 图片：如果 ivar 名不符合规则又没有类名含 Thumb/Video/ImageView 的视图，会退到 `borderFrame`（`via=` 能看出来）。
- 引用块缩短后微信再排版：每次 cell 布局都会核对并重新缩（frame 一样不重复写子视图）；如果微信不重排子视图而引用块换了消息，子视图沿用上次的收窄结果（宽度同才安全）——看 `quote shift fixed=` 和截图的文字是否被切。
- 「回复」在单行气泡 + 单行引用时一般是 `label=above`；引用块离气泡 < 8pt 竖直距离时不画箭头（`why=noroom`）。
- 系统时间「移除」目前**只隐藏**，行高还在；下一份 `sys time remove dump` 若给出 ChatTimeViewModel 的量高方法再做真收起。
- 音乐按样子认依赖来源行文字是 UILabel（MMCPLabel 是 UILabel 子类，见过）；红包 / 转账等橙色卡片没有「音乐」来源行，不会被误认。

## 0.1-2q（修补轮；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2p `9b99c26`）
依据设备诊断 `WCGlow-0.1-2-diag-726cef0e5aa7.txt` + 截图 IMG_2913（对方引用右边文字被切）/ IMG_2914（自己引用文字在箭头旁被切）。4 个功能提交 + 本文档提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。设备证实过的难路（气泡 / 退群颜色 v2、表情冻结、输入栏长高、置顶横幅、搜索面板、右边缘返回、文件卡片玻璃）**没改**。新运行时钩子 3 个（都先核对类存在 + 类型编码，走新共用 `WCGHookOwnOrAdd`）：`-[ChatTimeViewModel measure:]`、`ChatTimeViewModel rowHeight`（继承的 → 只在该类 class_addMethod）、`-[TingSharedAudioView layoutSubviews]`。没有盲调私有方法：YYLabel 只用公开的 `textLayout` / `ignoreCommonProperties` / `preferredMaxLayoutWidth`（respondsToSelector + 返回类型核对），其余都是 UIKit 公开 API。

| 项 | 文件 / 函数 | 改了什么 | 可信度 |
|---|---|---|---|
| 共用 | src/CardGlass.xm `WCGHookOwnOrAdd(c, sel, repl, &how)`（WCG.h） | 类自己有这个方法 → `MSHookMessageEx`（how=hook）；继承来的 → 只在这个类 `class_addMethod`，orig = 父类当时的实现（how=add），父类 / 兄弟类不受影响；没有 = missing | 高 |
| 1 引用块不硬切 | src/QuoteDecor.xm `WCGQuoteShiftApply`（重写）、`WCGQuotePlan`、`WCGQuoteNarrowApply`、`WCGQuoteTextKind` / `WCGQuoteLabelCustomDraw` / `WCGQuoteIsYY`、`WCGQuoteTextRelayout`、`WCGQuoteSubRestoreAll`、`WCGQuoteInnerDump` | 设备：`quote shift … fixed=1 n=3`，但截图文字仍按原宽画、被切。现在：第一次每边记 `quote inner dump`（整棵树 ≤5 层 ≤40 个：类 + 父类链、frame（引用块坐标）、隐藏 / alpha / tag、UILabel 的 numberOfLines / lineBreakMode / preferredMaxLayoutWidth / 是否覆写画字 / attr、yy=1、layer contents、clips、文字前 24 字；引用块对象型 ivar）。**narrow**：引用块收 d（22 + extra）后按计划收内容——文字视图保留原左 / 右边距收宽并重排（UILabel 且类链里没覆写 `drawTextInRect:` / `drawRect:` / `textRectForBounds:limitedToNumberOfLines:` / `drawLayer:inContext:` → `NSLineBreakByTruncatingTail` + `preferredMaxLayoutWidth`；UITextView → setNeedsLayout；YYLabel 且 `ignoreCommonProperties` = NO → `preferredMaxLayoutWidth`），重排后核对 `textRectForBounds:limitedToNumberOfLines:` / `sizeThatFits:` 宽 ≤ 新宽；含文字的容器收宽再往里收（≤5 层）；铺满的底收宽；其它（缩略图）保留原右边距左挪（对方消息 = 靠右）。**move（兜底）**：任何文字视图排不了（自定义画字 UILabel 子类 / 不认识的文字类 / 核对没过 / 收到 <16pt / 缩略图没地方）→ 内容全部换回，整块引用块往外挪 `min(d, 余量)`：对方消息右边 ≤ cell 宽 − 气泡左边，自己的消息左边 ≥ cell 宽 − 气泡右边（镜像「气泡最远边」）；余量 <1 → 不动（mode=none）。narrow 过的引用块被微信改回又收不了 → 记住这个原 frame，以后直接 move。原 frame / 原 lineBreakMode / preferredMaxLayoutWidth 记在引用块上，箭头关掉 / 换引用块换回 | 重排路径：中（UILabel 纯子类 / UITextView / YYLabel 可信；MMCPLabel 等若覆写画字就会走 move，下一份 `quote inner dump` + `quote shift … mode=` 说明走了哪条）；move：高（内容不动，不会切） |
| 2 箭头居中 + 字在横线里 | src/QuoteDecor.xm `WCGQuoteArrowApply`（重写几何）、`WCGQuoteShiftWantExtra` | 全部 cell 坐标。起点 ys = 气泡竖直中线（原来 max(中线, 底 − 16)），拐进 y1 = 引用块竖直中线（原来 上边 + min(高/2, 22)）。「[」：气泡可见边（via=bg 去尖角 5.5pt）横出到竖线（边外 8pt，不进头像）→ 圆角拐下 → 横线到引用块边外 1pt，箭头两笔 4pt 以横线为轴对称。「回复」9pt 放在横线中间（拐角后到箭头根之间居中）、竖直居中在横线上，横线在字两边断开各 3pt（─ 回复 →）。横线不够长（< 字宽 + 6 + 4）→ 让引用块再多让 `ceil(差)`（extra 累计 ≤ 8pt，记在引用块上，引用块 d 变了从原样重算一次；微信重排新消息时 extra 清零）；还不够 → 字放横线正上方居中（label=above，不压引用块），碰气泡放下方（below），碰头像 / 出界不显示（none），这几种横线不断。入口里箭头现在先于引用玻璃跑（玻璃按最终尺寸）。外框照旧记在容器上给消息时间让开 | 中高（按 diag 坐标推：对方 / 自己单行气泡 + 单行引用在 narrow 下 extra≈8 后刚好放进；move 下对方消息余量 ≈11pt，多半 label=above） |
| 3 系统时间移除 | src/MsgTime.xm `WCGSysTimeHooksInstall`、`WCGSTHookMeasure`、`WCGSTHookRowHeight`、`WCGSysTimeDiagAsync`；src/Prefs.xm `WCGLazyHooksCheck`；src/Settings.xm `wcgShowSysTimeModePicker` | 设备 dump 证实 `-[ChatTimeViewModel measure:] {CGSize=dd}32@0:8{CGSize=dd}16`（自己的）、`rowHeight d16@0:8`（继承自 BaseChatViewModel）。装：启动时模式 2 / 设置页选「移除」/ 时间条布局兜底，一次。measure: 核对返回 + 参数都是 `{CGSize=dd}` → hook；rowHeight 核对 `d` + 2 参数 → 只给 ChatTimeViewModel add（实现里再核对 isKindOfClass）。模式 2：measure: 调原实现后返回 `(参数宽, 0.01)`，rowHeight 返回 0.01（不用 0，免得「0 = 没量过」被反复重量）；别的模式原样。隐藏子视图那条路照旧。微信缓存行高 → **改模式后重进聊天生效**。钩子可能在后台线程：只做算术 + 读缓存偏好，诊断丢回主线程。Sort.xm 核对：时间节点按类（ChatTimeCellView → viewModel isKindOfClass ChatTimeViewModel）找，不靠 frame；拖动落点用可见 cell 的 minY/maxY 取中点比较，没有除以高度，0.01 高的行不出错（只是时间条本身没法长按拖，移除了也不该能拖）；`WCGSortMoveTime` 只动数组 / 时间值，不看 frame | 中高（方法设备证实存在；行高是否全由这两个方法决定没证实——若还有空当，看 `sys time remove via=` 有没有出现，以及是否还有 `sectionHeight`（dump 里有，BaseChatViewModel 的）参与） |
| 4 音乐卡片去棕底 | src/CardGlass.xm `WCGCardGlassPlaceTing`、`WCGTingOfCell`、`WCGTingTintApply` / `WCGTingRestore`、`WCGTingGlassPlace`、`WCGTingHookInstall` / `WCGTingHookLayout`、`WCGTingDumpOnce`、`WCGCardTingRestoreOfCell`（`WCGCardRestore` 先调它） | 设备：`music glass … bg=fill:bg:UIView ok=1` 但棕色（TingSharedAudioView 里 `UIView bg=998264`，dump 时 0 大小）还在。现在认到音乐卡片且 cell 有 TingSharedAudioView（ivar `_audioContentView` → 视图树 4 层按类）先走 Ting 路：钩 `-[TingSharedAudioView layoutSubviews]`（开关开着第一次用到时装），orig 后：直接子视图里类正好是 UIView、底色看得见、和 bounds 交集 ≥80% → 底色锁透明；UIImageView 交集 ≥80% 且不像封面（宽高比 1±0.15 且高 < bounds 高）→ 钉隐身（钉不了 alpha 0 记原值）；自己底色看得见 → 锁透明，没底色但 layer.backgroundColor 不透明 → 清掉记原值。原值记在 TingSharedAudioView 上，开关关（钩子里）/ cell 换回（`WCGCardRestore`）全部换回。玻璃 9493 在 TingSharedAudioView index 0、区 = bounds、圆角 = 它 / 父视图 cornerRadius，没有用气泡圆角（≤高/2）；这张卡片没有气泡底图（`m_bgImageView=nil`），不去尖角。Ting 路走不通（没这个类 / 太小）照旧走 0.1-2p 的内容视图 / 底图 / fill 路 | 中（子视图上色时机 / 哪个是棕底按 dump 推的；若棕色是 sublayer / 渐变层，`music tint dump` 会列出 sublayers） |

### 0.1-2q 诊断前缀（同样内容只记一次）
- `quote inner dump side=L|R cls= frame= clips=:`（每边一次）；`quote shift side= mode=narrow|move|none d= ok=1 fixed= n= texts=<类:种类:核对,…> orig= set= refer=`；`quote shift fallback side= why=<类:customDraw|unknownText|yyFixedLayout|stillWide|tooNarrow|containerNarrow|noRoom|narrow<60|recheckFailed> shift= room= limit= d= orig= set=`；`quote shift recheck failed side= why=`。
- `quote arrow side= ok=1 label=inline|above|below|none col= refer= bubble=(via) quote= avatar= x= edge= tip= ys= y1= span= need= extra= lf=`；`ok=0 why=nobubble|overlap|noroom`。
- `sys time remove hooks: measure:=hook|add|fail|badenc(..)|missing rowHeight=…`（装的时候一次）；`sys time remove via=measure|rowHeight mode=2 h=<原>->0.01`（每次偏好变化后各一次）；`sys time mode=2 via=hide+height|hide(no height hook)`。
- `music tint hook TingSharedAudioView layoutSubviews=hook|add|…`；`music tint cleared n= views=<self:bg,self:layer,UIView:bg,UIImageView:img,…:had> frame=`；`music tint dump (nothing cleared after layout)` + `music tint dump layers:`；`music glass … bg=ting:TingSharedAudioView fills=<n>`。

### 0.1-2q 风险 / 要真机看的
- 引用块：如果微信的文字类（MMCPLabel 等）覆写了画字，会一直走 move——对方消息余量约 11pt（右边限 = cell 宽 − 气泡左边），所以箭头横线短、「回复」在横线上方。要 narrow 生效需要下一份 `quote inner dump` 给出文字类和父类链再定。
- move 的「气泡最远边」按镜像推（440 宽：对方右限 380、自己左限 60），不是微信给的常数。
- 系统时间移除：要重进聊天；若仍有空当，多半是 section 间距（`sectionHeight`）——下一轮看 `sys time remove via=` 是否两条都出现。
- 音乐卡片：棕底若不在 TingSharedAudioView 直接子视图（更深 / sublayer），`music tint cleared n=0` + dump；封面若恰好铺满整卡会被当底图藏掉（宽高比 ≈1 且高 = 卡高时不藏）。


## 0.1-2r（修补 + 1 个新设置；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2q `e42bc98`）
依据设备诊断 `WCGlow-0.1-2-diag-5ca6ff8c8866.txt` + 截图 IMG_2917（用户手绘：引用块左边再往右、箭头更长、尖到新左边）/ IMG_2916（音乐卡片）/ IMG_2918（0.1-2q 收窄后图片引用的缩略图压住「老实…」）/ IMG_2910（「回复」在箭头里面）。3 个功能提交 + 本文档提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。设备证实过的难路（气泡 / 退群颜色 v2、表情冻结、输入栏长高、置顶横幅、搜索面板、右边缘返回、文件卡片玻璃、**系统时间移除**（设备 h 44→0.01））**没改**。没有新钩子；只用 UIKit 公开 API 和 dump 证实过的 ivar（`_richTextView` / `_thumbImageView` / `_titleLabel` / `_subtitleLabel` / `_imageView` / `_chatBubbleView` / `_arrowView`，都核对类型编码 `@` + isKindOfClass + 在视图树里）。

| 项 | 文件 / 函数 | 改了什么 | 可信度 |
|---|---|---|---|
| 1 引用块固定让 36pt | src/QuoteDecor.xm `WCGQuoteShiftApply`（重写）、`WCGQuotePlan`（重写）、`WCGQuoteTextKind`（自定义画字 UILabel → `rich`）、`WCGQuoteTextRelayout`（rich 分支）、`WCGQuoteLabelReassign`、`WCGQuoteThumbOf` / `WCGQuoteThumbBase` / `WCGQuoteThumbNew`、`WCGQuoteMainText`、`WCGQuoteContentFits`、`WCGQuoteMoveRoom`、`WCGQuoteForceMove(Why)`；删 `WCGQuoteShiftWantExtra` / extra | D = `kWCGQuoteInset` 36（引用块宽 ≥ `kWCGQuoteMinW` 80，不够减 D）。选法：短引用（主文字 sizeThatFits:(10000, 高) 自然宽 ≤ 现宽 + 1）且余量 ≥ D → **整块挪 D**（move why=fits）；否则 **narrow**：对方左边右收、自己右边左收；文字保留原 12pt 边距收宽；RichTextView（设备：`RichTextView<MMCPLabel<MMUILabel<UILabel` custom=1）走 rich：numberOfLines 2、尾部省略、preferredMaxLayoutWidth = 新宽、重新赋自己的内容（attributedText 有字 → copy；否则 text 有字 → copy；都没字不赋——设备 dump 里 attr=0、text 读不到，**多半是不赋**，靠 frame 变化 + setNeedsLayout/Display 重排）、核对 sizeThatFits:(新宽, 10000).width ≤ 新宽 + 1 或 textRectForBounds 宽 ≤ 新宽 + 1。收完防重入（`gWCGQInLayout`，入口也查）`[refer setNeedsLayout]; [refer layoutIfNeeded]` 一次，微信 layoutSubviews 改回的子视图重新套（`quote reflow wx`）；之后每次 cell 布局核对，连着改回 > 2 次 / 1 秒内同一引用块重算 > 6 次 → 换回、记住这个原 frame 以后整块挪（`quote reflow loop`，fail-safe）。**缩略图**（`_thumbImageView` 看得见、≥8×8）：保留原右边距靠右；和它竖直重叠的文字右边 ≤ 缩略图新左边 − 8pt（没超出新宽但会被挪过来的缩略图压到的文字 / 容器里的文字也核对）；文字 < 40pt → 这条不收（move）。narrow 不行照旧整块挪 min(D, 余量)（余量 = 镜像「气泡最远边」） | 选法 / 缩略图规则：高（纯几何）；RichTextView 按新宽画字：**中**（它自己排版，靠 frame + 重新赋内容；`quote reflow … ok=` 是它自己报的尺寸，看截图确认）；微信 layoutSubviews 会不会改回：已兜（`quote reflow wx reset=`） |
| 1 箭头 | src/QuoteDecor.xm `WCGQuoteArrowApply`（重写几何） | 箭头尖 = 引用块新边（对方 minX / 自己 maxX），ys = 气泡竖直中线，y1 = 引用块竖直中线。「回复」不再放横线上 / 下方：线中间放不下 → 竖线往外伸到够（tip − 要的长度）；伸进头像那一列且头像和竖线竖直重叠 → 起点 ys 降到头像下 3pt（≤ 气泡底 − 6，y1 − ys ≥ 8），不行不伸、不显示字（label=none）。引用块挪不够 D（move 余量小）时就靠这个。外框照旧记在容器上给消息时间让开 | 中高（按 diag 坐标：对方长引用 narrow 后 tip=101、x=58、span 36 ≥ 28 → inline；自己短引用挪 36 后同样够） |
| 2 「回复位置」设置 | 键 `WCGlowQuoteArrowLabelPos`（`kWCGKeyQuoteArrowLabelPos`）；`WCGQuoteArrowLabelPos()`（WCG.h）；src/Settings.xm「聊天页」组引用「回复」箭头下面一行 nav「回复位置」→ `wcgShowQuoteArrowLabelPosPicker`（线中间 / 箭头内侧），71 关着变灰 | 0 线中间（默认）：横线中间、竖直居中，两边断线 3pt（─ 回复 →）。1 箭头内侧（照 IMG_2910）：竖线内侧 3pt、横线上方 2pt（maxY = y1 − 2），不碰气泡 / 引用块 / 头像、远边 ≤ 箭头根 − 1，横线不断、带箭头；放不下先伸竖线，再不行不显示。自己的消息镜像。签名带设置值，改了立刻重画 | 高（几何） |
| 3 音乐卡片看得清 + 圆角 | src/CardGlass.xm `WCGTingFitApply` / `WCGTingFitRestore`、`WCGTingCardRadius`、`WCGTingIvarView`、`WCGTingPlayButton`；`WCGTingTintApply` 末尾调；`WCGTingRestore` 先调 Restore；`WCGTingGlassPlace` / 钩子里玻璃半径改用 `WCGTingCardRadius` | 开关 69 开着：歌名 labelColor、歌手 secondaryLabelColor；播放键（类名含 PlayButton）tintColor = labelColor，UIButton 的 normal / 单独设过的 selected 图（有图才）换模板图，里面其它 UIImageView 有图才换模板；卡片 layer.cornerRadius = min(气泡圆角, 高/2)（连续曲线）+ masksToBounds，玻璃同半径；封面 cornerRadius = max(卡片半径 − 封面到卡片边最近距离, 4)（≤ 边长/2）+ masksToBounds；`_chatBubbleView` / `_arrowView` alpha 0（被钉隐身的跳过）。原值（视图弱引用 → 原值；按钮 / 图片记微信最近给的原图）记在 TingSharedAudioView 上，关掉 / 换 cell 全换回 | 字色 / 圆角 / 封面：高（ivar dump 证实，UIKit API）；播放键：中（类型没 dump，若它自己用 layer 画图标，tintColor 不起作用——看 `music fit play=` 的 btn/view 和 imgN） |

### 0.1-2r 诊断前缀（同样内容只记一次）
- `quote shift side= mode=narrow|move|none d=<D 或实际挪的 pt> ok=1 fixed= n= texts=<类:种类:核对> fits= nat= wx=kept|reappliedN orig= set= refer=`；`quote shift fallback side= why=fits|narrow<80|loop|recheckFailed|<类>:thumbText<40|tooNarrow|stillWide|noRoom|… shift= room= limit= d= nat=`。
- `quote reflow side= w=<新文字宽> fit=<sizeThatFits 宽> lines=<估的行数> ok=`（后面 fitH= tr= as=attr|text|none cls= h=）；`quote reflow wx side= reset= ok=`；`quote reflow loop side= n= [fresh=1]`；`quote shift recheck failed side= why=`。
- `quote thumb side= thumb=<缩略图新 frame（引用块坐标）> text=<主文字宽> mode=`（后面 why= textFrame=）。
- `quote arrow side= ok=1 label=inline|inside|none pos=0|1 col= refer= bubble=(via) quote= avatar= x= edge= tip= ys= y1= span= req= stub=0|1 lf=`；`ok=0 why=nobubble|overlap|noroom`。
- `music fit title=label|- sub=secondaryLabel|- play=<类>:btn|view:img<n>|- r= coverR=`（后面 card= cover=）。

### 0.1-2r 风险 / 要真机看的
- RichTextView 若完全按自己缓存的排版画（不看 bounds）：narrow 后文字仍按原宽画、被 clips 切——`quote reflow ok=1` 但截图被切 → 下一轮回传截图 + 诊断，再考虑改成默认 move（代码里保留了 move 路径，只要让 narrow 失败即可）。
- 「内容放得下」靠 RichTextView 的 sizeThatFits；如果它返回的总是 bounds 宽（不是自然宽），所有引用都会判成放得下 → 有余量就挪、没余量才收（`fits= nat=` 看得出）。
- 竖线往外伸进头像列时起点降到头像下面，「[」上面那段横线会贴着头像下沿过；消息时间（头像下方）会照外框让开。
- 卡片 masksToBounds 后，伸出卡片外的东西（评审角标 `_reviewBadgeView` 若在外面）会被切。

## 0.1-2s（修补 + 1 个新开关；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2r `9a4936c`）
依据设备诊断 `WCGlow-0.1-2-diag-a93c218984a6.txt` + 截图 IMG_2923（自己的「这是啥」右边被切 / 对方长引用字被切「不矢」）、IMG_2924（长消息分段旁边多个 09:17、「系统输」被切）、IMG_2926（箭头尖顶到引用块、「18的」被切）。5 个功能提交 + 本文档提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。没有新的私有 API；新手势 / 换行只用 UIKit 公开 API。

| 项 | 文件 / 函数 | 改了什么 | 可信度 |
|---|---|---|---|
| 1 引用块只挪或不动 | src/QuoteDecor.xm `WCGQuoteShiftApply`（重写）、`WCGQuoteMoveRoom`（加不出 cell）、`WCGQuotePlaceMode`（新）、`WCGQuoteShiftRestore`（简化）、`WCGQuoteArrowApply`；删 `WCGQuoteTextKind` / `WCGQuoteLabelCustomDraw` / `WCGQuoteTextRelayout` / `WCGQuoteLabelReassign` / `WCGQuoteNarrowApply` / `WCGQuotePlan` / `WCGQuoteThumb*` / `WCGQuoteMainText` / `WCGQuoteContentFits` / `WCGQuoteForceMove*` / `WCGQuoteInnerDump` / `gWCGQInLayout` | 诊断每次 `quote reflow … fit=0 lines=0 as=none`：RichTextView 自己画字、收窄后不重排 → 字被切。收窄 / 重排 / 缩略图收窄 / loop 兜底全删，引用块保持微信原宽。挪 36pt 后远边 ≤ 对面边界（镜像气泡最远边：对方 ≤ cell 宽 − 气泡左边；自己 ≥ cell 宽 − 气泡右边）且仍在 cell 里（横向 0…cell 宽、竖向本来就在 cell 里）→ **move** 整块挪 36；否则 **stub** 一点不挪。箭头：尖停在引用块边外 4pt（IMG_2926）；竖线不再往外伸、不再降到头像下；stub 时只用现有空隙（拐角半径 ≤ 空隙 / 2，箭头 ≤ 空隙 − 1，< 2 不画箭头），「回复」强制箭头内侧，放不下不显示；move 时「回复位置」两个选项照旧。`refer view=`（src/MiscUI.xm）改 WCGDiagOnChange | 高（纯几何 + 删代码；不再碰引用块里面任何子视图） |
| 2 消息时间 | src/MsgTime.xm `WCGMsgTimeApply`、`WCGMsgTimePurge`（新）、`WCGMsgTimeLog`（新） | 头像拿不到 / hidden / alpha≈0 / 不在 cell 里 / frame 非有限（设备后续分段 `avatar={{inf, inf}, {0, 0}}`）→ 这个 cell 不放时间，cell 里（两层内）所有 tag 9496 拿掉；任何位置设置都不再退回「气泡旁边」。加标签前先拿掉 cell 里别的 9496（一个 cell 只一个） | 高 |
| 3 分段长消息整条玻璃 | src/Bubble.xm `WCGBubbleGrpUpdate`（返回 BOOL、多一个 askCell 参数）、`WCGBubbleGrpPiecesShow` / `WCGBubbleGrpFrameValid`（新）、`WCGBubbleGroupTick`（第一次后补一次）、`WCGBubbleGroupRepass` / `WCGBubbleGroupRepassChat`（新，WCG.h）、`WCGBubbleApplyEx` 分段分支；src/InputBar.xm 聊天页 viewDidAppear | 分段要藏的原气泡块先记在 cell 上（`kWCGBubbleGrpPiecesKey`）；整条玻璃在容器里、没藏、frame 有限非空、这段算进 segs 才藏，否则露出来（推断原因：第一次布局时分段 cell 还不在 visibleCells → 玻璃没建，原气泡却已 alpha 0）。聊天页 viewDidAppear（dispatch_async）+ 这张表第一次有分段玻璃那次布局之后（dispatch_async，一次）各补一遍：可见分段 cell 重走 WCGBubbleApplyEx + Tick | 中高（藏 / 露的条件是确定的；「打开不显示」的根因是推断，看 `bubble glass group first= hidden= frame= pass=`） |
| 4 自己的气泡被切（诊断） | src/Bubble.xm `WCGOwnClipDiag`（新，WCGBubbleApplyEx 里文字 cell 调，只读） | 自己（R）文字 cell：气泡宽 < 正文要的宽 / 正文要的宽 > 正文宽 / 正文超出气泡区 / 到 UITableViewCell 之间有 clipsToBounds 或 masksToBounds 的祖先没包住正文（T）或气泡（B）→ 每类记一次 `own clip`；没切的第一次 `own clip ok`；每类最多核对 300 次。核对过：消息时间只加 / 挪自己的标签、气泡文字颜色只走 RichTextView 颜色槽 + setNeedsDisplay，**都不写气泡 / 正文 frame**，不用改 | 诊断：高；根因：待下一份诊断 |
| 5 表情按钮下滑换行（新开关 tag 73） | 键 `WCGlowEmojiSwipeNewline`（`kWCGKeyEmojiSwipeNewline`）、`WCGEmojiSwipeNewlineEnabled()`（Prefs.xm）、设置行在「长按表情按钮搜表情」下面；src/EmojiSearch.xm `WCGEmojiSwipeNLEnsure`、`WCGEmojiSwipeNLHandler`；InputBar.xm 输入栏 layoutSubviews（节流）+ 自愈各调一次 | 表情按钮（WCGEmojiFind，同长按那颗，设备 expressionButton）挂向下 UISwipeGestureRecognizer（cancelsTouchesInView，记号手势、幂等；只和我们的长按同时识别；没认出时按钮的点按照常）。下滑：按钮往上找 MMInputToolView（WCGClsInputTool），里面第一个可编辑 UITextView；看不见（语音：输入框 / 祖先 hidden 或 alpha≈0）/ 空 → 不做；否则 textStorage beginEditing → 在 selectedRange 换成 "\n" → endEditing（不走 shouldChangeTextInRange，微信在那里把回车当发送），光标到换行后，delegate 响应 textViewDidChange: 就调，发 UITextViewTextDidChangeNotification，scrollRangeToVisible，轻触感 | 中高（公开 API；输入框长高靠微信自己的 textViewDidChange / 通知路径，没在设备上验证；按钮只有 32pt 高，下滑手指会出按钮——UISwipe 照样跟踪） |

### 0.1-2s 诊断前缀（同样内容只记一次 / 限频）
- `quote place side=L|R mode=move|stub room= d=36|0 orig= set= limit= inCell=<竖><横> refer=`
- `quote arrow side= ok=1 place=move|stub|- label=inline|inside|none pos=0|1 … tip= span= need= stub=0|1 lf=`；`ok=0 why=nobubble|overlap|noroom`
- `refer view=MMInputMsgReferView`（只一次）
- `msg time cls= pos= n=<cell 里 9496 个数> skip=0|noAvatar`（原 `msg time src=… ok=1` 照旧）
- `bubble glass group first=0|1 hidden=0|1 frame=valid|invalid pass=cell|tick|appear|layout key= u= segs=`；`bubble glass group first=- hidden=0 frame=notReady pass=`
- `own clip cls= cell= bubble=(via) text= need= textCls= clipAncestor=<类><frame>(T|B) why=bubble<need|text<need|textOutsideBubble|clipAncestor`；`own clip ok cls= …`
- `emoji swipe nl install via= cls=`；`emoji swipe nl ok=0|1 len= sel=loc,len why=-|empty|voice|nofield|storageMismatch|exc:…`

### 0.1-2s 风险 / 要真机看的
- 长引用基本都会是 stub（对方长引用到 380 附近，余量 < 36）：箭头很短、通常没有「回复」字——这是用户选的规则。
- cell 复用时，微信给新引用块的 frame 若正好等于上一条我们设的 frame，会被当成「已处理」（沿用上次 mode）；概率低。
- 分段玻璃没到位时原气泡露着、到位后藏——若玻璃一直建不起来，看到的是微信原气泡（不会再一块都没有）。
- 下滑换行：如果微信的 MMGrowTextView 不靠 textViewDidChange / 通知长高，输入框可能不立刻长高（字在里面，滚动可见）；看 `emoji swipe nl ok=1` 和截图。

## 0.1-2t（修补 + 1 个开关挪位；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2s `1f4d8ca`）
依据设备诊断 `WCGlow-0.1-2-diag-2526783a546d.txt` + 截图 IMG_2929 / IMG_2930（表格级长消息整条玻璃在 cell 复用后留下一大块过期矩形，横跨不相干的几行；诊断 `bubble glass group key=L133 segs=2/5 …`、`segs=2/3`）、IMG_2931（左边长引用没地方挪 → stub 短箭头，箭头头顶进没挪的引用块）。4 项改动 3 个功能提交 + 本文档提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。没有新的私有 API：只用 UIKit 公开 API + 诊断里证实过的 `CMessageWrap.m_nsContent`（快速定位一直靠它读 `<refermsg>`）、`MMInputMsgReferView._richTextView`、RichTextView `oTextColor`（rich v2 dump 证实）、`TextMessageSubViewModel._parentModel / m_subViewModels / splitPosition`（0.0-4 起在用）。

| 项 | 文件 / 函数 | 改了什么 | 可信度 |
|---|---|---|---|
| 1 长消息分段玻璃 | src/Bubble.xm：删 `WCGBubbleGrp*`（键 / 表格记录 / 容器 9490 / 复用池 / z 核对 / 段区 / 藏露 / Update / Leave）、`WCGBubbleGroupTick` / `WCGBubbleGroupRepass` / `WCGBubbleGroupRepassChat`（WCG.h 声明、UIKitHooks.xm UITableView layoutSubviews 调用、InputBar.xm 聊天页 viewDidAppear 补一遍都删）；新 `kWCGSegInfoKey`、`WCGSegParentOf`、`WCGSegNeighbours`、`WCGSegExtend`、`WCGSegLeave`；`WCGBubbleApplyEx` 玻璃分支重写 | 每段 cell 跟普通气泡一样自己一块玻璃（`WCGBubbleGlassPlace`，插在最底下那块原气泡图下面）。角按 `WCGBubbleSplitPos`：first 上两角 / mid 不圆 / last 下两角 / single 四角（`layer.maskedCorners`）；段间竖向伸到 UITableViewCell 上 / 下边。宽 = 看得见的同父消息（`_parentModel` 指针相同）各段「自己气泡宽」最大值：每段 cell 上记 `@{v: viewModel 指针, p: 父消息指针, w: 自己宽, aw: 用了的宽}`，读邻居时核对 v == 它现在的 viewModel（复用后不读旧值，不是跨 cell 的常驻状态，每次布局重算）；邻居 aw 比新最大值窄 → 只对那个邻居重走一次（单调，`inNb` 防递归）。我的向左加宽、对方的向右。位置拿不到（-1）→ `WCGBubbleRestore`（不插玻璃、原气泡不藏）。`kWCGTagBubbleGrpHost` 9490 号保留不复用 | 中高（表格级玻璃整个删了，过期矩形不可能再出现；接缝是否严丝合缝、加宽 / 伸长有没有被裁剪要看 `seg glass … clip=`） |
| 2 引用块挪 + 收窄 + 自己的字 | src/QuoteDecor.xm：`WCGQuoteShiftApply`（重写）、`WCGQuoteFarLimit`（替 `WCGQuoteMoveRoom`）、`WCGQuoteReferText` / `WCGQuoteUnescape` / `WCGQuoteStripSender` / `WCGQuoteSrcScan`、`WCGQuoteRichOf`、`WCGQuoteThumbOf`、`WCGQuoteNarrowFix`、`WCGQuoteShiftRestore` / `WCGQuotePlaceMode`（状态改字典）；WCGTags.h 新 `kWCGTagQuoteOwnText` 9497 | 永远往远离头像挪 36pt。挪完远边 ≤ 对面边界（镜像气泡最远边）且在 cell 里 → **move**。否则 **narrow**：远边收到对面边界（不出 cell）；RichTextView alpha 0（原值记着）；引用块里加 UILabel（9497）「displayname: content」——`<refermsg>` 取自 vm.messageWrap 等（`WCGMsgCellWrapEx`）的 `m_nsContent`，没有再扫 CMessageWrap 里含 refermsg 的 NSString 实例变量（一次性 `quote src dump`）；refer type 1 文字（剥群消息「wxid:\n」）、3 [图片]、43/62 [视频]、34 [语音]、47 [动画表情]、48 [位置]、42 [名片]、49 按 appmsg 子类型 [文件]标题 / [链接]标题 / [小程序]标题 / [聊天记录] / [转账] / 标题；XML 实体解码；换行变空格。字体 = RichTextView `font`（响应才用）否则 14pt；颜色 = `textColor` / `oTextColor` 否则 secondaryLabelColor；2 行、尾部省略号。缩略图（2 层内 16–60pt 宽 UIImageView）贴右、保留原右边距；字宽 = 内宽 − 缩略图 − 8pt（每次布局 + 一次 dispatch_async 核对，微信自己排了也拉回来）。读不到字 / 没 RichTextView / 字宽 < 30 → **none**：不挪、不收、不画箭头。状态 `@{o, s, m, k}`：k = wrap 指针 + 本地 ID，复用时 frame 碰巧一样也会重算（0.1-2s 的风险）；关箭头 / 换引用块 / 微信重排 → 引用块 frame、RichTextView alpha、缩略图 frame 换回，9497 拿掉 | 中（几何高；字的来源证实；字体 / 颜色是否和微信一致、缩略图是否被微信再排要看截图） |
| 3 箭头样式 | src/QuoteDecor.xm `WCGQuoteArrowApply`；删 `WCGQuoteTextColor` | 直角「[」没有弧（lineJoin miter）；线宽 1pt 按屏幕像素取整、线中心对齐像素；圆线头；颜色 tertiaryLabelColor（动态，签名含深浅，换模式重画；「回复」字同色）；箭头 = 开口「›」两笔（各 ~5pt、45°，单独两段，不是填充三角）；尖停在引用块边前 4pt；竖线到引用块边空隙 < 14pt 不画；只在 move / narrow 画（none 不画，stub 删掉）；「回复位置」0 线中间 / 1 箭头内侧两个选项照旧（stub 强制内侧的规则没了） | 高 |
| 4 加号下滑换行 | src/EmojiSearch.xm `WCGPlusSwipeNLEnsure`（原 `WCGEmojiSwipeNLEnsure`，WCG.h / InputBar.xm 两处调用改名）、`WCGEmojiSwipeNLHandler` delegate；src/Settings.xm | 手势装在 `WCGPlusFind` 找到的加号上（设备 `plus find via=a cls=MMUIButton`），自己的记号 `kWCGEmojiNLMarkKey`，和加号上我们的长按 / 左滑清空（`kWCGPlusR21MarkKey`，`WCGPlusInstallOn` / `WCGPlusRemoveOurs` 只认自己的）互不拿掉，可同时识别；微信点按不并存（下滑认出来才 cancelsTouchesInView，点按照常开「+」面板）。每次核对把表情按钮上的我们的下滑拿掉。开关改名「加号下滑换行」，从「搜索面板」挪进「手势」（在「左滑加号清空输入框」下面），手势分组脚注加一句；键 `WCGlowEmojiSwipeNewline` / tag 73 不变（已开的照旧开） | 中高（手势并存逻辑简单；加号 32pt 小，下滑手指会出按钮，UISwipe 照样跟踪） |

### 0.1-2t 诊断前缀（同样内容只记一次 / 限频）
- `seg glass cls= idx=first|mid|last|single|unknown w= own= nb= ext=up,down n= clip=<裁剪祖先类|-> frame=`；位置拿不到 `seg glass cls= idx=unknown raw= n=`
- `quote place side=L|R mode=move|narrow|none why=-|noText|noRich|tooNarrow|outOfCellV d= orig= set= limit= inCellV= refer=`
- `quote own text ok=0|1 len= src=<wrap 来源>.m_nsContent|ivar:<名> w=<字宽> thumb=0|1 rich= why=`；一次性 `quote src dump cls= ivars=`（只在 m_nsContent 没有 `<refermsg>` 时）
- `quote arrow side= ok=1 place=move|narrow label=inline|inside|none pos=0|1 col=tertiary … gap= lf=`；`ok=0 why=nomove|gap|nobubble|overlap|noroom`
- `plus swipe nl install via= cls=`；`plus swipe nl ok=0|1 len= sel=loc,len why=-|empty|voice|nofield|storageMismatch|exc:…`
- 删掉的：`bubble glass group …`（全部）、`emoji swipe nl …`

### 0.1-2t 风险 / 要真机看的
- 分段玻璃加宽 / 伸到 cell 边：玻璃在气泡宿主视图里，宿主若 clipsToBounds 会被切（`seg glass … clip=` 会写出类名；下一轮可改挂到不裁剪的祖先）。每段各一块玻璃，接缝处玻璃边缘的高光可能还看得出一条细线（0.1-2c 当初改整条的原因）；比过期大矩形安全。
- narrow 时引用块高度不变（微信定的）：原来一行的引用块，收窄后字要两行可能只放得下一行 + 省略号。
- 微信若在每次 cell 布局都把引用块 frame 设回原值，narrow 会每次重建 9497 标签（功能对，只是多做事）。
- 引用块的点按跳转（refer tap）照旧：9497 不接触摸。

## 0.1-2u（修补 + 3 个新设置；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2t `440f1f2`）
依据截图 IMG_2932 / IMG_2933 / IMG_2934：0.1-2t 里收窄的引用用我们自己的字（9497，字大、1 行 + 「…」），其它引用还是微信 RichTextView（字小），看着不统一；微信一行引用块（带缩略图）高 48（字 y=8 h=17），两行 ~50；IMG_2934 圈出回到最新消息按钮的位置（右下、输入栏上方）。3 个功能提交 + 本文档提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。没有新的私有 API：只用 UIKit 公开 API + 之前诊断证实过的 `CMessageWrap.m_nsContent`、`MMInputMsgReferView._richTextView`、RichTextView `oTextColor`。新开关 / 键全部默认关 / 默认值不改变现有外观。

| 项 | 文件 / 函数 | 改了什么 | 可信度 |
|---|---|---|---|
| 1 箭头样式换回 0.1-2s | src/QuoteDecor.xm `WCGQuoteArrowApply`；`WCGQuoteTextColor`（从 0.1-2s 原样拿回，多跳过 tag 9497） | 线宽 1.2pt（0.1-2t 的「1pt 按像素取整」去掉；线中心对齐像素照旧）；颜色 = 引用块 3 层内第一个有字的 UILabel / UITextView 的 textColor，拿不到 = `secondaryLabelColor`（设备诊断 0.1-2s `col=fallback`，就是 secondaryLabelColor）；「回复」9pt Medium、同色。我们自己的字（9497）不算进颜色，所以和 0.1-2s 一样。几何不动：直角「[」（miter）、开口「›」两笔、尖停引用块前 4pt、空隙 < 14pt 不画、只在 move / narrow 画；回复位置两选项照旧。签名前缀 q5 → q6（换版本后重画一次） | 高 |
| 2 统一引用样式 + 字号 + 行数 | src/QuoteDecor.xm：`WCGQuoteUniformEnabled` / `WCGQuoteFontSize` / `WCGQuoteMaxLines`、`gWCGQuoteOneLineH`、`WCGQuoteShiftApply`（加 `uniOn` 参数、重写后半）、`WCGQuoteLabelFix`（替 `WCGQuoteNarrowFix`）、`WCGQuoteOwnLabelMake`、`WCGQuoteShiftRestore`（加底色层换回）、`WCGQuotePlaceMode`（多 `keep`）、`WCGQuoteDecorApply`；src/Settings.xm 3 行 + `wcgShowQuoteMaxLinesPicker` / `WCGQuoteMaxLinesNames`；WCGKeys.h 3 键；WCG.h 3 声明 | 设置在引用箭头几行下面：「统一引用样式」开关 **tag 75**（任务没给 tag；所有开关行都要 tag（开关状态串 / 拨开关按 tag 刷新），取下一个空号），键 `WCGlowQuoteUniform` 默认关；「引用字号」滑杆 10–14 键 `WCGlowQuoteFontSize` 默认 12；「引用最多行数」1 行 / 2 行 键 `WCGlowQuoteMaxLines` 默认 2（存 nil）。字号 / 行数两行在统一样式或箭头开着时可用。**统一开着**：每个引用块（箭头开不开都算）读得到 `<refermsg>` 字、有 RichTextView、字宽 ≥ 30 → RichTextView alpha 0（原值记着），加 9497 字（同 0.1-2t 的文字来源 / 占位 / 颜色）；读不到 → 微信原样不碰；箭头关着时引用块不挪（mode=`keep`）。高度：本块 RichTextView 高 < 24（一行）→ 原高；否则 = 这次运行里量到的一行引用块高（没缩略图、RichTextView 一行的那种），还没量到 = 原高 − RichTextView 高 + 17；有缩略图 ≥ 缩略图高 + 2 × max(4, 缩略图上边距)（带缩略图的就是 48）；只往小改（≤ 原高，顶边不动，cell / 行高不动）；铺满引用块、y=0、高 = 原高的直接子视图（底色层）高度跟着改、记着换回，每次布局核对。字竖直居中；缩略图贴右（统一时也竖直居中）、字宽 = 内宽 − 缩略图 − 8。**字号 / 行数**（统一开关开关都管 9497，包括箭头 narrow 的字）：`systemFontOfSize:字号`，`numberOfLines = 设置`、`NSLineBreakByTruncatingTail`（UILabel 多行 + 尾部省略 = 按词 / CJK 按字换行，最后一行尾部省略号）；按设置行数 `sizeThatFits` 量出的高 > 块高 − 4 → 退成一行。12pt 两行 ≈ 29pt，一行文字引用块（~33pt）放得下；14pt 两行 ≈ 34 放不下 → 一行。状态加设置签名 `c`（箭头 / 统一 / 字号 / 行数变了 → 全部换回重算） | 中高（几何 / 换回逻辑高；一行引用块高靠运行中量到的值，第一块就是多行时用估算；底色层若不是直接子视图而是更深的，高度改不到——看 `quote uni … hcut=1` 的截图） |
| 3 回到最新消息按钮 | 新文件 src/JumpLatest.xm（`WCGJumpButton`、`WCGJumpEnsure` / `WCGJumpUpdate` / `WCGJumpRemove`、`WCGJumpTableOf`、`WCGJumpPillRect`、`WCGJumpTableTick` / `WCGJumpToolTick`、`WCGJumpKeyboardObserve`、`WCGJumpLatestAppear` / `WCGJumpLatestRefresh`）；src/UIKitHooks.xm UITableView layoutSubviews；src/InputBar.xm MMInputToolView layoutSubviews、BaseMsgContentViewController viewDidAppear、`WCGChatToolOf` 去 static；src/Settings.xm「消息功能」组开关 + 拨开关刷新；WCGTags.h `kWCGTagJumpLatest` 9498；WCGKeys.h `kWCGKeyJumpLatest` | 开关「回到最新消息按钮」**tag 74**，键 `WCGlowJumpLatest`，默认关。聊天页视图上 44pt 圆按钮：`UIVisualEffectView(WCGLiquidGlassEffect ?: 系统薄材质)` 圆角 22 + `chevron.down`（17pt semibold，labelColor）+ 淡阴影，`WCGPressAnimAttach` 按压动画。位置：输入栏（`WCGChatToolOf`）上边往上 10pt、右边 = 加号（`WCGPlusFind`）右边（找不到 = 视图宽 − 12）。跟随：消息表格 layoutSubviews（滚动每帧都走；键盘弹起时微信改表格）、输入栏 layoutSubviews（变高）、`UIKeyboardWillChangeFrameNotification`（下一轮按键盘时长 / 曲线一起动画）。**滚动监听用的是已有的 UITableView layoutSubviews 钩子**（滚动时每帧都调，等同 scrollViewDidScroll），没用 KVO：WCGPin 换 isa 的对象和 KVO 冲突、KVO 观察者生命周期（表格先于观察者释放）有崩溃风险；表格 / 输入栏上记聊天页（弱引用），只处理记过号的。显示：dist = contentSize.h − contentOffset.y − bounds.h + adjustedContentInset.bottom，> 聊天页视图高 淡入（0.2s），< 40 淡出，中间保持。点按：轻触觉 + 滚到最后一个有行的 section 的最后一行（Bottom、动画）。避让：显示时最多 0.5 秒扫一次聊天页（不进滚动视图，≤ 600 个），看得见的 UILabel / UIButton 文字含「条新消息」「有人@我」「@了你」→ 胶囊（往上 ≤3 层、高 22–56、宽 40–280）；和按钮区域外扩 6pt 重叠 → 按钮底 = 胶囊顶 − 8。幂等：按钮挂聊天页关联对象，每次只核对；开关关：拨开关时当前聊天页拿掉，别的聊天页下次 viewDidAppear 拿掉。查找面板卡片里的聊天页不装 | 中（逻辑简单；输入栏上边 = MMInputToolView 的 frame 顶，若微信输入栏视图比胶囊高很多，按钮会偏高——看截图；新消息胶囊靠文字识别，设备上底部胶囊是否就是含「条新消息」的 UIButton 要看 `jump btn pill`） |

### 0.1-2u 诊断前缀（同样内容只记一次 / 限频）
- `quote arrow side= ok=1 … col=label|textview|fallback …`（col 不再是 tertiary）
- `quote uni fs=<字号> lines=<0|1|2> ok=0|1 why=-|noText|noRich|tooNarrow hcut=0|1`，详细行 `quote uni fs= lines= h=<块高> w=<字宽> ok= why= orig=<原高> one=<量到的一行高> thumb= mode=move|narrow|none|keep src=`
- `quote place side= mode=move|narrow|none …`（只在箭头开着时记，和 0.1-2t 一样）；`quote own text …`（同 0.1-2t）
- `jump btn install glass=0|1`（一次）、`jump btn show=0|1 dist= h=`（变了才记，1 秒最多 1 条、一次运行最多 60 条）、`jump btn pill cls= frame=`（每类一次）、`jump btn tap row=section/row`（最多 5 次）

### 0.1-2u 风险 / 要真机看的
- 统一样式高度只往小改，行高不变：两行引用块收成一行高以后，下面会多出一点空（微信定的行高）。箭头 y1 跟着引用块新中线走。
- 微信在每次布局把引用块 frame 设回原值时，统一样式会每次重建 9497（功能对，多做事；同 0.1-2t narrow）。
- 「一行引用块高」是运行中量到的（第一块一行文字引用）；量到之前用「原高 − RichTextView 高 + 17」估算。
- 回到最新消息按钮在 vc.view 最上层（显示时 bringSubviewToFront 一次），可能盖住微信后加的同区域浮层；表格最后一行下面若有 footer，点完 dist 可能仍 > 0（< 40 会隐藏）。

## 0.1-2v（修补；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2u `6209740`）
**问题**：470 人群同一个人 00:39–12:55 被报 7 次「退出了群聊」，群人数一直 470。旧 `WCGLeaveCompare` 每次回调把基线换成新列表；半份 / 来回切的列表 → 不见（报）→ 回来 ≥3 秒（`gWCGLeaveBack` 撤销已报）→ 又不见（再报）。
**改动（src/LeaveMonitor.xm、src/InputBar.xm、WCG.h）**
- `WCGLeaveNoteTitleCount(vc)`（新，WCG.h 声明）：聊天页 viewDidAppear 后 0.1/0.4/1.0 秒，和 `WCGHideNavSubtitle` 一起调；扫导航栏（+ titleView）里没隐藏、≥15pt、以「(数字)」/「（数字）」结尾的 UILabel，只有一个不同的数才用；要求 vc 在窗口上且是导航栈顶、会话名以 `@chatroom` 结尾、退群监控开着。存进程内 `gWCGLeaveTitleN[群]`，变了就跑一次 `WCGLeaveCheck(src=title)`。**权威人数来源 = 标题「(N)」**（diag `subtitle labels=3 [(441) 17]` 证实的那个字）；代码里没有已证实的 CContact / chatroom 人数属性。
- `WCGLeaveCheck(src, group, newL)`（新，替换旧比对）：存储 `{m 成员集合, c 记下的人数(0=未知), r 已报, t0}`（plist 加 `c`）。成员回调只更新进程内最新列表 `gWCGLeaveLast`；完整列表 = 列表人数 == 标题人数（或确定不含自己时 +1 ==）。
  - 没有标题人数 → `why=nocount`，不报；第一次见群 / 第一次有人数 → `baseline` / `baseline-count`，不报。
  - 标题人数 > c → 已报且在最新列表里的人从 r 拿掉（`rose rejoin=`），c 更新，m = 完整列表或并集。
  - == c → 不报，完整列表才换 m（`same`）。
  - < c → N = c − 新人数；缺的人（m − 最新列表 − 自己）> N → `partial`，不报、c/m 不动，等下一份；否则报其中没报过的（`report` / `already` / `nomiss`），记进 r，c = 新人数。没有列表 → `nolist`。
  - 报的人马上插提示（主线程 `WCGLeaveInsertTip`，原生模板 / 纯文本照旧）。
- 删除：3 秒挂起 `WCGLeaveFlush`、≥3 秒回来撤销 `gWCGLeaveBack`、瞬时 `gWCGLeaveAdded`、`gWCGLeavePend`、2 秒去重 `gWCGLeaveSeen`、60 秒 settle、旧 partial（>10 且 >50%）判断。`WCGLeaveCompare` 只剩转发。
- 第一次启动这一版：`WCGlowLeaveV2Reset` 没设 → 删 `leave_members.plist`、设标志（大家从头记基线）。`leave_tips.plist` 不动。「重新开始记录」照旧清全部。
- 没有已证实的「加入了群聊」系统消息钩子，没加；rejoin 只靠人数涨 + 在列表里。
**诊断前缀**：`leave check room= count=旧→新 src= list= complete= missing= report= why=`（每群签名变了才记，进程内 ≤300 行）、`leave title room= n=`（变了才记）；`leave tip`、`leave record reset`、`leave members save failed` 照旧。删掉 `leave baseline/replace/skip partial/hit/decide/settle/rejoin/confirm/transient cancelled`。
**可信度 / 风险**：中。标题「(N)」只在用户打开群聊时读，所以退群提示要等打开那个群才出（人数没读到之前不报，宁漏不错）。标题数含不含自己按微信惯例视为含（完整列表判断两种都接受）。导航转场时可能读到上一页标题 → 要求栈顶 + 只有一个数，仍有小风险。

## 0.1-2w（修补 + 3 个新开关 + 1 个新滑杆；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2v `fdbfbf7`）
依据设备诊断 `WCGlow-0.1-2-diag-4d3326172487.txt`（0.1-2v，全部开关开）+ 截图 IMG_2950（长消息分段接缝）、IMG_2951（引用块右边空）、IMG_2952（引用缩略图直角 + 框）、IMG_2953（公众号文章卡片）、27051（@我胶囊参考）、IMG_2958（用户手绘「从中间拉伸」）。9 个功能提交 + 本文档提交，每个提交本地 Logos + clang19 `-Werror` arm64 编过并链接。新开关全部默认关：76 文章卡片玻璃、77 全局头像圆角、78 @我提示。新 tag：9499 分段裁剪容器、9502 文章卡片玻璃、9503 @我胶囊、9504 回到原位。

| 项 | 文件 / 函数 | 改了什么 | 依据 | 可信度 |
|---|---|---|---|---|
| 0 诊断环 | src/Bubble.xm `WCGBubbleTextCfgLog`；src/MiscUI.xm `WCGHideNavSubtitle` / 搜索按钮 / 铃铛 | `bubble text cfg`（诊断里 200 行）、`subtitle labels` / `subtitle titleView`、`search install` / `search icon` / `bell hide` 改成同样内容只记一次（WCGDiagOnChange） | 4d3326172487 开头 200 行全是 bubble text cfg | 高 |
| 1 退群监控人数 | src/MiscUI.xm `WCGHideNavSubtitle`（隐藏原群名或退群监控开着就收集）；src/LeaveMonitor.xm 新 `WCGLeaveTitleFromLabels`（替 `WCGLeaveNoteTitleCount`，删）；src/InputBar.xm 去掉单独调用 | 人数从 subtitle 同一批导航栏 UILabel 里读（≥15pt、「(N)」结尾、只一个数）；群 ID = `WCGSortChatNameForVC`（同 `leave room appear`）；去掉导航栈顶核对（只记一次 `leave title top=`）；读到 → `leave title room= n=`（每群每进程第一次 + 变了）→ `WCGLeaveCheck(src=title)`，其余 0.1-2v 规则不变 | 诊断有 `subtitle labels=3 [(497) 17] …`、`leave room appear group=…@chatroom base=497`，却没有任何 `leave title` / `leave check` | 中高（读数路径就是诊断里那一行；原过滤失败的具体原因是推断：栈顶核对） |
| 2 长消息整条拉伸 | src/Bubble.xm 新 `WCGSegStretchPlace` / `WCGSegAttachFor` / `WCGSegRowOf` / `WCGSegClipRemove`，`WCGBubbleApplyEx` 分段分支重写；删 `WCGSegExtend` | 每段算整条消息框：段分组 = `_parentModel.m_subViewModels` 里第几 / 共几段（0.1-2t 起在用）；段的行 = 同 section 连续行（via=rows）或连续 section row 0（via=sections，消息表格每条一个 section），`rectForRowAtIndexPath` 取不在屏幕上的行；看得见的行核对同一 `_parentModel`；第一 / 最后段记下的上 / 下边距（`ti` / `bi`）。整条大小的固定圆角玻璃放进只露出自己那一行（第一段从气泡上边、最后段到气泡下边）的裁剪容器 9499（行与行对接 = 无缝无重叠）；露出范围外 600pt 截掉；行号不行 = fallback（往相连那边伸 600pt）。宿主到 UITableViewCell 之间有裁剪祖先包不住 → 挂上一层、插在包含宿主的子视图下面。宽度照 0.1-2t（看得见各段最大，我的向左、对方的向右） | IMG_2950 / IMG_2958 | 中（几何确定；玻璃材质在裁剪下是否完全看不出接缝要看截图；`seg stretch … via=` 会说明走的哪条） |
| 3 引用块宽 | src/QuoteDecor.xm `WCGQuoteShiftApply`、`WCGQuoteLabelFix` | 用我们的字（9497）时：宽 = 左边距 + 字宽（当前字号量）+ 右边距（= 左边距；有缩略图 + 8 + 缩略图宽），只往窄改，靠头像那边不动；铺满的底色层（x=0/y=0、原宽 / 原高）一起改，被微信设回原 frame 时再改回；右边距统一 = 左边距 | IMG_2951 | 中高 |
| 4 引用缩略图 | src/QuoteDecor.xm 新 `WCGQuoteThumbStyle` / `WCGQuoteThumbRestore`；`WCGQuoteDecorApply` | 统一样式（75）或引用玻璃（70）开着：缩略图（`WCGQuoteThumbOf`）+ 铺满它的子视图圆角 = 引用块圆角同心（min(气泡圆角, 块高/2) − 到块边距离，≥4，≤边长一半）+ masksToBounds；缩略图和紧包它的祖先（每边 ≤ +6pt）borderWidth → 0、看得见的底色 → 透明；原值记着换回；一次性 `quote thumb dump`（框具体是哪个视图还没证实） | IMG_2952 | 中（圆角高；「框」的来源待 dump） |
| 5 回到最新按钮 | src/JumpLatest.xm 新 `WCGJumpBarTop` | 输入栏上边改成从加号往上最高一层宽 ≥0.8 屏、高 ≤0.6 屏的祖先（设备 InputToolContainerView）上边；找不到 = 加号上边 − 12；再不行 = 不整屏的 MMInputToolView / 屏底 − 安全区 − 56；离谱值夹回 | 诊断 `WCGJumpButton{{378, -54}}`：MMInputToolView 整屏高（`plus find … frame={{390, 878}}` 是加号在它里面的坐标，`InputToolContainerView{{0, 866}, {440, 90}}`）→ 算出上边 0 → 按钮在屏幕外又被安全区判断藏掉 | 高 |
| 6 文章卡片玻璃（新开关 76） | src/CardGlass.xm `WCGCardArticle`、`WCGArticleGlassEnabled`、`WCGCardGlassApply`；Settings 聊天页组 | appmsg type 5 = 文章 / 链接；只在 CommonMessageCellView 子类、有 getBgImageView、类名不含 Text/Image/Emoticon/AppFile/Record/Ting/Music/Video/Voice 的 cell；玻璃走聊天记录卡片已证实的放法（tag 9502），找不到底什么都不动；第一次 `card glass dump kind=article` | IMG_2953；类型号读法同 19 / 76（设备证实）；cell 类名未见过 | 中（类名待 dump；放法 fail-safe） |
| 7 消息时间 | src/MsgTime.xm `WCGMsgTimeFontSizeRead`、新 `WCGMsgTimeYOffset`；Tweak.xm %ctor 夹存值；Settings | 字号 1–15（默认 11，存值夹回）；新滑杆「消息时间上下偏移」`WCGlowMsgTimeYOffset` −10…+10（默认 0，向下为正，夹回 cell 里） | 用户要求 | 高 |
| 8 全局头像圆角（新开关 77） | src/MiscUI.xm `WCGGlobalAvatarEnabled` / `WCGGlobalAvatarApply` / `WCGHeadHookLayout` / `WCGGlobalAvatarInstall` / `WCGGlobalAvatarRefresh`；Tweak.xm；Settings 外观组 | 开着才钩 MMHeadImageView layoutSubviews（WCGHookOwnOrAdd）；头像 + 铺满子视图圆角 = 「头像圆角」值，原值记着关掉换回；「头像圆角」滑杆在 43 / 77 任一开着时可用 | MMHeadImageView 设备证实（`chat more avatar v2 via=session:MMHeadImageView`、搜索卡片 / 我页）；其它页面是不是这个类看 `avatar global vc=` | 中高 |
| 9 @我提示（新开关 78） | 新 src/AtMe.xm；src/JumpLatest.xm `WCGJumpAnyOn`、`WCGJumpUpdate`；src/QuoteLocate.xm 新 `WCGChatRowForSvrId` / `WCGChatFlashRow`；src/LeaveMonitor.xm 新 `WCGMyUserName` / `WCGContactDisplayName`；UIKitHooks / InputBar tick 开关条件 | 见 AtMe.xm 文件头：m_arrMessageNodeData → CMessageWrap → m_nsMsgSource `<atuserlist>` 含自己（运行时核对字段，没有 = 只记 `atme field missing`）；胶囊在回到最新按钮上面；点 = 最新一条没处理的 → 再点更早；映射不到 = 滚到最上面 + `atme target not loaded`；「回到原位」30 秒 | m_arrMessageNodeData / 行映射（快速定位，设备 `quote find via=sections`）、m_nsUsrName / getContactByName:（退群监控）已证实；**m_nsMsgSource 未证实**（一次性 `atme dump`） | 中低（取决于 m_nsMsgSource 字段；没有就整功能静默） |

### 0.1-2w 诊断前缀（同样内容只记一次 / 限频）
- `leave title room= n=`、`leave title room= n=0 why=nonum|multi|nogroup`、`leave title top= vc=`（一次）
- `seg stretch n= total= idx= w= nb= via=rows|sections|fallback host= rad=`（每条消息 n / total / via 变了才记，≤200）；删 `seg glass …`
- `quote uni … fitW=0|1 原宽->新宽`；`quote thumb dump`（一次）、`quote thumb r= border= bg= sub= cls=`
- `jump btn anchor via=row:<类>|plus|tool|fallback[!clamp] top= H=`（每种来源一次）
- `article glass cls= via= fills= apptype= ok=`、`article glass cls= ok=0 why=cls`、`card glass dump kind=article`（一次）
- `avatar global hook cls=MMHeadImageView layoutSubviews=hook|add|missing|badenc`、`avatar global vc= cls= size= r= subs=`（每个 VC 类一次，≤40）
- `atme dump cls= ivars= src=`（一次）、`atme field ok …` / `atme field missing cls=`（一次）、`atme no self`、`atme scan room= nodes= lists= hits= pending=`（变了才记，≤100）、`atme jump svr= row= left=`、`atme target not loaded svr= left=`、`atme back`（各 ≤20）

### 0.1-2w 风险 / 要真机看的
- 分段：每段一块整条大小（最多露出范围 ± 600pt）的玻璃，段多时显存比 0.1-2t 大；玻璃的折射 / 高光若和视图尺寸有关，fallback（不知道真实上 / 下边）和 rows 的样子可能略有差别。
- 引用块收窄后点按区域也跟着变小（只是视觉宽度那块）。
- 文章卡片的 cell 类名没证实过：如果微信把文章卡片放在类名含 Text 等的 cell 里，会是 `ok=0 why=cls`，什么都不做。
- 全局头像圆角：微信若在头像里用自己的圆形遮罩图，我们的圆角叠在上面；关掉开关只换回我们记过原值的视图。
- @我：m_nsMsgSource 若不在 CMessageWrap 上（或叫别的名字），功能整个静默，靠 `atme dump` 下一轮改；「已处理」只在进程内记（重启微信后屏幕外的旧 @我 会再出现）；@所有人不算。
- 0.1-2v 退群监控的其它规则不变；标题人数只在打开那个群时读。

## 0.1-2x（修补 + 1 个新开关；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2w `c659008`）
依据设备诊断 `WCGlow-0.1-2-diag-efaba8d99b2f.txt`（0.1-2w，全部开关开）+ 截图 IMG_2967（回到最新按钮）、IMG_2968（文章卡片 +「1条新消息」）、IMG_2971（@ 胶囊 vs 新消息胶囊）、IMG_2972/2973（长消息被切）、IMG_2974（「我」页头像方）、IMG_2975/2976（视频四角）、IMG_2977（截图阴影）；19:19 小群拉人后退群没提示。

| 项 | 文件 / 函数 | 改了什么 | 依据 | 可信度 |
|---|---|---|---|---|
| 1 回到最新按钮居中 | src/JumpLatest.xm `WCGJumpUpdate` | 按钮水平居中，输入栏上边（`WCGJumpBarTop`）往上 10；右侧一列从下往上：微信胶囊 → @我 → 回到原位 | IMG_2967 | 高 |
| 2 文章卡片（76） | src/CardGlass.xm `WCGCardGlassApply`、新 `WCGArtStyle` / `WCGArtStyleRestore` | 去掉 0.1-2w 的类名过滤；apptype 5 一次性 `article dump chain= bg=`；玻璃仍走 tag 68 已证实放法（找不到底 = 不动）；标题 → labelColor、其它字 → secondaryLabelColor、缩略图圆角 8；白底由原 fills 清 | 诊断没有 article 行（环形缓冲可能被 seg stretch 冲掉，不确定） | 中：若文章 cell 不是 CommonMessageCellView 子类，layoutSubviews 钩子根本到不了，下一份诊断看 `article dump` 有没有 |
| 3 微信「N条新消息」胶囊 | src/JumpLatest.xm 新 `WCGJumpPillPlace` / `WCGJumpPillUnmove`、`WCGJumpPillRect`（只认下半屏）；src/Pill.xm 新 `WCGPillTint` / `WCGPillTintRestore`；src/AtMe.xm 胶囊高 40 圆角 20 | transform 平移到右边对齐加号、底边 = 输入栏上 10（微信自己 transform 非单位 = 不动）；字 / 箭头 labelColor（tag 55 管，原值换回）；@我胶囊叠在它上面 8pt | 诊断 `chat new msg pill glass cls=UIButton {{325,770.4},{115,40}}` | 中高 |
| 4 长消息 | src/Bubble.xm 新 `WCGSegOneUpdate` / `WCGSegOneSoon` / `WCGSegOneTableTick`；删 `WCGSegStretchPlace` / `WCGSegAttachFor` / `WCGSegNeighbours` / `WCGSegClipRemove`（9499）；src/UIKitHooks.xm UITableView layoutSubviews | 每条消息（键 = `_parentModel` 指针）表格里一块玻璃（tag 9505），挂 cell 父视图里最低 cell 下面；框 = 首段行 ∪ 末段行（`rectForRowAtIndexPath`）减首 / 末段记下的上 / 下边距，宽 = 看得见各段最大；只有整条上下角圆；>2400pt 截到可见 ±400；限频 0.1s 带尾巴；看不见 / reload 拿掉；字不再被裁 | 诊断 `seg stretch total=424/436/431/419` 各段不一 | 中高（cell 若有不透明底色会盖住玻璃） |
| 5 退群监控 | src/LeaveMonitor.xm `WCGLeaveCheck` 重写；新 `WCGLeaveNumIvars` / `WCGLeaveContactSeen` / `WCGLeaveCountFieldCheck` | 参考人数 = 标题人数，没有就用存下的 c；后台列表 ⊂ m、缺 == c − 列表、1–3 个 → 待确认 p（存 plist）；标题人数少了且 p ≤ 少的数 → 马上报；列表还旧 → stale 不动 c；人数涨 p 清；每群每进程第一次必记；CContact ivar 一次性 dump + 等于标题人数的字段候选（不用） | 诊断 `why=nocount`、小群拉人后退群无提示 | 中 |
| 6 「我」页头像 | src/MiscUI.xm 新 `WCGMeTabDumpTick`；UIKitHooks UITableView layoutSubviews | 77 开着时认出最后一个 tab 的根 VC → 一次性 `me avatar dump`；不改 | `avatar global` 只在别的 VC 命中 | 只诊断 |
| 7 视频四角 | src/MiscUI.xm `WCGMediaCornerApply` / `WCGMediaXApply` | 视频 cell 也走图片「白角」处理（同开关）；一次性 `media video tree` | IMG_2975/2976 | 中 |
| 8 长按标题菜单（新开关 79） | 新 src/TitleMenu.xm；src/ChatGlass.xm 建标题胶囊时 `WCGTitleMenuAttach`；Settings 消息组 @我提示下面；WCGKeys `kWCGKeyTitleMenu` | 长按 0.45s → 玻璃菜单（9506）修改备注 / 修改我的群昵称（群）/ 置顶聊天；点 = 记 + toast「下个版本接入」；一次性 `title menu api` | 新需求 | UI 高；接入待下一轮 |
| 9 截图阴影 | src/ScreenshotAI.xm 新 `WCGShotSnap` / `WCGShotOverlayDiff` / constructor | 截图通知时快照，0.3/1/3s 记新视图；不移除 | IMG_2977 | 只诊断 |

### 0.1-2x 诊断前缀（同样内容只记一次 / 限频）
- `seg one n= rows=s.r-s.r|? vis= via=rows|sections|fallback frame= cm=`（每条消息签名变了才记，≤200）；删 `seg stretch`
- `pill stack dx= dy= h=`（≤30）、`pill stack skip why=anim`（一次）
- `article dump chain= bg=` + 视图树（一次）、`article glass cls= via= fills= apptype= ok= labels= thumbs=`
- `leave check room= count= src= list= m= complete= missing= report= why=baseline|baseline-count|nocount|nocount-c|same-c|pending|nocount-partial|nocount-new|nocount-more|rose|same|report|report-pending|stale|partial|nolist|already|nomiss`（每群每进程第一次 + 变了，≤300）
- `leave pending room= n= c= list=`（≤60）、`leave contact dump cls= room= ivars=`（一次）、`leave count field cand room= n= ivars=`（≤20）
- `me avatar dump vc= tv= hdr= … cands=`（一次）
- `media video tree`（一次）
- `title menu api cls= super= sels=`（每类一次）、`title menu show room= items=`（≤20）、`title menu tap= room=`（≤30）
- `shot overlay t= n= | 类{frame} a= win=`（每进程前 3 次截图 × 3）

### 0.1-2x 风险 / 要真机看的
- 长消息玻璃在 cell 下面：微信 cell / contentView 若有不透明底色会把玻璃盖住（看 `seg one` 有而屏幕上没玻璃 = 这个原因）；段 cell 复用 / reload 时下一次表格布局才拿掉旧玻璃（≤0.12s）。
- 微信胶囊用 transform 平移：微信若自己用 transform 做出现动画，动画期间不挪（`pill stack skip`），动画后归位；关掉 74 / 78 时换回。
- 胶囊改字色：微信每次 setTitle 后我们再改一次，可能闪一下绿。
- 退群 p 只在列表 ⊂ m 且数对得上时记；c 是旧值时（离线期间进出多次）可能不记 / 误记，上限 3 人；已报过的人不重复报。
- 截图诊断不看开关，每个进程最多扫 3 次。

## 0.1-2y（修补；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2x `4a7026a`）
依据：诊断 `WCGlow-0.1-2-diag-8afed9a7f527`、截图 IMG_2980（新消息胶囊压在 @ 胶囊上）。

| # | 改动 | 函数 / 文件 | 依据 | 可信度 |
|---|---|---|---|---|
| 1 | 微信「N条新消息」胶囊改**绝对定位**：transform 是单位时直接设 frame（幂等），右边 = 加号右边（= @我胶囊右边）；右侧一列从下往上 = @我胶囊 → 新消息胶囊（间距 8）→ 回到原位；@我胶囊不显示 / 单聊 = 新消息胶囊占它的位置。去掉 0.1-2x 的 transform 平移和 `WCGJumpPillUnmove` | `WCGJumpPillPlace`、`WCGJumpLayout`（JumpLatest.xm）；`WCGAtMeLayout` 多一个 `between` block 参数（AtMe.xm / WCG.h） | `pill stack dx=-18 dy=46 … dx=-540 dy=1380` = 平移每次累加 | 中高 |
| 2 | 「隐藏转发截图」（tag 41）开着时藏 **MMScreenShotWindow**：钩 `makeKeyAndVisible` / `setHidden:` / `layoutSubviews`（`WCGHookOwnOrAdd`，类不在不装）→ hidden=YES、alpha=0；关掉后下次显示把 alpha 换回 1。删掉 0.1-2x 的 `shot overlay` 采样 | `WCGShotWin*`（MiscUI.xm）；ScreenshotAI.xm 删 `WCGShotSnap/OverlayDiff/OverlayInit` | `shot overlay t=0.3 … MMScreenShotWindow{{0,0},{440,956}} a=1.00` | 中（整个截图浮层都会藏，含 AI 入口） |
| 3 | 退群监控：标题人数 **n=1 不再丢**（以前 `n < 2 return`）；标题人数 = 1 且知道自己 = m 里其他没报过的人直接报（`why=report-solo`，不等列表）；进群聊时没有标题人数且 c=0 → c = base（已存成员数），每群每进程一次 `leave check src=appear`；没有记录的群也记 `why=nobase` | `WCGLeaveTitleFromLabels`、`WCGLeaveCheck`、`WCGLeaveRoomAppear`（LeaveMonitor.xm） | `subtitle labels=2 [(1) 17] [测试 17]` 但 0 行 leave title / leave check | 高（原因），中（报出） |
| 4 | 长消息一整块玻璃：via=rows 时框 = rectForRow(首段行)..rectForRow(尾段行) − 固定上 / 下边距（每条消息第一次见到首 / 尾段时记在父消息上 `kWCGSegInsetKey`，没见过 = 6），不再随看得见的段数跳 | `WCGSegOneUpdate`（Bubble.xm） | `seg one … 419/424`、`209/221` 随 vis 变 | 中高 |
| 5 | 一次性 dump：核对触发条件都会走到——`me avatar dump` 本份诊断已有（MoreViewController / TextStateProfileTableView，头像 = `MMHeadImageView{{24,114},{72,72}}`）；`title menu api` 在第一次弹菜单时记（本份有 `title menu show`，dump 在环头被挤掉）；`media video tree` 在第一次处理 VideoMessageCellView 时记（本份有 `media corner cell=VideoMessageCellView`，同样被挤掉）。不改代码，靠 1 / 2 减少刷屏 | — | 诊断 | 中 |

### 0.1-2y 诊断前缀
- `pill stack frame= h=`（目标变了才记）、`pill stack skip why=anim`（一次）
- `shot window hidden`（每进程一次）
- `leave check … src=appear|title|… why=…|report-solo|nobase`（每群每进程第一次 + 变了）

### 0.1-2y 风险 / 要真机看的
- 新消息胶囊若是 Auto Layout 约束定位，微信下一次布局会改回，我们再设一次（可能闪）；微信在做 transform 动画时这次不动。
- 藏 MMScreenShotWindow = 截图后右下角整个浮层（含 AI / 其他入口）都不出现。
- report-solo：标题读成 (1) 就把其他已存成员报为退群；标题误读会误报（只认 ≥15pt、以「(数字)」结尾且唯一）。
- c=base 种子：base 是旧成员集合大小，可能比真实人数旧；只在 c=0 时用。

## 0.1-2z（修补；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2y `9915875`）
依据：诊断 `WCGlow-0.1-2-diag-6ef904df4391`、截图 IMG_2984（新消息胶囊 vs @ 胶囊）、IMG_2983（引用箭头）。

| # | 改动 | 函数 / 文件 | 依据 | 可信度 |
|---|---|---|---|---|
| 1 | 退群监控：记下人数 c ≤ 100 的群，**后台成员列表** ⊊ m 且 缺的人数 == c − 列表人数（含自己，≥1）→ 马上报（`why=report-bg`，同一条 `WCGLeaveInsertTip`），c = 列表人数、m 去掉这些人、p 清空、这次进程的标题人数也记成新数（防止旧标题数 > c 被当「人数涨了」）。c > 100 照旧 pending + 标题确认；重新加入照旧（人数涨 + 在列表里） | `WCGLeaveCheck`（LeaveMonitor.xm，`bgDone` 分支在 tc 分支之前） | 诊断：报出都在进群（title）之后 | 中高 |
| 2 | 微信「N条新消息」胶囊：@我胶囊显示时**宽 = @我胶囊宽**（不显示 = 微信原宽，改之前记下；微信自己排成别的宽就当新原宽）；新消息提示玻璃开着时标题 15pt Medium（= @我胶囊）、`contentHorizontalAlignment` 居中；关掉玻璃换回原字体 / 对齐。高 40 / 圆角 20 / 右边对齐本来就一样 | `WCGJumpPillPlace(…, matchW)`（JumpLatest.xm）、`WCGAtMePillShownWidth`（AtMe.xm / WCG.h）、`WCGPillTint` / `WCGPillTintRestore`（Pill.xm） | IMG_2984、`pill stack frame={{307,768},{115,40}}` | 中高 |
| 3 | 引用「回复」箭头新设置「箭头样式」：箭头（默认）/ 仅文字（`WCGlowQuoteArrowStyle` 1）= 折线和箭头头不画（CAShapeLayer hidden），「回复」位置、引用块位置、所有几何判断照旧；时间让开的框只剩字 | `WCGQuoteArrowStyle`、`WCGQuoteArrowApply`（QuoteDecor.xm，签名 q7 带样式）；设置行 `wcgShowQuoteArrowStylePicker`（Settings.xm） | IMG_2983 | 高 |
| 4 | 性能（行为不变）：@我扫描在节点只是往后加（第一个 / 上次最后一个对象和位置都没变）时只扫新节点 + 上次最后 8 个，前面命中按下标保留；@我胶囊宽按字缓存；诊断 `chat glass top band` / `chat glass overlay` / `edge blur via` / `chat input mode` / `input touch` / `input audit` / `atme scan` 改成签名变了才记（`WCGDiagChanged`，CardGlass.xm） | AtMe.xm、ChatGlass.xm、EdgeBack.xm、InputBar.xm、SearchChatEmbed.xm | 诊断刷屏 | 高（日志）/ 中高（增量扫描） |

### 0.1-2z 诊断前缀
- `leave check … why=report-bg`
- `pill stack frame=`（宽变了也会记）
- `quote arrow … style=0|1`
- `atme scan … incr=1`（增量扫的那次）

### 0.1-2z 风险 / 要真机看的
- report-bg 信任后台列表：c ≤ 100 且缺的人数正好 = c − 列表人数才报；一份恰好缺 N 人的不完整列表会误报（概率低）。
- 新消息胶囊若用 UIButtonConfiguration，`titleLabel.font` 可能被覆盖（字号不变，宽 / 位置仍对）。
- 增量扫描：前面旧节点的字段事后才变（不是最后 8 个）不再被看到；以前只有节点数变了才全扫，差别很小。
- 没做：消息 cell layoutSubviews 级签名缓存——微信自己的 layoutSubviews 会把我们改的样式改回去，跳过不能证明行为一样。

## 0.1-3a（修补；版本号不变：`kWCGPluginVersion` 仍 0.1-2，control 仍 0.12.0；基于 0.1-2z `f04c937`）
依据：诊断 `WCGlow-0.1-2-diag-0f4558f96203`、截图 IMG_2986 / IMG_2985（新消息胶囊）、IMG_2974（「我」页头像）。

| # | 改动 | 函数 / 文件 | 依据 | 可信度 |
|---|---|---|---|---|
| 1 | 微信「N条新消息」胶囊（保留微信自己的按钮）：宽 = 按自己内容量（标题按当时真正的字体 / 属性标题 + 图标 + 6 + 左右各 max(16, contentEdgeInsets)，不小于 sizeThatFits；UIButtonConfiguration = sizeThatFits），不再等于 @我胶囊宽（0.1-2z 那套和 `WCGAtMePillShownWidth` 删掉）；右边 = @我胶囊右边，在它上面 8pt（@我胶囊不显示 = 占它的位置）。位置不对的原因：我们设的 frame 被微信之后的布局改回原位（x≈325、贴屏幕右边），我们只在表格 / 输入栏布局时才再放。现在目标记成聊天页坐标 + 胶囊弱引用，UIButton `setCenter:` / `setBounds:` / `setFrame:` 钩子（WCGHookOwnOrAdd，第一次放胶囊时装；别的按钮只多一次指针比较）把这个胶囊的中心 / 尺寸换成目标（每次 convertPoint 到它当时的 superview 坐标；transform 不碰）；微信把它挪出屏幕 / 藏起来 / 开关关掉 = 放手 | `WCGJumpPillPlace`、`WCGStackFitWidth`、`WCGStackSetCenter/Bounds/Frame`、`WCGStackHooksInstall`、`WCGStackRelease`（JumpLatest.xm） | IMG_2986、`pill stack frame={{296,768},{126,40}}` vs 截图位置 | 中高 |
| 2 | 全局头像圆角（tag 77）：「我」页 MoreViewController 里每个 MMHeadImageView（含顶上 72pt）标成「我」页头像：圆角 = 头像圆角 × 边长 / 40（>40pt 才放大，≤ 边长 / 2），它自己 + 里面 ≤2 层 ≥60% 边长的 UIImageView（MMUILongPressImageView / UIImageView，MMBadgeView 不碰）cornerRadius + masksToBounds；UITableView layoutSubviews（表格属于 MoreViewController）每次重设、1 秒重扫一次；MoreViewController `viewDidAppear:` 后 0 / 0.3 / 1 秒各一次（钩子随全局头像钩子装） | `WCGGlobalAvatarApply`（me 分支）、`WCGMeTabAvatarApplyVC`、`WCGMeTabAvatarTick`（替换 `WCGMeTabDumpTick`）、`WCGMoreHookAppear`（MiscUI.xm）；UIKitHooks.xm | `me avatar dump` MMHeadImageView{{24,114},{72,72}}、IMG_2974 | 中高 |
| 3 | 长按标题菜单（tag 79）真的做事：记待办（5 秒）→ `WCGChatFireMore`（聊天页微信自己的「…」，玻璃浮层 more: 也改用它）→ 每 0.12 秒看导航新推进来的页（页数 > 开始时，转场结束），ChatRoomInfoViewController `viewDidAppear:` 钩子也马上看一次。修改备注：opEditRemarkName（ContactSettingViewController）/ 群聊 showRemarkEdit / 找「备注」行 didSelect（单聊：详情页没有这一行 → 点联系人头像进资料页 →「设置备注和标签」→ opEditRemarkName）；修改我的群昵称：「我在本群的昵称」/「我在群里的昵称」行 didSelect；置顶：「置顶聊天」行 UISwitch setOn:!isOn + ValueChanged（没开关 = onTopSession:），0.3 秒后 pop 回聊天页。找行：visibleCells → 一屏一屏翻（每页 ≤2 次），不调 dataSource cellForRow。置顶状态按会话记内存（我们拨的 / 打开群详情看到的），菜单显示「取消置顶」。toast「下个版本接入」删掉 | `WCGTMStart`、`WCGTMPoll`、`WCGTMRunOn`、`WCGTMFindCell`、`WCGTMTapAvatar`、`WCGTMInfoAppear`（TitleMenu.xm）；`WCGChatFireMore`（ChatGlass.xm） | `title menu api`（showRemarkEdit / onTopSession: / opEditRemarkName）、`chat glass overlay … more={… cv=MMBarItemCustomView}` | 群：中高；单聊备注：中（头像那一跳没证实） |
| 4 | 视频圆角：用户确认没问题，不动 | — | — | — |
| 5 | 删已用完的一次性诊断：`title menu api`、`media video tree`、`media corner image tree`、`quote thumb dump`、`article dump`、`card glass dump`（含 music-cand）、`me avatar dump`、`shot window hidden`、`leave contact dump`、`leave count field cand`、`atme dump`、`avatar global vc`、`chat new msg pill cands`（连带 WCGMediaXLayerDesc / ColorStr / Dump*、WCGLeaveNumIvars、WCGAtMeDump、WCGPillCandLog 等）。失败时才记的（`music tint dump`、`quote decor dump why=`、`msg time dump why=`）和变了才记的状态行保留 | MiscUI / QuoteDecor / CardGlass / LeaveMonitor / AtMe / Pill / InputBar / TitleMenu | — | 高 |

### 0.1-3a 诊断前缀
- `pill stack frame= h= w=fit|orig hook=0|1`（变了才记）、`pill stack fix via=center|bounds|frame`（每种一次 = 微信改回去被我们换掉了）、`pill stack release why=offscreen|offscreen-place|gone|off`（每种一次）、`pill stack hook fail …`
- `me avatar n= sizes= r=`（变了才记）、`me avatar hook fail …`
- `title menu act=remark|nickname|top ok=0|1 via=<类>.<方法 / cell(…,visible|scroll) / switch(…)->0|1 / avatar:… / timeout top=<类> / nomore / superseded>`、`title menu hook fail …`

### 0.1-3a 风险 / 要真机看的
- 胶囊钩子装在 UIButton 的 setCenter / setBounds / setFrame（继承来的就 addMethod 到 UIButton）；只认一个胶囊指针。微信若靠「挪到屏幕外」以外的方式藏（比如 alpha / hidden）我们只管位置不管显隐，没影响。
- 单聊「修改备注」：详情页点头像进资料页这一跳没有设备证实（collection / table delegate / 控件 / 手势依次试），不行会记 `title menu act=remark ok=0 via=timeout top=…`。
- 置顶开关如果不是 UISwitch（自定义控件）→ 走 onTopSession:（参数含义按名字推断 = 新状态）。
- 「我」页 72pt 头像圆角 = 头像圆角 × 1.8（例：10 → 18）；若想和别处一样的绝对值，下轮改一行。

## 0.1-3b（版本号 0.1-3 / control 0.13.0）

| # | 改了什么 | 在哪 | 依据 | 把握 |
|---|---|---|---|---|
| 1 | 「N条新消息」胶囊宽：删掉所有宽度限制（不夹屏宽、不拿 sizeThatFits 兜底、不等于 @我宽、不退回 115）。在我们 15 Medium 字体换上之后量：真正显示字的 UILabel（titleLabel 有字就用它，否则胶囊里 ≤2 层的自定义 UILabel）当时字体 boundingRect + 图标宽 + 有图标 6 + 左右各 max(16, contentEdgeInsets)（配置按钮 contentInsets 左右 16）。标签单行 / NSLineBreakByClipping / 不自动缩字，titleEdgeInsets 清零；自定义标签 sizeToFit 后和小图标一起居中。字 / 字体变了（UIButton setTitle: / 新增 setAttributedTitle:forState: 钩子 → WCGPillStyle → `WCGStackPillContentChanged`）马上重量，右边、底边不动。和 @我胶囊（tag 9503）屏幕上真正的框（convertRect 到 vc.view，含 transform）至少隔 8 | `WCGStackTextLabel`、`WCGStackIconView`、`WCGStackSubDump`、`WCGStackFitWidth`、`WCGStackLog`、`WCGStackPillContentChanged`、`WCGJumpPillPlace`、`WCGJumpUpdate` placePill（JumpLatest.xm）；`WCGPillStyle` + UIButton `setAttributedTitle:forState:`（Pill.xm）；WCG.h 声明 | `pill stack frame={{307,768},{115,40}} w=fit`、IMG_2987「1条新...」 | 中（真正显示字的视图还没证实，看 `pill sub dump`） |

### 0.1-3b 诊断前缀
- `pill sub dump cls= frame= titleEI= imageEI= contentEI= cfg= | <子视图类>{frame} text= pt= lines= lb= fit= [hidden] …`（每个进程一次）
- `pill stack frame= w= textW= font= hook=`（变了才记；替换 0.1-3a 的 `pill stack frame= h= w=fit|orig`）

## 0.1-3c（同一版本号：`kWCGPluginVersion` 仍 0.1-3，control 仍 0.13.0；基于 0.1-3 `ab5fa88`）
依据：截图 IMG_2988（顶部「⌃ 233条新消息」在导航栏下右上、右边伸出屏幕）。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 新开关「顶部新消息按钮位置」（tag 80，`WCGlowTopPill`，默认关，消息功能组「长按标题菜单」下面）+ 滑杆「上下位置」（`WCGlowTopPillPos` 0–1，默认 50%：导航栏下边 → 输入栏上边这段里按钮中心的位置，夹在段内）、「右边距」（`WCGlowTopPillRight` 0–40pt；没设 = @我胶囊右边距 = 屏宽 − 加号右边）。滑杆实时（聊天页在屏幕上时马上放，不在则回聊天页 viewDidAppear 时放） | Settings.xm 行表、开关 tag 80 → `WCGTopPillRefresh`；WCGKeys.h；WCG.h | 高 |
| 2 | 找按钮：聊天页里不在滚动视图下、看得见、文字含「条新消息」、中心在上半屏（下半屏的是底部胶囊，Pill / JumpLatest 照旧）；按钮本身或往上 ≤3 层高 22–56 的视图；0.5 秒最多扫一次（表格 layoutSubviews / 输入栏布局 / 聊天页出现时触发）。宽 = 全部文字（`WCGStackFitWidthEx(…, dump=NO)`，0.1-3b 量法，不设上下限），高不动，点按不碰 | `WCGTopFind`、`WCGTopPillUpdate`、`WCGTopPillAppear`（JumpLatest.xm）；`WCGJumpTableTick` / `WCGJumpToolTick` 不再要求回到最新消息按钮存在；`WCGJumpBarTop` 改传 tool / plus | 中（按钮真身没证实，看 `top pill dump`） |
| 3 | 守位置：同 0.1-3a，只认这一个指针。UIButton → 先装底部胶囊钩子再在 UIButton 上套（链：顶部 → 底部 → UIView）；不是按钮 → 钩 UIView。微信挪出屏幕（藏的动画）= 这次不换但不放手；关开关（放回抓住前的中心 / 尺寸）/ hidden / alpha 0 / 不在了 = 放手 | `WCG_TOP_HOOKS` 生成的 `WCGTopSetCenter/Bounds/Frame{B,V}`、`WCGTopHooksInstall`、`WCGTopRelease`；Pill.xm 字 / 字体变了 → `WCGTopPillContentChanged` | 中高 |

### 0.1-3c 诊断前缀
- `top pill dump cls= sup= frame= text= target= actions= gr= | 子视图…`（每个进程一次）
- `top pill pos frame= pct= r= nav= bar= hook= [textW= font=]`（变了才记）
- `top pill fix via=center|bounds|frame`、`top pill release why=off|hidden|gone|replaced`（每种一次）、`top pill hook fail …`

### 0.1-3c 风险
- 导航栏下边取 `navigationController.navigationBar` 在聊天页里的下边（看不到 = 安全区顶）；微信若用自绘导航栏，`nav=` 会偏小，看诊断。
- 0% / 100% 时按钮整个留在段内（中心被夹），不会盖住导航栏 / 输入栏。
- 新消息提示玻璃开着时 Pill.xm 也会给顶部按钮上玻璃 / 字色（以前就这样）。

## 0.1-3d（同一版本号：`kWCGPluginVersion` 仍 0.1-3，control 仍 0.13.0；基于 0.1-3c `093be95`）
依据：设备诊断 WCGlow-0.1-3-diag-ee2d9cdd52de（`top pill dump … sup=MMEdgeTipsView … target=MMEdgeTipsView gr=UITapGestureRecognizer`）：按钮挪了但点不动 —— 按钮被挪出容器 MMEdgeTipsView 的边界，hitTest 到不了。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 挪容器不挪出按钮：按钮的 superview 是 MMEdgeTipsView（且不是聊天页本身）→ 抓住时记容器原中心 / bounds 和按钮在容器里的偏移 off（同一按钮再抓沿用第一次量的）；容器高 ≤120 → 容器平移到「左上 = 目标左上 − off」，宽高 = max(原, off + 按钮)，按钮中心 = off + 按钮/2（留在容器里）。容器的 setCenter/setBounds/setFrame 钩在 MMEdgeTipsView 上、只认这一个实例；微信挪出屏幕照放行。关开关放回容器 + 按钮原中心 / 尺寸 | `WCGTopCWant`、`WCGTopCSetCenter/Bounds/Frame`、`WCGTopCHooksInstall`、`WCGTopPillUpdate`、`WCGTopRelease`、`WCGTopWant`（JumpLatest.xm） | 中高 |
| 2 | 兜底：MMEdgeTipsView `-pointInside:withEvent:` / `-hitTest:withEvent:`，原结果是 NO / nil 且我们抓着这个实例、点在按钮框里 → YES / 交给按钮（`[btn hitTest:]` ?: btn）。点按动作不碰。容器高 >120 只靠这条 | `WCGTopCPointInside`、`WCGTopCHitTest`、`WCGTopCHeldBtn` | 中高 |
| 3 | `top pill pos` 限流：变了才记，最多 1 行/秒；被压下的在停 0.5 秒后补记最后一行。行尾加 `cont=0|1|2`（0 没抓容器 / 1 只兜底 / 2 挪容器） | `WCGTopPillUpdate` | 高 |

类自己没有的方法是 class_addMethod 加上去的，调原实现时每次现查父类实现（不会跳过后装的 UIView 钩子）。

### 0.1-3d 诊断前缀
- `top pill container cls= frame= sup= clips= off= move=`（每种值一次）
- `top pill chooks ok|fail cls= how=hook|add,…`（一次）
- `top pill cfix via=center|bounds|frame`、`top pill touch via=pointInside|hitTest`（每种一次；有 touch 行 = 兜底接住了点按）

## 0.1-4（版本号 0.1-4 / control 0.14.0；基于 0.1-3d `18394e3`）
依据：截图 IMG_3094–3101（加号底部面板、长按标题菜单、引用块圆角、⌄ 按钮、底部「1条新消息」、长按消息菜单）。新文件 `src/PlusMenu.xm`。
新开关（默认关）：tag 81「加号向上弹出菜单」`WCGlowPlusMenu`（「手势」组，长按加号进设置下面）、tag 82「消息菜单液态玻璃」`WCGlowMsgMenuGlass`（「消息功能」组，隐藏长按菜单按钮下面）。
新视图 tag：9507 加号菜单整屏层、9508 读面板时的窗口截图、9509 标题菜单无感截图、9510 标题菜单输入框弹窗、9511 消息菜单玻璃。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 加号向上弹出菜单：`%hook MMInputToolView -onAttachmentModeChangeButtonClicked:`（头文件里的「+」点按处理）→ `WCGPlusMenuIntercept`：开关开着、sender 是加号（== attachmentButton / WCGPlusFind 结果 / 互为祖先）才接管。每个输入栏第一次：窗口截图（9508）盖住 → 不带动画调原方法开面板 → 每 0.05 秒（≤12 次）在本 scene 所有窗口里找 ⊕ 下面文字是功能名（照片 / 拍摄 / 位置 / 红包 / 转账…只用来定位，≥3 个）的 UILabel，公共祖先往上到不含输入框 / 加号、高 < 0.6 屏 = 面板；项 = 标签往上的 cell / 有 target 的控件 / 同类兄弟 ≥3 的那层；cell → 按 collection 一页一页 setContentOffset 读完所有 indexPath（读完放回），否则面板里所有同类视图（含第二页）。每项：标题、图标（最大 UIImageView 的图；角透明 + 不艳 = 模板图染 labelColor，角不透明 = 整块原样，没图 = 拍那块）、触发（cv / tv delegate didSelect、控件 sendActions、点按手势 WCGGRFireTargets）。再调一次原方法收起（原来没开键盘就 resign），0.12 秒后确认收了才拿掉截图、弹菜单；之后同一输入栏直接弹。菜单：聊天页上整屏层（点外面 / 再点 ⊕ 收起），⊕ 上方液态玻璃卡片（WCGMakeGlassView，26 圆角），4 列 74×84 格，放不下就滚动（先显示靠加号的最下几行），从 ⊕ 处 0.3→1 弹簧长出来。点项：收菜单 → 触发 → 0.6 秒内页面 / 弹窗 / 窗口数 / 键盘 / 输入栏高都没变 = 打开原生面板兜底；读不到面板 / 项 < 3 / 收不起来 = 原生面板留着。长按 / 左滑 / 下滑加号不碰。读面板卡住 3 秒保险放开 | `WCGPlusMenuIntercept`、`WCGPMHarvest/HarvestStep`、`WCGPMFindPanel`、`WCGPMCollect`、`WCGPMFire`、`WCGPMShow`（src/PlusMenu.xm）；钩子 InputBar.xm | 中（面板类 / 项类 / 隐藏状态下触发是否生效都没证实，看 `plus menu dump` / `tap … react=`） |
| 2 | 长按标题菜单：「修改我的群昵称」→「我的昵称」。点项 → 窗口截图（9509）盖住（`WCGTitleMenuQuietNav` → UIKitHooks push 钩子推页不带动画；`WCGTitleMenuBlocksFocus` → UITextField / UITextView becomeFirstResponder 钩子挡住微信输入框，键盘不闪）→ 0.1-3a 的路走到编辑页（opEditRemarkName / showRemarkEdit 每次一次；「备注」行；「我在本群的昵称」行 → 「已触发编辑」）→ 新推进来 / 弹出来的页面里第一个可编辑 UITextField / UITextView（不算搜索栏）读现值 → 截图上弹我们的玻璃输入框（9510，预填）→ 确定：delegate shouldChange… + text + EditingChanged + 通知（UITextView 再 textViewDidChange:）→ 0.15 秒后点保存（右上 UIBarButtonItem customView 控件 / target-action → 页面里「完成 / 保存 / 确定」按钮 → textFieldShouldReturn:）→ 等编辑页自己退（≤3.5 秒）→ popToViewController 回聊天页（不带动画）→ 拿掉截图 → toast「已修改」；没改 = 直接回；取消 = 回；失败 toast 原因。系统 UIAlertController 让输入 → 拿掉截图把原生弹窗留给用户（why=native-alert）。置顶：截图下拨开关（或 onTopSession:），0.25 秒后回聊天页，toast「已置顶 / 已取消置顶」。超时 6 秒。一次性 `title api dump`（CContactMgr / CGroupMgr / ChatRoomMgr / CChatRoomMgr / MainSessionMgr / CContact / ChatRoomInfoViewController / ContactSettingViewController 上含 remark / displayname / nickname / Top 的方法名，只读名字） | `WCGTMStart`、`WCGTMPoll`、`WCGTMRunOn`、`WCGTMFindEditField`、`WCGTMOnField`、`WCGTMShowAlert`、`WCGTMApply`、`WCGTMFill`、`WCGTMFireSave`、`WCGTMSaveWait`、`WCGTMFinish`、`WCGTMApiDump`（TitleMenu.xm） | 群：中；单聊备注：中低（头像→资料页→设置备注和标签那段没证实） |
| 3 | 引用块圆角：第一次见到引用块（类名含 Refer，设备上 MMInputMsgReferView）在它真实类上装 `layoutSubviews` / `setFrame:`（WCGHookOwnOrAdd，加上去的现查父类实现），尺寸变了 / 自己布局时 r = min(气泡圆角, 高/2)：引用块圆角开（tag 50）→ 引用块 + 铺满子视图；玻璃 9494 铺满 + r；缩略图（0.1-2w 记过的）同心圆角重算。值一样不写 | `WCGQuoteReferRadiusHook`、`WCGQuoteRadiusFix`、`WCGQRLayout`、`WCGQRSetFrame`（QuoteDecor.xm）；MiscUI.xm / `WCGQuoteDecorApply` 调 | 中高 |
| 4 | 回到最新消息（tag 74）点了停半路：先照旧 scrollToRow，之后每 0.08 秒看：还在动就等，停了没到真底（contentSize.h − bounds.h + adjustedContentInset.bottom）就再 setContentOffset（前 4 轮带动画，之后不带），≤6 轮；停在真底且下一次还在 = 成功；isTracking / isDragging = 停；再点 = 重来（代数号） | `WCGJumpChase`、`WCGJumpBottomY`、`WCGJumpChaseEnd`、`-[WCGJumpButton wcgTap]`（JumpLatest.xm） | 高 |
| 5 | 底部「N条新消息」胶囊点不动：同 0.1-3d —— 胶囊的 superview（不是聊天页视图）高 ≤120 → 容器平移 + 撑大，胶囊留在容器原偏移；`WCGStackWant` 在容器里按偏移给中心；放手时容器放回。容器钩子改成通用 `WCGCont*`（slot 0 顶部 / 1 底部，类表 ≤3，只装微信自己的类、和已装类有父子关系的不装），顶部 0.1-3d 照旧走它；兜底 pointInside / hitTest 只认抓着的实例 | `WCGStackCWant`、`WCGJumpPillPlace`、`WCGStackRelease`、`WCGContHooksInstall`、`WCGContSetCenter/Bounds/Frame/PointInside/HitTest`、`WCGContOrig`（JumpLatest.xm） | 中高 |
| 6 | 消息菜单液态玻璃（tag 82）：`WCGStyleMenuContentView` 里 v50 深色磨砂换 `WCGLiquidGlassEffect`（没有 = SystemMaterial），tag 9511；用户黑层 alpha 0；每项 getIconImageView 模板图 + labelColor、textLabel / 项里 UIButton labelColor；面板里 ≤1pt 细线 separatorColor；`traitCollectionDidChange:`（WCGHookOwnOrAdd，第一次用时装）再刷；开着时不把 labelColor 记成复用 / 小丑的现场图标色。关掉 = 换回深色磨砂 | `WCGMsgMenuGlassStyle`、`WCGMsgMenuDump`、`WCGMsgMenuTraitHook`（Menu.xm） | 中高（菜单树没 dump 过，看 `msg menu dump`） |

### 0.1-4 诊断前缀
- `plus menu hook hit sender= isPlus= ab=`（一次；没有这行 = ⊕ 点按不走 onAttachmentModeChangeButtonClicked:）、`plus menu dump panel= frame= win= chain= itemCls= hits= conts= kind= pages= [cv= dlg= ds= paging= cs=] | 标题 类 kind= act= img=…`（一次）、`plus menu harvest n= pages= kind= panel= collapsed=`、`plus menu show n= cols= rows= scroll=`（变了才记）、`plus menu tap title= via= react=0|1`（≤40 行）、`plus menu fallback why=nopanel|fewitems n=|collapse failed|notrigger kind=|noreact|busy timeout|…`（每种一次）
- `title edit act=remark|nickname ok=0|1 via=… why=saved|unchanged|cancel|nosave|stay|fieldgone|native-alert|timeout stage= top=|…`、`title menu act=top ok= via=`、`title api dump | 类(n): 方法名…`（一次）
- `quote radius hook cls= how=`（一次）、`quote radius fix h= r= n= round= glass= uni=`（第一次真改值时一次）
- `jump bottom rounds=N ok=0|1 [why=user|gone|short|moving|retap]`（每次点一行）
- `bottom pill container cls= frame= sup= clips= off= move= btn=` / `bottom pill container none sup= iv= hooked=`（一次）、`bottom pill hit= inPill= cont=`（一次）、`bottom pill chooks ok|fail cls= how=|why=`、`bottom pill cfix via=…`、`bottom pill touch via=pointInside|hitTest`（每种一次）；顶部改名 `top pill chooks ok cls=MMEdgeTipsView how=`
- `msg menu dump cls= frame= win= chain= | 子视图…`（一次）、`msg menu glass items= icons= seps= glass=`（变了才记）、`msg menu trait hook how=`（一次）

### 0.1-4 风险
- 加号：读面板要调两次原方法（开 / 收），收的那次微信会切到键盘再被我们 resign（原来键盘开着就留着），都在截图下面；键盘窗口在截图上面，原来开着键盘时能看到一下起落。隐藏状态下触发面板项是否生效没证实，靠 `react=` 判断，没反应才打开原生面板（某些没有可见反应的项可能会多开一次面板）。
- 标题菜单：编辑页第一个输入框当成要改的那个（「设置备注和标签」页若第一个不是备注会改错，看 `via=…>类.输入框类`）；保存后等编辑页自己退，3.5 秒没退 toast「修改可能没有成功」。
- 底部胶囊容器如果就是聊天页视图 / 系统类，不挪容器（`bottom pill container none` / `chooks fail why=system`），只有 0.1-3a 的按钮钩子。

## 0.1-4b（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4 `4bebceb`）
依据：设备诊断 WCGlow-0.1-4-diag（iOS 27.0.1，微信 8.0.81）、截图 IMG_3102（微信「已复制」深色 toast）。新文件 `src/ScrollChase.xm`（共用追滚动）。
新开关：tag 83「菜单背景着色」`WCGlowMenuBgTint`（外观与玻璃；**没存过 = 开**，保留以前一直生效的样子）、tag 84「菜单弹簧动画」`WCGlowMenuSpring`（默认关）、tag 85「提示液态玻璃」`WCGlowToastGlass`（默认关）。
新键：`WCGlowPlusMenuOrder`（加号菜单项标题顺序）、`WCGlowPlusMenuHidden`（隐藏的标题）。新设置子页「加号菜单项目」（手势组，tag 81 下面，`wcgOpenPlusMenuItems` → `WCGPlusItemsController`）。
新视图 tag：9512 toast 玻璃、9513 消息菜单收起替身（快照）、9514 插件自己的 toast（截图遮罩期间也放在最上面）。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1a | 菜单背景颜色 / 浅深透明度那层（kWCGMenuTintKey）有了自己的开关 83；tag 82 玻璃开着时这层永远 alpha 0（只用玻璃）；设置里两条滑杆 + 颜色行 dep = 83 开且 82 关（灰掉），组脚注说明 | Menu.xm `WCGMenuBgTintEnabled`、`WCGStyleMenuContentView`；Settings.xm `menuTintOn` | 高 |
| 1b | 弹出慢：复用 / 小丑 SF 图标按「符号+颜色」NSCache、「复制」图标主色按 UIImage 记一次（以前每次长按都重画 + 逐像素采样）；玻璃染色按签名（项数 / 已模板图标数 / 尺寸 / 浅深 / 玻璃态）跳过重复；`willMoveToWindow:`（WCGHookOwnOrAdd，第一次用到时装）进窗口前再保证一次玻璃 | Menu.xm `WCGSymbolImageWithColor`、`WCGDominantColorOfImage`、`WCGMsgMenuGlassStyle`、`WCGMenuWillMoveToWindow` | 中（慢的真正来源没量过；`msg menu apply phase=` 看是不是进窗口前就染好） |
| 1c | 弹簧（84）：`%hook MMMenuController -setMenuVisible:animated:`：出现 = 原方法 animated:NO + 内容视图加 CA 弹簧（CASpringAnimation transform 0.85→1，stiffness=(2π/0.45)²、damping=2·0.78·√k，opacity 0→1 0.18s，以长按的消息方向为锚；只加动画不改模型值，不跟挪 frame 的代码抢）；`didMoveToWindow` 补一次（0.5s 去重）；收起 = 快照放到聊天窗口同位置缩小淡出 + 原方法 animated:NO。同一开关管标题菜单 / 改名弹窗 / 加号菜单（UIView spring 0.45/0.78/0.6，收起 0.2s 缩到 0.88 淡出） | Menu.xm `WCGMsgMenuSpringOnce`、`WCGMsgMenuGhostOut`；Common.xm `WCGSpringShow/Hide/LayerShow` | 中（微信 animated:NO 的出现路径没证实，看 `msg menu anim`） |
| 2b | 改名确定：弹窗马上收起；修改备注先乐观换标题（微信 titleView 里文字 = 旧备注的大字标签，旧备注空 = 第一个非「(人数)」大字标签；玻璃胶囊重排）+ 马上 toast「已修改」；填字后下一拍就点保存（去掉 0.15s），0.03s 看编辑页退没退（原 0.1s），一退就回聊天页拿截图；流程开始 0.15→0.05s、轮询 0.1→0.05s；失败 = 标题换回 + 失败 toast | TitleMenu.xm `WCGTMApply`、`WCGTMSaveWait`、`WCGTMFinish`；ChatGlass.xm `WCGChatGlassTitleSet` | 中 |
| 2c | 提示液态玻璃（85）：插件 toast = 玻璃胶囊（labelColor 14pt）；微信 toast 运行时认：85 开着时装 `UIView -didMoveToWindow`（只装一次、之后看开关）：40–320×24–120、不在 cell / 导航栏 / 我们的视图里，下一拍看：水平居中（≤24pt）+ 1–16 字标签 +（深底 / 类名含 Toast·HUD·Tips；模糊视图本身只认类名）→ 贴玻璃（模糊视图 = 换 effect）、字 labelColor，类名记住之后直接认；不认的记 `toast cand`（≤8 类） | Common.xm `WCGToastConsider`、`WCGToastGlassify`、`WCGToastGlassRefresh` | 低–中（类没证实，靠 `toast dump` / `toast cand`） |
| 3 | 加号菜单：0.1-4 选择子钩子设备上没进过。现在认加号实例：81 开着时加号上加我们的 UITapGR（`kPMTapKey`），微信的 UITapGR 停用（记着，关开关换回）；`%hook UIControl -sendAction:to:forEvent:` 对标记的加号、抬手那一下、非 WCG 目标 → 吞掉改弹菜单（0.3s 内已弹就只吞）。开 / 收原生面板 = 重放微信的路：0 UpInside target-action / 1 微信点按手势 target（WCGGRFireTargets）/ 2 onAttachmentModeChangeButtonClicked:，读面板时依次试（每条等 0.6s 看面板），开出来的记住。菜单固定 4 列宽、高 2.5 行（露半行）竖滚，从顶开始；顺序 / 隐藏按设置子页；全部隐藏 = 开原生面板 | PlusMenu.xm `WCGPlusMenuTapEnsure`（InputBar `WCGPlusEnsure` 调）、`WCGPMNativeToggleWith`、`WCGPMArrange`、`WCGPMHandle`；Settings.xm `WCGPlusItemsController` | 中（要看 `plus tap dump` 证实微信走哪条） |
| 4 | 回到最新：共用 `WCGChaseStart` 底部模式：到当前底停稳 → `WCGScrollNudge`（delegate 响应的公开 WillBeginDragging / DidScroll / DidEndDragging:NO / DidEndDecelerating）→ ≤0.4s 看 contentSize / 行数长没长，长了再滚新底；≤25 轮 / 4s，手指碰到停；一次性 `jump api dump`（只读方法名） | JumpLatest.xm `wcgTap`、`WCGJumpApiDump`；ScrollChase.xm | 中 |
| 5 | 快速定位引用 / 回原位：加载阶段照旧（节点数轮询，上限按时间差 8–60 轮，长时间段的老消息要这么多），推加载换成 `WCGScrollNudge`；找到后（和回原位）用 `WCGChaseStart` 行模式：滚到原消息居中（回原位 = 锚点回当时高度）→ 停稳再算行位置、漂了再滚 → 那格在屏幕上且 svrId 对 + 连着两次不动才闪；行号对不上重新找；没加载往更早（回原位 = 更新）那头装作拖完。≤25 轮 / 5s。原代码没调微信跳转方法（只有猜名的 loadMore*，`kick=` 里写） | QuoteLocate.xm `WCGQuoteChaseTo`、`WCGQuoteFinish`、`WCGQuoteReturnToAnchor`、`WCGQuoteKickLoad` | 中 |

### 0.1-4b 诊断前缀
- `msg menu apply phase=update|willMove|layout win=0|1`（一次）、`msg menu window hooks will= did=`（一次）、`msg menu anim visible= animated= spring=`（每种一次）、`msg menu spring phase=visible|visible+1|didMove`（每种一次）
- `title edit ok=0|1 ms=… act= via= why=`（ms = 点确定到收尾）
- `toast hook how= ok=`（一次）、`toast dump cls= sup= win= frame= text= bg= r= hint= subs=`（一次）、`toast glass applied cls=`（每类一次）、`toast cand cls= sup= frame= text= bg= ev=`（没认的候选，≤8 类）
- `plus tap dump plus= ctl=目标:动作@事件位… events= grs=类 en= st= dlg= act=… toolSel=`（一次，停用微信手势之前）、`plus menu tap install cls=`、`plus menu hook hit via=tapGR|sendAction|selector sel=…`（每种 via 一次）、`plus menu native try m= via=`、`plus menu native ok m= via=`、`plus menu order saved n= new=`、`plus menu fallback why=nonative|allhidden|nopanel last=…|toggle EXC…`
- `jump api dump vc=类: 方法… | dlg=类: 方法…`（一次）、`jump bottom rounds=N grew=M ms=… ok=0|1 why=nogrow|user|gone|rounds|time|superseded`（每次点）
- `quote locate rounds=N loads=M ms=… ok=0|1 why=visible|user|rounds|time|noload|oldest|deleted|cap|superseded dir=quote|back kick=… jump=none`（每次点 / 回原位）

### 0.1-4b 风险
- 「装作拖完」会让微信以为用户拖过（比如收起新消息提示），WillBegin 后马上配 DidEnd，状态应复原。
- 85 的 UIView didMoveToWindow 钩子全局；开关关着只多一次判断。误认的居中小深色块会被换玻璃（只换底）。
- 加号：停用了微信的点按手势，我们重放它的 target 时手势 state 不是 Ended；微信若检查 state，那条路会无效 → 自动试下一条（看 `native try`）。

## 0.1-4c（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4b `33a3ed3`）
依据：截图 IMG_3105（加号菜单 4 列格子，取来的微信图标被染成黑方块、标签重叠）、IMG_3107（「加号菜单项目」子页纯浅灰）。没有新开关 / 新键 / 新视图 tag。⌄ 回到最新代码没动。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 加号菜单改竖列表（iOS 26 菜单式）：一行一项 46pt，左 SF Symbol（20pt medium，labelColor 模板图）、右标题（16pt labelColor），行间细分隔线（左缩进到文字、浅 8% 黑 / 深 10% 白），按下整行 tertiarySystemFill；宽按最长标题 200–260；高 = 最多 6.5 行（露半行，竖滚），少了按实际；⊕ 上方、右边对齐 ⊕；玻璃卡片 24 圆角（WCGMakeGlassView）；弹簧 84 / 出现收起动画不变；点行照旧触发微信自己的项；顺序 / 隐藏照旧。**不再读 / 用微信面板的图标**（删了取图 / 判模板 / 截图块那几段，`plus menu dump` 里没有 img= 了） | PlusMenu.xm `WCGPMRow`、`WCGPMRowButton`、`WCGPMShow` | 中高（布局纯我们自己的视图；没上机） |
| 1b | 标题 → SF Symbol 共用：`WCGPlusMenuSymbolName`（包含匹配，具体的在前：语音输入 / 输入法 mic、视频通话 video、通话 phone、照片 / 相册 photo.on.rectangle、拍摄 camera、位置 location、红包 envelope、礼物 gift、转账 arrow.left.arrow.right、小微 sparkles、收藏 star、群工具 wrench.and.screwdriver、接龙 list.number、名片 person.crop.rectangle、文件 doc、音乐 music.note、卡券 ticket、直播 dot.radiowaves.left.and.right、投票 chart.bar、待办 checklist、拼单 cart、收款 creditcard）；`WCGPlusMenuSymbol(title, pt)` medium、NSCache，没对上 / 系统没这个符号 → square.grid.2x2 | PlusMenu.xm；声明 WCG.h | 高 |
| 2 | 「加号菜单项目」子页：表格底 = 液态玻璃（iOS 26 UIGlassEffect，旧系统 SystemMaterial 模糊；contentView 浅 14% 白 / 深 18% 黑），表格 / 页面 / 自己弹出的导航底透明；行 = UIBackgroundConfiguration clear + 很淡一层（浅 30% 白 / 深 6% 白）；分隔线淡（10%）、左缩进 58；行左边同一个 SF Symbol（17pt，关掉的行跟字一起变 secondaryLabel）。开关、拖动排序不变；空状态提示叠在玻璃上 | Settings.xm `WCGPlusItemsController` | 中高 |

### 0.1-4c 诊断前缀
- `plus menu show n= list w= h= scroll=`（变了才记，替换以前的 `cols= rows=`）
- `plus menu nosym title=… [sym=…]`（每个标题一次：没对上映射；带 sym= = 映射了但系统没有这个符号）

## 0.1-4d（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4c `ce448d8`）
依据：截图 IMG_3109（⊕ 竖列表深色，滑不动）、录屏（iOS 文件 App 长按菜单：从按住的那项弹簧长出来，收起缩回去）。没有新开关 / 新键 / 新视图 tag。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | ⊕ 第一次点卡 / 没反应：以前每个聊天第一次点要在截图下面开收一次微信面板读项。现在点 ⊕ **马上弹**：标题 = `WCGlowPlusMenuOrder` 去掉隐藏项；从没读过 = 默认表（照片 / 拍摄 / 语音通话 / 位置 / 红包 / 礼物 / 转账 / 收藏 / 文件，只显示不存）。读面板挪到**点菜单项时**：这个输入栏有活着的面板项且有这个标题 → 直接触发（src=live）；没有 → 菜单层先藏起来拍截图（afterScreenUpdates:YES）、盖截图、菜单层挪到截图上面照样缩回 ⊕ → 照旧开面板 / 读 / 收（存顺序，新项追加）→ 触发点的那一项（src=harvest）。兜底不变：读不到 / 项少 = 原生面板留着；标题不在面板里（默认表里有、这个聊天没有）/ 触发不了 / 0.6s 没反应 = 打开原生面板。每个标题第一次触发记 `plus item route`（delegate 类 + didSelect / 控件 target:action / 手势 target:action，外加格子里的手势和控件），一次性 `plus api dump`（只读方法名） | PlusMenu.xm `WCGPMDisplayTitles`、`WCGPMShow`、`-[WCGPMTarget itemTap:]`、`WCGPMLiveItem`、`WCGPMFireTitle`、`WCGPMHarvest(…thenTitle, t0, ghost)`、`WCGPMSnapNow`、`WCGPMSaveHarvestOrder`、`WCGPMRouteLog`、`WCGPMApiDump` | 中高（弹菜单纯我们自己的视图；隐藏状态下触发仍靠 react=） |
| 2 | 弹簧（84）改成「从来源长出来」：`WCGGrowShow/Hide`（UIView：平移到来源中心 + 等比缩到来源大小 0.06–0.6，阻尼 0.8 / 0.45s，透明 0→1 0.16s；收起阻尼 1.0 / 0.36s 缩回来源、0.1s 后淡出）、`WCGGrowLayerShow`（CA 版，只加动画不改模型值）。⊕ 菜单来源 = ⊕；消息菜单 MMMenuContentView 来源 = 长按那条消息朝菜单一边的箭头点（`WCGMsgMenuSource`，x 夹在菜单宽里，大小 ≤60×30），收起快照缩回同一点；标题菜单来源 = 标题胶囊。没有暗层 / 模糊 / 按住滑选。改名弹窗不变（仍 `WCGSpringShow/Hide`）。84 关着 = 原样。删了 `WCGSpringLayerShow` | Common.xm；Menu.xm `WCGMsgMenuSpringOnce`、`WCGMsgMenuGhostOut`；TitleMenu.xm `srcRect`；PlusMenu.xm `WCGPMAnimateOut` | 中高（消息菜单来源依赖 setTargetRect 记下的矩形，5s 内有效） |
| 3 | ⊕ 菜单滑不动：行是 UIButton，系统 `touchesShouldCancelInContentView:` 对 UIControl 返回 NO，按在行上一拖被按钮吃掉。现在：整屏透明底层（菜单层本身）挂点按手势，`gestureRecognizer:shouldReceiveTouch:` 菜单里返回 NO；行放在 `WCGPMScrollView`（touchesShouldCancelInContentView: 一律 YES，delaysContentTouches / canCancelContentTouches YES），竖向弹跳、显示滚动条（能滚时弹出闪一下） | PlusMenu.xm `WCGPMScrollView`、`-[WCGPMTarget gestureRecognizer:shouldReceiveTouch:]` | 高 |

### 0.1-4d 诊断前缀
- `plus menu open ms= src=saved|default n=`（点 ⊕ 到菜单建好，≤30 行）
- `plus menu tap title= via= ms= src=live|harvest react=0|1`（ms = 点项到真触发；via=none 时带 why=notitle / kind=，≤40 行）
- `plus item route title= cls= sel= kind= [ip= ds= cell= gr=类:动作 ctl=类:动作 view=]`（每个标题一次）
- `plus api dump cls=类<父类 n=N: 方法名…`（每个进程一次，一类一行，长了 `cont:` 续行）
- 去掉：harvest 后自动弹菜单（`plus menu harvest` 仍记，读面板只在点项时发生）

## 0.1-4e（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4d `891b5d6`）
依据：截图 IMG_3112 / 3114（设置面板顶栏多一块玻璃胶囊）、IMG_3113（⊕ 菜单滚动条贴右边）、IMG_3115（消息菜单从消息下面那点长出来）、IMG_3116 / 3117（⊕ 菜单 + 想要的最近截图气泡）、
设备诊断 WCGlow-0.1-4-diag-92a7669da8d8（每个 ⊕ 项都走 SelectAttachmentViewController -OnAttachmentClicked:，AttachmentButton，面板 SelectAttachmentView 16 项 2 页；每个聊天第一次点项 src=harvest 260–345ms）。
新文件 `src/PlusShot.xm`。新开关 tag 86、新键 `WCGlowShotSend`、新视图 tag 9515 / 9516 / 9517。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 设置面板顶栏的胶囊：**原因是 tag 85 提示液态玻璃的 toast 识别**，不是 0.1-4c 子页玻璃。顶栏是普通 UIView（居中、里面「闹闹」/「外观与玻璃」等 1–16 字标签），早先诊断里有 `toast cand cls=UIView sup=UIView frame={{50, 212}, {340, 56}} text=闹闹`；识别一旦把 "UIView"（微信自己的 toast 也是普通 UIView）记成「认得的 toast 类」，之后所有居中带短标签的 UIView 都被贴一块 h/2 圆角玻璃 = 那块胶囊（主页 / 子页都有）。修：通用 UIKit 类（UI / _UI 开头）不再记成认得的类，每次都要过深底 / 类名判断；插件自己的视图 / 页面（类名或所属视图控制器 WCG 开头）一律跳过（`toast skip own vc=` 记一次）；下一拍判断前再过一遍尺寸 / 祖先。另外 0.1-4c「加号菜单项目」子页的「导航底透明」只在自己弹出、根就是这一页的导航上做（推进别人的导航不碰外层） | Common.xm `WCGToastQuickReject`、`WCGToastConsider`、`WCGToastGenericClass`；Settings.xm `WCGPlusItemsController -viewWillAppear:` | 高 |
| 2 | ⊕ 菜单滚动条：系统的关掉；自己画 3pt 圆角条，离右 6pt，上下缩进 28（卡片圆角 24 以内），浅色 32% 黑 / 深色 42% 白；滚动时出现（scrollViewDidScroll），停 0.8 秒淡出；拉过头变短；打开时能滚就闪一下 | PlusMenu.xm `WCGPMScrollView -wcgIndUpdate / -wcgIndFlash`、`WCGPMTarget` 滚动代理 | 高 |
| 3 | 菜单动画（tag 84）：**⊕ 菜单 / 标题菜单** iOS 26 有 `UIGlassContainerEffect`（NSClassFromString + init + setSpacing: 核对，`WCGMakeGlassContainer`）时 = 容器里菜单玻璃（下）+ 来源替身玻璃（上：⊕ 后面 9473 圆玻璃 / 标题胶囊同大小同圆角，里面是 ⊕ 图标 / 标题字快照）；出现 = 菜单玻璃 frame + 圆角从来源那块弹簧长到最终位置（阻尼 0.8 / 0.5s，内容 0.1s 后淡入），像水滴从来源下面分出来，0.5s 后替身 effect=nil 化掉露出真的；收起 = 替身变回玻璃、内容淡出、菜单缩回来源并入（阻尼 1 / 0.4s）、最后一起化掉。没有容器 = 0.1-4d 长出 / 缩回。⊕ / 标题胶囊按下缩到 0.92 弹簧回（`WCGPressAnimSetScale`；⊕ 没有按下动画时装一个）。**消息菜单**（微信自己的视图，不进容器）：来源改成长按那条消息朝菜单那条边（菜单在上 = 消息上沿，在下 = 下沿；x 取消息和面板横向重叠范围里的消息中线），用 setTargetRect 的 view + rect 换算，不再夹在菜单 bounds 里；先 layoutIfNeeded 让「贴近消息」位移做完再算，位移发生在弹簧开始 0.25s 内就按新位置重锚（0.1-4d 的错位 = 先算来源、菜单 frame 后被往下挪）。动画期间那条消息的快照（tag 9517）盖在菜单上面（菜单从消息下面出来），消息和快照一起轻按 0.97 | Common.xm `WCGMakeGlassContainer`、`WCGPressPulse`、`WCGPressAnimSetScale`；PlusMenu.xm `WCGPMShow`、`WCGPMMorph`、`WCGPMMorphHide`、`WCGPMSourceGlassRect`；TitleMenu.xm `onLongPress:` / `dismiss`；Menu.xm `WCGMsgMenuSourceEx`、`WCGMsgMenuSrcProxy`、`WCGMsgMenuReanchor` | 中（容器融合看不到设备效果；消息菜单锚点高） |
| 4 | ⊕ 菜单开着时别处滑不动：整屏层改 `WCGPMPassView`，hitTest：菜单 / 截图气泡里照常；⊕（来源圆玻璃 ±6）返回 nil 交给 ⊕（再点 = 收起）；别处 = 安排收起（每层一次）+ 返回 nil → 触摸直接落到聊天列表，同一下就能滚。去掉了整屏点按手势 | PlusMenu.xm `WCGPMPassView` | 高 |
| 5 | ⊕ 菜单滚动位置：收起时存进聊天页根视图的关联对象，下次在同一个聊天页实例里打开放回（夹在范围里）；输入栏出窗口且聊天页已不在导航栈里 = 清掉（被别的页盖住不清） | PlusMenu.xm `WCGPMSaveOffset`、`WCGPlusMenuToolLeft`（InputBar.xm `didMoveToWindow` 调） | 高 |
| 6 | 收藏表情页底部模糊升高：系统 bottom edge（UIScrollEdgeElementContainerInteraction）原来挂在 MMInputToolView 上，设备上它是整屏高（{0,0,440,956}），里面子视图一伸上来模糊就跟着升高。现在挂输入栏这一行的容器（胶囊往上、在输入栏里、高 ≤ 160 的最高祖先 = InputToolContainerView），换宿主时 removeInteraction: 旧的；变体模糊路底部上沿夹到这一行顶 − 40；键盘 DidChangeFrame / DidHide 也重算 | ChatGlass.xm `WCGCGEdgeBlurUpdate`、`WCGCGBotClampLog`、`WCGCGBotKeyboardObserve` | 中（宿主换到容器后系统是否照样画需要上机看） |
| 7 | 新开关「长按截图发送」（tag 86，默认关，依赖 81）：⊕ 菜单开着（0 / 0.15 / 0.4 / 0.8 / 1.3s）和读面板时，运行时找微信的最近截图建议（本 scene 所有窗口、不是我们的、不在消息 cell 里、可见的竖长 UIImageView，往上到 ≤ 0.6×0.5 屏的最大祖先），找到：一次性 `shot dump` / `shot api dump`（只读名字），微信那块透明（收起后它出了窗口 / 10 秒后换回），⊕ 菜单左上方我们的玻璃气泡（图 84pt 宽、圆角 11，尾巴朝下；iOS 26 容器里一块转 45° 的小玻璃融成尾巴，旧系统遮罩画三角）+ 右边竖「原图」胶囊（点了切换，绿勾）。长按图 0.35s = 中等震动 → 触发微信那块自己的点按手势 / 控件 → 收菜单；1.5s 内出新页面且有「发送」控件：原图选了就点页面里标题含「原图」的控件（没选中才点），再点「发送」；没有「原图」控件 / 没出预览 = `shot original unsupported`，照常发 | src/PlusShot.xm；Settings.xm 行；PlusMenu.xm 调 `WCGShotMenuShown` / `WCGShotMenuHiding` / `WCGShotScan` | 低（微信在我们菜单这条路上会不会出这个建议没证实，要看 `shot found` / `shot none`） |
| 8 | 第一次点项闪：菜单出来后下一拍「预读」：重放微信开面板（不带动画）→ 同一拍 layoutIfNeeded → 找面板 / 读项 → 收起，这一拍不提交屏幕 = 看不到（mode=sync）；同一拍没建好 → 把 SelectAttachmentView（设备证实的类名）设 alpha 0，每 0.05s 再找（mode=async），找面板 / 看收没收时把我们设的透明当 1，收好后换回。开收面板前记聊天表格 contentOffset，收好后内容没变就放回。键盘开着不预读（点项时再读，同样不截图）。预读在跑时点项 = 排队，读完马上触发。**不再截图盖住**（删了 WCGPMSnapNow / 截图层逻辑） | PlusMenu.xm `WCGPMPrewarmIfNeeded`、`WCGPMHarvestRun`、`WCGPMHarvestStep(…sync)`、`WCGPMHidePanelsIn` / `WCGPMRestorePanels`、`WCGPMTableSave/Restore` | 中高（sync 能不能在同一拍读到要看 `plus prewarm … mode=`） |

### 0.1-4e 诊断前缀
- `toast skip own vc=…`（每个类一次）
- `plus menu outside pass pt=`（前 3 次）、`plus menu offset restored` / `plus menu offset cleared`（一次）
- `plus prewarm ok=0|1 ms= mode=sync|async n= [collapsed=] [why=]`（≤30）、`plus prewarm ok=0 ms=0 mode=skip why=kb`（一次）、`plus prewarm table offset restored`（一次）
- `menu morph type=plus|title|msg container=0|1 anchor=…`（每种一次；msg 带 src= / win=）、`msg menu spring reanchor`（一次）
- `bottom glass clamp from=<类>@<y> to=<y>`（变了才记，≤20）
- `shot found phase= cls= routes=`、`shot none phase=menu|nospace`、`shot dump …`（一次）、`shot api dump cls=…`（一次）、`shot route cls= sel= kind= ok= orig=`（≤20）、`shot original via=preview … | unsupported (…)`、`shot sent via=preview|direct …`

### 0.1-4e 风险
- 容器融合、玻璃 frame / cornerRadius 动画在 iOS 26/27 上的观感没上机；没有容器的系统走旧动画。
- 底部系统模糊换到 InputToolContainerView 后如果系统不画（像 0.1-2j 空容器那次），`edge blur bot sys` 后面会看不到效果，需要退回。
- 截图发送完全取决于微信是否在我们的路上建出最近截图建议；原图只走预览页里的「原图」控件。

## 0.1-4f（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4e `4734691`）
依据：设备诊断 WCGlow-0.1-4-diag-3cd8597a35af（prewarm ok=1 sync 67–130ms、outside pass 正常；`shot dump cls=UIButton sup=MMInputToolView frame={{360,756},{81,110}} img=40x55 | gr _UISelectionInteraction | ctl MMInputToolView:onSendCaptrueButtonClicked:`；`shot route kind=gr` → `react=0`），
截图 IMG_3120（⊕ 变形时圆里套方 = 替身 + 整个按钮快照）、IMG_3121/3122（标题替身胶囊叠在真胶囊上 = 双层）、IMG_3128（截图气泡空的、深色内框，「原图」太窄竖排，气泡太靠左）。
新视图 tag 9478（底栏常驻玻璃容器，在跳过区间里）、9518（导航栏常驻玻璃容器）。新键 `WCGlowAtMeHandled`、`WCGlowAtMeHandledOrder`。没有新开关。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 菜单真玻璃融合，替身 / 快照全删。⊕ 菜单：tag 84 开 + 有 UIGlassContainerEffect + ⊕ 后面我们的 9473 圆玻璃在底栏容器里 → 菜单玻璃插进**同一个容器**（圆玻璃下面），从圆玻璃那块弹簧长到菜单位置；收起缩回并入、effect=nil 化掉再拿掉。标题菜单同理进导航栏容器（标题胶囊玻璃下面）。`WCGFusionOpen`：容器 contentView → … → 聊天页根视图（不含）这一串 clipsToBounds 关掉（记着换回；有 layer.mask / maskView = 失败不改）；容器 frame 扩到包住菜单（里面玻璃按差值平移，容器标记融合中，常驻布局这时不设回）；这一串每层排在上面、和菜单相交的兄弟视图淡掉（输入栏里伸出去的微信截图建议、聊天页上的胶囊等；我们的菜单层 / 截图层 / 弹窗 / 渐变模糊不动；`WCGFusionFaded` 让 PlusShot 找视图时把它们当看得见）。触摸：整屏层（⊕ `WCGPMPassView` / 标题 `WCGTMPassView`）先把落在菜单玻璃里的点交给菜单玻璃自己的 hitTest（输入栏 / 浮层的 pointInside 管不到 bounds 外面，不钩微信类）；层被拿掉（任何路径）时 willMoveToSuperview 里拿掉菜单玻璃 + `WCGFusionClose` 全部换回；上一个还在收起动画里又打开 = 先拿掉上一个。容器自己的 hitTest 对容器 / contentView 返回 nil（`WCGGlassCtrView`）。不行（没容器 / 没来源玻璃 / 遮罩…）→ 记原因退回 0.1-4d 长出 / 缩回（没有替身）。按下 0.92、0.1-4e 外面穿透、每聊天滚动位置、自己的滚动条、预读不变；读面板 / 找面板跳过 9478 | Common.xm `WCGGlassCtrView`、`WCGFusionOpen/Close/Active/Faded`；PlusMenu.xm `WCGPMShow`、`WCGPMMorph`、`WCGPMMorphHide`、`WCGPMRealTeardown`、`WCGPMPassView`、`WCGPMSourceGlassRect`；TitleMenu.xm `WCGTMPassView`、`WCGTMTeardown`、`onLongPress:`、`dismiss` | 中（容器里玻璃伸出父视图后的渲染 / 融合观感要上机；失败路径有日志） |
| 2 | 常驻玻璃容器（spacing 4 = 平时分开，靠近 / 菜单才融）：**底栏** 输入框胶囊 9474 / 按钮圆 9473 / ⤢ 9475 → 每个输入栏一个容器 9478（输入栏上强引用），放在这些视图的最近公共父视图里、包含它们的最下面一支下面，frame = 父视图 bounds；玻璃按 bounds + center 换算进去（按下缩放 transform 不受影响），tag / 跟随 hidden 不变；语音模式容器也在「按住 说话」下面；关掉 / 过期清理连容器一起拿掉。**导航栏** ‹ / 标题胶囊 / 右胶囊三块玻璃挪进浮层最底下的容器 9518，`WCGCGGlassSync` 每次布局 / 标题变了按控件同步（hidden / alpha 也同步），按下缩放目标加上玻璃（控件自己不再加白层 `WCGPressAnimNoHighlight`）。**新消息胶囊**（MMEdgeTipsView 那块，和底栏不在一支树里）自己一个容器（容器带 9477）。都去掉 0.5pt 描边。没有 UIGlassContainerEffect = 原来放法，只去描边。底部渐变模糊找胶囊玻璃那一行时按容器所在父视图算 | SearchChatEmbed.xm `WCGInCtrContent`、`WCGInCtrEnsureBelow`、`WCGInCtrRemove`、`WCGInputGlassBehind(tool,…)`、`WCGInputGlassFor`；ChatGlass.xm `WCGCGOverlayOf`、`WCGCGGlassSync`、`WCGChatNavTitleGlass`、`WCGCGEdgeBlurUpdate`；Pill.xm `WCGPillStyle` | 中高 |
| 3 | 长按截图发送：发送只走控件 `[按钮 sendActionsForControlEvents:TouchUpInside]`（优先 action 含 SendCaptrue），永远不触发 _UISelectionInteraction 手势；图依次取按钮 currentImage / imageForState:Normal / currentBackgroundImage / imageView.image / 子视图里最大的 UIImageView，太小或中间透明（像框）的不要；没图不出气泡。气泡：图铺满整块玻璃（圆角 16 裁剪，去掉内框），「原图」横胶囊（字 + 圆圈一行，高 34）在气泡右边，两个一起右对齐菜单右边，尾巴朝下靠右。微信缩略图菜单开着期间每 0.25s 压回 alpha 0，收起马上换回（发过 = 等微信收走 / 10s）。发完 1.5s 看聊天表格行数 / 最上层页面 → react；出预览页走原来的预览「原图」/「发送」；直接发了且选了原图 = `shot original unsupported` | src/PlusShot.xm `WCGShotPickImage`、`WCGShotImageLooksFilled`、`WCGShotShowBubble`、`WCGShotKeepHidden`、`WCGShotSend`、`WCGShotRowCount` | 中高（发送路径设备证实；图源要看 `shot img src=`） |
| 4 | @我提示：已处理 svrId 按群存 NSUserDefaults（`WCGlowAtMeHandled` 群 → 数组，每群最新 300；`WCGlowAtMeHandledOrder` 最近顺序，最多 100 群），进群第一次布局时读进内存集合，标记（点跳 / 看到）1 秒后合并写；重启后不再出来 | AtMe.xm `WCGAtMeStoreInit`、`WCGAtMeLoadRoom`、`WCGAtMeMarkHandled`、`WCGAtMeSaveSoon` | 高 |

### 0.1-4f 诊断前缀
- `menu morph real type=plus|title container=0|1 clip_fixed= fallback=-|noglass|nosrc|noctr|mask:<类>|chain|busy|exc:…`（每种一次）
- `chat glass ctr nav=0|1`、`chat glass ctr bottom=1 host=<类> tool=0|1` / `bottom=0 why=noeffect`、`chat glass ctr pill=0|1`（各一次）
- `shot img src=currentImage|imageForState|currentBackgroundImage|imageView|subview|none(cands=n) size=`（每种一次）、`shot img none (no bubble)`、`shot route kind=ctl ok= act= orig=`（≤20）、`shot sent via=ctl react= rows=a>b vc= top=`（≤20）、`shot sent via=none (no control)`、`shot original unsupported`
- `atme handled loaded room= n=`（每群数变了才记）

### 0.1-4f 风险
- 菜单玻璃在常驻容器里、伸出容器原 bounds：靠扩容器 frame + 解裁剪；若 iOS 的容器渲染仍裁到别处，会看到菜单被切 → 看截图，必要时把 `WCGFusionOpen` 失败退回 0.1-4d。
- 融合期间淡掉的兄弟视图（引用条、置顶横幅、胶囊）在菜单收起时才回来。
- 底栏容器挂在按钮公共父视图里；如果微信把语音 / ⊕ / 输入框放在不同父视图，容器会上移到公共祖先（不出输入栏），层次可能比原来低（看 `chat glass ctr bottom host=`）。

## 0.1-4g（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4f `ed38ada`）
依据：设备诊断 WCGlow-0.1-4-diag-88961c00d8a1（截图建议 = MMInputToolView 里的 UIButton {{360,756},{81,110}}，currentImage 165x165；控件 onSendCaptrueButtonClicked: → 弹 NSKVONotifying_MMCapturePreviewBrowserController，「原图」UIButton 可点，发送 = OnSend:，react=1；prewarm sync 69–112ms 在每个聊天第一次点 ⊕），
截图 IMG_3132（⊕ 按下灰底）、IMG_3134 / 3136（气泡图铺满、玻璃边没了；原图横排）、IMG_3137（菜单收起后微信「你可能要发送的照片」又出来）、IMG_3128（要的竖「原图」胶囊）。没有新开关、新键、新 tag。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 长按截图发送 = 看不见的预览：触发建议按钮控件前立 1.5 秒标记；标记在时 present / push 的页面（或导航里的页）是 MMCapturePreviewBrowserController → 不带动画；present：样式 FullScreen/Automatic/PageSheet/FormSheet 改 OverFullScreen（聊天页不撤）+ 被弹的页 view.alpha 0；push：窗口快照盖住。每 0.03 秒看预览上没上窗口 → 我们「原图」开着就点它的「原图」→ 下一拍点「发送」（OnSend:），微信自己收；1 秒没发出 = 显出（alpha 1 / 拿掉快照）；发完 2 秒还没收 = 显出。长按开始中等震动（原来就有）。接管了旧的 0.1-4f 预览轮询不再动 | PlusShot.xm `WCGShotPreviewIntercept`、`WCGShotHideDrive`、`WCGShotHideReveal`、`WCGShotHideFinish`；UIKitHooks.xm push / present 钩子最前面 | 中（present 还是 push、OverFullScreen 下微信收页面要上机看 `shot preview dump` / `shot hidden intercept`） |
| 2 | ⊕ 预读挪到聊天页 viewDidAppear（每个聊天页实例一次，0.6 秒后；键盘收着、表格没拖 / 没惯性、没弹页、菜单没开才做，不满足每 0.3 秒再看 ≤ 6 秒）。预读时：已有 SelectAttachmentView 先透明，找到面板后面板 + 它外面的专用容器（不含输入栏 / 大表格、高 < 0.6 屏，≤ 3 层）透明，收起后透明多留 0.6 秒再换回；输入栏 frame、表格 frame / contentInset 记下，收起后不一样就不带动画换回并去掉层上的动画。点 ⊕ 时有活着的面板项 = 不再预读；没有（键盘开着等）走原来的 tap 预读（同样看不见）。兜底开原生面板前先换回透明 | PlusMenu.xm `WCGPlusMenuChatAppear`、`WCGPMAppearTry`、`WCGPMPrewarmIfNeeded(…, when)`、`WCGPMHidePanelChain`、`WCGPMLockRestore`、`WCGPMRestorePanelsLater`；InputBar.xm 聊天页 viewDidAppear | 中高 |
| 3 | 截图气泡：带尾巴的液态玻璃（容器里转 45° 小玻璃融成尾巴），图缩进 6pt（玻璃一圈当边框），图圆角 12、玻璃圆角 18。微信给的卡片图（深色圆角底 + 尾巴）先裁成里面的缩略图（≤96 边小图，按底色差的行 / 列内容框，面积 15–92%、竖长才用）；相册已授权（全部 / 有限）时换成相册 10 分钟内最新截图（PhotoKit 公开 API，类用 NSClassFromString，不链 Photos） | PlusShot.xm `WCGShotShowBubble`、`WCGShotTrimCard`、`WCGShotPhotosUpgrade` | 中（裁剪是启发式，看 `shot img trim` / `shot img src=photos`） |
| 4 | 「原图」= 竖的窄胶囊（36 宽，「原」「图」竖排 15pt，圆圈 / 勾在下面，高 ≤ 气泡高），在气泡右边，两个一起右对齐菜单右边 | PlusShot.xm `WCGShotShowBubble`、`WCGShotOrigRefresh` | 高 |
| 5 | 语音 / 表情 / ⊕（微信 UIButton）按下不变灰：高亮图 = 普通图、选中+高亮图 = 选中图，高亮 / 选中+高亮背景图 = 普通 / 选中背景图，adjustsImageWhenHighlighted = NO；每次输入栏布局对一遍（只在不一样时设，微信换图后自动跟上） | SearchChatEmbed.xm `WCGInBtnNoHL`（在 glassBtns 循环前） | 中高（灰底若来自别处看 `input btn hl dump`） |
| 6 | tag 86 开着：输入栏上的截图建议按钮（target-action 含 SendCaptrue）一直钉成看不见（WCGPinInvisible + userInteractionEnabled NO；钉不了 = alpha 0）；MMInputToolView layoutSubviews 和 didAddSubview:（WCGHookOwnOrAdd，开关开着第一次用时装）时认。我们的气泡只在 ⊕ 菜单开着时出（钉住的按钮微信「想显示」= 有截图 → 用它的图），关菜单一起收；钉住的按钮不再换回 alpha。关开关 = 下一次布局解钉换回 | PlusShot.xm `WCGShotNativeCheck`、`WCGShotPinNative`、`WCGShotUnpinAll`、`WCGShotToolDidAdd`、`WCGShotTake`；InputBar.xm layoutSubviews | 中高 |
| 7 | 系统可交互玻璃（iOS 26 UIGlassEffect setInteractive:，运行时核对）：控件挪进它自己那块玻璃的 contentView（`WCGGlassAdopt`），contentView.bounds.origin = 玻璃左上角在控件原父视图里的坐标 → contentView 坐标系 = 原父视图坐标系，frame 数值 / 屏幕位置 / 微信和我们的布局代码都不变；玻璃挪了 `WCGGlassAlign` 再对。装了控件的玻璃 isa 换 `WCGAdoptGlassView`、容器 `WCGGlassCtrView`：被拿掉前（willMoveToSuperview:nil）控件放回原父视图（按 tag 清理 / 关开关 / 换父视图都走得到）。用在：底栏按钮圆玻璃（语音 / ⊕ / 不在胶囊里的表情，只在常驻容器模式；扫描候选时把挪进去的按钮补上），导航 ‹ / 标题胶囊 / 右胶囊（容器模式）；回到最新按钮的玻璃在按钮里面 → 玻璃自己接触摸 + 点按手势（和系统交互同时认）调 wcgTap。可交互时这些按钮的按下缩放目标清空（不再 0.92）；没有 iOS 26 = 原样 0.92 | Common.xm `WCGGlassMakeInteractive`、`WCGGlassAdopt`、`WCGGlassAlign`、`WCGGlassRelease`；SearchChatEmbed.xm `WCGInputGlassBehind`、`WCGInAdopted`；ChatGlass.xm `WCGCGGlassSync`；JumpLatest.xm `wcgGlassTap:` | 中低（果冻要上机看；输入框胶囊没做） |
| 8 | 右边胶囊收起往左漂：容器 / 胶囊钉位置的 setFrame: 改成先换成要的再交给原实现（以前先设微信算的、再拉回 = 动画块里起一段往左的动画）；容器 setCenter / setFrame：动画块里微信要的中心比上一次往右挪 > 2pt，或挪出屏幕 = 在收 → 送到屏幕右边外面（左边 ≥ 屏宽 + 6，同一段动画，淡出照旧），之后都留在外面；往左回来 = 又出来照常钉住；收着时我们自己的摆放不做（`gEdgeOwnSet` 区分自己的调用） | JumpLatest.xm `WCGEdgeFilter`、`WCGContSetCenter`、`WCGContSetFrame`、`WCGStackSetFrame`、`WCG_TOP_HOOKS` | 中 |
| 9 | 预读不跳表格：保存位置前先停惯性（setContentOffset:当前 animated:NO）；预读期间 + 收起后 0.5 秒吞 BaseMsgContentViewController ScrollToBottomAnimated: / ScrollToBottomAnimatedAndLoadMoreNode（%hook，只在标记在时不调原方法）；收起后内容没变就放回原位置；聊天页出现时的预读本来就不在滚动时做 | PlusMenu.xm `WCGPMTableSave`、`WCGPMTableRestore`、`WCGPMShouldSuppressScroll` | 中高 |

### 0.1-4g 诊断前缀
- `shot hidden intercept mode=present|push vc= host=`（每种一次）、`shot preview dump cls= present= host= style= ctls=`（一次）、`shot sent via=hidden-preview ms= orig= mode= ctl=`（≤20）、`shot hidden reveal why=timeout|sendgone|exc|notdismissed mode= ms=`、`shot hidden gone before send`
- `shot native hook didAddSubview=`（一次）、`shot native hidden pin= cls= frame=`（变了才记）、`shot native hidden off`、`shot found phase= cls= pinned=1`
- `shot img trim from= to=`、`shot img src=photos size=` / `shot img photos=noauth|none|nocls`、`shot bubble layout bub= pill= inset=`（变了才记）
- `plus prewarm ok= ms= mode= n= when=appear|tap`（≤30）、`plus prewarm ok=0 ms=0 mode=skip why=kb|scroll|busy when=`、`plus prewarm keep offset from= to= suppressed= when=`（≤20）、`plus prewarm lock restored tool,table,inset,`、`plus prewarm suppressed scroll`
- `input btn hl dump cls= frame= img n= h= s= sh= bg … sel=`（前 3 个按钮各一次）、`input btn hl applied cls=`
- `glass interactive n= reparent=`（第一次后 2 秒一行）
- `edge tip hide start who= off= anim= dx=`、`edge tip hide seq who= req= anim= | t= c= pres= tf= a= pa= p= ptf= …`（一次）、`edge tip show again who=`

### 0.1-4g 风险
- 看不见的预览：present 改 OverFullScreen 后聊天页收回时不走 viewWillAppear / viewDidAppear；微信若在预览里异步才启用「发送」，1 秒内没发 = 显出来让用户自己点。
- 可交互玻璃挪了微信按钮：微信若对这几个按钮用约束 / 把它们 addSubview 回原父视图，下一次布局会再挪进去（位置不跳）；若出问题，可把 SearchChatEmbed `WCGInputGlassBehind` 里那段 adopt 去掉（导航 / 回到最新只动我们自己的控件）。
- 胶囊收起判断靠「动画里往右挪」，若微信改用 transform 收，会照它自己的方向走（`edge tip hide seq` 会看到 tf）。

## 0.1-4h（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4g `33a7e7c`）
依据：设备诊断 WCGlow-0.1-4-diag-447a84ccf284（`glass interactive n=6 reparent=5`；`menu morph real` plus/title container=1；`plus prewarm … when=appear` 100–122ms；没有 `shot native` / `input btn hl dump` 行——
注意诊断环 40000 字，进程开头的一次性 dump 可能已被挤掉），截图 IMG_3146（‹ 角标被裁成白块、菜单关着时微信「你可能要发送的照片」还在）、IMG_3145（右胶囊玻璃在搜索面板后面卡在按下）、
录屏（进聊天 ~1.6 秒原生面板闪一下、列表上移 = 出现后预读看得见；回到最新按钮点不动）。没有新开关、新键、新 tag。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 每颗玻璃按钮一次性 `glass btn name=voice/plus/emoji/back/title/rightcap/jump inter= adopted= path=ctr\|solo hit=<类>(ctl\|inCtl\|glass\|inGlass\|other) uie=`：按钮和玻璃上各挂一个探针手势（只看 touchesBegan，马上失败，不吞触摸、和别的手势同时认），第一次按下记触摸真正落到的视图 | Common.xm `WCGHitProbe`、`WCGGlassBtnRegister`、`WCGGlassSetName/WCGGlassName`；ChatGlass.xm `WCGCGGlassSync`；SearchChatEmbed.xm glassBtns 循环；JumpLatest.xm | 高 |
| 2 | 从列表进聊天不果冻：要可交互的玻璃记在 `gWCGInterGlasses`（弱）。聊天页 viewDidAppear（+0.35 秒再一次）`WCGChatGlassReadopt`：导航三块 `WCGCGGlassSync` + 输入栏 `WCGChatInputGlassApplyEx` 重新挪进玻璃，再 `WCGGlassReassertAll`（effect = nil 再给新的 interactive UIGlassEffect）；装了按钮的玻璃（`WCGAdoptGlassView`）didMoveToWindow 下一拍也重给。每次布局 `WCGGlassMakeInteractive` 发现效果被换掉 / 不再可交互 → 换回 + `glass interactive lost who= why=effect`；挪进去过的按钮不在玻璃里了 → 重新挪 + `why=parent`（限频）。`WCGGlassAdopt` 窗口对不上（推页过渡中）时不再静默：`glass adopt wait who= why=nowin\|win\|nosup`（每种一次）。找过：没有别的代码给这几块玻璃换 effect（Settings 面板 / 消息菜单 / 提示玻璃只动自己的视图）。按钮玻璃仍在常驻容器里（回前台就好 = 容器里能接触摸），没做「平时移出容器」那条（看 `glass btn … path=ctr hit=`） | Common.xm `WCGGlassReassert`、`WCGGlassReassertAll`、`WCGGlassMakeInteractive`、`WCGGlassAdopt`、`WCGAdoptGlassView didMoveToWindow`；ChatGlass.xm `WCGChatGlassReadopt`；InputBar.xm 聊天页 viewDidAppear | 中（是不是这个原因要上机看 `glass readopt` + 果冻） |
| 3 | ‹ 角标不再被裁：‹ 挪进玻璃后角标的父视图 = 按钮原父视图（浮层，`WCGGlassAdoptedSup`），永远在最上面；坐标按原父视图算（contentView 坐标系对齐，数值一样） | ChatGlass.xm `WCGCGBackBadgeApply`（`chat back badge host=`） | 高 |
| 4 | tag 86 开着：钩 MMInputToolView `showSendCaptrueViewAnimated:` / `layoutSendCaptrueView` / `layoutSendCaptrueViewAnimated:`（原实现之后）把建议按钮（target-action onSendCaptrueButtonClicked:，输入栏下 1–2 层）钉成看不见 + alpha 0（没钉住时）+ layer.hidden + 不接触摸 + 去掉层动画，下一拍再一次；`hideSendCaptrueViewAnimated:` / `hideSendCaptrueView` 记「微信不想显示」。show 记「想显示」→ ⊕ 菜单开着时气泡用它的图（钉不住时也认）。签名（参数个数 / BOOL）对得上才钩。关开关 = 什么都不做（解钉照旧，layer.hidden 跟回 hidden） | PlusShot.xm `WCGShotNativeInstall`、`WCGShotNativeHideIn`、`WCGShotNativeAfter`、`WCGShotHook*`、`gShotNativeWant` | 中高 |
| 5 | 按下不变灰：除了按位置认的三颗，挪进玻璃的按钮（`WCGInAdopted`）、认到的 ⊕ / 表情都直接 `WCGInBtnNoHL`；`WCGInputGlassBehind` 挪进玻璃时也做一次。dump 仍是前 3 颗各一次 | SearchChatEmbed.xm | 中（灰若来自系统可交互玻璃自己的按下高亮，这里管不到；看 `input btn hl dump`） |
| 6 | 可交互玻璃卡在按下：任何 present / dismiss / push（UIKitHooks 钩子最前面）→ `WCGGlassResetSoon`：下一拍 + 0.45 秒各一次，窗口里要可交互的玻璃先换成不可交互、再下一拍换回可交互（取消卡住的按下）；`glass reset who=present\|dismiss\|push[+0.45] n=`（≤20） | Common.xm `WCGGlassResetAll`、`WCGGlassResetSoon`；UIKitHooks.xm | 中 |
| 7 | ⊕ 预读整个去掉（聊天页出现后 / 第一次点 ⊕ 都不再开收原生面板；`WCGPlusMenuChatAppear`、`WCGPMAppearTry`、`WCGPMPrewarmIfNeeded`、`WCGPMHasLive` 删）。点菜单项：固定 标题 → MMInputToolView 方法（文件 onFileBrowserClicked:、拍摄 onCameraControllerClicked:、语音通话 onVoiceVoipButtonClicked:、视频通话 onVideoVoipButtonClicked:、位置 onLocationButtonClicked:、转账 onTransferButtonClicked:、收藏 onMyFavoritesButtonClicked:、名片 / 个人名片 onShareCardButtonClicked:、礼物 onGiftButtonClicked:、卡券 onCardPkgButtonClicked:），respondsToSelector 才调，参数 nil；0.8 秒内顶层页 / 导航层数 / 窗口数 / 窗口子视图数 / presented 变了 = react=1。react=0（或抛异常）→ 这次进程记住、以后直接兜底。兜底（没映射：照片 / 红包 / 小程序…，或 react=0）：读过的活项直接触发；否则等菜单收起动画（0.22 秒）→ 窗口静态截图（UIGraphicsImageRenderer + drawViewHierarchyInRect，UIImageView tag 9508 挡触摸）盖住 → 照旧开原生面板读项（原预读那套锁：面板透明、输入栏 frame / 表格 offset+inset 换回、吞 ScrollToBottom，标记改名 `gPMRunLocked`）→ 收好后先拿掉截图再触发这一项；截图最多 1.5 秒（不忙了就拿掉）。读不到项时原生面板留着（= 微信原样）。第一次弹 ⊕ 菜单时一次性 `plus sav api dump`（SelectAttachmentViewController / SelectAttachmentView 自己的方法名，每类 ≤4 段 × 1400 字） | PlusMenu.xm `WCGPMDirectSel`、`WCGPMDirect`、`WCGPMDirectWatch`、`WCGPMReactSig`、`WCGPMFallback`、`WCGPMCoverOn/Off/Watch`、`WCGPMSavApiDump`、`WCGPMTarget itemTap:`、`WCGPMHarvestDone` | 中（方法名证实存在，参数 nil 下行为没证实） |
| 8 | 回到最新按钮点不动：0.1-4g 的「里面玻璃可交互 + 玻璃上点按手势」去掉，玻璃不接触摸、不可交互，按钮自己接 TouchUpInside（hitTest 落到子视图也算按钮）→ 原来的 wcgTap 逻辑（滚到最后一行 + ScrollChase 追底）；按下 0.92 缩放回来；`jump tap via=ctl ok=`（≤20） | JumpLatest.xm `WCGJumpButton hitTest:`、`wcgTapCtl`、`wcgTapVia:` | 高 |

### 0.1-4h 诊断前缀
- `glass btn name= inter= adopted= path= hit= uie=`（每颗一次）、`glass readopt who=appear|appear+0.35 nav= tool= n=`（每种一次）、`glass interactive reassert who= g=`（每种一次）、`glass interactive lost who= why=effect|parent win=`（限频）、`glass adopt wait who= why=`、`glass reset who= n=`（≤20）
- `chat back badge host=`
- `shot native hook didAddSubview= showSendCaptrueViewAnimated:=hook|add|sig|missing …`（一次）、`shot native hidden via=show|layout|layoutAnim[+1] pin= want= frame=`（每种一次）、`shot native hidden via=… found=0`
- `plus direct title= sel= arg=nil react= top= ms=`（每个标题第一次）、`plus direct title= sel= missing|exc=`、`plus fallback title= why=nomap|nosel|noreact|noreact-known|exc`、`plus fallback cover off ms= why=done|idle|timeout|exc|replace`（≤20）、`plus fallback harvest ok= ms= mode= n=`（≤30）、`plus fallback keep offset …`、`plus fallback lock restored …`、`plus sav api dump cls= n= part=k/N: …`
- `jump tap via=ctl ok=`

### 0.1-4h 风险
- 直接调的方法参数传 nil：微信若靠 sender 判断（比如语音 / 视频通话要按钮来定位动作表），可能没反应 → 0.8 秒后自动兜底（这次进程记住）。反应慢于 0.8 秒的（权限弹窗前的异步检查）会被当成 react=0 再走兜底 → 可能出两次。
- 兜底截图盖着时（≤ 1.5 秒）点不动；截图拿掉后才触发那一项。
- 重置可交互玻璃（present / dismiss / push 时）若刚好在按另一颗按钮，那次果冻会被打断。

## 0.1-4i（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4h `6bbd020`）
依据：录屏（标题菜单是胶囊下面隔一段、近全尺寸淡入的独立面板，关时才像 morph；右胶囊点 🔍 后玻璃卡白；搜索面板直接全尺寸弹出），设备诊断 WCGlow-0.1-4-diag-aeeaab8914a9
（文件 / 转账直接调 react=1；照片 / 红包 nomap → 兜底读面板 78–86ms；`glass reset who=dismiss+0.45 n=5` 每次无关的弹页收页都在打；`plus sav api dump`：SelectAttachmentViewController getTextAtIndex: / numberOfAttachment，MMInputToolView didSelectAttachmentAtIndex:）。
新开关 tag 87「标题系统菜单」（`WCGlowTitleSysMenu`，消息功能组「长按标题菜单」下，依赖 79）、tag 88「⊕系统菜单」（`WCGlowPlusSysMenu`，手势组「长按截图发送」下，依赖 81），都默认关。新键 `WCGlowPlusIndexMap`。没有新 view tag。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 标题系统菜单（87）：标题胶囊最底下垫透明 UIButton（盖满，字在上面不接触摸），menu = UIMenu（UIDeferredMenuElement uncached，每次弹时按会话 / 置顶状态现建：修改备注 / 我的昵称（群）/ 置顶聊天 \| 取消置顶），showsMenuAsPrimaryAction NO → 长按 = 系统菜单；点按转给胶囊 TouchUpInside（原样）。有 `UIButtonConfiguration glassButtonConfiguration`（否则 prominentGlass，respondsToSelector）→ 按钮自己是玻璃、胶囊从我们玻璃里放回浮层、我们的标题玻璃藏掉（`WCGTitleSysMenuGlassOn`）；没有 = 透明按钮 + 我们的玻璃。项 = 等菜单收起动画完（willEnd animator completion，0.7 秒保底）再走 `WCGTMStart`。我们自己的长按在系统菜单接管时不开始。关开关 = 下次布局拿掉按钮 | TitleMenu.xm `WCGTitleSysMenuSync`、`WCGTitleSysButton`、`WCGTMSysItems`；ChatGlass.xm `WCGCGOverlayLayout`、`WCGCGGlassSync`、标题布局 | 中（系统 morph 的样子 / 胶囊里按钮玻璃和我们布局要上机看） |
| 2 | ⊕系统菜单（88）：点 ⊕（我们接管那一下，`WCGPMHandle`）→ 聊天页上 ⊕ 圆玻璃那块放透明 `WCGPMSysHost`（hitTest 一律 nil，⊕ 的长按 / 滑动手势不受影响），menu = 同样的项（`WCGPMDisplayTitles` + SF Symbol），showsMenuAsPrimaryAction YES，公开 `performPrimaryAction`（iOS 17.4+，运行时核对）弹出。项 → 菜单收起后 `WCGPMRunTitle`（直接调 / 序号 / 活项 / 截图兜底，和我们菜单同一条）。没有 performPrimaryAction 或 0.35 秒内 willDisplayMenu 没回调 → 退回我们的菜单。截图气泡 / 原图：系统菜单在别的层，没法可靠浮在上面 → 跳过 | PlusMenu.xm `WCGPMSysShow`、`WCGPMSysHost`、`WCGPMRunTitle` | 中（performPrimaryAction 在透明不接触摸的按钮上能不能弹要上机看 `sysmenu plus fallback why=noshow`） |
| 3 | 右上胶囊系统菜单：右胶囊（🔍 / … 或头像）本来没有长按菜单 → 什么都没加，也没有开关 | — | — |
| 4 | 自定义菜单打开 = 关的反过来（不看 tag 84）：菜单玻璃先摆在来源按钮那块（同位置、圆角 = 短边一半、重叠），提交一帧后弹簧 0.5 秒 / 阻尼 0.8 长到最终 frame + 圆角，内容 0.2 秒（40%）后淡入。标题：融合（导航容器）/ 不融合都这样；⊕：融合（底栏容器）/ 不融合（卡片 frame + 玻璃圆角）都这样。收起照旧 | Common.xm `WCGMorphGrowOpen`；TitleMenu.xm `onLongPress:`；PlusMenu.xm `WCGPMShow` | 中高（录屏里「近全尺寸淡入」推测是同一拍设起点被合并 / 84 关时的旧路，两条都换了） |
| 5 | 右胶囊玻璃卡白：不再 effect 换来换去，整块换新玻璃（同 bounds / center / 圆角 / 层序，按钮放回浮层、旧玻璃拿掉、`WCGCGGlassSync` 挪进新玻璃 + 可交互）。点 🔍 / … 下一拍、它弹 / 推页时（第 8 项认到 rightcap）、搜索面板关掉 0.35 秒后；0.15 秒内重复跳过。探针换玻璃时跟着换 | ChatGlass.xm `WCGChatRightCapRenew`、`WCGCGRightCapRenewOv`、`search:` / `more:`；SearchSheet.xm `WCGSearchSheetForget`；Common.xm `WCGGlassBtnRegister` | 中（新视图一定没有卡住的按下状态；没改成不可交互那条退路） |
| 6 | 搜索面板从 🔍 长出来：点玻璃 🔍 记它在窗口里的位置（4 秒内有效）；打开：面板玻璃 `gWCGSearchSheetBg` 从 🔍（同圆角 22、重叠）弹簧 0.5 秒 / 0.82 长到面板，内容层（搜索页 / 拖动条 / ✕ / ‹ / 胶囊）0.2 秒后淡入，暗层 0.25 秒淡入，键盘照旧动画完才起；关（✕ / 取消，不是下拉 / 右滑）：内容 0.12 秒淡掉、玻璃缩回 🔍（0.4 秒阻尼 1）、再淡掉后关。没有来源（原生入口 / 别的入口）= 原来的动画 | SearchSheet.xm `WCGSearchMorphNoteSource`、`WCGSearchSheetRestyle`、`WCGSearchSheetSlideOut`、`WCGSearchSheetContentLayers` | 中高 |
| 7 | ⊕ 没固定方法名的项按序号直接调：兜底读面板时从面板响应链找 SelectAttachmentViewController，numberOfAttachment + getTextAtIndex:（返回 / 参数类型运行时核对，整数类才调）→ 标题 → 序号，按聊天类型（s / g / openim）存 `WCGlowPlusIndexMap`（变了才写）。点项顺序：固定方法名 → 序号（MMInputToolView didSelectAttachmentAtIndex:，参数类型 method_getArgumentType 核对，int / long 两种调法）→ 读过的活项 → 截图兜底；序号 0.8 秒没反应 / 抛异常 → 这次进程这个标题不再按序号调，走兜底 | PlusMenu.xm `WCGPMIndexMapHarvest`、`WCGPMIndexTry`、`WCGPMIndexWatch`、`WCGPMChatKind`、`WCGPMFindSAVC` | 中（序号语义没证实；第一次点照片 / 红包仍走兜底来建表） |
| 8 | 可交互玻璃重置只给刚按的那块：探针一直挂着，按下记最后那块玻璃 + 时间；present / dismiss / push 在按下 1 秒内才重置它（下一拍 + 0.45 秒，各一次，一次按下只认一次），别的玻璃不动；rightcap 走第 5 项换新玻璃。`WCGGlassResetAll`（全部重置）删掉 | Common.xm `WCGGlassNoteTap`、`WCGGlassResetSoon`、`WCGGlassResetOne`、`WCGHitProbe` | 高 |

### 0.1-4i 诊断前缀
- `sysmenu title on=1 cfg=glass|prominentGlass|none` / `sysmenu title on=0`（变了才记）、`sysmenu title act=`（≤20）
- `sysmenu plus on=1 items=`（变了才记）、`sysmenu plus fallback why=noppa|noshow|exc`、`sysmenu plus shot=skip`（一次）、`sysmenu plus act=`（≤20）
- `menu morph open grow type=title|plus mode=fusion|frame src= fin=`（每种一次）
- `rightcap glass renew why=tap-search|tap-more|present|push|dismiss[+…]|sheet-close ok= [note=noctr|nosup|noadopt|exc:]`（≤30）
- `search sheet morph open src= to=` / `search sheet morph close to=`（各一次）
- `plus index map kind= n= got= changed= enc(n/t)=`（变了才记）、`plus index title= idx= enc= react= ms=`（每个标题第一次 + 每次没反应）、`plus index skip why=nosavc|nosel|enc|n…|nodidselect|exc`
- `glass reset who= g= n=1`（≤20，只在按过的那块）

### 0.1-4i 风险
- 系统菜单：标题胶囊里的玻璃按钮和我们的导航容器不融合（胶囊放回浮层）；⊕ 透明宿主按钮弹的菜单 morph 来源是透明的圆（看起来可能只是从 ⊕ 位置出来）；iOS < 17.4 没 performPrimaryAction = 一直我们的菜单。
- 序号直接调：微信若在没建过面板的输入栏里 didSelectAttachmentAtIndex: 不做事 → 0.8 秒后兜底，这个标题这次进程就不再试序号。
- 重置只认 1 秒内刚按过的那块：别处原因卡住的玻璃（不是我们按出来的）不再被顺手清掉。

## 0.1-4j（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4i `25990ad`）
依据：0.1-4i 三段录屏（⊕ 菜单：只有点外面关时和来源融合，点 ⊕ 开 / 关、长按标题开时来源玻璃处在系统按下（抬起 / 放大）状态，不融合；标题菜单仍从胶囊下面滑出来；
搜索面板从 🔍 长出是一块独立形状、关后右胶囊白块 / 只剩头像（0.1-4i 换新玻璃看得见）、按 🔍 有白圈、胶囊还会卡在高亮）。新键 `WCGlowSearchZoomGuard`（内部用，没有设置行）。没有新开关、新 tag。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 搜索面板 = 系统 sheet：微信从（看不见的）群详情页弹搜索页前，`WCGSearchNativeZoomPrepare` 在 @try 里设 pageSheet + 自定义 detent（= 原面板高度，最多 最大值 − 1，iOS 26 保持浮起玻璃）+ prefersGrabberVisible + `preferredTransition = [UIViewControllerTransition zoomWithOptions:sourceViewProvider:]`（运行时核对类 / 选择子；UIZoomTransitionOptions.interactiveDismissShouldBegin = NO）+ modalInPresentation（下拉 = 系统回弹 → `presentationControllerDidAttemptToDismiss:` → `WCGSearchSheetCloseAll` → 带动画关 = 缩回 🔍；原 delegate 转发）。带动画弹出，弹完 `WCGSearchSheetRestyleZoom` 只做内容（取消→✕、清底色、自己的搜索胶囊、聚焦；没有我们的玻璃 / 暗层 / 拖动条 / 下拉手势 / 开关动画 / 右滑关；ApplyFrame 不写 frame；PanelRect 在 sheet 里 = 搜索页那块）。关（✕ / 取消 / 下拉）：dismiss hook 新分支收键盘 → `%orig(YES)`（系统缩回）→ 完成回调 `WCGSearchCloseToChatNav`（1.5 秒保底）。来源：聊天页这时被群详情页盖住不在窗口里 → 用窗口里聊天截图（gWCGSearchCover，sheet 下面）上 🔍 那块的裁图当替身（同位置、圆角），截图不再每帧提到最上面。r7 设 pageSheet 抛过 UIKit 异常：异常 → 样式换回、走原来的面板；试之前写 guard = 1、弹完清掉，中途闪退过 → 以后 why=prevcrash 不再试（删 `WCGlowSearchZoomGuard` 重置）。没 API / 没来源（4 秒内没点玻璃 🔍）/ 异常 = 0.1-4i 原面板 | SearchSheet.xm `WCGSearchNativeZoomPrepare`、`WCGSearchSheetRestyleZoom`、`WCGSearchSheetZoomWillDismiss`、`WCGSearchZoomDelegate`、`WCGSearchSheetPanelRect`、`WCGSearchSheetApplyFrame`、`WCGSearchSheetPreClose`；UIKitHooks.xm present / dismiss | 低中（WCSearchController 能不能设 pageSheet 只有设备知道；看 `search sheet native zoom=`） |
| 2 | 右胶囊玻璃静态：不可交互、不挪按钮进玻璃（`WCGGlassMakeStatic`：放回原父视图、移出可交互表），0.1-4i 整块换新（`WCGChatRightCapRenew` / `WCGCGRightCapRenewOv`）和它的所有调用删掉（点 🔍 / … / 重置 / 面板关后）。按下：🔍 / 头像（…）各自 0.92，目标 = 胶囊 + 玻璃（同中心，不漂）；白层全关（`WCGPressAnimNoHighlightAll`）；两个 UIButton isa 换 `WCGNoHLButton`（setHighlighted 永远 NO = 系统按钮不压暗）+ 高亮图 = 普通图 + adjustsImageWhenHighlighted NO | ChatGlass.xm `WCGCGRightCapStatic`、`WCGCGGlassSync`；Common.xm `WCGGlassMakeStatic`、`WCGButtonNoHighlight`、`WCGPressAnimNoHighlightAll`、`WCGGlassResetSoon` | 高 |
| 3 | 菜单开 / 关前先结束来源玻璃的按下：`WCGGlassMorphHold(glass, src, mode, after)` 把效果换成不可交互的玻璃（还在容器里），after 秒后换回可交互；期间 MakeInteractive / Reassert / 0.1-4i 重置都跳过它、也不算「刚按过的」。⊕：开（`WCGPMShow`，0.6 秒）/ 关（`WCGPMAnimateOut`，融合 / 不融合都 0.6 秒）；标题：长按开（3 秒保底，手指抬起 → 0.3 秒后换回）/ 融合关（0.6 秒）。菜单玻璃插在来源玻璃**上面**（不再从下面钻出来），开 = 从来源那块长出来（0.1-4i grow），关 = 缩回：不融合时也不看 tag 84 一律缩回来源（⊕ 缩回圆玻璃那块，不再淡出缩 0.6；标题缩回胶囊，不再淡出） | Common.xm `WCGGlassMorphHold`、`gWCGMorphHeld`；PlusMenu.xm `WCGPMShow`、`WCGPMAnimateOut`、`kPMSrcGlassHoldKey`、`kPMSrcKey`（= srcG）；TitleMenu.xm `onLongPress:`、`dismiss`、`gTMHoldGlass` | 中（换效果能否立刻结束系统按下要上机看） |
| 4 | 常驻容器融合距离：导航栏（9518）/ 底栏（9478，⊕ 菜单融合也在它里面；标题菜单在导航栏那个）建成 14（`kWCGBarGlassSpacingWant`）；每次布局 `WCGGlassCtrTuneSpacing` 量容器里看得见的玻璃两两最小间隙（bounds + center，不算按下缩放；跳过 ⊕ 菜单玻璃 tag 1），间隙 > 14 用 14，否则 max(0, floor(间隙) − 1)；值变了才换新的 UIGlassContainerEffect；融合中不改。新消息胶囊容器仍 4 | Common.xm `WCGGlassCtrTuneSpacing`；ChatGlass.xm `WCGCGGlassSync`、导航容器创建；SearchChatEmbed.xm `WCGInCtrContent`、`WCGChatInputGlassApplyEx` | 中高（底栏按钮间隙可能 < 14 → 自动降，日志给实际值） |

### 0.1-4j 诊断前缀
- `search sheet native zoom=1|0 detent= [why=noapi|ios|prevcrash|nosrc|nowin|style|nosheet|notr|exc:<name>|nocontainer]`（变了才记）、`search sheet zoom frame= container=`、`search sheet zoom dismiss anim=`（≤10）、`search sheet zoom drag close`（≤10）、`search zoom close land fallback`、`search open focus after zoom`
- `rightcap glass mode=static inter=0 adopted=`（一次）
- `menu morph src=plus|title pressed_end=0|1 inCtr=0|1 mode=fusion|frame|fusion-close|frame-close|lift`（每种一次）
- `glass ctr spacing nav= bottom= menu= minGap=nav:,bottom: want=14`（一次，两边都量到或 4 秒后）、`glass ctr spacing change who= from= to= minGap=`（变了才记）
- 删掉：`rightcap glass renew …`

### 0.1-4j 风险
- 搜索 sheet：WCSearchController 设 pageSheet 若在弹出过程中（不是设属性那一刻）才抛异常 → 那次会闪退，下次起 guard 生效走旧面板。sheet 里微信搜索页的布局（搜索栏高度、我们 ✕ / 胶囊位置）按 sheet 坐标重算，没上机；键盘弹起时系统会把自定义高度的 sheet 往上推（和旧面板不完全一样）。🔍 替身是截图裁图：缩放时截图上原来的 🔍 还在（替身被系统藏起时露出来）。不在 zoom 模式时一切照 0.1-4i。
- 右胶囊没有系统果冻了（要的就是这个）。
- 来源玻璃 morph 期间不可交互：0.6 秒内再点 ⊕ 没有系统果冻（点按照常）。
- 容器 spacing 降到很小（底栏）时菜单融合只靠「从来源那块长出来」的重叠。

## 0.1-4k（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4j `1894ebd`）
依据：0.1-4j 两段录屏（浅色）：系统 zoom 搜索 sheet 能用，但打开先出一帧空的模糊整块 sheet 再出内容；关闭落成 🔍 上一块方白片（截图裁图替身）、胶囊上 🔍 闪没；⊕ → 文件（选择文件模态）取消后 0.3–0.5 秒导航标题 / 🔍 / 返回叠成两份（偏左上）。没有新开关、新 tag、新键。⊕ / 标题可交互玻璃不动。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 搜索 zoom 替身不再是聊天截图裁图：`WCGSearchMorphNoteSource` 点 🔍 时另记胶囊窗口矩形（`gWCGSMCapWin`）和 🔍 按钮自己的图 / 位置 / tint；替身 = 和 🔍 那半块同大小的透明 UIView（clear 底、不 opaque），layer.cornerRadius = 胶囊高 / 2 + maskedCorners 只圆贴胶囊外沿那两个角（capL / capR；没胶囊信息 = 圆），continuous，clipsToBounds，里面只放 🔍 图（UIImageView，同位置同 tint）。系统过渡藏的是替身，真胶囊 / 截图上的 🔍 不受影响。关：dismiss `%orig(YES)` 完成回调第一件事 `WCGSearchZoomSrcRemove()` | SearchSheet.xm `WCGSearchMorphNoteSource`、`WCGSearchNativeZoomPrepare`、`WCGSearchZoomSrcRemove`；UIKitHooks.xm dismiss | 中（系统 zoom 是否按替身 cornerRadius / maskedCorners 裁收尾形状要上机看；sheet 自己的白底缩小那段仍是系统画的） |
| 2 | 内容和 sheet 一起出：弹出前 `WCGSearchZoomPrelayout`（loadViewIfNeeded、按 sheet 大小设 view frame、Style / Clear / HideCancel / Field、layoutIfNeeded，performWithoutAnimation）；`%orig` 后在 `vc.transitionCoordinator animateAlongsideTransition` 第一帧跑 `WCGSearchSheetRestyleZoomEx(vc, NO)`（原弹完才做的那一大段：✕、清底、自己的搜索胶囊、Keep / Ticker；performWithoutAnimation，Animating = YES 期间 ticker 只做 OpenPrep），弹完 `…Ex(vc, YES)` 只清 guard、聚焦、日志（第一帧没跑到 = 全做，和 0.1-4j 一样）。没有新日志 | SearchSheet.xm `WCGSearchZoomPrelayout`、`WCGSearchSheetRestyleZoomEx`、`WCGSearchSheetRestyleZoomBody`；UIKitHooks.xm present | 中（空白那帧若是微信搜索页自己 viewDidAppear 才建表格，这里管不到） |
| 3 | 消息长按菜单（MMMenuContentView，tag 84 开时）：开 = 菜单玻璃 + 着色层先摆在长按气泡那块（菜单内容视图坐标；圆角 = 我们的气泡玻璃 tag 9484 的圆角 → 目标视图圆角 → min(18, 高/2)），下一帧弹簧 0.5 s / 阻尼 0.8 长到面板 frame / 圆角，菜单项（除箭头外的子视图）0.2 s 后淡入；`WCGMsgMorphBusy` 期间样式函数不写玻璃 / 着色 frame。关（animated:YES 且看得见）= 菜单项 0.12 s 淡掉、玻璃缩回气泡当前位置（按关那一刻量，列表挪过也对；气泡不在 = 淡出）、末段淡掉，完了才 `%orig(NO, NO)`（0.7 s 保底）；途中再开 = 先立刻关完；途中再关 = 忽略。融合不做：气泡玻璃在聊天窗口的格子里、菜单在菜单窗口里，不挪微信格子进不了同一个 UIGlassContainerEffect → mode=grow。失败回 0.1-4e 层弹簧 / 快照缩回 | Menu.xm `WCGMsgBubbleRect`、`WCGMsgMenuMorphOpen`、`WCGMsgMenuMorphClose`、`gWCGMsgCloseFinish`、`WCGMsgMenuSpringOnce`、`setMenuVisible:animated:`、`WCGStyleMenuContentView` | 中 |
| 4 | 导航叠两份：根因（推断）= 弹全屏模态（选择文件）时聊天页 viewWillDisappear 把共用的微信导航栏 alpha 放回，关模态回来 viewWillAppear 再跟转场淡到 0 → 那 0.3–0.5 秒微信自己的标题 / 返回 / 🔍 和我们的浮层叠着。`WCGCGModalTransition`（聊天页仍是导航栈顶、不是 push/pop、对方 isBeingPresented / isBeingDismissed）：消失时栏不放回；出现时栏立刻藏（不淡）+ 浮层同步排好 + 一次 `nav dup dump`。`WCGCGOverlayOf` 一个聊天页只留一块浮层（多的拿掉） | ChatGlass.xm `WCGCGModalTransition`、`WCGCGNavDupDump`、`WCGCGHookWillAppear`、`WCGCGHookWillDisappear`、`WCGCGOverlayOf` | 中高（选择文件若是 pageSheet 则聊天页不收 willDisappear，看 dump） |

### 0.1-4k 诊断前缀
- `search zoom src shape=capL|capR|cap|circle bg=clear r= size= glyph=0|1`（变了才记）
- `msg menu morph mode=grow r= src= fin=`（一次）、`msg menu morph close to=bubble|fade`（每种一次）
- `nav dup dump when=modal-dismiss vc1= win1= cntVC= cntWin= bar= a= h= navbar a= h=`（最多 2 次）、`chat glass bars kept hidden: modal present`（≤3）、`nav dup removed extra overlay`（一次）

### 0.1-4k 风险
- 搜索：转场第一帧改内容时微信搜索页可能还没进容器（拿不到 superview）→ 回落到弹完再做（= 0.1-4j）。替身里 🔍 和下面截图的 🔍 同位置叠着（替身不被藏时略粗）。
- 消息菜单：关闭推迟约 0.36 s 才真关，期间菜单窗口仍在（内容视图不接触摸）；点菜单项后微信的后续动作不受影响，但若微信关菜单后立刻复用内容视图（同步 updateWithData）会被「途中再开 = 先关完」接住。
- 导航：模态判定依赖 transitionCoordinator 的 from/to；非动画弹出走 presentedViewController 兜底。

## 0.1-4l（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4k `e83ddfd`）
依据：0.1-4k 诊断 b9f3b831874c（🔍 走的是 0.1-4i 自己的面板 `search sheet open anim=1 radius=40`，没出现 `search sheet native zoom`；关闭 `search close target=BaseMsgContentViewController popped=1 anim=morph` + 截图拿掉）和两段录屏（关闭时 🔍 上白方块、胶囊半空、整块胶囊缩小再弹开、返回 / 标题闪一下 = 截图换真页面；第一次开照片停在中间）。用户选**方案 A**。新文件 `src/SearchEmbed.xm`、`src/PhotoPicker.xm`；新键 `WCGlowSearchEmbedGuard`、`WCGlowPlusIndexNoReact`；没有新开关、新 tag。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 方案 A：搜索就在聊天页里开，不截图、聊天页在下面一直活着。拿 WCSearchController 的路不变（群详情 ChatRoomInfoViewController + 点「查找聊天内容」行），但群详情页**不推进导航栈**：`[chat addChildViewController:info]`，info.view 放进聊天页最上面一个 hidden 包装视图（在窗口里，微信从它 present 才不被 UIKit 拒；不画、不接触摸），加完把共用导航栏的 hidden / alpha 放回。present 钩子：`gWCGSearchEmbed` 时照微信原样（style 不改：r7 改 style 闪退、r8 换地方弹空面板）不带动画弹，内容先 alpha 0；弹完 `WCGSearchEmbedPresented` 把容器（UITransitionView）里微信自己的兄弟视图藏掉、容器底清掉，聊天页视图不在窗口了才用点 🔍 时画的静态图垫底（ok=0），再走原来的 `WCGSearchSheetRestyle`（面板圆角 40、自己的搜索框、玻璃 ✕、结果点了跳消息都不变）。面板玻璃从**整块右胶囊**长出来（`WCGSearchEmbedCapRectIn`：胶囊 bounds + center 换算，不算按下缩放；圆角 = 高 / 2；同一帧 `WCGSearchEmbedCapHide(YES)` 藏胶囊和它的玻璃，内容 0.2 s 后淡入 = 弹簧 0.5 s 的 40%）；✕ 关 = 内容先淡、玻璃按关那一刻的胶囊位置缩回胶囊形状，落定那一帧胶囊显回（transform 归零、alpha 1，不淡不缩放）、面板玻璃拿掉；下拉 / 右滑 / 浮现 / 弹簧关法在暗层下面先显回胶囊。关完 `WCGSearchCloseToChatNav` 里 `WCGSearchEmbedDetach` 拿掉子控制器（不 pop，popped=0）。卡片子页推到聊天页的导航里也照样进卡片；`WCGSearchWatch` 按搜索页还在不在判断。不走 0.1-4j 系统 sheet、不盖截图。1 秒内没弹出 / 异常 → 拿掉子控制器、走 0.1-4k 旧流程（`WCGSearchOpenViaInfoPush`）。试之前写 `WCGlowSearchEmbedGuard`，开好清掉；关的时候再写、拿掉子控制器后清掉；中途闪退过 = 以后直接旧流程（`search embed ok=0 why=prevcrash`） | src/SearchEmbed.xm（新）；src/MsgActions.xm `onChatSearchTap:`、`WCGSearchOpenViaInfoPush`；src/UIKitHooks.xm present / dismiss / push；src/SearchSheet.xm `WCGSearchMorphNoteSource`、`WCGSearchSheetRestyle`、`WCGSearchSheetSlideOut`、`WCGSearchCloseUnderlayBottom`、`WCGSearchCloseToChatNav`、`WCGSearchWatch`；src/ChatGlass.xm `WCGChatRightCapViews` | 中（微信的自定义弹出若把下面的页拿掉 → 垫静态图，聊天页不活；群详情页 viewWillAppear 若动别的共用状态要看上机） |
| 2 | 照片选择第一次打开不在最新：`MMImagePickerController viewDidAppear:` 每进程第一次（顶层页没照片格子不算）：顶层页里最大的竖向 UICollectionView，layoutIfNeeded，不在最底就 `setContentOffset:animated:NO` 到最底；0 / 0.15 / 0.4 / 0.8 s 各看一次（照片异步加载内容变高），用户碰过或位置被挪过就停 | src/PhotoPicker.xm（新） | 中（按「最新在最下面」做；微信若在 viewDidAppear 后自己再滚，会被「位置被挪过」接住不打架） |
| 3 | ⊕ 菜单「照片」不再先按序号调 `didSelectAttachmentAtIndex:`（已证实 react=0，白等 838 ms）：react=0 / 异常的标题存进 `WCGlowPlusIndexNoReact`（≤40，「照片」默认就在），以后的进程直接走兜底 | src/PlusMenu.xm `WCGPMIdxNoReactSet`、`WCGPMIdxNoReactAdd`、`WCGPMIndexTry` | 高 |

### 0.1-4l 诊断前缀
- `search embed host= presentStyle= ctx= sib= infoChild= ok=`（成功一次；失败每次，和下面合计 ≤5）、`search embed ok=0 why=nopresent called=|exc …|restyle|presented-exc …|prevcrash`
- `search embed close ok= ms=`（成功一次；失败每次）、`search close target=… popped=0 anim=morph-cap`
- `photo picker first offset from= to= max= n=[ stop]`（一次）
- `plus index skip why=noreact-known title=`（每个标题一次）

### 0.1-4l 风险
- 搜索：面板玻璃仍在弹出容器里（聊天窗口上面），不在 9518 导航玻璃容器里——暗层 / 搜索页都在容器里，玻璃放进 9518 会被暗层压暗、并和 ‹ / 标题玻璃融成一块；所以「从胶囊长出来」是同形状同位置接力（胶囊玻璃同一帧藏 / 显），不是 UIGlassContainerEffect 融合，两种玻璃材质交接那一帧可能略有差别。
- 群详情页做子控制器时会收到 viewWillAppear / viewDidAppear（和以前推进去一样）；它若改共用导航栏以外的东西（标签栏、手势）要看上机。
- 弹出后聊天页若不在窗口（微信弹出拿掉下面的页）：ok=0，静态图垫底，和旧流程一样不活。

## 0.1-4m（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4l `1a156d9`）
依据：0.1-4l 录屏 + 诊断 861848c363b7：点 🔍 胶囊藏了、键盘升了，面板 / 暗层 / 搜索页全看不见，胶囊不回来；`search embed host=ChatRoomInfoViewController presentStyle=4 ctx=UITransitionView sib=1 infoChild=1 ok=1` + `search sheet morph open`，没有关的记录就离开聊天页；之后每次点都是 `search embed close ok=0 ms=-1`（上次状态卡着）+ 旧的 `search sheet open anim=1`。推断：自定义弹出（style 4）的容器插在 presenting（群详情页）视图的父视图里 = 我们 hidden 的包装视图里，面板跟着隐形。没有新文件、新键、新 tag、新开关。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 可见：`WCGSearchEmbedVisFix`（弹完 Restyle 前后各一次、0.3 s 核对前一次）：搜索页 / 容器 / 容器往上每层祖先不 hidden、alpha 不为 0；祖先是包装视图或在它里面 → 显出来、接触摸、同层其它子视图（群详情页自己的）藏掉、底色清；包装视图 frame = 聊天页 bounds、放聊天页视图最上面（ChatGlass 浮层排序时 `WCGSearchEmbedFrontView` → 浮层排到包装视图下面，不互相抢）；容器里暗层 < 面板玻璃 < 搜索页。`WCGSearchEmbedPresented` 藏兄弟视图时跳过是 / 包着面板或搜索页的。`WCGSearchEmbedVisArm`：开好 0.3 s 后搜索页和面板玻璃都要在窗口里、往上 alpha > 0.01 且不藏、frame 不空且和窗口相交；不行 → `WCGSearchEmbedVisFail`：收键盘、胶囊显回、`WCGSearchEmbedReset(invisible)`（无动画关搜索页、拆子控制器），下一拍走 0.1-4k 旧流程；本进程以后直接旧流程（`why=visfail`） | src/SearchEmbed.xm；src/UIKitHooks.xm present 钩子；src/ChatGlass.xm 浮层排序 | 中高（根因按推断；dump 会给容器在哪） |
| 2 | 状态：`WCGSearchEmbedReset(why)`：搜索页还在就无动画关（先 `gWCGSearchShown = NO`，dismiss 钩子不接管）、`WCGSearchSheetForget`（不出「回到查找」）、清 shown / sheet / intercept / preClosed / infoVC、拆群详情子控制器和包装视图、胶囊和玻璃无条件放回（alpha 1、不藏、transform 归零）、清 embed 静态量和 guard。调用：每次点 🔍（`onChatSearchTap:` 第一行）、`WCGSearchEmbedTry`、WCSearchController `viewDidDisappear:`（运行时钩，真关了 0.7 s 后我们的关法还没收尾 → svgone）、聊天页 viewWillDisappear: 是离开（moving from parent / dismiss，ChatGlass 钩子）、看门狗（0.25 s：embed 开着但聊天页没了 / 不在窗口且没卡片子页 / 搜索页不在窗口 >0.5 s → chatgone / chatdealloc）、进后台。胶囊看门狗：胶囊或它的玻璃在窗口里却 hidden / alpha 0、又不是 embed 开着我们藏的 >0.5 s → 放回。点 🔍 换了胶囊时上一块藏着的也放回 | src/SearchEmbed.xm（`WCGSearchEmbedReset`、`WCGSearchEmbedSVDisappeared`、`WCGSearchEmbedChatWillDisappear`、`WCGEmbDogTick`、`WCGSearchEmbedInstallOnce`）；src/MsgActions.xm；src/ChatGlass.xm `WCGCGHookWillDisappear` | 高 |
| 3 | 失败 / 看不见时不留键盘：回旧流程前 `endEditing:` 搜索页和窗口；复位时也对旧搜索页 endEditing | src/SearchEmbed.xm | 高 |

### 0.1-4m 诊断前缀
- `search embed vis dump fix=inWrap= unhid= hid= c=<类frame a> up=<祖先链，[wrap] 标包装视图> subs=<类frame a H P/S>… vis=1|0 why=`（一次）
- `search embed ok=0 why=invisible <原因> -> legacy`、`search embed ok=0 why=visfail`（之后）
- `search embed reset why=tap|try|svgone|chatgone|chatdealloc|background|invisible stale=embed,child,sv,flags,cap`（≤10；stale=0 只记一次）
- `rightcap watchdog restore cap= glass= embed=`（≤5）、`search embed sv hook skip`（没找到 WCSearchController）

### 0.1-4m 风险
- 包装视图显出来后整块盖在聊天页上（接触摸）；关掉时随子控制器一起拿掉，看门狗 / 复位兜底。
- 进后台会关掉开着的搜索（要求如此）。
- 容器若不在包装视图里而是被别的东西藏 / 挡（dump 会写），会走看不见 → 旧流程。

## 0.1-4m-a（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4m `cddb838`）
依据：设备截图 IMG_3179（右滑返回到一半，微信聊天页自己的导航内容「一加交流1群(495)」、🔍、⋯、返回+未读半透明叠在我们的玻璃标题胶囊上）；照片选择打开仍不在最新（最底）。没有新文件、新键、新 tag、新开关。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 离开聊天页到导航栈里另一页（返回：右滑 / 点返回；推下一页也一样；模态不变）：`WCGCGLeavingInNav`（转场 from = 聊天页、to 在导航栈里、不是 present/dismiss）→ `WCGCGBarsRestoreLeaving`：共用导航栏 alpha 照旧跟转场换回（目标页 item 淡入）；聊天页自己的 item（`navigationItem.titleView`、左右 `customView`、没 titleView 时栏里文字等于标题的 UILabel；目标页同一视图不算）整个转场 hidden + alpha 0；聊天页视图里的 NavigationBar 类视图保持 alpha 0。完成：没取消 → 不带动画全部换回、saved 清掉；取消且还是栈顶 → 原值记回 saved、`WCGCGBarsHide` 重藏、item 换回（栏 alpha 0 看不见）。异常回旧 `WCGCGBarsRestore` | src/ChatGlass.xm `WCGCGLeavingInNav`、`WCGCGChatItemViews`、`WCGCGBarsRestoreLeaving`、`WCGCGHookWillDisappear` | 中高（系统返回按钮若不是 customView 不在 items 里；dump 会给 items） |
| 2 | 照片选择每次弹出都开一轮（不再每进程一次）：`viewWillAppear:`（新弹出 / 首次）、选择器里 `pushViewController:animated:`（相册 → 最近）开会话；`viewDidLayoutSubviews` / `viewDidAppear:` / 每 0.1 s 放到最底（顶层页最大竖向 UICollectionView ≥ 40%，横向 flow 不算）；微信挪了也再放回；跟 1.5 s，contentSize 变高再延 1.5 s（最多 5 s）；用户碰了 / 顶层页换了 / 选择器没了停。盖在上面的全屏页关掉回来不开新一轮 | src/PhotoPicker.xm | 中高 |

### 0.1-4m-a 诊断前缀
- `pop bars dump kind=pop|push kept=<聊天页视图里的栏类> items=<n>(<类>) bar=<共用栏原 alpha|none>`（≤5）
- `pop bars restore cancelled=0|1 kind=`（≤5）
- `photo picker offset from= to= max= n=<放了几次> why=touch|timeout|topchanged|nogrid|restart`（每轮一行，≤20）

### 0.1-4m-a 风险
- 返回途中目标页若也是聊天页（聊天→聊天），两边 alongside 动画争共用栏 alpha（旧问题）。
- 从下一页返回聊天页（WillAppear 栏淡出）时聊天页 item 淡入的反向重影没改。
- 照片：WeChat 若把相册列表做成大竖向 collection view，推进相册列表时也会滚到底。

## 0.1-4m-b（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4m-a `4275b1a`）
依据：设备截图 IMG_3181（发完多行字后输入框胶囊伸到 ☺ 底下、☺ 压着胶囊尾巴靠近 ⊕）；设备诊断 `WCGlow-0.1-4-diag-a9b83847f28e`（iOS 27.0.1 / 微信 8.0.81 / 0.1-4m-a）：键盘开着点「照片」每次 `plus fallback harvest ok=0 mode=sync collapsed=0` → `cover off why=idle`，键盘收着 `ok=1` → `react=1`；`photo picker offset … why=nogrid` 两次；`pill stack w=133 textW=79` 屏幕上仍「1条新…」；顶部胶囊滚动时左 / 中间跳几帧、环里没有 `top pill fix via=`。没有新文件、新键、新 tag、新开关。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 移植 backup/0.1-4o `7880ef9` 输入栏部分：MMGrowTextView `layoutSubviews` 看到自己高度变了 → `WCGInputBarGrowHeightChanged` 同步重排整个底栏玻璃（同一个动画块）；输入框 `UITextView setText:`（发送清空 / 粘贴 / 程序改字）→ `WCGInputBarTextSet` 当拍重排 + 下一拍补一次；`WCGChatInputGlassApplyEx0` 里输入框被微信设回宽（伸到 ☺ 底下）按位置认不出表情时沿用上次认到的那颗（`kWCGInEmojiRefKey`，仍须是 ⊕ 左边那颗、不是语音）→ 不退出「信息」排法、胶囊照样钉回窄的。日志改成 `inputbar relayout h=old->new why=grow|settext|settext+1 anim=` | WCG.h；src/InputBar.xm（UITextView `setText:`、MMGrowTextView `kWCGGrowLastHKey`）；src/SearchChatEmbed.xm（emoji keep、`WCGInRelayLog`、`WCGInputBarGrowHeightChanged` / `WCGInputBarTextSet`） | 中高（0.1-4o 那份没上设备验证过） |
| 2 | ⊕ 菜单点项：固定方法名直接调（文件 / 拍摄，诊断证实键盘开着也 react=1）不动；其余（序号 / 活项 / 截图兜底，以及直接调 / 序号没反应后进兜底 `WCGPMFallback`）点之前键盘看得见（输入框是第一响应者，且 `UIKeyboardWillShow` 记着开着或输入框离窗口底 > 150pt）→ 聊天页 `endEditing:` → 等 `UIKeyboardDidHideNotification`（≤0.5 s，每 20 ms 看一次）→ 下一拍走和键盘收着时完全一样的路（`WCGPMRunTitleRest` / `WCGPMFallback0`；等完不再判断，不会循环；正在等时再点吞掉）。读面板 `collapse failed`（ok=0 collapsed=0）且当时键盘开着 → 收好键盘再试一次（每次点一次）：读到的活项还在 = 直接触发（src=kbretry），否则重走兜底 | src/PlusMenu.xm `WCGPMKbObserve` / `WCGPMKbUp` / `WCGPMKbWaitThen` / `WCGPMRunTitleRest` / `WCGPMFallback0`、`WCGPMHarvestStep` collapse failed | 中高 |
| 3 | 顶部「N条新消息」：抓着且看得见（模型 alpha 或呈现层 opacity）时 CADisplayLink（common modes）每帧：胶囊呈现层左右中线 vs 目标（聊天页呈现层转窗口）差 > 1.5pt → 删抓着的胶囊 / 容器上微信加的 position / bounds / transform 动画（key 不以 wcg 开头）、去 transform 平移、模型中心 / 尺寸不对重钉（`gEdgeOwnSet`）；都不是记 `layer`。容器钩子表加 `setTransform:`（第 6 个），UIButton 加 `setTransform:`（只认两颗抓着的胶囊指针）：去掉 tx / ty，缩放部分照给；alpha 不碰。顶部正在收（送右边外面）不管 | src/JumpLatest.xm `WCGEdgeGuard` / `WCGEdgeGuardSlot` / `WCGEdgeStripAnims` / `WCGContSetTransform` / `WCGEdgeBtnSetTransform` | 中（漂移来源没证实，靠每帧核对兜住 + 日志认原因） |
| 4 | 底部「⌄ N条新消息」：诊断 `pill sub dump`：按钮里 `UIVisualEffectView{0,0,115,40}`、箭头 `UIImageView{12,10,20,20}`、`MMUILabel{34,0,65,40}`（胶囊宽了标签还是 65 → 截断）。现在 `WCGEdgeInner`：标签单行 / clipping / 不缩字，宽 ≥ 实测字宽（标签字体、缓存在胶囊上），和箭头一起在胶囊新宽里居中；左上 0、满高、比胶囊窄（≥60%）的背景子视图撑到胶囊宽；摆放时、UIButton `layoutSubviews` 之后（只认抓着的胶囊，按住微信的排法）、每帧都核一次。右边仍对 ⊕。收起：`WCGEdgeFilter` 底部不再送右边外面，x 钉住只让微信的 alpha 淡出（`gEdgeOwnSet` 时底部也照钉）；0.7 s 后容器 / 胶囊还看得见（微信只靠挪走藏）→ 按它最后要的中心直接放（原实现、不带动画）。同第 3 项每帧漂移守卫 | src/JumpLatest.xm `WCGEdgeInner` / `WCGEdgeBtnLayout` / `WCGEdgeHideNoFadeCheck`、`WCGJumpPillPlace` | 中高（标签）/ 中（收起） |
| 5 | 照片选择找格子：选择器自己的 view（含子控制器）→ 它弹出的控制器 view → 窗口（跳过弹出它的聊天页那棵）依次找最大的竖向 UICollectionView / UITableView（看得见、窗口面积 ≥ 30%，不进格子里面；flow 横向 / 只横着能滚的不算）；找不到继续找满 3 秒；第一次找到起至少再跟 1.5 s（最多 5 s）；格子不在顶层页里也行 | src/PhotoPicker.xm `WCGPPScan` / `WCGPPGrid` / `WCGPPTreeDump` | 中高 |

### 0.1-4m-b 诊断前缀
- `inputbar relayout h=old->new why=grow|settext|settext+1 anim=`（≤20，同原因 0.3 s 内一条）、`inputbar relayout dump before: | after:`（一次）、`inputbar emoji keep via=last (grow wide)`（一次）
- `plus menu kb wait ms= ok=0|1 why=tap|fallback-<why>|retry`（≤20）
- `top pill drift via=center|frame|transform|anim|layer x= want=`、`bottom pill drift via=… x= want=`（每个原因一行，每颗 ≤10）
- `bottom pill fit text= w= textW= lbl= lblSup=`（每个字一次）、`bottom pill fit text= w= lbl= was= via=layout|tick|place`（每个字第一次被按回宽时）、`bottom pill hide nofade req=`（≤3）、`edge pill btn hooks layout= tf=`（装不上时）
- `photo picker offset … why= grid=<类>`；nogrid 时 `photo picker tree top= kids= pres= views=<cls:WxH，≤8>`（≤2）

### 0.1-4m-b 风险
- UITextView `setText:` 全局钩（只多一次开关判断 + 找输入栏）；每次程序改字重排两次底栏玻璃。
- 键盘开着点 ⊕ 菜单项多 ~0.3 s（等键盘收好）；键盘没发 DidHide 时等满 0.5 s。
- 每帧守卫：抓着的两颗胶囊上微信的位置 / 尺寸动画会被删掉（宽度变化的动画直接跳到终值）；守卫只看 x，竖直方向不管。父视图在动（`via=layer`）只记不修。
- 底部收起改成原地淡出：若微信收起时不淡 alpha，会原地停 0.7 s 再瞬间挪走（`bottom pill hide nofade`）。
- UIButton `layoutSubviews` / `setTransform:` 加了钩子（第一次抓胶囊时装，只多一次指针比较）。
- 照片：窗口兜底层若找到不相干的大列表（跳过了弹出它的那棵），会把它滚到底。

## 0.1-4m-c（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4m-b `8b8d879`）
依据：设备录屏（长按消息先卡、后来只进文字选择、不出菜单）；设备诊断 `WCGlow-0.1-4-diag-cc9cb6fe3f51`（0.1-4m-b）：失败那次 `msg menu glass items=5` 后没有 morph 行、`two finger panel install n=1 win=MMMenuWindow` ×3；所有诊断里都没有 `msg menu anim visible=1`（微信打开菜单不走 setMenuVisible:YES animated:）；发完多行字 `chat input grow v3 bar={{0, -26}, …}` 在 `inputbar relayout h=179->118->98->77->57->40` 期间一直 y=-26；⊕→照片能开但慢。没有新文件、新键、新 tag、新开关；收窄 0.1-4m-b 的全局钩子，不加新的全局钩子。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1a | 消息菜单：根因（代码里对得上）= 微信打开菜单不走 setMenuVisible:YES，原来「缩回途中又开 = 先关完」从来没跑 → 上一次缩回（0.36–0.7 s）没完时又长按，缩回完成时调原方法 setMenuVisible:NO 把新菜单关掉。现在 setTargetRect:inView: / 菜单内容视图进窗口 / setMenuVisible:YES 都算「新一次打开」（1 s 内没关过算同一次）→ gen+1、正在缩回的那段只换回样子不真关（缩回完成时 gen 变了也不真关）、卡住的不接触摸复位；刚 setTargetRect 0.1 s 内的 setMenuVisible:NO（打开的一部分）不做缩回动画；0.15 s 看门狗（菜单还没看得见每 0.1 s 再看，≤5 次）：看得见但还藏着（长出来前藏起来的菜单项没开始淡入 / 内容视图透明 / transform / 玻璃透明 / 不接触摸）→ 不带动画放到终点（玻璃到面板 frame） | src/Menu.xm `WCGMsgMenuNewOpen` / `WCGMsgMenuWatchdog` / `WCGMsgMenuForceShown` / `gWCGMsgCloseCancel` / `gWCGMsgOpenGen`、`WCGMsgMenuMorphClose`、`setMenuVisible:animated:`、`setTargetRect:inView:`、`WCGMenuDidMoveToWindow` | 中高（关掉新菜单那条对得上；items=5 本身没看到特殊路径） |
| 1b | 双指长按面板（tag 67）只装在 app 主窗口（app 代理的 window；拿不到 = 普通层级、有根控制器、类名不带 Menu / Keyboard / TextEffects）；刷新时别的窗口上装过的拿掉；同一窗口只装一次 | src/Settings.xm `WCGTwoFingerMainWindow` / `WCGTwoFingerWindowOK` / `WCGTwoFingerRefresh` | 高 |
| 1c | UITextView `setText:` 第一句比指针（聊天输入框文字视图，MMGrowTextView 排版时记下 `gWCGChatInputTVRaw`），不是 = 只调原方法；UIButton `layoutSubviews` / `setTransform:` 本来就先比两颗胶囊指针（没改）；胶囊每帧守卫：消息菜单看得见或 0.8 s 内刚长按（`WCGMsgMenuActive`）这一帧什么都不做，聊天页 viewWillDisappear 停掉（`WCGEdgeGuardStop`，胶囊重摆时再开），看不见胶囊照旧自己停 | src/InputBar.xm、src/JumpLatest.xm `WCGEdgeGuard tick` / `WCGEdgeGuardStop`、src/ChatGlass.xm `WCGCGHookWillDisappear`、src/Menu.xm `WCGMsgMenuActive` | 高 |
| 2 | 底栏发完多行字整行高：根因 = 微信改按钮行高时沿用了我们上移过的 y，我们又把它当微信的底。现在：微信只改了尺寸、y 还是我们设的 → 底 y 用记着的（去掉上移，why=undo）；我们上移过之后回到一行（微信输入框高 ≈ 一行高、d=0）→ y = 一行时记下的正常 y（`kWCGInG2RowYKey`，没记过且是负的 = 0，why=one）；引用条等微信自己的负 y（我们没上移过）不碰。setText 重排走同一段，不会再套旧偏移 | src/SearchChatEmbed.xm `WCGInGrowV2` | 中高（中间几行的过渡仍可能沿用微信那次的 y；回到一行一定归位） |
| 3 | ⊕→照片：键盘开着 = `[UIView performWithoutAnimation:]` 包住 endEditing:、下一拍就走（不等 DidHide）；等 DidHide（≤0.5 s）只留给读面板 ok=0（collapse failed）之后那次重试（`WCGPMKbWaitHideThen`，刚不带动画收过也算）；读过的活项换了输入栏实例时，控件还活着、在同一窗口、在这个聊天页里也直接触发；不再等 0.22 s：活项直接触发时我们菜单的收起动画同时播，要截图盖住时把还在收的菜单直接拿掉再截 | src/PlusMenu.xm `WCGPMKbWaitThen` / `WCGPMKbWaitHideThen` / `WCGPMLiveItem` / `WCGPMRunTitleRest` / `WCGPMCoverOn` / `gPMClosingOv` | 中高 |

### 0.1-4m-c 诊断前缀
- `msg menu show via=morph|spring|watchdog|plain|none ms= [fix=items,alpha,tf,glass,ui] [win=]`（≤20，每次打开一行）、`msg menu close stale skip`、`msg menu hide in-open skip morph`（各一次）
- `inputbar shrink h=old->new bar=y,h->y,h d= why=ours|wechat|undo|one`（≤20）
- `plus menu photo ms kb= read= fire= total=`（≤20）、`plus menu kb wait ms= ok=fast|0|1 why=`（≤20）
- `two finger panel install n=1 win=` 现在只会是主窗口

### 0.1-4m-c 风险
- 1 秒内没关过的再次 setTargetRect / 进窗口算同一次打开；如果微信在菜单开着时也调 setTargetRect（滚动重定位），1 秒后会多一次看门狗（只记 plain，不改）。
- 看门狗放到终点时会把内容视图 transform 归零（我们的「贴近消息」本来就用 frame 不用 transform）。
- 刚长按 0.8 s 内和菜单开着时胶囊每帧守卫不修漂移。
- 双指长按在主窗口以外（菜单窗口 / 其它浮窗）上不再触发。
- 底栏：只在我们上移过之后回到一行时按记下的正常 y 归位；若微信一行时本来就不在 y=0 且从没记到过正常 y，负 y 会被当成 0。
- ⊕：截图兜底那条路不再看到我们菜单的收起动画（直接拿掉）；键盘若不吃 performWithoutAnimation，键盘照常滑下（不再等它）。

## 0.1-4m-d（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4m-c `ef82047`）
依据：设备诊断 `WCGlow-0.1-4-diag-268ce040d260`（0.1-4m-c）：每个聊天页第一次 `msg menu show via=morph ms=32` → `msg menu morph close to=bubble`，之后每次 `msg menu show via=none ms≈670 win=MMMenuWindow(h)`（菜单窗口藏着）；从来没有 `msg menu anim visible=1`。只改两项，没有新文件、新键、新 tag、新开关、新钩子。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 消息菜单关：原方法 `setMenuVisible:NO animated:NO` **立刻**调（不再拖 0.36–0.7 s、不再按 gen 跳过、不再「正在缩回就 return」），缩回动画放到主窗口替身上：同样效果的新玻璃（`glass.effect copy`）+ 着色层跟着 0.36 s 缩到气泡那块 + 圆角、0.24 s 起淡掉，菜单快照（菜单项）0.12 s 淡掉；没玻璃 / 没气泡 = 快照缩回来源边（0.1-4d）。删掉 `WCGMsgMenuMorphClose`、`gWCGMsgCloseFinish`、`gWCGMsgCloseCancel`（只有 Menu.xm 用）。新一次打开（setTargetRect / 进窗口 / visible）第一句拿掉残留替身（`gWCGMsgGhost`）。看门狗（0.15 s 起每 0.1 s）第二次看起：刚长按（setTargetRect 1.5 s 内）、打开后没关过、内容视图在窗口里但窗口 hidden / 透明 → 控制器 `isMenuVisible=0` 先补 `setMenuVisible:YES animated:NO`，还藏着就 `hidden=NO, alpha=1` | src/Menu.xm `WCGMsgMenuGhostOut` / `WCGMsgMenuGhostKill` / `WCGMsgMenuWinUnhide` / `WCGMsgMenuWatchdog` / `WCGMsgMenuNewOpen` / `setMenuVisible:animated:` | 中高（拖着关和微信状态不同步对得上；窗口为何一直藏着没有直接日志，看门狗兜底） |
| 2 | ⊕ 菜单收起：一开始菜单层 + 融合时缩回 ⊕ 的菜单玻璃（在 ⊕ 圆玻璃的容器里、不在菜单层下面，缩回途中正盖在 ⊕ 上；菜单层本来在 `WCGPMAnimateOut` 就不接触摸了）`userInteractionEnabled=NO`；收起途中又开（`WCGPMShow`、`WCGPMHandle` 含系统菜单那条路）= 先拿掉还在收的那层。标题菜单融合收起同理把缩回的菜单玻璃设不接触摸（新一次长按本来就拿掉 `gTMFusionOv`） | src/PlusMenu.xm `WCGPMDismiss` / `WCGPMKillClosing` / `gPMClosingAt`；src/TitleMenu.xm `-dismiss` | 中（菜单层本身早就不接触摸；真正盖住 ⊕ 的多半是融合的菜单玻璃，设备上没日志确认） |

另：`WCGHideMenu`（Common.xm，菜单项「复用 / 小丑」等点完调）除了 setMenuVisible:NO 还直接 `MMMenuWindow.hidden=YES`；现在原方法立刻关，状态一致，没改，窗口藏着由看门狗兜底。

### 0.1-4m-d 诊断前缀
- `msg menu close via=ghost orig=now mode=bubble|bubble-snap|grow`（一次）、`msg menu close via=ghost orig=now fail why=`（≤10）
- `msg menu win unhide vis=-1|0|1 sync=0|1|2 ok=0|1`（≤10）
- `plus menu reopen while closing ms=`（≤10）
- 不再有 `msg menu morph close to=` / `msg menu close stale skip`

### 0.1-4m-d 风险
- 看门狗会把刚长按后藏着的菜单窗口直接显示；若微信某次长按调了 setTargetRect 但故意不出菜单（vis=0），会被补成显示。
- 替身用新的玻璃视图，和原菜单玻璃的边缘 / 着色可能略有差别（只在 0.36 s 缩回里）；替身在主窗口（普通层级）上，盖在键盘之下。
- 关菜单后 MMMenuWindow 立刻藏，菜单里我们的玻璃不再参与缩回。

## 0.1-4m-e（同一版本号：`kWCGPluginVersion` 仍 0.1-4，control 仍 0.14.0；基于 0.1-4m-d `b438db5`）
依据：设备诊断 `WCGlow-0.1-4-diag-d5fc5a1ef168`（微信 8.0.81(8.0.81.35) 热更新后、iOS 27.0.1）：底栏我们所有的手势都没反应（⊕ 长按开面板、⊕ 左滑清空、⊕ 下滑换行、表情长按搜索、输入框左右滑）。每条 `input touch view=WCGPin_MMUIButton … plusMarked=0`（碰到的 ⊕ 上没有我们的记号）、`press anim down trigger=MMUIButton targets=` 空；没有任何 `plus find` / `plus lp install` / `input audit` / `input swipe gr touch` / `emoji lp` 行；按钮钉成 WCGPin_、挪进可交互玻璃（`glass btn name=plus inter=1 adopted=1 path=ctr`）。只改底栏手势，不动玻璃样子、⊕ 菜单行为、别的开关；没有新文件、新开关、新 tag。

推断的可能原因（设备上没有直接证据，三条一起兜）：① 输入栏自己的 `layoutSubviews` / `didMoveToWindow` / 聊天页 `viewDidAppear` 钩子热更新后没被调到（诊断里底栏玻璃日志都来自聊天页运行时钩子，InputBar.xm 的日志一条都没有）；② ⊕ 挪进玻璃后在深度 7（输入栏 → 容器 → 按钮行 → 玻璃容器 → contentView → 圆玻璃 → contentView → 按钮），旧的 (b)(c)(d) 找法只找到深度 6，(a) 一旦不能用就认错按钮、并把 ⊕ 上的手势拿掉；③ 可交互玻璃 / 别的手势和我们的手势竞争（旧代理没有 shouldRecognizeSimultaneously）。另外旧日志有进程总上限 400 行 / 每进程 12 条 / 环形缓冲，装手势那几行很容易被挤掉。

| # | 改了什么 | 在哪 | 把握 |
|---|---|---|---|
| 1 | 强制自愈 `WCGBottomHeal(tool, from)`（不节流）：⊕ 长按 + 左滑（WCGPlusEnsure）、输入框左右滑（WCGInstallInputSwipe）、表情长按（WCGEmojiSearchEnsure force）、⊕ 下滑换行（WCGPlusSwipeNLEnsure force）逐个核对**手势真的挂在现在这个视图上、开着、代理对**，不看旧记号（输入框滑动不再先看 `kWCGInputSwipeInstalledKey`）；缺了重装，换了按钮搬到新的上。调用点：聊天页 viewDidAppear 立刻 / +0.35 / +0.7 秒（WCGInputBarHeal → WCGBottomHeal）；输入栏每个实例**第一次触摸**（`MMInputToolView -hitTest:withEvent:` 新钩子、InputToolContainerView 运行时 hitTest 钩子 `WCGInContHitTest`、边缘返回 `shouldReceiveTouch:` 触摸开始）——hitTest 在手势收集之前，这次触摸就能用；之后碰到 ⊕ / 表情 / 输入框而我们的手势不在 → 再自愈（0.3 秒最多一次）；聊天页玻璃布局 `WCGCGBottomApply` 里 `WCGBottomHealTick`（1 秒最多一次，输入栏自己的钩子没被调到也能装上）。三个 Ensure 改成返回 BOOL（这次真的装了） | src/InputBar.xm `WCGBottomHeal` / `WCGBottomHealTick` / `WCGBottomTouchHeal` / `WCGInputBarHeal` / `MMInputToolView -hitTest:withEvent:` / viewDidAppear；src/SearchChatEmbed.xm `WCGInContHitTest`；src/EdgeBack.xm；src/ChatGlass.xm `WCGCGBottomApply`（只加一行调用）；src/EmojiSearch.xm | 中高（不管是哪条原因，手势缺了都会在第一次触摸前补上；hitTest 里装手势对这次触摸生效是 UIKit 的顺序，设备未验） |
| 2 | 挪进玻璃的按钮：`WCGBottomInTool(v, tool)` = 是子孙，或原父视图（`WCGGlassAdoptedSup`）在输入栏里且同窗口；`WCGPlusUsable` / `WCGPlusCurOK` / 表情 / 下滑换行的「还在输入栏里」都改用它。`WCGBottomToolOf(v)` = 往上找 → 原父视图往上找 → 手势上记着的输入栏（⊕ 长按 / 左滑 / 下滑换行的处理用它，不再因为按钮不在输入栏下面而 no input bar） | src/InputBar.xm；src/EmojiSearch.xm | 高 |
| 3 | 认 ⊕ 不靠 target-action：(a) attachmentButton 属性 / 实例变量照旧；(b)(c)(d) 一次遍历深度 6→10、最多 800 个，我们的视图（tag 9431–9480：玻璃容器 / 圆玻璃 / ⤢）不当候选但往里找。玻璃代码认的 ⊕（`WCGGlassBtnRegister` 名字 plus）和我们记的不是同一颗 → 记成提示（输入栏上弱引用），提示那颗在 (a) 右边 > 4pt 或 (a) 不能用就用它（via=g，和玻璃自己的「更靠右就用它」规则一致）；碰到的是玻璃 plus 也记提示。表情按位置找同样深度 10、穿过我们的玻璃，⊕ 的祖先不再整支跳过（只跳过 ⊕ 自己和它里面） | src/InputBar.xm `WCGPlusFind` / `WCGPlusHintGet` / `WCGBottomGlassNamed` / `WCGBottomPlusHintUpdate`；src/EmojiSearch.xm `WCGEmojiFind` | 中 |
| 4 | 不被挡住：⊕ 长按 / 左滑（WCGPlusHandler）、表情长按（WCGEmojiSearchHandler）、⊕ 下滑换行（WCGEmojiSwipeNLHandler）的 `shouldRecognizeSimultaneouslyWith` = 对方不是 UITapGR 就 YES（点按照旧：长按开始 / 下滑认出时让点按失败，松手不再开面板 / 菜单）；输入框滑动本来全 YES。四个代理 `shouldRequireFailureOf` = NO、`shouldBeRequiredToFailBy` = NO（不让微信 / ⊕ 菜单的点按等我们，点按不变慢）。cancelsTouchesInView 照旧（输入框滑动 NO，⊕ 长按 / 左滑 / 下滑换行 YES）。核对过：WCGPin_ 子类只覆盖 class / setFrame: / setCenter: / setHidden: / setAlpha: / setBackgroundColor: / setBackgroundImage:forState:，不碰手势；挪进 / 放回玻璃是 addSubview，手势跟着视图走；`WCGPlusMenuTapEnsure` / `WCGPMWeChatTaps` 只停用 / 只认 UITapGR 且跳过 kPMTapKey / kWCGPlusR21MarkKey，我们的长按 / 左滑 / 下滑 / 表情长按都不是点按，不会被停用 | src/InputBar.xm；src/EmojiSearch.xm | 中（可交互玻璃自己的手势是否挡人没有设备证据，靠 `bottom gr dump` / `bottom gr lost` 看） |
| 5 | 手势类：`WCGBottomLPGR`（UILongPressGR 子类）/ `WCGBottomSwipeGR`（UISwipeGR 子类），只多 `wcgKind`（plusLP / plusSW / plusNL / emojiLP / fieldL / fieldR）、按下时刻和触摸；`setState:` 看到开始后被取消、失败时这次触摸上有别的手势正在 Began/Changed/Ended（点按只在长按按了 ≥0.3 s 时算）、或长按按够时间却失败 → `bottom gr lost`。手势上记着输入栏（`WCGBottomGRSetTool`） | src/InputBar.xm；WCG.h | 中（系统内部让手势失败不一定走 setState:，那种情况记不到） |

新的导出：`WCGBottomInTool` / `WCGBottomToolOf` / `WCGBottomGRSetTool` / `WCGBottomFirstLog` / `WCGBottomHeal` / `WCGBottomHealTick` / `WCGBottomTouchHeal`（InputBar.xm）、`WCGEmojiRefOf` / `WCGEmojiIsOurLP` / `WCGEmojiIsOurNL`（EmojiSearch.xm）、`WCGPlusMenuIsOurTap`（PlusMenu.xm，只读）。`WCGEmojiSearchEnsure` / `WCGPlusSwipeNLEnsure` 返回类型 void → BOOL。InputBar.xm 多 `#import <UIKit/UIGestureRecognizerSubclass.h>`。

### 0.1-4m-e 诊断前缀
- `bottom gr dump from= btn=voice|emoji|plus|field view=类(指针) via= win= vis= inTool= adopted= ours=<种类=类:en:状态:c(ancels):d(elaysBegan):代理,…> grs=<微信 / 玻璃 / 探针的手势，同格式> anc=<往上到 MMInputToolView 每个有手势的祖先{手势}> quiet=<没手势的祖先数> hit=<窗口在中心 hitTest 到的类(self|in|OTHER)> tool=`；⊕ 那行多 `find=<现在 WCGPlusFind 的结果>/via glassPlus=<玻璃叫 plus 的那颗> agree= hint=`。**每个聊天页一次**（聊天页出现 +0.7 秒或输入栏第一次触摸，谁先谁记；不走 WCGDiagChanged）
- `bottom gr heal from=appear0|appear+0.35|appear+0.7|window|window+0.6|chatlayout|touch-<first|glassplus|plus|nl|emoji|field>:<toolhit|conthit|edge> fixed=plus,field,emoji,nl plus=类(指针) via= movedPlus= adopted= tool=`（真的重装了才记，每进程 ≤60）
- `bottom gr lost who=<抢走的手势类|none|none(starved)> whoView= kind= st=<旧>-><新> held= view= touch= en=`（每进程 ≤30，连着一样的不记）
- `bottom gr plus disagree glass=类(指针) ours=类(指针) via= touched= tool=`（每个输入栏一次）
- 装手势每个输入栏实例第一次必记（不受 400 行总上限 / 每进程 12 条）：`plus lp install from= via= cls=类(指针) replaced= healed= adopted= tool=`、`emoji lp install via= cls=类(指针) frame= new= replaced= tool=`、`input swipe install grow=类(指针) healed= replaced= tool=`（新）、`plus nl install via= cls=类(指针) new= replaced= tool=`（新；旧的 `plus swipe nl install` 照旧）、`plus find via=…`、`plus find none from= tool=`（新）

### 0.1-4m-e 风险
- 我们的长按 / 下滑和非点按手势同时识别：⊕ 长按期间可交互玻璃的按压效果 / 微信别的长按可能同时触发（以前会被互斥掉）；⊕ 长按开始时同一视图上的点按仍被取消（沿用旧代码）。
- 表情按位置找现在会进到 ⊕ 所在的那支和我们的玻璃里，属性找不到时可能认到和以前不同的按钮（限制条件不变：同一行、输入框右边、⊕ 左边、20–70pt）。
- 玻璃认的 ⊕ 在 attachmentButton 右边时改用玻璃那颗（⊕ 菜单的点按也会装到那颗上）。
- 触摸路径第一次自愈在 hitTest 里做（几次 ≤800 个视图的遍历，每个输入栏实例一次）；之后每次 hitTest 只做几次指针 / 手势数组比较。
- `bottom gr lost` 记不到系统不走 setState: 的失败；「谁」只看这次触摸上正在识别的第一个手势。
