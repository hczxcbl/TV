import SwiftUI
import Foundation

struct Tower: Identifiable {
    let id = UUID()
    var kind: TowerKind
    var position: CGPoint
    var level: Int = 1
    var cooldown: Double = 0
    var angle: Double = -Double.pi / 2
    var invested: Int
    var kills: Int = 0
    var focusTarget: UUID? = nil
    var focusTime: Double = 0
    var flash: Double = 0
}

struct Enemy: Identifiable {
    let id = UUID()
    var kind: EnemyKind
    var distance: Double
    var position: CGPoint
    var hp: Double
    var maxHP: Double
    var shield: Double
    var maxShield: Double
    var speed: Double
    var reward: Int
    var slowFactor: Double = 1.0
    var slowUntil: Double = 0
    var healCooldown: Double = 1.0
    var wobble: Double
}

struct Projectile: Identifiable {
    let id = UUID()
    var kind: TowerKind
    var position: CGPoint
    var targetID: UUID
    var speed: Double
    var damage: Double
    var splash: Double
    var towerID: UUID
}

enum EffectKind {
    case beam, lightning, ring, explosion, goldText, leak
}

struct Effect: Identifiable {
    let id = UUID()
    var kind: EffectKind
    var from: CGPoint
    var to: CGPoint
    var radius: Double
    var ttl: Double
    var maxTTL: Double
    var color: Color
    var text: String = ""
}

enum GamePhase {
    case ready, fighting, won, lost
}

final class GameEngine: ObservableObject {
    let level: Int
    let chapter: Chapter
    let track: PathTrack
    let totalWaves: Int

    @Published var frame: Int = 0
    @Published var phase: GamePhase = .ready
    @Published var paused: Bool = false
    @Published var speedMultiplier: Int = 1
    @Published var autoStart: Bool = false
    @Published var message: String = ""

    var gold: Int
    var lives: Int
    let maxLives: Int
    var wave: Int = 0
    var kills: Int = 0
    var earnedGold: Int = 0

    var towers: [Tower] = []
    var enemies: [Enemy] = []
    var projectiles: [Projectile] = []
    var effects: [Effect] = []

    private var spawnQueue: [EnemyKind] = []
    private var spawnTimer: Double = 0
    private var spawnInterval: Double = 0.9
    private var time: Double = 0
    private var messageTimer: Double = 0
    private var autoTimer: Double = 0
    private var timer: Timer?

    var onWin: ((Int) -> Void)?

    init(level: Int) {
        self.level = level
        self.chapter = GameData.chapter(ofLevel: level)
        self.track = PathTrack(points: Field.path(forLevel: level))
        self.totalWaves = GameData.waveCount(forLevel: level)
        self.gold = GameData.startingGold(forLevel: level)
        self.lives = GameData.startingLives(forLevel: level)
        self.maxLives = lives
    }

    var enemiesRemaining: Int { enemies.count + spawnQueue.count }
    var isBossWave: Bool { GameData.isBossLevel(level) && wave == totalWaves }

    func startLoop() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func stopLoop() {
        timer?.invalidate()
        timer = nil
    }

    func showMessage(_ text: String) {
        message = text
        messageTimer = 2.2
    }

    // MARK: Waves

    func startNextWave() {
        guard phase == .ready, wave < totalWaves else { return }
        wave += 1
        phase = .fighting
        spawnQueue = makeWave(wave)
        spawnTimer = 0.2
        spawnInterval = max(0.42, 0.95 - Double(wave) * 0.035 - Double(chapter.index) * 0.05)
        AudioManager.shared.playSFX("sfx_wave", minInterval: 0.3)
        if isBossWave {
            showMessage("母舰来了，集中火力！")
        } else {
            showMessage("第 \(wave) 波进攻")
        }
    }

    private func makeWave(_ wave: Int) -> [EnemyKind] {
        var rng = SeededRNG(seed: UInt64(level * 1000 + wave * 37 + 11))
        let isFinal = wave == totalWaves
        var count = 6 + wave * 2 + chapter.index * 2
        if isFinal { count += 6 }
        var kinds: [EnemyKind] = []
        let pool: [(EnemyKind, Int)] = EnemyKind.allCases
            .filter { $0 != .boss && level >= $0.unlockLevel }
            .map { kind in
                switch kind {
                case .scout: return (kind, max(2, 10 - wave / 2))
                case .runner: return (kind, 5 + wave / 2)
                case .brute: return (kind, 2 + wave / 3)
                case .flyer: return (kind, 3 + wave / 3)
                case .healer: return (kind, 1 + wave / 4)
                case .splitter: return (kind, 3 + wave / 3)
                case .shield: return (kind, 2 + wave / 3)
                case .boss: return (kind, 0)
                }
            }
        let totalWeight = pool.reduce(0) { $0 + $1.1 }
        for _ in 0..<count {
            var roll = rng.int(max(1, totalWeight))
            var chosen: EnemyKind = .scout
            for (kind, weight) in pool {
                if roll < weight {
                    chosen = kind
                    break
                }
                roll -= weight
            }
            kinds.append(chosen)
        }
        if isFinal && GameData.isBossLevel(level) {
            kinds.append(.boss)
        } else if isFinal && level % 5 == 0 {
            kinds.append(.brute)
            kinds.append(.brute)
        }
        return kinds
    }

    private func spawn(_ kind: EnemyKind, atDistance distance: Double = 0) {
        let scale = GameData.hpScale(forLevel: level, wave: max(1, wave))
        let bossBoost = kind == .boss ? pow(1.35, Double(chapter.index - 1)) : 1.0
        let hp = kind.baseHP * scale * bossBoost
        let shield = kind.baseShield * scale * bossBoost
        let reward = Int((Double(kind.reward) * GameData.rewardScale(forLevel: level)).rounded())
        var rng = SeededRNG(seed: UInt64.random(in: 1...UInt64.max))
        let enemy = Enemy(
            kind: kind,
            distance: distance,
            position: track.position(at: distance),
            hp: hp,
            maxHP: hp,
            shield: shield,
            maxShield: shield,
            speed: kind.speed * (0.94 + rng.double() * 0.12),
            reward: reward,
            wobble: rng.double() * Double.pi * 2
        )
        enemies.append(enemy)
    }

    // MARK: Building

    func canBuild(at position: CGPoint) -> String? {
        if position.x < 46 || position.x > Field.width - 46 ||
            position.y < 46 || position.y > Field.height - 46 {
            return "太靠边了，换个位置"
        }
        if Field.distanceToPath(position, path: track.points) < 52 {
            return "不能建在敌人路线上"
        }
        for tower in towers where Field.distance(tower.position, position) < 68 {
            return "离其他塔太近了"
        }
        return nil
    }

    @discardableResult
    func build(kind: TowerKind, at position: CGPoint) -> Bool {
        if let problem = canBuild(at: position) {
            showMessage(problem)
            return false
        }
        guard gold >= kind.cost else {
            showMessage("金币不足，需要 \(kind.cost)")
            return false
        }
        gold -= kind.cost
        towers.append(Tower(kind: kind, position: position, invested: kind.cost))
        effects.append(Effect(kind: .ring, from: position, to: position, radius: 46,
                              ttl: 0.35, maxTTL: 0.35, color: kind.color))
        AudioManager.shared.playSFX("sfx_build", minInterval: 0.1)
        frame += 1
        return true
    }

    func upgrade(towerID: UUID) {
        guard let idx = towers.firstIndex(where: { $0.id == towerID }) else { return }
        let tower = towers[idx]
        guard tower.level < TowerKind.maxLevel else {
            showMessage("已经满级了")
            return
        }
        let cost = tower.kind.upgradeCost(fromLevel: tower.level)
        guard gold >= cost else {
            showMessage("金币不足，升级需要 \(cost)")
            return
        }
        gold -= cost
        towers[idx].level += 1
        towers[idx].invested += cost
        effects.append(Effect(kind: .ring, from: tower.position, to: tower.position, radius: 58,
                              ttl: 0.45, maxTTL: 0.45, color: .yellow))
        AudioManager.shared.playSFX("sfx_upgrade", minInterval: 0.1)
        frame += 1
    }

    func sell(towerID: UUID) {
        guard let idx = towers.firstIndex(where: { $0.id == towerID }) else { return }
        let refund = Int(Double(towers[idx].invested) * 0.7)
        gold += refund
        let pos = towers[idx].position
        towers.remove(at: idx)
        effects.append(Effect(kind: .goldText, from: pos, to: pos, radius: 0,
                              ttl: 0.9, maxTTL: 0.9, color: .yellow, text: "+\(refund)"))
        AudioManager.shared.playSFX("sfx_coin", minInterval: 0.1)
        frame += 1
    }

    // MARK: Update

    private func tick() {
        if paused || phase == .won || phase == .lost {
            return
        }
        let dt = (1.0 / 30.0) * Double(speedMultiplier)
        time += dt
        if messageTimer > 0 {
            messageTimer -= dt
            if messageTimer <= 0 { message = "" }
        }

        if phase == .ready && autoStart && wave < totalWaves {
            autoTimer += dt
            if autoTimer > 1.2 {
                autoTimer = 0
                startNextWave()
            }
        } else {
            autoTimer = 0
        }

        // spawning
        if !spawnQueue.isEmpty {
            spawnTimer -= dt
            if spawnTimer <= 0 {
                spawnTimer = spawnInterval
                spawn(spawnQueue.removeFirst())
            }
        }

        updateEnemies(dt)
        updateTowers(dt)
        updateProjectiles(dt)
        updateEffects(dt)
        enemies.removeAll { $0.hp <= 0 }

        if phase == .fighting && spawnQueue.isEmpty && enemies.isEmpty {
            waveCleared()
        }
        frame += 1
    }

    private func waveCleared() {
        let bonus = 24 + wave * 4 + chapter.index * 6
        gold += bonus
        earnedGold += bonus
        if wave >= totalWaves {
            phase = .won
            let stars = lives >= maxLives ? 3 : (lives >= maxLives / 2 ? 2 : 1)
            AudioManager.shared.playSFX("sfx_victory", minInterval: 0.5)
            onWin?(stars)
        } else {
            phase = .ready
            showMessage("第 \(wave) 波守住，奖励 \(bonus) 金币")
            AudioManager.shared.playSFX("sfx_coin", minInterval: 0.3)
        }
    }

    private func updateEnemies(_ dt: Double) {
        var leaked: [Enemy] = []
        for i in enemies.indices {
            if enemies[i].hp <= 0 { continue }
            let slowed = time < enemies[i].slowUntil
            let factor = slowed ? enemies[i].slowFactor : 1.0
            enemies[i].distance += enemies[i].speed * factor * dt
            enemies[i].position = track.position(at: enemies[i].distance)
            enemies[i].wobble += dt * 6

            if enemies[i].kind == .healer {
                enemies[i].healCooldown -= dt
                if enemies[i].healCooldown <= 0 {
                    enemies[i].healCooldown = 2.0
                    let center = enemies[i].position
                    let healID = enemies[i].id
                    for j in enemies.indices where enemies[j].id != healID && enemies[j].hp > 0 {
                        if Field.distance(enemies[j].position, center) < 130 {
                            enemies[j].hp = min(enemies[j].maxHP,
                                                enemies[j].hp + enemies[j].maxHP * 0.045)
                        }
                    }
                    effects.append(Effect(kind: .ring, from: center, to: center, radius: 130,
                                          ttl: 0.4, maxTTL: 0.4, color: .green))
                }
            }

            if enemies[i].distance >= track.totalLength - 30 {
                leaked.append(enemies[i])
                enemies[i].hp = 0
            }
        }
        for enemy in leaked {
            lives -= enemy.kind.livesDamage
            effects.append(Effect(kind: .leak, from: enemy.position, to: enemy.position,
                                  radius: 54, ttl: 0.6, maxTTL: 0.6, color: .red))
            AudioManager.shared.playSFX("sfx_leak", minInterval: 0.25)
            if lives <= 0 {
                lives = 0
                phase = .lost
                AudioManager.shared.playSFX("sfx_defeat", minInterval: 0.5)
            } else {
                showMessage("\(enemy.kind.name)突破防线，生命 -\(enemy.kind.livesDamage)")
            }
        }
    }

    private func target(for tower: Tower) -> Enemy? {
        let range = tower.kind.range(atLevel: tower.level)
        var best: Enemy?
        for enemy in enemies where enemy.hp > 0 {
            if enemy.kind.isFlying && !tower.kind.canHitFlying { continue }
            if Field.distance(enemy.position, tower.position) <= range {
                if best == nil || enemy.distance > (best?.distance ?? -1) {
                    best = enemy
                }
            }
        }
        return best
    }

    private func updateTowers(_ dt: Double) {
        for i in towers.indices {
            towers[i].cooldown -= dt
            towers[i].flash = max(0, towers[i].flash - dt * 6)
            guard let enemy = target(for: towers[i]) else {
                towers[i].focusTarget = nil
                towers[i].focusTime = 0
                continue
            }
            let dx = Double(enemy.position.x - towers[i].position.x)
            let dy = Double(enemy.position.y - towers[i].position.y)
            towers[i].angle = atan2(dy, dx)
            guard towers[i].cooldown <= 0 else { continue }
            let tower = towers[i]
            towers[i].cooldown = tower.kind.interval(atLevel: tower.level)
            towers[i].flash = 1
            AudioManager.shared.playSFX(tower.kind.sfxName,
                                        minInterval: tower.kind == .machineGun ? 0.16 : 0.12)
            fire(towerIndex: i, at: enemy)
        }
    }

    private func fire(towerIndex: Int, at enemy: Enemy) {
        let tower = towers[towerIndex]
        let damage = tower.kind.damage(atLevel: tower.level)
        switch tower.kind {
        case .machineGun, .missile, .cannon:
            projectiles.append(Projectile(
                kind: tower.kind,
                position: tower.position,
                targetID: enemy.id,
                speed: tower.kind.projectileSpeed,
                damage: damage,
                splash: tower.kind.splash(atLevel: tower.level),
                towerID: tower.id))
        case .laser:
            if tower.focusTarget == enemy.id {
                towers[towerIndex].focusTime += tower.kind.interval(atLevel: tower.level)
            } else {
                towers[towerIndex].focusTarget = enemy.id
                towers[towerIndex].focusTime = 0
            }
            let ramp = 1.0 + min(2.0, towers[towerIndex].focusTime * 0.28)
            effects.append(Effect(kind: .beam, from: tower.position, to: enemy.position,
                                  radius: 3 + Double(tower.level), ttl: 0.09, maxTTL: 0.09,
                                  color: tower.kind.color))
            applyDamage(damage * tower.kind.interval(atLevel: tower.level) * ramp,
                        to: enemy.id, from: tower.kind, towerID: tower.id)
        case .frost:
            let range = tower.kind.range(atLevel: tower.level)
            let slow = max(0.32, 0.58 - 0.05 * Double(tower.level - 1))
            effects.append(Effect(kind: .ring, from: tower.position, to: tower.position,
                                  radius: range, ttl: 0.35, maxTTL: 0.35, color: tower.kind.color))
            let ids = enemies.filter {
                $0.hp > 0 && Field.distance($0.position, tower.position) <= range
            }.map { $0.id }
            for id in ids {
                if let idx = enemies.firstIndex(where: { $0.id == id }) {
                    enemies[idx].slowFactor = slow
                    enemies[idx].slowUntil = time + 2.0
                }
                applyDamage(damage, to: id, from: tower.kind, towerID: tower.id)
            }
        case .arc:
            var current = enemy
            var from = tower.position
            var hitIDs: Set<UUID> = []
            var dmg = damage
            let chainCount = 2 + tower.level
            for _ in 0..<chainCount {
                effects.append(Effect(kind: .lightning, from: from, to: current.position,
                                      radius: 2.5, ttl: 0.16, maxTTL: 0.16, color: tower.kind.color))
                hitIDs.insert(current.id)
                let nextPos = current.position
                applyDamage(dmg, to: current.id, from: tower.kind, towerID: tower.id)
                dmg *= 0.72
                from = nextPos
                var next: Enemy?
                var bestDist = 150.0
                for candidate in enemies where candidate.hp > 0 && !hitIDs.contains(candidate.id) {
                    let d = Field.distance(candidate.position, nextPos)
                    if d < bestDist {
                        bestDist = d
                        next = candidate
                    }
                }
                guard let found = next else { break }
                current = found
            }
        }
    }

    private func updateProjectiles(_ dt: Double) {
        var remaining: [Projectile] = []
        for var projectile in projectiles {
            guard let enemy = enemies.first(where: { $0.id == projectile.targetID && $0.hp > 0 }) else {
                continue
            }
            let dist = Field.distance(projectile.position, enemy.position)
            let step = projectile.speed * dt
            if dist <= max(step, enemy.kind.radius) {
                if projectile.splash > 0 {
                    effects.append(Effect(kind: .explosion, from: enemy.position, to: enemy.position,
                                          radius: projectile.splash, ttl: 0.32, maxTTL: 0.32,
                                          color: projectile.kind.color))
                    AudioManager.shared.playSFX("sfx_explosion", minInterval: 0.18)
                    let ids = enemies.filter {
                        $0.hp > 0 && Field.distance($0.position, enemy.position) <= projectile.splash
                        && (!$0.kind.isFlying || projectile.kind.canHitFlying)
                    }.map { $0.id }
                    for id in ids {
                        applyDamage(projectile.damage, to: id, from: projectile.kind,
                                    towerID: projectile.towerID)
                    }
                } else {
                    applyDamage(projectile.damage, to: enemy.id, from: projectile.kind,
                                towerID: projectile.towerID)
                }
            } else {
                let t = step / dist
                projectile.position = CGPoint(
                    x: projectile.position.x + (enemy.position.x - projectile.position.x) * CGFloat(t),
                    y: projectile.position.y + (enemy.position.y - projectile.position.y) * CGFloat(t))
                remaining.append(projectile)
            }
        }
        projectiles = remaining
    }

    private func applyDamage(_ rawDamage: Double, to enemyID: UUID, from kind: TowerKind, towerID: UUID) {
        guard let idx = enemies.firstIndex(where: { $0.id == enemyID }) else { return }
        if enemies[idx].hp <= 0 { return }
        var armor = enemies[idx].kind.armor
        if kind == .laser || kind == .arc {
            armor *= 0.5
        }
        var damage = rawDamage * (1.0 - armor)
        if enemies[idx].shield > 0 {
            let absorbed = min(enemies[idx].shield, damage)
            enemies[idx].shield -= absorbed
            damage -= absorbed
        }
        enemies[idx].hp -= damage
        if enemies[idx].hp <= 0 {
            let dead = enemies[idx]
            kills += 1
            gold += dead.reward
            earnedGold += dead.reward
            if let tIdx = towers.firstIndex(where: { $0.id == towerID }) {
                towers[tIdx].kills += 1
            }
            effects.append(Effect(kind: .explosion, from: dead.position, to: dead.position,
                                  radius: dead.kind.radius * 1.9, ttl: 0.35, maxTTL: 0.35,
                                  color: dead.kind.color))
            effects.append(Effect(kind: .goldText, from: dead.position, to: dead.position,
                                  radius: 0, ttl: 0.8, maxTTL: 0.8, color: .yellow,
                                  text: "+\(dead.reward)"))
            if dead.kind == .boss || dead.kind == .brute {
                AudioManager.shared.playSFX("sfx_explosion", minInterval: 0.15)
            }
            if dead.kind == .splitter {
                spawn(.scout, atDistance: max(0, dead.distance - 26))
                spawn(.scout, atDistance: max(0, dead.distance - 58))
                // splitter children are weaker/faster
                let n = enemies.count
                if n >= 2 {
                    enemies[n - 1].hp *= 0.55
                    enemies[n - 1].maxHP *= 0.55
                    enemies[n - 2].hp *= 0.55
                    enemies[n - 2].maxHP *= 0.55
                }
            }
        }
    }

    private func updateEffects(_ dt: Double) {
        for i in effects.indices {
            effects[i].ttl -= dt
        }
        effects.removeAll { $0.ttl <= 0 }
    }

    var starsEarned: Int {
        guard phase == .won else { return 0 }
        return lives >= maxLives ? 3 : (lives >= maxLives / 2 ? 2 : 1)
    }
}
