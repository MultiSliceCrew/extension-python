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

`None`, `bool`, `int`, `float`, `str`, `bytes`, `list`, `tuple` and `dict` become `null`, `Bool`, `Int`, `Float`, `String`, `Bytes`, `Array` and anonymous objects, and Haxe maps become dicts. Functions cross both ways:

```haxe
var ease:Dynamic = script.get("ease");
sprite.x = ease(0.5) * 100;

script.set("sound", (name:String) -> FlxG.sound.play(name));
```

They free themselves when nobody uses them anymore. Errors of a Python function called this way go to the `onError` of its script, or to `Python.onFunctionError` when it has none. Class instances become `None`, unless they are shared with `registerObject`, `new PythonObject(object)` or `Python.shareObjects = true`. `Python.objectFilter` chooses which fields of shared objects scripts can use.

Every script runs in its own module, so globals never clash. The `os` module, files and native libraries are left out, so scripts from mods cannot touch the system.

Non-native targets compile, but every call reports that Python is only available on native targets.

## Coroutines

A generator started with `coroutine(fn, *args)` runs until its first `yield` right away, then one step per `script.update(elapsed)`. A bare `yield` waits one frame and `yield 0.5` waits half a second.

```python
def intro():
    show("ready")
    yield 1
    show("go")

coroutine(intro)
```

From Haxe, `script.startCoroutine("intro", args)` starts one, `script.stopCoroutines()` stops them all and `script.coroutineCount` tells how many are running. In Python, `stop_coroutine(id)`, `stop_coroutines()` and `coroutine_count()` do the same.

## Haxe objects

```haxe
script.registerObject("player", player);
```

```python
player.health -= 0.25
player.heal(0.5)
```

Fields are read and written live on the Haxe object and methods can be called. Fields added to the object after it was registered can be read but not written.

## Events

Python handlers listen with a decorator, and Haxe sends the events:

```python
@on("beatHit")
def beat(n):
    if n % 4 == 0:
        emit("flash", 0.5)

@once("songStart")
def start():
    print("go!")
```

```haxe
script.emit("beatHit", [curBeat]);
script.onEvent("flash", args -> camera.flash(args[0]));
Python.emitAll("songStart");
```

`off(name, fn)` removes a handler, `listeners(name)` counts them, and `Python.onEmit` hears every `emit` from every script.

## Timers

```python
after(2.0, print, "two seconds later")
blink = every(0.5, toggle_light)
cancel(blink)
```

Timers run in `script.update(elapsed)` like coroutines. From Haxe, `startTimer(seconds, functionName, repeat, args)` and `cancelTimers()`; `timerCount` says how many are waiting.

## Namespaces, prompt and state

- `registerNamespace("game", ["add" => fn, ...])` groups Haxe functions so Python calls `game.add(1, 2)`.
- `repl("x + 1")` runs one line like an interactive prompt and returns the `repr` of an expression, for in-game consoles.
- `saveState()` returns the script's variables that fit in JSON, `restoreState(state)` puts them back, and `reload(source, true)` keeps them across a hot reload.

## More

- `script.functions()` and `script.variables()` list what the script defined.
- `script.reload(source)` runs new code in a fresh module and keeps what was registered from Haxe.
- `script.callTime`, `script.totalTime` and `script.callCount` time the calls.
- `Python.scripts` lists the open scripts, `Python.broadcast(name, args)` calls a function on all of them, `Python.updateAll(elapsed)` runs every script's coroutines and `Python.closeAll()` closes them.

## Tests

```
haxelib dev extension-python .
cd test && haxe build.hxml && ./bin/Main
```

## License

MIT. pocketpy is MIT licensed, see `project/lib/pocketpy/LICENSE`.
