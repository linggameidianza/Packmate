import SwiftUI
import UniformTypeIdentifiers

/// Form containing every DMG customization option.
struct OptionsForm: View {
    @Binding var options: DMGOptions
    @Binding var backgroundImage: NSImage?
    @State private var backgroundImageName = ""
    @State private var descriptionAssistant = DescriptionAssistant()
    @AppStorage(FormatGuideView.highlightKey) private var formatGuideHighlight = DMGFormat.udzo.rawValue
    @Environment(\.openWindow) private var openWindow
    let app: AppBundleInfo?
    let signingIdentities: [String]

    var body: some View {
        Form {
            generalSection
            contentSection
            layoutSection
            signingSection
        }
        .formStyle(.grouped)
    }

    // MARK: - General

    private var generalSection: some View {
        Section {
            TextField("Volume Name", text: $options.volumeName, prompt: Text("Name shown when the DMG is mounted"))
            TextField("File Name", text: $options.outputName, prompt: Text("MyApp-1.0"))
            LabeledContent("Save To") {
                HStack {
                    Text(options.outputFolder.path(percentEncoded: false))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                    Button("Choose…") {
                        if let url = FilePicker.chooseFolder(message: "Choose a folder to save the DMG") {
                            options.outputFolder = url
                        }
                    }
                }
            }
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
            Toggle("Overwrite existing file", isOn: $options.overwrite)
        } header: {
            Text("General")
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

    // MARK: - Contents & Description

    private var contentSection: some View {
        Section {
            Toggle(isOn: $options.includeApplicationsLink) {
                Text("Link to Applications folder")
                Text("Users can drag the app onto this link to install it.")
            }
            Toggle(isOn: $options.useAppIconForVolume) {
                Text("Use app icon as volume icon")
                Text("The disk icon shown on the desktop and in the Finder sidebar.")
            }

            Toggle(isOn: $options.includeReadme) {
                Text("Include description file")
                Text("A text file with the app description, version, and installation steps.")
            }
            if options.includeReadme {
                TextField("Description File Name", text: $options.readmeFileName)
                VStack(alignment: .leading, spacing: 6) {
                    Text("App Description")
                    TextEditor(text: $options.descriptionText)
                        .font(.body)
                        .frame(minHeight: 110)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(.background, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
                        // Lock the editor while Apple Intelligence is writing.
                        .disabled(descriptionAssistant.isGenerating)
                }
                DescriptionAssistantView(
                    assistant: descriptionAssistant,
                    app: app,
                    text: $options.descriptionText
                )
                Toggle("Add installation instructions", isOn: $options.includeInstallInstructions)
            }

            Toggle("Include license file", isOn: $options.includeLicense)
            if options.includeLicense {
                TextField("License File Name", text: $options.licenseFileName)
                VStack(alignment: .leading, spacing: 6) {
                    Text("License Text")
                    TextEditor(text: $options.licenseText)
                        .font(.body.monospaced())
                        .frame(minHeight: 110)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(.background, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
                }
            }
        } header: {
            Text("Contents & Description")
        }
    }

    // MARK: - Appearance

    private var layoutSection: some View {
        Section {
            Toggle(isOn: $options.customizeLayout) {
                Text("Customize Finder window")
                Text("Set the window size, icon positions, and background.")
            }

            if options.customizeLayout {
                sliderRow("Window Width", value: $options.windowWidth, range: 400...1000, step: 10, unit: "pt")
                sliderRow("Window Height", value: $options.windowHeight, range: 300...700, step: 10, unit: "pt")
                sliderRow("Icon Size", value: $options.iconSize, range: 48...200, step: 4, unit: "pt")
                sliderRow("Text Size", value: $options.textSize, range: 10...16, step: 1, unit: "pt")

                Picker("Background", selection: $options.backgroundStyle) {
                    ForEach(DMGBackgroundStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)

                switch options.backgroundStyle {
                case .none:
                    EmptyView()
                case .solid:
                    ColorPicker("Background Color", selection: $options.backgroundColor, supportsOpacity: false)
                case .gradient:
                    ColorPicker("Start Color", selection: $options.gradientStart, supportsOpacity: false)
                    ColorPicker("End Color", selection: $options.gradientEnd, supportsOpacity: false)
                case .image:
                    LabeledContent("Background Image") {
                        HStack {
                            Text(backgroundImageName.isEmpty ? "None selected" : backgroundImageName)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.secondary)
                            Button("Choose…") {
                                if let url = FilePicker.chooseFile(types: [.image], message: "Choose a background image"),
                                   let image = NSImage(contentsOf: url) {
                                    backgroundImage = image
                                    backgroundImageName = url.lastPathComponent
                                }
                            }
                        }
                    }
                }

                if options.backgroundStyle != .none {
                    TextField("Headline", text: $options.headline, prompt: Text("Leave empty for no headline"))
                    ColorPicker("Headline Color", selection: $options.headlineColor)
                    if options.includeApplicationsLink {
                        Toggle("Show arrow to Applications", isOn: $options.showArrow)
                        if options.showArrow {
                            ColorPicker("Arrow Color", selection: $options.arrowColor)
                        }
                    }
                }
            }
        } header: {
            Text("Finder Window Appearance")
        } footer: {
            if options.customizeLayout {
                Text("The first time you create a DMG, macOS will ask for permission to let PackMate control Finder so it can apply the layout.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Signing

    private var signingSection: some View {
        Section {
            Toggle(isOn: $options.signDMG) {
                Text("Sign DMG (codesign)")
                Text("A Developer ID certificate is recommended for distribution outside the App Store.")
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

            Toggle("Calculate SHA-256 checksum", isOn: $options.generateChecksum)
            Toggle("Show in Finder when done", isOn: $options.revealWhenDone)
        } header: {
            Text("Signing & More")
        }
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        unit: String
    ) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range, step: step)
                    .frame(minWidth: 160)
                Text("\(Int(value.wrappedValue)) \(unit)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 56, alignment: .trailing)
            }
        }
    }
}
