using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Text;
using System.Threading;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Forms;

namespace AideWin
{
    class ToolResult
    {
        public string Text;
        public string ImagePng;
        public bool IsError;
        public static ToolResult Ok(string t) => new ToolResult { Text = t };
        public static ToolResult Fail(string t) => new ToolResult { Text = t, IsError = true };
    }

    /// MCP(표준입출력 JSON-RPC) 서버 — 도구 이름은 win_*
    class McpServer
    {
        static Dictionary<string, object> P(string type, string desc = null)
        {
            var d = new Dictionary<string, object> { ["type"] = type };
            if (desc != null) d["description"] = desc;
            return d;
        }
        static Dictionary<string, object> Obj(Dictionary<string, object> props, params string[] required) =>
            new Dictionary<string, object> { ["type"] = "object", ["properties"] = props, ["required"] = required };
        static Dictionary<string, object> Tool(string name, string desc, Dictionary<string, object> schema) =>
            new Dictionary<string, object> { ["name"] = name, ["description"] = desc, ["inputSchema"] = schema };
        static Dictionary<string, object> Arr(string itemType, string desc = null)
        {
            var d = P("array", desc); d["items"] = P(itemType); return d;
        }
        static Dictionary<string, object> Choice(string desc, params string[] values)
        {
            var d = P("string", desc); d["enum"] = values; return d;
        }

        static Dictionary<string, object> Target() => new Dictionary<string, object> {
            ["hwnd"] = P("integer", "창 hwnd (win_windows / 질문 머리 참고)"),
            ["pid"] = P("integer", "앱 pid (선택)"),
            ["app"] = P("string", "pid 대신 앱(프로세스) 이름이나 창 제목 일부 (선택)"),
        };
        static Dictionary<string, object> With(Dictionary<string, object> a, Dictionary<string, object> b)
        {
            foreach (var kv in b) a[kv.Key] = kv.Value;
            return a;
        }
        static Dictionary<string, object> Ref() => new Dictionary<string, object> {
            ["snapshot_id"] = P("string", "win_read 가 준 snapshot_id (예: s1)"),
            ["ref"] = P("string", "요소 번호 (예: e12)"),
        };

        public static readonly List<Dictionary<string, object>> Tools = new List<Dictionary<string, object>> {
            Tool("win_apps", "창이 있는 실행 중 앱 목록(name, pid, title, active). launch 에 프로그램 이름·경로·주소를 주면 연다(예: notepad, calc, chrome, ms-settings:). activate=true 면 앞으로.",
                Obj(new Dictionary<string, object> { ["launch"] = P("string", "열 프로그램 (선택)"), ["activate"] = P("boolean", "앞으로 가져올지 (기본 false)") })),
            Tool("win_windows", "화면의 창 목록(hwnd, pid, app, title, frame, minimized, active). 위에 있는 창부터. pid 나 app 으로 거를 수 있다.",
                Obj(new Dictionary<string, object> { ["pid"] = P("integer"), ["app"] = P("string", "앱 이름·창 제목 일부 (선택)") })),
            Tool("win_read", "윈도우 UI 자동화(접근성) 트리로 창을 빠르게 읽는다(이미지 없음, 마우스 안 움직임). snapshot_id 와 요소 번호(e1, e2…)를 준다. 기본 scope='interactive'(누르고 쓸 수 있는 것만), 본문 글까지 읽을 땐 'full'.",
                Obj(With(Target(), new Dictionary<string, object> {
                    ["scope"] = Choice("interactive(기본) | full", "interactive", "full"),
                    ["find"] = P("string", "이 글·종류가 든 요소만 (선택)"),
                    ["max_depth"] = P("integer", "최대 깊이 (기본 12)"),
                    ["max_elements"] = P("integer", "최대 요소 수 (기본 150)"),
                    ["include_bounds"] = P("boolean", "좌표 포함 (기본 false)"),
                }))),
            Tool("win_press", "요소에 접근성 동작을 한다(마우스·초점 안 뺏음): press(기본, 버튼·체크·탭·메뉴)/toggle/select/expand/collapse/focus/increment/decrement. 안 되면 요소 좌표를 알려 준다.",
                Obj(With(Ref(), new Dictionary<string, object> { ["action"] = P("string", "press|toggle|select|expand|collapse|focus|increment|decrement") }), "snapshot_id", "ref")),
            Tool("win_set_value", "입력칸에 글을 바로 넣는다(한글 OK, 키보드 안 씀). append=true 면 뒤에 붙임, submit=true 면 넣은 뒤 Enter.",
                Obj(With(Ref(), new Dictionary<string, object> { ["text"] = P("string"), ["append"] = P("boolean"), ["submit"] = P("boolean") }), "snapshot_id", "ref", "text")),
            Tool("win_scroll", "창이나 요소를 스크롤한다. direction(up/down/left/right), amount(기본 5).",
                Obj(With(With(Target(), Ref()), new Dictionary<string, object> {
                    ["direction"] = Choice(null, "up", "down", "left", "right"), ["amount"] = P("integer", "기본 5") }), "direction")),
            Tool("win_window", "창 제어: focus(앞으로) / move(x,y) / resize(width,height) / minimize / maximize / restore / close.",
                Obj(With(Target(), new Dictionary<string, object> {
                    ["action"] = Choice(null, "focus", "move", "resize", "minimize", "maximize", "restore", "close"),
                    ["x"] = P("number"), ["y"] = P("number"), ["width"] = P("number"), ["height"] = P("number") }), "action")),
            Tool("win_batch", "여러 win_* 도구를 한 번에 차례로 실행한다(왕복 줄이기). steps=[{tool, args}]. 실패하면 그 단계에서 멈춘다.",
                Obj(new Dictionary<string, object> {
                    ["steps"] = new Dictionary<string, object> { ["type"] = "array", ["items"] = Obj(new Dictionary<string, object> { ["tool"] = P("string"), ["args"] = P("object") }, "tool") },
                    ["delay_ms"] = P("integer", "단계 사이 대기 ms (기본 50)") }, "steps")),
            Tool("win_click", "진짜 마우스 클릭(접근성 도구로 안 될 때만, 쓰기 직전에 사용자에게 한 줄 말하기). x/y 화면 픽셀 또는 snapshot_id+ref 가운데. 끝나면 커서를 되돌린다.",
                Obj(With(With(Target(), Ref()), new Dictionary<string, object> {
                    ["x"] = P("number"), ["y"] = P("number"),
                    ["button"] = Choice(null, "left", "right"), ["clicks"] = P("integer", "1(기본) 또는 2"),
                    ["modifiers"] = Arr("string", "예: ['ctrl']"), ["drag_to"] = Arr("number", "[x2, y2] 끌기 끝 (선택)"),
                    ["bring_to_front"] = P("boolean", "기본 true"), ["restore_cursor"] = P("boolean", "기본 true") }))),
            Tool("win_type", "진짜 키보드로 글 입력(win_set_value 가 안 될 때만). 한글·이모지 OK. hwnd/pid 를 주면 그 창을 먼저 앞으로. submit=true 면 Enter.",
                Obj(With(Target(), new Dictionary<string, object> { ["text"] = P("string"), ["submit"] = P("boolean") }), "text")),
            Tool("win_hotkey", "단축키·키 입력 (예: ['ctrl','s'], ['enter'], ['alt','f4'], ['win','d']). hwnd/pid 를 주면 그 창을 먼저 앞으로.",
                Obj(With(Target(), new Dictionary<string, object> { ["keys"] = Arr("string") }), "keys")),
            Tool("win_screenshot", "창(hwnd/pid/app) 또는 주 화면 전체(screen=true) 사진. 사진·차트·디자인처럼 눈으로 봐야 할 때만 — 평소엔 win_read.",
                Obj(With(Target(), new Dictionary<string, object> { ["screen"] = P("boolean"), ["max_dimension"] = P("integer", "긴 변 픽셀 (기본 1280)") }))),
            Tool("win_clipboard", "클립보드 읽기(read) / 쓰기(write).",
                Obj(new Dictionary<string, object> { ["action"] = Choice(null, "read", "write"), ["text"] = P("string") }, "action")),
        };

        const string Instructions = "Windows 앱을 UI 자동화(접근성) 트리로 빠르게 읽고 마우스·초점을 안 뺏고 조작한다. win_read → 요소 번호로 win_press/win_set_value/win_scroll, 여러 단계는 win_batch. 눈으로 봐야 할 때만 win_screenshot, 접근성으로 안 될 때만 win_click/win_type/win_hotkey.";

        public string Handle(string line)
        {
            Dictionary<string, object> msg;
            try { msg = Json.ParseObject(line); } catch { return null; }
            if (msg == null || !msg.TryGetValue("id", out var id) || id == null) return null;   // 알림
            string method = msg.Str("method") ?? "";
            var prms = msg.Obj("params");
            object result;
            switch (method)
            {
                case "initialize":
                    result = new Dictionary<string, object> {
                        ["protocolVersion"] = prms.Str("protocolVersion") ?? "2025-06-18",
                        ["capabilities"] = new Dictionary<string, object> { ["tools"] = new Dictionary<string, object>() },
                        ["serverInfo"] = new Dictionary<string, object> { ["name"] = "aide-win", ["version"] = "1.0" },
                        ["instructions"] = Instructions,
                    };
                    break;
                case "ping": result = new Dictionary<string, object>(); break;
                case "tools/list": result = new Dictionary<string, object> { ["tools"] = Tools }; break;
                case "tools/call":
                    var r = Call(prms.Str("name") ?? "", prms.Obj("arguments"));
                    var content = new List<object> { new Dictionary<string, object> { ["type"] = "text", ["text"] = r.Text ?? "" } };
                    if (r.ImagePng != null) content.Add(new Dictionary<string, object> { ["type"] = "image", ["data"] = r.ImagePng, ["mimeType"] = "image/png" });
                    result = new Dictionary<string, object> { ["content"] = content, ["isError"] = r.IsError };
                    break;
                default:
                    return Json.Write(new Dictionary<string, object> {
                        ["jsonrpc"] = "2.0", ["id"] = id,
                        ["error"] = new Dictionary<string, object> { ["code"] = -32601, ["message"] = "method not found: " + method } });
            }
            return Json.Write(new Dictionary<string, object> { ["jsonrpc"] = "2.0", ["id"] = id, ["result"] = result });
        }

        public ToolResult Call(string name, Dictionary<string, object> a)
        {
            try { return Run(name, a ?? new Dictionary<string, object>()); }
            catch (ToolError e) { return ToolResult.Fail(e.Message); }
            catch (ElementNotAvailableException) { return ToolResult.Fail("요소가 사라졌어요(화면이 바뀜). win_read 로 다시 읽으세요."); }
            catch (Exception e) { return ToolResult.Fail(name + " 실패: " + e.GetType().Name + ": " + e.Message); }
        }

        ToolResult Run(string name, Dictionary<string, object> a)
        {
            switch (name)
            {
                case "win_apps": return Apps(a);
                case "win_windows":
                    var wins = WindowList.Filter(a.Int("pid", 0), a.Str("app")).Select(WindowList.Describe).ToList();
                    return ToolResult.Ok(wins.Count == 0 ? "맞는 창이 없어요." : Json.Write(wins));
                case "win_read":
                    var h = WindowList.Resolve(a);
                    return ToolResult.Ok(Uia.Read(h, a.Str("scope") ?? "interactive", a.Str("find"),
                        a.Int("max_depth", 12), a.Int("max_elements", 150), a.Bool("include_bounds")));
                case "win_press":
                    return ToolResult.Ok(Uia.Act(Uia.Element(a, out _), a.Str("action")));
                case "win_set_value":
                    return ToolResult.Ok(Uia.SetValue(Uia.Element(a, out _), a.Str("text") ?? "", a.Bool("append"), a.Bool("submit")));
                case "win_scroll": return ScrollTool(a);
                case "win_window": return WindowTool(a);
                case "win_batch": return Batch(a);
                case "win_click": return ClickTool(a);
                case "win_type":
                    FocusIfGiven(a);
                    Input.Type(a.Str("text") ?? "");
                    if (a.Bool("submit")) Input.Keys(new List<string> { "enter" });
                    return ToolResult.Ok("입력했어요.");
                case "win_hotkey":
                    var keys = a.List("keys").Select(k => Convert.ToString(k)).Where(k => !string.IsNullOrEmpty(k)).ToList();
                    if (keys.Count == 0) throw new ToolError("keys 가 비었어요.");
                    FocusIfGiven(a);
                    Input.Keys(keys);
                    return ToolResult.Ok("눌렀어요: " + string.Join("+", keys));
                case "win_screenshot":
                    var target = a.Bool("screen") ? IntPtr.Zero : WindowList.Resolve(a, required: false);
                    var png = Shot.Capture(target, a.Int("max_dimension", 1280), out int w, out int ht);
                    return new ToolResult { Text = (target == IntPtr.Zero ? "주 화면" : "창 hwnd " + target.ToInt64()) + " 사진 " + w + "x" + ht, ImagePng = png };
                case "win_clipboard": return ClipboardTool(a);
                default: throw new ToolError("모르는 도구: " + name);
            }
        }

        static void FocusIfGiven(Dictionary<string, object> a)
        {
            var h = WindowList.Resolve(a, required: false);
            if (h != IntPtr.Zero) { Native.Focus(h); Thread.Sleep(80); }
        }

        static ToolResult Apps(Dictionary<string, object> a)
        {
            var sb = new StringBuilder();
            string launch = a.Str("launch");
            if (!string.IsNullOrEmpty(launch))
            {
                var before = new HashSet<IntPtr>(WindowList.All());
                try { Process.Start(new ProcessStartInfo(launch) { UseShellExecute = true }); }
                catch (Exception e) { throw new ToolError("\"" + launch + "\" 을 못 열었어요: " + e.Message); }
                IntPtr fresh = IntPtr.Zero;
                for (int i = 0; i < 40 && fresh == IntPtr.Zero; i++)
                {
                    Thread.Sleep(100);
                    fresh = WindowList.All().FirstOrDefault(h => !before.Contains(h));
                }
                if (fresh != IntPtr.Zero)
                {
                    if (a.Bool("activate")) Native.Focus(fresh);
                    sb.Append("열었어요: ").Append(Json.Write(WindowList.Describe(fresh))).Append('\n');
                }
                else sb.Append("열었어요(새 창은 아직 안 보여요 — win_windows 로 확인).\n");
                return ToolResult.Ok(sb.ToString());
            }
            var fg = Native.GetForegroundWindow();
            var seen = new HashSet<int>();
            var list = new List<Dictionary<string, object>>();
            foreach (var h in WindowList.All())
            {
                int pid = Native.Pid(h);
                if (!seen.Add(pid)) continue;
                list.Add(new Dictionary<string, object> {
                    ["name"] = WindowList.ProcessName(pid), ["pid"] = pid, ["title"] = Native.Title(h), ["hwnd"] = h.ToInt64(),
                    ["active"] = Native.Pid(fg) == pid });
            }
            return ToolResult.Ok(Json.Write(list));
        }

        static ToolResult ScrollTool(Dictionary<string, object> a)
        {
            string dir = (a.Str("direction") ?? "down").ToLowerInvariant();
            int amount = a.Int("amount", 5);
            AutomationElement start;
            IntPtr hwnd;
            if (a.Has("snapshot_id") && a.Has("ref")) { start = Uia.Element(a, out var s); hwnd = s.Hwnd; }
            else { hwnd = WindowList.Resolve(a); start = AutomationElement.FromHandle(hwnd); }
            if (Uia.Scroll(start, dir, amount)) return ToolResult.Ok("스크롤했어요(" + dir + " " + amount + ").");
            // 스크롤 영역이 접근성에 없으면 휠
            var r = Uia.Bounds(start);
            if (r.IsEmpty) { var f = Native.Frame(hwnd); r = new Rect(f.Left, f.Top, f.Right - f.Left, f.Bottom - f.Top); }
            bool horizontal = dir == "left" || dir == "right";
            int notches = (dir == "down" || dir == "left") ? -amount : amount;
            if (horizontal) notches = -notches;
            Input.Wheel((int)(r.X + r.Width / 2), (int)(r.Y + r.Height / 2), horizontal, notches);
            return ToolResult.Ok("휠로 스크롤했어요(" + dir + " " + amount + ").");
        }

        static ToolResult WindowTool(Dictionary<string, object> a)
        {
            var h = WindowList.Resolve(a);
            string action = a.Str("action") ?? "";
            var f = Native.Frame(h);
            switch (action)
            {
                case "focus": return ToolResult.Ok(Native.Focus(h) ? "앞으로 가져왔어요." : "앞으로 가져오려 했지만 윈도우가 막았어요(작업 표시줄이 깜박일 수 있음).");
                case "minimize": Native.ShowWindow(h, Native.SW_MINIMIZE); return ToolResult.Ok("최소화했어요.");
                case "maximize": Native.ShowWindow(h, Native.SW_MAXIMIZE); return ToolResult.Ok("최대화했어요.");
                case "restore": Native.ShowWindow(h, Native.SW_RESTORE); return ToolResult.Ok("원래 크기로 했어요.");
                case "close": Native.PostMessage(h, Native.WM_CLOSE, IntPtr.Zero, IntPtr.Zero); return ToolResult.Ok("닫기를 보냈어요(저장 확인 창이 뜰 수 있음).");
                case "move":
                    Native.SetWindowPos(h, IntPtr.Zero, (int)a.Num("x", f.Left), (int)a.Num("y", f.Top), 0, 0, Native.SWP_NOSIZE | Native.SWP_NOZORDER | Native.SWP_NOACTIVATE);
                    return ToolResult.Ok("옮겼어요.");
                case "resize":
                    Native.SetWindowPos(h, IntPtr.Zero, 0, 0, (int)a.Num("width", f.Right - f.Left), (int)a.Num("height", f.Bottom - f.Top), Native.SWP_NOMOVE | Native.SWP_NOZORDER | Native.SWP_NOACTIVATE);
                    return ToolResult.Ok("크기를 바꿨어요.");
                default: throw new ToolError("action 은 focus|move|resize|minimize|maximize|restore|close");
            }
        }

        ToolResult Batch(Dictionary<string, object> a)
        {
            var steps = a.List("steps");
            if (steps.Count == 0) throw new ToolError("steps 가 비었어요.");
            if (steps.Count > 30) throw new ToolError("한 번에 30단계까지예요.");
            int delay = Math.Max(0, Math.Min(5000, a.Int("delay_ms", 50)));
            var sb = new StringBuilder();
            for (int i = 0; i < steps.Count; i++)
            {
                var step = steps[i] as Dictionary<string, object> ?? new Dictionary<string, object>();
                string tool = step.Str("tool") ?? "";
                if (tool == "win_batch") return ToolResult.Fail(sb.ToString() + (i + 1) + ". win_batch 안에 win_batch 는 못 넣어요.");
                var r = Call(tool, step.Obj("args"));
                sb.Append(i + 1).Append(". ").Append(tool).Append(": ").Append(r.Text).Append('\n');
                if (r.IsError) { sb.Append("→ ").Append(i + 1).Append("단계에서 멈췄어요."); return ToolResult.Fail(sb.ToString()); }
                if (i < steps.Count - 1 && delay > 0) Thread.Sleep(delay);
            }
            return ToolResult.Ok(sb.ToString());
        }

        static ToolResult ClickTool(Dictionary<string, object> a)
        {
            int x, y;
            IntPtr hwnd = IntPtr.Zero;
            if (a.Has("snapshot_id") && a.Has("ref"))
            {
                var e = Uia.Element(a, out var s);
                var r = Uia.Bounds(e);
                if (r.IsEmpty) throw new ToolError("요소 자리를 몰라요. x/y 를 주세요.");
                x = (int)(r.X + r.Width / 2); y = (int)(r.Y + r.Height / 2); hwnd = s.Hwnd;
            }
            else if (a.Has("x") && a.Has("y")) { x = (int)a.Num("x"); y = (int)a.Num("y"); hwnd = WindowList.Resolve(a, required: false); }
            else throw new ToolError("x/y 또는 snapshot_id+ref 가 필요해요.");
            if (hwnd != IntPtr.Zero && a.Bool("bring_to_front", true)) { Native.Focus(hwnd); Thread.Sleep(80); }
            int[] drag = null;
            var d = a.List("drag_to");
            if (d.Count >= 2) drag = new[] { Convert.ToInt32(d[0]), Convert.ToInt32(d[1]) };
            var mods = a.List("modifiers").Select(m => Convert.ToString(m)).Where(m => !string.IsNullOrEmpty(m)).ToList();
            Input.Click(x, y, a.Str("button") ?? "left", a.Int("clicks", 1), mods, drag, a.Bool("restore_cursor", true));
            return ToolResult.Ok((drag != null ? "끌었어요 " : "클릭했어요 ") + "(" + x + "," + y + ").");
        }

        static ToolResult ClipboardTool(Dictionary<string, object> a)
        {
            string action = a.Str("action") ?? "read";
            for (int i = 0; i < 5; i++)
            {
                try
                {
                    if (action == "write") { Clipboard.SetText(a.Str("text") ?? ""); return ToolResult.Ok("클립보드에 넣었어요."); }
                    return ToolResult.Ok(Clipboard.ContainsText() ? Clipboard.GetText() : "(클립보드에 글 없음)");
                }
                catch (System.Runtime.InteropServices.ExternalException) { Thread.Sleep(60); }   // 다른 앱이 잠깐 쥐고 있음
            }
            throw new ToolError("클립보드를 다른 앱이 쓰고 있어요. 잠시 뒤 다시.");
        }
    }
}
