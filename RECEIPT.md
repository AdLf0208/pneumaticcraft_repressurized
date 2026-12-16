# Package receipt - pneumaticcraft 0.2.6

| field | value |
|---|---|
| version | `0.2.6` |
| file | `pneumaticcraft.hmod` |
| bytes | 267,508 |
| sha256 | `b6ab7adb64e7e4630ff3a4a9a52b619bb73931f8bbb39ff73331339ea851bda9` |
| source | the 0.2.6 port tree (recorded in `notes.md`) |
| game | 26.3 |
| horizon | `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` |
| horizon-mixins | `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` |

## Verification of these exact bytes

Two `cargo horizon-mod build` runs are byte-identical; `cargo horizon-mod check` and
`cargo horizon-mod fits --build 7ec3f5b` pass; the hosted pipeline (GitHub Actions run
49889797808 on `test/github-actions-pneumaticcraft`) is green, with the inverted SELFTEST
leg failing as it must. **Not yet published**: no `0.2.6` release asset or tag exists; the
package is delivered in the port tree until the next submission is staged. See `notes.md`.
