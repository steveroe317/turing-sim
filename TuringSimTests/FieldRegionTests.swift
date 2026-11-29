//
//  FieldRegionTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct FieldRegionTests {

    @Test func centeredSquareIsCentred() {
        #expect(FieldRegion.centeredSquare(side: 160, in: 402) == FieldRegion(x: 121, y: 121, width: 160, height: 160))
    }

    @Test func centeredSquareLargerThanFieldIsClamped() {
        #expect(FieldRegion.centeredSquare(side: 500, in: 402) == FieldRegion(x: 0, y: 0, width: 402, height: 402))
    }

    @Test func clampedStaysInsideTheField() {
        let region = FieldRegion(x: 90, y: -5, width: 50, height: 20)
        #expect(region.clamped(toWidth: 100, height: 100) == FieldRegion(x: 90, y: 0, width: 10, height: 20))
    }

    @Test func croppedFieldKeepsSampleLayout() {
        let field = ScalarField(width: 3, height: 3, values: (0..<9).map(Double.init))
        let cropped = field.cropped(to: FieldRegion(x: 1, y: 1, width: 2, height: 2))

        #expect(cropped.values == [4, 5, 7, 8])
    }
}
