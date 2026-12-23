import Foundation
import LoomCompiler
import LoomCore
import XCTest

final class LetActionFuncTests: XCTestCase {
    func testFuncWithLetAndSingleActionCompilesAndRuns() throws {
        let cases: [(String, String)] = [
            ("append", """
                state items = []
                func add(title) {
                    let item = ["title": trim(title)]
                    items.append(item)
                }
                VStack { Button("Add") { add("  Milk  ") }; Text("\\(count(items))") }
                """),
            ("remove", """
                state items = ["a", "b"]
                func drop(at) {
                    let idx = at
                    items.remove(at: idx)
                }
                VStack { Button("Drop") { drop(0) }; Text("\\(count(items))") }
                """),
            ("emit", """
                func save(title) {
                    let item = trim(title)
                    emit("saved", item)
                }
                VStack { Button("Save") { save("Hi") } }
                """),
            ("actionFuncCall", """
                state items = []
                func save(item) { items.append(item) }
                func add(title) {
                    let item = trim(title)
                    save(item)
                }
                VStack { Button("Add") { add("Tea") } }
                """),
            ("toggle", """
                state open = false
                func flip() {
                    let dummy = 1
                    open.toggle()
                }
                VStack { Button("Flip") { flip() } }
                """),
            ("cancel", """
                state job = 0
                func stop() {
                    let dummy = 1
                    job.cancel()
                }
                VStack { Button("Stop") { stop() } }
                """),
            ("pureLetThenHelper", """
                func inner(x) = x * 2
                func outer(x) {
                    let y = x + 1
                    inner(y)
                }
                VStack { Text("\\(outer(3))") }
                """),
            ("pureLetThenExpr", """
                func compute(x) {
                    let y = x + 1
                    y * 2
                }
                VStack { Text("\\(compute(3))") }
                """),
            ("pureLetThenBuiltin", """
                func clean(s) {
                    let t = s
                    trim(t)
                }
                VStack { Text(clean("  ok  ")) }
                """),
            ("chainedPureLetFuncs", """
                func inner(x) {
                    let z = x * 2
                    trim("\\(z)")
                }
                func outer(x) {
                    let y = x + 1
                    inner(y)
                }
                VStack { Text(outer(4)) }
                """),
            ("pureReturnActionCallRejected", """
                state items = []
                func add(title) {
                    let item = trim(title)
                    return items.append(item)
                }
                VStack { Button("Add") { add("Milk") } }
                """),
        ]
        for (name, source) in cases {
            if name == "pureReturnActionCallRejected" {
                XCTAssertThrowsError(try LoomCompiler.compile(source), name)
            } else {
                XCTAssertNoThrow(try LoomCompiler.compile(source), name)
            }
        }
    }

    func testFuncWithLetAndAppendUpdatesStateAtRuntime() throws {
        let source = """
        state items = []
        func add(title) {
            let item = ["title": trim(title)]
            items.append(item)
        }
        on trigger() { add("  Milk  ") }
        VStack { Text("\\(count(items))") }
        """
        let doc = try LoomCompiler.compile(source)
        let runtime = LoomRuntime(document: doc)
        XCTAssertEqual(runtime.value(of: "items"), .list([]))
        XCTAssertTrue(runtime.handle("trigger"))
        XCTAssertEqual(runtime.value(of: "items"), .list([.record(["title": .string("Milk")])]))
    }

    func testPureLetThenHostActionStaysAction() throws {
        let source = """
        import scroll
        func jump(row) {
            let target = row
            scroll.to(target)
        }
        VStack { Button("Jump") { jump(3) } }
        """
        XCTAssertNoThrow(try LoomCompiler.compile(source))
    }
}
