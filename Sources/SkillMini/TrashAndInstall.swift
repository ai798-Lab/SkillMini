import SwiftUI
import AppKit
import SkillMiniCore

struct TrashView: View {
    @EnvironmentObject var store: AppStore
    @State private var purging: TrashEntry?
    @State private var restoreAll = false

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: L("回收站"), subtitle: L("移到这里的 Skill 保留 30 天，到期自动彻底删除")) {
                if store.trash.count > 1 { Button(L("全部恢复")) { restoreAll = true }.key() }
            }
            VStack(spacing: 16) {
                LCDPanel {
                    HStack(spacing: 20) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(Fmt.pad(store.trash.count)).font(T.mono(34, .bold)).monospacedDigit()
                                .foregroundStyle(store.trash.isEmpty ? T.lcdDim : Color(hex: 0xFF8A3D))
                                .shadow(color: store.trash.isEmpty ? .clear : Color(hex: 0xFF8A3D, a: 0.45), radius: 6)
                            MonoLabel(L("个", store.trash.count), color: T.lcdDim, tracking: 1.6)
                        }
                        Text(L("如果是快捷方式，这里只放了快捷方式本身，原文件没动过。\n恢复后回到原来的位置。"))
                            .font(T.ui(13)).lineSpacing(4).foregroundStyle(Color(hex: 0xBDB8AF))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 24)
                    .frame(height: 76)
                }
                if store.trash.isEmpty { empty } else { list }
            }
            .padding(.init(top: 16, leading: 20, bottom: 20, trailing: 20))
        }
        .alert(L("彻底删除「%@」？", purging?.meta.name ?? ""), isPresented: Binding(get: { purging != nil }, set: { if !$0 { purging = nil } })) {
            Button(L("取消"), role: .cancel) { purging = nil }
            Button(L("彻底删除"), role: .destructive) { if let t = purging { store.purge(t) }; purging = nil }
        } message: { Text(L("这一步不能撤销，文件会被永久删除。")) }
        .alert(L("恢复回收站里的 %@ 个 Skill？", store.trash.count), isPresented: $restoreAll) {
            Button(L("取消"), role: .cancel) {}
            Button(L("全部恢复")) { store.restoreAll() }
        } message: { Text(L("它们会回到各自原来的位置。")) }
    }

    var empty: some View {
        VStack(spacing: 12) {
            EmptyBinDots()
            Text(L("回收站是空的")).font(T.ui(15, .bold)).foregroundStyle(T.ink)
            Text(L("移到回收站的 Skill 会在这里保留 30 天")).font(T.ui(13)).foregroundStyle(T.ink3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TrayFace())
    }

    var list: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                MonoLabel("#").frame(width: 24, alignment: .leading)
                MonoLabel(L("名称")).frame(width: 212, alignment: .leading)
                MonoLabel(L("原来在哪")).frame(maxWidth: .infinity, alignment: .leading)
                MonoLabel(L("剩余天数")).frame(width: 208, alignment: .leading)
                Color.clear.frame(width: 176, height: 1)
            }
            .padding(.horizontal, 14).frame(height: 28)
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(Array(store.trash.enumerated()), id: \.element.id) { i, t in
                        let left = max(0, 30 - Int(Date().timeIntervalSince(t.meta.at) / 86400))
                        let warn = left <= 7
                        HStack(spacing: 12) {
                            Text(Fmt.pad(i + 1)).font(T.mono(11, .medium)).foregroundStyle(T.ink3).frame(width: 24, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.meta.name).font(T.mono(13)).tracking(-0.1).foregroundStyle(T.ink).lineLimit(1).truncationMode(.middle)
                                Text(L("%@ 删除 · %@ · %@", Fmt.shortDay(t.meta.at), t.meta.tool == .claude ? "Claude Code" : "Codex", t.meta.source.label))
                                    .font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(1)
                            }
                            .frame(width: 212, alignment: .leading)
                            Text(Fmt.home(t.meta.originalPath)).font(T.mono(12, .regular)).foregroundStyle(T.ink2)
                                .lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading).help(t.meta.originalPath)
                            VStack(alignment: .leading, spacing: 4) {
                                SegBar(count: 30, filled: left, fill: warn ? T.amb : T.ink2, height: 12)
                                (Text("\(left)").fontWeight(.bold).foregroundColor(warn ? T.ambInk : T.ink) + Text(warn ? L(" 天后彻底删除", left) : L(" 天", left)))
                                    .font(T.mono(11, .medium)).foregroundStyle(T.ink3)
                            }
                            .frame(width: 208, alignment: .leading)
                            .accessibilityElement(children: .ignore).accessibilityLabel(L("还剩 %@ 天", left))
                            HStack(spacing: 8) {
                                Button(L("恢复")) { store.restore(t) }.key()
                                Button { purging = t } label: { HStack(spacing: 8) { LED(color: T.red); Text(L("彻底删除…")) } }.key()
                            }
                            .frame(width: 176, alignment: .trailing)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 64)
                        .background(StripFace())
                        .padding(.horizontal, 2)
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .padding(8)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(TrayFace())
    }
}

/// 空状态的点阵小桶
private struct EmptyBinDots: View {
    static let rows = ["0000111110000", "0001000001000", "0111111111110", "0010000000100", "0010100101000", "0010100101000", "0001111110000"]
    var body: some View {
        Canvas { ctx, _ in
            for (r, row) in Self.rows.enumerated() { for (k, c) in row.enumerated() {
                let p = Path(roundedRect: CGRect(x: CGFloat(k) * 9 + 2, y: CGFloat(r) * 9, width: 7, height: 7), cornerRadius: 1.6)
                ctx.fill(p, with: .color(c == "1" ? T.ink3 : T.ink.opacity(0.07)))
            } }
        }
        .frame(width: 120, height: 64)
        .accessibilityHidden(true)
    }
}

// MARK: - 安装弹窗（系统 sheet，内容换皮）

struct InstallSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var input = ""
    @State private var prepared: PreparedInstall?
    @State private var picked: Set<String> = []
    @State private var toClaude = true
    @State private var toCodex = false
    @State private var working = false
    @State private var error: String?
    @State private var result: String?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("安装 Skill")).font(T.ui(17, .bold)).foregroundStyle(T.ink)
            Text(L("填 GitHub 地址（如 anthropics/skills 或完整链接），或选本地文件夹、.zip、.skill 文件。装之前会先检查重复和描述长度。"))
                .font(T.ui(13)).lineSpacing(3).foregroundStyle(T.ink2).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4).padding(.bottom, 16)
            HStack(spacing: 8) {
                // 地址栏：一条小液晶屏
                TextField("", text: $input, prompt: Text(L("GitHub 地址或本地路径")).foregroundStyle(T.lcdDim))
                    .textFieldStyle(.plain).font(T.mono(13, .medium)).foregroundStyle(T.lcdInk).tint(Color(hex: 0xFF8A3D))
                    .focused($typing).onSubmit(check)
                    .padding(.horizontal, 12).frame(height: 28)
                    .background(T.lcd, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(4).background(TrayFace(radius: 9))
                    .environment(\.colorScheme, .dark)
                Button(L("选择…")) { choose() }.key(height: 36)
                Button(L("检查")) { check() }.key(.dark, height: 36)
                    .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || working)
            }
            if working {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("正在下载并检查…")).font(T.ui(12)).foregroundStyle(T.ink2) }.padding(.top, 12)
            }
            if let e = error { HintLine(text: e, led: T.red).padding(.top, 12) }

            if let p = prepared {
                HStack(alignment: .firstTextBaseline) {
                    Text(L("在「%@」里找到 %@ 个 Skill", p.label, p.candidates.count)).font(T.ui(13, .bold)).foregroundStyle(T.ink).lineLimit(1)
                    Spacer()
                    Text(L("已选 %@ / %@", picked.count, p.candidates.count)).font(T.mono(11, .medium)).foregroundStyle(T.ink3)
                }
                .padding(.top, 16).padding(.bottom, 8)
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(p.candidates) { c in candidate(c) }
                    }
                    .padding(.vertical, 2)
                }
                .padding(8)
                .background(TrayFace())
                HStack(spacing: 12) {
                    Text(L("装到：")).font(T.ui(13)).foregroundStyle(T.ink2)
                    targetKey("Claude Code", $toClaude)
                    targetKey("Codex", $toCodex)
                    InfoTip(text: L("Claude Code 装到 ~/.claude/skills；Codex 装到官方用户目录 ~/.agents/skills。"))
                }
                .padding(.top, 16)
            } else {
                Spacer(minLength: 0)
            }
            if let r = result { HintLine(text: r, led: T.grn).padding(.top, 12) }

            HStack(spacing: 8) {
                Text(L("装完会自动重新扫描并更新总分")).font(T.ui(12)).foregroundStyle(T.ink3)
                Spacer()
                Button(result == nil ? L("取消") : L("完成")) { close() }.key(height: 36).keyboardShortcut(.cancelAction)
                if prepared != nil && result == nil {
                    Button(L("安装 %@ 个", picked.count)) { install() }
                        .key(.orange, height: 36)
                        .keyboardShortcut(.defaultAction)
                        .disabled(picked.isEmpty || !(toClaude || toCodex))
                }
            }
            .padding(.top, 16)
            .overlay(alignment: .top) { T.line.frame(height: 1) }
            .padding(.top, 16)
        }
        .padding(24)
        .frame(width: 640, height: prepared == nil ? 260 : 600)
        .background(T.panel)
        .onAppear { typing = true }
    }

    func candidate(_ c: InstallCandidate) -> some View {
        let blocked = !c.blocking.isEmpty
        let dup = c.duplicate
        return Toggle(isOn: Binding(get: { picked.contains(c.id) }, set: { if $0 { picked.insert(c.id) } else { picked.remove(c.id) } })) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.name).font(T.mono(13)).foregroundStyle(T.ink).lineLimit(1)
                    Text(c.description.isEmpty ? L("（没有描述）") : c.description).font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(2)
                    ForEach(c.checks, id: \.self) { HintLine(text: $0, led: T.amb).padding(.top, 2) }
                    ForEach(Array(c.blocking.keys).sorted { $0.rawValue < $1.rawValue }, id: \.self) { t in
                        HintLine(text: L("%@ 装不了：%@", t.label, c.blocking[t]!), led: T.red).padding(.top, 2)
                    }
                }
                Spacer(minLength: 8)
                if blocked { Chip(L("装不了"), .red) }
                else if dup { Chip(L("重复"), .amber) }
                else if c.description.count > HealthCheck.longThreshold { Chip(L("偏长"), .amber) }
                else { Chip(L("%@ 字符", c.description.count.formatted())) }
            }
        }
        .toggleStyle(CheckToggleStyle())
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(minHeight: 52)
        .background(StripFace())
        .padding(.horizontal, 2)
    }

    /// 装到哪：可按下的键帽
    func targetKey(_ title: String, _ on: Binding<Bool>) -> some View {
        Button { on.wrappedValue.toggle() } label: {
            HStack(spacing: 8) { LED(color: on.wrappedValue ? T.orgLit : nil); Text(title).font(T.ui(13, .semibold)).foregroundStyle(T.ink) }
                .padding(.horizontal, 16).frame(height: 36)
        }
        .buttonStyle(CatKeyStyle(on: on.wrappedValue))
        .accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.zip, .folder, .init(filenameExtension: "skill") ?? .data]
        panel.message = L("选择 Skill 文件夹、.zip 或 .skill 文件")
        if panel.runModal() == .OK, let u = panel.url { input = u.path; check() }
    }

    func check() {
        guard !input.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if let p = prepared { store.installer.cleanup(p) }
        prepared = nil; error = nil; result = nil; working = true
        let text = input, installed = store.skills, installer = store.installer
        Task.detached {
            do {
                let p = try installer.prepare(input: text, installed: installed)
                await MainActor.run {
                    prepared = p
                    picked = Set(p.candidates.filter { $0.blocking.isEmpty }.map(\.id))
                    working = false
                }
            } catch {
                await MainActor.run { self.error = error.localizedDescription; working = false }
            }
        }
    }

    func install() {
        guard let p = prepared else { return }
        var tools: [Tool] = []
        if toClaude { tools.append(.claude) }
        if toCodex { tools.append(.codex) }
        var ok = 0, errs: [String] = []
        for c in p.candidates where picked.contains(c.id) {
            let r = store.installer.install(c, to: tools)
            ok += r.installed.count; errs += r.errors
        }
        result = errs.isEmpty ? L("已安装 %@ 个。新开一个对话就能用。", ok) : L("装好 %@ 个；没装上的：%@", ok, errs.joined(separator: L("；")))
        store.refresh()
    }

    func close() {
        if let p = prepared { store.installer.cleanup(p) }
        dismiss()
    }
}
