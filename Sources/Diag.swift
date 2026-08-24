import AppKit
import Foundation

/// 轻量启动诊断日志：写入 ~/Library/Application Support/TodoBar/launch.log
/// 菜单栏图标是否真的排上了、坐标在哪、快捷键是否注册成功，都靠它定位。
enum Diag {
    private static let queue = DispatchQueue(label: "com.local.todobar.diag")

    static var logURL: URL {
        TodoStore.directoryURL.appendingPathComponent("launch.log")
    }

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss"
        return f
    }()

    static func log(_ message: String) {
        let line = "[\(stamp.string(from: Date()))] \(message)\n"
        queue.async {
            let fm = FileManager.default
            try? fm.createDirectory(at: TodoStore.directoryURL, withIntermediateDirectories: true)
            if let handle = try? FileHandle(forWritingTo: logURL) {
                handle.seekToEndOfFile()
                handle.write(Data(line.utf8))
                try? handle.close()
            } else {
                try? Data(line.utf8).write(to: logURL)
            }
            trim()
        }
    }

    /// 只保留最近 200 行，避免日志无限增长
    private static func trim() {
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count > 240 else { return }
        let kept = lines.suffix(200).joined(separator: "\n")
        try? Data(kept.utf8).write(to: logURL, options: .atomic)
    }

    /// 记录屏幕与菜单栏图标的真实位置，用于判断图标是否被刘海 / 过多图标挤掉
    static func reportStatusItem(_ item: NSStatusItem) {
        var lines: [String] = []
        lines.append("statusItem.isVisible=\(item.isVisible) length=\(item.length)")
        if let window = item.button?.window {
            let frame = window.frame
            lines.append(String(
                format: "icon frame x=%.0f y=%.0f w=%.0f h=%.0f",
                frame.origin.x, frame.origin.y, frame.width, frame.height
            ))
            if let screen = window.screen ?? NSScreen.main {
                let full = screen.frame
                lines.append(String(
                    format: "screen w=%.0f h=%.0f  safeTop=%.0f",
                    full.width, full.height, screen.safeAreaInsets.top
                ))
                if let notch = screen.auxiliaryTopLeftArea {
                    lines.append(String(format: "notch left area maxX=%.0f", notch.maxX))
                }
                if frame.width <= 1 {
                    lines.append("⚠︎ 图标宽度异常，可能未真正排入菜单栏")
                }
            }
        } else {
            lines.append("⚠︎ 图标还没有窗口，说明未被菜单栏接纳")
        }
        log(lines.joined(separator: " | "))
    }
}
