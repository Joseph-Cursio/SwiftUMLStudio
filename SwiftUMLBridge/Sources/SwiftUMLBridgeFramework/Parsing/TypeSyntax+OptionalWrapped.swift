import SwiftSyntax

extension TypeSyntax {
    /// The `T` of `T?`, `T!` and `Optional<T>`.
    var optionalWrapped: TypeSyntax? {
        self.as(OptionalTypeSyntax.self)?.wrappedType
            ?? self.as(ImplicitlyUnwrappedOptionalTypeSyntax.self)?.wrappedType
            ?? genericArgument(of: "Optional")
    }

    /// The `T` of `name<T>`, for a type of Swift's.
    func genericArgument(of name: String) -> TypeSyntax? {
        guard names(name, bareOrIn: "Swift") else { return nil }
        let clause = self.as(IdentifierTypeSyntax.self)?.genericArgumentClause
            ?? self.as(MemberTypeSyntax.self)?.genericArgumentClause
        guard let arguments = clause?.arguments, arguments.count == 1 else { return nil }
        return arguments.first?.argument.as(TypeSyntax.self)
    }
}
