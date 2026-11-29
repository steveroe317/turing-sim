//
//  FieldPoint.swift
//  TuringSim
//

import Foundation

/// A point in field coordinates, where one unit is one grid cell.
///
/// Deliberately not `CGPoint`: Core has no CoreGraphics dependency, and this
/// avoids the `CGFloat` conversions that would come with one.
nonisolated struct FieldPoint: Sendable, Equatable {
    var x: Double
    var y: Double

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    func scaled(by factor: Double) -> FieldPoint {
        FieldPoint(x: x * factor, y: y * factor)
    }

    /// Which sides of a field this point lies on, as a bit set: left 1,
    /// right 2, top 4, bottom 8. `extent` is the field's far corner,
    /// `(width - 1, height - 1)`.
    ///
    /// The contour extractor pads the field and clamps the padding crossings
    /// back onto its border, so a shape cut off by a crop or the canvas edge
    /// carries a run of points exactly on that border. Exact comparison is
    /// safe for the same reason: those coordinates are the clamp bounds.
    func borderEdges(extent: FieldPoint) -> UInt8 {
        var edges: UInt8 = 0
        if x == 0 { edges |= 1 }
        if x == extent.x { edges |= 2 }
        if y == 0 { edges |= 4 }
        if y == extent.y { edges |= 8 }
        return edges
    }

    static func - (lhs: FieldPoint, rhs: FieldPoint) -> FieldPoint {
        FieldPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    static func + (lhs: FieldPoint, rhs: FieldPoint) -> FieldPoint {
        FieldPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    static func * (lhs: FieldPoint, rhs: Double) -> FieldPoint {
        FieldPoint(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    static func / (lhs: FieldPoint, rhs: Double) -> FieldPoint {
        FieldPoint(x: lhs.x / rhs, y: lhs.y / rhs)
    }
}
