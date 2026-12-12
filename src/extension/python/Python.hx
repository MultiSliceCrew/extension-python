package extension.python;

#if cpp
import extension.python.native.NativePython;
#end

class Python
{
	public static var supported(get, never):Bool;
	public static var version(get, never):String;
	public static var timeLimit(default, set):Int = 0;

	public static var onPrint:Null<String->Void> = null;
	public static var loader:Null<String->Null<String>> = null;

	public static var scripts(default, null):Array<PythonScript> = [];

	/**
	 * Called for every `emit(name, ...)` made from any Python script.
	 */
	public static var onEmit:Null<(script:PythonScript, event:String, args:Array<Dynamic>) -> Void> = null;

	static var started:Bool = false;
	static var nextCallback:Int = 1;
	static var callbacks:Map<Int, Array<Dynamic>->Dynamic> = new Map();

	public static function init():Bool
	{
		#if cpp
		if (started)
			return true;
		started = NativePython.init();
		if (started)
			NativePython.setHandlers(cpp.Callable.fromStaticFunction(PythonHandlers.call), cpp.Callable.fromStaticFunction(PythonHandlers.load),
				cpp.Callable.fromStaticFunction(PythonHandlers.print));
		return started;
		#else
		return false;
		#end
	}

	public static function run(source:String, ?filename:String):Null<String>
	{
		var script = new PythonScript(filename != null ? filename : "<python>");
		var ok = script.execute(source);
		var error = ok ? null : script.lastError;
		script.close();
		return error;
	}

	public static function checkSyntax(source:String, ?filename:String):Null<String>
	{
		#if cpp
		if (!init())
			return "Python is not available";
		var error:String = NativePython.checkSyntax(source, filename != null ? filename : "<python>").toString();
		return error.length > 0 ? error : null;
		#else
		return "Python is only available on native targets";
		#end
	}

	public static function collect():Int
	{
		#if cpp
		return started ? NativePython.collect() : 0;
		#else
		return 0;
		#end
	}

	@:allow(extension.python.PythonScript)
	static function track(script:PythonScript):Void
	{
		if (!scripts.contains(script))
			scripts.push(script);
	}

	@:allow(extension.python.PythonScript)
	static function untrack(script:PythonScript):Void
	{
		scripts.remove(script);
	}

	/**
	 * Calls `functionName` on every open script that has it, and returns the results.
	 */
	public static function broadcast(functionName:String, ?args:Array<Dynamic>):Array<Dynamic>
	{
		return [for (script in scripts.copy()) if (script.exists(functionName)) script.call(functionName, args)];
	}

	/**
	 * Sends an event to the `on(name)` handlers of every open script.
	 */
	public static function emitAll(event:String, ?args:Array<Dynamic>):Array<Dynamic>
	{
		var results:Array<Dynamic> = [];
		for (script in scripts.copy())
			for (result in script.emit(event, args))
				results.push(result);
		return results;
	}

	public static function updateAll(elapsed:Float):Void
	{
		for (script in scripts.copy())
			script.update(elapsed);
	}

	public static function closeAll():Void
	{
		for (script in scripts.copy())
			script.close();
	}

	@:allow(extension.python.PythonScript)
	static function addCallback(callback:Array<Dynamic>->Dynamic):Int
	{
		var id = nextCallback++;
		callbacks.set(id, callback);
		return id;
	}

	@:allow(extension.python.PythonScript)
	static function removeCallback(id:Int):Void
	{
		callbacks.remove(id);
	}

	#if cpp
	static function handleCall(id:Int, args:String):Void
	{
		var callback = callbacks.get(id);
		if (callback == null)
		{
			NativePython.raiseError("This Haxe function was removed");
			return;
		}

		try
		{
			var list:Dynamic = PythonJson.parse(args);
			var result:Dynamic = callback(Std.isOfType(list, Array) ? list : []);
			NativePython.returnValue(PythonJson.stringify(result));
		}
		catch (e:Dynamic)
		{
			NativePython.raiseError(Std.string(e));
		}
	}

	static function handleLoad(name:String):Void
	{
		var source:Null<String> = null;

		try
		{
			if (loader != null)
				source = loader(name);
			#if sys
			else if (sys.FileSystem.exists(name))
				source = sys.io.File.getContent(name);
			#end
		}
		catch (e:Dynamic)
		{
			source = null;
		}

		if (source != null)
			NativePython.provideModule(source);
	}

	static function handlePrint(line:String):Void
	{
		if (onPrint != null)
			onPrint(line);
		else
			Sys.println(line);
	}
	#end

	static function get_supported():Bool
	{
		#if cpp
		return true;
		#else
		return false;
		#end
	}

	static function get_version():String
	{
		#if cpp
		return NativePython.version().toString();
		#else
		return "";
		#end
	}

	static function set_timeLimit(value:Int):Int
	{
		timeLimit = value < 0 ? 0 : value;
		#if cpp
		NativePython.setTimeLimit(timeLimit);
		#end
		return timeLimit;
	}
}

#if cpp
@:unreflective
@:noCompletion
class PythonHandlers
{
	public static function call(id:Int, args:cpp.ConstCharStar):Void
	{
		@:privateAccess Python.handleCall(id, args.toString());
	}

	public static function load(path:cpp.ConstCharStar):Void
	{
		@:privateAccess Python.handleLoad(path.toString());
	}

	public static function print(text:cpp.ConstCharStar):Void
	{
		@:privateAccess Python.handlePrint(text.toString());
	}
}
#end
