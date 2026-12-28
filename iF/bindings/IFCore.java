// JNI glue: `ifcm bindings` builds dist/libifcore_jni.so exporting
// Java_IFCore_* symbols (see ifcore_jni.zig), all 50 ABI
// functions. Put dist/ on java.library.path. The class must
// stay in the default package named IFCore, or the JNI symbol
// names change. PartInfo: <name>Info() returns
// long[]{size, version}; <name>InfoName() returns the name.
public final class IFCore {
    static { System.loadLibrary("ifcore_jni"); }
    public static native int illcaVersion();
    public static native long[] illcaInfo();
    public static native String illcaInfoName();
    public static native int finVersion();
    public static native long[] finInfo();
    public static native String finInfoName();
    public static native int ifVersion();
    public static native String versionString();
    public static native String errorString(int a0);
    public static native int init();
    public static native void deinit();
    public static native int isInitialized();
    public static native int partCount();
    public static native String partName(int a0);
    public static native int selectParts(int a0);
    public static native int selectedParts();
    public static native int templateRegister(String a0);
    public static native int registeredPartCount();
    public static native void cacheRecord(int a0);
    public static native long cacheHits();
    public static native long cacheMisses();
    public static native void setJit(int a0);
    public static native int getJit();
    public static native void setMemoryLimitMb(int a0);
    public static native int getMemoryLimitMb();
    public static native void setCacheLimitMb(int a0);
    public static native int getCacheLimitMb();
    public static native void setTor(int a0);
    public static native int getTor();
    public static native int partInfoSize();
    public static native int templateAnswer();
    public static native String templateName();
    public static native String templateVersion();
    public static native int templateVersionCode();
    public static native long[] templateInfo();
    public static native String templateInfoName();
    public static native int templateCapabilities();
    public static native int templateInit();
    public static native void templateDeinit();
    public static native int templateIsInitialized();
    public static native int templateInitCount();
    public static native int templateLastError();
    public static native void templateSetJit(int a0);
    public static native int templateGetJit();
    public static native void templateSetMemoryLimitMb(int a0);
    public static native int templateGetMemoryLimitMb();
    public static native void templateSetCacheLimitMb(int a0);
    public static native int templateGetCacheLimitMb();
    public static native void templateSetTor(int a0);
    public static native int templateGetTor();
    public static native int templateEval(String a0);
    public static native int templateEvalInto(String a0, byte[] a1);
    public static native int templateRender(String a0, int a1, int a2);
}
