# UTM Smart Group 对照记录

2026-12-12 20:03（北京时间），OpenWrt UTM `10.0.1.254`，Mihomo `alpha-oix-496813f`。

## 怎么测

- 在运行配置副本添加 `Smart-Compare`，使用 FlowerCloud、oixCloud；关闭 LightGBM 和训练数据采集。通过控制接口确认它与现有 `📡 自动测速` 的候选集合相同，都是 209 个节点。
- 两个临时入口都只监听路由器回环地址，分别指向 Smart 和原自动测速组，不把日常流量切到 Smart。
- 从路由器交替经两个入口访问 Google 204、YouTube robots.txt、GitHub robots.txt、Cloudflare trace，各 3 轮。记录 HTTP 状态、总耗时和 OpenClash 日志中的实际节点。

## 结果

| 项目 | Smart | 原自动测速 |
| --- | --- | --- |
| 成功请求 | 12/12 | 12/12 |
| 实际出口 | oix 香港 IXP 1，12/12 | oix 香港 IXP 1，12/12 |
| 总耗时中位数 | 约 201 ms | 约 153 ms |
| 同一对请求更快的次数 | 2/12 | 10/12 |

本轮没有观察到按目标分开选点，也没有观察到 Smart 的速度优势。请求短、次数少，且每对请求先跑 Smart，可能受顺序和连接预热影响。不能据此判断长期稳定性、切换、吞吐或应用可用性。浏览器的 ipleak.net 检测没有完成，DNS 验收未验证。

## 回滚

已重新加载原运行配置 `/etc/openclash/UniFOM.yaml`。控制接口确认 Smart 对照组已消失，路由器回环测试端口 18770、18771 均不再响应。AI 仍选美国节点，油管仍选影音节点，漏网之鱼仍选节点选择，自动测速仍是 URLTest。未修改原配置、订阅或 Gist。
