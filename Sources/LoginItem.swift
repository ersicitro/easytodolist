import AppKit
import Foundation
import ServiceManagement

/// 开机自启动：优先使用 SMAppService（系统设置 › 登录项 可见），
/// 失败时回退到 ~/Library/LaunchAgents 下的 LaunchAgent。
enum LoginItem {
    static let label = "com.todobar.app"

    private static var agentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        if SMAppService.mainApp.status == .enabled { return true }
        return FileManager.default.fileExists(atPath: agentURL.path)
    }

    /// 返回 nil 表示成功，否则为提示文案
    static func setEnabled(_ on: Bool) -> String? {
        if on {
            do {
                try SMAppService.mainApp.register()
                removeAgent()
                return nil
            } catch {
                return writeAgent()
            }
        } else {
            var message: String?
            if SMAppService.mainApp.status == .enabled {
                do {
                    try SMAppService.mainApp.unregister()
                } catch {
                    message = "关闭失败：\(error.localizedDescription)"
                }
            }
            removeAgent()
            return message
        }
    }

    // MARK: LaunchAgent 回退方案

    private static func writeAgent() -> String? {
        let executable = Bundle.main.bundlePath + "/Contents/MacOS/TodoBar"
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
        ]
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try FileManager.default.createDirectory(
                at: agentURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: agentURL, options: .atomic)
            bootstrapAgent(load: true)
            return nil
        } catch {
            return "无法写入登录项：\(error.localizedDescription)"
        }
    }

    private static func removeAgent() {
        guard FileManager.default.fileExists(atPath: agentURL.path) else { return }
        bootstrapAgent(load: false)
        try? FileManager.default.removeItem(at: agentURL)
    }

    private static func bootstrapAgent(load: Bool) {
        let uid = getuid()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = load
            ? ["bootstrap", "gui/\(uid)", agentURL.path]
            : ["bootout", "gui/\(uid)/\(label)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }
}
