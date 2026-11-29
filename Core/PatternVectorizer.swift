//
//  PatternVectorizer.swift
//  TuringSim
//

import Foundation

/// Snapshot in, SVG path data out.
///
/// The whole pipeline in one value type, so the command-line tool and any
/// future in-app export share the same behaviour: pick a threshold, trace the
/// isolines with marching squares, decimate, then emit curves.
nonisolated struct PatternVectorizer: Sendable {

    struct Result: Sendable {
        var pathData: String
        /// The level actually used, whether supplied or chosen by Otsu.
        var threshold: Double
        var contourCount: Int
        var pointCount: Int
        /// Side of the field that was traced, in cells.
        var tracedCellsPerEdge: Int

        /// Deviation the decimation was allowed, expressed in canvas points.
        var toleranceInPoints: Double
    }

    /// Isoline level. `nil` runs Otsu's method on the field.
    var threshold: Double?
    /// Decimation tolerance in grid cells. 0 keeps every traced point.
    var tolerance: Double = 0.2
    var smoothing: SVGPathBuilder.Smoothing = .catmullRom
    var decimalPlaces: Int = 2
    /// Side of the output canvas. 1024 for an Apple app icon.
    var canvasSize: Double = 1024
    /// Optional window into the field. Crop rather than shrink for small sizes.
    var region: FieldRegion?
    /// Contours shorter than this are dropped as speckle.
    var minimumPointCount: Int = 8

    func vectorize(_ snapshot: SimSnapshot) -> Result {
        vectorize(field: ScalarField.levels(of: snapshot))
    }

    func vectorize(field input: ScalarField) -> Result {
        let field = region.map { input.cropped(to: $0) } ?? input
        let level = threshold ?? OtsuThreshold.value(for: field)

        let traced = IsoContourExtractor.contours(
            in: field,
            threshold: level,
            minimumPointCount: minimumPointCount
        )

        let simplified = tolerance > 0
            ? ContourSimplifier.simplified(traced, tolerance: tolerance)
            : traced

        // Map cell coordinates onto the canvas. The field spans
        // (cellsPerEdge - 1) cell widths between its first and last samples.
        let spans = Double(max(1, max(field.width, field.height) - 1))
        let scale = canvasSize / spans

        let builder = SVGPathBuilder(
            decimalPlaces: decimalPlaces,
            smoothing: smoothing
        )

        return Result(
            pathData: builder.pathData(for: simplified, scale: scale),
            threshold: level,
            contourCount: simplified.count,
            pointCount: simplified.reduce(0) { $0 + $1.points.count },
            tracedCellsPerEdge: max(field.width, field.height),
            toleranceInPoints: tolerance * scale
        )
    }
}
