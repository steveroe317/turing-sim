//
//  SimRefinementTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct SimRefinementTests {

    @Test func factorOneReproducesTheApp() {
        let refinement = SimRefinement()

        #expect(refinement.cellsPerEdge == 201)
        #expect(refinement.generations == 6000)
        #expect(refinement.f == 0.055)
        #expect(refinement.k == 0.062)
        #expect(refinement.r == 1.0)
        #expect(refinement.seedRadius == 5)
    }

    @Test func factorTwoScalesGridAndTimestep() {
        let refinement = SimRefinement(factor: 2)

        #expect(refinement.cellsPerEdge == 402)
        #expect(refinement.seedRadius == 10)
        #expect(refinement.generations == 24_000)
        #expect(refinement.f == 0.055 / 4)
        #expect(refinement.k == 0.062 / 4)
        #expect(refinement.r == 0.25)
        #expect(refinement.seedProbability == 0.0001 / 4)
        #expect(refinement.estimatedCellUpdates == 402 * 402 * 24_000)
    }
}
