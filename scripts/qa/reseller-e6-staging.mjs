// Deprecated entrypoint retained for compatibility with older local commands.
// The canonical staging workflow now runs reseller-e6-staging-role-based.mjs.
// This guard intentionally prevents the legacy password-based fixture flow from being executed.
throw new Error("Deprecated Reseller E6 runner. Use scripts/qa/reseller-e6-staging-role-based.mjs; legacy password-based fixture authentication is disabled.");
