//
//  ExportSchedule.swift
//  TuringSim
//

import Foundation

/// Which generations a multi-file export writes, and how each file is named.
///
/// All values are in base generations — the units of `--generations`, before
/// refinement — so a schedule means the same physical times at any refinement
/// factor. Multiply by ``SimRefinement/timestepRatio`` to get engine steps.
nonisolated struct ExportSchedule: Sendable, Equatable {
    /// First generation exported. May be 0 to export the seeded start state.
    var start: Int
    /// Generations between exports. Always at least 1.
    var step: Int
    /// Final generation of the run. Always exported.
    var last: Int

    init(start: Int, step: Int, last: Int) {
        self.start = max(0, start)
        self.step = max(1, step)
        self.last = max(0, last)
    }

    /// `start`, `start + step`, … up to `last`, then `last` itself if the
    /// stepping did not land on it. A `start` beyond `last` gives `[last]`.
    var generations: [Int] {
        var result = start <= last ? Array(stride(from: start, through: last, by: step)) : []
        if result.last != last {
            result.append(last)
        }
        return result
    }

    /// `name-NNNNN`, with the generation zero-padded to at least five digits
    /// so a run's files sort in order: `maze-00500`, `maze-12000`,
    /// `maze-120000`.
    static func fileStem(name: String, generation: Int) -> String {
        let digits = String(generation)
        let padding = String(repeating: "0", count: max(0, 5 - digits.count))
        return "\(name)-\(padding)\(digits)"
    }
}
