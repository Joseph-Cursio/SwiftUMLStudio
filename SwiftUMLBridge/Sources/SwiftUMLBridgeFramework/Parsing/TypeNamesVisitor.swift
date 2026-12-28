import SwiftSyntax

/// Collects the names that types have in a file, for `ProjectTypeNames`.
final class TypeNamesVisitor: TypeStackVisitor {
    private var typeNames = ProjectTypeNames()

    static func typeNames(in file: SourceFileSyntax) -> ProjectTypeNames {
        let visitor = TypeNamesVisitor(viewMode: .sourceAccurate)
        visitor.walk(file)
        return visitor.typeNames
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        typeNames.typealiases.append((node.name.canonicalName, CallParameterType(node.initializer.value)))
        return .visitChildren
    }

    override func visit(_ node: GenericParameterSyntax) -> SyntaxVisitorContinueKind {
        typeNames.placeholders.insert(node.name.canonicalName)
        return .visitChildren
    }

    override func visit(_ node: AssociatedTypeDeclSyntax) -> SyntaxVisitorContinueKind {
        typeNames.placeholders.insert(node.name.canonicalName)
        return .visitChildren
    }

    override func visit(_: MemberBlockSyntax) -> SyntaxVisitorContinueKind {
        if let name = typeStack.last?.split(separator: ".").last { typeNames.types.insert(String(name)) }
        return .visitChildren
    }
}
