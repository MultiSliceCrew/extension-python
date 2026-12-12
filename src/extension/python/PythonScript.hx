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

	public var callTime(default, null):Float = 0;
	public var totalTime(default, null):Float = 0;
	public var callCount(default, null):Int = 0;
	public var coroutineCount(default, null):Int = 0;
	public var timerCount(default, null):Int = 0;

	public static final HELPERS:Array<String> = [
		"coroutine", "stop_coroutine", "stop_coroutines", "coroutine_count", "on", "once", "off", "emit", "listeners", "after", "every", "cancel",
		"cancel_timers", "timer_count", "repr_of"
	];

	static final BOOTSTRAP:String = "__hx_co = {}
__hx_co_next = [1]
def coroutine(fn, *args):
    g = fn(*args)
    if type(g).__name__ != 'generator':
        return 0
    i = __hx_co_next[0]
    __hx_co_next[0] = i + 1
    try:
        w = next(g)
    except StopIteration:
        return i
    __hx_co[i] = [g, float(w) if type(w) in (int, float) else 0.0]
    return i
def stop_coroutine(i):
    if i in __hx_co:
        del __hx_co[i]
        return True
    return False
def stop_coroutines():
    __hx_co.clear()
def coroutine_count():
    return len(__hx_co)
__hx_ev = {}
def on(name, fn=None):
    def add(f):
        if name not in __hx_ev:
            __hx_ev[name] = []
        __hx_ev[name].append([f, False])
        return f
    if fn is not None:
        return add(fn)
    return add
def once(name, fn=None):
    def add(f):
        if name not in __hx_ev:
            __hx_ev[name] = []
        __hx_ev[name].append([f, True])
        return f
    if fn is not None:
        return add(fn)
    return add
def off(name, fn=None):
    if name not in __hx_ev:
        return False
    if fn is None:
        del __hx_ev[name]
        return True
    kept = [e for e in __hx_ev[name] if e[0] is not fn]
    removed = len(kept) != len(__hx_ev[name])
    __hx_ev[name] = kept
    return removed
def listeners(name):
    if name not in __hx_ev:
        return 0
    return len(__hx_ev[name])
def __hx_dispatch(name, args):
    out = []
    if name not in __hx_ev:
        return out
    for e in list(__hx_ev[name]):
        if e[1]:
            __hx_ev[name] = [x for x in __hx_ev[name] if x is not e]
        out.append(e[0](*args))
    return out
def emit(name, *args):
    out = __hx_dispatch(name, list(args))
    __hx_emit_haxe(name, list(args))
    return out
__hx_tm = {}
__hx_tm_next = [1]
def __hx_add_timer(seconds, interval, fn, args):
    i = __hx_tm_next[0]
    __hx_tm_next[0] = i + 1
    __hx_tm[i] = [float(seconds), float(interval), fn, args]
    return i
def after(seconds, fn, *args):
    return __hx_add_timer(seconds, -1.0, fn, list(args))
def every(seconds, fn, *args):
    return __hx_add_timer(seconds, max(float(seconds), 0.0), fn, list(args))
def cancel(i):
    if i in __hx_tm:
        del __hx_tm[i]
        return True
    return False
def cancel_timers():
    __hx_tm.clear()
def timer_count():
    return len(__hx_tm)
def repr_of(value):
    return repr(value)
def __hx_repl(code):
    try:
        value = eval(code, globals())
    except SyntaxError:
        exec(code, globals())
        return None
    if value is None:
        return None
    return repr(value)
def __hx_tick(dt):
    error = None
    for i in list(__hx_tm.keys()):
        t = __hx_tm.get(i)
        if t is None:
            continue
        t[0] = t[0] - dt
        if t[0] > 0:
            continue
        if t[1] < 0:
            __hx_tm.pop(i, None)
        else:
            t[0] = t[1] if t[1] > 0 else 0.0
        try:
            t[2](*t[3])
        except Exception as e:
            __hx_tm.pop(i, None)
            if error is None:
                error = e
    for i in list(__hx_co.keys()):
        entry = __hx_co.get(i)
        if entry is None:
            continue
        if entry[1] > 0:
            entry[1] = entry[1] - dt
            if entry[1] > 0:
                continue
        try:
            w = next(entry[0])
            entry[1] = float(w) if type(w) in (int, float) else 0.0
        except StopIteration:
            __hx_co.pop(i, None)
        except Exception as e:
            __hx_co.pop(i, None)
            if error is None:
                error = e
    if error is not None:
        raise error
    return [len(__hx_co), len(__hx_tm)]
";

	var module:Int = -1;
	var callbackIds:Map<String, Int> = new Map();
	var registered:Array<{name:String, callback:Array<Dynamic>->Dynamic}> = [];
	var objects:Map<String, Dynamic> = new Map();
	var eventListeners:Map<String, Array<Array<Dynamic>->Void>> = new Map();
	var namespaces:Map<String, Map<String, Array<Dynamic>->Dynamic>> = new Map();

	public function new(name:String = "<python>")
	{
		this.name = name;
		open();
		if (module >= 0)
			Python.track(this);
	}

	function open():Void
	{
		#if cpp
		if (Python.init())
			module = NativePython.createModule(name);
		if (module >= 0 && !NativePython.exec(module, BOOTSTRAP, "<haxe>"))
			fail(NativePython.error().toString());
		#end
		if (module >= 0)
			registerInternal("__hx_emit_haxe", args ->
			{
				dispatchHaxe(Std.string(args[0]), Std.isOfType(args[1], Array) ? args[1] : []);
				return null;
			});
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
		var start = haxe.Timer.stamp();
		var status = NativePython.call(module, functionName, PythonJson.stringify(args != null ? args : []));
		callTime = haxe.Timer.stamp() - start;
		totalTime += callTime;
		callCount++;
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
		{
			registered = registered.filter(entry -> entry.name != functionName);
			registered.push({name: functionName, callback: callback});
			return true;
		}

		Python.removeCallback(id);
		callbackIds.remove(functionName);
		fail('$functionName: ' + NativePython.error().toString());
		#end
		return false;
	}

	function registerInternal(functionName:String, callback:Array<Dynamic>->Dynamic):Bool
	{
		#if cpp
		var previous = callbackIds.get(functionName);
		if (previous != null)
			Python.removeCallback(previous);
		var id = Python.addCallback(callback);
		callbackIds.set(functionName, id);
		if (NativePython.registerFunction(module, functionName, id))
			return true;
		Python.removeCallback(id);
		callbackIds.remove(functionName);
		#end
		return false;
	}

	function dispatchHaxe(event:String, args:Array<Dynamic>):Void
	{
		var list = eventListeners.get(event);
		if (list != null)
			for (listener in list.copy())
				listener(args);
		if (Python.onEmit != null)
			Python.onEmit(this, event, args);
	}

	/**
	 * Calls the Python handlers added with `on(name)` or `once(name)`, and returns what each one returned.
	 */
	public function emit(event:String, ?args:Array<Dynamic>):Array<Dynamic>
	{
		#if cpp
		if (!active())
			return [];
		var status = NativePython.call(module, "__hx_dispatch", PythonJson.stringify([event, args ?? []]));
		if (status > 0)
		{
			var result:Dynamic = PythonJson.parse(NativePython.result().toString());
			return Std.isOfType(result, Array) ? result : [];
		}
		if (status < 0)
			fail('$event: ' + NativePython.error().toString());
		#end
		return [];
	}

	/**
	 * Listens to `emit(name, ...)` calls made from Python.
	 */
	public function onEvent(event:String, listener:Array<Dynamic>->Void):Void
	{
		if (listener == null)
			return;
		var list = eventListeners.get(event);
		if (list == null)
			eventListeners.set(event, list = []);
		list.push(listener);
	}

	public function offEvent(event:String, ?listener:Array<Dynamic>->Void):Void
	{
		if (listener == null)
		{
			eventListeners.remove(event);
			return;
		}
		var list = eventListeners.get(event);
		if (list != null)
			list.remove(listener);
	}

	/**
	 * How many Python handlers listen to an event.
	 */
	public function listenerCount(event:String):Int
	{
		var count:Dynamic = eval('listeners(${PythonJson.stringify(event)})');
		return count == null ? 0 : Std.int(count);
	}

	/**
	 * Groups Haxe functions under one name, so Python calls them as `name.function(...)`.
	 */
	public function registerNamespace(namespaceName:String, functions:Map<String, Array<Dynamic>->Dynamic>):Bool
	{
		if (!active() || functions == null)
			return false;
		var source = new StringBuf();
		source.add('class __hx_Ns_$namespaceName:\n    pass\n$namespaceName = __hx_Ns_$namespaceName()\n');
		for (fn => callback in functions)
		{
			var internal = '__hx_ns_${namespaceName}_$fn';
			if (!registerInternal(internal, callback))
				return false;
			source.add('$namespaceName.$fn = $internal\n');
		}
		namespaces.set(namespaceName, functions);
		return execute(source.toString());
	}

	/**
	 * Runs one line like an interactive prompt: an expression returns its `repr`, a statement runs and returns null.
	 */
	public function repl(code:String):Null<String>
	{
		#if cpp
		if (!active())
			return null;
		var status = NativePython.call(module, "__hx_repl", PythonJson.stringify([code]));
		if (status > 0)
		{
			var value:Dynamic = PythonJson.parse(NativePython.result().toString());
			return value == null ? null : Std.string(value);
		}
		if (status < 0)
		{
			var message = NativePython.error().toString();
			fail(message);
			return message;
		}
		#end
		return null;
	}

	/**
	 * Calls `fn` once after `seconds`, or every `seconds` when `repeat` is set. Needs `update` every frame.
	 */
	public function startTimer(seconds:Float, functionName:String, repeat:Bool = false, ?args:Array<Dynamic>):Int
	{
		if (!active() || !exists(functionName))
			return 0;
		var list = [for (arg in (args ?? [])) PythonJson.stringify(arg)].join(", ");
		var id = eval('${repeat ? "every" : "after"}($seconds, $functionName${list.length > 0 ? ", " + list : ""})');
		return id == null ? 0 : Std.int(id);
	}

	public function cancelTimers():Void
	{
		if (active())
			eval("cancel_timers()");
		timerCount = 0;
	}

	/**
	 * The variables that can be saved as JSON, to give back with `restoreState` after a reload or a restart.
	 */
	public function saveState():Dynamic
	{
		var state:Dynamic = {};
		for (name in variables())
		{
			var value:Dynamic = get(name);
			if (value != null)
				Reflect.setField(state, name, value);
		}
		return state;
	}

	public function restoreState(state:Dynamic):Void
	{
		if (state == null)
			return;
		for (name in Reflect.fields(state))
			set(name, Reflect.field(state, name));
	}

	public function registerFunction(functionName:String, callback:Dynamic):Bool
	{
		return register(functionName, args -> Reflect.callMethod(null, callback, args));
	}

	/**
	 * Runs the coroutines started with `coroutine(fn, *args)`. A coroutine is a generator:
	 * `yield` waits one frame and `yield 0.5` waits half a second.
	 */
	public function update(elapsed:Float):Int
	{
		#if cpp
		if (!active())
			return 0;
		var status = NativePython.call(module, "__hx_tick", '[$elapsed]');
		if (status > 0)
		{
			var counts:Dynamic = PythonJson.parse(NativePython.result().toString());
			if (Std.isOfType(counts, Array))
			{
				coroutineCount = Std.int(counts[0] ?? 0);
				timerCount = Std.int(counts[1] ?? 0);
			}
		}
		else if (status < 0)
		{
			var message = NativePython.error().toString();
			coroutineCount = Std.int(Std.parseFloat(Std.string(eval("coroutine_count()"))));
			timerCount = Std.int(Std.parseFloat(Std.string(eval("timer_count()"))));
			fail("update: " + message);
		}
		#end
		return coroutineCount;
	}

	public function startCoroutine(functionName:String, ?args:Array<Dynamic>):Int
	{
		if (!active() || !exists(functionName))
			return 0;
		var list = [for (arg in (args ?? [])) PythonJson.stringify(arg)].join(", ");
		var id = eval('coroutine($functionName${list.length > 0 ? ", " + list : ""})');
		return id == null ? 0 : Std.int(id);
	}

	public function stopCoroutines():Void
	{
		if (active())
			eval("stop_coroutines()");
		coroutineCount = 0;
	}

	/**
	 * The public functions the script defined, without the ones registered from Haxe or the helpers.
	 */
	public function functions():Array<String>
	{
		#if cpp
		if (!active())
			return [];
		var parsed:Dynamic = PythonJson.parse(NativePython.names(module, true).toString());
		var list:Array<String> = parsed == null ? [] : [for (name in (parsed : Array<Dynamic>)) Std.string(name)];
		return list.filter(name -> !HELPERS.contains(name) && !StringTools.startsWith(name, "__hx") && !callbackIds.exists(name) && !objects.exists(name)
			&& !namespaces.exists(name));
		#else
		return [];
		#end
	}

	public function variables():Array<String>
	{
		#if cpp
		if (!active())
			return [];
		var parsed:Dynamic = PythonJson.parse(NativePython.names(module, false).toString());
		var list:Array<String> = parsed == null ? [] : [for (name in (parsed : Array<Dynamic>)) Std.string(name)];
		return list.filter(name -> !objects.exists(name) && !namespaces.exists(name) && !StringTools.startsWith(name, "__hx"));
		#else
		return [];
		#end
	}

	/**
	 * Exposes a Haxe object to Python as `name`. Its methods can be called, and its fields are read
	 * and written live, so `game.score += 10` changes the Haxe object.
	 */
	public function registerObject(objectName:String, object:Dynamic):Bool
	{
		if (!active() || object == null)
			return false;
		var prefix = '__hx_obj_$objectName';
		var getter = register('${prefix}_get', args -> readField(object, Std.string(args[0])));
		var setter = register('${prefix}_set', args ->
		{
			writeField(object, Std.string(args[0]), args[1]);
			return null;
		});
		var caller = register('${prefix}_call', args ->
		{
			var method = Reflect.getProperty(object, Std.string(args[0]));
			if (!Reflect.isFunction(method))
				throw '${args[0]} is not a function of $objectName';
			return Reflect.callMethod(object, method, args.slice(1));
		});
		if (!getter || !setter || !caller)
			return false;
		var source = new StringBuf();
		source.add('class __hx_Obj_$objectName:
    def __getattr__(self, field):
        if field.startswith("__"):
            raise AttributeError(field)
        value = ${prefix}_get(field)
        if value == "__hx_method__":
            def method(*args):
                return ${prefix}_call(field, *args)
            return method
        return value
def __hx_prop(getter, setter, field):
    return property(lambda self: getter(field), lambda self, value: setter(field, value))
');
		for (field in fieldsOf(object))
			source.add('__hx_Obj_$objectName.$field = __hx_prop(${prefix}_get, ${prefix}_set, "$field")\n');
		source.add('$objectName = __hx_Obj_$objectName()\n');
		objects.set(objectName, object);
		return execute(source.toString());
	}

	static function fieldsOf(object:Dynamic):Array<String>
	{
		var cls = Type.getClass(object);
		var names = cls != null ? Type.getInstanceFields(cls) : Reflect.fields(object);
		var result:Array<String> = [];
		for (name in names)
		{
			if (StringTools.startsWith(name, "_") || result.contains(name))
				continue;
			var valid = true;
			for (i in 0...name.length)
			{
				var c = name.charCodeAt(i);
				if (!((c >= "a".code && c <= "z".code) || (c >= "A".code && c <= "Z".code) || (c >= "0".code && c <= "9".code) || c == "_".code))
					valid = false;
			}
			if (!valid)
				continue;
			var value:Dynamic = try Reflect.getProperty(object, name) catch (_:Dynamic) null;
			if (!Reflect.isFunction(value))
				result.push(name);
		}
		return result;
	}

	static function readField(object:Dynamic, field:String):Dynamic
	{
		var value:Dynamic = Reflect.getProperty(object, field);
		if (value == null && !Reflect.hasField(object, field) && Type.getClass(object) != null
			&& Type.getInstanceFields(Type.getClass(object)).indexOf(field) < 0)
			throw 'no field $field';
		return Reflect.isFunction(value) ? "__hx_method__" : value;
	}

	static function writeField(object:Dynamic, field:String, value:Dynamic):Void
	{
		Reflect.setProperty(object, field, value);
	}

	/**
	 * Runs new source in a fresh module, keeping the functions and objects registered from Haxe.
	 */
	public function reload(source:String, keepState:Bool = false):Bool
	{
		if (closed)
			return false;
		var state:Dynamic = keepState ? saveState() : null;
		var keptFunctions = registered.copy();
		var keptObjects = [for (key in objects.keys()) {name: key, object: objects.get(key)}];
		var keptNamespaces = [for (key in namespaces.keys()) {name: key, functions: namespaces.get(key)}];
		namespaces.clear();
		for (id in callbackIds)
			Python.removeCallback(id);
		callbackIds.clear();
		registered = [];
		objects.clear();
		#if cpp
		if (module >= 0)
			NativePython.destroyModule(module);
		#end
		module = -1;
		lastError = null;
		coroutineCount = 0;
		timerCount = 0;
		open();
		if (module < 0)
			return false;
		for (entry in keptFunctions)
			if (!StringTools.startsWith(entry.name, "__hx_"))
				register(entry.name, entry.callback);
		for (entry in keptObjects)
			registerObject(entry.name, entry.object);
		for (entry in keptNamespaces)
			registerNamespace(entry.name, entry.functions);
		var ok = execute(source);
		if (ok && state != null)
			restoreState(state);
		return ok;
	}

	public function close():Void
	{
		if (closed)
			return;
		closed = true;
		Python.untrack(this);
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
