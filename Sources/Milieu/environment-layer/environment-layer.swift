import Foundation
import Readers

/// A second source for `EnvironmentExtractor`, after the process environment:
/// values read from a file into memory, never into the process environment
/// (no `setenv`), so they stay out of `ps`, child processes, environment
/// dumps and the supervisor's process list.
///
/// Install one per process with `EnvironmentLayer.install(_:)`. Every
/// `EnvironmentExtractor` read then resolves a name from
/// 1. the process environment, then
/// 2. the installed layer.
///
/// Modes:
/// - `.enforce`: the layer serves only `granted` names. A name that is in the
///   source but not granted throws `EnvironmentExtractableError.notGranted`,
///   so a missing grant is a loud failure, not a silent read.
/// - `.record`: the layer serves every name in the source, and reports each
///   source name the process resolves (from either step, once per name) to
///   the recorder. Names only, never values. Used to discover what a process
///   actually reads before switching it to `.enforce`.
public final class EnvironmentLayer: @unchecked Sendable {
    public enum Mode: Sendable {
        case enforce
        case record(
            @Sendable (String) -> Void
        )
    }

    public enum Lookup: Sendable, Equatable {
        case value(RedactedValue)

        /// In the source, not granted to this process (`.enforce` only).
        case withheld

        /// Not in the source.
        case absent
    }

    /// Granted names the source lacks or holds empty: a process that needs
    /// them cannot run. Checked by the caller at install time.
    public let missing: [String]

    private let served: [String: RedactedValue]
    private let withheld: Set<String>
    private let names: Set<String>
    private let mode: Mode

    private let lock = NSLock()
    private var recorded: Set<String> = []

    /// `entries` is the whole source; with `.enforce` only `granted` names
    /// are kept (the other values are dropped here, only their names stay).
    public init(
        entries: [String: String],
        granted: Set<String>,
        mode: Mode
    ) {
        self.mode = mode
        self.names = Set(entries.keys)
        self.missing = granted
            .filter { (entries[$0] ?? "").isEmpty }
            .sorted()

        switch mode {
        case .enforce:
            self.served = entries
                .filter { granted.contains($0.key) }
                .mapValues(RedactedValue.init)
            self.withheld = names.subtracting(granted)

        case .record:
            self.served = entries.mapValues(RedactedValue.init)
            self.withheld = []
        }
    }

    /// A strict literal `.env` source (`DotEnvParser`: no shell syntax, no
    /// expansion, duplicate names rejected).
    public static func dotEnv(
        text: String,
        granted: Set<String>,
        mode: Mode
    ) throws -> EnvironmentLayer {
        let entries = try DotEnvParser.entries(text)

        return EnvironmentLayer(
            entries: Dictionary(
                uniqueKeysWithValues: entries.map { ($0.name, $0.value) }
            ),
            granted: granted,
            mode: mode
        )
    }

    public static func dotEnv(
        file: URL,
        granted: Set<String>,
        mode: Mode
    ) throws -> EnvironmentLayer {
        try dotEnv(
            text: TextFileReader(file).read().text,
            granted: granted,
            mode: mode
        )
    }

    public func lookup(
        _ name: String
    ) -> Lookup {
        if let value = served[name] {
            note(name)
            return .value(value)
        }

        if withheld.contains(name) {
            return .withheld
        }

        return .absent
    }

    /// A name the process environment answered: recorded when the source
    /// has it too (the env still carries it during record mode).
    func answeredByProcess(
        _ name: String
    ) {
        if names.contains(name) {
            note(name)
        }
    }

    private func note(
        _ name: String
    ) {
        guard case .record(let recorder) = mode else {
            return
        }

        let first = lock.withLock {
            recorded.insert(name).inserted
        }

        if first {
            recorder(name)
        }
    }

    // MARK: - the process's layer

    nonisolated(unsafe) private static var current: EnvironmentLayer?
    private static let currentLock = NSLock()

    /// Installs `layer` for this process (nil removes it). Normally once, at
    /// startup, before the first `EnvironmentExtractor` read.
    public static func install(
        _ layer: EnvironmentLayer?
    ) {
        currentLock.withLock {
            current = layer
        }
    }

    public static var installed: EnvironmentLayer? {
        currentLock.withLock {
            current
        }
    }
}
