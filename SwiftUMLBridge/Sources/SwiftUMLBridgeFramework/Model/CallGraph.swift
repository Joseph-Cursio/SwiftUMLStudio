/// A graph of static call edges extracted from Swift source.
public struct CallGraph: Sendable {
    /// All edges in the graph.
    public let edges: [CallEdge]

    /// The bodies the edges are written in, in the order the files were read and each is written,
    /// which a call is followed into (#235). Empty for a graph made with `init(edges:)`.
    let bodies: [CallBody]

    /// The names of types that no closure can be passed for (`ProjectTypeNames.closureless(in:)`).
    let closureless: Set<String>

    /// What the sources declare, which tells the type that some calls go to.
    let members: ProjectMembers

    public init(edges: [CallEdge]) {
        self.init(edges: edges, bodies: [])
    }

    init(
        edges: [CallEdge],
        bodies: [CallBody],
        closureless: Set<String> = [],
        members: ProjectMembers = ProjectMembers()
    ) {
        self.edges = edges
        self.bodies = bodies
        self.closureless = closureless
        self.members = members
    }

    /// The edges reachable from the given entry point, in the order the calls run: those of a method
    /// come right after the call that it is followed from.
    ///
    /// A call is followed into the method it names as Swift reads the name after a `.`, where a
    /// keyword needs no backticks: `self.default()` into `` func `default`() `` (#130). The edge
    /// keeps the name as the call writes it, for its label. Every edge filed under a name is
    /// followed, whichever body it is written in.
    ///
    /// - Parameters:
    ///   - entryType: The type containing the entry method.
    ///   - entryMethod: The entry method name.
    ///   - maxDepth: Maximum call depth to traverse (default: 3).
    /// - Returns: Ordered list of `CallEdge` values reachable from the entry point.
    public func traverse(from entryType: String, entryMethod: String, maxDepth: Int) -> [CallEdge] {
        inRunningOrder(from: "\(entryType).\(entryMethod.canonicalMemberIdentifier)", maxDepth: maxDepth) { key in
            edges.filter { "\($0.callerType).\($0.callerMethod)" == key }.map { edge in
                // Expand resolved edges only
                let type = edge.isUnresolved ? nil : edge.calleeType
                return (edge, type.map { ["\($0).\(edge.calleeMethod.canonicalMemberIdentifier)"] } ?? [])
            }
        }
    }

    /// The edges reachable from `entry`, each followed into the bodies its call can reach
    /// (`CallBodies.reached(by:)`), not every body filed under the name it calls. Each is
    /// asynchronous or not as `CallBodies.declared(_:)` says, and goes to the type that
    /// `ProjectMembers.resolved(_:)` says.
    ///
    /// A type is named as the call that the method is followed from names it, so the calls in
    /// `extension Shop.Order` come from `Order` if `Order`'s own body calls into it (#337).
    func traverse(from entry: CallBody, maxDepth: Int) -> [CallEdge] {
        var written: [String: [CallEdge]] = [:]
        for edge in edges {
            if let body = edge.callerBody { written[body, default: []].append(edge) }
        }
        let index = CallBodies(bodies, closureless: closureless)
        var reachedAs = [entry.identifier: (name: entry.type, path: entry.path)]
        return inRunningOrder(from: entry.identifier, maxDepth: maxDepth) { caller in
            (written[caller] ?? []).map { call in
                let edge = members.resolved(call)
                var drawn = edge.isAsyncIfDeclared ? index.declared(edge) : edge
                // Not the calls of a type local to the method, which has a name of its own.
                if let type = reachedAs[caller], type.path == edge.callerPath {
                    drawn.callerType = type.name
                    if drawn.isToSelf { drawn.calleeType = type.name }
                }
                let callees = edge.isUnresolved ? [] : index.reached(by: edge)
                for body in callees where reachedAs[body.identifier] == nil {
                    // A call to `self` can end in a same-named type (`reached(by:)`), which isn't it.
                    let isAnother = edge.isToSelf && !edge.calleePaths.contains(body.wholePath)
                    reachedAs[body.identifier] = (isAnother ? body.type : drawn.calleeType ?? body.type, body.path)
                }
                return (drawn, callees.map(\.identifier))
            }
        }
    }

    /// The edges reached from `start`, to `maxDepth` calls deep, in the order they run: those of a
    /// method come right after the call that it is followed from (#339). `outgoing` gives the edges
    /// of what a key names, in that order too, each with the keys its call is followed to.
    ///
    /// A method is followed once, from the first of the calls to it that are nearest to `start`. An
    /// earlier call that is deeper isn't chosen, as less of the method would be within `maxDepth`.
    private func inRunningOrder(
        from start: String,
        maxDepth: Int,
        outgoing: (String) -> [(edge: CallEdge, callees: [String])]
    ) -> [CallEdge] {
        var calls: [String: [(edge: CallEdge, followed: [String])]] = [:]
        var found: Set<String> = [start]
        var level = [start]
        var depth = 0
        while !level.isEmpty, depth < maxDepth {
            var next: [String] = []
            for key in level {
                calls[key] = outgoing(key).map { edge, callees in
                    let followed = callees.filter { found.insert($0).inserted }
                    next += followed
                    return (edge, followed)
                }
            }
            level = next
            depth += 1
        }
        // Not recursive, as a chain of calls can be longer than the stack has room for.
        var drawn: [CallEdge] = []
        var waiting = [calls[start, default: []][...]]
        while var rest = waiting.popLast() {
            guard let call = rest.popFirst() else { continue }
            drawn.append(call.edge)
            waiting.append(rest)
            waiting += call.followed.reversed().map { calls[$0, default: []][...] }
        }
        return drawn
    }
}
