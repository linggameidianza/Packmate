import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var builder = DMGBuilder()
    @State private var descriptionAssistant = DescriptionAssistant()
    @State private var app: AppBundleInfo?
    @State private var options = DMGOptions()
    @State private var backgroundImage: NSImage?
    @State private var inspectorTab: InspectorTab = .general
    @State private var showInspector = true
    @State private var showLog = false
    @State private var invalidSelection = false

    init() {}

    /// Starts with an app already loaded; used by previews.
    init(previewApp url: URL) {
        let info = AppBundleInfo(url: url)
        _app = State(initialValue: info)
        var options = DMGOptions()
        options.volumeName = info?.name ?? ""
        _options = State(initialValue: options)
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(
                app: app,
                options: options,
                builder: builder,
                onChooseApp: chooseApp,
                onShowTab: showTab,
                onShowLog: { showLog = true }
            )
            .navigationSplitViewColumnWidth(min: 240, ideal: 270, max: 340)
        } detail: {
            CanvasView(
                app: app,
                options: options,
                backgroundImage: backgroundImage,
                builder: builder,
                onSelectApp: loadApp,
                onChooseApp: chooseApp,
                onShowLog: { showLog = true }
            )
            .toolbar { toolbarContent }
            .inspector(isPresented: $showInspector) {
                InspectorView(
                    tab: $inspectorTab,
                    options: $options,
                    backgroundImage: $backgroundImage,
                    descriptionAssistant: descriptionAssistant,
                    app: app,
                    signingIdentities: builder.signingIdentities
                )
                .inspectorColumnWidth(min: 300, ideal: 340, max: 460)
            }
        }
        .navigationTitle("PackMate")
        .navigationSubtitle(app.map { "\($0.name) \($0.version)" } ?? "No App Selected")
        .frame(minWidth: 1000, minHeight: 640)
        .task {
            await builder.loadSigningIdentities()
        }
        .sheet(isPresented: $showLog) {
            BuildLogView(log: builder.log)
        }
        .alert("Invalid File", isPresented: $invalidSelection) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Choose a macOS application bundle with the .app extension.")
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("Choose App", systemImage: "plus", action: chooseApp)
                .keyboardShortcut("o", modifiers: .command)
                .help("Choose an app to package (⌘O)")
        }
        ToolbarItem(placement: .primaryAction) {
            Button(action: startBuild) {
                Label("Create DMG", systemImage: "shippingbox")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.borderedProminent)
            .disabled(app == nil || builder.isBuilding)
            .keyboardShortcut("b", modifiers: .command)
            .help("Create the disk image (⌘B)")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Inspector", systemImage: "sidebar.trailing") {
                showInspector.toggle()
            }
            .help(showInspector ? "Hide Inspector" : "Show Inspector")
        }
    }

    private func chooseApp() {
        if let url = FilePicker.chooseFile(types: [.applicationBundle], message: "Choose the app to package as a DMG") {
            loadApp(url)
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
        builder.dismissStatus()

        // Compute the bundle size in the background; keep it only if the app wasn't changed meanwhile.
        Task {
            let size = await AppBundleInfo.directorySize(of: url)
            if app?.url == url {
                app?.sizeInBytes = size
            }
        }
    }

    private func showTab(_ tab: InspectorTab) {
        inspectorTab = tab
        showInspector = true
    }

    private func startBuild() {
        guard let app else { return }
        Task {
            await builder.build(app: app, options: options, backgroundImage: backgroundImage)
        }
    }
}

#Preview("Empty") {
    ContentView()
        .frame(width: 1280, height: 800)
}

#Preview("With App") {
    ContentView(previewApp: URL(fileURLWithPath: "/System/Applications/Calculator.app"))
        .frame(width: 1280, height: 800)
}
