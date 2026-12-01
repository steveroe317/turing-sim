//
//  OptionsFileTests.swift
//  TuringSimTests
//

import Foundation
import Testing
@testable import TuringSim

struct OptionsFileTests {

    // MARK: Tokenizer

    private func texts(_ text: String) throws -> [String] {
        try OptionsFile.tokens(in: text, source: "test.opts").map(\.text)
    }

    @Test func splitsOptionsAcrossLinesAndSkipsBlankAndCommentLines() throws {
        let text = """
            # A comment line
            --preset Cerebellum --refine 2

                # indented comment
            --layers
            """

        let tokens = try OptionsFile.tokens(in: text, source: "test.opts")

        #expect(tokens.map(\.text) == ["--preset", "Cerebellum", "--refine", "2", "--layers"])
        #expect(tokens.map(\.line) == [2, 2, 2, 2, 5])
    }

    @Test func endOfLineCommentsNeedWhitespaceBeforeTheHash() throws {
        #expect(try texts("--refine 2   # quartic cost") == ["--refine", "2"])
        #expect(try texts("--refine 2#not-a-comment") == ["--refine", "2#not-a-comment"])
        #expect(try texts("--fill #1B2A4A") == ["--fill"])
    }

    @Test func quotesKeepHashesAndSpaces() throws {
        #expect(try texts(##"--fill "#1B2A4A" --background '#F3EFE4'"##)
            == ["--fill", "#1B2A4A", "--background", "#F3EFE4"])
        #expect(try texts(#"--export-dir "my icons""#) == ["--export-dir", "my icons"])
        #expect(try texts(#"--name """#) == ["--name", ""])
    }

    @Test func adjacentQuotedPartsJoinOneToken() throws {
        #expect(try texts(##"--fill="#1B2A4A""##) == ["--fill=#1B2A4A"])
        #expect(try texts(#"a'b c'"d e""#) == ["ab cd e"])
    }

    @Test func escapes() throws {
        #expect(try texts(#""say \"hi\" \\ \n""#) == [#"say "hi" \ \n"#])
        #expect(try texts(#"'single \ stays'"#) == [#"single \ stays"#])
        #expect(try texts(##"my\ icons \#tag"##) == ["my icons", "#tag"])
    }

    @Test func acceptsCRLFAndAByteOrderMark() throws {
        let tokens = try OptionsFile.tokens(
            in: "\u{FEFF}--refine 1\r\n\r\n--layers\r\n",
            source: "test.opts"
        )

        #expect(tokens.map(\.text) == ["--refine", "1", "--layers"])
        #expect(tokens.map(\.line) == [1, 1, 3])
    }

    @Test func unterminatedQuoteReportsItsLine() {
        #expect(throws: OptionsFile.Failure(message: "test.opts:3: unterminated quote")) {
            try OptionsFile.tokens(in: "--refine 1\n\n--fill \"#1B2A4A\n", source: "test.opts")
        }
        #expect(throws: OptionsFile.Failure(message: "test.opts:1: unterminated quote")) {
            try OptionsFile.tokens(in: "--name 'open", source: "test.opts")
        }
    }

    // MARK: Expansion

    private static let base = URL(filePath: "/work", directoryHint: .isDirectory)
    private static let subcommands: Set<String> = ["export", "list-presets"]

    private func expand(_ arguments: [String], files: [String: String]) throws -> [String] {
        try OptionsFile.expand(
            arguments,
            baseDirectory: Self.base,
            subcommands: Self.subcommands
        ) { url in
            guard let text = files[url.path(percentEncoded: false)] else {
                throw CocoaError(.fileReadNoSuchFile)
            }
            return text
        }
    }

    @Test func splicesTheFileWhereItAppears() throws {
        let files = ["/work/a.opts": "--refine 1 --name maze"]

        let expanded = try expand(["export", "--options-file", "a.opts", "--name", "other"], files: files)

        #expect(expanded == ["export", "--refine", "1", "--name", "maze", "--name", "other"])
    }

    @Test func acceptsEqualsFormAndSeveralFilesInOrder() throws {
        let files = ["/work/a.opts": "--refine 1", "/work/b.opts": "--refine 2"]

        let expanded = try expand(["--options-file=a.opts", "--options-file", "b.opts"], files: files)

        #expect(expanded == ["--refine", "1", "--refine", "2"])
    }

    @Test func nestedFilesResolveRelativeToTheIncludingFile() throws {
        let files = [
            "/work/icons/icon.opts": "--layers --options-file common/base.opts --name icon",
            "/work/icons/common/base.opts": "--refine 2 --options-file ../../top.opts",
            "/work/top.opts": "--decimals 0",
        ]

        let expanded = try expand(["--options-file", "icons/icon.opts"], files: files)

        #expect(expanded == ["--layers", "--refine", "2", "--decimals", "0", "--name", "icon"])
    }

    @Test func absolutePathsAreUsedAsGiven() throws {
        let files = ["/elsewhere/a.opts": "--layers"]

        #expect(try expand(["--options-file", "/elsewhere/a.opts"], files: files) == ["--layers"])
    }

    @Test func cyclesAreReportedWithTheirChain() {
        let files = [
            "/work/a.opts": "--options-file b.opts",
            "/work/b.opts": "--options-file ./a.opts",
        ]

        #expect(throws: OptionsFile.Failure(message: "options file cycle: a.opts → b.opts → ./a.opts")) {
            try expand(["--options-file", "a.opts"], files: files)
        }
    }

    @Test func includingTheSameFileTwiceInSequenceIsNotACycle() throws {
        let files = ["/work/a.opts": "--layers"]

        let expanded = try expand(["--options-file", "a.opts", "--options-file", "a.opts"], files: files)

        #expect(expanded == ["--layers", "--layers"])
    }

    @Test func missingValuesAndFilesAreReported() throws {
        #expect(throws: OptionsFile.Failure(message: "Missing value for '--options-file'")) {
            try expand(["--refine", "1", "--options-file"], files: [:])
        }
        #expect(throws: OptionsFile.Failure(message: "a.opts:2: Missing value for '--options-file'")) {
            try expand(["--options-file", "a.opts"], files: ["/work/a.opts": "--layers\n--options-file"])
        }

        let error = try #require(throws: OptionsFile.Failure.self) {
            try expand(["--options-file", "missing.opts"], files: [:])
        }
        #expect(error.message.hasPrefix("cannot read options file 'missing.opts': "))
    }

    @Test func argumentsAfterADoubleDashAreLeftAlone() throws {
        let expanded = try expand(["--refine", "1", "--", "--options-file", "x"], files: [:])

        #expect(expanded == ["--refine", "1", "--", "--options-file", "x"])
    }

    // MARK: Subcommands

    @Test func aFileMaySelectTheSubcommand() throws {
        let files = ["/work/icon.opts": "# icon\nexport\n--layers"]

        #expect(try expand(["--options-file", "icon.opts", "--name", "b"], files: files)
            == ["export", "--layers", "--name", "b"])
    }

    @Test func aRepeatedSubcommandIsDropped() throws {
        let files = ["/work/icon.opts": "export --layers"]

        #expect(try expand(["export", "--options-file", "icon.opts"], files: files)
            == ["export", "--layers"])
    }

    @Test func aConflictingSubcommandIsAnError() {
        let files = ["/work/list.opts": "\nlist-presets"]

        #expect(throws: OptionsFile.Failure(
            message: "list.opts:2: selects 'list-presets', but 'export' is already selected"
        )) {
            try expand(["export", "--options-file", "list.opts"], files: files)
        }
    }

    @Test func aSubcommandAfterOtherOptionsIsAnError() {
        let files = ["/work/icon.opts": "export --layers"]

        #expect(throws: OptionsFile.Failure(
            message: "icon.opts:1: the subcommand 'export' must come before any other options"
        )) {
            try expand(["--refine", "1", "--options-file", "icon.opts"], files: files)
        }
    }

    @Test func aSubcommandNameLaterInAFileIsPassedThrough() throws {
        let files = ["/work/a.opts": "--name export"]

        #expect(try expand(["--options-file", "a.opts"], files: files) == ["--name", "export"])
    }
}
