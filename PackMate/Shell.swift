import Foundation
import CryptoKit

/// Error thrown when a command-line tool exits with a non-zero status.
nonisolated struct ShellError: LocalizedError {
    let command: String
    let status: Int32
    let output: String

    var errorDescription: String? {
        let detail = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return "Command \(command) failed (exit code \(status)).\(detail.isEmpty ? "" : "\n\(detail)")"
    }
}

/// Runs system tools (hdiutil, ditto, codesign, etc.) off the main thread.
nonisolated enum Shell {
    @discardableResult
    static func run(_ executable: String, _ arguments: [String]) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            try process.run()
            // Read all output before waiting so the pipe buffer never fills up (deadlock).
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            let output = String(decoding: data, as: UTF8.self)
            guard process.terminationStatus == 0 else {
                throw ShellError(
                    command: URL(fileURLWithPath: executable).lastPathComponent,
                    status: process.terminationStatus,
                    output: output
                )
            }
            return output
        }.value
    }

    /// Computes a file's SHA-256 checksum incrementally (memory efficient).
    static func sha256(of url: URL) async throws -> String {
        try await Task.detached(priority: .utility) {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var hasher = SHA256()
            while let chunk = try handle.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
                hasher.update(data: chunk)
            }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        }.value
    }
}
