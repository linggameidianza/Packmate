import AppKit
import Observation

struct LogEntry: Identifiable {
    enum Kind { case info, command, output, success, warning, error }

    let id = UUID()
    let kind: Kind
    let message: String
}

struct BuildResult {
    let url: URL
    let size: Int64
    let sha256: String?
    let duration: TimeInterval
    let signed: Bool
}

enum BuildError: LocalizedError {
    case outputExists(URL)
    case missingBackgroundImage
    case backgroundRenderFailed
    case mountFailed

    var errorDescription: String? {
        switch self {
        case .outputExists(let url): "\(url.lastPathComponent) already exists. Turn on \"Overwrite existing file\" or choose a different file name."
        case .missingBackgroundImage: "The \"Image\" background style is selected, but no image has been chosen."
        case .backgroundRenderFailed: "Failed to create the background image."
        case .mountFailed: "Failed to mount the temporary disk image."
        }
    }
}

/// Coordinates the whole `.app` → `.dmg` conversion using `hdiutil`.
@Observable
final class DMGBuilder {
    private(set) var isBuilding = false
    private(set) var progress: Double = 0
    private(set) var status = ""
    private(set) var log: [LogEntry] = []
    private(set) var result: BuildResult?
    private(set) var errorMessage: String?
    private(set) var signingIdentities: [String] = []

    private let hdiutil = "/usr/bin/hdiutil"

    /// Loads the code signing identities available in the Keychain.
    func loadSigningIdentities() async {
        guard let output = try? await Shell.run("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"]) else {
            return
        }
        signingIdentities = output.split(separator: "\n").compactMap { line in
            guard let start = line.firstIndex(of: "\""), let end = line.lastIndex(of: "\""), start < end else {
                return nil
            }
            return String(line[line.index(after: start)..<end])
        }
    }

    /// Hides the last result or error, e.g. when the user dismisses it or picks another app.
    func dismissStatus() {
        guard !isBuilding else { return }
        result = nil
        errorMessage = nil
    }

    func build(app: AppBundleInfo, options: DMGOptions, backgroundImage: NSImage?) async {
        isBuilding = true
        progress = 0
        log = []
        result = nil
        errorMessage = nil

        let startDate = Date()
        let fileManager = FileManager.default
        let workDir = fileManager.temporaryDirectory
            .appending(path: "PackMate-\(UUID().uuidString)", directoryHint: .isDirectory)
        var mountedPath: String?

        do {
            // Validate the output
            let fileName = Self.sanitized(options.outputName, fallback: "\(app.name)-\(app.version)")
            let finalURL = options.outputFolder.appending(path: fileName + ".dmg")
            if fileManager.fileExists(atPath: finalURL.path) {
                guard options.overwrite else { throw BuildError.outputExists(finalURL) }
                try fileManager.removeItem(at: finalURL)
            }
            let trimmedVolume = options.volumeName.trimmingCharacters(in: .whitespacesAndNewlines)
            let volumeName = trimmedVolume.isEmpty ? app.name : trimmedVolume
            if options.customizeLayout && options.backgroundStyle == .image && backgroundImage == nil {
                throw BuildError.missingBackgroundImage
            }

            // 1. Staging folder containing everything that goes into the DMG
            step(0.05, "Preparing working folder…")
            let staging = workDir.appending(path: "staging", directoryHint: .isDirectory)
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)

            step(0.10, "Copying \(app.url.lastPathComponent)…")
            let appFileName = app.url.lastPathComponent
            // ditto preserves symlinks, extended attributes, and the bundle's code signature
            try await run("/usr/bin/ditto", [app.url.path, staging.appending(path: appFileName).path])

            if options.includeApplicationsLink {
                try fileManager.createSymbolicLink(
                    at: staging.appending(path: "Applications"),
                    withDestinationURL: URL(fileURLWithPath: "/Applications")
                )
                append(.info, "Added a link to /Applications")
            }

            if options.includeReadme {
                let name = DMGOptions.textFileName(options.readmeFileName, fallback: "Read Me.txt")
                let text = Self.readmeText(app: app, options: options, volumeName: volumeName)
                try text.write(to: staging.appending(path: name), atomically: true, encoding: .utf8)
                append(.info, "Added description file \"\(name)\"")
            }

            if options.includeLicense {
                let name = DMGOptions.textFileName(options.licenseFileName, fallback: "License.txt")
                try options.licenseText.write(to: staging.appending(path: name), atomically: true, encoding: .utf8)
                append(.info, "Added license file \"\(name)\"")
            }

            if options.customizeLayout && options.backgroundStyle != .none {
                step(0.20, "Creating background image…")
                guard let data = DMGBackgroundRenderer.tiffData(options: options, customImage: backgroundImage) else {
                    throw BuildError.backgroundRenderFailed
                }
                let backgroundDir = staging.appending(path: ".background", directoryHint: .isDirectory)
                try fileManager.createDirectory(at: backgroundDir, withIntermediateDirectories: true)
                try data.write(to: backgroundDir.appending(path: "background.tiff"))
            }

            let needsMount = options.customizeLayout || options.useAppIconForVolume
            if needsMount {
                // 2. Create a read/write image, mount it, customize it, then convert to the final format
                let tempDMG = workDir.appending(path: "temp.dmg")
                step(0.30, "Creating temporary image…")
                let sizeMB = try await stagingSizeInMB(staging)
                try await run(hdiutil, [
                    "create", "-volname", volumeName, "-srcfolder", staging.path,
                    "-fs", options.fileSystem.rawValue, "-format", "UDRW",
                    "-size", "\(sizeMB)m", "-ov", tempDMG.path,
                ])

                step(0.45, "Mounting image…")
                let attachOutput = try await run(hdiutil, [
                    "attach", "-readwrite", "-noverify", "-noautoopen", "-plist", tempDMG.path,
                ], logOutput: false)
                let mountPoint = try Self.mountPoint(fromPlist: attachOutput)
                mountedPath = mountPoint
                append(.info, "Mounted at \(mountPoint)")
                if URL(fileURLWithPath: mountPoint).lastPathComponent != volumeName {
                    append(.warning, "Another volume named \"\(volumeName)\" is already mounted. Eject it first so the Finder layout is applied correctly.")
                }

                if options.useAppIconForVolume {
                    if NSWorkspace.shared.setIcon(app.icon, forFile: mountPoint, options: []) {
                        append(.info, "Volume icon set to the app icon")
                    } else {
                        append(.warning, "Failed to set the volume icon")
                    }
                }

                if options.customizeLayout {
                    step(0.55, "Arranging the Finder window…")
                    do {
                        try await applyFinderLayout(
                            mountPoint: mountPoint, appFileName: appFileName,
                            options: options, workDir: workDir
                        )
                        append(.info, "Window layout applied")
                    } catch {
                        // Not fatal: the DMG is still valid, just without the custom layout.
                        append(.warning, "The Finder layout was not applied. Make sure PackMate is allowed to control Finder in System Settings › Privacy & Security › Automation.\n\(error.localizedDescription)")
                    }
                }

                step(0.70, "Ejecting image…")
                _ = try? await run("/bin/chmod", ["-Rf", "go-w", mountPoint], logOutput: false)
                _ = try? await run("/bin/sync", [], logOutput: false)
                try await detach(mountPoint)
                mountedPath = nil

                step(0.80, "Converting to \(options.format.rawValue)…")
                var arguments = ["convert", tempDMG.path, "-format", options.format.rawValue, "-ov", "-o", finalURL.path]
                if options.format == .udzo {
                    arguments += ["-imagekey", "zlib-level=9"]
                }
                try await run(hdiutil, arguments)
            } else {
                step(0.50, "Creating DMG…")
                try await run(hdiutil, [
                    "create", "-volname", volumeName, "-srcfolder", staging.path,
                    "-fs", options.fileSystem.rawValue, "-format", options.format.rawValue,
                    "-ov", finalURL.path,
                ])
            }

            // 3. Code signing (optional)
            var signed = false
            if options.signDMG && !options.signIdentity.isEmpty {
                step(0.88, "Signing DMG…")
                try await run("/usr/bin/codesign", ["--force", "--timestamp", "--sign", options.signIdentity, finalURL.path])
                try await run("/usr/bin/codesign", ["--verify", "--verbose=2", finalURL.path])
                signed = true
            }

            // 4. Checksum (optional)
            var checksum: String?
            if options.generateChecksum {
                step(0.94, "Calculating SHA-256 checksum…")
                checksum = try await Shell.sha256(of: finalURL)
            }

            let attributes = try fileManager.attributesOfItem(atPath: finalURL.path)
            let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
            result = BuildResult(
                url: finalURL, size: size, sha256: checksum,
                duration: Date().timeIntervalSince(startDate), signed: signed
            )
            step(1.0, "Done")
            append(.success, "DMG created: \(finalURL.path)")

            if options.revealWhenDone {
                NSWorkspace.shared.activateFileViewerSelecting([finalURL])
            }
        } catch {
            errorMessage = error.localizedDescription
            status = "Failed"
            append(.error, error.localizedDescription)
        }

        // Clean up: eject any image that is still mounted and delete the working folder.
        if let mountedPath {
            _ = try? await Shell.run(hdiutil, ["detach", mountedPath, "-force"])
        }
        try? fileManager.removeItem(at: workDir)
        isBuilding = false
    }

    // MARK: - Steps

    private func applyFinderLayout(mountPoint: String, appFileName: String, options: DMGOptions, workDir: URL) async throws {
        let diskName = URL(fileURLWithPath: mountPoint).lastPathComponent
        let layout = options.iconLayout
        let width = Int(options.windowWidth)
        // Finder window bounds include the title bar, so add its height.
        let height = Int(options.windowHeight) + 28
        let left = 200, top = 120

        var positions = [Self.positionLine(appFileName, layout.app)]
        if let applications = layout.applications {
            positions.append(Self.positionLine("Applications", applications))
        }
        for (name, point) in zip(options.extraFileNames, layout.extras) {
            positions.append(Self.positionLine(name, point))
        }

        let backgroundLine = options.backgroundStyle == .none
            ? ""
            : "set background picture of viewOptions to file \".background:background.tiff\""

        let script = """
        tell application "Finder"
            tell disk "\(Self.escaped(diskName))"
                open
                set current view of container window to icon view
                set toolbar visible of container window to false
                set statusbar visible of container window to false
                set the bounds of container window to {\(left), \(top), \(left + width), \(top + height)}
                set viewOptions to the icon view options of container window
                set arrangement of viewOptions to not arranged
                set icon size of viewOptions to \(Int(options.iconSize))
                set text size of viewOptions to \(Int(options.textSize))
                \(backgroundLine)
                \(positions.joined(separator: "\n        "))
                close
                open
                update without registering applications
                delay 2
                close
            end tell
        end tell
        """

        let scriptURL = workDir.appending(path: "layout.applescript")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try await run("/usr/bin/osascript", [scriptURL.path])
        // Give Finder time to write the .DS_Store file before the image is ejected.
        try await Task.sleep(for: .seconds(1))
    }

    private func detach(_ mountPoint: String) async throws {
        let maxAttempts = 5
        for attempt in 1...maxAttempts {
            do {
                let force = attempt == maxAttempts ? ["-force"] : []
                try await run(hdiutil, ["detach", mountPoint] + force)
                return
            } catch {
                if attempt == maxAttempts { throw error }
                append(.warning, "Disk is still busy, retrying (\(attempt)/\(maxAttempts - 1))…")
                try await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Temporary image size: staging contents plus room for .DS_Store and the volume icon.
    private func stagingSizeInMB(_ staging: URL) async throws -> Int {
        let output = try await run("/usr/bin/du", ["-sm", staging.path], logOutput: false)
        let used = Int(output.split(separator: "\t").first ?? "") ?? 0
        return Int(Double(used) * 1.15) + 32
    }

    // MARK: - Helpers

    @discardableResult
    private func run(_ executable: String, _ arguments: [String], logOutput: Bool = true) async throws -> String {
        let commandName = URL(fileURLWithPath: executable).lastPathComponent
        let display = ([commandName] + arguments.map { $0.contains(" ") ? "\"\($0)\"" : $0 }).joined(separator: " ")
        append(.command, "$ \(display)")
        let output = try await Shell.run(executable, arguments)
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if logOutput && !trimmed.isEmpty {
            append(.output, trimmed)
        }
        return output
    }

    private func step(_ value: Double, _ message: String) {
        progress = value
        status = message
        append(.info, message)
    }

    private func append(_ kind: LogEntry.Kind, _ message: String) {
        log.append(LogEntry(kind: kind, message: message))
    }

    private static func mountPoint(fromPlist output: String) throws -> String {
        let xml = output.range(of: "<?xml").map { String(output[$0.lowerBound...]) } ?? output
        guard let data = xml.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]],
              let mountPoint = entities.compactMap({ $0["mount-point"] as? String }).first
        else {
            throw BuildError.mountFailed
        }
        return mountPoint
    }

    private static func readmeText(app: AppBundleInfo, options: DMGOptions, volumeName: String) -> String {
        let title = "\(app.name) \(app.version)"
        var sections = [title, String(repeating: "=", count: title.count)]

        let description = options.descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !description.isEmpty {
            sections.append(description)
        }

        if options.includeInstallInstructions {
            var steps = ["Installation:"]
            if options.includeApplicationsLink {
                steps.append("1. Drag \(app.url.lastPathComponent) to the Applications folder.")
            } else {
                steps.append("1. Copy \(app.url.lastPathComponent) to the Applications folder.")
            }
            steps.append("2. Eject the \"\(volumeName)\" disk.")
            steps.append("3. Open \(app.name) from Launchpad or the Applications folder.")
            sections.append(steps.joined(separator: "\n"))
        }

        var details = ["Version: \(app.version) (\(app.build))", "Bundle ID: \(app.bundleIdentifier)"]
        if app.minimumSystemVersion != "-" {
            details.append("Requires macOS \(app.minimumSystemVersion) or later")
        }
        if !app.copyright.isEmpty {
            details.append(app.copyright)
        }
        sections.append(details.joined(separator: "\n"))

        return sections.joined(separator: "\n\n") + "\n"
    }

    private static func positionLine(_ name: String, _ point: CGPoint) -> String {
        "set position of item \"\(escaped(name))\" of container window to {\(Int(point.x)), \(Int(point.y))}"
    }

    /// Escapes a string for use in an AppleScript string literal.
    private static func escaped(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func sanitized(_ name: String, fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? fallback : trimmed
        let cleaned = base.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return cleaned.lowercased().hasSuffix(".dmg") ? String(cleaned.dropLast(4)) : cleaned
    }
}
