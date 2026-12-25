# AGENTS.md

本仓库不是源码项目，而是微信 OpenSDK（腾讯）iOS **二进制分发仓库**。仓库内仅包含 SPM 包装、隐私清单、打包脚本和预编译的官方 SDK，没有任何业务源码、测试、lint 或 typecheck 配置。不要尝试运行 `xcodebuild` 构建宿主 App、`pod`、`npm` 等命令——此处无对应工程文件（打包脚本内部会调用 `xcodebuild -create-xcframework` 与 `lipo`）。

## 仓库结构

- 顶层文件：`Package.swift`（SPM binary target + 隐私清单资源 target）、`README.md`、`AGENTS.md`、`.gitignore`；分发的 xcframework 与 zip **不进 git**（被 `.gitignore` 排除），仅通过 GitHub Release zip 分发。
- `WechatOpenSDK.xcframework/` — 腾讯官方 SDK 原样（gitignore，本地保留用于重新打包）：
  - `ios-arm64/` — 真机（arm64）
  - `ios-arm64_x86_64-simulator/` — 模拟器（arm64 + x86_64）
  - 每个 slice 内的 `WechatOpenSDK.framework/WechatOpenSDK` 是 **静态库（Mach-O `ar archive`）套 .framework 外壳**，不是动态框架。
  - 官方 2.0.5 包内 framework 原本缺少 `Info.plist`（或 `MinimumOSVersion` 与外壳不匹配）；**绝对不能**把官方 `.framework` 直接作为 SPM binaryTarget 分发，否则 Xcode 会把 framework 嵌入 App 并注入 stub dylib，导致 TestFlight 报 `ITMS-90208` / `ITMS-90360` / `ITMS-90530`。
- `scripts/build_spm_xcframework.sh` — 把官方 xcframework 重打包为 SPM 安全的**裸静态库 xcframework**（`libWechatOpenSDK.a` + `Headers/` + `Headers/module.modulemap`，并同步 `Sources/WechatOpenSDKPrivacy/PrivacyInfo.xcprivacy`）。不修改 SDK 二进制本身。
- `Sources/WechatOpenSDKPrivacy/` — 仅承载 `PrivacyInfo.xcprivacy` 的资源 target（`NSPrivacyAccessedAPICategoryUserDefaults`，理由 `CA92.1`），作为 product 的一部分随 App 打包为 `WechatOpenSDK_WechatOpenSDKPrivacy.bundle`。
- `Package.swift` — `binaryTarget` 指向 GitHub Release 上的裸静态库 xcframework zip + checksum；product `WechatOpenSDK` 同时包含 binary target 与资源 target。
- 当前分发版本：**2.0.6** = 腾讯 OpenSDK **2.0.5** + SPM 打包形态修复（裸静态库）。tag 号 = SPM 分发包版本号（不是腾讯 SDK 版本号，需在 Release notes 写明对应 SDK 版本；后续升级腾讯 SDK 请用更高版本号，如 `2.0.7` / `2.1.0`，避免与 2.0.6 冲突）。

## 集成时容易踩坑的点（来自 `README.txt` 与头文件，已核实）

- **头文件引用格式**：2.0.5 起改为模块化格式 `#import <WechatOpenSDK/WXApi.h>`（裸静态库通过 `Headers/module.modulemap` 支持 `@import WechatOpenSDK;` / Swift `import WechatOpenSDK`），不要再写老的 `#import "WXApi.h"`。
- **Linker Flags**：宿主工程 `Other Linker Flags` 必须加 `-Objc -all_load`，否则分类/静态库符号会被剥离导致运行时 `unrecognized selector`。
- **必须链接的系统框架**：`WebKit.framework`、`Security.framework`、`CoreGraphics.framework`、`CFNetwork.framework`、`SystemConfiguration.framework`、`CoreTelephony.framework`（具体见 README.txt 与官方接入文档）。
- **不要再出现 `Embed Frameworks` 里的 `WechatOpenSDK`**：新分发形态是裸 `.a`，Xcode 只做静态链接，App 内不会生成 `WechatOpenSDK.framework`。如果升级后仍看到 `App.app/Frameworks/WechatOpenSDK.framework`，说明工程仍解析到了旧的 2.0.5 包（清 DerivedData / Resolve Packages / 确认解析到 2.0.6）。
- **Info.plist 必配项**：
  - `LSApplicationQueriesSchemes` 至少包含 `weixin`；用到 `isWXAppSupportStateAPI` 需加 `weixinStateAPI`，用到 `isWXAppSupportQRCodePayAPI` 需加 `weixinQRCodePayAPI`。
  - `NSAppTransportSecurity` → `NSAllowsArbitraryLoads = true`（老版本兼容要求，README.txt 1.6 条目）。
- **`BUILD_WITHOUT_PAY` 预处理宏**：在头文件中 `#ifndef BUILD_WITHOUT_PAY` 守卫了所有支付相关接口（`PayReq`/`PayResp`、`WXOfflinePay*`、`WXNontaxPay*`、`WXPayInsurance*`、`WXQRCodePay*`，以及 `WXApi.h` 的 `isWXAppSupportQRCodePayAPI`）。若宿主 App 不需要支付能力，可在宿主工程定义该宏以剔除支付符号；需要支付时**不要**定义它。
- **iOS 16+ 剪切板回调**：`WXApiDelegate` 的 `onNeedGrantReadPasteBoardPermissionWithURL:completion:` 是 iOS 16+ 才回调的可选方法。不实现时 SDK 会直接读剪切板；实现后必须调用 `completion()`，否则收不到 `onReq:`/`onResp:`，业务流程会中断。不要长时间持有 `completion` block（会内存泄漏）。详见 `WXApi.h` 注释。

## 工作约定

- 分发的 xcframework 与 zip 都不进 git（见 `.gitignore`），仅通过 GitHub Release asset 分发。集成方通过 SPM 拉取 `Package.swift`，再按其中 `binaryTarget` 的 url + checksum 下载 zip。
- 改 SDK/重打包后可通过 `file build/WechatOpenSDK.xcframework/ios-arm64/libWechatOpenSDK.a`、`lipo -info ...`、`plutil -p build/WechatOpenSDK.xcframework/Info.plist` 核对；zip 内必须是 `WechatOpenSDK.xcframework/ios-arm64/libWechatOpenSDK.a` 这种裸静态库结构，不能出现 `.framework`。
- 查 API 时直接读 `WechatOpenSDK.xcframework/.../Headers/*.h`，`README.txt` 仅是版本变更日志，不含完整 API 文档。

## 改版流程（发布新版本 X.Y.Z）

每个版本 = 一个 GitHub Release + 一个 git tag，tag 号 = `Package.swift` 中 url 的版本段（SwiftPM 只认 `major.minor.patch` 三段式版本，`2.0.5.1` 这类四段 tag 会被 SPM 忽略，不要使用）。严格按顺序执行：

1. 若腾讯发布新版 SDK：替换本地 `WechatOpenSDK.xcframework/`（官方原样），用 `head -3 WechatOpenSDK.xcframework/README.txt` 确认版本号，`file .../WechatOpenSDK.framework/WechatOpenSDK` 确认架构仍是 `ar archive`。
2. 运行 `scripts/build_spm_xcframework.sh` 生成 `build/WechatOpenSDK.xcframework`（裸静态库 + Headers + modulemap），并自动同步 `Sources/WechatOpenSDKPrivacy/PrivacyInfo.xcprivacy`。
3. 检查产物：`find build/WechatOpenSDK.xcframework -maxdepth 3` 应只含 `libWechatOpenSDK.a`、`Headers/`、`Info.plist`，**不得**出现任何 `.framework`；确认 `PrivacyInfo.xcprivacy` 已更新。
4. `find build/WechatOpenSDK.xcframework -name ".DS_Store" -delete`，然后打包：
   `(cd build && zip -qry ../WechatOpenSDK-X.Y.Z.xcframework.zip WechatOpenSDK.xcframework -x "*.DS_Store" -x "*/.DS_Store")`
   注意 zip 顶层必须是 `WechatOpenSDK.xcframework/`。
5. `shasum -a 256 WechatOpenSDK-X.Y.Z.xcframework.zip | awk '{print $1}'` 算 checksum。
6. 更新 `Package.swift` 的 `url`（版本段同步为 X.Y.Z）与 `checksum`；同步更新 `README.md` 与 AGENTS 中的版本号/说明。若官方新版 Info.plist/依赖有变化，核对 `scripts/build_spm_xcframework.sh` 与链接说明。
7. `git add`（只提交 `Package.swift`、`README.md`、`AGENTS.md`、`scripts/`、`Sources/` 等源码文件，不要提交 xcframework/zip）+ `git commit -m "Release X.Y.Z (SPM static xcframework, OpenSDK A.B.C)"` + `git push origin main`。
8. `gh release create X.Y.Z WechatOpenSDK-X.Y.Z.xcframework.zip --title "WechatOpenSDK X.Y.Z" --notes "微信 OpenSDK A.B.C 二进制分发（SPM 裸静态库打包，修复 ITMS-90208）"`。`gh` 会基于当前 HEAD 自动打 tag `X.Y.Z`。
9. `curl -sL <url> | shasum -a 256` 验证远端 checksum 与本地一致；不一致说明上传有损坏，删 Release 重来。

**不可变约定**：

- 不要修改或强推已发布的 tag，发现 bug 就发新版本，否则集成方 SPM 缓存会错乱。
- zip 文件名必须带版本号 `WechatOpenSDK-X.Y.Z.xcframework.zip`，避免 Release asset 同名混淆。
- 顺序不能反：先重打包算 zip/checksum → 改 `Package.swift` → commit → 再 `gh release create`，确保 tag 指向的 commit 已含正确的 `Package.swift`。
- 发布前的历史版本 `2.0.5` 采用的是官方 `.framework` 形态，存在 ITMS-90208 问题，不要回退使用。
