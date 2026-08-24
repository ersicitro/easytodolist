import Foundation
import Combine

// MARK: - 数据模型

struct TodoItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var done = false
    var createdAt = Date()
    var completedAt: Date?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
    }

    init(title: String) {
        self.title = title
    }
}

struct TodoPage: Identifiable, Codable, Hashable {
    var id = UUID()
    var items: [TodoItem] = []
    var createdAt = Date()

    var pendingCount: Int { items.lazy.filter { !$0.done }.count }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        items = try c.decodeIfPresent([TodoItem].self, forKey: .items) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    init() {}
}

/// 被清除 / 删除的条目不会真的消失，进入历史归档，满足「全部历史本地存储」。
struct ArchivedItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var pageName: String
    var done: Bool
    var archivedAt = Date()

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        pageName = try c.decodeIfPresent(String.self, forKey: .pageName) ?? ""
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        archivedAt = try c.decodeIfPresent(Date.self, forKey: .archivedAt) ?? Date()
    }

    init(item: TodoItem, pageName: String) {
        title = item.title
        self.pageName = pageName
        done = item.done
    }
}

struct Preferences: Codable {
    var hideCompleted = false
    /// 面板置顶：点击其他地方不自动收起
    var pinned = false
    var hotkeyEnabled = true
    var showCountInMenuBar = true
    var didBootstrapLoginItem = false
    /// 置顶后用户拖动过的面板位置
    var panelX: Double?
    var panelY: Double?
    /// 用户调整过的面板尺寸（卡片本体）
    var panelW: Double?
    var panelH: Double?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hideCompleted = try c.decodeIfPresent(Bool.self, forKey: .hideCompleted) ?? false
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        hotkeyEnabled = try c.decodeIfPresent(Bool.self, forKey: .hotkeyEnabled) ?? true
        showCountInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .showCountInMenuBar) ?? true
        didBootstrapLoginItem = try c.decodeIfPresent(Bool.self, forKey: .didBootstrapLoginItem) ?? false
        panelX = try c.decodeIfPresent(Double.self, forKey: .panelX)
        panelY = try c.decodeIfPresent(Double.self, forKey: .panelY)
        panelW = try c.decodeIfPresent(Double.self, forKey: .panelW)
        panelH = try c.decodeIfPresent(Double.self, forKey: .panelH)
    }
}

struct AppData: Codable {
    var pages: [TodoPage] = []
    var selectedPageID: UUID?
    var archive: [ArchivedItem] = []
    var prefs = Preferences()

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pages = try c.decodeIfPresent([TodoPage].self, forKey: .pages) ?? []
        selectedPageID = try c.decodeIfPresent(UUID.self, forKey: .selectedPageID)
        archive = try c.decodeIfPresent([ArchivedItem].self, forKey: .archive) ?? []
        prefs = try c.decodeIfPresent(Preferences.self, forKey: .prefs) ?? Preferences()
    }
}

// MARK: - 存储

final class TodoStore: ObservableObject {
    static let shared = TodoStore()

    @Published private(set) var pages: [TodoPage] = []
    @Published private(set) var selectedPageID: UUID = UUID()
    @Published private(set) var archive: [ArchivedItem] = []
    @Published var prefs = Preferences() {
        didSet { scheduleSave() }
    }
    /// 面板每次显示时 +1，用于让输入框自动获得焦点
    @Published private(set) var focusToken = 0
    /// 菜单栏排不下图标（不落盘，仅本次运行有效）
    @Published var iconHidden = false

    private var saveWork: DispatchWorkItem?
    /// 预览 / 测试用实例不落盘
    private let persists: Bool

    static var directoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("TodoBar", isDirectory: true)
    }

    static var dataURL: URL { directoryURL.appendingPathComponent("data.json") }

    private init() {
        persists = true
        var data = AppData()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let raw = try? Data(contentsOf: Self.dataURL),
           let decoded = try? decoder.decode(AppData.self, from: raw) {
            data = decoded
        }
        apply(data)
    }

    /// 仅用于离屏渲染视觉稿，不读写磁盘
    static func previewStore(_ data: AppData) -> TodoStore {
        TodoStore(preview: data)
    }

    private init(preview data: AppData) {
        persists = false
        apply(data)
    }

    // MARK: 读写

    private func apply(_ input: AppData) {
        var data = input
        if data.pages.isEmpty {
            data.pages = [TodoPage()]
        }
        pages = data.pages
        archive = data.archive
        prefs = data.prefs
        selectedPageID = data.selectedPageID.flatMap { id in
            pages.contains(where: { $0.id == id }) ? id : nil
        } ?? pages[0].id
    }

    private func snapshot() -> AppData {
        var data = AppData()
        data.pages = pages
        data.selectedPageID = selectedPageID
        data.archive = archive
        data.prefs = prefs
        return data
    }

    private func scheduleSave() {
        guard persists else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.writeNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    func flush() {
        saveWork?.cancel()
        saveWork = nil
        writeNow()
    }

    private func writeNow() {
        guard persists else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        guard let raw = try? encoder.encode(snapshot()) else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.directoryURL, withIntermediateDirectories: true)
        try? raw.write(to: Self.dataURL, options: .atomic)
    }

    // MARK: 查询

    var selectedPage: TodoPage? { pages.first(where: { $0.id == selectedPageID }) }

    var pendingTotal: Int { pages.reduce(0) { $0 + $1.pendingCount } }

    private func pageIndex(_ id: UUID) -> Int? { pages.firstIndex(where: { $0.id == id }) }

    /// 当前页序号（1-based）与总页数，供“2 / 5”展示
    var selectedIndex: Int { (pageIndex(selectedPageID) ?? 0) + 1 }
    var pageCount: Int { pages.count }
    var canGoPrev: Bool { (pageIndex(selectedPageID) ?? 0) > 0 }
    var canGoNext: Bool { (pageIndex(selectedPageID) ?? 0) < pages.count - 1 }

    /// 归档时用“第 N 页”作为来源标识
    private func pageLabel(_ index: Int) -> String { "第 \(index + 1) 页" }

    // MARK: 条目操作

    func addItem(_ rawTitle: String) {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let pi = pageIndex(selectedPageID) else { return }
        // 倒序：最新创建的插到最上面
        pages[pi].items.insert(TodoItem(title: title), at: 0)
        scheduleSave()
    }

    func toggle(_ itemID: UUID) {
        guard let pi = pageIndex(selectedPageID),
              let ii = pages[pi].items.firstIndex(where: { $0.id == itemID }) else { return }
        var item = pages[pi].items.remove(at: ii)
        item.done.toggle()
        item.completedAt = item.done ? Date() : nil
        if item.done {
            // 完成的一定沉到最后
            pages[pi].items.append(item)
        } else {
            // 取消完成视为重新激活，回到最上面
            pages[pi].items.insert(item, at: 0)
        }
        scheduleSave()
    }

    func rename(_ itemID: UUID, to rawTitle: String) {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty,
              let pi = pageIndex(selectedPageID),
              let ii = pages[pi].items.firstIndex(where: { $0.id == itemID }) else { return }
        pages[pi].items[ii].title = title
        scheduleSave()
    }

    func delete(_ itemID: UUID) {
        guard let pi = pageIndex(selectedPageID),
              let ii = pages[pi].items.firstIndex(where: { $0.id == itemID }) else { return }
        let item = pages[pi].items.remove(at: ii)
        archive.insert(ArchivedItem(item: item, pageName: pageLabel(pi)), at: 0)
        trimArchive()
        scheduleSave()
    }

    func clearCompleted() {
        guard let pi = pageIndex(selectedPageID) else { return }
        let done = pages[pi].items.filter { $0.done }
        guard !done.isEmpty else { return }
        pages[pi].items.removeAll { $0.done }
        for item in done {
            archive.insert(ArchivedItem(item: item, pageName: pageLabel(pi)), at: 0)
        }
        trimArchive()
        scheduleSave()
    }

    func moveItem(_ itemID: UUID, toPage pageID: UUID) {
        guard pageID != selectedPageID,
              let from = pageIndex(selectedPageID),
              let to = pageIndex(pageID),
              let ii = pages[from].items.firstIndex(where: { $0.id == itemID }) else { return }
        let item = pages[from].items.remove(at: ii)
        pages[to].items.append(item)
        scheduleSave()
    }

    /// 拖动排序：把 draggedID 移到 targetID 所在位置（仅在未完成条目之间）
    func reorderItem(_ draggedID: UUID, over targetID: UUID) {
        guard draggedID != targetID, let pi = pageIndex(selectedPageID) else { return }
        var items = pages[pi].items
        guard let from = items.firstIndex(where: { $0.id == draggedID }),
              let to = items.firstIndex(where: { $0.id == targetID }) else { return }
        // 完成的始终在后，不参与排序
        guard !items[from].done, !items[to].done else { return }
        let moved = items.remove(at: from)
        // 删除后重新定位目标：往下拖落在目标之后，往上拖落在目标之前
        let dest = items.firstIndex(where: { $0.id == targetID }).map { from < to ? $0 + 1 : $0 } ?? to
        items.insert(moved, at: min(max(dest, 0), items.count))
        pages[pi].items = items
        scheduleSave()
    }

    private func trimArchive() {
        if archive.count > 500 { archive.removeLast(archive.count - 500) }
    }

    func clearArchive() {
        archive.removeAll()
        scheduleSave()
    }

    // MARK: 页面操作（便签式：无名称、不可删除、可前后翻）

    func goPrevPage() {
        guard let pi = pageIndex(selectedPageID), pi > 0 else { return }
        selectedPageID = pages[pi - 1].id
        scheduleSave()
    }

    func goNextPage() {
        guard let pi = pageIndex(selectedPageID), pi < pages.count - 1 else { return }
        selectedPageID = pages[pi + 1].id
        scheduleSave()
    }

    /// 新建一页并跳过去；新页始终追加到末尾
    @discardableResult
    func addPage() -> UUID {
        let page = TodoPage()
        pages.append(page)
        selectedPageID = page.id
        scheduleSave()
        return page.id
    }

    // MARK: 其它

    func requestFocus() {
        focusToken += 1
    }
}
