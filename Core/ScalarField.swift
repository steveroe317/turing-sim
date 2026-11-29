//
//  ScalarField.swift
//  TuringSim
//

import Foundation

/// A rectangular grid of `Double` samples.
///
/// Storage matches the engine's convention: `index = x * height + y`, where `x`
/// runs across the screen and `y` down it. Keeping that layout means a snapshot
/// can be wrapped without reshuffling, and a vectorised export lines up with
/// what the Metal shaders draw.
nonisolated struct ScalarField: Sendable {
    let width: Int
    let height: Int
    private(set) var values: [Double]

    init(width: Int, height: Int, values: [Double]) {
        precondition(
            values.count == width * height,
            "ScalarField expects width * height values"
        )
        self.width = width
        self.height = height
        self.values = values
    }

    subscript(x: Int, y: Int) -> Double {
        get { values[x * height + y] }
        set { values[x * height + y] = newValue }
    }

    var minimum: Double { values.min() ?? 0 }
    var maximum: Double { values.max() ?? 0 }

    /// The activator/inhibitor ratio `B / (A + B)` used by the render views,
    /// clamped to 1.0 where both concentrations are zero.
    ///
    /// Worth knowing before thresholding: this does not span 0...1. In the
    /// default configuration the two stable states sit near 0.03 and 0.47, so
    /// a threshold of 0.5 selects almost nothing. Use ``OtsuThreshold``.
    static func levels(of snapshot: SimSnapshot) -> ScalarField {
        let edge = snapshot.cellsPerEdge
        var out = [Double](repeating: 1.0, count: snapshot.A.count)

        for index in 0..<snapshot.A.count {
            let total = snapshot.A[index] + snapshot.B[index]
            out[index] = total > 0 ? snapshot.B[index] / total : 1.0
        }

        return ScalarField(width: edge, height: edge, values: out)
    }

    /// The raw inhibitor concentration, for callers that want to threshold `B`
    /// directly rather than the normalised level.
    static func inhibitor(of snapshot: SimSnapshot) -> ScalarField {
        ScalarField(
            width: snapshot.cellsPerEdge,
            height: snapshot.cellsPerEdge,
            values: snapshot.B
        )
    }

    func cropped(to region: FieldRegion) -> ScalarField {
        let box = region.clamped(toWidth: width, height: height)
        var out = [Double]()
        out.reserveCapacity(box.width * box.height)

        for x in box.x..<(box.x + box.width) {
            for y in box.y..<(box.y + box.height) {
                out.append(self[x, y])
            }
        }

        return ScalarField(width: box.width, height: box.height, values: out)
    }
}
