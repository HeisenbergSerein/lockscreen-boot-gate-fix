#!/system/bin/sh
# 锁屏开机握手修复（主题层）：手动点 Action 才跑一次。零自启动/常驻/唤醒/联网/挂载。
# 点一次装：写 /data/system/theme/framework-res（zip，theme_values 一行整数 5000->30000）。
# 再点一次卸：恢复备份或删文件。换主题可能清掉，换完重跑本工具。
DIR=${0%/*}; [ "$DIR" = "$0" ] && DIR=.
T=/data/system/theme/framework-res
REF=/data/system/theme/com.android.systemui
B="$DIR/framework-res.bak"
P="$DIR/framework-res.payload"
N=config_keyguardDrawnTimeoutOnBoot
SHA=f2b897af157d056af68965793abffcb35e482b7350498231eb5984b4133410d8
say() { printf '%s\n' "$*"; }
die() { say "[中止] $*"; exit 1; }
installed() { [ -f "$T" ] && grep -aq "$N\"[^>]*>30000<" "$T"; }
pm path org.mitnc.plugindelay >/dev/null 2>&1 && say '[信息] plugindelay 已装（只查状态，不动它）' || say '[信息] plugindelay 未装'

# 原子安装 $1 到 $T：权限/属主/上下文照主题目录现有文件规格
install_file() {
	tmp="$T.tmp.$$"
	cp "$1" "$tmp" || die '复制失败，未改动原文件'
	own=$(stat -c %u:%g "$REF" 2>/dev/null); [ -n "$own" ] || own=system_theme:system_theme
	chown "$own" "$tmp" 2>/dev/null || say '[警告] chown 失败，继续'
	chmod 755 "$tmp" 2>/dev/null
	ctx=$(stat -c %C "$REF" 2>/dev/null)
	case "$ctx" in u:object_r:theme_data_file:*) ;; *) ctx='u:object_r:theme_data_file:s0:c512,c768' ;; esac
	chcon "$ctx" "$tmp" 2>/dev/null || say '[警告] chcon 失败，继续'
	mv "$tmp" "$T" || die '替换失败'
	sync
}

if installed; then
	if [ -f "$B" ]; then
		install_file "$B" && rm -f "$B"
		say '[已卸载] 已恢复安装前的 framework-res 备份'
	else
		rm -f "$T" && sync
		say '[已卸载] 已删除 framework-res，恢复原厂'
	fi
	say '重启后生效：开机等锁屏回到原厂 5 秒。'
	exit 0
fi

[ -d /data/system/theme ] || die '/data/system/theme 不存在'
[ -e /data/system/theme_config/theme_disable ] && die '主题机制被禁用（theme_disable 存在），修复不会生效，未写入'
[ -f "$P" ] || die 'payload 缺失'
set -- $(sha256sum "$P" 2>/dev/null); [ "$1" = "$SHA" ] || die 'payload 校验失败，未写入'

if [ -f "$T" ]; then
	# 已有外来 framework-res：备份后合并一行，不覆盖其他主题值
	BB=/data/adb/ksu/bin/busybox
	unzip_cmd() { if command -v unzip >/dev/null 2>&1; then unzip "$@"; elif [ -x "$BB" ]; then "$BB" unzip "$@"; else return 127; fi; }
	zip_cmd() { if command -v zip >/dev/null 2>&1; then zip "$@"; elif [ -x "$BB" ]; then "$BB" zip "$@"; else return 127; fi; }
	cp "$T" "$B" || die '备份失败，未写入'
	W="$DIR/.merge.$$"; rm -rf "$W"; mkdir -p "$W/nightmode" || die '临时目录失败，未写入'
	unzip_cmd -o -q "$T" -d "$W" || { rm -rf "$W"; die '现有 framework-res 解包失败，未写入（备份已留）'; }
	for f in theme_values.xml nightmode/theme_values.xml; do
		if [ -f "$W/$f" ]; then
			if grep -q "$N" "$W/$f"; then
				sed -i "s|\(name=\"$N\"[^>]*>\)[^<]*<|\130000<|" "$W/$f"
			elif grep -q '</MIUI_Theme_Values>' "$W/$f"; then
				sed -i "s|</MIUI_Theme_Values>|    <integer name=\"$N\" package=\"android\">30000</integer></MIUI_Theme_Values>|" "$W/$f"
			else
				rm -rf "$W"; die "现有 $f 结构不认识，未写入（备份已留）"
			fi
		else
			unzip_cmd -p "$P" theme_values.xml > "$W/$f" || { rm -rf "$W"; die 'payload 提取失败，未写入（备份已留）'; }
		fi
	done
	( cd "$W" && zip_cmd -0 -q -r "$W.zip" . ) || { rm -rf "$W" "$W.zip"; die '合并打包失败（无 zip 工具？），未写入（备份已留）'; }
	grep -aq "$N\"[^>]*>30000<" "$W.zip" || { rm -rf "$W" "$W.zip"; die '合并结果校验失败，未写入（备份已留）'; }
	install_file "$W.zip"
	rm -rf "$W" "$W.zip"
	say '[已安装] 已合并写入现有 framework-res，原文件备份在模块目录'
else
	install_file "$P"
	say '[已安装] 已写入 /data/system/theme/framework-res'
fi

installed || die '读回校验失败：整数不在文件中，请再点一次卸载恢复'
ls -lZ "$T"
say '开机等锁屏上限 5 秒 -> 30 秒，锁屏画好立刻撤动画、不等满。'
say '现在重启验收：不露桌面、盲点打不开应用、锁屏画好即显示（不等满 30 秒）。'
say '换主题/恢复默认后若又漏桌面，重跑本工具一次即可。再点一次本工具 = 卸载恢复。'
