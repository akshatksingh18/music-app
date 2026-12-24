import SwiftUI

/// The app's plain button: its label as drawn, and a tap anywhere on it counts, on at least
/// 44 × 44 points (Apple's smallest target) however small the icon. The system's plain style only
/// hears taps on the drawn strokes, so a near miss fell through to what lay behind. The layout
/// does not change. Dense grids (calendar days) keep the system's, so neighbours do not overlap.
struct TapButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TapButton(configuration: configuration)
    }

    private struct TapButton: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .contentShape(TapArea())
                .opacity(isEnabled ? configuration.isPressed ? 0.6 : 1 : 0.4)
        }
    }
}

extension ButtonStyle where Self == TapButtonStyle {
    static var tap: TapButtonStyle { TapButtonStyle() }
}

/// The label's own bounds, grown around the middle to 44 points where smaller.
struct TapArea: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: min(0, (rect.width - 44) / 2), dy: min(0, (rect.height - 44) / 2)))
    }
}

extension View {
    /// The main button of a page (Play): teal with black text and icon. A list tints a label's
    /// icon with the app's teal, which would hide it, so the label is laid out here.
    func mainButton() -> some View {
        buttonStyle(.borderedProminent).labelStyle(MainLabelStyle()).foregroundStyle(.black)
    }
}

private struct MainLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
            configuration.title
        }
        .foregroundStyle(.black)
    }
}
