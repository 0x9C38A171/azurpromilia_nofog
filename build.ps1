# 用 wslc + mojo 容器 + aarch64-musl 交叉工具链构建 nofog(aarch64 静态 ELF)
# 用法:  pwsh ./build.ps1
# 密钥：构建时从 .env 的 AZUR_BUNDLE_KEY 读取，经 -D M0..M15 注入；源码/仓库不含密钥。
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$img  = 'glcr.b-data.ch/mojo/base:1.2.0'

if (-not (Test-Path "$root\toolchain\aarch64-linux-musl-cross\bin\aarch64-linux-musl-gcc")) {
    Write-Host "缺少 aarch64-musl 工具链，请先下载解压到 toolchain/："
    Write-Host "  https://musl.cc/aarch64-linux-musl-cross.tgz"
    exit 1
}

$defs = (& python "$root\tools\gen_defs.py")
if ($LASTEXITCODE -ne 0 -or -not $defs) { Write-Host "生成 -D 失败：请在 .env 配置 AZUR_BUNDLE_KEY"; exit 1 }

$bash = "set -e; mojo build --target-triple aarch64-unknown-linux-gnu --target-cpu cortex-a72 $defs --emit object -I src -o src/nofog.o src/nofog.mojo; toolchain/aarch64-linux-musl-cross/bin/aarch64-linux-musl-gcc -static -O2 -s -o src/nofog src/runner.c src/nofog.o; file src/nofog"
wslc run --rm -v "${root}:/work" -w /work $img bash -lc $bash

Copy-Item "$root\src\nofog" "$root\module\bin\nofog" -Force
Write-Host "OK -> module/bin/nofog"
