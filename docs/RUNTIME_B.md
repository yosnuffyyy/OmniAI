# OmniCode B · experimental

B1 runs two fixed modules (text filters and PocketPy) in [WAMR 2.4.6](https://github.com/wasm-micro-runtime/wasm-micro-runtime/releases/tag/WAMR-2.4.6). Normal Release builds have no interpreter dependency. For an experimental arm64 iOS simulator build on a Mac, run `PHONE=compact bash scripts/check-apple.sh` with Xcode 16.4 and iOS 18.5 installed. The script first builds Release without B and adds the static interpreter and OMNI_B flag to the simulator test build. See the Apple workflow for the larger profile.

## Boundaries

- Swift parses a fixed grammar against approved project text. It implements cd, pwd, ls, find, echo, byte sort (including -r), uniq -c, single ASCII delimiter cut -d CHAR -f N, ASCII tr a-z A-Z and the reverse and up to four pipeline stages. Paths refer only to indexed text. The guest implements cat, head, tail, literal grep, adjacent uniq and wc with ASCII whitespace. Counts are unpadded. Filters preserve missing final newlines. No globbing, substitutions, redirects, subprocesses, shell scripts or external modules.
- Each guest invocation receives a new instance. The only delegated WASI Preview 1 functions are single-vector fd_read on descriptor 0 and fd_write on descriptor 1, backed by bounded memory. No environment, directories, network or credential objects are supplied. For the text guest the first line of input is a filter selector and optional argument. The rest is raw text.
- 512 command bytes, 32 KiB stage input/output, 256 pattern bytes, 1,000 requested lines, 4,096 sort rows, text filter limits of 192 KiB fixed guest linear memory, 2 MiB interpreter allocator pool, 24 million metered instructions per invocation. These are configuration limits, not total process memory measurements. Stop discards results and prevents later stages. A running synchronous filter returns or hits its instruction cap. The three-second pipeline deadline is checked between stages. The history holds eight results and clears on revocation or inactivity.
- In-process interpretation is a capability boundary, not a separate OS sandbox. Guest images are fixed. Python interprets user source inside the second image. Native bridge review and physical device testing remain release gates.

## Reproduction and provenance

`scripts/build-b.sh` verifies the WAMR source archive and fixed module against SHA-256 pins before building. Only upstream core and build scripts are extracted. Classic interpretation uses software bounds checks. JIT, AOT, built-in libc, general WASI and guest threading are disabled. The project uses the upstream [Apache license with LLVM exception](https://github.com/wasm-micro-runtime/wasm-micro-runtime/blob/WAMR-2.4.6/LICENSE). Retain applicable license and third-party notices and recheck advisories before distributing artifacts. No installer or project-supplied build script runs in the app.

Rebuild the guest with Clang 21.1.6 and wasm-ld from the repository root.

```sh
clang --target=wasm32-wasi -Oz -fno-builtin -nostdlib '-Wl,--no-entry' '-Wl,--strip-all' '-Wl,--initial-memory=196608' '-Wl,--max-memory=196608' -o RuntimeB/filter.wasm RuntimeB/filter.c
```

## Comparison

The Linux comparison job measures identical filter logic under WAMR and an i386 Linux executable running under [QEMU user mode](https://www.qemu.org/docs/master/user/main.html). The job summary publishes matched cases, median cold-launch time including the launcher and maximum process RSS. The fixture is 16 KiB and includes multibyte text. The comparison excludes interactive shells, package installation, Git, Python and general language tools.

B2 is a Linux-only compatibility probe. QEMU translates guest system calls to the host and uses dynamic translation. It provides no isolation guarantee here. Only the bundled synthetic fixture runs, with a temporary working directory, minimal environment and per-case timeout. [QEMU licensing](https://www.qemu.org/docs/master/about/license.html) is GPLv2 with component-specific terms. [iSH](https://github.com/ish-app/ish/blob/master/LICENSE.md) uses x86 userspace emulation and has GPL and additional iOS terms. No iSH code is linked. Keep both routes experimental pending device measurements and legal review.

### Initial measurement

[Linux comparison job 156426653069](https://github.com/yosnuffyyy/OmniAI/actions/runs/50693735567/job/156426653069) exercised nine identical fixtures on Ubuntu 24.04. WAMR matched 9/9 with a 4.72 ms median including startup and 4,492 KiB peak RSS. QEMU i386 8.2.2 matched 9/9 with 13.92 ms and 8,652 KiB. This single run favors continuing the bounded B1 prototype for text utilities. It does not establish general Linux compatibility, a production runtime choice or device resource costs.

## Python and packages

Use `python` or `python3` followed by a project .py file or `-c 'print(42)'` as the first stage. File runs require approval of the displayed snapshot. Output can feed text filters. Exceptions stop the pipeline with status 1. Clock calls return zero. This is a Python 3 subset without CPython compatibility, pip, PyPI, native extensions or arbitrary project imports.

Use Packages or `pkg list`, `pkg install omnistats@1.0.0` and `pkg remove omnistats`. An omitted version selects the bundled pin. The three optional modules (omnistats, omnitext and omniunits) are compiled into the image. Choices are project metadata, outside Git. Explicit Library save persists them. No installation scripts run.

The request starts with a one-byte module mask followed by up to 32 KiB of source. The 32 KiB response includes one status byte. Per invocation limits are 8 MiB linear memory, a 16 MiB runtime pool, 256 KiB interpreter stack and 120 million instructions. Node checks the two imports and executes synthetic cases. The Linux probe repeats them in WAMR and checks loop termination and recovery. The earlier comparison below the filter build instructions covers only text filters.

To reproduce on Windows with Clang 21.1.6 and wasm-ld, place pocketpy.c and pocketpy.h from [PocketPy v2.2.1](https://github.com/pocketpy/pocketpy/releases/tag/v2.2.1) and wasi-sysroot-27.0.tar.gz and libclang_rt-27.0.tar.gz from [WASI SDK 27](https://github.com/WebAssembly/wasi-sdk/releases/tag/wasi-sdk-27) in .local/pyguest. Run scripts/build-python.ps1 to check SHA-256, compile and compare, then `node RuntimeB/check-python.cjs`. Upstream clock deprecation warnings are expected.
