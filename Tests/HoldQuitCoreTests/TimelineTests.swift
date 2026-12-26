import Foundation
import Testing
@testable import HoldQuitCore

@Suite struct TimelineTests {
    typealias Frame = EffectManifest.Keyframe
    typealias Track = EffectManifest.Track

    private func orbit() throws -> EffectManifest {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try EffectCatalog.read(root.appending(path: "Resources/Effects/orbit/effect.json"))
    }

    @Test func curvesAndPlayback() {
        for (curve, expected) in [(EffectManifest.Curve.linear, Float(0.25)), (.easeIn, 0.0625),
            (.easeOut, 0.4375), (.easeInOut, 0.15625), (.step, 0)] {
            let track = Track(property: .progress, frames: [
                Frame(time: 0, value: 0, easing: curve), Frame(time: 0.5, value: 1), Frame(time: 1, value: 0)
            ])
            #expect(track.sample(-1) == 0)
            #expect(track.sample(0.125) == expected)
            #expect(track.sample(0.5) == 1)
            #expect(track.sample(0.75) == 0.5)
            #expect(track.sample(1.1) == 0)
        }
    }

    @Test func legacyAndRoundTrip() throws {
        var effect = try orbit()
        let original = effect
        var track = effect.hold[0].baseTrack(.scale)
        #expect(track.sample(1) == 0.82)
        track.frames.insert(Frame(time: 0.45, value: 1.3, easing: .easeOut), at: 1)
        effect.hold[0].setTrack(track, for: .scale)
        effect.hold[0].setTrack(track, for: .scale)
        #expect(try EffectManifest.decode(effect.encoded()) == effect)
        effect.hold[0].setTrack(nil, for: .scale)
        #expect(original == effect)
    }

    @Test func invalidTracks() throws {
        var effect = try orbit()
        let track = effect.hold[0].baseTrack(.opacity)
        let start = Frame(time: 0, value: 1)
        let end = Frame(time: 1, value: 0)
        let tooMany = (0...12).map { Frame(time: Float($0) / 12, value: 0) }
        for frames in [[], [start], [end, start], [start, end, end], [start, Frame(time: 0.005, value: 1), end],
                       [start, Frame(time: 0.5, value: 1.1), end], tooMany] {
            effect.hold[0].tracks = [Track(property: .opacity, frames: frames)]
            #expect(throws: EffectError.self) { try effect.validate() }
        }
        effect.hold[0].tracks = [track, track]
        #expect(throws: EffectError.self) { try effect.validate() }
        effect.hold[0].tracks = nil
        effect.hold[1].tracks = [track]
        #expect(throws: EffectError.self) { try effect.validate() }
    }

    @Test func denseTimelineRoundTrip() throws {
        var effect = try orbit()
        var ring = effect.hold[1]
        ring.tracks = ring.properties.map { property in
            Track(property: property, frames: (0...11).map {
                Frame(time: Float($0) / 11, value: 0.15, easing: .easeInOut)
            })
        }
        effect.hold = [effect.hold[0]] + Array(repeating: ring, count: 7)
        effect.burst = effect.hold
        try effect.validate()
        let data = try effect.encoded()
        #expect(data.count <= EffectManifest.byteLimit)
        #expect(try EffectManifest.decode(data) == effect)
        #expect(throws: EffectError.self) {
            try EffectManifest.decode(data + Data(repeating: 32, count: EffectManifest.byteLimit))
        }
    }
}
