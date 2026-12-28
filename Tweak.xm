// WCGlow - 微信聊天页长按菜单增加「复用」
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
//      会按用户名自己去取）。② 设置页顶部文字改插件名 WCGlow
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
//      WCGMenuIconColorForItem 复用。② 图片白角——v52 的清底色是错的，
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
//      updateStatus）、三个 helper（中和、重裁、气泡裁剪）、WCGImageCornerRadius、
//      设置页里那行滑杆（聊天页面组只剩表情包圆角和输入框圆角两行）、
//      ImageMessageViewModel / isSender / viewModel / updateStatus 的声明。
//      表情包圆角和输入框圆角不动（它们不卡、没白角）；其他功能一律不动。
// v57：输入框右边圆角被麦克风的白底挡住了——麦克风是 MMGrowTextView 里的
//      听写图标（MMGrowDictationIconView，_dictationIcon），它后面有一块白色
//      “文字遮罩”（_textMaskView + _maskImageView），本意是挡住图标下面的
//      输入文字，实际上盖到了输入框右边圆角上，圆角被遮成直角。听写图标只在
//      输入框为空时才显示（有字就自动藏），所以遮罩那层本来就是多余的。
//      新 helper WCGClearDictationIconBackground 把图标自身底色、遮罩底色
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

#import "WCG.h"

// ================= 0.0-8 B1：文件分布 =================
// 以前全部在这一个文件里（16,963 行）。现在按功能分到 src/*.xm（都是 ObjC++ + Logos），代码原样搬过去、顺序不变：
//   Tweak.xm 只留版本号常量 kWCGPluginVersion 和唯一的 %ctor；
//   WCG.h  放跨文件用到的声明（extern 变量、函数原型、几个插件类的 @interface、WCG_PREF_CACHED 宏），只有声明；
//   WeChatHeaders.h / WCGTags.h / WCGKeys.h 照旧（微信类声明 / tag 常量 / 偏好键名）。
// 每个功能文件开头写了它管什么；哪个文件管哪个功能见 CODE_MAP.md 的 0.0-8 一节。
// 规则：每个 class+方法只在一个文件里 %hook；只在一个文件里用到的函数 / 全局变量仍是 static，跨文件的才去掉 static、在 WCG.h 里声明。

// 插件版本号（设置页入口右侧和二级页头部共用，升级时只改这里）。
NSString * const kWCGPluginVersion = @"0.1-4";   // 0.1-4：control 0.14.0。0.1-3：control 0.13.0。0.1-2：control 0.12.0。0.1-1：control 0.11.0（对应规则：0.0-N ↔ 0.N.0，0.1-N ↔ 0.1N.0）。0.1-0：control 0.10.0。0.0-9：插件改名 WCGlow（control 0.9.0）。版本：主.次-补丁，补丁到 9 后次版本+1（拖动排序几版都在修同一个问题，用户要求改回 0.0-4）

%ctor {
    // 只打一条日志确认插件已注入，不弹任何提示。
    NSLog(@"[WCGlow] loaded, bundle=%@", [[NSBundle mainBundle] bundleIdentifier]);
    // 退群监控已移除：清掉旧版本留下的名单数据和开关
    NSInteger migrated = WCGMigrateLegacyPrefs();   // 0.0-9：WeChatReuse* 旧键 → WCGlow*（只一次，旧键不动）
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    for (NSString *k in @[kWCGKeyRoomMembers, kWCGKeyRoomPending, kWCGKeyGroupLeaveTip]) if ([ud objectForKey:k]) WCGSetPref(k, nil);
    if ([ud objectForKey:kWCGKeyBubbleGlassAlpha]) WCGSetPref(kWCGKeyBubbleGlassAlpha, nil);   // 0.1-2d：「我的气泡玻璃浓度」滑杆删了，存过的值清掉
    {   // 0.1-2w 第 7 项：消息时间字号范围改成 1–15，存过的超范围值夹回去（16 → 15）
        id fsv = [ud objectForKey:kWCGKeyMsgTimeFontSize];
        if ([fsv respondsToSelector:@selector(floatValue)]) {
            float f = [fsv floatValue];
            float c = isfinite(f) ? MIN(MAX(roundf(f), 1.0f), 15.0f) : 11.0f;
            if (c != f) WCGSetPref(kWCGKeyMsgTimeFontSize, @((NSInteger)c));
        }
    }
    for (NSString *k in @[kWCGKeySortDiag, kWCGKeyLeaveProfileLearn]) if ([ud objectForKey:k]) WCGSetPref(k, nil);   // 0.1-2n：排序诊断（0.0-5 起没人读）、退群点头像学习结果（0.1-2c 起不用）只写不读，存过的清掉
    WCGPrefsSetup();   // 0.0-8：开关缓存的兜底失效
    WCGLazyHooksCheck();   // 0.0-8 B6：「新消息提示玻璃」「移除分割线」开着才装它们的钩子
    if (WCGGlobalAvatarEnabled()) WCGGlobalAvatarRefresh();   // 0.1-2w：全局头像圆角开着才装 MMHeadImageView 钩子（主线程下一轮）
    WCGTwoFingerSetup();   // 0.1-2k 第 6 项：双指长按开面板（开关关着时通知回调直接返回）
    WCGDiagSetup();   // 0.0-8：诊断日志搬到 Caches 文件（旧键读进内存后删掉），进后台时写盘
    if (migrated >= 0) WCGDiagLog([NSString stringWithFormat:@"prefs migrated from WeChatReuse: %ld keys", (long)migrated]);   // 0.0-9
}
