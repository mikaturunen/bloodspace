# Remove Bloodspace

In the folder of the repository:

```sh
tools/uninstall.sh --dry-run
tools/uninstall.sh
```

The first command only shows what the second will do. Your config stays, unless you add `--config`.

## What it does

1. It quits Bloodspace, which puts your windows back. If that fails, it stops and removes nothing.
2. It removes what macOS keeps: the login item, the Accessibility permission and the saved settings. For the login
   item it runs a small program inside the app, because macOS lets only the app itself remove it.
3. It removes the app, the `bloodspace` command and the shell completion, and folders that the installation
   created and that are empty now.
4. It removes the files that Bloodspace wrote: its socket, the two lock files next to it and the saved layout in `/tmp`, the crash report, and
   its folders in `~/Library/Caches` and `~/Library/Saved Application State`.

If something couldn't be removed, the script lists it at the end and exits with 1.

## What stays

- **Your config**, `~/.bloodspace.toml` or `~/.config/bloodspace/bloodspace.toml`. To delete it too:
  `tools/uninstall.sh --config`
- **`~/.aerospace.toml`**, if you have one. The script never touches it.
- **Files that you changed** after the installation, such as an edited completion file.
- **Lines that you added yourself** to `~/.zshrc` or a similar file.
- **The repository** with its `build` folder, and the Blood compiler.

If you installed with `--prefix DIR`, remove it with `tools/uninstall.sh --prefix DIR`. That removes only
what is in this folder.

## By hand

Use this if you don't have the repository anymore, or if the script says that there is no record of an
installation.

1. If your config has `start-at-login = true`, set it to `false` and run `bloodspace reload-config`.
2. Quit Bloodspace in its menu.
3. Remove the permission and the settings:

   ```sh
   tccutil reset Accessibility bloodspace
   defaults delete bloodspace
   ```

   The second command prints an error if there are no settings. That is fine.
4. Delete the app and the command. If you have no Homebrew, the command is in `~/.local/bin`:

   ```sh
   rm -r ~/Applications/Bloodspace.app
   rm /opt/homebrew/bin/bloodspace
   ```

5. Delete the completion files that exist. Without Homebrew they are below `~/.local/share`:

   ```sh
   rm -f /opt/homebrew/share/zsh/site-functions/_bloodspace
   rm -f /opt/homebrew/etc/bash_completion.d/bloodspace
   rm -f /opt/homebrew/share/fish/vendor_completions.d/bloodspace.fish
   ```

6. Delete what Bloodspace wrote:

   ```sh
   rm -rf ~/Library/Application\ Support/bloodspace ~/Library/Caches/bloodspace
   rm -rf ~/Library/Saved\ Application\ State/bloodspace.savedState
   rm -f /tmp/bloodspace/bloodspace-runtime-error.txt
   rm -f "/tmp/bloodspace-$USER.sock" "/tmp/bloodspace-$USER.sock.lock"
   rm -f "/tmp/bloodspace-$USER.sock.restoring" "/tmp/bloodspace-$USER.world.json"
   ```

7. If System Settings still lists Bloodspace under General > Login Items & Extensions or under Privacy &
   Security > Accessibility, remove it there with "-".
