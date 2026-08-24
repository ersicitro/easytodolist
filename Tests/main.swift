import Foundation

// 无界面逻辑自测：不触碰真实数据文件
var failed = 0

func check(_ condition: Bool, _ message: String) {
    if condition {
        print("  ✓ \(message)")
    } else {
        print("  ✗ \(message)")
        failed += 1
    }
}

func section(_ title: String) {
    print("\n\(title)")
}

// MARK: 条目增删改

section("条目")
var seed = AppData()
seed.pages = [TodoPage()]
seed.selectedPageID = seed.pages[0].id
let store = TodoStore.previewStore(seed)

store.addItem("  写周报  ")
store.addItem("买咖啡豆")
store.addItem("   ")
check(store.selectedPage?.items.count == 2, "空白输入被忽略，两条待办入库")
check(store.selectedPage?.items.first?.title == "买咖啡豆", "倒序：最新创建的在最上")
check(store.selectedPage?.items.last?.title == "写周报", "先创建的在下，且两端空格被裁掉")
check(store.pendingTotal == 2, "未完成计数为 2")

let coffee = store.selectedPage!.items[0].id
store.toggle(coffee)
var item = store.selectedPage!.items.first { $0.id == coffee }!
check(item.done && item.completedAt != nil, "勾选后标记完成并记录完成时间")
check(store.selectedPage!.items.last?.id == coffee, "完成后沉到最后")
check(store.selectedPage!.items.first?.title == "写周报", "未完成的接替到最上")
check(store.pendingTotal == 1, "未完成计数降为 1")

store.toggle(coffee)
item = store.selectedPage!.items.first { $0.id == coffee }!
check(!item.done && item.completedAt == nil, "再次点击可取消完成")
check(store.selectedPage!.items.first?.id == coffee, "取消完成后回到最上")

store.rename(coffee, to: "买浅烘咖啡豆")
check(store.selectedPage!.items.first { $0.id == coffee }!.title == "买浅烘咖啡豆", "重命名生效")

store.delete(coffee)
check(store.selectedPage?.items.count == 1, "删除后列表只剩 1 条")
check(store.archive.count == 1 && store.archive[0].title == "买浅烘咖啡豆", "被删除的条目进入历史归档")

// MARK: 便签式多页

section("多页")
let firstPageID = store.selectedPageID
let secondID = store.addPage()
check(store.pages.count == 2, "新建页成功")
check(store.selectedPageID == secondID, "新建后自动翻到新页")
check(store.pages.last?.id == secondID, "新页追加到末尾")
check(store.selectedIndex == 2 && store.pageCount == 2, "页序号显示为 2 / 2")
store.addItem("画一版图标")
check(store.pendingTotal == 2, "跨页未完成计数汇总正确")

check(store.canGoPrev && !store.canGoNext, "末页时只能往前翻")
store.goPrevPage()
check(store.selectedPageID == firstPageID, "往前翻回到第一页")
check(store.selectedPage?.items.count == 1, "翻页后读到对应页的数据")
check(!store.canGoPrev && store.canGoNext, "首页时只能往后翻")
store.goNextPage()
check(store.selectedPageID == secondID, "往后翻回到第二页")

// MARK: 拖动排序

section("拖动排序")
var seed2 = AppData()
seed2.pages = [TodoPage()]
seed2.selectedPageID = seed2.pages[0].id
let s2 = TodoStore.previewStore(seed2)
s2.addItem("A")
s2.addItem("B")
s2.addItem("C")
// 倒序后为 [C, B, A]
check(s2.selectedPage!.items.map { $0.title } == ["C", "B", "A"], "新增倒序排列")
let cID = s2.selectedPage!.items[0].id
let aID = s2.selectedPage!.items[2].id
s2.reorderItem(cID, over: aID)
check(s2.selectedPage!.items.map { $0.title } == ["B", "A", "C"], "往下拖落在目标之后")
s2.reorderItem(cID, over: s2.selectedPage!.items.first!.id)
check(s2.selectedPage!.items.map { $0.title } == ["C", "B", "A"], "往上拖落在目标之前")
s2.reorderItem(cID, over: cID)
check(s2.selectedPage!.items.count == 3, "拖到自身无副作用")

// 完成的不参与排序
let bID = s2.selectedPage!.items.first { $0.title == "B" }!.id
s2.toggle(bID)
check(s2.selectedPage!.items.last?.title == "B", "完成的沉到最后")
let doneID = s2.selectedPage!.items.last!.id
let topID = s2.selectedPage!.items.first!.id
s2.reorderItem(topID, over: doneID)
check(s2.selectedPage!.items.last?.id == doneID, "不能把未完成拖到已完成之后")

// MARK: 存储格式

section("存储格式")
var data = AppData()
var page = TodoPage()
var doneItem = TodoItem(title: "已完成的事")
doneItem.done = true
doneItem.completedAt = Date()
page.items = [TodoItem(title: "待做的事"), doneItem]
data.pages = [page]
data.selectedPageID = page.id
data.archive = [ArchivedItem(item: doneItem, pageName: "第 1 页")]
data.prefs.pinned = true

let encoder = JSONEncoder()
encoder.dateEncodingStrategy = .iso8601
let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601

do {
    let raw = try encoder.encode(data)
    let back = try decoder.decode(AppData.self, from: raw)
    check(back.pages.count == 1 && back.pages[0].items.count == 2, "编解码后条目数量一致")
    check(back.pages[0].items[1].done, "完成状态被保留")
    check(back.selectedPageID == page.id, "当前页 ID 被保留")
    check(back.archive.count == 1, "历史归档被保留")
    check(back.prefs.pinned, "偏好设置被保留")
} catch {
    check(false, "编解码不应抛错：\(error)")
}

// 老版本 / 手工编辑过的精简 JSON 也要能读
let partial = #"{"pages":[{"name":"手写的页","items":[{"title":"手写的事"}]}]}"#
do {
    let back = try decoder.decode(AppData.self, from: Data(partial.utf8))
    check(back.pages.count == 1, "缺字段的 JSON 可容错解析")
    check(back.pages[0].items[0].title == "手写的事", "缺字段条目读取正确")
    check(back.pages[0].items[0].done == false, "缺失的 done 字段回落为未完成")
    check(back.prefs.hotkeyEnabled, "缺失的偏好回落为默认值")
} catch {
    check(false, "容错解析不应抛错：\(error)")
}

print("\n\(failed == 0 ? "✓ 全部通过" : "✗ 有 \(failed) 项失败")")
exit(failed == 0 ? 0 : 1)
