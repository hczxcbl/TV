import Foundation
import ActivityKit

/// 管理灵动岛 / 锁屏 Live Activity（iOS 16.1+）。
/// 注意：iOS 不允许安卓式全局悬浮窗覆盖其他 App，
/// Live Activity 是系统允许的、最接近“切到别的 App 还能看网速”的方式。
/// App 在后台时采样会暂停，活动上的数字会停在最后一次更新；
/// iOS 也会对 Live Activity 的更新频率做限制，不能当作每秒刷新的仪表盘。
final class LiveActivityManager: ObservableObject {
    @Published var isActive: Bool = false
    @Published var statusText: String = ""

    private var activity: Any?
    private var lastUpdateDate: Date?

    var isSupported: Bool {
        if #available(iOS 16.1, *) {
            return ActivityAuthorizationInfo().areActivitiesEnabled
        }
        return false
    }

    func start(download: Double, upload: Double, network: String) {
        guard #available(iOS 16.1, *) else {
            statusText = "需要 iOS 16.1 以上系统"
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            statusText = "请在系统设置里允许本 App 的实时活动"
            return
        }
        if isActive { return }

        let attributes = NetSpeedActivityAttributes(title: "网速悬浮窗")
        let state = NetSpeedActivityAttributes.ContentState(
            download: download, upload: upload, network: network
        )
        do {
            let newActivity = try Activity.request(
                attributes: attributes,
                contentState: state,
                pushType: nil
            )
            activity = newActivity
            isActive = true
            lastUpdateDate = Date()
            statusText = "已开启，切到别的 App 也能在灵动岛 / 锁屏看到"
        } catch {
            statusText = "开启失败：\(error.localizedDescription)"
        }
    }

    func update(download: Double, upload: Double, network: String) {
        guard #available(iOS 16.1, *), isActive,
              let current = activity as? Activity<NetSpeedActivityAttributes> else {
            return
        }
        // iOS 对更新频率有限制，最快每 2 秒更新一次
        if let last = lastUpdateDate, Date().timeIntervalSince(last) < 2 {
            return
        }
        lastUpdateDate = Date()
        let state = NetSpeedActivityAttributes.ContentState(
            download: download, upload: upload, network: network
        )
        Task {
            await current.update(using: state)
        }
    }

    func stop() {
        guard #available(iOS 16.1, *),
              let current = activity as? Activity<NetSpeedActivityAttributes> else {
            isActive = false
            activity = nil
            return
        }
        activity = nil
        isActive = false
        statusText = ""
        Task {
            await current.end(using: nil, dismissalPolicy: .immediate)
        }
    }
}
