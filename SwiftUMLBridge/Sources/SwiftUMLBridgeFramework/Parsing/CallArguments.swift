import SwiftSyntax

/// What a call passes, as far as it tells which overload is called.
struct CallArguments: Sendable, Hashable {
    /// The label of each argument in the parentheses, `_` for none.
    let labels: [String]
    /// The label of each trailing closure, `_` for the first, which has none.
    let trailingClosures: [String]

    /// Whether all that is passed is one argument without a label.
    var isOneValue: Bool { labels == ["_"] && trailingClosures.isEmpty }

    init(labels: [String], trailingClosures: [String] = []) {
        self.labels = labels
        self.trailingClosures = trailingClosures
    }

    init(of call: FunctionCallExprSyntax) {
        // `load(key:)("x")` has the labels in the name, and the arguments have none.
        if let names = call.calledName?.argumentNames {
            self.init(labels: names.arguments.map(\.name.argumentLabel))
            return
        }
        self.init(
            labels: call.arguments.map { $0.label?.argumentLabel ?? "_" },
            trailingClosures: (call.trailingClosure == nil ? [] : ["_"])
                + call.additionalTrailingClosures.map(\.label.argumentLabel)
        )
    }
}

private extension FunctionCallExprSyntax {
    /// `load(key:)` in `self.load(key:)("x")`.
    var calledName: DeclReferenceExprSyntax? {
        calledExpression.as(MemberAccessExprSyntax.self)?.declName ?? calledExpression.as(DeclReferenceExprSyntax.self)
    }
}

extension TokenSyntax {
    /// The name as an argument label, where a keyword needs no backticks and can have them. `$count:`
    /// passes a property wrapper for `count`.
    var argumentLabel: String {
        let name = identifier?.name ?? text
        return name.hasPrefix("$") ? String(name.dropFirst()) : name
    }
}
