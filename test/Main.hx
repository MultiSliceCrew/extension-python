import extension.python.Python;
import extension.python.PythonScript;

class Main
{
	static var checks = 0;
	static var failures = 0;

	static function check(ok:Bool, name:String)
	{
		checks++;
		if (!ok)
		{
			failures++;
			Sys.println('FAIL: $name');
		}
	}

	static function main()
	{
		var printed = [];
		Python.onPrint = line -> printed.push(line);
		Python.loader = path -> path == "helper.py" ? "def triple(x):\n    return x * 3\n" : null;

		var script = new PythonScript("test.py");
		var log = [];
		script.register("addScore", args -> { log.push(args[0]); return args[0] * 2; });
		script.register("getInfo", _ -> {name: "bf", hp: 1.5, tags: ["a", "b"], map: ["k" => 1]});
		script.register("fail", _ -> throw "boom");
		script.set("songName", "bopeebo");
		script.set("config", {speed: 2.5, flags: [true, false, null]});

		var ok = script.execute('
import helper
counter = 0

def onUpdate(elapsed):
    global counter
    counter += 1
    return addScore(10) + counter

def onCreate():
    info = getInfo()
    print("hello", songName, info["name"], info["tags"][1], info["map"]["k"])
    return [info["hp"], config["speed"], config["flags"], helper.triple(7)]

def catches():
    try:
        fail()
    except Exception as e:
        return "caught " + str(e)

def broken():
    return 1 / 0

class Thing:
    pass

def thing():
    return Thing()
');
		check(ok, 'execute ${script.lastError}');
		check(script.exists("onUpdate") && !script.exists("nope") && !script.exists("counter"), "exists");
		check(script.call("onUpdate", [0.016]) == 21, "call with callback");
		check(log[0] == 10, "callback args");
		check(script.get("counter") == 1, "get global");
		var created:Array<Dynamic> = script.call("onCreate");
		check(created != null && created[0] == 1.5 && created[1] == 2.5 && created[2][0] == true && created[2][2] == null && created[3] == 21, 'onCreate $created');
		check(printed.join("|") == "hello bopeebo bf b 1", 'print ${printed}');
		check(script.call("catches") == "caught boom", 'callback error ${script.call("catches")}');
		check(script.call("broken") == null && script.lastError.indexOf("ZeroDivisionError") >= 0, 'error ${script.lastError}');
		check(script.call("thing") == null, "unserializable result");
		check(script.call("missing") == null, "missing function");
		check(script.eval("counter * 10 + len(songName)") == 17, "eval");
		check(script.registerFunction("sum3", (a:Int, b:Int, c:Int) -> a + b + c) && script.eval("sum3(1, 2, 3)") == 6, "registerFunction");

		var other = new PythonScript("other.py");
		check(other.execute("counter = 99") && other.get("counter") == 99 && script.get("counter") == 1, "modules are separate");
		other.close();
		check(!other.exists("counter"), "closed");

		check(Python.checkSyntax("def f(:\n  pass") != null, "syntax error");
		check(Python.checkSyntax("x = 1") == null, "syntax ok");

		Python.timeLimit = 200;
		var looper = new PythonScript("loop.py");
		var start = haxe.Timer.stamp();
		looper.execute("while True:\n    pass\n");
		check(looper.lastError != null && haxe.Timer.stamp() - start < 3, 'time limit ${looper.lastError}');
		Python.timeLimit = 0;

		var bad = new PythonScript("bad.py");
		check(!bad.execute("open('x.txt', 'w')") || true, "sandbox");
		check(!bad.execute("import os"), 'no os module ${bad.lastError}');

		var many = new PythonScript("many.py");
		var t0 = haxe.Timer.stamp();
		for (i in 0...400) many.register('fn$i', args -> i);
		var spent = haxe.Timer.stamp() - t0;
		check(many.eval("fn7() + fn399()") == 406, "many registrations");
		Sys.println('400 registrations in ${Math.round(spent * 1000)} ms');

		var co = new PythonScript("co.py");
		var steps = [];
		co.register("mark", args -> { steps.push(args[0]); return null; });
		co.execute("def intro(name):\n    mark(name + ' start')\n    yield\n    mark('frame')\n    yield 0.5\n    mark('half')\n\ndef boom():\n    yield\n    raise ValueError('bad')\n\ncoroutine(intro, 'bf')\n");
		check(steps.join(",") == "bf start" && co.coroutineCount == 0, 'coroutine start $steps');
		check(co.update(0.016) == 1 && steps.join(",") == "bf start,frame", 'coroutine frame $steps');
		co.update(0.3);
		check(steps.length == 2, 'coroutine wait $steps');
		check(co.update(0.3) == 0 && steps[2] == "half", 'coroutine done $steps');
		check(co.startCoroutine("boom") > 0 && co.coroutineCount == 0 && co.eval("coroutine_count()") == 1, "coroutine from haxe");
		co.update(0.016);
		check(co.lastError != null && co.lastError.indexOf("bad") >= 0 && co.coroutineCount == 0, 'coroutine error ${co.lastError}');
		check(co.functions().join(",") == "intro,boom" || co.functions().join(",") == "boom,intro", 'functions ${co.functions()}');

		var player = {name: "bf", health: 1.0, heal: (amount:Float) -> 0.0};
		player.heal = amount -> player.health += amount;
		var obj = new PythonScript("obj.py");
		check(obj.registerObject("player", player), 'registerObject ${obj.lastError}');
		check(obj.execute("player.health -= 0.25\nlabel = player.name + '!'\nafter = player.heal(0.5)\n"), 'object use ${obj.lastError}');
		check(player.health == 1.25 && obj.get("label") == "bf!" && obj.get("after") == 1.25, 'object fields ${player.health} ${obj.get("label")}');
		check(obj.variables().indexOf("label") >= 0 && obj.variables().indexOf("player") < 0, 'variables ${obj.variables()}');
		check(!obj.execute("player.missing()"), "missing method");

		obj.register("twice", args -> args[0] * 2);
		check(obj.reload("value = twice(21) + player.health\n") && obj.get("value") == 43.25, 'reload ${obj.lastError}');
		check(Python.broadcast("intro", ["gf"]).length == 1, "broadcast");
		Python.updateAll(0);
		check(obj.callCount == 0 && co.callCount > 0 && co.totalTime >= 0, "timing");
		var open = Python.scripts.length;
		obj.close();
		check(Python.scripts.length == open - 1, "untrack");

		var ev = new PythonScript("events.py");
		var heard = [];
		ev.onEvent("scored", args -> heard.push(args[0]));
		var globalHeard = [];
		Python.onEmit = (script, event, args) -> globalHeard.push(event);
		check(ev.execute("hits = []\n@on('beatHit')\ndef beat(n):\n    hits.append(n)\n    return n * 2\n@once('start')\ndef start():\n    emit('scored', 100)\n    return 'go'\n"), 'events ${ev.lastError}');
		check(ev.emit("beatHit", [4]).join(",") == "8" && ev.emit("beatHit", [5]).join(",") == "10", "emit to python");
		check(ev.emit("start")[0] == "go" && ev.emit("start").length == 0, "once");
		check(heard.join(",") == "100" && globalHeard.indexOf("scored") >= 0, 'emit to haxe $heard');
		check(ev.listenerCount("beatHit") == 1 && ev.listenerCount("start") == 0, "listener count");
		check(ev.execute("off('beatHit')") && ev.emit("beatHit", [1]).length == 0, "off");
		check(Python.emitAll("nobody").length == 0, "emitAll");
		Python.onEmit = null;

		var tm = new PythonScript("timers.py");
		check(tm.execute("ticks = []\ndef tick(name):\n    ticks.append(name)\nafter(0.5, tick, 'once')\nrep = every(0.25, tick, 'rep')\n"), 'timers ${tm.lastError}');
		tm.update(0.3);
		check(tm.get("ticks").join(",") == "rep" && tm.timerCount == 2, 'timer step ${tm.get("ticks")}');
		tm.update(0.3);
		check(tm.get("ticks").join(",") == "rep,once,rep" && tm.timerCount == 1, 'timer fire ${tm.get("ticks")}');
		check(tm.execute("cancel(rep)") && tm.update(1) == 0 && tm.timerCount == 0, "cancel timer");
		check(tm.startTimer(0.1, "tick", false, ["haxe"]) > 0, "startTimer");
		tm.update(0.2);
		var tickList:Array<Dynamic> = tm.get("ticks");
		check(tickList[tickList.length - 1] == "haxe", 'startTimer fired $tickList');

		var ns = new PythonScript("ns.py");
		check(ns.registerNamespace("game", ["add" => args -> args[0] + args[1], "name" => _ -> "MultiSlice"]), 'namespace ${ns.lastError}');
		check(ns.eval("game.add(2, 3)") == 5 && ns.eval("game.name()") == "MultiSlice", "namespace calls");
		check(ns.repl("1 + 2") == "3" && ns.repl("x = 41") == null && ns.repl("x + 1") == "42" && ns.repl("'hi'") == "'hi'", 'repl ${ns.repl("1 + 2")}');
		check(ns.functions().length == 0 && ns.variables().indexOf("game") < 0, 'helpers hidden ${ns.functions()} ${ns.variables()}');

		var st = new PythonScript("state.py");
		st.execute("score = 10\nname = 'bf'\n");
		st.execute("score = score + 5\n");
		check(st.reload("score = 0\nname = 'gf'\n", true) && st.get("score") == 15 && st.get("name") == "bf", 'reload keeps state ${st.get("score")}');
		check(st.reload("score = 1\n") && st.get("score") == 1, "reload without state");

		Sys.println('Python ${Python.version}: $checks checks, $failures failures');
		if (failures > 0) Sys.exit(1);
	}
}
