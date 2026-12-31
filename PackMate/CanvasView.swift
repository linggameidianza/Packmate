import SwiftUI

/// The center canvas: a live preview of the DMG window, or an empty state that accepts a dropped app.
struct CanvasView: View {
    let app: AppBundleInfo?
    let options: DMGOptions
    let backgroundImage: NSImage?
    let builder: DMGBuilder
    let onSelectApp: (URL) -> Void
    let onChooseApp: () -> Void
    let onShowLog: () -> Void

    @State private var isTargeted = false

    private var showsStatusPanel: Bool {
        builder.isBuilding || builder.result != nil || builder.errorMessage != nil
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(nsColor: .underPageBackgroundColor)
                .ignoresSafeArea()

            if app != nil {
                preview
                    .transition(.opacity)
            } else {
                emptyState
                    .transition(.opacity)
            }

            if showsStatusPanel {
                BuildStatusPanel(builder: builder, onShowLog: onShowLog)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(Color.accentColor, lineWidth: 3)
                    .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                    .padding(12)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: showsStatusPanel)
        .animation(.smooth(duration: 0.35), value: app?.url)
        .animation(.easeOut(duration: 0.15), value: isTargeted)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: { $0.pathExtension.lowercased() == "app" }) else { return false }
            onSelectApp(url)
            return true
        } isTargeted: { isTargeted = $0 }
    }

    private var preview: some View {
        GeometryReader { proxy in
            // Fit the window inside the canvas, leaving room for the caption and status panel.
            let availableWidth = proxy.size.width - 80
            let availableHeight = proxy.size.height - 180
            let fullHeight = options.windowHeight + DMGWindowPreview.titleBarHeight
            let scale = max(0.2, min(1, availableWidth / options.windowWidth, availableHeight / fullHeight))

            VStack(spacing: 16) {
                DMGWindowPreview(options: options, app: app, backgroundImage: backgroundImage, scale: scale)
                Text("\(Int(options.windowWidth)) × \(Int(options.windowHeight)) pt  ·  \(Int((scale * 100).rounded()))%")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, showsStatusPanel ? 70 : 0)
            .animation(.smooth(duration: 0.3), value: options.windowWidth)
            .animation(.smooth(duration: 0.3), value: options.windowHeight)
            .animation(.smooth(duration: 0.3), value: options.iconSize)
            .animation(.smooth(duration: 0.3), value: options.includeApplicationsLink)
            .animation(.smooth(duration: 0.3), value: options.extraFileNames)
            .animation(.smooth(duration: 0.3), value: options.backgroundStyle)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Drop an App to Get Started", systemImage: "shippingbox")
        } description: {
            Text("Drag a .app here, or choose one. PackMate packages it into a disk image that's ready to share.")
        } actions: {
            Button("Choose App…", action: onChooseApp)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Floating panel at the bottom of the canvas showing build progress, the result, or an error.
struct BuildStatusPanel: View {
    let builder: DMGBuilder
    let onShowLog: () -> Void

    var body: some View {
        Group {
            if builder.isBuilding {
                progressContent
            } else if let result = builder.result {
                resultContent(result)
            } else if let error = builder.errorMessage {
                errorContent(error)
            }
        }
        .padding(14)
        .frame(width: 480)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
    }

    private var progressContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(builder.status)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Spacer()
                Text(builder.progress, format: .percent.precision(.fractionLength(0)))
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            ProgressView(value: builder.progress)
                .progressViewStyle(.linear)
        }
        .animation(.smooth, value: builder.progress)
    }

    private func resultContent(_ result: BuildResult) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.green)
                .symbolEffect(.bounce, value: result.url)

            VStack(alignment: .leading, spacing: 2) {
                Text(result.url.lastPathComponent)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(summary(for: result))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([result.url])
            }

            Menu {
                Button("Open Disk Image") {
                    NSWorkspace.shared.open(result.url)
                }
                if let sha = result.sha256 {
                    Button("Copy SHA-256") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(sha, forType: .string)
                    }
                }
                Divider()
                Button("Show Build Log", action: onShowLog)
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")

            dismissButton
        }
    }

    private func errorContent(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "xmark.octagon.fill")
                .font(.title2)
                .foregroundStyle(.red)

            VStack(alignment: .leading, spacing: 2) {
                Text("Build Failed")
                    .font(.callout.weight(.semibold))
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .textSelection(.enabled)
            }

            Spacer(minLength: 8)

            Button("Show Log", action: onShowLog)
            dismissButton
        }
    }

    private var dismissButton: some View {
        Button {
            builder.dismissStatus()
        } label: {
            Image(systemName: "xmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
        .help("Dismiss")
    }

    private func summary(for result: BuildResult) -> String {
        var parts = [
            result.size.formatted(.byteCount(style: .file)),
            Duration.seconds(result.duration).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated)),
        ]
        if result.signed {
            parts.append("Signed")
        }
        return parts.joined(separator: " · ")
    }
}

/// Sheet listing every step and command from the last build.
struct BuildLogView: View {
    let log: [LogEntry]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            if log.isEmpty {
                ContentUnavailableView(
                    "No Activity Yet",
                    systemImage: "text.alignleft",
                    description: Text("The steps and commands PackMate runs will appear here.")
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(log) { entry in
                            LogRow(entry: entry)
                        }
                    }
                    .textSelection(.enabled)
                    .padding(16)
                }
                .background(.background)
            }

            Divider()

            HStack {
                Button("Copy Log") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(log.map(\.message).joined(separator: "\n"), forType: .string)
                }
                .disabled(log.isEmpty)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(minWidth: 640, idealWidth: 720, minHeight: 420, idealHeight: 520)
    }
}

private struct LogRow: View {
    let entry: LogEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: 14)
            Text(entry.message)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(entry.kind == .output ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var symbol: String {
        switch entry.kind {
        case .info: "circle.fill"
        case .command: "chevron.right"
        case .output: "text.alignleft"
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }

    private var color: Color {
        switch entry.kind {
        case .info: .secondary
        case .command: .accentColor
        case .output: .secondary
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }
}
