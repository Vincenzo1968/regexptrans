#ifndef REGEX_PARSER_H
#define REGEX_PARSER_H

#include <stddef.h>
#include "ast.h"

typedef struct _RegexNamedGroup
{
	const char *name;
	const int  *groupIds;
	int         count;
} RegexNamedGroup;

typedef struct _RegexAstResult
{
	AstArena arena;
	nodeType *root;
	int groupCount;
	const RegexNamedGroup *namedGroups;
	int namedGroupCount;
} RegexAstResult;

int regex_parse(const char *pattern, size_t len,
                RegexAstResult *outResult, RegexError *outError);
void regex_ast_free(RegexAstResult *result);

#endif /* REGEX_PARSER_H */
