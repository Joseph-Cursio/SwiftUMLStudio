import Foundation

/// Generates Entity-Relationship diagram scripts from Swift source files
/// and/or Core Data `.xcdatamodeld` bundles.
///
/// Paths ending in `.xcdatamodeld` are dispatched to `CoreDataModelExtractor`;
/// other paths fall through the SwiftData `@Model` path. Both contribute to
/// the same merged `ERModel` so a project that mixes the two stacks renders
/// a single diagram. GRDB records and SQLite.swift tables are read by
/// `PersistenceSchemaExtractor`.
public struct ERDiagramGenerator: ERDiagramGenerating, Sendable {
    public init() {
        // Public because a struct's implicit initializer is internal; there is no state to set.
    }

    public func generateScript(
        for paths: [String],
        with configuration: Configuration = .default
    ) -> ERScript {
        var entities: [EREntity] = []
        var relationships: [ERRelationship] = []
        var seenEntity = Set<String>()
        var seenRelationship = Set<String>()

        // Step 1 — peel off any Core Data bundles in the input paths.
        let (coreDataBundles, swiftSourcePaths) = partitionCoreDataBundles(paths)

        for bundle in coreDataBundles {
            guard let model = try? CoreDataModelExtractor.extract(from: bundle) else { continue }
            mergeIn(
                model, entities: &entities, relationships: &relationships,
                seenEntity: &seenEntity, seenRelationship: &seenRelationship
            )
        }

        // Step 2 — read the Swift sources: SwiftData's models of all files together, as a relationship can be
        // to a model in another file (#341), then the other stacks file by file. Skipping this when there are
        // no Swift sources avoids FileCollector's empty-paths fallback, which walks the cwd and overflows the
        // stack under sandboxed test hosts.
        if !swiftSourcePaths.isEmpty {
            let files = FileCollector().getFiles(for: swiftSourcePaths)
            let models = [ERModelExtractor.extract(from: files)] + files.lazy.compactMap { file in
                (try? String(contentsOf: file, encoding: .utf8)).map {
                    PersistenceSchemaExtractor.extract(from: $0, file: file)
                }
            }
            for model in models {
                mergeIn(
                    model, entities: &entities, relationships: &relationships,
                    seenEntity: &seenEntity, seenRelationship: &seenRelationship
                )
            }
        }

        let merged = ERModel(entities: entities, relationships: relationships)
        guard !merged.isEmpty else { return .empty }
        return ERScript(model: merged, configuration: configuration)
    }

    /// Split the input path list into `(.xcdatamodeld bundles, everything else)`.
    /// A `.xcdatamodeld` is a directory bundle on disk, so we test the suffix.
    private func partitionCoreDataBundles(_ paths: [String]) -> (bundles: [URL], swiftPaths: [String]) {
        var bundles: [URL] = []
        var swiftPaths: [String] = []
        for path in paths {
            if path.hasSuffix(".xcdatamodeld") {
                bundles.append(URL(fileURLWithPath: path))
            } else {
                swiftPaths.append(path)
            }
        }
        return (bundles, swiftPaths)
    }

    private func mergeIn(
        _ model: ERModel,
        entities: inout [EREntity],
        relationships: inout [ERRelationship],
        seenEntity: inout Set<String>,
        seenRelationship: inout Set<String>
    ) {
        for entity in model.entities where !seenEntity.contains(entity.name) {
            seenEntity.insert(entity.name)
            entities.append(entity)
        }
        // Another file or bundle can declare a relationship again, from either side.
        let drawn = Set(relationships.map(Self.key))
        for relationship in model.relationships {
            let inverse = relationship.inverseLabel.map {
                "\(relationship.toEntity).\($0)|\(relationship.from)"
            }
            if let inverse, drawn.contains(inverse) { continue }
            guard seenRelationship.insert(Self.key(relationship)).inserted else { continue }
            relationships.append(relationship)
            if let inverse { seenRelationship.insert(inverse) }
        }
    }

    /// The property that `relationship` is drawn for.
    private static func key(_ relationship: ERRelationship) -> String {
        "\(relationship.from).\(relationship.label)|\(relationship.toEntity)"
    }
}
