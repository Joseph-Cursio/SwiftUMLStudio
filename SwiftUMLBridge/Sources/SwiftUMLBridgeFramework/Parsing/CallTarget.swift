/// What a call is written on, where only the rest of the sources tell which type has the method (#336).
/// Until `ProjectMembers.resolved(_:)` reads it, the edge says what the call alone does.
enum CallTarget: Sendable, Hashable {
    /// A name with nothing in front: a method, a closure kept in a property, a function outside any
    /// type, or a type whose initializer it calls.
    case bare(String)
    /// `Outer.Inner()`, which calls an initializer unless `Outer` has a method or a case `Inner`.
    case member(String, TypeReference)
    /// A value whose type a property tells, as `Store.shared`.
    case value(ValueType)
    /// The type of a property that the code sees, as for `.failed(1)` in `state = .failed(1)`. In
    /// `self.state = .failed(1)`, it is the own type's.
    case typeOfProperty(String, isOwn: Bool)
}
