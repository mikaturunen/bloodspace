# Conformance with AeroSpace

History: compares the first version of Bloodspace with AeroSpace at commit `fa7f7c0`. Status is `same`, `deliberate difference` with
the reason, or `open`. Two reviewers who hadn't worked on the code compared the files. "Everything in
the file" means that the rest of the file is the same.

| Upstream file | Behaviour | Our file | Status |
|---|---|---|---|
| `AeroSpaceApp/AeroSpaceApp.swift` | Starts the core | `server/server.blood`, `app/main.blood` | same |
| `AeroSpaceApp/AeroSpaceApp.swift` | everything else | `app/main.blood`, `mac/host.blood` | same |
| `AppBundle/command/CmdEnv.swift` | everything in the file | `wm/world.blood`, `wm/target.blood` | same |
| `AppBundle/command/CmdIo.swift` | everything in the file | `wm/world.blood` | same |
| `AppBundle/command/cmdManifest.swift` | everything in the file | `wm/run_command.blood` | same |
| `AppBundle/command/cmdResolveTargetOrReportError.swift` | everything in the file | `wm/target.blood` | same |
| `AppBundle/command/Command.swift` | everything in the file | `wm/run_command.blood` | same |
| `AppBundle/command/format.swift` | `%{window-layout}` of a window without a parent | `wm/format.blood` | same |
| `AppBundle/command/format.swift` | everything else | `wm/format.blood` | same |
| `AppBundle/command/formatToJson.swift` | everything in the file | `wm/format.blood`, `wm/json_out.blood` | same |
| `AppBundle/command/impl/BalanceSizesCommand.swift` | everything in the file | `wm/commands/balance_sizes.blood` | same |
| `AppBundle/command/impl/CloseAllWindowsButCurrentCommand.swift` | everything in the file | `wm/commands/close_all_windows_but_current.blood` | same |
| `AppBundle/command/impl/CloseCommand.swift` | everything in the file | `wm/commands/close.blood` | same |
| `AppBundle/command/impl/ConfigCommand.swift` | `config --config-path` without a config file | `wm/commands/config.blood` | deliberate difference: an error; the default config is built in, so there is no file to name |
| `AppBundle/command/impl/ConfigCommand.swift` | everything else | `wm/commands/config.blood` | same |
| `AppBundle/command/impl/DebugWindowsCommand.swift` | Names in the output | `wm/debug_hook.blood` | deliberate difference: our names for tree nodes, plain paths instead of `file://`, `duringBloodspaceStartup`; upstream calls its output unstable |
| `AppBundle/command/impl/DebugWindowsCommand.swift` | everything else | `wm/commands/debug_windows.blood` | same |
| `AppBundle/command/impl/EchoCommand.swift` | everything in the file | `wm/commands/echo.blood` | same |
| `AppBundle/command/impl/EnableCommand.swift` | everything in the file | `wm/commands/enable.blood` | same |
| `AppBundle/command/impl/EvalCommand.swift` | everything in the file | `wm/commands/eval.blood` | same |
| `AppBundle/command/impl/ExecAndForgetCommand.swift` | `/bin/bash` can't be started | `wm/mac.blood` | deliberate difference: exit code 0 instead of 2 |
| `AppBundle/command/impl/ExecAndForgetCommand.swift` | everything else | `wm/commands/exec_and_forget.blood` | same |
| `AppBundle/command/impl/FalseCommand.swift` | everything in the file | `wm/commands/false.blood` | same |
| `AppBundle/command/impl/FlattenWorkspaceTreeCommand.swift` | everything in the file | `wm/commands/flatten_workspace_tree.blood` | same |
| `AppBundle/command/impl/FocusBackAndForthCommand.swift` | everything in the file | `wm/commands/focus_back_and_forth.blood` | same |
| `AppBundle/command/impl/FocusCommand.swift` | everything in the file | `wm/commands/focus.blood` | same |
| `AppBundle/command/impl/FocusMonitorCommand.swift` | everything in the file | `wm/commands/focus_monitor.blood` | same |
| `AppBundle/command/impl/FullscreenCommand.swift` | everything in the file | `wm/commands/fullscreen.blood` | same |
| `AppBundle/command/impl/JoinWithCommand.swift` | everything in the file | `wm/commands/join_with.blood` | same |
| `AppBundle/command/impl/LayoutCommand.swift` | everything in the file | `wm/commands/layout.blood` | same |
| `AppBundle/command/impl/ListAppsCommand.swift` | everything in the file | `wm/commands/list_apps.blood` | same |
| `AppBundle/command/impl/ListExecEnvVarsCommand.swift` | Variables that depend on the window or workspace | `wm/commands/list_exec_env_vars.blood` | deliberate difference: printed too when the command has them, under both names |
| `AppBundle/command/impl/ListExecEnvVarsCommand.swift` | everything else | `wm/commands/list_exec_env_vars.blood` | same |
| `AppBundle/command/impl/ListModesCommand.swift` | everything in the file | `wm/commands/list_modes.blood` | same |
| `AppBundle/command/impl/ListMonitorsCommand.swift` | everything in the file | `wm/commands/list_monitors.blood` | same |
| `AppBundle/command/impl/ListWindowsCommand.swift` | everything in the file | `wm/commands/list_windows.blood` | same |
| `AppBundle/command/impl/ListWorkspacesCommand.swift` | everything in the file | `wm/commands/list_workspaces.blood` | same |
| `AppBundle/command/impl/MacosNativeFullscreenCommand.swift` | everything in the file | `wm/commands/macos_native_fullscreen.blood` | same |
| `AppBundle/command/impl/MacosNativeMinimizeCommand.swift` | everything in the file | `wm/commands/macos_native_minimize.blood` | same |
| `AppBundle/command/impl/ModeCommand.swift` | everything in the file | `wm/commands/mode.blood` | same |
| `AppBundle/command/impl/MoveCommand.swift` | everything in the file | `wm/commands/move.blood` | same |
| `AppBundle/command/impl/MoveMouseCommand.swift` | everything in the file | `wm/commands/move_mouse.blood` | same |
| `AppBundle/command/impl/MoveNodeToMonitorCommand.swift` | everything in the file | `wm/commands/move_node_to_monitor.blood` | same |
| `AppBundle/command/impl/MoveNodeToWorkspaceCommand.swift` | everything in the file | `wm/commands/move_node_to_workspace.blood` | same |
| `AppBundle/command/impl/MoveWorkspaceToMonitorCommand.swift` | everything in the file | `wm/commands/move_workspace_to_monitor.blood` | same |
| `AppBundle/command/impl/QuitServerCommand.swift` | Rest of a command line after `quit-server` in a hotkey binding or callback | `wm/commands/quit_server.blood` | same |
| `AppBundle/command/impl/QuitServerCommand.swift` | everything else | `wm/commands/quit_server.blood` | same |
| `AppBundle/command/impl/ReloadConfigCommand.swift` | Message window for ambiguous config files | `wm/config_apply.blood` | deliberate difference: "Failed to parse the config" without a path; the text lists the files |
| `AppBundle/command/impl/ReloadConfigCommand.swift` | everything else | `wm/commands/reload_config.blood` | same |
| `AppBundle/command/impl/ResizeCommand.swift` | everything in the file | `wm/commands/resize.blood` | same |
| `AppBundle/command/impl/RunCallbackCommand.swift` | everything in the file | `wm/commands/run_callback.blood` | same |
| `AppBundle/command/impl/SplitCommand.swift` | everything in the file | `wm/commands/split.blood` | same |
| `AppBundle/command/impl/SummonWorkspaceCommand.swift` | everything in the file | `wm/commands/summon_workspace.blood` | same |
| `AppBundle/command/impl/SwapCommand.swift` | everything in the file | `wm/commands/swap.blood` | same |
| `AppBundle/command/impl/TestCommand.swift` | everything in the file | `wm/commands/test.blood` | same |
| `AppBundle/command/impl/TestNotCommand.swift` | everything in the file | `wm/commands/test_not.blood` | same |
| `AppBundle/command/impl/TriggerBindingCommand.swift` | everything in the file | `wm/commands/trigger_binding.blood` | same |
| `AppBundle/command/impl/TrueCommand.swift` | everything in the file | `wm/commands/true.blood` | same |
| `AppBundle/command/impl/VolumeCommand.swift` | everything in the file | `wm/commands/volume.blood` | same |
| `AppBundle/command/impl/WorkspaceBackAndForthCommand.swift` | everything in the file | `wm/commands/workspace_back_and_forth.blood` | same |
| `AppBundle/command/impl/WorkspaceCommand.swift` | everything in the file | `wm/commands/workspace.blood` | same |
| `AppBundle/command/parseCommand.swift` | everything in the file | `wm/shell_commands.blood`, `common/parse_cmd.blood` | same |
| `AppBundle/config/Config.swift` | everything in the file | `wm/config.blood` | same |
| `AppBundle/config/ConfigFile.swift` | Config locations | `wm/config_file.blood` | deliberate difference: our own paths first, then AeroSpace's, so its users keep their config |
| `AppBundle/config/ConfigFile.swift` | everything else | `wm/config_file.blood` | same |
| `AppBundle/config/ConfigFileWatcher.swift` | File replaced or missing | `mac/watch.blood` | deliberate difference: we watch whatever file has the path now and look again every 500 ms while it is missing (comments in the file); upstream only watches again after a reload that worked, so it stops after a broken config is saved by renaming |
| `AppBundle/config/ConfigFileWatcher.swift` | Watched events and the 200 ms delay | `mac/watch.blood` | same |
| `AppBundle/config/DynamicConfigValue.swift` | everything in the file | `wm/config_gaps.blood` | same |
| `AppBundle/config/HotkeyBinding.swift` | everything else | `wm/config_bindings.blood` | same |
| `AppBundle/config/HotkeyBinding.swift` | Which Option key `alt` means | `mac/key_tap.blood` | deliberate difference: `key-mapping.alt` can choose one of them; upstream takes both |
| `AppBundle/config/keysMap.swift` | everything in the file | `wm/keys.blood` | same |
| `AppBundle/config/Mode.swift` | everything in the file | `wm/config.blood`, `wm/mode.blood` | same |
| `AppBundle/config/parseConfig.swift` | Text of TOML syntax errors | `wm/config_parser.blood` | deliberate difference: same form with the line number; the reason is worded by Blood's TOML package except for the two commonest mistakes |
| `AppBundle/config/parseConfig.swift` | Order of inferred persistent workspaces (config version 1) | `wm/config_parser.blood` | deliberate difference: sorted; upstream's is random |
| `AppBundle/config/parseConfig.swift` | "Can't read contents of ... as a utf8 string" | `wm/config_apply.blood` | deliberate difference: the reason after the colon is worded by Blood |
| `AppBundle/config/parseConfig.swift` | Accents written as two code points inside scripts and environment variables | `wm/config_apply.blood` | deliberate difference: the whole config text is composed, so that names match however they are typed. Scripts get the composed form too; macOS finds files under either one |
| `AppBundle/config/parseConfig.swift` | everything else | `wm/config_parser.blood` | same |
| `AppBundle/config/parseExecEnvVariables.swift` | everything in the file | `wm/config_env.blood` | same |
| `AppBundle/config/parseFocusFollowsMouse.swift` | everything in the file | `wm/config_parser.blood` | same |
| `AppBundle/config/parseGaps.swift` | everything in the file | `wm/config_gaps.blood` | same |
| `AppBundle/config/parseKeyMapping.swift` | Whitespace is forbidden in key notations | `wm/config_bindings.blood` | same |
| `AppBundle/config/parseKeyMapping.swift` | everything else | `wm/config_parser.blood`, `wm/config_bindings.blood` | same |
| `AppBundle/config/parseOnWindowDetected.swift` | everything in the file | `wm/config_callbacks.blood` | same |
| `AppBundle/config/parseWorkspaceToMonitorAssignment.swift` | everything in the file | `wm/config_parser.blood` | same |
| `AppBundle/config/startAtLogin.swift` | Removes the LaunchAgent of old versions | `mac/ui_app.blood` | deliberate difference: Bloodspace never had one |
| `AppBundle/config/startAtLogin.swift` | everything else | `mac/ui_app.blood` | same |
| `AppBundle/focus.swift` | Focus changes during startup | `wm/startup.blood` | deliberate difference: never reported; AeroSpace reports them in its first later session |
| `AppBundle/focus.swift` | Environment of `on-focused-monitor-changed` if `on-focus-changed` closed the focused window | `wm/focus_callbacks.blood` | same |
| `AppBundle/focus.swift` | everything else | `wm/focus.blood`, `wm/focus_callbacks.blood` | same |
| `AppBundle/focusCache.swift` | everything in the file | `wm/focus.blood` | same |
| `AppBundle/getNativeFocusedWindow.swift` | everything in the file | `wm/focus.blood`, `wm/window.blood` | same |
| `AppBundle/GlobalObserver.swift` | Screens are added, removed or changed | `mac/screens.blood` | deliberate difference: schedules a refresh (PLAN.md 9); upstream listens to nothing and notices at its next session |
| `AppBundle/GlobalObserver.swift` | loginwindow is hidden | `mac/workspace.blood` | deliberate difference: we ignore every notification of the lock screen; upstream refreshes on this one. No effect found |
| `AppBundle/GlobalObserver.swift` | Position of the mouse for a mouse event | `wm/mouse.blood` | deliberate difference: read when the event is handled, not when it arrived (PLAN.md 4) |
| `AppBundle/GlobalObserver.swift` | everything else | `mac/workspace.blood`, `mac/system.blood`, `wm/events.blood` | same |
| `AppBundle/initAppBundle.swift` | Loads the default config before the user's | `wm/config_apply.blood` | deliberate difference: only if the user's can't be used, so the login item isn't switched off and on |
| `AppBundle/initAppBundle.swift` | A second server, or AeroSpace and Bloodspace at once | `server/instance.blood` | deliberate difference: Bloodspace refuses to start and says why; the lock file `<socket>.lock` stays |
| `AppBundle/initAppBundle.swift` | Apps that are slow to answer at the start | `wm/session.blood`, `mac/ax.blood` | deliberate difference: an app has 10 s for the first look, so that its windows find their old places; upstream has no limit for the sum of its requests |
| `AppBundle/initAppBundle.swift` | Which monitor has the focus after the start | `wm/startup.blood:31` | deliberate difference: the main one; upstream goes through a dictionary, so it is random |
| `AppBundle/initAppBundle.swift` | Arguments, socket and order of the start | `server/server.blood`, `server/args.blood` | same |
| `AppBundle/initAppBundle.swift` | everything else | `wm/startup.blood`, `wm/config_apply.blood` | same |
| `AppBundle/layout/layoutRecursive.swift` | A window that is alone on its workspace | `wm/layout.blood` | deliberate difference: `single-window-max-width-percent` can make it narrower, and the command `single-window-full-width` suspends that; the default is the full width |
| `AppBundle/layout/layoutRecursive.swift` | The active window among others | `wm/border.blood` | deliberate difference: it has a frame, `active-window-border`; upstream leaves that to other programs |
| `AppBundle/layout/layoutRecursive.swift` | everything else | `wm/layout.blood` | same |
| `AppBundle/layout/refresh.swift` | A command cancels the layout of a light session | `wm/session.blood` | deliberate difference: the refresh after it starts with that layout, so windows get to their place sooner |
| `AppBundle/layout/refresh.swift` | A hung app | `mac/jobs.blood`, `wm/refresh.blood` | deliberate difference: a read ends at a deadline and the app keeps its windows (PLAN.md 5). For what this breaks see `initAppBundle.swift` and `tree/MacApp.swift` |
| `AppBundle/layout/refresh.swift` | everything else | `wm/refresh.blood`, `wm/session.blood`, `wm/refresh_model.blood` | same |
| `AppBundle/model/AxUiElementWindowType.swift` | The app has no focused window and the window has no id | `mac/ax_app.blood`, `wm/window_type.blood` | deliberate difference: not equal; upstream finds nil equal to nil (QUESTIONS.md Q3) |
| `AppBundle/model/AxUiElementWindowType.swift` | everything else | `wm/window_type.blood` | same |
| `AppBundle/model/Json.swift` | everything in the file | `wm/json_out.blood` | same |
| `AppBundle/model/KnownBundleId.swift` | everything in the file | `wm/known_bundle_ids.blood` | same |
| `AppBundle/model/MonitorDescriptionEx.swift` | everything in the file | `common/monitor_description.blood`, `wm/monitors.blood` | same |
| `AppBundle/model/MonitorInfo.swift` | macOS reports no screens, or two at one corner | `wm/monitors.blood` | deliberate difference: we keep the last screens and ignore the duplicate; upstream crashes on the duplicate |
| `AppBundle/model/MonitorInfo.swift` | When the screens are read | `wm/monitors.blood` | deliberate difference: a snapshot copied at the start of a session (PLAN.md 9); upstream asks NSScreen each time |
| `AppBundle/model/MonitorInfo.swift` | everything else | `wm/monitors.blood`, `mac/screens.blood` | same |
| `AppBundle/model/MonitorInfoEx.swift` | everything in the file | `wm/monitors.blood` | same |
| `AppBundle/model/OrderedJson.swift` | everything in the file | `wm/config_reader.blood`, `wm/json_out.blood` | same |
| `AppBundle/model/Rect.swift` | everything in the file | `common/geometry.blood` | same |
| `AppBundle/model/ServerEvent.swift` | everything in the file | `common/protocol.blood` | same |
| `AppBundle/mouse/focusFollowsMouse.swift` | Focus follows the mouse while a refresh waits | `wm/session.blood` | deliberate difference: the refresh still runs; AeroSpace cancels it |
| `AppBundle/mouse/focusFollowsMouse.swift` | Which floating windows are asked for their place | `wm/mouse.blood:201` | same |
| `AppBundle/mouse/focusFollowsMouse.swift` | everything else | `wm/mouse.blood` | same |
| `AppBundle/mouse/mouse.swift` | everything in the file | `wm/mouse.blood` | same |
| `AppBundle/mouse/moveWithMouse.swift` | The first event of a drag arrives while a command waits | `wm/mouse.blood:29` | same |
| `AppBundle/mouse/moveWithMouse.swift` | everything else | `wm/mouse.blood` | same |
| `AppBundle/mouse/resizeWithMouse.swift` | The first event of a resize arrives while a command waits | `wm/mouse.blood:29` | same |
| `AppBundle/mouse/resizeWithMouse.swift` | everything else | `wm/mouse.blood` | same |
| `AppBundle/normalizeLayoutReason.swift` | The state of a window can't be read in time | `wm/layout_reason.blood:12` | deliberate difference: it stays where it is; upstream takes it for a normal window and would unminimize it in the model |
| `AppBundle/normalizeLayoutReason.swift` | everything else | `wm/layout_reason.blood` | same |
| `AppBundle/runLoop.swift` | Order in which apps are asked | `mac/jobs.blood` | deliberate difference: all at once in one batch (PLAN.md 5) |
| `AppBundle/runLoop.swift` | everything else | `mac/jobs.blood` | same |
| `AppBundle/server.swift` | Size of a request | `server/connection.blood` | deliberate difference: at most 64 MiB; AeroSpace has no limit |
| `AppBundle/server.swift` | Number of clients | `server/sockets.blood` | deliberate difference: at most 160, because macOS allows an app 256 open files; beyond that, clients that were idle for 5 s are dropped |
| `AppBundle/server.swift` | Requests that wait while the server quits | `server/sockets.blood` | deliberate difference: they get "Bloodspace is quitting" and exit code 2; AeroSpace closes the connection |
| `AppBundle/server.swift` | everything in the file | `server/connection.blood`, `server/session.blood`, `server/sockets.blood` | same |
| `AppBundle/server.swift` | `toggleReleaseServerIfDebug` | none | deliberate difference: left out; it lets a debug build of AeroSpace pause an installed one |
| `AppBundle/shell/Shell.swift` | Refresh of the model after each command | `wm/shell_run.blood` | same |
| `AppBundle/shell/Shell.swift` | everything else | `wm/shell_run.blood` | same |
| `AppBundle/shell/shellLexer.swift` | everything in the file | `wm/shell_lexer.blood` | same |
| `AppBundle/shell/shellParser.swift` | Depth of nested parentheses | `wm/shell_parser.blood` | deliberate difference: at most 100, so no input can overflow the stack |
| `AppBundle/shell/shellParser.swift` | everything else | `wm/shell_parser.blood` | same |
| `AppBundle/subscriptions.swift` | A subscriber that doesn't read | `server/connection.blood` | deliberate difference: dropped with more than 1 MiB unread, so it can't use up memory |
| `AppBundle/subscriptions.swift` | everything in the file | `server/connection.blood`, `server/session.blood`, `wm/events.blood` | same |
| `AppBundle/tree/AbstractApp.swift` | everything in the file | `wm/window.blood`, `wm/world.blood` | same |
| `AppBundle/tree/frozen/closedWindowsCache.swift` | everything in the file | `wm/frozen.blood` | same |
| `AppBundle/tree/frozen/FrozenTreeNode.swift` | everything in the file | `wm/frozen.blood` | same |
| `AppBundle/tree/frozen/FrozenWorld.swift` | everything in the file | `wm/frozen.blood` | same |
| `AppBundle/tree/MacApp.swift` | Listens to `AXMainWindowChanged` | `mac/ax_app.blood` | deliberate difference: always, because the macOS layer doesn't know the config |
| `AppBundle/tree/MacApp.swift` | An app answers after the deadline of a read | `mac/jobs.blood` | deliberate difference: upstream waits. Here the read goes on in the background. If the windows changed, a `BloodspaceLateWindows` notification makes the core look again, and the late answer counts for that look |
| `AppBundle/tree/MacApp.swift` | Time limit | `mac/ax.blood` | deliberate difference: 1 s for all requests of a read; upstream has 1 s for each and no limit for the sum |
| `AppBundle/tree/MacApp.swift` | Focusing is cancelled after the window was raised | `mac/ax_app.blood` | deliberate difference: we do not activate the app then, because a newer focus request follows |
| `AppBundle/tree/MacApp.swift` | A notification is registered already | `mac/ax_app.blood` | deliberate difference: it counts as success, because the notification arrives either way |
| `AppBundle/tree/MacApp.swift` | everything else | `mac/ax_app.blood`, `mac/jobs.blood`, `wm/mac.blood` | same |
| `AppBundle/tree/MacWindow.swift` | `if.window-title-regex-substring` for a window whose title can't be read | `wm/callbacks.blood:55` | same |
| `AppBundle/tree/MacWindow.swift` | everything else | `wm/window.blood`, `wm/detect_window.blood`, `wm/callbacks.blood` | same |
| `AppBundle/tree/Monitor.swift` | A screen changes its size but keeps its corner | `wm/monitors.blood` | deliberate difference: we use the new size; upstream keeps the old one until screens are added or removed |
| `AppBundle/tree/Monitor.swift` | everything else | `wm/monitors.blood` | same |
| `AppBundle/tree/MonitorEx.swift` | everything in the file | `wm/monitors.blood` | same |
| `AppBundle/tree/normalizeContainers.swift` | everything in the file | `wm/normalize.blood` | same |
| `AppBundle/tree/persisted/persistedWorld.swift` | File of the saved layout | `wm/persisted.blood` | deliberate difference: our own path, window ids have an extra `windowId`, and whole numbers are written as `1.0` |
| `AppBundle/tree/persisted/persistedWorld.swift` | The file can't be read | `wm/persisted.blood:49` | same |
| `AppBundle/tree/persisted/persistedWorld.swift` | everything else | `wm/persisted.blood` | same |
| `AppBundle/tree/shimContainers.swift` | everything in the file | `wm/tree.blood` | same |
| `AppBundle/tree/TilingContainer.swift` | everything in the file | `wm/tree.blood`, `wm/layout.blood` | same |
| `AppBundle/tree/tombstones.swift` | everything in the file | `wm/tree.blood`, `wm/tree_search.blood` | same |
| `AppBundle/tree/TreeNode.swift` | everything in the file | `wm/tree.blood` | same |
| `AppBundle/tree/TreeNodeCases.swift` | everything in the file | `wm/tree.blood` | same |
| `AppBundle/tree/TreeNodeEx.swift` | everything in the file | `wm/tree_search.blood` | same |
| `AppBundle/tree/Window.swift` | Weight of a floating window that `swap` exchanges with a tile | `wm/place_window.blood` | deliberate difference: 1.0; upstream keeps the placeholder -2 |
| `AppBundle/tree/Window.swift` | everything else | `wm/window.blood`, `wm/tree.blood` | same |
| `AppBundle/tree/Workspace.swift` | everything in the file | `wm/workspaces.blood` | same |
| `AppBundle/tree/WorkspaceEx.swift` | everything in the file | `wm/workspaces.blood` | same |
| `AppBundle/tree/WorkspacesContainerEx.swift` | The replacement workspace is assigned to another monitor | `wm/monitors.blood` | deliberate difference: we take the next valid one; upstream crashes |
| `AppBundle/tree/WorkspacesContainerEx.swift` | everything else | `wm/monitors.blood` | same |
| `AppBundle/ui/AppearanceTheme.swift` | everything in the file | `mac/ui_kit.blood`, `mac/ui_label.blood`, `mac/ui_windows.blood` | same |
| `AppBundle/ui/ExperimentalUISettings.swift` | everything in the file | `mac/ui_menu.blood`, `mac/ui_label.blood` | same |
| `AppBundle/ui/guiUtil.swift` | everything in the file | `mac/ui_windows.blood` | same |
| `AppBundle/ui/MenuBar.swift` | The sponsor item in the menu | `mac/ui_menu.blood` | deliberate difference: left out; it asks for money for another project |
| `AppBundle/ui/MenuBar.swift` | An open menu follows changes | `mac/ui_menu.blood` | deliberate difference: it shows them when opened again |
| `AppBundle/ui/MenuBar.swift` | Name of the editor in "Open config in ..." | `mac/ui_app.blood` | deliberate difference: the editor for `.toml` in general, not for the found file (decided in a comment) |
| `AppBundle/ui/MenuBar.swift` | everything else | `mac/ui_menu.blood`, `mac/ui_app.blood` | same |
| `AppBundle/ui/MenuBarLabel.swift` | Names that Swift reads as a number but have no symbol, such as `+5` | `mac/ui_label.blood` | deliberate difference: drawn as a box with text; upstream asks macOS for a symbol called `+5.square` |
| `AppBundle/ui/MenuBarLabel.swift` | Logo | `mac/ui_splatter.blood` | deliberate difference: a crimson splatter of blood in front of the workspaces |
| `AppBundle/ui/MenuBarLabel.swift` | everything else | `mac/ui_label.blood` | same |
| `AppBundle/ui/MessageView.swift` | Text of the message window can be edited | `mac/ui_windows.blood` | deliberate difference: read-only |
| `AppBundle/ui/MessageView.swift` | Largest width of the message window | `mac/ui_windows.blood` | same |
| `AppBundle/ui/MessageView.swift` | everything else | `mac/ui_windows.blood` | same |
| `AppBundle/ui/NSPanelHud.swift` | everything in the file | `mac/ui_windows.blood` | same |
| `AppBundle/ui/SecureInputView.swift` | everything in the file | `mac/ui_windows.blood` | same |
| `AppBundle/ui/TrayMenuModel.swift` | Monitor of an empty visible workspace, with one monitor | `wm/tray.blood` | deliberate difference: not named, because it looks like an app |
| `AppBundle/ui/TrayMenuModel.swift` | everything else | `wm/tray.blood` | same |
| `AppBundle/ui/VolumeView.swift` | everything in the file | `mac/ui_windows.blood`, `mac/volume.blood` | same |
| `AppBundle/util/accessibility.swift` | A title with half a surrogate pair | `mac/ax_api.blood` | same: the lone half becomes U+FFFD (QUESTIONS.md Q22). That AeroSpace shows the same is expected from its source, not run |
| `AppBundle/util/accessibility.swift` | everything else | `mac/ax_api.blood`, `mac/ui_app.blood` | same |
| `AppBundle/util/appBundleUtil.swift` | Quitting waits for each window, without a limit | `mac/host.blood`, `mac/ax.blood` | deliberate difference: at most 3 s per window, and a hung app is waited for once. After 10 s the app ends without its core, and the watchdog puts the windows back |
| `AppBundle/util/appBundleUtil.swift` | Saves the layout while crashing | `mac/watchdog.blood` | deliberate difference: saves the one from after the last session, because the core can't run after a trap |
| `AppBundle/util/appBundleUtil.swift` | Puts windows back when there is no core | `mac/ax_restore.blood` | deliberate difference: centred on the window's own monitor at the size it had when found |
| `AppBundle/util/appBundleUtil.swift` | SIGHUP | `mac/host.blood` | deliberate difference: quits like SIGTERM. Upstream handles only SIGTERM and SIGINT, so a closed terminal would leave windows hidden |
| `AppBundle/util/appBundleUtil.swift` | everything else | `wm/quit.blood`, `mac/host.blood`, `mac/ui_app.blood` | same |
| `AppBundle/util/AwaitableOneTimeBroadcastLatch.swift` | everything in the file | `mac/jobs.blood` | deliberate difference: not needed; a read is a batch under one lock instead of tasks that wait for each other (PLAN.md 5) |
| `AppBundle/util/AxSubscription.swift` | everything in the file | `mac/ax_app.blood` | same |
| `AppBundle/util/axTrustedCheckOptionPrompt.swift` | everything in the file | `mac/ui_app.blood` | same |
| `AppBundle/util/AxUiElementMock.swift` | everything in the file | `wm/mac.blood` (`AxSnapshot`) | same |
| `AppBundle/util/BiDictionary.swift` | everything in the file | none | same: a container; the maps of `wm/world.blood` do its work |
| `AppBundle/util/CompletableFuture.swift` | everything in the file | `mac/jobs.blood` | same: only plumbing for threads; the batch does its work |
| `AppBundle/util/dumpAxRecursive.swift` | everything in the file | `mac/ax_dump.blood` | same |
| `AppBundle/util/LazySequenceProtocolEx.swift` | everything in the file | none | same: a helper without behaviour of its own |
| `AppBundle/util/MruStack.swift` | everything in the file | `wm/tree.blood` | same |
| `AppBundle/util/NsApplicationEx.swift` | everything in the file | `wm/debug_hook.blood` | same |
| `AppBundle/util/NSRunningApplicationEx.swift` | everything in the file | `mac/jobs.blood` | same |
| `AppBundle/util/Point.swift` | everything in the file | `common/geometry.blood` | same |
| `AppBundle/util/SetEx.swift` | everything in the file | none | same: a helper without behaviour of its own |
| `AppBundle/util/ThreadGuardedValue.swift` | everything in the file | `mac/jobs.blood` | same: a check that a value stays on its thread; the objects of an app belong to its thread |
| `AppBundle/util/UniqueDictionaryEx.swift` | everything in the file | none | same: a helper without behaviour of its own |
| `AppBundle/util/UniqueToken.swift` | everything in the file | none | same: a helper; only `subscriptions.swift` depends on it |
| `AppBundle/util/withYAxisFlipped.swift` | everything in the file | `mac/screens.blood` | same |
| `AppBundle/windowLevelCache.swift` | everything in the file | `mac/ax.blood` | same |
| `AppBundleTests/assert.swift` | helpers | none | same: Blood's `assert` |
| `AppBundleTests/AwaitableOneTimeBroadcastLatchTest.swift` | 9 tests of the latch | `mac/jobs_tests.blood` | deliberate difference: no equivalent, because we have no latch; the batches have tests of their own |
| `AppBundleTests/AxUiElementWindowTypeTest.swift` | 139 dumps, type and dialog heuristic | `wm/testdata/ax_dumps_tests.blood` | same: running `tools/ax-dumps-convert.py` again gives the identical file |
| `AppBundleTests/model/ClientServerTest.swift` | requests and events | `common/protocol_tests.blood` | same |
| `AppBundleTests/testUtil.swift` | helpers | `wm/test_world.blood` | same |
| `AppBundleTests/tree/OnWindowDetectedTest.swift` | 2 tests | `wm/detect_window_tests.blood` | same |
| `AppBundleTests/tree/PersistedWorldTest.swift` | 3 tests | `wm/persisted_tests.blood` | same |
| `AppBundleTests/tree/TestApp.swift` | helper | `wm/fake_mac.blood` | same |
| `AppBundleTests/tree/TestWindow.swift` | helper | `wm/test_world.blood`, `wm/fake_mac.blood` | same |
| `AppBundleTests/tree/TilingContainer.swift` | helper | `wm/test_world.blood` | same |
| `AppBundleTests/tree/TreeNodeTest.swift` | 12 tests | `wm/tree_search_tests.blood`, `wm/normalize_tests.blood` | same |
| `AppBundleTests/tree/WorkspaceTest.swift` | 4 tests | `wm/workspaces_tests.blood` | same |
| `Cli/_main.swift` | Path of the socket | `common/protocol.blood` | deliberate difference: `BLOODSPACE_SOCKET` overrides it, for tests; the user name comes from `$USER` or `$LOGNAME` |
| `Cli/_main.swift` | `AEROSPACE_WINDOW_ID` and `AEROSPACE_WORKSPACE` | `common/protocol.blood` | deliberate difference: the `BLOODSPACE_` names win |
| `Cli/_main.swift` | Output that can't be written | `cli/client.blood` | deliberate difference: an error on stderr; upstream says nothing. `subscribe` also ends if SIGPIPE is ignored |
| `Cli/_main.swift` | everything else | `cli/main.blood`, `cli/client.blood` | same |
| `Cli/cliUtil.swift` | everything in the file | `cli/client.blood` | same |
| `Cli/subcommandDescriptionsGenerated.swift` | everything in the file | `common/help.blood` | same |
| `Common/appMetadata.swift` | everything in the file | `common/version.blood` | same |
| `Common/buildInfo.swift` | everything in the file | `common/version.blood` | same |
| `Common/cmdArgs/ArgParser.swift` | everything in the file | `common/arg_scan.blood` | same |
| `Common/cmdArgs/ArgParserInput.swift` | everything in the file | `common/arg_scan.blood` | same |
| `Common/cmdArgs/cmdArgsManifest.swift` | everything in the file | `common/cmd.blood` | same |
| `Common/cmdArgs/ExitCode.swift` | everything in the file | `common/cmd.blood` | same |
| `Common/cmdArgs/impl/BalanceSizesCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/CloseAllWindowsButCurrentCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/CloseCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/ConfigCmdArgs.swift` | Order of conflicting flags in the error | `common/parse_cmd.blood` | deliberate difference: fixed order; upstream's is random |
| `Common/cmdArgs/impl/ConfigCmdArgs.swift` | everything else | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/DebugWindowsCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/EchoCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/EnableCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/EvalCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/ExecAndForgetCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/FalseCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/FlattenWorkspaceTreeCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/FocusBackAndForthCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/FocusCmdArgs.swift` | everything in the file | `common/parse_move_cmd.blood` | same |
| `Common/cmdArgs/impl/FocusMonitorCmdArgs.swift` | everything in the file | `common/parse_move_cmd.blood` | same |
| `Common/cmdArgs/impl/FullscreenCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/JoinWithCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/LayoutCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/ListAppsCmdArgs.swift` | everything in the file | `common/parse_list_cmd.blood` | same |
| `Common/cmdArgs/impl/ListExecEnvVarsCmdArgs.swift` | everything in the file | `common/parse_list_cmd.blood` | same |
| `Common/cmdArgs/impl/ListModesCmdArgs.swift` | everything in the file | `common/parse_list_cmd.blood` | same |
| `Common/cmdArgs/impl/ListMonitorsCmdArgs.swift` | everything in the file | `common/parse_list_cmd.blood` | same |
| `Common/cmdArgs/impl/ListWindowsCmdArgs.swift` | everything in the file | `common/parse_list_cmd.blood` | same |
| `Common/cmdArgs/impl/ListWorkspacesCmdArgs.swift` | everything in the file | `common/parse_list_cmd.blood` | same |
| `Common/cmdArgs/impl/MacosNativeFullscreenCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/MacosNativeMinimizeCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/ModeCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/MoveCmdArgs.swift` | everything in the file | `common/parse_move_cmd.blood` | same |
| `Common/cmdArgs/impl/MoveMouseCmdArgs.swift` | everything in the file | `common/parse_move_cmd.blood` | same |
| `Common/cmdArgs/impl/MoveNodeToMonitorCmdArgs.swift` | everything in the file | `common/parse_move_cmd.blood` | same |
| `Common/cmdArgs/impl/MoveNodeToWorkspaceCmdArgs.swift` | everything in the file | `common/parse_move_cmd.blood` | same |
| `Common/cmdArgs/impl/MoveWorkpsaceToMonitorCmdArgs.swift` | everything in the file | `common/parse_move_cmd.blood` | same |
| `Common/cmdArgs/impl/QuitServerCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/ReloadConfigCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/ResizeCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/RunCallbackCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/SplitCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/SubscribeCmdArgs.swift` | Parsing | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/SubscribeCmdArgs.swift` | Sending the events | `server/session.blood`, `server/connection.blood` | same |
| `Common/cmdArgs/impl/SummonWorkspaceCmdArgs.swift` | everything in the file | `common/parse_move_cmd.blood` | same |
| `Common/cmdArgs/impl/SwapCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/TestCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/TestNotCmdArgs.swift` | `test-not --help` | `common/parse_cmd.blood` | deliberate difference: we show the usage of `test-not`; AeroSpace shows the one of `test` |
| `Common/cmdArgs/impl/TestNotCmdArgs.swift` | everything else | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/TriggerBindingCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/TrueCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/VolumeCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/WorkspaceBackAndForthCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/impl/WorkspaceCmdArgs.swift` | everything in the file | `common/parse_move_cmd.blood` | same |
| `Common/cmdArgs/joinArgs.swift` | Which arguments get quotes | `common/text.blood` | same |
| `Common/cmdArgs/joinArgs.swift` | everything else | `common/text.blood` | same |
| `Common/cmdArgs/parseCmdArgs.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdArgs/ParsedCliArgs.swift` | everything in the file | `common/arg_scan.blood` | same |
| `Common/cmdArgs/ParsedCmd.swift` | everything in the file | `common/cmd.blood` | same |
| `Common/cmdArgs/parseSpecificCmdArgs.swift` | everything in the file | `common/arg_scan.blood` | same |
| `Common/cmdArgs/SubArgParser.swift` | everything in the file | `common/arg_readers.blood` | same |
| `Common/cmdArgs/subcommandParsers.swift` | everything in the file | `common/parse_cmd.blood` | same |
| `Common/cmdHelpGenerated.swift` | everything in the file | `common/help.blood` | same |
| `Common/model/AeroSpaceEnvVars.swift` | everything in the file | `common/protocol.blood` | same |
| `Common/model/AxAppThreadToken.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/model/CardinalDirection.swift` | everything in the file | `common/model.blood` | same |
| `Common/model/CardinalOrDfsDirection.swift` | everything in the file | `common/cmd.blood` | same |
| `Common/model/clientServer.swift` | `"windowId": 1.0` in a request | `common/protocol.blood` | deliberate difference: rejected; no client sends it |
| `Common/model/clientServer.swift` | Encoding and decoding of requests and answers | `common/protocol.blood` | same |
| `Common/model/clientServer.swift` | Use by the server | `server/connection.blood` | same |
| `Common/model/DfsNextPrev.swift` | everything in the file | `common/cmd.blood` | same |
| `Common/model/Init.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/model/MonitorDescription.swift` | everything in the file | `common/monitor_description.blood` | same |
| `Common/model/NextPrev.swift` | everything in the file | `common/cmd.blood` | same |
| `Common/model/OpaqueWindowId.swift` | everything in the file | `common/cmd.blood` | same |
| `Common/model/Orientation.swift` | everything in the file | `common/geometry.blood` | same |
| `Common/model/sponsorshipPrompts.swift` | Sponsor texts for the menu | none | deliberate difference: left out with the sponsor item, see the row of `AppBundle/ui/MenuBar.swift` in CONFORMANCE.md |
| `Common/model/WorkspaceName.swift` | Whitespace is forbidden in a name | `common/model.blood` | same |
| `Common/model/WorkspaceName.swift` | everything else | `common/model.blood` | same |
| `Common/util/AeroAny.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/ArrayEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/ArrSlice.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/AsyncStreamEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/BoolEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/CaseInsensitiveRegex.swift` | Error text of an invalid regex | `common/regex.blood` | deliberate difference: we give the regex package's reason; Swift prints an unreadable internal error |
| `Common/util/CaseInsensitiveRegex.swift` | `.` matches one visible character | `common/regex.blood` | deliberate difference: it matches one code point, so `^.$` doesn't match an emoji made of several |
| `Common/util/CaseInsensitiveRegex.swift` | Composed and decomposed accents match each other in titles and app names | `wm/text_match.blood` | same |
| `Common/util/CaseInsensitiveRegex.swift` | The same for `test` | `wm/commands/test.blood` | same |
| `Common/util/CaseInsensitiveRegex.swift` | The same for monitor names, and names with accents being equal however they are written | `wm/monitors.blood`, `wm/config_apply.blood`, `server/session.blood`, `wm/commands/shared_workspace_list.blood` | same |
| `Common/util/CaseInsensitiveRegex.swift` | Rejects `a**` and lookbehind | `common/regex.blood` | deliberate difference: we accept more patterns; every pattern that Swift accepts is meant to work |
| `Common/util/CaseInsensitiveRegex.swift` | The same for monitor names and names in the config | `wm/monitors.blood`, `wm/config_apply.blood` | same |
| `Common/util/CaseInsensitiveRegex.swift` | The same for command arguments | `server/session.blood` | same |
| `Common/util/CaseInsensitiveRegex.swift` | everything else | `common/regex.blood` | same |
| `Common/util/CollectionEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/commonUtil.swift` | Crash report asks to report to AeroSpace | `mac/crash.blood` | deliberate difference: it doesn't ask that, because it isn't AeroSpace's bug. It has a stack trace too. Nothing opens if the app runs in a terminal, which shows the message |
| `Common/util/commonUtil.swift` | Exit status after a crash | `app_test/run.sh` | deliberate difference: 101, which Blood gives every trap; upstream calls `fatalError`, so a signal ends it |
| `Common/util/commonUtil.swift` | Text for states that should be impossible | `wm/commands/shared_messages.blood` | deliberate difference: one short sentence instead of the dump for AeroSpace's bug tracker |
| `Common/util/commonUtil.swift` | everything else | `wm/commands/shared_messages.blood` | same |
| `Common/util/ComparableEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/DictionaryEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/EquatableNoop.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/JsonEncoderEx.swift` | everything in the file | `wm/json_out.blood` | same |
| `Common/util/Lateinit.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/MainActorEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/MainActorRef.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/MyFileId.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/NonCopyable.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/NWConnectionEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/OptionalEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/Res.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/SequenceEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/showMessageInGui.swift` | everything in the file | `mac/crash.blood` | same |
| `Common/util/StrictContinuation.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/StringEx.swift` | `joinTruncating` counts characters | `common/text.blood` | same |
| `Common/util/StringEx.swift` | everything else | `common/text.blood` | same |
| `Common/util/StringLogicalSegments.swift` | everything in the file | `common/text.blood` | same |
| `Common/util/TaskEx.swift` | Swift helper or type without behaviour of its own | none | same |
| `Common/util/Withable.swift` | Swift helper or type without behaviour of its own | none | same |
| `Macros/MyMacros.swift` | everything in the file | none | same: compile-time helper without behaviour of its own |
| `PrivateApi/include/module.modulemap` | everything in the file | none | same: only declares a C module |
| `PrivateApi/include/private.h` | everything in the file | `mac/ax_api.blood` | same |
| `PrivateApi/include/private.m` | everything in the file | `mac/ax_api.blood` | same |
