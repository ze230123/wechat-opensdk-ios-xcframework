# WechatOpenSDK (iOS) — SPM 二进制分发

微信开放平台 OpenSDK（腾讯）iOS 版的 Swift Package Manager 二进制分发仓库。

- 打包版本：**2.0.6**（对应腾讯 OpenSDK **2.0.5**，仅修复 SPM 打包形态）
- 支持架构：真机 `arm64`、模拟器 `arm64` + `x86_64`

## 通过 SPM 集成

1. Xcode → File → Add Packages…
2. 输入仓库地址：
   ```
   https://github.com/ze230123/wechat-opensdk-ios-xcframework
   ```
3. Dependency rule 选 **Up to Next Major Version: 2.0.6**（已使用 2.0.5 的工程直接 Resolve 即可升级到 2.0.6），Add Package。
4. 在 target 的 Frameworks, Libraries, and Embedded Content 中添加 `WechatOpenSDK`（纯静态库，无 framework 需要嵌入）。
5. 按微信官方要求链接系统库：`WebKit`、`Security`、`CoreGraphics`、`CFNetwork`、`SystemConfiguration`、`CoreTelephony`，并在 `Other Linker Flags` 中加 `-ObjC -all_load`。
6. 在宿主 App 的 `Info.plist` 中配置 `LSApplicationQueriesSchemes`（至少 `weixin`）与 `NSAppTransportSecurity`（见 `AGENTS.md`）。

## 为什么不是官方的 `.framework` xcframework

腾讯官方 `WechatOpenSDK.xcframework` 里的 `WechatOpenSDK.framework/WechatOpenSDK` 实际是 `ar` 静态库，只是套了 framework 外壳。作为 SPM `binaryTarget` 使用时，Xcode 会把它拷进 `App.app/Frameworks/` 并注入一个 stub 动态库（其 `minos` 为主工程的 Deployment Target），而 framework 自带 `Info.plist` 里写死 `MinimumOSVersion = 12.0`，两者不一致，上传 TestFlight 会报：

```
ITMS-90208: Invalid Bundle. The bundle App.app/Frameworks/WechatOpenSDK.framework does not support the minimum OS Version specified in the Info.plist.
```

本仓库通过 `scripts/build_spm_xcframework.sh` 将官方 SDK 重新打包为**裸静态库** `libWechatOpenSDK.a` + `Headers/` + `module.modulemap`（不修改 SDK 二进制代码），并附带 `PrivacyInfo.xcprivacy` 资源包。这样 Xcode 只做静态链接，App 内不再出现 `WechatOpenSDK.framework`，彻底避免该上传错误。

## License

`WechatOpenSDK.xcframework` 本体的版权归腾讯所有，使用须遵守[微信开放平台服务协议](https://open.weixin.qq.com/)。本仓库仅作为 SPM binary target 分发包装。
