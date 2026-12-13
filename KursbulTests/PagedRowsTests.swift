import KursbulKit
import SwiftUI
import UIKit
import XCTest
@testable import Kursbul

/// `PagedRows` inside a real `List`: the list must load once and show its rows (it once re-fetched forever).
@MainActor
final class PagedRowsTests: XCTestCase {
    private struct Row: Decodable, Sendable, Identifiable { let id: Int }

    private actor Calls {
        var count = 0
        func bump() { count += 1 }
    }

    func testListLoadsOnceAndShowsRows() async throws {
        let calls = Calls()
        let shown = ShownRows()
        let view = List {
            Section {
                PagedRows(fetch: { _ in
                    await calls.bump()
                    try await Task.sleep(for: .milliseconds(50))
                    return try JSONCoding.makeDecoder().decode(
                        PagedResponse<Row>.self,
                        from: Data(#"{"items":[{"id":1},{"id":2},{"id":3}],"page":0,"size":20,"totalElements":3,"totalPages":1}"#.utf8))
                }) { (row: Row) in
                    Text("row \(row.id)").onAppear { shown.ids.insert(row.id) }
                }
            }
        }

        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()

        try await Task.sleep(for: .seconds(2))
        let count = await calls.count
        XCTAssertEqual(count, 1, "fetched more than once")
        XCTAssertEqual(shown.ids, [1, 2, 3])
        window.isHidden = true
    }
}

@MainActor
private final class ShownRows {
    var ids: Set<Int> = []
}
