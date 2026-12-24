$ErrorActionPreference='Stop'
. "$PSScriptRoot\Policy.ps1"
$splitExe="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$ruleLabel='SplitRoute - IPv4 proxy endpoint guard'
$root=Join-Path $env:ProgramData 'SplitRouteUSB'
function Read-Settings {
 $script:settings=Get-Content -LiteralPath "$root\machine.json" -Raw -Encoding utf8 | ConvertFrom-Json
 $script:d=$settings.Dir
 $script:usbGuid=$settings.USB
 $script:lanGuid=$settings.LAN
 $script:wifiGuid=$settings.Wifi
}
function Read-Adapters {
 $all=Get-NetAdapter
 $script:usb=$all | Where-Object InterfaceGuid -eq $usbGuid
 $script:lan=$all | Where-Object InterfaceGuid -eq $lanGuid
 $script:wifi=$all | Where-Object InterfaceGuid -eq $wifiGuid
}
function Get-DhcpGateway([string]$id){
 $nic=Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$id" -ErrorAction SilentlyContinue
 $gw=@($nic.DhcpDefaultGateway)[0]
 if($gw -and ($gw -as [ipaddress]) -and $gw -ne '0.0.0.0'){return $gw}
}
function Get-UsbGateway {Get-DhcpGateway $usbGuid}
function Write-Status([string]$line) {
 if((Test-Path "$root\status.log") -and (Get-Item "$root\status.log").Length -gt 512KB){Copy-Item "$root\status.log" "$root\previous.log" -Force;Clear-Content "$root\status.log"}
 Add-Content "$root\status.log" ("{0:s} {1}" -f (Get-Date),$line) -Encoding utf8
}
function Get-NodeName {
 if((Get-Item -LiteralPath "$d\binConfigs\config.json").Length -gt 16MB){throw '配置过大，停止。'}
 $j=Get-Content -LiteralPath "$d\binConfigs\config.json" -Encoding UTF8 -Raw | ConvertFrom-Json
 Get-ProxyHost $j
}
function Get-NodeIPs([string]$server) {
 $ips=@([Net.Dns]::GetHostAddresses($server) | Where-Object {$_.AddressFamily -eq 'InterNetwork'} | ForEach-Object {$_.IPAddressToString} | Where-Object {Test-EndpointIPv4 $_} | Sort-Object -Unique)
 if(!$ips.Count -or $ips.Count -gt 32){throw 'No usable A records'}
 return $ips
}

function Test-Backup {
 $manifest=Import-Clixml -LiteralPath "$root\before.sha256.xml"
 if(!$manifest -or @($manifest).Count -lt 3){throw '没有完整的本机配置快照。'}
 foreach($file in $manifest){
  if((Get-FileHash -LiteralPath $file.Path -Algorithm SHA256).Hash -ne $file.Hash){throw '本机备份校验失败。'}
 }
}
function Get-AdapterAddresses($nic){
 if($nic -and $nic.Status -eq 'Up'){
  Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -AddressState Preferred -ErrorAction SilentlyContinue | Where-Object IPAddress -notlike '169.254.*' | ForEach-Object {$_.IPAddress}
 }
}
function Get-TaskCommand([string]$file){
 '-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -WindowStyle Hidden -File "'+$root+'\'+$file+'"'
}
function Get-RouteDefaults {
 Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -PolicyStore ActiveStore -ErrorAction SilentlyContinue | Sort-Object { [int]$_.RouteMetric+[int]$_.InterfaceMetric }
}

function Test-SplitTask($task,[string]$file){
 $arguments=Get-TaskCommand $file
 if($file -eq 'Restore.ps1'){$arguments+=' -Automatic'}
 Test-TaskIdentity $task $root $splitExe $arguments
}
