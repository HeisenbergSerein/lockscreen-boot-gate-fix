#!/system/bin/sh
# 即修即走：卸载清工具残留（备份/死锁/临时文件），只留修复本身（RRO 文件）。
# 活锁不删：等 5 秒仍活则保留并报告。overlay 临时残留确有才查门 remount 删除，
# 无残留不 remount。恒 exit 0，清理失败报告具体残留路径。
# 恢复原厂顺序：先在模块页面点「移除修复（恢复原厂）」，再卸载模块。
ID=lockscreen-boot-gate-fix
DIR=${0%/*}; [ "$DIR" = "$0" ] && DIR=.
LOCK=/data/adb/$ID.lock
LEFT=''
left() { LEFT="$LEFT $1"; }

rm -rf "/data/adb/$ID" 2>/dev/null
[ -e "/data/adb/$ID" ] && left "/data/adb/$ID"

# 锁：无 PID 或 PID 已死才删；活锁短暂等待，超时保留报告
if [ -e "$LOCK" ]; then
	pid=$(cat "$LOCK/pid" 2>/dev/null)
	case "$pid" in ''|*[!0-9]*) pid='' ;; esac
	n=0
	while [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && [ "$n" -lt 5 ]; do
		sleep 1; n=$((n+1))
	done
	if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
		left "$LOCK（锁主 $pid 仍在运行）"
	else
		rm -rf "$LOCK" 2>/dev/null
		[ -e "$LOCK" ] && left "$LOCK"
	fi
fi

# 模块目录临时文件：当前目录与 modules/modules_update 同 id 目录
for d in "$DIR" "/data/adb/modules/$ID" "/data/adb/modules_update/$ID"; do
	[ -d "$d" ] || continue
	rm -rf "$d"/.merge.* "$d"/.crcprobe.* "$d"/*.cd "$d"/.cd 2>/dev/null
	for f in "$d"/.merge.* "$d"/.crcprobe.* "$d"/*.cd; do
		[ -e "$f" ] && left "$f"
	done
done
rm -f /data/system/theme/framework-res.tmp.* 2>/dev/null
for f in /data/system/theme/framework-res.tmp.*; do
	[ -e "$f" ] && left "$f"
done

# overlay 分区临时残留：确有才查门 + remount 删除；无残留不 remount
DEST_DIR=/mnt/vendor/mi_ext/product/overlay
MNT=/mnt/vendor/mi_ext
set -- "$DEST_DIR"/.BootGateOverlay.tmp.*
if [ -e "$1" ]; then
	gate=''
	if command -v snapshotctl >/dev/null 2>&1; then
		snapshotctl dump 2>/dev/null | grep -qi 'Update state: none' \
			|| gate='snapshot 非 none'
	fi
	[ -z "$gate" ] && ls /dev/block/mapper 2>/dev/null | grep -qi verity \
		&& gate='verity dm 设备在位'
	case " $(cat /proc/cmdline 2>/dev/null) " in
		*veritymode=enforcing*) gate='veritymode=enforcing' ;;
	esac
	if [ -n "$gate" ]; then
		left "$DEST_DIR/.BootGateOverlay.tmp.*（查门未过：$gate，未 remount）"
	elif mount -o remount,rw "$MNT" 2>/dev/null || mount -o remount,rw /product 2>/dev/null; then
		rm -f "$DEST_DIR"/.BootGateOverlay.tmp.* 2>/dev/null
		sync
		mount -o remount,ro "$MNT" 2>/dev/null || mount -o remount,ro /product 2>/dev/null \
			|| left "$MNT（恢复只读失败）"
		for f in "$DEST_DIR"/.BootGateOverlay.tmp.*; do
			[ -e "$f" ] && left "$f"
		done
	else
		left "$DEST_DIR/.BootGateOverlay.tmp.*（remount rw 失败）"
	fi
fi

if [ -n "$LEFT" ]; then
	printf '%s\n' "[卸载] 以下残留未能清理：$LEFT"
else
	printf '%s\n' '[卸载] 残留已清（备份目录/锁/临时文件），修复保留：RRO 文件未删，开机等锁屏上限仍为 30 秒。'
fi
printf '%s\n' '[卸载] 要恢复原厂请重装模块后在页面点「移除修复（恢复原厂）」，重启退回 5 秒。'
exit 0
