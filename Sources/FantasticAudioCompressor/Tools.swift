import Foundation

/// Locates ffmpeg: the app bundle first (Contents/Resources/bin), then Homebrew / MacPorts.
enum Tools {
    static let ffmpeg: URL? = path(for: "ffmpeg")

    static func path(for name: String) -> URL? {
        var dirs: [String] = []
        if let res = Bundle.main.resourceURL {
            dirs.append(res.appendingPathComponent("bin").path)
        }
        dirs += ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin"]
        for d in dirs {
            let p = (d as NSString).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        }
        return nil
    }

    /// Names of the encoders the found ffmpeg supports (e.g. "libopus", "aac_at").
    static let encoders: Set<String> = {
        guard let exe = ffmpeg else { return [] }
        let p = Process()
        p.executableURL = exe
        p.arguments = ["-hide_banner", "-encoders"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        var set = Set<String>()
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            if parts.count >= 2, parts[0].count == 6 { set.insert(String(parts[1])) }
        }
        return set
    }()
}

/// A running ffmpeg process that reports progress and can be cancelled.
final class FFmpegJob: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false

    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }

    func cancel() {
        lock.lock()
        cancelled = true
        let p = process
        lock.unlock()
        if let p, p.isRunning { p.terminate() }
    }

    /// Runs ffmpeg with `args` (which must include `-progress pipe:1`).
    /// `progress` receives 0…1 while encoding.
    func run(_ exe: URL, _ args: [String], progress: @escaping @Sendable (Double) -> Void) async throws -> (status: Int32, stderr: String) {
        try await withCheckedThrowingContinuation { cont in
            let p = Process()
            p.executableURL = exe
            p.arguments = args
            p.standardInput = FileHandle.nullDevice
            let out = Pipe(), err = Pipe()
            p.standardOutput = out
            p.standardError = err

            let state = ParseState()
            err.fileHandleForReading.readabilityHandler = { h in
                let d = h.availableData
                if !d.isEmpty { state.appendErr(d) }
            }
            out.fileHandleForReading.readabilityHandler = { h in
                let d = h.availableData
                if !d.isEmpty, let f = state.appendOut(d) { progress(f) }
            }
            p.terminationHandler = { proc in
                out.fileHandleForReading.readabilityHandler = nil
                err.fileHandleForReading.readabilityHandler = nil
                state.appendErr(err.fileHandleForReading.readDataToEndOfFile())
                cont.resume(returning: (proc.terminationStatus, state.stderrText))
            }

            lock.lock()
            if cancelled {
                lock.unlock()
                cont.resume(throwing: CancellationError())
                return
            }
            process = p
            do {
                try p.run()
                lock.unlock()
            } catch {
                lock.unlock()
                out.fileHandleForReading.readabilityHandler = nil
                err.fileHandleForReading.readabilityHandler = nil
                cont.resume(throwing: error)
            }
        }
    }
}

/// Collects ffmpeg output; finds the input duration in stderr and the position in `-progress` output.
private final class ParseState: @unchecked Sendable {
    private let lock = NSLock()
    private var err = Data()
    private var outTail = ""
    private var duration: Double = 0
    private var lastReported: Double = -1

    var stderrText: String { lock.lock(); defer { lock.unlock() }; return String(decoding: err, as: UTF8.self) }

    func appendErr(_ d: Data) {
        lock.lock(); defer { lock.unlock() }
        err.append(d)
        if err.count > 512 * 1024 { err = err.suffix(256 * 1024) }
        if duration == 0 {
            let s = String(decoding: err, as: UTF8.self)
            if let r = s.range(of: #"Duration: (\d+):(\d+):(\d+(?:\.\d+)?)"#, options: .regularExpression) {
                let parts = s[r].dropFirst("Duration: ".count).split(separator: ":")
                if parts.count == 3, let h = Double(parts[0]), let m = Double(parts[1]), let sec = Double(parts[2]) {
                    duration = h * 3600 + m * 60 + sec
                }
            }
        }
    }

    /// Returns a new progress fraction if it advanced by at least 1%.
    func appendOut(_ d: Data) -> Double? {
        lock.lock(); defer { lock.unlock() }
        outTail += String(decoding: d, as: UTF8.self)
        var lines = outTail.components(separatedBy: "\n")
        outTail = lines.removeLast()
        var result: Double?
        for line in lines {
            // out_time_us (new) and out_time_ms (old, actually microseconds too)
            guard line.hasPrefix("out_time_us=") || line.hasPrefix("out_time_ms="),
                  let us = Double(line.split(separator: "=").last ?? ""), duration > 0 else { continue }
            let f = min(max(us / 1_000_000 / duration, 0), 1)
            if f - lastReported >= 0.01 { lastReported = f; result = f }
        }
        return result
    }
}
