import Foundation
@testable import swiftumlbridge
@testable import SwiftUMLBridgeFramework
import Testing

private struct StubScript: DiagramOutputting {
    var encoded = String(repeating: "a", count: 9_000)
    var format = DiagramFormat.plantuml
    let text = "@startuml\n@enduml"

    func encodeText() -> String { encoded }
}

/// A PlantUML diagram too big for planttext.com stops the command. These tests only check the size.
/// None may present a script to a browser: that would contact planttext.com.
@Suite("A diagram too big for planttext.com")
struct DiagramTooBigTests {

    @Test("is an error where the output is planttext.com, whichever page",
          arguments: [nil, "browser", "browserImageOnly"])
    func browser(name: String?) throws {
        let output = name.flatMap(ClassDiagramOutput.init(rawValue:))
        try #require((output == nil) == (name == nil))
        let error = try #require(throws: CLIError.self) { try output.checkSize(of: StubScript()) }
        guard case let .diagramTooBig(length, hasSVG) = error else {
            Issue.record("\(error)")
            return
        }
        #expect(length > 9_000)
        #expect(hasSVG)
    }

    @Test("isn't one on the console")
    func console() throws {
        let output: ClassDiagramOutput? = .consoleOnly
        try output.checkSize(of: StubScript())
    }

    @Test("isn't one in a format that doesn't go there", arguments: [DiagramFormat.mermaid, .nomnoml, .svg])
    func otherFormats(format: DiagramFormat) throws {
        let output: ClassDiagramOutput? = nil
        try output.checkSize(of: StubScript(format: format))
    }

    @Test("isn't one when it is small")
    func small() throws {
        let output: ClassDiagramOutput? = nil
        try output.checkSize(of: StubScript(encoded: "abc"))
    }

    /// `present` must check before it presents. Safe without the check too: `BrowserPresenter` opens
    /// nothing for a diagram this big.
    @Test("stops the command, and not only a check of its size",
          arguments: ["browser", "browserImageOnly"])
    func present(name: String) async {
        let output = ClassDiagramOutput(rawValue: name)
        await #expect(throws: CLIError.self) { try await output.present(StubScript()) }
    }

    @Test("the message gives the sizes and a format that draws the diagram", arguments: [
        (true, "Use --format svg to draw it on this Mac, or --output consoleOnly to print it."),
        (false, "Use --format mermaid to open it at mermaid.live, or --output consoleOnly to print it."),
    ])
    func message(hasSVG: Bool, advice: String) {
        let message = CLIError.diagramTooBig(length: 31_094, hasSVG: hasSVG).description
        #expect(message.contains("31094 characters, and the limit is 8000. Nothing was opened or sent."))
        #expect(message.hasSuffix(advice))
    }

    /// State and ER diagrams have no SVG: `--format svg` draws them as Mermaid.
    @Test("a state or ER diagram is pointed to Mermaid",
          arguments: [("state", false), ("er", false), ("component", true)])
    func kinds(name: String, hasSVG: Bool) throws {
        // Random names, as repeated ones would compress to a short address.
        let names = (1...800).map { _ in "Name" + UUID().uuidString.replacing("-", with: "") }
        let script: any DiagramOutputting = switch name {
        case "state":
            StateScript(model: StateMachineModel(
                hostType: "Host", enumType: "Phase", states: names.map { StateMachineState(name: $0) },
                transitions: names.map { StateTransition(from: names[0], toState: $0) }
            ), configuration: .default)

        case "er":
            ERScript(model: ERModel(entities: names.map { EREntity(name: $0) }), configuration: .default)

        default:
            ComponentScript(model: ComponentModel(components: names.map { Component(name: $0, kind: .library) }))
        }
        let output: ClassDiagramOutput? = nil
        let error = try #require(throws: CLIError.self) { try output.checkSize(of: script) }
        guard case let .diagramTooBig(_, svg) = error else {
            Issue.record("\(error)")
            return
        }
        #expect(svg == hasSVG)
    }
}
