using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Windows;
using System.Windows.Automation;

namespace AideWin
{
    class Snapshot
    {
        public string Id;
        public IntPtr Hwnd;
        public readonly List<AutomationElement> Elements = new List<AutomationElement>();
    }

    /// UI 자동화(윈도우 접근성) 트리 읽기 + 요소 번호로 조작
    static class Uia
    {
        static readonly Dictionary<string, Snapshot> snaps = new Dictionary<string, Snapshot>();
        static readonly Queue<string> order = new Queue<string>();
        static int next = 1;

        static readonly AutomationProperty[] Props = {
            AutomationElement.NameProperty, AutomationElement.ControlTypeProperty, AutomationElement.AutomationIdProperty,
            AutomationElement.IsEnabledProperty, AutomationElement.HasKeyboardFocusProperty, AutomationElement.BoundingRectangleProperty,
            AutomationElement.IsOffscreenProperty, AutomationElement.IsKeyboardFocusableProperty,
            AutomationElement.IsInvokePatternAvailableProperty, AutomationElement.IsValuePatternAvailableProperty,
            AutomationElement.IsTogglePatternAvailableProperty, AutomationElement.IsSelectionItemPatternAvailableProperty,
            AutomationElement.IsExpandCollapsePatternAvailableProperty, AutomationElement.IsRangeValuePatternAvailableProperty,
            AutomationElement.IsScrollPatternAvailableProperty,
            ValuePattern.ValueProperty, TogglePattern.ToggleStateProperty, SelectionItemPattern.IsSelectedProperty,
            ExpandCollapsePattern.ExpandCollapseStateProperty,
        };

        static CacheRequest MakeCache()
        {
            var cr = new CacheRequest { TreeFilter = Automation.ControlViewCondition };
            foreach (var p in Props) cr.Add(p);
            return cr;
        }

        static object Cached(AutomationElement e, AutomationProperty p)
        {
            try
            {
                var v = e.GetCachedPropertyValue(p, true);
                return v == AutomationElement.NotSupported ? null : v;
            }
            catch { return null; }
        }
        static bool Flag(AutomationElement e, AutomationProperty p) => Cached(e, p) is bool b && b;

        static readonly HashSet<string> InteractiveTypes = new HashSet<string> {
            "button", "edit", "checkbox", "radiobutton", "combobox", "menuitem", "tabitem", "listitem", "hyperlink",
            "slider", "splitbutton", "treeitem", "spinner", "dataitem", "document", "menubaritem",
        };
        static readonly HashSet<string> TextTypes = new HashSet<string> { "text", "document", "image", "header", "headeritem", "statusbar", "titlebar" };

        static string TypeName(AutomationElement e)
        {
            var ct = Cached(e, AutomationElement.ControlTypeProperty) as ControlType;
            if (ct == null) return "unknown";
            var n = ct.ProgrammaticName ?? "";
            int dot = n.LastIndexOf('.');
            return (dot >= 0 ? n.Substring(dot + 1) : n).ToLowerInvariant();
        }

        static bool IsInteractive(AutomationElement e, string type) =>
            InteractiveTypes.Contains(type) || Flag(e, AutomationElement.IsInvokePatternAvailableProperty)
            || Flag(e, AutomationElement.IsValuePatternAvailableProperty) || Flag(e, AutomationElement.IsTogglePatternAvailableProperty)
            || Flag(e, AutomationElement.IsSelectionItemPatternAvailableProperty) || Flag(e, AutomationElement.IsExpandCollapsePatternAvailableProperty)
            || Flag(e, AutomationElement.IsRangeValuePatternAvailableProperty);

        static string Clip(string s, int n)
        {
            if (string.IsNullOrEmpty(s)) return s;
            s = s.Replace("\r", " ").Replace("\n", " ");
            return s.Length > n ? s.Substring(0, n) + "…" : s;
        }

        static string RectText(Rect r) => r.IsEmpty ? "" :
            string.Format(CultureInfo.InvariantCulture, "({0},{1} {2}x{3})", (int)r.X, (int)r.Y, (int)r.Width, (int)r.Height);

        public static Snapshot NewSnapshot(IntPtr hwnd)
        {
            var s = new Snapshot { Id = "s" + next++, Hwnd = hwnd };
            snaps[s.Id] = s;
            order.Enqueue(s.Id);
            while (order.Count > 20) snaps.Remove(order.Dequeue());
            return s;
        }

        /// 창 하나를 읽어 번호 붙은 요소 목록 글로
        public static string Read(IntPtr hwnd, string scope, string find, int maxDepth, int maxElements, bool bounds)
        {
            AutomationElement root;
            var cr = MakeCache();
            using (cr.Activate()) root = AutomationElement.FromHandle(hwnd);
            var snap = NewSnapshot(hwnd);
            bool full = scope == "full";
            string needle = string.IsNullOrEmpty(find) ? null : find.ToLowerInvariant();
            var sb = new StringBuilder();
            sb.Append("snapshot_id: ").Append(snap.Id).Append(" · 창 \"").Append(Clip(Native.Title(hwnd), 80))
              .Append("\" (hwnd ").Append(hwnd.ToInt64()).Append(", pid ").Append(Native.Pid(hwnd)).Append(")\n");
            bool truncated = false;

            void Walk(AutomationElement el, int depth, int indent)
            {
                if (truncated || depth > maxDepth) return;
                AutomationElementCollection kids;
                try { using (cr.Activate()) kids = el.FindAll(TreeScope.Children, Automation.ControlViewCondition); }
                catch { return; }
                foreach (AutomationElement k in kids)
                {
                    if (snap.Elements.Count >= maxElements) { truncated = true; return; }
                    string type = TypeName(k);
                    bool offscreen = Flag(k, AutomationElement.IsOffscreenProperty);
                    string name = Cached(k, AutomationElement.NameProperty) as string;
                    string value = Cached(k, ValuePattern.ValueProperty) as string;
                    bool show = IsInteractive(k, type) ? !(offscreen && !full)
                              : full && TextTypes.Contains(type) && !string.IsNullOrWhiteSpace(name) && !offscreen;
                    if (show && needle != null)
                    {
                        string hay = ((name ?? "") + " " + (value ?? "") + " " + type + " " + (Cached(k, AutomationElement.AutomationIdProperty) as string ?? "")).ToLowerInvariant();
                        show = hay.Contains(needle);
                    }
                    int childIndent = indent;
                    if (show)
                    {
                        snap.Elements.Add(k);
                        var line = new StringBuilder();
                        line.Append(' ', indent * 2).Append('e').Append(snap.Elements.Count).Append(' ').Append(type);
                        if (!string.IsNullOrWhiteSpace(name)) line.Append(" \"").Append(Clip(name, 120)).Append('"');
                        if (value != null && value != name) line.Append(" = \"").Append(Clip(value, 200)).Append('"');
                        if (Cached(k, TogglePattern.ToggleStateProperty) is ToggleState ts) line.Append(ts == ToggleState.On ? " [켜짐]" : ts == ToggleState.Off ? " [꺼짐]" : " [중간]");
                        if (Flag(k, SelectionItemPattern.IsSelectedProperty)) line.Append(" [선택됨]");
                        if (Cached(k, ExpandCollapsePattern.ExpandCollapseStateProperty) is ExpandCollapseState es && es != ExpandCollapseState.LeafNode)
                            line.Append(es == ExpandCollapseState.Expanded ? " [펼침]" : " [접힘]");
                        if (Flag(k, AutomationElement.HasKeyboardFocusProperty)) line.Append(" [초점]");
                        if (!Flag(k, AutomationElement.IsEnabledProperty)) line.Append(" [꺼진 버튼]");
                        if (offscreen) line.Append(" [화면 밖]");
                        if (bounds && Cached(k, AutomationElement.BoundingRectangleProperty) is Rect r) line.Append(' ').Append(RectText(r));
                        sb.Append(line).Append('\n');
                        childIndent = indent + 1;
                    }
                    Walk(k, depth + 1, childIndent);
                }
            }

            try { Walk(root, 1, 0); }
            catch (ElementNotAvailableException) { }
            if (snap.Elements.Count == 0)
                sb.Append(needle != null ? "(\"" + find + "\" 에 맞는 요소 없음)\n" : "(읽을 요소 없음 — 그림으로 그리는 앱이면 win_screenshot)\n");
            if (truncated) sb.Append("… (max_elements 에 닿음 — find 나 scope 로 좁히세요)\n");
            return sb.ToString();
        }

        public static AutomationElement Element(Dictionary<string, object> a, out Snapshot snap)
        {
            string sid = a.Str("snapshot_id"), r = a.Str("ref");
            if (string.IsNullOrEmpty(sid) || string.IsNullOrEmpty(r)) throw new ToolError("snapshot_id 와 ref 가 필요해요.");
            if (!snaps.TryGetValue(sid, out snap)) throw new ToolError("스냅샷 " + sid + " 이 없어요(오래됨). win_read 로 다시 읽으세요.");
            if (!int.TryParse(r.TrimStart('e', 'E'), out int i) || i < 1 || i > snap.Elements.Count)
                throw new ToolError("요소 " + r + " 가 스냅샷 " + sid + " 에 없어요.");
            return snap.Elements[i - 1];
        }

        public static Rect Bounds(AutomationElement e)
        {
            try { return e.Current.BoundingRectangle; } catch { return Rect.Empty; }
        }

        public static string Where(AutomationElement e)
        {
            var r = Bounds(e);
            if (r.IsEmpty) return "";
            return string.Format(CultureInfo.InvariantCulture, " 요소 자리 {0}, 가운데 ({1},{2}) — win_click 으로 누를 수 있어요.",
                RectText(r), (int)(r.X + r.Width / 2), (int)(r.Y + r.Height / 2));
        }

        static T Pattern<T>(AutomationElement e, AutomationPattern p) where T : BasePattern =>
            e.TryGetCurrentPattern(p, out object o) ? (T)o : null;

        /// 접근성 동작 실행 (마우스·초점을 안 뺏음)
        public static string Act(AutomationElement e, string action)
        {
            action = string.IsNullOrEmpty(action) ? "press" : action.ToLowerInvariant();
            switch (action)
            {
                case "press":
                    var inv = Pattern<InvokePattern>(e, InvokePattern.Pattern);
                    if (inv != null) { inv.Invoke(); return "눌렀어요."; }
                    var tg = Pattern<TogglePattern>(e, TogglePattern.Pattern);
                    if (tg != null) { tg.Toggle(); return "바꿨어요(" + tg.Current.ToggleState + ")."; }
                    var sel = Pattern<SelectionItemPattern>(e, SelectionItemPattern.Pattern);
                    if (sel != null) { sel.Select(); return "골랐어요."; }
                    var ec = Pattern<ExpandCollapsePattern>(e, ExpandCollapsePattern.Pattern);
                    if (ec != null)
                    {
                        if (ec.Current.ExpandCollapseState == ExpandCollapseState.Expanded) { ec.Collapse(); return "접었어요."; }
                        ec.Expand(); return "펼쳤어요.";
                    }
                    throw new ToolError("이 요소는 누르기를 지원하지 않아요." + Where(e));
                case "toggle":
                    var t = Pattern<TogglePattern>(e, TogglePattern.Pattern) ?? throw new ToolError("켜고 끄기를 지원하지 않아요." + Where(e));
                    t.Toggle(); return "바꿨어요(" + t.Current.ToggleState + ").";
                case "select":
                    var s = Pattern<SelectionItemPattern>(e, SelectionItemPattern.Pattern) ?? throw new ToolError("고르기를 지원하지 않아요." + Where(e));
                    s.Select(); return "골랐어요.";
                case "expand":
                case "collapse":
                    var x = Pattern<ExpandCollapsePattern>(e, ExpandCollapsePattern.Pattern) ?? throw new ToolError("펼치기를 지원하지 않아요." + Where(e));
                    if (action == "expand") x.Expand(); else x.Collapse();
                    return action == "expand" ? "펼쳤어요." : "접었어요.";
                case "focus":
                    e.SetFocus(); return "초점을 옮겼어요.";
                case "increment":
                case "decrement":
                    var rv = Pattern<RangeValuePattern>(e, RangeValuePattern.Pattern) ?? throw new ToolError("값 올리기·내리기를 지원하지 않아요." + Where(e));
                    double step = rv.Current.SmallChange > 0 ? rv.Current.SmallChange : 1;
                    double v = rv.Current.Value + (action == "increment" ? step : -step);
                    v = Math.Max(rv.Current.Minimum, Math.Min(rv.Current.Maximum, v));
                    rv.SetValue(v); return "값 " + v.ToString(CultureInfo.InvariantCulture) + ".";
                default:
                    throw new ToolError("모르는 action: " + action + " (press|toggle|select|expand|collapse|focus|increment|decrement)");
            }
        }

        public static string SetValue(AutomationElement e, string text, bool append, bool submit)
        {
            var vp = Pattern<ValuePattern>(e, ValuePattern.Pattern);
            if (vp == null || vp.Current.IsReadOnly) throw new ToolError("이 칸에는 글을 바로 넣을 수 없어요(win_type 을 쓰세요)." + Where(e));
            vp.SetValue(append ? vp.Current.Value + text : text);
            if (submit)
            {
                try { e.SetFocus(); } catch { }
                Input.Keys(new List<string> { "enter" });
                return "넣고 Enter 를 눌렀어요.";
            }
            return "넣었어요.";
        }

        /// 스크롤: 요소(또는 그 조상)나 창 안 첫 스크롤 영역
        public static bool Scroll(AutomationElement start, string direction, int amount)
        {
            ScrollPattern sp = null;
            var walker = TreeWalker.ControlViewWalker;
            var el = start;
            for (int i = 0; el != null && i < 6 && sp == null; i++)
            {
                sp = Pattern<ScrollPattern>(el, ScrollPattern.Pattern);
                if (sp == null) { try { el = walker.GetParent(el); } catch { el = null; } }
            }
            if (sp == null)
            {
                try
                {
                    var found = start.FindFirst(TreeScope.Descendants, new PropertyCondition(AutomationElement.IsScrollPatternAvailableProperty, true));
                    if (found != null) sp = Pattern<ScrollPattern>(found, ScrollPattern.Pattern);
                }
                catch { }
            }
            if (sp == null) return false;
            bool vertical = direction == "up" || direction == "down";
            if (vertical && !sp.Current.VerticallyScrollable) return false;
            if (!vertical && !sp.Current.HorizontallyScrollable) return false;
            var amt = direction == "down" || direction == "right" ? ScrollAmount.SmallIncrement : ScrollAmount.SmallDecrement;
            for (int i = 0; i < Math.Max(1, amount); i++)
            {
                if (vertical) sp.ScrollVertical(amt); else sp.ScrollHorizontal(amt);
            }
            return true;
        }
    }
}
