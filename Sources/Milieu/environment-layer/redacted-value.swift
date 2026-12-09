/// A configuration value that never prints itself: `description`,
/// `debugDescription`, string interpolation and `dump`/`Mirror` all show
/// `<redacted>`. Read it only with `reveal()`, at the one place that uses it.
///
/// Deliberately not `Codable`: encoding a secret has to be an explicit
/// `reveal()`, not something a containing type picks up by conformance.
public struct RedactedValue: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    private let value: String

    public init(
        _ value: String
    ) {
        self.value = value
    }

    public func reveal() -> String {
        value
    }

    public var isEmpty: Bool {
        value.isEmpty
    }

    public var description: String {
        "<redacted>"
    }

    public var debugDescription: String {
        "<redacted>"
    }

    public var customMirror: Mirror {
        Mirror(
            self,
            children: [],
            displayStyle: .struct
        )
    }
}
