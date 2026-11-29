#!/system/bin/sh
# Magisk / KernelSU 模块安装脚本
SKIPUNZIP=0

ui_print "- 蓝色星原 国服 · 反人物虚化 (NoFog)"
ui_print "- 主逻辑：Mojo 交叉编译的 aarch64 二进制"

[ "$ARCH" = "arm64" ] || abort "! 仅支持 arm64（当前: $ARCH）"

BIN="$MODPATH/bin/nofog"
set_perm "$BIN" 0 0 0755

ui_print "- 二进制自检"
if "$BIN" selftest >/dev/null 2>&1; then
  ui_print "- 自检通过"
else
  ui_print "! 自检失败（该设备无法运行此二进制）"
fi

KEYDIR=/data/adb/nofog
mkdir -p "$KEYDIR/backup" 2>/dev/null
chmod 0700 "$KEYDIR" 2>/dev/null

KEY=""
[ -f "$KEYDIR/key.hex" ] && KEY=$(tr -d ' \t\r\n' < "$KEYDIR/key.hex")
case "$KEY" in *[!0-9a-fA-F]*) KEY="";; esac
[ ${#KEY} -eq 32 ] || KEY=""

# 仅安装时打一次补丁；不做开机自动重打（资源包基本不变）
rm -f "$KEYDIR/auto" 2>/dev/null

ui_print "- 开始应用预计算补丁包（命中缓存版本则秒应用；版本变化则自动扫描补丁；请确保游戏已完全退出）"
MODDIR="$MODPATH"
export MODDIR
. "$MODPATH/apply.sh"

ui_print "- 完成。仅在安装时打一次补丁；游戏更新后如需恢复，重新安装本模块或手动运行 apply.sh。"
