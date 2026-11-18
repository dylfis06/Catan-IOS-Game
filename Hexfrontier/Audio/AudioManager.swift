import AVFoundation
import Foundation
import HexfrontierCore

/// Original synthesized cues. No downloaded or third-party recordings.
@MainActor final class AudioManager {
    private var player: AVAudioPlayer?
    func play(_ event: GameEvent, volume: Double, muted: Bool) {
        guard !muted, volume > 0 else { return }
        let frequency: Double
        switch event.kind {
        case .dice: frequency = 170
        case .build: frequency = 330
        case .production: frequency = 520
        case .trade: frequency = 440
        case .card: frequency = 660
        case .robber, .theft: frequency = 220
        case .award: frequency = 784
        case .victory: frequency = 880
        default: return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
            let data = Self.wave(frequency: frequency, duration: event.kind == .victory ? 0.7 : 0.13)
            player = try AVAudioPlayer(data: data, fileTypeHint: AVFileType.wav.rawValue)
            player?.volume = Float(volume) * 0.25
            player?.play()
        } catch { /* Optional audio failure must never interrupt gameplay. */ }
    }
    private static func wave(frequency: Double, duration: Double) -> Data {
        let rate = 22_050, count = Int(Double(rate) * duration), bytes = count * 2
        var data = Data()
        func text(_ value: String) { data.append(contentsOf: value.utf8) }
        func integer<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        text("RIFF"); integer(UInt32(bytes + 36)); text("WAVEfmt "); integer(UInt32(16))
        integer(UInt16(1)); integer(UInt16(1)); integer(UInt32(rate)); integer(UInt32(rate * 2))
        integer(UInt16(2)); integer(UInt16(16)); text("data"); integer(UInt32(bytes))
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            let envelope = min(1, t * 120) * pow(max(0, 1 - t / duration), 2)
            let signal = sin(2 * .pi * frequency * t) + 0.25 * sin(2 * .pi * frequency * 2.01 * t)
            integer(Int16(signal * envelope * 15_000))
        }
        return data
    }
}
