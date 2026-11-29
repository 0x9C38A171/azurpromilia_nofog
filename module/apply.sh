#!/system/bin/sh
# nofog apply —— 混合模式：
#  1) 游戏资源版本 == packs/VERSION  → 用预计算 .nfp 秒应用（零解密/零重压）
#  2) 版本变了(或缓存缺)           → 调 nofog autopatch 自己扫描+补丁（版本无关，较慢）
MODDIR=${MODDIR:-${0%/*}}
BIN="$MODDIR/bin/nofog"
[ -x "$BIN" ] || BIN=/data/adb/modules/nofog_azurpromilia_cn/bin/nofog
KEYDIR=/data/adb/nofog
mkdir -p "$KEYDIR/backup" 2>/dev/null; chmod 0700 "$KEYDIR" 2>/dev/null
say(){ if command -v ui_print >/dev/null 2>&1; then ui_print "$1"; else echo "$1"; fi; }
[ -x "$BIN" ] || { say "! nofog 二进制缺失: $BIN"; return 1 2>/dev/null || exit 1; }

KEY=""
[ -f "$KEYDIR/key.hex" ] && KEY=$(tr -d ' \t\r\n' < "$KEYDIR/key.hex")
case "$KEY" in *[!0-9a-fA-F]*) KEY="";; esac
[ ${#KEY} -eq 32 ] || KEY=""

PKG=com.manjuu.promilia
EXT=/storage/emulated/0/Android/data/$PKG/files/.res
PACKDIR="$MODDIR/packs"
VERFILE="$PACKDIR/VERSION"
MANDIR="$EXT/default_package/ManifestFiles"

# 读取游戏资源版本号（ManifestFiles/ *_<ver>.bytes 里的数字）
curver=""
for f in "$MANDIR"/*.bytes; do
  b=$(basename "$f" 2>/dev/null); [ -n "$b" ] || continue
  case "$b" in
    *_*.bytes) v=${b##*_}; v=${v%.bytes}; case "$v" in [0-9]*) curver="$v";; esac;;
  esac
done
[ -n "$curver" ] || curver="unknown"
packver=""; [ -f "$VERFILE" ] && packver=$(tr -d ' \r\n' < "$VERFILE")
say "- nofog: 游戏资源版本=$curver 缓存版本=${packver:-无}"

has_packs=0
for p in "$PACKDIR"/*.nfp; do [ -f "$p" ] && has_packs=1 && break; done

if [ "$has_packs" = "1" ] && [ -n "$packver" ] && [ "$curver" = "$packver" ]; then
  # ---- 缓存快速路径：应用预计算补丁包 ----
  say "- 命中缓存版本 → 应用预计算补丁包（零解密/零重压）"
  MAN="$KEYDIR/apply_manifest.txt"
  : > "$MAN" 2>/dev/null || MAN=/data/local/tmp/nofog_apply_manifest.txt
  : > "$MAN"
  got=0; miss=0
  for p in "$PACKDIR"/*.nfp; do
    [ -f "$p" ] || continue
    n=$(basename "$p"); n=${n%.nfp}
    f="$EXT/default_package/BundleFiles/$n"
    if [ -f "$f" ]; then printf '%s\t%s\n' "$f" "$p" >> "$MAN"; got=$((got+1)); else miss=$((miss+1)); fi
  done
  say "- nofog: 待应用=$got 缺包=$miss"
  [ "$got" -eq 0 ] && { say "- 无可应用目标"; rm -f "$MAN"; return 0 2>/dev/null || exit 0; }
  "$BIN" applylist "$MAN"; rc=$?
  rm -f "$MAN" 2>/dev/null
  say "- nofog 完成(缓存) rc=$rc"
  return $rc 2>/dev/null || exit $rc
else
  # ---- 版本不符 → 自己扫描并补丁 ----
  say "- 版本与缓存不符（或缓存缺失）→ 自动扫描并补丁（较慢，请确保游戏已退出）"
  if [ -z "$KEY" ]; then say "! 需要 /data/adb/nofog/key.hex（32位hex）才能自动扫描补丁"; return 0 2>/dev/null || exit 0; fi
  "$BIN" autopatch "$KEY" "$EXT/default_package/BundleFiles"
  rc=$?
  say "- nofog 完成(自动扫描) rc=$rc"
  return $rc 2>/dev/null || exit $rc
fi
