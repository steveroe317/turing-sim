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

    /// - Parameters:
    ///   - scale: Canvas points per field unit.
    ///   - extent: The traced field's far corner, `(width - 1, height - 1)`
    ///     in field units. When given, runs along the field's border are
    ///     written as straight lines; see ``FieldPoint/borderEdges(extent:)``.
    func pathData(
        for contours: [IsoContour],
        scale: Double = 1.0,
        extent: FieldPoint? = nil
    ) -> String {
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
                let edges = extent.map { extent in
                    contour.points.map { $0.borderEdges(extent: extent) }
                } ?? []
                appendCatmullRom(
                    points,
                    borderEdges: edges,
                    isClosed: contour.isClosed,
                    from: start,
                    into: &writer
                )
            }

            if contour.isClosed {
                writer.command("Z")
            }
        }

        return writer.output
    }

    /// Control points are `p1 + (p2 - p0) / 6` and `p2 - (p3 - p1) / 6`, the
    /// standard uniform Catmull-Rom to Bézier conversion.
    ///
    /// A segment whose ends lie on the same side of the field is the border
    /// itself and is written as a straight `l`. Where a curve meets such a
    /// run, the neighbour across the corner is replaced by the corner point,
    /// as at the end of an open contour. The curve then leaves along its own
    /// chord instead of bending to anticipate the border, which would notch
    /// the shape or overshoot the edge.
    private func appendCatmullRom(
        _ points: [FieldPoint],
        borderEdges edges: [UInt8],
        isClosed: Bool,
        from start: Writer.Point,
        into writer: inout Writer
    ) {
        let count = points.count
        let segmentCount = isClosed ? count : count - 1

        /// Whether segment `index`, from point `index` to the next, follows
        /// the border. Segments past the ends of an open contour count as
        /// absent, which clamps the same way.
        func isStraight(_ index: Int) -> Bool {
            guard !edges.isEmpty else { return false }
            return edges[index] & edges[(index + 1) % count] != 0
        }

        func hasCurveBefore(_ index: Int) -> Bool {
            if isClosed { return !isStraight((index - 1 + count) % count) }
            return index > 0 && !isStraight(index - 1)
        }

        func hasCurveAfter(_ index: Int) -> Bool {
            if isClosed { return !isStraight((index + 1) % count) }
            return index + 1 < segmentCount && !isStraight(index + 1)
        }

        var current = start
        var previousWasCurve = false

        for index in 0..<segmentCount {
            let p1 = points[index]
            let p2 = points[(index + 1) % count]

            if isStraight(index) {
                let end = writer.quantized(p2)
                writer.command("l")
                writer.number(end.x - current.x)
                writer.number(end.y - current.y)
                current = end
                previousWasCurve = false
                continue
            }

            let p0 = hasCurveBefore(index) ? points[(index - 1 + count) % count] : p1
            let p3 = hasCurveAfter(index) ? points[(index + 2) % count] : p2

            let control2 = writer.quantized(p2 - (p3 - p1) / 6.0)
            let end = writer.quantized(p2)

            // After another curve, the first control point is the reflection
            // `s` implies, because both segments share their neighbours. After
            // a straight run or at the start it has to be spelt out.
            if previousWasCurve {
                writer.command("s")
            } else {
                let control1 = writer.quantized(p1 + (p2 - p0) / 6.0)
                writer.command("c")
                writer.number(control1.x - current.x)
                writer.number(control1.y - current.y)
            }
            writer.number(control2.x - current.x)
            writer.number(control2.y - current.y)
            writer.number(end.x - current.x)
            writer.number(end.y - current.y)
            current = end
            previousWasCurve = true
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
