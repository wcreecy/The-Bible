import SwiftUI

struct GameStartScreenStyle: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: horizontalSizeClass == .regular ? 980 : 620)
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
            .padding(.vertical, 24)
    }
}

struct GameStartDescriptionStyle: ViewModifier {
    let title: LocalizedStringResource
    let systemImage: String
    let tint: Color

    func body(content: Content) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: tint.opacity(0.2), radius: 8, y: 4)

                Text(title)
                    .font(.title.weight(.bold))
                    .fontDesign(.rounded)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            content
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: 520, alignment: .leading)
        }
        .padding(.top, 4)
    }
}

struct GameStartActionBar: View {
    let title: LocalizedStringKey
    let tint: Color?
    let isEnabled: Bool
    let action: () -> Void

    init(
        _ title: LocalizedStringKey = "Start Game",
        tint: Color? = nil,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.tint = tint
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "play.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.roundedRectangle(radius: 16))
        .controlSize(.large)
        .tint(tint)
        .disabled(!isEnabled)
    }
}

/// The primary action a game setup screen asks its hosting screen to pin above the tab bar.
private struct GamePinnedStartAction: Equatable {
    let title: LocalizedStringKey
    let tint: Color
    let isEnabled: Bool
    let action: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        // The action and tint belong to a stable game screen. The values that can change while
        // setup is visible are the label and whether its content is ready to start.
        String(describing: lhs.title) == String(describing: rhs.title)
            && lhs.isEnabled == rhs.isEnabled
    }
}

private struct GamePinnedStartActionPreferenceKey: PreferenceKey {
    static let defaultValue: GamePinnedStartAction? = nil

    static func reduce(value: inout GamePinnedStartAction?, nextValue: () -> GamePinnedStartAction?) {
        value = nextValue() ?? value
    }
}

struct GameSplashLaunchLayout<Preview: View, Configuration: View, Facts: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let tint: Color
    let experienceLevel: Binding<GameExperienceLevel>?
    let experienceDetails: GameExperienceDetails?
    let experienceTitle: LocalizedStringKey
    /// The saved best round score in points, shown under the difficulty. Nil or 0 shows nothing.
    let bestPoints: Int?
    let isConfigurationEnabled: Bool
    let isStartEnabled: Bool
    /// The start button's label, e.g. "Resume" when an unfinished round is waiting.
    let startTitle: LocalizedStringKey
    let startSubtitle: LocalizedStringKey
    let startAction: () -> Void
    @ViewBuilder let preview: Preview
    @ViewBuilder let configuration: Configuration
    @ViewBuilder let facts: Facts

    init(
        tint: Color,
        experienceLevel: Binding<GameExperienceLevel>? = nil,
        experienceDetails: GameExperienceDetails? = nil,
        experienceTitle: LocalizedStringKey = "How you’ll play",
        bestPoints: Int? = nil,
        isConfigurationEnabled: Bool = true,
        isStartEnabled: Bool = true,
        startTitle: LocalizedStringKey = "Start Game",
        startSubtitle: LocalizedStringKey = "Begin your challenge.",
        startAction: @escaping () -> Void,
        @ViewBuilder preview: () -> Preview,
        @ViewBuilder configuration: () -> Configuration,
        @ViewBuilder facts: () -> Facts
    ) {
        self.tint = tint
        self.experienceLevel = experienceLevel
        self.experienceDetails = experienceDetails
        self.experienceTitle = experienceTitle
        self.bestPoints = bestPoints
        self.isConfigurationEnabled = isConfigurationEnabled
        self.isStartEnabled = isStartEnabled
        self.startTitle = startTitle
        self.startSubtitle = startSubtitle
        self.startAction = startAction
        self.preview = preview()
        self.configuration = configuration()
        self.facts = facts()
    }

    var body: some View {
        VStack(spacing: 12) {
            preview

            if horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize {
                HStack(alignment: .top, spacing: 16) {
                    GameSplashConfigurationCard(minimumHeight: 360) {
                        if let experienceLevel {
                            GameExperienceCompactPicker(
                                tint: tint,
                                selection: experienceLevel,
                                details: experienceDetails,
                                title: experienceTitle,
                                bestPoints: bestPoints
                            )
                        }
                        // A review's mode stays choosable while its other settings are locked.
                        ReviewModeSetting()
                        configuration
                            .disabled(!isConfigurationEnabled)
                        facts
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    GameSplashStartButton(
                        tint: tint,
                        isEnabled: isStartEnabled,
                        title: startTitle,
                        subtitle: startSubtitle,
                        action: startAction
                    )
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 360)
                }
            } else {
                // Phone layout keeps the configuration together while the host pins Start above
                // the tab bar, so a long setup never pushes the primary action out of reach.
                VStack(spacing: 16) {
                    facts

                    if let experienceLevel {
                        GameExperienceCompactPicker(
                            tint: tint,
                            selection: experienceLevel,
                            details: experienceDetails,
                            title: experienceTitle,
                            bestPoints: bestPoints
                        )
                    }

                    ReviewModeSetting()
                    configuration
                        .disabled(!isConfigurationEnabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .preference(
            key: GamePinnedStartActionPreferenceKey.self,
            value: horizontalSizeClass == .compact || dynamicTypeSize.isAccessibilitySize
                ? GamePinnedStartAction(
                    title: startTitle,
                    tint: tint,
                    isEnabled: isStartEnabled,
                    action: startAction
                )
                : nil
        )
    }
}

extension View {
    /// Pins a setup screen's primary action above the tab bar while its configuration scrolls.
    func pinnedGameStartAction() -> some View {
        modifier(GamePinnedStartActionModifier())
    }
}

private struct GamePinnedStartActionModifier: ViewModifier {
    @State private var startAction: GamePinnedStartAction?

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let startAction {
                    GameStartActionBar(
                        startAction.title,
                        tint: startAction.tint,
                        isEnabled: startAction.isEnabled,
                        action: startAction.action
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .background(.bar)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: startAction != nil)
            .onPreferenceChange(GamePinnedStartActionPreferenceKey.self) { startAction = $0 }
    }
}

struct GameSplashConfigurationCard<Content: View>: View {
    let minimumHeight: CGFloat?
    @ViewBuilder let content: Content

    init(
        minimumHeight: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.minimumHeight = minimumHeight
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            content
        }
        .padding(16)
        .frame(
            maxWidth: .infinity,
            minHeight: minimumHeight,
            alignment: .topLeading
        )
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
    }
}

struct GameSplashStartButton: View {
    let tint: Color
    let isEnabled: Bool
    var title: LocalizedStringKey = "Start Game"
    var subtitle: LocalizedStringKey = "Begin your challenge."
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                Image(systemName: "play.fill")
                    .font(.largeTitle)
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.82))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .background(tint.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .disabled(!isEnabled)
        .accessibilityLabel(Text(title))
    }
}

struct GameSplashFacts: View {
    typealias Fact = (icon: String, value: String, label: String)

    enum Emphasis {
        case standard
        case result
    }

    let first: Fact
    let second: Fact
    let third: Fact
    let fourth: Fact?
    let emphasis: Emphasis
    let highlight: Color?

    init(first: Fact, second: Fact, third: Fact, fourth: Fact? = nil, emphasis: Emphasis = .standard, highlight: Color? = nil) {
        self.first = first
        self.second = second
        self.third = third
        self.fourth = fourth
        self.emphasis = emphasis
        self.highlight = highlight
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes the facts stack, since three or four across can't fit
        // values like "10 questions" without cutting them off.
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let dividerInset: Edge.Set = isStacked ? .horizontal : .vertical

        // One flat strip with hairline dividers instead of three separate tiles.
        layout {
            fact(first)
            Divider().padding(dividerInset, 8)
            fact(second)
            Divider().padding(dividerInset, 8)
            fact(third)
            if let fourth {
                Divider().padding(dividerInset, 8)
                fact(fourth)
            }
        }
        .background(
            highlight?.opacity(0.16) ?? Color.secondary.opacity(0.1),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }

    private func fact(_ fact: Fact) -> some View {
        VStack(spacing: 3) {
            Text(fact.value)
                .font(emphasis == .result ? .title2.weight(.bold) : .headline)
                .fontDesign(.rounded)
                .monospacedDigit()
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
            Text(fact.label)
                .font(emphasis == .result ? .caption : .caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, emphasis == .result ? 12 : 10)
        .padding(.horizontal, 6)
        .accessibilityElement(children: .combine)
    }
}

struct GameStartMultiPickerCard<Value: Hashable, OptionLabel: View>: View {
    let title: LocalizedStringKey
    let tint: Color
    @Binding var selection: Set<Value>
    let options: [Value]
    @ViewBuilder let label: (Value) -> OptionLabel

    @State private var isExpanded = false

    init(
        title: LocalizedStringKey,
        tint: Color = .accentColor,
        selection: Binding<Set<Value>>,
        options: [Value],
        @ViewBuilder label: @escaping (Value) -> OptionLabel
    ) {
        self.title = title
        self.tint = tint
        _selection = selection
        self.options = options
        self.label = label
    }

    var body: some View {
        // A settings row that expands in place into a plain checklist.
        VStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 12) {
                    GameSettingBadge(systemImage: "square.grid.2x2.fill", tint: tint)

                    Text(title)
                        .foregroundStyle(.primary)

                    Spacer(minLength: 8)

                    Text(selection.count == options.count ? "All" : "\(selection.count) selected")
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                ForEach(options, id: \.self) { option in
                    let isSelected = selection.contains(option)
                    Divider().padding(.leading, 56)
                    Button {
                        if isSelected {
                            guard selection.count > 1 else { return }
                            selection.remove(option)
                        } else {
                            selection.insert(option)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            label(option)
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(tint)
                                .opacity(isSelected ? 1 : 0)
                        }
                        .padding(.leading, 56)
                        .padding(.trailing, 14)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    func gameStartScreenStyle() -> some View {
        modifier(GameStartScreenStyle())
    }

    /// The start screen's heading with the game's title, icon, and color from the catalog.
    func gameStartDescriptionStyle(for route: GameRoute) -> some View {
        gameStartDescriptionStyle(title: route.title, systemImage: route.systemImage, tint: route.tint)
    }

    func gameStartDescriptionStyle(
        title: LocalizedStringResource,
        systemImage: String = "gamecontroller.fill",
        tint: Color = .accentColor
    ) -> some View {
        modifier(GameStartDescriptionStyle(title: title, systemImage: systemImage, tint: tint))
    }

}
