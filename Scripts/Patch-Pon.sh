#!/bin/bash
# 给 airoha-xpon 打 BWM_CHK_CTRL=0x00820000 补丁（XG-040G-MF 在华为 OLT 上 O2_3 循环的修复）
# 参考: https://github.com/pbs05/openwrt-pon-drivers/issues/13
#       https://github.com/rayniel/openwrt-pon-drivers/commit/1fd18dd11d94e607203dacf6b60fc59565255033
set -e

REG_SRC=$(find ./feeds -path '*airoha-xpon/src/airoha-xpon-regs.h' 2>/dev/null | head -1)
XPON_SRC=$(find ./feeds -path '*airoha-xpon/src/airoha-xpon-xgpon.c' 2>/dev/null | head -1)

if [ -z "$REG_SRC" ] || [ -z "$XPON_SRC" ]; then
	echo "[patch-pon] airoha-xpon 源码没找到，跳过（非 ponwrt 源码？）"
	exit 0
fi

echo "[patch-pon] regs: $REG_SRC"
echo "[patch-pon] xgpon: $XPON_SRC"

python3 - "$REG_SRC" "$XPON_SRC" <<'PY'
import sys

regs, xgpon = sys.argv[1], sys.argv[2]

# 1) regs.h 里加常量
src = open(regs).read()
if "AIROHA_XGPON_BWM_CHK_CTRL_STOCK" not in src:
    marker = "#define AIROHA_XGPON_BWM_O2349_CONTINUOUS_GRANT     BIT(17)"
    add = (marker + "\n"
           "/* Stock AN7583 BWmap check baseline: optional grant filters disabled. */\n"
           "#define AIROHA_XGPON_BWM_CHK_CTRL_STOCK 0x00820000")
    if marker in src:
        src = src.replace(marker, add, 1)
    else:
        src = src.replace("#define AIROHA_XGPON_DBG_BWM_CHK_CTRL 0x0804",
                          "#define AIROHA_XGPON_DBG_BWM_CHK_CTRL 0x0804\n"
                          "#define AIROHA_XGPON_BWM_CHK_CTRL_STOCK 0x00820000", 1)
    open(regs, "w").write(src)
    print("[patch-pon] regs.h 已加入 AIROHA_XGPON_BWM_CHK_CTRL_STOCK")
else:
    print("[patch-pon] regs.h 已有常量，跳过")

# 2) xgpon.c 在清 US_PROF_VLD 后写入 stock baseline
src = open(xgpon).read()
if "AIROHA_XGPON_BWM_CHK_CTRL_STOCK" in src:
    print("[patch-pon] xgpon.c 已打过补丁，跳过")
else:
    target = "airoha_xgpon_write(xpon, AIROHA_XGPON_US_PROF_VLD, 0);"
    inject = (target + "\n"
              "\tairoha_xgpon_write(xpon, AIROHA_XGPON_DBG_BWM_CHK_CTRL,\n"
              "\t                   AIROHA_XGPON_BWM_CHK_CTRL_STOCK);")
    if target not in src:
        print("[patch-pon] 没找到注入点，失败")
        sys.exit(1)
    src = src.replace(target, inject, 1)
    # 保证 include 里能用到常量（regs.h 已通过其它头文件包含，一般无需改）
    open(xgpon, "w").write(src)
    print("[patch-pon] xgpon.c 已注入 stock BWmap check 写入")
PY

echo "[patch-pon] 完成"