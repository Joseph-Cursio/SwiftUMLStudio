/// Tells which properties are the two sides of one relationship, as SwiftData does, and draws each
/// relationship once (#341).
///
/// `@Relationship(inverse:)` on either side says it. Without it, SwiftData looks for the inverse itself. What it
/// takes isn't documented, so `isInferred` is from comparing with the schemas that it makes of random models.
/// With several models it can also depend on the order in which a schema lists them, which isn't known here.
struct ERRelationshipPairs {
    private let properties: [ERRelationshipProperty]
    /// The other side of each property that has one, both by their indices. A property can be its own.
    private var partners: [Int: Int] = [:]

    init(_ properties: [ERRelationshipProperty]) {
        self.properties = properties
        for index in properties.indices {
            guard let inverse = namedInverse(of: index), partners[index] == nil, partners[inverse] == nil else {
                continue
            }
            join(index, inverse)
        }
        let byEnds = Dictionary(grouping: properties.indices) { [properties[$0].owner, properties[$0].target] }
        let naming = Set(properties.filter { $0.inverseName != nil }.map(\.owner))
        for index in properties.indices where partners[index] == nil {
            let property = properties[index]
            guard !naming.contains(property.target),
                  let others = byEnds[[property.target, property.owner]], others.count == 1, let other = others.first,
                  partners[other] == nil,
                  isInferred(other, for: index, among: byEnds[[property.owner, property.target]] ?? []) else {
                continue
            }
            join(index, other)
        }
    }

    /// Whether SwiftData takes `other`, the only property from the target back, as the inverse of the property
    /// at `index`. It has to be optional, and the property the only one of `siblings`, those between the same
    /// models, that can have an inverse: one that must have a value, or has `inverse: nil`, can't.
    private func isInferred(_ other: Int, for index: Int, among siblings: [Int]) -> Bool {
        let canHaveInverse = siblings.filter {
            properties[$0].end.cardinality != .exactlyOne && properties[$0].inverse != .absent
        }
        return canHaveInverse == [index] && properties[other].end.isOptional
            && properties[index].inverse == .unwritten && properties[other].inverse == .unwritten
    }

    private mutating func join(_ index: Int, _ other: Int) {
        partners[index] = other
        partners[other] = index
    }

    private func namedInverse(of index: Int) -> Int? {
        let property = properties[index]
        return property.inverseName.flatMap { inverse in
            properties.firstIndex {
                $0.owner == property.target && $0.name == inverse && $0.target == property.owner
            }
        }
    }

    // MARK: - Relationships

    var relationships: [ERRelationship] {
        properties.indices.filter(isDrawn).map { index in
            let property = properties[index]
            let inverse = (partners[index] ?? namedInverse(of: index)).map { properties[$0] }
            return ERRelationship(
                from: property.owner.last ?? "",
                toEntity: property.target.last ?? "",
                fromCardinality: inverse?.end.cardinality ?? Self.assumedInverse(of: property.end.cardinality),
                toCardinality: property.end.cardinality,
                label: property.name,
                inverseLabel: property.inverseName ?? inverse?.name
            )
        }
    }

    /// Of two sides, the one that names the other is drawn, or else the one with `@Relationship`, or the first.
    private func isDrawn(_ index: Int) -> Bool {
        guard let other = partners[index], other != index else { return true }
        let rank = rank(of: properties[index]), otherRank = self.rank(of: properties[other])
        return rank == otherRank ? index < other : rank > otherRank
    }

    private func rank(of property: ERRelationshipProperty) -> Int {
        property.inverseName != nil ? 2 : property.isExplicit ? 1 : 0
    }

    /// How many hold what a property without an inverse holds. The source doesn't say.
    private static func assumedInverse(of cardinality: ERCardinality) -> ERCardinality {
        switch cardinality {
        case .zeroOrMany, .oneOrMany: .exactlyOne
        case .zeroOrOne, .exactlyOne: .zeroOrMany
        }
    }
}
