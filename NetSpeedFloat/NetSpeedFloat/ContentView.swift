import SwiftUI

struct ContentView: View {
    @StateObject private var monitor = SpeedMonitor()
    @StateObject private var liveActivity = LiveActivityManager()

    @AppStorage("floatOpacity") private var floatOpacity: Double = 0.85
    @AppStorage("floatLocked") private var floatLocked: Bool = false
    @AppStorage("refreshInterval") private var refreshInterval: Double = 1.0

    @State private var floatExpanded: Bool = true
    @State private var floatOffset: CGSize = CGSize(width: 16, height: 70)
    @State private var dragStartOffset: CGSize?

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    colors: [Color.blue.opacity(0.35), Color.purple.opacity(0.25), Color(.systemBackground)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        bigSpeedCard
                        chartCard
                        totalsCard
                        controlsCard
                        noteCard
                        Spacer(minLength: 120)
                    }
                    .padding(16)
                }

                FloatingWindowView(
                    monitor: monitor,
                    expanded: $floatExpanded,
                    opacity: floatOpacity,
                    locked: floatLocked
                )
                .offset(floatOffset)
                .gesture(dragGesture(in: geometry.size))
            }
        }
        .onAppear {
            monitor.interval = refreshInterval
            monitor.start()
        }
        .onChange(of: refreshInterval) { newValue in
            monitor.interval = newValue
        }
        .onReceive(monitor.$downloadSpeed) { _ in
            if liveActivity.isActive {
                liveActivity.update(
                    download: monitor.downloadSpeed,
                    upload: monitor.uploadSpeed,
                    network: monitor.networkType
                )
            }
        }
    }

    // MARK: - 拖动悬浮窗

    private func dragGesture(in containerSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard !floatLocked else { return }
                if dragStartOffset == nil {
                    dragStartOffset = floatOffset
                }
                guard let start = dragStartOffset else { return }
                let width: CGFloat = floatExpanded ? 230 : 172
                let height: CGFloat = floatExpanded ? 240 : 110
                let newX = min(max(8, start.width + value.translation.width),
                               max(8, containerSize.width - width - 8))
                let newY = min(max(8, start.height + value.translation.height),
                               max(8, containerSize.height - height - 8))
                floatOffset = CGSize(width: newX, height: newY)
            }
            .onEnded { _ in
                dragStartOffset = nil
            }
    }

    // MARK: - 主界面各区块

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("网速悬浮窗")
                .font(.largeTitle.bold())
            Text("当前网络：\(monitor.networkType) · 每 \(intervalText) 刷新")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }

    private var intervalText: String {
        refreshInterval == 0.5 ? "0.5 秒" : (refreshInterval == 2 ? "2 秒" : "1 秒")
    }

    private var bigSpeedCard: some View {
        HStack(spacing: 12) {
            bigSpeedItem(title: "↓ 下载", value: SpeedFormat.speed(monitor.downloadSpeed), color: .green)
            bigSpeedItem(title: "↑ 上传", value: SpeedFormat.speed(monitor.uploadSpeed), color: .blue)
        }
    }

    private func bigSpeedItem(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(color)
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("最近 60 秒")
                .font(.headline)
            HStack(spacing: 16) {
                Label("下载", systemImage: "circle.fill")
                    .foregroundColor(.green)
                    .font(.caption)
                Label("上传", systemImage: "circle.fill")
                    .foregroundColor(.blue)
                    .font(.caption)
                Spacer()
                Text("峰值 ↓ \(SpeedFormat.speed(monitor.peakDownload))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            SpeedChart(samples: monitor.history)
                .frame(height: 120)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var totalsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("本次统计")
                .font(.headline)
            totalRow(label: "已下载", value: SpeedFormat.bytes(monitor.totalDownloaded))
            totalRow(label: "已上传", value: SpeedFormat.bytes(monitor.totalUploaded))
            totalRow(label: "峰值下载", value: SpeedFormat.speed(monitor.peakDownload))
            totalRow(label: "峰值上传", value: SpeedFormat.speed(monitor.peakUpload))
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func totalRow(label: String, value: String) -> some View {
        HStack {
            Text(label).foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.body.weight(.medium).monospacedDigit())
        }
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("设置")
                .font(.headline)

            HStack {
                Button(monitor.isMonitoring ? "停止监测" : "开始监测") {
                    if monitor.isMonitoring {
                        monitor.stop()
                    } else {
                        monitor.start()
                    }
                }
                .buttonStyle(.borderedProminent)

                Button("清零统计") {
                    monitor.resetTotals()
                }
                .buttonStyle(.bordered)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("悬浮窗透明度：\(Int(floatOpacity * 100))%")
                    .font(.subheadline)
                Slider(value: $floatOpacity, in: 0.25...1.0, step: 0.05)
                Text("数值越小越透明")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Picker("刷新间隔", selection: $refreshInterval) {
                Text("0.5 秒").tag(0.5)
                Text("1 秒").tag(1.0)
                Text("2 秒").tag(2.0)
            }
            .pickerStyle(.segmented)

            Toggle("锁定悬浮窗位置", isOn: $floatLocked)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("灵动岛 / 锁屏实时活动")
                    .font(.subheadline.weight(.semibold))
                Text("切到别的 App 后，在灵动岛和锁屏上继续看网速（iOS 16.1+）。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button(liveActivity.isActive ? "关闭实时活动" : "开启实时活动") {
                    if liveActivity.isActive {
                        liveActivity.stop()
                    } else {
                        if !monitor.isMonitoring { monitor.start() }
                        liveActivity.start(
                            download: monitor.downloadSpeed,
                            upload: monitor.uploadSpeed,
                            network: monitor.networkType
                        )
                    }
                }
                .buttonStyle(.borderedProminent)
                if !liveActivity.statusText.isEmpty {
                    Text(liveActivity.statusText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("关于悬浮窗", systemImage: "info.circle")
                .font(.headline)
            Text("iOS 不允许安卓那种覆盖其他 App 的全局悬浮窗，所以透明悬浮窗只能在本 App 内拖动显示。切到别的 App 时，请开启上面的灵动岛 / 锁屏实时活动。App 切到后台后采样会暂停，实时活动上的数字会停在最后一次更新，这是 iOS 的限制。")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 最近 60 秒折线图（下载绿、上传蓝），手写 Path，不依赖 Charts 框架。
struct SpeedChart: View {
    let samples: [SpeedSample]

    var body: some View {
        GeometryReader { geometry in
            let maxValue = max(samples.map { max($0.download, $0.upload) }.max() ?? 1, 1024)
            ZStack {
                // 网格线
                ForEach(0..<4, id: \.self) { index in
                    let y = geometry.size.height * CGFloat(index) / 3
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                    }
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                }
                linePath(values: samples.map(\.download), maxValue: maxValue, size: geometry.size)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                linePath(values: samples.map(\.upload), maxValue: maxValue, size: geometry.size)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                if samples.count < 2 {
                    Text("正在采样…")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func linePath(values: [Double], maxValue: Double, size: CGSize) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        let stepX = size.width / CGFloat(values.count - 1)
        for (index, value) in values.enumerated() {
            let x = CGFloat(index) * stepX
            let ratio = min(max(value / maxValue, 0), 1)
            let y = size.height - CGFloat(ratio) * (size.height - 8) - 4
            if index == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }
}
