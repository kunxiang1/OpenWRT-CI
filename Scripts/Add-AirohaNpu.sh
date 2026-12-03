#!/bin/bash
# 把 luci-app-airoha-npu（Airoha SoC 状态面板：NPU/PPE/帧引擎/超频）加进编译。
# 仓库 https://github.com/rchen14b/luci-app-airoha-npu
#   注意：仓库里有两套 Makefile，根目录那套是独立包（include $(TOPDIR)/feeds/luci/luci.mk），
#   子目录 luci-app-airoha-npu/ 那套是 feeds/luci/applications 布局（include ../../luci.mk），
#   直接整仓 clone 到 ./package 会被 buildroot 扫到两个同名包。所以这里只取根目录的包文件。
set -e

REPO="https://github.com/rchen14b/luci-app-airoha-npu.git"
BRANCH="main"
DST="./package/luci-app-airoha-npu"

echo "[airoha-npu] 拉取 $REPO ($BRANCH)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git clone --depth=1 --single-branch --branch "$BRANCH" "$REPO" "$TMP/src" >/dev/null 2>&1

rm -rf "$DST"
mkdir -p "$DST"
cp -a "$TMP/src/Makefile" "$DST/"
for d in root htdocs po; do
	[ -d "$TMP/src/$d" ] && cp -a "$TMP/src/$d" "$DST/"
done
echo "[airoha-npu] 已放入 $DST"

# ---- 本地修补：NPU 固件版本号兜底 ----
# 上游用 strings 扫固件二进制取版本，部分固件扫不到（显示 Unknown）。
# 这里补一段 dmesg 兜底：驱动 probe 时会打印 "NPU fw version: X"。
F=$(find "$DST" -path '*rpcd*' -name 'luci.airoha_npu' | head -1)
if [ -z "$F" ]; then
	echo "[airoha-npu] 未找到 rpcd 脚本，跳过版本补丁"
	exit 0
fi

python3 - "$F" <<'PY'
import sys

path = sys.argv[1]
src = open(path).read()
if "NPU fw version" in src:
    print("[airoha-npu] 版本兜底已存在，跳过")
    sys.exit(0)

anchor = '\t\t[ -z "$npu_ver" ] && npu_ver="Unknown"\n\tfi\n'
if anchor not in src:
    print("[airoha-npu] 未找到插入点，跳过（上游脚本结构可能已变）")
    sys.exit(0)

patch = anchor + (
    '\t# Fallback: the driver logs the loaded firmware version at probe time.\n'
    '\tif [ "$npu_ver" = "Unknown" ]; then\n'
    "\t\tnpu_ver=$(dmesg 2>/dev/null | grep -oE 'NPU fw version: [0-9.]+' | tail -1 | awk '{print $NF}')\n"
    '\t\t[ -z "$npu_ver" ] && npu_ver="Unknown"\n'
    '\tfi\n'
)
open(path, "w").write(src.replace(anchor, patch, 1))
print("[airoha-npu] 已加入 dmesg 版本兜底")
PY

echo "[airoha-npu] 完成"
