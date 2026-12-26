import Foundation

extension EffectManifest {
    package enum Curve: String, Codable, CaseIterable, Sendable {
        case linear, easeIn, easeOut, easeInOut, step

        package func evaluate(_ t: Float) -> Float {
            switch self {
            case .linear: t
            case .easeIn: t * t
            case .easeOut: t * (2 - t)
            case .easeInOut: t * t * (3 - 2 * t)
            case .step: t < 1 ? 0 : 1
            }
        }
    }

    package enum Property: String, Codable, CaseIterable, Sendable {
        case progress, scale, opacity, radius, width

        package var range: ClosedRange<Float> {
            switch self {
            case .progress, .opacity: 0...1
            case .scale: 0...1.5
            case .radius: 0.1...1.5
            case .width: 0.005...0.25
            }
        }
    }

    package struct Keyframe: Codable, Hashable, Sendable {
        package var time: Float
        package var value: Float
        // Easing from this frame to the next.
        package var easing: Curve

        package init(time: Float, value: Float, easing: Curve = .linear) {
            self.time = time
            self.value = value
            self.easing = easing
        }
    }

    package struct Track: Codable, Hashable, Sendable {
        package let property: Property
        package var frames: [Keyframe]
        package static let limit = 12

        package init(property: Property, frames: [Keyframe]) {
            self.property = property
            self.frames = frames
        }

        package func sample(_ time: Float) -> Float {
            guard var left = frames.first else { return 0 }
            if time <= left.time { return left.value }
            for right in frames.dropFirst() {
                if time < right.time {
                    let t = (time - left.time) / (right.time - left.time)
                    return left.value + (right.value - left.value) * left.easing.evaluate(t)
                }
                left = right
            }
            return left.value
        }
    }
}

extension EffectManifest.Layer {
    package typealias Property = EffectManifest.Property
    package typealias Track = EffectManifest.Track

    package var properties: [Property] {
        var result: [Property] = [.progress]
        if type == .icon { result += [.scale, .opacity] }
        if type.defaultRadius != nil { result.append(.radius) }
        if type.defaultWidth != nil { result.append(.width) }
        return result
    }

    package func track(_ property: Property) -> Track? {
        tracks?.first { $0.property == property }
    }

    package func baseTrack(_ property: Property) -> Track {
        let pair: [Float]
        switch property {
        case .progress: pair = [0, 1]
        case .scale: pair = scale ?? [1, 1]
        case .opacity: pair = opacity ?? [1, 1]
        case .radius: pair = [effectiveRadius, effectiveRadius]
        case .width: pair = [effectiveWidth, effectiveWidth]
        }
        return Track(property: property, frames: [.init(time: 0, value: pair[0]), .init(time: 1, value: pair[1])])
    }

    package mutating func setTrack(_ track: Track?, for property: Property) {
        var next = tracks ?? []
        next.removeAll { $0.property == property }
        if let track { next.append(track) }
        tracks = next.isEmpty ? nil : next
    }

    func validateTracks() throws {
        guard let tracks else { return }
        var used = Set<Property>()
        for track in tracks {
            let frames = track.frames
            guard properties.contains(track.property), used.insert(track.property).inserted,
                (2...Track.limit).contains(frames.count), frames.first?.time == 0, frames.last?.time == 1,
                frames.allSatisfy({ track.property.range.contains($0.value) }),
                zip(frames, frames.dropFirst()).allSatisfy({ $1.time - $0.time >= 0.00999 })
            else {
                throw EffectError(tr("请检查关键帧的属性、顺序、间隔和数值范围。", "Check keyframe properties, order, spacing and values."))
            }
        }
    }
}
