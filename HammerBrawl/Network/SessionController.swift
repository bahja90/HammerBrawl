import Combine
import Foundation
import MultipeerConnectivity
import UIKit

public struct KillFeedItem: Identifiable, Equatable {
    public let id: UInt64
    public let text: String
    public let accentHex: String
}

public struct KOCutInItem: Identifiable, Equatable {
    public let id: UInt64
    public let strikerName: String
    public let strikerStyle: FighterStyle
    public let victimName: String
    public let quip: String
}

/// Central session coordinator uniting GameEngine, MultipeerConnectivity,
/// live Attract-Mode background demo, customization, SwiftUI Lobby/HUD, and SpriteKit ArenaScene.
@MainActor
public final class SessionController: ObservableObject {
    public enum AppScreen: Equatable {
        case menu
        case lobby
        case game
    }

    public enum TransportMode: Equatable {
        case solo
        case nearbyMultipeer
        case onlineGameCenter
    }

    @Published public var screen: AppScreen = .menu
    @Published public var transportMode: TransportMode = .solo
    @Published public var activeInviteCode: String?
    @Published public var playerName: String
    @Published public var localStyle: FighterStyle = .saudi
    @Published public var localHammer: HammerStyle = .maul
    @Published public var selectedMapId: ArenaMapId = .neonCybergrid
    @Published public var seriesMode: MatchSeriesMode = .firstTo3
    @Published public var gameMode: ArenaGameMode = .brawl
    @Published public var rules: CustomRoomRules = .default
    @Published public var arcadeStage: Int = 1
    @Published public var teamMode: TeamMode = .freeForAll
    @Published public var teams: [TeamConfig] = TeamConfig.defaults

    @Published public var isHost: Bool = false
    @Published public var isSoloBotsMode: Bool = false
    @Published public var localPlayerId: String = UUID().uuidString
    @Published public var discoveredHosts: [DiscoveredHost] = []
    @Published public var isConnectedToHost: Bool = false
    @Published public var statusMessage: String?
    @Published public var errorMessage: String?

    @Published public var snapshot: GameSnapshot
    @Published public var killFeed: [KillFeedItem] = []
    @Published public var bannerCallout: String?
    @Published public var activeKOCutIn: KOCutInItem?
    @Published public var spectateTargetId: String? = nil
    @Published public var isPlayingKillcam: Bool = false
    @Published public var hasReplayAvailable: Bool = false
    @Published public var activeTournament: TournamentBracketState? = nil

    public var onSnapshotUpdated: ((GameSnapshot) -> Void)?
    public var onAttractSnapshotUpdated: ((GameSnapshot) -> Void)?

    public let gameCenter = GameCenterManager()
    public let controllerBridge = GameControllerBridge()

    private let engine = GameEngine(map: .neonCybergrid)
    private let attractEngine = GameEngine(map: .neonCybergrid)
    private let multipeer: MultipeerManager
    private var gcCancellable: AnyCancellable?
    private var peerToPlayerId: [String: String] = [:]
    private var simulationTimer: Timer?
    private var attractTimer: Timer?
    private var killcamTimer: Timer?
    private var killcamPlaybackFrames: [GameSnapshot] = []
    private var killcamFrameIndex: Int = 0
    private var lowHPHeartbeatCooldown: Double = 0
    private var tickAccumulator: Int = 0
    private var lastProcessedEventId: UInt64 = 0
    private var lastAppliedSnapshotTick: UInt64 = 0
    private var lastObservedRoundNumber: Int = 0
    private var attractResetCooldown: Int = 0
    private var dashResetWorkItem: DispatchWorkItem?

    // Local input state (shared seamlessly by touch, keyboard, and Bluetooth game controllers)
    private var localInput = PlayerInput()
    private var inputSeq: UInt32 = 0

    public init() {
        let defaultName = String(UIDevice.current.name.prefix(14))
        self.playerName = defaultName.isEmpty ? "Brawler" : defaultName
        self.multipeer = MultipeerManager(displayName: defaultName)
        self.snapshot = engine.peekSnapshot()
        wireMultipeerCallbacks()
        wireGameCenterCallbacks()
        // Forward GameCenterManager published changes so SwiftUI updates live
        gcCancellable = gameCenter.objectWillChange.sink { [weak self] _ in
            guard let self else { return }
            if self.gameCenter.isAuthenticated,
               !self.gameCenter.localDisplayName.isEmpty,
               ["iPad", "iPhone", "Brawler"].contains(self.playerName)
            {
                self.playerName = String(self.gameCenter.localDisplayName.prefix(14))
            }
            self.objectWillChange.send()
        }
        gameCenter.authenticate()
        controllerBridge.attach(to: self)
    }

    deinit {
        simulationTimer?.invalidate()
        attractTimer?.invalidate()
        killcamTimer?.invalidate()
        dashResetWorkItem?.cancel()
    }

    // MARK: - Live Attract-Mode Background Demo (only active if a consumer subscribes)

    public func startAttractMode() {
        stopAttractMode()
        guard onAttractSnapshotUpdated != nil else { return }
        for f in attractEngine.currentFighters {
            attractEngine.removePlayer(id: f.id)
        }
        attractEngine.selectMap(.neonCybergrid)
        attractEngine.setSeriesMode(.single)
        for _ in 0..<6 {
            _ = attractEngine.addBot()
        }
        _ = attractEngine.startMatch(skipCountdown: true)
        attractResetCooldown = 0

        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.stepAttractTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        attractTimer = timer
    }

    public func stopAttractMode() {
        attractTimer?.invalidate()
        attractTimer = nil
    }

    private func stepAttractTick() {
        guard screen == .menu else { return }
        // Advance 2 physics ticks per 30Hz timer frame for smooth 60Hz demo speed
        attractEngine.step()
        attractEngine.step()
        if attractEngine.phase == .roundOver {
            attractResetCooldown += 1
            if attractResetCooldown > 75 {
                attractResetCooldown = 0
                let nextMaps = ArenaMapId.allCases
                let nextIdx = (nextMaps.firstIndex(of: attractEngine.map.id) ?? 0) + 1
                attractEngine.selectMap(nextMaps[nextIdx % nextMaps.count])
                _ = attractEngine.startMatch(skipCountdown: true)
            }
        }
        let snap = attractEngine.consumeSnapshot()
        onAttractSnapshotUpdated?(snap)
    }

    // MARK: - Customization & Lobby Configuration

    public func updateLocalCustomization(style: FighterStyle, hammer: HammerStyle) {
        localStyle = style
        localHammer = hammer
        if isHost {
            engine.updateCustomization(playerId: localPlayerId, style: style, hammer: hammer)
            let stats = PlayerStatsManager.shared
            engine.setFighterCosmetics(
                playerId: localPlayerId,
                tier: stats.masteryTier(for: style),
                variant: stats.outfitVariant(for: style),
                title: stats.stats.equippedTitle
            )
            broadcastReliableSnapshot()
        } else if isConnectedToHost {
            sendMessageToHost(.updateCustomization(playerId: localPlayerId, style: style, hammer: hammer), reliable: true)
        }
    }

    public func syncLocalCosmetics() {
        guard isHost else { return }
        let stats = PlayerStatsManager.shared
        engine.setFighterCosmetics(
            playerId: localPlayerId,
            tier: stats.masteryTier(for: localStyle),
            variant: stats.outfitVariant(for: localStyle),
            title: stats.stats.equippedTitle
        )
        broadcastReliableSnapshot()
    }

    public func startWaveSurvival() {
        stopSession()
        stopAttractMode()
        transportMode = .solo
        activeInviteCode = nil
        isHost = true
        isSoloBotsMode = true
        gameMode = .waveSurvival
        teamMode = .twoTeams
        seriesMode = .single
        errorMessage = nil
        engine.setDailyChallengeTitle("🌊 DESERT SIEGE • WAVE SURVIVAL")
        engine.selectMap(selectedMapId)
        engine.setGameMode(.waveSurvival)
        engine.setTeamMode(.twoTeams)
        engine.setSeriesMode(.single)
        var wRules = CustomRoomRules.default
        wRules.botDifficulty = .smart
        rules = wRules
        engine.setRules(wRules)

        localPlayerId = "local-\(UUID().uuidString.prefix(6))"
        _ = engine.addPlayer(id: localPlayerId, name: playerName, isBot: false, isHost: true, style: localStyle, hammer: localHammer)
        // Put local hero on Team 0 (Defenders), and spawn 3 Wave-1 Raiders on Team 1!
        for _ in 0..<3 {
            _ = engine.addBot()
        }
        // Explicitly assign teams: humans -> 0, bots -> 1
        for f in engine.currentFighters {
            let desiredTeam = f.isBot ? 1 : 0
            while engine.currentFighters.first(where: { $0.id == f.id })?.teamId != desiredTeam {
                engine.cycleFighterTeam(fighterId: f.id)
            }
        }
        let stats = PlayerStatsManager.shared
        engine.setFighterCosmetics(
            playerId: localPlayerId,
            tier: stats.masteryTier(for: localStyle),
            variant: stats.outfitVariant(for: localStyle),
            title: stats.stats.equippedTitle
        )
        startMatch()
    }

    public func applyPartyPreset(_ preset: PartyPreset) {
        guard isHost else { return }
        rules = preset.applied(to: rules)
        engine.setRules(rules)
        broadcastReliableSnapshot()
    }

    public func cycleSpectateTarget(delta: Int) {
        let alive = snapshot.fighters.filter(\.isAlive)
        guard !alive.isEmpty else {
            spectateTargetId = nil
            return
        }
        if let cur = spectateTargetId, let idx = alive.firstIndex(where: { $0.id == cur }) {
            let nextIdx = (idx + delta + alive.count) % alive.count
            spectateTargetId = alive[nextIdx].id
        } else {
            spectateTargetId = alive.first?.id
        }
    }

    public func sendSpectatorCheer(_ emoji: String) {
        if isHost {
            engine.emitSpectatorCheer(playerId: localPlayerId, emoji: emoji)
            broadcastReliableSnapshot()
        }
        SoundManager.shared.play(.spectatorCheer, haptic: true)
    }

    public func skipKillcam() {
        killcamTimer?.invalidate()
        killcamTimer = nil
        killcamPlaybackFrames.removeAll()
        if isPlayingKillcam {
            isPlayingKillcam = false
            onSnapshotUpdated?(snapshot)
        }
    }

    /// Re-plays the captured slow-mo Final K.O. Replay on demand from the Victory Podium!
    public func replayFinalKillcam() {
        startFinalKillcamIfAvailable()
    }

    /// Selects or clears a between-round Stage Mutator Draft card in multi-round series.
    public func selectRoundMutator(_ mutator: RoundMutator?) {
        guard isHost else { return }
        let next = (engine.activeMutator == mutator) ? nil : mutator
        engine.selectRoundMutator(next)
        broadcastReliableSnapshot()
    }

    private func startFinalKillcamIfAvailable() {
        skipKillcam()
        guard isHost, snapshot.gameMode != .trainingDojo else { return }
        let frames = engine.killcamFrames
        hasReplayAvailable = frames.count >= 18
        guard frames.count >= 18 else { return }
        // Take the final ~2.0s (up to 56 frames at 30Hz) and play at ~16fps (~0.52x cinematic slow-mo!)
        killcamPlaybackFrames = Array(frames.suffix(56))
        killcamFrameIndex = 0
        isPlayingKillcam = true
        let timer = Timer(timeInterval: 1.0 / 16.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                guard self.isPlayingKillcam, self.killcamFrameIndex < self.killcamPlaybackFrames.count else {
                    self.skipKillcam()
                    return
                }
                let frame = self.killcamPlaybackFrames[self.killcamFrameIndex]
                self.killcamFrameIndex += 1
                self.onSnapshotUpdated?(frame)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        killcamTimer = timer
    }

    // MARK: - 4P / 8P Automated Tournament Bracket Mode

    public func startTournamentBracket(size: Int = 4) {
        localPlayerId = "local-\(UUID().uuidString.prefix(6))"
        activeTournament = TournamentBracketState.make(
            localId: localPlayerId,
            localName: playerName,
            localStyle: localStyle,
            size: size
        )
    }

    public func cancelTournamentBracket() {
        activeTournament = nil
    }

    public func launchNextTournamentMatch() {
        guard let bracket = activeTournament, let match = bracket.currentMatch else { return }
        let keptBracket = bracket
        stopSession()
        stopAttractMode()
        activeTournament = keptBracket
        transportMode = .solo
        activeInviteCode = nil
        isHost = true
        isSoloBotsMode = true
        gameMode = .brawl
        teamMode = .freeForAll
        seriesMode = .single
        errorMessage = nil
        engine.setDailyChallengeTitle("🏆 \(match.roundName.uppercased())")

        let randomMap = ArenaMapId.allCases.randomElement() ?? .saharaCitadel
        selectedMapId = randomMap
        engine.selectMap(randomMap)
        engine.setGameMode(.brawl)
        engine.setTeamMode(.freeForAll)
        engine.setSeriesMode(.single)
        var tRules = CustomRoomRules.default
        tRules.botDifficulty = bracket.currentRoundIndex == 0 ? .smart : .pro
        rules = tRules
        engine.setRules(tRules)

        let pA = match.fighterA
        let pB = match.fighterB
        if pA.isHuman { localPlayerId = pA.id } else if pB.isHuman { localPlayerId = pB.id }

        _ = engine.addPlayer(id: pA.id, name: pA.name, isBot: !pA.isHuman, isHost: pA.isHuman, style: pA.style, hammer: localHammer)
        _ = engine.addPlayer(id: pB.id, name: pB.name, isBot: !pB.isHuman, isHost: pB.isHuman, style: pB.style, hammer: .maul)
        engine.setFighterMasteryTier(playerId: localPlayerId, tier: PlayerStatsManager.shared.masteryTier(for: localStyle))
        startMatch()
    }

    public func cycleBotStyle(botId: String) {
        guard isHost else { return }
        engine.cycleBotStyle(botId: botId)
        broadcastReliableSnapshot()
    }

    public func randomizeBots() {
        guard isHost else { return }
        engine.randomizeBotStyles()
        broadcastReliableSnapshot()
    }

    public func selectMap(_ mapId: ArenaMapId) {
        guard isHost else { return }
        selectedMapId = mapId
        engine.selectMap(mapId)
        broadcastReliableSnapshot()
    }

    public func selectSeriesMode(_ mode: MatchSeriesMode) {
        guard isHost else { return }
        seriesMode = mode
        engine.setSeriesMode(mode)
        broadcastReliableSnapshot()
    }

    public func selectGameMode(_ mode: ArenaGameMode) {
        guard isHost else { return }
        gameMode = mode
        engine.setGameMode(mode)
        if mode == .arcadeLadder {
            arcadeStage = 1
            engine.setArcadeStage(1)
            teamMode = .freeForAll
            engine.setTeamMode(.freeForAll)
            seriesMode = .single
            engine.setSeriesMode(.single)
        }
        broadcastReliableSnapshot()
    }

    public func updateRules(_ newRules: CustomRoomRules) {
        guard isHost else { return }
        rules = newRules
        engine.setRules(newRules)
        broadcastReliableSnapshot()
    }

    public func triggerEmote(_ emote: EmoteKind) {
        if isHost {
            engine.triggerEmote(playerId: localPlayerId, emote: emote)
            broadcastReliableSnapshot()
        } else if isConnectedToHost {
            sendMessageToHost(.emote(playerId: localPlayerId, emote: emote), reliable: true)
        }
    }

    public func startArcadeLadder() {
        stopSession()
        stopAttractMode()
        transportMode = .solo
        activeInviteCode = nil
        isHost = true
        isSoloBotsMode = true
        gameMode = .arcadeLadder
        teamMode = .freeForAll
        seriesMode = .single
        arcadeStage = 1
        errorMessage = nil
        engine.setDailyChallengeTitle(nil)
        configureArcadeStage(1)
        startMatch()
    }

    public func startTrainingDojo() {
        stopSession()
        stopAttractMode()
        transportMode = .solo
        activeInviteCode = nil
        isHost = true
        isSoloBotsMode = true
        gameMode = .trainingDojo
        teamMode = .freeForAll
        seriesMode = .single
        errorMessage = nil
        engine.setDailyChallengeTitle(nil)
        engine.selectMap(selectedMapId)
        engine.setGameMode(.trainingDojo)
        engine.setTeamMode(.freeForAll)
        engine.setSeriesMode(.single)
        var dojoRules = rules
        dojoRules.botDifficulty = .chill
        dojoRules.hazardsEnabled = false
        engine.setRules(dojoRules)

        localPlayerId = "local-\(UUID().uuidString.prefix(6))"
        _ = engine.addPlayer(id: localPlayerId, name: playerName, isBot: false, isHost: true, style: localStyle, hammer: localHammer)
        _ = engine.addBot(preferredStyle: localStyle == .sudanese ? .saudi : .sudanese)
        _ = engine.addBot(preferredStyle: localStyle == .egyptian ? .moroccan : .egyptian)
        startMatch()
    }

    public func startDailyChallenge() {
        let daily = DailyChallengeSpec.today()
        stopSession()
        stopAttractMode()
        transportMode = .solo
        activeInviteCode = nil
        isHost = true
        isSoloBotsMode = true
        selectedMapId = daily.mapId
        gameMode = daily.gameMode
        rules = daily.rules
        teamMode = .freeForAll
        seriesMode = .single
        errorMessage = nil

        engine.selectMap(daily.mapId)
        engine.setGameMode(daily.gameMode)
        engine.setRules(daily.rules)
        engine.setTeamMode(.freeForAll)
        engine.setSeriesMode(.single)
        engine.setDailyChallengeTitle(daily.title)

        localPlayerId = "local-\(UUID().uuidString.prefix(6))"
        _ = engine.addPlayer(id: localPlayerId, name: playerName, isBot: false, isHost: true, style: localStyle, hammer: localHammer)
        for _ in 0..<5 {
            _ = engine.addBot()
        }
        startMatch()
    }

    public func spawnDojoWeapon(_ kind: PickupKind) {
        guard isHost, gameMode == .trainingDojo else { return }
        engine.spawnDojoWeapon(kind, near: localPlayerId)
        broadcastReliableSnapshot()
    }

    public func fillDojoRage() {
        guard isHost, gameMode == .trainingDojo else { return }
        engine.fillDojoRage(playerId: localPlayerId)
        broadcastReliableSnapshot()
    }

    public func startNextRoundRandomWorld() {
        guard isHost else { return }
        let others = ArenaMapId.allCases.filter { $0 != selectedMapId }
        if let pick = others.randomElement() {
            selectedMapId = pick
            engine.selectMap(pick)
        }
        startNextRound()
    }

    private func configureArcadeStage(_ stage: Int) {
        let clamped = max(1, min(5, stage))
        arcadeStage = clamped
        let world = ArenaMapId.allCases[(clamped - 1) % ArenaMapId.allCases.count]
        selectedMapId = world

        for f in engine.currentFighters {
            engine.removePlayer(id: f.id)
        }
        engine.returnToLobby()
        engine.selectMap(world)
        engine.setGameMode(.arcadeLadder)
        engine.setArcadeStage(clamped)
        engine.setTeamMode(.freeForAll)
        engine.setSeriesMode(.single)

        var stageRules = rules
        stageRules.botDifficulty = clamped <= 2 ? .chill : (clamped <= 4 ? .smart : .pro)
        engine.setRules(stageRules)

        localPlayerId = "local-\(UUID().uuidString.prefix(6))"
        _ = engine.addPlayer(
            id: localPlayerId,
            name: playerName,
            isBot: false,
            isHost: true,
            style: localStyle,
            hammer: localHammer
        )

        let rivalCount = clamped == 5 ? 3 : min(5, clamped + 1)
        var lastBotId: String?
        for _ in 0..<rivalCount {
            if case .success(let bot) = engine.addBot() {
                lastBotId = bot.id
            }
        }
        if clamped == 5, let bossId = lastBotId {
            engine.markFighterAsBoss(id: bossId, isBoss: true)
        }
        statusMessage = clamped == 5 ? "FINAL STAGE 5/5 — SHADOW BOSS!" : "ARCADE STAGE \(clamped)/5 — \(world.map.name.uppercased())"
        syncLocalSnapshot()
    }

    public func selectTeamMode(_ mode: TeamMode) {
        guard isHost else { return }
        teamMode = mode
        engine.setTeamMode(mode)
        broadcastReliableSnapshot()
    }

    public func updateTeamName(teamId: Int, name: String) {
        guard isHost else { return }
        engine.updateTeamName(teamId: teamId, name: name)
        teams = engine.teams
        broadcastReliableSnapshot()
    }

    public func updateTeamColor(teamId: Int, colorHex: String) {
        guard isHost else { return }
        engine.updateTeamColor(teamId: teamId, colorHex: colorHex)
        teams = engine.teams
        broadcastReliableSnapshot()
    }

    public func cycleFighterTeam(fighterId: String) {
        guard isHost, teamMode.isTeamBattle else { return }
        engine.cycleFighterTeam(fighterId: fighterId)
        broadcastReliableSnapshot()
    }

    public func balanceTeams() {
        guard isHost, teamMode.isTeamBattle else { return }
        engine.balanceTeams()
        broadcastReliableSnapshot()
    }

    // MARK: - Lobby Actions

    public func startSoloVsBots() {
        stopSession()
        stopAttractMode()
        transportMode = .solo
        activeInviteCode = nil
        isHost = true
        isSoloBotsMode = true
        errorMessage = nil
        statusMessage = "Solo Forge Arena — Customize your fighter, map & series!"

        engine.selectMap(selectedMapId)
        engine.setSeriesMode(seriesMode)
        engine.setGameMode(gameMode == .arcadeLadder ? .brawl : gameMode)
        engine.setRules(rules)
        engine.setTeamMode(teamMode)
        for t in teams {
            engine.updateTeamName(teamId: t.id, name: t.name)
            engine.updateTeamColor(teamId: t.id, colorHex: t.colorHex)
        }
        localPlayerId = "local-\(UUID().uuidString.prefix(6))"
        _ = engine.addPlayer(
            id: localPlayerId,
            name: playerName,
            isBot: false,
            isHost: true,
            style: localStyle,
            hammer: localHammer
        )
        _ = engine.addBot(preferredStyle: localStyle == .sudanese ? .saudi : .sudanese)
        _ = engine.addBot(preferredStyle: localStyle == .egyptian ? .syrian : .egyptian)
        _ = engine.addBot(preferredStyle: localStyle == .moroccan ? .lebanese : .moroccan)
        _ = engine.addBot(preferredStyle: localStyle == .emirati ? .jordanian : .emirati)
        _ = engine.addBot(preferredStyle: localStyle == .iraqi ? .palestinian : .iraqi)

        syncLocalSnapshot()
        screen = .lobby
    }

    public func startHostingNearby() {
        stopSession()
        stopAttractMode()
        transportMode = .nearbyMultipeer
        activeInviteCode = nil
        isHost = true
        isSoloBotsMode = false
        errorMessage = nil
        statusMessage = "Broadcasting nearby over Wi-Fi & Bluetooth..."

        engine.selectMap(selectedMapId)
        engine.setSeriesMode(seriesMode)
        engine.setGameMode(gameMode == .arcadeLadder ? .brawl : gameMode)
        engine.setRules(rules)
        engine.setTeamMode(teamMode)
        for t in teams {
            engine.updateTeamName(teamId: t.id, name: t.name)
            engine.updateTeamColor(teamId: t.id, colorHex: t.colorHex)
        }
        localPlayerId = "host-\(UUID().uuidString.prefix(6))"
        _ = engine.addPlayer(
            id: localPlayerId,
            name: playerName,
            isBot: false,
            isHost: true,
            style: localStyle,
            hammer: localHammer
        )

        multipeer.reconfigurePeer(displayName: playerName)
        multipeer.startHosting(hostName: playerName)

        syncLocalSnapshot()
        screen = .lobby
    }

    public func startJoiningNearby() {
        stopSession()
        stopAttractMode()
        transportMode = .nearbyMultipeer
        activeInviteCode = nil
        isHost = false
        isSoloBotsMode = false
        isConnectedToHost = false
        errorMessage = nil
        statusMessage = "Searching for nearby Hammer Brawl hosts..."

        localPlayerId = "client-\(UUID().uuidString.prefix(6))"
        multipeer.reconfigurePeer(displayName: playerName)
        multipeer.startBrowsing()

        screen = .lobby
    }

    public func joinDiscoveredHost(_ host: DiscoveredHost) {
        errorMessage = nil
        statusMessage = "Connecting to \(host.hostName)..."
        multipeer.inviteHost(host, playerName: playerName)
    }

    public func addBotSlot() {
        guard isHost else { return }
        switch engine.addBot() {
        case .success:
            broadcastReliableSnapshot()
        case .failure(let err):
            errorMessage = err.message
        }
    }

    public func removeBotSlot() {
        guard isHost else { return }
        engine.removeLastBot()
        broadcastReliableSnapshot()
    }

    public func fillLobbyWithBots() {
        guard isHost else { return }
        while engine.currentFighters.count < GameConstants.maxPlayers {
            if case .failure = engine.addBot() { break }
        }
        errorMessage = nil
        broadcastReliableSnapshot()
    }

    public func startMatch() {
        guard isHost else { return }
        engine.selectMap(selectedMapId)
        engine.setSeriesMode(seriesMode)
        engine.setGameMode(gameMode)
        engine.setRules(rules)
        guard engine.startMatch(skipCountdown: false) else {
            errorMessage = "Need at least 2 fighters to start!"
            return
        }
        errorMessage = nil
        killFeed.removeAll()
        hasReplayAvailable = false
        resetLocalInput()
        lastAppliedSnapshotTick = 0
        lastObservedRoundNumber = engine.roundNumber
        if transportMode == .nearbyMultipeer {
            multipeer.setAcceptingInvitations(false)
        } else if transportMode == .onlineGameCenter {
            gameCenter.setInActiveMatch(true)
        }
        screen = .game
        SoundManager.shared.startMusic(theme: selectedMapId.map.theme, intense: false)
        startSimulationLoop()
        broadcastReliableSnapshot()
    }

    public func startNextRound() {
        guard isHost else { return }
        if gameMode == .arcadeLadder {
            if localPlayerWonCurrentRound() && arcadeStage < 5 {
                configureArcadeStage(arcadeStage + 1)
            } else if localPlayerWonCurrentRound() && arcadeStage >= 5 {
                configureArcadeStage(1)
            } else {
                // Retry the current arcade stage
                configureArcadeStage(arcadeStage)
            }
            startMatch()
            return
        }
        guard engine.startMatch(skipCountdown: false) else {
            errorMessage = "Need at least 2 fighters to start the next round."
            returnToLobby()
            return
        }
        killFeed.removeAll()
        hasReplayAvailable = false
        resetLocalInput()
        lastObservedRoundNumber = engine.roundNumber
        if transportMode == .onlineGameCenter {
            gameCenter.setInActiveMatch(true)
        }
        SoundManager.shared.startMusic(theme: selectedMapId.map.theme, intense: false)
        broadcastReliableSnapshot()
    }

    public func returnToLobby() {
        SoundManager.shared.stopMusic()
        resetLocalInput()
        if isHost {
            stopSimulationLoop()
            engine.returnToLobby()
            if transportMode == .nearbyMultipeer {
                multipeer.setAcceptingInvitations(true)
            } else if transportMode == .onlineGameCenter {
                gameCenter.setInActiveMatch(false)
            }
            broadcastReliableSnapshot()
            screen = .lobby
        } else {
            // Non-host clients must disconnect cleanly so incoming 30Hz host snapshots don't yank them back into `.game`!
            stopSession(clearReconnect: true)
            screen = .menu
        }
    }

    public func leaveToMenu() {
        SoundManager.shared.stopMusic()
        stopSession(clearReconnect: true)
        screen = .menu
        startAttractMode()
    }

    // MARK: - Apple Game Center Online Play, Invite Codes, Friends & Reconnect

    public func startOnlineQuickMatch() {
        errorMessage = nil
        gameCenter.startOnlineMatch(inviteCode: nil)
    }

    public func createOnlineInviteRoom() -> String {
        let code = InviteCodeCodec.generate()
        activeInviteCode = code
        errorMessage = nil
        gameCenter.startOnlineMatch(inviteCode: code)
        return code
    }

    public func joinOnlineRoom(code: String) {
        let normalized = InviteCodeCodec.normalize(code)
        activeInviteCode = normalized
        errorMessage = nil
        gameCenter.joinRoomByInviteCode(normalized)
    }

    public func inviteFriendToOnlineMatch(_ friend: GameCenterFriend) {
        errorMessage = nil
        let code = activeInviteCode ?? InviteCodeCodec.generate()
        activeInviteCode = code
        gameCenter.startOnlineMatch(inviteCode: code, invitedFriends: [friend])
    }

    public func openGameCenterFriends() {
        gameCenter.openAddFriendsDashboard()
    }

    public func openGameCenterLeaderboard() {
        gameCenter.openLeaderboardDashboard()
    }

    public func refreshGameCenterFriends() {
        Task { await gameCenter.refreshFriends() }
    }

    public func reconnectToLastOnlineMatch() {
        errorMessage = nil
        gameCenter.attemptReconnect()
    }

    public func stopSession(clearReconnect: Bool = true) {
        stopSimulationLoop()
        skipKillcam()
        dashResetWorkItem?.cancel()
        dashResetWorkItem = nil
        spectateTargetId = nil
        activeTournament = nil
        SoundManager.shared.stopMusic()
        multipeer.stopAll()
        gameCenter.disconnectMatch(clearReconnect: clearReconnect)
        peerToPlayerId.removeAll()
        discoveredHosts.removeAll()
        isHost = false
        isSoloBotsMode = false
        isConnectedToHost = false
        activeInviteCode = nil
        transportMode = .solo
        errorMessage = nil
        statusMessage = nil
        teams = TeamConfig.defaults
        killFeed.removeAll()
        bannerCallout = nil
        localInput = PlayerInput()
        inputSeq = 0
        for fighter in engine.currentFighters {
            engine.removePlayer(id: fighter.id)
        }
        engine.returnToLobby()
        lastProcessedEventId = 0
        lastAppliedSnapshotTick = 0
        lastObservedRoundNumber = 0
        snapshot = engine.peekSnapshot()
    }

    // MARK: - Unified Input API (Touch, Keyboard & Game Controller)

    public func resetLocalInput() {
        dashResetWorkItem?.cancel()
        dashResetWorkItem = nil
        let hadActive = localInput.moveX != 0 || localInput.jumpPressed || localInput.dropPressed
            || localInput.dashPressed || localInput.swingPressed || localInput.aimAngle != nil
        localInput = PlayerInput()
        if hadActive {
            pushLocalInput(immediate: true)
        }
    }

    public func setMoveX(_ value: Double) {
        let clamped = max(-1, min(1, value))
        let wasMoving = abs(localInput.moveX) >= 0.01
        let nowStopped = abs(clamped) < 0.01
        if abs(localInput.moveX - clamped) < 0.005 && !(wasMoving && nowStopped) { return }
        localInput.moveX = nowStopped ? 0 : clamped
        // Stopping movement uses reliable delivery so dropped release packets never leave fighters running
        pushLocalInput(immediate: wasMoving && nowStopped)
    }

    public func triggerJump(_ pressed: Bool) {
        guard localInput.jumpPressed != pressed else { return }
        localInput.jumpPressed = pressed
        pushLocalInput(immediate: true)
    }

    public func triggerDrop(_ pressed: Bool) {
        guard localInput.dropPressed != pressed else { return }
        localInput.dropPressed = pressed
        pushLocalInput(immediate: true)
    }

    public func triggerDash() {
        dashResetWorkItem?.cancel()
        localInput.dashPressed = true
        pushLocalInput(immediate: true)
        if !isHost {
            // Immediately follow up with a reliable release on remote clients so rapid taps work and dash never sticks
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.localInput.dashPressed = false
                self.pushLocalInput(immediate: true)
            }
            dashResetWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: work)
        }
    }

    public func triggerUltimate() {
        localInput.ultimatePressed = true
        pushLocalInput(immediate: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self else { return }
            self.localInput.ultimatePressed = false
            self.pushLocalInput(immediate: !self.isHost)
        }
    }

    /// Hold `pressed = true` to charge a Heavy Smash; set `pressed = false` to release!
    public func setSwingHeld(_ pressed: Bool, aimAngle: Double? = nil, clearAimIfNil: Bool = false) {
        localInput.swingPressed = pressed
        if let aimAngle {
            localInput.aimAngle = aimAngle
        } else if !pressed || clearAimIfNil {
            localInput.aimAngle = nil
        }
        pushLocalInput(immediate: true)
    }

    /// Updates aim angle while holding SMASH using unreliable delivery to avoid flooding reliable packets.
    public func updateSwingAim(_ aimAngle: Double?) {
        guard localInput.swingPressed else { return }
        if localInput.aimAngle == aimAngle { return }
        localInput.aimAngle = aimAngle
        pushLocalInput(immediate: false)
    }

    public func triggerQuickSwing(aimAngle: Double? = nil) {
        setSwingHeld(true, aimAngle: aimAngle)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.setSwingHeld(false)
        }
    }

    private func pushLocalInput(immediate: Bool) {
        inputSeq &+= 1
        localInput.sequence = inputSeq
        if isHost {
            engine.submitInput(localInput, for: localPlayerId)
        } else if isConnectedToHost {
            sendMessageToHost(.input(playerId: localPlayerId, input: localInput), reliable: immediate)
        }
    }

    private func sendMessageToAll(_ message: NetworkMessage, reliable: Bool) {
        switch transportMode {
        case .solo:
            break
        case .nearbyMultipeer:
            multipeer.send(message, reliable: reliable)
        case .onlineGameCenter:
            gameCenter.send(message, toPlayerId: nil, reliable: reliable)
        }
    }

    private func sendMessageToHost(_ message: NetworkMessage, reliable: Bool) {
        switch transportMode {
        case .solo:
            break
        case .nearbyMultipeer:
            multipeer.sendToHost(message, reliable: reliable)
        case .onlineGameCenter:
            gameCenter.sendToHost(message, reliable: reliable)
        }
    }

    // MARK: - 60Hz Authoritative Host Simulation Loop

    private func startSimulationLoop() {
        stopSimulationLoop()
        tickAccumulator = 0
        let timer = Timer(timeInterval: GameConstants.fixedDeltaTime, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.stepHostTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        simulationTimer = timer
    }

    private func stopSimulationLoop() {
        simulationTimer?.invalidate()
        simulationTimer = nil
    }

    private func stepHostTick() {
        guard isHost else { return }
        if isPlayingKillcam { return }
        engine.submitInput(localInput, for: localPlayerId)
        if localInput.dashPressed {
            localInput.dashPressed = false
        }
        engine.step(dt: GameConstants.fixedDeltaTime)
        tickAccumulator += 1

        // Subtle tactile low-HP heartbeat when local hero is down to <= 2 HP in Final Duel!
        if snapshot.phase == .playing && snapshot.isFinalDuel {
            lowHPHeartbeatCooldown = max(0, lowHPHeartbeatCooldown - GameConstants.fixedDeltaTime)
            if lowHPHeartbeatCooldown <= 0,
               let me = snapshot.fighters.first(where: { $0.id == localPlayerId && $0.isAlive && $0.hp <= 2 })
            {
                _ = me
                lowHPHeartbeatCooldown = 1.15
                SoundManager.shared.playLowHPHeartbeat()
            }
        }

        let hasEvents = !engine.peekSnapshot().events.isEmpty
        if hasEvents || tickAccumulator >= GameConstants.snapshotIntervalTicks {
            tickAccumulator = 0
            let snap = engine.consumeSnapshot()
            applySnapshot(snap)
            if !isSoloBotsMode {
                sendMessageToAll(.snapshot(snap), reliable: hasEvents)
            }
        }
    }

    private func syncLocalSnapshot() {
        let snap = engine.consumeSnapshot()
        applySnapshot(snap)
    }

    private func broadcastReliableSnapshot() {
        let snap = engine.consumeSnapshot()
        applySnapshot(snap)
        if !isSoloBotsMode {
            sendMessageToAll(.snapshot(snap), reliable: true)
        }
    }

    private func applySnapshot(_ snap: GameSnapshot) {
        // Ignore stale out-of-order unreliable snapshots arriving on remote clients
        if !isHost && snap.tick > 0 && snap.tick < lastAppliedSnapshotTick && snap.phase == snapshot.phase {
            return
        }
        lastAppliedSnapshotTick = snap.tick

        let prevPhase = snapshot.phase
        self.snapshot = snap
        self.selectedMapId = snap.mapId
        self.seriesMode = snap.seriesMode
        self.teamMode = snap.teamMode
        self.teams = snap.teams
        self.gameMode = snap.gameMode
        self.rules = snap.rules
        self.arcadeStage = snap.arcadeStage
        onSnapshotUpdated?(snap)

        if !isHost {
            if snap.phase == .countdown || snap.phase == .playing || snap.phase == .roundOver {
                let enteredGame = (screen != .game)
                let newRoundStarted = (snap.roundNumber != lastObservedRoundNumber)
                    || (prevPhase == .roundOver && (snap.phase == .countdown || snap.phase == .playing))
                if enteredGame {
                    screen = .game
                    if transportMode == .onlineGameCenter {
                        gameCenter.setInActiveMatch(true)
                    }
                    SoundManager.shared.startMusic(theme: snap.mapId.map.theme, intense: snap.isFinalDuel)
                } else if newRoundStarted {
                    killFeed.removeAll()
                    SoundManager.shared.startMusic(theme: snap.mapId.map.theme, intense: snap.isFinalDuel)
                }
                lastObservedRoundNumber = snap.roundNumber
            } else if snap.phase == .lobby && screen == .game {
                SoundManager.shared.stopMusic()
                if transportMode == .onlineGameCenter {
                    gameCenter.setInActiveMatch(false)
                }
                resetLocalInput()
                screen = .lobby
            }
        }

        for event in snap.events where event.id > lastProcessedEventId {
            lastProcessedEventId = event.id
            handleCombatEvent(event)
        }
    }

    private func panForX(_ x: Double) -> Float {
        let w = max(1.0, snapshot.mapId.map.width)
        return Float((x / w) * 1.7 - 0.85)
    }

    private func handleCombatEvent(_ event: CombatEvent) {
        let involvesLocal = event.actorId == localPlayerId || event.targetId == localPlayerId
        let pan = panForX(event.x)

        switch event.kind {
        case .swing:
            SoundManager.shared.play(.swing, haptic: involvesLocal, pan: pan)
        case .heavySwing:
            SoundManager.shared.play(.heavySwing, haptic: involvesLocal, pan: pan)
        case .hit:
            let actor = snapshot.fighters.first(where: { $0.id == event.actorId })
            if let gw = actor?.activeGoldWeapon, (actor?.goldWeaponTimer ?? 0) > 0 {
                let elemSFX: SoundManager.SFX = {
                    switch gw {
                    case .goldAxe: return .fireRoar
                    case .goldScimitar: return .lightningZap
                    case .goldHalberd: return .waterSurge
                    case .goldMace: return .windWhoosh
                    case .goldHammer: return .voidDrop
                    }
                }()
                SoundManager.shared.play(elemSFX, haptic: involvesLocal, pan: pan)
            } else {
                SoundManager.shared.play(.hit, haptic: involvesLocal, pan: pan)
            }
        case .clash:
            SoundManager.shared.play(.clash, haptic: true, pan: pan)
        case .perfectParry:
            SoundManager.shared.play(.perfectParry, haptic: true, pan: pan)
            SoundManager.shared.play(.crowdGasp, haptic: false)
            if event.actorId == localPlayerId {
                PlayerStatsManager.shared.recordParry(hero: localStyle)
                syncAchievements()
            }
            if let text = event.detail {
                showCallout(text)
            }
        case .spectatorCheer:
            SoundManager.shared.play(.spectatorCheer, haptic: false, pan: pan)
        case .worldToyTrigger:
            switch event.detail {
            case "portal": SoundManager.shared.play(.portalWarp, haptic: involvesLocal, pan: pan)
            case "mushroom": SoundManager.shared.play(.mushroomBoing, haptic: involvesLocal, pan: pan)
            case "crumble": SoundManager.shared.play(.bridgeCrumble, haptic: involvesLocal, pan: pan)
            default: SoundManager.shared.play(.lightningZap, haptic: involvesLocal, pan: pan)
            }
        case .comboMilestone:
            SoundManager.shared.play(.crowdCheer, haptic: involvesLocal, pan: pan)
            if event.actorId == localPlayerId, let me = snapshot.fighters.first(where: { $0.id == localPlayerId }) {
                PlayerStatsManager.shared.recordCombo(me.comboCount)
            }
        case .ringOutKO:
            SoundManager.shared.play(.eliminated, haptic: true, pan: pan)
            SoundManager.shared.play(.crowdRoar, haptic: false)
            if event.actorId == localPlayerId {
                PlayerStatsManager.shared.recordKO(wasElemental: false, hero: localStyle)
                syncAchievements()
            }
            if let text = event.detail {
                showCallout("💥 RING-OUT!")
                appendKillFeed(id: event.id, text: text, accentHex: "#FF4D6D")
            }
        case .waveCleared:
            SoundManager.shared.play(.crowdCheer, haptic: true)
            if let wave = snapshot.waveState?.waveNumber {
                PlayerStatsManager.shared.recordWaveReached(wave, hero: localStyle)
                syncAchievements()
            }
            if let text = event.detail {
                showCallout(text)
                appendKillFeed(id: event.id, text: text, accentHex: "#34D399")
            }
        case .teammateRevived:
            SoundManager.shared.play(.crowdCheer, haptic: true, pan: pan)
            if let text = event.detail {
                showCallout(text)
                appendKillFeed(id: event.id, text: text, accentHex: "#34D399")
            }
        case .teamCrush:
            SoundManager.shared.play(.clash, haptic: true, pan: pan)
            SoundManager.shared.play(.crowdCheer, haptic: false, pan: pan)
            if let text = event.detail {
                showCallout(text)
                appendKillFeed(id: event.id, text: text, accentHex: "#FFD166")
            }
        case .wallSlam:
            SoundManager.shared.play(.wallSlam, haptic: involvesLocal, pan: pan)
        case .groundPoundLand:
            SoundManager.shared.play(.groundPound, haptic: involvesLocal, pan: pan)
        case .barricadeHit:
            SoundManager.shared.play(.barricadeHit, haptic: involvesLocal, pan: pan)
        case .barricadeBreak:
            SoundManager.shared.play(.barricadeBreak, haptic: true, pan: pan)
        case .pickupSpawn:
            if let text = event.detail {
                appendKillFeed(id: event.id, text: "SPAWNED: \(text)", accentHex: "#64DFDF")
            }
        case .pickupCollect:
            SoundManager.shared.play(.pickupCollect, haptic: involvesLocal, pan: pan)
            if let text = event.detail {
                showCallout(text)
            }
        case .eliminated:
            SoundManager.shared.play(.eliminated, haptic: true, pan: pan)
            if let actor = snapshot.fighters.first(where: { $0.id == event.actorId }),
               let victim = snapshot.fighters.first(where: { $0.id == event.targetId })
            {
                let cutIn = KOCutInItem(
                    id: event.id,
                    strikerName: actor.name,
                    strikerStyle: actor.fighterStyle,
                    victimName: victim.name,
                    quip: actor.fighterStyle.koQuip
                )
                activeKOCutIn = cutIn
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    if self?.activeKOCutIn?.id == cutIn.id {
                        self?.activeKOCutIn = nil
                    }
                }
            }
            if event.actorId == localPlayerId {
                let me = snapshot.fighters.first(where: { $0.id == localPlayerId })
                let wasElem = (me?.goldWeaponTimer ?? 0) > 0
                PlayerStatsManager.shared.recordKO(wasElemental: wasElem, hero: localStyle)
                syncAchievements()
            }
            if event.targetId == localPlayerId {
                // Auto-lock Spectator Camera onto a living survivor!
                spectateTargetId = snapshot.fighters.first(where: { $0.isAlive && $0.id != localPlayerId })?.id
            }
            if let text = event.detail {
                appendKillFeed(id: event.id, text: text, accentHex: "#FF9B85")
            }
        case .finalDuel:
            SoundManager.shared.play(.finalDuel, haptic: true)
            SoundManager.shared.startMusic(theme: snapshot.mapId.map.theme, intense: true)
            showCallout("FINAL DUEL!")
        case .jumpPad:
            SoundManager.shared.play(.jumpPad, haptic: involvesLocal, pan: pan)
        case .dash:
            SoundManager.shared.play(.dash, haptic: involvesLocal, pan: pan)
        case .land:
            SoundManager.shared.play(.land, haptic: false, pan: pan)
        case .countdownTick:
            SoundManager.shared.play(.countdown, haptic: true)
        case .roundStart:
            SoundManager.shared.play(.roundStart, haptic: true)
            spectateTargetId = nil
            let stats = PlayerStatsManager.shared
            engine.setFighterCosmetics(
                playerId: localPlayerId,
                tier: stats.masteryTier(for: localStyle),
                variant: stats.outfitVariant(for: localStyle),
                title: stats.stats.equippedTitle
            )
            showCallout("BRAWL!")
        case .roundWin, .seriesWin:
            SoundManager.shared.play(event.kind == .seriesWin ? .seriesVictory : .victory, haptic: true)
            if let text = event.detail {
                appendKillFeed(id: event.id, text: text, accentHex: "#FFD166")
            }
            let won = localPlayerWonCurrentRound()
            let finishedArcade = won && snapshot.gameMode == .arcadeLadder && snapshot.arcadeStage >= 5
            let isDaily = (snapshot.dailyChallengeTitle != nil) && (activeTournament == nil)
            PlayerStatsManager.shared.recordRoundFinish(
                won: won,
                hero: localStyle,
                mode: snapshot.gameMode,
                completedArcadeLadder: finishedArcade,
                isDailyChallenge: isDaily
            )
            if var tourney = activeTournament, let wid = snapshot.winnerId {
                tourney.recordCurrentMatchWinner(winnerId: wid)
                if tourney.champion?.id == localPlayerId {
                    PlayerStatsManager.shared.recordTournamentWin(hero: localStyle)
                }
                activeTournament = tourney
            }
            if won {
                gameCenter.recordMatchWin()
            }
            syncAchievements()
            startFinalKillcamIfAvailable()
        case .crownPickup:
            SoundManager.shared.play(.crownPickup, haptic: involvesLocal, pan: pan)
            if let text = event.detail {
                showCallout(text)
                appendKillFeed(id: event.id, text: text, accentHex: "#FFD166")
            }
        case .crownDrop:
            SoundManager.shared.play(.clash, haptic: involvesLocal, pan: pan)
            if let text = event.detail {
                appendKillFeed(id: event.id, text: text, accentHex: "#FFB703")
            }
        case .stormWarning:
            SoundManager.shared.play(.stormWarning, haptic: true)
            SoundManager.shared.startMusic(theme: snapshot.mapId.map.theme, intense: true)
            showCallout("⚡ SUDDEN DEATH STORM!")
        case .emote:
            SoundManager.shared.play(.emotePop, haptic: involvesLocal, pan: pan)
        case .ultimateCast:
            SoundManager.shared.play(.ultimateCast, haptic: true, pan: pan)
            SoundManager.shared.play(.crowdRoar, haptic: false)
            if event.actorId == localPlayerId {
                PlayerStatsManager.shared.recordUltimateCast(hero: localStyle)
            }
            if let text = event.detail {
                showCallout(text)
                appendKillFeed(id: event.id, text: text, accentHex: "#FFD166")
            }
        case .hazardWarning:
            SoundManager.shared.play(.hazardWarning, haptic: true)
            if let text = event.detail {
                showCallout(text)
            }
        case .hazardHit:
            SoundManager.shared.play(.wallSlam, haptic: involvesLocal, pan: pan)
        }
    }

    private func syncAchievements() {
        for badge in PlayerStatsManager.shared.badges where badge.unlocked {
            gameCenter.reportAchievement(id: badge.id, percentComplete: 100.0)
        }
    }

    private func localPlayerWonCurrentRound() -> Bool {
        if snapshot.teamMode.isTeamBattle {
            let myTeamId = snapshot.fighters.first(where: { $0.id == localPlayerId })?.teamId
            return myTeamId != nil && myTeamId == snapshot.winnerTeamId
        }
        return snapshot.winnerId == localPlayerId
    }

    private func showCallout(_ text: String) {
        bannerCallout = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) { [weak self] in
            if self?.bannerCallout == text {
                self?.bannerCallout = nil
            }
        }
    }

    private func appendKillFeed(id: UInt64, text: String, accentHex: String) {
        killFeed.append(KillFeedItem(id: id, text: text, accentHex: accentHex))
        if killFeed.count > 4 {
            killFeed.removeFirst(killFeed.count - 4)
        }
    }

    // MARK: - Multipeer Callbacks

    private func wireMultipeerCallbacks() {
        multipeer.onDiscoveredHostsChanged = { [weak self] hosts in
            self?.discoveredHosts = hosts
        }

        multipeer.onConnectionError = { [weak self] message in
            self?.errorMessage = message
        }

        multipeer.onPeerConnected = { [weak self] peerID in
            guard let self else { return }
            if self.isHost {
                self.statusMessage = "\(peerID.displayName) connected."
            } else {
                // In MCSession's full mesh, ignore non-host peer connections so clients don't send duplicate joinRequests!
                guard peerID == self.multipeer.hostPeerID else { return }
                self.isConnectedToHost = true
                self.statusMessage = "Connected! Joining arena..."
                self.multipeer.sendToHost(
                    .joinRequest(
                        playerId: self.localPlayerId,
                        playerName: self.playerName,
                        style: self.localStyle,
                        hammer: self.localHammer
                    ),
                    reliable: true
                )
            }
        }

        multipeer.onPeerDisconnected = { [weak self] peerID in
            guard let self else { return }
            if self.isHost {
                if let playerId = self.peerToPlayerId[peerID.displayName] {
                    if self.engine.phase == .playing || self.engine.phase == .countdown {
                        self.engine.markPlayerDisconnected(id: playerId, graceSeconds: 60.0)
                    } else {
                        self.peerToPlayerId.removeValue(forKey: peerID.displayName)
                        self.engine.removePlayer(id: playerId)
                    }
                    self.broadcastReliableSnapshot()
                }
            } else {
                // Only treat disconnect of the actual host peer as a host disconnect!
                guard peerID == self.multipeer.hostPeerID else { return }
                self.isConnectedToHost = false
                self.resetLocalInput()
                self.errorMessage = "Disconnected from host."
                SoundManager.shared.stopMusic()
                self.screen = .lobby
            }
        }

        multipeer.onMessageReceived = { [weak self] message, peerID in
            guard let self else { return }
            self.handleNetworkMessage(message, senderKey: peerID.displayName, multipeerPeer: peerID, gcPlayerId: nil)
        }
    }

    // MARK: - Apple Game Center Callbacks

    private func wireGameCenterCallbacks() {
        gameCenter.onMatchError = { [weak self] msg in
            self?.errorMessage = msg
        }

        gameCenter.onMatchConnected = { [weak self] isMatchHost, localId, roomCode, isReconnectAttempt in
            guard let self else { return }
            self.stopSimulationLoop()
            self.stopAttractMode()
            SoundManager.shared.stopMusic()
            self.multipeer.stopAll()
            self.peerToPlayerId.removeAll()
            self.killFeed.removeAll()
            self.bannerCallout = nil
            self.lastProcessedEventId = 0
            self.lastAppliedSnapshotTick = 0
            self.lastObservedRoundNumber = 0
            self.resetLocalInput()
            self.transportMode = .onlineGameCenter
            self.isSoloBotsMode = false
            self.isHost = isMatchHost
            self.localPlayerId = localId
            self.activeInviteCode = roomCode
            self.isConnectedToHost = !isMatchHost
            self.errorMessage = nil

            if !self.gameCenter.localDisplayName.isEmpty {
                self.playerName = String(self.gameCenter.localDisplayName.prefix(14))
            }

            if isMatchHost {
                for f in self.engine.currentFighters {
                    self.engine.removePlayer(id: f.id)
                }
                self.engine.returnToLobby()
                self.engine.selectMap(self.selectedMapId)
                self.engine.setSeriesMode(self.seriesMode)
                self.engine.setTeamMode(self.teamMode)
                for t in self.teams {
                    self.engine.updateTeamName(teamId: t.id, name: t.name)
                    self.engine.updateTeamColor(teamId: t.id, colorHex: t.colorHex)
                }
                _ = self.engine.addPlayer(
                    id: localId,
                    name: self.playerName,
                    isBot: false,
                    isHost: true,
                    style: self.localStyle,
                    hammer: self.localHammer
                )
                self.statusMessage = roomCode.map { "Online Game Center Room • Code \($0)" } ?? "Online Game Center Arena"
                self.broadcastReliableSnapshot()
            } else if isReconnectAttempt {
                self.statusMessage = "Reconnecting to host via Game Center..."
                self.gameCenter.sendToHost(
                    .reconnectRequest(playerId: localId, playerName: self.playerName),
                    reliable: true
                )
            } else {
                self.statusMessage = "Connected online via Game Center! Syncing with host..."
                self.gameCenter.sendToHost(
                    .joinRequest(
                        playerId: localId,
                        playerName: self.playerName,
                        style: self.localStyle,
                        hammer: self.localHammer
                    ),
                    reliable: true
                )
            }
            self.screen = .lobby
        }

        gameCenter.onPlayerConnected = { [weak self] pid, displayName in
            guard let self else { return }
            if self.isHost {
                if let existing = self.engine.reconnectPlayer(id: pid) {
                    self.statusMessage = "\(existing.name) reconnected!"
                    self.gameCenter.send(
                        .reconnectAccepted(assignedPlayerId: existing.id, slotIndex: existing.slotIndex),
                        toPlayerId: pid,
                        reliable: true
                    )
                    self.broadcastReliableSnapshot()
                } else {
                    self.statusMessage = "\(displayName) joined online."
                    self.broadcastReliableSnapshot()
                }
            } else if pid == self.gameCenter.hostGamePlayerID {
                // Retry joinRequest if host connected after initial attachment
                self.gameCenter.sendToHost(
                    .joinRequest(
                        playerId: self.localPlayerId,
                        playerName: self.playerName,
                        style: self.localStyle,
                        hammer: self.localHammer
                    ),
                    reliable: true
                )
            }
        }

        gameCenter.onPlayerDisconnected = { [weak self] pid in
            guard let self else { return }
            if self.isHost {
                if self.engine.phase == .playing || self.engine.phase == .countdown {
                    // Preserve fighter for 60s with temporary A* AI pilot!
                    self.engine.markPlayerDisconnected(id: pid, graceSeconds: 60.0)
                    self.statusMessage = "Player disconnected — AI sub active for 60s reconnect."
                } else {
                    self.engine.removePlayer(id: pid)
                }
                self.broadcastReliableSnapshot()
            } else if pid == self.gameCenter.hostGamePlayerID {
                SoundManager.shared.stopMusic()
                self.resetLocalInput()
                self.gameCenter.disconnectMatch(clearReconnect: false)
                self.isConnectedToHost = false
                self.errorMessage = "Connection to host interrupted. Tap Reconnect within 60s."
                self.screen = .menu
                self.startAttractMode()
            }
        }

        gameCenter.onMessageReceived = { [weak self] message, senderId in
            guard let self else { return }
            self.handleNetworkMessage(message, senderKey: senderId, multipeerPeer: nil, gcPlayerId: senderId)
        }
    }

    private func sendDirectReply(_ message: NetworkMessage, multipeerPeer: MCPeerID?, gcPlayerId: String?) {
        if let peer = multipeerPeer {
            multipeer.send(message, to: [peer], reliable: true)
        } else if let gcId = gcPlayerId {
            gameCenter.send(message, toPlayerId: gcId, reliable: true)
        }
    }

    private func handleNetworkMessage(_ message: NetworkMessage, senderKey: String, multipeerPeer: MCPeerID?, gcPlayerId: String?) {
        switch message {
        case .joinRequest(let playerId, let name, let style, let hammer):
            guard isHost else { return }
            // Check if this is a returning player reconnecting within grace window!
            if let reconnected = engine.reconnectPlayer(id: playerId) {
                rebindPeerKey(senderKey, toPlayerId: reconnected.id)
                sendDirectReply(.reconnectAccepted(assignedPlayerId: reconnected.id, slotIndex: reconnected.slotIndex), multipeerPeer: multipeerPeer, gcPlayerId: gcPlayerId)
                broadcastReliableSnapshot()
                return
            }
            let result = engine.addPlayer(
                id: playerId,
                name: name,
                isBot: false,
                isHost: false,
                style: style,
                hammer: hammer,
                replaceBotIfFull: true
            )
            switch result {
            case .success(let fighter):
                rebindPeerKey(senderKey, toPlayerId: fighter.id)
                sendDirectReply(.joinAccepted(assignedPlayerId: fighter.id, slotIndex: fighter.slotIndex), multipeerPeer: multipeerPeer, gcPlayerId: gcPlayerId)
                broadcastReliableSnapshot()
            case .failure(let err):
                sendDirectReply(.joinRejected(reason: err.message), multipeerPeer: multipeerPeer, gcPlayerId: gcPlayerId)
            }

        case .reconnectRequest(let playerId, _):
            guard isHost else { return }
            if let restored = engine.reconnectPlayer(id: playerId) {
                rebindPeerKey(senderKey, toPlayerId: restored.id)
                sendDirectReply(.reconnectAccepted(assignedPlayerId: restored.id, slotIndex: restored.slotIndex), multipeerPeer: multipeerPeer, gcPlayerId: gcPlayerId)
                broadcastReliableSnapshot()
            } else {
                sendDirectReply(.joinRejected(reason: "Match ended or reconnect window expired."), multipeerPeer: multipeerPeer, gcPlayerId: gcPlayerId)
            }

        case .joinAccepted(let assignedId, _):
            localPlayerId = assignedId
            isConnectedToHost = true
            statusMessage = "Joined! Waiting for host to start..."

        case .reconnectAccepted(let assignedId, _):
            localPlayerId = assignedId
            isConnectedToHost = true
            errorMessage = nil
            statusMessage = "Reconnected to match!"

        case .joinRejected(let reason):
            SoundManager.shared.stopMusic()
            resetLocalInput()
            multipeer.stopAll()
            gameCenter.disconnectMatch(clearReconnect: true)
            isConnectedToHost = false
            errorMessage = reason
            screen = .lobby

        case .updateCustomization(let playerId, let style, let hammer):
            guard isHost else { return }
            engine.updateCustomization(playerId: playerId, style: style, hammer: hammer)
            broadcastReliableSnapshot()

        case .input(let playerId, let input):
            guard isHost else { return }
            engine.submitInput(input, for: playerId)

        case .snapshot(let snap):
            guard !isHost && isConnectedToHost else { return }
            applySnapshot(snap)

        case .startMatchRequest:
            if isHost { startMatch() }

        case .rematchRequest:
            if isHost { startNextRound() }

        case .emote(let playerId, let emote):
            guard isHost else { return }
            engine.triggerEmote(playerId: playerId, emote: emote)
            broadcastReliableSnapshot()
        }
    }

    private func rebindPeerKey(_ senderKey: String, toPlayerId playerId: String) {
        for (existingKey, existingId) in peerToPlayerId where existingId == playerId && existingKey != senderKey {
            peerToPlayerId.removeValue(forKey: existingKey)
        }
        peerToPlayerId[senderKey] = playerId
    }
}
