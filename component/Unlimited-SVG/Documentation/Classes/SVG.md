# SVG

`cs.UnlimitedSVG.SVG.new(model : 4D.File; mmproj : 4D.File {; options : Object})`
converts raster images to SVG documents with the bundled `llama-mtmd-cli`
(llama.cpp) and the baidu/Unlimited-SVG DeepSeek-OCR model. The namespace is
configured independently of the repository/component name. Within the
component, the class is `cs.SVG`.

`model` is the Unlimited-SVG language model GGUF (for example
`Unlimited-SVG-Q8_0.gguf`) and `mmproj` the vision projector GGUF (for example
`mmproj-Unlimited-SVG-F16.gguf`). Neither is bundled with the component: the
pair is about 4 GB and must be provided by the host application. The files
must exist and have the `.gguf` extension; the model path is never guessed
from PATH or downloaded at runtime.

`options` is optional:

| Key | Type | Default | Meaning |
| --- | --- | --- | --- |
| `timeout` | Integer | 1800 | Whole-process timeout in seconds |
| `maxTokens` | Integer | 30000 | `-n` generated-token limit |
| `contextSize` | Integer | 32768 | `-c` context size |
| `temperature` | Real | 0 | `--temp` sampling temperature |
| `ngl` | Integer | 999 | `-ngl` GPU layers (0 forces CPU) |
| `prompt` | Text | `"SVG:"` | Text prompt sent after the image marker |

Invalid constructor arguments never throw: the first method call reports
them as `invalid_argument` with the offending field and value. Unknown
option keys are ignored for forward compatibility.

| Method | Result |
| --- | --- |
| `convert(image : 4D.File) : Object` | Extracted SVG document in `result.value.svg` |
| `version() : Object` | Parsed llama.cpp banner in `result.value.version` |

Both are synchronous, close stdin and enforce a finite process timeout
(`timeout`, default 1800 seconds: a full conversion generates up to 30000
tokens). Success is `{ok:true, stdout:Text, stderr:Text, exitCode:0,
value:Object}`. For `convert`, `value` is `{svg:Text, image:Text}` where
`svg` runs from the first `<svg` through the closing `</svg>` of the CLI
stdout — the same extraction rule the upstream baidu/Unlimited-SVG inference
script uses. llama.cpp load/generation logs go to stderr and are kept in
`result.stderr`. For `version`, `value` is `{version:Text, raw:Text}` parsed
from the stderr banner `version: <version> (build N, commit <hash>)` of the
pinned llama.cpp submodule.

Sampling: the default `temperature:0.6` follows the upstream project's
recommendation for natural images. Greedy decoding (`temperature:0`) can
degenerate into repetitive path-token loops that never emit `</svg>`; keep
`0.5-0.8` unless you have a reason to lower it. Generation is not
bit-for-bit deterministic for `temperature > 0`.

Failures have `ok:false` and `error:{code,message{,details}}`. Process
results retain stdout/stderr/exitCode when available; prelaunch failures
have no exitCode. Codes: `missing_executable`, `unsupported_platform`,
`unsupported_architecture`, `invalid_argument`, `launch_failed`,
`process_error`, `process_terminated`, `cli_error`, `invalid_protocol`
(unrecognized `--version` banner) and `no_svg` (the model did not produce a
complete `<svg>...</svg>` document within `maxTokens`).

```4d
var $tool : cs.UnlimitedSVG.SVG
var $model; $mmproj; $image : 4D.File
$model:=File("/models/Unlimited-SVG-Q8_0.gguf"; fk posix path)
$mmproj:=File("/models/mmproj-Unlimited-SVG-F16.gguf"; fk posix path)
$tool:=cs.UnlimitedSVG.SVG.new($model; $mmproj)
$result:=$tool.convert(File("/path/to/input.png"))
If ($result.ok)
  TEXT TO DOCUMENT("/path/to/output.svg"; $result.value.svg)
Else
  ALERT($result.error.code+": "+$result.error.message)
End if
```

The process adapter classes `_CLI` and `_Process` are implementation
details; underscore names are not an access-control boundary in 4D.
