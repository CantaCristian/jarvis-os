import SwiftUI
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit

/// Live Activity di Jarvis: schermata di blocco + Dynamic Island
/// (espansa, compatta e minima).
struct JarvisLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: JarvisActivityAttributes.self) { context in
            // Schermata di blocco / banner
            lockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.cyan)
        } dynamicIsland: { context in
            DynamicIsland {
                // Vista espansa (tocco prolungato sulla Dynamic Island)
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.symbolName)
                        .font(.title2)
                        .foregroundStyle(.cyan)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    trailingValue(context: context)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.title)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if !context.state.detail.isEmpty {
                        Text(context.state.detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.symbolName)
                    .foregroundStyle(.cyan)
            } compactTrailing: {
                trailingValue(context: context)
                    .font(.caption.weight(.semibold))
            } minimal: {
                Image(systemName: context.state.symbolName)
                    .foregroundStyle(.cyan)
            }
            .widgetURL(URL(string: "jarvis://open"))
            .keylineTint(.cyan)
        }
    }

    @ViewBuilder
    private func lockScreenView(context: ActivityViewContext<JarvisActivityAttributes>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: context.state.symbolName)
                .font(.title)
                .foregroundStyle(.cyan)
            VStack(alignment: .leading, spacing: 2) {
                Text(context.state.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                if !context.state.detail.isEmpty {
                    Text(context.state.detail)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(2)
                }
            }
            Spacer()
            trailingValue(context: context)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
        .padding()
    }

    /// Timer: conto alla rovescia. Altri stati: tempo trascorso dall'inizio.
    @ViewBuilder
    private func trailingValue(context: ActivityViewContext<JarvisActivityAttributes>) -> some View {
        if let end = context.state.timerEndDate {
            Text(timerInterval: Date()...end, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } else {
            Text(context.state.startedAt, style: .timer)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}
#endif
