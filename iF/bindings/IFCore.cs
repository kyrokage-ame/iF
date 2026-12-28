using System;
using System.Runtime.InteropServices;
// Full 50-export ABI declarations (ifcore.h); string returns are
// IntPtr for Marshal.PtrToStringAnsi. libifcore must be on the
// loader path (dist/ after `ifcm bindings`).
public static class IFCore {
    [StructLayout(LayoutKind.Sequential)]
    public struct PartInfo {
        public uint Size;
        public IntPtr Name;
        public uint Version;
    }
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint illca_version();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern PartInfo illca_info();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint fin_version();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern PartInfo fin_info();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_version();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern IntPtr if_version_string();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern IntPtr if_error_string(int a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_init();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_deinit();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_is_initialized();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_part_count();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern IntPtr if_part_name(uint a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_select_parts(uint a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_selected_parts();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_register(string a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_registered_part_count();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_cache_record(int a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern ulong if_cache_hits();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern ulong if_cache_misses();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_set_jit(int a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_get_jit();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_set_memory_limit_mb(uint a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_get_memory_limit_mb();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_set_cache_limit_mb(uint a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_get_cache_limit_mb();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_set_tor(int a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_get_tor();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_part_info_size();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_answer();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern IntPtr if_template_name();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern IntPtr if_template_version();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_template_version_code();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern PartInfo if_template_info();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_template_capabilities();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_init();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_template_deinit();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_is_initialized();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_template_init_count();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_last_error();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_template_set_jit(int a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_get_jit();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_template_set_memory_limit_mb(uint a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_template_get_memory_limit_mb();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_template_set_cache_limit_mb(uint a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern uint if_template_get_cache_limit_mb();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern void if_template_set_tor(int a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_get_tor();
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_eval(string a0);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_eval_into(string a0, IntPtr a1, UIntPtr a2);
    [DllImport("ifcore", CallingConvention = CallingConvention.Cdecl)]
    public static extern int if_template_render(string a0, uint a1, uint a2);
    // The raw string externs above truncate at an embedded
    // NUL during Ansi marshaling; these wrappers refuse a
    // null or NUL-bearing argument instead of evaluating a
    // prefix of what the caller wrote.
    private static string CheckedArg(string a0) {
        if (a0 == null) throw new ArgumentNullException(nameof(a0));
        if (a0.IndexOf('\0') >= 0)
            throw new ArgumentException(
                "argument contains an embedded NUL", nameof(a0));
        return a0;
    }
    public static int TemplateRegister(string a0) =>
        if_template_register(CheckedArg(a0));
    public static int TemplateEval(string a0) =>
        if_template_eval(CheckedArg(a0));
    public static int TemplateEvalInto(string a0, IntPtr a1,
            UIntPtr a2) =>
        if_template_eval_into(CheckedArg(a0), a1, a2);
    public static int TemplateRender(string a0, uint a1,
            uint a2) =>
        if_template_render(CheckedArg(a0), a1, a2);
    public static string VersionString() =>
        Marshal.PtrToStringAnsi(if_version_string())
        ?? throw new InvalidOperationException(
            "if_version_string returned NULL");
    // Refuse a layout this binding does not understand instead of
    // reading shifted fields.
    private static (string Name, uint Version) Checked(PartInfo info) {
        int expected = Marshal.SizeOf<PartInfo>();
        if (info.Size != expected || info.Size != if_part_info_size())
            throw new InvalidOperationException(
                $"if_part_info layout mismatch: lib {info.Size}, binding {expected}");
        return (Marshal.PtrToStringAnsi(info.Name)
            ?? throw new InvalidOperationException(
                "if_part_info name is NULL"), info.Version);
    }
    public static (string Name, uint Version) IllcaInfo() => Checked(illca_info());
    public static (string Name, uint Version) FinInfo() => Checked(fin_info());
    public static (string Name, uint Version) TemplateInfo() => Checked(if_template_info());
}
