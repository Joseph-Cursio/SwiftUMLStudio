import SwiftSyntax

/// A type written as one or more names: `["Flow", "Phase"]` for `Flow.Phase`.
struct WrittenType {
    var names: [String]
    /// Whether some name has generic arguments, which `names` leaves out.
    var hasArguments = false
}

extension TypeSyntax {
    var writtenType: WrittenType? {
        if let identifier = self.as(IdentifierTypeSyntax.self) {
            return WrittenType(
                names: [identifier.name.expressionName], hasArguments: identifier.genericArgumentClause != nil
            )
        }
        guard let member = self.as(MemberTypeSyntax.self), var type = member.baseType.writtenType else { return nil }
        type.names.append(member.name.memberReferenceName)
        type.hasArguments = type.hasArguments || member.genericArgumentClause != nil
        return type
    }
}

extension ExprSyntax {
    /// The type that this names, as `Flow.Phase` in `Flow.Phase.idle`.
    var writtenType: WrittenType? {
        if let reference = self.as(DeclReferenceExprSyntax.self) {
            return WrittenType(names: [reference.baseName.expressionName])
        }
        if let generic = self.as(GenericSpecializationExprSyntax.self), let type = generic.expression.writtenType {
            return WrittenType(names: type.names, hasArguments: true)
        }
        guard let member = self.as(MemberAccessExprSyntax.self), var type = member.base?.writtenType else { return nil }
        type.names.append(member.declName.baseName.memberReferenceName)
        return type
    }
}
