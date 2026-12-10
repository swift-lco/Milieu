import Foundation

public struct EnvironmentReplacer: EnvironmentReplacing, Equatable {
    public var replacements: [EnvironmentReplacement]
    public var policy: EnvironmentExpansionPolicy

    public init(
        replacements: [EnvironmentReplacement] = [],
        policy: EnvironmentExpansionPolicy = .strict,
    ) {
        self.replacements = replacements
        self.policy = policy
    }

    @inline(__always)
    private func resolve(_ replacement: EnvironmentReplacementValue) -> String? {
        switch replacement {
        case .value(let s): return s
        case .env(let name): return try? EnvironmentExtractor.resolve(name)
        case .home: return FileManager.default.homeDirectoryForCurrentUser.path
        case .cwd: return FileManager.default.currentDirectoryPath
        }
    }

    public func apply(to resolvedValue: String) -> String {
        var out = resolvedValue
        for r in replacements {
            guard
                case
                    let .variable(key, repl) = r,
                    let val = resolve(repl)
            else {
                continue
            }
            if !key.isEmpty {
                out = out.replacingOccurrences(of: key, with: val)
            }
        }

        switch policy {
        case .strict:
            return out

        case .permissive(let fileEnv, let procEnv):
            var tmp = out
            for (k, v) in procEnv {
                tmp = tmp.replacingOccurrences(of: "$" + k, with: v)
            }
            for (k, v) in fileEnv {
                tmp = tmp.replacingOccurrences(of: "$" + k, with: v)
            }
            return tmp
        }
    }
}
