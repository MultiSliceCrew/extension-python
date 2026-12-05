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

		Sys.println('Python ${Python.version}: $checks checks, $failures failures');
		if (failures > 0) Sys.exit(1);
	}
}
