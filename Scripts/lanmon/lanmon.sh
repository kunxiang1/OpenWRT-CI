#!/bin/sh
# lanmon - 局域网每主机实时流量采样
#   数据源 /proc/net/nf_conntrack（conntrack 累计字节），与上一轮差分得到速率
#   输出   /var/run/lanmon/state.json（rpcd 读取）+ /www/lanmon.json（页面兜底通道）
#   依赖   busybox awk / date / mv，无第三方组件
LAN="${LAN_PREFIX:-192.168.199.}"
DIR=/var/run/lanmon
mkdir -p "$DIR"
NOW=$(date +%s)

awk -v lan="$LAN" -v now="$NOW" -v dir="$DIR" '
function islan(ip) { return substr(ip, 1, length(lan)) == lan }

BEGIN {
	# 同一次运行内的累计字节（重启即清零，不做持久化）
	accu = 0; accd = 0
	while ((getline l < (dir "/acc")) > 0) {
		split(l, a, / +/); accu = a[1] + 0; accd = a[2] + 0
	}
	# ARP 表 → MAC
	while ((getline l < "/proc/net/arp") > 0) {
		n = split(l, f, / +/)
		if (f[1] ~ /^[0-9]+\./) mac[f[1]] = f[4]
	}
	# DHCP 租约 → 主机名
	while ((getline l < "/tmp/dhcp.leases") > 0) {
		n = split(l, f, / +/)
		if (n >= 4 && f[3] ~ /^[0-9]+\./) {
			if (f[4] != "*") host[f[3]] = f[4]
			if (!(f[3] in mac)) mac[f[3]] = f[2]
		}
	}
	# 上一轮累计字节
	while ((getline l < (dir "/prev")) > 0) {
		split(l, f, / +/)
		pts[f[2]] = f[1] + 0; pu[f[2]] = f[3] + 0
		pd[f[2]] = f[4] + 0;  pc[f[2]] = f[5] + 0
	}
}

/^ipv[46]/ {
	t = 0
	for (i = 1; i <= NF; i++) {
		if ($i ~ /^src=/)        s[++t] = substr($i, 5)
		else if ($i ~ /^dst=/)   d[t]   = substr($i, 5)
		else if ($i ~ /^bytes=/) b[t]   = substr($i, 7) + 0
	}
	seen = ","
	for (k = 1; k <= t; k++) {
		if (b[k] == "") continue
		if (islan(s[k])) {
			up[s[k]] += b[k]
			if (index(seen, "," s[k] ",") == 0) { seen = seen s[k] ","; cnt[s[k]]++ }
		}
		if (islan(d[k])) {
			dn[d[k]] += b[k]
			if (index(seen, "," d[k] ",") == 0) { seen = seen d[k] ","; cnt[d[k]]++ }
		}
	}
}

END {
	# 写本轮累计值，供下轮差分
	cur = dir "/cur.tmp"
	printf "" > cur
	for (h in up) printf "%d %s %d %d %d\n", now, h, up[h], dn[h] + 0, cnt[h] + 0 >> cur
	for (h in dn) if (!(h in up)) printf "%d %s 0 %d %d\n", now, h, dn[h], cnt[h] + 0 >> cur
	close(cur)
	system("mv -f " cur " " dir "/cur && cp -f " dir "/cur " dir "/prev")

	n = 0
	for (h in up) list[++n] = h
	for (h in dn) if (!(h in up)) list[++n] = h

	# 速率 + 累计 + 排序（按 下行+上行 降序）
	for (i = 1; i <= n; i++) {
		h = list[i]
		dt = now - pts[h]
		if (dt <= 0) dt = 2
		du = up[h] - pu[h]; if (du < 0) du = 0
		dd = dn[h] - pd[h]; if (dd < 0) dd = 0
		accu += du; accd += dd
		RU[h] = du / dt; RD[h] = dd / dt; RC[h] = cnt[h] + 0
		tot_up += du / dt; tot_dn += dd / dt
		SC[h] = RD[h] + RU[h]
	}
	for (i = 2; i <= n; i++) {
		v = list[i]; j = i - 1
		while (j >= 1 && SC[list[j]] < SC[v]) { list[j + 1] = list[j]; j-- }
		list[j + 1] = v
	}

	printf "{\"time\":%d,\"total_up\":%.0f,\"total_down\":%.0f,\"cum_up\":%.0f,\"cum_down\":%.0f,\"hosts\":[", \
	       now, tot_up, tot_dn, accu, accd
	for (i = 1; i <= n; i++) {
		h = list[i]
		if (RU[h] == 0 && RD[h] == 0 && RC[h] == 0) continue
		if (printed++) printf ","
		printf "{\"ip\":\"%s\",\"mac\":\"%s\",\"host\":\"%s\",\"up\":%.0f,\"down\":%.0f,\"conns\":%d}", \
		       h, (h in mac ? mac[h] : ""), (h in host ? host[h] : ""), RU[h], RD[h], RC[h]
	}
	printf "]}\n"

	acc = dir "/acc.tmp"
	printf "%.0f %.0f\n", accu, accd > acc
	close(acc)
	system("mv -f " acc " " dir "/acc")
}' /proc/net/nf_conntrack > "$DIR/state.json.tmp" 2>/dev/null

mv -f "$DIR/state.json.tmp" "$DIR/state.json"

# 页面兜底通道：必须先写临时文件再 mv，否则浏览器可能读到半个 JSON 导致闪零
cp -f "$DIR/state.json" /www/lanmon.json.tmp 2>/dev/null && \
	mv -f /www/lanmon.json.tmp /www/lanmon.json 2>/dev/null && \
	chmod 644 /www/lanmon.json 2>/dev/null
