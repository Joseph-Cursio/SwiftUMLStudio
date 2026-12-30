/// What the source tells of a value's type without what its other parts declare: `Store.shared` is
/// what the `shared` of `Store` is.
struct ValueType: Sendable, Hashable {
    let type: TypeReference
    /// The properties to go through from `type`, the first of them one of the type itself.
    var members: [String] = []
    var isOptional = false
    /// Whether `type` is written as `Self`, which is a subclass where the property is read from one.
    var isSelf = false
}
