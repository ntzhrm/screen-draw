// ScreenDraw（屏幕画笔）Windows 版：驻留在任务栏右下角的托盘里，在屏幕上随手画、画箭头和方块。
//
// 点托盘图标 →「画笔」「画箭头」或「画方块」进入画图，按住鼠标拖动即可；Esc 结束画图。
// 结束后画好的图形仍留在屏幕上，鼠标可以照常操作下面的程序；「清空全部」把它们去掉。
// 画图时的按键：P 画笔，A 箭头，R 方块，1 红 2 黄 3 蓝，W 粗细（细/中/粗），D 方块边框虚线/实线，Ctrl+Z 撤销，Delete 清空，Esc 结束。
// 全局快捷键 Ctrl+Alt+D：开始/结束画图。
//
// 用系统自带的 .NET Framework 编译器即可（C# 5 语法，不需要另装 SDK）：
//   C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /target:winexe /optimize+ /codepage:65001 /out:ScreenDraw.exe ScreenDraw.cs

using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace ScreenDraw
{
    enum Tool
    {
        Arrow,
        Rect,
        // 按住鼠标随手画。
        Pen
    }

    class Shape
    {
        public Tool Tool;
        public Point Start;
        public Point End;
        public Color Color;
        public bool Dashed;
        // 画的时候选的粗细（State.Widths 的下标）。
        public int WidthIndex;
        // 画笔经过的点（只有画笔用）。
        public readonly List<Point> Points = new List<Point>();

        // 图形有多大：画笔是走过的路程，箭头和方块是起点到终点的距离。
        public double Size()
        {
            if (Tool != Tool.Pen)
            {
                double dx = End.X - Start.X;
                double dy = End.Y - Start.Y;
                return Math.Sqrt(dx * dx + dy * dy);
            }
            double total = 0;
            for (int i = 1; i < Points.Count; i++)
            {
                double dx = Points[i].X - Points[i - 1].X;
                double dy = Points[i].Y - Points[i - 1].Y;
                total += Math.Sqrt(dx * dx + dy * dy);
            }
            return total;
        }
    }

    // 一档粗细：方块边框、箭头线的线宽和箭头头部的最大长度。
    class PenWidth
    {
        public readonly string Name;
        public readonly float Rect;
        public readonly float Arrow;
        public readonly double Head;

        public PenWidth(string name, float rect, float arrow, double head)
        {
            Name = name;
            Rect = rect;
            Arrow = arrow;
            Head = head;
        }
    }

    static class State
    {
        public static readonly string[] ColorNames = { "红", "黄", "蓝" };
        public static readonly Color[] Colors =
        {
            Color.FromArgb(255, 59, 48),
            Color.FromArgb(255, 214, 10),
            Color.FromArgb(10, 132, 255)
        };

        public static Tool Tool = Tool.Arrow;
        public static int ColorIndex = 0;
        public static readonly PenWidth[] Widths =
        {
            new PenWidth("细", 3f, 4f, 24.0),
            new PenWidth("中", 5f, 6f, 30.0),
            new PenWidth("粗", 8f, 10f, 40.0)
        };
        // 默认「中」。
        public static int WidthIndex = 1;
        // 方块的边框是否虚线。
        public static bool Dashed = false;
        public static bool Drawing = false;
        public static readonly List<Shape> Shapes = new List<Shape>();
        public static Shape Current = null;
    }

    static class Native
    {
        public const int WS_EX_TRANSPARENT = 0x20;
        public const int WS_EX_TOOLWINDOW = 0x80;
        public const int WS_EX_LAYERED = 0x80000;
        public const int WS_EX_NOACTIVATE = 0x08000000;
        public const int WM_HOTKEY = 0x0312;
        public const uint MOD_ALT = 0x0001;
        public const uint MOD_CONTROL = 0x0002;

        [DllImport("user32.dll")]
        public static extern bool SetProcessDPIAware();

        [DllImport("user32.dll")]
        public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

        [DllImport("user32.dll")]
        public static extern bool UnregisterHotKey(IntPtr hWnd, int id);

        [DllImport("user32.dll")]
        public static extern bool DestroyIcon(IntPtr handle);
    }

    // 显示图形的那一层：透明、置顶、鼠标穿透，盖住所有显示器。
    class CanvasForm : Form
    {
        // 这个颜色的像素是透明的。取接近黑色，图形边缘的过渡色只会略暗，不会出现杂色。
        static readonly Color Key = Color.FromArgb(1, 1, 1);

        public CanvasForm()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            Bounds = SystemInformation.VirtualScreen;
            TopMost = true;
            BackColor = Key;
            TransparencyKey = Key;
            DoubleBuffered = true;
        }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ExStyle |= Native.WS_EX_LAYERED | Native.WS_EX_TRANSPARENT | Native.WS_EX_TOOLWINDOW | Native.WS_EX_NOACTIVATE;
                return cp;
            }
        }

        protected override bool ShowWithoutActivation
        {
            get { return true; }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            foreach (Shape shape in State.Shapes)
            {
                Render(g, shape);
            }
            if (State.Current != null)
            {
                Render(g, State.Current);
            }
            if (State.Drawing)
            {
                DrawHint(g);
            }
        }

        static void Render(Graphics g, Shape s)
        {
            PenWidth w = State.Widths[s.WidthIndex];
            if (s.Tool == Tool.Pen)
            {
                if (s.Points.Count < 2)
                {
                    return;
                }
                g.SmoothingMode = SmoothingMode.AntiAlias;
                using (Pen pen = new Pen(s.Color, w.Arrow))
                {
                    pen.StartCap = LineCap.Round;
                    pen.EndCap = LineCap.Round;
                    pen.LineJoin = LineJoin.Round;
                    g.DrawLines(pen, s.Points.ToArray());
                }
                return;
            }
            if (s.Tool == Tool.Rect)
            {
                g.SmoothingMode = SmoothingMode.None;
                Rectangle r = Rectangle.FromLTRB(
                    Math.Min(s.Start.X, s.End.X),
                    Math.Min(s.Start.Y, s.End.Y),
                    Math.Max(s.Start.X, s.End.X),
                    Math.Max(s.Start.Y, s.End.Y));
                using (Pen pen = new Pen(s.Color, w.Rect))
                {
                    if (s.Dashed)
                    {
                        // 以线宽为单位：细线时约 10 像素实线、6 像素空白，线越粗间隔越大。
                        pen.DashPattern = new float[] { 3.4f, 2f };
                    }
                    g.DrawRectangle(pen, r);
                }
                return;
            }
            double dx = s.End.X - s.Start.X;
            double dy = s.End.Y - s.Start.Y;
            double len = Math.Sqrt(dx * dx + dy * dy);
            if (len < 2)
            {
                return;
            }
            double ux = dx / len;
            double uy = dy / len;
            double head = Math.Min(w.Head, len * 0.5);
            double half = head * 0.45;
            PointF tail = new PointF((float)(s.End.X - ux * head), (float)(s.End.Y - uy * head));
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (Pen pen = new Pen(s.Color, w.Arrow))
            {
                pen.StartCap = LineCap.Round;
                g.DrawLine(pen, new PointF(s.Start.X, s.Start.Y), tail);
            }
            PointF[] tip =
            {
                new PointF(s.End.X, s.End.Y),
                new PointF((float)(tail.X - uy * half), (float)(tail.Y + ux * half)),
                new PointF((float)(tail.X + uy * half), (float)(tail.Y - ux * half))
            };
            using (Brush brush = new SolidBrush(s.Color))
            {
                g.FillPolygon(brush, tip);
            }
        }

        void DrawHint(Graphics g)
        {
            string tool = State.Tool == Tool.Pen ? "画笔" : (State.Tool == Tool.Arrow ? "箭头" : "方块");
            string style = State.Dashed ? "虚线" : "实线";
            string text = "画图中：" + tool + " · " + State.ColorNames[State.ColorIndex] + " · " + State.Widths[State.WidthIndex].Name + " · 方块" + style
                + "      P 画笔   A 箭头   R 方块   1 红  2 黄  3 蓝   W 粗细   D 虚线/实线   Ctrl+Z 撤销   Delete 清空   Esc 结束";
            Rectangle primary = Screen.PrimaryScreen.Bounds;
            using (Font font = new Font("Microsoft YaHei UI", 10f))
            {
                SizeF size = g.MeasureString(text, font);
                float x = primary.Left - Left + (primary.Width - size.Width) / 2f - 14f;
                float y = primary.Top - Top + 48f;
                g.SmoothingMode = SmoothingMode.None;
                using (Brush back = new SolidBrush(Color.FromArgb(32, 32, 32)))
                {
                    g.FillRectangle(back, x, y, size.Width + 28f, size.Height + 12f);
                }
                g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                g.DrawString(text, font, Brushes.White, x + 14f, y + 6f);
            }
        }
    }

    // 画图时接鼠标和键盘的那一层：几乎全透明，盖在最上面。
    class CaptureForm : Form
    {
        readonly App app;

        public CaptureForm(App app)
        {
            this.app = app;
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            Bounds = SystemInformation.VirtualScreen;
            TopMost = true;
            BackColor = Color.Black;
            Opacity = 0.01;
            Cursor = Cursors.Cross;
            KeyPreview = true;
        }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ExStyle |= Native.WS_EX_TOOLWINDOW;
                return cp;
            }
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left)
            {
                return;
            }
            Shape shape = new Shape();
            shape.Tool = State.Tool;
            shape.Start = e.Location;
            shape.End = e.Location;
            shape.Color = State.Colors[State.ColorIndex];
            shape.Dashed = State.Dashed;
            shape.WidthIndex = State.WidthIndex;
            shape.Points.Add(e.Location);
            State.Current = shape;
            app.Canvas.Invalidate();
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            if (State.Current == null)
            {
                return;
            }
            State.Current.End = e.Location;
            if (State.Current.Tool == Tool.Pen && State.Current.Points[State.Current.Points.Count - 1] != e.Location)
            {
                State.Current.Points.Add(e.Location);
            }
            app.Canvas.Invalidate();
        }

        protected override void OnMouseUp(MouseEventArgs e)
        {
            Shape shape = State.Current;
            if (shape == null || e.Button != MouseButtons.Left)
            {
                return;
            }
            shape.End = e.Location;
            if (shape.Tool == Tool.Pen && shape.Points[shape.Points.Count - 1] != e.Location)
            {
                shape.Points.Add(e.Location);
            }
            State.Current = null;
            // 太小的当作误点，不留图形。画笔看整条线的长度（画个圈时起点终点会重合）。
            if (shape.Size() >= 5)
            {
                State.Shapes.Add(shape);
            }
            app.Canvas.Invalidate();
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            e.Handled = true;
            e.SuppressKeyPress = true;
            switch (e.KeyCode)
            {
                case Keys.Escape:
                    app.SetDrawing(false);
                    break;
                case Keys.Z:
                    if (e.Control)
                    {
                        app.Undo();
                    }
                    break;
                case Keys.P:
                    app.PickTool(Tool.Pen);
                    break;
                case Keys.A:
                    app.PickTool(Tool.Arrow);
                    break;
                case Keys.R:
                    app.PickTool(Tool.Rect);
                    break;
                case Keys.D1:
                case Keys.NumPad1:
                    app.PickColor(0);
                    break;
                case Keys.D2:
                case Keys.NumPad2:
                    app.PickColor(1);
                    break;
                case Keys.D3:
                case Keys.NumPad3:
                    app.PickColor(2);
                    break;
                case Keys.W:
                    app.PickWidth((State.WidthIndex + 1) % State.Widths.Length);
                    break;
                case Keys.D:
                    app.PickDashed(!State.Dashed);
                    break;
                case Keys.Delete:
                case Keys.Back:
                    app.ClearAll();
                    break;
            }
        }
    }

    // 只用来接全局快捷键的隐藏窗口。
    class HotKeyWindow : NativeWindow, IDisposable
    {
        readonly Action action;

        public HotKeyWindow(Action action)
        {
            this.action = action;
            CreateHandle(new CreateParams());
            Native.RegisterHotKey(Handle, 1, Native.MOD_CONTROL | Native.MOD_ALT, (uint)Keys.D);
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == Native.WM_HOTKEY)
            {
                action();
            }
            base.WndProc(ref m);
        }

        public void Dispose()
        {
            Native.UnregisterHotKey(Handle, 1);
            DestroyHandle();
        }
    }

    class App : ApplicationContext
    {
        public readonly CanvasForm Canvas = new CanvasForm();
        readonly CaptureForm capture;
        readonly NotifyIcon tray = new NotifyIcon();
        readonly ContextMenuStrip menu = new ContextMenuStrip();
        readonly HotKeyWindow hotKey;

        public App()
        {
            capture = new CaptureForm(this);
            tray.Text = "屏幕画笔";
            tray.ContextMenuStrip = menu;
            tray.MouseUp += OnTrayMouseUp;
            tray.Visible = true;
            hotKey = new HotKeyWindow(ToggleDrawing);
            Microsoft.Win32.SystemEvents.DisplaySettingsChanged += OnDisplayChanged;
            RefreshAll();
        }

        void OnTrayMouseUp(object sender, MouseEventArgs e)
        {
            // 左键点托盘图标也弹出菜单（系统默认只有右键弹）。
            if (e.Button != MouseButtons.Left)
            {
                return;
            }
            MethodInfo show = typeof(NotifyIcon).GetMethod("ShowContextMenu", BindingFlags.Instance | BindingFlags.NonPublic);
            if (show != null)
            {
                show.Invoke(tray, null);
            }
        }

        void OnDisplayChanged(object sender, EventArgs e)
        {
            Canvas.Bounds = SystemInformation.VirtualScreen;
            capture.Bounds = SystemInformation.VirtualScreen;
            RefreshAll();
        }

        public void SetDrawing(bool on)
        {
            if (on == State.Drawing)
            {
                RefreshAll();
                return;
            }
            State.Drawing = on;
            State.Current = null;
            if (on)
            {
                Canvas.Bounds = SystemInformation.VirtualScreen;
                capture.Bounds = SystemInformation.VirtualScreen;
                RefreshAll();
                capture.Show();
                capture.Activate();
            }
            else
            {
                capture.Hide();
                RefreshAll();
            }
        }

        public void ToggleDrawing()
        {
            SetDrawing(!State.Drawing);
        }

        public void PickTool(Tool tool)
        {
            State.Tool = tool;
            RefreshAll();
        }

        public void PickColor(int index)
        {
            State.ColorIndex = index;
            RefreshAll();
        }

        public void PickWidth(int index)
        {
            State.WidthIndex = index;
            RefreshAll();
        }

        public void PickDashed(bool dashed)
        {
            State.Dashed = dashed;
            RefreshAll();
        }

        public void Undo()
        {
            if (State.Shapes.Count > 0)
            {
                State.Shapes.RemoveAt(State.Shapes.Count - 1);
            }
            RefreshAll();
        }

        public void ClearAll()
        {
            State.Shapes.Clear();
            State.Current = null;
            RefreshAll();
        }

        // 状态变了：重画画布、托盘图标与菜单。
        void RefreshAll()
        {
            bool show = State.Drawing || State.Shapes.Count > 0;
            if (show && !Canvas.Visible)
            {
                Canvas.Show();
            }
            else if (!show && Canvas.Visible)
            {
                Canvas.Hide();
            }
            Canvas.Invalidate();
            Icon old = tray.Icon;
            tray.Icon = MakeIcon();
            if (old != null)
            {
                old.Dispose();
            }
            BuildMenu();
        }

        static Icon MakeIcon()
        {
            using (Bitmap bitmap = new Bitmap(32, 32))
            {
                using (Graphics g = Graphics.FromImage(bitmap))
                {
                    g.SmoothingMode = SmoothingMode.AntiAlias;
                    g.Clear(Color.Transparent);
                    Color color = State.Drawing ? State.Colors[State.ColorIndex] : Color.White;
                    // 先画一圈深色描边，浅色和深色的任务栏上都看得清。
                    using (Pen edge = new Pen(Color.FromArgb(40, 40, 40), 9f))
                    {
                        edge.StartCap = LineCap.Round;
                        edge.EndCap = LineCap.Round;
                        g.DrawLine(edge, 7, 25, 24, 8);
                    }
                    using (Pen pen = new Pen(color, 5f))
                    {
                        pen.StartCap = LineCap.Round;
                        pen.EndCap = LineCap.Round;
                        g.DrawLine(pen, 7, 25, 24, 8);
                    }
                }
                IntPtr handle = bitmap.GetHicon();
                Icon icon = (Icon)Icon.FromHandle(handle).Clone();
                Native.DestroyIcon(handle);
                return icon;
            }
        }

        static Image Swatch(Color color)
        {
            Bitmap bitmap = new Bitmap(16, 16);
            using (Graphics g = Graphics.FromImage(bitmap))
            {
                g.Clear(Color.Transparent);
                using (Brush brush = new SolidBrush(color))
                {
                    g.FillRectangle(brush, 2, 2, 12, 12);
                }
            }
            return bitmap;
        }

        ToolStripMenuItem Item(string text, EventHandler onClick, bool isChecked)
        {
            ToolStripMenuItem item = new ToolStripMenuItem(text);
            item.Checked = isChecked;
            item.Click += onClick;
            return item;
        }

        void BuildMenu()
        {
            menu.Items.Clear();
            menu.Items.Add(Item("画笔", delegate { PickTool(Tool.Pen); SetDrawing(true); }, State.Drawing && State.Tool == Tool.Pen));
            menu.Items.Add(Item("画箭头", delegate { PickTool(Tool.Arrow); SetDrawing(true); }, State.Drawing && State.Tool == Tool.Arrow));
            menu.Items.Add(Item("画方块", delegate { PickTool(Tool.Rect); SetDrawing(true); }, State.Drawing && State.Tool == Tool.Rect));
            if (State.Drawing)
            {
                menu.Items.Add(Item("结束画图（Esc）", delegate { SetDrawing(false); }, false));
            }
            menu.Items.Add(new ToolStripSeparator());
            for (int i = 0; i < State.Colors.Length; i++)
            {
                int index = i;
                ToolStripMenuItem color = Item(State.ColorNames[i] + (State.ColorIndex == i ? "  ✓" : ""), delegate { PickColor(index); }, false);
                color.Image = Swatch(State.Colors[i]);
                menu.Items.Add(color);
            }
            menu.Items.Add(new ToolStripSeparator());
            for (int i = 0; i < State.Widths.Length; i++)
            {
                int index = i;
                menu.Items.Add(Item("粗细：" + State.Widths[i].Name, delegate { PickWidth(index); }, State.WidthIndex == i));
            }
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(Item("方块边框：实线", delegate { PickDashed(false); }, !State.Dashed));
            menu.Items.Add(Item("方块边框：虚线", delegate { PickDashed(true); }, State.Dashed));
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(Item("撤销上一个", delegate { Undo(); }, false));
            menu.Items.Add(Item("清空全部", delegate { ClearAll(); }, false));
            menu.Items.Add(new ToolStripSeparator());
            ToolStripMenuItem tip = new ToolStripMenuItem("快捷键 Ctrl+Alt+D：开始/结束画图");
            tip.Enabled = false;
            menu.Items.Add(tip);
            menu.Items.Add(Item("退出屏幕画笔", delegate { Quit(); }, false));
        }

        void Quit()
        {
            tray.Visible = false;
            hotKey.Dispose();
            ExitThread();
        }
    }

    static class Program
    {
        [STAThread]
        static void Main()
        {
            bool created;
            using (Mutex mutex = new Mutex(true, "ScreenDraw.SingleInstance", out created))
            {
                if (!created)
                {
                    return;
                }
                Native.SetProcessDPIAware();
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new App());
            }
        }
    }
}
