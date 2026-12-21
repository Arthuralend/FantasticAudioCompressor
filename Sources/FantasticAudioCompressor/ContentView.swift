import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    var body: some View {
        HStack(spacing: 0) {
            SettingsPanel().frame(width: 330)
            Rectangle().fill(Theme.border).frame(width: 1)
            QueueView()
        }
        .background(Theme.background)
        .ignoresSafeArea()
        .preferredColorScheme(nil)
    }
}

struct QueueView: View {
    @ObservedObject var proc = Processor.shared
    @ObservedObject var store = SettingsStore.shared
    @State private var targeted = false
    @State private var confirmDelete = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            if Tools.ffmpeg == nil { missingFFmpeg }
            if proc.items.isEmpty {
                dropZone(big: true).padding(20)
            } else {
                dropZone(big: false).padding(.horizontal, 20).padding(.top, 14)
                list
                footer
            }
        }
        .frame(minWidth: 520)
        .background(Theme.background)
        .dropDestination(for: URL.self) { urls, _ in
            proc.add(urls); return true
        } isTargeted: { targeted = $0 }
        .confirmationDialog("Исходные файлы будут удалены безвозвратно",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Конвертировать и удалить исходники", role: .destructive) { proc.start() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Выбран режим «Заменить, исходник удалить навсегда». Восстановить оригиналы будет нельзя.")
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Очередь").font(Theme.title(24)).foregroundStyle(Theme.text)
                HStack(spacing: 6) {
                    Circle().fill(Theme.accent).frame(width: 6, height: 6)
                    Text(store.s.summary + " · " + store.s.after.title.lowercased())
                        .font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
            }
            Spacer()
            Button { openPanel() } label: { Label("Добавить…", systemImage: "plus") }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut("o")
            if proc.running {
                Button { proc.stop() } label: { Label("Стоп", systemImage: "stop.fill") }
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(".")
            } else {
                Button {
                    if store.s.after == .deleteOriginal { confirmDelete = true } else { proc.start() }
                } label: { Label("Конвертировать", systemImage: "waveform") }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(proc.pendingCount == 0 || Tools.ffmpeg == nil)
                    .keyboardShortcut(.return)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 34)
        .padding(.bottom, 4)
    }

    private var missingFFmpeg: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger)
            Text("ffmpeg не найден. Соберите приложение скриптом build_app.sh или установите: brew install ffmpeg")
                .font(.system(size: 12)).foregroundStyle(Theme.text)
            Spacer()
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accentSoft))
        .padding(.horizontal, 20).padding(.top, 10)
    }

    // MARK: Drop zone

    private func dropZone(big: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: big ? 20 : 14, style: .continuous)
        return ZStack {
            shape.fill(targeted ? Theme.accentSoft.opacity(0.7) : Theme.card)
            shape.strokeBorder(targeted ? Theme.accent : Theme.border,
                               style: StrokeStyle(lineWidth: targeted ? 2 : 1.5, dash: [7, 5]))
            if big {
                VStack(spacing: 14) {
                    ZStack {
                        Circle().fill(Theme.accentSoft).frame(width: 84, height: 84)
                        Image(systemName: "waveform").font(.system(size: 34, weight: .medium)).foregroundStyle(Theme.accent)
                    }
                    Text("Перетащите аудиофайлы или папки").font(Theme.title(22)).foregroundStyle(Theme.text)
                    Text("Вложенные папки обрабатываются целиком · MP3, WAV, FLAC, M4A, OGG, Opus, AIFF, WMA и другие"
                         + (store.s.includeVideo ? " · из видео (MP4, MOV, MKV…) извлекается звук" : ""))
                        .font(.system(size: 12.5)).foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 420)
                    Button("Выбрать файлы…") { openPanel() }.buttonStyle(SecondaryButtonStyle()).padding(.top, 4)
                }
                .padding(30)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle").font(.system(size: 16)).foregroundStyle(Theme.accent)
                    Text("Перетащите ещё файлы или папки").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.secondary)
                }
            }
        }
        .frame(maxHeight: big ? .infinity : 54)
        .contentShape(shape)
        .onTapGesture(count: 2) { openPanel() }
        .animation(.easeOut(duration: 0.15), value: targeted)
    }

    // MARK: List

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(proc.items) { ItemRow(item: $0) }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 8) {
            Bar(value: proc.overallProgress, height: 5)
            HStack(spacing: 14) {
                stat("Готово", "\(proc.doneCount) из \(proc.items.count)")
                if proc.activeCount > 0 { stat("В работе", "\(proc.activeCount)") }
                if proc.failedCount > 0 { stat("Ошибок", "\(proc.failedCount)", color: Theme.danger) }
                stat(proc.savedBytes >= 0 ? "Сэкономлено" : "Прирост",
                     fmt(abs(proc.savedBytes)), color: proc.savedBytes >= 0 ? Theme.success : Theme.secondary)
                if let t = proc.finishedIn, !proc.running { stat("Время", duration(t)) }
                Spacer()
                if proc.failedCount > 0 && !proc.running {
                    Button("Повторить ошибки") { proc.retryFailed() }.buttonStyle(SecondaryButtonStyle())
                }
                Button("Очистить готовые") { proc.clearFinished() }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(proc.doneCount == 0)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(Theme.sidebar.opacity(0.6))
        .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
    }

    private func stat(_ title: String, _ value: String, color: Color = Theme.text) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased()).font(.system(size: 9.5, weight: .semibold)).tracking(0.5).foregroundStyle(Theme.tertiary)
            Text(value).font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(color)
        }
    }

    private func duration(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    private func openPanel() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = true
        p.allowsMultipleSelection = true
        p.allowedContentTypes = store.s.includeVideo ? [.audio, .movie, .folder] : [.audio, .folder]
        p.prompt = "Добавить"
        p.message = "Выберите аудиофайлы или папки (вложенные папки тоже будут обработаны)"
        if p.runModal() == .OK { proc.add(p.urls) }
    }
}

func fmt(_ n: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file) }

struct ItemRow: View {
    let item: Item
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 3) {
                Text(item.url.lastPathComponent).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text).lineLimit(1).truncationMode(.middle)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.tertiary)
                    .lineLimit(1).truncationMode(.head)
                if case let .working(p) = item.status { Bar(value: p, height: 3).padding(.top, 2) }
            }
            Spacer(minLength: 8)
            status
            if hover && !isWorking {
                Button { Processor.shared.remove(item.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.tertiary)
                        .frame(width: 20, height: 20).background(Circle().fill(Theme.track))
                }
                .buttonStyle(.plain).help("Убрать из списка")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(hover ? Theme.cardHover : Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.border))
        .onHover { hover = $0 }
        .contextMenu {
            Button("Показать в Finder") { reveal() }
        }
    }

    private var isWorking: Bool { if case .working = item.status { return true }; return false }

    private var subtitle: String {
        if case let .done(_, _, out, note) = item.status { return "→ " + out + (note.map { " · " + $0 } ?? "") }
        return (item.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
    }

    private var icon: some View {
        let (sym, color): (String, Color) = {
            switch item.status {
            case .waiting: return ("music.note", Theme.tertiary)
            case .working: return ("waveform", Theme.accent)
            case .done: return ("checkmark", Theme.success)
            case .skipped: return ("arrow.uturn.right", Theme.secondary)
            case .failed: return ("exclamationmark", Theme.danger)
            case .cancelled: return ("minus", Theme.tertiary)
            }
        }()
        return ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color.opacity(0.13))
            Image(systemName: sym).font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
        }
        .frame(width: 32, height: 32)
    }

    @ViewBuilder private var status: some View {
        switch item.status {
        case .waiting:
            Text("в очереди").font(.system(size: 12)).foregroundStyle(Theme.tertiary)
        case let .working(p):
            Text("\(Int(p * 100))%").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(Theme.accent)
        case let .done(b, a, _, _):
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(fmt(b)) → \(fmt(a))").font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.secondary)
                Text(a <= b ? "−\(100 - a * 100 / max(b, 1))%" : "+\(a * 100 / max(b, 1) - 100)%")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(a <= b ? Theme.success : Theme.secondary)
            }
        case let .skipped(w):
            Text(w).font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(1)
        case let .failed(m):
            Text(m).font(.system(size: 12)).foregroundStyle(Theme.danger).lineLimit(2)
                .frame(maxWidth: 260, alignment: .trailing).help(m)
        case .cancelled:
            Text("отменено").font(.system(size: 12)).foregroundStyle(Theme.tertiary)
        }
    }

    private func reveal() {
        var url = item.url
        if case let .done(_, _, out, _) = item.status { url = item.url.deletingLastPathComponent().appendingPathComponent(out) }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
