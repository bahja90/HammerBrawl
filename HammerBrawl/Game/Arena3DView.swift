import SceneKit
import SwiftUI
import UIKit

/// True 3D PBR Metal SceneKit Arena View (2.5D Smash-Bros Side Perspective, up to 120Hz ProMotion).
public struct Arena3DView: UIViewRepresentable {
    @ObservedObject var session: SessionController

    public init(session: SessionController) {
        self.session = session
    }

    public func makeCoordinator() -> Arena3DRenderer {
        Arena3DRenderer()
    }

    public func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: [
            SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue,
        ])
        view.backgroundColor = UIColor(hex: "#080D1C")
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = max(60, min(120, UIScreen.main.maximumFramesPerSecond))
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.isPlaying = true
        view.loops = true

        let renderer = context.coordinator
        renderer.configure(localPlayerId: session.localPlayerId)
        renderer.applySnapshot(session.snapshot)

        view.scene = renderer.scene
        view.pointOfView = renderer.cameraNode
        view.delegate = renderer

        session.onSnapshotUpdated = { [weak renderer] snap in
            Task { @MainActor in
                renderer?.applySnapshot(snap)
            }
        }
        return view
    }

    public func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.configure(localPlayerId: session.localPlayerId)
        context.coordinator.setSpectateTarget(session.spectateTargetId)
    }
}

/// Drives the live 3D SceneKit world at 60–120Hz from Hammer Brawl's deterministic `GameSnapshot` stream.
@MainActor
public final class Arena3DRenderer: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let cameraNode = SCNNode()

    private let staticWorldLayer = SCNNode()
    private let dynamicWorldLayer = SCNNode()
    private let fighterLayer = SCNNode()
    private let fxLayer = SCNNode()

    private var currentMapId: ArenaMapId = .neonCybergrid
    private var arenaMap: ArenaMap = .neonCybergrid
    private var hasBuiltInitialMap = false

    private var fighterNodes: [String: Fighter3DNode] = [:]
    private var movingPlatformNodes: [String: SCNNode] = [:]
    private var barricadeNodes: [String: SCNNode] = [:]
    private var worldToyNodes: [String: SCNNode] = [:]
    private var pickupNodes: [UInt64: SCNNode] = [:]
    private var crownNode: SCNNode?
    private let stormFrameNode = SCNNode()
    private let hazardNode = SCNNode()
    private let victorySpotlightNode = SCNNode()

    private var latestSnapshot: GameSnapshot?
    private var localPlayerId: String = ""
    private var spectateTargetId: String? = nil
    private var lastEventId: UInt64 = 0
    private var lastFrameTime: TimeInterval = 0
    private var shakeTrauma: Float = 0

    // Smoothed 3D camera state
    private var camX: Float = 22.4
    private var camY: Float = 11.0
    private var camZ: Float = 24.0
    private var camYaw: Float = 0.0

    override init() {
        super.init()
        setupSceneGraph()
    }

    private func setupSceneGraph() {
        scene.rootNode.addChildNode(staticWorldLayer)
        scene.rootNode.addChildNode(dynamicWorldLayer)
        scene.rootNode.addChildNode(fighterLayer)
        scene.rootNode.addChildNode(fxLayer)

        // True 3D Perspective Side-View Camera (Smash-Bros style 38° FOV with crisp depth parallax!)
        let cam = SCNCamera()
        cam.fieldOfView = 38
        cam.zNear = 0.5
        cam.zFar = 140
        cam.wantsHDR = true
        cam.bloomIntensity = 0.42
        cam.bloomThreshold = 0.82
        cam.bloomBlurRadius = 6.0
        cameraNode.camera = cam
        cameraNode.position = SCNVector3(camX, camY, camZ)
        scene.rootNode.addChildNode(cameraNode)

        // 3D Victory Golden Volumetric Spotlight Beam
        let cone = SCNCone(topRadius: 0.55, bottomRadius: 2.8, height: 10.0)
        let coneMat = SCNMaterial()
        coneMat.lightingModel = .constant
        coneMat.diffuse.contents = UIColor(hex: "#FFD166").withAlphaComponent(0.18)
        coneMat.isDoubleSided = true
        coneMat.writesToDepthBuffer = false
        cone.materials = [coneMat]
        victorySpotlightNode.geometry = cone
        victorySpotlightNode.isHidden = true
        scene.rootNode.addChildNode(victorySpotlightNode)

        // 3D Sudden Death Storm Frame + Stage Hazard containers
        stormFrameNode.isHidden = true
        scene.rootNode.addChildNode(stormFrameNode)

        hazardNode.isHidden = true
        scene.rootNode.addChildNode(hazardNode)
    }

    func configure(localPlayerId: String) {
        self.localPlayerId = localPlayerId
    }

    func setSpectateTarget(_ id: String?) {
        self.spectateTargetId = id
    }

    func applySnapshot(_ snapshot: GameSnapshot) {
        if !hasBuiltInitialMap || snapshot.mapId != currentMapId {
            hasBuiltInitialMap = true
            currentMapId = snapshot.mapId
            arenaMap = snapshot.mapId.map
            rebuildStaticMap()
            clearDynamicNodes()
        }
        latestSnapshot = snapshot
    }

    private func rebuildStaticMap() {
        World3DBuilder.shared.buildStaticWorld(for: arenaMap, into: staticWorldLayer, scene: scene)
        camX = Arena3DScale.toMeters(arenaMap.width * 0.5)
        camY = Arena3DScale.toMeters(arenaMap.height * 0.44)
        camZ = 24.0
    }

    private func clearDynamicNodes() {
        fighterNodes.values.forEach { $0.removeFromParentNode() }
        fighterNodes.removeAll()
        movingPlatformNodes.values.forEach { $0.removeFromParentNode() }
        movingPlatformNodes.removeAll()
        barricadeNodes.values.forEach { $0.removeFromParentNode() }
        barricadeNodes.removeAll()
        worldToyNodes.values.forEach { $0.removeFromParentNode() }
        worldToyNodes.removeAll()
        pickupNodes.values.forEach { $0.removeFromParentNode() }
        pickupNodes.removeAll()
        crownNode?.removeFromParentNode()
        crownNode = nil
        lastEventId = 0
    }

    // MARK: - SceneKit Render Loop (60–120Hz)

    public nonisolated func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        Task { @MainActor [weak self] in
            self?.stepFrame(time: time)
        }
    }

    private func stepFrame(time: TimeInterval) {
        let dt = lastFrameTime == 0 ? (1.0 / 60.0) : min(0.05, max(0.004, time - lastFrameTime))
        lastFrameTime = time
        guard let snap = latestSnapshot else { return }

        syncMovingPlatforms(snap)
        syncBarricades(snap)
        syncWorldToys(snap, time: time)
        syncPickups(snap, time: time)
        syncCrown(snap, time: time)
        syncStorm(snap)
        syncHazard(snap, time: time)
        syncFighters(snap, dt: dt)
        processEvents(snap)
        update3DCamera(snap, dt: dt, time: time)
    }

    // MARK: - 3D Entity Synchronization

    private func syncMovingPlatforms(_ snap: GameSnapshot) {
        let activeIds = Set(snap.movingPlatforms.map(\.id))
        for (id, node) in movingPlatformNodes where !activeIds.contains(id) {
            node.removeFromParentNode()
            movingPlatformNodes.removeValue(forKey: id)
        }
        for mp in snap.movingPlatforms {
            let node: SCNNode
            if let existing = movingPlatformNodes[mp.id] {
                node = existing
            } else {
                node = World3DBuilder.shared.makeMovingPlatformNode(size: CGSize(width: mp.w, height: mp.h), theme: arenaMap.theme)
                dynamicWorldLayer.addChildNode(node)
                movingPlatformNodes[mp.id] = node
            }
            node.position = Arena3DScale.point(mp.rect.midX, mp.rect.midY, z: 0)
        }
    }

    private func syncBarricades(_ snap: GameSnapshot) {
        let activeIds = Set(snap.barricades.map(\.id))
        for (id, node) in barricadeNodes where !activeIds.contains(id) {
            node.removeFromParentNode()
            barricadeNodes.removeValue(forKey: id)
        }
        for bar in snap.barricades {
            let node: SCNNode
            if let existing = barricadeNodes[bar.id] {
                node = existing
            } else {
                node = World3DBuilder.shared.makeBarricadeNode(size: CGSize(width: bar.rect.w, height: bar.rect.h), theme: arenaMap.theme)
                dynamicWorldLayer.addChildNode(node)
                barricadeNodes[bar.id] = node
            }
            node.isHidden = bar.isBroken
            node.position = Arena3DScale.point(bar.rect.midX, bar.rect.midY, z: 0)
            let hpRatio = Float(bar.hp) / Float(max(1, bar.maxHP))
            node.opacity = CGFloat(0.45 + 0.55 * hpRatio)
        }
    }

    private func syncWorldToys(_ snap: GameSnapshot, time: TimeInterval) {
        let activeIds = Set(snap.worldToys.map(\.id))
        for (id, node) in worldToyNodes where !activeIds.contains(id) {
            node.removeFromParentNode()
            worldToyNodes.removeValue(forKey: id)
        }
        for toy in snap.worldToys {
            let node: SCNNode
            if let existing = worldToyNodes[toy.id] {
                node = existing
            } else {
                node = World3DBuilder.shared.makeWorldToyNode(toy: toy)
                dynamicWorldLayer.addChildNode(node)
                worldToyNodes[toy.id] = node
            }
            node.isHidden = toy.isCollapsed
            let shakeX: Float = toy.isShaking ? Float(sin(time * 55)) * 0.08 : 0
            let shakeY: Float = toy.isShaking ? Float(cos(time * 48)) * 0.05 : 0
            node.position = SCNVector3(
                Arena3DScale.toMeters(toy.rect.midX) + shakeX,
                Arena3DScale.toMeters(toy.rect.midY) + shakeY,
                0
            )
            if toy.kind == .metroRailSwitch, let bulb = node.childNode(withName: "switchBulb", recursively: true) {
                let ready = toy.cooldown <= 0
                bulb.geometry?.firstMaterial?.emission.contents = UIColor(hex: ready ? "#FDE047" : "#475569").withAlphaComponent(ready ? 1.0 : 0.35)
            }
        }
    }

    private func syncPickups(_ snap: GameSnapshot, time: TimeInterval) {
        let activeIds = Set(snap.activePickups.map(\.id))
        for (id, node) in pickupNodes where !activeIds.contains(id) {
            node.removeFromParentNode()
            pickupNodes.removeValue(forKey: id)
        }
        for pickup in snap.activePickups {
            let node: SCNNode
            if let existing = pickupNodes[pickup.id] {
                node = existing
            } else {
                node = World3DBuilder.shared.makePickupNode(kind: pickup.kind)
                dynamicWorldLayer.addChildNode(node)
                pickupNodes[pickup.id] = node
            }
            let bob = Float(sin(time * 3.8 + Double(pickup.id))) * 0.16
            node.position = SCNVector3(
                Arena3DScale.toMeters(pickup.x),
                Arena3DScale.toMeters(pickup.y) + bob,
                0.15
            )
        }
    }

    private func syncCrown(_ snap: GameSnapshot, time: TimeInterval) {
        guard let c = snap.crown else {
            crownNode?.isHidden = true
            return
        }
        let node: SCNNode
        if let existing = crownNode {
            node = existing
        } else {
            node = World3DBuilder.shared.makeCrownNode()
            dynamicWorldLayer.addChildNode(node)
            crownNode = node
        }
        node.isHidden = false
        let bob = Float(sin(time * 4.2)) * 0.12
        if let hid = c.holderId, let holder = snap.fighters.first(where: { $0.id == hid && $0.isAlive }) {
            node.position = SCNVector3(Arena3DScale.toMeters(holder.x), Arena3DScale.toMeters(holder.y + 52) + bob, 0)
        } else {
            node.position = SCNVector3(Arena3DScale.toMeters(c.x), Arena3DScale.toMeters(c.y) + bob, 0)
        }
    }

    private func syncStorm(_ snap: GameSnapshot) {
        guard snap.storm.isActive else {
            stormFrameNode.isHidden = true
            return
        }
        stormFrameNode.isHidden = false
        if stormFrameNode.childNodes.isEmpty {
            let mat = World3DBuilder.shared.emissiveMat("#FF2A85", intensity: 0.95)
            for name in ["left", "right", "top", "bottom"] {
                let bar = SCNBox(width: 0.24, height: 0.24, length: 2.8, chamferRadius: 0.04)
                bar.materials = [mat]
                let n = SCNNode(geometry: bar)
                n.name = name
                stormFrameNode.addChildNode(n)
            }
        }
        let minX = Arena3DScale.toMeters(snap.storm.safeMinX)
        let maxX = Arena3DScale.toMeters(snap.storm.safeMaxX)
        let minY = Arena3DScale.toMeters(snap.storm.safeMinY)
        let maxY = Arena3DScale.toMeters(snap.storm.safeMaxY)
        let midX = (minX + maxX) * 0.5
        let midY = (minY + maxY) * 0.5
        let w = max(1, maxX - minX)
        let h = max(1, maxY - minY)

        if let l = stormFrameNode.childNode(withName: "left", recursively: false) {
            l.position = SCNVector3(minX, midY, 0); l.scale = SCNVector3(1, h / 0.24, 1)
        }
        if let r = stormFrameNode.childNode(withName: "right", recursively: false) {
            r.position = SCNVector3(maxX, midY, 0); r.scale = SCNVector3(1, h / 0.24, 1)
        }
        if let t = stormFrameNode.childNode(withName: "top", recursively: false) {
            t.position = SCNVector3(midX, maxY, 0); t.scale = SCNVector3(w / 0.24, 1, 1)
        }
        if let b = stormFrameNode.childNode(withName: "bottom", recursively: false) {
            b.position = SCNVector3(midX, minY, 0); b.scale = SCNVector3(w / 0.24, 1, 1)
        }
    }

    private func syncHazard(_ snap: GameSnapshot, time: TimeInterval) {
        guard let hz = snap.hazard, (hz.isTelegraphing || hz.isActive) else {
            hazardNode.isHidden = true
            return
        }
        hazardNode.isHidden = false
        if hazardNode.childNodes.isEmpty {
            let beam = SCNBox(width: 1.0, height: 1.0, length: 2.6, chamferRadius: 0.08)
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = UIColor(hex: "#FF4D29").withAlphaComponent(0.55)
            beam.materials = [m]
            let bn = SCNNode(geometry: beam)
            bn.name = "hazardBeam"
            hazardNode.addChildNode(bn)
        }
        if let bn = hazardNode.childNode(withName: "hazardBeam", recursively: false) {
            let bw = max(1.2, Arena3DScale.toMeters(hz.w))
            let bh = max(1.2, Arena3DScale.toMeters(hz.h))
            bn.position = Arena3DScale.point(hz.x, hz.y, z: 0.1)
            bn.scale = SCNVector3(bw, bh, 1)
            let pulse: CGFloat = hz.isTelegraphing ? (0.18 + 0.18 * CGFloat(abs(sin(time * 14)))) : 0.62
            let hex = hz.isTelegraphing ? "#FFD166" : "#FF4D29"
            bn.geometry?.firstMaterial?.diffuse.contents = UIColor(hex: hex).withAlphaComponent(pulse)
        }
    }

    private func syncFighters(_ snap: GameSnapshot, dt: Double) {
        let activeIds = Set(snap.fighters.map(\.id))
        for (id, node) in fighterNodes where !activeIds.contains(id) {
            node.removeFromParentNode()
            fighterNodes.removeValue(forKey: id)
        }
        for fighter in snap.fighters {
            let node: Fighter3DNode
            if let existing = fighterNodes[fighter.id] {
                node = existing
            } else {
                node = Fighter3DNode(fighter: fighter)
                fighterLayer.addChildNode(node)
                fighterNodes[fighter.id] = node
            }
            node.sync(
                with: fighter,
                team: snap.team(for: fighter),
                isLocal: fighter.id == localPlayerId,
                dt: dt
            )
        }
    }

    // MARK: - 3D Combat VFX Engine

    private func processEvents(_ snap: GameSnapshot) {
        for event in snap.events where event.id > lastEventId {
            lastEventId = event.id
            handleCombatEvent(event, in: snap)
        }
    }

    private func handleCombatEvent(_ event: CombatEvent, in snap: GameSnapshot) {
        let pos = Arena3DScale.point(event.x, event.y, z: 0.2)

        switch event.kind {
        case .hit:
            shakeTrauma = min(1.0, shakeTrauma + 0.28)
            spawn3DSparks(at: pos, hex: "#FFD166", count: 14, speed: 4.5)
            spawn3DShockwave(at: pos, hex: "#FF9F1C", maxRadius: 1.55)

        case .heavySwing:
            shakeTrauma = min(1.0, shakeTrauma + 0.16)
            spawn3DSparks(at: pos, hex: "#FFD166", count: 8, speed: 3.0)

        case .clash:
            shakeTrauma = min(1.0, shakeTrauma + 0.45)
            spawn3DShockwave(at: pos, hex: "#FFFFFF", maxRadius: 2.2)
            spawn3DSparks(at: pos, hex: "#38BDF8", count: 22, speed: 6.0)

        case .perfectParry:
            shakeTrauma = min(1.0, shakeTrauma + 0.42)
            spawn3DShockwave(at: pos, hex: "#64DFDF", maxRadius: 2.5)
            spawn3DSparks(at: pos, hex: "#64DFDF", count: 24, speed: 6.2)

        case .teamCrush:
            shakeTrauma = min(1.0, shakeTrauma + 0.58)
            spawn3DShockwave(at: pos, hex: "#FFD166", maxRadius: 3.0)
            spawn3DShockwave(at: pos, hex: "#64DFDF", maxRadius: 2.0)
            spawn3DSparks(at: pos, hex: "#FFD166", count: 28, speed: 7.2)

        case .wallSlam, .groundPoundLand:
            shakeTrauma = min(1.0, shakeTrauma + 0.36)
            spawn3DShockwave(at: pos, hex: "#FFB703", maxRadius: 2.1)
            spawn3DSparks(at: pos, hex: "#F59E0B", count: 16, speed: 5.0)

        case .barricadeHit:
            spawn3DSparks(at: pos, hex: "#D97706", count: 8, speed: 3.2)

        case .barricadeBreak:
            shakeTrauma = min(1.0, shakeTrauma + 0.32)
            spawn3DSparks(at: pos, hex: "#FFD166", count: 20, speed: 5.8)

        case .eliminated, .ringOutKO:
            shakeTrauma = min(1.0, shakeTrauma + 0.72)
            spawn3DShockwave(at: pos, hex: "#FF4D6D", maxRadius: 3.6)
            spawn3DShockwave(at: pos, hex: "#FFD166", maxRadius: 2.4)
            spawn3DSparks(at: pos, hex: "#FF4D6D", count: 32, speed: 8.2)
            spawn3DKOTumble(at: pos)

        case .ultimateCast:
            shakeTrauma = min(1.0, shakeTrauma + 0.78)
            let regionHex = snap.fighters.first(where: { $0.id == event.actorId })?.fighterStyle.region.primaryHex ?? "#FFD166"
            spawn3DUltimateBurst(at: pos, hex: regionHex)

        case .pickupCollect, .crownPickup, .teammateRevived:
            spawn3DShockwave(at: pos, hex: "#34D399", maxRadius: 2.0)
            spawn3DSparks(at: pos, hex: "#FFD166", count: 16, speed: 4.4)

        case .worldToyTrigger:
            spawn3DShockwave(at: pos, hex: "#00F5FF", maxRadius: 2.2)
            spawn3DSparks(at: pos, hex: "#00F5FF", count: 16, speed: 5.2)

        case .jumpPad, .dash:
            spawn3DSparks(at: pos, hex: "#64DFDF", count: 7, speed: 2.8)

        case .hazardHit:
            shakeTrauma = min(1.0, shakeTrauma + 0.50)
            spawn3DShockwave(at: pos, hex: "#FF4D29", maxRadius: 2.8)
            spawn3DSparks(at: pos, hex: "#FF4D29", count: 22, speed: 6.4)

        case .waveCleared, .roundWin, .seriesWin:
            spawn3DShockwave(at: pos, hex: "#FFD166", maxRadius: 4.0)
            spawn3DSparks(at: pos, hex: "#FFD166", count: 30, speed: 7.0)

        default:
            break
        }
    }

    private func spawn3DSparks(at pos: SCNVector3, hex: String, count: Int, speed: Float) {
        let mat = World3DBuilder.shared.emissiveMat(hex, intensity: 1.0)
        for _ in 0..<count {
            let shard = SCNBox(width: 0.14, height: 0.06, length: 0.06, chamferRadius: 0.02)
            shard.materials = [mat]
            let node = SCNNode(geometry: shard)
            node.position = pos
            fxLayer.addChildNode(node)

            let theta = Float.random(in: 0...(Float.pi * 2))
            let vz = Float.random(in: -0.45...0.75) * speed * 0.25
            let mag = Float.random(in: 0.45...1.0) * speed * 0.32
            let dx = CGFloat(cos(theta) * mag)
            let dy = CGFloat(sin(theta) * mag + 0.35)
            let dur = TimeInterval.random(in: 0.22...0.45)

            node.runAction(.sequence([
                .group([
                    .moveBy(x: dx, y: dy, z: CGFloat(vz), duration: dur),
                    .rotateBy(x: .pi * 2, y: .pi * 3, z: .pi, duration: dur),
                    .scale(to: 0.1, duration: dur),
                    .fadeOut(duration: dur),
                ]),
                .removeFromParentNode(),
            ]))
        }
    }

    private func spawn3DShockwave(at pos: SCNVector3, hex: String, maxRadius: Float) {
        let ring = SCNTorus(ringRadius: 0.35, pipeRadius: 0.065)
        ring.materials = [World3DBuilder.shared.emissiveMat(hex, intensity: 1.0)]
        let node = SCNNode(geometry: ring)
        node.position = pos
        node.eulerAngles = SCNVector3(Float.pi * 0.5, 0, 0)
        fxLayer.addChildNode(node)

        let scale = CGFloat(maxRadius / 0.35)
        node.runAction(.sequence([
            .group([
                .scale(to: scale, duration: 0.26),
                .fadeOut(duration: 0.26),
            ]),
            .removeFromParentNode(),
        ]))
    }

    private func spawn3DKOTumble(at pos: SCNVector3) {
        let hammer = SCNBox(width: 0.62, height: 0.34, length: 0.32, chamferRadius: 0.06)
        hammer.materials = [World3DBuilder.shared.metallicMat("#FFD166", metalness: 0.92, roughness: 0.18)]
        let node = SCNNode(geometry: hammer)
        node.position = pos
        fxLayer.addChildNode(node)

        let dx = CGFloat(Float.random(in: -2.8...2.8))
        let dz = CGFloat(Float.random(in: 2.2...5.0)) // Tumbles outward toward the 3D camera!
        node.runAction(.sequence([
            .group([
                .moveBy(x: dx, y: 2.4, z: dz, duration: 0.72),
                .rotateBy(x: .pi * 5, y: .pi * 4, z: .pi * 3, duration: 0.72),
                .fadeOut(duration: 0.72),
            ]),
            .removeFromParentNode(),
        ]))
    }

    private func spawn3DUltimateBurst(at pos: SCNVector3, hex: String) {
        let sphere = SCNSphere(radius: 0.65)
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = UIColor(hex: hex).withAlphaComponent(0.55)
        sphere.materials = [mat]
        let node = SCNNode(geometry: sphere)
        node.position = pos
        fxLayer.addChildNode(node)

        node.runAction(.sequence([
            .group([
                .scale(to: 5.2, duration: 0.42),
                .fadeOut(duration: 0.42),
            ]),
            .removeFromParentNode(),
        ]))
        spawn3DShockwave(at: pos, hex: hex, maxRadius: 4.2)
        spawn3DSparks(at: pos, hex: hex, count: 34, speed: 8.5)
    }

    // MARK: - Dynamic 3D Perspective Camera (Side-View + Subtle 3D Tilt + Winner Zoom!)

    private func update3DCamera(_ snap: GameSnapshot, dt: Double, time: TimeInterval) {
        let worldW = Arena3DScale.toMeters(arenaMap.width)
        let worldH = Arena3DScale.toMeters(arenaMap.height)
        let alive = snap.fighters.filter(\.isAlive)

        var targetX = worldW * 0.5
        var targetY = worldH * 0.46
        var targetZ: Float = 24.5
        var targetYaw: Float = 0.0

        if snap.phase == .roundOver,
           let winId = snap.winnerId,
           let winner = snap.fighters.first(where: { $0.id == winId })
        {
            // Dramatic 3D Champion Close-Up + Golden Volumetric Spotlight Beam!
            targetX = Arena3DScale.toMeters(winner.x)
            targetY = Arena3DScale.toMeters(winner.y) + 0.5
            targetZ = 10.5
            targetYaw = Float(sin(time * 0.8)) * 0.14
            victorySpotlightNode.isHidden = false
            victorySpotlightNode.position = SCNVector3(targetX, targetY + 4.4, 0)
        } else {
            victorySpotlightNode.isHidden = true

            // Focus on local player if alive, or spectated fighter, or center of live brawl
            let focusFighter: FighterState? = {
                if let me = alive.first(where: { $0.id == localPlayerId }) { return me }
                if let sid = spectateTargetId, let sp = alive.first(where: { $0.id == sid }) { return sp }
                return alive.first
            }()

            if alive.count == 2 && snap.isFinalDuel {
                // Cinematic 1v1 Final Duel 3D framing!
                let a = alive[0], b = alive[1]
                targetX = Arena3DScale.toMeters((a.x + b.x) * 0.5)
                targetY = Arena3DScale.toMeters((a.y + b.y) * 0.5) + 0.8
                let span = Arena3DScale.toMeters(hypot(a.x - b.x, a.y - b.y))
                targetZ = max(14.5, min(26.5, 11.5 + span * 1.15))
            } else if let me = focusFighter {
                // Tight responsive 3D side-view tracking with look-ahead & subtle 3D depth parallax!
                let lookAhead = Float(me.facing) * 1.8 + Float(me.vx) * 0.004
                targetX = Arena3DScale.toMeters(me.x) + lookAhead
                targetY = Arena3DScale.toMeters(me.y) + 1.0
                targetZ = 18.8
                // Subtle ±5° 3D camera yaw as you move across the arena so you see the 3D sides of every block!
                targetYaw = max(-0.09, min(0.09, (targetX - worldW * 0.5) * 0.004))
            }
        }

        // Clamp comfortably inside the 3D arena
        targetX = max(7.0, min(worldW - 7.0, targetX))
        targetY = max(5.2, min(worldH - 4.8, targetY))

        let lerp = Float(min(1.0, dt * 6.5))
        camX += (targetX - camX) * lerp
        camY += (targetY - camY) * lerp
        camZ += (targetZ - camZ) * lerp
        camYaw += (targetYaw - camYaw) * lerp

        // Decaying 3D Impact Trauma Shake
        var shakeX: Float = 0
        var shakeY: Float = 0
        if shakeTrauma > 0.001 {
            let mag = shakeTrauma * shakeTrauma * 0.55
            shakeX = Float.random(in: -mag...mag)
            shakeY = Float.random(in: -mag...mag)
            shakeTrauma = max(0, shakeTrauma - Float(dt) * 2.2)
        }

        cameraNode.position = SCNVector3(camX + shakeX, camY + shakeY, camZ)
        cameraNode.eulerAngles = SCNVector3(-0.04, camYaw, 0)
    }
}
