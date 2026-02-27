import Foundation

/// A single block coordinate relative to a shape's origin.
struct Coord: Hashable {
    let x: Int
    let y: Int
}

/// Defines a shape made of multiple blocks, relative to a centre origin (0,0).
struct Shape: Hashable {
    let name: String
    let localCoordinates: [Coord]
    let colorRef: Int

    init(name: String, coords: [(Int, Int)], colorRef: Int) {
        self.name = name
        self.localCoordinates = coords.map { Coord(x: $0.0, y: $0.1) }
        self.colorRef = colorRef
    }
}

struct Shapes {

    // MARK: - Tetrominos (4-cell) — all 7 classic pieces + rotations
    static let tetrominos: [Shape] = [

        // ── I (horizontal & vertical) ─────────────────────────────────────────
        Shape(name: "I-H",  coords: [(-1,0),(0,0),(1,0),(2,0)],              colorRef: 0),
        Shape(name: "I-V",  coords: [(0,-1),(0,0),(0,1),(0,2)],              colorRef: 0),

        // ── O (2x2 square) ────────────────────────────────────────────────────
        Shape(name: "O",    coords: [(0,0),(1,0),(0,1),(1,1)],               colorRef: 1),

        // ── T ─────────────────────────────────────────────────────────────────
        Shape(name: "T-U",  coords: [(-1,0),(0,0),(1,0),(0,-1)],             colorRef: 2),
        Shape(name: "T-D",  coords: [(-1,0),(0,0),(1,0),(0,1)],              colorRef: 2),
        Shape(name: "T-L",  coords: [(0,-1),(0,0),(0,1),(-1,0)],             colorRef: 2),
        Shape(name: "T-R",  coords: [(0,-1),(0,0),(0,1),(1,0)],              colorRef: 2),

        // ── S ─────────────────────────────────────────────────────────────────
        Shape(name: "S-H",  coords: [(0,0),(1,0),(0,1),(-1,1)],              colorRef: 3),
        Shape(name: "S-V",  coords: [(0,0),(0,1),(1,0),(1,-1)],              colorRef: 3),

        // ── Z ─────────────────────────────────────────────────────────────────
        Shape(name: "Z-H",  coords: [(-1,0),(0,0),(0,1),(1,1)],              colorRef: 4),
        Shape(name: "Z-V",  coords: [(0,0),(0,-1),(1,0),(1,1)],              colorRef: 4),

        // ── L ─────────────────────────────────────────────────────────────────
        Shape(name: "L-0",  coords: [(0,-1),(0,0),(0,1),(1,-1)],             colorRef: 5),
        Shape(name: "L-1",  coords: [(-1,0),(0,0),(1,0),(1,1)],              colorRef: 5),
        Shape(name: "L-2",  coords: [(-1,1),(0,1),(0,0),(0,-1)],             colorRef: 5),
        Shape(name: "L-3",  coords: [(-1,-1),(-1,0),(0,0),(1,0)],            colorRef: 5),

        // ── J ─────────────────────────────────────────────────────────────────
        Shape(name: "J-0",  coords: [(0,-1),(0,0),(0,1),(-1,-1)],            colorRef: 6),
        Shape(name: "J-1",  coords: [(-1,1),(-1,0),(0,0),(1,0)],             colorRef: 6),
        Shape(name: "J-2",  coords: [(1,1),(0,1),(0,0),(0,-1)],              colorRef: 6),
        Shape(name: "J-3",  coords: [(-1,0),(0,0),(1,0),(1,-1)],             colorRef: 6),
    ]

    // MARK: - Pentominos (5-cell) — curated challenging shapes
    static let pentominos: [Shape] = [

        // ── Plus cross ────────────────────────────────────────────────────────
        Shape(name: "+",    coords: [(0,0),(1,0),(-1,0),(0,1),(0,-1)],        colorRef: 1),

        // ── U ─────────────────────────────────────────────────────────────────
        Shape(name: "U-H",  coords: [(-1,0),(0,0),(1,0),(-1,1),(1,1)],        colorRef: 3),
        Shape(name: "U-V",  coords: [(0,-1),(0,0),(0,1),(1,-1),(1,1)],         colorRef: 3),

        // ── Long L (5) ────────────────────────────────────────────────────────
        Shape(name: "L5-V", coords: [(0,0),(0,1),(0,2),(0,3),(1,0)],           colorRef: 5),
        Shape(name: "L5-H", coords: [(0,0),(1,0),(2,0),(3,0),(0,1)],           colorRef: 5),
        Shape(name: "L5-V2",coords: [(0,0),(0,1),(0,2),(0,3),(-1,3)],          colorRef: 5),
        Shape(name: "L5-H2",coords: [(0,0),(1,0),(2,0),(3,0),(3,1)],           colorRef: 5),

        // ── N (zigzag 5) ──────────────────────────────────────────────────────
        Shape(name: "N-V",  coords: [(0,0),(0,1),(1,1),(1,2),(1,3)],           colorRef: 6),
        Shape(name: "N-H",  coords: [(0,0),(1,0),(1,1),(2,1),(3,1)],           colorRef: 6),

        // ── W staircase ───────────────────────────────────────────────────────
        Shape(name: "W",    coords: [(0,0),(1,0),(1,1),(2,1),(2,2)],           colorRef: 4),
        Shape(name: "W-2",  coords: [(0,2),(1,2),(1,1),(2,1),(2,0)],           colorRef: 4),

        // ── P (2x3 minus one corner) ──────────────────────────────────────────
        Shape(name: "P-0",  coords: [(0,0),(1,0),(0,1),(1,1),(0,2)],           colorRef: 2),
        Shape(name: "P-1",  coords: [(0,0),(1,0),(0,1),(1,1),(1,2)],           colorRef: 2),
    ]

    // MARK: - Full pool used by the game
    static let standard: [Shape] = pentominos
}
