property _cli : cs._CLI
property _error : Text
property _model : Text
property _mmproj : Text
property _prompt : Text
property _contextSize : Text
property _maxTokens : Text
property _temperature : Text
property _ngl : Text
property _timeout : Integer

// $model is the Unlimited-SVG language model GGUF, $mmproj the vision
// projector GGUF. $options is optional:
// {timeout: Integer seconds (default 1800), maxTokens: Integer (default 30000),
//  contextSize: Integer (default 32768), temperature: Real (default 0.6),
//  ngl: Integer (default 999), prompt: Text (default "SVG:")}
// Construction never launches a process and never throws: an invalid
// argument is remembered and reported by the first method call.
Class constructor($model : 4D.File; $mmproj : 4D.File; $options : Object)
	var $target : Text
	$target:="macOS-universal"
	If (Is Windows)
		$target:="Windows-x64"
	End if
	This._cli:=cs._CLI.new("llama-mtmd-cli"; $target)
	This._error:=This._validateModel($model; "model")
	If (This._error="")
		This._error:=This._validateModel($mmproj; "mmproj")
	End if
	If (This._error="")
		This._model:=This._nativePath($model)
		This._mmproj:=This._nativePath($mmproj)
		This._prompt:="SVG:"
		This._contextSize:="32768"
		This._maxTokens:="30000"
		This._temperature:="0.6"
		This._ngl:="999"
		This._timeout:=1800
		If ($options=Null)
			// defaults only
		Else
			If (Value type($options)=Is object)
				This._readOptions($options)
			Else
				This._fail("options must be an object")
			End if
		End if
	End if

Function convert($image : 4D.File)->$result : Object
	var $arguments : Collection
	var $message : Text
	var $value : Object
	If (This._error#"")
		return New object("ok"; False; "error"; New object("code"; "invalid_argument"; "message"; This._error))
	End if
	$message:=This._validateImage($image)
	If ($message#"")
		return New object("ok"; False; "error"; New object("code"; "invalid_argument"; "message"; $message))
	End if
	$arguments:=New collection("-m"; This._model; "--mmproj"; This._mmproj; "--image"; $image; "-p"; This._prompt; "-c"; This._contextSize; "-n"; This._maxTokens; "--temp"; This._temperature; "-ngl"; This._ngl; "--no-mmproj-offload"; "--no-warmup"; "--jinja")
	$result:=This._cli.execute($arguments; This._timeout)
	If (Not($result.ok))
		return $result
	End if
	$value:=This._extractSvg($result.stdout)
	If ($value=Null)
		$result.ok:=False
		$result.error:=New object("code"; "no_svg"; "message"; "The model did not produce a complete SVG document"; "details"; $result.stderr)
		return $result
	End if
	$value.image:=This._nativePath($image)
	$result.value:=$value

Function version()->$result : Object
	If (This._error#"")
		return New object("ok"; False; "error"; New object("code"; "invalid_argument"; "message"; This._error))
	End if
	$result:=This._cli.execute(New collection("--version"); 30)
	If (Not($result.ok))
		return $result
	End if
	$result.value:=This._parseVersion($result.stderr)
	If ($result.value=Null)
		$result.ok:=False
		$result.error:=New object("code"; "invalid_protocol"; "message"; "CLI version banner not recognized"; "details"; $result.stderr)
	End if

Function _readOptions($options : Object)
	var $value : Variant
	If ($options.timeout#Null)
		$value:=$options.timeout
		If (This._numericAtLeast($value; 1))
			This._timeout:=$value
		Else
			This._fail("options.timeout must be a positive number of seconds")
		End if
	End if
	If ($options.maxTokens#Null)
		$value:=$options.maxTokens
		If (This._numericAtLeast($value; 1))
			This._maxTokens:=JSON Stringify($value)
		Else
			This._fail("options.maxTokens must be a number greater than or equal to 1")
		End if
	End if
	If ($options.contextSize#Null)
		$value:=$options.contextSize
		If (This._numericAtLeast($value; 1))
			This._contextSize:=JSON Stringify($value)
		Else
			This._fail("options.contextSize must be a number greater than or equal to 1")
		End if
	End if
	If ($options.temperature#Null)
		$value:=$options.temperature
		If (This._numericAtLeast($value; 0))
			This._temperature:=JSON Stringify($value)
		Else
			This._fail("options.temperature must be a number greater than or equal to 0")
		End if
	End if
	If ($options.ngl#Null)
		$value:=$options.ngl
		If (This._numericAtLeast($value; 0))
			This._ngl:=JSON Stringify($value)
		Else
			This._fail("options.ngl must be a number greater than or equal to 0")
		End if
	End if
	If ($options.prompt#Null)
		$value:=$options.prompt
		If (Value type($value)=Is text)
			If ((Length($value)>0) & (Position(Char(0); $value; *)=0))
				This._prompt:=$value
			Else
				This._fail("options.prompt must be nonempty text without a NUL character")
			End if
		Else
			This._fail("options.prompt must be nonempty text without a NUL character")
		End if
	End if

Function _numericAtLeast($value : Variant; $minimum : Real)->$ok : Boolean
	If ((Value type($value)=Is real) | (Value type($value)=Is longint))
		$ok:=($value>=$minimum)
	End if

Function _fail($message : Text)
	If (This._error="")
		This._error:=$message
	End if

Function _validateModel($file : 4D.File; $field : Text)->$message : Text
	var $path : Text
	If (Value type($file)#Is object)
		return $field+" must be a 4D.File pointing to a .gguf model"
	End if
	If (Not(OB Instance of($file; 4D.File)))
		return $field+" must be a 4D.File pointing to a .gguf model"
	End if
	$path:=This._nativePath($file)
	If (Position(Char(0); $path; *)>0)
		return $field+" path must not contain a NUL character"
	End if
	If ($file.extension#".gguf")
		return $field+" must be a .gguf file, not \""+$file.extension+"\""
	End if
	If (Not($file.exists))
		return $field+" file does not exist: "+$path
	End if

Function _validateImage($file : 4D.File)->$message : Text
	var $path : Text
	If (Value type($file)#Is object)
		return "image must be a 4D.File"
	End if
	If (Not(OB Instance of($file; 4D.File)))
		return "image must be a 4D.File"
	End if
	$path:=This._nativePath($file)
	If (Position(Char(0); $path; *)>0)
		return "image path must not contain a NUL character"
	End if
	If (Not($file.exists))
		return "image file does not exist: "+$path
	End if

// llama-mtmd-cli prints its version banner on stderr, for example
//   version: 1.2.0-dev (build 1, commit 7b923e6)
// The banner comes from the pinned llama.cpp submodule, so it is
// deterministic for a given submodule revision. Returns the parsed
// {version, raw} value or Null when the banner is not recognized.
Function _parseVersion($stderr : Text)->$value : Object
	var $found; $length : Integer
	If (Match regex("version: [^\\s()]+"; $stderr; 1; $found; $length))
		return New object("version"; Substring($stderr; $found+9; $length-9); "raw"; $stderr)
	End if

// The generated SVG is extracted from CLI stdout with the same
// <svg ...>...</svg> rule the upstream baidu/Unlimited-SVG inference script
// uses: from the first "<svg" through the closing "</svg>". llama.cpp load
// and generation logs go to stderr; stdout carries the generated text.
// Returns the {svg} value or Null when no complete SVG document is present.
	Function _extractSvg($stdout : Text)->$value : Object
	var $found; $length : Integer
	If (Match regex("(?s)<svg\\b.*</svg>"; $stdout; 1; $found; $length))
		return New object("svg"; Substring($stdout; $found; $length))
	End if

// llama.cpp receives plain command-line paths. On macOS, File.platformPath
// is the classic colon-separated form, which the CLI cannot open; the POSIX
// form (File.path) is what _Process uses for every other argument. On
// Windows the native form is the correct one for both.
Function _nativePath($file : 4D.File)->$path : Text
	If (Is Windows)
		$path:=$file.platformPath
	Else
		$path:=$file.path
	End if
