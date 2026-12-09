import Foundation
import Testing
@testable import AideCore

@Suite struct MacMCPTests {
    @Test func initializeAndToolsList() throws {
        let initReq = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#
        let initReply = try #require(MacMCP.handle(line: initReq) { _, _ in .init(text: "", isError: false) })
        let initObj = try #require(try JSONSerialization.jsonObject(with: Data(initReply.utf8)) as? [String: Any])
        let initRes = try #require(initObj["result"] as? [String: Any])
        let info = try #require(initRes["serverInfo"] as? [String: Any])
        #expect(info["name"] as? String == "aide-mac")

        let listReq = #"{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}"#
        let listReply = try #require(MacMCP.handle(line: listReq) { _, _ in .init(text: "", isError: false) })
        let listObj = try #require(try JSONSerialization.jsonObject(with: Data(listReply.utf8)) as? [String: Any])
        let listRes = try #require(listObj["result"] as? [String: Any])
        let tools = try #require(listRes["tools"] as? [[String: Any]])
        #expect(tools.count == 14)
        let names = Set(tools.compactMap { $0["name"] as? String })
        #expect(names.contains("mac_read"))
        #expect(names.contains("mac_press"))
        #expect(names.contains("mac_batch"))
        #expect(names.contains("mac_screenshot"))
    }

    @Test func toolsCallSupportsTextAndImageBlocks() throws {
        let callReq = #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mac_screenshot","arguments":{"screen":true}}}"#
        let reply = try #require(MacMCP.handle(line: callReq) { name, _ in
            #expect(name == "mac_screenshot")
            return MacCallResult(text: "saved: /tmp/shot.jpg", isError: false,
                                 imageBase64: "AAAA", imageMimeType: "image/jpeg")
        })
        let obj = try #require(try JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any])
        let res = try #require(obj["result"] as? [String: Any])
        let content = try #require(res["content"] as? [[String: Any]])
        #expect(content.count == 2)
        #expect(content[0]["type"] as? String == "image")
        #expect(content[0]["data"] as? String == "AAAA")
        #expect(content[0]["mimeType"] as? String == "image/jpeg")
        #expect(content[1]["type"] as? String == "text")
        #expect(content[1]["text"] as? String == "saved: /tmp/shot.jpg")
    }

    @Test func unknownToolReturnsIsError() throws {
        let callReq = #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"mac_bogus","arguments":{}}}"#
        let reply = try #require(MacMCP.handle(line: callReq) { _, _ in Issue.record("should not dispatch unknown tool"); return .init(text: "", isError: false) })
        let obj = try #require(try JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any])
        let res = try #require(obj["result"] as? [String: Any])
        #expect(res["isError"] as? Bool == true)
    }

    @Test func batchExecutesSequentiallyAndStopsOnFailure() {
        var executed: [String] = []
        let steps: [[String: Any]] = [
            ["tool": "mac_set_value", "args": ["snapshot_id": "s1", "ref": "e1", "text": "hello"]],
            ["tool": "mac_press", "args": ["snapshot_id": "s1", "ref": "e2"]],
            ["tool": "mac_menu", "args": ["pid": 1, "path": ["File", "Save"]]],
            ["tool": "mac_clipboard", "args": ["action": "read"]],
        ]
        let r = MacMCP.executeBatch(steps: steps, delayMs: 0, sleep: { _ in }) { tool, _ in
            executed.append(tool)
            if tool == "mac_press" { return MacCallResult(text: "press failed frame=[10,20,30,40]", isError: true) }
            return MacCallResult(text: "ok:\(tool)", isError: false)
        }
        #expect(executed == ["mac_set_value", "mac_press"])
        #expect(r.isError)
        #expect(r.text.contains("step 1"))
        #expect(r.text.contains("step 2"))
        #expect(r.text.contains("press failed"))
    }

    @Test func batchRejectsNestedBatch() {
        let steps: [[String: Any]] = [
            ["tool": "mac_batch", "args": ["steps": []]]
        ]
        let r = MacMCP.executeBatch(steps: steps, delayMs: 0, sleep: { _ in }) { _, _ in
            Issue.record("nested batch should not execute")
            return MacCallResult(text: "", isError: false)
        }
        #expect(r.isError)
        #expect(r.text.lowercased().contains("nested"))
    }

    @Test func snapshotIndexLookupEvictionAndTTL() {
        var clock: TimeInterval = 100
        let index = MacSnapshotIndex<String>(maxSnapshots: 2, ttl: 60, now: { clock })
        let s1 = index.store(entries: ["e1": "el-1"], pid: 10, windowId: 1)
        let s2 = index.store(entries: ["e1": "el-2"], pid: 10, windowId: 2)
        #expect(index.lookup(snapshotId: s1, ref: "e1")?.entry == "el-1")
        #expect(index.latestSnapshotId(pid: 10, windowId: 2) == s2)

        // Evicts s1 when maxSnapshots = 2 is exceeded
        let s3 = index.store(entries: ["e1": "el-3"], pid: 10, windowId: 3)
        #expect(index.lookup(snapshotId: s1, ref: "e1") == nil)
        #expect(index.lookup(snapshotId: s3, ref: "e1")?.entry == "el-3")

        // Expires after TTL
        clock += 61
        #expect(index.lookup(snapshotId: s3, ref: "e1") == nil)
    }

    @Test func agyMergerCreatesNewConfigAndPreservesExisting() throws {
        let fresh = try AgyMCPConfigMerger.merge(existingJSON: nil, aideExecutable: "/Applications/Aide.app/Contents/MacOS/Aide")
        let freshObj = try #require(try JSONSerialization.jsonObject(with: fresh) as? [String: Any])
        let freshServers = try #require(freshObj["mcpServers"] as? [String: Any])
        #expect((freshServers["aide-chrome"] as? [String: Any])?["args"] as? [String] == ["--chrome-mcp"])
        #expect((freshServers["aide-mac"] as? [String: Any])?["args"] as? [String] == ["--mac-mcp"])

        let existing = Data(#"{"mcpServers":{"cua-computer-use":{"command":"/usr/local/bin/cua-driver","args":["mcp"]},"other":{"command":"/bin/echo"}},"keepTop":true}"#.utf8)
        let merged = try AgyMCPConfigMerger.merge(existingJSON: existing, aideExecutable: "/Applications/Aide.app/Contents/MacOS/Aide")
        let mergedObj = try #require(try JSONSerialization.jsonObject(with: merged) as? [String: Any])
        #expect(mergedObj["keepTop"] as? Bool == true)
        let mergedServers = try #require(mergedObj["mcpServers"] as? [String: Any])
        // Pre-existing cua-computer-use and unrelated servers remain untouched
        #expect((mergedServers["cua-computer-use"] as? [String: Any])?["command"] as? String == "/usr/local/bin/cua-driver")
        #expect((mergedServers["other"] as? [String: Any])?["command"] as? String == "/bin/echo")
        #expect((mergedServers["aide-chrome"] as? [String: Any])?["command"] as? String == "/Applications/Aide.app/Contents/MacOS/Aide")
        #expect((mergedServers["aide-mac"] as? [String: Any])?["command"] as? String == "/Applications/Aide.app/Contents/MacOS/Aide")
    }
}
