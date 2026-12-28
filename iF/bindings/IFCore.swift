// Full ABI via the CIfCore module (all 50 exports in
// ifcore.h are callable directly); wrappers cover a subset. The CIfCore module comes
// from module.modulemap in this directory (see its build line);
// without that module on the search path this file fails to
// compile instead of failing at link time with missing symbols.
import CIfCore

public func illcaVersion() -> UInt32 { illca_version() }
public func finVersion() -> UInt32 { fin_version() }
public func ifVersion() -> UInt32 { if_version() }
public func templateAnswer() -> Int32 { if_template_answer() }
public func versionString() -> String {
    guard let text = if_version_string() else {
        preconditionFailure("if_version_string returned NULL")
    }
    return String(cString: text)
}
public func illcaInfo() -> (size: UInt32, name: String, version: UInt32) {
    let info = illca_info()
    guard info.size == if_part_info_size(),
          info.size == UInt32(MemoryLayout<if_part_info>.size),
          let name = info.name else {
        preconditionFailure("if_part_info layout mismatch or NULL name")
    }
    return (info.size, String(cString: name), info.version)
}
