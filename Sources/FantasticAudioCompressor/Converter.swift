import Foundation

enum Outcome {
    case converted(before: Int, after: Int, output: URL, note: String?)
    case skipped(String)
}

struct ConvertError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum Converter {
    /// Audio extensions accepted as input (video containers are left out on purpose,
    /// so that "replace" mode never deletes a video).
    static let inputExtensions: Set<String> = [
        "mp3", "wav", "wave", "flac", "m4a", "m4b", "aac", "alac", "ogg", "oga", "opus",
        "wma", "aif", "aiff", "aifc", "caf", "ape", "wv", "mka", "mpc", "amr", "awb",
        "ac3", "eac3", "dts", "mp2", "mpa", "tta", "tak", "au", "snd", "spx", "dsf", "dff",
        "voc", "w64", "rf64", "3ga", "weba",
    ]

    /// Video containers: only taken when "include video" is on; their audio track is extracted.
    static let videoExtensions: Set<String> = [
        "mp4", "m4v", "mov", "qt", "mkv", "webm", "avi", "wmv", "asf", "flv", "f4v", "mpg", "mpeg",
        "m2v", "vob", "ts", "mts", "m2ts", "3gp", "3g2", "ogv", "divx", "rm", "rmvb", "mxf",
    ]

    static func isAudio(_ url: URL) -> Bool { inputExtensions.contains(url.pathExtension.lowercased()) }
    static func isVideo(_ url: URL) -> Bool { videoExtensions.contains(url.pathExtension.lowercased()) }

    /// Number of channels of the first audio stream (parsed from `ffmpeg -i` output), nil if unknown.
    static func probeChannels(_ exe: URL, _ url: URL) async -> Int? {
        guard let r = try? await FFmpegJob().run(exe, ["-hide_banner", "-nostdin", "-i", url.path], progress: { _ in }) else { return nil }
        guard let line = r.stderr.split(separator: "\n").first(where: { $0.contains("Stream #") && $0.contains(": Audio:") }) else { return nil }
        let parts = line.components(separatedBy: ", ")
        guard let hz = parts.firstIndex(where: { $0.hasSuffix(" Hz") }), hz + 1 < parts.count else { return nil }
        let layout = parts[hz + 1].trimmingCharacters(in: .whitespaces)
        switch layout {
        case "mono": return 1
        case "stereo", "downmix": return 2
        default:
            if let n = Int(layout.split(separator: " ").first ?? ""), layout.contains("channel") { return n }
            return 3 // 2.1, 5.1, quad …: more than stereo
        }
    }

    /// Settings for one file: in stereo mode a mono source stays mono, and bitrate formats get half
    /// the bitrate (48 kbit/s stereo = 2 × 24, so a mono file gets 24 kbit/s).
    static func adapted(_ s: Settings, channels: Int?) -> (Settings, String?) {
        guard s.channels == .stereo, s.monoHalfBitrate, channels == 1 else { return (s, nil) }
        var e = s
        e.channels = .mono
        switch s.format {
        case .opus:
            e.opusKbps = max(6, s.opusKbps / 2)
            return (e, "моно · \(e.opusKbps) кбит/с")
        case .aac:
            e.aacKbps = max(32, s.aacKbps / 2)
            return (e, "моно · \(e.aacKbps) кбит/с")
        case .mp3 where s.mp3Mode == .cbr:
            e.mp3Kbps = max(32, s.mp3Kbps / 2)
            return (e, "моно · \(e.mp3Kbps) кбит/с")
        default:
            return (e, "моно")
        }
    }

    // MARK: - ffmpeg arguments

    static func codecArgs(_ s: Settings) -> [String] {
        switch s.format {
        case .opus:
            return ["-c:a", "libopus", "-b:a", "\(s.opusKbps)k", "-vbr", s.opusVBR.rawValue,
                    "-application", s.opusApplication.rawValue,
                    "-frame_duration", String(format: "%g", s.opusFrameMs), "-compression_level", "10"]
        case .mp3:
            var a = ["-c:a", "libmp3lame", "-compression_level", "0", "-id3v2_version", "3"]
            a += s.mp3Mode == .vbr ? ["-q:a", "\(s.mp3VBR)"] : ["-b:a", "\(s.mp3Kbps)k"]
            return a
        case .aac:
            let enc = Tools.encoders.contains("aac_at") ? "aac_at" : "aac"
            return ["-c:a", enc, "-b:a", "\(s.aacKbps)k", "-movflags", "+faststart"]
        case .vorbis:
            return ["-c:a", "libvorbis", "-q:a", "\(s.vorbisQuality)"]
        case .flac:
            var a = ["-c:a", "flac", "-compression_level", "\(s.flacLevel)"]
            switch s.bitDepth {
            case .b16: a += ["-sample_fmt", "s16"]
            case .b24, .f32: a += ["-sample_fmt", "s32", "-bits_per_raw_sample", "24"]
            case .source: break
            }
            return a
        case .alac:
            var a = ["-c:a", "alac", "-movflags", "+faststart"]
            switch s.bitDepth {
            case .b16: a += ["-sample_fmt", "s16p"]
            case .b24, .f32: a += ["-sample_fmt", "s32p", "-bits_per_raw_sample", "24"]
            case .source: break
            }
            return a
        case .wav:
            switch s.bitDepth {
            case .b24: return ["-c:a", "pcm_s24le"]
            case .f32: return ["-c:a", "pcm_f32le"]
            case .b16, .source: return ["-c:a", "pcm_s16le"]
            }
        }
    }

    static func arguments(input: URL, output: URL, settings s: Settings, cover: Bool) -> [String] {
        var a = ["-hide_banner", "-nostdin", "-y", "-nostats", "-progress", "pipe:1", "-threads", "1",
                 "-i", input.path, "-map", "0:a:0"]
        if cover {
            a += ["-map", "0:v:0?", "-c:v", "copy", "-disposition:v:0", "attached_pic"]
        }
        a += s.keepMetadata ? ["-map_metadata", "0"] : ["-map_metadata", "-1", "-map_chapters", "-1"]
        switch s.channels {
        case .mono: a += ["-ac", "1"]
        case .stereo: a += ["-ac", "2"]
        case .source: break
        }
        if s.format != .opus, s.sampleRate > 0 { a += ["-ar", "\(s.sampleRate)"] }
        a += codecArgs(s)
        a.append(output.path)
        return a
    }

    // MARK: - Processing

    /// Converts one file. Depending on `settings.after` the result is put next to the
    /// original or replaces it (the original goes to the Trash or is deleted).
    static func process(_ url: URL, settings base: Settings, job: FFmpegJob,
                        progress: @escaping @Sendable (Double) -> Void) async throws -> Outcome {
        guard let exe = Tools.ffmpeg else { throw ConvertError(message: "ffmpeg не найден") }
        let fm = FileManager.default
        let video = isVideo(url)
        var s = base
        if video && !s.replaceVideo { s.after = .keepBoth } // source videos are kept unless allowed
        var note: String?
        if s.channels == .stereo && s.monoHalfBitrate {
            (s, note) = adapted(s, channels: await probeChannels(exe, url))
            if job.isCancelled { throw CancellationError() }
        }
        let ext = s.format.fileExtension
        let srcExt = url.pathExtension.lowercased()
        if !video, s.skipSameFormat, srcExt == ext || (s.format == .vorbis && srcExt == "oga") {
            return .skipped("Уже в формате \(s.format.title)")
        }

        let attrs = try fm.attributesOfItem(atPath: url.path)
        let before = (attrs[.size] as? Int) ?? 0

        // Work in a temporary folder on the same volume, so the final move is instant.
        let workDir = (try? fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                   appropriateFor: url, create: true))
            ?? fm.temporaryDirectory.appendingPathComponent("FAC-\(UUID().uuidString)")
        try? fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workDir) }
        let tmp = workDir.appendingPathComponent("out").appendingPathExtension(ext)

        let wantCover = !video && s.keepMetadata && s.format.supportsCover
        var r = try await job.run(exe, arguments(input: url, output: tmp, settings: s, cover: wantCover), progress: progress)
        if job.isCancelled { throw CancellationError() }
        if r.status != 0 && wantCover { // the picture stream may be unsupported by the container — retry without it
            try? fm.removeItem(at: tmp)
            r = try await job.run(exe, arguments(input: url, output: tmp, settings: s, cover: false), progress: progress)
            if job.isCancelled { throw CancellationError() }
        }
        guard r.status == 0 else {
            if r.stderr.contains("matches no streams") { throw ConvertError(message: "Нет звуковой дорожки") }
            throw ConvertError(message: lastError(r.stderr))
        }

        let after = (try fm.attributesOfItem(atPath: tmp.path)[.size] as? Int) ?? 0
        guard after > 0 else { throw ConvertError(message: "Пустой результат") }
        if s.after.replaces && s.onlyIfSmaller && after >= before {
            return .skipped("Не стал меньше — оставлен исходник")
        }

        // Keep timestamps / permissions of the original.
        var keep: [FileAttributeKey: Any] = [:]
        for k in [FileAttributeKey.modificationDate, .creationDate, .posixPermissions] {
            if let v = attrs[k] { keep[k] = v }
        }
        try? fm.setAttributes(keep, ofItemAtPath: tmp.path)

        let natural = url.deletingPathExtension().appendingPathExtension(ext)
        let dest: URL
        switch s.after {
        case .keepBoth:
            dest = unique(natural)
            try fm.moveItem(at: tmp, to: dest)
        case .trashOriginal, .deleteOriginal:
            let samePath = natural.standardizedFileURL.path == url.standardizedFileURL.path
            dest = samePath ? url : unique(natural)
            var trashed: NSURL?
            if s.after == .trashOriginal {
                try fm.trashItem(at: url, resultingItemURL: &trashed)
            } else if samePath {
                // Replace in place atomically; the original is discarded.
                _ = try fm.replaceItemAt(url, withItemAt: tmp)
                return .converted(before: before, after: after, output: dest, note: note)
            }
            do {
                try fm.moveItem(at: tmp, to: dest)
            } catch {
                if let t = trashed as URL? { try? fm.moveItem(at: t, to: url) } // roll back
                throw error
            }
            if s.after == .deleteOriginal { try fm.removeItem(at: url) }
        }
        return .converted(before: before, after: after, output: dest, note: note)
    }

    /// "name.opus" → "name (1).opus" … if taken.
    static func unique(_ url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return url }
        let dir = url.deletingLastPathComponent()
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var i = 1
        while true {
            let c = dir.appendingPathComponent("\(base) (\(i))").appendingPathExtension(ext)
            if !fm.fileExists(atPath: c.path) { return c }
            i += 1
        }
    }

    private static func lastError(_ stderr: String) -> String {
        let lines = stderr.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let interesting = lines.last { l in
            let low = l.lowercased()
            return low.contains("error") || low.contains("invalid") || low.contains("not ") || low.contains("unable")
        }
        return String((interesting ?? lines.last ?? "ошибка ffmpeg").suffix(200))
    }

    /// Expands dropped files/folders into audio (and optionally video) files (recursive, skips hidden files).
    static func collect(_ urls: [URL], includeVideo: Bool) -> [URL] {
        let accept: (URL) -> Bool = { isAudio($0) || (includeVideo && isVideo($0)) }
        var out: [URL] = []
        let fm = FileManager.default
        for u in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: u.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                let en = fm.enumerator(at: u, includingPropertiesForKeys: [.isRegularFileKey],
                                       options: [.skipsHiddenFiles, .skipsPackageDescendants])
                while let f = en?.nextObject() as? URL {
                    if accept(f), (try? f.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                        out.append(f)
                    }
                }
            } else if accept(u) {
                out.append(u)
            }
        }
        return out.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }
}
