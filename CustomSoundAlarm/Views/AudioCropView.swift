import SwiftUI
import AVFoundation

/// 音声ファイル取り込みの保留状態（temp コピー済み・#77）
struct PendingAudioImport: Identifiable {
    let id = UUID()
    /// security scope を解放済みの一時コピー
    let url: URL
    let name: String
    /// 計測用の取り込み経路（ミュージックライブラリは .musicLibrary・#245）
    var source: SoundImportSource = .audio
}

/// 音声ファイル用の波形クロップ画面（#77）。
/// 動画と同じ波形UIを通す。ただし**クロップは強制しない**:
/// 「全体を取り込む」で従来通りファイル全体を取り込める
/// （1分超の音源をそのまま使う需要が実在するため）。
struct AudioCropView: View {
    let source: PendingAudioImport
    @Binding var selectedSound: AlarmSound?
    /// 計測用の取り込み経路（共有シートは .share・#222）
    var customSoundSource: SoundImportSource = .audio
    /// 共有経路の種類（#222）
    var shareMedia: ShareImportMedia?
    /// 保存できたとき（共有シートの staging を消す・#222）
    var onSaved: (() -> Void)?
    /// ユーザーが × で閉じたとき（共有シートの staging を消す・#222）
    var onUserClosed: (() -> Void)?
    /// 破棄したときに元ファイルを消すか。共有シートの staging は残す（#222）
    var deletesSourceOnDiscard = true
    @Binding var volumeBoostedFileName: String?
    @Environment(\.dismiss) private var dismiss
    @State private var soundStore = SoundStore.shared

    @State private var duration: Double = 0
    @State private var startTime: Double = 0
    @State private var endTime: Double = 0
    @State private var soundName = ""
    @State private var isProcessing = false
    @State private var errorMessage: String?
    @State private var silentLevel: SilentSoundLevel?
    @State private var silentCoversWholeFile = false
    @State private var pendingSilentSave: PendingCropSave?

    private struct PendingCropSave {
        let result: ConversionResult
        let thumbnailFileName: String?
        let processingMsBucket: String
    }

    /// 編集内容の破棄確認（#82-2: 閉じる操作で黙って消えないようにする）
    @State private var showingDiscardConfirm = false

    // プレビュー再生
    @State private var previewer = TrimPreviewer()

    /// 画面の空きを拡大波形に回すぶんの高さ（#357）
    @State private var zoomExtraHeight: CGFloat = 0
    @State private var zoomFillViewportHeight: CGFloat = 0
    @State private var zoomFillContentHeight: CGFloat = 0
    /// 最初の測定では動きを付けない（#357）
    @State private var didMeasureZoomFill = false

    var body: some View {
        VStack(spacing: 0) {
            // 波形エリア（画面幅いっぱい・#80-1）。フォームの体裁を使わない
            ScrollView {
                VStack(spacing: 14) {
                    if duration > 0 {
                        WaveformCropView(
                            startTime: $startTime,
                            endTime: $endTime,
                            audioURL: source.url,
                            duration: duration,
                            maxRange: max(duration, 1),  // 音声は無上限（v1.5.0）
                            previewer: previewer,
                            playURL: source.url,
                            zoomExtraHeight: zoomExtraHeight
                        )
                    } else {
                        WaveformPlaceholder(color: Brand.orange)
                            .frame(maxWidth: .infinity)
                            .frame(height: 120)
                            .padding(.horizontal, 20)
                            .accessibilityElement()
                            .accessibilityLabel(Text("waveform_loading"))
                            .accessibilityHidden(false)
                    }

                    // 再生 / 停止と長さ（選択範囲をくり返し鳴らす・#303 / #357）
                    CropPlaybackRow(
                        isPlaying: previewer.isPlaying,
                        isEnabled: duration > 0,
                        length: endTime - startTime,
                        previewAccessibilityIdentifier: "audioCrop.preview"
                    ) {
                        if previewer.isPlaying {
                            previewer.stop()
                        } else {
                            let range = currentTrimRange
                            previewer.play(
                                url: source.url,
                                range: range,
                                from: previewer.resumeTime(in: range)
                            )
                        }
                    }

                    // 変換後サイズの見積りと警告（#79-8）
                    sizeEstimateRow
                        .padding(.horizontal, 20)
                }
                .padding(.top, 8)
                .padding(.bottom, 12)
                // 中身の高さ（足した高さを含む・#357）
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    zoomFillContentHeight = height
                    updateZoomFill()
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            // ScrollView の見えている高さ（#357）
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                zoomFillViewportHeight = height
                updateZoomFill()
            }

            Spacer(minLength: 0)

            // 下部: 名前入力 + アクション
            VStack(spacing: 10) {
                if let silentLevel {
                    SilentSoundNoticeView(
                        level: silentLevel,
                        isWholeFileSilent: silentCoversWholeFile,
                        onReselect: { handleSilentAction(.reselect) },
                        onOtherSound: { handleSilentAction(.otherSound) },
                        onUseAnyway: { handleSilentAction(.useAnyway) }
                    )
                } else {
                    nameAndSaveControls
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .background(Color.warmListBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            AdSlot(slot: .bannerImport)
        }
        .navigationTitle(String(localized: "add_from_audio"))
        .navigationBarTitleDisplayMode(.inline)
        // 閉じるボタン（#82-2: 誤クローズ防止の代替出口。編集中は破棄を確認する）
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    if duration > 0 {
                        showingDiscardConfirm = true
                    } else {
                        onUserClosed?()
                        dismiss()
                    }
                } label: {
                    Image(systemName: "xmark")
                }
                .accessibilityLabel(String(localized: "close"))
                .accessibilityIdentifier("audioCrop.close")
            }
        }
        // 編集内容の破棄確認（#82-2）
        .confirmationDialog(
            String(localized: "discard_edits_title"),
            isPresented: $showingDiscardConfirm,
            titleVisibility: .visible
        ) {
            Button(String(localized: "discard"), role: .destructive) {
                previewer.stop()
                onUserClosed?()
                // 通常の一時コピーは破棄。共有の staging は onUserClosed 側で消す（#222）
                if deletesSourceOnDiscard {
                    try? FileManager.default.removeItem(at: source.url)
                }
                dismiss()
            }
            Button("cancel", role: .cancel) {}
        } message: {
            Text("discard_edits_message")
        }
        .task {
            await loadDuration()
        }
        .onDisappear {
            previewer.stop()
            // 無音の知らせを出したまま閉じたときの取りこぼしを消す（#256）
            deletePendingFile()
            // 一時コピー（ファイルから・ミュージックから）は画面を閉じたら必ず消す（#245 レビュー）
            if deletesSourceOnDiscard {
                try? FileManager.default.removeItem(at: source.url)
            }
        }
    }

    // MARK: - State

    /// 画面の空きを拡大波形に回す（#357）。
    /// 中身の高さには足した分が含まれるので、引いて自然な高さに戻してから計算する。
    private func updateZoomFill() {
        guard duration > 0, zoomFillViewportHeight > 0, zoomFillContentHeight > 0 else { return }
        let target = CropZoomFill.extraHeight(
            viewportHeight: zoomFillViewportHeight,
            contentHeight: zoomFillContentHeight,
            currentExtraHeight: zoomExtraHeight
        )
        if !didMeasureZoomFill {
            // 最初の表示では動かさない（#357）
            didMeasureZoomFill = true
            if abs(target - zoomExtraHeight) >= 0.5 {
                zoomExtraHeight = target
            }
            return
        }
        guard abs(target - zoomExtraHeight) >= 0.5 else { return }
        withAnimation(.smooth) {
            zoomExtraHeight = target
        }
    }

    private var canSave: Bool {
        duration > 0 && endTime > startTime
            && NameInputLogic.canUse(soundName)
    }

    /// 波形UIの選択範囲（再生のくり返しにも使う・#303）
    private var currentTrimRange: TrimRange {
        TrimRange(
            start: startTime,
            end: endTime,
            duration: duration,
            maxRange: max(duration, 1)
        )
    }

    /// 変換後のサイズ見積り。音声は尺無制限のため生成前に見せる（#79-8）
    @ViewBuilder
    private var sizeEstimateRow: some View {
        let selectionSeconds = endTime - startTime
        if AudioSizeEstimate.shouldShowWarning(seconds: selectionSeconds) {
            let size = AudioSizeEstimate.formattedSize(
                bytes: AudioSizeEstimate.estimatedFileSize(seconds: selectionSeconds)
            )
            Text(String(format: String(localized: "size_warning"), size))
                .font(.footnote)
                .foregroundStyle(Color.actionText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    private func loadDuration() async {
        let asset = AVURLAsset(url: source.url)
        guard let cmDuration = try? await asset.load(.duration) else {
            errorMessage = String(localized: "file_load_failed")
            return
        }
        let seconds = CMTimeGetSeconds(cmDuration)
        guard seconds.isFinite, seconds > 0 else {
            errorMessage = String(localized: "file_load_failed")
            return
        }
        duration = seconds
        // 初期選択は全範囲（音声は上限なし）
        startTime = 0
        endTime = seconds
        #if DEBUG
        // ストアのスクショ用: -uitestCropStart / -uitestCropEnd（秒）で選択範囲を決める。
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "uitestCropStart") != nil,
           defaults.object(forKey: "uitestCropEnd") != nil {
            startTime = min(max(0, defaults.double(forKey: "uitestCropStart")), seconds)
            endTime = min(max(startTime, defaults.double(forKey: "uitestCropEnd")), seconds)
        }
        #endif
        if soundName.isEmpty {
            // 共有の表示名も取り込み時に整える（#239）
            soundName = SoundNameFormatter.sanitizedFileName(source.name)
        }
    }

    // MARK: - Save

    private func save(start: Double, end: Double) {
        isProcessing = true
        errorMessage = nil
        previewer.stop()
        let processingStartedAt = Date()

        Task {
            defer { isProcessing = false }

            do {
                let result = try await AudioConverter.shared.convertToCAF(
                    from: source.url,
                    outputName: UUID().uuidString,
                    startTime: start > 0 ? start : nil,
                    endTime: end < duration ? end : nil
                )
                let fileName = result.fileName

                // サムネイル: 埋め込みアートワーク（ID3 / MP4 メタデータ・#86）。
                // 無い素の音声は nil（波形の代替表示にフォールバック）
                let thumbnailFileName = await SoundThumbnailStore.shared
                    .artwork(from: source.url)
                    .flatMap { SoundThumbnailStore.shared.save($0) }
                let processingMsBucket = AnalyticsBuckets.processingMillisecondsBucket(
                    milliseconds: Int(Date().timeIntervalSince(processingStartedAt) * 1000)
                )

                let level = SilentSoundLogic.judge(
                    lufsBefore: result.lufsBefore,
                    peakDb: result.peakDb,
                    gainDb: result.gainDb
                )
                if level != .ok {
                    // 元ファイル全体が無音なら、範囲を選び直しても無音（#256 レビュー）。
                    let fullURL = source.url
                    let wholeFileSilent = await Task.detached {
                        let buffer = AudioSampleLoader.loadMono44k(fileURL: fullURL)
                        return SilentSoundLogic.isWholeFileSilent(
                            measurement: buffer.flatMap { LoudnessMeter.measure(buffer: $0) },
                            isReadable: buffer != nil
                        )
                    }.value
                    pendingSilentSave = PendingCropSave(
                        result: result,
                        thumbnailFileName: thumbnailFileName,
                        processingMsBucket: processingMsBucket
                    )
                    silentCoversWholeFile = wholeFileSilent
                    silentLevel = level
                    return
                }

                try await completeSave(
                    result,
                    thumbnailFileName: thumbnailFileName,
                    processingMsBucket: processingMsBucket
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func completeSave(
        _ result: ConversionResult,
        thumbnailFileName: String?,
        processingMsBucket: String
    ) async throws {
        let fileName = result.fileName
        let candidates = thumbnailFileName.map { [$0] } ?? []
        let sound = AlarmSound(
            name: NameInputLogic.trimmed(soundName),
            fileName: fileName,
            thumbnailFileName: thumbnailFileName,
            thumbnailCandidateFileNames: candidates,
            importKind: source.source == .musicLibrary ? "music" : "audio",
            lufsAtImport: result.lufsBefore,
            gainDbAtImport: result.gainDb
        )
        let saved = soundStore.add(sound)
        selectedSound = saved
        let showsVolumeNotice = LoudnessNormalizer.shouldShowVolumeNotice(
            gainDb: result.gainDb
        )
        if showsVolumeNotice {
            volumeBoostedFileName = fileName
        }

        onSaved?()
        SoundKindAnalysisService.shared.analyzeNewImport(
            soundID: sound.id,
            analytics: SoundImportAnalytics(
                source: customSoundSource,
                peakDbBucket: LoudnessNormalizer.peakDbBucket(forPeakDb: result.peakDb),
                gainDbBucket: LoudnessNormalizer.gainDbBucket(forGainDb: result.gainDb),
                lufsBucket: LoudnessMeter.bucket(forLufs: result.lufsBefore),
                shareMedia: shareMedia,
                volumeNoticeShown: showsVolumeNotice,
                processingMsBucket: processingMsBucket
            )
        )
        await AdPresenter.presentInterstitialIfAllowed(after: .importSaved)

        // 一時コピーを破棄して閉じる（共有の staging は残す・#222）
        if deletesSourceOnDiscard {
            try? FileManager.default.removeItem(at: source.url)
        }
        dismiss()
    }

    /// 無音の知らせから選んだ行動（#256）。
    private func handleSilentAction(_ action: SilentSoundAction) {
        guard let level = silentLevel else { return }
        AnalyticsService.shared.capture(.silentSoundBlocked(
            level: level,
            source: customSoundSource,
            action: action
        ))

        switch action {
        case .reselect:
            deletePendingFile()
            pendingSilentSave = nil
            silentLevel = nil
            silentCoversWholeFile = false
        case .otherSound:
            deletePendingFile()
            pendingSilentSave = nil
            silentLevel = nil
            silentCoversWholeFile = false
            onUserClosed?()
            dismiss()
        case .useAnyway:
            guard let pending = pendingSilentSave else { return }
            pendingSilentSave = nil
            silentLevel = nil
            silentCoversWholeFile = false
            Task {
                try? await completeSave(
                    pending.result,
                    thumbnailFileName: pending.thumbnailFileName,
                    processingMsBucket: pending.processingMsBucket
                )
            }
        case .fixedExisting:
            break
        }
    }

    private func deletePendingFile() {
        guard let fileName = pendingSilentSave?.result.fileName else { return }
        try? AudioConverter.shared.deleteSound(fileName: fileName)
    }

    /// 名前入力と保存ボタン。無音の知らせが出ているあいだは隠す（#256）。
    @ViewBuilder
    private var nameAndSaveControls: some View {
        if let errorMessage {
            Text(errorMessage)
                .foregroundStyle(.red)
                .font(.caption)
        }

        HStack(spacing: 8) {
            Image(systemName: "waveform")
                .foregroundStyle(Brand.orange)
            TextField("sound_name_placeholder", text: $soundName)
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .accessibilityIdentifier("audioCrop.name")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.warmCardBackground)
        )

        // 主アクション: 目立つ pill ボタン（#80-7）
        Button {
            save(start: startTime, end: endTime)
        } label: {
            HStack(spacing: 8) {
                if isProcessing {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "waveform.badge.plus")
                }
                Text("crop_and_save")
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                Capsule().fill(
                    (isProcessing || !canSave)
                        ? AnyShapeStyle(Color.gray.opacity(0.4))
                        : AnyShapeStyle(Brand.saveButtonGradient)
                )
            )
            .foregroundStyle(.white)
        }
        .disabled(isProcessing || !canSave)
        .accessibilityIdentifier("audioCrop.cropAndSave")

        // 副アクション: 格下のテキストボタン（クロップを強制しない・#77/#80-7）
        Button {
            save(start: 0, end: duration)
        } label: {
            Label("import_whole_audio", systemImage: "tray.and.arrow.down")
                .font(.footnote)
        }
        .buttonStyle(.borderless)
        .tint(Color.actionText)
        .disabled(isProcessing || !canSave)
    }
}
