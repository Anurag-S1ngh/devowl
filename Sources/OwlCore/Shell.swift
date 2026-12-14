import Foundation

public struct CommandOutput: Sendable {
    public let status: Int32
    public let stdout: String
    public let stderr: String
    public var succeeded: Bool { status == 0 }
}

public enum ShellError: Error, LocalizedError {
    case toolNotFound(String)
    case failed(String, CommandOutput)

    public var errorDescription: String? {
        switch self {
        case .toolNotFound(let name): return "\(name) isn't installed or couldn't be found."
        case .failed(let name, let out):
            let detail = out.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(name) failed (exit \(out.status))\(detail.isEmpty ? "" : ": \(detail)")"
        }
    }
}

public enum Shell {
    /// GUI apps don't inherit the user's shell PATH, so look in the usual install locations too.
    public static func locate(_ name: String) -> URL? {
        if name.hasPrefix("/") {
            return FileManager.default.isExecutableFile(atPath: name) ? URL(fileURLWithPath: name) : nil
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var dirs = [
            "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin",
            "\(home)/.orbstack/bin", "\(home)/.docker/bin",
            "/Applications/Docker.app/Contents/Resources/bin",
            "/Applications/OrbStack.app/Contents/MacOS/xbin",
            "\(home)/.cargo/bin", "\(home)/.bun/bin",
        ]
        if let path = ProcessInfo.processInfo.environment["PATH"] {
            dirs.append(contentsOf: path.split(separator: ":").map(String.init))
        }
        for dir in dirs {
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    /// Runs a tool to completion off the calling thread. Reads both pipes concurrently so
    /// large outputs can't deadlock the child process.
    public static func run(_ name: String, _ arguments: [String]) async throws -> CommandOutput {
        guard let executable = locate(name) else { throw ShellError.toolNotFound(name) }
        return try await Task.detached(priority: .utility) {
            try runSync(executable, arguments)
        }.value
    }

    static func runSync(_ executable: URL, _ arguments: [String]) throws -> CommandOutput {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        // Make sibling tools (e.g. docker credential helpers) findable from a GUI app.
        env["PATH"] = executable.deletingLastPathComponent().path + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice
        try process.run()

        let box = ErrBox()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global(qos: .utility).async {
            box.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()

        return CommandOutput(
            status: process.terminationStatus,
            stdout: String(decoding: outData, as: UTF8.self),
            stderr: String(decoding: box.data, as: UTF8.self)
        )
    }

    private final class ErrBox: @unchecked Sendable {
        var data = Data()
    }
}
