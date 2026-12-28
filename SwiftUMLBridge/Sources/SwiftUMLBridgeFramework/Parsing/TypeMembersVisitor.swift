import Foundation
import SwiftSyntax

/// Collects what a file declares that a call can name, for `ProjectMembers`.
final class TypeMembersVisitor: TypeStackVisitor {
    private let file: URL?
    private var declared: FileMembers
    /// The whole names of the types that only this file sees.
    private var privateTypes: Set<String> = []

    init(file: URL?) {
        self.file = file
        declared = FileMembers(file: file)
        super.init(viewMode: .sourceAccurate)
    }

    /// What the file declares, once it is walked.
    var members: FileMembers {
        guard !privateTypes.isEmpty else { return declared }
        // An extension of a private type, and the types in it, are private as well.
        let isPrivate = { (path: String) in
            self.privateTypes.contains { path == $0 || path.hasPrefix($0 + ".") }
        }
        var split = declared
        split.own.merge(TypeDeclarations(
            types: declared.shared.types.filter { isPrivate($0.key) },
            typealiases: declared.shared.typealiases.filter { isPrivate($0.key) }
        ))
        split.shared.types = declared.shared.types.filter { !isPrivate($0.key) }
        split.shared.typealiases = declared.shared.typealiases.filter { !isPrivate($0.key) }
        return split
    }

    /// Changes what the type around `node` has.
    private func update(at node: some SyntaxProtocol, _ change: (inout TypeMembers) -> Void) {
        guard let path = typesAround.first?.paths[0] else { return }
        if node.isInsideBody {
            change(&declared.own.types[path, default: TypeMembers()])
        } else {
            change(&declared.shared.types[path, default: TypeMembers()])
        }
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        let name = node.name.canonicalName
        if node.isMember {
            let member = TypeMember(isCallable: true, isStatic: node.modifiers.isStatic)
            update(at: node) { $0.members[name, default: []].append(member) }
        } else if typeStack.isEmpty, !node.isInsideBody {
            declared.functions[name, default: []].append(OutsideFunction(
                parameters: node.signature.parameterClause.parameters.map { CallParameter($0) },
                onlyFile: node.modifiers.isPrivate ? file : nil
            ))
        }
        return .visitChildren
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        guard node.parent?.is(MemberBlockItemSyntax.self) == true else {
            if typeStack.isEmpty, !node.isInsideBody { addClosures(of: node) }
            return .visitChildren
        }
        for binding in node.bindings {
            guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else { continue }
            let value = binding.initializer?.value
            let isTypeWritten = binding.writtenType != nil || value?.isLiteral == true || value?.hasCast == true
            let member = TypeMember(
                isStatic: node.modifiers.isStatic, value: valueType(of: binding), isTypeWritten: isTypeWritten
            )
            update(at: node) { $0.members[pattern.identifier.canonicalName, default: []].append(member) }
        }
        return .visitChildren
    }

    /// `let log = { }` outside any type is called as a function there is.
    private func addClosures(of node: VariableDeclSyntax) {
        for binding in node.bindings {
            guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.canonicalName,
                  binding.writtenType?.isFunction == true || binding.initializer?.value.isClosure == true
            else { continue }
            declared.functions[name, default: []].append(OutsideFunction(
                parameters: nil, onlyFile: node.modifiers.isPrivate ? file : nil
            ))
        }
    }

    /// `case failed(Int)` is called to make a value, and `case idle` is one.
    override func visit(_ node: EnumCaseElementSyntax) -> SyntaxVisitorContinueKind {
        let isCallable = node.parameterClause != nil
        let value = isCallable ? nil : typesAround.first.map { ValueType(type: $0) }
        let member = TypeMember(isCallable: isCallable, isStatic: true, value: value)
        update(at: node) { $0.members[node.name.canonicalName, default: []].append(member) }
        return .visitChildren
    }

    private static let rawTypes: Set<String> = [
        "CGFloat", "Character", "Double", "Float", "Int", "Int16", "Int32", "Int64", "Int8", "String", "UInt", "UInt16",
        "UInt32", "UInt64", "UInt8",
    ]

    override func visit(_ node: GenericParameterSyntax) -> SyntaxVisitorContinueKind {
        if node.parent?.parent?.parent?.isProtocol(DeclGroupSyntax.self) == true {
            update(at: node) { $0.placeholders.insert(node.name.canonicalName) }
        }
        return .visitChildren
    }

    override func visit(_ node: AssociatedTypeDeclSyntax) -> SyntaxVisitorContinueKind {
        update(at: node) { $0.placeholders.insert(node.name.canonicalName) }
        return .visitChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        guard !node.isInsideBody else { return .visitChildren }
        let name = node.name.canonicalName
        let path = typesAround.first.map { "\($0.paths[0]).\(name)" } ?? name
        let target = node.initializer.value.extendedTypeName.map { type(named: $0) }
        let targets = Set([target].compactMap(\.self))
        if node.modifiers.isPrivate || node.isInPrivateExtension {
            declared.own.typealiases[path, default: []].formUnion(targets)
        } else {
            declared.shared.typealiases[path, default: []].formUnion(targets)
        }
        return .visitChildren
    }

    override func visit(_ node: MemberBlockSyntax) -> SyntaxVisitorContinueKind {
        // Also if it has none.
        let type = node.parent?.asProtocol(DeclGroupSyntax.self)
        // One local to a function isn't what the name means outside it.
        let isDeclared = type?.is(ExtensionDeclSyntax.self) == false && !node.isInsideBody
        update(at: node) { $0.isDeclared = $0.isDeclared || isDeclared }
        if let type, isDeclared, type.modifiers.isPrivate || type.isInPrivateExtension,
           let path = typesAround.first?.paths[0] { privateTypes.insert(path) }
        return .visitChildren
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        let kind = super.visit(node)
        update(at: node) { $0.isProtocol = true }
        return kind
    }

    /// `where Self: Base`, which only a protocol and its extensions can have, gives it all of `Base`.
    override func visit(_ node: ConformanceRequirementSyntax) -> SyntaxVisitorContinueKind {
        guard node.leftType.extendedTypeName == "Self",
              node.parent?.parent?.parent?.parent?.isProtocol(DeclGroupSyntax.self) == true else {
            return .visitChildren
        }
        let supertypes = node.rightType.conformedTypes.compactMap(\.extendedTypeName).map { type(named: $0) }
        update(at: node) { type in
            type.isProtocol = true
            type.supertypes += supertypes
        }
        return .visitChildren
    }

    override func visit(_ node: InheritanceClauseSyntax) -> SyntaxVisitorContinueKind {
        guard node.parent?.isProtocol(DeclGroupSyntax.self) == true, let path = typesAround.first?.paths[0] else {
            return .skipChildren
        }
        // `enum Level: String` has none of a string's methods.
        let isEnum = node.parent?.is(EnumDeclSyntax.self) == true
        let names = node.inheritedTypes
            .flatMap(\.type.conformedTypes)
            .compactMap(\.extendedTypeName)
            .filter { !isEnum || !Self.rawTypes.contains($0) }
        let supertypes = names.map { name in
            let type = type(named: name)
            // `struct Order: Order` in `Shop` has the `Order` outside.
            return TypeReference(name: type.name, paths: type.paths.filter { $0 != path })
        }
        update(at: node) { $0.supertypes += supertypes }
        return .skipChildren
    }
}

private extension DeclModifierListSyntax {
    /// Whether only the file, or less of it, sees what has them.
    var isPrivate: Bool { contains { [.keyword(.private), .keyword(.fileprivate)].contains($0.name.tokenKind) } }
}

private extension SyntaxProtocol {
    /// Whether this is in a `private extension`, which makes each of its members private.
    var isInPrivateExtension: Bool {
        enclosingTypeDeclaration?.as(ExtensionDeclSyntax.self)?.modifiers.isPrivate == true
    }
}

private extension ExprSyntax {
    /// Whether this is `{ }` or `({ })`.
    var isClosure: Bool { self.is(ClosureExprSyntax.self) || onlyElement?.isClosure == true }

    /// `value` in `(value)`.
    private var onlyElement: ExprSyntax? {
        guard let elements = self.as(TupleExprSyntax.self)?.elements, elements.count == 1 else { return nil }
        return elements.first?.expression
    }

    /// Whether a cast, as in `isTest ? Fake() as Storing : Store()`, tells something of the type of this.
    var hasCast: Bool {
        switch self.as(ExprSyntaxEnum.self) {
        case .asExpr, .unresolvedAsExpr: true
        case .awaitExpr(let awaited): awaited.expression.hasCast
        case .sequenceExpr(let sequence): sequence.elements.contains(where: \.hasCast)
        case .tryExpr(let attempt): attempt.expression.hasCast
        case .tupleExpr: onlyElement?.hasCast == true
        case .unresolvedTernaryExpr(let ternary): ternary.thenExpression.hasCast
        default: false
        }
    }

    /// Whether this is a value of one of Swift's own types, such as `8.4`.
    var isLiteral: Bool {
        // `-8.4` and `60 * 60`.
        if let prefixed = self.as(PrefixOperatorExprSyntax.self) { return prefixed.expression.isLiteral }
        if let sequence = self.as(SequenceExprSyntax.self) {
            return sequence.elements.allSatisfy { $0.is(BinaryOperatorExprSyntax.self) || $0.isLiteral }
        }
        switch kind {
        case .arrayExpr, .booleanLiteralExpr, .closureExpr, .dictionaryExpr, .floatLiteralExpr, .integerLiteralExpr,
             .nilLiteralExpr, .simpleStringLiteralExpr, .stringLiteralExpr, .tupleExpr:
            return true

        default: return false
        }
    }
}

private extension TypeSyntax {
    /// Whether a value of it is a closure, which may be missing.
    var isFunction: Bool {
        switch self.as(TypeSyntaxEnum.self) {
        case .functionType: true
        case .attributedType(let attributed): attributed.baseType.isFunction
        case .implicitlyUnwrappedOptionalType(let optional): optional.wrappedType.isFunction
        case .optionalType(let optional): optional.wrappedType.isFunction
        case .tupleType(let tuple): tuple.parenthesizedType?.isFunction == true
        default: false
        }
    }
}
