import SwiftSyntax

/// Where the names in a part of a function are, for `LocalVariables`.
final class LocalNames: SyntaxVisitor {
    /// Where each variable is declared, in order.
    private(set) var variables: [String: [AbsolutePosition]] = [:]
    /// The variables whose value may go where `references` doesn't show it: those with accessors,
    /// observers or a wrapper, and those in `guard let phase`, which names the variable it reads only once.
    private(set) var untraceable: Set<String> = []
    /// Each place where a name stands alone, as in `phase` and not in `self.phase`.
    private(set) var references: [String: [DeclReferenceExprSyntax]] = [:]

    init(in node: Syntax) {
        super.init(viewMode: .sourceAccurate)
        walk(node)
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        for binding in node.bindings where binding.accessorBlock != nil || !node.attributes.isEmpty {
            if let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.identifier?.name {
                untraceable.insert(name)
            }
        }
        return .visitChildren
    }

    override func visit(_ node: OptionalBindingConditionSyntax) -> SyntaxVisitorContinueKind {
        if node.initializer == nil,
           let name = node.pattern.as(IdentifierPatternSyntax.self)?.identifier.identifier?.name {
            untraceable.insert(name)
        }
        return .visitChildren
    }

    override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
        if let name = node.identifier.identifier?.name { variables[name, default: []].append(node.position) }
        return .skipChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        let isMember = node.parent?.as(MemberAccessExprSyntax.self)?.declName.id == node.id
        if !isMember, let name = node.baseName.identifier?.name { references[name, default: []].append(node) }
        return .visitChildren
    }
}
