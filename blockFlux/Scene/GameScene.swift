import SceneKit
import Combine
import UIKit

class GameScene: SCNScene {
    private var cameraNode:  SCNNode!
    private var baseCubeNode: SCNNode!

    let config: BoardConfig
    let board:  Board
    let mapper: CoordinateMapper

    let tileSize: CGFloat = 1.0
    let gap:      CGFloat = 0.05

    // ── Publishers ──────────────────────────────────────────────────────────
    var scorePublisher    = PassthroughSubject<Int, Never>()
    var gameOverPublisher = PassthroughSubject<Int, Never>()
    var clearedPublisher  = PassthroughSubject<Int, Never>()
    /// Array of (shape, isUsed). SwiftUI tray observes this.
    var trayPublisher     = CurrentValueSubject<[Shape], Never>([])
    /// Index of the shape the player is currently dragging (-1 = none)
    var draggingIndexPublisher = CurrentValueSubject<Int, Never>(-1)

    private(set) var currentTray: [Shape] = []
    private var currentScore  = 0
    private var isGameOver    = false

    // ── Drag ghost ───────────────────────────────────────────────────────────
    private var dragShapeIndex: Int?                       = nil
    /// Tracks every (node, originalEmission) pair the ghost coloured,
    /// so we can restore exactly the original appearance on clear.
    private var ghostEntries: [(SCNNode, Any?)]            = []

    // MARK: - Init

    init(config: BoardConfig = BoardConfig()) {
        self.config = config
        self.board  = Board(config: config)
        self.mapper = CoordinateMapper(config: config)
        super.init()
        setupEnvironment()
        setupBaseCube()

        let restored = GameSaveManager.restore(into: board)
        if restored.restored {
            currentScore = restored.score
            scorePublisher.send(currentScore)
            repaintRestoredBlocks()
        } else {
            // Fresh game: seed the board with a few random obstacles
            seedBoard()
        }
        spawnNextTray()
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Restart

    func restart() {
        isGameOver   = false
        currentScore = 0
        GameSaveManager.clear()
        board.clear()
        baseCubeNode.childNodes.forEach { faceNode in
            faceNode.childNodes.forEach { tileNode in
                tileNode.childNodes.forEach { $0.removeFromParentNode() }
            }
        }
        seedBoard()
        spawnNextTray()
        scorePublisher.send(0)
    }

    // MARK: - Cube Rotation (called by TouchRouter)

    func rotateCube(dx: Float, dy: Float) {
        let speed: Float = 0.007
        baseCubeNode.eulerAngles = SCNVector3(
            baseCubeNode.eulerAngles.x + dy * speed,
            baseCubeNode.eulerAngles.y + dx * speed,
            baseCubeNode.eulerAngles.z
        )
    }

    // MARK: - Piece Drag API (called by TouchRouter)

    /// Returns the tray index for the slot under the given horizontal fraction (0…1),
    /// or nil if tray is empty.
    func pickShapeIndex(atFraction fraction: CGFloat) -> Int? {
        guard !currentTray.isEmpty else { return nil }
        let idx = Int((fraction * CGFloat(currentTray.count)).rounded(.towardZero))
        let clamped = max(0, min(currentTray.count - 1, idx))
        return clamped
    }

    /// Tell the scene which tray slot is being dragged (SwiftUI uses this to dim it).
    func setDraggingIndex(_ index: Int) {
        dragShapeIndex = index
        draggingIndexPublisher.send(index)
    }

    /// Update the ghost preview as the finger moves over the cube.
    func updateDragHighlight(atPoint pt: CGPoint, inView view: SCNView?) {
        guard let view = view else { return }
        let hits = view.hitTest(pt, options: [.searchMode: SCNHitTestSearchMode.all.rawValue])
        // Only consider tiles on faces currently visible to the camera
        guard let tileName = hits.first(where: {
            guard let name = $0.node.name, name.hasPrefix("tile_") else { return false }
            let parts = name.split(separator: "_")
            guard parts.count == 4, let fi = Int(parts[1]), let face = Face(rawValue: fi) else { return false }
            return isFaceVisible(face)
        })?.node.name else {
            clearGhost()
            return
        }
        if let idx = dragShapeIndex, idx < currentTray.count {
            showGhost(shape: currentTray[idx], anchorTile: tileName)
        } else {
            showGhost(shape: nil, anchorTile: tileName)
        }
    }

    /// Place the piece when the finger lifts.
    func commitDrop(shapeIndex: Int, atPoint pt: CGPoint, inView view: SCNView?) {
        defer {
            clearGhost()
            dragShapeIndex = nil
            draggingIndexPublisher.send(-1)
        }

        guard let view = view, shapeIndex < currentTray.count else { return }
        let shape = currentTray[shapeIndex]

        let hits = view.hitTest(pt, options: [.searchMode: SCNHitTestSearchMode.all.rawValue])
        // Only drop on visible faces
        guard let tileName = hits.first(where: {
            guard let name = $0.node.name, name.hasPrefix("tile_") else { return false }
            let parts = name.split(separator: "_")
            guard parts.count == 4, let fi = Int(parts[1]), let face = Face(rawValue: fi) else { return false }
            return isFaceVisible(face)
        })?.node.name else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return
        }

        let success = attemptDropShape(shape, ontoTileNode: tileName, trayIndex: shapeIndex)
        if success {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }

    /// Called when gesture is cancelled — just clear state.
    func cancelDrag() {
        clearGhost()
        dragShapeIndex = nil
        draggingIndexPublisher.send(-1)
    }

    // MARK: - Drop Core

    private func attemptDropShape(_ shape: Shape, ontoTileNode tileName: String, trayIndex: Int) -> Bool {
        guard !isGameOver else { return false }

        let parts = tileName.split(separator: "_")
        guard parts.count == 4,
              let faceInt = Int(parts[1]),
              let face    = Face(rawValue: faceInt),
              let startX  = Int(parts[2]),
              let startY  = Int(parts[3]) else { return false }

        let startPos = GridPosition(face, startX, startY)

        var targetPositions: [GridPosition] = []
        for localCoord in shape.localCoordinates {
            guard let pos = traverseScreenAligned(from: startPos, dx: localCoord.x, dy: localCoord.y) else { return false }
            targetPositions.append(pos)
        }

        for pos in targetPositions { if board.state[pos] != nil { return false } }

        let block = Block(colorRef: shape.colorRef)
        for pos in targetPositions { _ = board.place(block, at: pos) }

        placeBlocksVisually(colorRef: shape.colorRef, at: targetPositions)

        let cleared = board.detectAndClearBelts()
        if !cleared.isEmpty {
            let belts = inferBeltCount(from: cleared.count)
            // Exponential multi-clear bonus: each extra simultaneous clear multiplies the reward.
            // 1 belt: 150 + 15/tile  |  2 belts: 600 + 30/tile  |  3 belts: 1350 + 45/tile
            let beltBonus  = belts * belts * 150
            let tileBonus  = cleared.count * belts * 15
            currentScore  += beltBonus + tileBonus
            clearedPublisher.send(belts)
            scorePublisher.send(currentScore)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.visuallyClearBlocks(at: cleared) }
        }

        // Remove shape by index (avoids name collision between shapes of same type)
        currentTray.remove(at: trayIndex)

        // Award a small bonus per piece placed
        currentScore += shape.localCoordinates.count * 2
        scorePublisher.send(currentScore)

        if currentTray.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.spawnNextTray() }
        } else {
            trayPublisher.send(currentTray)
            // Mandatory placement: check immediately if any remaining piece is now unplaceable
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.checkGameOver() }
        }

        GameSaveManager.save(board: board, score: currentScore)
        return true
    }

    // MARK: - Ghost Preview

    /// Restores every node the ghost tinted to its original emission colour.
    private func clearGhost() {
        for (node, original) in ghostEntries {
            (node.geometry as? SCNBox)?.materials.first?.emission.contents = original
        }
        ghostEntries.removeAll()
    }

    /// Shows the full piece footprint anchored at `anchorTile`.
    /// - Cyan  : all landing tiles are free
    /// - Red   : any tile is occupied OR any coord falls off the cube
    /// The full shape is ALWAYS rendered (even when tiles are blocked)
    /// by applying the tint to both the tile node and any block child.
    private func showGhost(shape: Shape?, anchorTile: String) {
        clearGhost()

        let parts = anchorTile.split(separator: "_")
        guard parts.count == 4,
              let faceInt = Int(parts[1]),
              let face    = Face(rawValue: faceInt),
              let ax      = Int(parts[2]),
              let ay      = Int(parts[3]) else { return }
        let anchor = GridPosition(face, ax, ay)

        // Resolve every coordinate — don't break early so the full shape is always shown.
        var resolved: [(pos: GridPosition?, occupied: Bool)] = []
        var hasOffCube = false

        if let shape = shape {
            for c in shape.localCoordinates {
                if let pos = traverseScreenAligned(from: anchor, dx: c.x, dy: c.y) {
                    resolved.append((pos, board.state[pos] != nil))
                } else {
                    hasOffCube = true          // coord falls off the cube
                    resolved.append((nil, true))
                }
            }
        } else {
            resolved.append((anchor, board.state[anchor] != nil))
        }

        let allFree = !hasOffCube && resolved.allSatisfy { !$0.occupied }
        let ghostColor: UIColor = allFree
            ? .cyan.withAlphaComponent(0.45)
            : .red.withAlphaComponent(0.6)

        for entry in resolved {
            guard let pos = entry.pos else { continue }
            let name = "tile_\(pos.face.rawValue)_\(pos.x)_\(pos.y)"
            guard let tileNode = baseCubeNode.childNode(withName: name, recursively: true) else { continue }

            // Tint the tile itself
            tintNode(tileNode, with: ghostColor)

            // Tint any block sitting on top of this tile so the ghost is
            // visible even when the tile is occupied.
            tileNode.childNodes.forEach { tintNode($0, with: ghostColor) }
        }
    }

    /// Helper: records the node's original emission then applies `color`.
    private func tintNode(_ node: SCNNode, with color: UIColor) {
        guard let mat = (node.geometry as? SCNBox)?.materials.first else { return }
        ghostEntries.append((node, mat.emission.contents))
        mat.emission.contents = color
    }

    // MARK: - Spawning

    private func spawnNextTray() {
        currentTray = Array(Shapes.standard.shuffled().prefix(5))
        trayPublisher.send(currentTray)
    }

    /// Seeds the board with ~12 random single-tile blocks spread across all faces
    /// to make the start more challenging and visually interesting.
    private func seedBoard() {
        let palette: [Int] = [0, 1, 2, 3, 4, 5, 6]
        var seeded = 0
        let target = 12

        // Shuffle faces and positions so seeds are well-distributed
        let faces = Face.allCases.shuffled()
        for face in faces {
            guard seeded < target else { break }
            // Place 2 random tiles per face
            var facePositions = (0..<config.gridSize).flatMap { x in
                (0..<config.gridSize).map { y in GridPosition(face, x, y) }
            }.shuffled()

            var placedOnFace = 0
            while placedOnFace < 2, let pos = facePositions.popLast() {
                let colorRef = palette.randomElement()!
                let block = Block(colorRef: colorRef)
                _ = board.place(block, at: pos)
                placeBlocksVisually(colorRef: colorRef, at: [pos])
                placedOnFace += 1
                seeded += 1
            }
        }
    }

    // MARK: - Game Over

    /// Game over fires if ANY remaining tray piece cannot be placed anywhere on the board.
    /// This enforces mandatory placement — you can't just ignore an awkward piece.
    private func checkGameOver() {
        guard !isGameOver else { return }
        for shape in currentTray {
            var canFit = false
            outerLoop: for face in Face.allCases {
                for x in 0..<config.gridSize {
                    for y in 0..<config.gridSize {
                        if canPlace(shape: shape, at: GridPosition(face, x, y)) {
                            canFit = true
                            break outerLoop
                        }
                    }
                }
            }
            if !canFit {
                // This piece is stuck — game over
                isGameOver = true
                gameOverPublisher.send(currentScore)
                return
            }
        }
    }

    private func canPlace(shape: Shape, at start: GridPosition) -> Bool {
        for c in shape.localCoordinates {
            guard let pos = traverseScreenAligned(from: start, dx: c.x, dy: c.y) else { return false }
            if board.state[pos] != nil { return false }
        }
        return true
    }

    // MARK: - Face Visibility + Screen Alignment

    /// Returns the face-local Direction that best aligns with screen-right and screen-up
    /// for the given face at the current cube rotation.
    ///
    /// SceneKit's SCNMatrix4 is row-major: row 1 = local +X in world, row 2 = local +Y.
    /// Camera looks along -Z so: screen-right ≈ world +X, screen-up ≈ world +Y.
    private func screenAlignedAxes(for face: Face) -> (screenRight: Direction, screenUp: Direction) {
        let faceNodes = baseCubeNode.childNodes
        guard face.rawValue < faceNodes.count else { return (.right, .up) }
        let t = faceNodes[face.rawValue].worldTransform

        // Each row of the upper-left 3×3 is a face-local axis in world space.
        // Row 1 (m11,m12,m13) = local +X;  Row 2 (m21,m22,m23) = local +Y
        // Dot with screen-right  (world +X) = x-component of each row
        // Dot with screen-up     (world +Y) = y-component of each row
        let rightDots: [(Direction, Float)] = [
            (.right,  t.m11), (.left,  -t.m11),
            (.up,     t.m21), (.down,  -t.m21),
        ]
        let upDots: [(Direction, Float)] = [
            (.right,  t.m12), (.left,  -t.m12),
            (.up,     t.m22), (.down,  -t.m22),
        ]

        let screenRight = rightDots.max(by: { $0.1 < $1.1 })!.0
        let screenUp    = upDots.max(by:    { $0.1 < $1.1 })!.0
        return (screenRight, screenUp)
    }

    /// Traverses piece coordinates using screen-space axes so the piece always
    /// looks identical to the tray preview regardless of which face is targeted.
    private func traverseScreenAligned(from start: GridPosition, dx: Int, dy: Int) -> GridPosition? {
        let (screenRight, screenUp) = screenAlignedAxes(for: start.face)
        var current = start

        let dirX = dx >= 0 ? screenRight : screenRight.opposite
        for _ in 0..<abs(dx) {
            guard let next = mapper.neighbor(from: current, direction: dirX) else { return nil }
            current = next
        }
        let dirY = dy >= 0 ? screenUp : screenUp.opposite
        for _ in 0..<abs(dy) {
            guard let next = mapper.neighbor(from: current, direction: dirY) else { return nil }
            current = next
        }
        return current
    }

    /// Returns true if the face is currently facing toward the camera.
    /// Uses the dot product of the face's world-space outward normal with
    /// the camera position (camera is always at the origin in view space).
    func isFaceVisible(_ face: Face) -> Bool {
        // Find the face node among baseCubeNode's children.
        // Each face node's local Z axis is the outward normal.
        let faceNodes = baseCubeNode.childNodes
        // Face nodes are added in Face.allCases order in renderFace()
        guard face.rawValue < faceNodes.count else { return true }
        let faceNode = faceNodes[face.rawValue]

        // World-space outward normal = faceNode's world Z-axis (+Z in local space)
        let worldTransform = faceNode.worldTransform
        let normalX = worldTransform.m31
        let normalY = worldTransform.m32
        let normalZ = worldTransform.m33

        // Camera position in world space
        let camPos = cameraNode.worldPosition
        // Face centre in world space
        let facePos = faceNode.worldPosition

        // Vector from face centre toward camera
        let toCamX = camPos.x - facePos.x
        let toCamY = camPos.y - facePos.y
        let toCamZ = camPos.z - facePos.z

        // Dot product > 0 means face normal points toward camera → visible
        let dot = normalX * toCamX + normalY * toCamY + normalZ * toCamZ
        return dot > 0
    }

    // MARK: - Surface Math

    func traverseVector(from start: GridPosition, dx: Int, dy: Int) -> GridPosition? {
        var current = start
        let dirX: Direction = dx >= 0 ? .right : .left
        for _ in 0..<abs(dx) {
            guard let next = mapper.neighbor(from: current, direction: dirX) else { return nil }
            current = next
        }
        let dirY: Direction = dy >= 0 ? .up : .down
        for _ in 0..<abs(dy) {
            guard let next = mapper.neighbor(from: current, direction: dirY) else { return nil }
            current = next
        }
        return current
    }

    private func inferBeltCount(from count: Int) -> Int {
        max(1, count / (config.gridSize * 4))
    }

    // MARK: - Visuals

    private func placeBlocksVisually(colorRef: Int, at positions: [GridPosition]) {
        let palette: [UIColor] = [.cyan, .yellow, .systemPurple, .green, .red, .orange, .blue]
        let color = palette[colorRef % palette.count]

        for pos in positions {
            let name = "tile_\(pos.face.rawValue)_\(pos.x)_\(pos.y)"
            guard let tile = baseCubeNode.childNode(withName: name, recursively: true) else { continue }

            let mat               = SCNMaterial()
            mat.lightingModel     = .lambert
            mat.diffuse.contents  = color
            // No emission — emission causes color smearing artifacts during rotation

            let geo       = SCNBox(width: tileSize * 0.88, height: tileSize * 0.88,
                                   length: tileSize * 0.22, chamferRadius: 0.1)
            geo.materials = [mat]
            let node      = SCNNode(geometry: geo)
            node.name     = "block"
            node.position = SCNVector3(0, 0, Float(tileSize) * 0.13)
            node.scale    = SCNVector3(0.01, 0.01, 0.01)
            tile.addChildNode(node)

            SCNTransaction.begin()
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
            SCNTransaction.animationDuration = 0.18
            node.scale = SCNVector3(1, 1, 1)
            SCNTransaction.commit()
        }
    }

    private func repaintRestoredBlocks() {
        for (pos, block) in board.state { placeBlocksVisually(colorRef: block.colorRef, at: [pos]) }
    }

    private func visuallyClearBlocks(at positions: Set<GridPosition>) {
        for pos in positions {
            let name = "tile_\(pos.face.rawValue)_\(pos.x)_\(pos.y)"
            guard let tile = baseCubeNode.childNode(withName: name, recursively: true) else { continue }
            for child in tile.childNodes where child.name == "block" {
                let burst              = SCNParticleSystem()
                burst.birthRate        = 80
                burst.particleLifeSpan = 0.5
                burst.emissionDuration = 0.15
                burst.particleSize     = 0.08
                burst.particleColor    = child.geometry?.materials.first?.diffuse.contents as? UIColor ?? .cyan
                burst.spreadingAngle   = 180
                tile.addParticleSystem(burst)

                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.25
                child.opacity = 0
                child.scale   = SCNVector3(1.8, 1.8, 1.8)
                SCNTransaction.commit()
                let tileRef = tile
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                    child.removeFromParentNode()
                    tileRef.removeAllParticleSystems()  // clean up so they don't accumulate
                }
            }
        }
    }

    // MARK: - Scene Setup

    private func setupEnvironment() {
        background.contents = UIColor(red: 0.02, green: 0.02, blue: 0.08, alpha: 1)

        cameraNode          = SCNNode()
        cameraNode.camera   = SCNCamera()
        cameraNode.position = SCNVector3(0, 0, Float(config.gridSize) * 2.7)
        rootNode.addChildNode(cameraNode)

        let ambient = SCNNode(); ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.color = UIColor(white: 0.25, alpha: 1)
        rootNode.addChildNode(ambient)

        let dir = SCNNode(); dir.light = SCNLight()
        dir.light?.type  = .directional
        dir.light?.color = UIColor.white
        dir.eulerAngles  = SCNVector3(-Float.pi/4, -Float.pi/4, 0)
        rootNode.addChildNode(dir)

        let fill = SCNNode(); fill.light = SCNLight()
        fill.light?.type  = .directional
        fill.light?.color = UIColor(red: 0.1, green: 0.2, blue: 0.6, alpha: 1)
        fill.eulerAngles  = SCNVector3(Float.pi/2, 0, 0)
        rootNode.addChildNode(fill)
    }

    private func setupBaseCube() {
        baseCubeNode      = SCNNode()
        baseCubeNode.name = "BaseCube"
        rootNode.addChildNode(baseCubeNode)
        Face.allCases.forEach { renderFace($0) }
        baseCubeNode.eulerAngles = SCNVector3(Float.pi/8, Float.pi/6, 0)
    }

    private func renderFace(_ face: Face) {
        let faceNode = SCNNode()
        let offset   = Float(config.gridSize) * Float(tileSize + gap) / 2.0

        switch face {
        case .front:  faceNode.position = SCNVector3(0, 0, offset)
        case .back:   faceNode.position = SCNVector3(0, 0, -offset);  faceNode.eulerAngles = SCNVector3(0, Float.pi, 0)
        case .left:   faceNode.position = SCNVector3(-offset, 0, 0);  faceNode.eulerAngles = SCNVector3(0, -Float.pi/2, 0)
        case .right:  faceNode.position = SCNVector3(offset, 0, 0);   faceNode.eulerAngles = SCNVector3(0, Float.pi/2, 0)
        case .top:    faceNode.position = SCNVector3(0, offset, 0);   faceNode.eulerAngles = SCNVector3(-Float.pi/2, 0, 0)
        case .bottom: faceNode.position = SCNVector3(0, -offset, 0);  faceNode.eulerAngles = SCNVector3(Float.pi/2, 0, 0)
        }

        let total = Float(config.gridSize) * Float(tileSize + gap)
        let start = -total / 2.0 + Float(tileSize + gap) / 2.0

        for x in 0..<config.gridSize {
            for y in 0..<config.gridSize {
                let mat               = SCNMaterial()
                mat.lightingModel     = .lambert
                mat.diffuse.contents  = UIColor(white: 0.12, alpha: 1)
                mat.emission.contents = UIColor(red: 0.05, green: 0.08, blue: 0.2, alpha: 1)

                let tile  = SCNBox(width: tileSize, height: tileSize, length: 0.08, chamferRadius: 0.06)
                tile.materials = [mat]
                let node  = SCNNode(geometry: tile)
                node.name = "tile_\(face.rawValue)_\(x)_\(y)"
                node.position = SCNVector3(start + Float(x) * Float(tileSize + gap),
                                           start + Float(y) * Float(tileSize + gap), 0)
                faceNode.addChildNode(node)
            }
        }
        baseCubeNode.addChildNode(faceNode)
    }
}
