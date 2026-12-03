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

# ---- 本地修补 1：NPU 固件版本号兜底 ----
# 上游用 strings 扫固件二进制取版本，部分固件扫不到（显示 Unknown）。
# 这里补一段 dmesg 兜底：驱动 probe 时会打印 "NPU fw version: X"。
F=$(find "$DST" -path '*rpcd*' -name 'luci.airoha_npu' | head -1)
if [ -z "$F" ]; then
	echo "[airoha-npu] 未找到 rpcd 脚本，跳过版本补丁"
else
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
    '\t# Some firmware images carry no version string; the driver reports the\n'
    '\t# loaded NPU firmware version at probe time instead.\n'
    '\tif [ "$npu_ver" = "Unknown" ]; then\n'
    "\t\tnpu_ver=$(dmesg 2>/dev/null | grep -oE 'NPU fw version: [0-9.]+' | tail -1 | awk '{print $NF}')\n"
    '\t\t[ -z "$npu_ver" ] && npu_ver="Unknown"\n'
    '\tfi\n'
)
open(path, "w").write(src.replace(anchor, patch, 1))
print("[airoha-npu] 已加入 dmesg 版本兜底")
PY
fi

# ---- 本地修补 2：界面中文化 ----
# 上游只带西语翻译（po/es），没有中文。面板文案都在 status.js 里用 _('...') 包着，
# 没有对应 .lmo 时 _() 原样返回，所以直接把原文替换成中文即可，不依赖 i18n 机制。
JS="$DST/htdocs/luci-static/resources/view/airoha_npu/status.js"
if [ -f "$JS" ]; then
	python3 - "$JS" <<'PY'
import re, sys

path = sys.argv[1]
T = {
    "N/A": "无",
    "No clients": "无客户端",
    "Idle": "空闲",
    "Poor": "差",
    "Fair": "中",
    "Good": "好",
    "Band %d": "频段 %d",
    "%d sta": "%d 个终端",
    "devmem is not available on this build": "此固件缺少 devmem 工具",
    "TX": "发送",
    "RX": "接收",
    "TX Drop": "发送丢包",
    "RX Drop": "接收丢包",
    "HW Offload: %s%%": "硬件卸载：%s%%",
    "CPU: %s": "CPU：%s",
    "HWF: %s": "硬件转发：%s",
    "TX: %s": "发送：%s",
    "P7 WiFi DMA": "P7 WiFi DMA",
    "Drop %s": "丢包 %s",
    "Active": "已启用",
    "Off": "关闭",
    "8x RISC-V via PCIe RAM": "8 核 RISC-V（经 PCIe RAM）",
    "Manages: ": "负责： ",
    "PPE init, WDMA rings, flow stats": "PPE 初始化、WDMA 环、流统计",
    "PPE Engines": "PPE 引擎",
    "Bound ": "已绑定 ",
    "Total ": "总计 ",
    "PSE Shared Buffer": "PSE 共享缓冲区",
    "%d used / %d free (%s%%)": "已用 %d / 空闲 %d（%s%%）",
    "Internal Switch (1G LAN3/4)": "内部交换（1G LAN3/4）",
    "WAN (USXGMII 10G)": "WAN（USXGMII 10G）",
    "LAN2 (USXGMII 10G)": "LAN2（USXGMII 10G）",
    "CPU DMA 1": "CPU DMA 1",
    "CPU DMA 2": "CPU DMA 2",
    "PSE Port Queue Status": "PSE 端口队列状态",
    "Error: %s": "错误：%s",
    "Could not set the governor: %s": "无法设置调频策略：%s",
    "Could not set the maximum frequency: %s": "无法设置最高频率：%s",
    "Unknown": "未知",
    "Confirm overclock": "确认超频",
    "%d MHz is above %d MHz, which is as far as this has been tested. The board may run unstable or stop responding until it is power cycled.":
        "%d MHz 高于已验证过的 %d MHz。主板可能不稳定或失去响应，需断电重启才能恢复。",
    "Cancel": "取消",
    "Continue": "继续",
    "Applying...": "应用中...",
    "Failed: %s": "失败：%s",
    "CPU set to %d MHz": "CPU 已设为 %d MHz",
    "Overclock request failed: %s": "超频请求失败：%s",
    "Apply": "应用",
    "Not available: unrecognised SoC": "不可用：未识别的 SoC",
    "The frequency must be between %d and %d MHz": "频率必须在 %d 到 %d MHz 之间",
    "Direct PLL write, %d-%d MHz. Tested up to %d MHz.": "直接写 PLL，范围 %d-%d MHz，已验证到 %d MHz。",
    "Airoha SoC Status": "Airoha SoC 状态",
    "CPU Frequency": "CPU 频率",
    "Current Frequency": "当前频率",
    "Governor": "调频策略",
    "Max Frequency": "最高频率",
    "Overclock": "超频",
    "CPU Cores": "CPU 核心",
    "SoC": "SoC 型号",
    "NPU & Offload Engine": "NPU 与卸载引擎",
    "NPU Status": "NPU 状态",
    "Active (%s)": "运行中（%s）",
    "Not Active": "未运行",
    "Firmware / Clock / Cores": "固件 / 频率 / 核心",
    "%s | %s | %d cores": "%s | %s | %d 核",
    "Reserved Memory": "预留内存",
    "%s (%d regions)": "%s（%d 个区域）",
    "Frame Engine": "帧引擎",
    "PPE Flow Offload Entries": "PPE 流表卸载条目",
    "Index": "索引",
    "State": "状态",
    "Type": "类型",
    "Original Flow": "原始流",
    "New Flow": "转换后流",
    "Ethernet": "以太网",
}

src = open(path).read()
if "Airoha SoC 状态" in src:
    print("[airoha-npu] 中文化已存在，跳过")
    sys.exit(0)

n = [0]
def repl(m):
    q, s = m.group(1), m.group(2)
    if s in T:
        n[0] += 1
        return "_(" + q + T[s] + q + ")"
    return m.group(0)

new = re.sub(r"_\(\s*(['\"])((?:\\.|(?!\1).)*)\1\s*\)", repl, src)
open(path, "w").write(new)
print("[airoha-npu] 已中文化 %d 处" % n[0])
PY
else
	echo "[airoha-npu] 未找到 status.js，跳过中文化"
fi

echo "[airoha-npu] 完成"
