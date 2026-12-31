#include <hxpython/HxPython.h>
#include <pocketpy.h>

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

extern "C" int hxpython_arity(py_Ref value);

namespace hxpython
{
	namespace
	{
		bool initialized = false;
		CallFunction callHandler = nullptr;
		FreeFunction freeHandler = nullptr;
		ObjectFunction objectHandler = nullptr;
		LoadFunction loadHandler = nullptr;
		PrintFunction printHandler = nullptr;

		std::vector<std::string> moduleNames;
		std::string lastResult;
		std::string lastError;
		std::string pendingError;
		bool pendingAttribute = false;
		std::string pendingModule;
		bool hasPendingError = false;
		bool hasPendingModule = false;
		std::string printBuffer;
		int timeLimit = 0;
		int limitDepth = 0;
		int nextModule = 0;
		std::vector<int> closedModules;
		std::vector<int> moduleUses;
		std::vector<int> referenceModules;
		py_Type functionType = 0;
		py_Type objectType = 0;
		const int REFERENCES = 7;
		std::vector<int> freeReferences;

		struct LostReference
		{
			int reference;
			LostReference *next;
		};

		std::atomic<LostReference *> lostReferences(nullptr);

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

		void freeFunction(void *data)
		{
			if (freeHandler != nullptr)
				freeHandler(*(int *)data, false);
		}

		void freeObject(void *data)
		{
			if (freeHandler != nullptr)
				freeHandler(*(int *)data, true);
		}

		int idOf(py_Ref value)
		{
			return *(int *)py_touserdata(value);
		}

		bool finish(py_StackRef base)
		{
			if (hasPendingError)
			{
				hasPendingError = false;
				std::string message = pendingError;
				py_clearexc(base);
				return py_exception(pendingAttribute ? tp_AttributeError : tp_RuntimeError, "%s", message.c_str());
			}
			if (py_peek(0) == base)
				py_newnone(py_retval());
			else
			{
				py_assign(py_retval(), py_peek(-1));
				py_shrink((int)(py_peek(0) - base));
			}
			return true;
		}

		bool callFunction(int argc, py_StackRef argv)
		{
			py_StackRef base = py_peek(0);
			hasPendingError = false;
			pendingAttribute = false;
			if (callHandler != nullptr)
				callHandler(idOf(argv), argc - 1, py_offset(argv, 1));
			return finish(base);
		}

		bool useObject(int action, py_Ref self, const char *name, py_Ref key, py_Ref value)
		{
			py_StackRef base = py_peek(0);
			hasPendingError = false;
			pendingAttribute = action <= 1;
			if (objectHandler != nullptr)
				objectHandler(action, idOf(self), name != nullptr ? name : "", key, value);
			return finish(base);
		}

		bool objectGet(py_Ref self, py_Name name)
		{
			const char *field = py_name2str(name);
			if (field[0] == '_' && field[1] == '_')
			{
				py_GlobalRef magic = py_tpfindname(py_typeof(self), name);
				if (magic == nullptr)
					return AttributeError(self, name);
				py_newboundmethod(py_retval(), self, magic);
				return true;
			}
			return useObject(0, self, field, nullptr, nullptr);
		}

		bool objectSet(py_Ref self, py_Name name, py_Ref value)
		{
			return useObject(1, self, py_name2str(name), nullptr, value);
		}

		bool objectGetItem(int argc, py_StackRef argv)
		{
			PY_CHECK_ARGC(2);
			return useObject(2, argv, nullptr, py_arg(1), nullptr);
		}

		bool objectSetItem(int argc, py_StackRef argv)
		{
			PY_CHECK_ARGC(3);
			return useObject(3, argv, nullptr, py_arg(1), py_arg(2));
		}

		bool objectLength(int argc, py_StackRef argv)
		{
			PY_CHECK_ARGC(1);
			return useObject(4, argv, nullptr, nullptr, nullptr);
		}

		bool objectText(int argc, py_StackRef argv)
		{
			PY_CHECK_ARGC(1);
			return useObject(5, argv, nullptr, nullptr, nullptr);
		}

		bool objectIterate(int argc, py_StackRef argv)
		{
			PY_CHECK_ARGC(1);
			if (!useObject(6, argv, nullptr, nullptr, nullptr))
				return false;
			py_push(py_retval());
			const bool ok = py_iter(py_peek(-1));
			if (ok)
				py_pop();
			return ok;
		}

		bool objectEqual(int argc, py_StackRef argv)
		{
			PY_CHECK_ARGC(2);
			py_newbool(py_retval(), py_istype(py_arg(1), objectType) && idOf(argv) == idOf(py_arg(1)));
			return true;
		}

		bool objectDiffers(int argc, py_StackRef argv)
		{
			PY_CHECK_ARGC(2);
			py_newbool(py_retval(), !py_istype(py_arg(1), objectType) || idOf(argv) != idOf(py_arg(1)));
			return true;
		}

		bool objectHash(int argc, py_StackRef argv)
		{
			PY_CHECK_ARGC(1);
			py_newint(py_retval(), idOf(argv));
			return true;
		}

		bool functionText(int argc, py_StackRef argv)
		{
			PY_CHECK_ARGC(1);
			py_newstr(py_retval(), "<haxe function>");
			return true;
		}

		void freeLostReferences()
		{
			LostReference *list = lostReferences.exchange(nullptr, std::memory_order_acquire);
			while (list != nullptr)
			{
				LostReference *next = list->next;
				releaseReference(list->reference);
				free(list);
				list = next;
			}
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
			if (lostReferences.load(std::memory_order_relaxed) != nullptr)
				freeLostReferences();
			if (limitDepth++ == 0 && timeLimit > 0)
				py_watchdog_begin(timeLimit);
		}

		void endLimit()
		{
			if (--limitDepth == 0)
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
		functionType = py_newtype("haxe_function", tp_object, builtins, freeFunction);
		py_bindmagic(functionType, py_name("__call__"), callFunction);
		py_bindmagic(functionType, py_name("__repr__"), functionText);
		objectType = py_newtype("haxe_object", tp_object, builtins, freeObject);
		py_tphookattributes(objectType, objectGet, objectSet, nullptr, nullptr);
		py_bindmagic(objectType, py_name("__getitem__"), objectGetItem);
		py_bindmagic(objectType, py_name("__setitem__"), objectSetItem);
		py_bindmagic(objectType, py_name("__len__"), objectLength);
		py_bindmagic(objectType, py_name("__iter__"), objectIterate);
		py_bindmagic(objectType, py_name("__str__"), objectText);
		py_bindmagic(objectType, py_name("__repr__"), objectText);
		py_bindmagic(objectType, py_name("__eq__"), objectEqual);
		py_bindmagic(objectType, py_name("__ne__"), objectDiffers);
		py_bindmagic(objectType, py_name("__hash__"), objectHash);
		py_newlist(py_getreg(REFERENCES));

		initialized = true;
		return true;
	}

	void setHandlers(CallFunction call, LoadFunction load, PrintFunction print, FreeFunction release, ObjectFunction object)
	{
		callHandler = call;
		freeHandler = release;
		objectHandler = object;
		loadHandler = load;
		printHandler = print;
	}

	int createModule(const char *name)
	{
		if (!init())
			return -1;

		char unique[96];
		int index;
		py_GlobalRef module;
		if (lostReferences.load(std::memory_order_relaxed) != nullptr)
			freeLostReferences();
		int unused = -1;
		if (limitDepth == 0)
			for (int i = (int)closedModules.size() - 1; i >= 0 && unused < 0; i--)
				if (moduleUses[closedModules[i]] == 0)
					unused = i;
		if (unused >= 0)
		{
			index = closedModules[unused];
			closedModules.erase(closedModules.begin() + unused);
			std::snprintf(unique, sizeof(unique), "__hxmod%d", index);
			moduleNames[index] = unique;
			module = py_getmodule(unique);
			py_newstr(py_emplacedict(module, py_name("__name__")), unique);
			py_newstr(py_emplacedict(module, py_name("__package__")), "");
			py_newstr(py_emplacedict(module, py_name("__path__")), unique);
		}
		else
		{
			index = nextModule++;
			std::snprintf(unique, sizeof(unique), "__hxmod%d", index);
			module = py_newmodule(unique);
			moduleNames.push_back(unique);
			moduleUses.push_back(0);
		}
		if (module == nullptr)
			return -1;

		if (name != nullptr)
			py_newstr(py_emplacedict(module, py_name("__file__")), name);

		return index;
	}

	void destroyModule(int module)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr)
			return;
		py_cleardict(ref);
		moduleNames[module].clear();
		closedModules.push_back(module);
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
		return true;
	}

	bool prepareCall(int module, const char *name)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr || name == nullptr)
			return false;
		py_ItemRef function = py_getdict(ref, py_name(name));
		if (function == nullptr || !py_callable(function))
			return false;
		py_push(function);
		py_pushnil();
		return true;
	}

	bool prepareReference(int reference)
	{
		py_Ref list = py_getreg(REFERENCES);
		if (reference < 0 || reference >= py_list_len(list) || py_isnone(py_list_getitem(list, reference)))
			return false;
		py_push(py_list_getitem(list, reference));
		py_pushnil();
		return true;
	}

	bool finishCall(int argc)
	{
		const int most = argc > 0 ? hxpython_arity(py_peek(-(argc + 2))) : -1;
		if (most >= 0 && argc > most)
		{
			py_shrink(argc - most);
			argc = most;
		}
		py_StackRef p0 = py_peek(-(argc + 2));
		beginLimit();
		bool ok = py_vectorcall((uint16_t)argc, 0);
		endLimit();
		if (!ok)
			takeError(p0);
		return ok;
	}

	bool has(int module, const char *name)
	{
		py_GlobalRef ref = moduleRef(module);
		if (ref == nullptr || name == nullptr)
			return false;
		py_ItemRef value = py_getdict(ref, py_name(name));
		return value != nullptr && py_callable(value);
	}

	bool setGlobal(int module, const char *name)
	{
		py_GlobalRef ref = moduleRef(module);
		const bool ok = ref != nullptr && validName(name);
		if (ok)
			py_setdict(ref, py_name(name), py_peek(-1));
		py_pop();
		return ok;
	}

	void *getGlobal(int module, const char *name)
	{
		py_GlobalRef ref = moduleRef(module);
		return ref == nullptr || name == nullptr ? nullptr : py_getdict(ref, py_name(name));
	}

	void pushNone()
	{
		py_pushnone();
	}

	void pushBool(bool value)
	{
		py_newbool(py_pushtmp(), value);
	}

	void pushInt(double value)
	{
		py_newint(py_pushtmp(), (py_i64)value);
	}

	void pushFloat(double value)
	{
		py_newfloat(py_pushtmp(), value);
	}

	void pushString(const char *text, int length)
	{
		c11_sv view = {text != nullptr ? text : "", text != nullptr ? length : 0};
		py_newstrv(py_pushtmp(), view);
	}

	void pushBytes(const unsigned char *data, int length)
	{
		unsigned char *target = py_newbytes(py_pushtmp(), length);
		if (length > 0)
			std::memcpy(target, data, length);
	}

	void pushFunction(int id)
	{
		*(int *)py_newobject(py_pushtmp(), functionType, 0, sizeof(int)) = id;
	}

	void pushObject(int id)
	{
		*(int *)py_newobject(py_pushtmp(), objectType, 0, sizeof(int)) = id;
	}

	void pushList(int length)
	{
		py_StackRef list = py_pushtmp();
		py_newlistn(list, length);
		for (int i = 0; i < length; i++)
			py_newnone(py_list_getitem(list, i));
	}

	void setItem(int index)
	{
		py_list_setitem(py_peek(-2), index, py_peek(-1));
		py_pop();
	}

	void pushDict()
	{
		py_newdict(py_pushtmp());
	}

	void setEntry()
	{
		py_StackRef p0 = py_peek(-2);
		if (!py_dict_setitem(py_peek(-3), py_peek(-2), py_peek(-1)))
			py_clearexc(p0);
		else
			py_shrink(2);
	}

	void pushReference(int reference)
	{
		py_Ref list = py_getreg(REFERENCES);
		if (reference < 0 || reference >= py_list_len(list))
			py_pushnone();
		else
			py_push(py_list_getitem(list, reference));
	}

	bool sameReference(int first, int second)
	{
		py_Ref list = py_getreg(REFERENCES);
		const int length = py_list_len(list);
		if (first < 0 || second < 0 || first >= length || second >= length)
			return false;
		return py_isidentical(py_list_getitem(list, first), py_list_getitem(list, second));
	}

	int keepReference(void *value, int module)
	{
		py_Ref list = py_getreg(REFERENCES);
		if (module >= 0)
			moduleUses[module]++;
		if (!freeReferences.empty())
		{
			const int reference = freeReferences.back();
			freeReferences.pop_back();
			py_list_setitem(list, reference, (py_Ref)value);
			referenceModules[reference] = module;
			return reference;
		}
		py_list_append(list, (py_Ref)value);
		referenceModules.push_back(module);
		return py_list_len(list) - 1;
	}

	void releaseReference(int reference)
	{
		py_Ref list = py_getreg(REFERENCES);
		if (reference < 0 || reference >= py_list_len(list) || py_isnone(py_list_getitem(list, reference)))
			return;
		py_newnone(py_list_getitem(list, reference));
		if (referenceModules[reference] >= 0)
			moduleUses[referenceModules[reference]]--;
		freeReferences.push_back(reference);
	}

	void loseReference(int reference)
	{
		LostReference *lost = (LostReference *)malloc(sizeof(LostReference));
		if (lost == nullptr)
			return;
		lost->reference = reference;
		LostReference *head = lostReferences.load(std::memory_order_relaxed);
		do
			lost->next = head;
		while (!lostReferences.compare_exchange_weak(head, lost, std::memory_order_release, std::memory_order_relaxed));
	}

	int kindOf(void *value)
	{
		if (value == nullptr)
			return 0;
		py_Ref ref = (py_Ref)value;
		const py_Type type = py_typeof(ref);
		switch (type)
		{
			case tp_NoneType:
				return 0;
			case tp_bool:
				return 1;
			case tp_int:
				return 2;
			case tp_float:
				return 3;
			case tp_str:
				return 4;
			case tp_list:
				return 5;
			case tp_tuple:
				return 6;
			case tp_dict:
				return 7;
			case tp_bytes:
				return 9;
		}
		if (type == objectType)
			return 10;
		if (type == functionType)
			return 11;
		return py_callable(ref) ? 8 : 12;
	}

	bool boolOf(void *value)
	{
		return py_tobool((py_Ref)value);
	}

	double intOf(void *value)
	{
		return (double)py_toint((py_Ref)value);
	}

	double floatOf(void *value)
	{
		return py_tofloat((py_Ref)value);
	}

	int userId(void *value)
	{
		return idOf((py_Ref)value);
	}

	const char *textOf(void *value, int *length)
	{
		int size = 0;
		const char *text = py_tostrn((py_Ref)value, &size);
		if (length != nullptr)
			*length = size;
		return text;
	}

	const unsigned char *bytesOf(void *value, int *length)
	{
		int size = 0;
		const unsigned char *data = py_tobytes((py_Ref)value, &size);
		if (length != nullptr)
			*length = size;
		return data;
	}

	int lengthOf(void *value)
	{
		return py_istype((py_Ref)value, tp_list) ? py_list_len((py_Ref)value) : py_tuple_len((py_Ref)value);
	}

	void *itemOf(void *value, int index)
	{
		return py_istype((py_Ref)value, tp_list) ? py_list_getitem((py_Ref)value, index) : py_tuple_getitem((py_Ref)value, index);
	}

	void *argumentAt(void *values, int index)
	{
		return py_offset((py_StackRef)values, index);
	}

	namespace
	{
		bool visitEntry(py_Ref key, py_Ref value, void *context)
		{
			((EntryFunction)context)(key, value);
			return true;
		}
	}

	void eachEntry(void *value, EntryFunction visit)
	{
		py_StackRef p0 = py_peek(0);
		if (!py_dict_apply((py_Ref)value, visitEntry, (void *)visit))
			py_clearexc(p0);
	}

	void *resultValue()
	{
		return py_retval();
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

	const char *error()
	{
		return lastError.c_str();
	}

	bool running()
	{
		return limitDepth > 0;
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
