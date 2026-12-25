//
//  StateIdentifierRestoreTests.swift
//  SwiftUMLStudioTests
//
//  A saved state diagram reopens on the machine it named.
//

import Foundation
import SwiftUMLBridgeFramework
@testable import SwiftUMLStudio
import Testing

/// Since #123 every name is read as Swift reads it, so `` class `Lamp` `` lists its machine as
/// `Lamp.Light`. A state diagram saved before that stored `` `Lamp`.Light ``, which no candidate
/// matches exactly any more; it must still reopen on that machine, not on the first one listed.
@Suite("Restoring a saved state machine") @MainActor
struct StateIdentifierRestoreTests {

    private static let source = """
        enum Mode { case on, off }
        final class Alpha {
            var mode: Mode = .on
            func flip() { switch mode { case .on: mode = .off; case .off: mode = .on } }
        }
        enum Light { case red, green }
        final class `Lamp` {
            var light: Light = .red
            func toggle() { switch light { case .red: light = .green; case .green: light = .red } }
        }
        """

    @Test("an identifier saved with needless backticks selects the machine it named",
          arguments: ["`Lamp`.Light", "Lamp.Light"])
    func savedIdentifierSelectsItsMachine(saved: String) async throws {
        let (listed, selected) = try await reopened(saved, on: Self.source)
        #expect(listed == ["Alpha.Mode", "Lamp.Light"])
        #expect(selected == "Lamp.Light")
    }

    /// A machine's name is longer when others would have it too (#313), which may change after a save.
    @Test("an identifier saved before a second machine came or went selects a machine it names", arguments: [
        ("Lamp.Light", "Lamp.Light.front"),
        ("Lamp.Light.rear", "Lamp.Light.rear"),
        ("Alpha.Mode.mode", "Alpha.Mode"),
        ("Gone.Mode", "Alpha.Mode"),
    ])
    func savedIdentifierOfSeveral(saved: String, expected: String) async throws {
        let several = """
            enum Mode { case on, off }
            final class Alpha { var mode: Mode = .on; func flip() { mode = .off } }
            enum Light { case red, green }
            final class Lamp {
                var front: Light = .red
                var rear: Light = .red
                func toggle() { front = .green; rear = .green }
            }
            """
        let (listed, selected) = try await reopened(saved, on: several)
        #expect(listed == ["Alpha.Mode", "Lamp.Light.front", "Lamp.Light.rear"])
        #expect(selected == expected)
    }

    /// The machines listed for `source`, and the one selected when a diagram of `saved` is reopened.
    private func reopened(_ saved: String, on source: String) async throws -> (listed: [String], selected: String) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("state-restore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try source.write(to: directory.appendingPathComponent("Machines.swift"), atomically: true, encoding: .utf8)

        let viewModel = DiagramViewModel()
        viewModel.selectedPaths = [directory.path]
        viewModel.stateIdentifier = saved
        viewModel.refreshStateMachines()
        await viewModel.stateMachinesTask?.value
        return (viewModel.availableStateMachines.map(\.identifier), viewModel.stateIdentifier)
    }
}
