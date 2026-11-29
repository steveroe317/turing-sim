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
