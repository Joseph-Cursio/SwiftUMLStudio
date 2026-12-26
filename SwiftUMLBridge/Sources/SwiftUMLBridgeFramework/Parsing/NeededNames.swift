import SwiftSyntax

/// Collects the names in what typealiases are for, and of the types that are extended or inherited from.
final class NeededNames: SyntaxVisitor {
    private(set) var found: Set<String> = []

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        add(node.initializer.value)
        return .skipChildren
    }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        add(node.extendedType)
        return .visitChildren
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        if let inherited = node.inheritanceClause { add(inherited) }
        return .visitChildren
    }

    /// Adds all names in `node` that can be of types.
    func add(_ node: some SyntaxProtocol) {
        for token in node.tokens(viewMode: .sourceAccurate) {
            let name = token.canonicalName
            if name.drop(while: { $0 == "`" }).first?.isUppercase == true { found.insert(name) }
        }
    }
}
