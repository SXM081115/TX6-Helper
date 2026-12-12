# TX Helper 1.2.0

首个公开预发布版本，仓库名为 TX6-Helper。

- 原生 SwiftUI 菜单栏应用。
- 性能模式、风扇曲线、电池上限与供电自动化。
- 默认采用与 G-Helper 相同的 BIOS 自动调速方案。
- 自动识别硬件名称，按控制能力显示功能。
- 简体中文界面与使用指南。

软件包提供应用、TX6Bridge.kext、源码与许可声明。附带 SHA256SUMS.txt。可选 nvmtl-boost 为 NullMoth 3.4.1 原版组件，保留上游非商业许可，详见 THIRD_PARTY_NOTICES.md。

当前支持 macOS 26、x86_64，驱动限定 Darwin 25.6.0。已在天选 6 Pro FA608PP 开发并完成启动验证。其他机型与新版风扇写入仍待更多实机验证。

应用使用临时签名，未公证。安装驱动前请阅读仓库中的安装与回退说明。

感谢 [G-Helper](https://github.com/seerge/g-helper) 提供的接口与风扇管理方案参考。
