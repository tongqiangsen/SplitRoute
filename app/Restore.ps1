param([switch]$Automatic,[switch]$FromMenu)
. "$PSScriptRoot\Common.ps1"
if($Automatic -and !(Test-Path "$root\pending")){return}
if(!$Automatic -and !$FromMenu -and (Read-Host '输入 RESTORE 还原安装前的网卡设置并停止维护') -cne 'RESTORE'){return}
Read-Settings
Test-Backup
if($Automatic){
 if(!(Test-Path "$root\pending")){return}
 [IO.File]::Move("$root\pending","$root\rolling-back")
}
Set-Content "$root\paused" 'rollback'
Write-Status 'Rollback started'
$errorsFound=@()
$monitor=Get-ScheduledTask -TaskPath '\' -TaskName 'SplitRouteUSB-Monitor' -ErrorAction SilentlyContinue
if($monitor -and !(Test-SplitTask $monitor 'Monitor.ps1')){$errorsFound+='维护任务身份不匹配，已跳过'}
if(Test-SplitTask $monitor 'Monitor.ps1'){
 if($monitor.State -eq 'Running'){Stop-ScheduledTask -TaskPath '\' -TaskName 'SplitRouteUSB-Monitor';Start-Sleep -Seconds 2}
 Unregister-ScheduledTask -TaskPath '\' -TaskName 'SplitRouteUSB-Monitor' -Confirm:$false
}
Read-Adapters
$before=Import-Clixml "$root\before\interfaces.xml"
if($usb -and (Test-Path "$root\owned.txt")){
 foreach($pair in Get-Content "$root\owned.txt"){
  if($pair -notmatch '^[0-9.]+,[0-9.]+$'){continue}
  $ip,$hop=$pair.Split(',')
  try{
   Get-NetRoute -DestinationPrefix "$ip/32" -InterfaceIndex $usb.ifIndex -PolicyStore ActiveStore -ErrorAction SilentlyContinue | Where-Object {Test-ManagedRoute $_ $usb.ifIndex $ip $hop} | Remove-NetRoute -Confirm:$false
  }catch{$errorsFound+='USB 专用路由'}
 }
}
try{
 Get-NetFirewallRule -Name 'SplitRouteUSB-Node' -ErrorAction SilentlyContinue | Where-Object DisplayName -eq $ruleLabel | Remove-NetFirewallRule
}catch{$errorsFound+='防误连规则'}
foreach($b in $before){
 $nic=Get-NetAdapter | Where-Object InterfaceGuid -eq $b.Guid
 if(!$nic){$errorsFound+="网卡未接入 $($b.Alias)";continue}
 try{
  $params=@{InterfaceIndex=$nic.ifIndex;AddressFamily='IPv4'}
  if($b.Auto -eq 'Enabled'){$params.AutomaticMetric='Enabled'}else{$params.InterfaceMetric=[int]$b.Metric}
  if($b.Guid -eq $usbGuid){$params.IgnoreDefaultRoutes=$b.Ignore}
  Set-NetIPInterface @params
  if($b.Guid -eq $usbGuid -and $nic.Status -eq 'Up' -and $b.Ignore -eq 'Disabled' -and $settings.HadDefault){
   $gw=Get-UsbGateway
   if(!$gw){throw 'USB gateway not available'}
   if(!(Get-NetRoute -InterfaceIndex $nic.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue)){
    New-NetRoute -InterfaceIndex $nic.ifIndex -DestinationPrefix '0.0.0.0/0' -NextHop $gw -RouteMetric $settings.GatewayMetric -PolicyStore ActiveStore | Out-Null
   }
  }
 }catch{$errorsFound+=$b.Alias}
}
Get-ScheduledTask -TaskPath '\' -TaskName 'SplitRouteUSB-Guard' -ErrorAction SilentlyContinue | Where-Object {Test-SplitTask $_ 'Restore.ps1'} | Unregister-ScheduledTask -Confirm:$false
if($errorsFound.Count){
 Write-Status ('Incomplete rollback: '+($errorsFound -join ', '))
 throw ('还原未完成，请重新接入原网卡并重试 Restore.ps1。请核查 '+($errorsFound -join ', '))
}
Set-Content "$root\restored" 'restored'
Write-Status 'Rollback complete'
Write-Host '已恢复安装前的网卡参数，保留备份和工具目录。'
