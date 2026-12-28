import SwiftSyntax

/// What tells the overload that a call reaches.
struct CalledOverload: Sendable, Hashable {
    let arguments: CallArguments
    /// Whether the call can be to an instance method through its type, as in `Order.pay(order)`. That
    /// passes the value to call it on, and gives a function that takes the method's own arguments.
    let isThroughType: Bool
    /// What is passed to that function, if it is called at once: `card:` in `Order.pay(order)(card: 5)`.
    let argumentsAfterValue: CallArguments?

    init(of call: FunctionCallExprSyntax) {
        arguments = CallArguments(of: call)
        isThroughType = arguments.isOneValue && call.isOnType
        let outer = call.parent?.as(FunctionCallExprSyntax.self)
        let isCalledAtOnce = outer?.calledExpression.id == ExprSyntax(call).id
        argumentsAfterValue = isThroughType && isCalledAtOnce ? outer.map(CallArguments.init(of:)) : nil
    }

    /// Those of `bodies` that the call can reach. `closureless` are the types that aren't a function's.
    func reached(among bodies: [CallBody], closureless: Set<String>) -> [CallBody] {
        // In Swift 5, a trailing closure can also go to a parameter before those in the parentheses.
        let fits = { (body: CallBody, passed: CallArguments) in
            CallParameter.accept(body.parameters, passed, closureless: closureless)
                || CallParameter.acceptClosureAnywhere(body.parameters, passed, closureless: closureless)
        }
        guard isThroughType else { return bodies.filter { fits($0, arguments) } }
        if let argumentsAfterValue {
            return bodies.filter { fits($0, $0.isStatic ? arguments : argumentsAfterValue) }
        }
        // Nothing tells whether the value is an argument or what an instance method is called on. A
        // static method that takes one is far more common.
        let called = bodies.filter { $0.isStatic && fits($0, arguments) }
        return called.isEmpty ? bodies.filter { !$0.isStatic } : called
    }
}

private extension FunctionCallExprSyntax {
    /// Whether it calls a method on a type: `Order.pay(order)`, and `pay(order)` or `self.pay(order)`
    /// in a static method. A name with an uppercase letter first is a type's, as it is for the receiver.
    var isOnType: Bool {
        guard let member = calledExpression.as(MemberAccessExprSyntax.self) else { return isInStaticMethod }
        guard let base = member.base, !base.is(FunctionCallExprSyntax.self) else { return false }
        let name = (base.typeReferenceName ?? base.trimmedDescription).drop { $0 == "`" }
        return name.first?.isUppercase == true || name == "self" && isInStaticMethod
    }

    private var isInStaticMethod: Bool {
        var node = parent
        while let current = node, !current.isProtocol(DeclGroupSyntax.self) {
            if current.as(FunctionDeclSyntax.self)?.modifiers.isStatic == true { return true }
            node = current.parent
        }
        return false
    }
}

extension DeclModifierListSyntax {
    /// Whether they make a member one of the type itself.
    var isStatic: Bool { contains { [.keyword(.static), .keyword(.class)].contains($0.name.tokenKind) } }
}
