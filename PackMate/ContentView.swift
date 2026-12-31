import SwiftUI

struct ContentView: View {
    @State private var builder = DMGBuilder()
    @State private var app: AppBundleInfo?
    @State private var options = DMGOptions()
    @State private var backgroundImage: NSImage?
    @State private var invalidSelection = false

    var body: some View {
        NavigationSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    AppDropZone(app: app, onSelect: loadApp)

                    if let app {
                        AppInfoCard(app: app)
                    }

                    GroupBox {
                        DMGWindowPreview(options: options, app: app, backgroundImage: backgroundImage)
                            .padding(.vertical, 6)
                    } label: {
                        Label("DMG Window Preview", systemImage: "macwindow")
                    }

                    BuildStatusView(builder: builder)
                }
                .padding()
            }
            .navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 440)
        } detail: {
            OptionsForm(
                options: $options,
                backgroundImage: $backgroundImage,
                app: app,
                signingIdentities: builder.signingIdentities
            )
        }
        .navigationTitle("PackMate")
        .navigationSubtitle(app.map { "\($0.name) \($0.version)" } ?? "Turn any .app into a DMG")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Create DMG", systemImage: "externaldrive.badge.plus", action: startBuild)
                    .disabled(app == nil || builder.isBuilding)
                    .keyboardShortcut("b", modifiers: .command)
            }
        }
        .frame(minWidth: 900, minHeight: 620)
        .task {
            await builder.loadSigningIdentities()
        }
        .alert("Invalid File", isPresented: $invalidSelection) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Choose a macOS application bundle with the .app extension.")
        }
    }

    private func loadApp(_ url: URL) {
        guard let info = AppBundleInfo(url: url) else {
            invalidSelection = true
            return
        }
        app = info
        options.volumeName = info.name
        options.outputName = "\(info.name)-\(info.version)"

        // Compute the bundle size in the background; keep it only if the app wasn't changed meanwhile.
        Task {
            let size = await AppBundleInfo.directorySize(of: url)
            if app?.url == url {
                app?.sizeInBytes = size
            }
        }
    }

    private func startBuild() {
        guard let app else { return }
        Task {
            await builder.build(app: app, options: options, backgroundImage: backgroundImage)
        }
    }
}

#Preview {
    ContentView()
}
