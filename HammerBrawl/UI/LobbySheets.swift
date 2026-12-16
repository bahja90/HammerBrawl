import SwiftUI

// MARK: - Editable Team Name Field (allows clearing & spaces; commits on submit or blur)

struct TeamNameField: View {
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

struct OnlineGameCenterSheet: View {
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

struct FriendsStatusSheet: View {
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

struct PlayerStatsSheet: View {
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
struct TournamentBracketSheet: View {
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
struct QuestsAndTitlesSheet: View {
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
