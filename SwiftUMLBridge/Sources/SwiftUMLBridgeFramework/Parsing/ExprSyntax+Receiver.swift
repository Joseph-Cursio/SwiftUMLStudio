import SwiftSyntax

/// What a call is made on.
extension ExprSyntax {
    /// Whether this is `self` or `Self`. Told from the token, so a comment beside it does not count
    /// and `` `self` `` is `self` as well, though `canonicalName` keeps its backticks.
    var isSelf: Bool {
        let name = self.as(DeclReferenceExprSyntax.self)?.baseName.expressionName
        return name == "self" || name == "Self"
    }

    /// What `Foo()`, `Foo.init()` and `self()` make a value from: `Foo` and `self`. `nil` for a
    /// call of any other member, whose result can be of any type.
    var instantiatedType: ExprSyntax? {
        guard let called = self.as(FunctionCallExprSyntax.self)?.calledExpression else { return nil }
        if let member = called.as(MemberAccessExprSyntax.self), member.namesInitializer { return member.base }
        return called.isSelf || called.typeReferenceName != nil ? called : nil
    }
}
