;; Wasm host imports for the iF C ABI (host provides these).
(module
  (import "ifcore" "illca_version" (func $illca_version (result i32)))
  (import "ifcore" "fin_version" (func $fin_version (result i32)))
  (import "ifcore" "if_version" (func $if_version (result i32)))
  (export "illca_version" (func $illca_version))
  (export "fin_version" (func $fin_version))
  (export "if_version" (func $if_version)))
