//
//  IsoContour.swift
//  TuringSim
//

import Foundation

/// A single isoline, in field coordinates.
nonisolated struct IsoContour: Sendable {
    var points: [FieldPoint]
    /// False only in degenerate cases; the extractor pads the field so that
    /// every contour closes rather than running off the edge.
    var isClosed: Bool

    init(points: [FieldPoint], isClosed: Bool = true) {
        self.points = points
        self.isClosed = isClosed
    }

    var pointCount: Int { points.count }

    var centroid: FieldPoint {
        guard !points.isEmpty else { return FieldPoint(x: 0, y: 0) }
        var sum = FieldPoint(x: 0, y: 0)
        for point in points {
            sum = sum + point
        }
        return sum / Double(points.count)
    }

    func scaled(by factor: Double) -> IsoContour {
        IsoContour(points: points.map { $0.scaled(by: factor) }, isClosed: isClosed)
    }
}
