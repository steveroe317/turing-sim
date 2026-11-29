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
        self.decimalPlaces = max(0, decimalPlaces)
        self.smoothing = smoothing
    }

    /// Locale-independent on purpose. A locale that writes decimals with a
    /// comma would produce path data that no SVG parser can read, so this
    /// pins the format rather than following the user's locale.
    private var numberStyle: FloatingPointFormatStyle<Double> {
        FloatingPointFormatStyle<Double>()
            .precision(.fractionLength(0...decimalPlaces))
            .grouping(.never)
            .locale(Locale(identifier: "en_US_POSIX"))
    }

    private func format(_ value: Double, using style: FloatingPointFormatStyle<Double>) -> String {
        let rounder = pow(10.0, Double(decimalPlaces))
        let rounded = (value * rounder).rounded() / rounder
        if rounded == 0 { return "0" }
        return rounded.formatted(style)
    }

    func pathData(for contours: [IsoContour], scale: Double = 1.0) -> String {
        let style = numberStyle
        var output = ""
        output.reserveCapacity(contours.reduce(0) { $0 + $1.points.count } * 24)

        for contour in contours {
            let points = contour.points.map { $0.scaled(by: scale) }
            guard points.count >= 3 else { continue }

            output += "M"
            output += format(points[0].x, using: style)
            output += " "
            output += format(points[0].y, using: style)

            switch smoothing {
            case .polyline:
                for point in points.dropFirst() {
                    output += "L"
                    output += format(point.x, using: style)
                    output += " "
                    output += format(point.y, using: style)
                }

            case .catmullRom:
                appendCatmullRom(
                    points,
                    isClosed: contour.isClosed,
                    style: style,
                    into: &output
                )
            }

            if contour.isClosed {
                output += "Z"
            }
        }

        return output
    }

    /// Control points are `p1 + (p2 - p0) / 6` and `p2 - (p3 - p1) / 6`, the
    /// standard uniform Catmull-Rom to Bézier conversion.
    private func appendCatmullRom(
        _ points: [FieldPoint],
        isClosed: Bool,
        style: FloatingPointFormatStyle<Double>,
        into output: inout String
    ) {
        let count = points.count
        let segmentCount = isClosed ? count : count - 1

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

            let control1 = p1 + (p2 - p0) / 6.0
            let control2 = p2 - (p3 - p1) / 6.0

            output += "C"
            output += format(control1.x, using: style)
            output += " "
            output += format(control1.y, using: style)
            output += " "
            output += format(control2.x, using: style)
            output += " "
            output += format(control2.y, using: style)
            output += " "
            output += format(p2.x, using: style)
            output += " "
            output += format(p2.y, using: style)
        }
    }
}
