//
//  OptionsFile.swift
//  TuringSim
//

import Foundation

/// Expands `--options-file <path>` arguments into the options the file holds.
///
/// The file format is deliberately close to a shell command line, so a run can
/// be copied between the two:
///
/// ```
/// # Icon Composer layer
/// export
/// --preset Cerebellum --refine 2     # quartic cost
/// --fill "#1B2A4A" --layers
/// ```
///
/// - Whitespace separates options; any number per line, blank lines allowed.
/// - `#` starts a comment at the start of a line or after whitespace. Inside a
///   token (`a#b`) or inside quotes it is literal, so colours are written
///   quoted: `"#1B2A4A"`.
/// - Single quotes are literal. Double quotes honour `\"` and `\\`. Outside
///   quotes a backslash escapes the next character. Quotes cannot span lines.
/// - A file may include others with `--options-file`, resolved relative to the
///   including file. A file's first token may be a subcommand name.
///
/// Tokens are spliced in where `--options-file` appears, so the usual
/// last-occurrence-wins rule gives precedence by position: options after the
/// file override it.
///
/// This runs before argument parsing and has no ArgumentParser dependency, so
/// it lives in Core where the unit tests can reach it.
nonisolated enum OptionsFile {

    struct Token: Sendable, Equatable {
        var text: String
        /// 1-based line number in the file.
        var line: Int
    }

    struct Failure: Error, CustomStringConvertible, Equatable {
        var message: String
        var description: String { message }
    }

    static let optionName = "--options-file"
    /// Guards against runaway includes that cycle detection can't see, such
    /// as the same file reached through ever-longer relative paths.
    static let maximumDepth = 32

    // MARK: Tokenizing

    static func tokens(in text: String, source: String) throws -> [Token] {
        var body = Substring(text)
        if body.first == "\u{FEFF}" { body = body.dropFirst() }

        var tokens = [Token]()
        // `isNewline` treats "\r\n" as one separator, so CRLF files keep
        // their line numbers.
        let lines = body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, line) in lines.enumerated() {
            let number = index + 1
            for text in try lineTokens(Array(line), source: source, line: number) {
                tokens.append(Token(text: text, line: number))
            }
        }
        return tokens
    }

    private static func lineTokens(_ characters: [Character], source: String, line: Int) throws -> [String] {
        var tokens = [String]()
        var current = ""
        var inToken = false
        var index = 0

        func unterminated() -> Failure {
            Failure(message: "\(source):\(line): unterminated quote")
        }

        while index < characters.count {
            let character = characters[index]

            if character.isWhitespace {
                if inToken {
                    tokens.append(current)
                    current = ""
                    inToken = false
                }
                index += 1
                continue
            }

            // A comment only where a new token would start.
            if character == "#", !inToken { break }
            inToken = true

            switch character {
            case "'":
                guard let close = characters[(index + 1)...].firstIndex(of: "'") else {
                    throw unterminated()
                }
                current.append(contentsOf: characters[(index + 1)..<close])
                index = close + 1

            case "\"":
                index += 1
                var closed = false
                while index < characters.count {
                    let inner = characters[index]
                    if inner == "\"" {
                        closed = true
                        index += 1
                        break
                    }
                    if inner == "\\", index + 1 < characters.count,
                       characters[index + 1] == "\"" || characters[index + 1] == "\\" {
                        current.append(characters[index + 1])
                        index += 2
                    } else {
                        current.append(inner)
                        index += 1
                    }
                }
                guard closed else { throw unterminated() }

            case "\\":
                // A trailing backslash has nothing to escape; keep it.
                if index + 1 < characters.count {
                    current.append(characters[index + 1])
                    index += 2
                } else {
                    current.append(character)
                    index += 1
                }

            default:
                current.append(character)
                index += 1
            }
        }

        if inToken { tokens.append(current) }
        return tokens
    }

    // MARK: Expanding

    /// - Parameters:
    ///   - arguments: Command-line arguments, without the program name.
    ///   - baseDirectory: Where top-level relative paths resolve; normally the
    ///     current directory.
    ///   - subcommands: Names a file's first token may select.
    ///   - read: Loads a file. Injected so tests can stay in memory.
    static func expand(
        _ arguments: [String],
        baseDirectory: URL,
        subcommands: Set<String>,
        read: @escaping (URL) throws -> String
    ) throws -> [String] {
        var expander = Expander(subcommands: subcommands, read: read)
        try expander.expand(
            arguments.map { Item(text: $0, location: nil) },
            baseDirectory: baseDirectory
        )
        return expander.output
    }

    private struct Item {
        var text: String
        /// `file:line`, for arguments that came from a file.
        var location: String?
    }

    private struct Expander {
        let subcommands: Set<String>
        let read: (URL) throws -> String
        var output = [String]()
        /// Files being expanded, outermost first, for cycle detection.
        var stack = [(key: URL, name: String)]()
        /// Set by a `--` terminator: everything after it is passed through.
        var isPassingThrough = false

        init(subcommands: Set<String>, read: @escaping (URL) throws -> String) {
            self.subcommands = subcommands
            self.read = read
        }

        mutating func expand(_ items: [Item], baseDirectory: URL) throws {
            var index = 0
            while index < items.count {
                let item = items[index]
                let path: String

                if isPassingThrough {
                    output.append(item.text)
                    index += 1
                    continue
                } else if item.text == "--" {
                    isPassingThrough = true
                    output.append(item.text)
                    index += 1
                    continue
                } else if item.text == OptionsFile.optionName {
                    guard index + 1 < items.count else {
                        throw Failure(
                            message: prefix(item.location) + "Missing value for '\(OptionsFile.optionName)'"
                        )
                    }
                    path = items[index + 1].text
                    index += 2
                } else if item.text.hasPrefix(OptionsFile.optionName + "=") {
                    path = String(item.text.dropFirst(OptionsFile.optionName.count + 1))
                    index += 1
                } else {
                    output.append(item.text)
                    index += 1
                    continue
                }

                try include(path, baseDirectory: baseDirectory)
            }
        }

        private mutating func include(_ path: String, baseDirectory: URL) throws {
            let url = URL(filePath: path, directoryHint: .notDirectory, relativeTo: baseDirectory)
                .standardizedFileURL
            let key = url.resolvingSymlinksInPath()

            if stack.contains(where: { $0.key == key }) {
                let chain = (stack.map(\.name) + [path]).joined(separator: " → ")
                throw Failure(message: "options file cycle: \(chain)")
            }
            guard stack.count < OptionsFile.maximumDepth else {
                throw Failure(
                    message: "options files nested more than \(OptionsFile.maximumDepth) deep at '\(path)'"
                )
            }

            let text: String
            do {
                text = try read(url)
            } catch {
                throw Failure(message: "cannot read options file '\(path)': \(error.localizedDescription)")
            }

            var items = try OptionsFile.tokens(in: text, source: path).map {
                Item(text: $0.text, location: "\(path):\($0.line)")
            }

            if let first = items.first, subcommands.contains(first.text) {
                if output.isEmpty {
                    // It becomes the subcommand.
                } else if output.first == first.text {
                    items.removeFirst()
                } else if let selected = output.first, subcommands.contains(selected) {
                    throw Failure(
                        message: prefix(first.location)
                            + "selects '\(first.text)', but '\(selected)' is already selected"
                    )
                } else {
                    throw Failure(
                        message: prefix(first.location)
                            + "the subcommand '\(first.text)' must come before any other options"
                    )
                }
            }

            stack.append((key, path))
            defer { stack.removeLast() }
            try expand(items, baseDirectory: url.deletingLastPathComponent())
        }

        private func prefix(_ location: String?) -> String {
            location.map { "\($0): " } ?? ""
        }
    }
}
