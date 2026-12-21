import AVFoundation
import Foundation

final class AudioManager: ObservableObject {
    static let shared = AudioManager()

    @Published var musicOn: Bool {
        didSet {
            UserDefaults.standard.set(musicOn, forKey: "sg_music")
            if !musicOn {
                musicPlayer?.stop()
            } else if let name = currentMusic {
                playMusic(name, force: true)
            }
        }
    }

    @Published var soundOn: Bool {
        didSet { UserDefaults.standard.set(soundOn, forKey: "sg_sound") }
    }

    private var musicPlayer: AVAudioPlayer?
    private var currentMusic: String?
    private var sfxPlayers: [String: [AVAudioPlayer]] = [:]
    private var sfxIndex: [String: Int] = [:]
    private var lastPlayed: [String: Date] = [:]

    private init() {
        let defaults = UserDefaults.standard
        musicOn = defaults.object(forKey: "sg_music") as? Bool ?? true
        soundOn = defaults.object(forKey: "sg_sound") as? Bool ?? true
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func playMusic(_ name: String, force: Bool = false) {
        guard musicOn else {
            currentMusic = name
            return
        }
        if !force && currentMusic == name && (musicPlayer?.isPlaying ?? false) {
            return
        }
        currentMusic = name
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return }
        musicPlayer?.stop()
        musicPlayer = try? AVAudioPlayer(contentsOf: url)
        musicPlayer?.numberOfLoops = -1
        musicPlayer?.volume = 0.55
        musicPlayer?.prepareToPlay()
        musicPlayer?.play()
    }

    func stopMusic() {
        musicPlayer?.stop()
        currentMusic = nil
    }

    func playSFX(_ name: String, minInterval: Double = 0.07) {
        guard soundOn else { return }
        let now = Date()
        if let last = lastPlayed[name], now.timeIntervalSince(last) < minInterval {
            return
        }
        lastPlayed[name] = now
        var pool = sfxPlayers[name] ?? []
        if pool.isEmpty {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return }
            for _ in 0..<4 {
                if let player = try? AVAudioPlayer(contentsOf: url) {
                    player.volume = 0.8
                    player.prepareToPlay()
                    pool.append(player)
                }
            }
            sfxPlayers[name] = pool
        }
        guard !pool.isEmpty else { return }
        let idx = (sfxIndex[name] ?? 0) % pool.count
        sfxIndex[name] = idx + 1
        let player = pool[idx]
        player.currentTime = 0
        player.play()
    }
}
