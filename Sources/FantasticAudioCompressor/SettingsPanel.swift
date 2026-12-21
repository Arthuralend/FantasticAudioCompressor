import SwiftUI

/// Left column: all conversion settings.
struct SettingsPanel: View {
    @ObservedObject var store = SettingsStore.shared
    @ObservedObject var proc = Processor.shared

    private var s: Binding<Settings> { $store.s }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                formatCard
                qualityCard
                soundCard
                afterCard
                performanceCard
                Button("Сбросить настройки") { store.reset() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2).padding(.bottom, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 34)
            .disabled(proc.running)
            .opacity(proc.running ? 0.6 : 1)
        }
        .scrollIndicators(.never)
        .background(Theme.sidebar)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            AppMark(size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("Fantastic Audio").font(Theme.title(19)).foregroundStyle(Theme.text)
                Text("Compressor").font(Theme.title(19)).foregroundStyle(Theme.accent)
            }
        }
        .padding(.bottom, 4)
    }

    // MARK: Format

    private var formatCard: some View {
        Card(title: "Формат", icon: "square.stack.3d.up") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(OutputFormat.allCases) { f in FormatChip(format: f, selected: store.s.format == f) { store.s.format = f } }
            }
        }
    }

    // MARK: Quality

    @ViewBuilder private var qualityCard: some View {
        Card(title: "Качество — \(store.s.format.title)", icon: "dial.medium") {
            switch store.s.format {
            case .opus: opusSettings
            case .mp3: mp3Settings
            case .aac: aacSettings
            case .vorbis: vorbisSettings
            case .flac:
                LabeledSlider(title: "Сжатие", value: s.flacLevel, range: 0...12) { "уровень \($0)" }
                caption("Выше — меньше файл, но медленнее. Звук идентичен.")
                depthPicker([.source, .b16, .b24])
            case .alac:
                caption("Apple Lossless — без потерь, совместим с Музыкой и iPhone.")
                depthPicker([.source, .b16, .b24])
            case .wav:
                caption("Несжатый PCM.")
                depthPicker([.b16, .b24, .f32])
            }
        }
    }

    private var opusSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 3) {
                ForEach(OpusPreset.all) { p in
                    OptionRow(title: "\(p.kbps) кбит/с", subtitle: p.quality,
                              badge: p.stereo ? "STEREO" : nil, trailing: perMinute(p.kbps),
                              selected: store.s.opusKbps == p.kbps) {
                        store.s.opusKbps = p.kbps
                        if p.stereo { store.s.channels = .stereo }
                        if p.kbps >= 48 && store.s.opusApplication == .voip { store.s.opusApplication = .audio }
                        if p.kbps <= 32 && store.s.opusApplication == .audio { store.s.opusApplication = .voip }
                    }
                }
            }
            LabeledSlider(title: "Точный битрейт", value: s.opusKbps, range: 6...256) { "\($0) кбит/с" }
            label("Тип контента")
            Segmented(options: OpusApplication.allCases, selection: s.opusApplication) { $0.title }
            label("Режим битрейта")
            Segmented(options: OpusVBR.allCases, selection: s.opusVBR) { $0.title }
            label("Длина кадра")
            Segmented(options: [10.0, 20.0, 40.0, 60.0], selection: s.opusFrameMs) { "\(Int($0)) мс" }
            caption("60 мс экономит битрейт на речи; 20 мс — стандарт для музыки.")
        }
    }

    private static let mp3Rates = [96, 128, 160, 192, 224, 256, 320]
    private static let mp3VBRApprox = [245, 225, 190, 175, 165, 130, 115, 100, 85, 65]

    private var mp3Settings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Segmented(options: MP3Mode.allCases, selection: s.mp3Mode) { $0 == .vbr ? "VBR (переменный)" : "CBR (постоянный)" }
            if store.s.mp3Mode == .vbr {
                LabeledSlider(title: "Качество", value: Binding(get: { 9 - store.s.mp3VBR }, set: { store.s.mp3VBR = 9 - $0 }),
                              range: 0...9) { "V\(9 - $0) · ≈\(Self.mp3VBRApprox[9 - $0]) кбит/с" }
                caption("V0 — максимальное, V2 — прозрачное для большинства, V5 — компактное.")
            } else {
                indexSlider("Битрейт", Self.mp3Rates, s.mp3Kbps)
            }
        }
    }

    private static let aacRates = [48, 64, 96, 128, 160, 192, 256, 320]

    private var aacSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            indexSlider("Битрейт", Self.aacRates, s.aacKbps)
            caption(Tools.encoders.contains("aac_at")
                    ? "Кодер Apple AudioToolbox — лучшее качество AAC."
                    : "Встроенный кодер ffmpeg. 128–192 кбит/с — хорошее качество.")
        }
    }

    private static let vorbisApprox = [64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 500]

    private var vorbisSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledSlider(title: "Качество", value: s.vorbisQuality, range: 0...10) { "q\($0) · ≈\(Self.vorbisApprox[$0]) кбит/с" }
        }
    }

    private func depthPicker(_ options: [BitDepth]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            label("Разрядность")
            Segmented(options: options, selection: Binding(
                get: { options.contains(store.s.bitDepth) ? store.s.bitDepth : (store.s.bitDepth == .f32 ? .b24 : .b16) },
                set: { store.s.bitDepth = $0 })) { $0 == .source ? "Исходная" : $0.title }
        }
    }

    // MARK: Sound

    private static let rates = [0, 8000, 16000, 22050, 24000, 32000, 44100, 48000, 88200, 96000]

    private var soundCard: some View {
        Card(title: "Звук", icon: "speaker.wave.2") {
            label("Каналы")
            Segmented(options: ChannelMode.allCases, selection: s.channels) { $0 == .source ? "Исходные" : $0.title }
            if store.s.channels == .stereo {
                ThemedToggle(title: "Моно-файлы оставлять моно",
                             subtitle: monoHint, isOn: s.monoHalfBitrate)
            }
            HStack {
                label("Частота дискретизации")
                Spacer()
                if store.s.format == .opus {
                    Text("48 кГц (Opus)").font(.system(size: 12)).foregroundStyle(Theme.secondary)
                } else {
                    Picker("", selection: s.sampleRate) {
                        ForEach(Self.rates, id: \.self) { r in
                            Text(r == 0 ? "Исходная" : String(format: "%g кГц", Double(r) / 1000)).tag(r)
                        }
                    }
                    .labelsHidden().fixedSize().controlSize(.small)
                }
            }
        }
    }

    private var monoHint: String {
        switch store.s.format {
        case .opus: return "Битрейт делится пополам: \(store.s.opusKbps) → \(max(6, store.s.opusKbps / 2)) кбит/с"
        case .aac: return "Битрейт делится пополам: \(store.s.aacKbps) → \(max(32, store.s.aacKbps / 2)) кбит/с"
        case .mp3 where store.s.mp3Mode == .cbr:
            return "Битрейт делится пополам: \(store.s.mp3Kbps) → \(max(32, store.s.mp3Kbps / 2)) кбит/с"
        default: return "Без искусственного второго канала"
        }
    }

    // MARK: After

    private var afterCard: some View {
        Card(title: "После конвертации", icon: "arrow.triangle.2.circlepath") {
            VStack(spacing: 3) {
                ForEach(AfterAction.allCases) { a in
                    OptionRow(title: a.title, subtitle: a.subtitle, selected: store.s.after == a) { store.s.after = a }
                }
            }
            Divider().overlay(Theme.border).padding(.vertical, 2)
            if store.s.after.replaces {
                ThemedToggle(title: "Заменять, только если файл стал меньше", isOn: s.onlyIfSmaller)
            }
            ThemedToggle(title: "Пропускать файлы уже в формате \(store.s.format.title)", isOn: s.skipSameFormat)
            ThemedToggle(title: "Сохранять теги и обложку", isOn: s.keepMetadata)
            Divider().overlay(Theme.border).padding(.vertical, 2)
            ThemedToggle(title: "Включать видеофайлы", subtitle: "MP4, MOV, MKV, AVI, WebM… — из них извлекается звук. "
                         + "Если выключено, видео в папках не ищутся.", isOn: s.includeVideo)
            if store.s.includeVideo && store.s.after.replaces {
                ThemedToggle(title: "Удалять и исходные видео",
                             subtitle: "Выключено — видео остаются, аудио сохраняется рядом", isOn: s.replaceVideo)
            }
        }
    }

    // MARK: Performance

    private var performanceCard: some View {
        Card(title: "Производительность", icon: "cpu") {
            LabeledSlider(title: "Одновременно файлов", value: s.threads, range: 1...max(2, Settings.maxThreads)) {
                $0 == 1 ? "1 поток" : "\($0) потоков"
            }
            caption("Ядер процессора: \(Settings.maxThreads). Каждый файл кодируется в своём потоке.")
            ThemedToggle(title: "Начинать сразу после добавления", isOn: s.autoStart)
        }
    }

    // MARK: Helpers

    private func indexSlider(_ title: String, _ values: [Int], _ v: Binding<Int>) -> some View {
        let idx = Binding<Int>(
            get: { values.enumerated().min { abs($0.element - v.wrappedValue) < abs($1.element - v.wrappedValue) }?.offset ?? 0 },
            set: { v.wrappedValue = values[$0] })
        return VStack(alignment: .leading, spacing: 4) {
            LabeledSlider(title: title, value: idx, range: 0...(values.count - 1)) { "\(values[$0]) кбит/с" }
            caption("≈ \(perMinute(v.wrappedValue)) на минуту звука")
        }
    }

    private func perMinute(_ kbps: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(kbps) * 1000 / 8 * 60, countStyle: .file) + "/мин"
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.secondary)
    }

    private func caption(_ t: String) -> some View {
        Text(t).font(.system(size: 11)).foregroundStyle(Theme.tertiary).fixedSize(horizontal: false, vertical: true)
    }
}

struct FormatChip: View {
    let format: OutputFormat
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(format.title).font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(selected ? Theme.accent : Theme.text)
                    if format.isLossless {
                        Image(systemName: "checkmark.seal").font(.system(size: 9.5)).foregroundStyle(Theme.tertiary)
                    }
                }
                Text(format.subtitle).font(.system(size: 10.5)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(selected ? Theme.accentSoft.opacity(0.6) : (hover ? Theme.cardHover : Theme.background)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(selected ? Theme.accent : Theme.border, lineWidth: selected ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
