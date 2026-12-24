# SplitRoute

**让日常上网走有线或 Wi-Fi，让 v2rayN 通过指定的 USB 网卡连接代理节点。**

Windows x64 · IPv4 · Windows PowerShell 5.1 · **2.0.0-beta.1**

[English](README_EN.md) · [安装、验证和回滚](docs/operations.md) · [更新记录](CHANGELOG.md) · [安全与隐私](SECURITY.md)

如果你用手机 USB 共享网络连接代理，同时希望网页、更新和下载尽量使用宽带，SplitRoute 可以帮你维护两条出口。v2rayN 决定哪些请求直连，SplitRoute 管理 Windows 到代理节点的 IPv4 路由。你可以保留 EasyTier 组网。

```mermaid
flowchart LR
    Apps["浏览器与应用"] --> Tun["v2rayN · TUN"]
    Tun -->|直连| Direct["Windows 默认出口"]
    Direct -->|优先| LAN["有线"]
    Direct -->|有线断开| WiFi["Wi-Fi"]
    Tun -->|代理| Core["Xray"]
    Core -->|节点 IPv4 主机路由| USB["USB 网卡"]
    USB --> Node["代理节点"]
    Apps -.既有组网路由.-> ET["EasyTier"]
```

## 适合哪些电脑

| 需要 | 当前支持范围 |
| --- | --- |
| 系统 | 64 位 Windows，Windows PowerShell 5.1，管理员权限，Windows 防火墙开启 |
| 国内出口 | 有线、Wi-Fi 或两者兼有，至少一张已联网 |
| USB 出口 | DHCP 分配的 IPv4 地址和默认网关。不要选到普通有线网卡 |
| 代理 | 自行安装 v2rayN，使用 Xray 和 sing-box 前置，开启名为 `singbox_tun` 的 TUN |
| 节点 | 能从本地 `binConfigs/config.json` 的 `proxy` 出站读取地址，可观测到 IPv4 TCP 连接 |

USB 已有 IPv6 默认路由时，首次安装会停止。纯 IPv6、纯 UDP、非标准核心和多 VPN 环境暂未适配。软件不提供订阅、节点或代理核心。

## 第一次使用

1. 准备好两条线路。在 v2rayN 中设置国内直连、海外代理，确认开启 TUN 后可以正常使用。先保存工作，避免通过依赖这条线路的远程桌面安装。
2. 下载对应版本的 Windows x64 ZIP，对照发布的 SHA-256 校验值，完整解压。请先阅读 [权限和网络影响](SECURITY.md)。
3. 右键 **Start.cmd**，选择 **以管理员身份运行**。按顺序输入 USB、有线、Wi-Fi 网卡的编号。没有的国内网卡填 `0`。这一阶段只显示预览。
4. 确认网卡角色后输入 `INSTALL`。程序先备份新机网卡参数，再试运行。可能短时断网。保持电脑唤醒。
5. 核对国内实测出口、USB 节点连接和 TUN 入口。通过后，在屏幕显示的 **10 分钟期限内** 输入 `KEEP`。回车取消，超时会尝试自动回滚。

已有旧版“网络分流助手”时，安装程序会停止覆盖。请先看 [旧版与换机说明](docs/operations.md#旧版与换机)。

## 日常操作

双击桌面 **SplitRoute**。首次打开只读取状态，解析节点时可能产生 DNS 请求。

| 按键 | 功能 | 何时使用 |
| --- | --- | --- |
| 1 | 刷新状态 | 查看后台任务、路由及防火墙规则 |
| 2 | 实测出口 | 换网或换节点后等待约一分钟再检查 |
| 3 | 修复分流 | 网卡仍是原设备，但配置异常。输入 Y 刷新优先级与维护任务 |
| 4 | 撤销分流 | 输入 RESTORE 后移除维护任务，恢复本机安装前的网卡设置 |
| 0 | 关闭窗口 | 后台任务继续运行 |

## 边界

- USB 不承担常规 IPv4 默认出口。Windows 主机路由按目的 IP 生效，访问与节点共用 IP 的其他服务也可能走 USB。
- 有线切换看链路和路由。上游断网但网线仍连接时，可能需要主动断开失效线路。
- 后台跟踪已识别的节点地址。DNS 变化、切换节点及启动期间可能存在短暂间隔，不保证所有流量绝对隔离。
- IPv6 路由不在管理范围。实测只反映采样时的 HTTPS 和 TCP 连接，无法代替对每个应用的独立检查。
- 这是早期测试版。请在可通过本机控制台恢复网络的环境试用。尚未完成跨实体电脑的完整安装验证。

采用 [MIT 许可证](LICENSE)。欢迎通过 [贡献指南](CONTRIBUTING.md) 提交脱敏的复现步骤或改进建议。
