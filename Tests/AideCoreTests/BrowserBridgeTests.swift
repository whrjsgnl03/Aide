import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스판 브라우저 확장: aide-core --tools-mcp 가 chrome_* 도구도 내놓고, 일은 Aide 창(허브)에 넘긴다
@Suite struct BrowserBridgeTests {
    func json(_ s: String?) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data((s ?? "").utf8))) as? [String: Any] ?? [:] }

    @Test func listsChromeToolsWithAideTools() {
        let out = json(AideToolsMCP.handle(line: #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#, chrome: { _, _ in .init(text: "", isError: false) }))
        let names = ((out["result"] as? [String: Any])?["tools"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        #expect(names.contains("chrome_read") && names.contains("chrome_batch") && names.contains("aide_routine"))
    }

    @Test func chromeCallsGoToTheHub() {
        var got: (String, [String: Any])?
        let out = json(AideToolsMCP.handle(line: #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"chrome_click","arguments":{"ref":7}}}"#,
                                           chrome: { n, a in got = (n, a); return .init(text: "눌렀어요", isError: false) }))
        #expect(got?.0 == "chrome_click")
        #expect(got?.1["ref"] as? Int == 7)
        let content = ((out["result"] as? [String: Any])?["content"] as? [[String: Any]])?.first
        #expect(content?["text"] as? String == "눌렀어요")
    }

    @Test func hubRequestCarriesTokenAndBody() throws {
        let req = try #require(BrowserHub.request(port: 47821, token: "t0k", tool: "chrome_read", args: ["find": "검색"]))
        #expect(req.url?.absoluteString == "http://127.0.0.1:47821/call")
        #expect(req.httpMethod == "POST")
        #expect(req.value(forHTTPHeaderField: "X-Aide-Token") == "t0k")
        let body = json(String(decoding: req.httpBody ?? Data(), as: UTF8.self))
        #expect(body["tool"] as? String == "chrome_read")
        #expect((body["args"] as? [String: Any])?["find"] as? String == "검색")
    }

    @Test func hubReplyIsParsed() {
        #expect(BrowserHub.parse(Data(#"{"ok":true,"text":"탭 3개"}"#.utf8), status: 200).text == "탭 3개")
        #expect(BrowserHub.parse(Data(#"{"ok":false,"text":"없는 번호"}"#.utf8), status: 200).isError)
        let off = BrowserHub.parse(nil, status: 0)
        #expect(off.isError && off.text.contains("확장"))
    }
}

@Suite struct BrowserHubEndpointTests {
    @Test func defaultsToTheAidePortAndTokenFile() {
        let e = BrowserHub.endpoint(env: [:])
        #expect(e.port == 47821)
        #expect(e.tokenFile == ChromeBridgeConfig.tokenURL(dev: false))
    }
    @Test func testsCanPointElsewhere() {
        let e = BrowserHub.endpoint(env: ["AIDE_CHROME_PORT": "47900", "AIDE_CHROME_TOKEN_FILE": "/tmp/x/token"])
        #expect(e.port == 47900)
        #expect(e.tokenFile.path == "/tmp/x/token")
    }
}
