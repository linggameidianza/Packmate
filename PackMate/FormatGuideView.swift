import SwiftUI

/// Help window that explains every disk image format PackMate can create.
struct FormatGuideView: View {
    static let windowID = "format-guide"
    /// `UserDefaults` key for the format to highlight when the guide opens.
    static let highlightKey = "formatGuideHighlight"

    @AppStorage(FormatGuideView.highlightKey) private var highlighted = DMGFormat.udzo.rawValue

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header

                    ForEach(DMGFormat.allCases) { format in
                        FormatCard(format: format, isHighlighted: format.rawValue == highlighted)
                            .id(format.rawValue)
                    }

                    Label {
                        Text("Not sure which to pick? Use **UDZO** for the widest compatibility, or **ULFO** if your app already requires a recent version of macOS.")
                    } icon: {
                        Image(systemName: "questionmark.circle")
                    }
                    .foregroundStyle(.secondary)
                }
                .padding(24)
            }
            .onAppear {
                proxy.scrollTo(highlighted, anchor: .top)
            }
            .onChange(of: highlighted) { _, newValue in
                withAnimation {
                    proxy.scrollTo(newValue, anchor: .top)
                }
            }
        }
        .frame(minWidth: 520, idealWidth: 600, minHeight: 480, idealHeight: 720)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Disk Image Formats")
                .font(.largeTitle.bold())
            Text("The format decides how the DMG is compressed, which macOS versions can open it, and whether its contents can be changed later.")
                .foregroundStyle(.secondary)
        }
    }
}

/// Details for a single format: summary, technical facts, ratings, and recommended use.
private struct FormatCard: View {
    let format: DMGFormat
    let isHighlighted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(format.title)
                    .font(.title3.bold())
                if format.isRecommended {
                    Badge(text: "Recommended", color: .green)
                }
                if isHighlighted {
                    Badge(text: "Selected", color: .accentColor)
                }
            }

            Text(format.detail)
                .foregroundStyle(.secondary)

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                factRow("Compression", value: format.compression)
                factRow("Compatibility", value: format.compatibility)
                ratingRow("File Size", rating: format.sizeRating, labels: DMGFormat.sizeLabels)
                ratingRow("Creation Speed", rating: format.creationSpeed, labels: DMGFormat.speedLabels)
                ratingRow("Opening Speed", rating: format.openingSpeed, labels: DMGFormat.speedLabels)
                factRow("Writable", value: format.isWritable ? "Yes" : "No")
            }
            .font(.callout)

            Label {
                Text("**Best for:** \(format.bestFor)")
            } icon: {
                Image(systemName: "lightbulb")
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isHighlighted ? Color.accentColor : Color.clear, lineWidth: 2)
        )
    }

    private func factRow(_ title: String, value: String) -> some View {
        GridRow {
            Text(title)
                .foregroundStyle(.secondary)
            Text(value)
        }
    }

    private func ratingRow(_ title: String, rating: Int, labels: [String]) -> some View {
        let label = labels[max(0, min(labels.count, rating) - 1)]
        return GridRow {
            Text(title)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                HStack(spacing: 3) {
                    ForEach(1...labels.count, id: \.self) { index in
                        Circle()
                            .fill(index <= rating ? Color.accentColor : Color.secondary.opacity(0.25))
                            .frame(width: 8, height: 8)
                    }
                }
                Text(label)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title): \(label)")
        }
    }
}

private struct Badge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
    }
}

/// Replaces the default Help menu with the format guide and a link to the project page.
struct HelpCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL

    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("Disk Image Formats Guide") {
                openWindow(id: FormatGuideView.windowID)
            }
            .keyboardShortcut("?", modifiers: .command)

            Divider()

            Button("PackMate on GitHub") {
                if let url = URL(string: "https://github.com/linggameidianza/Packmate") {
                    openURL(url)
                }
            }
        }
    }
}

#Preview {
    FormatGuideView()
}
