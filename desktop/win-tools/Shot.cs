using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Windows.Forms;

namespace AideWin
{
    /// 화면·창 사진 (PNG base64)
    static class Shot
    {
        public static string Capture(IntPtr hwnd, int maxDim, out int w, out int h)
        {
            Bitmap bmp;
            if (hwnd != IntPtr.Zero)
            {
                var r = Native.Frame(hwnd);
                int width = Math.Max(1, r.Right - r.Left), height = Math.Max(1, r.Bottom - r.Top);
                Native.GetWindowRect(hwnd, out RECT full);
                bmp = new Bitmap(Math.Max(1, full.Right - full.Left), Math.Max(1, full.Bottom - full.Top), PixelFormat.Format32bppArgb);
                bool ok;
                using (var g = Graphics.FromImage(bmp))
                {
                    var hdc = g.GetHdc();
                    ok = Native.PrintWindow(hwnd, hdc, 2);   // PW_RENDERFULLCONTENT: 가려진 창도
                    g.ReleaseHdc(hdc);
                }
                if (!ok)
                {
                    using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(full.Left, full.Top, 0, 0, bmp.Size);
                }
                // 그림자 테두리 잘라내기
                var crop = new Rectangle(r.Left - full.Left, r.Top - full.Top, width, height);
                crop.Intersect(new Rectangle(0, 0, bmp.Width, bmp.Height));
                if (crop.Width > 0 && crop.Height > 0 && crop.Size != bmp.Size)
                {
                    var c = bmp.Clone(crop, bmp.PixelFormat);
                    bmp.Dispose();
                    bmp = c;
                }
            }
            else
            {
                var b = Screen.PrimaryScreen.Bounds;
                bmp = new Bitmap(b.Width, b.Height, PixelFormat.Format32bppArgb);
                using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(b.Left, b.Top, 0, 0, b.Size);
            }
            using (bmp)
            {
                double scale = Math.Min(1.0, (double)maxDim / Math.Max(bmp.Width, bmp.Height));
                w = Math.Max(1, (int)(bmp.Width * scale)); h = Math.Max(1, (int)(bmp.Height * scale));
                using (var outBmp = new Bitmap(w, h))
                {
                    using (var g = Graphics.FromImage(outBmp))
                    {
                        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                        g.DrawImage(bmp, 0, 0, w, h);
                    }
                    using (var ms = new MemoryStream())
                    {
                        outBmp.Save(ms, ImageFormat.Png);
                        return Convert.ToBase64String(ms.ToArray());
                    }
                }
            }
        }
    }
}
