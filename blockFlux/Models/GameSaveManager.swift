import Foundation

/// Lightweight persistence layer — saves/restores the board state and score to UserDefaults.
class GameSaveManager {
    private static let boardKey  = "blockflux.board"
    private static let scoreKey  = "blockflux.score"

    // MARK: - Save

    public static func save(board: Board, score: Int) {
        // Encode the board state as a flat array of dicts
        let encoded = board.state.map { (pos, block) -> [String: Int] in
            ["f": pos.face.rawValue, "x": pos.x, "y": pos.y, "c": block.colorRef]
        }
        UserDefaults.standard.set(encoded, forKey: boardKey)
        UserDefaults.standard.set(score, forKey: scoreKey)
    }

    // MARK: - Restore

    /// Returns `true` if a saved game was found and applied.
    @discardableResult
    public static func restore(into board: Board) -> (restored: Bool, score: Int) {
        guard let raw = UserDefaults.standard.array(forKey: boardKey) as? [[String: Int]] else {
            return (false, 0)
        }
        let savedScore = UserDefaults.standard.integer(forKey: scoreKey)

        for dict in raw {
            guard let fInt = dict["f"], let face = Face(rawValue: fInt),
                  let x = dict["x"], let y = dict["y"], let c = dict["c"] else { continue }
            let pos   = GridPosition(face, x, y)
            let block = Block(colorRef: c)
            _ = board.place(block, at: pos)
        }
        return (true, savedScore)
    }

    // MARK: - Clear

    public static func clear() {
        UserDefaults.standard.removeObject(forKey: boardKey)
        UserDefaults.standard.removeObject(forKey: scoreKey)
    }

    public static var hasSave: Bool {
        UserDefaults.standard.object(forKey: boardKey) != nil
    }
}
