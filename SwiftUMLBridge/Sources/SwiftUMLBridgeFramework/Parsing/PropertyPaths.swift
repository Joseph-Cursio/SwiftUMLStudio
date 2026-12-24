/// Where a walk through one function body is, and the paths it has yet to join.
struct PropertyPaths {
    /// A statement that `break` or `continue` can leave.
    struct Exit {
        var label: String?
        var isLoop = false
        /// Whether a `break` with no label leaves it: a loop or a switch, but not a labeled `if` or `do`.
        var takesPlainBreak = true
        /// How many switches are around it.
        let switchCount: Int
        var atBreak = PropertyStates.unreachable
        var atContinue = PropertyStates.unreachable
    }

    struct Switch {
        /// The property switched over, if it is one.
        let property: String?
        let atStart: PropertyStates
        /// The enum cases that a `case` before matches whatever else is true.
        var matched: Set<String> = []
        /// What falls through to the next `case`.
        var fallingThrough = PropertyStates.unreachable
        var atEnd = PropertyStates.unreachable
    }

    /// A `do` with a `catch`.
    struct Catching {
        /// How many switches are around it.
        let switchCount: Int
        /// The states at each `try` and `throw` in it.
        var thrown = PropertyStates.unreachable
    }

    var states = PropertyStates()
    var exits: [Exit] = []
    /// The `do`s with a `catch` around, innermost last.
    var catching: [Catching] = []
    /// The switches around, innermost last.
    var switches: [Switch] = []
    /// The label of the loop about to be walked.
    var loopLabel: String?

    /// `states`, as they are once out of all but the first `count` switches around.
    ///
    /// Inside a `case`, the property is in the case it matches, though the code before may say it
    /// can't be, as an `await` lets other code change it. Outside, a case that wasn't known before
    /// is unexpected, or a switch that just reads the property would add every case it lists.
    func leavingSwitches(downTo count: Int, with states: PropertyStates) -> PropertyStates {
        var left = states
        for index in switches.indices.reversed() where index >= count {
            guard let property = switches[index].property else { continue }
            let known = switches[index].atStart[property]
            left[property] = known.map { known in
                (left[property] ?? []).flatMap { state in
                    guard state.switchIndex == index else { return [state] }
                    let before = known.filter { $0.caseName == state.caseName }
                    guard before.isEmpty else { return before }
                    // A value that can't be read may well be in this case.
                    var outside = PropertyState(caseName: state.caseName, guardText: state.guardText)
                    outside.isUnexpected = !known.contains(.unreadable)
                    return [outside]
                }
            }
        }
        return left
    }

    /// Settles the unexpected cases of `property` after a switch over it. If a case known before gets
    /// past the switch, they don't count. If none does, only they lead on, so they are the state.
    mutating func settle(_ property: String, after atStart: PropertyStates) {
        guard let atEnd = states[property], atEnd.contains(where: \.isUnexpected),
              atStart[property]?.contains(where: { !$0.isUnexpected }) == true else { return }
        let expected = atEnd.filter { !$0.isUnexpected }
        states[property] = !expected.isEmpty ? expected : atEnd.map {
            $0 == .anyOther ? $0 : PropertyState(caseName: $0.caseName, guardText: $0.guardText)
        }
    }

    mutating func recordThrow(_ states: PropertyStates) {
        guard let index = catching.indices.last else { return }
        let atThrow = leavingSwitches(downTo: catching[index].switchCount, with: states)
        catching[index].thrown.merge(atThrow)
    }

    /// Ends this path at a `break`, to `label` if it has one.
    mutating func recordBreak(to label: String?) {
        if let index = exits.lastIndex(where: { label == nil ? $0.takesPlainBreak : $0.label == label }) {
            exits[index].atBreak.merge(leavingSwitches(downTo: exits[index].switchCount, with: states))
        }
        states.isReachable = false
    }

    /// Ends this path at a `continue`, to `label` if it has one.
    mutating func recordContinue(to label: String?) {
        if let index = exits.lastIndex(where: { label == nil ? $0.isLoop : $0.label == label }) {
            exits[index].atContinue.merge(leavingSwitches(downTo: exits[index].switchCount, with: states))
        }
        states.isReachable = false
    }
}
