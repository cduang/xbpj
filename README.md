# xbpj preview extension

Target: `Runner.app` / Flutter AOT application.

The plugin is built as a rootless injectable dylib for TrollStore-style injectors. It applies runtime preview-duration overrides, suppresses preview-mask presentation, and logs matching timer/payment selectors for offset refinement.

## Build

GitHub Actions uses Theos on `macos-14` and emits `xbpj-preview.dylib` as an artifact.

## Configuration

- `XBPJ_PREVIEW_SECONDS` (default `86400`)
- `XBPJ_TRACE` (`1` enables selector tracing)

The target app's AOT image is not modified; the dylib is loaded by the injector.
