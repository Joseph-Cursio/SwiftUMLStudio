import Foundation
import SwiftSyntax

/// A property that code of a type assigns, but that the code's file doesn't tell all of.
struct StateMachineOpenProperty: Equatable {
    /// The type that has it, as the file writes it.
    let host: DeclaredTypes.Path
    let name: String
    /// Whether its enum is certain, and only what stores its value isn't told.
    var isCertain = false
    /// Whether the file has an enum that may be its own, going by the name.
    var isGuessed = false
}

private struct ObservedTransition {
    let host: DeclaredTypes.Path
    let property: StateMachinePropertyInfo
    /// One in a loop can be observed twice, with other sources the second time.
    let identifier: SyntaxIdentifier
    let assignment: StateMachineAssignments.Assignment
}

/// Walks a parsed Swift source file and extracts candidate state machines.
///
/// Heuristic (M1): an enum used as a state property on a host type (class/struct/actor), with
/// `self.prop = .case` assignments in its members. Each is a transition from the state that a
/// `switch self.prop` shows the property is in just before: the branch's case, or the one assigned
/// since. What becomes of one with no such state is up to `StateMachineAssignments`. Enums with
/// associated values on any case are rejected.
final class StateMachineExtractor: PropertyStatesVisitor {

    // MARK: - Collected data

    private let declarations: StateMachineDeclarations

    /// Records raw transitions observed during the walk.
    private var observedTransitions: [ObservedTransition] = []

    /// The properties that are given what looks like a case, and that another file may tell more of (#320).
    private var openProperties: [StateMachineOpenProperty] = []

    // MARK: - Walk state

    /// The members and functions around the node being visited.
    private var triggers: [StateMachineAssignments.Trigger] = []

    /// The states at each value of the assignments being walked. In `phase = switch phase { … }`, each
    /// value has the state of its `case`.
    private var statesAtValues: [SyntaxIdentifier: PropertyStates] = [:]
    /// The same, as the code after the assignment finds them if the value leaves the property as it is.
    private var statesAfterValues: [SyntaxIdentifier: PropertyStates] = [:]
    /// The values of the assignments being walked, with the number of switches around the assignment.
    private var assignedValues: [SyntaxIdentifier: Int] = [:]

    /// The local variables of each member that assigns to a bare name.
    private var localVariables: [SyntaxIdentifier: LocalVariables] = [:]

    init(declarations: StateMachineDeclarations) {
        self.declarations = declarations
        super.init(viewMode: .sourceAccurate)
    }

    override func enumCase(from expr: ExprSyntax, for property: String) -> String? {
        declarations.enumCase(from: expr, for: property)
    }

    /// Whether `target` is a local variable that has nothing to do with the property with its name.
    private func isUnrelatedLocal(_ target: ExprSyntax) -> Bool {
        guard let reference = target.as(DeclReferenceExprSyntax.self),
              let locals = localVariables(around: reference) else { return false }
        return locals.isOnlyLocal(reference, by: localDeclarations) || locals.isUnrelated(reference)
    }

    private func localVariables(around reference: DeclReferenceExprSyntax) -> LocalVariables? {
        guard let member = sequence(first: Syntax(reference), next: \.parent)
            .first(where: { $0.is(MemberBlockItemSyntax.self) }) else { return nil }
        let locals = localVariables[member.id]
            ?? LocalVariables(in: member, redeclaredPrints: declarations.redeclaredPrints)
        localVariables[member.id] = locals
        return locals
    }

    /// In `let phase = item.phase; switch phase { … }`, the switch says nothing of the property.
    override func isUnrelated(_ subject: ExprSyntax) -> Bool {
        if super.isUnrelated(subject) { return true }
        guard let reference = subject.as(DeclReferenceExprSyntax.self),
              let locals = localVariables(around: reference),
              locals.isOnlyLocal(reference, by: localDeclarations) else { return false }
        return localDeclarations.declaration(of: reference)?.isCopyOfProperty != true
    }

    /// Whether `value` is `property`, as it is after `target =`. In `self.phase = phase`, the value can be a
    /// parameter or a variable instead.
    private func isProperty(_ value: ExprSyntax, _ property: String, assignedTo target: ExprSyntax) -> Bool {
        guard value.ownPropertyName == property else { return false }
        return value.as(DeclReferenceExprSyntax.self).flatMap(localDeclarations.declaration)
            == target.as(DeclReferenceExprSyntax.self).flatMap(localDeclarations.declaration)
    }

    // MARK: - Members

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        triggers.append(StateMachineAssignments.Trigger(name: node.name.canonicalName, isCalled: true))
        return super.visit(node)
    }
    override func visitPost(_ node: FunctionDeclSyntax) {
        triggers.removeLast()
        super.visitPost(node)
    }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        triggers.append(StateMachineAssignments.Trigger(name: "init", isCalled: true))
        return super.visit(node)
    }
    override func visitPost(_ node: InitializerDeclSyntax) {
        triggers.removeLast()
        super.visitPost(node)
    }

    override func visit(_ node: DeinitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        triggers.append(StateMachineAssignments.Trigger(name: "deinit", isCalled: false))
        return super.visit(node)
    }
    override func visitPost(_ node: DeinitializerDeclSyntax) {
        triggers.removeLast()
        super.visitPost(node)
    }

    override func visit(_: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
        triggers.append(StateMachineAssignments.Trigger(name: "subscript", isCalled: false))
        return .visitChildren
    }
    override func visitPost(_: SubscriptDeclSyntax) { triggers.removeLast() }

    /// The code of a property: its accessors and observers, and the closures in its value.
    override func visit(_ node: PatternBindingSyntax) -> SyntaxVisitorContinueKind {
        if node.isOfMember {
            let name = node.pattern.as(IdentifierPatternSyntax.self)?.identifier.canonicalName
            let trigger = name ?? node.pattern.singleLineDescription
            triggers.append(StateMachineAssignments.Trigger(name: trigger, isCalled: false))
        }
        return .visitChildren
    }
    override func visitPost(_ node: PatternBindingSyntax) {
        if node.isOfMember { triggers.removeLast() }
    }

    // MARK: - Assignment detection

    private func rememberStates(at value: SyntaxIdentifier) {
        guard let count = assignedValues[value] else { return }
        statesAtValues[value] = states
        statesAfterValues[value] = statesLeavingSwitches(downTo: count)
    }

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        rememberStates(at: node.id)
        return .visitChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        rememberStates(at: node.id)
        return .visitChildren
    }

    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        guard let host = declarations.types.path(around: node), let trigger = triggers.last else {
            return .visitChildren
        }
        let elements = Array(node.elements)
        guard elements.count >= 3 else { return .visitChildren }

        let assignments = elements.indices.filter { elements[$0].is(AssignmentExprSyntax.self) }
            .filter { $0 > 0 && $0 + 1 < elements.count }
            .map { (target: elements[$0 - 1].assignmentTarget, values: elements[($0 + 1)...].assignedValues) }
        for value in assignments.flatMap(\.values).compactMap(\.self) { assignedValues[value.id] = switchCount }

        // An assignment is made after its right side has run, and not if that throws.
        for element in elements { walk(element) }
        for (target, values) in assignments {
            guard let propertyName = target.ownPropertyName else { continue }
            let property = declarations.property(propertyName, seenFrom: node)
            if property != nil, isUnrelatedLocal(target) { continue }
            let isFirstState = node.isDirectlyInInitializer
            if !isFirstState { leaveOpen(propertyName, in: host, assigned: values, as: property) }
            if let property {
                assign(values, to: property, as: target, in: host, by: isFirstState ? nil : trigger)
            }
        }
        return .skipChildren
    }

    /// Records a transition for each of `values` that is a case, unless there is no `trigger`.
    private func assign(
        _ values: [ExprSyntax?],
        to property: StateMachinePropertyInfo,
        as target: ExprSyntax,
        in host: DeclaredTypes.Path,
        by trigger: StateMachineAssignments.Trigger?
    ) {
        var assigned: [PropertyState] = []
        for value in values {
            let before = value.flatMap { statesAtValues[$0.id] } ?? states
            if let value, isProperty(value, property.name, assignedTo: target) {
                // `phase = isReady ? .running : phase` can leave it as it is.
                assigned += (statesAfterValues[value.id] ?? states)[property.name] ?? []
                continue
            }
            guard let value, let name = enumCase(from: value, for: property.name) else {
                assigned.append(.unreadable)
                continue
            }
            assigned.append(PropertyState(caseName: name))
            guard let trigger else { continue }
            observedTransitions.append(ObservedTransition(
                host: host,
                property: property,
                identifier: value.id,
                assignment: StateMachineAssignments.Assignment(
                    toState: name, trigger: trigger, sources: before.sources(of: property.name) ?? []
                )
            ))
        }
        // Only a switch over the property makes its state known. Without one, or in `default:`,
        // the assignments after this one stay without a source, as this one is.
        if states[property.name] != nil { states[property.name] = assigned }
    }

    /// Remembers a property if its enum isn't certain, another file may tell it and one of `values` looks like a case.
    /// `known` is what this file tells of it.
    private func leaveOpen(
        _ property: String,
        in host: DeclaredTypes.Path,
        assigned values: [ExprSyntax?],
        as known: StateMachinePropertyInfo?
    ) {
        guard known?.isCertain != true, values.contains(where: { $0?.is(MemberAccessExprSyntax.self) == true }),
              declarations.isOpen(property, in: host) else { return }
        let open = StateMachineOpenProperty(host: host, name: property, isGuessed: known != nil)
        if !openProperties.contains(open) { openProperties.append(open) }
    }

    // MARK: - Post-processing

    /// The assignments to each property, in the order of the source.
    private func assignmentsByProperty() -> [StateMachineAssignments] {
        var properties: [[String]] = []
        var observed: [[String]: [ObservedTransition]] = [:]
        for transition in observedTransitions {
            // An initializer's variable with the property's name can have another enum.
            let property = transition.host + [transition.property.name, transition.property.stateType.last ?? ""]
            if observed[property] == nil { properties.append(property) }
            observed[property, default: []].append(transition)
        }
        return properties.compactMap { property in
            guard let group = observed[property],
                  let last = group.last(where: \.property.isCertain) ?? group.last,
                  let cases = declarations.types.states(of: last.property.stateType) else { return nil }
            return StateMachineAssignments(
                host: last.host,
                property: last.property,
                cases: cases,
                initialCases: declarations.initialCases(of: last.property, in: last.host),
                accessedNames: declarations.accessedNames(of: last.property.name, in: last.host),
                assignments: Self.assignments(of: group)
            )
        }
    }

    /// The assignments of `observed`, without those that have a source where they are observed again.
    private static func assignments(of observed: [ObservedTransition]) -> [StateMachineAssignments.Assignment] {
        let withSource = Set(observed.filter { !$0.assignment.sources.isEmpty }.map(\.identifier))
        return observed.filter { !$0.assignment.sources.isEmpty || !withSource.contains($0.identifier) }
            .map(\.assignment)
    }

    // MARK: - Static factory

    /// The state machines of a project that has only `source`.
    static func extract(from source: String) -> [StateMachineModel] {
        StateMachineCandidate.models(of: candidates(in: source))
    }

    /// Parse `source` and extract all candidate state machines, as if there were no other file.
    static func candidates(in source: String) -> [StateMachineCandidate] {
        ParsingStack.run {
            let sourceFile = ParsingStack.parse(source)
            return StateMachineAssignments.candidates(of: assignments(in: sourceFile).found.map { ("", $0) })
        }
    }

    /// The assignments in `file` to each property that can hold a state, and the properties that other files
    /// may tell more of. `outlines` are of what it uses from those, and `enums` are those of its properties.
    /// Call it inside `ParsingStack.run`.
    static func assignments(
        in file: SourceFileSyntax,
        with outlines: [SourceFileSyntax] = [],
        enums: [DeclaredTypes.Path: DeclaredTypes.Path] = [:]
    ) -> (found: [StateMachineAssignments], open: [StateMachineOpenProperty]) {
        let extractor = StateMachineExtractor(
            declarations: StateMachineDeclarations(in: file, with: outlines, enums: enums)
        )
        extractor.walk(file)
        let found = extractor.assignmentsByProperty()
        let withoutStore = found.filter { known in
            known.property.isCertain && extractor.declarations.lacksStore(of: known.property.name, in: known.host)
        }
        let certain = withoutStore.map {
            StateMachineOpenProperty(host: $0.host, name: $0.property.name, isCertain: true)
        }
        return (found, extractor.openProperties + certain)
    }
}

private extension PatternBindingSyntax {
    /// Whether it declares a member of a type, and not a variable.
    var isOfMember: Bool { parent?.parent?.parent?.is(MemberBlockItemSyntax.self) == true }
}
