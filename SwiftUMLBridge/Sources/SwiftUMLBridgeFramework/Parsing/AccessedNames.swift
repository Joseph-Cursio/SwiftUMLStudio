import SwiftSyntax

private final class AccessedNamesVisitor: SyntaxVisitor {
    private(set) var names: Set<String> = []
    /// Whether a function, initializer or subscript may give the value: `load()`, `Phase(rawValue: raw)`,
    /// `values[.phase]`.
    private(set) var usesFunction = false

    /// What a `defer` does comes after the value.
    override func visit(_: DeferStmtSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        // One with a closure that takes nothing is taken to give what that names: `withLock { _phase }`.
        let closure = node.trailingClosure
            ?? node.arguments.lazy.compactMap { $0.expression.as(ClosureExprSyntax.self) }.first
        let isWrapper = closure.map { !takesParameters($0) } ?? false
        if !isWrapper, !isOnlyStatement(node) { usesFunction = true }
        return .visitChildren
    }

    override func visit(_: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
        usesFunction = true
        return .visitChildren
    }

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        // `shared._phase` can be the type's own too. A case, like `.idle`, has no base.
        if let base = node.base {
            insert(node.declName.baseName.memberReferenceName)
            walk(base)
        }
        return .skipChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        insert(node.baseName.canonicalName)
        return .skipChildren
    }

    /// Whether `node` is a statement among others, so that its value isn't used: `access(keyPath: \.phase)`.
    private func isOnlyStatement(_ node: FunctionCallExprSyntax) -> Bool {
        guard let statements = node.parent?.parent?.as(CodeBlockItemListSyntax.self) else { return false }
        return statements.count > 1
    }

    private func takesParameters(_ closure: ClosureExprSyntax) -> Bool {
        closure.signature?.parameterClause != nil || closure.tokens(viewMode: .sourceAccurate).contains {
            if case .dollarIdentifier = $0.tokenKind { return true }
            return false
        }
    }

    /// `_phase` and `$phase` are also the wrapper that stores `phase`, and what that projects.
    private func insert(_ name: String) {
        names.insert(name)
        if name.hasPrefix("_") || name.hasPrefix("$") { names.insert(String(name.dropFirst())) }
    }
}

/// Finds what a setter assigns its new value to: `_phase` in `_phase = newValue`.
private final class StoredNamesVisitor: SyntaxVisitor {
    private let newValue: String
    private(set) var names: Set<String> = []
    private(set) var usesFunction = false

    init(newValue: String) {
        self.newValue = newValue
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        let elements = Array(node.elements)
        guard elements.count > 2, elements[1].is(AssignmentExprSyntax.self) else { return .visitChildren }
        let assigned = AccessedNamesVisitor(viewMode: .sourceAccurate)
        elements[2...].forEach { assigned.walk($0) }
        if assigned.names.contains(newValue) {
            let target = AccessedNamesVisitor(viewMode: .sourceAccurate)
            target.walk(elements[0])
            names.formUnion(target.names)
            usesFunction = usesFunction || target.usesFunction
        }
        return .visitChildren
    }
}

/// The names in the accessors of a computed property that can be the members of its type that have its
/// value: `_state` in `get { lock.withLock { self._state } }`.
struct AccessedNames {
    private(set) var names: Set<String> = []
    /// Whether the value may also come from a function, which can read any property.
    private(set) var usesFunction = false

    /// Nil for a stored property with observers.
    init?(in accessors: AccessorBlockSyntax) {
        guard case .accessors(let list) = accessors.accessors else {
            read(accessors)
            return
        }
        if list.allSatisfy({ ["willSet", "didSet"].contains($0.accessorSpecifier.text) }) { return nil }
        for accessor in list {
            if ["get", "_read"].contains(accessor.accessorSpecifier.text) {
                read(accessor)
            } else {
                let newValue = accessor.parameters?.name.canonicalName ?? "newValue"
                let stored = StoredNamesVisitor(newValue: newValue)
                stored.walk(accessor)
                names.formUnion(stored.names)
                usesFunction = usesFunction || stored.usesFunction
            }
        }
    }

    private mutating func read(_ node: some SyntaxProtocol) {
        let visitor = AccessedNamesVisitor(viewMode: .sourceAccurate)
        visitor.walk(node)
        names.formUnion(visitor.names)
        usesFunction = usesFunction || visitor.usesFunction
    }

    func union(_ other: Self) -> Self {
        var result = self
        result.names.formUnion(other.names)
        result.usesFunction = usesFunction || other.usesFunction
        return result
    }
}
