import SwiftSyntax

/// An enum case that a property can be in at some point of a function.
struct PropertyState: Hashable {
    let caseName: String
    /// The `where` clause of the switch case that says so, if it has one.
    var guardText: String?
    /// Which of the switches around, counted from the outermost, says so. Nil if an assignment does.
    var switchIndex: Int?
    /// Whether the code before says the property can't be in this case, though a switch then has it.
    /// Other code may have put it there during an `await`, or the switch's case may never run.
    var isUnexpected = false

    /// Any case but those known, all of which a switch has ruled out.
    static let anyOther = Self(caseName: "", isUnexpected: true)

    /// Whatever case a value that can't be read is, such as that of `next()`.
    static let unreadable = Self(caseName: "")
}

/// Which enum cases each property can be in at one point of a function, as far as the code before
/// that point says.
struct PropertyStates: Hashable {
    /// No path reaches this point. Merging it into another changes nothing.
    static let unreachable = Self(isReachable: false)

    private var cases: [String: [PropertyState]] = [:]
    /// False after a `return`, `throw`, `break`, `continue` or `fallthrough`, up to where another
    /// path joins.
    var isReachable = true

    init(isReachable: Bool = true) {
        self.isReachable = isReachable
    }

    /// The cases `property` can be in, in the order the paths to here are written. Nil if it isn't
    /// followed, as no switch over it is around.
    subscript(property: String) -> [PropertyState]? {
        get { cases[property] }
        set {
            var seen: Set<PropertyState> = []
            cases[property] = newValue?.filter { seen.insert($0).inserted }
        }
    }

    /// The cases an assignment to `property` here starts from: unexpected ones only if there is no
    /// other. Nil if it isn't followed.
    func sources(of property: String) -> [PropertyState]? {
        guard let states = cases[property] else { return nil }
        let expected = states.filter { !$0.isUnexpected }
        return (expected.isEmpty ? states : expected).filter { $0 != .anyOther && $0 != .unreadable }
    }

    /// Joins the path that ends in `other` to this one: a property can be in the cases of either.
    mutating func merge(_ other: Self) {
        guard other.isReachable else { return }
        guard isReachable else {
            self = other
            return
        }
        for (property, others) in other.cases {
            self[property] = (cases[property] ?? []) + others
        }
    }
}

extension ExprSyntax {
    /// The name in `self.prop`, `self?.prop` or `prop`. A bare one may be a local variable's: see `LocalVariables`.
    var ownPropertyName: String? {
        // Told from the token, so `` `self` `` is `self` as well, though `canonicalName` keeps its
        // backticks.
        if let memberAccess = self.as(MemberAccessExprSyntax.self),
           memberAccess.base?.unwrapped.as(DeclReferenceExprSyntax.self)?.baseName.expressionName == "self" {
            return memberAccess.declName.baseName.memberReferenceName
        }
        return self.as(DeclReferenceExprSyntax.self)?.baseName.canonicalName
    }

    /// `self` for `self?` and `self!`, and `.idle` for `.idle?`.
    var unwrapped: ExprSyntax {
        self.as(OptionalChainingExprSyntax.self)?.expression ?? self.as(ForceUnwrapExprSyntax.self)?.expression ?? self
    }

    /// What is assigned to, if this is on the left of an assignment, which may be written
    /// `try prop = …`.
    var assignmentTarget: ExprSyntax {
        if let tryExpr = self.as(TryExprSyntax.self) { return tryExpr.expression.assignmentTarget }
        if let awaitExpr = self.as(AwaitExprSyntax.self) { return awaitExpr.expression.assignmentTarget }
        return self
    }
}

extension SwitchCaseSyntax {
    /// The enum cases that a `case .foo, .bar where …:` matches, each with its own `where` clause:
    /// in Swift the clause belongs to the one pattern before it (#317).
    /// `enumCase` reads the case that a pattern names.
    func matchedStates(readBy enumCase: (ExprSyntax) -> String?) -> [PropertyState] {
        guard case .case(let label) = label else { return [] }
        return label.caseItems.compactMap { item in
            guard let pattern = item.pattern.as(ExpressionPatternSyntax.self),
                  let caseName = enumCase(pattern.expression.unwrapped) else { return nil }
            return PropertyState(
                caseName: caseName, guardText: item.whereClause?.condition.singleLineDescription
            )
        }
    }
}

extension CatchClauseSyntax {
    /// Whether no error gets past this: a plain `catch`, or `catch let error`, with no `where`.
    var catchesEverything: Bool {
        catchItems.isEmpty || catchItems.contains { item in
            let binding = item.pattern?.as(ValueBindingPatternSyntax.self)
            return item.whereClause == nil && binding?.pattern.is(IdentifierPatternSyntax.self) == true
        }
    }
}
