#pragma once

namespace hxpython
{
	typedef void (*CallFunction)(int id, const char *argsJson);
	typedef void (*LoadFunction)(const char *path);
	typedef void (*PrintFunction)(const char *text);

	bool init();
	void setHandlers(CallFunction call, LoadFunction load, PrintFunction print);

	int createModule(const char *name);
	void destroyModule(int module);

	bool exec(int module, const char *source, const char *filename);
	bool eval(int module, const char *expression);
	int call(int module, const char *name, const char *argsJson);
	bool has(int module, const char *name);
	bool set(int module, const char *name, const char *json);
	const char *get(int module, const char *name);
	bool registerFunction(int module, const char *name, int id);
	const char *checkSyntax(const char *source, const char *filename);

	const char *result();
	const char *error();

	void returnValue(const char *json);
	void raiseError(const char *message);
	void provideModule(const char *source);

	void setTimeLimit(int milliseconds);
	int collect();
	const char *version();
	const char *names(int module, bool callables);
}
