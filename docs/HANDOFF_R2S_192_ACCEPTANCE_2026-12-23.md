# 办公室 R2S 升级验收 | 2026-12-23

**给办公室 Codex：在办公室 Mac 上执行以下只读验收，先报告差异，不修复。** 不刷机、不重启、不刷新订阅、不切节点、不改网络或 SSH 信任。遇到登录或物理操作才请用户协助。不要输出密码、哈希、订阅链接、令牌、完整配置或原始日志。

## 已知状态

- 用户已通过 LuCI 升级，尚未完成实机验收。家中 Mac mini 经 10.0.1.254 上网，无法访问办公室，这不算 R2S 故障。不要把家中 UTM 当作测试目标。
- 上传文件：`OpenWrt-25.12.7-NanoPi-R2S-192.168.30.254-UniFOM-ext4-sysupgrade.img.gz`，SHA-256：`5b006bccd2794ca2084ae27c742d1b90683a3965af35aa154eb0f312445338ec`。已核对 LuCI 上传摘要、离线分区和配置；不能据此判定启动成功。记录实际是否取消保留设置，未知就注明未知。
- 参照 [制作交接](HANDOFF_OPENWRT_FIRMWARE.md)。本次密码沿用制作时生产 UTM 的 root 密码，不是空密码。未复制生产设备 SSH 密钥。

## 1. 先确认路径和身份

办公室 Mac 终端执行：

```sh
route -n get 192.168.30.254
route -n get default
scutil --dns | grep 'nameserver\[' | sort -u
curl --noproxy '*' --max-time 5 -sS -o /dev/null -w '%{http_code}\n' http://192.168.30.254/cgi-bin/luci/
ssh root@192.168.30.254
```

确认实际出口接口的 Mac 地址在 192.168.30.0/24。LuCI 可达只说明管理通，不证明上网经过旁路由。若超时，先确认物理 WAN 口接办公室可信 LAN、Mac 所在 VLAN、地址冲突及路由。若主机指纹变化，先经可信控制台核验，不能直接清除旧记录或关闭检查。若需密码，由用户在本地交互输入，不发到对话。无法 SSH 时用 LuCI 只读检查可见项，其余标未验证。

以下命令在 **R2S SSH 会话** 中分段执行：

```sh
ubus call system board
uname -r
df -h /
uptime
```

必须匹配 NanoPi R2S、friendlyarm,nanopi-r2s、rockchip/armv8、OpenWrt 25.12.7、6.12.122、ext4。机型或地址不符立即停止。确认原密码能登录与密钥能登录是两项不同结论。

## 2. 网络、管理和灯号

```sh
ip -4 addr show br-lan
ip -4 route
uci get network.lan.dns
ls /sys/class/net/br-lan/brif/
ip link show eth0
ip link show eth1
uci -q get dropbear.@dropbear[0].Interface
nft list chain inet fw4 unifom_management
for led in /sys/class/leds/*:wan /sys/class/leds/*:lan; do
  echo "$led"; cat "$led/device_name" "$led/link" "$led/tx" "$led/rx"
done
```

- br-lan 仅 eth0，地址 192.168.30.254/24，默认网关和 LAN DNS 均为 192.168.30.1；不能残留家庭网关。eth1 不入桥、无管理 IP。SSH 限 lan，实际 nft 规则应限制非管理接口和非本 /24 来源访问 TCP 22、80、443、9090。仅有规则文件不算生效。
- WAN 灯跟 eth0，LAN 灯跟 eth1，link/tx/rx 开启。请用户目测：空口灭、插线亮、有流量闪。不拔在用上联，不把两口同时接回同一交换网络。未目测就标未验证。

## 3. 服务、DNS 和 IPv6

```sh
apk list --installed 2>/dev/null | grep -E '^(dnsmasq-full|luci-app-openclash|kmod-usb-net-rtl8152|kmod-tun|kmod-nft-tproxy|uhttpd)-'
for s in openclash dnsmasq cron odhcpd; do
  echo "$s"; /etc/init.d/"$s" enabled && echo enabled || echo disabled
done
for p in clash dnsmasq crond odhcpd; do echo "$p"; pidof "$p"; done
crontab -l | grep 'openclash-cron-task' | cut -c1-90
uci get dhcp.lan.ignore
for i in all default br-lan; do cat "/proc/sys/net/ipv6/conf/$i/disable_ipv6"; done
ip -6 route
grep -hE '^(server=127\.0\.0\.1#|cache-size=|min-cache-ttl=|use-stale-cache|dhcp-range=|no-dhcp-interface=)' /var/etc/dnsmasq.conf.*
nslookup www.baidu.com 192.168.30.254
nslookup www.google.com 192.168.30.254
```

预期 dnsmasq-full 2.93-r6、OpenClash 0.48.002，三个主要服务自启且进程存活，odhcpd 禁用且不运行。每日 05:00 更新、周日 04:00 仅重启 OpenClash。LAN 不发 DHCP/RA，IPv6 三项均为 1，无 IPv6 默认路由。dnsmasq 转发至 127.0.0.1#7874，缓存为 0，无强制延长 TTL。国内外解析有响应，Fake-IP 合成地址不等于故障。路由器能解析不代表终端已使用它。

## 4. OpenClash 实际加载

```sh
uci get openclash.config.config_path
pid=$(pidof clash | awk '{print $1}')
tr '\000' '\n' < "/proc/$pid/cmdline" | grep '^/etc/openclash/.*yaml$'
ls /usr/share/openclash/ui/*/index.html
```

确认源为 /etc/openclash/config/UniFOM-Private.yaml，进程加载的是下方运行文件才继续。不要只看订阅原文。禁用命令跟踪，API 仅从设备回环地址 GET，不打印密钥。

```sh
set +x
api() {
  printf 'header = "Authorization: Bearer %s"\n' "$(uci -q get openclash.config.dashboard_password)" |
    curl -fsS --max-time 8 -K - "http://127.0.0.1:9090/$1"
}
api version
api providers/proxies | ruby -ryaml -e 'YAML.unsafe_load(STDIN.read).fetch("providers").each{|k,v|p [k,v["vehicleType"],v["proxies"]&.size,v["updatedAt"]]}'
api proxies | ruby -ryaml -e 'YAML.unsafe_load(STDIN.read).fetch("proxies").each{|k,v|p [k,v["type"],v["now"]] if v["all"] && k.match?(/自动测速|美国节点|AI|影音节点|漏网之鱼|节点选择/)}'
ruby -ryaml -e 'a=YAML.unsafe_load_file("/etc/openclash/UniFOM-Private.yaml"); s=a.fetch("sniffer");p a.fetch("tun").slice("enable","stack"),a.fetch("dns").slice("enhanced-mode","ipv6"),s.slice("enable","parse-pure-ip"),s.dig("sniff","HTTP","override-destination"),s.dig("sniff","QUIC","ports"),Array(s["skip-domain"]).grep(/12306/);p a.fetch("proxy-providers").transform_values{|v|v["health-check"]&.slice("enable","interval")}'
```

- 核对 alpha-oix-624635b，Metacubexd、Dashboard 都能打开。FlowerCloud、Maying、LiangXin、oixCloud 均有可用节点，测速间隔 3600 秒。oix 显示 File 可能正常；不能仅凭缓存节点断言已登录或订阅已更新。若提示设备授权，交用户登录，不代改凭据。
- AI 默认走美国自动测速，核对实际出口而非仅看组名。Fake-IP、gVisor、IPv6 关闭；嗅探启用，纯 IP 与 HTTP 覆写为 true，QUIC 包含 443/8443，跳过两条 12306 域名。差异先区分订阅更新、插件覆写和首启问题，勿直接套用旧版 system 栈。
- 查看启动以来错误摘要，特别是登录、订阅、规则集、端口占用和循环重启。当前策略组可能已被用户调整，记录差异，不强制切换。

## 5. 办公室终端实测

用现有经 R2S 上网的终端访问国内站、YouTube、Gemini，核对 OpenClash 连接中源 IP、目标、命中规则、策略链和最终节点。访问 [ipleak.net](https://ipleak.net)，等 DNS 检测完成，按[运行验收](build-validation.md)记录网络、浏览器安全 DNS、出口及解析器归属、IPv6 和 WebRTC。时间和源 IP 必须与 R2S 连接记录吻合。不能证明走 R2S 就标未验证，不用家中或云端结果代替。

## 回报格式

按「项目 | 预期 | 实测证据 | 通过 / 异常 / 未验证」回报。优先列影响使用的差异及下一步，不贴私密数据。定时任务存在不等于执行成功；待下次自然触发后看日志。未获另行授权不重启测试持久性。
