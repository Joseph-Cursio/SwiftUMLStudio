import SwiftSyntax

/// What a call is made on.
extension ExprSyntax {
    /// Whether a call of it calls into the type around it: a bare name, `.name`, `self.name`,
    /// `self().name`, or the same with `Self`.
    var isMemberOfTypeAround: Bool {
        if self.is(DeclReferenceExprSyntax.self) { return true }
        guard let member = self.as(MemberAccessExprSyntax.self) else { return false }
        guard let base = member.base else { return true }
        return (base.instantiatedType ?? base).isSelf
    }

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

    /// `Self.shared` for a path of names from `Self`, without the spaces and comments in it.
    var pathFromSelf: String? {
        if let reference = self.as(DeclReferenceExprSyntax.self) {
            return reference.baseName.expressionName == "Self" ? "Self" : nil
        }
        guard let member = self.as(MemberAccessExprSyntax.self),
              let path = member.base?.pathFromSelf else { return nil }
        return path + "." + member.declName.baseName.canonicalName
    }

    /// Whether this is only names with dots between them, as `Store.shared` and `Box<Int>.shared` are.
    var isMemberPath: Bool {
        switch self.as(ExprSyntaxEnum.self) {
        case .declReferenceExpr: true
        case .genericSpecializationExpr(let specialized): specialized.expression.isMemberPath
        case .memberAccessExpr(let member): member.base?.isMemberPath == true
        default: false
        }
    }
}
