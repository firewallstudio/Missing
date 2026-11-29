# Third-party modules in Mole's Go programs

Mole V1.75.0 (commit `9c8d45c`) ships two Go programs, `analyze` and `status`, built by upstream with Go 1.26.10 (`CGO_ENABLED=0`). Both are GPL-3.0 as part of Mole; their source is in `cmd/` of the upstream repository at that commit.

## Linked into the release binaries

From `go version -m` on the four official release binaries (arm64 and amd64 report the same modules). Licences were read from each module's own repository at the listed version (the LICENSE file at that tag or commit).

| Module | Version | Used by | Licence |
| --- | --- | --- | --- |
| Go standard library (`github.com/golang/go`) | go1.26.10 | both | BSD-3-Clause |
| github.com/aymanbagabas/go-osc52/v2 | v2.0.1 | both | MIT |
| github.com/cespare/xxhash/v2 | v2.3.0 | analyze | MIT |
| github.com/charmbracelet/bubbletea | v1.3.10 | both | MIT |
| github.com/charmbracelet/colorprofile | v0.4.1 | both | MIT |
| github.com/charmbracelet/lipgloss | v1.1.0 | both | MIT |
| github.com/charmbracelet/x/ansi | v0.11.10 | both | MIT (repository LICENSE) |
| github.com/charmbracelet/x/cellbuf | v0.0.14 | both | MIT (repository LICENSE) |
| github.com/charmbracelet/x/term | v0.2.2 | both | MIT (repository LICENSE) |
| github.com/clipperhouse/displaywidth | v0.11.0 | both | MIT |
| github.com/clipperhouse/uax29/v2 | v2.7.0 | both | MIT |
| github.com/ebitengine/purego | v0.11.2 | status | Apache-2.0 |
| github.com/lucasb-eyer/go-colorful | v1.4.1 | both | MIT |
| github.com/mattn/go-isatty | v0.0.20 | both | MIT |
| github.com/mattn/go-runewidth | v0.0.27 | both | MIT |
| github.com/muesli/ansi | v0.0.0-20230316100256-276c6243b2f6 | both | MIT |
| github.com/muesli/cancelreader | v0.2.2 | both | MIT |
| github.com/muesli/termenv | v0.16.0 | both | MIT |
| github.com/rivo/uniseg | v0.4.7 | both | MIT |
| github.com/shirou/gopsutil/v4 | v4.26.10 | status | BSD-3-Clause (includes a part under the Go Authors' BSD licence) |
| github.com/tklauser/go-sysconf | v0.4.0 | status | BSD-3-Clause |
| github.com/xo/terminfo | v0.0.0-20220910002029-abceb7e1c41e | both | MIT |
| golang.org/x/sys (`github.com/golang/sys`) | v0.50.0 | both | BSD-3-Clause |

## In go.mod but not linked into the macOS binaries

Required by other platforms or by tooling; listed for completeness. Licences checked from each repository's current default branch (GitHub licence detection), not at the exact version.

| Module | Version | Licence |
| --- | --- | --- |
| github.com/erikgeiser/coninput | v0.0.0-20211004153227-1c3628e74d0f | MIT |
| github.com/go-ole/go-ole | v1.3.0 | MIT |
| github.com/lufia/plan9stats | v0.0.0-20251013123823-9fd1530e3ec3 | BSD-3-Clause |
| github.com/mattn/go-localereader | v0.0.1 | MIT |
| github.com/power-devops/perfstat | v0.0.0-20260805114148-88456608a4f6 | MIT |
| github.com/tklauser/numcpus | v0.12.0 | Apache-2.0 |
| github.com/yusufpapurcu/wmi | v1.2.4 | MIT |
| golang.org/x/text (`github.com/golang/text`) | v0.39.0 | BSD-3-Clause |
