#include "pocketpy/interpreter/vm.h"
#include "pocketpy/objects/codeobject.h"

int hxpython_arity(py_Ref value)
{
	int bound = 0;
	if (value->type == tp_boundmethod)
	{
		bound = 1;
		value = py_getslot(value, 1);
	}
	else if (value->type == tp_staticmethod)
		value = py_getslot(value, 0);
	if (value->type != tp_function)
		return -1;
	const FuncDecl *decl = ((Function *)py_touserdata(value))->decl;
	if (decl->starred_arg != -1)
		return -1;
	const int count = decl->args.length + decl->kwargs.length - bound;
	return count > 0 ? count : 0;
}
