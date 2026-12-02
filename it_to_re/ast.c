#include <stdio.h>
#include <stdlib.h>
#include <stddef.h>
#include <stdarg.h>
#include <string.h>
#include "ast.h"

#define SIZEOF_NODETYPE offsetof(nodeType, u)

nodeType *con(AstArena *pArena, int t1, Valore value)
{
	nodeType *p = (nodeType *)arenaAlloc(pArena, sizeof(nodeType));
	if ( !p )
	{
		fprintf(stderr, "Errore 'ast con': memoria insufficiente.\n");
		return NULL;
	}

	p->type = typeCon;
	p->type1 = t1;
	p->u.con.value = value;

	return p;
}

nodeType *conStr(AstArena *pArena, int t1, char *ownedStr)
{
	Valore val;
	val.strVal = arenaStrdup(pArena, ownedStr ? ownedStr : "");
	free(ownedStr);
	if ( !val.strVal )
	{
		fprintf(stderr, "Errore 'ast conStr': memoria insufficiente.\n");
		return NULL;
	}
	return con(pArena, t1, val);
}

nodeType *opr(AstArena *pArena, int oper, int nops, ...)
{
	va_list ap;
	nodeType *p;
	size_t nodeSize;
	int i;

	nodeSize = SIZEOF_NODETYPE + sizeof(oprNodeType) + (size_t)(nops - 1) * sizeof(nodeType *);
	p = (nodeType *)arenaAlloc(pArena, nodeSize);
	if ( !p )
	{
		fprintf(stderr, "Errore 'ast opr': memoria insufficiente.\n");
		return NULL;
	}

	p->type = typeOpr;
	p->u.opr.oper = oper;
	p->u.opr.nops = nops;
	va_start(ap, nops);
	for ( i = 0; i < nops; i++ )
		p->u.opr.op[i] = va_arg(ap, nodeType *);
	va_end(ap);
	return p;
}

void initTranslateParams(TranslateParams *pParams)
{
	pParams->bInSet = 0;
	pParams->pendingBackref = 0;
	pParams->pendingOctal = NULL;
}
