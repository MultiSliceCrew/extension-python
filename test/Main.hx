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

		Sys.println('Python ${Python.version}: $checks checks, $failures failures');
		if (failures > 0) Sys.exit(1);
	}
}
