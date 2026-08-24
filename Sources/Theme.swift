import AppKit
import SwiftUI

// MARK: - 灰阶色板（Figma 风格：纯黑白 + 中性灰，1px 描边，极低饱和）

struct Palette {
    var canvas: Color        // 面板底色
    var surface: Color       // 次级底色（输入区 / 分组）
    var hover: Color         // 悬停底色
    var border: Color        // 1px 描边
    var borderStrong: Color  // 控件描边
    var text: Color          // 主文本
    var textDim: Color       // 次要文本
    var textFaint: Color     // 极弱文本（已完成 / 占位）
    var accent: Color        // 强调（黑 / 白）
    var onAccent: Color      // 强调之上的文字

    static let light = Palette(
        canvas: Color(hex: 0xFFFFFF),
        surface: Color(hex: 0xFAFAFA),
        hover: Color(hex: 0xF2F2F2),
        border: Color(hex: 0xE8E8E8),
        borderStrong: Color(hex: 0xCFCFCF),
        text: Color(hex: 0x111111),
        textDim: Color(hex: 0x7A7A7A),
        textFaint: Color(hex: 0xB5B5B5),
        accent: Color(hex: 0x111111),
        onAccent: Color(hex: 0xFFFFFF)
    )

    static let dark = Palette(
        canvas: Color(hex: 0x1A1A1A),
        surface: Color(hex: 0x202020),
        hover: Color(hex: 0x2A2A2A),
        border: Color(hex: 0x2E2E2E),
        borderStrong: Color(hex: 0x4A4A4A),
        text: Color(hex: 0xEDEDED),
        textDim: Color(hex: 0x8F8F8F),
        textFaint: Color(hex: 0x5E5E5E),
        accent: Color(hex: 0xFFFFFF),
        onAccent: Color(hex: 0x111111)
    )

    static func current(_ scheme: ColorScheme) -> Palette {
        scheme == .dark ? .dark : .light
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

// MARK: - 尺寸与字体常量

enum Metric {
    static let panelWidth: CGFloat = 340
    static let panelHeight: CGFloat = 500
    static let radius: CGFloat = 12
    static let gutter: CGFloat = 12
    /// 卡片四周留出的透明边距，用于渲染柔和投影。
    /// 必须明显大于「模糊半径 + 向下偏移」，否则阴影会在窗口边缘被硬生生截断
    static let shadowMargin: CGFloat = 40
    static let shadowRadius: CGFloat = 18
    static let shadowOffsetY: CGFloat = 6
    /// 面板可调整尺寸的上下限（卡片本体，不含投影边距）
    static let minPanelWidth: CGFloat = 300
    static let maxPanelWidth: CGFloat = 560
    static let minPanelHeight: CGFloat = 360
    static let maxPanelHeight: CGFloat = 900
}

extension Font {
    /// 11 / 12 / 13 三档，接近 Figma 的信息密度
    static let uiTiny = Font.system(size: 10, weight: .medium)
    static let uiSmall = Font.system(size: 11, weight: .regular)
    static let uiSmallMedium = Font.system(size: 11, weight: .medium)
    static let uiBody = Font.system(size: 13, weight: .regular)
    static let uiTitle = Font.system(size: 13, weight: .semibold)
    /// 待办条目正文，略大一点更易读（常规字重，不加粗）
    static let uiItem = Font.system(size: 14, weight: .regular)
}

// MARK: - 基础组件

struct HLine: View {
    var color: Color
    var body: some View {
        Rectangle().fill(color).frame(height: 1)
    }
}

/// 极简图标按钮：默认弱灰，悬停加深并出现浅底
struct IconButton: View {
    var symbol: String
    var size: CGFloat = 11
    var active: Bool = false
    var help: String = ""
    var action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var hover = false

    var body: some View {
        let p = Palette.current(scheme)
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundColor(active ? p.text : (hover ? p.text : p.textDim))
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(active ? p.hover : (hover ? p.hover : .clear))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        // 强制使用“可点击”的小手光标，避免系统自动给出左右缩放符号
        .onContinuousHover { phase in
            switch phase {
            case .active: NSCursor.pointingHand.set()
            case .ended: NSCursor.arrow.set()
            @unknown default: break
            }
        }
        .help(help)
    }
}

/// 文本型按钮（页脚使用）
struct TextButton: View {
    var title: String
    var action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var hover = false

    var body: some View {
        let p = Palette.current(scheme)
        Button(action: action) {
            Text(title)
                .font(.uiSmall)
                .foregroundColor(hover ? p.text : p.textDim)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// 迷你开关，纯灰阶
struct MiniToggle: View {
    var isOn: Bool
    var action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let p = Palette.current(scheme)
        Button(action: action) {
            Capsule()
                .fill(isOn ? p.accent : p.border)
                .frame(width: 28, height: 16)
                .overlay(
                    Capsule().strokeBorder(isOn ? Color.clear : p.borderStrong.opacity(0.5), lineWidth: 1)
                )
                .overlay(
                    Circle()
                        .fill(isOn ? p.onAccent : p.canvas)
                        .frame(width: 12, height: 12)
                        .shadow(color: .black.opacity(0.12), radius: 0.5, y: 0.5)
                        .offset(x: isOn ? 6 : -6)
                )
                .animation(.easeOut(duration: 0.14), value: isOn)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 自定义勾选框：未完成为 1px 圆环，完成后填充置灰圆 + 灰勾
struct CheckCircle: View {
    var done: Bool
    var action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var hover = false

    var body: some View {
        let p = Palette.current(scheme)
        Button(action: action) {
            ZStack {
                // 完成后的圆点也置灰，不再是实心黑
                Circle()
                    .fill(done ? p.textFaint : Color.clear)
                    .frame(width: 15, height: 15)
                Circle()
                    .strokeBorder(done ? Color.clear : (hover ? p.text : p.borderStrong), lineWidth: 1.2)
                    .frame(width: 15, height: 15)
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(p.canvas)
                }
            }
            .frame(width: 20, height: 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// 分组标题：小号、字距略宽、弱灰
struct GroupLabel: View {
    var text: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let p = Palette.current(scheme)
        Text(text)
            .font(.uiTiny)
            .tracking(0.6)
            .foregroundColor(p.textFaint)
    }
}

/// 让编辑态输入框保持无边框、无背景
struct BareTextField: View {
    var placeholder: String
    @Binding var text: String
    var font: Font = .uiBody
    var onSubmit: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let p = Palette.current(scheme)
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(font)
            .foregroundColor(p.text)
            .onSubmit(onSubmit)
    }
}
