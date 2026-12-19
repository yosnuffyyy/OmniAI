param([string]$Python = 'python')
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Push-Location (Split-Path $PSScriptRoot)
try {
    New-Item -ItemType Directory -Force .local/bin,.local/engine,.local/downloads | Out-Null
    foreach ($tool in (Get-Content tools/manifest.json -Raw | ConvertFrom-Json)) {
        $file = Join-Path .local/downloads ([IO.Path]::GetFileName($tool.url))
        if (!(Test-Path $file)) { curl.exe --fail --location --silent --show-error $tool.url -o $file }
        if ((Get-FileHash $file).Hash -ne $tool.sha256) { throw "Hash mismatch for $file" }
        if ($file.EndsWith('.zip')) {
            $folder = ".local/downloads/$($tool.name)-$($tool.version)"
            Expand-Archive $file $folder -Force
            Copy-Item "$folder/*.exe" .local/bin -Force
        } else {
            Copy-Item $file .local/bin/osv-scanner.exe -Force
        }
    }
    # Extract only native binaries. Do not resolve or execute the Python CLI dependencies.
    & $Python -m pip download --require-hashes --only-binary=:all: --no-deps -r tools/semgrep-windows.lock -d .local/downloads
    $wheel = Get-Item .local/downloads/semgrep-1.190.0-*-win_amd64.whl
    if ($wheel.Count -ne 1 -or !(Get-Content tools/semgrep-windows.lock -Raw).Contains((Get-FileHash $wheel).Hash.ToLowerInvariant())) {
        throw 'Unexpected Semgrep archive'
    }
    Expand-Archive $wheel.FullName .local/downloads/semgrep -Force
    Copy-Item .local/downloads/semgrep/semgrep-1.190.0.data/purelib/semgrep/bin/*.dll,.local/downloads/semgrep/semgrep-1.190.0.data/purelib/semgrep/bin/semgrep-core.exe .local/engine -Force
    .local/engine/semgrep-core -version
    .local/bin/gitleaks --version
    .local/bin/trivy --version
    .local/bin/osv-scanner --version
    Copy-Item tools/semgrep-windows.lock .local/requirements.txt -Force
    .local/bin/osv-scanner scan source --offline-vulnerabilities --download-offline-databases -L .local/requirements.txt
} finally {
    Pop-Location
}
