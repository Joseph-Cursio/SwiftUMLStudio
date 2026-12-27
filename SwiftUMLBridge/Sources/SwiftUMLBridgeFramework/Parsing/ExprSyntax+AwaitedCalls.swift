import SwiftSyntax

extension ExprSyntax {
    /// The calls that an `await` in front of this, or an `async let` it is the value of, is taken
    /// to wait for (#338): `items()` in `items().count`, and both calls in `(first(), second())`.
    /// Syntax can't tell which part is asynchronous, so of an expression with operators that is the
    /// call in the first operand, and a call's arguments aren't looked at.
    var awaitedCalls: [FunctionCallExprSyntax] { awaitedCalls(readingMember: false) }

    /// The call that this is and nothing else, as `load()` in `(load())` and `try load()!`: an `await`
    /// in front has nothing else to wait for.
    var onlyCall: FunctionCallExprSyntax? {
        if let call = self.as(FunctionCallExprSyntax.self) { return call }
        if let tuple = self.as(TupleExprSyntax.self) {
            return tuple.elements.count == 1 ? tuple.elements.first?.expression.onlyCall : nil
        }
        return wrappedExpression?.onlyCall
    }

    /// The values that the branches of an `if` or a `switch` give, and otherwise this itself. An
    /// `async let` waits for those, but Swift takes no `await` in front of an `if`.
    var branchValues: [ExprSyntax] {
        if let choice = self.as(IfExprSyntax.self) {
            let otherwise: [ExprSyntax] = switch choice.elseBody {
            case .ifExpr(let next): ExprSyntax(next).branchValues
            case .codeBlock(let block): block.statements.branchValues
            case nil: []
            }
            return choice.body.statements.branchValues + otherwise
        }
        if let choice = self.as(SwitchExprSyntax.self) {
            return choice.cases.flatMap { $0.as(SwitchCaseSyntax.self)?.statements.branchValues ?? [] }
        }
        return [self]
    }

    /// Whether this is `await` and what it waits for, also after `try` or `unsafe`.
    var isAwait: Bool {
        switch self.as(ExprSyntaxEnum.self) {
        case .awaitExpr: true
        case .tryExpr(let attempt): attempt.expression.isAwait
        case .unsafeExpr(let unsafe): unsafe.expression.isAwait
        default: false
        }
    }
}

private extension ExprSyntax {
    /// `readingMember` is whether a property or a subscript of this is what is waited for if this
    /// isn't, as in `Task { … }.value`.
    func awaitedCalls(readingMember: Bool) -> [FunctionCallExprSyntax] {
        switch self.as(ExprSyntaxEnum.self) {
        case .functionCallExpr(let call):
            return readingMember && call.makesInstance ? [] : [call]

        case .memberAccessExpr(let member):
            return member.base?.awaitedCalls(readingMember: true) ?? []

        case .subscriptCallExpr(let element):
            return element.calledExpression.awaitedCalls(readingMember: true)

        case .tupleExpr(let tuple):
            return tuple.elements.flatMap { $0.expression.awaitedCalls(readingMember: readingMember) }

        case .arrayExpr(let array):
            return array.elements.flatMap { $0.expression.awaitedCalls(readingMember: readingMember) }

        case .dictionaryExpr(let dictionary):
            guard case .elements(let elements) = dictionary.content else { return [] }
            return elements.flatMap { [$0.key, $0.value] }.flatMap { $0.awaitedCalls(readingMember: readingMember) }

        case .sequenceExpr(let sequence):
            return sequence.elements.first?.awaitedCalls(readingMember: readingMember) ?? []

        default:
            return wrappedExpression?.awaitedCalls(readingMember: readingMember) ?? []
        }
    }

    /// `x` in `x!`, `x?`, `!x`, `try x` and `unsafe x`.
    var wrappedExpression: ExprSyntax? {
        switch self.as(ExprSyntaxEnum.self) {
        case .forceUnwrapExpr(let unwrap): unwrap.expression
        case .optionalChainingExpr(let optional): optional.expression
        case .prefixOperatorExpr(let prefixed): prefixed.expression
        case .tryExpr(let attempt): attempt.expression
        case .unsafeExpr(let unsafe): unsafe.expression
        default: nil
        }
    }
}

private extension CodeBlockItemListSyntax {
    /// The value of a branch, which is all there is in it.
    var branchValues: [ExprSyntax] {
        guard count == 1, let only = first?.item else { return [] }
        let value = only.as(ExprSyntax.self) ?? only.as(ExpressionStmtSyntax.self)?.expression
        return value?.branchValues ?? []
    }
}

private extension FunctionCallExprSyntax {
    /// Whether this makes an instance, as `Counter()`, `Counter.init()` and `Task.detached { … }` do.
    /// Few initializers are asynchronous, so in `await Counter().total` the property is.
    var makesInstance: Bool {
        if calledExpression.typeReferenceName != nil { return true }
        guard let member = calledExpression.as(MemberAccessExprSyntax.self) else { return false }
        return member.namesInitializer || member.base?.typeReferenceName == "Task"
    }
}
