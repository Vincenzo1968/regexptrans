/*
   Copyright (C) 2013 Vincenzo Lo Cicero

   Author: Vincenzo Lo Cicero.
   e-mail: vincenzo.locicero@libero.it
       
   This file is part of retoit.

   retoit is free software: you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   retoit is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU General Public License for more details.

   You should have received a copy of the GNU General Public License
   along with retoit.  If not, see <http://www.gnu.org/licenses/>.
*/

#ifndef AST_H
#define AST_H

#define SIZE_ARRAY_LINESINFO 1024
#define BLOCK_SIZE 4096

#define UNUSED(x) (void)(x)

#include "unicode_tables.h"
#include "fwdrefs.h"
#include "arena.h"

typedef enum _enumTipo1
{	
	AST_OR,	
	AST_CONCATENATION,
	AST_STAR,
	AST_PLUS,
	AST_QUESTION,
	AST_REPRANGE,
	AST_LAZY_STAR,
	AST_LAZY_PLUS,
	AST_LAZY_QUESTION,
	AST_LAZY_REPRANGE,	
	AST_POSSESSIVE_STAR,
	AST_POSSESSIVE_PLUS,
	AST_POSSESSIVE_QUESTION,
	AST_POSSESSIVE_REPRANGE,
	AST_RANGE,
	AST_GROUP,
	//AST_LOOKAROUND,
	AST_CONTROL_CHAR,
	AST_ATOMIC_GROUP,
	AST_BRANCH_RESET_GROUP,
	AST_RECURSE,
	AST_REL_RECURSE,
	AST_NAMED_RECURSE,
	AST_CONDITIONAL,
	AST_COND_GROUP_NUM,
	AST_COND_GROUP_REL,
	AST_COND_GROUP_NAME,
	AST_COND_RECURSE,
	AST_COND_NAMED_RECURSE,
	AST_COND_DEFINE,
	AST_BACKTRACK_VERB,
	AST_INLINE_FLAGS,
	AST_FLAGS_GROUP,
	AST_EMPTY,
	AST_GROUP_NAME,
	AST_NAMED_GROUP,
	AST_NAMED_BACKREF,
	AST_NONCAP_GROUP,
	AST_ANCHOR_STR_BEGIN,
	AST_ANCHOR_STR_END,
	AST_ANCHOR_STR_END_NL,
	AST_POSITIVE_LOOKAHEAD,
	AST_NEGATIVE_LOOKAHEAD,
	AST_POSITIVE_LOOKBEHIND,
	AST_NEGATIVE_LOOKBEHIND,
	AST_POSITIVE_SET,
	AST_NEGATIVE_SET,
	AST_SET_ITEMS,
	AST_CHAR,
	AST_STRING,
	AST_SPECIALCHAR,
	AST_POSIX_ALNUM,
	AST_POSIX_ALPHA,
	AST_POSIX_ASCII,
	AST_POSIX_BLANK,
	AST_POSIX_CNTRL,
	AST_POSIX_DIGIT,
	AST_POSIX_GRAPH,
	AST_POSIX_LOWER,
	AST_POSIX_PRINT,
	AST_POSIX_PUNCT,
	AST_POSIX_SPACE,
	AST_POSIX_UPPER,
	AST_POSIX_WORD,
	AST_POSIX_XDIGIT,
	AST_KAPPA,
	AST_NUL,
	AST_OCTAL,
	AST_OCTAL_BRACE,
	AST_NEWLINE_SEQ,
	AST_NON_NEWLINE,
	AST_HEX,
	AST_UNICODE,
	AST_UNICODE_PROP,
	AST_UNICODE_SCRIPT,
	AST_UNICODE_SCRIPT_NEG,
	AST_UNICODE_BLOCK,
	AST_UNICODE_BLOCK_NEG,	
    AST_INTEGER,
    AST_ANY,
    AST_UNICODE_ANY,
    AST_BACKREF,
    AST_REL_BACKREF,
    AST_FWD_BACKREF,
    AST_BEGIN,
    AST_END,
    AST_BEGIN_END,
    AST_VOID_LINE,
    AST_ANCHOR_BEGIN,
    AST_ANCHOR_END
} enumTipo1;

typedef union _Valore
{
	char *strVal;
	char cVal;
	char utf8Val[5];
    int iVal;
} Valore;

typedef enum  _nodeEnum { typeCon, typeOpr } nodeEnum;

/* constants */
typedef struct _conNodeType
{
	Valore value;
} conNodeType;

/* operators */
typedef struct _oprNodeType
{
    int oper;                   /* operator */
    int nops;                   /* number of operands */
    struct nodeTypeTag *op[1];  /* operands (expandable) */
} oprNodeType;

typedef struct nodeTypeTag
{
    nodeEnum type;              /* type of node */
	/*enumTipo1 type1; */
	int type1;

    /* union must be last entry in nodeType */
    /* because operNodeType may dynamically increase */
    union
	{
        conNodeType con;        /* constants */
        oprNodeType opr;        /* operators */
    } u;
} nodeType;

/* ------------------------------------------------------------------------------------------------ */

typedef struct _LineInfo
{
	int index1;
	int index2;	
} LineInfo;

typedef struct _LinesInfo
{
	int count;
	LineInfo *pArrayLineInfo;
} LinesInfo;

typedef struct _GroupFrame
{
	int dupNames;
	int isBranchReset;
	int branchBase;
	int branchMax;
} GroupFrame;

typedef struct _MyLexParam
{
	char szString[1024];
	int indexString;	
	int bFirstClass;
	int bBegin;
	int bEnd;
	int prevState;
	HashTable **pHT_NamedGroups;
	ForwardRefs fwdRefs;
	int dupNames;
	GroupFrame *flagsStack;
	int flagsDepth;
	int flagsCap;
	char **groupNames;
	int groupNamesCap;
	AstArena arena;
} MyLexParam;

typedef struct _TranslateParams
{
	int bInSet;
	int pendingBackref;
	const char *pendingOctal;	/* cifre di \0 o di un ottale non ancora stampati */
} TranslateParams;


/* prototypes */
nodeType *con(AstArena *pArena, int t1, Valore value);
nodeType *conStr(AstArena *pArena, int t1, char *ownedStr);
nodeType *opr(AstArena *pArena, int oper, int nops, ...);

char* readLine(char const *szFileName, int lineNum);
void initTranslateParams(TranslateParams *pParams);
void translate(nodeType *pTree, TranslateParams *pParams);

#endif /* AST_H */
