//
//  IsoContourExtractorTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct IsoContourExtractorTests {

    @Test func discYieldsOneClosedRingAtItsRadius() throws {
        let field = FieldTestSupport.discs(size: 41, centers: [(20, 20)], radius: 10)

        let contours = IsoContourExtractor.contours(in: field, threshold: 0.5)

        let ring = try #require(contours.first)
        #expect(contours.count == 1)
        #expect(ring.isClosed)
        for point in ring.points {
            let dx = point.x - 20
            let dy = point.y - 20
            let distance = (dx * dx + dy * dy).squareRoot()
            #expect(abs(distance - 10) < 1.0)
        }
    }

    @Test func blobTouchingTheEdgeStillCloses() {
        let field = FieldTestSupport.discs(size: 30, centers: [(0, 15)], radius: 8)

        let contours = IsoContourExtractor.contours(in: field, threshold: 0.5)

        #expect(contours.count == 1)
        #expect(contours.first?.isClosed == true)
        // Points on the cut edge are clamped back onto the field.
        let allOnField = contours.allSatisfy { contour in
            contour.points.allSatisfy { $0.x >= 0 && $0.y >= 0 }
        }
        #expect(allOnField)
    }

    @Test func separateBlobsYieldSeparateRings() {
        let field = FieldTestSupport.discs(
            size: 60,
            centers: [(15, 15), (45, 45)],
            radius: 8
        )

        let contours = IsoContourExtractor.contours(in: field, threshold: 0.5)

        #expect(contours.count == 2)
    }

    @Test func outputIsDeterministic() {
        let field = FieldTestSupport.discs(
            size: 60,
            centers: [(15, 15), (45, 45), (15, 45)],
            radius: 8
        )

        let first = IsoContourExtractor.contours(in: field, threshold: 0.5)
        let second = IsoContourExtractor.contours(in: field, threshold: 0.5)

        #expect(first.map(\.points) == second.map(\.points))
    }

    @Test func uniformFieldTracesItsBorderOrNothing() {
        let field = ScalarField(width: 10, height: 10, values: [Double](repeating: 1, count: 100))
        // Padding sits below threshold, so a fully-above field is one border ring.
        #expect(IsoContourExtractor.contours(in: field, threshold: 0.5).count == 1)
        #expect(IsoContourExtractor.contours(in: field, threshold: 2).isEmpty)
    }
}
