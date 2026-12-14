import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 윈도우·리눅스판: AI 가 쓴 chrome_* 도구를 Aide 창(Electron, desktop/chromehub.js)의 허브로 넘긴다.
/// 허브는 127.0.0.1 에만 열리고, 맥과 같은 토큰 파일(chrome-token)로 확인한다. 확장은 같은 허브에 WebSocket 으로 붙는다.
public enum BrowserHub {
    public static func request(port: UInt16, token: String, tool: String, args: [String: Any]) -> URLRequest? {
        guard let url = URL(string: "http://127.0.0.1:\(port)/call"),
              let body = try? JSONSerialization.data(withJSONObject: ["tool": tool, "args": args]) else { return nil }
        var r = URLRequest(url: url, timeoutInterval: 120)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue(token, forHTTPHeaderField: "X-Aide-Token")
        r.httpBody = body
        return r
    }

    static func offline() -> ChromeMCP.CallResult {
        .init(text: AppLanguage.current == .ko
              ? "브라우저 확장이 연결돼 있지 않아요 (Aide 가 꺼져 있거나 확장이 없음). 사용자에게 Aide › 시작하기 › 브라우저 확장을 안내하거나, aide-win 으로 화면을 다뤄라."
              : "The browser extension isn't connected (Aide is closed or the extension isn't installed). Point the user to Aide › Get started › Browser extension, or use aide-win instead.",
              isError: true)
    }

    public static func parse(_ data: Data?, status: Int) -> ChromeMCP.CallResult {
        guard status == 200, let data, let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return offline() }
        return .init(text: o["text"] as? String ?? "", isError: !(o["ok"] as? Bool ?? false))
    }

    /// 허브 주소·토큰 파일. 시험 때만 AIDE_CHROME_PORT / AIDE_CHROME_TOKEN_FILE 로 바꿈 (맥에서 진짜 Aide 의 47821 과 안 겹치게)
    public static func endpoint(env: [String: String] = ProcessInfo.processInfo.environment) -> (port: UInt16, tokenFile: URL) {
        (env["AIDE_CHROME_PORT"].flatMap(UInt16.init) ?? ChromeBridgeConfig.port(dev: false),
         env["AIDE_CHROME_TOKEN_FILE"].map { URL(fileURLWithPath: $0) } ?? ChromeBridgeConfig.tokenURL(dev: false))
    }

    /// 실제로 보내기 (MCP 서버는 한 번에 하나씩 처리하므로 기다려도 됨 — 메인 런루프를 돌리지 않는 세마포어)
    public static func call(_ tool: String, _ args: [String: Any]) -> ChromeMCP.CallResult {
        let e = endpoint()
        guard let token = try? String(contentsOf: e.tokenFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty,
              let req = request(port: e.port, token: token, tool: tool, args: args) else { return offline() }
        let done = DispatchSemaphore(value: 0)
        var out = offline()
        URLSession.shared.dataTask(with: req) { data, resp, _ in
            out = parse(data, status: (resp as? HTTPURLResponse)?.statusCode ?? 0)
            done.signal()
        }.resume()
        done.wait()
        return out
    }
}
