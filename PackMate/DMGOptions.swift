import SwiftUI

/// Disk image formats supported by `hdiutil`.
enum DMGFormat: String, CaseIterable, Identifiable {
    case udzo = "UDZO"
    case ulfo = "ULFO"
    case ulmo = "ULMO"
    case udbz = "UDBZ"
    case udro = "UDRO"
    case udrw = "UDRW"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .udzo: "zlib Compressed (UDZO)"
        case .ulfo: "LZFSE Compressed (ULFO)"
        case .ulmo: "LZMA Compressed (ULMO)"
        case .udbz: "bzip2 Compressed (UDBZ)"
        case .udro: "Read-only, Uncompressed (UDRO)"
        case .udrw: "Read/Write (UDRW)"
        }
    }

    var detail: String {
        switch self {
        case .udzo: "Most compatible with every macOS version. The standard choice for distribution."
        case .ulfo: "Fast compression with a small file size. Requires macOS 10.11 or later."
        case .ulmo: "Smallest file size, slower to create. Requires macOS 10.15 or later."
        case .udbz: "Legacy bzip2 compression. Small size, but slower to mount."
        case .udro: "Uncompressed and read-only. Fastest to mount."
        case .udrw: "Contents can be modified after mounting. Not recommended for distribution."
        }
    }

    // MARK: Format guide details

    /// Labels for `sizeRating`, from 1 (largest file) to 4 (smallest file).
    static let sizeLabels = ["Largest", "Medium", "Small", "Smallest"]
    /// Labels for speed ratings, from 1 (slowest) to 4 (fastest).
    static let speedLabels = ["Slow", "Moderate", "Fast", "Fastest"]

    var isRecommended: Bool { self == .udzo }

    var isWritable: Bool { self == .udrw }

    var compression: String {
        switch self {
        case .udzo: "zlib (level 9)"
        case .ulfo: "LZFSE"
        case .ulmo: "LZMA"
        case .udbz: "bzip2"
        case .udro, .udrw: "None"
        }
    }

    var compatibility: String {
        switch self {
        case .udzo, .udro, .udrw: "All macOS versions"
        case .udbz: "Mac OS X 10.4 or later"
        case .ulfo: "macOS 10.11 El Capitan or later"
        case .ulmo: "macOS 10.15 Catalina or later"
        }
    }

    /// How small the resulting file is: 1 = largest, 4 = smallest.
    var sizeRating: Int {
        switch self {
        case .udro, .udrw: 1
        case .udzo: 2
        case .ulfo, .udbz: 3
        case .ulmo: 4
        }
    }

    /// How quickly PackMate can create the image: 1 = slowest, 4 = fastest.
    var creationSpeed: Int {
        switch self {
        case .ulmo: 1
        case .udzo, .udbz: 2
        case .ulfo: 3
        case .udro, .udrw: 4
        }
    }

    /// How quickly users can open (mount) the image: 1 = slowest, 4 = fastest.
    var openingSpeed: Int {
        switch self {
        case .udbz: 1
        case .ulmo: 2
        case .udzo: 3
        case .ulfo, .udro, .udrw: 4
        }
    }

    var bestFor: String {
        switch self {
        case .udzo: "Public downloads that must open on any Mac. The safe default when you're not sure."
        case .ulfo: "Modern apps that target recent macOS. Smaller than UDZO and very quick to open."
        case .ulmo: "Large apps where download size matters most. Takes longer to create."
        case .udbz: "Compatibility with older tools only. Prefer ULFO or ULMO for new projects."
        case .udro: "Local testing or archives on fast storage, where file size doesn't matter."
        case .udrw: "Work-in-progress images you plan to edit later. Convert to a compressed format before distributing."
        }
    }
}

/// File system used for the volume inside the DMG.
enum DMGFileSystem: String, CaseIterable, Identifiable {
    case hfsPlus = "HFS+"
    case apfs = "APFS"

    var id: String { rawValue }
}

/// Background type of the Finder window shown when the DMG is opened.
enum DMGBackgroundStyle: String, CaseIterable, Identifiable {
    case none, solid, gradient, image

    var id: Self { self }

    var title: String {
        switch self {
        case .none: "None"
        case .solid: "Color"
        case .gradient: "Gradient"
        case .image: "Image"
        }
    }
}

/// Icon center positions inside the Finder window (coordinates from the top-left of the content area).
struct DMGIconLayout {
    var app: CGPoint
    var applications: CGPoint?
    var extras: [CGPoint]
}

/// All settings that determine the contents and appearance of the DMG.
struct DMGOptions {
    // General
    var volumeName = ""
    var outputName = ""
    var outputFolder = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        ?? FileManager.default.homeDirectoryForCurrentUser
    var format: DMGFormat = .udzo
    var fileSystem: DMGFileSystem = .hfsPlus
    var overwrite = true

    // Contents & description
    var includeApplicationsLink = true
    var useAppIconForVolume = true
    var includeReadme = true
    var readmeFileName = "Read Me.txt"
    var descriptionText = ""
    var includeInstallInstructions = true
    var includeLicense = false
    var licenseFileName = "License.txt"
    var licenseText = ""

    // Finder window appearance
    var customizeLayout = true
    var windowWidth: Double = 640
    var windowHeight: Double = 420
    var iconSize: Double = 112
    var textSize: Double = 13
    var backgroundStyle: DMGBackgroundStyle = .gradient
    var backgroundColor: Color = Color(white: 0.96)
    // A restrained light-gray gradient that suits most app icons.
    var gradientStart: Color = Color(white: 0.99)
    var gradientEnd: Color = Color(white: 0.91)
    /// File name of the chosen background image, shown in the inspector.
    var backgroundImageName = ""
    var showArrow = true
    var arrowColor: Color = Color.black.opacity(0.25)
    var headline = "Drag to the Applications folder to install"
    var headlineColor: Color = Color.black.opacity(0.6)

    // Signing & more
    var signDMG = false
    var signIdentity = ""
    var generateChecksum = true
    var revealWhenDone = true

    /// Names of the extra files (read me, license) included in the DMG.
    var extraFileNames: [String] {
        var names: [String] = []
        if includeReadme { names.append(Self.textFileName(readmeFileName, fallback: "Read Me.txt")) }
        if includeLicense { names.append(Self.textFileName(licenseFileName, fallback: "License.txt")) }
        return names
    }

    /// Computes icon positions automatically based on the window size.
    var iconLayout: DMGIconLayout {
        let width = windowWidth
        let height = windowHeight
        let extraCount = extraFileNames.count
        let mainY = extraCount > 0 ? height * 0.40 : height * 0.50

        let app: CGPoint
        let applications: CGPoint?
        if includeApplicationsLink {
            app = CGPoint(x: width * 0.28, y: mainY)
            applications = CGPoint(x: width * 0.72, y: mainY)
        } else {
            app = CGPoint(x: width / 2, y: mainY)
            applications = nil
        }

        let extras = (0..<extraCount).map { index in
            CGPoint(x: width * Double(index + 1) / Double(extraCount + 1), y: height * 0.80)
        }
        return DMGIconLayout(app: app, applications: applications, extras: extras)
    }

    /// Ensures the file name is valid and ends with `.txt`.
    static func textFileName(_ name: String, fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        guard !trimmed.isEmpty else { return fallback }
        return trimmed.lowercased().hasSuffix(".txt") ? trimmed : trimmed + ".txt"
    }
}
