@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class AnimatedPaddingTests: XCTestCase {
    func testAnimatedPaddingMovesSmoothly() throws {
        let size = CGSize(width: 120, height: 80)
        let source = """
        state on = false
        ZStack(alignment: .topLeading) {
            Image("photo").frame(width: 100, height: 60).padding(on ? 20 : 0)
                .animation(duration: 1, curve: "linear")
        }.fillWidth().fillHeight()
        """
        let screen = try Screen(document: try LoomCompiler.compile(source), title: "", size: size, state: [:])
        var drawn: [CGRect] = []
        screen.draw { _, _, rect in
            drawn.append(rect)
            return true
        }
        screen.frame(size, scale: 1, time: 0)
        XCTAssertEqual(drawn.last, CGRect(x: 0, y: 0, width: 100, height: 60))

        drawn.removeAll()
        screen.runtime.set("on", .bool(true))
        screen.frame(size, scale: 1, time: 1.0)
        XCTAssertEqual(drawn.last, CGRect(x: 0, y: 0, width: 100, height: 60))

        drawn.removeAll()
        screen.frame(size, scale: 1, time: 1.5)
        let mid = try XCTUnwrap(drawn.last)
        XCTAssertEqual(mid.origin.x, 10, accuracy: 0.5)
        XCTAssertEqual(mid.origin.y, 10, accuracy: 0.5)
        XCTAssertEqual(mid.width, 80, accuracy: 0.5)
        XCTAssertEqual(mid.height, 40, accuracy: 0.5)

        drawn.removeAll()
        screen.frame(size, scale: 1, time: 2.0)
        XCTAssertEqual(drawn.last, CGRect(x: 20, y: 20, width: 60, height: 20))
    }
}
