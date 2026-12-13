import Foundation
import GameController
import UIKit

/// Connects Apple GameController hardware keyboards (Mac "Designed for iPad" & iPad Magic Keyboard)
/// and Bluetooth gamepads (Xbox, PlayStation DualSense, Backbone) directly into SessionController.
@MainActor
public final class HardwareInputController: ObservableObject {
    @Published public private(set) var hasKeyboardConnected: Bool = false
    @Published public private(set) var hasGamepadConnected: Bool = false

    private weak var session: SessionController?

    // Per-key sets prevent aliased keys (e.g. A + LeftArrow, W + Space, J + F) from cancelling each other on release
    private var pressedLeftKeys: Set<GCKeyCode> = []
    private var pressedRightKeys: Set<GCKeyCode> = []
    private var pressedJumpKeys: Set<GCKeyCode> = []
    private var pressedDownKeys: Set<GCKeyCode> = []
    private var pressedSwingKeys: Set<GCKeyCode> = []

    // Per-source gamepad state prevents thumbstick, D-pad, Button Y, Button X, and Right Trigger from clobbering each other
    private var stickX: Double = 0
    private var dpadX: Double = 0
    private var stickDown: Bool = false
    private var dpadDown: Bool = false
    private var buttonYDown: Bool = false
    private var buttonAHeld: Bool = false
    private var buttonXHeld: Bool = false
    private var rightTriggerHeld: Bool = false

    private var observers: [NSObjectProtocol] = []

    public init() {}

    public func attach(to session: SessionController) {
        self.session = session
        detachObservers()

        let nc = NotificationCenter.default
        observers.append(
            nc.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.wireKeyboard() }
            }
        )
        observers.append(
            nc.addObserver(forName: .GCKeyboardDidDisconnect, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.clearAllHeldInputs()
                    self?.hasKeyboardConnected = (GCKeyboard.coalesced != nil)
                }
            }
        )
        observers.append(
            nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.wireGamepads() }
            }
        )
        observers.append(
            nc.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.clearAllHeldInputs()
                    self?.wireGamepads()
                }
            }
        )
        observers.append(
            nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.clearAllHeldInputs() }
            }
        )

        wireKeyboard()
        wireGamepads()
    }

    public func detach() {
        clearAllHeldInputs()
        detachObservers()
        session = nil
    }

    public func clearAllHeldInputs() {
        pressedLeftKeys.removeAll()
        pressedRightKeys.removeAll()
        pressedJumpKeys.removeAll()
        pressedDownKeys.removeAll()
        pressedSwingKeys.removeAll()
        stickX = 0
        dpadX = 0
        stickDown = false
        dpadDown = false
        buttonYDown = false
        buttonAHeld = false
        buttonXHeld = false
        rightTriggerHeld = false
        session?.resetLocalInput()
    }

    private func detachObservers() {
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
        observers.removeAll()
    }

    private func wireKeyboard() {
        guard let keyboard = GCKeyboard.coalesced, let input = keyboard.keyboardInput else {
            hasKeyboardConnected = false
            return
        }
        hasKeyboardConnected = true
        keyboard.handlerQueue = .main

        input.keyChangedHandler = { [weak self] _, _, keyCode, pressed in
            MainActor.assumeIsolated {
                self?.handleKey(keyCode: keyCode, pressed: pressed)
            }
        }
    }

    private var anyDownHeld: Bool {
        !pressedDownKeys.isEmpty || stickDown || dpadDown || buttonYDown
    }

    private var anyJumpHeld: Bool {
        !pressedJumpKeys.isEmpty || buttonAHeld
    }

    private var anySwingHeld: Bool {
        !pressedSwingKeys.isEmpty || buttonXHeld || rightTriggerHeld
    }

    private func isLocalFighterAirborne() -> Bool {
        guard let session else { return false }
        guard let local = session.snapshot.fighters.first(where: { $0.id == session.localPlayerId }) else { return false }
        return !local.isGrounded
    }

    private func handleKey(keyCode: GCKeyCode, pressed: Bool) {
        // Always process release events even outside `.game` so held sets never stick across matches!
        let inGame = (session?.screen == .game)

        switch keyCode {
        case .keyA, .leftArrow:
            if pressed { if inGame { pressedLeftKeys.insert(keyCode) } } else { pressedLeftKeys.remove(keyCode) }
            if inGame || !pressed { syncCombinedMoveX() }
        case .keyD, .rightArrow:
            if pressed { if inGame { pressedRightKeys.insert(keyCode) } } else { pressedRightKeys.remove(keyCode) }
            if inGame || !pressed { syncCombinedMoveX() }
        case .keyW, .upArrow, .spacebar:
            if pressed { if inGame { pressedJumpKeys.insert(keyCode) } } else { pressedJumpKeys.remove(keyCode) }
            if inGame || !pressed { session?.triggerJump(anyJumpHeld) }
        case .keyS, .downArrow:
            if pressed { if inGame { pressedDownKeys.insert(keyCode) } } else { pressedDownKeys.remove(keyCode) }
            if inGame || !pressed {
                session?.triggerDrop(anyDownHeld)
                if anySwingHeld {
                    let downAim: Double? = (anyDownHeld && isLocalFighterAirborne()) ? (-.pi * 0.5) : nil
                    session?.updateSwingAim(downAim)
                }
            }
        case .keyJ, .keyF, .returnOrEnter:
            let wasSwinging = anySwingHeld
            if pressed { if inGame { pressedSwingKeys.insert(keyCode) } } else { pressedSwingKeys.remove(keyCode) }
            let nowSwinging = anySwingHeld
            if (inGame || !pressed) && (wasSwinging != nowSwinging) {
                // Only lock straight-down aim for aerial Ground-Pound (never while grounded!)
                let aim: Double? = (nowSwinging && anyDownHeld && isLocalFighterAirborne()) ? (-.pi * 0.5) : nil
                session?.setSwingHeld(nowSwinging, aimAngle: aim, clearAimIfNil: true)
            }
        case .leftShift, .rightShift, .keyK:
            if pressed && inGame { session?.triggerDash() }
        default:
            break
        }
    }

    private func syncCombinedMoveX() {
        let keyDir: Double = (!pressedRightKeys.isEmpty ? 1.0 : 0.0) - (!pressedLeftKeys.isEmpty ? 1.0 : 0.0)
        let combined: Double
        if abs(keyDir) > 0.01 {
            combined = keyDir
        } else if abs(dpadX) > 0.05 {
            combined = dpadX
        } else {
            combined = stickX
        }
        session?.setMoveX(combined)
    }

    private func wireGamepads() {
        let controllers = GCController.controllers()
        hasGamepadConnected = !controllers.isEmpty

        for controller in controllers {
            guard let pad = controller.extendedGamepad else { continue }
            controller.handlerQueue = .main

            pad.leftThumbstick.valueChangedHandler = { [weak self] _, xValue, yValue in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let inGame = (self.session?.screen == .game)
                    let newX = (inGame && abs(xValue) >= 0.14) ? Double(xValue) : 0.0
                    let newDown = inGame && (yValue < -0.72)
                    if abs(newX - self.stickX) >= 0.01 {
                        self.stickX = newX
                        self.syncCombinedMoveX()
                    }
                    if newDown != self.stickDown {
                        self.stickDown = newDown
                        self.session?.triggerDrop(self.anyDownHeld)
                    }
                }
            }

            pad.dpad.valueChangedHandler = { [weak self] _, xValue, yValue in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let inGame = (self.session?.screen == .game)
                    let newX = inGame ? Double(xValue) : 0.0
                    let newDown = inGame && (yValue < -0.5)
                    if abs(newX - self.dpadX) >= 0.01 {
                        self.dpadX = newX
                        self.syncCombinedMoveX()
                    }
                    if newDown != self.dpadDown {
                        self.dpadDown = newDown
                        self.session?.triggerDrop(self.anyDownHeld)
                    }
                }
            }

            pad.buttonA.valueChangedHandler = { [weak self] _, _, pressed in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let inGame = (self.session?.screen == .game)
                    let next = inGame && pressed
                    guard next != self.buttonAHeld else { return }
                    self.buttonAHeld = next
                    self.session?.triggerJump(self.anyJumpHeld)
                }
            }

            pad.buttonX.valueChangedHandler = { [weak self] _, _, pressed in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let inGame = (self.session?.screen == .game)
                    let next = inGame && pressed
                    guard next != self.buttonXHeld else { return }
                    let wasSwinging = self.anySwingHeld
                    self.buttonXHeld = next
                    let nowSwinging = self.anySwingHeld
                    if wasSwinging != nowSwinging {
                        let aim: Double? = (nowSwinging && self.anyDownHeld && self.isLocalFighterAirborne()) ? (-.pi * 0.5) : nil
                        self.session?.setSwingHeld(nowSwinging, aimAngle: aim, clearAimIfNil: true)
                    }
                }
            }

            pad.rightTrigger.valueChangedHandler = { [weak self] _, _, pressed in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let inGame = (self.session?.screen == .game)
                    let next = inGame && pressed
                    guard next != self.rightTriggerHeld else { return }
                    let wasSwinging = self.anySwingHeld
                    self.rightTriggerHeld = next
                    let nowSwinging = self.anySwingHeld
                    if wasSwinging != nowSwinging {
                        let aim: Double? = (nowSwinging && self.anyDownHeld && self.isLocalFighterAirborne()) ? (-.pi * 0.5) : nil
                        self.session?.setSwingHeld(nowSwinging, aimAngle: aim, clearAimIfNil: true)
                    }
                }
            }

            pad.buttonB.valueChangedHandler = { [weak self] _, _, pressed in
                MainActor.assumeIsolated {
                    guard let self, let session = self.session, session.screen == .game else { return }
                    if pressed { session.triggerDash() }
                }
            }

            pad.buttonY.valueChangedHandler = { [weak self] _, _, pressed in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let inGame = (self.session?.screen == .game)
                    let next = inGame && pressed
                    guard next != self.buttonYDown else { return }
                    self.buttonYDown = next
                    self.session?.triggerDrop(self.anyDownHeld)
                }
            }
        }
    }
}
