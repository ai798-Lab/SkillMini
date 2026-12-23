import SwiftUI
import AppKit
import SkillMiniCore

// 设计令牌：和 design/ui/硬件风稿v2.html 顶部的 :root / html.dark 一一对应。
// 改颜色、字号、间距只改这里。

extension Color {
    /// 浅色 / 深色各给一个 0xRRGGBB
    init(l: UInt32, d: UInt32, la: Double = 1, da: Double = 1) {
        func ns(_ v: UInt32, _ a: Double) -> NSColor {
            NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                    blue: CGFloat(v & 0xFF) / 255, alpha: a)
        }
        self.init(nsColor: NSColor(name: nil) { ap in
            ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? ns(d, da) : ns(l, la)
        })
    }
    init(hex: UInt32, a: Double = 1) { self.init(l: hex, d: hex, la: a, da: a) }
}

enum T {
    // 机身、面板、托盘
    static let chassis = Color(l: 0xE6E3DC, d: 0x1E1E21)
    static let chassis2 = Color(l: 0xDEDAD2, d: 0x19191B)
    static let panel = Color(l: 0xEEECE7, d: 0x27272B)
    static let tray = Color(l: 0xDCD9D2, d: 0x1D1D20)
    static let trayEdge = Color(l: 0x000000, d: 0x000000, la: 0.13, da: 0.55)
    // 键帽
    static let cap = Color(l: 0xFAF9F6, d: 0x3E3E43)
    static let cap2 = Color(l: 0xECEAE4, d: 0x323236)
    static let capEdge = Color(l: 0xC3BFB6, d: 0x141416)
    static let capDk = Color(l: 0x3B3B3E, d: 0xE9E8E4)
    static let capDk2 = Color(l: 0x2E2E31, d: 0xD3D2CD)
    static let capHi = Color(l: 0xFFFFFF, d: 0xFFFFFF, la: 1, da: 0.14)
    // 文字
    static let ink = Color(l: 0x1C1B19, d: 0xF2F1ED)
    static let ink2 = Color(l: 0x4B4843, d: 0xCBC8C1)
    static let ink3 = Color(l: 0x625E57, d: 0xB0ADA6)
    static let ink4 = Color(l: 0xB4B0A7, d: 0x5B5954)
    static let line = Color(l: 0x1C1B19, d: 0xFFFFFF, la: 0.09, da: 0.07)
    // 液晶屏（深浅色下都是黑屏）
    static let lcd = Color(l: 0x0E0E0F, d: 0x070708)
    static let lcdInk = Color(hex: 0xEEEBE5)
    static let lcdDim = Color(hex: 0x8A867E)
    static let lcdOff = Color(l: 0x1E1D1C, d: 0x17171A)
    static let lcdText = Color(hex: 0xCFCBC3)
    static let lcdLine = Color(hex: 0x1D1D1F)
    // 品牌橙
    static let org = Color(l: 0xF26A1B, d: 0xFF8A3D)
    static let orgLit = Color(l: 0xFF8A3D, d: 0xFF9A55)
    static let orgDeep = Color(l: 0xB84A0C, d: 0xC2560F)
    static let onOrg = Color(hex: 0x1E1206)
    // 状态色：只用于状态
    static let red = Color(hex: 0xE8452C)
    static let amb = Color(hex: 0xF2A413)
    static let grn = Color(hex: 0x2DB665)
    static let redInk = Color(l: 0xB03A27, d: 0xEDA498)
    static let ambInk = Color(l: 0x7A5A12, d: 0xF2CE86)

    // 圆角
    static let rPanel: CGFloat = 14, rCap: CGFloat = 10, rSm: CGFloat = 6

    // 字号：10 / 11 / 12 / 13 / 15 / 17 / 24 / 34
    static func mono(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: size, weight: w, design: .monospaced) }
    static func ui(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: size, weight: w) }
    /// 字距：阿拉伯文要连写、泰文有上下标符号，拉开字距会把字拆散，这两种语言一律不加
    static func trk(_ v: CGFloat) -> CGFloat { ["ar", "th"].contains(Loc.lang) ? 0 : v }

    static let capGradient = LinearGradient(colors: [cap, cap2], startPoint: .top, endPoint: .bottom)
    static let capGradientDown = LinearGradient(colors: [cap2, cap], startPoint: .top, endPoint: .bottom)
    static let orgGradient = LinearGradient(colors: [Color(hex: 0xFF8E45), Color(hex: 0xF0621A)], startPoint: .top, endPoint: .bottom)
}

// MARK: - 小标题（等宽大写）

struct MonoLabel: View {
    let text: String
    var color: Color = T.ink3
    var tracking: CGFloat = 1.4
    init(_ t: String, color: Color = T.ink3, tracking: CGFloat = 1.4) { text = t; self.color = color; self.tracking = tracking }
    /// 中文小标题用界面字体、正常字距；只有纯数字 / 英文（产品名、编号）才用等宽字
    /// 其他语言：只要是文字（不只是数字符号）就用界面字体、不拉字距——等宽加字距在德语里太宽，在阿拉伯语里会把连写的字母拆开
    var word: Bool {
        if text.unicodeScalars.contains(where: { $0.value >= 0x2E80 }) { return true }
        return Loc.lang != "zh-Hans" && text.unicodeScalars.contains { CharacterSet.letters.contains($0) }
    }
    var body: some View {
        Text(text).font(word ? T.ui(11, .medium) : T.mono(10)).tracking(T.trk(word ? 0.2 : tracking))
            .foregroundStyle(color).lineLimit(1)
    }
}

// MARK: - 键帽

enum KeyKind { case plain, orange, dark, danger }

struct CapFace: View {
    var radius: CGFloat = 8
    var pressed = false
    var kind: KeyKind = .plain
    var ring = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let fill: LinearGradient = {
            switch kind {
            case .orange: return T.orgGradient
            case .dark: return LinearGradient(colors: [T.capDk, T.capDk2], startPoint: .top, endPoint: .bottom)
            default: return pressed ? T.capGradientDown : T.capGradient
            }
        }()
        let edge: Color = kind == .orange ? T.orgDeep : (kind == .dark ? Color(hex: 0x111111) : T.capEdge)
        let hi: Color = kind == .orange ? .white.opacity(0.35) : (kind == .dark ? .white.opacity(0.12) : T.capHi)
        let soft: Color = kind == .orange ? Color(hex: 0xF2651D, a: 0.32) : .black.opacity(scheme == .dark ? 0.4 : 0.10)
        shape.fill(fill)
            .overlay(shape.strokeBorder(LinearGradient(colors: [hi, hi.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1))
            .overlay(pressed ? shape.fill(.black.opacity(kind == .orange ? 0.10 : 0.05)) : nil)
            .overlay(ring ? shape.strokeBorder(T.org, lineWidth: 2) : nil)
            .background(shape.fill(edge).offset(y: pressed ? 0 : 1.5))
            .shadow(color: soft.opacity(pressed ? 0.3 : 1), radius: pressed ? 0.5 : (kind == .orange ? 6 : 4), y: pressed ? 0.5 : 3)
    }
}

struct KeyStyle: ButtonStyle {
    var kind: KeyKind = .plain
    var height: CGFloat = 32
    var square = false
    func makeBody(configuration: Configuration) -> some View {
        KeyBody(configuration: configuration, kind: kind, height: height, square: square)
    }
    private struct KeyBody: View {
        let configuration: Configuration
        let kind: KeyKind, height: CGFloat, square: Bool
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var rm
        var body: some View {
            let down = configuration.isPressed
            let fg: Color = kind == .orange ? T.onOrg : (kind == .dark ? T.panel : (kind == .danger ? T.redInk : T.ink))
            configuration.label
                .font(T.ui(height <= 24 ? 12 : 13, .semibold))
                .foregroundStyle(fg)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, square ? 0 : (height >= 36 ? 20 : (height <= 24 ? 8 : 12)))
                .frame(width: square ? height : nil, height: height)
                .background(CapFace(radius: height >= 36 ? 10 : (height <= 24 ? 6 : 8), pressed: down, kind: kind == .danger ? .plain : kind))
                .offset(y: down && !rm ? 1.5 : 0)
                .opacity(enabled ? 1 : 0.45)
                .animation(rm ? nil : .easeOut(duration: 0.09), value: down)
                .contentShape(Rectangle())
        }
    }
}

extension View {
    func key(_ kind: KeyKind = .plain, height: CGFloat = 32, square: Bool = false) -> some View {
        buttonStyle(KeyStyle(kind: kind, height: height, square: square))
    }
}

/// 键帽里的快捷键小字
struct KeyHint: View {
    let text: String
    init(_ t: String) { text = t }
    // 数字、灯阵、进度条在从右往左的语言里也保持从左往右，不然数字会倒过来
    var body: some View { ltrBody.environment(\.layoutDirection, .leftToRight) }
    @ViewBuilder var ltrBody: some View { Text(text).font(T.mono(10, .medium)).opacity(0.55) }
}

// MARK: - 状态灯

struct LED: View {
    var color: Color? = nil      // nil = 熄灭
    var size: CGFloat = 7
    var body: some View {
        Circle().fill(color ?? T.ink4)
            .frame(width: size, height: size)
            .overlay(color.map { c in Circle().stroke(c.opacity(0.22), lineWidth: 2).padding(-1) })
            .shadow(color: (color ?? .clear).opacity(0.9), radius: color == nil ? 0 : 3.5)
    }
}

// MARK: - 液晶屏

struct LCDPanel<Content: View>: View {
    var radius: CGFloat = T.rPanel
    @ViewBuilder var content: Content
    var body: some View {
        let inner = RoundedRectangle(cornerRadius: radius - 4, style: .continuous)
        content
            .background(T.lcd)
            .overlay(Scanlines().allowsHitTesting(false))
            .overlay(LinearGradient(stops: [.init(color: .white.opacity(0.065), location: 0), .init(color: .clear, location: 0.32)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing).allowsHitTesting(false))
            .clipShape(inner)
            .overlay(inner.stroke(.black.opacity(0.6), lineWidth: 1))
            .padding(4)
            .background(TrayFace(radius: radius))
            .environment(\.colorScheme, .dark)
    }
}

private struct Scanlines: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.white.opacity(0.022)))
                y += 3
            }
        }
    }
}

// MARK: - 托盘（下沉区域）

struct TrayFace: View {
    var radius: CGFloat = T.rPanel
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(T.tray.shadow(.inner(color: T.trayEdge, radius: 2, y: 2)))
            .overlay(shape.strokeBorder(.black.opacity(0.05), lineWidth: 0.5))
            .background(shape.fill(Color(l: 0xFFFFFF, d: 0xFFFFFF, la: 0.8, da: 0.05)).offset(y: 1))
    }
}

/// 小下沉槽：搜索框、分段键底、排行条底
struct WellFace: View {
    var radius: CGFloat = 8
    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(T.tray.shadow(.inner(color: .black.opacity(0.18), radius: 1.5, y: 1)))
    }
}

// MARK: - 清单行

struct StripFace: View {
    var selected = false
    var hovering = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        shape.fill(T.capGradient)
            .overlay(shape.strokeBorder(LinearGradient(colors: [T.capHi.opacity(0.7), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
            .overlay(selected ? shape.strokeBorder(T.org, lineWidth: 2) : nil)
            .shadow(color: selected ? T.org.opacity(0.16) : .black.opacity(scheme == .dark ? 0.4 : 0.08),
                    radius: selected ? 8 : (hovering ? 5 : 0.75), y: selected ? 6 : (hovering ? 4 : 1))
    }
}

// MARK: - 调用次数读数屏

struct Readout: View {
    /// nil = 还没统计过，显示「—」，不能写成 0
    let count: Int?
    init(value: Int?) { count = value }
    var value: Int { count ?? 0 }
    var unit = L("90 天")
    // 数字、灯阵、进度条在从右往左的语言里也保持从左往右，不然数字会倒过来
    var body: some View { ltrBody.environment(\.layoutDirection, .leftToRight) }
    @ViewBuilder var ltrBody: some View {
        let hot = value >= 100
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(count == nil ? "—" : value >= 10_000 ? String(format: "%.1fK", Double(value) / 1000) : "\(value)")
                .font(T.mono(15, .bold)).monospacedDigit()
                .foregroundStyle(value == 0 ? T.lcdDim : Color(hex: 0xFF8A3D))
                .shadow(color: value == 0 ? .clear : Color(hex: 0xFF8A3D, a: 0.55), radius: 4)
            Text(unit).font(T.ui(10, .medium)).foregroundStyle(T.lcdDim)
        }
        .lineLimit(1).fixedSize()
        .padding(.horizontal, 8)
        .frame(minWidth: 64, alignment: .trailing)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill((hot ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x1A0E07), Color(hex: 0x0E0E0F)], startPoint: .top, endPoint: .bottom))
                           : AnyShapeStyle(T.lcd)).shadow(.inner(color: .black.opacity(0.8), radius: 2, y: 1)))
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(l: 0xFFFFFF, d: 0xFFFFFF, la: 0.6, da: 0.06)).offset(y: 1))
        )
        .accessibilityLabel(count == nil ? L("还没统计调用次数") : L("近 90 天调用 %@ 次", value))
    }
}

// MARK: - 拨动开关（原生 Toggle 换皮）

struct SlideToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Inner(configuration: configuration) }
    private struct Inner: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var rm
        var body: some View {
            let on = configuration.isOn
            Button { configuration.isOn.toggle() } label: {
                ZStack(alignment: on ? .trailing : .leading) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill((on ? AnyShapeStyle(T.org) : AnyShapeStyle(T.tray)).shadow(.inner(color: .black.opacity(0.28), radius: 1.5, y: 1)))
                    Circle().fill(on ? Color.white : T.ink4).frame(width: 6, height: 6)
                        .shadow(color: on ? .white : .clear, radius: 3)
                        .frame(maxWidth: .infinity, alignment: on ? .leading : .trailing).padding(.horizontal, 8)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(LinearGradient(colors: [.white, Color(hex: 0xE2DFD8)], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white, lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                        .frame(width: 20, height: 20).padding(2)
                }
                .frame(width: 44, height: 24)
                .animation(rm ? nil : .spring(response: 0.22, dampingFraction: 0.9), value: on)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(enabled ? 1 : 0.4)
            .accessibilityValue(on ? L("已启用") : L("已停用"))
        }
    }
}

/// 勾选框（原生 Toggle 换皮）
struct CheckToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Inner(configuration: configuration) }
    private struct Inner: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            Button { configuration.isOn.toggle() } label: {
                HStack(alignment: .top, spacing: 12) {
                    let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
                    ZStack {
                        if configuration.isOn {
                            shape.fill(T.org).background(shape.fill(T.orgDeep).offset(y: 1))
                            Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                        } else {
                            shape.fill(T.capGradient).overlay(shape.strokeBorder(T.capEdge, lineWidth: 1))
                        }
                    }
                    .frame(width: 16, height: 16)
                    .opacity(enabled ? 1 : 0.35)
                    configuration.label
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - 小标签

enum ChipKind { case plain, orange, amber, red }

struct Chip: View {
    let text: String
    var kind: ChipKind = .plain
    init(_ t: String, _ k: ChipKind = .plain) { text = t; kind = k }
    var body: some View {
        let (bg, fg): (Color, Color) = {
            switch kind {
            case .plain: return (T.ink.opacity(0.08), T.ink2)
            case .orange: return (T.org, T.onOrg)
            case .amber: return (T.amb.opacity(0.22), T.ambInk)
            case .red: return (T.red.opacity(0.16), T.redInk)
            }
        }()
        Text(text).font(T.mono(10)).tracking(T.trk(0.6)).foregroundStyle(fg).lineLimit(1).fixedSize()
            .padding(.horizontal, 8).frame(height: 16)
            .background(bg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

/// 液晶屏里的描边标签
struct LCDTag: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(T.mono(10)).tracking(T.trk(0.6)).foregroundStyle(Color(hex: 0xBDB8AF)).lineLimit(1).fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(hex: 0x34312D), lineWidth: 1))
    }
}

// MARK: - 5×7 点阵数字

struct DotMatrix: View {
    let text: String
    var dot: CGFloat = 11
    var on: Color = Color(hex: 0xFF8A3D)
    var off: Color = Color(hex: 0x1E1D1C)

    static let glyphs: [Character: [String]] = [
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"], "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"], "3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"], "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"], "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"], "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"], ".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
    ]

    // 数字、灯阵、进度条在从右往左的语言里也保持从左往右，不然数字会倒过来
    var body: some View { ltrBody.environment(\.layoutDirection, .leftToRight) }
    @ViewBuilder var ltrBody: some View {
        let gap = max(1.5, dot * 0.26), cell = dot + gap, cw = 5 * cell + cell * 0.8
        let chars = Array(text)
        let w = CGFloat(chars.count) * cw - cell * 0.8 - gap, h = 7 * cell - gap
        Canvas { ctx, _ in
            var glow = ctx
            glow.addFilter(.shadow(color: on.opacity(0.75), radius: dot * 0.45))
            for (k, ch) in chars.enumerated() {
                guard let g = Self.glyphs[ch] else { continue }
                let x0 = CGFloat(k) * cw
                for r in 0..<7 { for (c, bit) in g[r].enumerated() {
                    let rect = CGRect(x: x0 + CGFloat(c) * cell, y: CGFloat(r) * cell, width: dot, height: dot)
                    let p = Path(roundedRect: rect, cornerRadius: dot * 0.24)
                    if bit == "1" { glow.fill(p, with: .color(on)) } else { ctx.fill(p, with: .color(off)) }
                } }
            }
        }
        .frame(width: max(w, 1), height: h)
        .accessibilityLabel(text)
    }
}

// MARK: - 格子条（描述长度、剩余天数）

struct SegBar: View {
    let count: Int
    let filled: Int
    var fill: Color = T.grn
    var height: CGFloat = 8
    // 数字、灯阵、进度条在从右往左的语言里也保持从左往右，不然数字会倒过来
    var body: some View { ltrBody.environment(\.layoutDirection, .leftToRight) }
    @ViewBuilder var ltrBody: some View {
        HStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2).fill(i < filled ? fill : T.ink.opacity(0.10)).frame(height: height)
            }
        }
    }
}

// MARK: - 分段键

struct SegKeys<V: Hashable>: View {
    let options: [(V, String)]
    @Binding var selection: V
    @Environment(\.accessibilityReduceMotion) private var rm
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { v, label in
                let on = v == selection
                Button { selection = v } label: {
                    HStack(spacing: 8) {
                        if on { Circle().fill(T.orgLit).frame(width: 5, height: 5).shadow(color: T.orgLit, radius: 2.5) }
                        Text(label).font(T.ui(12, .semibold)).foregroundStyle(on ? T.ink : T.ink2).lineLimit(1).fixedSize()
                    }
                    .padding(.horizontal, 12).frame(height: 24)
                    .background(on ? RoundedRectangle(cornerRadius: 6, style: .continuous).fill(T.capGradient)
                        .background(RoundedRectangle(cornerRadius: 6).fill(T.capEdge).offset(y: 1))
                        .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1) : nil)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(WellFace(radius: 9))
        .animation(rm ? nil : .easeOut(duration: 0.15), value: selection)
    }
}

// MARK: - 提示行

struct HintLine: View {
    let text: String
    var led: Color? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            LED(color: led).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            Text(text).font(T.ui(12)).foregroundStyle(T.ink2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 浮层按 App 真实的深浅色来画（外框和字一起）。
/// 浮层挂在深色液晶面板上时，SwiftUI 会让浮层继承面板强制的深色：浅色系统里冒出深色浮层，或底和字对不上、字看不清。
/// 用法：把 `.popover(...)` 换成 `.tipPopover(...)`。按钮本身仍保持它所在位置的深浅色。
extension View {
    func tipPopover<P: View>(isPresented: Binding<Bool>, arrowEdge: Edge = .top, @ViewBuilder content: @escaping () -> P) -> some View {
        modifier(TipPopover(isPresented: isPresented, arrowEdge: arrowEdge, tip: content))
    }
}
private struct TipPopover<P: View>: ViewModifier {
    @Binding var isPresented: Bool
    let arrowEdge: Edge
    let tip: () -> P
    @Environment(\.colorScheme) private var here
    @State private var dark = TipPopoverAppearance.isDark
    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, here)
            .popover(isPresented: $isPresented, arrowEdge: arrowEdge) {
                // 字和底色在同一处取深浅色，不管浮层外框怎么画，对比度都够
                tip().foregroundStyle(T.ink).background(T.panel)
            }
            .environment(\.colorScheme, dark ? .dark : .light)
            // 设置里换外观、或者跟随系统时系统换了深浅色，浮层跟着换
            .onReceive(NSApp.publisher(for: \.effectiveAppearance)) { _ in dark = TipPopoverAppearance.isDark }
    }
}
enum TipPopoverAppearance {
    static var isDark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
}

/// ⓘ：悬停一句话，点开看全文
struct InfoTip: View {
    let text: String
    var color: Color = T.ink3
    @State private var show = false
    var body: some View {
        Button { show.toggle() } label: { Image(systemName: "info.circle").font(.system(size: 11)) }
            .buttonStyle(.plain)
            .foregroundStyle(color)
            .help(text)
            .accessibilityLabel(L("说明"))
            .accessibilityHint(text)
            .tipPopover(isPresented: $show) {
                Text(text).font(T.ui(13)).padding(16).frame(width: 280).fixedSize(horizontal: false, vertical: true)
            }
    }
}

/// 侧栏底部的喇叭网孔
struct Grille: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 4
            while y < size.height {
                var x: CGFloat = 4
                while x < size.width {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 1.4, y: y - 1.4, width: 2.8, height: 2.8)), with: .color(T.ink4.opacity(0.75)))
                    x += 8
                }
                y += 8
            }
        }
        .frame(height: 44)
        .accessibilityHidden(true)
    }
}
