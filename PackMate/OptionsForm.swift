import SwiftUI
import UniformTypeIdentifiers

/// The sections of the inspector.
enum InspectorTab: String, CaseIterable, Identifiable {
    case general, contents, appearance, signing

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .contents: "Contents"
        case .appearance: "Appearance"
        case .signing: "Signing"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .contents: "doc.on.doc"
        case .appearance: "paintpalette"
        case .signing: "checkmark.seal"
        }
    }
}

/// Inspector column: a tab switcher above the options for the selected tab.
struct InspectorView: View {
    @Binding var tab: InspectorTab
    @Binding var options: DMGOptions
    @Binding var backgroundImage: NSImage?
    let descriptionAssistant: DescriptionAssistant
    let app: AppBundleInfo?
    let signingIdentities: [String]

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $tab) {
                ForEach(InspectorTab.allCases) { tab in
                    Image(systemName: tab.systemImage)
                        .accessibilityLabel(tab.title)
                        .help(tab.title)
                        .tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider()

            OptionsForm(
                tab: tab,
                options: $options,
                backgroundImage: $backgroundImage,
                descriptionAssistant: descriptionAssistant,
                app: app,
                signingIdentities: signingIdentities
            )
        }
    }
}

/// The DMG options belonging to one inspector tab.
struct OptionsForm: View {
    let tab: InspectorTab
    @Binding var options: DMGOptions
    @Binding var backgroundImage: NSImage?
    let descriptionAssistant: DescriptionAssistant
    let app: AppBundleInfo?
    let signingIdentities: [String]

    @AppStorage(FormatGuideView.highlightKey) private var formatGuideHighlight = DMGFormat.udzo.rawValue
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Form {
            switch tab {
            case .general:
                diskImageSection
                formatSection
            case .contents:
                itemsSection
                readmeSection
                licenseSection
            case .appearance:
                windowSection
                if options.customizeLayout {
                    backgroundSection
                    if options.backgroundStyle != .none {
                        overlaySection
                    }
                }
            case .signing:
                signingSection
                afterBuildSection
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - General

    private var diskImageSection: some View {
        Section("Disk Image") {
            TextField("Volume Name", text: $options.volumeName, prompt: Text(app?.name ?? "Shown when mounted"))
            TextField("File Name", text: $options.outputName, prompt: Text("MyApp-1.0"))
            LabeledContent("Save To") {
                Button {
                    if let url = FilePicker.chooseFolder(message: "Choose a folder to save the DMG") {
                        options.outputFolder = url
                    }
                } label: {
                    Label(options.outputFolder.lastPathComponent, systemImage: "folder")
                        .lineLimit(1)
                }
                .help(options.outputFolder.path(percentEncoded: false))
            }
        }
    }

    private var formatSection: some View {
        Section {
            HStack {
                Picker("Format", selection: $options.format) {
                    ForEach(DMGFormat.allCases) { format in
                        Text(format.title).tag(format)
                    }
                }
                HelpLink(action: showFormatGuide)
                    .help("Compare disk image formats")
            }
            Picker("File System", selection: $options.fileSystem) {
                ForEach(DMGFileSystem.allCases) { fileSystem in
                    Text(fileSystem.rawValue).tag(fileSystem)
                }
            }
            .pickerStyle(.segmented)
            Toggle("Replace existing file", isOn: $options.overwrite)
        } header: {
            Text("Format")
        } footer: {
            Text(options.format.detail)
                .foregroundStyle(.secondary)
        }
    }

    /// Opens the format guide scrolled to the currently selected format.
    private func showFormatGuide() {
        formatGuideHighlight = options.format.rawValue
        openWindow(id: FormatGuideView.windowID)
    }

    // MARK: - Contents

    private var itemsSection: some View {
        Section("Disk Contents") {
            Toggle(isOn: $options.includeApplicationsLink) {
                Text("Applications shortcut")
                Text("Lets people drag the app straight into Applications.")
            }
            Toggle(isOn: $options.useAppIconForVolume) {
                Text("Use app icon for the disk")
                Text("Shown on the desktop and in the Finder sidebar.")
            }
        }
    }

    private var readmeSection: some View {
        Section("Read Me") {
            Toggle(isOn: $options.includeReadme) {
                Text("Include a Read Me file")
                Text("Description, version, and installation steps.")
            }
            if options.includeReadme {
                TextField("File Name", text: $options.readmeFileName)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Description")
                    textEditor($options.descriptionText, font: .body)
                        // Lock the editor while Apple Intelligence is writing.
                        .disabled(descriptionAssistant.isGenerating)
                }
                DescriptionAssistantView(
                    assistant: descriptionAssistant,
                    app: app,
                    text: $options.descriptionText
                )
                Toggle("Add installation steps", isOn: $options.includeInstallInstructions)
            }
        }
    }

    private var licenseSection: some View {
        Section("License") {
            Toggle("Include a license file", isOn: $options.includeLicense)
            if options.includeLicense {
                TextField("File Name", text: $options.licenseFileName)
                VStack(alignment: .leading, spacing: 6) {
                    Text("License Text")
                    textEditor($options.licenseText, font: .body.monospaced())
                }
            }
        }
    }

    // MARK: - Appearance

    private var windowSection: some View {
        Section {
            Toggle(isOn: $options.customizeLayout) {
                Text("Custom Finder window")
                Text("Window size, icon layout, and background.")
            }
            if options.customizeLayout {
                sliderRow("Width", value: $options.windowWidth, range: 400...1000, step: 10)
                sliderRow("Height", value: $options.windowHeight, range: 300...700, step: 10)
                sliderRow("Icon Size", value: $options.iconSize, range: 48...200, step: 4)
                sliderRow("Text Size", value: $options.textSize, range: 10...16, step: 1)
            }
        } header: {
            Text("Finder Window")
        } footer: {
            if options.customizeLayout {
                Text("macOS asks once for permission to let PackMate control Finder so it can apply this layout.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var backgroundSection: some View {
        Section("Background") {
            Picker("Style", selection: $options.backgroundStyle) {
                ForEach(DMGBackgroundStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)

            switch options.backgroundStyle {
            case .none:
                EmptyView()
            case .solid:
                ColorPicker("Color", selection: $options.backgroundColor, supportsOpacity: false)
            case .gradient:
                ColorPicker("Top", selection: $options.gradientStart, supportsOpacity: false)
                ColorPicker("Bottom", selection: $options.gradientEnd, supportsOpacity: false)
            case .image:
                LabeledContent("Image") {
                    Button {
                        if let url = FilePicker.chooseFile(types: [.image], message: "Choose a background image"),
                           let image = NSImage(contentsOf: url) {
                            backgroundImage = image
                            options.backgroundImageName = url.lastPathComponent
                        }
                    } label: {
                        Label(
                            options.backgroundImageName.isEmpty ? "Choose…" : options.backgroundImageName,
                            systemImage: "photo"
                        )
                        .lineLimit(1)
                    }
                }
            }
        }
    }

    private var overlaySection: some View {
        Section("Overlay") {
            TextField("Headline", text: $options.headline, prompt: Text("None"))
            ColorPicker("Headline Color", selection: $options.headlineColor)
            if options.includeApplicationsLink {
                Toggle("Arrow to Applications", isOn: $options.showArrow)
                if options.showArrow {
                    ColorPicker("Arrow Color", selection: $options.arrowColor)
                }
            }
        }
    }

    // MARK: - Signing

    private var signingSection: some View {
        Section {
            Toggle(isOn: $options.signDMG) {
                Text("Sign the disk image")
                Text("Use a Developer ID certificate for distribution outside the App Store.")
            }
            .disabled(signingIdentities.isEmpty)
            .onChange(of: options.signDMG) { _, isOn in
                if isOn && options.signIdentity.isEmpty {
                    options.signIdentity = signingIdentities.first ?? ""
                }
            }

            if signingIdentities.isEmpty {
                Text("No code signing certificates were found in your Keychain.")
                    .foregroundStyle(.secondary)
            } else if options.signDMG {
                Picker("Certificate", selection: $options.signIdentity) {
                    ForEach(signingIdentities, id: \.self) { identity in
                        Text(identity).tag(identity)
                    }
                }
            }
        } header: {
            Text("Code Signing")
        }
    }

    private var afterBuildSection: some View {
        Section("After Building") {
            Toggle("Calculate SHA-256 checksum", isOn: $options.generateChecksum)
            Toggle("Show in Finder", isOn: $options.revealWhenDone)
        }
    }

    // MARK: - Helpers

    private func sliderRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Slider(value: value, in: range, step: step)
                Text(Int(value.wrappedValue), format: .number)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .frame(width: 36, alignment: .trailing)
            }
        }
    }

    private func textEditor(_ text: Binding<String>, font: Font) -> some View {
        TextEditor(text: text)
            .font(font)
            .frame(minHeight: 110)
            .scrollContentBackground(.hidden)
            .padding(6)
            .background(.background, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
    }
}
