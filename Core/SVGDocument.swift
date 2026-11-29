//
//  SVGDocument.swift
//  TuringSim
//

import Foundation

/// A minimal SVG wrapper around one compound path.
///
/// Nothing here embeds a raster. The output is path geometry only, which is
/// what makes it usable as an Icon Composer layer — an `<image>` element
/// carrying a base64 PNG would scale no better than the PNG did.
nonisolated struct SVGDocument: Sendable {

    /// Icon Composer wants each layer as its own file, unshaded, on the full
    /// canvas. ``SVGDocument/layers(pathData:size:foregroundFill:backgroundFill:)``
    /// produces that pair.
    struct LayerSet: Sendable {
        var background: SVGDocument
        var foreground: SVGDocument
    }

    var size: Double
    var pathData: String
    var fill: String
    var backgroundFill: String?
    var usesEvenOddFill: Bool = true

    init(
        size: Double,
        pathData: String,
        fill: String = "#1B2A4A",
        backgroundFill: String? = nil,
        usesEvenOddFill: Bool = true
    ) {
        self.size = size
        self.pathData = pathData
        self.fill = fill
        self.backgroundFill = backgroundFill
        self.usesEvenOddFill = usesEvenOddFill
    }

    func render() -> String {
        let dimension = Self.formatted(size)
        var markup = """
            <svg xmlns="http://www.w3.org/2000/svg" \
            viewBox="0 0 \(dimension) \(dimension)" \
            width="\(dimension)" height="\(dimension)">
            """

        if let backgroundFill {
            markup += """
                <rect width="\(dimension)" height="\(dimension)" fill="\(backgroundFill)"/>
                """
        }

        if !pathData.isEmpty {
            let rule = usesEvenOddFill ? #" fill-rule="evenodd""# : ""
            markup += #"<path\#(rule) fill="\#(fill)" d="\#(pathData)"/>"#
        }

        markup += "</svg>"
        return markup
    }

    /// Splits the artwork into the flat background and foreground files that
    /// Icon Composer expects. Neither layer carries shadows, gradients or
    /// highlights — those are applied by the tool, and baking them in here
    /// fights the per-layer refraction iOS 27 applies.
    static func layers(
        pathData: String,
        size: Double,
        foregroundFill: String,
        backgroundFill: String
    ) -> LayerSet {
        LayerSet(
            background: SVGDocument(
                size: size,
                pathData: "",
                fill: backgroundFill,
                backgroundFill: backgroundFill
            ),
            foreground: SVGDocument(
                size: size,
                pathData: pathData,
                fill: foregroundFill,
                backgroundFill: nil
            )
        )
    }

    private static func formatted(_ value: Double) -> String {
        let style = FloatingPointFormatStyle<Double>()
            .precision(.fractionLength(0...3))
            .grouping(.never)
            .locale(Locale(identifier: "en_US_POSIX"))
        return value.formatted(style)
    }
}
