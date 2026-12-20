# Use Clang 21.1.6 with wasm-ld and the release assets listed in docs/RUNTIME_B.md.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Push-Location (Split-Path $PSScriptRoot)
try {
    $assets = @{
        'pocketpy.c' = '195e4401002afd4ff15d8ece0632bfc6695079e9813baf26f4842b7b8ac3bdd2'
        'pocketpy.h' = '4a761b5891bcdb88a4caba735e05a830ea7db1579e5facd398c155796a0e80a4'
        'wasi-sysroot-27.0.tar.gz' = '7110ac48f5d0b1f6ab67d57aecf52450540dddd790cafdc45f0fdfb429bdab84'
        'libclang_rt-27.0.tar.gz' = '9e0f382110a3cf9196f02432c8f2e54d151515de36f9311c8c16073f6e6b16d3'
    }
    foreach ($name in $assets.Keys) {
        if ((Get-FileHash ".local/pyguest/$name").Hash -ne $assets[$name]) { throw "Digest mismatch for $name" }
        if ($name.EndsWith('.tar.gz')) { tar -xf ".local/pyguest/$name" -C .local/pyguest }
    }
    clang --target=wasm32-wasip1 --sysroot=.local/pyguest/wasi-sysroot-27.0 -I.local/pyguest -std=gnu11 -Oz -DNDEBUG -DPK_ENABLE_OS=0 -DPK_ENABLE_DETERMINISM=1 -ffunction-sections -fdata-sections -mno-bulk-memory -mno-reference-types -c .local/pyguest/pocketpy.c -o .local/pyguest/pocketpy.o
    clang --target=wasm32-wasip1 --sysroot=.local/pyguest/wasi-sysroot-27.0 -I.local/pyguest -std=gnu11 -Oz -DNDEBUG -DPK_ENABLE_OS=0 -DPK_ENABLE_DETERMINISM=1 -ffunction-sections -fdata-sections -mno-bulk-memory -mno-reference-types -nostdlib '-Wl,--no-entry' '-Wl,--compress-relocations' '-Wl,--strip-all' '-Wl,--initial-memory=8388608' '-Wl,--max-memory=8388608' '-Wl,-z,stack-size=524288' RuntimeB/python.c .local/pyguest/pocketpy.o -lc .local/pyguest/libclang_rt-27.0/wasm32-unknown-wasip1/libclang_rt.builtins.a -o .local/pyguest/python.wasm '-Wl,--wrap=__wasi_clock_time_get' '-Wl,--wrap=__wasi_fd_close' '-Wl,--wrap=__wasi_fd_fdstat_get' '-Wl,--wrap=__wasi_fd_prestat_get' '-Wl,--wrap=__wasi_fd_prestat_dir_name' '-Wl,--wrap=__wasi_fd_seek' '-Wl,--wrap=__wasi_proc_exit'
    if ((Get-FileHash .local/pyguest/python.wasm).Hash -ne (Get-FileHash RuntimeB/python.wasm).Hash) {
        throw 'Guest differs from the checked-in image. Review before updating.'
    }
    Write-Output 'Python guest matches checked-in image.'
} finally {
    Pop-Location
}
