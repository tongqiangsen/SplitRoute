# 参与 SplitRoute

开始前请先阅读 [安全说明](SECURITY.md)。欢迎提交可复现的问题、文档改进和小范围代码变更。优先考虑可回滚性、兼容性和用户可见的行为。

## 本地开发

使用 Windows PowerShell 5.1。以下检查不需要管理员权限，不执行安装、监控或回滚入口。

```powershell
.\tests\Test.ps1
.\tools\Build.ps1
```

构建脚本检查运行文件清单、执行离线检查，并从明确的文件列表生成 ZIP 和 .sha256。默认输出至 dist。已有同名产物时使用新的空目录。写入前请先检查改动。

```powershell
git diff -- app Setup.ps1 Start.cmd
.\tools\Build.ps1 -Refresh -OutputDirectory .\dist\candidate
git diff -- SHA256.txt
```

保留 PowerShell 文件的 UTF-8 BOM 和批处理文件的 CRLF。请勿发布运行中的 ProgramData 目录。新增运行文件时同时更新打包白名单、安装校验和测试范围。

## 测试边界

- 新策略优先实现为 Policy.ps1 中的纯函数，并在 tests/Test.ps1 中加入回归用例。
- 不要在开发机上用同名模拟函数覆盖系统命令来测试写操作。Windows 模块自动加载可能改变解析结果。
- 端到端安装、任务注册、网卡切换和回滚测试应在可以丢弃的 Windows 环境中进行。记录系统版本、核心版本、网卡角色、验证结果和回滚结果，不上传真实节点或 IP。
- 合并前检查当前版本号、变更记录和校验值。CI 只构建候选产物，不自动发布。

## 下一步

优先积累 Windows 10 和 11 的实机测试结果，覆盖有线断开、家庭 Wi-Fi、USB 重连、休眠恢复和多地址节点。随后评估流量统计与 IPv6 方案。
