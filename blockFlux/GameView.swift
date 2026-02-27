import SwiftUI
import Combine
import UIKit

// MARK: - GameView

struct GameView: View {
    @StateObject private var holder = SceneHolder()

    @State private var tray:          [Shape] = []
    @State private var draggingIndex: Int     = -1
    @State private var displayScore:  Int     = 0
    @State private var showGameOver:  Bool    = false
    @State private var finalScore:    Int     = 0
    @State private var beltFlash:     Int     = 0
    @State private var beltCount:     Int     = 0

    init() {}

    var body: some View {
        ZStack(alignment: .top) {

            // ── 3D Scene (owns all gestures via TouchRouter) ───────────────
            SceneViewWrapper(scene: holder.scene)
                .edgesIgnoringSafeArea(.all)

            // ── Belt-clear flash ───────────────────────────────────────────
            if beltFlash % 2 == 1 {
                Color.cyan.opacity(0.14)
                    .edgesIgnoringSafeArea(.all)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            // ── HUD ────────────────────────────────────────────────────────
            VStack {
                headerBar
                Spacer()
                piecesTray
            }
        }
        .preferredColorScheme(.dark)
        // Subscriptions
        .onReceive(holder.scene.trayPublisher)          { shapes in withAnimation(.spring()) { tray = shapes } }
        .onReceive(holder.scene.draggingIndexPublisher) { idx in draggingIndex = idx }
        .onReceive(holder.scene.scorePublisher)         { s in withAnimation { displayScore = s } }
        .onReceive(holder.scene.clearedPublisher) { belts in
            withAnimation(.easeInOut(duration: 0.15)) { beltCount = belts; beltFlash += 1 }
            UIImpactFeedbackGenerator(style: belts > 1 ? .heavy : .medium).impactOccurred()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                withAnimation { beltCount = 0 }
                withAnimation(.easeInOut(duration: 0.1)) { beltFlash += 1 }
            }
        }
        .onReceive(holder.scene.gameOverPublisher) { fs in
            // Batch both updates so the sheet always sees the correct score
            withAnimation { finalScore = fs; showGameOver = true }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        .sheet(isPresented: $showGameOver) {
            GameOverView(score: finalScore) {
                showGameOver = false
                holder.scene.restart()
                displayScore = 0
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("BLOCKFLUX")
                    .font(.system(size: 22, weight: .heavy, design: .monospaced))
                    .foregroundColor(.cyan)
                    .shadow(color: .cyan.opacity(0.6), radius: 8)

                Text("SCORE")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.45))

                Text("\(displayScore)")
                    .font(.system(size: 30, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.4, dampingFraction: 0.6), value: displayScore)
            }
            Spacer()
            if beltCount > 0 {
                BeltBadge(count: beltCount).transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 56)
        .background(
            LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .top, endPoint: .bottom)
                .edgesIgnoringSafeArea(.top)
        )
    }

    // MARK: - Piece Tray (display-only — gestures handled by TouchRouter on the SCNView)

    private var piecesTray: some View {
        VStack(spacing: 6) {
            Text("DRAG TO CUBE · ALL PIECES MUST BE PLACED")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundColor(.white.opacity(0.3))
                .multilineTextAlignment(.center)

            // Single row of 5 pieces — x-position maps 1-to-1 to pickShapeIndex
            HStack(spacing: 8) {
                ForEach(Array(tray.enumerated()), id: \.offset) { idx, shape in
                    PiecePreview(
                        shape: shape,
                        isDimmed: draggingIndex != -1 && draggingIndex != idx
                    )
                    .frame(width: 62, height: 72)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.6), radius: 20, x: 0, y: -6)
            )
            .padding(.horizontal, 10)
        }
        .padding(.bottom, 40)
        .allowsHitTesting(false)
    }
}

// MARK: - Piece Preview

private struct PiecePreview: View {
    let shape:    Shape
    let isDimmed: Bool

    private let cell: CGFloat = 13
    private let gap:  CGFloat = 3

    var body: some View {
        let coords = shape.localCoordinates
        let xs  = coords.map { $0.x };  let ys = coords.map { $0.y }
        let minX = xs.min()!;  let minY = ys.min()!
        let cols = CGFloat(xs.max()! - minX + 1)
        let rows = CGFloat(ys.max()! - minY + 1)
        let w    = cols * (cell + gap) - gap
        let h    = rows * (cell + gap) - gap
        let maxY = ys.max()!

        let palette: [Color] = [.cyan, .yellow, .purple, .green, .red, .orange, .blue]
        let color = palette[shape.colorRef % palette.count]

        Canvas { ctx, size in
            let ox = (size.width  - w) / 2
            let oy = (size.height - h) / 2

            for c in coords {
                let cx = ox + CGFloat(c.x - minX) * (cell + gap)
                // Flip Y: game coords increase upward, canvas coords increase downward
                let cy = oy + CGFloat(maxY - c.y) * (cell + gap)
                let rect = CGRect(x: cx, y: cy, width: cell, height: cell)
                let path = Path(roundedRect: rect, cornerRadius: 3)
                ctx.fill(path, with: .color(color.opacity(isDimmed ? 0.25 : 1)))
                ctx.stroke(path, with: .color(.white.opacity(isDimmed ? 0.05 : 0.2)), lineWidth: 1)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: isDimmed)
    }
}

// MARK: - Belt Badge

private struct BeltBadge: View {
    let count: Int
    var body: some View {
        VStack(spacing: 2) {
            Text(count > 1 ? "×\(count) COMBO!" : "BELT!")
                .font(.system(size: 13, weight: .black, design: .monospaced))
                .foregroundColor(.black)
            Text("+\(count * 100)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(.black.opacity(0.7))
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.cyan)
            .shadow(color: .cyan.opacity(0.8), radius: 12))
    }
}

// MARK: - Game Over

private struct GameOverView: View {
    let score: Int
    let onRestart: () -> Void
    var body: some View {
        ZStack {
            Color.black.edgesIgnoringSafeArea(.all)
            VStack(spacing: 20) {
                Spacer()
                Text("GAME OVER")
                    .font(.system(size: 36, weight: .black, design: .monospaced))
                    .foregroundColor(.red)
                    .shadow(color: .red.opacity(0.7), radius: 16)

                VStack(spacing: 6) {
                    Text("FINAL SCORE")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.45))
                    Text("\(score)")
                        .font(.system(size: 64, weight: .heavy, design: .monospaced))
                        .foregroundColor(.cyan)
                        .shadow(color: .cyan.opacity(0.6), radius: 20)
                        .contentTransition(.numericText())
                }
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.cyan.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.cyan.opacity(0.2), lineWidth: 1)
                        )
                )
                .padding(.horizontal, 32)

                Spacer()
                Button(action: onRestart) {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.clockwise")
                        Text("PLAY AGAIN")
                    }
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                    .foregroundColor(.black)
                    .padding(.horizontal, 36).padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.cyan).shadow(color: .cyan.opacity(0.6), radius: 18))
                }
                .padding(.bottom, 60)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Scene Holder

class SceneHolder: ObservableObject {
    let scene = GameScene()
}

// MARK: - Helpers

private extension Array {
    /// Splits the array into chunks of the given size.
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map {
            Array(self[$0 ..< Swift.min($0 + size, count)])
        }
    }
}
