# setapp-cli

![macOS](https://img.shields.io/badge/macOS-12%2B-blue)
![Swift](https://img.shields.io/badge/swift-5.9-orange)
![License](https://img.shields.io/badge/license-MIT-green)

Install and manage [Setapp](https://setapp.com) apps from the command line. Save your app list to an AppList file, check it into your dotfiles, and restore it on a new Mac -- like Homebrew, but for Setapp.

## Quick start

### Installation

With [Homebrew](https://brew.sh):

```sh
brew install maximlevey/tap/setapp-cli
```

Or with the install script, which puts the latest release in `~/.local/bin`:

```sh
curl -fsSL https://raw.githubusercontent.com/maximlevey/setapp-cli/main/install.sh | bash
```

### Uninstalling

```sh
setapp-cli uninstall
```

This removes `setapp-cli` and the files it keeps on your Mac. Setapp and its apps aren't changed. If Homebrew installed it, finish with:

```sh
brew uninstall setapp-cli
brew cleanup --scrub setapp-cli
```

The second command removes Homebrew's cached download of Setapp 3.52.3.

### Usage

```
USAGE: setapp-cli <subcommand>

OPTIONS:
  --version               Show the version.
  -h, --help              Show help information.

SUBCOMMANDS:
  install                 Install a Setapp app by name.
  remove                  Uninstall a Setapp app.
  reinstall               Uninstall then reinstall a Setapp app.
  list                    List installed Setapp apps.
  search                  Search the Setapp catalogue.
  check                   Find locally installed apps that are available via Setapp.
  bundle                  Manage AppList files for saving and restoring app lists.
  diag                    Print diagnostics about the connection to Setapp as JSON.
```

If Setapp.app is somewhere `setapp-cli` can't find it, pass `--setapp-path` or set `SETAPP_APP_PATH`.

### Setapp 3.53.0 and later

From version 3.53.0, Setapp only accepts install and remove requests from its own apps (see [issue 5](https://github.com/maximlevey/setapp-cli/issues/5)). To keep working with these versions, `setapp-cli` borrows the background agent from Setapp 3.52.3, the last version without that check:

- `setapp-cli` keeps Setapp 3.52.3's archive (about 110 MB) and, when the agent is needed, unpacks it to the temporary folder and checks it's signed by Setapp. If macOS clears the temporary folder, it's unpacked again.
- Installed with Homebrew, the formula downloads the archive from Setapp's own servers, checks its SHA-256, and keeps it inside setapp-cli's own install. `brew uninstall setapp-cli` removes it.
- Otherwise, the first time it's needed, `setapp-cli` downloads the archive itself, checks its SHA-256, and keeps it in `~/Library/Application Support/setapp-cli/sidecar/`.
- While a command installs or removes apps, Setapp's agent is stopped and the 3.52.3 agent takes its place. It uses the same account, so you stay signed in. When the command ends, Setapp's own agent starts again, usually within a few seconds. If a command is killed before it can do that, the next `setapp-cli` command does it.
- The 3.52.3 agent rewrites Setapp's app catalog in its older format, which drops details newer versions show, such as each app's privacy policy. `setapp-cli` keeps a copy of the catalog while the older agent runs and puts it back afterwards.
- Only one `setapp-cli` command uses the agent at a time. Another command that installs or removes apps waits for the first to finish.
- Setapp.app itself isn't changed and keeps updating as usual. The Setapp window may briefly lose its connection while a command runs.
- `list`, `search`, `check` and the read-only `bundle` commands don't use the agent and are unaffected.

`setapp-cli` tries Setapp's download server first, then the storage behind it, then a copy of the same file saved on the [Wayback Machine](https://web.archive.org/web/20261216223833/https://dl.devmate.com/com.setapp.DesktopClient/146/1778598233/Setapp-146.zip). Every copy must match the same checksum. If none of them work, set `SETAPP_AGENT_SOURCE` to another URL or to a local copy of `Setapp-146.zip`. To remove a downloaded archive, delete the folder above. Nothing else is left behind once a command finishes.

## Documentation

See the [wiki](https://github.com/maximlevey/setapp-cli/wiki) for full documentation.

## Building and testing

Run `make build` for a universal release, or `swift build` for a debug build.
The CLI discovers the current user's Setapp framework directory at startup;
downloaded binaries do not need a framework path embedded by the builder.

Run `swift test` for unit tests and `./Tests/Scripts/test-framework-loading.sh` for a
framework-loading regression test that does not require Setapp or an account.
The regression test covers transitive frameworks, sibling dylibs, paths with
spaces, and preserving arguments across the startup relaunch.

## Contributing

Bug reports and pull requests are welcome. For anything large, open an [issue](https://github.com/maximlevey/setapp-cli/issues) first so we can agree on the approach.

1. Fork the repo and create a branch from `main`.
2. Make your change, with tests where it makes sense.
3. Run `swift test` and `make lint` (needs [SwiftLint](https://github.com/realm/SwiftLint) and [SwiftFormat](https://github.com/nicklockwood/SwiftFormat)).
4. Open a pull request and fill in the template, deleting any sections that don't apply.

## License

[MIT License](LICENSE)

Copyright (c) 2026 Maxim Levey
