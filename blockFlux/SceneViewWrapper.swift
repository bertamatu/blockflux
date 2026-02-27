import UIKit
import SceneKit
import SwiftUI

// MARK: - SceneViewWrapper

struct SceneViewWrapper: UIViewRepresentable {
    let scene: GameScene
    /// Closure called once with the live SCNView so GameView can pass it around.
    var scnViewRef: ((SCNView) -> Void)?

    func makeUIView(context: Context) -> SCNView {
        let scnView                        = SCNView()
        scnView.scene                      = scene
        scnView.allowsCameraControl        = false
        scnView.autoenablesDefaultLighting = false   // we use manual lights
        scnView.backgroundColor            = .black
        scnView.antialiasingMode           = .multisampling4X

        let router = TouchRouter(scene: scene)
        scnView.addGestureRecognizer(router)
        context.coordinator.router = router

        scnViewRef?(scnView)
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }

    class Coordinator: NSObject {
        var router: TouchRouter?
    }
}

// MARK: - TouchRouter (single recognizer for everything)

/// A custom gesture recognizer that:
/// - In the **upper 75%** of the SCNView → rotates the cube
/// - In the **lower 25%** of the SCNView (tray area) → picks up and drags a piece
final class TouchRouter: UIGestureRecognizer {

    private weak var scene: GameScene?

    // ── Rotation state ─────────────────────────────────────────────────
    private var lastPoint: CGPoint = .zero
    private var isRotating  = false

    // ── Piece-drag state ────────────────────────────────────────────────
    private var isDraggingPiece   = false
    private var pickedShapeIndex: Int? = nil  // index into scene.currentTray

    init(scene: GameScene) {
        self.scene = scene
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
    }

    // MARK: - UIGestureRecognizer overrides

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let view = self.view else { return }
        let pt = touch.location(in: view)
        lastPoint = pt

        // Decide mode based on vertical fraction of the screen
        let trayCutoff = view.bounds.height * 0.72   // bottom 28% = tray zone
        if pt.y > trayCutoff {
            // Try to pick up a piece
            if let idx = scene?.pickShapeIndex(atFraction: pickFraction(pt: pt, view: view, trayCutoff: trayCutoff)) {
                pickedShapeIndex = idx
                isDraggingPiece  = true
                scene?.setDraggingIndex(idx)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } else {
                // Nothing to pick up → fall through to rotation
                isRotating = true
            }
        } else {
            isRotating = true
        }
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let view = self.view else { return }
        let pt = touch.location(in: view)

        if isRotating {
            let dx = Float(pt.x - lastPoint.x)
            let dy = Float(pt.y - lastPoint.y)
            scene?.rotateCube(dx: dx, dy: dy)
        } else if isDraggingPiece {
            // Hit-test the 3D view at the current finger position
            scene?.updateDragHighlight(atPoint: pt, inView: view as? SCNView)
        }

        lastPoint = pt
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let view = self.view else { endGesture(); return }
        let pt = touch.location(in: view)

        if isDraggingPiece, let idx = pickedShapeIndex {
            scene?.commitDrop(shapeIndex: idx, atPoint: pt, inView: view as? SCNView)
        }

        endGesture()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        scene?.cancelDrag()
        endGesture()
    }

    // MARK: - Helpers

    private func endGesture() {
        isRotating      = false
        isDraggingPiece = false
        pickedShapeIndex = nil
        state = .ended
    }

    /// Returns 0...1 where 0 = left piece, 1 = right piece (across 3 slots)
    private func pickFraction(pt: CGPoint, view: UIView, trayCutoff: CGFloat) -> CGFloat {
        return max(0, min(1, (pt.x / view.bounds.width)))
    }
}
