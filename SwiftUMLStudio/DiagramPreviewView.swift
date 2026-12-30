import SwiftUI
import SwiftUMLBridgeFramework

struct DiagramPreviewView: View {
    let viewModel: DiagramViewModel
    /// Injected by tests, which must not read or change the developer's own decision.
    var consent: PlantUMLConsent = .shared
    @State private var viewport = DiagramViewport()
    let inspection = Inspection<Self>()

    var body: some View {
        VStack(spacing: 0) {
            banners
            ZStack(alignment: .topTrailing) {
                diagramArea
                overlays
            }
            .onChange(of: viewModel.currentScript?.text) { _, _ in
                viewport.clearForNewDiagram()
            }
        }
        .onReceive(inspection.notice) { inspection.visit(self, $0) }
    }

    /// The banners above the diagram: notes on a state machine, a layout fallback, and sources
    /// read with notices.
    @ViewBuilder private var banners: some View {
        if let model = stateMachineBannerModel {
            StateMachineConfidenceBanner(model: model)
        }
        if let reason = LayoutFallbackBanner.reason(
            for: viewModel.currentScript, isGenerating: viewModel.isGenerating
        ) {
            LayoutFallbackBanner(reason: reason)
        }
        ForEach(SourceReadNotices.Kind.allCases, id: \.self) { kind in
            if let places = SourceReadNoticeBanner.places(
                for: viewModel.shownReadNotices, of: kind, isGenerating: viewModel.isGenerating
            ) {
                SourceReadNoticeBanner(kind: kind, places: places)
            }
        }
    }

    /// The diagram, a progress indicator while one is generated, or a prompt saying what it needs.
    @ViewBuilder private var diagramArea: some View {
        if viewModel.isGenerating {
            ProgressView("Generating…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let script = viewModel.currentScript {
            renderedDiagram(script)
        } else {
            emptyStatePrompt
        }
    }

    /// A native canvas for a laid-out SVG diagram, else the web view.
    @ViewBuilder private func renderedDiagram(_ script: any DiagramOutputting) -> some View {
        if script.format == .svg, let graph = script.layoutGraph {
            cmdScrollHost {
                NativeDiagramView(graph: graph, viewport: viewport)
            }
        } else if script.format == .svg, let seqLayout = script.sequenceLayout {
            cmdScrollHost {
                NativeSequenceDiagramView(layout: seqLayout, viewport: viewport)
            }
        } else if script.format == .svg, let activityLayout = script.activityLayout {
            cmdScrollHost {
                NativeActivityDiagramView(layout: activityLayout, viewport: viewport)
            }
        } else if script.format == .svg, let componentLayout = script.componentLayout {
            cmdScrollHost {
                NativeComponentDiagramView(layout: componentLayout, viewport: viewport)
            }
        } else {
            DiagramWebView(
                script: script,
                requestedFormat: viewModel.diagramFormat,
                consent: consent,
                onUseMermaid: useMermaid,
                onUseSVG: useSVG
            )
        }
    }

    /// What the diagram still needs: an entry point, a readable one, a package, or sources.
    @ViewBuilder private var emptyStatePrompt: some View {
        if viewModel.diagramMode == .sequenceDiagram
            || viewModel.diagramMode == .activityDiagram, viewModel.entryPoint.isEmpty {
            Text("Enter an entry point (e.g. MyType.myMethod) to generate a diagram.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("entryPointPrompt")
        } else if viewModel.entryPointIsUnreadable {
            Text("“\(viewModel.entryPoint)” is not a Type.method name. "
                + "Enter the type, a dot, then the method (e.g. MyType.myMethod, "
                + "or Outer.Inner.myMethod for a nested type).")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("entryPointUnreadablePrompt")
        } else if viewModel.diagramMode == .componentDiagram, viewModel.packageDescription == nil {
            #if APP_STORE_BUILD
            let componentPackagePromptText =
                "Component diagrams require an open Swift Package. "
                + "Package loading isn't available in the App Store build — "
                + "use the direct-download version for SPM support."
            #else
            let componentPackagePromptText =
                "Component diagrams require an open Swift Package. "
                + "Use Open Package… (⇧⌘O) to load a Package.swift directory."
            #endif
            Text(componentPackagePromptText)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("componentPackagePrompt")
        } else {
            Text("Select Swift source files or a folder to generate a diagram.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("fileSelectionPrompt")
        }
    }

    /// The export menu and viewport controls, the reveal-in-source button, and the hover tooltip.
    @ViewBuilder private var overlays: some View {
        if showsExportMenu || showsViewportControls {
            HStack(spacing: 8) {
                if showsExportMenu {
                    DiagramExportMenu(viewModel: viewModel)
                }
                if showsViewportControls {
                    DiagramViewportControls(viewport: viewport)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }

        if let revealable = revealableSelection {
            revealInSourceButton(for: revealable)
        }

        if let hovered = hoveredInfo {
            NodeInfoTooltip(
                label: hovered.label,
                stereotype: hovered.stereotype,
                sourceLocation: hovered.sourceLocation
            )
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
        }
    }

    /// The consent card's Mermaid switch, offered only when there is a source to regenerate from.
    private var useMermaid: (() -> Void)? {
        guard viewModel.canRegenerate else { return nil }
        return { viewModel.switchToMermaid() }
    }

    private var useSVG: (() -> Void)? {
        guard viewModel.canRegenerate, viewModel.diagramMode.hasSVG else { return nil }
        return { viewModel.switchToSVG() }
    }

    private var showsViewportControls: Bool {
        guard let script = viewModel.currentScript, script.format == .svg else { return false }
        return script.layoutGraph != nil
            || script.sequenceLayout != nil
            || script.activityLayout != nil
            || script.componentLayout != nil
    }

    /// Show the Export menu whenever a script is present — even WebView-only
    /// formats (PlantUML / Mermaid / Nomnoml) can export their source text.
    private var showsExportMenu: Bool {
        guard let script = viewModel.currentScript else { return false }
        return !script.text.isEmpty
    }

    /// Hosts the given native canvas in a `CommandScrollWrapper` so ⌘+scroll
    /// drives `viewport.zoomIn` / `zoomOut` (other scroll events fall through).
    @ViewBuilder
    private func cmdScrollHost<V: View>(@ViewBuilder _ content: @escaping () -> V) -> some View {
        CommandScrollWrapper(content: content) { deltaY in
            if deltaY > 0 {
                viewport.zoomIn()
            } else if deltaY < 0 {
                viewport.zoomOut()
            }
        }
    }

    /// The currently-selected node (class-diagram LayoutNode or
    /// sequence-diagram participant), paired with its source location when
    /// available. Used to decide whether to surface the "Reveal in Source"
    /// affordance.
    private var revealableSelection: (label: String, location: SourceLocation)? {
        guard let id = viewport.selectedNodeId else { return nil }
        if let graph = viewModel.currentScript?.layoutGraph,
           let node = graph.nodes.first(where: { $0.id == id }),
           let location = node.sourceLocation {
            return (node.label, location)
        }
        if let layout = viewModel.currentScript?.sequenceLayout,
           let participant = layout.participants.first(where: { $0.id == id }),
           let location = participant.sourceLocation {
            return (participant.name, location)
        }
        return nil
    }

    /// Identity of whichever class-diagram node or sequence-diagram participant
    /// is under the cursor. Drives the `NodeInfoTooltip` overlay.
    private struct HoveredNodeInfo {
        let label: String
        let stereotype: String?
        let sourceLocation: SourceLocation?
    }

    /// Information about whichever class-diagram node or sequence-diagram
    /// participant is under the cursor. Drives the `NodeInfoTooltip` overlay.
    private var hoveredInfo: HoveredNodeInfo? {
        guard let id = viewport.hoveredNodeId else { return nil }
        if let graph = viewModel.currentScript?.layoutGraph,
           let node = graph.nodes.first(where: { $0.id == id }) {
            return HoveredNodeInfo(
                label: node.label, stereotype: node.stereotype, sourceLocation: node.sourceLocation
            )
        }
        if let layout = viewModel.currentScript?.sequenceLayout,
           let participant = layout.participants.first(where: { $0.id == id }) {
            return HoveredNodeInfo(
                label: participant.name, stereotype: "participant",
                sourceLocation: participant.sourceLocation
            )
        }
        return nil
    }

    @ViewBuilder
    private func revealInSourceButton(
        for selection: (label: String, location: SourceLocation)
    ) -> some View {
        Button {
            viewModel.revealSource(at: selection.location)
        } label: {
            Label(
                "Reveal \(selection.label) in Source",
                systemImage: "arrow.up.right.square"
            )
            .font(.callout)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.secondary.opacity(0.2), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .keyboardShortcut("j", modifiers: .command)
        .help("Open the file containing \(selection.label) (⌘J)")
        .accessibilityIdentifier("revealInSourceButton")
    }

    private var stateMachineBannerModel: StateMachineModel? {
        Self.stateMachineBannerModel(
            diagramMode: viewModel.diagramMode,
            stateMachineModel: viewModel.currentStateMachineModel
        )
    }

    /// Returns the state machine model that should drive the confidence banner,
    /// or `nil` when the banner should stay hidden: with high confidence and nothing to note.
    /// Exposed for testing.
    static func stateMachineBannerModel(
        diagramMode: DiagramMode,
        stateMachineModel: StateMachineModel?
    ) -> StateMachineModel? {
        guard diagramMode == .stateMachine,
              let model = stateMachineModel,
              model.confidence != .high || !model.notes.isEmpty
        else { return nil }
        return model
    }
}
