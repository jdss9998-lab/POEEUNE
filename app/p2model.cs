using System; using System.Collections.Generic; using System.Globalization; using System.IO; using System.Linq; using System.Text; using System.Text.RegularExpressions;
// 시세 모델: 패널과 학습이 똑같은 코드로 특징을 만들게 한곳에 둠
public class P2PriceModel {
    static readonly CultureInfo CI = CultureInfo.InvariantCulture;
    static double D(string s) { double d; return double.TryParse(s, NumberStyles.Any, CI, out d) ? d : 0; }
    static void Add(Dictionary<string, double> f, string k, double v) { double o; f.TryGetValue(k, out o); f[k] = o + v; }
    static double RangeAvg(string s) { double t = 0; foreach (Match m in Regex.Matches(s, @"(\d+(?:\.\d+)?)\s*-\s*(\d+(?:\.\d+)?)")) t += (D(m.Groups[1].Value) + D(m.Groups[2].Value)) / 2; if (t == 0) { var m = Regex.Match(s, @"\d+(?:\.\d+)?"); if (m.Success) t = D(m.Value); } return t; }
    // kinds: implicit/explicit/..., ids: stat_123, texts: 옵션 글
    public static Dictionary<string, double> Feats(double ilvl, bool cor, string[] pn, string[] pv, string[] kinds, string[] ids, string[] texts) {
        var F = new Dictionary<string, double>(); F["ilvl"] = ilvl; F["cor"] = cor ? 1 : 0; double phys = 0, ele = 0, aps = 0;
        for (int i = 0; i < pn.Length; i++) { double v = RangeAvg(pv[i]); if (pn[i] == "물리 피해") phys = v; else if (Regex.IsMatch(pn[i], "^(화염|냉기|번개|원소|카오스) 피해$")) ele += v; else if (pn[i] == "초당 공격 횟수") aps = v; F["p:" + pn[i]] = v; }
        if (aps > 0) { F["pdps"] = phys * aps; F["edps"] = ele * aps; F["dps"] = (phys + ele) * aps; }
        var dist = new HashSet<string>();
        for (int i = 0; i < ids.Length; i++) {
            string t = texts[i]; bool imp = kinds[i] == "implicit"; var ns = Regex.Matches(t, @"\d+(?:\.\d+)?").Cast<Match>().Select(m => D(m.Value)).ToArray(); double v = 1;
            if (ns.Length > 0) { if (ns.Length == 2 && ns[0] == 1 && t.StartsWith("1초")) v = ns[1]; else v = ns.Average(); if (v == 0) v = 1; }
            Add(F, (imp ? "i:" : "s:") + ids[i], v); if (!imp) dist.Add(ids[i]); if (kinds[i] == "fractured") Add(F, "nfrac", 1); if (kinds[i] == "desecrated") Add(F, "ndes", 1);
            if (Regex.IsMatch(t, "저항 [+-]?\\d+")) { double k = t.Contains("모든 원소") ? 3 : 1; Add(F, "res", v * k); if (!t.Contains("카오스")) Add(F, "eres", v * k); Add(F, "nres", 1); }
            if (Regex.IsMatch(t, "^(힘|민첩|지능) [+]")) Add(F, "attr", v); if (Regex.IsMatch(t, "스킬 레벨")) Add(F, "lvl", v);
        }
        F["nmod"] = dist.Count; return F;
    }
    public Dictionary<string, float[]> Pct = new Dictionary<string, float[]>();
    public void AddPct(string cat, Dictionary<string, double> F) {
        double s = 0, hi = 0, lo = 0, mx = 0; foreach (var k in F.Keys.Where(q => q.StartsWith("s:")).ToArray()) { float[] a; if (!Pct.TryGetValue(cat + "|" + k, out a)) continue; float v = (float)F[k]; int c = 0, e = 0; foreach (var z in a) { if (z < v) c++; else if (z == v) e++; } double p = (c + e * 0.5) / a.Length; s += p; if (p >= 0.8) hi++; if (p < 0.3) lo++; mx = Math.Max(mx, p); }
        F["q:sum"] = s; F["q:hi"] = hi; F["q:lo"] = lo; F["q:max"] = mx; }
    public string[] Names; public double Base, Lr; public List<int[]> TF = new List<int[]>(), TL = new List<int[]>(), TR = new List<int[]>(); public List<float[]> TV = new List<float[]>();
    Dictionary<string, int> ix;
    public float[] Vec(string cat, Dictionary<string, double> F) { if (ix == null) { ix = new Dictionary<string, int>(); for (int i = 0; i < Names.Length; i++) ix[Names[i]] = i; } var x = new float[Names.Length]; int j; foreach (var kv in F) if (ix.TryGetValue(kv.Key, out j)) x[j] = (float)kv.Value; if (ix.TryGetValue("c:" + cat, out j)) x[j] = 1; return x; }
    public double Eval(float[] x) { double s = Base; for (int t = 0; t < TF.Count; t++) { int i = 0; var f = TF[t]; while (f[i] >= 0) i = x[f[i]] <= TV[t][i] ? TL[t][i] : TR[t][i]; s += Lr * TV[t][i]; } return s; }
    public double Predict(string cat, double ilvl, bool cor, string[] pn, string[] pv, string[] kinds, string[] ids, string[] texts) { var F = Feats(ilvl, cor, pn, pv, kinds, ids, texts); AddPct(cat, F); return Eval(Vec(cat, F)); }
    static string G(double v) { return v.ToString("G6", CI); }
    public void Save(string path) { using (var w = new StreamWriter(path, false, new UTF8Encoding(true))) { w.WriteLine("P2PM1"); w.WriteLine(string.Join("\t", Names)); w.WriteLine(Base.ToString("R", CI) + "\t" + Lr.ToString("R", CI) + "\t" + TF.Count); for (int t = 0; t < TF.Count; t++) w.WriteLine(string.Join(" ", TF[t]) + "|" + string.Join(" ", TL[t]) + "|" + string.Join(" ", TR[t]) + "|" + string.Join(" ", TV[t].Select(v => G(v)))); foreach (var kv in Pct) w.WriteLine(kv.Key + "\t" + string.Join(" ", kv.Value.Select(v => G(v)))); } }
    public static P2PriceModel Load(string path) { var l = File.ReadAllLines(path, Encoding.UTF8); if (l[0] != "P2PM1") throw new Exception("bad model"); var m = new P2PriceModel { Names = l[1].Split('\t') }; var h = l[2].Split('\t'); m.Base = D(h[0]); m.Lr = D(h[1]); int n = int.Parse(h[2], CI); Func<string, int[]> I = s => s.Split(' ').Select(q => int.Parse(q, CI)).ToArray(); Func<string, float[]> Fl = s => s.Split(' ').Select(q => float.Parse(q, NumberStyles.Any, CI)).ToArray();
        for (int t = 0; t < n; t++) { var a = l[3 + t].Split('|'); m.TF.Add(I(a[0])); m.TL.Add(I(a[1])); m.TR.Add(I(a[2])); m.TV.Add(Fl(a[3])); } for (int i = 3 + n; i < l.Length; i++) { var a = l[i].Split('\t'); if (a.Length == 2) m.Pct[a[0]] = Fl(a[1]); } return m; }
}
