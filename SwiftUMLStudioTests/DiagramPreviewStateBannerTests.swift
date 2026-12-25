import SwiftUMLBridgeFramework
@testable import SwiftUMLStudio
import Testing

@Suite("DiagramPreviewView.stateMachineBannerModel")
@MainActor
struct DiagramPreviewStateBannerTests {

    private func makeModel(confidence: DetectionConfidence, notes: [String] = []) -> StateMachineModel {
        StateMachineModel(
            hostType: "H", enumType: "E",
            states: [], transitions: [],
            confidence: confidence, notes: notes
        )
    }

    @Test("non-state-machine mode never surfaces banner")
    func wrongModeReturnsNil() {
        let model = makeModel(confidence: .low)
        #expect(
            DiagramPreviewView.stateMachineBannerModel(
                diagramMode: .classDiagram, stateMachineModel: model
            ) == nil
        )
    }

    @Test("nil state machine model returns nil")
    func nilModelReturnsNil() {
        #expect(
            DiagramPreviewView.stateMachineBannerModel(
                diagramMode: .stateMachine, stateMachineModel: nil
            ) == nil
        )
    }

    @Test("high-confidence model with no notes returns nil")
    func highConfidenceReturnsNil() {
        let model = makeModel(confidence: .high)
        #expect(
            DiagramPreviewView.stateMachineBannerModel(
                diagramMode: .stateMachine, stateMachineModel: model
            ) == nil
        )
    }

    @Test("high-confidence model with a note surfaces the banner model")
    func highConfidenceWithNoteSurfaces() {
        let banner = DiagramPreviewView.stateMachineBannerModel(
            diagramMode: .stateMachine, stateMachineModel: makeModel(confidence: .high, notes: ["example note"])
        )
        #expect(banner?.notes == ["example note"])
    }

    @Test("medium-confidence model surfaces the banner model")
    func mediumConfidenceSurfaces() {
        let model = makeModel(confidence: .medium)
        let banner = DiagramPreviewView.stateMachineBannerModel(
            diagramMode: .stateMachine, stateMachineModel: model
        )
        #expect(banner?.confidence == .medium)
    }

    @Test("low-confidence model surfaces the banner model")
    func lowConfidenceSurfaces() {
        let model = makeModel(confidence: .low)
        let banner = DiagramPreviewView.stateMachineBannerModel(
            diagramMode: .stateMachine, stateMachineModel: model
        )
        #expect(banner?.confidence == .low)
    }
}
