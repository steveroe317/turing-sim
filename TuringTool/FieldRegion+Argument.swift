//
//  FieldRegion+Argument.swift
//  TuringTool
//

import ArgumentParser
import Foundation

/// Lets `--crop` take `x,y,width,height` in grid cells.
///
/// The conformance lives in the tool rather than in Core so that Core stays
/// free of an ArgumentParser dependency.
extension FieldRegion: ExpressibleByArgument {
    init?(argument: String) {
        let parts = argument
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }

        guard parts.count == 4 else { return nil }

        guard
            let x = Int(parts[0]),
            let y = Int(parts[1]),
            let width = Int(parts[2]),
            let height = Int(parts[3]),
            width > 0,
            height > 0,
            x >= 0,
            y >= 0
        else { return nil }

        self.init(x: x, y: y, width: width, height: height)
    }
}
