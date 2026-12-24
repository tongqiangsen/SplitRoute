[CmdletBinding()]
param([switch]$Preview,[int]$UsbIndex=-1,[int]$LanIndex=-1,[int]$WifiIndex=-1)
$ErrorActionPreference='Stop'
$ps5="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
if($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess){throw '请使用 64 位 Windows PowerShell 5.1，或从 Start.cmd 运行。'}
if(!([Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw '请右键 Start.cmd，选择以管理员身份运行。'}
$src=Join-Path $PSScriptRoot 'app'
$names=@('Policy.ps1','Common.ps1','Monitor.ps1','Network.ps1','Restore.ps1')
foreach($file in $names){
 $scriptFile=Join-Path $src $file
 $hashLine=Get-Content -LiteralPath "$PSScriptRoot\SHA256.txt" | Where-Object {$_.EndsWith('  app/'+$file)}
 if(!$hashLine -or (Get-FileHash -LiteralPath $scriptFile).Hash -ne ($hashLine -split ' ')[0]){throw "包内文件校验失败 $file"}
}
. "$src\Common.ps1"
function Select-Card([string]$name,[int]$idx,[bool]$optional){
 $hint=if($optional){'，没有填 0'}else{''}
 if($idx -lt 0){
  $s=Read-Host "请输入 $name 的编号$hint，直接回车取消"
  if($s -notmatch '^\d+$'){throw '已取消，未写入设置。'}
  $idx=[int]$s
 }
 if($optional -and !$idx){return}
 $nic=$physical | Where-Object ifIndex -eq $idx
 if(!$nic){throw "$name 编号不在物理网卡列表内。"}
 if([Management.Automation.WildcardPattern]::ContainsWildcardCharacters($nic.Name)){throw '网卡名称含通配符，无法准确限定防火墙接口。'}
 return $nic
}
function Read-Snapshot($card){
 $i=Get-NetIPInterface -InterfaceIndex $card.ifIndex -AddressFamily IPv4
 if(!$i){throw "网卡 $($card.Name) 未启用 IPv4。"}
 [pscustomobject]@{Guid=[string]$card.InterfaceGuid;Alias=$card.Name;Auto=[string]$i.AutomaticMetric;Metric=[int]$i.InterfaceMetric;Ignore=[string]$i.IgnoreDefaultRoutes;Dhcp=[string]$i.Dhcp}
}
function Register-LocalTask($label,$file,$triggers,[bool]$watch){
 $arg=(Get-TaskCommand $file)
 if(!$watch){$arg+=' -Automatic'}
 $action=New-ScheduledTaskAction -Execute $ps5 -Argument $arg -WorkingDirectory $root
 $opts=@{AllowStartIfOnBatteries=$true;DontStopIfGoingOnBatteries=$true;StartWhenAvailable=$true;MultipleInstances='IgnoreNew'}
 if($watch){$opts.RestartCount=4;$opts.RestartInterval=New-TimeSpan -Minutes 1;$opts.ExecutionTimeLimit=[timespan]::Zero}
 Register-ScheduledTask -TaskName $label -Action $action -Trigger $triggers -Settings (New-ScheduledTaskSettingsSet @opts) -User 'SYSTEM' -RunLevel Highest | Out-Null
}
Write-Host 'SplitRoute 2.0.0-beta.1  |  新系统部署与预检    IPv4' -ForegroundColor Cyan
Write-Host '先选网卡。看到预览后，只有输入 INSTALL 才会更改系统。'
$physical=@(Get-NetAdapter -Physical | Where-Object {!$_.Virtual -and $_.Status -ne 'Disabled'} | Sort-Object ifIndex)
$physical | Format-Table @{N='编号';E={$_.ifIndex}},Name,InterfaceDescription,Status -AutoSize | Out-Host
$usb=Select-Card 'USB 代理专用网卡（通常含 RNDIS 或 USB）' $UsbIndex $false
$lan=Select-Card '国内有线网卡' $LanIndex $true
$wifi=Select-Card '国内 Wi-Fi 网卡' $WifiIndex $true
$cards=@($usb,$lan,$wifi | Where-Object {$_})
if(!$lan -and !$wifi){throw '至少要有一张国内网卡。'}
if(@($cards.ifIndex | Sort-Object -Unique).Count -ne $cards.Count){throw '同一张网卡无法同时承担两个角色。'}
if($usb.PhysicalMediaType -match '802\.11' -or $lan.PhysicalMediaType -match '802\.11' -or ($wifi -and $wifi.PhysicalMediaType -eq '802.3')){throw '有线与无线网卡类型可能选反了，请核对。'}
$domestic=@($lan,$wifi | Where-Object {$_})
$before=@($cards | ForEach-Object {Read-Snapshot $_})
$usbGuid=[string]$usb.InterfaceGuid
$gw=Get-UsbGateway
if($usb.Status -ne 'Up' -or !$gw -or !(Get-AdapterAddresses $usb) -or $before[0].Dhcp -ne 'Enabled'){throw '请连接自动获得 IPv4 和网关的 USB 网卡，当前只支持 DHCP。'}
$defaults=@(Get-RouteDefaults)
$usbDef=@($defaults | Where-Object ifIndex -eq $usb.ifIndex)
if($usbDef.Count -gt 1 -or ($usbDef.Count -and $usbDef[0].NextHop -ne $gw)){throw 'USB 默认网关与 DHCP 不一致，停止安装。'}
$direct=Get-DirectPreference $lan $wifi $defaults
if(!$direct){throw '请先让有线或 Wi-Fi 获得国内默认网关。'}
if($lan -and $lan.Status -eq 'Up' -and $direct.ifIndex -ne $lan.ifIndex){throw '有线已连但没有默认网关，请检查有线或把它留空。'}
if(!(Get-AdapterAddresses $direct)){throw '国内网卡还没有可用的 IPv4 地址。'}
$other=$defaults | Where-Object {$_.ifIndex -notin $cards.ifIndex -and $_.ifIndex -in $physical.ifIndex}
if($other){throw '还有其他物理默认出口。请先核对并断开未参与分流的线路。'}
$gui=@(Get-Process -Name v2rayN -ErrorAction SilentlyContinue)
if($gui.Count -ne 1 -or !$gui[0].Path){throw '请先运行一个 v2rayN 实例。'}
$d=Split-Path -Parent $gui[0].Path
if($d -notmatch '^[a-zA-Z]:\\' -or !(Test-Path -LiteralPath "$d\binConfigs\config.json")){throw '须使用本地 v2rayN，程序目录需含 binConfigs\config.json。'}
$tun=Get-NetAdapter -Name 'singbox_tun' -ErrorAction SilentlyContinue
if($tun.Status -ne 'Up' -or !(Get-Process xray -ErrorAction SilentlyContinue) -or !(Get-Process sing-box -ErrorAction SilentlyContinue)){throw '当前方案依赖正在运行的 Xray、sing-box 和 singbox_tun，请先开启兼容的 TUN 模式。'}
try{$ips=@(Get-NodeIPs (Get-NodeName))}catch{throw '未能读取代理出站的有效公网 IPv4 地址。请检查当前节点和 DNS。'}
$fwNames=@(Get-NetFirewallProfile | Where-Object {$_.Enabled -ne 'True'})
$hasV6=@(Get-NetRoute -DestinationPrefix '::/0' -ErrorAction SilentlyContinue)
$shortcut=Join-Path ([Environment]::GetFolderPath('Desktop')) 'SplitRoute.lnk'
$legacy=Join-Path ([Environment]::GetFolderPath('Desktop')) '网络分流助手.lnk'
$existing=(Test-Path -LiteralPath $legacy) -or (Test-Path -LiteralPath $root) -or (Test-Path -LiteralPath $shortcut) -or (Get-ScheduledTask -TaskName 'SplitRouteUSB-*' -ErrorAction SilentlyContinue) -or (Get-NetFirewallRule -Name 'SplitRouteUSB-Node' -ErrorAction SilentlyContinue)
$lanCost=if($lan -and $lan.ifIndex -in $defaults.ifIndex){[int]($defaults | Where-Object ifIndex -eq $lan.ifIndex | Select-Object -First 1).RouteMetric}else{256}
$wifiMetric=if($wifi){Get-WifiMetric $lanCost}else{350}
Write-Host '即将采用的设置' -ForegroundColor Cyan
Write-Host "  国内有线  $($lan.Name)    Wi-Fi  $($wifi.Name)    当前优先  $($direct.Name)"
Write-Host "  USB 专用  $($usb.Name)    节点 IPv4 数量  $($ips.Count)"
Write-Host "  应用目录  $d"
Write-Host "  本机安装及备份目录  $root"
Write-Host '  新建登录及开机维护任务、当前节点防误连规则、桌面入口。USB 不再提供普通 IPv4 默认出口。'
Write-Host '  保留原有 DNS、TUN、EasyTier 和应用启动方式。只管理选中的 IPv4 接口。'
if($hasV6.Count){Write-Warning '本机存在 IPv6 默认出口，IPv6 不受本工具管理。'}
if($existing){Write-Warning '检测到现有安装、任务、规则或同名桌面入口。禁止覆盖，本次仅预览。'}
if($Preview -or $existing){Write-Host '预览结束，系统设置未变。';return}
if($hasV6 | Where-Object ifIndex -eq $usb.ifIndex){throw 'USB 已有 IPv6 默认路由，当前 IPv4 版不能保证 USB 专用，停止安装。'}
if($fwNames.Count){throw 'Windows 防火墙部分配置未开启，无法保证节点出站限制。'}
if($usbDef.Count -ne 1){throw '新机初次安装应有一条 USB 默认路由，便于备份和恢复。'}
if(Get-NetRoute -PolicyStore PersistentStore -InterfaceIndex $usb.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue){throw '已有 USB 持久默认路由，需先人工核对。'}
foreach($ip in $ips){
 $manual=Get-NetRoute -DestinationPrefix "$ip/32" -ErrorAction SilentlyContinue | Where-Object {$_.ifIndex -in $physical.ifIndex}
 if($manual){throw '当前节点已有手工物理主机路由，避免覆盖，停止安装。'}
}
$plan=[ordered]@{Version=2;Dir=$d;USB=$usbGuid;LAN=[string]$lan.InterfaceGuid;Wifi=[string]$wifi.InterfaceGuid;WifiMetric=$wifiMetric;HadDefault=$true;GatewayMetric=[int]$usbDef[0].RouteMetric;EasyTier=[bool](Get-Process easytier-core -ErrorAction SilentlyContinue)}
Write-Host '请在电脑旁操作，切换可能短时断网。10 分钟内未确认保留将尝试自动恢复。'
if((Read-Host '确认输入 INSTALL，其他输入取消') -cne 'INSTALL'){Write-Host '已取消，系统设置未变。';return}

if(Test-Path -LiteralPath $root){throw '目标目录已存在，已停止。'}
$acl=New-Object System.Security.AccessControl.DirectorySecurity
$acl.SetAccessRuleProtection($true,$false)
foreach($sid in 'S-1-5-32-544','S-1-5-18'){
 $id=[Security.Principal.SecurityIdentifier]::new($sid)
 $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($id,'FullControl','ContainerInherit, ObjectInherit','None','Allow'))
}
[IO.Directory]::CreateDirectory($root,$acl) | Out-Null
if((Get-Item -LiteralPath $root).Attributes -band [IO.FileAttributes]::ReparsePoint){throw '安装目录不可以是重解析点。'}
foreach($file in $names){
 Copy-Item -LiteralPath "$src\$file" -Destination "$root\$file"
 $line=Get-Content -LiteralPath "$PSScriptRoot\SHA256.txt" | Where-Object {$_.EndsWith('  app/'+$file)}
 if((Get-FileHash -LiteralPath "$root\$file").Hash -ne ($line -split ' ')[0]){throw '复制后校验失败。'}
}
$plan | ConvertTo-Json | Set-Content "$root\machine.json" -Encoding UTF8
New-Item -ItemType Directory -Path "$root\before" | Out-Null
$before | Export-Clixml "$root\before\interfaces.xml"
$defaults | Export-Clixml "$root\before\defaults.xml"
Get-NetRoute -AddressFamily IPv4 | Where-Object ifIndex -in $cards.ifIndex | Export-Clixml "$root\before\routes.xml"
Get-NetIPAddress -AddressFamily IPv4 | Where-Object ifIndex -in $cards.ifIndex | Export-Clixml "$root\before\addresses.xml"
Get-ChildItem -LiteralPath "$root\before" -File | Get-FileHash | Export-Clixml "$root\before.sha256.xml"
Test-Backup
$deadline=(Get-Date).AddMinutes(10)
$guardName='SplitRouteUSB-Guard'
$watchName='SplitRouteUSB-Monitor'
$armed=$false
try{
 Register-LocalTask $guardName 'Restore.ps1' (New-ScheduledTaskTrigger -Once -At $deadline) $false
 Set-Content "$root\pending" 'pilot'
 $armed=$true
 $guard=Get-ScheduledTask -TaskPath '\' -TaskName $guardName
 if($guard.State -ne 'Ready' -or !(Test-SplitTask $guard 'Restore.ps1')){throw '自动恢复任务未就绪。'}
 if($lan){Set-NetIPInterface -InterfaceIndex $lan.ifIndex -AddressFamily IPv4 -InterfaceMetric 10}
 if($wifi){Set-NetIPInterface -InterfaceIndex $wifi.ifIndex -AddressFamily IPv4 -InterfaceMetric $wifiMetric}
 & $ps5 -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "$root\Monitor.ps1" -Once
 if($LASTEXITCODE){throw '专用路由配置失败。'}
 Register-LocalTask $watchName 'Monitor.ps1' @((New-ScheduledTaskTrigger -AtStartup),(New-ScheduledTaskTrigger -AtLogOn)) $true
 if(!(Test-SplitTask (Get-ScheduledTask -TaskPath '\' -TaskName $watchName) 'Monitor.ps1')){throw '维护任务身份校验失败。'}
 Start-ScheduledTask -TaskPath '\' -TaskName $watchName
 Write-Host '正在等待新路由生效…'
 Start-Sleep -Seconds 8
 do{
  & $ps5 -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "$root\Network.ps1" -Mode Test
  $testResult=$LASTEXITCODE
  if((Get-Date) -gt $deadline.AddSeconds(-20) -or !(Test-Path "$root\pending")){throw '试运行时间已到。'}
  if($testResult -eq 0){break}
  if((Read-Host '未通过全部出口检查。输入 RETRY 复测，回车立即恢复') -cne 'RETRY'){throw '验证未通过。'}
 }while($true)
 if((Read-Host ('验证通过，请于 '+$deadline.ToString('HH:mm:ss')+' 前输入 KEEP 保留，回车还原')) -cne 'KEEP'){throw '取消保留。'}
 if((Get-Date) -ge $deadline.AddSeconds(-5) -or !(Test-Path "$root\pending")){throw '已到自动恢复时间。'}
 [IO.File]::Move("$root\pending","$root\committed")
 $armed=$false
 $guard=Get-ScheduledTask -TaskPath '\' -TaskName $guardName -ErrorAction SilentlyContinue
 if(Test-SplitTask $guard 'Restore.ps1'){Unregister-ScheduledTask -TaskPath '\' -TaskName $guardName -Confirm:$false -ErrorAction SilentlyContinue}
 Write-Status 'Committed'
}catch{
 $why=$_.Exception.Message
 if($armed -and (Test-Path "$root\pending")){
  Write-Warning '尝试恢复安装前的网络设置…'
  & $ps5 -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "$root\Restore.ps1" -Automatic
  if($LASTEXITCODE){throw "恢复未完成，请核对 $root\status.log 并运行 Restore.ps1。"}
 }
 throw $why
}
try{
 $ws=New-Object -ComObject WScript.Shell
 $lnk=$ws.CreateShortcut($shortcut)
 $lnk.TargetPath=$ps5
 $lnk.WorkingDirectory="$env:SystemRoot\System32"
 $lnk.Arguments='-NoProfile -ExecutionPolicy RemoteSigned -File "'+$root+'\Network.ps1"'
 $lnk.IconLocation="$env:SystemRoot\System32\netshell.dll,0"
 $lnk.Description='SplitRoute · 查看状态、实测出口、修复或回滚'
 $lnk.Save()
 $bytes=[IO.File]::ReadAllBytes($shortcut)
 $bytes[0x15]=$bytes[0x15] -bor 0x20
 [IO.File]::WriteAllBytes($shortcut,$bytes)
 Write-Host '已保留配置。以后双击桌面“SplitRoute”。' -ForegroundColor Green
}catch{Write-Warning "网络设置已保留。桌面快捷方式创建失败，请以管理员身份运行 $root\Network.ps1。"}
