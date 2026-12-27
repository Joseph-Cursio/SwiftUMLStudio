/// The bodies of a graph, as its calls are matched to them.
struct CallBodies {
    private var byIdentifier: [String: CallBody] = [:]
    /// Those that can be named from outside a body, by the whole name of their type and their own.
    private var byWholePath: [String: [CallBody]] = [:]
    private var byName: [String: [CallBody]] = [:]

    init(_ bodies: [CallBody]) {
        for body in bodies {
            byIdentifier[body.identifier] = byIdentifier[body.identifier] ?? body
            byName["\(body.type).\(body.method)", default: []].append(body)
            if body.isNameable { byWholePath["\(body.wholePath).\(body.method)", default: []].append(body) }
        }
    }

    /// The bodies a resolved call can reach: the function local to a body it names, or else the
    /// methods of its name in the type it calls into, and of those the overloads its argument
    /// labels fit.
    ///
    /// A bare call, or one to `self` or `Self`, reaches the methods of the type around it. A type it
    /// names can be one that `calleePaths` doesn't know, so that call reaches the first of them with
    /// such a method, and the methods of each type filed under the name it has for it. A same-named
    /// type's can be among those (#304).
    func reached(by edge: CallEdge) -> [CallBody] {
        if let local = edge.calleeBody { return byIdentifier[local].map { [$0] } ?? [] }
        guard let type = edge.calleeType else { return [] }
        let method = edge.calleeMethod.canonicalMemberIdentifier
        let named = byName["\(type).\(method)"] ?? []
        if let localType = edge.calleeLocalType {
            return CallParameter.narrowed(named.filter { $0.localType == localType }, to: edge.argumentLabels)
        }
        let found = edge.calleePaths.lazy.compactMap { byWholePath["\($0).\(method)"] }.first ?? []
        // With no overload that fits, the method is another type's, such as a superclass's. Only the
        // labels are compared, and with a trailing closure they aren't known, so any overload fits.
        if edge.isToSelf, !edge.isImplicitMember, found.contains(where: { $0.accepts(edge.argumentLabels) }) {
            return CallParameter.narrowed(found, to: edge.argumentLabels)
        }
        let reachable = named.filter(\.isNameable)
        let known = Set(reachable.map(\.identifier))
        return CallParameter.narrowed(
            reachable + found.filter { !known.contains($0.identifier) }, to: edge.argumentLabels
        )
    }

    /// `edge`, which an `await` covers, as asynchronous if every body it reaches is declared `async`.
    /// It is synchronous if none is and it stays in its type: a call into an actor from outside is
    /// asynchronous without being declared so. Otherwise, as for overloads of both kinds, it is left
    /// as the syntax has it (#338).
    func declared(_ edge: CallEdge) -> CallEdge {
        let reached = reached(by: edge)
        guard !reached.isEmpty else { return edge }
        var edge = edge
        if reached.allSatisfy(\.isAsync) {
            edge.isAsync = true
        } else if !reached.contains(where: \.isAsync), edge.calleeType == edge.callerType {
            edge.isAsync = false
        }
        return edge
    }
}
