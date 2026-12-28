// Node N-API addon, all 50 ABI functions: `ifcm bindings`
// builds dist/ifcore.node (see ifcore_napi.zig). Set
// IFCORE_NODE to its path to override. Fails loudly when the
// addon is missing instead of pretending.
const path = require('path');
// An explicit IFCORE_NODE is a contract: empty, or a path that
// fails to load, must fail here instead of silently loading a
// different addon from a fallback candidate.
let addon = null;
let lastError = null;
if (process.env.IFCORE_NODE !== undefined) {
  if (!process.env.IFCORE_NODE) {
    throw new Error('IFCORE_NODE is set but empty');
  }
  addon = require(process.env.IFCORE_NODE);
} else {
  const candidates = [
    path.join(__dirname, 'ifcore.node'),
    path.join(__dirname, '..', '..', 'dist', 'ifcore.node'),
  ];
  for (const candidate of candidates) {
    try { addon = require(candidate); break; } catch (e) { lastError = e; }
  }
  if (!addon) {
    throw new Error('ifcore.node not found (run `ifcm bindings`, or set ' +
      'IFCORE_NODE): ' + (lastError && lastError.message));
  }
}
// A stale addon missing exports would surface as undefined
// functions at call time; refuse it at load instead.
for (const name of [
  'illcaVersion', 'illcaInfo', 'finVersion', 'finInfo', 'ifVersion',
  'versionString', 'errorString', 'init', 'deinit', 'isInitialized',
  'partCount', 'partName', 'selectParts', 'selectedParts',
  'templateRegister', 'registeredPartCount', 'cacheRecord',
  'cacheHits', 'cacheMisses', 'setJit', 'getJit', 'setMemoryLimitMb',
  'getMemoryLimitMb', 'setCacheLimitMb', 'getCacheLimitMb', 'setTor',
  'getTor', 'partInfoSize', 'templateAnswer', 'templateName',
  'templateVersion', 'templateVersionCode', 'templateInfo',
  'templateCapabilities', 'templateInit', 'templateDeinit',
  'templateIsInitialized', 'templateInitCount', 'templateLastError',
  'templateSetJit', 'templateGetJit', 'templateSetMemoryLimitMb',
  'templateGetMemoryLimitMb', 'templateSetCacheLimitMb',
  'templateGetCacheLimitMb', 'templateSetTor', 'templateGetTor',
  'templateEval', 'templateEvalInto', 'templateRender',
]) {
  if (typeof addon[name] !== 'function') {
    throw new Error('ifcore.node is missing export: ' + name);
  }
}
module.exports = {
  illcaVersion: addon.illcaVersion,
  illcaInfo: addon.illcaInfo,
  finVersion: addon.finVersion,
  finInfo: addon.finInfo,
  ifVersion: addon.ifVersion,
  versionString: addon.versionString,
  errorString: addon.errorString,
  init: addon.init,
  deinit: addon.deinit,
  isInitialized: addon.isInitialized,
  partCount: addon.partCount,
  partName: addon.partName,
  selectParts: addon.selectParts,
  selectedParts: addon.selectedParts,
  templateRegister: addon.templateRegister,
  registeredPartCount: addon.registeredPartCount,
  cacheRecord: addon.cacheRecord,
  cacheHits: addon.cacheHits,
  cacheMisses: addon.cacheMisses,
  setJit: addon.setJit,
  getJit: addon.getJit,
  setMemoryLimitMb: addon.setMemoryLimitMb,
  getMemoryLimitMb: addon.getMemoryLimitMb,
  setCacheLimitMb: addon.setCacheLimitMb,
  getCacheLimitMb: addon.getCacheLimitMb,
  setTor: addon.setTor,
  getTor: addon.getTor,
  partInfoSize: addon.partInfoSize,
  templateAnswer: addon.templateAnswer,
  templateName: addon.templateName,
  templateVersion: addon.templateVersion,
  templateVersionCode: addon.templateVersionCode,
  templateInfo: addon.templateInfo,
  templateCapabilities: addon.templateCapabilities,
  templateInit: addon.templateInit,
  templateDeinit: addon.templateDeinit,
  templateIsInitialized: addon.templateIsInitialized,
  templateInitCount: addon.templateInitCount,
  templateLastError: addon.templateLastError,
  templateSetJit: addon.templateSetJit,
  templateGetJit: addon.templateGetJit,
  templateSetMemoryLimitMb: addon.templateSetMemoryLimitMb,
  templateGetMemoryLimitMb: addon.templateGetMemoryLimitMb,
  templateSetCacheLimitMb: addon.templateSetCacheLimitMb,
  templateGetCacheLimitMb: addon.templateGetCacheLimitMb,
  templateSetTor: addon.templateSetTor,
  templateGetTor: addon.templateGetTor,
  templateEval: addon.templateEval,
  templateEvalInto: addon.templateEvalInto,
  templateRender: addon.templateRender,
};
