// JNI glue: `ifcm bindings` builds dist/libifcore_jni.so. A Scala
// object's native methods live on class IFCore$, so the glue
// exports Java_IFCore_00024_* symbols (see ifcore_jni.zig),
// all 50 ABI functions. Put dist/ on java.library.path.
// Default package assumed. PartInfo: <name>Info() returns
// Array(size, version); <name>InfoName() returns the name.
object IFCore {
  System.loadLibrary("ifcore_jni")
  @native def illcaVersion(): Int
  @native def illcaInfo(): Array[Long]
  @native def illcaInfoName(): String
  @native def finVersion(): Int
  @native def finInfo(): Array[Long]
  @native def finInfoName(): String
  @native def ifVersion(): Int
  @native def versionString(): String
  @native def errorString(a0: Int): String
  @native def init(): Int
  @native def deinit(): Unit
  @native def isInitialized(): Int
  @native def partCount(): Int
  @native def partName(a0: Int): String
  @native def selectParts(a0: Int): Int
  @native def selectedParts(): Int
  @native def templateRegister(a0: String): Int
  @native def registeredPartCount(): Int
  @native def cacheRecord(a0: Int): Unit
  @native def cacheHits(): Long
  @native def cacheMisses(): Long
  @native def setJit(a0: Int): Unit
  @native def getJit(): Int
  @native def setMemoryLimitMb(a0: Int): Unit
  @native def getMemoryLimitMb(): Int
  @native def setCacheLimitMb(a0: Int): Unit
  @native def getCacheLimitMb(): Int
  @native def setTor(a0: Int): Unit
  @native def getTor(): Int
  @native def partInfoSize(): Int
  @native def templateAnswer(): Int
  @native def templateName(): String
  @native def templateVersion(): String
  @native def templateVersionCode(): Int
  @native def templateInfo(): Array[Long]
  @native def templateInfoName(): String
  @native def templateCapabilities(): Int
  @native def templateInit(): Int
  @native def templateDeinit(): Unit
  @native def templateIsInitialized(): Int
  @native def templateInitCount(): Int
  @native def templateLastError(): Int
  @native def templateSetJit(a0: Int): Unit
  @native def templateGetJit(): Int
  @native def templateSetMemoryLimitMb(a0: Int): Unit
  @native def templateGetMemoryLimitMb(): Int
  @native def templateSetCacheLimitMb(a0: Int): Unit
  @native def templateGetCacheLimitMb(): Int
  @native def templateSetTor(a0: Int): Unit
  @native def templateGetTor(): Int
  @native def templateEval(a0: String): Int
  @native def templateEvalInto(a0: String, a1: Array[Byte]): Int
  @native def templateRender(a0: String, a1: Int, a2: Int): Int
}
