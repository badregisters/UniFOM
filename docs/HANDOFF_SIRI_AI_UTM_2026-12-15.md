# Siri AI / AppleFlow：回家在 UTM 继续验证

## 2026-12-15 晚间交接（以下方旧计划为历史记录）

**分流已同步，Siri AI 连续对话未通过。** 后续已获授权发布个人、共享和 SR。Mac 刚升级，Siri AI 资源下载中，不能算作已验收。不要为复测重置生产配置。

### 调整和证据

1. 初查服务状态未见对应故障，不能排除个别账户问题。隔离 UTM 使用 OpenWrt 25.12.6、alpha-oix-155438f 和旧节点快照，固定台湾 Edge 1，经 OpenClash 生成的运行配置做下方六端点对照。基线 60/72、实验 72/72 收到 HTTP 响应（含 4xx）。差异全部来自 gspe19-cn-ssl.ls.apple.com：基线 7 次 TLS EOF、5 次超时，回退后 3/3 失败，实验直连 12 次返回 403。仅证明传输层改善。UDP 443 两组均无响应，不能归因。测试机已停机。
2. 生产个人版出现 gspe1 TLS 失败。原域名经 gspe1-ssl.ls.apple.com.edgesuite.net 指向 a1366.dscapi6.akamai.net；单独解析别名时拿到 Fake IP，连接可落到香港。相同请求指定真实地址 3/3 返回 US 200，指定两级虚拟地址分别为 3/3 HK 200 和 3/3 TLS 失败。并非仅凭失败就能判定美国节点异常。
3. cde6b67 将两级别名加入真实 IP 例外，仅 Apple 专属 edgesuite 别名另加 Siri AI 分流，不代理整个 Akamai。验证用 GET https://gspe1-ssl.ls.apple.com/pep/gcc 而非 HEAD 根路径。实验美国 Edge 3 为 9/9 US 200，Edge 4 曾返回 NL 200。生产重载后一次超时，随后正常解析连续 12/12 US 200。地区探测成功不代表账户额度正常。
4. 个人版 Gist 与 UTM 订阅文件当时 SHA256 均为 d0cf9d8c0e76fc49d41fe2a886c54489ef3ba00657a6c11f3b3f16bbf02defa8。个人版 Mac 有线 Chrome 的 IPLeak 快照为香港 HKBN 3、16 个香港 Cloudflare 解析器，未观察到本地运营商 DNS；尝试以启动参数关闭安全 DNS，未独立确认，非完整验收。节点远端另有 HKT IPv6。

### 发布范围与复测

- OC 个人和共享共用 Mihomo 模板。共享 Gist 保留原订阅和引导直连规则，仅更新 DNS 与 Siri 分流，已逐字节回读。SR 源和发布文件以 always-real-ip 展开根域和子域。三版静态比对 24 条规则、21 项 DNS 例外一致。共享与 SR 尚未在目标设备验证分流或完成 IPLeak；按 [运行验收](build-validation.md) 分别补测。
- 基础 Siri 直连，模型下载走苹果服务，地区探测与指定中继走 Siri AI，不再代理整个 ls.apple.com。晚间三版默认改为美国、台湾、日本（美国区域自动测速，不锁单节点），生产此前手选美国、苹果服务全球直连。不要把手选状态当作默认值。
- 美区账户、美式英语、iCloud+ 2 TB 的 iPhone 27.3 能回答上海天气，追问仍报每日限额。修复后仍复现，不能证明是节点或实际用尽额度。待 Mac 下载完成及额度重置后，分别记录时间、设备 IP、首问和追问、提示原文、实际出口和地区码。先查服务状态；若仍失败，核对账户权益与设备差异，不扩大 CDN 代理范围。
- 共享旧版在本机 ~/UTM/SiriTesting/rollback-20261215-shared/before.yaml。个人版同级 rollback-20261215-2109/rollback.sh 的 gist 和 router 参数分开执行，仅回退别名修复；更早的 1932 备份才是实验前状态，线上与路由器快照不同。脚本仅做语法检查。回滚前核对当前版本和设备身份（UTM 与 R2S 共用 10.0.1.254），勿提交私有备份。

### iPhone 照片 Extend：同一张照片的网络对照

用户实测，均使用 UniFOM 个人版，未改 YAML：

| 接入网络 | 代理路径 | Extend |
| --- | --- | --- |
| 中国移动 CMCC 5G（断开 Wi-Fi） | Clash by Hako | 失败 |
| 家庭联通主 Wi-Fi | UTM OpenClash | 成功 |
| 家庭联通 Guest Wi-Fi（与主网隔离） | Clash by Hako | 成功 |

同一张照片在 Hako 下换用 Guest Wi-Fi 后成功，说明 Hako 与个人版组合可以完成扩图。优先排查蜂窝环境下的差异，但两次 Hako 的实际出口、DNS 和传输日志均未核对，不能据此认定是移动网络、IPv6 或资源下载限制。UTM 日志中 10.0.1.176 的 gateway.icloud.com 经 Siri AI 走花云美国实验性 IEPL 专线 1，仅说明该连接的路径，不能确认它就是扩图请求，也不能代表 Hako 出口。此结果与 Siri 连续追问每日限额分开验收。

**停在这里：Guest 成功后尚未切回 5G 复测。** 下次保持 Hako 设置不变，用同一照片原图和相同扩图操作先复测 5G，记录时间、错误原文和实际节点。若成功，不能单凭复测确认是缓存；若仍失败，固定同一出口对照 Guest 与 5G，核对照片蜂窝权限、低数据模式及两次连接日志。

## 原接手任务（历史，发布限制已被后续授权取代）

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
