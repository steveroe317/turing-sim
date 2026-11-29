//
//  ThresholdSweepTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct ThresholdSweepTests {

    @Test func limitIsNotForcedWhenStepsMissIt() {
        let values = ThresholdSweep(start: 0.20, step: 0.03, limit: 0.30).values
        #expect(values.map(ThresholdSweep.suffix(for:)) == ["_200", "_230", "_260", "_290"])
    }

    @Test func exactHitOnTheLimitIsIncluded() {
        let values = ThresholdSweep(start: 0.20, step: 0.05, limit: 0.30).values
        #expect(values.map(ThresholdSweep.suffix(for:)) == ["_200", "_250", "_300"])
    }

    @Test func longSweepsDoNotDriftInTheirSuffixes() {
        let values = ThresholdSweep(start: 0.10, step: 0.01, limit: 0.30).values
        let expected = (10...30).map { "_\($0)0" }

        #expect(values.count == 21)
        #expect(values.map(ThresholdSweep.suffix(for:)) == expected)
    }

    @Test func startEqualToLimitGivesOneValue() {
        #expect(ThresholdSweep(start: 0.25, step: 0.05, limit: 0.25).values == [0.25])
    }

    @Test(arguments: [
        (0.25, "_250"),
        (0.05, "_050"),
        (0.0, "_000"),
        (0.999, "_999"),
        (0.26999999, "_270"),
    ])
    func suffixRoundsToThreeDecimals(threshold: Double, expected: String) {
        #expect(ThresholdSweep.suffix(for: threshold) == expected)
    }
}
