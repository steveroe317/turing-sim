//
//  SVGPathBuilder.swift
//  TuringSim
//

import Foundation

/// Turns contours into SVG path data.
///
/// All rings go into one compound path with `fill-rule="evenodd"`, which is
/// what resolves the nested islands a reaction-diffusion pattern is full of
/// without having to reason about winding direction.
///
/// The path data is written compactly, because Icon Composer asks for layers
/// of a few kilobytes:
/// - Every coordinate is first rounded to `decimalPlaces`, and segments are
///   written as relative commands (`l`, `c`, `s`) between those rounded
///   positions. The deltas are small numbers, and because they are exact
///   differences of rounded values the absolute positions never drift.
/// - A Catmull-Rom spline is C1, so each segment's first control point is the
///   reflection of the previous segment's second one. That is precisely what
///   the `s` shorthand assumes, so it drops two of every six numbers.
/// - Numbers lose their leading zero (`.5`, `-.5`), repeated command letters
///   are omitted, and separators are left out wherever the grammar allows.
nonisolated struct SVGPathBuilder {

    enum Smoothing: String, Sendable, CaseIterable {
        /// Straight segments between contour points.
        case polyline
        /// Catmull-Rom spline converted to cubic Béziers. Interpolates every
        /// input point, so the curve still passes through the contour exactly
        /// while reading as a smooth organic line.
        case catmullRom
    }

    var decimalPlaces: Int = 2
    var smoothing: Smoothing = .catmullRom

    init(decimalPlaces: Int = 2, smoothing: Smoothing = .catmullRom) {
        self.decimalPlaces = min(max(0, decimalPlaces), 9)
        self.smoothing = smoothing
    }

    func pathData(for contours: [IsoContour], scale: Double = 1.0) -> String {
        var writer = Writer(decimalPlaces: decimalPlaces)
        writer.output.reserveCapacity(contours.reduce(0) { $0 + $1.points.count } * 12)

        for contour in contours {
            guard contour.points.count >= 3 else { continue }
            let points = contour.points.map { $0.scaled(by: scale) }

            let start = writer.quantized(points[0])
            writer.command("M")
            writer.number(start.x)
            writer.number(start.y)

            switch smoothing {
            case .polyline:
                var current = start
                for point in points.dropFirst() {
                    let next = writer.quantized(point)
                    writer.command("l")
                    writer.number(next.x - current.x)
                    writer.number(next.y - current.y)
                    current = next
                }

            case .catmullRom:
                appendCatmullRom(points, isClosed: contour.isClosed, from: start, into: &writer)
            }

            if contour.isClosed {
                writer.command("Z")
            }
        }

        return writer.output
    }

    /// Control points are `p1 + (p2 - p0) / 6` and `p2 - (p3 - p1) / 6`, the
    /// standard uniform Catmull-Rom to Bézier conversion.
    private func appendCatmullRom(
        _ points: [FieldPoint],
        isClosed: Bool,
        from start: Writer.Point,
        into writer: inout Writer
    ) {
        let count = points.count
        let segmentCount = isClosed ? count : count - 1
        var current = start

        for index in 0..<segmentCount {
            let p0: FieldPoint
            let p3: FieldPoint
            let p1 = points[index]
            let p2 = points[isClosed ? (index + 1) % count : index + 1]

            if isClosed {
                p0 = points[(index - 1 + count) % count]
                p3 = points[(index + 2) % count]
            } else {
                p0 = points[max(index - 1, 0)]
                p3 = points[min(index + 2, count - 1)]
            }

            let control2 = writer.quantized(p2 - (p3 - p1) / 6.0)
            let end = writer.quantized(p2)

            // Only the first segment needs its first control point spelt out;
            // every later one is the reflection `s` implies.
            if index == 0 {
                let control1 = writer.quantized(p1 + (p2 - p0) / 6.0)
                writer.command("c")
                writer.number(control1.x - current.x)
                writer.number(control1.y - current.y)
            } else {
                writer.command("s")
            }
            writer.number(control2.x - current.x)
            writer.number(control2.y - current.y)
            writer.number(end.x - current.x)
            writer.number(end.y - current.y)
            current = end
        }
    }
}

extension SVGPathBuilder {

    /// Accumulates path data in fixed-point units of `10^-decimalPlaces`, so
    /// every delta is an exact integer and formatting never involves a
    /// locale or floating-point printing.
    fileprivate nonisolated struct Writer {
        struct Point {
            var x: Int
            var y: Int
        }

        let decimalPlaces: Int
        private let unitsPerPoint: Double
        private let divisor: Int
        var output = ""

        private var lastCommand: Character?
        /// Whether the previous token was a number, so the next one may need
        /// a separator.
        private var followsNumber = false
        /// Whether that number contained a decimal point. A following `.5`
        /// can then start straight after it.
        private var previousHasPoint = false

        init(decimalPlaces: Int) {
            self.decimalPlaces = decimalPlaces
            var divisor = 1
            for _ in 0..<decimalPlaces { divisor *= 10 }
            self.divisor = divisor
            self.unitsPerPoint = Double(divisor)
        }

        func quantized(_ point: FieldPoint) -> Point {
            Point(x: units(point.x), y: units(point.y))
        }

        private func units(_ value: Double) -> Int {
            let scaled = (value * unitsPerPoint).rounded()
            guard scaled.isFinite else { return 0 }
            return Int(max(min(scaled, Double(Int32.max)), Double(Int32.min)))
        }

        /// Writes a command letter unless it repeats the previous one, in
        /// which case the SVG grammar implies it. `M` and `Z` are always
        /// written: a repeated `M` would read as line-tos.
        mutating func command(_ letter: Character) {
            if letter == lastCommand, letter != "M", letter != "Z" { return }
            output.append(letter)
            lastCommand = letter
            followsNumber = false
        }

        mutating func number(_ value: Int) {
            let text = formatted(value)
            if followsNumber {
                let first = text.first
                let needsSeparator = !(first == "-" || (first == "." && previousHasPoint))
                if needsSeparator { output.append(" ") }
            }
            output += text
            followsNumber = true
            previousHasPoint = text.contains(".")
        }

        /// `125` at two places is `1.25`; `-50` is `-.5`; `300` is `3`.
        private func formatted(_ value: Int) -> String {
            guard value != 0 else { return "0" }
            let sign = value < 0 ? "-" : ""
            let magnitude = value.magnitude
            guard decimalPlaces > 0 else { return sign + String(magnitude) }

            let whole = magnitude / UInt(divisor)
            var fraction = String(magnitude % UInt(divisor))
            fraction = String(repeating: "0", count: decimalPlaces - fraction.count) + fraction
            while fraction.last == "0" { fraction.removeLast() }

            if fraction.isEmpty { return sign + String(whole) }
            return sign + (whole == 0 ? "" : String(whole)) + "." + fraction
        }
    }
}
