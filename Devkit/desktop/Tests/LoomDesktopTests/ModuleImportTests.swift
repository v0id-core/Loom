@testable import LoomDesktop
import Foundation
import LoomCompiler
import LoomCore
import XCTest

final class ModuleImportTests: XCTestCase {
    func testParentModuleImportUsesNearestEnclosingLoomFolder() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("loom-desktop-parent-\(UUID().uuidString)")
        let loom = temp.appendingPathComponent("Loom")
        let pages = loom.appendingPathComponent("pages")
        let plain = temp.appendingPathComponent("plain/pages")
        try FileManager.default.createDirectory(at: pages, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: temp) }

        try #"component Tile(text) { Text(text).id("tile") }"#.write(to: loom.appendingPathComponent("parts.loom"), atomically: true, encoding: .utf8)
        try #"component Secret { Text("No") }"#.write(to: temp.appendingPathComponent("escape.loom"), atomically: true, encoding: .utf8)
        try #"component Outside { Text("No") }"#.write(to: temp.appendingPathComponent("plain/parts.loom"), atomically: true, encoding: .utf8)

        let home = pages.appendingPathComponent("home.loom")
        try """
        import parts from "../parts.loom"
        parts.Tile(text: "Ready")
        """.write(to: home, atomically: true, encoding: .utf8)

        XCTAssertEqual(
            LoomScreenBuild.moduleRoot(for: pages).path,
            loom.standardizedFileURL.resolvingSymlinksInPath().path
        )
        XCTAssertEqual(
            LoomScreenBuild.moduleRoot(for: plain).path,
            plain.standardizedFileURL.resolvingSymlinksInPath().path
        )

        let screen = try Screen(Options([home.path]))
        screen.frame(CGSize(width: 200, height: 200), scale: 1, time: 0)
        var tile: Element?
        if screen.runtime.root.style.id == "tile" { tile = screen.runtime.root }
        screen.runtime.root.forEachDescendant { if $0.style.id == "tile" { tile = $0 } }
        XCTAssertEqual(tile?.kind, .text)
        XCTAssertEqual(tile?.style.rawText, "Ready")

        let escaped = pages.appendingPathComponent("escaped.loom")
        try """
        import secret from "../../escape.loom"
        secret.Secret()
        """.write(to: escaped, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try Screen(Options([escaped.path]))) { error in
            XCTAssertTrue(String(describing: error).contains("leaves the source directory"), "\(error)")
        }

        let plainHome = plain.appendingPathComponent("home.loom")
        try """
        import parts from "../parts.loom"
        parts.Outside()
        """.write(to: plainHome, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try Screen(Options([plainHome.path]))) { error in
            XCTAssertTrue(String(describing: error).contains("leaves the source directory"), "\(error)")
        }
    }
}
