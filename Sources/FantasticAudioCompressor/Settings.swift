import Foundation
import SwiftUI

// MARK: - Formats

enum OutputFormat: String, CaseIterable, Codable, Identifiable {
    case opus, mp3, aac, vorbis, flac, alac, wav
    var id: String { rawValue }

    var title: String {
        switch self {
        case .opus: return "Opus"
        case .mp3: return "MP3"
        case .aac: return "AAC"
        case .vorbis: return "Vorbis"
        case .flac: return "FLAC"
        case .alac: return "ALAC"
        case .wav: return "WAV"
        }
    }

    var subtitle: String {
        switch self {
        case .opus: return ".opus · лучший для речи"
        case .mp3: return ".mp3 · совместимость"
        case .aac: return ".m4a · Apple"
        case .vorbis: return ".ogg"
        case .flac: return ".flac · без потерь"
        case .alac: return ".m4a · без потерь"
        case .wav: return ".wav · PCM"
        }
    }

    var fileExtension: String {
        switch self {
        case .opus: return "opus"
        case .mp3: return "mp3"
        case .aac, .alac: return "m4a"
        case .vorbis: return "ogg"
        case .flac: return "flac"
        case .wav: return "wav"
        }
    }

    var isLossless: Bool { [.flac, .alac, .wav].contains(self) }
    /// Container can carry an embedded cover picture.
    var supportsCover: Bool { [.mp3, .aac, .flac, .alac].contains(self) }
}

// MARK: - Opus

struct OpusPreset: Identifiable, Hashable {
    let kbps: Int
    let quality: String
    let stereo: Bool
    var id: Int { kbps }

    static let all: [OpusPreset] = [
        .init(kbps: 16, quality: "Очень хорошее", stereo: false),
        .init(kbps: 24, quality: "Отличное для речи", stereo: false),
        .init(kbps: 32, quality: "Высокое", stereo: false),
        .init(kbps: 48, quality: "Очень высокое", stereo: true),
        .init(kbps: 64, quality: "Очень высокое", stereo: true),
        .init(kbps: 96, quality: "Прозрачное (музыка)", stereo: true),
        .init(kbps: 128, quality: "Эталонное (музыка)", stereo: true),
    ]
}

enum OpusApplication: String, CaseIterable, Codable, Identifiable {
    case audio, voip, lowdelay
    var id: String { rawValue }
    var title: String {
        switch self {
        case .audio: return "Музыка"
        case .voip: return "Речь"
        case .lowdelay: return "Низкая задержка"
        }
    }
}

enum OpusVBR: String, CaseIterable, Codable, Identifiable {
    case on, constrained, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .on: return "VBR"
        case .constrained: return "CVBR"
        case .off: return "CBR"
        }
    }
}

// MARK: - Common options

enum ChannelMode: String, CaseIterable, Codable, Identifiable {
    case source, mono, stereo
    var id: String { rawValue }
    var title: String {
        switch self {
        case .source: return "Как в исходнике"
        case .mono: return "Моно"
        case .stereo: return "Стерео"
        }
    }
}

enum AfterAction: String, CaseIterable, Codable, Identifiable {
    case keepBoth, trashOriginal, deleteOriginal
    var id: String { rawValue }
    var title: String {
        switch self {
        case .keepBoth: return "Сохранить рядом с исходником"
        case .trashOriginal: return "Заменить, исходник — в Корзину"
        case .deleteOriginal: return "Заменить, исходник удалить навсегда"
        }
    }
    var subtitle: String {
        switch self {
        case .keepBoth: return "Новый файл появится в той же папке"
        case .trashOriginal: return "Можно восстановить из Корзины"
        case .deleteOriginal: return "Без возможности восстановления"
        }
    }
    var replaces: Bool { self != .keepBoth }
}

enum MP3Mode: String, CaseIterable, Codable, Identifiable {
    case vbr, cbr
    var id: String { rawValue }
    var title: String { self == .vbr ? "VBR" : "CBR" }
}

enum BitDepth: Int, CaseIterable, Codable, Identifiable {
    case source = 0, b16 = 16, b24 = 24, f32 = 32
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .source: return "Как в исходнике"
        case .b16: return "16 бит"
        case .b24: return "24 бит"
        case .f32: return "32 бит float"
        }
    }
}

// MARK: - Settings

struct Settings: Codable, Equatable {
    var format: OutputFormat = .opus

    // Opus
    var opusKbps: Int = 24
    var opusApplication: OpusApplication = .voip
    var opusVBR: OpusVBR = .on
    var opusFrameMs: Double = 20

    // MP3
    var mp3Mode: MP3Mode = .vbr
    var mp3VBR: Int = 2          // LAME -V 0…9 (0 = best)
    var mp3Kbps: Int = 192

    // AAC
    var aacKbps: Int = 128

    // Vorbis
    var vorbisQuality: Int = 5   // 0…10

    // Lossless
    var flacLevel: Int = 8       // 0…12
    var bitDepth: BitDepth = .source

    // Common
    var channels: ChannelMode = .source
    var sampleRate: Int = 0      // 0 = как в исходнике
    var after: AfterAction = .keepBoth
    var monoHalfBitrate = true     // stereo mode: mono sources stay mono at half the bitrate
    var includeVideo = false       // also take video files (audio track is extracted)
    var replaceVideo = false       // apply "replace" modes to source videos too
    var onlyIfSmaller = false
    var skipSameFormat = false
    var keepMetadata = true
    var autoStart = false
    var threads: Int = ProcessInfo.processInfo.activeProcessorCount

    static let maxThreads = max(1, ProcessInfo.processInfo.activeProcessorCount)

    init() {}

    // Tolerant decoding: new fields get defaults, old saved settings keep working.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? d }
        format = v(.format, format)
        opusKbps = v(.opusKbps, opusKbps)
        opusApplication = v(.opusApplication, opusApplication)
        opusVBR = v(.opusVBR, opusVBR)
        opusFrameMs = v(.opusFrameMs, opusFrameMs)
        mp3Mode = v(.mp3Mode, mp3Mode)
        mp3VBR = v(.mp3VBR, mp3VBR)
        mp3Kbps = v(.mp3Kbps, mp3Kbps)
        aacKbps = v(.aacKbps, aacKbps)
        vorbisQuality = v(.vorbisQuality, vorbisQuality)
        flacLevel = v(.flacLevel, flacLevel)
        bitDepth = v(.bitDepth, bitDepth)
        channels = v(.channels, channels)
        sampleRate = v(.sampleRate, sampleRate)
        after = v(.after, after)
        monoHalfBitrate = v(.monoHalfBitrate, monoHalfBitrate)
        includeVideo = v(.includeVideo, includeVideo)
        replaceVideo = v(.replaceVideo, replaceVideo)
        onlyIfSmaller = v(.onlyIfSmaller, onlyIfSmaller)
        skipSameFormat = v(.skipSameFormat, skipSameFormat)
        keepMetadata = v(.keepMetadata, keepMetadata)
        autoStart = v(.autoStart, autoStart)
        threads = min(max(1, v(.threads, threads)), Settings.maxThreads)
    }

    /// Nominal bitrate for size estimates (nil for VBR-by-quality / lossless).
    var nominalKbps: Int? {
        switch format {
        case .opus: return opusKbps
        case .aac: return aacKbps
        case .mp3: return mp3Mode == .cbr ? mp3Kbps : nil
        default: return nil
        }
    }

    var summary: String {
        let ch = channels == .source ? "" : " · \(channels.title.lowercased())"
        switch format {
        case .opus: return "Opus \(opusKbps) кбит/с\(ch)"
        case .mp3: return (mp3Mode == .vbr ? "MP3 V\(mp3VBR)" : "MP3 \(mp3Kbps) кбит/с") + ch
        case .aac: return "AAC \(aacKbps) кбит/с\(ch)"
        case .vorbis: return "Vorbis q\(vorbisQuality)\(ch)"
        case .flac: return "FLAC, уровень \(flacLevel)\(ch)"
        case .alac: return "ALAC\(ch)"
        case .wav: return "WAV\(ch)"
        }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()
    private static let key = "settings.v1"

    @Published var s: Settings {
        didSet { if s != oldValue { save() } }
    }

    private init() {
        if let d = UserDefaults.standard.data(forKey: Self.key),
           let v = try? JSONDecoder().decode(Settings.self, from: d) {
            s = v
        } else {
            s = Settings()
        }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: Self.key) }
    }

    func reset() { s = Settings() }
}
