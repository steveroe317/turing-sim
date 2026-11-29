//
//  SVGPathBuilderTests.swift
//  TuringSimTests
//

import Foundation
import Testing
@testable import TuringSim

struct SVGPathBuilderTests {

    private let square = IsoContour(points: [
        FieldPoint(x: 0.5, y: 0.25),
        FieldPoint(x: 10.125, y: -0.001),
        FieldPoint(x: 10, y: 10),
        FieldPoint(x: 1234.5, y: 10),
    ])

    @Test func polylineIsRelativeAndCompact() {
        let builder = SVGPathBuilder(decimalPlaces: 2, smoothing: .polyline)

        let data = builder.pathData(for: [square])

        // Leading zeros dropped, ".25" runs on after ".5", "-" needs no
        // separator, and the repeated "l" is implied.
        #expect(data == "M.5.25l9.63-.25-.13 10 1224.5 0Z")
    }

    @Test func negativeZeroIsWrittenAsZero() {
        let builder = SVGPathBuilder(decimalPlaces: 1, smoothing: .polyline)
        let contour = IsoContour(points: [
            FieldPoint(x: -0.01, y: 0), FieldPoint(x: 1, y: 0), FieldPoint(x: 1, y: 1),
        ])

        #expect(!builder.pathData(for: [contour]).contains("-0"))
    }

    @Test func scaleIsApplied() {
        let builder = SVGPathBuilder(smoothing: .polyline)
        let contour = IsoContour(points: [
            FieldPoint(x: 1, y: 0), FieldPoint(x: 2, y: 0), FieldPoint(x: 2, y: 2),
        ])

        #expect(builder.pathData(for: [contour], scale: 10) == "M10 0l10 0 0 20Z")
    }

    @Test func polylineEndpointsMatchRoundedAbsolutePoints() {
        let contour = Self.wobblyRing(count: 40)
        let builder = SVGPathBuilder(decimalPlaces: 2, smoothing: .polyline)

        let parsed = PathDataParser.segments(builder.pathData(for: [contour]))

        let expected = contour.points.dropFirst().map { Self.rounded($0, places: 2) }
        #expect(parsed.count == expected.count)
        for (segment, point) in zip(parsed, expected) {
            #expect(Self.distance(segment.end, point) < 1e-6)
        }
    }

    @Test(arguments: [0, 1, 2])
    func catmullRomMatchesTheAbsoluteCurveWithinRounding(places: Int) {
        let contour = Self.wobblyRing(count: 40)
        let builder = SVGPathBuilder(decimalPlaces: places, smoothing: .catmullRom)
        let data = builder.pathData(for: [contour])
        let unit = 1 / Self.power(places)

        let parsed = PathDataParser.segments(data)
        #expect(parsed.count == contour.points.count)
        #expect(data.filter { $0 == "c" }.count == 1)
        #expect(data.filter { $0 == "s" }.count == 1)

        let points = contour.points
        let count = points.count
        for (index, segment) in parsed.enumerated() {
            let p0 = points[(index - 1 + count) % count]
            let p1 = points[index]
            let p2 = points[(index + 1) % count]
            let p3 = points[(index + 2) % count]
            let control1 = p1 + (p2 - p0) / 6.0
            let control2 = p2 - (p3 - p1) / 6.0

            #expect(Self.distance(segment.end, Self.rounded(p2, places: places)) < 1e-6)
            #expect(Self.distance(segment.control2, Self.rounded(control2, places: places)) < 1e-6)
            // Reflected from rounded values, so it may sit a unit or so off.
            #expect(Self.distance(segment.control1, control1) <= 1.5 * unit + 1e-6)
        }
    }

    @Test func openCatmullRomClampsItsEndsAndMatchesTheAbsoluteCurve() {
        let points = Self.wobblyRing(count: 40).points.prefix(25).map(\.self)
        let contour = IsoContour(points: points, isClosed: false)
        let data = SVGPathBuilder(decimalPlaces: 2).pathData(for: [contour])

        let parsed = PathDataParser.segments(data)
        #expect(!data.contains("Z"))
        #expect(parsed.count == points.count - 1)

        let last = points.count - 1
        for (index, segment) in parsed.enumerated() {
            let p0 = points[max(index - 1, 0)]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = points[min(index + 2, last)]

            #expect(Self.distance(segment.end, Self.rounded(p2, places: 2)) < 1e-6)
            #expect(Self.distance(segment.control2, p2 - (p3 - p1) / 6.0) <= 0.005 + 1e-6)
            #expect(Self.distance(segment.control1, p1 + (p2 - p0) / 6.0) <= 0.015 + 1e-6)
        }
    }

    @Test func borderRunsAreStraightAndCurvesStayInside() {
        // A disc cut off by the left edge: its contour runs down the border.
        let field = FieldTestSupport.discs(size: 21, centers: [(x: 0, y: 10)], radius: 6)
        var vectorizer = PatternVectorizer()
        vectorizer.threshold = 0.5
        vectorizer.canvasSize = 20
        let traced = vectorizer.trace(field: field)

        let bordered = PathDataParser.segments(vectorizer.render(traced).pathData)
        let unbordered = PathDataParser.segments(
            SVGPathBuilder(decimalPlaces: 2).pathData(
                for: ContourSimplifier.simplified(traced.contours, tolerance: 0.2),
                scale: traced.scale
            )
        )

        // Without the extent, the corners where the disc meets the edge
        // bend outside the field: the notch this guards against.
        #expect(unbordered.contains { min($0.control1.x, $0.control2.x) < -1e-6 })

        let alongBorder = bordered.filter { $0.start.x == 0 && $0.end.x == 0 }
        #expect(!alongBorder.isEmpty)
        for segment in alongBorder {
            #expect(segment.control1 == segment.end && segment.control2 == segment.end)
        }
        for segment in bordered {
            #expect(min(segment.control1.x, segment.control2.x) >= -1e-6)
        }
    }

    // MARK: Support

    private static func wobblyRing(count: Int) -> IsoContour {
        let points = (0..<count).map { index in
            let angle = Double(index) / Double(count) * 2 * .pi
            let radius = 300 + 37.37 * sin(5 * angle)
            return FieldPoint(x: 512 + radius * cos(angle), y: 512 + radius * sin(angle))
        }
        return IsoContour(points: points, isClosed: true)
    }

    private static func power(_ places: Int) -> Double {
        (0..<places).reduce(1.0) { value, _ in value * 10 }
    }

    private static func rounded(_ point: FieldPoint, places: Int) -> FieldPoint {
        let factor = power(places)
        return FieldPoint(
            x: (point.x * factor).rounded() / factor,
            y: (point.y * factor).rounded() / factor
        )
    }

    private static func distance(_ a: FieldPoint, _ b: FieldPoint) -> Double {
        let offset = a - b
        return max(abs(offset.x), abs(offset.y))
    }
}
