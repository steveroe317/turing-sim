//
//  GenerationRateMeter.swift
//  TuringSim
//

import Foundation

/// A rolling average of simulation throughput, in generations per second.
///
/// Keeps the most recent `capacity` frames and reports total generations over
/// total time, so a single slow or fast frame doesn't dominate the reading.
nonisolated struct GenerationRateMeter: Sendable {
    /// Number of frames averaged.
    let capacity: Int

    private var generations: [Int] = []
    private var seconds: [Double] = []
    private var nextIndex = 0

    init(capacity: Int = 10) {
        precondition(capacity > 0, "A rate meter needs room for at least one frame")
        self.capacity = capacity
    }

    /// Adds a frame, replacing the oldest once the meter is full.
    ///
    /// Frames that advanced no generations are ignored. A paused engine
    /// returns almost at once, and counting that frame would either drag the
    /// average down or, if credited with generations it never ran, spike it.
    mutating func record(generations count: Int, over duration: Duration) {
        guard count > 0 else { return }
        let elapsed = duration / .seconds(1)

        if generations.count < capacity {
            generations.append(count)
            seconds.append(elapsed)
        } else {
            generations[nextIndex] = count
            seconds[nextIndex] = elapsed
        }
        nextIndex = (nextIndex + 1) % capacity
    }

    /// Generations per second over the recorded frames, or 0 with none.
    var rate: Double {
        let totalSeconds = seconds.reduce(0, +)
        guard totalSeconds > 0 else { return 0 }
        return Double(generations.reduce(0, +)) / totalSeconds
    }
}
