import AppKit
import Combine
import Sparkle
import SkillMiniCore

/// 自动更新：Sparkle 读 GitHub Release 最新版附带的 appcast.xml。
/// 更新源或公钥没配（自己从源码构建的版本）时不启动 Sparkle，「检查更新」改为打开 Releases 页面。
@MainActor
final class Updater: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = Updater()

    @Published private(set) var canCheck = false
    @Published var autoCheck: Bool {
        didSet { if configured { controller.updater.automaticallyChecksForUpdates = autoCheck } }
    }
    let configured: Bool
    private var controller: SPUStandardUpdaterController!
    private var observation: AnyCancellable?

    private override init() {
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        // 验收用：SKILLMINI_NO_UPDATER=1 不启动 Sparkle（沙盒测试时不碰网络）
        configured = feed.hasPrefix("https://") && !key.isEmpty
            && ProcessInfo.processInfo.environment["SKILLMINI_NO_UPDATER"] == nil
        autoCheck = true
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
        guard configured else { autoCheck = false; return }
        do { try controller.updater.start() } catch { return }
        autoCheck = controller.updater.automaticallyChecksForUpdates
        observation = controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main).sink { [weak self] in self?.canCheck = $0 }
    }

    /// 只由用户点「检查更新」触发：Sparkle 自己弹窗告诉用户有没有新版、要不要装
    func checkNow() {
        guard configured else { NSWorkspace.shared.open(Links.releases); return }
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    /// 窗口上挂着弹窗（隐私说明、安装面板、确认框）时 macOS 不让 App 退出，「安装并重启」会卡住。
    /// 所以重启前先通知界面把弹窗都收起来，等收完再让 Sparkle 继续。
    nonisolated func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                             untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .skillMiniCloseSheets, object: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                for w in NSApp.windows { while let sheet = w.attachedSheet { w.endSheet(sheet) } }
                installHandler()
            }
        }
        return true
    }

    /// 首次启动已经在隐私说明里讲过会检查更新，Sparkle 不再另外弹窗问
    nonisolated func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool { false }
}

extension Notification.Name {
    static let skillMiniCloseSheets = Notification.Name("SkillMiniCloseSheets")
}

enum Links {
    static let site = URL(string: "https://ai798lab.com/tools/skillmini")!
    static let repo = URL(string: "https://github.com/ai798-Lab/SkillMini")!
    static let releases = URL(string: "https://github.com/ai798-Lab/SkillMini/releases")!
    static let license = URL(string: "https://github.com/ai798-Lab/SkillMini/blob/main/LICENSE")!
    static let issues = URL(string: "https://github.com/ai798-Lab/SkillMini/issues")!
    static let changelog = URL(string: "https://github.com/ai798-Lab/SkillMini/blob/main/CHANGELOG.md")!
}

enum AppVersion {
    static var short: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev" }
    static var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0" }
}
