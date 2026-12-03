#!/bin/bash
# 把「局域网实时流量」面板（luci-app-lanmon）作为本地包加进编译树。
# 源码仓库：https://github.com/kunxiang1/luci-app-lanmon
#   纯 shell + LuCI JS，零第三方依赖；rpcd 采集 conntrack 差分，前端每 2 秒刷新。
set -e

REPO="https://github.com/kunxiang1/luci-app-lanmon.git"
BRANCH="main"
DST="./package/luci-app-lanmon"

echo "[lanmon] 拉取 $REPO ($BRANCH)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git clone --depth=1 --single-branch --branch "$BRANCH" "$REPO" "$TMP/src" >/dev/null 2>&1

rm -rf "$DST"
cp -a "$TMP/src" "$DST"
rm -rf "$DST/.git" "$DST/.github" "$DST/.gitignore"

# 包里这几个必须是可执行（git 的 exec 位如果丢了，INSTALL_BIN 也会兜住，这里再加一层保险）
chmod 0755 "$DST/files/lanmon.sh" "$DST/files/lanmon-daemon.sh" \
           "$DST/files/lanmon.init" "$DST/files/luci.lanmon" 2>/dev/null || true

echo "[lanmon] 已就位：$(ls "$DST/files" 2>/dev/null | wc -l) 个文件"
