# UniFOM

![openclash](https://img.shields.io/github/v/tag/badregisters/UniFOM?filter=oc-*&sort=semver&label=OpenClash&color=blue&style=flat-square)
![shadowrocket](https://img.shields.io/github/v/tag/badregisters/UniFOM?filter=sr-*&sort=semver&label=Shadowrocket&color=blue&style=flat-square)
![license](https://img.shields.io/badge/License-MIT-green?style=flat-square)
![platform](https://img.shields.io/badge/Platform-Clash%20%7C%20Shadowrocket-lightgrey?style=flat-square)
![stash](https://img.shields.io/badge/Stash-discontinued-red?style=flat-square)

UniFOM 维护 OpenClash（Mihomo）个人版、共享版和 Shadowrocket 分流配置。当前源码版本：**OC v1.5.8 / SR v1.4.7**（2026-12-16）。[更新日志](CHANGELOG.md)

---

| 特性 | 说明 |
|:-----|:-----|
| DNS 分流 | 按域名选择解析路径，保留必要的真实 IP 例外；[在实际设备上验证 DNS](docs/build-validation.md) |
| 精细化分流 | AI、金融、支付、加密货币、流媒体、VoWiFi 独立策略组，减少误判 |
| 节点防抖 | url-test 容差按池计算 `4σ ≤ tol ≤ 0.25×baseline`：近距离池 20ms / 远距离池 50ms |
| 冷启动生存 | GitHub 域名硬编码 + 多级 DNS 兜底（nameserver-policy → fallback），弱网维持基础可用 |
| 工业化规则集 | GEOSITE/GEOIP 优先，按需混用 BM7 / Loyalsoldier / ACL4SSR |
| 多平台维护 | OC 和 SR 对齐主要服务的分流目标，节点筛选和 DNS 实现按客户端区分。Stash 已停止维护 |
| 在线生成器 | 订阅链接纯浏览器内处理，不经过任何服务器，无泄露风险 |

---

## 快速开始

**在线生成（推荐）**：填写机场订阅链接后直接在浏览器内生成，订阅链接不经过任何服务器

**[→ 在线生成配置 / Generate Config](https://badregisters.github.io/UniFOM/)**

**Shadowrocket 预构建版**：节点自举区含示例机场域名，不影响使用，可直接导入或作为订阅；
如需替换机场域名，使用上方在线生成器或手动修改:

**[→ UniFOM.conf](https://raw.githubusercontent.com/badregisters/UniFOM/main/shadowrocket/dist/UniFOM.conf)**

**本地构建（Clash）**：
1. 复制 `clash/src/secrets.example.yaml` → `clash/src/secrets.yaml`，填写机场订阅链接
2. 安装依赖：`pip install -r requirements.txt`
3. 仅本地生成：`python3 scripts/build.py oc oc-private oc-shared --no-sync`
   `oc-private` 生成含 oixCloud 的 `UniFOM-Private.yaml`，独立发布到 `OC_PRIVATE_GIST_ID`（或本机忽略文件 `clash/src/.oc-private-gist-id`）指定的非公开 Gist。
4. 个人版 `UniFOM.yaml` 和共享版 `UniFOM-shared.yaml` 位于 `clash/openclash/dist/`。文件包含私有订阅地址，不要公开分享。

---

## 策略组

### 核心

| 策略组 | 类型 | 说明 |
|:-------|:----:|:-----|
| 🚀 节点选择 | select | 主入口，手动选择或委托子组 |
| 📡 自动测速 | url-test 20ms | 按延迟选择节点，不验证服务地区或账户权限 |
| 🎛️ 手动切换 | select | 全量节点手动选 |
| 🎬 影音节点 | url-test | OC 按机场筛选，SR 按节点名匹配，详见下文 |
| 🚄 Speedtest | select | 测速专用，默认直连（避免节点带宽干扰读数） |
| 🐟 漏网之鱼 | select | 未匹配流量的最终 fallback |
| 🎯 全球直连 | select | 强制直连 |
| 🛑 广告拦截 | select | 默认 REJECT |
| 🛡️ 隐私保护 | select | 默认 REJECT，独立控制选定的手机遥测域名 |
| 🍏 Apple 遥测 | select | 默认跟随苹果服务，可单独切换为 REJECT |

### 地区

OC 各地区组采用单层 `url-test`，在该地区的机场节点之间直接测速择优，不再区分“优选/标准”。节点来源前缀为花云 🌹、oixCloud 🕳️、魅影 👥、良心云 💔，保留原始节点名。OC 排除订阅提示等伪节点，通过 `secrets.yaml` 的 `oc` 字段控制机场是否纳入个人版。

原个人版排除 oixCloud，自动测速和地区组仅使用花云；Private 版使用花云和 oixCloud。两版的魅影和良心云仅加入手动切换和影音节点，不参与常规地区测速。共享版仅加载标记为 `shared: true` 的机场，当前为魅影和良心云。手动切换不套用影音筛选。

| 🇭🇰 香港 | 🇹🇼 台湾 | 🇯🇵 日本 | 🇸🇬 狮城 | 🇺🇸 美国 | 🇬🇧 英国 | 🇺🇳 小众 |
|:------:|:------:|:------:|:------:|:------:|:------:|:------:|
| url-test | url-test | url-test | url-test | url-test | url-test | select |

OC 仅保留 13 个地区：香港、台湾、日本、新加坡、美国、英国、德国、土耳其、印度、法国、阿根廷、喀麦隆、冰岛。前六个设常用地区组；`🇺🇳 小众` 从当前版本全部机场筛选后七个地区，保持手动选择。

OC 在机场 provider 和引用节点的策略组两处执行地区白名单。Mihomo 下载缓存保留机场原始响应，判断筛选效果应查看运行中的策略组。

### 影音节点

OC 影音组仅限香港、台湾、日本、新加坡、美国。个人版与共享版对同一机场使用相同条件。以下名单只影响影音组，不删除手动切换中的节点：

| 机场 | OC 影音筛选 |
|:--|:--|
| 花云 | 实验性、1X 或流媒体 |
| oixCloud（仅 Private） | 台湾、日本、新加坡的 Fusion |
| 魅影 | 上述五个地区的 V4xxU 系列 1X 节点，不限具体编号和线路 |
| 良心云 | 上述五个地区的全部有效节点，不限编号、线路或「流媒体」标签 |

OC 和 SR 影音组均不使用 YouTube Premium 实测白名单。SR 按节点名识别五区内的魅影 V4xxU 1X 和良心云（中文地区名、可选线路或城市、编号后接竖线），不要求良心云带「流媒体」标签。机场改名后需复核。

### 服务

| 策略组 | 默认节点 | 类别 |
|:-------|:---------|:-----|
| 🧠 AI 服务 | 美国节点 → 日本节点 → 台湾节点 → 狮城节点 → 手动切换 | AI |
| ▶️ 油管视频 | 影音节点 | 流媒体 |
| 🎥 奈飞视频 | 影音节点 | 流媒体 |
| 📱 TikTok | 影音节点 | 流媒体 |
| 🎧 Spotify | 影音节点 | 流媒体 |
| 🌍 国外媒体 | 影音节点 | 流媒体 |
| 📺 哔哩哔哩 | 全球直连 | 国内媒体 |
| 🌏 国内媒体 | 全球直连 | 国内媒体 |
| 📺 巴哈姆特 | 台湾节点 | 流媒体 |
| 🎶 网易音乐 | 全球直连 | 国内媒体 |
| ✈️ 电报消息 | 美国节点 | 社交 |
| 🐦 X | 美国节点 | 社交 |
| 🍎 苹果服务 | 全球直连 | 平台 |
| ✨ Siri AI | 美国节点 → 台湾节点 → 日本节点 → 狮城节点 → 香港节点 → 手动切换 → 全球直连 | AI |
| 🪟 微软服务 | 全球直连 | 平台 |
| ☁️ 微软云盘 | 节点选择 | 平台 |
| 🎮 游戏平台 | 香港 → 狮城 → 台湾 → 日本 → 节点选择 → 手动切换 → 全球直连 | 游戏 |
| 🏦 香港金融 | 香港节点 | 金融 |
| 🅿️ PayPal | 美国节点 | 金融 |
| 🦉 Wise | 全球直连 | 金融 |
| 🪙 Crypto | 狮城节点 | 金融 |
| 📞 VoWiFi | 全球直连 | 通话 |
| 📢 谷歌FCM | 节点选择 | 推送 |
| 📇 HTTPDNS | REJECT | 安全 |

---

## 分流说明

- 表中箭头表示手动选择组的候选顺序，不是自动故障切换。新导入默认选第一项，已有设备可能保留上次选择。美国节点在区域内自动测速，不锁定单个出口。
- OC 通过 `google-gemini` 将 Gemini 和 Antigravity 的 `daily-cloudcode-pa.googleapis.com` 分到 AI 服务组，没有为单个产品锁定节点。
- 基础 Siri 请求直连，指定地区探测和中继走 Siri AI，模型下载跟随苹果服务。真实 IP 例外不等于强制直连。
- [UTM 日常维护](docs/HANDOFF_UTM_OPENCLASH_MAINTENANCE.md) · [OpenClash 维护技能](skills/openwrt-openclash-maintain/SKILL.md) · [私有固件制作](docs/HANDOFF_OPENWRT_FIRMWARE.md)

## 规则优先级

| # | 类别 | 说明 |
|--:|:-----|:-----|
| 1 | 传输层基础 | Apple APNs、Google/Cloudflare DNS IP 段 |
| 2 | 冷启动保障 | GitHub 域名硬编码（规则集拉取前生效） |
| 3 | VoWiFi 专道 | SIP/IKEv2/ePDG 端口与域名 |
| 4 | 内网直连 | RFC 1918 私有地址 + UnBan 误杀恢复 |
| 5 | 游戏平台 | Activision、Hoyoverse、Ubisoft 等硬编码 |
| 6 | 金融 / 支付 | Wise、PayPal、港银、Crypto 规则集 |
| 7 | 自定义覆写 | 阿里 SDK UDP 探测拦截、NotebookLM / Google AI 定向、Apple Intelligence 定向、AutoDesk 拦截 |
| 8 | 腾讯/阿里 ASN | 国内厂商海外托管 IP 强制直连 |
| 9 | HTTPDNS 拦截 | 国内厂商 DNS IP 段封锁 |
| 10 | 地理锁定服务 | Truth Social 美区强制 |
| 11 | 规则集挂载 | FCM、Telegram、AI、Apple、微软、流媒体等 |
| 12 | GFW 列表 | ProxyGFWlist |
| 13 | 国内媒体 | ChinaMedia、GEOSITE:cn、.cn 后缀 |
| 14 | GeoIP CN | 中国大陆 IP 段直连 |
| 15 | 漏网之鱼 | 未匹配流量 |

---

## 目录结构

```
clash/
  src/
    base.yaml              - 共享规则集 / 代理提供商 / 策略组（所有 Clash 平台通用）
    secrets.yaml           - 订阅链接，已 gitignore，仅本地使用
    platform/
      mihomo.yaml          - Mihomo (OpenClash) 专属头部：端口、TUN、Geo、嗅探、DNS
      stash.yaml           - Stash (Clash Premium) 专属头部：端口、TUN、嗅探、DNS
  openclash/dist/          - OC 可部署输出，已 gitignore，仅本地使用
  stash/dist/              - Stash 可部署输出，已 gitignore，仅本地使用

shadowrocket/
  src/base.conf            - SR 配置源文件（纳入 git 管理）
  dist/UniFOM.conf         - SR 可部署输出（纳入 git 管理）

scripts/
  build.py                 - 拼接平台头部 + base.yaml，注入订阅信息；同步生成 SR dist
```

## 分支策略

- `main`      : 稳定版
- `feat/*`    : 功能开发
- `release/*` : 发布与 RC 稳定化

## 版本标签

- Shadowrocket : `sr-vX.Y.Z` / `sr-vX.Y.Z-rc.N`
- OpenClash    : `oc-vX.Y.Z` / `oc-vX.Y.Z-rc.N`
- Stash        : `stash-vX.Y.Z` — 最终版本 `stash-v1.2.0`，已停止维护

## Stash 停止维护说明

Stash 基于 Clash Premium 内核，其 DNS 架构无法满足本项目对 DNS 泄露防护的要求：境外域名的 DNS 查询无法经由代理节点发出，`follow-rule` 选项在节点地址为域名时存在不可回避的死锁。详见 [docs/dns-leak-platform-notes.md](docs/dns-leak-platform-notes.md)。

代码与历史记录完整保留，最终可用版本为 [`stash-v1.2.0`](https://github.com/badregisters/UniFOM/tree/stash-v1.2.0)。

---

## 致谢

- [a-nomad](https://github.com/colin-chang/YouTubeResources) — 配置理念与 DNS 泄漏防护方案的核心参考
- [blackmatrix7](https://github.com/blackmatrix7/ios_rule_script)
- [Loyalsoldier](https://github.com/Loyalsoldier/surge-rules)
- [ACL4SSR](https://github.com/ACL4SSR/ACL4SSR)
- [SKK.moe](https://ruleset.skk.moe)
