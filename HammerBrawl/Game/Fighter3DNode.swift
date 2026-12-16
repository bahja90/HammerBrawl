import CoreGraphics
import SceneKit
import UIKit

/// True 3D Articulated Arabian Warrior Rig rendered in SceneKit PBR Metal.
/// Features a hierarchical 3D skeleton (body, cloak, head, expressive eyes/brows/beard,
/// authentic per-country 3D headwear, articulated arms & legs), bespoke 3D Signature Hammers,
/// live-swapping 3D Elemental Weapons, dynamic smash/walk/jump/dash animations, team beacons,
/// and a crisp billboarded HP/Name/Emote HUD plate.
@MainActor
final class Fighter3DNode: SCNNode {
    let fighterId: String
    private var currentStyle: FighterStyle
    private var currentVariant: OutfitColorVariant
    private var currentGoldWeapon: GoldWeaponKind? = nil

    // Articulated 3D skeleton pivots
    private let rigPivot = SCNNode()
    private let torsoPivot = SCNNode()
    private let headPivot = SCNNode()
    private let leftArmPivot = SCNNode()
    private let rightArmPivot = SCNNode()
    private let weaponSocket = SCNNode()
    private let leftLegPivot = SCNNode()
    private let rightLegPivot = SCNNode()
    private let cloakPivot = SCNNode()

    // Dynamic visual overlays
    private let chargeOrbNode = SCNNode()
    private let rageAuraNode = SCNNode()
    private let teamBeaconNode = SCNNode()
    private let hudBillboardNode = SCNNode()
    private let hudPlane = SCNPlane(width: 2.35, height: 0.72)
    private var activeWeaponNode: SCNNode?

    // Cached HUD state so we only re-render the tiny UIImage when text/HP/emote changes!
    private var lastHudKey: String = ""
    private var walkPhase: Float = 0
    private var displayedFacingYaw: Float = 0.25

    // Shared procedural cloth textures (checkered Shimagh & Keffiyeh)
    private static let redCheckeredTexture: UIImage = makeCheckeredCloth(primary: UIColor(hex: "#D62828"), secondary: UIColor(hex: "#F8FAFC"))
    private static let blackCheckeredTexture: UIImage = makeCheckeredCloth(primary: UIColor(hex: "#111827"), secondary: UIColor(hex: "#F8FAFC"))

    init(fighter: FighterState) {
        self.fighterId = fighter.id
        self.currentStyle = fighter.fighterStyle
        self.currentVariant = fighter.outfitVariant
        super.init()

        addChildNode(rigPivot)
        buildSkeleton(for: fighter)
        buildOverlays(for: fighter)
        sync(with: fighter, team: nil, isLocal: false, dt: 1.0 / 60.0)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 3D Character & Cultural Outfit Construction

    private func buildSkeleton(for fighter: FighterState) {
        rigPivot.childNodes.forEach { $0.removeFromParentNode() }
        let colors = outfitPalette(style: fighter.fighterStyle, variant: fighter.outfitVariant)
        let wb = World3DBuilder.shared

        let robeMat = wb.metallicMat(colors.robe, metalness: 0.08, roughness: 0.72)
        let trimMat = wb.metallicMat(colors.trim, metalness: 0.88, roughness: 0.20, emission: colors.trim, emissionAlpha: 0.14)
        let bishtMat = wb.metallicMat(colors.bisht, metalness: 0.14, roughness: 0.62)
        let skinMat = wb.matteMat(colors.skin)
        let bootMat = wb.metallicMat("#1E1B18", metalness: 0.25, roughness: 0.55)

        // 1. Legs (articulated hip pivots)
        leftLegPivot.position = SCNVector3(-0.16, -0.34, 0)
        rightLegPivot.position = SCNVector3(0.16, -0.34, 0)
        for legPivot in [leftLegPivot, rightLegPivot] {
            legPivot.childNodes.forEach { $0.removeFromParentNode() }
            let leg = SCNCapsule(capRadius: 0.11, height: 0.48)
            leg.materials = [bootMat]
            let ln = SCNNode(geometry: leg)
            ln.position = SCNVector3(0, -0.18, 0)
            legPivot.addChildNode(ln)

            let boot = SCNBox(width: 0.24, height: 0.14, length: 0.32, chamferRadius: 0.05)
            boot.materials = [bootMat]
            let bn = SCNNode(geometry: boot)
            bn.position = SCNVector3(0.04, -0.38, 0.04)
            legPivot.addChildNode(bn)
            rigPivot.addChildNode(legPivot)
        }

        // 2. Torso (layered 3D traditional thobe/kaftan + bisht mantle + gold sash belt)
        torsoPivot.childNodes.forEach { $0.removeFromParentNode() }
        torsoPivot.position = SCNVector3(0, 0.02, 0)
        rigPivot.addChildNode(torsoPivot)

        let bodyRobe = SCNCone(topRadius: 0.26, bottomRadius: 0.38, height: 0.76)
        bodyRobe.materials = [robeMat]
        let bodyNode = SCNNode(geometry: bodyRobe)
        bodyNode.position = SCNVector3(0, -0.04, 0)
        bodyNode.castsShadow = true
        torsoPivot.addChildNode(bodyNode)

        // Layered 3D Bisht / Vest Mantle + Armored Shoulders (Pauldrons!)
        let chestArmor = SCNBox(width: 0.58, height: 0.42, length: 0.40, chamferRadius: 0.14)
        chestArmor.materials = [bishtMat]
        let chestNode = SCNNode(geometry: chestArmor)
        chestNode.position = SCNVector3(0, 0.14, 0)
        torsoPivot.addChildNode(chestNode)

        // Vertical Gold Bisht Embroidery Strip down the front!
        let goldStrip = SCNBox(width: 0.12, height: 0.62, length: 0.43, chamferRadius: 0.03)
        goldStrip.materials = [trimMat]
        let gsNode = SCNNode(geometry: goldStrip)
        gsNode.position = SCNVector3(0, 0.04, 0.01)
        torsoPivot.addChildNode(gsNode)

        // Ornate Belt & Golden Buckle (Jambiya crest for Yemeni/Omani!)
        let belt = SCNCylinder(radius: 0.33, height: 0.11)
        belt.materials = [wb.metallicMat("#2B211B", metalness: 0.4, roughness: 0.45)]
        let beltNode = SCNNode(geometry: belt)
        beltNode.position = SCNVector3(0, -0.14, 0)
        torsoPivot.addChildNode(beltNode)

        let buckle = SCNBox(width: 0.16, height: 0.14, length: 0.08, chamferRadius: 0.03)
        buckle.materials = [trimMat]
        let bNode = SCNNode(geometry: buckle)
        bNode.position = SCNVector3(0, -0.14, 0.33)
        torsoPivot.addChildNode(bNode)

        // Dynamic Trailing 3D Cape / Cloak
        cloakPivot.childNodes.forEach { $0.removeFromParentNode() }
        cloakPivot.position = SCNVector3(0, 0.30, -0.22)
        let cloak = SCNBox(width: 0.56, height: 0.72, length: 0.06, chamferRadius: 0.03)
        cloak.materials = [bishtMat]
        let cloakMesh = SCNNode(geometry: cloak)
        cloakMesh.position = SCNVector3(0, -0.34, -0.04)
        cloakPivot.addChildNode(cloakMesh)
        torsoPivot.addChildNode(cloakPivot)

        // 3. Head + Expressive 3D Face + Authentic Per-Country 3D Headwear!
        headPivot.childNodes.forEach { $0.removeFromParentNode() }
        headPivot.position = SCNVector3(0, 0.54, 0)
        torsoPivot.addChildNode(headPivot)

        let headSphere = SCNSphere(radius: 0.27)
        headSphere.materials = [skinMat]
        let headNode = SCNNode(geometry: headSphere)
        headNode.castsShadow = true
        headPivot.addChildNode(headNode)

        // Expressive 3D Eyes + Pupils + Determined Brows + Sculpted Beard
        let eyeWhite = wb.matteMat("#FFFFFF")
        let pupilMat = wb.matteMat("#0F172A")
        let hairMat = wb.matteMat("#1B1512")

        for side in [-1.0, 1.0] as [Float] {
            let eye = SCNSphere(radius: 0.052)
            eye.materials = [eyeWhite]
            let en = SCNNode(geometry: eye)
            en.position = SCNVector3(side * 0.10, 0.03, 0.23)
            headPivot.addChildNode(en)

            let pupil = SCNSphere(radius: 0.028)
            pupil.materials = [pupilMat]
            let pn = SCNNode(geometry: pupil)
            pn.position = SCNVector3(side * 0.105, 0.03, 0.268)
            headPivot.addChildNode(pn)

            let brow = SCNBox(width: 0.10, height: 0.028, length: 0.04, chamferRadius: 0.01)
            brow.materials = [hairMat]
            let brn = SCNNode(geometry: brow)
            brn.position = SCNVector3(side * 0.10, 0.10, 0.24)
            brn.eulerAngles = SCNVector3(0, 0, -side * 0.16)
            headPivot.addChildNode(brn)
        }

        // Sculpted 3D Jawline Beard & Mustache
        let beard = SCNCylinder(radius: 0.24, height: 0.16)
        beard.materials = [hairMat]
        let beardNode = SCNNode(geometry: beard)
        beardNode.position = SCNVector3(0, -0.14, 0.06)
        headPivot.addChildNode(beardNode)

        // Authentic Per-Country 3D Headwear!
        addCulturalHeadwear(style: fighter.fighterStyle, trimHex: colors.trim, onto: headPivot)

        // 4. Articulated Left Arm (off-hand with metallic pauldron)
        leftArmPivot.childNodes.forEach { $0.removeFromParentNode() }
        leftArmPivot.position = SCNVector3(-0.36, 0.24, 0)
        torsoPivot.addChildNode(leftArmPivot)

        let lPauldron = SCNSphere(radius: 0.14)
        lPauldron.materials = [trimMat]
        leftArmPivot.addChildNode(SCNNode(geometry: lPauldron))

        let lArm = SCNCapsule(capRadius: 0.09, height: 0.42)
        lArm.materials = [robeMat]
        let lan = SCNNode(geometry: lArm)
        lan.position = SCNVector3(0, -0.18, 0)
        leftArmPivot.addChildNode(lan)

        let lHand = SCNSphere(radius: 0.095)
        lHand.materials = [skinMat]
        let lhn = SCNNode(geometry: lHand)
        lhn.position = SCNVector3(0, -0.38, 0)
        leftArmPivot.addChildNode(lhn)

        // 5. Articulated Right Weapon Arm + Weapon Socket!
        rightArmPivot.childNodes.forEach { $0.removeFromParentNode() }
        rightArmPivot.position = SCNVector3(0.36, 0.24, 0.06)
        torsoPivot.addChildNode(rightArmPivot)

        let rPauldron = SCNSphere(radius: 0.15)
        rPauldron.materials = [trimMat]
        rightArmPivot.addChildNode(SCNNode(geometry: rPauldron))

        let rArm = SCNCapsule(capRadius: 0.095, height: 0.44)
        rArm.materials = [robeMat]
        let ran = SCNNode(geometry: rArm)
        ran.position = SCNVector3(0, -0.18, 0)
        rightArmPivot.addChildNode(ran)

        let rHand = SCNSphere(radius: 0.10)
        rHand.materials = [skinMat]
        let rhn = SCNNode(geometry: rHand)
        rhn.position = SCNVector3(0, -0.38, 0)
        rightArmPivot.addChildNode(rhn)

        weaponSocket.childNodes.forEach { $0.removeFromParentNode() }
        weaponSocket.position = SCNVector3(0, -0.38, 0.04)
        rightArmPivot.addChildNode(weaponSocket)

        // Mount Signature Hammer initially
        equipWeapon(style: fighter.fighterStyle, goldWeapon: nil)
    }

    private func addCulturalHeadwear(style: FighterStyle, trimHex: String, onto head: SCNNode) {
        let wb = World3DBuilder.shared
        let agalMat = wb.metallicMat("#0B0D14", metalness: 0.35, roughness: 0.32)
        let goldMat = wb.metallicMat(trimHex, metalness: 0.90, roughness: 0.18)

        switch style {
        case .saudi, .jordanian, .bahraini:
            // Draped Red-White Checkered Shimagh + Black 3D Agal Ring!
            let clothMat = SCNMaterial()
            clothMat.lightingModel = .physicallyBased
            clothMat.diffuse.contents = Self.redCheckeredTexture
            clothMat.roughness.contents = 0.78

            let dome = SCNSphere(radius: 0.295)
            dome.materials = [clothMat]
            let dn = SCNNode(geometry: dome)
            dn.position = SCNVector3(0, 0.05, -0.02)
            head.addChildNode(dn)

            let drape = SCNCone(topRadius: 0.28, bottomRadius: 0.36, height: 0.38)
            drape.materials = [clothMat]
            let drn = SCNNode(geometry: drape)
            drn.position = SCNVector3(0, -0.10, -0.10)
            head.addChildNode(drn)

            let agal = SCNTorus(ringRadius: 0.25, pipeRadius: 0.048)
            agal.materials = [agalMat]
            let an = SCNNode(geometry: agal)
            an.position = SCNVector3(0, 0.23, 0)
            head.addChildNode(an)

        case .emirati, .kuwaiti, .qatari:
            // Crisp Ivory/Maroon Ghutra + Black 3D Agal!
            let clothHex = style == .qatari ? "#7F1D3A" : "#F8FAFC"
            let clothMat = wb.matteMat(clothHex)
            let dome = SCNSphere(radius: 0.295)
            dome.materials = [clothMat]
            let dn = SCNNode(geometry: dome)
            dn.position = SCNVector3(0, 0.05, -0.02)
            head.addChildNode(dn)

            let drape = SCNCone(topRadius: 0.27, bottomRadius: 0.35, height: 0.36)
            drape.materials = [clothMat]
            let drn = SCNNode(geometry: drape)
            drn.position = SCNVector3(0, -0.10, -0.10)
            head.addChildNode(drn)

            let agal = SCNTorus(ringRadius: 0.25, pipeRadius: 0.048)
            agal.materials = [agalMat]
            let an = SCNNode(geometry: agal)
            an.position = SCNVector3(0, 0.23, 0)
            head.addChildNode(an)

        case .palestinian, .iraqi:
            // Classic Black-and-White Checkered Keffiyeh + Black 3D Agal!
            let clothMat = SCNMaterial()
            clothMat.lightingModel = .physicallyBased
            clothMat.diffuse.contents = Self.blackCheckeredTexture
            clothMat.roughness.contents = 0.78

            let dome = SCNSphere(radius: 0.295)
            dome.materials = [clothMat]
            let dn = SCNNode(geometry: dome)
            dn.position = SCNVector3(0, 0.05, -0.02)
            head.addChildNode(dn)

            let drape = SCNCone(topRadius: 0.28, bottomRadius: 0.36, height: 0.36)
            drape.materials = [clothMat]
            let drn = SCNNode(geometry: drape)
            drn.position = SCNVector3(0, -0.10, -0.10)
            head.addChildNode(drn)

            let agal = SCNTorus(ringRadius: 0.25, pipeRadius: 0.046)
            agal.materials = [agalMat]
            let an = SCNNode(geometry: agal)
            an.position = SCNVector3(0, 0.23, 0)
            head.addChildNode(an)

        case .sudanese, .omani, .yemeni, .mauritanian, .somali, .djiboutian, .comorian:
            // Layered Wrapped 3D Imma / Massar / Royal Turban!
            let wrapHex: String = {
                switch style {
                case .sudanese: return "#F8FAFC"
                case .omani: return "#9B1C31"
                case .yemeni: return "#B45309"
                case .mauritanian: return "#0284C7"
                case .somali: return "#0F766E"
                case .djiboutian: return "#1D4ED8"
                default: return "#1E3A8A"
                }
            }()
            let wrapMat = wb.matteMat(wrapHex)
            for idx in 0..<3 {
                let coil = SCNTorus(ringRadius: CGFloat(0.26 - Float(idx) * 0.03), pipeRadius: 0.085)
                coil.materials = [wrapMat]
                let cn = SCNNode(geometry: coil)
                cn.position = SCNVector3(0, 0.16 + Float(idx) * 0.09, 0)
                head.addChildNode(cn)
            }
            let crest = SCNSphere(radius: 0.065)
            crest.materials = [goldMat]
            let cr = SCNNode(geometry: crest)
            cr.position = SCNVector3(0, 0.26, 0.26)
            head.addChildNode(cr)

        case .egyptian, .syrian, .lebanese, .moroccan, .algerian, .tunisian, .libyan:
            // Sculpted Crimson / Burgundy 3D Tarboosh / Fez + Golden Tassel!
            let fezHex = (style == .libyan || style == .algerian) ? "#1E293B" : "#B91C1C"
            let fez = SCNCone(topRadius: 0.19, bottomRadius: 0.24, height: 0.28)
            fez.materials = [wb.matteMat(fezHex)]
            let fn = SCNNode(geometry: fez)
            fn.position = SCNVector3(0, 0.28, 0)
            head.addChildNode(fn)

            let band = SCNTorus(ringRadius: 0.23, pipeRadius: 0.025)
            band.materials = [goldMat]
            let bn = SCNNode(geometry: band)
            bn.position = SCNVector3(0, 0.16, 0)
            head.addChildNode(bn)

            let tassel = SCNCapsule(capRadius: 0.025, height: 0.18)
            tassel.materials = [goldMat]
            let tn = SCNNode(geometry: tassel)
            tn.position = SCNVector3(-0.20, 0.26, 0)
            tn.eulerAngles = SCNVector3(0, 0, 0.35)
            head.addChildNode(tn)
        }
    }

    // MARK: - 3D Signature Hammers & 5 Elemental Legendary Weapons

    private func equipWeapon(style: FighterStyle, goldWeapon: GoldWeaponKind?) {
        activeWeaponNode?.removeFromParentNode()
        let node: SCNNode
        if let gw = goldWeapon {
            node = Self.makeElementalWeaponNode(weapon: gw)
        } else {
            node = Self.makeSignatureHammerNode(spec: style.signatureHammer)
        }
        weaponSocket.addChildNode(node)
        activeWeaponNode = node
    }

    static func makeSignatureHammerNode(spec: SignatureHammerSpec) -> SCNNode {
        let wb = World3DBuilder.shared
        let holder = SCNNode()

        // Wrapped Wooden/Bronze Shaft
        let shaft = SCNCylinder(radius: 0.055, height: 1.25)
        shaft.materials = [wb.metallicMat(spec.shaftHex, metalness: 0.25, roughness: 0.65)]
        let sn = SCNNode(geometry: shaft)
        sn.position = SCNVector3(0, 0.56, 0)
        holder.addChildNode(sn)

        // Golden Pommel Gem
        let pommel = SCNSphere(radius: 0.085)
        pommel.materials = [wb.metallicMat(spec.trimHex, metalness: 0.92, roughness: 0.18)]
        let pn = SCNNode(geometry: pommel)
        pn.position = SCNVector3(0, -0.06, 0)
        holder.addChildNode(pn)

        // Custom-Sculpted 3D Hammer Head based on Fighter's SignatureHammerShape!
        let headMat = wb.metallicMat(spec.headHex, metalness: 0.85, roughness: 0.22)
        let accentMat = wb.metallicMat(spec.accentHex, metalness: 0.78, roughness: 0.24)
        let trimMat = wb.metallicMat(spec.trimHex, metalness: 0.94, roughness: 0.16, emission: spec.arcHex, emissionAlpha: 0.22)

        let headBox: SCNGeometry
        switch spec.shape {
        case .royalCrescent:
            headBox = SCNBox(width: 0.72, height: 0.38, length: 0.36, chamferRadius: 0.09)
        case .falconBevel:
            headBox = SCNBox(width: 0.78, height: 0.34, length: 0.32, chamferRadius: 0.12)
        case .khanjarCrest:
            headBox = SCNBox(width: 0.68, height: 0.42, length: 0.34, chamferRadius: 0.06)
        case .tatreezMonolith:
            headBox = SCNBox(width: 0.66, height: 0.46, length: 0.40, chamferRadius: 0.04)
        case .pharaohObelisk:
            headBox = SCNBox(width: 0.74, height: 0.40, length: 0.38, chamferRadius: 0.05)
        case .zelligeStar:
            headBox = SCNCylinder(radius: 0.24, height: 0.74)
        }
        headBox.materials = [headMat]
        let hn = SCNNode(geometry: headBox)
        hn.position = SCNVector3(0, 1.16, 0)
        if spec.shape == .zelligeStar {
            hn.eulerAngles = SCNVector3(0, 0, Float.pi * 0.5)
        }
        hn.castsShadow = true
        holder.addChildNode(hn)

        // Glowing Gold Trim Bands + Face Plates
        for dir in [-0.34, 0.34] as [Float] {
            let plate = SCNBox(width: 0.08, height: 0.42, length: 0.40, chamferRadius: 0.03)
            plate.materials = [trimMat]
            let pln = SCNNode(geometry: plate)
            pln.position = SCNVector3(dir, 1.16, 0)
            holder.addChildNode(pln)
        }

        let emblem = SCNSphere(radius: 0.11)
        emblem.materials = [accentMat]
        let emn = SCNNode(geometry: emblem)
        emn.position = SCNVector3(0, 1.16, 0.19)
        holder.addChildNode(emn)

        return holder
    }

    static func makeElementalWeaponNode(weapon: GoldWeaponKind) -> SCNNode {
        let wb = World3DBuilder.shared
        let holder = SCNNode()
        let primary = wb.metallicMat(weapon.primaryHex, metalness: 0.90, roughness: 0.14, emission: weapon.primaryHex, emissionAlpha: 0.65)
        let secondary = wb.metallicMat(weapon.secondaryHex, metalness: 0.95, roughness: 0.16, emission: weapon.glowHex, emissionAlpha: 0.45)

        let shaft = SCNCylinder(radius: 0.06, height: 1.48)
        shaft.materials = [secondary]
        let sn = SCNNode(geometry: shaft)
        sn.position = SCNVector3(0, 0.66, 0)
        holder.addChildNode(sn)

        switch weapon {
        case .goldAxe:
            // 🔥 Solar Inferno Double-Beveled Battleaxe
            for dir in [-1.0, 1.0] as [Float] {
                let blade = SCNBox(width: 0.48, height: 0.56, length: 0.12, chamferRadius: 0.06)
                blade.materials = [primary]
                let bn = SCNNode(geometry: blade)
                bn.position = SCNVector3(dir * 0.28, 1.24, 0)
                bn.eulerAngles = SCNVector3(0, 0, dir * 0.16)
                holder.addChildNode(bn)
            }
        case .goldScimitar:
            // ⚡ Thunderstorm Crescent Scimitar
            let blade = SCNBox(width: 0.24, height: 1.05, length: 0.09, chamferRadius: 0.06)
            blade.materials = [primary]
            let bn = SCNNode(geometry: blade)
            bn.position = SCNVector3(0.08, 1.22, 0)
            bn.eulerAngles = SCNVector3(0, 0, -0.18)
            holder.addChildNode(bn)
        case .goldHalberd:
            // 🌊 Tidal Wave Trident-Halberd
            for ox in [-0.24, 0.0, 0.24] as [Float] {
                let prong = SCNCone(topRadius: 0.02, bottomRadius: 0.09, height: ox == 0 ? 0.68 : 0.48)
                prong.materials = [primary]
                let pn = SCNNode(geometry: prong)
                pn.position = SCNVector3(ox, 1.44, 0)
                holder.addChildNode(pn)
            }
        case .goldMace:
            // 🌪️ Desert Tempest Flanged Vortex Mace
            let core = SCNSphere(radius: 0.34)
            core.materials = [primary]
            let cn = SCNNode(geometry: core)
            cn.position = SCNVector3(0, 1.32, 0)
            holder.addChildNode(cn)

            let ring = SCNTorus(ringRadius: 0.46, pipeRadius: 0.045)
            ring.materials = [secondary]
            let rn = SCNNode(geometry: ring)
            rn.position = SCNVector3(0, 1.32, 0)
            rn.runAction(.repeatForever(.rotateBy(x: .pi, y: .pi * 2, z: 0, duration: 1.4)))
            holder.addChildNode(rn)
        case .goldHammer:
            // 👑 Royal Eclipse Massive Void-Gold Warhammer
            let head = SCNBox(width: 0.96, height: 0.52, length: 0.50, chamferRadius: 0.10)
            head.materials = [primary]
            let hn = SCNNode(geometry: head)
            hn.position = SCNVector3(0, 1.30, 0)
            holder.addChildNode(hn)
        }

        // Orbiting Elemental Energy Core
        let orb = SCNSphere(radius: 0.14)
        orb.materials = [wb.emissiveMat(weapon.glowHex, intensity: 1.0)]
        let on = SCNNode(geometry: orb)
        on.position = SCNVector3(0, 1.26, 0.26)
        holder.addChildNode(on)

        return holder
    }

    // MARK: - Overlays (Charge Orb, 100% Rage Aura, Team Beacon, Billboarded HP/Name Plate)

    private func buildOverlays(for fighter: FighterState) {
        let wb = World3DBuilder.shared

        // Glowing Charge Orb at hammer tip
        let orb = SCNSphere(radius: 0.30)
        orb.materials = [wb.emissiveMat("#FFD166", intensity: 0.95)]
        chargeOrbNode.geometry = orb
        chargeOrbNode.position = SCNVector3(0, 1.16, 0)
        chargeOrbNode.isHidden = true
        weaponSocket.addChildNode(chargeOrbNode)

        // Glowing 100% Rage / Last-Stand Ring under feet
        let aura = SCNTorus(ringRadius: 0.62, pipeRadius: 0.055)
        aura.materials = [wb.emissiveMat(fighter.fighterStyle.region.primaryHex, intensity: 0.95)]
        rageAuraNode.geometry = aura
        rageAuraNode.position = SCNVector3(0, -0.72, 0)
        rageAuraNode.isHidden = true
        rageAuraNode.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 1.5)))
        addChildNode(rageAuraNode)

        // Floating 3D Team Diamond Beacon above fighter head
        let diamond = SCNPyramid(width: 0.28, height: 0.34, length: 0.28)
        diamond.materials = [wb.emissiveMat("#FFD166", intensity: 0.95)]
        teamBeaconNode.geometry = diamond
        teamBeaconNode.position = SCNVector3(0, 1.62, 0)
        teamBeaconNode.eulerAngles = SCNVector3(Float.pi, 0, 0)
        teamBeaconNode.isHidden = true
        teamBeaconNode.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 2.0)))
        addChildNode(teamBeaconNode)

        // Billboarded Name / HP / Emote Plate (always faces camera cleanly!)
        let hudMat = SCNMaterial()
        hudMat.lightingModel = .constant
        hudMat.isDoubleSided = true
        hudMat.writesToDepthBuffer = false
        hudPlane.materials = [hudMat]
        hudBillboardNode.geometry = hudPlane
        hudBillboardNode.position = SCNVector3(0, 1.38, 0.35)
        hudBillboardNode.renderingOrder = 100
        let constraint = SCNBillboardConstraint()
        constraint.freeAxes = [.X, .Y]
        hudBillboardNode.constraints = [constraint]
        addChildNode(hudBillboardNode)
    }

    // MARK: - 60/120Hz Procedural 3D Animation Sync

    func sync(with fighter: FighterState, team: TeamConfig?, isLocal: Bool, dt: Double) {
        if fighter.fighterStyle != currentStyle || fighter.outfitVariant != currentVariant {
            currentStyle = fighter.fighterStyle
            currentVariant = fighter.outfitVariant
            buildSkeleton(for: fighter)
        }

        let desiredGold: GoldWeaponKind? = fighter.goldWeaponTimer > 0 ? fighter.activeGoldWeapon : nil
        if desiredGold != currentGoldWeapon {
            currentGoldWeapon = desiredGold
            equipWeapon(style: fighter.fighterStyle, goldWeapon: desiredGold)
        }

        // Bosses tower 1.28× larger in 3D!
        let baseScale: Float = fighter.isBoss ? 1.28 : 1.04
        isHidden = !fighter.isAlive && !fighter.isDowned
        position = Arena3DScale.point(fighter.x, fighter.y + 4, z: Arena3DScale.fighterZ)

        // Smooth 3D Y-axis turn toward facing direction (subtle angled 3/4 profile so 3D depth shines!)
        let targetYaw: Float = fighter.facing >= 0 ? 0.42 : -0.42
        let blend = Float(min(1.0, dt * 16.0))
        displayedFacingYaw += (targetYaw - displayedFacingYaw) * blend
        rigPivot.eulerAngles.y = displayedFacingYaw

        // Flip horizontal mirroring only on local rig X? No — rotating 3D rig around Y naturally faces left/right!
        // When facing left, rotate to ~-2.68 rad (nearly facing left, 3/4 toward camera so front armor & face stay visible!)
        let trueYaw: Float = fighter.facing >= 0 ? 0.55 : -0.55
        rigPivot.eulerAngles.y = trueYaw

        // Running / Aerial / Downed procedural animation
        let speedRatio = Float(min(1.0, abs(fighter.vx) / 340.0))
        if fighter.isDowned {
            rigPivot.eulerAngles.z = Float.pi * 0.48
            rigPivot.scale = SCNVector3(baseScale, baseScale, baseScale)
        } else if fighter.isGrounded {
            rigPivot.eulerAngles.z = -Float(fighter.vx / 2600.0)
            walkPhase += Float(dt) * (4.0 + speedRatio * 12.0)
            let stride = sin(walkPhase) * 0.62 * speedRatio
            leftLegPivot.eulerAngles.x = stride
            rightLegPivot.eulerAngles.x = -stride
            leftArmPivot.eulerAngles.x = -stride * 0.75
            torsoPivot.position.y = 0.02 + abs(cos(walkPhase)) * 0.06 * speedRatio
            rigPivot.scale = SCNVector3(baseScale, baseScale, baseScale)
        } else {
            // Dynamic aerial jump pose + vertical stretch!
            let vyNorm = Float(max(-1, min(1, fighter.vy / 580.0)))
            leftLegPivot.eulerAngles.x = 0.42 - vyNorm * 0.3
            rightLegPivot.eulerAngles.x = -0.35 + vyNorm * 0.2
            leftArmPivot.eulerAngles.x = -0.65
            rigPivot.eulerAngles.z = fighter.isGroundPounding ? Float.pi * 0.95 : -Float(fighter.vx / 1800.0)
            let stretchY = baseScale * (1.0 + abs(vyNorm) * 0.10)
            let squashX = baseScale * (1.0 - abs(vyNorm) * 0.06)
            rigPivot.scale = SCNVector3(squashX, stretchY, squashX)
        }

        // Dynamic cloak sway trailing behind movement
        cloakPivot.eulerAngles.x = 0.14 + speedRatio * 0.42 + (fighter.isGrounded ? 0 : 0.28)

        // Weapon Arm 3D Smash / Charge / Windup / Active Swing Animation!
        let faceSign: Float = fighter.facing >= 0 ? 1.0 : -1.0
        switch fighter.swingPhase {
        case .idle:
            rightArmPivot.eulerAngles = SCNVector3(-0.22, 0, -faceSign * 0.25)
            chargeOrbNode.isHidden = true
        case .charging:
            let cp = Float(fighter.chargeProgress)
            rightArmPivot.eulerAngles = SCNVector3(-0.35, 0, faceSign * (1.2 + cp * 0.75))
            chargeOrbNode.isHidden = false
            let orbScale = 0.55 + cp * 0.95
            chargeOrbNode.scale = SCNVector3(orbScale, orbScale, orbScale)
        case .windup:
            rightArmPivot.eulerAngles = SCNVector3(-0.25, 0, faceSign * 1.85)
            chargeOrbNode.isHidden = true
        case .active:
            // Full mighty 3D downward smash arc!
            rightArmPivot.eulerAngles = SCNVector3(0.35, 0, -faceSign * 1.45)
            chargeOrbNode.isHidden = true
        case .recovery:
            rightArmPivot.eulerAngles = SCNVector3(0.20, 0, -faceSign * 1.05)
            chargeOrbNode.isHidden = true
        }

        // Hit-flash / Invulnerability blink
        if fighter.invulnerableTimer > 0 && Int(fighter.invulnerableTimer * 24) % 2 == 0 {
            rigPivot.opacity = 0.55
        } else {
            rigPivot.opacity = 1.0
        }

        // 100% Rage or Last-Stand (HP <= 2) glowing aura ring!
        let showAura = fighter.isAlive && (fighter.rage >= 100.0 || fighter.ultimateActiveTimer > 0 || (fighter.hp <= 2 && fighter.maxHP >= 4))
        rageAuraNode.isHidden = !showAura
        if showAura {
            let auraHex = (fighter.rage >= 100.0 || fighter.ultimateActiveTimer > 0)
                ? fighter.fighterStyle.region.primaryHex
                : "#FF4D6D"
            rageAuraNode.geometry?.firstMaterial?.emission.contents = UIColor(hex: auraHex).withAlphaComponent(0.95)
        }

        // Floating 3D Team Beacon above teammates' heads!
        if let t = team, fighter.isAlive {
            teamBeaconNode.isHidden = false
            teamBeaconNode.geometry?.firstMaterial?.diffuse.contents = UIColor(hex: t.colorHex)
            teamBeaconNode.geometry?.firstMaterial?.emission.contents = UIColor(hex: t.colorHex).withAlphaComponent(0.9)
        } else {
            teamBeaconNode.isHidden = true
        }

        // Crisp Billboarded Name + HP + Emote Plate (redrawn only on state change!)
        let emoteText = fighter.emoteTimer > 0 ? (fighter.activeEmote ?? "") : ""
        let hudKey = "\(fighter.name)-\(fighter.hp)/\(fighter.maxHP)-\(isLocal)-\(team?.colorHex ?? "none")-\(emoteText)-\(fighter.isDowned)-\(fighter.goldWeaponTimer > 0)"
        if hudKey != lastHudKey {
            lastHudKey = hudKey
            hudPlane.firstMaterial?.diffuse.contents = renderHUDPlate(
                fighter: fighter,
                team: team,
                isLocal: isLocal,
                emote: emoteText
            )
        }
    }

    // MARK: - Crisp 2D-to-3D Billboard Plate Renderer

    private func renderHUDPlate(fighter: FighterState, team: TeamConfig?, isLocal: Bool, emote: String) -> UIImage {
        let size = CGSize(width: 260, height: 80)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext

            // Optional floating Emote / Taunt speech bubble at top
            if !emote.isEmpty {
                let bubbleRect = CGRect(x: 24, y: 2, width: 212, height: 24)
                let path = UIBezierPath(roundedRect: bubbleRect, cornerRadius: 12)
                UIColor(hex: "#0D111E").withAlphaComponent(0.92).setFill()
                path.fill()
                UIColor(hex: "#FFD166").setStroke()
                path.lineWidth = 2
                path.stroke()
                let eAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 13, weight: .black),
                    .foregroundColor: UIColor(hex: "#FFD166"),
                ]
                let str = NSAttributedString(string: emote, attributes: eAttr)
                let sz = str.size()
                str.draw(at: CGPoint(x: bubbleRect.midX - sz.width * 0.5, y: bubbleRect.midY - sz.height * 0.5))
            }

            // Name Pill
            let pillRect = CGRect(x: 20, y: 30, width: 220, height: 24)
            let pill = UIBezierPath(roundedRect: pillRect, cornerRadius: 12)
            UIColor.black.withAlphaComponent(0.72).setFill()
            pill.fill()
            let borderHex = team?.colorHex ?? (isLocal ? "#FFD166" : "#64748B")
            UIColor(hex: borderHex).setStroke()
            pill.lineWidth = isLocal ? 2.5 : 1.5
            pill.stroke()

            let labelText = fighter.isDowned
                ? "🚑 REVIVE \(fighter.name)"
                : "\(fighter.fighterStyle.flag) \(fighter.name)" + (isLocal ? " ★" : "")
            let attr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 13.5, weight: .heavy),
                .foregroundColor: isLocal ? UIColor(hex: "#FFD166") : UIColor.white,
            ]
            let nStr = NSAttributedString(string: labelText, attributes: attr)
            let nSz = nStr.size()
            nStr.draw(at: CGPoint(x: pillRect.midX - min(104, nSz.width * 0.5), y: pillRect.midY - nSz.height * 0.5))

            // Crisp Segmented HP Bar
            let barX: CGFloat = 34
            let barY: CGFloat = 58
            let barW: CGFloat = 192
            let barH: CGFloat = 12
            let bgPath = UIBezierPath(roundedRect: CGRect(x: barX - 2, y: barY - 2, width: barW + 4, height: barH + 4), cornerRadius: 6)
            UIColor.black.withAlphaComponent(0.78).setFill()
            bgPath.fill()

            let total = max(1, fighter.maxHP)
            let gap: CGFloat = 2.5
            let segW = max(3, (barW - gap * CGFloat(total - 1)) / CGFloat(total))
            let fillColor = fighter.hp <= 2
                ? UIColor(hex: "#FF4D6D")
                : (team.map { UIColor(hex: $0.colorHex) } ?? UIColor(hex: "#2EC4B6"))

            for idx in 0..<total {
                let sx = barX + CGFloat(idx) * (segW + gap)
                let segRect = CGRect(x: sx, y: barY, width: segW, height: barH)
                cg.setFillColor((idx < fighter.hp ? fillColor : UIColor.white.withAlphaComponent(0.16)).cgColor)
                UIBezierPath(roundedRect: segRect, cornerRadius: 3).fill()
            }
        }
    }

    // MARK: - Cultural Outfit Palettes & Procedural Checkered Cloth

    private struct OutfitColors {
        let robe: String
        let bisht: String
        let trim: String
        let skin: String
    }

    private func outfitPalette(style: FighterStyle, variant: OutfitColorVariant) -> OutfitColors {
        var robe: String
        var bisht: String
        var trim: String = style.signatureHammer.trimHex
        let skin: String

        switch style {
        case .saudi, .emirati, .kuwaiti, .qatari, .bahraini:
            robe = "#F8FAFC"
            bisht = style == .qatari ? "#6D1B35" : (style == .emirati ? "#1B2845" : "#1C1917")
            skin = "#D4A373"
        case .omani, .yemeni:
            robe = "#F5F0E6"
            bisht = style == .omani ? "#7B2433" : "#4A2E1B"
            skin = "#C68E5D"
        case .syrian, .jordanian, .palestinian, .lebanese, .iraqi:
            robe = style == .jordanian ? "#2B4A34" : (style == .lebanese ? "#1D3557" : "#1F2937")
            bisht = style == .syrian ? "#6B1D2F" : "#111827"
            skin = "#DEB089"
        case .egyptian:
            robe = "#1E3A5F"
            bisht = "#7C2D12"
            skin = "#C89365"
        case .sudanese:
            robe = "#F8FAFC"
            bisht = "#0F766E"
            skin = "#7C4A2D"
        case .moroccan, .algerian, .tunisian, .libyan, .mauritanian:
            robe = style == .mauritanian ? "#0284C7" : (style == .moroccan ? "#0F6B5B" : "#1B4965")
            bisht = style == .libyan ? "#7F1D1D" : "#1E293B"
            skin = "#CFA072"
        case .somali, .djiboutian, .comorian:
            robe = style == .somali ? "#0F766E" : "#1E3A8A"
            bisht = "#1E293B"
            skin = "#6E3F24"
        }

        // Apply unlockable Mastery Outfit Color Variants!
        switch variant {
        case .classic: break
        case .midnightObsidian:
            bisht = "#0F172A"
            trim = "#94A3B8"
        case .desertGold:
            bisht = "#92400E"
            trim = "#FFD166"
        case .emeraldRoyal:
            bisht = "#065F46"
            trim = "#34D399"
        }
        return OutfitColors(robe: robe, bisht: bisht, trim: trim, skin: skin)
    }

    private static func makeCheckeredCloth(primary: UIColor, secondary: UIColor) -> UIImage {
        let sz = CGSize(width: 64, height: 64)
        return UIGraphicsImageRenderer(size: sz).image { ctx in
            secondary.setFill()
            ctx.fill(CGRect(origin: .zero, size: sz))
            primary.setFill()
            let cell: CGFloat = 8
            for row in 0..<8 {
                for col in 0..<8 where (row + col) % 2 == 0 {
                    ctx.fill(CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell))
                }
            }
        }
    }
}
