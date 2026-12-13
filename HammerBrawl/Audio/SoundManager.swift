import AVFoundation
import CoreHaptics
import UIKit

/// Procedural arcade sound synthesizer, looping forge battle music engine, & iOS tactile haptics manager.
/// Performs all AVAudioSession setup, waveform synthesis, and AVAudioEngine playback on a dedicated
/// background queue so the main UI thread never hangs or stalls.
public final class SoundManager: @unchecked Sendable {
    public static let shared = SoundManager()

    private let audioQueue = DispatchQueue(label: "com.hammerbrawl.audio", qos: .userInitiated)
    private let muteLock = NSLock()

    // Protected by muteLock for instant, non-blocking main-thread reads (never stalls during synthesis!)
    private var _isSFXMuted: Bool = false
    private var _isMusicMuted: Bool = false
    private var isMusicIntendedPlaying = false
    private var isIntenseMusic = false
    private var currentMusicTheme: ArenaTheme = .neon

    private let engine = AVAudioEngine()
    private let sfxNodes: [AVAudioPlayerNode]
    private let musicNode = AVAudioPlayerNode()
    private var nextNodeIndex: Int = 0
    private var buffers: [SFX: AVAudioPCMBuffer] = [:]
    private var musicCache: [String: AVAudioPCMBuffer] = [:]
    private let format: AVAudioFormat
    private var isAudioReady = false
    private var observers: [NSObjectProtocol] = []

    // CoreHaptics engine + UIKit haptics fallback (always touched on MainActor)
    @MainActor private var hapticEngine: CHHapticEngine?
    @MainActor private var hapticsPrepared = false
    @MainActor private lazy var lightImpact = UIImpactFeedbackGenerator(style: .light)
    @MainActor private lazy var mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    @MainActor private lazy var heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    @MainActor private lazy var rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    @MainActor private lazy var notifier = UINotificationFeedbackGenerator()

    public enum SFX: CaseIterable, Sendable {
        case swing
        case heavySwing
        case hit
        case clash
        case wallSlam
        case groundPound
        case barricadeHit
        case barricadeBreak
        case pickupCollect
        case eliminated
        case finalDuel
        case jumpPad
        case dash
        case land
        case countdown
        case roundStart
        case victory
        case seriesVictory
        case jump
        case fireRoar
        case lightningZap
        case waterSurge
        case windWhoosh
        case voidDrop
        case crownPickup
        case emotePop
        case stormWarning
        case ultimateCast
        case hazardWarning
        case perfectParry
        case spectatorCheer
        case crowdGasp
        case crowdCheer
        case crowdRoar
        case portalWarp
        case mushroomBoing
        case bridgeCrumble
    }

    public var isSFXMuted: Bool {
        get {
            muteLock.lock()
            let val = _isSFXMuted
            muteLock.unlock()
            return val
        }
        set {
            muteLock.lock()
            _isSFXMuted = newValue
            muteLock.unlock()
        }
    }

    public var isMusicMuted: Bool {
        get {
            muteLock.lock()
            let val = _isMusicMuted
            muteLock.unlock()
            return val
        }
        set {
            muteLock.lock()
            _isMusicMuted = newValue
            muteLock.unlock()
            audioQueue.async { [weak self] in
                guard let self else { return }
                if newValue {
                    self.musicNode.stop()
                } else if self.isMusicIntendedPlaying {
                    self.startMusicOnQueue(theme: self.currentMusicTheme, intense: self.isIntenseMusic)
                }
            }
        }
    }

    private init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        self.sfxNodes = (0..<8).map { _ in AVAudioPlayerNode() }
        registerAudioLifecycleObservers()

        // Pre-build graph & synthesize buffers off the main thread for instant app launch
        audioQueue.async { [weak self] in
            self?.setupAudioGraphAndBuffers()
        }
    }

    deinit {
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    private func registerAudioLifecycleObservers() {
        let nc = NotificationCenter.default
        observers.append(
            nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
                let typeVal = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                self?.audioQueue.async {
                    guard let self, let typeVal, let type = AVAudioSession.InterruptionType(rawValue: typeVal) else { return }
                    switch type {
                    case .began:
                        self.musicNode.pause()
                        if self.engine.isRunning { self.engine.pause() }
                    case .ended:
                        self.recoverAudioEngineOnQueue()
                    @unknown default:
                        break
                    }
                }
            }
        )
        observers.append(
            nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { [weak self] _ in
                self?.audioQueue.async {
                    self?.recoverAudioEngineOnQueue()
                }
            }
        )
        observers.append(
            nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
                self?.audioQueue.async {
                    self?.recoverAudioEngineOnQueue()
                }
            }
        )
    }

    private func recoverAudioEngineOnQueue() {
        guard isAudioReady else { return }
        ensureEngineRunningOnQueue()
        if engine.isRunning && isMusicIntendedPlaying && !isMusicMuted {
            startMusicOnQueue(theme: currentMusicTheme, intense: isIntenseMusic)
        }
    }

    public func startMusic(intense: Bool = false) {
        startMusic(theme: currentMusicTheme, intense: intense)
    }

    public func startMusic(theme: ArenaTheme, intense: Bool = false) {
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.currentMusicTheme = theme
            self.isMusicIntendedPlaying = true
            self.isIntenseMusic = intense
            guard !self.isMusicMuted else { return }
            self.startMusicOnQueue(theme: theme, intense: intense)
        }
    }

    public func stopMusic() {
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.isMusicIntendedPlaying = false
            self.musicNode.stop()
        }
    }

    public func play(_ sfx: SFX, haptic: Bool = true, pan: Float = 0.0) {
        if haptic {
            Task { @MainActor [weak self] in
                self?.triggerHaptic(for: sfx)
            }
        }
        let clampedPan = max(-0.85, min(0.85, pan))
        audioQueue.async { [weak self] in
            guard let self, self.isAudioReady, !self.isSFXMuted else { return }
            guard let buffer = self.buffers[sfx] else { return }
            self.ensureEngineRunningOnQueue()
            guard self.engine.isRunning else { return }

            let node = self.sfxNodes[self.nextNodeIndex]
            self.nextNodeIndex = (self.nextNodeIndex + 1) % self.sfxNodes.count
            if node.isPlaying {
                node.stop()
            }
            node.pan = clampedPan
            node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            node.play()
        }
    }

    /// Subtle tactile heartbeat pulse when local fighter is down to <= 2 HP in Final Duel!
    @MainActor
    public func playLowHPHeartbeat() {
        ensureHapticEngine()
        if let engine = hapticEngine {
            let lub = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.45),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25),
                ],
                relativeTime: 0
            )
            let dub = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.65),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.35),
                ],
                relativeTime: 0.14
            )
            if let pattern = try? CHHapticPattern(events: [lub, dub], parameters: []),
               let player = try? engine.makePlayer(with: pattern)
            {
                try? player.start(atTime: CHHapticTimeImmediate)
                return
            }
        }
        lightImpact.impactOccurred(intensity: 0.5)
    }

    @MainActor
    private func ensureHapticEngine() {
        guard !hapticsPrepared else { return }
        hapticsPrepared = true
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        if let eng = try? CHHapticEngine() {
            eng.resetHandler = { [weak eng] in
                try? eng?.start()
            }
            try? eng.start()
            hapticEngine = eng
        }
    }

    @MainActor
    private func playCoreHapticPattern(events: [CHHapticEvent]) -> Bool {
        ensureHapticEngine()
        guard let engine = hapticEngine else { return false }
        try? engine.start()
        guard let pattern = try? CHHapticPattern(events: events, parameters: []),
              let player = try? engine.makePlayer(with: pattern) else { return false }
        try? player.start(atTime: CHHapticTimeImmediate)
        return true
    }

    @MainActor
    private func triggerHaptic(for sfx: SFX) {
        switch sfx {
        case .swing, .dash, .land, .countdown, .jump, .emotePop, .spectatorCheer, .crowdGasp, .crowdCheer:
            lightImpact.impactOccurred(intensity: 0.65)
        case .jumpPad, .barricadeHit, .pickupCollect, .roundStart, .windWhoosh, .waterSurge, .crownPickup, .portalWarp, .mushroomBoing, .bridgeCrumble:
            mediumImpact.impactOccurred(intensity: 0.85)
        case .heavySwing, .hit, .wallSlam, .barricadeBreak, .fireRoar, .crowdRoar:
            heavyImpact.impactOccurred(intensity: 1.0)
        case .groundPound, .voidDrop:
            let played = playCoreHapticPattern(events: [
                CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2),
                ], relativeTime: 0),
                CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.72),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.15),
                ], relativeTime: 0.04, duration: 0.22),
            ])
            if !played { heavyImpact.impactOccurred(intensity: 1.0) }
        case .clash, .perfectParry:
            // Crisp metallic double-clang haptic waveform!
            let played = playCoreHapticPattern(events: [
                CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 1.0),
                ], relativeTime: 0),
                CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.82),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.92),
                ], relativeTime: 0.06),
            ])
            if !played { rigidImpact.impactOccurred(intensity: 1.0) }
        case .finalDuel, .lightningZap, .stormWarning, .hazardWarning:
            rigidImpact.impactOccurred(intensity: 1.0)
        case .ultimateCast:
            // Deep earthquake rumble + explosive peak for Regional Hero Ultimates!
            let played = playCoreHapticPattern(events: [
                CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.85),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.28),
                ], relativeTime: 0, duration: 0.34),
                CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.95),
                ], relativeTime: 0.35),
            ])
            if !played {
                heavyImpact.impactOccurred(intensity: 1.0)
                notifier.notificationOccurred(.success)
            }
        case .eliminated:
            notifier.notificationOccurred(.error)
        case .victory, .seriesVictory:
            notifier.notificationOccurred(.success)
        }
    }

    // MARK: - Background Audio Graph Setup

    private func setupAudioGraphAndBuffers() {
        for node in sfxNodes {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
        engine.attach(musicNode)
        engine.connect(musicNode, to: engine.mainMixerNode, format: format)
        musicNode.volume = 0.24

        for sfx in SFX.allCases {
            buffers[sfx] = synthesizeSFX(sfx)
        }
        isAudioReady = true

        if isMusicIntendedPlaying && !isMusicMuted {
            startMusicOnQueue(theme: currentMusicTheme, intense: isIntenseMusic)
        }
    }

    private func startMusicOnQueue(theme: ArenaTheme, intense: Bool) {
        guard isAudioReady else { return }
        ensureEngineRunningOnQueue()
        guard engine.isRunning else { return }
        let key = "\(theme.rawValue)-\(intense ? "hi" : "lo")"
        let buffer: AVAudioPCMBuffer
        if let cached = musicCache[key] {
            buffer = cached
        } else if let built = synthesizeWorldLoop(theme: theme, intense: intense) {
            musicCache[key] = built
            buffer = built
        } else {
            return
        }

        musicNode.stop()
        musicNode.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        musicNode.play()
    }

    private func ensureEngineRunningOnQueue() {
        guard !engine.isRunning else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            engine.prepare()
            try engine.start()
        } catch {
            // Gracefully stay silent if audio hardware is temporarily unavailable
        }
    }

    // MARK: - 5 Cultural-Fusion World Battle Soundtracks

    private func synthesizeWorldLoop(theme: ArenaTheme, intense: Bool) -> AVAudioPCMBuffer? {
        let baseBPM: Double = {
            switch theme {
            case .neon: return 136
            case .nature: return 120
            case .metro: return 128
            case .sahara: return 124
            case .atlantis: return 114
            }
        }()
        let bpm = intense ? baseBPM + 18 : baseBPM
        let sr = format.sampleRate
        let duration = (60.0 / bpm) * 16.0
        let frameCount = AVAudioFrameCount(sr * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let ch = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        let bassNotes: [Double]
        let leadNotes: [Double]
        switch theme {
        case .sahara:
            // Arabic Hijaz scale (D, Eb, F#, G, A, Bb, C#) — Oud-inspired pluck + Tabla rhythm!
            bassNotes = [73.42, 73.42, 77.78, 73.42, 92.50, 92.50, 77.78, 73.42, 110.0, 98.00, 92.50, 77.78, 73.42, 77.78, 92.50, 73.42]
            leadNotes = [293.66, 311.13, 369.99, 392.00, 440.00, 392.00, 369.99, 311.13, 293.66, 0, 369.99, 440.00, 466.16, 440.00, 369.99, 311.13]
        case .neon:
            // Driving Cyberpunk Synthwave arpeggio
            bassNotes = [65.41, 65.41, 77.78, 77.78, 98.00, 98.00, 87.31, 77.78, 65.41, 65.41, 116.54, 98.00, 87.31, 77.78, 73.42, 65.41]
            leadNotes = [523.25, 0, 622.25, 587.33, 523.25, 392.00, 466.16, 523.25, 622.25, 0, 783.99, 698.46, 622.25, 523.25, 466.16, 392.00]
        case .atlantis:
            // Deep aquatic sonar bass + ethereal pentatonic underwater bells
            bassNotes = [55.00, 55.00, 65.41, 55.00, 73.42, 73.42, 65.41, 49.00, 55.00, 65.41, 82.41, 73.42, 65.41, 55.00, 49.00, 55.00]
            leadNotes = [440.00, 0, 523.25, 0, 659.25, 587.33, 523.25, 0, 392.00, 440.00, 523.25, 0, 659.25, 783.99, 659.25, 523.25]
        case .metro:
            // Punchy urban rooftop beat with electric brass stabs
            bassNotes = [82.41, 0, 82.41, 98.00, 110.0, 0, 98.00, 73.42, 82.41, 82.41, 123.47, 110.0, 98.00, 0, 82.41, 73.42]
            leadNotes = [329.63, 392.00, 0, 440.00, 493.88, 0, 440.00, 392.00, 329.63, 0, 493.88, 587.33, 493.88, 440.00, 392.00, 0]
        case .nature:
            // Lush pentatonic wooden marimba / flute groove
            bassNotes = [98.00, 98.00, 110.0, 98.00, 130.81, 110.0, 98.00, 82.41, 98.00, 110.0, 146.83, 130.81, 110.0, 98.00, 82.41, 98.00]
            leadNotes = [392.00, 440.00, 523.25, 587.33, 659.25, 587.33, 523.25, 440.00, 392.00, 523.25, 587.33, 0, 659.25, 587.33, 440.00, 392.00]
        }

        let stepDur = duration / Double(bassNotes.count)
        var noiseState: UInt32 = 0x51A7F00D
        func noise() -> Double {
            noiseState = 1664525 &* noiseState &+ 1013904223
            return Double(Int32(bitPattern: noiseState)) / Double(Int32.max)
        }

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sr
            let stepIndex = min(bassNotes.count - 1, Int(t / stepDur))
            let localT = t - Double(stepIndex) * stepDur
            let beatPhase = fmod(t, 60.0 / bpm)

            let bf = bassNotes[stepIndex]
            let bassEnv = exp(-localT * (theme == .atlantis ? 3.2 : 5.2))
            let bass = bf > 0
                ? (sin(2 * .pi * bf * t) + (theme == .neon ? 0.55 : 0.35) * sin(4 * .pi * bf * t) + 0.2 * sin(6 * .pi * bf * t)) * bassEnv * 0.24
                : 0.0

            // World-tailored percussion (Dum/Tak tabla pattern for Sahara, heavy 808 for Metro/Neon, soft tom for Canopy/Atlantis)
            let kickFreq = (theme == .sahara ? 145.0 : 120.0) * exp(-beatPhase * 26.0) + (theme == .sahara ? 58.0 : 42.0)
            let kick = sin(2 * .pi * kickFreq * beatPhase) * exp(-beatPhase * 15.0) * (theme == .atlantis ? 0.22 : 0.33)

            let snareHit = (theme == .sahara) ? (stepIndex % 4 == 1 || stepIndex % 4 == 3) : (stepIndex % 4 == 2)
            let snare = snareHit
                ? (noise() * exp(-localT * 26.0) * 0.18 + sin(2 * .pi * (theme == .sahara ? 620.0 : 880.0) * localT) * exp(-localT * 20.0) * 0.15)
                : 0.0

            let lf = leadNotes[stepIndex]
            var lead = 0.0
            if lf > 0 {
                let lEnv = exp(-localT * (theme == .sahara ? 8.2 : (theme == .atlantis ? 3.8 : 6.0))) * min(1.0, localT * 80.0)
                let wave: Double
                switch theme {
                case .sahara:
                    // Plucked oud harmonic richness
                    wave = sin(2 * .pi * lf * t) * 0.65 + sin(4 * .pi * lf * t) * 0.35 + sin(6 * .pi * lf * t) * 0.18
                case .neon:
                    wave = (sin(2 * .pi * lf * t) >= 0 ? 0.8 : -0.8) * 0.55
                case .atlantis:
                    wave = sin(2 * .pi * lf * t) * 0.7 + sin(3 * .pi * lf * t) * 0.25
                case .metro:
                    wave = sin(2 * .pi * lf * t) * 0.6 + sin(2 * .pi * lf * 1.5 * t) * 0.3
                case .nature:
                    wave = sin(2 * .pi * lf * t) * 0.8 + sin(4 * .pi * lf * t) * 0.2
                }
                let oct = intense ? (sin(2 * .pi * lf * 2.0 * t) * 0.30) : 0.0
                lead = (wave + oct) * lEnv * 0.16
            }

            let hat = noise() * exp(-localT * 55.0) * (intense ? 0.11 : 0.055)
            ch[i] = Float(max(-0.85, min(0.85, bass + kick + snare + lead + hat)))
        }
        return buffer
    }

    // MARK: - Procedural SFX Synthesis

    private func synthesizeSFX(_ sfx: SFX) -> AVAudioPCMBuffer? {
        let sr = format.sampleRate
        let duration: Double
        switch sfx {
        case .swing: duration = 0.14
        case .heavySwing: duration = 0.22
        case .hit: duration = 0.22
        case .clash: duration = 0.30
        case .wallSlam: duration = 0.24
        case .groundPound: duration = 0.28
        case .barricadeHit: duration = 0.14
        case .barricadeBreak: duration = 0.26
        case .pickupCollect: duration = 0.32
        case .eliminated: duration = 0.48
        case .finalDuel: duration = 0.55
        case .jumpPad: duration = 0.22
        case .dash: duration = 0.12
        case .land: duration = 0.08
        case .countdown: duration = 0.12
        case .roundStart: duration = 0.28
        case .victory: duration = 0.65
        case .seriesVictory: duration = 0.95
        case .jump: duration = 0.11
        case .fireRoar: duration = 0.28
        case .lightningZap: duration = 0.22
        case .waterSurge: duration = 0.28
        case .windWhoosh: duration = 0.24
        case .voidDrop: duration = 0.34
        case .crownPickup: duration = 0.36
        case .emotePop: duration = 0.14
        case .stormWarning: duration = 0.55
        case .ultimateCast: duration = 0.65
        case .hazardWarning: duration = 0.42
        case .perfectParry: duration = 0.34
        case .spectatorCheer: duration = 0.18
        case .crowdGasp: duration = 0.38
        case .crowdCheer: duration = 0.65
        case .crowdRoar: duration = 0.95
        case .portalWarp: duration = 0.30
        case .mushroomBoing: duration = 0.24
        case .bridgeCrumble: duration = 0.42
        }

        let frameCount = AVAudioFrameCount(sr * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var noiseState: UInt32 = 0x12345678
        func nextNoise() -> Double {
            noiseState = 1664525 &* noiseState &+ 1013904223
            return Double(Int32(bitPattern: noiseState)) / Double(Int32.max)
        }

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sr
            let p = t / duration
            let sample: Double

            switch sfx {
            case .swing:
                let freq = 260 - 150 * p
                sample = (sin(2 * .pi * freq * t) * 0.35 + nextNoise() * 0.25) * sin(.pi * p) * 0.35
            case .heavySwing:
                let freq = 190 - 120 * p
                let roar = sin(2 * .pi * freq * t) * 0.55 + sin(2 * .pi * freq * 0.5 * t) * 0.35
                sample = (roar + nextNoise() * 0.35) * sin(.pi * p) * 0.52
            case .hit:
                let freq = 160 * pow(0.25, p)
                sample = (sin(2 * .pi * freq * t) * 0.85 + nextNoise() * exp(-t * 32) * 0.45) * exp(-t * 14) * 0.58
            case .clash:
                let env = exp(-t * 9.5)
                let clang = sin(2 * .pi * 920 * t) + sin(2 * .pi * 1490 * t) * 0.7 + sin(2 * .pi * 2340 * t) * 0.45
                sample = (clang + nextNoise() * exp(-t * 42) * 0.4) * env * 0.34
            case .wallSlam:
                let freq = 115 * pow(0.3, p)
                sample = (sin(2 * .pi * freq * t) * 0.8 + nextNoise() * 0.6) * exp(-t * 15) * 0.55
            case .groundPound:
                let freq = 95 * pow(0.22, p)
                sample = (sin(2 * .pi * freq * t) * 0.95 + nextNoise() * exp(-t * 18) * 0.5) * exp(-t * 10) * 0.62
            case .barricadeHit:
                sample = (sin(2 * .pi * 210 * t) * 0.5 + nextNoise() * 0.55) * exp(-t * 26) * 0.45
            case .barricadeBreak:
                sample = (nextNoise() * exp(-t * 12) * 0.65 + sin(2 * .pi * (170 - 90 * p) * t) * exp(-t * 14) * 0.5) * 0.55
            case .pickupCollect:
                let freq = t < 0.1 ? 587.33 : (t < 0.2 ? 880.0 : 1174.66)
                sample = (sin(2 * .pi * freq * t) + sin(2 * .pi * freq * 1.5 * t) * 0.3) * exp(-t * 6.5) * 0.34
            case .eliminated:
                let env = exp(-t * 4.8)
                sample = (sin(2 * .pi * (112 - 32 * p) * t) + sin(2 * .pi * 330 * t) * 0.5 + nextNoise() * exp(-t * 16) * 0.42) * env * 0.52
            case .finalDuel:
                let env = sin(.pi * min(1.0, p)) * exp(-max(0, t - 0.15) * 3.2)
                sample = (sin(2 * .pi * 220 * t) + sin(2 * .pi * 330 * t) * 0.8 + sin(2 * .pi * 440 * t) * 0.35) * env * 0.36
            case .jumpPad:
                let freq = 220 + 560 * p
                sample = (sin(2 * .pi * freq * t) * 0.45 + nextNoise() * 0.35) * sin(.pi * p) * 0.44
            case .dash:
                sample = (nextNoise() * 0.45 + sin(2 * .pi * (490 - 230 * p) * t) * 0.35) * exp(-t * 22) * 0.34
            case .land:
                sample = (sin(2 * .pi * (95 - 45 * p) * t) + nextNoise() * 0.3) * exp(-t * 36) * 0.25
            case .countdown:
                sample = sin(2 * .pi * 520 * t) * exp(-t * 18) * 0.32
            case .roundStart:
                let freq = t < 0.08 ? 520.0 : 780.0
                sample = (sin(2 * .pi * freq * t) + sin(2 * .pi * freq * 1.5 * t) * 0.35) * exp(-t * 7.5) * 0.38
            case .victory:
                let freq = t < 0.16 ? 523.25 : (t < 0.32 ? 659.25 : 783.99)
                let env = exp(-max(0, t - 0.32) * 4.0) * min(1.0, t * 40)
                sample = (sin(2 * .pi * freq * t) + sin(2 * .pi * freq * 2 * t) * 0.25) * env * 0.34
            case .seriesVictory:
                let freq: Double = t < 0.18 ? 523.25 : (t < 0.36 ? 659.25 : (t < 0.54 ? 783.99 : 1046.50))
                let env = exp(-max(0, t - 0.54) * 3.0) * min(1.0, t * 35)
                sample = (sin(2 * .pi * freq * t) + sin(2 * .pi * freq * 1.5 * t) * 0.35) * env * 0.36
            case .jump:
                let freq = 240 + 360 * p
                sample = sin(2 * .pi * freq * t) * sin(.pi * p) * 0.26
            case .fireRoar:
                let low = sin(2 * .pi * (140 - 70 * p) * t) * 0.65
                let crackle = nextNoise() * (0.55 + 0.35 * sin(2 * .pi * 24 * t))
                sample = (low + crackle) * exp(-t * 6.5) * 0.54
            case .lightningZap:
                let buzz = sin(2 * .pi * (1350 - 780 * p) * t) + sin(2 * .pi * 2180 * t) * 0.45
                let snap = nextNoise() * exp(-t * 28) * 0.55
                sample = (buzz * 0.42 + snap) * exp(-t * 11) * 0.48
            case .waterSurge:
                let wave = sin(2 * .pi * (320 + 220 * sin(.pi * p)) * t) * 0.45
                let splash = nextNoise() * sin(.pi * p) * 0.50
                sample = (wave + splash) * exp(-t * 5.2) * 0.46
            case .windWhoosh:
                let whistle = sin(2 * .pi * (420 + 340 * sin(.pi * p)) * t) * 0.38
                sample = (whistle + nextNoise() * 0.45) * sin(.pi * p) * 0.42
            case .voidDrop:
                let sub = sin(2 * .pi * (110 * pow(0.32, p)) * t) * 0.95
                let shimmer = sin(2 * .pi * 660 * t) * exp(-t * 14) * 0.30
                sample = (sub + shimmer) * exp(-t * 5.5) * 0.62
            case .crownPickup:
                let freq = t < 0.09 ? 659.25 : (t < 0.18 ? 880.0 : (t < 0.27 ? 1174.66 : 1567.98))
                sample = (sin(2 * .pi * freq * t) + sin(2 * .pi * freq * 1.5 * t) * 0.3) * exp(-t * 5.5) * 0.36
            case .emotePop:
                let freq = 440 + 480 * p
                sample = sin(2 * .pi * freq * t) * sin(.pi * p) * 0.28
            case .stormWarning:
                let siren = sin(2 * .pi * (165 + 75 * sin(2 * .pi * 4.5 * t)) * t)
                sample = (siren * 0.65 + nextNoise() * 0.25) * sin(.pi * min(1.0, p)) * 0.42
            case .ultimateCast:
                let boom = sin(2 * .pi * (135 * pow(0.35, p)) * t) * 0.75
                let chord = (sin(2 * .pi * 440 * t) + sin(2 * .pi * 659.25 * t) * 0.7 + sin(2 * .pi * 880 * t) * 0.5) * 0.28
                sample = (boom + chord + nextNoise() * exp(-t * 14) * 0.45) * exp(-t * 3.8) * 0.64
            case .hazardWarning:
                let beep = (t < 0.18 || t > 0.24) ? sin(2 * .pi * (t < 0.18 ? 740 : 980) * t) : 0.0
                sample = beep * 0.34
            case .perfectParry:
                // Bright shimmering steel ring + crystalline counter chime!
                let ring = sin(2 * .pi * 1180 * t) * 0.55 + sin(2 * .pi * 1760 * t) * 0.45 + sin(2 * .pi * 2640 * t) * 0.30
                sample = ring * exp(-t * 8.5) * 0.42
            case .spectatorCheer:
                let pop = sin(2 * .pi * (520 + 560 * p) * t)
                sample = pop * sin(.pi * p) * 0.26
            case .crowdGasp:
                // Stadium crowd collective intake gasp!
                let breath = nextNoise() * (0.35 + 0.55 * sin(.pi * p))
                let tone = sin(2 * .pi * (380 + 220 * p) * t) * 0.18
                sample = (breath * 0.32 + tone) * exp(-max(0, t - 0.12) * 5.0)
            case .crowdCheer:
                // Warm stadium crowd cheer + celebratory drumbeat
                let cheerNoise = nextNoise() * sin(.pi * p) * 0.28
                let horn = (sin(2 * .pi * 440 * t) + sin(2 * .pi * 554.37 * t) * 0.7) * exp(-t * 4.5) * 0.18
                sample = cheerNoise + horn
            case .crowdRoar:
                // Thunderous packed-arena roar + deep stadium drums!
                let roarNoise = nextNoise() * (0.35 + 0.45 * sin(.pi * min(1.0, p))) * 0.34
                let drum = sin(2 * .pi * (95 * exp(-fmod(t, 0.22) * 14.0) + 45) * fmod(t, 0.22)) * exp(-fmod(t, 0.22) * 10.0) * 0.32
                let fanfare = (sin(2 * .pi * 330 * t) + sin(2 * .pi * 495 * t) * 0.6) * exp(-t * 2.8) * 0.16
                sample = roarNoise + drum + fanfare
            case .portalWarp:
                let sweep = 280 + 920 * sin(.pi * p)
                sample = (sin(2 * .pi * sweep * t) * 0.45 + sin(2 * .pi * sweep * 1.5 * t) * 0.25) * sin(.pi * p) * 0.44
            case .mushroomBoing:
                let boing = 180 + 460 * p + 65 * sin(2 * .pi * 18 * t)
                sample = sin(2 * .pi * boing * t) * exp(-t * 6.5) * 0.42
            case .bridgeCrumble:
                let rumble = sin(2 * .pi * (78 - 30 * p) * t) * 0.55 + nextNoise() * 0.50
                sample = rumble * exp(-t * 4.2) * 0.52
            }

            channel[i] = Float(max(-0.95, min(0.95, sample)))
        }
        return buffer
    }
}
