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

	public static var shareObjects:Bool = false;

	public static var objectFilter:Null<(object:Dynamic, field:String) -> Bool> = null;

	public static var onFunctionError:Null<String->Void> = null;

	@:allow(extension.python)
	static final functions:haxe.ds.WeakMap<Dynamic, PythonFunction> = new haxe.ds.WeakMap();

	public static function functionOf(value:Dynamic):Null<PythonFunction>
	{
		if (value == null)
			return null;
		if (Std.isOfType(value, PythonFunction))
			return value;
		return Reflect.isFunction(value) ? functions.get(value) : null;
	}

	public static function sameFunction(a:Dynamic, b:Dynamic):Bool
	{
		if (a == b)
			return true;
		final first:Null<PythonFunction> = functionOf(a);
		final second:Null<PythonFunction> = functionOf(b);
		return first != null && second != null && first.sameAs(second);
	}

	public static var heldFunctions(get, never):Int;
	public static var heldObjects(get, never):Int;

	@:allow(extension.python)
	static var active:Null<PythonScript> = null;

	static var started:Bool = false;
	static final objectIds:haxe.ds.ObjectMap<Dynamic, Int> = new haxe.ds.ObjectMap();
	static final objects:Map<Int, {object:Dynamic, uses:Int}> = [];
	static var nextObject:Int = 1;
	static var objectCount:Int = 0;
	static var callbackCount:Int = 0;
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
				cpp.Callable.fromStaticFunction(PythonHandlers.print), cpp.Callable.fromStaticFunction(PythonHandlers.release),
				cpp.Callable.fromStaticFunction(PythonHandlers.object));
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

	static function get_heldFunctions():Int
	{
		return callbackCount;
	}

	static function get_heldObjects():Int
	{
		return objectCount;
	}

	@:allow(extension.python)
	static function addCallback(callback:Array<Dynamic>->Dynamic):Int
	{
		var id = nextCallback++;
		callbacks.set(id, callback);
		callbackCount++;
		return id;
	}

	@:allow(extension.python)
	static function removeCallback(id:Int):Void
	{
		if (callbacks.remove(id))
			callbackCount--;
	}

	@:allow(extension.python)
	static function callbackOf(id:Int):Null<Array<Dynamic>->Dynamic>
	{
		return callbacks.get(id);
	}

	@:allow(extension.python)
	static function shareObject(object:Dynamic):Int
	{
		var id:Null<Int> = objectIds.get(object);
		if (id == null)
		{
			id = nextObject++;
			objectIds.set(object, id);
			objects.set(id, {object: object, uses: 0});
			objectCount++;
		}
		objects.get(id).uses++;
		return id;
	}

	@:allow(extension.python)
	static function objectOf(id:Int):Dynamic
	{
		return objects.get(id)?.object;
	}

	#if cpp
	static function handleCall(id:Int, argc:Int, args:cpp.RawPointer<cpp.Void>):Void
	{
		var callback = callbacks.get(id);
		if (callback == null)
		{
			NativePython.raiseError("This Haxe function was removed");
			return;
		}

		try
		{
			final list:Array<Dynamic> = [];
			for (i in 0...argc)
				list.push(PythonValue.toHaxe(NativePython.argumentAt(args, i)));
			PythonValue.push(callback(list));
		}
		catch (e:Dynamic)
		{
			NativePython.raiseError(Std.string(e));
		}
	}

	static function handleRelease(id:Int, object:Bool):Void
	{
		if (!object)
		{
			removeCallback(id);
			return;
		}
		final entry = objects.get(id);
		if (entry == null || --entry.uses > 0)
			return;
		objects.remove(id);
		objectIds.remove(entry.object);
		objectCount--;
	}

	static function handleObject(action:Int, id:Int, name:String, key:cpp.RawPointer<cpp.Void>, value:cpp.RawPointer<cpp.Void>):Void
	{
		try
		{
			final object:Dynamic = objectOf(id);
			if (object == null)
				throw "the object is gone";
			switch (action)
			{
				case 0:
					pushShared(readField(object, name));
				case 1:
					writeField(object, name, PythonValue.toHaxe(value));
				case 2:
					pushShared(readItem(object, PythonValue.toHaxe(key)));
				case 3:
					writeItem(object, PythonValue.toHaxe(key), PythonValue.toHaxe(value));
				case 4:
					PythonValue.push(lengthOf(object));
				case 5:
					PythonValue.push(Std.string(object));
				case 6:
					final list:Array<Dynamic> = Std.isOfType(object, Array) ? object : [for (item in keysOf(object)) item];
					NativePython.pushList(list.length);
					for (i in 0...list.length)
					{
						pushShared(list[i]);
						NativePython.setItem(i);
					}
				default:
			}
		}
		catch (e:Dynamic)
		{
			NativePython.raiseError(Std.string(e));
		}
	}

	static function pushShared(value:Dynamic):Void
	{
		if (shareObjects && isShareable(value))
			NativePython.pushObject(shareObject(value));
		else
			PythonValue.push(value);
	}

	static function isShareable(value:Dynamic):Bool
	{
		if (value == null || Std.isOfType(value, String) || Std.isOfType(value, haxe.io.Bytes) || Std.isOfType(value, PythonFunction)
			|| Std.isOfType(value, PythonValue.PythonObject) || haxe.Int64.isInt64(value))
			return false;
		return switch (Type.typeof(value))
		{
			case TClass(_): true;
			case TObject: true;
			default: false;
		};
	}

	static function checkField(object:Dynamic, field:String):Void
	{
		if (objectFilter != null && !objectFilter(object, field))
			throw '$field is not available to scripts';
	}

	static function readField(object:Dynamic, field:String):Dynamic
	{
		checkField(object, field);
		final value:Dynamic = Reflect.getProperty(object, field);
		if (value == null && !hasField(object, field))
			throw 'no field $field';
		return Reflect.isFunction(value) ? Reflect.makeVarArgs(args -> Reflect.callMethod(object, value, args)) : value;
	}

	static function writeField(object:Dynamic, field:String, value:Dynamic):Void
	{
		checkField(object, field);
		final cls = Type.getClass(object);
		if (cls != null && !hasField(object, field))
			throw 'no field $field';
		Reflect.setProperty(object, field, value);
	}

	static final classFields:Map<String, Map<String, Bool>> = [];

	static function hasField(object:Dynamic, field:String):Bool
	{
		if (Reflect.hasField(object, field))
			return true;
		final cls = Type.getClass(object);
		if (cls == null)
			return false;
		final name:String = Type.getClassName(cls);
		var fields = classFields.get(name);
		if (fields == null)
			classFields.set(name, fields = [for (key in Type.getInstanceFields(cls)) key => true]);
		return fields.exists(field) || fields.exists('get_$field') || fields.exists('set_$field');
	}

	static function readItem(object:Dynamic, key:Dynamic):Dynamic
	{
		if (Std.isOfType(object, Array))
		{
			final list:Array<Dynamic> = object;
			return list[placeOf(list, key)];
		}
		if (Std.isOfType(object, haxe.Constraints.IMap))
		{
			final map:haxe.Constraints.IMap<Dynamic, Dynamic> = cast object;
			if (!map.exists(key))
				throw 'no key $key';
			return map.get(key);
		}
		return readField(object, Std.string(key));
	}

	static function writeItem(object:Dynamic, key:Dynamic, value:Dynamic):Void
	{
		if (Std.isOfType(object, Array))
		{
			final list:Array<Dynamic> = object;
			list[placeOf(list, key)] = value;
		}
		else if (Std.isOfType(object, haxe.Constraints.IMap))
			(cast object : haxe.Constraints.IMap<Dynamic, Dynamic>).set(key, value);
		else
			writeField(object, Std.string(key), value);
	}

	static function placeOf(list:Array<Dynamic>, key:Dynamic):Int
	{
		if (!Std.isOfType(key, Int))
			throw 'the index has to be a number';
		var index:Int = key;
		if (index < 0)
			index += list.length;
		if (index < 0 || index >= list.length)
			throw 'index $key is out of range';
		return index;
	}

	static function lengthOf(object:Dynamic):Int
	{
		if (Std.isOfType(object, Array))
			return (object : Array<Dynamic>).length;
		if (Std.isOfType(object, haxe.Constraints.IMap))
			return keysOf(object).length;
		final length:Dynamic = Reflect.getProperty(object, 'length');
		if (Std.isOfType(length, Int))
			return length;
		throw 'the object has no length';
	}

	static function keysOf(object:Dynamic):Array<Dynamic>
	{
		if (!Std.isOfType(object, haxe.Constraints.IMap))
			throw 'the object is not a list';
		return [for (key in (cast object : haxe.Constraints.IMap<Dynamic, Dynamic>).keys()) key];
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
	public static function call(id:Int, argc:Int, args:cpp.RawPointer<cpp.Void>):Void
	{
		@:privateAccess Python.handleCall(id, argc, args);
	}

	public static function release(id:Int, object:Bool):Void
	{
		@:privateAccess Python.handleRelease(id, object);
	}

	public static function object(action:Int, id:Int, name:cpp.ConstCharStar, key:cpp.RawPointer<cpp.Void>, value:cpp.RawPointer<cpp.Void>):Void
	{
		@:privateAccess Python.handleObject(action, id, name.toString(), key, value);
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
