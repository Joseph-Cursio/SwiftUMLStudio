import Foundation
import SwiftSyntax

/// Walks a parsed Swift source file and extracts candidate state machines.
///
/// Heuristic (M1): an enum used as a state property on a host type (class/struct/actor)
/// where transitions happen via `self.prop = .case` assignments inside `switch self.prop`
/// branches. Enums with associated values on any case are rejected.
private struct StateMachineClassifiedTransitions {
    let transitions: [StateTransition]
    let confidence: DetectionConfidence
    let notes: [String]
}

private struct StateMachineObservedTransition {
    let property: StateMachinePropertyInfo
    let funcName: String
    let propertyName: String
    let rhsCaseName: String
    /// The enum cases the property can be in just before. Empty if they are unknown.
    let sources: [PropertyState]
}

final class StateMachineExtractor: PropertyStatesVisitor {

    private typealias PropertyInfo = StateMachinePropertyInfo
    private typealias ObservedTransition = StateMachineObservedTransition

    // MARK: - Collected data

    private let declarations: StateMachineDeclarations

    /// Records raw transitions observed during the walk.
    private var observedTransitions: [ObservedTransition] = []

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
        guard let funcName = funcStack.last else { return .visitChildren }
        let elements = Array(node.elements)
        guard elements.count >= 3 else { return .visitChildren }

        // An assignment is made after its right side has run, and not if that throws.
        for element in elements { walk(element) }
        for index in 1..<(elements.count - 1) {
            guard elements[index].is(AssignmentExprSyntax.self) else { continue }
            let lhs = elements[index - 1]
            let rhs = elements[index + 1]
            let target = lhs.assignmentTarget
            guard let propertyName = target.ownPropertyName,
                  let property = declarations.property(propertyName, seenFrom: node),
                  !isUnrelatedLocal(target) else { continue }
            let sources = states.sources(of: propertyName)
            // In `phase = .done == last ? .idle : .running`, the case is only part of the value.
            let isWholeValue = index + 2 == elements.count
            let rhsCase = isWholeValue ? enumCase(from: rhs, for: propertyName) : nil
            if let rhsCase {
                observedTransitions.append(ObservedTransition(
                    property: property,
                    funcName: funcName,
                    propertyName: propertyName,
                    rhsCaseName: rhsCase,
                    sources: sources ?? []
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

    // MARK: - Post-processing

    /// Resolve observed data into `StateMachineModel` candidates.
    private func buildCandidates() -> [StateMachineModel] {
        // One for each property, in the order of the source, so that those with the same identifier
        // come out in the same order each time.
        var groups: [[ObservedTransition]] = []
        var groupIndexes: [[String]: Int] = [:]
        for transition in observedTransitions {
            // Types with one name are still one here (#313).
            let enumName = transition.property.stateType.last ?? ""
            let property = [transition.property.hostName, enumName, transition.propertyName]
            if let index = groupIndexes[property] {
                groups[index].append(transition)
            } else {
                groupIndexes[property] = groups.count
                groups.append([transition])
            }
        }
        return groups.compactMap(buildCandidate(from:)).sorted { $0.identifier < $1.identifier }
    }

    private typealias ClassifiedTransitions = StateMachineClassifiedTransitions

    private func buildCandidate(from group: [ObservedTransition]) -> StateMachineModel? {
        guard let last = group.last(where: \.property.isCertain) ?? group.last,
              let cases = declarations.types.states(of: last.property.stateType) else { return nil }
        let propertyInfo = last.property

        let classified = classifyTransitions(
            group: group, propertyInfo: propertyInfo, propertyName: last.propertyName
        )

        return StateMachineModel(
            hostType: propertyInfo.hostName,
            enumType: propertyInfo.stateType.last ?? "",
            states: buildStates(cases: cases, transitions: classified.transitions),
            transitions: classified.transitions,
            confidence: classified.confidence,
            notes: classified.notes
        )
    }

    private func classifyTransitions(
        group: [ObservedTransition],
        propertyInfo: PropertyInfo,
        propertyName: String
    ) -> ClassifiedTransitions {
        let switched: [StateTransition] = group.flatMap { obs in
            obs.sources.map { source in
                StateTransition(
                    from: source.caseName, toState: obs.rhsCaseName,
                    trigger: obs.funcName, guardText: source.guardText
                )
            }
        }
        // The same assignment in both branches of an `if`, or in each clause of an `#if`, is one
        // transition (#135).
        if !switched.isEmpty {
            let confidence: DetectionConfidence = propertyInfo.typeInferred ? .medium : .high
            let notes = propertyInfo.typeInferred
                ? ["Enum type inferred from initializer; no explicit annotation."]
                : []
            return ClassifiedTransitions(transitions: switched.withoutRepeats(), confidence: confidence, notes: notes)
        }
        // No assignment has a source by here.
        let unknown = group.map { obs in
            StateTransition(from: "*", toState: obs.rhsCaseName, trigger: obs.funcName)
        }
        return ClassifiedTransitions(
            transitions: unknown.withoutRepeats(),
            confidence: .low,
            notes: ["No assignment to \(propertyName) has a known source, usually because none is in a switch over it."]
        )
    }

    private static let finalStateNames: Set<String> = [
        "done", "finished", "completed", "terminated", "error"
    ]

    private func buildStates(cases: [String], transitions: [StateTransition]) -> [StateMachineState] {
        // A transition from a state to itself neither reaches it nor leaves it.
        let moves = transitions.filter { $0.from != $0.toState }
        let destinations = Set(moves.map(\.toState))
        let sources = Set(moves.map(\.from))
        return cases.enumerated().map { index, caseName in
            let isFinal = Self.finalStateNames.contains(caseName.lowercased())
                && !sources.contains(caseName)
                && destinations.contains(caseName)
            return StateMachineState(name: caseName, isInitial: index == 0, isFinal: isFinal)
        }
    }

    // MARK: - Static factory

    /// Parse `source`, read from `file` when there is one, and extract all candidate state machines.
    static func extract(from source: String, file: URL? = nil) -> [StateMachineModel] {
        ParsingStack.run {
            let sourceFile = ParsingStack.parse(source, file: file)
            let extractor = StateMachineExtractor(declarations: StateMachineDeclarations(in: sourceFile))
            extractor.walk(sourceFile)
            return extractor.buildCandidates()
        }
    }
}
