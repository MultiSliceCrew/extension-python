#pragma once

namespace hxpython
{
	typedef void (*CallFunction)(int id, int argc, void *args);
	typedef void (*LoadFunction)(const char *path);
	typedef void (*PrintFunction)(const char *text);
	typedef void (*FreeFunction)(int id, bool object);
	typedef void (*ObjectFunction)(int action, int id, const char *name, void *key, void *value);
	typedef void (*EntryFunction)(void *key, void *value);

	bool init();
	void setHandlers(CallFunction call, LoadFunction load, PrintFunction print, FreeFunction release, ObjectFunction object);

	int createModule(const char *name);
	void destroyModule(int module);

	bool exec(int module, const char *source, const char *filename);
	bool eval(int module, const char *expression);
	bool has(int module, const char *name);
	const char *checkSyntax(const char *source, const char *filename);

	bool prepareCall(int module, const char *name);
	bool prepareReference(int reference);
	bool finishCall(int argc);
	bool setGlobal(int module, const char *name);
	void *getGlobal(int module, const char *name);
	void *resultValue();
	bool running();

	void pushNone();
	void pushBool(bool value);
	void pushInt(double value);
	void pushFloat(double value);
	void pushString(const char *text, int length);
	void pushBytes(const unsigned char *data, int length);
	void pushFunction(int id);
	void pushObject(int id);
	void pushList(int length);
	void setItem(int index);
	void pushDict();
	void setEntry();
	void pushReference(int reference);

	int kindOf(void *value);
	bool boolOf(void *value);
	double intOf(void *value);
	double floatOf(void *value);
	int userId(void *value);
	const char *textOf(void *value, int *length);
	const unsigned char *bytesOf(void *value, int *length);
	int lengthOf(void *value);
	void *itemOf(void *value, int index);
	void *argumentAt(void *values, int index);
	void eachEntry(void *value, EntryFunction visit);

	bool sameReference(int first, int second);
	int keepReference(void *value, int module);
	void releaseReference(int reference);
	void loseReference(int reference);

	const char *error();
	void raiseError(const char *message);
	void provideModule(const char *source);

	void setTimeLimit(int milliseconds);
	int collect();
	const char *version();
	const char *names(int module, bool callables);
}
