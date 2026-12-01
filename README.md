# extension-python

Python scripting (`.py`) for Haxe games. The [pocketpy](https://github.com/pocketpy/pocketpy) interpreter (Python 3 syntax, MIT) is compiled into the hxcpp build, so it works on Windows, macOS, Linux, Android and iOS with no Python installed.

## Installation

```
haxelib git extension-python https://github.com/MultiSliceCrew/extension-python
```

```xml
<haxelib name="extension-python" />
```

## Usage

```haxe
import extension.python.Python;
import extension.python.PythonScript;

var script = new PythonScript("song.py");
script.register("setScore", args -> { score = args[0]; return null; });
script.registerFunction("add", (a:Int, b:Int) -> a + b);
script.set("songName", "bopeebo");

script.execute('
def onUpdate(elapsed):
    setScore(add(10, 5))
    return songName.upper()
');

var result = script.call("onUpdate", [0.016]);
var exists = script.exists("onCreate");
var value = script.get("songName");
var sum = script.eval("2 ** 10");

script.close();
```

| `PythonScript` | |
| --- | --- |
| `execute(source)` | Runs code in the script's own module |
| `call(name, args)` | Calls a Python function and returns its result |
| `exists(name)` | Whether a function exists |
| `get(name)` / `set(name, value)` | Read or write a global |
| `eval(expression)` | Evaluates an expression |
| `register(name, args -> result)` | Makes a Haxe function callable from Python |
| `registerFunction(name, function)` | Same, passing the arguments one by one |
| `lastError`, `onError` | The last Python error with its traceback |
| `close()` | Frees the script |

| `Python` | |
| --- | --- |
| `onPrint` | Receives every `print()` line |
| `loader` | Returns the source of modules for `import` (`"helper.py"` for `import helper`) |
| `timeLimit` | Stops code that runs longer than this many milliseconds (`0` turns it off) |
| `checkSyntax(source)` | Returns the syntax error, or `null` |
| `run(source)` | Runs a one-off snippet |
| `collect()` | Runs the garbage collector |

Values cross between Haxe and Python as JSON: `None`, `bool`, `int`, `float`, `str`, `list`, `tuple` and `dict` map to `null`, `Bool`, `Int`, `Float`, `String`, `Array` and anonymous objects. Haxe maps become dicts, and other objects and functions become `None`.

Every script runs in its own module, so globals never clash. The `os` module, files and native libraries are left out, so scripts from mods cannot touch the system.

Non-native targets compile, but every call reports that Python is only available on native targets.

## Tests

```
haxelib dev extension-python .
cd test && haxe build.hxml && ./bin/Main
```

## License

MIT. pocketpy is MIT licensed, see `project/lib/pocketpy/LICENSE`.
