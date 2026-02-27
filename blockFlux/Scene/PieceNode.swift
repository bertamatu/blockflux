import SceneKit
import Foundation

class PieceNode: SCNNode {
    let shape: Shape
    let tileSize: CGFloat
    let gap: CGFloat
    
    init(shape: Shape, tileSize: CGFloat, gap: CGFloat) {
        self.shape = shape
        self.tileSize = tileSize
        self.gap = gap
        super.init()
        
        buildGeometry()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func buildGeometry() {
        let mat = SCNMaterial()
        // Provide some colors based on colorRef 
        let colors: [UIColor] = [.cyan, .yellow, .purple, .green, .red, .orange, .blue]
        let color = colors[shape.colorRef % colors.count]
        
        mat.diffuse.contents = color
        mat.emission.contents = color.withAlphaComponent(0.3)
        
        for coord in shape.localCoordinates {
            let box = SCNBox(width: tileSize, height: tileSize, length: tileSize * 0.2, chamferRadius: 0.1)
            box.materials = [mat]
            
            let node = SCNNode(geometry: box)
            
            // X and Y offset from the center of the piece
            let xOffset = Float(coord.x) * Float(tileSize + gap)
            let yOffset = Float(coord.y) * Float(tileSize + gap)
            
            node.position = SCNVector3(xOffset, yOffset, 0)
            self.addChildNode(node)
        }
        
        // Give the entire group a name so hit testing knows this is a piece
        self.name = "Piece_\(shape.name)"
    }
}
