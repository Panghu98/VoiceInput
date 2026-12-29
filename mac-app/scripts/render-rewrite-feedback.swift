import AppKit
import SwiftUI
import VoiceInputCore

/// Renders production SwiftUI content without creating a window or an app model.
/// This is component evidence, not native-window or interaction acceptance.
@main
struct RenderRewriteFeedback {
    @MainActor
    static func main() throws {
        let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        var records: [[String: Any]] = []
        for (theme, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for milliseconds in [0, 90, 180, 210, 270, 400, 500] {
                let frame = RewriteFeedbackMotion.completion(
                    elapsedSeconds: Double(milliseconds) / 1000, reduceMotion: false
                )
                let content = RewriteCompletionContent(frame: frame)
                try render(content, name: "\(theme)-completion-\(milliseconds)", scheme: scheme,
                           opacity: frame.opacity, destination: destination, records: &records)
            }
            try render(RewriteLoadingContent(reduceMotion: true, onCancel: {}),
                       name: "\(theme)-loading-reduced", scheme: scheme,
                       destination: destination, records: &records)
            for milliseconds in [0, 720, 1500, 2100] {
                let tiles = RewriteWordTiles(elapsedSeconds: Double(milliseconds) / 1000, reduceMotion: false)
                    .frame(width: 120, height: 36)
                try render(tiles, name: "\(theme)-tiles-\(milliseconds)", scheme: scheme,
                           destination: destination, records: &records)
            }
        }
        let data = try JSONSerialization.data(withJSONObject: records, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: destination.appendingPathComponent("component-renders.json"))
        print("Rendered \(records.count) production component images at 120×36 pt / 2×. No window, model, microphone or input target was created.")
    }

    @MainActor
    static func render<Content: View>(_ content: Content, name: String, scheme: ColorScheme,
                                     opacity: Double = 1,
                                     destination: URL, records: inout [[String: Any]]) throws {
        // This explicit opaque test backdrop does not claim to reproduce live glass.
        let view = content
            .background {
                RoundedRectangle(cornerRadius: RecorderOverlayLayout.compactCornerRadius, style: .continuous)
                    .fill(scheme == .dark ? Color(white: 0.14) : Color(white: 0.94))
            }
            .environment(\.colorScheme, scheme)
            .opacity(opacity)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw RenderError.unavailable(name)
        }
        guard image.width == 240, image.height == 72 else { throw RenderError.size(name, image.width, image.height) }
        if name.hasSuffix("loading-reduced") {
            // Catch content centered inside the fixed frame pushing the cancel control outside it.
            let bitmap = NSBitmapImageRep(cgImage: image)
            let cancelPixels = (190..<220).reduce(0) { count, x in
                count + (18..<54).filter { y in
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { return false }
                    let brightness = (color.redComponent + color.greenComponent + color.blueComponent) / 3
                    return color.alphaComponent > 0.5 && (scheme == .dark ? brightness > 0.6 : brightness < 0.4)
                }.count
            }
            guard cancelPixels >= 8 else { throw RenderError.missingCancel(name) }
        }
        try png.write(to: destination.appendingPathComponent(name + ".png"))
        records.append(["name": name, "widthPx": image.width, "heightPx": image.height, "scale": 2,
                        "scope": "production component; opaque material; no live window"])
    }

    enum RenderError: Error {
        case unavailable(String)
        case size(String, Int, Int)
        case missingCancel(String)
    }
}
