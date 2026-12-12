# 安装与兼容性

## 应用

将 TX Helper.app 拖入「应用程序」，打开后点击菜单栏 TX。

应用使用临时签名，未公证。可在系统设置中按 macOS 的提示允许打开。无需关闭系统范围的 Gatekeeper。

## TX6Bridge

发布驱动针对 x86_64 Darwin 25.6.0 构建。可运行 `uname -r` 查看内核版本。

1. 备份正在使用的 EFI，并准备可启动的备用系统。
2. 将 TX6Bridge.kext 放到 EFI/OC/Kexts。
3. 在 Kernel → Add 中添加以下配置，使用当前 OpenCore 对应版本的 ocvalidate 检查配置。
4. 重启进入 macOS，再打开 TX Helper。

| 项目 | 值 |
| --- | --- |
| Arch | x86_64 |
| BundlePath | TX6Bridge.kext |
| Enabled | True |
| ExecutablePath | Contents/MacOS/TX6Bridge |
| PlistPath | Contents/Info.plist |
| MinKernel | 25.6.0 |
| MaxKernel | 25.6.0 |

更新系统内核后需重新验证驱动兼容性。通用 WMI 识别不代表所有机型均已实测。

## 使用

默认由 BIOS 随温度自动调速。切换性能模式会恢复自动调速。增强模式与自定义风扇曲线需要接通电源。

风扇曲线界面可以预览各模式原厂曲线。启用模式后可编辑，CPU 和 GPU 草稿分别保留。设置需要固件接受，失败时显示提示。曲线保持固件温度点与原厂占空比下限。

充电上限不会主动给电池放电。上限为 80% 时，已经高于 80% 的电量会自然随使用消耗。

## 回退

将 Kernel → Add 中的 TX6Bridge.kext 设为 Disabled 后重启。若系统无法启动，使用备用系统恢复安装前的 config.plist。也可通过 boot-args 中的 -tx6off 禁用驱动。

回退引导配置不会恢复写入固件的充电上限或性能模式。需要时可通过兼容系统中的管理工具恢复原设置。
