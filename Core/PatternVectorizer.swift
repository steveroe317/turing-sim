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
        /// Decimation tolerance used, in grid cells.
        var tolerance: Double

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

    /// The tolerance-independent half of the pipeline: crop, choose the
    /// level and trace the isolines. Simplifying and writing can then be
    /// repeated on the result, which is what a size-limited export does.
    struct Traced: Sendable {
        var contours: [IsoContour]
        var threshold: Double
        var cellsPerEdge: Int
        /// Far corner of the traced field, `(width - 1, height - 1)`, so the
        /// path builder can recognise contour runs along its border.
        var extent: FieldPoint
        /// Canvas points per cell.
        var scale: Double
    }

    func vectorize(field input: ScalarField) -> Result {
        render(trace(field: input))
    }

    func trace(field input: ScalarField) -> Traced {
        let field = region.map { input.cropped(to: $0) } ?? input
        let level = threshold ?? OtsuThreshold.value(for: field)

        let contours = IsoContourExtractor.contours(
            in: field,
            threshold: level,
            minimumPointCount: minimumPointCount
        )

        // Map cell coordinates onto the canvas. The field spans
        // (cellsPerEdge - 1) cell widths between its first and last samples.
        let cellsPerEdge = max(field.width, field.height)
        let spans = Double(max(1, cellsPerEdge - 1))

        return Traced(
            contours: contours,
            threshold: level,
            cellsPerEdge: cellsPerEdge,
            extent: FieldPoint(x: Double(field.width - 1), y: Double(field.height - 1)),
            scale: canvasSize / spans
        )
    }

    /// Decimates and writes a traced field. `tolerance` overrides the
    /// configured one, in grid cells.
    func render(_ traced: Traced, tolerance: Double? = nil) -> Result {
        let tolerance = tolerance ?? self.tolerance
        let simplified = tolerance > 0
            ? ContourSimplifier.simplified(
                traced.contours,
                tolerance: tolerance,
                extent: traced.extent
            )
            : traced.contours

        let builder = SVGPathBuilder(
            decimalPlaces: decimalPlaces,
            smoothing: smoothing
        )

        return Result(
            pathData: builder.pathData(for: simplified, scale: traced.scale, extent: traced.extent),
            threshold: traced.threshold,
            contourCount: simplified.count,
            pointCount: simplified.reduce(0) { $0 + $1.points.count },
            tracedCellsPerEdge: traced.cellsPerEdge,
            tolerance: tolerance,
            toleranceInPoints: tolerance * traced.scale
        )
    }
}
