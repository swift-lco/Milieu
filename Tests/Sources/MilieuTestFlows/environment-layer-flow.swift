import Foundation
import Milieu
import TestFlows
import Writers

/// Names no real environment holds; the process-environment ones are set
/// with `setenv` inside the step that needs them.
private let token = "MILIEU_FLOW_TOKEN"
private let other = "MILIEU_FLOW_OTHER"
private let blank = "MILIEU_FLOW_BLANK"
private let passed = "MILIEU_FLOW_PASSED"

private let source = """
# fixture
\(token)=secret-token
\(other)="other value"
\(blank)=
\(passed)=from-file
"""

/// `.auto` keys: `milieu_flow_token` → `MILIEU_FLOW_TOKEN`.
private enum FlowKeys: String, EnvironmentExtractable {
    case milieu_flow_token
    case milieu_flow_other
}

private final class Names: @unchecked Sendable {
    private let lock = NSLock()
    private var names: [String] = []

    func add(
        _ name: String
    ) {
        lock.withLock {
            names.append(name)
        }
    }

    var all: [String] {
        lock.withLock {
            names
        }
    }
}

private func error(
    _ body: () throws -> String
) -> EnvironmentExtractableError? {
    do {
        _ = try body()
        return nil
    } catch let error as EnvironmentExtractableError {
        return error
    } catch {
        return nil
    }
}

extension MilieuFlowSuite {
    static let environmentLayerFlow = TestFlow(
        "milieu.environment-layer",
        title: "File values resolve in memory, only when granted; record mode names what a process reads",
        tags: [
            "milieu",
            "environment",
            "secrets",
        ]
    ) {
        Step("enforce: granted names resolve, others in the source are refused, unknown ones missing") {
            EnvironmentLayer.install(
                try EnvironmentLayer.dotEnv(
                    text: source,
                    granted: [token],
                    mode: .enforce
                )
            )
            defer { EnvironmentLayer.install(nil) }

            try Expect.equal(
                try EnvironmentExtractor.value(token),
                "secret-token",
                "layer.granted-resolves"
            )
            try Expect.equal(
                error { try EnvironmentExtractor.value(other) },
                .notGranted(other),
                "layer.not-granted"
            )
            try Expect.equal(
                error { try EnvironmentExtractor.value("MILIEU_FLOW_UNKNOWN") },
                .missing("MILIEU_FLOW_UNKNOWN"),
                "layer.unknown-missing"
            )
            try Expect.equal(
                EnvironmentExtractor.optional(other),
                nil,
                "layer.optional-not-granted-is-nil"
            )
            try Expect.equal(
                ProcessInfo.processInfo.environment[token],
                nil,
                "layer.not-in-process-environment"
            )
        }

        Step("the process environment answers first") {
            setenv(passed, "from-process", 1)
            defer { unsetenv(passed) }

            EnvironmentLayer.install(
                try EnvironmentLayer.dotEnv(
                    text: source,
                    granted: [passed],
                    mode: .enforce
                )
            )
            defer { EnvironmentLayer.install(nil) }

            try Expect.equal(
                try EnvironmentExtractor.value(passed),
                "from-process",
                "layer.process-first"
            )
        }

        Step("missing lists granted names the source lacks or holds empty") {
            let layer = try EnvironmentLayer.dotEnv(
                text: source,
                granted: [token, blank, "MILIEU_FLOW_ABSENT"],
                mode: .enforce
            )

            try Expect.equal(
                layer.missing,
                [blank, "MILIEU_FLOW_ABSENT"].sorted(),
                "layer.missing"
            )

            EnvironmentLayer.install(layer)
            defer { EnvironmentLayer.install(nil) }

            try Expect.equal(
                error { try EnvironmentExtractor.value(blank) },
                .empty(blank),
                "layer.empty-value-is-empty"
            )
        }

        Step("record: every source name resolves and is reported once, from either source; names only") {
            setenv(passed, "from-process", 1)
            defer { unsetenv(passed) }

            let names = Names()

            EnvironmentLayer.install(
                try EnvironmentLayer.dotEnv(
                    text: source,
                    granted: [],
                    mode: .record { names.add($0) }
                )
            )
            defer { EnvironmentLayer.install(nil) }

            _ = try EnvironmentExtractor.value(token)
            _ = try EnvironmentExtractor.value(token)
            _ = try EnvironmentExtractor.value(other)
            _ = try EnvironmentExtractor.value(passed)
            _ = EnvironmentExtractor.optional("PATH")

            try Expect.equal(
                names.all,
                [token, other, passed],
                "layer.record-once-per-source-name"
            )
        }

        Step("every reader goes through the layer: EnvironmentExtractable keys and `.env` replacements") {
            let names = Names()

            EnvironmentLayer.install(
                try EnvironmentLayer.dotEnv(
                    text: source,
                    granted: [token],
                    mode: .enforce
                )
            )
            defer { EnvironmentLayer.install(nil) }

            try Expect.equal(
                try FlowKeys.milieu_flow_token.value(),
                "secret-token",
                "layer.extractable-key-resolves"
            )
            try Expect.equal(
                error { try FlowKeys.milieu_flow_other.value() },
                .notGranted(other),
                "layer.extractable-key-not-granted"
            )
            try Expect.equal(
                EnvironmentReplacer(
                    replacements: [.variable(key: "$T", replacement: .env(token))]
                ).apply(to: "bearer $T"),
                "bearer secret-token",
                "layer.replacement-resolves"
            )

            EnvironmentLayer.install(
                try EnvironmentLayer.dotEnv(
                    text: source,
                    granted: [],
                    mode: .record { names.add($0) }
                )
            )
            _ = try FlowKeys.milieu_flow_other.value()

            try Expect.equal(
                names.all,
                [other],
                "layer.extractable-key-recorded"
            )
        }

        Step("a file source; strict parsing rejects duplicates") {
            let file = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                .appendingPathComponent("milieu-flow-\(UUID().uuidString).env")

            try FileWriter(file).write(
                source,
                options: .overwriteWithoutBackup
            )

            let layer = try EnvironmentLayer.dotEnv(
                file: file,
                granted: [other],
                mode: .enforce
            )

            try Expect.equal(
                layer.lookup(other),
                .value(RedactedValue("other value")),
                "layer.file-quoted-value"
            )

            var rejected = false
            do {
                _ = try EnvironmentLayer.dotEnv(
                    text: "\(token)=a\n\(token)=b\n",
                    granted: [],
                    mode: .enforce
                )
            } catch {
                rejected = true
            }

            try Expect.true(
                rejected,
                "layer.duplicate-rejected"
            )
        }

        Step("redacted values never print themselves") {
            let value = RedactedValue("secret-token")
            var dumped = ""
            dump(value, to: &dumped)

            try Expect.true(
                "\(value)" == "<redacted>"
                    && String(describing: value) == "<redacted>"
                    && String(reflecting: value) == "<redacted>"
                    && !dumped.contains("secret-token")
                    && !"\(EnvironmentLayer.Lookup.value(value))".contains("secret-token"),
                "redacted.never-prints"
            )
            try Expect.equal(
                value.reveal(),
                "secret-token",
                "redacted.reveal"
            )
        }
    }
}
