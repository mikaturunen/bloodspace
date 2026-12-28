# Conformance with AeroSpace

Compares Bloodspace with AeroSpace at commit `fa7f7c0`. Status is `same`, `deliberate difference` with
the reason, or `open`. The full review (phase 4b) fills this in; until then it only holds the
differences found while building.

| Upstream file | Behaviour | Our file | Status |
|---|---|---|---|
| `Common/util/CaseInsensitiveRegex.swift` | Error text of an invalid regex | `common/regex.blood` | deliberate difference: we give the regex package's reason; Swift prints an unreadable internal error |
| `Common/util/CaseInsensitiveRegex.swift` | `.` matches one visible character | `common/regex.blood` | deliberate difference: it matches one code point, so `^.$` doesn't match an emoji made of several |
| `Common/util/CaseInsensitiveRegex.swift` | Composed and decomposed accents match each other | `common/regex.blood` | open |
| `Common/util/CaseInsensitiveRegex.swift` | Rejects `a**` and lookbehind | `common/regex.blood` | deliberate difference: we accept more patterns; every pattern that Swift accepts is meant to work |
| `Common/cmdArgs/impl/ConfigCmdArgs.swift` | Order of conflicting flags in the error | `common/parse_cmd.blood` | deliberate difference: fixed order; upstream's is random |
| `Common/model/clientServer.swift` | `"windowId": 1.0` in a request | `common/protocol.blood` | deliberate difference: rejected; no client sends it |
