import SwiftUI

/// In-match HUD overlay showing fighter health bars (10 HP pips each),
/// active power-up timers, kill feed, epic center callouts, music/SFX controls,
/// and an animated Victory Podium with tournament series progress.
public struct GameHUDView: View {
    @ObservedObject var session: SessionController
    @ObservedObject private var loc = LocalizationManager.shared
    @State private var isSFXMuted: Bool = SoundManager.shared.isSFXMuted
    @State private var isMusicMuted: Bool = SoundManager.shared.isMusicMuted
    @State private var showOnboardingHint: Bool = !UserDefaults.standard.bool(forKey: "com.hammerbrawl.seenOnboarding.v1")

    public init(session: SessionController) {
        self.session = session
    }

    public var body: some View {
        GeometryReader { geo in
            let isCompactPhone = geo.size.height < 480 || geo.size.width < 760
            let hPad: CGFloat = isCompactPhone ? 8 : 14
            let topPad: CGFloat = isCompactPhone ? 4 : 10

            ZStack {
                VStack(spacing: isCompactPhone ? 4 : 8) {
                    HStack(alignment: .top, spacing: isCompactPhone ? 6 : 8) {
                        // Responsive Fighter / Team Scoreboard Strip (scales cleanly up to 9 players & 3 teams!)
                        let fighters = session.snapshot.fighters
                        let aliveCount = fighters.filter(\.isAlive).count
                        if session.snapshot.teamMode.isTeamBattle {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: isCompactPhone ? 5 : 7) {
                                    if let me = fighters.first(where: { $0.id == session.localPlayerId }) {
                                        fighterCard(me, compact: isCompactPhone)
                                    }
                                    let activeTeams = Array(session.snapshot.teams.prefix(session.snapshot.teamMode.teamCount))
                                    let myTeamId = fighters.first(where: { $0.id == session.localPlayerId })?.teamId
                                    ForEach(activeTeams) { team in
                                        teamScoreBadge(
                                            team: team,
                                            fighters: fighters.filter { $0.teamId == team.id },
                                            isMyTeam: myTeamId == team.id
                                        )
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else if fighters.count <= 4 {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: isCompactPhone ? 5 : 7) {
                                    ForEach(fighters) { fighter in
                                        fighterCard(fighter, compact: isCompactPhone)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            HStack(spacing: isCompactPhone ? 5 : 7) {
                                // Prominent Alive Counter for 5–9 player FFA brawls
                                VStack(spacing: 1) {
                                    Text(loc.t(.alive))
                                        .font(.system(size: 7.5, weight: .heavy, design: .rounded))
                                        .foregroundColor(.white.opacity(0.65))
                                    Text("\(aliveCount)/\(fighters.count)")
                                        .font(.system(size: isCompactPhone ? 11.5 : 13, weight: .black, design: .rounded))
                                        .foregroundColor(Color(hex: "#FFD166"))
                                }
                                .padding(.horizontal, isCompactPhone ? 8 : 10)
                                .padding(.vertical, isCompactPhone ? 4 : 5)
                                .background(Color.black.opacity(0.68))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "#FFD166").opacity(0.55), lineWidth: 1.2))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                                if let me = fighters.first(where: { $0.id == session.localPlayerId }) {
                                    fighterCard(me, compact: isCompactPhone)
                                }

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 5) {
                                        ForEach(fighters.filter { $0.id != session.localPlayerId && $0.isAlive }) { rival in
                                            compactRivalChip(rival)
                                        }
                                    }
                                }
                                .frame(maxWidth: isCompactPhone ? 210 : 340)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        // Round / Series / Mode badge + Music + SFX + Exit
                        HStack(spacing: isCompactPhone ? 5 : 7) {
                            if session.snapshot.gameMode == .arcadeLadder {
                                Text(session.snapshot.arcadeStage == 5 ? "💀 BOSS 5/5" : "🔥 STAGE \(session.snapshot.arcadeStage)/5")
                                    .font(.system(size: isCompactPhone ? 8.5 : 9.5, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, isCompactPhone ? 8 : 10)
                                    .padding(.vertical, isCompactPhone ? 5 : 6)
                                    .background(Color(hex: "#FFD166"))
                                    .clipShape(Capsule())
                            } else if session.snapshot.gameMode == .kingOfTheCrown, let crown = session.snapshot.crown {
                                let holder = session.snapshot.fighters.first(where: { $0.id == crown.holderId })
                                HStack(spacing: 4) {
                                    Text("👑")
                                        .font(.system(size: 10))
                                    Text(holder.map { "\($0.name): \(Int($0.crownScore))/\(Int(crown.targetScore))" } ?? "CROWN FREE")
                                        .font(.system(size: isCompactPhone ? 8.5 : 9.5, weight: .black, design: .rounded))
                                        .foregroundColor(Color(hex: "#FFD166"))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, isCompactPhone ? 8 : 10)
                                .padding(.vertical, isCompactPhone ? 5 : 6)
                                .background(Color.black.opacity(0.68))
                                .overlay(Capsule().stroke(Color(hex: "#FFD166").opacity(0.65), lineWidth: 1.2))
                                .clipShape(Capsule())
                            }

                            if let daily = session.snapshot.dailyChallengeTitle {
                                Text("⚡ \(daily)")
                                    .font(.system(size: isCompactPhone ? 8 : 9, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color(hex: "#FFD166"))
                                    .clipShape(Capsule())
                                    .lineLimit(1)
                            } else if session.snapshot.gameMode == .trainingDojo {
                                Text("🎯 DOJO")
                                    .font(.system(size: isCompactPhone ? 8.5 : 9.5, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color(hex: "#64DFDF"))
                                    .clipShape(Capsule())
                            }

                            if session.snapshot.storm.isActive {
                                Text("⚡ STORM")
                                    .font(.system(size: isCompactPhone ? 8 : 9, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color(hex: "#FF2A85").opacity(0.85))
                                    .clipShape(Capsule())
                            }

                            VStack(spacing: 1) {
                                Text("R\(max(1, session.snapshot.roundNumber))")
                                    .font(.system(size: isCompactPhone ? 9.5 : 10, weight: .black, design: .rounded))
                                    .foregroundColor(Color(hex: "#FFD166"))
                                Text(loc.seriesModeLabel(session.snapshot.seriesMode).uppercased())
                                    .font(.system(size: isCompactPhone ? 7 : 8, weight: .bold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.65))
                            }
                            .padding(.horizontal, isCompactPhone ? 8 : 10)
                            .padding(.vertical, isCompactPhone ? 4 : 5)
                            .background(Color.black.opacity(0.58))
                            .clipShape(Capsule())

                            Button {
                                isMusicMuted.toggle()
                                SoundManager.shared.isMusicMuted = isMusicMuted
                            } label: {
                                Image(systemName: isMusicMuted ? "music.note.slash" : "music.note")
                                    .font(.system(size: isCompactPhone ? 11.5 : 13, weight: .bold))
                                    .foregroundColor(isMusicMuted ? .gray : Color(hex: "#90E0EF"))
                                    .frame(width: isCompactPhone ? 28 : 32, height: isCompactPhone ? 28 : 32)
                                    .background(Color.black.opacity(0.58))
                                    .clipShape(Circle())
                            }

                            Button {
                                isSFXMuted.toggle()
                                SoundManager.shared.isSFXMuted = isSFXMuted
                            } label: {
                                Image(systemName: isSFXMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                    .font(.system(size: isCompactPhone ? 11.5 : 13, weight: .bold))
                                    .foregroundColor(isSFXMuted ? .gray : .white)
                                    .frame(width: isCompactPhone ? 28 : 32, height: isCompactPhone ? 28 : 32)
                                    .background(Color.black.opacity(0.58))
                                    .clipShape(Circle())
                            }

                            Button {
                                session.returnToLobby()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: isCompactPhone ? 11.5 : 13, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: isCompactPhone ? 28 : 32, height: isCompactPhone ? 28 : 32)
                                    .background(Color.black.opacity(0.58))
                                    .clipShape(Circle())
                            }
                        }
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, topPad)

                    // Second row: Active Elemental Weapon bar on left + Live Mini-Map Radar & Kill Feed on right
                    HStack(alignment: .top) {
                        if let me = session.snapshot.fighters.first(where: { $0.id == session.localPlayerId }),
                           me.isAlive,
                           let gw = me.activeGoldWeapon,
                           me.goldWeaponTimer > 0
                        {
                            HStack(spacing: isCompactPhone ? 6 : 8) {
                                Image(systemName: gw.sfSymbol)
                                    .font(.system(size: isCompactPhone ? 12 : 14, weight: .black))
                                    .foregroundColor(Color(hex: gw.primaryHex))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(gw.iconEmoji) \(loc.weaponName(gw))")
                                        .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .black, design: .rounded))
                                        .foregroundColor(Color(hex: gw.glowHex))
                                    GeometryReader { barGeo in
                                        let ratio = max(0, min(1, me.goldWeaponTimer / GameConstants.goldWeaponDuration))
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.white.opacity(0.18))
                                            Capsule()
                                                .fill(LinearGradient(colors: [Color(hex: gw.primaryHex), Color(hex: gw.secondaryHex)], startPoint: .leading, endPoint: .trailing))
                                                .frame(width: barGeo.size.width * ratio)
                                        }
                                    }
                                    .frame(width: isCompactPhone ? 92 : 118, height: 5)
                                }
                            }
                            .padding(.horizontal, isCompactPhone ? 9 : 12)
                            .padding(.vertical, isCompactPhone ? 4.5 : 6)
                            .background(Color.black.opacity(0.76))
                            .overlay(Capsule().stroke(Color(hex: gw.primaryHex), lineWidth: 1.6))
                            .clipShape(Capsule())
                            .padding(.leading, hPad)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: isCompactPhone ? 4 : 6) {
                            // Live Tactical Mini-Map Radar (scaled for iPhone vs iPad!)
                            if session.snapshot.phase == .playing || session.snapshot.phase == .countdown {
                                LiveArenaMiniMap(
                                    map: session.snapshot.mapId.map,
                                    fighters: session.snapshot.fighters,
                                    pickups: session.snapshot.activePickups,
                                    teamMode: session.snapshot.teamMode,
                                    teams: session.snapshot.teams,
                                    localPlayerId: session.localPlayerId
                                )
                                .frame(width: isCompactPhone ? 112 : 150, height: isCompactPhone ? 64 : 88)
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.28), lineWidth: 1.2))
                                .shadow(color: .black.opacity(0.55), radius: 6)
                            }

                            // Kill Feed (capped to 2 recent entries on compact iPhones so controls stay unobstructed!)
                            let visibleFeed = isCompactPhone ? Array(session.killFeed.suffix(2)) : session.killFeed
                            VStack(alignment: .trailing, spacing: 3) {
                                ForEach(visibleFeed) { item in
                                    Text(item.text)
                                        .font(.system(size: isCompactPhone ? 9 : 10.5, weight: .bold, design: .rounded))
                                        .foregroundColor(Color(hex: item.accentHex))
                                        .lineLimit(1)
                                        .padding(.horizontal, isCompactPhone ? 8 : 10)
                                        .padding(.vertical, isCompactPhone ? 2.5 : 3.5)
                                        .background(Color.black.opacity(0.62))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        .padding(.trailing, hPad)
                    }

                    Spacer()
                }

                // Live Hit Combo Counter, Active Mutator & Wave Survival Status Badge!
                if session.snapshot.phase == .playing {
                    VStack(spacing: 6) {
                        if let mutator = session.snapshot.activeMutator {
                            Text("\(mutator.emoji) \(mutator.title.uppercased())")
                                .font(.system(size: isCompactPhone ? 8.5 : 10, weight: .black, design: .rounded))
                                .tracking(1.1)
                                .foregroundColor(.black)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3.5)
                                .background(Color(hex: mutator.accentHex))
                                .clipShape(Capsule())
                                .shadow(color: Color(hex: mutator.accentHex).opacity(0.45), radius: 6)
                        }
                        if let ws = session.snapshot.waveState, session.snapshot.gameMode == .waveSurvival {
                            HStack(spacing: 8) {
                                Text(ws.isBossWave ? "🌊 WAVE \(ws.waveNumber) • BOSS SIEGE" : "🌊 WAVE \(ws.waveNumber)")
                                    .foregroundColor(ws.isBossWave ? Color(hex: "#FF4D6D") : Color(hex: "#34D399"))
                                Text("•")
                                    .foregroundColor(.white.opacity(0.45))
                                Text("\(ws.enemiesRemaining) Left")
                                    .foregroundColor(.white)
                            }
                            .font(.system(size: isCompactPhone ? 10 : 12, weight: .black, design: .rounded))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color(hex: "#0D111E").opacity(0.84))
                            .overlay(Capsule().stroke(Color(hex: ws.isBossWave ? "#FF4D6D" : "#34D399").opacity(0.75), lineWidth: 1.3))
                            .clipShape(Capsule())
                            .padding(.top, isCompactPhone ? 46 : 62)
                        }

                        if let me = session.snapshot.fighters.first(where: { $0.id == session.localPlayerId }),
                           me.isAlive && me.comboCount >= 2
                        {
                            Text(me.comboCount >= 5 ? "⚡ \(me.comboCount)x UNSTOPPABLE!" : "🔥 \(me.comboCount)x COMBO!")
                                .font(.system(size: isCompactPhone ? 13 : 16, weight: .black, design: .rounded))
                                .foregroundColor(Color(hex: "#FFD166"))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(Color(hex: "#FF4D29").opacity(0.28))
                                .overlay(Capsule().stroke(Color(hex: "#FFD166"), lineWidth: 1.4))
                                .clipShape(Capsule())
                                .shadow(color: Color(hex: "#FF4D29").opacity(0.6), radius: 8)
                                .padding(.top, session.snapshot.waveState == nil ? (isCompactPhone ? 48 : 66) : 2)
                        }
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }

                // Center Dramatic Callout Banner (BRAWL!, FINAL DUEL!, MAGMA HAMMER!)
                if let callout = session.bannerCallout, session.snapshot.phase == .playing {
                    Text(callout)
                        .font(.system(size: isCompactPhone ? 28 : 38, weight: .black, design: .rounded))
                        .tracking(2.2)
                        .foregroundColor(Color(hex: "#FFD166"))
                        .shadow(color: Color(hex: "#E63946").opacity(0.9), radius: 12)
                        .padding(.horizontal, isCompactPhone ? 20 : 26)
                        .padding(.vertical, isCompactPhone ? 8 : 10)
                        .background(Color.black.opacity(0.58))
                        .overlay(
                            Capsule().stroke(Color(hex: "#FFB703").opacity(0.8), lineWidth: 2)
                        )
                        .clipShape(Capsule())
                        .transition(.scale.combined(with: .opacity))
                        .allowsHitTesting(false)
                }

                // Countdown Overlay (3... 2... 1...)
                if session.snapshot.phase == .countdown {
                    let count = max(1, Int(ceil(session.snapshot.countdownRemaining)))
                    VStack(spacing: 4) {
                        Text(session.snapshot.mapId.map.name.uppercased())
                            .font(.system(size: isCompactPhone ? 11 : 13, weight: .heavy, design: .rounded))
                            .foregroundColor(Color(hex: "#FFD166"))
                            .tracking(2.2)
                        Text("\(count)")
                            .font(.system(size: isCompactPhone ? 56 : 76, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                            .shadow(color: Color(hex: "#E63946").opacity(0.85), radius: 14)
                    }
                    .padding(.horizontal, isCompactPhone ? 28 : 36)
                    .padding(.vertical, isCompactPhone ? 12 : 18)
                    .background(Color.black.opacity(0.58))
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .allowsHitTesting(false)
                }

                // Interactive Live Spectator Camera Switcher + Cheer Bar (when eliminated while battle continues!)
                if session.snapshot.phase == .playing,
                   let me = session.snapshot.fighters.first(where: { $0.id == session.localPlayerId }),
                   !me.isAlive
                {
                    let watched = session.snapshot.fighters.first(where: { $0.id == session.spectateTargetId && $0.isAlive })
                        ?? session.snapshot.fighters.first(where: \.isAlive)
                    VStack(spacing: 6) {
                        Spacer()
                        HStack(spacing: isCompactPhone ? 8 : 12) {
                            // Camera switch prev/next
                            HStack(spacing: 6) {
                                Button {
                                    session.cycleSpectateTarget(delta: -1)
                                } label: {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 11, weight: .black))
                                        .foregroundColor(Color(hex: "#FFD166"))
                                        .frame(width: 26, height: 26)
                                        .background(Color.white.opacity(0.10))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)

                                VStack(spacing: 0.5) {
                                    Text("🎥 SPECTATING")
                                        .font(.system(size: 7.5, weight: .black, design: .rounded))
                                        .tracking(1.2)
                                        .foregroundColor(Color(hex: "#FF9B85"))
                                    Text(watched.map { "\($0.fighterStyle.flag) \($0.name)" } ?? loc.t(.eliminatedSpectating))
                                        .font(.system(size: isCompactPhone ? 10.5 : 12, weight: .black, design: .rounded))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                }
                                .frame(minWidth: 92)

                                Button {
                                    session.cycleSpectateTarget(delta: 1)
                                } label: {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .black))
                                        .foregroundColor(Color(hex: "#FFD166"))
                                        .frame(width: 26, height: 26)
                                        .background(Color.white.opacity(0.10))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                            }

                            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 1, height: 22)

                            // Live Spectator Cheer Buttons
                            HStack(spacing: 5) {
                                ForEach(["🔥", "👏", "👑", "⚡"], id: \.self) { emoji in
                                    Button {
                                        session.sendSpectatorCheer(emoji)
                                    } label: {
                                        Text(emoji)
                                            .font(.system(size: isCompactPhone ? 13 : 15))
                                            .frame(width: 28, height: 28)
                                            .background(Color(hex: "#FFD166").opacity(0.16))
                                            .overlay(Circle().stroke(Color(hex: "#FFD166").opacity(0.45), lineWidth: 1))
                                            .clipShape(Circle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(hex: "#0D111E").opacity(0.86))
                        .overlay(Capsule().stroke(Color(hex: "#FF9B85").opacity(0.55), lineWidth: 1.2))
                        .clipShape(Capsule())
                        .padding(.bottom, isCompactPhone ? 8 : 16)
                    }
                }

                // First-Match Quick Onboarding Hint (shown once, tap or auto-fades after 5.5s!)
                if showOnboardingHint && session.snapshot.phase == .playing {
                    VStack {
                        HStack(spacing: isCompactPhone ? 8 : 12) {
                            Text("🕹️ Move & ▼ Drop")
                            Text("•")
                            Text("⬆ Jump (×2)")
                            Text("•")
                            Text("Hold 🔨 Smash")
                            Text("•")
                            Text("Grab 🔥 Elements")
                        }
                        .font(.system(size: isCompactPhone ? 9.5 : 11, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, isCompactPhone ? 12 : 16)
                        .padding(.vertical, isCompactPhone ? 6 : 8)
                        .background(Color(hex: "#0D111E").opacity(0.86))
                        .overlay(Capsule().stroke(Color(hex: "#FFD166").opacity(0.75), lineWidth: 1.3))
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.5), radius: 8)
                        .onTapGesture {
                            dismissOnboarding()
                        }
                        .padding(.top, isCompactPhone ? 54 : 74)
                        Spacer()
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 5.5) {
                            dismissOnboarding()
                        }
                    }
                }

                // 3D Portrait K.O. Cut-In Banner (flashes striker's real Nano Banana portrait + battle cry!)
                if let cutIn = session.activeKOCutIn, session.snapshot.phase == .playing {
                    VStack {
                        Spacer()
                        HStack {
                            HStack(spacing: 9) {
                                FighterPreviewAvatar(
                                    palette: GameConstants.palettes[0],
                                    style: cutIn.strikerStyle,
                                    hammer: .maul,
                                    celebrating: true
                                )
                                .frame(width: isCompactPhone ? 42 : 52, height: isCompactPhone ? 42 : 52)
                                .shadow(color: Color(hex: "#FFD166").opacity(0.6), radius: 6)

                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text("💥 K.O. • \"\(cutIn.quip)\"")
                                        .font(.system(size: isCompactPhone ? 9.5 : 11, weight: .black, design: .rounded))
                                        .foregroundColor(Color(hex: "#FFD166"))
                                    Text("\(cutIn.strikerStyle.flag) \(cutIn.strikerName) smashed \(cutIn.victimName)!")
                                        .font(.system(size: isCompactPhone ? 10.5 : 12, weight: .heavy, design: .rounded))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color(hex: "#0D111E").opacity(0.92))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .stroke(
                                        LinearGradient(colors: [Color(hex: "#FFD166"), Color(hex: "#FF4D6D")], startPoint: .leading, endPoint: .trailing),
                                        lineWidth: 1.8
                                    )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .shadow(color: Color(hex: "#FF4D6D").opacity(0.45), radius: 12)
                            .padding(.leading, hPad)
                            Spacer()
                        }
                        Spacer()
                    }
                    .transition(.move(edge: .leading).combined(with: .opacity))
                    .allowsHitTesting(false)
                }

                // Training Dojo Quick Toolbar (spawn any of the 5 Elemental Weapons + 100% Rage on demand!)
                if session.snapshot.gameMode == .trainingDojo && session.snapshot.phase == .playing {
                    VStack {
                        HStack(spacing: 6) {
                            ForEach([
                                (PickupKind.goldAxe, "🔥"),
                                (.goldScimitar, "⚡"),
                                (.goldHalberd, "🌊"),
                                (.goldMace, "🌪️"),
                                (.goldHammer, "👑"),
                            ], id: \.0) { kind, emoji in
                                Button {
                                    session.spawnDojoWeapon(kind)
                                } label: {
                                    Text(emoji)
                                        .font(.system(size: isCompactPhone ? 13 : 15))
                                        .frame(width: isCompactPhone ? 30 : 34, height: isCompactPhone ? 28 : 32)
                                        .background(Color(hex: "#0D111E").opacity(0.84))
                                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: "#FFD166").opacity(0.5), lineWidth: 1.1))
                                        .clipShape(RoundedRectangle(cornerRadius: 9))
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                session.fillDojoRage()
                            } label: {
                                Text("⚡ 100% ULT")
                                    .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Color(hex: "#FFD166"))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, isCompactPhone ? 48 : 66)
                        Spacer()
                    }
                }

                // Quick Emote Reaction Bar (bottom-center safe area during live match!)
                if session.snapshot.phase == .playing,
                   let me = session.snapshot.fighters.first(where: { $0.id == session.localPlayerId }),
                   me.isAlive
                {
                    VStack {
                        Spacer()
                        HStack(spacing: isCompactPhone ? 6 : 8) {
                            ForEach(EmoteKind.allCases) { emote in
                                Button {
                                    session.triggerEmote(emote)
                                } label: {
                                    Text(emote.badgeIcon)
                                        .font(.system(size: isCompactPhone ? 13 : 15))
                                        .frame(width: isCompactPhone ? 28 : 34, height: isCompactPhone ? 28 : 34)
                                        .background(Color(hex: "#0D111E").opacity(0.62))
                                        .overlay(Circle().stroke(Color(hex: "#FFD166").opacity(0.38), lineWidth: 1))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.28))
                        .clipShape(Capsule())
                        .padding(.bottom, isCompactPhone ? 6 : 12)
                    }
                }

                // Slow-Mo Final K.O. Killcam Overlay (plays automatically before Top-3 Podium!)
                if session.isPlayingKillcam {
                    VStack {
                        HStack(spacing: 10) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color(hex: "#FF4D6D"))
                                    .frame(width: 8, height: 8)
                                Text("🎬 FINAL K.O. REPLAY • SLOW-MO")
                                    .font(.system(size: isCompactPhone ? 10.5 : 12.5, weight: .black, design: .rounded))
                                    .tracking(1.4)
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Color(hex: "#0D111E").opacity(0.86))
                            .overlay(Capsule().stroke(Color(hex: "#FF4D6D").opacity(0.75), lineWidth: 1.4))
                            .clipShape(Capsule())

                            Button {
                                session.skipKillcam()
                            } label: {
                                Text("Skip ⏭")
                                    .font(.system(size: isCompactPhone ? 10 : 11.5, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Color(hex: "#FFD166"))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, isCompactPhone ? 12 : 20)
                        Spacer()
                    }
                    .transition(.opacity)
                }

                // Animated Top-3 Champions Victory Podium Overlay (reveals after Slow-Mo Killcam!)
                if session.snapshot.phase == .roundOver && !session.isPlayingKillcam {
                    victoryPodiumOverlay(maxWidth: geo.size.width - 24, maxHeight: geo.size.height - 16, compact: isCompactPhone)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func dismissOnboarding() {
        UserDefaults.standard.set(true, forKey: "com.hammerbrawl.seenOnboarding.v1")
        withAnimation(.easeOut(duration: 0.25)) {
            showOnboardingHint = false
        }
    }

    @MainActor
    private func shareVictoryCard(winnerName: String, heroStyle: FighterStyle, mapName: String, kos: Int, streak: Int) {
        let cardView = ZStack {
            LinearGradient(
                colors: [Color(hex: "#0D111E"), Color(hex: "#1E1B3A"), Color(hex: "#090B14")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 16) {
                HStack(spacing: 10) {
                    Image("HammerBrawlCrest")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Text("HAMMER BRAWL • VICTORY")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundColor(Color(hex: "#FFD166"))
                }

                if let portrait = UIImage(named: heroStyle.portraitAssetName) {
                    Image(uiImage: portrait)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 190, height: 190)
                        .clipShape(RoundedRectangle(cornerRadius: 28))
                        .overlay(RoundedRectangle(cornerRadius: 28).stroke(Color(hex: "#FFD166"), lineWidth: 4))
                }

                Text("\(heroStyle.flag) \(winnerName.uppercased())")
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .foregroundColor(.white)

                Text("\"\(heroStyle.koQuip)\" • \(mapName)")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(Color(hex: "#FFD166"))

                HStack(spacing: 16) {
                    Text("💥 \(kos) KOs")
                    Text("🔥 \(max(1, streak)) Streak")
                    Text("🔨 \(heroStyle.signatureHammer.name)")
                }
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.9))
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.10))
                .clipShape(Capsule())

                Text("hammer-brawl.vercel.app")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(hex: "#64DFDF"))
            }
            .padding(32)
        }
        .frame(width: 540, height: 540)

        let renderer = ImageRenderer(content: cardView)
        renderer.scale = 2.0
        var items: [Any] = ["🏆 \(winnerName) won on \(mapName) in Hammer Brawl! Play now: https://hammer-brawl.vercel.app"]
        if let image = renderer.uiImage {
            items.insert(image, at: 0)
        }

        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController ?? scene.windows.first?.rootViewController
        else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
        activity.popoverPresentationController?.sourceView = top.view
        activity.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        top.present(activity, animated: true)
    }

    private func fighterCard(_ fighter: FighterState, compact: Bool = false) -> some View {
        let isLocal = fighter.id == session.localPlayerId
        return VStack(alignment: .leading, spacing: compact ? 3 : 4) {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color(hex: fighter.palette.bodyHex))
                    .frame(width: 7.5, height: 7.5)

                Text("\(fighter.fighterStyle.flag) \(fighter.name)")
                    .font(.system(size: compact ? 9.5 : 10.5, weight: .heavy, design: .rounded))
                    .foregroundColor(fighter.isAlive ? .white : .gray)
                    .lineLimit(1)

                if isLocal {
                    Text(loc.t(.youBadge))
                        .font(.system(size: 7, weight: .black, design: .rounded))
                        .foregroundColor(.black)
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 1)
                        .background(Color(hex: "#FFD166"))
                        .clipShape(Capsule())
                }

                Spacer(minLength: 2)

                // Active elemental weapon & power-up badges
                if fighter.goldWeaponTimer > 0, let gw = fighter.activeGoldWeapon {
                    Text(gw.iconEmoji).font(.system(size: 9.5))
                }
                if fighter.magmaHammerTimer > 0 {
                    Text("🔥").font(.system(size: 9.5))
                }
                if fighter.quicksilverTimer > 0 {
                    Text("⚡").font(.system(size: 9.5))
                }

                if fighter.roundWins > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 8))
                        Text("\(fighter.roundWins)")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                    }
                    .foregroundColor(Color(hex: "#FFD166"))
                }
            }

            // 10-HP Segmented Meter
            HStack(spacing: 1.8) {
                ForEach(0..<fighter.maxHP, id: \.self) { idx in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(
                            idx < fighter.hp
                                ? (fighter.hp <= 2 ? Color(hex: "#FF4D6D") : Color(hex: fighter.palette.hammerHex))
                                : Color.white.opacity(0.14)
                        )
                        .frame(height: compact ? 5 : 6)
                }
            }

            // Golden Rage / Ultimate Charge Bar (shown cleanly on your local hero card!)
            if isLocal && fighter.isAlive {
                HStack(spacing: 4) {
                    Text(fighter.rage >= 100 ? "ULT READY!" : "RAGE")
                        .font(.system(size: 7, weight: .black, design: .rounded))
                        .foregroundColor(fighter.rage >= 100 ? Color(hex: fighter.fighterStyle.region.primaryHex) : .white.opacity(0.6))
                    GeometryReader { rGeo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: "#FFB703"), Color(hex: fighter.fighterStyle.region.primaryHex)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: rGeo.size.width * CGFloat(max(0, min(1, fighter.rage / 100.0))))
                        }
                    }
                    .frame(height: 3.5)
                }
            }
        }
        .padding(.horizontal, compact ? 7 : 8)
        .padding(.vertical, compact ? 4.5 : 6)
        .frame(width: compact ? 116 : 136)
        .background(Color.black.opacity(fighter.isAlive ? 0.65 : 0.35))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(
                    fighter.hp <= 2 && fighter.isAlive
                        ? Color(hex: "#FF4D6D")
                        : (isLocal ? Color(hex: "#FFD166").opacity(0.85) : Color.white.opacity(0.15)),
                    lineWidth: (isLocal || (fighter.hp <= 2 && fighter.isAlive)) ? 1.8 : 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .opacity(fighter.isAlive ? 1.0 : 0.58)
    }

    private func compactRivalChip(_ fighter: FighterState) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            HStack(spacing: 3) {
                Text("\(fighter.fighterStyle.flag)\(fighter.name)")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if fighter.goldWeaponTimer > 0 {
                    Text("✨").font(.system(size: 8))
                }
            }
            HStack(spacing: 1.5) {
                ForEach(0..<fighter.maxHP, id: \.self) { idx in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(idx < fighter.hp ? (fighter.hp <= 2 ? Color(hex: "#FF4D6D") : Color(hex: fighter.palette.hammerHex)) : Color.white.opacity(0.15))
                        .frame(width: 4.5, height: 3.5)
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.58))
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(fighter.goldWeaponTimer > 0 ? Color(hex: "#FFD166") : Color.white.opacity(0.14), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 7))
    }

    private func teamScoreBadge(team: TeamConfig, fighters: [FighterState], isMyTeam: Bool) -> some View {
        let alive = fighters.filter(\.isAlive).count
        let teamColor = Color(hex: team.colorHex)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Circle()
                    .fill(teamColor)
                    .frame(width: 9, height: 9)
                Text(team.name.uppercased())
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if isMyTeam {
                    Text(loc.t(.youBadge))
                        .font(.system(size: 7, weight: .black, design: .rounded))
                        .foregroundColor(.black)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(teamColor)
                        .clipShape(Capsule())
                }
            }
            HStack(spacing: 6) {
                Text("\(alive)/\(fighters.count) \(loc.t(.alive))")
                    .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                    .foregroundColor(alive > 0 ? teamColor : .gray)
                if team.roundWins > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "crown.fill").font(.system(size: 8))
                        Text("\(team.roundWins)").font(.system(size: 8.5, weight: .black, design: .rounded))
                    }
                    .foregroundColor(Color(hex: "#FFD166"))
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.black.opacity(alive > 0 ? 0.68 : 0.36))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(teamColor.opacity(isMyTeam ? 0.95 : 0.45), lineWidth: isMyTeam ? 1.8 : 1.1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .opacity(alive > 0 ? 1.0 : 0.55)
    }

    private func victoryPodiumOverlay(maxWidth: CGFloat, maxHeight: CGFloat, compact: Bool) -> some View {
        let isTeamBattle = session.snapshot.teamMode.isTeamBattle
        let isSeriesChampion = session.snapshot.seriesChampionId != nil || session.snapshot.seriesChampionTeamId != nil
        let winningTeam = session.snapshot.winnerTeamId.flatMap { tid in
            session.snapshot.teams.first(where: { $0.id == tid })
        }
        let winner = session.snapshot.fighters.first(where: { $0.id == session.snapshot.winnerId })
        let targetWins = session.snapshot.seriesMode.rawValue

        return ZStack(alignment: .bottom) {
            // Subtle bottom-weighted gradient so the zoomed-in spotlighted champion shines in the upper-center!
            LinearGradient(
                colors: [.clear, Color.black.opacity(0.22), Color.black.opacity(0.68)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: compact ? 8 : 12) {
                    HStack(spacing: 8) {
                        Image("HammerBrawlCrest")
                            .resizable()
                            .scaledToFill()
                            .frame(width: compact ? 24 : 30, height: compact ? 24 : 30)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(hex: "#FFD166"), lineWidth: 1.2))
                        Image(systemName: isSeriesChampion ? "crown.fill" : "trophy.fill")
                            .font(.system(size: compact ? 18 : 22))
                            .foregroundColor(Color(hex: "#FFD166"))
                        Text(
                            isTeamBattle
                                ? (isSeriesChampion ? loc.t(.teamChampions) : loc.t(.winningSquad))
                                : (isSeriesChampion ? loc.t(.seriesChampion) : loc.t(.lastStanding))
                        )
                        .font(.system(size: compact ? 10.5 : 12.5, weight: .heavy, design: .rounded))
                        .tracking(compact ? 1.5 : 2.5)
                        .foregroundColor(Color(hex: "#FFD166"))
                        .lineLimit(1)
                    }

                    // Animated Winner Emblem(s)
                    HStack(spacing: compact ? 10 : 14) {
                        if isTeamBattle, let wt = winningTeam {
                            let squad = session.snapshot.fighters.filter { $0.teamId == wt.id }
                            HStack(spacing: -8) {
                                ForEach(squad.prefix(3)) { member in
                                    FighterPreviewAvatar(
                                        palette: member.palette,
                                        style: member.fighterStyle,
                                        hammer: member.hammerStyle,
                                        celebrating: true
                                    )
                                    .frame(width: compact ? 44 : 58, height: compact ? 44 : 58)
                                }
                            }
                        } else if let w = winner {
                            FighterPreviewAvatar(
                                palette: w.palette,
                                style: w.fighterStyle,
                                hammer: w.hammerStyle,
                                celebrating: true
                            )
                            .frame(width: compact ? 50 : 68, height: compact ? 50 : 68)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(session.snapshot.winnerName ?? "Draw")
                                .font(.system(size: compact ? 24 : 32, weight: .black, design: .rounded))
                                .foregroundColor(winningTeam.map { Color(hex: $0.colorHex) } ?? .white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)

                            let currentWins = isTeamBattle ? (winningTeam?.roundWins ?? 0) : (winner?.roundWins ?? 0)
                            if targetWins > 1 {
                                HStack(spacing: 4) {
                                    ForEach(0..<targetWins, id: \.self) { idx in
                                        Image(systemName: idx < currentWins ? "crown.fill" : "crown")
                                            .font(.system(size: compact ? 11 : 13))
                                            .foregroundColor(idx < currentWins ? Color(hex: "#FFD166") : .white.opacity(0.25))
                                    }
                                    Text("\(currentWins)/\(targetWins) WINS")
                                        .font(.system(size: compact ? 9.5 : 11, weight: .heavy, design: .rounded))
                                        .foregroundColor(.white.opacity(0.75))
                                        .padding(.leading, 4)
                                }
                            }
                        }
                    }

                    // Top-3 Animated Champions Podium (Gold #1 center, Silver #2 left, Bronze #3 right!)
                    if !isTeamBattle && session.snapshot.podium.count >= 2 {
                        let p1 = session.snapshot.podium.first(where: { $0.rank == 1 })
                        let p2 = session.snapshot.podium.first(where: { $0.rank == 2 })
                        let p3 = session.snapshot.podium.first(where: { $0.rank == 3 })
                        HStack(alignment: .bottom, spacing: compact ? 8 : 14) {
                            if let second = p2 {
                                podiumStep(entry: second, height: compact ? 34 : 46, medal: "🥈", accentHex: "#CBD5E1", compact: compact)
                            }
                            if let first = p1 {
                                podiumStep(entry: first, height: compact ? 52 : 68, medal: "🥇", accentHex: "#FFD166", compact: compact)
                            }
                            if let third = p3 {
                                podiumStep(entry: third, height: compact ? 24 : 34, medal: "🥉", accentHex: "#CD7F32", compact: compact)
                            }
                        }
                        .padding(.top, 2)
                    }

                    // Match MVP Awards (Most KOs, Ultimate Master, Parry Master, Untouchable)
                    if !session.snapshot.awards.isEmpty {
                        HStack(spacing: compact ? 6 : 8) {
                            ForEach(session.snapshot.awards) { award in
                                HStack(spacing: 5) {
                                    Image(systemName: award.icon)
                                        .font(.system(size: compact ? 10 : 11.5, weight: .black))
                                        .foregroundColor(Color(hex: award.accentHex))
                                    VStack(alignment: .leading, spacing: 0.5) {
                                        Text(award.title.uppercased())
                                            .font(.system(size: compact ? 7.5 : 8.5, weight: .black, design: .rounded))
                                            .foregroundColor(Color(hex: award.accentHex))
                                        Text("\(award.winnerStyle.flag) \(award.winnerName) • \(award.detail)")
                                            .font(.system(size: compact ? 8.5 : 9.5, weight: .bold, design: .rounded))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color(hex: award.accentHex).opacity(0.14))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: award.accentHex).opacity(0.55), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }

                    // Free Skill Progression: Hero Mastery XP Bar & Rank-Up Badge!
                    if let mastery = PlayerStatsManager.shared.lastMasteryUpdate {
                        let progress = PlayerStatsManager.shared.nextTierProgress(for: mastery.hero)
                        HStack(spacing: 9) {
                            Text("\(mastery.tier.badgeEmoji) \(mastery.hero.flag) \(mastery.tier.title.uppercased())")
                                .font(.system(size: compact ? 9 : 10, weight: .black, design: .rounded))
                                .foregroundColor(Color(hex: mastery.tier.accentHex))
                            GeometryReader { mGeo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.14))
                                    Capsule()
                                        .fill(Color(hex: mastery.tier.accentHex))
                                        .frame(width: mGeo.size.width * CGFloat(progress))
                                }
                            }
                            .frame(width: compact ? 90 : 120, height: 6)
                            Text("+\(mastery.gainedXP) XP" + (mastery.leveledUp ? " • RANK UP!" : ""))
                                .font(.system(size: compact ? 9 : 10, weight: .black, design: .rounded))
                                .foregroundColor(mastery.leveledUp ? Color(hex: "#FFD166") : .white.opacity(0.85))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.07))
                        .overlay(Capsule().stroke(Color(hex: mastery.tier.accentHex).opacity(0.55), lineWidth: 1))
                        .clipShape(Capsule())
                    }

                    // Match Stats Scoreboard (Scrollable so up to 9 fighters fit cleanly!)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(session.snapshot.fighters) { f in
                                let fTeam = session.snapshot.team(for: f)
                                let isWinnerHighlight = isTeamBattle
                                    ? (f.teamId != nil && f.teamId == session.snapshot.winnerTeamId)
                                    : (f.id == session.snapshot.winnerId)
                                VStack(spacing: 3) {
                                    HStack(spacing: 4) {
                                        if let ft = fTeam {
                                            Circle().fill(Color(hex: ft.colorHex)).frame(width: 7, height: 7)
                                        }
                                        Text("\(f.fighterStyle.flag) \(f.name)")
                                            .font(.system(size: 11, weight: .bold, design: .rounded))
                                            .foregroundColor(fTeam.map { Color(hex: $0.colorHex) } ?? Color(hex: f.palette.trimHex))
                                            .lineLimit(1)
                                    }
                                    if let ft = fTeam {
                                        Text(ft.name)
                                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                            .foregroundColor(.white.opacity(0.8))
                                    } else {
                                        Text("Wins: \(f.roundWins)/\(targetWins)")
                                            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                                            .foregroundColor(Color(hex: "#FFD166"))
                                    }
                                    Text("Hits \(f.hitsLanded) • KOs \(f.eliminations)")
                                        .font(.system(size: 9, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.72))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, compact ? 6 : 8)
                                .background(
                                    isWinnerHighlight
                                        ? Color(hex: "#FFB703").opacity(0.18)
                                        : Color.white.opacity(0.07)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(
                                            isWinnerHighlight
                                                ? Color(hex: "#FFB703").opacity(0.7)
                                                : Color.white.opacity(0.1),
                                            lineWidth: 1.2
                                        )
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                    .frame(maxWidth: min(620, maxWidth - 28))

                    // Between-Round Custom Stage Mutator Draft (First to 3 / First to 5 series!)
                    if session.isHost && !session.snapshot.mutatorDraftChoices.isEmpty && !isSeriesChampion {
                        VStack(spacing: 5) {
                            Text("🎲 NEXT ROUND MUTATOR DRAFT (OPTIONAL)")
                                .font(.system(size: compact ? 8.5 : 9.5, weight: .black, design: .rounded))
                                .tracking(1.2)
                                .foregroundColor(Color(hex: "#FFD166"))

                            HStack(spacing: compact ? 6 : 8) {
                                ForEach(session.snapshot.mutatorDraftChoices) { mutator in
                                    let selected = session.snapshot.activeMutator == mutator
                                    let accent = Color(hex: mutator.accentHex)
                                    Button {
                                        session.selectRoundMutator(mutator)
                                    } label: {
                                        VStack(spacing: 2) {
                                            Text("\(mutator.emoji) \(mutator.title)")
                                                .font(.system(size: compact ? 9.5 : 11, weight: .black, design: .rounded))
                                                .foregroundColor(selected ? .black : .white)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.75)
                                            Text(mutator.subtitle)
                                                .font(.system(size: compact ? 7.5 : 8.5, weight: .semibold, design: .rounded))
                                                .foregroundColor(selected ? .black.opacity(0.8) : .white.opacity(0.72))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.72)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, compact ? 5 : 7)
                                        .background(selected ? accent : accent.opacity(0.16))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(selected ? 1.0 : 0.6), lineWidth: selected ? 2 : 1.2))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .frame(maxWidth: min(560, maxWidth - 28))
                        }
                    }

                    HStack(spacing: 10) {
                        if let tourney = session.activeTournament, tourney.champion == nil, let nextMatch = tourney.currentMatch {
                            Button {
                                session.launchNextTournamentMatch()
                            } label: {
                                Label("🏆 \(nextMatch.roundName.uppercased())", systemImage: "trophy.fill")
                                    .font(.system(size: compact ? 13 : 14.5, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, compact ? 16 : 22)
                                    .padding(.vertical, compact ? 9 : 11)
                                    .background(Color(hex: "#FFD166"))
                                    .clipShape(Capsule())
                            }
                        } else if session.isHost {
                            Button {
                                session.startNextRound()
                            } label: {
                                let arcadeWon = session.snapshot.gameMode == .arcadeLadder && session.snapshot.winnerId == session.localPlayerId
                                let nextLabel: String = {
                                    if session.activeTournament?.champion != nil { return "NEW BRACKET" }
                                    if session.snapshot.gameMode == .arcadeLadder {
                                        if arcadeWon && session.snapshot.arcadeStage < 5 { return "STAGE \(session.snapshot.arcadeStage + 1)/5" }
                                        if arcadeWon { return "NEW LADDER" }
                                        return "RETRY STAGE \(session.snapshot.arcadeStage)"
                                    }
                                    return isSeriesChampion ? loc.t(.newSeries) : loc.t(.nextRound)
                                }()
                                Label(
                                    nextLabel,
                                    systemImage: arcadeWon ? "arrow.right.circle.fill" : "arrow.clockwise"
                                )
                                .font(.system(size: compact ? 13.5 : 15, weight: .black, design: .rounded))
                                .foregroundColor(.black)
                                .padding(.horizontal, compact ? 18 : 24)
                                .padding(.vertical, compact ? 9 : 11)
                                .background(Color(hex: "#FFB703"))
                                .clipShape(Capsule())
                            }

                            if session.snapshot.gameMode != .arcadeLadder && session.activeTournament == nil {
                                Button {
                                    session.startNextRoundRandomWorld()
                                } label: {
                                    Label("Random Map", systemImage: "shuffle")
                                        .font(.system(size: compact ? 12 : 13.5, weight: .black, design: .rounded))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, compact ? 13 : 16)
                                        .padding(.vertical, compact ? 9 : 11)
                                        .background(Color(hex: "#A855F7").opacity(0.85))
                                        .clipShape(Capsule())
                                }
                            }
                        } else {
                            Text(loc.t(.waitingHostShort))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundColor(.white.opacity(0.75))
                        }

                        if session.hasReplayAvailable {
                            Button {
                                session.replayFinalKillcam()
                            } label: {
                                Label("Replay K.O.", systemImage: "film.fill")
                                    .font(.system(size: compact ? 11.5 : 13, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, compact ? 12 : 15)
                                    .padding(.vertical, compact ? 9 : 11)
                                    .background(Color(hex: "#FF4D6D").opacity(0.88))
                                    .clipShape(Capsule())
                            }
                        }

                        Button {
                            shareVictoryCard(
                                winnerName: session.snapshot.winnerName ?? session.playerName,
                                heroStyle: winner?.fighterStyle ?? session.localStyle,
                                mapName: session.snapshot.mapId.map.name,
                                kos: winner?.eliminations ?? 0,
                                streak: PlayerStatsManager.shared.stats.currentWinStreak
                            )
                        } label: {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .font(.system(size: compact ? 12 : 13.5, weight: .black, design: .rounded))
                                .foregroundColor(.black)
                                .padding(.horizontal, compact ? 13 : 16)
                                .padding(.vertical, compact ? 9 : 11)
                                .background(Color(hex: "#64DFDF"))
                                .clipShape(Capsule())
                        }

                        Button {
                            session.returnToLobby()
                        } label: {
                            Text(loc.t(.lobbyButton))
                                .font(.system(size: compact ? 13 : 14, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, compact ? 16 : 18)
                                .padding(.vertical, compact ? 9 : 11)
                                .background(Color.white.opacity(0.16))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(compact ? 14 : 22)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color(hex: "#141926").opacity(0.95))
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(Color(hex: "#FFB703").opacity(0.7), lineWidth: 2)
            )
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .frame(maxWidth: min(660, maxWidth), maxHeight: maxHeight)
            .fixedSize(horizontal: false, vertical: !compact)
        }
    }

    private func podiumStep(entry: PodiumEntry, height: CGFloat, medal: String, accentHex: String, compact: Bool) -> some View {
        let accent = Color(hex: accentHex)
        return VStack(spacing: 4) {
            FighterPreviewAvatar(
                palette: GameConstants.palettes[entry.rank % GameConstants.palettes.count],
                style: entry.style,
                hammer: .maul,
                celebrating: entry.isWinner
            )
            .frame(width: entry.isWinner ? (compact ? 46 : 58) : (compact ? 36 : 44), height: entry.isWinner ? (compact ? 46 : 58) : (compact ? 36 : 44))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent, lineWidth: entry.isWinner ? 2 : 1.2))

            Text("\(entry.style.flag) \(entry.name)")
                .font(.system(size: compact ? 9.5 : 11, weight: .black, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)

            VStack(spacing: 1) {
                Text(medal)
                    .font(.system(size: compact ? 13 : 16))
                Text("\(entry.eliminations) KOs")
                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                    .foregroundColor(.black.opacity(0.8))
            }
            .frame(width: entry.isWinner ? (compact ? 84 : 104) : (compact ? 68 : 84), height: height)
            .background(
                LinearGradient(
                    colors: [accent, accent.opacity(0.65)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}

/// War Room & Podium Realistic Stylized Hero Portrait:
/// Uses bespoke Nano Banana 3D portraits (`Portrait<Style>`) when bundled,
/// with an upgraded high-craft layered studio bust portrait + matching signature hammer fallback
/// so every one of the 22 Arabian fighters looks cohesive, lifelike, and heroic!
public struct FighterPreviewAvatar: View {
    let palette: GameConstants.FighterPalette
    let style: FighterStyle
    let hammer: HammerStyle
    var celebrating: Bool = false

    @State private var bounce = false

    private var sigHammer: SignatureHammerSpec { style.signatureHammer }

    public var body: some View {
        let portraitImg = UIImage(named: style.portraitAssetName)
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let corner = s * 0.24
            ZStack(alignment: .bottomTrailing) {
                if let uiImg = portraitImg {
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(width: s, height: s)
                        .scaleEffect(bounce ? 1.07 : 1.02)
                        .clipped()
                } else {
                    realisticLayeredStudioPortrait(size: s)
                }

                // Subtle bottom vignette + warm gold studio rim
                LinearGradient(
                    colors: [.clear, .clear, Color.black.opacity(0.45)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Outfit-matched Signature Hammer mini-emblem in bottom-right corner
                ZStack {
                    Circle()
                        .fill(Color(hex: sigHammer.headHex))
                        .overlay(Circle().stroke(Color(hex: sigHammer.trimHex), lineWidth: 1.2))
                    Image(systemName: "hammer.fill")
                        .font(.system(size: max(7, s * 0.20), weight: .black))
                        .foregroundColor(Color(hex: sigHammer.trimHex))
                        .rotationEffect(.degrees(bounce ? -24 : -10))
                }
                .frame(width: max(13, s * 0.34), height: max(13, s * 0.34))
                .shadow(color: Color.black.opacity(0.75), radius: 2)
                .padding(2)
            }
            .frame(width: s, height: s)
            .clipShape(RoundedRectangle(cornerRadius: corner))
            .overlay(
                RoundedRectangle(cornerRadius: corner)
                    .stroke(
                        LinearGradient(
                            colors: [Color(hex: sigHammer.trimHex), Color(hex: sigHammer.accentHex).opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
            )
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear {
            guard celebrating else { return }
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
                bounce = true
            }
        }
    }

    private func realisticLayeredStudioPortrait(size s: CGFloat) -> some View {
        let scale = s / 56.0
        return ZStack {
            // Dramatic Obsidian + Warm Molten-Gold Studio Bokeh Backdrop (matches Nano Banana portraits!)
            RadialGradient(
                colors: [
                    Color(hex: sigHammer.trimHex).opacity(0.32),
                    Color(hex: "#161B2E"),
                    Color(hex: "#090C16"),
                ],
                center: UnitPoint(x: 0.5, y: 0.36),
                startRadius: 2,
                endRadius: s * 0.72
            )

            // Signature Hammer resting diagonally behind hero's shoulder
            ZStack {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: sigHammer.shaftHex))
                    .frame(width: 4.5, height: 32)
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(hex: sigHammer.headHex))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(hex: sigHammer.trimHex), lineWidth: 1.4))
                    .frame(width: 15, height: 11)
                    .offset(y: -14)
            }
            .rotationEffect(.degrees(34))
            .offset(x: 13, y: -4)
            .scaleEffect(scale)

            // Layered Realistic Bust Silhouette (Shoulders + Drape + Neck + Sculpted Face + Headwear)
            VStack(spacing: -4) {
                headwearView
                    .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                    .zIndex(3)

                // Sculpted Warm-Shaded Head + Eyes + Beard/Mustache
                ZStack {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: skinHex), Color(hex: skinHex).opacity(0.82)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Capsule().stroke(Color(hex: sigHammer.trimHex).opacity(0.35), lineWidth: 0.8)
                        )
                        .frame(width: 18, height: 21)

                    // Sculpted beard jawline shadow
                    Circle()
                        .trim(from: 0.08, to: 0.42)
                        .stroke(Color(hex: "#1B120E").opacity(0.85), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                        .frame(width: 16, height: 16)
                        .offset(y: 2.5)

                    // Expressive warrior eyes & brows
                    HStack(spacing: 4.5) {
                        VStack(spacing: 1) {
                            Capsule().fill(Color(hex: "#1B120E")).frame(width: 4.5, height: 1.2).rotationEffect(.degrees(8))
                            Circle().fill(.white).frame(width: 3.4, height: 3.4)
                                .overlay(Circle().fill(Color(hex: "#141418")).frame(width: 1.9, height: 1.9))
                        }
                        VStack(spacing: 1) {
                            Capsule().fill(Color(hex: "#1B120E")).frame(width: 4.5, height: 1.2).rotationEffect(.degrees(-8))
                            Circle().fill(.white).frame(width: 3.4, height: 3.4)
                                .overlay(Circle().fill(Color(hex: "#141418")).frame(width: 1.9, height: 1.9))
                        }
                    }
                    .offset(x: 0.5, y: -1.5)

                    // Groomed mustache
                    Capsule()
                        .fill(Color(hex: "#1A120E"))
                        .frame(width: 9, height: 2.0)
                        .offset(x: 0.5, y: 4.0)
                }
                .zIndex(2)

                // Broad Heroic Shoulders & Layered Traditional Attire
                outfitBodyView
                    .scaleEffect(x: 1.38, y: 1.25)
                    .shadow(color: .black.opacity(0.55), radius: 3, y: 2)
                    .zIndex(1)
            }
            .offset(x: -1, y: bounce ? 1 : 4)
            .scaleEffect(scale)
        }
    }

    @ViewBuilder
    private var headwearView: some View {
        switch style {
        case .saudi, .bahraini, .jordanian:
            // Red-and-white checkered Shimagh + black Agal
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: "#D62828"), lineWidth: 2))
                    .frame(width: 20, height: 9)
                Capsule()
                    .fill(Color.black)
                    .frame(width: 18, height: 3.5)
                    .offset(y: -2)
            }
        case .emirati, .kuwaiti, .qatari:
            // Pure white Gulf Ghutra + crisp black Agal
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: "#CBD5E1"), lineWidth: 1.4))
                    .frame(width: 20, height: 9)
                Capsule()
                    .fill(Color.black)
                    .frame(width: 18, height: 3.5)
                    .offset(y: -2)
            }
        case .syrian, .palestinian, .iraqi:
            // Black-and-white checkered Keffiyeh + Agal
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(hex: "#F8F9FA"))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: "#1F2937"), lineWidth: 1.8))
                    .frame(width: 20, height: 8.5)
                Capsule()
                    .fill(Color.black)
                    .overlay(Capsule().stroke(Color(hex: "#E9C46A").opacity(0.6), lineWidth: 0.8))
                    .frame(width: 18, height: 3.2)
                    .offset(y: -2)
            }
        case .sudanese:
            // Tall wrapped crisp white Imma turban
            VStack(spacing: -2) {
                Capsule().fill(Color(hex: "#F8FAFC")).overlay(Capsule().stroke(Color(hex: "#B8C4D4"), lineWidth: 1)).frame(width: 17, height: 6)
                Capsule().fill(Color.white).overlay(Capsule().stroke(Color(hex: "#CBD5E1"), lineWidth: 1)).frame(width: 21, height: 8)
            }
        case .omani:
            // Embroidered Omani Massar turban
            VStack(spacing: -2) {
                Capsule().fill(Color(hex: "#C59B27")).overlay(Capsule().stroke(Color(hex: "#7F1D1D"), lineWidth: 1)).frame(width: 17, height: 5.5)
                Capsule().fill(Color(hex: "#8B1E24")).overlay(Capsule().stroke(Color(hex: "#E9C46A"), lineWidth: 1)).frame(width: 20, height: 7)
            }
        case .yemeni:
            // Yemeni Mushaddah woven turban
            VStack(spacing: -2) {
                Capsule().fill(Color(hex: "#B91C1C")).overlay(Capsule().stroke(Color(hex: "#FDE68A"), lineWidth: 1)).frame(width: 17, height: 5.5)
                Capsule().fill(Color(hex: "#FFF7ED")).overlay(Capsule().stroke(Color(hex: "#B91C1C"), lineWidth: 1.1)).frame(width: 20, height: 7)
            }
        case .egyptian, .moroccan:
            // Classic crimson Tarboosh with black tassel
            ZStack {
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(Color(hex: style == .egyptian ? "#B91C1C" : "#D62828"))
                    .overlay(RoundedRectangle(cornerRadius: 2.5).stroke(Color(hex: style == .moroccan ? "#FFD166" : "#7F1D1D"), lineWidth: 1))
                    .frame(width: 14, height: 9.5)
                Rectangle()
                    .fill(Color.black)
                    .frame(width: 2, height: 7.5)
                    .offset(x: -7, y: 1)
            }
        case .tunisian, .libyan:
            // Rounded crimson Tunisian/Libyan Chechia cap
            ZStack {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(hex: style == .tunisian ? "#C1121F" : "#7F1D1D"))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: "#E9C46A").opacity(0.65), lineWidth: 0.9))
                    .frame(width: 16, height: 7.5)
                Rectangle()
                    .fill(Color.black)
                    .frame(width: 1.8, height: 6)
                    .offset(x: -8, y: 1)
            }
        case .lebanese:
            // Tall conical Mount Lebanon Labbadeh felt hat
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(hex: "#4B3621"))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: "#E9C46A"), lineWidth: 1))
                    .frame(width: 15, height: 11)
            }
        case .algerian, .mauritanian:
            // Wrapped Maghrebi/Saharan Hawli turban
            VStack(spacing: -2) {
                Capsule()
                    .fill(Color(hex: style == .algerian ? "#F8FAFC" : "#1D4ED8"))
                    .overlay(Capsule().stroke(Color(hex: "#E9C46A"), lineWidth: 0.9))
                    .frame(width: 17, height: 5.5)
                Capsule()
                    .fill(Color(hex: style == .algerian ? "#E2E8F0" : "#1E3A8A"))
                    .overlay(Capsule().stroke(Color(hex: "#CBD5E1"), lineWidth: 0.9))
                    .frame(width: 20, height: 7)
            }
        case .somali, .djiboutian, .comorian:
            // Embroidered Koofiyad / Kofia cap
            RoundedRectangle(cornerRadius: 3.5)
                .fill(Color(hex: style == .comorian ? "#FEF3C7" : (style == .somali ? "#E0F2FE" : "#ECFDF5")))
                .overlay(
                    RoundedRectangle(cornerRadius: 3.5)
                        .stroke(Color(hex: style == .comorian ? "#D97706" : (style == .somali ? "#0284C7" : "#059669")), lineWidth: 1.5)
                )
                .frame(width: 16, height: 7.5)
        }
    }

    @ViewBuilder
    private var outfitBodyView: some View {
        switch style {
        case .saudi, .emirati, .kuwaiti, .qatari, .bahraini:
            // Crisp white Gulf Thobe with regal Bisht cloak + gold trim
            let bishtHex: String = {
                switch style {
                case .saudi: return "#261C17"
                case .emirati: return "#1E293B"
                case .kuwaiti: return "#1E3A5F"
                case .qatari: return "#5B1325"
                default: return "#7C1D24"
                }
            }()
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color.white).frame(width: 22, height: 18)
                Rectangle().fill(Color(hex: bishtHex)).frame(width: 6.5, height: 18).offset(x: -8)
                Rectangle().fill(Color(hex: "#E6B800")).frame(width: 1.8, height: 18).offset(x: -4.8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .omani:
            // White Dishdasha with royal crimson & silver Khanjar sash
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color.white).frame(width: 22, height: 18)
                Rectangle().fill(Color(hex: "#991B1B")).frame(width: 22, height: 4).offset(y: 4)
                RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: "#E2E8F0")).frame(width: 7, height: 4.5).offset(y: 4)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .yemeni:
            // Yemeni white shirt, woven Ma'awis & curved gold Jambiya
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#FFFBEB")).frame(width: 22, height: 18)
                Rectangle().fill(Color(hex: "#334155")).frame(width: 22, height: 7).offset(y: 5.5)
                Rectangle().fill(Color(hex: "#15803D")).overlay(Rectangle().stroke(Color(hex: "#FACC15"), lineWidth: 0.9)).frame(width: 22, height: 4).offset(y: 1.5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .sudanese:
            // Crisp white Jalabiya + golden Sidiriya vest + ceremonial Shawl
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color.white).frame(width: 22, height: 18)
                RoundedRectangle(cornerRadius: 3).fill(Color(hex: "#C99A4B")).frame(width: 14, height: 12)
                Rectangle().fill(Color(hex: "#FFFDF5")).overlay(Rectangle().stroke(Color(hex: "#E6B800"), lineWidth: 0.8)).frame(width: 4, height: 22).rotationEffect(.degrees(-32))
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .egyptian:
            // Nile-blue Galabeya + crimson & gold sash
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#274C77")).frame(width: 22, height: 18)
                Rectangle().fill(Color(hex: "#E63946")).overlay(Rectangle().stroke(Color(hex: "#FFD166"), lineWidth: 0.8)).frame(width: 22, height: 4.5).offset(y: 2)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .syrian, .lebanese, .jordanian, .iraqi:
            // Embroidered Levantine/Mesopotamian vest + waist sash
            let vestHex: String = {
                switch style {
                case .syrian: return "#6B1D2F"
                case .lebanese: return "#166534"
                case .jordanian: return "#7F1D1D"
                default: return "#1E3A8A"
                }
            }()
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#FAF8F5")).frame(width: 22, height: 18)
                RoundedRectangle(cornerRadius: 3).fill(Color(hex: vestHex)).overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(hex: "#E9C46A"), lineWidth: 1)).frame(width: 15, height: 12)
                Rectangle().fill(Color(hex: "#C1121F")).frame(width: 22, height: 4).offset(y: 5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .palestinian:
            // Traditional Tatreez red-on-black embroidered tunic
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#18181B")).frame(width: 22, height: 18)
                Rectangle().fill(Color(hex: "#DC2626")).overlay(Rectangle().stroke(Color(hex: "#FACC15"), lineWidth: 0.7)).frame(width: 7, height: 16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .moroccan, .tunisian, .libyan:
            // Emerald/Burgundy/Indigo Djellaba or Jebba with gold Sfifa braid
            let robeHex: String = {
                switch style {
                case .moroccan: return "#0F6B5B"
                case .tunisian: return "#991B1B"
                default: return "#1E293B"
                }
            }()
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color(hex: robeHex)).overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: "#E9C46A"), lineWidth: 1)).frame(width: 22, height: 18)
                Rectangle().fill(Color(hex: "#FFD166")).frame(width: 3.5, height: 18)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .algerian:
            // Flowing cream wool Burnous cloak + crimson trim
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#F1ECE1")).overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: "#15803D"), lineWidth: 1.2)).frame(width: 22, height: 18)
                Rectangle().fill(Color(hex: "#B91C1C")).frame(width: 2.5, height: 18)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .mauritanian:
            // Flowing Saharan sky-blue Darraa robe with gold chest pocket
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#38BDF8")).overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: "#0284C7"), lineWidth: 1)).frame(width: 22, height: 18)
                RoundedRectangle(cornerRadius: 2).fill(Color(hex: "#FACC15")).frame(width: 8, height: 6).offset(y: -2)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))

        case .somali, .djiboutian, .comorian:
            // Crisp tunic + colorful patterned Macawiis wrap / Comorian Kanzu sash
            let wrapHex: String = {
                switch style {
                case .somali: return "#0284C7"
                case .djiboutian: return "#059669"
                default: return "#D97706"
                }
            }()
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color.white).frame(width: 22, height: 18)
                Rectangle().fill(Color(hex: wrapHex)).overlay(Rectangle().stroke(Color(hex: "#FDE047"), lineWidth: 0.9)).frame(width: 22, height: 8).offset(y: 5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))
        }
    }

    private var skinHex: String {
        switch style {
        case .saudi, .emirati, .kuwaiti, .qatari, .bahraini, .omani, .yemeni:
            return "#D8A47F"
        case .syrian, .lebanese, .palestinian, .jordanian, .iraqi:
            return "#E4B896"
        case .egyptian, .moroccan, .algerian, .tunisian, .libyan:
            return "#CE986C"
        case .sudanese, .mauritanian, .somali, .djiboutian, .comorian:
            return "#6F4128"
        }
    }

    private var hammerColor: Color {
        switch hammer {
        case .maul: return Color(hex: palette.hammerHex)
        case .magma: return Color(hex: "#FF6B35")
        case .rune: return Color(hex: "#64DFDF")
        case .anvil: return Color(hex: "#CBD5E1")
        }
    }
}

/// Real-time tactical mini-map radar showing all 6 tiers, up to 10 fighters,
/// and pulsing 24K Gold Weapon spawn beacons across the massive 2240×1320 arena.
public struct LiveArenaMiniMap: View {
    let map: ArenaMap
    let fighters: [FighterState]
    let pickups: [ArenaPickupState]
    var teamMode: TeamMode = .freeForAll
    var teams: [TeamConfig] = []
    let localPlayerId: String

    public var body: some View {
        let localTeamId = fighters.first(where: { $0.id == localPlayerId })?.teamId
        Canvas { ctx, size in
            let sx = size.width / map.width
            let sy = size.height / map.height

            // Dark translucent radar backdrop
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.black.opacity(0.62)))

            // Solid architecture
            for block in map.solids where block.kind != .border {
                let r = CGRect(
                    x: block.rect.x * sx,
                    y: size.height - (block.rect.y + block.rect.h) * sy,
                    width: max(1.2, block.rect.w * sx),
                    height: max(1.2, block.rect.h * sy)
                )
                ctx.fill(Path(r), with: .color(Color.white.opacity(0.32)))
            }

            // One-way grates
            for plat in map.oneWayPlatforms {
                let r = CGRect(
                    x: plat.rect.x * sx,
                    y: size.height - (plat.rect.y + plat.rect.h) * sy,
                    width: max(1.2, plat.rect.w * sx),
                    height: 1.2
                )
                ctx.fill(Path(r), with: .color(Color(hex: "#90E0EF").opacity(0.38)))
            }

            // Random Elemental Weapons & Power-Ups (color-matched elemental diamonds!)
            for pickup in pickups {
                let px = pickup.x * sx
                let py = size.height - pickup.y * sy
                var diamond = Path()
                let rad: CGFloat = pickup.kind.isGoldWeapon ? 4.0 : 2.8
                diamond.move(to: CGPoint(x: px, y: py - rad))
                diamond.addLine(to: CGPoint(x: px + rad, y: py))
                diamond.addLine(to: CGPoint(x: px, y: py + rad))
                diamond.addLine(to: CGPoint(x: px - rad, y: py))
                diamond.closeSubpath()
                let hex = pickup.kind.goldWeapon?.primaryHex ?? "#64DFDF"
                ctx.fill(diamond, with: .color(Color(hex: hex)))
            }

            // All living fighters (team-colored in Team Mode!)
            for fighter in fighters where fighter.isAlive {
                let fx = fighter.x * sx
                let fy = size.height - fighter.y * sy
                let isLocal = fighter.id == localPlayerId
                let teamColorHex: String? = teamMode.isTeamBattle
                    ? fighter.teamId.flatMap { tid in teams.first(where: { $0.id == tid })?.colorHex }
                    : nil
                let isAlly = teamMode.isTeamBattle && localTeamId != nil && fighter.teamId == localTeamId && !isLocal

                let rad: CGFloat = isLocal ? 3.8 : (isAlly ? 3.1 : 2.5)
                let dotRect = CGRect(x: fx - rad, y: fy - rad, width: rad * 2, height: rad * 2)
                let fillCol: Color = teamColorHex.map { Color(hex: $0) }
                    ?? (isLocal ? Color(hex: "#FFD166") : Color(hex: fighter.palette.bodyHex))
                ctx.fill(Path(ellipseIn: dotRect), with: .color(fillCol))
                if isLocal {
                    ctx.stroke(Path(ellipseIn: dotRect.insetBy(dx: -1.5, dy: -1.5)), with: .color(.white), lineWidth: 1.2)
                } else if isAlly {
                    ctx.stroke(Path(ellipseIn: dotRect.insetBy(dx: -1.2, dy: -1.2)), with: .color(Color(hex: "#FFF3B0").opacity(0.85)), lineWidth: 0.9)
                }
            }
        }
    }
}
