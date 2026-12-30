import SwiftSyntax

/// Tells the type of a property that has no written one from its initial value, as far as the source
/// says it: `0` is an `Int`, `[Book]()` a `[Book]` and `Genre.fiction` a `Genre`, if one of the
/// files read declares that enum (#340).
///
/// `nil` is for a value whose type only the compiler knows, such as `makeCode()` or `Defaults.title`.
/// A guess could be wrong, and nothing in the diagram would show it.
struct InitialValueType {
    /// The types that are declared in what is read.
    let types: DeclaredTypes

    func name(of value: ExprSyntax) -> String? {
        switch value.as(ExprSyntaxEnum.self) {
        case .functionCallExpr(let call): return name(of: call)
        case .memberAccessExpr(let member): return name(of: member)
        case .prefixOperatorExpr(let prefixed): return name(of: prefixed)
        case .sequenceExpr(let sequence): return name(of: Array(sequence.elements))
        case .forceUnwrapExpr(let unwrapped): return name(of: unwrapped.expression)?.withoutOptional

        case .tupleExpr(let tuple):
            guard tuple.elements.count == 1, let only = tuple.elements.first else { return nil }
            return name(of: only.expression)

        default:
            return name(ofLiteral: value)
        }
    }

    private func name(ofLiteral value: ExprSyntax) -> String? {
        switch value.as(ExprSyntaxEnum.self) {
        case .integerLiteralExpr: return "Int"
        case .floatLiteralExpr: return "Double"
        case .booleanLiteralExpr: return "Bool"
        case .stringLiteralExpr, .simpleStringLiteralExpr: return "String"
        case .arrayExpr(let array): return common(array.elements.map(\.expression)).map { "[\($0)]" }
        case .dictionaryExpr(let dictionary): return name(of: dictionary)
        default: return nil
        }
    }

    private func name(of dictionary: DictionaryExprSyntax) -> String? {
        guard case .elements(let elements) = dictionary.content,
              let key = common(elements.map(\.key)), let value = common(elements.map(\.value)) else { return nil }
        return "[\(key): \(value)]"
    }

    // MARK: - Names of types

    /// `Date()`, `Catalog.Code()`, `[Book]()` and `Set<Book>()`, each also with `.init`.
    private func name(of call: FunctionCallExprSyntax) -> String? {
        var callee = call.calledExpression
        if let member = callee.as(MemberAccessExprSyntax.self), let base = member.base {
            if member.declName.baseName.tokenKind == .keyword(.`init`) {
                callee = base
            } else if let type = name(ofEnumWithCase: member) {
                return type
            }
        }
        guard callee.typeReferenceName != nil, let type = Self.spelled(callee) else { return nil }
        if let result = Self.functions[type] { return result }
        if Self.genericTypes.contains(type) { return name(of: type, madeFrom: call.arguments) }
        if call.arguments.first?.label?.text == "rawValue", declaration(of: callee) == nil {
            // An enum gives an optional and an option set doesn't.
            return nil
        }
        return isFailable(callee, with: call.arguments) ? type + "?" : type
    }

    /// The type that `type` is with what its arguments say it holds: `Set([1])` is a `Set<Int>`.
    private func name(of type: String, madeFrom arguments: LabeledExprListSyntax) -> String? {
        guard let first = arguments.first, let value = name(of: first.expression) else { return nil }
        switch (type, first.label?.text) {
        case ("Array", "repeating"): return "[\(value)]"
        case ("Optional", nil): return value + "?"

        case ("Set", nil):
            let isLiteral = first.expression.is(ArrayExprSyntax.self) && value.hasPrefix("[")
            return isLiteral ? "Set<\(value.dropFirst().dropLast())>" : nil

        default:
            return nil
        }
    }

    /// Whether a call gives an optional. Only initializers of Swift's and Foundation's types that are often
    /// used so are known, and those of an enum's raw value.
    private func isFailable(_ callee: ExprSyntax, with arguments: LabeledExprListSyntax) -> Bool {
        guard let names = callee.writtenType?.names, let type = names.last, let first = arguments.first else {
            return false
        }
        let label = first.label?.text
        if label == "rawValue" { return declaration(of: callee).map(types.isEnum) ?? false }
        guard isSwiftsOwn(names, seenFrom: callee) else { return false }
        guard let label else { return Self.readFromText.contains(type) && name(of: first.expression) == "String" }
        return Self.failableLabels[type]?.contains(label) == true || label == "exactly"
    }

    /// Where the type that `callee` names is declared, if that is read.
    private func declaration(of callee: ExprSyntax) -> DeclaredTypes.Path? {
        callee.writtenType.flatMap { types.meaning(of: $0.names, seenFrom: callee).path }
    }

    /// A case of an enum that is read, or a member of one of Swift's own types that is known to be of
    /// that type.
    private func name(of member: MemberAccessExprSyntax) -> String? {
        if let type = name(ofEnumWithCase: member) { return type }
        guard let base = member.base else { return nil }
        let memberName = member.declName.baseName.memberReferenceName
        if memberName == "uuidString", let call = base.as(FunctionCallExprSyntax.self), name(of: call) == "UUID" {
            return isSwiftsOwn(["UUID"], seenFrom: member) ? "String" : nil
        }
        guard let names = base.writtenType?.names, names.count == 1, isSwiftsOwn(names, seenFrom: member) else {
            return nil
        }
        return Self.ownConstants[names[0]]?.contains(memberName) == true ? names[0] : nil
    }

    private func name(ofEnumWithCase member: MemberAccessExprSyntax) -> String? {
        guard let base = member.base, let names = base.writtenType?.names,
              let path = types.meaning(of: names, seenFrom: member).path,
              types.isCase(member.declName.baseName.memberReferenceName, of: path) else { return nil }
        return Self.spelled(base)
    }

    /// Whether `names` isn't a type that the project declares itself.
    private func isSwiftsOwn(_ names: [String], seenFrom node: some SyntaxProtocol) -> Bool {
        switch types.meaning(of: names, seenFrom: node) {
        case .nothing: true
        case .type(let path): types.isOnlyExtended(path)
        case .unknown: false
        }
    }

    /// A type as it is written. `nil` with a `_` in it, which stands for a type that isn't written.
    private static func spelled(_ type: some SyntaxProtocol) -> String? {
        type.tokens(viewMode: .sourceAccurate).contains { $0.tokenKind == .wildcard } ? nil : type.singleLineDescription
    }

    private static let genericTypes: Set<String> = ["Array", "Dictionary", "Optional", "Set"]
    /// Functions whose names look like those of types.
    private static let functions = [
        "CFAbsoluteTimeGetCurrent": "Double", "NSHomeDirectory": "String", "NSLocalizedString": "String",
        "NSTemporaryDirectory": "String", "NSUserName": "String",
    ]
    private static let readFromText: Set<String> = [
        "Bool", "Double", "Float",
        "Int", "Int8", "Int16", "Int32", "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64",
    ]
    private static let failableLabels: [String: Set<String>] = [
        "Data": ["base64Encoded"], "Decimal": ["string"],
        "String": ["bytes", "data", "validatingCString", "validatingUTF8"],
        "URL": ["dataRepresentation", "string"], "UUID": ["uuidString"],
    ]
    private static let ownConstants: [String: Set<String>] = [
        "Date": ["now", "distantPast", "distantFuture"],
        "Int": ["max", "min", "zero"],
        "Double": ["infinity", "nan", "pi", "zero"],
        "Decimal": ["nan", "pi", "zero"],
    ]

    // MARK: - Operators

    private func name(of prefixed: PrefixOperatorExprSyntax) -> String? {
        let type = name(of: prefixed.expression)
        switch prefixed.operator.text {
        case "-", "+": return type.flatMap { Self.numbers.contains($0) ? $0 : nil }
        case "!": return type == "Bool" ? type : nil
        default: return nil
        }
    }

    /// `5 as Double`, and numbers or strings that are put together, such as `24 * 60 * 60`.
    private func name(of elements: [ExprSyntax]) -> String? {
        guard elements.count.isMultiple(of: 2) == false, elements.count > 1 else { return nil }
        if elements.count == 3, let cast = elements[1].as(UnresolvedAsExprSyntax.self) {
            return elements[2].as(TypeExprSyntax.self).flatMap { name(of: $0.type) }.map {
                cast.questionOrExclamationMark?.tokenKind == .postfixQuestionMark ? $0 + "?" : $0
            }
        }
        var operators: Set<String> = []
        var operands: [ExprSyntax] = []
        for (index, element) in elements.enumerated() {
            if index.isMultiple(of: 2) {
                operands.append(element)
            } else if let binary = element.as(BinaryOperatorExprSyntax.self) {
                operators.insert(binary.operator.text)
            } else {
                return nil
            }
        }
        guard let type = common(operands) else { return nil }
        if Self.numbers.contains(type), operators.isSubset(of: ["+", "-", "*", "/"]) { return type }
        return type == "String" && operators == ["+"] ? type : nil
    }

    /// The type after `as`, if it is a whole one: `as Set` doesn't say what the set holds.
    private func name(of type: TypeSyntax) -> String? {
        if let inner = type.as(TupleTypeSyntax.self)?.parenthesizedType { return name(of: inner) }
        return Self.spelled(type).flatMap { Self.genericTypes.contains($0) ? nil : $0 }
    }

    private static let numbers: Set<String> = ["Int", "Double"]

    /// The type that all of `values` have. Whole numbers among others are `Double` too, as in `[1, 2.5]`.
    private func common(_ values: [ExprSyntax]) -> String? {
        var found: Set<String> = []
        for value in values {
            guard let type = name(of: value) else { return nil }
            found.insert(type)
        }
        return found == Self.numbers ? "Double" : found.count == 1 ? found.first : nil
    }
}

private extension String {
    var withoutOptional: String {
        if hasSuffix("?") { return String(dropLast()) }
        return hasPrefix("Optional<") && hasSuffix(">") ? String(dropFirst(9).dropLast()) : self
    }
}
