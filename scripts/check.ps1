# Run with PowerShell 7 from a fresh shell after installing Swift.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Push-Location (Split-Path $PSScriptRoot)
try {
    swift --version
    swift-format lint --strict --recursive App Core Tests UITests
    swiftc -frontend -parse (Get-ChildItem App,Core,UITests -Recurse -Filter *.swift).FullName
    foreach ($configuration in 'debug','release') {
        # Swift 6.4.4 on Windows can silently discover no optimized tests under Swift Build.
        $flags = @()
        if ($IsWindows -and $configuration -eq 'release') {
            $flags = @('--build-system','native','--scratch-path','.build/native')
        }
        swift test -c $configuration @flags 2>&1 | Tee-Object -Variable transcript
        $summary = ($transcript | Out-String) -replace '\x1B\[[0-9;]*m',''
        if ($LASTEXITCODE -ne 0 -or $summary -notmatch 'Test run with (\d+) tests? in .*passed' -or [int]$Matches[1] -lt 11) {
            throw "Missing or failed Swift tests in $configuration"
        }
    }
    if ($IsWindows) {
        .local/bin/gitleaks git --redact .
        foreach ($target in 'App','Core','UITests','Tests','tools','scripts','docs','Package.swift') {
            .local/bin/gitleaks dir --redact $target
        }
        .local/bin/trivy fs --disable-telemetry --offline-scan --scanners secret --skip-dirs .local --skip-dirs .agents --skip-dirs .build --exit-code 1 .
        $files = @(Get-ChildItem Core -File -Recurse -Filter '*.swift' | ForEach-Object FullName)
        if (!$files.Count) { throw 'No core sources found' }
        foreach ($file in $files) {
            $scan = .local/engine/semgrep-core -json_nodots -lang swift -rules tools/semgrep.yml $file | ConvertFrom-Json
            if ($scan.errors.Count -or $scan.results.Count -or $scan.paths.scanned.Count -ne 1) {
                throw "Semgrep reported findings or incomplete coverage for $file"
            }
        }
        Copy-Item tools/semgrep-windows.lock .local/requirements.txt -Force
        .local/bin/osv-scanner scan source --offline -L .local/requirements.txt
    }
} finally {
    Pop-Location
}
