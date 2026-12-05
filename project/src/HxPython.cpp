#include <hxpython/HxPython.h>
#include <pocketpy.h>

#include <cstdio>
#include <cstring>
#include <map>
#include <string>
#include <vector>

namespace hxpython
{
	namespace
	{
		bool initialized = false;
		CallFunction callHandler = nullptr;
		LoadFunction loadHandler = nullptr;
		PrintFunction printHandler = nullptr;

		std::vector<std::string> moduleNames;
		std::string lastResult;
		std::string lastError;
		std::string pendingReturn;
		std::string pendingError;
		std::string pendingModule;
		bool hasPendingError = false;
		bool hasPendingModule = false;
		std::string printBuffer;
		int timeLimit = 0;
		int nextModule = 0;

		py_GlobalRef moduleRef(int module)
		{
			if (module < 0 || module >= (int)moduleNames.size() || moduleNames[module].empty())
				return nullptr;
			return py_getmodule(moduleNames[module].c_str());
		}

		bool validName(const char *name)
		{
			if (name == nullptr || name[0] == 0)
				return false;
			for (const char *c = name; *c; c++)
			{
				char v = *c;
				bool ok = (v >= 'a' && v <= 'z') || (v >= 'A' && v <= 'Z') || v == '_' || (c != name && v >= '0' && v <= '9');
				if (!ok)
					return false;
			}
			return true;
		}

		void takeError(py_StackRef p0)
		{
			char *message = py_formatexc();
			lastError = message != nullptr ? message : "unknown error";
			if (message != nullptr)
				py_free(message);
			py_clearexc(p0);
		}

		std::string toJson(py_Ref value)
		{
			py_StackRef p0 = py_peek(0);
			if (py_json_dumps(value, 0) && py_isstr(py_retval()))
				return py_tostr(py_retval());
			py_clearexc(p0);

			if (py_istype(value, tp_tuple) || py_istype(value, tp_list))
			{
				bool tuple = py_istype(value, tp_tuple);
				int length = tuple ? py_tuple_len(value) : py_list_len(value);
				std::string json = "[";
				for (int i = 0; i < length; i++)
				{
					if (i > 0)
						json += ",";
					json += toJson(tuple ? py_tuple_getitem(value, i) : py_list_getitem(value, i));
				}
				json += "]";
				return json;
			}

			return "null";
		}

		bool loadJson(const char *json)
		{
			if (json == nullptr || json[0] == 0)
			{
				py_newnone(py_retval());
				return true;
			}
			return py_json_loads(json);
		}

		bool nativeCall(int argc, py_StackRef argv)
		{
			if (argc != 2 || !py_istype(argv, tp_int))
				return py_exception(tp_TypeError, "__hx_call(id, args) expected");

			int id = (int)py_toint(argv);
			std::string args = toJson(py_offset(argv, 1));

			pendingReturn.clear();
			pendingError.clear();
			hasPendingError = false;

			if (callHandler != nullptr)
				callHandler(id, args.c_str());

			if (hasPendingError)
			{
				hasPendingError = false;
				std::string message = pendingError;
				return py_exception(tp_RuntimeError, "%s", message.c_str());
			}

			std::string value = pendingReturn;
			return loadJson(value.c_str());
		}

		char *importFile(const char *path, int *size)
		{
			if (loadHandler == nullptr)
				return nullptr;

			hasPendingModule = false;
			pendingModule.clear();
			loadHandler(path);
			if (!hasPendingModule)
				return nullptr;

			hasPendingModule = false;
			char *data = (char *)py_malloc(pendingModule.size() + 1);
			std::memcpy(data, pendingModule.c_str(), pendingModule.size() + 1);
			if (size != nullptr)
				*size = (int)pendingModule.size();
			return data;
		}

		void printText(const char *text)
		{
			if (text == nullptr)
				return;
			printBuffer += text;
			size_t newline;
			while ((newline = printBuffer.find('\n')) != std::string::npos)
			{
				std::string line = printBuffer.substr(0, newline);
				printBuffer.erase(0, newline + 1);
				if (printHandler != nullptr)
					printHandler(line.c_str());
				else
					std::printf("%s\n", line.c_str());
			}
		}

		void flushText()
		{
			if (printBuffer.empty())
				return;
			std::string line = printBuffer;
			printBuffer.clear();
			if (printHandler != nullptr)
				printHandler(line.c_str());
		}

		int readChar()
		{
			return -1;
		}

		void beginLimit()
		{
			if (timeLimit > 0)
				py_watchdog_begin(timeLimit);
		}

		void endLimit()
		{
			if (timeLimit > 0)
				py_watchdog_end();
		}
	}

	bool init()
	{
		if (initialized)
			return true;

		py_initialize();
		py_Callbacks *callbacks = py_callbacks();
		callbacks->importfile = importFile;
		callbacks->print = printText;
		callbacks->flush = flushText;
		callbacks->getchr = readChar;

		py_GlobalRef builtins = py_getmodule("builtins");
		if (builtins != nullptr)
		{
			py_bindfunc(builtins, "__hx_call", nativeCall);
			py_StackRef p0 = py_peek(0);
			if (!py_exec("def __hx_make(__hx_id):\n    def __hx_function(*args):\n        return __hx_call(__hx_id, args)\n    return __hx_function\n", "<haxe>", EXEC_MODE, builtins))
				takeError(p0);
		}

		initialized = true;
		return true;
	}

	void setHandlers(CallFunction call, LoadFunction load, PrintFunction print)
	{
		callHandler = call;
		loadHandler = load;
		printHandler = print;
	}

	int createModule(const char *name)
	{
		if (!init())
			return -1;

		char unique[96];
		std::snprintf(unique, sizeof(unique), "__hxmod%d", nextModule++);
		py_GlobalRef module = py_newmodule(unique);
		if (module == nullptr)
			return -1;

		if (name != nullptr)
		{
			py_newstr(py_retval(), name);
			py_setdict(module, py_name("__file__"), py_retval());
		}

		moduleNames.push_back(unique);
		return (int)moduleNames.size() - 1;
	}

	void destroyModule(int module)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref != nullptr)
			py_cleardict(ref);
		if (module >= 0 && module < (int)moduleNames.size())
			moduleNames[module].clear();
	}

	bool exec(int module, const char *source, const char *filename)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr)
		{
			lastError = "module closed";
			return false;
		}

		py_StackRef p0 = py_peek(0);
		beginLimit();
		bool ok = py_exec(source, filename != nullptr ? filename : "<python>", EXEC_MODE, ref);
		endLimit();
		if (!ok)
		{
			takeError(p0);
			return false;
		}
		return true;
	}

	bool eval(int module, const char *expression)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr)
		{
			lastError = "module closed";
			return false;
		}

		py_StackRef p0 = py_peek(0);
		beginLimit();
		bool ok = py_eval(expression, ref);
		endLimit();
		if (!ok)
		{
			takeError(p0);
			return false;
		}
		lastResult = toJson(py_retval());
		return true;
	}

	int call(int module, const char *name, const char *argsJson)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr || name == nullptr)
			return 0;

		py_ItemRef function = py_getdict(ref, py_name(name));
		if (function == nullptr || !py_callable(function))
			return 0;

		py_StackRef p0 = py_peek(0);
		py_StackRef callee = py_pushtmp();
		py_assign(callee, function);
		py_StackRef list = py_pushtmp();

		if (!loadJson(argsJson != nullptr && argsJson[0] != 0 ? argsJson : "[]") || !py_istype(py_retval(), tp_list))
		{
			takeError(p0);
			return -1;
		}
		py_assign(list, py_retval());

		int argc = py_list_len(list);
		beginLimit();
		bool ok = py_call(callee, argc, argc > 0 ? py_list_data(list) : nullptr);
		endLimit();
		if (!ok)
		{
			takeError(p0);
			return -1;
		}

		lastResult = toJson(py_retval());
		py_clearexc(p0);
		return 1;
	}

	bool has(int module, const char *name)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr || name == nullptr)
			return false;
		py_ItemRef value = py_getdict(ref, py_name(name));
		return value != nullptr && py_callable(value);
	}

	bool set(int module, const char *name, const char *json)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr || !validName(name))
			return false;

		py_StackRef p0 = py_peek(0);
		if (!loadJson(json))
		{
			takeError(p0);
			return false;
		}
		py_setdict(ref, py_name(name), py_retval());
		return true;
	}

	const char *get(int module, const char *name)
	{
		lastResult = "null";
		py_GlobalRef ref = moduleRef(module);
		if (ref != nullptr && name != nullptr)
		{
			py_ItemRef value = py_getdict(ref, py_name(name));
			if (value != nullptr)
				lastResult = toJson(value);
		}
		return lastResult.c_str();
	}

	bool registerFunction(int module, const char *name, int id)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr || !validName(name))
			return false;

		py_StackRef p0 = py_peek(0);
		py_ItemRef factory = py_getbuiltin(py_name("__hx_make"));
		if (factory == nullptr)
		{
			lastError = "Python bridge is not ready";
			return false;
		}

		py_StackRef callee = py_pushtmp();
		py_assign(callee, factory);
		py_StackRef argument = py_pushtmp();
		py_newint(argument, id);

		if (!py_call(callee, 1, argument))
		{
			takeError(p0);
			return false;
		}

		py_setdict(ref, py_name(name), py_retval());
		py_clearexc(p0);
		return true;
	}

	const char *checkSyntax(const char *source, const char *filename)
	{
		init();
		lastError.clear();
		py_StackRef p0 = py_peek(0);
		if (!py_compile(source, filename != nullptr ? filename : "<python>", EXEC_MODE, false))
			takeError(p0);
		return lastError.c_str();
	}

	const char *result()
	{
		return lastResult.c_str();
	}

	const char *error()
	{
		return lastError.c_str();
	}

	void returnValue(const char *json)
	{
		pendingReturn = json != nullptr ? json : "";
	}

	void raiseError(const char *message)
	{
		pendingError = message != nullptr ? message : "error";
		hasPendingError = true;
	}

	void provideModule(const char *source)
	{
		pendingModule = source != nullptr ? source : "";
		hasPendingModule = true;
	}

	void setTimeLimit(int milliseconds)
	{
		timeLimit = milliseconds > 0 ? milliseconds : 0;
	}

	int collect()
	{
		return initialized ? py_gc_collect() : 0;
	}

	const char *version()
	{
		return PK_VERSION;
	}

	namespace
	{
		struct NameCollector
		{
			std::string json;
			bool callables;
			bool first;
		};

		bool collectName(py_Name name, py_Ref value, void *ctx)
		{
			NameCollector *collector = (NameCollector *)ctx;
			const char *text = py_name2str(name);
			if (text == nullptr || text[0] == '_')
				return true;
			if (collector->callables != py_callable(value))
				return true;
			if (py_istype(value, tp_module) || py_istype(value, tp_type))
				return true;
			if (!collector->first)
				collector->json += ",";
			collector->first = false;
			collector->json += "\"";
			collector->json += text;
			collector->json += "\"";
			return true;
		}
	}

	const char *names(int module, bool callables)
	{
		lastResult = "[]";
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr)
			return lastResult.c_str();
		NameCollector collector = {"[", callables, true};
		py_StackRef p0 = py_peek(0);
		if (!py_applydict(ref, collectName, &collector))
		{
			py_clearexc(p0);
			return lastResult.c_str();
		}
		collector.json += "]";
		lastResult = collector.json;
		return lastResult.c_str();
	}
}
