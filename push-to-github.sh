#!/bin/bash
# 一键推送到 GitHub（Mac / Linux 都能跑）
# 用法：./push-to-github.sh https://github.com/<用户名>/wechat-reuse.git
set -e
cd "$(dirname "$0")"

REMOTE="${1:-}"
if [ -z "$REMOTE" ]; then
  echo "用法：./push-to-github.sh https://github.com/<用户名>/wechat-reuse.git"
  exit 1
fi

# 必须在仓库里有 .github/workflows/build.yml，否则 Actions 不会跑
if [ ! -f ".github/workflows/build.yml" ]; then
  echo "❌ 没找到 .github/workflows/build.yml，请确认你在解压后的 wechat-reuse 文件夹里运行。"
  exit 1
fi

git init -q 2>/dev/null || true
git add -A
git commit -m "WeChatReuse for WeChat iOS 8.0.79" -q 2>/dev/null || echo "(没有改动可提交)"
git branch -M main
git remote remove origin 2>/dev/null || true
git remote add origin "$REMOTE"
git push -u origin main

echo ""
echo "✅ 已推送到 $REMOTE"
echo "下一步：打开仓库页 → Actions → 等 Build WeChatReuse dylib 变绿 → 下载 Artifacts 里的 WeChatReuse-dylib-8.0.79"
