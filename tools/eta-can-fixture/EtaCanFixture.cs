// Windows x64 companion for the ETA-CORE3576 shell test. Use the manufacturer's
// x64 ControlCAN.dll next to this executable, with both channels at 500 kbit/s.
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

class EtaCanFixture
{
    const uint Device = 4, Index = 0;
    const string Dll = "ControlCAN.dll";
    [StructLayout(LayoutKind.Sequential)]
    struct Config
    {
        public uint Code, Mask, Reserved;
        public byte Filter, Timing0, Timing1, Mode;
    }
    [StructLayout(LayoutKind.Explicit, Size = 24)]
    struct Frame
    {
        [FieldOffset(0)] public uint Id;
        [FieldOffset(10)] public byte Remote;
        [FieldOffset(11)] public byte Extended;
        [FieldOffset(12)] public byte Length;
        [FieldOffset(13)] public byte First;
        [FieldOffset(14)] public byte Second;
    }
    [DllImport(Dll)] static extern uint VCI_OpenDevice(uint d, uint i, uint r);
    [DllImport(Dll)] static extern uint VCI_CloseDevice(uint d, uint i);
    [DllImport(Dll)] static extern uint VCI_ReadBoardInfo(uint d, uint i, [Out] byte[] data);
    [DllImport(Dll)] static extern uint VCI_InitCAN(uint d, uint i, uint ch, ref Config settings);
    [DllImport(Dll)] static extern uint VCI_StartCAN(uint d, uint i, uint ch);
    [DllImport(Dll)] static extern uint VCI_ResetCAN(uint d, uint i, uint ch);
    [DllImport(Dll)] static extern uint VCI_Receive(uint d, uint i, uint ch, [Out] Frame[] frames, uint count, int timeout);
    [DllImport(Dll)] static extern uint VCI_Transmit(uint d, uint i, uint ch, ref Frame frame, uint count);
    static volatile bool stop;

    static void Check(uint rc, string op)
    {
        if (rc != 1) throw new InvalidOperationException(op + " failed: " + rc);
    }

    static void Respond(uint channel, Frame f)
    {
        if (f.Extended != 0 || f.Remote != 0 || f.Length != 2) return;
        if (f.Id != 0x123 && f.Id != 0x124) return;
        Console.WriteLine("CAN{0} RX {1:X3}#{2:X2}{3:X2}", channel + 1, f.Id, f.First, f.Second);
        // Both channels see the same bus. Each replies only to its own challenge.
        if (channel == 0 && f.Id == 0x123 && f.First == 0xAA && f.Second == 0x55)
            f = new Frame { Id = 0x321, Length = 2, First = 0x55, Second = 0xAA };
        else if (channel == 1 && f.Id == 0x124 && f.First == 0xA5 && f.Second == 0x5A)
            f = new Frame { Id = 0x322, Length = 2, First = 0x5A, Second = 0xA5 };
        else return;
        Check(VCI_Transmit(Device, Index, channel, ref f, 1), "Transmit");
        Console.WriteLine("CAN{0} TX {1:X3}#{2:X2}{3:X2}", channel + 1, f.Id, f.First, f.Second);
    }

    static int Run(string[] args)
    {
        bool infoOnly = args.Length == 1 && args[0] == "--info";
        int seconds = 0;
        if (!infoOnly && args.Length != 0 && (args.Length != 2 || args[0] != "--seconds" ||
            !int.TryParse(args[1], out seconds) || seconds < 1))
            throw new ArgumentException("Usage: EtaCanFixture.exe [--info | --seconds N]");
        Check(VCI_OpenDevice(Device, Index, 0), "Open device (close any other CAN tool)");
        uint started = 0;
        try {
            byte[] data = new byte[256];
            Check(VCI_ReadBoardInfo(Device, Index, data), "Read board info");
            int channels = data[10];
            Console.WriteLine("Device: {0}  Channels: {1}", Encoding.ASCII.GetString(data,31,40).Split('\0')[0].Trim(), channels);
            if (infoOnly) return 0;
            if (channels != 1 && channels != 2) throw new Exception("Unsupported channel count");
            var config = new Config { Mask = 0xFFFFFFFF, Filter = 1, Timing0 = 0x00, Timing1 = 0x1C, Mode = 0 };
            for (uint ch = 0; ch < channels; ++ch) {
                Check(VCI_InitCAN(Device, Index, ch, ref config), "Initialize CAN" + (ch+1));
                Check(VCI_StartCAN(Device, Index, ch), "Start CAN" + (ch+1));
                ++started;
            }
            Console.CancelKeyPress += (sender,e) => { e.Cancel = true; stop = true; };
            Console.WriteLine("READY 500 kbit/s  CAN1 -> CN1  CAN2 -> CN2  Ctrl+C to exit");
            var timer = Stopwatch.StartNew();
            Frame[] frames = new Frame[64];
            while (!stop && (seconds == 0 || timer.Elapsed.TotalSeconds < seconds)) {
                for (uint ch = 0; ch < started; ++ch) {
                    uint n = VCI_Receive(Device, Index, ch, frames, (uint)frames.Length, 0);
                    if (n > frames.Length) throw new Exception("Receive failed, check USB connection");
                    for (uint j = 0; j < n; ++j) Respond(ch, frames[j]);
                }
                Thread.Sleep(3);
            }
            return 0;
        } finally {
            for (uint ch = 0; ch < started; ++ch) VCI_ResetCAN(Device, Index, ch);
            VCI_CloseDevice(Device, Index);
        }
    }
    static int Main(string[] args)
    {
        try { return Run(args); }
        catch (Exception ex) { Console.Error.WriteLine(ex.Message); return 1; }
    }
}
