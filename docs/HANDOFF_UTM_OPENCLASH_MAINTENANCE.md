# UTM OpenWrt OpenClash 日常维护交接（内核更新 / 订阅更新 / 全节点测速）

## 2026-12-30：R4S 的 Oix 新设备提醒

- 北京时间 15:06–15:08 收到 5 封 OpenClash for oixCloud 新设备登录提醒，指纹各不相同。相同客户端名称不代表同一设备身份，指纹不同也不代表有多台实体设备。
- 用户前一晚重刷了 R4S 并更新 Oix 内核。排查 Gemini 时，也曾在 R4S 上沿用现有 Oix 认证，多次以独立临时目录和回环端口启动隔离内核；测试后已停止实例并清理临时目录，未修改生产配置或切换节点。
- 刷机可能导致重新登记，隔离实例也可能触发额外提醒；尚未逐封对齐启动时间，不能归因。未找到官方证据表明日常 YAML 刷新或单独更新内核必然改变指纹。参见 [客户端登录说明](https://docs.dler.io/account/client-sign-in.html)及 [OpenClash 安装与备份指南](https://docs.dler.io/other/openclash.html)。
- 再排查时，先按时间核对账户的已登录客户端与实例启动记录。需要用生产认证启动隔离实例时，先说明可能触发新设备提醒；不要为验证指纹反复启动，也不要未经确认撤销凭据。

本文记录通过 SSH 连接本机 UTM OpenWrt 旁路由执行 **内核更新、订阅更新、强制全节点测速** 的标准流程、注意事项与校验方式，供后续会话直接复用。

## 前置校验与安全边界

1. **确认目标设备身份**：`10.0.1.254` 在历史环境也曾用于实体路由（R2S/R4S），执行任何操作前必须先用专用密钥登录并核对板型与运行进程：
   - 密钥：`~/.ssh/utm_openwrt_ed25519`
   - 登录：`ssh -i ~/.ssh/utm_openwrt_ed25519 -o BatchMode=yes -o ConnectTimeout=5 root@10.0.1.254`
   - 预期板型：`ubus call system board` 返回 `model: "QEMU QEMU Virtual Machine"`、`target: "armsr/armv8"`
   - 预期进程：`/etc/openclash/clash -d /etc/openclash -f /etc/openclash/UniFOM.yaml`
2. **禁止泄露敏感信息**：不要在终端输出、日志回显或文档中打印 `dashboard_password`、`oix_email`、`oix_passwd`、`oix_token`、订阅 URL 或节点服务器地址。读取 UCI 时需过滤含 `secret|address=|password|passwd|token|key=|email` 的字段。
3. **禁止覆盖内核类型或逆向专有组件**：当前配置为 `openclash.config.core_type='Oix'`。只通过 OpenClash 内置脚本更新，不用普通上游 Mihomo 覆盖，不对 Oix 内核二进制做逆向、分析或节点地址提取。
4. **不清空 provider 缓存**：单个代理提供者拉取失败时保留现有缓存，不删除 `/etc/openclash/proxy_provider/` 下的文件。

## 标准执行步骤

### 1. 更新内核

先记录 `/etc/openclash/core/clash_meta -v` 首两行与 `/tmp/openclash.log` 当前行数，再调用 OpenClash 自带内核更新脚本（脚本会依据 `oix_token` 自动按 `Oix` 分支检查远端版本；有更新时自动下载、校验并重启 OpenClash）：

```sh
/usr/share/openclash/openclash_core.sh "Oix"
```

验收检查：
- 查看 `/tmp/openclash_version_history.json` 中的 `oix.ver` 与 `core_cv_cache.version`；
- 对比更新前后的 `/etc/openclash/core/clash_meta -v`；
- 检查 `/tmp/openclash.log` 增量日志：确认出现 `【Oix】Core Update Successful`（并等待服务重启就绪）或 `【Oix】Core Has Not Been Updated, Stop Continuing Operation`。

### 2. 更新订阅（配置订阅 + 代理提供者）

订阅分为两层，需按顺序执行：

#### 2.1 配置订阅（Config Subscriptions）

先记录 `/etc/openclash/config/*.yaml` 的 `sha256sum`，再运行与每日定时任务一致的订阅更新脚本：

```sh
/usr/share/openclash/openclash.sh
```

验收检查：
- 核对 `/tmp/openclash.log` 中各已启用配置订阅（当前为 `UniFOM-shared`、`UniFOM`、`oixCloud - smart`）的下载与配置测试结果（`test is successful`），以及是否触发重载（`No Change, Do Nothing!` 或重启成功）；
- 对比前后 `sha256sum /etc/openclash/config/*.yaml`；
- 注：BusyBox 环境下 `openclash.sh` 标准输出偶现一次 `basename` 用法提示但退出码为 `0`，以 `/tmp/openclash.log` 与文件哈希为准。

#### 2.2 代理提供者节点订阅（Proxy Providers）

当 YAML 配置无变更时，`openclash.sh` 不会主动刷新 `proxy-providers` 节点列表，需通过路由器本机 Mihomo REST API 强制拉取：

- 控制器端口：`PORT=$(uci -q get openclash.config.cn_port || echo 9090)`
- 鉴权密钥：`SECRET=$(uci -q get openclash.config.dashboard_password)`（仅在路由器本机变量中使用，不输出）
- 流程：
  1. `GET http://127.0.0.1:$PORT/providers/proxies` 列出所有 `vehicleType != "Compatible"` 的提供者，记录更新前节点数与 `updatedAt`；
  2. 依次调用 `PUT http://127.0.0.1:$PORT/providers/proxies/<URL编码后的提供者名>`（建议超时 `60s`）；
  3. 再次 `GET /providers/proxies` 核对更新后的节点数与 `updatedAt`。

异常处理与边界说明：
- 返回 `HTTP 204` 表示刷新成功；
- `oixCloud` 在 Oix 内核运行时表现为 `vehicleType=File`，`PUT` 返回 `204` 但 `updatedAt` 可能维持本地缓存时间戳；
- HTTP 提供者偶发 `HTTP 503`（如短暂 `HTTP 404` 或 `context deadline exceeded`）可针对失败项单独重试一次；若重试仍超时（如大文件订阅超过内核内部 20 秒拉取时限），保留原有缓存节点并在结果中如实记录。

### 3. 强制全部节点测速

通过 Mihomo REST API 分两步完成全节点测速与策略组刷新：

1. **全提供者健康检查**：对每个非 `Compatible` 代理提供者调用：
   ```text
   GET http://127.0.0.1:$PORT/providers/proxies/<provider>/healthcheck
   ```
   确认全部返回 `HTTP 204`（单个提供者根据节点数耗时约 5–35 秒）。
2. **全自动策略组延迟刷新**：从 `GET /proxies` 找出所有类型为 `URLTest`、`Fallback`、`LoadBalance` 的策略组，依次调用：
   ```text
   GET http://127.0.0.1:$PORT/group/<group>/delay?timeout=5000&url=https%3A%2F%2Fcp.cloudflare.com%2Fgenerate_204
   ```
   确认全部返回 `HTTP 200`，迫使所有自动测速组按最新延迟重算选中节点。
3. **汇总验收**：
   - 重新读取 `GET /providers/proxies`，统计各提供者的总节点数、可用数（`delay > 0`）、超时/0 ms 数量、最快节点与中位延迟；
   - 重新读取 `GET /proxies`，记录关键策略组（`📡 自动测速`、`🚀 节点选择`、`🐟 漏网之鱼`、`🧠 AI 服务`、`✨ Siri AI`、各地区 `URLTest` 组、`🎬 影音节点`）的当前 `now` 选中节点。

## 运行验收与 DNS 泄漏检查

- 若本次操作触发了 **内核升级、配置订阅变更或 OpenClash 重启**，必须按 [构建与运行验收](build-validation.md) 在流量经过 UTM OpenWrt 的目标设备浏览器中执行 `https://ipleak.net` 的 DNS 泄漏检查，并记录版本、节点、安全 DNS 状态与解析器归属；
- 若仅检查内核（无更新）、配置订阅无变更且仅刷新提供者与测速，应在交付结果中明确标注本次未改动配置及 `ipleak.net` 未复测。

## 2026-12-16 执行基线记录

- **执行时间**：2026-12-16 19:55–20:24（北京时间）
- **目标设备**：UTM OpenWrt `10.0.1.254`（`OpenWrt 25.12.6 r33311-981c978eff`，`QEMU Virtual Machine`，`armsr/armv8`）
- **内核**：`Mihomo Meta alpha-oix-c6be295`（已为远端最新，未重启；插件 `v0.48.002`）
- **配置订阅**：`UniFOM`、`UniFOM-shared`、`oixCloud - smart` 均校验通过且哈希无变更
- **代理提供者更新**：
  - `FlowerCloud`：首次 `503 (HTTP 404)`，重试 `204` 成功（63 节点）
  - `LiangXin`：`204` 成功（45 节点）
  - `oixCloud`：`204`（`File` 模式，146 节点，缓存时间 `2026-12-14`）
  - `Maying`：两次直连拉取均 `503 (context deadline exceeded)`，保留 108 节点缓存
- **全节点测速结果**：共 362 节点，346 可用 / 16 超时
  - `FlowerCloud`：62/63 可用，最快 49 ms，中位 160 ms
  - `LiangXin`：37/45 可用，最快 64 ms，中位 286 ms
  - `Maying`：107/108 可用，最快 41 ms，中位 94 ms
  - `oixCloud`：140/146 可用，最快 31 ms，中位 204 ms
- **测速后关键策略组**：`📡 自动测速` → `🇭🇰 香港 HKBN 3`；`🇺🇸 美国节点`（`🧠 AI 服务` / `✨ Siri AI`）→ `🌹 美国实验性 IEPL 专线 1`；`🎬 影音节点` → `🇨🇳 台湾 Fusion 6`
- **DNS 泄漏验收**：未变更配置与内核，本次未复测 `ipleak.net`
