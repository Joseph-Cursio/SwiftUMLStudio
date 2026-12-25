import Foundation
import SwiftSyntax

private struct StateMachineClassifiedTransitions {
    let transitions: [StateTransition]
    /// Those left out, as their source is unknown and that of others isn't.
    var omitted: [StateTransition] = []
    let confidence: DetectionConfidence
    let notes: [String]
}

private struct StateMachineObservedTransition {
    /// The assignment. One in a loop can be observed twice, with other sources the second time.
    let assignment: SyntaxIdentifier
    let host: DeclaredTypes.Path
    let property: StateMachinePropertyInfo
    let funcName: String
    let propertyName: String
    let rhsCaseName: String
    /// The enum cases the property can be in just before. Empty if they are unknown.
    let sources: [PropertyState]
}

/// Walks a parsed Swift source file and extracts candidate state machines.
///
/// Heuristic (M1): an enum used as a state property on a host type (class/struct/actor), with
/// `self.prop = .case` assignments in its functions. Each is a transition from the state that a
/// `switch self.prop` shows the property is in just before: the branch's case, or the one assigned
/// since. One with no such state is left out, and a note says so. If none has one, all are from an
/// unknown state and the candidate has low confidence. Enums with associated values on any case are
/// rejected.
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
            guard let propertyName = target.ownPropertyName,
                  let property = declarations.property(propertyName, seenFrom: node),
                  !isUnrelatedLocal(target) else { continue }
            let sources = states.sources(of: propertyName)
            // In `phase = .done == last ? .idle : .running`, the case is only part of the value.
            let isWholeValue = index + 2 == elements.count
            let rhsCase = isWholeValue ? enumCase(from: rhs, for: propertyName) : nil
            if let rhsCase {
                observedTransitions.append(ObservedTransition(
                    assignment: rhs.id,
                    host: host,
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

    /// Resolve observed data into one candidate for each property, in the order of the source.
    private func buildCandidates() -> [StateMachineCandidate] {
        var properties: [[String]] = []
        var transitions: [[String]: [ObservedTransition]] = [:]
        for transition in observedTransitions {
            // An initializer's variable with the property's name can have another enum.
            let property = transition.host + [transition.propertyName, transition.property.stateType.last ?? ""]
            if transitions[property] == nil { properties.append(property) }
            transitions[property, default: []].append(transition)
        }
        return properties.compactMap { transitions[$0].flatMap(buildCandidate(from:)) }
    }

    private typealias ClassifiedTransitions = StateMachineClassifiedTransitions

    private func buildCandidate(from group: [ObservedTransition]) -> StateMachineCandidate? {
        guard let last = group.last(where: \.property.isCertain) ?? group.last,
              let cases = declarations.types.states(of: last.property.stateType) else { return nil }
        let propertyInfo = last.property

        let classified = classifyTransitions(
            group: group, propertyInfo: propertyInfo, propertyName: last.propertyName
        )

        return StateMachineCandidate(
            hostName: propertyInfo.hostName,
            // Without the bodies around the type, which have no name.
            hostFullName: last.host.filter { !$0.hasPrefix("{") }.joined(separator: "."),
            enumName: propertyInfo.stateType.last ?? "",
            enumPath: propertyInfo.isCertain ? propertyInfo.stateType : nil,
            propertyName: last.propertyName,
            accessedNames: declarations.accessedNames(of: last.propertyName, in: last.host),
            cases: cases,
            initialCases: declarations.initialCases(of: propertyInfo, in: last.host),
            transitions: classified.transitions,
            omittedTransitions: classified.omitted,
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
        let withSource = Set(group.filter { !$0.sources.isEmpty }.map(\.assignment))
        let withoutSource = group.filter { !withSource.contains($0.assignment) }
        let unknown = withoutSource.map { obs in
            StateTransition(from: "*", toState: obs.rhsCaseName, trigger: obs.funcName)
        }
        if !switched.isEmpty {
            let confidence: DetectionConfidence = propertyInfo.typeInferred ? .medium : .high
            let notes = propertyInfo.typeInferred
                ? ["Enum type inferred from initializer; no explicit annotation."]
                : []
            return ClassifiedTransitions(
                transitions: switched.withoutRepeats(),
                omitted: unknown.withoutRepeats(),
                confidence: confidence,
                notes: notes
            )
        }
        return ClassifiedTransitions(
            transitions: unknown.withoutRepeats(),
            confidence: .low,
            notes: ["No assignment to \(propertyName) has a known source, usually because none is in a switch over it."]
        )
    }

    // MARK: - Static factory

    /// The state machines of a project that has only `source`.
    static func extract(from source: String) -> [StateMachineModel] {
        StateMachineCandidate.models(of: candidates(in: source))
    }

    /// Parse `source`, read from `file` when there is one, and extract all candidate state machines.
    static func candidates(in source: String, file: URL? = nil) -> [StateMachineCandidate] {
        ParsingStack.run {
            let sourceFile = ParsingStack.parse(source, file: file)
            let extractor = StateMachineExtractor(declarations: StateMachineDeclarations(in: sourceFile))
            extractor.walk(sourceFile)
            return extractor.buildCandidates()
        }
    }
}
