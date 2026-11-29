//
//  OtsuThresholdTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct OtsuThresholdTests {

    @Test func bimodalFieldSplitsBetweenModes() {
        // The two Gray-Scott states at f = 0.055, k = 0.062.
        var values = [Double](repeating: 0.03, count: 600)
        values += [Double](repeating: 0.47, count: 400)
        let field = ScalarField(width: 25, height: 40, values: values)

        let level = OtsuThreshold.value(for: field)

        #expect(level > 0.03)
        #expect(level < 0.47)
    }

    @Test func constantFieldReturnsItsValue() {
        let field = ScalarField(width: 4, height: 4, values: [Double](repeating: 0.2, count: 16))
        #expect(OtsuThreshold.value(for: field) == 0.2)
    }
}
