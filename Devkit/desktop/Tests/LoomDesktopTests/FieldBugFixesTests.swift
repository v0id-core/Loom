@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class FieldBugFixesTests: XCTestCase {
    private let size = CGSize(width: 300, height: 120)

    private func open(_ source: String) throws -> Screen {
        let screen = try Screen(document: try LoomCompiler.compile(source), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func focusField(_ screen: Screen, _ element: Element) {
        screen.down(CGPoint(x: element.frame.midX, y: element.frame.midY), button: 0, clicks: 1, modifiers: 0)
        screen.up(CGPoint(x: element.frame.midX, y: element.frame.midY), button: 0, clicks: 1, modifiers: 0)
    }

    func testMarkedTextIsNotReplacedByFrameSync() throws {
        let screen = try open("""
        state name = ""
        VStack {
            TextField("Name", text: $name).id("name")
                .onChange { name = replace(newValue, " ", "") }
        }
        """)
        let fieldEl = try XCTUnwrap(screen.runtime.root.children.first)
        focusField(screen, fieldEl)
        let field = try XCTUnwrap(screen.painter.field)
        let session = field.editor.sessionID
        XCTAssertTrue(screen.imeSetComposingText("ni h", cursor: 1, session: session))
        screen.frame(size, scale: 1, time: 0.016)
        XCTAssertEqual(field.edit.text, "ni h")
        XCTAssertNotNil(field.edit.marked)
        XCTAssertTrue(screen.imeCommitText("你好", cursor: 1, session: session))
        XCTAssertEqual(field.edit.text, "你好")
        XCTAssertNil(field.edit.marked)
    }

    func testSendClearsFieldBeforeNextKey() throws {
        let screen = try open("""
        state draft = ""
        VStack {
            TextField("Message", text: $draft).id("message")
                .onTap { emit("send", draft); draft = "" }
        }
        """)
        var sent: [String] = []
        screen.emitted = { name, args in
            if name == "send", let text = args.first?.asString { sent.append(text) }
            return true
        }
        let fieldEl = try XCTUnwrap(screen.runtime.root.children.first)
        focusField(screen, fieldEl)
        screen.type("hi")
        screen.key("enter", modifiers: 0)
        screen.type("a")
        screen.key("enter", modifiers: 0)
        XCTAssertEqual(sent, ["hi", "a"])
    }

    func testTokenFieldAndImeBackspaceTriggerOnRemove() throws {
        let screen = try open("""
        state chips = ["Ann", "Bob"]
        state query = ""
        VStack {
            TokenField("Add", text: $query, tokens: [])
                .onRemove { chips = slice(chips, 0, count(chips) - 1) }
        }
        """)
        let fieldEl = try XCTUnwrap(screen.runtime.root.children.first)
        focusField(screen, fieldEl)
        screen.key("backspace", modifiers: 0)
        XCTAssertEqual(screen.runtime.value(of: "chips"), .list([.string("Ann")]))

        let field = try XCTUnwrap(screen.painter.field)
        XCTAssertTrue(screen.imePerformAction(101, session: field.editor.sessionID))
        XCTAssertEqual(screen.runtime.value(of: "chips"), .list([]))
    }

    func testTokenFieldBackspaceWithFollowingTextStillTriggersOnRemoveAtStart() throws {
        let screen = try open("""
        state chips = ["Ann", "Bob"]
        state query = "hi"
        VStack {
            TokenField("Add", text: $query, tokens: [])
                .onRemove { chips = slice(chips, 0, count(chips) - 1) }
        }
        """)
        let fieldEl = try XCTUnwrap(screen.runtime.root.children.first)
        focusField(screen, fieldEl)
        let field = try XCTUnwrap(screen.painter.field)
        field.edit.place(0)
        screen.key("backspace", modifiers: 0)
        XCTAssertEqual(screen.runtime.value(of: "chips"), .list([.string("Ann")]))
    }

    func testRightClickOnSelectionEndAndDoubleClickDrag() throws {
        let screen = try open("""
        state note = "one two three"
        VStack { TextField("Note", text: $note).fillWidth() }
        """)
        let fieldEl = try XCTUnwrap(screen.runtime.root.children.first)
        focusField(screen, fieldEl)
        let field = try XCTUnwrap(screen.painter.field)
        let layout = FieldLayout(fieldEl, screen.type, field: field, texts: screen.painter.texts)
        let midY = fieldEl.frame.midY
        let word1 = field.edit.word(at: 0)
        let word2 = field.edit.word(at: word1.upperBound + 1)
        let endCaretX = layout.caret(word1.upperBound).minX
        let oneCharBack = field.edit.before(word1.upperBound)
        let startCaretX = layout.caret(oneCharBack).minX
        try XCTSkipIf(endCaretX <= startCaretX, "text shaping unavailable")
        let rightHalfX = startCaretX + (endCaretX - startCaretX) * 0.75

        screen.down(CGPoint(x: rightHalfX, y: midY), button: 0, clicks: 2, modifiers: 0)
        XCTAssertEqual(field.edit.selection, word1)

        screen.up(CGPoint(x: rightHalfX, y: midY), button: 0, clicks: 2, modifiers: 0)
        screen.down(CGPoint(x: rightHalfX, y: midY), button: 1, clicks: 1, modifiers: 0)
        XCTAssertEqual(field.edit.selection, word1)

        screen.down(CGPoint(x: rightHalfX, y: midY), button: 0, clicks: 2, modifiers: 0)
        let word2X = layout.caret(word2.lowerBound + 1).minX
        screen.move(CGPoint(x: word2X, y: midY), held: true, modifiers: 0)
        XCTAssertEqual(field.edit.selection, word1.lowerBound..<word2.upperBound)
    }
}
