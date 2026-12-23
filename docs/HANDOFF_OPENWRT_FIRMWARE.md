# OpenWrt 私有固件制作交接

## 触发与授权

由 Dot 在云端每周六上午检查 OpenWrt 正式稳定版，Codex 不另建巡检。只有 Dot 确认有比上次已处理版本更新的正式稳定版，并明确向 UniFOM Codex 交付构建任务后，Codex 才构建和验证 三个机型、四份私有固件（R2S 双 IP 版本）。开工前核对官网正式发布、各目标镜像及校验值；公告、RC 或 Snapshot 不触发制作。授权范围仅限构建与验证，**不自动刷机**，不在生产设备上执行升级或重启，不推送私有产物，不发 Release。生产刷写须另行取得用户明确授权。

## 基准与设备差异

- **R2S、R4S 以 UTM 的实测 runtime 为功能与配置基准**，不以旧实体机备份为现网基准。读取 UTM 当前生效的 OpenWrt、OpenClash、DNSMasq、控制面板、订阅、定时任务及 IPv6 设置，区分可迁移设置和临时或平台专用内容。
- UTM、R2S、R4S 使用同一 OpenWrt 正式发布版本，插件和功能尽量同版；无法对齐时列明原因与差异。各自使用正确的目标镜像、引导、分区及硬件驱动。R2S、R4S 的网口映射和 LED 按对应板型适配，不照搬 UTM 的虚拟设备配置。
- 私有设置和固件只在受控本地目录处理和交付，不上传 Git、Gist 或公共 CI。

## 每次固定交付四份

| 机型 | 管理地址 | 网关及 LAN DNS | 目标与格式 |
| --- | --- | --- | --- |
| R2S | `10.0.1.254/24` | `10.0.1.1` | rockchip/armv8，friendlyarm_nanopi-r2s，ext4 sysupgrade |
| R2S | `192.168.30.254/24` | `192.168.30.1` | 同上，文件名必须含 `192.168.30.254` |
| R4S | `10.0.1.254/24` | `10.0.1.1` | rockchip/armv8，friendlyarm_nanopi-r4s，ext4 sysupgrade |
| UTM | `10.0.1.254/24` | `10.0.1.1` | armsr/armv8，generic，ext4 combined-efi |

- **四份均保留构建时生产 UTM 的原 root 密码**。只读提取 root 的密码哈希，替换各目标最终 `/etc/shadow` 中 root 的密码字段，不复制整份账户库。取不到、为空、被锁定或不兼容就停下报告，不回退为空密码。不得打印、提交或上传密码、哈希、订阅、令牌、SSH 密钥。
- 两份 R2S 从同一份基准分别生成。同步调整管理地址、网关、LAN DNS 和管理来源网段；检查旧网段残留，不全局替换订阅内容。仅允许对应可信 /24 从 br-lan 管理，不开放 WAN 管理。同 IP 设备不能同时接入同一网段。
- NanoPi 物理 WAN 口 eth0 改作 br-lan 唯一成员，不建 WAN/WAN6 上联。eth1 独立，不加入桥；按板型复核 WAN/LAN 灯分别跟随 eth0/eth1 的 link、tx、rx。不要用 UTM 设备配置覆盖板型初始化。

## 制作流程与排坑（25.12.7）

1. 按四个目标检查本地成品、清单和校验值，避免重复。核对[正式发布目录](https://downloads.openwrt.org/releases/)中两套目标的官方镜像、ImageBuilder 及 SHA-256，核对 OpenClash APK 来源和摘要。先执行 `python3 scripts/check_secrets.py`。只读确认 SSH 目标确为生产 UTM，记录系统版本、实际启用的插件、软件包和运行配置。
2. 本次 Apple Silicon Mac 使用本地临时 Lima（VZ、Rosetta、禁用主机目录挂载）和 Ubuntu 24.04 amd64 容器运行 Linux x86_64 ImageBuilder。先用公开包试构建，再导入私有覆盖文件。工作目录权限 0700，私有归档及成品 0600。临时脚本和虚拟机不作为下次构建的依赖。
3. 从 UTM 按白名单迁移 OpenClash UCI、订阅源文件、内核、覆写、自定义规则、地理库、双面板、dnsmasq、防火墙、Dropbear、LuCI、定时任务及 IPv6 禁用设置。排除日志、历史、缓存、旧备份和设备密钥；不把运行时生成的 YAML 当订阅源。核对首启脚本不会重置配置，禁用 odhcpd，启用 OpenClash。
4. 按目标选 PROFILE，使用 `make image`、`FILES`、`PACKAGES`、`ROOTFS_PARTSIZE` 制作。以目标机或上次可用包核对分区起点和大小，不统一套 320 MiB。本次 NanoPi 根分区 300 MiB（起始扇区 131072），UTM EFI 128 MiB、根分区 512 MiB（起始扇区 262656）。布局不符可能触发整盘重写。分阶段调用 `build_image` 时保留各板型自己的 `root.orig-<target>` 和 APK 数据库，否则清单生成会失败。
5. 包安装会追加服务账户。封包前检查 passwd/shadow 账户唯一性、对应关系和 shadow 权限 0600，保留目标系统账户。解出四份成品，在本地逐一比较 root 密码字段与 UTM 是否相同，只报告是否匹配。
6. 本次 make_ext4fs 位图尾部填充未设置。只在离线分区副本上做 `e2fsck -fp`，检查返回码并用 `e2fsck -fn` 复检，通过后再由 ImageBuilder 生成升级元数据。不要直接修改已封装的 NanoPi 包。用 fwtool 读取并核对 supported_devices 和版本；R2S 核对 rtl8152，R4S 核对 r8169。
7. 本次 UTM 官方底包和新包缺有效备份 GPT。逐版检查，不盲修。仅在主表 CRC 正确且尾部确无分区数据时，按原布局在副本上处理尾部填充，用 `sgdisk -e` 重建备份表、`sgdisk -v` 复核。逐字节确认分区内容未变，检查磁盘 GUID 和 EFI 引导文件 BOOTAA64.EFI，再压缩、重算校验值。
8. OpenClash 构建时可能引用构建机不存在的绝对路径。核实目标根目录的 lib/functions.sh、uci.sh、log.sh、openclash_etag.sh 等文件，在断网 ARM64 chroot 中实际加载脚本。为隔离环境提供随机设备，否则 dnsmasq 可能报随机数初始化失败。检查 UCI、内核版本、dnsmasq、订阅解析及管理防火墙规则语法。

### 本次验收边界

25.12.7 从 25.12.6 UTM 取样，保留 OpenClash 0.48.002、oix 624635b、UniFOM-Private、Metacubexd 和 Dashboard；dnsmasq-full 为 2.93-r6。每日 05:00 更新、周日 04:00 重启 OpenClash。以上是本次记录，不锁定未来版本。四份均通过离线回读和交付哈希复核；隔离执行不等于完整启动。未刷机，未验证实机登录、网口、LED、订阅联网和 DNS 泄漏。

## 验证与交付

逐份核对目标、机型元数据、分区布局、插件、私有设置及 SHA-256。区分 LuCI 升级包与 TF 整盘镜像，不能靠改文件名转换；注明是否应保留旧设置。可在隔离 UTM 副本启动验证；能访问目标机时可做非写入升级预检，失败不强刷。只有已启动并实际验证的设备才能报告服务、网口和 DNS 工作正常；按 [运行验收](build-validation.md) 记录 DNS 泄漏检查结果。

需要使用内置私有配置时，备份后取消 LuCI「保留设置」，避免旧配置覆盖新包；这不影响包内已保留的 root 密码。四份交付到本机非同步目录，附软件包清单和 SHA256SUMS，复制后再次校验，确认无误再关闭隔离环境并清理临时私有副本。

交付文件路径、机型、版本、用途、校验值与未验证项。Dot 明确交付构建任务前不预做包，交付后不自动部署。
