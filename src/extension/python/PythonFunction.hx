package extension.python;

#if cpp
import extension.python.native.NativePython;

@:cppFileCode('
static void __hxpython_function_lost(::Dynamic object)
{
	::extension::python::PythonFunction_obj *function = (::extension::python::PythonFunction_obj *)object.mPtr;
	if (function->reference >= 0)
		::hxpython::loseReference(function->reference);
}
')
@:buildXml('<include name="${haxelib:extension-python}/project/Build.xml" />')
@:headerCode('#include <hxpython/HxPython.h>')
class PythonFunction
{
	public var reference(default, null):Int;

	public final script:Null<PythonScript>;

	public var lastError(default, null):Null<String> = null;

	public var valid(get, never):Bool;

	@:allow(extension.python.PythonValue)
	function new(reference:Int)
	{
		this.reference = reference;
		script = Python.active;
		watch(this);
	}

	static function watch(fn:PythonFunction):Void
	{
		untyped __cpp__('_hx_set_finalizer({0}, __hxpython_function_lost)', fn);
	}

	function get_valid():Bool
	{
		return reference >= 0 && (script == null || !script.closed);
	}

	public function call(?args:Array<Dynamic>):Dynamic
	{
		if (!valid || !NativePython.prepareReference(reference))
			return null;
		final list:Array<Dynamic> = args ?? [];
		final previous = Python.active;
		Python.active = script;
		for (value in list)
			PythonValue.push(value);
		final ok:Bool = NativePython.finishCall(list.length);
		final result:Dynamic = ok ? PythonValue.toHaxe(NativePython.resultValue()) : null;
		Python.active = previous;
		lastError = ok ? null : NativePython.error().toString();
		if (ok)
			return result;
		if (script != null && script.onError != null)
			script.fail(lastError);
		else if (Python.onFunctionError != null)
			Python.onFunctionError(lastError);
		return null;
	}

	public function release():Void
	{
		if (reference >= 0)
			NativePython.releaseReference(reference);
		reference = -1;
	}

	public function toFunction():Dynamic
	{
		final fn:Dynamic = Reflect.makeVarArgs(args -> call(args));
		Python.functions.set(fn, this);
		return fn;
	}

	public function sameAs(other:PythonFunction):Bool
	{
		return other != null && (other == this || valid && other.valid && NativePython.sameReference(reference, other.reference));
	}

	public function toString():String
	{
		return 'function';
	}
}
#end
