//
//  SeedingMode.swift
//  TuringTool
//

import ArgumentParser

/// How the simulation's initial state is seeded.
///
/// Every engine starts with one patch at the grid centre — `SimEngine.init`
/// calls `resetGraph()` — so the modes differ only in whether random patches
/// are scattered on top.
enum SeedingMode: String, CaseIterable, ExpressibleByArgument {
    /// One patch at the grid centre, as the app shows after Reset. The
    /// pattern grows outward from it with roughly four-fold symmetry.
    case center
    /// The centre patch plus patches scattered at random, as the app shows
    /// after Reset then Seed.
    case random
}
