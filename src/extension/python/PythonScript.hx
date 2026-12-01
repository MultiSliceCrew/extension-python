package extension.python;

#if cpp
import extension.python.native.NativePython;
#end

class PythonScript
{
	public var name(default, null):String;
	public var closed(default, null):Bool = false;
	public var lastError(default, null):Null<String> = null;
	public var onError:Null<String->Void> = null;

	var module:Int = -1;
	var callbackIds:Map<String, Int> = new Map();

	public function new(name:String = "<python>")
	{
		this.name = name;
		#if cpp
		if (Python.init())
			module = NativePython.createModule(name);
		#end
		if (module < 0)
			fail(Python.supported ? "Could not create the Python module" : "Python is only available on native targets");
	}

	public static function fromString(source:String, name:String = "<python>"):PythonScript
	{
		var script = new PythonScript(name);
		script.execute(source);
		return script;
	}

	#if sys
	public static function fromFile(path:String):PythonScript
	{
		return fromString(sys.io.File.getContent(path), path);
	}
	#end

	public function execute(source:String):Bool
	{
		#if cpp
		if (!active())
			return false;
		if (NativePython.exec(module, source, name))
			return true;
		fail(NativePython.error().toString());
		#end
		return false;
	}

	public function eval(expression:String):Dynamic
	{
		#if cpp
		if (!active())
			return null;
		if (NativePython.eval(module, expression))
			return PythonJson.parse(NativePython.result().toString());
		fail(NativePython.error().toString());
		#end
		return null;
	}

	public function call(functionName:String, ?args:Array<Dynamic>):Dynamic
	{
		#if cpp
		if (!active())
			return null;
		var status = NativePython.call(module, functionName, PythonJson.stringify(args != null ? args : []));
		if (status > 0)
			return PythonJson.parse(NativePython.result().toString());
		if (status < 0)
			fail('$functionName: ' + NativePython.error().toString());
		#end
		return null;
	}

	public function exists(functionName:String):Bool
	{
		#if cpp
		return active() && NativePython.has(module, functionName);
		#else
		return false;
		#end
	}

	public function set(variable:String, value:Dynamic):Bool
	{
		#if cpp
		if (!active())
			return false;
		if (NativePython.set(module, variable, PythonJson.stringify(value)))
			return true;
		fail('$variable: ' + NativePython.error().toString());
		#end
		return false;
	}

	public function get(variable:String):Dynamic
	{
		#if cpp
		if (!active())
			return null;
		return PythonJson.parse(NativePython.get(module, variable).toString());
		#else
		return null;
		#end
	}

	public function register(functionName:String, callback:Array<Dynamic>->Dynamic):Bool
	{
		#if cpp
		if (!active() || callback == null)
			return false;

		var previous = callbackIds.get(functionName);
		if (previous != null)
			Python.removeCallback(previous);

		var id = Python.addCallback(callback);
		callbackIds.set(functionName, id);
		if (NativePython.registerFunction(module, functionName, id))
			return true;

		Python.removeCallback(id);
		callbackIds.remove(functionName);
		fail('$functionName: ' + NativePython.error().toString());
		#end
		return false;
	}

	public function registerFunction(functionName:String, callback:Dynamic):Bool
	{
		return register(functionName, args -> Reflect.callMethod(null, callback, args));
	}

	public function close():Void
	{
		if (closed)
			return;
		closed = true;
		for (id in callbackIds)
			Python.removeCallback(id);
		callbackIds.clear();
		#if cpp
		if (module >= 0)
			NativePython.destroyModule(module);
		#end
		module = -1;
	}

	inline function active():Bool
	{
		return !closed && module >= 0;
	}

	function fail(message:String):Void
	{
		lastError = message;
		if (onError != null)
			onError(message);
	}
}
