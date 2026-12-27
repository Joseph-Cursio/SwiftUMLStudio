//  End-to-end diagram generation: a Swift file on disk, through the view model, to a script.

import Foundation
import SwiftUMLBridgeFramework
@testable import SwiftUMLStudio
import Testing

// MARK: - Diagram Generation Pipeline Integration Tests

/// These run the real generators, SourceKit included, each in well under a second. The time limit
/// is for a hang: the results then name the test that hung.
@Suite("Diagram Generation Pipeline", .timeLimit(.minutes(5))) @MainActor
struct DiagramGenerationPipelineTests {

    /// Each test's own empty history. Held here because the view model keeps only the context, and
    /// saving through a context whose container is gone crashes.
    private let persistence = PersistenceController(inMemory: true)

    // MARK: Helpers

    /// Creates a temp directory with a single Swift fixture file and returns the directory path.
    private func makeFixtureDir(source: String) throws -> String {
        let dir = FileManager.default
            .temporaryDirectory
            .appendingPathComponent("IntegrationTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try source.write(
            to: dir.appendingPathComponent("Fixture.swift"),
            atomically: true,
            encoding: .utf8
        )
        return dir.path
    }

    /// A view model set to draw the Swift files in `path` as PlantUML.
    private func makeViewModel(mode: DiagramMode, path: String) -> DiagramViewModel {
        let viewModel = DiagramViewModel(persistenceController: persistence)
        viewModel.diagramMode = mode
        viewModel.diagramFormat = .plantuml
        viewModel.selectedPaths = [path]
        return viewModel
    }

    /// Generates and returns the script, once the generation has ended.
    private func generatedScript(_ viewModel: DiagramViewModel) async throws -> any DiagramOutputting {
        viewModel.generate()
        await viewModel.currentTask?.value
        #expect(viewModel.isGenerating == false)
        let script = try #require(viewModel.currentScript)
        #expect(script.format == .plantuml)
        #expect(script.text.contains("@startuml"))
        #expect(script.text.contains("@enduml"))
        return script
    }

    // MARK: Class Diagram

    @Test("a class diagram shows the file's types, their members and inheritance")
    func classDiagramEndToEnd() async throws {
        let fixturePath = try makeFixtureDir(source: """
            class Animal {
                var name: String = ""
                func speak() -> String { return name }
            }
            class Dog: Animal {
                override func speak() -> String { return "Woof" }
            }
            """)
        defer { try? FileManager.default.removeItem(atPath: fixturePath) }

        let viewModel = makeViewModel(mode: .classDiagram, path: fixturePath)
        let script = try await generatedScript(viewModel)

        #expect(script.text.contains("Animal <|-- Dog"))
        #expect(script.text.contains("name : String"))
        #expect(script.text.contains("speak"))
    }

    // MARK: Sequence Diagram

    @Test("a sequence diagram shows the calls the entry point makes")
    func sequenceDiagramEndToEnd() async throws {
        let fixturePath = try makeFixtureDir(source: """
            class Controller {
                func handleRequest() {
                    validate()
                    Service.process()
                }
                func validate() {}
            }
            class Service {
                static func process() {}
            }
            """)
        defer { try? FileManager.default.removeItem(atPath: fixturePath) }

        let viewModel = makeViewModel(mode: .sequenceDiagram, path: fixturePath)
        viewModel.entryPoint = "Controller.handleRequest"
        let script = try await generatedScript(viewModel)

        #expect(script.text.contains("title Controller.handleRequest"))
        #expect(script.text.contains("Controller -> Controller : validate()"))
        #expect(script.text.contains("Controller -> Service : process()"))
    }

    // MARK: Dependency Graph

    @Test("a module dependency graph shows the file's imports")
    func dependencyGraphModulesEndToEnd() async throws {
        let fixturePath = try makeFixtureDir(source: """
            import Foundation
            import Combine

            struct DataManager {
                func load() {}
            }
            """)
        defer { try? FileManager.default.removeItem(atPath: fixturePath) }

        let viewModel = makeViewModel(mode: .dependencyGraph, path: fixturePath)
        viewModel.depsMode = .modules
        let script = try await generatedScript(viewModel)

        #expect(script.text.contains("--> Foundation"))
        #expect(script.text.contains("--> Combine"))
    }

    @Test("a type dependency graph shows inheritance and conformance")
    func dependencyGraphTypesEndToEnd() async throws {
        let fixturePath = try makeFixtureDir(source: """
            protocol Speaker {}
            class Animal {}
            class Dog: Animal, Speaker {}
            """)
        defer { try? FileManager.default.removeItem(atPath: fixturePath) }

        let viewModel = makeViewModel(mode: .dependencyGraph, path: fixturePath)
        viewModel.depsMode = .types
        let script = try await generatedScript(viewModel)

        #expect(script.text.contains("Dog --> Animal"))
        #expect(script.text.contains("Dog --> Speaker"))
    }

    // MARK: History

    /// Generating follows every change of a setting, so only Save adds to the history.
    @Test("a generated diagram enters the history when it is saved, and not before")
    func savedGenerationEntersHistory() async throws {
        let fixturePath = try makeFixtureDir(source: """
            class Alpha {
                func go() { Beta.run() }
            }
            class Beta {
                static func run() {}
            }
            """)
        defer { try? FileManager.default.removeItem(atPath: fixturePath) }

        let viewModel = makeViewModel(mode: .sequenceDiagram, path: fixturePath)
        viewModel.entryPoint = "Alpha.go"
        let script = try await generatedScript(viewModel)
        #expect(viewModel.history.isEmpty)

        viewModel.save()

        let saved = try #require(viewModel.history.first)
        #expect(viewModel.history.count == 1)
        #expect(saved.mode == DiagramMode.sequenceDiagram.rawValue)
        #expect(saved.format == DiagramFormat.plantuml.rawValue)
        #expect(saved.entryPoint == "Alpha.go")
        #expect(saved.scriptText == script.text)
    }
}
