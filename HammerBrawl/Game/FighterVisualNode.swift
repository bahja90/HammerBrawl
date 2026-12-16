import SpriteKit
import UIKit

// MARK: - Breakable Barricade Visual Node

final class BarricadeVisualNode: SKNode {
    private let frameNode: SKShapeNode
    private let crossPathNode: SKShapeNode
    private let crackOverlay: SKShapeNode

    init(rect: Rect2D, theme: ArenaTheme) {
        let r = CGRect(x: rect.x, y: rect.y, width: rect.w, height: rect.h)
        frameNode = SKShapeNode(rect: r, cornerRadius: theme == .nature ? 7 : 3)

        let fillHex: String
        let strokeHex: String
        let braceHex: String
        switch theme {
        case .neon:     (fillHex, strokeHex, braceHex) = ("#4B0E4E", "#FF2A85", "#00F5FF")
        case .nature:   (fillHex, strokeHex, braceHex) = ("#4B2E1A", "#52B788", "#2B180B")
        case .metro:    (fillHex, strokeHex, braceHex) = ("#F97316", "#F8FAFC", "#1E293B")
        case .sahara:   (fillHex, strokeHex, braceHex) = ("#9C5B33", "#FFD166", "#5E2B19")
        case .atlantis: (fillHex, strokeHex, braceHex) = ("#1B5E72", "#FF6B8B", "#80FFDB")
        }

        frameNode.fillColor = UIColor(hex: fillHex)
        frameNode.strokeColor = UIColor(hex: strokeHex)
        frameNode.lineWidth = 2.2

        let cross = CGMutablePath()
        cross.move(to: CGPoint(x: r.minX + 3, y: r.minY + 4))
        cross.addLine(to: CGPoint(x: r.maxX - 3, y: r.maxY - 4))
        cross.move(to: CGPoint(x: r.maxX - 3, y: r.minY + 4))
        cross.addLine(to: CGPoint(x: r.minX + 3, y: r.maxY - 4))
        crossPathNode = SKShapeNode(path: cross)
        crossPathNode.strokeColor = UIColor(hex: braceHex)
        crossPathNode.lineWidth = 3

        let crack = CGMutablePath()
        crack.move(to: CGPoint(x: r.minX + 2, y: r.midY + 12))
        crack.addLine(to: CGPoint(x: r.midX + 4, y: r.midY))
        crack.addLine(to: CGPoint(x: r.maxX - 2, y: r.midY - 14))
        crackOverlay = SKShapeNode(path: crack)
        crackOverlay.strokeColor = UIColor(hex: "#12151E")
        crackOverlay.lineWidth = 3.2
        crackOverlay.isHidden = true

        super.init()
        zPosition = 9
        addChild(frameNode)
        addChild(crossPathNode)
        addChild(crackOverlay)
    }

    required init?(coder aDecoder: NSCoder) { fatalError() }

    func sync(hp: Int, maxHP: Int) {
        isHidden = hp <= 0
        crackOverlay.isHidden = hp >= maxHP
    }
}

// MARK: - Expressive Multi-Part 2D Heritage Brawler (Saudi, Sudanese, Egyptian, Syrian, Moroccan)

final class FighterVisualNode: SKNode {
    private let rigContainer = SKNode()
    private let capeNode = SKShapeNode()
    private let capeTrimNode = SKShapeNode()
    private let leftLeg: SKShapeNode
    private let rightLeg: SKShapeNode
    private let outfitContainer = SKNode()
    private let headContainer = SKNode()
    private let normalEyes = SKNode()
    private let rageEyes = SKNode()
    private let stunnedEyes = SKNode()
    private let headwearContainer = SKNode()
    private let crackNode: SKShapeNode
    private let dangerRing = SKShapeNode(circleOfRadius: 28)
    private let chargeRing = SKShapeNode(circleOfRadius: 24)
    private let parryShieldRing = SKShapeNode(circleOfRadius: 30)
    private let masteryHaloNode = SKShapeNode(ellipseOf: CGSize(width: 24, height: 7))
    private let reviveRingNode = SKShapeNode(circleOfRadius: 34)
    private let variantAuraNode = SKShapeNode(circleOfRadius: 24)
    private let goldAuraRing = SKShapeNode(circleOfRadius: 31)
    private let teamHaloRing = SKShapeNode(circleOfRadius: 26)
    private let hitFlashNode = SKShapeNode(rectOf: CGSize(width: 34, height: 46), cornerRadius: 11)
    private let crownHolderBadge = SKLabelNode(text: "👑")
    private let emoteBubbleNode = SKNode()
    private let emoteBubbleBg = SKShapeNode()
    private let emoteBubbleLabel = SKLabelNode()
    private var currentRenderedMaxHP: Int = 0
    private var currentEmoteText: String? = nil
    private let teamBeaconNode = SKNode()
    private let teamDiamond = SKShapeNode()
    private let teamPillBg = SKShapeNode(rectOf: CGSize(width: 72, height: 15), cornerRadius: 7.5)
    private let teamLabel = SKLabelNode()
    private let groundShadow = SKShapeNode(ellipseOf: CGSize(width: 34, height: 9))
    private let browNode = SKNode()
    private let goldCarryLight = SKLightNode()

    private let hammerPivot = SKNode()
    private let swingArcNode = SKShapeNode()
    private let hpBarNode = SKNode()
    private var hpPips: [SKShapeNode] = []
    private let nameLabel = SKLabelNode()
    private let styleBadge = SKLabelNode()
    private let localMarker = SKLabelNode(text: "▼")

    private var palette: GameConstants.FighterPalette
    private var currentStyle: FighterStyle
    private var currentHammer: HammerStyle
    private var currentGoldWeapon: GoldWeaponKind?
    private var currentTeamColorHex: String?
    private var currentTeamName: String?
    private var currentIsAlly: Bool = false
    private var lastHP: Int
    private var wasGrounded: Bool = false
    private var walkPhase: CGFloat = 0
    private var smoothClothLagX: CGFloat = 0
    private var smoothClothLagY: CGFloat = 0

    init(fighter: FighterState, isLocal: Bool) {
        self.palette = fighter.palette
        self.currentStyle = fighter.fighterStyle
        self.currentHammer = fighter.hammerStyle
        self.lastHP = fighter.hp

        let h = CGFloat(GameConstants.playerHeight)

        // Articulated legs/sandals/shoes
        leftLeg = SKShapeNode(rectOf: CGSize(width: 9, height: 11), cornerRadius: 3)
        leftLeg.lineWidth = 1.4
        leftLeg.position = CGPoint(x: -6, y: -h * 0.5 + 5.5)

        rightLeg = SKShapeNode(rectOf: CGSize(width: 9, height: 11), cornerRadius: 3)
        rightLeg.lineWidth = 1.4
        rightLeg.position = CGPoint(x: 6, y: -h * 0.5 + 5.5)

        // Battle damage scuffs (shown when HP <= 2)
        let crackPath = CGMutablePath()
        crackPath.move(to: CGPoint(x: -9, y: -4))
        crackPath.addLine(to: CGPoint(x: -2, y: -11))
        crackPath.addLine(to: CGPoint(x: 6, y: -3))
        crackPath.addLine(to: CGPoint(x: 10, y: -12))
        crackNode = SKShapeNode(path: crackPath)
        crackNode.strokeColor = UIColor(hex: "#E63946").withAlphaComponent(0.75)
        crackNode.lineWidth = 2.0
        crackNode.isHidden = true
        crackNode.zPosition = 3

        super.init()

        // Dynamic 2.5D Ground Contact Shadow
        groundShadow.fillColor = UIColor.black.withAlphaComponent(0.45)
        groundShadow.strokeColor = .clear
        groundShadow.position = CGPoint(x: 0, y: -h * 0.5 - 1.5)
        groundShadow.zPosition = -5
        addChild(groundShadow)

        // Real-time 3D golden light cast onto nearby Nano Banana normal-mapped platforms when holding a Gold Weapon!
        goldCarryLight.categoryBitMask = 1
        goldCarryLight.lightColor = UIColor(hex: "#FFD166")
        goldCarryLight.ambientColor = .clear
        goldCarryLight.falloff = 1.45
        goldCarryLight.zPosition = 32
        goldCarryLight.isEnabled = false
        addChild(goldCarryLight)

        // 1-HP Danger pulsing halo
        dangerRing.fillColor = .clear
        dangerRing.strokeColor = UIColor(hex: "#FF4D6D").withAlphaComponent(0.75)
        dangerRing.lineWidth = 2.5
        dangerRing.isHidden = true
        dangerRing.zPosition = -3
        addChild(dangerRing)

        // 24K Golden Weapon champion aura
        goldAuraRing.fillColor = UIColor(hex: "#FFD166").withAlphaComponent(0.10)
        goldAuraRing.strokeColor = UIColor(hex: "#FFD166").withAlphaComponent(0.85)
        goldAuraRing.lineWidth = 2.6
        goldAuraRing.glowWidth = 5
        goldAuraRing.isHidden = true
        goldAuraRing.zPosition = -4
        addChild(goldAuraRing)

        // Team-colored aura ring around fighter (unmistakable squad readability!)
        teamHaloRing.fillColor = .clear
        teamHaloRing.strokeColor = .white
        teamHaloRing.lineWidth = 2.2
        teamHaloRing.glowWidth = 3.5
        teamHaloRing.isHidden = true
        teamHaloRing.zPosition = -3.5
        addChild(teamHaloRing)

        // Charge Smash energy halo
        chargeRing.fillColor = UIColor(hex: "#FFB703").withAlphaComponent(0.18)
        chargeRing.strokeColor = UIColor(hex: "#FFD166")
        chargeRing.lineWidth = 2.5
        chargeRing.isHidden = true
        chargeRing.zPosition = -2
        addChild(chargeRing)

        // Perfect Dash-Parry shimmering cyan shield aura!
        parryShieldRing.fillColor = UIColor(hex: "#38BDF8").withAlphaComponent(0.16)
        parryShieldRing.strokeColor = UIColor(hex: "#E0F7FF")
        parryShieldRing.lineWidth = 2.6
        parryShieldRing.glowWidth = 5.0
        parryShieldRing.isHidden = true
        parryShieldRing.zPosition = 6
        addChild(parryShieldRing)

        // Sultan Crown Mastery floating golden halo (unlocked via free skill Mastery XP!)
        masteryHaloNode.fillColor = .clear
        masteryHaloNode.strokeColor = UIColor(hex: "#FFD166")
        masteryHaloNode.lineWidth = 2.2
        masteryHaloNode.glowWidth = 4.5
        masteryHaloNode.position = CGPoint(x: 0, y: h * 0.5 + 15)
        masteryHaloNode.isHidden = true
        masteryHaloNode.zPosition = 4.5
        rigContainer.addChild(masteryHaloNode)

        // Co-Op Wave Survival Downed Revive Beacon Ring
        reviveRingNode.fillColor = UIColor(hex: "#34D399").withAlphaComponent(0.16)
        reviveRingNode.strokeColor = UIColor(hex: "#34D399")
        reviveRingNode.lineWidth = 3.2
        reviveRingNode.glowWidth = 6.0
        reviveRingNode.isHidden = true
        reviveRingNode.zPosition = 7
        addChild(reviveRingNode)

        // Unlockable Outfit Color Variant subtle rim aura
        variantAuraNode.fillColor = .clear
        variantAuraNode.lineWidth = 2.0
        variantAuraNode.isHidden = true
        variantAuraNode.zPosition = -2.5
        addChild(variantAuraNode)

        // Flowing Bisht / Shal / Hood cape behind body
        capeNode.lineWidth = 1.4
        capeNode.zPosition = -1
        rigContainer.addChild(capeNode)
        capeTrimNode.fillColor = .clear
        capeTrimNode.lineWidth = 2.2
        capeTrimNode.zPosition = -0.8
        rigContainer.addChild(capeTrimNode)

        addChild(rigContainer)
        rigContainer.addChild(leftLeg)
        rigContainer.addChild(rightLeg)
        rigContainer.addChild(outfitContainer)
        rigContainer.addChild(headContainer)
        rigContainer.addChild(normalEyes)
        rigContainer.addChild(rageEyes)
        rigContainer.addChild(browNode)
        rigContainer.addChild(stunnedEyes)
        rigContainer.addChild(crackNode)
        rigContainer.addChild(headwearContainer)
        headContainer.zPosition = 1.5
        normalEyes.zPosition = 2.2
        rageEyes.zPosition = 2.35
        browNode.zPosition = 2.45
        stunnedEyes.zPosition = 2.2
        headwearContainer.zPosition = 2.8

        // 2.5D Sculpted Volume Rim-Light & Shadow Overlay (gives every traditional outfit 3D depth!)
        let rimHighlight = SKShapeNode(rect: CGRect(x: -14, y: -15, width: 7, height: 24), cornerRadius: 3)
        rimHighlight.fillColor = UIColor.white.withAlphaComponent(0.14)
        rimHighlight.strokeColor = .clear
        rimHighlight.zPosition = 1.25
        rigContainer.addChild(rimHighlight)

        let bodyBottomShade = SKShapeNode(rect: CGRect(x: -15, y: -18, width: 30, height: 8), cornerRadius: 3)
        bodyBottomShade.fillColor = UIColor.black.withAlphaComponent(0.22)
        bodyBottomShade.strokeColor = .clear
        bodyBottomShade.zPosition = 1.25
        rigContainer.addChild(bodyBottomShade)

        // Expressive lively eyes + fierce battle brows
        for (idx, eyeX) in [-3.5, 5.5].enumerated() {
            let white = SKShapeNode(circleOfRadius: 2.9)
            white.fillColor = .white
            white.strokeColor = UIColor.black.withAlphaComponent(0.25)
            white.lineWidth = 0.6
            white.position = CGPoint(x: eyeX, y: 12.5)
            normalEyes.addChild(white)

            let pupil = SKShapeNode(circleOfRadius: 1.55)
            pupil.fillColor = UIColor(hex: "#141418")
            pupil.strokeColor = .clear
            pupil.position = CGPoint(x: eyeX + 0.7, y: 12.5)
            normalEyes.addChild(pupil)

            let eyeSpark = SKShapeNode(circleOfRadius: 0.65)
            eyeSpark.fillColor = .white
            eyeSpark.strokeColor = .clear
            eyeSpark.position = CGPoint(x: eyeX + 1.2, y: 13.3)
            normalEyes.addChild(eyeSpark)

            let brow = SKShapeNode(rectOf: CGSize(width: 5.8, height: 1.8), cornerRadius: 0.9)
            brow.fillColor = UIColor(hex: "#1A120E")
            brow.strokeColor = .clear
            brow.position = CGPoint(x: eyeX, y: 16.0)
            brow.zRotation = idx == 0 ? -0.18 : 0.22
            browNode.addChild(brow)

            let xEye = SKLabelNode(text: "×")
            xEye.fontName = "AvenirNext-Heavy"
            xEye.fontSize = 10
            xEye.fontColor = UIColor(hex: "#1A1A22")
            xEye.position = CGPoint(x: eyeX, y: 9.2)
            stunnedEyes.addChild(xEye)

            // Glowing golden Rage / Ultimate eyes!
            let glowEye = SKShapeNode(circleOfRadius: 2.6)
            glowEye.fillColor = UIColor(hex: "#FFF3B0")
            glowEye.strokeColor = UIColor(hex: "#FFD166")
            glowEye.lineWidth = 1.0
            glowEye.glowWidth = 4.0
            glowEye.position = CGPoint(x: eyeX + 0.4, y: 12.5)
            rageEyes.addChild(glowEye)
        }
        stunnedEyes.isHidden = true
        rageEyes.isHidden = true

        rebuildCulturalOutfit(style: fighter.fighterStyle)
        rebuildHammer(style: fighter.hammerStyle, fighterStyle: fighter.fighterStyle)
        addChild(hammerPivot)

        // Luminous swing arc
        swingArcNode.fillColor = UIColor(hex: palette.hammerHex).withAlphaComponent(0.34)
        swingArcNode.strokeColor = UIColor(hex: palette.hammerHex).withAlphaComponent(0.95)
        swingArcNode.lineWidth = 3.2
        swingArcNode.isHidden = true
        swingArcNode.zPosition = -1
        addChild(swingArcNode)

        // Floating Dynamic Segmented HP Bar (supports 4 / 10 / 15 / Boss HP presets!)
        hpBarNode.position = CGPoint(x: 0, y: h * 0.5 + 27)
        addChild(hpBarNode)
        rebuildHPBar(maxHP: fighter.maxHP)

        // Crisp white impact flash silhouette (flashes briefly when struck!)
        hitFlashNode.fillColor = UIColor.white.withAlphaComponent(0.75)
        hitFlashNode.strokeColor = .clear
        hitFlashNode.zPosition = 5.5
        hitFlashNode.isHidden = true
        rigContainer.addChild(hitFlashNode)

        // Hovering Crown badge for King of the Crown holder
        crownHolderBadge.fontSize = 20
        crownHolderBadge.position = CGPoint(x: 0, y: h * 0.5 + 58)
        crownHolderBadge.zPosition = 12
        crownHolderBadge.isHidden = true
        addChild(crownHolderBadge)

        // Floating animated Emote / Battle-Cry speech bubble
        emoteBubbleBg.fillColor = UIColor(hex: "#0D111E").withAlphaComponent(0.92)
        emoteBubbleBg.strokeColor = UIColor(hex: "#FFD166")
        emoteBubbleBg.lineWidth = 1.6
        emoteBubbleLabel.fontName = "AvenirNext-Heavy"
        emoteBubbleLabel.fontSize = 10.5
        emoteBubbleLabel.fontColor = UIColor(hex: "#FFF3B0")
        emoteBubbleLabel.verticalAlignmentMode = .center
        emoteBubbleNode.addChild(emoteBubbleBg)
        emoteBubbleNode.addChild(emoteBubbleLabel)
        emoteBubbleNode.position = CGPoint(x: 0, y: h * 0.5 + 78)
        emoteBubbleNode.zPosition = 16
        emoteBubbleNode.isHidden = true
        addChild(emoteBubbleNode)

        nameLabel.text = fighter.name
        nameLabel.fontName = "AvenirNext-Heavy"
        nameLabel.fontSize = 11.5
        nameLabel.fontColor = .white.withAlphaComponent(0.96)
        nameLabel.position = CGPoint(x: 0, y: h * 0.5 + 35)
        addChild(nameLabel)

        styleBadge.text = "\(fighter.fighterStyle.flag) \(fighter.fighterStyle.displayName.uppercased())"
        styleBadge.fontName = "AvenirNext-Bold"
        styleBadge.fontSize = 8.5
        styleBadge.fontColor = UIColor(hex: palette.trimHex)
        styleBadge.position = CGPoint(x: 0, y: h * 0.5 + 46)
        addChild(styleBadge)

        localMarker.fontName = "AvenirNext-Heavy"
        localMarker.fontSize = 11
        localMarker.fontColor = UIColor(hex: "#FFD166")
        localMarker.position = CGPoint(x: 0, y: h * 0.5 + 56)
        localMarker.isHidden = !isLocal
        addChild(localMarker)

        // Floating Hovering Team Emblem + Team Name Pill directly above fighter's head!
        let dPath = CGMutablePath()
        dPath.move(to: CGPoint(x: 0, y: 17))
        dPath.addLine(to: CGPoint(x: 7, y: 9.5))
        dPath.addLine(to: CGPoint(x: 0, y: 2))
        dPath.addLine(to: CGPoint(x: -7, y: 9.5))
        dPath.closeSubpath()
        teamDiamond.path = dPath
        teamDiamond.strokeColor = .white
        teamDiamond.lineWidth = 1.4
        teamDiamond.glowWidth = 3.5
        teamBeaconNode.addChild(teamDiamond)

        teamPillBg.lineWidth = 1.4
        teamPillBg.position = CGPoint(x: 0, y: -6)
        teamBeaconNode.addChild(teamPillBg)

        teamLabel.fontName = "AvenirNext-Heavy"
        teamLabel.fontSize = 8.5
        teamLabel.fontColor = .white
        teamLabel.verticalAlignmentMode = .center
        teamLabel.position = CGPoint(x: 0, y: -6)
        teamBeaconNode.addChild(teamLabel)

        teamBeaconNode.position = CGPoint(x: 0, y: h * 0.5 + 68)
        teamBeaconNode.zPosition = 8
        teamBeaconNode.isHidden = true
        addChild(teamBeaconNode)

        position = CGPoint(x: fighter.x, y: fighter.y)
        updateHPPips(hp: fighter.hp)
    }

    required init?(coder aDecoder: NSCoder) { fatalError() }

    private enum HeadwearKind {
        case shimaghRed
        case ghutraWhite(tassel: Bool)
        case keffiyehBlack
        case immaTallWhite
        case massarOmani
        case mushaddahYemeni
        case tarbooshCrimson(goldRim: Bool)
        case chechiaRound(color: String)
        case labbadehLebanese
        case hawliDesert
        case koofiyadCap(color: String, trim: String)
    }

    private enum GarmentKind {
        case thobeBisht(thobe: String, bisht: String, trim: String)
        case dishdashaKhanjar
        case maawisJambiya
        case jalabiyaSidiriya
        case galabeyaStriped(robe: String, sash: String)
        case vestAndSash(shirt: String, vest: String, sash: String, trim: String)
        case tatreezThobe
        case djellabaSfifa(robe: String, sfifa: String)
        case burnousCloak(tunic: String, cloak: String, trim: String)
        case darraaRobe(robe: String, embroidery: String)
        case macawiisWrap(shirt: String, wrap: String, stripe: String)
    }

    private func outfitSpec(for style: FighterStyle) -> (skin: String, head: HeadwearKind, body: GarmentKind, cape: String, capeTrim: String, shoe: String, shoeTrim: String) {
        switch style {
        // Gulf & Arabian Peninsula
        case .saudi:
            return ("#D8A47F", .shimaghRed, .thobeBisht(thobe: "#F8F9FA", bisht: "#261C17", trim: "#E6B800"), "#261C17", "#FFD166", "#5C3A21", "#D4A017")
        case .emirati:
            return ("#D5A07A", .ghutraWhite(tassel: true), .thobeBisht(thobe: "#FFFFFF", bisht: "#1B2845", trim: "#FFD166"), "#1B2845", "#FFD166", "#4A3122", "#E6B800")
        case .kuwaiti:
            return ("#D9A782", .ghutraWhite(tassel: false), .thobeBisht(thobe: "#FAF9F6", bisht: "#2F3640", trim: "#E0C068"), "#2F3640", "#E0C068", "#3D2B1F", "#C8A951")
        case .qatari:
            return ("#D49F78", .ghutraWhite(tassel: false), .thobeBisht(thobe: "#FFFFFF", bisht: "#6D1B35", trim: "#FFD166"), "#6D1B35", "#FFD166", "#4B2218", "#FFD166")
        case .bahraini:
            return ("#D6A27C", .shimaghRed, .thobeBisht(thobe: "#FFFFFF", bisht: "#8C1C2B", trim: "#FFD166"), "#8C1C2B", "#FFD166", "#4E2A1A", "#E6B800")
        case .omani:
            return ("#C99269", .massarOmani, .dishdashaKhanjar, "#7B2433", "#FFD166", "#5C3A21", "#E9C46A")
        case .yemeni:
            return ("#C58C63", .mushaddahYemeni, .maawisJambiya, "#3B2820", "#E63946", "#4A2E1B", "#FFD166")

        // Levant & Mesopotamia
        case .syrian:
            return ("#E4B896", .keffiyehBlack, .vestAndSash(shirt: "#FAF8F5", vest: "#6B1D2F", sash: "#C1121F", trim: "#E9C46A"), "#581828", "#E9C46A", "#1F2430", "#E9C46A")
        case .jordanian:
            return ("#D8A682", .shimaghRed, .thobeBisht(thobe: "#F8F9FA", bisht: "#2B3A2A", trim: "#E9C46A"), "#2B3A2A", "#E9C46A", "#2C241E", "#E9C46A")
        case .palestinian:
            return ("#DFB18D", .keffiyehBlack, .tatreezThobe, "#1B1E28", "#D62828", "#2B2D42", "#D62828")
        case .lebanese:
            return ("#E6BC9A", .labbadehLebanese, .vestAndSash(shirt: "#FFFFFF", vest: "#1D3557", sash: "#D62828", trim: "#CBD5E1"), "#1D3557", "#D62828", "#2B2D42", "#CBD5E1")
        case .iraqi:
            return ("#D4A07B", .keffiyehBlack, .thobeBisht(thobe: "#CBD5E1", bisht: "#4A3222", trim: "#D4A017"), "#4A3222", "#D4A017", "#3B2820", "#D4A017")

        // Nile Valley
        case .egyptian:
            return ("#C68B59", .tarbooshCrimson(goldRim: false), .galabeyaStriped(robe: "#274C77", sash: "#E63946"), "#1D3557", "#FFD166", "#3B2820", "#FFD166")
        case .sudanese:
            return ("#6F4128", .immaTallWhite, .jalabiyaSidiriya, "#F8F9FA", "#E6B800", "#8D2B24", "#F4E3B2")

        // Maghreb / North Africa
        case .moroccan:
            return ("#CE986C", .tarbooshCrimson(goldRim: true), .djellabaSfifa(robe: "#0F6B5B", sfifa: "#FFD166"), "#0B5246", "#FFD166", "#FFD166", "#B5830A")
        case .algerian:
            return ("#D5A37D", .chechiaRound(color: "#C1121F"), .burnousCloak(tunic: "#1B6B4A", cloak: "#F8F5EE", trim: "#FFD166"), "#F8F5EE", "#FFD166", "#5C3A21", "#FFD166")
        case .tunisian:
            return ("#D7A47E", .chechiaRound(color: "#B91C1C"), .burnousCloak(tunic: "#F4EFE6", cloak: "#1B4965", trim: "#E9C46A"), "#1B4965", "#E9C46A", "#6F4E37", "#E9C46A")
        case .libyan:
            return ("#CCA07B", .chechiaRound(color: "#A4161A"), .vestAndSash(shirt: "#FFFFFF", vest: "#1B1E28", sash: "#D4A017", trim: "#FFD166"), "#FAF8F5", "#D4A017", "#3D2B1F", "#FFD166")
        case .mauritanian:
            return ("#7E4E32", .hawliDesert, .darraaRobe(robe: "#38BDF8", embroidery: "#FFFFFF"), "#0284C7", "#E0F2FE", "#4E2A1A", "#FFD166")

        // Horn of Africa & Indian Ocean
        case .somali:
            return ("#633924", .koofiyadCap(color: "#FAF8F5", trim: "#38BDF8"), .macawiisWrap(shirt: "#FFFFFF", wrap: "#0F766E", stripe: "#F59E0B"), "#0F766E", "#FFD166", "#4E2A1A", "#F59E0B")
        case .djiboutian:
            return ("#6B3E26", .koofiyadCap(color: "#E0F2FE", trim: "#2EC4B6"), .macawiisWrap(shirt: "#F8FAFC", wrap: "#1D4ED8", stripe: "#22C55E"), "#1D4ED8", "#22C55E", "#3B2820", "#E0F2FE")
        case .comorian:
            return ("#73442A", .koofiyadCap(color: "#1E3A8A", trim: "#FFD166"), .thobeBisht(thobe: "#FFFFFF", bisht: "#1E3A8A", trim: "#FFD166"), "#1E3A8A", "#FFD166", "#4A3122", "#FFD166")
        }
    }

    private func rebuildCulturalOutfit(style: FighterStyle) {
        outfitContainer.removeAllChildren()
        headContainer.removeAllChildren()
        headwearContainer.removeAllChildren()

        let w = CGFloat(GameConstants.playerWidth)
        let spec = outfitSpec(for: style)

        // Warm expressive face + heritage skin tone
        let head = SKShapeNode(circleOfRadius: 11.5)
        head.fillColor = UIColor(hex: spec.skin)
        head.strokeColor = UIColor(hex: "#2B1E18").withAlphaComponent(0.5)
        head.lineWidth = 1.4
        head.position = CGPoint(x: 0, y: 12)
        headContainer.addChild(head)

        // Expressive signature mustache / neat beard
        let stachePath = CGMutablePath()
        stachePath.move(to: CGPoint(x: -5.5, y: 7.2))
        stachePath.addQuadCurve(to: CGPoint(x: 1.5, y: 8.6), control: CGPoint(x: -1.5, y: 9.6))
        stachePath.addQuadCurve(to: CGPoint(x: 8.0, y: 7.0), control: CGPoint(x: 5.0, y: 9.6))
        let stache = SKShapeNode(path: stachePath)
        stache.strokeColor = UIColor(hex: "#1E1614")
        stache.lineWidth = (style == .syrian || style == .lebanese) ? 2.6 : 2.1
        stache.lineCap = .round
        headContainer.addChild(stache)

        // Cape & traditional shoes/sandals
        capeNode.fillColor = UIColor(hex: spec.cape)
        capeNode.strokeColor = UIColor(hex: spec.capeTrim)
        capeTrimNode.strokeColor = UIColor(hex: spec.capeTrim)
        leftLeg.fillColor = UIColor(hex: spec.shoe)
        leftLeg.strokeColor = UIColor(hex: spec.shoeTrim)
        rightLeg.fillColor = UIColor(hex: spec.shoe)
        rightLeg.strokeColor = UIColor(hex: spec.shoeTrim)

        // 1. Render Traditional Garment
        switch spec.body {
        case .thobeBisht(let thobeHex, let bishtHex, let trimHex):
            let thobe = SKShapeNode(rectOf: CGSize(width: w - 2, height: 27), cornerRadius: 7)
            thobe.fillColor = UIColor(hex: thobeHex)
            thobe.strokeColor = UIColor(hex: "#CBD5E1")
            thobe.lineWidth = 1.5
            thobe.position = CGPoint(x: 0, y: -4)
            outfitContainer.addChild(thobe)

            let placket = SKShapeNode(rectOf: CGSize(width: 4, height: 11), cornerRadius: 1)
            placket.fillColor = UIColor(hex: trimHex)
            placket.strokeColor = .clear
            placket.position = CGPoint(x: 1.5, y: 2)
            outfitContainer.addChild(placket)

            let bishtL = SKShapeNode(rect: CGRect(x: -16, y: -16, width: 9, height: 23), cornerRadius: 3)
            bishtL.fillColor = UIColor(hex: bishtHex)
            bishtL.strokeColor = UIColor(hex: trimHex)
            bishtL.lineWidth = 1.6
            outfitContainer.addChild(bishtL)

        case .dishdashaKhanjar:
            let robe = SKShapeNode(rectOf: CGSize(width: w - 1, height: 28), cornerRadius: 7)
            robe.fillColor = UIColor(hex: "#FFFFFF")
            robe.strokeColor = UIColor(hex: "#CBD5E1")
            robe.lineWidth = 1.6
            robe.position = CGPoint(x: 0, y: -4)
            outfitContainer.addChild(robe)

            // Embroidered maroon/gold belt + curved silver Omani Khanjar!
            let belt = SKShapeNode(rectOf: CGSize(width: w, height: 6), cornerRadius: 2)
            belt.fillColor = UIColor(hex: "#7B2433")
            belt.strokeColor = UIColor(hex: "#FFD166")
            belt.lineWidth = 1.2
            belt.position = CGPoint(x: 0, y: -6)
            outfitContainer.addChild(belt)

            let khanjar = CGMutablePath()
            khanjar.move(to: CGPoint(x: -2, y: -2))
            khanjar.addLine(to: CGPoint(x: 3, y: -2))
            khanjar.addQuadCurve(to: CGPoint(x: 9, y: -11), control: CGPoint(x: 3, y: -11))
            khanjar.addLine(to: CGPoint(x: -2, y: -9))
            khanjar.closeSubpath()
            let kNode = SKShapeNode(path: khanjar)
            kNode.fillColor = UIColor(hex: "#E2E8F0")
            kNode.strokeColor = UIColor(hex: "#FFD166")
            kNode.lineWidth = 1.2
            outfitContainer.addChild(kNode)

        case .maawisJambiya:
            // White upper tunic + dark vest + striped Yemeni Ma'awis + curved gold Jambiya!
            let upper = SKShapeNode(rect: CGRect(x: -16, y: -4, width: 32, height: 14), cornerRadius: 4)
            upper.fillColor = UIColor(hex: "#FAF8F5")
            upper.strokeColor = UIColor(hex: "#CBD5E1")
            upper.lineWidth = 1.3
            outfitContainer.addChild(upper)

            let vest = SKShapeNode(rect: CGRect(x: -12, y: -4, width: 24, height: 12), cornerRadius: 3)
            vest.fillColor = UIColor(hex: "#2B211B")
            vest.strokeColor = UIColor(hex: "#FFD166")
            vest.lineWidth = 1.3
            outfitContainer.addChild(vest)

            let maawis = SKShapeNode(rect: CGRect(x: -16, y: -18, width: 32, height: 15), cornerRadius: 4)
            maawis.fillColor = UIColor(hex: "#9B1B30")
            maawis.strokeColor = UIColor(hex: "#FFD166")
            maawis.lineWidth = 1.4
            outfitContainer.addChild(maawis)

            let jambiya = SKShapeNode(rectOf: CGSize(width: 11, height: 7), cornerRadius: 2)
            jambiya.fillColor = UIColor(hex: "#FFD166")
            jambiya.strokeColor = UIColor(hex: "#5C3A21")
            jambiya.lineWidth = 1.2
            jambiya.position = CGPoint(x: 2, y: -5)
            outfitContainer.addChild(jambiya)

        case .jalabiyaSidiriya:
            let jalabiya = SKShapeNode(rectOf: CGSize(width: w, height: 28), cornerRadius: 8)
            jalabiya.fillColor = UIColor(hex: "#FFFFFF")
            jalabiya.strokeColor = UIColor(hex: "#CBD5E1")
            jalabiya.lineWidth = 1.6
            jalabiya.position = CGPoint(x: 0, y: -4)
            outfitContainer.addChild(jalabiya)

            let vest = SKShapeNode(rectOf: CGSize(width: 22, height: 17), cornerRadius: 4)
            vest.fillColor = UIColor(hex: "#C99A4B")
            vest.strokeColor = UIColor(hex: "#F4E3B2")
            vest.lineWidth = 1.5
            vest.position = CGPoint(x: 0, y: -1)
            outfitContainer.addChild(vest)

            let shalPath = CGMutablePath()
            shalPath.move(to: CGPoint(x: -14, y: 6))
            shalPath.addLine(to: CGPoint(x: -6, y: 6))
            shalPath.addLine(to: CGPoint(x: 13, y: -14))
            shalPath.addLine(to: CGPoint(x: 5, y: -14))
            shalPath.closeSubpath()
            let shal = SKShapeNode(path: shalPath)
            shal.fillColor = UIColor(hex: "#FFFDF5")
            shal.strokeColor = UIColor(hex: "#E6B800")
            shal.lineWidth = 1.4
            outfitContainer.addChild(shal)

        case .galabeyaStriped(let robeHex, let sashHex):
            let gala = SKShapeNode(rectOf: CGSize(width: w - 1, height: 28), cornerRadius: 7)
            gala.fillColor = UIColor(hex: robeHex)
            gala.strokeColor = UIColor(hex: "#A3CEF1")
            gala.lineWidth = 1.6
            gala.position = CGPoint(x: 0, y: -4)
            outfitContainer.addChild(gala)

            let stripes = CGMutablePath()
            for sx in [-9.0, -3.0, 3.0, 9.0] {
                stripes.move(to: CGPoint(x: sx, y: 8))
                stripes.addLine(to: CGPoint(x: sx, y: -17))
            }
            let stripeNode = SKShapeNode(path: stripes)
            stripeNode.strokeColor = UIColor(hex: "#E7ECEF").withAlphaComponent(0.32)
            stripeNode.lineWidth = 1.5
            outfitContainer.addChild(stripeNode)

            let sash = SKShapeNode(rectOf: CGSize(width: w + 1, height: 6.5), cornerRadius: 2)
            sash.fillColor = UIColor(hex: sashHex)
            sash.strokeColor = UIColor(hex: "#FFD166")
            sash.lineWidth = 1.4
            sash.position = CGPoint(x: 0, y: -6)
            outfitContainer.addChild(sash)

        case .vestAndSash(let shirtHex, let vestHex, let sashHex, let trimHex):
            let shirt = SKShapeNode(rectOf: CGSize(width: w - 1, height: 27), cornerRadius: 7)
            shirt.fillColor = UIColor(hex: shirtHex)
            shirt.strokeColor = UIColor(hex: "#D4C5B9")
            shirt.lineWidth = 1.5
            shirt.position = CGPoint(x: 0, y: -4)
            outfitContainer.addChild(shirt)

            let vest = SKShapeNode(rectOf: CGSize(width: 24, height: 18), cornerRadius: 4)
            vest.fillColor = UIColor(hex: vestHex)
            vest.strokeColor = UIColor(hex: trimHex)
            vest.lineWidth = 1.8
            vest.position = CGPoint(x: 0, y: -1)
            outfitContainer.addChild(vest)

            let sash = SKShapeNode(rectOf: CGSize(width: w + 1, height: 6.5), cornerRadius: 2)
            sash.fillColor = UIColor(hex: sashHex)
            sash.strokeColor = UIColor(hex: trimHex)
            sash.lineWidth = 1.2
            sash.position = CGPoint(x: 0, y: -10)
            outfitContainer.addChild(sash)

        case .tatreezThobe:
            let thobe = SKShapeNode(rectOf: CGSize(width: w - 1, height: 28), cornerRadius: 7)
            thobe.fillColor = UIColor(hex: "#1E222E")
            thobe.strokeColor = UIColor(hex: "#D62828")
            thobe.lineWidth = 1.7
            thobe.position = CGPoint(x: 0, y: -4)
            outfitContainer.addChild(thobe)

            // Red & gold Palestinian Tatreez cross-stitch chest panel
            let panel = SKShapeNode(rectOf: CGSize(width: 12, height: 18), cornerRadius: 2)
            panel.fillColor = UIColor(hex: "#D62828")
            panel.strokeColor = UIColor(hex: "#FFD166")
            panel.lineWidth = 1.3
            panel.position = CGPoint(x: 1, y: -1)
            outfitContainer.addChild(panel)

        case .djellabaSfifa(let robeHex, let sfifaHex):
            let djellaba = SKShapeNode(rectOf: CGSize(width: w, height: 28), cornerRadius: 8)
            djellaba.fillColor = UIColor(hex: robeHex)
            djellaba.strokeColor = UIColor(hex: sfifaHex)
            djellaba.lineWidth = 1.8
            djellaba.position = CGPoint(x: 0, y: -4)
            outfitContainer.addChild(djellaba)

            let sfifa = SKShapeNode(rectOf: CGSize(width: 4.5, height: 24), cornerRadius: 1.5)
            sfifa.fillColor = UIColor(hex: sfifaHex)
            sfifa.strokeColor = UIColor(hex: "#B5830A")
            sfifa.lineWidth = 0.8
            sfifa.position = CGPoint(x: 1, y: -4)
            outfitContainer.addChild(sfifa)

        case .burnousCloak(let tunicHex, let cloakHex, let trimHex):
            let tunic = SKShapeNode(rectOf: CGSize(width: w - 1, height: 28), cornerRadius: 7)
            tunic.fillColor = UIColor(hex: tunicHex)
            tunic.strokeColor = UIColor(hex: trimHex)
            tunic.lineWidth = 1.6
            tunic.position = CGPoint(x: 0, y: -4)
            outfitContainer.addChild(tunic)

            // Draped North African Burnous shoulder mantle
            let mantle = SKShapeNode(rect: CGRect(x: -17, y: -14, width: 11, height: 23), cornerRadius: 4)
            mantle.fillColor = UIColor(hex: cloakHex)
            mantle.strokeColor = UIColor(hex: trimHex)
            mantle.lineWidth = 1.5
            outfitContainer.addChild(mantle)

        case .darraaRobe(let robeHex, let embHex):
            // Iconic Wide Flowing Sky-Blue Mauritanian Darra'a!
            let darraa = SKShapeNode(rectOf: CGSize(width: w + 4, height: 28), cornerRadius: 9)
            darraa.fillColor = UIColor(hex: robeHex)
            darraa.strokeColor = UIColor(hex: embHex)
            darraa.lineWidth = 1.8
            darraa.position = CGPoint(x: 0, y: -4)
            outfitContainer.addChild(darraa)

            let pocket = SKShapeNode(rectOf: CGSize(width: 12, height: 10), cornerRadius: 2)
            pocket.fillColor = UIColor(hex: embHex).withAlphaComponent(0.35)
            pocket.strokeColor = UIColor(hex: "#FFD166")
            pocket.lineWidth = 1.3
            pocket.position = CGPoint(x: 2, y: 0)
            outfitContainer.addChild(pocket)

        case .macawiisWrap(let shirtHex, let wrapHex, let stripeHex):
            let shirt = SKShapeNode(rect: CGRect(x: -16, y: -3, width: 32, height: 13), cornerRadius: 4)
            shirt.fillColor = UIColor(hex: shirtHex)
            shirt.strokeColor = UIColor(hex: "#CBD5E1")
            shirt.lineWidth = 1.3
            outfitContainer.addChild(shirt)

            let wrap = SKShapeNode(rect: CGRect(x: -16, y: -18, width: 32, height: 16), cornerRadius: 4)
            wrap.fillColor = UIColor(hex: wrapHex)
            wrap.strokeColor = UIColor(hex: stripeHex)
            wrap.lineWidth = 1.5
            outfitContainer.addChild(wrap)

            let band = SKShapeNode(rect: CGRect(x: -16, y: -12, width: 32, height: 4))
            band.fillColor = UIColor(hex: stripeHex)
            band.strokeColor = .clear
            outfitContainer.addChild(band)
        }

        // 2. Render Traditional Headwear
        switch spec.head {
        case .shimaghRed:
            addDrapedHeadscarf(baseHex: "#FFFFFF", patternHex: "#D62828", agalHex: "#111116", agalTrim: "#3A3A44", tassel: false)

        case .ghutraWhite(let tassel):
            addDrapedHeadscarf(baseHex: "#FFFFFF", patternHex: nil, agalHex: "#111116", agalTrim: "#4A4A55", tassel: tassel)

        case .keffiyehBlack:
            addDrapedHeadscarf(baseHex: "#F8F9FA", patternHex: "#1F2430", agalHex: "#111116", agalTrim: "#E9C46A", tassel: false)

        case .immaTallWhite:
            let immaBase = SKShapeNode(rectOf: CGSize(width: 28, height: 13), cornerRadius: 6)
            immaBase.fillColor = UIColor(hex: "#FFFFFF")
            immaBase.strokeColor = UIColor(hex: "#CBD5E1")
            immaBase.lineWidth = 1.6
            immaBase.position = CGPoint(x: 0, y: 22.5)
            headwearContainer.addChild(immaBase)

            let immaCrown = SKShapeNode(rectOf: CGSize(width: 24, height: 9.5), cornerRadius: 4.5)
            immaCrown.fillColor = UIColor(hex: "#F8FAFC")
            immaCrown.strokeColor = UIColor(hex: "#B8C4D4")
            immaCrown.lineWidth = 1.4
            immaCrown.position = CGPoint(x: 0, y: 29.0)
            headwearContainer.addChild(immaCrown)

        case .massarOmani:
            // Rounded richly patterned maroon & gold Omani Massar turban!
            let massar = SKShapeNode(rectOf: CGSize(width: 26, height: 13), cornerRadius: 6)
            massar.fillColor = UIColor(hex: "#8C1D35")
            massar.strokeColor = UIColor(hex: "#FFD166")
            massar.lineWidth = 1.8
            massar.position = CGPoint(x: 0, y: 22)
            headwearContainer.addChild(massar)

            let band = SKShapeNode(rectOf: CGSize(width: 24, height: 3.5), cornerRadius: 1.5)
            band.fillColor = UIColor(hex: "#FFD166")
            band.strokeColor = .clear
            band.position = CGPoint(x: 0, y: 21)
            headwearContainer.addChild(band)

        case .mushaddahYemeni:
            // Wrapped red/black/gold Yemeni Mushaddah turban
            let wrap = SKShapeNode(rectOf: CGSize(width: 27, height: 12), cornerRadius: 5.5)
            wrap.fillColor = UIColor(hex: "#B91C1C")
            wrap.strokeColor = UIColor(hex: "#FFD166")
            wrap.lineWidth = 1.6
            wrap.position = CGPoint(x: 0, y: 22)
            headwearContainer.addChild(wrap)

            let criss = CGMutablePath()
            criss.move(to: CGPoint(x: -11, y: 18)); criss.addLine(to: CGPoint(x: 11, y: 26))
            criss.move(to: CGPoint(x: 11, y: 18)); criss.addLine(to: CGPoint(x: -11, y: 26))
            let cNode = SKShapeNode(path: criss)
            cNode.strokeColor = UIColor(hex: "#111116").withAlphaComponent(0.75)
            cNode.lineWidth = 1.8
            headwearContainer.addChild(cNode)

        case .tarbooshCrimson(let goldRim):
            let fezPath = CGMutablePath()
            fezPath.move(to: CGPoint(x: -11, y: 18))
            fezPath.addLine(to: CGPoint(x: -8.8, y: 30.5))
            fezPath.addLine(to: CGPoint(x: 8.8, y: 30.5))
            fezPath.addLine(to: CGPoint(x: 11, y: 18))
            fezPath.closeSubpath()
            let fez = SKShapeNode(path: fezPath)
            fez.fillColor = UIColor(hex: goldRim ? "#D62828" : "#B91C1C")
            fez.strokeColor = UIColor(hex: goldRim ? "#FFD166" : "#FCA5A5")
            fez.lineWidth = 1.4
            headwearContainer.addChild(fez)

            let tassel = CGMutablePath()
            tassel.move(to: CGPoint(x: 0, y: 30.5))
            tassel.addQuadCurve(to: CGPoint(x: -12.5, y: 19.5), control: CGPoint(x: -11, y: 30))
            let tNode = SKShapeNode(path: tassel)
            tNode.strokeColor = UIColor(hex: "#111116")
            tNode.lineWidth = 2.5
            tNode.lineCap = .round
            headwearContainer.addChild(tNode)

        case .chechiaRound(let colorHex):
            // Iconic North African rounded crimson Chechia cap w/ black tassel
            let cap = SKShapeNode(rectOf: CGSize(width: 22, height: 10.5), cornerRadius: 5)
            cap.fillColor = UIColor(hex: colorHex)
            cap.strokeColor = UIColor(hex: "#FFD166").withAlphaComponent(0.65)
            cap.lineWidth = 1.3
            cap.position = CGPoint(x: 0, y: 21.5)
            headwearContainer.addChild(cap)

            let tassel = SKShapeNode(rect: CGRect(x: -12, y: 17, width: 2.5, height: 9), cornerRadius: 1)
            tassel.fillColor = UIColor(hex: "#111116")
            tassel.strokeColor = .clear
            headwearContainer.addChild(tassel)

        case .labbadehLebanese:
            // Classic conical Mount Lebanon felt Labbadeh cap!
            let cone = CGMutablePath()
            cone.move(to: CGPoint(x: -11, y: 18))
            cone.addQuadCurve(to: CGPoint(x: 0, y: 34), control: CGPoint(x: -8, y: 30))
            cone.addQuadCurve(to: CGPoint(x: 11, y: 18), control: CGPoint(x: 8, y: 30))
            cone.closeSubpath()
            let cap = SKShapeNode(path: cone)
            cap.fillColor = UIColor(hex: "#D6CCC2")
            cap.strokeColor = UIColor(hex: "#6B705C")
            cap.lineWidth = 1.5
            headwearContainer.addChild(cap)

        case .hawliDesert:
            // Flowing Saharan Mauritanian Hawli turban!
            let wrap = SKShapeNode(rectOf: CGSize(width: 27, height: 13), cornerRadius: 6)
            wrap.fillColor = UIColor(hex: "#0284C7")
            wrap.strokeColor = UIColor(hex: "#E0F2FE")
            wrap.lineWidth = 1.6
            wrap.position = CGPoint(x: 0, y: 22.5)
            headwearContainer.addChild(wrap)

            let tail = SKShapeNode(rect: CGRect(x: -16, y: 8, width: 6, height: 14), cornerRadius: 2)
            tail.fillColor = UIColor(hex: "#38BDF8")
            tail.strokeColor = UIColor(hex: "#E0F2FE")
            tail.lineWidth = 1
            headwearContainer.addChild(tail)

        case .koofiyadCap(let colorHex, let trimHex):
            // Embroidered Horn-of-Africa / Comorian Koofiyad skullcap
            let cap = SKShapeNode(rectOf: CGSize(width: 22, height: 10), cornerRadius: 4.5)
            cap.fillColor = UIColor(hex: colorHex)
            cap.strokeColor = UIColor(hex: trimHex)
            cap.lineWidth = 1.8
            cap.position = CGPoint(x: 0, y: 21)
            headwearContainer.addChild(cap)
        }
    }

    private func addDrapedHeadscarf(baseHex: String, patternHex: String?, agalHex: String, agalTrim: String, tassel: Bool) {
        let scarfPath = CGMutablePath()
        scarfPath.move(to: CGPoint(x: -14, y: 18))
        scarfPath.addQuadCurve(to: CGPoint(x: 14, y: 18), control: CGPoint(x: 0, y: 28))
        scarfPath.addLine(to: CGPoint(x: 16, y: 4))
        scarfPath.addLine(to: CGPoint(x: 10, y: 4))
        scarfPath.addLine(to: CGPoint(x: 9, y: 17))
        scarfPath.addLine(to: CGPoint(x: -9, y: 17))
        scarfPath.addLine(to: CGPoint(x: -11, y: 2))
        scarfPath.addLine(to: CGPoint(x: -17, y: 3))
        scarfPath.closeSubpath()
        let scarf = SKShapeNode(path: scarfPath)
        scarf.fillColor = UIColor(hex: baseHex)
        scarf.strokeColor = UIColor(hex: patternHex ?? "#CBD5E1")
        scarf.lineWidth = 1.6
        headwearContainer.addChild(scarf)

        if let pat = patternHex {
            let checkPath = CGMutablePath()
            for cx in stride(from: -13.0, through: 13.0, by: 4.5) {
                checkPath.move(to: CGPoint(x: cx, y: 17.5))
                checkPath.addLine(to: CGPoint(x: cx + 2, y: 22.5))
            }
            for cy in [6.5, 10.5, 14.5] {
                checkPath.move(to: CGPoint(x: -15.5, y: cy))
                checkPath.addLine(to: CGPoint(x: -11.0, y: cy))
                checkPath.move(to: CGPoint(x: 11.0, y: cy))
                checkPath.addLine(to: CGPoint(x: 15.0, y: cy))
            }
            let checks = SKShapeNode(path: checkPath)
            checks.strokeColor = UIColor(hex: pat)
            checks.lineWidth = 1.6
            headwearContainer.addChild(checks)
        }

        let agal = SKShapeNode(rectOf: CGSize(width: 24, height: 4.8), cornerRadius: 2.4)
        agal.fillColor = UIColor(hex: agalHex)
        agal.strokeColor = UIColor(hex: agalTrim)
        agal.lineWidth = 1.0
        agal.position = CGPoint(x: 0, y: 21.5)
        headwearContainer.addChild(agal)

        if tassel {
            // Emirati Tarkousha hanging cord
            let cord = SKShapeNode(rect: CGRect(x: -13, y: 10, width: 2.2, height: 11), cornerRadius: 1)
            cord.fillColor = UIColor(hex: "#111116")
            cord.strokeColor = .clear
            headwearContainer.addChild(cord)
        }
    }

    private func rebuildHammer(style: HammerStyle, fighterStyle: FighterStyle) {
        hammerPivot.removeAllChildren()
        let sig = fighterStyle.signatureHammer

        // Gauntlet hand matched to character's outfit trim
        let hand = SKShapeNode(circleOfRadius: 5.5)
        hand.fillColor = UIColor(hex: sig.trimHex)
        hand.strokeColor = UIColor(hex: "#181C28")
        hand.lineWidth = 1.5
        hand.position = CGPoint(x: 14, y: 0)
        hammerPivot.addChild(hand)

        // Character-matched wrapped haft + pommel cap
        let shaft = SKShapeNode(rect: CGRect(x: 4, y: -3, width: 42, height: 6), cornerRadius: 2)
        shaft.fillColor = UIColor(hex: sig.shaftHex)
        shaft.strokeColor = UIColor(hex: sig.trimHex).withAlphaComponent(0.75)
        shaft.lineWidth = 1.4
        hammerPivot.addChild(shaft)

        let pommel = SKShapeNode(circleOfRadius: 4.0)
        pommel.fillColor = UIColor(hex: sig.trimHex)
        pommel.strokeColor = UIColor(hex: "#181C28")
        pommel.lineWidth = 1.0
        pommel.position = CGPoint(x: 4, y: 0)
        hammerPivot.addChild(pommel)

        // Build bespoke outfit-matched head silhouette for .maul (Signature), or outfit-tinted variants for .magma/.rune/.anvil
        switch style {
        case .maul:
            let headFill = UIColor(hex: sig.headHex)
            let accentFill = UIColor(hex: sig.accentHex)
            let trimStroke = UIColor(hex: sig.trimHex)

            switch sig.shape {
            case .royalCrescent:
                let head = SKShapeNode(rect: CGRect(x: 39, y: -16, width: 24, height: 32), cornerRadius: 5)
                head.fillColor = headFill
                head.strokeColor = trimStroke
                head.lineWidth = 2.2
                hammerPivot.addChild(head)

                let inlay = SKShapeNode(rect: CGRect(x: 46, y: -15, width: 10, height: 30), cornerRadius: 2)
                inlay.fillColor = accentFill
                inlay.strokeColor = trimStroke
                inlay.lineWidth = 1.2
                hammerPivot.addChild(inlay)

                let crest = SKShapeNode(circleOfRadius: 4.8)
                crest.fillColor = trimStroke
                crest.strokeColor = .white.withAlphaComponent(0.8)
                crest.lineWidth = 1.0
                crest.position = CGPoint(x: 51, y: 0)
                hammerPivot.addChild(crest)

            case .falconBevel:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 38, y: -13))
                p.addLine(to: CGPoint(x: 58, y: -19))
                p.addLine(to: CGPoint(x: 66, y: -9))
                p.addLine(to: CGPoint(x: 66, y: 9))
                p.addLine(to: CGPoint(x: 58, y: 19))
                p.addLine(to: CGPoint(x: 38, y: 13))
                p.closeSubpath()
                let head = SKShapeNode(path: p)
                head.fillColor = headFill
                head.strokeColor = trimStroke
                head.lineWidth = 2.2
                hammerPivot.addChild(head)

                let wing = SKShapeNode(rect: CGRect(x: 45, y: -11, width: 13, height: 22), cornerRadius: 3)
                wing.fillColor = accentFill
                wing.strokeColor = trimStroke
                wing.lineWidth = 1.2
                hammerPivot.addChild(wing)

            case .khanjarCrest:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 39, y: -15))
                p.addQuadCurve(to: CGPoint(x: 65, y: -17), control: CGPoint(x: 52, y: -22))
                p.addLine(to: CGPoint(x: 63, y: 17))
                p.addQuadCurve(to: CGPoint(x: 39, y: 15), control: CGPoint(x: 52, y: 22))
                p.closeSubpath()
                let head = SKShapeNode(path: p)
                head.fillColor = headFill
                head.strokeColor = trimStroke
                head.lineWidth = 2.2
                hammerPivot.addChild(head)

                let dPath = CGMutablePath()
                dPath.move(to: CGPoint(x: 52, y: -9))
                dPath.addLine(to: CGPoint(x: 58, y: 0))
                dPath.addLine(to: CGPoint(x: 52, y: 9))
                dPath.addLine(to: CGPoint(x: 46, y: 0))
                dPath.closeSubpath()
                let filigree = SKShapeNode(path: dPath)
                filigree.fillColor = accentFill
                filigree.strokeColor = trimStroke
                filigree.lineWidth = 1.3
                hammerPivot.addChild(filigree)

            case .tatreezMonolith:
                let head = SKShapeNode(rect: CGRect(x: 39, y: -16, width: 24, height: 32), cornerRadius: 3)
                head.fillColor = headFill
                head.strokeColor = trimStroke
                head.lineWidth = 2.2
                hammerPivot.addChild(head)

                for dy in [-8.0, 0.0, 8.0] {
                    let diamond = CGMutablePath()
                    diamond.move(to: CGPoint(x: 51, y: dy - 4))
                    diamond.addLine(to: CGPoint(x: 57, y: dy))
                    diamond.addLine(to: CGPoint(x: 51, y: dy + 4))
                    diamond.addLine(to: CGPoint(x: 45, y: dy))
                    diamond.closeSubpath()
                    let stitch = SKShapeNode(path: diamond)
                    stitch.fillColor = accentFill
                    stitch.strokeColor = trimStroke
                    stitch.lineWidth = 0.9
                    hammerPivot.addChild(stitch)
                }

            case .pharaohObelisk:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 40, y: -12))
                p.addLine(to: CGPoint(x: 52, y: -19))
                p.addLine(to: CGPoint(x: 64, y: -12))
                p.addLine(to: CGPoint(x: 64, y: 12))
                p.addLine(to: CGPoint(x: 52, y: 19))
                p.addLine(to: CGPoint(x: 40, y: 12))
                p.closeSubpath()
                let head = SKShapeNode(path: p)
                head.fillColor = headFill
                head.strokeColor = trimStroke
                head.lineWidth = 2.2
                hammerPivot.addChild(head)

                let stripe = SKShapeNode(rect: CGRect(x: 47, y: -14, width: 10, height: 28), cornerRadius: 2)
                stripe.fillColor = accentFill
                stripe.strokeColor = trimStroke
                stripe.lineWidth = 1.2
                hammerPivot.addChild(stripe)

                let scarab = SKShapeNode(ellipseOf: CGSize(width: 8, height: 11))
                scarab.fillColor = trimStroke
                scarab.strokeColor = .white.withAlphaComponent(0.7)
                scarab.lineWidth = 1.0
                scarab.position = CGPoint(x: 52, y: 0)
                hammerPivot.addChild(scarab)

            case .zelligeStar:
                let head = SKShapeNode(rect: CGRect(x: 39, y: -16, width: 25, height: 32), cornerRadius: 7)
                head.fillColor = headFill
                head.strokeColor = trimStroke
                head.lineWidth = 2.2
                hammerPivot.addChild(head)

                let starA = SKShapeNode(rectOf: CGSize(width: 12, height: 12), cornerRadius: 1.5)
                starA.fillColor = accentFill
                starA.strokeColor = trimStroke
                starA.lineWidth = 1.2
                starA.position = CGPoint(x: 51.5, y: 0)
                hammerPivot.addChild(starA)

                let starB = SKShapeNode(rectOf: CGSize(width: 12, height: 12), cornerRadius: 1.5)
                starB.fillColor = accentFill.withAlphaComponent(0.85)
                starB.strokeColor = trimStroke
                starB.lineWidth = 1.2
                starB.zRotation = .pi * 0.25
                starB.position = CGPoint(x: 51.5, y: 0)
                hammerPivot.addChild(starB)
            }

        case .magma:
            let head = SKShapeNode(rect: CGRect(x: 39, y: -16, width: 24, height: 32), cornerRadius: 5)
            head.fillColor = UIColor(hex: sig.headHex)
            head.strokeColor = UIColor(hex: "#FF6B35")
            head.lineWidth = 2.4
            hammerPivot.addChild(head)
            let core = SKShapeNode(rect: CGRect(x: 45, y: -10, width: 12, height: 20), cornerRadius: 3)
            core.fillColor = UIColor(hex: "#FFB703")
            core.strokeColor = UIColor(hex: sig.accentHex)
            core.lineWidth = 1.5
            hammerPivot.addChild(core)

        case .rune:
            let head = SKShapeNode(rect: CGRect(x: 40, y: -16, width: 22, height: 32), cornerRadius: 6)
            head.fillColor = UIColor(hex: sig.headHex)
            head.strokeColor = UIColor(hex: sig.trimHex)
            head.lineWidth = 2.2
            hammerPivot.addChild(head)
            let rune = SKShapeNode(circleOfRadius: 5.5)
            rune.fillColor = UIColor(hex: sig.arcHex)
            rune.strokeColor = .white
            rune.lineWidth = 1.2
            rune.position = CGPoint(x: 51, y: 0)
            hammerPivot.addChild(rune)

        case .anvil:
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 38, y: -13))
            p.addLine(to: CGPoint(x: 64, y: -18))
            p.addLine(to: CGPoint(x: 68, y: 0))
            p.addLine(to: CGPoint(x: 64, y: 18))
            p.addLine(to: CGPoint(x: 38, y: 13))
            p.closeSubpath()
            let head = SKShapeNode(path: p)
            head.fillColor = UIColor(hex: sig.headHex)
            head.strokeColor = UIColor(hex: sig.trimHex)
            head.lineWidth = 2.2
            hammerPivot.addChild(head)
            let trimBar = SKShapeNode(rect: CGRect(x: 47, y: -11, width: 7, height: 22), cornerRadius: 2)
            trimBar.fillColor = UIColor(hex: sig.accentHex)
            trimBar.strokeColor = .clear
            hammerPivot.addChild(trimBar)
        }

        hammerPivot.zPosition = 4
    }

    /// Builds animated Elemental Premium Weapons (Fire, Lightning, Water, Wind, Void Gold)
    /// for both floating Arena Pickups and Equipped Fighters!
    static func makeGoldWeaponVisual(kind: GoldWeaponKind, compactPickup: Bool = false) -> SKNode {
        let root = SKNode()
        let primary = UIColor(hex: kind.primaryHex)
        let secondary = UIColor(hex: kind.secondaryHex)
        let glow = UIColor(hex: kind.glowHex)

        let offset: CGFloat = compactPickup ? -34 : 0

        switch kind {
        case .goldAxe:
            // 🔥 SOLAR INFERNO (FIRE): Molten Volcanic Battle-Axe with flickering flame core!
            let shaft = SKShapeNode(rect: CGRect(x: 4 + offset, y: -3.2, width: 52, height: 6.4), cornerRadius: 2)
            shaft.fillColor = UIColor(hex: "#3B130B")
            shaft.strokeColor = secondary
            shaft.lineWidth = 1.6
            root.addChild(shaft)

            let bladePath = CGMutablePath()
            bladePath.move(to: CGPoint(x: 40 + offset, y: -6))
            bladePath.addQuadCurve(to: CGPoint(x: 68 + offset, y: -25), control: CGPoint(x: 56 + offset, y: -24))
            bladePath.addQuadCurve(to: CGPoint(x: 75 + offset, y: 0), control: CGPoint(x: 76 + offset, y: -10))
            bladePath.addQuadCurve(to: CGPoint(x: 68 + offset, y: 25), control: CGPoint(x: 76 + offset, y: 10))
            bladePath.addQuadCurve(to: CGPoint(x: 40 + offset, y: 6), control: CGPoint(x: 56 + offset, y: 24))
            bladePath.closeSubpath()
            let blade = SKShapeNode(path: bladePath)
            blade.fillColor = primary
            blade.strokeColor = glow
            blade.lineWidth = 2.4
            blade.glowWidth = 5.0
            root.addChild(blade)

            // Animated blazing molten fire-heart
            let flameCore = SKShapeNode(ellipseOf: CGSize(width: 14, height: 22))
            flameCore.position = CGPoint(x: 58 + offset, y: 0)
            flameCore.fillColor = secondary
            flameCore.strokeColor = glow
            flameCore.lineWidth = 1.6
            flameCore.glowWidth = 4.0
            flameCore.run(.repeatForever(.sequence([
                .group([.scaleX(to: 1.18, duration: 0.16), .scaleY(to: 1.14, duration: 0.16)]),
                .group([.scaleX(to: 0.88, duration: 0.16), .scaleY(to: 0.92, duration: 0.16)]),
            ])))
            root.addChild(flameCore)

        case .goldScimitar:
            // ⚡ STORM VOLT (LIGHTNING): Electric Cyan-Violet Crackling Storm Trident!
            let shaft = SKShapeNode(rect: CGRect(x: 4 + offset, y: -2.8, width: 46, height: 5.6), cornerRadius: 2)
            shaft.fillColor = UIColor(hex: "#1E1B4B")
            shaft.strokeColor = primary
            shaft.lineWidth = 1.5
            root.addChild(shaft)

            // Twin electric prongs + center bolt spear
            let trident = CGMutablePath()
            trident.move(to: CGPoint(x: 48 + offset, y: -14))
            trident.addLine(to: CGPoint(x: 69 + offset, y: -11))
            trident.addLine(to: CGPoint(x: 56 + offset, y: -5))
            trident.addLine(to: CGPoint(x: 78 + offset, y: 0))
            trident.addLine(to: CGPoint(x: 56 + offset, y: 5))
            trident.addLine(to: CGPoint(x: 69 + offset, y: 11))
            trident.addLine(to: CGPoint(x: 48 + offset, y: 14))
            trident.closeSubpath()
            let blade = SKShapeNode(path: trident)
            blade.fillColor = primary
            blade.strokeColor = glow
            blade.lineWidth = 2.0
            blade.glowWidth = 5.5
            root.addChild(blade)

            // Animated crackling electric zig-zag arc pulsing across the prongs!
            let arcPath = CGMutablePath()
            arcPath.move(to: CGPoint(x: 24 + offset, y: -4))
            arcPath.addLine(to: CGPoint(x: 38 + offset, y: 6))
            arcPath.addLine(to: CGPoint(x: 50 + offset, y: -7))
            arcPath.addLine(to: CGPoint(x: 66 + offset, y: 5))
            let zap = SKShapeNode(path: arcPath)
            zap.strokeColor = secondary
            zap.lineWidth = 2.2
            zap.glowWidth = 4.0
            zap.run(.repeatForever(.sequence([
                .fadeAlpha(to: 1.0, duration: 0.08),
                .fadeAlpha(to: 0.15, duration: 0.09),
                .scaleY(to: -1.0, duration: 0),
                .fadeAlpha(to: 1.0, duration: 0.08),
                .fadeAlpha(to: 0.2, duration: 0.09),
                .scaleY(to: 1.0, duration: 0),
            ])))
            root.addChild(zap)

        case .goldHalberd:
            // 🌊 TIDAL ABYSS (WATER): Deep Sapphire & Aqua Wave-Crest Halberd with orbiting droplets!
            let poleLen: CGFloat = compactPickup ? 56 : 80
            let pole = SKShapeNode(rect: CGRect(x: 2 + offset, y: -2.8, width: poleLen, height: 5.6), cornerRadius: 2)
            pole.fillColor = UIColor(hex: "#0C4A6E")
            pole.strokeColor = secondary
            pole.lineWidth = 1.6
            root.addChild(pole)

            let tipX = 2 + offset + poleLen
            let spear = CGMutablePath()
            spear.move(to: CGPoint(x: tipX - 8, y: -8))
            spear.addQuadCurve(to: CGPoint(x: tipX + 22, y: 0), control: CGPoint(x: tipX + 8, y: -10))
            spear.addQuadCurve(to: CGPoint(x: tipX - 8, y: 8), control: CGPoint(x: tipX + 8, y: 10))
            spear.closeSubpath()
            let spearNode = SKShapeNode(path: spear)
            spearNode.fillColor = primary
            spearNode.strokeColor = glow
            spearNode.lineWidth = 2.0
            spearNode.glowWidth = 5.0
            root.addChild(spearNode)

            let waveWing = CGMutablePath()
            waveWing.move(to: CGPoint(x: tipX - 20, y: 3))
            waveWing.addQuadCurve(to: CGPoint(x: tipX + 4, y: 22), control: CGPoint(x: tipX - 10, y: 26))
            waveWing.addQuadCurve(to: CGPoint(x: tipX - 4, y: 3), control: CGPoint(x: tipX - 1, y: 12))
            waveWing.closeSubpath()
            let wingNode = SKShapeNode(path: waveWing)
            wingNode.fillColor = secondary
            wingNode.strokeColor = glow
            wingNode.lineWidth = 1.8
            wingNode.glowWidth = 4.0
            root.addChild(wingNode)

            // Orbiting luminous water pearls
            let orbit = SKNode()
            orbit.position = CGPoint(x: tipX - 2, y: 0)
            for k in 0..<2 {
                let drop = SKShapeNode(circleOfRadius: 3.4)
                drop.fillColor = glow
                drop.strokeColor = primary
                drop.lineWidth = 1.0
                drop.position = CGPoint(x: k == 0 ? 14 : -14, y: k == 0 ? 10 : -10)
                orbit.addChild(drop)
            }
            orbit.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 1.4)))
            root.addChild(orbit)

        case .goldMace:
            // 🌪️ EMERALD CYCLONE (WIND): Swirling Emerald & Mint Gale Scimitar with spinning wind rings!
            let hilt = SKShapeNode(rect: CGRect(x: 6 + offset, y: -3, width: 14, height: 6), cornerRadius: 2)
            hilt.fillColor = UIColor(hex: "#064E3B")
            hilt.strokeColor = secondary
            hilt.lineWidth = 1.4
            root.addChild(hilt)

            let guardBar = SKShapeNode(rect: CGRect(x: 19 + offset, y: -12, width: 4.5, height: 24), cornerRadius: 2)
            guardBar.fillColor = primary
            guardBar.strokeColor = glow
            guardBar.lineWidth = 1.3
            root.addChild(guardBar)

            let bladePath = CGMutablePath()
            bladePath.move(to: CGPoint(x: 23 + offset, y: -5))
            bladePath.addQuadCurve(to: CGPoint(x: 75 + offset, y: 16), control: CGPoint(x: 56 + offset, y: -15))
            bladePath.addQuadCurve(to: CGPoint(x: 23 + offset, y: 5), control: CGPoint(x: 52 + offset, y: 5))
            bladePath.closeSubpath()
            let blade = SKShapeNode(path: bladePath)
            blade.fillColor = primary
            blade.strokeColor = glow
            blade.lineWidth = 2.2
            blade.glowWidth = 5.0
            root.addChild(blade)

            // Swirling animated emerald wind vortex ribbon!
            let vortex = SKShapeNode(ellipseOf: CGSize(width: 26, height: 14))
            vortex.position = CGPoint(x: 50 + offset, y: 2)
            vortex.fillColor = .clear
            vortex.strokeColor = secondary
            vortex.lineWidth = 2.0
            vortex.glowWidth = 3.0
            vortex.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 0.75)))
            root.addChild(vortex)

        case .goldHammer:
            // 👑 ROYAL ECLIPSE (VOID GOLD): Obsidian-Violet & 24K Gold Gravity Great-Maul with cosmic orbit ring!
            let shaft = SKShapeNode(rect: CGRect(x: 4 + offset, y: -3.5, width: 52, height: 7), cornerRadius: 2.5)
            shaft.fillColor = UIColor(hex: "#1E1B4B")
            shaft.strokeColor = primary
            shaft.lineWidth = 1.8
            root.addChild(shaft)

            let head = SKShapeNode(rect: CGRect(x: 44 + offset, y: -21, width: 29, height: 42), cornerRadius: 6)
            head.fillColor = UIColor(hex: "#1E1B4B")
            head.strokeColor = primary
            head.lineWidth = 2.8
            head.glowWidth = 5.5
            root.addChild(head)

            let goldBand = SKShapeNode(rect: CGRect(x: 53 + offset, y: -21, width: 11, height: 42), cornerRadius: 2)
            goldBand.fillColor = primary
            goldBand.strokeColor = glow
            goldBand.lineWidth = 1.4
            root.addChild(goldBand)

            let voidGem = SKShapeNode(circleOfRadius: 6.5)
            voidGem.position = CGPoint(x: 58.5 + offset, y: 0)
            voidGem.fillColor = secondary
            voidGem.strokeColor = glow
            voidGem.lineWidth = 1.8
            voidGem.glowWidth = 4.5
            root.addChild(voidGem)

            let cosmicRing = SKShapeNode(ellipseOf: CGSize(width: 44, height: 18))
            cosmicRing.position = CGPoint(x: 58.5 + offset, y: 0)
            cosmicRing.fillColor = .clear
            cosmicRing.strokeColor = primary.withAlphaComponent(0.9)
            cosmicRing.lineWidth = 2.0
            cosmicRing.glowWidth = 3.0
            cosmicRing.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 1.5)))
            root.addChild(cosmicRing)
        }
        return root
    }

    private func rebuildActiveWeapon(hammer: HammerStyle, fighterStyle: FighterStyle, goldWeapon: GoldWeaponKind?) {
        if let gw = goldWeapon {
            hammerPivot.removeAllChildren()
            hammerPivot.addChild(Self.makeGoldWeaponVisual(kind: gw, compactPickup: false))
            hammerPivot.zPosition = 5
        } else {
            rebuildHammer(style: hammer, fighterStyle: fighterStyle)
        }
    }

    func sync(with fighter: FighterState, isLocal: Bool, team: TeamConfig? = nil, isAlly: Bool = false, hasCrown: Bool = false, dt: TimeInterval) {
        if fighter.isDowned {
            isHidden = false
            position = CGPoint(x: fighter.x, y: fighter.y)
            rigContainer.zRotation = .pi * 0.45
            rigContainer.alpha = 0.65
            reviveRingNode.isHidden = false
            reviveRingNode.setScale(0.85 + CGFloat(fighter.reviveProgress) * 0.45)
            styleBadge.text = fighter.reviveProgress > 0.05 ? "💚 REVIVING \(Int(fighter.reviveProgress * 100))%" : "🚑 STAND HERE TO REVIVE"
            styleBadge.fontColor = UIColor(hex: "#34D399")
            goldCarryLight.isEnabled = false
            goldAuraRing.isHidden = true
            return
        }
        reviveRingNode.isHidden = true

        isHidden = !fighter.isAlive
        if !fighter.isAlive {
            // Turn off carried golden light & aura immediately on K.O. so dead sites don't stay illuminated!
            goldCarryLight.isEnabled = false
            goldAuraRing.isHidden = true
            return
        }

        let styleChanged = fighter.fighterStyle != currentStyle
        if styleChanged {
            currentStyle = fighter.fighterStyle
            rebuildCulturalOutfit(style: fighter.fighterStyle)
            styleBadge.text = "\(fighter.fighterStyle.flag) \(fighter.fighterStyle.displayName.uppercased())"
        }
        if fighter.isDisconnected && fighter.reconnectGraceRemaining > 0 {
            let secs = max(1, Int(ceil(fighter.reconnectGraceRemaining)))
            styleBadge.text = "⚡ RECONNECTING (\(secs)s)"
            styleBadge.fontColor = UIColor(hex: "#38BDF8")
        } else {
            let titlePart = fighter.equippedTitle.map { " • \($0.uppercased())" } ?? ""
            let expected = "\(fighter.fighterStyle.flag) \(fighter.fighterStyle.displayName.uppercased())\(titlePart)"
            if styleBadge.text != expected {
                styleBadge.text = expected
                styleBadge.fontColor = UIColor(hex: palette.trimHex)
            }
        }
        if nameLabel.text != fighter.name {
            nameLabel.text = fighter.name
        }
        let activeGold = fighter.goldWeaponTimer > 0 ? fighter.activeGoldWeapon : nil
        if styleChanged || fighter.hammerStyle != currentHammer || activeGold != currentGoldWeapon {
            currentHammer = fighter.hammerStyle
            currentGoldWeapon = activeGold
            rebuildActiveWeapon(hammer: fighter.hammerStyle, fighterStyle: fighter.fighterStyle, goldWeapon: activeGold)
        }

        // Smooth interpolation
        let target = CGPoint(x: fighter.x, y: fighter.y)
        let dist = hypot(target.x - position.x, target.y - position.y)
        if dist > 160 {
            position = target
        } else {
            let alpha = CGFloat(min(1.0, dt * 26.0))
            position = CGPoint(
                x: position.x + (target.x - position.x) * alpha,
                y: position.y + (target.y - position.y) * alpha
            )
        }

        // Squash-and-stretch on jump/land
        if !wasGrounded && fighter.isGrounded {
            rigContainer.xScale = 1.22
            rigContainer.yScale = 0.80
        } else if wasGrounded && !fighter.isGrounded && fighter.vy > 200 {
            rigContainer.xScale = 0.84
            rigContainer.yScale = 1.18
        }
        wasGrounded = fighter.isGrounded
        rigContainer.xScale += (1.0 - rigContainer.xScale) * CGFloat(min(1.0, dt * 14.0))
        rigContainer.yScale += (1.0 - rigContainer.yScale) * CGFloat(min(1.0, dt * 14.0))

        // Facing, face/headwear orientation, dynamic cloak sway & run lean
        let facing: CGFloat = fighter.facing >= 0 ? 1 : -1
        headContainer.xScale = facing
        normalEyes.xScale = facing
        rageEyes.xScale = facing
        browNode.xScale = facing
        stunnedEyes.xScale = facing
        headwearContainer.xScale = facing
        outfitContainer.xScale = facing
        rigContainer.zRotation = CGFloat(-fighter.vx / GameConstants.moveSpeed) * 0.09

        // Dynamic cloth/cloak ribbon trailing smoothly behind horizontal & vertical velocity!
        let cloakSway = CGFloat(-fighter.vx / 480.0) * 0.24 + sin(CGFloat(CACurrentMediaTime()) * 7.5 + CGFloat(fighter.slotIndex)) * 0.05
        capeNode.zRotation = max(-0.34, min(0.34, cloakSway))
        capeTrimNode.zRotation = capeNode.zRotation
        capeNode.xScale = facing
        capeTrimNode.xScale = facing

        // Arcade Boss heroic scale boost
        let targetNodeScale: CGFloat = fighter.isBoss ? 1.18 : 1.0
        if abs(xScale - targetNodeScale) > 0.01 {
            setScale(targetNodeScale)
        }

        // Crisp white impact hit-flash when freshly hit
        if fighter.hp < lastHP {
            hitFlashNode.isHidden = false
            hitFlashNode.alpha = 0.85
            hitFlashNode.removeAllActions()
            hitFlashNode.run(.sequence([.fadeOut(withDuration: 0.10), .hide()]))
        }

        // Crown holder hovering crown animation
        crownHolderBadge.isHidden = !hasCrown
        if hasCrown {
            let bob = sin(CGFloat(CACurrentMediaTime()) * 6.5) * 3.5
            crownHolderBadge.position = CGPoint(x: 0, y: CGFloat(GameConstants.playerHeight) * 0.5 + 60 + bob)
        }

        // Live animated Emote / Victory Catchphrase speech bubble
        if let emoteText = fighter.activeEmote, fighter.emoteTimer > 0 {
            emoteBubbleNode.isHidden = false
            if emoteText != currentEmoteText {
                currentEmoteText = emoteText
                emoteBubbleLabel.text = emoteText
                let bw = max(56.0, CGFloat(emoteText.count) * 7.2 + 18.0)
                emoteBubbleBg.path = CGPath(roundedRect: CGRect(x: -bw * 0.5, y: -11, width: bw, height: 22), cornerWidth: 11, cornerHeight: 11, transform: nil)
                emoteBubbleNode.setScale(0.65)
                emoteBubbleNode.run(.scale(to: 1.0, duration: 0.16))
            }
            let bob = sin(CGFloat(CACurrentMediaTime()) * 5.0) * 2.4
            emoteBubbleNode.position = CGPoint(x: 0, y: CGFloat(GameConstants.playerHeight) * 0.5 + (hasCrown ? 84 : 74) + bob)
            emoteBubbleNode.alpha = min(1.0, CGFloat(fighter.emoteTimer) * 2.0)
        } else {
            emoteBubbleNode.isHidden = true
            currentEmoteText = nil
        }

        // Dynamic maxHP support (4 / 10 / 15 / Boss HP presets)
        if fighter.maxHP != currentRenderedMaxHP {
            rebuildHPBar(maxHP: fighter.maxHP)
            updateHPPips(hp: fighter.hp, teamColorHex: team?.colorHex)
        }

        // Dynamic Ground Contact Shadow (crisp on floor, softens & shrinks when airborne)
        groundShadow.alpha = fighter.isGrounded ? 0.52 : 0.16
        groundShadow.xScale = fighter.isGrounded ? 1.05 : 0.65
        groundShadow.yScale = fighter.isGrounded ? 1.0 : 0.65

        // Furrow brows intensely during swing or charge!
        let fierce = (fighter.swingPhase == .charging || fighter.swingPhase == .windup || fighter.swingPhase == .active)
        browNode.position.y = fierce ? -1.1 : 0.0
        browNode.isHidden = fighter.hitStunTimer > 0

        // Animated legs
        let speed = abs(fighter.vx)
        if fighter.isGrounded && speed > 22 {
            walkPhase += CGFloat(dt) * 16.0
            let stride = sin(walkPhase) * 6.5
            leftLeg.position = CGPoint(x: -5 + stride, y: -17 + max(0, cos(walkPhase) * 3))
            rightLeg.position = CGPoint(x: 5 - stride, y: -17 + max(0, -cos(walkPhase) * 3))
        } else if !fighter.isGrounded {
            leftLeg.position = CGPoint(x: -7, y: -15)
            rightLeg.position = CGPoint(x: 6, y: -13)
        } else {
            leftLeg.position = CGPoint(x: -6, y: -17)
            rightLeg.position = CGPoint(x: 6, y: -17)
        }

        // Damped spring cloth physics for Bisht / Shal / Shimagh cape trail!
        let targetLagX = max(-24.0, min(24.0, CGFloat(-fighter.vx) * 0.055))
        let targetLagY = max(-14.0, min(14.0, CGFloat(-fighter.vy) * 0.028))
        let clothAlpha = CGFloat(min(1.0, dt * 11.0))
        smoothClothLagX += (targetLagX - smoothClothLagX) * clothAlpha
        smoothClothLagY += (targetLagY - smoothClothLagY) * clothAlpha

        let flutter = sin(CGFloat(CACurrentMediaTime()) * 11.0 + CGFloat(fighter.slotIndex)) * (2.6 + min(3.8, CGFloat(speed) * 0.012))
        let capePath = CGMutablePath()
        let capeTailX = -facing * 15 + smoothClothLagX
        let capeTailY = -15 + smoothClothLagY + flutter
        capePath.move(to: CGPoint(x: -facing * 7, y: 8))
        capePath.addQuadCurve(to: CGPoint(x: capeTailX, y: capeTailY), control: CGPoint(x: -facing * 14 + smoothClothLagX * 0.45, y: -2 + smoothClothLagY * 0.4))
        capePath.addLine(to: CGPoint(x: capeTailX * 0.65, y: capeTailY - 7))
        capePath.addLine(to: CGPoint(x: -facing * 4, y: -5))
        capePath.closeSubpath()
        capeNode.path = capePath

        let trimPath = CGMutablePath()
        trimPath.move(to: CGPoint(x: -facing * 7, y: 8))
        trimPath.addQuadCurve(to: CGPoint(x: capeTailX, y: capeTailY), control: CGPoint(x: -facing * 14 + smoothClothLagX * 0.45, y: -2 + smoothClothLagY * 0.4))
        capeTrimNode.path = trimPath

        // Eyes reaction (hitstun X-eyes vs glowing 100% Rage eyes vs normal!)
        let stunned = fighter.hitStunTimer > 0
        let rageGlowing = !stunned && (fighter.rage >= 100.0 || fighter.ultimateActiveTimer > 0)
        normalEyes.isHidden = stunned || rageGlowing
        rageEyes.isHidden = !rageGlowing
        stunnedEyes.isHidden = !stunned

        // Perfect Dash-Parry brief shield glow
        parryShieldRing.isHidden = fighter.parryWindowTimer <= 0
        if fighter.parryWindowTimer > 0 {
            parryShieldRing.alpha = min(1.0, CGFloat(fighter.parryWindowTimer / 0.18))
            parryShieldRing.setScale(0.95 + 0.18 * (1.0 - CGFloat(fighter.parryWindowTimer / 0.18)))
        }

        // Mastery Cosmetic Unlock: Gold / Sultan Crown Halo + Outfit Color Variant Aura!
        masteryHaloNode.isHidden = fighter.masteryTier < .gold
        if fighter.masteryTier >= .gold {
            let bob = sin(CGFloat(CACurrentMediaTime()) * 5.0 + CGFloat(fighter.slotIndex)) * 2.0
            masteryHaloNode.position = CGPoint(x: 0, y: CGFloat(GameConstants.playerHeight) * 0.5 + 14 + bob)
            masteryHaloNode.strokeColor = fighter.masteryTier == .sultanCrown ? UIColor(hex: "#FFD166") : UIColor(hex: "#FFF3B0").withAlphaComponent(0.75)
            masteryHaloNode.glowWidth = fighter.masteryTier == .sultanCrown ? 6.0 : 2.5
        }
        if let variantTint = fighter.outfitVariant.tintHex {
            variantAuraNode.isHidden = false
            variantAuraNode.strokeColor = UIColor(hex: fighter.outfitVariant.accentHex).withAlphaComponent(0.75)
            capeNode.fillColor = UIColor(hex: variantTint)
        } else {
            variantAuraNode.isHidden = true
        }

        // Invulnerability flash
        if fighter.invulnerableTimer > 0 {
            rigContainer.alpha = (Int(fighter.invulnerableTimer * 24) % 2 == 0) ? 0.45 : 1.0
        } else {
            rigContainer.alpha = 1.0
        }

        // Low-HP danger halo (<= 2 HP) & battle cracks (<= 4 HP)
        crackNode.isHidden = fighter.hp > 4
        crackNode.alpha = fighter.hp <= 2 ? 1.0 : 0.55
        dangerRing.isHidden = fighter.hp > 2
        if fighter.hp <= 2 {
            let s = 1.0 + 0.12 * sin(CGFloat(CACurrentMediaTime()) * 10.0)
            dangerRing.setScale(s)
        }

        // Charge Smash energy aura
        if fighter.swingPhase == .charging && fighter.chargeProgress > 0.12 {
            chargeRing.isHidden = false
            chargeRing.setScale(0.75 + CGFloat(fighter.chargeProgress) * 0.65)
            chargeRing.strokeColor = fighter.chargeProgress >= 0.55 ? UIColor(hex: "#FF595E") : UIColor(hex: "#FFD166")
        } else {
            chargeRing.isHidden = true
        }

        // Elemental Weapon Aura + Real-Time Elemental 3D World Light + Visual Scale Boost
        let activeElem = fighter.goldWeaponTimer > 0 ? fighter.activeGoldWeapon : nil
        let hasGold = activeElem != nil
        goldAuraRing.isHidden = !hasGold
        goldCarryLight.isEnabled = hasGold
        if let elem = activeElem {
            let elemCol = UIColor(hex: elem.primaryHex)
            goldAuraRing.strokeColor = elemCol.withAlphaComponent(0.92)
            goldAuraRing.fillColor = elemCol.withAlphaComponent(0.12)
            goldCarryLight.lightColor = elemCol
            let pulse = 1.0 + 0.12 * sin(CGFloat(CACurrentMediaTime()) * 8.5)
            goldAuraRing.setScale(pulse)
        }
        let hammerScale: CGFloat = hasGold ? 1.18 : (fighter.magmaHammerTimer > 0 ? 1.24 : 1.0)
        hammerPivot.setScale(hammerScale)

        if fighter.hp != lastHP || team?.colorHex != currentTeamColorHex {
            lastHP = fighter.hp
            updateHPPips(hp: fighter.hp, teamColorHex: team?.colorHex)
        }

        // Hovering Team Indicator (glowing diamond + team-colored pill + halo ring — clear of localMarker!)
        if let team {
            teamBeaconNode.isHidden = false
            teamHaloRing.isHidden = false
            let bob = sin(CGFloat(CACurrentMediaTime()) * 5.0 + CGFloat(fighter.slotIndex)) * 2.8
            let beaconBaseY: CGFloat = isLocal ? 86 : 74
            teamBeaconNode.position = CGPoint(x: 0, y: CGFloat(GameConstants.playerHeight) * 0.5 + beaconBaseY + bob)

            if team.colorHex != currentTeamColorHex || team.name != currentTeamName || isAlly != currentIsAlly {
                currentTeamColorHex = team.colorHex
                currentTeamName = team.name
                currentIsAlly = isAlly

                let tColor = UIColor(hex: team.colorHex)
                teamDiamond.fillColor = tColor
                teamPillBg.fillColor = tColor.withAlphaComponent(0.88)
                teamPillBg.strokeColor = isAlly ? UIColor(hex: "#FFF3B0") : UIColor.white.withAlphaComponent(0.75)
                teamHaloRing.strokeColor = tColor.withAlphaComponent(isAlly ? 0.92 : 0.62)
                teamHaloRing.fillColor = isAlly ? tColor.withAlphaComponent(0.10) : .clear

                let text = isAlly ? "★ \(team.name.uppercased())" : team.name.uppercased()
                teamLabel.text = text
                let pillW = max(56.0, CGFloat(text.count) * 6.2 + 16.0)
                teamPillBg.path = CGPath(
                    roundedRect: CGRect(x: -pillW * 0.5, y: -7.5, width: pillW, height: 15),
                    cornerWidth: 7.5,
                    cornerHeight: 7.5,
                    transform: nil
                )
            }
            if isAlly {
                let s = 1.0 + 0.06 * sin(CGFloat(CACurrentMediaTime()) * 6.5)
                teamHaloRing.setScale(s)
            } else {
                teamHaloRing.setScale(1.0)
            }
        } else {
            teamBeaconNode.isHidden = true
            teamHaloRing.isHidden = true
            if currentTeamColorHex != nil {
                currentTeamColorHex = nil
                currentTeamName = nil
                currentIsAlly = false
                updateHPPips(hp: fighter.hp, teamColorHex: nil)
            }
        }

        localMarker.isHidden = !isLocal
        updateHammerPose(fighter: fighter)
    }

    private func rebuildHPBar(maxHP: Int) {
        currentRenderedMaxHP = max(1, maxHP)
        hpBarNode.removeAllChildren()
        hpPips.removeAll()
        let count = currentRenderedMaxHP
        let pipSpacing: CGFloat = count <= 4 ? 12.5 : (count <= 10 ? 5.4 : 3.8)
        let pipW: CGFloat = count <= 4 ? 9.5 : (count <= 10 ? 4.1 : 2.9)
        let totalBarW = CGFloat(count) * pipSpacing + 5.0
        let hpBackdrop = SKShapeNode(rectOf: CGSize(width: totalBarW, height: 8.5), cornerRadius: 3.5)
        hpBackdrop.fillColor = UIColor(hex: "#0A0D16").withAlphaComponent(0.84)
        hpBackdrop.strokeColor = UIColor.white.withAlphaComponent(0.32)
        hpBackdrop.lineWidth = 0.8
        hpBackdrop.zPosition = -0.5
        hpBarNode.addChild(hpBackdrop)
        let startX = -CGFloat(count - 1) * pipSpacing * 0.5
        for idx in 0..<count {
            let pip = SKShapeNode(rectOf: CGSize(width: pipW, height: 5.2), cornerRadius: 1.2)
            pip.position = CGPoint(x: startX + CGFloat(idx) * pipSpacing, y: 0)
            pip.strokeColor = .clear
            pip.lineWidth = 0
            hpBarNode.addChild(pip)
            hpPips.append(pip)
        }
    }

    private func updateHPPips(hp: Int, teamColorHex: String? = nil) {
        let pipHex = teamColorHex ?? palette.hammerHex
        for (idx, pip) in hpPips.enumerated() {
            if idx < hp {
                pip.fillColor = hp <= 2 ? UIColor(hex: "#FF4D6D") : UIColor(hex: pipHex)
                pip.alpha = 1.0
            } else {
                pip.fillColor = UIColor(hex: "#1E2538")
                pip.alpha = 0.55
            }
        }
    }

    private func updateHammerPose(fighter: FighterState) {
        let baseAngle = CGFloat(fighter.swingAngle)
        let sweepDir = CGFloat(fighter.swingDirection)
        let arcHalf = CGFloat(GameConstants.hammerArcHalfAngle)

        switch fighter.swingPhase {
        case .idle:
            swingArcNode.isHidden = true
            let restAngle: CGFloat = fighter.facing >= 0 ? 0.52 : (.pi - 0.52)
            hammerPivot.zRotation = restAngle

        case .charging:
            swingArcNode.isHidden = true
            let jitter = CGFloat(fighter.chargeProgress) * 0.08 * sin(CGFloat(CACurrentMediaTime()) * 42.0)
            let pullBack = baseAngle - sweepDir * (arcHalf * (0.65 + 0.65 * CGFloat(fighter.chargeProgress)))
            hammerPivot.zRotation = pullBack + jitter

        case .windup:
            swingArcNode.isHidden = true
            let progress = 1.0 - CGFloat(max(0, fighter.swingTimer) / GameConstants.hammerWindup)
            let cockAngle = baseAngle - sweepDir * (arcHalf * (0.45 + 0.75 * progress))
            hammerPivot.zRotation = cockAngle

        case .active:
            let progress = 1.0 - CGFloat(max(0, fighter.swingTimer) / GameConstants.hammerActive)
            let startAngle = baseAngle - sweepDir * arcHalf * 1.1
            let endAngle = baseAngle + sweepDir * arcHalf * 1.18
            hammerPivot.zRotation = startAngle + (endAngle - startAngle) * progress

            let arcPath = CGMutablePath()
            let rOuter = CGFloat(fighter.effectiveHammerReach)
            let rInner: CGFloat = 24
            let activeElem = fighter.goldWeaponTimer > 0 ? fighter.activeGoldWeapon : nil
            let arcMult = CGFloat(activeElem?.swingArcMultiplier ?? 1.0)
            let effArcHalf = min(.pi, arcHalf * arcMult)
            let a0 = baseAngle - effArcHalf
            let a1 = baseAngle + effArcHalf
            arcPath.addArc(center: .zero, radius: rOuter, startAngle: a0, endAngle: a1, clockwise: false)
            arcPath.addArc(center: .zero, radius: rInner, startAngle: a1, endAngle: a0, clockwise: true)
            arcPath.closeSubpath()
            swingArcNode.path = arcPath
            let isHeavy = fighter.chargeProgress >= 0.55 || fighter.magmaHammerTimer > 0
            let arcHex = activeElem?.primaryHex ?? (isHeavy ? "#FF595E" : fighter.fighterStyle.signatureHammer.arcHex)
            let strokeHex = activeElem?.glowHex ?? (isHeavy ? "#FFD166" : fighter.fighterStyle.signatureHammer.trimHex)
            swingArcNode.fillColor = UIColor(hex: arcHex).withAlphaComponent(activeElem != nil ? 0.48 : (isHeavy ? 0.42 : 0.32))
            swingArcNode.strokeColor = UIColor(hex: strokeHex)
            swingArcNode.isHidden = false

        case .recovery:
            swingArcNode.isHidden = true
            let progress = 1.0 - CGFloat(max(0, fighter.swingTimer) / GameConstants.hammerRecovery)
            let endAngle = baseAngle + sweepDir * arcHalf * 1.18
            let restAngle: CGFloat = fighter.facing >= 0 ? 0.52 : (.pi - 0.52)
            hammerPivot.zRotation = endAngle + (restAngle - endAngle) * progress
        }
    }
}

public extension UIColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
