// All 50 ABI functions (ifcore.h): 47 direct declarations plus
// the three PartInfo values through the if_*_info_into wrapper
// exports, which write into caller storage. Check the size
// field against partInfoSize() before trusting name/version.
import 'dart:ffi';
import 'dart:io';

final _lib = DynamicLibrary.open(_libPath());

String _libPath() {
  final path = Platform.environment['IFCORE_LIB'];
  if (path != null && path.isEmpty) {
    throw StateError('IFCORE_LIB is set but empty');
  }
  return path ?? 'libifcore.so';
}
final illcaVersion =
    _lib.lookupFunction<Uint32 Function(), int Function()>('illca_version');
final finVersion =
    _lib.lookupFunction<Uint32 Function(), int Function()>('fin_version');
final version =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_version');
final versionString =
    _lib.lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>('if_version_string');
final errorString =
    _lib.lookupFunction<Pointer<Uint8> Function(Int32), Pointer<Uint8> Function(int)>('if_error_string');
final init =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_init');
final deinit =
    _lib.lookupFunction<Void Function(), void Function()>('if_deinit');
final isInitialized =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_is_initialized');
final partCount =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_part_count');
final partName =
    _lib.lookupFunction<Pointer<Uint8> Function(Uint32), Pointer<Uint8> Function(int)>('if_part_name');
final selectParts =
    _lib.lookupFunction<Uint32 Function(Uint32), int Function(int)>('if_select_parts');
final selectedParts =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_selected_parts');
final templateRegister =
    _lib.lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('if_template_register');
final registeredPartCount =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_registered_part_count');
final cacheRecord =
    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_cache_record');
final cacheHits =
    _lib.lookupFunction<Uint64 Function(), int Function()>('if_cache_hits');
final cacheMisses =
    _lib.lookupFunction<Uint64 Function(), int Function()>('if_cache_misses');
final setJit =
    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_set_jit');
final getJit =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_get_jit');
final setMemoryLimitMb =
    _lib.lookupFunction<Void Function(Uint32), void Function(int)>('if_set_memory_limit_mb');
final getMemoryLimitMb =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_get_memory_limit_mb');
final setCacheLimitMb =
    _lib.lookupFunction<Void Function(Uint32), void Function(int)>('if_set_cache_limit_mb');
final getCacheLimitMb =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_get_cache_limit_mb');
final setTor =
    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_set_tor');
final getTor =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_get_tor');
final partInfoSize =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_part_info_size');
final templateAnswer =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_answer');
final templateName =
    _lib.lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>('if_template_name');
final templateVersion =
    _lib.lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>('if_template_version');
final templateVersionCode =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_version_code');
final templateCapabilities =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_capabilities');
final templateInit =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_init');
final templateDeinit =
    _lib.lookupFunction<Void Function(), void Function()>('if_template_deinit');
final templateIsInitialized =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_is_initialized');
final templateInitCount =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_init_count');
final templateLastError =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_last_error');
final templateSetJit =
    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_template_set_jit');
final templateGetJit =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_get_jit');
final templateSetMemoryLimitMb =
    _lib.lookupFunction<Void Function(Uint32), void Function(int)>('if_template_set_memory_limit_mb');
final templateGetMemoryLimitMb =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_get_memory_limit_mb');
final templateSetCacheLimitMb =
    _lib.lookupFunction<Void Function(Uint32), void Function(int)>('if_template_set_cache_limit_mb');
final templateGetCacheLimitMb =
    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_get_cache_limit_mb');
final templateSetTor =
    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_template_set_tor');
final templateGetTor =
    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_get_tor');
final templateEval =
    _lib.lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('if_template_eval');
final templateEvalInto =
    _lib.lookupFunction<Int32 Function(Pointer<Uint8>, Pointer<Uint8>, IntPtr), int Function(Pointer<Uint8>, Pointer<Uint8>, int)>('if_template_eval_into');
final templateRender =
    _lib.lookupFunction<Int32 Function(Pointer<Uint8>, Uint32, Uint32), int Function(Pointer<Uint8>, int, int)>('if_template_render');
final class PartInfo extends Struct {
  @Uint32()
  external int size;
  external Pointer<Uint8> name;
  @Uint32()
  external int version;
}

final illcaInfoInto = _lib.lookupFunction<
    Int32 Function(Pointer<PartInfo>),
    int Function(Pointer<PartInfo>)>('if_illca_info_into');
final finInfoInto = _lib.lookupFunction<
    Int32 Function(Pointer<PartInfo>),
    int Function(Pointer<PartInfo>)>('if_fin_info_into');
final templateInfoInto = _lib.lookupFunction<
    Int32 Function(Pointer<PartInfo>),
    int Function(Pointer<PartInfo>)>('if_template_info_into');

// A stale library with a different PartInfo layout must fail at
// load, not hand shifted fields to the first info caller.
final _layoutCheck = () {
  if (sizeOf<PartInfo>() != partInfoSize()) {
    throw StateError('if_part_info layout mismatch: lib size '
        '${partInfoSize()}, binding size ${sizeOf<PartInfo>()}');
  }
  return true;
}();
