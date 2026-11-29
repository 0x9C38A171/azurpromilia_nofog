# azurpromilia_nofog — 构建步骤（Just）
# 依赖: just, pwsh, wslc(Windows 的 WSL 容器), python(UnityPy/pycryptodome/lz4), aarch64-linux-musl 工具链(见 toolchain/)
# 密钥：构建时从 .env 的 AZUR_BUNDLE_KEY 读取，经 -D M0..M15 注入（源码/仓库不含密钥）
set shell := ["pwsh", "-NoProfile", "-Command"]
set windows-shell := ["pwsh", "-NoProfile", "-Command"]

default:
	@just --list

# 构建构建镜像（内含 mojo + aarch64-musl 工具链）。
# 注意：wslc 的“构建阶段”容器无外网，故先用联网的 run 容器下载 tgz，再离线 build。
image:
	#!pwsh -NoProfile
	$ErrorActionPreference = 'Stop'
	$root = (Get-Location).Path
	if (-not (Test-Path toolchain.tgz)) {
	    wslc run --rm -v "${root}:/work" -w /work glcr.b-data.ch/mojo/base:1.2.0 bash -lc 'curl -fsSL https://musl.cc/aarch64-linux-musl-cross.tgz -o /work/toolchain.tgz'
	}
	wslc build -t nofog-build:1.2.0 .
	Write-Host 'OK -> nofog-build:1.2.0'

# 交叉编译 aarch64 静态二进制 -> module/bin/nofog
build:
	#!pwsh -NoProfile
	$ErrorActionPreference = 'Stop'
	$defs = (& python tools/gen_defs.py)
	if ($LASTEXITCODE -ne 0 -or -not $defs) { throw 'gen_defs 失败：需在 .env 配置 AZUR_BUNDLE_KEY' }
	$root = (Get-Location).Path
	$img = 'nofog-build:1.2.0'
	$bash = "set -e; mojo build --target-triple aarch64-unknown-linux-gnu --target-cpu cortex-a72 $defs --emit object -I src -o src/nofog.o src/nofog.mojo; /opt/aarch64-linux-musl-cross/bin/aarch64-linux-musl-gcc -static -O2 -s -o src/nofog src/runner.c src/nofog.o; file src/nofog"
	wslc run --rm -v "${root}:/work" -w /work $img bash -lc $bash
	New-Item -ItemType Directory -Force module/bin | Out-Null
	Copy-Item src/nofog module/bin/nofog -Force
	Write-Host 'OK -> module/bin/nofog'

# x86 自测（容器内构建 x86 版并运行 selftest）
selftest:
	#!pwsh -NoProfile
	$defs = (& python tools/gen_defs.py)
	if ($LASTEXITCODE -ne 0 -or -not $defs) { throw 'gen_defs 失败：需在 .env 配置 AZUR_BUNDLE_KEY' }
	$root = (Get-Location).Path
	$bash = "set -e; mojo build $defs --emit object -I src -o src/nofog.o src/nofog.mojo; gcc -O2 -o src/nofog_x86 src/runner.c src/nofog.o -lm -lpthread; ./src/nofog_x86 selftest"
	wslc run --rm -v "${root}:/work" -w /work glcr.b-data.ch/mojo/base:1.2.0 bash -lc $bash

# 打包模块 zip -> dist/nofog-cn-<version>.zip（排除内部备份目录）
module version="1.0.2":
	#!pwsh -NoProfile
	$ErrorActionPreference = 'Stop'
	$rel = Join-Path $env:TEMP ('nofog_mod_' + [guid]::NewGuid())
	robocopy module $rel /E /XD packs_v2bak packs_goodbak /NFL /NDL /NJH /NJS /NP | Out-Null
	New-Item -ItemType Directory -Force dist | Out-Null
	$zip = "dist/nofog-cn-{{version}}.zip"
	Compress-Archive -Path (Join-Path $rel '*') -DestinationPath $zip -Force
	Write-Host "OK -> $zip"

# 生成预计算补丁包：just packs <srcdir> <outdir>
packs src out:
	#!pwsh -NoProfile
	$ErrorActionPreference = 'Stop'
	New-Item -ItemType Directory -Force '{{out}}' | Out-Null
	Get-ChildItem '{{src}}/*.r' | ForEach-Object {
	    $tmp = Join-Path $env:TEMP ('nf_' + [guid]::NewGuid())
	    New-Item -ItemType Directory -Force $tmp | Out-Null
	    python tools/patch_v2.py $_.FullName $tmp
	    $pat = Join-Path $tmp $_.Name
	    if (Test-Path $pat) { python tools/packtool.py $_.FullName $pat (Join-Path '{{out}}' ($_.Name + '.nfp')) }
	    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
	}

# 清理构建产物
clean:
	#!pwsh -NoProfile
	Remove-Item src/nofog.o, src/nofog, src/nofog_x86, dist -Recurse -Force -ErrorAction SilentlyContinue
