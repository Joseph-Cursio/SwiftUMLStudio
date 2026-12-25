/// A single state in a state machine (one enum case).
public struct StateMachineState: Sendable, Hashable {
    public let name: String
    public let isInitial: Bool
    public let isFinal: Bool

    public init(name: String, isInitial: Bool = false, isFinal: Bool = false) {
        self.name = name
        self.isInitial = isInitial
        self.isFinal = isFinal
    }
}

/// A transition between two states, triggered by a method on the host type.
public struct StateTransition: Sendable, Hashable {
    public let from: String
    public let toState: String
    public let trigger: String?
    public let guardText: String?

    public init(from: String, toState: String, trigger: String? = nil, guardText: String? = nil) {
        self.from = from
        self.toState = toState
        self.trigger = trigger
        self.guardText = guardText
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
    /// Weakest signal — assignments without a switch, or only a subset of
    /// cases participate in transitions.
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
/// It is of one property of a class/struct/actor that tracks its state with an enum, and
/// transitions happen via `self.prop = .case` assignments inside `switch` branches.
public struct StateMachineModel: Sendable, Hashable {
    public let hostType: String
    public let enumType: String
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
}
