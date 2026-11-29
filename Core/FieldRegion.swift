//
//  FieldRegion.swift
//  TuringSim
//

import Foundation

/// A rectangular region of grid cells, in cell units.
///
/// Cropping before vectorising is the right way to make an icon: a full
/// 402-cell field is illegible below about 80 points, while a 160-cell window
/// of the same field stays readable down to 40 and carries a fraction of the
/// path nodes. Scaling the whole field down does not help, because the stripes
/// shrink with it.
nonisolated struct FieldRegion: Sendable, Equatable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int

    init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// A centred square window of the given size.
    static func centeredSquare(side: Int, in fieldSize: Int) -> FieldRegion {
        let origin = max(0, (fieldSize - side) / 2)
        let clamped = min(side, fieldSize)
        return FieldRegion(x: origin, y: origin, width: clamped, height: clamped)
    }

    /// Clipped to the bounds of a field of the given dimensions.
    func clamped(toWidth fieldWidth: Int, height fieldHeight: Int) -> FieldRegion {
        let originX = min(max(0, x), max(0, fieldWidth - 1))
        let originY = min(max(0, y), max(0, fieldHeight - 1))
        return FieldRegion(
            x: originX,
            y: originY,
            width: max(1, min(width, fieldWidth - originX)),
            height: max(1, min(height, fieldHeight - originY))
        )
    }
}
