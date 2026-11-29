//
//  FieldTestSupport.swift
//  TuringSimTests
//

@testable import TuringSim

/// Builders for small synthetic fields used across the vectoriser tests.
enum FieldTestSupport {
    /// A field that is `inside` within `radius` of each centre and `outside`
    /// elsewhere.
    static func discs(
        size: Int,
        centers: [(x: Double, y: Double)],
        radius: Double,
        inside: Double = 1,
        outside: Double = 0
    ) -> ScalarField {
        var values = [Double]()
        values.reserveCapacity(size * size)
        for x in 0..<size {
            for y in 0..<size {
                let isInside = centers.contains { center in
                    let dx = Double(x) - center.x
                    let dy = Double(y) - center.y
                    return (dx * dx + dy * dy).squareRoot() <= radius
                }
                values.append(isInside ? inside : outside)
            }
        }
        return ScalarField(width: size, height: size, values: values)
    }
}
