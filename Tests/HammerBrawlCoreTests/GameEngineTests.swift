import Foundation
import XCTest
@testable import HammerBrawlCore

final class GameEngineTests: XCTestCase {
    func testMaxNinePlayersEnforced() {
        let engine = GameEngine()
        for i in 1...9 {
            let res = engine.addPlayer(id: "p\(i)", name: "Player \(i)")
            XCTAssertNoThrow(try res.get(), "Player \(i) should join cleanly")
        }

        let tenth = engine.addPlayer(id: "p10", name: "Player 10")
        XCTAssertEqual(tenth, .failure(.roomFull), "10th player must be rejected when 9/9 slots are full")
        XCTAssertEqual(engine.currentFighters.count, 9)
    }

    func testAllFiveMassiveMapsHaveSixTiersChokePointsAndTenCleanSpawns() {
        XCTAssertEqual(ArenaMapId.allCases.count, 5, "Must have exactly 5 distinct maps")
        let uniqueThemes = Set(ArenaMapId.allCases.map { $0.map.theme })
        XCTAssertEqual(uniqueThemes.count, 5, "Every map must have its own unique theme")
        for mapId in ArenaMapId.allCases {
            let map = mapId.map
            XCTAssertEqual(map.width, 2240)
            XCTAssertEqual(map.height, 1320)
            XCTAssertGreaterThanOrEqual(map.chokeZones.count, 3)
            XCTAssertGreaterThanOrEqual(map.jumpPads.count, 6)
            XCTAssertEqual(map.spawns.count, 10, "\(map.name) must have 10 spawn points for 10-player brawls")
            XCTAssertGreaterThanOrEqual(map.barricades.count, 4, "\(map.name) should have smashable choke barricades")

            for spawn in map.spawns {
                let spawnBox = Rect2D(
                    x: spawn.x - GameConstants.playerWidth * 0.5,
                    y: spawn.y - GameConstants.playerHeight * 0.5,
                    w: GameConstants.playerWidth,
                    h: GameConstants.playerHeight
                )
                for solid in map.solids {
                    XCTAssertFalse(spawnBox.intersects(solid.rect), "\(map.name) spawn (\(spawn.x),\(spawn.y)) overlaps solid")
                }
                for bar in map.barricades {
                    XCTAssertFalse(spawnBox.intersects(bar.rect), "\(map.name) spawn (\(spawn.x),\(spawn.y)) overlaps barricade")
                }
            }

            // Every Jump Pad must have clear upward headroom (no solid ceiling blocking launch!)
            for pad in map.jumpPads {
                let launchColumn = Rect2D(
                    x: pad.rect.minX + 6,
                    y: pad.rect.maxY + 4,
                    w: pad.rect.w - 12,
                    h: 220
                )
                for solid in map.solids where solid.kind != .border {
                    XCTAssertFalse(
                        launchColumn.intersects(solid.rect),
                        "\(map.name) jump pad at (\(pad.rect.x),\(pad.rect.y)) is blocked by solid at (\(solid.rect.x),\(solid.rect.y))"
                    )
                }
            }
        }
    }

    func testTenHitsNormalAndFiveHitsLegendaryKillAndLastAliveWins() {
        let engine = GameEngine(map: .canopySanctuary)
        _ = engine.addPlayer(id: "p1", name: "Attacker", isHost: true)
        _ = engine.addPlayer(id: "p2", name: "Defender")
        engine.setSeriesMode(.single)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        XCTAssertEqual(engine.currentFighters.map(\.hp), [10, 10])
        // Every Elemental / Legendary weapon deals 2 damage -> 5 hits to KO!
        for weapon in GoldWeaponKind.allCases {
            XCTAssertEqual(weapon.damage, 2, "\(weapon.displayName) must deal 2 damage (5 hits to KO)")
        }

        var hitsLanded = 0
        for _ in 0..<5000 {
            if engine.phase == .roundOver { break }

            let fighters = engine.currentFighters
            guard let p1 = fighters.first(where: { $0.id == "p1" }),
                  let p2 = fighters.first(where: { $0.id == "p2" }) else { break }

            let dx = p2.x - p1.x
            let dy = p2.y - p1.y
            let dist = hypot(dx, dy)

            var input1 = PlayerInput()
            if dist > 48 {
                input1.moveX = dx > 0 ? 1.0 : -1.0
                if dy > 40 { input1.jumpPressed = true }
            }
            // Tap-and-release swing when in range
            if p1.swingPhase == .charging {
                input1.swingPressed = false
            } else if dist <= GameConstants.hammerReach - 4 && p1.swingCooldown <= 0 && p2.invulnerableTimer <= 0 {
                input1.swingPressed = true
                input1.aimAngle = atan2(dy, dx)
            }

            engine.submitInput(input1, for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()

            let snap = engine.consumeSnapshot()
            for ev in snap.events where ev.kind == .hit || ev.kind == .eliminated {
                hitsLanded += 1
            }
        }

        XCTAssertGreaterThanOrEqual(hitsLanded, 5, "Defender must take at least 5 hits (legendary) to be eliminated")
        XCTAssertLessThanOrEqual(hitsLanded, 10, "Defender takes at most 10 standard hammer hits")
        XCTAssertEqual(engine.phase, .roundOver, "Match must end when only 1 fighter remains alive")
        XCTAssertEqual(engine.winnerId, "p1", "Last character alive must be declared the winner")
        XCTAssertEqual(engine.seriesChampionId, "p1", "Single-round series should crown champion immediately")
    }

    func testChargedHeavySmashBuildsAndReleases() {
        let engine = GameEngine()
        _ = engine.addPlayer(id: "p1", name: "Charger", isHost: true)
        _ = engine.addPlayer(id: "p2", name: "Idle")
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        // Hold swing for 0.45s (27 ticks)
        for _ in 0..<27 {
            engine.submitInput(PlayerInput(swingPressed: true), for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
            _ = engine.consumeSnapshot()
        }

        let chargingFighter = engine.currentFighters.first(where: { $0.id == "p1" })!
        XCTAssertEqual(chargingFighter.swingPhase, .charging)
        XCTAssertGreaterThan(chargingFighter.chargeProgress, 0.55)

        // Release swing -> triggers heavySwing event!
        engine.submitInput(PlayerInput(swingPressed: false), for: "p1")
        engine.step()
        let snap = engine.consumeSnapshot()
        XCTAssertTrue(snap.events.contains(where: { $0.kind == .heavySwing }), "Releasing charged swing should emit heavySwing")
    }

    func testMovingElevatorsAndRandomGoldenWeaponSpawns() {
        let engine = GameEngine(map: .sunkenAtlantis)
        _ = engine.addPlayer(id: "p1", name: "Idle1", isHost: true)
        _ = engine.addPlayer(id: "p2", name: "Idle2")
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        let initialPos = engine.currentMovingPlatforms.map { ($0.x, $0.y) }
        var spawnCoords: [(Double, Double)] = []
        for _ in 0..<(18 * 60) {
            engine.submitInput(PlayerInput(), for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
            let snap = engine.consumeSnapshot()
            for ev in snap.events where ev.kind == .pickupSpawn {
                spawnCoords.append((ev.x, ev.y))
            }
        }
        let laterPos = engine.currentMovingPlatforms.map { ($0.x, $0.y) }
        XCTAssertTrue(zip(initialPos, laterPos).contains { $0.0 != $1.0 || $0.1 != $1.1 }, "Moving platforms must move")
        XCTAssertGreaterThanOrEqual(spawnCoords.count, 2, "Multiple random golden weapons should spawn")
        XCTAssertGreaterThanOrEqual(engine.currentPickups.count, 2, "Up to 3 simultaneous pickups can exist on the huge map")
    }

    func testNinePlayerBotBattleReachesSingleWinnerAcrossAllMaps() {
        for mapId in ArenaMapId.allCases {
            let engine = GameEngine(map: mapId.map)
            for _ in 0..<9 {
                _ = engine.addBot()
            }
            XCTAssertEqual(engine.currentFighters.count, 9)
            XCTAssertTrue(engine.startMatch(skipCountdown: true))

            for _ in 0..<(180 * 60) {
                if engine.phase == .roundOver { break }
                engine.step()
                _ = engine.consumeSnapshot()
            }

            let aliveSummary = engine.currentFighters.filter(\.isAlive).map { "\($0.name)(\(Int($0.x)),\(Int($0.y)),hp:\($0.hp))" }.joined(separator: " vs ")
            XCTAssertEqual(engine.phase, .roundOver, "9-bot brawl on \(mapId.map.name) must finish cleanly with a survivor — remaining: \(aliveSummary)")
            XCTAssertLessThanOrEqual(engine.currentFighters.filter(\.isAlive).count, 1)
        }
    }

    func testTeamFriendlyFireBlockedAndCustomTeamNamesAndColors() {
        let engine = GameEngine(map: .canopySanctuary)
        engine.setTeamMode(.threeTeams)
        engine.updateTeamName(teamId: 0, name: "Desert Kings")
        engine.updateTeamColor(teamId: 0, colorHex: "#A855F7")
        engine.updateTeamName(teamId: 1, name: "Storm Hawks")
        engine.updateTeamColor(teamId: 1, colorHex: "#FB923C")

        let p1 = try! engine.addPlayer(id: "p1", name: "Ally1", isHost: true).get()
        let p2 = try! engine.addPlayer(id: "p2", name: "Ally2").get()
        let p3 = try! engine.addPlayer(id: "p3", name: "Enemy").get()
        // Move p2 onto Team 0 alongside p1 (p1 is team 0, p2 starts on team 1 -> cycle twice to team 0; p3 starts on team 2)
        while engine.currentFighters.first(where: { $0.id == p2.id })?.teamId != 0 {
            engine.cycleFighterTeam(fighterId: p2.id)
        }
        XCTAssertEqual(engine.currentFighters.first(where: { $0.id == p1.id })?.teamId, 0)
        XCTAssertEqual(engine.currentFighters.first(where: { $0.id == p2.id })?.teamId, 0)
        XCTAssertNotEqual(engine.currentFighters.first(where: { $0.id == p3.id })?.teamId, 0)

        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        // Walk p1 right up to teammate p2 and swing repeatedly — friendly fire MUST deal 0 damage!
        for _ in 0..<700 {
            let f1 = engine.currentFighters.first(where: { $0.id == "p1" })!
            let f2 = engine.currentFighters.first(where: { $0.id == "p2" })!
            let dx = f2.x - f1.x
            let dy = f2.y - f1.y
            let dist = hypot(dx, dy)
            var inp = PlayerInput()
            if dist > 36 { inp.moveX = dx > 0 ? 1.0 : -1.0 }
            if f1.swingPhase == .charging {
                inp.swingPressed = false
            } else if dist <= GameConstants.hammerReach && f1.swingCooldown <= 0 {
                inp.swingPressed = true
                inp.aimAngle = atan2(dy, dx)
            }
            engine.submitInput(inp, for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.submitInput(PlayerInput(), for: "p3")
            engine.step()
            _ = engine.consumeSnapshot()
        }

        let allyAfter = engine.currentFighters.first(where: { $0.id == "p2" })!
        XCTAssertEqual(allyAfter.hp, GameConstants.maxHP, "Teammate must NEVER take friendly-fire damage")
        XCTAssertEqual(engine.teams[0].name, "Desert Kings")
        XCTAssertEqual(engine.teams[0].colorHex, "#A855F7")
    }

    func testThreeTeamNineBotBattleReachesSingleWinningTeam() {
        let engine = GameEngine(map: .neonCybergrid)
        engine.setTeamMode(.threeTeams)
        engine.updateTeamName(teamId: 0, name: "Red Falcons")
        engine.updateTeamName(teamId: 1, name: "Blue Wolves")
        engine.updateTeamName(teamId: 2, name: "Green Lions")
        for _ in 0..<9 {
            _ = engine.addBot()
        }
        XCTAssertEqual(engine.currentFighters.filter { $0.teamId == 0 }.count, 3)
        XCTAssertEqual(engine.currentFighters.filter { $0.teamId == 1 }.count, 3)
        XCTAssertEqual(engine.currentFighters.filter { $0.teamId == 2 }.count, 3)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        for _ in 0..<(180 * 60) {
            if engine.phase == .roundOver { break }
            engine.step()
            _ = engine.consumeSnapshot()
        }

        XCTAssertEqual(engine.phase, .roundOver, "3v3v3 9-bot team battle must finish cleanly")
        XCTAssertNotNil(engine.winnerTeamId, "Winning team ID must be recorded")
        let remainingTeams = Set(engine.currentFighters.filter(\.isAlive).compactMap(\.teamId))
        XCTAssertLessThanOrEqual(remainingTeams.count, 1)
        XCTAssertTrue(["Red Falcons", "Blue Wolves", "Green Lions", "Draw"].contains(engine.winnerName ?? ""))
    }

    func testBotNavigatesAcrossLevelsToReachPlayerWithoutGettingStuck() {
        // Place human on Tier 6 (slot 8) and bot down on Tier 1/2 (slot 0) — bot must climb all 6 levels via A* NavGraph!
        for mapId in ArenaMapId.allCases {
            let engine = GameEngine(map: mapId.map)
            engine.setRules(CustomRoomRules(hazardsEnabled: false))
            _ = engine.addBot() // slot 0 (lower floor)
            for d in 1...7 {
                _ = engine.addPlayer(id: "d\(d)", name: "D\(d)")
            }
            _ = engine.addPlayer(id: "human", name: "Target", isHost: true) // slot 8 (Tier 6 summit!)
            for d in 1...7 {
                engine.removePlayer(id: "d\(d)")
            }
            XCTAssertTrue(engine.startMatch(skipCountdown: true))

            for _ in 0..<(100 * 60) {
                if engine.phase == .roundOver { break }
                engine.submitInput(PlayerInput(), for: "human")
                engine.step()
                _ = engine.consumeSnapshot()
            }

            let botFinal = engine.currentFighters.first(where: \.isBot)!
            let humanFinal = engine.currentFighters.first(where: { $0.id == "human" })!
            XCTAssertEqual(
                engine.phase,
                .roundOver,
                "Bot on \(mapId.map.name) stuck at (\(Int(botFinal.x)),\(Int(botFinal.y))) vs Tier-6 human (\(Int(humanFinal.x)),\(Int(humanFinal.y))) hp=\(humanFinal.hp)"
            )
            XCTAssertNotEqual(engine.winnerId, "human")
        }
    }

    func testJumpPadLaunchesFighterUpward() {
        let engine = GameEngine(map: .neonCybergrid)
        _ = engine.addPlayer(id: "p1", name: "Jumper", isHost: true)
        _ = engine.addPlayer(id: "p2", name: "Idle")
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        // Slot 0 spawns at (140, 290); walk right onto the one-way grate at x=352, drop to floor y=44, and hit the JumpPad at x=320..384!
        var sawJumpPad = false
        for _ in 0..<420 {
            let p1 = engine.currentFighters.first(where: { $0.id == "p1" })!
            var inp = PlayerInput()
            if p1.x < 342 {
                inp.moveX = 1.0
            } else if p1.x > 362 {
                inp.moveX = -1.0
            } else if p1.y > 120 {
                inp.dropPressed = true
            }
            engine.submitInput(inp, for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
            if engine.consumeSnapshot().events.contains(where: { $0.kind == .jumpPad }) {
                sawJumpPad = true
                break
            }
        }
        XCTAssertTrue(sawJumpPad, "Fighter dropping onto the floor jump pad must launch upward")
    }

    func testNetworkMessageCodableRoundTrip() throws {
        let engine = GameEngine(map: .saharaCitadel)
        _ = engine.addPlayer(id: "host", name: "Host", isHost: true, style: .saudi, hammer: .magma)
        _ = engine.addPlayer(id: "guest", name: "Guest", style: .sudanese, hammer: .rune)
        _ = engine.addBot(preferredStyle: .egyptian)
        _ = engine.addBot(preferredStyle: .moroccan)
        _ = engine.startMatch(skipCountdown: true)
        engine.step()

        let msg = NetworkMessage.snapshot(engine.consumeSnapshot())
        let data = try JSONEncoder().encode(msg)
        let decoded = try JSONDecoder().decode(NetworkMessage.self, from: data)
        XCTAssertEqual(msg, decoded)
    }

    func testAllTwentyTwoArabianCharactersAndBotCycling() {
        let all = FighterStyle.allCases
        XCTAssertEqual(all.count, 22, "Roster must include all 22 Arab League characters")
        XCTAssertEqual(Set(all.map(\.displayName)).count, 22, "Every character must have a unique nation label")
        XCTAssertEqual(Set(all.map(\.defaultBotName)).count, 22, "Every character must have a unique bot name")
        XCTAssertEqual(Set(all.map(\.flag)).count, 22, "Every character must have a unique country flag")

        let engine = GameEngine()
        let bot = try! engine.addBot(preferredStyle: .saudi).get()
        XCTAssertEqual(bot.fighterStyle, .saudi)
        XCTAssertEqual(bot.name, "Fahad")

        // Cycling 22 times should visit every single Arabian character and wrap back to Saudi
        var visited: [FighterStyle] = [.saudi]
        for _ in 0..<22 {
            engine.cycleBotStyle(botId: bot.id)
            if let current = engine.currentFighters.first?.fighterStyle {
                visited.append(current)
            }
        }
        XCTAssertEqual(visited.first, .saudi)
        XCTAssertEqual(visited.last, .saudi)
        XCTAssertEqual(Set(visited).count, 22)

        // Adding 3 more bots and shuffling should produce 4 distinct Arabian characters
        _ = engine.addBot()
        _ = engine.addBot()
        _ = engine.addBot()
        engine.randomizeBotStyles()
        XCTAssertEqual(Set(engine.currentFighters.map(\.fighterStyle)).count, 4)
    }

    func testInviteCodeCodecAndMidMatchDisconnectReconnect() {
        let code = InviteCodeCodec.generate()
        XCTAssertTrue(InviteCodeCodec.isValid(code), "Generated invite code \(code) must be valid")
        let normalized = InviteCodeCodec.normalize(code.lowercased().replacingOccurrences(of: "-", with: ""))
        XCTAssertEqual(normalized, code)
        XCTAssertEqual(InviteCodeCodec.playerGroup(for: code), InviteCodeCodec.playerGroup(for: normalized))
        XCTAssertGreaterThan(InviteCodeCodec.playerGroup(for: code), 0)

        // Mid-match disconnect keeps fighter alive under AI pilot and allows seamless reconnect
        let engine = GameEngine(map: .neonCybergrid)
        _ = engine.addPlayer(id: "p1", name: "Host", isHost: true)
        _ = engine.addPlayer(id: "p2", name: "Guest")
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        XCTAssertTrue(engine.markPlayerDisconnected(id: "p2", graceSeconds: 60.0))
        XCTAssertTrue(engine.currentFighters.first(where: { $0.id == "p2" })?.isDisconnected == true)

        // Advance 2 seconds: grace timer ticks down while fighter stays alive
        for _ in 0..<120 {
            engine.step()
            _ = engine.consumeSnapshot()
        }
        let duringDrop = engine.currentFighters.first(where: { $0.id == "p2" })!
        XCTAssertTrue(duringDrop.isDisconnected)
        XCTAssertLessThan(duringDrop.reconnectGraceRemaining, 59.0)

        // Player reconnects cleanly
        let restored = engine.reconnectPlayer(id: "p2")
        XCTAssertNotNil(restored)
        XCTAssertFalse(restored?.isDisconnected ?? true)
        XCTAssertEqual(restored?.reconnectGraceRemaining, 0)
    }

    func testHoldingJumpDoesNotBurnDoubleJump() {
        let engine = GameEngine(map: .neonCybergrid)
        _ = engine.addPlayer(id: "p1", name: "Jumper", isHost: true)
        _ = engine.addPlayer(id: "p2", name: "Idle")
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        // Land cleanly on Tier 2 floor first
        for _ in 0..<40 {
            engine.submitInput(PlayerInput(), for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
        }
        XCTAssertTrue(engine.currentFighters.first(where: { $0.id == "p1" })!.isGrounded)

        // Hold Jump continuously for 10 ticks: should ground-jump ONCE and keep airJumpsRemaining == 1!
        var holdJump = PlayerInput(jumpPressed: true)
        for seq in UInt32(1)...10 {
            holdJump.sequence = seq
            engine.submitInput(holdJump, for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
        }
        let midAir = engine.currentFighters.first(where: { $0.id == "p1" })!
        XCTAssertFalse(midAir.isGrounded)
        XCTAssertEqual(midAir.airJumpsRemaining, 1, "Holding Jump across multiple ticks must NOT consume double-jump (CORE-01)")

        // Release Jump for 1 tick, then press again -> MUST execute double-jump and consume airJumpsRemaining to 0!
        engine.submitInput(PlayerInput(jumpPressed: false, sequence: 11), for: "p1")
        engine.step()
        engine.submitInput(PlayerInput(jumpPressed: true, sequence: 12), for: "p1")
        engine.step()
        let afterDouble = engine.currentFighters.first(where: { $0.id == "p1" })!
        XCTAssertEqual(afterDouble.airJumpsRemaining, 0, "Releasing and pressing Jump again mid-air must perform double-jump")
    }

    func testMovingPlatformsNeverOverlapSolidBlocksAcrossAllMaps() {
        for mapId in ArenaMapId.allCases {
            let map = mapId.map
            for def in map.movingPlatforms {
                for step in 0...40 {
                    let t = Double(step) / 40.0
                    let x = def.startX + (def.endX - def.startX) * t
                    let y = def.startY + (def.endY - def.startY) * t
                    let rect = Rect2D(x: x, y: y, w: def.w, h: def.h)
                    for solid in map.solids {
                        XCTAssertFalse(
                            rect.intersects(solid.rect),
                            "Moving platform \(def.id) on \(map.name) intersects solid \(solid.kind) at t=\(t) (\(rect) vs \(solid.rect))"
                        )
                    }
                }
            }
        }
    }

    func testDropThroughBlockedAtSolidSeamAndNonFiniteAimSafe() {
        let engine = GameEngine(map: .neonCybergrid)
        _ = engine.addPlayer(id: "p1", name: "Walker", isHost: true)
        _ = engine.addPlayer(id: "p2", name: "Idle")
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        // Land on Tier 2 solid (x: 28..300) and walk toward the flush seam at x=300 (OneWay starts at 300)
        for _ in 0..<80 {
            let p1 = engine.currentFighters.first(where: { $0.id == "p1" })!
            let move = p1.x < 292 ? 1.0 : 0.0
            engine.submitInput(PlayerInput(moveX: move), for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
        }
        let beforeDrop = engine.currentFighters.first(where: { $0.id == "p1" })!
        engine.submitInput(PlayerInput(dropPressed: true, swingPressed: true, aimAngle: .infinity), for: "p1")
        engine.step()
        let afterDrop = engine.currentFighters.first(where: { $0.id == "p1" })!
        XCTAssertLessThan(abs(afterDrop.x - beforeDrop.x), 20.0, "Pressing drop at a Solid/One-Way seam must never teleport fighter horizontally (CORE-04)")

        // Non-finite and huge aimAngle must not infinite-loop normalizeAngle (CORE-13)
        engine.submitInput(PlayerInput(swingPressed: false, aimAngle: 1e20), for: "p1")
        for _ in 0..<10 {
            engine.step()
        }
    }

    func testTwoPlayerRemoveAndDisconnectGraceExpiry() {
        // CORE-10: Removing a player from a 2-player live match ends the round cleanly
        let e1 = GameEngine(map: .neonCybergrid)
        _ = e1.addPlayer(id: "p1", name: "Host", isHost: true)
        _ = e1.addPlayer(id: "p2", name: "Guest")
        XCTAssertTrue(e1.startMatch(skipCountdown: true))
        e1.removePlayer(id: "p2")
        XCTAssertEqual(e1.phase, .roundOver, "Removing opponent in 2P match must finish the round cleanly")
        XCTAssertEqual(e1.winnerId, "p1")

        // CORE-06: Disconnected player grace expiry converts fighter cleanly to AI pilot instead of freezing at 0s
        let e2 = GameEngine(map: .neonCybergrid)
        _ = e2.addPlayer(id: "p1", name: "Host", isHost: true)
        _ = e2.addPlayer(id: "p2", name: "Guest")
        XCTAssertTrue(e2.startMatch(skipCountdown: true))
        XCTAssertTrue(e2.markPlayerDisconnected(id: "p2", graceSeconds: 0.25))
        for _ in 0..<30 {
            e2.step()
        }
        let p2 = e2.currentFighters.first(where: { $0.id == "p2" })!
        XCTAssertFalse(p2.isDisconnected, "Expired reconnect grace must clear isDisconnected")
        XCTAssertTrue(p2.isBot, "Expired reconnect grace must convert fighter cleanly to AI pilot")
    }

    func testAll22FightersHaveUniqueOutfitMatchedSignatureHammers() {
        XCTAssertEqual(FighterStyle.allCases.count, 22)
        let hammerNames = Set(FighterStyle.allCases.map { $0.signatureHammer.name })
        XCTAssertEqual(hammerNames.count, 22, "Every fighter must have a unique bespoke signature hammer name")
        for style in FighterStyle.allCases {
            let h = style.signatureHammer
            XCTAssertTrue(h.headHex.hasPrefix("#") && h.headHex.count == 7)
            XCTAssertTrue(h.accentHex.hasPrefix("#") && h.accentHex.count == 7)
            XCTAssertTrue(h.trimHex.hasPrefix("#") && h.trimHex.count == 7)
            XCTAssertTrue(style.portraitAssetName.hasPrefix("Portrait"))
        }
    }

    func testFiveElementalWeaponsHaveDistinctColorsAndAbilities() {
        let all = GoldWeaponKind.allCases
        XCTAssertEqual(all.count, 5, "Must have exactly 5 Elemental Premium Weapons")
        XCTAssertEqual(Set(all.map(\.primaryHex)).count, 5, "Each elemental weapon must have a unique primary colorway")
        XCTAssertEqual(Set(all.map(\.elementId)).count, 5)
        XCTAssertTrue(GoldWeaponKind.goldAxe.hasBurnBurst)
        XCTAssertTrue(GoldWeaponKind.goldScimitar.hasLightningLunge)
        XCTAssertTrue(GoldWeaponKind.goldHalberd.hasTidalWave)
        XCTAssertEqual(GoldWeaponKind.goldMace.extraAirJumps, 1)
        XCTAssertGreaterThan(GoldWeaponKind.goldMace.jumpBoostMultiplier, 1.1)
        XCTAssertTrue(GoldWeaponKind.goldHammer.hasSuperArmor)
        XCTAssertTrue(GoldWeaponKind.goldHammer.hasGravitySlam)
    }

    func testAllSevenLanguagesCompleteAndArabicRTL() {
        XCTAssertEqual(AppLanguage.allCases.count, 7)
        XCTAssertTrue(AppLanguage.ar.isRTL)
        XCTAssertFalse(AppLanguage.en.isRTL)
        XCTAssertFalse(AppLanguage.de.isRTL)
        for lang in AppLanguage.allCases {
            for key in L10nKey.allCases {
                let text = LocalizationManager.string(for: key, language: lang)
                XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Missing translation for \(lang).\(key)")
            }
            for weapon in GoldWeaponKind.allCases {
                XCTAssertFalse(LocalizationManager.elementalWeaponName(weapon, language: lang).isEmpty)
            }
        }
        // Verify natural Arabic hero names exist for all 22 Arabian fighters
        for style in FighterStyle.allCases {
            let arName = LocalizationManager.heroDisplayName(style, language: .ar)
            XCTAssertNotEqual(arName, style.displayName, "Arabic hero name for \(style) must be localized in Arabic")
        }
    }

    func testKingOfTheCrownSpawnsAndFinishesCleanly() {
        let engine = GameEngine(map: .saharaCitadel)
        engine.setGameMode(.kingOfTheCrown)
        engine.setSeriesMode(.single)
        for _ in 0..<4 {
            _ = engine.addBot()
        }
        XCTAssertTrue(engine.startMatch(skipCountdown: true))
        XCTAssertNotNil(engine.crown, "Crown must spawn in King of the Crown mode")

        for _ in 0..<(140 * 60) {
            if engine.phase == .roundOver { break }
            engine.step()
            _ = engine.consumeSnapshot()
        }
        XCTAssertEqual(engine.phase, .roundOver, "King of the Crown bot match must conclude with a winner")
        XCTAssertNotNil(engine.winnerId)
    }

    func testSuddenDeathStormActivatesAfter55Seconds() {
        let engine = GameEngine(map: .neonCybergrid)
        _ = engine.addPlayer(id: "p1", name: "Idle1", isHost: true)
        _ = engine.addPlayer(id: "p2", name: "Idle2")
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        var sawStormWarning = false
        for _ in 0..<(58 * 60) {
            engine.submitInput(PlayerInput(), for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
            let snap = engine.consumeSnapshot()
            if snap.events.contains(where: { $0.kind == .stormWarning }) {
                sawStormWarning = true
            }
            if snap.storm.isActive && snap.storm.progress > 0.04 {
                break
            }
        }
        XCTAssertTrue(sawStormWarning, "Sudden Death Storm warning must fire after 55 seconds")
        XCTAssertTrue(engine.storm.isActive)
        XCTAssertGreaterThan(engine.storm.safeMinX, 0)
        XCTAssertLessThan(engine.storm.safeMaxX, engine.map.width)
    }

    func testCustomRoomRulesBossHPAndEmotes() {
        let engine = GameEngine(map: .skylineMetro)
        let custom = CustomRoomRules(hpPreset: .titan15, elementalRate: .chaos, botDifficulty: .pro)
        engine.setRules(custom)
        _ = engine.addPlayer(id: "p1", name: "Hero", isHost: true, style: .saudi)
        let boss = try! engine.addBot(preferredStyle: .egyptian).get()
        engine.markFighterAsBoss(id: boss.id, isBoss: true)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        let p1 = engine.currentFighters.first(where: { $0.id == "p1" })!
        let bossState = engine.currentFighters.first(where: { $0.id == boss.id })!
        XCTAssertEqual(p1.maxHP, 15)
        XCTAssertEqual(bossState.maxHP, 20, "Stage-5 Boss must receive +5 bonus HP over room preset")

        // Trigger emote -> sets activeEmote & emits .emote event
        engine.triggerEmote(playerId: "p1", emote: .battleCry)
        let snap = engine.consumeSnapshot()
        XCTAssertEqual(snap.fighters.first(where: { $0.id == "p1" })?.activeEmote, FighterStyle.saudi.battleCry)
        XCTAssertTrue(snap.events.contains(where: { $0.kind == .emote && $0.actorId == "p1" }))
    }

    func testFiveRegionalUltimatesAndRageCasting() {
        let coveredRegions = Set(FighterStyle.allCases.map(\.region))
        XCTAssertEqual(coveredRegions.count, 5, "All 5 HeroRegions must be covered across the 22 fighters")

        let engine = GameEngine(map: .saharaCitadel)
        _ = engine.addPlayer(id: "p1", name: "Hero", isHost: true, style: .saudi)
        _ = engine.addPlayer(id: "p2", name: "Rival", style: .egyptian)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        engine.fillDojoRage(playerId: "p1")
        XCTAssertEqual(engine.currentFighters.first(where: { $0.id == "p1" })?.rage, 100.0)

        engine.submitInput(PlayerInput(ultimatePressed: true, sequence: 1), for: "p1")
        engine.submitInput(PlayerInput(), for: "p2")
        engine.step()
        let snap = engine.consumeSnapshot()

        XCTAssertTrue(snap.events.contains(where: { $0.kind == .ultimateCast && $0.actorId == "p1" }), "Casting at 100% rage must emit ultimateCast")
        XCTAssertEqual(snap.fighters.first(where: { $0.id == "p1" })?.rage, 0.0, "Rage must reset to 0 after casting Ultimate")
    }

    func testInteractiveStageHazardsTelegraphActivateAndRespectToggle() {
        // Hazards ON -> telegraphs around 11s then activates after 1.5s
        let engine = GameEngine(map: .skylineMetro)
        _ = engine.addPlayer(id: "p1", name: "Idle1", isHost: true)
        _ = engine.addPlayer(id: "p2", name: "Idle2")
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        var sawTelegraph = false
        var sawActive = false
        for _ in 0..<(14 * 60) {
            engine.submitInput(PlayerInput(), for: "p1")
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
            let snap = engine.consumeSnapshot()
            if snap.hazard?.isTelegraphing == true { sawTelegraph = true }
            if snap.hazard?.isActive == true { sawActive = true; break }
        }
        XCTAssertTrue(sawTelegraph, "Stage hazard must telegraph for 1.5s before activating")
        XCTAssertTrue(sawActive, "Stage hazard must transition cleanly to active state")

        // Hazards OFF -> never spawns
        let offEngine = GameEngine(map: .skylineMetro)
        offEngine.setRules(CustomRoomRules(hazardsEnabled: false))
        _ = offEngine.addPlayer(id: "p1", name: "Idle1", isHost: true)
        _ = offEngine.addPlayer(id: "p2", name: "Idle2")
        XCTAssertTrue(offEngine.startMatch(skipCountdown: true))
        for _ in 0..<(14 * 60) {
            offEngine.submitInput(PlayerInput(), for: "p1")
            offEngine.submitInput(PlayerInput(), for: "p2")
            offEngine.step()
            XCTAssertNil(offEngine.consumeSnapshot().hazard)
        }
    }

    func testTrainingDojoAndDailyChallengeSpec() {
        let daily = DailyChallengeSpec.today()
        XCTAssertFalse(daily.title.isEmpty)
        XCTAssertGreaterThan(daily.rules.gravityMultiplier, 0.4)

        let dojo = GameEngine(map: .canopySanctuary)
        dojo.setGameMode(.trainingDojo)
        _ = dojo.addPlayer(id: "p1", name: "Student", isHost: true)
        _ = dojo.addBot(preferredStyle: .sudanese)
        XCTAssertTrue(dojo.startMatch(skipCountdown: true))
        dojo.spawnDojoWeapon(.goldAxe, near: "p1")
        XCTAssertEqual(dojo.currentPickups.count, 1)
    }

    func testPerfectDashParryDeflectsSmashAndAwardsRage() {
        let engine = GameEngine(map: .neonCybergrid)
        engine.setRules(CustomRoomRules(hpPreset: .standard10, hazardsEnabled: false))
        _ = engine.addPlayer(id: "p1", name: "Attacker", isHost: true, style: .saudi)
        _ = engine.addPlayer(id: "p2", name: "Defender", isHost: false, style: .moroccan)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        // Place p1 & p2 right beside each other
        engine.debugSetPosition(id: "p1", x: 960, y: 120)
        engine.debugSetPosition(id: "p2", x: 1024, y: 120)

        // p1 taps swing (quick tap), p2 dashes right as p1's swing enters active frames
        engine.submitInput(PlayerInput(moveX: 1, swingPressed: true, sequence: 1), for: "p1")
        engine.step()
        engine.submitInput(PlayerInput(moveX: 1, swingPressed: false, sequence: 2), for: "p1")

        var parried = false
        for stepIdx in 1...14 {
            let seq = UInt32(stepIdx)
            if stepIdx == 4 {
                engine.submitInput(PlayerInput(moveX: -1, dashPressed: true, sequence: seq), for: "p2")
            } else {
                engine.submitInput(PlayerInput(moveX: 0, dashPressed: false, sequence: seq), for: "p2")
            }
            engine.step()
            let snap = engine.consumeSnapshot()
            if snap.events.contains(where: { $0.kind == .perfectParry }) {
                parried = true
                let def = snap.fighters.first(where: { $0.id == "p2" })!
                let atk = snap.fighters.first(where: { $0.id == "p1" })!
                XCTAssertEqual(def.hp, 10, "Parried defender must take 0 damage")
                XCTAssertEqual(def.parriesLanded, 1)
                XCTAssertGreaterThanOrEqual(def.rage, 25.0)
                XCTAssertGreaterThan(atk.hitStunTimer, 0.2, "Attacker must be stunned by parry")
                break
            }
        }
        XCTAssertTrue(parried, "Expected timed Dash to trigger a Perfect Dash-Parry")
    }

    func testPartyPresetsApplyMoonUltimatesRainAndOneHit() {
        let engine = GameEngine(map: .saharaCitadel)
        _ = engine.addPlayer(id: "p1", name: "Host", isHost: true)
        _ = engine.addBot(preferredStyle: .egyptian)

        engine.applyPartyPreset(.oneHitSuddenDeath)
        XCTAssertEqual(engine.rules.hpPreset, .oneHit1)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))
        XCTAssertEqual(engine.currentFighters.first?.maxHP, 1)

        engine.returnToLobby()
        engine.applyPartyPreset(.lowGravityMoon)
        XCTAssertLessThan(engine.rules.gravityMultiplier, 0.6)

        engine.applyPartyPreset(.ultimatesOnly)
        XCTAssertTrue(engine.rules.ultimatesFastCharge)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))
        let startRage = engine.currentFighters.first(where: { $0.id == "p1" })?.rage ?? 0
        for _ in 0..<60 { engine.step() }
        let laterRage = engine.currentFighters.first(where: { $0.id == "p1" })?.rage ?? 0
        XCTAssertGreaterThan(laterRage, startRage + 15.0)
    }

    func testTop3PodiumAwardsAndKillcamBufferOnRoundEnd() {
        let engine = GameEngine(map: .neonCybergrid)
        engine.setRules(CustomRoomRules(hpPreset: .oneHit1, hazardsEnabled: false))
        _ = engine.addPlayer(id: "p1", name: "Hero", isHost: true, style: .saudi)
        _ = engine.addPlayer(id: "p2", name: "RivalA", isHost: false, style: .egyptian)
        _ = engine.addPlayer(id: "p3", name: "RivalB", isHost: false, style: .sudanese)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        for _ in 0..<12 { engine.step() }
        XCTAssertGreaterThan(engine.killcamFrames.count, 3)

        // Eliminate p2 then p3 via p1 smash
        engine.debugSetPosition(id: "p1", x: 960, y: 120)
        engine.debugSetPosition(id: "p2", x: 1005, y: 120)
        engine.debugSetPosition(id: "p3", x: 1010, y: 120)
        engine.submitInput(PlayerInput(moveX: 1, swingPressed: true, sequence: 1), for: "p1")
        engine.step()
        engine.submitInput(PlayerInput(moveX: 1, swingPressed: false, sequence: 2), for: "p1")
        for _ in 0..<25 { engine.step() }

        XCTAssertEqual(engine.phase, .roundOver)
        let snap = engine.consumeSnapshot()
        XCTAssertEqual(snap.podium.count, 3)
        XCTAssertEqual(snap.podium.first?.fighterId, "p1")
        XCTAssertFalse(snap.awards.isEmpty)
    }

    func testTournamentBracketAdvancesSemisToChampionAndMasteryTiers() {
        var bracket = TournamentBracketState.make(localId: "me", localName: "Fahad", localStyle: .saudi, size: 4)
        XCTAssertEqual(bracket.rounds.count, 1)
        XCTAssertEqual(bracket.rounds[0].count, 2)
        XCTAssertNil(bracket.champion)

        bracket.recordCurrentMatchWinner(winnerId: "me")
        XCTAssertEqual(bracket.rounds.count, 2, "Should advance to Grand Final round")
        XCTAssertEqual(bracket.currentMatch?.roundName, "Grand Final")

        bracket.recordCurrentMatchWinner(winnerId: "me")
        XCTAssertEqual(bracket.champion?.id, "me")

        XCTAssertEqual(MasteryTier.forXP(0), .bronze)
        XCTAssertEqual(MasteryTier.forXP(150), .silver)
        XCTAssertEqual(MasteryTier.forXP(350), .gold)
        XCTAssertEqual(MasteryTier.forXP(650), .sultanCrown)
    }

    func testAllFiveWorldsSpawnInteractiveWorldToysAndPortalsWarp() {
        for mapId in ArenaMapId.allCases {
            let engine = GameEngine(map: mapId.map)
            _ = engine.addPlayer(id: "p1", name: "Hero", isHost: true)
            _ = engine.addBot()
            XCTAssertTrue(engine.startMatch(skipCountdown: true))
            XCTAssertFalse(engine.worldToys.isEmpty, "Every world must spawn interactive World Toys (\(mapId))")
        }

        // Neon Cybergrid Portal A warps fighter cleanly to Portal B!
        let neon = GameEngine(map: .neonCybergrid)
        _ = neon.addPlayer(id: "p1", name: "Hero", isHost: true)
        _ = neon.addPlayer(id: "p2", name: "Idle")
        XCTAssertTrue(neon.startMatch(skipCountdown: true))
        let portalA = neon.worldToys.first(where: { $0.kind == .neonPortalA })!
        neon.debugSetPosition(id: "p1", x: portalA.rect.midX, y: portalA.rect.midY)
        neon.submitInput(PlayerInput(), for: "p1")
        neon.submitInput(PlayerInput(), for: "p2")
        neon.step()
        let snap = neon.consumeSnapshot()
        let warped = snap.fighters.first(where: { $0.id == "p1" })!
        XCTAssertGreaterThan(warped.x, 1400, "Neon Portal A must warp fighter across arena to Portal B")
        XCTAssertTrue(snap.events.contains(where: { $0.kind == .worldToyTrigger && $0.detail == "portal" }))
    }

    func testWaveSurvivalClearsWaveSpawnsNextAndBossWaveOnWave3() {
        let engine = GameEngine(map: .saharaCitadel)
        engine.setGameMode(.waveSurvival)
        engine.setTeamMode(.twoTeams)
        engine.setRules(CustomRoomRules(hpPreset: .oneHit1, hazardsEnabled: false))
        _ = engine.addPlayer(id: "h1", name: "Defender", isHost: true, style: .saudi)
        _ = engine.addBot(preferredStyle: .egyptian)
        // Put human on team 0, bot on team 1
        while engine.currentFighters.first(where: { $0.id == "h1" })?.teamId != 0 {
            engine.cycleFighterTeam(fighterId: "h1")
        }
        let botId = engine.currentFighters.first(where: \.isBot)!.id
        while engine.currentFighters.first(where: { $0.id == botId })?.teamId != 1 {
            engine.cycleFighterTeam(fighterId: botId)
        }
        XCTAssertTrue(engine.startMatch(skipCountdown: true))
        XCTAssertEqual(engine.waveState?.waveNumber, 1)

        // Eliminate Wave 1 raider via Regional Ultimate -> should automatically spawn Wave 2!
        engine.debugSetPosition(id: "h1", x: 960, y: 120)
        engine.debugSetPosition(id: botId, x: 1020, y: 120)
        engine.fillDojoRage(playerId: "h1")
        engine.submitInput(PlayerInput(moveX: 1, ultimatePressed: true, sequence: 1), for: "h1")
        var waveCleared = false
        for _ in 0..<10 {
            engine.step()
            let snap = engine.consumeSnapshot()
            if snap.events.contains(where: { $0.kind == .waveCleared }) {
                waveCleared = true
                break
            }
        }
        XCTAssertTrue(waveCleared, "Clearing all raiders in Wave 1 must emit waveCleared and advance to Wave 2")
        XCTAssertEqual(engine.waveState?.waveNumber, 2)
    }

    func testComboCounterAndRingOutPresetAndStatsMerge() {
        let engine = GameEngine(map: .skylineMetro)
        engine.applyPartyPreset(.ringOutChaos)
        XCTAssertTrue(engine.rules.ringOutEnabled)

        var localStats = PlayerStats()
        localStats.totalWins = 4
        localStats.heroXP["saudi"] = 180
        var remoteStats = PlayerStats()
        remoteStats.totalWins = 7
        remoteStats.heroXP["saudi"] = 420
        remoteStats.highestWave = 6
        let merged = localStats.merged(with: remoteStats)
        XCTAssertEqual(merged.totalWins, 7)
        XCTAssertEqual(merged.masteryTier(for: .saudi), .gold)
        XCTAssertEqual(merged.highestWave, 6)
        XCTAssertEqual(OutfitColorVariant.desertGold.requiredTier, .gold)
    }

    func testLastStandRageSurgeAwards150PercentRageAndKOTaunt() {
        let engine = GameEngine(map: .neonCybergrid)
        engine.setRules(CustomRoomRules(hpPreset: .standard10, hazardsEnabled: false))
        _ = engine.addPlayer(id: "p1", name: "Underdog", isHost: true, style: .saudi)
        _ = engine.addPlayer(id: "p2", name: "Rival", isHost: false, style: .egyptian)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        // Put p1 in Last-Stand state (hp == 2) and p2 at hp == 1 (one hit from K.O.)
        engine.debugSetHP(id: "p1", hp: 2)
        engine.debugSetHP(id: "p2", hp: 1)
        engine.debugSetPosition(id: "p1", x: 960, y: 120)
        engine.debugSetPosition(id: "p2", x: 1012, y: 120)

        engine.submitInput(PlayerInput(moveX: 1, swingPressed: true, sequence: 1), for: "p1")
        engine.step()
        engine.submitInput(PlayerInput(moveX: 1, swingPressed: false, sequence: 2), for: "p1")

        for _ in 0..<18 {
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
            if engine.phase == .roundOver { break }
        }
        let p1 = engine.currentFighters.first(where: { $0.id == "p1" })!
        // Last-Stand Rage Surge: 20 * 1.5 = 30.0 Rage gained from one hit!
        XCTAssertGreaterThanOrEqual(p1.rage, 30.0, "Last-Stand fighter (HP <= 2) must gain 1.5x Rage (30+) on hit")
        XCTAssertEqual(p1.activeEmote, FighterStyle.saudi.koQuip, "Scoring a K.O. must display fighter's cultural K.O. taunt")
    }

    func testSmartBotTriggersMetroRailSwitchWhenNearby() {
        let engine = GameEngine(map: .skylineMetro)
        engine.setRules(CustomRoomRules(hpPreset: .standard10, botDifficulty: .pro, hazardsEnabled: false))
        _ = engine.addPlayer(id: "p1", name: "Target", isHost: true, style: .moroccan)
        let bot = try! engine.addBot(preferredStyle: .sudanese).get()
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        let railSwitch = engine.worldToys.first(where: { $0.kind == .metroRailSwitch })!
        engine.debugSetPosition(id: bot.id, x: railSwitch.rect.midX - 42, y: railSwitch.rect.midY)
        engine.debugSetPosition(id: "p1", x: railSwitch.rect.midX + 160, y: railSwitch.rect.midY)

        var triggered = false
        for _ in 0..<25 {
            engine.submitInput(PlayerInput(), for: "p1")
            engine.step()
            let snap = engine.consumeSnapshot()
            if snap.events.contains(where: { $0.kind == .worldToyTrigger && $0.detail == "switch" }) {
                triggered = true
                break
            }
        }
        XCTAssertTrue(triggered, "Smart bot near Skyline Metro Rail Switch with an opponent nearby must strike it")
    }

    func testTeamComboSpecialTeamCrushDealsBonusDamageAndRage() {
        let engine = GameEngine(map: .neonCybergrid)
        engine.setTeamMode(.twoTeams)
        engine.setRules(CustomRoomRules(hpPreset: .standard10, hazardsEnabled: false))
        _ = engine.addPlayer(id: "a1", name: "Ally1", isHost: true, style: .saudi)
        _ = engine.addPlayer(id: "a2", name: "Ally2", isHost: false, style: .sudanese)
        _ = engine.addPlayer(id: "e1", name: "Enemy", isHost: false, style: .egyptian)
        // Put a1 and a2 on Team 0, e1 on Team 1
        while engine.currentFighters.first(where: { $0.id == "a1" })?.teamId != 0 { engine.cycleFighterTeam(fighterId: "a1") }
        while engine.currentFighters.first(where: { $0.id == "a2" })?.teamId != 0 { engine.cycleFighterTeam(fighterId: "a2") }
        while engine.currentFighters.first(where: { $0.id == "e1" })?.teamId != 1 { engine.cycleFighterTeam(fighterId: "e1") }
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        // First Ally1 hits Enemy
        engine.debugSetPosition(id: "a1", x: 960, y: 120)
        engine.debugSetPosition(id: "e1", x: 1008, y: 120)
        engine.debugSetPosition(id: "a2", x: 1056, y: 120)
        engine.submitInput(PlayerInput(moveX: 1, swingPressed: true, sequence: 1), for: "a1")
        engine.step()
        engine.submitInput(PlayerInput(moveX: 1, swingPressed: false, sequence: 2), for: "a1")
        for _ in 0..<44 {
            engine.submitInput(PlayerInput(), for: "a2")
            engine.submitInput(PlayerInput(), for: "e1")
            engine.step()
        }
        let hpAfterFirstHit = engine.currentFighters.first(where: { $0.id == "e1" })!.hp
        XCTAssertEqual(hpAfterFirstHit, 9, "First normal hit should deal 1 damage")

        // Within 1.35s (after 0.48s hit-invulnerability clears), Ally2 smashes Enemy -> TEAM CRUSH (+1 bonus damage = 2 total)!
        engine.debugSetPosition(id: "a2", x: 960, y: 120)
        engine.debugSetPosition(id: "e1", x: 1008, y: 120)
        engine.submitInput(PlayerInput(moveX: 0, swingPressed: true, aimAngle: 0, sequence: 10), for: "a2")
        engine.step()
        engine.submitInput(PlayerInput(moveX: 0, swingPressed: false, aimAngle: 0, sequence: 11), for: "a2")

        var sawTeamCrush = false
        for _ in 0..<24 {
            engine.submitInput(PlayerInput(), for: "a1")
            engine.submitInput(PlayerInput(), for: "e1")
            engine.step()
            let snap = engine.consumeSnapshot()
            if snap.events.contains(where: { $0.kind == .teamCrush }) {
                sawTeamCrush = true
                break
            }
        }
        XCTAssertTrue(sawTeamCrush, "Two teammates hitting the same rival within 0.85s must trigger TEAM CRUSH!")
        XCTAssertEqual(engine.currentFighters.first(where: { $0.id == "e1" })?.hp, 7, "TEAM CRUSH must deal 1 normal + 1 bonus = 2 damage")
    }

    func testBetweenRoundStageMutatorDraftOffersCardsAndAppliesRules() {
        let engine = GameEngine(map: .saharaCitadel)
        engine.setSeriesMode(.firstTo3)
        engine.setRules(CustomRoomRules(hpPreset: .oneHit1, hazardsEnabled: false))
        _ = engine.addPlayer(id: "p1", name: "Hero", isHost: true, style: .saudi)
        _ = engine.addPlayer(id: "p2", name: "Rival", isHost: false, style: .moroccan)
        XCTAssertTrue(engine.startMatch(skipCountdown: true))

        // Finish Round 1
        engine.debugSetPosition(id: "p1", x: 960, y: 120)
        engine.debugSetPosition(id: "p2", x: 1006, y: 120)
        engine.submitInput(PlayerInput(moveX: 1, swingPressed: true, sequence: 1), for: "p1")
        engine.step()
        engine.submitInput(PlayerInput(moveX: 1, swingPressed: false, sequence: 2), for: "p1")
        for _ in 0..<20 {
            engine.submitInput(PlayerInput(), for: "p2")
            engine.step()
            if engine.phase == .roundOver { break }
        }

        XCTAssertEqual(engine.phase, .roundOver)
        XCTAssertEqual(engine.mutatorDraftChoices.count, 3, "Multi-round series must offer 3 Stage Mutator Draft cards between rounds")

        // Pick Moon Gravity mutator -> updates rules cleanly
        engine.selectRoundMutator(.moonGravity)
        XCTAssertEqual(engine.activeMutator, .moonGravity)
        XCTAssertLessThan(engine.rules.gravityMultiplier, 0.6)

        // Start Round 2 -> preserves selected mutator for Round 2 & clears draft choices
        XCTAssertTrue(engine.startMatch(skipCountdown: true))
        XCTAssertEqual(engine.activeMutator, .moonGravity)
        XCTAssertTrue(engine.mutatorDraftChoices.isEmpty)
    }
}
