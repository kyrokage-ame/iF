{-# LANGUAGE ForeignFunctionInterface #-}
-- All 50 ABI functions (ifcore.h): 47 direct declarations plus
-- the three PartInfo values through the if_*_info_into wrapper
-- exports (Haskell FFI cannot return a struct by value). The
-- wrapper writes into caller storage; check the size field
-- against partInfoSize before trusting name/version.
-- Link with -lifcore.
module IFCore where
import Foreign.C.String (CString)
import Foreign.C.Types
import Foreign.Ptr (Ptr)
import Foreign.Storable (Storable (..), peekByteOff, pokeByteOff)
foreign import ccall "illca_version" illcaVersion :: IO CUInt
foreign import ccall "fin_version" finVersion :: IO CUInt
foreign import ccall "if_version" version :: IO CUInt
foreign import ccall "if_version_string" versionString :: IO CString
foreign import ccall "if_error_string" errorString :: CInt -> IO CString
foreign import ccall "if_init" init :: IO CInt
foreign import ccall "if_deinit" deinit :: IO ()
foreign import ccall "if_is_initialized" isInitialized :: IO CInt
foreign import ccall "if_part_count" partCount :: IO CUInt
foreign import ccall "if_part_name" partName :: CUInt -> IO CString
foreign import ccall "if_select_parts" selectParts :: CUInt -> IO CUInt
foreign import ccall "if_selected_parts" selectedParts :: IO CUInt
foreign import ccall "if_template_register" templateRegister :: CString -> IO CInt
foreign import ccall "if_registered_part_count" registeredPartCount :: IO CUInt
foreign import ccall "if_cache_record" cacheRecord :: CInt -> IO ()
foreign import ccall "if_cache_hits" cacheHits :: IO CULLong
foreign import ccall "if_cache_misses" cacheMisses :: IO CULLong
foreign import ccall "if_set_jit" setJit :: CInt -> IO ()
foreign import ccall "if_get_jit" getJit :: IO CInt
foreign import ccall "if_set_memory_limit_mb" setMemoryLimitMb :: CUInt -> IO ()
foreign import ccall "if_get_memory_limit_mb" getMemoryLimitMb :: IO CUInt
foreign import ccall "if_set_cache_limit_mb" setCacheLimitMb :: CUInt -> IO ()
foreign import ccall "if_get_cache_limit_mb" getCacheLimitMb :: IO CUInt
foreign import ccall "if_set_tor" setTor :: CInt -> IO ()
foreign import ccall "if_get_tor" getTor :: IO CInt
foreign import ccall "if_part_info_size" partInfoSize :: IO CUInt
foreign import ccall "if_template_answer" templateAnswer :: IO CInt
foreign import ccall "if_template_name" templateName :: IO CString
foreign import ccall "if_template_version" templateVersion :: IO CString
foreign import ccall "if_template_version_code" templateVersionCode :: IO CUInt
foreign import ccall "if_template_capabilities" templateCapabilities :: IO CUInt
foreign import ccall "if_template_init" templateInit :: IO CInt
foreign import ccall "if_template_deinit" templateDeinit :: IO ()
foreign import ccall "if_template_is_initialized" templateIsInitialized :: IO CInt
foreign import ccall "if_template_init_count" templateInitCount :: IO CUInt
foreign import ccall "if_template_last_error" templateLastError :: IO CInt
foreign import ccall "if_template_set_jit" templateSetJit :: CInt -> IO ()
foreign import ccall "if_template_get_jit" templateGetJit :: IO CInt
foreign import ccall "if_template_set_memory_limit_mb" templateSetMemoryLimitMb :: CUInt -> IO ()
foreign import ccall "if_template_get_memory_limit_mb" templateGetMemoryLimitMb :: IO CUInt
foreign import ccall "if_template_set_cache_limit_mb" templateSetCacheLimitMb :: CUInt -> IO ()
foreign import ccall "if_template_get_cache_limit_mb" templateGetCacheLimitMb :: IO CUInt
foreign import ccall "if_template_set_tor" templateSetTor :: CInt -> IO ()
foreign import ccall "if_template_get_tor" templateGetTor :: IO CInt
foreign import ccall "if_template_eval" templateEval :: CString -> IO CInt
foreign import ccall "if_template_eval_into" templateEvalInto :: CString -> Ptr CChar -> CSize -> IO CInt
foreign import ccall "if_template_render" templateRender :: CString -> CUInt -> CUInt -> IO CInt
data PartInfo = PartInfo
  { partInfoSizeField :: CUInt
  , partInfoName :: CString
  , partInfoVersion :: CUInt
  }
-- The wrapper writes the C struct into caller storage, so the
-- record needs the C layout (size, padding, name, version) via
-- Storable; the boxed heap representation is not that layout,
-- and sizeOf must include the tail padding the wrapper writes.
partInfoNameOffset :: Int
partInfoNameOffset = alignment (undefined :: CString)
instance Storable PartInfo where
  sizeOf _ =
    let raw = partInfoNameOffset + sizeOf (undefined :: CString)
              + sizeOf (undefined :: CUInt)
        align = alignment (undefined :: CString)
    in ((raw + align - 1) `div` align) * align
  alignment _ = alignment (undefined :: CString)
  peek ptr = do
    size <- peekByteOff ptr 0
    name <- peekByteOff ptr partInfoNameOffset
    version <- peekByteOff ptr
                 (partInfoNameOffset + sizeOf (undefined :: CString))
    return (PartInfo size name version)
  poke ptr (PartInfo size name version) = do
    pokeByteOff ptr 0 size
    pokeByteOff ptr partInfoNameOffset name
    pokeByteOff ptr
      (partInfoNameOffset + sizeOf (undefined :: CString)) version
foreign import ccall "if_illca_info_into" illcaInfoInto :: Ptr PartInfo -> IO CInt
foreign import ccall "if_fin_info_into" finInfoInto :: Ptr PartInfo -> IO CInt
foreign import ccall "if_template_info_into" templateInfoInto :: Ptr PartInfo -> IO CInt
