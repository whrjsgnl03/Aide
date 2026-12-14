using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;

namespace AideWin
{
    /// 진짜 키보드·마우스 흉내 (앞 창에 들어감 — 접근성 도구로 안 될 때만)
    static class Input
    {
        const uint INPUT_MOUSE = 0, INPUT_KEYBOARD = 1;
        const uint KEYUP = 0x2, UNICODE = 0x4, EXTENDED = 0x1;
        const uint MOVE = 0x1, LDOWN = 0x2, LUP = 0x4, RDOWN = 0x8, RUP = 0x10, WHEEL = 0x800, HWHEEL = 0x1000;
        // AI 가 보낸 입력 표시 (Aide 창 쪽이 자기 단축키로 착각하지 않게)
        static readonly IntPtr Tag = new IntPtr(0x41494445);

        static void Send(params INPUT[] inputs)
        {
            if (inputs.Length == 0) return;
            Native.SendInput((uint)inputs.Length, inputs, Marshal.SizeOf(typeof(INPUT)));
        }

        static INPUT Key(ushort vk, ushort scan, uint flags) =>
            new INPUT { type = INPUT_KEYBOARD, U = new InputUnion { ki = new KEYBDINPUT { wVk = vk, wScan = scan, dwFlags = flags, dwExtraInfo = Tag } } };

        static INPUT Mouse(uint flags, int data = 0) =>
            new INPUT { type = INPUT_MOUSE, U = new InputUnion { mi = new MOUSEINPUT { dwFlags = flags, mouseData = unchecked((uint)data), dwExtraInfo = Tag } } };

        static readonly Dictionary<string, ushort> Vk = new Dictionary<string, ushort>(StringComparer.OrdinalIgnoreCase) {
            ["ctrl"] = 0x11, ["control"] = 0x11, ["alt"] = 0x12, ["option"] = 0x12, ["shift"] = 0x10,
            ["win"] = 0x5B, ["windows"] = 0x5B, ["cmd"] = 0x11, ["command"] = 0x11, ["meta"] = 0x5B,
            ["enter"] = 0x0D, ["return"] = 0x0D, ["tab"] = 0x09, ["esc"] = 0x1B, ["escape"] = 0x1B, ["space"] = 0x20,
            ["backspace"] = 0x08, ["delete"] = 0x2E, ["del"] = 0x2E, ["insert"] = 0x2D,
            ["up"] = 0x26, ["down"] = 0x28, ["left"] = 0x25, ["right"] = 0x27,
            ["home"] = 0x24, ["end"] = 0x23, ["pageup"] = 0x21, ["pagedown"] = 0x22,
            ["capslock"] = 0x14, ["printscreen"] = 0x2C, ["menu"] = 0x5D, ["apps"] = 0x5D,
            ["hangul"] = 0x15, ["hanja"] = 0x19,
            [","] = 0xBC, ["."] = 0xBE, ["/"] = 0xBF, [";"] = 0xBA, ["'"] = 0xDE, ["["] = 0xDB, ["]"] = 0xDD,
            ["-"] = 0xBD, ["="] = 0xBB, ["`"] = 0xC0, ["\\"] = 0xDC,
        };
        static readonly HashSet<ushort> Extended = new HashSet<ushort> { 0x26, 0x28, 0x25, 0x27, 0x24, 0x23, 0x21, 0x22, 0x2E, 0x2D, 0x5B, 0x5D };

        public static ushort VkOf(string name)
        {
            if (Vk.TryGetValue(name, out var v)) return v;
            if (name.Length == 1)
            {
                char c = char.ToUpperInvariant(name[0]);
                if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) return c;
            }
            if (name.Length >= 2 && (name[0] == 'f' || name[0] == 'F') && int.TryParse(name.Substring(1), out int f) && f >= 1 && f <= 24)
                return (ushort)(0x70 + f - 1);
            throw new ToolError("모르는 키: " + name);
        }

        /// 단축키: 앞은 누르고 있고 마지막을 누른 뒤 거꾸로 뗌 (예: ctrl, s)
        public static void Keys(List<string> keys)
        {
            var vks = new List<ushort>();
            foreach (var k in keys) vks.Add(VkOf(k));
            var list = new List<INPUT>();
            foreach (var v in vks) list.Add(Key(v, 0, Extended.Contains(v) ? EXTENDED : 0));
            for (int i = vks.Count - 1; i >= 0; i--) list.Add(Key(vks[i], 0, KEYUP | (Extended.Contains(vks[i]) ? EXTENDED : 0)));
            Send(list.ToArray());
        }

        /// 글자를 그대로 입력 (한글·이모지 포함, 자판 상태와 상관없음)
        public static void Type(string text)
        {
            foreach (var chunk in Chunks(text.Replace("\r\n", "\n"), 200))
            {
                var list = new List<INPUT>();
                foreach (char c in chunk)
                {
                    if (c == '\n') { list.Add(Key(0x0D, 0, 0)); list.Add(Key(0x0D, 0, KEYUP)); continue; }
                    list.Add(Key(0, c, UNICODE));
                    list.Add(Key(0, c, UNICODE | KEYUP));
                }
                Send(list.ToArray());
                Thread.Sleep(10);
            }
        }

        static IEnumerable<string> Chunks(string s, int n)
        {
            for (int i = 0; i < s.Length; i += n) yield return s.Substring(i, Math.Min(n, s.Length - i));
        }

        public static void Click(int x, int y, string button, int clicks, List<string> modifiers, int[] dragTo, bool restore)
        {
            Native.GetCursorPos(out POINT old);
            var mods = new List<ushort>();
            foreach (var m in modifiers) mods.Add(VkOf(m));
            foreach (var m in mods) Send(Key(m, 0, 0));
            bool right = button == "right";
            uint down = right ? RDOWN : LDOWN, up = right ? RUP : LUP;
            Native.SetCursorPos(x, y);
            Thread.Sleep(30);
            if (dragTo != null)
            {
                Send(Mouse(down));
                const int steps = 12;
                for (int i = 1; i <= steps; i++)
                {
                    Native.SetCursorPos(x + (dragTo[0] - x) * i / steps, y + (dragTo[1] - y) * i / steps);
                    Send(Mouse(MOVE));
                    Thread.Sleep(15);
                }
                Send(Mouse(up));
            }
            else
            {
                for (int i = 0; i < Math.Max(1, clicks); i++) { Send(Mouse(down), Mouse(up)); Thread.Sleep(40); }
            }
            for (int i = mods.Count - 1; i >= 0; i--) Send(Key(mods[i], 0, KEYUP));
            if (restore) { Thread.Sleep(30); Native.SetCursorPos(old.X, old.Y); }
        }

        /// 마우스 휠 (스크롤 패턴이 없는 앱용) — 커서는 원래 자리로
        public static void Wheel(int x, int y, bool horizontal, int notches)
        {
            Native.GetCursorPos(out POINT old);
            Native.SetCursorPos(x, y);
            Thread.Sleep(20);
            Send(Mouse(horizontal ? HWHEEL : WHEEL, notches * 120));
            Thread.Sleep(20);
            Native.SetCursorPos(old.X, old.Y);
        }
    }
}
