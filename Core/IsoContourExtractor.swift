//
//  IsoContourExtractor.swift
//  TuringSim
//

import Foundation

/// Marching squares over a ``ScalarField``, producing closed isolines with
/// sub-pixel accuracy.
///
/// Two details are worth knowing.
///
/// **Padding.** The field is treated as if surrounded by a one-cell border of
/// below-threshold values. Without it, a contour that runs off the domain comes
/// back as an open polyline, and closing that with a straight line cuts a
/// visible chord across the artwork.
///
/// **Edge keys, not coordinates.** Every crossing point lies on a known grid
/// edge, so segments are joined by matching integer edge identities rather than
/// by comparing interpolated floating-point coordinates. Exact matching, no
/// tolerance to tune.
nonisolated enum IsoContourExtractor {

    /// Identifies the grid edge a crossing sits on.
    ///
    /// A horizontal edge at `(x, y)` spans samples `(x, y)` to `(x + 1, y)`;
    /// a vertical edge spans `(x, y)` to `(x, y + 1)`.
    private struct EdgeKey: Hashable, Comparable {
        let isVertical: Bool
        let x: Int
        let y: Int

        static func < (lhs: EdgeKey, rhs: EdgeKey) -> Bool {
            if lhs.x != rhs.x { return lhs.x < rhs.x }
            if lhs.y != rhs.y { return lhs.y < rhs.y }
            return !lhs.isVertical && rhs.isVertical
        }
    }

    static func contours(
        in field: ScalarField,
        threshold: Double,
        minimumPointCount: Int = 8
    ) -> [IsoContour] {
        guard field.width > 1, field.height > 1 else { return [] }

        // One cell of virtual padding, safely below any real sample.
        let padValue = field.minimum - 1.0

        func sample(_ x: Int, _ y: Int) -> Double {
            guard x >= 0, x < field.width, y >= 0, y < field.height else {
                return padValue
            }
            return field[x, y]
        }

        var adjacency: [EdgeKey: [EdgeKey]] = [:]

        func connect(_ first: EdgeKey, _ second: EdgeKey) {
            adjacency[first, default: []].append(second)
            adjacency[second, default: []].append(first)
        }

        for x in -1..<field.width {
            for y in -1..<field.height {
                let c00 = sample(x, y)
                let c10 = sample(x + 1, y)
                let c01 = sample(x, y + 1)
                let c11 = sample(x + 1, y + 1)

                var caseIndex = 0
                if c00 > threshold { caseIndex |= 1 }
                if c10 > threshold { caseIndex |= 2 }
                if c11 > threshold { caseIndex |= 4 }
                if c01 > threshold { caseIndex |= 8 }

                if caseIndex == 0 || caseIndex == 15 { continue }

                // Edges of this cell.
                let near = EdgeKey(isVertical: false, x: x, y: y)        // c00–c10
                let far = EdgeKey(isVertical: false, x: x, y: y + 1)     // c01–c11
                let left = EdgeKey(isVertical: true, x: x, y: y)         // c00–c01
                let right = EdgeKey(isVertical: true, x: x + 1, y: y)    // c10–c11

                switch caseIndex {
                case 1: connect(left, near)
                case 2: connect(near, right)
                case 3: connect(left, right)
                case 4: connect(right, far)
                case 6: connect(near, far)
                case 7: connect(left, far)
                case 8: connect(far, left)
                case 9: connect(far, near)
                case 11: connect(far, right)
                case 12: connect(left, right)
                case 13: connect(near, right)
                case 14: connect(left, near)

                case 5, 10:
                    // Saddle. The cell centre decides which pair of corners the
                    // contour separates; use the mean of the four samples.
                    let centerAbove = (c00 + c10 + c01 + c11) / 4.0 > threshold
                    // Case 5 is c00/c11 above, case 10 is c10/c01 above.
                    let abovePairIsMainDiagonal = caseIndex == 5

                    if centerAbove == abovePairIsMainDiagonal {
                        // Isolate c10 and c01.
                        connect(near, right)
                        connect(far, left)
                    } else {
                        // Isolate c00 and c11.
                        connect(left, near)
                        connect(right, far)
                    }

                default:
                    break
                }
            }
        }

        func point(for edge: EdgeKey) -> FieldPoint {
            let startValue = sample(edge.x, edge.y)
            let endValue = edge.isVertical
                ? sample(edge.x, edge.y + 1)
                : sample(edge.x + 1, edge.y)

            let delta = endValue - startValue
            var t = abs(delta) < .ulpOfOne ? 0.5 : (threshold - startValue) / delta
            t = min(1.0, max(0.0, t))

            let rawX = edge.isVertical ? Double(edge.x) : Double(edge.x) + t
            let rawY = edge.isVertical ? Double(edge.y) + t : Double(edge.y)

            // Clamp the padding ring back onto the real field.
            return FieldPoint(
                x: min(Double(field.width - 1), max(0.0, rawX)),
                y: min(Double(field.height - 1), max(0.0, rawY))
            )
        }

        // Sorted starts keep ring order stable between runs; Swift's Dictionary
        // iteration order is seeded per process and would otherwise reshuffle
        // the output path for identical input.
        let starts = adjacency.keys.sorted()

        var visited = Set<EdgeKey>()
        var contours: [IsoContour] = []

        for start in starts {
            if visited.contains(start) { continue }

            var ring: [EdgeKey] = []
            var previous: EdgeKey?
            var current: EdgeKey? = start

            while let node = current, !visited.contains(node) {
                visited.insert(node)
                ring.append(node)

                let neighbours = adjacency[node] ?? []
                current = neighbours.first { $0 != previous }
                previous = node
            }

            guard ring.count >= minimumPointCount else { continue }

            let closed = (adjacency[ring[ring.count - 1]] ?? []).contains(ring[0])
            contours.append(
                IsoContour(points: ring.map(point(for:)), isClosed: closed)
            )
        }

        return contours
    }
}
