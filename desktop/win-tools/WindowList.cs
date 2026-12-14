using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;

namespace AideWin
{
    /// 화면의 창 목록과 "대상 창" 찾기
    static class WindowList
    {
        static readonly Dictionary<int, string> names = new Dictionary<int, string>();

        public static string ProcessName(int pid)
        {
            if (names.TryGetValue(pid, out var n)) return n;
            try { n = Process.GetProcessById(pid).ProcessName; } catch { n = ""; }
            names[pid] = n;
            return n;
        }

        /// 사람이 보는 일반 창인가 (보임, 제목 있음, 도구 창·가려진 창 아님)
        public static bool IsListable(IntPtr h)
        {
            if (!Native.IsWindowVisible(h) || Native.IsCloaked(h)) return false;
            if ((Native.GetWindowLong(h, -20) & 0x80) != 0) return false;   // WS_EX_TOOLWINDOW
            return Native.Title(h).Length > 0;
        }

        /// 위에서 아래 순서(Z 순서)로 보이는 창들
        public static List<IntPtr> All()
        {
            var list = new List<IntPtr>();
            Native.EnumWindows((h, _) => { if (IsListable(h)) list.Add(h); return true; }, IntPtr.Zero);
            return list;
        }

        public static Dictionary<string, object> Describe(IntPtr h)
        {
            var r = Native.Frame(h);
            int pid = Native.Pid(h);
            return new Dictionary<string, object> {
                ["hwnd"] = h.ToInt64(), ["pid"] = pid, ["app"] = ProcessName(pid), ["title"] = Native.Title(h),
                ["frame"] = new[] { r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top },
                ["minimized"] = Native.IsIconic(h), ["active"] = Native.GetForegroundWindow() == h,
            };
        }

        static bool AppMatches(IntPtr h, string app)
        {
            if (string.IsNullOrEmpty(app)) return true;
            var a = app.ToLowerInvariant().Replace(".exe", "");
            return ProcessName(Native.Pid(h)).ToLowerInvariant().Contains(a) || Native.Title(h).ToLowerInvariant().Contains(a);
        }

        public static List<IntPtr> Filter(int pid, string app) =>
            All().Where(h => (pid <= 0 || Native.Pid(h) == pid) && AppMatches(h, app)).ToList();

        /// 도구 인자(hwnd/window_id, pid, app)로 창 하나를 고른다. 못 찾으면 예외.
        public static IntPtr Resolve(Dictionary<string, object> a, bool required = true)
        {
            long hw = a.Long("hwnd", a.Long("window_id", 0));
            if (hw != 0)
            {
                var h = new IntPtr(hw);
                if (!Native.IsWindow(h)) throw new ToolError("hwnd " + hw + " 창이 없어요(닫혔을 수 있음). win_windows 로 다시 찾으세요.");
                return h;
            }
            int pid = a.Int("pid", 0);
            string app = a.Str("app");
            if (pid > 0 || !string.IsNullOrEmpty(app))
            {
                var found = Filter(pid, app);
                if (found.Count == 0) throw new ToolError("그 앱의 창을 못 찾았어요. win_windows 로 목록을 보세요.");
                return found[0];
            }
            if (!required) return IntPtr.Zero;
            var fg = Native.GetForegroundWindow();
            if (fg != IntPtr.Zero) return fg;
            throw new ToolError("대상 창이 없어요. hwnd 나 pid 를 주세요.");
        }

        /// 단축키를 누른 순간 사용자가 보던 창 (Aide 창 자신은 빼고)
        public static Dictionary<string, object> ForegroundInfo(int excludePid)
        {
            var fg = Native.GetForegroundWindow();
            if (fg != IntPtr.Zero) fg = Native.GetAncestor(fg, 2);   // GA_ROOT
            IntPtr pick = IntPtr.Zero;
            if (fg != IntPtr.Zero && Native.Pid(fg) != excludePid && IsListable(fg)) pick = fg;
            else pick = All().FirstOrDefault(h => Native.Pid(h) != excludePid);
            if (pick == IntPtr.Zero) return new Dictionary<string, object>();
            int pid = Native.Pid(pick);
            return new Dictionary<string, object> {
                ["hwnd"] = pick.ToInt64(), ["pid"] = pid, ["app"] = ProcessName(pid), ["title"] = Native.Title(pick),
            };
        }
    }

    /// 사용자에게 보일 도구 실패 (예외 스택 없이 문장만)
    class ToolError : Exception { public ToolError(string m) : base(m) { } }
}
