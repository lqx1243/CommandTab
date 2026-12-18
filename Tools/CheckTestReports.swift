import Foundation

func fail(_ message: String) -> Never {
    fputs("Test report check failed: \(message)\n", stderr)
    exit(1)
}

func check(_ path: String, expected: [String]) throws {
    let report = try XMLDocument(contentsOf: URL(fileURLWithPath: path), options: .nodeLoadExternalEntitiesNever)
    let cases = try report.nodes(forXPath: "/testsuites/testsuite/testcase")
    let names = cases.compactMap { node -> String? in
        guard let test = node as? XMLElement,
              let suite = test.attribute(forName: "classname")?.stringValue,
              let name = test.attribute(forName: "name")?.stringValue else { return nil }
        return "\(suite).\(name)"
    }
    guard cases.count == names.count, names.sorted() == expected.sorted() else {
        let missing = Set(expected).subtracting(names).sorted()
        let unexpected = Set(names).subtracting(expected).sorted()
        fail("\(path) expected \(expected.count) tests, found \(cases.count). Missing \(missing), unexpected \(unexpected).")
    }

    // A skipped case still appears in the test list. Check both the case
    // markers and the summary, even if only one of them reports a skip.
    let skipped = try report.nodes(forXPath: "//testcase[skipped]/@name").compactMap(\.stringValue)
    if !skipped.isEmpty {
        fail("\(path) skipped tests: \(skipped.joined(separator: ", ")). Run make test in a graphical session.")
    }
    let counts = try report.nodes(forXPath: "//@skipped | //@failures | //@errors")
    if let invalid = counts.first(where: { $0.stringValue != "0" }) {
        fail("\(path) expected zero \(invalid.name ?? "issues"), found \(invalid.stringValue ?? "an invalid count").")
    }
    guard !cases.isEmpty, try report.nodes(forXPath: "//skipped | //failure | //error").isEmpty else {
        fail("\(path) has skipped, failed or missing tests.")
    }
}

do {
    let args = CommandLine.arguments
    guard args.count == 5 else { fail("Expected a test list, main report, focus report and focus test name.") }
    let tests = try String(contentsOfFile: args[1], encoding: .utf8)
        .split(whereSeparator: \.isNewline).map(String.init)
    let focus = tests.filter { $0.hasSuffix(".\(args[4])()") }
    guard focus.count == 1 else { fail("Expected exactly one \(args[4]) test in the compiled suite.") }
    try check(args[2], expected: tests.filter { $0 != focus[0] })
    try check(args[3], expected: focus)
} catch {
    fail(error.localizedDescription)
}
