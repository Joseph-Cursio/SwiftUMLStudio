import SwiftSyntax

/// Walks a function in the order it runs, and keeps `states`: which enum cases each property can be
/// in at the node being visited.
///
/// A switch over a property says which case it is in, and an assignment, which the subclass sets,
/// says so for the code after it (#323). Paths that part are walked one by one from the same states,
/// and joined where they meet: the branches of an `if`, the cases of a `switch`, a `do` and its
/// `catch`es, the clauses of an `#if`, a loop's body run once or again. `return` and its like end a
/// path.
///
/// A property is followed only inside a switch over it, so its state after the outermost one isn't
/// known, whatever the cases assign.
///
/// A closure or local function is walked with the states of the place it is written, and leaves them
/// as they were: when it runs isn't known. A `defer` is walked in the same way.
class PropertyStatesVisitor: SyntaxVisitor {
    private var body = PropertyPaths()
    private var outerBodies: [PropertyPaths] = []
    /// Whether a loop's body is being walked again. One inside it is then walked once, or the walk
    /// would double with each loop around.
    private var isRepeatingLoop = false

    let localDeclarations = LocalDeclarations()

    /// The states at the node being visited.
    var states: PropertyStates {
        get { body.states }
        set { body.states = newValue }
    }

    /// How many switches are around the node being visited, in its function.
    var switchCount: Int { body.switches.count }

    /// `states`, as they are once out of all but the first `count` switches around.
    func statesLeavingSwitches(downTo count: Int) -> PropertyStates {
        body.leavingSwitches(downTo: count, with: states)
    }

    /// The enum case that `expr` names, as a value of `property`. Nil if it can't be read.
    func enumCase(from _: ExprSyntax, for _: String) -> String? { nil }

    /// Whether `subject`, which a switch is over, has nothing to do with the property with its name.
    func isUnrelated(_ subject: ExprSyntax) -> Bool { localDeclarations.isValueParameter(subject) }

    // MARK: - Bodies

    private func enterBody() -> SyntaxVisitorContinueKind {
        outerBodies.append(body)
        body = PropertyPaths(states: states)
        states.isReachable = true
        return .visitChildren
    }

    private func leaveBody() {
        if let outer = outerBodies.popLast() { body = outer }
    }

    override func visit(_: FunctionDeclSyntax) -> SyntaxVisitorContinueKind { enterBody() }
    override func visitPost(_: FunctionDeclSyntax) { leaveBody() }
    override func visit(_: InitializerDeclSyntax) -> SyntaxVisitorContinueKind { enterBody() }
    override func visitPost(_: InitializerDeclSyntax) { leaveBody() }
    override func visit(_: DeinitializerDeclSyntax) -> SyntaxVisitorContinueKind { enterBody() }
    override func visitPost(_: DeinitializerDeclSyntax) { leaveBody() }
    override func visit(_: AccessorBlockSyntax) -> SyntaxVisitorContinueKind { enterBody() }
    override func visitPost(_: AccessorBlockSyntax) { leaveBody() }
    override func visit(_: AccessorDeclSyntax) -> SyntaxVisitorContinueKind { enterBody() }
    override func visitPost(_: AccessorDeclSyntax) { leaveBody() }
    override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind { enterBody() }
    override func visitPost(_: ClosureExprSyntax) { leaveBody() }
    override func visit(_: DeferStmtSyntax) -> SyntaxVisitorContinueKind { enterBody() }
    override func visitPost(_: DeferStmtSyntax) { leaveBody() }

    // MARK: - Branches

    override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
        walk(node.conditions)
        let atStart = states
        walk(node.body)
        let afterBody = states
        states = atStart
        if let elseBody = node.elseBody { walk(elseBody) }
        join([afterBody, states], from: atStart)
        return .skipChildren
    }

    override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
        walk(node.conditions)
        let atStart = states
        walk(node.body)
        states = atStart
        return .skipChildren
    }

    override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
        let hasElse = node.clauses.contains { $0.poundKeyword.tokenKind == .poundElse }
        if node.parent?.is(SwitchCaseListSyntax.self) == true, let atStart = body.switches.last?.fallingThrough {
            let index = body.switches.count - 1
            // Whole `case`s: no build has two clauses, so what falls through to the `#if` falls to the
            // first `case` of each, and what falls out of any falls to the `case` after `#endif`.
            var fallingOut = hasElse ? .unreachable : atStart
            for clause in node.clauses {
                body.switches[index].fallingThrough = atStart
                walk(clause)
                fallingOut.merge(body.switches[index].fallingThrough)
            }
            body.switches[index].fallingThrough = fallingOut
            return .skipChildren
        }
        let atStart = states
        var ends = hasElse ? [] : [atStart]
        for clause in node.clauses {
            states = atStart
            walk(clause)
            ends.append(states)
        }
        join(ends, from: atStart)
        return .skipChildren
    }

    override func visit(_ node: DoStmtSyntax) -> SyntaxVisitorContinueKind {
        guard !node.catchClauses.isEmpty else { return .visitChildren }
        let atStart = states
        body.catching.append(PropertyPaths.Catching(switchCount: body.switches.count))
        walk(node.body)
        var ends = [states]
        let thrown = body.catching.popLast()?.thrown ?? .unreachable
        if !node.catchClauses.contains(where: \.catchesEverything) { body.recordThrow(thrown) }
        // With nothing seen to throw, an error can still only come from inside the `do`.
        let atThrow = thrown.isReachable ? thrown : atStart
        for clause in node.catchClauses {
            states = atThrow
            walk(clause)
            ends.append(states)
        }
        join(ends, from: atStart)
        return .skipChildren
    }

    /// Goes on from where `ends` meet. If none gets there, the code after is dead, and is read as if
    /// it came straight after `atStart`.
    private func join(_ ends: [PropertyStates], from atStart: PropertyStates) {
        var joined = PropertyStates.unreachable
        for end in ends { joined.merge(end) }
        if !joined.isReachable {
            joined = atStart
            joined.isReachable = false
        }
        states = joined
    }

    // MARK: - Switches

    override func visit(_ node: SwitchExprSyntax) -> SyntaxVisitorContinueKind {
        walk(node.subject)
        let atStart = states
        let property = isUnrelated(node.subject) ? nil : node.subject.ownPropertyName
        body.exits.append(PropertyPaths.Exit(switchCount: body.switches.count))
        body.switches.append(PropertyPaths.Switch(property: property, atStart: atStart))
        walk(node.cases)
        let atEnd = body.switches.popLast()?.atEnd ?? .unreachable
        let atBreak = body.exits.popLast()?.atBreak ?? .unreachable
        join([atEnd, atBreak], from: atStart)
        if let property { body.settle(property, after: atStart) }
        return .skipChildren
    }

    override func visit(_ node: SwitchCaseSyntax) -> SyntaxVisitorContinueKind {
        guard let current = body.switches.last else { return .visitChildren }
        let index = body.switches.count - 1
        states = current.atStart
        states.merge(current.fallingThrough)
        if let property = current.property {
            let matched = node.matchedStates { enumCase(from: $0, for: property) }
            let fallen = current.fallingThrough[property] ?? []
            if matched.isEmpty {
                // `default:`, or a pattern that can't be read, is what is left of the cases known
                // before the switch. With none known, it stands for others as well as one that falls
                // through to it.
                states[property] = current.atStart[property].map { known in
                    let left = known.filter { !current.matched.contains($0.caseName) }
                    return fallen + (left.contains { !$0.isUnexpected } ? left : [.anyOther])
                }
            } else {
                states[property] = fallen + matched.map {
                    PropertyState(caseName: $0.caseName, guardText: $0.guardText, switchIndex: index)
                }
            }
            // A `case` in an `#if` isn't in every build.
            if node.parent?.parent?.is(SwitchExprSyntax.self) == true {
                body.switches[index].matched.formUnion(matched.filter { $0.guardText == nil }.map(\.caseName))
            }
        }
        body.switches[index].fallingThrough = .unreachable
        walk(node.label)
        walk(node.statements)
        let atEnd = body.leavingSwitches(downTo: index, with: states)
        body.switches[index].atEnd.merge(atEnd)
        return .skipChildren
    }

    override func visit(_: FallThroughStmtSyntax) -> SyntaxVisitorContinueKind {
        if let index = body.switches.indices.last {
            let falling = states
            body.switches[index].fallingThrough.merge(falling)
        }
        states.isReachable = false
        return .skipChildren
    }

    // MARK: - Loops

    override func visit(_ node: WhileStmtSyntax) -> SyntaxVisitorContinueKind {
        let isEndless = node.conditions.trimmedDescription == "true"
        walkLoop(canSkipBody: !isEndless, canEnd: !isEndless) {
            walk(node.conditions)
            walk(node.body)
        }
        return .skipChildren
    }

    override func visit(_ node: RepeatStmtSyntax) -> SyntaxVisitorContinueKind {
        walkLoop(canSkipBody: false, canEnd: node.condition.trimmedDescription != "true") {
            walk(node.body)
            walk(node.condition)
        }
        return .skipChildren
    }

    override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
        walk(node.sequence)
        walkLoop(canSkipBody: true, canEnd: true) {
            if node.tryKeyword != nil { body.recordThrow(states) }
            if let whereClause = node.whereClause { walk(whereClause) }
            walk(node.body)
        }
        return .skipChildren
    }

    /// Walks a loop's body, then once more if it can start in other states the second time.
    private func walkLoop(canSkipBody: Bool, canEnd: Bool, walkBody: () -> Void) {
        let atStart = states
        body.exits.append(PropertyPaths.Exit(label: body.loopLabel, isLoop: true, switchCount: body.switches.count))
        body.loopLabel = nil
        walkBody()
        states.merge(body.exits.last?.atContinue ?? .unreachable)
        let afterOnce = states
        var again = atStart
        again.merge(states)
        if !isRepeatingLoop, again != atStart {
            isRepeatingLoop = true
            states = again
            walkBody()
            states.merge(body.exits.last?.atContinue ?? .unreachable)
            // A loop inside is walked only once this time, so it may have gone less far.
            states.merge(afterOnce)
            isRepeatingLoop = false
        }
        let atBreak = body.exits.popLast()?.atBreak ?? .unreachable
        join([canSkipBody ? atStart : .unreachable, canEnd ? states : .unreachable, atBreak], from: atStart)
    }

    // MARK: - Ends of a path

    override func visitPost(_: ReturnStmtSyntax) { states.isReachable = false }

    override func visitPost(_: ThrowStmtSyntax) {
        body.recordThrow(states)
        states.isReachable = false
    }

    override func visitPost(_ node: FunctionCallExprSyntax) {
        // A statement, so not an argument that may never be evaluated.
        if node.parent?.is(CodeBlockItemSyntax.self) == true, node.neverReturns { states.isReachable = false }
    }

    override func visit(_ node: TryExprSyntax) -> SyntaxVisitorContinueKind {
        // `try?` and `try!` throw nothing.
        if node.questionOrExclamationMark == nil { body.recordThrow(states) }
        return .visitChildren
    }

    override func visit(_ node: BreakStmtSyntax) -> SyntaxVisitorContinueKind {
        body.recordBreak(to: node.label?.text)
        return .skipChildren
    }

    override func visit(_ node: ContinueStmtSyntax) -> SyntaxVisitorContinueKind {
        body.recordContinue(to: node.label?.text)
        return .skipChildren
    }

    override func visit(_ node: LabeledStmtSyntax) -> SyntaxVisitorContinueKind {
        let statement = node.statement
        if statement.is(WhileStmtSyntax.self) || statement.is(RepeatStmtSyntax.self)
            || statement.is(ForStmtSyntax.self) {
            body.loopLabel = node.label.text
            return .visitChildren
        }
        let atStart = states
        body.exits.append(PropertyPaths.Exit(
            label: node.label.text, takesPlainBreak: false, switchCount: body.switches.count
        ))
        walk(statement)
        join([states, body.exits.popLast()?.atBreak ?? .unreachable], from: atStart)
        return .skipChildren
    }
}
