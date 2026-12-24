# Pure decisions shared by setup, monitoring and recovery. No Windows writes.
function Get-DirectPreference($lan, $wifi, $defaults) {
    foreach ($nic in @($lan, $wifi)) {
        if ($nic -and $nic.Status -eq 'Up' -and $nic.ifIndex -in $defaults.ifIndex) { return $nic }
    }
}

function Get-WifiMetric([int]$WiredRouteCost) {
    # Windows sums interface and route costs for equal-length prefixes.
    if ($WiredRouteCost -lt 0 -or $WiredRouteCost -ge 600) { throw '有线路由跃点不在支持范围内。' }
    [Math]::Max(350, $WiredRouteCost + 50)
}

function Test-EndpointIPv4([string]$address) {
    $ip = $address -as [ipaddress]
    if (!$ip -or $ip.AddressFamily -ne 'InterNetwork' -or $ip.IPAddressToString -ne $address) { return $false }
    $b = $ip.GetAddressBytes()
    if ($b[0] -in 0,10,127 -or $b[0] -ge 224) { return $false }
    if ($b[0] -eq 100 -and $b[1] -ge 64 -and $b[1] -le 127) { return $false }
    if ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) { return $false }
    if ($b[0] -eq 169 -and $b[1] -eq 254) { return $false }
    if ($b[0] -eq 192 -and $b[1] -eq 168) { return $false }
    if ($b[0] -eq 198 -and $b[1] -in 18,19) { return $false }
    return $address -notmatch '^(192\.0\.(0|2)|198\.51\.100|203\.0\.113|192\.88\.99)\.'
}

function Get-ProxyHost($config) {
    $o = @($config.outbounds | Where-Object tag -eq 'proxy')[0]
    $addr = $o.settings.address
    if (!$addr -and $o.settings.vnext) { $addr = $o.settings.vnext[0].address }
    if (!$addr -and $o.settings.servers) { $addr = $o.settings.servers[0].address }
    if (!$addr) { $addr = $o.server }
    if ($addr -isnot [string] -or $addr.Length -gt 253 -or $addr -notmatch '^[A-Za-z0-9][A-Za-z0-9.-]+$') {
        throw '无法识别 proxy 出站的节点地址。'
    }
    return $addr
}

function Test-ManagedRoute($route, [int]$index, [string]$ip, [string]$gateway) {
    return ($index -gt 0 -and $route.ifIndex -eq $index -and $route.RouteMetric -eq 17 -and
            $route.DestinationPrefix -eq "$ip/32" -and $route.NextHop -eq $gateway)
}

function Test-TaskIdentity($task, [string]$directory, [string]$exe, [string]$arguments) {
    return ($null -ne $task -and $task.TaskPath -eq '\' -and @($task.Actions).Count -eq 1 -and
        $task.Actions[0].WorkingDirectory -eq $directory -and $task.Actions[0].Execute -eq $exe -and
        $task.Actions[0].Arguments -eq $arguments)
}
