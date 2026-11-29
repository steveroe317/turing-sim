//
//  SVGPathBuilderTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct SVGPathBuilderTests {

    private let square = IsoContour(points: [
        FieldPoint(x: 0.5, y: 0.25),
        FieldPoint(x: 10.125, y: -0.001),
        FieldPoint(x: 10, y: 10),
        FieldPoint(x: 1234.5, y: 10),
    ])

    @Test func polylineUsesPointDecimalsWithoutGrouping() {
        let builder = SVGPathBuilder(decimalPlaces: 2, smoothing: .polyline)

        let data = builder.pathData(for: [square])

        #expect(data == "M0.5 0.25L10.13 0L10 10L1234.5 10Z")
    }

    @Test func negativeZeroIsWrittenAsZero() {
        let builder = SVGPathBuilder(decimalPlaces: 1, smoothing: .polyline)
        let contour = IsoContour(points: [
            FieldPoint(x: -0.01, y: 0), FieldPoint(x: 1, y: 0), FieldPoint(x: 1, y: 1),
        ])

        #expect(!builder.pathData(for: [contour]).contains("-0"))
    }

    @Test func catmullRomEmitsOneCubicPerClosedSegment() {
        let builder = SVGPathBuilder(smoothing: .catmullRom)

        let data = builder.pathData(for: [square])

        #expect(data.hasPrefix("M"))
        #expect(data.hasSuffix("Z"))
        #expect(data.filter { $0 == "C" }.count == square.points.count)
    }

    @Test func scaleIsApplied() {
        let builder = SVGPathBuilder(smoothing: .polyline)
        let contour = IsoContour(points: [
            FieldPoint(x: 1, y: 0), FieldPoint(x: 2, y: 0), FieldPoint(x: 2, y: 2),
        ])

        #expect(builder.pathData(for: [contour], scale: 10) == "M10 0L20 0L20 20Z")
    }
}
