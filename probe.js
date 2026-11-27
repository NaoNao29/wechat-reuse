// Frida 探测脚本 — 针对微信 iOS 8.0.79
// 用法（手机已越狱 + 装了 frida-server，Mac 上）：
//   frida -U -f com.tencent.xin -l probe.js --no-pause
// 进任意聊天页长按一条消息，观察输出。
// 8.0.79 是 2026-09-29 全量推送的正式版，安装包 925.8MB，
// 公开渠道没有这版的完整头文件 dump，所以这一步不能省：
// 只有跑出来的类名/方法名才是你这版真实的。

console.log("[probe] WeChat 8.0.79 start");

function listMethods(clsName, pattern) {
  const cls = ObjC.classes[clsName];
  if (!cls) { console.log("[probe] no class:", clsName); return; }
  console.log("[probe] class:", clsName);
  const re = pattern || /long|Long|menu|Menu|press|Press|showMenu|canPerform/i;
  cls.$methods.forEach(m => {
    if (re.test(m)) console.log("  ", m);
  });
}

// 1) 聊天页 VC：8.x 常见名，8.0.79 先看这两个在不在
["BaseMsgContentViewController", "CMessageContentViewController",
 "MMMessageCell", "BaseMessageCellView", "TextMessageCellView",
 "CMessageWrap", "MMInputView", "WCInputView"
].forEach(n => listMethods(n));

// 2) 消息体：确认 m_nsContent 还在不在
listMethods("CMessageWrap", /nsContent|MessageType|FromUsr/i);

// 3) 枚举所有可疑类：聊天页、消息 cell、输入框、菜单
for (const name of Object.keys(ObjC.classes)) {
  if (/MsgContent|MessageCell|InputView|ChatViewController/.test(name)) {
    console.log("[probe] candidate chat/cell/input:", name);
  }
  if (/Menu|ContextMenu|MMMenu|WCMenu/.test(name)) {
    console.log("[probe] candidate menu:", name);
  }
}

// 4) 拦截 UIMenuController，看 8.0.79 到底走不走系统菜单
//    如果长按后这里没输出，说明是微信自定义菜单，
//    要去看上面 [probe] candidate menu 那几行的 $methods，
//    找创建菜单 / 添加 item 的方法，再改 Tweak.xm。
const UIMenuController = ObjC.classes.UIMenuController;
if (UIMenuController) {
  Interceptor.attach(UIMenuController["- setMenuItems:"].implementation, {
    onEnter(args) { console.log("[probe] UIMenuController setMenuItems:", ObjC.Object(args[2]).toString()); }
  });
}
console.log("[probe] ready, long-press a message now");
