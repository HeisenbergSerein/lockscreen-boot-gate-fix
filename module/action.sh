#!/system/bin/sh
# 锁屏开机握手修复（主题层）：手动点 Action 才跑一次。零自启动/常驻/唤醒/联网/挂载。
# 检测+修复：生效中只报告不重写；失效/未装（含换主题清掉）才写
# /data/system/theme/framework-res（zip，theme_values 一行整数 5000->30000）。
# 卸载恢复由 uninstall.sh 在卸载模块时执行，Action 不再承担卸载。
DIR=${0%/*}; [ "$DIR" = "$0" ] && DIR=.
DIR=$(cd "$DIR" 2>/dev/null && pwd) || DIR=.
T=/data/system/theme/framework-res
REF=/data/system/theme/com.android.systemui
B=/data/adb/lockscreen-boot-gate-fix/framework-res.bak
P="$DIR/framework-res.payload"
N=config_keyguardDrawnTimeoutOnBoot
SHA=f2b897af157d056af68965793abffcb35e482b7350498231eb5984b4133410d8
say() { printf '%s\n' "$*"; }
die() { say "[中止] $*"; exit 1; }
BB=/data/adb/ksu/bin/busybox
unzip_cmd() { if command -v unzip >/dev/null 2>&1; then unzip "$@"; elif [ -x "$BB" ]; then "$BB" unzip "$@"; else return 127; fi; }
zip_cmd() { if command -v zip >/dev/null 2>&1; then zip "$@"; elif [ -x "$BB" ]; then "$BB" zip "$@"; else return 127; fi; }
# 文件层生效判据：主题机制未禁用 + zip 完整 + 双条目都含 package=android 的 30000 + 上下文与参考文件一致
installed() {
	[ -f "$T" ] || return 1
	[ -e /data/system/theme_config/theme_disable ] && return 1
	unzip_cmd -tq "$T" >/dev/null 2>&1 || return 1
	for f in theme_values.xml nightmode/theme_values.xml; do
		unzip_cmd -p "$T" "$f" 2>/dev/null | grep -q "name=\"$N\" package=\"android\">30000<" || return 1
	done
	[ "$(stat -c %C "$T" 2>/dev/null)" = "$(stat -c %C "$REF" 2>/dev/null)" ]
}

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

if [ -e /data/system/theme_config/theme_disable ]; then
	say '[检测] 主题机制被禁用（theme_disable 存在），修复不会生效，不写入。'
	exit 0
fi
if installed; then
	say '[检测] 文件层生效：双条目 30000 在位、zip 完整、上下文一致，不重写。'
	ls -lZ "$T"
	say '换主题/恢复默认后可再点 Action 检测；失效会自动修复。卸载模块即恢复原厂。'
	exit 0
elif [ -f "$T" ]; then
	say '[检测] 已失效：framework-res 在，但判据不全（换主题清掉/被改/上下文不符），开始修复。'
else
	say '[检测] 未安装/已失效：framework-res 缺失，开始修复。'
fi

[ -d /data/system/theme ] || die '/data/system/theme 不存在'
[ -f "$P" ] || die 'payload 缺失'
set -- $(sha256sum "$P" 2>/dev/null); [ "$1" = "$SHA" ] || die 'payload 校验失败，未写入'

if [ -f "$T" ]; then
	# 已有外来 framework-res：备份（固定目录、只写一次不覆盖，模块更新不清）后合并一行
	mkdir -p "${B%/*}" || die '备份目录创建失败，未写入'
	[ -f "$B" ] || cp "$T" "$B" || die '备份失败，未写入'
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
	say '[已安装] 已合并写入现有 framework-res，原文件备份在 /data/adb/lockscreen-boot-gate-fix/'
else
	install_file "$P"
	say '[已安装] 已写入 /data/system/theme/framework-res'
fi

installed || die '读回校验失败：整数不在文件中，未生效'
ls -lZ "$T"
say '[检测] 已修复（文件层生效）：开机等锁屏上限 5 秒 -> 30 秒，锁屏画好立刻撤动画、不等满。'
say '现在重启验收：不露桌面、盲点打不开应用、锁屏画好即显示（不等满 30 秒）。'
say '之后点 Action 即可检测是否还在；换主题清掉后点 Action 自动修复。卸载模块即恢复原厂。'
