import AppKit
import Combine
import SwiftUI

/// 无边框、非激活型悬浮面板：位于所有窗口之上，可跨 Space 与全屏应用显示
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    var onCancel: (() -> Void)?

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

/// NSHostingView 的子类，彻底切断 SwiftUI 重绘对窗口尺寸的反向影响。
/// 根因：每次 hover/state 触发重绘时 NSHostingView 会重新计算 intrinsicContentSize，
/// 通过 Auto Layout 微调窗口宽度，导致“卷轴收缩”的视觉效果。
final class StableHostingView<Content: View>: NSHostingView<Content> {
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    override func invalidateIntrinsicContentSize() {
        // 不转发，彻底阻止 SwiftUI 通过此路径影响窗口尺寸
    }
}

/// 卡片的确切尺寸。只由 resize 逻辑修改，避免用 maxWidth:.infinity 填充布局，
/// 否则事件跟踪（hover / 长按拖动）期间一旦可用宽度被瞬时报小，卡片就会被“卷轴式”收缩。
final class PanelSizeModel: ObservableObject {
    @Published var size: CGSize

    init(size: CGSize) {
        self.size = size
    }
}

final class PanelPresenter: NSObject, NSWindowDelegate {
    static var shared: PanelPresenter?

    private let store: TodoStore
    private let statusItem: NSStatusItem
    private var panel: FloatingPanel!
    private var bag = Set<AnyCancellable>()
    /// 面板最近一次收起的时间：点击菜单栏图标会先触发失焦收起，
    /// 若不做去抖，紧随其后的点击会把面板又打开，导致「点图标关不掉」。
    private var lastHiddenAt = Date.distantPast
    /// 卡片的确切尺寸模型，作为唯一宽高来源
    let sizeModel: PanelSizeModel

    init(store: TodoStore) {
        self.store = store
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // 从 prefs 恢复卡片尺寸，并严格限幅
        let w = CGFloat(store.prefs.panelW ?? Double(Metric.panelWidth))
        let h = CGFloat(store.prefs.panelH ?? Double(Metric.panelHeight))
        let cw = min(max(w, Metric.minPanelWidth), Metric.maxPanelWidth)
        let ch = min(max(h, Metric.minPanelHeight), Metric.maxPanelHeight)
        sizeModel = PanelSizeModel(size: CGSize(width: cw, height: ch))
        super.init()
        PanelPresenter.shared = self
        setUpStatusItem()
        setUpPanel()

        // 数据变化后刷新菜单栏未完成数量
        store.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.refreshStatusItem() }
            }
            .store(in: &bag)
    }

    // MARK: 菜单栏图标

    private func setUpStatusItem() {
        // 显式声明可见，避免系统沿用「上次被用户隐藏」的记忆
        statusItem.isVisible = true
        statusItem.autosaveName = "TodoBarStatusItem"
        guard let button = statusItem.button else {
            Diag.log("⚠︎ statusItem.button 为空，菜单栏图标创建失败")
            return
        }
        applyIconImage(pointSize: 14)
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = "待办 · ⌥Space"
        refreshStatusItem()
        // 菜单栏布局要等一拍才稳定，之后校验图标是否真的排上了；
        // 某些企业安全软件会限制未签名应用注册菜单栏项，此时必须走备用入口
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.verifyIconPlacement()
        }
    }

    private func applyIconImage(pointSize: CGFloat) {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        let image = NSImage(systemSymbolName: "checkmark.circle", accessibilityDescription: "待办")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        statusItem.button?.image = image
    }

    /// 菜单栏图标在屏幕上的位置；返回 nil 说明它没被菜单栏接纳
    private func iconAnchor() -> NSRect? {
        guard let button = statusItem.button, let window = button.window else { return nil }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        guard frame.width > 1 else { return nil }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard NSScreen.screens.contains(where: { $0.frame.contains(center) }) else { return nil }
        return frame
    }

    private func verifyIconPlacement() {
        if iconAnchor() != nil {
            if store.iconHidden { store.iconHidden = false }
            return
        }
        Diag.reportStatusItem(statusItem)
        Diag.log("⚠︎ 图标未能排入菜单栏，面板改用快捷键 / 双击应用呼出")
        store.iconHidden = true
    }

    func refreshStatusItem() {
        guard let button = statusItem.button else { return }
        let count = store.pendingTotal
        // 图标根本没显示时也没必要拼数字
        if store.prefs.showCountInMenuBar && count > 0 && !store.iconHidden {
            button.attributedTitle = NSAttributedString(
                string: " \(count)",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                    .foregroundColor: NSColor.labelColor,
                ]
            )
        } else {
            button.attributedTitle = NSAttributedString(string: "")
        }
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
        } else {
            toggle()
        }
    }

    private func showContextMenu() {
        hide()
        let menu = NSMenu()
        let open = NSMenuItem(title: "打开面板", action: #selector(menuOpen), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())
        let login = NSMenuItem(title: "开机自启动", action: #selector(menuToggleLogin), keyEquivalent: "")
        login.target = self
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)
        let reveal = NSMenuItem(title: "显示数据文件", action: #selector(menuReveal), keyEquivalent: "")
        reveal.target = self
        menu.addItem(reveal)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出待办", action: #selector(menuQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuOpen() { show() }

    @objc private func menuToggleLogin() {
        _ = LoginItem.setEnabled(!LoginItem.isEnabled)
    }

    @objc private func menuReveal() {
        NSWorkspace.shared.activateFileViewerSelecting([TodoStore.dataURL])
    }

    @objc private func menuQuit() {
        store.flush()
        NSApp.terminate(nil)
    }

    // MARK: 面板

    private func setUpPanel() {
        // 窗口比卡片大一圈（shadowMargin），给自绘的柔和投影留出空间
        let margin = Metric.shadowMargin
        panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0,
                                width: Metric.panelWidth + margin * 2,
                                height: Metric.panelHeight + margin * 2),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // 关掉生硬的系统窗口阴影，改用 SwiftUI 自绘的柔和投影
        panel.hasShadow = false
        panel.animationBehavior = .utilityWindow
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.hide() }

        let host = StableHostingView(rootView: PanelRoot(store: store, sizeModel: sizeModel))
        host.frame = panel.contentLayoutRect
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.contentMinSize = NSSize(
            width: Metric.minPanelWidth + Metric.shadowMargin * 2,
            height: Metric.minPanelHeight + Metric.shadowMargin * 2
        )
        panel.contentMaxSize = NSSize(
            width: Metric.maxPanelWidth + Metric.shadowMargin * 2,
            height: Metric.maxPanelHeight + Metric.shadowMargin * 2
        )
        applyStoredSize()
        applyPinState()
    }

    /// 将窗口尺寸恢复为用户上次调整的大小，并同步给 sizeModel
    private func applyStoredSize() {
        let m = Metric.shadowMargin
        let s = sizeModel.size
        var f = panel.frame
        f.size = NSSize(width: s.width + m * 2, height: s.height + m * 2)
        panel.setFrame(f, display: false)
    }

    /// resize 手柄拖拽中：更新 sizeModel（让卡片立刻跟手）但不写 prefs（不触发 Store 重绘）
    func updateSizeLive(cardWidth: CGFloat, cardHeight: CGFloat) {
        sizeModel.size = CGSize(width: cardWidth, height: cardHeight)
    }

    /// 拖动手柄松开后，把当前尺寸和位置落盘保存
    func persistCurrentSize() {
        persistPanelFrame()
        store.flush()
    }

    func applyPinState() {
        // 面板不再整窗随背景拖动（那会抢走列表行的拖拽排序）；
        // 移动面板改为拖动顶部标题栏（见 WindowDragHandle）。
        // 置顶只决定“点别处是否自动收起”。
        panel.isMovableByWindowBackground = false
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        if panel.isVisible {
            hide()
        } else if Date().timeIntervalSince(lastHiddenAt) < 0.35 {
            // 刚刚因为点击图标失焦而收起，这一次点击应当保持收起
            return
        } else {
            show()
        }
    }

    func show() {
        applyStoredSize()
        positionPanel()
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        store.requestFocus()
    }

    func hide() {
        guard panel.isVisible else { return }
        persistPanelFrame()
        panel.orderOut(nil)
        lastHiddenAt = Date()
        store.flush()
    }

    private func positionPanel() {
        let size = panel.frame.size
        let anchorFrame = iconAnchor()

        // 用户拖过的位置就尊重它（无论是否置顶）
        if let x = store.prefs.panelX, let y = store.prefs.panelY {
            let saved = NSPoint(x: x, y: y)
            let fits = NSScreen.screens.contains { $0.visibleFrame.insetBy(dx: -4, dy: -4).contains(saved) }
            if fits {
                panel.setFrameOrigin(saved)
                return
            }
        }

        let screen = anchorFrame.flatMap { frame in
            NSScreen.screens.first { $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) }
        } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var origin: NSPoint
        if let anchor = anchorFrame {
            origin = NSPoint(x: anchor.midX - size.width / 2, y: anchor.minY - size.height - 6)
        } else {
            // 图标没能排入菜单栏时的兜底：固定放主屏右上角。
            origin = NSPoint(x: visible.maxX - size.width - 12, y: visible.maxY - size.height - 6)
        }
        origin.x = min(max(visible.minX + 8, origin.x), visible.maxX - size.width - 8)
        origin.y = max(visible.minY + 8, min(origin.y, visible.maxY - size.height - 6))
        panel.setFrameOrigin(origin)
    }

    /// 仅在收起/退出时保存位置，绝不在拖动过程中写 @Published（否则会触发重绘导致窗口缩小）
    private func persistPanelFrame() {
        let origin = panel.frame.origin
        let m = Metric.shadowMargin
        store.prefs.panelX = Double(origin.x)
        store.prefs.panelY = Double(origin.y)
        store.prefs.panelW = Double(panel.frame.width - m * 2)
        store.prefs.panelH = Double(panel.frame.height - m * 2)
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        guard !store.prefs.pinned else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if !self.panel.isKeyWindow { self.hide() }
        }
    }
}
