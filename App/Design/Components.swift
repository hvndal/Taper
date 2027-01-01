import SwiftUI
import PrismCore

// Rows (EventRow, InfoRow, LinkRow, ShimmerRow), SectionLabel and ScreenHeader already
// include the 20 pt page margin, and rows draw their own hairline. Inside a List use
// .listRowInsets(EdgeInsets()) and .listRowSeparator(.hidden).

// MARK: - Event kind presentation

extension EventKind {
    var prismSymbol: String {
        switch self {
        case .quake: "waveform.path.ecg"
        case .volcano: "mountain.2"
        case .wildfire: "flame"
        case .storm: "hurricane"
        case .ice: "snowflake"
        case .alert: "exclamationmark.triangle"
        case .heat: "thermometer.sun"
        case .flood: "drop"
        case .drought: "sun.max"
        case .other: "circle.dashed"
        }
    }

    var prismName: String {
        switch self {
        case .quake: "Earthquake"
        case .volcano: "Volcano"
        case .wildfire: "Wildfire"
        case .storm: "Storm"
        case .ice: "Ice"
        case .alert: "Weather alert"
        case .heat: "Heat detection"
        case .flood: "Flood"
        case .drought: "Drought"
        case .other: "Event"
        }
    }
}

// MARK: - Rows

private struct Hairline: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1).accessibilityHidden(true)
    }
}

/// One event in a list. Becomes a stacked layout at accessibility text sizes.
struct EventRow: View {
    let event: GeoEvent
    let units: UnitSystem
    let now: Date

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var symbolWidth: CGFloat = 20

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize { large } else { regular }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
    }

    private var regular: some View {
        HStack(spacing: 12) {
            Image(systemName: event.kind.prismSymbol)
                .font(.prismBody)
                .foregroundStyle(event.isStrong ? Theme.signal : Theme.secondary)
                .frame(width: symbolWidth)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: event.title)
                    .font(.prismBodyStrong)
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)
                Text(verbatim: detail)
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Text(verbatim: value)
                    .font(.prismData)
                    .foregroundStyle(event.isStrong ? Theme.signal : Theme.primary)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: event.title)
                .font(.prismHeadline)
                .foregroundStyle(Theme.primary)
            Text(verbatim: detail)
                .font(.prismBody)
                .foregroundStyle(Theme.secondary)
            if let longValue {
                Text(verbatim: longValue)
                    .font(.prismHeadline)
                    .foregroundStyle(event.isStrong ? Theme.signal : Theme.primary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var detail: String {
        var parts: [String] = []
        if event.isStrong { parts.append("Strong") }
        if event.kind == .quake {
            if let km = event.depthKm { parts.append("\(Format.depth(km: km, units: units)) deep") }
            parts.append("\(Format.age(from: event.time, to: now)) ago")
        } else {
            parts.append(event.kind.prismName)
            let day = event.time.formatted(.dateTime.day().month(.abbreviated))
            // EONET dates a volcano by its latest report, not by when it started.
            parts.append(event.kind == .volcano ? "last report \(day)" : day)
        }
        return parts.joined(separator: ", ")
    }

    /// Only what the feed reported; nil when it reported no figure.
    private var value: String? {
        if let magnitude = event.magnitude, event.kind == .quake { return Format.magnitude(magnitude) }
        if let acres = event.acres { return "\(acres.formatted(.number.precision(.fractionLength(0)))) ac" }
        if let knots = event.windKnots { return "\(knots.formatted(.number.precision(.fractionLength(0)))) kt" }
        // The EONET feed is requested with status=open, so its volcanoes are current.
        if event.kind == .volcano && event.source == .eonet { return "Active" }
        // GDACS severity is a bare color word; name it so color is not the whole message.
        if event.source == .gdacs, let level = event.severity { return "\(level) alert" }
        return event.severity
    }

    private var longValue: String? {
        guard let value else { return nil }
        if event.kind == .quake { return "Magnitude \(value)" }
        if event.acres != nil { return "\(value.dropLast(3)) acres" }
        if event.windKnots != nil { return "Wind \(value.dropLast(3)) knots" }
        return value
    }

    private var spokenLabel: String {
        var parts = [event.kind.prismName, event.title]
        if let longValue { parts.append(longValue) }
        parts.append(detail)
        return parts.joined(separator: ", ")
    }
}

/// A label and its value. Stacks at accessibility text sizes.
struct InfoRow: View {
    let label: String
    let value: String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            Text(verbatim: label)
                .foregroundStyle(Theme.secondary)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(verbatim: value)
                .foregroundStyle(Theme.primary)
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .font(.prismBody)
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}

/// Symbol, title, current value and a chevron. Wrap it in a Button or Link.
struct LinkRow: View {
    let symbol: String
    let title: String
    var value: String? = nil

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var symbolWidth: CGFloat = 20

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.secondary)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Text(verbatim: title)
                    .foregroundStyle(Theme.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let value {
                    Text(verbatim: value)
                        .foregroundStyle(Theme.secondary)
                }
            }
            Image(systemName: "chevron.right")
                .font(.prismLabel)
                .foregroundStyle(Theme.tertiary)
                .accessibilityHidden(true)
        }
        .font(.prismBody)
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Controls

/// Full-width button. `.quiet` has no fill and hugs its text.
struct PrismButton: View {
    enum Style { case primary, secondary, quiet }

    private let title: String
    private let style: Style
    private let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, style: Style = .primary, action: @escaping () -> Void) {
        self.title = title
        self.style = style
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(style == .quiet ? .prismLabelStrong : .prismBodyStrong)
                .foregroundStyle(style == .primary ? Theme.inversePrimary : Theme.primary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: style == .quiet ? nil : .infinity,
                       minHeight: style == .quiet ? 44 : 52)
                .background(fill, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                .contentShape(Rectangle())
        }
        .pressable()
        .opacity(isEnabled ? 1 : 0.4)
    }

    private var fill: Color {
        switch style {
        case .primary: Theme.inverse
        case .secondary: Theme.raised
        case .quiet: .clear
        }
    }
}

/// A square symbol button. `label` is read by VoiceOver.
struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.prismHeadline)
                .foregroundStyle(Theme.primary)
                .frame(minWidth: 44, minHeight: 44)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius).strokeBorder(Theme.hairline))
                .contentShape(Rectangle())
        }
        .pressable()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityShowsLargeContentViewer {
            Label(label, systemImage: symbol)
        }
    }
}

struct FilterChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.prismLabelStrong)
                .foregroundStyle(isOn ? Theme.inversePrimary : Theme.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 34)
                .background(isOn ? Theme.inverse : Theme.raised,
                            in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .pressable()
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The bottom lens switcher from the Figma components page.
struct PrismLensBar: View {
    @Binding var selection: Lens
    var lenses: [Lens] = Lens.allCases

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(lenses) { lens in
                let isOn = lens == selection
                Button {
                    guard !isOn else { return }
                    Haptics.selection()
                    selection = lens
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: lens.symbol)
                            .font(.prismHeadline)
                            .frame(height: 24)
                        Text(verbatim: lens.title)
                            .font(isOn ? Font.prismCaption.weight(.semibold) : Font.prismCaption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isOn ? Theme.primary : Theme.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
                }
                .pressable()
                .accessibilityLabel(Text(verbatim: lens.title))
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityShowsLargeContentViewer {
                    Label(lens.title, systemImage: lens.symbol)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.top, 8)
        .background(Theme.panel, ignoresSafeAreaEdges: .bottom)
        .overlay(alignment: .top) { Hairline() }
    }
}

// MARK: - Text blocks

/// How old the data on screen is. Says "Offline" in words and with a symbol, not color alone.
struct FreshnessLabel: View {
    let fetchedAt: Date?
    let isOffline: Bool
    let now: Date

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .accessibilityHidden(true)
            Text(verbatim: text)
        }
        .font(.prismLabel)
        .foregroundStyle(isOffline ? Theme.signal : Theme.secondary)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        if isOffline { return "icloud.slash" }
        return fetchedAt == nil ? "clock" : "checkmark"
    }

    private var text: String {
        guard let fetchedAt else { return isOffline ? "Offline, nothing saved yet" : "Not updated yet" }
        let age = now.timeIntervalSince(fetchedAt) < 60 ? "just now" : "\(Format.age(from: fetchedAt, to: now)) ago"
        return isOffline ? "Offline, saved \(age)" : "Updated \(age)"
    }
}

struct SectionLabel: View {
    private let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(verbatim: title)
            .font(.prismLabel)
            .foregroundStyle(Theme.tertiary)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 20)
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title)
                .font(.prismTitle)
                .foregroundStyle(Theme.primary)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(verbatim: subtitle)
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(.horizontal, Theme.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Markers

enum MarkerKind {
    case quake, volcano, fire, strait, place, storm, satellite, alert

    var prismName: String {
        switch self {
        case .quake: "Earthquake"
        case .volcano: "Volcano"
        case .fire: "Fire"
        case .strait: "Strait or canal"
        case .place: "Watched place"
        case .storm: "Storm"
        case .satellite: "Satellite"
        case .alert: "Alert"
        }
    }
}

/// The outline of a marker. `Marker` adds the inner detail and the selected state.
struct MarkerShape: Shape {
    let kind: MarkerKind

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        // Unit coordinates inside the centered square.
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * side, y: origin.y + y * side)
        }
        func polygon(_ points: [CGPoint]) -> Path {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            return path
        }
        switch kind {
        case .quake:
            return Path(ellipseIn: CGRect(origin: p(0.06, 0.06), size: CGSize(width: side * 0.88, height: side * 0.88)))
        case .volcano:
            return polygon([p(0.5, 0.08), p(0.97, 0.9), p(0.03, 0.9)])
        case .fire:
            return Path(CGRect(origin: p(0.11, 0.11), size: CGSize(width: side * 0.78, height: side * 0.78)))
        case .strait:
            return polygon([p(0.5, 0), p(1, 0.5), p(0.5, 1), p(0, 0.5)])
        case .place:
            return polygon([p(0.2, 0.05), p(0.8, 0.05), p(0.8, 0.95), p(0.5, 0.72), p(0.2, 0.95)])
        case .storm:
            // A disc with two trailing arms.
            var path = Path(ellipseIn: CGRect(origin: p(0.22, 0.22), size: CGSize(width: side * 0.56, height: side * 0.56)))
            path.move(to: p(0.22, 0.5))
            path.addQuadCurve(to: p(0.72, 0.02), control: p(0.22, 0.08))
            path.move(to: p(0.78, 0.5))
            path.addQuadCurve(to: p(0.28, 0.98), control: p(0.78, 0.92))
            return path
        case .satellite:
            // A body with a panel on each side.
            var path = polygon([p(0.5, 0.28), p(0.72, 0.5), p(0.5, 0.72), p(0.28, 0.5)])
            path.addRect(CGRect(origin: p(0, 0.38), size: CGSize(width: side * 0.16, height: side * 0.24)))
            path.addRect(CGRect(origin: p(0.84, 0.38), size: CGSize(width: side * 0.16, height: side * 0.24)))
            path.move(to: p(0.16, 0.5))
            path.addLine(to: p(0.28, 0.5))
            path.move(to: p(0.72, 0.5))
            path.addLine(to: p(0.84, 0.5))
            return path
        case .alert:
            return polygon([p(0.28, 0.06), p(0.72, 0.06), p(0.97, 0.5), p(0.72, 0.94), p(0.28, 0.94), p(0.03, 0.5)])
        }
    }
}

/// The dot, dash or bar inside some markers.
private struct MarkerDetail: Shape {
    let kind: MarkerKind

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        func bar(width: CGFloat, height: CGFloat, y: CGFloat = 0) -> CGRect {
            CGRect(x: rect.midX - side * width / 2, y: rect.midY + side * (y - height / 2),
                   width: side * width, height: side * height)
        }
        var path = Path()
        switch kind {
        case .quake: path.addEllipse(in: bar(width: 0.22, height: 0.22))
        case .strait: path.addRect(bar(width: 0.4, height: 0.09))
        case .alert:
            path.addRect(bar(width: 0.09, height: 0.32, y: -0.07))
            path.addEllipse(in: bar(width: 0.12, height: 0.12, y: 0.22))
        case .volcano, .fire, .place, .storm, .satellite: break
        }
        return path
    }
}

/// A map marker: outline normally; filled, ringed and pulsed once when selected.
/// Its frame is `size * 1.6` square in both states so the anchor never moves.
struct Marker: View {
    let kind: MarkerKind
    var selected: Bool = false
    var size: CGFloat = 18
    /// Use `Theme.signal` for strong quakes. Over imagery, set the color scheme to dark.
    var color: Color = Theme.primary

    var body: some View {
        ZStack {
            if selected {
                Circle()
                    .strokeBorder(color.opacity(0.6), lineWidth: 1)
                    .frame(width: size * 1.5, height: size * 1.5)
                PulseRing(active: true, color: color)
                    .frame(width: size * 1.5, height: size * 1.5)
                MarkerShape(kind: kind)
                    .fill(color)
                    .frame(width: size, height: size)
                // Open paths (storm arms, satellite struts) vanish when only filled.
                MarkerShape(kind: kind)
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                    .frame(width: size, height: size)
                MarkerDetail(kind: kind)
                    .fill(Theme.space)
                    .frame(width: size, height: size)
            } else {
                MarkerShape(kind: kind)
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                    .frame(width: size, height: size)
                MarkerDetail(kind: kind)
                    .fill(color)
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size * 1.6, height: size * 1.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: kind.prismName))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Loading and empty

/// A skeleton event row that shines once. Still under Reduce Motion.
struct ShimmerRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shone = false

    var body: some View {
        bars
            .foregroundStyle(Theme.raised)
            .overlay {
                if !reduceMotion {
                    GeometryReader { proxy in
                        LinearGradient(colors: [.clear, Theme.selected, .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: proxy.size.width * 0.5)
                            .offset(x: shone ? proxy.size.width : -proxy.size.width * 0.5)
                    }
                    .mask { bars }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 14)
            .overlay(alignment: .bottom) { Hairline() }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.4)) { shone = true }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading")
    }

    private var bars: some View {
        HStack(spacing: 12) {
            Circle().frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 8) {
                bar(width: 200, height: 14)
                bar(width: 130, height: 10)
            }
            Spacer(minLength: 0)
            bar(width: 32, height: 14)
        }
    }

    private func bar(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 2).frame(maxWidth: width).frame(height: height)
    }
}

/// A quiet full-screen state: photo (asset name), title and one explanation.
struct EmptyState: View {
    var image: String? = nil
    let title: String
    let message: String
    /// Small print under the message, such as when the source was checked.
    var footnote: String? = nil

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.space)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let image {
                Color.clear
                    .frame(height: 360)
                    .overlay { Image(image).resizable().scaledToFill() }
                    .clipped()
                    .overlay {
                        LinearGradient(colors: [.clear, Theme.space], startPoint: .center, endPoint: .bottom)
                    }
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: title)
                    .font(.prismDisplay)
                    .foregroundStyle(Theme.primary)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: message)
                    .font(.prismBody)
                    .foregroundStyle(Theme.secondary)
                if let footnote {
                    Text(verbatim: footnote)
                        .font(.prismLabel)
                        .foregroundStyle(Theme.tertiary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
