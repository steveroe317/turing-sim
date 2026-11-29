//
//  ContourSimplifierTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct ContourSimplifierTests {

    @Test func collinearPointsCollapse() {
        let line = (0...10).map { FieldPoint(x: Double($0), y: 0) }
        let contour = IsoContour(points: line, isClosed: false)

        let simplified = ContourSimplifier.simplified(contour, tolerance: 0.1)

        #expect(simplified.points == [FieldPoint(x: 0, y: 0), FieldPoint(x: 10, y: 0)])
    }

    @Test func keptPointsStayWithinTolerance() throws {
        let field = FieldTestSupport.discs(size: 61, centers: [(30, 30)], radius: 20)
        let ring = try #require(IsoContourExtractor.contours(in: field, threshold: 0.5).first)
        let tolerance = 0.3

        let simplified = ContourSimplifier.simplified(ring, tolerance: tolerance)

        #expect(simplified.isClosed)
        #expect(simplified.points.count < ring.points.count)
        // Every original point must lie within tolerance of the simplified ring.
        let kept = simplified.points
        for point in ring.points {
            var nearest = Double.infinity
            for index in kept.indices {
                let start = kept[index]
                let end = kept[(index + 1) % kept.count]
                nearest = min(nearest, distance(from: point, toSegment: start, end))
            }
            #expect(nearest <= tolerance + 1e-9)
        }
    }

    @Test func zeroToleranceChangesNothing() {
        let points = [
            FieldPoint(x: 0, y: 0), FieldPoint(x: 1, y: 0.01),
            FieldPoint(x: 2, y: 0), FieldPoint(x: 2, y: 2),
        ]
        let contour = IsoContour(points: points)

        #expect(ContourSimplifier.simplified(contour, tolerance: 0).points == points)
    }

    private func distance(from point: FieldPoint, toSegment start: FieldPoint, _ end: FieldPoint) -> Double {
        let span = end - start
        let lengthSquared = span.x * span.x + span.y * span.y
        let offset = point - start
        let t = lengthSquared > 0
            ? min(1, max(0, (offset.x * span.x + offset.y * span.y) / lengthSquared))
            : 0
        let projection = start + span * t
        let delta = point - projection
        return (delta.x * delta.x + delta.y * delta.y).squareRoot()
    }
}
