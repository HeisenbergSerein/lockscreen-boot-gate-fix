#!/system/bin/sh
# 卸载模块时删除 RRO，幂等、恒 exit 0 不阻断卸载。
# 只删哈希等于 payload 的文件，走查门（snapshot/verity/config.xml/同名异物）。
# 删除后重启退回原厂 5 秒。主题层文件不在此处理（模块页面可移除）。
DIR=${0%/*}; [ "$DIR" = "$0" ] && DIR=/data/adb/modules/lockscreen-boot-gate-fix
DEST_DIR=/mnt/vendor/mi_ext/product/overlay
DEST=$DEST_DIR/BootGateOverlay.apk
MNT=/mnt/vendor/mi_ext
SHA=bd578a8468084f26889dc22d9b24033a2d3f1f386c73a298717e1be64ce119ac
say() { printf '%s\n' "$*"; }
hash_of() { set -- $(sha256sum "$1" 2>/dev/null); echo "$1"; }
[ -f "$DEST" ] || { say '[卸载] RRO 文件不存在，无需删除'; exit 0; }
if [ "$(hash_of "$DEST")" != "$SHA" ]; then
	say '[卸载] 落点文件哈希不符（非本模块写入），不动它'
	exit 0
fi
if command -v snapshotctl >/dev/null 2>&1; then
	snapshotctl dump 2>/dev/null | grep -qi 'Update state: none' \
		|| { say '[卸载] snapshot 非 none，未删除；合并完成后手动删除 '"$DEST"; exit 0; }
fi
if ls /dev/block/mapper 2>/dev/null | grep -qi verity; then
	say '[卸载] 检测到 verity 设备，未删除'
	exit 0
fi
for c in "$DEST_DIR/config/config.xml" /product/overlay/config/config.xml; do
	[ -e "$c" ] && { say "[卸载] 存在 overlay 登记配置 $c，未删除"; exit 0; }
done
if mount -o remount,rw "$MNT" 2>/dev/null || mount -o remount,rw /product 2>/dev/null; then
	if rm -f "$DEST"; then
		sync
		say '[卸载] 已删除 RRO，重启后退回原厂 5 秒'
	else
		say '[卸载] 删除失败，文件仍在'
	fi
	mount -o remount,ro "$MNT" 2>/dev/null || mount -o remount,ro /product 2>/dev/null
else
	say '[卸载] remount rw 失败，未删除'
fi
exit 0
