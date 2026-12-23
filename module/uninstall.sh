#!/system/bin/sh
# 卸载模块时恢复原厂，幂等、失败不阻断卸载（恒 exit 0）。
# 有备份且我们的写入仍在位才恢复备份；无备份且文件哈希等于 payload 才删；
# 其余（含 30000 但有其他主题值、或换主题后的外来文件）只报告不动。
DIR=${0%/*}; [ "$DIR" = "$0" ] && DIR=/data/adb/modules/lockscreen-boot-gate-fix
T=/data/system/theme/framework-res
REF=/data/system/theme/com.android.systemui
B=/data/adb/lockscreen-boot-gate-fix/framework-res.bak
N=config_keyguardDrawnTimeoutOnBoot
SHA=f2b897af157d056af68965793abffcb35e482b7350498231eb5984b4133410d8
say() { printf '%s\n' "$*"; }
[ -f "$T" ] || { say '[卸载] framework-res 不存在，无需恢复'; exit 0; }
if [ -f "$B" ]; then
	if grep -aq "$N\"[^>]*>30000<" "$T"; then
		tmp="$T.tmp.$$"
		if cp "$B" "$tmp"; then
			own=$(stat -c %u:%g "$REF" 2>/dev/null); [ -n "$own" ] || own=system_theme:system_theme
			chown "$own" "$tmp" 2>/dev/null; chmod 755 "$tmp" 2>/dev/null
			ctx=$(stat -c %C "$REF" 2>/dev/null)
			case "$ctx" in u:object_r:theme_data_file:*) ;; *) ctx='u:object_r:theme_data_file:s0:c512,c768' ;; esac
			chcon "$ctx" "$tmp" 2>/dev/null
			if mv "$tmp" "$T"; then rm -f "$B"; say '[卸载] 已恢复安装前备份'; else rm -f "$tmp"; say '[卸载] 恢复备份失败，文件未动'; fi
		else
			say '[卸载] 恢复备份失败，文件未动'
		fi
	else
		say '[卸载] 当前文件已非本模块写入（换主题），不动它；备份保留在 /data/adb/lockscreen-boot-gate-fix/'
	fi
else
	set -- $(sha256sum "$T" 2>/dev/null)
	if [ "$1" = "$SHA" ]; then
		rm -f "$T" && say '[卸载] 已删除本模块写入的 framework-res，恢复原厂'
	else
		say '[卸载] 文件非本模块原样写入（可能含其他主题值），只报告不动'
	fi
fi
sync
exit 0
