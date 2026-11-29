//
//  TuringTool.swift
//  TuringTool
//
//  Created by Steve Roe on 11/23/25.
//
//  Note: this file must not be named main.swift. Swift forbids `@main` in a
//  file with that name, since main.swift is itself top-level entry code.
//

import ArgumentParser
import Foundation

@main
struct TuringTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "turingtool",
        abstract: "Headless tools for the TuringSim Gray-Scott engine.",
        version: "1.0.0",
        subcommands: [ExportCommand.self, ListPresetsCommand.self],
        defaultSubcommand: ExportCommand.self
    )
}
