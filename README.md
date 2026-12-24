# 锁屏开机握手修复（RRO）

修复 HyperOS 开机先露桌面、随后才显示锁屏的问题。v2.0 起改用静态 RRO（运行时资源覆盖包），换主题不再清掉修复。

## 原理

开机时桌面与锁屏同时准备。系统最多等锁屏 5 秒，超时就撤掉开机动画；模块多、SystemUI 冷启动慢时锁屏没画好，桌面会先露出来且可点击。

本模块写入一个静态 RRO，把开机等待上限从 5 秒改到 30 秒。锁屏画好立刻撤动画，不等满 30 秒；日常唤醒的等待值不变。RRO 只含一个整数 `config_keyguardDrawnTimeoutOnBoot=30000`，无代码。

## 版本说明

- **v2.2（versionCode 8，RRO 线，主推）**：即修即走，卸载清残留（备份目录/锁/临时文件）只留修复；恢复原厂先点页面「移除修复（恢复原厂）」再卸载。
- **v2.1（versionCode 6）**：主题层回滚改真合并（保留其他主题值），合并打包零依赖 `zip` 工具。
- **v1.4（versionCode 7，主题线）**：即修即走，卸载清残留只留修复，备份删后重装移除无法恢复原主题值；完整恢复原厂先点页面「移除修复（恢复原厂）」再卸载。
- **v1.3（versionCode 5，主题线热修）**：修 v1.2 在部分设备（busybox 无 `zip` applet）上一键修复报 `zip: applet not found`、合并打包失败的问题；合并改纯 shell/awk 写 stored zip，不再依赖 `zip` 工具，`unzip` 多候选探测兜底。适合 RRO 查门不过或不想写分区的设备。

## 安装、检测与卸载

1. 在 KernelSU 安装模块 zip（同 id 升级 v1.x 即可，主题层文件不会被自动删除）。
2. 点模块的 Action 或打开模块页面：一键写入，查门全过才写分区，看到「已写入」。
3. 重启验收：不露桌面、盲点打不开应用、锁屏画好即显示。页面状态变「生效中」。
4. 确认 RRO 生效后，可在模块页面「移除主题层」做单层验收；回滚可「恢复主题层」。

状态三态：未装 / 已写入待重启 / 生效中，另有失效报告。检测只读（文件哈希 + overlay 注册状态）。

卸载模块清残留（备份目录 `/data/adb/lockscreen-boot-gate-fix`、锁、临时文件），只留修复本身（RRO/主题文件数值不删），即修即走。主题线注意：备份随卸载删除，之后重装点移除无法恢复原主题值，只能删修复数值。要完整恢复原厂，顺序是：先在模块页面点「移除修复（恢复原厂）」，重启确认退回原厂 5 秒，再卸载模块。模块的禁用开关对已写入文件无效，禁用不等于移除。

## 查门（任一不过一字不写）

snapshot 合并中、verity 设备在位、overlay 登记配置 `config.xml` 存在、落点同名异物、覆盖包名不唯一、remount rw 失败，全部中止且不写入。写入走临时名，权限/上下文照邻居 RRO，sync 后读回哈希一致才落位，随后恢复只读。

## 特性

- 不挂载、零自启动、零常驻、零唤醒、零联网
- 手动点 Action 或打开模块页面才运行，关掉即退出；检测只读
- 只写 `/mnt/vendor/mi_ext/product/overlay/BootGateOverlay.apk` 一个文件

## 已知限制（请先读）

- 本 RRO 的 targetSdk 为 28，靠的是系统对旧式静态 RRO 不查 overlayable 登记的**遗留行为，不是官方承诺**；ROM 大更新后可能失效，失效时点 Action 检测会报告。
- 刷机/OTA 后 RRO 可能被清掉或分区校验变化，刷完重跑一次 Action 即可；增量 OTA 前建议先在页面移除修复。
- 壁纸先于完整锁屏一闪而过是内容层时序问题，本模块不处理这一项。
- 适用于 HyperOS 且落点目录为 mi_ext 的 product/overlay 的机型；查门不过会中止不写。

## 救砖删除路径

若写入后开机异常，在 recovery/终端删除该文件即可恢复原厂：

```sh
mount -o remount,rw /mnt/vendor/mi_ext
rm -f /mnt/vendor/mi_ext/product/overlay/BootGateOverlay.apk
rm -f /data/system/theme/framework-res
rm -rf /data/adb/lockscreen-boot-gate-fix
sync
```

三条分别是 RRO 落点、主题层文件、备份目录；手动删除后重启退回原厂。注意主题文件若含其他主题值，整删会连带清掉那些值，优先用页面移除按钮（会恢复备份）。

## 源码与打包

模块源码在 `module/`。RRO 源码在 `module/payload-src/`（`AndroidManifest.xml` + `res/values/integers.xml`，包名 `org.mitnc.bootgate.overlay`、targetSdk 28、isStatic、priority 100、hasCode=false），构建后以固定发布密钥自签 v1+v2，私钥不进仓库。签名证书 SHA-256：`d79c05d29d7419202e0ab7a38950f0c926434d3bb836fdc3cc09695c7abd6515`。`build.py` 校验 payload 哈希后确定性打包两版：v2.2 恰含 `module.prop`、`action.sh`、`uninstall.sh`、`bootgate-overlay.payload`、`framework-res.payload`（主题层回滚）与 `webroot/` 三个文件，共八个；v1.4 源码在 `variants/theme-1.4/`，恰含七个文件（无 RRO payload）。

## 许可证

MITNC，见 [LICENSE](LICENSE)。

## 第三方声明

`webroot/kernelsu.js` 为 KernelSU 官方 JS 库 **kernelsu 3.3.0**（npm 包 `kernelsu@3.3.0` 的 `index.js` 原文件，未裁剪未修改，sha256 `35d1da95e89db19398a1e848a98ec20ad72b4d85964033341d57dc2b7d39da36`），来源 https://github.com/tiann/KernelSU（js/ 目录），许可证 **Apache-2.0**，全文见 `webroot/LICENSE-kernelsu.txt`。本模块的 MITNC 许可证不覆盖该第三方文件，该文件按 Apache-2.0 使用与分发。
