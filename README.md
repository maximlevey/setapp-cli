# setapp-cli

![macOS](https://img.shields.io/badge/macOS-12%2B-blue)
![Swift](https://img.shields.io/badge/swift-5.9-orange)
![License](https://img.shields.io/badge/license-MIT-green)

Install and manage [Setapp](https://setapp.com) apps from the command line. Save your app list to an AppList file, check it into your dotfiles, and restore it on a new Mac -- like Homebrew, but for Setapp.

## Quick start

### Installation

```sh
curl -fsSL https://raw.githubusercontent.com/maximlevey/setapp-cli/main/install.sh | bash
```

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

### Known limitation

Recent versions of Setapp (seen with 3.57.2) only accept requests from Setapp's own apps. With those versions, anything that installs or removes apps fails; `list`, `search`, `check` and the read-only `bundle` commands still work. See [issue 5](https://github.com/maximlevey/setapp-cli/issues/5).

## Documentation

See the [wiki](https://github.com/maximlevey/setapp-cli/wiki) for full documentation.

## Building and testing

Run `make build` for a universal release, or `swift build` for a debug build.
The CLI discovers the current user's Setapp framework directory at startup;
downloaded binaries do not need a framework path embedded by the builder.

Run `swift test` for unit tests and `bash ./test-framework-loading.sh` for a
framework-loading regression test that does not require Setapp or an account.
The regression test covers transitive frameworks, sibling dylibs, paths with
spaces, and preserving arguments across the startup relaunch.

## Contributing

Bug reports and pull requests are welcome. For anything large, open an [issue](https://github.com/maximlevey/setapp-cli/issues) first so we can agree on the approach.

1. Fork the repo and create a branch from `main`.
2. Make your change, with tests where it makes sense.
3. Run `swift test` and `make lint` (needs [SwiftLint](https://github.com/realm/SwiftLint) and [SwiftFormat](https://github.com/nicklockwood/SwiftFormat)).
4. Open a pull request using the template that fits: [bug fix](.github/PULL_REQUEST_TEMPLATE/bug_fix.md) or [feature](.github/PULL_REQUEST_TEMPLATE/feature.md).

GitHub doesn't offer a choice of template, so add `&template=bug_fix.md` or `&template=feature.md` to the URL of the page where you open the pull request (use `?` instead of `&` if the URL has no `?` yet), or paste the template in.

## License

[MIT License](LICENSE)

Copyright (c) 2026 Maxim Levey
