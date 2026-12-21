import SwiftUI
import UIKit

struct GameView: View {
    let level: Int
    let onNavigate: (Int?) -> Void
    @State private var session: Int = 0

    var body: some View {
        BattleView(level: level, onNavigate: onNavigate) {
            session += 1
        }
        .id(session)
    }
}

private struct BattleView: View {
    let level: Int
    let onNavigate: (Int?) -> Void
    let onRetry: () -> Void

    @EnvironmentObject var progress: ProgressStore
    @EnvironmentObject var audio: AudioManager
    @StateObject private var engine: GameEngine
    @State private var selectedShop: TowerKind? = .machineGun
    @State private var ghost: CGPoint? = nil
    @State private var selectedTowerID: UUID? = nil
    @State private var recordedWin = false

    init(level: Int, onNavigate: @escaping (Int?) -> Void, onRetry: @escaping () -> Void) {
        self.level = level
        self.onNavigate = onNavigate
        self.onRetry = onRetry
        _engine = StateObject(wrappedValue: GameEngine(level: level))
    }

    var body: some View {
        let _ = engine.frame
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                hud
                mapView
                bottomPanel
            }
            if engine.paused && engine.phase != .won && engine.phase != .lost {
                pauseOverlay
            }
            if engine.phase == .won || engine.phase == .lost {
                resultOverlay
            }
        }
        .onAppear {
            engine.onWin = { stars in
                if !recordedWin {
                    recordedWin = true
                    progress.recordWin(level: level, starCount: stars)
                }
            }
            audio.playMusic(engine.chapter.musicName)
            engine.startLoop()
        }
        .onDisappear {
            engine.stopLoop()
        }
    }

    // MARK: HUD

    private var hud: some View {
        HStack(spacing: 12) {
            Button {
                exitToLevels()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline.bold())
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.14))
                    .cornerRadius(10)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("第 \(level) 关 · \(GameData.levelName(level))")
                    .font(.headline.bold())
                Text(engine.chapter.name)
                    .font(.caption)
                    .foregroundColor(.cyan)
            }
            hudStat(icon: "dollarsign.circle.fill", color: .yellow, text: "\(engine.gold)")
            hudStat(icon: "heart.fill", color: .red, text: "\(engine.lives)/\(engine.maxLives)")
            hudStat(icon: "waveform.path.ecg", color: .orange,
                    text: "波 \(min(engine.wave + (engine.phase == .ready ? 1 : 0), engine.totalWaves))/\(engine.totalWaves)")
            if engine.phase == .fighting {
                hudStat(icon: "ant.fill", color: .pink, text: "剩余 \(engine.enemiesRemaining)")
            }
            Spacer()
            if !engine.message.isEmpty {
                Text(engine.message)
                    .font(.subheadline.bold())
                    .foregroundColor(.yellow)
                    .lineLimit(1)
            }
            Toggle(isOn: $engine.autoStart) {
                Text("自动").font(.caption.bold())
            }
            .toggleStyle(.button)
            .tint(.cyan)
            Button {
                engine.speedMultiplier = engine.speedMultiplier >= 3 ? 1 : engine.speedMultiplier + 1
                audio.playSFX("sfx_click", minInterval: 0.05)
            } label: {
                Text("\(engine.speedMultiplier)x")
                    .font(.headline.bold())
                    .frame(width: 46, height: 38)
                    .background(Color.white.opacity(0.14))
                    .cornerRadius(10)
            }
            Button {
                engine.paused.toggle()
                audio.playSFX("sfx_click", minInterval: 0.05)
            } label: {
                Image(systemName: engine.paused ? "play.fill" : "pause.fill")
                    .frame(width: 42, height: 38)
                    .background(Color.white.opacity(0.14))
                    .cornerRadius(10)
            }
            if engine.phase == .ready {
                Button {
                    engine.startNextWave()
                } label: {
                    Label(engine.wave == 0 ? "开始进攻" : "下一波", systemImage: "flag.fill")
                        .font(.headline.bold())
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(Color.green.opacity(0.75))
                        .cornerRadius(11)
                }
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color(red: 0.04, green: 0.07, blue: 0.16))
    }

    private func hudStat(icon: String, color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).foregroundColor(color)
            Text(text).font(.headline.bold())
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.10))
        .cornerRadius(9)
    }

    private func exitToLevels() {
        engine.stopLoop()
        audio.playMusic("music_chapter1")
        onNavigate(nil)
    }

    // MARK: Map

    private var mapView: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / Field.width, geo.size.height / Field.height)
            let offsetX = (geo.size.width - Field.width * scale) / 2
            let offsetY = (geo.size.height - Field.height * scale) / 2
            ZStack {
                BackgroundImage(name: engine.chapter.backgroundName, fullScreen: false)
                Color.black.opacity(0.28)
                Canvas { context, _ in
                    var ctx = context
                    ctx.translateBy(x: offsetX, y: offsetY)
                    ctx.scaleBy(x: scale, y: scale)
                    drawScene(ctx)
                }
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onEnded { value in
                                let moved = hypot(value.translation.width, value.translation.height)
                                guard moved < 14 else { return }
                                let point = CGPoint(
                                    x: (value.location.x - offsetX) / scale,
                                    y: (value.location.y - offsetY) / scale)
                                handleTap(at: point)
                            }
                    )
                if let ghostPos = ghost, let kind = selectedShop {
                    placementBar(kind: kind, position: ghostPos)
                }
            }
            .clipped()
        }
    }

    private func handleTap(at point: CGPoint) {
        guard engine.phase != .won && engine.phase != .lost else { return }
        // Tap existing tower first
        if let tower = engine.towers.min(by: {
            Field.distance($0.position, point) < Field.distance($1.position, point)
        }), Field.distance(tower.position, point) < 46 {
            selectedTowerID = tower.id
            ghost = nil
            audio.playSFX("sfx_click", minInterval: 0.05)
            return
        }
        if selectedShop != nil {
            ghost = point
            selectedTowerID = nil
            if let problem = engine.canBuild(at: point) {
                engine.showMessage(problem)
            }
        } else {
            selectedTowerID = nil
            ghost = nil
        }
    }

    private func placementBar(kind: TowerKind, position: CGPoint) -> some View {
        let problem = engine.canBuild(at: position)
        let affordable = engine.gold >= kind.cost
        return VStack {
            Spacer()
            HStack(spacing: 12) {
                Image(systemName: kind.symbol).foregroundColor(kind.color)
                Text("\(kind.name) · \(kind.cost) 金币 · 射程 \(Int(kind.range(atLevel: 1)))")
                    .font(.headline.bold())
                if let problem = problem {
                    Text(problem).font(.subheadline).foregroundColor(.red)
                } else if !affordable {
                    Text("金币不足").font(.subheadline).foregroundColor(.red)
                }
                Button("取消") {
                    ghost = nil
                }
                .font(.headline)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.18))
                .cornerRadius(10)
                Button("建造") {
                    if engine.build(kind: kind, at: position) {
                        ghost = nil
                    }
                }
                .font(.headline.bold())
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(problem == nil && affordable ? Color.green.opacity(0.8)
                            : Color.gray.opacity(0.6))
                .cornerRadius(10)
                .disabled(problem != nil || !affordable)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.black.opacity(0.72))
            .cornerRadius(14)
            .padding(.bottom, 10)
        }
    }

    // MARK: Bottom panel

    @ViewBuilder
    private var bottomPanel: some View {
        if let towerID = selectedTowerID,
           let tower = engine.towers.first(where: { $0.id == towerID }) {
            selectedTowerPanel(tower)
        } else {
            shopPanel
        }
    }

    private var shopPanel: some View {
        HStack(spacing: 10) {
            ForEach(TowerKind.allCases) { kind in
                let selected = selectedShop == kind
                let affordable = engine.gold >= kind.cost
                Button {
                    selectedShop = selected ? nil : kind
                    selectedTowerID = nil
                    audio.playSFX("sfx_click", minInterval: 0.05)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: kind.symbol)
                            .font(.title3)
                            .foregroundColor(kind.color)
                        Text(kind.name).font(.subheadline.bold())
                        Text("\(kind.cost) 金币")
                            .font(.caption.bold())
                            .foregroundColor(affordable ? .yellow : .red)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(selected ? kind.color.opacity(0.35) : Color.white.opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius: 13)
                        .stroke(selected ? kind.color : Color.white.opacity(0.18),
                                lineWidth: selected ? 2 : 1))
                    .cornerRadius(13)
                    .opacity(affordable ? 1 : 0.55)
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(red: 0.04, green: 0.07, blue: 0.16))
    }

    private func selectedTowerPanel(_ tower: Tower) -> some View {
        let kind = tower.kind
        let isMax = tower.level >= TowerKind.maxLevel
        let upgradeCost = isMax ? 0 : kind.upgradeCost(fromLevel: tower.level)
        return HStack(spacing: 16) {
            Image(systemName: kind.symbol)
                .font(.largeTitle)
                .foregroundColor(kind.color)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(kind.name) · \(tower.level) 级\(isMax ? "（满级）" : "")")
                    .font(.headline.bold())
                Text(kind == .laser
                     ? "伤害 \(Int(kind.damage(atLevel: tower.level)))/秒 · 射程 \(Int(kind.range(atLevel: tower.level))) · 击杀 \(tower.kills)"
                     : "伤害 \(Int(kind.damage(atLevel: tower.level))) · 射程 \(Int(kind.range(atLevel: tower.level))) · 击杀 \(tower.kills)")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.8))
            }
            Spacer()
            Button {
                engine.upgrade(towerID: tower.id)
            } label: {
                Label(isMax ? "已满级" : "升级 \(upgradeCost)", systemImage: "arrow.up.circle.fill")
                    .font(.headline.bold())
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(!isMax && engine.gold >= upgradeCost
                                ? Color.green.opacity(0.75) : Color.gray.opacity(0.55))
                    .cornerRadius(12)
            }
            .disabled(isMax || engine.gold < upgradeCost)
            Button {
                engine.sell(towerID: tower.id)
                selectedTowerID = nil
            } label: {
                Label("出售 +\(Int(Double(tower.invested) * 0.7))", systemImage: "dollarsign.circle.fill")
                    .font(.headline.bold())
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Color.orange.opacity(0.75))
                    .cornerRadius(12)
            }
            Button {
                selectedTowerID = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.headline.bold())
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.14))
                    .cornerRadius(11)
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(red: 0.04, green: 0.07, blue: 0.16))
    }

    // MARK: Overlays

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("已暂停").font(.largeTitle.bold())
                Button("继续游戏") { engine.paused = false }
                    .font(.headline.bold())
                    .padding(.horizontal, 28).padding(.vertical, 13)
                    .background(Color.green.opacity(0.8)).cornerRadius(13)
                Button("重新开始本关") { onRetry() }
                    .font(.headline)
                    .padding(.horizontal, 28).padding(.vertical, 13)
                    .background(Color.white.opacity(0.18)).cornerRadius(13)
                Button("返回选关") { exitToLevels() }
                    .font(.headline)
                    .padding(.horizontal, 28).padding(.vertical, 13)
                    .background(Color.white.opacity(0.18)).cornerRadius(13)
            }
            .foregroundColor(.white)
            .padding(30)
            .background(Color.black.opacity(0.65))
            .cornerRadius(20)
        }
    }

    private var resultOverlay: some View {
        let won = engine.phase == .won
        return ZStack {
            Color.black.opacity(0.58).ignoresSafeArea()
            VStack(spacing: 16) {
                Text(won ? "胜利！" : "防线被突破")
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundColor(won ? .yellow : .red)
                if won {
                    HStack(spacing: 8) {
                        ForEach(1...3, id: \.self) { i in
                            Image(systemName: i <= engine.starsEarned ? "star.fill" : "star")
                                .font(.largeTitle)
                                .foregroundColor(i <= engine.starsEarned ? .yellow : .white.opacity(0.4))
                        }
                    }
                }
                Text("击杀 \(engine.kills) · 获得金币 \(engine.earnedGold) · 剩余生命 \(engine.lives)")
                    .font(.headline)
                    .foregroundColor(.white.opacity(0.9))
                HStack(spacing: 14) {
                    Button("返回选关") { exitToLevels() }
                        .font(.headline)
                        .padding(.horizontal, 22).padding(.vertical, 12)
                        .background(Color.white.opacity(0.18)).cornerRadius(12)
                    Button("再来一次") { onRetry() }
                        .font(.headline)
                        .padding(.horizontal, 22).padding(.vertical, 12)
                        .background(Color.cyan.opacity(0.65)).cornerRadius(12)
                    if won && level < GameData.totalLevels {
                        Button("下一关") {
                            engine.stopLoop()
                            onNavigate(level + 1)
                        }
                        .font(.headline.bold())
                        .padding(.horizontal, 26).padding(.vertical, 12)
                        .background(Color.green.opacity(0.8)).cornerRadius(12)
                    }
                }
                .foregroundColor(.white)
            }
            .padding(32)
            .background(Color.black.opacity(0.68))
            .cornerRadius(22)
        }
    }

    // MARK: Canvas drawing

    private func drawScene(_ context: GraphicsContext) {
        var ctx = context
        // grid dots
        var dotPath = Path()
        var gx = 80.0
        while gx < Field.width {
            var gy = 80.0
            while gy < Field.height {
                dotPath.addEllipse(in: CGRect(x: gx - 2, y: gy - 2, width: 4, height: 4))
                gy += 80
            }
            gx += 80
        }
        ctx.fill(dotPath, with: .color(.white.opacity(0.10)))

        // path
        var pathLine = Path()
        pathLine.move(to: engine.track.points[0])
        for point in engine.track.points.dropFirst() {
            pathLine.addLine(to: point)
        }
        ctx.stroke(pathLine, with: .color(Color(red: 0.05, green: 0.10, blue: 0.28).opacity(0.92)),
                   style: StrokeStyle(lineWidth: 58, lineCap: .round, lineJoin: .round))
        ctx.stroke(pathLine, with: .color(Color(red: 0.16, green: 0.30, blue: 0.62).opacity(0.92)),
                   style: StrokeStyle(lineWidth: 46, lineCap: .round, lineJoin: .round))
        ctx.stroke(pathLine, with: .color(.cyan.opacity(0.55)),
                   style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [16, 14]))

        drawPortalAndBase(ctx)

        // placement ghost + range
        if let ghostPos = ghost, let kind = selectedShop {
            let valid = engine.canBuild(at: ghostPos) == nil && engine.gold >= kind.cost
            let range = kind.range(atLevel: 1)
            let circle = Path(ellipseIn: CGRect(x: ghostPos.x - range, y: ghostPos.y - range,
                                                 width: range * 2, height: range * 2))
            ctx.fill(circle, with: .color((valid ? Color.green : Color.red).opacity(0.13)))
            ctx.stroke(circle, with: .color((valid ? Color.green : Color.red).opacity(0.8)),
                       style: StrokeStyle(lineWidth: 2.5, dash: [10, 8]))
            drawTower(ctx, kind: kind, position: ghostPos, level: 1,
                      angle: -Double.pi / 2, flash: 0, alpha: 0.75)
        }

        // selected tower range
        if let towerID = selectedTowerID,
           let tower = engine.towers.first(where: { $0.id == towerID }) {
            let range = tower.kind.range(atLevel: tower.level)
            let circle = Path(ellipseIn: CGRect(x: tower.position.x - range,
                                                 y: tower.position.y - range,
                                                 width: range * 2, height: range * 2))
            ctx.fill(circle, with: .color(tower.kind.color.opacity(0.12)))
            ctx.stroke(circle, with: .color(tower.kind.color.opacity(0.85)),
                       style: StrokeStyle(lineWidth: 2.5, dash: [10, 8]))
        }

        for tower in engine.towers {
            drawTower(ctx, kind: tower.kind, position: tower.position, level: tower.level,
                      angle: tower.angle, flash: tower.flash, alpha: 1)
        }
        for enemy in engine.enemies where enemy.hp > 0 {
            drawEnemy(ctx, enemy)
        }
        for projectile in engine.projectiles {
            let r: Double = projectile.kind == .cannon ? 8 : (projectile.kind == .missile ? 7 : 4.5)
            let circle = Path(ellipseIn: CGRect(x: projectile.position.x - r,
                                                 y: projectile.position.y - r,
                                                 width: r * 2, height: r * 2))
            ctx.fill(circle, with: .color(projectile.kind.color))
            ctx.fill(Path(ellipseIn: CGRect(x: projectile.position.x - r * 0.45,
                                             y: projectile.position.y - r * 0.45,
                                             width: r * 0.9, height: r * 0.9)),
                     with: .color(.white))
        }
        for effect in engine.effects {
            drawEffect(ctx, effect)
        }
    }

    private func drawPortalAndBase(_ ctx: GraphicsContext) {
        var context = ctx
        let start = engine.track.points[1]
        let portalCenter = CGPoint(x: 42, y: engine.track.points[0].y)
        _ = start
        for i in 0..<3 {
            let r = 34.0 - Double(i) * 9
            let circle = Path(ellipseIn: CGRect(x: portalCenter.x - r, y: portalCenter.y - r,
                                                 width: r * 2, height: r * 2))
            context.stroke(circle, with: .color(Color.purple.opacity(0.9 - Double(i) * 0.22)),
                           lineWidth: 5)
        }
        context.draw(Text("入口").font(.system(size: 20, weight: .bold)).foregroundColor(.white),
                     at: CGPoint(x: portalCenter.x, y: portalCenter.y + 52))

        let endY = engine.track.points.last?.y ?? 360
        let baseRect = CGRect(x: Field.width - 86, y: endY - 52, width: 72, height: 104)
        context.fill(Path(roundedRect: baseRect, cornerRadius: 12),
                     with: .color(Color(red: 0.10, green: 0.35, blue: 0.55)))
        context.stroke(Path(roundedRect: baseRect, cornerRadius: 12),
                       with: .color(.cyan), lineWidth: 3)
        context.draw(Text("基地").font(.system(size: 22, weight: .bold)).foregroundColor(.white),
                     at: CGPoint(x: baseRect.midX, y: baseRect.midY))
    }

    private func drawTower(_ ctx: GraphicsContext, kind: TowerKind, position: CGPoint,
                           level: Int, angle: Double, flash: Double, alpha: Double) {
        var context = ctx
        context.opacity = alpha
        // platform
        let platform = Path(roundedRect: CGRect(x: position.x - 30, y: position.y - 30,
                                                width: 60, height: 60), cornerRadius: 14)
        context.fill(platform, with: .color(Color(red: 0.10, green: 0.14, blue: 0.26)))
        context.stroke(platform, with: .color(kind.color.opacity(0.9)), lineWidth: 2.5)
        // barrel
        let barrelLength = 34.0 + Double(level) * 3
        let tip = CGPoint(x: position.x + CGFloat(cos(angle) * barrelLength),
                          y: position.y + CGFloat(sin(angle) * barrelLength))
        var barrel = Path()
        barrel.move(to: position)
        barrel.addLine(to: tip)
        context.stroke(barrel, with: .color(kind.color),
                       style: StrokeStyle(lineWidth: kind == .cannon ? 13 : 8, lineCap: .round))
        if flash > 0.3 {
            let r = 9.0 * flash
            context.fill(Path(ellipseIn: CGRect(x: tip.x - r, y: tip.y - r,
                                                width: r * 2, height: r * 2)),
                         with: .color(.yellow.opacity(0.9)))
        }
        // dome
        let domeR = 19.0 + Double(level) * 1.6
        context.fill(Path(ellipseIn: CGRect(x: position.x - domeR, y: position.y - domeR,
                                            width: domeR * 2, height: domeR * 2)),
                     with: .color(kind.color))
        context.fill(Path(ellipseIn: CGRect(x: position.x - domeR * 0.45,
                                            y: position.y - domeR * 0.45,
                                            width: domeR * 0.9, height: domeR * 0.9)),
                     with: .color(.white.opacity(0.85)))
        // level pips
        for i in 0..<level {
            let px = position.x + CGFloat(Double(i) - Double(level - 1) / 2) * 13
            context.fill(Path(ellipseIn: CGRect(x: px - 4, y: position.y + 34,
                                                width: 8, height: 8)),
                         with: .color(.yellow))
        }
    }

    private func drawEnemy(_ ctx: GraphicsContext, _ enemy: Enemy) {
        var context = ctx
        let pos = enemy.position
        let r = enemy.kind.radius
        let bob = CGFloat(sin(enemy.wobble) * 2.5)
        let center = CGPoint(x: pos.x, y: pos.y + bob)
        // shadow
        context.fill(Path(ellipseIn: CGRect(x: pos.x - r * 0.9, y: pos.y + r * 0.75,
                                            width: r * 1.8, height: r * 0.45)),
                     with: .color(.black.opacity(0.35)))

        switch enemy.kind {
        case .flyer:
            var wing = Path()
            wing.move(to: CGPoint(x: center.x - r * 1.7, y: center.y + 4))
            wing.addLine(to: CGPoint(x: center.x, y: center.y - r * 0.7))
            wing.addLine(to: CGPoint(x: center.x + r * 1.7, y: center.y + 4))
            wing.addLine(to: CGPoint(x: center.x, y: center.y + r * 0.5))
            wing.closeSubpath()
            context.fill(wing, with: .color(enemy.kind.color.opacity(0.85)))
        case .boss:
            for i in 0..<8 {
                let a = Double(i) / 8 * Double.pi * 2 + enemy.wobble * 0.15
                var spike = Path()
                spike.move(to: CGPoint(x: center.x + CGFloat(cos(a) * r * 0.8),
                                       y: center.y + CGFloat(sin(a) * r * 0.8)))
                spike.addLine(to: CGPoint(x: center.x + CGFloat(cos(a) * r * 1.45),
                                          y: center.y + CGFloat(sin(a) * r * 1.45)))
                context.stroke(spike, with: .color(enemy.kind.color),
                               style: StrokeStyle(lineWidth: 7, lineCap: .round))
            }
        default:
            break
        }

        context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r,
                                            width: r * 2, height: r * 2)),
                     with: .color(enemy.kind.color))
        context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r,
                                              width: r * 2, height: r * 2)),
                       with: .color(.white.opacity(0.75)), lineWidth: 2)
        // core / eyes
        context.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.38, y: center.y - r * 0.38,
                                            width: r * 0.76, height: r * 0.76)),
                     with: .color(.black.opacity(0.45)))
        context.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.18, y: center.y - r * 0.18,
                                            width: r * 0.36, height: r * 0.36)),
                     with: .color(.white))

        if enemy.kind == .healer {
            var cross = Path()
            cross.addRect(CGRect(x: center.x - 3, y: center.y - 11, width: 6, height: 22))
            cross.addRect(CGRect(x: center.x - 11, y: center.y - 3, width: 22, height: 6))
            context.fill(cross, with: .color(.white))
        }
        if enemy.kind == .splitter {
            for dx in [-0.42, 0.42] {
                context.fill(Path(ellipseIn: CGRect(x: center.x + CGFloat(dx * r) - 5,
                                                    y: center.y - 5, width: 10, height: 10)),
                             with: .color(.white.opacity(0.9)))
            }
        }
        if enemy.shield > 0 {
            let sr = r + 7
            context.stroke(Path(ellipseIn: CGRect(x: center.x - sr, y: center.y - sr,
                                                  width: sr * 2, height: sr * 2)),
                           with: .color(.cyan.opacity(0.85)), lineWidth: 3)
        }
        if enemy.slowFactor < 1 {
            context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r,
                                                width: r * 2, height: r * 2)),
                         with: .color(.cyan.opacity(0.30)))
        }

        // HP bar
        let barW = max(42.0, r * 2.1)
        let barX = center.x - barW / 2
        let barY = center.y - r - 17
        context.fill(Path(roundedRect: CGRect(x: barX, y: barY, width: barW, height: 7),
                          cornerRadius: 3),
                     with: .color(.black.opacity(0.65)))
        let hpFrac = max(0, min(1, enemy.hp / enemy.maxHP))
        context.fill(Path(roundedRect: CGRect(x: barX, y: barY, width: barW * hpFrac, height: 7),
                          cornerRadius: 3),
                     with: .color(hpFrac > 0.45 ? .green : (hpFrac > 0.2 ? .orange : .red)))
        if enemy.maxShield > 0 {
            let sFrac = max(0, min(1, enemy.shield / enemy.maxShield))
            context.fill(Path(roundedRect: CGRect(x: barX, y: barY - 8, width: barW * sFrac, height: 5),
                              cornerRadius: 2),
                         with: .color(.cyan))
        }
        if enemy.kind == .boss {
            context.draw(Text("母舰").font(.system(size: 20, weight: .bold))
                .foregroundColor(.white),
                         at: CGPoint(x: center.x, y: barY - 22))
        }
    }

    private func drawEffect(_ ctx: GraphicsContext, _ effect: Effect) {
        var context = ctx
        let frac = effect.maxTTL > 0 ? max(0, effect.ttl / effect.maxTTL) : 0
        switch effect.kind {
        case .beam:
            var line = Path()
            line.move(to: effect.from)
            line.addLine(to: effect.to)
            context.stroke(line, with: .color(effect.color.opacity(0.9)),
                           style: StrokeStyle(lineWidth: effect.radius, lineCap: .round))
            context.stroke(line, with: .color(.white.opacity(0.85)),
                           style: StrokeStyle(lineWidth: max(1, effect.radius * 0.4), lineCap: .round))
        case .lightning:
            var line = Path()
            line.move(to: effect.from)
            let segments = 5
            for i in 1..<segments {
                let t = Double(i) / Double(segments)
                let mid = CGPoint(
                    x: effect.from.x + (effect.to.x - effect.from.x) * CGFloat(t),
                    y: effect.from.y + (effect.to.y - effect.from.y) * CGFloat(t))
                let jitter = CGFloat(sin(Double(i) * 12.9898 + Double(effect.from.x)) * 13)
                line.addLine(to: CGPoint(x: mid.x + jitter, y: mid.y - jitter))
            }
            line.addLine(to: effect.to)
            context.stroke(line, with: .color(effect.color.opacity(frac)),
                           style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
            context.stroke(line, with: .color(.white.opacity(frac * 0.9)),
                           style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
        case .ring:
            let r = effect.radius * (1.15 - 0.15 * frac)
            context.stroke(Path(ellipseIn: CGRect(x: effect.from.x - r, y: effect.from.y - r,
                                                  width: r * 2, height: r * 2)),
                           with: .color(effect.color.opacity(frac * 0.8)), lineWidth: 3.5)
        case .explosion:
            let r = effect.radius * (1.25 - 0.55 * frac)
            context.fill(Path(ellipseIn: CGRect(x: effect.from.x - r, y: effect.from.y - r,
                                                width: r * 2, height: r * 2)),
                         with: .color(effect.color.opacity(frac * 0.55)))
            context.fill(Path(ellipseIn: CGRect(x: effect.from.x - r * 0.5,
                                                y: effect.from.y - r * 0.5,
                                                width: r, height: r)),
                         with: .color(.yellow.opacity(frac * 0.8)))
        case .goldText:
            let rise = (1 - frac) * 44
            context.draw(Text(effect.text)
                .font(.system(size: 21, weight: .bold))
                .foregroundColor(effect.color.opacity(frac)),
                         at: CGPoint(x: effect.from.x, y: effect.from.y - 26 - rise))
        case .leak:
            let r = effect.radius * (1.3 - 0.3 * frac)
            context.stroke(Path(ellipseIn: CGRect(x: effect.from.x - r, y: effect.from.y - r,
                                                  width: r * 2, height: r * 2)),
                           with: .color(.red.opacity(frac)), lineWidth: 5)
        }
    }
}
