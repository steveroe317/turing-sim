//
//  SizeLimitedVectorizer.swift
//  TuringSim
//

import Foundation

/// Raises the decimation tolerance until the written file fits a byte budget.
///
/// Icon Composer recommends layers of about 5 KB for good performance on
/// device. Tracing runs once; only decimation and writing repeat, bisecting
/// the tolerance between the configured value and ``maximumTolerance``. File
/// size falls with tolerance overall but not strictly, so the search keeps the
/// smallest tolerance it has actually seen fit rather than trusting the
/// bracket alone.
nonisolated struct SizeLimitedVectorizer: Sendable {

    struct Fit: Sendable {
        var result: PatternVectorizer.Result
        /// Size of the measured document, in bytes.
        var byteCount: Int
        /// Whether `byteCount` is within the limit. When it isn't, `result`
        /// is the smallest file the search found.
        var fits: Bool
        /// Whether the tolerance had to be raised above the configured one.
        var isAdjusted: Bool
    }

    var vectorizer: PatternVectorizer
    var maximumBytes: Int
    /// Largest tolerance tried, in grid cells. Beyond this the maze walls
    /// stop resembling the pattern; cropping is the better remedy.
    var maximumTolerance: Double = 16
    var iterations: Int = 12

    /// - Parameter measure: Size in bytes of the file that `pathData` would
    ///   produce, including the document wrapper.
    func fit(_ traced: PatternVectorizer.Traced, measure: (String) -> Int) -> Fit {
        let baseTolerance = vectorizer.tolerance

        func attempt(_ tolerance: Double) -> (result: PatternVectorizer.Result, bytes: Int) {
            let result = vectorizer.render(traced, tolerance: tolerance)
            return (result, measure(result.pathData))
        }

        let initial = attempt(baseTolerance)
        if initial.bytes <= maximumBytes {
            return Fit(result: initial.result, byteCount: initial.bytes, fits: true, isAdjusted: false)
        }

        let ceiling = max(maximumTolerance, baseTolerance)
        let coarsest = attempt(ceiling)
        guard coarsest.bytes <= maximumBytes else {
            let smallest = coarsest.bytes < initial.bytes ? coarsest : initial
            return Fit(
                result: smallest.result,
                byteCount: smallest.bytes,
                fits: false,
                isAdjusted: smallest.result.tolerance != baseTolerance
            )
        }

        // `low` is known not to fit and `best` is the smallest tolerance seen
        // that does.
        var low = baseTolerance
        var best = (tolerance: ceiling, coarsest.result, coarsest.bytes)
        for _ in 0..<iterations {
            let middle = (low + best.tolerance) / 2
            let candidate = attempt(middle)
            if candidate.bytes <= maximumBytes {
                best = (middle, candidate.result, candidate.bytes)
            } else {
                low = middle
            }
        }

        return Fit(result: best.1, byteCount: best.2, fits: true, isAdjusted: true)
    }
}
