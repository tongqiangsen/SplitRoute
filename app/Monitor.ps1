param([switch]$Once)
. "$PSScriptRoot\Common.ps1"
Read-Settings
$lastState=''
$nextScan=[datetime]::MinValue
$nextDNS=[datetime]::MinValue
$lastKey=''
$known=@()
if(Test-Path "$root\endpoints.txt"){$known=@(Get-Content "$root\endpoints.txt" | Where-Object {Test-EndpointIPv4 $_})}
function Set-EndpointProtection($names,$nodes){
 if(!$names.Count -or !$nodes.Count){return}
 foreach($name in $names){if([Management.Automation.WildcardPattern]::ContainsWildcardCharacters($name)){throw '请使用不含通配符的网卡名称。'}}
 $rule=Get-NetFirewallRule -Name 'SplitRouteUSB-Node' -ErrorAction SilentlyContinue
 if(!$rule){
  New-NetFirewallRule -Name 'SplitRouteUSB-Node' -DisplayName $ruleLabel -Direction Outbound -Action Block -Profile Any -InterfaceAlias $names -RemoteAddress $nodes | Out-Null
 }else{
  if($rule.DisplayName -ne $ruleLabel){throw '同名防火墙规则归属不明。'}
  $a=@(($rule | Get-NetFirewallAddressFilter).RemoteAddress)
  $b=@(($rule | Get-NetFirewallInterfaceFilter).InterfaceAlias)
  if($rule.Enabled -ne 'True' -or $rule.Action -ne 'Block' -or $rule.Direction -ne 'Outbound' -or (Compare-Object $a $nodes) -or (Compare-Object $b $names)){
   Set-NetFirewallRule -Name 'SplitRouteUSB-Node' -Direction Outbound -Action Block -Profile Any -RemoteAddress $nodes -InterfaceAlias $names -Enabled True | Out-Null
  }
 }
}
while(!(Test-Path "$root\paused")){
 try{
  $stamp=[IO.File]::GetLastWriteTimeUtc("$d\binConfigs\config.json").Ticks
  $net=[Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | Where-Object {$_.Id -in @($usbGuid,$lanGuid,$wifiGuid)}
  $key="$stamp/"+(($net | ForEach-Object {$_.Id+$_.OperationalStatus+($_.GetIPProperties().UnicastAddresses.Address.IPAddressToString -join ',')}) -join ';')
  $changed=$key -ne $lastKey
  if($changed -or (Get-Date) -ge $nextScan){
   Read-Adapters
   $names=@($lan.Name,$wifi.Name | Where-Object {$_})
   $note=''
   if($changed -or (Get-Date) -ge $nextDNS){
    try{
     $fresh=@(Get-NodeIPs (Get-NodeName))
     if(($known -join ',') -ne ($fresh -join ',')){Set-Content "$root\endpoints.txt" -Value $fresh -Encoding ascii}
     $known=$fresh
     $nextDNS=(Get-Date).AddSeconds(55)
    }catch{
     if($Once){throw}
     $note='; node refresh pending'
     $nextDNS=[datetime]::MinValue
    }
   }
   if($known.Count){Set-EndpointProtection $names $known}
   $status='USB offline'
   if($usb -and $usb.Status -eq 'Up'){
    $idx=$usb.ifIndex
    $gw=Get-UsbGateway
    if(!$gw){throw 'No DHCP gateway on USB'}
    $ifc=Get-NetIPInterface -InterfaceIndex $idx -AddressFamily IPv4
    if($ifc.Dhcp -ne 'Enabled'){throw 'USB is no longer DHCP'}
    $routes=@(Get-NetRoute -InterfaceIndex $idx -AddressFamily IPv4 -PolicyStore ActiveStore)
    $made=@()
    if(Test-Path "$root\owned.txt"){$made=@(Get-Content "$root\owned.txt" | Where-Object {$_ -match '^[0-9.]+,[0-9.]+$'})}
    foreach($ip in $known){
     $pair="$ip,$gw"
     $current=$routes | Where-Object {$_.DestinationPrefix -eq "$ip/32" -and $_.NextHop -eq $gw}
     if(!$current){
      if($pair -notin $made){$made+=$pair;Set-Content "$root\owned.txt" -Value $made -Encoding ascii}
      New-NetRoute -DestinationPrefix "$ip/32" -InterfaceIndex $idx -NextHop $gw -RouteMetric 17 -PolicyStore ActiveStore | Out-Null
      Write-Status 'Added endpoint route'
     }
    }
    if($ifc.IgnoreDefaultRoutes -ne 'Enabled' -or $ifc.InterfaceMetric -ne 650){
     Set-NetIPInterface -InterfaceIndex $idx -AddressFamily IPv4 -InterfaceMetric 650 -IgnoreDefaultRoutes Enabled
    }
    Get-NetRoute -InterfaceIndex $idx -PolicyStore ActiveStore -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Where-Object NextHop -eq $gw | Remove-NetRoute -Confirm:$false
    $keep=@()
    foreach($pair in $made){
     $ip,$hop=$pair.Split(',')
     if($ip -in $known -and $hop -eq $gw){$keep+=$pair;continue}
     $routes | Where-Object {Test-ManagedRoute $_ $idx $ip $hop} | Remove-NetRoute -Confirm:$false
    }
    if($keep.Count -ne $made.Count){Set-Content "$root\owned.txt" -Value $keep -Encoding ascii}
    $status="USB up, endpoints=$($known.Count)"
   }
   $direct=Get-RouteDefaults | Select-Object -First 1
   $state="Direct=$($direct.InterfaceAlias); $status$note"
   if($lastState -ne $state){Write-Status $state;$lastState=$state}
   $lastKey=$key
   $nextScan=(Get-Date).AddSeconds(30)
   if($Once){$state}
  }
 }catch{
  if($Once){throw}
  $msg="Retry at line $($_.InvocationInfo.ScriptLineNumber) $($_.Exception.GetType().Name)"
  if($lastState -ne $msg){Write-Status $msg;$lastState=$msg}
 }
 if($Once){break}
 Start-Sleep -Seconds 5
}
