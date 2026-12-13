import Foundation
import MultipeerConnectivity

public struct DiscoveredHost: Identifiable, Equatable {
    public let id: String
    public let peerID: MCPeerID
    public let hostName: String
    public let infoText: String
}

/// Manages local Wi-Fi & Bluetooth peer-to-peer multiplayer for up to 4 iOS devices
/// using Apple's MultipeerConnectivity framework (zero external server required).
public final class MultipeerManager: NSObject {
    public enum Role {
        case idle
        case host
        case client
    }

    public private(set) var role: Role = .idle
    public private(set) var localPeerID: MCPeerID
    public private(set) var hostPeerID: MCPeerID?

    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var acceptingInvitations: Bool = true
    private let stateLock = NSLock()

    private var discoveredMap: [String: DiscoveredHost] = [:]
    private let encoder = JSONEncoder()

    // Callbacks (dispatched on MainActor)
    public var onDiscoveredHostsChanged: (([DiscoveredHost]) -> Void)?
    public var onPeerConnected: ((MCPeerID) -> Void)?
    public var onPeerDisconnected: ((MCPeerID) -> Void)?
    public var onMessageReceived: ((NetworkMessage, MCPeerID) -> Void)?
    public var onConnectionError: ((String) -> Void)?

    public init(displayName: String) {
        let safeName = MultipeerManager.sanitizedPeerName(displayName)
        self.localPeerID = MCPeerID(displayName: safeName)
        super.init()
    }

    public var connectedPeers: [MCPeerID] {
        stateLock.lock()
        let currentSession = session
        stateLock.unlock()
        return currentSession?.connectedPeers ?? []
    }

    public func setAcceptingInvitations(_ accepting: Bool) {
        stateLock.lock()
        acceptingInvitations = accepting
        let currentAdv = advertiser
        stateLock.unlock()
        if accepting {
            currentAdv?.startAdvertisingPeer()
        } else {
            currentAdv?.stopAdvertisingPeer()
        }
    }

    public func reconfigurePeer(displayName: String) {
        stopAll()
        localPeerID = MCPeerID(displayName: MultipeerManager.sanitizedPeerName(displayName))
    }

    public func startHosting(hostName: String) {
        stopAll()
        role = .host
        hostPeerID = localPeerID

        let newSession = MCSession(
            peer: localPeerID,
            securityIdentity: nil,
            encryptionPreference: .none
        )
        newSession.delegate = self

        let info = ["hostName": String(hostName.prefix(16)), "maxPlayers": "\(GameConstants.maxPlayers)"]
        let adv = MCNearbyServiceAdvertiser(
            peer: localPeerID,
            discoveryInfo: info,
            serviceType: GameConstants.multipeerServiceType
        )
        adv.delegate = self

        stateLock.lock()
        self.session = newSession
        self.advertiser = adv
        self.acceptingInvitations = true
        stateLock.unlock()

        adv.startAdvertisingPeer()
    }

    public func startBrowsing() {
        stopAll()
        role = .client
        hostPeerID = nil
        discoveredMap.removeAll()

        let newSession = MCSession(
            peer: localPeerID,
            securityIdentity: nil,
            encryptionPreference: .none
        )
        newSession.delegate = self

        let br = MCNearbyServiceBrowser(
            peer: localPeerID,
            serviceType: GameConstants.multipeerServiceType
        )
        br.delegate = self

        stateLock.lock()
        self.session = newSession
        self.browser = br
        stateLock.unlock()

        br.startBrowsingForPeers()
    }

    public func inviteHost(_ host: DiscoveredHost, playerName: String) {
        stateLock.lock()
        let currentSession = session
        let currentBrowser = browser
        stateLock.unlock()
        guard let currentSession, let currentBrowser else { return }
        hostPeerID = host.peerID
        let context = playerName.data(using: .utf8)
        currentBrowser.invitePeer(host.peerID, to: currentSession, withContext: context, timeout: 12)
    }

    public func send(_ message: NetworkMessage, to peers: [MCPeerID]? = nil, reliable: Bool = true) {
        stateLock.lock()
        let currentSession = session
        stateLock.unlock()
        guard let currentSession else { return }
        let targets = peers ?? currentSession.connectedPeers
        guard !targets.isEmpty else { return }

        do {
            let data = try encoder.encode(message)
            let mode: MCSessionSendDataMode = reliable ? .reliable : .unreliable
            try currentSession.send(data, toPeers: targets, with: mode)
        } catch {
            // Unreliable packets can occasionally drop under heavy congestion; ignore silently
            if reliable {
                DispatchQueue.main.async { [weak self] in
                    self?.onConnectionError?("Send failed: \(error.localizedDescription)")
                }
            }
        }
    }

    public func sendToHost(_ message: NetworkMessage, reliable: Bool = false) {
        guard let host = hostPeerID else { return }
        send(message, to: [host], reliable: reliable)
    }

    public func stopAll() {
        stateLock.lock()
        let oldAdv = advertiser
        let oldBrowser = browser
        let oldSession = session
        advertiser = nil
        browser = nil
        session = nil
        acceptingInvitations = false
        stateLock.unlock()

        oldAdv?.stopAdvertisingPeer()
        oldAdv?.delegate = nil

        oldBrowser?.stopBrowsingForPeers()
        oldBrowser?.delegate = nil

        oldSession?.disconnect()
        oldSession?.delegate = nil

        role = .idle
        hostPeerID = nil
        if Thread.isMainThread {
            discoveredMap.removeAll()
            onDiscoveredHostsChanged?([])
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.discoveredMap.removeAll()
                self.onDiscoveredHostsChanged?([])
            }
        }
    }

    private func isCurrentSession(_ candidate: MCSession) -> Bool {
        stateLock.lock()
        let matches = (session === candidate)
        stateLock.unlock()
        return matches
    }

    private func isCurrentBrowser(_ candidate: MCNearbyServiceBrowser) -> Bool {
        stateLock.lock()
        let matches = (browser === candidate)
        stateLock.unlock()
        return matches
    }

    private func isCurrentAdvertiser(_ candidate: MCNearbyServiceAdvertiser) -> Bool {
        stateLock.lock()
        let matches = (advertiser === candidate)
        stateLock.unlock()
        return matches
    }

    private static func sanitizedPeerName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? "Brawler" : String(trimmed.prefix(14))
        // Append short suffix so two simulators/devices with the same name never collide
        let tag = String(UUID().uuidString.prefix(4))
        return "\(base)-\(tag)"
    }
}

// MARK: - MCSessionDelegate

extension MultipeerManager: MCSessionDelegate {
    public func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentSession(session) else { return }
            switch state {
            case .connected:
                self.onPeerConnected?(peerID)
            case .notConnected:
                self.onPeerDisconnected?(peerID)
            case .connecting:
                break
            @unknown default:
                break
            }
        }
    }

    public func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        let localDecoder = JSONDecoder()
        guard let message = try? localDecoder.decode(NetworkMessage.self, from: data) else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentSession(session) else { return }
            self.onMessageReceived?(message, peerID)
        }
    }

    public func session(
        _ session: MCSession,
        didReceive stream: InputStream,
        withName streamName: String,
        fromPeer peerID: MCPeerID
    ) {}

    public func session(
        _ session: MCSession,
        didStartReceivingResourceWithName resourceName: String,
        fromPeer peerID: MCPeerID,
        with progress: Progress
    ) {}

    public func session(
        _ session: MCSession,
        didFinishReceivingResourceWithName resourceName: String,
        fromPeer peerID: MCPeerID,
        at localURL: URL?,
        withError error: Error?
    ) {}
}

// MARK: - MCNearbyServiceAdvertiserDelegate

extension MultipeerManager: MCNearbyServiceAdvertiserDelegate {
    public func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        stateLock.lock()
        let currentSession = (self.advertiser === advertiser) ? self.session : nil
        let allowInvites = self.acceptingInvitations
        stateLock.unlock()

        guard let currentSession, allowInvites else {
            invitationHandler(false, nil)
            return
        }
        // Apple MCSession supports up to 8 devices (1 host + 7 remote peers); bots can fill remaining slots up to 9
        let maxDevices = min(GameConstants.maxPlayers, GameConstants.maxMultipeerDevices)
        let hasRoom = (currentSession.connectedPeers.count + 1) < maxDevices
        invitationHandler(hasRoom, hasRoom ? currentSession : nil)
    }

    public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAdvertiser(advertiser) else { return }
            self.onConnectionError?("Could not advertise arena: \(error.localizedDescription)")
        }
    }
}

// MARK: - MCNearbyServiceBrowserDelegate

extension MultipeerManager: MCNearbyServiceBrowserDelegate {
    public func browser(
        _ browser: MCNearbyServiceBrowser,
        foundPeer peerID: MCPeerID,
        withDiscoveryInfo info: [String: String]?
    ) {
        let hostName = info?["hostName"] ?? peerID.displayName
        let maxP = info?["maxPlayers"] ?? "\(GameConstants.maxPlayers)"
        let item = DiscoveredHost(
            id: peerID.displayName,
            peerID: peerID,
            hostName: hostName,
            infoText: "Nearby Arena (Max \(maxP))"
        )
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentBrowser(browser) else { return }
            self.discoveredMap[item.id] = item
            let list = self.discoveredMap.values.sorted { $0.hostName < $1.hostName }
            self.onDiscoveredHostsChanged?(list)
        }
    }

    public func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        let lostId = peerID.displayName
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentBrowser(browser) else { return }
            self.discoveredMap.removeValue(forKey: lostId)
            let list = self.discoveredMap.values.sorted { $0.hostName < $1.hostName }
            self.onDiscoveredHostsChanged?(list)
        }
    }

    public func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentBrowser(browser) else { return }
            self.onConnectionError?("Could not browse nearby arenas: \(error.localizedDescription)")
        }
    }
}
