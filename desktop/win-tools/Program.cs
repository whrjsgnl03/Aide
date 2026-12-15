using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace AideWin
{
    static class Program
    {
        // 클립보드(WinForms)는 STA 스레드가 필요하다
        [STAThread]
        static int Main(string[] args)
        {
            Native.MakeDpiAware();
            var utf8 = new UTF8Encoding(false);
            var stdout = new StreamWriter(Console.OpenStandardOutput(), utf8) { AutoFlush = true, NewLine = "\n" };

            // 창 쪽(Electron)이 단축키를 누른 순간 맨 앞 창을 알아 갈 때: aide-win.exe --foreground [제외할 pid]
            if (args.Length > 0 && args[0] == "--foreground")
            {
                int exclude = args.Length > 1 && int.TryParse(args[1], out var p) ? p : -1;
                stdout.WriteLine(Json.Write(WindowList.ForegroundInfo(exclude)));
                return 0;
            }

            // 시험용: aide-win.exe --desk <hwnd> → {"here":true|false}
            if (args.Length > 1 && args[0] == "--desk" && long.TryParse(args[1], out var dh))
            {
                stdout.WriteLine("{\"here\":" + (VDesk.Here(new IntPtr(dh)) ? "true" : "false") + "}");
                return 0;
            }

            // 그리기 find: 화면 글자 읽기
            if (args.Length > 0 && args[0] == "--ocr")
            {
                int ex = args.Length > 1 && int.TryParse(args[1], out var p3) ? p3 : -1;
                return Ocr.Run(ex, stdout);
            }

            // 말하기 키 감시: aide-win.exe --keys <가상 키 코드> [제외할 pid]
            if (args.Length > 1 && args[0] == "--keys" && uint.TryParse(args[1], out var vk))
            {
                int ex = args.Length > 2 && int.TryParse(args[2], out var p2) ? p2 : -1;
                return Keys.Run(vk, ex, stdout);
            }

            var stdin = new StreamReader(Console.OpenStandardInput(), utf8);
            var server = new McpServer();
            string line;
            while ((line = stdin.ReadLine()) != null)
            {
                if (line.Trim().Length == 0) continue;
                var reply = server.Handle(line);
                if (reply != null) stdout.WriteLine(reply);
            }
            return 0;
        }
    }
}
