#if canImport(AppKit)
import Foundation
import LoomTools
import XCTest

final class CommandCheckModuleTests: XCTestCase {
    func testCheckAcceptsViewlessModuleWhileCheckingModuleErrors() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("loom-check-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }

        let screen = folder.appendingPathComponent("Screen.loom")
        let parts = folder.appendingPathComponent("Parts.loom")
        let viewless = folder.appendingPathComponent("Viewless.loom")
        try """
        import parts from "./Parts.loom"
        parts.Tile()
        """.write(to: screen, atomically: true, encoding: .utf8)
        try #"component Tile { Text("Shared component") }"#.write(to: parts, atomically: true, encoding: .utf8)

        let command = LoomDeveloperCommand(currentDirectory: folder)
        let directory = command.run(["check", folder.path])
        XCTAssertTrue(directory.ok, directory.message)
        XCTAssertEqual(directory.payload["checked"] as? Int, 2)
        XCTAssertEqual(directory.payload["nodes"] as? Int, 1)

        let module = command.run(["check", parts.path])
        XCTAssertTrue(module.ok, module.message)
        XCTAssertEqual(module.payload["checked"] as? Int, 1)
        XCTAssertEqual(module.payload["nodes"] as? Int, 0)

        try "state count = 0".write(to: viewless, atomically: true, encoding: .utf8)
        let noView = command.run(["check", viewless.path])
        XCTAssertFalse(noView.ok)
        XCTAssertTrue(noView.message.contains("no views"), noView.message)

        try #"import "./Missing.loom""#.write(to: parts, atomically: true, encoding: .utf8)
        let broken = command.run(["check", parts.path])
        XCTAssertFalse(broken.ok)
        XCTAssertTrue(broken.message.contains("Missing.loom"), broken.message)
    }

    func testCheckResolvesParentModuleInsideEnclosingLoomFolder() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("loom-parent-\(UUID().uuidString)")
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

        let command = LoomDeveloperCommand(currentDirectory: temp)
        let inside = command.run(["check", home.path])
        XCTAssertTrue(inside.ok, inside.message)

        let escaped = pages.appendingPathComponent("escaped.loom")
        try """
        import secret from "../../escape.loom"
        secret.Secret()
        """.write(to: escaped, atomically: true, encoding: .utf8)
        let outsideLoom = command.run(["check", escaped.path])
        XCTAssertFalse(outsideLoom.ok)
        XCTAssertTrue(outsideLoom.message.contains("leaves the source directory"), outsideLoom.message)

        let plainHome = plain.appendingPathComponent("home.loom")
        try """
        import parts from "../parts.loom"
        parts.Outside()
        """.write(to: plainHome, atomically: true, encoding: .utf8)
        let noLoomFolder = command.run(["check", plainHome.path])
        XCTAssertFalse(noLoomFolder.ok)
        XCTAssertTrue(noLoomFolder.message.contains("leaves the source directory"), noLoomFolder.message)
    }
}
#endif
