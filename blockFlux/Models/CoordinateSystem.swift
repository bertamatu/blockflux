import Foundation

/// Represents the 6 faces of the 3D Cube.
enum Face: Int, CaseIterable, Hashable {
    case front = 0
    case back
    case left
    case right
    case top
    case bottom
}

/// Represents a specific (x, y) tile on a specific Face.
/// (0, 0) is the bottom-left corner of any given face when looking at it directly.
struct GridPosition: Hashable {
    let face: Face
    let x: Int
    let y: Int
    
    init(_ face: Face, _ x: Int, _ y: Int) {
        self.face = face
        self.x = x
        self.y = y
    }
}

/// A global configuration object for the board.
struct BoardConfig {
    /// The size of the grid per face (e.g., 5 means a 5x5 grid).
    let gridSize: Int
    
    init(gridSize: Int = 5) {
        self.gridSize = gridSize
    }
}

/// Defines directions a block can move across the surface.
enum Direction {
    case up, down, left, right

    var opposite: Direction {
        switch self {
        case .right: return .left
        case .left:  return .right
        case .up:    return .down
        case .down:  return .up
        }
    }
}

/// Core math logic for moving around the surface of a 3D cube.
/// This handles wrapping over the edges.
class CoordinateMapper {
    let config: BoardConfig
    
    init(config: BoardConfig) {
        self.config = config
    }
    
    /// Given a starting position, calculates the new position if moving 1 step in `direction`.
    /// Handles wrapping over the edges to adjacent faces.
    func neighbor(from pos: GridPosition, direction: Direction) -> GridPosition? {
        let maxIdx = config.gridSize - 1
        
        switch direction {
        case .up:
            if pos.y < maxIdx { return GridPosition(pos.face, pos.x, pos.y + 1) }
            return wrapUp(from: pos)
        case .down:
            if pos.y > 0 { return GridPosition(pos.face, pos.x, pos.y - 1) }
            return wrapDown(from: pos)
        case .left:
            if pos.x > 0 { return GridPosition(pos.face, pos.x - 1, pos.y) }
            return wrapLeft(from: pos)
        case .right:
            if pos.x < maxIdx { return GridPosition(pos.face, pos.x + 1, pos.y) }
            return wrapRight(from: pos)
        }
    }
    
    // MARK: - Wrapping Logic
    
    private func wrapUp(from pos: GridPosition) -> GridPosition {
        let maxIdx = config.gridSize - 1
        let invertedX = maxIdx - pos.x

        switch pos.face {
        case .front:  return GridPosition(.top, pos.x, 0)
        case .back:   return GridPosition(.top, invertedX, maxIdx)
        case .left:   return GridPosition(.top, 0, pos.x)
        case .right:  return GridPosition(.top, maxIdx, invertedX)
        case .top:    return GridPosition(.back, invertedX, maxIdx)
        case .bottom: return GridPosition(.front, pos.x, 0)
        }
    }
    
    private func wrapDown(from pos: GridPosition) -> GridPosition {
        let maxIdx = config.gridSize - 1
        let invertedX = maxIdx - pos.x

        switch pos.face {
        case .front:  return GridPosition(.bottom, pos.x, maxIdx)
        case .back:   return GridPosition(.bottom, invertedX, 0)
        case .left:   return GridPosition(.bottom, 0, invertedX)
        case .right:  return GridPosition(.bottom, maxIdx, pos.x)
        case .top:    return GridPosition(.front, pos.x, maxIdx)
        case .bottom: return GridPosition(.back, invertedX, 0)
        }
    }
    
    private func wrapLeft(from pos: GridPosition) -> GridPosition {
        let maxIdx = config.gridSize - 1
        let invertedY = maxIdx - pos.y
        
        switch pos.face {
        case .front:  return GridPosition(.left, maxIdx, pos.y)
        case .back:   return GridPosition(.right, maxIdx, pos.y)
        case .left:   return GridPosition(.back, maxIdx, pos.y)
        case .right:  return GridPosition(.front, maxIdx, pos.y)
        case .top:    return GridPosition(.left, pos.y, maxIdx) // Looking down from top
        case .bottom: return GridPosition(.left, invertedY, 0)  // Looking up from bottom
        }
    }
    
    private func wrapRight(from pos: GridPosition) -> GridPosition {
        let maxIdx = config.gridSize - 1
        let invertedY = maxIdx - pos.y
        
        switch pos.face {
        case .front:  return GridPosition(.right, 0, pos.y)
        case .back:   return GridPosition(.left, 0, pos.y)
        case .left:   return GridPosition(.front, 0, pos.y)
        case .right:  return GridPosition(.back, 0, pos.y)
        case .top:    return GridPosition(.right, invertedY, maxIdx)
        case .bottom: return GridPosition(.right, pos.y, 0)
        }
    }
}
