# SplitRoute 操作手册

[返回首页](../README.md)

## 先确认网卡

让 Windows 为 USB 共享网卡自动取得地址。普通有线和 USB 有时都叫“以太网”，请核对设备描述和编号。拔插设备会改变编号，不要照抄其他电脑的数值。

```powershell
Get-NetAdapter -Physical | Format-Table ifIndex, Name, InterfaceDescription, Status
Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Format-Table InterfaceAlias, NextHop, RouteMetric, InterfaceMetric
```

将下载的 ZIP 和同名 .sha256 放在同一目录，比较下列输出与校验文件中的首列。

```powershell
Get-FileHash .\SplitRoute-v2.0.0-beta.1-windows-x64.zip -Algorithm SHA256
```

确认来自可信来源并核对完整性后再解压。如未签名脚本被组织策略拦截，请联系管理员。不要永久降低系统执行策略。

## 安装和验证

先打开 v2rayN 的 TUN。解压后从包的根目录启动 Start.cmd，或在管理员 Windows PowerShell 中仅预览。

```powershell
.\Setup.ps1 -Preview
```

例如 USB 编号 6、没有有线、Wi-Fi 编号 12 时，依次填 6、0、12。预览不会安装。试运行中如首次验证失败，可输入 RETRY 再测，时限不会重置。切勿在试运行期间睡眠、重启或移除网卡。

- **默认出口**应为选中的有线或 Wi-Fi。网络配置中 TUN 可能另有更具体的路由。
- **国内实测出口**应为国内物理接口的本机 IPv4 地址。Google 的应用源地址应为 TUN 地址。节点连接快照应至少有一条，全部在 USB 接口上。
- **EasyTier** 为可选项。状态页只检查核心及常见 et_ 路由。另行访问一台已知对端才能确认端到端可达。
- **家庭网络**应连接 Wi-Fi，并在需要代理时插入 USB。只有 Wi-Fi 时，不能期望本工具将代理自动切到 Wi-Fi。

## 日常维护

后台每约 5 秒检查适配器与配置文件变化，每约 30 秒核对路由，约每分钟刷新节点解析。开机和登录会启动维护任务。v2rayN 和 EasyTier 沿用各自的启动设置。

| 症状 | 建议 |
| --- | --- |
| 节点未命中 USB | 检查 DHCP 网关和当前节点，等待一分钟，按 2，必要时按 3 |
| 有线在线但网站打不开 | 检查上游连通性，断开故障线路后验证 Wi-Fi |
| 只有一个站点测试失败 | 查看 DNS、TCP 或 TLS 阶段提示，检查服务本身及当前网络可达性 |
| 新 USB 设备或 v2rayN 更换目录 | 重新确认适配器身份和路径。自动修复不会猜测新设备角色 |
| 维护任务异常 | 在任务计划程序查看 SplitRouteUSB-Monitor 和本机 status.log。请勿公开完整日志 |

## 回滚与恢复

运行中的版本从菜单选择 4，确认备份校验成功后输入 RESTORE。维护任务会停止，恢复安装时选中的网卡参数，移除工具管理的路由及防火墙规则。会保留受限目录、备份和桌面入口供核对。不要随意删除网卡或重置整个防火墙。

试运行超时会启动一次性的 SplitRouteUSB-Guard。睡眠、任务服务不可用、网卡缺失和备份损坏都可能导致延迟或恢复失败。接回原设备后，必要时从管理员 Windows PowerShell 手动恢复。

```powershell
& "$env:ProgramData\SplitRouteUSB\Restore.ps1"
Get-NetRoute -DestinationPrefix '0.0.0.0/0'
Get-ScheduledTask -TaskName 'SplitRouteUSB-*' -ErrorAction SilentlyContinue
```

## 旧版与换机

内部沿用 SplitRouteUSB 目录和任务名，以检测旧安装。**旧版请按旧版说明恢复**，部分机器的旧版回滚会带回历史持久路由。不要用本版脚本覆盖旧版文件。若已经在使用旧版，日常无需重装。

新电脑请先恢复自己的 v2rayN 和 EasyTier 设置，确认驱动及网络正常，再按新机流程安装。每台设备独立备份。只在确认已恢复出口、旧任务与规则已移除的情况下，才把旧工具目录和快捷方式改名留存并尝试重新安装。
