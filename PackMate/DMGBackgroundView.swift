import SwiftUI

/// The DMG window background. Used for the live preview and rendered to a TIFF file.
struct DMGBackgroundView: View {
    let options: DMGOptions
    let customImage: NSImage?

    var body: some View {
        let width = options.windowWidth
        let height = options.windowHeight
        let layout = options.iconLayout

        ZStack {
            backgroundFill
                .frame(width: width, height: height)
                .clipped()

            if !options.headline.isEmpty {
                Text(options.headline)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(options.headlineColor)
                    .multilineTextAlignment(.center)
                    .frame(width: width - 40)
                    .position(x: width / 2, y: 34)
            }

            if options.showArrow, let target = layout.applications {
                let startX = layout.app.x + options.iconSize / 2 + 18
                let endX = target.x - options.iconSize / 2 - 18
                if endX > startX {
                    ArrowShape()
                        .stroke(options.arrowColor, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        .frame(width: endX - startX, height: 28)
                        .position(x: (startX + endX) / 2, y: layout.app.y)
                }
            }
        }
        .frame(width: width, height: height)
    }

    @ViewBuilder
    private var backgroundFill: some View {
        switch options.backgroundStyle {
        case .none:
            Color.white
        case .solid:
            options.backgroundColor
        case .gradient:
            LinearGradient(
                colors: [options.gradientStart, options.gradientEnd],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .image:
            if let customImage {
                Image(nsImage: customImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.gray.opacity(0.2)
            }
        }
    }
}

/// A simple left-to-right horizontal arrow.
struct ArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let headSize = min(rect.height / 2, 14)
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.move(to: CGPoint(x: rect.maxX - headSize, y: rect.midY - headSize))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX - headSize, y: rect.midY + headSize))
        return path
    }
}

enum DMGBackgroundRenderer {
    /// Renders the background as a multi-resolution TIFF (1x and 2x) so it stays sharp on Retina displays.
    static func tiffData(options: DMGOptions, customImage: NSImage?) -> Data? {
        let size = NSSize(width: options.windowWidth, height: options.windowHeight)
        let content = DMGBackgroundView(options: options, customImage: customImage)
        let output = NSImage(size: size)

        for scale in [1.0, 2.0] {
            let renderer = ImageRenderer(content: content)
            renderer.scale = scale
            guard let cgImage = renderer.cgImage else { return nil }
            let rep = NSBitmapImageRep(cgImage: cgImage)
            rep.size = size
            output.addRepresentation(rep)
        }
        return output.tiffRepresentation
    }
}
