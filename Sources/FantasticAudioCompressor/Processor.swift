import Foundation
import SwiftUI

struct Item: Identifiable {
    enum Status {
        case waiting
        case working(Double)
        case done(before: Int, after: Int, output: String, note: String?)
        case skipped(String)
        case failed(String)
        case cancelled

        var isPending: Bool {
            switch self { case .waiting, .working: return true; default: return false }
        }
        var isFinished: Bool { !isPending }
    }
    let id = UUID()
    let url: URL
    var status: Status = .waiting
}

@MainActor
final class Processor: ObservableObject {
    static let shared = Processor()

    @Published private(set) var items: [Item] = []
    @Published private(set) var running = false
    @Published private(set) var savedBytes = 0
    @Published private(set) var startedAt: Date?
    @Published private(set) var finishedIn: TimeInterval?

    private var jobs: [UUID: FFmpegJob] = [:]
    private var stopRequested = false

    var pendingCount: Int { items.filter { if case .waiting = $0.status { return true }; return false }.count }
    var doneCount: Int { items.filter { $0.status.isFinished }.count }
    var activeCount: Int { items.filter { if case .working = $0.status { return true }; return false }.count }
    var failedCount: Int { items.filter { if case .failed = $0.status { return true }; return false }.count }

    /// Overall progress 0…1 for the items of the current queue.
    var overallProgress: Double {
        guard !items.isEmpty else { return 0 }
        let sum = items.reduce(0.0) { acc, it in
            switch it.status {
            case .waiting: return acc
            case let .working(p): return acc + p
            default: return acc + 1
            }
        }
        return sum / Double(items.count)
    }

    func add(_ urls: [URL]) {
        Task {
            let video = SettingsStore.shared.s.includeVideo
            let files = await Task.detached { Converter.collect(urls, includeVideo: video) }.value
            guard !files.isEmpty else { return }
            let known = Set(items.filter { $0.status.isPending }.map { $0.url.standardizedFileURL.path })
            let new = files.filter { !known.contains($0.standardizedFileURL.path) }.map { Item(url: $0) }
            items.append(contentsOf: new)
            if SettingsStore.shared.s.autoStart { start() }
        }
    }

    func start() {
        guard !running, pendingCount > 0 else { return }
        running = true
        stopRequested = false
        startedAt = Date()
        finishedIn = nil
        let settings = SettingsStore.shared.s  // snapshot: changes during the run don't affect it
        Task { await runQueue(settings) }
    }

    func stop() {
        stopRequested = true
        for i in items.indices { if case .waiting = items[i].status { items[i].status = .cancelled } }
        for j in jobs.values { j.cancel() }
    }

    func clearFinished() { items.removeAll { $0.status.isFinished } }
    func clearAll() { if !running { items.removeAll(); savedBytes = 0 } }
    func remove(_ id: UUID) {
        items.removeAll { item in
            guard item.id == id else { return false }
            if case .working = item.status { return false }
            return true
        }
    }

    func retryFailed() {
        for i in items.indices {
            switch items[i].status {
            case .failed, .cancelled: items[i].status = .waiting
            default: break
            }
        }
        start()
    }

    private func nextWaiting() -> Item? {
        guard !stopRequested else { return nil }
        guard let i = items.firstIndex(where: { if case .waiting = $0.status { return true }; return false }) else { return nil }
        items[i].status = .working(0)
        return items[i]
    }

    private func runQueue(_ settings: Settings) async {
        let limit = min(max(1, settings.threads), Settings.maxThreads)
        await withTaskGroup(of: Void.self) { group in
            var started = 0
            while started < limit, let item = nextWaiting() {
                group.addTask { await self.handle(item, settings) }
                started += 1
            }
            while await group.next() != nil {
                // Items added while running are picked up too.
                if let item = nextWaiting() { group.addTask { await self.handle(item, settings) } }
            }
        }
        running = false
        if let s = startedAt { finishedIn = Date().timeIntervalSince(s) }
        if pendingCount > 0 && !stopRequested { start() }
    }

    private func handle(_ item: Item, _ settings: Settings) async {
        let job = FFmpegJob()
        jobs[item.id] = job
        defer { jobs[item.id] = nil }
        let id = item.id
        do {
            let outcome = try await Converter.process(item.url, settings: settings, job: job) { f in
                Task { @MainActor in Processor.shared.setProgress(id, f) }
            }
            switch outcome {
            case let .converted(b, a, out, note):
                savedBytes += b - a
                set(id, .done(before: b, after: a, output: out.lastPathComponent, note: note))
            case let .skipped(why):
                set(id, .skipped(why))
            }
        } catch is CancellationError {
            set(id, .cancelled)
        } catch {
            set(id, job.isCancelled ? .cancelled : .failed(error.localizedDescription))
        }
    }

    private func setProgress(_ id: UUID, _ f: Double) {
        if let i = items.firstIndex(where: { $0.id == id }), case .working = items[i].status {
            items[i].status = .working(f)
        }
    }

    private func set(_ id: UUID, _ s: Item.Status) {
        if let i = items.firstIndex(where: { $0.id == id }) { items[i].status = s }
    }
}
