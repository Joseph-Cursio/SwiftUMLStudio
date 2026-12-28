/// What a type's name means.
extension ProjectMembers {
    /// The whole name of `type`, if the sources declare or extend it. It isn't one if a generic parameter comes
    /// first.
    func path(of type: TypeReference) -> String? {
        let first = type.paths.first { self.type(at: $0) != nil || isPlaceholder($0) }
        return first.flatMap { self.type(at: $0) == nil ? nil : $0 }
    }

    /// The type at `path` and all that it inherits from, nearest first. One that no source has is there by its
    /// name.
    func typeAndSupertypes(of path: String) -> [String] {
        var paths = [path]
        var next = 0
        while next < paths.count {
            for supertype in type(at: paths[next])?.supertypes ?? [] {
                let found = supertype.paths.first { type(at: $0) != nil } ?? supertype.name
                if !paths.contains(found) { paths.append(found) }
            }
            next += 1
        }
        return paths
    }

    /// The type that `type` stands for, if it is a typealias that wasn't followed where it is written, as one in a
    /// type isn't. Nil for one of an optional, or of something that has no name, such as a protocol composition.
    ///
    /// A type or typealias that a type around inherits comes before those further out.
    func followed(_ type: TypeReference, depth: Int = 0) -> TypeReference? {
        for path in type.paths {
            if self.type(at: path) != nil { return type }
            if let targets = typealiasTargets(at: path) { return followed(targets, depth: depth) }
            if isPlaceholder(path) { return type }
            guard let inherited = inherited(path) else { continue }
            if let targets = typealiasTargets(at: inherited) { return followed(targets, depth: depth) }
            return TypeReference(name: type.name, paths: [inherited])
        }
        return type
    }

    private func followed(_ targets: Set<TypeReference>, depth: Int) -> TypeReference? {
        // Under an `#if`, it can stand for several.
        guard targets.count == 1, let target = targets.first, target.name != "Optional", depth < 5 else { return nil }
        return followed(target, depth: depth + 1)
    }

    /// The whole name of the type or typealias that a supertype has, for `path` through the type that inherits it.
    private func inherited(_ path: String) -> String? {
        let parts = path.split(separator: ".")
        for index in parts.indices.dropFirst().reversed() {
            let rest = parts[index...].joined(separator: ".")
            let found = typeAndSupertypes(of: parts[..<index].joined(separator: ".")).lazy.dropFirst()
                .map { "\($0).\(rest)" }
                .first { type(at: $0) != nil || typealiasTargets(at: $0) != nil }
            if let found { return found }
        }
        return nil
    }

    // MARK: - Names that stand for any type

    /// Whether `type` is a generic parameter or an associated type, as `Item` in `struct Box<Item>`.
    func isPlaceholder(_ type: TypeReference) -> Bool { isPlaceholder(type, depth: 0) }

    private func isPlaceholder(_ type: TypeReference, depth: Int) -> Bool {
        let path = type.paths.first { self.type(at: $0) != nil || isPlaceholder($0, depth: depth) }
        return path.map { self.type(at: $0) == nil } == true
    }

    private func isPlaceholder(_ path: String, depth: Int = 0) -> Bool {
        let parts = path.split(separator: ".").map(String.init)
        return parts.indices.dropFirst().contains { index in
            if hasPlaceholder(parts[index], parts[..<index].joined(separator: ".")) { return true }
            // `typealias Item = Element`. Two can stand for each other in code that doesn't compile.
            let targets = typealiasTargets(at: parts[...index].joined(separator: ".")) ?? []
            return depth < 5 && targets.contains { isPlaceholder($0, depth: depth + 1) }
        }
    }

    /// Whether `owner` has a generic parameter or an associated type `name`. An extension of a protocol sees
    /// those of the protocols that it inherits from too. A type gives its own types for a protocol's.
    private func hasPlaceholder(_ name: String, _ owner: String) -> Bool {
        let owners = type(at: owner)?.isProtocol == true ? typeAndSupertypes(of: owner) : [owner]
        return owners.contains { owner in
            let type = type(at: owner)
            return type?.placeholders.contains(name) == true
                || type?.isDeclared != true && SwiftPlaceholders.contains(name, of: owner)
        }
    }
}
