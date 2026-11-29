#!/system/bin/sh
# 卸载时：用备份还原被修改过的原始资源包
KEYDIR=/data/adb/nofog
if [ -f "$KEYDIR/backup_map.txt" ]; then
  while IFS='|' read -r b o; do
    if [ -f "$b" ] && [ -n "$o" ]; then
      cat "$b" > "$o" 2>/dev/null
    fi
  done < "$KEYDIR/backup_map.txt"
fi
rm -f "$KEYDIR/backup_map.txt"
