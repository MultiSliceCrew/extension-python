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

	public var lastError(default, null):Null<String> = null;

	public var valid(get, never):Bool;

	@:allow(extension.python.PythonValue)
	function new(reference:Int)
	{
		this.reference = reference;
		watch(this);
	}

	static function watch(fn:PythonFunction):Void
	{
		untyped __cpp__('_hx_set_finalizer({0}, __hxpython_function_lost)', fn);
	}

	function get_valid():Bool
	{
		return reference >= 0;
	}

	public function call(?args:Array<Dynamic>):Dynamic
	{
		if (reference < 0 || !NativePython.prepareReference(reference))
			return null;
		final list:Array<Dynamic> = args ?? [];
		for (value in list)
			PythonValue.push(value);
		if (NativePython.finishCall(list.length))
		{
			lastError = null;
			return PythonValue.toHaxe(NativePython.resultValue());
		}
		lastError = NativePython.error().toString();
		if (Python.onFunctionError != null)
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
		return Reflect.makeVarArgs(args -> call(args));
	}

	public function toString():String
	{
		return 'function';
	}
}
#end
