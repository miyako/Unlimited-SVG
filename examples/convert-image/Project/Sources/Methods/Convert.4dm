//%attributes = {"invisible":true}
// Convert an image to SVG with the bundled Unlimited-SVG CLI.
//
// Run headlessly for verification:
//   tool4d Project/ConvertImage.4DProject --skip-onstartup \
//     --startup-method=Convert --dataless --user-param=/absolute/path/request.json
//
// The request JSON has Text properties model, mmproj, image, output and
// status (platform paths), plus an optional options object (timeout,
// maxTokens, contextSize, temperature, ngl) and a Text prompt. The method
// writes the finished result object to request.status as JSON, then quits.
//
// In the 4D IDE you would instead write, with the component installed:
//   var $tool : cs.UnlimitedSVG.SVG
//   var $result : Object
//   $tool:=cs.UnlimitedSVG.SVG.new(modelFile; mmprojFile)
//   $result:=$tool.convert(imageFile)
//   If ($result.ok)
//     outputArea.setText($result.value.svg)
//   End if

var $parameter : Text
var $request; $options; $result; $status; $value : Object
var $tool : cs.UnlimitedSVG.SVG
var $requestFile; $statusFile; $outputFile; $model; $mmproj; $image : 4D.File
var $error; $name : Text

$error:=""
Get database parameter(User param value; $parameter)
If ($parameter="")
	$error:="pass a request JSON path through --user-param"
End if
If ($error="")
	If (Is Windows)
		$requestFile:=File($parameter; fk platform path)
	Else
		$requestFile:=File($parameter; fk posix path)
	End if
	If (Not($requestFile.exists))
		$error:="request file does not exist: "+$parameter
	End if
End if
If ($error="")
	$request:=JSON Parse($requestFile.getText())
	// JSON-carried paths are POSIX on macOS and native on Windows.
	If (Is Windows)
		$statusFile:=File($request.status; fk platform path)
		$outputFile:=File($request.output; fk platform path)
		$model:=File($request.model; fk platform path)
		$mmproj:=File($request.mmproj; fk platform path)
		$image:=File($request.image; fk platform path)
	Else
		$statusFile:=File($request.status; fk posix path)
		$outputFile:=File($request.output; fk posix path)
		$model:=File($request.model; fk posix path)
		$mmproj:=File($request.mmproj; fk posix path)
		$image:=File($request.image; fk posix path)
	End if
End if

If ($error="")
	If (($request.options=Null) | (Value type($request.options)#Is object))
		$options:=Null
	Else
		$options:=$request.options
	End if
	$tool:=cs.UnlimitedSVG.SVG.new($model; $mmproj; $options)
	$result:=$tool.convert($image)
	If ($result.ok)
		$outputFile.setText($result.value.svg)
		$result.output:=$outputFile.platformPath
		$result.bytes:=Length($result.value.svg)
	End if
	$status:=New object("ok"; $result.ok)
	If ($result.ok)
		$status.value:=New object("svg"; $result.value.svg; "image"; $result.value.image; \
			"output"; $result.output; "bytes"; $result.bytes)
	Else
		$status.error:=New object("code"; $result.error.code; "message"; $result.error.message)
	End if
	$status.finished:=True
	$statusFile.setText(JSON Stringify($status))
End if
QUIT 4D
