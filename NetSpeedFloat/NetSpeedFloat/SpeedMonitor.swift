import Foundation
import Network
import Combine

struct SpeedSample: Identifiable {
    let id = UUID()
    let date: Date
    let download: Double
    let upload: Double
}

/// 实时网速监测：每隔 interval 秒读一次网卡计数器，用增量 / 时间算速度。
final class SpeedMonitor: ObservableObject {
    @Published var downloadSpeed: Double = 0
    @Published var uploadSpeed: Double = 0
    @Published var totalDownloaded: UInt64 = 0
    @Published var totalUploaded: UInt64 = 0
    @Published var peakDownload: Double = 0
    @Published var peakUpload: Double = 0
    @Published var history: [SpeedSample] = []
    @Published var networkType: String = "检测中"
    @Published var isMonitoring: Bool = false

    /// 刷新间隔（秒），可设 0.5 / 1 / 2
    var interval: TimeInterval = 1.0 {
        didSet {
            if isMonitoring && interval != oldValue {
                restartTimer()
            }
        }
    }

    private var timer: Timer?
    private var previousCounters: [String: NetworkInterfaces.Counters] = [:]
    private var previousDate: Date?
    private let pathMonitor = NWPathMonitor()
    private let pathQueue = DispatchQueue(label: "com.hczxcbl.netspeedfloat.path")

    init() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let type: String
            if path.status != .satisfied {
                type = "无连接"
            } else if path.usesInterfaceType(.wifi) {
                type = "Wi-Fi"
            } else if path.usesInterfaceType(.cellular) {
                type = "蜂窝"
            } else if path.usesInterfaceType(.wiredEthernet) {
                type = "有线"
            } else {
                type = "其他"
            }
            DispatchQueue.main.async {
                self?.networkType = type
            }
        }
        pathMonitor.start(queue: pathQueue)
    }

    deinit {
        timer?.invalidate()
        pathMonitor.cancel()
    }

    func start() {
        guard !isMonitoring else { return }
        isMonitoring = true
        previousCounters = NetworkInterfaces.currentCounters()
        previousDate = Date()
        restartTimer()
    }

    func stop() {
        isMonitoring = false
        timer?.invalidate()
        timer = nil
        downloadSpeed = 0
        uploadSpeed = 0
    }

    func resetTotals() {
        totalDownloaded = 0
        totalUploaded = 0
        peakDownload = 0
        peakUpload = 0
        history.removeAll()
    }

    private func restartTimer() {
        timer?.invalidate()
        let newTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.sample()
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func sample() {
        let now = Date()
        let counters = NetworkInterfaces.currentCounters()
        guard let lastDate = previousDate else {
            previousCounters = counters
            previousDate = now
            return
        }
        let elapsed = now.timeIntervalSince(lastDate)
        guard elapsed > 0 else { return }

        var downloaded: UInt64 = 0
        var uploaded: UInt64 = 0
        for (name, current) in counters {
            // 新出现的网卡先建基线，本次不计，避免把历史总量算成瞬间流量
            guard let previous = previousCounters[name] else { continue }
            downloaded += NetworkInterfaces.delta(current: current.received, previous: previous.received)
            uploaded += NetworkInterfaces.delta(current: current.sent, previous: previous.sent)
        }
        previousCounters = counters
        previousDate = now

        downloadSpeed = Double(downloaded) / elapsed
        uploadSpeed = Double(uploaded) / elapsed
        totalDownloaded += downloaded
        totalUploaded += uploaded
        peakDownload = max(peakDownload, downloadSpeed)
        peakUpload = max(peakUpload, uploadSpeed)

        history.append(SpeedSample(date: now, download: downloadSpeed, upload: uploadSpeed))
        // 只保留最近约 60 秒
        let cutoff = now.addingTimeInterval(-60)
        history.removeAll { $0.date < cutoff }
    }
}
