/// The assignments to one property that can hold a state, as one or more files have them.
struct StateMachineAssignments {
    /// The member that code is in.
    struct Trigger {
        let name: String
        /// Whether it is a function, and not a property that has code.
        let isCalled: Bool
    }

    struct Assignment {
        let toState: String
        let trigger: Trigger
        /// The enum cases the property can be in just before. Empty if they are unknown.
        let sources: [PropertyState]

        func transition(from source: String, guardText: String? = nil) -> StateTransition {
            StateTransition(
                from: source, toState: toState, trigger: trigger.name, guardText: guardText,
                isTriggerCalled: trigger.isCalled
            )
        }
    }

    /// The names of the types around the property, and its type's own.
    let host: DeclaredTypes.Path
    /// The property as it was found, without what is told of its transitions.
    let property: StateMachinePropertyInfo
    let cases: [String]
    let initialCases: [String]
    let accessedNames: AccessedNames?
    var assignments: [Assignment]

    /// Whether some value that is assigned is a case of the enum. It can also be a constant of it.
    var hasCaseAssigned: Bool { assignments.contains { cases.contains($0.toState) } }

    /// The type's name with the types around it, but not the bodies around it, which have no name.
    private var hostFullName: String { host.filter { !$0.hasPrefix("{") }.joined(separator: ".") }

    /// The cases that the property can be in before `assignment`. `.none` in a `switch self?.phase` isn't one,
    /// but says that `self` is gone.
    private func sources(of assignment: Assignment) -> [PropertyState] {
        assignment.sources.filter { cases.contains($0.caseName) }
    }

    /// The state machine that the assignments make.
    ///
    /// Each is a transition from the state that a `switch` shows the property is in just before. If only some
    /// have one, a note names the others. If none has, all are from an unknown state and the confidence is low.
    var candidate: StateMachineCandidate {
        let known = assignments.flatMap { assignment in
            sources(of: assignment).map { assignment.transition(from: $0.caseName, guardText: $0.guardText) }
        }
        // The same assignment in both branches of an `if`, or in each clause of an `#if`, is one
        // transition (#135).
        let unknown = assignments.filter { sources(of: $0).isEmpty }
            .map { $0.transition(from: "*") }
        let confidence: DetectionConfidence
        var notes: [String] = []
        if known.isEmpty {
            confidence = .low
            notes = [
                "No assignment to \(property.name) has a known source, "
                    + "usually because none is in a switch over it.",
            ]
        } else if property.typeInferred {
            confidence = .medium
            notes = ["Enum type inferred from initializer; no explicit annotation."]
        } else {
            confidence = .high
        }
        return StateMachineCandidate(
            hostName: property.hostName,
            hostFullName: hostFullName,
            enumName: property.stateType.last ?? "",
            enumPath: property.isCertain ? property.stateType : nil,
            propertyName: property.name,
            accessedNames: accessedNames,
            cases: cases,
            initialCases: initialCases,
            transitions: (known.isEmpty ? unknown : known).withoutRepeats(),
            omittedTransitions: known.isEmpty ? [] : unknown.withoutRepeats(),
            confidence: confidence,
            notes: notes
        )
    }

    /// The candidates of files that are read together: `home` is the file that declares the property. All the
    /// assignments to one property are read as if they were in one file.
    static func candidates(of all: [(home: String, assignments: Self)]) -> [StateMachineCandidate] {
        var joined: [Self] = []
        var indexes: [[String]: Int] = [:]
        for (home, new) in all {
            let key = [home] + new.host + [new.property.name, new.property.stateType.last ?? ""]
            guard let index = indexes[key] else {
                indexes[key] = joined.count
                joined.append(new)
                continue
            }
            let together = joined[index].assignments + new.assignments
            // An extension's file may know less of the property than its type's.
            if new.property.isCertain, !joined[index].property.isCertain { joined[index] = new }
            joined[index].assignments = together
        }
        return joined.map(\.candidate)
    }
}
