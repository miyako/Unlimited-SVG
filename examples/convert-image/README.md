# Unlimited-SVG example: convert an image to SVG

This host project shows the smallest complete use of the
[`miyako/Unlimited-SVG`](../../README.md) 4D component: convert a bitmap
image (PNG, JPEG, WebP, …) into an editable SVG through the bundled
`llama-mtmd-cli` and the Baidu Unlimited-SVG model.

## What the component looks like from a host

```4d
var $tool : cs.UnlimitedSVG.SVG
var $result : Object

$tool:=cs.UnlimitedSVG.SVG.new(modelFile; mmprojFile)  // both .gguf 4D.File
$result:=$tool.convert(imageFile)                      // returns quickly after generation
If ($result.ok)
	// $result.value.svg is the complete "<svg …>…</svg>" document
	textArea.setText($result.value.svg)
Else
 ALERT($result.error.code+": "+$result.error.message)
End if
```

The constructor never launches a process; each `convert()` runs one
`llama-mtmd-cli` process synchronously and reports
`{ok, value:{svg, image}, error:{code, message, details}}`. Options
(`timeout`, `maxTokens`, `contextSize`, `temperature`, `ngl`, `prompt`) can be
passed as a third constructor argument; see
[SVG.md](../../component/Unlimited-SVG/Documentation/Classes/SVG.md).

## Install

1. Download `Unlimited-SVG.zip` from the component's GitHub releases, unzip it
   and drop `Unlimited-SVG.4dbase` into this project's `Components/` folder (or
   install it through 4D's Dependency manager). The CLI binary ships inside
   `Unlimited-SVG.4dbase/Contents/Resources/bin/` — nothing else to install.
2. Download the model files and place them next to this README (or anywhere;
   pass the paths in the request):
   - `Unlimited-SVG-Q8_0.gguf`
   - `mmproj-Unlimited-SVG-F16.gguf`
   Both come from [baidu/Unlimited-SVG GGUF conversions](https://huggingface.co/markldn/Unlimited-SVG-GGUF)
   (about 3.1 GB + 0.8 GB). They are not distributed with the component.

## Run headlessly (this exact example)

The included `Convert` method reads a JSON request and writes a JSON status,
then quits — the same pattern the repository's host tests use:

```sh
# from this folder, with the component already in Components/:
tool4d Project/ConvertImage.4DProject --skip-onstartup \
    --startup-method=Convert --dataless \
    --user-param="$PWD/request.json"
```

`request.json` has this shape (all paths must be absolute native paths —
POSIX on macOS, `C:\…` on Windows):

```json
{
	"status": "/absolute/path/status.json",
	"output": "/absolute/path/out.svg",
	"model":  "/absolute/path/Unlimited-SVG-Q8_0.gguf",
	"mmproj": "/absolute/path/mmproj-Unlimited-SVG-F16.gguf",
	"image":  "/absolute/path/photo.png",
	"options": {"temperature": 0.6}
}
```

When it finishes, `status.json` contains
`{"ok":true,"value":{"svg":"…","output":"…","bytes":N},"finished":true}` and
`out.svg` holds the generated SVG. On failure it contains
`{"ok":false,"error":{"code":"…","message":"…"},"finished":true}`.

## Notes for 4D developers

- Conversion is CPU/GPU intensive: expect roughly ten seconds for a small
  screenshot on Apple Silicon (Metal), minutes on CPU. The default timeout is
  1800 s per conversion.
- The default sampling temperature is 0.6. Greedy decoding (`temperature: 0`)
  can degenerate into repetitive path loops that never emit `</svg>`.
- A typical result is a few thousand path elements; the generated markup is
  standalone XML (verify with `xmllint --noout out.svg`).
- The component requires an Apple Silicon or Intel Mac, or Windows x64;
  Windows ARM64 hosts are unsupported. macOS binaries are universal
  (x86_64 + arm64).
- `image/svg+xml` output is plain UTF-8 text; import it into 4D with
  `File.getText()`, or use the 4D `SVG` area commands afterwards.
