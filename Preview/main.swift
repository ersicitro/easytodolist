import AppKit
import SwiftUI

// 离屏渲染视觉稿：不依赖录屏权限，也不读写真实数据
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

func demoData() -> AppData {
    var data = AppData()

    var today = TodoPage()
    var done1 = TodoItem(title: "预约周四的会议室")
    done1.done = true
    done1.completedAt = Date()
    var done2 = TodoItem(title: "回复设计评审的邮件")
    done2.done = true
    done2.completedAt = Date()
    // 倒序：最新在上；完成的划线置灰、沉到最后
    today.items = [
        TodoItem(title: "把首页改版的走查意见整理成清单"),
        TodoItem(title: "买咖啡豆"),
        TodoItem(title: "更新组件库版本号"),
        done1,
        done2,
    ]

    var work = TodoPage()
    work.items = [TodoItem(title: "写周报"), TodoItem(title: "对齐下季度目标")]

    var idea = TodoPage()
    idea.items = [TodoItem(title: "试试用灰阶做一版图标")]

    data.pages = [today, work, idea]
    data.selectedPageID = today.id

    var arch1 = ArchivedItem(item: TodoItem(title: "交接账号权限"), pageName: "第 2 页")
    arch1.done = true
    var arch2 = ArchivedItem(item: TodoItem(title: "取快递"), pageName: "第 1 页")
    arch2.done = true
    let arch3 = ArchivedItem(item: TodoItem(title: "旧的想法：做一个日历插件"), pageName: "第 3 页")
    data.archive = [arch1, arch2, arch3]

    return data
}

func render<V: View>(_ view: V, dark: Bool, to path: String) {
    // 包含四周投影边距，否则卡片阴影会被裁切
    let m = Metric.shadowMargin
    let size = NSSize(width: Metric.panelWidth + m * 2, height: Metric.panelHeight + m * 2)
    let host = NSHostingView(rootView: view)
    host.frame = NSRect(origin: .zero, size: size)

    let window = NSWindow(
        contentRect: host.frame,
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = host
    window.setFrameOrigin(NSPoint(x: -8000, y: -8000))
    window.orderBack(nil)
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))

    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
        print("✗ 无法创建位图：\(path)")
        return
    }
    host.cacheDisplay(in: host.bounds, to: rep)
    guard let png = rep.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: URL(fileURLWithPath: path))
    print("✓ \(path)")
    window.orderOut(nil)
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let store = TodoStore.previewStore(demoData())

render(PanelRoot(store: store), dark: false, to: "\(outDir)/list-light.png")
render(PanelRoot(store: store), dark: true, to: "\(outDir)/list-dark.png")
render(PanelRoot(store: store, initialRoute: .settings), dark: false, to: "\(outDir)/settings-light.png")
render(PanelRoot(store: store, initialRoute: .history), dark: true, to: "\(outDir)/history-dark.png")

exit(0)
