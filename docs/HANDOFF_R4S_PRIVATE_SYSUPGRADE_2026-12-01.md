# NanoPi R4S 私有 LuCI 升级包交接

本文记录历史产物。以后制作 R2S、R4S 和 UTM 的 OpenWrt 固件，按 [新版制作交接](HANDOFF_OPENWRT_FIRMWARE.md) 执行；不沿用本文的 R2S 迁移底稿作为配置基准。

日期：2026-12-01。适用于标准版 NanoPi R4S（`friendlyarm,nanopi-r4s`），不适用于 R4S Enterprise、R4SE 或 R2S。

## 产物和边界

- TF 整盘镜像：`ImmortalWrt-24.10.7-NanoPi-R4S-UniFOM-SD.img.gz`，SHA256 `5fbe8e5bc925da891b3e472d097b069b9d6c3a1d21a0e8a1fb4a941561a371ef`。
- LuCI 升级包：`ImmortalWrt-24.10.7-NanoPi-R4S-UniFOM-squashfs-sysupgrade.img.gz`，SHA256 `17b3f2ce644dcdd8c61993a4ea1f35a3b6ed48663890b8b0e196bce2cb2fb8a2`。
- 两个产物的固件内容相同：R4S 官方引导、内核和 SquashFS，后接从 R2S 迁移并离线校验过的 F2FS 配置层。升级包另有 `fwtool` 机型元数据，不含官方签名。不能仅通过改名生成升级包，也不能把官方签名复制到修改后的镜像。
- 配置层含私有订阅、密钥和 OpenClash 状态。只在受控本地目录制作和保存，不进 Git、Gist、CI 或公共下载。文档里的哈希用于识别本次产物，不代表以后重建的哈希。

## 本地重做

从 [ImmortalWrt 官方目录](https://downloads.immortalwrt.org/releases/24.10.7/targets/rockchip/armv8/) 获取 `immortalwrt-24.10.7-rockchip-armv8-friendlyarm_nanopi-r4s-squashfs-sysupgrade.img.gz`，核对官方 `sha256sums`。本次使用的官方包 SHA256 为 `646d1d8e84a11ab52d670cff46b347ba5146c8674495a5d3861095e7cd57f46c`。

准备已经验证过的 R4S 私有 TF 镜像。不能用 R2S 母盘直接套 R4S 元数据。本次 TF 镜像展开后为 381,681,664 字节；前 73,531,392 字节与官方 R4S 镜像一致，其后是 F2FS。迁移时保留了 R2S 的 OpenClash 0.48.002、dnsmasq-full 2.93-r1 和配置；软件清单按 R4S 硬件驱动调整，清除了旧板型缓存。

准备 [OpenWrt fwtool](https://github.com/openwrt/fwtool)；本次在 macOS 通过 `cc -O2 fwtool.c -o fwtool` 编译。以下命令在新建的私有工作目录执行，目录内放置 `fwtool`、官方包（命名为 `official.img.gz`）及上述 TF 镜像：

```zsh
set -euo pipefail
umask 077
src=ImmortalWrt-24.10.7-NanoPi-R4S-UniFOM-SD.img.gz
out=ImmortalWrt-24.10.7-NanoPi-R4S-UniFOM-squashfs-sysupgrade.img.gz
test ! -e "$out"
gzip -t "$src"
./fwtool -i official.json official.img.gz
python3 -c 'import json; m=json.load(open("official.json")); assert m["supported_devices"]==["friendlyarm,nanopi-r4s"]; assert m["version"]["version"]=="24.10.7"; assert m["version"]["target"]=="rockchip/armv8"'
cp "$src" "$out"
chmod 600 "$out"
./fwtool -I official.json "$out"
./fwtool -T -i verify.json "$out" | cmp - "$src"
cmp verify.json official.json
shasum -a 256 "$out"
```

最后两次 `cmp` 都要成功：第一条证明升级包去除元数据后与原 TF 镜像逐字节一致，第二条证明写入的机型元数据能正确回读。不要用带尾部元数据的升级包直接做 `gzip -t` 并据此判断损坏；应对去除元数据后的 gzip 负载校验。

## 实机刷写和验收

1. 在目标设备确认 `ubus call system board` 返回标准 R4S，备份当前设置并准备可回退的 TF 卡。核对目标分区布局；本次镜像分区起始扇区与长度分别为 `65536 / 32768` 和 `131072 / 614400`（512 字节扇区）。
2. 使用 `sysupgrade -T -n /tmp/<升级包>` 预检，或在 LuCI 上传后读校验结果。若机型不符、分区布局变化、签名策略拒绝或其它校验失败，停止，不使用 `-F` 或「强制更新」。私有包未签名，是否接受以目标机策略为准。
3. 在 LuCI「系统 → 备份 / 升级 → 刷写新固件」上传 `*-sysupgrade.img.gz`，**取消勾选「保留设置」**，让镜像自带配置生效，而不是合并目标机旧配置。切换前让所有使用 `10.0.1.254` 的旧设备离线：该镜像沿用 R2S 的 IP 和 MAC，仅用于互换。
4. 重启后确认物理 WAN（`eth0`）接入 `br-lan`、LAN（`eth1`）只做链路检测；检查两个 LED 的插拔及活动行为、上游网关和 DNS `10.0.1.1`、实际加载的 UniFOM 配置、OpenClash 核心及订阅更新。按 [运行验收](build-validation.md) 用实际经过目标 R4S 的设备做 `ipleak.net` DNS 检测。

截至交接：机型元数据、镜像负载和产物 SHA256 均已离线校验；R4S 实机预检、LuCI 刷写、重启和 DNS 检测均未验证。此包用于一次性接管原 R2S 配置；后续同机升级应另做保留现行配置的方案。
