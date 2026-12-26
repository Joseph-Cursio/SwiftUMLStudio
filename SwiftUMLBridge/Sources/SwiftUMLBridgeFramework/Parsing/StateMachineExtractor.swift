import Foundation
import SwiftSyntax

/// A property that a function of a type assigns, but that the function's file doesn't tell all of.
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
/// `self.prop = .case` assignments in its functions. Each is a transition from the state that a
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

    private var funcStack: [String] = []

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
              let member = sequence(first: Syntax(reference), next: \.parent)
                  .first(where: { $0.is(MemberBlockItemSyntax.self) }) else { return false }
        let locals = localVariables[member.id]
            ?? LocalVariables(in: member, redeclaredPrints: declarations.redeclaredPrints)
        localVariables[member.id] = locals
        return locals.isUnrelated(reference)
    }

    // MARK: - Function declarations

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        funcStack.append(node.name.canonicalName)
        return super.visit(node)
    }
    override func visitPost(_ node: FunctionDeclSyntax) {
        funcStack.removeLast()
        super.visitPost(node)
    }

    // MARK: - Assignment detection

    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        guard let host = declarations.types.path(around: node), let funcName = funcStack.last else {
            return .visitChildren
        }
        let elements = Array(node.elements)
        guard elements.count >= 3 else { return .visitChildren }

        // An assignment is made after its right side has run, and not if that throws.
        for element in elements { walk(element) }
        for index in 1..<(elements.count - 1) {
            guard elements[index].is(AssignmentExprSyntax.self) else { continue }
            let lhs = elements[index - 1]
            let rhs = elements[index + 1]
            let target = lhs.assignmentTarget
            guard let propertyName = target.ownPropertyName else { continue }
            guard let property = declarations.property(propertyName, seenFrom: node) else {
                leaveOpen(propertyName, in: host, assigned: elements[(index + 1)...], as: nil)
                continue
            }
            guard !isUnrelatedLocal(target) else { continue }
            leaveOpen(propertyName, in: host, assigned: elements[(index + 1)...], as: property)
            let sources = states.sources(of: propertyName)
            // In `phase = .done == last ? .idle : .running`, the case is only part of the value.
            let isWholeValue = index + 2 == elements.count
            let rhsCase = isWholeValue ? enumCase(from: rhs, for: propertyName) : nil
            if let rhsCase {
                observedTransitions.append(ObservedTransition(
                    host: host,
                    property: property,
                    identifier: rhs.id,
                    assignment: StateMachineAssignments.Assignment(
                        toState: rhsCase, trigger: funcName, sources: sources ?? []
                    )
                ))
            }
            // Only a switch over the property makes its state known. Without one, or in `default:`,
            // the assignments after this one stay without a source, as this one is.
            if sources != nil {
                states[propertyName] = [rhsCase.map { PropertyState(caseName: $0) } ?? .unreadable]
            }
        }
        return .skipChildren
    }

    /// Remembers a property if its enum isn't certain, another file may tell it and `value` looks like a case.
    /// `known` is what this file tells of it.
    private func leaveOpen(
        _ property: String,
        in host: DeclaredTypes.Path,
        assigned value: ArraySlice<ExprSyntax>,
        as known: StateMachinePropertyInfo?
    ) {
        guard known?.isCertain != true, value.count == 1, value.first?.is(MemberAccessExprSyntax.self) == true,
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
