import SwiftSyntax

/// What tells the type that a name with only a dot in front belongs to.
enum ExpectedType {
    /// A type written for what the value is given to: a variable, a parameter or a function's result.
    case written(TypeSyntax)
    /// What the value is assigned to.
    case assigned(to: ExprSyntax)

    /// The type expected of `call`, which starts with a dot. Nil if it isn't written near it, as when
    /// the value is an argument of another call.
    init?(of call: FunctionCallExprSyntax) {
        var node = Syntax(call)
        while let parent = node.parent {
            if let expected = Self(given: node, in: parent) {
                self = expected
                return
            }
            guard let value = node.valueAround else { return nil }
            node = value
        }
        return nil
    }

    private init?(given value: Syntax, in parent: Syntax) {
        if let clause = parent.as(InitializerClauseSyntax.self) {
            let type = clause.parent?.as(PatternBindingSyntax.self)?.typeAnnotation?.type
                ?? clause.parent?.as(OptionalBindingConditionSyntax.self)?.typeAnnotation?.type
                ?? clause.parent?.as(FunctionParameterSyntax.self)?.type
            guard let type else { return nil }
            self = .written(type)
        } else if parent.is(ReturnStmtSyntax.self) || parent.isOnlyStatementOfFunction {
            guard let type = parent.resultTypeAround else { return nil }
            self = .written(type)
        } else if let sequence = value.sequenceAround, let target = sequence.assignmentTarget,
                  value.isValue(of: sequence) {
            self = .assigned(to: target)
        } else {
            return nil
        }
    }
}

private extension Syntax {
    /// The expression around that has the same type as this, as this is its value, or one of its values.
    var valueAround: Syntax? {
        guard let parent else { return nil }
        if let sequence = sequenceAround { return isValue(of: sequence) ? Syntax(sequence) : nil }
        switch parent.as(SyntaxEnum.self) {
        // In `.make().sorted()`, all of it has the type that `make()` is looked up in.
        case .memberAccessExpr(let member): return member.base?.id == id ? parent : nil
        case .functionCallExpr(let call): return call.calledExpression.id == id ? parent : nil
        case .tryExpr, .awaitExpr, .expressionStmt: return parent
        case .unresolvedTernaryExpr: return parent

        case .labeledExpr(let element):
            let tuple = element.parent?.parent?.as(TupleExprSyntax.self)
            return tuple?.elements.count == 1 && element.label == nil ? tuple.map { Syntax($0) } : nil

        case .codeBlockItem: return parent.branchAround
        case .ifExpr(let branch): return branch.elseBody?.id == id ? parent : nil
        default: return nil
        }
    }

    /// The `if` or `switch` that this statement is the value of a branch of.
    private var branchAround: Syntax? {
        guard let statements = parent?.as(CodeBlockItemListSyntax.self), statements.count == 1 else { return nil }
        if let block = statements.parent?.as(CodeBlockSyntax.self) {
            return block.parent.flatMap { $0.is(IfExprSyntax.self) ? $0 : nil }
        }
        let cases = statements.parent?.as(SwitchCaseSyntax.self)?.parent
        return cases?.parent.flatMap { $0.is(SwitchExprSyntax.self) ? $0 : nil }
    }

    var sequenceAround: SequenceExprSyntax? { parent?.parent?.as(SequenceExprSyntax.self) }

    /// Whether this element of `sequence` is what it gives or assigns: all of it, a branch of
    /// `isDone ? .failed(1) : .failed(2)`, or what follows `??`.
    func isValue(of sequence: SequenceExprSyntax) -> Bool {
        let elements = Array(sequence.elements)
        guard let index = elements.firstIndex(where: { $0.id == id }) else { return false }
        if elements[index].is(UnresolvedTernaryExprSyntax.self) { return true }
        guard index == elements.count - 1, index > 0 else { return false }
        let before = elements[index - 1]
        if before.is(UnresolvedTernaryExprSyntax.self) || before.is(AssignmentExprSyntax.self) { return true }
        // Other operators bind less tightly: `state == old ?? .failed(1)` is a `Bool`.
        let operators = elements[..<index].reversed()
            .prefix { !$0.is(UnresolvedTernaryExprSyntax.self) && !$0.is(AssignmentExprSyntax.self) }
            .filter { $0.is(BinaryOperatorExprSyntax.self) || $0.is(UnresolvedIsExprSyntax.self) }
        return before.is(BinaryOperatorExprSyntax.self)
            && operators.allSatisfy { $0.as(BinaryOperatorExprSyntax.self)?.operator.text == "??" }
    }

    /// Whether this is a statement whose value the function gives without a `return`.
    var isOnlyStatementOfFunction: Bool {
        guard self.is(CodeBlockItemSyntax.self), let statements = parent?.as(CodeBlockItemListSyntax.self) else {
            return false
        }
        return statements.count == 1 && statements.parent?.parent?.is(FunctionDeclSyntax.self) == true
    }

    /// The type written for the result of the function or closure around.
    var resultTypeAround: TypeSyntax? {
        for ancestor in Swift.sequence(first: self, next: \.parent).dropFirst() {
            if let function = ancestor.as(FunctionDeclSyntax.self) { return function.signature.returnClause?.type }
            if let closure = ancestor.as(ClosureExprSyntax.self) { return closure.signature?.returnClause?.type }
            if ancestor.is(AccessorBlockSyntax.self) || ancestor.is(MemberBlockSyntax.self) { return nil }
        }
        return nil
    }
}

private extension SequenceExprSyntax {
    /// `state` in `state = .failed(1)`.
    var assignmentTarget: ExprSyntax? {
        let start = Array(elements.prefix(2))
        return start.count == 2 && start[1].is(AssignmentExprSyntax.self) ? start[0] : nil
    }
}
