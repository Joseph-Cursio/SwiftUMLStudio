/// A graph of static call edges extracted from Swift source.
public struct CallGraph: Sendable {
    /// All edges in the graph.
    public let edges: [CallEdge]

    /// The bodies the edges are written in, in the order the files were read and each is written,
    /// which a call is followed into (#235). Empty for a graph made with `init(edges:)`.
    let bodies: [CallBody]

    /// The names of types that no closure can be passed for (`ProjectTypeNames.closureless(in:)`).
    let closureless: Set<String>

    public init(edges: [CallEdge]) {
        self.init(edges: edges, bodies: [])
    }

    init(edges: [CallEdge], bodies: [CallBody], closureless: Set<String> = []) {
        self.edges = edges
        self.bodies = bodies
        self.closureless = closureless
    }

    /// Performs a depth-limited BFS from the given entry point and returns all traversed edges in order.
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
        breadthFirst(from: "\(entryType).\(entryMethod.canonicalMemberIdentifier)", maxDepth: maxDepth) { key in
            edges.filter { "\($0.callerType).\($0.callerMethod)" == key }.map { edge in
                // Expand resolved edges only
                let type = edge.isUnresolved ? nil : edge.calleeType
                return (edge, type.map { ["\($0).\(edge.calleeMethod.canonicalMemberIdentifier)"] } ?? [])
            }
        }
    }

    /// The edges reachable from `entry`, each followed into the bodies its call can reach
    /// (`CallBodies.reached(by:)`), not every body filed under the name it calls. Each is
    /// asynchronous or not as `CallBodies.declared(_:)` says.
    ///
    /// A type is named as the call that first reached the method names it, so the calls in
    /// `extension Shop.Order` come from `Order` if `Order`'s own body calls into it (#337).
    func traverse(from entry: CallBody, maxDepth: Int) -> [CallEdge] {
        var written: [String: [CallEdge]] = [:]
        for edge in edges {
            if let body = edge.callerBody { written[body, default: []].append(edge) }
        }
        let index = CallBodies(bodies, closureless: closureless)
        var reachedAs = [entry.identifier: (name: entry.type, path: entry.path)]
        return breadthFirst(from: entry.identifier, maxDepth: maxDepth) { caller in
            (written[caller] ?? []).map { edge in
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

    /// The edges reached from `start`, breadth first, to `maxDepth` calls deep. `outgoing` gives
    /// the edges of what a key names, each with the keys its call is followed to.
    private func breadthFirst(
        from start: String,
        maxDepth: Int,
        outgoing: (String) -> [(edge: CallEdge, callees: [String])]
    ) -> [CallEdge] {
        var result: [CallEdge] = []
        var visited = Set<String>()
        var queue: [(key: String, depth: Int)] = [(start, 0)]
        while !queue.isEmpty {
            let entry = queue.removeFirst()
            guard !visited.contains(entry.key), entry.depth < maxDepth else { continue }
            visited.insert(entry.key)
            for (edge, callees) in outgoing(entry.key) {
                result.append(edge)
                queue += callees.map { ($0, entry.depth + 1) }
            }
        }
        return result
    }
}
