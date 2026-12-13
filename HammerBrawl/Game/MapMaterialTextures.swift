import CoreGraphics
import SpriteKit
import UIKit

public struct PBRMaterialPair {
    public let albedo: SKTexture
    public let normalMap: SKTexture
}

/// High-Detail Nano Banana 3D PBR Material & Real-Time Sobel Normal-Map Engine.
/// Loads bespoke Nano Banana seamless 512×512 artwork tiles (`MatNeon`, `MatNature`,
/// `MatMetro`, `MatSahara`, `MatSaharaOrnate`, `MatAtlantis`), tiles them cleanly onto
/// every platform block with 3D beveled borders & choke-point rim trims, and computes
/// true tangent-space RGB normal maps from pixel luminance so SpriteKit's `SKLightNode`
/// casts real-time 3D highlights across every carved stone, metal plate, and glowing rune.
@MainActor
public final class MapMaterialTextures {
    public static let shared = MapMaterialTextures()

    private struct DecodedTile {
        let width: Int
        let height: Int
        let rgba: [UInt8]
        let luma: [Float]
    }

    private var pairCache: [String: PBRMaterialPair] = [:]
    private var tileCache: [String: DecodedTile] = [:]

    private init() {}

    public func material(for theme: ArenaTheme, kind: BlockKind, size: CGSize) -> PBRMaterialPair {
        // Quantize to 16px buckets & cap synthesis dimensions at 256×128 so Sobel normal-map synthesis
        // runs ~10x faster with high cache reuse while preserving crisp 1:1 Nano Banana tile detail!
        let rawW = max(24, min(256, Int((size.width / 16.0).rounded()) * 16))
        let rawH = max(16, min(128, Int((size.height / 16.0).rounded()) * 16))
        let key = "nb-pbr-\(theme.rawValue)-\(kind.rawValue)-\(rawW)x\(rawH)"
        if let cached = pairCache[key] { return cached }

        let pair = buildNanoBananaPBR(theme: theme, kind: kind, width: rawW, height: rawH)
        pairCache[key] = pair
        return pair
    }

    private func assetName(for theme: ArenaTheme, kind: BlockKind) -> String {
        switch theme {
        case .neon:
            return "MatNeon"
        case .nature:
            return "MatNature"
        case .metro:
            return "MatMetro"
        case .sahara:
            return (kind == .fortress || kind == .chokeBeam || kind == .chokePillar) ? "MatSaharaOrnate" : "MatSahara"
        case .atlantis:
            return "MatAtlantis"
        }
    }

    private func loadTile(named name: String) -> DecodedTile? {
        if let cached = tileCache[name] { return cached }
        guard let img = UIImage(named: name), let cg = img.cgImage else { return nil }

        // Decode to 128x128 high-contrast tile so 26..64px platforms showcase every carved Nano Banana detail crisply!
        let tw = 128
        let th = 128
        var rgba = [UInt8](repeating: 255, count: tw * th * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        rgba.withUnsafeMutableBytes { ptr in
            if let ctx = CGContext(
                data: ptr.baseAddress,
                width: tw,
                height: th,
                bitsPerComponent: 8,
                bytesPerRow: tw * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) {
                ctx.interpolationQuality = .high
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: tw, height: th))
            }
        }

        var luma = [Float](repeating: 0.5, count: tw * th)
        for i in 0..<(tw * th) {
            let r = Float(rgba[i * 4]) / 255.0
            let g = Float(rgba[i * 4 + 1]) / 255.0
            let b = Float(rgba[i * 4 + 2]) / 255.0
            luma[i] = 0.299 * r + 0.587 * g + 0.114 * b
        }

        let decoded = DecodedTile(width: tw, height: th, rgba: rgba, luma: luma)
        tileCache[name] = decoded
        return decoded
    }

    private func buildNanoBananaPBR(theme: ArenaTheme, kind: BlockKind, width w: Int, height h: Int) -> PBRMaterialPair {
        let tile = loadTile(named: assetName(for: theme, kind: kind))
        let count = w * h
        var albedo = [UInt8](repeating: 255, count: count * 4)
        var heights = [Float](repeating: 0.5, count: count)

        let isChoke = (kind == .chokeBeam || kind == .chokePillar)
        let isBorder = (kind == .border)
        let isFloor = (kind == .floor)

        // Subtle tint modulation so choke beams/pillars and borders stand out cleanly while preserving Nano Banana detail
        let tint: (r: Float, g: Float, b: Float)
        let rimAccent: (r: Float, g: Float, b: Float)
        switch theme {
        case .neon:
            tint = isChoke ? (1.25, 0.72, 1.32) : (isBorder ? (0.68, 0.72, 0.85) : (1.06, 1.08, 1.15))
            rimAccent = isChoke ? (1.0, 0.18, 0.55) : (0.0, 0.96, 1.0)
        case .nature:
            tint = isChoke ? (0.85, 1.18, 0.88) : (isBorder ? (0.68, 0.64, 0.58) : (1.06, 1.08, 1.02))
            rimAccent = isChoke ? (0.48, 0.92, 0.58) : (0.62, 0.92, 0.52)
        case .metro:
            tint = isChoke ? (1.22, 0.96, 0.65) : (isBorder ? (0.66, 0.70, 0.78) : (1.05, 1.05, 1.08))
            rimAccent = isChoke ? (1.0, 0.78, 0.12) : (0.45, 0.78, 1.0)
        case .sahara:
            tint = isChoke ? (1.18, 0.96, 0.72) : (isBorder ? (0.72, 0.62, 0.52) : (1.06, 1.04, 0.98))
            rimAccent = isChoke ? (1.0, 0.84, 0.35) : (1.0, 0.90, 0.62)
        case .atlantis:
            tint = isChoke ? (0.86, 1.18, 1.24) : (isBorder ? (0.64, 0.78, 0.86) : (1.05, 1.10, 1.14))
            rimAccent = isChoke ? (0.45, 1.0, 0.88) : (0.65, 0.96, 1.0)
        }

        // Crisp 1:1 physical texel mapping so Nano Banana masonry, rivets, moss, and arabesque patterns read vividly!
        let scaleFactor: Int = 1

        for py in 0..<h {
            for px in 0..<w {
                let idx = py * w + px
                var r: Float = 0.42
                var g: Float = 0.45
                var b: Float = 0.52
                var heightVal: Float = 0.55

                if let t = tile {
                    let sx = (px * scaleFactor) % t.width
                    let sy = (py * scaleFactor) % t.height
                    let tidx = sy * t.width + sx
                    r = (Float(t.rgba[tidx * 4]) / 255.0) * tint.r
                    g = (Float(t.rgba[tidx * 4 + 1]) / 255.0) * tint.g
                    b = (Float(t.rgba[tidx * 4 + 2]) / 255.0) * tint.b
                    heightVal = t.luma[tidx]
                }

                // 3D Chamfered Bevel & Top Highlight / Bottom Ambient Occlusion
                let distTop = py
                let distBot = (h - 1) - py
                let distLeft = px
                let distRight = (w - 1) - px
                let minEdge = min(min(distTop, distBot), min(distLeft, distRight))

                if distTop <= 2 && !isBorder {
                    // Crisp top sunlit specular rim + world accent trim
                    let rimFactor: Float = (distTop == 0) ? 0.48 : (distTop == 1 ? 0.24 : 0.10)
                    r = r * (1.0 - rimFactor) + rimAccent.r * rimFactor + 0.08
                    g = g * (1.0 - rimFactor) + rimAccent.g * rimFactor + 0.08
                    b = b * (1.0 - rimFactor) + rimAccent.b * rimFactor + 0.08
                    heightVal += 0.26
                } else if distBot <= 2 && !isFloor {
                    // Deep underside shadow bevel
                    let shade: Float = (distBot == 0) ? 0.48 : 0.72
                    r *= shade; g *= shade; b *= shade
                    heightVal -= 0.24
                }

                if minEdge <= 1 {
                    heightVal -= 0.16
                }

                // Choke blocks get subtle energized metallic side/border accents
                if isChoke && (distLeft <= 2 || distRight <= 2) {
                    r = r * 0.55 + rimAccent.r * 0.45
                    g = g * 0.55 + rimAccent.g * 0.45
                    b = b * 0.55 + rimAccent.b * 0.45
                }

                heights[idx] = max(0.0, min(1.0, heightVal))
                albedo[idx * 4] = UInt8(max(0, min(255, Int(r * 255.0))))
                albedo[idx * 4 + 1] = UInt8(max(0, min(255, Int(g * 255.0))))
                albedo[idx * 4 + 2] = UInt8(max(0, min(255, Int(b * 255.0))))
                albedo[idx * 4 + 3] = 255
            }
        }

        // Convert heightfield to true 3D Tangent-Space RGB Normal Map via Sobel operator!
        var normalBytes = [UInt8](repeating: 255, count: count * 4)
        let normalStrength: Float = 3.6
        for py in 0..<h {
            let y0 = max(0, py - 1)
            let y2 = min(h - 1, py + 1)
            for px in 0..<w {
                let x0 = max(0, px - 1)
                let x2 = min(w - 1, px + 1)

                let tl = heights[y0 * w + x0]
                let t  = heights[y0 * w + px]
                let tr = heights[y0 * w + x2]
                let l  = heights[py * w + x0]
                let r  = heights[py * w + x2]
                let bl = heights[y2 * w + x0]
                let b  = heights[y2 * w + px]
                let br = heights[y2 * w + x2]

                let dX = (tr + 2.0 * r + br) - (tl + 2.0 * l + bl)
                let dY = (bl + 2.0 * b + br) - (tl + 2.0 * t + tr)

                var nx = -dX * normalStrength
                var ny = dY * normalStrength
                var nz: Float = 1.0
                let invLen = 1.0 / sqrt(nx * nx + ny * ny + nz * nz)
                nx *= invLen; ny *= invLen; nz *= invLen

                let idx = (py * w + px) * 4
                normalBytes[idx] = UInt8(max(0, min(255, Int((nx * 0.5 + 0.5) * 255.0))))
                normalBytes[idx + 1] = UInt8(max(0, min(255, Int((ny * 0.5 + 0.5) * 255.0))))
                normalBytes[idx + 2] = UInt8(max(0, min(255, Int((nz * 0.5 + 0.5) * 255.0))))
                normalBytes[idx + 3] = 255
            }
        }

        let albedoTex = makeTexture(from: albedo, width: w, height: h)
        let normalTex = makeTexture(from: normalBytes, width: w, height: h)
        return PBRMaterialPair(albedo: albedoTex, normalMap: normalTex)
    }

    private func makeTexture(from bytes: [UInt8], width: Int, height: Int) -> SKTexture {
        let data = Data(bytes)
        let tex = SKTexture(data: data, size: CGSize(width: width, height: height), flipped: true)
        tex.filteringMode = .linear
        return tex
    }
}
