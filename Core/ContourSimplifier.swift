//
//  ContourSimplifier.swift
//  TuringSim
//

import Foundation

/// Ramer-Douglas-Peucker decimation of extracted contours.
///
/// Marching squares emits a vertex on every grid edge it crosses, which for a
/// labyrinthine pattern runs to five figures. Decimation is where almost all
/// of the file size goes: on a 402-cell Cerebellum field, a tolerance of 0.2
/// cells cuts 13,110 points to 1,894 — about 76 KB instead of 516 KB — while
/// moving no point more than half a pixel on a 1024-point canvas.
nonisolated enum ContourSimplifier {

    /// - Parameter tolerance: Maximum deviation, in grid cells. Multiply by
    ///   `canvasSize / (cellsPerEdge - 1)` to read it in output points.
    static func simplified(_ contour: IsoContour, tolerance: Double) -> IsoContour {
        guard tolerance > 0, contour.points.count > 3 else { return contour }

        if contour.isClosed {
            return IsoContour(
                points: simplifiedRing(contour.points, tolerance: tolerance),
                isClosed: true
            )
        }

        return IsoContour(
            points: douglasPeucker(contour.points, tolerance: tolerance),
            isClosed: false
        )
    }

    static func simplified(
        _ contours: [IsoContour],
        tolerance: Double,
        minimumPointCount: Int = 3
    ) -> [IsoContour] {
        contours
            .map { simplified($0, tolerance: tolerance) }
            .filter { $0.points.count >= minimumPointCount }
    }

    /// A closed ring has no natural endpoints, so anchor the run at the point
    /// farthest from the centroid. That choice depends only on the geometry,
    /// which keeps repeated exports of the same field byte-identical.
    private static func simplifiedRing(
        _ points: [FieldPoint],
        tolerance: Double
    ) -> [FieldPoint] {
        var ring = points
        if let first = ring.first, let last = ring.last, first == last {
            ring.removeLast()
        }
        guard ring.count > 3 else { return ring }

        let center = IsoContour(points: ring).centroid
        var anchor = 0
        var bestDistance = -1.0
        for (index, point) in ring.enumerated() {
            let offset = point - center
            let distance = offset.x * offset.x + offset.y * offset.y
            if distance > bestDistance {
                bestDistance = distance
                anchor = index
            }
        }

        let rotated = Array(ring[anchor...] + ring[..<anchor])
        let closed = rotated + [rotated[0]]
        var simplified = douglasPeucker(closed, tolerance: tolerance)

        if simplified.count > 1, simplified[0] == simplified[simplified.count - 1] {
            simplified.removeLast()
        }
        return simplified
    }

    /// Iterative Douglas-Peucker. Deliberately not recursive: a single contour
    /// here can carry thousands of points, and the worst case is linear depth.
    private static func douglasPeucker(
        _ points: [FieldPoint],
        tolerance: Double
    ) -> [FieldPoint] {
        let count = points.count
        guard count > 2 else { return points }

        var keep = [Bool](repeating: false, count: count)
        keep[0] = true
        keep[count - 1] = true

        var stack: [(Int, Int)] = [(0, count - 1)]

        while let (startIndex, endIndex) = stack.popLast() {
            guard endIndex > startIndex + 1 else { continue }

            let start = points[startIndex]
            let end = points[endIndex]
            let span = end - start
            let spanLength = (span.x * span.x + span.y * span.y).squareRoot()

            var farthest = startIndex + 1
            var farthestDistance = -1.0

            for index in (startIndex + 1)..<endIndex {
                let offset = points[index] - start
                let distance: Double
                if spanLength < .ulpOfOne {
                    distance = (offset.x * offset.x + offset.y * offset.y).squareRoot()
                } else {
                    distance = abs(offset.x * span.y - offset.y * span.x) / spanLength
                }

                if distance > farthestDistance {
                    farthestDistance = distance
                    farthest = index
                }
            }

            if farthestDistance > tolerance {
                keep[farthest] = true
                stack.append((startIndex, farthest))
                stack.append((farthest, endIndex))
            }
        }

        return zip(points, keep).compactMap { $1 ? $0 : nil }
    }
}
