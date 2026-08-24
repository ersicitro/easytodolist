import AppKit
import Carbon.HIToolbox

/// 全局快捷键（⌥Space）。使用 Carbon HotKey，无需辅助功能权限。
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    var onTrigger: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var handlerInstalled = false

    private init() {}

    func register() {
        guard hotKeyRef == nil else { return }
        installHandlerIfNeeded()
        let hotKeyID = EventHotKeyID(signature: OSType(0x54_44_4F_42), id: 1) // 'TDOB'
        let status = RegisterEventHotKey(
            UInt32(kVK_Space),
            UInt32(optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        Diag.log(status == noErr
            ? "hotkey ⌥Space 注册成功"
            : "⚠︎ hotkey ⌥Space 注册失败 status=\(status)（可能已被其他软件占用）")
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, _ -> OSStatus in
                DispatchQueue.main.async { HotKeyCenter.shared.onTrigger?() }
                return noErr
            },
            1,
            &spec,
            nil,
            &handlerRef
        )
    }
}
