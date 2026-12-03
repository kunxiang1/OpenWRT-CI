#!/bin/bash
# 把局域网实时流量面板（luci-app-lanmon）作为本地包放进编译树。
# 纯 shell 实现：rpcd 采集 conntrack 差分，LuCI JS 页面每 2 秒轮询出速率与曲线。
set -e

SRC="$GITHUB_WORKSPACE/Scripts/lanmon"
DST="./package/luci-app-lanmon"

echo "[lanmon] 组装本地包 -> $DST"
rm -rf "$DST"
mkdir -p "$DST/files"
cp -a "$SRC/Makefile" "$DST/"
for f in lanmon.sh lanmon-daemon.sh lanmon.init luci.lanmon overview.js menu.json acl.json; do
	cp -a "$SRC/$f" "$DST/files/"
done

chmod 0755 "$DST/files/lanmon.sh" "$DST/files/lanmon-daemon.sh" "$DST/files/lanmon.init" "$DST/files/luci.lanmon"
echo "[lanmon] 完成 ($(ls "$DST/files" | wc -l) 个文件)"
