// WCGKeys.h - WCGlow 0.0-8
// 插件全部 NSUserDefaults 键（0.0-8 A6 起用宏引用；键名一个没改，改了用户的设置就丢了）。
#pragma once

#define kWCGKeyAntiRecallEnabled            @"WCGlowAntiRecallEnabled"
#define kWCGKeyAntiRecallIDs                @"WCGlowAntiRecallIDs"
#define kWCGKeyAntiRecallLabelColor         @"WCGlowAntiRecallLabelColor"
#define kWCGKeyAntiRecallLabelFontSize      @"WCGlowAntiRecallLabelFontSize"
#define kWCGKeyAntiRecallLabelWeight        @"WCGlowAntiRecallLabelWeight"
#define kWCGKeyAvatarCornerRadius           @"WCGlowAvatarCornerRadius"
#define kWCGKeyBubbleColorOther             @"WCGlowBubbleColorOther"
#define kWCGKeyBubbleColorOtherDark         @"WCGlowBubbleColorOtherDark"
#define kWCGKeyBubbleColorSelf              @"WCGlowBubbleColorSelf"
#define kWCGKeyBubbleColorSelfDark          @"WCGlowBubbleColorSelfDark"
#define kWCGKeyBubbleCornerRadius           @"WCGlowBubbleCornerRadius"
#define kWCGKeyChatSearchButton             @"WCGlowChatSearchButton"
#define kWCGKeyClownEnabled                 @"WCGlowClownEnabled"
#define kWCGKeyClownPopupOpacity            @"WCGlowClownPopupOpacity"
#define kWCGKeyCursorAnimDuration           @"WCGlowCursorAnimDuration"
#define kWCGKeyCursorBlinkInterval          @"WCGlowCursorBlinkInterval"
#define kWCGKeyCursorPollInterval           @"WCGlowCursorPollInterval"
#define kWCGKeyCursorWidth                  @"WCGlowCursorWidth"
#define kWCGKeyEdgeBack                     @"WCGlowEdgeBack"
#define kWCGKeyEdgeBackNative               @"WCGlowEdgeBackNative"
#define kWCGKeyEmoticonCornerRadius         @"WCGlowEmoticonCornerRadius"
#define kWCGKeyEnabled                      @"WCGlowEnabled"
#define kWCGKeyFeatureDiag                  @"WCGlowFeatureDiag"
#define kWCGKeyFoldTopCount                 @"WCGlowFoldTopCount"
#define kWCGKeyGroupLeaveTip                @"WCGlowGroupLeaveTip"
#define kWCGKeyHiddenMenuTitles             @"WCGlowHiddenMenuTitles"
#define kWCGKeyHideGroupOrigName            @"WCGlowHideGroupOrigName"
#define kWCGKeyHideScreenshotForward        @"WCGlowHideScreenshotForward"
#define kWCGKeyInputBoxCornerRadius         @"WCGlowInputBoxCornerRadius"
#define kWCGKeyInputSwipe                   @"WCGlowInputSwipe"
#define kWCGKeyMenuBgColor                  @"WCGlowMenuBgColor"
#define kWCGKeyMenuBgDarkAlpha              @"WCGlowMenuBgDarkAlpha"
#define kWCGKeyMenuBgLightAlpha             @"WCGlowMenuBgLightAlpha"
#define kWCGKeyMenuCornerRadius             @"WCGlowMenuCornerRadius"
#define kWCGKeyMsgSortEnabled               @"WCGlowMsgSortEnabled"
#define kWCGKeyNewMsgPillGlass              @"WCGlowNewMsgPillGlass"
#define kWCGKeyNoSeparator                  @"WCGlowNoSeparator"
#define kWCGKeyPlusLongPressEnabled         @"WCGlowPlusLongPressEnabled"
#define kWCGKeyPlusSwipeClearEnabled        @"WCGlowPlusSwipeClearEnabled"
#define kWCGKeyQuoteLocate                  @"WCGlowQuoteLocate"
#define kWCGKeyQuoteRound                   @"WCGlowQuoteRound"
#define kWCGKeyRoomMembers                  @"WCGlowRoomMembers"
#define kWCGKeyRoomPending                  @"WCGlowRoomPending"
#define kWCGKeyRoundAvatar                  @"WCGlowRoundAvatar"
#define kWCGKeyRoundBubbleEnabled           @"WCGlowRoundBubbleEnabled"
#define kWCGKeySearchLocateEmbed            @"WCGlowSearchLocateEmbed"
#define kWCGKeySearchNoteNative             @"WCGlowSearchNoteNative"
#define kWCGKeySearchPanel                  @"WCGlowSearchPanel"
#define kWCGKeySearchPanelAnim              @"WCGlowSearchPanelAnim"
#define kWCGKeySearchPanelRadius            @"WCGlowSearchPanelRadius"
#define kWCGKeySearchZoomGuard              @"WCGlowSearchZoomGuard"     // 0.1-4j 第 1 项：原生缩放面板试过但没走完（上次进程中途退出）= 以后不再试
#define kWCGKeySearchEmbedGuard             @"WCGlowSearchEmbedGuard"    // 0.1-4l 第 1 项：搜索在聊天页里开（不推群详情、不截图）试过但没走完（上次中途退出）= 以后走 0.1-4k 旧流程
#define kWCGKeySearchPanelSwipeBack         @"WCGlowSearchPanelSwipeBack"
#define kWCGKeySmoothCursorEnabled          @"WCGlowSmoothCursorEnabled"
#define kWCGKeySortDiag                     @"WCGlowSortDiag"   // 0.1-2n：不再写；%ctor 清掉存过的值
#define kWCGKeySortOrig                     @"WCGlowSortOrig"
#define kWCGKeySwipeLeftAction              @"WCGlowSwipeLeftAction"
#define kWCGKeySwipeRightAction             @"WCGlowSwipeRightAction"
#define kWCGKeyVerboseDiag                  @"WCGlowVerboseDiag"
#define kWCGKeyMigrated                       @"WCGlowMigrated"   // 0.0-9：从 WeChatReuse* 旧键迁移过一次的标记
#define kWCGKeyLeaveMonitor                   @"WCGlowLeaveMonitor"     // 0.0-9：退群监控 tag 59，默认关（旧 tag 46 / 旧键不复用）
#define kWCGKeyLeaveScope                     @"WCGlowLeaveScope"       // 0.0-9：0 全部群 / 1 仅白名单；没设过按白名单是否为空决定
#define kWCGKeyLeaveWhitelist                 @"WCGlowLeaveWhitelist"   // 0.0-9：白名单群 ID 数组
#define kWCGKeyMediaCornerRadius            @"WCGlowMediaCornerRadius"   // 0.0-9：图片视频圆角，0 = 不动
#define kWCGKeyEmojiLongPressSearch         @"WCGlowEmojiLongPressSearch"   // 0.0-9：tag 58，默认关
#define kWCGKeyHideAIEmoji                  @"WCGlowHideAIEmoji"            // 0.1-0：tag 60，隐藏表情搜索页底部「AI找表情」，默认关
#define kWCGKeyEmojiSearchVCClass           @"WCGlowEmojiSearchVCClass"     // 0.1-0：认到的表情搜索页类名（开关开着时启动就装钩子）
#define kWCGKeyNoScreenshotAI               @"WCGlowNoScreenshotAI"         // 0.1-0：tag 61，移除截图浮窗里的「AI处理」，默认关
#define kWCGKeyScreenshotAIClass            @"WCGlowScreenshotAIClass"      // 0.1-0：认到的「AI处理」浮窗类名（开关开着时装 didMoveToWindow 钩子）
#define kWCGKeyLeaveTemplate                @"WCGlowLeaveTemplate"          // 0.1-0：退群提示模板（{name} / {time}），空 = 默认
#define kWCGKeyLeaveTimeFormat              @"WCGlowLeaveTimeFormat"        // 0.1-0：0 HH:mm / 1 MM-dd HH:mm / 2 yyyy-MM-dd HH:mm:ss / 3 自定义
#define kWCGKeyLeaveTimeCustom              @"WCGlowLeaveTimeCustom"        // 0.1-0：自定义时间格式（NSDateFormatter）
#define kWCGKeyLeaveNameColor               @"WCGlowLeaveNameColor"         // 0.1-0：退群提示颜色（#RRGGBB，没有 = 微信原样），名字 / 时间 / 其他文字 × 浅 / 深
#define kWCGKeyLeaveNameColorDark           @"WCGlowLeaveNameColorDark"
#define kWCGKeyLeaveTimeColor               @"WCGlowLeaveTimeColor"
#define kWCGKeyLeaveTimeColorDark           @"WCGlowLeaveTimeColorDark"
#define kWCGKeyLeaveTextColor               @"WCGlowLeaveTextColor"
#define kWCGKeyLeaveTextColorDark           @"WCGlowLeaveTextColorDark"
#define kWCGKeyLeaveProfileLearn            @"WCGlowLeaveProfileLearn"      // 0.1-1：学到的微信「点头像打开资料」路：「类|方法|参数种类」（0.1-2c 起不再用）
#define kWCGKeyLeave10002Empty              @"WCGlowLeave10002Empty"        // 0.1-2c：设备上见过我们插的系统模板消息（10002）显示成空 → 退群提示直接插 10000；「重新开始记录」清掉
#define kWCGKeyEmojiDirectLearn             @"WCGlowEmojiDirectLearn"       // 0.1-1：学到的表情搜索页弹出方式（根 / 导航 / 容器类、现场变量、常量），直接弹用
#define kWCGKeyChatGlass                    @"WCGlowChatGlass"              // 0.1-0：tag 62，聊天页液态玻璃，默认关
#define kWCGKeyTwoFingerPanel               @"WCGlowTwoFingerPanel"         // 0.1-2k：tag 67，双指长按任意处打开插件设置面板，默认关
#define kWCGKeyChatAvatarMore               @"WCGlowChatAvatarMore"         // 0.1-2i：tag 66，聊天页右上胶囊「…」换成这个聊天的头像（聊天页液态玻璃开着时），默认关
#define kWCGKeyEdgeBlur                     @"WCGlowEdgeBlur"               // 0.1-2e：tag 65，顶部 / 底部渐变模糊（聊天页液态玻璃开着时），默认关
#define kWCGKeyBubbleGlass                  @"WCGlowBubbleGlass"            // 0.1-2b：tag 63，气泡液态玻璃，默认关
#define kWCGKeyBubbleGlassAlpha             @"WCGlowBubbleGlassAlpha"       // 0.1-2c：我的气泡玻璃浓度（0.1-2d 起删掉：滑杆没了，%ctor 清掉存过的值）
#define kWCGKeyBubbleTextColorLight         @"WCGlowBubbleTextColorLight"   // 0.1-2d：气泡文字颜色（浅色模式，气泡液态玻璃下）："#RRGGBB"，空 = 自动
#define kWCGKeyBubbleTextColorDark          @"WCGlowBubbleTextColorDark"    // 0.1-2d：气泡文字颜色（深色模式）："#RRGGBB"，空 = 自动
#define kWCGKeyFwdGlass                     @"WCGlowFwdGlass"               // 0.1-2o：tag 68，合并转发「聊天记录」卡片液态玻璃，默认关
#define kWCGKeyMusicGlass                   @"WCGlowMusicGlass"             // 0.1-2o：tag 69，音乐卡片液态玻璃（封面色底换玻璃），默认关
#define kWCGKeyGlobalAvatarCorner           @"WCGlowGlobalAvatarCorner"     // 0.1-2w：tag 77，全局头像圆角（MMHeadImageView，用「头像圆角」的值），默认关
#define kWCGKeyAtMe                         @"WCGlowAtMe"                   // 0.1-2w：tag 78，群聊右下「@xx 艾特你」提示 + 跳转 + 回到原位，默认关
#define kWCGKeyTitleMenu                    @"WCGlowTitleMenu"              // 0.1-2x：tag 79，长按聊天标题弹玻璃菜单（修改备注 / 群昵称 / 置顶，这版只 toast），默认关
#define kWCGKeyTopPill                      @"WCGlowTopPill"                // 0.1-3c：tag 80，微信顶部「⌃ N条新消息」按钮挪位置，默认关
#define kWCGKeyTopPillPos                   @"WCGlowTopPillPos"             // 0.1-3c：上下位置 0–1（导航栏下边 → 输入栏上边，按钮中心），默认 0.5
#define kWCGKeyTopPillRight                 @"WCGlowTopPillRight"           // 0.1-3c：右边距 0–40pt；没设 = @我胶囊右边距
#define kWCGKeyArticleGlass                 @"WCGlowArticleGlass"           // 0.1-2w：tag 76，公众号文章 / 链接卡片液态玻璃，默认关
#define kWCGKeyQuoteGlass                   @"WCGlowQuoteGlass"             // 0.1-2o：tag 70，引用块灰底换液态玻璃，默认关
#define kWCGKeyQuoteArrow                   @"WCGlowQuoteArrow"             // 0.1-2o：tag 71，引用块「回复」L 形箭头，默认关
#define kWCGKeyQuoteArrowLabelPos           @"WCGlowQuoteArrowLabelPos"     // 0.1-2r：「回复」位置 0 线中间（默认）/ 1 箭头内侧
#define kWCGKeyQuoteArrowStyle              @"WCGlowQuoteArrowStyle"        // 0.1-2z：「回复」箭头样式 0 箭头（默认）/ 1 仅文字（不画线和箭头，「回复」位置不变）
#define kWCGKeyQuoteUniform                 @"WCGlowQuoteUniform"           // 0.1-2u：tag 75，统一引用样式（每个引用块都换成我们自己的字、高度统一成一行引用块高），默认关
#define kWCGKeyQuoteFontSize                @"WCGlowQuoteFontSize"          // 0.1-2u：我们自己的引用字（9497）字号 10–14，默认 12
#define kWCGKeyQuoteMaxLines                @"WCGlowQuoteMaxLines"          // 0.1-2u：我们自己的引用字最多行数 1 / 2，默认 2（放不下两行退一行）
#define kWCGKeyJumpLatest                   @"WCGlowJumpLatest"             // 0.1-2u：tag 74，聊天页「回到最新消息」按钮，默认关
#define kWCGKeyEmojiSwipeNewline            @"WCGlowEmojiSwipeNewline"      // 0.1-2s：tag 73，表情按钮下滑换行 → 0.1-2t「加号下滑换行」（键名不变，已开的照旧），默认关
#define kWCGKeyMsgTime                      @"WCGlowMsgTime"                // 0.1-2o：tag 72，每条消息显示时间，默认关
#define kWCGKeyMsgTimePos                   @"WCGlowMsgTimePos"             // 0.1-2o：0 消息旁边（默认）/ 1 头像上方 / 2 头像下方
#define kWCGKeyMsgTimeFormat                @"WCGlowMsgTimeFormat"          // 0.1-2o：NSDateFormatter 格式串，空 = HH:mm
#define kWCGKeyMsgTimeColor                 @"WCGlowMsgTimeColor"           // 0.1-2o："#RRGGBB"，空 = 自动（系统次要文字色）
#define kWCGKeyMsgTimeFontSize              @"WCGlowMsgTimeFontSize"        // 0.1-2o：字号 9–16，默认 11；0.1-2w：1–15（存过的值夹进范围）
#define kWCGKeyMsgTimeYOffset               @"WCGlowMsgTimeYOffset"         // 0.1-2w：消息时间竖直偏移 −10…+10pt，默认 0（向下为正）
#define kWCGKeySysTimeMode                  @"WCGlowSysTimeMode"            // 0.1-2p：微信居中时间条 0 不改（默认）/ 1 隐藏 / 2 移除（找不到证实过的行高路径 = 同隐藏 + 一次 dump）
#define kWCGKeyPlusMenu                     @"WCGlowPlusMenu"               // 0.1-4：tag 81，单击加号不展开微信底部功能面板，改成加号上方向上弹出我们的液态玻璃菜单（项从微信面板运行时读），默认关
#define kWCGKeyMsgMenuGlass                 @"WCGlowMsgMenuGlass"           // 0.1-4：tag 82，长按消息菜单（MMMenuContentView）液态玻璃底 + 图标 / 字 / 分隔线跟浅深色走，默认关
#define kWCGKeyMenuBgTint                   @"WCGlowMenuBgTint"             // 0.1-4b：tag 83，长按菜单「背景着色」（菜单背景颜色 + 浅 / 深透明度那层）；没存过 = 开（以前一直生效，保留原样）；tag 82 开着时不生效（只用玻璃）
#define kWCGKeyMenuSpring                   @"WCGlowMenuSpring"             // 0.1-4b：tag 84，菜单弹簧动画（消息菜单 / 标题菜单 / 我们的改名弹窗 / 加号菜单的出现和收起），默认关
#define kWCGKeyToastGlass                   @"WCGlowToastGlass"             // 0.1-4b：tag 85，提示液态玻璃（微信自己的深色 toast + 插件自己的 toast 换液态玻璃），默认关
#define kWCGKeyPlusMenuOrder                @"WCGlowPlusMenuOrder"          // 0.1-4b：加号菜单项顺序（标题数组；第一次读到微信面板后存，新项追加在后面）
#define kWCGKeyPlusMenuHidden               @"WCGlowPlusMenuHidden"         // 0.1-4b：加号菜单里隐藏的项（标题数组）
#define kWCGKeyShotSend                     @"WCGlowShotSend"               // 0.1-4e：tag 86，长按截图发送（⊕ 菜单开着时把微信的最近截图建议挪到菜单左上方，长按发送 + 原图开关），默认关
#define kWCGKeyPlusIndexMap                 @"WCGlowPlusIndexMap"           // 0.1-4i：⊕ 菜单 标题 → 微信面板序号（按聊天类型 s / g / openim 分开：{kind: {标题: 序号}}；读面板时用 SelectAttachmentViewController getTextAtIndex: 刷新）
#define kWCGKeyPlusIndexNoReact             @"WCGlowPlusIndexNoReact"       // 0.1-4l 第 3 项：按序号调 didSelectAttachmentAtIndex: 没反应（react=0）过的标题（数组），以后直接走兜底
#define kWCGKeyTitleSysMenu                 @"WCGlowTitleSysMenu"           // 0.1-4i：tag 87，标题系统菜单（长按标题胶囊用系统 UIMenu，依赖 79），默认关
#define kWCGKeyPlusSysMenu                  @"WCGlowPlusSysMenu"            // 0.1-4i：tag 88，⊕系统菜单（点 ⊕ 弹系统 UIMenu，依赖 81），默认关
