//
//  OtsuThreshold.swift
//  TuringSim
//

import Foundation

/// Picks the isoline level that best separates the two Gray-Scott states.
///
/// Otsu's method: build a histogram, then choose the bin boundary that
/// maximises between-class variance. This matters because the two states are
/// not 0 and 1 and do not stay put — at `f = 0.055, k = 0.062` the level field
/// peaks near 0.03 and 0.47 with the valley around 0.27, and those move as `f`
/// and `k` move. A hardcoded threshold works for one preset and fails for the
/// next.
nonisolated enum OtsuThreshold {
    static func value(for field: ScalarField, binCount: Int = 256) -> Double {
        precondition(binCount > 1, "Need at least two histogram bins")

        let low = field.minimum
        let high = field.maximum
        let span = high - low
        guard span > 0 else { return low }

        var histogram = [Int](repeating: 0, count: binCount)
        for sample in field.values {
            let position = (sample - low) / span * Double(binCount - 1)
            let bin = min(binCount - 1, max(0, Int(position.rounded())))
            histogram[bin] += 1
        }

        let total = Double(field.values.count)
        var sumAll = 0.0
        for bin in 0..<binCount {
            sumAll += Double(bin) * Double(histogram[bin])
        }

        var weightBelow = 0.0
        var sumBelow = 0.0
        var bestVariance = -1.0
        var bestBin = 0

        for bin in 0..<binCount {
            weightBelow += Double(histogram[bin])
            guard weightBelow > 0 else { continue }

            let weightAbove = total - weightBelow
            guard weightAbove > 0 else { break }

            sumBelow += Double(bin) * Double(histogram[bin])

            let meanBelow = sumBelow / weightBelow
            let meanAbove = (sumAll - sumBelow) / weightAbove
            let difference = meanBelow - meanAbove
            let variance = weightBelow * weightAbove * difference * difference

            if variance > bestVariance {
                bestVariance = variance
                bestBin = bin
            }
        }

        // Midpoint of the winning bin boundary, mapped back to field units.
        return low + (Double(bestBin) + 0.5) / Double(binCount - 1) * span
    }
}
