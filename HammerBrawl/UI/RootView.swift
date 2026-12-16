import SpriteKit
import SwiftUI

public struct RootView: View {
    @StateObject private var session = SessionController()
    @StateObject private var hardwareInput = HardwareInputController()
    @ObservedObject private var loc = LocalizationManager.shared

    public init() {}

    public var body: some View {
        ZStack {
            switch session.screen {
            case .menu:
                MenuView(session: session)
            case .lobby:
                LobbyView(session: session)
            case .game:
                GameArenaContainerView(
                    session: session,
                    showKeyboardHints: hardwareInput.hasKeyboardConnected || ProcessInfo.processInfo.isiOSAppOnMac
                )
            }
        }
        .environment(\.layoutDirection, loc.layoutDirection)
        .preferredColorScheme(.dark)
        .statusBarHidden(session.screen == .game)
        .onAppear {
            hardwareInput.attach(to: session)
        }
        .onDisappear {
            hardwareInput.detach()
        }
    }
}

private struct GameArenaContainerView: View {
    @ObservedObject var session: SessionController
    let showKeyboardHints: Bool

    var body: some View {
        ZStack {
            ArenaSpriteView(session: session)
                .ignoresSafeArea()

            GameHUDView(session: session)

            if session.snapshot.phase == .playing || session.snapshot.phase == .countdown {
                let localAlive = session.snapshot.fighters
                    .first(where: { $0.id == session.localPlayerId })?
                    .isAlive ?? false
                if localAlive {
                    TouchControlsView(session: session, showKeyboardHints: showKeyboardHints)
                        .onDisappear {
                            session.resetLocalInput()
                        }
                }
            }
        }
    }
}

/// Live 4-bot background SpriteKit view used behind the Title Menu.
public struct AttractArenaView: UIViewRepresentable {
    @ObservedObject var session: SessionController

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeUIView(context: Context) -> SKView {
        let view = SKView(frame: .zero)
        view.preferredFramesPerSecond = 60
        view.ignoresSiblingOrder = false
        view.backgroundColor = UIColor(hex: "#0D1018")

        let scene = ArenaScene(size: CGSize(width: GameConstants.worldWidth, height: GameConstants.worldHeight))
        scene.scaleMode = .resizeFill
        scene.configure(localPlayerId: "", attractMode: true)
        context.coordinator.scene = scene

        session.onAttractSnapshotUpdated = { [weak scene] snap in
            scene?.applySnapshot(snap)
        }

        view.presentScene(scene)
        return view
    }

    public func updateUIView(_ uiView: SKView, context: Context) {}

    public final class Coordinator {
        var scene: ArenaScene?
    }
}

private struct ArenaSpriteView: UIViewRepresentable {
    @ObservedObject var session: SessionController

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SKView {
        let view = SKView(frame: .zero)
        // Unlock 120Hz ProMotion on Pro iPhones/iPads & Apple Silicon Macs while clamping >= 60fps
        let maxFPS = max(60, min(120, UIScreen.main.maximumFramesPerSecond))
        view.preferredFramesPerSecond = maxFPS
        view.ignoresSiblingOrder = false
        view.backgroundColor = UIColor(hex: "#0D1018")

        let scene = ArenaScene(size: CGSize(width: GameConstants.worldWidth, height: GameConstants.worldHeight))
        scene.scaleMode = .resizeFill
        scene.configure(localPlayerId: session.localPlayerId, attractMode: false)
        scene.applySnapshot(session.snapshot)

        context.coordinator.scene = scene
        session.onSnapshotUpdated = { [weak scene] snap in
            scene?.applySnapshot(snap)
        }

        view.presentScene(scene)
        return view
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        context.coordinator.scene?.configure(localPlayerId: session.localPlayerId, attractMode: false)
        context.coordinator.scene?.setSpectateTarget(session.spectateTargetId)
        if !session.isPlayingKillcam {
            context.coordinator.scene?.applySnapshot(session.snapshot)
        }
    }

    final class Coordinator {
        var scene: ArenaScene?
    }
}
