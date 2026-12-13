import Foundation
import GameController

/// Seamless PlayStation DualSense, Xbox, and MFi Bluetooth Game Controller bridge.
/// Automatically discovers controllers on iPhone, iPad, and Mac ("Designed for iPad")
/// and feeds inputs directly into `SessionController`.
@MainActor
public final class GameControllerBridge: ObservableObject {
    @Published public private(set) var connectedControllerName: String?

    private weak var session: SessionController?
    private var observers: [NSObjectProtocol] = []
    private var stickDropping = false

    public init() {}

    deinit {
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    public func attach(to session: SessionController) {
        self.session = session
        guard observers.isEmpty else {
            bindExistingControllers()
            return
        }

        let nc = NotificationCenter.default
        observers.append(
            nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
                Task { @MainActor in
                    guard let self, let controller = note.object as? GCController else { return }
                    self.bind(controller)
                }
            }
        )
        observers.append(
            nc.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    if let remaining = GCController.controllers().first {
                        self.bind(remaining)
                    } else {
                        self.connectedControllerName = nil
                        self.session?.resetLocalInput()
                    }
                }
            }
        )

        GCController.startWirelessControllerDiscovery {}
        bindExistingControllers()
    }

    private func bindExistingControllers() {
        if let controller = GCController.controllers().first {
            bind(controller)
        }
    }

    private func bind(_ controller: GCController) {
        connectedControllerName = controller.vendorName ?? "Game Controller"

        if let pad = controller.extendedGamepad {
            pad.leftThumbstick.valueChangedHandler = { [weak self] _, xValue, yValue in
                Task { @MainActor in
                    guard let self, let session = self.session else { return }
                    let move = abs(xValue) < 0.14 ? 0.0 : Double(xValue)
                    session.setMoveX(move)
                    if !self.stickDropping && yValue < -0.62 {
                        self.stickDropping = true
                        session.triggerDrop(true)
                    } else if self.stickDropping && yValue > -0.35 {
                        self.stickDropping = false
                        session.triggerDrop(false)
                    }
                }
            }

            pad.dpad.valueChangedHandler = { [weak self] _, xValue, yValue in
                Task { @MainActor in
                    guard let session = self?.session else { return }
                    session.setMoveX(Double(xValue))
                    session.triggerDrop(yValue < -0.5)
                }
            }

            pad.buttonA.pressedChangedHandler = { [weak self] _, _, pressed in
                Task { @MainActor in
                    self?.session?.triggerJump(pressed)
                }
            }

            pad.buttonX.pressedChangedHandler = { [weak self] _, _, pressed in
                Task { @MainActor in
                    self?.session?.setSwingHeld(pressed, clearAimIfNil: true)
                }
            }

            pad.rightTrigger.pressedChangedHandler = { [weak self] _, _, pressed in
                Task { @MainActor in
                    self?.session?.setSwingHeld(pressed, clearAimIfNil: true)
                }
            }

            pad.buttonB.pressedChangedHandler = { [weak self] _, _, pressed in
                Task { @MainActor in
                    if pressed { self?.session?.triggerDash() }
                }
            }

            pad.leftShoulder.pressedChangedHandler = { [weak self] _, _, pressed in
                Task { @MainActor in
                    if pressed { self?.session?.triggerDash() }
                }
            }

            pad.rightShoulder.pressedChangedHandler = { [weak self] _, _, pressed in
                Task { @MainActor in
                    if pressed { self?.session?.triggerDash() }
                }
            }

            pad.buttonY.pressedChangedHandler = { [weak self] _, _, pressed in
                Task { @MainActor in
                    if pressed { self?.session?.triggerEmote(.battleCry) }
                }
            }

            pad.leftTrigger.pressedChangedHandler = { [weak self] _, _, pressed in
                Task { @MainActor in
                    if pressed { self?.session?.triggerUltimate() }
                }
            }
        }
    }
}
