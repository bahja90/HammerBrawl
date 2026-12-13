import SwiftUI

/// Ergonomic landscape multi-touch controls for iPhone & iPad:
/// - Left thumb: Smooth Analog Joystick for Left/Right movement + pull DOWN to drop through platforms.
/// - Right thumb: Ergonomic 3-button action arc:
///   • SMASH (large primary button — hold-to-charge + directional aim, tinted by active Elemental Weapon)
///   • JUMP (crisp dedicated tap button to the left of Smash — instant single, double, & Wind triple jump!)
///   • DASH (upper-left arc button with radial cooldown ring)
/// - All controls smoothly turn ghost-transparent when touched so you see the arena through them,
///   and always stay clear of the Dynamic Island and Home Indicator!
public struct TouchControlsView: View {
    @ObservedObject var session: SessionController
    @ObservedObject private var loc = LocalizationManager.shared
    let showKeyboardHints: Bool

    @State private var stickOffset: CGSize = .zero
    @State private var isDroppingWithStick: Bool = false
    @State private var isPressingSmash: Bool = false
    @GestureState private var joystickGestureActive: Bool = false
    @GestureState private var smashGestureActive: Bool = false

    public init(session: SessionController, showKeyboardHints: Bool = false) {
        self.session = session
        self.showKeyboardHints = showKeyboardHints
    }

    public var body: some View {
        // Strictly inside Safe Area so Virtual Joystick & Action Cluster NEVER overlap the Dynamic Island
        // (Landscape Left OR Right) or Home Indicator on any iPhone or iPad!
        // Keep LTR layout direction on the control deck so Left Joystick stays on Left & Action Cluster stays on Right even in Arabic!
        GeometryReader { geo in
            let isCompactPhone = geo.size.height < 480 || geo.size.width < 760
            let stickRadius: CGFloat = isCompactPhone ? 46 : 56

            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    virtualJoystick(radius: stickRadius, compact: isCompactPhone)
                        .padding(.leading, isCompactPhone ? 12 : 26)
                        .padding(.bottom, isCompactPhone ? 8 : 22)

                    Spacer()

                    if showKeyboardHints {
                        Text(loc.t(.keyboardHints))
                            .font(.system(size: isCompactPhone ? 9.5 : 10.5, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.65))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.42))
                            .clipShape(Capsule())
                            .padding(.bottom, isCompactPhone ? 6 : 14)
                    }

                    Spacer()

                    actionCluster(compact: isCompactPhone)
                        .padding(.trailing, isCompactPhone ? 12 : 26)
                        .padding(.bottom, isCompactPhone ? 6 : 18)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea(.keyboard)
        .onChange(of: joystickGestureActive) { _, active in
            if !active {
                endJoystick()
            }
        }
        .onChange(of: smashGestureActive) { _, active in
            if !active && isPressingSmash {
                isPressingSmash = false
                session.setSwingHeld(false, clearAimIfNil: true)
            }
        }
        .onDisappear {
            endJoystick()
            if isPressingSmash {
                isPressingSmash = false
                session.setSwingHeld(false, clearAimIfNil: true)
            }
            session.resetLocalInput()
        }
    }

    private func endJoystick() {
        if stickOffset != .zero {
            stickOffset = .zero
            session.setMoveX(0)
        }
        if isDroppingWithStick {
            isDroppingWithStick = false
            session.triggerDrop(false)
        }
    }

    // MARK: - Smooth Left Analog Joystick (Left/Right Move + Pull DOWN to Drop)

    private func virtualJoystick(radius stickRadius: CGFloat, compact: Bool) -> some View {
        let touching = joystickGestureActive
        let knobSize: CGFloat = compact ? 42 : 50

        return ZStack {
            // Outer ring — ghost-transparent while touched
            Circle()
                .fill(Color.black.opacity(touching ? 0.12 : 0.26))
                .overlay(
                    Circle().stroke(
                        isDroppingWithStick
                            ? Color(hex: "#64DFDF").opacity(0.75)
                            : Color.white.opacity(touching ? 0.42 : 0.28),
                        lineWidth: touching ? 1.6 : 1.9
                    )
                )
                .frame(width: stickRadius * 2.22, height: stickRadius * 2.22)

            // Left / Right directional chevrons
            HStack {
                Image(systemName: "chevron.left")
                    .foregroundColor(stickOffset.width < -10 ? Color(hex: "#FFD166").opacity(0.85) : .white.opacity(touching ? 0.14 : 0.30))
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(stickOffset.width > 10 ? Color(hex: "#FFD166").opacity(0.85) : .white.opacity(touching ? 0.14 : 0.30))
            }
            .font(.system(size: compact ? 10 : 12, weight: .black))
            .padding(.horizontal, 10)
            .frame(width: stickRadius * 2.08)

            // Bottom DROP indicator
            VStack {
                Spacer()
                VStack(spacing: 0) {
                    Text(loc.t(.drop))
                        .font(.system(size: compact ? 6.5 : 7.5, weight: .heavy, design: .rounded))
                    Image(systemName: "chevron.down")
                        .font(.system(size: compact ? 9 : 10, weight: .black))
                }
                .foregroundColor(
                    isDroppingWithStick
                        ? Color(hex: "#64DFDF").opacity(0.95)
                        : .white.opacity(touching ? 0.18 : 0.36)
                )
                .padding(.bottom, 6)
            }
            .frame(height: stickRadius * 2.12)

            // Analog Thumb Knob (ghost-transparent when held!)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity(touching ? 0.30 : 0.66),
                            Color.white.opacity(touching ? 0.14 : 0.28),
                        ],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: 28
                    )
                )
                .overlay(
                    Circle().stroke(
                        isDroppingWithStick
                            ? Color(hex: "#64DFDF").opacity(0.85)
                            : Color.white.opacity(touching ? 0.52 : 0.78),
                        lineWidth: 1.6
                    )
                )
                .frame(width: knobSize, height: knobSize)
                .offset(stickOffset)
        }
        .animation(.easeOut(duration: 0.12), value: touching)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($joystickGestureActive) { _, state, _ in
                    state = true
                }
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let dist = hypot(dx, dy)
                    let clamped = min(dist, stickRadius)
                    let angle = atan2(dy, dx)
                    stickOffset = CGSize(width: cos(angle) * clamped, height: sin(angle) * clamped)

                    // Horizontal movement (-1...1 with small deadzone)
                    let normX = Double(stickOffset.width / stickRadius)
                    session.setMoveX(abs(normX) < 0.11 ? 0 : normX)

                    // Vertical DOWN -> Drop through one-way platforms with clean hysteresis
                    let normY = Double(stickOffset.height / stickRadius)
                    if !isDroppingWithStick && normY > 0.56 {
                        isDroppingWithStick = true
                        session.triggerDrop(true)
                    } else if isDroppingWithStick && normY < 0.34 {
                        isDroppingWithStick = false
                        session.triggerDrop(false)
                    }
                }
                .onEnded { _ in
                    endJoystick()
                }
        )
    }

    // MARK: - Right Thumb Ergonomic 3-Button Arc (JUMP + DASH + SMASH — Ghost-Transparent When Held!)

    private func actionCluster(compact: Bool) -> some View {
        let localFighter = session.snapshot.fighters.first(where: { $0.id == session.localPlayerId })
        let dashCD = localFighter?.dashCooldown ?? 0
        let dashMax = (localFighter?.quicksilverTimer ?? 0) > 0 ? GameConstants.dashCooldown * 0.5 : GameConstants.dashCooldown
        let dashReadyProgress = max(0, min(1, 1.0 - dashCD / max(0.01, dashMax)))
        let chargeProgress = localFighter?.chargeProgress ?? 0
        let activeElem = (localFighter?.goldWeaponTimer ?? 0) > 0 ? localFighter?.activeGoldWeapon : nil
        let ultReady = (localFighter?.rage ?? 0) >= 100.0 && (localFighter?.isAlive ?? false)
        let region = localFighter?.fighterStyle.region ?? session.localStyle.region

        let smashSize: CGFloat = compact ? 74 : 88
        let jumpSize: CGFloat = compact ? 58 : 68
        let dashSize: CGFloat = compact ? 52 : 62
        let ultSize: CGFloat = compact ? 54 : 64

        let smashPrimaryColor = activeElem.map { Color(hex: $0.primaryHex) } ?? Color(hex: "#FFB703")
        let smashSecondaryColor = activeElem.map { Color(hex: $0.secondaryHex) } ?? Color(hex: "#E63946")

        return ZStack(alignment: .bottomTrailing) {
            // Glowing Hero Ultimate button — ONLY appears when Rage Meter hits 100%!
            if ultReady {
                PressHoldButton(
                    title: "ULT",
                    icon: region.ultimateIcon,
                    color: Color(hex: region.primaryHex),
                    size: ultSize,
                    onPress: { session.triggerUltimate() },
                    onRelease: {}
                )
                .shadow(color: Color(hex: region.primaryHex).opacity(0.85), radius: 12)
                .offset(x: compact ? -118 : -140, y: compact ? -74 : -92)
                .transition(.scale.combined(with: .opacity))
            }

            // JUMP button — ergonomic thumb position directly left of SMASH for effortless single/double/triple jumps!
            PressHoldButton(
                title: loc.t(.jump),
                icon: "arrow.up",
                color: Color(hex: "#2EC4B6"),
                size: jumpSize,
                onPress: { session.triggerJump(true) },
                onRelease: { session.triggerJump(false) }
            )
            .offset(x: compact ? -86 : -104, y: compact ? -4 : -6)

            // DASH button — upper arc above SMASH/JUMP with radial cooldown gauge
            ZStack {
                PressHoldButton(
                    title: loc.t(.dash),
                    icon: "bolt.fill",
                    color: dashReadyProgress >= 0.99 ? Color(hex: "#48CAE4") : Color.gray,
                    size: dashSize,
                    onPress: { session.triggerDash() },
                    onRelease: {}
                )
                .opacity(dashReadyProgress >= 0.99 ? 1.0 : 0.48)

                if dashReadyProgress < 0.99 {
                    Circle()
                        .trim(from: 0, to: CGFloat(dashReadyProgress))
                        .stroke(Color(hex: "#90E0EF").opacity(0.85), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: dashSize + 5, height: dashSize + 5)
                        .allowsHitTesting(false)
                }
            }
            .offset(x: compact ? -54 : -66, y: compact ? -74 : -90)

            // Primary Hold-to-Charge SMASH button (tinted by active Elemental Weapon; ghost-transparent while held!)
            ZStack {
                if chargeProgress > 0.05 {
                    Circle()
                        .trim(from: 0, to: CGFloat(chargeProgress))
                        .stroke(
                            chargeProgress >= 0.55 ? Color(hex: "#FF4D6D") : smashPrimaryColor,
                            style: StrokeStyle(lineWidth: compact ? 4.2 : 5.2, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: smashSize + 10, height: smashSize + 10)
                        .opacity(0.90)
                }

                Circle()
                    .fill(
                        LinearGradient(
                            colors: chargeProgress >= 0.55
                                ? [Color(hex: "#FF4D6D"), smashPrimaryColor]
                                : [smashPrimaryColor, smashSecondaryColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .opacity(isPressingSmash ? 0.16 : 0.50)
                    .overlay(
                        Circle()
                            .stroke(
                                Color.white.opacity(isPressingSmash ? 0.55 : 0.72),
                                lineWidth: isPressingSmash ? 2.4 : 1.8
                            )
                    )
                    .shadow(
                        color: smashPrimaryColor.opacity(isPressingSmash ? 0.18 : 0.38),
                        radius: isPressingSmash ? 5 : 9,
                        x: 0,
                        y: 2
                    )

                VStack(spacing: 1) {
                    Image(systemName: activeElem?.sfSymbol ?? "hammer.fill")
                        .font(.system(size: compact ? 22 : 26, weight: .black))
                    Text(chargeProgress >= 0.55 ? loc.t(.heavy) : loc.t(.smash))
                        .font(.system(size: compact ? 8.5 : 9.5, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if !compact {
                        Text(loc.t(.hold))
                            .font(.system(size: 7.5, weight: .bold, design: .rounded))
                            .opacity(0.75)
                    }
                }
                .foregroundColor(.white.opacity(isPressingSmash ? 0.36 : 0.94))
            }
            .frame(width: smashSize, height: smashSize)
            .scaleEffect(isPressingSmash ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isPressingSmash)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($smashGestureActive) { _, state, _ in
                        state = true
                    }
                    .onChanged { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        let aim: Double? = hypot(dx, dy) > 16 ? atan2(-Double(dy), Double(dx)) : nil
                        if !isPressingSmash {
                            isPressingSmash = true
                            session.setSwingHeld(true, aimAngle: aim, clearAimIfNil: true)
                        } else {
                            session.updateSwingAim(aim)
                        }
                    }
                    .onEnded { _ in
                        if isPressingSmash {
                            isPressingSmash = false
                            session.setSwingHeld(false, clearAimIfNil: true)
                        }
                    }
            )
        }
        .frame(width: compact ? 186 : 220, height: compact ? 136 : 164)
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: ultReady)
    }
}

private struct PressHoldButton: View {
    let title: String
    let icon: String
    let color: Color
    let size: CGFloat
    let onPress: () -> Void
    let onRelease: () -> Void

    @GestureState private var gestureDown = false
    @State private var isPressed = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(isPressed ? 0.16 : 0.44))
                .overlay(
                    Circle().stroke(
                        isPressed ? color.opacity(0.78) : Color.white.opacity(0.60),
                        lineWidth: isPressed ? 2.2 : 1.6
                    )
                )
                .shadow(color: color.opacity(isPressed ? 0.12 : 0.30), radius: isPressed ? 3 : 6)

            VStack(spacing: 1) {
                Image(systemName: icon)
                    .font(.system(size: size * 0.31, weight: .black))
                Text(title)
                    .font(.system(size: size < 58 ? 7.5 : 8.5, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .foregroundColor(.white.opacity(isPressed ? 0.34 : 0.92))
        }
        .frame(width: size, height: size)
        .scaleEffect(isPressed ? 0.92 : 1.0)
        .animation(.easeOut(duration: 0.12), value: isPressed)
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($gestureDown) { _, state, _ in
                    state = true
                }
                .onChanged { _ in
                    if !isPressed {
                        isPressed = true
                        onPress()
                    }
                }
                .onEnded { _ in
                    if isPressed {
                        isPressed = false
                        onRelease()
                    }
                }
        )
        .onChange(of: gestureDown) { _, down in
            if !down && isPressed {
                isPressed = false
                onRelease()
            }
        }
        .onDisappear {
            if isPressed {
                isPressed = false
                onRelease()
            }
        }
    }
}

public extension Color {
    init(hex: String) {
        self.init(UIColor(hex: hex))
    }
}
