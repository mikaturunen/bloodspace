# Conformance with AeroSpace

Compares Bloodspace with AeroSpace at commit `fa7f7c0`. Status is `same`, `deliberate difference` with
the reason, or `open`. The full review (phase 4b) fills this in; until then it only holds the
differences found while building.

| Upstream file | Behaviour | Our file | Status |
|---|---|---|---|
| `Common/util/CaseInsensitiveRegex.swift` | Error text of an invalid regex | `common/regex.blood` | deliberate difference: we give the regex package's reason; Swift prints an unreadable internal error |
| `Common/util/CaseInsensitiveRegex.swift` | `.` matches one visible character | `common/regex.blood` | deliberate difference: it matches one code point, so `^.$` doesn't match an emoji made of several |
| `Common/util/CaseInsensitiveRegex.swift` | Composed and decomposed accents match each other in titles and app names | `wm/text_match.blood` | same |
| `Common/util/CaseInsensitiveRegex.swift` | The same for `test` and monitor names | `common/regex.blood` | open |
| `Common/util/CaseInsensitiveRegex.swift` | Rejects `a**` and lookbehind | `common/regex.blood` | deliberate difference: we accept more patterns; every pattern that Swift accepts is meant to work |
| `Common/cmdArgs/impl/ConfigCmdArgs.swift` | Order of conflicting flags in the error | `common/parse_cmd.blood` | deliberate difference: fixed order; upstream's is random |
| `Common/model/clientServer.swift` | `"windowId": 1.0` in a request | `common/protocol.blood` | deliberate difference: rejected; no client sends it |
| `AppBundle/config/parseConfig.swift` | Text of TOML syntax errors | `wm/config_parser.blood` | deliberate difference: same form with the line number; the reason is worded by Blood's TOML package except for the two commonest mistakes |
| `AppBundle/config/parseConfig.swift` | Order of inferred persistent workspaces (config version 1) | `wm/config_parser.blood` | deliberate difference: sorted; upstream's is random |
| `AppBundle/config/parseConfig.swift` | "Can't read contents of ... as a utf8 string" | `wm/mac.blood` | open |
| `AppBundle/config/ConfigFile.swift` | Config locations | `wm/config_file.blood` | deliberate difference: our own paths first, then AeroSpace's, so its users keep their config |
| `AppBundle/shell/shellParser.swift` | Depth of nested parentheses | `wm/shell_parser.blood` | deliberate difference: at most 100, so no input can overflow the stack |
| `AppBundle/shell/Shell.swift` | Refresh of the model after each command | `wm/shell_run.blood` | same |
| `AppBundle/tree/Monitor.swift` | A screen changes its size but keeps its corner | `wm/monitors.blood` | deliberate difference: we use the new size; upstream keeps the old one until screens are added or removed |
| `AppBundle/tree/WorkspacesContainerEx.swift` | The replacement workspace is assigned to another monitor | `wm/monitors.blood` | deliberate difference: we take the next valid one; upstream crashes |
| `AppBundle/model/MonitorInfo.swift` | macOS reports no screens, or two at one corner | `wm/monitors.blood` | deliberate difference: we keep the last screens and ignore the duplicate; upstream crashes on the duplicate |
| `AppBundle/tree/persisted/persistedWorld.swift` | File of the saved layout | `wm/persisted.blood` | deliberate difference: our own path, window ids have an extra `windowId`, and whole numbers are written as `1.0` |
