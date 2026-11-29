//
//  Log.swift
//  TuringTool
//

import Foundation

/// Diagnostics go to stderr so stdout carries only results and the tool can be
/// piped without the progress chatter mixing into the output.
enum Log {
    static func note(_ message: String) {
        write(message + "\n")
    }

    /// Rewrites the current line, for progress that should not scroll.
    static func progress(_ message: String) {
        write("\r\u{1B}[2K" + message)
    }

    /// Erases the progress line so a note can be written in its place. The
    /// next ``progress(_:)`` call redraws the bar.
    static func clearProgress() {
        write("\r\u{1B}[2K")
    }

    static func endProgress() {
        write("\n")
    }

    private static func write(_ text: String) {
        FileHandle.standardError.write(Data(text.utf8))
    }
}
