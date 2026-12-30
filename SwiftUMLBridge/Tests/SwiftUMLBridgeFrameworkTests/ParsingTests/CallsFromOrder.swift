import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Tests of which type the calls in `Order.place` go to.
protocol CallsFromOrder {}

extension CallsFromOrder {
    /// The calls from `Order.place`, drawn as `Store.save`, with `?` for an unresolved one.
    func calls(_ files: [String], depth: Int = 1) throws -> [String] {
        let sources = files.enumerated().map { (URL(fileURLWithPath: "/project/File\($0).swift"), $1) }
        let aliases = TypeAliasResolver(sources: sources.map { (file: $0, contents: $1) })
        let extracted = sources.map { CallGraphExtractor.extract(from: $1, file: $0, aliases: aliases) }
        let bodies = extracted.flatMap(\.bodies)
        let entry = try #require(CallGraphExtractor.entryBody(
            named: "Order", among: ["Order"], method: "place", in: bodies
        ))
        return CallGraph(
            edges: extracted.flatMap(\.edges), bodies: bodies,
            closureless: ProjectTypeNames.closureless(in: extracted.map(\.typeNames)),
            members: ProjectMembers(merging: extracted.map(\.members))
        ).traverse(from: entry, maxDepth: depth).map { "\($0.calleeType ?? "?").\($0.calleeMethod)" }
    }

    /// The calls in `statement`, in a method of `Order` that also has `members`, beside `others`.
    func calls(_ statement: String, members: String = "", others: String = "") throws -> [String] {
        try calls(["struct Order {\n\(members)\nfunc place() {\n\(statement)\n}\n}\n\(others)"])
    }
}
