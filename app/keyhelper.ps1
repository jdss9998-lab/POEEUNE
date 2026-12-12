# POEEUNE 단축키 도우미
# 카카오 게임은 관리자 권한으로 켜져서, 일반 권한인 패널의 단축키와 Ctrl+C를 윈도우가 막습니다.
# 그래서 이 작은 도우미만 관리자 권한으로 켜서 두 가지만 합니다:
#   1) 단축키가 눌리면 패널 창에 알림   2) 패널이 부탁하면, 게임 창이 앞에 있을 때만 Ctrl+C 한 번
# 패널이 꺼지면 같이 꺼집니다. 게임 메모리나 파일은 건드리지 않습니다.
param([int]$PanelPid, [string]$Config)
$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @"
using System; using System.IO; using System.Collections.Generic; using System.Diagnostics; using System.Runtime.InteropServices; using System.Text.RegularExpressions; using System.Threading; using System.Windows.Forms;
public class KeyHelper : NativeWindow {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, int mods, int vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code, uint type);
    class K { public int Id, Mods, Vk; public bool On; }
    readonly uint panelPid; readonly string cfg; readonly Process panel; EventWaitHandle copy;
    IntPtr target = IntPtr.Zero; List<K> keys = new List<K>(); DateTime stamp = DateTime.MinValue; int tick = 0; int lastFail = -1; uint fgPid = 0; bool fgGame = false;
    public KeyHelper(int pid, string path) {
        panelPid = (uint)pid; cfg = path; panel = Process.GetProcessById(pid);
        copy = EventWaitHandle.OpenExisting("Local\\POEEUNE_copy_" + pid, System.Security.AccessControl.EventWaitHandleRights.Synchronize);
        CreateHandle(new CreateParams());
    }
    static void Key(byte vk, bool up) { keybd_event(vk, (byte)MapVirtualKey(vk, 0), up ? 2u : 0u, UIntPtr.Zero); }
    bool GameFront() {
        uint p; GetWindowThreadProcessId(GetForegroundWindow(), out p);
        if (p != fgPid) { fgPid = p; fgGame = false; try { using (Process x = Process.GetProcessById((int)p)) fgGame = x.ProcessName.StartsWith("PathOfExile", StringComparison.OrdinalIgnoreCase); } catch { } }
        return fgGame;
    }
    void Off(K k) { if (k.On) { UnregisterHotKey(Handle, k.Id); k.On = false; } }
    void Load() {
        DateTime t; try { t = File.GetLastWriteTimeUtc(cfg); } catch { return; }
        if (t == stamp) return;
        string s; try { s = File.ReadAllText(cfg); } catch { return; }
        Match w = Regex.Match(s, @"hwnd=(\d{1,18})"); if (!w.Success) return;
        stamp = t; foreach (K k in keys) Off(k); keys = new List<K>();
        IntPtr h = new IntPtr(long.Parse(w.Groups[1].Value)); uint owner; GetWindowThreadProcessId(h, out owner); target = owner == panelPid ? h : IntPtr.Zero;
        foreach (Match m in Regex.Matches(s, @"key=(\d{1,2}),(\d{1,5}),(\d{1,3})")) {
            K k = new K(); k.Id = int.Parse(m.Groups[1].Value); k.Mods = int.Parse(m.Groups[2].Value); k.Vk = int.Parse(m.Groups[3].Value);
            if (k.Id >= 5 && k.Id <= 13) keys.Add(k);
        }
    }
    void Step() {
        if (panel.HasExited) { foreach (K k in keys) Off(k); Application.ExitThread(); return; }
        if (tick++ % 10 == 0) Load();
        bool game = GameFront();
        if (copy.WaitOne(0) && game) { Key(0x11, false); Key(0x43, false); Key(0x43, true); Key(0x11, true); }
        int fail = 0;
        foreach (K k in keys) {
            bool want = k.Id == 7 || game;
            if (!want) Off(k);
            else if (!k.On) { if (tick % 10 == 1 || game) k.On = RegisterHotKey(Handle, k.Id, k.Mods, k.Vk); if (!k.On) fail |= 1 << k.Id; }
        }
        if (target == IntPtr.Zero) return;
        if (game && fail != lastFail) { lastFail = fail; PostMessage(target, 0x0312, (IntPtr)14, (IntPtr)fail); }
        if (tick % 25 == 1) PostMessage(target, 0x0312, (IntPtr)15, IntPtr.Zero);
    }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x0312 && target != IntPtr.Zero) PostMessage(target, 0x0312, m.WParam, IntPtr.Zero);
        base.WndProc(ref m);
    }
    public static void Run(int pid, string path) {
        KeyHelper h = new KeyHelper(pid, path);
        System.Windows.Forms.Timer t = new System.Windows.Forms.Timer(); t.Interval = 40; t.Tick += delegate { h.Step(); }; t.Start();
        Application.Run(); t.Stop(); h.DestroyHandle();
    }
}
"@
[KeyHelper]::Run($PanelPid, $Config)