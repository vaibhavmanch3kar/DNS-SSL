param(
    [string]$InputFile = (Join-Path $PSScriptRoot 'sample_targets.txt'),
    [int]$DefaultPort = 443,
    [switch]$Background,
    [string]$StatusFile = (Join-Path $PSScriptRoot 'unified-status.json')
)
$script = Join-Path $PSScriptRoot 'Unified-DNS-SSL.ps1'
if ($Background) {
    if (Test-Path $StatusFile) { Remove-Item -Force $StatusFile }
    $job = Start-Job -ScriptBlock {
        param($p1,$p2,$p3)
        & powershell -NoProfile -ExecutionPolicy Bypass -File $p1 -InputFile $p2 -DefaultPort $p3 -StatusFile $using:StatusFile -NoPause | Write-Output
    } -ArgumentList $script,$InputFile,$DefaultPort
    while ($job.State -eq 'Running') {
        try {
            if (Test-Path $StatusFile) {
                $raw = Get-Content $StatusFile -Raw
                if ($raw) {
                    $s = $raw | ConvertFrom-Json
                    $pct = [int]$s.percent
                    $status = "[$($s.done)/$($s.total)] $($s.current)"
                    if ($s.remainingSeconds -ne $null) {
                        Write-Progress -Activity "Unified DNS/SSL (background)" -Status $status -PercentComplete $pct -SecondsRemaining $s.remainingSeconds
                    } else {
                        Write-Progress -Activity "Unified DNS/SSL (background)" -Status $status -PercentComplete $pct
                    }
                }
            } else {
                Write-Progress -Activity "Unified DNS/SSL (background)" -Status "Starting..." -PercentComplete 0
            }
        } catch {}
        Start-Sleep -Milliseconds 500
    }
    Write-Progress -Activity "Unified DNS/SSL (background)" -Completed
    Receive-Job $job | Write-Host
    Remove-Job $job | Out-Null
} else {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $script -InputFile $InputFile -DefaultPort $DefaultPort -StatusFile $StatusFile
}