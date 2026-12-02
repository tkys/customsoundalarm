#if DEBUG
import SwiftUI
@preconcurrency import AVFoundation

/// 爆音の聞き比べ（#295 の試作）。DEBUG のみ・ストアには出さない。
struct LoudComparePrototypeView: View {
    @State private var sounds: [AlarmSound] = SoundStore.shared.sounds
    @State private var selectedSoundID: UUID?
    @State private var clipMode: LoudCompareClipMode = .limiter
    @State private var compareSet: LoudCompareSet?
    @State private var isBuilding = false
    @State private var errorText: String?
    @State private var player = LoudComparePlayer()
    @State private var testRingStatus: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedSound: AlarmSound? {
        sounds.first { $0.id == selectedSoundID }
    }

    private var selectedTrack: LoudCompareTrack? {
        compareSet?.tracks.first { $0.kind == player.selected }
    }

    var body: some View {
        Form {
            Section("音を選ぶ") {
                Picker("音", selection: $selectedSoundID) {
                    Text("選んでください").tag(UUID?.none)
                    ForEach(sounds) { sound in
                        Text(sound.name).tag(Optional(sound.id))
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("loudCompare.soundPicker")

                Picker("割れ方", selection: $clipMode) {
                    ForEach(LoudCompareClipMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("loudCompare.clipMode")
            }

            Section("5つの音") {
                if isBuilding {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("作っています…")
                            .foregroundStyle(.secondary)
                    }
                } else if let compareSet {
                    ForEach(compareSet.tracks) { track in
                        trackRow(track, standardLufs: compareSet.standardLufs)
                    }
                    Text("LUFS ／ ピーク dBFS ／ 標準（案）との差 LU ／ 平均低減 dB")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else if let errorText {
                    Text(errorText)
                        .foregroundStyle(.red)
                        .font(.footnote)
                } else {
                    Text("音を選ぶと5つ作ります。")
                        .foregroundStyle(.secondary)
                }
            }

            Section("聞きながら切り替え") {
                HStack(spacing: 12) {
                    Button {
                        player.togglePlay()
                    } label: {
                        Image(systemName: player.isPlaying ? "stop.fill" : "play.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.actionText.opacity(0.14)))
                            .foregroundStyle(Color.actionText)
                    }
                    .buttonStyle(.plain)
                    .disabled(compareSet == nil)
                    .accessibilityIdentifier("loudCompare.play")

                    VStack(alignment: .leading, spacing: 4) {
                        Text(player.isPlaying ? "再生中" : "停止中")
                            .font(.subheadline)
                        Text(String(format: "%.1f dBFS", player.levelDb))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }

                meter
                    .accessibilityIdentifier("loudCompare.meter")

                Text("薄い線: 標準（案）の大きさ")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Section("試しに鳴らす") {
                Button {
                    ringSelectedTrack()
                } label: {
                    Label("この音で試しに鳴らす", systemImage: "alarm")
                }
                .disabled(selectedTrack == nil)
                .accessibilityIdentifier("loudCompare.testRing")

                Text(
                    testRingStatus
                        ?? "AlarmKit の大きさは「着信音と通知音」の音量で決まります。"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("爆音の聞き比べ")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            player.reduceMotion = reduceMotion
            if selectedSoundID == nil {
                selectedSoundID = sounds.first?.id
            }
        }
        .onChange(of: reduceMotion) { _, value in
            player.reduceMotion = value
        }
        .onChange(of: selectedSoundID) { _, _ in rebuild() }
        .onChange(of: clipMode) { _, _ in regenerateLoudVariants() }
        .onDisappear {
            player.stop()
            LoudCompareGenerator.cleanUp()
        }
    }

    // MARK: - 行

    private func trackRow(
        _ track: LoudCompareTrack,
        standardLufs: Double?
    ) -> some View {
        Button {
            player.select(track.kind)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.kind.title)
                        .foregroundStyle(.primary)
                    Text(details(track, standardLufs: standardLufs))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                if player.selected == track.kind {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Brand.orange)
                        .fontWeight(.semibold)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("loudCompare.track.\(track.kind.rawValue)")
    }

    /// 1行にまとめる。単位はセクションの下に書く。
    private func details(
        _ track: LoudCompareTrack,
        standardLufs: Double?
    ) -> String {
        let lufs = track.lufs.map { String(format: "%.1f", $0) } ?? "—"
        let peak = track.peakDb.map { String(format: "%.1f", $0) } ?? "—"
        let diff: String
        if let lufs = track.lufs, let standardLufs {
            diff = String(format: "%+.1f", lufs - standardLufs)
        } else {
            diff = "—"
        }
        let reduction = track.averageReductionDb.map {
            String(format: "%.1f", $0)
        } ?? "—"
        return "\(lufs) / \(peak) / \(diff) / \(reduction)"
    }

    // MARK: - メーター

    private var meter: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.15))
                Capsule()
                    .fill(Brand.orange)
                    .frame(
                        width: max(2, width * LoudCompareMath.meterFraction(
                            db: player.levelDb
                        ))
                    )
                Rectangle()
                    .fill(Color.secondary.opacity(0.55))
                    .frame(width: 1.5)
                    .offset(
                        x: width * LoudCompareMath.meterFraction(
                            db: player.standardReferenceDb
                        )
                    )
            }
        }
        .frame(height: 12)
    }

    // MARK: - Actions

    private func rebuild() {
        guard let sound = selectedSound else {
            compareSet = nil
            return
        }
        isBuilding = true
        errorText = nil
        player.stop()
        let mode = clipMode
        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try LoudCompareGenerator.make(sound: sound, mode: mode)
                }.value
                compareSet = result
                player.load(result)
                isBuilding = false
            } catch {
                isBuilding = false
                compareSet = nil
                errorText = (error as? LoudCompareError)?.rawValue
                    ?? String(describing: error)
            }
        }
    }

    /// 割れ方の切り替えでは、爆音・超爆音の2つだけを作り直す（#295）。
    private func regenerateLoudVariants() {
        guard let set = compareSet,
              let standard = set.tracks.first(where: { $0.kind == .standard })
        else { return }
        isBuilding = true
        errorText = nil
        player.stop()
        let mode = clipMode
        Task {
            do {
                let updated = try await Task.detached(priority: .userInitiated) {
                    try LoudCompareGenerator.regenerateLoud(
                        standardURL: standard.url,
                        mode: mode
                    )
                }.value
                var tracks = set.tracks.filter {
                    $0.kind != .loud && $0.kind != .superLoud
                }
                tracks.append(contentsOf: updated)
                let merged = LoudCompareSet(
                    tracks: tracks.sorted { lhs, rhs in
                        order(of: lhs.kind) < order(of: rhs.kind)
                    },
                    standardLufs: set.standardLufs,
                    standardRmsDb: set.standardRmsDb
                )
                compareSet = merged
                player.load(merged)
                isBuilding = false
            } catch {
                isBuilding = false
                errorText = (error as? LoudCompareError)?.rawValue
                    ?? String(describing: error)
            }
        }
    }

    private func order(of kind: LoudCompareTrack.Kind) -> Int {
        switch kind {
        case .current: 0
        case .currentBackup: 1
        case .standard: 2
        case .loud: 3
        case .superLoud: 4
        }
    }

    private func ringSelectedTrack() {
        guard let track = selectedTrack else { return }
        testRingStatus = "登録しています…"
        Task {
            let result = await AlarmScheduler.shared.scheduleTestRing(
                soundFileName: track.fileName,
                kind: .own
            )
            switch result {
            case .scheduled:
                testRingStatus = "登録しました。1秒後に鳴ります。"
            case .failed(let reason):
                if reason == .simulator {
                    testRingStatus = "シミュレーターでは鳴りません。実機で確かめてください。"
                } else {
                    testRingStatus = "鳴らせませんでした（\(String(describing: reason))）"
                }
            }
        }
    }
}

// MARK: - Player

/// 5つの音を同時に再生し、聞こえる1つだけ音量を上げる（#295 の試作）。
@MainActor
@Observable
final class LoudComparePlayer {
    private let engine = AVAudioEngine()
    private var nodes: [LoudCompareTrack.Kind: AVAudioPlayerNode] = [:]
    private var tracks: [LoudCompareTrack.Kind: LoudCompareTrack] = [:]
    private var buffers: [LoudCompareTrack.Kind: AVAudioPCMBuffer] = [:]
    private var rampTask: Task<Void, Never>?
    private var meterTask: Task<Void, Never>?
    private var startedAt: ContinuousClock.Instant?
    private var lastLevelUpdate = Date.distantPast

    private(set) var isPlaying = false
    private(set) var selected: LoudCompareTrack.Kind = .standard
    private(set) var levelDb: Double = -60
    private(set) var standardReferenceDb: Double = -20
    var reduceMotion = false

    /// 作った5つを読み込む（再生は止める）。
    func load(_ set: LoudCompareSet) {
        stop()
        tracks = Dictionary(uniqueKeysWithValues: set.tracks.map { ($0.kind, $0) })
        buffers = [:]
        standardReferenceDb = set.standardRmsDb
        if tracks[selected] == nil {
            selected = set.tracks.first?.kind ?? .standard
        }
    }

    func togglePlay() {
        if isPlaying {
            stop()
        } else {
            play()
        }
    }

    private func play() {
        guard !tracks.isEmpty else { return }
        rebuildGraph()
        guard !nodes.isEmpty else { return }
        // 消音スイッチがオンでも鳴らす（#295）
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            return
        }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            return
        }
        // 5つを同じ時刻に始める
        let start = AVAudioTime(hostTime: mach_absolute_time() + 150_000_000)
        for (kind, node) in nodes {
            node.volume = kind == selected ? 1 : 0
            node.play(at: start)
        }
        isPlaying = true
        startedAt = .now
        startMeter()
    }

    func stop() {
        rampTask?.cancel()
        rampTask = nil
        isPlaying = false
        for node in nodes.values {
            node.stop()
        }
        engine.stop()
        meterTask?.cancel()
        meterTask = nil
        startedAt = nil
        lastLevelUpdate = .distantPast
        levelDb = -60
    }

    /// 再生中でも止めずに、聞こえる音だけを20msで入れ替える。
    func select(_ kind: LoudCompareTrack.Kind) {
        guard kind != selected else { return }
        let previous = selected
        selected = kind
        guard isPlaying, nodes[kind] != nil, nodes[previous] != nil else { return }
        rampTask?.cancel()
        rampTask = Task { @MainActor in
            let steps = 10
            for step in 1...steps {
                guard !Task.isCancelled else { return }
                let progress = Float(step) / Float(steps)
                self.nodes[previous]?.volume = 1 - progress
                self.nodes[kind]?.volume = progress
                try? await Task.sleep(for: .milliseconds(2))
            }
            self.nodes[previous]?.volume = 0
            self.nodes[kind]?.volume = 1
        }
    }

    // MARK: - Graph

    private func rebuildGraph() {
        stop()
        for node in nodes.values {
            engine.detach(node)
        }
        nodes = [:]
        for (kind, track) in tracks {
            guard let file = try? AVAudioFile(forReading: track.url) else { continue }
            // 60秒までを読み、その区間を繰り返す
            let maxFrames = AVAudioFrameCount(min(
                file.length,
                AVAudioFramePosition(file.processingFormat.sampleRate * 60)
            ))
            guard maxFrames > 0,
                  let buffer = AVAudioPCMBuffer(
                    pcmFormat: file.processingFormat,
                    frameCapacity: maxFrames
                  ) else { continue }
            try? file.read(into: buffer)
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(
                node,
                to: engine.mainMixerNode,
                format: buffer.format
            )
            node.scheduleBuffer(buffer, at: nil, options: .loops)
            node.volume = kind == selected ? 1 : 0
            nodes[kind] = node
            buffers[kind] = buffer
        }
    }

    // MARK: - Meter

    /// 30fps で、選んでいる音の今の位置の RMS を測る（#295）。
    /// 出力のタップはリアルタイムスレッドの隔離で落ちやすかったため、
    /// 読み込んだバッファの再生位置から計算する。
    private func startMeter() {
        meterTask?.cancel()
        meterTask = Task { @MainActor in
            while !Task.isCancelled {
                updateMeterFromBuffer()
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func updateMeterFromBuffer() {
        guard isPlaying, let startedAt, let buffer = buffers[selected] else {
            return
        }
        let duration = startedAt.duration(to: .now)
        let seconds = Double(duration.components.seconds)
            + Double(duration.components.attoseconds) / 1_000_000_000_000_000_000
        let sampleRate = buffer.format.sampleRate
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0, sampleRate > 0, let channel = buffer.floatChannelData?[0] else {
            return
        }
        let position = Int(seconds * sampleRate) % frameCount
        let window = min(Int(sampleRate * 0.05), frameCount)
        var sum = 0.0
        for offset in 0..<window {
            let value = Double(channel[(position + offset) % frameCount])
            sum += value * value
        }
        let rms = sqrt(sum / Double(window))
        let db = rms > 0 ? 20 * log10(rms) : -120
        applyLevel(db)
    }

    private func applyLevel(_ db: Double) {
        let now = Date()
        guard now.timeIntervalSince(lastLevelUpdate) >= 1.0 / 30.0 else { return }
        lastLevelUpdate = now
        let clamped = max(min(db, 0), -60)
        if reduceMotion {
            levelDb = clamped
        } else if clamped > levelDb {
            // 上がるときは速く
            levelDb = clamped
        } else {
            // 下がるときはゆっくり
            levelDb = levelDb * 0.8 + clamped * 0.2
        }
    }
}
#endif
