import Foundation
import GameKit
import UIKit

public enum FriendPresenceStatus: String, Sendable, Equatable {
    case inMatch = "In Match"
    case inLobby = "In Lobby"
    case online = "Online"
    case offline = "Offline"

    public var colorHex: String {
        switch self {
        case .inMatch: return "#FFD166"
        case .inLobby: return "#38BDF8"
        case .online: return "#2EC4B6"
        case .offline: return "#64748B"
        }
    }
}

public struct GameCenterFriend: Identifiable, Equatable {
    public let id: String // gamePlayerID
    public let displayName: String
    public var status: FriendPresenceStatus
    public var avatarData: Data?
    public let gkPlayer: GKPlayer?

    public static func == (lhs: GameCenterFriend, rhs: GameCenterFriend) -> Bool {
        lhs.id == rhs.id && lhs.displayName == rhs.displayName && lhs.status == rhs.status && lhs.avatarData == rhs.avatarData
    }
}

public struct SavedOnlineSession: Codable, Equatable {
    public let roomCode: String
    public let playerId: String
    public let savedAt: Date

    public var isStillValid: Bool {
        Date().timeIntervalSince(savedAt) < 60.0
    }
}

/// Native Apple Game Center (`GameKit`) Online Manager ($0 server cost):
/// - Real-time online matches up to 9 players (`GKMatch` / `GKMatchmakerViewController`)
/// - 6-character shareable Invite Codes mapped to `GKMatchRequest.playerGroup`
/// - Real Game Center Friends list, live presence tracking, Add Friend & Direct Invite UI
/// - Mid-match Reconnect persistence & deterministic Host election
@MainActor
public final class GameCenterManager: NSObject, ObservableObject {
    @Published public private(set) var isAuthenticated: Bool = false
    @Published public private(set) var localDisplayName: String = ""
    @Published public private(set) var localPlayerID: String = ""
    @Published public private(set) var authStatusText: String = "Connecting to Game Center..."
    @Published public private(set) var friends: [GameCenterFriend] = []
    @Published public private(set) var isLoadingFriends: Bool = false
    @Published public private(set) var activeRoomCode: String?
    @Published public private(set) var savedReconnectSession: SavedOnlineSession?
    @Published public private(set) var isReconnecting: Bool = false

    public private(set) var activeMatch: GKMatch?
    public private(set) var isMatchHost: Bool = false
    public private(set) var hostGamePlayerID: String?

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let reconnectStorageKey = "com.hammerbrawl.reconnectSession.v1"
    private var friendActivityCache: [String: Date] = [:]
    private var isInActiveMatch: Bool = false
    private var pendingHostElection: Bool = false
    private var pendingIsReconnectAttempt: Bool = false
    private var hostElectionFallbackWorkItem: DispatchWorkItem?

    // Callbacks wired to SessionController
    public var onMatchConnected: ((_ isHost: Bool, _ localId: String, _ roomCode: String?, _ isReconnectAttempt: Bool) -> Void)?
    public var onPlayerConnected: ((_ playerId: String, _ displayName: String) -> Void)?
    public var onPlayerDisconnected: ((_ playerId: String) -> Void)?
    public var onMessageReceived: ((_ message: NetworkMessage, _ fromPlayerId: String) -> Void)?
    public var onMatchError: ((_ message: String) -> Void)?

    public override init() {
        super.init()
        loadSavedReconnectSession()
    }

    deinit {
        hostElectionFallbackWorkItem?.cancel()
        GKLocalPlayer.local.unregisterListener(self)
    }

    // MARK: - Authentication

    public func authenticate() {
        let local = GKLocalPlayer.local
        local.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor in
                guard let self else { return }
                if let vc = viewController {
                    self.authStatusText = "Sign in to Game Center to play online"
                    self.presentViewController(vc)
                    return
                }
                if let error {
                    self.isAuthenticated = false
                    self.authStatusText = self.friendlyAuthMessage(error)
                    return
                }
                if local.isAuthenticated {
                    self.isAuthenticated = true
                    self.localDisplayName = local.displayName
                    self.localPlayerID = local.gamePlayerID
                    self.authStatusText = "Signed in as \(local.displayName)"
                    local.unregisterAllListeners()
                    local.register(self)
                    GKAccessPoint.shared.location = .topLeading
                    GKAccessPoint.shared.isActive = false
                    await self.refreshFriends()
                } else {
                    self.isAuthenticated = false
                    self.authStatusText = "Game Center not signed in"
                }
            }
        }
    }

    private func friendlyAuthMessage(_ error: Error) -> String {
        let ns = error as NSError
        if ns.domain == GKErrorDomain {
            switch GKError.Code(rawValue: ns.code) {
            case .notAuthenticated:
                return "Sign in to Game Center in System Settings / iOS Settings"
            case .gameUnrecognized:
                return "Register Bundle ID in App Store Connect & enable Game Center"
            case .cancelled:
                return "Game Center sign-in cancelled — tap Retry Sign-In"
            case .communicationsFailure:
                return "Cannot reach Apple Game Center servers (check internet)"
            default:
                break
            }
        }
        return error.localizedDescription
    }

    // MARK: - Friends List & Presence Status

    public func refreshFriends() async {
        guard isAuthenticated else { return }
        isLoadingFriends = true
        defer { isLoadingFriends = false }

        do {
            let status = try await GKLocalPlayer.local.loadFriendsAuthorizationStatus()
            if status == .denied || status == .restricted {
                authStatusText = "Allow Game Center Friends access in Settings"
                return
            }
            let gkFriends = try await GKLocalPlayer.local.loadFriends()
            var built: [GameCenterFriend] = []
            for p in gkFriends {
                let presence = computePresence(for: p.gamePlayerID, inMatchPhase: false)
                var avatarData: Data? = nil
                if let img = try? await p.loadPhoto(for: .small) {
                    avatarData = img.pngData()
                }
                built.append(
                    GameCenterFriend(
                        id: p.gamePlayerID,
                        displayName: p.displayName,
                        status: presence,
                        avatarData: avatarData,
                        gkPlayer: p
                    )
                )
            }
            self.friends = sortFriends(built)
        } catch {
            // Keep existing friend list gracefully if Game Center friends permission is pending
        }
    }

    public func setInActiveMatch(_ inMatch: Bool) {
        isInActiveMatch = inMatch
        updateFriendsPresence(inActiveMatch: inMatch)
    }

    public func updateFriendsPresence(inActiveMatch: Bool) {
        isInActiveMatch = inActiveMatch
        let connectedIds = Set(activeMatch?.players.map(\.gamePlayerID) ?? [])
        for i in friends.indices {
            let fid = friends[i].id
            if connectedIds.contains(fid) {
                friends[i].status = inActiveMatch ? .inMatch : .inLobby
                friendActivityCache[fid] = Date()
            } else {
                friends[i].status = computePresence(for: fid, inMatchPhase: false)
            }
        }
        friends = sortFriends(friends)
    }

    private func computePresence(for playerId: String, inMatchPhase: Bool) -> FriendPresenceStatus {
        if let match = activeMatch, match.players.contains(where: { $0.gamePlayerID == playerId }) {
            return inMatchPhase ? .inMatch : .inLobby
        }
        if let lastSeen = friendActivityCache[playerId], Date().timeIntervalSince(lastSeen) < 180 {
            return .online
        }
        return .offline
    }

    private func sortFriends(_ list: [GameCenterFriend]) -> [GameCenterFriend] {
        let rank: (FriendPresenceStatus) -> Int = {
            switch $0 {
            case .inMatch: return 0
            case .inLobby: return 1
            case .online: return 2
            case .offline: return 3
            }
        }
        return list.sorted {
            let r0 = rank($0.status)
            let r1 = rank($1.status)
            if r0 != r1 { return r0 < r1 }
            return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    public static let winsLeaderboardID = "hammerbrawl.wins"
    private let winsStorageKey = "com.hammerbrawl.totalWins.v1"

    public func openAddFriendsDashboard() {
        guard isAuthenticated else {
            onMatchError?("Sign in to Game Center first to add friends.")
            return
        }
        let gcVC = GKGameCenterViewController(state: .localPlayerFriendsList)
        gcVC.gameCenterDelegate = self
        presentViewController(gcVC)
    }

    public func openLeaderboardDashboard() {
        guard isAuthenticated else {
            onMatchError?("Sign in to Game Center first to view the Leaderboard.")
            return
        }
        let gcVC = GKGameCenterViewController(leaderboardID: Self.winsLeaderboardID, playerScope: .global, timeScope: .allTime)
        gcVC.gameCenterDelegate = self
        presentViewController(gcVC)
    }

    public func recordMatchWin() {
        let newTotal = UserDefaults.standard.integer(forKey: winsStorageKey) + 1
        UserDefaults.standard.set(newTotal, forKey: winsStorageKey)
        guard isAuthenticated else { return }
        Task {
            try? await GKLeaderboard.submitScore(
                newTotal,
                context: 0,
                player: GKLocalPlayer.local,
                leaderboardIDs: [Self.winsLeaderboardID]
            )
        }
    }

    // MARK: - Online Matchmaking, Invite Codes & Friend Invites (Up to 9 Players)

    public func startOnlineMatch(inviteCode: String? = nil, invitedFriends: [GameCenterFriend] = []) {
        guard isAuthenticated else {
            onMatchError?(authStatusText)
            return
        }
        disconnectMatch(clearReconnect: false)

        let request = GKMatchRequest()
        request.minPlayers = GameConstants.minPlayersToStart
        request.maxPlayers = GameConstants.maxPlayers

        if let code = inviteCode, InviteCodeCodec.isValid(code) {
            let normalized = InviteCodeCodec.normalize(code)
            activeRoomCode = normalized
            request.playerGroup = InviteCodeCodec.playerGroup(for: normalized)
            request.inviteMessage = "Join my Hammer Brawl room! Code: \(normalized)"
        } else {
            activeRoomCode = nil
            request.playerGroup = 0
            request.inviteMessage = "Join my 9-player Hammer Brawl match!"
        }

        let recipients = invitedFriends.compactMap(\.gkPlayer)
        if !recipients.isEmpty {
            request.recipients = recipients
        }

        guard let mmVC = GKMatchmakerViewController(matchRequest: request) else {
            onMatchError?("Could not open Game Center Matchmaker.")
            return
        }
        mmVC.matchmakerDelegate = self
        // Use `.default` for invite-code rooms so Game Center's `playerGroup` automatching connects everyone with the same code;
        // only use `.inviteOnly` when sending explicit friend invitations!
        mmVC.matchmakingMode = !recipients.isEmpty ? .inviteOnly : .default
        presentViewController(mmVC)
    }

    /// Headless join by 6-character Invite Code using Game Center `playerGroup` matching!
    public func joinRoomByInviteCode(_ rawCode: String) {
        guard isAuthenticated else {
            onMatchError?(authStatusText)
            return
        }
        let normalized = InviteCodeCodec.normalize(rawCode)
        guard InviteCodeCodec.isValid(normalized) else {
            onMatchError?("Enter a valid 6-character invite code (e.g. K7M-4Q2).")
            return
        }
        startOnlineMatch(inviteCode: normalized)
    }

    // MARK: - Mid-Match Reconnect

    public func saveReconnectSession(roomCode: String, playerId: String) {
        let session = SavedOnlineSession(roomCode: roomCode, playerId: playerId, savedAt: Date())
        savedReconnectSession = session
        if let data = try? encoder.encode(session) {
            UserDefaults.standard.set(data, forKey: reconnectStorageKey)
        }
    }

    public func clearReconnectSession() {
        savedReconnectSession = nil
        UserDefaults.standard.removeObject(forKey: reconnectStorageKey)
    }

    private func loadSavedReconnectSession() {
        guard let data = UserDefaults.standard.data(forKey: reconnectStorageKey),
              let saved = try? decoder.decode(SavedOnlineSession.self, from: data),
              saved.isStillValid
        else {
            clearReconnectSession()
            return
        }
        savedReconnectSession = saved
    }

    public func attemptReconnect() {
        loadSavedReconnectSession()
        guard let saved = savedReconnectSession else {
            onMatchError?("Reconnect window expired (60s).")
            return
        }
        guard isAuthenticated else {
            onMatchError?(authStatusText)
            return
        }
        disconnectMatch(clearReconnect: false)
        isReconnecting = true
        activeRoomCode = saved.roomCode

        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = GameConstants.maxPlayers
        request.playerGroup = InviteCodeCodec.playerGroup(for: saved.roomCode)

        Task {
            do {
                let match = try await GKMatchmaker.shared().findMatch(for: request)
                self.isReconnecting = false
                self.attachMatch(match, isReconnectAttempt: true)
            } catch {
                self.isReconnecting = false
                self.loadSavedReconnectSession()
                self.onMatchError?("Could not reconnect to room \(saved.roomCode): \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Sending Messages Over GKMatch

    @discardableResult
    public func send(_ message: NetworkMessage, toPlayerId: String? = nil, reliable: Bool = true) -> Bool {
        guard let match = activeMatch, !match.players.isEmpty else { return false }
        guard let data = try? encoder.encode(message) else { return false }
        let mode: GKMatch.SendDataMode = reliable ? .reliable : .unreliable

        do {
            if let targetId = toPlayerId {
                guard let target = match.players.first(where: { $0.gamePlayerID == targetId }) else { return false }
                try match.send(data, to: [target], dataMode: mode)
            } else {
                try match.sendData(toAllPlayers: data, with: mode)
            }
            return true
        } catch {
            if reliable {
                onMatchError?("Online send failed: \(error.localizedDescription)")
            }
            return false
        }
    }

    @discardableResult
    public func sendToHost(_ message: NetworkMessage, reliable: Bool = true) -> Bool {
        guard let hostId = hostGamePlayerID, !isMatchHost else { return false }
        return send(message, toPlayerId: hostId, reliable: reliable)
    }

    public func disconnectMatch(clearReconnect: Bool) {
        hostElectionFallbackWorkItem?.cancel()
        hostElectionFallbackWorkItem = nil
        pendingHostElection = false
        pendingIsReconnectAttempt = false
        isInActiveMatch = false
        activeMatch?.delegate = nil
        activeMatch?.disconnect()
        activeMatch = nil
        isMatchHost = false
        hostGamePlayerID = nil
        if clearReconnect {
            activeRoomCode = nil
            clearReconnectSession()
        }
        updateFriendsPresence(inActiveMatch: false)
    }

    // MARK: - Match Attachment & Deterministic Host Election

    private func attachMatch(_ match: GKMatch, isReconnectAttempt: Bool) {
        hostElectionFallbackWorkItem?.cancel()
        hostElectionFallbackWorkItem = nil
        activeMatch?.delegate = nil
        activeMatch?.disconnect()

        activeMatch = match
        match.delegate = self
        localPlayerID = GKLocalPlayer.local.gamePlayerID

        // Wait until all expected match players have connected before electing host so peers never split-brain!
        if match.expectedPlayerCount == 0 {
            finalizeHostElection(for: match, isReconnectAttempt: isReconnectAttempt)
        } else {
            pendingHostElection = true
            pendingIsReconnectAttempt = isReconnectAttempt
            let work = DispatchWorkItem { [weak self, weak match] in
                guard let self, let match, self.activeMatch === match, self.pendingHostElection else { return }
                self.finalizeHostElection(for: match, isReconnectAttempt: self.pendingIsReconnectAttempt)
            }
            hostElectionFallbackWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
        }
    }

    private func finalizeHostElection(for match: GKMatch, isReconnectAttempt: Bool) {
        hostElectionFallbackWorkItem?.cancel()
        hostElectionFallbackWorkItem = nil
        pendingHostElection = false

        let localId = GKLocalPlayer.local.gamePlayerID
        localPlayerID = localId
        let allIds = ([localId] + match.players.map(\.gamePlayerID)).sorted()
        let electedHost = allIds.first ?? localId
        hostGamePlayerID = electedHost
        isMatchHost = (electedHost == localId)

        // Only save reconnect session when a valid invite-code room group exists
        if let code = activeRoomCode, InviteCodeCodec.isValid(code) {
            saveReconnectSession(roomCode: code, playerId: localId)
        } else {
            clearReconnectSession()
        }
        updateFriendsPresence(inActiveMatch: false)

        onMatchConnected?(isMatchHost, localId, activeRoomCode, isReconnectAttempt)

        if isMatchHost {
            for p in match.players {
                friendActivityCache[p.gamePlayerID] = Date()
                onPlayerConnected?(p.gamePlayerID, p.displayName)
            }
        }
    }

    private func presentViewController(_ vc: UIViewController) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
            let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController
        else { return }

        var top = root
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        if top.isBeingDismissed, let parent = top.presentingViewController {
            top = parent
        }
        top.present(vc, animated: true)
    }
}

// MARK: - GKMatchDelegate

extension GameCenterManager: GKMatchDelegate {
    nonisolated public func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        let senderId = player.gamePlayerID
        let decoder = JSONDecoder()
        guard let msg = try? decoder.decode(NetworkMessage.self, from: data) else { return }
        Task { @MainActor [weak self] in
            guard let self, self.activeMatch === match else { return }
            self.friendActivityCache[senderId] = Date()
            self.onMessageReceived?(msg, senderId)
        }
    }

    nonisolated public func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        let pid = player.gamePlayerID
        let name = player.displayName
        Task { @MainActor [weak self] in
            guard let self, self.activeMatch === match else { return }
            switch state {
            case .connected:
                self.friendActivityCache[pid] = Date()
                if self.pendingHostElection && match.expectedPlayerCount == 0 {
                    self.finalizeHostElection(for: match, isReconnectAttempt: self.pendingIsReconnectAttempt)
                    return
                }
                self.onPlayerConnected?(pid, name)
                self.updateFriendsPresence(inActiveMatch: self.isInActiveMatch)
            case .disconnected:
                self.onPlayerDisconnected?(pid)
                self.updateFriendsPresence(inActiveMatch: self.isInActiveMatch)
            case .unknown:
                break
            @unknown default:
                break
            }
        }
    }

    nonisolated public func match(_ match: GKMatch, didFailWithError error: Error?) {
        let msg = error?.localizedDescription ?? "Connection lost."
        Task { @MainActor [weak self] in
            guard let self, self.activeMatch === match else { return }
            self.disconnectMatch(clearReconnect: false)
            self.onMatchError?("Online connection interrupted: \(msg)")
        }
    }

    nonisolated public func match(_ match: GKMatch, shouldReinviteDisconnectedPlayer player: GKPlayer) -> Bool {
        // Always allow dropped players to reconnect mid-match!
        return true
    }
}

// MARK: - GKMatchmakerViewControllerDelegate & GKLocalPlayerListener

extension GameCenterManager: GKMatchmakerViewControllerDelegate, GKLocalPlayerListener, GKGameCenterControllerDelegate {
    nonisolated public func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        Task { @MainActor in
            viewController.dismiss(animated: true)
        }
    }

    nonisolated public func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            viewController.dismiss(animated: true)
            self?.onMatchError?("Game Center match failed: \(msg)")
        }
    }

    nonisolated public func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        Task { @MainActor [weak self] in
            viewController.dismiss(animated: true)
            self?.attachMatch(match, isReconnectAttempt: false)
        }
    }

    nonisolated public func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.disconnectMatch(clearReconnect: true)
            guard let mmVC = GKMatchmakerViewController(invite: invite) else { return }
            mmVC.matchmakerDelegate = self
            self.presentViewController(mmVC)
        }
    }

    nonisolated public func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        Task { @MainActor [weak self] in
            gameCenterViewController.dismiss(animated: true)
            await self?.refreshFriends()
        }
    }

    @MainActor
    public func reportAchievement(id: String, percentComplete: Double = 100.0) {
        guard isAuthenticated else { return }
        let achievement = GKAchievement(identifier: id)
        achievement.percentComplete = min(100.0, max(0.0, percentComplete))
        achievement.showsCompletionBanner = true
        GKAchievement.report([achievement]) { _ in }
    }
}
