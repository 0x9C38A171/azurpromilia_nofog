# 用构建镜像 nofog-build:1.2.0（内含 mojo + aarch64-linux-musl 工具链）编译 nofog(aarch64 静态 ELF)
# 用法:  pwsh ./build.ps1      （镜像缺失时先: just image  或 wslc build -t nofog-build:1.2.0 .）
# 密钥：构建时从 .env 的 AZUR_BUNDLE_KEY 读取，经 -D M0..M15 注入；源码/仓库不含密钥。
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$img  = 'nofog-build:1.2.0'

$defs = (& python "$root\tools\gen_defs.py")
if ($LASTEXITCODE -ne 0 -or -not $defs) { Write-Host "生成 -D 失败：请在 .env 配置 AZUR_BUNDLE_KEY"; exit 1 }

$bash = "set -e; mojo build --target-triple aarch64-unknown-linux-gnu --target-cpu cortex-a72 $defs --emit object -I src -o src/nofog.o src/nofog.mojo; /opt/aarch64-linux-musl-cross/bin/aarch64-linux-musl-gcc -static -O2 -s -o src/nofog src/runner.c src/nofog.o; file src/nofog"
wslc run --rm -v "${root}:/work" -w /work $img bash -lc $bash

Copy-Item "$root\src\nofog" "$root\module\bin\nofog" -Force
Write-Host "OK -> module/bin/nofog"
