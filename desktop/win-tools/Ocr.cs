using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Windows.Forms;
using Windows.Globalization;
using Windows.Graphics.Imaging;
using Windows.Media.Ocr;

namespace AideWin
{
    /// 화면 글자 읽기 (aide-win.exe --ocr [뺄 pid]) — 그리기 "find" 용. 맥 TextAnchor(Vision)에 해당.
    /// 윈도우 기본 OCR(Windows.Media.Ocr, 사용자 언어 — 한국어 윈도우면 한국어). 주 모니터 전체, 실제 픽셀 좌표.
    /// 뺄 pid(Aide 창 프로그램)의 창 안 글자는 버린다 — Aide 말풍선 글자에 그림이 붙지 않게.
    static class Ocr
    {
        public static int Run(int excludePid, TextWriter stdout)
        {
            var sw = Stopwatch.StartNew();
            var b = Screen.PrimaryScreen.Bounds;
            var lines = new List<object>();
            string lang = "";
            try
            {
                var engine = OcrEngine.TryCreateFromUserProfileLanguages() ?? OcrEngine.TryCreateFromLanguage(new Language("en-US"));
                if (engine == null) throw new Exception("no OCR language installed");
                lang = engine.RecognizerLanguage.LanguageTag;
                using (var shot = new Bitmap(b.Width, b.Height, PixelFormat.Format32bppArgb))
                {
                    using (var g = Graphics.FromImage(shot)) g.CopyFromScreen(b.Left, b.Top, 0, 0, b.Size);
                    // OCR 이 받는 크기 한도가 있다 → 넘으면 줄여서 읽고 좌표를 되돌린다
                    double scale = Math.Min(1.0, (double)OcrEngine.MaxImageDimension / Math.Max(b.Width, b.Height));
                    var img = scale < 1 ? new Bitmap(shot, (int)(b.Width * scale), (int)(b.Height * scale)) : shot;
                    var result = Recognize(engine, img);
                    if (!ReferenceEquals(img, shot)) img.Dispose();
                    var own = OwnRects(excludePid);
                    foreach (var line in result.Lines)
                    {
                        var words = new List<object>();
                        foreach (var w in line.Words)
                        {
                            var r = w.BoundingRect;
                            double x = r.X / scale + b.Left, y = r.Y / scale + b.Top, ww = r.Width / scale, hh = r.Height / scale;
                            if (own.Any(o => x + ww / 2 >= o.Left && x + ww / 2 <= o.Right && y + hh / 2 >= o.Top && y + hh / 2 <= o.Bottom)) continue;
                            words.Add(new Dictionary<string, object> { ["t"] = w.Text, ["x"] = Math.Round(x), ["y"] = Math.Round(y), ["w"] = Math.Round(ww), ["h"] = Math.Round(hh) });
                        }
                        if (words.Count > 0) lines.Add(new Dictionary<string, object> { ["words"] = words });
                    }
                }
            }
            catch (Exception e)
            {
                stdout.WriteLine(Json.Write(new Dictionary<string, object> { ["lines"] = lines, ["error"] = e.Message }));
                return 1;
            }
            stdout.WriteLine(Json.Write(new Dictionary<string, object> { ["lines"] = lines, ["lang"] = lang, ["ms"] = sw.ElapsedMilliseconds }));
            return 0;
        }

        static OcrResult Recognize(OcrEngine engine, Bitmap img)
        {
            using (var ms = new MemoryStream())
            {
                img.Save(ms, ImageFormat.Bmp);
                ms.Position = 0;
                var decoder = BitmapDecoder.CreateAsync(ms.AsRandomAccessStream()).AsTask().GetAwaiter().GetResult();
                using (var sb = decoder.GetSoftwareBitmapAsync().AsTask().GetAwaiter().GetResult())
                    return engine.RecognizeAsync(sb).AsTask().GetAwaiter().GetResult();
            }
        }

        static List<Native.RECT> OwnRects(int pid)
        {
            var list = new List<Native.RECT>();
            if (pid <= 0) return list;
            Native.EnumWindows((h, _) =>
            {
                if (Native.IsWindowVisible(h) && Native.Pid(h) == pid) list.Add(Native.Frame(h));
                return true;
            }, IntPtr.Zero);
            return list;
        }
    }
}
