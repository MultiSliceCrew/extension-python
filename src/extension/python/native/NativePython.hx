package extension.python.native;

#if cpp
@:buildXml('<include name="${haxelib:extension-python}/project/Build.xml" />')
@:include("hxpython/HxPython.h")
extern class NativePython
{
	@:native("hxpython::init")
	static function init():Bool;

	@:native("hxpython::setHandlers")
	static function setHandlers(call:cpp.Callable<(Int, cpp.ConstCharStar) -> Void>, load:cpp.Callable<cpp.ConstCharStar->Void>,
		print:cpp.Callable<cpp.ConstCharStar->Void>):Void;

	@:native("hxpython::createModule")
	static function createModule(name:cpp.ConstCharStar):Int;

	@:native("hxpython::destroyModule")
	static function destroyModule(module:Int):Void;

	@:native("hxpython::exec")
	static function exec(module:Int, source:cpp.ConstCharStar, filename:cpp.ConstCharStar):Bool;

	@:native("hxpython::eval")
	static function eval(module:Int, expression:cpp.ConstCharStar):Bool;

	@:native("hxpython::call")
	static function call(module:Int, name:cpp.ConstCharStar, argsJson:cpp.ConstCharStar):Int;

	@:native("hxpython::has")
	static function has(module:Int, name:cpp.ConstCharStar):Bool;

	@:native("hxpython::set")
	static function set(module:Int, name:cpp.ConstCharStar, json:cpp.ConstCharStar):Bool;

	@:native("hxpython::get")
	static function get(module:Int, name:cpp.ConstCharStar):cpp.ConstCharStar;

	@:native("hxpython::registerFunction")
	static function registerFunction(module:Int, name:cpp.ConstCharStar, id:Int):Bool;

	@:native("hxpython::checkSyntax")
	static function checkSyntax(source:cpp.ConstCharStar, filename:cpp.ConstCharStar):cpp.ConstCharStar;

	@:native("hxpython::result")
	static function result():cpp.ConstCharStar;

	@:native("hxpython::error")
	static function error():cpp.ConstCharStar;

	@:native("hxpython::returnValue")
	static function returnValue(json:cpp.ConstCharStar):Void;

	@:native("hxpython::raiseError")
	static function raiseError(message:cpp.ConstCharStar):Void;

	@:native("hxpython::provideModule")
	static function provideModule(source:cpp.ConstCharStar):Void;

	@:native("hxpython::setTimeLimit")
	static function setTimeLimit(milliseconds:Int):Void;

	@:native("hxpython::collect")
	static function collect():Int;

	@:native("hxpython::version")
	static function version():cpp.ConstCharStar;

	@:native("hxpython::names")
	static function names(module:Int, callables:Bool):cpp.ConstCharStar;
}
#end
