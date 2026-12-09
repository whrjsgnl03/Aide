import Foundation
import Testing
@testable import AideCore

@Suite struct AXTreeTests {
    @Test func collapsesMeaninglessWrapperGroups() {
        let btn = AXRawNode(role: "AXButton", title: "저장", actions: ["AXPress"], opaqueIndex: 3)
        let inner = AXRawNode(role: "AXGroup", children: [btn], opaqueIndex: 2)
        let outer = AXRawNode(role: "AXGroup", children: [inner], opaqueIndex: 1)
        let root = AXRawNode(role: "AXWindow", title: "문서", children: [outer], opaqueIndex: 0)

        let out = AXTreeFormatter.format(root: root, snapshotId: "s1", appName: "메모", windowTitle: "문서",
                                         pid: 42, windowId: 100, options: AXReadOptions())
        #expect(out.entries.count == 1)
        #expect(out.entries[0].ref == "e1")
        #expect(out.entries[0].opaqueIndex == 3)
        #expect(out.text.contains("e1 btn \"저장\""))
        // Meaningless wrappers collapsed: no deep indentation spaces before e1
        let line = out.text.split(separator: "\n").first { $0.contains("e1 btn") }
        #expect(line?.hasPrefix("e1 ") == true)
    }

    @Test func interactiveScopeSkipsVerboseStaticTextAndFullIncludesIt() {
        let para = AXRawNode(role: "AXStaticText", value: String(repeating: "긴 본문 ", count: 20), opaqueIndex: 1)
        let btn = AXRawNode(role: "AXButton", title: "확인", actions: ["AXPress"], opaqueIndex: 2)
        let field = AXRawNode(role: "AXTextField", title: "검색", value: "회의록", focused: true, actions: ["AXConfirm"], opaqueIndex: 3)
        let root = AXRawNode(role: "AXWindow", title: "앱", children: [para, btn, field], opaqueIndex: 0)

        let inter = AXTreeFormatter.format(root: root, snapshotId: "s1", appName: "앱", windowTitle: "앱",
                                           pid: 10, windowId: 20, options: AXReadOptions(scope: .interactive))
        #expect(inter.interactiveCount == 2)
        #expect(inter.text.contains("e1 btn \"확인\""))
        #expect(inter.text.contains("e2 tf \"검색\" val=\"회의록\" *focused"))
        #expect(!inter.text.contains("긴 본문"))

        let full = AXTreeFormatter.format(root: root, snapshotId: "s2", appName: "앱", windowTitle: "앱",
                                          pid: 10, windowId: 20, options: AXReadOptions(scope: .full))
        #expect(full.text.contains("긴 본문"))
    }

    @Test func boundsOmittedByDefaultAndIncludedWhenRequested() {
        let frame = AXFrame(x: 410, y: 82, width: 64, height: 28)
        let btn = AXRawNode(role: "AXButton", title: "저장", actions: ["AXPress"], frame: frame, opaqueIndex: 1)
        let root = AXRawNode(role: "AXWindow", title: "창", children: [btn], opaqueIndex: 0)

        let compact = AXTreeFormatter.format(root: root, snapshotId: "s1", appName: "앱", windowTitle: "창",
                                             pid: 1, windowId: 2, options: AXReadOptions(includeBounds: false))
        #expect(!compact.text.contains("410,82"))
        #expect(compact.entries[0].frame == frame)

        let withBounds = AXTreeFormatter.format(root: root, snapshotId: "s1", appName: "앱", windowTitle: "창",
                                                pid: 1, windowId: 2, options: AXReadOptions(includeBounds: true))
        #expect(withBounds.text.contains("(410,82 64x28)"))
    }

    @Test func findFiltersCaseInsensitivelyByLabelValueOrRole() {
        let b1 = AXRawNode(role: "AXButton", title: "Save Draft", actions: ["AXPress"], opaqueIndex: 1)
        let b2 = AXRawNode(role: "AXButton", title: "Cancel", actions: ["AXPress"], opaqueIndex: 2)
        let tf = AXRawNode(role: "AXTextField", title: "Title", value: "저장 테스트", opaqueIndex: 3)
        let root = AXRawNode(role: "AXWindow", title: "Doc", children: [b1, b2, tf], opaqueIndex: 0)

        let out1 = AXTreeFormatter.format(root: root, snapshotId: "s1", appName: "App", windowTitle: "Doc",
                                          pid: 1, windowId: 2, options: AXReadOptions(find: "save"))
        #expect(out1.entries.count == 1)
        #expect(out1.text.contains("Save Draft"))
        #expect(!out1.text.contains("Cancel"))

        let out2 = AXTreeFormatter.format(root: root, snapshotId: "s1", appName: "App", windowTitle: "Doc",
                                          pid: 1, windowId: 2, options: AXReadOptions(find: "저장"))
        #expect(out2.entries.count == 1)
        #expect(out2.text.contains("저장 테스트"))
    }

    @Test func hugeTreeTruncatesCleanly() {
        let buttons = (1...400).map { i in
            AXRawNode(role: "AXButton", title: "항목 \(i) 긴 이름 버튼", actions: ["AXPress"], opaqueIndex: i)
        }
        let root = AXRawNode(role: "AXWindow", title: "큰 창", children: buttons, opaqueIndex: 0)

        let out = AXTreeFormatter.format(root: root, snapshotId: "s1", appName: "Big", windowTitle: "큰 창",
                                         pid: 1, windowId: 2, options: AXReadOptions(maxElements: 150, maxChars: 2500))
        #expect(out.truncated)
        #expect(out.entries.count <= 150)
        #expect(out.text.count <= 2650)
        #expect(out.text.contains("truncated"))
    }

    @Test func emptyTreeIncludesScreenshotHint() {
        let empty = AXRawNode(role: "AXGroup", opaqueIndex: 1)
        let root = AXRawNode(role: "AXWindow", title: "Canvas", children: [empty], opaqueIndex: 0)

        let out = AXTreeFormatter.format(root: root, snapshotId: "s1", appName: "Hancom", windowTitle: "Canvas",
                                         pid: 9, windowId: 99, options: AXReadOptions())
        #expect(out.entries.isEmpty)
        #expect(out.text.contains("mac_screenshot"))
    }

    @Test func rawTruncatedReportsTruncationNotEmptyCanvas() {
        let empty = AXRawNode(role: "AXGroup", opaqueIndex: 1)
        let root = AXRawNode(role: "AXWindow", title: "HugeApp", children: [empty], opaqueIndex: 0)

        let out = AXTreeFormatter.format(root: root, snapshotId: "s1", appName: "Big", windowTitle: "HugeApp",
                                         pid: 9, windowId: 99, options: AXReadOptions(), rawTruncated: true)
        #expect(out.truncated)
        #expect(out.text.contains("truncated"))
        #expect(!out.text.contains("accessibility tree is empty"))
    }
}
