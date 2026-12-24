# 安全与隐私 · Security

## 安装影响

SplitRoute 使用管理员权限配置 IPv4 网络。安装文件、设备映射和备份位于 `%ProgramData%\SplitRouteUSB`，请保持目录仅允许管理员与 SYSTEM 写入。

- SplitRouteUSB-Monitor 以 SYSTEM 身份在开机、登录时运行。它读取当前 v2rayN 出站配置以识别节点，并维护 IPv4 主机路由。请仅使用受信任的本地 v2rayN 目录，限制其他用户对该目录和配置的写权限。
- SplitRouteUSB-Guard 仅用于试运行超时恢复。安装前请准备本机登录方式和原网卡。脚本会修改选中网卡的接口跃点及 USB 默认路由设置。
- SplitRouteUSB-Node 阻止已识别节点 IP 在选中的有线和无线接口出站。规则按 IP 生效，会影响共享该 IP 的其他应用。动态 DNS、额外出口、IPv6、开机及切换瞬间可能影响覆盖范围。
- 状态检查可产生节点 DNS 查询。安装验证、菜单 2 和修复复测会连接 www.baidu.com 与 www.google.com 的 443 端口。工具不收集使用统计。
- 本机备份、日志、路由、IP 地址、网卡标识和代理配置可能泄露网络结构。请勿将运行目录、订阅链接或未脱敏截图上传到仓库。

## 报告问题

一般故障请使用脱敏的问题模板。若涉及安全漏洞，请优先使用仓库 Security 页的私密漏洞报告入口（若已启用）。若无入口，只在公开渠道请求维护者提供私密联系方式，不要公开敏感细节。

## English

Setup changes Windows IPv4 routes and interface metrics, installs a SYSTEM monitor, a temporary rollback task and an outbound firewall rule. Only run a reviewed build on a trusted machine. Protect the v2rayN directory and local backup. The endpoint rule is IP-based and does not cover IPv6 or every transition. Diagnostics contact Baidu and Google over HTTPS.

Use private vulnerability reporting if enabled. Otherwise request a private contact without posting exploit details, subscriptions, network addresses or full logs in public.
