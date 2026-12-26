#if DEBUG
import AppKit
import HoldQuitCore

/// Render the web store with the same Metal renderer used by the app.
enum CommunityPreviews {
    @MainActor static func renderIfRequested() throws -> Bool {
        guard let output = ProcessInfo.processInfo.environment["HOLDQUIT_COMMUNITY_PREVIEWS"] else { return false }
        let data = try Data(contentsOf: URL(filePath: "docs/community/catalog.json"))
        let catalog = try CommunityCatalog.decode(data)
        guard let renderer = EffectRenderer.shared,
            let image = NSImage(contentsOfFile: "Resources/AppIcon.icns"),
            let icon = EffectIcon(image, seed: "com.holdquit.app")
        else { throw EffectError("Metal preview renderer unavailable") }

        for item in catalog.items {
            try autoreleasepool {
                let effect = item.effect
                let folder = URL(filePath: output, directoryHint: .isDirectory)
                let side = 360
                let sheet = try canvas(side * 7)
                let thumbnail = try canvas(side)
                let hold = (0...24).map { EffectMoment.hold(Float($0) / 24) }
                let burst = (1...19).map { EffectMoment.burst(Float($0) / 19) }
                let moments = hold + burst + [effect.highlight]
                for (i, moment) in moments.enumerated() {
                    try autoreleasepool {
                        let frame = EffectScene.frame(effect, moment, art: icon.art,
                            size: min(102, 248 / Float(effect.reach)), time: Float(i) / 30, reach: Float(effect.reach))
                        guard let image = renderer.images([frame], icon: icon.texture, side: side, scale: 2).first
                        else { throw EffectError("Failed to render " + effect.id) }
                        if i == moments.count - 1 {
                            thumbnail.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
                        } else {
                            sheet.draw(image, in: CGRect(x: i % 7 * side, y: (6 - i / 7) * side,
                                width: side, height: side))
                        }
                    }
                }
                try write(sheet, to: folder.appending(path: effect.id + ".png"))
                try write(thumbnail, to: folder.appending(path: effect.id + "-still.png"))
            }
        }
        return true
    }

    private static func canvas(_ side: Int) throws -> CGContext {
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw EffectError("Could not create preview canvas") }
        context.interpolationQuality = .high
        context.setFillColor(red: 0.047, green: 0.055, blue: 0.09, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        return context
    }

    private static func write(_ context: CGContext, to url: URL) throws {
        guard let image = context.makeImage(),
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw EffectError("Failed to encode preview") }
        try data.write(to: url)
    }
}
#endif
