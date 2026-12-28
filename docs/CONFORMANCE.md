# Conformance with AeroSpace

Compares Bloodspace with AeroSpace at commit `fa7f7c0`. Status is `same`, `deliberate difference` with
the reason, or `open`. The full review (phase 4b) fills this in; until then it only holds the
differences found while building.

| Upstream file | Behaviour | Our file | Status |
|---|---|---|---|
| `Common/util/CaseInsensitiveRegex.swift` | Error text of an invalid regex | `common/regex.blood` | deliberate difference: we give the regex package's reason; Swift prints an unreadable internal error |
| `Common/util/CaseInsensitiveRegex.swift` | `.` matches one visible character | `common/regex.blood` | deliberate difference: it matches one code point, so `^.$` doesn't match an emoji made of several |
| `Common/util/CaseInsensitiveRegex.swift` | Composed and decomposed accents match each other in titles and app names | `wm/text_match.blood` | same |
| `Common/util/CaseInsensitiveRegex.swift` | The same for `test` | `wm/commands/test.blood` | same |
| `Common/util/CaseInsensitiveRegex.swift` | The same for monitor names, and names with accents being equal however they are written | `wm/monitors.blood`, `wm/config_apply.blood`, `server/session.blood`, `wm/commands/shared_workspace_list.blood` | same |
| `Common/util/CaseInsensitiveRegex.swift` | Rejects `a**` and lookbehind | `common/regex.blood` | deliberate difference: we accept more patterns; every pattern that Swift accepts is meant to work |
| `Common/cmdArgs/impl/ConfigCmdArgs.swift` | Order of conflicting flags in the error | `common/parse_cmd.blood` | deliberate difference: fixed order; upstream's is random |
| `Common/model/clientServer.swift` | `"windowId": 1.0` in a request | `common/protocol.blood` | deliberate difference: rejected; no client sends it |
| `AppBundle/config/parseConfig.swift` | Text of TOML syntax errors | `wm/config_parser.blood` | deliberate difference: same form with the line number; the reason is worded by Blood's TOML package except for the two commonest mistakes |
| `AppBundle/config/parseConfig.swift` | Order of inferred persistent workspaces (config version 1) | `wm/config_parser.blood` | deliberate difference: sorted; upstream's is random |
| `AppBundle/config/parseConfig.swift` | "Can't read contents of ... as a utf8 string" | `wm/config_apply.blood` | deliberate difference: the reason after the colon is worded by Blood |
| `AppBundle/config/ConfigFile.swift` | Config locations | `wm/config_file.blood` | deliberate difference: our own paths first, then AeroSpace's, so its users keep their config |
| `AppBundle/shell/shellParser.swift` | Depth of nested parentheses | `wm/shell_parser.blood` | deliberate difference: at most 100, so no input can overflow the stack |
| `AppBundle/shell/Shell.swift` | Refresh of the model after each command | `wm/shell_run.blood` | same |
| `AppBundle/tree/Monitor.swift` | A screen changes its size but keeps its corner | `wm/monitors.blood` | deliberate difference: we use the new size; upstream keeps the old one until screens are added or removed |
| `AppBundle/tree/WorkspacesContainerEx.swift` | The replacement workspace is assigned to another monitor | `wm/monitors.blood` | deliberate difference: we take the next valid one; upstream crashes |
| `AppBundle/model/MonitorInfo.swift` | macOS reports no screens, or two at one corner | `wm/monitors.blood` | deliberate difference: we keep the last screens and ignore the duplicate; upstream crashes on the duplicate |
| `AppBundle/tree/persisted/persistedWorld.swift` | File of the saved layout | `wm/persisted.blood` | deliberate difference: our own path, window ids have an extra `windowId`, and whole numbers are written as `1.0` |
| `AppBundle/ui/MenuBar.swift` | The sponsor item in the menu | `mac/shim_ui.m` | deliberate difference: left out; it asks for money for another project |
| `AppBundle/ui/MenuBar.swift` | An open menu follows changes | `mac/shim_ui.m` | deliberate difference: it shows them when opened again |
| `AppBundle/ui/MenuBarLabel.swift` | Names without a system symbol, such as `+5` | `mac/shim_ui_label.m` | deliberate difference: drawn as a box with text |
| `AppBundle/ui/MenuBarLabel.swift` | Colour of the label | `mac/shim_ui_label.m` | deliberate difference: macOS colours it to fit the menu bar, except when it has an emoji |
| `AppBundle/ui/MessageView.swift` | Text of the message window can be edited | `mac/shim_ui_windows.m` | deliberate difference: read-only |
| `AppBundle/util/appBundleUtil.swift` | Quitting waits for the windows without a limit | `app/main.m` | deliberate difference: after 10 seconds the host puts the windows back and quits |
| `AppBundle/util/appBundleUtil.swift` | Saves the layout while crashing | `app/main.m` | deliberate difference: saves the one from after the last session, because the core can't run after a trap |
| `AppBundle/config/startAtLogin.swift` | Removes the LaunchAgent of old versions | `mac/shim_ui_app.m` | deliberate difference: Bloodspace never had one |
| `Common/util/commonUtil.swift` | Crash report has a stack trace and asks to report to AeroSpace | `app/main.m` | deliberate difference: neither; Blood gives no stack trace, and it isn't AeroSpace's bug |
| `Cli/_main.swift` | Path of the socket | `common/protocol.blood` | deliberate difference: `BLOODSPACE_SOCKET` overrides it, for tests; the user name comes from `$USER` or `$LOGNAME` |
| `Cli/_main.swift` | `AEROSPACE_WINDOW_ID` and `AEROSPACE_WORKSPACE` | `common/protocol.blood` | deliberate difference: the `BLOODSPACE_` names win |
| `Cli/_main.swift` | Output that can't be written | `cli/client.blood` | deliberate difference: an error on stderr; upstream says nothing. `subscribe` also ends if SIGPIPE is ignored |
| `AppBundle/command/impl/ExecAndForgetCommand.swift` | `/bin/bash` can't be started | `wm/mac.blood` | deliberate difference: exit code 0 instead of 2 |
| `AppBundle/tree/MacApp.swift` | Listens to `AXMainWindowChanged` | `mac/shim_ax_app.m` | deliberate difference: always, because the shim doesn't know the config; upstream only with `experimental-native-tabs` |
| `AppBundle/tree/MacApp.swift` | An app answers after the deadline of a read | `mac/shim_ax_jobs.m` | deliberate difference: if its windows changed, a `BloodspaceLateWindows` notification makes the core look again |
| `AppBundle/util/appBundleUtil.swift` | Puts windows back when there is no core | `mac/shim_ax_app.m` | deliberate difference: centred on the window's own monitor at the size it had when found; upstream's formula leaves out the origin of the monitor |
| `AppBundle/util/appBundleUtil.swift` | Quitting waits for each window | `mac/shim_ax_sys.m` | deliberate difference: at most 3 seconds, and a hung app is waited for once |
| `Common/util/commonUtil.swift` | Text for states that should be impossible | `wm/commands/shared_messages.blood` | deliberate difference: one short sentence instead of the dump for AeroSpace's bug tracker |
| `AppBundle/tree/Window.swift` | Weight of a floating window that `swap` exchanges with a tile | `wm/place_window.blood` | deliberate difference: 1.0; upstream keeps the placeholder -2, which is not meant to be used for tiles |
| `AppBundle/command/impl/ConfigCommand.swift` | `config --config-path` without a config file | `wm/commands/config.blood` | deliberate difference: an error; the default config is built in, so there is no file to name |
| `AppBundle/command/impl/ListExecEnvVarsCommand.swift` | Variables that depend on the window or workspace | `wm/commands/list_exec_env_vars.blood` | deliberate difference: printed too when the command has them, under both names |
| `AppBundle/initAppBundle.swift` | Loads the default config before the user's | `wm/config_apply.blood` | deliberate difference: only if the user's can't be used, so the login item isn't switched off and on |
| `AppBundle/command/impl/ReloadConfigCommand.swift` | Message window for ambiguous config files | `wm/config_apply.blood` | deliberate difference: "Failed to parse the config" without a path; the text lists the files |
| `AppBundle/command/impl/DebugWindowsCommand.swift` | Names in the output | `wm/debug_hook.blood` | deliberate difference: our names for tree nodes, plain paths instead of `file://`, `duringBloodspaceStartup`; upstream calls its output unstable |
| `AppBundle/focus.swift` | Focus changes during startup | `wm/startup.blood` | deliberate difference: never reported; AeroSpace reports them in its first later session |
| `AppBundle/layout/refresh.swift` | A command cancels the layout of a light session | `wm/session.blood` | deliberate difference: the refresh after it starts with that layout, so windows get to their place sooner |
| `AppBundle/mouse/focusFollowsMouse.swift` | Focus follows the mouse while a refresh waits | `wm/session.blood` | deliberate difference: the refresh still runs; AeroSpace cancels it |
| `AppBundle/server.swift` | Size of a request | `server/connection.blood` | deliberate difference: at most 64 MiB; AeroSpace has no limit |
| `AppBundle/subscriptions.swift` | A subscriber that doesn't read | `server/connection.blood` | deliberate difference: dropped with more than 1 MiB unread, so it can't use up memory |
| `AppBundle/server.swift` | Number of clients | `server/sockets.blood` | deliberate difference: at most 160, because macOS allows an app 256 open files; beyond that, clients that were idle for 5 s are dropped |
| `AppBundle/server.swift` | Requests that wait while the server quits | `server/sockets.blood` | deliberate difference: they get "Bloodspace is quitting" and exit code 2; AeroSpace closes the connection |
| `AppBundle/initAppBundle.swift` | A second server, or AeroSpace and Bloodspace at once | `server/instance.blood` | deliberate difference: Bloodspace refuses to start and says why; the lock file `<socket>.lock` stays |
