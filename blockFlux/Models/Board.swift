import Foundation

struct Block: Hashable {
    let colorRef: Int
}

class Board {
    let config: BoardConfig
    // Note: Board has its own mapper for standalone belt geometry — NOT used for placement.
    // Placement mapping goes through GameScene's mapper.

    /// Dictionary of placed blocks. Key is the grid position.
    private(set) var state: [GridPosition: Block] = [:]

    init(config: BoardConfig = BoardConfig()) {
        self.config = config
    }

    // MARK: - Mutation

    func place(_ block: Block, at pos: GridPosition) -> Bool {
        guard state[pos] == nil else { return false }
        state[pos] = block
        return true
    }

    func clear() {
        state.removeAll()
    }

    // MARK: - Belt / Line Detection

    /// Checks all line clears and returns every position that should be removed.
    /// Two-tier system:
    ///   Tier 1 – Per-face rows and columns (each earns 50 pts + 2×tile bonus)
    ///   Tier 2 – Full 4-face rings (each earns 100 pts + 5×tile bonus, stacked on top)
    func detectAndClearBelts() -> Set<GridPosition> {
        var cleared: Set<GridPosition> = []

        // ── Tier 1: Per-face row/column lines ──────────────────────────────
        for face in Face.allCases {
            // Rows (fixed y, all x)
            for y in 0..<config.gridSize {
                let row = (0..<config.gridSize).map { GridPosition(face, $0, y) }
                if row.allSatisfy({ state[$0] != nil }) {
                    cleared.formUnion(row)
                }
            }
            // Columns (fixed x, all y)
            for x in 0..<config.gridSize {
                let col = (0..<config.gridSize).map { GridPosition(face, x, $0) }
                if col.allSatisfy({ state[$0] != nil }) {
                    cleared.formUnion(col)
                }
            }
        }

        // ── Tier 2: Full 4-face equatorial rings ───────────────────────────
        // Horizontal rings (front→right→back→left at same y)
        for y in 0..<config.gridSize {
            let ring = horizontalRing(atY: y)
            // Only count if this ring isn't already partially cleared by Tier 1
            if ring.allSatisfy({ state[$0] != nil }) {
                cleared.formUnion(ring)
            }
        }

        // Vertical rings (front→top→back→bottom at same column x)
        for x in 0..<config.gridSize {
            let ring = verticalRing(atX: x)
            if ring.allSatisfy({ state[$0] != nil }) {
                cleared.formUnion(ring)
            }
        }

        // Transverse rings (left→top→right→bottom)
        for idx in 0..<config.gridSize {
            let ring = transverseRing(atIndex: idx)
            if ring.allSatisfy({ state[$0] != nil }) {
                cleared.formUnion(ring)
            }
        }

        // Remove all cleared blocks from state
        for pos in cleared { state.removeValue(forKey: pos) }
        return cleared
    }

    // MARK: - Ring Geometry

    private func horizontalRing(atY y: Int) -> [GridPosition] {
        let faces: [Face] = [.front, .right, .back, .left]
        return faces.flatMap { face in (0..<config.gridSize).map { GridPosition(face, $0, y) } }
    }

    private func verticalRing(atX x: Int) -> [GridPosition] {
        let n = config.gridSize
        let inv = n - 1 - x
        var ring: [GridPosition] = []
        // Front column going up
        for y in 0..<n { ring.append(GridPosition(.front, x, y)) }
        // Top face, row at bottom (y=0), going right
        for tx in 0..<n { ring.append(GridPosition(.top, tx, 0)) }
        // Back column going down (x is mirrored on back)
        for y in (0..<n).reversed() { ring.append(GridPosition(.back, inv, y)) }
        // Bottom face, row at top (y=n-1), going left
        for bx in (0..<n).reversed() { ring.append(GridPosition(.bottom, bx, n-1)) }
        return ring
    }

    private func transverseRing(atIndex idx: Int) -> [GridPosition] {
        let n = config.gridSize
        let inv = n - 1 - idx
        var ring: [GridPosition] = []
        for y in 0..<n      { ring.append(GridPosition(.left,   idx,  y)) }
        for x in 0..<n      { ring.append(GridPosition(.top,    x,    inv)) }
        for y in (0..<n).reversed() { ring.append(GridPosition(.right, inv, y)) }
        for x in (0..<n).reversed() { ring.append(GridPosition(.bottom, x, idx)) }
        return ring
    }
}
