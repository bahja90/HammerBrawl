import Foundation

public enum MatchPhase: String, Sendable, Codable, Equatable {
    case lobby
    case countdown
    case playing
    case roundOver
}

public enum SwingPhase: String, Sendable, Codable, Equatable {
    case idle
    case charging
    case windup
    case active
    case recovery
}

public enum FighterStyle: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    // Gulf & Arabian Peninsula
    case saudi
    case emirati
    case kuwaiti
    case qatari
    case bahraini
    case omani
    case yemeni
    // Levant & Mesopotamia
    case syrian
    case jordanian
    case palestinian
    case lebanese
    case iraqi
    // Nile Valley
    case egyptian
    case sudanese
    // Maghreb / North Africa
    case moroccan
    case algerian
    case tunisian
    case libyan
    case mauritanian
    // Horn of Africa & Indian Ocean
    case somali
    case djiboutian
    case comorian

    public var id: String { rawValue }

    public var flag: String {
        switch self {
        case .saudi: return "🇸🇦"
        case .emirati: return "🇦🇪"
        case .kuwaiti: return "🇰🇼"
        case .qatari: return "🇶🇦"
        case .bahraini: return "🇧🇭"
        case .omani: return "🇴🇲"
        case .yemeni: return "🇾🇪"
        case .syrian: return "🇸🇾"
        case .jordanian: return "🇯🇴"
        case .palestinian: return "🇵🇸"
        case .lebanese: return "🇱🇧"
        case .iraqi: return "🇮🇶"
        case .egyptian: return "🇪🇬"
        case .sudanese: return "🇸🇩"
        case .moroccan: return "🇲🇦"
        case .algerian: return "🇩🇿"
        case .tunisian: return "🇹🇳"
        case .libyan: return "🇱🇾"
        case .mauritanian: return "🇲🇷"
        case .somali: return "🇸🇴"
        case .djiboutian: return "🇩🇯"
        case .comorian: return "🇰🇲"
        }
    }

    public var displayName: String {
        switch self {
        case .saudi: return "Saudi"
        case .emirati: return "Emirati"
        case .kuwaiti: return "Kuwaiti"
        case .qatari: return "Qatari"
        case .bahraini: return "Bahraini"
        case .omani: return "Omani"
        case .yemeni: return "Yemeni"
        case .syrian: return "Syrian"
        case .jordanian: return "Jordanian"
        case .palestinian: return "Palestinian"
        case .lebanese: return "Lebanese"
        case .iraqi: return "Iraqi"
        case .egyptian: return "Egyptian"
        case .sudanese: return "Sudanese"
        case .moroccan: return "Moroccan"
        case .algerian: return "Algerian"
        case .tunisian: return "Tunisian"
        case .libyan: return "Libyan"
        case .mauritanian: return "Mauritanian"
        case .somali: return "Somali"
        case .djiboutian: return "Djiboutian"
        case .comorian: return "Comorian"
        }
    }

    public var defaultBotName: String {
        switch self {
        case .saudi: return "Fahad"
        case .emirati: return "Zayed"
        case .kuwaiti: return "Jaber"
        case .qatari: return "Tamim"
        case .bahraini: return "Salman"
        case .omani: return "Haitham"
        case .yemeni: return "Saeed"
        case .syrian: return "Kareem"
        case .jordanian: return "Faisal"
        case .palestinian: return "Bilal"
        case .lebanese: return "Ziad"
        case .iraqi: return "Ali"
        case .egyptian: return "Tarek"
        case .sudanese: return "Othman"
        case .moroccan: return "Youssef"
        case .algerian: return "Karim"
        case .tunisian: return "Sami"
        case .libyan: return "Omar"
        case .mauritanian: return "Mokhtar"
        case .somali: return "Hassan"
        case .djiboutian: return "Ismail"
        case .comorian: return "Nasser"
        }
    }

    public var battleCry: String {
        switch self {
        case .saudi: return "KAFU!"
        case .emirati: return "HAYYAK!"
        case .kuwaiti: return "ABSHIR!"
        case .qatari: return "AZOOZ!"
        case .bahraini: return "HALA!"
        case .omani: return "NA'AM!"
        case .yemeni: return "YA QAWI!"
        case .syrian: return "YA SALAM!"
        case .jordanian: return "NASHMI!"
        case .palestinian: return "SUMUD!"
        case .lebanese: return "YALLA!"
        case .iraqi: return "WAHSH!"
        case .egyptian: return "YALLA!"
        case .sudanese: return "YA ZOOL!"
        case .moroccan: return "SAHA!"
        case .algerian: return "YA KHOYA!"
        case .tunisian: return "BARSHA!"
        case .libyan: return "BAHI!"
        case .mauritanian: return "MARHABA!"
        case .somali: return "WARYAA!"
        case .djiboutian: return "SAHA!"
        case .comorian: return "KARIBU!"
        }
    }

    public var koQuip: String {
        switch self {
        case .saudi: return "ARHAB!"
        case .emirati: return "KAFU!"
        case .kuwaiti: return "TAMAM!"
        case .qatari: return "KAFU!"
        case .bahraini: return "ASH!"
        case .omani: return "SALAAM!"
        case .yemeni: return "ASAD!"
        case .syrian: return "SHAMI!"
        case .jordanian: return "NASHMI!"
        case .palestinian: return "BATAL!"
        case .lebanese: return "BRAVO!"
        case .iraqi: return "BATAL!"
        case .egyptian: return "AYWA!"
        case .sudanese: return "TAMAM!"
        case .moroccan: return "DIMA!"
        case .algerian: return "TAHYA!"
        case .tunisian: return "YASSER!"
        case .libyan: return "TAMAM!"
        case .mauritanian: return "BARAKA!"
        case .somali: return "GEESI!"
        case .djiboutian: return "BATAL!"
        case .comorian: return "SHUJAA!"
        }
    }

    public var portraitAssetName: String {
        let cap = rawValue.prefix(1).uppercased() + rawValue.dropFirst()
        return "Portrait\(cap)"
    }

    public var region: HeroRegion {
        switch self {
        case .saudi, .emirati, .kuwaiti, .qatari, .bahraini, .omani, .yemeni:
            return .gulf
        case .syrian, .jordanian, .palestinian, .lebanese, .iraqi:
            return .levant
        case .egyptian, .sudanese:
            return .nile
        case .moroccan, .algerian, .tunisian, .libyan, .mauritanian:
            return .maghreb
        case .somali, .djiboutian, .comorian:
            return .horn
        }
    }

    public var signatureHammer: SignatureHammerSpec {
        switch self {
        // Gulf & Arabian Peninsula
        case .saudi:
            return SignatureHammerSpec(name: "Royal Bisht Maul", shape: .royalCrescent, headHex: "#1E1916", accentHex: "#D62828", trimHex: "#FFD166", shaftHex: "#5C3A21", arcHex: "#FFD166")
        case .emirati:
            return SignatureHammerSpec(name: "Falcon Pearl Maul", shape: .falconBevel, headHex: "#1B2845", accentHex: "#F8FAFC", trimHex: "#FFD166", shaftHex: "#4A3122", arcHex: "#60A5FA")
        case .kuwaiti:
            return SignatureHammerSpec(name: "Dhow Silver Maul", shape: .royalCrescent, headHex: "#2F3640", accentHex: "#CBD5E1", trimHex: "#E0C068", shaftHex: "#3D2B1F", arcHex: "#E0C068")
        case .qatari:
            return SignatureHammerSpec(name: "Al-Adaam Crescent", shape: .royalCrescent, headHex: "#6D1B35", accentHex: "#F8FAFC", trimHex: "#FFD166", shaftHex: "#4B2218", arcHex: "#F43F5E")
        case .bahraini:
            return SignatureHammerSpec(name: "Pearl Crimson Maul", shape: .royalCrescent, headHex: "#9B1C31", accentHex: "#FFF1F2", trimHex: "#FFD166", shaftHex: "#4E2A1A", arcHex: "#FB7185")
        case .omani:
            return SignatureHammerSpec(name: "Khanjar Silver Maul", shape: .khanjarCrest, headHex: "#7B2433", accentHex: "#E2E8F0", trimHex: "#FFD166", shaftHex: "#5C3A21", arcHex: "#E9C46A")
        case .yemeni:
            return SignatureHammerSpec(name: "Jambiya Bronze Maul", shape: .khanjarCrest, headHex: "#9B1B30", accentHex: "#2B211B", trimHex: "#FFD166", shaftHex: "#4A2E1B", arcHex: "#F59E0B")

        // Levant & Mesopotamia
        case .syrian:
            return SignatureHammerSpec(name: "Damascus Steel Maul", shape: .khanjarCrest, headHex: "#6B1D2F", accentHex: "#CBD5E1", trimHex: "#E9C46A", shaftHex: "#3B2820", arcHex: "#E9C46A")
        case .jordanian:
            return SignatureHammerSpec(name: "Petra Olive Maul", shape: .falconBevel, headHex: "#2B4A34", accentHex: "#D62828", trimHex: "#E9C46A", shaftHex: "#4A3728", arcHex: "#52B788")
        case .palestinian:
            return SignatureHammerSpec(name: "Tatreez Obsidian Maul", shape: .tatreezMonolith, headHex: "#1B1E28", accentHex: "#D62828", trimHex: "#FFD166", shaftHex: "#2B2D42", arcHex: "#EF4444")
        case .lebanese:
            return SignatureHammerSpec(name: "Cedar Indigo Maul", shape: .falconBevel, headHex: "#1D3557", accentHex: "#D62828", trimHex: "#E2E8F0", shaftHex: "#4B3621", arcHex: "#38BDF8")
        case .iraqi:
            return SignatureHammerSpec(name: "Babylon Lapis Maul", shape: .tatreezMonolith, headHex: "#4A3222", accentHex: "#2563EB", trimHex: "#D4A017", shaftHex: "#3B2820", arcHex: "#60A5FA")

        // Nile Valley
        case .egyptian:
            return SignatureHammerSpec(name: "Pharaoh Scarab Maul", shape: .pharaohObelisk, headHex: "#1D4E89", accentHex: "#E63946", trimHex: "#FFD166", shaftHex: "#3B2820", arcHex: "#38BDF8")
        case .sudanese:
            return SignatureHammerSpec(name: "Nubian Ivory Maul", shape: .pharaohObelisk, headHex: "#F8FAFC", accentHex: "#C99A4B", trimHex: "#E6B800", shaftHex: "#8D2B24", arcHex: "#FFD166")

        // Maghreb / North Africa
        case .moroccan:
            return SignatureHammerSpec(name: "Zellige Emerald Maul", shape: .zelligeStar, headHex: "#0F6B5B", accentHex: "#D62828", trimHex: "#FFD166", shaftHex: "#5C3A21", arcHex: "#2EC4B6")
        case .algerian:
            return SignatureHammerSpec(name: "Atlas Burnous Maul", shape: .zelligeStar, headHex: "#1B6B4A", accentHex: "#F8F5EE", trimHex: "#FFD166", shaftHex: "#5C3A21", arcHex: "#34D399")
        case .tunisian:
            return SignatureHammerSpec(name: "Carthage Cobalt Maul", shape: .zelligeStar, headHex: "#1B4965", accentHex: "#C1121F", trimHex: "#E9C46A", shaftHex: "#6F4E37", arcHex: "#38BDF8")
        case .libyan:
            return SignatureHammerSpec(name: "Sahara Farmla Maul", shape: .tatreezMonolith, headHex: "#1B1E28", accentHex: "#A4161A", trimHex: "#FFD166", shaftHex: "#3D2B1F", arcHex: "#F59E0B")
        case .mauritanian:
            return SignatureHammerSpec(name: "Azure Dune Maul", shape: .zelligeStar, headHex: "#0284C7", accentHex: "#E0F2FE", trimHex: "#FFD166", shaftHex: "#4E2A1A", arcHex: "#38BDF8")

        // Horn of Africa & Indian Ocean
        case .somali:
            return SignatureHammerSpec(name: "Horn Teal Maul", shape: .zelligeStar, headHex: "#0F766E", accentHex: "#F59E0B", trimHex: "#E0F2FE", shaftHex: "#4E2A1A", arcHex: "#2DD4BF")
        case .djiboutian:
            return SignatureHammerSpec(name: "Coral Reef Maul", shape: .zelligeStar, headHex: "#1D4ED8", accentHex: "#22C55E", trimHex: "#E0F2FE", shaftHex: "#3B2820", arcHex: "#4ADE80")
        case .comorian:
            return SignatureHammerSpec(name: "Sapphire Crest Maul", shape: .royalCrescent, headHex: "#1E3A8A", accentHex: "#FFD166", trimHex: "#FEF3C7", shaftHex: "#4A3122", arcHex: "#60A5FA")
        }
    }

    public var next: FighterStyle {
        let all = FighterStyle.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }
}

public enum HeroRegion: String, CaseIterable, Sendable, Codable, Equatable {
    case gulf
    case levant
    case nile
    case maghreb
    case horn

    public var ultimateName: String {
        switch self {
        case .gulf: return "FALCON DIVE"
        case .levant: return "DAMASCUS WHIRLWIND"
        case .nile: return "PHARAOH SUNBURST"
        case .maghreb: return "ATLAS SHOCKWAVE"
        case .horn: return "OCEAN SURGE"
        }
    }

    public var ultimateIcon: String {
        switch self {
        case .gulf: return "bird.fill"
        case .levant: return "tornado"
        case .nile: return "sun.max.fill"
        case .maghreb: return "bolt.horizontal.fill"
        case .horn: return "water.waves"
        }
    }

    public var ultimateEmoji: String {
        switch self {
        case .gulf: return "🦅"
        case .levant: return "🌪️"
        case .nile: return "☀️"
        case .maghreb: return "🌋"
        case .horn: return "🌊"
        }
    }

    public var primaryHex: String {
        switch self {
        case .gulf: return "#FFD166"
        case .levant: return "#E2E8F0"
        case .nile: return "#FF9F1C"
        case .maghreb: return "#10B981"
        case .horn: return "#00BBF9"
        }
    }
}

public enum SignatureHammerShape: String, Sendable, Codable, Equatable {
    case royalCrescent
    case falconBevel
    case khanjarCrest
    case tatreezMonolith
    case pharaohObelisk
    case zelligeStar
}

public struct SignatureHammerSpec: Sendable, Equatable {
    public let name: String
    public let shape: SignatureHammerShape
    public let headHex: String
    public let accentHex: String
    public let trimHex: String
    public let shaftHex: String
    public let arcHex: String
}

public enum HammerStyle: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case maul
    case magma
    case rune
    case anvil

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .maul: return "Signature"
        case .magma: return "Ember"
        case .rune: return "Arcane"
        case .anvil: return "Titan"
        }
    }
}

public enum MatchSeriesMode: Int, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case single = 1
    case firstTo3 = 3
    case firstTo5 = 5

    public var id: Int { rawValue }
    public var label: String {
        switch self {
        case .single: return "1 Round"
        case .firstTo3: return "First to 3"
        case .firstTo5: return "First to 5"
        }
    }
}

public enum ArenaGameMode: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case brawl
    case kingOfTheCrown
    case arcadeLadder
    case trainingDojo
    case waveSurvival

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .brawl: return "Brawl"
        case .kingOfTheCrown: return "Crown"
        case .arcadeLadder: return "Arcade"
        case .trainingDojo: return "Dojo"
        case .waveSurvival: return "Waves"
        }
    }

    public var iconName: String {
        switch self {
        case .brawl: return "hammer.fill"
        case .kingOfTheCrown: return "crown.fill"
        case .arcadeLadder: return "flame.fill"
        case .trainingDojo: return "target"
        case .waveSurvival: return "shield.checkered"
        }
    }
}

public enum HPPreset: Int, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case oneHit1 = 1
    case quick4 = 4
    case standard10 = 10
    case titan15 = 15

    public var id: Int { rawValue }
    public var label: String { rawValue == 1 ? "1 HP" : "\(rawValue) HP" }
}

public enum PartyPreset: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case standard
    case lowGravityMoon
    case ultimatesOnly
    case elementalRain
    case oneHitSuddenDeath
    case ringOutChaos

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .standard: return "Standard"
        case .lowGravityMoon: return "Moon"
        case .ultimatesOnly: return "Ultimates"
        case .elementalRain: return "Loot Rain"
        case .oneHitSuddenDeath: return "1-Hit KO"
        case .ringOutChaos: return "Ring-Out"
        }
    }

    public var emoji: String {
        switch self {
        case .standard: return "⚔️"
        case .lowGravityMoon: return "🌙"
        case .ultimatesOnly: return "🔥"
        case .elementalRain: return "✨"
        case .oneHitSuddenDeath: return "💀"
        case .ringOutChaos: return "💥"
        }
    }

    public var accentHex: String {
        switch self {
        case .standard: return "#FFD166"
        case .lowGravityMoon: return "#38BDF8"
        case .ultimatesOnly: return "#FF4D29"
        case .elementalRain: return "#A855F7"
        case .oneHitSuddenDeath: return "#FF4D6D"
        case .ringOutChaos: return "#2EC4B6"
        }
    }

    public func applied(to base: CustomRoomRules) -> CustomRoomRules {
        var next = base
        next.partyPreset = self
        next.ringOutEnabled = false
        switch self {
        case .standard:
            next.hpPreset = base.hpPreset == .oneHit1 ? .standard10 : base.hpPreset
            next.gravityMultiplier = 1.0
            next.ultimatesFastCharge = false
            next.elementalRain = false
        case .lowGravityMoon:
            next.hpPreset = base.hpPreset == .oneHit1 ? .standard10 : base.hpPreset
            next.gravityMultiplier = 0.52
            next.ultimatesFastCharge = false
            next.elementalRain = false
        case .ultimatesOnly:
            next.hpPreset = base.hpPreset == .oneHit1 ? .standard10 : base.hpPreset
            next.gravityMultiplier = 1.0
            next.ultimatesFastCharge = true
            next.elementalRain = false
        case .elementalRain:
            next.hpPreset = base.hpPreset == .oneHit1 ? .standard10 : base.hpPreset
            next.elementalRate = .chaos
            next.gravityMultiplier = 1.0
            next.ultimatesFastCharge = false
            next.elementalRain = true
        case .oneHitSuddenDeath:
            next.hpPreset = .oneHit1
            next.gravityMultiplier = 1.0
            next.ultimatesFastCharge = false
            next.elementalRain = false
        case .ringOutChaos:
            next.hpPreset = base.hpPreset == .oneHit1 ? .standard10 : base.hpPreset
            next.gravityMultiplier = 0.92
            next.ultimatesFastCharge = false
            next.elementalRain = false
            next.ringOutEnabled = true
        }
        return next
    }
}

public enum OutfitColorVariant: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case classic
    case midnightObsidian
    case desertGold
    case emeraldRoyal

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .classic: return "Classic"
        case .midnightObsidian: return "Obsidian"
        case .desertGold: return "Desert Gold"
        case .emeraldRoyal: return "Royal"
        }
    }

    public var requiredTier: MasteryTier {
        switch self {
        case .classic: return .bronze
        case .midnightObsidian: return .silver
        case .desertGold: return .gold
        case .emeraldRoyal: return .sultanCrown
        }
    }

    public var tintHex: String? {
        switch self {
        case .classic: return nil
        case .midnightObsidian: return "#1E293B"
        case .desertGold: return "#FFD166"
        case .emeraldRoyal: return "#10B981"
        }
    }

    public var accentHex: String {
        switch self {
        case .classic: return "#CBD5E1"
        case .midnightObsidian: return "#94A3B8"
        case .desertGold: return "#FFD166"
        case .emeraldRoyal: return "#34D399"
        }
    }
}

public enum WorldToyKind: String, Sendable, Codable, Equatable {
    case neonPortalA
    case neonPortalB
    case saharaCrumbleBridge
    case canopyBounceMushroom
    case atlantisHydroCurrent
    case metroRailSwitch
}

public struct WorldToyState: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let kind: WorldToyKind
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public var dirX: Double
    public var isCollapsed: Bool
    public var isShaking: Bool
    public var cooldown: Double
    public var linkedX: Double?
    public var linkedY: Double?

    public var rect: Rect2D { Rect2D(x: x, y: y, w: w, h: h) }

    public init(
        id: String,
        kind: WorldToyKind,
        x: Double,
        y: Double,
        w: Double,
        h: Double,
        dirX: Double = 1.0,
        isCollapsed: Bool = false,
        isShaking: Bool = false,
        cooldown: Double = 0,
        linkedX: Double? = nil,
        linkedY: Double? = nil
    ) {
        self.id = id
        self.kind = kind
        self.x = x
        self.y = y
        self.w = w
        self.h = h
        self.dirX = dirX
        self.isCollapsed = isCollapsed
        self.isShaking = isShaking
        self.cooldown = cooldown
        self.linkedX = linkedX
        self.linkedY = linkedY
    }
}

public struct WaveSurvivalState: Sendable, Codable, Equatable {
    public var waveNumber: Int
    public var enemiesRemaining: Int
    public var isBossWave: Bool
    public var totalWavesCleared: Int

    public init(waveNumber: Int = 1, enemiesRemaining: Int = 3, isBossWave: Bool = false, totalWavesCleared: Int = 0) {
        self.waveNumber = waveNumber
        self.enemiesRemaining = enemiesRemaining
        self.isBossWave = isBossWave
        self.totalWavesCleared = totalWavesCleared
    }
}

public enum MasteryTier: String, CaseIterable, Sendable, Codable, Equatable, Comparable {
    case bronze
    case silver
    case gold
    case sultanCrown

    public var order: Int {
        switch self {
        case .bronze: return 0
        case .silver: return 1
        case .gold: return 2
        case .sultanCrown: return 3
        }
    }

    public static func < (lhs: MasteryTier, rhs: MasteryTier) -> Bool {
        lhs.order < rhs.order
    }

    public var title: String {
        switch self {
        case .bronze: return "Bronze"
        case .silver: return "Silver"
        case .gold: return "Gold"
        case .sultanCrown: return "Sultan Crown"
        }
    }

    public var badgeEmoji: String {
        switch self {
        case .bronze: return "🥉"
        case .silver: return "🥈"
        case .gold: return "🥇"
        case .sultanCrown: return "👑"
        }
    }

    public var accentHex: String {
        switch self {
        case .bronze: return "#CD7F32"
        case .silver: return "#CBD5E1"
        case .gold: return "#FFD166"
        case .sultanCrown: return "#F59E0B"
        }
    }

    public var xpThreshold: Int {
        switch self {
        case .bronze: return 0
        case .silver: return 120
        case .gold: return 300
        case .sultanCrown: return 600
        }
    }

    public var unlockPerk: String {
        switch self {
        case .bronze: return "Signature Hammer"
        case .silver: return "Silver Spark Trail"
        case .gold: return "Royal Gold Aura"
        case .sultanCrown: return "Sultan Crown Halo"
        }
    }

    public static func forXP(_ xp: Int) -> MasteryTier {
        if xp >= sultanCrown.xpThreshold { return .sultanCrown }
        if xp >= gold.xpThreshold { return .gold }
        if xp >= silver.xpThreshold { return .silver }
        return .bronze
    }
}

public struct PodiumEntry: Sendable, Codable, Equatable, Identifiable {
    public var id: String { fighterId }
    public let rank: Int // 1, 2, 3
    public let fighterId: String
    public let name: String
    public let style: FighterStyle
    public let eliminations: Int
    public let isWinner: Bool

    public init(rank: Int, fighterId: String, name: String, style: FighterStyle, eliminations: Int, isWinner: Bool) {
        self.rank = rank
        self.fighterId = fighterId
        self.name = name
        self.style = style
        self.eliminations = eliminations
        self.isWinner = isWinner
    }
}

public struct MatchAward: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let detail: String
    public let icon: String
    public let winnerName: String
    public let winnerStyle: FighterStyle
    public let accentHex: String

    public init(id: String, title: String, detail: String, icon: String, winnerName: String, winnerStyle: FighterStyle, accentHex: String) {
        self.id = id
        self.title = title
        self.detail = detail
        self.icon = icon
        self.winnerName = winnerName
        self.winnerStyle = winnerStyle
        self.accentHex = accentHex
    }
}

public struct TournamentParticipant: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let style: FighterStyle
    public let isHuman: Bool

    public init(id: String, name: String, style: FighterStyle, isHuman: Bool) {
        self.id = id
        self.name = name
        self.style = style
        self.isHuman = isHuman
    }
}

public struct TournamentMatch: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let roundName: String
    public var fighterA: TournamentParticipant
    public var fighterB: TournamentParticipant
    public var winnerId: String?

    public var winner: TournamentParticipant? {
        guard let wid = winnerId else { return nil }
        return fighterA.id == wid ? fighterA : (fighterB.id == wid ? fighterB : nil)
    }

    public init(id: String, roundName: String, fighterA: TournamentParticipant, fighterB: TournamentParticipant, winnerId: String? = nil) {
        self.id = id
        self.roundName = roundName
        self.fighterA = fighterA
        self.fighterB = fighterB
        self.winnerId = winnerId
    }
}

public struct TournamentBracketState: Sendable, Codable, Equatable {
    public var size: Int // 4 or 8
    public var rounds: [[TournamentMatch]]
    public var currentRoundIndex: Int
    public var currentMatchIndex: Int
    public var champion: TournamentParticipant?

    public var currentMatch: TournamentMatch? {
        guard champion == nil,
              currentRoundIndex < rounds.count,
              currentMatchIndex < rounds[currentRoundIndex].count
        else { return nil }
        return rounds[currentRoundIndex][currentMatchIndex]
    }

    public static func make(localId: String, localName: String, localStyle: FighterStyle, size: Int = 4) -> TournamentBracketState {
        let clampedSize = size >= 8 ? 8 : 4
        var participants: [TournamentParticipant] = [
            TournamentParticipant(id: localId, name: localName, style: localStyle, isHuman: true)
        ]
        let others = FighterStyle.allCases.filter { $0 != localStyle }.shuffled()
        for idx in 0..<(clampedSize - 1) {
            let st = others[idx % others.count]
            participants.append(
                TournamentParticipant(
                    id: "tourney-bot-\(idx + 1)",
                    name: st.defaultBotName,
                    style: st,
                    isHuman: false
                )
            )
        }
        let roundName = clampedSize == 8 ? "Quarterfinal" : "Semifinal"
        var firstRound: [TournamentMatch] = []
        for idx in stride(from: 0, to: participants.count, by: 2) {
            firstRound.append(
                TournamentMatch(
                    id: "r0-m\(idx / 2)",
                    roundName: "\(roundName) \(idx / 2 + 1)",
                    fighterA: participants[idx],
                    fighterB: participants[idx + 1]
                )
            )
        }
        return TournamentBracketState(
            size: clampedSize,
            rounds: [firstRound],
            currentRoundIndex: 0,
            currentMatchIndex: 0,
            champion: nil
        )
    }

    public mutating func recordCurrentMatchWinner(winnerId: String) {
        guard currentRoundIndex < rounds.count,
              currentMatchIndex < rounds[currentRoundIndex].count
        else { return }
        rounds[currentRoundIndex][currentMatchIndex].winnerId = winnerId

        // Auto-simulate remaining bot-vs-bot matches in the same round!
        for idx in (currentMatchIndex + 1)..<rounds[currentRoundIndex].count {
            let m = rounds[currentRoundIndex][idx]
            if !m.fighterA.isHuman && !m.fighterB.isHuman {
                let picked = Bool.random() ? m.fighterA.id : m.fighterB.id
                rounds[currentRoundIndex][idx].winnerId = picked
            } else {
                currentMatchIndex = idx
                return
            }
        }

        // All matches in this round finished — advance winners to next round or crown champion!
        let winners = rounds[currentRoundIndex].compactMap(\.winner)
        if winners.count <= 1 {
            champion = winners.first
            return
        }
        let nextRoundName: String
        if winners.count == 2 {
            nextRoundName = "Grand Final"
        } else {
            nextRoundName = "Semifinal"
        }
        var nextRound: [TournamentMatch] = []
        for idx in stride(from: 0, to: winners.count, by: 2) {
            guard idx + 1 < winners.count else { break }
            nextRound.append(
                TournamentMatch(
                    id: "r\(rounds.count)-m\(idx / 2)",
                    roundName: winners.count == 2 ? nextRoundName : "\(nextRoundName) \(idx / 2 + 1)",
                    fighterA: winners[idx],
                    fighterB: winners[idx + 1]
                )
            )
        }
        rounds.append(nextRound)
        currentRoundIndex = rounds.count - 1
        currentMatchIndex = 0

        // If human was eliminated earlier, auto-simulate remaining rounds to crown champion
        if let m = currentMatch, !m.fighterA.isHuman && !m.fighterB.isHuman {
            recordCurrentMatchWinner(winnerId: Bool.random() ? m.fighterA.id : m.fighterB.id)
        }
    }
}

public enum ElementalSpawnRate: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case normal
    case chaos

    public var id: String { rawValue }
    public var label: String { self == .normal ? "Normal" : "Chaos" }
    public var interval: Double { self == .normal ? GameConstants.pickupSpawnInterval : 2.8 }
    public var maxActive: Int { self == .normal ? GameConstants.maxActivePickups : 5 }
}

public enum BotDifficulty: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case chill
    case smart
    case pro

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .chill: return "Chill"
        case .smart: return "Smart"
        case .pro: return "Pro"
        }
    }
}

public struct CustomRoomRules: Sendable, Codable, Equatable {
    public var hpPreset: HPPreset
    public var elementalRate: ElementalSpawnRate
    public var botDifficulty: BotDifficulty
    public var hazardsEnabled: Bool
    public var gravityMultiplier: Double
    public var partyPreset: PartyPreset
    public var ultimatesFastCharge: Bool
    public var elementalRain: Bool
    public var ringOutEnabled: Bool

    public static let `default` = CustomRoomRules(
        hpPreset: .standard10,
        elementalRate: .normal,
        botDifficulty: .smart,
        hazardsEnabled: true,
        gravityMultiplier: 1.0,
        partyPreset: .standard,
        ultimatesFastCharge: false,
        elementalRain: false,
        ringOutEnabled: false
    )

    public init(
        hpPreset: HPPreset = .standard10,
        elementalRate: ElementalSpawnRate = .normal,
        botDifficulty: BotDifficulty = .smart,
        hazardsEnabled: Bool = true,
        gravityMultiplier: Double = 1.0,
        partyPreset: PartyPreset = .standard,
        ultimatesFastCharge: Bool = false,
        elementalRain: Bool = false,
        ringOutEnabled: Bool = false
    ) {
        self.hpPreset = hpPreset
        self.elementalRate = elementalRate
        self.botDifficulty = botDifficulty
        self.hazardsEnabled = hazardsEnabled
        self.gravityMultiplier = gravityMultiplier
        self.partyPreset = partyPreset
        self.ultimatesFastCharge = ultimatesFastCharge
        self.elementalRain = elementalRain
        self.ringOutEnabled = ringOutEnabled
    }
}

public enum StageHazardKind: String, Sendable, Codable, Equatable {
    case neonLaserSweep
    case canopySporeBurst
    case metroExpressTrain
    case saharaSandGust
    case atlantisHydroGeyser
}

public struct StageHazardState: Sendable, Codable, Equatable {
    public var kind: StageHazardKind
    public var isTelegraphing: Bool
    public var isActive: Bool
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public var dirX: Double
    public var progress: Double

    public init(
        kind: StageHazardKind,
        isTelegraphing: Bool,
        isActive: Bool,
        x: Double,
        y: Double,
        w: Double,
        h: Double,
        dirX: Double = 1.0,
        progress: Double = 0.0
    ) {
        self.kind = kind
        self.isTelegraphing = isTelegraphing
        self.isActive = isActive
        self.x = x
        self.y = y
        self.w = w
        self.h = h
        self.dirX = dirX
        self.progress = progress
    }
}

public struct DailyChallengeSpec: Sendable, Codable, Equatable {
    public let title: String
    public let subtitle: String
    public let mapId: ArenaMapId
    public let gameMode: ArenaGameMode
    public let rules: CustomRoomRules

    public static func today(date: Date = Date()) -> DailyChallengeSpec {
        let dayIndex = Calendar(identifier: .gregorian).ordinality(of: .day, in: .year, for: date) ?? 1
        let pool: [DailyChallengeSpec] = [
            DailyChallengeSpec(
                title: "LOW-GRAVITY SAHARA",
                subtitle: "0.65× Moon Gravity • Chaos Elements • 10 HP",
                mapId: .saharaCitadel,
                gameMode: .brawl,
                rules: CustomRoomRules(hpPreset: .standard10, elementalRate: .chaos, botDifficulty: .smart, hazardsEnabled: true, gravityMultiplier: 0.65)
            ),
            DailyChallengeSpec(
                title: "NEON CHAOS BLITZ",
                subtitle: "4-HP Sudden KO • Chaos Elements • Laser Sweep",
                mapId: .neonCybergrid,
                gameMode: .brawl,
                rules: CustomRoomRules(hpPreset: .quick4, elementalRate: .chaos, botDifficulty: .pro, hazardsEnabled: true, gravityMultiplier: 1.0)
            ),
            DailyChallengeSpec(
                title: "ATLANTIS CROWN TITAN",
                subtitle: "King of the Crown • 15-HP Titans • Hydro Geysers",
                mapId: .sunkenAtlantis,
                gameMode: .kingOfTheCrown,
                rules: CustomRoomRules(hpPreset: .titan15, elementalRate: .normal, botDifficulty: .smart, hazardsEnabled: true, gravityMultiplier: 0.85)
            ),
            DailyChallengeSpec(
                title: "METRO EXPRESS RUSH",
                subtitle: "High-Speed Train Hazards • Chaos Elements • 10 HP",
                mapId: .skylineMetro,
                gameMode: .brawl,
                rules: CustomRoomRules(hpPreset: .standard10, elementalRate: .chaos, botDifficulty: .pro, hazardsEnabled: true, gravityMultiplier: 1.0)
            ),
            DailyChallengeSpec(
                title: "CANOPY SKY KING",
                subtitle: "King of the Crown • Low Gravity • Spore Bursts",
                mapId: .canopySanctuary,
                gameMode: .kingOfTheCrown,
                rules: CustomRoomRules(hpPreset: .standard10, elementalRate: .chaos, botDifficulty: .smart, hazardsEnabled: true, gravityMultiplier: 0.72)
            ),
        ]
        return pool[dayIndex % pool.count]
    }
}

public enum EmoteKind: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case battleCry
    case crown
    case fire
    case laugh

    public var id: String { rawValue }

    public var badgeIcon: String {
        switch self {
        case .battleCry: return "🗣️"
        case .crown: return "👑"
        case .fire: return "🔥"
        case .laugh: return "😂"
        }
    }

    public func renderedText(for style: FighterStyle) -> String {
        switch self {
        case .battleCry: return style.battleCry
        case .crown: return "👑 \(style.koQuip)"
        case .fire: return "🔥 LET'S GO!"
        case .laugh: return "😂 HAHA!"
        }
    }
}

public struct CrownState: Sendable, Codable, Equatable {
    public var x: Double
    public var y: Double
    public var holderId: String?
    public var targetScore: Double

    public init(x: Double, y: Double, holderId: String? = nil, targetScore: Double = 25.0) {
        self.x = x
        self.y = y
        self.holderId = holderId
        self.targetScore = targetScore
    }
}

public struct StormRingState: Sendable, Codable, Equatable {
    public var isActive: Bool
    public var safeMinX: Double
    public var safeMaxX: Double
    public var safeMinY: Double
    public var safeMaxY: Double
    public var progress: Double

    public static let inactive = StormRingState(
        isActive: false,
        safeMinX: 0,
        safeMaxX: GameConstants.worldWidth,
        safeMinY: 0,
        safeMaxY: GameConstants.worldHeight,
        progress: 0
    )

    public init(isActive: Bool, safeMinX: Double, safeMaxX: Double, safeMinY: Double, safeMaxY: Double, progress: Double) {
        self.isActive = isActive
        self.safeMinX = safeMinX
        self.safeMaxX = safeMaxX
        self.safeMinY = safeMinY
        self.safeMaxY = safeMaxY
        self.progress = progress
    }
}

public enum TeamMode: Int, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case freeForAll = 0
    case twoTeams = 2
    case threeTeams = 3

    public var id: Int { rawValue }
    public var teamCount: Int { rawValue }
    public var isTeamBattle: Bool { self != .freeForAll }

    public var label: String {
        switch self {
        case .freeForAll: return "FFA"
        case .twoTeams: return "2 Teams"
        case .threeTeams: return "3 Teams"
        }
    }
}

public struct TeamConfig: Sendable, Codable, Equatable, Identifiable {
    public let id: Int // 0, 1, 2
    public var name: String
    public var colorHex: String
    public var roundWins: Int

    public init(id: Int, name: String, colorHex: String, roundWins: Int = 0) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.roundWins = roundWins
    }

    public static var defaults: [TeamConfig] {
        [
            TeamConfig(id: 0, name: "Falcons", colorHex: "#FF4D6D"),
            TeamConfig(id: 1, name: "Wolves", colorHex: "#38BDF8"),
            TeamConfig(id: 2, name: "Lions", colorHex: "#2EC4B6"),
        ]
    }
}

public typealias ElementalWeaponKind = GoldWeaponKind

public enum GoldWeaponKind: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case goldAxe       // 🔥 Fire: Solar Inferno Axe (2 HP + Explosive Burn Burst AoE)
    case goldScimitar  // ⚡ Lightning: Storm Volt Trident (Ultra-Fast + Forward Electric Lunge + Chain Zap)
    case goldHalberd   // 🌊 Water: Tidal Abyss Halberd (Huge Reach + Wide Tidal Wave Knockback)
    case goldMace      // 🌪️ Wind: Emerald Cyclone Blade (Speed + High Jump + Extra Air Jump + 360° Spin)
    case goldHammer    // 👑 Void Gold: Royal Eclipse Maul (2 HP + Super-Armor Swing + Gravity Slam)

    public var id: String { rawValue }

    public var elementId: String {
        switch self {
        case .goldAxe: return "fire"
        case .goldScimitar: return "lightning"
        case .goldHalberd: return "water"
        case .goldMace: return "wind"
        case .goldHammer: return "voidGold"
        }
    }

    public var iconEmoji: String {
        switch self {
        case .goldAxe: return "🔥"
        case .goldScimitar: return "⚡"
        case .goldHalberd: return "🌊"
        case .goldMace: return "🌪️"
        case .goldHammer: return "👑"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .goldAxe: return "flame.fill"
        case .goldScimitar: return "bolt.fill"
        case .goldHalberd: return "drop.fill"
        case .goldMace: return "wind"
        case .goldHammer: return "crown.fill"
        }
    }

    public var primaryHex: String {
        switch self {
        case .goldAxe: return "#FF4D29"      // Molten Solar Flame
        case .goldScimitar: return "#00F5FF" // Electric Volt Cyan
        case .goldHalberd: return "#0EA5E9"  // Abyssal Ocean Sapphire
        case .goldMace: return "#10B981"     // Emerald Cyclone
        case .goldHammer: return "#FFD166"   // Royal Eclipse Gold
        }
    }

    public var secondaryHex: String {
        switch self {
        case .goldAxe: return "#FFB703"
        case .goldScimitar: return "#8B5CF6"
        case .goldHalberd: return "#38BDF8"
        case .goldMace: return "#34D399"
        case .goldHammer: return "#7C3AED"
        }
    }

    public var glowHex: String {
        switch self {
        case .goldAxe: return "#FFF3B0"
        case .goldScimitar: return "#E0F7FF"
        case .goldHalberd: return "#CCFBF1"
        case .goldMace: return "#ECFDF5"
        case .goldHammer: return "#FFF8DC"
        }
    }

    public var displayName: String {
        switch self {
        case .goldAxe: return "SOLAR INFERNO"
        case .goldScimitar: return "STORM VOLT"
        case .goldHalberd: return "TIDAL ABYSS"
        case .goldMace: return "EMERALD CYCLONE"
        case .goldHammer: return "ROYAL ECLIPSE"
        }
    }

    public var shortName: String {
        switch self {
        case .goldAxe: return "Inferno"
        case .goldScimitar: return "Storm Volt"
        case .goldHalberd: return "Tidal Wave"
        case .goldMace: return "Cyclone"
        case .goldHammer: return "Eclipse"
        }
    }

    public var abilityDescription: String {
        switch self {
        case .goldAxe: return "Burn Blast AoE • 2 DMG (5-Hit KO)"
        case .goldScimitar: return "Lightning Lunge • Chain Zap • 2 DMG"
        case .goldHalberd: return "Long Reach • Tidal Knockback • 2 DMG"
        case .goldMace: return "Gale Speed • Triple Jump • 2 DMG"
        case .goldHammer: return "Super Armor • Gravity Slam • 2 DMG"
        }
    }

    public var bonusReach: Double {
        switch self {
        case .goldAxe: return 28
        case .goldScimitar: return 22
        case .goldHalberd: return 52
        case .goldMace: return 26
        case .goldHammer: return 34
        }
    }

    public var damage: Int {
        // All 5 Elemental / Legendary weapons deal 2 damage (5 hits to KO vs 10 hits for normal hammers)
        return 2
    }

    public var cooldownMultiplier: Double {
        switch self {
        case .goldScimitar: return 0.56
        case .goldMace: return 0.72
        case .goldHalberd: return 0.85
        case .goldAxe: return 0.92
        case .goldHammer: return 0.95
        }
    }

    public var knockbackMultiplier: Double {
        switch self {
        case .goldHalberd: return 1.58
        case .goldHammer: return 1.52
        case .goldAxe: return 1.38
        case .goldMace: return 1.28
        case .goldScimitar: return 1.18
        }
    }

    public var speedBonusMultiplier: Double {
        switch self {
        case .goldMace: return 1.24
        case .goldScimitar: return 1.18
        case .goldHalberd: return 1.08
        default: return 1.05
        }
    }

    public var jumpBoostMultiplier: Double {
        self == .goldMace ? 1.16 : 1.0
    }

    public var extraAirJumps: Int {
        self == .goldMace ? 1 : 0
    }

    public var swingArcMultiplier: Double {
        switch self {
        case .goldMace: return 1.65    // Swirling 360-like cyclone sweep!
        case .goldHalberd: return 1.22 // Wide sweeping tidal wave!
        default: return 1.0
        }
    }

    public var hasSuperArmor: Bool { self == .goldHammer }
    public var hasBurnBurst: Bool { self == .goldAxe }
    public var hasLightningLunge: Bool { self == .goldScimitar }
    public var hasTidalWave: Bool { self == .goldHalberd }
    public var hasGravitySlam: Bool { self == .goldHammer }
}

public enum PickupKind: String, CaseIterable, Sendable, Codable, Equatable {
    case goldAxe
    case goldScimitar
    case goldMace
    case goldHalberd
    case goldHammer
    case magmaHammer
    case quicksilver

    public var goldWeapon: GoldWeaponKind? {
        switch self {
        case .goldAxe: return .goldAxe
        case .goldScimitar: return .goldScimitar
        case .goldMace: return .goldMace
        case .goldHalberd: return .goldHalberd
        case .goldHammer: return .goldHammer
        case .magmaHammer, .quicksilver: return nil
        }
    }

    public var isGoldWeapon: Bool { goldWeapon != nil }

    public var title: String {
        if let gw = goldWeapon { return "\(gw.displayName)!" }
        switch self {
        case .magmaHammer: return "MAGMA HAMMER!"
        case .quicksilver: return "QUICKSILVER!"
        default: return "GOLD WEAPON!"
        }
    }
}

public struct MovingPlatformState: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public var vx: Double
    public var vy: Double

    public var rect: Rect2D { Rect2D(x: x, y: y, w: w, h: h) }
}

public struct BarricadeState: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public var rect: Rect2D
    public var hp: Int
    public var maxHP: Int
    public var isBroken: Bool { hp <= 0 }
}

public struct ArenaPickupState: Sendable, Codable, Equatable, Identifiable {
    public let id: UInt64
    public let kind: PickupKind
    public let x: Double
    public let y: Double
}

public struct PlayerInput: Sendable, Codable, Equatable {
    public var moveX: Double = 0
    public var jumpPressed: Bool = false
    public var dropPressed: Bool = false
    public var dashPressed: Bool = false
    public var swingPressed: Bool = false // tap or hold-to-charge; releasing while charging unleashes heavy smash!
    public var ultimatePressed: Bool = false
    public var aimAngle: Double? = nil
    public var sequence: UInt32 = 0

    public init(
        moveX: Double = 0,
        jumpPressed: Bool = false,
        dropPressed: Bool = false,
        dashPressed: Bool = false,
        swingPressed: Bool = false,
        ultimatePressed: Bool = false,
        aimAngle: Double? = nil,
        sequence: UInt32 = 0
    ) {
        self.moveX = moveX
        self.jumpPressed = jumpPressed
        self.dropPressed = dropPressed
        self.dashPressed = dashPressed
        self.swingPressed = swingPressed
        self.ultimatePressed = ultimatePressed
        self.aimAngle = aimAngle
        self.sequence = sequence
    }
}

public struct FighterState: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public var slotIndex: Int
    public var teamId: Int? // nil in FFA; 0, 1, or 2 in Team Battles
    public var isBot: Bool
    public var isHost: Bool
    public var isDisconnected: Bool
    public var reconnectGraceRemaining: Double
    public var fighterStyle: FighterStyle
    public var hammerStyle: HammerStyle

    // Transform & physics
    public var x: Double
    public var y: Double
    public var vx: Double
    public var vy: Double
    public var facing: Double
    public var isGrounded: Bool
    public var isWallSliding: Bool
    public var wallDir: Double
    public var airJumpsRemaining: Int
    public var isGroundPounding: Bool

    // Combat & health (10 hits with normal weapons, 5 hits with legendary elemental weapons)
    public var hp: Int
    public var maxHP: Int
    public var isAlive: Bool
    public var invulnerableTimer: Double
    public var hitStunTimer: Double
    public var dashTimer: Double
    public var dashCooldown: Double

    // Active power-up & random golden weapon timers
    public var magmaHammerTimer: Double
    public var quicksilverTimer: Double
    public var activeGoldWeapon: GoldWeaponKind?
    public var goldWeaponTimer: Double

    // Hammer swing & charge state
    public var swingPhase: SwingPhase
    public var swingTimer: Double
    public var swingCooldown: Double
    public var swingAngle: Double
    public var swingDirection: Double
    public var chargeProgress: Double // 0.0 ... 1.0

    // Match stats, Crown mode score, Boss flag, Rage Ultimate & live Emote bubble
    public var hitsLanded: Int
    public var clashesWon: Int
    public var eliminations: Int
    public var roundWins: Int
    public var crownScore: Double = 0
    public var isBoss: Bool = false
    public var rage: Double = 0 // 0.0 ... 100.0 (at 100%, ULT button unlocks!)
    public var ultimateActiveTimer: Double = 0
    public var parryWindowTimer: Double = 0
    public var parriesLanded: Int = 0
    public var ultimatesCast: Int = 0
    public var damageTaken: Int = 0
    public var eliminationOrder: Int = 0
    public var masteryTier: MasteryTier = .bronze
    public var outfitVariant: OutfitColorVariant = .classic
    public var equippedTitle: String? = nil
    public var comboCount: Int = 0
    public var comboTimer: Double = 0
    public var isDowned: Bool = false
    public var reviveProgress: Double = 0
    public var activeEmote: String? = nil
    public var emoteTimer: Double = 0

    public var boundingBox: Rect2D {
        Rect2D(
            x: x - GameConstants.playerWidth * 0.5,
            y: y - GameConstants.playerHeight * 0.5,
            w: GameConstants.playerWidth,
            h: GameConstants.playerHeight
        )
    }

    public var palette: GameConstants.FighterPalette {
        GameConstants.palettes[slotIndex % GameConstants.palettes.count]
    }

    public var effectiveHammerReach: Double {
        GameConstants.hammerReach
            + (magmaHammerTimer > 0 ? GameConstants.magmaHammerBonusReach : 0)
            + (goldWeaponTimer > 0 ? (activeGoldWeapon?.bonusReach ?? 0) : 0)
            + (chargeProgress >= 0.55 ? GameConstants.chargedBonusReach : 0)
    }

    public var effectiveWeaponDamage: Int {
        if goldWeaponTimer > 0, let gw = activeGoldWeapon {
            return gw.damage
        }
        return GameConstants.hammerDamage
    }

    public var effectiveSwingCooldown: Double {
        let base = GameConstants.hammerCooldown
        if goldWeaponTimer > 0, let gw = activeGoldWeapon {
            return base * gw.cooldownMultiplier
        }
        return base
    }

    public var effectiveKnockbackMultiplier: Double {
        var mult = (chargeProgress >= 0.55 ? 1.38 : 1.0)
            * (magmaHammerTimer > 0 ? 1.28 : 1.0)
        if goldWeaponTimer > 0, let gw = activeGoldWeapon {
            mult *= gw.knockbackMultiplier
        }
        return mult
    }
}

public enum CombatEventKind: String, Sendable, Codable, Equatable {
    case swing
    case heavySwing
    case hit
    case clash
    case wallSlam
    case groundPoundLand
    case barricadeHit
    case barricadeBreak
    case pickupSpawn
    case pickupCollect
    case eliminated
    case finalDuel
    case jumpPad
    case dash
    case land
    case countdownTick
    case roundStart
    case roundWin
    case seriesWin
    case crownPickup
    case crownDrop
    case stormWarning
    case emote
    case ultimateCast
    case hazardWarning
    case hazardHit
    case perfectParry
    case spectatorCheer
    case worldToyTrigger
    case comboMilestone
    case ringOutKO
    case waveCleared
    case teammateRevived
    case teamCrush
}

/// Between-round Stage Mutator Draft cards offered in multi-round series (First to 3 / First to 5).
public enum RoundMutator: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case moonGravity
    case turboRage
    case elementalStorm
    case ringOutBlast
    case titanArmor
    case suddenOneHit

    public var id: String { rawValue }

    public var emoji: String {
        switch self {
        case .moonGravity: return "🌙"
        case .turboRage: return "⚡"
        case .elementalStorm: return "🔥"
        case .ringOutBlast: return "💥"
        case .titanArmor: return "🛡️"
        case .suddenOneHit: return "☠️"
        }
    }

    public var title: String {
        switch self {
        case .moonGravity: return "Moon Gravity"
        case .turboRage: return "Turbo Rage"
        case .elementalStorm: return "Elemental Storm"
        case .ringOutBlast: return "Ring-Out Blast"
        case .titanArmor: return "Titan 15 HP"
        case .suddenOneHit: return "Sudden 1-Hit"
        }
    }

    public var subtitle: String {
        switch self {
        case .moonGravity: return "0.52× floaty aerial combat"
        case .turboRage: return "Ultra-fast Regional Ultimates"
        case .elementalStorm: return "Chaos elemental weapon drops"
        case .ringOutBlast: return "Smash-style blast-zone K.O.s"
        case .titanArmor: return "Heavyweight 15-HP brawl"
        case .suddenOneHit: return "One clean smash ends it!"
        }
    }

    public var accentHex: String {
        switch self {
        case .moonGravity: return "#38BDF8"
        case .turboRage: return "#FFD166"
        case .elementalStorm: return "#FF4D29"
        case .ringOutBlast: return "#F43F5E"
        case .titanArmor: return "#10B981"
        case .suddenOneHit: return "#A855F7"
        }
    }

    public func apply(to base: CustomRoomRules) -> CustomRoomRules {
        var r = base
        switch self {
        case .moonGravity:
            r.gravityMultiplier = 0.52
        case .turboRage:
            r.ultimatesFastCharge = true
        case .elementalStorm:
            r.elementalRate = .chaos
        case .ringOutBlast:
            r.ringOutEnabled = true
        case .titanArmor:
            r.hpPreset = .titan15
        case .suddenOneHit:
            r.hpPreset = .oneHit1
        }
        return r
    }

    public static func randomDraft(count: Int = 3) -> [RoundMutator] {
        Array(allCases.shuffled().prefix(max(1, min(count, allCases.count))))
    }
}

public struct CombatEvent: Sendable, Codable, Equatable {
    public let id: UInt64
    public let kind: CombatEventKind
    public let x: Double
    public let y: Double
    public let actorId: String?
    public let targetId: String?
    public let remainingHP: Int?
    public let detail: String?

    public init(
        id: UInt64,
        kind: CombatEventKind,
        x: Double,
        y: Double,
        actorId: String? = nil,
        targetId: String? = nil,
        remainingHP: Int? = nil,
        detail: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.x = x
        self.y = y
        self.actorId = actorId
        self.targetId = targetId
        self.remainingHP = remainingHP
        self.detail = detail
    }
}

public struct GameSnapshot: Sendable, Codable, Equatable {
    public var tick: UInt64
    public var mapId: ArenaMapId
    public var seriesMode: MatchSeriesMode
    public var gameMode: ArenaGameMode
    public var rules: CustomRoomRules
    public var arcadeStage: Int
    public var teamMode: TeamMode
    public var teams: [TeamConfig]
    public var phase: MatchPhase
    public var countdownRemaining: Double
    public var roundNumber: Int
    public var winnerId: String?
    public var winnerTeamId: Int?
    public var winnerName: String?
    public var seriesChampionId: String?
    public var seriesChampionTeamId: Int?
    public var seriesChampionName: String?
    public var isFinalDuel: Bool
    public var timeScale: Double
    public var crown: CrownState?
    public var storm: StormRingState
    public var hazard: StageHazardState?
    public var worldToys: [WorldToyState]
    public var waveState: WaveSurvivalState?
    public var dailyChallengeTitle: String?
    public var podium: [PodiumEntry]
    public var awards: [MatchAward]
    public var activeMutator: RoundMutator?
    public var mutatorDraftChoices: [RoundMutator]
    public var fighters: [FighterState]
    public var movingPlatforms: [MovingPlatformState]
    public var barricades: [BarricadeState]
    public var activePickups: [ArenaPickupState]
    public var events: [CombatEvent]

    public var activePickup: ArenaPickupState? { activePickups.first }

    public func team(for fighter: FighterState) -> TeamConfig? {
        guard teamMode.isTeamBattle, let tid = fighter.teamId else { return nil }
        return teams.first(where: { $0.id == tid })
    }

    public init(
        tick: UInt64,
        mapId: ArenaMapId,
        seriesMode: MatchSeriesMode,
        gameMode: ArenaGameMode = .brawl,
        rules: CustomRoomRules = .default,
        arcadeStage: Int = 1,
        teamMode: TeamMode = .freeForAll,
        teams: [TeamConfig] = TeamConfig.defaults,
        phase: MatchPhase,
        countdownRemaining: Double,
        roundNumber: Int,
        winnerId: String?,
        winnerTeamId: Int? = nil,
        winnerName: String?,
        seriesChampionId: String? = nil,
        seriesChampionTeamId: Int? = nil,
        seriesChampionName: String? = nil,
        isFinalDuel: Bool = false,
        timeScale: Double = 1.0,
        crown: CrownState? = nil,
        storm: StormRingState = .inactive,
        hazard: StageHazardState? = nil,
        worldToys: [WorldToyState] = [],
        waveState: WaveSurvivalState? = nil,
        dailyChallengeTitle: String? = nil,
        podium: [PodiumEntry] = [],
        awards: [MatchAward] = [],
        activeMutator: RoundMutator? = nil,
        mutatorDraftChoices: [RoundMutator] = [],
        fighters: [FighterState],
        movingPlatforms: [MovingPlatformState] = [],
        barricades: [BarricadeState] = [],
        activePickups: [ArenaPickupState] = [],
        events: [CombatEvent]
    ) {
        self.tick = tick
        self.mapId = mapId
        self.seriesMode = seriesMode
        self.gameMode = gameMode
        self.rules = rules
        self.arcadeStage = arcadeStage
        self.teamMode = teamMode
        self.teams = teams
        self.phase = phase
        self.countdownRemaining = countdownRemaining
        self.roundNumber = roundNumber
        self.winnerId = winnerId
        self.winnerTeamId = winnerTeamId
        self.winnerName = winnerName
        self.seriesChampionId = seriesChampionId
        self.seriesChampionTeamId = seriesChampionTeamId
        self.seriesChampionName = seriesChampionName
        self.isFinalDuel = isFinalDuel
        self.timeScale = timeScale
        self.crown = crown
        self.storm = storm
        self.hazard = hazard
        self.worldToys = worldToys
        self.waveState = waveState
        self.dailyChallengeTitle = dailyChallengeTitle
        self.podium = podium
        self.awards = awards
        self.activeMutator = activeMutator
        self.mutatorDraftChoices = mutatorDraftChoices
        self.fighters = fighters
        self.movingPlatforms = movingPlatforms
        self.barricades = barricades
        self.activePickups = activePickups
        self.events = events
    }
}

public enum NetworkMessage: Sendable, Codable, Equatable {
    case joinRequest(playerId: String, playerName: String, style: FighterStyle, hammer: HammerStyle)
    case joinAccepted(assignedPlayerId: String, slotIndex: Int)
    case joinRejected(reason: String)
    case reconnectRequest(playerId: String, playerName: String)
    case reconnectAccepted(assignedPlayerId: String, slotIndex: Int)
    case updateCustomization(playerId: String, style: FighterStyle, hammer: HammerStyle)
    case input(playerId: String, input: PlayerInput)
    case snapshot(GameSnapshot)
    case startMatchRequest
    case rematchRequest
    case emote(playerId: String, emote: EmoteKind)
}

/// Generates & hashes 6-character shareable Invite Codes (e.g. "K7M-4Q2") into
/// deterministic Game Center `GKMatchRequest.playerGroup` buckets ($0 server cost!).
public enum InviteCodeCodec {
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    public static func generate() -> String {
        let chars = (0..<6).map { _ in alphabet.randomElement()! }
        return "\(String(chars[0..<3]))-\(String(chars[3..<6]))"
    }

    public static func normalize(_ raw: String) -> String {
        let allowed = Set(alphabet)
        let filtered = raw.uppercased().filter { allowed.contains($0) }
        let trimmed = String(filtered.prefix(6))
        if trimmed.count > 3 {
            return "\(trimmed.prefix(3))-\(trimmed.dropFirst(3))"
        }
        return trimmed
    }

    public static func isValid(_ raw: String) -> Bool {
        let clean = normalize(raw).replacingOccurrences(of: "-", with: "")
        return clean.count == 6
    }

    /// Deterministic non-zero positive Int for `GKMatchRequest.playerGroup`.
    public static func playerGroup(for code: String) -> Int {
        let clean = normalize(code).replacingOccurrences(of: "-", with: "")
        guard !clean.isEmpty else { return 0 }
        var hash: UInt32 = 2166136261
        for byte in clean.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16777619
        }
        // Keep in 1 ... 0x7FFF_FFFE (positive non-zero 31-bit Int safe for GameKit)
        return Int(hash & 0x7FFF_FFFE) | 1
    }
}
