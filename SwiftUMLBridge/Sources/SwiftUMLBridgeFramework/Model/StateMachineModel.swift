/// A single state in a state machine (one enum case).
public struct StateMachineState: Sendable, Hashable {
    public let name: String
    /// Whether the property is declared with it, as in `var phase: Phase = .running`, or, if no
    /// case can be read there, whether it is the enum's first. In each clause of an `#if` and each file the
    /// property can start as another, and several properties can share a state, so a machine can have several.
    public let isInitial: Bool
    public let isFinal: Bool

    public init(name: String, isInitial: Bool = false, isFinal: Bool = false) {
        self.name = name
        self.isInitial = isInitial
        self.isFinal = isFinal
    }
}

/// A transition between two states, triggered by a member of the host type.
public struct StateTransition: Sendable, Hashable {
    public let from: String
    public let toState: String
    /// The function that assigns the state. For code outside one, the name of the property that has it, such
    /// as `body`, or `init`, `deinit` or `subscript`.
    public let trigger: String?
    public let guardText: String?
    /// Whether the trigger is called as a function is, and so is shown with `()` after it: `start()` or
    /// `init()`, but `body`.
    public let isTriggerCalled: Bool

    /// How a diagram or a text shows the trigger. Nil if there is none.
    var triggerText: String? {
        guard let trigger, !trigger.isEmpty else { return nil }
        return isTriggerCalled ? "\(trigger)()" : trigger
    }

    public init(
        from: String,
        toState: String,
        trigger: String? = nil,
        guardText: String? = nil,
        isTriggerCalled: Bool = true
    ) {
        self.from = from
        self.toState = toState
        self.trigger = trigger
        self.guardText = guardText
        self.isTriggerCalled = isTriggerCalled
    }
}

/// Confidence that a detected candidate is actually a state machine.
public enum DetectionConfidence: String, Sendable, Hashable, Comparable {
    /// Canonical shape: enum with explicit type annotation on the property +
    /// switch-driven self-assign.
    case high
    /// Shape is inferred — e.g., enum type deduced from the initializer
    /// (`@State var state = Tab.home`).
    case medium
    /// Weakest signal — no assignment has a known source, usually because none
    /// is in a switch over the property. One of the files that declare the
    /// type is enough, if there are several, such as one for each platform.
    case low

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rank < rhs.rank
    }

    /// Ordered from lowest to highest for sorting.
    public var rank: Int {
        switch self {
        case .low: return 0
        case .medium: return 1
        case .high: return 2
        }
    }
}

/// A candidate state machine detected in Swift source.
///
/// It is of one property of a class/struct/actor that tracks its state with an enum. Its
/// transitions are the `self.prop = .case` assignments, from the state that a `switch` over the
/// property shows it is in just before: the branch's case, or the one assigned since. One with no
/// such state is left out, and a note says so. If no assignment to the property has one, all are
/// from an unknown state, written `*`. A type declared in several files, such as one for each platform, is
/// read once for each, and has what all of them have.
public struct StateMachineModel: Sendable, Hashable {
    public let hostType: String
    public let enumType: String
    /// All the enum's cases. A diagram has only those that an arrow goes to or from.
    public let states: [StateMachineState]
    public let transitions: [StateTransition]
    public let confidence: DetectionConfidence
    public let notes: [String]
    /// The name for the picker and `--state`: `"HostType.EnumType"`. If several machines share that, it
    /// has the types around the host too, and then the property: `"LoginView.Model.State"`,
    /// `"Job.Phase.upload"` (#313).
    public let identifier: String
    /// `hostType` with the types around it: `"LoginView.Model"`.
    public let hostFullName: String
    /// What the machine would be called next to others. A name saved or typed in may be one of these.
    let otherNames: Set<String>

    public init(
        hostType: String,
        enumType: String,
        states: [StateMachineState],
        transitions: [StateTransition],
        confidence: DetectionConfidence = .high,
        notes: [String] = []
    ) {
        self.init(
            hostType: hostType, enumType: enumType, states: states, transitions: transitions,
            confidence: confidence, notes: notes, identifier: "\(hostType).\(enumType)",
            hostFullName: hostType, otherNames: []
        )
    }

    init(
        hostType: String,
        enumType: String,
        states: [StateMachineState],
        transitions: [StateTransition],
        confidence: DetectionConfidence,
        notes: [String],
        identifier: String,
        hostFullName: String,
        otherNames: Set<String>
    ) {
        self.hostType = hostType
        self.enumType = enumType
        self.states = states
        self.transitions = transitions
        self.confidence = confidence
        self.notes = notes
        self.identifier = identifier
        self.hostFullName = hostFullName
        self.otherNames = otherNames
    }

    /// The states that a diagram's start marker points at. Empty if transitions with an unknown source start
    /// there instead.
    var markedInitialStates: [StateMachineState] {
        transitions.contains { $0.from == "*" } ? [] : states.filter(\.isInitial)
    }

    /// The states that are in a diagram. It is made of arrows, so a case that has none isn't.
    var drawnStates: [StateMachineState] {
        let names = Set(transitions.flatMap { [$0.from, $0.toState] } + markedInitialStates.map(\.name))
        return states.filter { $0.isFinal || names.contains($0.name) }
    }

    /// The machine with a note that names the cases a diagram leaves out, if there are any (#314).
    func notingCasesNotDrawn() -> Self {
        let drawn = Set(drawnStates)
        let names = states.filter { !drawn.contains($0) }.map(\.name)
        guard !names.isEmpty else { return self }
        let note = "The diagram leaves out \(names.joined(separator: ", ")), "
            + "as none of its transitions uses \(names.count == 1 ? "it" : "them")."
        return Self(
            hostType: hostType, enumType: enumType, states: states, transitions: transitions,
            confidence: confidence, notes: notes + [note], identifier: identifier,
            hostFullName: hostFullName, otherNames: otherNames
        )
    }
}
