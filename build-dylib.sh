#!/bin/bash
# WeChatReuse 一键打包 dylib（只能在 Mac 上跑）
# 用法：
#   chmod +x build-dylib.sh
#   ./build-dylib.sh
# 产物：./dist/WeChatReuse.dylib  和  ./dist/WeChatReuse.deb
set -e
cd "$(dirname "$0")"

if [[ "$(uname)" != "Darwin" ]]; then
  echo "❌ 这台不是 Mac，iOS dylib 必须在 macOS + Xcode 下编译。"
  echo "   没有 Mac 的话，用同目录的 .github/workflows/build.yml 推到 GitHub，Actions 会在 macOS 上帮你编。"
  exit 1
fi

command -v xcodebuild >/dev/null || { echo "❌ 没找到 Xcode，请先在 App Store 装 Xcode 并运行一次。"; exit 1; }

# 1. 装 Theos
if [ ! -d "/opt/theos" ]; then
  echo "==> 安装 Theos 到 /opt/theos（需要 sudo）"
  sudo git clone --recursive https://github.com/theos/theos.git /opt/theos
fi
export THEOS=/opt/theos

# 2. 装打包依赖
if ! command -v dpkg-deb >/dev/null; then brew install dpkg ldid 2>/dev/null || true; fi

# 3. 编译（只编 dylib，不打包也可以：make 的产物就在 .theos/obj/ 下）
echo "==> make package"
make clean
make package

# 4. 把 dylib 单独拷出来
mkdir -p dist
DYLIB=$(find .theos -name "WeChatReuse.dylib" | head -n 1)
if [ -z "$DYLIB" ]; then echo "❌ 没找到 dylib，编译可能失败了，看上面的报错。"; exit 1; fi
cp "$DYLIB" dist/WeChatReuse.dylib
DEB=$(find . -maxdepth 2 -name "*.deb" | head -n 1)
[ -n "$DEB" ] && cp "$DEB" dist/ 2>/dev/null || true
# 只有 arm64/arm64e 才对，顺手验一下
lipo -info dist/WeChatReuse.dylib || file dist/WeChatReuse.dylib

echo ""
echo "✅ 完成："
echo "   dist/WeChatReuse.dylib"
echo "   dist/WeChatReuse.deb（越狱机直接装这个更方便）"
echo ""
echo "越狱机安装 dylib：scp 到手机 /Library/MobileSubstrate/DynamicLibraries/，"
echo "再把 WeChatReuse.plist 一起拷过去，然后 killall -9 WeChat。"
