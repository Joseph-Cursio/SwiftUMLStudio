import SwiftSyntax

/// A parameter's type, as far as it tells whether a closure can be passed for it.
enum CallParameterType: Sendable, Hashable {
    /// One that no closure can be passed for, as `[Int]` or `(Int, Int)`.
    case closureless
    /// A type's name, without those around it. `ProjectTypeNames` says whether it is a function's.
    case named(String)
    /// A function's type, or one that can be, as a generic one can.
    case unknown

    init(_ type: TypeSyntax) {
        switch type.as(TypeSyntaxEnum.self) {
        case .optionalType(let optional): self.init(optional.wrappedType)
        case .implicitlyUnwrappedOptionalType(let optional): self.init(optional.wrappedType)
        case .attributedType(let attributed): self.init(attributed)
        case .someOrAnyType(let constrained): self.init(constrained.constraint)
        case .tupleType(let tuple): self = tuple.parenthesizedType.map(Self.init) ?? .closureless
        case .identifierType(let named): self.init(named.name, named.genericArgumentClause)
        case .memberType(let named): self.init(named.name, named.genericArgumentClause)
        case .arrayType, .dictionaryType, .inlineArrayType, .metatypeType: self = .closureless
        default: self = .unknown
        }
    }

    /// The code after `@autoclosure` gives what is passed: a closure for `@autoclosure () -> () -> Void`.
    private init(_ type: AttributedTypeSyntax) {
        let isAutoclosure = type.attributes.contains {
            $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "autoclosure"
        }
        let result = isAutoclosure ? type.baseType.as(FunctionTypeSyntax.self)?.returnClause.type : nil
        self.init(result ?? type.baseType)
    }

    private init(_ name: TokenSyntax, _ arguments: GenericArgumentClauseSyntax?) {
        // `Optional<() -> Void>`
        if name.canonicalName == "Optional", let wrapped = arguments?.arguments.first?.argument.as(TypeSyntax.self) {
            self.init(wrapped)
        } else {
            self = .named(name.canonicalName)
        }
    }

    /// Whether a closure can be passed for it. `closureless` are the names of types that it can't.
    func takesClosure(closureless: Set<String>) -> Bool {
        switch self {
        case .closureless: false
        case .named(let name): !closureless.contains(name)
        case .unknown: true
        }
    }
}
