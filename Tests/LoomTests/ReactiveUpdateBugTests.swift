import Foundation
import LoomCompiler
import LoomCore
import XCTest

final class ReactiveUpdateBugTests: XCTestCase {
    private func element(withID id: String, in root: Element) -> Element? {
        if root.style.id == id { return root }
        var found: Element?
        root.forEachDescendant { if found == nil, $0.style.id == id { found = $0 } }
        return found
    }

    func testOuterLetUpdatesAfterLoopWithInnerLet() throws {
        let source = """
        state tasks = [["id": 1, "title": "Milk", "done": false], ["id": 2, "title": "Bread", "done": false]]
        VStack {
            let open = filter(tasks, t => !t.done)
            for task in open key task.id {
                let total = count(tasks)
                Text("\\(task.title) of \\(total)").id("row-\\(task.id)")
            }
            Text("\\(count(open)) open").id("summary")
        }
        """
        let doc = try LoomCompiler.compile(source)
        let runtime = LoomRuntime(document: doc)
        _ = runtime.flush()
        XCTAssertEqual(element(withID: "summary", in: runtime.root)?.style.rawText, "2 open")

        runtime.set("tasks", .list([
            .record(["id": .int(1), "title": .string("Milk"), "done": .bool(false)]),
            .record(["id": .int(2), "title": .string("Bread"), "done": .bool(false)]),
            .record(["id": .int(3), "title": .string("Eggs"), "done": .bool(false)]),
        ]))
        _ = runtime.flush()
        XCTAssertEqual(element(withID: "row-1", in: runtime.root)?.style.rawText, "Milk of 3")
        XCTAssertEqual(element(withID: "summary", in: runtime.root)?.style.rawText, "3 open")
    }

    func testMultipleSelectorsOnSameSlotStayRegisteredAfterRowUpdate() throws {
        let source = """
        state selected = 0
        state rows = [["id": 1, "parent": 10, "title": "Reply"]]
        VStack {
            for row in rows key row.id {
                Toggle(value: selected == row.id).disabled(selected == row.parent).id("toggle")
            }
        }
        """
        let doc = try LoomCompiler.compile(source)
        let runtime = LoomRuntime(document: doc)
        _ = runtime.flush()
        XCTAssertEqual(element(withID: "toggle", in: runtime.root)?.style.value, 0)

        runtime.set("rows", .list([
            .record(["id": .int(1), "parent": .int(11), "title": .string("Reply")]),
        ]))
        _ = runtime.flush()
        runtime.set("selected", .int(1))
        _ = runtime.flush()
        XCTAssertEqual(element(withID: "toggle", in: runtime.root)?.style.value, 1)
        XCTAssertFalse(element(withID: "toggle", in: runtime.root)?.style.disabled ?? true)

        runtime.set("selected", .int(11))
        _ = runtime.flush()
        XCTAssertEqual(element(withID: "toggle", in: runtime.root)?.style.value, 0)
        XCTAssertTrue(element(withID: "toggle", in: runtime.root)?.style.disabled ?? false)
    }

    func testOnChangeSelectorSkipsRemovedUnchangedAndNewlyCreatedViews() throws {
        final class Recorder: LoomRuntimeDelegate {
            var events: [(String, [Value])] = []
            func loomRuntime(_ runtime: LoomRuntime, emitted name: String, args: [Value]) {
                events.append((name, args))
            }
            func loomRuntimeNeedsFlush(_ runtime: LoomRuntime) {}
            func loomRuntimeWillScheduleActions(_ runtime: LoomRuntime) {}
        }
        let source = """
        state selected = 1
        state members = [["id": 1, "user": 1], ["id": 2, "user": 2]]
        VStack {
            for m in members key m.id {
                HStack { Text("\\(m.user)") }.onChange(of: selected == m.user) { emit("changed", m.id, newValue) }
            }
        }
        """
        let doc = try LoomCompiler.compile(source)
        let runtime = LoomRuntime(document: doc)
        let recorder = Recorder()
        runtime.delegate = recorder
        _ = runtime.flush()

        runtime.set("selected", .int(2))
        runtime.set("members", .list([
            .record(["id": .int(2), "user": .int(2)]),
        ]))
        _ = runtime.flush()
        XCTAssertEqual(recorder.events.count, 1, "removed member must not fire onChange: \(recorder.events)")
        XCTAssertEqual(recorder.events.first?.1, [.int(2), .bool(true)])

        recorder.events.removeAll()
        runtime.set("selected", .int(5))
        runtime.set("members", .list([
            .record(["id": .int(2), "user": .int(5)]),
        ]))
        _ = runtime.flush()
        XCTAssertTrue(recorder.events.isEmpty, "comparison true before and after must not fire: \(recorder.events)")

        let conditionalSource = """
        state selected = 0
        state members = [["id": 1, "user": 10]]
        VStack {
            for m in members key m.id {
                if selected == m.id {
                    Text("\\(m.user)").onChange(of: m.user) { emit("created", m.id, newValue) }
                }
            }
        }
        """
        let conditionalDoc = try LoomCompiler.compile(conditionalSource)
        let conditionalRuntime = LoomRuntime(document: conditionalDoc)
        let conditionalRecorder = Recorder()
        conditionalRuntime.delegate = conditionalRecorder
        _ = conditionalRuntime.flush()

        conditionalRuntime.set("selected", .int(1))
        conditionalRuntime.set("members", .list([
            .record(["id": .int(1), "user": .int(20)]),
        ]))
        _ = conditionalRuntime.flush()
        XCTAssertTrue(conditionalRecorder.events.isEmpty, "newly created view must not fire onChange: \(conditionalRecorder.events)")
    }
}
