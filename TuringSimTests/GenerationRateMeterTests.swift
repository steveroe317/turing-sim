//
//  GenerationRateMeterTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct GenerationRateMeterTests {

    @Test func emptyMeterReportsZero() {
        #expect(GenerationRateMeter().rate == 0)
    }

    @Test func averagesTotalGenerationsOverTotalTime() {
        var meter = GenerationRateMeter(capacity: 10)
        meter.record(generations: 50, over: .milliseconds(10))
        meter.record(generations: 50, over: .milliseconds(30))
        // 100 generations in 0.04 s.
        #expect(abs(meter.rate - 2500) < 1e-9)
    }

    @Test func framesThatAdvanceNothingAreIgnored() {
        var meter = GenerationRateMeter(capacity: 10)
        meter.record(generations: 50, over: .milliseconds(10))
        // A paused frame returns almost at once.
        meter.record(generations: 0, over: .microseconds(5))
        #expect(abs(meter.rate - 5000) < 1e-9)
    }

    @Test func onlyTheMostRecentFramesCount() {
        var meter = GenerationRateMeter(capacity: 2)
        meter.record(generations: 50, over: .seconds(1))
        meter.record(generations: 50, over: .milliseconds(10))
        meter.record(generations: 50, over: .milliseconds(10))
        // The one-second frame has been replaced.
        #expect(abs(meter.rate - 5000) < 1e-9)
    }
}
