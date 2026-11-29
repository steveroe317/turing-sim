//
//  SimRefinement.swift
//  TuringSim
//

import Foundation

/// Describes running the simulation on a finer grid while keeping the pattern
/// the same size relative to the canvas.
///
/// The solver is explicit, so the diffusion term carries `dt * D / h²` and the
/// reaction terms carry `dt`. Halving the cell spacing `h` and quartering the
/// timestep `dt` leaves `dt * D / h²` unchanged — `dA` and `dB` therefore stay
/// as they are — while `f`, `k` and `r` all scale by `1 / factor²`, and the
/// same physical time needs `factor²` as many generations.
///
/// Without this scaling, a finer grid produces a *finer* pattern rather than a
/// better-resolved one: the stripe width stays roughly constant in cells, so
/// you just get more stripes. With it, the cells per stripe rise in step with
/// the refinement factor, which is what gives the isolines enough samples to
/// vectorise cleanly.
nonisolated struct SimRefinement: Sendable, Equatable {
    /// Grid size before refinement. The app ships 201.
    var baseCellsPerEdge: Int
    /// Generations to run before refinement.
    var baseGenerations: Int
    /// Seed patch half-width before refinement.
    var baseSeedRadius: Int
    /// Per-cell seeding probability before refinement.
    var baseSeedProbability: Double

    var baseF: Double
    var baseK: Double
    var baseR: Double

    /// Linear refinement factor. 1 reproduces the app's behaviour exactly.
    var factor: Int

    init(
        factor: Int = 1,
        baseF: Double = 0.055,
        baseK: Double = 0.062,
        baseR: Double = 1.0,
        baseCellsPerEdge: Int = 201,
        baseGenerations: Int = 6000,
        baseSeedRadius: Int = 5,
        baseSeedProbability: Double = 0.0001
    ) {
        precondition(factor >= 1, "Refinement factor must be at least 1")

        self.factor = factor
        self.baseF = baseF
        self.baseK = baseK
        self.baseR = baseR
        self.baseCellsPerEdge = baseCellsPerEdge
        self.baseGenerations = baseGenerations
        self.baseSeedRadius = baseSeedRadius
        self.baseSeedProbability = baseSeedProbability
    }

    /// `factor²`, the timestep ratio.
    var timestepRatio: Double { Double(factor * factor) }

    var cellsPerEdge: Int { baseCellsPerEdge * factor }
    var seedRadius: Int { baseSeedRadius * factor }
    var generations: Int { baseGenerations * factor * factor }

    var f: Double { baseF / timestepRatio }
    var k: Double { baseK / timestepRatio }
    var r: Double { baseR / timestepRatio }

    /// Seeding probability per cell, reduced so patch density per unit area
    /// stays constant as the cell count grows.
    var seedProbability: Double { baseSeedProbability / timestepRatio }

    /// Total cell updates implied by this configuration, useful for warning
    /// about long runs before starting one.
    var estimatedCellUpdates: Int {
        cellsPerEdge * cellsPerEdge * generations
    }
}
