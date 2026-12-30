import SwiftUMLBridgeFramework

extension Optional where Wrapped == ClassDiagramOutput {
    /// The presenter selected by this output option (defaults to the browser).
    var presenter: any DiagramPresenting {
        switch self {
        case .browserImageOnly: return BrowserPresenter(format: .png)
        case .consoleOnly:      return ConsolePresenter()
        default:                return BrowserPresenter(format: .default)
        }
    }

    /// The routed presenter, wrapped to warn when the SVG layout fell back to its grid.
    var reportingPresenter: any DiagramPresenting {
        LayoutFallbackReporter(inner: presenter)
    }

    /// Present `script` using the presenter selected by this output option.
    /// - Throws: `CLIError.diagramTooBig` when it can't be, before anything is opened.
    func present(_ script: any DiagramOutputting) async throws {
        try checkSize(of: script)
        await reportingPresenter.present(script: script)
    }

    /// Checks that planttext.com can be asked for `script`, if that is where it goes. The presenter
    /// only logs that it can't, and a command that shows nothing has failed.
    func checkSize(of script: any DiagramOutputting) throws {
        guard let browser = presenter as? BrowserPresenter else { return }
        do {
            _ = try PlantTextURL.url(for: script, as: browser.format)
        } catch {
            throw CLIError.diagramTooBig(
                length: error.length, hasSVG: !(script is StateScript || script is ERScript)
            )
        }
    }
}
