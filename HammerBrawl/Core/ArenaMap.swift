import Foundation

public enum ArenaMapId: String, CaseIterable, Sendable, Codable, Identifiable {
    case neonCybergrid
    case canopySanctuary
    case skylineMetro
    case saharaCitadel
    case sunkenAtlantis

    public var id: String { rawValue }

    public var shortName: String {
        switch self {
        case .neonCybergrid: return "Neon"
        case .canopySanctuary: return "Nature"
        case .skylineMetro: return "Metro"
        case .saharaCitadel: return "Sahara"
        case .sunkenAtlantis: return "Atlantis"
        }
    }

    public var map: ArenaMap {
        switch self {
        case .neonCybergrid: return .neonCybergrid
        case .canopySanctuary: return .canopySanctuary
        case .skylineMetro: return .skylineMetro
        case .saharaCitadel: return .saharaCitadel
        case .sunkenAtlantis: return .sunkenAtlantis
        }
    }
}

public struct Rect2D: Sendable, Codable, Equatable {
    public let x: Double
    public let y: Double
    public let w: Double
    public let h: Double

    public var minX: Double { x }
    public var maxX: Double { x + w }
    public var minY: Double { y }
    public var maxY: Double { y + h }
    public var midX: Double { x + w * 0.5 }
    public var midY: Double { y + h * 0.5 }

    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    public func intersects(_ other: Rect2D) -> Bool {
        minX < other.maxX && maxX > other.minX && minY < other.maxY && maxY > other.minY
    }
}

public enum BlockKind: String, Sendable, Codable {
    case border
    case floor
    case stone
    case steel
    case fortress
    case chokeBeam
    case chokePillar
}

public struct SolidBlock: Sendable, Codable, Equatable {
    public let rect: Rect2D
    public let kind: BlockKind

    public init(x: Double, y: Double, w: Double, h: Double, kind: BlockKind) {
        self.rect = Rect2D(x: x, y: y, w: w, h: h)
        self.kind = kind
    }
}

public struct OneWayPlatform: Sendable, Codable, Equatable {
    public let rect: Rect2D

    public init(x: Double, y: Double, w: Double, h: Double = 12) {
        self.rect = Rect2D(x: x, y: y, w: w, h: h)
    }
}

public struct JumpPad: Sendable, Codable, Equatable {
    public let rect: Rect2D
    public let launchVelocityY: Double

    public init(x: Double, y: Double, w: Double, h: Double = 14, launchVelocityY: Double) {
        self.rect = Rect2D(x: x, y: y, w: w, h: h)
        self.launchVelocityY = launchVelocityY
    }
}

public struct MovingPlatformDef: Sendable, Codable, Equatable {
    public let id: String
    public let startX: Double
    public let startY: Double
    public let endX: Double
    public let endY: Double
    public let w: Double
    public let h: Double
    public let period: Double
    public let phaseOffset: Double

    public init(
        id: String,
        startX: Double,
        startY: Double,
        endX: Double,
        endY: Double,
        w: Double,
        h: Double = 16,
        period: Double = 5.0,
        phaseOffset: Double = 0
    ) {
        self.id = id
        self.startX = startX
        self.startY = startY
        self.endX = endX
        self.endY = endY
        self.w = w
        self.h = h
        self.period = period
        self.phaseOffset = phaseOffset
    }
}

public struct BarricadeDef: Sendable, Codable, Equatable {
    public let id: String
    public let rect: Rect2D

    public init(id: String, x: Double, y: Double, w: Double = 26, h: Double = 86) {
        self.id = id
        self.rect = Rect2D(x: x, y: y, w: w, h: h)
    }
}

public struct PickupSpawnPoint: Sendable, Codable, Equatable {
    public let x: Double
    public let y: Double
}

public struct ChokeZone: Sendable, Codable, Equatable {
    public let rect: Rect2D
    public let name: String
    public let level: Int
}

public struct SpawnPoint: Sendable, Codable, Equatable {
    public let x: Double
    public let y: Double
    public let facing: Double
    public let level: Int
}

public enum ArenaTheme: String, Sendable, Codable, Equatable {
    case neon
    case nature
    case metro
    case sahara
    case atlantis

    public var backdropImageName: String {
        switch self {
        case .neon: return "BackdropNeon"
        case .nature: return "BackdropNature"
        case .metro: return "BackdropMetro"
        case .sahara: return "BackdropSahara"
        case .atlantis: return "BackdropAtlantis"
        }
    }
}

public struct ArenaMap: Sendable, Equatable {
    public let id: ArenaMapId
    public let name: String
    public let subtitle: String
    public let theme: ArenaTheme
    public let width: Double
    public let height: Double
    public let solids: [SolidBlock]
    public let oneWayPlatforms: [OneWayPlatform]
    public let jumpPads: [JumpPad]
    public let movingPlatforms: [MovingPlatformDef]
    public let barricades: [BarricadeDef]
    public let pickupSpawns: [PickupSpawnPoint]
    public let chokeZones: [ChokeZone]
    public let spawns: [SpawnPoint]

    private static let W = GameConstants.worldWidth   // 2240
    private static let H = GameConstants.worldHeight  // 1320

    private static var standardBorders: [SolidBlock] {
        [
            SolidBlock(x: 0, y: 0, w: W, h: 44, kind: .floor),
            SolidBlock(x: 0, y: H - 28, w: W, h: 28, kind: .border),
            SolidBlock(x: 0, y: 44, w: 28, h: H - 72, kind: .border),
            SolidBlock(x: W - 28, y: 44, w: 28, h: H - 72, kind: .border),
        ]
    }

    // MARK: - Map 1: NEON CYBERGRID (2240×1320 • 6-Tier Cyber Megacore)
    // Massive inverted cyber-citadel: Twin outer server towers, suspended multi-deck Central
    // Reactor Vaults, 3 vertical Holo-Lifts, 6 Plasma Jump Pads, and 4 laser security barricades.

    public static let neonCybergrid = ArenaMap(
        id: .neonCybergrid,
        name: "Neon Cybergrid",
        subtitle: "6-Tier Megacore • 3 Holo-Lifts & Reactor Vaults",
        theme: .neon,
        width: W,
        height: H,
        solids: standardBorders + [
            // Tier 1 (Floor Vaults & Data Pits)
            SolidBlock(x: 28, y: 44, w: 200, h: 56, kind: .steel),
            SolidBlock(x: 2012, y: 44, w: 200, h: 56, kind: .steel),
            SolidBlock(x: 920, y: 128, w: 400, h: 26, kind: .chokeBeam),

            // Tier 2 (topY = 236): Outer Data Wings + Lower Reactor Deck
            SolidBlock(x: 28, y: 210, w: 272, h: 26, kind: .stone),
            SolidBlock(x: 1940, y: 210, w: 272, h: 26, kind: .stone),
            SolidBlock(x: 680, y: 210, w: 880, h: 26, kind: .fortress),
            // Narrow entry pillars flanking the Lower Reactor Vault
            SolidBlock(x: 680, y: 334, w: 30, h: 68, kind: .chokePillar),
            SolidBlock(x: 1530, y: 334, w: 30, h: 68, kind: .chokePillar),

            // Tier 3 (topY = 428): Mid Reactor Roof + Outer Server Balconies
            SolidBlock(x: 680, y: 402, w: 880, h: 26, kind: .fortress),
            SolidBlock(x: 28, y: 402, w: 240, h: 26, kind: .steel),
            SolidBlock(x: 1972, y: 402, w: 240, h: 26, kind: .steel),
            SolidBlock(x: 410, y: 402, w: 130, h: 26, kind: .stone),
            SolidBlock(x: 1700, y: 402, w: 130, h: 26, kind: .stone),

            // Tier 4 (topY = 620): Twin Security Bunkers + Central Plasma Core
            SolidBlock(x: 190, y: 594, w: 340, h: 26, kind: .fortress),
            SolidBlock(x: 1710, y: 594, w: 340, h: 26, kind: .fortress),
            SolidBlock(x: 840, y: 594, w: 560, h: 26, kind: .fortress),
            // Choke pylons guarding the Central Core
            SolidBlock(x: 840, y: 718, w: 30, h: 68, kind: .chokePillar),
            SolidBlock(x: 1370, y: 718, w: 30, h: 68, kind: .chokePillar),

            // Tier 5 (topY = 812): High-Security Catwalk Deck
            SolidBlock(x: 28, y: 786, w: 280, h: 26, kind: .steel),
            SolidBlock(x: 1932, y: 786, w: 280, h: 26, kind: .steel),
            SolidBlock(x: 840, y: 786, w: 560, h: 26, kind: .fortress),
            SolidBlock(x: 470, y: 786, w: 210, h: 26, kind: .stone),
            SolidBlock(x: 1560, y: 786, w: 210, h: 26, kind: .stone),

            // Tier 6 (topY = 1004): Overclock Crown Ring + Overhead Beam
            SolidBlock(x: 220, y: 978, w: 340, h: 26, kind: .steel),
            SolidBlock(x: 1680, y: 978, w: 340, h: 26, kind: .steel),
            SolidBlock(x: 780, y: 978, w: 680, h: 26, kind: .fortress),
            SolidBlock(x: 900, y: 1152, w: 440, h: 36, kind: .chokeBeam),
        ],
        oneWayPlatforms: [
            // Tier 2 bridges (topY = 236)
            OneWayPlatform(x: 300, y: 224, w: 380),
            OneWayPlatform(x: 1560, y: 224, w: 380),
            // Mid-steps Tier 1 -> 2
            OneWayPlatform(x: 440, y: 130, w: 180),
            OneWayPlatform(x: 1620, y: 130, w: 180),

            // Tier 3 bridges (topY = 428)
            OneWayPlatform(x: 268, y: 416, w: 142),
            OneWayPlatform(x: 540, y: 416, w: 140),
            OneWayPlatform(x: 1560, y: 416, w: 140),
            OneWayPlatform(x: 1830, y: 416, w: 142),

            // Tier 4 bridges (topY = 620)
            OneWayPlatform(x: 28, y: 608, w: 162),
            OneWayPlatform(x: 530, y: 608, w: 310),
            OneWayPlatform(x: 1400, y: 608, w: 310),
            OneWayPlatform(x: 2050, y: 608, w: 162),
            // Mid-step inside central shaft
            OneWayPlatform(x: 1030, y: 510, w: 180),

            // Tier 5 bridges (topY = 812)
            OneWayPlatform(x: 308, y: 800, w: 162),
            OneWayPlatform(x: 680, y: 800, w: 160),
            OneWayPlatform(x: 1400, y: 800, w: 160),
            OneWayPlatform(x: 1770, y: 800, w: 162),

            // Tier 6 bridges (topY = 1004)
            OneWayPlatform(x: 28, y: 992, w: 192),
            OneWayPlatform(x: 560, y: 992, w: 220),
            OneWayPlatform(x: 1460, y: 992, w: 220),
            OneWayPlatform(x: 2020, y: 992, w: 192),
            // High crown side perches
            OneWayPlatform(x: 1020, y: 896, w: 200),
            OneWayPlatform(x: 620, y: 1094, w: 180),
            OneWayPlatform(x: 1440, y: 1094, w: 180),
        ],
        jumpPads: [
            // All 6 pads sit in clear vertical air-shafts (zero overhead solid obstructions!)
            JumpPad(x: 320, y: 44, w: 64, launchVelocityY: 940),
            JumpPad(x: 1856, y: 44, w: 64, launchVelocityY: 940),
            JumpPad(x: 576, y: 44, w: 64, launchVelocityY: 940),
            JumpPad(x: 1600, y: 44, w: 64, launchVelocityY: 940),
            JumpPad(x: 720, y: 620, w: 64, launchVelocityY: 900),
            JumpPad(x: 1456, y: 620, w: 64, launchVelocityY: 900),
        ],
        movingPlatforms: [
            MovingPlatformDef(id: "neon-lift-w", startX: 556, startY: 160, endX: 556, endY: 760, w: 100, h: 14, period: 6.8, phaseOffset: 0),
            MovingPlatformDef(id: "neon-lift-e", startX: 1584, startY: 760, endX: 1584, endY: 160, w: 100, h: 14, period: 6.8, phaseOffset: 0),
            MovingPlatformDef(id: "neon-lift-c", startX: 600, startY: 500, endX: 1520, endY: 500, w: 120, h: 14, period: 7.5, phaseOffset: 0.25),
        ],
        barricades: [
            BarricadeDef(id: "neon-bar-w1", x: 682, y: 236, w: 26, h: 98),
            BarricadeDef(id: "neon-bar-e1", x: 1532, y: 236, w: 26, h: 98),
            BarricadeDef(id: "neon-bar-w2", x: 842, y: 620, w: 26, h: 98),
            BarricadeDef(id: "neon-bar-e2", x: 1372, y: 620, w: 26, h: 98),
        ],
        pickupSpawns: [
            PickupSpawnPoint(x: 1120, y: 288),
            PickupSpawnPoint(x: 1120, y: 672),
            PickupSpawnPoint(x: 1120, y: 1056),
            PickupSpawnPoint(x: 360, y: 672),
            PickupSpawnPoint(x: 1880, y: 672),
        ],
        chokeZones: [
            ChokeZone(rect: Rect2D(x: 780, y: 1004, w: 680, h: 148), name: "OVERCLOCK CROWN", level: 6),
            ChokeZone(rect: Rect2D(x: 840, y: 620, w: 560, h: 166), name: "PLASMA CORE", level: 4),
            ChokeZone(rect: Rect2D(x: 680, y: 236, w: 880, h: 166), name: "REACTOR VAULT", level: 2),
        ],
        spawns: [
            SpawnPoint(x: 140, y: 290, facing: 1, level: 2),
            SpawnPoint(x: 2100, y: 290, facing: -1, level: 2),
            SpawnPoint(x: 1120, y: 290, facing: 1, level: 2),
            SpawnPoint(x: 150, y: 482, facing: 1, level: 3),
            SpawnPoint(x: 2090, y: 482, facing: -1, level: 3),
            SpawnPoint(x: 360, y: 674, facing: 1, level: 4),
            SpawnPoint(x: 1880, y: 674, facing: -1, level: 4),
            SpawnPoint(x: 1120, y: 674, facing: -1, level: 4),
            SpawnPoint(x: 390, y: 1058, facing: 1, level: 6),
            SpawnPoint(x: 1850, y: 1058, facing: -1, level: 6),
        ]
    )

    // MARK: - Map 2: CANOPY SANCTUARY (2240×1320 • 6-Tier Colossal World-Tree)
    // Organic rainforest canopy: Sweeping asymmetric treehouse branches, Root Cavern,
    // hanging vine bridges, 6 bouncy giant mushrooms, timber lifts & thorn-wood barricades.

    public static let canopySanctuary = ArenaMap(
        id: .canopySanctuary,
        name: "Canopy Sanctuary",
        subtitle: "6-Tier World-Tree • Giant Mushrooms & Vine Bridges",
        theme: .nature,
        width: W,
        height: H,
        solids: standardBorders + [
            // Tier 1: Mossy Root Cavern Mounds
            SolidBlock(x: 28, y: 44, w: 280, h: 52, kind: .stone),
            SolidBlock(x: 1932, y: 44, w: 280, h: 52, kind: .stone),
            SolidBlock(x: 940, y: 44, w: 360, h: 64, kind: .fortress),

            // Tier 2 (topY = 236): Asymmetric Heavy Root Boughs
            SolidBlock(x: 240, y: 210, w: 460, h: 26, kind: .stone),
            SolidBlock(x: 1540, y: 210, w: 460, h: 26, kind: .stone),
            SolidBlock(x: 920, y: 210, w: 400, h: 26, kind: .fortress),

            // Tier 3 (topY = 428): Hollow Trunk Chambers (Left & Right Great Branches)
            SolidBlock(x: 28, y: 402, w: 340, h: 26, kind: .stone),
            SolidBlock(x: 1872, y: 402, w: 340, h: 26, kind: .stone),
            SolidBlock(x: 620, y: 402, w: 420, h: 26, kind: .fortress),
            SolidBlock(x: 1200, y: 402, w: 420, h: 26, kind: .fortress),
            // Twin Great Tree Trunk Pillars framing central hollow
            SolidBlock(x: 620, y: 526, w: 32, h: 68, kind: .chokePillar),
            SolidBlock(x: 1588, y: 526, w: 32, h: 68, kind: .chokePillar),

            // Tier 4 (topY = 620): Giant Treehouse Canopy Deck
            SolidBlock(x: 340, y: 594, w: 500, h: 26, kind: .steel),
            SolidBlock(x: 1400, y: 594, w: 500, h: 26, kind: .steel),
            SolidBlock(x: 980, y: 594, w: 280, h: 26, kind: .fortress),

            // Tier 5 (topY = 812): Upper Sunlit Boughs & Bird-Nest Perches
            SolidBlock(x: 28, y: 786, w: 300, h: 26, kind: .stone),
            SolidBlock(x: 1912, y: 786, w: 300, h: 26, kind: .stone),
            SolidBlock(x: 720, y: 786, w: 800, h: 26, kind: .fortress),
            // Canopy arch beams
            SolidBlock(x: 720, y: 910, w: 30, h: 68, kind: .chokePillar),
            SolidBlock(x: 1490, y: 910, w: 30, h: 68, kind: .chokePillar),

            // Tier 6 (topY = 1004): Crown Sanctuary Platform + Branch Canopy Roof
            SolidBlock(x: 240, y: 978, w: 320, h: 26, kind: .steel),
            SolidBlock(x: 1680, y: 978, w: 320, h: 26, kind: .steel),
            SolidBlock(x: 840, y: 978, w: 560, h: 26, kind: .fortress),
            SolidBlock(x: 960, y: 1160, w: 320, h: 32, kind: .chokeBeam),
        ],
        oneWayPlatforms: [
            // Tier 2 vine bridges (topY = 236)
            OneWayPlatform(x: 28, y: 224, w: 212),
            OneWayPlatform(x: 700, y: 224, w: 220),
            OneWayPlatform(x: 1320, y: 224, w: 220),
            OneWayPlatform(x: 2000, y: 224, w: 212),

            // Tier 3 vine bridges (topY = 428)
            OneWayPlatform(x: 368, y: 416, w: 252),
            OneWayPlatform(x: 1040, y: 416, w: 160),
            OneWayPlatform(x: 1620, y: 416, w: 252),

            // Tier 4 vine bridges (topY = 620)
            OneWayPlatform(x: 28, y: 608, w: 312),
            OneWayPlatform(x: 840, y: 608, w: 140),
            OneWayPlatform(x: 1260, y: 608, w: 140),
            OneWayPlatform(x: 1900, y: 608, w: 312),

            // Tier 5 vine bridges (topY = 812)
            OneWayPlatform(x: 328, y: 800, w: 392),
            OneWayPlatform(x: 1520, y: 800, w: 392),

            // Tier 6 vine bridges (topY = 1004)
            OneWayPlatform(x: 28, y: 992, w: 212),
            OneWayPlatform(x: 560, y: 992, w: 280),
            OneWayPlatform(x: 1400, y: 992, w: 280),
            OneWayPlatform(x: 2000, y: 992, w: 212),

            // Stepping branches
            OneWayPlatform(x: 500, y: 128, w: 160),
            OneWayPlatform(x: 1580, y: 128, w: 160),
            OneWayPlatform(x: 1040, y: 900, w: 160),
        ],
        jumpPads: [
            // Bouncy giant red jungle mushrooms in completely open clearings!
            JumpPad(x: 100, y: 96, w: 68, launchVelocityY: 950),
            JumpPad(x: 2072, y: 96, w: 68, launchVelocityY: 950),
            JumpPad(x: 774, y: 44, w: 68, launchVelocityY: 940),
            JumpPad(x: 1398, y: 44, w: 68, launchVelocityY: 940),
            JumpPad(x: 440, y: 620, w: 64, launchVelocityY: 910),
            JumpPad(x: 1736, y: 620, w: 64, launchVelocityY: 910),
        ],
        movingPlatforms: [
            MovingPlatformDef(id: "nature-pulley-w", startX: 380, startY: 636, endX: 380, endY: 956, w: 100, h: 14, period: 6.4, phaseOffset: 0),
            MovingPlatformDef(id: "nature-pulley-e", startX: 1760, startY: 956, endX: 1760, endY: 636, w: 100, h: 14, period: 6.4, phaseOffset: 0),
            MovingPlatformDef(id: "nature-gondola", startX: 600, startY: 1110, endX: 1520, endY: 1110, w: 120, h: 14, period: 8.0, phaseOffset: 0.3),
        ],
        barricades: [
            BarricadeDef(id: "nature-bar-w1", x: 622, y: 428, w: 26, h: 98),
            BarricadeDef(id: "nature-bar-e1", x: 1590, y: 428, w: 26, h: 98),
            BarricadeDef(id: "nature-bar-w2", x: 722, y: 812, w: 26, h: 98),
            BarricadeDef(id: "nature-bar-e2", x: 1492, y: 812, w: 26, h: 98),
        ],
        pickupSpawns: [
            PickupSpawnPoint(x: 1120, y: 156),
            PickupSpawnPoint(x: 1120, y: 672),
            PickupSpawnPoint(x: 1120, y: 1056),
            PickupSpawnPoint(x: 560, y: 672),
            PickupSpawnPoint(x: 1680, y: 672),
        ],
        chokeZones: [
            ChokeZone(rect: Rect2D(x: 840, y: 1004, w: 560, h: 156), name: "SUNLIT CROWN", level: 6),
            ChokeZone(rect: Rect2D(x: 720, y: 812, w: 800, h: 166), name: "GREAT TREEHOUSE", level: 5),
            ChokeZone(rect: Rect2D(x: 620, y: 428, w: 1000, h: 166), name: "HOLLOW TRUNK", level: 3),
        ],
        spawns: [
            SpawnPoint(x: 420, y: 290, facing: 1, level: 2),
            SpawnPoint(x: 1820, y: 290, facing: -1, level: 2),
            SpawnPoint(x: 1120, y: 290, facing: 1, level: 2),
            SpawnPoint(x: 180, y: 482, facing: 1, level: 3),
            SpawnPoint(x: 2060, y: 482, facing: -1, level: 3),
            SpawnPoint(x: 560, y: 674, facing: 1, level: 4),
            SpawnPoint(x: 1680, y: 674, facing: -1, level: 4),
            SpawnPoint(x: 1120, y: 866, facing: 1, level: 5),
            SpawnPoint(x: 380, y: 1058, facing: 1, level: 6),
            SpawnPoint(x: 1860, y: 1058, facing: -1, level: 6),
        ]
    )

    // MARK: - Map 3: SKYLINE METRO (2240×1320 • 6-Tier Downtown Transit District)
    // Twin glass skyscrapers flanking a sprawling Elevated Express Metro Viaduct,
    // high-speed moving Commuter Train, Underground Subway Tunnel, and Rooftop Helipads!

    public static let skylineMetro = ArenaMap(
        id: .skylineMetro,
        name: "Skyline Metro",
        subtitle: "6-Tier Transit City • Express Train & Twin Towers",
        theme: .metro,
        width: W,
        height: H,
        solids: standardBorders + [
            // Tier 1: Underground Subway Station Platforms
            SolidBlock(x: 28, y: 44, w: 540, h: 48, kind: .stone),
            SolidBlock(x: 1672, y: 44, w: 540, h: 48, kind: .stone),
            SolidBlock(x: 860, y: 44, w: 520, h: 48, kind: .steel),

            // Tier 2 (topY = 236): Street-Level Overpass + Tower Lobbies
            SolidBlock(x: 28, y: 210, w: 480, h: 26, kind: .fortress),
            SolidBlock(x: 1732, y: 210, w: 480, h: 26, kind: .fortress),
            SolidBlock(x: 760, y: 210, w: 720, h: 26, kind: .stone),
            // Tower lobby structural columns
            SolidBlock(x: 478, y: 334, w: 30, h: 68, kind: .chokePillar),
            SolidBlock(x: 1732, y: 334, w: 30, h: 68, kind: .chokePillar),

            // Tier 3 (topY = 428): Elevated Metro Viaduct Deck (Express Train runs above!)
            SolidBlock(x: 28, y: 402, w: 480, h: 26, kind: .steel),
            SolidBlock(x: 1732, y: 402, w: 480, h: 26, kind: .steel),
            SolidBlock(x: 780, y: 402, w: 680, h: 26, kind: .steel),

            // Tier 4 (topY = 620): Mid-Rise Office Floors & Central Transit Hub
            SolidBlock(x: 28, y: 594, w: 440, h: 26, kind: .fortress),
            SolidBlock(x: 1772, y: 594, w: 440, h: 26, kind: .fortress),
            SolidBlock(x: 820, y: 594, w: 600, h: 26, kind: .fortress),
            SolidBlock(x: 820, y: 718, w: 30, h: 68, kind: .chokePillar),
            SolidBlock(x: 1390, y: 718, w: 30, h: 68, kind: .chokePillar),

            // Tier 5 (topY = 812): Glass Skybridge & Executive Suites
            SolidBlock(x: 28, y: 786, w: 420, h: 26, kind: .fortress),
            SolidBlock(x: 1792, y: 786, w: 420, h: 26, kind: .fortress),
            SolidBlock(x: 820, y: 786, w: 600, h: 26, kind: .steel),

            // Tier 6 (topY = 1004): Twin Rooftop Helipads + Crane Sky-Beam
            SolidBlock(x: 68, y: 978, w: 420, h: 26, kind: .steel),
            SolidBlock(x: 1752, y: 978, w: 420, h: 26, kind: .steel),
            SolidBlock(x: 880, y: 978, w: 480, h: 26, kind: .chokeBeam),
            SolidBlock(x: 940, y: 1168, w: 360, h: 28, kind: .chokeBeam),
        ],
        oneWayPlatforms: [
            // Tier 2 (topY = 236)
            OneWayPlatform(x: 508, y: 224, w: 252),
            OneWayPlatform(x: 1480, y: 224, w: 252),

            // Tier 3 (topY = 428)
            OneWayPlatform(x: 508, y: 416, w: 272),
            OneWayPlatform(x: 1460, y: 416, w: 272),

            // Tier 4 (topY = 620)
            OneWayPlatform(x: 468, y: 608, w: 352),
            OneWayPlatform(x: 1420, y: 608, w: 352),

            // Tier 5 (topY = 812)
            OneWayPlatform(x: 448, y: 800, w: 372),
            OneWayPlatform(x: 1420, y: 800, w: 372),

            // Tier 6 (topY = 1004)
            OneWayPlatform(x: 488, y: 992, w: 392),
            OneWayPlatform(x: 1360, y: 992, w: 392),

            // Fire-escape staircases
            OneWayPlatform(x: 600, y: 132, w: 140),
            OneWayPlatform(x: 1500, y: 132, w: 140),
            OneWayPlatform(x: 600, y: 514, w: 150),
            OneWayPlatform(x: 1490, y: 514, w: 150),
            OneWayPlatform(x: 600, y: 900, w: 150),
            OneWayPlatform(x: 1490, y: 900, w: 150),
        ],
        jumpPads: [
            // Subway street-vent air shafts (clear vertical shafts all the way up!)
            JumpPad(x: 614, y: 44, w: 66, launchVelocityY: 940),
            JumpPad(x: 1560, y: 44, w: 66, launchVelocityY: 940),
            JumpPad(x: 540, y: 428, w: 64, launchVelocityY: 910),
            JumpPad(x: 1636, y: 428, w: 64, launchVelocityY: 910),
            JumpPad(x: 620, y: 812, w: 64, launchVelocityY: 880),
            JumpPad(x: 1556, y: 812, w: 64, launchVelocityY: 880),
        ],
        movingPlatforms: [
            // High-speed Elevated Metro Express Train!
            MovingPlatformDef(id: "metro-train", startX: 480, startY: 468, endX: 1520, endY: 468, w: 240, h: 24, period: 6.2, phaseOffset: 0),
            // Twin Glass Skyscraper Exterior Elevators!
            MovingPlatformDef(id: "metro-elev-w", startX: 520, startY: 240, endX: 520, endY: 960, w: 96, h: 14, period: 6.8, phaseOffset: 0.1),
            MovingPlatformDef(id: "metro-elev-e", startX: 1624, startY: 960, endX: 1624, endY: 240, w: 96, h: 14, period: 6.8, phaseOffset: 0.1),
        ],
        barricades: [
            BarricadeDef(id: "metro-bar-w1", x: 480, y: 236, w: 26, h: 98),
            BarricadeDef(id: "metro-bar-e1", x: 1734, y: 236, w: 26, h: 98),
            BarricadeDef(id: "metro-bar-w2", x: 822, y: 620, w: 26, h: 98),
            BarricadeDef(id: "metro-bar-e2", x: 1392, y: 620, w: 26, h: 98),
        ],
        pickupSpawns: [
            PickupSpawnPoint(x: 1120, y: 148),
            PickupSpawnPoint(x: 1120, y: 482),
            PickupSpawnPoint(x: 1120, y: 866),
            PickupSpawnPoint(x: 260, y: 1058),
            PickupSpawnPoint(x: 1980, y: 1058),
        ],
        chokeZones: [
            ChokeZone(rect: Rect2D(x: 880, y: 1004, w: 480, h: 164), name: "CRANE SKY-BEAM", level: 6),
            ChokeZone(rect: Rect2D(x: 820, y: 620, w: 600, h: 166), name: "TRANSIT HUB", level: 4),
            ChokeZone(rect: Rect2D(x: 780, y: 428, w: 680, h: 166), name: "METRO VIADUCT", level: 3),
        ],
        spawns: [
            SpawnPoint(x: 220, y: 146, facing: 1, level: 1),
            SpawnPoint(x: 2020, y: 146, facing: -1, level: 1),
            SpawnPoint(x: 220, y: 290, facing: 1, level: 2),
            SpawnPoint(x: 2020, y: 290, facing: -1, level: 2),
            SpawnPoint(x: 1120, y: 482, facing: 1, level: 3),
            SpawnPoint(x: 220, y: 674, facing: 1, level: 4),
            SpawnPoint(x: 2020, y: 674, facing: -1, level: 4),
            SpawnPoint(x: 1120, y: 674, facing: -1, level: 4),
            SpawnPoint(x: 260, y: 1058, facing: 1, level: 6),
            SpawnPoint(x: 1980, y: 1058, facing: -1, level: 6),
        ]
    )

    // MARK: - Map 4: SAHARA CITADEL (2240×1320 • 6-Tier Grand Stepped Ziggurat)
    // Monumental Arabian desert palace: Wide bazaar terraces stepping inward up to the
    // Golden Sun-Temple Crown, arched Souq gatehouses, oasis geysers & counterweight hoists!

    public static let saharaCitadel = ArenaMap(
        id: .saharaCitadel,
        name: "Sahara Citadel",
        subtitle: "6-Tier Desert Palace • Ziggurat & Oasis Geysers",
        theme: .sahara,
        width: W,
        height: H,
        solids: standardBorders + [
            // Tier 1: Outer Dune Terraces & Royal Courtyard
            SolidBlock(x: 28, y: 44, w: 320, h: 58, kind: .stone),
            SolidBlock(x: 1892, y: 44, w: 320, h: 58, kind: .stone),
            SolidBlock(x: 780, y: 44, w: 680, h: 58, kind: .fortress),

            // Tier 2 (topY = 236): Wide Stepped Bazaar Base with open stairwell shafts
            SolidBlock(x: 240, y: 210, w: 260, h: 26, kind: .fortress),
            SolidBlock(x: 660, y: 210, w: 160, h: 26, kind: .fortress),
            SolidBlock(x: 1420, y: 210, w: 160, h: 26, kind: .fortress),
            SolidBlock(x: 1740, y: 210, w: 260, h: 26, kind: .fortress),
            SolidBlock(x: 960, y: 210, w: 320, h: 26, kind: .stone),

            // Tier 3 (topY = 428): Arched Souq Gatehouses
            SolidBlock(x: 28, y: 402, w: 220, h: 26, kind: .stone),
            SolidBlock(x: 1992, y: 402, w: 220, h: 26, kind: .stone),
            SolidBlock(x: 420, y: 402, w: 1400, h: 26, kind: .fortress),
            // Twin Sandstone Gate Pillars
            SolidBlock(x: 420, y: 526, w: 32, h: 68, kind: .chokePillar),
            SolidBlock(x: 1788, y: 526, w: 32, h: 68, kind: .chokePillar),

            // Tier 4 (topY = 620): Royal Palace Terrace
            SolidBlock(x: 560, y: 594, w: 1120, h: 26, kind: .fortress),
            SolidBlock(x: 28, y: 594, w: 240, h: 26, kind: .steel),
            SolidBlock(x: 1972, y: 594, w: 240, h: 26, kind: .steel),
            // Inner Court Pillars
            SolidBlock(x: 740, y: 718, w: 30, h: 68, kind: .chokePillar),
            SolidBlock(x: 1470, y: 718, w: 30, h: 68, kind: .chokePillar),

            // Tier 5 (topY = 812): Minaret Ramparts
            SolidBlock(x: 740, y: 786, w: 760, h: 26, kind: .fortress),
            SolidBlock(x: 160, y: 786, w: 260, h: 26, kind: .stone),
            SolidBlock(x: 1820, y: 786, w: 260, h: 26, kind: .stone),

            // Tier 6 (topY = 1004): Golden Sun-Temple Crown
            SolidBlock(x: 840, y: 978, w: 560, h: 26, kind: .fortress),
            SolidBlock(x: 340, y: 978, w: 240, h: 26, kind: .steel),
            SolidBlock(x: 1660, y: 978, w: 240, h: 26, kind: .steel),
            SolidBlock(x: 960, y: 1156, w: 320, h: 36, kind: .chokeBeam),
        ],
        oneWayPlatforms: [
            // Tier 2 (topY = 236)
            OneWayPlatform(x: 28, y: 224, w: 212),
            OneWayPlatform(x: 500, y: 224, w: 160),
            OneWayPlatform(x: 820, y: 224, w: 140),
            OneWayPlatform(x: 1280, y: 224, w: 140),
            OneWayPlatform(x: 1580, y: 224, w: 160),
            OneWayPlatform(x: 2000, y: 224, w: 212),

            // Tier 3 (topY = 428)
            OneWayPlatform(x: 248, y: 416, w: 172),
            OneWayPlatform(x: 1820, y: 416, w: 172),

            // Tier 4 (topY = 620)
            OneWayPlatform(x: 268, y: 608, w: 292),
            OneWayPlatform(x: 1680, y: 608, w: 292),

            // Tier 5 (topY = 812)
            OneWayPlatform(x: 28, y: 800, w: 132),
            OneWayPlatform(x: 420, y: 800, w: 320),
            OneWayPlatform(x: 1500, y: 800, w: 320),
            OneWayPlatform(x: 2080, y: 800, w: 132),

            // Tier 6 (topY = 1004)
            OneWayPlatform(x: 580, y: 992, w: 260),
            OneWayPlatform(x: 1400, y: 992, w: 260),

            // Desert steps
            OneWayPlatform(x: 500, y: 132, w: 160),
            OneWayPlatform(x: 1580, y: 132, w: 160),
            OneWayPlatform(x: 1040, y: 316, w: 160),
            OneWayPlatform(x: 1040, y: 702, w: 160),
            OneWayPlatform(x: 1040, y: 896, w: 160),
        ],
        jumpPads: [
            // Oasis Water-Geyser Launchers in clear outer canyons!
            JumpPad(x: 106, y: 102, w: 66, launchVelocityY: 950),
            JumpPad(x: 2068, y: 102, w: 66, launchVelocityY: 950),
            JumpPad(x: 300, y: 428, w: 64, launchVelocityY: 920),
            JumpPad(x: 1876, y: 428, w: 64, launchVelocityY: 920),
            JumpPad(x: 610, y: 812, w: 64, launchVelocityY: 890),
            JumpPad(x: 1566, y: 812, w: 64, launchVelocityY: 890),
        ],
        movingPlatforms: [
            MovingPlatformDef(id: "sahara-hoist-w", startX: 456, startY: 444, endX: 456, endY: 956, w: 96, h: 14, period: 6.6, phaseOffset: 0),
            MovingPlatformDef(id: "sahara-hoist-e", startX: 1688, startY: 956, endX: 1688, endY: 444, w: 96, h: 14, period: 6.6, phaseOffset: 0),
        ],
        barricades: [
            BarricadeDef(id: "sahara-bar-w1", x: 422, y: 428, w: 26, h: 98),
            BarricadeDef(id: "sahara-bar-e1", x: 1790, y: 428, w: 26, h: 98),
            BarricadeDef(id: "sahara-bar-w2", x: 742, y: 620, w: 26, h: 98),
            BarricadeDef(id: "sahara-bar-e2", x: 1472, y: 620, w: 26, h: 98),
        ],
        pickupSpawns: [
            PickupSpawnPoint(x: 1120, y: 158),
            PickupSpawnPoint(x: 1120, y: 482),
            PickupSpawnPoint(x: 1120, y: 866),
            PickupSpawnPoint(x: 1120, y: 1058),
        ],
        chokeZones: [
            ChokeZone(rect: Rect2D(x: 840, y: 1004, w: 560, h: 152), name: "SUN TEMPLE CROWN", level: 6),
            ChokeZone(rect: Rect2D(x: 740, y: 620, w: 760, h: 166), name: "ROYAL TERRACE", level: 4),
            ChokeZone(rect: Rect2D(x: 420, y: 428, w: 1400, h: 166), name: "GRAND SOUQ GATE", level: 3),
        ],
        spawns: [
            SpawnPoint(x: 1120, y: 156, facing: 1, level: 1),
            SpawnPoint(x: 480, y: 290, facing: 1, level: 2),
            SpawnPoint(x: 1760, y: 290, facing: -1, level: 2),
            SpawnPoint(x: 130, y: 482, facing: 1, level: 3),
            SpawnPoint(x: 2110, y: 482, facing: -1, level: 3),
            SpawnPoint(x: 1120, y: 482, facing: -1, level: 3),
            SpawnPoint(x: 140, y: 674, facing: 1, level: 4),
            SpawnPoint(x: 2100, y: 674, facing: -1, level: 4),
            SpawnPoint(x: 460, y: 1058, facing: 1, level: 6),
            SpawnPoint(x: 1780, y: 1058, facing: -1, level: 6),
        ]
    )

    // MARK: - Map 5: SUNKEN ATLANTIS (2240×1320 • 6-Tier Abyssal Ruined Temple)
    // Split ocean-trench temple: Twin sunken marble colonnades flanking a deep central abyss,
    // broken aqueduct bridges, floating runestone ferries, and thermal hydro-vents!

    public static let sunkenAtlantis = ArenaMap(
        id: .sunkenAtlantis,
        name: "Sunken Atlantis",
        subtitle: "6-Tier Abyssal Temple • Hydro-Vents & Runestones",
        theme: .atlantis,
        width: W,
        height: H,
        solids: standardBorders + [
            // Tier 1: Sunken Amphitheater Floor Ruins
            SolidBlock(x: 28, y: 44, w: 420, h: 52, kind: .stone),
            SolidBlock(x: 1792, y: 44, w: 420, h: 52, kind: .stone),
            SolidBlock(x: 920, y: 44, w: 400, h: 52, kind: .fortress),

            // Tier 2 (topY = 236): Twin Flooded Marble Colonnades
            SolidBlock(x: 160, y: 210, w: 540, h: 26, kind: .fortress),
            SolidBlock(x: 1540, y: 210, w: 540, h: 26, kind: .fortress),
            // Sunken temple columns
            SolidBlock(x: 670, y: 334, w: 30, h: 68, kind: .chokePillar),
            SolidBlock(x: 1540, y: 334, w: 30, h: 68, kind: .chokePillar),

            // Tier 3 (topY = 428): Split Aqueduct Shoulders + Central Reef Island
            SolidBlock(x: 28, y: 402, w: 340, h: 26, kind: .stone),
            SolidBlock(x: 1872, y: 402, w: 340, h: 26, kind: .stone),
            SolidBlock(x: 840, y: 402, w: 560, h: 26, kind: .fortress),

            // Tier 4 (topY = 620): Twin Coral Galleries
            SolidBlock(x: 240, y: 594, w: 520, h: 26, kind: .fortress),
            SolidBlock(x: 1480, y: 594, w: 520, h: 26, kind: .fortress),
            SolidBlock(x: 240, y: 718, w: 30, h: 68, kind: .chokePillar),
            SolidBlock(x: 1970, y: 718, w: 30, h: 68, kind: .chokePillar),

            // Tier 5 (topY = 812): Trident Bridge & Abyssal Balconies
            SolidBlock(x: 28, y: 786, w: 340, h: 26, kind: .steel),
            SolidBlock(x: 1872, y: 786, w: 340, h: 26, kind: .steel),
            SolidBlock(x: 780, y: 786, w: 680, h: 26, kind: .fortress),

            // Tier 6 (topY = 1004): Leviathan Crown Sanctum
            SolidBlock(x: 220, y: 978, w: 360, h: 26, kind: .steel),
            SolidBlock(x: 1660, y: 978, w: 360, h: 26, kind: .steel),
            SolidBlock(x: 880, y: 978, w: 480, h: 26, kind: .fortress),
            SolidBlock(x: 940, y: 1158, w: 360, h: 34, kind: .chokeBeam),
        ],
        oneWayPlatforms: [
            // Tier 2 (topY = 236)
            OneWayPlatform(x: 28, y: 224, w: 132),
            OneWayPlatform(x: 700, y: 224, w: 840),
            OneWayPlatform(x: 2080, y: 224, w: 132),

            // Tier 3 (topY = 428)
            OneWayPlatform(x: 368, y: 416, w: 472),
            OneWayPlatform(x: 1400, y: 416, w: 472),

            // Tier 4 (topY = 620)
            OneWayPlatform(x: 28, y: 608, w: 212),
            OneWayPlatform(x: 760, y: 608, w: 720),
            OneWayPlatform(x: 2000, y: 608, w: 212),

            // Tier 5 (topY = 812)
            OneWayPlatform(x: 368, y: 800, w: 412),
            OneWayPlatform(x: 1460, y: 800, w: 412),

            // Tier 6 (topY = 1004)
            OneWayPlatform(x: 28, y: 992, w: 192),
            OneWayPlatform(x: 580, y: 992, w: 300),
            OneWayPlatform(x: 1360, y: 992, w: 300),
            OneWayPlatform(x: 2020, y: 992, w: 192),

            // Abyssal stepping stones
            OneWayPlatform(x: 1040, y: 132, w: 160),
            OneWayPlatform(x: 1040, y: 514, w: 160),
            OneWayPlatform(x: 1040, y: 896, w: 160),
        ],
        jumpPads: [
            // Thermal Hydro-Vents shooting straight up open water columns!
            JumpPad(x: 760, y: 44, w: 68, launchVelocityY: 960),
            JumpPad(x: 1412, y: 44, w: 68, launchVelocityY: 960),
            JumpPad(x: 78, y: 428, w: 64, launchVelocityY: 920),
            JumpPad(x: 2098, y: 428, w: 64, launchVelocityY: 920),
            JumpPad(x: 640, y: 812, w: 64, launchVelocityY: 890),
            JumpPad(x: 1536, y: 812, w: 64, launchVelocityY: 890),
        ],
        movingPlatforms: [
            // Floating Atlantean Runestone Ferry crossing the central abyss!
            MovingPlatformDef(id: "atlantis-ferry", startX: 800, startY: 660, endX: 1320, endY: 660, w: 120, h: 16, period: 5.8, phaseOffset: 0),
            // Twin Vertical Runestone Lifts
            MovingPlatformDef(id: "atlantis-lift-w", startX: 460, startY: 636, endX: 460, endY: 956, w: 104, h: 14, period: 6.8, phaseOffset: 0.2),
            MovingPlatformDef(id: "atlantis-lift-e", startX: 1676, startY: 956, endX: 1676, endY: 636, w: 104, h: 14, period: 6.8, phaseOffset: 0.2),
        ],
        barricades: [
            BarricadeDef(id: "atlantis-bar-w1", x: 672, y: 236, w: 26, h: 98),
            BarricadeDef(id: "atlantis-bar-e1", x: 1542, y: 236, w: 26, h: 98),
            BarricadeDef(id: "atlantis-bar-w2", x: 242, y: 620, w: 26, h: 98),
            BarricadeDef(id: "atlantis-bar-e2", x: 1972, y: 620, w: 26, h: 98),
        ],
        pickupSpawns: [
            PickupSpawnPoint(x: 1120, y: 156),
            PickupSpawnPoint(x: 1120, y: 482),
            PickupSpawnPoint(x: 1120, y: 866),
            PickupSpawnPoint(x: 1120, y: 1058),
        ],
        chokeZones: [
            ChokeZone(rect: Rect2D(x: 880, y: 1004, w: 480, h: 154), name: "LEVIATHAN CROWN", level: 6),
            ChokeZone(rect: Rect2D(x: 780, y: 812, w: 680, h: 166), name: "TRIDENT BRIDGE", level: 5),
            ChokeZone(rect: Rect2D(x: 840, y: 428, w: 560, h: 166), name: "ABYSSAL REEF", level: 3),
        ],
        spawns: [
            SpawnPoint(x: 200, y: 146, facing: 1, level: 1),
            SpawnPoint(x: 2040, y: 146, facing: -1, level: 1),
            SpawnPoint(x: 420, y: 290, facing: 1, level: 2),
            SpawnPoint(x: 1820, y: 290, facing: -1, level: 2),
            SpawnPoint(x: 1120, y: 482, facing: 1, level: 3),
            SpawnPoint(x: 500, y: 674, facing: 1, level: 4),
            SpawnPoint(x: 1740, y: 674, facing: -1, level: 4),
            SpawnPoint(x: 1120, y: 866, facing: -1, level: 5),
            SpawnPoint(x: 380, y: 1058, facing: 1, level: 6),
            SpawnPoint(x: 1860, y: 1058, facing: -1, level: 6),
        ]
    )
}
