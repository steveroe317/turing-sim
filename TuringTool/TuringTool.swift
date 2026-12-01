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
        discussion: """
            Options can also come from a file: --options-file <path> is \
            replaced by the options the file holds. See `turingtool export \
            --help` for the format.
            """,
        version: "1.0.0",
        subcommands: [ExportCommand.self, ListPresetsCommand.self],
        defaultSubcommand: ExportCommand.self
    )

    /// Expands every `--options-file` before ArgumentParser sees the
    /// arguments, so file options go through the same parsing, validation
    /// and help as typed ones.
    static func main() async {
        let arguments: [String]
        do {
            arguments = try OptionsFile.expand(
                Array(CommandLine.arguments.dropFirst()),
                baseDirectory: URL.currentDirectory(),
                subcommands: Set(configuration.subcommands.map { $0._commandName }),
                read: { try String(contentsOf: $0, encoding: .utf8) }
            )
        } catch {
            exit(withError: ValidationError(String(describing: error)))
        }
        await main(arguments)
    }
}
