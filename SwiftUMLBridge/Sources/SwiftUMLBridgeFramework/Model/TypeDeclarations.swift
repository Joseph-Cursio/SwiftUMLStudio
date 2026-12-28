/// A method, a property or an enum case of a type.
struct TypeMember: Sendable {
    /// Whether it is a method, or a case with values, and not a property.
    var isCallable = false
    let isStatic: Bool
    /// What the source tells of a property's type.
    var value: ValueType?
    /// Whether its type is written, or its value is a literal, so that it isn't just any shared instance.
    var isTypeWritten = false
}

/// What the declaration of a type and its extensions have.
struct TypeMembers: Sendable {
    /// Whether the sources declare it, and don't only extend it.
    var isDeclared = false
    var isProtocol = false
    var members: [String: [TypeMember]] = [:]
    var supertypes: [TypeReference] = []
    /// Its generic parameters and associated types, which can stand for any type.
    var placeholders: Set<String> = []

    mutating func merge(_ more: Self) {
        isDeclared = isDeclared || more.isDeclared
        isProtocol = isProtocol || more.isProtocol
        members.merge(more.members) { $0 + $1 }
        supertypes += more.supertypes
        placeholders.formUnion(more.placeholders)
    }
}

/// Types and typealiases, by their whole names (`CallBody.wholePath`).
struct TypeDeclarations: Sendable {
    var types: [String: TypeMembers] = [:]
    /// What typealiases stand for. Empty for a protocol composition, a tuple or the like.
    var typealiases: [String: Set<TypeReference>] = [:]

    mutating func merge(_ more: Self) {
        for (path, type) in more.types { types[path, default: TypeMembers()].merge(type) }
        typealiases.merge(more.typealiases) { $0.union($1) }
    }
}
