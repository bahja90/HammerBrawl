import SpriteKit
import UIKit

/// Polished 2D SpriteKit renderer supporting all 3 multi-level choke-point arenas,
/// animated multi-part warhammer brawlers, moving lifts, smashable barricades,
/// choke-point power-up shrines, ragdoll K.O. bursts, and dynamic camera framing.
public final class ArenaScene: SKScene {
    private var currentMapId: ArenaMapId = .neonCybergrid
    private var arenaMap: ArenaMap = .neonCybergrid

    private let staticMapLayer = SKNode()
    private let dynamicWorldLayer = SKNode()
    private let fighterLayer = SKNode()
    private let fxLayer = SKNode()
    private let cameraNode = SKCameraNode()

    private var fighterNodes: [String: FighterVisualNode] = [:]
    private var movingPlatformNodes: [String: SKNode] = [:]
    private var barricadeNodes: [String: BarricadeVisualNode] = [:]
    private var pickupNodes: [UInt64: SKNode] = [:]
    private var worldToyNodes: [String: SKNode] = [:]
    private var crownNode: SKNode?
    private let stormOverlayNode = SKNode()
    private let stormBorderNode = SKShapeNode()
    private let hazardOverlayNode = SKNode()
    private let hazardShapeNode = SKShapeNode()
    private let hazardSecondaryNode = SKShapeNode()
    private let hazardLabelNode = SKLabelNode()
    private let victorySpotlightNode = SKShapeNode()
    private var backdropSprite: SKSpriteNode?
    private var shaderOverlaySprite: SKSpriteNode?

    private var latestSnapshot: GameSnapshot?
    private var localPlayerId: String = ""
    private var spectateTargetId: String? = nil
    private var lastEventId: UInt64 = 0
    private var isAttractMode: Bool = false

    private var shakeTrauma: CGFloat = 0
    private var ambientTimer: TimeInterval = 0
    private var lastUpdateTime: TimeInterval = 0

    public override func didMove(to view: SKView) {
        backgroundColor = UIColor(hex: "#0D1018")
        scaleMode = .resizeFill

        if staticMapLayer.parent == nil {
            addChild(staticMapLayer)
            addChild(dynamicWorldLayer)
            addChild(fighterLayer)
            addChild(fxLayer)

            staticMapLayer.zPosition = 0
            dynamicWorldLayer.zPosition = 12
            fighterLayer.zPosition = 24
            fxLayer.zPosition = 42

            // Sudden Death Storm Ring & Winner Golden Spotlight Beam
            stormBorderNode.fillColor = .clear
            stormBorderNode.strokeColor = UIColor(hex: "#FF2A85").withAlphaComponent(0.92)
            stormBorderNode.lineWidth = 6
            stormBorderNode.glowWidth = 10
            stormOverlayNode.addChild(stormBorderNode)
            stormOverlayNode.zPosition = 38
            stormOverlayNode.isHidden = true
            addChild(stormOverlayNode)

            // Interactive Mid-Match Stage Hazard layer (telegraph warning + active hazard visuals)
            hazardOverlayNode.zPosition = 36
            hazardOverlayNode.isHidden = true
            hazardOverlayNode.addChild(hazardShapeNode)
            hazardOverlayNode.addChild(hazardSecondaryNode)
            hazardLabelNode.fontName = "AvenirNext-Heavy"
            hazardLabelNode.fontSize = 18
            hazardLabelNode.fontColor = UIColor(hex: "#FFD166")
            hazardOverlayNode.addChild(hazardLabelNode)
            addChild(hazardOverlayNode)

            let cone = CGMutablePath()
            cone.move(to: CGPoint(x: -44, y: 240))
            cone.addLine(to: CGPoint(x: 44, y: 240))
            cone.addLine(to: CGPoint(x: 115, y: -44))
            cone.addLine(to: CGPoint(x: -115, y: -44))
            cone.closeSubpath()
            victorySpotlightNode.path = cone
            victorySpotlightNode.fillColor = UIColor(hex: "#FFD166").withAlphaComponent(0.16)
            victorySpotlightNode.strokeColor = UIColor(hex: "#FFF3B0").withAlphaComponent(0.35)
            victorySpotlightNode.lineWidth = 1.5
            victorySpotlightNode.zPosition = 20
            victorySpotlightNode.isHidden = true
            addChild(victorySpotlightNode)

            camera = cameraNode
            addChild(cameraNode)
            cameraNode.position = CGPoint(x: arenaMap.width * 0.5, y: arenaMap.height * 0.5)

            rebuildStaticMap(for: currentMapId)
        }
    }

    public func configure(localPlayerId: String, attractMode: Bool = false) {
        self.localPlayerId = localPlayerId
        self.isAttractMode = attractMode
    }

    public func setSpectateTarget(_ fighterId: String?) {
        self.spectateTargetId = fighterId
    }

    public func applySnapshot(_ snapshot: GameSnapshot) {
        if snapshot.mapId != currentMapId {
            currentMapId = snapshot.mapId
            arenaMap = snapshot.mapId.map
            // Only rebuild immediately if didMove(to:) has already mounted staticMapLayer (avoids redundant double rebuild!)
            if staticMapLayer.parent != nil {
                rebuildStaticMap(for: currentMapId)
                clearDynamicNodes()
            }
        }
        self.latestSnapshot = snapshot

        for event in snapshot.events where event.id > lastEventId {
            lastEventId = event.id
            handleVisualEvent(event)
        }
    }

    public override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdateTime == 0 ? (1.0 / 60.0) : min(0.05, currentTime - lastUpdateTime)
        lastUpdateTime = currentTime

        updateDynamicWorld(dt: dt)
        updateCrownAndStormVisuals(dt: dt)
        updateFighters(dt: dt)
        updateCamera(dt: dt)
        updateAmbientEmbers(dt: dt)
    }

    private func clearDynamicNodes() {
        movingPlatformNodes.values.forEach { $0.removeFromParent() }
        movingPlatformNodes.removeAll()
        barricadeNodes.values.forEach { $0.removeFromParent() }
        barricadeNodes.removeAll()
        pickupNodes.values.forEach { $0.removeFromParent() }
        pickupNodes.removeAll()
        worldToyNodes.values.forEach { $0.removeFromParent() }
        worldToyNodes.removeAll()
    }

    // MARK: - 5 Totally Distinct Map Worlds (Neon, Nature, Metro City, Sahara Desert, Sunken Atlantis)

    private struct ThemePalette {
        let skyBands: [String]
        let underGlow: String
        let zoneTint: String
        let zoneLabel: String
        let borderFill: String
        let borderStroke: String
        let stoneFill: String
        let stoneStroke: String
        let steelFill: String
        let steelStroke: String
        let fortressFill: String
        let fortressStroke: String
        let chokeFill: String
        let chokeStroke: String
        let capColor: String
        let chokeTrim: String
        let grateFill: String
        let grateStroke: String
        let padFill: String
        let padStroke: String
        let padWisp: String
    }

    private func paletteForTheme(_ theme: ArenaTheme) -> ThemePalette {
        switch theme {
        case .neon:
            return ThemePalette(
                skyBands: ["#14072E", "#0C0520", "#070314", "#04020B"],
                underGlow: "#FF2A85",
                zoneTint: "#00F5FF",
                zoneLabel: "#00F5FF",
                borderFill: "#0A081A", borderStroke: "#00F5FF",
                stoneFill: "#1A1338", stoneStroke: "#00F5FF",
                steelFill: "#24124A", steelStroke: "#FF2A85",
                fortressFill: "#161032", fortressStroke: "#9D4EDD",
                chokeFill: "#2F0B3B", chokeStroke: "#FF2A85",
                capColor: "#00F5FF", chokeTrim: "#FF2A85",
                grateFill: "#0E1C36", grateStroke: "#00F5FF",
                padFill: "#FF2A85", padStroke: "#00F5FF", padWisp: "#00F5FF"
            )
        case .nature:
            return ThemePalette(
                // Bright sunlit jungle daylight sky (sky-blue treetops down to lush forest mist!)
                skyBands: ["#1E4E3B", "#2D6A4F", "#65B891", "#8AD6E8"],
                underGlow: "#95D5B2",
                zoneTint: "#D8F3DC",
                zoneLabel: "#FFFFFF",
                borderFill: "#2B1B10", borderStroke: "#52B788",
                stoneFill: "#5C3A21", stoneStroke: "#74C69D",
                steelFill: "#6B4226", steelStroke: "#95D5B2",
                fortressFill: "#4A2C17", fortressStroke: "#74C69D",
                chokeFill: "#2D5A36", chokeStroke: "#74C69D",
                capColor: "#52B788", chokeTrim: "#B7E4C7",
                grateFill: "#4A2F1B", grateStroke: "#95D5B2",
                padFill: "#E63946", padStroke: "#FFD166", padWisp: "#D8F3DC"
            )
        case .metro:
            return ThemePalette(
                // Vivid urban sunset/twilight skyline
                skyBands: ["#2F3E63", "#23304F", "#18223A", "#10182B"],
                underGlow: "#38BDF8",
                zoneTint: "#FACC15",
                zoneLabel: "#FDE047",
                borderFill: "#1B2230", borderStroke: "#64748B",
                stoneFill: "#334155", stoneStroke: "#94A3B8",
                steelFill: "#3F4B5E", steelStroke: "#F59E0B",
                fortressFill: "#6B2E26", fortressStroke: "#CBD5E1",
                chokeFill: "#3A3122", chokeStroke: "#F59E0B",
                capColor: "#CBD5E1", chokeTrim: "#FACC15",
                grateFill: "#1E293B", grateStroke: "#38BDF8",
                padFill: "#0284C7", padStroke: "#E0F2FE", padWisp: "#7DD3FC"
            )
        case .sahara:
            return ThemePalette(
                // Bright blazing golden Sahara desert daylight sky!
                skyBands: ["#C96432", "#E88D48", "#F7C374", "#FFF0C2"],
                underGlow: "#FFE8B6",
                zoneTint: "#7C2D12",
                zoneLabel: "#FFFDF5",
                borderFill: "#6B341C", borderStroke: "#E9C46A",
                stoneFill: "#B67241", stoneStroke: "#FFE5B4",
                steelFill: "#C8844A", steelStroke: "#FFD166",
                fortressFill: "#9E5B30", fortressStroke: "#FFE5B4",
                chokeFill: "#7C331A", chokeStroke: "#FFD166",
                capColor: "#FFF0C2", chokeTrim: "#FFD166",
                grateFill: "#9B1B30", grateStroke: "#FFD166",
                padFill: "#E76F51", padStroke: "#FFF0C2", padWisp: "#FFF0C2"
            )
        case .atlantis:
            return ThemePalette(
                // Luminous turquoise-blue underwater ocean depths!
                skyBands: ["#03254C", "#054A75", "#0B7AA8", "#3EC1D3"],
                underGlow: "#72EFDD",
                zoneTint: "#CAF0F8",
                zoneLabel: "#FFFFFF",
                borderFill: "#0A3650", borderStroke: "#72EFDD",
                stoneFill: "#77BDD0", stoneStroke: "#FFFFFF",
                steelFill: "#90D5E6", steelStroke: "#FFFFFF",
                fortressFill: "#5CA8BE", fortressStroke: "#CAF0F8",
                chokeFill: "#145369", chokeStroke: "#80FFDB",
                capColor: "#FFFFFF", chokeTrim: "#80FFDB",
                grateFill: "#FF6B8B", grateStroke: "#80FFDB",
                padFill: "#00BBF9", padStroke: "#80FFDB", padWisp: "#CAF0F8"
            )
        }
    }

    private func rebuildStaticMap(for mapId: ArenaMapId) {
        staticMapLayer.removeAllChildren()
        arenaMap = mapId.map

        let w = CGFloat(arenaMap.width)
        let h = CGFloat(arenaMap.height)
        let pal = paletteForTheme(arenaMap.theme)

        // 1. Bespoke 3D-Rendered Panoramic Backdrop Artwork (with Parallax + Contrast Grading)
        backdropSprite = nil
        shaderOverlaySprite = nil
        if let uiImg = UIImage(named: arenaMap.theme.backdropImageName) {
            let tex = SKTexture(image: uiImg)
            tex.filteringMode = .linear
            let bg = SKSpriteNode(texture: tex)
            // Oversize slightly so parallax shift never reveals edges
            let scaleX = (w * 1.16) / max(1, tex.size().width)
            let scaleY = (h * 1.16) / max(1, tex.size().height)
            let coverScale = max(scaleX, scaleY)
            bg.size = CGSize(width: tex.size().width * coverScale, height: tex.size().height * coverScale)
            bg.position = CGPoint(x: w * 0.5, y: h * 0.5)
            bg.zPosition = -38
            bg.color = .black
            bg.colorBlendFactor = arenaMap.theme == .sahara ? 0.12 : 0.16
            staticMapLayer.addChild(bg)
            backdropSprite = bg
        } else {
            let bandH = h / CGFloat(pal.skyBands.count)
            for (idx, hex) in pal.skyBands.enumerated() {
                let band = SKShapeNode(rect: CGRect(x: 0, y: CGFloat(idx) * bandH, width: w, height: bandH + 2))
                band.fillColor = UIColor(hex: hex)
                band.strokeColor = .clear
                band.zPosition = -35
                staticMapLayer.addChild(band)
            }
        }

        // 1b. Real-Time GPU GLSL Atmospheric Shader Layer (water caustics / desert sun-shimmer / neon scan-grid / forest god-rays)
        let atmOverlay = SKSpriteNode(color: .clear, size: CGSize(width: w, height: h))
        atmOverlay.position = CGPoint(x: w * 0.5, y: h * 0.5)
        atmOverlay.zPosition = -16
        atmOverlay.blendMode = .add
        atmOverlay.shader = makeAtmosphereShader(for: arenaMap.theme)
        staticMapLayer.addChild(atmOverlay)
        shaderOverlaySprite = atmOverlay

        // 2. Subtle ambient floor glow
        let floorGlow = SKShapeNode(rect: CGRect(x: 28, y: 44, width: w - 56, height: 96))
        floorGlow.fillColor = UIColor(hex: pal.underGlow).withAlphaComponent(0.11)
        floorGlow.strokeColor = .clear
        floorGlow.zPosition = -28
        floorGlow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.55, duration: 1.5), .fadeAlpha(to: 1.0, duration: 1.5)])))
        staticMapLayer.addChild(floorGlow)

        // 3. Additional Subtle Diegetic Depth Accents (kept airy so the 3D panoramic art shines!)
        let accentAlpha: CGFloat = (backdropSprite != nil) ? 0.24 : 1.0
        let accentHolder = SKNode()
        accentHolder.alpha = accentAlpha
        accentHolder.zPosition = -22
        staticMapLayer.addChild(accentHolder)
        if backdropSprite == nil {
            switch arenaMap.theme {
            case .neon: buildNeonBackdrop(w: w, h: h)
            case .nature: buildNatureBackdrop(w: w, h: h)
            case .metro: buildMetroBackdrop(w: w, h: h)
            case .sahara: buildSaharaBackdrop(w: w, h: h)
            case .atlantis: buildAtlantisBackdrop(w: w, h: h)
            }
        }

        // 4. Diegetic Choke-Point Zone highlights & labels
        for zone in arenaMap.chokeZones {
            let zoneTint = SKShapeNode(rect: CGRect(x: zone.rect.x, y: zone.rect.y, width: zone.rect.w, height: zone.rect.h))
            zoneTint.fillColor = UIColor(hex: pal.zoneTint).withAlphaComponent(0.04)
            zoneTint.strokeColor = UIColor(hex: pal.zoneTint).withAlphaComponent(0.11)
            zoneTint.lineWidth = 1
            zoneTint.zPosition = -15
            staticMapLayer.addChild(zoneTint)

            let title = SKLabelNode(text: zone.name)
            title.fontName = "AvenirNext-Heavy"
            title.fontSize = zone.rect.w > 200 ? 14 : 9.5
            title.fontColor = UIColor(hex: pal.zoneLabel).withAlphaComponent(0.28)
            title.position = CGPoint(x: zone.rect.midX, y: zone.rect.midY - 5)
            title.zPosition = -10
            staticMapLayer.addChild(title)
        }

        // 5. Real Per-World 3D PBR Normal-Mapped Materials + 2.5D Extruded Depth + Shadows
        for block in arenaMap.solids {
            buildThemedSolidBlock(block: block, pal: pal)
        }

        // 5b. Real-Time 3D World Lighting Rig (SKLightNodes reacting with every normalMap!)
        setupWorldLighting(theme: arenaMap.theme, w: w, h: h)

        // 6. Real Per-World One-Way Bridges (Hard-Light / Rope-Plank / Fire-Escape / Bedouin Awning / Coral Reef)
        for plat in arenaMap.oneWayPlatforms {
            buildThemedOneWay(plat: plat, pal: pal)
        }

        // 7. Real Per-World Jump Pads (Plasma Thruster / Bouncy Mushroom / HVAC Vent / Sand Tornado / Hydro Chimney)
        for pad in arenaMap.jumpPads {
            buildThemedJumpPad(pad: pad, pal: pal)
        }
    }

    // MARK: - Real-Time 3D SKLightNode Lighting Rig

    private func setupWorldLighting(theme: ArenaTheme, w: CGFloat, h: CGFloat) {
        // Keep static world rig to 3 wide low-falloff lights per map so dynamic pickup/gold-weapon/combat lights
        // stay cleanly within SpriteKit's 8-light-per-sprite hardware budget!
        let lights: [(CGPoint, UIColor, UIColor, CGFloat, Bool)]
        switch theme {
        case .neon:
            lights = [
                (CGPoint(x: w * 0.24, y: h * 0.78), UIColor(hex: "#00F5FF"), UIColor(hex: "#7A82A8"), 0.18, true),
                (CGPoint(x: w * 0.76, y: h * 0.78), UIColor(hex: "#FF2A85"), UIColor(hex: "#7A82A8"), 0.18, true),
                (CGPoint(x: w * 0.50, y: h * 0.28), UIColor(hex: "#C084FC"), UIColor(hex: "#7A82A8"), 0.20, false),
            ]
        case .nature:
            lights = [
                (CGPoint(x: w * 0.30, y: h * 0.90), UIColor(hex: "#FFF8DC"), UIColor(hex: "#9BB8A2"), 0.16, false),
                (CGPoint(x: w * 0.72, y: h * 0.88), UIColor(hex: "#E8FCEB"), UIColor(hex: "#9BB8A2"), 0.18, false),
                (CGPoint(x: w * 0.50, y: h * 0.32), UIColor(hex: "#FDE68A"), UIColor(hex: "#9BB8A2"), 0.22, true),
            ]
        case .metro:
            lights = [
                (CGPoint(x: w * 0.22, y: h * 0.82), UIColor(hex: "#FDE047"), UIColor(hex: "#8E9DB8"), 0.18, false),
                (CGPoint(x: w * 0.78, y: h * 0.82), UIColor(hex: "#38BDF8"), UIColor(hex: "#8E9DB8"), 0.18, false),
                (CGPoint(x: w * 0.50, y: h * 0.26), UIColor(hex: "#FDBA74"), UIColor(hex: "#8E9DB8"), 0.22, true),
            ]
        case .sahara:
            lights = [
                (CGPoint(x: w * 0.50, y: h * 0.95), UIColor(hex: "#FFF8D6"), UIColor(hex: "#B89572"), 0.14, false),
                (CGPoint(x: w * 0.22, y: h * 0.45), UIColor(hex: "#FFD166"), UIColor(hex: "#B89572"), 0.20, false),
                (CGPoint(x: w * 0.78, y: h * 0.45), UIColor(hex: "#FFD166"), UIColor(hex: "#B89572"), 0.20, false),
            ]
        case .atlantis:
            lights = [
                (CGPoint(x: w * 0.50, y: h * 0.94), UIColor(hex: "#A5F3FC"), UIColor(hex: "#6AA4BA"), 0.16, true),
                (CGPoint(x: w * 0.22, y: h * 0.38), UIColor(hex: "#38BDF8"), UIColor(hex: "#6AA4BA"), 0.20, true),
                (CGPoint(x: w * 0.78, y: h * 0.38), UIColor(hex: "#5EEAD4"), UIColor(hex: "#6AA4BA"), 0.20, true),
            ]
        }

        for (idx, item) in lights.enumerated() {
            let light = SKLightNode()
            light.categoryBitMask = 1
            light.position = item.0
            light.lightColor = item.1
            light.ambientColor = idx == 0 ? item.2 : .clear
            light.shadowColor = UIColor.black.withAlphaComponent(0.45)
            light.falloff = item.3
            light.zPosition = 35
            if item.4 {
                let drift = SKAction.sequence([
                    .moveBy(x: 34, y: 12, duration: 2.8 + Double(idx) * 0.5),
                    .moveBy(x: -34, y: -12, duration: 2.8 + Double(idx) * 0.5),
                ])
                drift.timingMode = .easeInEaseOut
                light.run(.repeatForever(drift))
            }
            staticMapLayer.addChild(light)
        }
    }

    private func spawnCombatFlashLight(at point: CGPoint, color: UIColor) {
        let flash = SKLightNode()
        flash.categoryBitMask = 1
        flash.position = point
        flash.lightColor = color
        flash.ambientColor = .clear
        flash.falloff = 1.2
        flash.zPosition = 38
        fxLayer.addChild(flash)
        flash.run(.sequence([
            .wait(forDuration: 0.14),
            .removeFromParent(),
        ]))
    }

    // MARK: - Bespoke 3D PBR Material + 2.5D Volumetric Extrusion Builder

    private func buildThemedSolidBlock(block: SolidBlock, pal: ThemePalette) {
        let rect = CGRect(x: block.rect.x, y: block.rect.y, width: block.rect.w, height: block.rect.h)

        if block.kind == .border {
            let border = SKShapeNode(rect: rect)
            border.fillColor = UIColor(hex: pal.borderFill)
            border.strokeColor = UIColor(hex: pal.borderStroke)
            border.lineWidth = 2
            border.zPosition = 5
            staticMapLayer.addChild(border)
            return
        }

        // 1. Soft 3D Cast Drop Shadow behind floating platforms for instant depth separation!
        if block.kind != .floor {
            let shadow = SKShapeNode(rect: rect.offsetBy(dx: 7, dy: -9), cornerRadius: 4)
            shadow.fillColor = UIColor.black.withAlphaComponent(0.36)
            shadow.strokeColor = .clear
            shadow.zPosition = 3.2
            staticMapLayer.addChild(shadow)
        }

        // 2. 2.5D Volumetric 3D Extruded Top & Right-Side Depth Faces (gives real 3D thickness!)
        let depthX: CGFloat = 8
        let depthY: CGFloat = 7
        if block.kind != .floor {
            // Extruded receding 3D top deck face
            let topPath = CGMutablePath()
            topPath.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            topPath.addLine(to: CGPoint(x: rect.minX + depthX, y: rect.maxY + depthY))
            topPath.addLine(to: CGPoint(x: rect.maxX + depthX, y: rect.maxY + depthY))
            topPath.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            topPath.closeSubpath()
            let topDeck = SKShapeNode(path: topPath)
            topDeck.fillColor = UIColor(hex: pal.capColor).withAlphaComponent(arenaMap.theme == .neon ? 0.55 : 0.78)
            topDeck.strokeColor = UIColor.black.withAlphaComponent(0.35)
            topDeck.lineWidth = 1.0
            topDeck.zPosition = 4.2
            staticMapLayer.addChild(topDeck)

            // Extruded shaded 3D right side-wall face
            let sidePath = CGMutablePath()
            sidePath.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            sidePath.addLine(to: CGPoint(x: rect.maxX + depthX, y: rect.minY + depthY))
            sidePath.addLine(to: CGPoint(x: rect.maxX + depthX, y: rect.maxY + depthY))
            sidePath.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            sidePath.closeSubpath()
            let sideWall = SKShapeNode(path: sidePath)
            sideWall.fillColor = UIColor(hex: pal.borderFill).withAlphaComponent(0.88)
            sideWall.strokeColor = UIColor.black.withAlphaComponent(0.45)
            sideWall.lineWidth = 1.0
            sideWall.zPosition = 4.1
            staticMapLayer.addChild(sideWall)
        }

        // 3. REAL Pixel-Level PBR Albedo + Tangent-Space Normal Map SKSpriteNode!
        let mat = MapMaterialTextures.shared.material(for: arenaMap.theme, kind: block.kind, size: rect.size)
        let sprite = SKSpriteNode(texture: mat.albedo, size: rect.size)
        sprite.normalTexture = mat.normalMap
        sprite.lightingBitMask = 1
        sprite.position = CGPoint(x: rect.midX, y: rect.midY)
        sprite.zPosition = 5
        staticMapLayer.addChild(sprite)

        // Add bold 3D silhouette attachments unique to each world so shapes pop from across the screen!
        switch arenaMap.theme {
        case .neon:
            // REAL SpriteKit Neon Bloom Glow Strip!
            let glowLine = CGMutablePath()
            let gy = (block.kind == .chokeBeam || block.kind == .chokePillar) ? rect.minY + 1 : rect.maxY - 1
            glowLine.move(to: CGPoint(x: rect.minX + 2, y: gy))
            glowLine.addLine(to: CGPoint(x: rect.maxX - 2, y: gy))
            let neonTube = SKShapeNode(path: glowLine)
            neonTube.strokeColor = UIColor(hex: (block.kind == .chokeBeam || block.kind == .chokePillar) ? "#FF2A85" : "#00F5FF")
            neonTube.lineWidth = 3.0
            neonTube.glowWidth = 6.5
            neonTube.zPosition = 7
            staticMapLayer.addChild(neonTube)

        case .nature:
            // Chunky billowing organic leaf-canopy puffs on treetop branches & foliage overhangs!
            if block.kind == .chokeBeam || block.kind == .chokePillar {
                for fx in stride(from: rect.minX + 12, to: rect.maxX - 8, by: 20) {
                    let puff = SKShapeNode(circleOfRadius: 11)
                    puff.fillColor = UIColor(hex: Int(fx) % 40 == 0 ? "#40916C" : "#2D6A4F")
                    puff.strokeColor = UIColor(hex: "#1B4332")
                    puff.lineWidth = 1.2
                    puff.position = CGPoint(x: fx, y: rect.minY + 1)
                    puff.zPosition = 6.5
                    staticMapLayer.addChild(puff)
                }
            } else if block.kind == .steel || block.kind == .stone {
                // Organic mossy rounded log caps & hanging leafy vine curls under every branch
                for gx in stride(from: rect.minX + 18, to: rect.maxX - 16, by: 36) {
                    let sprout = SKShapeNode(circleOfRadius: 6.5)
                    sprout.fillColor = UIColor(hex: "#52B788")
                    sprout.strokeColor = .clear
                    sprout.position = CGPoint(x: gx, y: rect.maxY + 1)
                    sprout.zPosition = 6.2
                    staticMapLayer.addChild(sprout)
                }
            }

        case .metro:
            // Steel Crane counterweight & rivets on Level 4 steel jib
            if block.kind == .steel && rect.width > 300 {
                let hookLine = SKShapeNode(rect: CGRect(x: rect.maxX - 70, y: rect.minY - 46, width: 3, height: 46))
                hookLine.fillColor = UIColor(hex: "#CBD5E1")
                hookLine.strokeColor = .clear
                hookLine.zPosition = 4.5
                staticMapLayer.addChild(hookLine)
            }

        case .sahara:
            // Crenellated Castle Battlements (notched Kasbah merlons along fortress edges!)
            if block.kind == .fortress && rect.width >= 160 {
                for mx in stride(from: rect.minX + 8, to: rect.maxX - 18, by: 26) {
                    let merlon = SKShapeNode(rect: CGRect(x: mx, y: rect.minY - 7, width: 14, height: 8), cornerRadius: 1)
                    merlon.fillColor = UIColor(hex: "#9B582C")
                    merlon.strokeColor = UIColor(hex: "#FFE5B4").withAlphaComponent(0.75)
                    merlon.lineWidth = 1.2
                    merlon.zPosition = 5.4
                    staticMapLayer.addChild(merlon)
                }
            }

        case .atlantis:
            // Jagged Glowing Faceted Turquoise Crystal Clusters jutting from choke beams & pillars!
            if block.kind == .chokeBeam || block.kind == .chokePillar {
                for cx in stride(from: rect.minX + 14, to: rect.maxX - 12, by: 28) {
                    let crystal = CGMutablePath()
                    crystal.move(to: CGPoint(x: cx - 7, y: rect.minY + 3))
                    crystal.addLine(to: CGPoint(x: cx, y: rect.minY - 14))
                    crystal.addLine(to: CGPoint(x: cx + 7, y: rect.minY + 3))
                    crystal.closeSubpath()
                    let shard = SKShapeNode(path: crystal)
                    shard.fillColor = UIColor(hex: "#72EFDD")
                    shard.strokeColor = .white
                    shard.lineWidth = 1.3
                    shard.glowWidth = 3.5
                    shard.zPosition = 7
                    staticMapLayer.addChild(shard)
                }
            }
        }
    }

    private func buildThemedOneWay(plat: OneWayPlatform, pal: ThemePalette) {
        let rect = CGRect(x: plat.rect.x, y: plat.rect.y, width: plat.rect.w, height: plat.rect.h)

        switch arenaMap.theme {
        case .neon:
            // Translucent glowing holographic hard-light bridge!
            let holo = SKShapeNode(rect: rect, cornerRadius: 3)
            holo.fillColor = UIColor(hex: "#00F5FF").withAlphaComponent(0.26)
            holo.strokeColor = UIColor(hex: "#00F5FF")
            holo.lineWidth = 2
            holo.zPosition = 6
            holo.run(.repeatForever(.sequence([.fadeAlpha(to: 0.72, duration: 0.9), .fadeAlpha(to: 1.0, duration: 0.9)])))
            staticMapLayer.addChild(holo)

        case .nature:
            // Wooden Rope-and-Plank Suspension Bridge!
            let rope = CGMutablePath()
            rope.move(to: CGPoint(x: rect.minX, y: rect.maxY - 3))
            rope.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - 3), control: CGPoint(x: rect.midX, y: rect.minY - 5))
            let ropeNode = SKShapeNode(path: rope)
            ropeNode.strokeColor = UIColor(hex: "#DDA15E")
            ropeNode.lineWidth = 2.6
            ropeNode.zPosition = 6
            staticMapLayer.addChild(ropeNode)

            for sx in stride(from: rect.minX + 2, to: rect.maxX - 10, by: 16) {
                let slat = SKShapeNode(rect: CGRect(x: sx, y: rect.maxY - 8, width: 13, height: 7), cornerRadius: 2)
                slat.fillColor = UIColor(hex: "#7F5539")
                slat.strokeColor = UIColor(hex: "#3D2314")
                slat.lineWidth = 1.2
                slat.zPosition = 6.5
                staticMapLayer.addChild(slat)
            }

        case .metro:
            // Perforated Metal Fire-Escape Catwalk + Railing Posts!
            let catwalk = SKShapeNode(rect: rect, cornerRadius: 1)
            catwalk.fillColor = UIColor(hex: "#1E293B").withAlphaComponent(0.92)
            catwalk.strokeColor = UIColor(hex: "#38BDF8")
            catwalk.lineWidth = 1.8
            catwalk.zPosition = 6
            staticMapLayer.addChild(catwalk)

            let rail = CGMutablePath()
            rail.move(to: CGPoint(x: rect.minX + 2, y: rect.maxY + 10))
            rail.addLine(to: CGPoint(x: rect.maxX - 2, y: rect.maxY + 10))
            for px in stride(from: rect.minX + 4, through: rect.maxX - 4, by: 24) {
                rail.move(to: CGPoint(x: px, y: rect.maxY))
                rail.addLine(to: CGPoint(x: px, y: rect.maxY + 10))
            }
            let railNode = SKShapeNode(path: rail)
            railNode.strokeColor = UIColor(hex: "#94A3B8").withAlphaComponent(0.45)
            railNode.lineWidth = 1.4
            railNode.zPosition = 5.5
            staticMapLayer.addChild(railNode)

        case .sahara:
            // Striped Red-and-Gold Bedouin Fabric Market Awning with scalloped cloth fringes!
            let stripeW: CGFloat = 18
            var sx = rect.minX
            var toggle = true
            while sx < rect.maxX {
                let w = min(stripeW, rect.maxX - sx)
                let panel = SKShapeNode(rect: CGRect(x: sx, y: rect.minY + 1, width: w, height: rect.height - 1))
                panel.fillColor = UIColor(hex: toggle ? "#C1121F" : "#F4D58D")
                panel.strokeColor = UIColor(hex: "#780000").withAlphaComponent(0.5)
                panel.lineWidth = 0.8
                panel.zPosition = 6
                staticMapLayer.addChild(panel)

                // Scalloped hanging tassel beneath each stripe
                let tassel = SKShapeNode(circleOfRadius: 4)
                tassel.fillColor = UIColor(hex: toggle ? "#9B1B30" : "#E9C46A")
                tassel.strokeColor = .clear
                tassel.position = CGPoint(x: sx + w * 0.5, y: rect.minY)
                tassel.zPosition = 5.8
                staticMapLayer.addChild(tassel)

                sx += stripeW
                toggle.toggle()
            }

        case .atlantis:
            // Organic Pink & Turquoise Coral Reef Bridge!
            let reef = SKShapeNode(rect: rect, cornerRadius: 5)
            reef.fillColor = UIColor(hex: "#FF6B8B").withAlphaComponent(0.72)
            reef.strokeColor = UIColor(hex: "#80FFDB")
            reef.lineWidth = 1.8
            reef.zPosition = 6
            staticMapLayer.addChild(reef)

            for cx in stride(from: rect.minX + 10, to: rect.maxX - 8, by: 20) {
                let polyp = SKShapeNode(circleOfRadius: 5.5)
                polyp.fillColor = UIColor(hex: Int(cx) % 40 == 0 ? "#FF8FA3" : "#56CFE1")
                polyp.strokeColor = .clear
                polyp.position = CGPoint(x: cx, y: rect.minY + 2)
                polyp.zPosition = 6.3
                staticMapLayer.addChild(polyp)
            }
        }
    }

    private func buildThemedJumpPad(pad: JumpPad, pal: ThemePalette) {
        let rect = CGRect(x: pad.rect.x, y: pad.rect.y, width: pad.rect.w, height: pad.rect.h)

        switch arenaMap.theme {
        case .neon:
            // Glowing Hexagonal Cyber Plasma Thruster
            let thruster = SKShapeNode(rect: rect, cornerRadius: 4)
            thruster.fillColor = UIColor(hex: "#2B0A3D")
            thruster.strokeColor = UIColor(hex: "#00F5FF")
            thruster.lineWidth = 2.4
            thruster.zPosition = 8
            staticMapLayer.addChild(thruster)
            let emitter = SKShapeNode(rect: CGRect(x: rect.minX + 8, y: rect.maxY - 5, width: rect.width - 16, height: 5), cornerRadius: 2)
            emitter.fillColor = UIColor(hex: "#FF2A85")
            emitter.strokeColor = .clear
            emitter.zPosition = 8.5
            staticMapLayer.addChild(emitter)

        case .nature:
            // Giant Spotted Red-and-Cream Bouncy Forest Mushroom (real stem + dome cap + white spots!)
            let stem = SKShapeNode(rect: CGRect(x: rect.midX - 10, y: rect.minY, width: 20, height: 11), cornerRadius: 3)
            stem.fillColor = UIColor(hex: "#F4E4C1")
            stem.strokeColor = UIColor(hex: "#B08968")
            stem.lineWidth = 1.4
            stem.zPosition = 8
            staticMapLayer.addChild(stem)

            let cap = SKShapeNode(ellipseOf: CGSize(width: rect.width + 6, height: 18))
            cap.fillColor = UIColor(hex: "#E63946")
            cap.strokeColor = UIColor(hex: "#FFD166")
            cap.lineWidth = 1.6
            cap.position = CGPoint(x: rect.midX, y: rect.maxY - 1)
            cap.zPosition = 8.4
            staticMapLayer.addChild(cap)

            for (sx, sy) in [(-14.0, 2.0), (0.0, 4.0), (14.0, 1.5)] {
                let spot = SKShapeNode(circleOfRadius: 3.5)
                spot.fillColor = UIColor(hex: "#FFFDF5")
                spot.strokeColor = .clear
                spot.position = CGPoint(x: rect.midX + sx, y: rect.maxY + sy - 1)
                spot.zPosition = 8.7
                staticMapLayer.addChild(spot)
            }

        case .metro:
            // Industrial Rooftop HVAC Exhaust Vent w/ dark slotted fan housing!
            let housing = SKShapeNode(rect: rect, cornerRadius: 3)
            housing.fillColor = UIColor(hex: "#334155")
            housing.strokeColor = UIColor(hex: "#94A3B8")
            housing.lineWidth = 2
            housing.zPosition = 8
            staticMapLayer.addChild(housing)

            let grille = CGMutablePath()
            for gx in stride(from: rect.minX + 8, to: rect.maxX - 6, by: 8) {
                grille.move(to: CGPoint(x: gx, y: rect.minY + 3))
                grille.addLine(to: CGPoint(x: gx, y: rect.maxY - 3))
            }
            let slats = SKShapeNode(path: grille)
            slats.strokeColor = UIColor(hex: "#38BDF8")
            slats.lineWidth = 2
            slats.zPosition = 8.5
            staticMapLayer.addChild(slats)

        case .sahara:
            // Swirling Golden Desert Sand-Tornado / Dust Devil!
            let base = SKShapeNode(ellipseOf: CGSize(width: rect.width, height: 10))
            base.fillColor = UIColor(hex: "#F4D58D").withAlphaComponent(0.85)
            base.strokeColor = UIColor(hex: "#E76F51")
            base.lineWidth = 1.6
            base.position = CGPoint(x: rect.midX, y: rect.minY + 5)
            base.zPosition = 8
            staticMapLayer.addChild(base)

            for (idx, rw) in [24.0, 34.0, 44.0].enumerated() {
                let swirl = SKShapeNode(ellipseOf: CGSize(width: rw, height: 6))
                swirl.fillColor = .clear
                swirl.strokeColor = UIColor(hex: "#FFD166").withAlphaComponent(0.7)
                swirl.lineWidth = 2.0
                swirl.position = CGPoint(x: rect.midX, y: rect.maxY + CGFloat(idx) * 10)
                swirl.zPosition = 8.2
                swirl.run(.repeatForever(.sequence([
                    .group([.moveBy(x: 4, y: 12, duration: 0.45), .fadeAlpha(to: 0.15, duration: 0.45)]),
                    .moveBy(x: -4, y: -12, duration: 0),
                    .fadeAlpha(to: 0.75, duration: 0),
                ])))
                staticMapLayer.addChild(swirl)
            }

        case .atlantis:
            // Volcanic Deep-Sea Hydrothermal Chimney Vent!
            let chimneyPath = CGMutablePath()
            chimneyPath.move(to: CGPoint(x: rect.minX, y: rect.minY))
            chimneyPath.addLine(to: CGPoint(x: rect.minX + 8, y: rect.maxY + 2))
            chimneyPath.addLine(to: CGPoint(x: rect.maxX - 8, y: rect.maxY + 2))
            chimneyPath.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            chimneyPath.closeSubpath()
            let chimney = SKShapeNode(path: chimneyPath)
            chimney.fillColor = UIColor(hex: "#16425B")
            chimney.strokeColor = UIColor(hex: "#80FFDB")
            chimney.lineWidth = 2
            chimney.zPosition = 8
            staticMapLayer.addChild(chimney)
        }

        // Animated upward current wisps / spores / bubbles
        for offset in [-12.0, 0.0, 12.0] {
            let wisp = SKShapeNode(circleOfRadius: arenaMap.theme == .atlantis ? 5.0 : 4.0)
            wisp.fillColor = arenaMap.theme == .atlantis ? UIColor(hex: "#80FFDB").withAlphaComponent(0.25) : UIColor(hex: pal.padWisp).withAlphaComponent(0.6)
            wisp.strokeColor = arenaMap.theme == .atlantis ? UIColor(hex: "#80FFDB") : .clear
            wisp.lineWidth = 1.2
            wisp.position = CGPoint(x: rect.midX + offset, y: rect.maxY + 3)
            wisp.zPosition = 7.5
            let delay = abs(offset) * 0.02
            let rise = SKAction.sequence([
                .wait(forDuration: delay),
                .group([
                    .moveBy(x: offset * 0.25, y: 30, duration: 0.62),
                    .scale(to: 1.65, duration: 0.62),
                    .fadeAlpha(to: 0.0, duration: 0.62),
                ]),
                .moveBy(x: -offset * 0.25, y: -30, duration: 0),
                .scale(to: 1.0, duration: 0),
                .fadeAlpha(to: 0.65, duration: 0),
            ])
            wisp.run(.repeatForever(rise))
            staticMapLayer.addChild(wisp)
        }
    }

    // --- Theme 1: Neon Cybergrid Backdrop ---
    private func buildNeonBackdrop(w: CGFloat, h: CGFloat) {
        // Glowing synthwave grid lines
        let gridPath = CGMutablePath()
        for gx in stride(from: 64.0, to: Double(w), by: 64.0) {
            gridPath.move(to: CGPoint(x: gx, y: 44))
            gridPath.addLine(to: CGPoint(x: gx, y: Double(h) - 28))
        }
        for gy in stride(from: 96.0, to: Double(h), by: 64.0) {
            gridPath.move(to: CGPoint(x: 28, y: gy))
            gridPath.addLine(to: CGPoint(x: Double(w) - 28, y: gy))
        }
        let grid = SKShapeNode(path: gridPath)
        grid.strokeColor = UIColor(hex: "#9D4EDD").withAlphaComponent(0.14)
        grid.lineWidth = 1.2
        grid.zPosition = -26
        staticMapLayer.addChild(grid)

        // Glowing synthwave sunset disc + giant spinning holographic cyber rings!
        let sun = SKShapeNode(circleOfRadius: 125)
        sun.fillColor = UIColor(hex: "#FF2A85").withAlphaComponent(0.18)
        sun.strokeColor = UIColor(hex: "#00F5FF").withAlphaComponent(0.65)
        sun.lineWidth = 3.5
        sun.glowWidth = 8
        sun.position = CGPoint(x: w * 0.5, y: h * 0.54)
        sun.zPosition = -25
        staticMapLayer.addChild(sun)

        let outerRing = SKShapeNode(circleOfRadius: 215)
        outerRing.fillColor = .clear
        outerRing.strokeColor = UIColor(hex: "#FF2A85").withAlphaComponent(0.32)
        outerRing.lineWidth = 3
        outerRing.glowWidth = 6
        outerRing.position = CGPoint(x: w * 0.5, y: h * 0.54)
        outerRing.zPosition = -24
        staticMapLayer.addChild(outerRing)

        // Pulsing neon holographic monoliths
        for tx in [190.0, 355.0, 925.0, 1090.0] {
            let strip = SKShapeNode(rect: CGRect(x: tx - 3, y: 44, width: 6, height: 688))
            strip.fillColor = UIColor(hex: tx < 500 ? "#00F5FF" : "#FF2A85").withAlphaComponent(0.16)
            strip.strokeColor = .clear
            strip.zPosition = -22
            strip.run(.repeatForever(.sequence([.fadeAlpha(to: 0.45, duration: 1.6), .fadeAlpha(to: 1.0, duration: 1.6)])))
            staticMapLayer.addChild(strip)
        }
    }

    // --- Theme 2: Canopy Sanctuary (Bright Sunlit Living World-Tree!) ---
    private func buildNatureBackdrop(w: CGFloat, h: CGFloat) {
        // MASSIVE Ancient World-Tree Trunk rising through the center-left!
        let mainTrunk = SKShapeNode(rect: CGRect(x: 415, y: 44, width: 200, height: 688))
        mainTrunk.fillColor = UIColor(hex: "#462A18").withAlphaComponent(0.75)
        mainTrunk.strokeColor = UIColor(hex: "#2B180B")
        mainTrunk.lineWidth = 3
        mainTrunk.zPosition = -25
        staticMapLayer.addChild(mainTrunk)

        // Secondary forest trunks in sunlit mist
        for (tx, tw) in [(135.0, 68.0), (885.0, 78.0), (1085.0, 60.0)] {
            let trunk = SKShapeNode(rect: CGRect(x: tx - tw * 0.5, y: 44, width: tw, height: 688))
            trunk.fillColor = UIColor(hex: "#2D4A38").withAlphaComponent(0.42)
            trunk.strokeColor = .clear
            trunk.zPosition = -26
            staticMapLayer.addChild(trunk)
        }

        // Giant puffy layered emerald Tree-Canopy Leaf Clouds filling the bright blue treetops!
        let clouds: [(CGFloat, CGFloat, CGFloat, String)] = [
            (220, 685, 110, "#2D6A4F"), (390, 700, 125, "#40916C"), (575, 695, 130, "#2D6A4F"),
            (760, 705, 120, "#40916C"), (945, 685, 115, "#2D6A4F"), (1110, 695, 105, "#40916C"),
        ]
        for (cx, cy, cr, hex) in clouds {
            let puff = SKShapeNode(circleOfRadius: cr)
            puff.fillColor = UIColor(hex: hex).withAlphaComponent(0.68)
            puff.strokeColor = UIColor(hex: "#74C69D").withAlphaComponent(0.35)
            puff.lineWidth = 2
            puff.position = CGPoint(x: cx, y: cy)
            puff.zPosition = -22
            staticMapLayer.addChild(puff)
        }

        // Diagonal golden sunbeams filtering down through the jungle canopy
        for bx in [240.0, 620.0, 980.0] {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: bx, y: Double(h)))
            p.addLine(to: CGPoint(x: bx + 95, y: Double(h)))
            p.addLine(to: CGPoint(x: bx - 85, y: 44))
            p.addLine(to: CGPoint(x: bx - 175, y: 44))
            p.closeSubpath()
            let beam = SKShapeNode(path: p)
            beam.fillColor = UIColor(hex: "#D8F3DC").withAlphaComponent(0.055)
            beam.strokeColor = .clear
            beam.zPosition = -23
            staticMapLayer.addChild(beam)
        }

        // Gently swaying hanging jungle vines
        for (vx, len) in [(320.0, 260.0), (520.0, 190.0), (760.0, 190.0), (960.0, 260.0)] {
            let anchor = SKNode()
            anchor.position = CGPoint(x: vx, y: Double(h) - 28)
            anchor.zPosition = -19

            let vPath = CGMutablePath()
            vPath.move(to: .zero)
            vPath.addQuadCurve(to: CGPoint(x: 0, y: -len), control: CGPoint(x: 16, y: -len * 0.5))
            let vine = SKShapeNode(path: vPath)
            vine.strokeColor = UIColor(hex: "#40916C").withAlphaComponent(0.65)
            vine.lineWidth = 4
            anchor.addChild(vine)

            for ly in stride(from: 28.0, to: len - 12, by: 36.0) {
                let leaf = SKShapeNode(ellipseOf: CGSize(width: 14, height: 7))
                leaf.fillColor = UIColor(hex: "#52B788").withAlphaComponent(0.75)
                leaf.strokeColor = .clear
                leaf.position = CGPoint(x: (Int(ly) % 72 == 0) ? 9 : -6, y: -ly)
                leaf.zRotation = (Int(ly) % 72 == 0) ? -0.4 : 0.4
                anchor.addChild(leaf)
            }

            let sway = SKAction.sequence([.rotate(toAngle: 0.05, duration: 2.6), .rotate(toAngle: -0.05, duration: 2.6)])
            sway.timingMode = .easeInEaseOut
            anchor.run(.repeatForever(sway))
            staticMapLayer.addChild(anchor)
        }

        // Animated shimmering Jungle Waterfall cascading down the right gorge!
        let waterfall = SKShapeNode(rect: CGRect(x: 1132, y: 44, width: 68, height: 676))
        waterfall.fillColor = UIColor(hex: "#48CAE4").withAlphaComponent(0.16)
        waterfall.strokeColor = UIColor(hex: "#90E0EF").withAlphaComponent(0.28)
        waterfall.lineWidth = 2
        waterfall.zPosition = -22
        staticMapLayer.addChild(waterfall)

        for fx in [1146.0, 1166.0, 1184.0] {
            let streak = SKShapeNode(rect: CGRect(x: fx, y: 620, width: 4, height: 64), cornerRadius: 2)
            streak.fillColor = UIColor(hex: "#CAF0F8").withAlphaComponent(0.45)
            streak.strokeColor = .clear
            streak.zPosition = -21
            let fall = SKAction.sequence([
                .wait(forDuration: (fx - 1146.0) * 0.015),
                .moveTo(y: 44, duration: 1.4),
                .moveTo(y: 660, duration: 0),
            ])
            streak.run(.repeatForever(fall))
            staticMapLayer.addChild(streak)
        }
    }

    // --- Theme 3: Skyline Metro (Metropolitan City) Backdrop ---
    private func buildMetroBackdrop(w: CGFloat, h: CGFloat) {
        // Silhouetted downtown skyscraper skyline with lit office windows & blinking roof beacons
        let buildings: [(CGFloat, CGFloat, CGFloat)] = [
            (60, 130, 520), (210, 110, 410), (345, 145, 590), (520, 120, 460),
            (660, 150, 620), (835, 115, 490), (975, 135, 560), (1125, 120, 440),
        ]
        for (bx, bw, bh) in buildings {
            let bldg = SKShapeNode(rect: CGRect(x: bx, y: 44, width: bw, height: bh))
            bldg.fillColor = UIColor(hex: "#0F172A").withAlphaComponent(0.78)
            bldg.strokeColor = UIColor(hex: "#334155").withAlphaComponent(0.5)
            bldg.lineWidth = 1.5
            bldg.zPosition = -25
            staticMapLayer.addChild(bldg)

            // Warm lit city windows
            for wy in stride(from: 80.0, to: Double(44 + bh - 26), by: 26.0) {
                for wx in stride(from: Double(bx + 14), to: Double(bx + bw - 14), by: 22.0) {
                    if Int(wx + wy) % 3 != 0 {
                        let win = SKShapeNode(rect: CGRect(x: wx, y: wy, width: 10, height: 12), cornerRadius: 1)
                        win.fillColor = UIColor(hex: Int(wx * wy) % 5 == 0 ? "#38BDF8" : "#FDE047").withAlphaComponent(0.24)
                        win.strokeColor = .clear
                        win.zPosition = -24
                        staticMapLayer.addChild(win)
                    }
                }
            }

            // Blinking red radio spire beacon on tall towers
            if bh >= 550 {
                let beacon = SKShapeNode(circleOfRadius: 4)
                beacon.fillColor = UIColor(hex: "#EF4444")
                beacon.strokeColor = .clear
                beacon.position = CGPoint(x: bx + bw * 0.5, y: 44 + bh + 8)
                beacon.zPosition = -23
                beacon.run(.repeatForever(.sequence([.fadeAlpha(to: 0.15, duration: 0.8), .fadeAlpha(to: 1.0, duration: 0.8)])))
                staticMapLayer.addChild(beacon)
            }
        }

        // Left Red-Brick Apartment Building Interior Backdrop w/ Glowing Golden Windows!
        let leftFacade = SKShapeNode(rect: CGRect(x: 28, y: 44, width: 312, height: 530))
        leftFacade.fillColor = UIColor(hex: "#3D1D1A").withAlphaComponent(0.62)
        leftFacade.strokeColor = UIColor(hex: "#64748B").withAlphaComponent(0.45)
        leftFacade.lineWidth = 2
        leftFacade.zPosition = -18
        staticMapLayer.addChild(leftFacade)
        for wy in [120.0, 290.0, 468.0] {
            for wx in [78.0, 152.0, 226.0] {
                let win = SKShapeNode(rect: CGRect(x: wx, y: wy, width: 42, height: 56), cornerRadius: 3)
                win.fillColor = UIColor(hex: "#FEF08A").withAlphaComponent(0.32)
                win.strokeColor = UIColor(hex: "#94A3B8").withAlphaComponent(0.6)
                win.lineWidth = 2
                win.zPosition = -17
                staticMapLayer.addChild(win)
            }
        }

        // Right Yellow Steel Tower Crane Mast rising behind the Construction Scaffolding!
        let mast = SKShapeNode(rect: CGRect(x: 1030, y: 44, width: 54, height: 530))
        mast.fillColor = UIColor(hex: "#F59E0B").withAlphaComponent(0.14)
        mast.strokeColor = UIColor(hex: "#F59E0B").withAlphaComponent(0.55)
        mast.lineWidth = 2.5
        mast.zPosition = -18
        staticMapLayer.addChild(mast)

        // Glowing downtown rooftop neon signs ("METRO", "24H")
        let signs: [(CGPoint, String, String)] = [
            (CGPoint(x: 184, y: 468), "24H", "#38BDF8"),
            (CGPoint(x: 640, y: 454), "METRO", "#FACC15"),
        ]
        for (pos, text, hex) in signs {
            let box = SKShapeNode(rectOf: CGSize(width: 82, height: 26), cornerRadius: 5)
            box.fillColor = UIColor(hex: "#0F172A").withAlphaComponent(0.85)
            box.strokeColor = UIColor(hex: hex)
            box.lineWidth = 2
            box.position = pos
            box.zPosition = -16
            let lbl = SKLabelNode(text: text)
            lbl.fontName = "AvenirNext-Heavy"
            lbl.fontSize = 13
            lbl.fontColor = UIColor(hex: hex)
            lbl.verticalAlignmentMode = .center
            box.addChild(lbl)
            staticMapLayer.addChild(box)
        }

        // Steel Crane Cable dangling gently from the Level 4 Construction Crane Jib!
        let cable = SKShapeNode(rect: CGRect(x: 820, y: 492, width: 2.5, height: 80))
        cable.fillColor = UIColor(hex: "#94A3B8")
        cable.strokeColor = .clear
        cable.zPosition = -14
        staticMapLayer.addChild(cable)
    }

    // --- Theme 4: Sahara Citadel (Golden Desert & Kasbah) Backdrop ---
    private func buildSaharaBackdrop(w: CGFloat, h: CGFloat) {
        // Giant blazing white-gold Sahara sun against bright desert sky!
        let sun = SKShapeNode(circleOfRadius: 118)
        sun.fillColor = UIColor(hex: "#FFF8D6").withAlphaComponent(0.85)
        sun.strokeColor = UIColor(hex: "#FFD166").withAlphaComponent(0.75)
        sun.lineWidth = 10
        sun.glowWidth = 14
        sun.position = CGPoint(x: w * 0.5, y: h * 0.72)
        sun.zPosition = -26
        staticMapLayer.addChild(sun)

        // Ornate Pointed Moorish Grand Bazaar Archway Backdrop behind Level 2!
        let arch = CGMutablePath()
        arch.move(to: CGPoint(x: 360, y: 244))
        arch.addLine(to: CGPoint(x: 360, y: 340))
        arch.addQuadCurve(to: CGPoint(x: 640, y: 400), control: CGPoint(x: 420, y: 396))
        arch.addQuadCurve(to: CGPoint(x: 920, y: 340), control: CGPoint(x: 860, y: 396))
        arch.addLine(to: CGPoint(x: 920, y: 244))
        arch.closeSubpath()
        let bazaarArch = SKShapeNode(path: arch)
        bazaarArch.fillColor = UIColor(hex: "#4B1F14").withAlphaComponent(0.52)
        bazaarArch.strokeColor = UIColor(hex: "#FFD166").withAlphaComponent(0.55)
        bazaarArch.lineWidth = 3
        bazaarArch.zPosition = -18
        staticMapLayer.addChild(bazaarArch)

        // Sweeping layered desert sand dunes across the horizon
        let backDune = CGMutablePath()
        backDune.move(to: CGPoint(x: 0, y: 44))
        backDune.addLine(to: CGPoint(x: 0, y: 260))
        backDune.addQuadCurve(to: CGPoint(x: 620, y: 210), control: CGPoint(x: 310, y: 360))
        backDune.addQuadCurve(to: CGPoint(x: Double(w), y: 270), control: CGPoint(x: 960, y: 120))
        backDune.addLine(to: CGPoint(x: Double(w), y: 44))
        backDune.closeSubpath()
        let dune1 = SKShapeNode(path: backDune)
        dune1.fillColor = UIColor(hex: "#7F3B24").withAlphaComponent(0.45)
        dune1.strokeColor = .clear
        dune1.zPosition = -24
        staticMapLayer.addChild(dune1)

        let frontDune = CGMutablePath()
        frontDune.move(to: CGPoint(x: 0, y: 44))
        frontDune.addLine(to: CGPoint(x: 0, y: 165))
        frontDune.addQuadCurve(to: CGPoint(x: 720, y: 195), control: CGPoint(x: 420, y: 110))
        frontDune.addQuadCurve(to: CGPoint(x: Double(w), y: 140), control: CGPoint(x: 1020, y: 280))
        frontDune.addLine(to: CGPoint(x: Double(w), y: 44))
        frontDune.closeSubpath()
        let dune2 = SKShapeNode(path: frontDune)
        dune2.fillColor = UIColor(hex: "#5E2B19").withAlphaComponent(0.58)
        dune2.strokeColor = .clear
        dune2.zPosition = -22
        staticMapLayer.addChild(dune2)

        // Distant Kasbah arches & minaret domes
        for mx in [170.0, 1110.0] {
            let tower = SKShapeNode(rect: CGRect(x: mx - 26, y: 160, width: 52, height: 220))
            tower.fillColor = UIColor(hex: "#4B2218").withAlphaComponent(0.52)
            tower.strokeColor = .clear
            tower.zPosition = -23
            staticMapLayer.addChild(tower)

            let dome = SKShapeNode(circleOfRadius: 26)
            dome.fillColor = UIColor(hex: "#4B2218").withAlphaComponent(0.52)
            dome.strokeColor = .clear
            dome.position = CGPoint(x: mx, y: 380)
            dome.zPosition = -23
            staticMapLayer.addChild(dome)
        }

        // Shimmering Turquoise Oasis Water Pool resting along the bottom center!
        let oasis = SKShapeNode(rect: CGRect(x: 380, y: 36, width: 520, height: 14), cornerRadius: 6)
        oasis.fillColor = UIColor(hex: "#00B4D8").withAlphaComponent(0.85)
        oasis.strokeColor = UIColor(hex: "#90E0EF")
        oasis.lineWidth = 2
        oasis.zPosition = 6.5
        oasis.run(.repeatForever(.sequence([.fadeAlpha(to: 0.72, duration: 1.1), .fadeAlpha(to: 1.0, duration: 1.1)])))
        staticMapLayer.addChild(oasis)

        // Swaying Desert Palm Trees flanking the Oasis!
        for (px, lean) in [(326.0, -18.0), (954.0, 18.0)] {
            let palm = SKNode()
            palm.position = CGPoint(x: px, y: 44)
            palm.zPosition = -16

            let trunkPath = CGMutablePath()
            trunkPath.move(to: .zero)
            trunkPath.addQuadCurve(to: CGPoint(x: lean, y: 150), control: CGPoint(x: lean * 0.25, y: 75))
            let trunk = SKShapeNode(path: trunkPath)
            trunk.strokeColor = UIColor(hex: "#6F4E37")
            trunk.lineWidth = 10
            trunk.lineCap = .round
            palm.addChild(trunk)

            // 5 arching green palm fronds at the crown
            for angle in stride(from: -1.35, through: 1.35, by: 0.67) {
                let frond = SKShapeNode(ellipseOf: CGSize(width: 48, height: 11))
                frond.fillColor = UIColor(hex: "#2D6A4F")
                frond.strokeColor = UIColor(hex: "#52B788").withAlphaComponent(0.6)
                frond.lineWidth = 1
                frond.position = CGPoint(x: lean + CGFloat(cos(angle)) * 22, y: 150 + CGFloat(sin(angle)) * 12)
                frond.zRotation = CGFloat(angle) * 0.65
                palm.addChild(frond)
            }

            let breeze = SKAction.sequence([.rotate(toAngle: 0.035, duration: 2.4), .rotate(toAngle: -0.025, duration: 2.4)])
            breeze.timingMode = .easeInEaseOut
            palm.run(.repeatForever(breeze))
            staticMapLayer.addChild(palm)
        }
    }

    // --- Theme 5: Sunken Atlantis (Bioluminescent Underwater Ruins) Backdrop ---
    private func buildAtlantisBackdrop(w: CGFloat, h: CGFloat) {
        // Classical Triangular Greek Temple Pediment Roof crowning Level 4 Trident Altar!
        let ped = CGMutablePath()
        ped.move(to: CGPoint(x: 340, y: 588))
        ped.addLine(to: CGPoint(x: 640, y: 694))
        ped.addLine(to: CGPoint(x: 940, y: 588))
        ped.closeSubpath()
        let pediment = SKShapeNode(path: ped)
        pediment.fillColor = UIColor(hex: "#CAF0F8").withAlphaComponent(0.18)
        pediment.strokeColor = UIColor(hex: "#90E0EF").withAlphaComponent(0.58)
        pediment.lineWidth = 4
        pediment.zPosition = -18
        staticMapLayer.addChild(pediment)

        // Bright Magenta & Coral Reef Fans sprouting along the sandy seabed!
        for (cx, hex) in [(320.0, "#FF6B8B"), (490.0, "#C77DFF"), (790.0, "#FF6B8B"), (950.0, "#FF9F1C")] {
            for dx in [-14.0, 0.0, 14.0] {
                let branch = SKShapeNode(ellipseOf: CGSize(width: 12, height: 42))
                branch.fillColor = UIColor(hex: hex).withAlphaComponent(0.58)
                branch.strokeColor = .clear
                branch.position = CGPoint(x: cx + dx, y: 62)
                branch.zRotation = CGFloat(-dx * 0.03)
                branch.zPosition = -14
                staticMapLayer.addChild(branch)
            }
        }

        // Shimmering aqua caustic light rays descending from the ocean surface
        for rx in [210.0, 520.0, 820.0, 1080.0] {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: rx - 40, y: Double(h)))
            p.addLine(to: CGPoint(x: rx + 40, y: Double(h)))
            p.addLine(to: CGPoint(x: rx + 110, y: 44))
            p.addLine(to: CGPoint(x: rx - 10, y: 44))
            p.closeSubpath()
            let ray = SKShapeNode(path: p)
            ray.fillColor = UIColor(hex: "#72EFDD").withAlphaComponent(0.055)
            ray.strokeColor = .clear
            ray.zPosition = -25
            ray.run(.repeatForever(.sequence([.fadeAlpha(to: 0.45, duration: 2.2), .fadeAlpha(to: 1.0, duration: 2.2)])))
            staticMapLayer.addChild(ray)
        }

        // Ancient sunken fluted Atlantean marble columns
        for cx in [165.0, 445.0, 835.0, 1115.0] {
            let col = SKShapeNode(rect: CGRect(x: cx - 18, y: 44, width: 36, height: 688))
            col.fillColor = UIColor(hex: "#133B52").withAlphaComponent(0.55)
            col.strokeColor = UIColor(hex: "#56CFE1").withAlphaComponent(0.22)
            col.lineWidth = 1.5
            col.zPosition = -23
            staticMapLayer.addChild(col)
        }

        // Glowing bioluminescent elevator guide streams in the twin lift shafts
        for railX in [272.0, 1008.0] {
            let stream = SKShapeNode(rect: CGRect(x: railX - 5, y: 44, width: 10, height: 688))
            stream.fillColor = UIColor(hex: "#64DFDF").withAlphaComponent(0.14)
            stream.strokeColor = UIColor(hex: "#80FFDB").withAlphaComponent(0.28)
            stream.lineWidth = 1
            stream.zPosition = -19
            staticMapLayer.addChild(stream)
        }

        // Animated schools of silhouette fish gliding through the sunken ruins!
        for (idx, fy) in [180.0, 340.0, 510.0].enumerated() {
            let school = SKNode()
            let goingRight = (idx % 2 == 0)
            school.position = CGPoint(x: goingRight ? -80 : Double(w) + 80, y: fy)
            school.zPosition = -17
            for f in 0..<4 {
                let fish = SKShapeNode(ellipseOf: CGSize(width: 16, height: 7))
                fish.fillColor = UIColor(hex: "#56CFE1").withAlphaComponent(0.32)
                fish.strokeColor = .clear
                fish.position = CGPoint(x: CGFloat(f) * 20, y: CGFloat((f % 2) * 12 - 6))
                school.addChild(fish)
            }
            let startX: CGFloat = goingRight ? -100 : w + 100
            let endX: CGFloat = goingRight ? w + 120 : -120
            let dur = TimeInterval(11 + idx * 3)
            school.run(.repeatForever(.sequence([
                .moveTo(x: endX, duration: dur),
                .moveTo(x: startX, duration: 0),
            ])))
            staticMapLayer.addChild(school)
        }
    }

    // MARK: - Dynamic World Objects (Moving Lifts, Breakable Barricades, Power-Ups)

    private func updateDynamicWorld(dt: TimeInterval) {
        guard let snap = latestSnapshot else { return }

        // 1. Moving Elevators / Ferries
        let activePlatformIds = Set(snap.movingPlatforms.map(\.id))
        for (id, node) in movingPlatformNodes where !activePlatformIds.contains(id) {
            node.removeFromParent()
            movingPlatformNodes.removeValue(forKey: id)
        }
        for mplat in snap.movingPlatforms {
            let node: SKNode
            if let existing = movingPlatformNodes[mplat.id] {
                node = existing
            } else {
                node = makeMovingPlatformNode(w: mplat.w, h: mplat.h)
                dynamicWorldLayer.addChild(node)
                movingPlatformNodes[mplat.id] = node
            }
            let target = CGPoint(x: mplat.x + mplat.w * 0.5, y: mplat.y + mplat.h * 0.5)
            let alpha = CGFloat(min(1.0, dt * 28.0))
            node.position = CGPoint(
                x: node.position.x + (target.x - node.position.x) * (node.position == .zero ? 1 : alpha),
                y: node.position.y + (target.y - node.position.y) * (node.position == .zero ? 1 : alpha)
            )
        }

        // 2. Breakable Barricades (theme-matched!)
        for bar in snap.barricades {
            let node: BarricadeVisualNode
            if let existing = barricadeNodes[bar.id] {
                node = existing
            } else {
                node = BarricadeVisualNode(rect: bar.rect, theme: arenaMap.theme)
                dynamicWorldLayer.addChild(node)
                barricadeNodes[bar.id] = node
            }
            node.sync(hp: bar.hp, maxHP: bar.maxHP)
        }

        // 3. Multiple Random Golden Weapons & Choke-Point Power-Ups
        let activePickupIds = Set(snap.activePickups.map(\.id))
        for (id, node) in pickupNodes where !activePickupIds.contains(id) {
            node.removeFromParent()
            pickupNodes.removeValue(forKey: id)
        }
        for pickup in snap.activePickups where pickupNodes[pickup.id] == nil {
            let pNode = makePickupNode(pickup: pickup)
            dynamicWorldLayer.addChild(pNode)
            pickupNodes[pickup.id] = pNode
        }
    }

    // MARK: - GPU GLSL Shaders (Atmospheric Light/Caustics + 24K Gold Shimmer)

    private func makeAtmosphereShader(for theme: ArenaTheme) -> SKShader {
        let src: String
        switch theme {
        case .neon:
            src = """
            void main() {
                vec2 uv = v_tex_coord;
                float t = u_time;
                float scan = pow(max(0.0, sin(uv.y * 42.0 - t * 2.2)), 16.0) * 0.08;
                float beam = pow(max(0.0, sin((uv.x * 5.0 + uv.y * 1.4) + t * 0.6)), 8.0) * 0.07;
                vec3 col = vec3(0.0, 0.92, 1.0) * scan + vec3(1.0, 0.16, 0.52) * beam;
                gl_FragColor = vec4(col, 0.25);
            }
            """
        case .nature:
            src = """
            void main() {
                vec2 uv = v_tex_coord;
                float t = u_time;
                float rays = pow(max(0.0, sin((uv.x * 11.0 - uv.y * 4.5) + sin(t * 0.4) * 0.6)), 6.0);
                float fade = smoothstep(0.15, 0.98, uv.y);
                vec3 col = vec3(1.0, 0.94, 0.65) * rays * fade * 0.16;
                gl_FragColor = vec4(col, 0.28);
            }
            """
        case .metro:
            src = """
            void main() {
                vec2 uv = v_tex_coord;
                float t = u_time;
                float sweep = pow(max(0.0, sin(uv.x * 7.0 + uv.y * 3.0 - t * 0.7)), 10.0) * 0.09;
                float horizon = exp(-abs(uv.y - 0.55) * 6.0) * 0.08;
                vec3 col = vec3(1.0, 0.72, 0.28) * horizon + vec3(0.22, 0.74, 0.98) * sweep;
                gl_FragColor = vec4(col, 0.26);
            }
            """
        case .sahara:
            src = """
            void main() {
                vec2 uv = v_tex_coord;
                float t = u_time;
                float heat = sin(uv.y * 28.0 - t * 2.6 + sin(uv.x * 8.0) * 1.5) * 0.5 + 0.5;
                float sunBeam = pow(max(0.0, sin((uv.x * 7.0 - uv.y * 3.5) + 0.4)), 6.0) * smoothstep(0.2, 1.0, uv.y);
                vec3 col = vec3(1.0, 0.84, 0.42) * (sunBeam * 0.16 + heat * 0.04);
                gl_FragColor = vec4(col, 0.28);
            }
            """
        case .atlantis:
            src = """
            void main() {
                vec2 uv = v_tex_coord;
                float t = u_time;
                float c1 = sin(uv.x * 18.0 + t * 1.3 + sin(uv.y * 12.0 - t * 0.9));
                float c2 = cos(uv.x * 14.0 - t * 1.1 + cos(uv.y * 15.0 + t * 0.8));
                float caustic = pow(max(0.0, (c1 * c2 + 1.0) * 0.5), 4.0) * smoothstep(0.05, 0.95, uv.y);
                vec3 col = vec3(0.32, 0.96, 0.88) * caustic * 0.19;
                gl_FragColor = vec4(col, 0.30);
            }
            """
        }
        return SKShader(source: src)
    }

    private func makeElementalShimmerShader(for weapon: GoldWeaponKind) -> SKShader {
        let rgb: String
        let accent: String
        switch weapon {
        case .goldAxe:      (rgb, accent) = ("vec3(1.0, 0.30, 0.12)", "vec3(1.0, 0.84, 0.25)") // Fire
        case .goldScimitar: (rgb, accent) = ("vec3(0.0, 0.96, 1.0)",  "vec3(0.58, 0.36, 1.0)") // Lightning
        case .goldHalberd:  (rgb, accent) = ("vec3(0.06, 0.68, 0.96)", "vec3(0.65, 0.96, 1.0)") // Water
        case .goldMace:     (rgb, accent) = ("vec3(0.08, 0.82, 0.54)", "vec3(0.75, 1.0, 0.88)") // Wind
        case .goldHammer:   (rgb, accent) = ("vec3(0.54, 0.24, 0.96)", "vec3(1.0, 0.85, 0.36)") // Void Gold
        }
        let src = """
        void main() {
            vec2 uv = v_tex_coord - vec2(0.5, 0.5);
            float d = length(uv);
            float a = atan(uv.y, uv.x);
            float t = u_time;
            float ring = exp(-abs(d - (0.34 + 0.03 * sin(a * 4.0 + t * 5.0))) * 22.0);
            float core = exp(-d * 5.2);
            float gleam = pow(max(0.0, sin((uv.x + uv.y) * 14.0 - t * 6.0)), 5.0);
            vec3 col = \(rgb) * (core * 0.72 + ring * 0.95) + \(accent) * gleam * (core + ring * 0.6);
            float alpha = clamp((core * 0.68 + ring * 0.88) * smoothstep(0.5, 0.36, d), 0.0, 1.0);
            gl_FragColor = vec4(col, alpha);
        }
        """
        return SKShader(source: src)
    }

    private func makeMovingPlatformNode(w: Double, h: Double) -> SKNode {
        let container = SKNode()

        switch arenaMap.theme {
        case .metro:
            // Detailed Downtown Elevated Subway Train Car with glowing passenger windows & headlights!
            let car = SKShapeNode(rectOf: CGSize(width: w, height: h + 14), cornerRadius: 6)
            car.fillColor = UIColor(hex: "#CBD5E1")
            car.strokeColor = UIColor(hex: "#334155")
            car.lineWidth = 2.2
            car.position = CGPoint(x: 0, y: -6)
            container.addChild(car)

            // Red transit racing stripe
            let stripe = SKShapeNode(rectOf: CGSize(width: w - 4, height: 5))
            stripe.fillColor = UIColor(hex: "#E63946")
            stripe.strokeColor = .clear
            stripe.position = CGPoint(x: 0, y: -11)
            container.addChild(stripe)

            // 4 glowing yellow subway windows
            let count = 4
            let winW = (w - 30) / Double(count) - 6
            for i in 0..<count {
                let wx = -w * 0.5 + 18 + (winW + 6) * Double(i) + winW * 0.5
                let win = SKShapeNode(rectOf: CGSize(width: winW, height: 11), cornerRadius: 2)
                win.fillColor = UIColor(hex: "#FDE047")
                win.strokeColor = UIColor(hex: "#1E293B")
                win.lineWidth = 1.2
                win.position = CGPoint(x: wx, y: -2)
                container.addChild(win)
            }

            // Headlights on both ends + REAL Moving 3D SKLightNode sweeping across brick walls!
            for dir in [-1.0, 1.0] {
                let lamp = SKShapeNode(circleOfRadius: 3.5)
                lamp.fillColor = UIColor(hex: "#FFFDF5")
                lamp.strokeColor = .clear
                lamp.glowWidth = 4
                lamp.position = CGPoint(x: dir * (w * 0.5 - 4), y: -11)
                container.addChild(lamp)
            }
            let trainLight = SKLightNode()
            trainLight.categoryBitMask = 1
            trainLight.lightColor = UIColor(hex: "#FEF08A")
            trainLight.ambientColor = .clear
            trainLight.falloff = 1.1
            trainLight.position = CGPoint(x: 0, y: -4)
            trainLight.zPosition = 36
            container.addChild(trainLight)

        case .neon:
            // Sleek Hologram Hover-Lift with glowing plasma thruster jets
            let pad = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: 4)
            pad.fillColor = UIColor(hex: "#1A0D33")
            pad.strokeColor = UIColor(hex: "#00F5FF")
            pad.lineWidth = 2.4
            container.addChild(pad)

            for tx in [-w * 0.3, w * 0.3] {
                let jet = SKShapeNode(circleOfRadius: 5)
                jet.fillColor = UIColor(hex: "#FF2A85").withAlphaComponent(0.75)
                jet.strokeColor = .clear
                jet.position = CGPoint(x: tx, y: -h * 0.5 - 3)
                container.addChild(jet)
            }

        default:
            // Bioluminescent Carved Marble Bubble-Lift (Atlantis)
            let raft = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: 6)
            raft.fillColor = UIColor(hex: "#2B6A7E")
            raft.strokeColor = UIColor(hex: "#80FFDB")
            raft.lineWidth = 2.2
            container.addChild(raft)

            for bx in [-w * 0.32, 0, w * 0.32] {
                let bubble = SKShapeNode(circleOfRadius: 4.5)
                bubble.fillColor = UIColor(hex: "#80FFDB").withAlphaComponent(0.45)
                bubble.strokeColor = .white
                bubble.lineWidth = 1
                bubble.position = CGPoint(x: bx, y: -h * 0.5 - 4)
                container.addChild(bubble)
            }
        }
        return container
    }

    private func makePickupNode(pickup: ArenaPickupState) -> SKNode {
        let container = SKNode()
        container.position = CGPoint(x: pickup.x, y: pickup.y)
        container.zPosition = 20

        let gw = pickup.kind.goldWeapon
        let isGold = gw != nil
        let colorHex = gw?.primaryHex ?? (pickup.kind == .magmaHammer ? "#FF595E" : "#48CAE4")
        let glowHex = gw?.glowHex ?? (pickup.kind == .magmaHammer ? "#FFB703" : "#CAF0F8")

        // Tall elemental sky-beacon beam so fighters spot Elemental Premium Weapons across the huge map!
        let beam = SKShapeNode(rectOf: CGSize(width: isGold ? 36 : 24, height: isGold ? 190 : 110))
        beam.fillColor = UIColor(hex: colorHex).withAlphaComponent(isGold ? 0.18 : 0.13)
        beam.strokeColor = .clear
        beam.blendMode = .add
        container.addChild(beam)

        if let gw {
            // Custom GPU Elemental Shimmer Aura Shader!
            let shaderGlow = SKSpriteNode(color: .clear, size: CGSize(width: 84, height: 84))
            shaderGlow.blendMode = .add
            shaderGlow.shader = makeElementalShimmerShader(for: gw)
            container.addChild(shaderGlow)

            // Real-time elemental SKLightNode illuminating nearby 3D normal-mapped blocks!
            let elemLight = SKLightNode()
            elemLight.categoryBitMask = 1
            elemLight.lightColor = UIColor(hex: gw.primaryHex)
            elemLight.ambientColor = .clear
            elemLight.falloff = 1.55
            elemLight.zPosition = 26
            container.addChild(elemLight)

            // Render actual animated Elemental Premium Weapon silhouette!
            let weaponSilhouette = FighterVisualNode.makeGoldWeaponVisual(kind: gw, compactPickup: true)
            weaponSilhouette.zRotation = .pi * 0.25
            weaponSilhouette.run(.repeatForever(.sequence([
                .rotate(byAngle: 0.38, duration: 0.8),
                .rotate(byAngle: -0.38, duration: 0.8),
            ])))
            container.addChild(weaponSilhouette)

            let tag = SKLabelNode(text: "\(gw.iconEmoji) \(gw.shortName.uppercased())")
            tag.fontName = "AvenirNext-Heavy"
            tag.fontSize = 10
            tag.fontColor = UIColor(hex: gw.glowHex)
            tag.position = CGPoint(x: 0, y: 34)
            container.addChild(tag)
        } else {
            let ring = SKShapeNode(circleOfRadius: 22)
            ring.fillColor = UIColor(hex: colorHex).withAlphaComponent(0.24)
            ring.strokeColor = UIColor(hex: glowHex)
            ring.lineWidth = 2.5
            container.addChild(ring)

            let symbol = SKLabelNode(text: pickup.kind == .magmaHammer ? "🔥" : "⚡")
            symbol.fontSize = 20
            symbol.verticalAlignmentMode = .center
            container.addChild(symbol)

            ring.run(.repeatForever(.sequence([
                .scale(to: 1.15, duration: 0.55),
                .scale(to: 0.94, duration: 0.55),
            ])))
        }

        let bob = SKAction.sequence([
            .moveBy(x: 0, y: 8, duration: 0.68),
            .moveBy(x: 0, y: -8, duration: 0.68),
        ])
        bob.timingMode = .easeInEaseOut
        container.run(.repeatForever(bob))
        return container
    }

    private func updateCrownAndStormVisuals(dt: TimeInterval) {
        guard let snap = latestSnapshot else {
            crownNode?.isHidden = true
            stormOverlayNode.isHidden = true
            return
        }

        // 1. King of the Crown glowing floating crown (visible when loose on the map!)
        if let crown = snap.crown, crown.holderId == nil {
            if crownNode == nil {
                let node = SKNode()
                let beam = SKShapeNode(rectOf: CGSize(width: 24, height: 140), cornerRadius: 12)
                beam.fillColor = UIColor(hex: "#FFD166").withAlphaComponent(0.20)
                beam.strokeColor = .clear
                beam.position = CGPoint(x: 0, y: 40)
                node.addChild(beam)

                let ring = SKShapeNode(circleOfRadius: 26)
                ring.fillColor = UIColor(hex: "#FFD166").withAlphaComponent(0.24)
                ring.strokeColor = UIColor(hex: "#FFF3B0")
                ring.lineWidth = 2.8
                ring.glowWidth = 5
                node.addChild(ring)

                let emoji = SKLabelNode(text: "👑")
                emoji.fontSize = 26
                emoji.verticalAlignmentMode = .center
                node.addChild(emoji)

                let tag = SKLabelNode(text: "CROWN")
                tag.fontName = "AvenirNext-Heavy"
                tag.fontSize = 10
                tag.fontColor = UIColor(hex: "#FFD166")
                tag.position = CGPoint(x: 0, y: 34)
                node.addChild(tag)

                node.run(.repeatForever(.sequence([
                    .moveBy(x: 0, y: 7, duration: 0.65),
                    .moveBy(x: 0, y: -7, duration: 0.65),
                ])))
                node.zPosition = 20
                dynamicWorldLayer.addChild(node)
                crownNode = node
            }
            crownNode?.isHidden = false
            crownNode?.position = CGPoint(x: crown.x, y: crown.y)
        } else {
            crownNode?.isHidden = true
        }

        // 2. Sudden Death Storm Ring perimeter
        if snap.storm.isActive {
            stormOverlayNode.isHidden = false
            let safeRect = CGRect(
                x: snap.storm.safeMinX,
                y: snap.storm.safeMinY,
                width: max(40, snap.storm.safeMaxX - snap.storm.safeMinX),
                height: max(40, snap.storm.safeMaxY - snap.storm.safeMinY)
            )
            stormBorderNode.path = CGPath(roundedRect: safeRect, cornerWidth: 20, cornerHeight: 20, transform: nil)
            let pulse = 0.72 + 0.25 * sin(CGFloat(CACurrentMediaTime()) * 6.0)
            stormBorderNode.alpha = pulse
        } else {
            stormOverlayNode.isHidden = true
        }

        // 3. Interactive Mid-Match Stage Hazards (1.5s telegraph warning -> active visual spectacle!)
        if let haz = snap.hazard {
            hazardOverlayNode.isHidden = false
            let blink = 0.45 + 0.50 * abs(sin(CGFloat(CACurrentMediaTime()) * 11.0))
            let rect = CGRect(x: haz.x, y: haz.y, width: haz.w, height: haz.h)

            if haz.kind == .atlantisHydroGeyser {
                let leftCol = CGRect(x: arenaMap.width * 0.28, y: 40, width: 120, height: arenaMap.height - 120)
                let rightCol = CGRect(x: arenaMap.width * 0.66, y: 40, width: 120, height: arenaMap.height - 120)
                hazardShapeNode.path = CGPath(roundedRect: leftCol, cornerWidth: 24, cornerHeight: 24, transform: nil)
                hazardSecondaryNode.path = CGPath(roundedRect: rightCol, cornerWidth: 24, cornerHeight: 24, transform: nil)
                hazardSecondaryNode.isHidden = false
            } else {
                let displayRect: CGRect = (haz.kind == .metroExpressTrain && haz.isTelegraphing)
                    ? CGRect(x: 40, y: haz.y, width: arenaMap.width - 80, height: haz.h)
                    : rect
                hazardShapeNode.path = CGPath(roundedRect: displayRect, cornerWidth: 16, cornerHeight: 16, transform: nil)
                hazardSecondaryNode.isHidden = true
            }

            let primaryColor: UIColor = {
                switch haz.kind {
                case .neonLaserSweep: return UIColor(hex: "#FF2A85")
                case .canopySporeBurst: return UIColor(hex: "#52B788")
                case .metroExpressTrain: return UIColor(hex: "#F59E0B")
                case .saharaSandGust: return UIColor(hex: "#FFD166")
                case .atlantisHydroGeyser: return UIColor(hex: "#38BDF8")
                }
            }()

            if haz.isTelegraphing {
                hazardShapeNode.fillColor = primaryColor.withAlphaComponent(0.14 * blink)
                hazardShapeNode.strokeColor = primaryColor.withAlphaComponent(0.9 * blink)
                hazardShapeNode.lineWidth = 4
                hazardShapeNode.glowWidth = 6
                hazardSecondaryNode.fillColor = hazardShapeNode.fillColor
                hazardSecondaryNode.strokeColor = hazardShapeNode.strokeColor
                hazardSecondaryNode.lineWidth = 4
                hazardLabelNode.isHidden = false
                hazardLabelNode.text = "⚠️ HAZARD INCOMING"
                hazardLabelNode.position = CGPoint(x: arenaMap.width * 0.5, y: max(220, haz.y + haz.h + 24))
                hazardLabelNode.alpha = blink
            } else {
                hazardShapeNode.fillColor = primaryColor.withAlphaComponent(haz.kind == .metroExpressTrain ? 0.85 : 0.42)
                hazardShapeNode.strokeColor = UIColor.white.withAlphaComponent(0.95)
                hazardShapeNode.lineWidth = 5
                hazardShapeNode.glowWidth = 12
                hazardSecondaryNode.fillColor = hazardShapeNode.fillColor
                hazardSecondaryNode.strokeColor = hazardShapeNode.strokeColor
                hazardSecondaryNode.lineWidth = 5
                hazardSecondaryNode.glowWidth = 12
                hazardLabelNode.isHidden = true
            }
        } else {
            hazardOverlayNode.isHidden = true
        }

        // 4. Interactive Map-Specific World Toys (Portals, Crumble Bridge, Mushrooms, Hydro Jet, Rail Switch!)
        let activeToyIds = Set(snap.worldToys.map(\.id))
        for (id, node) in worldToyNodes where !activeToyIds.contains(id) {
            node.removeFromParent()
            worldToyNodes.removeValue(forKey: id)
        }
        let nowT = CGFloat(CACurrentMediaTime())
        for toy in snap.worldToys {
            let node: SKNode
            if let existing = worldToyNodes[toy.id] {
                node = existing
            } else {
                node = makeWorldToyNode(toy)
                dynamicWorldLayer.addChild(node)
                worldToyNodes[toy.id] = node
            }
            var pos = CGPoint(x: toy.rect.midX, y: toy.rect.midY)
            if toy.kind == .saharaCrumbleBridge {
                node.isHidden = toy.isCollapsed
                if toy.isShaking {
                    pos.x += sin(nowT * 48.0) * 5.0
                }
            } else if toy.kind == .atlantisHydroCurrent {
                node.xScale = toy.dirX >= 0 ? 1.0 : -1.0
                node.alpha = 0.65 + 0.25 * sin(nowT * 5.0)
            } else if toy.kind == .metroRailSwitch {
                node.alpha = toy.cooldown > 0 ? 0.35 : 1.0
            }
            node.position = pos
        }
    }

    private func makeWorldToyNode(_ toy: WorldToyState) -> SKNode {
        let root = SKNode()
        root.zPosition = 16
        switch toy.kind {
        case .neonPortalA, .neonPortalB:
            let colHex = toy.kind == .neonPortalA ? "#00F5FF" : "#FF2A85"
            let outer = SKShapeNode(ellipseOf: CGSize(width: toy.w, height: toy.h))
            outer.fillColor = UIColor(hex: colHex).withAlphaComponent(0.24)
            outer.strokeColor = UIColor(hex: colHex)
            outer.lineWidth = 3.5
            outer.glowWidth = 8.0
            root.addChild(outer)

            let inner = SKShapeNode(ellipseOf: CGSize(width: toy.w * 0.55, height: toy.h * 0.65))
            inner.fillColor = UIColor.white.withAlphaComponent(0.35)
            inner.strokeColor = .white
            inner.lineWidth = 1.6
            inner.run(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.55), .scale(to: 0.85, duration: 0.55)])))
            root.addChild(inner)

            let lbl = SKLabelNode(text: "🌀 WARP")
            lbl.fontName = "AvenirNext-Heavy"
            lbl.fontSize = 9.5
            lbl.fontColor = UIColor(hex: colHex)
            lbl.position = CGPoint(x: 0, y: toy.h * 0.5 + 8)
            root.addChild(lbl)

        case .saharaCrumbleBridge:
            let slab = SKShapeNode(rectOf: CGSize(width: toy.w, height: toy.h), cornerRadius: 5)
            slab.fillColor = UIColor(hex: "#C97A40")
            slab.strokeColor = UIColor(hex: "#FFD166")
            slab.lineWidth = 2.4
            root.addChild(slab)
            let cracks = CGMutablePath()
            cracks.move(to: CGPoint(x: -toy.w * 0.3, y: toy.h * 0.4))
            cracks.addLine(to: CGPoint(x: -toy.w * 0.1, y: -toy.h * 0.3))
            cracks.move(to: CGPoint(x: toy.w * 0.15, y: toy.h * 0.4))
            cracks.addLine(to: CGPoint(x: toy.w * 0.3, y: -toy.h * 0.35))
            let crackShape = SKShapeNode(path: cracks)
            crackShape.strokeColor = UIColor(hex: "#4A2511")
            crackShape.lineWidth = 2.0
            root.addChild(crackShape)

        case .canopyBounceMushroom:
            let stem = SKShapeNode(rectOf: CGSize(width: 22, height: 18), cornerRadius: 4)
            stem.fillColor = UIColor(hex: "#F4E4C1")
            stem.strokeColor = UIColor(hex: "#8D5B4C")
            stem.lineWidth = 1.5
            stem.position = CGPoint(x: 0, y: -8)
            root.addChild(stem)

            let cap = SKShapeNode(ellipseOf: CGSize(width: toy.w, height: 24))
            cap.fillColor = UIColor(hex: "#E63946")
            cap.strokeColor = UIColor(hex: "#FFD166")
            cap.lineWidth = 2.4
            cap.glowWidth = 4.0
            cap.position = CGPoint(x: 0, y: 6)
            cap.run(.repeatForever(.sequence([.scaleY(to: 1.08, duration: 0.45), .scaleY(to: 0.94, duration: 0.45)])))
            root.addChild(cap)

            for sx in [-16.0, 0.0, 16.0] {
                let spot = SKShapeNode(circleOfRadius: 4)
                spot.fillColor = UIColor(hex: "#FFF8DC")
                spot.strokeColor = .clear
                spot.position = CGPoint(x: sx, y: 8)
                root.addChild(spot)
            }

        case .atlantisHydroCurrent:
            let stream = SKShapeNode(rectOf: CGSize(width: toy.w, height: toy.h), cornerRadius: 24)
            stream.fillColor = UIColor(hex: "#00BBF9").withAlphaComponent(0.14)
            stream.strokeColor = UIColor(hex: "#80FFDB").withAlphaComponent(0.55)
            stream.lineWidth = 2.0
            root.addChild(stream)
            for idx in -2...2 {
                let chev = SKLabelNode(text: "❯❯")
                chev.fontName = "AvenirNext-Heavy"
                chev.fontSize = 20
                chev.fontColor = UIColor(hex: "#80FFDB").withAlphaComponent(0.75)
                chev.verticalAlignmentMode = .center
                chev.position = CGPoint(x: CGFloat(idx) * 140, y: 0)
                root.addChild(chev)
            }

        case .metroRailSwitch:
            let box = SKShapeNode(rectOf: CGSize(width: toy.w, height: toy.h), cornerRadius: 10)
            box.fillColor = UIColor(hex: "#1E293B")
            box.strokeColor = UIColor(hex: "#F59E0B")
            box.lineWidth = 2.8
            box.glowWidth = 6.0
            root.addChild(box)
            let bolt = SKLabelNode(text: "⚡")
            bolt.fontSize = 22
            bolt.verticalAlignmentMode = .center
            root.addChild(bolt)
        }
        return root
    }

    // MARK: - Fighter Visual Synchronization

    private func updateFighters(dt: TimeInterval) {
        guard let snap = latestSnapshot else { return }

        let activeIds = Set(snap.fighters.map(\.id))
        for (id, node) in fighterNodes where !activeIds.contains(id) {
            node.removeFromParent()
            fighterNodes.removeValue(forKey: id)
        }

        let localTeamId = isAttractMode
            ? nil
            : snap.fighters.first(where: { $0.id == localPlayerId })?.teamId

        for fighter in snap.fighters {
            let node: FighterVisualNode
            if let existing = fighterNodes[fighter.id] {
                node = existing
            } else {
                node = FighterVisualNode(fighter: fighter, isLocal: !isAttractMode && fighter.id == localPlayerId)
                fighterLayer.addChild(node)
                fighterNodes[fighter.id] = node
            }
            let team = snap.team(for: fighter)
            let isAlly = snap.teamMode.isTeamBattle
                && localTeamId != nil
                && fighter.teamId == localTeamId
                && fighter.id != localPlayerId
            node.sync(
                with: fighter,
                isLocal: !isAttractMode && fighter.id == localPlayerId,
                team: team,
                isAlly: isAlly,
                hasCrown: snap.crown?.holderId == fighter.id,
                dt: dt
            )

            if fighter.isAlive && (fighter.dashTimer > 0 || fighter.quicksilverTimer > 0 && abs(fighter.vx) > 290 && Int.random(in: 0..<3) == 0) {
                spawnAfterimage(for: fighter)
            }
            if fighter.isAlive && fighter.goldWeaponTimer > 0, let gw = fighter.activeGoldWeapon, Int.random(in: 0..<3) == 0 {
                let sparkCol = UIColor(hex: Bool.random() ? gw.primaryHex : gw.secondaryHex)
                let bias: CGFloat = (gw == .goldAxe) ? 130 : (gw == .goldMace ? 40 : 90)
                spawnSparks(at: CGPoint(x: fighter.x, y: fighter.y + 4), color: sparkCol, count: 1, speed: 95, upwardBias: bias)
            }
            if fighter.isAlive && fighter.magmaHammerTimer > 0 && Int.random(in: 0..<4) == 0 {
                spawnSparks(at: CGPoint(x: fighter.x, y: fighter.y), color: UIColor(hex: "#FF6B35"), count: 1, speed: 70, upwardBias: 90)
            }
            if fighter.isAlive && fighter.rage >= 100.0 && Int.random(in: 0..<4) == 0 {
                let ultCol = UIColor(hex: fighter.fighterStyle.region.primaryHex)
                spawnSparks(at: CGPoint(x: fighter.x + Double.random(in: -14...14), y: fighter.y), color: ultCol, count: 1, speed: 85, upwardBias: 110)
            }
            // Hero Mastery cosmetic hammer spark trail (Silver / Gold / Sultan Crown!)
            if fighter.isAlive && fighter.masteryTier >= .silver && (fighter.swingPhase == .active || fighter.swingPhase == .windup) {
                let trailHex = fighter.masteryTier >= .gold ? "#FFD166" : "#E2E8F0"
                spawnSparks(at: CGPoint(x: fighter.x + fighter.facing * 26, y: fighter.y), color: UIColor(hex: trailHex), count: 2, speed: 120, upwardBias: 40)
            }
            if fighter.isAlive && fighter.hp <= 2 && Int.random(in: 0..<6) == 0 {
                spawnSparks(at: CGPoint(x: fighter.x, y: fighter.y + 8), color: UIColor(hex: "#FF4D6D"), count: 1, speed: 60, upwardBias: 70)
            }
            // Celebratory golden sparks around the winner when the round finishes
            if let snap = latestSnapshot, snap.phase == .roundOver, fighter.isAlive,
                (fighter.id == snap.winnerId || (snap.winnerTeamId != nil && fighter.teamId == snap.winnerTeamId)),
                Int.random(in: 0..<4) == 0
            {
                let celebrationColor = Int.random(in: 0..<2) == 0 ? UIColor(hex: "#FFD166") : UIColor(hex: fighter.palette.hammerHex)
                spawnSparks(at: CGPoint(x: fighter.x + Double.random(in: -18...18), y: fighter.y + 22), color: celebrationColor, count: 2, speed: 120, upwardBias: 150)
            }
        }
    }

    // MARK: - Dynamic Arena Camera (Smooth Player Tracking + Look-Ahead + Parallax for 2240×1320 Maps)

    private func updateCamera(dt: TimeInterval) {
        guard size.width > 10 && size.height > 10 else { return }
        let arenaW = CGFloat(arenaMap.width)
        let arenaH = CGFloat(arenaMap.height)
        let fullFitScale = max(arenaW / size.width, arenaH / size.height) * 1.02

        // Comfortable tactical viewport showing ~1360×780 of the massive 2240×1320 multi-tier arena
        let gameplayScale = min(fullFitScale, max(1320.0 / size.width, 760.0 / size.height))

        var targetPos = CGPoint(x: arenaW * 0.5, y: arenaH * 0.5)
        var targetScale = isAttractMode ? min(fullFitScale, gameplayScale * 1.18) : gameplayScale

        var isWinnerZoom = false
        if let snap = latestSnapshot {
            let alive = snap.fighters.filter(\.isAlive)
            let isVictoryState = snap.phase == .roundOver || (!isAttractMode && snap.winnerId != nil) || (!isAttractMode && snap.winnerTeamId != nil)

            if isVictoryState, !isAttractMode {
                // Dramatic cinematic camera zoom onto the winning hero (or surviving champion of winning team)!
                let winnerFighter: FighterState? = {
                    if let wid = snap.winnerId, let f = snap.fighters.first(where: { $0.id == wid }) {
                        return f
                    }
                    if let wtid = snap.winnerTeamId {
                        let teamAlive = alive.filter { $0.teamId == wtid }
                        if let localWinner = teamAlive.first(where: { $0.id == localPlayerId }) {
                            return localWinner
                        }
                        return teamAlive.first ?? snap.fighters.first(where: { $0.teamId == wtid })
                    }
                    return alive.first
                }()

                if let champ = winnerFighter {
                    isWinnerZoom = true
                    targetScale = gameplayScale * 0.44
                    targetPos = CGPoint(x: champ.x, y: champ.y + 18)
                    victorySpotlightNode.isHidden = false
                    victorySpotlightNode.position = CGPoint(x: champ.x, y: champ.y)
                    let beamPulse = 0.85 + 0.15 * sin(CGFloat(CACurrentMediaTime()) * 4.5)
                    victorySpotlightNode.alpha = beamPulse
                } else {
                    victorySpotlightNode.isHidden = true
                }
            } else {
                victorySpotlightNode.isHidden = true
            }
            if !isVictoryState, !isAttractMode, snap.isFinalDuel, alive.count == 2 {
                // Cinematic 1v1 Final Duel Action Camera — dynamically frames both duelists & tightens zoom!
                let a = alive[0]
                let b = alive[1]
                let midX = (a.x + b.x) * 0.5
                let midY = (a.y + b.y) * 0.5
                let spanX = abs(a.x - b.x) + 460
                let spanY = abs(a.y - b.y) + 320
                let duelFit = max(CGFloat(spanX) / size.width, CGFloat(spanY) / size.height)
                targetPos = CGPoint(x: midX, y: midY)
                targetScale = max(gameplayScale * 0.72, min(gameplayScale * 1.04, duelFit))
            } else if !isVictoryState, !isAttractMode, let me = alive.first(where: { $0.id == localPlayerId }) {
                if alive.count == 1 {
                    isWinnerZoom = true
                    targetScale = gameplayScale * 0.44
                    targetPos = CGPoint(x: me.x, y: me.y + 18)
                } else {
                    // Follow local player smoothly with subtle velocity look-ahead
                    let lookX = max(-110, min(110, me.vx * 0.24))
                    let lookY = max(-65, min(65, me.vy * 0.08))
                    targetPos = CGPoint(x: me.x + lookX, y: me.y + lookY)
                    let speedRatio = min(1.0, hypot(me.vx, me.vy) / 680.0)
                    targetScale = gameplayScale * (1.0 + CGFloat(speedRatio) * 0.07)
                }
            } else if !isVictoryState, !isAttractMode, let specId = spectateTargetId, let spec = alive.first(where: { $0.id == specId }) {
                // Live Spectator Camera tracking the selected survivor!
                let lookX = max(-90, min(90, spec.vx * 0.20))
                targetPos = CGPoint(x: spec.x + lookX, y: spec.y)
                targetScale = gameplayScale * 0.94
            } else if let solo = alive.first, alive.count == 1 {
                isWinnerZoom = true
                targetScale = gameplayScale * 0.46
                targetPos = CGPoint(x: solo.x, y: solo.y + 18)
            } else if !alive.isEmpty {
                // Attract mode or Spectating: smoothly follow the densest action center!
                let avgX = alive.map(\.x).reduce(0, +) / Double(alive.count)
                let avgY = alive.map(\.y).reduce(0, +) / Double(alive.count)
                let focusFighter = alive.min(by: {
                    hypot($0.x - avgX, $0.y - avgY) < hypot($1.x - avgX, $1.y - avgY)
                }) ?? alive[0]
                targetPos = CGPoint(x: focusFighter.x, y: focusFighter.y)
                targetScale = isAttractMode ? gameplayScale * 1.15 : gameplayScale * 1.08
            }
        }

        let visibleHalfW = (size.width * targetScale) * 0.5
        let visibleHalfH = (size.height * targetScale) * 0.5
        targetPos.x = visibleHalfW * 2 < arenaW
            ? max(visibleHalfW, min(arenaW - visibleHalfW, targetPos.x))
            : arenaW * 0.5
        targetPos.y = visibleHalfH * 2 < arenaH
            ? max(visibleHalfH, min(arenaH - visibleHalfH, targetPos.y))
            : arenaH * 0.5

        let lerp = CGFloat(min(1.0, dt * (isWinnerZoom ? 4.2 : 6.8)))
        cameraNode.setScale(cameraNode.xScale + (targetScale - cameraNode.xScale) * lerp)
        var camPos = CGPoint(
            x: cameraNode.position.x + (targetPos.x - cameraNode.position.x) * lerp,
            y: cameraNode.position.y + (targetPos.y - cameraNode.position.y) * lerp
        )

        if shakeTrauma > 0.001 {
            let power = shakeTrauma * shakeTrauma * 22.0
            camPos.x += CGFloat.random(in: -power...power)
            camPos.y += CGFloat.random(in: -power...power)
            shakeTrauma = max(0, shakeTrauma - CGFloat(dt) * 2.5)
        }
        cameraNode.position = camPos

        // Deep 3D Parallax on our bespoke panoramic world backdrop!
        if let bg = backdropSprite {
            let offsetX = (camPos.x - arenaW * 0.5) * 0.16
            let offsetY = (camPos.y - arenaH * 0.5) * 0.14
            bg.position = CGPoint(x: arenaW * 0.5 + offsetX, y: arenaH * 0.5 + offsetY)
        }
    }

    // MARK: - Juicy Combat VFX (Sparks, Ragdoll Debris, Dust, Shockwaves)

    private func handleVisualEvent(_ event: CombatEvent) {
        let pt = CGPoint(x: event.x, y: event.y)
        switch event.kind {
        case .hit:
            let actor = latestSnapshot?.fighters.first(where: { $0.id == event.actorId })
            let elem = (actor?.goldWeaponTimer ?? 0) > 0 ? actor?.activeGoldWeapon : nil
            let hitPrimary = UIColor(hex: elem?.primaryHex ?? actor?.fighterStyle.signatureHammer.arcHex ?? "#FFB703")
            let hitRing = UIColor(hex: elem?.secondaryHex ?? "#FF595E")
            shakeTrauma = min(1.0, shakeTrauma + (elem != nil ? 0.66 : 0.56))
            spawnCombatFlashLight(at: pt, color: hitPrimary)
            spawnSparks(at: pt, color: hitPrimary, count: elem != nil ? 22 : 16, speed: elem != nil ? 300 : 260)
            spawnSlashStreak(at: pt, color: hitPrimary, facing: CGFloat(actor?.facing ?? 1))
            spawnShockwave(at: pt, color: hitRing, maxRadius: elem == .goldAxe ? 98 : (elem == .goldHalberd ? 84 : 56))
            spawnFloatingText(event.detail ?? "-1", at: CGPoint(x: pt.x, y: pt.y + 30), color: hitPrimary, fontSize: elem != nil ? 24 : 22)

        case .heavySwing:
            shakeTrauma = min(1.0, shakeTrauma + 0.25)
            spawnSparks(at: pt, color: UIColor(hex: "#FFD166"), count: 10, speed: 190)
            if let cry = event.detail {
                spawnFloatingText(cry, at: CGPoint(x: pt.x, y: pt.y + 42), color: UIColor(hex: "#FFD166"), fontSize: 16)
            }

        case .clash:
            shakeTrauma = min(1.0, shakeTrauma + 0.72)
            spawnCombatFlashLight(at: pt, color: UIColor(hex: "#FFF3B0"))
            spawnSparks(at: pt, color: UIColor(hex: "#FFF3B0"), count: 28, speed: 360)
            spawnShockwave(at: pt, color: UIColor(hex: "#FFD166"), maxRadius: 96)
            spawnShockwave(at: pt, color: .white, maxRadius: 58)
            spawnFloatingText(event.detail ?? "⚔️ HAMMER CLASH!", at: CGPoint(x: pt.x, y: pt.y + 38), color: UIColor(hex: "#FFE66D"), fontSize: 27)

        case .perfectParry:
            shakeTrauma = min(1.0, shakeTrauma + 0.62)
            spawnCombatFlashLight(at: pt, color: UIColor(hex: "#38BDF8"))
            spawnShockwave(at: pt, color: UIColor(hex: "#38BDF8"), maxRadius: 92)
            spawnShockwave(at: pt, color: UIColor(hex: "#FFD166"), maxRadius: 62)
            spawnSparks(at: pt, color: UIColor(hex: "#E0F7FF"), count: 26, speed: 330)
            spawnFloatingText("🛡️ PERFECT PARRY!", at: CGPoint(x: pt.x, y: pt.y + 42), color: UIColor(hex: "#38BDF8"), fontSize: 25)

        case .spectatorCheer:
            spawnFloatingText(event.detail ?? "🔥", at: CGPoint(x: pt.x + CGFloat.random(in: -140...140), y: pt.y), color: UIColor(hex: "#FFD166"), fontSize: 24)

        case .wallSlam:
            shakeTrauma = min(1.0, shakeTrauma + 0.55)
            spawnSparks(at: pt, color: UIColor(hex: "#E07A5F"), count: 16, speed: 230)
            spawnShockwave(at: pt, color: UIColor(hex: "#FFB703"), maxRadius: 44)
            spawnFloatingText("WALL SLAM!", at: CGPoint(x: pt.x, y: pt.y + 32), color: UIColor(hex: "#FFB703"), fontSize: 18)

        case .groundPoundLand:
            let actor = latestSnapshot?.fighters.first(where: { $0.id == event.actorId })
            let isGravitySlam = (actor?.goldWeaponTimer ?? 0) > 0 && (actor?.activeGoldWeapon?.hasGravitySlam ?? false)
            shakeTrauma = min(1.0, shakeTrauma + (isGravitySlam ? 0.92 : 0.65))
            spawnSparks(at: pt, color: UIColor(hex: isGravitySlam ? "#A855F7" : "#FFD166"), count: isGravitySlam ? 28 : 18, speed: isGravitySlam ? 340 : 270, upwardBias: 85)
            spawnShockwave(at: pt, color: UIColor(hex: isGravitySlam ? "#FFD166" : "#FF9F1C"), maxRadius: isGravitySlam ? 155 : 88)
            spawnGroundScorch(at: pt, color: UIColor(hex: isGravitySlam ? "#A855F7" : "#FFB703"), width: isGravitySlam ? 130 : 78)
            if isGravitySlam {
                spawnShockwave(at: pt, color: UIColor(hex: "#7C3AED"), maxRadius: 120)
                spawnFloatingText("👑 GRAVITY SLAM!", at: CGPoint(x: pt.x, y: pt.y + 38), color: UIColor(hex: "#FFD166"), fontSize: 20)
            }

        case .barricadeHit:
            shakeTrauma = min(1.0, shakeTrauma + 0.3)
            spawnWoodDebris(at: pt, count: 6)

        case .barricadeBreak:
            shakeTrauma = min(1.0, shakeTrauma + 0.55)
            spawnWoodDebris(at: pt, count: 16)
            spawnFloatingText("BREACHED!", at: CGPoint(x: pt.x, y: pt.y + 24), color: UIColor(hex: "#E9C46A"), fontSize: 18)

        case .pickupCollect:
            spawnSparks(at: pt, color: UIColor(hex: "#64DFDF"), count: 20, speed: 240)
            spawnShockwave(at: pt, color: UIColor(hex: "#FFD166"), maxRadius: 68)
            spawnFloatingText(event.detail ?? "POWER UP!", at: CGPoint(x: pt.x, y: pt.y + 30), color: UIColor(hex: "#FFD166"), fontSize: 20)

        case .eliminated:
            shakeTrauma = 1.0
            spawnSparks(at: pt, color: UIColor(hex: "#FF4D6D"), count: 36, speed: 380)
            spawnSparks(at: pt, color: UIColor(hex: "#FFB703"), count: 22, speed: 290)
            spawnShockwave(at: pt, color: UIColor(hex: "#FF4D6D"), maxRadius: 124)
            spawnRagdollKO(at: pt, targetId: event.targetId)
            spawnFloatingText("K.O.!", at: CGPoint(x: pt.x, y: pt.y + 42), color: UIColor(hex: "#FF4D6D"), fontSize: 32)

        case .jumpPad:
            spawnSparks(at: pt, color: UIColor(hex: "#90E0EF"), count: 12, speed: 190, upwardBias: 180)

        case .dash:
            spawnSparks(at: pt, color: UIColor(hex: "#CAF0F8"), count: 7, speed: 120)

        case .land:
            spawnLandingDust(at: pt)

        case .roundWin, .seriesWin:
            spawnSparks(at: pt, color: UIColor(hex: "#FFD166"), count: 44, speed: 340, upwardBias: 130)

        case .pickupSpawn:
            spawnSparks(at: pt, color: UIColor(hex: "#FFD166"), count: 22, speed: 240, upwardBias: 110)
            spawnShockwave(at: pt, color: UIColor(hex: "#FFD166"), maxRadius: 78)
            spawnFloatingText(event.detail ?? "GOLD WEAPON!", at: CGPoint(x: pt.x, y: pt.y + 34), color: UIColor(hex: "#FFF3B0"), fontSize: 18)

        case .crownPickup:
            spawnSparks(at: pt, color: UIColor(hex: "#FFD166"), count: 26, speed: 260, upwardBias: 120)
            spawnShockwave(at: pt, color: UIColor(hex: "#FFD166"), maxRadius: 88)
            spawnFloatingText("👑 CROWNED!", at: CGPoint(x: pt.x, y: pt.y + 36), color: UIColor(hex: "#FFD166"), fontSize: 22)

        case .crownDrop:
            spawnSparks(at: pt, color: UIColor(hex: "#FFB703"), count: 16, speed: 200)
            spawnShockwave(at: pt, color: UIColor(hex: "#FFB703"), maxRadius: 64)

        case .stormWarning:
            shakeTrauma = min(1.0, shakeTrauma + 0.55)
            spawnShockwave(at: pt, color: UIColor(hex: "#FF2A85"), maxRadius: 220)

        case .emote:
            spawnSparks(at: pt, color: UIColor(hex: "#FFD166"), count: 6, speed: 95, upwardBias: 65)

        case .ultimateCast:
            let actor = latestSnapshot?.fighters.first(where: { $0.id == event.actorId })
            let region = actor?.fighterStyle.region ?? .gulf
            let ultColor = UIColor(hex: region.primaryHex)
            shakeTrauma = 1.0
            spawnCombatFlashLight(at: pt, color: ultColor)
            spawnShockwave(at: pt, color: ultColor, maxRadius: 240)
            spawnShockwave(at: pt, color: .white, maxRadius: 165)
            spawnGroundScorch(at: CGPoint(x: pt.x, y: pt.y - 24), color: ultColor, width: 150)
            spawnSparks(at: pt, color: ultColor, count: 46, speed: 420, upwardBias: 140)
            spawnFloatingText(event.detail ?? "ULTIMATE!", at: CGPoint(x: pt.x, y: pt.y + 52), color: ultColor, fontSize: 28)

        case .hazardWarning:
            shakeTrauma = min(1.0, shakeTrauma + 0.35)
            spawnFloatingText(event.detail ?? "⚠️ HAZARD!", at: CGPoint(x: pt.x, y: pt.y + 40), color: UIColor(hex: "#FFD166"), fontSize: 24)

        case .hazardHit:
            shakeTrauma = min(1.0, shakeTrauma + 0.65)
            spawnSparks(at: pt, color: UIColor(hex: "#FF4D6D"), count: 22, speed: 300, upwardBias: 90)
            spawnShockwave(at: pt, color: UIColor(hex: "#FFD166"), maxRadius: 85)
            spawnFloatingText(event.detail ?? "⚠️ -1", at: CGPoint(x: pt.x, y: pt.y + 34), color: UIColor(hex: "#FFD166"), fontSize: 22)

        case .worldToyTrigger:
            let col: UIColor = {
                switch event.detail {
                case "portal": return UIColor(hex: "#00F5FF")
                case "mushroom": return UIColor(hex: "#52B788")
                case "switch": return UIColor(hex: "#F59E0B")
                default: return UIColor(hex: "#FFD166")
                }
            }()
            spawnShockwave(at: pt, color: col, maxRadius: 96)
            spawnSparks(at: pt, color: col, count: 20, speed: 270, upwardBias: 80)

        case .comboMilestone:
            spawnFloatingText(event.detail ?? "🔥 COMBO!", at: CGPoint(x: pt.x, y: pt.y + 44), color: UIColor(hex: "#FFD166"), fontSize: 24)
            spawnSparks(at: pt, color: UIColor(hex: "#FFB703"), count: 16, speed: 240)

        case .ringOutKO:
            shakeTrauma = 1.0
            spawnCombatFlashLight(at: pt, color: UIColor(hex: "#FF4D6D"))
            spawnShockwave(at: pt, color: UIColor(hex: "#FF4D6D"), maxRadius: 210)
            spawnShockwave(at: pt, color: UIColor(hex: "#FFD166"), maxRadius: 145)
            spawnSparks(at: pt, color: UIColor(hex: "#FFD166"), count: 44, speed: 420)
            spawnFloatingText("💥 RING-OUT!", at: CGPoint(x: pt.x, y: pt.y + 48), color: UIColor(hex: "#FF4D6D"), fontSize: 32)

        case .waveCleared:
            shakeTrauma = min(1.0, shakeTrauma + 0.45)
            spawnShockwave(at: pt, color: UIColor(hex: "#10B981"), maxRadius: 200)
            spawnFloatingText(event.detail ?? "🌊 NEXT WAVE!", at: pt, color: UIColor(hex: "#34D399"), fontSize: 28)

        case .teammateRevived:
            spawnShockwave(at: pt, color: UIColor(hex: "#34D399"), maxRadius: 110)
            spawnSparks(at: pt, color: UIColor(hex: "#34D399"), count: 26, speed: 260, upwardBias: 120)
            spawnFloatingText("💚 REVIVED!", at: CGPoint(x: pt.x, y: pt.y + 36), color: UIColor(hex: "#34D399"), fontSize: 22)

        case .swing, .countdownTick, .roundStart, .finalDuel:
            break
        }
    }

    private func spawnRagdollKO(at pt: CGPoint, targetId: String?) {
        let colorHex = latestSnapshot?.fighters.first(where: { $0.id == targetId })?.palette.bodyHex ?? "#E63946"
        let hammerHex = latestSnapshot?.fighters.first(where: { $0.id == targetId })?.palette.hammerHex ?? "#FFB703"

        // Flying spinning warhammer piece
        let flyingHammer = SKShapeNode(rectOf: CGSize(width: 24, height: 14), cornerRadius: 3)
        flyingHammer.fillColor = UIColor(hex: hammerHex)
        flyingHammer.strokeColor = .white
        flyingHammer.lineWidth = 1.5
        flyingHammer.position = pt
        fxLayer.addChild(flyingHammer)
        launchArcingDebris(flyingHammer, vx: CGFloat.random(in: -220...220), vy: CGFloat.random(in: 240...360))

        // Flying spinning helmet & armor shards
        for _ in 0..<5 {
            let shard = SKShapeNode(rectOf: CGSize(width: CGFloat.random(in: 9...16), height: CGFloat.random(in: 7...13)), cornerRadius: 3)
            shard.fillColor = UIColor(hex: colorHex)
            shard.strokeColor = .white.withAlphaComponent(0.6)
            shard.lineWidth = 1
            shard.position = pt
            fxLayer.addChild(shard)
            launchArcingDebris(shard, vx: CGFloat.random(in: -280...280), vy: CGFloat.random(in: 160...340))
        }
    }

    private func spawnWoodDebris(at pt: CGPoint, count: Int) {
        for _ in 0..<count {
            let plank = SKShapeNode(rectOf: CGSize(width: CGFloat.random(in: 10...20), height: 5), cornerRadius: 1)
            plank.fillColor = UIColor(hex: Bool.random() ? "#A47148" : "#6F4E37")
            plank.strokeColor = UIColor(hex: "#3D2B1F")
            plank.lineWidth = 1
            plank.position = pt
            fxLayer.addChild(plank)
            launchArcingDebris(plank, vx: CGFloat.random(in: -220...220), vy: CGFloat.random(in: 100...260))
        }
    }

    private func launchArcingDebris(_ node: SKNode, vx: CGFloat, vy: CGFloat) {
        let startPos = node.position
        let startRot = node.zRotation
        let spin = CGFloat.random(in: -10...10)
        let dur: TimeInterval = 0.85
        // Frame-rate independent closed-form ballistic arc (identical on 30Hz, 60Hz, and 120Hz ProMotion!)
        let move = SKAction.customAction(withDuration: dur) { n, elapsed in
            let t = CGFloat(elapsed)
            n.position.x = startPos.x + vx * t
            n.position.y = startPos.y + vy * t - 410.0 * t * t
            n.zRotation = startRot + spin * t
            n.alpha = max(0, 1.0 - t / CGFloat(dur))
        }
        node.run(.sequence([move, .removeFromParent()]))
    }

    private func spawnSparks(at point: CGPoint, color: UIColor, count: Int, speed: CGFloat, upwardBias: CGFloat = 0) {
        for _ in 0..<count {
            let spark = SKShapeNode(rectOf: CGSize(width: CGFloat.random(in: 4...10), height: 3), cornerRadius: 1.5)
            spark.fillColor = color
            spark.strokeColor = .clear
            spark.position = point
            let angle = CGFloat.random(in: 0...(2 * .pi))
            spark.zRotation = angle
            fxLayer.addChild(spark)

            let mag = CGFloat.random(in: speed * 0.45...speed)
            let dx = cos(angle) * mag * 0.28
            let dy = (sin(angle) * mag + upwardBias) * 0.28
            let duration = TimeInterval.random(in: 0.22...0.44)
            spark.run(.sequence([
                .group([
                    .moveBy(x: dx, y: dy, duration: duration),
                    .fadeOut(withDuration: duration),
                    .scale(to: 0.2, duration: duration),
                ]),
                .removeFromParent(),
            ]))
        }
    }

    private func spawnShockwave(at point: CGPoint, color: UIColor, maxRadius: CGFloat) {
        let ring = SKShapeNode(circleOfRadius: 10)
        ring.position = point
        ring.fillColor = .clear
        ring.strokeColor = color
        ring.lineWidth = 4.5
        fxLayer.addChild(ring)

        let scale = maxRadius / 10.0
        ring.run(.sequence([
            .group([
                .scale(to: scale, duration: 0.22),
                .fadeOut(withDuration: 0.22),
            ]),
            .removeFromParent(),
        ]))
    }

    private func spawnSlashStreak(at point: CGPoint, color: UIColor, facing: CGFloat) {
        let streak = SKShapeNode(rectOf: CGSize(width: 56, height: 5.5), cornerRadius: 2.75)
        streak.fillColor = .white
        streak.strokeColor = color
        streak.lineWidth = 2.0
        streak.glowWidth = 6.0
        streak.position = point
        streak.zRotation = (facing >= 0 ? 0.32 : -0.32) + CGFloat.random(in: -0.25...0.25)
        streak.zPosition = 50
        fxLayer.addChild(streak)
        streak.run(.sequence([
            .group([
                .scaleX(to: 2.1, duration: 0.14),
                .scaleY(to: 0.2, duration: 0.14),
                .fadeOut(withDuration: 0.15),
            ]),
            .removeFromParent(),
        ]))
    }

    private func spawnLandingDust(at point: CGPoint) {
        for dir in [-1.0, 1.0] {
            let puff = SKShapeNode(ellipseOf: CGSize(width: 16, height: 8))
            puff.fillColor = UIColor.white.withAlphaComponent(0.38)
            puff.strokeColor = .clear
            puff.position = CGPoint(x: point.x + CGFloat(dir) * 8, y: point.y + 3)
            puff.zPosition = 26
            fxLayer.addChild(puff)
            puff.run(.sequence([
                .group([
                    .moveBy(x: CGFloat(dir) * 26, y: 8, duration: 0.26),
                    .scale(to: 1.55, duration: 0.26),
                    .fadeOut(withDuration: 0.26),
                ]),
                .removeFromParent(),
            ]))
        }
    }

    private func spawnGroundScorch(at point: CGPoint, color: UIColor, width: CGFloat) {
        let scorch = SKNode()
        scorch.position = point
        scorch.zPosition = 14

        let base = SKShapeNode(ellipseOf: CGSize(width: width, height: 12))
        base.fillColor = UIColor.black.withAlphaComponent(0.45)
        base.strokeColor = color.withAlphaComponent(0.75)
        base.lineWidth = 2.2
        base.glowWidth = 5.0
        scorch.addChild(base)

        let cracks = CGMutablePath()
        cracks.move(to: CGPoint(x: -width * 0.42, y: 0))
        cracks.addLine(to: CGPoint(x: -width * 0.14, y: 4))
        cracks.addLine(to: CGPoint(x: 0, y: -3))
        cracks.addLine(to: CGPoint(x: width * 0.22, y: 3))
        cracks.addLine(to: CGPoint(x: width * 0.44, y: -1))
        let crackNode = SKShapeNode(path: cracks)
        crackNode.strokeColor = color
        crackNode.lineWidth = 2.0
        scorch.addChild(crackNode)

        dynamicWorldLayer.addChild(scorch)
        scorch.run(.sequence([
            .wait(forDuration: 4.5),
            .fadeOut(withDuration: 1.8),
            .removeFromParent(),
        ]))
    }

    private func spawnFloatingText(_ text: String, at point: CGPoint, color: UIColor, fontSize: CGFloat) {
        let label = SKLabelNode(text: text)
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = fontSize
        label.fontColor = color
        label.position = point
        label.zPosition = 58
        fxLayer.addChild(label)

        label.run(.sequence([
            .group([
                .moveBy(x: 0, y: 44, duration: 0.68),
                .sequence([
                    .scale(to: 1.28, duration: 0.09),
                    .scale(to: 1.0, duration: 0.14),
                    .fadeOut(withDuration: 0.45),
                ]),
            ]),
            .removeFromParent(),
        ]))
    }

    private func spawnAfterimage(for fighter: FighterState) {
        let ghost = SKShapeNode(
            rectOf: CGSize(width: GameConstants.playerWidth, height: GameConstants.playerHeight),
            cornerRadius: 10
        )
        ghost.position = CGPoint(x: fighter.x, y: fighter.y)
        ghost.fillColor = UIColor(hex: fighter.quicksilverTimer > 0 ? "#48CAE4" : fighter.palette.trimHex).withAlphaComponent(0.32)
        ghost.strokeColor = .clear
        ghost.zPosition = 16
        fxLayer.addChild(ghost)
        ghost.run(.sequence([.fadeOut(withDuration: 0.16), .removeFromParent()]))
    }

    private func updateAmbientEmbers(dt: TimeInterval) {
        ambientTimer += dt
        guard ambientTimer >= 0.18 else { return }
        ambientTimer = 0

        let particle: SKShapeNode
        var rise = CGFloat.random(in: 190...360)
        var drift = CGFloat.random(in: -48...48)
        let startY: CGFloat

        switch arenaMap.theme {
        case .neon:
            // Rising neon digital pixel sparks + occasional passing holo-drone light bar
            if Int.random(in: 0..<7) == 0 {
                particle = SKShapeNode(rectOf: CGSize(width: 22, height: 3.5), cornerRadius: 2)
                particle.fillColor = UIColor(hex: "#00F5FF").withAlphaComponent(0.55)
                particle.strokeColor = UIColor(hex: "#FF2A85").withAlphaComponent(0.45)
                particle.lineWidth = 1
                startY = CGFloat.random(in: 220...1050)
                rise = CGFloat.random(in: -20...20)
                drift = Bool.random() ? 380 : -380
            } else {
                particle = SKShapeNode(rectOf: CGSize(width: 4, height: 4))
                particle.fillColor = UIColor(hex: Bool.random() ? "#00F5FF" : "#FF2A85").withAlphaComponent(0.6)
                particle.strokeColor = .clear
                startY = 50
            }
        case .nature:
            // Drifting emerald forest leaves + floating golden sunlit fireflies
            if Int.random(in: 0..<3) == 0 {
                particle = SKShapeNode(ellipseOf: CGSize(width: 9, height: 4.5))
                particle.fillColor = UIColor(hex: Bool.random() ? "#52B788" : "#95D5B2").withAlphaComponent(0.75)
                particle.strokeColor = .clear
                startY = CGFloat.random(in: 520...1180)
                rise = CGFloat.random(in: -240 ... -110)
                drift = CGFloat.random(in: -110...110)
            } else {
                particle = SKShapeNode(circleOfRadius: CGFloat.random(in: 2.0...3.8))
                particle.fillColor = UIColor(hex: Bool.random() ? "#D8F3DC" : "#FFD166").withAlphaComponent(0.7)
                particle.strokeColor = .clear
                startY = CGFloat.random(in: 80...820)
                rise = CGFloat.random(in: -60...90)
                drift = CGFloat.random(in: -70...70)
            }
        case .metro:
            // Rushing skyline headlight streaks + dusk city bokeh
            if Int.random(in: 0..<5) == 0 {
                particle = SKShapeNode(rectOf: CGSize(width: 34, height: 2.5), cornerRadius: 1.5)
                particle.fillColor = UIColor(hex: Bool.random() ? "#FDE047" : "#38BDF8").withAlphaComponent(0.55)
                particle.strokeColor = .clear
                startY = CGFloat.random(in: 140...920)
                rise = 0
                drift = Bool.random() ? 460 : -460
            } else {
                particle = SKShapeNode(circleOfRadius: CGFloat.random(in: 1.8...3.0))
                particle.fillColor = UIColor(hex: Bool.random() ? "#38BDF8" : "#FDE047").withAlphaComponent(0.45)
                particle.strokeColor = .clear
                startY = CGFloat.random(in: 60...880)
                rise = CGFloat.random(in: -40...80)
            }
        case .sahara:
            // Sweeping golden desert sand wisps + warm mirage motes
            if Int.random(in: 0..<4) == 0 {
                particle = SKShapeNode(rectOf: CGSize(width: 38, height: 2.2), cornerRadius: 1.1)
                particle.fillColor = UIColor(hex: "#F4D58D").withAlphaComponent(0.42)
                particle.strokeColor = .clear
                startY = CGFloat.random(in: 80...960)
                rise = CGFloat.random(in: -15...35)
                drift = CGFloat.random(in: 280...480)
            } else {
                particle = SKShapeNode(circleOfRadius: CGFloat.random(in: 1.8...3.2))
                particle.fillColor = UIColor(hex: "#F4D58D").withAlphaComponent(0.58)
                particle.strokeColor = .clear
                startY = CGFloat.random(in: 60...780)
                rise = CGFloat.random(in: -20...45)
                drift = CGFloat.random(in: 140...280)
            }
        case .atlantis:
            // Rising bioluminescent ocean bubbles + occasional drifting translucent jellyfish glow!
            if Int.random(in: 0..<9) == 0 {
                particle = SKShapeNode(circleOfRadius: CGFloat.random(in: 8...13))
                particle.fillColor = UIColor(hex: "#72EFDD").withAlphaComponent(0.16)
                particle.strokeColor = UIColor(hex: "#80FFDB").withAlphaComponent(0.55)
                particle.lineWidth = 1.5
                startY = CGFloat.random(in: 120...760)
                rise = CGFloat.random(in: 120...220)
                drift = CGFloat.random(in: -60...60)
            } else {
                particle = SKShapeNode(circleOfRadius: CGFloat.random(in: 2.5...5.5))
                particle.fillColor = UIColor(hex: "#80FFDB").withAlphaComponent(0.18)
                particle.strokeColor = UIColor(hex: "#80FFDB").withAlphaComponent(0.65)
                particle.lineWidth = 1.2
                startY = 50
                rise = CGFloat.random(in: 220...420)
                drift = CGFloat.random(in: -30...30)
            }
        }

        particle.position = CGPoint(x: CGFloat.random(in: 40...(arenaMap.width - 40)), y: startY)
        // 30% of ambient particles drift on foreground depth layer (in front of fighters!) for lush parallax
        let isForeground = Int.random(in: 0..<3) == 0
        particle.zPosition = isForeground ? 46 : -8
        if isForeground {
            particle.setScale(1.35)
            fxLayer.addChild(particle)
        } else {
            staticMapLayer.addChild(particle)
        }

        let dur = TimeInterval.random(in: 2.2...3.8)
        particle.run(.sequence([
            .group([
                .moveBy(x: drift, y: rise, duration: dur),
                .fadeOut(withDuration: dur),
            ]),
            .removeFromParent(),
        ]))
    }
}

// MARK: - Breakable Barricade Visual Node

private final class BarricadeVisualNode: SKNode {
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

private final class FighterVisualNode: SKNode {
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
