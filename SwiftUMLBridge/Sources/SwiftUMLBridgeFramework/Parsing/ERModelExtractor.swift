import Foundation
import SwiftSyntax

/// Reads an `ERModel` from the SwiftData `@Model` classes of a project.
///
/// * An entity is any `class` carrying an `@Model` attribute, also one inside another type (#340).
/// * Only stored instance properties are read, as SwiftData stores only those: a `static` or
///   `class` property, or a computed one, is skipped (#140).
/// * A `@Transient` property is never a relationship or a key, whatever its type or its other
///   attributes, since SwiftData stores nothing for it. It is drawn as a transient column (#140).
/// * The type of a property that has no written one is told from its initial value. If that doesn't tell
///   it, the property is drawn as `Any`, not left out (#340).
/// * Members and attributes inside `#if` are read in every clause. A property declared in more
///   than one clause is one property, and the first clause that tells its type wins (#135).
/// * A property is a relationship if it has `@Relationship`, or if its type is an `@Model` class of any of
///   the files. The name is looked up as Swift does it, through typealiases too (#341): see `ERModelLookup`.
/// * `ERRelationshipPairs` tells which two properties are one relationship.
struct ERModelExtractor {
    /// A stored property as it is declared, in the first clause of an `#if` that tells its type.
    private struct StoredProperty {
        let name: String
        let binding: PatternBindingSyntax
        let attributes: AttributeListSyntax
        /// `nil` if the source doesn't tell it.
        let type: TypeSyntax?
    }

    private let lookup: ERModelLookup
    private let initialValueType: InitialValueType
    private let index: Int
    private let models: ERModelLookup.Models

    private init(_ index: Int, lookup: ERModelLookup, models: ERModelLookup.Models) {
        self.index = index
        self.lookup = lookup
        self.models = models
        initialValueType = InitialValueType(types: lookup.types)
    }

    // MARK: - Files

    /// The `@Model` classes in `source`.
    static func extract(from source: String) -> ERModel {
        ParsingStack.run { model(of: [ERModelFile(source, at: nil)]) }
    }

    /// The `@Model` classes in `files`, which can have relationships to those in another file (#341).
    ///
    /// Each file is read in a run of its own, as a run only looks when it starts whether the caller is
    /// cancelled. In a single one, a cancelled caller would wait for all files (#236).
    static func extract(from files: [URL]) -> ERModel {
        let read = files.compactMap { url in
            (try? String(contentsOf: url, encoding: .utf8)).map { source in
                ParsingStack.run { ERModelFile(source, at: url) }
            }
        }
        return ParsingStack.run { model(of: read) }
    }

    private static func model(of files: [ERModelFile]) -> ERModel {
        let known = ERTypeIndex(files)
        let withModels = files.indices.filter { !files[$0].models.isEmpty }
        let lookups = withModels.map { ERModelLookup(for: $0, in: known) }
        let paths = zip(withModels, lookups).map { position, found in
            (position, files[position].models.compactMap { found.types.path(around: $0.memberBlock) })
        }
        let allModels = ERModelLookup.Models(paths: Dictionary(uniqueKeysWithValues: paths), files: files)
        return model(of: zip(withModels, lookups).map { Self($0, lookup: $1, models: allModels) })
    }

    // MARK: - Models

    private static func model(of extractors: [Self]) -> ERModel {
        var order: [DeclaredTypes.Path] = []
        var attributes: [DeclaredTypes.Path: [ERAttribute]] = [:]
        var known: [DeclaredTypes.Path: Set<String>] = [:]
        var relationships: [ERRelationshipProperty] = []
        for extractor in extractors {
            var ofFile: [ERRelationshipProperty] = []
            for model in extractor.models.files[extractor.index].models {
                guard let path = extractor.lookup.types.path(around: model.memberBlock) else { continue }
                let read = extractor.read(model, at: path)
                // One with the same name in another target or clause is the same entity, drawn as the first is.
                if attributes[path] == nil {
                    order.append(path)
                    attributes[path] = read.attributes
                }
                ofFile += read.relationships.filter { known[path, default: []].insert($0.name).inserted }
            }
            // Those with @Relationship are drawn first.
            relationships += ofFile.filter(\.isExplicit) + ofFile.filter { !$0.isExplicit }
        }
        return ERModel(
            entities: order.map { EREntity(name: $0.last ?? "", attributes: attributes[$0] ?? []) },
            relationships: ERRelationshipPairs(relationships).relationships
        )
    }

    private func read(
        _ model: ClassDeclSyntax, at path: DeclaredTypes.Path
    ) -> (attributes: [ERAttribute], relationships: [ERRelationshipProperty]) {
        var attributes: [ERAttribute] = []
        var relationships: [ERRelationshipProperty] = []
        for property in storedProperties(of: model) {
            let isTransient = Self.hasAttribute(property.attributes, named: "Transient")
            let inverse = Self.inverse(in: property.attributes)
            if !isTransient, let end = property.type.map(ERRelationshipEnd.init(of:)),
               let (target, holding) = target(of: end, seenFrom: property.binding, isExplicit: inverse != nil) {
                relationships.append(ERRelationshipProperty(
                    owner: path, name: property.name, target: target, end: holding,
                    isExplicit: inverse != nil, inverse: inverse ?? .unwritten
                ))
            } else {
                attributes.append(Self.attribute(
                    // A GRDB column with no written type is `Any` too.
                    named: property.name, type: property.type?.canonicalDescription ?? "Any",
                    isUnique: Self.hasUniqueOption(property.attributes), isTransient: isTransient
                ))
            }
        }
        return (attributes, relationships)
    }

    private func storedProperties(of model: ClassDeclSyntax) -> [StoredProperty] {
        var properties: [StoredProperty] = []
        for decl in model.memberBlock.members.declarationsInEveryClause {
            guard let varDecl = decl.as(VariableDeclSyntax.self), !Self.isStatic(varDecl) else { continue }
            for binding in varDecl.bindings {
                guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.canonicalName,
                      Self.isStored(binding) else { continue }
                let property = StoredProperty(
                    name: name, binding: binding, attributes: varDecl.attributes,
                    type: binding.typeAnnotation?.type ?? (binding.initializer?.value).flatMap(typeTold(by:))
                )
                guard let known = properties.firstIndex(where: { $0.name == name }) else {
                    properties.append(property)
                    continue
                }
                // Another clause of an `#if` can tell the type that the first one doesn't.
                if properties[known].type == nil { properties[known] = property }
            }
        }
        return properties
    }

    private func typeTold(by value: ExprSyntax) -> TypeSyntax? {
        initialValueType.name(of: value).map { TypeSyntax(stringLiteral: $0) }
    }

    private static func attribute(named name: String, type: String, isUnique: Bool, isTransient: Bool) -> ERAttribute {
        let isOptional = type.hasSuffix("?")
        // Nothing is stored for a @Transient property, so no option or name makes it a key.
        let isKey = isUnique && !isTransient
        return ERAttribute(
            name: name,
            type: isOptional ? String(type.dropLast()) : type,
            isOptional: isOptional,
            isPrimaryKey: isKey || (!isTransient && name == "id"),
            isUnique: isKey,
            isTransient: isTransient
        )
    }

    /// The model that a relationship written with the type of `end` is to, and how many it holds, which a
    /// typealias such as `typealias Books = [Book]` can say. One with `@Relationship` is to the type it names
    /// even if no file declares that as a model.
    private func target(
        of end: ERRelationshipEnd, seenFrom node: some SyntaxProtocol, isExplicit: Bool
    ) -> (path: DeclaredTypes.Path, end: ERRelationshipEnd)? {
        var end = end
        var place = Syntax(node)
        // `typealias Book = Book` doesn't compile, but it can be there.
        for _ in 0..<8 {
            guard let names = end.type.writtenType?.names else { break }
            if let aliased = lookup.types.aliasedType(of: names, seenFrom: place) {
                end = end.holding(ERRelationshipEnd(of: aliased))
                place = Syntax(aliased)
            } else if let path = lookup.model(named: names, seenFrom: place, among: models, ownIndex: index) {
                return (path, end)
            } else {
                break
            }
        }
        guard isExplicit else { return nil }
        return ([end.type.writtenType?.names.last ?? end.type.canonicalDescription], end)
    }

    // MARK: - Property helpers

    private static func isStatic(_ varDecl: VariableDeclSyntax) -> Bool {
        varDecl.modifiers.contains {
            $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class)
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

    /// What `@Relationship` says of the inverse, if the property carries it. Under `#if`, it is the first
    /// inverse that any clause's first `@Relationship` has.
    private static func inverse(in attributes: AttributeListSyntax) -> ERRelationshipProperty.Inverse? {
        let relationships = firstAttributes(named: "Relationship", in: attributes)
        guard !relationships.isEmpty else { return nil }
        return relationships.lazy.map(inverse(of:)).first { $0 != .unwritten } ?? .unwritten
    }

    /// The property an `inverse:` key path ends at: `author` for `\Book.author`, also written
    /// `(\Book.author)` or `\Book.author as AnyKeyPath`. It is read from the key path's syntax, so
    /// a comment beside the argument cannot hide or fake one (#128), and the name is read as the
    /// declared label is: `\Book.`author`` names `var author`, and `\Book.`default`` keeps its
    /// backticks, as `var `default`` does (#123). So does `\Book.default`, the same property written
    /// without the backticks a keyword needs only where it is declared (#130).
    private static func inverse(of attribute: AttributeSyntax) -> ERRelationshipProperty.Inverse {
        guard let inverse = arguments(of: attribute).first(where: { $0.label?.canonicalName == "inverse" }) else {
            return .unwritten
        }
        // `inverse: nil` says that there is none.
        if inverse.expression.is(NilLiteralExprSyntax.self) { return .absent }
        for component in firstKeyPath(in: Syntax(inverse.expression))?.components.reversed() ?? [] {
            if case .property(let property) = component.component {
                return .property(property.declName.baseName.memberReferenceName)
            }
        }
        return .unwritten
    }

    /// `syntax` if it is a key path, or else the first key path inside it.
    private static func firstKeyPath(in syntax: Syntax) -> KeyPathExprSyntax? {
        if let keyPath = syntax.as(KeyPathExprSyntax.self) { return keyPath }
        return syntax.children(viewMode: .sourceAccurate).lazy.compactMap(firstKeyPath(in:)).first
    }
}
