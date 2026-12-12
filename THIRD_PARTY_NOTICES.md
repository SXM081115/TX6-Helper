# 第三方参考与许可

## G-Helper

项目地址为 https://github.com/seerge/g-helper，由 seerge 与贡献者维护，使用 GNU GPL v3.0。

TX Helper 参考其 AsusACPI.cs 中的 WMI 设备标识、性能模式映射与风扇曲线接口，以及默认采用 BIOS 自动调速的产品行为。相关代码由 Swift 和 C++ 实现。

参考源码为 https://github.com/seerge/g-helper/blob/main/app/AsusACPI.cs ，策略说明为 https://github.com/seerge/g-helper/wiki/FAQ 。

## Linux asus-wmi

项目地址为 https://github.com/torvalds/linux/blob/master/drivers/platform/x86/asus-wmi.c 。用于参考华硕设备状态、性能模式及充电阈值接口。

## MacKernelSDK

项目地址为 https://github.com/acidanthera/MacKernelSDK 。SDK 在构建时由使用者单独获取，其文件依照上游 LICENSE.txt 和相应文件头的条款分发。

## NullMoth

项目地址为 https://github.com/nullmoth/nvidia-macos-driver 。

启用可选 GPU Boost 时，应用通过独立进程调用未经修改的 nvmtl-boost。已验证的版本为 3.4.1，SHA-256 为 7dd80566a00f945d4b3224564865956a04e26f254fd806eac8fec42853718c07。

包含此组件的发行包保留 NullMoth 的 NOTICE 与许可文件，位于 TX Helper.app/Contents/Resources/licenses。该组件适用 PolyForm Noncommercial License 1.0.0 等上游声明的条款，项目 GPL 许可不改变第三方组件许可。
