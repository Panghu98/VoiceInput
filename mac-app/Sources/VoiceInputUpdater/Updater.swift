import AppKit
import Darwin

/// Runs independently of the app so the single-instance policy can stay enabled.
@main
struct Updater {
    @MainActor static func main() async {
        let args = CommandLine.arguments
        guard args.count == 5, let parent = pid_t(args[1]), parent > 1,
              let token = UUID(uuidString: args[2]), let inode = ino_t(args[3]),
              let oldInode = ino_t(args[4]) else { exit(2) }
        let app = URL(fileURLWithPath: args[0]).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let staging = app.deletingLastPathComponent().appendingPathComponent(".VoiceInput-\(token).noindex")
        let backup = staging.appendingPathComponent("VoiceInput.app")
        guard app.lastPathComponent == "VoiceInput.app" else { exit(2) }
        while kill(parent, 0) == 0 { try? await Task.sleep(for: .milliseconds(100)) }

        func stillInstalled() -> Bool {
            var info = stat()
            return lstat(app.path, &info) == 0 && info.st_ino == inode
                && lstat(backup.path, &info) == 0 && info.st_ino == oldInode
        }
        func launch(_ argument: String) async -> NSRunningApplication? {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            config.promptsUserIfNeeded = false
            config.arguments = [argument]
            guard let running = try? await NSWorkspace.shared.openApplication(at: app, configuration: config)
            else { return nil }
            for _ in 0..<100 {
                if running.isFinishedLaunching || running.isTerminated { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            return running
        }
        guard stillInstalled() else { exit(1) }
        if let running = await launch("--show-update-result"), !running.isTerminated {
            // Keep the recovery copy if Launch Services cannot confirm which copy opened.
            guard running.bundleURL?.standardizedFileURL.path == app.standardizedFileURL.path,
                  running.isFinishedLaunching, stillInstalled() else { exit(1) }
        } else {
            guard stillInstalled(), renamex_np(app.path, backup.path, UInt32(RENAME_SWAP)) == 0,
                  let old = await launch("--update-rolled-back"), !old.isTerminated else { exit(1) }
        }
        try? FileManager.default.removeItem(at: backup)
        _ = rmdir(staging.path)
    }
}
