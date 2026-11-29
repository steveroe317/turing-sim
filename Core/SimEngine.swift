//
//  SimEngine.swift
//  TuringSim
//
//  Created by Steve Roe on 11/23/25.
//

import Foundation

/// Gray-Scott reaction-diffusion solver on a toroidal grid.
///
/// Diffusion uses a 9-point Laplacian applied directly as a gather, rather than
/// the precomputed adjacency lists this type used previously. The stencil is
/// symmetric under offset negation, so gathering from a cell's neighbours is
/// arithmetically identical to scattering each cell's contribution outward —
/// but it removes one heap allocation per cell and the pointer chase that went
/// with it, which matters once the grid is refined past the default size.
@SimActor
class SimEngine {
    let cellsPerEdge: Int
    let totalCells: Int
    let seedRadius: Int
    var generation: Int = 0
    private var isSimRunning: Bool = true

    // Gray-Scott model parameters
    let dA: Double
    let dB: Double
    var f: Double
    var k: Double
    let r: Double

    private var A = [Double]()
    private var B = [Double]()
    private var diffusedA = [Double]()
    private var diffusedB = [Double]()

    /// - Parameters:
    ///   - cellsPerEdge: Width and height of the square toroidal grid.
    ///   - seedRadius: Half-width of the square patch written by ``seed(x:y:)``.
    ///     Scale this with `cellsPerEdge` to keep the seed the same physical size.
    ///   - r: Reaction rate. Like `f` and `k` this is a per-step quantity, so it
    ///     must be scaled when the timestep changes. See ``SimRefinement``.
    init(
        cellsPerEdge: Int = 201,
        f: Double = 0.055,
        k: Double = 0.062,
        dA: Double = 1.0,
        dB: Double = 0.5,
        r: Double = 1.0,
        seedRadius: Int = 5
    ) {
        precondition(cellsPerEdge > 2, "Grid must be at least 3 cells per edge")

        self.cellsPerEdge = cellsPerEdge
        self.totalCells = cellsPerEdge * cellsPerEdge
        self.f = f
        self.k = k
        self.dA = dA
        self.dB = dB
        self.r = r
        self.seedRadius = seedRadius

        diffusedA = Array(repeating: 0.0, count: totalCells)
        diffusedB = Array(repeating: 0.0, count: totalCells)
        resetGraph()
    }

    /// Builds an engine from a refinement description, applying the timestep
    /// scaling that keeps the pattern wavelength fixed in physical units.
    convenience init(refinement: SimRefinement) {
        self.init(
            cellsPerEdge: refinement.cellsPerEdge,
            f: refinement.f,
            k: refinement.k,
            r: refinement.r,
            seedRadius: refinement.seedRadius
        )
    }

    func set_f(_ f: Double) {
        self.f = f
    }

    func set_k(_ k: Double) {
        self.k = k
    }

    func resetGraph() {
        A = Array(repeating: 1.0, count: totalCells)
        B = Array(repeating: 0.0, count: totalCells)
        seed(x: cellsPerEdge / 2, y: cellsPerEdge / 2)
        generation = 0
    }

    func start() {
        isSimRunning = true
    }

    func stop() {
        isSimRunning = false
    }

    func isRunning() -> Bool {
        return isSimRunning
    }

    func planeCoordinates(fromLinear offset: Int) -> (x: Int, y: Int) {
        let (q, r) = offset.quotientAndRemainder(dividingBy: cellsPerEdge)

        return (x: q, y: r)
    }

    func linearCoordinates(fromX x: Int, fromY y: Int) -> Int {
        return x * cellsPerEdge + y
    }

    // MARK: - Diffusion

    /// Writes the 9-point Laplacian of `source` into `destination`.
    ///
    /// Weights match the original `DiffusionLink` tables: `-rate` at the
    /// centre, `0.2 * rate` for the four orthogonal neighbours and
    /// `0.05 * rate` for the four diagonals. They sum to zero, so a uniform
    /// field produces no net flux.
    private nonisolated static func applyLaplacian(
        source: UnsafeBufferPointer<Double>,
        destination: UnsafeMutableBufferPointer<Double>,
        rate: Double,
        cellsPerEdge n: Int
    ) {
        let centerWeight = -rate
        let orthogonalWeight = 0.2 * rate
        let diagonalWeight = 0.05 * rate

        for x in 0..<n {
            // Row bases, so the inner loop does no multiplication.
            let rowAbove = ((x + n - 1) % n) * n
            let rowHere = x * n
            let rowBelow = ((x + 1) % n) * n

            for y in 0..<n {
                let yBefore = y == 0 ? n - 1 : y - 1
                let yAfter = y == n - 1 ? 0 : y + 1

                let orthogonalSum =
                    source[rowAbove + y]
                    + source[rowBelow + y]
                    + source[rowHere + yBefore]
                    + source[rowHere + yAfter]

                let diagonalSum =
                    source[rowAbove + yBefore]
                    + source[rowAbove + yAfter]
                    + source[rowBelow + yBefore]
                    + source[rowBelow + yAfter]

                destination[rowHere + y] =
                    centerWeight * source[rowHere + y]
                    + orthogonalWeight * orthogonalSum
                    + diagonalWeight * diagonalSum
            }
        }
    }

    private func diffuse() {
        let edge = cellsPerEdge
        let rateA = dA
        let rateB = dB

        A.withUnsafeBufferPointer { source in
            diffusedA.withUnsafeMutableBufferPointer { destination in
                Self.applyLaplacian(
                    source: source,
                    destination: destination,
                    rate: rateA,
                    cellsPerEdge: edge
                )
            }
        }

        B.withUnsafeBufferPointer { source in
            diffusedB.withUnsafeMutableBufferPointer { destination in
                Self.applyLaplacian(
                    source: source,
                    destination: destination,
                    rate: rateB,
                    cellsPerEdge: edge
                )
            }
        }
    }

    // MARK: - Evolution

    /// Runs `count` generations without building a snapshot.
    ///
    /// Useful for long headless runs reported in chunks: a snapshot copies
    /// both concentration arrays, which is several megabytes once the grid is
    /// refined, and there is no reason to pay that for a progress tick.
    func advance(by count: Int) {
        guard isSimRunning else { return }

        for _ in 0..<count {
            diffuse()
            for j in 0..<totalCells {
                let a_only_evolve = A[j] + diffusedA[j] + f * (1.0 - A[j])
                let b_only_evolve = B[j] + diffusedB[j] - (f + k) * B[j]
                let a_to_b_transfer = min(r * A[j] * B[j] * B[j], a_only_evolve)

                let a = a_only_evolve - a_to_b_transfer
                let b = max(b_only_evolve + a_to_b_transfer, 0.0)

                A[j] = a
                B[j] = b
            }
            generation += 1
        }
    }

    func evolve(for count: Int = 1) -> SimSnapshot {
        advance(by: count)
        return snapshot()
    }

    /// Returns the current state without advancing the simulation.
    func snapshot() -> SimSnapshot {
        SimSnapshot(
            generation: generation,
            cellsPerEdge: cellsPerEdge,
            A: A,
            B: B
        )
    }

    // MARK: - Seeding

    func seed(x: Int, y: Int) {
        for dw in -seedRadius...seedRadius {
            let w_target = (x + dw + cellsPerEdge) % cellsPerEdge
            for dh in -seedRadius...seedRadius {
                let h_target = (y + dh + cellsPerEdge) % cellsPerEdge
                B[linearCoordinates(fromX: w_target, fromY: h_target)] = 1.0
            }
        }
    }

    /// Scatters seed patches at random.
    ///
    /// - Parameters:
    ///   - probability: Per-cell chance of starting a patch. Divide by the
    ///     square of the refinement factor to hold seed density constant per
    ///     unit area as the grid is refined.
    ///   - randomSeed: Supply a value to make the run reproducible. `nil` uses
    ///     the system generator, which cannot be replayed.
    ///
    /// The generator is created and consumed inside the actor on purpose: an
    /// `inout` generator cannot be passed across an isolation boundary, so
    /// handing one in from the caller would not compile.
    func seedRandomly(probability: Double = 0.0001, randomSeed: UInt64? = nil) {
        if let randomSeed {
            var generator = SeededGenerator(seed: randomSeed)
            scatterSeeds(probability: probability, using: &generator)
        } else {
            var generator = SystemRandomNumberGenerator()
            scatterSeeds(probability: probability, using: &generator)
        }
    }

    private func scatterSeeds<G: RandomNumberGenerator>(
        probability: Double,
        using generator: inout G
    ) {
        for w in 0..<cellsPerEdge {
            for h in 0..<cellsPerEdge {
                if Double.random(in: 0..<1, using: &generator) < probability {
                    seed(x: w, y: h)
                }
            }
        }
    }
}
