import SwiftUI
import Foundation

// MARK: - Field / paths

enum Field {
    static let width: Double = 1280
    static let height: Double = 720

    static let paths: [[CGPoint]] = [
        [CGPoint(x: -50, y: 150), CGPoint(x: 300, y: 150), CGPoint(x: 300, y: 430),
         CGPoint(x: 650, y: 430), CGPoint(x: 650, y: 185), CGPoint(x: 985, y: 185),
         CGPoint(x: 985, y: 525), CGPoint(x: 1330, y: 525)],
        [CGPoint(x: -50, y: 560), CGPoint(x: 265, y: 560), CGPoint(x: 265, y: 205),
         CGPoint(x: 565, y: 205), CGPoint(x: 565, y: 520), CGPoint(x: 905, y: 520),
         CGPoint(x: 905, y: 245), CGPoint(x: 1330, y: 245)],
        [CGPoint(x: -50, y: 360), CGPoint(x: 245, y: 360), CGPoint(x: 245, y: 145),
         CGPoint(x: 525, y: 145), CGPoint(x: 525, y: 580), CGPoint(x: 825, y: 580),
         CGPoint(x: 825, y: 300), CGPoint(x: 1085, y: 300), CGPoint(x: 1085, y: 560),
         CGPoint(x: 1330, y: 560)],
    ]

    static func path(forLevel level: Int) -> [CGPoint] {
        paths[(level - 1) % paths.count]
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        let dx = Double(a.x - b.x)
        let dy = Double(a.y - b.y)
        return (dx * dx + dy * dy).squareRoot()
    }

    static func distanceToSegment(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double {
        let abx = Double(b.x - a.x)
        let aby = Double(b.y - a.y)
        let apx = Double(p.x - a.x)
        let apy = Double(p.y - a.y)
        let len2 = abx * abx + aby * aby
        var t = len2 > 0 ? (apx * abx + apy * aby) / len2 : 0
        t = max(0, min(1, t))
        let cx = Double(a.x) + abx * t
        let cy = Double(a.y) + aby * t
        let dx = Double(p.x) - cx
        let dy = Double(p.y) - cy
        return (dx * dx + dy * dy).squareRoot()
    }

    static func distanceToPath(_ p: CGPoint, path: [CGPoint]) -> Double {
        var best = Double.greatestFiniteMagnitude
        for i in 0..<(path.count - 1) {
            best = min(best, distanceToSegment(p, path[i], path[i + 1]))
        }
        return best
    }
}

struct PathTrack {
    let points: [CGPoint]
    let segmentLengths: [Double]
    let totalLength: Double

    init(points: [CGPoint]) {
        self.points = points
        var lengths: [Double] = []
        var total = 0.0
        for i in 0..<(points.count - 1) {
            let len = Field.distance(points[i], points[i + 1])
            lengths.append(len)
            total += len
        }
        self.segmentLengths = lengths
        self.totalLength = total
    }

    func position(at distance: Double) -> CGPoint {
        var remaining = max(0, distance)
        for i in 0..<segmentLengths.count {
            let len = segmentLengths[i]
            if remaining <= len {
                let t = len > 0 ? remaining / len : 0
                let a = points[i]
                let b = points[i + 1]
                return CGPoint(x: a.x + (b.x - a.x) * CGFloat(t),
                               y: a.y + (b.y - a.y) * CGFloat(t))
            }
            remaining -= len
        }
        return points.last ?? .zero
    }
}

// MARK: - Deterministic RNG

struct SeededRNG {
    private var state: UInt64
    init(seed: UInt64) {
        state = seed &* 6364136223846793005 &+ 1442695040888963407
        if state == 0 { state = 0x9E3779B97F4A7C15 }
    }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }
    mutating func int(_ upper: Int) -> Int {
        guard upper > 0 else { return 0 }
        return Int(next() % UInt64(upper))
    }
    mutating func double() -> Double {
        Double(next() % 100000) / 100000.0
    }
}

// MARK: - Chapters & levels

struct Chapter {
    let index: Int          // 1...3
    let name: String
    let subtitle: String
    var backgroundName: String { "bg_chapter\(index)" }
    var musicName: String { "music_chapter\(index)" }
}

enum GameData {
    static let chapters: [Chapter] = [
        Chapter(index: 1, name: "地球防线", subtitle: "外星舰队逼近地球，守住城市防线"),
        Chapter(index: 2, name: "月球基地", subtitle: "在月面建立防线，敌人开始派出医疗与分裂体"),
        Chapter(index: 3, name: "深空决战", subtitle: "深入小行星带，击溃护盾舰队与最终母舰"),
    ]

    static let totalLevels = 30
    static let levelsPerChapter = 10

    static func chapter(ofLevel level: Int) -> Chapter {
        let idx = min(3, max(1, (level - 1) / levelsPerChapter + 1))
        return chapters[idx - 1]
    }

    static func levelInChapter(_ level: Int) -> Int {
        (level - 1) % levelsPerChapter + 1
    }

    static func levelName(_ level: Int) -> String {
        let names = ["初临", "疾风", "重甲", "空袭", "围城", "夜袭", "裂隙", "狂潮", "决堤", "母舰"]
        return names[levelInChapter(level) - 1]
    }

    static func isBossLevel(_ level: Int) -> Bool {
        level % 10 == 0
    }

    static func waveCount(forLevel level: Int) -> Int {
        let chapter = chapter(ofLevel: level).index
        return 7 + chapter + levelInChapter(level) / 3
    }

    static func startingGold(forLevel level: Int) -> Int {
        280 + (level - 1) * 38
    }

    static func startingLives(forLevel level: Int) -> Int {
        20
    }

    static func hpScale(forLevel level: Int, wave: Int) -> Double {
        pow(1.145, Double(level - 1)) * (1.0 + Double(wave - 1) * 0.055)
    }

    static func rewardScale(forLevel level: Int) -> Double {
        pow(1.045, Double(level - 1))
    }
}

// MARK: - Towers

enum TowerKind: String, CaseIterable, Identifiable {
    case machineGun, missile, laser, frost, arc, cannon
    var id: String { rawValue }

    var name: String {
        switch self {
        case .machineGun: return "机枪塔"
        case .missile: return "导弹塔"
        case .laser: return "激光塔"
        case .frost: return "冰冻塔"
        case .arc: return "电弧塔"
        case .cannon: return "重炮塔"
        }
    }

    var desc: String {
        switch self {
        case .machineGun: return "射速极快，可打飞行"
        case .missile: return "范围爆炸，可打飞行"
        case .laser: return "持续照射，越照越痛"
        case .frost: return "范围减速，克制快敌"
        case .arc: return "闪电链跳多个敌人"
        case .cannon: return "超高单发大范围，不能打飞行"
        }
    }

    var symbol: String {
        switch self {
        case .machineGun: return "scope"
        case .missile: return "paperplane.fill"
        case .laser: return "rays"
        case .frost: return "snowflake"
        case .arc: return "bolt.fill"
        case .cannon: return "burst.fill"
        }
    }

    var color: Color {
        switch self {
        case .machineGun: return Color(red: 0.35, green: 0.85, blue: 0.45)
        case .missile: return Color(red: 1.0, green: 0.55, blue: 0.25)
        case .laser: return Color(red: 1.0, green: 0.30, blue: 0.45)
        case .frost: return Color(red: 0.45, green: 0.85, blue: 1.0)
        case .arc: return Color(red: 0.75, green: 0.55, blue: 1.0)
        case .cannon: return Color(red: 1.0, green: 0.80, blue: 0.30)
        }
    }

    var cost: Int {
        switch self {
        case .machineGun: return 50
        case .missile: return 90
        case .laser: return 120
        case .frost: return 70
        case .arc: return 110
        case .cannon: return 150
        }
    }

    var baseRange: Double {
        switch self {
        case .machineGun: return 155
        case .missile: return 200
        case .laser: return 180
        case .frost: return 145
        case .arc: return 165
        case .cannon: return 215
        }
    }

    /// Damage per shot; laser is damage per second.
    var baseDamage: Double {
        switch self {
        case .machineGun: return 7
        case .missile: return 27
        case .laser: return 40
        case .frost: return 5
        case .arc: return 19
        case .cannon: return 58
        }
    }

    var baseInterval: Double {
        switch self {
        case .machineGun: return 0.22
        case .missile: return 1.1
        case .laser: return 0.1
        case .frost: return 1.2
        case .arc: return 0.9
        case .cannon: return 2.2
        }
    }

    var projectileSpeed: Double {
        switch self {
        case .machineGun: return 620
        case .missile: return 380
        case .cannon: return 330
        default: return 0
        }
    }

    var splashRadius: Double {
        switch self {
        case .missile: return 72
        case .cannon: return 98
        default: return 0
        }
    }

    var canHitFlying: Bool { self != .cannon }

    var sfxName: String {
        switch self {
        case .machineGun: return "sfx_shoot"
        case .missile: return "sfx_missile"
        case .laser: return "sfx_laser"
        case .frost: return "sfx_freeze"
        case .arc: return "sfx_arc"
        case .cannon: return "sfx_cannon"
        }
    }

    static let maxLevel = 5

    func damage(atLevel level: Int) -> Double {
        baseDamage * (1.0 + 0.58 * Double(level - 1))
    }

    func range(atLevel level: Int) -> Double {
        baseRange * (1.0 + 0.06 * Double(level - 1))
    }

    func interval(atLevel level: Int) -> Double {
        baseInterval * pow(0.94, Double(level - 1))
    }

    func splash(atLevel level: Int) -> Double {
        splashRadius * (1.0 + 0.08 * Double(level - 1))
    }

    func upgradeCost(fromLevel level: Int) -> Int {
        // level is current level (1...4)
        Int((Double(cost) * (0.85 + 0.55 * Double(level))).rounded())
    }
}

// MARK: - Enemies

enum EnemyKind: String, CaseIterable {
    case scout, runner, brute, flyer, healer, splitter, shield, boss

    var name: String {
        switch self {
        case .scout: return "侦察机"
        case .runner: return "疾风兽"
        case .brute: return "重甲兽"
        case .flyer: return "飞蝠"
        case .healer: return "医疗体"
        case .splitter: return "分裂体"
        case .shield: return "护盾舰"
        case .boss: return "母舰"
        }
    }

    var desc: String {
        switch self {
        case .scout: return "普通敌人"
        case .runner: return "速度很快，血量低"
        case .brute: return "高血量高护甲，漏怪扣2命"
        case .flyer: return "飞行单位，重炮打不到"
        case .healer: return "会治疗周围的敌人"
        case .splitter: return "死亡时分裂成两个小怪"
        case .shield: return "带能量护盾，先破盾"
        case .boss: return "关底母舰，血量极高，漏怪扣10命"
        }
    }

    var baseHP: Double {
        switch self {
        case .scout: return 34
        case .runner: return 27
        case .brute: return 165
        case .flyer: return 46
        case .healer: return 95
        case .splitter: return 85
        case .shield: return 125
        case .boss: return 2800
        }
    }

    var baseShield: Double { self == .shield ? 85 : (self == .boss ? 600 : 0) }

    var speed: Double {
        switch self {
        case .scout: return 62
        case .runner: return 108
        case .brute: return 38
        case .flyer: return 80
        case .healer: return 48
        case .splitter: return 54
        case .shield: return 45
        case .boss: return 27
        }
    }

    var reward: Int {
        switch self {
        case .scout: return 6
        case .runner: return 7
        case .brute: return 15
        case .flyer: return 9
        case .healer: return 17
        case .splitter: return 11
        case .shield: return 18
        case .boss: return 260
        }
    }

    var livesDamage: Int {
        switch self {
        case .brute, .shield: return 2
        case .boss: return 10
        default: return 1
        }
    }

    var radius: Double {
        switch self {
        case .scout: return 17
        case .runner: return 15
        case .brute: return 24
        case .flyer: return 16
        case .healer: return 19
        case .splitter: return 20
        case .shield: return 22
        case .boss: return 44
        }
    }

    var armor: Double {
        switch self {
        case .brute: return 0.45
        case .shield: return 0.25
        case .boss: return 0.30
        default: return 0
        }
    }

    var isFlying: Bool { self == .flyer }

    var color: Color {
        switch self {
        case .scout: return Color(red: 0.95, green: 0.45, blue: 0.40)
        case .runner: return Color(red: 1.0, green: 0.75, blue: 0.30)
        case .brute: return Color(red: 0.62, green: 0.35, blue: 0.85)
        case .flyer: return Color(red: 0.45, green: 0.90, blue: 0.95)
        case .healer: return Color(red: 0.45, green: 0.95, blue: 0.55)
        case .splitter: return Color(red: 0.95, green: 0.55, blue: 0.85)
        case .shield: return Color(red: 0.55, green: 0.70, blue: 1.0)
        case .boss: return Color(red: 1.0, green: 0.25, blue: 0.30)
        }
    }

    var unlockLevel: Int {
        switch self {
        case .scout: return 1
        case .runner: return 2
        case .brute: return 4
        case .flyer: return 6
        case .healer: return 12
        case .splitter: return 15
        case .shield: return 18
        case .boss: return 10
        }
    }
}

// MARK: - Progress

final class ProgressStore: ObservableObject {
    @Published var stars: [Int: Int] = [:]
    @Published var unlockedLevel: Int = 1
    @Published var totalWins: Int = 0

    private let defaults = UserDefaults.standard

    init() {
        if let raw = defaults.dictionary(forKey: "sg_stars") {
            var parsed: [Int: Int] = [:]
            for (key, value) in raw {
                if let level = Int(key), let count = value as? Int {
                    parsed[level] = count
                }
            }
            stars = parsed
        }
        unlockedLevel = max(1, defaults.integer(forKey: "sg_unlocked"))
        totalWins = defaults.integer(forKey: "sg_wins")
    }

    var totalStars: Int { stars.values.reduce(0, +) }

    func isUnlocked(_ level: Int) -> Bool { level <= unlockedLevel }

    func recordWin(level: Int, starCount: Int) {
        if starCount > (stars[level] ?? 0) {
            stars[level] = starCount
        }
        if level >= unlockedLevel && level < GameData.totalLevels {
            unlockedLevel = level + 1
        }
        totalWins += 1
        save()
    }

    func resetAll() {
        stars = [:]
        unlockedLevel = 1
        totalWins = 0
        save()
    }

    private func save() {
        var raw: [String: Int] = [:]
        for (level, count) in stars {
            raw[String(level)] = count
        }
        defaults.set(raw, forKey: "sg_stars")
        defaults.set(unlockedLevel, forKey: "sg_unlocked")
        defaults.set(totalWins, forKey: "sg_wins")
    }
}
