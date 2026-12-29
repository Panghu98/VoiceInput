import Combine
import Foundation
import VoiceInputCore

@MainActor
final class UpdateController: ObservableObject {
    enum State: Equatable {
        case idle, checking, current, ahead
        case available(String), installing(String), failed(String)
    }

    @Published private(set) var state: State = .idle
    private var pending: ReleaseUpdate?

    private let bundle: Bundle
    nonisolated init(bundle: Bundle = .main) { self.bundle = bundle }

    func showRollback() {
        state = .failed("新版未能启动，已恢复上一版本")
    }

    func check() {
        switch state {
        case .checking, .installing: return
        default: break
        }
        state = .checking
        pending = nil
        let version = ApplicationVersion(infoDictionary: bundle.infoDictionary)
        Task {
            let (result, update) = await ReleaseCheck.lookup(for: version.shortVersion)
            switch result {
            case .current: state = .current
            case .ahead: state = .ahead
            case .available(let version):
                pending = update
                state = update == nil ? .failed("新版本暂不可用") : .available(version)
            case .rateLimited: state = .failed("检查次数过多，请稍后重试")
            case .invalidVersion: state = .failed("无法识别版本号")
            case .unavailable: state = .failed("无法连接 GitHub")
            }
        }
    }

    func perform(canRestart: @escaping () -> Bool, restart: @escaping (UpdateInstaller.Replacement) throws -> Void) {
        guard let update = pending else { return check() }
        if case .installing = state { return }
        let busy = State.failed("请在语音输入结束后重试")
        guard canRestart() else { state = busy; return }
        state = .installing(update.version)
        let installer = UpdateInstaller(application: bundle.bundleURL)
        Task {
            do {
                let replacement = try await installer.prepare(update)
                var keepBackup = false
                defer { if !keepBackup { replacement.discardStaging() } }
                // The user may have started dictation during the download.
                guard canRestart() else { state = busy; return }
                try replacement.exchange()
                keepBackup = true
                do {
                    try restart(replacement)
                } catch {
                    try replacement.exchange(rollback: true)
                    keepBackup = false
                    throw UpdateInstaller.Failure.installation
                }
            } catch UpdateInstaller.Failure.integrity {
                pending = nil
                state = .failed("更新验证失败，请重试")
            } catch UpdateInstaller.Failure.permission {
                state = .failed("请确认声流位于可写的应用程序目录")
            } catch is URLError, UpdateInstaller.Failure.download {
                state = .failed("下载失败，请检查网络")
            } catch {
                state = .failed("更新失败，请重试")
            }
        }
    }
}
