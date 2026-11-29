//
//  PathDataParser.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

/// Reads back the subset of SVG path data that ``SVGPathBuilder`` writes
/// (`M`, `l`, `c`, `s`, `Z`, with implied repeats and compact numbers) as
/// absolute cubic segments, so tests can check geometry rather than bytes.
enum PathDataParser {

    struct Segment {
        var start: FieldPoint
        var control1: FieldPoint
        var control2: FieldPoint
        var end: FieldPoint
    }

    static func segments(_ data: String) -> [Segment] {
        let tokens = tokenize(data)
        var segments = [Segment]()
        var index = 0
        var command: Character = "M"
        var current = FieldPoint(x: 0, y: 0)
        var subpathStart = current
        var previousControl2: FieldPoint?

        func next() -> Double {
            guard index < tokens.count, case .number(let value) = tokens[index] else {
                Issue.record("Expected a number at token \(index)")
                return 0
            }
            index += 1
            return value
        }

        func relativePoint() -> FieldPoint {
            let x = next()
            return current + FieldPoint(x: x, y: next())
        }

        while index < tokens.count {
            if case .command(let letter) = tokens[index] {
                command = letter
                index += 1
                if letter == "Z" {
                    current = subpathStart
                    previousControl2 = nil
                    continue
                }
            }

            switch command {
            case "M":
                let x = next()
                current = FieldPoint(x: x, y: next())
                subpathStart = current
                previousControl2 = nil
            case "l":
                let end = relativePoint()
                segments.append(Segment(start: current, control1: end, control2: end, end: end))
                current = end
                previousControl2 = nil
            case "c", "s":
                let control1 = command == "c"
                    ? relativePoint()
                    : current + (current - (previousControl2 ?? current))
                let control2 = relativePoint()
                let end = relativePoint()
                segments.append(Segment(start: current, control1: control1, control2: control2, end: end))
                previousControl2 = control2
                current = end
            default:
                Issue.record("Unexpected command \(command)")
                return segments
            }
        }
        return segments
    }

    private enum Token {
        case command(Character)
        case number(Double)
    }

    private static func tokenize(_ data: String) -> [Token] {
        var tokens = [Token]()
        let characters = Array(data)
        var index = 0

        while index < characters.count {
            let character = characters[index]
            if character.isLetter {
                tokens.append(.command(character))
                index += 1
            } else if character == " " {
                index += 1
            } else {
                // -?digits[.digits] or -?.digits; a second "." starts a new number.
                var text = ""
                if character == "-" {
                    text.append(character)
                    index += 1
                }
                var seenPoint = false
                while index < characters.count {
                    let digit = characters[index]
                    if digit.isNumber {
                        text.append(digit)
                    } else if digit == ".", !seenPoint {
                        seenPoint = true
                        text.append(digit)
                    } else {
                        break
                    }
                    index += 1
                }
                // Double(_:) wants a digit before the point.
                let spelled = text.replacing("-.", with: "-0.")
                tokens.append(.number(Double(spelled.hasPrefix(".") ? "0" + spelled : spelled) ?? .nan))
            }
        }
        return tokens
    }
}
