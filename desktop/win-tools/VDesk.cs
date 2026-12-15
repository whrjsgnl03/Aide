using System;
using System.Runtime.InteropServices;

namespace AideWin
{
    /// 윈도우 가상 데스크톱 (공식 IVirtualDesktopManager). 창이 지금 보고 있는 데스크톱에 있는지만 묻는다.
    static class VDesk
    {
        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("a5cd92ff-29be-454c-8d04-d82879fb3f1b")]
        interface IVirtualDesktopManager
        {
            [PreserveSig] int IsWindowOnCurrentVirtualDesktop(IntPtr topLevelWindow, out int onCurrentDesktop);
            [PreserveSig] int GetWindowDesktopId(IntPtr topLevelWindow, out Guid desktopId);
            [PreserveSig] int MoveWindowToDesktop(IntPtr topLevelWindow, ref Guid desktopId);
        }
        [ComImport, Guid("aa509086-5ca9-4c25-8f95-589d3c07b48a")] class VirtualDesktopManager { }

        /// 모르면(오류·옛 윈도우) true — 예전처럼 그냥 띄우게
        public static bool Here(IntPtr hwnd)
        {
            try
            {
                var m = (IVirtualDesktopManager)new VirtualDesktopManager();
                return m.IsWindowOnCurrentVirtualDesktop(hwnd, out var on) != 0 || on != 0;
            }
            catch { return true; }
        }

        /// "desk <id> <hwnd>" → {"e":"desk","id":id,"here":bool}, 아니면 null
        public static string Answer(string line)
        {
            var p = line.Trim().Split(' ');
            if (p.Length != 3 || p[0] != "desk" || !long.TryParse(p[1], out var id) || !long.TryParse(p[2], out var h)) return null;
            return "{\"e\":\"desk\",\"id\":" + id + ",\"here\":" + (Here(new IntPtr(h)) ? "true" : "false") + "}";
        }
    }
}
