<#
.SYNOPSIS
Compatibility wrapper that invokes the UnifiedDnsSsl module entrypoint.
#>
param(
    [string]$InputFile,
    [int]$DefaultPort = 443,
    [string]$StatusFile,
    [switch]$NoPause,
    [switch]$DisableProgress,
    [switch]$Parallel,
    [int]$ThrottleLimit = 16,
    [string]$LogFile,
    [switch]$SkipCertificateValidation
)

$modulePath = Join-Path $PSScriptRoot 'src/UnifiedDnsSsl.psm1'
Import-Module -Force $modulePath

if (-not $InputFile) {
    if ($IsWindows) {
        try {
            Add-Type -AssemblyName System.Windows.Forms | Out-Null
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.InitialDirectory = (Convert-Path '.')
            $dlg.Filter = 'Text files (*.txt)|*.txt|All files (*.*)|*.*'
            if ($dlg.ShowDialog() -eq 'OK') { $InputFile = $dlg.FileName }
        } catch {}
    }
    if (-not $InputFile) { $InputFile = Read-Host 'Enter path to input file' }
}

if (-not (Test-Path $InputFile)) { throw 'Input file not found' }

$results = Invoke-UnifiedDnsSsl -InputFile $InputFile -DefaultPort $DefaultPort -StatusFile $StatusFile -DisableProgress:$DisableProgress -Parallel:$Parallel -ThrottleLimit $ThrottleLimit -LogFile $LogFile -SkipCertificateValidation:$SkipCertificateValidation

if (-not $NoPause) {
    Write-Host 'Press ENTER to exit.'
    [void][System.Console]::ReadLine()
}