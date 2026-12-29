import Foundation
import VoiceInputCore

func testReleaseUpdates(_ tests: inout TestHarness) throws {
    let name = "VoiceInput-0.1.88-macOS.dmg"
    let url = "https://github.com/Panghu98/VoiceInput/releases/download/v0.1.88/" + name
    let digest = String(repeating: "aB09", count: 16)
    let asset: [String: Any] = [
        "name": name, "browser_download_url": url, "size": 2_500_000, "digest": "sha256:" + digest
    ]
    func lookup(_ assets: [[String: Any]], current: String = "0.1.87") -> (ReleaseCheck, ReleaseUpdate?) {
        let data = try! JSONSerialization.data(withJSONObject: [
            "tag_name": "v0.1.88", "draft": false, "prerelease": false, "assets": assets
        ])
        return ReleaseCheck.lookup(currentVersion: current, status: 200, data: data)
    }

    let expected = ReleaseUpdate(version: "0.1.88", url: URL(string: url)!, size: 2_500_000, sha256: digest.lowercased())
    let result = lookup([["name": "other.zip"], asset])
    tests.check(result == (.available("0.1.88"), expected), "UPDATE-15 正式版唯一同名 DMG 与规范化摘要")
    tests.check(lookup([asset], current: "0.1.88") == (.current, nil)
        && lookup([asset], current: "0.1.100") == (.ahead, nil), "UPDATE-16 相同和更早版本不提供安装包")
    tests.check(lookup([]) == (.available("0.1.88"), nil)
        && lookup([asset, asset]) == (.available("0.1.88"), nil), "UPDATE-17 缺少或重复安装包仍报告新版本")

    let invalid: [(String, Any)] = [
        ("name", "VoiceInput-0.1.87-macOS.dmg"),
        ("browser_download_url", url.replacingOccurrences(of: "/Panghu98/", with: "/Other/")),
        ("browser_download_url", url.replacingOccurrences(of: "v0.1.88/", with: "v0.1.87/")),
        ("browser_download_url", url + "?extra=1"),
        ("size", 0), ("size", -1), ("size", 134_217_729), ("size", "1"),
        ("digest", NSNull()), ("digest", digest), ("digest", "sha256:abcd"),
        ("digest", "sha256:" + String(repeating: "x", count: 64))
    ]
    for (index, field) in invalid.enumerated() {
        var changed = asset
        changed[field.0] = field.1
        tests.check(lookup([changed]) == (.available("0.1.88"), nil),
                    "UPDATE-18 不可信的 \(field.0) 不进入安装流程（\(index + 1)）")
    }
    tests.check(ReleaseCheck.isNewer("0.1.100", than: "0.1.99")
        && !ReleaseCheck.isNewer("0.1.88", than: "0.1.88")
        && !ReleaseCheck.isNewer("0.1.88-beta", than: "0.1.87")
        && !ReleaseCheck.isNewer("0.1.88", than: "未知"), "UPDATE-19 安装时仅允许有效的更高版本")

    let releases: [[String: Any]] = (84...90).map { number in
        ["tag_name": "v0.1.\(number)", "draft": number == 90, "prerelease": number == 89,
         "published_at": "2026-12-\(number - 60)T00:00:00Z",
         "body": String(repeating: "新", count: 2_001)]
    }
    let history = try ReleaseCheck.history(data: JSONSerialization.data(withJSONObject: releases))
    tests.check(history.map(\.version) == ["0.1.88", "0.1.87", "0.1.86"]
        && history.first?.body.count == 2_000, "UPDATE-20 记录只取最近三个正式版本并限制正文长度")
    let noBody = Data(#"[{"tag_name":"v1.0.0","draft":false,"prerelease":false,"body":null}]"#.utf8)
    let note = try ReleaseCheck.history(data: noBody)
    tests.check(note == [ReleaseNote(version: "1.0.0", body: "")], "UPDATE-21 缺少正文仍展示版本号")
}
