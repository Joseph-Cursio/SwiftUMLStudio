import Foundation
import SwiftSyntax

/// Raw property shape captured during the first SwiftSyntax pass over a
/// `@Model` class. We can't classify a property as "attribute" vs
/// "relationship" until we know every `@Model` class name in the file, so
/// we hold the raw info and defer classification to `buildModel()`.
private struct ERCandidateProperty {
    let name: String
    /// `nil` if the source doesn't tell it.
    let rawType: String?
    let isExplicitRelationship: Bool
    let inverseProperty: String?
    let isUnique: Bool
    let isTransient: Bool
}

/// Sentinel for the presence of a `@Relationship` attribute, along with the
/// inverse property name if it was declared.
private struct ERRelationshipAttributeInfo {
    let inverseProperty: String?
}

/// Walks a parsed Swift source file and extracts an `ERModel` built from
/// SwiftData `@Model` classes.
///
/// Heuristic (M1, single-file):
/// * An entity is any `class` carrying an `@Model` attribute.
/// * Only stored instance properties are read, as SwiftData stores only those: a `static` or
///   `class` property, or a computed one, is skipped (#140).
/// * A `@Transient` property is never a relationship or a key, whatever its type or its other
///   attributes, since SwiftData stores nothing for it. It is drawn as a transient column (#140).
/// * The type of a property that has no written one is told from its initial value. If that doesn't tell
///   it, the property is drawn as `Any`, not left out (#340).
/// * Members and attributes inside `#if` are read in every clause. A property declared in more
///   than one clause is one property, and the first clause's declaration wins (#135).
/// * A property becomes a relationship if either (a) it carries an explicit
///   `@Relationship` attribute or (b) its (unwrapped) type name matches
///   another `@Model` class seen in the same file.
/// * Relationship cardinality is inferred from the declarer's property type:
///   `[T]` / `Set<T>` → zero-or-many, `T?` → zero-or-one, `T` → exactly-one.
///   The *other* endpoint's cardinality is defaulted (one-per-many for to-one
///   properties, exactly-one for to-many) and resolved against real inverses
///   in a follow-up commit.
/// * When two properties declare the same edge from opposite sides (e.g.,
///   `Author.books` with an explicit inverse and `Book.author` without one),
///   the explicit side wins and the implicit side is dropped.
final class ERModelExtractor: SyntaxVisitor {

    // MARK: - Collected data

    private var entities: [(name: String, properties: [ERCandidateProperty])] = []

    private let initialValueType: InitialValueType

    private init(in file: SourceFileSyntax) {
        initialValueType = InitialValueType(types: DeclaredTypes(in: file))
        super.init(viewMode: .sourceAccurate)
    }

    // MARK: - Type declarations

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        // A class can have models inside it, whether it is one or not (#340).
        guard Self.hasModelAttribute(node.attributes) else { return .visitChildren }
        var properties: [ERCandidateProperty] = []
        for decl in node.memberBlock.members.declarationsInEveryClause {
            guard let varDecl = decl.as(VariableDeclSyntax.self) else { continue }
            for property in self.properties(of: varDecl) {
                guard let known = properties.firstIndex(where: { $0.name == property.name }) else {
                    properties.append(property)
                    continue
                }
                // Another clause of an `#if` can tell the type that the first one doesn't.
                if properties[known].rawType == nil { properties[known] = property }
            }
        }
        entities.append((name: node.name.canonicalName, properties: properties))
        return .visitChildren
    }

    // MARK: - Property collection

    private func properties(of varDecl: VariableDeclSyntax) -> [ERCandidateProperty] {
        guard !varDecl.modifiers.contains(where: {
            $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class)
        }) else { return [] }
        let relInfo = Self.parseRelationshipAttribute(varDecl.attributes)
        let isUnique = Self.hasUniqueOption(varDecl.attributes)
        let isTransient = Self.hasAttribute(varDecl.attributes, named: "Transient")

        return varDecl.bindings.compactMap { binding in
            guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self), Self.isStored(binding) else {
                return nil
            }
            return ERCandidateProperty(
                name: pattern.identifier.canonicalName,
                rawType: binding.typeAnnotation?.type.canonicalDescription
                    ?? (binding.initializer?.value).flatMap(initialValueType.name(of:)),
                isExplicitRelationship: relInfo != nil,
                inverseProperty: relInfo?.inverseProperty,
                isUnique: isUnique,
                isTransient: isTransient
            )
        }
    }

    /// Whether `binding` has storage: it has no accessors, or only `willSet` / `didSet`. The
    /// `{ … }` getter shorthand, or a list with `get`, `set`, `_read` or `_modify`, is computed.
    /// A closure initializer, `= { 1 }`, is not an accessor block, so it does not count.
    private static func isStored(_ binding: PatternBindingSyntax) -> Bool {
        switch binding.accessorBlock?.accessors {
        case nil:
            return true

        case .getter:
            return false

        case .accessors(let accessors):
            return accessors.allSatisfy {
                $0.accessorSpecifier.tokenKind == .keyword(.willSet)
                    || $0.accessorSpecifier.tokenKind == .keyword(.didSet)
            }
        }
    }

    // MARK: - Attribute helpers

    /// Whether the class carries SwiftData's `@Model`, written `@Model` or `@SwiftData.Model`
    /// (#134). Only the class's own attribute is read with its module: SwiftData's `@Model` does
    /// not read a member's `@SwiftData.Attribute`, `@SwiftData.Transient` or
    /// `@SwiftData.Relationship`, so neither does this extractor. A `Model` from any other module
    /// is not SwiftData's.
    static func hasModelAttribute(_ attributes: AttributeListSyntax) -> Bool {
        attributes.attributesInEveryClause.contains { $0.attributeName.names("Model", bareOrIn: "SwiftData") }
    }

    static func hasAttribute(
        _ attributes: AttributeListSyntax, named name: String
    ) -> Bool {
        !firstAttributes(named: name, in: attributes).isEmpty
    }

    /// The first attribute named `name`, as `@Model` reads only the first (#140), under each
    /// choice of `#if` clauses (#135). Without `#if` there is at most one.
    private static func firstAttributes(
        named name: String, in attributes: AttributeListSyntax
    ) -> [AttributeSyntax] {
        attributes.firstAttributesInEveryClause { $0.attributeName.canonicalDescription == name }
    }

    /// The arguments an attribute is written with, as `(.unique, originalName: "c")`.
    private static func arguments(of attribute: AttributeSyntax) -> LabeledExprListSyntax {
        guard case .argumentList(let arguments) = attribute.arguments else { return [] }
        return arguments
    }

    /// Whether `@Attribute` lists `.unique` among its options, which are its unlabeled arguments.
    /// They are read from the syntax, not searched for as text, so a comment or a string that
    /// mentions `.unique`, or a labeled argument such as `originalName: Legacy.unique`, does not
    /// count (#128).
    /// Under `#if`, it is unique when the first `@Attribute` of any clause lists it.
    private static func hasUniqueOption(_ attributes: AttributeListSyntax) -> Bool {
        firstAttributes(named: "Attribute", in: attributes).contains { attribute in
            arguments(of: attribute).contains { argument in
                argument.label == nil
                    && argument.expression.as(MemberAccessExprSyntax.self)?.declName.baseName.canonicalName == "unique"
            }
        }
    }

    /// Whether the property carries `@Relationship`, and the inverse it names if so. Under `#if`,
    /// the inverse is the first that any clause's first `@Relationship` names.
    private static func parseRelationshipAttribute(
        _ attributes: AttributeListSyntax
    ) -> ERRelationshipAttributeInfo? {
        let relationships = firstAttributes(named: "Relationship", in: attributes)
        guard !relationships.isEmpty else { return nil }
        return ERRelationshipAttributeInfo(inverseProperty: relationships.lazy.compactMap(inverseProperty(of:)).first)
    }

    /// The property an `inverse:` key path ends at: `author` for `\Book.author`, also written
    /// `(\Book.author)` or `\Book.author as AnyKeyPath`. It is read from the key path's syntax, so
    /// a comment beside the argument cannot hide or fake one (#128), and the name is read as the
    /// declared label is: `\Book.`author`` names `var author`, and `\Book.`default`` keeps its
    /// backticks, as `var `default`` does (#123). So does `\Book.default`, the same property written
    /// without the backticks a keyword needs only where it is declared (#130).
    private static func inverseProperty(of attribute: AttributeSyntax) -> String? {
        guard let inverse = arguments(of: attribute).first(where: { $0.label?.canonicalName == "inverse" }),
              let keyPath = firstKeyPath(in: Syntax(inverse.expression)) else { return nil }
        for component in keyPath.components.reversed() {
            if case .property(let property) = component.component {
                return property.declName.baseName.memberReferenceName
            }
        }
        return nil
    }

    /// `syntax` if it is a key path, or else the first key path inside it.
    private static func firstKeyPath(in syntax: Syntax) -> KeyPathExprSyntax? {
        if let keyPath = syntax.as(KeyPathExprSyntax.self) { return keyPath }
        return syntax.children(viewMode: .sourceAccurate).lazy.compactMap(firstKeyPath(in:)).first
    }

    // MARK: - Post-walk construction

    /// Resolve the collected raw data into an `ERModel`.
    private func buildModel() -> ERModel {
        let modelNames = Set(entities.map(\.name))

        var eroEntities: [EREntity] = []
        var explicit: [ERRelationship] = []
        var implicit: [ERRelationship] = []

        for (entityName, properties) in entities {
            var attributes: [ERAttribute] = []
            for property in properties {
                guard !property.isTransient, let rawType = property.rawType else {
                    attributes.append(Self.attribute(from: property))
                    continue
                }
                let (targetType, cardinality) = Self.unwrapRelationshipType(rawType)

                if property.isExplicitRelationship {
                    explicit.append(Self.relationship(
                        from: entityName, toEntity: targetType,
                        toCardinality: cardinality, property: property
                    ))
                } else if modelNames.contains(targetType) {
                    implicit.append(Self.relationship(
                        from: entityName, toEntity: targetType,
                        toCardinality: cardinality, property: property
                    ))
                } else {
                    attributes.append(Self.attribute(from: property))
                }
            }
            eroEntities.append(EREntity(name: entityName, attributes: attributes))
        }

        let deduped = Self.dedupe(explicit: explicit, implicit: implicit)
        return ERModel(entities: eroEntities, relationships: deduped)
    }

    private static func attribute(from property: ERCandidateProperty) -> ERAttribute {
        // A GRDB column with no written type is `Any` too.
        let rawType = property.rawType ?? "Any"
        let isOptional = rawType.hasSuffix("?")
        let trimmedType = isOptional ? String(rawType.dropLast()) : rawType
        // Nothing is stored for a @Transient property, so no option or name makes it a key.
        let isUnique = property.isUnique && !property.isTransient
        let isPrimaryKey = !property.isTransient && (isUnique || property.name == "id")
        return ERAttribute(
            name: property.name,
            type: trimmedType,
            isOptional: isOptional,
            isPrimaryKey: isPrimaryKey,
            isUnique: isUnique,
            isTransient: property.isTransient
        )
    }

    private static func relationship(
        from: String,
        toEntity: String,
        toCardinality: ERCardinality,
        property: ERCandidateProperty
    ) -> ERRelationship {
        let fromCardinality: ERCardinality
        switch toCardinality {
        case .zeroOrMany, .oneOrMany:
            fromCardinality = .exactlyOne

        case .zeroOrOne, .exactlyOne:
            fromCardinality = .zeroOrMany
        }
        return ERRelationship(
            from: from,
            toEntity: toEntity,
            fromCardinality: fromCardinality,
            toCardinality: toCardinality,
            label: property.name,
            inverseLabel: property.inverseProperty
        )
    }

    /// Unwrap a property's raw type string into (targetTypeName, cardinality).
    ///
    /// Recognizes `[T]`, `Array<T>`, `Set<T>` as to-many; `T?` / `Optional<T>`
    /// as optional to-one; bare `T` as required to-one. Generics deeper than
    /// one level (`[[T]]`, `Set<Array<T>>`) collapse to the innermost element
    /// with to-many cardinality.
    static func unwrapRelationshipType(_ raw: String) -> (String, ERCardinality) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for wrapper in relationshipWrappers
        where trimmed.hasPrefix(wrapper.open) && trimmed.hasSuffix(wrapper.close) {
            let inner = String(trimmed.dropFirst(wrapper.open.count).dropLast(wrapper.close.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let (innerType, _) = unwrapRelationshipType(inner)
            return (innerType, wrapper.cardinality)
        }
        if trimmed.hasSuffix("?") {
            let inner = String(trimmed.dropLast())
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (inner, .zeroOrOne)
        }
        return (trimmed, .exactlyOne)
    }

    /// The collection and optional spellings `unwrapRelationshipType` looks through, each with
    /// the cardinality it gives the relationship. `T?` is not here: it has no opening part.
    private static let relationshipWrappers: [RelationshipWrapper] = [
        RelationshipWrapper(open: "[", close: "]", cardinality: .zeroOrMany),
        RelationshipWrapper(open: "Array<", close: ">", cardinality: .zeroOrMany),
        RelationshipWrapper(open: "Set<", close: ">", cardinality: .zeroOrMany),
        RelationshipWrapper(open: "Optional<", close: ">", cardinality: .zeroOrOne),
    ]

    private struct RelationshipWrapper {
        let open: String
        let close: String
        let cardinality: ERCardinality
    }

    /// Drop implicit relationships whose reverse direction is already covered
    /// by an explicit `@Relationship` declaration.
    private static func dedupe(
        explicit: [ERRelationship],
        implicit: [ERRelationship]
    ) -> [ERRelationship] {
        var result = explicit
        for candidate in implicit {
            let covered = explicit.contains { explicit in
                explicit.from == candidate.toEntity
                    && explicit.toEntity == candidate.from
                    && (explicit.inverseLabel == candidate.label
                        || explicit.label == candidate.inverseLabel)
            }
            if !covered {
                result.append(candidate)
            }
        }
        return result
    }

    // MARK: - Static factory

    /// Parse `source` and extract an `ERModel` containing every `@Model` class
    /// discovered in the file, read from `file` when there is one.
    static func extract(from source: String, file: URL? = nil) -> ERModel {
        ParsingStack.run {
            let sourceFile = ParsingStack.parse(source, file: file)
            let extractor = ERModelExtractor(in: sourceFile)
            extractor.walk(sourceFile)
            return extractor.buildModel()
        }
    }
}
