using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace AideWin
{
    /// 말하기 키 감시 (aide-win.exe --keys <vk> [제외 pid]) — 맥 HotkeyMonitor 의 ⌥ 길게 누르기에 해당.
    /// 한 줄씩 JSON: {"e":"down","fg":{…}} / {"e":"up"} / {"e":"other"} / {"e":"esc"}.
    /// 다른 키는 "무슨 키인지" 보내지 않고, 말하기 키를 누르는 동안만 other 를 보낸다. AI 가 보낸 입력(태그 AIDE)은 무시한다.
    /// Alt 를 혼자 길게 눌렀다 떼면 창 메뉴가 열리지 않게 빈 키(0xE8)를 끼워 넣는다.
    static class Keys
    {
        const int WH_KEYBOARD_LL = 13, WH_MOUSE_LL = 14;
        const int WM_KEYDOWN = 0x100, WM_KEYUP = 0x101, WM_SYSKEYDOWN = 0x104, WM_SYSKEYUP = 0x105;
        const int WM_LBUTTONDOWN = 0x201, WM_RBUTTONDOWN = 0x204, WM_MBUTTONDOWN = 0x207, WM_XBUTTONDOWN = 0x20B;
        const int VK_ESCAPE = 0x1B, VK_MASK = 0xE8;
        static readonly IntPtr Tag = new IntPtr(0x41494445);

        [StructLayout(LayoutKind.Sequential)]
        struct KBDLLHOOKSTRUCT { public uint vkCode, scanCode, flags, time; public IntPtr dwExtraInfo; }
        [StructLayout(LayoutKind.Sequential)]
        struct MSLLHOOKSTRUCT { public int x, y; public uint mouseData, flags, time; public IntPtr dwExtraInfo; }

        delegate IntPtr HookProc(int code, IntPtr w, IntPtr l);
        [DllImport("user32.dll", SetLastError = true)] static extern IntPtr SetWindowsHookEx(int id, HookProc fn, IntPtr mod, uint thread);
        [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr h, int code, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr h);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string name);
        [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, IntPtr extra);

        static HookProc kbProc, msProc;   // GC 에 안 먹히게 붙잡아 둔다
        static IntPtr kbHook, msHook;
        static uint watched;
        static int exclude;
        static bool isDown, clean;          // clean = 누른 뒤 다른 입력이 없었음
        static long downAt;
        static TextWriter outw;

        // Alt 계열은 좌우·일반 코드가 섞여 온다
        static bool Matches(uint vk) =>
            vk == watched || (watched == 0x12 && (vk == 0xA4 || vk == 0xA5)) || (watched == 0xA4 && vk == 0x12);
        static bool IsAlt => watched == 0x12 || watched == 0xA4 || watched == 0xA5;

        public static int Run(uint vk, int excludePid, TextWriter stdout)
        {
            watched = vk; exclude = excludePid; outw = stdout;
            kbProc = OnKey; msProc = OnMouse;
            var mod = GetModuleHandle(null);
            kbHook = SetWindowsHookEx(WH_KEYBOARD_LL, kbProc, mod, 0);
            msHook = SetWindowsHookEx(WH_MOUSE_LL, msProc, mod, 0);
            if (kbHook == IntPtr.Zero) { stdout.WriteLine("{\"e\":\"error\",\"message\":\"hook failed\"}"); return 1; }
            stdout.WriteLine("{\"e\":\"ready\"}");
            // 창 쪽이 꺼지면(표준입력이 닫히면) 같이 끝난다
            // 표준입력: "desk <id> <hwnd>" = 그 창이 지금 데스크톱에 있나 (창 쪽이 띄우기 전에 물음, VDesk.cs)
            var t = new Thread(() => { try { string l; while ((l = Console.In.ReadLine()) != null) { var a = VDesk.Answer(l); if (a != null) Send(a); } } catch { } Application.Exit(); }) { IsBackground = true };
            t.Start();
            Application.Run();
            UnhookWindowsHookEx(kbHook); UnhookWindowsHookEx(msHook);
            return 0;
        }

        static readonly object sendLock = new object();
        static void Send(string json) { lock (sendLock) { try { outw.WriteLine(json); } catch { Application.Exit(); } } }   // 키 훅과 desk 답이 다른 스레드

        static IntPtr OnKey(int code, IntPtr w, IntPtr l)
        {
            if (code >= 0)
            {
                var k = Marshal.PtrToStructure<KBDLLHOOKSTRUCT>(l);
                int msg = w.ToInt32();
                bool down = msg == WM_KEYDOWN || msg == WM_SYSKEYDOWN, up = msg == WM_KEYUP || msg == WM_SYSKEYUP;
                if (k.dwExtraInfo == Tag || k.vkCode == VK_MASK) return CallNextHookEx(kbHook, code, w, l);
                if (Matches(k.vkCode))
                {
                    if (down && !isDown)
                    {
                        isDown = true; clean = true; downAt = Stopwatch.GetTimestamp();
                        var fg = WindowList.ForegroundInfo(exclude);
                        Send("{\"e\":\"down\",\"fg\":" + Json.Write(fg) + "}");
                    }
                    else if (up && isDown)
                    {
                        isDown = false;
                        double held = (Stopwatch.GetTimestamp() - downAt) / (double)Stopwatch.Frequency;
                        // Alt 만 길게 눌렀다 떼면 메뉴 막대가 활성화된다 → 빈 키를 끼워 "다른 키와 함께 누른 Alt" 로 만든다
                        if (IsAlt && clean && held >= 0.3) { keybd_event(VK_MASK, 0, 0, Tag); keybd_event(VK_MASK, 0, 2, Tag); }
                        Send("{\"e\":\"up\"}");
                    }
                }
                else if (down)
                {
                    clean = false;
                    // 다른 키는 말하기 키를 누르고 있을 때만 알린다 (평소 타자는 아무것도 안 보냄). Esc 는 늘 (답 멈추기·닫기).
                    if (k.vkCode == VK_ESCAPE) Send("{\"e\":\"esc\"}");
                    else if (isDown) Send("{\"e\":\"other\"}");
                }
            }
            return CallNextHookEx(kbHook, code, w, l);
        }

        static IntPtr OnMouse(int code, IntPtr w, IntPtr l)
        {
            if (code >= 0)
            {
                int msg = w.ToInt32();
                if (msg == WM_LBUTTONDOWN || msg == WM_RBUTTONDOWN || msg == WM_MBUTTONDOWN || msg == WM_XBUTTONDOWN)
                {
                    var m = Marshal.PtrToStructure<MSLLHOOKSTRUCT>(l);
                    if (m.dwExtraInfo != Tag && isDown) { clean = false; Send("{\"e\":\"other\"}"); }
                }
            }
            return CallNextHookEx(msHook, code, w, l);
        }
    }
}
