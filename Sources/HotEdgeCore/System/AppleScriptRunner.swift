import Foundation

/// Runs `/usr/bin/osascript` without risking a full-pipe deadlock.
///
/// The child's stdout is drained before waiting for exit, so large outputs
/// (open-tab listings, long error-free results) cannot fill the pipe buffer
/// and block the child while the parent waits. Stderr is discarded instead of
/// being connected to an unread pipe for the same reason.
enum AppleScriptRunner {
    /// Runs one AppleScript source and returns its stdout on success.
    static func run(_ source: String) -> String? {
        run(arguments: ["-e", source])
    }

    /// Runs `osascript` with explicit arguments and returns stdout on success.
    static func run(arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
