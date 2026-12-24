#!/system/bin/sh
# 锁屏开机握手修复 v2.1（RRO 版；主题层回滚真合并、零依赖 zip applet）：手动点 Action 或打开模块页面才跑一次。
# 零自启动/常驻/唤醒/联网/挂载。把静态 RRO 写入 mi_ext 的 product/overlay，
# 只改 config_keyguardDrawnTimeoutOnBoot 5000->30000，锁屏画好立刻撤动画。
# 子命令：check 只读检测 / remove 移除 RRO / untheme 移除主题层 / retheme 恢复主题层
# 无参 = 检测+写入。未知参数按无参走（KSU Action 无参不能被误伤）。
DIR=${0%/*}; [ "$DIR" = "$0" ] && DIR=.
DIR=$(cd "$DIR" 2>/dev/null && pwd) || DIR=.
PKG=org.mitnc.bootgate.overlay
DEST_DIR=/mnt/vendor/mi_ext/product/overlay
DEST=$DEST_DIR/BootGateOverlay.apk
MNT=/mnt/vendor/mi_ext
P="$DIR/bootgate-overlay.payload"
SHA=bd578a8468084f26889dc22d9b24033a2d3f1f386c73a298717e1be64ce119ac
# 主题层（v1.x 遗留，迁移用）
T=/data/system/theme/framework-res
REF=/data/system/theme/com.android.systemui
B=/data/adb/lockscreen-boot-gate-fix/framework-res.bak
TP="$DIR/framework-res.payload"
TSHA=f2b897af157d056af68965793abffcb35e482b7350498231eb5984b4133410d8
N=config_keyguardDrawnTimeoutOnBoot
say() { printf '%s\n' "$*"; }
die() { say "[中止] $*"; exit 1; }
hash_of() { set -- $(sha256sum "$1" 2>/dev/null); echo "$1"; }
theme_present() { [ -f "$T" ] && grep -aq "$N\"[^>]*>30000<" "$T" 2>/dev/null; }
# 无 zip applet 合并打包：纯 shell/awk 写 stored zip（本地头+中央目录+CRC32）。
# unzip 多候选探测：系统 unzip / PATH / KSU·Magisk·APatch busybox；
# 探测不匹配英文文案，直接试解主题 payload 验活（-t 完整 + -p 读出条目）。
PROBE=${TP:-$P}
UNZIP=
try_unzip() {
	[ -f "$PROBE" ] || return 1
	"$@" -tq "$PROBE" >/dev/null 2>&1 || return 1
	"$@" -p "$PROBE" theme_values.xml 2>/dev/null | grep -q "$N"
}
for _c in /system/bin/unzip unzip; do
	if [ -x "$_c" ] || command -v "$_c" >/dev/null 2>&1; then
		try_unzip "$_c" && { UNZIP=$_c; break; }
	fi
done
if [ -z "$UNZIP" ]; then
	for _bb in /data/adb/ksu/bin/busybox /data/adb/magisk/busybox /data/adb/ap/bin/busybox; do
		[ -x "$_bb" ] || continue
		try_unzip "$_bb" unzip && { UNZIP="$_bb unzip"; break; }
	done
fi
unzip_cmd() { [ -n "$UNZIP" ] || return 127; $UNZIP "$@"; }
u8() { printf "\\$(printf %03o "$1")"; }
u16() { u8 $(($1 % 256)); u8 $((($1 / 256) % 256)); }
u32() { u16 $(($1 % 65536)); u16 $((($1 / 65536) % 65536)); }
# crc32 applet 优先（busybox 有则用，探针文件验算 123456789=CBF43926 才采信）；
# 无则 awk 查表（字节异或表+CRC 表分字节，纯算术不依赖位运算扩展）。
CRC32=
for _bb in /data/adb/ksu/bin/busybox /data/adb/magisk/busybox /data/adb/ap/bin/busybox; do
	[ -x "$_bb" ] || continue
	_v=$(printf 123456789 > "$DIR/.crcprobe.$$" 2>/dev/null && "$_bb" crc32 "$DIR/.crcprobe.$$" 2>/dev/null)
	rm -f "$DIR/.crcprobe.$$"
	case "$_v" in [Cc][Bb][Ff]43926*) CRC32="$_bb crc32"; break ;; esac
done
# 输出 "crc32 size"
crc_size() {
	if [ -n "$CRC32" ]; then
		_h=$($CRC32 "$1" 2>/dev/null); _h=${_h%% *}
		case "$_h" in *[!0-9a-fA-F]*|'') ;; *)
			_s=$(wc -c < "$1"); echo "$((0x$_h)) $((_s))"; return ;; esac
	fi
	od -An -v -tu1 "$1" | awk '
		function xr(a,b, r,p) { r=0; p=1; while (a>0 || b>0) { if ((a%2) != (b%2)) r+=p; a=int(a/2); b=int(b/2); p*=2 } return r }
		BEGIN {
			for (a=0;a<16;a++) for (b=0;b<16;b++) nx[a*16+b]=xr(a,b)
			for (a=0;a<256;a++) for (b=0;b<256;b++)
				bx[a*256+b]=nx[int(a/16)*16+int(b/16)]*16+nx[(a%16)*16+(b%16)]
			for (n=0;n<256;n++) { c=n; for (k=0;k<8;k++) c=(c%2) ? xr(3988292384,int(c/2)) : int(c/2)
				tb[n*4]=c%256; tb[n*4+1]=int(c/256)%256; tb[n*4+2]=int(c/65536)%256; tb[n*4+3]=int(c/16777216) }
			c0=c1=c2=c3=255
		}
		{ for (i=1;i<=NF;i++) { idx=bx[c0*256+$i]
			n0=bx[tb[idx*4]*256+c1]; n1=bx[tb[idx*4+1]*256+c2]
			n2=bx[tb[idx*4+2]*256+c3]; c3=tb[idx*4+3]; c0=n0; c1=n1; c2=n2; sz++ } }
		END { printf "%.0f %d\n", ((255-c3)*256+(255-c2))*65536+(255-c1)*256+(255-c0), sz+0 }'
}
# zip_write 目录 清单文件 输出zip：清单为相对路径逐行，全部 stored；
# flags 恒 0x800（UTF-8 文件名），version needed 20，本地头与中央目录一致。
# 任一步失败清理 .cd 与半成品输出。
zip_write() {
	_d=$1; _list=$2; _out=$3; _off=0; _cnt=0
	: > "$_out" || return 1
	: > "$_out.cd" || { rm -f "$_out"; return 1; }
	while IFS= read -r _n; do
		[ -n "$_n" ] || continue
		set -- $(crc_size "$_d/$_n")
		[ -n "$1" ] && [ -n "$2" ] || { rm -f "$_out" "$_out.cd"; return 1; }
		_crc=$1; _sz=$2
		_nl=$(printf %s "$_n" | wc -c); _nl=$((_nl))
		{ printf 'PK\003\004'; u16 20; u16 2048; u16 0; u16 0; u16 33
		  u32 "$_crc"; u32 "$_sz"; u32 "$_sz"; u16 "$_nl"; u16 0
		  printf %s "$_n"; cat "$_d/$_n"; } >> "$_out" \
			|| { rm -f "$_out" "$_out.cd"; return 1; }
		{ printf 'PK\001\002'; u16 20; u16 20; u16 2048; u16 0; u16 0; u16 33
		  u32 "$_crc"; u32 "$_sz"; u32 "$_sz"; u16 "$_nl"
		  u16 0; u16 0; u16 0; u16 0; u32 0; u32 "$_off"
		  printf %s "$_n"; } >> "$_out.cd" \
			|| { rm -f "$_out" "$_out.cd"; return 1; }
		_off=$((_off + 30 + _nl + _sz)); _cnt=$((_cnt + 1))
	done < "$_list"
	_cd=$(wc -c < "$_out.cd"); _cd=$((_cd))
	cat "$_out.cd" >> "$_out" || { rm -f "$_out" "$_out.cd"; return 1; }
	{ printf 'PK\005\006'; u16 0; u16 0; u16 "$_cnt"; u16 "$_cnt"
	  u32 "$_cd"; u32 "$_off"; u16 0; } >> "$_out" \
		|| { rm -f "$_out" "$_out.cd"; return 1; }
	rm -f "$_out.cd"
}
# merge_xml 文件：把目标整数改 30000 并确保 package=android。
# 属性顺序两种（name/package 谁先）与单双引号都认；重复条目只留第一条；
# 无此条目则插入根元素闭合前；根元素不认识/标签跨行等结构返回 2 明确报错。
merge_xml() {
	awk -v N="$N" '
		function attr(tag, key,   re) {
			re = key "=\"[^\"]*\""; if (match(tag, re)) return substr(tag, RSTART+length(key)+2, RLENGTH-length(key)-3)
			re = key "='\''[^'\'']*'\''"; if (match(tag, re)) return substr(tag, RSTART+length(key)+2, RLENGTH-length(key)-3)
			return ""
		}
		function fixpkg(tag) {
			if (tag ~ /package="[^"]*"/) sub(/package="[^"]*"/, "package=\"android\"", tag)
			else if (tag ~ /package='\''[^'\'']*'\''/) sub(/package='\''[^'\'']*'\''/, "package=\"android\"", tag)
			else sub(/>$/, " package=\"android\">", tag)
			return tag
		}
		/<MIUI_Theme_Values[ >]/ { root=1 }
		{
			line=$0; out=""
			while (match(line, /<integer[^>]*>/)) {
				pre=substr(line, 1, RSTART-1); tag=substr(line, RSTART, RLENGTH)
				rest=substr(line, RSTART+RLENGTH)
				if (attr(tag, "name") != N) { out=out pre tag; line=rest; continue }
				if (tag ~ /\/>$/) { # 自闭合条目
					if (!seen) { sub(/\/>$/, ">", tag); out=out pre fixpkg(tag) "30000</integer>"; seen=1 }
					else out=out pre
					line=rest; continue
				}
				if (!match(rest, /^[^<]*<\/integer>/)) { bad=1; out=out pre tag; line=rest; continue }
				if (!seen) { out=out pre fixpkg(tag) "30000</integer>"; seen=1 }
				else out=out pre
				line=substr(rest, RLENGTH+1)
			}
			if (line ~ /<integer[^>]*$/ && line ~ N) bad=1
			print out line
		}
		END { if (!root || bad) exit 2; if (!seen) exit 3 }
	' "$1" > "$1.merged"
	_rc=$?
	if [ "$_rc" = 3 ]; then
		sed "s|</MIUI_Theme_Values>|    <integer name=\"$N\" package=\"android\">30000</integer></MIUI_Theme_Values>|" \
			"$1" > "$1.merged" || { rm -f "$1.merged"; return 2; }
	elif [ "$_rc" != 0 ]; then
		rm -f "$1.merged"; return 2
	fi
	mv "$1.merged" "$1" || { rm -f "$1.merged"; return 2; }
	[ "$(grep -c "$N" "$1")" = 1 ] || return 2
	grep -Eq "<integer[^>]*name=\"$N\"[^>]*package=\"android\"[^>]*>30000<|<integer[^>]*package=\"android\"[^>]*name=\"$N\"[^>]*>30000<" "$1" || return 2
}
# merge_theme 现有framework-res 输出zip 主题payload：保留其他主题值与条目，双条目各一行 30000。
# 返回 1=解包失败 2=结构不认识/条目非法 3=打包校验失败 4=超限；失败不写输出。
# 写前上限：原文件 ≤32MB、条目 ≤1024、解压总大小 ≤32MB，超限中止不写。
merge_theme() {
	_sz=$(wc -c < "$1" 2>/dev/null); _sz=$((_sz))
	[ "$_sz" -le 33554432 ] || return 4
	# 解压前从清单核条目数/总大小/非法条目名（绝对路径、.. 段、控制字符）
	unzip_cmd -l "$1" 2>/dev/null | awk '
		$1 ~ /^[0-9]+$/ && NF >= 4 {
			name=$4; for (i=5;i<=NF;i++) name=name " " $i
			cnt++; total+=$1
			if (name ~ /^\// || name ~ /(^|\/)\.\.(\/|$)/ || name ~ /[[:cntrl:]]/ || name ~ /\^[@-_]/) bad=1
		}
		END { if (bad) exit 2; if (cnt>1024 || total>33554432) exit 4; if (cnt==0) exit 1 }'
	_rc=$?; [ "$_rc" = 0 ] || return "$_rc"
	_W="$DIR/.merge.$$"; rm -rf "$_W" "$_W.list"
	mkdir -p "$_W/nightmode" || return 3
	unzip_cmd -o -q "$1" -d "$_W" || { rm -rf "$_W"; return 1; }
	# 拒绝符号链接/非常规文件（fifo/设备/socket 等），只打包普通文件
	if [ -n "$(find "$_W" ! -type f ! -type d 2>/dev/null)" ]; then
		rm -rf "$_W"; return 2
	fi
	for _f in theme_values.xml nightmode/theme_values.xml; do
		if [ -f "$_W/$_f" ]; then
			merge_xml "$_W/$_f" || { rm -rf "$_W"; return 2; }
		else
			unzip_cmd -p "$3" theme_values.xml > "$_W/$_f" || { rm -rf "$_W"; return 1; }
		fi
	done
	( cd "$_W" && find . -type f | sed 's|^\./||' | sort ) > "$_W.list" \
		|| { rm -rf "$_W" "$_W.list"; return 3; }
	# 条目名控制字符复检（清单逐行，含控制字符即非法）
	awk '/[[:cntrl:]]/ { bad=1 } END { exit bad }' "$_W.list" \
		|| { rm -rf "$_W" "$_W.list"; return 2; }
	zip_write "$_W" "$_W.list" "$2" || { rm -rf "$_W" "$_W.list" "$2" "$2.cd"; return 3; }
	rm -rf "$_W" "$_W.list"
	unzip_cmd -tq "$2" >/dev/null 2>&1 || { rm -f "$2"; return 3; }
	for _f in theme_values.xml nightmode/theme_values.xml; do
		unzip_cmd -p "$2" "$_f" 2>/dev/null \
			| grep -Eq "<integer[^>]*name=\"$N\"[^>]*package=\"android\"[^>]*>30000<|<integer[^>]*package=\"android\"[^>]*name=\"$N\"[^>]*>30000<" \
			|| { rm -f "$2"; return 3; }
	done
}
theme_ok() {
	[ -f "$T" ] || return 1
	unzip_cmd -tq "$T" >/dev/null 2>&1 || return 1
	for _f in theme_values.xml nightmode/theme_values.xml; do
		unzip_cmd -p "$T" "$_f" 2>/dev/null | grep -Eq "<integer[^>]*name=\"$N\"[^>]*package=\"android\"[^>]*>30000<|<integer[^>]*package=\"android\"[^>]*name=\"$N\"[^>]*>30000<" || return 1
	done
}
# 原子安装主题文件 $1 到 $T，规格照参考文件
install_theme() {
	tmp="$T.tmp.$$"
	cp "$1" "$tmp" || die '复制失败，未改动原文件'
	own=$(stat -c %u:%g "$REF" 2>/dev/null); [ -n "$own" ] || own=system_theme:system_theme
	chown "$own" "$tmp" 2>/dev/null; chmod 755 "$tmp" 2>/dev/null
	ctx=$(stat -c %C "$REF" 2>/dev/null)
	case "$ctx" in u:object_r:theme_data_file:*) ;; *) ctx='u:object_r:theme_data_file:s0:c512,c768' ;; esac
	chcon "$ctx" "$tmp" 2>/dev/null
	mv "$tmp" "$T" || die '替换失败'
	sync
}

# 单源判据：missing 未装 / pending 已写入待重启 / active 生效中 / broken 失效
# 三件套：文件哈希 + cmd overlay list [x] + dump mState
status() {
	if [ -f "$DEST" ]; then
		[ "$(hash_of "$DEST")" = "$SHA" ] || { echo broken; return; }
		if cmd overlay list android 2>/dev/null | grep -q "^\[x\] $PKG\$" \
		   && cmd overlay dump "$PKG" 2>/dev/null | grep -q 'mState.*STATE_ENABLED'; then
			echo active
		else
			echo pending
		fi
	elif cmd overlay list android 2>/dev/null | grep -q "$PKG"; then
		echo broken
	else
		echo missing
	fi
}

if [ "$#" -eq 1 ] && [ "$1" = check ]; then
	say "STATUS=$(status)"
	if theme_present; then say "THEME=present"; else say "THEME=absent"; fi
	exit 0
fi

# 并发锁（写入类子命令共用；check 不加锁）
LOCK=/data/adb/lockscreen-boot-gate-fix.lock
if ! mkdir "$LOCK" 2>/dev/null; then
	pid=$(cat "$LOCK/pid" 2>/dev/null)
	if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
		rm -rf "$LOCK"; mkdir "$LOCK" 2>/dev/null || { say '[检测] 正在处理中，本次退出。'; exit 0; }
	else
		say '[检测] 正在处理中，本次退出，稍后再确认。'; exit 0
	fi
fi
echo $$ > "$LOCK/pid"
RW=0
cleanup() { [ "$RW" = 1 ] && mount -o remount,ro "$MNT" 2>/dev/null; rm -rf "$LOCK"; }
trap cleanup EXIT
trap 'exit 130' INT; trap 'exit 141' PIPE; trap 'exit 143' TERM

# 查门 fail-safe：任一不过一字不写
gates() {
	[ -d "$DEST_DIR" ] || die "落点目录不存在：$DEST_DIR"
	if [ "$1" != remove ]; then
		[ -f "$P" ] || die 'payload 缺失'
		[ "$(hash_of "$P")" = "$SHA" ] || die 'payload 校验失败，未写入'
	fi
	# snapshot 未合并时禁止写分区
	if command -v snapshotctl >/dev/null 2>&1; then
		snapshotctl dump 2>/dev/null | grep -qi 'Update state: none' \
			|| die 'snapshot 非 none（OTA 合并中），未写入'
	fi
	# verity 设备在位禁止写
	ls /dev/block/mapper 2>/dev/null | grep -qi verity && die '检测到 verity dm 设备，未写入'
	case " $(cat /proc/cmdline 2>/dev/null) " in
		*veritymode=enforcing*) die 'veritymode=enforcing，未写入' ;;
	esac
	# overlay 登记制 config.xml 在位则不走 legacy 路径
	for c in "$DEST_DIR/config/config.xml" /product/overlay/config/config.xml \
	         /system/product/overlay/config/config.xml; do
		[ -e "$c" ] && die "存在 overlay 登记配置 $c，未写入"
	done
	# 同名异物 / 包名唯一
	if [ -e "$DEST" ] && [ "$(hash_of "$DEST")" != "$SHA" ]; then
		die '落点已有同名异物（哈希不符），未写入'
	fi
	n=$(cmd overlay list android 2>/dev/null | grep -c "$PKG")
	[ "$n" -le 1 ] || die '覆盖包名不唯一，未写入'
	if [ "$n" = 1 ] && [ ! -f "$DEST" ]; then
		die '覆盖包已从别处注册但落点无文件，未写入'
	fi
	# 落点规格照邻居
	NB=$(ls "$DEST_DIR"/*.apk 2>/dev/null | head -1)
	[ "$1" = remove ] || [ -n "$NB" ] || die '落点无邻居 RRO 可参照规格，未写入'
}

remount_rw() {
	mount -o remount,rw "$MNT" 2>/dev/null || mount -o remount,rw /product 2>/dev/null \
		|| die 'remount rw 失败，未写入'
	RW=1
}
restore_ro() { mount -o remount,ro "$MNT" 2>/dev/null || mount -o remount,ro /product 2>/dev/null; RW=0; }

write_rro() {
	gates
	own=$(stat -c %u:%g "$NB" 2>/dev/null); [ -n "$own" ] || own=0:0
	ctx=$(stat -c %C "$NB" 2>/dev/null)
	case "$ctx" in u:object_r:*) ;; *) ctx='u:object_r:system_file:s0' ;; esac
	remount_rw
	tmp="$DEST_DIR/.BootGateOverlay.tmp.$$"
	if ! cp "$P" "$tmp"; then rm -f "$tmp"; restore_ro; die '复制失败，已恢复只读'; fi
	chown "$own" "$tmp" 2>/dev/null; chmod 644 "$tmp" 2>/dev/null; chcon "$ctx" "$tmp" 2>/dev/null
	sync
	if [ "$(hash_of "$tmp")" != "$SHA" ]; then
		rm -f "$tmp"; restore_ro; die '读回校验失败，已删除临时文件并恢复只读'
	fi
	if ! mv "$tmp" "$DEST"; then rm -f "$tmp"; restore_ro; die '落位失败，已恢复只读'; fi
	sync; restore_ro
	[ "$(hash_of "$DEST")" = "$SHA" ] || die '落位后校验失败'
	say '[已写入] RRO 已落位，重启后生效（静态覆盖包开机注册）。'
	say '重启验收：不露桌面、盲点打不开、锁屏画好即显示；再打开模块页面应显示生效中。'
	theme_present && say '[提示] 主题层修复仍在。确认 RRO 生效后，可在模块页面移除主题层做单层验收；回滚可一键恢复主题层。'
}

remove_rro() {
	[ -f "$DEST" ] || { say '[移除] RRO 文件不存在，无需移除'; return; }
	[ "$(hash_of "$DEST")" = "$SHA" ] || die '落点文件哈希不符（非本模块写入），不动它'
	gates remove
	remount_rw
	rm -f "$DEST" || { restore_ro; die '删除失败，已恢复只读'; }
	sync; restore_ro
	say '[已移除] RRO 已删除，重启后退回原厂 5 秒。'
}

# 移除主题层：恢复备份规则照 v1.2 uninstall（有备份且写入在位才恢复；
# 无备份且哈希等于主题 payload 才删；其余只报告不动）
untheme() {
	[ -f "$T" ] || { say '[主题层] framework-res 不存在，无需移除'; return; }
	if [ -f "$B" ]; then
		if theme_present; then
			tmp="$T.tmp.$$"
			cp "$B" "$tmp" || die '恢复备份复制失败，文件未动'
			own=$(stat -c %u:%g "$REF" 2>/dev/null); [ -n "$own" ] || own=system_theme:system_theme
			chown "$own" "$tmp" 2>/dev/null; chmod 755 "$tmp" 2>/dev/null
			ctx=$(stat -c %C "$REF" 2>/dev/null)
			case "$ctx" in u:object_r:theme_data_file:*) ;; *) ctx='u:object_r:theme_data_file:s0:c512,c768' ;; esac
			chcon "$ctx" "$tmp" 2>/dev/null
			mv "$tmp" "$T" && { rm -f "$B"; say '[主题层] 已恢复安装前备份'; } || { rm -f "$tmp"; die '恢复备份失败，文件未动'; }
		else
			say '[主题层] 当前文件已非本模块写入（换主题），不动它；备份保留。'
		fi
	elif [ "$(hash_of "$T")" = "$TSHA" ]; then
		rm -f "$T" && say '[主题层] 已删除本模块写入的 framework-res'
	else
		say '[主题层] 文件非本模块原样写入（可能含其他主题值），只报告不动'
	fi
	sync
}

# 恢复主题层（回滚）：无文件写原样 payload；有外来文件真合并（保留其他主题值，
# 零依赖 zip applet），备份只写一次；合并失败不覆盖原文件。
retheme() {
	theme_ok && { say '[主题层] 已在位且双条目完整，无需恢复'; return; }
	[ -f "$TP" ] && [ "$(hash_of "$TP")" = "$TSHA" ] || die '主题 payload 校验失败，未写入'
	[ -d /data/system/theme ] || die '/data/system/theme 不存在'
	if [ -f "$T" ]; then
		mkdir -p "${B%/*}" || die '备份目录创建失败，未写入'
		[ -f "$B" ] || cp "$T" "$B" || die '备份失败，未写入'
		merge_theme "$T" "$DIR/.merge.$$.zip" "$TP"
		rc=$?
		if [ "$rc" != 0 ]; then
			rm -f "$DIR/.merge.$$.zip"
			case "$rc" in
			1) die '现有 framework-res 解包失败（无可用 unzip），未写入（备份已留）' ;;
			2) die '现有 theme_values 结构不认识或条目非法，未写入（备份已留）' ;;
			4) die '现有 framework-res 超限（文件/条目数/解压大小），未写入（备份已留）' ;;
			*) die '合并打包失败，未写入（备份已留）' ;;
			esac
		fi
		install_theme "$DIR/.merge.$$.zip"
		rm -f "$DIR/.merge.$$.zip"
		say '[主题层] 已合并恢复（原有其他主题值保留），重启后主题层修复生效。'
	else
		install_theme "$TP"
		say '[主题层] 已恢复，重启后主题层修复生效。'
	fi
}

case "$1" in
	remove) remove_rro ;;
	untheme) untheme ;;
	retheme) retheme ;;
	*)
		case "$(status)" in
		active)
			say '[检测] 生效中：RRO 已注册启用，开机等锁屏上限 30 秒。'
			theme_present && say '[提示] 主题层修复仍在，可在模块页面移除主题层做单层验收。'
			;;
		pending)
			say '[检测] 已写入待重启：RRO 文件在位，重启后注册生效。'
			theme_present && say '[提示] 主题层修复仍在，重启确认 RRO 生效后再移除主题层。'
			;;
		broken)
			say '[检测] 失效：落点文件异常或覆盖包注册异常。'
			write_rro ;;
		missing)
			say '[检测] 未装：开始查门写入 RRO。'
			write_rro ;;
		esac
		;;
esac
