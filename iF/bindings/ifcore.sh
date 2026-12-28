#!/bin/sh
# Shell has no direct FFI; call through the python3 ctypes bridge.
# IFCORE_LIB must point at libifcore.so.
python3 -c "import ctypes,os,sys; p=os.environ.get('IFCORE_LIB'); sys.exit('IFCORE_LIB must point at libifcore.so') if not p else print(ctypes.CDLL(p).illca_version())"
