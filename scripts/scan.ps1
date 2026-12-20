# All scanners run locally. Restore tools first with install-scanners.ps1.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Push-Location (Split-Path $PSScriptRoot)
try {
    .local/bin/gitleaks git --redact .
    foreach ($target in 'App','AppTests','ChatServices','Core','UITests','Tests','RuntimeB','tools','scripts','docs','Package.swift') {
        .local/bin/gitleaks dir --redact $target
    }
    .local/bin/trivy fs --disable-telemetry --offline-scan --scanners secret --skip-dirs .local --skip-dirs .agents --skip-dirs .build --exit-code 1 .
    $files = @(Get-ChildItem Core,App,ChatServices -File -Recurse -Filter '*.swift' | ForEach-Object FullName)
    if (!$files.Count) { throw 'No app or core sources found' }
    foreach ($file in $files) {
        $scan = .local/engine/semgrep-core -json_nodots -lang swift -rules tools/semgrep.yml $file | ConvertFrom-Json
        if ($scan.errors.Count -or $scan.results.Count -or $scan.paths.scanned.Count -ne 1) {
            throw "Semgrep reported findings or incomplete coverage for $file"
        }
    }
    Copy-Item tools/semgrep-windows.lock .local/requirements.txt -Force
    .local/bin/osv-scanner scan source --offline -L .local/requirements.txt
} finally { Pop-Location }
