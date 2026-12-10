//
//  File.swift
//  Turing
//
//  Created by Steve Roe on 11/15/25.
//

import Accelerate
import Foundation

@Observable
final class SimModel {

    var cellsPerEdge = 0
    
    var generation = 0
    var generationRate = 0.0
    
    let generationsPerFrame: Int = 50
    @ObservationIgnored private var rateMeter = GenerationRateMeter(capacity: 10)

    private var startRequested = false
    private var pauseRequested = false
    private var seedRequested = false
    private var resetRequested = false
    private var isSimRunning = true

    var f = 0.055
    var k = 0.062
    
    private var A: [Double] = []
    private var B: [Double] = []
    private var simTask: Task<Void, Error>?

    // MARK: - Simulation Engine
    
    init() {
        simTask = Task {
            let engine = await SimEngine()
            await loadSimParameters(from: engine)
            let clock = ContinuousClock()
            while true {
                await processSimParameterChanges(for: engine)
                let simCellsModified = await processRequestFlags(for: engine)
                isSimRunning = await engine.isRunning()
                if !isSimRunning {
                    // A paused engine does no work, so there is no rate to show.
                    generationRate = 0.0
                    if !simCellsModified {
                        try await Task.sleep(for: .milliseconds(50))
                        continue // Skip snapshot processing.
                    }
                }

                let start = clock.now
                let snapshot = await engine.evolve(for: generationsPerFrame)
                let elapsed = start.duration(to: clock.now)

                cellsPerEdge = snapshot.cellsPerEdge
                A = snapshot.A
                B = snapshot.B
                generation = snapshot.generation

                // evolve(for:) advances only a running engine. While paused it
                // just returns the seeded or reset grid for display, so that
                // frame mustn't be timed: crediting it with generationsPerFrame
                // made the rate spike after a reset.
                if isSimRunning {
                    rateMeter.record(generations: generationsPerFrame, over: elapsed)
                    generationRate = rateMeter.rate
                }
            }
        }
    }

    /// Runs on the main actor (SE-0371) so it can safely read the
    /// main actor-isolated `simTask` and stop the simulation loop.
    isolated deinit {
        simTask?.cancel()
    }
    
    // MARK: Simulation Engine Observation

    func cellLevel(w: Int, h: Int) -> Double {
        let j = w * cellsPerEdge + h
        return abLevel(a: A[j], b: B[j])
    }
    
    func getCellLevels() -> [Double] {
        var levels: [Double] = []
        levels.reserveCapacity(A.count)
        for (a, b) in zip(A, B) {
            levels.append(abLevel(a: a, b: b))
        }
        return levels
    }
    
    func getAFloats() -> [Float] {
        return vDSP.doubleToFloat(A)
    }
    
    func getBFloats() -> [Float] {
        return vDSP.doubleToFloat(B)
    }

    func isRunning() -> Bool {
        return isSimRunning
    }
    
    // MARK: Simulation Engine Control

    func start() {
        startRequested = true
    }

    func pause() {
        pauseRequested = true
    }

    func seedRandomly() {
        seedRequested = true
    }

    func reset() {
        resetRequested = true
    }
    
    // MARK: - Private Methods
    
    private func processRequestFlags(for engine: SimEngine) async -> Bool {
        var simCellsModified = false
        
        if startRequested {
            await engine.start()
            startRequested = false
        }
        if pauseRequested {
            await engine.stop()
            pauseRequested = false
        }
        if seedRequested {
            await engine.seedRandomly()
            seedRequested = false
            simCellsModified = true
        }
        if resetRequested {
            await engine.resetGraph()
            resetRequested = false
            simCellsModified = true
        }
        
        return simCellsModified
    }
    
    private func loadSimParameters(from engine: SimEngine) async {
        f = await engine.f
        k = await engine.k
    }
    
    private func processSimParameterChanges(for engine: SimEngine) async {
        let engine_f = await engine.f
        let engine_k = await engine.k
        if f != engine_f || k != engine_k {
            f = (1000.0 * f).rounded() / 1000.0
            k = (1000.0 * k).rounded() / 1000.0
            await engine.set_f(f)
            await engine.set_k(k)
        }
    }
    
    private func abLevel(a: Double, b: Double) -> Double {
        return (a + b == 0) ? 1.0 : b / (a + b)
    }
}
