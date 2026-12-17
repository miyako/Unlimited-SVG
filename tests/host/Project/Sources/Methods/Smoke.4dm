//%attributes = {"invisible":true}
var $ignored : Integer
var $parameter; $target : Text
var $text; $banner : Text
var $request; $result; $report : Object
var $tool : cs.UnlimitedSVG.SVG
var $requestFile; $statusFile; $modelFile; $mmprojFile; $renamedExecutable; $logFile : 4D.File
var $logFolder : 4D.Folder
var $value : Object
var $cases : Collection
var $invalid : Variant
var HOST_StatusFile : 4D.File
var HOST_Phase : Text
var HOST_PreviousHandler : Text
$ignored:=Get database parameter(User param value; $parameter)
If (Is Windows)
	$requestFile:=File($parameter; fk platform path)
Else
	$requestFile:=File($parameter; fk posix path)
End if
$request:=JSON Parse($requestFile.getText())
If (Is Windows)
	$statusFile:=File($request.status; fk platform path)
Else
	$statusFile:=File($request.status; fk posix path)
End if
$statusFile.setText("{\"success\":false,\"phase\":\"starting\"}")
HOST_StatusFile:=$statusFile
HOST_Phase:="constructor"
HOST_PreviousHandler:=Method called on error(ek local)
ON ERR CALL("Host_error"; ek local)
$target:="macOS-universal"
If (Is Windows)
	$target:="Windows-x64"
End if
// The host test is model-independent: the constructor only requires two
// existing .gguf files, so staged stand-ins carry the file-level contract.
$modelFile:=$requestFile.parent.folder("models 日本語").file("Unlimited-SVG-Q8_0.gguf")
$modelFile.parent.create()
$modelFile.setText("stand-in language model")
$mmprojFile:=$modelFile.parent.file("mmproj-Unlimited-SVG-F16.gguf")
$mmprojFile.setText("stand-in vision projector")
$tool:=cs.UnlimitedSVG.SVG.new($modelFile; $mmprojFile)
$report:=New object("success"; True; "finished"; False; "cases"; New collection)
$cases:=New collection
$report.compiled:=$tool._cli.compiled
HOST_Phase:="renamed executable"
If (Is Windows)
	$renamedExecutable:=File($request.executable; fk platform path)
Else
	$renamedExecutable:=File($request.executable; fk posix path)
End if
$report.renamedExecutable:=cs.UnlimitedSVG._Process.new().execute($renamedExecutable; New collection("--help"))
If (Not($report.renamedExecutable.ok))
	$report.success:=False
End if
HOST_Phase:="feature cases"
If ($request.expectCompiled#$report.compiled)
	$report.success:=False
End if
// Feature case 1-3: real 4D SVG extraction over real host Text values.
// Each probe feeds a constructed stdout payload through the component's
// extractor and records the round trip; the mirrored stdout field is the
// exact text that was probed, not a claim about a CLI run.
$text:="<svg xmlns=\"http://www.w3.org/2000/svg\"><circle r=\"1\"/></svg>"
$value:=$tool._extractSvg($text)
$cases.push(New object("ok"; $value#Null; "stdout"; $text; "stderr"; ""; "exitCode"; 0; "value"; $value))
$text:="<svg>line\nbreak</svg> \"quoted\" \\back"
$value:=$tool._extractSvg($text)
$cases.push(New object("ok"; $value#Null; "stdout"; $text; "stderr"; ""; "exitCode"; 0; "value"; $value))
$text:="0.01.566.430 W log noise\n<svg>日本語</svg>\ntrailing log"
$value:=$tool._extractSvg($text)
$cases.push(New object("ok"; $value#Null; "stdout"; $text; "stderr"; ""; "exitCode"; 0; "value"; $value))
// Feature case 4-6: real 4D version banner parsing. stderr carries the
// probed banner; stdout mirrors it as the probe record.
$banner:="version: 1.2.0-dev (build 1, commit 7b923e6)\nbuilt with Test 1.0\n"
$value:=$tool._parseVersion($banner)
$cases.push(New object("ok"; $value#Null; "stdout"; $banner; "stderr"; $banner; "exitCode"; 0; "value"; $value))
$banner:="version: 9.9.9 (build 2, commit abc123)\nbuilt with Test 2.0\n"
$value:=$tool._parseVersion($banner)
$cases.push(New object("ok"; $value#Null; "stdout"; $banner; "stderr"; $banner; "exitCode"; 0; "value"; $value))
$banner:="version: 1.2.0\n"
$value:=$tool._parseVersion($banner)
$cases.push(New object("ok"; $value#Null; "stdout"; $banner; "stderr"; $banner; "exitCode"; 0; "value"; $value))
For each ($result; $cases)
	$report.cases.push($result)
	If (Not($result.ok))
		$report.success:=False
	End if
End for each
// Negative probes: incomplete SVG and unrecognized banner.
$value:=$tool._extractSvg("truncated <svg xmlns=\"x\"")
If ($value=Null)
	$report.truncated:=New object("ok"; False; "error"; New object("code"; "no_svg"))
Else
	$report.truncated:=New object("ok"; True)
	$report.success:=False
End if
$value:=$tool._extractSvg("plain text without any svg element")
If ($value=Null)
	$report.noSvg:=New object("ok"; False; "error"; New object("code"; "no_svg"))
Else
	$report.noSvg:=New object("ok"; True)
	$report.success:=False
End if
$value:=$tool._parseVersion("not a version banner\n")
If ($value=Null)
	$report.badBanner:=New object("ok"; False; "error"; New object("code"; "invalid_protocol"))
Else
	$report.badBanner:=New object("ok"; True)
	$report.success:=False
End if
HOST_Phase:="invalid constructor"
// Missing model file: constructor defers the error to the first call.
$result:=cs.UnlimitedSVG.SVG.new($mmprojFile.parent.file("missing model.gguf"); $mmprojFile).version()
$report.missingModel:=New object("ok"; $result.ok; "error"; $result.error)
If ($result.ok | ($result.error.code#"invalid_argument"))
	$report.success:=False
End if
// Wrong extension.
$result:=cs.UnlimitedSVG.SVG.new($requestFile; $mmprojFile).version()
$report.wrongExtension:=New object("ok"; $result.ok; "error"; $result.error)
If ($result.ok | ($result.error.code#"invalid_argument"))
	$report.success:=False
End if
// Invalid option value.
$result:=cs.UnlimitedSVG.SVG.new($modelFile; $mmprojFile; New object("timeout"; "fast")).version()
$report.badOption:=New object("ok"; $result.ok; "error"; $result.error)
If ($result.ok | ($result.error.code#"invalid_argument"))
	$report.success:=False
End if
// Non-object options.
$result:=cs.UnlimitedSVG.SVG.new($modelFile; $mmprojFile; "nope").version()
$report.badOptionsType:=New object("ok"; $result.ok; "error"; $result.error)
If ($result.ok | ($result.error.code#"invalid_argument"))
	$report.success:=False
End if
HOST_Phase:="real version probe"
$result:=$tool.version()
$report.version:=$result
If (Not($result.ok))
	$report.success:=False
End if
HOST_Phase:="missing executable"
$result:=cs.UnlimitedSVG._CLI.new("missing-cli"; $target).execute(New collection("--help"))
$report.missing:=$result
If ($result.error.code#"missing_executable")
	$report.success:=False
End if
$result:=cs.UnlimitedSVG._CLI.new("llama-mtmd-cli"; "unsupported-target").execute(New collection("--help"))
$report.unsupported:=$result
If ($result.error.code#"unsupported_architecture")
	$report.success:=False
End if
HOST_Phase:="launch failure"
$result:=cs.UnlimitedSVG._Process.new().execute($requestFile; New collection)
$report.launch:=$result
If ($result.error.code#"launch_failed")
	$report.success:=False
End if
HOST_Phase:="File argument"
// --log-file writes to the expanded File path: real quoting round trip.
$logFolder:=$requestFile.parent.folder("log folder 日本語")
$logFolder.create()
$logFile:=$logFolder.file("llama log.txt")
$logFile.delete()
$result:=cs.UnlimitedSVG._CLI.new("llama-mtmd-cli"; $target).execute(New collection("--log-file"; $logFile; "--help"))
$report.fileArgument:=$result
If (Not($result.ok))
	$report.success:=False
Else
	If (Not($logFile.exists))
		$report.success:=False
	End if
End if
$report.rejectedArguments:=New collection
HOST_Phase:="scalar arguments"
For each ($invalid; New collection(123; 1.25; True; False; Null; Current date; Current time; New collection; New object))
	$result:=cs.UnlimitedSVG._Process.new().execute($requestFile; New collection($invalid))
	$report.rejectedArguments.push(New object("type"; Value type($invalid); "result"; $result))
	If ($result.ok | ($result.error.code#"invalid_argument"))
		$report.success:=False
	End if
End for each
$report.rejectedNul:=New collection
HOST_Phase:="NUL arguments"
For each ($invalid; New collection(Char(0)+"prefix"; "middle"+Char(0)+"suffix"; "trailing"+Char(0)))
	$result:=cs.UnlimitedSVG._Process.new().execute($requestFile; New collection($invalid))
	$report.rejectedNul.push($result)
	If ($result.ok | ($result.error.code#"invalid_argument"))
		$report.success:=False
	End if
End for each
$report.missingFile:=cs.UnlimitedSVG._Process.new().execute(Null; New collection)
$report.missingArguments:=cs.UnlimitedSVG._Process.new().execute($requestFile; Null)
If ($report.missingFile.ok | ($report.missingFile.error.code#"invalid_argument"))
	$report.success:=False
End if
If ($report.missingArguments.ok | ($report.missingArguments.error.code#"invalid_argument"))
	$report.success:=False
End if
$report.finished:=True
ON ERR CALL(HOST_PreviousHandler; ek local)
$statusFile.setText(JSON Stringify($report))
HOST_StatusFile:=Null
HOST_Phase:=""
HOST_PreviousHandler:=""
QUIT 4D
