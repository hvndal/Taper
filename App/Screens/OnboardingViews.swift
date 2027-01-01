import SwiftUI
import PrismCore

struct WelcomeView: View {
    @State private var choosing = LaunchOptions.screen == "choose"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if choosing {
            ChooseView()
                .transition(Motion.transition(edge: .trailing, reduceMotion: reduceMotion))
        } else {
            welcome
        }
    }

    private var welcome: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Image(systemName: "triangle")
                            .accessibilityHidden(true)
                        Text(verbatim: "Prism")
                    }
                    .font(.prismHeadline)
                    Spacer(minLength: 80)
                    Text("See what the Earth is doing right now")
                        .font(.prismDisplay)
                        .accessibilityAddTraits(.isHeader)
                    Text("Earthquakes, volcanoes, fires and storms, straight from the agencies that measure them. No account needed.")
                        .font(.prismBody)
                        .opacity(0.85)
                    PrismButton("Continue") {
                        withAnimation(Motion.animation(Motion.standard, reduceMotion: reduceMotion)) {
                            choosing = true
                        }
                    }
                }
                // Text sits on a photo, so it is white in both appearances.
                .foregroundStyle(.white)
                .padding(Theme.margin)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .leading)
                .environment(\.colorScheme, .dark)
            }
        }
        .background {
            Color.black
                .overlay { Image("welcome").resizable().scaledToFill() }
                .overlay {
                    LinearGradient(colors: [.black.opacity(0.35), .clear, .black.opacity(0.9)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .clipped()
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
    }
}

struct ChooseView: View {
    private enum Topic: String, CaseIterable, Identifiable {
        case quakes, volcanoes, wildfires, storms, straits, plates

        var id: String { rawValue }
        var title: String {
            switch self {
            case .quakes: "Earthquakes"
            case .volcanoes: "Volcanoes"
            case .wildfires: "Wildfires"
            case .storms: "Storms"
            case .straits: "Straits and canals"
            case .plates: "Plate boundaries"
            }
        }
        var image: String {
            switch self {
            case .quakes: "java"
            case .volcanoes: "etna"
            case .wildfires: "smoke"
            case .storms: "hurricane"
            case .straits: "suez"
            case .plates: "globe-indonesia"
            }
        }
        var kind: EventKind? {
            switch self {
            case .quakes: .quake
            case .volcanoes: .volcano
            case .wildfires: .wildfire
            case .storms: .storm
            case .straits, .plates: nil
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var chosen: Set<String> = ["quakes", "volcanoes", "wildfires", "storms"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(title: "What do you want to see?", subtitle: "You can change this any time in Layers.")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8),
                                         count: typeSize.isAccessibilitySize ? 1 : 2),
                          spacing: 8) {
                    ForEach(Topic.allCases) { topic in tile(topic) }
                }
                .padding(.horizontal, Theme.margin)
            }
            .padding(.vertical, 20)
        }
        .safeAreaInset(edge: .bottom) {
            PrismButton("Show the globe") { finish() }
                .padding(Theme.margin)
                .background(Theme.space)
        }
        .background(Theme.space.ignoresSafeArea())
    }

    private func tile(_ topic: Topic) -> some View {
        let isOn = chosen.contains(topic.id)
        return Button {
            Haptics.selection()
            if isOn { chosen.remove(topic.id) } else { chosen.insert(topic.id) }
        } label: {
            Color.clear
                .frame(height: 176)
                .overlay { Image(topic.image).resizable().scaledToFill() }
                .clipped()
                .overlay {
                    LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    Text(verbatim: topic.title)
                        .font(.prismBodyStrong)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .padding(12)
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isOn ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundStyle(.white)
                        .padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .strokeBorder(isOn ? Theme.inverse : Theme.hairline, lineWidth: isOn ? 2 : 1)
                }
                .contentShape(Rectangle())
        }
        .pressable()
        .accessibilityLabel(Text(verbatim: topic.title))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func finish() {
        var kinds = EventFilter.default.kinds
        for topic in Topic.allCases {
            guard let kind = topic.kind else { continue }
            if chosen.contains(topic.id) { kinds.insert(kind) } else { kinds.remove(kind) }
        }
        model.filter.kinds = kinds
        model.showStraits = chosen.contains(Topic.straits.id)
        model.showPlates = chosen.contains(Topic.plates.id)
        model.hasOnboarded = true
    }
}
