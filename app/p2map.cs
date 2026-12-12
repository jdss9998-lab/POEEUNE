using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
// 지도 자료 그림을 다듬어 그리는 부분. 게임 화면은 읽지 않음
public static class P2Map {
    static int[] Pixels(Bitmap b, out int w, out int h) {
        w = b.Width; h = b.Height; int[] a = new int[w * h];
        BitmapData d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        Marshal.Copy(d.Scan0, a, 0, a.Length); b.UnlockBits(d); return a;
    }
    // 자료 그림을 게임 위에 얹을 그림으로: 검은 바탕은 투명, 가는 선은 조금 굵게
    public static Bitmap Skin(Bitmap src, int size, bool solid) {
        int w, h; int[] a; using (Bitmap c = new Bitmap(src.Width, src.Height, PixelFormat.Format32bppArgb)) { using (Graphics g = Graphics.FromImage(c)) g.DrawImage(src, 0, 0, src.Width, src.Height); a = Pixels(c, out w, out h); }
        int[] o = new int[w * h]; bool thick = size < w * 0.95;
        for (int y = 5; y < h - 5; y++) for (int x = 5; x < w - 5; x++) { int i = y * w + x, r = (a[i] >> 16) & 255, g = (a[i] >> 8) & 255, b = a[i] & 255, m = Math.Max(r, Math.Max(g, b));
            if (thick && m < 90) foreach (int q in new int[] { i + 1, i + w }) { int r2 = (a[q] >> 16) & 255, g2 = (a[q] >> 8) & 255, b2 = a[q] & 255; if (g2 > 110 && Math.Min(r2, Math.Min(g2, b2)) > 80 || g2 > 150 && r2 < 90 && b2 < 90) { r = r2; g = g2; b = b2; m = Math.Max(r, Math.Max(g, b)); break; } }
            if (m < 24) { o[i] = solid ? unchecked((int)0xFF120F0C) : 0; continue; }
            bool gray = Math.Abs(r - g) < 30 && Math.Abs(g - b) < 30; if (gray && m > 60) { r = Math.Min(255, r + 30); g = Math.Min(255, (int)(g * 0.9) + 20); b = (int)(b * 0.72); }
            int al = solid ? 255 : Math.Min(255, 70 + m * 2); if (!gray && m < 140) al = Math.Max(al, 225); o[i] = (al << 24) | (r << 16) | (g << 8) | b; }
        using (Bitmap t = new Bitmap(w, h, PixelFormat.Format32bppArgb)) { BitmapData d = t.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb); Marshal.Copy(o, 0, d.Scan0, o.Length); t.UnlockBits(d);
            Bitmap z = new Bitmap(size, size, PixelFormat.Format32bppArgb); using (Graphics g = Graphics.FromImage(z)) { g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.HighQuality; g.DrawImage(t, new Rectangle(0, 0, size, size), 0, 0, w, h, GraphicsUnit.Pixel); } return z; }
    }
}
