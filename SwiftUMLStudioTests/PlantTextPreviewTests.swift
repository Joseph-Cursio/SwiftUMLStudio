import Foundation
import SwiftUMLBridgeFramework
@testable import SwiftUMLStudio
import Testing
import ViewInspector

/// The PlantUML preview contacts planttext.com only with consent.
///
/// No test here inspects a granted preview's body: that would build a real `WebView(url:)`.
/// The pure ``PlantTextPreview/content(for:isGranted:)`` covers that case instead.
@Suite("PlantTextPreview")
@MainActor
struct PlantTextPreviewTests {

    private let plantUML = SimpleDiagramScript(text: "@startuml\nclass Foo\n@enduml", format: .plantuml)

    @Test("a PlantUML script waits for consent")
    func waitsForConsent() {
        #expect(PlantTextPreview.content(for: plantUML, isGranted: false) == .consentCard)
    }

    @Test("with consent it loads planttext.com's rendering of the script")
    func rendersWithConsent() throws {
        let url = try #require(URL(string: "https://www.planttext.com/api/plantuml/svg/" + plantUML.encodeText()))
        #expect(PlantTextPreview.content(for: plantUML, isGranted: true) == .render(url))
    }

    @Test("empty text neither asks nor loads", arguments: [false, true])
    func emptyTextShowsNothing(isGranted: Bool) {
        // The Bridge's "no entities found" script is typed PlantUML whatever format was requested.
        #expect(ERScript.empty.format == .plantuml)
        #expect(PlantTextPreview.content(for: ERScript.empty, isGranted: isGranted) == .nothing)
    }

    private let tooBig = PlantUMLConsentTestSupport.tooBigScript()

    @Test("a diagram too big for an address is neither asked about nor loaded", arguments: [false, true])
    func tooBigNeverLoads(isGranted: Bool) {
        #expect(PlantTextPreview.content(for: tooBig, isGranted: isGranted) == .tooBig)
    }

    @Test("the card for one switches to SVG, and leaves consent as it was")
    func tooBigSwitchesToSVG() throws {
        let consent = PlantUMLConsentTestSupport.makeConsent()
        var switched = false
        // Without `onUseMermaid`, the trailing closure would be taken for it.
        let view = PlantTextPreview(
            script: tooBig, requestedFormat: .plantuml, consent: consent, onUseMermaid: nil
        ) { switched = true }

        try view.inspect().find(PlantTextTooBigCard.self).find(button: "Use SVG Instead").tap()

        #expect(switched)
        #expect(consent.decision == .undecided)
    }

    @Test("without SVG, the card for one offers Mermaid, and leaves consent as it was")
    func tooBigSwitchesToMermaid() throws {
        let consent = PlantUMLConsentTestSupport.makeConsent()
        var switched = false
        let view = PlantTextPreview(script: tooBig, requestedFormat: .plantuml, consent: consent) { switched = true }

        try view.inspect().find(PlantTextTooBigCard.self).find(button: "Use Mermaid Instead").tap()

        #expect(switched)
        #expect(consent.decision == .undecided)
    }

    @Test("only state and ER diagrams have no SVG to switch to")
    func kindsWithSVG() {
        #expect(DiagramMode.allCases.filter { !$0.hasSVG } == [.stateMachine, .erDiagram])
    }

    @Test("the card for one offers no switch when the diagram can't be drawn again")
    func tooBigWithoutSwitch() throws {
        let view = PlantTextPreview(script: tooBig, consent: PlantUMLConsentTestSupport.makeConsent())
        let card = try view.inspect().find(PlantTextTooBigCard.self)
        #expect(throws: (any Error).self) { try card.find(ViewType.Button.self) }
    }

    @Test("only PlantUML goes to planttext.com", arguments: [DiagramFormat.mermaid, .nomnoml, .svg])
    func otherFormatsNeverLoad(format: DiagramFormat) {
        let script = SimpleDiagramScript(text: "graph TD\nA --> B", format: format)
        #expect(PlantTextPreview.content(for: script, isGranted: true) == .nothing)
    }

    @Test("the card's Allow button grants consent")
    func allowGrantsConsent() throws {
        let consent = PlantUMLConsentTestSupport.makeConsent()
        let view = PlantTextPreview(script: plantUML, requestedFormat: .plantuml, consent: consent)

        let card = try view.inspect().find(PlantUMLConsentCard.self).actualView()
        #expect(card.isFallback == false)
        #expect(card.onUseMermaid == nil)
        card.onAllow()

        #expect(consent.decision == .granted)
    }

    @Test("Use Mermaid Instead records the decline, then switches format")
    func useMermaidDeclinesAndSwitches() throws {
        let consent = PlantUMLConsentTestSupport.makeConsent()
        var switched = false
        let view = PlantTextPreview(
            script: plantUML, requestedFormat: .plantuml, consent: consent
        ) { switched = true }

        let card = try view.inspect().find(PlantUMLConsentCard.self).actualView()
        let useMermaid = try #require(card.onUseMermaid)
        useMermaid()

        #expect(consent.decision == .declined)
        #expect(switched)
    }

    @Test("a declined preview still asks rather than loading")
    func declinedStillAsks() throws {
        let consent = PlantUMLConsentTestSupport.makeConsent(.declined)
        let view = PlantTextPreview(script: plantUML, requestedFormat: .plantuml, consent: consent)
        _ = try view.inspect().find(PlantUMLConsentCard.self)
    }

    @Test("revoking consent brings the card back in place of the preview")
    func revokingBringsCardBack() throws {
        let consent = PlantUMLConsentTestSupport.makeConsent(.granted)
        let view = PlantTextPreview(script: plantUML, requestedFormat: .plantuml, consent: consent)

        // Not inspected while granted: that body is a real WebView(url:).
        consent.revoke()

        _ = try view.inspect().find(PlantUMLConsentCard.self)
    }

    @Test("the card explains a PlantUML script when another format was picked")
    func fallbackIsExplained() throws {
        let consent = PlantUMLConsentTestSupport.makeConsent()
        let view = PlantTextPreview(script: plantUML, requestedFormat: .nomnoml, consent: consent)
        #expect(try view.inspect().find(PlantUMLConsentCard.self).actualView().isFallback)
    }
}
