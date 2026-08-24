// swift-tools-version:5.9
import PackageDescription

// 用 Xcode 直接打开本 Package.swift 即可：
//   1) 选中 TodoBar scheme
//   2) 在 Signing & Capabilities 里选你的 Team（免费 Apple ID 也可）
//   3) ⌘R 运行 —— 正规签名的产物通常不会被企业安全软件拦，菜单栏图标即可正常显示
let package = Package(
    name: "TodoBar",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "TodoBar",
            path: "Sources/TodoBar"
        )
    ]
)
