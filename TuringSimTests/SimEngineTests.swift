//
//  SimEngineTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

@SimActor
struct SimEngineTests {

    @Test func seededGeneratorIsReproducible() {
        var first = SeededGenerator(seed: 42)
        var second = SeededGenerator(seed: 42)
        var other = SeededGenerator(seed: 43)

        let a = (0..<8).map { _ in first.next() }
        let b = (0..<8).map { _ in second.next() }
        let c = (0..<8).map { _ in other.next() }

        #expect(a == b)
        #expect(a != c)
    }

    /// `--seeding center` relies on a fresh engine holding exactly one
    /// patch, centred, with nothing else seeded.
    @Test func freshEngineHasOnlyTheCentrePatch() {
        let engine = SimEngine(cellsPerEdge: 21, seedRadius: 2)
        let snapshot = engine.snapshot()

        var seeded = 0
        for x in 0..<21 {
            for y in 0..<21 {
                let value = snapshot.B[x * 21 + y]
                let inPatch = abs(x - 10) <= 2 && abs(y - 10) <= 2
                #expect(value == (inPatch ? 1.0 : 0.0))
                if value == 1.0 { seeded += 1 }
            }
        }
        #expect(seeded == 25)
        #expect(snapshot.generation == 0)
    }

    @Test func seededRunsAreReproducible() {
        func run() -> SimSnapshot {
            let engine = SimEngine(cellsPerEdge: 40, seedRadius: 2)
            engine.seedRandomly(probability: 0.01, randomSeed: 7)
            return engine.evolve(for: 20)
        }

        let first = run()
        let second = run()

        #expect(first.A == second.A)
        #expect(first.B == second.B)
    }

    /// The gather Laplacian must match the `DiffusionLink` scatter it replaced.
    @Test func gatherDiffusionMatchesOriginalScatter() {
        let engine = SimEngine(cellsPerEdge: 15, seedRadius: 2)
        engine.seedRandomly(probability: 0.05, randomSeed: 3)
        // Develop some structure so every stencil weight matters.
        engine.advance(by: 5)
        let before = engine.snapshot()

        let expected = Self.referenceStep(before, engine: engine)
        engine.advance(by: 1)
        let after = engine.snapshot()

        for index in after.A.indices {
            #expect(abs(after.A[index] - expected.A[index]) < 1e-12)
            #expect(abs(after.B[index] - expected.B[index]) < 1e-12)
        }
    }

    /// One generation computed the way `SimEngine` did before the patch:
    /// scatter each cell's value through its precomputed neighbour weights.
    private static func referenceStep(
        _ snapshot: SimSnapshot,
        engine: SimEngine
    ) -> (A: [Double], B: [Double]) {
        let n = snapshot.cellsPerEdge
        let A = snapshot.A
        let B = snapshot.B
        var diffusedA = [Double](repeating: 0, count: A.count)
        var diffusedB = [Double](repeating: 0, count: B.count)

        for w in 0..<n {
            for h in 0..<n {
                let source = w * n + h
                for dw in -1...1 {
                    for dh in -1...1 {
                        let target = ((w + dw + n) % n) * n + (h + dh + n) % n
                        let weight: Double
                        if dw == 0 && dh == 0 {
                            weight = -1
                        } else if dw == 0 || dh == 0 {
                            weight = 0.2
                        } else {
                            weight = 0.05
                        }
                        diffusedA[target] += A[source] * weight * engine.dA
                        diffusedB[target] += B[source] * weight * engine.dB
                    }
                }
            }
        }

        var nextA = A
        var nextB = B
        for j in A.indices {
            let aOnly = A[j] + diffusedA[j] + engine.f * (1.0 - A[j])
            let bOnly = B[j] + diffusedB[j] - (engine.f + engine.k) * B[j]
            let transfer = min(engine.r * A[j] * B[j] * B[j], aOnly)
            nextA[j] = aOnly - transfer
            nextB[j] = max(bOnly + transfer, 0.0)
        }
        return (nextA, nextB)
    }
}
