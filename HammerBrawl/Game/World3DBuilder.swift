import CoreGraphics
import SceneKit
import UIKit

/// Coordinate bridge between Hammer Brawl's 60Hz deterministic simulation space (2240×1320 px)
/// and SceneKit's true 3D PBR Metal coordinate space (meters).
enum Arena3DScale {
    static let pxToMeters: Float = 0.02
    static let blockDepth: CGFloat = 2.6
    static let oneWayDepth: CGFloat = 2.0
    static let fighterZ: Float = 0.0

    @inline(__always)
    static func toMeters(_ px: Double) -> Float { Float(px) * pxToMeters }

    @inline(__always)
    static func toCG(_ px: Double) -> CGFloat { CGFloat(px) * CGFloat(pxToMeters) }

    @inline(__always)
    static func point(_ x: Double, _ y: Double, z: Float = 0) -> SCNVector3 {
        SCNVector3(Float(x) * pxToMeters, Float(y) * pxToMeters, z)
    }
}

/// High-Craft SceneKit 3D PBR Material & World Builder.
/// Wraps our Nano Banana 512×512 seamless textures + Sobel normal maps onto real 3D beveled architecture,
/// multi-depth 3D parallax scenery, real-time shadow-casting studio lights, and 3D interactive world toys.
@MainActor
final class World3DBuilder {
    static let shared = World3DBuilder()

    private var normalImageCache: [String: UIImage] = [:]
    private var pbrMaterialCache: [String: SCNMaterial] = [:]

    private init() {}

    // MARK: - PBR Material Synthesis (Nano Banana Albedo + Sobel Tangent Normal Map + Metallic/Roughness)

    func blockMaterial(theme: ArenaTheme, kind: BlockKind, widthMeters: CGFloat, heightMeters: CGFloat) -> SCNMaterial {
        let tileW = max(1, Int((widthMeters / 2.2).rounded()))
        let tileH = max(1, Int((heightMeters / 2.2).rounded()))
        let cacheKey = "\(theme.rawValue)-\(kind.rawValue)-\(tileW)x\(tileH)"
        if let cached = pbrMaterialCache[cacheKey] { return cached }

        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.isDoubleSided = false

        let assetName: String = {
            switch theme {
            case .neon: return "MatNeon"
            case .nature: return "MatNature"
            case .metro: return "MatMetro"
            case .sahara: return (kind == .fortress || kind == .chokeBeam || kind == .chokePillar) ? "MatSaharaOrnate" : "MatSahara"
            case .atlantis: return "MatAtlantis"
            }
        }()

        if let albedoImg = UIImage(named: assetName) {
            mat.diffuse.contents = albedoImg
            mat.diffuse.wrapS = .repeat
            mat.diffuse.wrapT = .repeat
            mat.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(tileW), Float(tileH), 1)

            if let norm = sobelNormalMap(named: assetName, source: albedoImg) {
                mat.normal.contents = norm
                mat.normal.wrapS = .repeat
                mat.normal.wrapT = .repeat
                mat.normal.contentsTransform = SCNMatrix4MakeScale(Float(tileW), Float(tileH), 1)
                mat.normal.intensity = 1.35
            }
        } else {
            mat.diffuse.contents = fallbackColor(theme: theme, kind: kind)
        }

        let isChoke = (kind == .chokeBeam || kind == .chokePillar)
        switch theme {
        case .neon:
            mat.metalness.contents = NSNumber(value: isChoke ? 0.88 : 0.72)
            mat.roughness.contents = NSNumber(value: isChoke ? 0.22 : 0.30)
            mat.emission.contents = UIColor(hex: isChoke ? "#FF2A85" : "#00F5FF").withAlphaComponent(isChoke ? 0.14 : 0.07)
        case .nature:
            mat.metalness.contents = NSNumber(value: 0.06)
            mat.roughness.contents = NSNumber(value: 0.78)
        case .metro:
            mat.metalness.contents = NSNumber(value: isChoke ? 0.76 : 0.58)
            mat.roughness.contents = NSNumber(value: isChoke ? 0.30 : 0.42)
        case .sahara:
            mat.metalness.contents = NSNumber(value: isChoke ? 0.34 : 0.10)
            mat.roughness.contents = NSNumber(value: isChoke ? 0.44 : 0.76)
            if isChoke {
                mat.emission.contents = UIColor(hex: "#FFD166").withAlphaComponent(0.08)
            }
        case .atlantis:
            mat.metalness.contents = NSNumber(value: 0.38)
            mat.roughness.contents = NSNumber(value: 0.28)
            mat.emission.contents = UIColor(hex: "#00F5D4").withAlphaComponent(isChoke ? 0.14 : 0.06)
        }

        pbrMaterialCache[cacheKey] = mat
        return mat
    }

    private func fallbackColor(theme: ArenaTheme, kind: BlockKind) -> UIColor {
        switch theme {
        case .neon: return UIColor(hex: kind == .chokeBeam ? "#311B4F" : "#18233C")
        case .nature: return UIColor(hex: "#3E5634")
        case .metro: return UIColor(hex: "#334155")
        case .sahara: return UIColor(hex: "#B07D4F")
        case .atlantis: return UIColor(hex: "#164E63")
        }
    }

    private func sobelNormalMap(named name: String, source: UIImage) -> UIImage? {
        if let cached = normalImageCache[name] { return cached }
        guard let cg = source.cgImage else { return nil }
        let w = 128
        let h = 128
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        rgba.withUnsafeMutableBytes { ptr in
            if let ctx = CGContext(
                data: ptr.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) {
                ctx.interpolationQuality = .medium
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
        }
        var luma = [Float](repeating: 0.5, count: w * h)
        for i in 0..<(w * h) {
            luma[i] = (0.299 * Float(rgba[i * 4]) + 0.587 * Float(rgba[i * 4 + 1]) + 0.114 * Float(rgba[i * 4 + 2])) / 255.0
        }

        var out = [UInt8](repeating: 255, count: w * h * 4)
        let strength: Float = 3.2
        for y in 0..<h {
            let ym = (y - 1 + h) % h
            let yp = (y + 1) % h
            for x in 0..<w {
                let xm = (x - 1 + w) % w
                let xp = (x + 1) % w
                let tl = luma[ym * w + xm], tc = luma[ym * w + x], tr = luma[ym * w + xp]
                let ml = luma[y * w + xm], mr = luma[y * w + xp]
                let bl = luma[yp * w + xm], bc = luma[yp * w + x], br = luma[yp * w + xp]
                let gx = (tr + 2 * mr + br) - (tl + 2 * ml + bl)
                let gy = (bl + 2 * bc + br) - (tl + 2 * tc + tr)
                var nx = -gx * strength
                var ny = -gy * strength
                var nz: Float = 1.0
                let len = max(0.0001, sqrt(nx * nx + ny * ny + nz * nz))
                nx /= len; ny /= len; nz /= len
                let idx = (y * w + x) * 4
                out[idx] = UInt8(max(0, min(255, Int((nx * 0.5 + 0.5) * 255))))
                out[idx + 1] = UInt8(max(0, min(255, Int((ny * 0.5 + 0.5) * 255))))
                out[idx + 2] = UInt8(max(0, min(255, Int((nz * 0.5 + 0.5) * 255))))
                out[idx + 3] = 255
            }
        }
        let data = Data(out)
        guard let provider = CGDataProvider(data: data as CFData),
              let normCG = CGImage(
                  width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                  space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              )
        else { return nil }
        let img = UIImage(cgImage: normCG)
        normalImageCache[name] = img
        return img
    }

    // MARK: - Complete 3D Static Arena World Builder

    func buildStaticWorld(for map: ArenaMap, into container: SCNNode, scene: SCNScene) {
        container.childNodes.forEach { $0.removeFromParentNode() }

        let w = Arena3DScale.toCG(map.width)
        let h = Arena3DScale.toCG(map.height)
        let accentHex = themeAccentHex(map.theme)
        let secondaryHex = themeSecondaryHex(map.theme)

        // 1. Atmospheric Sky Backdrop & Scene Fog
        scene.background.contents = skyColor(for: map.theme)
        scene.fogStartDistance = 26.0
        scene.fogEndDistance = 72.0
        scene.fogDensityExponent = 1.2
        scene.fogColor = fogColor(for: map.theme)

        if let bgImg = UIImage(named: map.theme.backdropImageName) {
            let skyPlane = SCNPlane(width: w * 1.95, height: h * 1.95)
            let skyMat = SCNMaterial()
            skyMat.lightingModel = .constant
            skyMat.diffuse.contents = bgImg
            skyMat.multiply.contents = UIColor(white: map.theme == .sahara ? 0.90 : 0.80, alpha: 1.0)
            skyPlane.materials = [skyMat]
            let skyNode = SCNNode(geometry: skyPlane)
            skyNode.position = SCNVector3(Float(w * 0.5), Float(h * 0.54), -16.5)
            skyNode.castsShadow = false
            container.addChildNode(skyNode)
        }

        // 2. Studio 3-Point PBR Lighting Rig + Real-Time Shadow Casting
        addStudioLighting(theme: map.theme, w: Float(w), h: Float(h), into: container)

        // 3. Multi-Depth 3D Parallax Architecture (Towers, Arches, Trees, Coral Spires in Z = -9m..-3.5m)
        add3DBackgroundScenery(theme: map.theme, w: Float(w), h: Float(h), into: container)

        // 4. Real 3D Extruded Beveled Solid Blocks + Top Cornice Slabs + Glowing Trim Rails
        let trimMat = SCNMaterial()
        trimMat.lightingModel = .physicallyBased
        trimMat.diffuse.contents = UIColor(hex: accentHex)
        trimMat.metalness.contents = 0.85
        trimMat.roughness.contents = 0.22
        trimMat.emission.contents = UIColor(hex: accentHex).withAlphaComponent(map.theme == .neon || map.theme == .atlantis ? 0.65 : 0.18)

        let chokeTrimMat = SCNMaterial()
        chokeTrimMat.lightingModel = .physicallyBased
        chokeTrimMat.diffuse.contents = UIColor(hex: secondaryHex)
        chokeTrimMat.metalness.contents = 0.8
        chokeTrimMat.roughness.contents = 0.25
        chokeTrimMat.emission.contents = UIColor(hex: secondaryHex).withAlphaComponent(0.50)

        for block in map.solids {
            let bw = Arena3DScale.toCG(block.rect.w)
            let bh = Arena3DScale.toCG(block.rect.h)
            let depth: CGFloat = block.kind == .border ? 3.2 : (block.kind == .floor ? 3.6 : Arena3DScale.blockDepth)

            let box = SCNBox(width: bw, height: bh, length: depth, chamferRadius: min(0.08, min(bw, bh) * 0.18))
            box.materials = [blockMaterial(theme: map.theme, kind: block.kind, widthMeters: bw, heightMeters: bh)]
            let node = SCNNode(geometry: box)
            node.position = Arena3DScale.point(block.rect.midX, block.rect.midY, z: 0)
            node.castsShadow = block.kind != .border
            container.addChildNode(node)

            // Extruded 3D metallic/stone top ledge & glowing front edge strip for crisp 3D depth readability!
            if block.kind != .border && block.rect.w > 70 {
                let cap = SCNBox(width: bw + 0.08, height: 0.10, length: depth + 0.16, chamferRadius: 0.03)
                cap.materials = [block.kind == .chokeBeam ? chokeTrimMat : trimMat]
                let capNode = SCNNode(geometry: cap)
                capNode.position = SCNVector3(0, Float(bh * 0.5) - 0.02, 0.04)
                node.addChildNode(capNode)

                // Recessed 3D architectural support struts extending into the background on mid-air platforms
                if block.kind != .floor && block.rect.w >= 140 {
                    let pillarMat = blockMaterial(theme: map.theme, kind: .chokePillar, widthMeters: 0.6, heightMeters: 2.0)
                    for side in [-0.36, 0.36] as [CGFloat] {
                        let strut = SCNBox(width: 0.32, height: bh * 1.15, length: 0.55, chamferRadius: 0.04)
                        strut.materials = [pillarMat]
                        let sNode = SCNNode(geometry: strut)
                        sNode.position = SCNVector3(Float(bw * side), -Float(bh * 0.25), -Float(depth * 0.52))
                        node.addChildNode(sNode)
                    }
                }
            }
        }

        // 5. Real 3D One-Way Bridges (Bespoke per world!)
        for plat in map.oneWayPlatforms {
            let pw = Arena3DScale.toCG(plat.rect.w)
            let ph = max(0.18, Arena3DScale.toCG(plat.rect.h))
            let bridge = build3DOneWayBridge(theme: map.theme, width: pw, height: ph)
            bridge.position = Arena3DScale.point(plat.rect.midX, plat.rect.midY, z: 0)
            container.addChildNode(bridge)
        }

        // 6. Real 3D Jump Pads (Glowing 3D Launch Pedestals with Pulsing Energy Rings!)
        for pad in map.jumpPads {
            let padNode = build3DJumpPad(theme: map.theme, width: Arena3DScale.toCG(pad.rect.w))
            padNode.position = Arena3DScale.point(pad.rect.midX, pad.rect.midY, z: 0)
            container.addChildNode(padNode)
        }
    }

    private func addStudioLighting(theme: ArenaTheme, w: Float, h: Float, into container: SCNNode) {
        // Key Directional Light (casts crisp real-time 3D shadows across platforms & fighters!)
        let keyLight = SCNLight()
        keyLight.type = .directional
        keyLight.castsShadow = true
        keyLight.shadowMode = .deferred
        keyLight.shadowSampleCount = 8
        keyLight.shadowRadius = 4.5
        keyLight.shadowColor = UIColor.black.withAlphaComponent(0.45)
        keyLight.orthographicScale = 24
        keyLight.zNear = 1
        keyLight.zFar = 65
        switch theme {
        case .neon:
            keyLight.color = UIColor(hex: "#D8F6FF")
            keyLight.intensity = 1050
        case .nature:
            keyLight.color = UIColor(hex: "#FFF8DC")
            keyLight.intensity = 1280
        case .metro:
            keyLight.color = UIColor(hex: "#FFE4B5")
            keyLight.intensity = 1150
        case .sahara:
            keyLight.color = UIColor(hex: "#FFE6A7")
            keyLight.intensity = 1420
        case .atlantis:
            keyLight.color = UIColor(hex: "#A5F3FC")
            keyLight.intensity = 1080
        }
        let keyNode = SCNNode()
        keyNode.light = keyLight
        keyNode.position = SCNVector3(w * 0.5, h * 1.15, 18)
        keyNode.eulerAngles = SCNVector3(-0.48, 0.28, 0)
        container.addChildNode(keyNode)

        // Contrasting Rim Light (makes 3D Arabian armor, gold trims & silhouettes POP in 3D!)
        let rimLight = SCNLight()
        rimLight.type = .directional
        rimLight.intensity = 620
        rimLight.color = UIColor(hex: themeAccentHex(theme))
        let rimNode = SCNNode()
        rimNode.light = rimLight
        rimNode.position = SCNVector3(w * 0.5, h * 0.9, -12)
        rimNode.eulerAngles = SCNVector3(-0.35, .pi - 0.3, 0)
        container.addChildNode(rimNode)

        // Soft Ambient Fill
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = theme == .sahara || theme == .nature ? 460 : 340
        ambient.color = skyColor(for: theme)
        let ambNode = SCNNode()
        ambNode.light = ambient
        container.addChildNode(ambNode)

        // 3 Dramatic Choke-Point Accent Point Lights
        let lightXs: [Float] = [w * 0.22, w * 0.50, w * 0.78]
        for (idx, lx) in lightXs.enumerated() {
            let omni = SCNLight()
            omni.type = .omni
            omni.intensity = 420
            omni.attenuationStartDistance = 2.5
            omni.attenuationEndDistance = 16.0
            omni.color = UIColor(hex: idx == 1 ? themeSecondaryHex(theme) : themeAccentHex(theme))
            let oNode = SCNNode()
            oNode.light = omni
            oNode.position = SCNVector3(lx, h * (idx == 1 ? 0.56 : 0.32), 2.8)
            container.addChildNode(oNode)
        }
    }

    private func add3DBackgroundScenery(theme: ArenaTheme, w: Float, h: Float, into container: SCNNode) {
        let scenery = SCNNode()
        container.addChildNode(scenery)

        switch theme {
        case .neon:
            // Towering 3D Cyberpunk Glass Monoliths with Glowing Neon Bands
            let towerMat = SCNMaterial()
            towerMat.lightingModel = .physicallyBased
            towerMat.diffuse.contents = UIColor(hex: "#0F172A")
            towerMat.metalness.contents = 0.85
            towerMat.roughness.contents = 0.22

            let stripCyan = emissiveMat("#00F5FF", intensity: 0.95)
            let stripPink = emissiveMat("#FF2A85", intensity: 0.95)

            for i in 0..<8 {
                let tx = Float(i) * (w / 7.2) + 1.5
                let th = Float(10 + (i % 3) * 5)
                let tw = Float(2.2 + Float(i % 2) * 1.1)
                let tz = Float(-6.2 - Float(i % 3) * 2.4)
                let tower = SCNBox(width: CGFloat(tw), height: CGFloat(th), length: 2.2, chamferRadius: 0.08)
                tower.materials = [towerMat]
                let tn = SCNNode(geometry: tower)
                tn.position = SCNVector3(tx, th * 0.5, tz)
                scenery.addChildNode(tn)

                let band = SCNBox(width: CGFloat(tw + 0.08), height: 0.14, length: 2.28, chamferRadius: 0.02)
                band.materials = [i % 2 == 0 ? stripCyan : stripPink]
                let bn = SCNNode(geometry: band)
                bn.position = SCNVector3(0, th * 0.32, 0)
                tn.addChildNode(bn)
            }

        case .sahara:
            // Sculpted 3D Sandstone Citadel Columns, Golden Obelisks & Desert Arches
            let sandMat = blockMaterial(theme: .sahara, kind: .fortress, widthMeters: 2, heightMeters: 6)
            let goldMat = metallicMat("#FFD166", metalness: 0.92, roughness: 0.20, emission: "#FFB703", emissionAlpha: 0.22)
            for i in 0..<6 {
                let cx = Float(i) * (w / 5.4) + 3.0
                let tz = Float(-5.8 - Float(i % 2) * 2.5)
                let col = SCNCylinder(radius: 0.72, height: 14.0)
                col.materials = [sandMat]
                let cn = SCNNode(geometry: col)
                cn.position = SCNVector3(cx, 7.0, tz)
                scenery.addChildNode(cn)

                let cap = SCNPyramid(width: 1.9, height: 1.5, length: 1.9)
                cap.materials = [goldMat]
                let capNode = SCNNode(geometry: cap)
                capNode.position = SCNVector3(0, 7.0, 0)
                cn.addChildNode(capNode)
            }

        case .nature:
            // Towering 3D Ancient Redwood Trunks & Layered Emerald Canopy Spheres
            let barkMat = SCNMaterial()
            barkMat.lightingModel = .physicallyBased
            barkMat.diffuse.contents = UIColor(hex: "#4A3122")
            barkMat.roughness.contents = 0.90
            let leafMat = SCNMaterial()
            leafMat.lightingModel = .physicallyBased
            leafMat.diffuse.contents = UIColor(hex: "#1B7A4E")
            leafMat.roughness.contents = 0.72

            for i in 0..<7 {
                let tx = Float(i) * (w / 6.2) + 2.2
                let tz = Float(-5.5 - Float(i % 3) * 2.3)
                let trunk = SCNCylinder(radius: 0.62, height: 16.0)
                trunk.materials = [barkMat]
                let tn = SCNNode(geometry: trunk)
                tn.position = SCNVector3(tx, 8.0, tz)
                scenery.addChildNode(tn)

                let crown = SCNSphere(radius: CGFloat(2.4 + Float(i % 2) * 0.7))
                crown.materials = [leafMat]
                let crn = SCNNode(geometry: crown)
                crn.position = SCNVector3(0, 6.8, 0)
                crn.scale = SCNVector3(1.25, 0.72, 1.0)
                tn.addChildNode(crn)
            }

        case .metro:
            // 3D Skyline Skyscrapers with Lit Golden Windows & Steel Bridges
            let steelMat = metallicMat("#1E293B", metalness: 0.78, roughness: 0.30)
            let winMat = emissiveMat("#FDE047", intensity: 0.70)
            for i in 0..<8 {
                let bx = Float(i) * (w / 7.4) + 1.8
                let bh: Float = 11.0 + Float(i % 3) * 4.5
                let tz: Float = -6.4 - Float(i % 2) * 3.0
                let bldg = SCNBox(width: 2.8, height: CGFloat(bh), length: 2.4, chamferRadius: 0.06)
                bldg.materials = [steelMat]
                let bn = SCNNode(geometry: bldg)
                bn.position = SCNVector3(bx, bh * 0.5, tz)
                scenery.addChildNode(bn)

                for row in 0..<3 {
                    let win = SCNBox(width: 2.2, height: 0.22, length: 0.08, chamferRadius: 0.02)
                    win.materials = [winMat]
                    let wn = SCNNode(geometry: win)
                    wn.position = SCNVector3(0, Float(row - 1) * 2.2 + 1.2, 1.22)
                    bn.addChildNode(wn)
                }
            }

        case .atlantis:
            // Glowing 3D Sunken Marble Pillars & Bioluminescent Coral Spires
            let marbleMat = blockMaterial(theme: .atlantis, kind: .fortress, widthMeters: 2, heightMeters: 6)
            let pearlMat = emissiveMat("#72EFDD", intensity: 0.90)
            for i in 0..<7 {
                let ax = Float(i) * (w / 6.3) + 2.4
                let tz = Float(-5.8 - Float(i % 3) * 2.2)
                let spire = SCNCone(topRadius: 0.25, bottomRadius: 0.95, height: 12.0)
                spire.materials = [marbleMat]
                let sn = SCNNode(geometry: spire)
                sn.position = SCNVector3(ax, 6.0, tz)
                scenery.addChildNode(sn)

                let orb = SCNSphere(radius: 0.42)
                orb.materials = [pearlMat]
                let on = SCNNode(geometry: orb)
                on.position = SCNVector3(0, 6.4, 0)
                on.runAction(.repeatForever(.sequence([
                    .moveBy(x: 0, y: 0.45, z: 0, duration: 1.8),
                    .moveBy(x: 0, y: -0.45, z: 0, duration: 1.8),
                ])))
                sn.addChildNode(on)
            }
        }
    }

    private func build3DOneWayBridge(theme: ArenaTheme, width: CGFloat, height: CGFloat) -> SCNNode {
        let holder = SCNNode()
        let deck = SCNBox(width: width, height: height, length: Arena3DScale.oneWayDepth, chamferRadius: 0.04)
        let deckMat = SCNMaterial()
        deckMat.lightingModel = .physicallyBased
        switch theme {
        case .neon:
            deckMat.diffuse.contents = UIColor(hex: "#00F5FF").withAlphaComponent(0.68)
            deckMat.emission.contents = UIColor(hex: "#00F5FF").withAlphaComponent(0.55)
            deckMat.metalness.contents = 0.8
            deckMat.roughness.contents = 0.15
        case .nature:
            deckMat.diffuse.contents = UIColor(hex: "#8B5A2B")
            deckMat.roughness.contents = 0.85
        case .metro:
            deckMat.diffuse.contents = UIColor(hex: "#475569")
            deckMat.metalness.contents = 0.82
            deckMat.roughness.contents = 0.30
        case .sahara:
            deckMat.diffuse.contents = UIColor(hex: "#C89D5C")
            deckMat.roughness.contents = 0.68
        case .atlantis:
            deckMat.diffuse.contents = UIColor(hex: "#0EA5E9").withAlphaComponent(0.80)
            deckMat.emission.contents = UIColor(hex: "#72EFDD").withAlphaComponent(0.32)
            deckMat.roughness.contents = 0.25
        }
        deck.materials = [deckMat]
        let deckNode = SCNNode(geometry: deck)
        holder.addChildNode(deckNode)

        // Glowing 3D end caps so one-way jump-through bridges read unmistakably!
        let endMat = emissiveMat(themeAccentHex(theme), intensity: 0.65)
        for dir in [-0.5, 0.5] as [CGFloat] {
            let cap = SCNBox(width: 0.14, height: height + 0.10, length: Arena3DScale.oneWayDepth + 0.12, chamferRadius: 0.03)
            cap.materials = [endMat]
            let cn = SCNNode(geometry: cap)
            cn.position = SCNVector3(Float(dir * width), 0, 0)
            holder.addChildNode(cn)
        }
        return holder
    }

    private func build3DJumpPad(theme: ArenaTheme, width: CGFloat) -> SCNNode {
        let holder = SCNNode()
        let base = SCNBox(width: width, height: 0.22, length: 1.6, chamferRadius: 0.05)
        base.materials = [metallicMat("#1E293B", metalness: 0.85, roughness: 0.25)]
        holder.addChildNode(SCNNode(geometry: base))

        let glowHex = theme == .sahara ? "#FFD166" : "#00F5D4"
        let pad = SCNBox(width: width * 0.82, height: 0.12, length: 1.25, chamferRadius: 0.04)
        pad.materials = [emissiveMat(glowHex, intensity: 0.95)]
        let pn = SCNNode(geometry: pad)
        pn.position = SCNVector3(0, 0.14, 0)
        holder.addChildNode(pn)

        let ring = SCNTorus(ringRadius: width * 0.34, pipeRadius: 0.045)
        ring.materials = [emissiveMat(glowHex, intensity: 0.85)]
        let rn = SCNNode(geometry: ring)
        rn.position = SCNVector3(0, 0.32, 0)
        rn.runAction(.repeatForever(.sequence([
            .group([.moveBy(x: 0, y: 0.45, z: 0, duration: 0.65), .fadeOut(duration: 0.65)]),
            .group([.move(to: SCNVector3(0, 0.22, 0), duration: 0), .fadeIn(duration: 0.05)]),
        ])))
        holder.addChildNode(rn)
        return holder
    }

    // MARK: - 3D Dynamic Objects (Elevators, Barricades, World Toys, Elemental Pickups, Crown)

    func makeMovingPlatformNode(size: CGSize, theme: ArenaTheme) -> SCNNode {
        let holder = SCNNode()
        let bw = Arena3DScale.toCG(Double(size.width))
        let bh = max(0.32, Arena3DScale.toCG(Double(size.height)))

        let body = SCNBox(width: bw, height: bh, length: 2.1, chamferRadius: 0.06)
        body.materials = [metallicMat("#1E293B", metalness: 0.82, roughness: 0.24)]
        holder.addChildNode(SCNNode(geometry: body))

        let trim = SCNBox(width: bw + 0.06, height: 0.10, length: 2.2, chamferRadius: 0.03)
        trim.materials = [emissiveMat(themeAccentHex(theme), intensity: 0.85)]
        let tn = SCNNode(geometry: trim)
        tn.position = SCNVector3(0, Float(bh * 0.45), 0)
        holder.addChildNode(tn)
        return holder
    }

    func makeBarricadeNode(size: CGSize, theme: ArenaTheme) -> SCNNode {
        let holder = SCNNode()
        let bw = Arena3DScale.toCG(Double(size.width))
        let bh = Arena3DScale.toCG(Double(size.height))
        let box = SCNBox(width: bw, height: bh, length: 1.7, chamferRadius: 0.06)
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = UIColor(hex: theme == .neon ? "#A855F7" : (theme == .atlantis ? "#0EA5E9" : "#9A6238"))
        mat.metalness.contents = theme == .neon ? 0.65 : 0.15
        mat.roughness.contents = theme == .neon ? 0.22 : 0.78
        if theme == .neon || theme == .atlantis {
            mat.emission.contents = UIColor(hex: themeAccentHex(theme)).withAlphaComponent(0.28)
        }
        box.materials = [mat]
        let core = SCNNode(geometry: box)
        core.name = "barricadeCore"
        holder.addChildNode(core)

        // Metallic reinforcement straps
        let strapMat = metallicMat("#FFD166", metalness: 0.90, roughness: 0.22)
        for frac in [-0.28, 0.28] as [CGFloat] {
            let strap = SCNBox(width: bw + 0.08, height: 0.10, length: 1.78, chamferRadius: 0.02)
            strap.materials = [strapMat]
            let sn = SCNNode(geometry: strap)
            sn.position = SCNVector3(0, Float(bh * frac), 0)
            holder.addChildNode(sn)
        }
        return holder
    }

    func makeWorldToyNode(toy: WorldToyState) -> SCNNode {
        let holder = SCNNode()
        let w = Arena3DScale.toCG(toy.w)
        let h = Arena3DScale.toCG(toy.h)

        switch toy.kind {
        case .neonPortalA, .neonPortalB:
            let color = toy.kind == .neonPortalA ? "#00F5FF" : "#FF2A85"
            let outer = SCNTorus(ringRadius: max(0.65, w * 0.48), pipeRadius: 0.10)
            outer.materials = [emissiveMat(color, intensity: 1.0)]
            let on = SCNNode(geometry: outer)
            on.eulerAngles = SCNVector3(Float.pi * 0.5, 0, 0)
            on.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: .pi * 2, duration: 2.2)))
            holder.addChildNode(on)

            let inner = SCNCylinder(radius: max(0.50, w * 0.38), height: 0.08)
            let im = SCNMaterial()
            im.lightingModel = .constant
            im.diffuse.contents = UIColor(hex: color).withAlphaComponent(0.45)
            inner.materials = [im]
            let inn = SCNNode(geometry: inner)
            inn.eulerAngles = SCNVector3(Float.pi * 0.5, 0, 0)
            holder.addChildNode(inn)

        case .saharaCrumbleBridge:
            let slabs = 4
            let slabW = (w - 0.18) / CGFloat(slabs)
            let mat = blockMaterial(theme: .sahara, kind: .stone, widthMeters: slabW, heightMeters: h)
            for idx in 0..<slabs {
                let s = SCNBox(width: slabW - 0.04, height: max(0.28, h), length: 1.85, chamferRadius: 0.05)
                s.materials = [mat]
                let sn = SCNNode(geometry: s)
                let offset = -Float(w * 0.5) + Float(slabW) * (Float(idx) + 0.5)
                sn.position = SCNVector3(offset, 0, 0)
                holder.addChildNode(sn)
            }

        case .canopyBounceMushroom:
            let stem = SCNCylinder(radius: max(0.26, w * 0.22), height: max(0.55, h * 0.65))
            stem.materials = [matteMat("#FDE68A")]
            let stn = SCNNode(geometry: stem)
            stn.position = SCNVector3(0, -Float(h * 0.18), 0)
            holder.addChildNode(stn)

            let cap = SCNSphere(radius: max(0.58, w * 0.50))
            cap.materials = [metallicMat("#EF4444", metalness: 0.12, roughness: 0.35, emission: "#FF595E", emissionAlpha: 0.18)]
            let cn = SCNNode(geometry: cap)
            cn.scale = SCNVector3(1.15, 0.56, 1.0)
            cn.position = SCNVector3(0, Float(h * 0.22), 0)
            holder.addChildNode(cn)

            let spotMat = emissiveMat("#FFF8DC", intensity: 0.6)
            for sx in [-0.28, 0.0, 0.28] as [Float] {
                let sp = SCNSphere(radius: 0.10)
                sp.materials = [spotMat]
                let spn = SCNNode(geometry: sp)
                spn.position = SCNVector3(sx, 0.26, 0.35)
                cn.addChildNode(spn)
            }

        case .atlantisHydroCurrent:
            let col = SCNBox(width: w, height: h, length: 1.2, chamferRadius: 0.12)
            let cm = SCNMaterial()
            cm.lightingModel = .constant
            cm.diffuse.contents = UIColor(hex: "#00F5D4").withAlphaComponent(0.26)
            col.materials = [cm]
            holder.addChildNode(SCNNode(geometry: col))

            let nozzle = SCNCylinder(radius: 0.42, height: 0.32)
            nozzle.materials = [metallicMat("#0EA5E9", metalness: 0.6, roughness: 0.25, emission: "#72EFDD", emissionAlpha: 0.45)]
            let nn = SCNNode(geometry: nozzle)
            nn.position = SCNVector3(0, -Float(h * 0.48), 0)
            holder.addChildNode(nn)

        case .metroRailSwitch:
            let ped = SCNBox(width: max(0.65, w * 0.72), height: max(0.65, h * 0.78), length: 0.85, chamferRadius: 0.06)
            ped.materials = [metallicMat("#334155", metalness: 0.85, roughness: 0.28)]
            holder.addChildNode(SCNNode(geometry: ped))

            let orb = SCNSphere(radius: 0.28)
            orb.materials = [emissiveMat("#FDE047", intensity: 1.0)]
            let on = SCNNode(geometry: orb)
            on.position = SCNVector3(0, 0.48, 0)
            on.name = "switchBulb"
            holder.addChildNode(on)
        }
        return holder
    }

    func makePickupNode(kind: PickupKind) -> SCNNode {
        let holder = SCNNode()
        let colorHex: String
        if let gw = kind.goldWeapon {
            colorHex = gw.primaryHex
            let weaponMesh = Fighter3DNode.makeElementalWeaponNode(weapon: gw)
            weaponMesh.scale = SCNVector3(1.18, 1.18, 1.18)
            holder.addChildNode(weaponMesh)
        } else {
            colorHex = kind == .magmaHammer ? "#FF595E" : "#38BDF8"
            let gem = SCNSphere(radius: 0.36)
            gem.materials = [emissiveMat(colorHex, intensity: 0.95)]
            holder.addChildNode(SCNNode(geometry: gem))
        }

        let halo = SCNTorus(ringRadius: 0.68, pipeRadius: 0.05)
        halo.materials = [emissiveMat(colorHex, intensity: 0.9)]
        let hn = SCNNode(geometry: halo)
        hn.runAction(.repeatForever(.rotateBy(x: .pi, y: .pi * 2, z: 0, duration: 2.0)))
        holder.addChildNode(hn)

        holder.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 2.6)))
        return holder
    }

    func makeCrownNode() -> SCNNode {
        let holder = SCNNode()
        let gold = metallicMat("#FFD166", metalness: 0.95, roughness: 0.14, emission: "#FFB703", emissionAlpha: 0.35)
        let band = SCNTorus(ringRadius: 0.42, pipeRadius: 0.10)
        band.materials = [gold]
        holder.addChildNode(SCNNode(geometry: band))
        for i in 0..<5 {
            let ang = Float(i) * (.pi * 2 / 5)
            let spike = SCNCone(topRadius: 0.02, bottomRadius: 0.12, height: 0.38)
            spike.materials = [gold]
            let sn = SCNNode(geometry: spike)
            sn.position = SCNVector3(cos(ang) * 0.38, 0.20, sin(ang) * 0.38)
            holder.addChildNode(sn)
        }
        holder.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 2.4)))
        return holder
    }

    // MARK: - Material Helpers

    func metallicMat(_ hex: String, metalness: Float = 0.85, roughness: Float = 0.22, emission: String? = nil, emissionAlpha: CGFloat = 0.0) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: hex)
        m.metalness.contents = NSNumber(value: metalness)
        m.roughness.contents = NSNumber(value: roughness)
        if let em = emission, emissionAlpha > 0 {
            m.emission.contents = UIColor(hex: em).withAlphaComponent(emissionAlpha)
        }
        return m
    }

    func matteMat(_ hex: String) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: hex)
        m.metalness.contents = 0.04
        m.roughness.contents = 0.82
        return m
    }

    func emissiveMat(_ hex: String, intensity: CGFloat = 0.9) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: hex)
        m.emission.contents = UIColor(hex: hex).withAlphaComponent(intensity)
        m.metalness.contents = 0.5
        m.roughness.contents = 0.18
        return m
    }

    func themeAccentHex(_ theme: ArenaTheme) -> String {
        switch theme {
        case .neon: return "#00F5FF"
        case .nature: return "#52B788"
        case .metro: return "#38BDF8"
        case .sahara: return "#FFD166"
        case .atlantis: return "#72EFDD"
        }
    }

    func themeSecondaryHex(_ theme: ArenaTheme) -> String {
        switch theme {
        case .neon: return "#FF2A85"
        case .nature: return "#FFD166"
        case .metro: return "#FDE047"
        case .sahara: return "#E63946"
        case .atlantis: return "#38BDF8"
        }
    }

    private func skyColor(for theme: ArenaTheme) -> UIColor {
        switch theme {
        case .neon: return UIColor(hex: "#080D1C")
        case .nature: return UIColor(hex: "#0F291E")
        case .metro: return UIColor(hex: "#0F172A")
        case .sahara: return UIColor(hex: "#3B1F11")
        case .atlantis: return UIColor(hex: "#06253A")
        }
    }

    private func fogColor(for theme: ArenaTheme) -> UIColor {
        switch theme {
        case .neon: return UIColor(hex: "#0B1124")
        case .nature: return UIColor(hex: "#163829")
        case .metro: return UIColor(hex: "#151E32")
        case .sahara: return UIColor(hex: "#522E17")
        case .atlantis: return UIColor(hex: "#09364E")
        }
    }
}
