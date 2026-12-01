//
//  ExportCommand.swift
//  TuringTool
//

import ArgumentParser
import Foundation

struct ExportCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "export",
        abstract: "Run the simulation and write the pattern as SVG path geometry.",
        discussion: """
            The output contains vector paths only — no embedded raster — so it \
            can be used directly as an Icon Composer layer.

            Refinement is the setting that matters most for quality. At the \
            app's default grid a stripe is about 16 cells across, which traces \
            coarsely. --refine 2 runs a 402-cell grid with the timestep scaled \
            to match, giving roughly twice the samples per stripe. The cost is \
            quartic: --refine 2 is about 16x the work of --refine 1.

            --seeding center starts from a single central patch, as the app \
            does after Reset. The pattern grows outward with four-fold \
            symmetry and needs enough generations to reach the edges; a \
            centred --crop-side helps.

            One run can export a series. Files are written to --export-dir as \
            <name>-NNNNN.svg, numbered in base generations (the units of \
            --generations, independent of --refine). The series runs from \
            --export-start every --export-step generations, and the final \
            generation is always written. For example, --generations 12000 \
            --export-step 1000 writes maze-01000.svg through maze-12000.svg.

            A threshold sweep traces each exported snapshot at several levels, \
            adding the level to the name as _NNN (three decimal places). For \
            example, --threshold 0.15 --threshold-step 0.05 \
            --threshold-limit 0.35 writes maze-06000_150.svg through \
            maze-06000_350.svg.

            --max-bytes keeps every file within a size budget, such as the \
            5 KB Icon Composer recommends, by raising the decimation tolerance \
            until it fits. Combine it with --decimals 0, which is invisible at \
            icon sizes, and a --crop-side, which keeps the most detail.

            --options-file <path> reads options from a file, spliced in where \
            it appears, so options after it override the file. A file holds \
            any number of options per line and may have blank lines. A # at \
            the start of a line or after a space starts a comment, so quote \
            colours: --fill "#1B2A4A". Quotes also allow spaces in values. A \
            file may include other files, relative to itself, and may start \
            with the subcommand name.
            """
    )

    // MARK: Options files

    /// Declared for --help only: `TuringTool.main()` expands every
    /// occurrence before parsing, so this never receives a value.
    @Option(help: ArgumentHelp("Read more options from a file; repeatable.", valueName: "path"))
    var optionsFile: [String] = []

    // MARK: Pattern

    @Option(name: .shortAndLong, help: "Named preset; see `turingtool list-presets`.")
    var preset: String = "Cerebellum"

    @Option(help: "Feed rate f, overriding the preset.")
    var feed: Double?

    @Option(help: "Kill rate k, overriding the preset.")
    var kill: Double?

    @Option(help: "Grid size before refinement.")
    var baseCells: Int = 201

    @Option(name: .shortAndLong, help: "Grid refinement factor. Quartic cost.")
    var refine: Int = 2

    @Option(name: .shortAndLong, help: "Generations before refinement.")
    var generations: Int = 6000

    @Option(help: "Initial state: 'center' for one central patch (as after Reset), 'random' to add random patches.")
    var seeding: SeedingMode = .random

    @Option(help: "Random seed for --seeding random, for reproducible runs (default: 7).")
    var randomSeed: UInt64?

    private static let defaultRandomSeed: UInt64 = 7

    // MARK: Vectorisation

    @Option(help: "Isoline level, or the first level of a sweep. Omit to choose it with Otsu's method.")
    var threshold: Double?

    @Option(help: "Step for a threshold sweep from --threshold up to --threshold-limit.")
    var thresholdStep: Double?

    @Option(help: "Last threshold of a sweep, inclusive if a step lands on it.")
    var thresholdLimit: Double?

    /// The sweep, when all three threshold options are given.
    private var sweep: ThresholdSweep? {
        guard let threshold, let thresholdStep, let thresholdLimit else { return nil }
        return ThresholdSweep(start: threshold, step: thresholdStep, limit: thresholdLimit)
    }

    @Option(name: .shortAndLong, help: "Decimation tolerance in grid cells. 0 keeps every point.")
    var tolerance: Double = 0.2

    @Flag(inversion: .prefixedNo, help: "Fit Bézier curves through the contour points.")
    var smooth: Bool = true

    @Option(help: "Drop contours with fewer points than this, as speckle.")
    var minimumPoints: Int = 8

    // MARK: Output

    @Option(name: .shortAndLong, help: "Canvas size in points. 1024 for an Apple app icon.")
    var canvas: Double = 1024

    @Option(help: ArgumentHelp("Crop window in cells.", valueName: "x,y,width,height"))
    var crop: FieldRegion?

    @Option(help: "Centred square crop, in cells. Prefer this over shrinking for small icons.")
    var cropSide: Int?

    @Option(help: "Foreground fill colour.")
    var fill: String = "#1B2A4A"

    @Option(help: "Background fill colour, or 'none' for a transparent background.")
    var background: String = "#F3EFE4"

    @Option(help: "Decimal places in path data.")
    var decimals: Int = 2

    @Option(help: "Largest size for each written file, in bytes. Raises --tolerance as needed to fit.")
    var maxBytes: Int?

    @Flag(help: "Also write separate -background and -foreground files for Icon Composer.")
    var layers: Bool = false

    @Option(
        help: ArgumentHelp("Directory for the exported files; must exist.", valueName: "directory"),
        completion: .directory
    )
    var exportDir: String = "."

    @Option(name: .shortAndLong, help: "File name prefix; files are <name>-NNNNN.svg.")
    var name: String = "maze"

    @Option(help: "First base generation to export (default: --export-step).")
    var exportStart: Int?

    @Option(help: "Base generations between exports (default: --generations).")
    var exportStep: Int?

    /// The export series with defaults resolved: the step defaults to the whole
    /// run and the start to one step, so by default only the final generation
    /// is written.
    private var schedule: ExportSchedule {
        let step = exportStep ?? generations
        return ExportSchedule(start: exportStart ?? step, step: step, last: generations)
    }

    // MARK: Validation

    func validate() throws {
        guard refine >= 1 else {
            throw ValidationError("--refine must be at least 1.")
        }
        guard baseCells > 2 else {
            throw ValidationError("--base-cells must be greater than 2.")
        }
        guard generations >= 0 else {
            throw ValidationError("--generations cannot be negative.")
        }
        guard tolerance >= 0 else {
            throw ValidationError("--tolerance cannot be negative.")
        }
        guard canvas > 0 else {
            throw ValidationError("--canvas must be positive.")
        }
        guard decimals >= 0, decimals <= 6 else {
            throw ValidationError("--decimals must be between 0 and 6.")
        }
        guard minimumPoints >= 3 else {
            throw ValidationError("--minimum-points must be at least 3.")
        }
        if let maxBytes, maxBytes < 200 {
            throw ValidationError("--max-bytes must be at least 200; the SVG wrapper alone is over 100 bytes.")
        }
        if let cropSide, cropSide <= 0 {
            throw ValidationError("--crop-side must be positive.")
        }
        if seeding == .center, randomSeed != nil {
            throw ValidationError("--random-seed only applies to --seeding random.")
        }
        if thresholdStep != nil || thresholdLimit != nil {
            try validateSweep()
        }
        if let exportStep, exportStep < 1 {
            throw ValidationError("--export-step must be at least 1.")
        }
        if let exportStart, exportStart < 0 {
            throw ValidationError("--export-start cannot be negative.")
        }
        guard !name.isEmpty, !name.contains("/") else {
            throw ValidationError("--name must be non-empty and cannot contain '/'.")
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: exportDir, isDirectory: &isDirectory),
              isDirectory.boolValue
        else {
            throw ValidationError("--export-dir '\(exportDir)' does not exist or is not a directory.")
        }
        if crop != nil, cropSide != nil {
            throw ValidationError("Use either --crop or --crop-side, not both.")
        }
        if feed == nil || kill == nil, SimPreset.named(preset) == nil {
            throw ValidationError(
                "Unknown preset '\(preset)'. Run `turingtool list-presets` to see the options."
            )
        }
    }

    private func validateSweep() throws {
        guard let threshold, let thresholdStep, let thresholdLimit, let sweep else {
            throw ValidationError(
                "A threshold sweep needs --threshold, --threshold-step and --threshold-limit together."
            )
        }
        guard thresholdStep >= 0.001 else {
            throw ValidationError("--threshold-step must be at least 0.001 so each level gets its own _NNN suffix.")
        }
        guard threshold >= 0, thresholdLimit < 1 else {
            throw ValidationError("A threshold sweep must lie between 0 and 1: 0 <= --threshold, --threshold-limit < 1.")
        }
        guard thresholdLimit >= threshold else {
            throw ValidationError("--threshold-limit cannot be below --threshold.")
        }
        let suffixes = sweep.values.map(ThresholdSweep.suffix(for:))
        guard Set(suffixes).count == suffixes.count else {
            throw ValidationError("Two sweep levels round to the same _NNN suffix; use a larger --threshold-step.")
        }
    }

    // MARK: Run

    func run() async throws {
        let resolved = SimPreset.named(preset)
        let refinement = SimRefinement(
            factor: refine,
            baseF: feed ?? resolved?.f ?? 0.055,
            baseK: kill ?? resolved?.k ?? 0.062,
            baseCellsPerEdge: baseCells,
            baseGenerations: generations
        )

        try await simulateAndWrite(refinement)
    }

    private func simulateAndWrite(_ refinement: SimRefinement) async throws {
        let edge = refinement.cellsPerEdge
        let totalGenerations = refinement.generations
        let seed = randomSeed ?? Self.defaultRandomSeed
        let schedule = schedule
        let exportGenerations = schedule.generations
        let sweep = sweep
        // nil asks the vectoriser for Otsu's level.
        let levels: [Double?] = sweep?.values.map(Optional.some) ?? [threshold]
        let fileCount = exportGenerations.count * levels.count
        let seedingDescription = switch seeding {
        case .center: "center"
        case .random: "random (seed \(seed))"
        }

        Log.note(
            """
            grid        \(edge) x \(edge)
            generations \(totalGenerations)
            seeding     \(seedingDescription)
            work        \(refinement.estimatedCellUpdates.formatted(.number.notation(.compactName))) cell updates
            exports     \(fileCount) \(fileCount == 1 ? "file" : "files"), \
            generations \(exportGenerations.first ?? 0)…\(exportGenerations.last ?? 0) → \(exportDir)
            f, k        \(number(refinement.f, places: 6)), \(number(refinement.k, places: 6)) \
            (base \(number(refinement.baseF, places: 4)), \(number(refinement.baseK, places: 4)))
            """
        )
        if let sweep, let first = levels.first ?? nil, let last = levels.last ?? nil {
            Log.note(
                "thresholds  \(number(first, places: 3))…\(number(last, places: 3)) "
                    + "step \(number(sweep.step, places: 3)) (\(levels.count) values)"
            )
        }
        if schedule.start > generations {
            Log.note("note        --export-start is past --generations; writing the final generation only")
        }

        // The engine starts with the centre patch already in place.
        let engine = await SimEngine(refinement: refinement)
        if seeding == .random {
            await engine.seedRandomly(
                probability: refinement.seedProbability,
                randomSeed: seed
            )
        }

        var vectorizer = PatternVectorizer()
        vectorizer.threshold = threshold
        vectorizer.tolerance = tolerance
        vectorizer.smoothing = smooth ? .catmullRom : .polyline
        vectorizer.decimalPlaces = decimals
        vectorizer.canvasSize = canvas
        vectorizer.minimumPointCount = minimumPoints
        vectorizer.region = resolvedRegion(fieldSize: edge)

        let directory = URL(filePath: exportDir, directoryHint: .isDirectory)
        let start = ContinuousClock.now
        let chunk = max(1, totalGenerations / 100)
        let stepsPerGeneration = Int(refinement.timestepRatio)
        var completed = 0

        for generation in exportGenerations {
            // Export targets are base generations; the engine counts refined steps.
            let target = generation * stepsPerGeneration

            while completed < target {
                let step = min(chunk, target - completed)
                await engine.advance(by: step)
                completed += step

                let fraction = Double(completed) / Double(max(1, totalGenerations))
                Log.progress("simulating  \(number(fraction * 100, places: 1))%")
            }

            // Convert once per snapshot; each level then traces the same field.
            let field = ScalarField.levels(of: await engine.snapshot())
            let generationStem = ExportSchedule.fileStem(name: name, generation: generation)
            Log.clearProgress()

            for level in levels {
                vectorizer.threshold = level
                let result = vectorize(field, with: vectorizer)
                let suffix = sweep == nil ? "" : ThresholdSweep.suffix(for: result.threshold)
                let source = level == nil ? "(Otsu)" : "(supplied)"

                Log.note(
                    "gen \(generation)  level \(number(result.threshold, places: 4)) \(source)  "
                        + "\(result.contourCount) contours, \(result.pointCount) points"
                )
                try writeOutput(
                    pathData: result.pathData,
                    to: directory.appending(path: generationStem + suffix).appendingPathExtension("svg")
                )
            }
        }
        Log.clearProgress()

        let elapsed = start.duration(to: .now)
        Log.note("finished in \(elapsed.formatted(.units(allowed: [.minutes, .seconds])))")
    }

    /// Vectorises at the configured tolerance, or, under --max-bytes, at the
    /// smallest tolerance whose file fits.
    private func vectorize(
        _ field: ScalarField,
        with vectorizer: PatternVectorizer
    ) -> PatternVectorizer.Result {
        guard let maxBytes else { return vectorizer.vectorize(field: field) }

        let limited = SizeLimitedVectorizer(vectorizer: vectorizer, maximumBytes: maxBytes)
        let traced = vectorizer.trace(field: field)
        // The main file is the largest written: the layer files carry the same
        // path with at most the same wrapper.
        let fit = limited.fit(traced) { document(pathData: $0).render().utf8.count }
        let result = fit.result

        let tolerance = "tolerance \(number(result.tolerance, places: 2)) cells "
            + "(\(number(result.toleranceInPoints, places: 1)) pt)"
        if !fit.fits {
            Log.note(
                "  warning: \(fit.byteCount) bytes at \(tolerance) is still over --max-bytes \(maxBytes); "
                    + "try a --crop-side, a larger --minimum-points or --decimals 0"
            )
        } else if fit.isAdjusted {
            Log.note("  fitted to \(maxBytes) bytes: \(tolerance)")
        }
        return result
    }

    private func document(pathData: String) -> SVGDocument {
        SVGDocument(
            size: canvas,
            pathData: pathData,
            fill: fill,
            backgroundFill: backgroundFill
        )
    }

    private var backgroundFill: String? {
        background.lowercased() == "none" ? nil : background
    }

    private func resolvedRegion(fieldSize: Int) -> FieldRegion? {
        if let crop { return crop.clamped(toWidth: fieldSize, height: fieldSize) }
        if let cropSide {
            return FieldRegion.centeredSquare(side: cropSide, in: fieldSize)
        }
        return nil
    }

    private func writeOutput(pathData: String, to url: URL) throws {
        let backgroundFill = backgroundFill
        let markup = document(pathData: pathData).render()
        try markup.write(to: url, atomically: true, encoding: .utf8)
        Log.note("  wrote \(url.path(percentEncoded: false)) (\(byteSize(markup)))")

        guard layers else { return }

        let set = SVGDocument.layers(
            pathData: pathData,
            size: canvas,
            foregroundFill: fill,
            backgroundFill: backgroundFill ?? ""
        )

        // A transparent background has nothing to put in a background layer,
        // so only the foreground is written.
        var layerFiles = [("foreground", set.foreground)]
        if backgroundFill != nil {
            layerFiles.insert(("background", set.background), at: 0)
        }

        let base = url.deletingPathExtension()
        let extensionName = url.pathExtension.isEmpty ? "svg" : url.pathExtension

        for (suffix, layer) in layerFiles {
            let layerURL = base
                .deletingLastPathComponent()
                .appending(path: "\(base.lastPathComponent)-\(suffix)")
                .appendingPathExtension(extensionName)

            let layerMarkup = layer.render()
            try layerMarkup.write(to: layerURL, atomically: true, encoding: .utf8)
            Log.note("  wrote \(layerURL.path(percentEncoded: false)) (\(byteSize(layerMarkup)))")
        }
    }

    // MARK: Formatting

    private func number(_ value: Double, places: Int) -> String {
        value.formatted(
            FloatingPointFormatStyle<Double>()
                .precision(.fractionLength(0...places))
                .grouping(.never)
                .locale(Locale(identifier: "en_US_POSIX"))
        )
    }

    private func byteSize(_ text: String) -> String {
        let bytes = text.utf8.count
        // Exact bytes too, so a file can be checked against --max-bytes.
        return "\(bytes.formatted(.byteCount(style: .file))), \(bytes) bytes"
    }
}
