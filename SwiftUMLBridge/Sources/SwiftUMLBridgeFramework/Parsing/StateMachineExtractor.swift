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

private struct StateMachinePropertyInfo {
    let typeName: String
    /// True when the type came from the initializer fallback rather than an explicit annotation.
    let typeInferred: Bool
}

private struct StateMachineSwitchFrame {
    let subjectPropertyName: String?
    var currentCaseName: String?
    var currentGuardText: String?
}

private struct StateMachineObservedTransition {
    let typeName: String
    let funcName: String
    let propertyName: String
    let rhsCaseName: String
    /// The case of the switch over the property that the assignment is in, or nil if it is in none.
    let switchCaseName: String?
    let switchGuardText: String?
}

final class StateMachineExtractor: TypeStackVisitor {

    private typealias PropertyInfo = StateMachinePropertyInfo
    private typealias SwitchFrame = StateMachineSwitchFrame
    private typealias ObservedTransition = StateMachineObservedTransition

    // MARK: - Collected data

    /// Map of enum type name → ordered list of case names.
    /// Only present when every case has no associated values.
    private var simpleEnums: [String: [String]] = [:]

    /// Per host type: property name → (declared type, whether type was inferred).
    private var typeProperties: [String: [String: PropertyInfo]] = [:]

    /// Records raw transitions observed during the walk.
    private var observedTransitions: [ObservedTransition] = []

    // MARK: - Walk state

    private var funcStack: [String] = []
    private var switchStack: [SwitchFrame] = []

    // MARK: - Enum declarations (collect simple enums, then maintain the type stack)

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        let enumName = node.name.canonicalName
        var caseNames: [String] = []
        var rejected = false

        // Cases inside `#if` are read in every clause, so a case with associated values in any
        // clause rejects the enum, and a case declared in more than one clause is one state (#135).
        for decl in node.memberBlock.members.declarationsInEveryClause {
            guard let caseDecl = decl.as(EnumCaseDeclSyntax.self) else { continue }
            for element in caseDecl.elements {
                if element.parameterClause != nil {
                    rejected = true
                    break
                }
                let caseName = element.name.canonicalName
                if !caseNames.contains(caseName) { caseNames.append(caseName) }
            }
            if rejected { break }
        }

        if !rejected, !caseNames.isEmpty {
            simpleEnums[enumName] = caseNames
        }

        return super.visit(node)
    }

    // MARK: - Property declarations

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        guard let typeName = typeStack.last else { return .visitChildren }
        // Only top-level properties inside a type body (not locals within function bodies)
        guard funcStack.isEmpty else { return .visitChildren }

        for binding in node.bindings {
            guard let identifierPattern = binding.pattern.as(IdentifierPatternSyntax.self) else {
                continue
            }
            let propertyName = identifierPattern.identifier.canonicalName

            if let annotation = binding.typeAnnotation {
                let annotationText = annotation.type.canonicalDescription
                typeProperties[typeName, default: [:]][propertyName] = PropertyInfo(
                    typeName: annotationText, typeInferred: false
                )
            } else if let inferred = Self.inferTypeFromInitializer(binding.initializer?.value) {
                // Fallback for property-wrapper inferred types like `@State var state = Light.red`.
                typeProperties[typeName, default: [:]][propertyName] = PropertyInfo(
                    typeName: inferred, typeInferred: true
                )
            }
        }
        return .visitChildren
    }

    /// Infer a type name from an initializer expression like `Light.red` → `"Light"`.
    private static func inferTypeFromInitializer(_ expr: ExprSyntax?) -> String? {
        guard let expr else { return nil }
        if let memberAccess = expr.as(MemberAccessExprSyntax.self),
           let base = memberAccess.base?.as(DeclReferenceExprSyntax.self) {
            let name = base.baseName.canonicalName
            return name.first?.isUppercase == true ? name : nil
        }
        return nil
    }

    // MARK: - Function declarations

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        funcStack.append(node.name.canonicalName)
        return .visitChildren
    }
    override func visitPost(_: FunctionDeclSyntax) { funcStack.removeLast() }

    // MARK: - Switch tracking

    override func visit(_ node: SwitchExprSyntax) -> SyntaxVisitorContinueKind {
        switchStack.append(SwitchFrame(
            subjectPropertyName: Self.propertyName(from: node.subject),
            currentCaseName: nil,
            currentGuardText: nil
        ))
        return .visitChildren
    }
    override func visitPost(_: SwitchExprSyntax) { switchStack.removeLast() }

    override func visit(_ node: SwitchCaseSyntax) -> SyntaxVisitorContinueKind {
        guard !switchStack.isEmpty else { return .visitChildren }
        let parsed = Self.extractEnumCaseLabel(from: node)
        switchStack[switchStack.count - 1].currentCaseName = parsed.caseName
        switchStack[switchStack.count - 1].currentGuardText = parsed.guardText
        return .visitChildren
    }

    // MARK: - Assignment detection

    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        guard let typeName = typeStack.last, let funcName = funcStack.last else {
            return .visitChildren
        }
        let elements = Array(node.elements)
        guard elements.count >= 3 else { return .visitChildren }

        for index in 1..<(elements.count - 1) {
            guard elements[index].is(AssignmentExprSyntax.self) else { continue }
            let lhs = elements[index - 1]
            let rhs = elements[index + 1]
            guard let propertyName = Self.propertyName(from: ExprSyntax(lhs)),
                  let rhsCase = Self.enumCaseFromMemberAccess(ExprSyntax(rhs)) else { continue }

            // The innermost switch over the property says where the assignment starts from, whatever
            // other switches are between them, such as one over an event (#316).
            let activeSwitch = switchStack.last {
                $0.subjectPropertyName == propertyName && $0.currentCaseName != nil
            }
            observedTransitions.append(ObservedTransition(
                typeName: typeName,
                funcName: funcName,
                propertyName: propertyName,
                rhsCaseName: rhsCase,
                switchCaseName: activeSwitch?.currentCaseName,
                switchGuardText: activeSwitch?.currentGuardText
            ))
        }
        return .visitChildren
    }

    // MARK: - Shape helpers

    /// Extract the property name from expressions of the form `self.prop` or `prop`.
    private static func propertyName(from expr: ExprSyntax) -> String? {
        // Told from the token, so `` `self` `` is `self` as well, though `canonicalName` keeps its
        // backticks.
        if let memberAccess = expr.as(MemberAccessExprSyntax.self),
           memberAccess.base?.as(DeclReferenceExprSyntax.self)?.baseName.expressionName == "self" {
            return memberAccess.declName.baseName.memberReferenceName
        }
        if let declRef = expr.as(DeclReferenceExprSyntax.self) {
            return declRef.baseName.canonicalName
        }
        return nil
    }

    /// Extract `case` from a `.case` member-access expression with no base (enum shorthand).
    private static func enumCaseFromMemberAccess(_ expr: ExprSyntax) -> String? {
        guard let memberAccess = expr.as(MemberAccessExprSyntax.self),
              memberAccess.base == nil else { return nil }
        return memberAccess.declName.baseName.memberReferenceName
    }

    /// Extract the enum case label and optional `where`-clause guard from a `case .foo:` switch case.
    private static func extractEnumCaseLabel(from node: SwitchCaseSyntax)
        -> (caseName: String?, guardText: String?) {
        guard case .case(let label) = node.label else { return (nil, nil) }
        for item in label.caseItems {
            guard let pattern = item.pattern.as(ExpressionPatternSyntax.self),
                  let memberAccess = pattern.expression.as(MemberAccessExprSyntax.self),
                  memberAccess.base == nil else { continue }
            let caseName = memberAccess.declName.baseName.memberReferenceName
            let guardText = item.whereClause?.condition.singleLineDescription
            return (caseName, guardText)
        }
        return (nil, nil)
    }

    // MARK: - Post-processing

    /// Resolve observed data into `StateMachineModel` candidates.
    private func buildCandidates() -> [StateMachineModel] {
        let bucketed = Dictionary(grouping: observedTransitions) { obs in
            "\(obs.typeName)|\(obs.propertyName)"
        }
        let result = bucketed.values.compactMap(buildCandidate(from:))
        return result.sorted { $0.identifier < $1.identifier }
    }

    private typealias ClassifiedTransitions = StateMachineClassifiedTransitions

    private func buildCandidate(from group: [ObservedTransition]) -> StateMachineModel? {
        guard let first = group.first,
              let propertyInfo = typeProperties[first.typeName]?[first.propertyName] else {
            return nil
        }
        let enumType = propertyInfo.typeName
        guard let cases = simpleEnums[enumType] else { return nil }

        guard let classified = classifyTransitions(
            group: group, propertyInfo: propertyInfo, propertyName: first.propertyName
        ) else { return nil }

        return StateMachineModel(
            hostType: first.typeName,
            enumType: enumType,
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
    ) -> ClassifiedTransitions? {
        let switched: [StateTransition] = group.compactMap { obs in
            guard let from = obs.switchCaseName else { return nil }
            return StateTransition(
                from: from, toState: obs.rhsCaseName,
                trigger: obs.funcName, guardText: obs.switchGuardText
            )
        }
        if !switched.isEmpty {
            let confidence: DetectionConfidence = propertyInfo.typeInferred ? .medium : .high
            let notes = propertyInfo.typeInferred
                ? ["Enum type inferred from initializer; no explicit annotation."]
                : []
            return ClassifiedTransitions(transitions: Self.uniqued(switched), confidence: confidence, notes: notes)
        }
        let unknown: [StateTransition] = group.compactMap { obs in
            guard obs.switchCaseName == nil else { return nil }
            return StateTransition(from: "*", toState: obs.rhsCaseName, trigger: obs.funcName)
        }
        guard !unknown.isEmpty else { return nil }
        return ClassifiedTransitions(
            transitions: Self.uniqued(unknown),
            confidence: .low,
            notes: ["No switch statement found over \(propertyName); transition sources are unknown."]
        )
    }

    /// `transitions` with each repeat dropped, in order. The same assignment in both branches of
    /// an `if`, or in each clause of an `#if`, is one transition (#135).
    private static func uniqued(_ transitions: [StateTransition]) -> [StateTransition] {
        var seen: Set<StateTransition> = []
        return transitions.filter { seen.insert($0).inserted }
    }

    private static let finalStateNames: Set<String> = [
        "done", "finished", "completed", "terminated", "error"
    ]

    private func buildStates(cases: [String], transitions: [StateTransition]) -> [StateMachineState] {
        let destinations = Set(transitions.map(\.toState))
        let sources = Set(transitions.map(\.from))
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
            let extractor = StateMachineExtractor(viewMode: .sourceAccurate)
            extractor.walk(sourceFile)
            return extractor.buildCandidates()
        }
    }
}
