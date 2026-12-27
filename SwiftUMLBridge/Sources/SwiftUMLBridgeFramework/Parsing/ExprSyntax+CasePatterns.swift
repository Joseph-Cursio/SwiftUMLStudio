import SwiftSyntax

extension ExpressionPatternSyntax {
    /// The parts of this pattern that are written like a call and match an enum case instead (#336):
    /// `.failed(let code)`, also in a tuple, in another case's values, before `?` and before `as`.
    /// Any other call in a pattern is one, as in `case 0..<limit():` and `case .failed(limit()):`.
    var casePatterns: [FunctionCallExprSyntax] { expression.casePatterns }
}

private extension ExprSyntax {
    var casePatterns: [FunctionCallExprSyntax] {
        switch self.as(ExprSyntaxEnum.self) {
        case .functionCallExpr(let call):
            return call.matchesCase ? [call] + call.arguments.flatMap(\.expression.casePatterns) : []

        case .tupleExpr(let tuple):
            return tuple.elements.flatMap(\.expression.casePatterns)

        case .optionalChainingExpr(let optional):
            return optional.expression.casePatterns

        case .sequenceExpr(let sequence):
            // Only `pattern as Type` has a pattern in it: the operands of an operator are values.
            guard let first = sequence.elements.first,
                  sequence.elements.dropFirst().first?.is(UnresolvedAsExprSyntax.self) == true else { return [] }
            return first.casePatterns

        default:
            return []
        }
    }

    /// Whether this value of a pattern names what it matches or ignores it, as `let code`, `_` and
    /// `(let code, _)` do. The argument of a call can't.
    var bindsOrIgnores: Bool {
        switch self.as(ExprSyntaxEnum.self) {
        case .patternExpr, .discardAssignmentExpr:
            return true

        case .tupleExpr(let tuple):
            return tuple.elements.contains(where: \.expression.bindsOrIgnores)

        case .functionCallExpr(let call):
            return call.arguments.contains(where: \.expression.bindsOrIgnores)

        case .optionalChainingExpr(let optional):
            return optional.expression.bindsOrIgnores

        default:
            return false
        }
    }
}

private extension FunctionCallExprSyntax {
    /// Whether this, written as a pattern, matches an enum case and calls nothing. `.failed(1)`,
    /// `State.failed(1)` and `.success()`, for a `Void` value, are taken for one, though a static
    /// method can be written the same way. `limit(1)`, `.init(1)` and `State.Code(1)` are taken for
    /// calls, though the enum's own static methods can write a case as the first, and a case with a
    /// capital looks like the last.
    var matchesCase: Bool {
        if arguments.contains(where: \.expression.bindsOrIgnores) { return true }
        guard let member = calledExpression.as(MemberAccessExprSyntax.self), !member.namesInitializer,
              calledExpression.typeReferenceName == nil else { return false }
        return member.base.map { $0.typeReferenceName != nil } ?? true
    }
}

extension MemberAccessExprSyntax {
    /// Whether this is `Store.init` or `.init`, not a method declared as `` `init` ``.
    var namesInitializer: Bool { declName.baseName.tokenKind == .keyword(.`init`) }
}
