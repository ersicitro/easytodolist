import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 面板根视图

struct PanelRoot: View {
    enum Route { case list, settings, history }

    @ObservedObject var store: TodoStore
    /// 卡片的确切尺寸。预览用 nil，制作回退到默认。
    @ObservedObject var sizeModel: PanelSizeModel
    @Environment(\.colorScheme) private var scheme
    @State private var route: Route

    init(store: TodoStore, sizeModel: PanelSizeModel? = nil, initialRoute: Route = .list) {
        self.store = store
        self.sizeModel = sizeModel ?? PanelSizeModel(size: CGSize(width: Metric.panelWidth, height: Metric.panelHeight))
        _route = State(initialValue: initialRoute)
    }

    var body: some View {
        let p = Palette.current(scheme)
        VStack(spacing: 0) {
            header(p)
            HLine(color: p.border)
            Group {
                switch route {
                case .list: ListPane(store: store)
                case .settings: SettingsPane(store: store)
                case .history: HistoryPane(store: store)
                }
            }
        }
        // 确切宽高，不使用 .infinity 填充，避免事件跟踪时可用宽度瞬时报小导致“卷轴”收缩
        .frame(width: sizeModel.size.width, height: sizeModel.size.height)
        .background(p.canvas)
        .clipShape(RoundedRectangle(cornerRadius: Metric.radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Metric.radius, style: .continuous)
                .strokeBorder(p.border, lineWidth: 1)
        )
        // 右下角拖动手柄：调整面板尺寸
        .overlay(alignment: .bottomTrailing) { resizeGrip(p) }
        // 柔和投影：模糊半径与偏移都小于透明边距，避免在窗口边缘被截断
        .shadow(color: .black.opacity(scheme == .dark ? 0.44 : 0.16),
                radius: Metric.shadowRadius, y: Metric.shadowOffsetY)
        .padding(Metric.shadowMargin)
        .onReceive(NotificationCenter.default.publisher(for: .openHistory)) { _ in
            route = .history
        }
    }

    private func resizeGrip(_ p: Palette) -> some View {
        ZStack {
            PanelResizeHandle()
            Path { path in
                path.move(to: CGPoint(x: 13, y: 4)); path.addLine(to: CGPoint(x: 4, y: 13))
                path.move(to: CGPoint(x: 13, y: 9)); path.addLine(to: CGPoint(x: 9, y: 13))
            }
            .stroke(p.textFaint, style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            .frame(width: 16, height: 16)
            .allowsHitTesting(false)
        }
        .frame(width: 18, height: 18)
        .padding(.trailing, 3)
        .padding(.bottom, 3)
    }

    private func header(_ p: Palette) -> some View {
        HStack(spacing: 6) {
            if route == .list {
                // 便签式翻页：‹  当前页/总页数  ›  +
                IconButton(symbol: "chevron.left", help: "上一页") {
                    store.goPrevPage()
                }
                .opacity(store.canGoPrev ? 1 : 0.25)
                .disabled(!store.canGoPrev)

                Text("\(store.selectedIndex) / \(store.pageCount)")
                    .font(.uiSmallMedium)
                    .foregroundColor(p.text)
                    .frame(minWidth: 34)

                IconButton(symbol: "chevron.right", help: "下一页") {
                    store.goNextPage()
                }
                .opacity(store.canGoNext ? 1 : 0.25)
                .disabled(!store.canGoNext)

                IconButton(symbol: "plus", help: "新建一页") {
                    store.addPage()
                    store.requestFocus()
                }
            } else {
                IconButton(symbol: "chevron.left", help: "返回") { route = .list }
                Text(route == .settings ? "设置" : "历史")
                    .font(.uiTitle)
                    .foregroundColor(p.text)
            }
            Spacer()
            if route == .list {
                IconButton(
                    symbol: store.prefs.pinned ? "pin.fill" : "pin",
                    active: store.prefs.pinned,
                    help: store.prefs.pinned ? "取消置顶（点击别处会自动收起）" : "置顶（不自动收起）"
                ) {
                    store.prefs.pinned.toggle()
                    PanelPresenter.shared?.applyPinState()
                }
                IconButton(symbol: "gearshape", help: "设置") { route = .settings }
            }
        }
        .padding(.horizontal, Metric.gutter)
        .frame(height: 38)
        // 顶部栏充当“标题栏”：拖动这里移动整个面板（不影响列表里的拖拽排序）
        .background(WindowDragHandle())
    }
}

// MARK: - 待办列表

private struct ListPane: View {
    @ObservedObject var store: TodoStore
    @Environment(\.colorScheme) private var scheme
    @State private var draft = ""
    @State private var draggingID: UUID?
    @FocusState private var composerFocused: Bool

    var body: some View {
        let p = Palette.current(scheme)
        let items = store.selectedPage?.items ?? []

        VStack(spacing: 0) {
            // 输入区
            HStack(spacing: 9) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(p.textFaint)
                BareTextField(placeholder: "添加待办，回车确认", text: $draft, font: .uiItem) {
                    store.addItem(draft)
                    draft = ""
                }
                .focused($composerFocused)
            }
            .padding(.horizontal, Metric.gutter)
            .frame(height: 44)
            .background(p.surface)
            HLine(color: p.border)

            // 列表：按添加顺序往下排，完成的留在原位
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if items.isEmpty {
                        emptyState(p)
                    }
                    ForEach(items) { item in
                        TodoRow(item: item, store: store, draggingID: $draggingID)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: .infinity)
        }
        .onAppear { composerFocused = true }
        .onChange(of: store.focusToken) { _ in composerFocused = true }
    }

    private func emptyState(_ p: Palette) -> some View {
        VStack(spacing: 6) {
            Text("暂无待办")
                .font(.uiBody)
                .foregroundColor(p.textFaint)
            Text("在上方输入后回车即可添加")
                .font(.uiSmall)
                .foregroundColor(p.textFaint.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 120)
    }
}

// MARK: - 单条待办

private struct TodoRow: View {
    let item: TodoItem
    @ObservedObject var store: TodoStore
    @Binding var draggingID: UUID?
    @Environment(\.colorScheme) private var scheme
    @State private var hover = false
    @State private var editing = false
    @State private var text = ""
    @FocusState private var editFocused: Bool

    var body: some View {
        let p = Palette.current(scheme)
        let row = HStack(alignment: .top, spacing: 9) {
            CheckCircle(done: item.done) { store.toggle(item.id) }
                .padding(.top, 1)
            if editing {
                BareTextField(placeholder: "", text: $text, font: .uiItem) { commit() }
                    .focused($editFocused)
                    .padding(.top, 2)
                    .onExitCommand { editing = false }
            } else {
                Text(styledTitle(p))
                    .font(.uiItem)
                    .fontWeight(.regular)
                    .lineSpacing(3)
                    .padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(item.done)
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, Metric.gutter - 2)
        .padding(.vertical, 8)
        .background(hover ? p.hover : Color.clear)
        .opacity(draggingID == item.id ? 0.35 : 1)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(count: 2) {
            text = item.title
            editing = true
            editFocused = true
        }

        // 仅未完成、非编辑态可拖动排序；所有行都可作为放置目标以便跨行移动
        return row
            .onDrag(if: !item.done && !editing) {
                draggingID = item.id
                return NSItemProvider(object: item.id.uuidString as NSString)
            }
            .onDrop(
                of: [UTType.text],
                delegate: TodoReorderDelegate(targetID: item.id, store: store, draggingID: $draggingID)
            )
    }

    /// 置灰与划线直接写进 AttributedString：用 foregroundColor / strikethrough 修饰符按条件切换时，
    /// 文案未变的 Text 有时会沿用缓存的旧样式，出现「勾已打上但仍是黑字、没有划线」
    private func styledTitle(_ p: Palette) -> AttributedString {
        var s = AttributedString(item.title)
        s.foregroundColor = item.done ? p.textFaint : p.text
        if item.done {
            s.strikethroughStyle = Text.LineStyle(pattern: .solid, color: p.textDim)
        }
        return s
    }

    private func commit() {
        store.rename(item.id, to: text)
        editing = false
    }
}

/// 拖动排序：悬停到某行时实时把被拖条目移到该行位置
private struct TodoReorderDelegate: DropDelegate {
    let targetID: UUID
    let store: TodoStore
    @Binding var draggingID: UUID?

    func dropEntered(info: DropInfo) {
        guard let dragging = draggingID, dragging != targetID else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            store.reorderItem(dragging, over: targetID)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingID = nil
        return true
    }
}

/// 只有满足条件时才启用 onDrag，避免已完成 / 编辑态被拖走
private extension View {
    @ViewBuilder
    func onDrag(if enabled: Bool, _ provider: @escaping () -> NSItemProvider) -> some View {
        if enabled {
            self.onDrag(provider)
        } else {
            self
        }
    }
}

// MARK: - 设置

private struct SettingsPane: View {
    @ObservedObject var store: TodoStore
    @Environment(\.colorScheme) private var scheme
    @State private var loginEnabled = LoginItem.isEnabled
    @State private var loginError: String?

    var body: some View {
        let p = Palette.current(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                sectionTitle("通用", p)
                row("开机自启动", "登录后自动在菜单栏出现", p) {
                    MiniToggle(isOn: loginEnabled) {
                        let target = !loginEnabled
                        loginError = LoginItem.setEnabled(target)
                        loginEnabled = LoginItem.isEnabled
                        if loginError == nil { loginEnabled = target }
                    }
                }
                if let err = loginError {
                    Text(err)
                        .font(.uiSmall)
                        .foregroundColor(p.textDim)
                        .padding(.horizontal, Metric.gutter)
                        .padding(.bottom, 8)
                }
                HLine(color: p.border)
                row("面板置顶", "点击其他区域不自动收起，可拖动位置", p) {
                    MiniToggle(isOn: store.prefs.pinned) {
                        store.prefs.pinned.toggle()
                        PanelPresenter.shared?.applyPinState()
                    }
                }
                HLine(color: p.border)
                row("快捷键 ⌥Space", "在任意界面呼出 / 收起面板", p) {
                    MiniToggle(isOn: store.prefs.hotkeyEnabled) {
                        store.prefs.hotkeyEnabled.toggle()
                        if store.prefs.hotkeyEnabled {
                            HotKeyCenter.shared.register()
                        } else {
                            HotKeyCenter.shared.unregister()
                        }
                    }
                }
                HLine(color: p.border)
                row("菜单栏显示数量", "图标旁显示未完成条数", p) {
                    MiniToggle(isOn: store.prefs.showCountInMenuBar) {
                        store.prefs.showCountInMenuBar.toggle()
                        PanelPresenter.shared?.refreshStatusItem()
                    }
                }
                HLine(color: p.border)

                sectionTitle("数据", p)
                row("历史归档", "\(store.archive.count) 条已清除记录", p) {
                    TextButton(title: "查看") { NotificationCenter.default.post(name: .openHistory, object: nil) }
                }
                HLine(color: p.border)
                row("本地存储", "~/Library/Application Support/TodoBar", p) {
                    TextButton(title: "在 Finder 中显示") {
                        NSWorkspace.shared.activateFileViewerSelecting([TodoStore.dataURL])
                    }
                }
                HLine(color: p.border)

                HStack {
                    TextButton(title: "退出待办") {
                        store.flush()
                        NSApp.terminate(nil)
                    }
                    Spacer()
                    Text("v1.0")
                        .font(.uiSmall)
                        .foregroundColor(p.textFaint)
                }
                .padding(.horizontal, Metric.gutter)
                .frame(height: 40)
            }
        }
        .onAppear { loginEnabled = LoginItem.isEnabled }
    }

    private func sectionTitle(_ text: String, _ p: Palette) -> some View {
        HStack {
            GroupLabel(text: text)
            Spacer()
        }
        .padding(.horizontal, Metric.gutter)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private func row<Trailing: View>(
        _ title: String,
        _ subtitle: String,
        _ p: Palette,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.uiBody).foregroundColor(p.text)
                Text(subtitle).font(.uiSmall).foregroundColor(p.textDim)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, Metric.gutter)
        .padding(.vertical, 9)
    }
}

// MARK: - 历史

private struct HistoryPane: View {
    @ObservedObject var store: TodoStore
    @Environment(\.colorScheme) private var scheme

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM/dd HH:mm"
        return f
    }()

    var body: some View {
        let p = Palette.current(scheme)
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if store.archive.isEmpty {
                        Text("暂无历史记录")
                            .font(.uiBody)
                            .foregroundColor(p.textFaint)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 140)
                    }
                    ForEach(store.archive) { entry in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: entry.done ? "checkmark" : "minus")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(p.textFaint)
                                .frame(width: 12, height: 16)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.title)
                                    .font(.uiBody)
                                    .foregroundColor(p.textDim)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text("\(entry.pageName) · \(Self.formatter.string(from: entry.archivedAt))")
                                    .font(.uiSmall)
                                    .foregroundColor(p.textFaint)
                            }
                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, Metric.gutter)
                        .padding(.vertical, 7)
                    }
                }
                .padding(.vertical, 4)
            }
            HLine(color: p.border)
            HStack {
                Text("\(store.archive.count) 条记录")
                    .font(.uiSmall)
                    .foregroundColor(p.textDim)
                Spacer()
                if !store.archive.isEmpty {
                    TextButton(title: "清空历史") { store.clearArchive() }
                }
            }
            .padding(.horizontal, Metric.gutter)
            .frame(height: 32)
            .background(p.surface)
        }
    }
}

extension Notification.Name {
    static let openHistory = Notification.Name("TodoBar.openHistory")
}

/// 将所在区域变成“拖动移窗”手柄：在空白处按下拖动会移动整个面板，
/// 而不会把整窗设为 movableByBackground，因此不会与列表里的拖拽排序冲突。
struct WindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}

/// 右下角拖动改变面板尺寸。用屏幕坐标计算位移，避免窗口实时重排时的坐标抖动。
struct PanelResizeHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { GripView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class GripView: NSView {
        private var startFrame = NSRect.zero
        private var startMouse = NSPoint.zero

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .crosshair)
        }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            startFrame = window.frame
            startMouse = NSEvent.mouseLocation
        }

        override func mouseDragged(with event: NSEvent) {
            guard let window else { return }
            let m = Metric.shadowMargin
            let cur = NSEvent.mouseLocation
            let dx = cur.x - startMouse.x
            let dy = cur.y - startMouse.y
            // 右下角：往右拖变宽，往下拖（屏幕 y 减小）变高
            let cardW = min(max(startFrame.width - 2 * m + dx, Metric.minPanelWidth), Metric.maxPanelWidth)
            let cardH = min(max(startFrame.height - 2 * m - dy, Metric.minPanelHeight), Metric.maxPanelHeight)
            let newW = cardW + 2 * m
            let newH = cardH + 2 * m
            var f = startFrame
            f.size = NSSize(width: newW, height: newH)
            f.origin.y = startFrame.maxY - newH // 保持顶部固定，向下生长
            window.setFrame(f, display: true)
            // 同步给 SwiftUI 的确切尺寸（不走 @Published prefs，避免 Store 重绘）
            PanelPresenter.shared?.updateSizeLive(cardWidth: cardW, cardHeight: cardH)
        }

        override func mouseUp(with event: NSEvent) {
            PanelPresenter.shared?.persistCurrentSize()
        }
    }
}
