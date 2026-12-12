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
