# 网速悬浮窗（NetSpeedFloat）

原生 SwiftUI iOS 应用，实时显示下载 / 上传网速，带透明可拖动的悬浮窗，
以及灵动岛 / 锁屏实时活动（Live Activity）。

- 显示名：网速悬浮窗
- 包名：`com.hczxcbl.netspeedfloat`（小组件扩展：`com.hczxcbl.netspeedfloat.widget`）
- 系统要求：iOS 16.0+（灵动岛 / 锁屏实时活动需要 iOS 16.1+）
- 无需任何系统权限（不申请定位、相机等）

## 先说清 iOS 的限制（重要）

**iOS 不允许安卓那种覆盖其他 App 的全局悬浮窗。** 没有任何正规办法能让一个
普通 App 的窗口一直浮在别的 App 上面，本应用也不假装能做到。

系统允许的最接近的做法，本应用都做了：

1. **App 内透明悬浮窗**：毛玻璃半透明、可拖动、点按展开/收起，
   在本 App 内始终置顶显示。透明度可调，可锁定位置防误触。
2. **灵动岛 / 锁屏实时活动（Live Activity）**：点「开启实时活动」后，
   切到别的 App 也能在灵动岛和锁屏上看到下载 / 上传速度。

实时活动的限制也要说清：

- App 切到后台后采样会暂停，实时活动上的数字会停在最后一次更新，
  回到本 App 后恢复刷新。这是 iOS 的后台限制，不是 bug。
- iOS 对实时活动的更新频率有限制，本应用最快每 2 秒更新一次。
- 没有灵动岛的机型会在锁屏上显示。

## 功能

- 实时下载 / 上传速度，自动换算 B/s、KB/s、MB/s
- 当前网络类型（Wi-Fi / 蜂窝 / 无连接）
- 本次已下载 / 已上传总量、峰值下载 / 上传
- 最近 60 秒折线图（下载绿、上传蓝）
- 刷新间隔可选 0.5 / 1 / 2 秒
- 悬浮窗透明度滑杆、锁定位置开关
- 开始 / 停止监测、清零统计

## 网速是怎么测的

用系统接口 `getifaddrs` 读取网卡累计收发字节数
（en0 = Wi-Fi，pdp_ip* = 蜂窝数据），每隔刷新间隔读一次，
增量除以时间就是速度。处理了 32 位计数器回绕和网卡新出现时的基线。

注意：计数器统计的是**整台手机**在该网卡上的全部流量，
不只是本 App 的流量。采样只在本 App 运行时进行。

## 工程结构（仓库布局）

仓库根目录直接放 `codemagic.yaml` 和 `NetSpeedFloat` 文件夹：

```
仓库根目录/
├── codemagic.yaml                  # Codemagic 云编译配置（未签名 IPA）
├── README.md
└── NetSpeedFloat/
    ├── NetSpeedFloat.xcodeproj     # Xcode 工程（含共享 Scheme）
    ├── NetSpeedFloat/              # 主 App 源码
    │   ├── NetSpeedFloatApp.swift
    │   ├── ContentView.swift           # 主界面 + 60 秒折线图
    │   ├── FloatingWindowView.swift    # 透明悬浮窗
    │   ├── SpeedMonitor.swift          # 采样、统计、网络类型
    │   ├── NetworkInterfaces.swift     # getifaddrs 读网卡计数器
    │   ├── LiveActivityManager.swift   # 实时活动启停/更新
    │   ├── NetSpeedActivityAttributes.swift  # 与小组件共用的数据定义
    │   ├── Info.plist
    │   └── Assets.xcassets             # 图标、主题色
    └── NetSpeedWidget/             # 小组件扩展（Live Activity）
        ├── NetSpeedWidget.swift        # 灵动岛 / 锁屏样式
        └── Info.plist
```

## Codemagic 编译

1. 把本目录内容推到 GitHub 仓库根目录
   （`codemagic.yaml`、`README.md`、`NetSpeedFloat` 三者同级）。
2. Codemagic 里添加这个仓库，分支选 main，
   它会自动读到 `codemagic.yaml` 里的 `ios-unsigned-ipa` 流程。
3. 点开始编译，跑完在 Artifacts 下载 `NetSpeedFloat-unsigned.ipa`。

产出的是**未签名 IPA**（编译时不带证书，不需要开发者账号），
拿到后用你自己的证书签名再装到 iPhone。
实时活动需要小组件扩展一起签名，签名工具一般会自动处理
App 内的 PlugIns 扩展；如果签名后灵动岛不显示，
先确认签名时没有把扩展删掉，并到系统设置里允许本 App 的实时活动。
