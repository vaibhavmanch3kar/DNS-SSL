Describe 'UnifiedDnsSsl Module' {
  BeforeAll {
    $moduleRoot = Join-Path $PSScriptRoot '..'
    $srcDir = Join-Path $moduleRoot 'src'
    $modulePath = Join-Path $srcDir 'UnifiedDnsSsl.psm1'
    Import-Module $modulePath -Force
  }

  Context 'Resolve-TargetDns' {
    It 'Returns OK or Not Found without throwing' {
      $r = Resolve-TargetDns -Target 'nonexistent.invalid.local'
      (@('OK','Not Found') -contains $r.DNSStatus) | Should Be $true
    }
  }

  Context 'Get-SSLCertDetails' {
    It 'Handles connection timeout gracefully' {
      $res = Get-SSLCertDetails -TargetHost '10.255.255.1' -Port 443 -TimeoutSec 1
      ($res.SubjectCN -like 'Error:*') | Should Be $true
    }
  }

  Context 'Invoke-UnifiedDnsSsl (mocked)' {
    It 'Builds rows from mocked dependencies and writes outputs' {
      $tmpDir = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
      New-Item -ItemType Directory -Path $tmpDir | Out-Null
      $inp = Join-Path $tmpDir 'targets.txt'
      @('h1','h1:443','h2:8443') | Set-Content -Path $inp
      $csv = Join-Path $tmpDir 'out.csv'
      $html = Join-Path $tmpDir 'out.html'

      Mock Resolve-TargetDns { [PSCustomObject]@{ HostName=$Target; IPs='1.1.1.1'; DNSStatus='OK' } }
      Mock Get-SSLCertDetails { [PSCustomObject]@{ TargetHost=$TargetHost; Port=$Port; SubjectCN='cn'; SANs='san'; Issuer='issuer'; NotBefore=(Get-Date); NotAfter=(Get-Date).AddDays(30); Thumbprint='abc' } }
      $res = Invoke-UnifiedDnsSsl -InputFile $inp -DefaultPort 443 -OutputCsv $csv -OutputHtml $html -DisableProgress

      ($res | Measure-Object).Count | Should -Be 3
      Test-Path $csv | Should -BeTrue
      Test-Path $html | Should -BeTrue
    }
  }
}
