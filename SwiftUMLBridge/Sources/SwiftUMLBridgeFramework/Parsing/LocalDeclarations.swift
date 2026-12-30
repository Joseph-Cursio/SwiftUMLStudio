import SwiftSyntax

/// What the bare names in functions mean: a variable, a parameter, a capture or the like, or a member.
///
/// Swift's own lookup goes over the code around a name, so looking up every one would take a time that grows
/// with the square of a function's length. So each member is gone over once, for where it declares a name.
final class LocalDeclarations {
    private var members: [SyntaxIdentifier: MemberDeclarations] = [:]
    /// Whether each parameter of a closure without a type is assigned to.
    private var changes: [SyntaxIdentifier: Bool] = [:]

    /// What declares the name in `reference`. Nil if it means a member or something outside the type.
    func declaration(of reference: DeclReferenceExprSyntax) -> Syntax? {
        reference.baseName.identifier.flatMap { declaration(of: $0, at: Syntax(reference)) }
    }

    /// Whether `expr` is a parameter that only hands in a value, and so has nothing to do with a property of
    /// the same name. The property may be handed in for an `inout` one.
    func isValueParameter(_ expr: ExprSyntax) -> Bool {
        guard let reference = expr.as(DeclReferenceExprSyntax.self), let name = reference.baseName.identifier else {
            return false
        }
        var found = declaration(of: reference)
        // In `{ [phase] in … }`, it is what it is around the closure.
        while let capture = found?.as(ClosureCaptureSyntax.self), capture.initializer == nil {
            found = capture.closureAround?.parent.flatMap { declaration(of: name, at: $0) }
        }
        if let found, found.is(AccessorParametersSyntax.self) || found.is(AccessorDeclSyntax.self) { return true }
        if let parameter = found?.as(FunctionParameterSyntax.self) { return !parameter.type.isInout }
        if let type = found?.as(ClosureParameterSyntax.self)?.type { return !type.isInout }
        guard let found, found.isParameter else { return false }
        let isChanged = changes[found.id] ?? isAssigned(found, named: name)
        changes[found.id] = isChanged
        return !isChanged
    }

    /// Whether the member that `node` is in has so many names that no more are looked up.
    func hasGivenUp(around node: some SyntaxProtocol) -> Bool {
        declarations(around: Syntax(node))?.hasGivenUp == true
    }

    /// Whether the member has so many names that it isn't looked up if `reference` means a variable, though one
    /// has its name.
    func isUndecided(_ reference: DeclReferenceExprSyntax) -> Bool {
        guard let name = reference.baseName.identifier, let around = declarations(around: Syntax(reference)) else {
            return false
        }
        return around.hasGivenUp && around.declares(name)
    }

    private func declaration(of name: Identifier, at node: Syntax) -> Syntax? {
        declarations(around: node)?.declaration(of: name, at: node)
    }

    private func declarations(around node: Syntax) -> MemberDeclarations? {
        guard let member = sequence(first: node, next: \.parent)
            .first(where: { $0.is(MemberBlockItemSyntax.self) }) else { return nil }
        let declarations = members[member.id] ?? MemberDeclarations(in: member)
        members[member.id] = declarations
        return declarations
    }

    /// Whether the closure that has `parameter` assigns to it. Then it is `inout`.
    private func isAssigned(_ parameter: Syntax, named name: Identifier) -> Bool {
        parameter.closureAround?.tokens(viewMode: .sourceAccurate).contains { token in
            guard token.identifier == name, let reference = token.parent?.as(DeclReferenceExprSyntax.self),
                  reference.isAssigned else { return false }
            return declaration(of: reference) == parameter
        } == true
    }
}

extension SyntaxProtocol {
    /// Whether this is the pattern of a variable that starts with the value of the property with its name:
    /// `let phase = self.phase`, or `if let phase`.
    var isCopyOfProperty: Bool {
        guard let name = self.as(IdentifierPatternSyntax.self)?.identifier.canonicalName else { return false }
        if let binding = parent?.as(OptionalBindingConditionSyntax.self) {
            return binding.initializer.map { $0.value.unwrapped.ownPropertyName == name } ?? true
        }
        return parent?.as(PatternBindingSyntax.self)?.initializer?.value.unwrapped.ownPropertyName == name
    }

    /// Whether this runs as part of an initializer, which sets the first state. A closure in one runs later.
    var isDirectlyInInitializer: Bool {
        for ancestor in sequence(first: Syntax(self), next: \.parent) {
            switch ancestor.kind {
            case .initializerDecl: return true

            // `var phase: Phase { init { … } get { … } }` has code that only an initializer runs.
            case .accessorDecl:
                return ancestor.as(AccessorDeclSyntax.self)?.accessorSpecifier.tokenKind == .keyword(.`init`)

            case .closureExpr, .functionDecl, .accessorBlock, .memberBlockItem: return false

            default: continue
            }
        }
        return false
    }
}

private extension SyntaxProtocol {
    var closureAround: ClosureExprSyntax? {
        sequence(first: Syntax(self), next: \.parent).lazy.compactMap { $0.as(ClosureExprSyntax.self) }.first
    }
}

private extension TypeSyntax {
    var isInout: Bool {
        self.as(AttributedTypeSyntax.self)?.specifiers.contains {
            $0.as(SimpleTypeSpecifierSyntax.self)?.specifier.tokenKind == .keyword(.inout)
        } == true
    }
}
