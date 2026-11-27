# 走 GitHub Actions 打 dylib — 针对微信 8.0.79

目标：不用自己的 Mac 编译，把这个仓库推到 GitHub，让 GitHub 的 macOS 机器编出 `WeChatReuse.dylib`。

## 0. 先确认

- 目标微信：**iOS 8.0.79**（2026-09-29 全量推送）
- 这个工程就是按 8.0.79 准备的，但 8.0.79 没有公开的完整头文件，`Tweak.xm` 里的类名是 8.x 常见名 + 多 key 兜底。编出来能装上，不代表长按菜单一定出现「复用」——装上后如果没出现，先跑 `probe.js`，把真实类名发给闹闹再改。

## 1. 在 GitHub 建仓库（2 分钟）

1. 打开 https://github.com/new
2. Repository name 填 `wechat-reuse`，选 **Private**（别公开，微信插件仓库公开容易被盯上）
3. 不要勾选 Add a README，点 Create repository
4. 记下地址，形如 `https://github.com/<你的用户名>/wechat-reuse.git`

## 2. 把代码推上去（Mac 终端，3 分钟）

把 `wechat-reuse-plugin.zip` 解压到一个文件夹，进到里面：

```bash
cd wechat-reuse
chmod +x push-to-github.sh
./push-to-github.sh https://github.com/<你的用户名>/wechat-reuse.git
```

这个脚本会做：`git init` → `git add .` → `git commit` → `git branch -M main` → `git push -u origin main`。

没有 Mac 也行：在 GitHub 仓库页点 `uploading an existing file`，把解压后的所有文件（包括隐藏的 `.github` 文件夹）拖上去也一样。

## 3. 等 Actions 编完，下载 dylib

1. 仓库页点顶上的 **Actions** → 左边选 **Build WeChatReuse dylib**
2. 等它变绿（一般 3–8 分钟，第一次装 Theos 会慢一点）
3. 点进去，最下面 **Artifacts** → 下载 `WeChatReuse-dylib-8.0.79`
4. 解压得到：
   - `WeChatReuse.dylib`
   - `WeChatReuse.deb`（越狱机直接装这个更方便）

如果变红了，点进去看红的那一步报错，把报错截图/文字发给闹闹。

也可以不推代码就手动触发：Actions 页 → **Run workflow**。

## 4. 装到手机

越狱机：

```bash
# 把这两个文件拷到手机
# /Library/MobileSubstrate/DynamicLibraries/WeChatReuse.dylib
# /Library/MobileSubstrate/DynamicLibraries/WeChatReuse.plist
killall -9 WeChat
```

重开微信 8.0.79，小号先测：单聊长按一条文字消息，菜单里应出现「复用」，点后文字填入输入框、不发送。长按图片不应出现「复用」。

## 5. 如果菜单没出现

1. 先确认 Console 有没有 `[WeChatReuse] loaded`，没有是注入失败
2. 有则是类名/方法名不对：跑 `probe.js`（见 README 第 1 节），把输出贴回来，改 `Tweak.xm` 再推一次，Actions 会重新编
