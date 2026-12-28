import SwiftSyntax

/// A function's parameter, as a call's arguments are matched to it.
struct CallParameter: Sendable, Hashable {
    /// The argument label, `_` for none.
    let label: String
    let hasDefault: Bool
    let isVariadic: Bool
    let type: CallParameterType

    init(label: String, hasDefault: Bool = false, isVariadic: Bool = false, type: CallParameterType = .unknown) {
        self.label = label
        self.hasDefault = hasDefault
        self.isVariadic = isVariadic
        self.type = type
    }

    init(_ parameter: FunctionParameterSyntax) {
        self.init(
            label: parameter.firstName.argumentLabel,
            hasDefault: parameter.defaultValue != nil,
            isVariadic: parameter.ellipsis != nil || parameter.type.is(PackExpansionTypeSyntax.self),
            type: CallParameterType(parameter.type)
        )
    }

    /// Whether a call with `arguments` can mean a function with `parameters`.
    ///
    /// The first trailing closure goes to a parameter after those in the parentheses, whatever its
    /// label, if the type of that isn't one of `closureless`, which no closure can be passed for. The
    /// others go to parameters after it by their labels.
    static func accept(_ parameters: [Self], _ arguments: CallArguments, closureless: Set<String> = []) -> Bool {
        guard !arguments.trailingClosures.isEmpty else { return accept(parameters[...], labels: arguments.labels[...]) }
        return parameters.indices.contains { index in
            let parameter = parameters[index]
            var others = arguments.trailingClosures.dropFirst()
            // A variadic parameter takes several, also of those in the parentheses.
            if parameter.isVariadic { others = others.drop { $0 == "_" } }
            return parameter.type.takesClosure(closureless: closureless)
                && accept(parameters[..<(parameter.isVariadic ? index + 1 : index)], labels: arguments.labels[...])
                && accept(parameters[(index + 1)...], labels: others)
        }
    }

    /// `accept`, where the first trailing closure can go to a parameter before those in the
    /// parentheses too, as in Swift 5.
    static func acceptClosureAnywhere(
        _ parameters: [Self],
        _ arguments: CallArguments,
        closureless: Set<String> = []
    ) -> Bool {
        guard !arguments.trailingClosures.isEmpty else { return false }
        return parameters.indices.contains { index in
            var others = parameters[...]
            others.remove(at: index)
            return parameters[index].type.takesClosure(closureless: closureless)
                && accept(others, labels: arguments.labels + arguments.trailingClosures.dropFirst())
        }
    }

    /// Whether arguments with `labels` can be passed to `parameters`: each label in order, where a
    /// parameter with a default may be left out, and a variadic one takes none or several arguments,
    /// the first written with its label and the rest with none.
    private static func accept(_ parameters: ArraySlice<Self>, labels: ArraySlice<String>) -> Bool {
        var rest = labels
        for parameter in parameters {
            let isWritten = rest.first == parameter.label
            if isWritten { rest = rest.dropFirst() }
            if parameter.isVariadic {
                if isWritten { rest = rest.drop { $0 == "_" } }
            } else if !isWritten, !parameter.hasDefault {
                return false
            }
        }
        return rest.isEmpty
    }
}
