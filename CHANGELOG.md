1.3.0 (12/30/2026)
------------------

* Values cross straight between Haxe and Python instead of through JSON text: calls are 5 to 7 times faster, and text with zeros, `NaN`, infinity and numbers above 32 bits arrive whole
* Functions cross both ways: a Python function, method or class arrives as a Haxe function, and a Haxe function can be given to Python. Both free themselves
* Functions called from Haxe ignore the values they do not take, like in the other script languages
* `Python.sameFunction` tells if two functions are the same Python function
* `Bytes` and `bytes` cross both ways, and int maps keep their keys as numbers
* `registerObject` gives the script the real object. It works with properties, `str`, `==` and `hasattr`, and comes back to Haxe as the same object
* `PythonObject`, `Python.shareObjects` and `Python.objectFilter` share live objects, lists and maps, and choose which fields scripts see
* Errors of Python callbacks reach the `onError` of their script, or `Python.onFunctionError`
* Fixed the time limit that was lost after a function called another one through Haxe, which let an endless loop freeze the game
* Fixed the memory kept by every script that was closed
* Fixed `startTimer` and `startCoroutine` with arguments that do not fit in Python source

1.2.0 (12/11/2026)
------------------

* Events: `@on(name)`, `@once(name)`, `off`, `emit` and `listeners` in Python, and `emit`, `onEvent`, `offEvent`, `listenerCount`, `Python.emitAll` and `Python.onEmit` in Haxe
* Timers: `after`, `every`, `cancel`, `cancel_timers` and `timer_count`, with `startTimer`, `cancelTimers` and `timerCount` in Haxe
* `registerNamespace` groups Haxe functions under one name
* `repl` runs a line like an interactive prompt
* `saveState`, `restoreState`, and `reload(source, keepState)` for hot reloads that keep the script's variables

1.1.0 (12/04/2026)
------------------

* Coroutines with `coroutine(fn, *args)`, `yield` and `yield seconds`, run by `PythonScript.update`
* `registerObject` exposes Haxe objects with live fields and methods
* `functions`, `variables`, `reload`, call timing, and `Python.scripts`, `broadcast`, `updateAll` and `closeAll`

1.0.0 (11/30/2026)
------------------

* First release with pocketpy 2.2.1: scripts, functions both ways, globals, eval, imports through a loader, print, time limits, syntax checks and a sandbox without os or files
