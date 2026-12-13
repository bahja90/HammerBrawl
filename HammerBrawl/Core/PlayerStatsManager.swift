import Foundation

public struct PlayerBadge: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let icon: String
    public let accentHex: String
    public let unlocked: Bool
    public let progressText: String
}

public struct HeroMasteryUpdate: Equatable, Sendable {
    public let hero: FighterStyle
    public let gainedXP: Int
    public let totalXP: Int
    public let tier: MasteryTier
    public let leveledUp: Bool
}

public struct ArenaTitleItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let requirement: String
    public let accentHex: String
    public let unlocked: Bool
}

public struct DailyQuestItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let icon: String
    public let current: Int
    public let target: Int
    public let xpReward: Int
    public var isCompleted: Bool { current >= target }
}

public struct PlayerStats: Codable, Equatable, Sendable {
    public var totalMatches: Int = 0
    public var totalWins: Int = 0
    public var currentWinStreak: Int = 0
    public var bestWinStreak: Int = 0
    public var totalKOs: Int = 0
    public var elementalKOs: Int = 0
    public var crownWins: Int = 0
    public var arcadeClears: Int = 0
    public var totalParries: Int = 0
    public var totalUltimates: Int = 0
    public var tournamentWins: Int = 0
    public var dailyChallengesWon: Int = 0
    public var highestWave: Int = 0
    public var highestCombo: Int = 0
    public var equippedTitle: String = "Brawler"
    public var selectedVariantByHero: [String: String] = [:]
    public var questDayStamp: Int = 0
    public var questKOsToday: Int = 0
    public var questParriesToday: Int = 0
    public var questUltimatesToday: Int = 0
    public var claimedQuestIdsToday: [String] = []
    public var heroPlayCounts: [String: Int] = [:]
    public var heroWins: [String: Int] = [:]
    public var heroKOs: [String: Int] = [:]
    public var heroXP: [String: Int] = [:]

    public var winRatePercent: Int {
        guard totalMatches > 0 else { return 0 }
        return Int((Double(totalWins) / Double(totalMatches) * 100.0).rounded())
    }

    public var favoriteHero: FighterStyle? {
        guard let best = heroPlayCounts.max(by: { $0.value < $1.value })?.key else { return nil }
        return FighterStyle(rawValue: best)
    }

    public func masteryXP(for style: FighterStyle) -> Int {
        heroXP[style.rawValue] ?? 0
    }

    public func masteryTier(for style: FighterStyle) -> MasteryTier {
        MasteryTier.forXP(masteryXP(for: style))
    }

    public func nextTierProgress(for style: FighterStyle) -> Double {
        let xp = masteryXP(for: style)
        let tier = masteryTier(for: style)
        switch tier {
        case .bronze:
            return min(1.0, Double(xp) / Double(MasteryTier.silver.xpThreshold))
        case .silver:
            let span = Double(MasteryTier.gold.xpThreshold - MasteryTier.silver.xpThreshold)
            return min(1.0, Double(xp - MasteryTier.silver.xpThreshold) / span)
        case .gold:
            let span = Double(MasteryTier.sultanCrown.xpThreshold - MasteryTier.gold.xpThreshold)
            return min(1.0, Double(xp - MasteryTier.gold.xpThreshold) / span)
        case .sultanCrown:
            return 1.0
        }
    }

    public func merged(with remote: PlayerStats) -> PlayerStats {
        var out = self
        out.totalMatches = max(totalMatches, remote.totalMatches)
        out.totalWins = max(totalWins, remote.totalWins)
        out.currentWinStreak = max(currentWinStreak, remote.currentWinStreak)
        out.bestWinStreak = max(bestWinStreak, remote.bestWinStreak)
        out.totalKOs = max(totalKOs, remote.totalKOs)
        out.elementalKOs = max(elementalKOs, remote.elementalKOs)
        out.crownWins = max(crownWins, remote.crownWins)
        out.arcadeClears = max(arcadeClears, remote.arcadeClears)
        out.totalParries = max(totalParries, remote.totalParries)
        out.totalUltimates = max(totalUltimates, remote.totalUltimates)
        out.tournamentWins = max(tournamentWins, remote.tournamentWins)
        out.dailyChallengesWon = max(dailyChallengesWon, remote.dailyChallengesWon)
        out.highestWave = max(highestWave, remote.highestWave)
        out.highestCombo = max(highestCombo, remote.highestCombo)
        for (k, v) in remote.heroPlayCounts { out.heroPlayCounts[k] = max(out.heroPlayCounts[k] ?? 0, v) }
        for (k, v) in remote.heroWins { out.heroWins[k] = max(out.heroWins[k] ?? 0, v) }
        for (k, v) in remote.heroKOs { out.heroKOs[k] = max(out.heroKOs[k] ?? 0, v) }
        for (k, v) in remote.heroXP { out.heroXP[k] = max(out.heroXP[k] ?? 0, v) }
        return out
    }
}

/// Local + Free Apple iCloud (`NSUbiquitousKeyValueStore`) progression, Hero Mastery XP,
/// Rotating Quests, Equippable Arena Titles & Outfit Color Variant manager!
@MainActor
public final class PlayerStatsManager: ObservableObject {
    public static let shared = PlayerStatsManager()

    @Published public private(set) var stats: PlayerStats
    @Published public var lastMasteryUpdate: HeroMasteryUpdate? = nil
    @Published public private(set) var iCloudSynced: Bool = false

    private let storageKey = "com.hammerbrawl.playerStats.v2"
    private let legacyStorageKey = "com.hammerbrawl.playerStats.v1"
    private let widgetSnapshotKey = "com.hammerbrawl.widgetSnapshot.v1"
    private var cloudObserver: NSObjectProtocol?

    private init() {
        var loaded = PlayerStats()
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(PlayerStats.self, from: data)
        {
            loaded = decoded
        } else if let legacyData = UserDefaults.standard.data(forKey: legacyStorageKey),
                  let legacyDecoded = try? JSONDecoder().decode(PlayerStats.self, from: legacyData)
        {
            loaded = legacyDecoded
        }
        self.stats = loaded
        refreshDailyQuestStampIfNeeded()
        setupICloudSync()
        writeWidgetSnapshot()
    }

    private func setupICloudSync() {
        let store = NSUbiquitousKeyValueStore.default
        if let cloudData = store.data(forKey: storageKey),
           let remote = try? JSONDecoder().decode(PlayerStats.self, from: cloudData)
        {
            stats = stats.merged(with: remote)
            iCloudSynced = true
        }
        cloudObserver = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let cloudData = NSUbiquitousKeyValueStore.default.data(forKey: self.storageKey),
                   let remote = try? JSONDecoder().decode(PlayerStats.self, from: cloudData)
                {
                    self.stats = self.stats.merged(with: remote)
                    self.iCloudSynced = true
                    self.saveLocalOnly()
                }
            }
        }
        store.synchronize()
    }

    private func currentDayStamp(date: Date = Date()) -> Int {
        let cal = Calendar(identifier: .gregorian)
        let y = cal.component(.year, from: date)
        let d = cal.ordinality(of: .day, in: .year, for: date) ?? 1
        return y * 1000 + d
    }

    private func refreshDailyQuestStampIfNeeded() {
        let today = currentDayStamp()
        if stats.questDayStamp != today {
            stats.questDayStamp = today
            stats.questKOsToday = 0
            stats.questParriesToday = 0
            stats.questUltimatesToday = 0
            stats.claimedQuestIdsToday = []
            save()
        }
    }

    public var dailyQuests: [DailyQuestItem] {
        [
            DailyQuestItem(
                id: "q-kos",
                title: "Score 5 Knockouts",
                icon: "flame.fill",
                current: min(5, stats.questKOsToday),
                target: 5,
                xpReward: 60
            ),
            DailyQuestItem(
                id: "q-parry",
                title: "Land 2 Perfect Dash-Parries",
                icon: "shield.lefthalf.filled",
                current: min(2, stats.questParriesToday),
                target: 2,
                xpReward: 75
            ),
            DailyQuestItem(
                id: "q-ult",
                title: "Cast 2 Regional Ultimates",
                icon: "sparkles",
                current: min(2, stats.questUltimatesToday),
                target: 2,
                xpReward: 65
            ),
        ]
    }

    public var availableTitles: [ArenaTitleItem] {
        [
            ArenaTitleItem(id: "brawler", title: "Brawler", requirement: "Starter Title", accentHex: "#CBD5E1", unlocked: true),
            ArenaTitleItem(id: "falcon", title: "Falcon Legend", requirement: "Win 3 matches", accentHex: "#FFD166", unlocked: stats.totalWins >= 3),
            ArenaTitleItem(id: "parry", title: "Parry Master", requirement: "Land 5 Perfect Parries", accentHex: "#38BDF8", unlocked: stats.totalParries >= 5),
            ArenaTitleItem(id: "storm", title: "Storm Breaker", requirement: "Reach a 3x Combo", accentHex: "#FF4D29", unlocked: stats.highestCombo >= 3),
            ArenaTitleItem(id: "wave", title: "Wave Conqueror", requirement: "Clear Wave 3 in Survival", accentHex: "#10B981", unlocked: stats.highestWave >= 3),
            ArenaTitleItem(id: "sultan", title: "Arena Sultan", requirement: "Win a Tournament or Arcade", accentHex: "#F59E0B", unlocked: stats.tournamentWins >= 1 || stats.arcadeClears >= 1),
        ]
    }

    public func equipTitle(_ title: String) {
        guard availableTitles.contains(where: { $0.title == title && $0.unlocked }) else { return }
        stats.equippedTitle = title
        save()
    }

    public func outfitVariant(for style: FighterStyle) -> OutfitColorVariant {
        let raw = stats.selectedVariantByHero[style.rawValue] ?? OutfitColorVariant.classic.rawValue
        let chosen = OutfitColorVariant(rawValue: raw) ?? .classic
        return masteryTier(for: style) >= chosen.requiredTier ? chosen : .classic
    }

    public func selectOutfitVariant(_ variant: OutfitColorVariant, for style: FighterStyle) {
        guard masteryTier(for: style) >= variant.requiredTier else { return }
        stats.selectedVariantByHero[style.rawValue] = variant.rawValue
        save()
    }

    public func masteryTier(for style: FighterStyle) -> MasteryTier {
        stats.masteryTier(for: style)
    }

    public func masteryXP(for style: FighterStyle) -> Int {
        stats.masteryXP(for: style)
    }

    public func nextTierProgress(for style: FighterStyle) -> Double {
        stats.nextTierProgress(for: style)
    }

    public func heroWins(for style: FighterStyle) -> Int {
        stats.heroWins[style.rawValue] ?? 0
    }

    public func heroKOs(for style: FighterStyle) -> Int {
        stats.heroKOs[style.rawValue] ?? 0
    }

    public var badges: [PlayerBadge] {
        [
            PlayerBadge(
                id: "hammerbrawl.firstwin",
                title: "First Blood",
                subtitle: "Win your first arena match",
                icon: "trophy.fill",
                accentHex: "#FFD166",
                unlocked: stats.totalWins >= 1,
                progressText: "\(min(stats.totalWins, 1))/1"
            ),
            PlayerBadge(
                id: "hammerbrawl.streak5",
                title: "Unstoppable",
                subtitle: "Reach a 5-match win streak",
                icon: "flame.fill",
                accentHex: "#FF4D29",
                unlocked: stats.bestWinStreak >= 5,
                progressText: "\(min(stats.bestWinStreak, 5))/5"
            ),
            PlayerBadge(
                id: "hammerbrawl.elemental15",
                title: "Elemental Master",
                subtitle: "Score 15 KOs with Elemental Weapons",
                icon: "bolt.fill",
                accentHex: "#00F5FF",
                unlocked: stats.elementalKOs >= 15,
                progressText: "\(min(stats.elementalKOs, 15))/15"
            ),
            PlayerBadge(
                id: "hammerbrawl.crownking",
                title: "Crown Sovereign",
                subtitle: "Win 3 King of the Crown matches",
                icon: "crown.fill",
                accentHex: "#F59E0B",
                unlocked: stats.crownWins >= 3,
                progressText: "\(min(stats.crownWins, 3))/3"
            ),
            PlayerBadge(
                id: "hammerbrawl.arcadechampion",
                title: "Ladder Legend",
                subtitle: "Conquer all 5 stages of Arcade Ladder",
                icon: "star.circle.fill",
                accentHex: "#A855F7",
                unlocked: stats.arcadeClears >= 1,
                progressText: "\(min(stats.arcadeClears, 1))/1"
            ),
            PlayerBadge(
                id: "hammerbrawl.parry10",
                title: "Counter Master",
                subtitle: "Land 10 Perfect Dash-Parries",
                icon: "shield.lefthalf.filled",
                accentHex: "#38BDF8",
                unlocked: stats.totalParries >= 10,
                progressText: "\(min(stats.totalParries, 10))/10"
            ),
            PlayerBadge(
                id: "hammerbrawl.wave5",
                title: "Siege Survivor",
                subtitle: "Reach Wave 5 in Wave Survival",
                icon: "shield.checkered",
                accentHex: "#10B981",
                unlocked: stats.highestWave >= 5,
                progressText: "\(min(stats.highestWave, 5))/5"
            ),
            PlayerBadge(
                id: "hammerbrawl.tourney1",
                title: "Bracket Champion",
                subtitle: "Win a Tournament Bracket",
                icon: "rosette",
                accentHex: "#FFD166",
                unlocked: stats.tournamentWins >= 1,
                progressText: "\(min(stats.tournamentWins, 1))/1"
            ),
        ]
    }

    private func awardCompletedQuests(for hero: FighterStyle?) {
        guard let hero else { return }
        for q in dailyQuests where q.isCompleted && !stats.claimedQuestIdsToday.contains(q.id) {
            stats.claimedQuestIdsToday.append(q.id)
            stats.heroXP[hero.rawValue, default: 0] += q.xpReward
        }
    }

    public func recordKO(wasElemental: Bool, hero: FighterStyle? = nil) {
        refreshDailyQuestStampIfNeeded()
        stats.totalKOs += 1
        stats.questKOsToday += 1
        if wasElemental {
            stats.elementalKOs += 1
        }
        if let hero {
            stats.heroKOs[hero.rawValue, default: 0] += 1
            stats.heroXP[hero.rawValue, default: 0] += 10
        }
        awardCompletedQuests(for: hero)
        save()
    }

    public func recordParry(hero: FighterStyle? = nil) {
        refreshDailyQuestStampIfNeeded()
        stats.totalParries += 1
        stats.questParriesToday += 1
        if let hero {
            stats.heroXP[hero.rawValue, default: 0] += 8
        }
        awardCompletedQuests(for: hero)
        save()
    }

    public func recordUltimateCast(hero: FighterStyle? = nil) {
        refreshDailyQuestStampIfNeeded()
        stats.totalUltimates += 1
        stats.questUltimatesToday += 1
        if let hero {
            stats.heroXP[hero.rawValue, default: 0] += 6
        }
        awardCompletedQuests(for: hero)
        save()
    }

    public func recordCombo(_ count: Int) {
        if count > stats.highestCombo {
            stats.highestCombo = count
            save()
        }
    }

    public func recordWaveReached(_ wave: Int, hero: FighterStyle) {
        if wave > stats.highestWave {
            stats.highestWave = wave
        }
        stats.heroXP[hero.rawValue, default: 0] += 20
        save()
    }

    public func recordTournamentWin(hero: FighterStyle) {
        stats.tournamentWins += 1
        let oldTier = masteryTier(for: hero)
        stats.heroXP[hero.rawValue, default: 0] += 90
        let newTier = masteryTier(for: hero)
        lastMasteryUpdate = HeroMasteryUpdate(
            hero: hero,
            gainedXP: 90,
            totalXP: masteryXP(for: hero),
            tier: newTier,
            leveledUp: newTier > oldTier
        )
        save()
    }

    @discardableResult
    public func recordRoundFinish(
        won: Bool,
        hero: FighterStyle,
        mode: ArenaGameMode,
        completedArcadeLadder: Bool,
        isDailyChallenge: Bool = false
    ) -> HeroMasteryUpdate {
        refreshDailyQuestStampIfNeeded()
        let oldTier = masteryTier(for: hero)
        var xpGain = 25
        stats.totalMatches += 1
        stats.heroPlayCounts[hero.rawValue, default: 0] += 1
        if won {
            xpGain += 45
            stats.totalWins += 1
            stats.heroWins[hero.rawValue, default: 0] += 1
            stats.currentWinStreak += 1
            stats.bestWinStreak = max(stats.bestWinStreak, stats.currentWinStreak)
            if mode == .kingOfTheCrown {
                stats.crownWins += 1
            }
            if completedArcadeLadder {
                stats.arcadeClears += 1
                xpGain += 40
            }
            if isDailyChallenge {
                stats.dailyChallengesWon += 1
                xpGain += 35
            }
        } else {
            stats.currentWinStreak = 0
        }
        stats.heroXP[hero.rawValue, default: 0] += xpGain
        let newTier = masteryTier(for: hero)
        let update = HeroMasteryUpdate(
            hero: hero,
            gainedXP: xpGain,
            totalXP: masteryXP(for: hero),
            tier: newTier,
            leveledUp: newTier > oldTier
        )
        lastMasteryUpdate = update
        save()
        return update
    }

    private func saveLocalOnly() {
        if let data = try? JSONEncoder().encode(stats) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        writeWidgetSnapshot()
    }

    private func save() {
        saveLocalOnly()
        if let data = try? JSONEncoder().encode(stats) {
            let store = NSUbiquitousKeyValueStore.default
            store.set(data, forKey: storageKey)
            store.synchronize()
            iCloudSynced = true
        }
    }

    private func writeWidgetSnapshot() {
        let daily = DailyChallengeSpec.today()
        let payload: [String: String] = [
            "dailyTitle": daily.title,
            "dailySub": daily.subtitle,
            "streak": "\(stats.currentWinStreak)",
            "wins": "\(stats.totalWins)",
            "title": stats.equippedTitle,
        ]
        UserDefaults.standard.set(payload, forKey: widgetSnapshotKey)
    }
}
