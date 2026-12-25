using System.Runtime.InteropServices;

namespace ModeTray;

// PluginHost references the core runtime. Keep the notification window independent of WinForms.
internal sealed class Tray : IDisposable
{
    private const uint Refresh = 0x8001, Callback = 0x8002, Stop = 0x8003;
    private static readonly string[] Names = ["Unknown", "Quiet", "Balanced", "Performance", "Geek", "Quiet performance"];
    private readonly Thread thread;
    private volatile int mode;
    private volatile string source = "Power unknown";
    private volatile string error = "";
    private volatile bool stopping;
    private volatile nint window;
    private int selected;

    public Tray()
    {
        thread = new Thread(Run) { IsBackground = true, Name = "Mode tray" };
        thread.Start();
    }

    public void Update(int next, bool? ac, string? status)
    {
        var label = ac switch { true => "Plugged in", false => "Battery", _ => "Power unknown" };
        if (next == mode && source == label && status is null) return;
        source = label;
        mode = next;
        if (status != null) error = status == "completed" ? "" : " / " + status;
        var handle = window;
        if (handle != 0) PostMessageW(handle, Refresh, 0, 0);
    }

    public int TakeSelection() => Interlocked.Exchange(ref selected, 0);

    private void Run()
    {
        var hwnd = CreateWindowExW(0, "STATIC", "Mode tray", 0, 0, 0, 0, 0, 0, 0, 0, 0);
        if (hwnd == 0) return;
        window = hwnd;
        uint restart = RegisterWindowMessageW("TaskbarCreated");
        var icon = new Notification { Size = (uint)Marshal.SizeOf<Notification>(), Window = hwnd,
            Id = 1, Flags = 7, CallbackMessage = Callback };
        bool added = false;
        try
        {
            while (!stopping)
            {
                var current = mode;
                icon.Tip = Names[current] + " / " + source + error;
                icon.Icon = MakeIcon(current);
                try { added = Shell_NotifyIconW(added ? 1u : 0u, ref icon); }
                finally { DestroyIcon(icon.Icon); }
                while (true)
                {
                    if (GetMessageW(out var msg, 0, 0, 0) <= 0 || msg.Id == Stop) return;
                    if (msg.Id == restart) { added = false; break; }
                    if (msg.Id == Refresh) break;
                    if (msg.Id == Callback && msg.Param == 0x205) ShowMenu(hwnd);
                    else DispatchMessageW(ref msg);
                }
            }
        }
        finally
        {
            window = 0;
            Shell_NotifyIconW(2, ref icon);
            DestroyWindow(hwnd);
        }
    }

    private void ShowMenu(nint hwnd)
    {
        var menu = CreatePopupMenu();
        if (menu == 0) return;
        try
        {
            AppendMenuW(menu, 3, 0, source + error);
            for (int i = 1; i <= 4; i++) AppendMenuW(menu, mode == i ? 8u : 0u, (nuint)i, Names[i]);
            GetCursorPos(out var point);
            SetForegroundWindow(hwnd);
            int choice = TrackPopupMenu(menu, 0x102, point.X, point.Y, 0, hwnd, 0);
            if (choice > 0) Interlocked.Exchange(ref selected, choice);
            PostMessageW(hwnd, 0, 0, 0);
        }
        finally { DestroyMenu(menu); }
    }

    // Five by seven glyphs scaled into a 32-bit opaque icon.
    private static nint MakeIcon(int index)
    {
        int[][] rows = [
            [14,17,1,6,4,0,4], [14,17,17,17,21,18,13], [30,17,17,30,17,17,30],
            [30,17,17,30,16,16,16], [14,17,16,23,17,17,14], [15,16,16,14,1,1,30]];
        int[] colors = [0x666666,0x16803c,0x245dc1,0xc62828,0x7935ad,0x087e8b];
        var pixels = new int[1024];
        Array.Fill(pixels, colors[index] | unchecked((int)0xff000000));
        for (int y = 0; y < 28; y++)
            for (int x = 0; x < 20; x++)
                if ((rows[index][y / 4] & (16 >> (x / 4))) != 0)
                    pixels[(29 - y) * 32 + 6 + x] = -1;
        return CreateIcon(0, 32, 32, 1, 32, new byte[128], pixels);
    }

    public void Dispose()
    {
        stopping = true;
        var handle = window;
        if (handle != 0)
        {
            PostMessageW(handle, 0x1f, 0, 0);
            PostMessageW(handle, Stop, 0, 0);
        }
        thread.Join(750);
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode, Size = 976)]
    private struct Notification
    {
        public uint Size;
        public nint Window;
        public uint Id, Flags, CallbackMessage;
        public nint Icon;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Tip;
    }
    [StructLayout(LayoutKind.Sequential)] private struct Point { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] private struct Message
    {
        public nint Window;
        public uint Id;
        public nuint Word;
        public nint Param;
        public uint Time;
        public Point Point;
        public uint Private;
    }
    [DllImport("shell32")] static extern bool Shell_NotifyIconW(uint action, ref Notification data);
    [DllImport("user32", CharSet = CharSet.Unicode, ExactSpelling = true)] static extern nint CreateWindowExW(uint ex, string cls, string name, uint style, int x, int y, int w, int h, nint parent, nint menu, nint instance, nint arg);
    [DllImport("user32")] static extern bool DestroyWindow(nint hwnd);
    [DllImport("user32")] static extern int GetMessageW(out Message msg, nint hwnd, uint min, uint max);
    [DllImport("user32")] static extern nint DispatchMessageW(ref Message msg);
    [DllImport("user32")] static extern bool PostMessageW(nint hwnd, uint msg, nuint w, nint l);
    [DllImport("user32", CharSet = CharSet.Unicode, ExactSpelling = true)] static extern uint RegisterWindowMessageW(string name);
    [DllImport("user32")] static extern nint CreatePopupMenu();
    [DllImport("user32")] static extern bool DestroyMenu(nint menu);
    [DllImport("user32", CharSet = CharSet.Unicode, ExactSpelling = true)] static extern bool AppendMenuW(nint menu, uint flags, nuint id, string label);
    [DllImport("user32")] static extern bool GetCursorPos(out Point point);
    [DllImport("user32")] static extern bool SetForegroundWindow(nint hwnd);
    [DllImport("user32")] static extern int TrackPopupMenu(nint menu, uint flags, int x, int y, int reserved, nint hwnd, nint rect);
    [DllImport("user32")] static extern nint CreateIcon(nint instance, int width, int height, byte planes, byte depth, byte[] mask, int[] pixels);
    [DllImport("user32")] static extern bool DestroyIcon(nint icon);
}
