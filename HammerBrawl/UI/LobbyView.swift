import SwiftUI

/// Live Attract-Mode Title Screen + Polished 4-Player Lobby with Map Preview,
/// Series Mode Selector, and Fighter Helmet/Hammer Customization.
public struct MenuView: View {
    @ObservedObject var session: SessionController
    @ObservedObject private var loc = LocalizationManager.shared
    @State private var showOnlineSheet = false
    @State private var showFriendsSheet = false
    @State private var showStatsSheet = false
    @State private var showQuestsSheet = false
    @State private var showTournamentSheet = false
    @State private var keyArtPulse = false
    @State private var pendingSheetAction: (() -> Void)?

    public init(session: SessionController) {
        self.session = session
    }

    private var appVersionLabel: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.10"
        return "v\(short)"
    }

    public var body: some View {
        ZStack {
            // Full-Bleed Nano Banana Arabian Warriors Key Art Splash Screen (edge-to-edge behind Dynamic Island & home bar)
            GeometryReader { bg in
                ZStack {
                    Image("LobbyKeyArt")
                        .resizable()
                        .scaledToFill()
                        .frame(width: bg.size.width, height: bg.size.height)
                        .scaleEffect(keyArtPulse ? 1.07 : 1.01)
                        .clipped()

                    // Cinematic golden-obsidian framing gradient so the warriors shine at top & UI pops crisply below
                    LinearGradient(
                        colors: [
                            Color(hex: "#090B14").opacity(0.28),
                            Color(hex: "#090B14").opacity(0.45),
                            Color(hex: "#080A12").opacity(0.90),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    // Floating golden forge embers across the splash screen
                    LobbyAmbientParticles(accent: Color(hex: "#FFD166"), secondary: Color(hex: "#FF595E"))
                        .allowsHitTesting(false)
                }
                .frame(width: bg.size.width, height: bg.size.height)
                .clipped()
            }
            .ignoresSafeArea()

            // Foreground UI strictly respects Safe Area (Dynamic Island left/right, Notch, and Home Indicator!)
            GeometryReader { geo in
                let isCompactPhone = geo.size.height < 460 || geo.size.width < 760
                let leftMaxW: CGFloat = isCompactPhone ? min(345, geo.size.width * 0.48) : 395
                let rightMaxW: CGFloat = isCompactPhone ? min(335, geo.size.width * 0.47) : 370

                VStack(spacing: isCompactPhone ? 8 : 16) {
                    // 1. Dedicated Top Utility Bar — NEVER overlaps mode cards on any screen!
                    HStack(spacing: isCompactPhone ? 6 : 10) {
                        // Left: Game Center Status + Friends Quick Pill
                        HStack(spacing: 6) {
                            Circle()
                                .fill(session.gameCenter.isAuthenticated ? Color(hex: "#2EC4B6") : Color(hex: "#FFB703"))
                                .frame(width: 7.5, height: 7.5)
                            Text(session.gameCenter.isAuthenticated ? "GC: \(session.gameCenter.localDisplayName)" : "Game Center")
                                .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .bold, design: .rounded))
                                .foregroundColor(.white.opacity(0.92))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, isCompactPhone ? 9 : 11)
                        .padding(.vertical, isCompactPhone ? 5 : 6)
                        .background(.ultraThinMaterial.opacity(0.65))
                        .background(Color(hex: "#0D111E").opacity(0.76))
                        .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
                        .clipShape(Capsule())

                        Button {
                            session.refreshGameCenterFriends()
                            showFriendsSheet = true
                        } label: {
                            let onlineCount = session.gameCenter.friends.filter { $0.status != .offline }.count
                            HStack(spacing: 4.5) {
                                Image(systemName: "person.2.fill")
                                    .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .bold))
                                Text(onlineCount > 0 ? "\(loc.t(.friends)) (\(onlineCount))" : loc.t(.friends))
                                    .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .black, design: .rounded))
                            }
                            .foregroundColor(.black)
                            .padding(.horizontal, isCompactPhone ? 10 : 12)
                            .padding(.vertical, isCompactPhone ? 5 : 6)
                            .background(Color(hex: "#64DFDF"))
                            .clipShape(Capsule())
                            .shadow(color: Color(hex: "#64DFDF").opacity(0.35), radius: 6)
                        }

                        // Stats & Achievement Badges Button
                        Button {
                            showStatsSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "trophy.fill")
                                    .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .bold))
                                Text("\(PlayerStatsManager.shared.stats.totalWins)")
                                    .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .black, design: .rounded))
                            }
                            .foregroundColor(Color(hex: "#FFD166"))
                            .padding(.horizontal, isCompactPhone ? 9 : 11)
                            .padding(.vertical, isCompactPhone ? 5 : 6)
                            .background(Color(hex: "#0D111E").opacity(0.78))
                            .overlay(Capsule().stroke(Color(hex: "#FFD166").opacity(0.55), lineWidth: 1.1))
                            .clipShape(Capsule())
                        }

                        if let padName = session.controllerBridge.connectedControllerName {
                            HStack(spacing: 4) {
                                Image(systemName: "gamecontroller.fill")
                                    .font(.system(size: 9.5, weight: .bold))
                                if !isCompactPhone {
                                    Text(padName)
                                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                        .lineLimit(1)
                                }
                            }
                            .foregroundColor(Color(hex: "#10B981"))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color(hex: "#10B981").opacity(0.16))
                            .overlay(Capsule().stroke(Color(hex: "#10B981").opacity(0.45), lineWidth: 1))
                            .clipShape(Capsule())
                        }

                        Spacer(minLength: 8)

                        // Right: Language Switcher Pill + Live Version Badge (always clear & unobstructed!)
                        Menu {
                            ForEach(AppLanguage.allCases) { lang in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        loc.language = lang
                                    }
                                } label: {
                                    Label(
                                        "\(lang.flag) \(lang.nativeName)",
                                        systemImage: loc.language == lang ? "checkmark.circle.fill" : "globe"
                                    )
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(loc.language.flag)
                                    .font(.system(size: isCompactPhone ? 11 : 12.5))
                                Text(loc.language.nativeName)
                                    .font(.system(size: isCompactPhone ? 10 : 11, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8.5, weight: .black))
                                    .foregroundColor(Color(hex: "#FFD166"))
                            }
                            .padding(.horizontal, isCompactPhone ? 9 : 11)
                            .padding(.vertical, isCompactPhone ? 5 : 6)
                            .background(.ultraThinMaterial.opacity(0.68))
                            .background(Color(hex: "#0D111E").opacity(0.78))
                            .overlay(Capsule().stroke(Color(hex: "#FFD166").opacity(0.50), lineWidth: 1.1))
                            .clipShape(Capsule())
                        }

                        Text(appVersionLabel)
                            .font(.system(size: isCompactPhone ? 10 : 11, weight: .black, design: .monospaced))
                            .foregroundColor(Color(hex: "#FFD166").opacity(0.95))
                            .padding(.horizontal, isCompactPhone ? 9 : 11)
                            .padding(.vertical, isCompactPhone ? 5 : 6)
                            .background(.ultraThinMaterial.opacity(0.62))
                            .background(Color(hex: "#0D111E").opacity(0.76))
                            .overlay(Capsule().stroke(Color(hex: "#FFD166").opacity(0.38), lineWidth: 1))
                            .clipShape(Capsule())
                    }

                    Spacer(minLength: 0)

                    // 2. Balanced Studio Two-Column Main Stage (tightly fitted cards — zero wasted space!)
                    HStack(alignment: .center, spacing: isCompactPhone ? 12 : 22) {
                        // Left Hero Emblem & Compact Profile Card (hugs its content naturally!)
                        VStack(alignment: .leading, spacing: isCompactPhone ? 9 : 13) {
                            HStack(spacing: isCompactPhone ? 10 : 14) {
                                Image("HammerBrawlCrest")
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: isCompactPhone ? 46 : 64, height: isCompactPhone ? 46 : 64)
                                    .clipShape(RoundedRectangle(cornerRadius: isCompactPhone ? 12 : 16))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: isCompactPhone ? 12 : 16)
                                            .stroke(
                                                LinearGradient(
                                                    colors: [Color(hex: "#FFF8DC"), Color(hex: "#FFB703"), Color(hex: "#E63946")],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                ),
                                                lineWidth: isCompactPhone ? 1.8 : 2.2
                                            )
                                    )
                                    .shadow(color: Color(hex: "#FFB703").opacity(0.60), radius: isCompactPhone ? 8 : 14)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(loc.t(.appTitle))
                                        .font(.system(size: isCompactPhone ? 21 : 29, weight: .black, design: .rounded))
                                        .foregroundStyle(
                                            LinearGradient(
                                                colors: [.white, Color(hex: "#FFF3B0"), Color(hex: "#FFB703")],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                        .shadow(color: .black.opacity(0.85), radius: 5, y: 2)
                                    Text(loc.t(.menuTagline))
                                        .font(.system(size: isCompactPhone ? 8 : 9.5, weight: .black, design: .rounded))
                                        .tracking(isCompactPhone ? 0.6 : 1.1)
                                        .foregroundColor(Color(hex: "#FFD166"))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                            }

                            if !isCompactPhone {
                                Text(loc.t(.menuDescription))
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundColor(.white.opacity(0.86))
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            // Crisp Feature Pills Row
                            HStack(spacing: isCompactPhone ? 5 : 6.5) {
                                rulePill(icon: "person.3.fill", text: loc.t(.pill9P), compact: isCompactPhone)
                                rulePill(icon: "flag.2.crossed.fill", text: loc.t(.pill3Teams), compact: isCompactPhone)
                                rulePill(icon: "flame.fill", text: loc.t(.pillElemental), compact: isCompactPhone)
                                rulePill(icon: "heart.fill", text: "10 HP", compact: isCompactPhone)
                            }

                            Rectangle()
                                .fill(Color.white.opacity(0.10))
                                .frame(height: 1)

                            // Active Warrior Portrait + Fighter Name Input (compact, alive, zero dead space!)
                            HStack(spacing: isCompactPhone ? 9 : 12) {
                                FighterPreviewAvatar(
                                    palette: GameConstants.palettes[0],
                                    style: session.localStyle,
                                    hammer: session.localHammer,
                                    celebrating: true
                                )
                                .frame(width: isCompactPhone ? 46 : 54, height: isCompactPhone ? 46 : 54)
                                .shadow(color: Color(hex: session.localStyle.signatureHammer.trimHex).opacity(0.45), radius: 7)

                                VStack(alignment: .leading, spacing: 3.5) {
                                    HStack(spacing: 5) {
                                        Text(loc.t(.fighterNameLabel))
                                            .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                                            .tracking(1.3)
                                            .foregroundColor(.white.opacity(0.62))
                                        Spacer(minLength: 4)
                                        Text("\(session.localStyle.flag) \(session.localStyle.signatureHammer.name)")
                                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                            .foregroundColor(Color(hex: session.localStyle.signatureHammer.trimHex))
                                            .lineLimit(1)
                                    }

                                    TextField(loc.t(.fighterNamePlaceholder), text: $session.playerName)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: isCompactPhone ? 13.5 : 15, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, isCompactPhone ? 6.5 : 8.5)
                                        .background(Color.black.opacity(0.55))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(Color(hex: "#FFD166").opacity(0.42), lineWidth: 1.1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }

                            // Compact 3-Pill Quick Bar: Training Dojo • Daily Challenge • Quests & Titles
                            HStack(spacing: 6) {
                                Button {
                                    session.startTrainingDojo()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "target")
                                            .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .black))
                                        Text("Dojo")
                                            .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .black, design: .rounded))
                                            .lineLimit(1)
                                    }
                                    .foregroundColor(Color(hex: "#64DFDF"))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, isCompactPhone ? 6 : 7.5)
                                    .background(Color(hex: "#64DFDF").opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "#64DFDF").opacity(0.45), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }

                                Button {
                                    session.startDailyChallenge()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "bolt.circle.fill")
                                            .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .black))
                                        Text("Daily: \(DailyChallengeSpec.today().title)")
                                            .font(.system(size: isCompactPhone ? 8.5 : 10, weight: .black, design: .rounded))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.7)
                                    }
                                    .foregroundColor(Color(hex: "#FFD166"))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, isCompactPhone ? 6 : 7.5)
                                    .background(Color(hex: "#FFD166").opacity(0.16))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "#FFD166").opacity(0.55), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }

                                Button {
                                    showQuestsSheet = true
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "checklist")
                                            .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .black))
                                        Text("Quests")
                                            .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .black, design: .rounded))
                                            .lineLimit(1)
                                    }
                                    .foregroundColor(Color(hex: "#A855F7"))
                                    .padding(.horizontal, isCompactPhone ? 9 : 11)
                                    .padding(.vertical, isCompactPhone ? 6 : 7.5)
                                    .background(Color(hex: "#A855F7").opacity(0.16))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "#A855F7").opacity(0.55), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }

                            if let error = session.errorMessage {
                                HStack(spacing: 6) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text(error)
                                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundColor(Color(hex: "#FF9B85"))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color(hex: "#FF4D6D").opacity(0.16))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: "#FF4D6D").opacity(0.45), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                        }
                        .padding(isCompactPhone ? 13 : 18)
                        .background(.ultraThinMaterial.opacity(0.68))
                        .background(Color(hex: "#0D111E").opacity(0.78))
                        .overlay(
                            RoundedRectangle(cornerRadius: isCompactPhone ? 16 : 20)
                                .stroke(
                                    LinearGradient(
                                        colors: [Color(hex: "#FFD166").opacity(0.68), Color.white.opacity(0.14)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.4
                                )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: isCompactPhone ? 16 : 20))
                        .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                        .frame(maxWidth: leftMaxW)
                        .fixedSize(horizontal: false, vertical: true)

                        // Right Column: Mode Launch Cards (clean stack — never collides with Top Bar!)
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: isCompactPhone ? 6.5 : 9) {
                                if let saved = session.gameCenter.savedReconnectSession, saved.isStillValid {
                                    modeButton(
                                        title: session.gameCenter.isReconnecting ? loc.t(.reconnectingTitle) : loc.t(.reconnectTitle),
                                        subtitle: "Room \(saved.roomCode)",
                                        icon: "arrow.triangle.2.circlepath.circle.fill",
                                        accent: Color(hex: "#FF4D6D"),
                                        compact: isCompactPhone
                                    ) {
                                        session.reconnectToLastOnlineMatch()
                                    }
                                }

                                modeButton(
                                    title: loc.t(.onlineGameCenter),
                                    subtitle: loc.t(.onlineGameCenterSub),
                                    icon: "globe.americas.fill",
                                    accent: Color(hex: "#A855F7"),
                                    compact: isCompactPhone
                                ) {
                                    showOnlineSheet = true
                                }

                                modeButton(
                                    title: loc.t(.hostNearby),
                                    subtitle: loc.t(.hostNearbySub),
                                    icon: "antenna.radiowaves.left.and.right",
                                    accent: Color(hex: "#FFB703"),
                                    compact: isCompactPhone
                                ) {
                                    session.startHostingNearby()
                                }

                                modeButton(
                                    title: loc.t(.joinNearby),
                                    subtitle: loc.t(.joinNearbySub),
                                    icon: "wifi",
                                    accent: Color(hex: "#2A9DF4"),
                                    compact: isCompactPhone
                                ) {
                                    session.startJoiningNearby()
                                }

                                modeButton(
                                    title: loc.t(.soloBots),
                                    subtitle: loc.t(.soloBotsSub),
                                    icon: "cpu.fill",
                                    accent: Color(hex: "#2EC4B6"),
                                    compact: isCompactPhone
                                ) {
                                    session.startSoloVsBots()
                                }

                                modeButton(
                                    title: "ARCADE LADDER • 5 WORLDS",
                                    subtitle: "5-stage solo gauntlet vs escalating rivals & Stage-5 Shadow Boss",
                                    icon: "flame.circle.fill",
                                    accent: Color(hex: "#FF4D29"),
                                    compact: isCompactPhone
                                ) {
                                    session.startArcadeLadder()
                                }

                                modeButton(
                                    title: "TOURNAMENT BRACKET • 4P / 8P",
                                    subtitle: "Knockout Semis → Grand Final cup with Mastery XP & Trophy",
                                    icon: "trophy.circle.fill",
                                    accent: Color(hex: "#FFD166"),
                                    compact: isCompactPhone
                                ) {
                                    if session.activeTournament == nil {
                                        session.startTournamentBracket(size: 4)
                                    }
                                    showTournamentSheet = true
                                }

                                modeButton(
                                    title: "WAVE SURVIVAL • DESERT SIEGE",
                                    subtitle: "Defend against endless waves, Boss sieges every 3rd wave & co-op revives",
                                    icon: "shield.checkered",
                                    accent: Color(hex: "#10B981"),
                                    compact: isCompactPhone
                                ) {
                                    session.startWaveSurvival()
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(maxWidth: rightMaxW)
                        .frame(maxHeight: max(180, geo.size.height - (isCompactPhone ? 54 : 88)))
                        .fixedSize(horizontal: false, vertical: !isCompactPhone)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, isCompactPhone ? 12 : 24)
                .padding(.top, isCompactPhone ? 6 : 14)
                .padding(.bottom, isCompactPhone ? 8 : 18)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) {
                keyArtPulse = true
            }
        }
        .sheet(isPresented: $showOnlineSheet, onDismiss: {
            let action = pendingSheetAction
            pendingSheetAction = nil
            action?()
        }) {
            OnlineGameCenterSheet(
                session: session,
                openFriends: {
                    pendingSheetAction = { showFriendsSheet = true }
                    showOnlineSheet = false
                },
                runAfterDismiss: { action in
                    pendingSheetAction = action
                    showOnlineSheet = false
                }
            )
        }
        .sheet(isPresented: $showFriendsSheet, onDismiss: {
            let action = pendingSheetAction
            pendingSheetAction = nil
            action?()
        }) {
            FriendsStatusSheet(
                session: session,
                runAfterDismiss: { action in
                    pendingSheetAction = action
                    showFriendsSheet = false
                }
            )
        }
        .sheet(isPresented: $showStatsSheet) {
            PlayerStatsSheet()
        }
        .sheet(isPresented: $showQuestsSheet) {
            QuestsAndTitlesSheet(session: session)
        }
        .sheet(isPresented: $showTournamentSheet) {
            TournamentBracketSheet(session: session) {
                showTournamentSheet = false
                session.launchNextTournamentMatch()
            }
        }
    }

    private func rulePill(icon: String, text: String, compact: Bool = false) -> some View {
        HStack(spacing: compact ? 3.5 : 5) {
            Image(systemName: icon)
                .font(.system(size: compact ? 8.5 : 10, weight: .bold))
            Text(text)
                .font(.system(size: compact ? 9 : 10.5, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundColor(Color(hex: "#FFD166"))
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, compact ? 4 : 5)
        .background(Color(hex: "#FFD166").opacity(0.16))
        .overlay(Capsule().stroke(Color(hex: "#FFD166").opacity(0.28), lineWidth: 0.8))
        .clipShape(Capsule())
    }

    private func modeButton(
        title: String,
        subtitle: String,
        icon: String,
        accent: Color,
        compact: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: compact ? 10 : 13) {
                Image(systemName: icon)
                    .font(.system(size: compact ? 16 : 20, weight: .bold))
                    .foregroundColor(accent)
                    .frame(width: compact ? 34 : 42, height: compact ? 34 : 42)
                    .background(accent.opacity(0.18))
                    .overlay(RoundedRectangle(cornerRadius: compact ? 9 : 12).stroke(accent.opacity(0.35), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: compact ? 9 : 12))

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: compact ? 12 : 14, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(subtitle)
                        .font(.system(size: compact ? 9.5 : 11, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.76))
                        .lineLimit(2)
                        .minimumScaleFactor(0.84)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: compact ? 11 : 13, weight: .bold))
                    .foregroundColor(.white.opacity(0.55))
            }
            .padding(.horizontal, compact ? 11 : 14)
            .padding(.vertical, compact ? 8 : 12)
            .background(Color(hex: "#121725").opacity(0.86))
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 13 : 15)
                    .stroke(accent.opacity(0.58), lineWidth: 1.4)
            )
            .clipShape(RoundedRectangle(cornerRadius: compact ? 13 : 15))
            .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
        }
    }
}

public struct LobbyView: View {
    @ObservedObject var session: SessionController
    @ObservedObject private var loc = LocalizationManager.shared
    @State private var bgDrift = false
    @State private var pulseCTA = false
    @State private var showFriendsSheet = false
    @State private var pendingSheetAction: (() -> Void)?
    @State private var copiedCode = false
    @State private var worldDragOffset: CGFloat = 0
    @State private var worldSlideFromBottom = true

    public init(session: SessionController) {
        self.session = session
    }

    private var goldGradient: LinearGradient {
        LinearGradient(
            colors: [Color(hex: "#FFF3B0"), Color(hex: "#FFD166"), Color(hex: "#F59E0B")],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var menuCardBorder: LinearGradient {
        LinearGradient(
            colors: [Color(hex: "#FFD166").opacity(0.65), Color.white.opacity(0.14)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public var body: some View {
        let activeMap = session.selectedMapId.map
        ZStack {
            // 1. Full-Bleed Nano Banana 3D World Backdrop (edge-to-edge behind Dynamic Island & home bar)
            GeometryReader { bg in
                ZStack {
                    Image(activeMap.theme.backdropImageName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: bg.size.width, height: bg.size.height)
                        .scaleEffect(bgDrift ? 1.07 : 1.01)
                        .clipped()
                        .animation(.easeInOut(duration: 0.45), value: session.selectedMapId)

                    // Exact MenuView golden-obsidian framing vignette
                    LinearGradient(
                        colors: [
                            Color(hex: "#090B14").opacity(0.36),
                            Color(hex: "#090B14").opacity(0.56),
                            Color(hex: "#080A12").opacity(0.92),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    RadialGradient(
                        colors: [Color(hex: "#FFB703").opacity(0.16), .clear],
                        center: .topLeading,
                        startRadius: 24,
                        endRadius: 420
                    )

                    LobbyAmbientParticles(accent: Color(hex: "#FFD166"), secondary: Color(hex: "#FF595E"))
                        .allowsHitTesting(false)
                }
                .frame(width: bg.size.width, height: bg.size.height)
                .clipped()
            }
            .ignoresSafeArea()

            // 2. Main Menu-Matched 2-Card Glass Layout strictly inside Safe Area (100% clear of Dynamic Island & Home Bar!)
            GeometryReader { geo in
                let isCompactWidth = geo.size.width < 880
                let isPhoneWidth = geo.size.width < 720
                let isCompactHeight = geo.size.height < 520
                let rightColW: CGFloat = isPhoneWidth ? 228 : (isCompactWidth ? 264 : 320)
                let rosterColumns = isPhoneWidth ? 2 : 3

                VStack(spacing: isCompactHeight ? 8 : 14) {
                    lobbyHeader(compact: isCompactHeight || isPhoneWidth)

                    if !session.isHost && !session.isConnectedToHost {
                        Spacer(minLength: 0)
                        nearbyBrowserPanel
                        Spacer(minLength: 0)
                    } else {
                        HStack(alignment: .top, spacing: isCompactWidth ? 10 : 16) {
                            // LEFT OBSIDIAN GLASS CARD: Active Hero + 9-Slot Roster + Teams + Loadout
                            leftRosterAndLoadoutCard(compactHeight: isCompactHeight, rosterColumnCount: rosterColumns)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)

                            // RIGHT OBSIDIAN GLASS CARD: Arena Stage + Rules + START BRAWL CTA
                            rightArenaAndLaunchCard(compactHeight: isCompactHeight)
                                .frame(width: rightColW)
                                .frame(maxHeight: .infinity)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(.horizontal, isCompactWidth ? 10 : 22)
                .padding(.top, isCompactHeight ? 6 : 16)
                .padding(.bottom, isCompactHeight ? 6 : 18)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) {
                bgDrift = true
            }
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                pulseCTA = true
            }
        }
        .sheet(isPresented: $showFriendsSheet, onDismiss: {
            let action = pendingSheetAction
            pendingSheetAction = nil
            action?()
        }) {
            FriendsStatusSheet(
                session: session,
                runAfterDismiss: { action in
                    pendingSheetAction = action
                    showFriendsSheet = false
                }
            )
        }
    }

    // MARK: - Top Bar (Menu-Matched Emblem, Metallic Gold Title & Status Pills)

    private func lobbyHeader(compact: Bool) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            // Back to Menu pill
            Button {
                session.leaveToMenu()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: compact ? 10.5 : 11.5, weight: .black))
                    Text(loc.t(.menuBack))
                        .font(.system(size: compact ? 10.5 : 11.5, weight: .black, design: .rounded))
                        .tracking(1.0)
                }
                .foregroundColor(.white)
                .padding(.horizontal, compact ? 10 : 13)
                .padding(.vertical, compact ? 6 : 8)
                .background(.ultraThinMaterial.opacity(0.68))
                .background(Color(hex: "#0D111E").opacity(0.76))
                .overlay(Capsule().stroke(Color(hex: "#FFD166").opacity(0.42), lineWidth: 1.1))
                .clipShape(Capsule())
            }

            // Glowing HammerBrawlCrest + Metallic Gold Title (exact MenuView brand lockup)
            HStack(spacing: compact ? 8 : 11) {
                Image("HammerBrawlCrest")
                    .resizable()
                    .scaledToFill()
                    .frame(width: compact ? 30 : 40, height: compact ? 30 : 40)
                    .clipShape(RoundedRectangle(cornerRadius: compact ? 8 : 11))
                    .overlay(
                        RoundedRectangle(cornerRadius: compact ? 8 : 11)
                            .stroke(
                                LinearGradient(
                                    colors: [Color(hex: "#FFF8DC"), Color(hex: "#FFB703"), Color(hex: "#E63946")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: compact ? 1.4 : 1.8
                            )
                    )
                    .shadow(color: Color(hex: "#FFB703").opacity(0.55), radius: compact ? 6 : 10)

                VStack(alignment: .leading, spacing: 1) {
                    Text(lobbyTitle)
                        .font(.system(size: compact ? 16 : 21, weight: .black, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.white, Color(hex: "#FFF3B0"), Color(hex: "#FFB703")],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .shadow(color: .black.opacity(0.85), radius: 5, y: 2)

                    if let error = session.errorMessage {
                        Text(error)
                            .font(.system(size: compact ? 9.5 : 10.5, weight: .bold, design: .rounded))
                            .foregroundColor(Color(hex: "#FF9B85"))
                            .lineLimit(1)
                    } else {
                        Text("\(session.selectedMapId.map.name.uppercased()) • \(loc.teamModeLabel(session.teamMode).uppercased()) • \(loc.seriesModeLabel(session.seriesMode).uppercased())")
                            .font(.system(size: compact ? 8.5 : 9.5, weight: .black, design: .rounded))
                            .tracking(compact ? 0.8 : 1.4)
                            .foregroundColor(Color(hex: "#FFD166"))
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 6)

            // Right Status & Quick-Action Pills (matches MenuView's GC/Friends pills)
            HStack(spacing: compact ? 5 : 8) {
                if let code = session.activeInviteCode {
                    Button {
                        UIPasteboard.general.string = code
                        copiedCode = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            copiedCode = false
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: copiedCode ? "checkmark.circle.fill" : "doc.on.doc.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text(copiedCode ? loc.t(.copied) : code)
                                .font(.system(size: compact ? 10 : 11, weight: .black, design: .rounded))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, compact ? 8 : 11)
                        .padding(.vertical, compact ? 5.5 : 7)
                        .background(Color(hex: "#A855F7"))
                        .overlay(Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1))
                        .clipShape(Capsule())
                    }
                }

                Button {
                    session.refreshGameCenterFriends()
                    showFriendsSheet = true
                } label: {
                    let onlineCount = session.gameCenter.friends.filter { $0.status != .offline }.count
                    HStack(spacing: 4) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 10, weight: .bold))
                        if !compact || onlineCount > 0 {
                            Text(onlineCount > 0 ? (compact ? "\(onlineCount)" : "\(loc.t(.friends)) (\(onlineCount))") : loc.t(.friends))
                                .font(.system(size: 10, weight: .black, design: .rounded))
                        }
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, compact ? 9 : 12)
                    .padding(.vertical, compact ? 5.5 : 7)
                    .background(Color(hex: "#64DFDF"))
                    .clipShape(Capsule())
                }

                HStack(spacing: 4) {
                    Image(systemName: "person.3.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("\(session.snapshot.fighters.count)/\(GameConstants.maxPlayers)")
                        .font(.system(size: compact ? 10.5 : 11.5, weight: .black, design: .rounded))
                }
                .foregroundColor(Color(hex: "#FFD166"))
                .padding(.horizontal, compact ? 9 : 12)
                .padding(.vertical, compact ? 5.5 : 7)
                .background(Color(hex: "#FFD166").opacity(0.16))
                .overlay(Capsule().stroke(Color(hex: "#FFD166").opacity(0.55), lineWidth: 1.1))
                .clipShape(Capsule())
            }
        }
    }

    private var lobbyTitle: String {
        if session.transportMode == .onlineGameCenter { return loc.t(.onlineWarRoom) }
        if session.isSoloBotsMode { return loc.t(.warRoom) }
        return session.isHost ? loc.t(.hostingArena) : loc.t(.joinNearbyTitle)
    }

    // MARK: - Left Frosted Obsidian Glass Card (Hero Header + 9-Slot Roster + Teams + Loadout)

    private func leftRosterAndLoadoutCard(compactHeight: Bool, rosterColumnCount: Int) -> some View {
        let localFighter = session.snapshot.fighters.first(where: { $0.id == session.localPlayerId })
        let localPalette = localFighter?.palette ?? GameConstants.palettes[0]

        return VStack(alignment: .leading, spacing: compactHeight ? 7 : 11) {
            // 1. Active Fighter Profile Strip + Host Roster Actions
            HStack(spacing: compactHeight ? 9 : 12) {
                // Heroic Realistic War Room Portrait Frame
                FighterPreviewAvatar(
                    palette: localPalette,
                    style: session.localStyle,
                    hammer: session.localHammer,
                    celebrating: true
                )
                .frame(width: compactHeight ? 44 : 56, height: compactHeight ? 44 : 56)
                .shadow(color: Color(hex: session.localStyle.signatureHammer.trimHex).opacity(0.45), radius: 8)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(session.playerName.isEmpty ? "Hero" : session.playerName)
                            .font(.system(size: compactHeight ? 13 : 15, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        if !compactHeight {
                            Text("\"\(session.localStyle.battleCry)\"")
                                .font(.system(size: 9.5, weight: .black, design: .rounded))
                                .foregroundColor(Color(hex: "#FFD166"))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color(hex: "#FFD166").opacity(0.15))
                                .clipShape(Capsule())
                                .lineLimit(1)
                        }
                    }

                    HStack(spacing: 5) {
                        Text("\(session.localStyle.flag) \(loc.heroName(session.localStyle))")
                            .font(.system(size: compactHeight ? 9.5 : 11, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.84))
                        Circle()
                            .fill(Color(hex: session.localStyle.signatureHammer.trimHex))
                            .frame(width: 5, height: 5)
                        Text(session.localStyle.signatureHammer.name)
                            .font(.system(size: compactHeight ? 9 : 10.5, weight: .semibold, design: .rounded))
                            .foregroundColor(Color(hex: session.localStyle.signatureHammer.trimHex))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                // Host Roster Controls (scrolls horizontally on ultra-narrow iPhones so buttons never clip!)
                if session.isHost {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            rosterActionPill(
                                title: compactHeight ? nil : loc.t(.botShort),
                                icon: "plus",
                                accent: Color(hex: "#FFD166"),
                                disabled: session.snapshot.fighters.count >= GameConstants.maxPlayers
                            ) {
                                session.addBotSlot()
                            }

                            rosterActionPill(
                                title: nil,
                                icon: "minus",
                                accent: .white.opacity(0.82),
                                disabled: !session.snapshot.fighters.contains(where: \.isBot)
                            ) {
                                session.removeBotSlot()
                            }

                            rosterActionPill(
                                title: loc.t(.fill9),
                                icon: "person.3.fill",
                                accent: Color(hex: "#64DFDF"),
                                disabled: session.snapshot.fighters.count >= GameConstants.maxPlayers
                            ) {
                                session.fillLobbyWithBots()
                            }

                            rosterActionPill(
                                title: compactHeight ? nil : loc.t(.shuffle),
                                icon: "shuffle",
                                accent: Color(hex: "#FFB703"),
                                disabled: !session.snapshot.fighters.contains(where: \.isBot)
                            ) {
                                session.randomizeBots()
                            }

                            if session.teamMode.isTeamBattle {
                                rosterActionPill(
                                    title: compactHeight ? nil : loc.t(.balance),
                                    icon: "scale.3d",
                                    accent: Color(hex: "#38BDF8"),
                                    disabled: false
                                ) {
                                    session.balanceTeams()
                                }
                            }
                        }
                    }
                    .fixedSize(horizontal: !compactHeight, vertical: true)
                }
            }

            // 2. 9-Fighter Roster Grid + Optional Team Editor (scrolls gracefully on small landscape screens)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: compactHeight ? 7 : 10) {
                    nineSlotRosterPanel(compactHeight: compactHeight, columnCount: rosterColumnCount)

                    // 3. Inline Team Editor (only when 2 Teams or 3 Teams is active)
                    if session.teamMode.isTeamBattle {
                        teamEditorBar
                    }
                }
            }

            // Subtle hairline divider matching MenuView's structured card interior
            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 1)

            // 4. Integrated Arabian Hero & Hammer Loadout Pickers
            localCustomizerSection
        }
        .padding(compactHeight ? 13 : 16)
        .background(.ultraThinMaterial.opacity(0.68))
        .background(Color(hex: "#0D111E").opacity(0.76))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(menuCardBorder, lineWidth: 1.4)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func rosterActionPill(
        title: String?,
        icon: String,
        accent: Color,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .black))
                if let title {
                    Text(title)
                        .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                }
            }
            .foregroundColor(accent)
            .padding(.horizontal, title == nil ? 9 : 10)
            .padding(.vertical, 6.5)
            .background(Color(hex: "#121725").opacity(0.9))
            .overlay(Capsule().stroke(accent.opacity(0.42), lineWidth: 1.1))
            .clipShape(Capsule())
        }
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1.0)
    }

    private func nineSlotRosterPanel(compactHeight: Bool, columnCount: Int) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: columnCount)
        return LazyVGrid(columns: columns, spacing: compactHeight ? 6 : 8) {
            ForEach(0..<GameConstants.maxPlayers, id: \.self) { slot in
                let fighter = session.snapshot.fighters.first(where: { $0.slotIndex == slot })
                let palette = GameConstants.palettes[slot % GameConstants.palettes.count]
                let isLocal = fighter?.id == session.localPlayerId
                let team = fighter.flatMap { session.snapshot.team(for: $0) }
                let borderAccent: Color = {
                    if isLocal { return Color(hex: "#FFD166") }
                    if let t = team { return Color(hex: t.colorHex).opacity(0.85) }
                    if fighter != nil { return Color.white.opacity(0.20) }
                    return Color.white.opacity(0.10)
                }()

                HStack(spacing: 8) {
                    if let f = fighter {
                        ZStack(alignment: .topTrailing) {
                            FighterPreviewAvatar(
                                palette: palette,
                                style: f.fighterStyle,
                                hammer: f.hammerStyle
                            )
                            .frame(width: compactHeight ? 42 : 50, height: compactHeight ? 42 : 50)
                            .shadow(color: Color(hex: f.fighterStyle.signatureHammer.trimHex).opacity(0.32), radius: 5)

                            Text(isLocal ? loc.t(.youBadge) : (f.isBot ? "AI" : "P\(slot + 1)"))
                                .font(.system(size: 7, weight: .black, design: .rounded))
                                .foregroundColor(isLocal ? .black : .white)
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 1.5)
                                .background(isLocal ? Color(hex: "#FFD166") : Color.black.opacity(0.82))
                                .clipShape(Capsule())
                                .offset(x: 4, y: -3)
                        }
                        .onTapGesture {
                            if f.isBot && session.isHost {
                                session.cycleBotStyle(botId: f.id)
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.name)
                                .font(.system(size: 11.5, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)

                            Text("\(f.fighterStyle.flag) \(loc.heroName(f.fighterStyle))")
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .foregroundColor(.white.opacity(0.72))
                                .lineLimit(1)

                            if let t = team {
                                Button {
                                    if session.isHost {
                                        session.cycleFighterTeam(fighterId: f.id)
                                    }
                                } label: {
                                    HStack(spacing: 3.5) {
                                        Circle()
                                            .fill(Color(hex: t.colorHex))
                                            .frame(width: 6, height: 6)
                                        Text(t.name)
                                            .font(.system(size: 8, weight: .black, design: .rounded))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        if session.isHost {
                                            Image(systemName: "arrow.left.arrow.right")
                                                .font(.system(size: 6.5, weight: .bold))
                                                .foregroundColor(.white.opacity(0.75))
                                        }
                                    }
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color(hex: t.colorHex).opacity(0.24))
                                    .overlay(Capsule().stroke(Color(hex: t.colorHex).opacity(0.8), lineWidth: 0.9))
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            } else {
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(Color(hex: f.fighterStyle.signatureHammer.trimHex))
                                        .frame(width: 5, height: 5)
                                    Text(f.fighterStyle.signatureHammer.name)
                                        .font(.system(size: 7.5, weight: .bold, design: .rounded))
                                        .foregroundColor(Color(hex: f.fighterStyle.signatureHammer.trimHex).opacity(0.9))
                                        .lineLimit(1)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    } else {
                        Spacer(minLength: 0)
                        HStack(spacing: 5) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Color(hex: "#FFD166").opacity(0.55))
                            Text(loc.t(.addBot))
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .tracking(0.6)
                                .foregroundColor(.white.opacity(0.45))
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: compactHeight ? 54 : 64)
                .padding(.vertical, 5)
                .padding(.horizontal, 9)
                .background(
                    fighter != nil
                        ? Color(hex: "#121725").opacity(0.88)
                        : Color(hex: "#121725").opacity(0.44)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(borderAccent, lineWidth: isLocal ? 1.8 : 1.2)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .onTapGesture {
                    if fighter == nil && session.isHost {
                        session.addBotSlot()
                    } else if let f = fighter, f.isBot, session.isHost, !session.teamMode.isTeamBattle {
                        session.cycleBotStyle(botId: f.id)
                    }
                }
            }
        }
    }

    /// Inline Team Customizer: edit each team's Name and pick its Color!
    private var teamEditorBar: some View {
        let count = session.teamMode.teamCount
        return HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { idx in
                let team = idx < session.teams.count ? session.teams[idx] : TeamConfig.defaults[idx]
                let members = session.snapshot.fighters.filter { $0.teamId == team.id }.count
                let teamCol = Color(hex: team.colorHex)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(teamCol)
                            .frame(width: 9, height: 9)
                            .shadow(color: teamCol.opacity(0.75), radius: 4)

                        if session.isHost {
                            TeamNameField(
                                placeholder: "Team \(idx + 1)",
                                externalName: team.name,
                                onCommit: { newName in
                                    session.updateTeamName(teamId: team.id, name: newName)
                                }
                            )
                        } else {
                            Text(team.name)
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 2)
                        Text("\(members)P")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundColor(teamCol)
                    }

                    if session.isHost {
                        HStack(spacing: 5) {
                            ForEach(GameConstants.teamColorSwatches, id: \.self) { hex in
                                let selected = team.colorHex.caseInsensitiveCompare(hex) == .orderedSame
                                Button {
                                    session.updateTeamColor(teamId: team.id, colorHex: hex)
                                } label: {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 13, height: 13)
                                        .overlay(
                                            Circle().stroke(Color.white, lineWidth: selected ? 2 : 0)
                                        )
                                        .scaleEffect(selected ? 1.15 : 0.92)
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity)
                .background(Color(hex: "#121725").opacity(0.9))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(teamCol.opacity(0.7), lineWidth: 1.3))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private var localCustomizerSection: some View {
        let statsMgr = PlayerStatsManager.shared
        let heroTier = statsMgr.masteryTier(for: session.localStyle)
        let heroWins = statsMgr.heroWins(for: session.localStyle)
        let heroKOs = statsMgr.heroKOs(for: session.localStyle)
        let heroXPProg = statsMgr.nextTierProgress(for: session.localStyle)
        let region = session.localStyle.region

        return VStack(alignment: .leading, spacing: 7) {
            // Hero Mastery, Regional Ultimate & Personal Stats Showcase Strip!
            HStack(spacing: 8) {
                Text("\(heroTier.badgeEmoji) \(heroTier.title.uppercased())")
                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                    .foregroundColor(.black)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color(hex: heroTier.accentHex))
                    .clipShape(Capsule())

                Text("\(region.ultimateEmoji) \(region.ultimateName)")
                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                    .foregroundColor(Color(hex: region.primaryHex))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color(hex: region.primaryHex).opacity(0.14))
                    .overlay(Capsule().stroke(Color(hex: region.primaryHex).opacity(0.45), lineWidth: 0.9))
                    .clipShape(Capsule())
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("🏆 \(heroWins)W • 💥 \(heroKOs)KOs")
                    .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.75))

                GeometryReader { mGeo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(Color(hex: heroTier.accentHex))
                            .frame(width: mGeo.size.width * CGFloat(heroXPProg))
                    }
                }
                .frame(width: 48, height: 5)
            }

            HStack(spacing: 8) {
                Text(loc.t(.heroLabel))
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(1.2)
                    .foregroundColor(Color(hex: "#FFD166"))
                    .frame(width: 58, alignment: .leading)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(FighterStyle.allCases) { style in
                            let selected = session.localStyle == style
                            Button {
                                session.updateLocalCustomization(style: style, hammer: session.localHammer)
                            } label: {
                                Text("\(style.flag) \(loc.heroName(style))")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundColor(selected ? .black : .white.opacity(0.9))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(
                                        selected
                                            ? AnyShapeStyle(goldGradient)
                                            : AnyShapeStyle(Color(hex: "#121725").opacity(0.88))
                                    )
                                    .overlay(
                                        Capsule().stroke(
                                            selected ? Color.white.opacity(0.75) : Color.white.opacity(0.14),
                                            lineWidth: 1
                                        )
                                    )
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.trailing, 4)
                }
            }

            HStack(spacing: 8) {
                Text(loc.t(.weaponLabel))
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(1.2)
                    .foregroundColor(.white.opacity(0.65))
                    .frame(width: 58, alignment: .leading)

                HStack(spacing: 6) {
                    ForEach(HammerStyle.allCases) { style in
                        let selected = session.localHammer == style
                        Button {
                            session.updateLocalCustomization(style: session.localStyle, hammer: style)
                        } label: {
                            Text(style.displayName)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(selected ? .black : .white.opacity(0.9))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5.5)
                                .background(
                                    selected
                                        ? AnyShapeStyle(Color(hex: "#64DFDF"))
                                        : AnyShapeStyle(Color(hex: "#121725").opacity(0.88))
                                )
                                .overlay(
                                    Capsule().stroke(
                                        selected ? Color.white.opacity(0.75) : Color.white.opacity(0.14),
                                        lineWidth: 1
                                    )
                                )
                                .clipShape(Capsule())
                        }
                    }
                }

                Spacer(minLength: 0)

                // Unlockable Mastery Outfit Color Variant Picker (Classic / Obsidian / Desert Gold / Royal)
                HStack(spacing: 4) {
                    ForEach(OutfitColorVariant.allCases) { variant in
                        let unlocked = statsMgr.masteryTier(for: session.localStyle) >= variant.requiredTier
                        let active = statsMgr.outfitVariant(for: session.localStyle) == variant
                        Button {
                            statsMgr.selectOutfitVariant(variant, for: session.localStyle)
                            session.syncLocalCosmetics()
                        } label: {
                            Circle()
                                .fill(Color(hex: variant.accentHex))
                                .frame(width: 15, height: 15)
                                .overlay(
                                    Circle().stroke(active ? Color.white : Color.clear, lineWidth: 2)
                                )
                                .opacity(unlocked ? 1.0 : 0.28)
                        }
                        .buttonStyle(.plain)
                        .disabled(!unlocked)
                    }
                }
            }
        }
    }

    // MARK: - Right Frosted Obsidian Glass Card (Arena World + Match Rules + START BRAWL)

    private func rightArenaAndLaunchCard(compactHeight: Bool) -> some View {
        let activeMap = session.selectedMapId.map
        let canStart = session.snapshot.fighters.count >= GameConstants.minPlayersToStart

        return VStack(alignment: .leading, spacing: compactHeight ? 8 : 11) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: compactHeight ? 8 : 11) {
                    HStack {
                        Text(loc.t(.arenaWorld))
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .tracking(1.4)
                            .foregroundColor(Color(hex: "#FFD166"))
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 8, weight: .black))
                            Text("SWIPE")
                                .font(.system(size: 8.5, weight: .black, design: .rounded))
                                .tracking(0.8)
                        }
                        .foregroundColor(Color(hex: "#FFD166"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(hex: "#FFD166").opacity(0.16))
                        .overlay(Capsule().stroke(Color(hex: "#FFD166").opacity(0.40), lineWidth: 0.8))
                        .clipShape(Capsule())
                    }

                    // Vertical Swipeable Arena World Deck (swipe UP for next world, swipe DOWN for previous!)
                    verticalSwipeWorldDeck(activeMap: activeMap, compactHeight: compactHeight)

                    // Team Mode Selector
                    VStack(alignment: .leading, spacing: 5) {
                        Text(loc.t(.battleMode))
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .tracking(1.4)
                            .foregroundColor(.white.opacity(0.62))

                        HStack(spacing: 5) {
                            ForEach(TeamMode.allCases) { mode in
                                let selected = session.teamMode == mode
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        session.selectTeamMode(mode)
                                    }
                                } label: {
                                    Text(loc.teamModeLabel(mode))
                                        .font(.system(size: 10.5, weight: .black, design: .rounded))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                        .foregroundColor(selected ? .black : .white.opacity(0.88))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background(
                                            selected
                                                ? AnyShapeStyle(goldGradient)
                                                : AnyShapeStyle(Color(hex: "#121725").opacity(0.9))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(selected ? Color.white.opacity(0.75) : Color.white.opacity(0.14), lineWidth: 1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .disabled(!session.isHost)
                            }
                        }
                    }

                    // Series Format Selector
                    VStack(alignment: .leading, spacing: 5) {
                        Text(loc.t(.matchFormat))
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .tracking(1.4)
                            .foregroundColor(.white.opacity(0.62))

                        HStack(spacing: 5) {
                            ForEach(MatchSeriesMode.allCases) { mode in
                                let selected = session.seriesMode == mode
                                Button {
                                    session.selectSeriesMode(mode)
                                } label: {
                                    Text(loc.seriesModeLabel(mode))
                                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                        .foregroundColor(selected ? .black : .white.opacity(0.88))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background(
                                            selected
                                                ? AnyShapeStyle(Color(hex: "#64DFDF"))
                                                : AnyShapeStyle(Color(hex: "#121725").opacity(0.9))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(selected ? Color.white.opacity(0.75) : Color.white.opacity(0.14), lineWidth: 1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .disabled(!session.isHost)
                            }
                        }
                    }

                    // Mode & Custom Room Rules (Brawl / Crown + HP / Elements / Bots!)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("MODE & ROOM RULES")
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .tracking(1.4)
                            .foregroundColor(Color(hex: "#FFD166").opacity(0.85))

                        HStack(spacing: 5) {
                            ForEach([ArenaGameMode.brawl, ArenaGameMode.kingOfTheCrown], id: \.self) { gm in
                                let active = session.gameMode == gm
                                Button {
                                    session.selectGameMode(gm)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: gm.iconName)
                                            .font(.system(size: 9, weight: .black))
                                        Text(gm == .brawl ? "Classic Brawl" : "King of Crown")
                                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                    }
                                    .foregroundColor(active ? .black : .white.opacity(0.86))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(active ? AnyShapeStyle(goldGradient) : AnyShapeStyle(Color(hex: "#121725").opacity(0.9)))
                                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(active ? Color.white.opacity(0.75) : Color.white.opacity(0.14), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 9))
                                }
                                .disabled(!session.isHost)
                            }
                        }

                        // Compact Custom Rules Toggles: HP Preset • Elements Rate • Bot Skill
                        HStack(spacing: 5) {
                            Button {
                                var r = session.rules
                                let all = HPPreset.allCases
                                let idx = all.firstIndex(of: r.hpPreset) ?? 1
                                r.hpPreset = all[(idx + 1) % all.count]
                                session.updateRules(r)
                            } label: {
                                Text("❤️ \(session.rules.hpPreset.label)")
                                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5.5)
                                    .background(Color(hex: "#121725").opacity(0.92))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: "#FF4D6D").opacity(0.5), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .disabled(!session.isHost)

                            Button {
                                var r = session.rules
                                r.elementalRate = r.elementalRate == .normal ? .chaos : .normal
                                session.updateRules(r)
                            } label: {
                                Text(session.rules.elementalRate == .chaos ? "🔥 Chaos" : "🔥 Normal")
                                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                                    .foregroundColor(session.rules.elementalRate == .chaos ? Color(hex: "#FFD166") : .white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5.5)
                                    .background(Color(hex: "#121725").opacity(0.92))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: "#FFB703").opacity(0.5), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .disabled(!session.isHost)

                            Button {
                                var r = session.rules
                                let all = BotDifficulty.allCases
                                let idx = all.firstIndex(of: r.botDifficulty) ?? 1
                                r.botDifficulty = all[(idx + 1) % all.count]
                                session.updateRules(r)
                            } label: {
                                Text("🤖 \(session.rules.botDifficulty.label)")
                                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5.5)
                                    .background(Color(hex: "#121725").opacity(0.92))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: "#64DFDF").opacity(0.5), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .disabled(!session.isHost)

                            Button {
                                var r = session.rules
                                r.hazardsEnabled.toggle()
                                session.updateRules(r)
                            } label: {
                                Text(session.rules.hazardsEnabled ? "⚠️ On" : "⚠️ Off")
                                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                                    .foregroundColor(session.rules.hazardsEnabled ? Color(hex: "#FFD166") : .white.opacity(0.55))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5.5)
                                    .background(Color(hex: "#121725").opacity(0.92))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(session.rules.hazardsEnabled ? Color(hex: "#F59E0B").opacity(0.6) : Color.white.opacity(0.18), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .disabled(!session.isHost)
                        }

                        // One-Tap Party Mode Presets (Moon Gravity, Ultimates Only, Loot Rain, 1-Hit KO!)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                ForEach(PartyPreset.allCases) { preset in
                                    let active = session.rules.partyPreset == preset
                                    Button {
                                        session.applyPartyPreset(preset)
                                    } label: {
                                        Text("\(preset.emoji) \(preset.label)")
                                            .font(.system(size: 9, weight: .black, design: .rounded))
                                            .foregroundColor(active ? .black : .white.opacity(0.86))
                                            .padding(.horizontal, 8.5)
                                            .padding(.vertical, 4.5)
                                            .background(active ? Color(hex: preset.accentHex) : Color(hex: "#121725").opacity(0.9))
                                            .overlay(Capsule().stroke(Color(hex: preset.accentHex).opacity(active ? 0.95 : 0.4), lineWidth: 1))
                                            .clipShape(Capsule())
                                    }
                                    .disabled(!session.isHost)
                                }
                            }
                        }
                    }
                }
            }

            // Primary Hero Launch CTA (inside the Right Glass Card — clean, bold, Menu-matched!)
            if session.isHost {
                Button {
                    session.startMatch()
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "hammer.fill")
                            .font(.system(size: 16, weight: .black))
                        Text(loc.t(.startBrawl))
                            .font(.system(size: 15.5, weight: .black, design: .rounded))
                            .tracking(1.2)
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(canStart ? AnyShapeStyle(goldGradient) : AnyShapeStyle(Color.gray.opacity(0.6)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 15)
                            .stroke(Color.white.opacity(canStart ? 0.85 : 0.2), lineWidth: 1.5)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                    .shadow(color: canStart ? Color(hex: "#FFB703").opacity(pulseCTA ? 0.72 : 0.36) : .clear, radius: pulseCTA ? 16 : 8)
                    .scaleEffect(canStart && pulseCTA ? 1.02 : 1.0)
                }
                .disabled(!canStart)
            } else if session.isConnectedToHost {
                HStack(spacing: 9) {
                    ProgressView().tint(Color(hex: "#FFD166"))
                    Text(loc.t(.waitingForHost))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(Color(hex: "#FFD166"))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color(hex: "#121725").opacity(0.9))
                .overlay(
                    RoundedRectangle(cornerRadius: 15)
                        .stroke(Color(hex: "#FFD166").opacity(0.45), lineWidth: 1.3)
                )
                .clipShape(RoundedRectangle(cornerRadius: 15))
            }
        }
        .padding(compactHeight ? 13 : 16)
        .background(.ultraThinMaterial.opacity(0.68))
        .background(Color(hex: "#0D111E").opacity(0.76))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(menuCardBorder, lineWidth: 1.4)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func stepWorld(delta: Int) {
        guard session.isHost else { return }
        let all = ArenaMapId.allCases
        let current = all.firstIndex(of: session.selectedMapId) ?? 0
        let nextIdx = (current + delta + all.count) % all.count
        worldSlideFromBottom = delta > 0
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
            session.selectMap(all[nextIdx])
        }
    }

    private func verticalSwipeWorldDeck(activeMap: ArenaMap, compactHeight: Bool) -> some View {
        let all = ArenaMapId.allCases
        let currentIdx = all.firstIndex(of: session.selectedMapId) ?? 0
        let cardH: CGFloat = compactHeight ? 114 : 158

        return ZStack {
            // Subtle top & bottom deck-stack peeks so the vertical swipe interaction is unmistakable
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.14), lineWidth: 1))
                .frame(height: cardH - 12)
                .scaleEffect(x: 0.92, y: 1.0)
                .offset(y: -7)

            RoundedRectangle(cornerRadius: 14)
                .fill(Color.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.14), lineWidth: 1))
                .frame(height: cardH - 12)
                .scaleEffect(x: 0.92, y: 1.0)
                .offset(y: 7)

            // Active World Card with smooth vertical slide transition & live drag feedback
            ZStack {
                Image(activeMap.theme.backdropImageName)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, minHeight: cardH, maxHeight: cardH)
                    .overlay(Color.black.opacity(0.24))
                    .clipped()

                MiniMapPreview(map: activeMap, transparentBackground: true)
                    .padding(.trailing, 20)

                LinearGradient(
                    colors: [Color(hex: "#080A12").opacity(0.20), .clear, Color(hex: "#080A12").opacity(0.92)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Top-left world index & 6-tier pill + Top/Bottom quick chevrons + Right pagination dots
                HStack(alignment: .center, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 5) {
                            Text("\(currentIdx + 1)/\(all.count)")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundColor(.black)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2.5)
                                .background(Color(hex: "#FFD166"))
                                .clipShape(Capsule())

                            Text(loc.t(.sixTiers))
                                .font(.system(size: 8.5, weight: .black, design: .rounded))
                                .foregroundColor(.white.opacity(0.9))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Capsule())
                        }

                        Spacer()

                        VStack(alignment: .leading, spacing: 2) {
                            Text(activeMap.name.uppercased())
                                .font(.system(size: compactHeight ? 13.5 : 15.5, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.85), radius: 4, y: 1)
                            Text("🔥 ⚡ 🌊 🌪️ 👑 • \(loc.t(.pillElemental))")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundColor(Color(hex: "#FFD166"))
                        }
                    }

                    Spacer(minLength: 6)

                    // Right Vertical Control Rail: Up chevron, 5 vertical dots, Down chevron
                    VStack(spacing: compactHeight ? 4 : 6) {
                        if session.isHost {
                            Button { stepWorld(delta: -1) } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 9.5, weight: .black))
                                    .foregroundColor(.white.opacity(0.85))
                                    .frame(width: 22, height: 18)
                                    .background(Color.black.opacity(0.52))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        VStack(spacing: 4) {
                            ForEach(Array(all.enumerated()), id: \.element.id) { idx, mapId in
                                let active = idx == currentIdx
                                Button {
                                    guard session.isHost, idx != currentIdx else { return }
                                    worldSlideFromBottom = idx > currentIdx
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                                        session.selectMap(mapId)
                                    }
                                } label: {
                                    Capsule()
                                        .fill(active ? Color(hex: "#FFD166") : Color.white.opacity(0.38))
                                        .frame(width: 4.5, height: active ? 14 : 4.5)
                                        .shadow(color: active ? Color(hex: "#FFD166").opacity(0.8) : .clear, radius: 4)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if session.isHost {
                            Button { stepWorld(delta: 1) } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 9.5, weight: .black))
                                    .foregroundColor(.white.opacity(0.85))
                                    .frame(width: 22, height: 18)
                                    .background(Color.black.opacity(0.52))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                    .background(Color.black.opacity(0.38))
                    .clipShape(Capsule())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
            }
            .id(session.selectedMapId)
            .transition(
                .asymmetric(
                    insertion: .move(edge: worldSlideFromBottom ? .bottom : .top).combined(with: .opacity),
                    removal: .move(edge: worldSlideFromBottom ? .top : .bottom).combined(with: .opacity)
                )
            )
            .frame(maxWidth: .infinity)
            .frame(height: cardH)
            .clipShape(RoundedRectangle(cornerRadius: 15))
            .overlay(
                RoundedRectangle(cornerRadius: 15)
                    .stroke(
                        LinearGradient(
                            colors: [Color(hex: "#FFD166").opacity(0.75), Color.white.opacity(0.20)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.4
                    )
            )
            .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
            .offset(y: worldDragOffset)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        guard session.isHost else { return }
                        let dy = value.translation.height
                        worldDragOffset = max(-36, min(36, dy * 0.45))
                    }
                    .onEnded { value in
                        guard session.isHost else {
                            worldDragOffset = 0
                            return
                        }
                        let dy = value.translation.height
                        let predicted = value.predictedEndTranslation.height
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                            worldDragOffset = 0
                        }
                        if dy < -26 || predicted < -48 {
                            stepWorld(delta: 1) // Swipe UP -> next arena world
                        } else if dy > 26 || predicted > 48 {
                            stepWorld(delta: -1) // Swipe DOWN -> previous arena world
                        }
                    }
            )
        }
        .padding(.vertical, 6)
    }

    // MARK: - Nearby Host Browser (Menu-Matched Frosted Obsidian Card)

    private var nearbyBrowserPanel: some View {
        VStack(spacing: 14) {
            if session.discoveredHosts.isEmpty {
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .stroke(Color(hex: "#FFD166").opacity(0.35), lineWidth: 2)
                            .frame(width: 60, height: 60)
                            .scaleEffect(pulseCTA ? 1.35 : 0.9)
                            .opacity(pulseCTA ? 0.0 : 0.85)
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(Color(hex: "#FFD166"))
                    }
                    Text(loc.t(.scanningHosts))
                        .font(.system(size: 14.5, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                    Text(loc.t(.scanningHostsHint))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(session.discoveredHosts) { host in
                            Button {
                                session.joinDiscoveredHost(host)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "hammer.fill")
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundColor(Color(hex: "#FFB703"))
                                        .frame(width: 44, height: 44)
                                        .background(Color(hex: "#FFB703").opacity(0.18))
                                        .clipShape(RoundedRectangle(cornerRadius: 12))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(host.hostName)
                                            .font(.system(size: 15, weight: .black, design: .rounded))
                                            .foregroundColor(.white)
                                        Text(host.infoText)
                                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                            .foregroundColor(.white.opacity(0.74))
                                    }

                                    Spacer()

                                    Text(loc.t(.joinButton))
                                        .font(.system(size: 12, weight: .black, design: .rounded))
                                        .foregroundColor(.black)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(goldGradient)
                                        .clipShape(Capsule())
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(Color(hex: "#121725").opacity(0.88))
                                .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: "#FFB703").opacity(0.55), lineWidth: 1.4))
                                .clipShape(RoundedRectangle(cornerRadius: 15))
                            }
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: 500, maxHeight: 240)
        .background(.ultraThinMaterial.opacity(0.68))
        .background(Color(hex: "#0D111E").opacity(0.76))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(menuCardBorder, lineWidth: 1.4)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

/// Floating subtle ambient embers/sparks animating behind the Lobby UI.
private struct LobbyAmbientParticles: View {
    let accent: Color
    let secondary: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                for i in 0..<22 {
                    let seed = Double(i) * 1.6180339
                    let speed = 0.04 + (seed.truncatingRemainder(dividingBy: 0.05))
                    let progress = (t * speed + seed).truncatingRemainder(dividingBy: 1.0)
                    let xNorm = ((seed * 3.17).truncatingRemainder(dividingBy: 1.0)) + sin(t * 0.6 + seed * 6) * 0.025
                    let x = xNorm * size.width
                    let y = (1.0 - progress) * size.height
                    let rad = CGFloat(1.8 + (Double(i % 4) * 0.9))
                    let alpha = sin(progress * .pi) * 0.55
                    let color = (i % 2 == 0) ? accent : secondary
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: x - rad, y: y - rad, width: rad * 2, height: rad * 2)),
                        with: .color(color.opacity(alpha))
                    )
                }
            }
        }
    }
}

/// Crisp theme-colored miniature vector preview of any of the 5 multi-level arenas.
private struct MiniMapPreview: View {
    let map: ArenaMap
    var transparentBackground: Bool = false

    private var themeColors: (bg: String, solid: String, choke: String, grate: String, pad: String) {
        switch map.theme {
        case .neon:     return ("#060312", "#2B1658", "#FF2A85", "#00F5FF", "#FF2A85")
        case .nature:   return ("#4BA88D", "#6B4226", "#2D6A4F", "#DDA15E", "#E63946")
        case .metro:    return ("#16223A", "#8E3B31", "#F59E0B", "#38BDF8", "#0284C7")
        case .sahara:   return ("#E88D48", "#A66033", "#FFD166", "#C1121F", "#E76F51")
        case .atlantis: return ("#0B6FA0", "#D6F3FA", "#72EFDD", "#FF6B8B", "#00BBF9")
        }
    }

    var body: some View {
        let colors = themeColors
        Canvas { context, size in
            let sx = size.width / map.width
            let sy = size.height / map.height

            if !transparentBackground {
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: colors.bg)))
            }

            func mapRect(_ r: Rect2D) -> CGRect {
                CGRect(
                    x: r.x * sx,
                    y: size.height - (r.y + r.h) * sy,
                    width: max(1.5, r.w * sx),
                    height: max(1.5, r.h * sy)
                )
            }

            for zone in map.chokeZones {
                context.fill(Path(mapRect(zone.rect)), with: .color(Color(hex: colors.choke).opacity(0.18)))
            }

            for block in map.solids {
                let col: Color = (block.kind == .chokeBeam || block.kind == .chokePillar)
                    ? Color(hex: colors.choke)
                    : Color(hex: transparentBackground ? "#FFFFFF" : colors.solid).opacity(transparentBackground ? 0.62 : 1.0)
                context.fill(Path(mapRect(block.rect)), with: .color(col))
            }

            for plat in map.oneWayPlatforms {
                context.fill(Path(mapRect(plat.rect)), with: .color(Color(hex: colors.grate).opacity(0.85)))
            }

            for lift in map.movingPlatforms {
                let r = Rect2D(x: lift.startX, y: lift.startY, w: lift.w, h: lift.h)
                context.fill(Path(mapRect(r)), with: .color(Color(hex: "#FFD166")))
            }

            for pad in map.jumpPads {
                context.fill(Path(mapRect(pad.rect)), with: .color(Color(hex: colors.pad)))
            }
        }
    }
}

// MARK: - Editable Team Name Field (allows clearing & spaces; commits on submit or blur)

private struct TeamNameField: View {
    let placeholder: String
    let externalName: String
    let onCommit: (String) -> Void

    @State private var draft: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(placeholder, text: $draft)
            .textFieldStyle(.plain)
            .font(.system(size: 11, weight: .black, design: .rounded))
            .foregroundColor(.white)
            .focused($isFocused)
            .onAppear { draft = externalName }
            .onChange(of: externalName) { _, newValue in
                if !isFocused && draft != newValue {
                    draft = newValue
                }
            }
            .onSubmit {
                onCommit(draft)
            }
            .onChange(of: isFocused) { _, focused in
                if !focused {
                    onCommit(draft)
                }
            }
    }
}

// MARK: - Online Game Center Hub Sheet (Quick Match, 6-Char Invite Codes & Reconnect)

private struct OnlineGameCenterSheet: View {
    @ObservedObject var session: SessionController
    @ObservedObject private var loc = LocalizationManager.shared
    let openFriends: () -> Void
    let runAfterDismiss: (@escaping () -> Void) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var inviteInput: String = ""
    @State private var createdCode: String? = nil

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "#0A0E1A"), Color(hex: "#15112B"), Color(hex: "#0C1220")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 14) {
                    HStack {
                        HStack(spacing: 8) {
                            Image(systemName: "globe.americas.fill")
                                .font(.system(size: 18, weight: .black))
                                .foregroundColor(Color(hex: "#A855F7"))
                            Text(loc.t(.onlineHubTitle))
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                        }
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 22))
                                .foregroundColor(.white.opacity(0.6))
                        }
                    }

                    // Game Center auth status pill
                    HStack(spacing: 8) {
                        Circle()
                            .fill(session.gameCenter.isAuthenticated ? Color(hex: "#2EC4B6") : Color(hex: "#FFB703"))
                            .frame(width: 9, height: 9)
                        Text(session.gameCenter.authStatusText)
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.88))
                        Spacer()
                        if !session.gameCenter.isAuthenticated {
                            Button(loc.t(.retrySignIn)) {
                                session.gameCenter.authenticate()
                            }
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundColor(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(hex: "#FFD166"))
                            .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    if let error = session.errorMessage {
                        Text(error)
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .foregroundColor(Color(hex: "#FF9B85"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    HStack(alignment: .top, spacing: 12) {
                        // Create Private Room with Shareable Invite Code
                        VStack(alignment: .leading, spacing: 8) {
                            Label(loc.t(.privateInviteRoom), systemImage: "key.fill")
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundColor(Color(hex: "#FFD166"))

                            Text(loc.t(.privateInviteDesc))
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.74))
                                .fixedSize(horizontal: false, vertical: true)

                            if let code = createdCode {
                                HStack {
                                    Text(code)
                                        .font(.system(size: 18, weight: .black, design: .monospaced))
                                        .foregroundColor(Color(hex: "#FFD166"))
                                    Spacer()
                                    Text("COPIED")
                                        .font(.system(size: 9, weight: .black, design: .rounded))
                                        .foregroundColor(.black)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color(hex: "#2EC4B6"))
                                        .clipShape(Capsule())
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.45))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }

                            Button {
                                if session.gameCenter.isAuthenticated {
                                    let code = InviteCodeCodec.generate()
                                    createdCode = code
                                    UIPasteboard.general.string = code
                                    // Dismiss SwiftUI sheet FIRST, then present GKMatchmakerViewController cleanly on root VC!
                                    runAfterDismiss {
                                        session.joinOnlineRoom(code: code)
                                    }
                                } else {
                                    _ = session.createOnlineInviteRoom()
                                }
                            } label: {
                                Label(loc.t(.createCopyCode), systemImage: "plus.circle.fill")
                                    .font(.system(size: 12, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color(hex: "#FFD166"))
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .background(Color.white.opacity(0.06))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: "#FFD166").opacity(0.4), lineWidth: 1.2))
                        .clipShape(RoundedRectangle(cornerRadius: 14))

                        // Join Room by Invite Code
                        VStack(alignment: .leading, spacing: 8) {
                            Label(loc.t(.joinByCode), systemImage: "rectangle.and.pencil.and.ellipsis")
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundColor(Color(hex: "#38BDF8"))

                            Text(loc.t(.joinByCodeDesc))
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.74))
                                .fixedSize(horizontal: false, vertical: true)

                            TextField("K7M-4Q2", text: $inviteInput)
                                .textFieldStyle(.plain)
                                .font(.system(size: 16, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.black.opacity(0.5))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: "#38BDF8").opacity(0.55), lineWidth: 1.2))
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                                .onChange(of: inviteInput) { _, newValue in
                                    let norm = InviteCodeCodec.normalize(newValue)
                                    if norm != newValue { inviteInput = norm }
                                }

                            Button {
                                let code = inviteInput
                                if session.gameCenter.isAuthenticated && InviteCodeCodec.isValid(code) {
                                    runAfterDismiss {
                                        session.joinOnlineRoom(code: code)
                                    }
                                } else {
                                    session.joinOnlineRoom(code: code)
                                }
                            } label: {
                                Label(loc.t(.joinRoom), systemImage: "arrow.right.circle.fill")
                                    .font(.system(size: 12, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(InviteCodeCodec.isValid(inviteInput) ? Color(hex: "#38BDF8") : Color.gray)
                                    .clipShape(Capsule())
                            }
                            .disabled(!InviteCodeCodec.isValid(inviteInput))
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .background(Color.white.opacity(0.06))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: "#38BDF8").opacity(0.4), lineWidth: 1.2))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    // Quick Match + Friends Footer
                    HStack(spacing: 10) {
                        Button {
                            if session.gameCenter.isAuthenticated {
                                runAfterDismiss {
                                    session.startOnlineQuickMatch()
                                }
                            } else {
                                session.startOnlineQuickMatch()
                            }
                        } label: {
                            Label(loc.t(.quickMatchOnline), systemImage: "bolt.fill")
                                .font(.system(size: 12.5, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color(hex: "#A855F7"))
                                .clipShape(Capsule())
                        }

                        Button {
                            openFriends()
                        } label: {
                            Label(loc.t(.friends).uppercased(), systemImage: "person.2.fill")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundColor(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                .background(Color(hex: "#64DFDF"))
                                .clipShape(Capsule())
                        }

                        Button {
                            if session.gameCenter.isAuthenticated {
                                runAfterDismiss {
                                    session.openGameCenterLeaderboard()
                                }
                            } else {
                                session.openGameCenterLeaderboard()
                            }
                        } label: {
                            Label(loc.t(.ranks), systemImage: "trophy.fill")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundColor(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                .background(Color(hex: "#FFD166"))
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Friends & Live Status Sheet (Online / In Lobby / In Match / Offline + Add Friend)

private struct FriendsStatusSheet: View {
    @ObservedObject var session: SessionController
    @ObservedObject private var loc = LocalizationManager.shared
    let runAfterDismiss: (@escaping () -> Void) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "#0A0E1A"), Color(hex: "#101B2E"), Color(hex: "#0A0F1C")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 12) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 17, weight: .black))
                            .foregroundColor(Color(hex: "#64DFDF"))
                        Text(loc.t(.gameCenterFriends))
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                    }
                    Spacer()

                    Button {
                        session.refreshGameCenterFriends()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(8)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Circle())
                    }

                    Button {
                        if session.gameCenter.isAuthenticated {
                            runAfterDismiss {
                                session.openGameCenterFriends()
                            }
                        } else {
                            session.openGameCenterFriends()
                        }
                    } label: {
                        Label(loc.t(.addFriend), systemImage: "person.badge.plus")
                            .font(.system(size: 11.5, weight: .black, design: .rounded))
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color(hex: "#FFD166"))
                            .clipShape(Capsule())
                    }

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.white.opacity(0.6))
                    }
                }

                // Presence legend
                HStack(spacing: 14) {
                    legendDot(color: "#2EC4B6", label: loc.t(.statusOnline))
                    legendDot(color: "#38BDF8", label: loc.t(.statusInLobby))
                    legendDot(color: "#FFD166", label: loc.t(.statusInMatch))
                    legendDot(color: "#64748B", label: loc.t(.statusOffline))
                    Spacer()
                }
                .padding(.horizontal, 4)

                if let error = session.errorMessage {
                    Text(error)
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundColor(Color(hex: "#FF9B85"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if session.gameCenter.isLoadingFriends {
                    Spacer()
                    ProgressView("Loading Game Center Friends...")
                        .tint(Color(hex: "#64DFDF"))
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                } else if session.gameCenter.friends.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "person.2.slash")
                            .font(.system(size: 32))
                            .foregroundColor(.white.opacity(0.35))
                        Text(session.gameCenter.isAuthenticated ? loc.t(.noFriendsYet) : session.gameCenter.authStatusText)
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.85))
                        Text(loc.t(.addFriendsHint))
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.58))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 360)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(session.gameCenter.friends) { friend in
                                HStack(spacing: 12) {
                                    ZStack(alignment: .bottomTrailing) {
                                        if let data = friend.avatarData, let uiImg = UIImage(data: data) {
                                            Image(uiImage: uiImg)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 38, height: 38)
                                                .clipShape(Circle())
                                        } else {
                                            Circle()
                                                .fill(Color.white.opacity(0.12))
                                                .frame(width: 38, height: 38)
                                                .overlay(
                                                    Text(String(friend.displayName.prefix(1)).uppercased())
                                                        .font(.system(size: 15, weight: .black, design: .rounded))
                                                        .foregroundColor(.white)
                                                )
                                        }
                                        Circle()
                                            .fill(Color(hex: friend.status.colorHex))
                                            .frame(width: 11, height: 11)
                                            .overlay(Circle().stroke(Color(hex: "#0A0E1A"), lineWidth: 2))
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(friend.displayName)
                                            .font(.system(size: 13.5, weight: .black, design: .rounded))
                                            .foregroundColor(.white)
                                        Text(friend.status.rawValue)
                                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                            .foregroundColor(Color(hex: friend.status.colorHex))
                                    }

                                    Spacer()

                                    Button {
                                        if session.gameCenter.isAuthenticated {
                                            runAfterDismiss {
                                                session.inviteFriendToOnlineMatch(friend)
                                            }
                                        } else {
                                            session.inviteFriendToOnlineMatch(friend)
                                        }
                                    } label: {
                                        Label(loc.t(.inviteButton), systemImage: "paperplane.fill")
                                            .font(.system(size: 11, weight: .black, design: .rounded))
                                            .foregroundColor(.black)
                                            .padding(.horizontal, 13)
                                            .padding(.vertical, 7)
                                            .background(Color(hex: "#FFD166"))
                                            .clipShape(Capsule())
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(Color.white.opacity(0.07))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.12), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
    }

    private func legendDot(color: String, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(Color(hex: color)).frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.75))
        }
    }
}

// MARK: - Player Career Stats & Achievement Badges Sheet

private struct PlayerStatsSheet: View {
    @ObservedObject private var statsManager = PlayerStatsManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let s = statsManager.stats
        ZStack {
            LinearGradient(
                colors: [Color(hex: "#0D111E"), Color(hex: "#151B2E")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 20, weight: .black))
                        .foregroundColor(Color(hex: "#FFD166"))
                    Text("CAREER STATS & BADGES")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.white.opacity(0.65))
                    }
                }

                // Core Career Metrics Grid
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    statTile(title: "WINS", value: "\(s.totalWins)", accent: "#FFD166")
                    statTile(title: "WIN RATE", value: "\(s.winRatePercent)%", accent: "#2EC4B6")
                    statTile(title: "BEST STREAK", value: "\(s.bestWinStreak)", accent: "#FF4D29")
                    statTile(title: "TOTAL KOs", value: "\(s.totalKOs)", accent: "#38BDF8")
                    statTile(title: "ELEMENTAL KOs", value: "\(s.elementalKOs)", accent: "#A855F7")
                    statTile(title: "CROWN WINS", value: "\(s.crownWins)", accent: "#F59E0B")
                    statTile(title: "ARCADE CLEARS", value: "\(s.arcadeClears)", accent: "#10B981")
                    statTile(title: "FAVORITE HERO", value: s.favoriteHero.map { "\($0.flag) \($0.defaultBotName)" } ?? "—", accent: "#FFD166")
                }

                Text("ACHIEVEMENT BADGES")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(1.6)
                    .foregroundColor(Color(hex: "#FFD166"))
                    .padding(.top, 4)

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(statsManager.badges) { badge in
                            HStack(spacing: 11) {
                                Image(systemName: badge.icon)
                                    .font(.system(size: 18, weight: .black))
                                    .foregroundColor(badge.unlocked ? Color(hex: badge.accentHex) : .white.opacity(0.32))
                                    .frame(width: 40, height: 40)
                                    .background(badge.unlocked ? Color(hex: badge.accentHex).opacity(0.18) : Color.white.opacity(0.06))
                                    .clipShape(RoundedRectangle(cornerRadius: 11))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(badge.title)
                                        .font(.system(size: 13, weight: .black, design: .rounded))
                                        .foregroundColor(badge.unlocked ? .white : .white.opacity(0.55))
                                    Text(badge.subtitle)
                                        .font(.system(size: 10, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.65))
                                        .lineLimit(2)
                                }
                                Spacer()
                                Text(badge.unlocked ? "✓" : badge.progressText)
                                    .font(.system(size: 10.5, weight: .black, design: .monospaced))
                                    .foregroundColor(badge.unlocked ? .black : Color(hex: badge.accentHex))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(badge.unlocked ? Color(hex: badge.accentHex) : Color.white.opacity(0.08))
                                    .clipShape(Capsule())
                            }
                            .padding(11)
                            .background(Color.white.opacity(badge.unlocked ? 0.08 : 0.04))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(badge.unlocked ? Color(hex: badge.accentHex).opacity(0.65) : Color.white.opacity(0.10), lineWidth: 1.2)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
    }

    private func statTile(title: String, value: String, accent: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .black, design: .rounded))
                .foregroundColor(Color(hex: accent))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                .tracking(1.0)
                .foregroundColor(.white.opacity(0.62))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(Color.white.opacity(0.06))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: accent).opacity(0.32), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Interactive 4P / 8P Automated Tournament Bracket Sheet (Quarterfinals → Semis → Grand Final!)
private struct TournamentBracketSheet: View {
    @ObservedObject var session: SessionController
    let onLaunchMatch: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "#0D111E"), Color(hex: "#161B33"), Color(hex: "#090B14")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 14) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 18, weight: .black))
                            .foregroundColor(Color(hex: "#FFD166"))
                        Text("TOURNAMENT BRACKET CUP")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .tracking(1.4)
                            .foregroundColor(.white)
                    }
                    Spacer()

                    HStack(spacing: 6) {
                        ForEach([4, 8], id: \.self) { size in
                            let selected = session.activeTournament?.size == size
                            Button {
                                session.startTournamentBracket(size: size)
                            } label: {
                                Text("\(size)P Cup")
                                    .font(.system(size: 11, weight: .black, design: .rounded))
                                    .foregroundColor(selected ? .black : .white)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(selected ? Color(hex: "#FFD166") : Color.white.opacity(0.10))
                                    .clipShape(Capsule())
                            }
                        }
                    }

                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.white.opacity(0.65))
                    }
                }

                if let bracket = session.activeTournament {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 14) {
                            ForEach(Array(bracket.rounds.enumerated()), id: \.offset) { rIdx, roundMatches in
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(rIdx == bracket.rounds.count - 1 && roundMatches.count == 1 ? "👑 GRAND FINAL" : "ROUND \(rIdx + 1)")
                                        .font(.system(size: 10, weight: .black, design: .rounded))
                                        .tracking(1.5)
                                        .foregroundColor(Color(hex: "#FFD166"))

                                    ForEach(roundMatches) { match in
                                        let isCurrent = bracket.currentMatch?.id == match.id
                                        VStack(spacing: 5) {
                                            bracketFighterRow(match.fighterA, isWinner: match.winnerId == match.fighterA.id)
                                            Divider().background(Color.white.opacity(0.12))
                                            bracketFighterRow(match.fighterB, isWinner: match.winnerId == match.fighterB.id)
                                        }
                                        .padding(10)
                                        .frame(width: 190)
                                        .background(Color.white.opacity(isCurrent ? 0.11 : 0.05))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(isCurrent ? Color(hex: "#FFD166") : Color.white.opacity(0.14), lineWidth: isCurrent ? 1.8 : 1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                    }
                                }
                            }

                            if let champ = bracket.champion {
                                VStack(spacing: 8) {
                                    Text("🏆 CHAMPION")
                                        .font(.system(size: 10, weight: .black, design: .rounded))
                                        .foregroundColor(Color(hex: "#FFD166"))
                                    FighterPreviewAvatar(palette: GameConstants.palettes[0], style: champ.style, hammer: .maul, celebrating: true)
                                        .frame(width: 68, height: 68)
                                    Text("\(champ.style.flag) \(champ.name)")
                                        .font(.system(size: 14, weight: .black, design: .rounded))
                                        .foregroundColor(.white)
                                }
                                .padding(14)
                                .background(Color(hex: "#FFD166").opacity(0.16))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: "#FFD166"), lineWidth: 1.8))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    HStack(spacing: 12) {
                        if let current = bracket.currentMatch {
                            Button {
                                onLaunchMatch()
                            } label: {
                                Label("⚔️ FIGHT \(current.roundName.uppercased())", systemImage: "hammer.fill")
                                    .font(.system(size: 14, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 11)
                                    .background(Color(hex: "#FFD166"))
                                    .clipShape(Capsule())
                            }
                        } else {
                            Button {
                                session.startTournamentBracket(size: bracket.size)
                            } label: {
                                Label("NEW \(bracket.size)P TOURNAMENT", systemImage: "arrow.clockwise")
                                    .font(.system(size: 14, weight: .black, design: .rounded))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 11)
                                    .background(Color(hex: "#64DFDF"))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
    }

    private func bracketFighterRow(_ p: TournamentParticipant, isWinner: Bool) -> some View {
        HStack(spacing: 7) {
            Text(p.style.flag)
            Text(p.name)
                .font(.system(size: 12, weight: p.isHuman || isWinner ? .black : .semibold, design: .rounded))
                .foregroundColor(isWinner ? Color(hex: "#FFD166") : (p.isHuman ? Color(hex: "#64DFDF") : .white))
                .lineLimit(1)
            Spacer()
            if isWinner {
                Image(systemName: "crown.fill")
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: "#FFD166"))
            }
        }
    }
}

/// Free Rotating Daily Quests, Equippable Arena Titles & iCloud Sync Status Sheet!
private struct QuestsAndTitlesSheet: View {
    @ObservedObject var session: SessionController
    @ObservedObject private var statsMgr = PlayerStatsManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "#0D111E"), Color(hex: "#161B33"), Color(hex: "#090B14")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 14) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "checklist")
                            .font(.system(size: 18, weight: .black))
                            .foregroundColor(Color(hex: "#FFD166"))
                        Text("DAILY QUESTS & ARENA TITLES")
                            .font(.system(size: 15.5, weight: .black, design: .rounded))
                            .tracking(1.3)
                            .foregroundColor(.white)
                    }
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: statsMgr.iCloudSynced ? "icloud.fill" : "icloud")
                            .font(.system(size: 11, weight: .bold))
                        Text(statsMgr.iCloudSynced ? "iCloud Synced" : "Local Save")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                    }
                    .foregroundColor(Color(hex: "#64DFDF"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(hex: "#64DFDF").opacity(0.14))
                    .clipShape(Capsule())

                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.white.opacity(0.65))
                    }
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("TODAY'S ROTATING QUESTS (AUTO-REWARDS MASTERY XP)")
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .tracking(1.4)
                            .foregroundColor(Color(hex: "#FFD166"))

                        VStack(spacing: 8) {
                            ForEach(statsMgr.dailyQuests) { q in
                                HStack(spacing: 10) {
                                    Image(systemName: q.icon)
                                        .font(.system(size: 16, weight: .black))
                                        .foregroundColor(q.isCompleted ? Color(hex: "#34D399") : Color(hex: "#FFD166"))
                                        .frame(width: 34, height: 34)
                                        .background(Color.white.opacity(0.08))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(q.title)
                                            .font(.system(size: 12.5, weight: .black, design: .rounded))
                                            .foregroundColor(.white)
                                        Text("+\(q.xpReward) Hero Mastery XP")
                                            .font(.system(size: 10, weight: .bold, design: .rounded))
                                            .foregroundColor(Color(hex: "#FFD166"))
                                    }
                                    Spacer()
                                    Text(q.isCompleted ? "✓ DONE" : "\(q.current)/\(q.target)")
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundColor(q.isCompleted ? .black : .white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(q.isCompleted ? Color(hex: "#34D399") : Color.white.opacity(0.12))
                                        .clipShape(Capsule())
                                }
                                .padding(10)
                                .background(Color.white.opacity(0.06))
                                .overlay(RoundedRectangle(cornerRadius: 13).stroke(q.isCompleted ? Color(hex: "#34D399").opacity(0.6) : Color.white.opacity(0.12), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                            }
                        }

                        Text("EQUIPPABLE ARENA TITLES (SHOWN UNDER YOUR NAME)")
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .tracking(1.4)
                            .foregroundColor(Color(hex: "#64DFDF"))

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(statsMgr.availableTitles) { item in
                                let equipped = statsMgr.stats.equippedTitle == item.title
                                Button {
                                    statsMgr.equipTitle(item.title)
                                    session.syncLocalCosmetics()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.system(size: 12, weight: .black, design: .rounded))
                                                .foregroundColor(item.unlocked ? Color(hex: item.accentHex) : .white.opacity(0.42))
                                            Text(item.requirement)
                                                .font(.system(size: 9.5, weight: .medium, design: .rounded))
                                                .foregroundColor(.white.opacity(0.6))
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Text(equipped ? "EQUIPPED" : (item.unlocked ? "USE" : "🔒"))
                                            .font(.system(size: 9, weight: .black, design: .rounded))
                                            .foregroundColor(equipped ? .black : .white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(equipped ? Color(hex: item.accentHex) : Color.white.opacity(0.10))
                                            .clipShape(Capsule())
                                    }
                                    .padding(10)
                                    .background(Color.white.opacity(equipped ? 0.12 : 0.05))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(equipped ? Color(hex: item.accentHex) : Color.white.opacity(0.12), lineWidth: equipped ? 1.6 : 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                                .disabled(!item.unlocked)
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
    }
}
