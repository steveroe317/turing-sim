//
//  ListPresetsCommand.swift
//  TuringTool
//

import ArgumentParser
import Foundation

struct ListPresetsCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list-presets",
        abstract: "List the named (f, k) points the export command accepts."
    )

    func run() throws {
        let parameterStyle = FloatingPointFormatStyle<Double>()
            .precision(.fractionLength(3))
            .locale(Locale(identifier: "en_US_POSIX"))

        let widest = SimPreset.all.map(\.name.count).max() ?? 0

        for preset in SimPreset.all {
            let padding = String(repeating: " ", count: widest - preset.name.count)
            let f = preset.f.formatted(parameterStyle)
            let k = preset.k.formatted(parameterStyle)
            print("\(preset.name)\(padding)  f=\(f)  k=\(k)")
        }
    }
}
