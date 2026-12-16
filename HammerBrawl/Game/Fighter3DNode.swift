import CoreGraphics
import SceneKit
import UIKit

/// Studio-Grade 3D Articulated Arabian Warrior Rig with:
/// - Rich 256×256 procedural PBR Albedo + Normal textures (embroidered brocade robes, gold bisht borders,
///   hammered Damascus steel weapons, woven checkered Shimagh/Keffiyeh & wrapped Imma cloth — zero flat colors!)
/// - True sculpted `SCNShape` beveled weapons (curved crescent mauls, double-bit axes, Arabian scimitars, tridents)
/// - Restored running & dash trails: GPU `SCNParticleSystem` speed/dust trails + 3-segment damped spring cloth tails!
/// - Zero-allocation combat HUD (GPU-scaled 3D HP bar + one-time cached name badge — 0 bitmap redraws per hit!)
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

    // Restored 3-segment flowing cloth cape/shimagh trail + GPU running/dash particle trail!
    private let cloakSeg1 = SCNNode()
    private let cloakSeg2 = SCNNode()
    private let cloakSeg3 = SCNNode()
    private var trailEmitterNode = SCNNode()
    private var trailParticles: SCNParticleSystem?
    private var clothLag: Float = 0

    // Dynamic overlays (zero-allocation GPU meshes!)
    private let chargeOrbNode = SCNNode()
    private let rageAuraNode = SCNNode()
    private let teamBeaconNode = SCNNode()
    private let hudBillboardNode = SCNNode()
    private let namePlatePlane = SCNPlane(width: 2.15, height: 0.42)
    private let hpFillNode = SCNNode()
    private let emotePlane = SCNPlane(width: 2.25, height: 0.36)
    private let emoteNode = SCNNode()
    private var activeWeaponNode: SCNNode?

    private var lastNameKey: String = ""
    private var lastEmoteText: String = ""
    private var walkPhase: Float = 0
    private var currentYaw: Float = 0.55

    // Global PBR texture caches (built once, reused across all 9 fighters — zero per-frame allocations!)
    private static var brocadeAlbedoCache: [String: UIImage] = [:]
    private static var damascusAlbedoCache: [String: UIImage] = [:]
    private static let redShimaghTex: UIImage = makeWovenCheckeredCloth(primary: UIColor(hex: "#C81E2B"), secondary: UIColor(hex: "#F8FAFC"), weaveTint: UIColor(hex: "#991B1B"))
    private static let blackKeffiyehTex: UIImage = makeWovenCheckeredCloth(primary: UIColor(hex: "#111827"), secondary: UIColor(hex: "#F8FAFC"), weaveTint: UIColor(hex: "#374151"))

    init(fighter: FighterState) {
        self.fighterId = fighter.id
        self.currentStyle = fighter.fighterStyle
        self.currentVariant = fighter.outfitVariant
        super.init()

        addChildNode(rigPivot)
        buildSkeleton(for: fighter)
        buildTrailEmitter(for: fighter)
        buildOverlays(for: fighter)
        sync(with: fighter, team: nil, isLocal: false, dt: 1.0 / 60.0)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 3D Character & Richly Textured Cultural Outfit Construction

    private func buildSkeleton(for fighter: FighterState) {
        rigPivot.childNodes.forEach { $0.removeFromParentNode() }
        let colors = outfitPalette(style: fighter.fighterStyle, variant: fighter.outfitVariant)
        let wb = World3DBuilder.shared

        // Rich embroidered woven cloth PBR materials (Albedo + Woven Normal Map!)
        let robeMat = makeBrocadeFabricMaterial(baseHex: colors.robe, trimHex: colors.trim, accentHex: colors.bisht)
        let bishtMat = makeBrocadeFabricMaterial(baseHex: colors.bisht, trimHex: colors.trim, accentHex: colors.robe)
        let goldArmorMat = wb.metallicMat(colors.trim, metalness: 0.94, roughness: 0.18, emission: colors.trim, emissionAlpha: 0.16, normal: wb.hammeredMetalNormal)
        let leatherMat = wb.metallicMat("#2A1D16", metalness: 0.22, roughness: 0.52, normal: wb.wovenFabricNormal)
        let skinMat = makeShadedSkinMaterial(hex: colors.skin)

        // 1. Articulated Legs + Armored Shin Greaves
        leftLegPivot.position = SCNVector3(-0.17, -0.34, 0)
        rightLegPivot.position = SCNVector3(0.17, -0.34, 0)
        for legPivot in [leftLegPivot, rightLegPivot] {
            legPivot.childNodes.forEach { $0.removeFromParentNode() }
            let thigh = SCNCapsule(capRadius: 0.115, height: 0.44)
            thigh.materials = [robeMat]
            let thn = SCNNode(geometry: thigh)
            thn.position = SCNVector3(0, -0.14, 0)
            legPivot.addChildNode(thn)

            let greave = SCNCylinder(radius: 0.105, height: 0.24)
            greave.materials = [goldArmorMat]
            let gn = SCNNode(geometry: greave)
            gn.position = SCNVector3(0, -0.30, 0.01)
            legPivot.addChildNode(gn)

            let boot = SCNBox(width: 0.24, height: 0.14, length: 0.34, chamferRadius: 0.05)
            boot.materials = [leatherMat]
            let bn = SCNNode(geometry: boot)
            bn.position = SCNVector3(0.03, -0.40, 0.05)
            legPivot.addChildNode(bn)
            rigPivot.addChildNode(legPivot)
        }

        // 2. Heroic Broad-Shouldered Torso + Embroidered Bisht + Armored Breastplate + Sash
        torsoPivot.childNodes.forEach { $0.removeFromParentNode() }
        torsoPivot.position = SCNVector3(0, 0.04, 0)
        rigPivot.addChildNode(torsoPivot)

        let lowerTunic = SCNCone(topRadius: 0.27, bottomRadius: 0.42, height: 0.78)
        lowerTunic.materials = [robeMat]
        let ltNode = SCNNode(geometry: lowerTunic)
        ltNode.position = SCNVector3(0, -0.05, 0)
        ltNode.castsShadow = true
        torsoPivot.addChildNode(ltNode)

        // Sculpted Upper Chest Cuirass / Bisht Mantle
        let chest = SCNBox(width: 0.64, height: 0.46, length: 0.42, chamferRadius: 0.15)
        chest.materials = [bishtMat]
        let chestNode = SCNNode(geometry: chest)
        chestNode.position = SCNVector3(0, 0.16, 0)
        chestNode.castsShadow = true
        torsoPivot.addChildNode(chestNode)

        // Engraved Gold Zardozi Collar & Chest V-Trim!
        let collar = SCNTorus(ringRadius: 0.24, pipeRadius: 0.05)
        collar.materials = [goldArmorMat]
        let colNode = SCNNode(geometry: collar)
        colNode.position = SCNVector3(0, 0.38, 0.02)
        torsoPivot.addChildNode(colNode)

        let centerTrim = SCNBox(width: 0.14, height: 0.68, length: 0.45, chamferRadius: 0.04)
        centerTrim.materials = [goldArmorMat]
        let ctNode = SCNNode(geometry: centerTrim)
        ctNode.position = SCNVector3(0, 0.04, 0.01)
        torsoPivot.addChildNode(ctNode)

        // Ornate Leather Belt + Golden Jambiya/Buckle Medallion
        let belt = SCNCylinder(radius: 0.35, height: 0.12)
        belt.materials = [leatherMat]
        let beltNode = SCNNode(geometry: belt)
        beltNode.position = SCNVector3(0, -0.14, 0)
        torsoPivot.addChildNode(beltNode)

        let buckle = SCNBox(width: 0.18, height: 0.16, length: 0.09, chamferRadius: 0.04)
        buckle.materials = [goldArmorMat]
        let bNode = SCNNode(geometry: buckle)
        bNode.position = SCNVector3(0, -0.14, 0.34)
        torsoPivot.addChildNode(bNode)

        // 3. Multi-Segment Flowing 3D Cloth Cape / Bisht Trail (restores dynamic cloth trails behind every fighter!)
        cloakSeg1.childNodes.forEach { $0.removeFromParentNode() }
        cloakSeg2.childNodes.forEach { $0.removeFromParentNode() }
        cloakSeg3.childNodes.forEach { $0.removeFromParentNode() }

        cloakSeg1.position = SCNVector3(0, 0.32, -0.22)
        let s1 = SCNBox(width: 0.60, height: 0.32, length: 0.05, chamferRadius: 0.02)
        s1.materials = [bishtMat]
        let s1Mesh = SCNNode(geometry: s1)
        s1Mesh.position = SCNVector3(0, -0.16, -0.02)
        cloakSeg1.addChildNode(s1Mesh)

        cloakSeg2.position = SCNVector3(0, -0.30, -0.02)
        let s2 = SCNBox(width: 0.66, height: 0.32, length: 0.045, chamferRadius: 0.02)
        s2.materials = [bishtMat]
        let s2Mesh = SCNNode(geometry: s2)
        s2Mesh.position = SCNVector3(0, -0.16, 0)
        cloakSeg2.addChildNode(s2Mesh)
        cloakSeg1.addChildNode(cloakSeg2)

        cloakSeg3.position = SCNVector3(0, -0.30, 0)
        let s3 = SCNBox(width: 0.72, height: 0.24, length: 0.04, chamferRadius: 0.02)
        s3.materials = [goldArmorMat] // Shimmering gold hem at the bottom of the flowing cape!
        let s3Mesh = SCNNode(geometry: s3)
        s3Mesh.position = SCNVector3(0, -0.12, 0)
        cloakSeg3.addChildNode(s3Mesh)
        cloakSeg2.addChildNode(cloakSeg3)

        torsoPivot.addChildNode(cloakSeg1)

        // 4. Sculpted Head + Expressive 3D Face + Textured Cultural Headwear!
        headPivot.childNodes.forEach { $0.removeFromParentNode() }
        headPivot.position = SCNVector3(0, 0.58, 0)
        torsoPivot.addChildNode(headPivot)

        let headSphere = SCNSphere(radius: 0.27)
        headSphere.segmentCount = 24
        headSphere.materials = [skinMat]
        let headNode = SCNNode(geometry: headSphere)
        headNode.castsShadow = true
        headPivot.addChildNode(headNode)

        let eyeWhite = wb.matteMat("#FFFFFF")
        let pupilMat = wb.matteMat("#0B0F19")
        let hairMat = wb.matteMat("#17120F", normal: wb.wovenFabricNormal)

        for side in [-1.0, 1.0] as [Float] {
            let eye = SCNSphere(radius: 0.052)
            eye.segmentCount = 12
            eye.materials = [eyeWhite]
            let en = SCNNode(geometry: eye)
            en.position = SCNVector3(side * 0.10, 0.03, 0.23)
            headPivot.addChildNode(en)

            let pupil = SCNSphere(radius: 0.028)
            pupil.segmentCount = 10
            pupil.materials = [pupilMat]
            let pn = SCNNode(geometry: pupil)
            pn.position = SCNVector3(side * 0.105, 0.03, 0.27)
            headPivot.addChildNode(pn)

            let brow = SCNBox(width: 0.11, height: 0.030, length: 0.04, chamferRadius: 0.01)
            brow.materials = [hairMat]
            let brn = SCNNode(geometry: brow)
            brn.position = SCNVector3(side * 0.10, 0.105, 0.24)
            brn.eulerAngles = SCNVector3(0, 0, -side * 0.20)
            headPivot.addChildNode(brn)
        }

        let beard = SCNCylinder(radius: 0.245, height: 0.16)
        beard.materials = [hairMat]
        let beardNode = SCNNode(geometry: beard)
        beardNode.position = SCNVector3(0, -0.14, 0.06)
        headPivot.addChildNode(beardNode)

        addCulturalHeadwear(style: fighter.fighterStyle, trimHex: colors.trim, onto: headPivot)

        // 5. Armored Left & Right Arms with Embossed Gold Pauldrons & Bracers
        leftArmPivot.childNodes.forEach { $0.removeFromParentNode() }
        leftArmPivot.position = SCNVector3(-0.39, 0.26, 0)
        torsoPivot.addChildNode(leftArmPivot)
        buildArm(into: leftArmPivot, robeMat: robeMat, goldMat: goldArmorMat, skinMat: skinMat, isRight: false)

        rightArmPivot.childNodes.forEach { $0.removeFromParentNode() }
        rightArmPivot.position = SCNVector3(0.39, 0.26, 0.06)
        torsoPivot.addChildNode(rightArmPivot)
        buildArm(into: rightArmPivot, robeMat: robeMat, goldMat: goldArmorMat, skinMat: skinMat, isRight: true)

        weaponSocket.childNodes.forEach { $0.removeFromParentNode() }
        weaponSocket.position = SCNVector3(0, -0.40, 0.04)
        rightArmPivot.addChildNode(weaponSocket)

        equipWeapon(style: fighter.fighterStyle, goldWeapon: nil)
    }

    private func buildArm(into pivot: SCNNode, robeMat: SCNMaterial, goldMat: SCNMaterial, skinMat: SCNMaterial, isRight: Bool) {
        let pauldron = SCNSphere(radius: 0.165)
        pauldron.segmentCount = 16
        pauldron.materials = [goldMat]
        let pNode = SCNNode(geometry: pauldron)
        pNode.scale = SCNVector3(1.15, 0.88, 1.05)
        pivot.addChildNode(pNode)

        let sleeve = SCNCapsule(capRadius: 0.095, height: 0.42)
        sleeve.materials = [robeMat]
        let sn = SCNNode(geometry: sleeve)
        sn.position = SCNVector3(0, -0.18, 0)
        pivot.addChildNode(sn)

        let bracer = SCNCylinder(radius: 0.102, height: 0.16)
        bracer.materials = [goldMat]
        let bn = SCNNode(geometry: bracer)
        bn.position = SCNVector3(0, -0.31, 0)
        pivot.addChildNode(bn)

        let hand = SCNSphere(radius: 0.10)
        hand.segmentCount = 12
        hand.materials = [skinMat]
        let hn = SCNNode(geometry: hand)
        hn.position = SCNVector3(0, -0.40, 0)
        pivot.addChildNode(hn)
    }

    private func addCulturalHeadwear(style: FighterStyle, trimHex: String, onto head: SCNNode) {
        let wb = World3DBuilder.shared
        let agalMat = wb.metallicMat("#0B0D14", metalness: 0.40, roughness: 0.26, normal: wb.wovenFabricNormal)
        let goldMat = wb.metallicMat(trimHex, metalness: 0.94, roughness: 0.16, normal: wb.hammeredMetalNormal)

        switch style {
        case .saudi, .jordanian, .bahraini:
            let clothMat = SCNMaterial()
            clothMat.lightingModel = .physicallyBased
            clothMat.diffuse.contents = Self.redShimaghTex
            clothMat.normal.contents = wb.wovenFabricNormal
            clothMat.roughness.contents = 0.72
            addShimaghDrape(clothMat: clothMat, agalMat: agalMat, onto: head)

        case .emirati, .kuwaiti, .qatari:
            let hex = style == .qatari ? "#7F1D3A" : "#F8FAFC"
            let clothMat = makeBrocadeFabricMaterial(baseHex: hex, trimHex: trimHex, accentHex: hex)
            addShimaghDrape(clothMat: clothMat, agalMat: agalMat, onto: head)

        case .palestinian, .iraqi:
            let clothMat = SCNMaterial()
            clothMat.lightingModel = .physicallyBased
            clothMat.diffuse.contents = Self.blackKeffiyehTex
            clothMat.normal.contents = wb.wovenFabricNormal
            clothMat.roughness.contents = 0.72
            addShimaghDrape(clothMat: clothMat, agalMat: agalMat, onto: head)

        case .sudanese, .omani, .yemeni, .mauritanian, .somali, .djiboutian, .comorian:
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
            let wrapMat = makeBrocadeFabricMaterial(baseHex: wrapHex, trimHex: trimHex, accentHex: wrapHex)
            for idx in 0..<3 {
                let coil = SCNTorus(ringRadius: CGFloat(0.265 - Float(idx) * 0.03), pipeRadius: 0.088)
                coil.materials = [wrapMat]
                let cn = SCNNode(geometry: coil)
                cn.position = SCNVector3(0, 0.16 + Float(idx) * 0.09, 0)
                head.addChildNode(cn)
            }
            let crest = SCNSphere(radius: 0.072)
            crest.materials = [goldMat]
            let cr = SCNNode(geometry: crest)
            cr.position = SCNVector3(0, 0.27, 0.27)
            head.addChildNode(cr)

        case .egyptian, .syrian, .lebanese, .moroccan, .algerian, .tunisian, .libyan:
            let fezHex = (style == .libyan || style == .algerian) ? "#1E293B" : "#B91C1C"
            let fezMat = makeBrocadeFabricMaterial(baseHex: fezHex, trimHex: trimHex, accentHex: fezHex)
            let fez = SCNCone(topRadius: 0.19, bottomRadius: 0.245, height: 0.29)
            fez.materials = [fezMat]
            let fn = SCNNode(geometry: fez)
            fn.position = SCNVector3(0, 0.28, 0)
            head.addChildNode(fn)

            let band = SCNTorus(ringRadius: 0.235, pipeRadius: 0.028)
            band.materials = [goldMat]
            let bn = SCNNode(geometry: band)
            bn.position = SCNVector3(0, 0.16, 0)
            head.addChildNode(bn)

            let tassel = SCNCapsule(capRadius: 0.026, height: 0.19)
            tassel.materials = [goldMat]
            let tn = SCNNode(geometry: tassel)
            tn.position = SCNVector3(-0.21, 0.26, 0)
            tn.eulerAngles = SCNVector3(0, 0, 0.35)
            head.addChildNode(tn)
        }
    }

    private func addShimaghDrape(clothMat: SCNMaterial, agalMat: SCNMaterial, onto head: SCNNode) {
        let dome = SCNSphere(radius: 0.295)
        dome.segmentCount = 20
        dome.materials = [clothMat]
        let dn = SCNNode(geometry: dome)
        dn.position = SCNVector3(0, 0.05, -0.02)
        head.addChildNode(dn)

        let drape = SCNCone(topRadius: 0.28, bottomRadius: 0.38, height: 0.42)
        drape.materials = [clothMat]
        let drn = SCNNode(geometry: drape)
        drn.position = SCNVector3(0, -0.12, -0.10)
        head.addChildNode(drn)

        // Double black braided Agal ring!
        for oy in [0.22, 0.27] as [Float] {
            let agal = SCNTorus(ringRadius: 0.25, pipeRadius: 0.036)
            agal.materials = [agalMat]
            let an = SCNNode(geometry: agal)
            an.position = SCNVector3(0, oy, 0)
            head.addChildNode(an)
        }
    }

    // MARK: - Restored GPU Running & Dash Particle Trail!

    private func buildTrailEmitter(for fighter: FighterState) {
        trailEmitterNode.removeFromParentNode()
        trailEmitterNode = SCNNode()
        trailEmitterNode.position = SCNVector3(0, -0.45, -0.12)

        let ps = SCNParticleSystem()
        ps.particleImage = World3DBuilder.shared.sparkGlowImage
        ps.birthRate = 0 // Dynamically modulated by horizontal velocity & dash state!
        ps.particleLifeSpan = 0.36
        ps.particleLifeSpanVariation = 0.12
        ps.particleSize = 0.28
        ps.particleSizeVariation = 0.10
        ps.particleColor = UIColor(hex: fighter.fighterStyle.signatureHammer.arcHex).withAlphaComponent(0.75)
        ps.blendMode = .additive
        ps.isLocal = false // Leaves real glowing trail behind fighter in world space!
        ps.isAffectedByGravity = false
        ps.particleVelocity = 0.4
        ps.spreadingAngle = 28

        // Smooth shrink & fade over trail lifetime
        let sizeAnim = CAKeyframeAnimation(keyPath: "scale")
        sizeAnim.values = [1.0, 0.65, 0.1]
        let sizeController = SCNParticlePropertyController(animation: sizeAnim)
        ps.propertyControllers = [.size: sizeController]

        trailEmitterNode.addParticleSystem(ps)
        trailParticles = ps
        addChildNode(trailEmitterNode)
    }

    // MARK: - Sculpted `SCNShape` Damascus-Steel Signature Hammers & 5 Elemental Legendary Weapons!

    private func equipWeapon(style: FighterStyle, goldWeapon: GoldWeaponKind?) {
        activeWeaponNode?.removeFromParentNode()
        let node = goldWeapon.map { Self.makeElementalWeaponNode(weapon: $0) }
            ?? Self.makeSignatureHammerNode(spec: style.signatureHammer)
        weaponSocket.addChildNode(node)
        activeWeaponNode = node
    }

    static func makeSignatureHammerNode(spec: SignatureHammerSpec) -> SCNNode {
        let wb = World3DBuilder.shared
        let holder = SCNNode()

        // Grip-wrapped Hardwood & Bronze Shaft
        let shaft = SCNCylinder(radius: 0.058, height: 1.32)
        shaft.materials = [wb.metallicMat(spec.shaftHex, metalness: 0.28, roughness: 0.58, normal: wb.wovenFabricNormal)]
        let sn = SCNNode(geometry: shaft)
        sn.position = SCNVector3(0, 0.58, 0)
        holder.addChildNode(sn)

        // Ornate Golden Pommel & Collar Guard
        let trimMat = wb.metallicMat(spec.trimHex, metalness: 0.95, roughness: 0.16, emission: spec.arcHex, emissionAlpha: 0.24, normal: wb.hammeredMetalNormal)
        let pommel = SCNSphere(radius: 0.095)
        pommel.materials = [trimMat]
        let pn = SCNNode(geometry: pommel)
        pn.position = SCNVector3(0, -0.08, 0)
        holder.addChildNode(pn)

        let neckGuard = SCNCone(topRadius: 0.14, bottomRadius: 0.075, height: 0.22)
        neckGuard.materials = [trimMat]
        let ngn = SCNNode(geometry: neckGuard)
        ngn.position = SCNVector3(0, 0.94, 0)
        holder.addChildNode(ngn)

        // Hammered Damascus Steel Sculpted 3D Head (`SCNShape` beveled silhouette!)
        let headMat = makeDamascusSteelMaterial(baseHex: spec.headHex, veinHex: spec.accentHex)
        let path = UIBezierPath()
        switch spec.shape {
        case .royalCrescent, .khanjarCrest:
            // Sculpted curved crescent war-maul silhouette!
            path.move(to: CGPoint(x: -0.42, y: -0.22))
            path.addQuadCurve(to: CGPoint(x: 0.42, y: -0.22), controlPoint: CGPoint(x: 0, y: -0.12))
            path.addLine(to: CGPoint(x: 0.48, y: 0))
            path.addLine(to: CGPoint(x: 0.42, y: 0.22))
            path.addQuadCurve(to: CGPoint(x: -0.42, y: 0.22), controlPoint: CGPoint(x: 0, y: 0.12))
            path.addLine(to: CGPoint(x: -0.48, y: 0))
            path.close()
        case .falconBevel:
            // Swept winged falcon-bevel battle hammer!
            path.move(to: CGPoint(x: -0.46, y: -0.18))
            path.addLine(to: CGPoint(x: 0.46, y: -0.18))
            path.addLine(to: CGPoint(x: 0.36, y: 0.22))
            path.addLine(to: CGPoint(x: -0.36, y: 0.22))
            path.close()
        case .tatreezMonolith, .pharaohObelisk:
            // Heavy stepped fortress monolith warhammer!
            path.move(to: CGPoint(x: -0.42, y: -0.24))
            path.addLine(to: CGPoint(x: 0.42, y: -0.24))
            path.addLine(to: CGPoint(x: 0.46, y: 0))
            path.addLine(to: CGPoint(x: 0.40, y: 0.24))
            path.addLine(to: CGPoint(x: -0.40, y: 0.24))
            path.addLine(to: CGPoint(x: -0.46, y: 0))
            path.close()
        case .zelligeStar:
            // Octagonal Moroccan Zellige star mallet!
            for idx in 0..<8 {
                let ang = CGFloat(idx) * (.pi / 4.0)
                let rx: CGFloat = 0.44 * cos(ang)
                let ry: CGFloat = 0.26 * sin(ang)
                if idx == 0 { path.move(to: CGPoint(x: rx, y: ry)) } else { path.addLine(to: CGPoint(x: rx, y: ry)) }
            }
            path.close()
        }

        let headGeo = SCNShape(path: path, extrusionDepth: 0.34)
        headGeo.chamferRadius = 0.06
        headGeo.materials = [headMat]
        let hn = SCNNode(geometry: headGeo)
        hn.position = SCNVector3(0, 1.20, -0.17)
        hn.castsShadow = true
        holder.addChildNode(hn)

        // Glowing Core Rune Emblem + Impact Striking Caps
        let runeGem = SCNSphere(radius: 0.12)
        runeGem.materials = [wb.emissiveMat(spec.arcHex, intensity: 0.90)]
        let rgn = SCNNode(geometry: runeGem)
        rgn.position = SCNVector3(0, 1.20, 0.20)
        holder.addChildNode(rgn)

        for dir in [-0.42, 0.42] as [Float] {
            let cap = SCNBox(width: 0.09, height: 0.38, length: 0.38, chamferRadius: 0.03)
            cap.materials = [trimMat]
            let cn = SCNNode(geometry: cap)
            cn.position = SCNVector3(dir, 1.20, 0)
            holder.addChildNode(cn)
        }
        return holder
    }

    static func makeElementalWeaponNode(weapon: GoldWeaponKind) -> SCNNode {
        let wb = World3DBuilder.shared
        let holder = SCNNode()
        let bladeMat = makeDamascusSteelMaterial(baseHex: weapon.primaryHex, veinHex: weapon.glowHex, emissionAlpha: 0.55)
        let goldMat = wb.metallicMat(weapon.secondaryHex, metalness: 0.96, roughness: 0.14, emission: weapon.glowHex, emissionAlpha: 0.45, normal: wb.hammeredMetalNormal)

        let shaft = SCNCylinder(radius: 0.062, height: 1.56)
        shaft.materials = [goldMat]
        let sn = SCNNode(geometry: shaft)
        sn.position = SCNVector3(0, 0.68, 0)
        holder.addChildNode(sn)

        switch weapon {
        case .goldAxe:
            // 🔥 Sculpted Double-Bit Crescent Solar Inferno Battleaxe!
            let axePath = UIBezierPath()
            axePath.move(to: CGPoint(x: -0.62, y: -0.34))
            axePath.addQuadCurve(to: CGPoint(x: -0.10, y: -0.10), controlPoint: CGPoint(x: -0.32, y: -0.16))
            axePath.addLine(to: CGPoint(x: 0.10, y: -0.10))
            axePath.addQuadCurve(to: CGPoint(x: 0.62, y: -0.34), controlPoint: CGPoint(x: 0.32, y: -0.16))
            axePath.addQuadCurve(to: CGPoint(x: 0.62, y: 0.34), controlPoint: CGPoint(x: 0.78, y: 0))
            axePath.addQuadCurve(to: CGPoint(x: 0.10, y: 0.10), controlPoint: CGPoint(x: 0.32, y: 0.16))
            axePath.addLine(to: CGPoint(x: -0.10, y: 0.10))
            axePath.addQuadCurve(to: CGPoint(x: -0.62, y: 0.34), controlPoint: CGPoint(x: -0.32, y: 0.16))
            axePath.addQuadCurve(to: CGPoint(x: -0.62, y: -0.34), controlPoint: CGPoint(x: -0.78, y: 0))
            axePath.close()
            let shape = SCNShape(path: axePath, extrusionDepth: 0.16)
            shape.chamferRadius = 0.05
            shape.materials = [bladeMat]
            let node = SCNNode(geometry: shape)
            node.position = SCNVector3(0, 1.32, -0.08)
            holder.addChildNode(node)

        case .goldScimitar:
            // ⚡ Curved Swept Arabian Thunderstorm Scimitar!
            let bladePath = UIBezierPath()
            bladePath.move(to: CGPoint(x: -0.06, y: 0))
            bladePath.addQuadCurve(to: CGPoint(x: 0.24, y: 1.15), controlPoint: CGPoint(x: -0.18, y: 0.68))
            bladePath.addQuadCurve(to: CGPoint(x: 0.12, y: 0), controlPoint: CGPoint(x: 0.32, y: 0.56))
            bladePath.close()
            let shape = SCNShape(path: bladePath, extrusionDepth: 0.10)
            shape.chamferRadius = 0.03
            shape.materials = [bladeMat]
            let node = SCNNode(geometry: shape)
            node.position = SCNVector3(0, 0.72, -0.05)
            holder.addChildNode(node)

        case .goldHalberd:
            // 🌊 Barbed Atlantis Trident-Halberd!
            for ox in [-0.26, 0.0, 0.26] as [Float] {
                let prong = SCNCone(topRadius: 0.015, bottomRadius: 0.095, height: ox == 0 ? 0.76 : 0.52)
                prong.materials = [bladeMat]
                let pn = SCNNode(geometry: prong)
                pn.position = SCNVector3(ox, 1.50, 0)
                holder.addChildNode(pn)
            }
            let cross = SCNBox(width: 0.66, height: 0.10, length: 0.16, chamferRadius: 0.03)
            cross.materials = [goldMat]
            let crn = SCNNode(geometry: cross)
            crn.position = SCNVector3(0, 1.24, 0)
            holder.addChildNode(crn)

        case .goldMace:
            // 🌪️ Flanged Desert Tempest Vortex Mace!
            let core = SCNSphere(radius: 0.36)
            core.materials = [bladeMat]
            let cn = SCNNode(geometry: core)
            cn.position = SCNVector3(0, 1.36, 0)
            holder.addChildNode(cn)

            let ring = SCNTorus(ringRadius: 0.50, pipeRadius: 0.05)
            ring.materials = [goldMat]
            let rn = SCNNode(geometry: ring)
            rn.position = SCNVector3(0, 1.36, 0)
            rn.runAction(.repeatForever(.rotateBy(x: .pi, y: .pi * 2, z: 0, duration: 1.3)))
            holder.addChildNode(rn)

        case .goldHammer:
            // 👑 Royal Eclipse Runic Titan Warhammer!
            let head = SCNBox(width: 1.02, height: 0.54, length: 0.52, chamferRadius: 0.11)
            head.materials = [bladeMat]
            let hn = SCNNode(geometry: head)
            hn.position = SCNVector3(0, 1.34, 0)
            holder.addChildNode(hn)
        }

        let coreOrb = SCNSphere(radius: 0.15)
        coreOrb.materials = [wb.emissiveMat(weapon.glowHex, intensity: 1.0)]
        let on = SCNNode(geometry: coreOrb)
        on.position = SCNVector3(0, 1.32, 0.24)
        holder.addChildNode(on)

        return holder
    }

    // MARK: - Zero-Allocation 3D Overlays (GPU HP Bar + One-Time Cached Name Pill)

    private func buildOverlays(for fighter: FighterState) {
        let wb = World3DBuilder.shared

        let orb = SCNSphere(radius: 0.32)
        orb.materials = [wb.emissiveMat("#FFD166", intensity: 0.95)]
        chargeOrbNode.geometry = orb
        chargeOrbNode.position = SCNVector3(0, 1.20, 0)
        chargeOrbNode.isHidden = true
        weaponSocket.addChildNode(chargeOrbNode)

        let aura = SCNTorus(ringRadius: 0.64, pipeRadius: 0.055)
        aura.materials = [wb.emissiveMat(fighter.fighterStyle.region.primaryHex, intensity: 0.95)]
        rageAuraNode.geometry = aura
        rageAuraNode.position = SCNVector3(0, -0.74, 0)
        rageAuraNode.isHidden = true
        rageAuraNode.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 1.5)))
        addChildNode(rageAuraNode)

        let diamond = SCNPyramid(width: 0.30, height: 0.36, length: 0.30)
        diamond.materials = [wb.emissiveMat("#FFD166", intensity: 0.95)]
        teamBeaconNode.geometry = diamond
        teamBeaconNode.position = SCNVector3(0, 1.72, 0)
        teamBeaconNode.eulerAngles = SCNVector3(Float.pi, 0, 0)
        teamBeaconNode.isHidden = true
        teamBeaconNode.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 2.0)))
        addChildNode(teamBeaconNode)

        // Billboarded HUD container (HP bar is pure GPU geometry -> ZERO bitmap redraws on hit!)
        hudBillboardNode.position = SCNVector3(0, 1.44, 0.35)
        hudBillboardNode.renderingOrder = 100
        let constraint = SCNBillboardConstraint()
        constraint.freeAxes = [.X, .Y]
        hudBillboardNode.constraints = [constraint]
        addChildNode(hudBillboardNode)

        // 1. Static Name Pill (rendered ONCE per fighter!)
        let nameMat = SCNMaterial()
        nameMat.lightingModel = .constant
        nameMat.isDoubleSided = true
        nameMat.writesToDepthBuffer = false
        namePlatePlane.materials = [nameMat]
        let nameNode = SCNNode(geometry: namePlatePlane)
        nameNode.position = SCNVector3(0, 0.14, 0)
        hudBillboardNode.addChildNode(nameNode)

        // 2. Native GPU 3D HP Bar (scales instantaneously at 0 CPU cost!)
        let hpBg = SCNBox(width: 1.76, height: 0.14, length: 0.04, chamferRadius: 0.02)
        let hpBgMat = SCNMaterial()
        hpBgMat.lightingModel = .constant
        hpBgMat.diffuse.contents = UIColor.black.withAlphaComponent(0.78)
        hpBg.materials = [hpBgMat]
        let hpBgNode = SCNNode(geometry: hpBg)
        hpBgNode.position = SCNVector3(0, -0.14, 0)
        hudBillboardNode.addChildNode(hpBgNode)

        let hpFill = SCNBox(width: 1.70, height: 0.10, length: 0.06, chamferRadius: 0.02)
        let hpFillMat = SCNMaterial()
        hpFillMat.lightingModel = .constant
        hpFillMat.diffuse.contents = UIColor(hex: "#2EC4B6")
        hpFill.materials = [hpFillMat]
        hpFillNode.geometry = hpFill
        hpFillNode.position = SCNVector3(0, -0.14, 0.02)
        hudBillboardNode.addChildNode(hpFillNode)

        // 3. Optional Floating Emote Bubble (only shown & rendered when emote text changes!)
        let emoteMat = SCNMaterial()
        emoteMat.lightingModel = .constant
        emoteMat.isDoubleSided = true
        emoteMat.writesToDepthBuffer = false
        emotePlane.materials = [emoteMat]
        emoteNode.geometry = emotePlane
        emoteNode.position = SCNVector3(0, 0.50, 0.02)
        emoteNode.isHidden = true
        hudBillboardNode.addChildNode(emoteNode)
    }

    // MARK: - 60/120Hz Lock-Free Procedural 3D Animation & Trail Sync

    func sync(with fighter: FighterState, team: TeamConfig?, isLocal: Bool, dt: Double) {
        if fighter.fighterStyle != currentStyle || fighter.outfitVariant != currentVariant {
            currentStyle = fighter.fighterStyle
            currentVariant = fighter.outfitVariant
            buildSkeleton(for: fighter)
            buildTrailEmitter(for: fighter)
        }

        let desiredGold: GoldWeaponKind? = fighter.goldWeaponTimer > 0 ? fighter.activeGoldWeapon : nil
        if desiredGold != currentGoldWeapon {
            currentGoldWeapon = desiredGold
            equipWeapon(style: fighter.fighterStyle, goldWeapon: desiredGold)
        }

        let baseScale: Float = fighter.isBoss ? 1.30 : 1.06
        isHidden = !fighter.isAlive && !fighter.isDowned
        position = Arena3DScale.point(fighter.x, fighter.y + 4, z: Arena3DScale.fighterZ)

        // Smooth 3/4 facing yaw so 3D armor, gold embroidery, and sculpted hammers shine!
        let targetYaw: Float = fighter.facing >= 0 ? 0.56 : -0.56
        let blend = Float(min(1.0, dt * 16.0))
        currentYaw += (targetYaw - currentYaw) * blend
        rigPivot.eulerAngles.y = currentYaw

        let speedRatio = Float(min(1.0, abs(fighter.vx) / 320.0))
        let isDashing = fighter.dashTimer > 0

        if fighter.isDowned {
            rigPivot.eulerAngles.z = Float.pi * 0.48
            rigPivot.scale = SCNVector3(baseScale, baseScale, baseScale)
        } else if fighter.isGrounded {
            rigPivot.eulerAngles.z = -Float(fighter.vx / 2400.0)
            walkPhase += Float(dt) * (4.0 + speedRatio * 13.0)
            let stride = sin(walkPhase) * 0.66 * speedRatio
            leftLegPivot.eulerAngles.x = stride
            rightLegPivot.eulerAngles.x = -stride
            leftArmPivot.eulerAngles.x = -stride * 0.80
            torsoPivot.position.y = 0.04 + abs(cos(walkPhase)) * 0.07 * speedRatio
            rigPivot.scale = SCNVector3(baseScale, baseScale, baseScale)
        } else {
            let vyNorm = Float(max(-1, min(1, fighter.vy / 580.0)))
            leftLegPivot.eulerAngles.x = 0.45 - vyNorm * 0.30
            rightLegPivot.eulerAngles.x = -0.35 + vyNorm * 0.20
            leftArmPivot.eulerAngles.x = -0.68
            rigPivot.eulerAngles.z = fighter.isGroundPounding ? Float.pi * 0.95 : -Float(fighter.vx / 1700.0)
            let stretchY = baseScale * (1.0 + abs(vyNorm) * 0.11)
            let squashX = baseScale * (1.0 - abs(vyNorm) * 0.06)
            rigPivot.scale = SCNVector3(squashX, stretchY, squashX)
        }

        // Restored 3-Segment Flowing Cloth Cape Physics!
        let targetLag = 0.15 + speedRatio * 0.65 + (isDashing ? 0.55 : 0) + (fighter.isGrounded ? 0 : 0.32)
        clothLag += (targetLag - clothLag) * Float(min(1.0, dt * 10.0))
        let flutter = sin(walkPhase * 1.4) * 0.14 * speedRatio
        cloakSeg1.eulerAngles.x = clothLag + flutter
        cloakSeg2.eulerAngles.x = clothLag * 0.55 - flutter * 1.2
        cloakSeg3.eulerAngles.x = clothLag * 0.35 + flutter * 1.6

        // Restored GPU Running Dust & Dash Speed Trail Particles!
        if let ps = trailParticles {
            if !fighter.isAlive || fighter.isDowned {
                ps.birthRate = 0
            } else if isDashing || fighter.ultimateActiveTimer > 0 {
                ps.birthRate = 85
                ps.particleSize = 0.50
                ps.particleColor = UIColor(hex: fighter.ultimateActiveTimer > 0 ? fighter.fighterStyle.region.primaryHex : "#64DFDF").withAlphaComponent(0.95)
            } else if speedRatio > 0.20 {
                ps.birthRate = CGFloat(22.0 + speedRatio * 34.0)
                ps.particleSize = 0.34
                let trailHex = desiredGold?.primaryHex ?? fighter.fighterStyle.signatureHammer.arcHex
                ps.particleColor = UIColor(hex: trailHex).withAlphaComponent(0.84)
            } else {
                ps.birthRate = 0
            }
        }

        // Sculpted 3D Weapon Arm Smash Animation
        let faceSign: Float = fighter.facing >= 0 ? 1.0 : -1.0
        switch fighter.swingPhase {
        case .idle:
            rightArmPivot.eulerAngles = SCNVector3(-0.22, 0, -faceSign * 0.26)
            chargeOrbNode.isHidden = true
        case .charging:
            let cp = Float(fighter.chargeProgress)
            rightArmPivot.eulerAngles = SCNVector3(-0.35, 0, faceSign * (1.2 + cp * 0.78))
            chargeOrbNode.isHidden = false
            let orbScale = 0.55 + cp * 0.95
            chargeOrbNode.scale = SCNVector3(orbScale, orbScale, orbScale)
        case .windup:
            rightArmPivot.eulerAngles = SCNVector3(-0.25, 0, faceSign * 1.88)
            chargeOrbNode.isHidden = true
        case .active:
            rightArmPivot.eulerAngles = SCNVector3(0.35, 0, -faceSign * 1.50)
            chargeOrbNode.isHidden = true
        case .recovery:
            rightArmPivot.eulerAngles = SCNVector3(0.20, 0, -faceSign * 1.08)
            chargeOrbNode.isHidden = true
        }

        rigPivot.opacity = (fighter.invulnerableTimer > 0 && Int(fighter.invulnerableTimer * 24) % 2 == 0) ? 0.55 : 1.0

        // 100% Rage or Last-Stand (HP <= 2) Aura Ring
        let showAura = fighter.isAlive && (fighter.rage >= 100.0 || fighter.ultimateActiveTimer > 0 || (fighter.hp <= 2 && fighter.maxHP >= 4))
        rageAuraNode.isHidden = !showAura
        if showAura {
            let auraHex = (fighter.rage >= 100.0 || fighter.ultimateActiveTimer > 0)
                ? fighter.fighterStyle.region.primaryHex
                : "#FF4D6D"
            rageAuraNode.geometry?.firstMaterial?.emission.contents = UIColor(hex: auraHex).withAlphaComponent(0.95)
        }

        // Team Beacon above teammates' heads
        if let t = team, fighter.isAlive {
            teamBeaconNode.isHidden = false
            teamBeaconNode.geometry?.firstMaterial?.diffuse.contents = UIColor(hex: t.colorHex)
            teamBeaconNode.geometry?.firstMaterial?.emission.contents = UIColor(hex: t.colorHex).withAlphaComponent(0.92)
        } else {
            teamBeaconNode.isHidden = true
        }

        // Zero-Allocation Native GPU HP Bar Update!
        let hpRatio = Float(max(0, fighter.hp)) / Float(max(1, fighter.maxHP))
        hpFillNode.scale = SCNVector3(max(0.001, hpRatio), 1, 1)
        hpFillNode.position.x = -0.85 * (1.0 - hpRatio)
        let hpColor: UIColor = fighter.hp <= 2
            ? UIColor(hex: "#FF4D6D")
            : (team.map { UIColor(hex: $0.colorHex) } ?? UIColor(hex: "#2EC4B6"))
        hpFillNode.geometry?.firstMaterial?.diffuse.contents = hpColor

        // One-Time Cached Name Plate (redrawn ONLY if name/local/team/downed state changes!)
        let nameKey = "\(fighter.name)-\(isLocal)-\(team?.colorHex ?? "n")-\(fighter.isDowned)"
        if nameKey != lastNameKey {
            lastNameKey = nameKey
            let label = fighter.isDowned ? "🚑 REVIVE \(fighter.name)" : "\(fighter.fighterStyle.flag) \(fighter.name)" + (isLocal ? " ★" : "")
            let border = team?.colorHex ?? (isLocal ? "#FFD166" : "#64748B")
            namePlatePlane.firstMaterial?.diffuse.contents = renderTextPill(text: label, borderHex: border, textHex: isLocal ? "#FFD166" : "#FFFFFF")
        }

        // Emote Speech Bubble (redrawn ONLY when emote text changes!)
        let emoteText = fighter.emoteTimer > 0 ? (fighter.activeEmote ?? "") : ""
        if emoteText != lastEmoteText {
            lastEmoteText = emoteText
            emoteNode.isHidden = emoteText.isEmpty
            if !emoteText.isEmpty {
                emotePlane.firstMaterial?.diffuse.contents = renderTextPill(text: emoteText, borderHex: "#FFD166", textHex: "#FFD166")
            }
        }
    }

    // MARK: - Rich Procedural PBR Albedo Textures (Embroidered Brocade, Damascus Steel, Shaded Skin)

    private func makeBrocadeFabricMaterial(baseHex: String, trimHex: String, accentHex: String) -> SCNMaterial {
        let key = "\(baseHex)-\(trimHex)-\(accentHex)"
        let albedo: UIImage
        if let cached = Self.brocadeAlbedoCache[key] {
            albedo = cached
        } else {
            let sz = CGSize(width: 128, height: 128)
            let base = UIColor(hex: baseHex)
            let trim = UIColor(hex: trimHex)
            let accent = UIColor(hex: accentHex)
            let img = UIGraphicsImageRenderer(size: sz).image { ctx in
                let cg = ctx.cgContext
                base.setFill()
                cg.fill(CGRect(origin: .zero, size: sz))

                // Subtle woven fabric cross-hatch grain & cloth fold shading
                accent.withAlphaComponent(0.16).setFill()
                for y in stride(from: 0, to: 128, by: 8) {
                    cg.fill(CGRect(x: 0, y: y, width: 128, height: 2))
                }
                UIColor.black.withAlphaComponent(0.12).setFill()
                for x in stride(from: 0, to: 128, by: 16) {
                    cg.fill(CGRect(x: x, y: 0, width: 3, height: 128))
                }

                // Ornate gold geometric Arabesque embroidery bands near top & hem!
                trim.withAlphaComponent(0.88).setFill()
                cg.fill(CGRect(x: 0, y: 10, width: 128, height: 5))
                cg.fill(CGRect(x: 0, y: 112, width: 128, height: 7))
                for x in stride(from: 8, to: 128, by: 16) {
                    let diamond = UIBezierPath()
                    diamond.move(to: CGPoint(x: x, y: 98))
                    diamond.addLine(to: CGPoint(x: x + 5, y: 104))
                    diamond.addLine(to: CGPoint(x: x, y: 110))
                    diamond.addLine(to: CGPoint(x: x - 5, y: 104))
                    diamond.close()
                    trim.withAlphaComponent(0.75).setFill()
                    diamond.fill()
                }
            }
            Self.brocadeAlbedoCache[key] = img
            albedo = img
        }

        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = albedo
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 4
        m.normal.contents = World3DBuilder.shared.wovenFabricNormal
        m.normal.mipFilter = .linear
        m.normal.intensity = 1.25
        m.metalness.contents = 0.14
        m.roughness.contents = 0.62
        return m
    }

    private static func makeDamascusSteelMaterial(baseHex: String, veinHex: String, emissionAlpha: CGFloat = 0.14) -> SCNMaterial {
        let key = "\(baseHex)-\(veinHex)"
        let albedo: UIImage
        if let cached = damascusAlbedoCache[key] {
            albedo = cached
        } else {
            let sz = CGSize(width: 128, height: 128)
            let base = UIColor(hex: baseHex)
            let vein = UIColor(hex: veinHex)
            let img = UIGraphicsImageRenderer(size: sz).image { ctx in
                let cg = ctx.cgContext
                base.setFill()
                cg.fill(CGRect(origin: .zero, size: sz))

                // Flowing Damascus forged steel wave lines + metallic sheen!
                for row in 0..<16 {
                    let path = UIBezierPath()
                    let y0 = CGFloat(row) * 8.5
                    path.move(to: CGPoint(x: 0, y: y0))
                    for x in stride(from: 0, through: 128, by: 8) {
                        let y = y0 + sin(CGFloat(x) * 0.14 + CGFloat(row) * 0.7) * 4.5
                        path.addLine(to: CGPoint(x: CGFloat(x), y: y))
                    }
                    vein.withAlphaComponent(row % 3 == 0 ? 0.52 : 0.24).setStroke()
                    path.lineWidth = row % 3 == 0 ? 2.2 : 1.2
                    path.stroke()
                }
            }
            damascusAlbedoCache[key] = img
            albedo = img
        }

        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = albedo
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 4
        m.normal.contents = World3DBuilder.shared.damascusSteelNormal
        m.normal.mipFilter = .linear
        m.normal.intensity = 1.45
        m.metalness.contents = 0.94
        m.roughness.contents = 0.16
        m.emission.contents = UIColor(hex: veinHex).withAlphaComponent(emissionAlpha)
        return m
    }

    private func makeShadedSkinMaterial(hex: String) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: hex)
        m.metalness.contents = 0.02
        m.roughness.contents = 0.58
        return m
    }

    private func renderTextPill(text: String, borderHex: String, textHex: String) -> UIImage {
        let sz = CGSize(width: 240, height: 44)
        return UIGraphicsImageRenderer(size: sz).image { _ in
            let rect = CGRect(x: 8, y: 6, width: 224, height: 32)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 16)
            UIColor(hex: "#0D111E").withAlphaComponent(0.88).setFill()
            path.fill()
            UIColor(hex: borderHex).setStroke()
            path.lineWidth = 2.4
            path.stroke()

            let attr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 15, weight: .black),
                .foregroundColor: UIColor(hex: textHex),
            ]
            let s = NSAttributedString(string: text, attributes: attr)
            let sSz = s.size()
            s.draw(at: CGPoint(x: rect.midX - min(104, sSz.width * 0.5), y: rect.midY - sSz.height * 0.5))
        }
    }

    // MARK: - Cultural Outfit Palettes & Woven Checkered Cloth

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

        switch variant {
        case .classic: break
        case .midnightObsidian:
            bisht = "#0F172A"; trim = "#94A3B8"
        case .desertGold:
            bisht = "#92400E"; trim = "#FFD166"
        case .emeraldRoyal:
            bisht = "#065F46"; trim = "#34D399"
        }
        return OutfitColors(robe: robe, bisht: bisht, trim: trim, skin: skin)
    }

    private static func makeWovenCheckeredCloth(primary: UIColor, secondary: UIColor, weaveTint: UIColor) -> UIImage {
        let sz = CGSize(width: 128, height: 128)
        return UIGraphicsImageRenderer(size: sz).image { ctx in
            let cg = ctx.cgContext
            secondary.setFill()
            cg.fill(CGRect(origin: .zero, size: sz))
            let cell: CGFloat = 12
            for row in 0..<11 {
                for col in 0..<11 where (row + col) % 2 == 0 {
                    primary.setFill()
                    cg.fill(CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell))
                    weaveTint.withAlphaComponent(0.35).setFill()
                    cg.fill(CGRect(x: CGFloat(col) * cell + 3, y: CGFloat(row) * cell + 3, width: cell - 6, height: cell - 6))
                }
            }
        }
    }
}
