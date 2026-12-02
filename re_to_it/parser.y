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

%define api.pure full
%locations
%define parse.lac full
%define parse.error verbose

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include <stdint.h>
#include <stdarg.h>
#include <errno.h>
#include "ast.h"
#include "parser.h"
#include "lexer.h"

int yylex(YYSTYPE * yylval_param, YYLTYPE * yylloc_param, yyscan_t yyscanner);
void yyerror(YYLTYPE *locp, void *scanner, nodeType **pTree, char const *szInput, int *countGroups, char const *msg);

static int push_frame_id(MyLexParam *p, int isBranchReset, int curGroups, int groupId)
{
	if ( p->flagsDepth >= p->flagsCap )
	{
		int newCap = (p->flagsCap == 0) ? 16 : p->flagsCap * 2;
		GroupFrame *tmp;
		if ( newCap < p->flagsCap )
			return 0;
		tmp = (GroupFrame *)realloc(p->flagsStack, (size_t)newCap * sizeof(GroupFrame));
		if ( !tmp )
			return 0;
		p->flagsStack = tmp;
		p->flagsCap = newCap;
	}
	p->flagsStack[p->flagsDepth].dupNames = p->dupNames;
	p->flagsStack[p->flagsDepth].isBranchReset = isBranchReset;
	p->flagsStack[p->flagsDepth].branchBase = curGroups;
	p->flagsStack[p->flagsDepth].branchMax = curGroups;
	p->flagsStack[p->flagsDepth].groupId = groupId;
	p->flagsDepth++;
	return 1;
}

static int push_frame(MyLexParam *p, int isBranchReset, int curGroups)
{
	return push_frame_id(p, isBranchReset, curGroups, 0);
}

static int top_frame_group_id(const MyLexParam *p)
{
	if ( p->flagsDepth > 0 )
		return p->flagsStack[p->flagsDepth - 1].groupId;
	return 0;
}

static int add_named_group_id(MyLexParam *pParam, const char *arenaName, int groupNum)
{
	int i;
	NamedGroupEntry *e = NULL;

	for ( i = 0; i < pParam->namedCount; i++ )
	{
		if ( strcmp(pParam->namedList[i].name, arenaName) == 0 )
		{
			e = &pParam->namedList[i];
			break;
		}
	}

	if ( !e )
	{
		if ( pParam->namedCount >= pParam->namedCap )
		{
			int newCap = (pParam->namedCap == 0) ? 16 : pParam->namedCap * 2;
			NamedGroupEntry *tmp;
			if ( newCap < pParam->namedCap )
				return 0;
			tmp = (NamedGroupEntry *)realloc(pParam->namedList, (size_t)newCap * sizeof(NamedGroupEntry));
			if ( !tmp )
				return 0;
			pParam->namedList = tmp;
			pParam->namedCap = newCap;
		}
		e = &pParam->namedList[pParam->namedCount++];
		e->name = arenaName;
		e->ids = NULL;
		e->count = 0;
		e->cap = 0;
	}

	for ( i = 0; i < e->count; i++ )
	{
		if ( e->ids[i] == groupNum )
			return 1;
	}

	if ( e->count >= e->cap )
	{
		int newCap = (e->cap == 0) ? 4 : e->cap * 2;
		int *tmp;
		if ( newCap < e->cap )
			return 0;
		tmp = (int *)realloc(e->ids, (size_t)newCap * sizeof(int));
		if ( !tmp )
			return 0;
		e->ids = tmp;
		e->cap = newCap;
	}
	e->ids[e->count++] = groupNum;
	return 1;
}

static void pop_frame(MyLexParam *p, int *countGroups)
{
	if ( p->flagsDepth > 0 )
	{
		GroupFrame f = p->flagsStack[--p->flagsDepth];
		p->dupNames = f.dupNames;
		if ( f.isBranchReset && *countGroups < f.branchMax )
			*countGroups = f.branchMax;
	}
}

static void on_branch_or(MyLexParam *p, int *countGroups)
{
	if ( p->flagsDepth > 0 )
	{
		GroupFrame *top = &p->flagsStack[p->flagsDepth - 1];
		if ( top->isBranchReset )
		{
			if ( *countGroups > top->branchMax )
				top->branchMax = *countGroups;
			*countGroups = top->branchBase;
		}
	}
}

static int register_named_group(MyLexParam *pParam, char *name, int groupNum,
								char *errBuf, size_t errSize)
{
	HashTable *pDati = NULL;
	HashTable **ht = pParam->pHT_NamedGroups;

	if ( groupNum >= pParam->groupNamesCap )
	{
		int newCap = (pParam->groupNamesCap == 0) ? 16 : pParam->groupNamesCap;
		char **tmp;
		while ( newCap <= groupNum )
		{
			if ( newCap > INT_MAX / 2 )
			{
				snprintf(errBuf, errSize, "troppi gruppi.\n");
				return 0;
			}
			newCap *= 2;
		}
		tmp = (char **)realloc(pParam->groupNames, (size_t)newCap * sizeof(char *));
		if ( !tmp )
		{
			snprintf(errBuf, errSize, "memoria insufficiente.\n");
			return 0;
		}
		memset(tmp + pParam->groupNamesCap, 0,
		       (size_t)(newCap - pParam->groupNamesCap) * sizeof(char *));
		pParam->groupNames = tmp;
		pParam->groupNamesCap = newCap;
	}

	if ( pParam->groupNames[groupNum] != NULL )
	{
		if ( strcmp(pParam->groupNames[groupNum], name) != 0 )
		{
			snprintf(errBuf, errSize,
			         "gruppo %d gia' associato al nome '%s' (impossibile rinominarlo in '%s').\n",
			         groupNum, pParam->groupNames[groupNum], name);
			return 0;
		}
		return 1;
	}

	if ( ht && htFind(ht, name, &pDati) != -1 )
	{
		if ( !pParam->dupNames )
		{
			snprintf(errBuf, errSize, "nome di gruppo duplicato '%s' senza (?J).\n", name);
			return 0;
		}
	}
	else if ( ht )
	{
		if ( !htInsert(ht, name, "", "") )
		{
			snprintf(errBuf, errSize, "memoria insufficiente.\n");
			return 0;
		}
	}

	pParam->groupNames[groupNum] = arenaStrdup(&pParam->arena, name);
	if ( !pParam->groupNames[groupNum] || !add_named_group_id(pParam, pParam->groupNames[groupNum], groupNum) )
	{
		snprintf(errBuf, errSize, "memoria insufficiente.\n");
		return 0;
	}
	return 1;
}

static void apply_dupnames_flag(int *pDupNames, const char *s)
{
	int neg = 0;
	if ( !s )
		return;
	for ( ; *s; s++ )
	{
		if ( *s == '-' )
			neg = 1;
		else if ( *s == 'J' )
			*pDupNames = neg ? 0 : 1;
	}
}

/* Se s ha la forma "R<numero>" (es. "R2"), restituisce <numero> >= 1; altrimenti 0. */
static int parse_cond_r_group(const char *s)
{
	long n;
	char *endp = NULL;
	if ( !s || s[0] != 'R' || s[1] < '1' || s[1] > '9' )
		return 0;
	errno = 0;
	n = strtol(s + 1, &endp, 10);
	if ( errno == ERANGE || !endp || *endp != '\0' || n <= 0 || n > INT_MAX )
		return 0;
	return (int)n;
}

static int node_codepoint(const nodeType *n, uint32_t *cp)
{
	if ( !n || !n->hasCodepoint )
		return 0;
	*cp = n->codepoint;
	return 1;
}

/*
 * Controlla un verbo di backtracking, nella forma "VERBO" o "VERBO:nome", e lo
 * porta in forma normale: "(*:x)" diventa "MARK:x" e un nome vuoto si omette.
 * Restituisce la stringa (da liberare) oppure NULL se il verbo non e' valido.
 */
static char *normalize_backtrack_verb(const char *s)
{
	static const char *verbs[] = { "ACCEPT", "FAIL", "F", "COMMIT", "PRUNE", "SKIP", "THEN", "MARK" };
	const char *colon = strchr(s, ':');
	size_t verbLen = colon ? (size_t)(colon - s) : strlen(s);
	const char *name = colon ? colon + 1 : "";
	const char *verb = NULL;
	char *result;
	size_t i;

	if ( verbLen == 0 && colon )
		verb = "MARK";
	else
	{
		for ( i = 0; i < sizeof(verbs) / sizeof(verbs[0]); i++ )
		{
			if ( strlen(verbs[i]) == verbLen && strncmp(s, verbs[i], verbLen) == 0 )
				verb = verbs[i];
		}
	}

	/* MARK richiede un nome; PCRE ammette nomi lunghi al massimo 255 byte */
	if ( !verb || (strcmp(verb, "MARK") == 0 && !name[0]) || strlen(name) > 255 )
		return NULL;

	result = (char*)malloc(strlen(verb) + strlen(name) + 2);
	if ( result )
		sprintf(result, "%s%s%s", verb, name[0] ? ":" : "", name);
	return result;
}
%}

%union {
	char *strValue;
	char cValue;
	char utf8Value[5];
	int iValue;
	nodeType *nPtr;
};

%destructor { UNUSED($$); } <nPtr>
%destructor { free($$); } <strValue>

%token T_OR T_PLUS T_STAR T_QUESTION T_RANGE T_LPAREN T_RPAREN T_BEGIN_NEG_SET T_BEGIN_POS_SET T_END_SET T_ANY T_UNICODE_ANY T_LBRACE T_RBRACE T_COMMA
%token T_OPEN_POSITIVE_LOOKAHEAD T_OPEN_NEGATIVE_LOOKAHEAD T_OPEN_POSITIVE_LOOKBEHIND T_OPEN_NEGATIVE_LOOKBEHIND
%token T_KAPPA T_UNICODE_START T_UNICODE_START_NEG
%token T_BOL T_EOL
%token T_OPEN_NONCAP_GROUP T_BOS T_EOS T_EOS_NL
%token <utf8Value> T_CHAR
%token <cValue> T_SPECIAL T_NUL
%token <cValue> T_POSIX_ALNUM T_POSIX_ALPHA T_POSIX_ASCII T_POSIX_BLANK T_POSIX_CNTRL T_POSIX_DIGIT T_POSIX_GRAPH
%token <cValue> T_POSIX_LOWER T_POSIX_PRINT T_POSIX_PUNCT T_POSIX_SPACE T_POSIX_UPPER T_POSIX_WORD T_POSIX_XDIGIT
%token <iValue> T_INTEGER T_BACKREF T_UNICODE_PROP_ID
%token <strValue> T_UNICODE_SCRIPT T_UNICODE_SCRIPT_NEG T_UNICODE_BLOCK T_UNICODE_BLOCK_NEG
%token <strValue> T_OCTAL T_OCTAL_BRACE T_HEX T_UNICODE T_UNICODE_INVALID
%token <strValue> T_POSIX_UNKNOWN T_POSIX_OUT
%token <strValue> T_OPEN_NAMED_GROUP T_NAMED_BACKREF
%token <strValue> T_INLINE_FLAGS T_OPEN_FLAGS_GROUP

%token T_OPEN_ATOMIC_GROUP T_OPEN_BRANCH_RESET_GROUP T_OPEN_COND_RECURSE T_OPEN_COND_DEFINE
%token T_OPEN_COND_POS_LA T_OPEN_COND_NEG_LA T_OPEN_COND_POS_LB T_OPEN_COND_NEG_LB
%token <cValue> T_CONTROL_CHAR
%token <iValue> T_RECURSE T_REL_RECURSE T_OPEN_COND_NUM T_OPEN_COND_REL
%token <strValue> T_NAMED_RECURSE T_OPEN_COND_NAME T_OPEN_COND_QUOTED_NAME T_OPEN_COND_NAMED_RECURSE T_BACKTRACK_VERB
%token <cValue> T_ESCAPE_UNKNOWN
%token <iValue> T_G_BACKREF T_REL_BACKREF
%token T_NUMBER_TOO_BIG T_COMMENT_UNTERMINATED T_NEWLINE_SEQ T_NON_NEWLINE

%type <nPtr> conditional cond_head


%type <nPtr> char any unicode_any unicode_prop unicode_prop_neg backref nul octal hex unicode inline_flags
%type <nPtr> goal re branch simple_re concatenation basic_re star plus question reprange
%type <nPtr> anchor lookaround group elementary_re set positive_set negative_set set_items set_item range_endpoint range posix_char range_seq posix_seq

%lex-param {void * scanner}
%parse-param {void * scanner}
%parse-param {nodeType **pTree}
%parse-param {char const *szInput}
%parse-param {int *countGroups}

%%

goal:			re
				{
					MyLexParam *pParam = yyget_extra(scanner);
					RefLocation where;
					char szError[1024];

					/* ora che tutti i gruppi sono noti, si controllano i riferimenti in avanti */
					if ( !frCheck(&pParam->fwdRefs, *countGroups, pParam->pHT_NamedGroups, &where, szError, sizeof(szError)) )
					{
						YYLTYPE location;
						location.first_line = location.last_line = where.line;
						location.first_column = where.firstColumn;
						location.last_column = where.lastColumn;
						yyerror(&location, scanner, pTree, szInput, countGroups, szError);
						$$ = NULL;
						YYABORT;
					}
					*pTree = $1;
					$$ = NULL;
				}
				;

re:
				branch { $$ = $1; }
				| re T_OR { on_branch_or(yyget_extra(scanner), countGroups); } branch
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_OR, 2, $1, $4);
				}
				;

branch:
				/* vuoto */
				{
					Valore val;
					val.iVal = 0;
					$$ = con(&yyget_extra(scanner)->arena, AST_EMPTY, val);
				}
				| simple_re { $$ = $1; }
				| simple_re T_KAPPA simple_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_KAPPA, 2, $1, $3);
				}
				;
				
simple_re:
				concatenation {$$ = $1;}
				| basic_re {$$ = $1;}
				;

concatenation:
				simple_re basic_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_CONCATENATION, 2, $1, $2);
				}
				;
				
basic_re:
				star {$$ = $1;}
				| plus {$$ = $1;}
				| question {$$ = $1;}
				| reprange {$$ = $1;}
				| elementary_re {$$ = $1;}
				| anchor {$$ = $1;}
				| lookaround {$$ = $1;}
				| inline_flags {$$ = $1;}
				| T_BACKTRACK_VERB
				{
					char *norm = normalize_backtrack_verb($1);
					if ( !norm )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "verbo di controllo backtracking '(*%s)' non valido.\n", $1);
						yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
						free($1);
						$$ = NULL;
						YYABORT;
					}
					free($1);
					$$ = conStr(&yyget_extra(scanner)->arena, AST_BACKTRACK_VERB, norm);
				}
				;

inline_flags:
				T_INLINE_FLAGS
				{
					apply_dupnames_flag(&yyget_extra(scanner)->dupNames, $1);
					$$ = conStr(&yyget_extra(scanner)->arena, AST_INLINE_FLAGS, $1);
				}
				;

anchor:
				T_BOL
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_BEGIN, val);
				}
				| T_EOL
				{
					Valore val;
					val.cVal = '$';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_END, val);
				}
				| T_BOS
				{
					Valore val;
					val.cVal = 'A';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_STR_BEGIN, val);
				}
				| T_EOS
				{
					Valore val;
					val.cVal = 'z';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_STR_END, val);
				}
				| T_EOS_NL
				{
					Valore val;
					val.cVal = 'Z';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_STR_END_NL, val);
				}
				;
				
lookaround:		T_OPEN_POSITIVE_LOOKAHEAD
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSITIVE_LOOKAHEAD, 1, $3);
				}
				| T_OPEN_NEGATIVE_LOOKAHEAD
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_NEGATIVE_LOOKAHEAD, 1, $3);
				}
				| T_OPEN_POSITIVE_LOOKBEHIND
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSITIVE_LOOKBEHIND, 1, $3);
				}
				| T_OPEN_NEGATIVE_LOOKBEHIND
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_NEGATIVE_LOOKBEHIND, 1, $3);
				}
				;
								
star:
				elementary_re T_STAR
				{ $$ = opr(&yyget_extra(scanner)->arena, AST_STAR, 1, $1); }
				| elementary_re T_STAR T_QUESTION
				{ $$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_STAR, 1, $1); }
				| elementary_re T_STAR T_PLUS
				{ $$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_STAR, 1, $1); }
				;
								
plus:
				elementary_re T_PLUS
				{ $$ = opr(&yyget_extra(scanner)->arena, AST_PLUS, 1, $1); }
				| elementary_re T_PLUS T_QUESTION
				{ $$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_PLUS, 1, $1); }
				| elementary_re T_PLUS T_PLUS
				{ $$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_PLUS, 1, $1); }
				;

question:
				elementary_re T_QUESTION
				{ $$ = opr(&yyget_extra(scanner)->arena, AST_QUESTION, 1, $1); }
				| elementary_re T_QUESTION T_QUESTION
				{ $$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_QUESTION, 1, $1); }
				| elementary_re T_QUESTION T_PLUS
				{ $$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_QUESTION, 1, $1); }
				;
				
reprange:
				elementary_re T_LBRACE T_INTEGER T_COMMA T_INTEGER T_RBRACE
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					if ( $3 > $5 )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "ripetizioni invertite: %d > %d.\n", $3, $5);
						yyerror(&@5, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					val1.iVal = $3;
					val2.iVal = $5;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_INTEGER T_COMMA T_INTEGER T_RBRACE T_QUESTION
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					if ( $3 > $5 )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "ripetizioni invertite: %d > %d.\n", $3, $5);
						yyerror(&@5, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					val1.iVal = $3;
					val2.iVal = $5;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_INTEGER T_COMMA T_INTEGER T_RBRACE T_PLUS
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					if ( $3 > $5 )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "ripetizioni invertite: %d > %d.\n", $3, $5);
						yyerror(&@5, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					val1.iVal = $3;
					val2.iVal = $5;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_INTEGER T_RBRACE
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $3;
					val2.iVal = $3;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_INTEGER T_RBRACE T_QUESTION
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $3;
					val2.iVal = $3;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_INTEGER T_RBRACE T_PLUS
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $3;
					val2.iVal = $3;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_COMMA T_INTEGER T_RBRACE
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = 0;
					val2.iVal = $4;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_COMMA T_INTEGER T_RBRACE T_QUESTION
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = 0;
					val2.iVal = $4;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_COMMA T_INTEGER T_RBRACE T_PLUS
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = 0;
					val2.iVal = $4;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_INTEGER T_COMMA T_RBRACE
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $3;
					val2.iVal = -1;	/* senza limite */
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_INTEGER T_COMMA T_RBRACE T_QUESTION
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $3;
					val2.iVal = -1;	/* senza limite */
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_REPRANGE, 3, p1, p2, $1);
				}
				| elementary_re T_LBRACE T_INTEGER T_COMMA T_RBRACE T_PLUS
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $3;
					val2.iVal = -1;	/* senza limite */
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_REPRANGE, 3, p1, p2, $1);
				}
				;				
					
elementary_re:
				group {$$ = $1;}
				| any {$$ = $1;}
				| unicode_any {$$ = $1;}
				| unicode_prop {$$ = $1;}
				| unicode_prop_neg {$$ = $1;}
				| backref {$$ = $1;}
				| char {$$ = $1;}
				| nul {$$ = $1;}
				| octal {$$ = $1;}
				| hex {$$ = $1;}
				| unicode {$$ = $1;}
				| set {$$ = $1;}
				| T_RECURSE
				{
					Valore val;
					if ( $1 > *countGroups )
						frAddGroup(&yyget_extra(scanner)->fwdRefs, $1, @1.first_line, @1.first_column, @1.last_column);
					val.iVal = $1;
					$$ = con(&yyget_extra(scanner)->arena, AST_RECURSE, val);
					if ( $$ ) $$->groupId = $1;
				}
				| conditional {$$ = $1;}
				| T_REL_RECURSE
				{
					Valore val;
					int target;
					if ( $1 < 0 )
					{
						if ( -$1 > *countGroups )
						{
							char szError[1024];
							snprintf(szError, sizeof(szError), "chiamata a gruppo: riferimento relativo %d non valido. I gruppi precedenti sono %d.\n", $1, *countGroups);
							yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
							YYABORT;
						}
						target = *countGroups + $1 + 1;
					}
					else
					{
						target = ($1 > INT_MAX - *countGroups) ? INT_MAX : *countGroups + $1;
						frAddGroup(&yyget_extra(scanner)->fwdRefs, target, @1.first_line, @1.first_column, @1.last_column);
					}
					val.iVal = $1;
					$$ = con(&yyget_extra(scanner)->arena, AST_REL_RECURSE, val);
					if ( $$ ) $$->groupId = target;
				}
				| T_NEWLINE_SEQ
				{
					Valore val;
					val.cVal = 'R';
					$$ = con(&yyget_extra(scanner)->arena, AST_NEWLINE_SEQ, val);
				}
				| T_NON_NEWLINE
				{
					Valore val;
					val.cVal = 'N';
					$$ = con(&yyget_extra(scanner)->arena, AST_NON_NEWLINE, val);
				}
				| T_NAMED_RECURSE
				{
					HashTable *pDati = NULL;
					HashTable **ht = yyget_extra(scanner)->pHT_NamedGroups;
					if ( (!ht || htFind(ht, $1, &pDati) == -1) &&
						 !frAddName(&yyget_extra(scanner)->fwdRefs, $1, @1.first_line, @1.first_column, @1.last_column) )
					{
						yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n");
						free($1);
						YYABORT;
					}
					$$ = conStr(&yyget_extra(scanner)->arena, AST_NAMED_RECURSE, $1);
				}

group:
				T_LPAREN
				{
					(*countGroups)++;
					if ( !push_frame_id(yyget_extra(scanner), 0, 0, *countGroups) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					int gid = top_frame_group_id(yyget_extra(scanner));
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_GROUP, 1, $3);
					if ( $$ ) $$->groupId = gid;
				}
				| T_OPEN_NONCAP_GROUP
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_NONCAP_GROUP, 1, $3);
				}
				| T_OPEN_NAMED_GROUP
				{
					MyLexParam *pParam = yyget_extra(scanner);
					char szError[1024];
					(*countGroups)++;
					if ( !register_named_group(pParam, $1, *countGroups, szError, sizeof(szError)) )
					{
						yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					if ( !push_frame_id(pParam, 0, 0, *countGroups) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					nodeType *pName;
					int gid = top_frame_group_id(yyget_extra(scanner));
					pop_frame(yyget_extra(scanner), countGroups);
					pName = conStr(&yyget_extra(scanner)->arena, AST_GROUP_NAME, $1);
					$$ = opr(&yyget_extra(scanner)->arena, AST_NAMED_GROUP, 2, pName, $3);
					if ( $$ ) $$->groupId = gid;
				}
				| T_OPEN_FLAGS_GROUP
				{
					MyLexParam *pParam = yyget_extra(scanner);
					if ( !push_frame(pParam, 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					apply_dupnames_flag(&pParam->dupNames, $1);
				}
				re T_RPAREN
				{
					nodeType *pFlags;
					pop_frame(yyget_extra(scanner), countGroups);
					pFlags = conStr(&yyget_extra(scanner)->arena, AST_INLINE_FLAGS, $1);
					$$ = opr(&yyget_extra(scanner)->arena, AST_FLAGS_GROUP, 2, pFlags, $3);
				}
				| T_OPEN_ATOMIC_GROUP
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_ATOMIC_GROUP, 1, $3);
				}
				| T_OPEN_BRANCH_RESET_GROUP
				{
					if ( !push_frame(yyget_extra(scanner), 1, *countGroups) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_BRANCH_RESET_GROUP, 1, $3);
				}
				;
				
any:
				T_ANY
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANY, val);
				}				
				;
				
unicode_any:
				T_UNICODE_ANY
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_ANY, val);
				}				
				;
				
unicode_prop:
				T_UNICODE_START T_UNICODE_PROP_ID
				{
					Valore val;
					val.iVal = $2;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_UNICODE_START T_UNICODE_SCRIPT
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_SCRIPT, $2);
				}
				| T_UNICODE_START T_UNICODE_BLOCK
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_BLOCK, $2);
				}																
				| T_UNICODE_START T_UNICODE_SCRIPT_NEG
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_SCRIPT_NEG, $2);
				}
				| T_UNICODE_START T_UNICODE_BLOCK_NEG
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_BLOCK_NEG, $2);
				}
				| T_UNICODE_START T_UNICODE_INVALID
				{
					char szError[1024];
					snprintf(szError, sizeof(szError), "riferimento a carattere unicode '%s' non valido.\n", $2);
					yyerror(&@2, scanner, pTree, szInput, countGroups, szError);
					free($2);
					$$ = NULL;
					YYABORT;
				}								
				;				

unicode_prop_neg:
				T_UNICODE_START_NEG T_UNICODE_PROP_ID
				{
					Valore val;
					val.iVal = $2;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_UNICODE_START_NEG T_UNICODE_SCRIPT_NEG
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_SCRIPT_NEG, $2);
				}
				| T_UNICODE_START_NEG T_UNICODE_BLOCK_NEG
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_BLOCK_NEG, $2);
				}																			
				| T_UNICODE_START_NEG T_UNICODE_SCRIPT
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_SCRIPT, $2);
				}
				| T_UNICODE_START_NEG T_UNICODE_BLOCK
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_BLOCK, $2);
				}
				| T_UNICODE_START_NEG T_UNICODE_INVALID
				{
					char szError[1024];
					snprintf(szError, sizeof(szError), "riferimento a carattere unicode '%s' non valido.\n", $2);
					yyerror(&@2, scanner, pTree, szInput, countGroups, szError);
					free($2);
					$$ = NULL;
					YYABORT;
				}					
				;				
				
backref:
				T_BACKREF
				{
					Valore val;
					int firstDigit = $1;
					val.iVal = $1;
					while ( firstDigit >= 10 )
						firstDigit /= 10;
					/*
					 * Da \10 in poi, se i gruppi precedenti non bastano, PCRE legge un
					 * codice ottale (a meno che la prima cifra sia 8 o 9).
					 */
					if ( $1 >= 10 && $1 > *countGroups && firstDigit < 8 )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "backreference: \\%d non e' un riferimento valido, perche' i gruppi precedenti sono soltanto %d e PCRE lo leggerebbe come codice ottale. Per un riferimento in avanti usa \\g{%d}.\n", $1, *countGroups, $1);
						yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
						$$ = NULL;
						YYABORT;
					}
					if ($1 > *countGroups )
						frAddGroup(&yyget_extra(scanner)->fwdRefs, $1, @1.first_line, @1.first_column, @1.last_column);
					$$ = con(&yyget_extra(scanner)->arena, AST_BACKREF, val);
					if ( $$ ) $$->groupId = $1;
				}
				| T_G_BACKREF
				{
					Valore val;
					val.iVal = $1;
					if ($1 > *countGroups )
						frAddGroup(&yyget_extra(scanner)->fwdRefs, $1, @1.first_line, @1.first_column, @1.last_column);
					$$ = con(&yyget_extra(scanner)->arena, AST_BACKREF, val);
					if ( $$ ) $$->groupId = $1;
				}
				| T_REL_BACKREF
				{
					Valore offset, target;
					nodeType *pOffset;
					offset.iVal = $1;
					if ( $1 < 0 )
					{
						/* -1 e' l'ultimo gruppo aperto fin qui */
						if ( -$1 > *countGroups )
						{
							char szError[1024];
							snprintf(szError, sizeof(szError), "backreference: riferimento relativo %d non valido. I gruppi precedenti sono %d.\n", $1, *countGroups);
							yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
							$$ = NULL;
							YYABORT;
						}
						target.iVal = *countGroups + $1 + 1;
					}
					else
					{
						/* +1 e' il prossimo gruppo che verra' aperto */
						target.iVal = ($1 > INT_MAX - *countGroups) ? INT_MAX : *countGroups + $1;
						frAddGroup(&yyget_extra(scanner)->fwdRefs, target.iVal, @1.first_line, @1.first_column, @1.last_column);
					}
					pOffset = con(&yyget_extra(scanner)->arena, AST_INTEGER, offset);
					$$ = opr(&yyget_extra(scanner)->arena, AST_REL_BACKREF, 2, pOffset, con(&yyget_extra(scanner)->arena, AST_INTEGER, target));
					if ( $$ ) $$->groupId = target.iVal;
				}
				| T_NAMED_BACKREF
				{
					HashTable *pDati = NULL;
					HashTable **ht = yyget_extra(scanner)->pHT_NamedGroups;
					if ( (!ht || htFind(ht, $1, &pDati) == -1) &&
						 !frAddName(&yyget_extra(scanner)->fwdRefs, $1, @1.first_line, @1.first_column, @1.last_column) )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "memoria insufficiente.\n");
						yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
						free($1);
						$$ = NULL;
						YYABORT;
					}
					$$ = conStr(&yyget_extra(scanner)->arena, AST_NAMED_BACKREF, $1);
				}				
				;
								
char:
				T_CHAR
				{
					Valore val;
					memcpy(val.utf8Val, $1, sizeof(val.utf8Val));
					$$ = con(&yyget_extra(scanner)->arena, AST_CHAR, val);
				}
				| T_SPECIAL
				{
					Valore val;
					val.cVal = $1;
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}

				| T_POSIX_UNKNOWN
				{					
					char szError[1024];
					snprintf(szError, sizeof(szError), "classe di caratteri posix '%s' non valida.\n", $1);
					yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
					free($1);
					$$ = NULL;
					YYABORT;
				}								
				| T_POSIX_OUT
				{					
					char szError[1024];
					snprintf(szError, sizeof(szError), "classe di caratteri posix '%s' non valida al di fuori di [].\n", $1);
					yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
					free($1);
					$$ = NULL;
					YYABORT;
				}
				| T_ESCAPE_UNKNOWN
				{
					char szError[1024];
					snprintf(szError, sizeof(szError), "sequenza di escape '\\%c' non supportata.\n", $1);
					yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
					$$ = NULL;
					YYABORT;
				}
				| T_CONTROL_CHAR
				{
					Valore val;
					val.cVal = $1;
					$$ = con(&yyget_extra(scanner)->arena, AST_CONTROL_CHAR, val);
				}							
				;
				
nul:
				T_NUL
				{
					Valore val;
					val.cVal = $1;
					$$ = con(&yyget_extra(scanner)->arena, AST_NUL, val);
				}
				;
				
octal:
				T_OCTAL
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_OCTAL, $1);
				}
				| T_OCTAL_BRACE
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_OCTAL_BRACE, $1);
				}
				;
				
hex:
				T_HEX
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_HEX, $1);
				}
				;
				
unicode:
				T_UNICODE
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE, $1);
				}
				;
								
set:
				positive_set {$$ = $1;}
				| negative_set {$$ = $1;}
				;
				
positive_set:
				T_BEGIN_POS_SET set_items T_END_SET
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSITIVE_SET, 1, $2);
				}
				;
				
negative_set:
				T_BEGIN_NEG_SET set_items T_END_SET
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_NEGATIVE_SET, 1, $2);
				}
				;
				
set_items:
				set_item { $$ = $1; }
				| set_items set_item { $$ = opr(&yyget_extra(scanner)->arena, AST_SET_ITEMS, 2, $1, $2); }
				;
				
range_endpoint:
				char {$$ = $1;}
				| octal {$$ = $1;}
				| hex {$$ = $1;}
				| unicode {$$ = $1;}
				| nul {$$ = $1;}
				;

posix_char:
				T_POSIX_ALNUM { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_ALNUM, val); }
				| T_POSIX_ALPHA { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_ALPHA, val); }
				| T_POSIX_ASCII { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_ASCII, val); }
				| T_POSIX_BLANK { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_BLANK, val); }
				| T_POSIX_CNTRL { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_CNTRL, val); }
				| T_POSIX_DIGIT { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_DIGIT, val); }
				| T_POSIX_GRAPH { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_GRAPH, val); }
				| T_POSIX_LOWER { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_LOWER, val); }
				| T_POSIX_PRINT { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_PRINT, val); }
				| T_POSIX_PUNCT { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_PUNCT, val); }
				| T_POSIX_SPACE { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_SPACE, val); }
				| T_POSIX_UPPER { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_UPPER, val); }
				| T_POSIX_WORD { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_WORD, val); }
				| T_POSIX_XDIGIT { Valore val; val.cVal = $1; $$ = con(&yyget_extra(scanner)->arena, AST_POSIX_XDIGIT, val); }
				;

cond_head:
				T_OPEN_COND_NUM
				{
					Valore val;
					if ( $1 > *countGroups )
						frAddGroup(&yyget_extra(scanner)->fwdRefs, $1, @1.first_line, @1.first_column, @1.last_column);
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					val.iVal = $1;
					$$ = con(&yyget_extra(scanner)->arena, AST_COND_GROUP_NUM, val);
					if ( $$ ) $$->groupId = $1;
				}
				| T_OPEN_COND_REL
				{
					Valore val;
					int target;
					if ( $1 < 0 )
					{
						if ( -$1 > *countGroups )
						{
							char szError[1024];
							snprintf(szError, sizeof(szError), "condizione: riferimento relativo %d non valido. I gruppi precedenti sono %d.\n", $1, *countGroups);
							yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
							YYABORT;
						}
						target = *countGroups + $1 + 1;
					}
					else
					{
						target = ($1 > INT_MAX - *countGroups) ? INT_MAX : *countGroups + $1;
						frAddGroup(&yyget_extra(scanner)->fwdRefs, target, @1.first_line, @1.first_column, @1.last_column);
					}
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					val.iVal = $1;
					$$ = con(&yyget_extra(scanner)->arena, AST_COND_GROUP_REL, val);
					if ( $$ ) $$->groupId = target;
				}
				| T_OPEN_COND_NAME
				{
					HashTable *pDati = NULL;
					HashTable **ht = yyget_extra(scanner)->pHT_NamedGroups;
					int rGroup = parse_cond_r_group($1);
					if ( (!ht || htFind(ht, $1, &pDati) == -1) &&
						 !(rGroup > 0 && rGroup <= *countGroups) &&
						 !frAddNameOrGroup(&yyget_extra(scanner)->fwdRefs, $1, rGroup, @1.first_line, @1.first_column, @1.last_column) )
					{
						yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n");
						free($1);
						YYABORT;
					}
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); free($1); YYABORT; }
					$$ = conStr(&yyget_extra(scanner)->arena, AST_COND_GROUP_NAME, $1);
				}
				| T_OPEN_COND_QUOTED_NAME
				{
					HashTable *pDati = NULL;
					HashTable **ht = yyget_extra(scanner)->pHT_NamedGroups;
					if ( (!ht || htFind(ht, $1, &pDati) == -1) &&
						 !frAddName(&yyget_extra(scanner)->fwdRefs, $1, @1.first_line, @1.first_column, @1.last_column) )
					{
						yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n");
						free($1);
						YYABORT;
					}
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); free($1); YYABORT; }
					$$ = conStr(&yyget_extra(scanner)->arena, AST_COND_GROUP_NAME, $1);
				}
				| T_OPEN_COND_RECURSE
				{
					Valore val;
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					val.iVal = 0;
					$$ = con(&yyget_extra(scanner)->arena, AST_COND_RECURSE, val);
				}
				| T_OPEN_COND_NAMED_RECURSE
				{
					HashTable *pDati = NULL;
					HashTable **ht = yyget_extra(scanner)->pHT_NamedGroups;
					if ( (!ht || htFind(ht, $1, &pDati) == -1) &&
						 !frAddName(&yyget_extra(scanner)->fwdRefs, $1, @1.first_line, @1.first_column, @1.last_column) )
					{
						yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n");
						free($1);
						YYABORT;
					}
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); free($1); YYABORT; }
					$$ = conStr(&yyget_extra(scanner)->arena, AST_COND_NAMED_RECURSE, $1);
				}
				| T_OPEN_COND_DEFINE
				{
					Valore val;
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					val.iVal = 0;
					$$ = con(&yyget_extra(scanner)->arena, AST_COND_DEFINE, val);
				}
				| T_OPEN_COND_POS_LA
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSITIVE_LOOKAHEAD, 1, $3);
				}
				| T_OPEN_COND_NEG_LA
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_NEGATIVE_LOOKAHEAD, 1, $3);
				}
				| T_OPEN_COND_POS_LB
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSITIVE_LOOKBEHIND, 1, $3);
				}
				| T_OPEN_COND_NEG_LB
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_NEGATIVE_LOOKBEHIND, 1, $3);
				}
				;

conditional:
				cond_head branch T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_CONDITIONAL, 2, $1, $2);
				}
				| cond_head branch T_OR branch T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					if ( $1->type == typeCon && $1->type1 == AST_COND_DEFINE )
					{
						yyerror(&@3, scanner, pTree, szInput, countGroups, "condizione DEFINE non ammette un ramo 'altrimenti'.\n");
						YYABORT;
					}
					$$ = opr(&yyget_extra(scanner)->arena, AST_CONDITIONAL, 3, $1, $2, $4);
				}
				;

range_seq:
				range { $$ = $1; }
				| range_seq T_RANGE
				{
					Valore val;
					strcpy(val.utf8Val, "-");
					$$ = opr(&yyget_extra(scanner)->arena, AST_SET_ITEMS, 2, $1, con(&yyget_extra(scanner)->arena, AST_CHAR, val));
				}
				;

posix_seq:
				posix_char { $$ = $1; }
				| posix_seq T_RANGE
				{
					Valore val;
					strcpy(val.utf8Val, "-");
					$$ = opr(&yyget_extra(scanner)->arena, AST_SET_ITEMS, 2, $1, con(&yyget_extra(scanner)->arena, AST_CHAR, val));
				}
				;

set_item:
				range_seq {$$ = $1;}
				| posix_seq {$$ = $1;}
				| range_endpoint {$$ = $1;}
				| any {$$ = $1;}
				| unicode_any {$$ = $1;}
				| unicode_prop {$$ = $1;}
				| unicode_prop_neg {$$ = $1;}
				;

range:
				range_endpoint T_RANGE range_endpoint
				{
					uint32_t cp1 = 0, cp2 = 0;
					if ( !node_codepoint($1, &cp1) || !node_codepoint($3, &cp2) )
					{
						yyerror(&@2, scanner, pTree, szInput, countGroups, "range non valido con classe di caratteri.\n");
						YYABORT;
					}
					if ( cp1 > cp2 )
					{
						char szError[1024];
						if ( $1->type1 == AST_CHAR && $3->type1 == AST_CHAR )
							snprintf(szError, sizeof(szError), "range invertito: '%s' > '%s'.\n",
									$1->u.con.value.utf8Val, $3->u.con.value.utf8Val);
						else
							snprintf(szError, sizeof(szError), "range invertito: U+%04X > U+%04X.\n",
									cp1, cp2);
						yyerror(&@2, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $1, $3);
				}
				| unicode_prop T_RANGE unicode_prop
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $1, $3);
				}
				| unicode_prop T_RANGE range_endpoint
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $1, $3);
				}
				| range_endpoint T_RANGE unicode_prop
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $1, $3);
				}
				| unicode_prop_neg T_RANGE unicode_prop_neg
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $1, $3);
				}
				| unicode_prop_neg T_RANGE range_endpoint
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $1, $3);
				}
				| range_endpoint T_RANGE unicode_prop_neg
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $1, $3);
				}
				;
				
%%

void yyerror(YYLTYPE *locp, void *scanner, nodeType **pTree, char const *szInput, int *countGroups, char const *msg)
{
	MyLexParam *pParam;

	UNUSED(pTree);
	UNUSED(szInput);
	UNUSED(countGroups);

	if ( !scanner )
		return;
	pParam = yyget_extra(scanner);
	if ( pParam && pParam->pError && !pParam->pError->hasError )
	{
		pParam->pError->hasError = 1;
		pParam->pError->line = locp ? locp->first_line : 1;
		pParam->pError->firstColumn = locp ? locp->first_column : 0;
		pParam->pError->lastColumn = locp ? locp->last_column : 0;
		snprintf(pParam->pError->message, sizeof(pParam->pError->message), "%s", msg ? msg : "errore di sintassi.");
	}
}
