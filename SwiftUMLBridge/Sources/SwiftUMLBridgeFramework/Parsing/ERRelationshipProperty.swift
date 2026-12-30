import SwiftSyntax

/// What the type of a relationship's property says: the type of what it holds, and how many.
struct ERRelationshipEnd {
    let type: TypeSyntax
    let isMany: Bool
    let isOptional: Bool

    var cardinality: ERCardinality { isMany ? .zeroOrMany : isOptional ? .zeroOrOne : .exactlyOne }

    /// `[Book]`, `Set<Book>` and `[Book]?` are any number of `Book`, `Book?` and `Book!` one or none.
    init(of type: TypeSyntax) {
        if let inner = type.as(TupleTypeSyntax.self)?.parenthesizedType {
            self.init(of: inner)
        } else if let wrapped = type.optionalWrapped {
            let inner = Self(of: wrapped)
            self.init(type: inner.type, isMany: inner.isMany, isOptional: true)
        } else if let element = type.as(ArrayTypeSyntax.self)?.element
            ?? type.genericArgument(of: "Array") ?? type.genericArgument(of: "Set") {
            self.init(type: Self(of: element).type, isMany: true, isOptional: false)
        } else {
            self.init(type: type, isMany: false, isOptional: false)
        }
    }

    private init(type: TypeSyntax, isMany: Bool, isOptional: Bool) {
        self.type = type
        self.isMany = isMany
        self.isOptional = isOptional
    }

    /// This, if its type is a typealias for what `inner` is of.
    func holding(_ inner: Self) -> Self {
        Self(type: inner.type, isMany: isMany || inner.isMany, isOptional: isOptional || (!isMany && inner.isOptional))
    }
}

/// A property of a model that is a relationship.
struct ERRelationshipProperty {
    /// What `@Relationship` says of the inverse.
    enum Inverse: Equatable {
        case property(String)
        /// `inverse: nil`.
        case absent
        case unwritten
    }

    /// The model that has it, and the one that it is to.
    let owner: DeclaredTypes.Path
    let name: String
    let target: DeclaredTypes.Path
    let end: ERRelationshipEnd
    /// Whether it has `@Relationship`.
    let isExplicit: Bool
    let inverse: Inverse

    var inverseName: String? {
        if case .property(let name) = inverse { name } else { nil }
    }
}
