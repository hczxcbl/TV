import WidgetKit
import SwiftUI
import ActivityKit

@main
struct NetSpeedWidgetBundle: WidgetBundle {
    var body: some Widget {
        NetSpeedLiveActivity()
    }
}

/// 灵动岛 / 锁屏实时活动：切到别的 App 后继续显示下载 / 上传速度。
/// 更新频率受 iOS 限制，App 在后台时数字会停在最后一次更新。
struct NetSpeedLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NetSpeedActivityAttributes.self) { context in
            // 锁屏 / 通知中心样式
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("下载", systemImage: "arrow.down.circle.fill")
                        .font(.caption)
                        .foregroundColor(.green)
                    Text(SpeedFormat.speed(context.state.download))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Label("上传", systemImage: "arrow.up.circle.fill")
                        .font(.caption)
                        .foregroundColor(.blue)
                    Text(SpeedFormat.speed(context.state.upload))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Image(systemName: "gauge.with.dots.needle.67percent")
                    Text(context.state.network)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.35))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(SpeedFormat.speed(context.state.download),
                          systemImage: "arrow.down.circle.fill")
                        .foregroundColor(.green)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Label(SpeedFormat.speed(context.state.upload),
                          systemImage: "arrow.up.circle.fill")
                        .foregroundColor(.blue)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("网速 · \(context.state.network)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } compactLeading: {
                Image(systemName: "arrow.down")
                    .foregroundColor(.green)
            } compactTrailing: {
                Text(SpeedFormat.compact(context.state.download))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "gauge.with.dots.needle.67percent")
            }
        }
    }
}
