import SwiftUI
import AppKit

/// 侧栏的拟物图标：分层的矢量图（IconSVG）叠起来，每层可以单独做动作。
/// 坐标按设计稿的 64 格算，图层四周各留了 4 格给动作出界用（所以是 72 格）。
struct SideIcon: View {
    let name: String            // health / all / trash / cc / cx
    var size: CGFloat = 30      // 64 格对应的显示尺寸
    /// 点选：数字变一次播一次完整版
    var playTick: Int = 0
    /// 鼠标划过：播 0.4 秒短版
    var peekTick: Int = 0

    @Environment(\.accessibilityReduceMotion) private var rm
    @State private var tick = 0
    @State private var full = true

    private static var cache: [String: NSImage] = [:]
    static func image(_ icon: String, _ layer: String) -> NSImage? {
        let key = icon + "-" + layer
        if let i = cache[key] { return i }
        guard let svg = IconSVG.layers[icon]?.first(where: { $0.name == layer })?.svg,
              let img = NSImage(data: Data(svg.utf8)) else { return nil }
        cache[key] = img
        return img
    }

    var body: some View {
        let side = size * 72 / 64
        ZStack {
            switch name {
            case "cc", "cx", "ag", "gen", "gen-dash":
                layer("base")
                ZStack {
                    layer("body")
                    if name == "cc" { layer("spark", Motion.spark) } else if name == "cx" { layer("cursor", Motion.blink) }
                    layer("led", Motion.blink)
                }
                .modifier(Mover(spec: Motion.hop, side: side, tick: tick, full: full))
            default:
                ForEach(IconSVG.layers[name] ?? [], id: \.name) { l in
                    layer(l.name, Motion.spec(name, l.name))
                }
            }
        }
        .frame(width: side, height: side)
        .frame(width: size, height: size)
        // 点击也只播 0.4 秒的短版：和选中底滑动同时结束，不拖在后面
        .onChange(of: playTick) { if !rm { full = false; tick += 1 } }
        .onChange(of: peekTick) { if !rm { full = false; tick += 1 } }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func layer(_ l: String, _ spec: Motion.Spec? = nil) -> some View {
        if let img = Self.image(name, l) {
            let v = Image(nsImage: img).resizable().interpolation(.high)
            if let spec {
                v.modifier(Mover(spec: spec, side: size * 72 / 64, tick: tick, full: full))
            } else { v }
        }
    }
}

/// 一层的姿态
struct Pose {
    var rot = 0.0, dx = 0.0, dy = 0.0, sx = 1.0, sy = 1.0, op = 1.0
}

private struct Mover: ViewModifier {
    let spec: Motion.Spec
    let side: CGFloat
    let tick: Int
    let full: Bool

    func body(content: Content) -> some View {
        let u = side / 72
        let frames = full ? spec.play : (spec.peek ?? [])
        content.keyframeAnimator(initialValue: spec.rest, trigger: tick) { v, p in
            v.scaleEffect(x: p.sx, y: p.sy, anchor: spec.anchor)
                .rotationEffect(.degrees(p.rot), anchor: spec.anchor)
                .offset(x: p.dx * u, y: p.dy * u)
                .opacity(p.op)
        } keyframes: { _ in
            KeyframeTrack(\.rot) { for f in frames { CubicKeyframe(f.pose.rot, duration: f.dt) } ; CubicKeyframe(spec.rest.rot, duration: 0.001) }
            KeyframeTrack(\.dx) { for f in frames { CubicKeyframe(f.pose.dx, duration: f.dt) } ; CubicKeyframe(spec.rest.dx, duration: 0.001) }
            KeyframeTrack(\.dy) { for f in frames { CubicKeyframe(f.pose.dy, duration: f.dt) } ; CubicKeyframe(spec.rest.dy, duration: 0.001) }
            KeyframeTrack(\.sx) { for f in frames { CubicKeyframe(f.pose.sx, duration: f.dt) } ; CubicKeyframe(spec.rest.sx, duration: 0.001) }
            KeyframeTrack(\.sy) { for f in frames { CubicKeyframe(f.pose.sy, duration: f.dt) } ; CubicKeyframe(spec.rest.sy, duration: 0.001) }
            KeyframeTrack(\.op) { for f in frames { LinearKeyframe(f.pose.op, duration: f.dt) } ; LinearKeyframe(spec.rest.op, duration: 0.001) }
        }
    }
}

/// 动作表：和设计稿里的 @keyframes 一一对应（时间单位：秒；坐标单位：64 格里的 1 格）
enum Motion {
    struct Frame { let dt: Double; let pose: Pose }
    struct Spec {
        var rest = Pose()
        var anchor: UnitPoint = .center
        var play: [Frame]
        var peek: [Frame]? = nil
    }

    /// 64 格坐标 → 图层里的相对锚点
    static func at(_ x: Double, _ y: Double) -> UnitPoint { UnitPoint(x: (x + 4) / 72, y: (y + 4) / 72) }

    /// 把「百分比 → 姿态」的关键帧表换成每段时长
    static func frames(_ total: Double, _ keys: [(Double, Pose)]) -> [Frame] {
        var out: [Frame] = [], last = 0.0
        for (pct, pose) in keys { out.append(Frame(dt: max((pct - last) / 100 * total, 0.001), pose: pose)); last = pct }
        return out
    }
    static func r(_ d: Double) -> Pose { Pose(rot: d) }

    static func spec(_ icon: String, _ layer: String) -> Spec? {
        switch (icon, layer) {
        case ("health", "needle"): return needle
        case ("health", "knob"): return knob
        case ("health", "led"): return blink
        case ("all", "s3"): return stack3
        case ("all", "s2"): return stack2
        case ("trash", "lid"): return lid
        case ("trash", "bin"): return bin
        default: return nil
        }
    }

    // 表头指针：先往回蓄一下，甩到底，弹回
    static let needle = Spec(rest: r(38), anchor: at(32, 36),
        play: frames(1.15, [(10, r(46)), (32, r(-58)), (64, r(49)), (83, r(33)), (100, r(38))]),
        peek: frames(0.42, [(35, r(25)), (70, r(42)), (100, r(38))]))
    static let knob = Spec(anchor: at(41, 44), play: frames(1.15, [(24, r(-110)), (60, r(14)), (100, r(0))]))
    static let blink = Spec(play: [
        Frame(dt: 0.001, pose: Pose(op: 0.15)), Frame(dt: 0.165, pose: Pose(op: 0.15)), Frame(dt: 0.001, pose: Pose(op: 1)),
        Frame(dt: 0.165, pose: Pose(op: 1)), Frame(dt: 0.001, pose: Pose(op: 0.15)), Frame(dt: 0.165, pose: Pose(op: 0.15)),
        Frame(dt: 0.001, pose: Pose(op: 1)), Frame(dt: 0.165, pose: Pose(op: 1)), Frame(dt: 0.001, pose: Pose(op: 0.15)),
        Frame(dt: 0.165, pose: Pose(op: 0.15)), Frame(dt: 0.001, pose: Pose(op: 1)),
    ])
    // 一摞卡：最上面一张掀起再落下
    static let stack3 = Spec(anchor: at(32, 40),
        play: frames(0.9, [(12, Pose(dy: 1.4)), (36, Pose(rot: -7, dx: 3, dy: -9)), (56, Pose(rot: -7, dx: 3, dy: -9)), (80, Pose(dy: 1)), (100, Pose())]),
        peek: frames(0.42, [(45, Pose(rot: -2.5, dx: 1, dy: -3)), (100, Pose())]))
    static let stack2 = Spec(anchor: at(32, 40),
        play: frames(0.9, [(35, Pose(rot: 3, dx: -2, dy: -3.5)), (55, Pose(rot: 3, dx: -2, dy: -3.5)), (85, Pose(dy: 0.6)), (100, Pose())]))
    // 垃圾桶：盖子掀开再盖上，桶身压一下
    static let lid = Spec(anchor: at(12, 21),
        play: frames(1.05, [(10, Pose(rot: 2.5, dy: 0.8)), (34, Pose(rot: -32, dx: 1, dy: -2)), (54, Pose(rot: -32, dx: 1, dy: -2)), (78, r(3)), (90, r(-1)), (100, r(0))]),
        peek: frames(0.42, [(45, r(-9)), (100, r(0))]))
    static let bin = Spec(anchor: at(32, 56),
        play: frames(1.05, [(70, Pose()), (80, Pose(sx: 1.035, sy: 0.955)), (100, Pose())]))
    // 卡带：压一下，跳起，落地
    static let hop = Spec(anchor: at(32, 56),
        play: frames(0.95, [(14, Pose(sx: 1.05, sy: 0.92)), (38, Pose(rot: -7, dy: -7)), (60, Pose()), (72, Pose(sx: 1.05, sy: 0.94)), (86, Pose(sx: 0.985, sy: 1.02)), (100, Pose())]),
        peek: frames(0.42, [(45, Pose(rot: -2, dy: -2.5)), (100, Pose())]))
    static let spark = Spec(anchor: at(27.5, 24),
        play: [Frame(dt: 0.15, pose: Pose())] + frames(0.95, [(40, Pose(rot: 60, sx: 0.82, sy: 0.82)), (70, Pose(rot: 86, sx: 1.08, sy: 1.08)), (85, r(90)), (100, r(90))]))
}
