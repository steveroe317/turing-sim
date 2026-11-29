//
//  ThresholdSweep.swift
//  TuringSim
//

import Foundation

/// The isoline levels a threshold sweep exports, and their filename suffixes.
///
/// One snapshot traced at several levels shows how stripe thickness and island
/// topology respond to the threshold without re-running the simulation.
nonisolated struct ThresholdSweep: Sendable, Equatable {
    /// First level, inclusive.
    var start: Double
    /// Distance between levels. At least 0.001 so suffixes stay distinct.
    var step: Double
    /// Upper bound, inclusive only when a step lands on it.
    var limit: Double

    init(start: Double, step: Double, limit: Double) {
        self.start = start
        self.step = step
        self.limit = limit
    }

    /// `start + i * step` for as long as the value is no greater than `limit`.
    ///
    /// Each value is computed by multiplication rather than by repeated
    /// addition, so rounding error does not build up along the sweep. The
    /// small tolerance keeps an exact hit on `limit` from being lost to that
    /// error.
    var values: [Double] {
        guard step > 0, limit >= start else { return [start] }
        let count = Int(((limit - start) / step + 1e-9).rounded(.down)) + 1
        return (0..<count).map { start + Double($0) * step }
    }

    /// `_NNN`: the level rounded to three decimal places, as digits. Rounding
    /// rather than truncating means `0.26999999` gives `_270`, not `_269`.
    static func suffix(for threshold: Double) -> String {
        let digits = String(Int((threshold * 1000).rounded()))
        let padding = String(repeating: "0", count: max(0, 3 - digits.count))
        return "_\(padding)\(digits)"
    }
}
