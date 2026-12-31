import SwiftUI
import UniformTypeIdentifiers

/// NSOpenPanel helpers for choosing a file or folder.
enum FilePicker {
    static func chooseFile(types: [UTType], message: String) -> URL? {
        let panel = NSOpenPanel()
        panel.message = message
        panel.allowedContentTypes = types
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func chooseFolder(message: String) -> URL? {
        let panel = NSOpenPanel()
        panel.message = message
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }
}

/// Sidebar: the source app, a summary of the output settings, and build activity.
struct SidebarView: View {
    let app: AppBundleInfo?
    let options: DMGOptions
    let builder: DMGBuilder
    let onChooseApp: () -> Void
    let onShowTab: (InspectorTab) -> Void
    let onShowLog: () -> Void

    var body: some View {
        List {
            Section("Source") {
                if let app {
                    appSummary(app)
                    infoRow("Bundle ID", app.bundleIdentifier)
                    infoRow("Requires", app.minimumSystemVersion == "-" ? "—" : "macOS \(app.minimumSystemVersion)")
                    infoRow("Size", app.sizeInBytes.map { $0.formatted(.byteCount(style: .file)) } ?? "Calculating…")
                    if let category = app.category {
                        infoRow("Category", category)
                    }
                } else {
                    Button(action: onChooseApp) {
                        Label("Choose App…", systemImage: "plus.app")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }
            }

            Section("Output") {
                outputRow("Format", value: options.format.rawValue, systemImage: "archivebox", tab: .general)
                outputRow("File System", value: options.fileSystem.rawValue, systemImage: "internaldrive", tab: .general)
                outputRow("Save To", value: options.outputFolder.lastPathComponent, systemImage: "folder", tab: .general)
                outputRow("Window", value: windowSummary, systemImage: "macwindow", tab: .appearance)
                outputRow("Items", value: "\(itemCount)", systemImage: "doc.on.doc", tab: .contents)
                outputRow("Signing", value: options.signDMG ? "On" : "Off", systemImage: "checkmark.seal", tab: .signing)
            }

            Section("Activity") {
                activityRow
                Button(action: onShowLog) {
                    Label("Build Log", systemImage: "text.alignleft")
                }
                .buttonStyle(.plain)
                .disabled(builder.log.isEmpty)
            }
        }
        .listStyle(.sidebar)
    }

    private var windowSummary: String {
        options.customizeLayout
            ? "\(Int(options.windowWidth)) × \(Int(options.windowHeight))"
            : "Default"
    }

    /// Number of items placed in the disk image, including the app itself.
    private var itemCount: Int {
        1 + (options.includeApplicationsLink ? 1 : 0) + options.extraFileNames.count
    }

    private func appSummary(_ app: AppBundleInfo) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon)
                .resizable()
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name)
                    .font(.headline)
                    .lineLimit(1)
                Text("Version \(app.version) (\(app.build))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        LabeledContent(title) {
            Text(value)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
        .font(.callout)
    }

    /// A summary row that jumps to the inspector tab where the setting can be changed.
    private func outputRow(_ title: String, value: String, systemImage: String, tab: InspectorTab) -> some View {
        Button {
            onShowTab(tab)
        } label: {
            LabeledContent {
                Text(value)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            } label: {
                Label(title, systemImage: systemImage)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Edit in \(tab.title)")
    }

    @ViewBuilder
    private var activityRow: some View {
        if builder.isBuilding {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(builder.status)
                    .lineLimit(1)
            }
        } else if let result = builder.result {
            Label {
                Text(result.url.lastPathComponent)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        } else if builder.errorMessage != nil {
            Label {
                Text("Build failed")
            } icon: {
                Image(systemName: "xmark.octagon.fill")
                    .foregroundStyle(.red)
            }
        } else {
            Label("Ready", systemImage: "circle.dashed")
                .foregroundStyle(.secondary)
        }
    }
}

/// Live rendering of the Finder window shown when the DMG is opened.
struct DMGWindowPreview: View {
    let options: DMGOptions
    let app: AppBundleInfo?
    let backgroundImage: NSImage?
    var scale: CGFloat = 1

    static let titleBarHeight: CGFloat = 28

    private struct Item: Identifiable {
        let name: String
        let icon: NSImage
        let point: CGPoint
        var id: String { name }
    }

    var body: some View {
        let width = options.windowWidth
        let height = options.windowHeight

        VStack(spacing: 0) {
            titleBar
            ZStack {
                if options.customizeLayout && options.backgroundStyle != .none {
                    DMGBackgroundView(options: options, customImage: backgroundImage)
                } else {
                    Color.white
                }
                ForEach(items) { item in
                    Image(nsImage: item.icon)
                        .resizable()
                        .frame(width: options.iconSize, height: options.iconSize)
                        .position(item.point)
                    Text(item.name)
                        .font(.system(size: options.textSize))
                        .foregroundStyle(.black)
                        .lineLimit(1)
                        .position(x: item.point.x, y: item.point.y + options.iconSize / 2 + options.textSize)
                }
            }
            .frame(width: width, height: height)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.black.opacity(0.12)))
        .shadow(color: .black.opacity(0.18), radius: 24, y: 10)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: width * scale, height: (height + Self.titleBarHeight) * scale, alignment: .topLeading)
    }

    private var titleBar: some View {
        ZStack {
            Color(white: 0.95)
            HStack(spacing: 8) {
                Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 12, height: 12)
                Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 12, height: 12)
                Circle().fill(Color(red: 0.16, green: 0.79, blue: 0.25)).frame(width: 12, height: 12)
                Spacer()
            }
            .padding(.horizontal, 12)
            Text(options.volumeName.isEmpty ? (app?.name ?? "Volume") : options.volumeName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.black.opacity(0.75))
        }
        .frame(width: options.windowWidth, height: Self.titleBarHeight)
        .overlay(alignment: .bottom) {
            Rectangle().fill(.black.opacity(0.08)).frame(height: 1)
        }
    }

    private var items: [Item] {
        let layout = options.iconLayout
        var result = [Item(
            name: app?.url.lastPathComponent ?? "App.app",
            icon: app?.icon ?? NSWorkspace.shared.icon(for: .applicationBundle),
            point: layout.app
        )]
        if let point = layout.applications {
            result.append(Item(name: "Applications", icon: NSWorkspace.shared.icon(forFile: "/Applications"), point: point))
        }
        for (name, point) in zip(options.extraFileNames, layout.extras) {
            result.append(Item(name: name, icon: NSWorkspace.shared.icon(for: .plainText), point: point))
        }
        return result
    }
}
