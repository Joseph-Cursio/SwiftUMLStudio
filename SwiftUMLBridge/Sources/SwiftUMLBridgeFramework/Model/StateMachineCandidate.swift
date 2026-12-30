/// The state machine of one property, as the file that declares its type has it, with those that extend the
/// type. What it is called depends on the others found with it: see `models(of:)`.
struct StateMachineCandidate {
    /// The type that has the property, by its own name: `Model`. If an extension declares the property,
    /// the name that is written with.
    let hostName: String
    /// The same with the types around it: `LoginView.Model`.
    let hostFullName: String
    let enumName: String
    /// The enum with the types around it, if the file says for certain which it is.
    let enumPath: [String]?
    /// The property. For several that share a state, one that stores it: see `withSharedStates(_:)`.
    var propertyName: String
    /// What the property's accessors name, if it is computed.
    var accessedNames: AccessedNames?
    /// The names of all the properties that share the state.
    var propertyNames: Set<String> = []
    let cases: [String]
    /// The cases that the property is declared with. Empty if none can be read.
    var initialCases: [String] = []
    let transitions: [StateTransition]
    /// Those that aren't in `transitions`, as the state they start from is unknown (#315).
    var omittedTransitions: [StateTransition] = []
    let confidence: DetectionConfidence
    let notes: [String]

    private var shortName: String { "\(hostName).\(enumName)" }
    private var fullName: String { "\(hostFullName).\(enumName)" }
    private var names: [String] { [shortName, fullName, "\(fullName).\(propertyName)"] }

    /// The machines that `candidates` make, by name (#313).
    ///
    /// One type may be written in several files, such as one for each platform, so candidates for the
    /// same property of the same type are one machine. A machine is called `Host.Enum` when no other is.
    /// Otherwise it has the types around its host in its name, and if that isn't enough its property.
    static func models(of candidates: [Self]) -> [StateMachineModel] {
        let machines = grouped(withSharedStates(candidates)).compactMap(merged)
        // Each machine's name by its length: 0, 1 or 2 for the short, the full and the longest.
        var lengths = machines.map { _ in 0 }
        // Those that share a name get longer ones, the shortest first. No two machines have the same
        // longest name, so this ends with none shared. It can take more than one round for each length, as
        // `Job.phase.step` is also the enum `step` in `Job.phase`.
        while true {
            let sharers = Dictionary(grouping: machines.indices) { machines[$0].names[lengths[$0]] }
                .values.filter { $0.count > 1 }
            if sharers.isEmpty { break }
            for indexes in sharers {
                let shortest = indexes.map { lengths[$0] }.min()
                for index in indexes where lengths[index] == shortest { lengths[index] += 1 }
            }
        }
        return zip(machines, lengths).map { $0.model(named: $0.names[$1]) }
            .sorted { $0.identifier < $1.identifier }
    }

    /// `candidates` with one property for all those that share a state.
    ///
    /// In `var state: State { get { lock.withLock { _state } } … }`, `state` and `_state` are one state,
    /// and functions that have the lock set `_state` themselves. A computed property shares the state of
    /// those of `candidates` that its getter names or its setter assigns the new value to. If there are
    /// none, or a function may give the value as in `get { load() }`, any other can store its value, so it
    /// stays with all of them, as before (#313).
    private static func withSharedStates(_ candidates: [Self]) -> [Self] {
        var sharing: [String: Set<String>] = [:]
        for ofType in Dictionary(grouping: candidates, by: \.fullName).values {
            for properties in sharedStates(of: ofType) {
                for property in properties { sharing["\(ofType[0].fullName).\(property)"] = properties }
            }
        }
        let computed = Set(candidates.filter { $0.accessedNames != nil }.map { $0.names[2] })
        return candidates.map { candidate in
            var candidate = candidate
            candidate.propertyNames = sharing[candidate.names[2]] ?? [candidate.propertyName]
            let sorted = candidate.propertyNames.sorted()
            let stored = sorted.first { !computed.contains("\(candidate.fullName).\($0)") }
            candidate.propertyName = stored ?? sorted[0]
            return candidate
        }
    }

    /// The names of the properties of one type, those that share a state together.
    private static func sharedStates(of candidates: [Self]) -> [Set<String>] {
        candidates.reduce(into: []) { states, candidate in
            let shared = candidate.namesOfSharedState(in: candidates)
            let joined = states.filter { !$0.isDisjoint(with: shared) }.reduce(shared) { $0.union($1) }
            states = states.filter { $0.isDisjoint(with: shared) } + [joined]
        }
    }

    /// The property's name, and if it is computed those of the type's `candidates` that can store its value.
    private func namesOfSharedState(in candidates: [Self]) -> Set<String> {
        guard let accessedNames else { return [propertyName] }
        // Two enums with one name have no state to share.
        let sameEnum = candidates.filter { enumPath == nil || $0.enumPath == nil || enumPath == $0.enumPath }
        let others = Set(sameEnum.map(\.propertyName)).subtracting([propertyName])
        let named = others.intersection(accessedNames.names)
        return (named.isEmpty || accessedNames.usesFunction ? others : named).union([propertyName])
    }

    /// `candidates` in groups that have the same longest name, in the order each group starts.
    private static func grouped(_ candidates: [Self]) -> [[Self]] {
        var groups: [[Self]] = []
        var indexes: [String: Int] = [:]
        for candidate in candidates {
            if let index = indexes[candidate.names[2]] {
                groups[index].append(candidate)
            } else {
                indexes[candidate.names[2]] = groups.count
                groups.append([candidate])
            }
        }
        return groups
    }

    /// One candidate with the cases, transitions and notes of all of `group`, and the lowest confidence.
    private static func merged(_ group: [Self]) -> Self? {
        guard let first = group.first, group.count > 1 else { return group.first }
        var allNotes = group.flatMap(\.notes)
        if Set(group.map { Set($0.cases) }).count > 1 {
            allNotes.append("\(first.enumName) has different cases in different places; they are read as one enum.")
        }
        let drawn = group.flatMap(\.transitions).withoutRepeats()
        let omitted = group.flatMap(\.omittedTransitions).withoutRepeats()
        return Self(
            // An extension in one file may write out the types around it: `extension Media.Player`.
            hostName: group.map(\.hostName).min { $0.count < $1.count } ?? first.hostName,
            hostFullName: first.hostFullName,
            enumName: first.enumName,
            enumPath: first.enumPath,
            propertyName: first.propertyName,
            propertyNames: first.propertyNames,
            cases: group.flatMap(\.cases).withoutRepeats(),
            initialCases: group.flatMap(\.initialCases).withoutRepeats(),
            transitions: drawn,
            // A file where no transition has a known source draws them all.
            omittedTransitions: omitted.filter { !drawn.contains($0) },
            confidence: group.map(\.confidence).min() ?? first.confidence,
            notes: allNotes.withoutRepeats()
        )
    }

    private func model(named identifier: String) -> StateMachineModel {
        StateMachineModel(
            hostType: hostName,
            enumType: enumName,
            states: states,
            transitions: transitions,
            confidence: confidence,
            notes: notes + [omissionNote].compactMap(\.self),
            identifier: identifier,
            hostFullName: hostFullName,
            otherNames: Set(names + propertyNames.flatMap { ["\(shortName).\($0)", "\(fullName).\($0)"] })
        ).notingCasesNotDrawn()
    }

    private var omissionNote: String? {
        guard !omittedTransitions.isEmpty else { return nil }
        let isOne = omittedTransitions.count == 1
        let descriptions = omittedTransitions.map { "to \($0.toState) in \($0.triggerText ?? "")" }
        return "The diagram leaves out \(isOne ? "a transition" : "\(descriptions.count) transitions"), "
            + "as the state \(isOne ? "it starts" : "they start") from is unknown: "
            + "\(descriptions.joined(separator: ", "))."
    }

    private static let finalStateNames: Set<String> = [
        "done", "finished", "completed", "terminated", "error"
    ]

    private var states: [StateMachineState] {
        // A transition from a state to itself neither reaches it nor leaves it.
        let moves = transitions.filter { $0.from != $0.toState }
        let destinations = Set(moves.map(\.toState))
        let sources = Set(moves.map(\.from))
        // A transition left out may leave any state but the one it goes to.
        let omittedDestinations = Set(omittedTransitions.map(\.toState))
        // An enum's first case is mostly the one to start in.
        let initial = initialCases.isEmpty ? Array(cases.prefix(1)) : initialCases
        return cases.map { caseName in
            let isFinal = Self.finalStateNames.contains(caseName.lowercased())
                && !sources.contains(caseName)
                && destinations.contains(caseName)
                && omittedDestinations.isSubset(of: [caseName])
            return StateMachineState(name: caseName, isInitial: initial.contains(caseName), isFinal: isFinal)
        }
    }
}
