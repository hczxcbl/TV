import Foundation
import ActivityKit

// 本文件同时编译进主 App 和小组件扩展（Live Activity），两边共用同一份定义。

/// 速度 / 流量格式化，主 App 和小组件共用。
enum SpeedFormat {
    /// 例如：512 B/s、36.5 KB/s、2.40 MB/s
    static func speed(_ bytesPerSecond: Double) -> String {
        let value = max(0, bytesPerSecond)
        if value < 1024 {
            return String(format: "%.0f B/s", value)
        } else if value < 1024 * 1024 {
            let kb = value / 1024
            return kb >= 100 ? String(format: "%.0f KB/s", kb)
                             : String(format: "%.1f KB/s", kb)
        } else if value < 1024 * 1024 * 1024 {
            return String(format: "%.2f MB/s", value / (1024 * 1024))
        } else {
            return String(format: "%.2f GB/s", value / (1024 * 1024 * 1024))
        }
    }

    /// 灵动岛紧凑区域用的短格式，例如：512B、36K、2.4M
    static func compact(_ bytesPerSecond: Double) -> String {
        let value = max(0, bytesPerSecond)
        if value < 1024 {
            return String(format: "%.0fB", value)
        } else if value < 1024 * 1024 {
            return String(format: "%.0fK", value / 1024)
        } else if value < 1024 * 1024 * 1024 {
            return String(format: "%.1fM", value / (1024 * 1024))
        } else {
            return String(format: "%.1fG", value / (1024 * 1024 * 1024))
        }
    }

    /// 累计流量，例如：3.25 MB、1.20 GB
    static func bytes(_ total: UInt64) -> String {
        let value = Double(total)
        if value < 1024 {
            return "\(total) B"
        } else if value < 1024 * 1024 {
            return String(format: "%.1f KB", value / 1024)
        } else if value < 1024 * 1024 * 1024 {
            return String(format: "%.2f MB", value / (1024 * 1024))
        } else {
            return String(format: "%.2f GB", value / (1024 * 1024 * 1024))
        }
    }
}

/// Live Activity 的数据定义（灵动岛 / 锁屏实时活动，iOS 16.1+）。
@available(iOS 16.1, *)
struct NetSpeedActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// 下载速度，单位 B/s
        var download: Double
        /// 上传速度，单位 B/s
        var upload: Double
        /// 网络类型：Wi-Fi / 蜂窝 / 无连接
        var network: String
    }

    var title: String
}
