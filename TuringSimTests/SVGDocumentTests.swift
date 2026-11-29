//
//  SVGDocumentTests.swift
//  TuringSimTests
//

import Testing
@testable import TuringSim

struct SVGDocumentTests {

    @Test func renderContainsOnlyVectorGeometry() {
        let document = SVGDocument(size: 1024, pathData: "M0 0L1 1Z", backgroundFill: "#FFFFFF")

        let markup = document.render()

        #expect(markup.hasPrefix("<svg "))
        #expect(markup.hasSuffix("</svg>"))
        #expect(markup.contains(#"viewBox="0 0 1024 1024""#))
        #expect(markup.contains(#"fill-rule="evenodd""#))
        #expect(markup.contains("<rect"))
        #expect(!markup.contains("<image"))
    }

    @Test func layersSplitBackgroundAndForeground() {
        let set = SVGDocument.layers(
            pathData: "M0 0L1 1Z",
            size: 512,
            foregroundFill: "#000000",
            backgroundFill: "#FFFFFF"
        )

        let background = set.background.render()
        let foreground = set.foreground.render()

        #expect(background.contains("<rect"))
        #expect(!background.contains("<path"))
        #expect(foreground.contains("<path"))
        #expect(!foreground.contains("<rect"))
    }
}
