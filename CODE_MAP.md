# WCGlow 代码地图

当前版本 **0.1-0**（control 0.10.0，基于 0.0-9 `b90e905`；新增 / 改动见文末「0.1-0」一节）。0.0-9：插件改名 **WCGlow**（control `com.naonao29.wcglow` 0.9.0；基于 WeChatReuse 0.0-8 r1 `f975537`）。0.0-9 起所有自己的标识符前缀 `Reuse` → `WCG`（函数 / 类 / 全局 `gWCG*` / 常量 `kWCG*` / 宏 `WCG_*` / 方法 `wcg*`、`onWCG*`），头文件 `WCG.h` / `WCGTags.h` / `WCGKeys.h`，偏好键 `WeChatReuse*` → `WCGlow*`（%ctor 一次性迁移）；**本文件里 0.0-8 及更早各节的名字已经跟着脚本换成了新名字**（键名写的 `WCGlow*` 在那些版本里实际是 `WeChatReuse*`）。代码分到多个文件：`Tweak.xm` 只留版本号常量和唯一的 `%ctor`，功能代码在 `src/*.xm`（26 个功能文件，全是 ObjC++ + Logos），跨文件声明在 `WCG.h`，微信类声明 / tag / 偏好键在 `WeChatHeaders.h` / `WCGTags.h` / `WCGKeys.h`；文件分布见「0.0-8 r1」一节，0.0-9 新增 / 改动见文末「0.0-9」一节。**0.0-7 及更早各节里的 `Tweak.xm:行号` 是当时单文件的行号，已经对不上**：按函数名在 `src/` 里搜。改代码先查本表，改完同步更新。微信方法名以 `8.0.80/` 头文件为准，不凭猜测（0.0-9 里没核对过的类名 / 方法名在「0.0-9」一节逐条标了「猜的」）。编号：主.次-补丁，补丁到 9 后次版本+1。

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
