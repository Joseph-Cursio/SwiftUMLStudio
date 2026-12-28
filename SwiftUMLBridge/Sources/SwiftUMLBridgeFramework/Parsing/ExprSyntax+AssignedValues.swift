import SwiftSyntax

extension Collection where Element == ExprSyntax {
    /// The values that an assignment can give, of which these are the elements after its `=`: both
    /// `.running` and `.idle` in `phase = isReady ? .running : .idle` (#309). Nil stands for one that is
    /// only told by all of an expression, such as `last ?? .idle`.
    var assignedValues: [ExprSyntax?] {
        var values: [ExprSyntax?] = []
        // The elements since the last `? … :`: a condition if another follows, and otherwise the value.
        var rest: [ExprSyntax] = []
        for element in self {
            if let ternary = element.as(UnresolvedTernaryExprSyntax.self) {
                values += ternary.thenExpression.assignedValues
                rest = []
            } else {
                rest.append(element)
            }
        }
        guard rest.count == 1, let value = rest.first else { return values + [nil] }
        return values + value.assignedValues
    }
}

private extension ExprSyntax {
    /// The values that this can have: one for each branch of a conditional, `if` or `switch` expression.
    var assignedValues: [ExprSyntax?] {
        switch self.as(ExprSyntaxEnum.self) {
        case .sequenceExpr(let sequence): return sequence.elements.assignedValues
        case .ifExpr(let ifExpr): return ifExpr.branchValues

        case .switchExpr(let switchExpr): return switchExpr.cases.branchValues

        case .tupleExpr(let tuple):
            guard tuple.elements.count == 1, let element = tuple.elements.first else { return [self] }
            return element.expression.assignedValues

        case .tryExpr(let tryExpr): return tryExpr.expression.assignedValues
        case .awaitExpr(let awaitExpr): return awaitExpr.expression.assignedValues
        default: return [self]
        }
    }
}

private extension IfExprSyntax {
    var branchValues: [ExprSyntax?] {
        switch elseBody {
        case .ifExpr(let next): body.statements.branchValues + next.branchValues
        case .codeBlock(let block): body.statements.branchValues + block.statements.branchValues
        case nil: body.statements.branchValues
        }
    }
}

private extension SwitchCaseListSyntax {
    var branchValues: [ExprSyntax?] {
        flatMap { element in
            switch element {
            case .switchCase(let switchCase): switchCase.statements.branchValues
            case .ifConfigDecl(let ifConfig): ifConfig.branchValues
            }
        }
    }
}

private extension IfConfigDeclSyntax {
    /// Those of every clause, as which one is built isn't known.
    var branchValues: [ExprSyntax?] {
        clauses.flatMap { clause -> [ExprSyntax?] in
            switch clause.elements {
            case .statements(let statements): statements.branchValues
            case .switchCases(let cases): cases.branchValues
            default: []
            }
        }
    }
}

private extension CodeBlockItemListSyntax {
    /// What a branch of an `if` or `switch` expression gives. Nothing if it ends in an error instead.
    var branchValues: [ExprSyntax?] {
        if last?.item.is(ThrowStmtSyntax.self) == true { return [] }
        guard count == 1, let item = first?.item else { return [nil] }
        if let ifConfig = item.as(IfConfigDeclSyntax.self) { return ifConfig.branchValues }
        guard let value = item.as(ExprSyntax.self) ?? item.as(ExpressionStmtSyntax.self)?.expression else {
            return [nil]
        }
        return value.as(FunctionCallExprSyntax.self)?.neverReturns == true ? [] : value.assignedValues
    }
}

extension FunctionCallExprSyntax {
    /// Whether the program ends in it.
    var neverReturns: Bool {
        let name = calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text
        return name == "fatalError" || name == "preconditionFailure"
    }
}
