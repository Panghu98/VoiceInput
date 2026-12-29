import CryptoKit
import Darwin
import Foundation
import Security
import VoiceInputCore

/// Only the final, atomic directory exchange needs to be serialized with recording startup.
struct UpdateInstaller: Sendable {
    enum Failure: Error {
        case download, integrity, installation, permission
    }

    struct Replacement: Sendable {
        let installed: URL
        let staged: URL
        let token: UUID
        let originalInode: ino_t
        let newInode: ino_t

        func scheduleRelaunch() throws {
            let helper = Process()
            helper.executableURL = installed.appendingPathComponent("Contents/Helpers/VoiceInputUpdater")
            helper.arguments = [String(getpid()), token.uuidString, String(newInode), String(originalInode)]
            helper.standardOutput = FileHandle.nullDevice
            helper.standardError = FileHandle.nullDevice
            try helper.run()
        }

        // Both bundles stay on the same volume. Swapping a second time restores the old one.
        func exchange(rollback: Bool = false) throws {
            guard try UpdateInstaller.inode(installed) == (rollback ? newInode : originalInode),
                  try UpdateInstaller.inode(staged) == (rollback ? originalInode : newInode),
                  renamex_np(installed.path, staged.path, UInt32(RENAME_SWAP)) == 0 else {
                throw Failure.installation
            }
        }

        func discardStaging() {
            try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
        }
    }

    let application: URL

    private static func inode(_ url: URL) throws -> ino_t {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw Failure.installation }
        return info.st_ino
    }

    func prepare(_ update: ReleaseUpdate) async throws -> Replacement {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 180
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (download, response) = try await session.download(from: update.url)
        defer { try? FileManager.default.removeItem(at: download) }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https" else { throw Failure.download }
        return try stage(image: download, for: update)
    }

    func stage(image: URL, for update: ReleaseUpdate) throws -> Replacement {
        let files = FileManager.default
        guard application.lastPathComponent == "VoiceInput.app",
              try application.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
              files.isWritableFile(atPath: application.deletingLastPathComponent().path)
        else { throw Failure.permission }

        let size = try files.attributesOfItem(atPath: image.path)[.size] as? NSNumber
        guard size?.int64Value == update.size else { throw Failure.integrity }
        let bytes = try Data(contentsOf: image, options: .mappedIfSafe)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        guard digest == update.sha256 else { throw Failure.integrity }

        let originalInode = try Self.inode(application)
        let token = UUID()
        let directory = application.deletingLastPathComponent()
            .appendingPathComponent(".VoiceInput-\(token).noindex", isDirectory: true)
        let staged = directory.appendingPathComponent("VoiceInput.app")
        try files.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            try copyFromImage(image, to: staged)
            try validate(staged, expected: update.version)
            return try Replacement(installed: application, staged: staged, token: token,
                                   originalInode: originalInode, newInode: Self.inode(staged))
        } catch {
            try? files.removeItem(at: directory)
            throw error
        }
    }

    private func copyFromImage(_ image: URL, to staged: URL) throws {
        let files = FileManager.default
        let mount = files.temporaryDirectory.appendingPathComponent("VoiceInput-\(UUID()).noindex")
        try files.createDirectory(at: mount, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { _ = rmdir(mount.path) }
        try diskImage(["attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount.path, image.path])
        defer {
            do { try diskImage(["detach", mount.path]) }
            catch { try? diskImage(["detach", "-force", mount.path]) }
        }
        let app = mount.appendingPathComponent("VoiceInput.app")
        let values = try app.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink == false else { throw Failure.integrity }
        try files.copyItem(at: app, to: staged)
    }

    private func diskImage(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.installation }
    }

    // Read metadata from the verified signature, avoiding Bundle's cached plist after a swap.
    private func signedInfo(_ url: URL) throws -> (version: String, build: Int, signer: Data) {
        var code: SecStaticCode?
        var information: CFDictionary?
        let strict = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, strict, nil) == errSecSuccess,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let info = information as? [String: Any],
              let cert = (info[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first,
              let plist = info[kSecCodeInfoPList as String] as? [String: Any],
              plist["CFBundleIdentifier"] as? String == "com.panghu.voiceinput",
              plist["CFBundleExecutable"] as? String == "VoiceInput",
              let version = plist["CFBundleShortVersionString"] as? String,
              let number = plist["CFBundleVersion"] as? String, let build = Int(number)
        else { throw Failure.integrity }
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let local = "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
        guard let minimum = plist["LSMinimumSystemVersion"] as? String,
              local.compare(minimum, options: .numeric) != .orderedAscending,
              FileManager.default.isExecutableFile(atPath: url.appendingPathComponent("Contents/MacOS/VoiceInput").path)
        else { throw Failure.installation }
        return (version, build, SecCertificateCopyData(cert) as Data)
    }

    func validate(_ candidate: URL, expected: String) throws {
        let current = try signedInfo(application)
        let next = try signedInfo(candidate)
        guard next.signer == current.signer, next.version == expected,
              ReleaseCheck.isNewer(next.version, than: current.version),
              next.build > current.build else { throw Failure.integrity }
        let helper = candidate.appendingPathComponent("Contents/Helpers/VoiceInputUpdater")
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { throw Failure.installation }
    }
}
