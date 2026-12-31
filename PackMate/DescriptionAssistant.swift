import SwiftUI
import FoundationModels

/// Helps write the app description using the on-device Apple Intelligence model.
@Observable
final class DescriptionAssistant {
    enum Tone: String, CaseIterable, Identifiable {
        case professional, friendly, technical, promotional

        var id: Self { self }

        var title: String {
            switch self {
            case .professional: "Professional"
            case .friendly: "Friendly"
            case .technical: "Concise & Technical"
            case .promotional: "Promotional"
            }
        }

        var instruction: String {
            switch self {
            case .professional: "professional, clear, and informative"
            case .friendly: "warm, friendly, and approachable for everyday users"
            case .technical: "concise and technical, aimed at developers and power users"
            case .promotional: "engaging and persuasive, like App Store promotional text, without exaggeration"
            }
        }
    }

    enum Length: String, CaseIterable, Identifiable {
        case short, medium, long

        var id: Self { self }

        var title: String {
            switch self {
            case .short: "Short"
            case .medium: "Medium"
            case .long: "Long"
            }
        }

        var instruction: String {
            switch self {
            case .short: "2 to 3 sentences, no bullet points"
            case .medium: "one short paragraph followed by 3 to 5 key feature bullet points"
            case .long: "two paragraphs followed by 5 to 7 key feature bullet points"
            }
        }

        var maximumTokens: Int {
            switch self {
            case .short: 200
            case .medium: 450
            case .long: 800
            }
        }
    }

    enum OutputLanguage: String, CaseIterable, Identifiable {
        case english, indonesian

        var id: Self { self }

        var title: String {
            switch self {
            case .english: "English"
            case .indonesian: "Indonesian"
            }
        }

        var promptName: String {
            switch self {
            case .english: "English"
            case .indonesian: "Bahasa Indonesia"
            }
        }

        var locale: Locale {
            switch self {
            case .english: Locale(identifier: "en_US")
            case .indonesian: Locale(identifier: "id_ID")
            }
        }
    }

    var tone: Tone = .professional
    var length: Length = .medium
    var language: OutputLanguage = .english
    var keyPoints = ""

    private(set) var isGenerating = false
    private(set) var errorMessage: String?
    private(set) var availability = SystemLanguageModel.default.availability
    /// The text before it was replaced by the AI, so the change can be undone.
    private(set) var previousText: String?

    private var task: Task<Void, Never>?
    private var currentRequestID: UUID?

    private static let instructions = """
        You are a skilled copywriter who writes accurate, well-structured descriptions \
        for macOS applications. Always follow the requested language, tone, and length exactly.
        """

    /// A user-facing message when the model is unavailable, or `nil` when it is ready to use.
    var unavailableMessage: String? {
        switch availability {
        case .available:
            nil
        case .unavailable(.deviceNotEligible):
            "This Mac doesn't support Apple Intelligence."
        case .unavailable(.appleIntelligenceNotEnabled):
            "Apple Intelligence is turned off. Turn it on in System Settings › Apple Intelligence & Siri."
        case .unavailable(.modelNotReady):
            "The Apple Intelligence model is still downloading or getting ready. Try again in a moment."
        case .unavailable:
            "Apple Intelligence is currently unavailable."
        }
    }

    /// Whether the selected output language is officially supported by the on-device model.
    var isLanguageOfficiallySupported: Bool {
        SystemLanguageModel.default.supportsLocale(language.locale)
    }

    func refreshAvailability() {
        availability = SystemLanguageModel.default.availability
    }

    /// Writes a new description (or improves the existing text) and streams the result into `update`.
    func generate(app: AppBundleInfo?, currentText: String, rewrite: Bool, update: @escaping (String) -> Void) {
        refreshAvailability()
        guard unavailableMessage == nil else { return }

        task?.cancel()
        let requestID = UUID()
        currentRequestID = requestID
        errorMessage = nil
        previousText = currentText
        isGenerating = true

        let prompt = rewrite
            ? rewritePrompt(app: app, text: currentText)
            : newDescriptionPrompt(app: app)
        let options = GenerationOptions(temperature: 0.7, maximumResponseTokens: length.maximumTokens)

        task = Task {
            defer {
                if currentRequestID == requestID {
                    isGenerating = false
                }
            }
            do {
                let session = LanguageModelSession(instructions: Self.instructions)
                var latest = ""
                // Each snapshot contains the cumulative text, so the editor fills in live.
                for try await snapshot in session.streamResponse(to: prompt, options: options) {
                    latest = snapshot.content
                    update(latest)
                }
                update(latest.trimmingCharacters(in: .whitespacesAndNewlines))
            } catch is CancellationError {
                // Stopped by the user; keep the partial text.
            } catch {
                errorMessage = Self.message(for: error)
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        currentRequestID = nil
        isGenerating = false
    }

    func undo(update: (String) -> Void) {
        guard let previousText else { return }
        update(previousText)
        self.previousText = nil
    }

    // MARK: - Prompt

    private func appContext(_ app: AppBundleInfo?) -> String {
        guard let app else { return "" }
        var lines = [
            "App information:",
            "- Name: \(app.name)",
            "- Version: \(app.version)",
            "- Bundle identifier: \(app.bundleIdentifier)",
        ]
        if let category = app.category {
            lines.append("- Category: \(category)")
        }
        if app.minimumSystemVersion != "-" {
            lines.append("- Minimum macOS version: \(app.minimumSystemVersion)")
        }
        if !app.copyright.isEmpty {
            lines.append("- Copyright: \(app.copyright)")
        }
        return lines.joined(separator: "\n")
    }

    private var keyPointsContext: String {
        let points = keyPoints.trimmingCharacters(in: .whitespacesAndNewlines)
        return points.isEmpty ? "" : "Key points from the developer:\n\(points)"
    }

    private var requirements: String {
        """
        Requirements:
        - Write in \(language.promptName).
        - Tone: \(tone.instruction).
        - Length: \(length.instruction).
        - Plain text only. Do not use Markdown (no #, **, or backticks). Use "- " for bullet points.
        - Do not include a title line, installation steps, or version history.
        - Only describe features stated in the key points or clearly implied by the app's name and category. \
        Do not invent specific numbers, prices, awards, or claims.
        - Output only the description text.
        """
    }

    private func newDescriptionPrompt(app: AppBundleInfo?) -> String {
        [
            "Write a description for the following macOS app. It will be placed in a plain-text README file inside the app's DMG installer.",
            appContext(app),
            keyPointsContext,
            requirements,
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n\n")
    }

    private func rewritePrompt(app: AppBundleInfo?, text: String) -> String {
        [
            "Rewrite and improve the following description of a macOS app. Keep every fact it contains, fix grammar and spelling, and improve clarity and structure.",
            appContext(app),
            keyPointsContext,
            "Existing description:\n\"\"\"\n\(text)\n\"\"\"",
            requirements,
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n\n")
    }

    private static func message(for error: any Error) -> String {
        if let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation, .refusal:
                return "Apple Intelligence couldn't process this request due to safety guidelines. Try changing the key points or the description text."
            case .unsupportedLanguageOrLocale:
                return "This language isn't supported by the model yet. Try English instead."
            case .contextSizeExceeded:
                return "The text is too long to process. Shorten the description or the key points."
            case .rateLimited:
                return "Too many requests. Please try again shortly."
            default:
                return error.localizedDescription
            }
        }
        return error.localizedDescription
    }
}

/// Apple Intelligence controls shown below the description editor.
struct DescriptionAssistantView: View {
    @Bindable var assistant: DescriptionAssistant
    let app: AppBundleInfo?
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Write with Apple Intelligence", systemImage: "apple.intelligence")
                .font(.headline)

            if let message = assistant.unavailableMessage {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Check Again", action: assistant.refreshAvailability)
            } else {
                controls
            }
        }
        .padding(.vertical, 4)
        .onAppear(perform: assistant.refreshAvailability)
    }

    @ViewBuilder
    private var controls: some View {
        Picker("Tone", selection: $assistant.tone) {
            ForEach(DescriptionAssistant.Tone.allCases) { tone in
                Text(tone.title).tag(tone)
            }
        }
        Picker("Length", selection: $assistant.length) {
            ForEach(DescriptionAssistant.Length.allCases) { length in
                Text(length.title).tag(length)
            }
        }
        .pickerStyle(.segmented)
        Picker("Language", selection: $assistant.language) {
            ForEach(DescriptionAssistant.OutputLanguage.allCases) { language in
                Text(language.title).tag(language)
            }
        }
        .pickerStyle(.segmented)
        TextField(
            "Key Points",
            text: $assistant.keyPoints,
            prompt: Text("e.g. iCloud sync, dark mode, PDF export"),
            axis: .vertical
        )
        .lineLimit(2...4)

        HStack {
            if assistant.isGenerating {
                ProgressView()
                    .controlSize(.small)
                Text("Writing…")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Stop", systemImage: "stop.fill", action: assistant.cancel)
            } else {
                Button("Generate", systemImage: "sparkles") {
                    generate(rewrite: false)
                }
                .buttonStyle(.borderedProminent)
                .disabled(app == nil)
                .help(app == nil ? "Choose an app first" : "Write a new description from the app's info")

                Button("Improve Text", systemImage: "wand.and.sparkles") {
                    generate(rewrite: true)
                }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Fix the grammar and structure of the existing description")

                Spacer()

                if assistant.previousText != nil {
                    Button("Undo", systemImage: "arrow.uturn.backward") {
                        assistant.undo { text = $0 }
                    }
                }
            }
        }

        if let error = assistant.errorMessage {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.orange)
        }

        VStack(alignment: .leading, spacing: 2) {
            if !assistant.isLanguageOfficiallySupported {
                Text("\(assistant.language.title) isn't officially supported by the on-device model, so the result may need some editing.")
            }
            Text("Processed entirely on device. Review the result before using it.")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func generate(rewrite: Bool) {
        assistant.generate(app: app, currentText: text, rewrite: rewrite) { newText in
            text = newText
        }
    }
}
