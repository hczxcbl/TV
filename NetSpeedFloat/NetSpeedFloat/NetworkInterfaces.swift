import Foundation
import Darwin

/// 读取网卡收发字节计数器（getifaddrs）。
/// 只统计 en0（Wi-Fi）和 pdp_ip*（蜂窝数据），不含回环 lo0。
/// 读取计数器不需要任何系统权限。
enum NetworkInterfaces {

    struct Counters {
        var received: UInt32
        var sent: UInt32
    }

    /// 返回每个相关网卡当前的累计收 / 发字节数（32 位计数器，会回绕）。
    static func currentCounters() -> [String: Counters] {
        var result: [String: Counters] = [:]
        var ifaddrPointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPointer) == 0, let first = ifaddrPointer else {
            return result
        }
        defer { freeifaddrs(ifaddrPointer) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let name = String(cString: current.pointee.ifa_name)
            if name == "en0" || name.hasPrefix("pdp_ip") {
                if let dataPointer = current.pointee.ifa_data {
                    let stats = dataPointer.assumingMemoryBound(to: if_data.self).pointee
                    // 同一网卡可能出现多次（不同地址族），取最大值避免重复累计
                    let counters = Counters(received: stats.ifi_ibytes, sent: stats.ifi_obytes)
                    if let existing = result[name] {
                        result[name] = Counters(
                            received: max(existing.received, counters.received),
                            sent: max(existing.sent, counters.sent)
                        )
                    } else {
                        result[name] = counters
                    }
                }
            }
            pointer = current.pointee.ifa_next
        }
        return result
    }

    /// 32 位计数器增量，处理回绕（从 4294967295 跳回 0）。
    static func delta(current: UInt32, previous: UInt32) -> UInt64 {
        if current >= previous {
            return UInt64(current - previous)
        }
        return UInt64(UInt32.max - previous) + UInt64(current) + 1
    }
}
