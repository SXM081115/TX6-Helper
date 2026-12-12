# TX Helper

原生 SwiftUI 菜单栏应用，集中管理华硕笔记本的性能、散热与电池设置。仓库名为 **TX6-Helper**，应用名称为 **TX Helper**。

**本项目参考 [G-Helper](https://github.com/seerge/g-helper) 的华硕 WMI 接口、性能模式和风扇管理方案，感谢 seerge 与 G-Helper 贡献者。**

[下载 v1.2](https://github.com/SXM081115/TX6-Helper/releases/tag/v1.2.0) · [使用指南](Resources/使用说明.txt) · [安装与兼容性](docs/INSTALL.md) · [参考与许可](THIRD_PARTY_NOTICES.md)

## 功能

- CPU、GPU 负载曲线，电池状态与显示器刷新率。
- 静音、平衡、增强三种性能模式，按电源状态自动切换。
- BIOS 原厂风扇策略、按模式预览曲线、CPU 与 GPU 风扇曲线编辑。
- 60%、80%、100% 充电上限，以及登录、唤醒时自动应用。
- 登录时启动、设备信息和诊断复制。
- 配合 NullMoth 3.4.1 的可选 GPU Boost。

默认散热采用 G-Helper 使用的 BIOS 自动调速策略。自定义曲线在点击应用后生效，切换性能模式可恢复自动调速。设置成功后显示所选模式或上限。

## 界面

以下为测试数据界面，展示布局与交互。实际读数由设备决定。

| 概览 | 散热 |
| --- | --- |
| ![概览](docs/images/overview.png) | ![散热](docs/images/cooling.png) |

## 兼容性

当前发布为 **实验性 x86_64 版本，需要 macOS 26 或更新版本**。TX6Bridge 发布目标为 **Darwin 25.6.0**。

开发与启动验证设备为华硕天选 6 Pro 锐龙版 FA608PP，Ryzen 9 8940HX、RTX 5070 Laptop。其他华硕机型尚未完成实机验证，不能保证全部控制功能可用。菜单项目随设备与驱动能力显示。

基础系统监测可独立运行。性能模式、充电上限和风扇控制需要由 OpenCore 加载 TX6Bridge。驱动按 ATKD/WMNB 以及华硕管理 WMI 描述符识别设备。CPU MSR 采样和 FTBL 访问仅启用于已有硬件适配。GPU Boost 需要兼容的 NullMoth 安装。

## 安装

从 Releases 下载软件包，将 `TX Helper.app` 移入「应用程序」，打开后点按菜单栏 TX。应用为本地临时签名，尚未经过 Apple 公证。

配套驱动的安装、内核版本限制和回退步骤见 [安装说明](docs/INSTALL.md)。发行包不包含 EFI 或整机 OpenCore 配置。

## 构建

需要 Intel Mac 或可构建 x86_64 目标的 Xcode、macOS 26 SDK 和 Python 3。

```sh
git clone https://github.com/SXM081115/TX6-Helper.git
cd TX6-Helper
./build.sh
./Tools/test.sh
python3 -I -B Tests/BoostHost.py
```

输出为 `TX Helper.app`。默认构建不包含第三方提频程序。v1.2 下载包包含经校验的原版 nvmtl-boost 及其许可文件，该组件适用上游非商业许可。若需启用 GPU Boost，设置 `NULLMOTH_ROOT` 为合法取得的 NullMoth 3.4.1 安装包中 `pkgroot` 的绝对路径后运行 `./build.sh`。脚本校验提频组件的 SHA-256 并复制对应许可文件。

构建驱动需另行准备 MacKernelSDK。已验证的 SDK 提交为 `3f750085caa17ec3a7880f11c11bf4f48cd6a164`。

```sh
git clone https://github.com/acidanthera/MacKernelSDK.git deps/MacKernelSDK
git -C deps/MacKernelSDK checkout 3f750085caa17ec3a7880f11c11bf4f48cd6a164
./Bridge/build.sh
```

输出为 `Build/TX6Bridge.kext`。也可通过 `MAC_KERNEL_SDK` 指定 SDK 目录。

## 参考与致谢

- [G-Helper](https://github.com/seerge/g-helper)，华硕管理接口、性能模式与风扇曲线方案的主要参考。
- [Linux asus-wmi](https://github.com/torvalds/linux/blob/master/drivers/platform/x86/asus-wmi.c)，设备状态、模式与电池接口参考。
- [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK)，内核扩展构建环境。
- [NullMoth](https://github.com/nullmoth/nvidia-macos-driver)，可选显卡提频组件。

TX Helper 由独立项目维护，与 ASUS、Apple、G-Helper 及以上项目无隶属关系。

项目源码按 [GNU GPL v3.0](LICENSE) 发布。第三方组件保留各自许可，详见 [第三方声明](THIRD_PARTY_NOTICES.md)。
