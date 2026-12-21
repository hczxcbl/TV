import SwiftUI
import UIKit

enum Screen: Equatable {
    case menu
    case levels
    case help
    case settings
    case game(Int)
}

struct BackgroundImage: View {
    let name: String
    var fullScreen: Bool = true
    var body: some View {
        let content = Group {
            if let image = UIImage(named: name) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(colors: [Color(red: 0.03, green: 0.07, blue: 0.20),
                                        Color(red: 0.10, green: 0.05, blue: 0.24)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        if fullScreen {
            content.ignoresSafeArea()
        } else {
            content.clipped()
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var progress: ProgressStore
    @EnvironmentObject var audio: AudioManager
    @State private var screen: Screen = .menu
    @State private var chapterTab: Int = 1

    var body: some View {
        ZStack {
            switch screen {
            case .menu:
                menuView
            case .levels:
                levelsView
            case .help:
                helpView
            case .settings:
                settingsView
            case .game(let level):
                GameView(level: level) { next in
                    if let next = next {
                        screen = .game(next)
                    } else {
                        screen = .levels
                    }
                }
                .id(level)
            }
        }
        .onAppear {
            audio.playMusic("music_chapter1")
        }
    }

    // MARK: Menu

    private var menuView: some View {
        ZStack {
            BackgroundImage(name: "bg_chapter1")
            Color.black.opacity(0.35).ignoresSafeArea()
            HStack(spacing: 40) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("星际塔防")
                        .font(.system(size: 64, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .shadow(color: .cyan.opacity(0.8), radius: 16)
                    Text("STAR GUARD · 30 关 · 3 大章节")
                        .font(.headline)
                        .foregroundColor(.cyan)
                    Text("建造 6 种防御塔，抵挡 8 种外星敌人与关底母舰。\n升级、减速、闪电链、范围爆炸，守住每一波进攻。")
                        .font(.body)
                        .foregroundColor(.white.opacity(0.88))
                    HStack(spacing: 18) {
                        Label("已解锁 \(progress.unlockedLevel)/30 关", systemImage: "flag.fill")
                        Label("星星 \(progress.totalStars)/90", systemImage: "star.fill")
                        Label("胜利 \(progress.totalWins) 次", systemImage: "trophy.fill")
                    }
                    .font(.subheadline.bold())
                    .foregroundColor(.yellow)
                    .padding(.top, 6)
                }
                .frame(maxWidth: 520, alignment: .leading)

                VStack(spacing: 16) {
                    menuButton(title: "继续游戏", subtitle: "第 \(progress.unlockedLevel) 关 · \(GameData.chapter(ofLevel: progress.unlockedLevel).name)",
                               icon: "play.fill", color: .green) {
                        screen = .game(progress.unlockedLevel)
                    }
                    menuButton(title: "选择关卡", subtitle: "地球防线 / 月球基地 / 深空决战",
                               icon: "map.fill", color: .cyan) {
                        chapterTab = GameData.chapter(ofLevel: progress.unlockedLevel).index
                        screen = .levels
                    }
                    menuButton(title: "玩法说明", subtitle: "塔、敌人与操作介绍",
                               icon: "book.fill", color: .orange) {
                        screen = .help
                    }
                    menuButton(title: "设置", subtitle: "音乐 / 音效 / 进度",
                               icon: "gearshape.fill", color: .purple) {
                        screen = .settings
                    }
                }
                .frame(width: 330)
            }
            .padding(36)
        }
    }

    private func menuButton(title: String, subtitle: String, icon: String,
                            color: Color, action: @escaping () -> Void) -> some View {
        Button(action: {
            audio.playSFX("sfx_click", minInterval: 0.05)
            action()
        }) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title2)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title3.bold())
                    Text(subtitle).font(.caption).foregroundColor(.white.opacity(0.75))
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .foregroundColor(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(color.opacity(0.32))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(color.opacity(0.85), lineWidth: 1.5))
            .cornerRadius(16)
        }
        .buttonStyle(.plain)
    }

    // MARK: Levels

    private var levelsView: some View {
        let chapter = GameData.chapters[chapterTab - 1]
        return ZStack {
            BackgroundImage(name: chapter.backgroundName)
            Color.black.opacity(0.48).ignoresSafeArea()
            VStack(spacing: 16) {
                HStack {
                    backButton { screen = .menu }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("选择关卡").font(.largeTitle.bold()).foregroundColor(.white)
                        Text(chapter.subtitle).font(.subheadline).foregroundColor(.white.opacity(0.8))
                    }
                    Spacer()
                    Label("星星 \(progress.totalStars)/90", systemImage: "star.fill")
                        .font(.headline).foregroundColor(.yellow)
                }
                HStack(spacing: 12) {
                    ForEach(GameData.chapters, id: \.index) { item in
                        Button {
                            chapterTab = item.index
                            audio.playSFX("sfx_click", minInterval: 0.05)
                            audio.playMusic(item.musicName)
                        } label: {
                            Text("第\(item.index)章 · \(item.name)")
                                .font(.headline)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(chapterTab == item.index ? Color.cyan.opacity(0.55)
                                            : Color.white.opacity(0.14))
                                .foregroundColor(.white)
                                .cornerRadius(12)
                        }
                        .buttonStyle(.plain)
                    }
                }
                let columns = [GridItem(.adaptive(minimum: 132), spacing: 14)]
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(1...10, id: \.self) { offset in
                        let level = (chapterTab - 1) * 10 + offset
                        levelCard(level: level)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(24)
        }
    }

    private func levelCard(level: Int) -> some View {
        let unlocked = progress.isUnlocked(level)
        let stars = progress.stars[level] ?? 0
        return Button {
            guard unlocked else { return }
            audio.playSFX("sfx_click", minInterval: 0.05)
            screen = .game(level)
        } label: {
            VStack(spacing: 6) {
                HStack {
                    Text("\(level)")
                        .font(.title.bold())
                    if GameData.isBossLevel(level) {
                        Text("母舰")
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.red.opacity(0.75))
                            .cornerRadius(6)
                    }
                    Spacer()
                    if !unlocked {
                        Image(systemName: "lock.fill")
                    }
                }
                Text(GameData.levelName(level))
                    .font(.headline)
                HStack(spacing: 3) {
                    ForEach(1...3, id: \.self) { i in
                        Image(systemName: i <= stars ? "star.fill" : "star")
                            .foregroundColor(i <= stars ? .yellow : .white.opacity(0.45))
                            .font(.caption)
                    }
                }
                Text("\(GameData.waveCount(forLevel: level)) 波")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.75))
            }
            .foregroundColor(.white)
            .padding(12)
            .frame(height: 108)
            .background(unlocked ? Color.white.opacity(0.16) : Color.black.opacity(0.45))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .stroke(unlocked ? Color.cyan.opacity(0.7) : Color.white.opacity(0.2), lineWidth: 1.2))
            .cornerRadius(14)
            .opacity(unlocked ? 1 : 0.65)
        }
        .buttonStyle(.plain)
    }

    // MARK: Help

    private var helpView: some View {
        ZStack {
            BackgroundImage(name: "bg_chapter2")
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 14) {
                HStack {
                    backButton { screen = .menu }
                    Text("玩法说明").font(.largeTitle.bold()).foregroundColor(.white)
                    Spacer()
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        helpSection(title: "怎么玩", lines: [
                            "敌人沿发光路线进攻基地，漏掉敌人会扣生命，生命归零失败。",
                            "先点底部选一种塔，再点地图空地，会显示射程圈，点「建造」确认。",
                            "点已建好的塔可以升级（最高 5 级）或出售（返还 70% 投入）。",
                            "点「开始进攻」放出下一波；守住一波有金币奖励，击杀也有金币。",
                            "右上角可暂停、切换 1/2/3 倍速、开启自动下一波。",
                            "满生命通关得 3 星，生命过半 2 星，险胜 1 星。",
                        ])
                        VStack(alignment: .leading, spacing: 8) {
                            Text("防御塔").font(.title2.bold()).foregroundColor(.cyan)
                            ForEach(TowerKind.allCases) { kind in
                                HStack(spacing: 10) {
                                    Image(systemName: kind.symbol)
                                        .foregroundColor(kind.color)
                                        .frame(width: 26)
                                    Text(kind.name).bold().frame(width: 74, alignment: .leading)
                                    Text("\(kind.cost) 金币").foregroundColor(.yellow)
                                        .frame(width: 76, alignment: .leading)
                                    Text(kind.desc).foregroundColor(.white.opacity(0.85))
                                    Spacer()
                                }
                                .font(.subheadline)
                            }
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("敌人").font(.title2.bold()).foregroundColor(.orange)
                            ForEach(EnemyKind.allCases, id: \.rawValue) { kind in
                                HStack(spacing: 10) {
                                    Circle().fill(kind.color).frame(width: 16, height: 16)
                                    Text(kind.name).bold().frame(width: 74, alignment: .leading)
                                    Text(kind.desc).foregroundColor(.white.opacity(0.85))
                                    Spacer()
                                }
                                .font(.subheadline)
                            }
                        }
                        helpSection(title: "小技巧", lines: [
                            "冰冻塔放在路线拐弯处，减速后其他塔能多打很多下。",
                            "激光塔对母舰和重甲最有效，长时间照射伤害翻倍。",
                            "电弧塔克制成群小怪，重炮塔克制密集地面部队。",
                            "飞行敌人出现后，确保有能打飞行的塔覆盖路线。",
                            "前期别把金币花光，留钱给关键塔升级。",
                        ])
                    }
                    .foregroundColor(.white)
                    .padding(20)
                    .background(Color.black.opacity(0.35))
                    .cornerRadius(18)
                }
            }
            .padding(24)
        }
    }

    private func helpSection(title: String, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title2.bold()).foregroundColor(.cyan)
            ForEach(lines, id: \.self) { line in
                Text("· " + line).font(.subheadline).foregroundColor(.white.opacity(0.9))
            }
        }
    }

    // MARK: Settings

    @State private var confirmReset = false

    private var settingsView: some View {
        ZStack {
            BackgroundImage(name: "bg_chapter3")
            Color.black.opacity(0.52).ignoresSafeArea()
            VStack(spacing: 18) {
                HStack {
                    backButton { screen = .menu }
                    Text("设置").font(.largeTitle.bold()).foregroundColor(.white)
                    Spacer()
                }
                VStack(spacing: 16) {
                    Toggle(isOn: $audio.musicOn) {
                        Label("背景音乐", systemImage: "music.note")
                            .font(.headline)
                    }
                    Toggle(isOn: $audio.soundOn) {
                        Label("音效", systemImage: "speaker.wave.2.fill")
                            .font(.headline)
                    }
                    Divider().background(Color.white.opacity(0.3))
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("游戏进度").font(.headline)
                            Text("已解锁 \(progress.unlockedLevel)/30 关 · 星星 \(progress.totalStars)/90 · 胜利 \(progress.totalWins) 次")
                                .font(.caption).foregroundColor(.white.opacity(0.75))
                        }
                        Spacer()
                        Button(confirmReset ? "确认重置？" : "重置进度") {
                            if confirmReset {
                                progress.resetAll()
                                confirmReset = false
                            } else {
                                confirmReset = true
                            }
                        }
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.red.opacity(0.65))
                        .cornerRadius(12)
                    }
                    Text("星际塔防 v1.0 · 30 关离线游戏，无广告，无内购，不需要网络和任何权限。")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.7))
                }
                .foregroundColor(.white)
                .padding(24)
                .frame(maxWidth: 620)
                .background(Color.black.opacity(0.40))
                .cornerRadius(18)
                Spacer()
            }
            .padding(24)
        }
    }

    private func backButton(action: @escaping () -> Void) -> some View {
        Button {
            audio.playSFX("sfx_click", minInterval: 0.05)
            action()
        } label: {
            Image(systemName: "chevron.left")
                .font(.title3.bold())
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.16))
                .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }
}
