//
//  SeededGenerator.swift
//  TuringSim
//

import Foundation

/// A small deterministic generator so an export can be reproduced exactly.
///
/// SplitMix64. `SystemRandomNumberGenerator` cannot be seeded, which makes a
/// randomly seeded run impossible to repeat — unhelpful when you have found a
/// pattern you want to re-export at a different size.
nonisolated struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
