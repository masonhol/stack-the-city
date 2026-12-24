import Foundation
import ModelIO
import simd

/// Writes a binary STL for 3D printing. Scans are in metres with Y up;
/// slicers expect millimetres with Z up.
enum STLExporter {
    enum Failure: LocalizedError {
        case noTriangles
        var errorDescription: String? { "The model has no surface to export." }
    }

    static func export(model: URL, to destination: URL) throws {
        let asset = MDLAsset(url: model)
        var body = Data()
        var count: UInt32 = 0

        for case let mesh as MDLMesh in asset.childObjects(of: MDLMesh.self) {
            guard let positions = mesh.vertexAttributeData(
                forAttributeNamed: MDLVertexAttributePosition, as: .float3) else { continue }
            let transform = MDLTransform.globalTransform(with: mesh, atTime: 0)

            func vertex(_ index: Int) -> SIMD3<Float> {
                let p = positions.dataStart.advanced(by: index * positions.stride)
                    .assumingMemoryBound(to: Float.self)
                let world = transform * SIMD4<Float>(p[0], p[1], p[2], 1)
                return SIMD3(world.x, -world.z, world.y) * 1000
            }

            for case let submesh as MDLSubmesh in mesh.submeshes ?? [] where submesh.geometryType == .triangles {
                let map = submesh.indexBuffer(asIndexType: .uInt32).map()
                let indices = map.bytes.assumingMemoryBound(to: UInt32.self)
                for start in stride(from: 0, to: submesh.indexCount - 2, by: 3) {
                    let corners = (0..<3).map { Int(indices[start + $0]) }
                    guard corners.allSatisfy({ $0 < mesh.vertexCount }) else { continue }
                    let (a, b, c) = (vertex(corners[0]), vertex(corners[1]), vertex(corners[2]))
                    let cross = simd_cross(b - a, c - a)
                    let length = simd_length(cross)
                    guard length > 0 else { continue }
                    for v in [cross / length, a, b, c] {
                        for value in [v.x, v.y, v.z] { append(value.bitPattern, to: &body) }
                    }
                    append(UInt16(0), to: &body)
                    count += 1
                }
            }
        }

        guard count > 0 else { throw Failure.noTriangles }
        var file = Data(count: 80)
        append(count, to: &file)
        file.append(body)
        try file.write(to: destination, options: .atomic)
    }

    private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
}
