#include <stdlib.h>
#include <stddef.h>
#include <stdarg.h>
#include <string.h>
#include "ast.h"

#define SIZEOF_NODETYPE offsetof(nodeType, u)

static uint32_t utf8_to_cp_local(const char *s)
{
	const unsigned char *u = (const unsigned char *)s;
	if (u[0] < 0x80)
		return u[0];
	if ((u[0] & 0xE0) == 0xC0)
		return ((uint32_t)(u[0] & 0x1F) << 6) | (uint32_t)(u[1] & 0x3F);
	if ((u[0] & 0xF0) == 0xE0)
		return ((uint32_t)(u[0] & 0x0F) << 12) | ((uint32_t)(u[1] & 0x3F) << 6) | (uint32_t)(u[2] & 0x3F);
	if ((u[0] & 0xF8) == 0xF0)
		return ((uint32_t)(u[0] & 0x07) << 18) | ((uint32_t)(u[1] & 0x3F) << 12) | ((uint32_t)(u[2] & 0x3F) << 6) | (uint32_t)(u[3] & 0x3F);
	return u[0];
}

static void populate_codepoint(nodeType *p)
{
	p->codepoint = 0;
	p->hasCodepoint = 0;

	switch (p->type1)
	{
	case AST_CHAR:
		p->codepoint = utf8_to_cp_local(p->u.con.value.utf8Val);
		p->hasCodepoint = 1;
		break;
	case AST_NUL:
		p->codepoint = 0;
		p->hasCodepoint = 1;
		break;
	case AST_OCTAL:
	case AST_OCTAL_BRACE:
		p->codepoint = (uint32_t)strtoul(p->u.con.value.strVal, NULL, 8);
		p->hasCodepoint = 1;
		break;
	case AST_HEX:
	case AST_UNICODE:
		p->codepoint = (uint32_t)strtoul(p->u.con.value.strVal, NULL, 16);
		p->hasCodepoint = 1;
		break;
	case AST_CONTROL_CHAR:
		p->codepoint = ((uint32_t)(unsigned char)p->u.con.value.cVal) ^ 0x40U;
		p->hasCodepoint = 1;
		break;
	case AST_SPECIALCHAR:
		switch (p->u.con.value.cVal)
		{
		case 'a':
			p->codepoint = '\a';
			p->hasCodepoint = 1;
			break;
		case 'b':
			p->codepoint = '\b';
			p->hasCodepoint = 1;
			break;
		case 't':
			p->codepoint = '\t';
			p->hasCodepoint = 1;
			break;
		case 'n':
			p->codepoint = '\n';
			p->hasCodepoint = 1;
			break;
		case 'v':
			p->codepoint = '\v';
			p->hasCodepoint = 1;
			break;
		case 'f':
			p->codepoint = '\f';
			p->hasCodepoint = 1;
			break;
		case 'r':
			p->codepoint = '\r';
			p->hasCodepoint = 1;
			break;
		case 'e':
			p->codepoint = 0x1BU;
			p->hasCodepoint = 1;
			break;
		case '<':
		case '>':
		case 'B':
			p->codepoint = (uint32_t)(unsigned char)p->u.con.value.cVal;
			p->hasCodepoint = 1;
			break;
		default:
			break;
		}
		break;
	default:
		break;
	}
}

nodeType *con(AstArena *pArena, int t1, Valore value)
{
	nodeType *p = (nodeType *)arenaAlloc(pArena, sizeof(nodeType));
	if (!p)
		return NULL;

	p->type = typeCon;
	p->type1 = t1;
	p->groupId = 0;
	p->firstLine = 0;
	p->firstCol = 0;
	p->lastCol = 0;
	p->u.con.value = value;
	populate_codepoint(p);

	return p;
}

nodeType *conStr(AstArena *pArena, int t1, char *ownedStr)
{
	Valore val;
	val.strVal = arenaStrdup(pArena, ownedStr ? ownedStr : "");
	free(ownedStr);
	if (!val.strVal)
		return NULL;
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
	if (!p)
		return NULL;

	p->type = typeOpr;
	p->type1 = oper;
	p->groupId = 0;
	p->codepoint = 0;
	p->hasCodepoint = 0;
	p->firstLine = 0;
	p->firstCol = 0;
	p->lastCol = 0;
	p->u.opr.oper = oper;
	p->u.opr.nops = nops;
	va_start(ap, nops);
	for (i = 0; i < nops; i++)
		p->u.opr.op[i] = va_arg(ap, nodeType *);
	va_end(ap);
	return p;
}

void initTranslateParams(TranslateParams *pParams)
{
	pParams->bInSet = 0;
}
