# setapp-cli

[![Latest GitHub release](https://img.shields.io/github/release/maximlevey/setapp-cli.svg)](https://github.com/maximlevey/setapp-cli/releases)
[![MIT License](https://img.shields.io/github/license/maximlevey/setapp-cli)](LICENSE)
![macOS 12+](https://img.shields.io/badge/macOS-12%2B-blue)

Install and manage [Setapp](https://setapp.com) apps from the command line.

```sh
brew install maximlevey/tap/setapp-cli
```

Paste that in a macOS Terminal. `setapp-cli` needs Setapp installed and signed in, on macOS 12 or later. Read about [other installation options](https://github.com/maximlevey/setapp-cli/wiki/Installation).

### What does setapp-cli do?

`setapp-cli` installs, removes and reinstalls Setapp apps without opening Setapp, so you can script them. It finds apps by name in Setapp's catalogue and tells Setapp to install them, the same way the Setapp app does.

```console
$ setapp-cli install Weave
==> Installing Weave
Weave was successfully installed!
$ setapp-cli list
CleanShot X  Weave
```

`setapp-cli check` lists apps you already have in `/Applications` that Setapp also offers, and `setapp-cli check --install` installs Setapp's versions of them.

### AppList

An AppList is a plain-text list of Setapp apps, one per line, like a Homebrew Brewfile. Write one from the apps you have, keep it in your dotfiles, and install everything in it on a new Mac:

```sh
setapp-cli bundle dump      # writes ~/.setapp/AppList
setapp-cli bundle install   # installs everything in it
```

`setapp-cli bundle check` says whether everything in your AppList is installed, and `setapp-cli bundle cleanup` lists the Setapp apps that aren't in it.

## Documentation

Read the `setapp-cli` manual with `setapp-cli help`, or `setapp-cli help <command>` for a single command.

Read [installation](https://github.com/maximlevey/setapp-cli/wiki/Installation),
[usage](https://github.com/maximlevey/setapp-cli/wiki/Usage),
[AppLists](https://github.com/maximlevey/setapp-cli/wiki/AppLists),
[troubleshooting](https://github.com/maximlevey/setapp-cli/wiki/Troubleshooting)
and [how it works](https://github.com/maximlevey/setapp-cli/wiki/How-it-works),
including [Setapp 3.53.0 and later](https://github.com/maximlevey/setapp-cli/wiki/Setapp-3.53.0-and-later), on the [wiki](https://github.com/maximlevey/setapp-cli/wiki).

## Contributing

Bug reports and pull requests are welcome.

First, read [Building](https://github.com/maximlevey/setapp-cli/wiki/Building) on the wiki for how to build and test `setapp-cli`.

A good way to start is:

- fork the repo and create a branch from `main`
- make your change, with tests where it makes sense
- run `swift test` and `make lint` (needs [SwiftLint](https://github.com/realm/SwiftLint) and [SwiftFormat](https://github.com/nicklockwood/SwiftFormat))
- [open a pull request](https://github.com/maximlevey/setapp-cli/compare) and fill in the template, deleting any sections that don't apply

For a bug fix or something small, you don't need to open an issue first: just open a pull request. For anything larger, [open an issue](https://github.com/maximlevey/setapp-cli/issues) first so we can agree on the approach.

## License

setapp-cli is under the [MIT License](LICENSE).
