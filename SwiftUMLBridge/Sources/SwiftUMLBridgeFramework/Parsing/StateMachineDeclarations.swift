import SwiftSyntax

struct StateMachinePropertyInfo {
    let typeName: String
    /// True when the type came from the initializer fallback rather than an explicit annotation.
    let typeInferred: Bool
}

/// Collects what a file declares that a state machine is made of: the enums that can be its states,
/// and the properties that can hold one.
///
/// It is walked before `StateMachineExtractor`, which has to know a property's enum to tell
/// `Phase.running` from `other.phase` (#318), wherever in the file either is declared.
final class StateMachineDeclarations: TypeStackVisitor {
    /// Map of enum type name → ordered list of case names.
    /// Only present when every case has no associated values.
    private(set) var simpleEnums: [String: [String]] = [:]

    /// Per host type: property name → (declared type, whether type was inferred).
    private(set) var typeProperties: [String: [String: StateMachinePropertyInfo]] = [:]

    /// The names of Swift's own functions for printing that the file gives to something else, such as a
    /// function, a parameter or a closure.
    private(set) var redeclaredPrints: Set<String> = []

    private var functionDepth = 0

    // MARK: - Enum declarations (collect simple enums, then maintain the type stack)

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        let enumName = node.name.canonicalName
        var caseNames: [String] = []
        var rejected = false

        // Cases inside `#if` are read in every clause, so a case with associated values in any
        // clause rejects the enum, and a case declared in more than one clause is one state (#135).
        for decl in node.memberBlock.members.declarationsInEveryClause {
            guard let caseDecl = decl.as(EnumCaseDeclSyntax.self) else { continue }
            for element in caseDecl.elements {
                if element.parameterClause != nil {
                    rejected = true
                    break
                }
                let caseName = element.name.canonicalName
                if !caseNames.contains(caseName) { caseNames.append(caseName) }
            }
            if rejected { break }
        }

        if !rejected, !caseNames.isEmpty {
            simpleEnums[enumName] = caseNames
        }

        return super.visit(node)
    }

    // MARK: - Property declarations

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        guard let typeName = typeStack.last else { return .visitChildren }
        // Only consider properties declared at type-member scope, not locals inside functions.
        guard functionDepth == 0 else { return .visitChildren }

        for binding in node.bindings {
            guard let identifierPattern = binding.pattern.as(IdentifierPatternSyntax.self) else {
                continue
            }
            let propertyName = identifierPattern.identifier.canonicalName

            if let annotation = binding.typeAnnotation {
                let annotationText = annotation.type.canonicalDescription
                typeProperties[typeName, default: [:]][propertyName] = StateMachinePropertyInfo(
                    typeName: annotationText, typeInferred: false
                )
            } else if let inferred = Self.inferTypeFromInitializer(binding.initializer?.value) {
                // Fallback for property-wrapper inferred types like `@State var state = Light.red`.
                typeProperties[typeName, default: [:]][propertyName] = StateMachinePropertyInfo(
                    typeName: inferred, typeInferred: true
                )
            }
        }
        return .visitChildren
    }

    /// Infer a type name from an initializer expression like `Light.red` → `"Light"`.
    private static func inferTypeFromInitializer(_ expr: ExprSyntax?) -> String? {
        guard let expr else { return nil }
        if let memberAccess = expr.as(MemberAccessExprSyntax.self),
           let base = memberAccess.base?.as(DeclReferenceExprSyntax.self) {
            let name = base.baseName.canonicalName
            return name.first?.isUppercase == true ? name : nil
        }
        return nil
    }

    // MARK: - Function declarations

    override func visit(_: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        functionDepth += 1
        return .visitChildren
    }
    override func visitPost(_: FunctionDeclSyntax) { functionDepth -= 1 }

    override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
        if let name = token.identifier?.name, LocalVariables.prints.contains(name),
           token.parent?.is(DeclReferenceExprSyntax.self) != true {
            redeclaredPrints.insert(name)
        }
        return .visitChildren
    }

    // MARK: - Lookup

    /// The enum case that `expr` names, as a value of `property` of `type`: `.running`, or
    /// `Phase.running` if `Phase` is the property's enum and has that case.
    func enumCase(from expr: ExprSyntax, for property: String, of type: String?) -> String? {
        guard let memberAccess = expr.as(MemberAccessExprSyntax.self) else { return nil }
        let name = memberAccess.declName.baseName.memberReferenceName
        guard let base = memberAccess.base else { return name }
        // `Job.Phase.running` and `Self.Phase.running` name the enum as well.
        let enumName = base.as(MemberAccessExprSyntax.self)?.declName.baseName.memberReferenceName
            ?? base.as(DeclReferenceExprSyntax.self)?.baseName.canonicalName
        guard let type, let enumType = typeProperties[type]?[property]?.typeName, enumType == enumName,
              simpleEnums[enumType]?.contains(name) == true else { return nil }
        return name
    }
}
