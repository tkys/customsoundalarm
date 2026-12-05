import SwiftUI

/// 共有の受け取りカード（#393）。
///
/// 本体を開かず、この1枚で鳴らす範囲と時刻を決める。
/// 完了したら自動で閉じ、元のアプリに戻る。
struct ShareCardView: View {
    @State var session: ShareCardSession
    let onClose: () -> Void
    let openApp: (@escaping (Bool) -> Void) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow = false
    @State private var isClosing = false
    @State private var openFailed = false
    @State private var didClose = false
    @State private var closeTask: Task<Void, Never>?
    @State private var cardFrame: CGRect = .zero

    private let weekdayButtons: [(id: Int, short: String, full: String)] = [
        (2, "day_mon", "every_monday"),
        (3, "day_tue", "every_tuesday"),
        (4, "day_wed", "every_wednesday"),
        (5, "day_thu", "every_thursday"),
        (6, "day_fri", "every_friday"),
        (7, "day_sat", "every_saturday"),
        (1, "day_sun", "every_sunday")
    ]

    var body: some View {
        ZStack {
            ShareCardStyle.dim
                .ignoresSafeArea()
                .gesture(dismissGesture)

            ScrollView(.vertical, showsIndicators: false) {
                card
                    .frame(maxWidth: 380)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 24)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named("shareCardSpace"))
                    } action: { frame in
                        cardFrame = frame
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center)
            .simultaneousGesture(outsideDismissGesture)
        }
        .coordinateSpace(name: "shareCardSpace")
        .opacity(isClosing ? 0 : 1)
        .scaleEffect(isClosing ? 0.98 : 1)
        .animation(.easeInOut(duration: 0.35), value: isClosing)
        .task {
            await session.load()
        }
        .onDisappear {
            closeTask?.cancel()
            session.cleanUp()
        }
        .accessibilityIdentifier("shareCard.root")
    }

    private var card: some View {
        VStack(spacing: 18) {
            header
            HStack(spacing: 10) {
                Button {
                    session.togglePlay()
                } label: {
                    Image(systemName: session.player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(ShareCardStyle.actionFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(
                    session.player.isPlaying ? "share_card_pause" : "share_card_play"
                ))
                .accessibilityIdentifier("shareCard.play")

                ShareCardWaveformStrip(session: session, glow: glow)
            }
            timeArea
            primaryButton
            secondaryButtons

            if session.detailsOpen {
                details
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(ShareCardStyle.cardBackground)
                .shadow(color: .black.opacity(0.16), radius: 20, y: 10)
        )
        .animation(
            reduceMotion ? nil : RowSpotlightTiming.revealHeightAnimation,
            value: session.detailsOpen
        )
    }

    private var header: some View {
        HStack(spacing: 12) {
            Group {
                if let image = session.thumbnailFileName.flatMap({
                    SoundThumbnailStore.shared.image(fileName: $0)
                }) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "waveform")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(ShareCardStyle.accent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(ShareCardStyle.accent.opacity(0.12))
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(session.formattedName)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(session.rangeText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .gesture(dismissGesture)
        .accessibilityIdentifier("shareCard.header")
    }

    private var timeArea: some View {
        VStack(spacing: 4) {
            DatePicker(
                "",
                selection: $session.wakeTime,
                displayedComponents: .hourAndMinute
            )
            .datePickerStyle(.wheel)
            .labelsHidden()
            .frame(height: 150)
            .clipped()
            .accessibilityIdentifier("shareCard.time")

            if let dayText = session.dayText {
                Text(dayText)
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var primaryButton: some View {
        Button {
            primaryAction()
        } label: {
            ZStack {
                if session.phase == .saving {
                    HStack(spacing: 8) {
                        WaveformPlaceholder(barCount: 5, color: .white, isAnimating: !reduceMotion)
                            .frame(width: 24, height: 12)
                        Text(session.completion)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .accessibilityIdentifier("shareCard.completion")
                    }
                    .transition(.opacity)
                } else if session.phase == .created {
                    Text(session.completionText ?? session.completion)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .accessibilityIdentifier("shareCard.completion")
                        .transition(.opacity)
                } else if session.phase == .needsApp {
                    Text("share_card_done")
                } else if session.phase == .failed {
                    Text("share_card_retry")
                } else {
                    Text("share_card_create")
                }
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(ShareCardStyle.actionFill)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(session.phase == .loading || session.phase == .saving)
        .animation(RowSpotlightTiming.revealOpacityAnimation, value: session.phase)
        .accessibilityIdentifier("shareCard.create")
        .accessibilityValue(Text(session.phase == .created ? "created" : ""))
    }

    private var secondaryButtons: some View {
        HStack(spacing: 20) {
            Button {
                withAnimation(RowSpotlightTiming.revealHeightAnimation) {
                    session.setDetailsOpen(!session.detailsOpen)
                }
            } label: {
                Text(session.detailsOpen ? String(localized: "close") : String(localized: "share_card_details"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(ShareCardStyle.actionText)
            }
            .accessibilityIdentifier("shareCard.details")

            Spacer(minLength: 0)

            Button {
                dismiss(via: "later")
            } label: {
                Text("share_card_later")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.secondary)
            }
            .accessibilityIdentifier("shareCard.later")
        }
        .disabled(session.phase == .saving || session.phase == .created)
    }

    private var details: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                ForEach(weekdayButtons, id: \.id) { day in
                    let selected = session.weekdays.contains(day.id)
                    Button {
                        if selected {
                            session.weekdays.remove(day.id)
                        } else {
                            session.weekdays.insert(day.id)
                        }
                    } label: {
                        Text(LocalizedStringKey(day.short))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? .white : .primary)
                            .frame(width: 34, height: 34)
                            .background(
                                Circle()
                                    .fill(selected ? ShareCardStyle.actionFill : Color.clear)
                            )
                            .overlay {
                                Circle()
                                    .strokeBorder(
                                        selected ? Color.clear : Color.secondary.opacity(0.35),
                                        lineWidth: 1
                                    )
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(LocalizedStringKey(day.full)))
                    .accessibilityIdentifier("shareCard.weekday.\(day.id)")
                }
            }

            if !session.repeatSummary.isEmpty {
                Text(session.repeatSummary)
                    .font(.footnote)
                    .foregroundStyle(Color.secondary)
                    .accessibilityIdentifier("shareCard.repeatSummary")
            }

            Toggle("snooze", isOn: $session.snoozeEnabled)
                .tint(ShareCardStyle.accent)
                .accessibilityIdentifier("shareCard.snooze")

            Button {
                handOffToApp()
            } label: {
                Text("share_card_open_app")
                    .font(.footnote)
                    .foregroundStyle(Color.secondary)
            }
            .buttonStyle(.plain)
            .disabled(session.phase == .saving || session.phase == .created)
            .accessibilityIdentifier("shareCard.openApp")
        }
    }

    /// カードの外（暗い部分）から始めた下スワイプだけを拾う（#410）。
    private var outsideDismissGesture: some Gesture {
        DragGesture(minimumDistance: 30, coordinateSpace: .named("shareCardSpace"))
            .onEnded { value in
                guard !cardFrame.contains(value.startLocation) else { return }
                guard value.translation.height > 80,
                      abs(value.translation.height) > abs(value.translation.width),
                      session.phase != .saving,
                      session.phase != .created else { return }
                dismiss(via: "swipe")
            }
    }

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                guard value.translation.height > 80,
                      abs(value.translation.height) > abs(value.translation.width),
                      session.phase != .saving,
                      session.phase != .created else { return }
                dismiss(via: "swipe")
            }
    }

    private func primaryAction() {
        switch session.phase {
        case .created:
            closeOnce()
        case .needsApp:
            if openFailed { closeOnce() }
        case .failed:
            if session.media == nil {
                Task { await session.retryLoad() }
            } else {
                Task { await create() }
            }
        case .ready:
            Task { await create() }
        case .loading, .saving:
            break
        }
    }

    private func handOffToApp() {
        Task {
            guard await session.handOffToApp() else { return }
            openApp { success in
                if success {
                    closeOnce()
                } else {
                    openFailed = true
                }
            }
        }
    }

    private func create() async {
        let result = await session.create()
        switch result {
        case .created:
            handleCreated()
        case .needsApp:
            openApp { success in
                if success {
                    closeOnce()
                } else {
                    openFailed = true
                }
            }
        case .failed:
            break
        }
    }

    private func handleCreated() {
        if !reduceMotion {
            withAnimation(RowSpotlightTiming.riseAnimation) {
                glow = true
            }
        }
        closeTask?.cancel()
        closeTask = Task { @MainActor in
            try? await Task.sleep(
                for: .seconds(RowSpotlightTiming.rise + RowSpotlightTiming.hold)
            )
            guard !Task.isCancelled else { return }
            if !reduceMotion {
                withAnimation(RowSpotlightTiming.fadeAnimation) {
                    glow = false
                }
            }
            // プレビューでは、UIテストとスクショのために完了の絵を残す。
            if session.isPreview { return }
            withAnimation(.easeInOut(duration: 0.35)) {
                isClosing = true
            }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            closeOnce()
        }
    }

    private func dismiss(via: String) {
        guard session.phase != .saving, session.phase != .created else { return }
        session.dismiss(via: via)
        closeOnce()
    }

    private func closeOnce() {
        guard !didClose else { return }
        didClose = true
        closeTask?.cancel()
        session.cleanUp()
        onClose()
    }
}
