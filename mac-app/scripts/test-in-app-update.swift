import CryptoKit
import Foundation
import VoiceInputCore

/// Exercise the real installer against a disposable copy. Never launch or replace the source app.
@main
struct UpdateIntegration {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 5 else {
            print("Usage: test-in-app-update <old.app> <new.app> <new.dmg> local|live")
            exit(2)
        }
        let old = URL(fileURLWithPath: args[1])
        let new = URL(fileURLWithPath: args[2])
        let image = URL(fileURLWithPath: args[3])
        let files = FileManager.default
        let scratch = files.temporaryDirectory.appendingPathComponent("UpdateTest-\(UUID()).noindex")
        try files.createDirectory(at: scratch, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: scratch) }
        let app = scratch.appendingPathComponent("VoiceInput.app")
        try files.copyItem(at: old, to: app)
        let installer = UpdateInstaller(application: app)
        func version(_ url: URL) -> String {
            ApplicationVersion(infoDictionary: Bundle(url: url)?.infoDictionary).shortVersion!
        }
        func matches(_ left: URL, _ right: URL) -> Bool {
            files.contentsEqual(atPath: left.appendingPathComponent("Contents/MacOS/VoiceInput").path,
                                andPath: right.appendingPathComponent("Contents/MacOS/VoiceInput").path)
        }
        func reject(_ operation: () throws -> Void) throws {
            do {
                try operation()
                fatalError("Invalid package accepted")
            } catch UpdateInstaller.Failure.integrity {
                precondition(matches(app, old))
            }
        }
        let expected = version(new)
        let bytes = try Data(contentsOf: image)
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let artifact = ReleaseUpdate(version: expected, url: image, size: Int64(bytes.count), sha256: hash)
        let replacement: UpdateInstaller.Replacement
        if args[4] == "live" {
            let (result, asset) = await ReleaseCheck.lookup(for: version(old))
            guard result == .available(expected), let asset, asset.sha256 == hash, asset.size == artifact.size
            else { print("Missing or mismatched latest asset", result); exit(1) }
            let current = await ReleaseCheck.latest(for: expected)
            let ahead = await ReleaseCheck.latest(for: "999.0.0")
            let history = try await ReleaseCheck.history()
            precondition(current == .current && ahead == .ahead && history.first?.version == expected)
            replacement = try await installer.prepare(asset)
            print("Live latest, history, digest and download passed")
        } else {
            var corrupted = bytes
            corrupted[0] ^= 1
            let invalid = scratch.appendingPathComponent("invalid.dmg")
            try corrupted.write(to: invalid)
            try reject { _ = try installer.stage(image: invalid, for: artifact) }
            try reject { try installer.validate(new, expected: "0.0.0") }
            try reject { try installer.validate(app, expected: version(old)) }
            try reject { try UpdateInstaller(application: new).validate(app, expected: version(old)) }
            let unsigned = scratch.appendingPathComponent("Other.app")
            try files.copyItem(at: new, to: unsigned)
            let sign = Process()
            sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            sign.arguments = ["--force", "--sign", "-", unsigned.path]
            try sign.run()
            sign.waitUntilExit()
            precondition(sign.terminationStatus == 0)
            try reject { try installer.validate(unsigned, expected: expected) }
            replacement = try installer.stage(image: image, for: artifact)
            print("Rejected corrupt image, mismatched version, same version, downgrade and ad-hoc copy")
        }
        defer { replacement.discardStaging() }
        precondition(matches(app, old) && matches(replacement.staged, new))
        try replacement.exchange()
        precondition(matches(app, new) && matches(replacement.staged, old))
        try replacement.exchange(rollback: true)
        precondition(matches(app, old))
        print("Verified staging, atomic replacement and rollback", version(old), "->", expected)
    }
}
