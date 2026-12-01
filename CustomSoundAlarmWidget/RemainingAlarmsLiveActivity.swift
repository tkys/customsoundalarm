import ActivityKit
import SwiftUI
import WidgetKit

/// 試作: 止めたあとに残りのアラームを出す Live Activity（#343 spike）。
struct RemainingAlarmsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RemainingAlarmsAttributes.self) { context in
            RemainingAlarmsContent(state: context.state)
                .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    RemainingAlarmsContent(state: context.state)
                }
            } compactLeading: {
                Image(systemName: "alarm")
            } compactTrailing: {
                Text("\(context.state.times.count)")
                    .monospacedDigit()
            } minimal: {
                HStack(spacing: 2) {
                    Image(systemName: "alarm")
                    Text("\(context.state.times.count)")
                        .monospacedDigit()
                }
            }
        }
    }
}

private struct RemainingAlarmsContent: View {
    let state: RemainingAlarmsAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("残り \(state.times.count) 本")
                ForEach(Array(state.times.enumerated()), id: \.offset) { _, date in
                    Text("・")
                    Text(date, style: .time)
                }
            }
            .font(.headline)

            Button(intent: StopRemainingAlarmsIntent()) {
                Text("残りを止める")
            }
        }
    }
}
