//
//  ExportScheduleTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct ExportScheduleTests {

    @Test func defaultsExportOnlyTheFinalGeneration() {
        #expect(ExportSchedule(start: 6000, step: 6000, last: 6000).generations == [6000])
    }

    @Test func evenStepsEndOnTheLastWithoutDuplicating() {
        let schedule = ExportSchedule(start: 1000, step: 1000, last: 6000)
        #expect(schedule.generations == [1000, 2000, 3000, 4000, 5000, 6000])
    }

    @Test func unevenStepsAppendTheLast() {
        let schedule = ExportSchedule(start: 1000, step: 2500, last: 6000)
        #expect(schedule.generations == [1000, 3500, 6000])
    }

    @Test func startAtZeroIncludesTheSeedState() {
        let schedule = ExportSchedule(start: 0, step: 700, last: 2000)
        #expect(schedule.generations == [0, 700, 1400, 2000])
    }

    @Test func startPastTheEndExportsOnlyTheLast() {
        #expect(ExportSchedule(start: 9000, step: 1000, last: 6000).generations == [6000])
    }

    @Test func zeroLengthRunExportsGenerationZero() {
        // `--generations 0` makes the default step 0; it is treated as 1.
        let schedule = ExportSchedule(start: 0, step: 0, last: 0)
        #expect(schedule.step == 1)
        #expect(schedule.generations == [0])
    }

    @Test(arguments: [
        (0, "maze-00000"),
        (500, "maze-00500"),
        (99_999, "maze-99999"),
        (120_000, "maze-120000"),
    ])
    func fileStemPadsToAtLeastFiveDigits(generation: Int, expected: String) {
        #expect(ExportSchedule.fileStem(name: "maze", generation: generation) == expected)
    }

    @Test func fileStemUsesTheGivenName() {
        #expect(ExportSchedule.fileStem(name: "coral", generation: 12_000) == "coral-12000")
    }
}
