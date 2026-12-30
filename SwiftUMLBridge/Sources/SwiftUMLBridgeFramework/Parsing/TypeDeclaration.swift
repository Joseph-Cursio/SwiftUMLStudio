import SwiftSyntax

/// What one or more declarations of a type say of it.
struct TypeDeclaration {
    /// The cases of an enum, in order. Empty for any other type.
    var cases: [String] = []
    /// Whether some case of the enum has associated values.
    var hasPayload = false
    /// How many of the declarations are of an enum with cases.
    var enumCount = 0
    var isProtocol = false
    /// Whether it can have members that aren't known here: another file declares it, or it is a protocol
    /// that inherits from others.
    var isOpen = false
    /// Whether it is a generic parameter. Subclasses don't have it.
    var isParameter = false
    /// Whether what it stands for isn't told: a generic parameter, an associated type or a typealias with
    /// parameters.
    var isPlaceholder = false
    /// Whether it is written `private`, so only the type that has it sees it.
    var isPrivate = false
    /// The `#if` clause that each declaration is directly in, or nil for one outside any.
    var clauses: [SyntaxIdentifier?] = []
    /// The type a typealias is for, one for each declaration.
    var aliased: [TypeSyntax] = []
    /// What is written first after the name of a class, which may be its superclass, with `A & B` split.
    var inherited: [[TypeSyntax]] = []

    /// Adds what `other` says of the same type.
    mutating func add(_ other: Self) {
        cases = (cases + other.cases).withoutRepeats()
        hasPayload = hasPayload || other.hasPayload
        enumCount += other.enumCount
        isProtocol = isProtocol || other.isProtocol
        isOpen = isOpen || other.isOpen
        isParameter = isParameter || other.isParameter
        isPlaceholder = isPlaceholder || other.isPlaceholder
        isPrivate = isPrivate && other.isPrivate
        clauses += other.clauses
        aliased += other.aliased
        inherited += other.inherited
    }
}
