// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "WechatOpenSDK",
    platforms: [
        .iOS(.v13)
    ],
    products: [
        .library(name: "WechatOpenSDK", targets: ["WechatOpenSDK", "WechatOpenSDKPrivacy"])
    ],
    targets: [
        // 裸静态库 xcframework（libWechatOpenSDK.a + Headers），由 scripts/build_spm_xcframework.sh 生成。
        // 不使用官方 .framework 外壳：SPM 会把它嵌入 App 并注入 stub dylib，触发 ITMS-90208。
        .binaryTarget(
            name: "WechatOpenSDK",
            url: "https://github.com/ze230123/wechat-opensdk-ios-xcframework/releases/download/2.0.6/WechatOpenSDK-2.0.6.xcframework.zip",
            checksum: "8efa8b599ef4d6b7b1e8a45f87a41630e7fdc579092e9ebf45083d99a7d779ee"
        ),
        // 仅承载 PrivacyInfo.xcprivacy，随资源包打进 App 供 App Store 汇总。
        .target(
            name: "WechatOpenSDKPrivacy",
            path: "Sources/WechatOpenSDKPrivacy",
            sources: ["Empty.swift"],
            resources: [.copy("PrivacyInfo.xcprivacy")]
        )
    ]
)
