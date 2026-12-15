# Siri AI / AppleFlow：回家在 UTM 继续验证

## 接手任务

用户要求在家中 UTM 继续。读完先自行识别环境、构建、检查、做隔离对照，能由代理完成的不要交给用户。**不推个人或共享 Gist，不覆盖正式订阅，不改家庭 DHCP、网关或全网运行配置。** 若只有生产实例且不能隔离，完成离线检查后再请求切换授权。不要把 R2S 当成测试目标。

- GitHub 基线 59276bc：Siri AI 默认台湾、日本、美国；当时两份 Gist 已回读一致。select 顺序不是故障转移，已有设备可能记住旧选择。
- 实验版 483e030：仅 OC 个人和共享，未发布 Gist。家中先测个人版。SR 不变；构建器按 [Stash] / [Mihomo] 行尾标记隔离平台。见 git diff 59276bc 483e030。
- 参考 [AppleFlow 模板](https://github.com/Kianuni/AppleFlow/blob/main/modules/AppleFlow-Mihomo.yaml)、[Apple 网络端点](https://support.apple.com/en-us/101555)、[早期排查](HANDOFF_SIRI_AI_2026-11-24.md)。社区对端点用途的解释是待验证假设，不是抓包结论。

## 已知证据

办公室 R2S 旧规则下，guzzoni 和 Cloudflare 中继曾命中美国 GTT；模型下载超时、gspe19 连接重置、gateway 写入失败涉及同一代理入口。日志轮转，不能归因到某次手机报错。

12 月 15 日 16:09:46–16:11:06 北京时间，六端点各 12 轮、5 秒超时，台湾 Fusion 10 成功 72/72，日本 IXP 2 成功 69/72（Fastly 两次、模型一次超时）。不是家中测量，也不是 Siri 业务成功率。另测 cp4.cloudflare.com 和 apple-relay.apple.com，普通 HEAD 在直连及三地均失败，不单凭此判定故障。

两份实验产物已通过 PyYAML、静态规则顺序和 DNS 列表检查，项目测试 3/3。旧 macOS Ruby Psych 对原有 health-check 行内 URL 报错，最终以目标内核为准。尚未做内核加载、真实 DNS、UDP、手机业务验收。

## 执行顺序

1. 先看 git status -sb，干净时 git pull --ff-only，确认 483e030 已合入并核查后续差异。dist 和 secrets 不随 Git 传输；确认家中 clash/src/secrets.yaml 存在，不打印订阅、认证或 API 密钥。只运行：

   ```sh
   python3 scripts/build.py oc oc-shared --no-sync
   python3 scripts/test_validation.py
   ```

   输出 clash/openclash/dist/UniFOM.yaml 和 UniFOM-shared.yaml。要重建基线，在临时独立工作区用相同私有输入及 --no-sync，勿回退当前分支。没有 secrets 时先做运行副本差异实验，不称为完整构建。

2. 参考 [UTM 对照记录](SMART_GROUP_UTM_2026-12-12.md)。历史地址 10.0.1.254、内核 alpha-oix-496813f，**同地址也用过实体路由**。核对 UTM 虚拟机、网卡 MAC、SSH 指纹和 ubus call system board。核实当前进程参数、工作目录、配置路径、版本、DNS 端口和控制器实际选择。不要沿用办公室密钥或盲信 IP。
3. 在隔离 VM 或快照副本测试，克隆机先断开桥接避免重复 IP/DHCP。备份原始配置、运行 YAML、OpenClash 设置及策略选择到受限目录。用实际内核 -t -d 工作目录 -f 候选文件检查，复用匹配版本的规则库和 provider 缓存。不要清空花云缓存。隔离环境经 OpenClash 加载测试副本后，再读生成的 runtime，检查 GUI 是否覆盖 DNS、规则顺序、嗅探、UDP 443。仅经 API 热载原始 dist 不能证明插件最终行为。
4. 基线和实验版固定同一个可用台湾节点，记录实际节点，禁用测试环境自动覆盖候选文件的任务并在结束恢复。先确认测试设备 DNS 和网关确实经过 VM。分别查询内核 DNS 和客户端 DNS，清理测试端旧映射或用新会话；保留普通域名作为 Fake-IP 对照。检查连接记录中的 host、rule、rulePayload、chains、协议、上下行和错误。真实 IP 不等于直连，须防域名丢失后被 Apple IP 规则截走。

## 验收矩阵

| 目标 | 实验版预期 |
|---|---|
| guzzoni.apple.com 及子域、siri.apple.com、dejavu、sequoia、smoot、guzzoni 的 aaplimg 别名 | Real-IP 且 DIRECT |
| api-siri-prod.apple.com、issuer、ropes、app.apple.com 下的照片清理接口、gspe1-ssl.ls.apple.com | Real-IP，Siri AI → 台湾 |
| mask、mask-api、mask-h2 及 Apple、Cloudflare、Fastly、Akamai 的 apple-relay | Real-IP，Siri AI → 台湾 |
| push.apple.com | Real-IP，不强制改出口，复查 APNs |
| gateway.icloud.com、cp4.cloudflare.com | 保留 Siri AI，不在新增真实 IP 名单 |
| 其余 ls.apple.com、ml.cdn-apple.com、OpenAI | 分别检查通用规则、苹果服务、独立 AI 服务；不应被新增规则抢走 |

5. 对 guzzoni.apple.com、gateway.icloud.com、apple-relay.cloudflare.com、apple-relay.fastly-edge.com、ml.cdn-apple.com、gspe19-cn-ssl.ls.apple.com 重复上面的 12 轮。分开记录 TCP、TLS、HTTP 状态和超时；指定代理 delay 只测链路，不验证规则。另经实际透明入口验证命中，UDP 有去有回才有传输证据。不要开启 MitM。若失败，单独撤销 DNS 例外或直连规则，逐项定位。
6. 能操作测试设备时分别测中英文 Siri、Siri 调 ChatGPT、照片 FAST 与 AUTO/高质量；记录设备 IP、准确时间与日志，勿把本地成功当作 PCC 成功。无设备权限则标未验证。按 [验收文档](build-validation.md) 用经过 VM 的目标浏览器做 ipleak.net DNS 检查，记录安全 DNS、出口及解析器归属，不用代理机代替。
7. 完成后恢复原配置、选择和定时任务，核对实际运行文件、DNS 和正常联网，移除含私有数据的临时副本。报告基线与实验差异、失败阶段、未验证项和是否值得发布；未经用户明确同意仍不推 Gist。
