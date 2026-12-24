// Exports a known 10 x 20 x 30 cm box and checks the STL's size, axes and winding.
import Foundation

let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let source = folder.appendingPathComponent("box.usda")
let output = folder.appendingPathComponent("box.stl")

// Half-size mesh under a 2x parent, so the parent transform has to be applied.
try """
#usda 1.0
( metersPerUnit = 1
  upAxis = "Y" )
def Xform "Root" {
    double3 xformOp:scale = (2, 2, 2)
    uniform token[] xformOpOrder = ["xformOp:scale"]
    def Mesh "Box" {
        int[] faceVertexCounts = [3,3,3,3,3,3,3,3,3,3,3,3]
        int[] faceVertexIndices = [0,2,1, 0,3,2, 4,5,6, 4,6,7, 0,1,5, 0,5,4, 3,7,6, 3,6,2, 0,4,7, 0,7,3, 1,2,6, 1,6,5]
        point3f[] points = [(0,0,0),(0.05,0,0),(0.05,0.1,0),(0,0.1,0),(0,0,0.15),(0.05,0,0.15),(0.05,0.1,0.15),(0,0.1,0.15)]
        uniform token subdivisionScheme = "none"
    }
}
""".write(to: source, atomically: true, encoding: .utf8)

try STLExporter.export(model: source, to: output)
let data = [UInt8](try Data(contentsOf: output))

func word(_ offset: Int) -> UInt32 {
    (0..<4).reduce(0) { $0 | UInt32(data[offset + $1]) << (8 * UInt32($1)) }
}
let count = Int(word(80))
var low = SIMD3<Float>(repeating: .infinity), high = -low, volume: Float = 0
for t in 0..<count {
    let v = (0..<3).map { corner -> SIMD3<Float> in
        let at = 84 + t * 50 + 12 + corner * 12
        return SIMD3(Float(bitPattern: word(at)), Float(bitPattern: word(at + 4)), Float(bitPattern: word(at + 8)))
    }
    for p in v { low = pointwiseMin(low, p); high = pointwiseMax(high, p) }
    let (a, b, c) = (v[0], v[1], v[2])
    volume += (a.x * (b.y * c.z - b.z * c.y) + a.y * (b.z * c.x - b.x * c.z) + a.z * (b.x * c.y - b.y * c.x)) / 6
}
let size = high - low
print("triangles \(count), size \(size) mm, volume \(volume) mm3")
precondition(data.count == 84 + count * 50 && count == 12)
precondition(abs(size.x - 100) < 0.01 && abs(size.y - 300) < 0.01 && abs(size.z - 200) < 0.01)
precondition(abs(volume - 6_000_000) < 100, "faces must point outwards")
print("STL check passed")
