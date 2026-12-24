# Offline checks only. Never dot-source Setup.ps1, Monitor.ps1 or Restore.ps1.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$files=@('app\Policy.ps1','app\Common.ps1','app\Monitor.ps1','app\Network.ps1','app\Restore.ps1','Setup.ps1','tools\Build.ps1','tests\Test.ps1')
foreach($file in $files){
    $path=Join-Path $repo $file
    $tokens=$null
    $errors=$null
    $tree=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
    if($errors.Count){throw "$file - $($errors[0].Message)"}
    if($file -eq 'app\Policy.ps1'){
        # Fail closed if an entry point or OS command slips into the decision library.
        foreach($s in $tree.EndBlock.Statements){
            if($s -isnot [Management.Automation.Language.FunctionDefinitionAst]){throw 'Only function declarations allowed'}
        }
        $calls=$tree.FindAll({param($s) $s -is [Management.Automation.Language.CommandAst]},$true)
        foreach($call in $calls){
            if($call.GetCommandName() -ne 'Where-Object'){throw 'Unexpected command in decision library'}
        }
    }
}
. "$repo\app\Policy.ps1"
$script:passed=0
function Assert-Case([string]$name,[bool]$ok){
    if(!$ok){throw "FAIL $name"}
    $script:passed++
}
$lan=[pscustomobject]@{ifIndex=7;Status='Up'}
$wifi=[pscustomobject]@{ifIndex=8;Status='Up'}
$defaults=@([pscustomobject]@{ifIndex=7},[pscustomobject]@{ifIndex=8})
Assert-Case 'Ethernet priority' ((Get-DirectPreference $lan $wifi $defaults).ifIndex -eq 7)
Assert-Case 'No Wi-Fi adapter' ((Get-DirectPreference $lan $null $defaults).ifIndex -eq 7)
Assert-Case 'Wi-Fi alone' ((Get-DirectPreference $null $wifi $defaults).ifIndex -eq 8)
$lan.Status='Disconnected'
Assert-Case 'Cable unplugged' ((Get-DirectPreference $lan $wifi $defaults).ifIndex -eq 8)
Assert-Case 'No eligible fallback' ($null -eq (Get-DirectPreference $lan $wifi @()))
Assert-Case 'Common Windows gateway cost' ((Get-WifiMetric 256) -eq 350)
Assert-Case 'Elevated Ethernet gateway cost' ((Get-WifiMetric 400) -eq 450)
$stopped=$false
try{Get-WifiMetric 600 | Out-Null}catch{$stopped=$true}
Assert-Case 'Out-of-range metric stops' $stopped
foreach($ip in '127.0.0.1','192.168.0.1','10.0.0.9','172.31.255.255','172.16.0.1','169.254.3.4','0.0.0.0','100.64.0.1','100.127.255.254','198.19.0.1','192.0.2.7','198.51.100.4','203.0.113.5','224.0.0.1','255.255.255.255','::1','1.2.3','garbage'){
    Assert-Case "Excluded $ip" (!(Test-EndpointIPv4 $ip))
}
foreach($ip in '1.1.1.1','8.8.8.8','172.32.0.1','100.128.0.1'){
    Assert-Case "IPv4 $ip" (Test-EndpointIPv4 $ip)
}
foreach($props in @(@{settings=@{address='node.example'}},@{settings=@{servers=@(@{address='node.example'})}},@{settings=@{vnext=@(@{address='node.example'})}},@{server='node.example'})){
    $props.tag='proxy'
    $config=@{outbounds=@(@{tag='direct'},$props)}
    Assert-Case 'Proxy shape' ((Get-ProxyHost $config) -eq 'node.example')
}
$stopped=$false
try{Get-ProxyHost @{outbounds=@(@{tag='direct'})} | Out-Null}catch{$stopped=$true}
Assert-Case 'Unknown config' $stopped
$r=@{ifIndex=3;RouteMetric=17;NextHop='192.168.20.1';DestinationPrefix='192.0.2.25/32'}
Assert-Case 'Owned route' (Test-ManagedRoute $r 3 '192.0.2.25' '192.168.20.1')
Assert-Case 'Different adapter' (!(Test-ManagedRoute $r 4 '192.0.2.25' '192.168.20.1'))
Assert-Case 'Different gateway' (!(Test-ManagedRoute $r 3 '192.0.2.25' '192.168.20.2'))
$r.RouteMetric=18
Assert-Case 'Unrelated metric' (!(Test-ManagedRoute $r 3 '192.0.2.25' '192.168.20.1'))
$a=@{WorkingDirectory='fixture';Execute='shell';Arguments='monitor'}
$t=@{TaskPath='\';Actions=@($a)}
Assert-Case 'Owned task' (Test-TaskIdentity $t 'fixture' 'shell' 'monitor')
Assert-Case 'Different path' (!(Test-TaskIdentity $t 'other' 'shell' 'monitor'))
Assert-Case 'Different argument' (!(Test-TaskIdentity $t 'fixture' 'shell' 'restore'))
Assert-Case 'Different executable' (!(Test-TaskIdentity $t 'fixture' 'other' 'monitor'))
$t.Actions=@($a,$a)
Assert-Case 'Multiple actions' (!(Test-TaskIdentity $t 'fixture' 'shell' 'monitor'))
Assert-Case 'Missing task' (!(Test-TaskIdentity $null 'fixture' 'shell' 'monitor'))
Write-Output "PASS $script:passed offline decision checks, $($files.Count) scripts parsed."
