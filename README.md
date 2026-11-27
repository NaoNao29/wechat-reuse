# WeChatReuse — 微信长按「复用」插件

**目标版本：微信 iOS 8.0.79**（2026-09-29 全量推送，安装包约 925.8MB）

长按聊天消息 → 菜单多一个「复用」→ 点一下，消息文本填入底部输入框，光标移到末尾，不自动发送。

> 8.0.79 公开渠道没有完整头文件 dump，`Tweak.xm` 用的是 8.x 常见类名 + 多 key 兜底。GitHub Actions 能编出 dylib，但菜单是否出现，最终要靠 `probe.js` 在真机上验证。

## 先说最重要的 3 件事

1. **App Store 的微信改不了。** iOS 没有官方插件 API，必须走越狱注入，或解密 IPA + 注入 dylib + 重签名安装。
2. **类名随微信版本变。** `BaseMsgContentViewController` / `onLongPress:` / `CMessageWrap.m_nsContent` 都是 8.x 常见名，但不是每个版本都一样。先跑 `probe.js` 确认，再编译，否则菜单出不来。
3. **有封号风险。** 微信会检测改过的客户端，轻则功能异常，重则限制登录。建议用小号测试，不要在主力号上长期用。

## 文件

- `Tweak.xm` — 核心：拦截长按记下当前消息，给 `UIMenuController` 加「复用」，点后填入输入框
- `Makefile` / `control` / `WeChatReuse.plist` — Theos 工程，注入 `com.tencent.xin`
- `probe.js` — Frida 探测脚本，针对 8.0.79，找真实类名/方法名
- `PUSH_GUIDE.md` — 走 GitHub Actions 的完整步骤
- `push-to-github.sh` — 一键推送到你自己的 GitHub 仓库
- `.github/workflows/build.yml` — GitHub Actions 在 macOS 上编译并产出 dylib

## 怎么做

### 1. 先探测（必做，5 分钟）

手机越狱 + 装 frida-server，Mac 上：

```bash
frida -U -f com.tencent.xin -l probe.js --no-pause
```

进任意聊天页长按一条消息，看输出：
- 有 `BaseMsgContentViewController` / `CMessageContentViewController` 其中一个，就按它改 `Tweak.xm` 里的 `%hook`
- 输出里没有 `UIMenuController setMenuItems:`，说明你这版微信用的是自定义菜单（新版常见），见下面第 3 节

### 2. 越狱机安装

```bash
# Mac 装 Theos
sudo git clone --recursive https://github.com/theos/theos.git /opt/theos
export THEOS=/opt/theos

# 改 Makefile 里的 THEOS_DEVICE_IP 为手机 IP
make package install
# 会自动 kill 微信，重开即生效
```

### 3. 如果你那版微信是自定义菜单

新版微信长按弹的不是系统 `UIMenuController`，而是自己的菜单视图。这时 `Tweak.xm` 里追加菜单那段不生效，需要改 hook 点：

- 用 `probe.js` / class-dump 找菜单创建方法，一般带 `Menu` / `showMenu` 字样
- 在创建方法里往它的 items 数组追加一项，title=`复用`，回调里调 `ReuseFillInputBox(text)`
- 取文本、填输入框的逻辑不用变，`ReuseTextFromWrap` / `ReuseFillInputBox` 直接复用

### 4. 非越狱机的路（不推荐，仅作说明）

解密 IPA（frida-ios-dump / clutch）→ 把编译出的 dylib 注入 → 用个人证书重签名 → AltStore 安装。证书 7 天过期、可能被吊销，且步骤多、失败率高。TrollStore 的机型（iOS 14–17 部分版本）可免证书，但同样依赖越狱/漏洞环境。

## 核心逻辑（Tweak.xm 摘要）

1. `onLongPress:` 里 `%orig` 之后，从手势 view 往上找 cell，用 KVC 多 key（`m_messageWrap` / `m_msgWrap` / …）取 `CMessageWrap`，存到 VC 的 associated object
2. `canPerformAction:` 里 `reuseMessage:` 有文本才返回 YES，菜单才会显示「复用」
3. `reuseMessage:` 里关菜单 → `ReuseFillInputBox(text)`：遍历找底部可编辑 `UITextView`，`tv.text = text`，`becomeFirstResponder`，光标移到末尾，再发 `UITextViewTextDidChangeNotification` 让发送按钮变亮

只处理纯文本（`m_uiMessageType == 1` 的 `m_nsContent`）。图片、语音、表情的 `m_nsContent` 为空，不显示「复用」。

## 测试

1. 小号登录，进单聊长按一条文字消息
2. 菜单应出现「复用」，点后输入框出现同样文字，未发送
3. 长按图片消息，「复用」不应出现
4. 若菜单没出现：先看 Console 有没有 `[WeChatReuse] loaded`，没有是注入失败；有则是类名/方法名不对，回第 1 步重探
