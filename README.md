# 锁屏开机握手修复（主题层）

修复 HyperOS 开机先露桌面、随后才显示锁屏的问题。

## 原理

开机时桌面与锁屏同时准备。系统最多等锁屏 5 秒，超时就撤掉开机动画；模块多、SystemUI 冷启动慢时锁屏没画好，桌面会先露出来且可点击。

本模块通过主题层把开机等待上限从 5 秒改到 30 秒。锁屏画好立刻撤动画，不等满 30 秒；日常唤醒的等待值不变。

## 安装、检测与卸载

1. 在 KernelSU 安装模块 zip。
2. 点模块的 Action：先检测，失效/未装自动修复，看到「已修复」。
3. 重启验收：不露桌面、盲点打不开应用、锁屏画好即显示。

之后随时点 Action、或打开模块页面（WebUI，打开即检测、失效一键修复）即可检测修复还在不在：文件层生效（主题机制未禁用、zip 完整、双条目整数在位、上下文一致）只报告、不重写；换主题/恢复默认清掉后点 Action 自动补回。主题机制被禁用时只报告、不写入。

卸载模块即恢复原厂：恢复安装前的主题文件备份，或删除本模块写入的文件，重启后回到原厂 5 秒。换主题后文件已是新主题的则不动它。

## 特性

- 不挂载、零自启动、零常驻、零唤醒、零联网
- 手动点 Action 或打开模块页面才运行，关掉即退出；检测只读
- 只写 `/data/system/theme/framework-res` 一个文件，写坏自动退回原厂值
- 已有主题文件时先备份再合并，不覆盖其他主题值

## 已知限制

- 换主题或恢复默认主题可能清掉写入的文件，点 Action 检测到失效会自动修复。
- 壁纸先于完整锁屏一闪而过是内容层时序问题，本模块不处理这一项。
- 适用于 HyperOS。主题机制被禁用时工具会中止且不写入。

## 源码与打包

模块源码在 `module/`，其中 `payload-src/` 是主题值的明文源码。`build.py` 以固定时间戳确定性打包，产物 zip 恰含 `module.prop`、`action.sh`、`uninstall.sh`、`framework-res.payload` 与 `webroot/` 三个文件（`index.html`、`kernelsu.js`、`LICENSE-kernelsu.txt`），共七个文件。已有主题文件时原文件备份到 `/data/adb/lockscreen-boot-gate-fix/`（只写一次，模块更新不清）。

## 许可证

MITNC，见 [LICENSE](LICENSE)。

## 第三方声明

`webroot/kernelsu.js` 为 KernelSU 官方 JS 库 **kernelsu 3.3.0**（npm 包 `kernelsu@3.3.0` 的 `index.js` 原文件，未裁剪未修改，sha256 `35d1da95e89db19398a1e848a98ec20ad72b4d85964033341d57dc2b7d39da36`），来源 https://github.com/tiann/KernelSU（js/ 目录），许可证 **Apache-2.0**，全文见 `webroot/LICENSE-kernelsu.txt`。本模块的 MITNC 许可证不覆盖该第三方文件，该文件按 Apache-2.0 使用与分发。
