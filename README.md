Unified DNS & SSL Toolkit
=========================

Overview
- Resolves DNS and retrieves TLS certificate details for a list of targets.
- Unified CSV and HTML reports, progress/ETA, JSON status for monitoring, and optional parallel execution.

Features
- DNS resolution and SSL certificate metadata (CN, SANs, issuer, validity, thumbprint)
- Deduplication of DNS and SSL work per unique host and host:port
- Progress bar with ETA and machine-readable status JSON
- Structured logging to console and optional log file
- Optional parallel mode (PowerShell 7+), configurable throttle
- Cross-platform compatible (Windows, macOS, Linux)

Installation
- Clone or copy the repository to a local folder.
- PowerShell 7+ recommended for parallel mode and cross-platform use.

Quick Start
- Foreground run with progress:
  - `powershell -NoProfile -ExecutionPolicy Bypass -File .\Run-Unified-DNS-SSL.ps1 -InputFile .\sample_targets.txt -DefaultPort 443`
- Background with monitored progress:
  - `powershell -NoProfile -ExecutionPolicy Bypass -File .\Run-Unified-DNS-SSL.ps1 -Background`
- Direct call to the wrapper:
  - `powershell -NoProfile -ExecutionPolicy Bypass -File .\Unified-DNS-SSL.ps1 -InputFile .\sample_targets.txt -DefaultPort 443`

Input Format
- One target per line. Examples: `example.com`, `example.com:8443`, `1.1.1.1`
- If port is omitted, the `-DefaultPort` value is used.

Outputs
- CSV: `Unified_Network_Report.csv`
- HTML: `Unified_Network_Report.html`
- Optional status JSON: `-StatusFile path` (written during execution)
- Optional log file: `-LogFile path` (append mode)

Advanced Usage
- Parallel execution:
  - `-Parallel -ThrottleLimit 32`
- Insecure certificate acceptance (for troubleshooting):
  - `-SkipCertificateValidation`
- Suppress progress output (CI environments):
  - `-DisableProgress`
- Suppress end pause (scripts/CI):
  - `-NoPause`

Security Notes
- Certificate validation is enabled by default. Only use `-SkipCertificateValidation` for debugging.
- No secrets are logged. Review your inputs and outputs before sharing.

Testing
- Requires Pester. To run tests:
  - `pwsh -NoProfile -Command "Invoke-Pester -Path .\tests -Output Detailed"`

Contributing
- Create a feature branch, ensure tests pass, and open a pull request.
- Please follow the existing naming conventions and formatting.

Project Structure
- `src/UnifiedDnsSsl.psm1` – Module with core logic and public functions
- `Unified-DNS-SSL.ps1` – Wrapper script that calls the module entrypoint
- `Run-Unified-DNS-SSL.ps1` – Runner with background monitoring option
- `run-unified.bat`, `run-unified-bg.bat` – Windows shortcuts for convenience
- `tests/` – Pester tests

Examples
- `powershell -NoProfile -File .\Unified-DNS-SSL.ps1 -InputFile .\sample_targets.txt -DefaultPort 443 -Parallel -ThrottleLimit 16 -StatusFile .\status.json -LogFile .\run.log`