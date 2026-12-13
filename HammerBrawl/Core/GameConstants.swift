import Foundation

public enum GameConstants {
    public static let worldWidth: Double = 2240
    public static let worldHeight: Double = 1320

    public static let maxPlayers: Int = 9
    public static let maxTeams: Int = 3
    public static let maxMultipeerDevices: Int = 8 // Apple MCSession hard limit (1 host + 7 remote peers); bots can fill up to 9
    public static let minPlayersToStart: Int = 2
    public static let maxHP: Int = 10

    public static let fixedDeltaTime: Double = 1.0 / 60.0
    public static let snapshotIntervalTicks: Int = 2 // 30 Hz network state broadcast

    // Fighter dimensions & physics (Y-up coordinate space matching SpriteKit)
    public static let playerWidth: Double = 34
    public static let playerHeight: Double = 46
    public static let moveSpeed: Double = 335
    public static let speedBoostMultiplier: Double = 1.32
    public static let groundAccel: Double = 2650
    public static let airAccel: Double = 1800
    public static let groundFriction: Double = 2250
    public static let airDrag: Double = 240
    public static let gravity: Double = -1580
    public static let maxFallSpeed: Double = -880
    public static let groundPoundFallSpeed: Double = -960
    public static let jumpVelocity: Double = 635
    public static let doubleJumpVelocity: Double = 565
    public static let wallSlideSpeed: Double = -165
    public static let wallJumpX: Double = 380
    public static let wallJumpY: Double = 590
    public static let coyoteTime: Double = 0.11
    public static let jumpBufferTime: Double = 0.12
    public static let dropThroughTime: Double = 0.24

    // Dash
    public static let dashSpeed: Double = 710
    public static let dashDuration: Double = 0.14
    public static let dashCooldown: Double = 1.0

    // Hammer combat & Charge Smash
    public static let hammerMaxChargeTime: Double = 0.65
    public static let hammerWindup: Double = 0.08
    public static let hammerActive: Double = 0.13
    public static let hammerRecovery: Double = 0.20
    public static let hammerCooldown: Double = 0.42
    public static let hammerReach: Double = 74
    public static let magmaHammerBonusReach: Double = 24
    public static let chargedBonusReach: Double = 18
    public static let hammerArcHalfAngle: Double = 1.12
    public static let hammerDamage: Int = 1 // 10 hits to die (5 hits with Elemental / Legendary weapons)
    public static let hammerKnockbackX: Double = 475
    public static let hammerKnockbackY: Double = 335
    public static let wallSlamMinSpeed: Double = 390
    public static let clashKnockback: Double = 400
    public static let hitInvulnerability: Double = 0.48
    public static let hitStun: Double = 0.16

    // Hitstop & Slow-mo K.O. juice
    public static let hitstopHit: Double = 0.048
    public static let hitstopClash: Double = 0.065
    public static let hitstopKO: Double = 0.125

    // Random Golden Weapons & Pickups (spawn dynamically in random walkable places across the arena)
    public static let pickupSpawnInterval: Double = 6.2
    public static let initialPickupDelay: Double = 3.2
    public static let maxActivePickups: Int = 3
    public static let pickupDuration: Double = 9.0
    public static let goldWeaponDuration: Double = 14.0
    public static let pickupRadius: Double = 26

    // Breakable barricades
    public static let barricadeMaxHP: Int = 2

    // Match flow
    public static let countdownSeconds: Double = 3.0

    // Multipeer service type (max 15 chars, lowercase/digits/hyphens only)
    public static let multipeerServiceType: String = "hammerbrawl"

    public struct FighterPalette: Sendable, Codable, Equatable {
        public let name: String
        public let bodyHex: String
        public let trimHex: String
        public let hammerHex: String
        public let capeHex: String
    }

    public static let palettes: [FighterPalette] = [
        FighterPalette(name: "Crimson", bodyHex: "#E63946", trimHex: "#FF9B85", hammerHex: "#FFB703", capeHex: "#9B1B30"),
        FighterPalette(name: "Cobalt", bodyHex: "#2A9DF4", trimHex: "#90E0EF", hammerHex: "#48CAE4", capeHex: "#184E77"),
        FighterPalette(name: "Emerald", bodyHex: "#2EC4B6", trimHex: "#A8F9FF", hammerHex: "#80ED99", capeHex: "#1B6B63"),
        FighterPalette(name: "Amber", bodyHex: "#F77F00", trimHex: "#FCBF49", hammerHex: "#FFE66D", capeHex: "#A64B00"),
        FighterPalette(name: "Amethyst", bodyHex: "#9B5DE5", trimHex: "#E0AAFF", hammerHex: "#C77DFF", capeHex: "#5A189A"),
        FighterPalette(name: "Magenta", bodyHex: "#F15BB5", trimHex: "#FFAFCC", hammerHex: "#FF70A6", capeHex: "#9D174D"),
        FighterPalette(name: "Lime", bodyHex: "#8AC926", trimHex: "#D9ED92", hammerHex: "#B5E48C", capeHex: "#386641"),
        FighterPalette(name: "Cyan", bodyHex: "#00BBF9", trimHex: "#A9DEF9", hammerHex: "#72EFDD", capeHex: "#005F73"),
        FighterPalette(name: "Coral", bodyHex: "#FF6B6B", trimHex: "#FFD6A5", hammerHex: "#FFA69E", capeHex: "#9E2A2B"),
    ]

    public static let teamColorSwatches: [String] = [
        "#FF4D6D", // Crimson Red
        "#38BDF8", // Sky Sapphire
        "#2EC4B6", // Emerald Teal
        "#FFD166", // Royal Gold
        "#A855F7", // Amethyst Purple
        "#FB923C", // Blaze Orange
    ]
}
