# Vendor/mole

This folder holds an **unmodified** copy of [Mole](https://github.com/tw93/Mole), an open-source command-line Mac cleaner by tw93, licensed under the **GNU General Public License v3.0** (full text in [`LICENSE`](LICENSE)).

- Version: tag `V1.75.0`, upstream commit `9c8d45cfa256df5fdce8c804e28b6b486bd6efaf` (also recorded in [`VERSION`](VERSION)).
- Contents: the files an installed Mole needs at run time, byte-identical to upstream at that commit: the `mole` entry script, the `mo` alias, `bin/*.sh`, `lib/**` and `LICENSE`. Tests, documentation, install scripts and the Go sources are not copied here.
- Complete corresponding source, including the Go programs in `cmd/` and the build files `go.mod` / `go.sum`: <https://github.com/tw93/Mole/tree/9c8d45cfa256df5fdce8c804e28b6b486bd6efaf> (tag [`V1.75.0`](https://github.com/tw93/Mole/releases/tag/V1.75.0)).
- The two Go programs (`analyze`, `status`) are not committed. `tools/fetch-mole.sh` downloads the official release binaries of the same tag, checks them against pinned SHA-256 values, and `build.sh` places them in the app as `bin/analyze-go` and `bin/status-go`. The Go modules they are built from are listed in [`THIRD-PARTY.md`](THIRD-PARTY.md).

`build.sh` copies this folder to `Missing.app/Contents/Resources/mole/`. Missing runs Mole there as a separate program; Missing's own code does not include or link any Mole code, and Missing's MIT licence does not apply to the files in this folder.

"Mole" is the name of the upstream project. Missing is not affiliated with or endorsed by Mole or its author.

## Updating

```bash
tools/fetch-mole.sh --vendor <tag>   # replaces mole, mo, bin/, lib/, LICENSE and VERSION with upstream <tag>
```

Then put the new tag and the printed SHA-256 values into `MOLE_TAG` and `pin()` in `tools/fetch-mole.sh`, update this README and `THIRD-PARTY.md` (check the new `go.mod`), and build. Never edit the upstream files here by hand.
