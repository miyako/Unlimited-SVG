# Unlimited-SVG for 4D

## Approved 4D component migration

- The root `Info.plist` is authoritative at `21.0.0`; its `CFBundleShortVersionString` and `CFBundleVersion` must match `template.json` and `package.json`.
- Release archives use `<name>.4dbase/Contents/`, including `Contents/Info.plist`, `Contents/Resources/`, `Contents/Libraries/`, and `Contents/<name>.4DZ`. Source component folders retain their original project layout.
- **Build** is the only release dispatch. Its `mode` input defaults to `patch`; the integrated bump job reads the plist, commits and pushes synchronized source, and preflight/build/publication use the resulting SHA and prefix-free tag. `bump-version.yml` is retired. Earlier text describing a separate Bump workflow or an old package layout is superseded by this contract.


[Unlimited-SVG](https://github.com/baidu/Unlimited-SVG) is Baidu's
image-to-SVG model: give it a PNG/JPEG/WebP and it writes a complete,
editable `<svg>` document (gradients, paths, text) — no tracing step, no
cloud service. This repository packages that model for **4D developers** as a
real 4D component: install it in a host project, call one class method, get an
SVG string.

The heavy lifting runs in the upstream
[llama.cpp](https://github.com/ggml-org/llama.cpp) `llama-mtmd-cli`
multimodal executable, built from a pinned submodule and bundled inside the
component for macOS (universal x86_64/arm64) and Windows x64. The 4D class
`cs.UnlimitedSVG.SVG` starts that process, feeds it the image and returns the
generated markup.

## Quick start

1. **Install the component.** In your host project's Dependency manager add the
   GitHub dependency `miyako/Unlimited-SVG` (or unzip the release's
   `Unlimited-SVG.zip` and copy `Unlimited-SVG.4dbase` into your host's
   `Components/` folder). The CLI binary ships inside the component — nothing
   else to install. Requires 4D 20 R6+ / current LTS.
2. **Get the model files** (not distributed with the component, ~4 GB total):

   ```sh
   curl -LO https://huggingface.co/markldn/Unlimited-SVG-GGUF/resolve/main/Unlimited-SVG-Q8_0.gguf
   curl -LO https://huggingface.co/markldn/Unlimited-SVG-GGUF/resolve/main/mmproj-Unlimited-SVG-F16.gguf
   ```

   `Unlimited-SVG-Q8_0.gguf` is the language model, `mmproj-Unlimited-SVG-F16.gguf`
   the vision projector. Both are required; place them anywhere your host can read.
3. **Convert an image:**

```4d
var $model; $mmproj; $image : 4D.File
var $tool : cs.UnlimitedSVG.SVG
var $result : Object

$model:=File("/models/Unlimited-SVG-Q8_0.gguf"; fk posix path)      // Windows: fk platform path
$mmproj:=File("/models/mmproj-Unlimited-SVG-F16.gguf"; fk posix path)
$image:=File("/Users/me/Desktop/BugBase Client.png"; fk posix path)

$tool:=cs.UnlimitedSVG.SVG.new($model; $mmproj)
$result:=$tool.convert($image)
If ($result.ok)
	// $result.value.svg is the complete "<svg …>…</svg>" document
	textArea.setText($result.value.svg)
Else
	ALERT($result.error.code+": "+$result.error.message)
End if
```

A minimal runnable project lives in
[examples/convert-image](examples/convert-image/README.md) — it also shows the
headless `tool4d` request/status pattern and converts this repository's sample
image to a valid ~8 KB SVG in seconds on Apple Silicon.

## The `cs.UnlimitedSVG.SVG` class

```4d
$tool:=cs.UnlimitedSVG.SVG.new($model; $mmproj; $options)  // $options optional
$result:=$tool.convert($image)   // -> {ok, value:{svg, image}} or {ok:false, error}
$version:=$tool.version()        // -> {ok, value:{version, raw}}
```

| Option | Type | Default | Meaning |
| --- | --- | --- | --- |
| `timeout` | Integer | 1800 | Process timeout in seconds per conversion |
| `maxTokens` | Integer | 30000 | `-n` generation budget |
| `contextSize` | Integer | 32768 | `-c` context size |
| `temperature` | Real | 0.6 | `--temp` sampling temperature |
| `ngl` | Integer | 999 | `-ngl` GPU layers (full offload) |
| `prompt` | Text | `"SVG:"` | Text prompt sent with the image |

- **Construction never launches a process** and never throws; invalid
  arguments are remembered and reported by the first call.
- Each `convert()` runs one synchronous `llama-mtmd-cli` process through
  `4D.SystemWorker` and extracts the SVG from stdout with the same
  `<svg …>…</svg>` rule the upstream inference script uses. Load/generation
  logs (stderr) are preserved in error details.
- Failures return `ok:false` with `error:{code, message{, details}}`:
  `invalid_argument` (bad files/options), `missing_executable`,
  `unsupported_platform`, `unsupported_architecture`, `launch_failed`,
  `process_error` (nonzero exit/timeout), `no_svg` (model produced no
  complete document). Prelaunch failures do not invent an exit code.
- A nonempty stderr is not by itself a failure.
- Full contract: [SVG.md](component/Unlimited-SVG/Documentation/Classes/SVG.md).

### Practical notes

- **Keep `temperature` near 0.6.** Greedy decoding (`0`) can degenerate into
  repetitive path loops that never emit `</svg>`; the upstream recommendation
  for natural images is 0.5–0.8. Output is not bit-for-bit deterministic.
- Budget time: image encoding is ~7 s on Apple Silicon; generation takes a few
  minutes on Metal, longer on CPU. The default timeout is 1800 s.
- Results are standalone XML (`xmllint --noout out.svg` verifies) and typically
  a few thousand path elements — fully editable with 4D's SVG area commands or
  any vector editor.
- The model files and every input are validated up front (existence, `.gguf`
  extension, supported platform/architecture) before any process starts.

## Architecture boundary

This is a **CLI-backed 4D component**, not a native 4D plug-in: host code calls
component classes, which launch the bundled `llama-mtmd-cli` as a separate
process. Install the component through the Dependency manager or
`Components/`; its executable ships in `Resources/bin/`. No plug-in
installation is involved, no shell is invoked, no PATH lookup: the component
resolves its executable only from its own `/RESOURCES/bin`, quotes every
argument itself (UTF-8, spaces, quotes, Unicode; NUL is rejected), and closes
stdin immediately.

Windows ARM64 hosts are unsupported for the 4D component (the bundled Windows
binary is x64; macOS binaries are universal x86_64+arm64).

## Standalone CLI releases

Each release also publishes the raw multimodal CLI for non-4D automation:

| Asset | Contents |
| --- | --- |
| `llama-mtmd-cli-macos-universal.zip` | x86_64 + arm64 Mach-O (byte-identical to the component's bundled binary) |
| `llama-mtmd-cli-windows-x64.zip` | x64 PE, Authenticode-signed through the central signing service (every version) |
| `llama-mtmd-cli-windows-arm.zip` | Windows ARM64 build, unsigned, for standalone experimentation |

A working invocation (what the component sends):

```sh
llama-mtmd-cli -m Unlimited-SVG-Q8_0.gguf --mmproj mmproj-Unlimited-SVG-F16.gguf \
  --image photo.png -p "SVG:" -c 32768 -n 30000 --temp 0.6 \
  --no-mmproj-offload -ngl 999 --no-warmup --jinja
```

The generated SVG appears on stdout; logs go to stderr. `--jinja` is required
(chat template handling); `--temp 0.6` avoids greedy-loop degeneration.

## Requirements

| Surface | Specification |
| --- | --- |
| 4D host | 4D 20 R6+ / compatible current LTS (Dependency manager GitHub support) |
| macOS | macOS 12+ for the C++ CLI (universal x86_64 + arm64); Metal for GPU offload |
| Windows | x64 (Server 2022-era toolchain); ARM64 hosts are unsupported for the 4D component |
| Model files | `Unlimited-SVG-Q8_0.gguf` + `mmproj-Unlimited-SVG-F16.gguf` (~4 GB, not bundled) |
| llama.cpp | Pinned submodule revision, `version: 1.2.0-dev (build 1, commit 7b923e6)` |

## Install after release

In the host's `Project/Sources/dependencies.json`:

```json
{
  "version": 2100,
  "dependencies": {
    "Unlimited-SVG": {"github": "miyako/Unlimited-SVG", "tag": "21.0.0"}
  }
}
```

Use **prefix-free** component tags: `0.1.0`, not `v0.1.0` (Dependency manager
convention; the pipeline rejects prefixed tags). Component versions are plain
SemVer and are unrelated to 4D's
[Follow 4D version](https://blog.4d.com/follow-4d-version-a-smarter-way-to-manage-your-dependencies/)
rule, which aligns tags to host versions instead: LTS `x.y.p` (e.g. `20.2.3`
for the 4D 20.2 line) and R releases `xRy.p` (e.g. `20R3.2`). An ordinary
`0.1.0` release does **not** activate Follow4D matching, and this pipeline does
not publish host-aligned R-style tags. The release asset is exactly
`Unlimited-SVG.zip` containing `Unlimited-SVG.4dbase/`. Manual installation:
unzip and copy `Unlimited-SVG.4dbase` into the host's `Components/` folder.
The packed component ships compiled code (`.4DZ` + native `Libraries/`), the
bundled CLI binaries, and redistribution notices for llama.cpp (MIT) and the
model (MIT) under `Resources/licenses/`.

## For contributors: build, validate, release

Agent-facing implementation/acceptance rules live in [AGENTS.md](AGENTS.md).
Essential commands:

```sh
python3 scripts/doctor.py --root .                       # read-only inspection
python3 -m unittest discover -s tests                    # full unit suite
python3 scripts/build_cli.py --root . --target macos-arm64   # native build (+ manifest)
python3 scripts/ci_config.py assemble --root .           # universal macOS + Windows resources
python3 scripts/accept_local.py --root . --repository miyako/Unlimited-SVG \
  --tool4d /path/to/tool4d                               # local unsigned acceptance (partial)
```

- The CLI is **C++**: `cli/CMakeLists.txt` wraps the pinned `cli/llama.cpp`
  submodule into the `llama-mtmd-cli` target (static linkage, embedded Metal,
  no OpenSSL). Each build writes `build/<target>/build-manifest.json` binding
  source inputs, commit and binary SHA256; assembly refuses stale/mixed
  artifacts. Nonnative C++ targets must come from CI's native runners —
  cross mode fails explicitly.
- Real 4D stages use free [tool4d](https://developer.4d.com/docs/20/Admin/cli#tool4d)
  (pinned download): source host tests, actual `Compile project`
  (`x86_64_generic`, `arm64_macOS_lib`), deterministic packing, and compiled
  host tests against the unpacked ZIP.
- The host fixture (`tests/host/`) drives real namespaced `cs.UnlimitedSVG.SVG`
  calls headlessly, including a renamed copy of the actual CLI and Unicode/space
  path handling; the example project shows the same pattern end to end.

Three workflows: nonpublishing **CI** (`ci.yml`), source-only **Bump version**
(`bump-version.yml`), and main-only **Build** (`build.yml`) which compiles,
assembles, accepts the compiled package in a real 4D host, verifies all
release assets (component ZIP, DMG/signing proof when signed, the three
standalone CLI ZIPs and their evidence JSON) and only then creates the
prefix-free tag and GitHub release. Signing is opt-in through
`release-policy.json` (`apple_notarized_versions`,
`windows_authenticode_versions`); defaults are unsigned, and local unsigned
acceptance needs no credentials. This repository signs **every** Windows
release (`windows_authenticode_versions: ["*"]`): `windows_stage` uploads only
the tested `llama-mtmd-cli.exe`, the central signing service returns the signed
binary plus `evidence.json`, and `windows_verify` re-checks the PE fields,
Authenticode chain, publisher and CLI vectors before the executable is
accepted into the bundle. Hosted 4D stages are enabled by the repository
variable `FOURD_ENABLED=true`.

The inherited workflow semantics are enforced by `workflow-contract.json`
([AGENTS.md](AGENTS.md#enforced-generated-contract-and-bounded-configuration)).
Before workflow edits or local workflow tests, install the pinned parser and
validate the contract:

```sh
python3 -m pip install -r tooling/requirements-workflow.txt
python3 scripts/workflow_contract.py --root .
```

Signing credentials are **user-owned**: agents never read, set or upload
secret values. The
[setup guide](AGENTS.md#user-owned-credential-setup-and-reuse) and the bundled
`scripts/set-release-secrets.sh` helper register the six required Apple
secret names in the destination repository from the user's own terminal;
Windows Authenticode additionally requires explicit enrollment in the central
signing policy ([`miyako/4d-windows-signing`](https://github.com/miyako/4d-windows-signing)):
this repository is allowlisted for its `build.yml` caller on `refs/heads/main`
with the exact file `llama-mtmd-cli.exe`. No Azure credential is stored here;
the reusable workflow performs its own caller authorization and OIDC login.
Missing credentials or a missing allowlist entry leave the signed path
unavailable — the pipeline never silently falls back to unsigned publication
for a version the policy requires signed.

## Licensing and provenance

This repository's scaffold and glue code are MIT ([LICENSE](LICENSE)). The
bundled `llama-mtmd-cli` is built from the llama.cpp submodule
([MIT](component/Unlimited-SVG/Resources/licenses/llama.cpp-LICENSE)), and the
Unlimited-SVG model originates from
[baidu/Unlimited-SVG](https://github.com/baidu/Unlimited-SVG)
([MIT](component/Unlimited-SVG/Resources/licenses/Unlimited-SVG-model-LICENSE));
notices are bundled in `Resources/licenses/`. Model GGUF conversions are
downloaded separately and are not distributed by this repository. 4D and tool4d
are separately licensed vendor tools.

Conventions verified against [miyako/shadow](https://github.com/miyako/shadow),
[miyako/docling-4d](https://github.com/miyako/docling-4d) and
[4d-class-compiler](https://github.com/miyako/4d-class-compiler); no upstream
feature code or artwork was copied. Official references:
[components](https://developer.4d.com/docs/Project/components),
[Compile project](https://developer.4d.com/docs/commands/compile-project),
[SystemWorker](https://developer.4d.com/docs/API/SystemWorkerClass).
