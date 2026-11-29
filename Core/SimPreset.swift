//
//  SimPreset.swift
//  TuringSim
//

import Foundation

/// A named point in Gray-Scott `(f, k)` parameter space.
///
/// This is the canonical table. `TuringMapLabels` can be built from
/// ``SimPreset/all`` rather than keeping a second copy of the same values.
nonisolated struct SimPreset: Sendable, Hashable, Identifiable {
    let name: String
    let f: Double
    let k: Double

    var id: String { name }

    var point: TuringMapPoint { TuringMapPoint(f: f, k: k) }

    static let all: [SimPreset] = [
        SimPreset(name: "Cerebellum", f: 0.055, k: 0.062),
        SimPreset(name: "Lace", f: 0.042, k: 0.059),
        SimPreset(name: "Tiles", f: 0.038, k: 0.061),
        SimPreset(name: "Strings", f: 0.034, k: 0.061),
        SimPreset(name: "Mitosis", f: 0.034, k: 0.063),
        SimPreset(name: "Mandala", f: 0.026, k: 0.052),
        SimPreset(name: "Shimmer", f: 0.022, k: 0.050),
        SimPreset(name: "Evolution", f: 0.026, k: 0.056),
        SimPreset(name: "Tunnel", f: 0.022, k: 0.048),
        SimPreset(name: "Reflections", f: 0.016, k: 0.048),
        SimPreset(name: "Fog", f: 0.014, k: 0.040),
        SimPreset(name: "Waves", f: 0.014, k: 0.050),
        SimPreset(name: "Wavelets", f: 0.014, k: 0.053),
    ]

    /// Case-insensitive lookup by name.
    static func named(_ name: String) -> SimPreset? {
        all.first { $0.name.lowercased() == name.lowercased() }
    }

    /// The preset closest to an arbitrary point in parameter space.
    static func nearest(to point: TuringMapPoint) -> SimPreset? {
        all.min { $0.point.distance(to: point) < $1.point.distance(to: point) }
    }
}
