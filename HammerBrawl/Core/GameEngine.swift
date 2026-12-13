import Foundation

public enum JoinError: Error, Equatable, Sendable {
    case roomFull
    case duplicatePlayer
    case matchAlreadyRunning

    public var message: String {
        switch self {
        case .roomFull: return "Arena is full (\(GameConstants.maxPlayers)/\(GameConstants.maxPlayers) players max)."
        case .duplicatePlayer: return "Player is already in the arena."
        case .matchAlreadyRunning: return "A match is already in progress."
        }
    }
}

/// Authoritative 60Hz 2D Arena Simulation Engine.
/// Supports 3 multi-level choke-point maps, moving lifts, smashable barricades,
/// choke-point power-ups, charged heavy smashes, aerial ground-pounds, wall-slams,
/// hitstop freeze-frames, slow-mo K.O.s, tournament series, and 4-player max enforcement.
public final class GameEngine {
    public private(set) var map: ArenaMap
    public private(set) var seriesMode: MatchSeriesMode = .firstTo3
    public private(set) var gameMode: ArenaGameMode = .brawl
    public private(set) var rules: CustomRoomRules = .default
    public private(set) var arcadeStage: Int = 1
    public private(set) var teamMode: TeamMode = .freeForAll
    public private(set) var teams: [TeamConfig] = TeamConfig.defaults
    public private(set) var phase: MatchPhase = .lobby
    public private(set) var tick: UInt64 = 0
    public private(set) var roundNumber: Int = 0
    public private(set) var countdownRemaining: Double = 0
    public private(set) var winnerId: String?
    public private(set) var winnerTeamId: Int?
    public private(set) var winnerName: String?
    public private(set) var seriesChampionId: String?
    public private(set) var seriesChampionTeamId: Int?
    public private(set) var seriesChampionName: String?
    public private(set) var isFinalDuel: Bool = false
    public private(set) var crown: CrownState? = nil
    public private(set) var storm: StormRingState = .inactive
    public private(set) var hazard: StageHazardState? = nil
    public private(set) var worldToys: [WorldToyState] = []
    public private(set) var waveState: WaveSurvivalState? = nil
    public private(set) var dailyChallengeTitle: String? = nil
    public private(set) var lastPodium: [PodiumEntry] = []
    public private(set) var lastAwards: [MatchAward] = []
    public private(set) var killcamFrames: [GameSnapshot] = []

    private var eliminationCounter: Int = 0
    private var portalCooldowns: [String: Double] = [:]
    private var toyTimers: [String: Double] = [:]
    private var lastAttackerByVictim: [String: String] = [:]
    private var metroPhaseSign: Double = 1.0
    private var stormDamageCooldowns: [String: Double] = [:]
    private var announcedStorm: Bool = false
    private var crownDropCooldown: Double = 0
    private var hazardCooldown: Double = 11.0
    private var hazardTimer: Double = 0
    private var hazardHitCooldowns: [String: Double] = [:]
    private var dojoRespawnTimers: [String: Double] = [:]
    private var lastSubmittedUltimateHeld: [String: Bool] = [:]
    private var latchedUltimate: [String: Bool] = [:]

    private var fighters: [FighterState] = []
    private var movingPlatforms: [MovingPlatformState] = []
    private var barricades: [BarricadeState] = []
    private var activePickups: [ArenaPickupState] = []
    private var pickupLifetimes: [UInt64: Double] = [:]
    private var pickupSpawnTimer: Double = GameConstants.initialPickupDelay
    private var nextPickupId: UInt64 = 1
    private var matchElapsed: Double = 0
    private var navGraph: ArenaNavGraph = ArenaNavGraph(map: .neonCybergrid)
    private var spawnSurfaceCache: [Rect2D] = []
    private var rng: SeededGenerator

    // Juice timers
    private var hitstopTimer: Double = 0
    private var slowMoTimer: Double = 0
    private var announcedFinalDuel: Bool = false
    private var initialFighterCount: Int = 0

    private var runtime: [String: FighterRuntime] = [:]
    private var pendingInputs: [String: PlayerInput] = [:]
    private var lastInputSequence: [String: UInt32] = [:]
    private var lastSubmittedJumpHeld: [String: Bool] = [:]
    private var lastSubmittedDashHeld: [String: Bool] = [:]
    private var lastSubmittedSwingHeld: [String: Bool] = [:]
    private var latchedJump: [String: Bool] = [:]
    private var latchedDrop: [String: Bool] = [:]
    private var latchedDash: [String: Bool] = [:]
    private var latchedSwingTap: [String: Bool] = [:]

    private var nextEventId: UInt64 = 1
    private var eventQueue: [CombatEvent] = []
    private var lastCountdownWhole: Int = 0
    private var botCounter: Int = 0

    private struct FighterRuntime {
        var coyoteTimer: Double = 0
        var jumpBufferTimer: Double = 0
        var dropThroughTimer: Double = 0
        var jumpPadCooldown: Double = 0
        var swingHitIds: Set<String> = []
        var swingBarricadeIds: Set<String> = []
        var clashedThisSwing: Bool = false
        var prevJumpHeld: Bool = false
        var prevDashHeld: Bool = false
        var prevSwingHeld: Bool = false
        var chargeHoldTime: Double = 0
        var lastSwingAim: Double? = nil
        var wasGrounded: Bool = false
        var botThinkTimer: Double = 0
        var botStrafeDir: Double = 1
        var botJumpCooldown: Double = 0
        var botSwingDelay: Double = 0
        var botChargeTarget: Double = 0
        // A* NavGraph pathfinding & anti-stuck state
        var botPathSteps: [NavPathStep] = []
        var botRepathTimer: Double = 0
        var botLastEdgeKey: Int = -1
        var botBlockedEdges: [Int: Double] = [:]
        var botStuckCheckTimer: Double = 0.55
        var botStuckAnchorX: Double = 0
        var botStuckAnchorY: Double = 0
        var botEscapeTimer: Double = 0
        var botEscapeDir: Double = 1
        var botAimOverride: Double? = nil
    }

    public init(map: ArenaMap = .neonCybergrid, rngSeed: UInt64 = 0x5EED_CAFE_BEEF_1234) {
        self.map = map
        self.rng = SeededGenerator(seed: rngSeed)
        self.navGraph = ArenaNavGraph(map: map)
        self.spawnSurfaceCache = Self.buildSpawnSurfaces(for: map)
        resetDynamicMapObjects()
    }

    public var currentFighters: [FighterState] { fighters }
    public var currentBarricades: [BarricadeState] { barricades }
    public var currentMovingPlatforms: [MovingPlatformState] { movingPlatforms }
    public var currentPickups: [ArenaPickupState] { activePickups }
    public var currentPickup: ArenaPickupState? { activePickups.first }

    // MARK: - Lobby & Configuration

    public func selectMap(_ mapId: ArenaMapId) {
        guard phase == .lobby || phase == .roundOver else { return }
        self.map = mapId.map
        self.navGraph = ArenaNavGraph(map: self.map)
        self.spawnSurfaceCache = Self.buildSpawnSurfaces(for: self.map)
        resetDynamicMapObjects()
        repositionFightersToSpawns()
    }

    public func setSeriesMode(_ mode: MatchSeriesMode) {
        guard phase == .lobby || phase == .roundOver else { return }
        if self.seriesMode != mode && phase == .roundOver {
            resetSeriesScores()
        }
        self.seriesMode = mode
    }

    public func setGameMode(_ mode: ArenaGameMode) {
        guard phase == .lobby || phase == .roundOver else { return }
        if self.gameMode != mode && phase == .roundOver {
            resetSeriesScores()
        }
        self.gameMode = mode
        if mode == .arcadeLadder {
            self.arcadeStage = 1
        }
    }

    public func setRules(_ newRules: CustomRoomRules) {
        guard phase == .lobby || phase == .roundOver else { return }
        self.rules = newRules
        for i in fighters.indices {
            let hpTarget = fighters[i].isBoss ? newRules.hpPreset.rawValue + 5 : newRules.hpPreset.rawValue
            fighters[i].maxHP = hpTarget
            fighters[i].hp = hpTarget
        }
    }

    public func setArcadeStage(_ stage: Int) {
        self.arcadeStage = max(1, min(5, stage))
    }

    public func markFighterAsBoss(id: String, isBoss: Bool) {
        if let idx = fighters.firstIndex(where: { $0.id == id }) {
            fighters[idx].isBoss = isBoss
            let targetHP = isBoss ? rules.hpPreset.rawValue + 5 : rules.hpPreset.rawValue
            fighters[idx].maxHP = targetHP
            fighters[idx].hp = targetHP
        }
    }

    public func setDailyChallengeTitle(_ title: String?) {
        self.dailyChallengeTitle = title
    }

    public func spawnDojoWeapon(_ kind: PickupKind, near playerId: String) {
        guard let f = fighters.first(where: { $0.id == playerId }) else { return }
        let px = max(90, min(map.width - 90, f.x + f.facing * 85))
        let py = max(80, min(map.height - 90, f.y + 18))
        let pickup = ArenaPickupState(id: nextPickupId, kind: kind, x: px, y: py)
        pickupLifetimes[pickup.id] = 24.0
        nextPickupId += 1
        activePickups.append(pickup)
        emit(.pickupSpawn, x: px, y: py, detail: kind.title)
    }

    public func fillDojoRage(playerId: String) {
        if let idx = fighters.firstIndex(where: { $0.id == playerId }) {
            fighters[idx].rage = 100.0
        }
    }

    public func triggerEmote(playerId: String, emote: EmoteKind) {
        guard let idx = fighters.firstIndex(where: { $0.id == playerId }) else { return }
        let text = emote.renderedText(for: fighters[idx].fighterStyle)
        fighters[idx].activeEmote = text
        fighters[idx].emoteTimer = 2.6
        emit(.emote, x: fighters[idx].x, y: fighters[idx].y + 42, actorId: playerId, detail: text)
    }

    public func setTeamMode(_ mode: TeamMode) {
        guard phase == .lobby || phase == .roundOver else { return }
        if self.teamMode != mode && phase == .roundOver {
            resetSeriesScores()
        }
        self.teamMode = mode
        if !mode.isTeamBattle {
            for i in fighters.indices {
                fighters[i].teamId = nil
            }
        } else {
            balanceTeams()
        }
    }

    private func resetSeriesScores() {
        roundNumber = 0
        seriesChampionId = nil
        seriesChampionTeamId = nil
        seriesChampionName = nil
        for i in fighters.indices {
            fighters[i].roundWins = 0
        }
        for t in teams.indices {
            teams[t].roundWins = 0
        }
    }

    public func updateTeamName(teamId: Int, name: String) {
        guard let idx = teams.firstIndex(where: { $0.id == teamId }) else { return }
        let cleaned = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(14))
        teams[idx].name = cleaned.isEmpty ? "Team \(teamId + 1)" : cleaned
    }

    public func updateTeamColor(teamId: Int, colorHex: String) {
        guard let idx = teams.firstIndex(where: { $0.id == teamId }) else { return }
        teams[idx].colorHex = colorHex
    }

    public func cycleFighterTeam(fighterId: String) {
        guard teamMode.isTeamBattle, phase == .lobby || phase == .roundOver else { return }
        guard let idx = fighters.firstIndex(where: { $0.id == fighterId }) else { return }
        let cur = fighters[idx].teamId ?? 0
        fighters[idx].teamId = (cur + 1) % teamMode.teamCount
    }

    public func balanceTeams() {
        guard teamMode.isTeamBattle else { return }
        let count = teamMode.teamCount
        for i in fighters.indices {
            fighters[i].teamId = i % count
        }
    }

    public func areTeammates(_ a: FighterState, _ b: FighterState) -> Bool {
        guard teamMode.isTeamBattle, let ta = a.teamId, let tb = b.teamId else { return false }
        return ta == tb
    }

    public func updateCustomization(playerId: String, style: FighterStyle, hammer: HammerStyle) {
        guard let idx = fighters.firstIndex(where: { $0.id == playerId }) else { return }
        fighters[idx].fighterStyle = style
        fighters[idx].hammerStyle = hammer
    }

    public func setFighterMasteryTier(playerId: String, tier: MasteryTier) {
        guard let idx = fighters.firstIndex(where: { $0.id == playerId }) else { return }
        fighters[idx].masteryTier = tier
    }

    public func setFighterCosmetics(
        playerId: String,
        tier: MasteryTier,
        variant: OutfitColorVariant,
        title: String?
    ) {
        guard let idx = fighters.firstIndex(where: { $0.id == playerId }) else { return }
        fighters[idx].masteryTier = tier
        fighters[idx].outfitVariant = variant
        fighters[idx].equippedTitle = title
    }

    public func applyPartyPreset(_ preset: PartyPreset) {
        rules = preset.applied(to: rules)
    }

    public func emitSpectatorCheer(playerId: String, emoji: String) {
        guard phase == .playing else { return }
        let name = fighters.first(where: { $0.id == playerId })?.name ?? "Fan"
        emit(.spectatorCheer, x: map.width * 0.5, y: map.height * 0.72, actorId: playerId, detail: "\(emoji) \(name)")
    }

    public func debugSetPosition(id: String, x: Double, y: Double) {
        guard let idx = fighters.firstIndex(where: { $0.id == id }) else { return }
        fighters[idx].x = x
        fighters[idx].y = y
        fighters[idx].vx = 0
        fighters[idx].vy = 0
    }

    public func cycleBotStyle(botId: String) {
        guard phase == .lobby || phase == .roundOver else { return }
        guard let idx = fighters.firstIndex(where: { $0.id == botId && $0.isBot }) else { return }
        let nextStyle = fighters[idx].fighterStyle.next
        fighters[idx].fighterStyle = nextStyle
        fighters[idx].name = nextStyle.defaultBotName
    }

    public func randomizeBotStyles() {
        guard phase == .lobby || phase == .roundOver else { return }
        var used = Set(fighters.filter { !$0.isBot }.map(\.fighterStyle))
        var pool = FighterStyle.allCases.filter { !used.contains($0) }.shuffled(using: &rng)
        for i in fighters.indices where fighters[i].isBot {
            let pick = pool.isEmpty ? FighterStyle.allCases.randomElement(using: &rng)! : pool.removeFirst()
            used.insert(pick)
            fighters[i].fighterStyle = pick
            fighters[i].name = pick.defaultBotName
        }
    }

    @discardableResult
    public func addPlayer(
        id: String,
        name: String,
        isBot: Bool = false,
        isHost: Bool = false,
        style: FighterStyle? = nil,
        hammer: HammerStyle? = nil,
        replaceBotIfFull: Bool = false
    ) -> Result<FighterState, JoinError> {
        if fighters.contains(where: { $0.id == id }) {
            return .failure(.duplicatePlayer)
        }
        if phase != .lobby && phase != .roundOver {
            return .failure(.matchAlreadyRunning)
        }
        if fighters.count >= GameConstants.maxPlayers {
            if replaceBotIfFull, !isBot, let botIndex = fighters.lastIndex(where: { $0.isBot }) {
                let removed = fighters.remove(at: botIndex)
                cleanupPlayerState(id: removed.id)
            } else {
                return .failure(.roomFull)
            }
        }

        let usedSlots = Set(fighters.map(\.slotIndex))
        let slotIndex = (0..<GameConstants.maxPlayers).first { !usedSlots.contains($0) } ?? fighters.count
        let spawn = map.spawns[slotIndex % map.spawns.count]
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? GameConstants.palettes[slotIndex % GameConstants.palettes.count].name
            : String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(14))

        let usedStyles = Set(fighters.map(\.fighterStyle))
        let defaultStyle = FighterStyle.allCases.first(where: { !usedStyles.contains($0) })
            ?? FighterStyle.allCases[slotIndex % FighterStyle.allCases.count]
        let defaultHammer = HammerStyle.allCases[slotIndex % HammerStyle.allCases.count]

        let assignedTeam: Int?
        if teamMode.isTeamBattle {
            // Assign to whichever active team currently has the fewest members
            let counts = (0..<teamMode.teamCount).map { tid in
                (tid, fighters.filter { $0.teamId == tid }.count)
            }
            assignedTeam = counts.min(by: { $0.1 < $1.1 })?.0 ?? (slotIndex % teamMode.teamCount)
        } else {
            assignedTeam = nil
        }

        let fighter = FighterState(
            id: id,
            name: cleanName,
            slotIndex: slotIndex,
            teamId: assignedTeam,
            isBot: isBot,
            isHost: isHost,
            isDisconnected: false,
            reconnectGraceRemaining: 0,
            fighterStyle: style ?? defaultStyle,
            hammerStyle: hammer ?? defaultHammer,
            x: spawn.x,
            y: spawn.y,
            vx: 0,
            vy: 0,
            facing: spawn.facing,
            isGrounded: false,
            isWallSliding: false,
            wallDir: 0,
            airJumpsRemaining: 1,
            isGroundPounding: false,
            hp: GameConstants.maxHP,
            maxHP: GameConstants.maxHP,
            isAlive: true,
            invulnerableTimer: 0,
            hitStunTimer: 0,
            dashTimer: 0,
            dashCooldown: 0,
            magmaHammerTimer: 0,
            quicksilverTimer: 0,
            activeGoldWeapon: nil,
            goldWeaponTimer: 0,
            swingPhase: .idle,
            swingTimer: 0,
            swingCooldown: 0,
            swingAngle: spawn.facing >= 0 ? 0 : .pi,
            swingDirection: 1,
            chargeProgress: 0,
            hitsLanded: 0,
            clashesWon: 0,
            eliminations: 0,
            roundWins: 0
        )

        fighters.append(fighter)
        fighters.sort { $0.slotIndex < $1.slotIndex }
        runtime[id] = FighterRuntime()
        pendingInputs[id] = PlayerInput()
        return .success(fighter)
    }

    @discardableResult
    public func addBot(preferredStyle: FighterStyle? = nil) -> Result<FighterState, JoinError> {
        botCounter += 1
        let usedSlots = Set(fighters.map(\.slotIndex))
        let slot = (0..<GameConstants.maxPlayers).first { !usedSlots.contains($0) } ?? 0
        let usedStyles = Set(fighters.map(\.fighterStyle))
        let allStyles = FighterStyle.allCases
        let style = preferredStyle
            ?? allStyles.first(where: { !usedStyles.contains($0) })
            ?? allStyles[(botCounter - 1) % allStyles.count]
        return addPlayer(
            id: "bot-\(botCounter)-\(slot)",
            name: style.defaultBotName,
            isBot: true,
            isHost: false,
            style: style
        )
    }

    public func removeLastBot() {
        guard let idx = fighters.lastIndex(where: { $0.isBot }) else { return }
        let removed = fighters.remove(at: idx)
        cleanupPlayerState(id: removed.id)
    }

    public func removePlayer(id: String) {
        fighters.removeAll { $0.id == id }
        cleanupPlayerState(id: id)
        if phase == .playing {
            checkVictoryCondition()
        } else if phase == .countdown && fighters.count < GameConstants.minPlayersToStart {
            phase = .lobby
        }
    }

    /// Keeps a disconnected human fighter alive in-match for 60s with temporary A* AI pilot
    /// so they can seamlessly reconnect without losing their slot!
    @discardableResult
    public func markPlayerDisconnected(id: String, graceSeconds: Double = 60.0) -> Bool {
        guard let idx = fighters.firstIndex(where: { $0.id == id && !$0.isBot }) else { return false }
        if phase == .lobby {
            removePlayer(id: id)
            return false
        }
        fighters[idx].isDisconnected = true
        fighters[idx].reconnectGraceRemaining = graceSeconds
        return true
    }

    /// Restores full human control when a dropped player reconnects within the grace window.
    @discardableResult
    public func reconnectPlayer(id: String) -> FighterState? {
        guard let idx = fighters.firstIndex(where: { $0.id == id }) else { return nil }
        fighters[idx].isDisconnected = false
        fighters[idx].reconnectGraceRemaining = 0
        pendingInputs[id] = PlayerInput()
        lastInputSequence.removeValue(forKey: id)
        lastSubmittedJumpHeld.removeValue(forKey: id)
        lastSubmittedDashHeld.removeValue(forKey: id)
        lastSubmittedSwingHeld.removeValue(forKey: id)
        latchedJump.removeValue(forKey: id)
        latchedDrop.removeValue(forKey: id)
        latchedDash.removeValue(forKey: id)
        latchedSwingTap.removeValue(forKey: id)
        return fighters[idx]
    }

    private func cleanupPlayerState(id: String) {
        runtime.removeValue(forKey: id)
        pendingInputs.removeValue(forKey: id)
        lastInputSequence.removeValue(forKey: id)
        lastSubmittedJumpHeld.removeValue(forKey: id)
        lastSubmittedDashHeld.removeValue(forKey: id)
        lastSubmittedSwingHeld.removeValue(forKey: id)
        latchedJump.removeValue(forKey: id)
        latchedDrop.removeValue(forKey: id)
        latchedDash.removeValue(forKey: id)
        latchedSwingTap.removeValue(forKey: id)
    }

    private func clearAllInputState() {
        for id in fighters.map(\.id) {
            pendingInputs[id] = PlayerInput()
        }
        lastInputSequence.removeAll()
        lastSubmittedJumpHeld.removeAll()
        lastSubmittedDashHeld.removeAll()
        lastSubmittedSwingHeld.removeAll()
        latchedJump.removeAll()
        latchedDrop.removeAll()
        latchedDash.removeAll()
        latchedSwingTap.removeAll()
    }

    // MARK: - Match Lifecycle

    @discardableResult
    public func startMatch(skipCountdown: Bool = false) -> Bool {
        guard fighters.count >= GameConstants.minPlayersToStart else { return false }

        let startingFreshSeries = (roundNumber == 0) || (seriesChampionId != nil || seriesChampionTeamId != nil)
        // If previous round crowned a series champion, reset roundWins for a fresh series
        if seriesChampionId != nil || seriesChampionTeamId != nil {
            resetSeriesScores()
        }

        // In Team Mode, guarantee at least 2 distinct teams have fighters so match doesn't end instantly!
        if teamMode.isTeamBattle {
            let activeTeams = Set(fighters.compactMap(\.teamId))
            if activeTeams.count < 2 {
                balanceTeams()
            }
        }

        roundNumber += 1
        winnerId = nil
        winnerTeamId = nil
        winnerName = nil
        isFinalDuel = false
        announcedFinalDuel = false
        initialFighterCount = fighters.count
        hitstopTimer = 0
        slowMoTimer = 0
        matchElapsed = 0
        eliminationCounter = 0
        lastPodium = []
        lastAwards = []
        killcamFrames.removeAll(keepingCapacity: true)
        eventQueue.removeAll(keepingCapacity: true)
        clearAllInputState()
        resetDynamicMapObjects()
        repositionFightersToSpawns()

        for i in fighters.indices {
            let fighterMaxHP = fighters[i].isBoss ? rules.hpPreset.rawValue + 5 : rules.hpPreset.rawValue
            fighters[i].hp = fighterMaxHP
            fighters[i].maxHP = fighterMaxHP
            fighters[i].isAlive = true
            fighters[i].crownScore = 0
            fighters[i].rage = rules.ultimatesFastCharge ? 50.0 : 0
            fighters[i].ultimateActiveTimer = 0
            fighters[i].parryWindowTimer = 0
            fighters[i].parriesLanded = 0
            fighters[i].ultimatesCast = 0
            fighters[i].damageTaken = 0
            fighters[i].eliminationOrder = 0
            fighters[i].comboCount = 0
            fighters[i].comboTimer = 0
            fighters[i].isDowned = false
            fighters[i].reviveProgress = 0
            fighters[i].activeEmote = nil
            fighters[i].emoteTimer = 0
            if startingFreshSeries {
                fighters[i].isDisconnected = false
                fighters[i].reconnectGraceRemaining = 0
            }
            fighters[i].invulnerableTimer = 0
            fighters[i].hitStunTimer = 0
            fighters[i].dashTimer = 0
            fighters[i].dashCooldown = 0
            fighters[i].magmaHammerTimer = 0
            fighters[i].quicksilverTimer = 0
            fighters[i].activeGoldWeapon = nil
            fighters[i].goldWeaponTimer = 0
            fighters[i].isGroundPounding = false
            fighters[i].swingPhase = .idle
            fighters[i].swingTimer = 0
            fighters[i].swingCooldown = 0
            fighters[i].chargeProgress = 0
            fighters[i].hitsLanded = 0
            fighters[i].clashesWon = 0
            fighters[i].eliminations = 0
            runtime[fighters[i].id] = FighterRuntime()
        }

        if skipCountdown {
            phase = .playing
            countdownRemaining = 0
            emit(.roundStart, x: map.width * 0.5, y: map.height * 0.5, detail: "BRAWL!")
        } else {
            phase = .countdown
            countdownRemaining = GameConstants.countdownSeconds
            lastCountdownWhole = Int(ceil(countdownRemaining))
            emit(.countdownTick, x: map.width * 0.5, y: map.height * 0.5, detail: "\(lastCountdownWhole)")
        }
        return true
    }

    public func returnToLobby() {
        phase = .lobby
        winnerId = nil
        winnerTeamId = nil
        winnerName = nil
        seriesChampionId = nil
        seriesChampionTeamId = nil
        seriesChampionName = nil
        countdownRemaining = 0
        roundNumber = 0
        isFinalDuel = false
        announcedFinalDuel = false
        hitstopTimer = 0
        slowMoTimer = 0
        matchElapsed = 0
        eliminationCounter = 0
        lastPodium = []
        lastAwards = []
        killcamFrames.removeAll(keepingCapacity: true)
        eventQueue.removeAll(keepingCapacity: true)
        clearAllInputState()
        resetDynamicMapObjects()
        repositionFightersToSpawns()
        for i in fighters.indices {
            let fighterMaxHP = fighters[i].isBoss ? rules.hpPreset.rawValue + 5 : rules.hpPreset.rawValue
            fighters[i].hp = fighterMaxHP
            fighters[i].maxHP = fighterMaxHP
            fighters[i].isAlive = true
            fighters[i].crownScore = 0
            fighters[i].rage = 0
            fighters[i].ultimateActiveTimer = 0
            fighters[i].parryWindowTimer = 0
            fighters[i].parriesLanded = 0
            fighters[i].ultimatesCast = 0
            fighters[i].damageTaken = 0
            fighters[i].eliminationOrder = 0
            fighters[i].comboCount = 0
            fighters[i].comboTimer = 0
            fighters[i].isDowned = false
            fighters[i].reviveProgress = 0
            fighters[i].activeEmote = nil
            fighters[i].emoteTimer = 0
            fighters[i].isDisconnected = false
            fighters[i].reconnectGraceRemaining = 0
            fighters[i].invulnerableTimer = 0
            fighters[i].hitStunTimer = 0
            fighters[i].dashTimer = 0
            fighters[i].dashCooldown = 0
            fighters[i].magmaHammerTimer = 0
            fighters[i].quicksilverTimer = 0
            fighters[i].activeGoldWeapon = nil
            fighters[i].goldWeaponTimer = 0
            fighters[i].isGroundPounding = false
            fighters[i].swingPhase = .idle
            fighters[i].swingTimer = 0
            fighters[i].swingCooldown = 0
            fighters[i].chargeProgress = 0
            fighters[i].hitsLanded = 0
            fighters[i].clashesWon = 0
            fighters[i].eliminations = 0
            fighters[i].roundWins = 0
            runtime[fighters[i].id] = FighterRuntime()
        }
        for t in teams.indices {
            teams[t].roundWins = 0
        }
    }

    private func resetDynamicMapObjects() {
        movingPlatforms = map.movingPlatforms.map { def in
            MovingPlatformState(
                id: def.id,
                x: def.startX,
                y: def.startY,
                w: def.w,
                h: def.h,
                vx: 0,
                vy: 0
            )
        }
        barricades = map.barricades.map { def in
            BarricadeState(
                id: def.id,
                rect: def.rect,
                hp: GameConstants.barricadeMaxHP,
                maxHP: GameConstants.barricadeMaxHP
            )
        }
        activePickups.removeAll()
        pickupLifetimes.removeAll()
        pickupSpawnTimer = rules.elementalRate == .chaos ? 1.8 : GameConstants.initialPickupDelay
        storm = .inactive
        stormDamageCooldowns.removeAll()
        announcedStorm = false
        crownDropCooldown = 0
        hazard = nil
        hazardCooldown = 11.0
        hazardTimer = 0
        hazardHitCooldowns.removeAll()
        dojoRespawnTimers.removeAll()
        portalCooldowns.removeAll()
        toyTimers.removeAll()
        lastAttackerByVictim.removeAll()
        metroPhaseSign = 1.0
        worldToys = buildWorldToys(for: map)
        if gameMode == .waveSurvival {
            let enemies = fighters.filter { $0.isBot }.count
            waveState = WaveSurvivalState(waveNumber: 1, enemiesRemaining: enemies, isBossWave: false, totalWavesCleared: 0)
        } else {
            waveState = nil
        }
        if gameMode == .kingOfTheCrown {
            let cx = map.pickupSpawns.first?.x ?? (map.width * 0.5)
            let cy = map.pickupSpawns.first?.y ?? (map.height * 0.52)
            crown = CrownState(x: cx, y: cy, holderId: nil, targetScore: 25.0)
        } else {
            crown = nil
        }
    }

    private func repositionFightersToSpawns() {
        for i in fighters.indices {
            let spawn = map.spawns[fighters[i].slotIndex % map.spawns.count]
            fighters[i].x = spawn.x
            fighters[i].y = spawn.y
            fighters[i].vx = 0
            fighters[i].vy = 0
            fighters[i].facing = spawn.facing
            fighters[i].swingAngle = spawn.facing >= 0 ? 0 : .pi
            fighters[i].isGrounded = false
            fighters[i].isWallSliding = false
            fighters[i].wallDir = 0
            fighters[i].airJumpsRemaining = 1
        }
    }

    // MARK: - Input Ingestion

    public func submitInput(_ input: PlayerInput, for playerId: String) {
        if input.sequence > 0, let lastSeq = lastInputSequence[playerId] {
            let delta = Int32(bitPattern: input.sequence &- lastSeq)
            if delta < 0 {
                return
            }
        }
        if input.sequence > 0 {
            lastInputSequence[playerId] = input.sequence
        }

        var sanitized = input
        if let aim = sanitized.aimAngle, !aim.isFinite {
            sanitized.aimAngle = nil
        }
        pendingInputs[playerId] = sanitized

        // Latch ONLY rising edges so holding Jump/Dash/Swing across multiple ticks
        // never re-fires double-jump or cancels edge detection in consumePlayerInput!
        let prevJump = lastSubmittedJumpHeld[playerId] ?? false
        let prevDash = lastSubmittedDashHeld[playerId] ?? false
        let prevSwing = lastSubmittedSwingHeld[playerId] ?? false
        let prevUlt = lastSubmittedUltimateHeld[playerId] ?? false

        if sanitized.jumpPressed && !prevJump { latchedJump[playerId] = true }
        if sanitized.dropPressed { latchedDrop[playerId] = true }
        if sanitized.dashPressed && !prevDash { latchedDash[playerId] = true }
        if sanitized.swingPressed && !prevSwing { latchedSwingTap[playerId] = true }
        if sanitized.ultimatePressed && !prevUlt { latchedUltimate[playerId] = true }

        lastSubmittedJumpHeld[playerId] = sanitized.jumpPressed
        lastSubmittedDashHeld[playerId] = sanitized.dashPressed
        lastSubmittedSwingHeld[playerId] = sanitized.swingPressed
        lastSubmittedUltimateHeld[playerId] = sanitized.ultimatePressed
    }

    // MARK: - Fixed-Timestep Simulation

    public func step(dt: Double = GameConstants.fixedDeltaTime) {
        tick += 1

        // Hitstop freeze frames make impacts & K.O.s feel dramatically crunchy!
        if hitstopTimer > 0 {
            hitstopTimer = max(0, hitstopTimer - dt)
            return
        }

        let effectiveScale: Double
        if slowMoTimer > 0 {
            slowMoTimer = max(0, slowMoTimer - dt)
            effectiveScale = 0.28
        } else {
            effectiveScale = 1.0
        }
        let simDt = dt * effectiveScale

        switch phase {
        case .lobby:
            return

        case .countdown:
            countdownRemaining = max(0, countdownRemaining - dt)
            let whole = Int(ceil(countdownRemaining))
            if whole > 0 && whole < lastCountdownWhole {
                lastCountdownWhole = whole
                emit(.countdownTick, x: map.width * 0.5, y: map.height * 0.5, detail: "\(whole)")
            }
            // Discard any buttons tapped during countdown so they don't fire on tick 1 of .playing
            latchedJump.removeAll()
            latchedDrop.removeAll()
            latchedDash.removeAll()
            latchedSwingTap.removeAll()
            updateMovingPlatforms(dt: dt)
            for i in fighters.indices {
                updateFighterPhysics(index: i, input: PlayerInput(), dt: dt, allowControl: false)
            }
            if countdownRemaining <= 0 {
                phase = .playing
                emit(.roundStart, x: map.width * 0.5, y: map.height * 0.5, detail: "BRAWL!")
            }

        case .playing:
            matchElapsed += simDt
            updateMovingPlatforms(dt: simDt)
            updatePickups(dt: simDt)

            for i in fighters.indices {
                guard fighters[i].isAlive else { continue }
                let id = fighters[i].id
                if fighters[i].isDisconnected {
                    fighters[i].reconnectGraceRemaining = max(0, fighters[i].reconnectGraceRemaining - simDt)
                    if fighters[i].reconnectGraceRemaining <= 0 {
                        // Grace window expired: seamlessly convert slot to permanent AI pilot
                        fighters[i].isBot = true
                        fighters[i].isDisconnected = false
                        fighters[i].reconnectGraceRemaining = 0
                    }
                }
                let input: PlayerInput
                // Bots AND temporarily disconnected human players are piloted by our smart A* AI!
                if fighters[i].isBot || fighters[i].isDisconnected {
                    input = computeBotInput(for: i, dt: simDt)
                } else {
                    input = consumePlayerInput(for: id)
                }
                updateFighterPhysics(index: i, input: input, dt: simDt, allowControl: true)
                updateFighterHammer(index: i, input: input, dt: simDt)
                if input.ultimatePressed && fighters[i].rage >= 100.0 {
                    triggerRegionalUltimate(attackerIndex: i)
                }
                if rules.ultimatesFastCharge && fighters[i].ultimateActiveTimer <= 0 {
                    fighters[i].rage = min(100.0, fighters[i].rage + 28.0 * simDt)
                }
                checkPickupCollection(index: i)
            }
            updateCrownMode(dt: simDt)
            updateWorldToys(dt: simDt)
            updateStageHazards(dt: simDt)
            updateSuddenDeathStorm(dt: simDt)
            updateDojoRespawns(dt: simDt)
            resolveHammerCombat()
            updateWaveSurvival(dt: simDt)
            checkVictoryCondition()

            // Record lightweight 30Hz Final Killcam ring buffer (~3.5s)
            if gameMode != .trainingDojo && tick % 2 == 0 {
                killcamFrames.append(makeSnapshot(events: []))
                if killcamFrames.count > 105 {
                    killcamFrames.removeFirst(killcamFrames.count - 105)
                }
            }

        case .roundOver:
            latchedJump.removeAll()
            latchedDrop.removeAll()
            latchedDash.removeAll()
            latchedSwingTap.removeAll()
            updateMovingPlatforms(dt: simDt * 0.4)
            for i in fighters.indices where fighters[i].isAlive {
                updateFighterPhysics(index: i, input: PlayerInput(), dt: simDt * 0.45, allowControl: false)
            }
        }
    }

    private func updateCrownMode(dt: Double) {
        guard gameMode == .kingOfTheCrown, var currentCrown = crown else { return }
        crownDropCooldown = max(0, crownDropCooldown - dt)

        if let holderId = currentCrown.holderId {
            if let idx = fighters.firstIndex(where: { $0.id == holderId && $0.isAlive }) {
                currentCrown.x = fighters[idx].x
                currentCrown.y = fighters[idx].y + 42
                fighters[idx].crownScore += dt
                crown = currentCrown
                if fighters[idx].crownScore >= currentCrown.targetScore {
                    // Instant King of the Crown victory!
                    phase = .roundOver
                    slowMoTimer = 1.15
                    fighters[idx].roundWins += 1
                    winnerId = fighters[idx].id
                    winnerTeamId = teamMode.isTeamBattle ? fighters[idx].teamId : nil
                    if let tid = winnerTeamId, let tIdx = teams.firstIndex(where: { $0.id == tid }) {
                        teams[tIdx].roundWins += 1
                        winnerName = teams[tIdx].name
                        if teams[tIdx].roundWins >= seriesMode.rawValue {
                            seriesChampionTeamId = tid
                            seriesChampionId = fighters[idx].id
                            seriesChampionName = teams[tIdx].name
                        }
                    } else {
                        winnerName = fighters[idx].name
                        if fighters[idx].roundWins >= seriesMode.rawValue {
                            seriesChampionId = fighters[idx].id
                            seriesChampionName = fighters[idx].name
                        }
                    }
                    fighters[idx].activeEmote = "👑 \(fighters[idx].fighterStyle.koQuip)"
                    fighters[idx].emoteTimer = 4.0
                    finalizePodiumAndAwards()
                    emit(
                        seriesChampionId != nil ? .seriesWin : .roundWin,
                        x: fighters[idx].x,
                        y: fighters[idx].y,
                        actorId: fighters[idx].id,
                        detail: "👑 \(winnerName ?? fighters[idx].name) CLAIMS THE CROWN!"
                    )
                }
            } else {
                // Holder was eliminated — drop the crown in place!
                currentCrown.holderId = nil
                crown = currentCrown
                crownDropCooldown = 0.55
            }
        } else if crownDropCooldown <= 0 {
            // Let any living fighter grab the floating crown!
            for idx in fighters.indices where fighters[idx].isAlive {
                if hypot(fighters[idx].x - currentCrown.x, fighters[idx].y - currentCrown.y) <= 44.0 {
                    currentCrown.holderId = fighters[idx].id
                    currentCrown.x = fighters[idx].x
                    currentCrown.y = fighters[idx].y + 42
                    crown = currentCrown
                    emit(.crownPickup, x: fighters[idx].x, y: fighters[idx].y + 30, actorId: fighters[idx].id, detail: "👑 \(fighters[idx].name) TOOK THE CROWN!")
                    break
                }
            }
        }
    }

    private func updateDojoRespawns(dt: Double) {
        guard gameMode == .trainingDojo else { return }
        for i in fighters.indices where !fighters[i].isAlive {
            let id = fighters[i].id
            let rem = (dojoRespawnTimers[id] ?? 1.5) - dt
            if rem <= 0 {
                dojoRespawnTimers.removeValue(forKey: id)
                let spawn = map.spawns[fighters[i].slotIndex % map.spawns.count]
                fighters[i].x = spawn.x
                fighters[i].y = spawn.y
                fighters[i].vx = 0
                fighters[i].vy = 0
                fighters[i].hp = fighters[i].maxHP
                fighters[i].isAlive = true
                fighters[i].invulnerableTimer = 0.8
            } else {
                dojoRespawnTimers[id] = rem
            }
        }
    }

    private func triggerRegionalUltimate(attackerIndex i: Int) {
        let region = fighters[i].fighterStyle.region
        fighters[i].rage = 0
        fighters[i].ultimatesCast += 1
        fighters[i].ultimateActiveTimer = 0.85
        fighters[i].invulnerableTimer = max(fighters[i].invulnerableTimer, 0.75)
        fighters[i].activeEmote = "\(region.ultimateEmoji) \(region.ultimateName)!"
        fighters[i].emoteTimer = 2.4
        hitstopTimer = max(hitstopTimer, 0.08)

        let ax = fighters[i].x
        let ay = fighters[i].y
        let facing = fighters[i].facing
        emit(.ultimateCast, x: ax, y: ay, actorId: fighters[i].id, detail: "\(region.ultimateEmoji) \(region.ultimateName)!")

        // Region-specific movement impulse
        switch region {
        case .gulf:
            fighters[i].vx = facing * 420
            fighters[i].vy = 180
            fighters[i].isGrounded = false
        case .levant:
            fighters[i].vy = max(fighters[i].vy, 180)
        case .nile:
            fighters[i].vy = max(fighters[i].vy, 140)
        case .maghreb:
            fighters[i].vy = -220
        case .horn:
            fighters[i].vx = facing * 460
        }

        // Apply regional superpower impact to nearby enemies!
        for j in fighters.indices where j != i && fighters[j].isAlive {
            guard !areTeammates(fighters[i], fighters[j]) else { continue }
            let dx = fighters[j].x - ax
            let dy = fighters[j].y - ay
            let dist = hypot(dx, dy)
            let hit: Bool
            let kbMult: Double
            switch region {
            case .gulf:
                hit = dist <= 230 || (dx * facing > -20 && abs(dx) <= 320 && abs(dy) <= 130)
                kbMult = 1.65
            case .levant:
                hit = dist <= 245
                kbMult = 1.55
            case .nile:
                hit = dist <= 275
                kbMult = 1.60
            case .maghreb:
                hit = abs(dx) <= 380 && abs(dy) <= 125
                kbMult = 1.70
            case .horn:
                hit = (dx * facing >= -40 && abs(dx) <= 410 && abs(dy) <= 145)
                kbMult = 1.88
            }
            if hit {
                applyHammerHit(
                    attackerIndex: i,
                    targetIndex: j,
                    extraKnockback: kbMult,
                    allowElementalCascade: false,
                    damageOverride: 3,
                    calloutOverride: "\(region.ultimateEmoji) -3!"
                )
            }
        }
    }

    private func updateStageHazards(dt: Double) {
        guard rules.hazardsEnabled, gameMode != .trainingDojo else {
            hazard = nil
            return
        }

        if !hazardHitCooldowns.isEmpty {
            for key in Array(hazardHitCooldowns.keys) {
                let rem = (hazardHitCooldowns[key] ?? 0) - dt
                if rem <= 0 { hazardHitCooldowns.removeValue(forKey: key) } else { hazardHitCooldowns[key] = rem }
            }
        }

        let kindForTheme: StageHazardKind = {
            switch map.theme {
            case .neon: return .neonLaserSweep
            case .nature: return .canopySporeBurst
            case .metro: return .metroExpressTrain
            case .sahara: return .saharaSandGust
            case .atlantis: return .atlantisHydroGeyser
            }
        }()

        if var current = hazard {
            hazardTimer -= dt
            if current.isTelegraphing {
                current.progress = max(0, min(1, 1.0 - hazardTimer / 1.5))
                if hazardTimer <= 0 {
                    current.isTelegraphing = false
                    current.isActive = true
                    current.progress = 0
                    hazardTimer = 2.8
                }
                hazard = current
            } else if current.isActive {
                current.progress = max(0, min(1, 1.0 - hazardTimer / 2.8))
                // Animate moving hazard (e.g. Metro Express Train rushes across Tier 3!)
                if current.kind == .metroExpressTrain {
                    current.x += current.dirX * 1050.0 * dt
                }
                hazard = current

                // Apply damage & big knockback to any fighter intersecting the active hazard zone
                let hazRect = Rect2D(x: current.x, y: current.y, w: current.w, h: current.h)
                for idx in fighters.indices where fighters[idx].isAlive {
                    let f = fighters[idx]
                    guard (hazardHitCooldowns[f.id] ?? 0) <= 0 else { continue }
                    let overlaps: Bool = {
                        if current.kind == .atlantisHydroGeyser {
                            // Twin hydro-geyser columns on left & right of center!
                            let leftCol = Rect2D(x: map.width * 0.28, y: 40, w: 120, h: map.height - 120)
                            let rightCol = Rect2D(x: map.width * 0.66, y: 40, w: 120, h: map.height - 120)
                            return f.boundingBox.intersects(leftCol) || f.boundingBox.intersects(rightCol)
                        }
                        return f.boundingBox.intersects(hazRect)
                    }()
                    if overlaps {
                        hazardHitCooldowns[f.id] = 1.1
                        if f.invulnerableTimer <= 0 {
                            fighters[idx].hp = max(0, fighters[idx].hp - 1)
                            fighters[idx].damageTaken += 1
                            fighters[idx].invulnerableTimer = 0.45
                            fighters[idx].rage = min(100.0, fighters[idx].rage + 12.0)
                        }
                        switch current.kind {
                        case .metroExpressTrain:
                            fighters[idx].vx = current.dirX * 720
                            fighters[idx].vy = 420
                        case .atlantisHydroGeyser, .canopySporeBurst:
                            fighters[idx].vy = 760
                            fighters[idx].vx += (f.x < map.width * 0.5 ? -180 : 180)
                        case .saharaSandGust:
                            fighters[idx].vx = current.dirX * 640
                            fighters[idx].vy = 260
                        case .neonLaserSweep:
                            fighters[idx].vx = (f.x < map.width * 0.5 ? -440 : 440)
                            fighters[idx].vy = 480
                        }
                        fighters[idx].isGrounded = false
                        if fighters[idx].hp <= 0 {
                            fighters[idx].isAlive = false
                            eliminationCounter += 1
                            fighters[idx].eliminationOrder = eliminationCounter
                            emit(.eliminated, x: f.x, y: f.y, targetId: f.id, remainingHP: 0, detail: "⚠️ \(f.name) wiped out by Stage Hazard!")
                        } else {
                            emit(.hazardHit, x: f.x, y: f.y, targetId: f.id, remainingHP: fighters[idx].hp, detail: "⚠️ HAZARD -1!")
                        }
                    }
                }

                if hazardTimer <= 0 {
                    hazard = nil
                    hazardCooldown = 14.0
                }
            }
        } else {
            hazardCooldown -= dt
            if hazardCooldown <= 0 {
                let dir: Double = Bool.random(using: &rng) ? 1.0 : -1.0
                let newHazard: StageHazardState
                let warnLabel: String
                switch kindForTheme {
                case .metroExpressTrain:
                    let startX = dir > 0 ? -420.0 : map.width + 40.0
                    newHazard = StageHazardState(kind: .metroExpressTrain, isTelegraphing: true, isActive: false, x: startX, y: 470, w: 420, h: 96, dirX: dir)
                    warnLabel = "🚇 EXPRESS TRAIN INCOMING!"
                case .neonLaserSweep:
                    newHazard = StageHazardState(kind: .neonLaserSweep, isTelegraphing: true, isActive: false, x: 40, y: 510, w: map.width - 80, h: 68, dirX: dir)
                    warnLabel = "⚡ LASER GATE SURGE!"
                case .canopySporeBurst:
                    newHazard = StageHazardState(kind: .canopySporeBurst, isTelegraphing: true, isActive: false, x: map.width * 0.34, y: 240, w: map.width * 0.32, h: 520, dirX: 1)
                    warnLabel = "🍄 SPORE BLOOM ERUPTION!"
                case .saharaSandGust:
                    newHazard = StageHazardState(kind: .saharaSandGust, isTelegraphing: true, isActive: false, x: 40, y: 360, w: map.width - 80, h: 420, dirX: dir)
                    warnLabel = "🌪️ SAHARA SANDSTORM GUST!"
                case .atlantisHydroGeyser:
                    newHazard = StageHazardState(kind: .atlantisHydroGeyser, isTelegraphing: true, isActive: false, x: map.width * 0.28, y: 40, w: 120, h: map.height - 120, dirX: 1)
                    warnLabel = "🌊 HYDRO GEYSERS ERUPTING!"
                }
                hazard = newHazard
                hazardTimer = 1.5
                emit(.hazardWarning, x: map.width * 0.5, y: map.height * 0.5, detail: warnLabel)
            }
        }
    }

    private func updateSuddenDeathStorm(dt: Double) {
        guard gameMode != .trainingDojo else { return }
        // After 55s in any round, a glowing energy storm closes in so rounds NEVER stall!
        let stormStart = 55.0
        guard matchElapsed >= stormStart else { return }

        if !announcedStorm {
            announcedStorm = true
            emit(.stormWarning, x: map.width * 0.5, y: map.height * 0.5, detail: "⚡ SUDDEN DEATH STORM!")
        }

        let progress = min(1.0, (matchElapsed - stormStart) / 38.0)
        let insetX = (map.width * 0.36) * progress
        let insetY = (map.height * 0.20) * progress
        storm = StormRingState(
            isActive: true,
            safeMinX: insetX,
            safeMaxX: map.width - insetX,
            safeMinY: insetY,
            safeMaxY: map.height - insetY,
            progress: progress
        )

        for idx in fighters.indices where fighters[idx].isAlive {
            let f = fighters[idx]
            let outside = f.x < storm.safeMinX || f.x > storm.safeMaxX || f.y < storm.safeMinY || f.y > storm.safeMaxY
            if outside {
                let cd = (stormDamageCooldowns[f.id] ?? 0) - dt
                if cd <= 0 {
                    stormDamageCooldowns[f.id] = 1.35
                    fighters[idx].hp = max(0, fighters[idx].hp - 1)
                    fighters[idx].damageTaken += 1
                    if fighters[idx].hp <= 0 {
                        fighters[idx].isAlive = false
                        eliminationCounter += 1
                        fighters[idx].eliminationOrder = eliminationCounter
                        emit(.eliminated, x: f.x, y: f.y, targetId: f.id, remainingHP: 0, detail: "⚡ \(f.name) consumed by the Storm!")
                    } else {
                        emit(.hit, x: f.x, y: f.y, targetId: f.id, remainingHP: fighters[idx].hp, detail: "⚡ STORM -1")
                    }
                } else {
                    stormDamageCooldowns[f.id] = cd
                }
            } else {
                stormDamageCooldowns[f.id] = 0.35
            }
        }
    }

    public func consumeSnapshot() -> GameSnapshot {
        let events = eventQueue
        eventQueue.removeAll(keepingCapacity: true)
        return makeSnapshot(events: events)
    }

    public func peekSnapshot() -> GameSnapshot {
        makeSnapshot(events: eventQueue)
    }

    private func makeSnapshot(events: [CombatEvent]) -> GameSnapshot {
        GameSnapshot(
            tick: tick,
            mapId: map.id,
            seriesMode: seriesMode,
            gameMode: gameMode,
            rules: rules,
            arcadeStage: arcadeStage,
            teamMode: teamMode,
            teams: teams,
            phase: phase,
            countdownRemaining: countdownRemaining,
            roundNumber: roundNumber,
            winnerId: winnerId,
            winnerTeamId: winnerTeamId,
            winnerName: winnerName,
            seriesChampionId: seriesChampionId,
            seriesChampionTeamId: seriesChampionTeamId,
            seriesChampionName: seriesChampionName,
            isFinalDuel: isFinalDuel,
            timeScale: slowMoTimer > 0 ? 0.28 : 1.0,
            crown: crown,
            storm: storm,
            hazard: hazard,
            worldToys: worldToys,
            waveState: waveState,
            dailyChallengeTitle: dailyChallengeTitle,
            podium: lastPodium,
            awards: lastAwards,
            fighters: fighters,
            movingPlatforms: movingPlatforms,
            barricades: barricades,
            activePickups: activePickups,
            events: events
        )
    }

    // MARK: - Dynamic Platforms & Choke-Point Pickups

    private func updateMovingPlatforms(dt: Double) {
        guard !map.movingPlatforms.isEmpty else { return }
        for idx in map.movingPlatforms.indices {
            let def = map.movingPlatforms[idx]
            let phaseAngle = ((matchElapsed * metroPhaseSign / def.period) + def.phaseOffset) * 2.0 * .pi
            let t = 0.5 - 0.5 * cos(phaseAngle) // smooth ease-in/out 0...1
            let newX = def.startX + (def.endX - def.startX) * t
            let newY = def.startY + (def.endY - def.startY) * t
            let oldX = movingPlatforms[idx].x
            let oldY = movingPlatforms[idx].y
            movingPlatforms[idx].vx = dt > 0.0001 ? (newX - oldX) / dt : 0
            movingPlatforms[idx].vy = dt > 0.0001 ? (newY - oldY) / dt : 0
            movingPlatforms[idx].x = newX
            movingPlatforms[idx].y = newY
        }
    }

    private static func buildSpawnSurfaces(for map: ArenaMap) -> [Rect2D] {
        var surfaces: [Rect2D] = []
        for s in map.solids where s.kind != .border && s.kind != .chokePillar && s.kind != .chokeBeam && s.rect.w >= 110 {
            surfaces.append(s.rect)
        }
        for p in map.oneWayPlatforms where p.rect.w >= 110 {
            surfaces.append(p.rect)
        }
        return surfaces
    }

    private func pickRandomWeaponSpawnPoint() -> (x: Double, y: Double) {
        let candidates = spawnSurfaceCache
        if !candidates.isEmpty {
            for _ in 0..<32 {
                let surface = candidates.randomElement(using: &rng)!
                let margin = min(46.0, surface.w * 0.25)
                let minX = max(72.0, surface.minX + margin)
                let maxX = min(map.width - 72.0, surface.maxX - margin)
                guard maxX > minX + 12 else { continue }
                let rx = Double.random(in: minX...maxX, using: &rng)
                let ry = surface.maxY + 34.0
                // Require full standing + overhead clearance (108px above surface) so pickups never trap bots under low ceilings!
                let clearanceProbe = Rect2D(x: rx - 24, y: surface.maxY + 4, w: 48, h: 108)
                if map.solids.contains(where: { $0.rect.intersects(clearanceProbe) }) { continue }
                if barricades.contains(where: { !$0.isBroken && $0.rect.intersects(clearanceProbe) }) { continue }
                if activePickups.contains(where: { hypot($0.x - rx, $0.y - ry) < 240 }) { continue }
                return (rx, ry)
            }
        }
        if let fallback = map.pickupSpawns.randomElement(using: &rng) {
            return (fallback.x, fallback.y)
        }
        return (map.width * 0.5, map.height * 0.5)
    }

    private func updatePickups(dt: Double) {
        // Expire uncollected pickups after 16s so stale drops never sit forever or magnetize bots
        if !activePickups.isEmpty {
            for pIdx in activePickups.indices.reversed() {
                let pid = activePickups[pIdx].id
                let rem = (pickupLifetimes[pid] ?? 16.0) - dt
                if rem <= 0 {
                    activePickups.remove(at: pIdx)
                    pickupLifetimes.removeValue(forKey: pid)
                } else {
                    pickupLifetimes[pid] = rem
                }
            }
        }

        let maxPickups = rules.elementalRain ? 8 : rules.elementalRate.maxActive
        let spawnInterval = rules.elementalRain ? 1.1 : rules.elementalRate.interval
        guard activePickups.count < maxPickups else { return }
        pickupSpawnTimer -= dt
        if pickupSpawnTimer <= 0 {
            let pt = pickRandomWeaponSpawnPoint()
            // Spawn exclusively from the 5 Elemental Premium Weapons (Fire, Lightning, Water, Wind, Void Gold)
            let elementalKinds: [PickupKind] = [.goldAxe, .goldScimitar, .goldHalberd, .goldMace, .goldHammer]
            let kind = elementalKinds.randomElement(using: &rng)!
            let pickup = ArenaPickupState(id: nextPickupId, kind: kind, x: pt.x, y: pt.y)
            pickupLifetimes[pickup.id] = 16.0
            nextPickupId += 1
            activePickups.append(pickup)
            pickupSpawnTimer = spawnInterval
            emit(.pickupSpawn, x: pt.x, y: pt.y, detail: kind.title)
        }
    }

    private func checkPickupCollection(index i: Int) {
        guard !activePickups.isEmpty else { return }
        for pIdx in activePickups.indices.reversed() {
            let pickup = activePickups[pIdx]
            let dist = hypot(fighters[i].x - pickup.x, fighters[i].y - pickup.y)
            if dist <= GameConstants.pickupRadius + 24 {
                if let gw = pickup.kind.goldWeapon {
                    fighters[i].activeGoldWeapon = gw
                    fighters[i].goldWeaponTimer = GameConstants.goldWeaponDuration
                    if gw.extraAirJumps > 0 {
                        fighters[i].airJumpsRemaining = max(fighters[i].airJumpsRemaining, 1 + gw.extraAirJumps)
                    }
                } else {
                    switch pickup.kind {
                    case .magmaHammer:
                        fighters[i].magmaHammerTimer = GameConstants.pickupDuration
                    case .quicksilver:
                        fighters[i].quicksilverTimer = GameConstants.pickupDuration
                    default:
                        break
                    }
                }
                pickupLifetimes.removeValue(forKey: pickup.id)
                activePickups.remove(at: pIdx)
                pickupSpawnTimer = min(pickupSpawnTimer, GameConstants.pickupSpawnInterval * 0.85)
                emit(.pickupCollect, x: pickup.x, y: pickup.y, actorId: fighters[i].id, detail: pickup.kind.title)
                break
            }
        }
    }

    // MARK: - Input Latching

    private func consumePlayerInput(for id: String) -> PlayerInput {
        var input = pendingInputs[id] ?? PlayerInput()
        var rt = runtime[id] ?? FighterRuntime()

        let jumpNow = input.jumpPressed || (latchedJump[id] ?? false)
        let dashNow = input.dashPressed || (latchedDash[id] ?? false)
        let dropNow = input.dropPressed || (latchedDrop[id] ?? false)
        let swingHeld = input.swingPressed
        let swingTap = latchedSwingTap[id] ?? false

        let jumpEdge = (latchedJump[id] ?? false) || (jumpNow && !rt.prevJumpHeld)
        let dashEdge = (latchedDash[id] ?? false) || (dashNow && !rt.prevDashHeld)
        let ultEdge = (latchedUltimate[id] ?? false) || input.ultimatePressed

        rt.prevJumpHeld = input.jumpPressed
        rt.prevDashHeld = input.dashPressed
        runtime[id] = rt

        latchedJump[id] = false
        latchedDrop[id] = false
        latchedDash[id] = false
        latchedSwingTap[id] = false
        latchedUltimate[id] = false

        input.jumpPressed = jumpEdge
        input.dropPressed = dropNow
        input.dashPressed = dashEdge
        input.swingPressed = swingHeld || swingTap
        input.ultimatePressed = ultEdge
        return input
    }

    // MARK: - Fighter Movement, Moving Lifts & Choke-Point Collisions

    private func updateFighterPhysics(index i: Int, input: PlayerInput, dt: Double, allowControl: Bool) {
        let id = fighters[i].id
        var rt = runtime[id] ?? FighterRuntime()

        // Timers
        fighters[i].invulnerableTimer = max(0, fighters[i].invulnerableTimer - dt)
        fighters[i].hitStunTimer = max(0, fighters[i].hitStunTimer - dt)
        fighters[i].dashCooldown = max(0, fighters[i].dashCooldown - dt)
        fighters[i].swingCooldown = max(0, fighters[i].swingCooldown - dt)
        fighters[i].magmaHammerTimer = max(0, fighters[i].magmaHammerTimer - dt)
        fighters[i].quicksilverTimer = max(0, fighters[i].quicksilverTimer - dt)
        if fighters[i].goldWeaponTimer > 0 {
            fighters[i].goldWeaponTimer = max(0, fighters[i].goldWeaponTimer - dt)
            if fighters[i].goldWeaponTimer <= 0 {
                fighters[i].activeGoldWeapon = nil
            }
        }
        if fighters[i].emoteTimer > 0 {
            fighters[i].emoteTimer = max(0, fighters[i].emoteTimer - dt)
            if fighters[i].emoteTimer <= 0 {
                fighters[i].activeEmote = nil
            }
        }
        if fighters[i].ultimateActiveTimer > 0 {
            fighters[i].ultimateActiveTimer = max(0, fighters[i].ultimateActiveTimer - dt)
        }
        if fighters[i].parryWindowTimer > 0 {
            fighters[i].parryWindowTimer = max(0, fighters[i].parryWindowTimer - dt)
        }
        if fighters[i].comboTimer > 0 {
            fighters[i].comboTimer = max(0, fighters[i].comboTimer - dt)
            if fighters[i].comboTimer <= 0 {
                fighters[i].comboCount = 0
            }
        }
        rt.dropThroughTimer = max(0, rt.dropThroughTimer - dt)
        rt.jumpPadCooldown = max(0, rt.jumpPadCooldown - dt)
        rt.coyoteTimer = fighters[i].isGrounded ? GameConstants.coyoteTime : max(0, rt.coyoteTimer - dt)
        rt.jumpBufferTimer = max(0, rt.jumpBufferTimer - dt)

        if allowControl && input.jumpPressed {
            rt.jumpBufferTimer = GameConstants.jumpBufferTime
        }

        let moveX = allowControl ? max(-1.0, min(1.0, input.moveX)) : 0.0
        if allowControl && abs(moveX) > 0.15 && (fighters[i].swingPhase == .idle || fighters[i].swingPhase == .charging) {
            fighters[i].facing = moveX > 0 ? 1 : -1
        }

        // Drop through one-way grates or moving lifts
        if allowControl && input.dropPressed && fighters[i].isGrounded {
            if isStandingOnPassThrough(fighter: fighters[i]) {
                rt.dropThroughTimer = GameConstants.dropThroughTime
                fighters[i].y -= 4
                fighters[i].vy = min(fighters[i].vy, -90)
                fighters[i].isGrounded = false
                rt.coyoteTimer = 0
            }
        }

        // Dash initiation (Quicksilver halves cooldown!)
        let effectiveDashCD = fighters[i].quicksilverTimer > 0
            ? GameConstants.dashCooldown * 0.5
            : GameConstants.dashCooldown
        if allowControl && input.dashPressed && fighters[i].dashCooldown <= 0 && fighters[i].hitStunTimer <= 0 {
            let dashDir = abs(moveX) > 0.15 ? (moveX > 0 ? 1.0 : -1.0) : fighters[i].facing
            fighters[i].facing = dashDir
            fighters[i].dashTimer = GameConstants.dashDuration
            fighters[i].parryWindowTimer = 0.18 // Perfect Dash-Parry window!
            fighters[i].dashCooldown = effectiveDashCD
            fighters[i].vx = dashDir * GameConstants.dashSpeed
            fighters[i].vy = max(fighters[i].vy * 0.25, 0)
            fighters[i].isGroundPounding = false
            emit(.dash, x: fighters[i].x, y: fighters[i].y, actorId: id)
        }

        // Horizontal movement (Quicksilver & Gold Scimitar boost speed; slightly slower while charging)
        let goldSpeedMult = fighters[i].goldWeaponTimer > 0 ? (fighters[i].activeGoldWeapon?.speedBonusMultiplier ?? 1.0) : 1.0
        let speedMult = (fighters[i].quicksilverTimer > 0 ? GameConstants.speedBoostMultiplier : 1.0)
            * goldSpeedMult
            * (fighters[i].swingPhase == .charging ? 0.65 : 1.0)

        if fighters[i].dashTimer > 0 {
            fighters[i].dashTimer = max(0, fighters[i].dashTimer - dt)
        } else if fighters[i].hitStunTimer > 0 {
            let drag = GameConstants.airDrag * 2.2 * dt
            if abs(fighters[i].vx) <= drag {
                fighters[i].vx = 0
            } else {
                fighters[i].vx -= (fighters[i].vx > 0 ? drag : -drag)
            }
        } else {
            let targetVx = moveX * GameConstants.moveSpeed * speedMult
            let accel = fighters[i].isGrounded ? GameConstants.groundAccel : GameConstants.airAccel
            if abs(moveX) > 0.08 {
                let diff = targetVx - fighters[i].vx
                let step = accel * dt
                if abs(diff) <= step {
                    fighters[i].vx = targetVx
                } else {
                    fighters[i].vx += (diff > 0 ? step : -step)
                }
            } else {
                let friction = (fighters[i].isGrounded ? GameConstants.groundFriction : GameConstants.airDrag) * dt
                if abs(fighters[i].vx) <= friction {
                    fighters[i].vx = 0
                } else {
                    fighters[i].vx -= (fighters[i].vx > 0 ? friction : -friction)
                }
            }
        }

        // Jump execution (ground/coyote jump, wall jump, or double/triple jump; Wind boosts jump height!)
        let activeElement = fighters[i].goldWeaponTimer > 0 ? fighters[i].activeGoldWeapon : nil
        let jumpBoost = activeElement?.jumpBoostMultiplier ?? 1.0
        if allowControl && rt.jumpBufferTimer > 0 && fighters[i].hitStunTimer <= 0 {
            if rt.coyoteTimer > 0 {
                fighters[i].vy = GameConstants.jumpVelocity * jumpBoost
                fighters[i].isGrounded = false
                fighters[i].isGroundPounding = false
                rt.coyoteTimer = 0
                rt.jumpBufferTimer = 0
            } else if fighters[i].isWallSliding && fighters[i].wallDir != 0 {
                fighters[i].vy = GameConstants.wallJumpY * jumpBoost
                fighters[i].vx = -fighters[i].wallDir * GameConstants.wallJumpX
                fighters[i].facing = -fighters[i].wallDir
                fighters[i].isWallSliding = false
                rt.jumpBufferTimer = 0
            } else if fighters[i].airJumpsRemaining > 0 {
                fighters[i].vy = GameConstants.doubleJumpVelocity * jumpBoost
                fighters[i].airJumpsRemaining -= 1
                fighters[i].isGroundPounding = false
                rt.jumpBufferTimer = 0
            }
        }

        // Gravity (accelerated during aerial ground-pound!)
        if fighters[i].dashTimer <= 0 {
            let baseGrav = GameConstants.gravity * max(0.45, min(1.5, rules.gravityMultiplier))
            let grav = fighters[i].isGroundPounding ? baseGrav * 2.1 : baseGrav
            fighters[i].vy += grav * dt
            let minVy = fighters[i].isGroundPounding
                ? GameConstants.groundPoundFallSpeed
                : (fighters[i].isWallSliding ? GameConstants.wallSlideSpeed : GameConstants.maxFallSpeed)
            if fighters[i].vy < minVy {
                fighters[i].vy = minVy
            }
        }

        let halfW = GameConstants.playerWidth * 0.5
        let halfH = GameConstants.playerHeight * 0.5
        let preHitVx = fighters[i].vx
        let wasGroundedBefore = fighters[i].isGrounded

        // --- Move X & resolve solid wall + intact barricade collisions ---
        fighters[i].x += fighters[i].vx * dt
        var touchedWallDir: Double = 0
        var box = fighters[i].boundingBox

        let solidRects: [Rect2D] = map.solids.map(\.rect) + barricades.filter { !$0.isBroken }.map(\.rect)
        for rect in solidRects {
            if box.intersects(rect) {
                if fighters[i].vx > 0 {
                    fighters[i].x = rect.minX - halfW
                    touchedWallDir = 1
                } else if fighters[i].vx < 0 {
                    fighters[i].x = rect.maxX + halfW
                    touchedWallDir = -1
                } else {
                    let leftPen = box.maxX - rect.minX
                    let rightPen = rect.maxX - box.minX
                    fighters[i].x = leftPen < rightPen ? (rect.minX - halfW) : (rect.maxX + halfW)
                }

                // Wall-Slam bounce (or instant RING-OUT K.O. when Ring-Out Chaos preset is active!)
                if fighters[i].hitStunTimer > 0 && abs(preHitVx) >= GameConstants.wallSlamMinSpeed {
                    let isOuterBorder = (fighters[i].x <= 34 + halfW) || (fighters[i].x >= map.width - 34 - halfW)
                    if rules.ringOutEnabled && isOuterBorder && abs(preHitVx) >= 480 {
                        triggerRingOutKO(victimIndex: i)
                        return
                    }
                    fighters[i].vx = -preHitVx * 0.48
                    fighters[i].vy = max(fighters[i].vy, 170)
                    emit(
                        .wallSlam,
                        x: fighters[i].x + touchedWallDir * halfW,
                        y: fighters[i].y,
                        targetId: id,
                        detail: "WALL SLAM!"
                    )
                } else {
                    fighters[i].vx = 0
                }
                box = fighters[i].boundingBox
            }
        }

        // --- Move Y & resolve solid, one-way grate, and moving platform collisions ---
        let prevBottom = fighters[i].y - halfH
        let impactVy = fighters[i].vy
        fighters[i].y += fighters[i].vy * dt
        fighters[i].isGrounded = false
        box = fighters[i].boundingBox

        let maxAirJumps = 1 + (activeElement?.extraAirJumps ?? 0)
        var landedOnSolid = false
        for rect in solidRects {
            if box.intersects(rect) {
                if fighters[i].vy <= 0 {
                    fighters[i].y = rect.maxY + halfH
                    fighters[i].vy = 0
                    fighters[i].isGrounded = true
                    fighters[i].airJumpsRemaining = maxAirJumps
                    landedOnSolid = true
                } else {
                    fighters[i].y = rect.minY - halfH
                    fighters[i].vy = 0
                }
                box = fighters[i].boundingBox
            }
        }

        // One-way grates + moving platforms (skip if already landed on a SolidBlock!)
        if fighters[i].vy <= 0 && rt.dropThroughTimer <= 0 && !landedOnSolid {
            let newBottom = fighters[i].y - halfH
            var landedOnPlatform = false

            for plat in map.oneWayPlatforms {
                let horizOverlap = box.maxX > plat.rect.minX + 2 && box.minX < plat.rect.maxX - 2
                if horizOverlap && prevBottom >= plat.rect.maxY - 3.0 && newBottom <= plat.rect.maxY {
                    fighters[i].y = plat.rect.maxY + halfH
                    fighters[i].vy = 0
                    fighters[i].isGrounded = true
                    fighters[i].airJumpsRemaining = maxAirJumps
                    box = fighters[i].boundingBox
                    landedOnPlatform = true
                    break
                }
            }

            if !landedOnPlatform {
                // Sahara Citadel Crumbling Sandstone Bridge (pass-through when intact!)
                for tIdx in worldToys.indices where worldToys[tIdx].kind == .saharaCrumbleBridge && !worldToys[tIdx].isCollapsed {
                    let rect = worldToys[tIdx].rect
                    let horizOverlap = box.maxX > rect.minX + 2 && box.minX < rect.maxX - 2
                    if horizOverlap && prevBottom >= rect.maxY - 4.0 && newBottom <= rect.maxY + 2.0 {
                        fighters[i].y = rect.maxY + halfH
                        fighters[i].vy = 0
                        fighters[i].isGrounded = true
                        fighters[i].airJumpsRemaining = maxAirJumps
                        box = fighters[i].boundingBox
                        if !worldToys[tIdx].isShaking {
                            worldToys[tIdx].isShaking = true
                            toyTimers[worldToys[tIdx].id] = 1.5
                            emit(.worldToyTrigger, x: rect.midX, y: rect.midY, actorId: id, detail: "crumble")
                        }
                        landedOnPlatform = true
                        break
                    }
                }
            }

            if !landedOnPlatform {
                for mplat in movingPlatforms {
                    let rect = mplat.rect
                    let horizOverlap = box.maxX > rect.minX + 2 && box.minX < rect.maxX - 2
                    let tolerance = max(5.0, abs(mplat.vy * dt) + 5.0)
                    if horizOverlap && prevBottom >= rect.maxY - tolerance && newBottom <= rect.maxY + tolerance {
                        fighters[i].y = rect.maxY + halfH
                        fighters[i].x += mplat.vx * dt
                        fighters[i].vy = 0
                        fighters[i].isGrounded = true
                        fighters[i].airJumpsRemaining = maxAirJumps
                        box = fighters[i].boundingBox
                        // Prevent horizontal moving platforms from carrying riders into solid walls or barricades
                        if abs(mplat.vx) > 0.01 {
                            for solidRect in solidRects where box.intersects(solidRect) {
                                if mplat.vx > 0 {
                                    fighters[i].x = solidRect.minX - halfW
                                } else {
                                    fighters[i].x = solidRect.maxX + halfW
                                }
                                box = fighters[i].boundingBox
                            }
                        }
                        break
                    }
                }
            }
        }

        // Landing dust / Aerial Ground-Pound shockwave!
        if !wasGroundedBefore && fighters[i].isGrounded {
            if fighters[i].isGroundPounding {
                fighters[i].isGroundPounding = false
                emit(.groundPoundLand, x: fighters[i].x, y: fighters[i].y - halfH, actorId: id)
                applyGroundPoundShockwave(attackerIndex: i)
            } else if impactVy < -340 {
                emit(.land, x: fighters[i].x, y: fighters[i].y - halfH, actorId: id)
            }
        }

        // Wall-slide check
        if !fighters[i].isGrounded && touchedWallDir != 0 && fighters[i].vy < 0 {
            let pushingWall = (touchedWallDir > 0 && moveX > 0.2) || (touchedWallDir < 0 && moveX < -0.2)
            fighters[i].isWallSliding = pushingWall
            fighters[i].wallDir = pushingWall ? touchedWallDir : 0
        } else {
            fighters[i].isWallSliding = false
            fighters[i].wallDir = 0
        }

        // Steam Launchers (Jump Pads)
        if rt.jumpPadCooldown <= 0 {
            for pad in map.jumpPads {
                if box.intersects(pad.rect) {
                    fighters[i].vy = pad.launchVelocityY
                    fighters[i].isGrounded = false
                    fighters[i].isGroundPounding = false
                    fighters[i].airJumpsRemaining = 1
                    rt.jumpPadCooldown = 0.22
                    emit(.jumpPad, x: pad.rect.midX, y: pad.rect.maxY, actorId: id)
                    break
                }
            }
        }

        fighters[i].x = max(28 + halfW, min(map.width - 28 - halfW, fighters[i].x))
        fighters[i].y = max(44 + halfH, min(map.height - 28 - halfH, fighters[i].y))
        rt.wasGrounded = fighters[i].isGrounded
        runtime[id] = rt
    }

    private func isStandingOnPassThrough(fighter: FighterState) -> Bool {
        let bottom = fighter.y - GameConstants.playerHeight * 0.5
        let box = fighter.boundingBox
        // Never allow drop-through if any SolidBlock or intact barricade directly supports our feet (prevents seam embedding/teleport!)
        for solid in map.solids {
            let horizOverlap = box.maxX > solid.rect.minX + 1 && box.minX < solid.rect.maxX - 1
            if horizOverlap && abs(bottom - solid.rect.maxY) <= 5.0 { return false }
        }
        for bar in barricades where !bar.isBroken {
            let horizOverlap = box.maxX > bar.rect.minX + 1 && box.minX < bar.rect.maxX - 1
            if horizOverlap && abs(bottom - bar.rect.maxY) <= 5.0 { return false }
        }
        for plat in map.oneWayPlatforms {
            let horizOverlap = box.maxX > plat.rect.minX + 2 && box.minX < plat.rect.maxX - 2
            if horizOverlap && abs(bottom - plat.rect.maxY) <= 4.5 { return true }
        }
        for mplat in movingPlatforms {
            let rect = mplat.rect
            let horizOverlap = box.maxX > rect.minX + 2 && box.minX < rect.maxX - 2
            if horizOverlap && abs(bottom - rect.maxY) <= 6.0 { return true }
        }
        return false
    }

    // MARK: - Hammer State Machine (Tap Swing, Charged Heavy Smash & Aerial Drop-Slam)

    private func updateFighterHammer(index i: Int, input: PlayerInput, dt: Double) {
        let id = fighters[i].id
        var rt = runtime[id] ?? FighterRuntime()

        let swingHeld = input.swingPressed
        let swingJustPressed = swingHeld && !rt.prevSwingHeld
        let swingJustReleased = !swingHeld && rt.prevSwingHeld
        rt.prevSwingHeld = swingHeld

        switch fighters[i].swingPhase {
        case .idle:
            fighters[i].chargeProgress = 0
            if swingJustPressed && fighters[i].swingCooldown <= 0 && fighters[i].hitStunTimer <= 0 {
                rt.chargeHoldTime = 0
                rt.lastSwingAim = input.aimAngle
                if let aim = input.aimAngle, abs(cos(aim)) > 0.15 {
                    fighters[i].facing = cos(aim) >= 0 ? 1 : -1
                }
                fighters[i].swingAngle = input.aimAngle ?? (fighters[i].facing >= 0 ? 0.0 : .pi)

                // Aerial downward aim triggers an instant Drop-Slam!
                if !fighters[i].isGrounded, let aim = input.aimAngle, sin(aim) < -0.65 {
                    fighters[i].isGroundPounding = true
                    fighters[i].vy = min(fighters[i].vy, -460)
                    launchHammerSwing(index: i, rt: &rt, charge: 0.45)
                } else {
                    fighters[i].swingPhase = .charging
                }
            }

        case .charging:
            if fighters[i].hitStunTimer > 0 {
                fighters[i].swingPhase = .idle
                fighters[i].chargeProgress = 0
                rt.chargeHoldTime = 0
            } else {
                rt.chargeHoldTime += dt
                if let aim = input.aimAngle {
                    rt.lastSwingAim = aim
                    fighters[i].swingAngle = aim
                } else {
                    fighters[i].swingAngle = fighters[i].facing >= 0 ? 0.0 : .pi
                }
                let charge = min(1.0, rt.chargeHoldTime / GameConstants.hammerMaxChargeTime)
                fighters[i].chargeProgress = charge

                // Quick tap (released within ~0.12s) or release at any charge or full charge auto-unleash
                if swingJustReleased || !swingHeld || rt.chargeHoldTime >= GameConstants.hammerMaxChargeTime + 0.18 {
                    let finalCharge = rt.chargeHoldTime < 0.16 ? 0.0 : charge
                    launchHammerSwing(index: i, rt: &rt, charge: finalCharge)
                }
            }

        case .windup, .active, .recovery:
            fighters[i].swingTimer -= dt
            if fighters[i].swingTimer <= 0 {
                switch fighters[i].swingPhase {
                case .windup:
                    fighters[i].swingPhase = .active
                    fighters[i].swingTimer = GameConstants.hammerActive
                case .active:
                    fighters[i].swingPhase = .recovery
                    fighters[i].swingTimer = GameConstants.hammerRecovery
                case .recovery, .idle, .charging:
                    fighters[i].swingPhase = .idle
                    fighters[i].swingTimer = 0
                    fighters[i].chargeProgress = 0
                }
            }
        }

        runtime[id] = rt
    }

    private func launchHammerSwing(index i: Int, rt: inout FighterRuntime, charge: Double) {
        let angle = rt.lastSwingAim ?? (fighters[i].facing >= 0 ? 0.0 : .pi)
        fighters[i].swingAngle = angle
        fighters[i].swingDirection = fighters[i].facing >= 0 ? -1.0 : 1.0
        fighters[i].chargeProgress = charge
        fighters[i].swingPhase = .windup
        fighters[i].swingTimer = charge >= 0.55 ? GameConstants.hammerWindup * 0.65 : GameConstants.hammerWindup
        fighters[i].swingCooldown = fighters[i].effectiveSwingCooldown
        rt.swingHitIds.removeAll()
        rt.swingBarricadeIds.removeAll()
        rt.clashedThisSwing = false
        rt.chargeHoldTime = 0

        // Storm Volt (Lightning) ability: electric forward lunge impulse on every strike!
        if fighters[i].goldWeaponTimer > 0, let gw = fighters[i].activeGoldWeapon, gw.hasLightningLunge {
            let lungeDir = abs(cos(angle)) > 0.12 ? (cos(angle) >= 0 ? 1.0 : -1.0) : fighters[i].facing
            fighters[i].vx = lungeDir * max(abs(fighters[i].vx), 360.0)
            if !fighters[i].isGrounded {
                fighters[i].vy = max(fighters[i].vy, 90.0)
            }
        }

        emit(
            charge >= 0.55 ? .heavySwing : .swing,
            x: fighters[i].x,
            y: fighters[i].y,
            actorId: fighters[i].id,
            detail: charge >= 0.55 ? fighters[i].fighterStyle.battleCry : nil
        )
    }

    private func applyGroundPoundShockwave(attackerIndex i: Int) {
        let attacker = fighters[i]
        let isGravitySlam = attacker.goldWeaponTimer > 0 && (attacker.activeGoldWeapon?.hasGravitySlam ?? false)
        let radiusX: Double = isGravitySlam ? 155 : 88
        let radiusY: Double = isGravitySlam ? 72 : 52
        let kb: Double = isGravitySlam ? 1.48 : 1.15
        for j in fighters.indices where j != i {
            guard fighters[j].isAlive && fighters[j].invulnerableTimer <= 0 else { continue }
            // Zero friendly fire: teammates never damage each other!
            guard !areTeammates(attacker, fighters[j]) else { continue }
            let dx = fighters[j].x - attacker.x
            let dy = fighters[j].y - attacker.y
            if abs(dx) < radiusX && abs(dy) < radiusY {
                applyHammerHit(attackerIndex: i, targetIndex: j, extraKnockback: kb)
            }
        }
    }

    // MARK: - Combat Resolution (Clashes, 4-HP Hits, Barricade Smashes)

    private func resolveHammerCombat() {
        let count = fighters.count

        // 1. Hammer-vs-Hammer CLASHES
        for i in 0..<count {
            guard fighters[i].isAlive && fighters[i].swingPhase == .active else { continue }
            guard !(runtime[fighters[i].id]?.clashedThisSwing ?? false) else { continue }

            for j in (i + 1)..<count {
                guard fighters[j].isAlive && fighters[j].swingPhase == .active else { continue }
                guard !(runtime[fighters[j].id]?.clashedThisSwing ?? false) else { continue }
                // Teammates never clash weapons with each other!
                guard !areTeammates(fighters[i], fighters[j]) else { continue }

                let dx = fighters[j].x - fighters[i].x
                let dy = fighters[j].y - fighters[i].y
                let dist = hypot(dx, dy)
                let clashRange = max(fighters[i].effectiveHammerReach, fighters[j].effectiveHammerReach) * 1.42
                if dist <= clashRange {
                    runtime[fighters[i].id]?.clashedThisSwing = true
                    runtime[fighters[j].id]?.clashedThisSwing = true
                    fighters[i].swingPhase = .recovery
                    fighters[i].swingTimer = GameConstants.hammerRecovery
                    fighters[j].swingPhase = .recovery
                    fighters[j].swingTimer = GameConstants.hammerRecovery
                    fighters[i].clashesWon += 1
                    fighters[j].clashesWon += 1
                    if fighters[i].ultimateActiveTimer <= 0 {
                        fighters[i].rage = min(100.0, fighters[i].rage + 18.0)
                    }
                    if fighters[j].ultimateActiveTimer <= 0 {
                        fighters[j].rage = min(100.0, fighters[j].rage + 18.0)
                    }

                    let nx = dist > 0.01 ? dx / dist : (fighters[i].facing >= 0 ? 1 : -1)
                    fighters[i].vx = -nx * GameConstants.clashKnockback
                    fighters[i].vy = max(fighters[i].vy, 175)
                    fighters[j].vx = nx * GameConstants.clashKnockback
                    fighters[j].vy = max(fighters[j].vy, 175)
                    hitstopTimer = max(hitstopTimer, GameConstants.hitstopClash)

                    emit(
                        .clash,
                        x: (fighters[i].x + fighters[j].x) * 0.5,
                        y: (fighters[i].y + fighters[j].y) * 0.5,
                        actorId: fighters[i].id,
                        targetId: fighters[j].id,
                        detail: "⚔️ HAMMER CLASH!"
                    )
                    break
                }
            }
        }

        // 2. Smashable Barricades
        for i in 0..<count {
            guard fighters[i].isAlive && fighters[i].swingPhase == .active else { continue }
            let attackerId = fighters[i].id
            let reach = fighters[i].effectiveHammerReach

            for bIdx in barricades.indices where !barricades[bIdx].isBroken {
                let barId = barricades[bIdx].id
                if runtime[attackerId]?.swingBarricadeIds.contains(barId) == true { continue }
                let rect = barricades[bIdx].rect
                let cx = max(rect.minX, min(fighters[i].x, rect.maxX))
                let cy = max(rect.minY, min(fighters[i].y, rect.maxY))
                if hypot(cx - fighters[i].x, cy - fighters[i].y) <= reach {
                    runtime[attackerId]?.swingBarricadeIds.insert(barId)
                    // Charged heavy smash, Magma Hammer, or any Golden Weapon shatters a barricade in 1 blow!
                    let dmg = (fighters[i].chargeProgress >= 0.55 || fighters[i].magmaHammerTimer > 0 || fighters[i].goldWeaponTimer > 0) ? 2 : 1
                    barricades[bIdx].hp = max(0, barricades[bIdx].hp - dmg)
                    if barricades[bIdx].isBroken {
                        emit(.barricadeBreak, x: rect.midX, y: rect.midY, actorId: attackerId, detail: "BREACHED!")
                    } else {
                        emit(.barricadeHit, x: rect.midX, y: rect.midY, actorId: attackerId)
                    }
                }
            }

            // Skyline Metro Hit-Activated Rail Switch!
            for tIdx in worldToys.indices where worldToys[tIdx].kind == .metroRailSwitch && worldToys[tIdx].cooldown <= 0 {
                let sw = worldToys[tIdx]
                if hypot(fighters[i].x - sw.rect.midX, fighters[i].y - sw.rect.midY) <= reach + 24 {
                    worldToys[tIdx].cooldown = 5.0
                    metroPhaseSign = -metroPhaseSign
                    emit(.worldToyTrigger, x: sw.rect.midX, y: sw.rect.midY, actorId: attackerId, detail: "switch")
                    for k in fighters.indices where k != i && fighters[k].isAlive && !areTeammates(fighters[i], fighters[k]) {
                        if hypot(fighters[k].x - sw.rect.midX, fighters[k].y - sw.rect.midY) <= 190 {
                            applyHammerHit(attackerIndex: i, targetIndex: k, extraKnockback: 1.25, allowElementalCascade: false, damageOverride: 1, calloutOverride: "⚡ RAIL SHOCK!")
                        }
                    }
                }
            }
        }

        // 3. Hammer Hits on Fighters (1 damage normal = 10 hits to KO; 2 damage legendary = 5 hits to KO)
        for i in 0..<count {
            guard fighters[i].isAlive && fighters[i].swingPhase == .active else { continue }
            let attackerId = fighters[i].id

            for j in 0..<count where i != j {
                guard fighters[j].isAlive && fighters[j].invulnerableTimer <= 0 else { continue }
                // Zero friendly fire: teammates cannot damage or knock back each other!
                guard !areTeammates(fighters[i], fighters[j]) else { continue }
                let targetId = fighters[j].id
                if runtime[attackerId]?.swingHitIds.contains(targetId) == true { continue }

                if isTargetInHammerArc(attacker: fighters[i], target: fighters[j]) {
                    runtime[attackerId]?.swingHitIds.insert(targetId)
                    // Perfect Dash-Parry: deflects incoming smash, stuns attacker & awards +25 Rage!
                    if fighters[j].parryWindowTimer > 0 && fighters[i].ultimateActiveTimer <= 0 {
                        fighters[j].parryWindowTimer = 0
                        fighters[j].invulnerableTimer = max(fighters[j].invulnerableTimer, 0.45)
                        fighters[j].rage = min(100.0, fighters[j].rage + 25.0)
                        fighters[j].parriesLanded += 1
                        fighters[j].activeEmote = "🛡️ PARRY!"
                        fighters[j].emoteTimer = 1.4

                        let deflectDir: Double = fighters[i].x < fighters[j].x ? -1.0 : 1.0
                        fighters[i].hitStunTimer = max(fighters[i].hitStunTimer, 0.55)
                        fighters[i].swingPhase = .idle
                        fighters[i].swingTimer = 0
                        fighters[i].chargeProgress = 0
                        fighters[i].vx = deflectDir * 290
                        fighters[i].vy = 210
                        fighters[i].isGrounded = false
                        hitstopTimer = max(hitstopTimer, 0.06)

                        emit(
                            .perfectParry,
                            x: (fighters[i].x + fighters[j].x) * 0.5,
                            y: (fighters[i].y + fighters[j].y) * 0.5,
                            actorId: fighters[j].id,
                            targetId: fighters[i].id,
                            detail: "🛡️ PERFECT PARRY!"
                        )
                    } else {
                        let kbBonus = fighters[i].effectiveKnockbackMultiplier
                        applyHammerHit(attackerIndex: i, targetIndex: j, extraKnockback: kbBonus)
                    }
                }
            }
        }
    }

    private func isTargetInHammerArc(attacker: FighterState, target: FighterState) -> Bool {
        let box = target.boundingBox
        let closestX = max(box.minX, min(attacker.x, box.maxX))
        let closestY = max(box.minY, min(attacker.y, box.maxY))
        let dist = hypot(closestX - attacker.x, closestY - attacker.y)

        if dist > attacker.effectiveHammerReach { return false }
        if dist < 24 { return true }

        let arcMult = attacker.goldWeaponTimer > 0 ? (attacker.activeGoldWeapon?.swingArcMultiplier ?? 1.0) : 1.0
        let allowedHalfArc = min(.pi, GameConstants.hammerArcHalfAngle * arcMult)
        let angleToTarget = atan2(target.y - attacker.y, target.x - attacker.x)
        let angleDiff = abs(normalizeAngle(angleToTarget - attacker.swingAngle))
        return angleDiff <= allowedHalfArc
    }

    private func applyHammerHit(
        attackerIndex i: Int,
        targetIndex j: Int,
        extraKnockback: Double = 1.0,
        allowElementalCascade: Bool = true,
        damageOverride: Int? = nil,
        calloutOverride: String? = nil
    ) {
        let attacker = fighters[i]
        let activeElement = attacker.goldWeaponTimer > 0 ? attacker.activeGoldWeapon : nil
        let dmg = damageOverride ?? attacker.effectiveWeaponDamage
        fighters[j].hp = max(0, fighters[j].hp - dmg)
        fighters[j].damageTaken += dmg
        fighters[j].invulnerableTimer = GameConstants.hitInvulnerability

        // Royal Eclipse (Void Gold) Super-Armor: fighter keeps swinging without hit-stun while mid-swing!
        let targetSuperArmor = fighters[j].goldWeaponTimer > 0
            && (fighters[j].activeGoldWeapon?.hasSuperArmor ?? false)
            && (fighters[j].swingPhase == .windup || fighters[j].swingPhase == .active)
            && fighters[j].hp > 0

        if !targetSuperArmor {
            fighters[j].hitStunTimer = GameConstants.hitStun
            fighters[j].swingPhase = .idle
            fighters[j].swingTimer = 0
            fighters[j].chargeProgress = 0
            fighters[j].isGroundPounding = false
        }
        fighters[i].hitsLanded += 1
        lastAttackerByVictim[fighters[j].id] = fighters[i].id
        // Hit Combo Counter!
        fighters[i].comboCount += 1
        fighters[i].comboTimer = 2.6
        if fighters[i].comboCount >= 3 {
            if fighters[i].ultimateActiveTimer <= 0 {
                fighters[i].rage = min(100.0, fighters[i].rage + 6.0)
            }
            let tag = fighters[i].comboCount >= 5 ? "⚡ \(fighters[i].comboCount)x UNSTOPPABLE!" : "🔥 \(fighters[i].comboCount)x COMBO!"
            emit(.comboMilestone, x: fighters[j].x, y: fighters[j].y + 44, actorId: fighters[i].id, detail: tag)
        }
        // Build Rage Meter on hits dealt & taken (unless currently firing an Ultimate!)
        if fighters[i].ultimateActiveTimer <= 0 {
            fighters[i].rage = min(100.0, fighters[i].rage + 20.0)
        }
        if fighters[j].ultimateActiveTimer <= 0 {
            fighters[j].rage = min(100.0, fighters[j].rage + 14.0)
        }

        let dx = fighters[j].x - attacker.x
        let pushDir: Double = abs(dx) > 4 ? (dx > 0 ? 1 : -1) : attacker.facing
        let armorScale = targetSuperArmor ? 0.45 : 1.0
        let missingRatio = Double(fighters[j].maxHP - fighters[j].hp) / Double(max(1, fighters[j].maxHP))
        let kbScale = (1.0 + missingRatio * 0.36) * extraKnockback * armorScale
        let waveLift = (activeElement?.hasTidalWave ?? false) ? 1.18 : 1.0
        fighters[j].vx = pushDir * GameConstants.hammerKnockbackX * kbScale
        fighters[j].vy = GameConstants.hammerKnockbackY * kbScale * waveLift
        fighters[j].isGrounded = false

        // In King of the Crown, knocking the crown holder loosens the crown!
        if gameMode == .kingOfTheCrown, var currentCrown = crown, currentCrown.holderId == fighters[j].id {
            currentCrown.holderId = nil
            currentCrown.x = max(120, min(map.width - 120, fighters[j].x + pushDir * 68))
            currentCrown.y = max(90, min(map.height - 120, fighters[j].y + 42))
            crown = currentCrown
            crownDropCooldown = 0.65
            emit(.crownDrop, x: currentCrown.x, y: currentCrown.y, actorId: attacker.id, targetId: fighters[j].id, detail: "👑 CROWN DROPPED!")
        }

        if fighters[j].hp <= 0 {
            // In Co-Op Wave Survival, downed human stays revivable if another human teammate is alive!
            let canBeRevived = gameMode == .waveSurvival
                && !fighters[j].isBot
                && fighters.contains(where: { !$0.isBot && $0.id != fighters[j].id && $0.isAlive && !$0.isDowned })
            if canBeRevived {
                fighters[j].isAlive = false
                fighters[j].isDowned = true
                fighters[j].reviveProgress = 0
                emit(.eliminated, x: fighters[j].x, y: fighters[j].y, actorId: attacker.id, targetId: fighters[j].id, remainingHP: 0, detail: "🚑 \(fighters[j].name) DOWN! Stand nearby to revive!")
            } else {
                fighters[j].isAlive = false
                eliminationCounter += 1
                fighters[j].eliminationOrder = eliminationCounter
                fighters[i].eliminations += 1
                hitstopTimer = max(hitstopTimer, GameConstants.hitstopKO)
                emit(
                    .eliminated,
                    x: fighters[j].x,
                    y: fighters[j].y,
                    actorId: attacker.id,
                    targetId: fighters[j].id,
                    remainingHP: 0,
                    detail: "\(attacker.name) (\(attacker.fighterStyle.koQuip)) K.O.'d \(fighters[j].name)!"
                )
            }
        } else {
            hitstopTimer = max(hitstopTimer, GameConstants.hitstopHit)
            let hitText: String
            if let calloutOverride {
                hitText = calloutOverride
            } else if let elem = activeElement {
                hitText = "\(elem.iconEmoji) -\(dmg)!"
            } else {
                hitText = extraKnockback > 1.25 ? "SMASH -1" : "-1"
            }
            emit(
                .hit,
                x: fighters[j].x,
                y: fighters[j].y,
                actorId: attacker.id,
                targetId: fighters[j].id,
                remainingHP: fighters[j].hp,
                detail: hitText
            )
        }

        // Elemental secondary abilities (never recurse infinitely via allowElementalCascade = false)
        guard allowElementalCascade, let elem = activeElement else { return }

        if elem.hasBurnBurst {
            // 🔥 Solar Inferno: explosive fiery burn blast around impact point!
            let impactX = fighters[j].x
            let impactY = fighters[j].y
            for k in fighters.indices where k != i && k != j {
                guard fighters[k].isAlive && fighters[k].invulnerableTimer <= 0 else { continue }
                guard !areTeammates(attacker, fighters[k]) else { continue }
                if hypot(fighters[k].x - impactX, fighters[k].y - impactY) <= 105.0 {
                    applyHammerHit(
                        attackerIndex: i,
                        targetIndex: k,
                        extraKnockback: 1.25,
                        allowElementalCascade: false,
                        damageOverride: 1,
                        calloutOverride: "🔥 BURN!"
                    )
                }
            }
        } else if elem.hasLightningLunge {
            // ⚡ Storm Volt: chain lightning zap to nearest enemy within 140px!
            let impactX = fighters[j].x
            let impactY = fighters[j].y
            var bestK: Int?
            var bestDist = 140.0
            for k in fighters.indices where k != i && k != j {
                guard fighters[k].isAlive && fighters[k].invulnerableTimer <= 0 else { continue }
                guard !areTeammates(attacker, fighters[k]) else { continue }
                let d = hypot(fighters[k].x - impactX, fighters[k].y - impactY)
                if d < bestDist {
                    bestDist = d
                    bestK = k
                }
            }
            if let k = bestK {
                applyHammerHit(
                    attackerIndex: i,
                    targetIndex: k,
                    extraKnockback: 1.05,
                    allowElementalCascade: false,
                    damageOverride: 1,
                    calloutOverride: "⚡ CHAIN!"
                )
            }
        }
    }

    private func buildWorldToys(for map: ArenaMap) -> [WorldToyState] {
        switch map.theme {
        case .neon:
            // Linked Cyan <-> Magenta Warp Portals on upper-left & upper-right flank balconies!
            let ax = 180.0, ay = 960.0
            let bx = map.width - 180.0, by = 960.0
            return [
                WorldToyState(id: "neon-portal-a", kind: .neonPortalA, x: ax - 24, y: ay - 36, w: 48, h: 72, linkedX: bx, linkedY: by),
                WorldToyState(id: "neon-portal-b", kind: .neonPortalB, x: bx - 24, y: by - 36, w: 48, h: 72, linkedX: ax, linkedY: ay),
            ]
        case .sahara:
            // Crumbling Sandstone Bridge spanning the central desert chasm!
            return [
                WorldToyState(id: "sahara-bridge", kind: .saharaCrumbleBridge, x: map.width * 0.5 - 115, y: 520, w: 230, h: 20),
            ]
        case .nature:
            // Twin Directional Bouncy Giant Mushrooms on mid-level outer boughs for aerial combos!
            return [
                WorldToyState(id: "canopy-shroom-l", kind: .canopyBounceMushroom, x: 340, y: 460, w: 68, h: 36, dirX: 1.0),
                WorldToyState(id: "canopy-shroom-r", kind: .canopyBounceMushroom, x: map.width - 408, y: 460, w: 68, h: 36, dirX: -1.0),
            ]
        case .atlantis:
            // Mid-tier Horizontal Hydro-Current Jet Stream!
            return [
                WorldToyState(id: "atlantis-jet", kind: .atlantisHydroCurrent, x: map.width * 0.24, y: 560, w: map.width * 0.52, h: 76, dirX: 1.0),
            ]
        case .metro:
            // Hit-Activated Power Switch reversing metro lifts & shocking nearby foes!
            return [
                WorldToyState(id: "metro-switch", kind: .metroRailSwitch, x: map.width * 0.5 - 24, y: 520, w: 48, h: 48),
            ]
        }
    }

    private func updateWorldToys(dt: Double) {
        if !portalCooldowns.isEmpty {
            for key in Array(portalCooldowns.keys) {
                let rem = (portalCooldowns[key] ?? 0) - dt
                if rem <= 0 { portalCooldowns.removeValue(forKey: key) } else { portalCooldowns[key] = rem }
            }
        }

        for tIdx in worldToys.indices {
            if worldToys[tIdx].cooldown > 0 {
                worldToys[tIdx].cooldown = max(0, worldToys[tIdx].cooldown - dt)
            }
            let toy = worldToys[tIdx]
            switch toy.kind {
            case .neonPortalA, .neonPortalB:
                guard let destX = toy.linkedX, let destY = toy.linkedY else { continue }
                for fIdx in fighters.indices where fighters[fIdx].isAlive {
                    let fid = fighters[fIdx].id
                    guard (portalCooldowns[fid] ?? 0) <= 0 else { continue }
                    if hypot(fighters[fIdx].x - toy.rect.midX, fighters[fIdx].y - toy.rect.midY) <= 42 {
                        fighters[fIdx].x = destX
                        fighters[fIdx].y = destY
                        portalCooldowns[fid] = 1.8
                        emit(.worldToyTrigger, x: destX, y: destY, actorId: fid, detail: "portal")
                    }
                }

            case .saharaCrumbleBridge:
                if toy.isShaking {
                    let rem = (toyTimers[toy.id] ?? 0) - dt
                    if rem <= 0 {
                        worldToys[tIdx].isShaking = false
                        worldToys[tIdx].isCollapsed = true
                        toyTimers[toy.id] = 4.0
                    } else {
                        toyTimers[toy.id] = rem
                    }
                } else if toy.isCollapsed {
                    let rem = (toyTimers[toy.id] ?? 0) - dt
                    if rem <= 0 {
                        worldToys[tIdx].isCollapsed = false
                        toyTimers.removeValue(forKey: toy.id)
                    } else {
                        toyTimers[toy.id] = rem
                    }
                }

            case .canopyBounceMushroom:
                for fIdx in fighters.indices where fighters[fIdx].isAlive {
                    if fighters[fIdx].boundingBox.intersects(toy.rect) && fighters[fIdx].vy <= 60 {
                        fighters[fIdx].vy = 860
                        fighters[fIdx].vx = toy.dirX * 360
                        fighters[fIdx].isGrounded = false
                        fighters[fIdx].airJumpsRemaining = max(fighters[fIdx].airJumpsRemaining, 1)
                        emit(.worldToyTrigger, x: toy.rect.midX, y: toy.rect.maxY, actorId: fighters[fIdx].id, detail: "mushroom")
                    }
                }

            case .atlantisHydroCurrent:
                let flip = (toyTimers[toy.id] ?? 8.0) - dt
                if flip <= 0 {
                    worldToys[tIdx].dirX = -toy.dirX
                    toyTimers[toy.id] = 8.0
                } else {
                    toyTimers[toy.id] = flip
                }
                let dir = worldToys[tIdx].dirX
                for fIdx in fighters.indices where fighters[fIdx].isAlive {
                    if fighters[fIdx].boundingBox.intersects(toy.rect) {
                        fighters[fIdx].vx = max(-520, min(520, fighters[fIdx].vx + dir * 1350 * dt))
                    }
                }

            case .metroRailSwitch:
                break
            }
        }
    }

    private func triggerRingOutKO(victimIndex j: Int) {
        let victim = fighters[j]
        fighters[j].hp = 0
        fighters[j].isAlive = false
        eliminationCounter += 1
        fighters[j].eliminationOrder = eliminationCounter
        let attackerId = lastAttackerByVictim[victim.id]
        if let aid = attackerId, let aIdx = fighters.firstIndex(where: { $0.id == aid }) {
            fighters[aIdx].eliminations += 1
        }
        hitstopTimer = max(hitstopTimer, GameConstants.hitstopKO)
        emit(
            .ringOutKO,
            x: victim.x,
            y: victim.y,
            actorId: attackerId,
            targetId: victim.id,
            remainingHP: 0,
            detail: "💥 RING-OUT! \(victim.name) BLASTED OFF!"
        )
    }

    private func updateWaveSurvival(dt: Double) {
        guard gameMode == .waveSurvival, var ws = waveState else { return }

        // Co-Op Teammate Revive (stand within 78px of downed human teammate for 2.0s!)
        for dIdx in fighters.indices where !fighters[dIdx].isBot && fighters[dIdx].isDowned {
            let downed = fighters[dIdx]
            let rescuerNearby = fighters.contains { f in
                !f.isBot && f.isAlive && !f.isDowned && f.id != downed.id && hypot(f.x - downed.x, f.y - downed.y) <= 78
            }
            if rescuerNearby {
                fighters[dIdx].reviveProgress = min(1.0, fighters[dIdx].reviveProgress + dt / 2.0)
                if fighters[dIdx].reviveProgress >= 1.0 {
                    fighters[dIdx].isDowned = false
                    fighters[dIdx].isAlive = true
                    fighters[dIdx].hp = max(4, fighters[dIdx].maxHP / 2)
                    fighters[dIdx].invulnerableTimer = 1.2
                    fighters[dIdx].reviveProgress = 0
                    emit(.teammateRevived, x: downed.x, y: downed.y, targetId: downed.id, detail: "💚 \(downed.name) REVIVED!")
                }
            } else {
                fighters[dIdx].reviveProgress = max(0, fighters[dIdx].reviveProgress - dt * 0.4)
            }
        }

        let aliveRaiders = fighters.filter { $0.isBot && $0.isAlive }.count
        ws.enemiesRemaining = aliveRaiders

        // Wave Cleared! Spawn next escalating wave automatically!
        let aliveHumans = fighters.filter { !$0.isBot && $0.isAlive }
        if aliveRaiders == 0 && !aliveHumans.isEmpty {
            ws.totalWavesCleared += 1
            ws.waveNumber += 1
            ws.isBossWave = (ws.waveNumber % 3 == 0)

            // Heal surviving humans +3 HP and revive any downed teammates between waves!
            for idx in fighters.indices where !fighters[idx].isBot {
                if fighters[idx].isDowned {
                    fighters[idx].isDowned = false
                    fighters[idx].isAlive = true
                    fighters[idx].hp = max(5, fighters[idx].maxHP / 2)
                } else if fighters[idx].isAlive {
                    fighters[idx].hp = min(fighters[idx].maxHP, fighters[idx].hp + 3)
                }
            }

            // Clear old dead raiders and spawn fresh wave raiders (teamId = 1)!
            fighters.removeAll(where: { $0.isBot })
            let raiderCount = min(6, 2 + ws.waveNumber)
            let styles = FighterStyle.allCases.shuffled(using: &rng)
            for k in 0..<raiderCount {
                let st = styles[k % styles.count]
                let isBoss = ws.isBossWave && k == 0
                botCounter += 1
                let spawn = map.spawns[(k + 2) % map.spawns.count]
                let hp = isBoss ? rules.hpPreset.rawValue + 6 : max(4, rules.hpPreset.rawValue - 2 + ws.waveNumber / 2)
                let bot = FighterState(
                    id: "wave-\(ws.waveNumber)-bot-\(botCounter)",
                    name: isBoss ? "BOSS \(st.defaultBotName)" : st.defaultBotName,
                    slotIndex: min(GameConstants.maxPlayers - 1, k + 2),
                    teamId: 1,
                    isBot: true,
                    isHost: false,
                    isDisconnected: false,
                    reconnectGraceRemaining: 0,
                    fighterStyle: st,
                    hammerStyle: HammerStyle.allCases[k % HammerStyle.allCases.count],
                    x: spawn.x,
                    y: spawn.y,
                    vx: 0,
                    vy: 0,
                    facing: spawn.facing,
                    isGrounded: false,
                    isWallSliding: false,
                    wallDir: 0,
                    airJumpsRemaining: 1,
                    isGroundPounding: false,
                    hp: hp,
                    maxHP: hp,
                    isAlive: true,
                    invulnerableTimer: 0.8,
                    hitStunTimer: 0,
                    dashTimer: 0,
                    dashCooldown: 0,
                    magmaHammerTimer: 0,
                    quicksilverTimer: 0,
                    activeGoldWeapon: nil,
                    goldWeaponTimer: 0,
                    swingPhase: .idle,
                    swingTimer: 0,
                    swingCooldown: 0,
                    swingAngle: 0,
                    swingDirection: 1,
                    chargeProgress: 0,
                    hitsLanded: 0,
                    clashesWon: 0,
                    eliminations: 0,
                    roundWins: 0,
                    isBoss: isBoss
                )
                fighters.append(bot)
                runtime[bot.id] = FighterRuntime()
                pendingInputs[bot.id] = PlayerInput()
            }
            ws.enemiesRemaining = raiderCount
            waveState = ws
            emit(
                .waveCleared,
                x: map.width * 0.5,
                y: map.height * 0.6,
                detail: ws.isBossWave ? "🌊 WAVE \(ws.waveNumber) • BOSS SIEGE!" : "🌊 WAVE \(ws.waveNumber) INCOMING!"
            )
            return
        }
        waveState = ws
    }

    private func checkVictoryCondition() {
        if gameMode == .trainingDojo { return }
        if gameMode == .waveSurvival {
            let aliveHumans = fighters.filter { !$0.isBot && $0.isAlive }
            if aliveHumans.isEmpty {
                phase = .roundOver
                slowMoTimer = 1.0
                winnerId = nil
                winnerTeamId = 1
                winnerName = "Wave \(waveState?.waveNumber ?? 1) Siege"
                finalizePodiumAndAwards()
                emit(.roundWin, x: map.width * 0.5, y: map.height * 0.5, detail: "🌊 SURVIVED \(waveState?.totalWavesCleared ?? 0) WAVES!")
            }
            return
        }
        let alive = fighters.filter(\.isAlive)
        if fighters.isEmpty {
            if phase == .playing { phase = .lobby }
            return
        }
        guard fighters.count >= 2 || phase == .playing else { return }

        if teamMode.isTeamBattle {
            let aliveTeams = Set(alive.compactMap(\.teamId))

            if alive.count == 2 && aliveTeams.count == 2 && !announcedFinalDuel {
                announcedFinalDuel = true
                isFinalDuel = true
                emit(.finalDuel, x: map.width * 0.5, y: map.height * 0.5, detail: "FINAL DUEL!")
            }

            if aliveTeams.count <= 1 {
                phase = .roundOver
                slowMoTimer = 1.15
                if let winTid = aliveTeams.first, let tIdx = teams.firstIndex(where: { $0.id == winTid }) {
                    teams[tIdx].roundWins += 1
                    winnerTeamId = winTid
                    winnerId = alive.first?.id
                    winnerName = teams[tIdx].name
                    let focus = alive.first
                    let fx = focus?.x ?? (map.width * 0.5)
                    let fy = focus?.y ?? (map.height * 0.5)

                    if teams[tIdx].roundWins >= seriesMode.rawValue {
                        seriesChampionTeamId = winTid
                        seriesChampionId = winnerId
                        seriesChampionName = teams[tIdx].name
                        finalizePodiumAndAwards()
                        emit(
                            .seriesWin,
                            x: fx,
                            y: fy,
                            actorId: winnerId,
                            detail: "\(teams[tIdx].name.uppercased()) ARE CHAMPIONS!"
                        )
                    } else {
                        finalizePodiumAndAwards()
                        emit(
                            .roundWin,
                            x: fx,
                            y: fy,
                            actorId: winnerId,
                            detail: "\(teams[tIdx].name.uppercased()) WIN ROUND \(roundNumber)!"
                        )
                    }
                } else {
                    winnerId = nil
                    winnerTeamId = nil
                    winnerName = "Draw"
                    finalizePodiumAndAwards()
                    emit(.roundWin, x: map.width * 0.5, y: map.height * 0.5, detail: "DRAW!")
                }
            }
            return
        }

        // Free-For-All victory: last character alive wins!
        if initialFighterCount >= 3 && alive.count == 2 && !announcedFinalDuel {
            announcedFinalDuel = true
            isFinalDuel = true
            emit(.finalDuel, x: map.width * 0.5, y: map.height * 0.5, detail: "FINAL DUEL!")
        }

        if alive.count <= 1 {
            phase = .roundOver
            slowMoTimer = 1.15
            if let winner = alive.first, let idx = fighters.firstIndex(where: { $0.id == winner.id }) {
                fighters[idx].roundWins += 1
                fighters[idx].activeEmote = winner.fighterStyle.koQuip
                fighters[idx].emoteTimer = 4.0
                winnerId = winner.id
                winnerTeamId = nil
                winnerName = winner.name

                if fighters[idx].roundWins >= seriesMode.rawValue {
                    seriesChampionId = winner.id
                    seriesChampionName = winner.name
                    finalizePodiumAndAwards()
                    emit(
                        .seriesWin,
                        x: winner.x,
                        y: winner.y,
                        actorId: winner.id,
                        detail: "\(winner.name) IS CHAMPION!"
                    )
                } else {
                    finalizePodiumAndAwards()
                    emit(
                        .roundWin,
                        x: winner.x,
                        y: winner.y,
                        actorId: winner.id,
                        detail: "\(winner.name) WINS ROUND \(roundNumber)!"
                    )
                }
            } else {
                winnerId = nil
                winnerTeamId = nil
                winnerName = "Draw"
                finalizePodiumAndAwards()
                emit(.roundWin, x: map.width * 0.5, y: map.height * 0.5, detail: "DRAW!")
            }
        }
    }

    private func finalizePodiumAndAwards() {
        // Rank fighters: winner(s) first, then highest eliminationOrder (survived longest), then most eliminations
        let ranked = fighters.sorted { lhs, rhs in
            let lWin = lhs.id == winnerId || (winnerTeamId != nil && lhs.teamId == winnerTeamId && lhs.isAlive)
            let rWin = rhs.id == winnerId || (winnerTeamId != nil && rhs.teamId == winnerTeamId && rhs.isAlive)
            if lWin != rWin { return lWin }
            if lhs.isAlive != rhs.isAlive { return lhs.isAlive }
            if lhs.eliminationOrder != rhs.eliminationOrder { return lhs.eliminationOrder > rhs.eliminationOrder }
            if lhs.eliminations != rhs.eliminations { return lhs.eliminations > rhs.eliminations }
            return lhs.hitsLanded > rhs.hitsLanded
        }

        lastPodium = Array(ranked.prefix(3)).enumerated().map { idx, f in
            PodiumEntry(
                rank: idx + 1,
                fighterId: f.id,
                name: f.name,
                style: f.fighterStyle,
                eliminations: f.eliminations,
                isWinner: idx == 0
            )
        }

        var computed: [MatchAward] = []
        if let topKO = fighters.max(by: { $0.eliminations < $1.eliminations }), topKO.eliminations > 0 {
            computed.append(MatchAward(
                id: "most-kos",
                title: "Most KOs",
                detail: "\(topKO.eliminations) KOs",
                icon: "flame.fill",
                winnerName: topKO.name,
                winnerStyle: topKO.fighterStyle,
                accentHex: "#FF4D29"
            ))
        }
        if let topUlt = fighters.max(by: { $0.ultimatesCast < $1.ultimatesCast }), topUlt.ultimatesCast > 0 {
            computed.append(MatchAward(
                id: "ult-master",
                title: "Ultimate Master",
                detail: "\(topUlt.ultimatesCast) Ults",
                icon: "sparkles",
                winnerName: topUlt.name,
                winnerStyle: topUlt.fighterStyle,
                accentHex: "#FFD166"
            ))
        }
        if let topParry = fighters.max(by: { $0.parriesLanded < $1.parriesLanded }), topParry.parriesLanded > 0 {
            computed.append(MatchAward(
                id: "parry-king",
                title: "Parry Master",
                detail: "\(topParry.parriesLanded) Parries",
                icon: "shield.lefthalf.filled",
                winnerName: topParry.name,
                winnerStyle: topParry.fighterStyle,
                accentHex: "#38BDF8"
            ))
        }
        if let topWinner = ranked.first {
            if topWinner.damageTaken <= 2 {
                computed.append(MatchAward(
                    id: "untouchable",
                    title: "Untouchable",
                    detail: "Only \(topWinner.damageTaken) DMG",
                    icon: "crown.fill",
                    winnerName: topWinner.name,
                    winnerStyle: topWinner.fighterStyle,
                    accentHex: "#10B981"
                ))
            } else if computed.count < 3, let clasher = fighters.max(by: { $0.clashesWon < $1.clashesWon }), clasher.clashesWon > 0 {
                computed.append(MatchAward(
                    id: "clash-titan",
                    title: "Clash Titan",
                    detail: "\(clasher.clashesWon) Clashes",
                    icon: "bolt.fill",
                    winnerName: clasher.name,
                    winnerStyle: clasher.fighterStyle,
                    accentHex: "#A855F7"
                ))
            }
        }
        lastAwards = Array(computed.prefix(3))
    }

    // MARK: - Smart A* NavGraph Multi-Level Bot AI (Zero-Stuck Platformer Routing + Tactical Combat)

    private func computeBotInput(for index: Int, dt: Double) -> PlayerInput {
        let me = fighters[index]
        var rt = runtime[me.id] ?? FighterRuntime()
        rt.botThinkTimer = max(0, rt.botThinkTimer - dt)
        rt.botJumpCooldown = max(0, rt.botJumpCooldown - dt)
        rt.botSwingDelay = max(0, rt.botSwingDelay - dt)
        rt.botRepathTimer = max(0, rt.botRepathTimer - dt)
        rt.botEscapeTimer = max(0, rt.botEscapeTimer - dt)
        if !rt.botBlockedEdges.isEmpty {
            for key in Array(rt.botBlockedEdges.keys) {
                let rem = (rt.botBlockedEdges[key] ?? 0) - dt
                if rem <= 0 {
                    rt.botBlockedEdges.removeValue(forKey: key)
                } else {
                    rt.botBlockedEdges[key] = rem
                }
            }
        }

        // Pick best living OPPONENT (never target your own teammates!)
        guard let target = fighters
            .filter({ $0.id != me.id && $0.isAlive && !areTeammates(me, $0) })
            .min(by: { a, b in
                let dA = hypot(a.x - me.x, (a.y - me.y) * 1.15)
                let dB = hypot(b.x - me.x, (b.y - me.y) * 1.15)
                let scoreA = dA + Double(a.hp) * 32.0 + Double((a.slotIndex + me.slotIndex) % 5) * 14.0
                let scoreB = dB + Double(b.hp) * 32.0 + Double((b.slotIndex + me.slotIndex) % 5) * 14.0
                return scoreA < scoreB
            })
        else {
            runtime[me.id] = rt
            return PlayerInput()
        }

        let dx = target.x - me.x
        let dy = target.y - me.y
        let dist = hypot(dx, dy)

        if rt.botStuckAnchorX == 0 && rt.botStuckAnchorY == 0 {
            rt.botStuckAnchorX = me.x
            rt.botStuckAnchorY = me.y
        }

        // Detect any intact barricade near us (either directly ahead or blocking our path)
        let blockingBarricade = barricades.first { bar in
            !bar.isBroken && hypot(bar.rect.midX - me.x, bar.rect.midY - me.y) < 84
        }

        // --- 1. Select High-Level Goal: Chase Crown (Crown Mode), Grab Elemental Weapons, or Hunt Rival ---
        var goalX = target.x
        var goalY = target.y
        var chasingPickup = false

        if gameMode == .kingOfTheCrown, let c = crown {
            if c.holderId == nil {
                goalX = c.x
                goalY = c.y
                chasingPickup = true
            } else if let holderId = c.holderId, holderId != me.id,
                      let holder = fighters.first(where: { $0.id == holderId && $0.isAlive && !areTeammates(me, $0) })
            {
                goalX = holder.x
                goalY = holder.y
            }
        }

        let weaponHungerRange: Double = (me.goldWeaponTimer <= 0) ? 460.0 : 220.0
        if !chasingPickup, let bestPickup = activePickups
            .filter({ abs($0.y - me.y) < 185 })
            .min(by: {
                hypot($0.x - me.x, $0.y - me.y) < hypot($1.x - me.x, $1.y - me.y)
            })
        {
            let pDist = hypot(bestPickup.x - me.x, bestPickup.y - me.y)
            let boost = bestPickup.kind.isGoldWeapon ? 1.0 : 0.72
            if pDist < weaponHungerRange * boost && dist > 140 {
                goalX = bestPickup.x
                goalY = bestPickup.y
                chasingPickup = true
            }
        }

        // Stay inside the Sudden Death Storm Ring if active!
        if storm.isActive {
            if me.x < storm.safeMinX + 40 || me.x > storm.safeMaxX - 40 || me.y < storm.safeMinY + 40 || me.y > storm.safeMaxY - 40 {
                goalX = (storm.safeMinX + storm.safeMaxX) * 0.5
                goalY = (storm.safeMinY + storm.safeMaxY) * 0.5
                chasingPickup = false
            }
        }

        // --- 2. Active Anti-Stuck Detector with Edge Penalization ---
        rt.botStuckCheckTimer -= dt
        if rt.botStuckCheckTimer <= 0 {
            let moved = hypot(me.x - rt.botStuckAnchorX, me.y - rt.botStuckAnchorY)
            rt.botStuckAnchorX = me.x
            rt.botStuckAnchorY = me.y
            rt.botStuckCheckTimer = 0.50

            if moved < 30 && dist > 92 && blockingBarricade == nil && me.swingPhase == .idle && rt.botEscapeTimer <= 0 {
                // Penalize the failing edge (keeping multiple blocked edges simultaneously to avoid 2-edge oscillation!)
                if rt.botLastEdgeKey >= 0 {
                    rt.botBlockedEdges[rt.botLastEdgeKey] = 4.2
                }
                rt.botPathSteps.removeAll()
                rt.botRepathTimer = 0
                rt.botEscapeTimer = (!isStandingOnPassThrough(fighter: me) && goalY < me.y - 60) ? 1.15 : 0.45
                if me.x < 140 {
                    rt.botEscapeDir = 1
                } else if me.x > map.width - 140 {
                    rt.botEscapeDir = -1
                } else {
                    rt.botEscapeDir = (me.facing >= 0 ? -1.0 : 1.0)
                }
            }
        }

        var input = PlayerInput()
        let feetY = me.y - GameConstants.playerHeight * 0.5
        let ceilingAbove = findBlockingCeiling(x: me.x, y: me.y)

        // --- 3. Ride a Vertical Moving Elevator if it's already carrying us toward goalY ---
        if let activeLift = movingPlatforms.first(where: { mplat in
            let r = mplat.rect
            return me.isGrounded && me.x >= r.minX - 6 && me.x <= r.maxX + 6 && abs(feetY - r.maxY) <= 8
        }) {
            let liftDy = goalY - me.y
            let liftHelpsUp = liftDy > 90 && activeLift.vy > 15
            let liftHelpsDown = liftDy < -90 && activeLift.vy < -15
            if (liftHelpsUp || liftHelpsDown) && dist > 110 {
                let centerDiff = activeLift.rect.midX - me.x
                input.moveX = abs(centerDiff) > 10 ? (centerDiff > 0 ? 0.55 : -0.55) : 0
                runtime[me.id] = rt
                return input
            }
        }

        // --- 4. A* Platformer Pathfinding Navigation ---
        if rt.botEscapeTimer > 0 {
            input.moveX = rt.botEscapeDir
            if isStandingOnPassThrough(fighter: me) && (goalY < me.y - 30) {
                input.dropPressed = true
            } else if me.isWallSliding && rt.botJumpCooldown <= 0 {
                input.jumpPressed = true
                rt.botJumpCooldown = 0.25
            } else if rt.botJumpCooldown <= 0 && ceilingAbove == nil {
                input.jumpPressed = true
                rt.botJumpCooldown = 0.26
            }
            if me.dashCooldown <= 0 && rt.botEscapeTimer > 0.28 {
                input.dashPressed = true
            }
        } else {
            let closeCombatSameLevel = !chasingPickup && dist < 175 && abs(dy) < 64 && !hasSolidWallBetween(ax: me.x, ay: me.y, bx: target.x, by: target.y)

            if closeCombatSameLevel {
                rt.botPathSteps.removeAll()
                // Smart close-quarters spacing & pursuit
                if abs(dx) > 52 {
                    input.moveX = dx > 0 ? 1.0 : -1.0
                } else {
                    if rt.botThinkTimer <= 0 {
                        rt.botStrafeDir = -rt.botStrafeDir
                        rt.botThinkTimer = 0.28 + Double(me.slotIndex % 4) * 0.06
                    }
                    input.moveX = rt.botStrafeDir * 0.65
                }
                if dy > 44 && ceilingAbove == nil && rt.botJumpCooldown <= 0 && me.isGrounded {
                    input.jumpPressed = true
                    rt.botJumpCooldown = 0.28
                }
            } else {
                // Pop reached nodes along the A* path (tighter thresholds so bots don't pop jump pads or pillar clearances early!)
                while let first = rt.botPathSteps.first {
                    let node = navGraph.nodes[first.nodeId]
                    let isJumpPadTarget = node.isJumpPad || first.edgeKind == .jumpPad
                    let reached: Bool
                    if node.isJumpPad {
                        // Only consider a jump pad reached once we're actually launching upward off it or squarely centered
                        reached = (!me.isGrounded && me.vy > 260 && abs(me.x - node.x) < 48)
                            || (abs(me.x - node.x) < 12 && abs(feetY - node.y) < 18)
                    } else if first.edgeKind == .jump {
                        reached = abs(me.x - node.x) < 24 && abs(feetY - node.y) < 30
                    } else if isJumpPadTarget {
                        reached = abs(me.x - node.x) < 32 && abs(feetY - node.y) < 36
                    } else {
                        reached = abs(me.x - node.x) < 28 && abs(feetY - node.y) < 32
                    }
                    if reached {
                        rt.botPathSteps.removeFirst()
                    } else {
                        break
                    }
                }

                // Recompute A* path periodically or whenever path empties
                if rt.botPathSteps.isEmpty || rt.botRepathTimer <= 0 {
                    rt.botPathSteps = navGraph.findPath(
                        fromX: me.x,
                        fromY: feetY,
                        toX: goalX,
                        toY: goalY - GameConstants.playerHeight * 0.5,
                        blockedEdgeKeys: Set(rt.botBlockedEdges.keys)
                    )
                    rt.botRepathTimer = 0.38 + Double(me.slotIndex % 3) * 0.06
                }

                // Follow next A* waypoint cleanly with its exact edge kind
                let stepX: Double
                let stepY: Double
                let edgeKind: NavEdgeKind
                let originNodeId: Int?
                if let nextStep = rt.botPathSteps.first {
                    let nextNode = navGraph.nodes[nextStep.nodeId]
                    stepX = nextNode.x
                    stepY = nextNode.y
                    edgeKind = nextStep.edgeKind
                    originNodeId = nextStep.fromNodeId
                    rt.botLastEdgeKey = nextStep.edgeKey
                } else {
                    stepX = goalX
                    stepY = goalY - GameConstants.playerHeight * 0.5
                    edgeKind = .walk
                    originNodeId = nil
                }

                let navDx = stepX - me.x
                let navDy = stepY - feetY

                if abs(navDx) > 6 {
                    input.moveX = navDx > 0 ? 1.0 : -1.0
                } else {
                    input.moveX = 0
                }

                // Execute edge-specific vertical maneuver!
                switch edgeKind {
                case .dropThrough:
                    if abs(navDx) < 46 && me.isGrounded && isStandingOnPassThrough(fighter: me) {
                        input.dropPressed = true
                    }
                case .dropOff:
                    // Walk cleanly off the ledge toward lower waypoint
                    if abs(navDx) <= 12 && me.isGrounded && isStandingOnPassThrough(fighter: me) {
                        input.dropPressed = true
                    }
                case .jumpPad:
                    // Steer straight onto the jump pad's center while grounded, then steer toward the high landing node once launched!
                    if me.isGrounded, let fromId = originNodeId, fromId >= 0, fromId < navGraph.nodes.count {
                        let padNode = navGraph.nodes[fromId]
                        let padDx = padNode.x - me.x
                        if abs(padDx) > 4 {
                            input.moveX = padDx > 0 ? 1.0 : -1.0
                        } else {
                            input.moveX = 0
                        }
                    }
                case .jump:
                    if rt.botJumpCooldown <= 0 && ceilingAbove == nil {
                        let readyGround = me.isGrounded && (abs(navDx) < 220 || navDy > 28)
                        let readyApexDouble = !me.isGrounded && me.airJumpsRemaining > 0 && me.vy <= 125 && navDy > 26
                        let readyWall = me.isWallSliding && navDy > 10
                        if readyGround || readyApexDouble || readyWall {
                            input.jumpPressed = true
                            rt.botJumpCooldown = me.isGrounded ? 0.20 : 0.30
                        }
                    }
                case .walk:
                    let moveDir: Double = input.moveX > 0.1 ? 1.0 : (input.moveX < -0.1 ? -1.0 : me.facing)
                    let obstacleAhead = hasSolidObstacleAhead(x: me.x, y: me.y, dir: moveDir)
                    if (obstacleAhead || navDy > 48 || (me.isWallSliding && navDy > 0)) && rt.botJumpCooldown <= 0 && ceilingAbove == nil {
                        if me.isGrounded || me.isWallSliding || (me.airJumpsRemaining > 0 && me.vy <= 115 && navDy > 30) {
                            input.jumpPressed = true
                            rt.botJumpCooldown = me.isGrounded ? 0.22 : 0.32
                        }
                    }
                    if navDy < -65 && me.isGrounded && isStandingOnPassThrough(fighter: me) && abs(navDx) < 85 {
                        input.dropPressed = true
                    }
                }
            }
        }

        // --- 5. Tactical Combat: Barricade Breaching, Dodges, Punishes & Golden Weapon Usage ---
        let personality = (tick &+ UInt64(me.slotIndex * 37)) % 10
        let targetDangerous = target.goldWeaponTimer > 0 || target.chargeProgress >= 0.45

        // Punish an opponent stuck in recovery after a whiffed swing!
        let allowSmartDodge = rules.botDifficulty != .chill
        if allowSmartDodge && target.swingPhase == .recovery && dist > 72 && dist < 240 && abs(dy) < 52 && me.dashCooldown <= 0 {
            input.dashPressed = true
            input.moveX = dx > 0 ? 1.0 : -1.0
        }
        // Smart dodge against incoming enemy windup/charge (especially against Golden Weapons!)
        else if allowSmartDodge && (target.swingPhase == .windup || target.swingPhase == .charging) && dist < target.effectiveHammerReach + 24 && abs(dy) < 58 {
            let dodgeThreshold: UInt64 = rules.botDifficulty == .pro ? 7 : 4
            if (targetDangerous || personality < dodgeThreshold) && me.dashCooldown <= 0 {
                input.dashPressed = true
                input.moveX = dx > 0 ? -1.0 : 1.0
            } else if personality < 7 && me.isGrounded && ceilingAbove == nil && rt.botJumpCooldown <= 0 {
                input.jumpPressed = true
                rt.botJumpCooldown = 0.28
            }
        }
        // Sprint-dash to cover ground on huge 2240px maps when running along open stretches
        else if abs(input.moveX) > 0.5 && me.isGrounded && me.dashCooldown <= 0 && rt.botThinkTimer <= 0 && rt.botEscapeTimer <= 0 && dist > 150 {
            let moveDir = input.moveX > 0 ? 1.0 : -1.0
            if !hasSolidObstacleAhead(x: me.x, y: me.y, dir: moveDir) {
                input.dashPressed = true
                rt.botThinkTimer = 0.95 + Double(me.slotIndex % 4) * 0.14
            }
        }

        // Weapon Swing & Charge Execution
        if me.swingPhase == .charging {
            let aim = rt.botAimOverride ?? atan2(dy, dx)
            if rt.chargeHoldTime < rt.botChargeTarget && (dist < me.effectiveHammerReach + 42 || blockingBarricade != nil) {
                input.swingPressed = true
                input.aimAngle = aim
            } else {
                input.swingPressed = false // Unleash!
                input.aimAngle = aim
                rt.botAimOverride = nil
            }
        } else if let bar = blockingBarricade, me.swingCooldown <= 0 {
            let barAim = atan2(bar.rect.midY - me.y, bar.rect.midX - me.x)
            input.swingPressed = true
            input.aimAngle = barAim
            rt.botAimOverride = barAim
            rt.botChargeTarget = 0.04
        } else if !me.isGrounded && abs(dx) < 62 && dy < -58 && dy > -260 && me.swingCooldown <= 0 {
            // Aerial Ground-Pound ambush onto an enemy below!
            input.swingPressed = true
            input.aimAngle = -.pi * 0.5
            rt.botAimOverride = -.pi * 0.5
            rt.botChargeTarget = 0.02
        } else if dist <= me.effectiveHammerReach + 12 && me.swingCooldown <= 0 && rt.botSwingDelay <= 0 {
            let aim = atan2(dy, dx)
            input.swingPressed = true
            input.aimAngle = aim
            rt.botAimOverride = aim
            let shouldHeavy = (me.goldWeaponTimer <= 0) && ((target.swingPhase == .recovery && dist > 62) || personality == 0 || (rules.botDifficulty == .pro && personality < 3))
            rt.botChargeTarget = shouldHeavy ? 0.40 : 0.03
            let baseDelay: Double = {
                switch rules.botDifficulty {
                case .chill: return 0.34
                case .smart: return 0.025
                case .pro: return 0.0
                }
            }()
            rt.botSwingDelay = baseDelay + Double((me.slotIndex + Int(tick % 3)) % 3) * (rules.botDifficulty == .chill ? 0.08 : 0.02)
        }

        // Bots unleash their Regional Ultimate when Rage hits 100% and a rival is in effective range!
        if me.rage >= 100.0 && dist <= 230 && abs(dy) <= 120 && rules.botDifficulty != .chill {
            input.ultimatePressed = true
        }

        runtime[me.id] = rt
        return input
    }

    private func findBlockingCeiling(x: Double, y: Double) -> SolidBlock? {
        // Only treat low immediate ceilings (<92px above fighter center) as blocking vertical takeoff;
        // 192px-spaced upper solid tiers leave plenty of clearance for jumping onto mid-steps or through side gaps!
        map.solids.first { solid in
            solid.kind != .border &&
            solid.rect.minX - 2 <= x && solid.rect.maxX + 2 >= x &&
            solid.rect.minY > y && solid.rect.minY < y + 92
        }
    }

    private func hasSolidObstacleAhead(x: Double, y: Double, dir: Double) -> Bool {
        let probe = Rect2D(
            x: dir > 0 ? (x + GameConstants.playerWidth * 0.5 + 2) : (x - GameConstants.playerWidth * 0.5 - 24),
            y: y - GameConstants.playerHeight * 0.35,
            w: 22,
            h: GameConstants.playerHeight * 0.65
        )
        for solid in map.solids where solid.kind != .border && solid.kind != .floor {
            if probe.intersects(solid.rect) {
                return true
            }
        }
        return false
    }

    private func hasSolidWallBetween(ax: Double, ay: Double, bx: Double, by: Double) -> Bool {
        let minX = min(ax, bx)
        let maxX = max(ax, bx)
        let minY = min(ay, by) - 10
        let maxY = max(ay, by) + 10
        let span = Rect2D(x: minX, y: minY, w: max(1, maxX - minX), h: max(1, maxY - minY))
        return map.solids.contains { solid in
            solid.kind != .border && solid.kind != .floor && solid.rect.h >= 34 && solid.rect.intersects(span)
        }
    }

    // MARK: - Helpers

    private func emit(
        _ kind: CombatEventKind,
        x: Double,
        y: Double,
        actorId: String? = nil,
        targetId: String? = nil,
        remainingHP: Int? = nil,
        detail: String? = nil
    ) {
        eventQueue.append(
            CombatEvent(
                id: nextEventId,
                kind: kind,
                x: x,
                y: y,
                actorId: actorId,
                targetId: targetId,
                remainingHP: remainingHP,
                detail: detail
            )
        )
        nextEventId += 1
    }

    private func normalizeAngle(_ angle: Double) -> Double {
        guard angle.isFinite else { return 0 }
        let twoPi = 2.0 * Double.pi
        var a = angle.truncatingRemainder(dividingBy: twoPi)
        if a > .pi { a -= twoPi }
        if a < -.pi { a += twoPi }
        return a
    }
}

/// Deterministic SplitMix64 PRNG for reproducible physics, pickup spawns, and unit tests.
private struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Platformer A* Navigation Graph (Multi-Level Shortest-Path Routing)

private enum NavEdgeKind: Sendable {
    case walk
    case jump
    case jumpPad
    case dropThrough
    case dropOff
}

private struct NavNode: Sendable {
    let id: Int
    let x: Double
    let y: Double // surface topY where fighter feet stand
    let isOneWay: Bool
    let isJumpPad: Bool
}

private struct NavEdge: Sendable {
    let to: Int
    let cost: Double
    let kind: NavEdgeKind
    let key: Int
}

private struct NavPathStep: Sendable {
    let fromNodeId: Int
    let nodeId: Int
    let edgeKind: NavEdgeKind
    let edgeKey: Int
}

private struct ArenaNavGraph: Sendable {
    let nodes: [NavNode]
    let adjacency: [[NavEdge]]
    let solidsNoBorder: [SolidBlock]

    init(map: ArenaMap) {
        var builtNodes: [NavNode] = []

        // 1. Sample walkable nodes across solid floors & platforms (every ~155px)
        for solid in map.solids where solid.kind != .border && solid.kind != .chokePillar && solid.kind != .chokeBeam && solid.rect.w >= 60 {
            let r = solid.rect
            let minX = max(56.0, r.minX + 32.0)
            let maxX = min(map.width - 56.0, r.maxX - 32.0)
            guard maxX >= minX else { continue }
            let count = max(1, Int(ceil((maxX - minX) / 155.0)) + 1)
            for k in 0..<count {
                let t = count == 1 ? 0.5 : Double(k) / Double(count - 1)
                let nx = minX + (maxX - minX) * t
                let ny = r.maxY
                // Skip if a solid block sits right on top of this spot
                let bodyBox = Rect2D(x: nx - 14, y: ny + 4, w: 28, h: 40)
                if map.solids.contains(where: { $0.rect.intersects(bodyBox) }) { continue }
                builtNodes.append(NavNode(id: builtNodes.count, x: nx, y: ny, isOneWay: false, isJumpPad: false))
            }
        }

        // 2. Sample walkable nodes on every one-way grate
        for plat in map.oneWayPlatforms where plat.rect.w >= 50 {
            let r = plat.rect
            let minX = max(56.0, r.minX + 26.0)
            let maxX = min(map.width - 56.0, r.maxX - 26.0)
            guard maxX >= minX else { continue }
            let count = max(1, Int(ceil((maxX - minX) / 155.0)) + 1)
            for k in 0..<count {
                let t = count == 1 ? 0.5 : Double(k) / Double(count - 1)
                let nx = minX + (maxX - minX) * t
                builtNodes.append(NavNode(id: builtNodes.count, x: nx, y: r.maxY, isOneWay: true, isJumpPad: false))
            }
        }

        // 3. Add a dedicated node at every Jump Pad center
        for pad in map.jumpPads {
            builtNodes.append(NavNode(id: builtNodes.count, x: pad.rect.midX, y: pad.rect.minY, isOneWay: false, isJumpPad: true))
        }

        // 4. Build directed platformer traversal edges
        var adj: [[NavEdge]] = Array(repeating: [], count: builtNodes.count)
        let solidsNoBorder = map.solids.filter { $0.kind != .border }

        func hasWallBetween(_ a: NavNode, _ b: NavNode) -> Bool {
            let lx = min(a.x, b.x) + 6
            let rx = max(a.x, b.x) - 6
            guard rx > lx else { return false }
            let midY = max(a.y, b.y) + 14
            let probe = Rect2D(x: lx, y: midY, w: rx - lx, h: 24)
            return solidsNoBorder.contains { $0.kind != .floor && $0.rect.h >= 34 && $0.rect.intersects(probe) }
        }

        func hasSolidCeilingAbove(_ x: Double, fromY: Double, toY: Double) -> Bool {
            guard toY > fromY + 10 else { return false }
            let probe = Rect2D(x: x - 16, y: fromY + 34, w: 32, h: (toY - fromY) - 18)
            return solidsNoBorder.contains { $0.rect.intersects(probe) }
        }

        for i in 0..<builtNodes.count {
            let a = builtNodes[i]

            for j in 0..<builtNodes.count where i != j {
                let b = builtNodes[j]
                let dx = b.x - a.x
                let adx = abs(dx)
                let dy = b.y - a.y
                let dist = hypot(dx, dy)
                let key = i * 10000 + j

                // A. Horizontal Walk on same tier
                if abs(dy) <= 18 && adx <= 210 {
                    if !hasWallBetween(a, b) {
                        adj[i].append(NavEdge(to: j, cost: dist, kind: .walk, key: key))
                        continue
                    }
                }

                // B. Jump Pad high launch (only if vertical launch shaft at a.x is clear of solids up to b.y!)
                if a.isJumpPad && dy > 70 && dy <= 470 && adx <= 320 {
                    if !hasSolidCeilingAbove(a.x, fromY: a.y, toY: b.y + 12) {
                        adj[i].append(NavEdge(to: j, cost: dist * 0.72, kind: .jumpPad, key: key))
                    }
                    continue
                }

                // C. Drop straight through a one-way grate
                if a.isOneWay && dy < -50 && dy >= -280 && adx <= 120 {
                    adj[i].append(NavEdge(to: j, cost: dist * 0.90, kind: .dropThrough, key: key))
                    continue
                }

                // D. Drop off a ledge to a lower platform
                if dy < -40 && dy >= -300 && adx <= 230 && adx >= 20 {
                    if !hasWallBetween(a, b) {
                        adj[i].append(NavEdge(to: j, cost: dist * 0.95, kind: .dropOff, key: key))
                        continue
                    }
                }

                // E. Single or Double Jump up / across gap:
                // Never jump straight up into a solid underside! Takeoff x must be clear up to b.y + 24.
                if dy >= -35 && dy <= 212 && adx <= 245 {
                    let takeoffClear = !hasSolidCeilingAbove(a.x, fromY: a.y, toY: max(a.y + 85, b.y + 24))
                    let midX = (a.x + b.x) * 0.5
                    let midClear = !hasSolidCeilingAbove(midX, fromY: a.y + 20, toY: b.y - 4)
                    // Also cannot jump straight up into an overhead solid ceiling from directly underneath it (low floor mounds <= 72px are fine!)
                    let solidUndersideBlocked = (!b.isOneWay && dy > 76 && adx < 55)
                    if takeoffClear && midClear && !solidUndersideBlocked {
                        adj[i].append(NavEdge(to: j, cost: dist * 1.15 + max(0, dy) * 0.22, kind: .jump, key: key))
                    }
                }
            }
        }

        self.nodes = builtNodes
        self.adjacency = adj
        self.solidsNoBorder = solidsNoBorder
    }

    func nearestNode(x: Double, y: Double) -> Int? {
        var bestIdx: Int?
        var bestScore = Double.greatestFiniteMagnitude
        for node in nodes {
            // Weight vertical difference higher so we strongly prefer a node on our current floor,
            // and heavily penalize nodes separated from (x, y) by a solid floor/ceiling!
            var score = abs(node.x - x) + abs(node.y - y) * 2.2
            let loY = min(y, node.y) + 8
            let hiY = max(y, node.y) - 4
            if hiY > loY + 6 {
                let probe = Rect2D(x: min(x, node.x) - 4, y: loY, w: max(8, abs(node.x - x) + 8), h: hiY - loY)
                if solidsNoBorder.contains(where: { $0.rect.intersects(probe) }) {
                    score += 1200.0
                }
            }
            if score < bestScore {
                bestScore = score
                bestIdx = node.id
            }
        }
        return bestIdx
    }

    func findPath(fromX: Double, fromY: Double, toX: Double, toY: Double, blockedEdgeKeys: Set<Int>) -> [NavPathStep] {
        guard let start = nearestNode(x: fromX, y: fromY),
              let goal = nearestNode(x: toX, y: toY)
        else {
            return []
        }
        if start == goal {
            return [NavPathStep(fromNodeId: start, nodeId: goal, edgeKind: .walk, edgeKey: -1)]
        }

        let n = nodes.count
        var gScore = Array(repeating: Double.greatestFiniteMagnitude, count: n)
        var fScore = Array(repeating: Double.greatestFiniteMagnitude, count: n)
        var cameFrom = Array(repeating: -1, count: n)
        var edgeKindUsed = Array(repeating: NavEdgeKind.walk, count: n)
        var edgeKeyUsed = Array(repeating: -1, count: n)
        var closed = Array(repeating: false, count: n)

        let goalNode = nodes[goal]
        gScore[start] = 0
        fScore[start] = hypot(goalNode.x - nodes[start].x, goalNode.y - nodes[start].y)

        var open: [Int] = [start]
        var expansions = 0

        while !open.isEmpty && expansions < 480 {
            expansions += 1
            var bestPos = 0
            var bestF = fScore[open[0]]
            for idx in 1..<open.count {
                let f = fScore[open[idx]]
                if f < bestF {
                    bestF = f
                    bestPos = idx
                }
            }
            let current = open.remove(at: bestPos)
            if current == goal { break }
            if closed[current] { continue }
            closed[current] = true

            for edge in adjacency[current] {
                if closed[edge.to] { continue }
                let penalty = blockedEdgeKeys.contains(edge.key) ? 900.0 : 0.0
                let tentativeG = gScore[current] + edge.cost + penalty
                if tentativeG < gScore[edge.to] {
                    cameFrom[edge.to] = current
                    edgeKindUsed[edge.to] = edge.kind
                    edgeKeyUsed[edge.to] = edge.key
                    gScore[edge.to] = tentativeG
                    let nextNode = nodes[edge.to]
                    fScore[edge.to] = tentativeG + hypot(goalNode.x - nextNode.x, goalNode.y - nextNode.y)
                    if !open.contains(edge.to) {
                        open.append(edge.to)
                    }
                }
            }
        }

        guard cameFrom[goal] != -1 else {
            return []
        }
        var steps: [NavPathStep] = []
        var cur = goal
        while cur != start && cur != -1 {
            let prev = cameFrom[cur]
            steps.append(NavPathStep(fromNodeId: prev, nodeId: cur, edgeKind: edgeKindUsed[cur], edgeKey: edgeKeyUsed[cur]))
            cur = prev
        }
        steps.reverse()
        return steps
    }
}
