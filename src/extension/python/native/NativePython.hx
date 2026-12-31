package extension.python.native;

#if cpp
@:buildXml('<include name="${haxelib:extension-python}/project/Build.xml" />')
@:include("hxpython/HxPython.h")
extern class NativePython
{
	@:native("hxpython::init")
	static function init():Bool;

	@:native("hxpython::setHandlers")
	static function setHandlers(call:cpp.Callable<(Int, Int, cpp.RawPointer<cpp.Void>) -> Void>, load:cpp.Callable<cpp.ConstCharStar->Void>,
		print:cpp.Callable<cpp.ConstCharStar->Void>, release:cpp.Callable<(Int, Bool) -> Void>,
		object:cpp.Callable<(Int, Int, cpp.ConstCharStar, cpp.RawPointer<cpp.Void>, cpp.RawPointer<cpp.Void>) -> Void>):Void;

	@:native("hxpython::createModule")
	static function createModule(name:cpp.ConstCharStar):Int;

	@:native("hxpython::destroyModule")
	static function destroyModule(module:Int):Void;

	@:native("hxpython::exec")
	static function exec(module:Int, source:cpp.ConstCharStar, filename:cpp.ConstCharStar):Bool;

	@:native("hxpython::eval")
	static function eval(module:Int, expression:cpp.ConstCharStar):Bool;

	@:native("hxpython::has")
	static function has(module:Int, name:cpp.ConstCharStar):Bool;

	@:native("hxpython::prepareCall")
	static function prepareCall(module:Int, name:cpp.ConstCharStar):Bool;

	@:native("hxpython::prepareReference")
	static function prepareReference(reference:Int):Bool;

	@:native("hxpython::finishCall")
	static function finishCall(argc:Int):Bool;

	@:native("hxpython::setGlobal")
	static function setGlobal(module:Int, name:cpp.ConstCharStar):Bool;

	@:native("hxpython::getGlobal")
	static function getGlobal(module:Int, name:cpp.ConstCharStar):cpp.RawPointer<cpp.Void>;

	@:native("hxpython::resultValue")
	static function resultValue():cpp.RawPointer<cpp.Void>;

	@:native("hxpython::running")
	static function running():Bool;

	@:native("hxpython::pushNone")
	static function pushNone():Void;

	@:native("hxpython::pushBool")
	static function pushBool(value:Bool):Void;

	@:native("hxpython::pushInt")
	static function pushInt(value:Float):Void;

	@:native("hxpython::pushFloat")
	static function pushFloat(value:Float):Void;

	@:native("hxpython::pushFunction")
	static function pushFunction(id:Int):Void;

	@:native("hxpython::pushObject")
	static function pushObject(id:Int):Void;

	@:native("hxpython::pushList")
	static function pushList(length:Int):Void;

	@:native("hxpython::setItem")
	static function setItem(index:Int):Void;

	@:native("hxpython::pushDict")
	static function pushDict():Void;

	@:native("hxpython::setEntry")
	static function setEntry():Void;

	@:native("hxpython::pushReference")
	static function pushReference(reference:Int):Void;

	@:native("hxpython::kindOf")
	static function kindOf(value:cpp.RawPointer<cpp.Void>):Int;

	@:native("hxpython::boolOf")
	static function boolOf(value:cpp.RawPointer<cpp.Void>):Bool;

	@:native("hxpython::intOf")
	static function intOf(value:cpp.RawPointer<cpp.Void>):Float;

	@:native("hxpython::floatOf")
	static function floatOf(value:cpp.RawPointer<cpp.Void>):Float;

	@:native("hxpython::userId")
	static function userId(value:cpp.RawPointer<cpp.Void>):Int;

	@:native("hxpython::lengthOf")
	static function lengthOf(value:cpp.RawPointer<cpp.Void>):Int;

	@:native("hxpython::itemOf")
	static function itemOf(value:cpp.RawPointer<cpp.Void>, index:Int):cpp.RawPointer<cpp.Void>;

	@:native("hxpython::argumentAt")
	static function argumentAt(values:cpp.RawPointer<cpp.Void>, index:Int):cpp.RawPointer<cpp.Void>;

	@:native("hxpython::eachEntry")
	static function eachEntry(value:cpp.RawPointer<cpp.Void>, visit:cpp.Callable<(cpp.RawPointer<cpp.Void>, cpp.RawPointer<cpp.Void>) -> Void>):Void;

	@:native("hxpython::sameReference")
	static function sameReference(first:Int, second:Int):Bool;

	@:native("hxpython::keepReference")
	static function keepReference(value:cpp.RawPointer<cpp.Void>, module:Int):Int;

	@:native("hxpython::releaseReference")
	static function releaseReference(reference:Int):Void;

	@:native("hxpython::checkSyntax")
	static function checkSyntax(source:cpp.ConstCharStar, filename:cpp.ConstCharStar):cpp.ConstCharStar;

	@:native("hxpython::error")
	static function error():cpp.ConstCharStar;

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
