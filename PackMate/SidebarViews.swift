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

/// Drag & drop area for choosing an `.app` bundle.
struct AppDropZone: View {
    let app: AppBundleInfo?
    let onSelect: (URL) -> Void

    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 10) {
            if let app {
                Image(nsImage: app.icon)
                    .resizable()
                    .frame(width: 72, height: 72)
                Text(app.url.lastPathComponent)
                    .font(.headline)
                    .lineLimit(1)
            } else {
                Image(systemName: "app.dashed")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text("Drop an .app here")
                    .font(.headline)
                Text("or choose one manually")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button(app == nil ? "Choose App…" : "Change App…") {
                if let url = FilePicker.chooseFile(types: [.applicationBundle], message: "Choose the app to package as a DMG") {
                    onSelect(url)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(isTargeted ? Color.accentColor.opacity(0.1) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(
                    isTargeted ? Color.accentColor : Color.secondary.opacity(0.5),
                    style: StrokeStyle(lineWidth: 2, dash: [6])
                )
        )
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: { $0.pathExtension.lowercased() == "app" }) else { return false }
            onSelect(url)
            return true
        } isTargeted: { isTargeted = $0 }
    }
}

/// Summary of the selected app's metadata.
struct AppInfoCard: View {
    let app: AppBundleInfo

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent("Name", value: app.name)
                LabeledContent("Version", value: "\(app.version) (\(app.build))")
                LabeledContent("Bundle ID", value: app.bundleIdentifier)
                LabeledContent("Minimum macOS", value: app.minimumSystemVersion)
                LabeledContent("Size") {
                    if let size = app.sizeInBytes {
                        Text(size.formatted(.byteCount(style: .file)))
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .font(.callout)
            .textSelection(.enabled)
        } label: {
            Label("App Info", systemImage: "info.circle")
        }
    }
}

/// Preview of the Finder window shown when the DMG is opened.
struct DMGWindowPreview: View {
    let options: DMGOptions
    let app: AppBundleInfo?
    let backgroundImage: NSImage?
    var maxWidth: CGFloat = 300

    private struct Item: Identifiable {
        let name: String
        let icon: NSImage
        let point: CGPoint
        var id: String { name }
    }

    private let titleBarHeight: CGFloat = 28

    var body: some View {
        let width = options.windowWidth
        let height = options.windowHeight
        let scale = min(1, maxWidth / width)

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
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.black.opacity(0.15)))
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: width * scale, height: (height + titleBarHeight) * scale, alignment: .topLeading)
        .frame(maxWidth: .infinity)
    }

    private var titleBar: some View {
        ZStack {
            Color(white: 0.93)
            HStack(spacing: 8) {
                Circle().fill(.red).frame(width: 12, height: 12)
                Circle().fill(.yellow).frame(width: 12, height: 12)
                Circle().fill(.green).frame(width: 12, height: 12)
                Spacer()
            }
            .padding(.horizontal, 10)
            Text(options.volumeName.isEmpty ? (app?.name ?? "Volume") : options.volumeName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.black.opacity(0.8))
        }
        .frame(width: options.windowWidth, height: titleBarHeight)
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

/// Build progress, final result, and log.
struct BuildStatusView: View {
    let builder: DMGBuilder

    @State private var showLog = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if builder.isBuilding {
                ProgressView(value: builder.progress) {
                    Text(builder.status).font(.callout)
                }
            }

            if let error = builder.errorMessage {
                Label(error, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                    .font(.callout)
                    .textSelection(.enabled)
            }

            if let result = builder.result {
                resultCard(result)
            }

            if !builder.log.isEmpty {
                DisclosureGroup("Build Log (\(builder.log.count))", isExpanded: $showLog) {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(builder.log) { entry in
                                Text(entry.message)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(color(for: entry.kind))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .textSelection(.enabled)
                        .padding(6)
                    }
                    .frame(height: 220)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private func resultCard(_ result: BuildResult) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent("File", value: result.url.lastPathComponent)
                LabeledContent("Size", value: result.size.formatted(.byteCount(style: .file)))
                LabeledContent("Duration", value: Duration.seconds(result.duration).formatted(.units(allowed: [.minutes, .seconds])))
                LabeledContent("Signed", value: result.signed ? "Yes" : "No")
                if let sha = result.sha256 {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("SHA-256")
                            Spacer()
                            Button("Copy", systemImage: "doc.on.doc") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(sha, forType: .string)
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                        }
                        Text(sha)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                HStack {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([result.url])
                    }
                    Button("Open DMG") {
                        NSWorkspace.shared.open(result.url)
                    }
                }
                .padding(.top, 4)
            }
            .font(.callout)
        } label: {
            Label("DMG Created", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
        }
    }

    private func color(for kind: LogEntry.Kind) -> Color {
        switch kind {
        case .info: .primary
        case .command: .blue
        case .output: .secondary
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }
}
