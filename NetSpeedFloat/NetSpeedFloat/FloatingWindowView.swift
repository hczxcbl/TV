import SwiftUI

/// App 内透明悬浮窗：毛玻璃半透明、可拖动、点按展开/收起。
/// 说明：iOS 不允许安卓式全局悬浮窗覆盖其他 App，
/// 这个悬浮窗只在本 App 内置顶显示；切到别的 App 时请用灵动岛 / 锁屏实时活动。
struct FloatingWindowView: View {
    @ObservedObject var monitor: SpeedMonitor
    @Binding var expanded: Bool
    /// 透明度 0.25 ~ 1.0，越小越透明
    var opacity: Double
    /// 锁定后不能拖动，防止误触移位
    var locked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: expanded ? 8 : 4) {
            HStack(spacing: 6) {
                Image(systemName: "gauge.with.dots.needle.67percent")
                    .font(.system(size: expanded ? 15 : 13, weight: .semibold))
                Text(expanded ? "网速 · \(monitor.networkType)" : monitor.networkType)
                    .font(.system(size: expanded ? 14 : 12, weight: .semibold))
                Spacer(minLength: 0)
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.secondary)
            }

            speedRow(
                icon: "arrow.down.circle.fill",
                color: .green,
                label: "下载",
                value: SpeedFormat.speed(monitor.downloadSpeed)
            )
            speedRow(
                icon: "arrow.up.circle.fill",
                color: .blue,
                label: "上传",
                value: SpeedFormat.speed(monitor.uploadSpeed)
            )

            if expanded {
                Divider()
                detailRow(label: "本次已下载", value: SpeedFormat.bytes(monitor.totalDownloaded))
                detailRow(label: "本次已上传", value: SpeedFormat.bytes(monitor.totalUploaded))
                detailRow(label: "峰值下载", value: SpeedFormat.speed(monitor.peakDownload))
                detailRow(label: "峰值上传", value: SpeedFormat.speed(monitor.peakUpload))
                if locked {
                    Label("位置已锁定", systemImage: "lock.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                } else {
                    Text("拖动可移动 · 点按收起")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(expanded ? 14 : 10)
        .frame(width: expanded ? 230 : 172, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(opacity)
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                }
                .shadow(color: Color.black.opacity(0.25), radius: 12, x: 0, y: 4)
        }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                expanded.toggle()
            }
        }
        .accessibilityLabel("网速悬浮窗，下载 \(SpeedFormat.speed(monitor.downloadSpeed))，上传 \(SpeedFormat.speed(monitor.uploadSpeed))")
    }

    private func speedRow(icon: String, color: Color, label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.system(size: expanded ? 16 : 14))
            if expanded {
                Text(label)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: expanded ? 17 : 15, weight: .bold, design: .rounded))
                .monospacedDigit()
        }
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .monospacedDigit()
        }
    }
}
