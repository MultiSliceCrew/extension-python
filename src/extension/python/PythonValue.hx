package extension.python;

#if cpp
import extension.python.native.NativePython;
import haxe.io.Bytes;

@:buildXml('<include name="${haxelib:extension-python}/project/Build.xml" />')
@:headerCode('#include <hxpython/HxPython.h>')
class PythonValue
{
	public static var maxDepth:Int = 32;

	static final building:Array<Dynamic> = [];
	static final depths:Array<Int> = [];

	public static function push(value:Dynamic, depth:Int = 0):Void
	{
		if (value == null || depth > maxDepth)
		{
			NativePython.pushNone();
			return;
		}

		switch (Type.typeof(value))
		{
			case TBool:
				NativePython.pushBool(value);
			case TInt:
				NativePython.pushInt(value);
			case TFloat:
				final number:Float = value;
				if (number == Math.ffloor(number) && Math.abs(number) <= 9007199254740991.0)
					NativePython.pushInt(number);
				else
					NativePython.pushFloat(number);
			case TFunction:
				final known:Null<PythonFunction> = Python.functionOf(value);
				if (known != null && known.valid && known.script == Python.active)
					NativePython.pushReference(known.reference);
				else
					NativePython.pushFunction(Python.addCallback(args -> Reflect.callMethod(null, value, args)));
			case TObject if (!Std.isOfType(value, Class) && !Std.isOfType(value, Enum)):
				NativePython.pushDict();
				for (field in Reflect.fields(value))
				{
					pushText(field);
					push(Reflect.field(value, field), depth + 1);
					NativePython.setEntry();
				}
			case TEnum(_):
				pushText(Std.string(value));
			default:
				pushInstance(value, depth);
		}
	}

	static function pushInstance(value:Dynamic, depth:Int):Void
	{
		if (Std.isOfType(value, String))
			pushText(value);
		else if (Std.isOfType(value, Array))
		{
			final list:Array<Dynamic> = value;
			NativePython.pushList(list.length);
			for (i in 0...list.length)
			{
				push(list[i], depth + 1);
				NativePython.setItem(i);
			}
		}
		else if (Std.isOfType(value, PythonFunction))
		{
			final known:PythonFunction = value;
			if (known.valid && known.script == Python.active)
				NativePython.pushReference(known.reference);
			else
				NativePython.pushFunction(Python.addCallback(args -> known.call(args)));
		}
		else if (Std.isOfType(value, PythonObject))
			NativePython.pushObject(Python.shareObject((cast value : PythonObject).object));
		else if (Std.isOfType(value, haxe.ds.StringMap) || Std.isOfType(value, haxe.ds.IntMap))
		{
			final map:haxe.Constraints.IMap<Dynamic, Dynamic> = cast value;
			NativePython.pushDict();
			for (key => item in map)
			{
				push(key, depth + 1);
				push(item, depth + 1);
				NativePython.setEntry();
			}
		}
		else if (Std.isOfType(value, Bytes))
		{
			final bytes:Bytes = value;
			untyped __cpp__('::hxpython::pushBytes({0}->length > 0 ? (const unsigned char *)&{0}->b[0] : NULL, {0}->length)', bytes);
		}
		else if (haxe.Int64.isInt64(value))
		{
			final number:haxe.Int64 = value;
			NativePython.pushInt(number.high * 4294967296.0 + (number.low < 0 ? number.low + 4294967296.0 : number.low));
		}
		else if (Std.isOfType(value, Date))
			pushText(Std.string(value));
		else if (Python.shareObjects)
			NativePython.pushObject(Python.shareObject(value));
		else
			NativePython.pushNone();
	}

	static function pushText(text:String):Void
	{
		untyped __cpp__('hx::strbuf buffer; int length = 0; const char *data = {0}.utf8_str(&buffer, false, &length); ::hxpython::pushString(data, length)', text);
	}

	static function textOf(value:cpp.RawPointer<cpp.Void>):String
	{
		var length:Int = 0;
		final text:cpp.ConstCharStar = untyped __cpp__('::hxpython::textOf({0}, &{1})', value, length);
		return untyped __cpp__('::String::create({0}, {1})', text, length);
	}

	public static function toHaxe(value:cpp.RawPointer<cpp.Void>, depth:Int = 0):Dynamic
	{
		switch (NativePython.kindOf(value))
		{
			case 1:
				return NativePython.boolOf(value);
			case 2:
				final number:Float = NativePython.intOf(value);
				return number >= -2147483648.0 && number <= 2147483647.0 ? (Std.int(number) : Dynamic) : (number : Dynamic);
			case 3:
				return NativePython.floatOf(value);
			case 4:
				return textOf(value);
			case 5, 6:
				if (depth > maxDepth)
					return null;
				final list:Array<Dynamic> = [];
				for (i in 0...NativePython.lengthOf(value))
					list.push(toHaxe(NativePython.itemOf(value, i), depth + 1));
				return list;
			case 7:
				if (depth > maxDepth)
					return null;
				final object:Dynamic = {};
				building.push(object);
				depths.push(depth + 1);
				NativePython.eachEntry(value, cpp.Callable.fromStaticFunction(PythonEntries.add));
				depths.pop();
				building.pop();
				return object;
			case 8:
				return new PythonFunction(NativePython.keepReference(value, Python.active == null ? -1 : Python.active.module)).toFunction();
			case 9:
				var length:Int = 0;
				untyped __cpp__('::hxpython::bytesOf({0}, &{1})', value, length);
				final bytes:Bytes = Bytes.alloc(length);
				if (length > 0)
					untyped __cpp__('memcpy(&{0}->b[0], ::hxpython::bytesOf({1}, NULL), {2})', bytes, value, length);
				return bytes;
			case 10:
				return Python.objectOf(NativePython.userId(value));
			case 11:
				final callback:Null<Array<Dynamic>->Dynamic> = Python.callbackOf(NativePython.userId(value));
				return callback == null ? null : Reflect.makeVarArgs(callback);
			default:
				return null;
		}
	}

	@:allow(extension.python.PythonEntries)
	static function addEntry(key:cpp.RawPointer<cpp.Void>, value:cpp.RawPointer<cpp.Void>):Void
	{
		final object:Dynamic = building[building.length - 1];
		final name:Dynamic = toHaxe(key, 0);
		final item:Dynamic = toHaxe(value, depths[depths.length - 1]);
		Reflect.setField(object, Std.string(name), item);
	}
}

@:unreflective
@:noCompletion
class PythonEntries
{
	public static function add(key:cpp.RawPointer<cpp.Void>, value:cpp.RawPointer<cpp.Void>):Void
	{
		PythonValue.addEntry(key, value);
	}
}
#end

class PythonObject
{
	public final object:Dynamic;

	public function new(object:Dynamic)
	{
		this.object = object;
	}
}
