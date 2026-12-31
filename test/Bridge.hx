import extension.python.Python;
import extension.python.PythonScript;
import extension.python.PythonValue;
import haxe.io.Bytes;

class Player
{
	public var name:String = "bf";
	public var health:Float = 1;
	public var position:Array<Float> = [1, 2];
	public var friend:Player;
	public var speed(get, set):Float;

	var stored:Float = 3;

	public function new() {}

	function get_speed():Float
		return stored;

	function set_speed(value:Float):Float
		return stored = value * 2;

	public function hit(amount:Float):Float
		return health -= amount;

	public function toString():String
		return 'Player($name)';
}

class Bridge
{
	static var failures:Int = 0;
	static var checks:Int = 0;

	static function check(ok:Bool, name:String):Void
	{
		checks++;
		if (!ok)
		{
			failures++;
			Sys.println('FAIL: $name');
		}
	}

	static function values():Void
	{
		final script = new PythonScript("values.py");
		check(script.execute("def same(v):\n    return v\ndef kind(v):\n    return type(v).__name__\ndef size(v):\n    return len(v)\n"), 'values ${script.lastError}');
		final zeros = "a" + String.fromCharCode(0) + "b";
		check(script.call("size", [zeros]) == 3 && script.call("same", [zeros]) == zeros, "text with zeros");
		check(script.call("same", ["ação 日本 🎵"]) == "ação 日本 🎵", "unicode");
		check(script.call("same", [""]) == "", "empty text");
		check(script.call("same", ["x\"\\\n\t"]) == "x\"\\\n\t", "escapes");
		check(Math.isNaN(script.call("same", [Math.NaN])), "nan");
		check(script.call("same", [Math.POSITIVE_INFINITY]) == Math.POSITIVE_INFINITY, "infinity");
		check(script.call("same", [0.1]) == 0.1 && script.call("same", [1e300]) == 1e300, "floats");
		check(script.call("same", [-2147483648]) == -2147483648, "smallest int");
		check(script.call("same", [4294967296.0]) == 4294967296.0, "big number");
		check(script.call("kind", [2.0]) == "int" && script.call("kind", [2.5]) == "float" && script.call("kind", [true]) == "bool", "kinds");
		check(script.eval("2 ** 40") == 1099511627776.0, "big result");
		check(script.call("same", [haxe.Int64.make(1, 5)]) == 4294967301.0, 'int64 ${script.call("same", [haxe.Int64.make(1, 5)])}');
		final bytes:Bytes = script.call("same", [Bytes.ofHex("00ff1000")]);
		check(bytes != null && bytes.toHex() == "00ff1000" && script.call("kind", [bytes]) == "bytes", "bytes");
		check(script.call("same", [Bytes.alloc(0)]).length == 0, "empty bytes");
		final map:Dynamic = script.call("same", [["a" => 1, "b" => 2]]);
		check(map.a == 1 && map.b == 2, "map");
		check(script.execute("def sum_keys(d):\n    return sum(d.keys()) + sum(d.values())\n") && script.call("sum_keys", [[1 => 10, 2 => 20]]) == 33, 'int map ${script.lastError}');
		final nested:Dynamic = script.call("same", [{a: ([1, {b: "c"}] : Array<Dynamic>), n: null, e: ([] : Array<Dynamic>), o: {}}]);
		check(nested.a[1].b == "c" && nested.n == null && nested.e.length == 0 && Reflect.fields(nested).length == 4, "nested");
		check(script.eval("(1, 'x', (2, 3))")[2][1] == 3, "tuples");
		check(script.eval("{1: 'a', (1, 2): 'b'}") != null, "strange keys");
		final loop:Array<Dynamic> = [];
		loop.push(loop);
		check(script.call("size", [loop]) == 1, "list inside itself");
		check(script.execute("me = []\nme.append(me)\n") && script.get("me").length == 1, "python list inside itself");
		final many = [for (i in 0...20000) i];
		final back:Array<Int> = script.call("same", [many]);
		check(back.length == 20000 && back[19999] == 19999, "long list");
		var deep:Dynamic = 1;
		for (i in 0...200)
			deep = [deep];
		check(script.call("size", [deep]) == 1, "deep list");
		script.close();
	}

	static function functions():Void
	{
		final script = new PythonScript("functions.py");
		check(script.execute("total = 0\ndef make(n):\n    def add(x, y=1):\n        global total\n        total += x * y\n        return n + x\n    return add\ndef use(fn, v):\n    return fn(v)\nclass Box:\n    def __init__(self):\n        self.v = 5\n    def grow(self, n):\n        self.v += n\n        return self.v\nbox = Box()\ndef bad():\n    raise ValueError('inside')\n"), 'functions ${script.lastError}');
		final add:Dynamic = script.call("make", [10]);
		check(Reflect.isFunction(add) && add(5) == 15 && add(2, 3) == 12 && script.get("total") == 11, "python function in haxe");
		final typed:Int->Int = script.call("make", [100]);
		check(typed(1) == 101, "typed function");
		final grow:Dynamic = script.eval("box.grow");
		check(grow(3) == 8 && grow(1) == 9, "bound method");
		check(script.call("use", [(v:Int) -> v * 7, 6]) == 42, "haxe function in python");
		check(script.call("use", [add, 5]) == 15, "function going back");
		script.set("again", add);
		check(script.execute("kept = make(1)\ndef same(f):\n    return f is kept\ndef few(a, b=2):\n    return (a, b)\ndef none():\n    return 'none'\ndef many(*all):\n    return len(all)\n"), "more functions");
		check(script.call("same", [script.get("kept")]) == true && script.call("same", [add]) == false, "the same function comes back");
		check(Python.sameFunction(script.get("kept"), script.get("kept")) && !Python.sameFunction(script.get("kept"), script.get("few")), "same function");
		check(script.call("few", [1, 5, 9, 9]).join(",") == "1,5" && script.call("none", [1, 2]) == "none" && script.call("many", [1, 2, 3]) == 3, "extra values are left out");
		check(script.get("none")(1, 2, 3) == "none" && script.eval("box.grow")(0, 5) == 9, "extra values of a callback are left out");
		check(script.call("few") == null && script.lastError != null, "missing values are an error");
		check(script.call("use", [v -> throw "stop", 1]) == null && script.lastError.indexOf("stop") >= 0, 'throwing function ${script.lastError}');
		var heard:String = null;
		Python.onFunctionError = text -> heard = text;
		final bad:Dynamic = script.get("bad");
		check(bad() == null && heard != null && heard.indexOf("inside") >= 0, 'error of a callback $heard');
		Python.onFunctionError = null;
		var own:String = null;
		script.onError = text -> own = text;
		bad();
		check(own != null && own.indexOf("inside") >= 0, "the script hears the errors of its functions");
		var given:Dynamic = null;
		script.register("give", args -> given = args[0]);
		script.execute("give(bad)");
		own = null;
		given();
		check(own != null, "also of the functions it gave");
		script.onError = null;
		script.set("later", (a:Int, b:Int) -> a - b);
		check(script.eval("later(9, 4)") == 5, "set function");
		check(script.eval("[f(3) for f in [later2, later2]]") == null && script.lastError != null, "unknown name");
		check(script.eval("sorted([3, 1, 2], key=neg)") == null, "missing key");
		script.set("neg", (v:Int) -> -v);
		check(script.eval("sorted([3, 1, 2], key=neg)").join(",") == "3,2,1", 'function as key ${script.lastError}');

		final before = Python.heldFunctions;
		for (i in 0...3000)
			script.call("use", [v -> v, i]);
		Python.collect();
		check(Python.heldFunctions - before < 20, 'freed functions ${Python.heldFunctions - before}');

		script.close();
		check(add(1) == null, "function after dispose");
		final other = new PythonScript("other.py");
		other.execute("n = 'other'\ntotal = 'text'\n");
		check(add(1) == null, "function of a closed script stays closed");
		check(other.get("total") == "text", "other script is untouched");
		other.close();
	}

	static function limits():Void
	{
		Python.timeLimit = 150;
		final script = new PythonScript("limits.py");
		script.register("inner", args -> script.call("small"));
		check(script.execute("def small():\n    return 1\ndef forever():\n    inner()\n    while True:\n        pass\n"), "limits");
		final start = haxe.Timer.stamp();
		check(script.call("forever") == null && script.lastError != null, "endless loop");
		check(haxe.Timer.stamp() - start < 2, "time limit after a nested call");
		check(script.call("small") == 1, "works after the limit");
		Python.timeLimit = 0;

		final closer = new PythonScript("closer.py");
		closer.register("close", args -> { closer.close(); return null; });
		closer.execute("def go():\n    close()\n    return 1\n");
		closer.call("go");
		check(closer.call("go") == null, "dispose during a call");
		script.close();
	}

	static function objects():Void
	{
		final script = new PythonScript("objects.py");
		final player = new Player();
		player.friend = new Player();
		player.friend.name = "gf";
		check(script.registerObject("player", player), "register object");
		check(script.execute("player.health -= 0.25\nplayer.speed = 4\na = player.hit(0.5)\nb = player.speed\nc = str(player)\nd = player.friend\n"), 'object ${script.lastError}');
		check(player.health == 0.25 && script.get("a") == 0.25 && script.get("b") == 8 && script.get("c") == "Player(bf)" && script.get("d") == null, "object values");
		check(script.get("player") == player, "same object back");
		check(!script.execute("player.nothing = 1\n") && script.lastError.indexOf("AttributeError") >= 0, 'unknown field ${script.lastError}');
		check(script.eval("hasattr(player, 'nothing')") == false && script.eval("hasattr(player, 'health')") == true, "hasattr");

		Python.shareObjects = true;
		check(script.execute("player.friend.health = 9\nplayer.position[0] = 50\ne = player.friend.name\nf = [v for v in player.position]\ng = len(player.position)\nh = player.friend == player.friend\ni = player.friend is None\n"), 'deep ${script.lastError}');
		check(player.friend.health == 9 && player.position[0] == 50 && script.get("e") == "gf" && script.get("f").join(",") == "50,2" && script.get("g") == 2 && script.get("h") == true, "deep values");
		check(script.eval("player.position[-1]") == 2 && script.eval("player.position[9]") == null && script.lastError != null, "list places");
		script.set("scores", new PythonObject(["a" => 1]));
		check(script.execute("scores['b'] = scores['a'] + 1\nkeys = sorted([k for k in scores])\n") && script.get("keys").join(",") == "a,b", 'map ${script.lastError}');
		Python.objectFilter = (object, field) -> field != "health";
		check(script.eval("player.health") == null && script.lastError.indexOf("not available") >= 0, "filter");
		Python.objectFilter = null;
		for (i in 0...3000)
			script.call("str", [new Player()]);
		script.execute("def use(o):\n    return o.name\n");
		for (i in 0...3000)
			script.call("use", [new Player()]);
		script.eval("1");
		Python.collect();
		check(Python.heldObjects < 20, 'freed objects ${Python.heldObjects}');
		Python.shareObjects = false;
		script.close();
	}

	static function memory():Void
	{
		var highest = 0;
		final a = new PythonScript("a.py");
		final b = new PythonScript("b.py");
		a.execute("name = 'a'\ndef who():\n    return name\n");
		b.set("who", a.get("who"));
		check(b.eval("who()") == "a", "function of another script");
		a.close();
		final c = new PythonScript("c.py");
		c.execute("name = 'c'\n");
		check(b.eval("who()") == null, "function of a closed script in another one");
		b.close();
		c.close();
		for (i in 0...3)
			cpp.vm.Gc.run(true);
		for (i in 0...3000)
		{
			final script = new PythonScript('m$i.py');
			script.register("f", args -> args[0]);
			script.execute("data = [i for i in range(200)]\nx = f(3)\ny = __name__\n");
			highest = Std.int(Math.max(highest, Std.parseInt(script.get("y").substr(7))));
			script.close();
		}
		Python.collect();
		check(highest < 50, 'reused modules $highest');
		check(Python.heldFunctions < 20, 'held functions ${Python.heldFunctions}');
	}

	static function speed():Void
	{
		final script = new PythonScript("speed.py");
		script.register("host", args -> args[0]);
		script.execute("def tick(dt):\n    return dt\ndef note(a, b, c, d):\n    return b\ndef loop(n):\n    t = 0\n    for i in range(n):\n        t += host(i)\n    return t\n");
		final measure = (name:String, count:Int, run:Void->Void) -> {
			var start = haxe.Timer.stamp();
			for (i in 0...count)
				run();
			Sys.println('$name ${Math.round((haxe.Timer.stamp() - start) / count * 1e8) / 100} us');
		};
		measure("call tick", 100000, () -> script.call("tick", [0.016]));
		measure("call note", 100000, () -> script.call("note", [1, 'left', true, 120.5]));
		measure("update", 100000, () -> script.update(0.016));
		final list = [for (i in 0...1000) {time: i * 1.5, data: i % 4, kind: "note"}];
		measure("list of 1000 objects", 100, () -> script.call("tick", [list]));
		measure("10000 haxe calls", 20, () -> script.call("loop", [10000]));
	}

	static function main():Void
	{
		Python.init();
		if (Sys.args()[0] != "speed")
		{
			values();
			functions();
			limits();
			objects();
			memory();
		}
		speed();
		Sys.println('bridge: $checks checks, $failures failures');
		Sys.exit(failures == 0 ? 0 : 1);
	}
}
