<#
.SYNOPSIS
Unified DNS and SSL inspection module.

.DESCRIPTION
Provides functions to resolve DNS information and retrieve remote TLS certificate details
for hosts/ports listed in an input file. Supports parallel execution, progress reporting,
structured logging, and JSON status output for external monitoring.

.NOTES
Crossâ€‘platform compatible on PowerShell 7+. Does not require Windows Forms. File picking
should be implemented by the caller if desired.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Log {
    <#
    .SYNOPSIS
    Writes a timestamped log line to console and optional file.
    .PARAMETER Message
    Log message text.
    .PARAMETER Level
    Log level (Info, Warn, Error, Debug).
    .PARAMETER LogFile
    Optional path to a log file to append.
    #>
    param(
        [Parameter(Mandatory)] [string]$Message,
        [ValidateSet('Info','Warn','Error','Debug')] [string]$Level = 'Info',
        [string]$LogFile
    )
    $ts = (Get-Date).ToString('s')
    $line = "[$ts] [$Level] $Message"
    switch ($Level) {
        'Info'  { Write-Host $line }
        'Warn'  { Write-Warning $Message }
        'Error' { Write-Error $Message }
        'Debug' { Write-Verbose $Message }
    }
    if ($LogFile) { Add-Content -Path $LogFile -Value $line -Encoding UTF8 }
}

function Resolve-TargetDns {
    <#
    .SYNOPSIS
    Resolves DNS information for a target.
    .PARAMETER Target
    Hostname or IP address to resolve.
    .OUTPUTS
    PSCustomObject with HostName, IPs, DNSStatus.
    #>
    param(
        [Parameter(Mandatory)] [string]$Target
    )
    try {
        $entry = [System.Net.Dns]::GetHostEntry($Target)
        $ips = ($entry.AddressList | ForEach-Object { $_.IPAddressToString }) -join '; '
        [PSCustomObject]@{ HostName=$entry.HostName; IPs=$ips; DNSStatus='OK' }
    } catch {
        [PSCustomObject]@{ HostName=''; IPs=''; DNSStatus='Not Found' }
    }
}

function Get-SSLCertDetails {
    <#
    .SYNOPSIS
    Retrieves TLS certificate details from a remote host:port.
    .PARAMETER TargetHost
    Hostname or IP to connect to.
    .PARAMETER Port
    TCP port (default 443).
    .PARAMETER SkipCertificateValidation
    If set, disables certificate chain validation (insecure).
    .PARAMETER TimeoutSec
    Connection timeout in seconds.
    .OUTPUTS
    PSCustomObject with certificate metadata or error fields.
    #>
    param(
        [Parameter(Mandatory)] [string]$TargetHost,
        [int]$Port = 443,
        [switch]$SkipCertificateValidation,
        [ValidateRange(1,600)] [int]$TimeoutSec = 15
    )
    $tcp = $null; $ssl = $null
    try {
        $tcp = [System.Net.Sockets.TcpClient]::new()
        $connectTask = $tcp.ConnectAsync($TargetHost, $Port)
        if (-not $connectTask.Wait([TimeSpan]::FromSeconds($TimeoutSec))) {
            throw "Connect timeout after $TimeoutSec seconds"
        }
        $stream = $tcp.GetStream()
        if ($SkipCertificateValidation) {
            $cb = [Net.Security.RemoteCertificateValidationCallback]{ param($s,$c,$ch,$e) $true }
            $ssl = [Net.Security.SslStream]::new($stream, $false, $cb)
        } else {
            $ssl = [Net.Security.SslStream]::new($stream, $false)
        }
        $ssl.AuthenticateAsClient($TargetHost)
        $cert = $ssl.RemoteCertificate
        if (-not $cert) { throw 'No SSL certificate found' }
        $x509 = [Security.Cryptography.X509Certificates.X509Certificate2]::new($cert)
        $info = [ordered]@{
            TargetHost = $TargetHost
            Port       = $Port
            SubjectCN  = $x509.GetNameInfo('SimpleName', $false)
            SANs       = ($x509.Extensions | Where-Object { $_.Oid.FriendlyName -eq 'Subject Alternative Name' } | ForEach-Object { $_.Format($true) }) -join '; '
            Issuer     = $x509.Issuer
            NotBefore  = $x509.NotBefore
            NotAfter   = $x509.NotAfter
            Thumbprint = $x509.Thumbprint
        }
        $x509.Dispose(); $ssl.Dispose(); $tcp.Close()
        [PSCustomObject]$info
    } catch {
        if ($ssl) { $ssl.Dispose() }
        if ($tcp) { $tcp.Close() }
        [PSCustomObject]@{
            TargetHost = $TargetHost
            Port       = $Port
            SubjectCN  = "Error: $_"
            SANs       = ''
            Issuer     = ''
            NotBefore  = ''
            NotAfter   = ''
            Thumbprint = ''
        }
    }
}

function Export-TableHtml {
    <#
    .SYNOPSIS
    Exports a list of objects to a styled HTML table.
    .PARAMETER Table
    Input objects.
    .PARAMETER Title
    Page title.
    .PARAMETER OutFile
    Output HTML path.
    #>
    param(
        [Parameter(Mandatory)] $Table,
        [Parameter(Mandatory)] [string]$Title,
        [Parameter(Mandatory)] [string]$OutFile
    )
    $html = @"
<html>
<head>
  <meta charset='utf-8' />
  <title>$Title</title>
  <style>
    body { font-family: Arial, sans-serif; }
    h2 { color: #24448d; }
    table { border-collapse: collapse; width: 100%; }
    th, td { border: 1px solid #999; padding: 4px 8px; text-align: left; }
    th { background: #d0e3ff; }
    tr:nth-child(even) { background: #f2f8ff; }
  </style>
</head>
<body>
  <h2>$Title</h2>
  <table>
    <tr>
"@
    if ($Table -and $Table.Count -gt 0) {
        foreach ($col in $Table[0].psobject.Properties.Name) { $html += "<th>$col</th>" }
        $html += "</tr>`n"
        foreach ($row in $Table) {
            $html += "<tr>"
            foreach ($col in $row.psobject.Properties.Name) { $html += "<td>$($row.$col)</td>" }
            $html += "</tr>`n"
        }
    } else {
        $html += "<th>No results</th></tr><tr><td>No data</td></tr>`n"
    }
    $html += "  </table>\n</body>\n</html>"
    Set-Content -Path $OutFile -Encoding UTF8 -Value $html
}

function Invoke-UnifiedDnsSsl {
    <#
    .SYNOPSIS
    Orchestrates DNS resolution and SSL certificate retrieval for an input file.
    .PARAMETER InputFile
    Path to text file of targets (one per line), optionally host:port.
    .PARAMETER DefaultPort
    Default port if not specified.
    .PARAMETER OutputCsv
    Output CSV filename.
    .PARAMETER OutputHtml
    Output HTML filename.
    .PARAMETER StatusFile
    Path to a JSON status file for progress monitoring.
    .PARAMETER DisableProgress
    Suppress console progress rendering.
    .PARAMETER Parallel
    Execute DNS and SSL steps in parallel (PowerShell 7+).
    .PARAMETER ThrottleLimit
    Max parallelism when -Parallel is used.
    .PARAMETER LogFile
    Path to append logs.
    .PARAMETER SkipCertificateValidation
    Insecure: accept any certificate (for troubleshooting only).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [ValidateScript({ Test-Path $_ })] [string]$InputFile,
        [int]$DefaultPort = 443,
        [string]$OutputCsv = 'Unified_Network_Report.csv',
        [string]$OutputHtml = 'Unified_Network_Report.html',
        [string]$StatusFile,
        [switch]$DisableProgress,
        [switch]$Parallel,
        [ValidateRange(1,256)] [int]$ThrottleLimit = 16,
        [string]$LogFile,
        [switch]$SkipCertificateValidation
    )

    Write-Log -Message "Starting run. Input=$InputFile DefaultPort=$DefaultPort" -LogFile $LogFile
    $lines = Get-Content -Path $InputFile | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }
    if (-not $lines -or $lines.Count -eq 0) { throw 'Input file is empty' }

    $parsed = @()
    foreach ($line in $lines) {
        $host = $line; $port = $DefaultPort
        if ($line -match '^(.*):(\d+)$') { $host = $Matches[1]; $port = [int]$Matches[2] }
        $parsed += [PSCustomObject]@{ Input=$line; Host=$host; Port=$port }
    }

    $uniqueHosts = $parsed.Host | Select-Object -Unique
    $uniqueEndpoints = ($parsed | ForEach-Object { "{0}:{1}" -f $_.Host,$_.Port }) | Select-Object -Unique

    $dnsMap = @{}
    $sslMap = @{}

    $start = Get-Date
    $totalSteps = $uniqueHosts.Count + $uniqueEndpoints.Count
    $done = 0
    if ($StatusFile) { @{ total=$totalSteps; done=0; percent=0; state='starting' } | ConvertTo-Json -Compress | Set-Content -Encoding UTF8 $StatusFile }

    $update = {
        param($label)
        $done++
        $pct = [int]([Math]::Round(($done / $totalSteps) * 100))
        if (-not $DisableProgress) { Write-Progress -Activity 'Unified DNS/SSL' -Status $label -PercentComplete $pct }
        if ($StatusFile) {
            $elapsed = (Get-Date) - $start
            $rate = if ($elapsed.TotalSeconds -gt 0) { $done / $elapsed.TotalSeconds } else { 0 }
            $remainSec = if ($rate -gt 0) { [int][Math]::Round(($totalSteps - $done) / $rate) } else { $null }
            $etaStr = if ($remainSec -ne $null) { (Get-Date).AddSeconds($remainSec).ToString('s') } else { '' }
            @{ total=$totalSteps; done=$done; percent=$pct; current=$label; elapsedSeconds=[int]$elapsed.TotalSeconds; remainingSeconds=$remainSec; eta=$etaStr; state='running' } | ConvertTo-Json -Compress | Set-Content -Encoding UTF8 $StatusFile
        }
    }

    # DNS phase
    if ($Parallel -and $PSVersionTable.PSVersion.Major -ge 7) {
        $dnsResults = $uniqueHosts | ForEach-Object -Parallel {
            using:Resolve-TargetDns -Target $_ | Select-Object @{n='Key';e={ $_ }}, *
        } -ThrottleLimit $ThrottleLimit
        foreach ($r in $dnsResults) { $dnsMap[$r.Key.ToLower()] = $r }
        foreach ($h in $uniqueHosts) { & $update "DNS $h" }
    } else {
        foreach ($h in $uniqueHosts) {
            $r = Resolve-TargetDns -Target $h
            $dnsMap[$h.ToLower()] = $r
            & $update "DNS $h"
        }
    }

    # SSL phase
    if ($Parallel -and $PSVersionTable.PSVersion.Major -ge 7) {
        $sslResults = $uniqueEndpoints | ForEach-Object -Parallel {
            $parts = $_ -split ':'
            $h = $parts[0]; $p = [int]$parts[1]
            using:Get-SSLCertDetails -TargetHost $h -Port $p -SkipCertificateValidation:$using:SkipCertificateValidation | Select-Object @{n='Key';e={ $_ }}, *
        } -ThrottleLimit $ThrottleLimit
        foreach ($r in $sslResults) { $sslMap[$r.Key.ToLower()] = $r }
        foreach ($ep in $uniqueEndpoints) { & $update "SSL $ep" }
    } else {
        foreach ($ep in $uniqueEndpoints) {
            $parts = $ep -split ':'
            $h = $parts[0]; $p = [int]$parts[1]
            $r = Get-SSLCertDetails -TargetHost $h -Port $p -SkipCertificateValidation:$SkipCertificateValidation
            $sslMap[$ep.ToLower()] = $r
            & $update "SSL $ep"
        }
    }

    if (-not $DisableProgress) { Write-Progress -Activity 'Unified DNS/SSL' -Completed }

    $results = @()
    foreach ($row in $parsed) {
        $dns = $dnsMap[$row.Host.ToLower()]
        $ssl = $sslMap[("{0}:{1}" -f $row.Host,$row.Port).ToLower()]
        $results += [PSCustomObject]@{
            Input      = $row.Input
            Host       = $row.Host
            Port       = $row.Port
            HostName   = $dns.HostName
            IPs        = $dns.IPs
            DNSStatus  = $dns.DNSStatus
            SubjectCN  = $ssl.SubjectCN
            SANs       = $ssl.SANs
            Issuer     = $ssl.Issuer
            NotBefore  = $ssl.NotBefore
            NotAfter   = $ssl.NotAfter
            Thumbprint = $ssl.Thumbprint
        }
    }

    $results | Export-Csv -NoTypeInformation -Encoding UTF8 -Path $OutputCsv
    Export-TableHtml -Table $results -Title 'Unified DNS and SSL Report' -OutFile $OutputHtml
    if ($StatusFile) { @{ total=$totalSteps; done=$totalSteps; percent=100; state='completed' } | ConvertTo-Json -Compress | Set-Content -Encoding UTF8 $StatusFile }
    Write-Log -Message "Saved $OutputCsv and $OutputHtml" -LogFile $LogFile
    return $results
}

Export-ModuleMember -Function Resolve-TargetDns, Get-SSLCertDetails, Export-TableHtml, Invoke-UnifiedDnsSsl
