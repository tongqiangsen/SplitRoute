[CmdletBinding(SupportsShouldProcess)]
param([ValidateSet('Menu','Status','Test','Repair','Restore')][string]$Mode='Menu')
$ErrorActionPreference='Stop'
$jobName='SplitRouteUSB-Monitor'
$appRoot=Join-Path $env:ProgramData 'SplitRouteUSB'
$ps5="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
if(!([Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){
 if($Mode -ne 'Menu'){throw '请使用管理员 PowerShell。'}
 Start-Process -FilePath $ps5 -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy RemoteSigned -File "'+$appRoot+'\Network.ps1"')
 return
}
. "$PSScriptRoot\Common.ps1"
Read-Settings
function Show-Check([bool]$ok,[string]$label,[string]$detail){
 if(!$ok -and $label -ne 'EasyTier'){$script:failed=$true}
 if($ok){Write-Host "  [通过] $label  $detail" -ForegroundColor Green}
 else{Write-Host "  [注意] $label  $detail" -ForegroundColor Yellow}
}
function Get-IPv4List($adapter){
 if($adapter -and $adapter.Status -eq 'Up'){
  Get-NetIPAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -AddressState Preferred -ErrorAction SilentlyContinue | ForEach-Object {$_.IPAddress}
 }
}
function Read-State {
 Read-Adapters
 $script:task=Get-ScheduledTask -TaskPath '\' -TaskName $jobName -ErrorAction SilentlyContinue
 $script:expected=if($lan.Status -eq 'Up'){$lan}elseif($wifi.Status -eq 'Up'){$wifi}else{$null}
 $script:dom=@(Get-IPv4List $expected)
 $script:ext=@(Get-IPv4List $usb)
 $script:def=@(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object {$_.RouteMetric+$_.InterfaceMetric})
 $script:ips=@()
 try{$script:ips=@(Get-NodeIPs (Get-NodeName))}catch{}
 $script:tun=Get-NetAdapter -Name 'singbox_tun' -ErrorAction SilentlyContinue
 $eas=@(Get-NetAdapter | Where-Object {$_.Name -like 'et_*' -and $_.Status -eq 'Up'})
 $script:et=@(Get-NetRoute -AddressFamily IPv4 | Where-Object {$_.ifIndex -in $eas.ifIndex -and $_.DestinationPrefix -notmatch '/32$|^224\.'})
 $script:running=@(Get-Process -Name v2rayN,xray,sing-box,easytier-core -ErrorAction SilentlyContinue)
}
function Show-Network {
 Read-State
 Write-Host ('  SplitRoute 2.0.0-beta.1    '+(Get-Date -Format 'MM-dd HH:mm:ss')) -ForegroundColor Cyan
 $auto=@($task.Triggers | Where-Object Enabled | ForEach-Object {$_.CimClass.CimClassName})
 $ready=((Test-SplitTask $task 'Monitor.ps1') -and $task.State -eq 'Running' -and 'MSFT_TaskBootTrigger' -in $auto -and 'MSFT_TaskLogonTrigger' -in $auto)
 Show-Check $ready '后台任务' $(if($ready){'运行中，开机和登录时启动'}else{'未运行或启动条件不完整'})
 $actual=if($def.Count){$def[0].InterfaceAlias}else{'无默认出口'}
 Show-Check ($dom.Count -gt 0 -and $def.Count -gt 0 -and $def[0].ifIndex -eq $expected.ifIndex) '国内默认出口' "$actual    有线优先，Wi-Fi 备用"
 Show-Check ($ext.Count -gt 0 -and $usb.ifIndex -notin $def.ifIndex) 'USB 专用' $(if(!$ext.Count){'网卡未就绪'}elseif($usb.ifIndex -in $def.ifIndex){'出现普通默认路由'}else{'已连接，无普通默认路由'})
 $matched=0
 if($ext.Count){
  $gw=Get-UsbGateway
  foreach($ip in $ips){
   $nr=Find-NetRoute -RemoteIPAddress $ip -ErrorAction SilentlyContinue | Where-Object DestinationPrefix
   if($nr.ifIndex -eq $usb.ifIndex -and $nr.NextHop -eq $gw -and $nr.DestinationPrefix -eq "$ip/32"){$matched++}
  }
 }
 Show-Check ($ips.Count -gt 0 -and $matched -eq $ips.Count) '代理节点' $(if(!$ips.Count){'无法识别当前节点或解析 IPv4'}else{"$matched / $($ips.Count) 个地址命中 USB 路由"})
 $fw=Get-NetFirewallRule -Name 'SplitRouteUSB-Node' -PolicyStore ActiveStore -ErrorAction SilentlyContinue
 $covered=$false
 if($fw -and $fw.DisplayName -eq $ruleLabel -and $fw.Enabled -eq 'True' -and $fw.Action -eq 'Block' -and $fw.Direction -eq 'Outbound'){
  $addresses=@(($fw | Get-NetFirewallAddressFilter).RemoteAddress)
  $faces=@(($fw | Get-NetFirewallInterfaceFilter).InterfaceAlias)
  $covered=($ips.Count -gt 0 -and !($ips | Where-Object {$_ -notin $addresses}) -and (!$wifiGuid -or $wifi.Name -in $faces) -and (!$lanGuid -or $lan.Name -in $faces))
 }
 Show-Check $covered '防误连规则' $(if($covered){'当前节点已限制有线及 Wi-Fi 出站'}else{'请核对规则和节点地址'})
 $t=($tun.Status -eq 'Up' -and 'sing-box' -in $running.Name -and 'xray' -in $running.Name -and 'v2rayN' -in $running.Name)
 Show-Check $t 'v2rayN / TUN' $(if($t){'核心和虚拟网卡在线'}else{'请检查 v2rayN 是否已启动并开启 TUN'})
 $e=($et.Count -gt 0 -and 'easytier-core' -in $running.Name)
 if($settings.EasyTier -or 'easytier-core' -in $running.Name){Show-Check $e 'EasyTier' $(if($e){'组网进程和路由在位，未探测对端'}else{'请检查组网进程和路由'})}
 if(Get-NetRoute -DestinationPrefix '::/0' -ErrorAction SilentlyContinue){Write-Host '  [提示] 存在 IPv6 默认路由。本工具只管理 IPv4，IPv6 未验证。' -ForegroundColor Yellow}
}

function Test-Paths {
 Show-Network
 Write-Host '  正在验证百度和 Google 的实际连接…' -ForegroundColor Cyan
 $held=@()
 try{
  foreach($site in 'www.baidu.com','www.google.com'){
   $client=$null
   try{
    $stage='域名解析'
    $lookup=[Net.Dns]::GetHostAddressesAsync($site)
    if(!$lookup.Wait(5000)){throw 'DNS timeout'}
    $target=$lookup.Result | Where-Object AddressFamily -eq InterNetwork | Select-Object -First 1
    if(!$target){throw 'DNS'}
    $stage='TCP 连接'
    $client=[Net.Sockets.TcpClient]::new([Net.Sockets.AddressFamily]::InterNetwork)
    $client.SendTimeout=8500
    $client.ReceiveTimeout=8500
    $client.Connect([Net.IPAddress]::Parse($target.IPAddressToString),443)
    $stage='TLS 握手'
    $ssl=[Net.Security.SslStream]::new($client.GetStream(),$false)
    $ssl.AuthenticateAsClient($site)
    $held+=[pscustomobject]@{Site=$site;IP=$target.IPAddressToString;Client=$client;Ssl=$ssl;Local=$client.Client.LocalEndPoint.Address.IPAddressToString}
    Show-Check $true $site 'HTTPS 握手成功'
   }catch{if($client){$client.Dispose()};Show-Check $false $site "$stage 失败，稍后重测"}
  }
  $cores=@($running | Where-Object Name -in 'sing-box','xray')
  $tcp=@(Get-NetTCPConnection -State Established -ErrorAction SilentlyContinue | Where-Object {$_.OwningProcess -in $cores.Id})
  $cn=$held | Where-Object Site -eq 'www.baidu.com'
  $cnOut=@($tcp | Where-Object {$_.RemoteAddress -eq $cn.IP -and $_.RemotePort -eq 443} | Select-Object -ExpandProperty LocalAddress -Unique)
  if($cn -and $cn.Local -in $dom){$cnOut=@($cn.Local)}
  Show-Check ($cn -and $cnOut.Count -gt 0 -and !($cnOut | Where-Object {$_ -notin $dom})) '国内实测出口' $(if($cnOut.Count){$cnOut -join ', '}else{'未观察到对应的物理连接'})
  $nodeConn=@($tcp | Where-Object {$_.RemoteAddress -in $ips})
  $count=@($nodeConn | Where-Object {$_.LocalAddress -in $ext}).Count
  Show-Check ($count -gt 0 -and $count -eq $nodeConn.Count) '节点连接快照' "共 $($nodeConn.Count) 条到节点 IP 的连接，其中 $count 条走 USB"
  $foreign=$held | Where-Object Site -eq 'www.google.com'
  if($foreign){Show-Check ($foreign.Local -in @(Get-IPv4List $tun)) 'Google 入口' "应用源地址 $($foreign.Local)"}
 }finally{foreach($p in $held){$p.Ssl.Dispose();$p.Client.Dispose()}}
}
function Repair-Network {
 Read-State
 if(!$task -or $task.State -eq 'Disabled' -or (Test-Path "$root\paused")){throw '维护任务缺失、被禁用或已经回滚。请先检查原配置。'}
 if(!(Test-SplitTask $task 'Monitor.ps1')){throw '任务内容已变化，已停止自动修复。'}
 if(!$ips.Count -or !$ext.Count -or !$dom.Count){throw '请先确认国内网络、USB 网卡和节点均可用。'}
 if($PSCmdlet.ShouldProcess('SplitRouteUSB','重新应用网卡优先级并刷新维护任务')){
  if($task.State -eq 'Running'){Stop-ScheduledTask -TaskPath '\' -TaskName $jobName;Start-Sleep -Seconds 1}
  try{
   foreach($item in @(@($lan,10),@($wifi,[int]$settings.WifiMetric))){
    if($item[0]){
     $i=Get-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $item[0].ifIndex
     if($i.InterfaceMetric -ne $item[1] -or $i.AutomaticMetric -ne 'Disabled'){Set-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $i.ifIndex -InterfaceMetric $item[1]}
    }
   }
  }finally{Start-ScheduledTask -TaskPath '\' -TaskName $jobName}
  Start-Sleep -Seconds 8
  Test-Paths
 }
}
function Get-SavedHash([string]$filePath){
 $stream=[IO.File]::OpenRead($filePath)
 $hash=[Security.Cryptography.SHA256]::Create()
 try{return [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','')}
 finally{$stream.Dispose();$hash.Dispose()}
}
function Restore-Network {
 if(Test-Path "$root\pending"){throw '正在试运行，请回到安装窗口完成或取消。'}
 $manifest=Import-Clixml "$root\before.sha256.xml"
 if(!$manifest -or (Test-Path "$root\paused")){throw '缺少备份清单或已回滚。'}
 foreach($file in $manifest){if((Get-SavedHash $file.Path) -ne $file.Hash){throw '备份校验未通过，已停止。'}}
 Write-Host "已核验 $($manifest.Count) 项路由和配置备份。"
 if($PSCmdlet.ShouldProcess('SplitRouteUSB','移除自动维护并恢复调整前的路由')){
  Write-Host '回滚会停用自动维护，恢复本机安装前的网卡优先级和 USB 默认出口设置。可能断网。' -ForegroundColor Yellow
  if((Read-Host '确认回滚请输入 RESTORE，其余输入取消') -ceq 'RESTORE'){
   & "$root\Restore.ps1" -FromMenu
   Write-Host '已执行回滚，原备份仍在。请检查默认路由。'
   Get-RouteDefaults | Format-Table InterfaceAlias,NextHop,RouteMetric,InterfaceMetric
  }else{Write-Host '已取消。'}
 }
}
if($Mode -ne 'Menu'){
 $script:failed=$false
 switch($Mode){'Status'{Show-Network};'Test'{Test-Paths};'Repair'{Repair-Network};'Restore'{Restore-Network}}
 if($script:failed){exit 2}
 return
}
try{Show-Network}catch{Write-Host $_.Exception.Message -ForegroundColor Yellow}
while($true){
 Write-Host '  1  刷新状态     2  实测出口     3  修复分流     4  回滚原配置     0  退出' -ForegroundColor Cyan
 $choice=Read-Host '  请选择，直接回车退出'
 if(!$choice -or $choice -eq '0'){break}
 try{
  switch($choice){
   '1'{Show-Network}
   '2'{Test-Paths}
   '3'{if((Read-Host '将重新应用优先级并重启维护任务。输入 Y 继续') -eq 'Y'){Repair-Network}}
   '4'{Restore-Network}
  }
 }catch{Write-Host $_.Exception.Message -ForegroundColor Yellow}
}
