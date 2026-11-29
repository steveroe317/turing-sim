//
//  SizeLimitedVectorizerTests.swift
//  TuringSimTests
//

import Foundation
import Testing
@testable import TuringSim

struct SizeLimitedVectorizerTests {

    /// Wavy stripes: enough contour to need several kilobytes at a fine
    /// tolerance, like a small maze.
    private static let field: ScalarField = {
        let size = 101
        var values = [Double]()
        values.reserveCapacity(size * size)
        for x in 0..<size {
            for y in 0..<size {
                let phase = Double(x) / 3 + 2 * sin(Double(y) / 7)
                values.append(0.5 + 0.5 * sin(phase))
            }
        }
        return ScalarField(width: size, height: size, values: values)
    }()

    private static let wrapperBytes = 150

    private static func limited(maximumBytes: Int) -> (SizeLimitedVectorizer, PatternVectorizer.Traced) {
        var vectorizer = PatternVectorizer()
        vectorizer.threshold = 0.5
        vectorizer.tolerance = 0.2
        vectorizer.decimalPlaces = 0
        let traced = vectorizer.trace(field: field)
        return (SizeLimitedVectorizer(vectorizer: vectorizer, maximumBytes: maximumBytes), traced)
    }

    private static func measure(_ pathData: String) -> Int {
        pathData.utf8.count + wrapperBytes
    }

    @Test(arguments: [1500, 2500])
    func raisesToleranceUntilTheFileFits(maximumBytes: Int) {
        let (limited, traced) = Self.limited(maximumBytes: maximumBytes)
        let unlimited = Self.measure(limited.vectorizer.render(traced).pathData)
        #expect(unlimited > maximumBytes)

        let fit = limited.fit(traced, measure: Self.measure)

        #expect(fit.fits)
        #expect(fit.isAdjusted)
        #expect(fit.byteCount <= maximumBytes)
        #expect(fit.byteCount == Self.measure(fit.result.pathData))
        #expect(fit.result.tolerance > 0.2)
        // Bisection should land close to the budget, not far under it.
        #expect(fit.byteCount > maximumBytes * 3 / 4)
    }

    @Test func leavesAFileThatAlreadyFitsAlone() {
        let (limited, traced) = Self.limited(maximumBytes: 10_000_000)

        let fit = limited.fit(traced, measure: Self.measure)

        #expect(fit.fits)
        #expect(!fit.isAdjusted)
        #expect(fit.result.tolerance == 0.2)
        #expect(fit.result.pathData == limited.vectorizer.render(traced).pathData)
    }

    @Test func returnsTheSmallestFileWhenTheLimitIsUnreachable() {
        let (limited, traced) = Self.limited(maximumBytes: 300)

        let fit = limited.fit(traced, measure: Self.measure)

        #expect(!fit.fits)
        #expect(fit.byteCount > 300)
        #expect(fit.result.tolerance == limited.maximumTolerance)
    }
}
