// JNI glue: `ifcm bindings` builds dist/libifcore_jni.so exporting
// Java_IFCore_* symbols (see ifcore_jni.zig), all 50 ABI
// functions. Put dist/ on java.library.path. @JvmStatic makes
// these static methods of class IFCore (default package);
// moving the class changes JNI symbols. PartInfo:
// <name>Info() returns longArrayOf(size, version).
object IFCore {
    init { System.loadLibrary("ifcore_jni") }
    @JvmStatic external fun illcaVersion(): Int
    @JvmStatic external fun illcaInfo(): LongArray?
    @JvmStatic external fun illcaInfoName(): String?
    @JvmStatic external fun finVersion(): Int
    @JvmStatic external fun finInfo(): LongArray?
    @JvmStatic external fun finInfoName(): String?
    @JvmStatic external fun ifVersion(): Int
    @JvmStatic external fun versionString(): String?
    @JvmStatic external fun errorString(a0: Int): String?
    @JvmStatic external fun init(): Int
    @JvmStatic external fun deinit(): Unit
    @JvmStatic external fun isInitialized(): Int
    @JvmStatic external fun partCount(): Int
    @JvmStatic external fun partName(a0: Int): String?
    @JvmStatic external fun selectParts(a0: Int): Int
    @JvmStatic external fun selectedParts(): Int
    @JvmStatic external fun templateRegister(a0: String?): Int
    @JvmStatic external fun registeredPartCount(): Int
    @JvmStatic external fun cacheRecord(a0: Int): Unit
    @JvmStatic external fun cacheHits(): Long
    @JvmStatic external fun cacheMisses(): Long
    @JvmStatic external fun setJit(a0: Int): Unit
    @JvmStatic external fun getJit(): Int
    @JvmStatic external fun setMemoryLimitMb(a0: Int): Unit
    @JvmStatic external fun getMemoryLimitMb(): Int
    @JvmStatic external fun setCacheLimitMb(a0: Int): Unit
    @JvmStatic external fun getCacheLimitMb(): Int
    @JvmStatic external fun setTor(a0: Int): Unit
    @JvmStatic external fun getTor(): Int
    @JvmStatic external fun partInfoSize(): Int
    @JvmStatic external fun templateAnswer(): Int
    @JvmStatic external fun templateName(): String?
    @JvmStatic external fun templateVersion(): String?
    @JvmStatic external fun templateVersionCode(): Int
    @JvmStatic external fun templateInfo(): LongArray?
    @JvmStatic external fun templateInfoName(): String?
    @JvmStatic external fun templateCapabilities(): Int
    @JvmStatic external fun templateInit(): Int
    @JvmStatic external fun templateDeinit(): Unit
    @JvmStatic external fun templateIsInitialized(): Int
    @JvmStatic external fun templateInitCount(): Int
    @JvmStatic external fun templateLastError(): Int
    @JvmStatic external fun templateSetJit(a0: Int): Unit
    @JvmStatic external fun templateGetJit(): Int
    @JvmStatic external fun templateSetMemoryLimitMb(a0: Int): Unit
    @JvmStatic external fun templateGetMemoryLimitMb(): Int
    @JvmStatic external fun templateSetCacheLimitMb(a0: Int): Unit
    @JvmStatic external fun templateGetCacheLimitMb(): Int
    @JvmStatic external fun templateSetTor(a0: Int): Unit
    @JvmStatic external fun templateGetTor(): Int
    @JvmStatic external fun templateEval(a0: String?): Int
    @JvmStatic external fun templateEvalInto(a0: String?, a1: ByteArray?): Int
    @JvmStatic external fun templateRender(a0: String?, a1: Int, a2: Int): Int
}
