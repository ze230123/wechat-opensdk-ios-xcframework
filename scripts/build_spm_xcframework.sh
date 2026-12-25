#!/bin/bash
# 把腾讯官方 WechatOpenSDK.xcframework（静态库套 .framework 外壳）
# 重新打包成 SPM 安全的裸静态库 xcframework（libWechatOpenSDK.a + Headers）。
#
# 背景：官方 xcframework 的 WechatOpenSDK.framework 里其实是 ar 静态库。
# 作为 SPM binaryTarget 引入时，Xcode 会把这个 framework 拷进 App 的 Frameworks/
# 并注入 stub 动态库（minos = 主工程 Deployment Target），而 Info.plist 里写死
# MinimumOSVersion = 12.0，上传 TestFlight 会报 ITMS-90208。
# 改成裸 .a 后 Xcode 只做静态链接，不再产生任何可被 App Store 校验的 framework bundle。
#
# 用法：scripts/build_spm_xcframework.sh [源 xcframework] [输出 xcframework]
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SRC_XCFRAMEWORK="${1:-$ROOT_DIR/WechatOpenSDK.xcframework}"
OUT_XCFRAMEWORK="${2:-$ROOT_DIR/build/WechatOpenSDK.xcframework}"

DEV_BIN="$SRC_XCFRAMEWORK/ios-arm64/WechatOpenSDK.framework/WechatOpenSDK"
SIM_BIN="$SRC_XCFRAMEWORK/ios-arm64_x86_64-simulator/WechatOpenSDK.framework/WechatOpenSDK"
DEV_HEADERS="$SRC_XCFRAMEWORK/ios-arm64/WechatOpenSDK.framework/Headers"
PRIVACY_MANIFEST="$SRC_XCFRAMEWORK/PrivacyInfo.xcprivacy"

for f in "$DEV_BIN" "$SIM_BIN" "$DEV_HEADERS/WechatOpenSDK.h" "$PRIVACY_MANIFEST"; do
    if [ ! -e "$f" ]; then
        echo "error: missing $f" >&2
        exit 1
    fi
done

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/wxspm.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT

# 头文件：保留 <WechatOpenSDK/WXApi.h> 的模块化引用路径，并附上非 framework 形态的 modulemap
mkdir -p "$WORK_DIR/headers/WechatOpenSDK" "$WORK_DIR/lib/dev" "$WORK_DIR/lib/sim"
cp "$DEV_HEADERS/"*.h "$WORK_DIR/headers/WechatOpenSDK/"
cat > "$WORK_DIR/headers/module.modulemap" <<'EOF'
module WechatOpenSDK {
    umbrella header "WechatOpenSDK/WechatOpenSDK.h"
    export *
    link "WechatOpenSDK"
}
EOF

# 真机：单 arm64 裸静态库
lipo "$DEV_BIN" -thin arm64 -output "$WORK_DIR/lib/dev/libWechatOpenSDK.a"

# 模拟器：arm64 + x86_64 universal 裸静态库
lipo "$SIM_BIN" -thin arm64 -output "$WORK_DIR/lib/sim/arm64.a"
lipo "$SIM_BIN" -thin x86_64 -output "$WORK_DIR/lib/sim/x86_64.a"
lipo -create "$WORK_DIR/lib/sim/arm64.a" "$WORK_DIR/lib/sim/x86_64.a" \
    -output "$WORK_DIR/lib/sim/libWechatOpenSDK.a"

rm -rf "$OUT_XCFRAMEWORK"
mkdir -p "$(dirname "$OUT_XCFRAMEWORK")"
xcodebuild -create-xcframework \
    -library "$WORK_DIR/lib/dev/libWechatOpenSDK.a" -headers "$WORK_DIR/headers" \
    -library "$WORK_DIR/lib/sim/libWechatOpenSDK.a" -headers "$WORK_DIR/headers" \
    -output "$OUT_XCFRAMEWORK"

# 同步仓库内的隐私清单（由 Package.swift 的资源 target 打进 App）
mkdir -p "$ROOT_DIR/Sources/WechatOpenSDKPrivacy"
cp "$PRIVACY_MANIFEST" "$ROOT_DIR/Sources/WechatOpenSDKPrivacy/PrivacyInfo.xcprivacy"

echo "SPM 静态库 xcframework 已生成: $OUT_XCFRAMEWORK"
