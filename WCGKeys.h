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
#define kWCGKeySearchPanelSwipeBack         @"WCGlowSearchPanelSwipeBack"
#define kWCGKeySmoothCursorEnabled          @"WCGlowSmoothCursorEnabled"
#define kWCGKeySortDiag                     @"WCGlowSortDiag"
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
#define kWCGKeyEdgeBlur                     @"WCGlowEdgeBlur"               // 0.1-2e：tag 65，顶部 / 底部渐变模糊（聊天页液态玻璃开着时），默认关
#define kWCGKeyBubbleGlass                  @"WCGlowBubbleGlass"            // 0.1-2b：tag 63，气泡液态玻璃，默认关
#define kWCGKeyBubbleGlassAlpha             @"WCGlowBubbleGlassAlpha"       // 0.1-2c：我的气泡玻璃浓度（0.1-2d 起删掉：滑杆没了，%ctor 清掉存过的值）
#define kWCGKeyBubbleTextColorLight         @"WCGlowBubbleTextColorLight"   // 0.1-2d：气泡文字颜色（浅色模式，气泡液态玻璃下）："#RRGGBB"，空 = 自动
#define kWCGKeyBubbleTextColorDark          @"WCGlowBubbleTextColorDark"    // 0.1-2d：气泡文字颜色（深色模式）："#RRGGBB"，空 = 自动
#define kWCGKeyTabGlass                     @"WCGlowTabGlass"               // 0.1-2b：tag 64，底部 tab 悬浮玻璃，默认关
#define kWCGKeyTabWidthPct                  @"WCGlowTabWidthPct"            // 0.1-2e：tab 胶囊宽度（屏宽百分比 60–100；没存 = 自动 = 屏宽 − 32）
#define kWCGKeyTabHeight                    @"WCGlowTabHeight"              // 0.1-2e：tab 胶囊高度（44–80pt；没存 = 自动 62 / 无 home 条 56）
#define kWCGKeyTabBottom                    @"WCGlowTabBottom"              // 0.1-2e：tab 胶囊离底部（0–40pt；没存 = 自动 max(8, 安全区 − 13)）
