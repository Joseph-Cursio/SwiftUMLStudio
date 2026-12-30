import SwiftSyntax

/// Which type a call goes to, as far as the call and the code around it tell.
extension CallGraphExtractor {
    struct Callee {
        /// Nil if it isn't told.
        var type: TypeReference?
        let method: String
        /// What the rest of the sources can tell more by.
        var target: CallTarget?
        /// Whether it is called on the type itself.
        var isOnType = false
    }

    /// The type that `call` goes to, and the method:
    ///
    /// - `log()`, `self.log()` and `Self.log()`: the type around it.
    /// - `Store.make()` and `Store().save()`: `Store`.
    /// - `Store()`: an initializer of `Store`.
    /// - `.failed(1)`: the type that is written for what it is given to.
    /// - `Store.shared.save()`: what `shared` is.
    ///
    /// None for a call to another value, such as a variable, a closure, or what another call gives.
    func callee(of call: FunctionCallExprSyntax) -> Callee {
        let called = call.calledExpression
        let bare = called.as(DeclReferenceExprSyntax.self)
        if let local = bare.flatMap({ localCallee($0, of: call) }) { return local }
        if let name = called.typeReferenceName { return initializer(of: name, in: called) }
        if let bare {
            let name = bare.baseName.canonicalName
            return Callee(
                type: typesAround.first, method: name, target: .bare(name), isOnType: call.isInStaticMethod
            )
        }
        guard let member = called.as(MemberAccessExprSyntax.self) else {
            return Callee(method: called.singleLineDescription)
        }
        let method = member.declName.baseName.canonicalName
        guard let base = member.base else { return implicitMember(method, of: call) }
        // `self.refresh()`, or `self().refresh()` through `callAsFunction`.
        let receiver = base.instantiatedType ?? base
        let isMade = base.instantiatedType != nil
        if receiver.isSelf {
            let isOnType = !isMade && (base.typeReferenceName != nil || call.isInStaticMethod)
            return Callee(type: typesAround.first, method: method, isOnType: isOnType)
        }
        // A type written as the receiver, or as what makes it, is named as an extension of it is
        // listed: `Foo<Int>.make()`, `Outer<Int>.Inner.make()`, `[Int].make()` and `Foo<Int>().run()`
        // call into `Foo`, `Outer.Inner`, `Array` and `Foo` (#66). Each name in it reads as Swift
        // reads it, so `` `Plain`.make() `` calls into `Plain` (#123).
        guard let path = memberPath(receiver) else { return Callee(method: method) }
        return callee(method, of: path, isOnType: !isMade && path.members.isEmpty)
    }

    /// What a name that the code around the call declares is: a closure, or a function.
    private func localCallee(_ name: DeclReferenceExprSyntax, of call: FunctionCallExprSyntax) -> Callee? {
        let method = name.baseName.canonicalName
        // `$0` is a closure's parameter.
        if case .dollarIdentifier = name.baseName.tokenKind { return Callee(method: method) }
        if declarations.declaration(of: name)?.isVariable == true || declarations.isUndecided(name) {
            return Callee(method: method)
        }
        return call.localFunction(named: method) == nil ? nil : Callee(type: typesAround.first, method: method)
    }

    private func initializer(of name: String, in called: ExprSyntax) -> Callee {
        var target: CallTarget?
        if let bare = called.as(DeclReferenceExprSyntax.self), !bare.baseName.isSelfType {
            target = .bare(bare.baseName.canonicalName)
        } else if let member = called.as(MemberAccessExprSyntax.self), let outer = member.base?.typeReferenceName {
            target = .member(member.declName.baseName.canonicalName, type(named: outer))
        }
        guard let made = valueType(named: name, at: called) else { return Callee(method: name) }
        return Callee(type: made.type, method: "init", target: target)
    }

    /// `method` of what `value` is. Without the rest of the sources, `Store.shared` is taken for a `Store`.
    private func callee(_ method: String, of value: ValueType, isOnType: Bool) -> Callee {
        guard !value.members.isEmpty else {
            let type = value.isOptional && method == "some" ? .optional : value.type
            return Callee(type: type, method: method, isOnType: isOnType)
        }
        return Callee(
            type: ProjectMembers().type(of: value), method: method, target: .value(value), isOnType: isOnType
        )
    }

    /// The callee of `.failed(1)`: a member of the type that is expected there.
    private func implicitMember(_ method: String, of call: FunctionCallExprSyntax) -> Callee {
        let untold = Callee(method: method)
        switch ExpectedType(of: call) {
        case .written(let type): return valueType(type).map { callee(method, of: $0, isOnType: true) } ?? untold

        case .assigned(let target):
            if target.isSelf { return Callee(type: typesAround.first, method: method, isOnType: true) }
            let bare = target.as(DeclReferenceExprSyntax.self)
            if let bare, let local = declarations.declaration(of: bare) {
                return valueType(ofVariable: local).map { callee(method, of: $0, isOnType: true) } ?? untold
            }
            guard let name = target.ownPropertyName, bare.map(declarations.isUndecided) != true else { return untold }
            return Callee(method: method, target: .typeOfProperty(name, isOwn: bare == nil), isOnType: true)

        case nil: return untold
        }
    }

    private func valueType(ofVariable declaration: Syntax) -> ValueType? {
        let parameter = declaration.as(FunctionParameterSyntax.self)?.type
            ?? declaration.as(ClosureParameterSyntax.self)?.type
        if let parameter { return valueType(parameter) }
        return declaration.parent?.as(PatternBindingSyntax.self).flatMap { valueType(of: $0) }
    }
}

private extension Syntax {
    /// Whether this declares a variable, a parameter or the like, and not a function or a type.
    var isVariable: Bool {
        isParameter || self.is(IdentifierPatternSyntax.self) || self.is(ClosureCaptureSyntax.self)
            || self.is(AccessorParametersSyntax.self) || self.is(AccessorDeclSyntax.self)
    }
}

private extension TokenSyntax {
    var isSelfType: Bool { expressionName == "Self" }
}
