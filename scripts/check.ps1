# Run with PowerShell 7 from a fresh shell after installing Swift.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Push-Location (Split-Path $PSScriptRoot)
try {
    swift --version
    swift-format lint --strict --recursive App AppTests ChatServices Core Tests UITests
    swiftc -frontend -parse (Get-ChildItem App,AppTests,ChatServices,Core,UITests -Recurse -Filter *.swift).FullName
    foreach ($configuration in 'debug','release') {
        # Swift 6.4.4 on Windows can silently discover no optimized tests under Swift Build.
        $flags = @()
        if ($IsWindows -and $configuration -eq 'release') {
            $flags = @('--build-system','native','--scratch-path','.build/native')
        }
        swift test -c $configuration @flags 2>&1 | Tee-Object -Variable transcript
        $summary = ($transcript | Out-String) -replace '\x1B\[[0-9;]*m',''
        if ($LASTEXITCODE -ne 0 -or $summary -notmatch 'Test run with (\d+) tests? in .*passed' -or [int]$Matches[1] -lt 41) {
            throw "Missing or failed Swift tests in $configuration"
        }
    }
    if ($IsWindows) {
        & ./scripts/scan.ps1
    }
} finally {
    Pop-Location
}
