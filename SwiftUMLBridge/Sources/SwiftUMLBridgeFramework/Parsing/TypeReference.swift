import SwiftSyntax

/// A type, as a name written somewhere means it.
struct TypeReference: Sendable, Hashable {
    /// The name that it is drawn under.
    let name: String
    /// The whole names (`CallBody.wholePath`) that it can have, in the order Swift looks them up:
    /// `Order` written in a member of `Shop.Cart` is `Shop.Cart.Order`, `Shop.Order` or `Order` (#337).
    /// A type that Swift finds in another way, as through a superclass, isn't among them.
    let paths: [String]

    static let optional = Self(name: "Optional", paths: ["Optional"])
}

extension TypeStackVisitor {
    /// The types around, innermost first. `extension Shop.Order` is one type, so `Shop`'s other
    /// members aren't seen in it by their last name alone (#337).
    var typesAround: [TypeReference] {
        typeStack.indices.reversed().map {
            TypeReference(name: typeStack[$0], paths: [spellOut(typeStack[...$0].joined(separator: "."))])
        }
    }

    /// The type that `name` means where the visitor is, once typealiases are followed (#125).
    func type(named name: String) -> TypeReference {
        guard let around = typeStack.last else { return TypeReference(name: name, paths: [name]) }
        if name == "Self" { return typesAround[0] }
        let written = name.hasPrefix("Self.") ? around + name.dropFirst("Self".count) : name
        let resolved = resolveTypeName(written)
        // What a typealias stands for isn't looked up from here again.
        return TypeReference(
            name: resolved, paths: typesAround.map { "\($0.paths[0]).\(written)" } + [resolved, spellOut(resolved)]
        )
    }

    /// An instance of the type that `name` means at `node`. Nil for a generic parameter of a function, which
    /// can be any type.
    func valueType(named name: String, at node: some SyntaxProtocol) -> ValueType? {
        guard !node.isGenericParameterOfFunction(String(name.prefix { $0 != "." })) else { return nil }
        return ValueType(type: type(named: name), isSelf: name == "Self")
    }

    /// The type of a value declared as `type`. Nil for one that says no type's name, as `some View`.
    func valueType(_ type: TypeSyntax) -> ValueType? {
        switch type.as(TypeSyntaxEnum.self) {
        case .attributedType(let attributed): return valueType(attributed.baseType)
        case .implicitlyUnwrappedOptionalType(let optional): return valueType(optional.wrappedType)

        case .optionalType(let type): return optional(type.wrappedType)

        case .tupleType(let tuple): return tuple.parenthesizedType.flatMap(valueType)

        case .identifierType(let named) where named.name.canonicalName == "Optional":
            guard let wrapped = named.genericArgumentClause?.arguments.first?.argument.as(TypeSyntax.self) else {
                return nil
            }
            return optional(wrapped)

        default:
            // A typealias of an optional doesn't say here what is in it.
            let value = type.extendedTypeName.flatMap { valueType(named: $0, at: type) }
            return value?.type.name == "Optional" ? nil : value
        }
    }

    private func optional(_ wrapped: TypeSyntax) -> ValueType? {
        var value = valueType(wrapped)
        value?.isOptional = true
        return value
    }

    /// The type of `expr`, if it is an instance made with `Store()`, or a path such as `Store.shared`.
    func valueType(of expr: ExprSyntax) -> ValueType? {
        if let attempt = expr.as(TryExprSyntax.self) { return valueType(of: attempt.expression) }
        if let awaited = expr.as(AwaitExprSyntax.self) { return valueType(of: awaited.expression) }
        if let cast = expr.cast { return cast.isOptional ? optional(cast.type) : valueType(cast.type) }
        if let made = expr.instantiatedType?.typeReferenceName { return valueType(named: made, at: expr) }
        return memberPath(expr).flatMap { $0.members.isEmpty ? nil : $0 }
    }

    /// The type and the names after it in `Store.shared.queue`. Nil if it isn't only names, as with what
    /// a call or a subscript gives (#336).
    func memberPath(_ expr: ExprSyntax) -> ValueType? {
        if let name = expr.typeReferenceName { return valueType(named: name, at: expr) }
        guard let member = expr.as(MemberAccessExprSyntax.self), var path = member.base.flatMap(memberPath) else {
            return nil
        }
        // `Store.self` is the type.
        if !member.declName.baseName.isSelfKeyword { path.members.append(member.declName.baseName.memberReferenceName) }
        return path
    }

    /// The type of the variable or property that `binding` declares.
    func valueType(of binding: PatternBindingSyntax) -> ValueType? {
        if let type = binding.writtenType { return valueType(type) }
        return binding.initializer.flatMap { valueType(of: $0.value) }
    }
}

extension PatternBindingSyntax {
    /// The type written for it, which is after the last name in `var state, old: State`.
    var writtenType: TypeSyntax? {
        if typeAnnotation != nil || initializer != nil { return typeAnnotation?.type }
        let next = parent?.as(PatternBindingListSyntax.self)?.drop { $0.id != id }.dropFirst().first
        return next?.writtenType
    }
}

extension ExprSyntax {
    /// The type in `value as Store`, `value as! Store` and `value as? Store`.
    var cast: (type: TypeSyntax, isOptional: Bool)? {
        if let folded = self.as(AsExprSyntax.self) {
            return (folded.type, folded.questionOrExclamationMark?.tokenKind == .postfixQuestionMark)
        }
        let parts = self.as(SequenceExprSyntax.self).map { Array($0.elements) } ?? []
        // `old ?? value as Store` and `value as Storing as! Store` are of the last type as well.
        let isOnlyCast = parts.enumerated().allSatisfy { index, part in
            index.isMultiple(of: 2) || part.is(UnresolvedAsExprSyntax.self)
                || part.as(BinaryOperatorExprSyntax.self)?.operator.text == "??"
        }
        guard isOnlyCast, let unresolved = parts.dropLast().last?.as(UnresolvedAsExprSyntax.self),
              let written = parts.last?.as(TypeExprSyntax.self) else { return nil }
        return (written.type, unresolved.questionOrExclamationMark?.tokenKind == .postfixQuestionMark)
    }
}

private extension SyntaxProtocol {
    /// Whether a function, initializer or subscript around this has a generic parameter named `name`.
    func isGenericParameterOfFunction(_ name: String) -> Bool {
        for ancestor in sequence(first: Syntax(self), next: \.parent) {
            if ancestor.is(MemberBlockSyntax.self) { return false }
            let clause = ancestor.as(FunctionDeclSyntax.self)?.genericParameterClause
                ?? ancestor.as(InitializerDeclSyntax.self)?.genericParameterClause
                ?? ancestor.as(SubscriptDeclSyntax.self)?.genericParameterClause
            if clause?.parameters.contains(where: { $0.name.canonicalName == name }) == true { return true }
        }
        return false
    }
}

private extension TokenSyntax {
    var isSelfKeyword: Bool { tokenKind == .keyword(.self) }
}
