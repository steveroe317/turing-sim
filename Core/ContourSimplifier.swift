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

    /// - Parameters:
    ///   - tolerance: Maximum deviation, in grid cells. Multiply by
    ///     `canvasSize / (cellsPerEdge - 1)` to read it in output points.
    ///   - extent: The field's far corner, `(width - 1, height - 1)`. When
    ///     given, the points where a contour joins or leaves the field's
    ///     border are always kept. Otherwise decimation can merge the end of a
    ///     border run with a crossing just inside the edge, and the path
    ///     builder no longer sees a straight border segment there.
    static func simplified(
        _ contour: IsoContour,
        tolerance: Double,
        extent: FieldPoint? = nil
    ) -> IsoContour {
        guard tolerance > 0, contour.points.count > 3 else { return contour }

        if contour.isClosed {
            return IsoContour(
                points: simplifiedRing(contour.points, tolerance: tolerance, extent: extent),
                isClosed: true
            )
        }

        let pinned = extent.map { borderJunctions(in: contour.points, extent: $0, isClosed: false) }
        return IsoContour(
            points: douglasPeucker(contour.points, tolerance: tolerance, pinned: pinned),
            isClosed: false
        )
    }

    static func simplified(
        _ contours: [IsoContour],
        tolerance: Double,
        minimumPointCount: Int = 3,
        extent: FieldPoint? = nil
    ) -> [IsoContour] {
        contours
            .map { simplified($0, tolerance: tolerance, extent: extent) }
            .filter { $0.points.count >= minimumPointCount }
    }

    /// Marks border points whose neighbour on either side is not on the same
    /// side of the field: the ends of each border run, and corners.
    private static func borderJunctions(
        in points: [FieldPoint],
        extent: FieldPoint,
        isClosed: Bool
    ) -> [Bool] {
        let edges = points.map { $0.borderEdges(extent: extent) }
        let count = points.count

        return edges.indices.map { index in
            let here = edges[index]
            guard here != 0 else { return false }
            if here.nonzeroBitCount > 1 { return true }

            let before = isClosed || index > 0 ? edges[(index - 1 + count) % count] : 0
            let after = isClosed || index < count - 1 ? edges[(index + 1) % count] : 0
            return here & before == 0 || here & after == 0
        }
    }

    /// A closed ring has no natural endpoints, so anchor the run at the point
    /// farthest from the centroid. That choice depends only on the geometry,
    /// which keeps repeated exports of the same field byte-identical.
    private static func simplifiedRing(
        _ points: [FieldPoint],
        tolerance: Double,
        extent: FieldPoint?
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
        let pinned = extent.map { extent in
            let junctions = borderJunctions(in: rotated, extent: extent, isClosed: true)
            return junctions + [junctions[0]]
        }
        var simplified = douglasPeucker(closed, tolerance: tolerance, pinned: pinned)

        if simplified.count > 1, simplified[0] == simplified[simplified.count - 1] {
            simplified.removeLast()
        }
        return simplified
    }

    /// Iterative Douglas-Peucker. Deliberately not recursive: a single contour
    /// here can carry thousands of points, and the worst case is linear depth.
    ///
    /// `pinned` points are always kept; each stretch between them is
    /// decimated on its own.
    private static func douglasPeucker(
        _ points: [FieldPoint],
        tolerance: Double,
        pinned: [Bool]? = nil
    ) -> [FieldPoint] {
        let count = points.count
        guard count > 2 else { return points }

        var keep = pinned ?? [Bool](repeating: false, count: count)
        keep[0] = true
        keep[count - 1] = true

        let anchors = keep.indices.filter { keep[$0] }
        var stack: [(Int, Int)] = zip(anchors, anchors.dropFirst()).map { ($0, $1) }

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
