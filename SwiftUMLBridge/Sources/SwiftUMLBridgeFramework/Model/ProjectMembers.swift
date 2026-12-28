import Foundation

/// What the sources declare that a call can name, which tells what a bare name, a name with only a dot in
/// front and `Store.shared` mean (#336).
struct ProjectMembers: Sendable {
    private var shared = TypeDeclarations()
    /// What only the code of one file sees.
    private var files: [URL: TypeDeclarations] = [:]
    /// Those of the file whose calls are looked at.
    private var own = TypeDeclarations()
    private var functions: [String: [OutsideFunction]] = [:]

    init() {
        // Everything has a default.
    }

    init(merging files: [FileMembers]) {
        for one in files {
            shared.merge(one.shared)
            functions.merge(one.functions) { $0 + $1 }
            if let file = one.file { self.files[file] = one.own }
        }
    }

    // MARK: - Lookup

    /// What the type with the whole name `path` has, if the sources declare or extend it.
    func type(at path: String) -> TypeMembers? { own.types[path] ?? shared.types[path] }

    func typealiasTargets(at path: String) -> Set<TypeReference>? {
        own.typealiases[path] ?? shared.typealiases[path]
    }

    /// The members named `name` of `type`, and those of each of its supertypes that has any, nearest first.
    private func members(named name: String, of type: TypeReference) -> [[TypeMember]] {
        path(of: type).map(typeAndSupertypes)?.compactMap { self.type(at: $0)?.members[name] } ?? []
    }

    /// The names that Apple's frameworks give a type's shared instance, as in `FileManager.default`.
    private static let sharedInstances: Set<String> = ["shared", "`default`", "standard", "main", "current"]

    /// The type of `value`. Nil if the sources don't tell it, or it is a protocol: which type's method a
    /// call to one runs isn't told.
    func type(of value: ValueType) -> TypeReference? { type(of: value, seenFrom: nil, depth: 0) }

    /// `type(of:)`, for the value of a property of `owner`, which `Self` stands for.
    private func type(of value: ValueType, seenFrom owner: TypeReference?, depth: Int) -> TypeReference? {
        guard var type = followed(value.isSelf ? owner ?? value.type : value.type) else { return nil }
        for (index, name) in value.members.enumerated() {
            let properties = members(named: name, of: type).lazy
                .map { $0.filter { !$0.isCallable && $0.isStatic == (index == 0) } }.first { !$0.isEmpty } ?? []
            if properties.contains(where: { $0.value != nil || $0.isTypeWritten }) {
                // `static let first = Self.second` and the like can go round in a circle.
                guard depth < 5, !properties.contains(where: { $0.value?.isOptional == true }),
                      let told = self.type(of: properties, seenFrom: type, depth: depth + 1) else { return nil }
                // `Shop.Order.shared` is a `Shop.Order`, though its declaration says `Order`.
                if path(of: told) != path(of: type) || path(of: told) == nil { type = told }
            } else if index > 0 || !Self.sharedInstances.contains(name) {
                return nil
            }
        }
        if let whole = path(of: type) { return self.type(at: whole)?.isProtocol == true ? nil : type }
        return isPlaceholder(type) ? nil : type
    }

    /// The type that all of `properties` have, which are declared more than once, as in constrained extensions
    /// or under an `#if`. Nil if they differ.
    private func type(of properties: [TypeMember], seenFrom owner: TypeReference, depth: Int) -> TypeReference? {
        // Each different value once, as a chain of properties under an `#if` has ever more ways through it.
        let types = Set(properties.map(\.value)).map { value in
            value.flatMap { type(of: $0, seenFrom: owner, depth: depth) }
        }
        return Set(types.map { $0?.name }).count == 1 ? types[0] : nil
    }

    // MARK: - Calls

    /// `edge`, with the type that has the method it calls as the sources tell it. It is unresolved if no type
    /// has it, as with a closure and a function outside any type.
    func resolved(_ edge: CallEdge) -> CallEdge {
        // A function local to a body.
        guard edge.calleeBody == nil else { return edge }
        var seen = self
        seen.own = edge.file.flatMap { files[$0] } ?? TypeDeclarations()
        return seen.resolvedInFile(edge)
    }

    private func resolvedInFile(_ edge: CallEdge) -> CallEdge {
        var edge = edge
        switch edge.target {
        case .bare(let name): resolve(name, in: &edge)

        case let .member(name, type):
            if members(named: name, of: type).joined().contains(where: \.isCallable) { edge.call(name, of: type) }

        case .value(let value): edge.call(edge.calleeMethod, of: type(of: value))

        case let .typeOfProperty(name, isOwn):
            edge.call(edge.calleeMethod, of: typeOfProperty(name, isOwn: isOwn, seenFrom: edge))

        case nil: break
        }
        // `onSave()` for `var onSave: () -> Void` calls a closure.
        let called = members(named: edge.calleeMethod.canonicalMemberIdentifier, of: edge.callee).joined()
            // `Result.success(1)` isn't a call to the closure in a value's property `success`.
            .filter { !edge.isOnType || $0.isStatic }
        let isClosure = !called.isEmpty && !called.contains(where: \.isCallable)
        if !edge.isUnresolved, isClosure || isPlaceholder(edge.callee) { edge.call(edge.calleeMethod, of: nil) }
        return edge
    }

    /// Looks `name` up as Swift does: in the type around the call, in those around that, and then outside.
    private func resolve(_ name: String, in edge: inout CallEdge) {
        for (index, type) in edge.typesAround.enumerated() {
            // Only what is the outer type's own can be called without an instance.
            // Nor can a value's closure in a static method.
            let found = members(named: name, of: type).joined()
                .filter { $0.isStatic || index == 0 && (!edge.isOnType || $0.isCallable) }
            guard !found.isEmpty else { continue }
            edge.call(name, of: found.contains(where: \.isCallable) ? type : nil)
            return
        }
        // `Mailer()` is of a type, unless only a function has the name.
        let isType = edge.calleeMethod != name
        if isType, path(of: edge.callee) != nil { return }
        let isOutside = functions[name]?.contains { $0.canBeCalled(by: edge) } == true
            || SwiftFunctions.contains(name, passed: edge.overload?.arguments, in: edge.typesAround.first?.name)
        if isOutside || isType && isPlaceholder(edge.callee) { edge.call(name, of: nil) }
    }

    /// The type of the property named `name` that `edge`'s code sees, or of its own one, as in `self.state`.
    private func typeOfProperty(_ name: String, isOwn: Bool, seenFrom edge: CallEdge) -> TypeReference? {
        for (index, type) in edge.typesAround.prefix(isOwn ? 1 : .max).enumerated() {
            let found = members(named: name, of: type).lazy
                .map { $0.filter { !$0.isCallable && (index == 0 || $0.isStatic) } }.first { !$0.isEmpty }
            guard let found else { continue }
            if edge.calleeMethod == "some", found.contains(where: { $0.value?.isOptional == true }) { return .optional }
            return self.type(of: found, seenFrom: type, depth: 0)
        }
        return nil
    }
}

private extension CallEdge {
    var callee: TypeReference { TypeReference(name: calleeType ?? "", paths: calleePaths) }

    /// Makes it a call to `method` of `type`, or an unresolved one.
    mutating func call(_ method: String, of type: TypeReference?) {
        if type?.name != calleeType { calleeLocalType = nil }
        calleeMethod = method
        calleeType = type?.name
        calleePaths = type?.paths ?? []
        isUnresolved = type == nil
        isToSelf = type != nil && type == typesAround.first
    }
}
