import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var presenter: PanelPresenter?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()

        let store = TodoStore.shared
        let presenter = PanelPresenter(store: store)
        self.presenter = presenter

        HotKeyCenter.shared.onTrigger = { [weak presenter] in presenter?.toggle() }
        if store.prefs.hotkeyEnabled {
            HotKeyCenter.shared.register()
        }

        // 首次运行：默认开启开机自启动，之后完全由用户在设置里控制
        if !store.prefs.didBootstrapLoginItem {
            if let error = LoginItem.setEnabled(true) {
                Diag.log("开机自启动注册失败：\(error)")
            }
            store.prefs.didBootstrapLoginItem = true
        }
        store.flush()

        // 每次启动都默认展开面板（无论是手动打开还是开机自启动）
        presenter.show()
    }

    /// 双击 app / 从启动台再次打开已在运行的实例
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        presenter?.show()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard let presenter, !presenter.isVisible else { return }
        presenter.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        TodoStore.shared.flush()
    }

    /// 辅助程序（LSUIElement）默认没有菜单，需要手动装配，
    /// 否则输入框内的 ⌘C / ⌘V / ⌘A / ⌘Z 与 ⌘Q 都不会生效。
    private func buildMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于待办", action: nil, keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏面板", action: #selector(hidePanel), keyEquivalent: "w")
        appMenu.addItem(withTitle: "退出待办", action: #selector(quit), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
        for item in appMenu.items where item.action == #selector(hidePanel) || item.action == #selector(quit) {
            item.target = self
        }
    }

    @objc private func hidePanel() {
        PanelPresenter.shared?.hide()
    }

    @objc private func quit() {
        TodoStore.shared.flush()
        NSApp.terminate(nil)
    }
}
