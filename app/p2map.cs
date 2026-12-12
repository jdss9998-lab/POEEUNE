using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices; using System.Threading;
public static class P2Map {
    public static int[] Pixels(Bitmap b, out int w, out int h) {
        w = b.Width; h = b.Height; int[] a = new int[w * h];
        BitmapData d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        Marshal.Copy(d.Scan0, a, 0, a.Length); b.UnlockBits(d); return a;
    }
    // 미니맵의 벽 선 (옅은 보라색)
    public static bool[] Wall(int[] a, int w, int h) {
        bool[] m = new bool[w * h];
        for (int i = 0; i < a.Length; i++) { int r = (a[i] >> 16) & 255, g = (a[i] >> 8) & 255, b = a[i] & 255; m[i] = b >= 80 && b - r >= 16 && b - g >= 16 && Math.Abs(r - g) <= 10; }
        // 작은 얼룩 제거
        bool[] seen = new bool[w * h]; Stack<int> st = new Stack<int>(); List<int> comp = new List<int>();
        for (int i = 0; i < m.Length; i++) {
            if (!m[i] || seen[i]) continue; comp.Clear(); st.Push(i); seen[i] = true;
            while (st.Count > 0) { int p = st.Pop(); comp.Add(p); int x = p % w, y = p / w;
                for (int dy = -2; dy <= 2; dy++) for (int dx = -2; dx <= 2; dx++) { int X = x + dx, Y = y + dy; if (X < 0 || Y < 0 || X >= w || Y >= h) continue; int q = Y * w + X; if (m[q] && !seen[q]) { seen[q] = true; st.Push(q); } } }
            if (comp.Count < 25) foreach (int p in comp) m[p] = false;
        }
        return m;
    }
    // 화면 가운데 큰 지도의 벽 선 (반투명이라 주변보다 푸르스름하게 밝은 가는 선을 찾음)
    static bool Ridge(int[] a, int i, int p, int q) { int c = a[i], u = a[p], v = a[q]; int r = (c >> 16) & 255, g = (c >> 8) & 255, b = c & 255;
        int r1 = r - Math.Max((u >> 16) & 255, (v >> 16) & 255), g1 = g - Math.Max((u >> 8) & 255, (v >> 8) & 255), b1 = b - Math.Max(u & 255, v & 255);
        int r2 = r - (((u >> 16) & 255) + ((v >> 16) & 255)) / 2, g2 = g - (((u >> 8) & 255) + ((v >> 8) & 255)) / 2, b2 = b - ((u & 255) + (v & 255)) / 2;
        return b1 >= 14 && b2 >= 18 && r1 > 2 && b2 > r2 * 1.12 && b2 > g2 * 1.12 && Math.Abs(r2 - g2) <= 12; }
    public static bool[] WallBig(int[] a, int w, int h, int minLen) {
        bool[] m = new bool[w * h]; const int D = 4;
        for (int y = D; y < h - D; y++) for (int x = D; x < w - D; x++) { int i = y * w + x; m[i] = Ridge(a, i, i - D, i + D) || Ridge(a, i, i - D * w, i + D * w) || Ridge(a, i, i - 3 * w - 3, i + 3 * w + 3) || Ridge(a, i, i - 3 * w + 3, i + 3 * w - 3); }
        bool[] seen = new bool[w * h]; Stack<int> st = new Stack<int>(); List<int> comp = new List<int>();
        // 1픽셀로 이어진 선만 (자잘한 무늬는 끊어짐)
        for (int i = 0; i < m.Length; i++) { if (!m[i] || seen[i]) continue; comp.Clear(); st.Push(i); seen[i] = true; int x0 = w, x1 = 0, y0 = h, y1 = 0;
            while (st.Count > 0) { int p = st.Pop(); comp.Add(p); int x = p % w, y = p / w; x0 = Math.Min(x0, x); x1 = Math.Max(x1, x); y0 = Math.Min(y0, y); y1 = Math.Max(y1, y);
                for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) { int X = x + dx, Y = y + dy; if (X < 0 || Y < 0 || X >= w || Y >= h) continue; int q = Y * w + X; if (m[q] && !seen[q]) { seen[q] = true; st.Push(q); } } }
            if (Math.Max(x1 - x0, y1 - y0) < minLen) foreach (int p in comp) m[p] = false; }
        return m;
    }
    // 자료 그림의 선 (흰색/회색/초록, 주황 바탕 위의 밝은 선). 아이콘 네모는 통째로 제외
    static int Box(int c) { int r = (c >> 16) & 255, g = (c >> 8) & 255, b = c & 255; if (r > 28 && r < 80 && b > 28 && b < 82 && g < 26) return 1; if (r > 30 && r < 80 && g > 28 && g < 75 && b < 22 && Math.Abs(r - g) < 22) return 2; if (g > 45 && g < 105 && r < 45 && b > 8 && b < 60 && g - r > 25) return 3; if (r > 40 && r < 62 && Math.Abs(r - g) < 6 && Math.Abs(g - b) < 6) return 4; return 0; }
    public static bool[] RefWall(int[] a, int w, int h) {
        bool[] m = new bool[w * h];
        for (int i = 0; i < a.Length; i++) { int r = (a[i] >> 16) & 255, g = (a[i] >> 8) & 255, b = a[i] & 255;
            int x = i % w, y = i / w; if (x < 6 || y < 6 || x >= w - 6 || y >= h - 6) continue;
            m[i] = (Math.Abs(r - g) < 30 && Math.Abs(g - b) < 30 && g > 90) || (g > 120 && r < 90 && b < 90) || (r > 190 && g > 135 && b > 70); }
        bool[] seen = new bool[w * h]; Stack<int> st = new Stack<int>();
        for (int i = 0; i < a.Length; i++) { int k = Box(a[i]); if (k == 0 || seen[i]) continue; int n = 0, x0 = w, x1 = 0, y0 = h, y1 = 0; st.Push(i); seen[i] = true;
            while (st.Count > 0) { int p = st.Pop(); int x = p % w, y = p / w; n++; x0 = Math.Min(x0, x); x1 = Math.Max(x1, x); y0 = Math.Min(y0, y); y1 = Math.Max(y1, y);
                for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) { int X = x + dx, Y = y + dy; if (X < 0 || Y < 0 || X >= w || Y >= h) continue; int q = Y * w + X; if (!seen[q] && Box(a[q]) == k) { seen[q] = true; st.Push(q); } } }
            int bw = x1 - x0 + 1, bh = y1 - y0 + 1; if (bw < 18 || bh < 18 || bw > 75 || bh > 75 || n < bw * bh * 0.2) continue;
            for (int y = Math.Max(0, y0 - 5); y <= Math.Min(h - 1, y1 + 5); y++) for (int x = Math.Max(0, x0 - 5); x <= Math.Min(w - 1, x1 + 5); x++) m[y * w + x] = false; }
        return m;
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
    public static float[] Dist(bool[] m, int w, int h, float cap) {
        float[] d = new float[w * h]; for (int i = 0; i < d.Length; i++) d[i] = m[i] ? 0 : cap;
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { int i = y * w + x; if (x > 0) d[i] = Math.Min(d[i], d[i - 1] + 1); if (y > 0) { d[i] = Math.Min(d[i], d[i - w] + 1); if (x > 0) d[i] = Math.Min(d[i], d[i - w - 1] + 1.414f); if (x < w - 1) d[i] = Math.Min(d[i], d[i - w + 1] + 1.414f); } }
        for (int y = h - 1; y >= 0; y--) for (int x = w - 1; x >= 0; x--) { int i = y * w + x; if (x < w - 1) d[i] = Math.Min(d[i], d[i + 1] + 1); if (y < h - 1) { d[i] = Math.Min(d[i], d[i + w] + 1); if (x > 0) d[i] = Math.Min(d[i], d[i + w - 1] + 1.414f); if (x < w - 1) d[i] = Math.Min(d[i], d[i + w + 1] + 1.414f); } }
        return d;
    }
}
// 미니맵 / 큰 지도를 이어 붙여 지금까지 본 지형을 만듦 (화면 그림만 사용). 두 지도는 배율이 같음
public class P2Track {
    public const int C = 157;               // 미니맵 안 내 캐릭터 자리 (1080p 기준)
    public Dictionary<long, int> Pts = new Dictionary<long, int>();
    public List<Point> Path = new List<Point>(); public Dictionary<long, int> First = new Dictionary<long, int>(); List<bool> bigs = new List<bool>();
    // 같은 자리에서 거듭 본 선만: 그 자리가 화면에 있던 횟수 가운데 실제로 선이 보인 비율 (바닥 무늬는 걸을 때마다 자리가 바뀌어 떨어짐)
    public List<Point> Firm() { List<Point> r = new List<Point>(); int n = Path.Count; if (n < 4) return r;
        foreach (KeyValuePair<long, int> kv in Pts) { int x = KX(kv.Key), y = KY(kv.Key), hit = 0, f = n; for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) { int v; long q = K(x + dx, y + dy); if (Pts.TryGetValue(q, out v)) { hit = Math.Max(hit, v); int f2; if (First.TryGetValue(q, out f2)) f = Math.Min(f, f2); } }
            if (hit < (n < 8 ? 2 : 3)) continue; int vis = 0; for (int i = f; i < n; i++) { bool bg = i < bigs.Count && bigs[i]; if (Math.Abs(Path[i].X - x) < (bg ? 480 : 125) && Math.Abs(Path[i].Y - y) < (bg ? 370 : 125)) vis++; }
            if (hit >= vis * 0.4) r.Add(new Point(x, y)); } return r; }
    public int X, Y, Frames, Lost; public bool Has, Big; public double Last; int vx = 99999, vy;
    public bool HasAnchor; public int AX, AY; public List<int[]> Gates = new List<int[]>();   // 본 문들: x, y, 횟수
    public void Gate(int x, int y) { foreach (int[] g in Gates) if (Math.Abs(g[0] - x) <= 5 && Math.Abs(g[1] - y) <= 5) { g[2]++; return; } if (Gates.Count < 60) Gates.Add(new int[] { x, y, 1 }); }
    static long K(int x, int y) { return (x + 100000) * 1048576L + (y + 100000); }
    static int KX(long k) { return (int)(k / 1048576L) - 100000; } static int KY(long k) { return (int)(k % 1048576L) - 100000; }
    public static List<Point> Mini(Bitmap b) { int w, h; int[] a = P2Map.Pixels(b, out w, out h); bool[] m = P2Map.Wall(a, w, h); List<Point> o = new List<Point>(); for (int y = 22; y < 290; y++) for (int x = 22; x < 290; x++) if (m[y * w + x]) o.Add(new Point(x - C, y - C)); return o; }
    // b: 내 캐릭터가 한가운데인 그림
    public static List<Point> Large(Bitmap b) { int w, h; int[] a = P2Map.Pixels(b, out w, out h); bool[] m = P2Map.WallBig(a, w, h, 24); List<Point> o = new List<Point>(); for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) if (m[y * w + x]) o.Add(new Point(x - w / 2, y - h / 2)); return o; }
    static List<Point> Thin(List<Point> l, int n) { List<Point> r = new List<Point>(); int st = Math.Max(1, l.Count / n); for (int i = 0; i < l.Count; i += st) r.Add(l[i]); return r; }
    // (cx,cy) 둘레 half 안의 점을 r 만큼 부풀린 격자
    static bool[] Grid(IEnumerable<Point> p, int cx, int cy, int half, int r, List<Point> keep) { int n = 2 * half + 1; bool[] g = new bool[n * n]; foreach (Point q in p) { int x = q.X - cx + half, y = q.Y - cy + half; if (x < r || y < r || x >= n - r || y >= n - r) continue; if (keep != null) keep.Add(q); for (int dy = -r; dy <= r; dy++) for (int dx = -r; dx <= r; dx++) g[(y + dy) * n + x + dx] = true; } return g; }
    IEnumerable<Point> All() { foreach (KeyValuePair<long, int> kv in Pts) yield return new Point(KX(kv.Key), KY(kv.Key)); }
    static double Frac(List<Point> o, int dx, int dy, bool[] g, int half) { int n = 2 * half + 1, hit = 0; foreach (Point p in o) { int x = p.X + dx + half, y = p.Y + dy + half; if (x >= 0 && y >= 0 && x < n && y < n && g[y * n + x]) hit++; } return (double)hit / o.Count; }
    // 결과: 0 선 없음, 1 이어 붙임, 2 자리 잃음
    public int Add(Bitmap b) { return Add(Mini(b), false); }
    bool redo;
    // 저장해 둔 내 지도: 문, 입구, 걸은 자리, 벽 선
    public bool FromOwn; HashSet<long> borrowed = new HashSet<long>();
    public void Save(string file) { List<long> keep = new List<long>(); bool few = Path.Count < 4; HashSet<long> firm = null; if (!few) { firm = new HashSet<long>(); foreach (Point p in Firm()) firm.Add(K(p.X, p.Y)); }
        foreach (KeyValuePair<long, int> kv in Pts) if (!borrowed.Contains(kv.Key) && (few || firm.Contains(kv.Key))) keep.Add(kv.Key); if (keep.Count < 150) return;
        string tmp = file + ".tmp"; using (System.IO.FileStream fs = System.IO.File.Create(tmp)) using (System.IO.Compression.GZipStream z = new System.IO.Compression.GZipStream(fs, System.IO.Compression.CompressionMode.Compress)) using (System.IO.BinaryWriter w = new System.IO.BinaryWriter(z)) {
            w.Write(1); w.Write(HasAnchor); w.Write(AX); w.Write(AY); w.Write(X); w.Write(Y); w.Write(Path.Count); foreach (Point p in Path) { w.Write(p.X); w.Write(p.Y); } w.Write(Gates.Count); foreach (int[] g in Gates) { w.Write(g[0]); w.Write(g[1]); w.Write(g[2]); } w.Write(keep.Count); foreach (long q in keep) w.Write(q); }
        if (System.IO.File.Exists(file)) System.IO.File.Delete(file); System.IO.File.Move(tmp, file); }
    public static P2Track Open(string file) { P2Track t = new P2Track(); using (System.IO.FileStream fs = System.IO.File.OpenRead(file)) using (System.IO.Compression.GZipStream z = new System.IO.Compression.GZipStream(fs, System.IO.Compression.CompressionMode.Decompress)) using (System.IO.BinaryReader r = new System.IO.BinaryReader(z)) {
            if (r.ReadInt32() != 1) return null; t.HasAnchor = r.ReadBoolean(); t.AX = r.ReadInt32(); t.AY = r.ReadInt32(); t.X = r.ReadInt32(); t.Y = r.ReadInt32(); int n = r.ReadInt32(); for (int i = 0; i < n; i++) { t.Path.Add(new Point(r.ReadInt32(), r.ReadInt32())); t.bigs.Add(true); } n = r.ReadInt32(); for (int i = 0; i < n; i++) t.Gates.Add(new int[] { r.ReadInt32(), r.ReadInt32(), r.ReadInt32() }); n = r.ReadInt32(); for (int i = 0; i < n; i++) { long k = r.ReadInt64(); t.Pts[k] = 1000; t.First[k] = 0; } }
        t.Has = true; t.Frames = 9; t.FromOwn = true; return t; }
    // 다른 때 다닌 같은 지역 지도와 겹치는지: 크기가 같으므로 위치만 찾음. 결과: 점수, dx, dy
    public double[] Overlap(P2Track o) { List<Point> l = new List<Point>(), m = new List<Point>(); foreach (Point p in All()) l.Add(p); foreach (Point p in o.All()) m.Add(p); if (l.Count < 600 || m.Count < 600) return new double[] { 0, 0, 0 };
        Rectangle a = Box(l), b = Box(m); List<Point> sub = Thin(l, 300); double best = 0; int bx = 0, by = 0; const int G = 4; int gw = b.Width / G + 8, gh = b.Height / G + 8; bool[] g = new bool[gw * gh]; foreach (Point p in m) { int x = (p.X - b.X) / G + 3, y = (p.Y - b.Y) / G + 3; for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) g[(y + dy) * gw + x + dx] = true; }
        for (int dy = b.Top - a.Bottom + a.Height / 3; dy <= b.Bottom - a.Top - a.Height / 3; dy += G) for (int dx = b.Left - a.Right + a.Width / 3; dx <= b.Right - a.Left - a.Width / 3; dx += G) { int hit = 0, left = sub.Count; foreach (Point p in sub) { int x = (p.X + dx - b.X) / G + 3, y = (p.Y + dy - b.Y) / G + 3; left--; if (x >= 0 && y >= 0 && x < gw && y < gh && g[y * gw + x]) hit++; else if (hit + left < best * sub.Count) break; } double v = (double)hit / sub.Count; if (v > best) { best = v; bx = dx; by = dy; } }
        if (best < 0.5) return new double[] { best, bx, by };
        // 가늘게 다시: 3픽셀 안에서만 겹침으로 침
        HashSet<long> fine = new HashSet<long>(); foreach (Point p in m) for (int dy = -2; dy <= 2; dy++) for (int dx = -2; dx <= 2; dx++) fine.Add(K(p.X + dx, p.Y + dy)); double f = 0; int fx = bx, fy = by; for (int dy = by - 5; dy <= by + 5; dy++) for (int dx = bx - 5; dx <= bx + 5; dx++) { int hit = 0; foreach (Point p in sub) if (fine.Contains(K(p.X + dx, p.Y + dy))) hit++; double v = (double)hit / sub.Count; if (v > f) { f = v; fx = dx; fy = dy; } } return new double[] { f, fx, fy }; }
    static Rectangle Box(List<Point> l) { int x0 = 999999, y0 = 999999, x1 = -999999, y1 = -999999; foreach (Point p in l) { x0 = Math.Min(x0, p.X); x1 = Math.Max(x1, p.X); y0 = Math.Min(y0, p.Y); y1 = Math.Max(y1, p.Y); } return new Rectangle(x0, y0, x1 - x0 + 1, y1 - y0 + 1); }
    public void Borrow(P2Track o, int dx, int dy) { foreach (Point p in o.All()) { long k = K(p.X - dx, p.Y - dy); if (!Pts.ContainsKey(k)) { Pts[k] = 1000; First[k] = 0; borrowed.Add(k); } } List<Point> op = new List<Point>(); foreach (Point p in o.Path) op.Add(new Point(p.X - dx, p.Y - dy)); Path.InsertRange(0, op); for (int i = 0; i < op.Count; i++) bigs.Insert(0, true); foreach (int[] g in o.Gates) Gates.Add(new int[] { g[0] - dx, g[1] - dy, Math.Max(2, g[2]) }); if (!HasAnchor && o.HasAnchor) { HasAnchor = true; AX = o.AX - dx; AY = o.AY - dy; } FromOwn = true; }
    public int Add(List<Point> o, bool big) {
        if (o.Count < (big ? 200 : 60)) return 0;
        if (Has && Frames <= 2 && Lost >= 6) { Has = false; HasAnchor = false; Pts.Clear(); Path.Clear(); First.Clear(); bigs.Clear(); Frames = 0; Lost = 0; vx = 99999; }
        Big = big; int wx = big ? 490 : 134, wy = big ? 390 : 134; List<Point> sub = Thin(o, big ? 400 : 220);
        if (Has) {
            int R = Math.Min(170, 60 + Lost * 25), half = Math.Max(wx, wy) + R + 8; List<Point> near = new List<Point>(); bool[] gm = Grid(All(), X, Y, half, 2, near), go = Grid(o, 0, 0, half, 2, null); if (big && o.Count < near.Count * 0.12) return 0; List<Point> ms = Thin(near, big ? 400 : 220);
            double best = -1; int bx = 0, by = 0; bool useB = false;
            for (int dy = -R; dy <= R; dy += 3) for (int dx = -R; dx <= R; dx += 3) {
                double v = Frac(sub, dx, dy, gm, half); int hit = 0, n = 0, N = 2 * half + 1; foreach (Point p in ms) { int px = p.X - X - dx, py = p.Y - Y - dy; if (px < -wx + 2 || py < -wy + 2 || px > wx - 4 || py > wy - 4) continue; n++; if (go[(py + half) * N + px + half]) hit++; }
                double v2 = n >= 40 && n >= ms.Count * 0.3 ? (double)hit / n : 0; bool ub = v2 > v; if (ub) v = v2; v -= 0.0004 * (Math.Abs(dx) + Math.Abs(dy)); if (v > best) { best = v; bx = dx; by = dy; useB = ub; } }
            bool[] fm = Grid(All(), X, Y, half, 0, null), fo = Grid(o, 0, 0, half, 0, null); List<Point> rel = new List<Point>(); foreach (Point p in ms) rel.Add(new Point(p.X - X, p.Y - Y));
            double bf = -1; int fx = bx, fy = by; for (int dy = by - 4; dy <= by + 4; dy++) for (int dx = bx - 4; dx <= bx + 4; dx++) { double v = useB ? Frac(rel, -dx, -dy, fo, half) : Frac(sub, dx, dy, fm, half); if (v > bf) { bf = v; fx = dx; fy = dy; } }
            Last = best; double need = big ? 0.5 : 0.6;
            if (best < need) { Lost++; if (big ? Lost > 2 && Lost % 5 != 0 : Lost < 3 || Lost % 4 != 3) return 2; int sr = big ? 300 : 78, gapc = big ? 260 : 90, stp = big ? 6 : 4, rd = big ? 3 : 2;
                double gb = 0; int gx = 0, gy = 0; List<Point> cand = new List<Point>(); foreach (Point p in Path) { bool far = true; foreach (Point q in cand) if (Math.Abs(q.X - p.X) + Math.Abs(q.Y - p.Y) < gapc) { far = false; break; } if (far) cand.Add(p); }
                int h2 = Math.Max(wx, wy) + sr + 8; foreach (Point c0 in cand) { bool[] g2 = Grid(All(), c0.X, c0.Y, h2, rd, null); for (int dy = -sr; dy <= sr; dy += stp) for (int dx = -sr; dx <= sr; dx += stp) { double v = Frac(sub, dx, dy, g2, h2); if (v > gb) { gb = v; gx = c0.X + dx; gy = c0.Y + dy; } } }
                if (gb < need + 0.05) return 2; X = gx; Y = gy; Lost = 0; if (redo) return 2; redo = true; try { return Add(o, big); } finally { redo = false; } }
            X += fx; Y += fy; Lost = 0;
        } else { X = 0; Y = 0; Has = true; }
        Put(o); return 1;
    }
    void Put(List<Point> o) {
        Frames++; if (Math.Abs(X - vx) + Math.Abs(Y - vy) < 7) return; vx = X; vy = Y;   // 서 있을 때 배경 무늬가 쌓이지 않게
        foreach (Point p in o) { long k = K(p.X + X, p.Y + Y); int v; if (!Pts.TryGetValue(k, out v)) First[k] = Path.Count; Pts[k] = v + 1; }
        Path.Add(new Point(X, Y)); bigs.Add(Big);
    }
    // 여러 번 같은 자리에서 본 선만 (1픽셀 흔들림 허용)
    public List<Point> Solid() { List<Point> r = new List<Point>(); foreach (KeyValuePair<long, int> kv in Pts) { int x = KX(kv.Key), y = KY(kv.Key); if (Path.Count < 3) { r.Add(new Point(x, y)); continue; } int s = 0, v; for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) if (Pts.TryGetValue(K(x + dx, y + dy), out v)) s = Math.Max(s, v); if (s >= 2) r.Add(new Point(x, y)); } return r; }
    // 주황 문(출입구) 표시 찾기: 미니맵 안 좌표(캐릭터 기준)
    public static Point[] Doors(Bitmap b) { return Doors(b, C, C); }
    public static Point[] Doors(Bitmap b, int CX, int CY) {
        int w, h; int[] a = P2Map.Pixels(b, out w, out h); bool[] m = new bool[w * h]; for (int i = 0; i < a.Length; i++) { int r = (a[i] >> 16) & 255, g = (a[i] >> 8) & 255, bl = a[i] & 255; m[i] = r > 170 && g > 45 && g < 130 && bl < 80 && r - g > 80; }
        List<Point> res = new List<Point>(); bool[] seen = new bool[w * h]; Stack<int> st = new Stack<int>();
        for (int i = 0; i < m.Length; i++) { if (!m[i] || seen[i]) continue; int n = 0, sx = 0, sy = 0, x0 = w, x1 = 0, y0 = h, y1 = 0; st.Push(i); seen[i] = true;
            while (st.Count > 0) { int p = st.Pop(); int x = p % w, y = p / w; n++; sx += x; sy += y; x0 = Math.Min(x0, x); x1 = Math.Max(x1, x); y0 = Math.Min(y0, y); y1 = Math.Max(y1, y);
                for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) { int X = x + dx, Y = y + dy; if (X < 0 || Y < 0 || X >= w || Y >= h) continue; int q = Y * w + X; if (m[q] && !seen[q]) { seen[q] = true; st.Push(q); } } }
            if (n >= 35 && x1 - x0 >= 5 && x1 - x0 <= 16 && y1 - y0 >= 7 && y1 - y0 <= 18) res.Add(new Point(sx / n - CX, sy / n - CY)); }
        return res.ToArray();
    }
    public Bitmap Render() { List<Point> l = Solid(); int x0 = 99999, y0 = 99999, x1 = -99999, y1 = -99999; foreach (Point p in l) { x0 = Math.Min(x0, p.X); x1 = Math.Max(x1, p.X); y0 = Math.Min(y0, p.Y); y1 = Math.Max(y1, p.Y); }
        Bitmap b = new Bitmap(x1 - x0 + 21, y1 - y0 + 21); using (Graphics g = Graphics.FromImage(b)) { g.Clear(Color.Black); for (int i = 1; i < Path.Count; i++) g.DrawLine(Pens.DarkOrange, Path[i - 1].X - x0 + 10, Path[i - 1].Y - y0 + 10, Path[i].X - x0 + 10, Path[i].Y - y0 + 10); if (HasAnchor) g.FillRectangle(Brushes.Magenta, AX - x0 + 6, AY - y0 + 6, 9, 9); }
        foreach (Point p in l) b.SetPixel(p.X - x0 + 10, p.Y - y0 + 10, Color.White); return b; }
}
// 버전 그림 하나
public class P2Ref {
    public string Name; public int W, H; public float[] DT; public List<Point> Pts = new List<Point>(); public List<Point> Ent = new List<Point>(); public bool Full; public int X0 = 9999, Y0 = 9999, X1, Y1;
    public P2Ref(string name, Bitmap b) {
        Name = name; int[] a = P2Map.Pixels(b, out W, out H); bool[] m = P2Map.RefWall(a, W, H); DT = P2Map.Dist(m, W, H, 60);
        int c = a[W / 2 + 1 * W]; Full = !(((c >> 16) & 255) > 170 && (c & 255) > 170);   // 흰 테두리 = 입구 부분 그림, 나머지는 지역 전체 그림
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) if (m[y * W + x]) { Pts.Add(new Point(x, y)); X0 = Math.Min(X0, x); X1 = Math.Max(X1, x); Y0 = Math.Min(Y0, y); Y1 = Math.Max(Y1, y); }
        // 입구 표시: 점이 없는 보라 네모
        bool[] seen = new bool[W * H]; Stack<int> st = new Stack<int>();
        for (int i = 0; i < a.Length; i++) { if (seen[i] || !Purple(a[i])) continue; int n = 0, x0 = W, x1 = 0, y0 = H, y1 = 0; st.Push(i); seen[i] = true;
            while (st.Count > 0) { int p = st.Pop(); int x = p % W, y = p / W; n++; x0 = Math.Min(x0, x); x1 = Math.Max(x1, x); y0 = Math.Min(y0, y); y1 = Math.Max(y1, y);
                if (x > 0 && !seen[p - 1] && Purple(a[p - 1])) { seen[p - 1] = true; st.Push(p - 1); } if (x < W - 1 && !seen[p + 1] && Purple(a[p + 1])) { seen[p + 1] = true; st.Push(p + 1); }
                if (y > 0 && !seen[p - W] && Purple(a[p - W])) { seen[p - W] = true; st.Push(p - W); } if (y < H - 1 && !seen[p + W] && Purple(a[p + W])) { seen[p + W] = true; st.Push(p + W); } }
            int bw = x1 - x0 + 1, bh = y1 - y0 + 1; if (bw < 14 || bh < 14 || bw > 70 || bh > 70 || n < bw * bh * 0.7) continue; bool plain = true; for (int y = y0 + bh / 4; y <= y1 - bh / 4 && plain; y++) for (int x = x0 + bw / 4; x <= x1 - bw / 4; x++) if (!Purple(a[y * W + x])) { plain = false; break; } if (plain) Ent.Add(new Point((x0 + x1) / 2, (y0 + y1) / 2)); }
    }
    static bool Purple(int c) { int r = (c >> 16) & 255, g = (c >> 8) & 255, b = c & 255; return r > 30 && r < 75 && b > 30 && b < 80 && g < 22; }
}
public class P2Judge {
    // obs: 입구 기준 좌표. path: 걸은 길(입구 기준). 결과: 점수, 배율, 입구 위치
    public static double[] Score(P2Ref r, float[] ox, float[] oy, Point[] path, double sMin, double sMax, int jit) {
        double best = -1, bs = 0, bx = 0, by = 0, b1 = 0, b2 = 0; int n = ox.Length; if (n == 0) return new double[] { 0, 0, 0, 0, 0, 0 };
        foreach (Point e in r.Ent) for (double s = sMin; s <= sMax; s *= 1.06) {
            float tol = (float)(5 * s + 2);
            for (int jy = -jit; jy <= jit; jy += 4) for (int jx = -jit; jx <= jit; jx += 4) {
                double v = 0; int inn = 0;
                for (int i = 0; i < n; i++) { int X = (int)(e.X + jx + ox[i] * s), Y = (int)(e.Y + jy + oy[i] * s); bool inside = X >= r.X0 - 3 && Y >= r.Y0 - 3 && X <= r.X1 + 3 && Y <= r.Y1 + 3; if (!inside) { if (r.Full) inn++; continue; } inn++; float d = r.DT[Y * r.W + X]; if (d < tol) v += 1 - d / tol; }
                if (inn < n * 0.25 || inn < 30) continue; v /= inn; if (v * 0.6 + 0.4 <= best) continue;
                // 반대 방향: 이미 걸어 본 곳 근처의 그림 선이 실제로도 있는지
                double q = 0; int qn = 0; Dictionary<int, bool> occ = new Dictionary<int, bool>(); int cell = (int)Math.Max(3, tol);
                for (int i = 0; i < n; i++) { int X = (int)(e.X + jx + ox[i] * s) / cell, Y = (int)(e.Y + jy + oy[i] * s) / cell; for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) occ[(Y + dy + 1000) * 10000 + X + dx + 1000] = true; }
                double rr = 55 * s; rr *= rr;
                for (int i = 0; i < r.Pts.Count; i += 6) { Point p = r.Pts[i]; bool near = false; foreach (Point w in path) { double ddx = e.X + jx + w.X * s - p.X, ddy = (e.Y + jy + w.Y * s - p.Y); if (ddx * ddx + ddy * ddy < rr) { near = true; break; } } if (!near) continue; qn++; if (occ.ContainsKey((p.Y / cell + 1000) * 10000 + p.X / cell + 1000)) q++; }
                if (qn < 8) continue; q /= qn; double t = v * 0.6 + q * 0.4; if (t > best) { best = t; bs = s; bx = e.X + jx; by = e.Y + jy; b1 = v; b2 = q; }
            }
        }
        return new double[] { Math.Max(0, best), bs, bx, by, b1, b2 };
    }
    public static void Obs(P2Track t, int max, out float[] ox, out float[] oy, out Point[] path) {
        List<Point> l = new List<Point>(); foreach (Point p in t.Solid()) l.Add(new Point(p.X - t.AX, p.Y - t.AY));
        int st = Math.Max(1, l.Count / max); int n = 0; for (int i = 0; i < l.Count; i += st) n++; ox = new float[n]; oy = new float[n]; n = 0; for (int i = 0; i < l.Count; i += st) { ox[n] = l[i].X; oy[n] = l[i].Y; n++; }
        path = new Point[t.Path.Count]; for (int i = 0; i < path.Length; i++) path[i] = new Point(t.Path[i].X - t.AX, t.Path[i].Y - t.AY);
    }
}
// 게임이 앞에 떠 있을 때 화면의 미니맵 부분만 보고, 지금 지역이 어느 버전인지 알아냄 (따로 도는 작업)
public class P2Live {
    Thread th; volatile bool stop; readonly object lk = new object(); Rectangle rect; volatile bool front; DateTime wait = DateTime.MinValue;
    string key = ""; List<P2Ref> refs = new List<P2Ref>(); string[] pnames; byte[][] pdata; Dictionary<string, P2Track> tracks = new Dictionary<string, P2Track>(); P2Track tr; Dictionary<string, double> ema = new Dictionary<string, double>(); Dictionary<string, double[]> fit = new Dictionary<string, double[]>(); int judged; string cand = ""; int same;
    public volatile int Ver; public volatile string Decided = ""; public volatile string Key = ""; public string Err = "";
    public int PX, PY, Frames; public bool Anchor, Located;
    public void Start() { if (th != null) return; th = new Thread(Loop); th.IsBackground = true; th.Priority = ThreadPriority.BelowNormal; th.Start(); }
    public void Stop() { stop = true; }
    public void Screen(bool f, int x, int y, int w, int h, Rectangle[] own) { rect = new Rectangle(x, y, w, h); mask = own; front = f; }
    volatile Rectangle[] mask;
    public void SetZone(string k, string[] names, byte[][] data) { lock (lk) { if (k == key) return; key = k; pnames = names; pdata = data; refs.Clear(); ema.Clear(); fit.Clear(); judged = 0; judgedAt = -1; cand = ""; same = 0; Decided = ""; Key = k; Located = false; MineReady = false; mineAt = -1; wait = DateTime.Now.AddSeconds(1.2);
        if (!tracks.TryGetValue(k, out tr)) { if (tracks.Count > 12) tracks.Clear(); tr = null; ownNames.Clear(); tried.Clear(); string f0 = OwnFile(k); try { if (f0 != "" && System.IO.File.Exists(f0)) tr = P2Track.Open(f0); } catch { tr = null; } if (tr == null) tr = new P2Track(); tracks[k] = tr; } Anchor = tr.HasAnchor; Frames = tr.Frames; Ver++; } }
    // GGG 규정: 화면 읽기는 사용자가 직접 키를 누를 때마다 한 번만. 그래서 스스로 화면을 읽는 일은 없고, Shot() 한 번에 딱 한 장만 읽음
    // 내가 다닌 지도 (이 PC 안에만 저장)
    public string Dir = ""; HashSet<string> tried = new HashSet<string>(); List<string> ownNames = new List<string>();
    string OwnFile(string k) { if (string.IsNullOrEmpty(Dir)) return ""; string[] p = k.Split('|'); return p.Length == 2 && p[1] != "" ? System.IO.Path.Combine(Dir, p[0].ToUpper() + "~" + p[1] + ".p2m") : ""; }
    public bool FromOwn { get { P2Track t = tr; return t != null && t.FromOwn; } } public string OwnLog = "";
    void StepOwn() { string f = OwnFile(key); if (f == "" || tr == null) return; System.IO.Directory.CreateDirectory(Dir);
        if (!tr.FromOwn && tr.Pts.Count >= 600) { double b1 = 0, b2 = 0; double[] bq = null; P2Track bo = null; OwnLog = ""; foreach (string q in System.IO.Directory.GetFiles(Dir, key.Split('|')[0].ToUpper() + "~*.p2m")) { if (string.Equals(q, f, StringComparison.OrdinalIgnoreCase)) continue; P2Track o; try { o = P2Track.Open(q); } catch { continue; } if (o == null) continue; double[] v = tr.Overlap(o); OwnLog += System.IO.Path.GetFileNameWithoutExtension(q) + "=" + v[0].ToString("0.00") + " "; if (v[0] > b1) { b2 = b1; b1 = v[0]; bq = v; bo = o; } else if (v[0] > b2) b2 = v[0]; }
            if (bo != null && b1 >= 0.8) tr.Borrow(bo, (int)bq[1], (int)bq[2]); }
        tr.Save(f); }
    volatile int shots; public volatile int ShotDone; public volatile string ShotMsg = "";
    public void Shot() { shots = 1; }
    void Loop() { while (!stop) { Thread.Sleep(60); if (shots == 0) continue; shots = 0; try {
        if (!front) ShotMsg = "game"; else if (pnames == null) ShotMsg = "nodata";
        else { int v0 = Seen; using (Bitmap full = Grab()) { int r; using (Bitmap m = Part(full, true)) r = Feed(m, false); if (r == 0) using (Bitmap m = Part(full, false)) r = Feed(m, true); ShotMsg = r == 0 ? "nomap" : r == 2 ? "lost" : Decided != "" && Kids(Decided).Count == 0 ? "match" : "added"; if (r == 1) { bool was = FromOwn; lock (lk) StepOwn(); if (FromOwn && ShotMsg == "added") ShotMsg = was ? "own" : "ownnew"; } } StepMine(); } }
        catch (Exception e) { Err = e.Message; ShotMsg = "err"; } ShotDone++; Ver++; } }
    Bitmap Grab() { Bitmap b = new Bitmap(rect.Width, rect.Height, PixelFormat.Format32bppArgb); using (Graphics g = Graphics.FromImage(b)) { g.CopyFromScreen(rect.X, rect.Y, 0, 0, rect.Size); Rectangle[] ms = mask; if (ms != null) foreach (Rectangle r in ms) g.FillRectangle(Brushes.Black, r.X - rect.X - 3, r.Y - rect.Y - 3, r.Width + 6, r.Height + 6); } return b; }
    // 1080p 기준 크기로 맞춘 부분 그림. mini: 오른쪽 위 300x300, 아니면 내 캐릭터 둘레 1000x760
    public static Bitmap Part(Bitmap full, bool mini) { double k = full.Height / 1080.0; int w = mini ? 300 : 1000, h = mini ? 300 : 760, sw = (int)Math.Round(w * k), sh = (int)Math.Round(h * k); int x = mini ? full.Width - sw : full.Width / 2 - sw / 2, y = mini ? 0 : (int)Math.Round(519 * k) - sh / 2;
        Bitmap b = new Bitmap(w, h, PixelFormat.Format32bppArgb); using (Graphics g = Graphics.FromImage(b)) { if (sw != w) g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBilinear; g.DrawImage(full, new Rectangle(0, 0, w, h), x, y, sw, sh, GraphicsUnit.Pixel); } return b; }
    public int Feed(Bitmap b, bool big) { lock (lk) {
        if (tr == null || pnames == null) return 0;
        int r = tr.Add(big ? P2Track.Large(b) : P2Track.Mini(b), big); Last = r; LastScore = tr.Last; if (r != 1) { if (r == 2 && tr.Lost > 2 && Located) { Located = false; Ver++; } return r; }
        // 지역에 막 들어왔을 때 바로 옆의 주황 문 = 입구
        Point[] ds = big ? P2Track.Doors(b, b.Width / 2, b.Height / 2) : P2Track.Doors(b); foreach (Point d in ds) if (big || Math.Abs(d.X) < 108 && Math.Abs(d.Y) < 108) tr.Gate(tr.X + d.X, tr.Y + d.Y);
        if (!tr.HasAnchor && Fresh && tr.Path.Count <= 4) { double bd = 110 * 110; foreach (Point d in ds) { double q = d.X * d.X + d.Y * d.Y; if (q < bd) { bd = q; tr.HasAnchor = true; tr.AX = tr.X + d.X; tr.AY = tr.Y + d.Y; } } }
        if (!tr.HasAnchor && tr.Path.Count >= 3 && tr.Path.Count % 3 == 0 && judgedAt != tr.Path.Count) { judgedAt = tr.Path.Count; FindGate(); }
        bool moved = PX != tr.X - tr.AX || PY != tr.Y - tr.AY || !Located; PX = tr.X - tr.AX; PY = tr.Y - tr.AY; Anchor = tr.HasAnchor; Located = true; Frames = tr.Frames; if (moved) Ver++;
        bool due = judgedAt != tr.Path.Count && (same < 6 ? (tr.Path.Count <= 10 || tr.Path.Count % 4 == 0) : tr.Path.Count % 8 == 0); if (tr.HasAnchor && due) { judgedAt = tr.Path.Count; Judge(); }
        return r; } }
    public bool Fresh = true;   // 지역에 방금 들어옴 (패널을 중간에 켠 것이 아님)
    public string GateLog = "";
    // 입구를 모를 때: 지도에 보이는 문마다 입구라고 치고 맞춰 봄
    void FindGate() { Load(); double b1 = 0, b2 = 0; string bn = ""; int[] bg = null; int tried = 0; tr.Gates.Sort((p, q) => q[2].CompareTo(p[2])); GateLog = "";
        Dictionary<string, double> top = new Dictionary<string, double>(); int sx = tr.AX, sy = tr.AY;
        foreach (int[] g in tr.Gates) { if (g[2] < 3 || tried >= 5) break; tried++; tr.AX = g[0]; tr.AY = g[1]; float[] ox, oy; Point[] pa; P2Judge.Obs(tr, 260, out ox, out oy, out pa); if (ox.Length < 60) break;
            foreach (P2Ref r in refs) { if (r.Ent.Count == 0) continue; double v = P2Judge.Score(r, ox, oy, pa, 0.35, 3.6, 12)[0] * (r.Full ? 1 : 0.82); GateLog += g[0] + "," + g[1] + ":" + r.Name + "=" + v.ToString("0.00") + " "; string root = r.Name.Split((char)95)[0]; double o; if (!top.TryGetValue(root, out o) || v > o) top[root] = v; if (v > b1) { b1 = v; bn = root; bg = g; } } }
        foreach (KeyValuePair<string, double> kv in top) if (kv.Key != bn) b2 = Math.Max(b2, kv.Value);
        if (bg == null || !(b1 >= 0.68 && b1 - b2 >= 0.15)) { tr.AX = sx; tr.AY = sy; return; } tr.AX = bg[0]; tr.AY = bg[1]; tr.HasAnchor = true; judgedAt = -1; }
    int judgedAt = -1; public int Last; public double LastScore;
    void Load() { if (refs.Count > 0) return; for (int i = 0; i < pnames.Length; i++) using (System.IO.MemoryStream ms = new System.IO.MemoryStream(pdata[i])) using (Bitmap b0 = new Bitmap(ms)) using (Bitmap b = new Bitmap(b0.Width, b0.Height, PixelFormat.Format32bppArgb)) { using (Graphics g = Graphics.FromImage(b)) g.DrawImage(b0, 0, 0, b0.Width, b0.Height); refs.Add(new P2Ref(pnames[i], b)); } }
    void Judge() { Load();
        float[] ox, oy; Point[] pa; P2Judge.Obs(tr, 260, out ox, out oy, out pa); if (ox.Length < 60) return;
        foreach (P2Ref r in refs) { if (r.Ent.Count == 0) continue; double[] q = P2Judge.Score(r, ox, oy, pa, 0.35, 3.6, 12); if (!r.Full) q[0] *= 0.82; double o; ema[r.Name] = judged > 0 && ema.TryGetValue(r.Name, out o) ? o * 0.5 + q[0] * 0.5 : q[0]; if (q[0] > 0) fit[r.Name] = q; }
        judged++; string d = Decide(""); if (d == cand) same++; else { cand = d; same = 1; } if (same >= 1) { if (d != Decided) { Decided = d; } Ver++; }
    }
    double Sub(string n) { double v = -1; foreach (KeyValuePair<string, double> kv in ema) if (kv.Key == n || kv.Key.StartsWith(n + "_")) v = Math.Max(v, kv.Value); return v; }
    List<string> Kids(string n) { List<string> l = new List<string>(); foreach (string x in pnames) { bool k = n == "" ? x.IndexOf('_') < 0 : x.StartsWith(n + "_") && x.IndexOf('_', n.Length + 1) < 0; if (k) l.Add(x); } return l; }
    public double Margin;
    double Own(string n) { double v; return ema.TryGetValue(n, out v) ? v : 0; }
    bool IsFull(string n) { foreach (P2Ref r in refs) if (r.Name == n) return r.Full; return false; }
    // 실측: 엉뚱한 그림은 최고 0.62, 맞는 그림은 0.80 이상. 0.68 이상 + 2등과 차이 0.15 이상일 때만 확정하고, 확정한 뒤 0.55 아래로 떨어지면 취소
    string Decide(string n) { List<string> k = Kids(n); if (k.Count == 0) return n;
        if (k.Count == 1) { if (Kids(k[0]).Count == 0 && Own(k[0]) < (Decided == k[0] ? 0.55 : 0.68) && !(IsFull(n) && Own(n) >= 0.68)) return n; return Decide(k[0]); }
        string b = ""; double b1 = -1, b2 = -1; foreach (string x in k) { double v = Sub(x); if (v > b1) { b2 = b1; b1 = v; b = x; } else if (v > b2) b2 = v; } b2 = Math.Max(0, b2); Margin = b1 - b2;
        bool held = Decided == b || Decided.StartsWith(b + "_"); if (!(b1 >= 0.68 && b1 - b2 >= 0.15 || held && b1 >= 0.55 && b1 - b2 >= 0.05)) return n; return Decide(b); }
    public int Seen { get { P2Track t = tr; return t == null ? 0 : t.Path.Count; } }
    // 지금까지 실제로 본 지형 그림. 맞는 자료가 없을 때 이것을 보여줌
    // 그리는 일은 뒤쪽 작업이 하고, 패널은 다 된 그림만 받아 감 (기다리지 않음)
    readonly object mk = new object(); Bitmap mine; string mineKey = ""; int mineW = 420, mineH = 420, mineAt = -1; public volatile bool MineReady; public bool Compared { get { return judged >= 2; } }
    public Bitmap Mine(int W, int maxH) { lock (mk) { if (W != mineW || maxH != mineH) { mineW = W; mineH = maxH; mineAt = -1; } return mine != null && mineKey == Key && mine.Width == W ? new Bitmap(mine) : null; } }
    void StepMine() { P2Track t = tr; if (t == null || Decided != "" && Kids(Decided).Count == 0 || t.Path.Count < 4 && !t.FromOwn) return; int at = t.X * 7919 + t.Y + t.Path.Count * 104729; if (at == mineAt) return; string k = Key; Bitmap b = DrawMine(mineW, mineH); if (b == null) return; lock (mk) { if (mine != null) mine.Dispose(); mine = b; mineKey = k; mineAt = at; } MineReady = true; Ver++; }
    Bitmap DrawMine(int W, int maxH) { lock (lk) {
        if (tr == null || tr.Path.Count < 4 && !tr.FromOwn) return null; List<Point> l = tr.Firm(); if (tr.Path.Count < 4) l = tr.Solid(); if (l.Count < 60) return null;
        // 작은 얼룩(글자, 무늬) 빼기
        HashSet<long> set = new HashSet<long>(); foreach (Point p in l) set.Add((p.X + 100000) * 1048576L + p.Y + 100000); List<Point> keep = new List<Point>(); HashSet<long> seen = new HashSet<long>(); Stack<Point> st = new Stack<Point>(); List<Point> comp = new List<Point>();
        foreach (Point p0 in l) { if (!seen.Add((p0.X + 100000) * 1048576L + p0.Y + 100000)) continue; comp.Clear(); st.Push(p0); int a0 = p0.X, a1 = p0.X, c0 = p0.Y, c1 = p0.Y;
            while (st.Count > 0) { Point p = st.Pop(); comp.Add(p); a0 = Math.Min(a0, p.X); a1 = Math.Max(a1, p.X); c0 = Math.Min(c0, p.Y); c1 = Math.Max(c1, p.Y); for (int dy = -2; dy <= 2; dy++) for (int dx = -2; dx <= 2; dx++) { long q = (p.X + dx + 100000) * 1048576L + p.Y + dy + 100000; if (set.Contains(q) && seen.Add(q)) st.Push(new Point(p.X + dx, p.Y + dy)); } }
            if (Math.Max(a1 - a0, c1 - c0) >= 24) keep.AddRange(comp); }
        if (keep.Count < 250) return null; int x0 = tr.X, x1 = tr.X, y0 = tr.Y, y1 = tr.Y; foreach (Point p in keep) { x0 = Math.Min(x0, p.X); x1 = Math.Max(x1, p.X); y0 = Math.Min(y0, p.Y); y1 = Math.Max(y1, p.Y); }
        double s = Math.Min(1, Math.Min((W - 24.0) / (x1 - x0 + 1), (maxH - 24.0) / (y1 - y0 + 1))), ox, oy; int H;
        if (s < 0.4) { s = 0.4; H = maxH; ox = W / 2.0 - tr.X * s; oy = H / 2.0 - tr.Y * s; } else { H = Math.Max(160, (int)((y1 - y0) * s) + 24); ox = (W - (x1 - x0) * s) / 2 - x0 * s; oy = (H - (y1 - y0) * s) / 2 - y0 * s; }
        int[] o = new int[W * H]; int line = unchecked((int)0xFFF0DCA8); foreach (Point p in keep) { int X = (int)(p.X * s + ox), Y = (int)(p.Y * s + oy); if (X >= 0 && Y >= 0 && X < W && Y < H) o[Y * W + X] = line; }
        Bitmap b = new Bitmap(W, H, PixelFormat.Format32bppArgb); BitmapData d = b.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb); Marshal.Copy(o, 0, d.Scan0, o.Length); b.UnlockBits(d);
        using (Graphics g = Graphics.FromImage(b)) { g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            foreach (int[] q in tr.Gates) { if (q[2] < 2) continue; float X = (float)(q[0] * s + ox), Y = (float)(q[1] * s + oy); g.FillRectangle(Brushes.DarkOrange, X - 5, Y - 7, 10, 14); g.DrawRectangle(Pens.Black, X - 5, Y - 7, 10, 14); }
            if (tr.HasAnchor) { float X = (float)(tr.AX * s + ox), Y = (float)(tr.AY * s + oy); using (SolidBrush pb = new SolidBrush(Color.FromArgb(255, 90, 30, 110))) g.FillRectangle(pb, X - 7, Y - 7, 14, 14); g.DrawRectangle(Pens.White, X - 7, Y - 7, 14, 14); }
            float mx = (float)(tr.X * s + ox), my = (float)(tr.Y * s + oy); using (SolidBrush h1 = new SolidBrush(Color.FromArgb(70, 80, 220, 255))) g.FillEllipse(h1, mx - 13, my - 13, 26, 26); using (SolidBrush h2 = new SolidBrush(Located ? Color.FromArgb(255, 80, 220, 255) : Color.Gray)) g.FillEllipse(h2, mx - 5, my - 5, 10, 10); g.DrawEllipse(Pens.Black, mx - 5, my - 5, 10, 10); }
        return b; } }
    public string Scores() { List<string> l = new List<string>(); lock (lk) foreach (KeyValuePair<string, double> kv in ema) l.Add(kv.Key + "=" + kv.Value.ToString("0.00")); return string.Join(" ", l.ToArray()); }
    // 그림 위 내 위치 (그림 크기 600 기준). 없으면 null
    double[] meLast; string meKey = "";
    public double[] Me(string name) { string mkey = Key + "|" + name; if (!Monitor.TryEnter(lk, 15)) return meKey == mkey ? meLast : null; try { double[] q; meKey = mkey; meLast = null; if (!Located || !Anchor || !fit.TryGetValue(name, out q) || q[0] < 0.5) return null; return meLast = new double[] { q[2] + PX * q[1], q[3] + PY * q[1] }; } finally { Monitor.Exit(lk); } }
}