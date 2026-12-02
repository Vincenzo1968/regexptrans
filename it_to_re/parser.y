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
#include <stdarg.h>
#include <errno.h>
#include "ast.h"
#include "parser.h"
#include "lexer.h"

int yylex(YYSTYPE * yylval_param, YYLTYPE * yylloc_param, yyscan_t yyscanner);
void yyerror(YYLTYPE *locp, void *scanner, nodeType **pTree, char const *szInput, int *countGroups, char const *msg);

static int push_frame(MyLexParam *p, int isBranchReset, int curGroups)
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
	p->flagsDepth++;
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
	if ( !pParam->groupNames[groupNum] )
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

static int is_valid_flags(const char *s)
{
	int i = 0;
	int seen_dash = 0;
	int before_dash = 0;
	int after_dash = 0;
	if ( !s || !s[0] )
		return 0;
	while ( s[i] )
	{
		char c = s[i];
		if ( c == '-' )
		{
			if ( seen_dash )
				return 0;
			seen_dash = 1;
		}
		else if ( c == 'i' || c == 'm' || c == 's' || c == 'x' || c == 'U' || c == 'J' )
		{
			if ( seen_dash )
				after_dash++;
			else
				before_dash++;
		}
		else
		{
			return 0;
		}
		i++;
	}
	if ( seen_dash && after_dash == 0 )
		return 0;
	return (before_dash + after_dash) > 0;
}

/*
 * Compone il verbo di backtracking nella forma "VERBO" o "VERBO:nome" (name puo'
 * essere NULL). Restituisce la stringa (da liberare) oppure NULL se non e' valido.
 */
static char *build_backtrack_verb(const char *verb, const char *name)
{
	static const char *verbs[] = { "ACCEPT", "FAIL", "F", "COMMIT", "PRUNE", "SKIP", "THEN", "MARK" };
	int bFound = 0;
	char *result;
	size_t i;

	for ( i = 0; i < sizeof(verbs) / sizeof(verbs[0]); i++ )
	{
		if ( strcmp(verb, verbs[i]) == 0 )
			bFound = 1;
	}

	/* MARK richiede un nome; un nome non puo' essere vuoto ne' contenere ")" */
	if ( !bFound || (!name && strcmp(verb, "MARK") == 0) ||
		 (name && (!name[0] || strchr(name, ')') || strlen(name) > 255)) )
		return NULL;

	result = (char*)malloc(strlen(verb) + (name ? strlen(name) : 0) + 2);
	if ( result )
		sprintf(result, "%s%s%s", verb, name ? ":" : "", name ? name : "");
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

%token T_KW_OPPURE T_KW_SEGUITO T_KW_PRECEDUTO T_KW_DA T_KW_DEL T_KW_A T_KW_AL T_KW_DI T_KW_ZERO T_KW_O T_KW_PIU T_KW_UNO T_KW_UNA 
%token T_KW_UN T_KW_SE T_KW_E T_KW_SOLO T_KW_NON T_KW_BACKSPACE
%token T_KW_RIPETIZIONI T_KW_ALMENO T_KW_RILUTTANTE T_KW_POSSESSIVO T_KW_UNKNOWN T_KW_CARATTERE T_KW_CARATTERI
%token T_KW_MA T_KW_IL T_KW_MATCH T_KW_RESTITUITO T_KW_SARA T_KW_QUALUNQUE T_KW_COMPRESO T_KW_COMPRESA T_KW_NEL T_KW_INSIEME T_KW_TRA T_KW_NE
%token T_KW_TABULAZIONE T_KW_VERTICALE T_KW_RITORNO T_KW_CAPO T_KW_NUOVA T_KW_LINEA T_KW_AVANZAMENTO T_KW_MODULO
%token T_KW_ALERT T_KW_ESCAPE T_KW_NUMERICO T_KW_QUALSIASI T_KW_SPAZIO T_KW_BIANCO T_KW_CHE T_KW_SIA T_KW_SPAZI T_KW_BIANCHI
%token T_KW_SOTTOLINEATURA T_KW_ALFANUMERICO T_KW_CONFINE T_KW_POSIZIONE T_KW_PAROLA T_KW_TRANNE T_KW_UNICODE T_KW_NULLO T_KW_NELL T_APICE
%token T_KW_OTTALE T_KW_ESADECIMALE T_KW_CORRISPONDENTE T_KW_CODICE T_KW_GRUPPO T_KW_ALFABETICO T_KW_ASCII T_KW_CONTROLLO T_KW_VISIBILE
%token T_KW_MINUSCOLA T_KW_MAIUSCOLA T_KW_MINUSCOLO T_KW_MAIUSCOLO T_KW_STAMPABILE T_KW_PUNTEGGIATURA T_KW_DIVERSO T_KW_LETTERA T_KW_POSIX
%token T_KW_TIPO T_KW_LINGUA T_KW_HA T_KW_VARIANTE T_KW_IN T_KW_ALL T_KW_INIZIO T_KW_ENTRAMBE T_KW_LE T_KW_VARIANTI T_KW_ESISTE 
%token T_KW_SPECIALE T_KW_USATO T_KW_COME T_KW_IDEOGRAMMA T_KW_DESTINATO T_KW_AD T_KW_ESSERE T_KW_COMBINATO T_KW_CON T_KW_ALTRO
%token T_KW_SENZA T_KW_OCCUPARE T_KW_OCCUPA T_KW_ULTERIORE T_KW_RACCHIUDE T_KW_VIENE T_KW_SEPARATORE T_KW_PARAGRAFO T_KW_SIMBOLO T_KW_SIMBOLI
%token T_KW_MATEMATICO T_KW_MATEMATICI T_KW_VALUTA T_KW_COMBINAZIONE T_KW_SONO T_KW_SIANO T_KW_VARIE T_KW_VARI T_KW_SCRIPT 
%token T_KW_IDEOGRAFICI T_KW_NOVE T_KW_CIFRA T_KW_NUMERO T_KW_SIMILE T_KW_APICE T_KW_PEDICE T_KW_LINEETTA T_KW_TRATTINO 
%token T_KW_PARENTESI T_KW_VIRGOLETTE T_KW_APERTA T_KW_CHIUSA T_KW_APERTE T_KW_CHIUSE T_KW_CONNESSIONE T_KW_CITAZIONE 
%token T_KW_INVISIBILI T_KW_CODE T_KW_POINT T_KW_UTILIZZATI T_KW_LATIN1 T_KW_INDICATORE T_KW_FORMATTAZIONE T_KW_RISERVATO T_KW_USO T_KW_PRIVATO
%token T_KW_PER T_KW_SURROGATI T_KW_CODIFICA T_KW_UTF16 T_KW_CUI T_KW_E_VERBO T_KW_STATO T_KW_ASSEGNATO T_KW_NESSUN T_KW_BLOCCO T_KW_ALLA T_KW_APPARTENGA
%token T_KW_VUOTA T_KW_VUOTO T_KW_DELLA T_KW_FINE T_KW_RIFERIMENTO T_KW_OPZIONI
%token T_KW_ASSOLUTO T_KW_ASSOLUTA T_KW_CATTURANTE T_KW_STRINGA
%token T_KW_ALLORA T_KW_ALTRIMENTI T_KW_ATOMICO T_KW_NUMERAZIONE T_KW_CONDIVISA T_KW_VERTICALI T_KW_ORIZZONTALE T_KW_ORIZZONTALI T_KW_SEQUENZA T_KW_BACKTRACKING T_KW_CHIAMATA T_KW_CONDIZIONE T_KW_DEFINE T_KW_ESPRESSIONE T_KW_INTERA T_KW_RELATIVO T_KW_RICORSIONE T_KW_SULL T_KW_NOME
%token <iValue> T_REL_INTEGER

%token T_LPAREN T_RPAREN T_BEGIN_NEG_SET T_BEGIN_POS_SET T_END_SET T_COMMA T_COLON T_DIV
%token <utf8Value> T_CHAR
%token <iValue> T_INTEGER
%token <strValue> T_STRING T_OCTAL_STR T_OCTAL_BRACE_STR T_HEX T_UNICODE_SCRIPT T_UNICODE_BLOCK

/*
%token T_OPEN_POSITIVE_LOOKAHEAD T_OPEN_NEGATIVE_LOOKAHEAD T_OPEN_POSITIVE_LOOKBEHIND T_OPEN_NEGATIVE_LOOKBEHIND
%token T_KAPPA T_UNICODE_START T_UNICODE_START_NEG
%token <cValue> T_POSIX_ALNUM T_POSIX_ALPHA T_POSIX_ASCII T_POSIX_BLANK T_POSIX_CNTRL T_POSIX_DIGIT T_POSIX_GRAPH
%token <cValue> T_POSIX_LOWER T_POSIX_PRINT T_POSIX_PUNCT T_POSIX_SPACE T_POSIX_UPPER T_POSIX_WORD T_POSIX_XDIGIT
%token <strValue> T_POSIX_UNKNOWN T_POSIX_OUT
*/

%type <nPtr> string char posix_char any unicode_any unicode_prop /*unicode_prop-neg*/ backref nul octal hex unicode
%type <nPtr> goal re branch simple_re concatenation basic_re star plus question reprange inline_flags
%type <nPtr> anchor lookaround group elementary_re set positive_set negative_set set_items set_item range_endpoint range
%type <strValue> group_name
%type <nPtr> conditional cond_head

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
				| re T_KW_OPPURE { on_branch_or(yyget_extra(scanner), countGroups); } branch
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_OR, 2, $1, $4);
				}
				| T_KW_LINEA T_KW_VUOTA
				{
					Valore val;
					val.iVal = 1;
					$$ = con(&yyget_extra(scanner)->arena, AST_VOID_LINE, val);
				}
				| T_KW_ALL T_APICE T_KW_INIZIO T_KW_E T_KW_ALLA T_KW_FINE T_KW_DELLA T_KW_LINEA T_COLON simple_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_BEGIN_END, 1, $10);
				}
				| T_KW_ALL T_APICE T_KW_INIZIO T_KW_DELLA T_KW_LINEA T_COLON simple_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_BEGIN, 1, $7);
				}
				| T_KW_ALLA T_KW_FINE T_KW_DELLA T_KW_LINEA T_COLON simple_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_END, 1, $6);
				}
				;

branch:
				T_KW_VUOTO
				{
					Valore val;
					val.iVal = 0;
					$$ = con(&yyget_extra(scanner)->arena, AST_EMPTY, val);
				}
				| simple_re { $$ = $1; }
				| simple_re T_KW_MA T_KW_IL T_KW_MATCH T_KW_RESTITUITO T_KW_SARA simple_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_KAPPA, 2, $1, $7);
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
				| simple_re T_KW_SEGUITO T_KW_DA basic_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_CONCATENATION, 2, $1, $4);
				}
				;
				
basic_re:		elementary_re {$$ = $1;}
				| star {$$ = $1;}
				| plus {$$ = $1;}
				| question {$$ = $1;}
				| reprange {$$ = $1;}
				| anchor {$$ = $1;}
				| lookaround {$$ = $1;}
				| inline_flags { $$ = $1; }
				;
				
cond_head:
				T_KW_GRUPPO T_KW_RELATIVO T_REL_INTEGER
				{
					Valore val;
					if ( $3 == 0 || ($3 < 0 && -$3 > *countGroups) )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "condizione: riferimento relativo %d non valido. I gruppi precedenti sono %d.\n", $3, *countGroups);
						yyerror(&@3, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					if ( $3 > 0 )
					{
						int target = ($3 > INT_MAX - *countGroups) ? INT_MAX : *countGroups + $3;
						frAddGroup(&yyget_extra(scanner)->fwdRefs, target, @3.first_line, @3.first_column, @3.last_column);
					}
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@3, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					val.iVal = $3;
					$$ = con(&yyget_extra(scanner)->arena, AST_COND_GROUP_REL, val);
				}
				| T_KW_GRUPPO T_INTEGER
				{
					Valore val;
					if ( $2 <= 0 )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "condizione: numero di gruppo %d non valido.\n", $2);
						yyerror(&@2, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					if ( $2 > *countGroups )
						frAddGroup(&yyget_extra(scanner)->fwdRefs, $2, @2.first_line, @2.first_column, @2.last_column);
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@2, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					val.iVal = $2;
					$$ = con(&yyget_extra(scanner)->arena, AST_COND_GROUP_NUM, val);
				}
				| T_KW_GRUPPO group_name
				{
					HashTable *pDati = NULL;
					HashTable **ht = yyget_extra(scanner)->pHT_NamedGroups;
					int rGroup = parse_cond_r_group($2);
					if ( (!ht || htFind(ht, $2, &pDati) == -1) &&
						 !(rGroup > 0 && rGroup <= *countGroups) &&
						 !frAddNameOrGroup(&yyget_extra(scanner)->fwdRefs, $2, rGroup, @2.first_line, @2.first_column, @2.last_column) )
					{
						yyerror(&@2, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n");
						free($2);
						YYABORT;
					}
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@2, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); free($2); YYABORT; }
					$$ = conStr(&yyget_extra(scanner)->arena, AST_COND_GROUP_NAME, $2);
				}
				| T_KW_RICORSIONE
				{
					Valore val;
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					val.iVal = 0;
					$$ = con(&yyget_extra(scanner)->arena, AST_COND_RECURSE, val);
				}
				| T_KW_RICORSIONE T_KW_GRUPPO group_name
				{
					HashTable *pDati = NULL;
					HashTable **ht = yyget_extra(scanner)->pHT_NamedGroups;
					if ( (!ht || htFind(ht, $3, &pDati) == -1) &&
						 !frAddName(&yyget_extra(scanner)->fwdRefs, $3, @3.first_line, @3.first_column, @3.last_column) )
					{
						yyerror(&@3, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n");
						free($3);
						YYABORT;
					}
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@3, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); free($3); YYABORT; }
					$$ = conStr(&yyget_extra(scanner)->arena, AST_COND_NAMED_RECURSE, $3);
				}
				| T_KW_DEFINE
				{
					Valore val;
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					val.iVal = 0;
					$$ = con(&yyget_extra(scanner)->arena, AST_COND_DEFINE, val);
				}
				| lookaround
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					$$ = $1;
				}
				;

conditional:
				T_KW_SE T_KW_CONDIZIONE T_LPAREN cond_head T_RPAREN T_KW_ALLORA T_LPAREN re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_CONDITIONAL, 2, $4, $8);
				}
				| T_KW_SE T_KW_CONDIZIONE T_LPAREN cond_head T_RPAREN T_KW_ALLORA T_LPAREN re T_RPAREN T_KW_ALTRIMENTI T_LPAREN re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					if ( $4->type == typeCon && $4->type1 == AST_COND_DEFINE )
					{
						yyerror(&@10, scanner, pTree, szInput, countGroups, "condizione DEFINE non ammette un ramo 'altrimenti'.\n");
						YYABORT;
					}
					$$ = opr(&yyget_extra(scanner)->arena, AST_CONDITIONAL, 3, $4, $8, $12);
				}
				;

inline_flags:
				T_KW_OPZIONI group_name
				{
					if ( !is_valid_flags($2) )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "opzioni regex non valide '%s'.\n", $2);
						yyerror(&@2, scanner, pTree, szInput, countGroups, szError);
						free($2);
						$$ = NULL;
						YYABORT;
					}
					apply_dupnames_flag(&yyget_extra(scanner)->dupNames, $2);
					$$ = conStr(&yyget_extra(scanner)->arena, AST_INLINE_FLAGS, $2);
				}
				;
				
anchor:
				T_KW_INIZIO T_KW_DELLA T_KW_LINEA
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_BEGIN, val);
				}
				| T_KW_FINE T_KW_DELLA T_KW_LINEA
				{
					Valore val;
					val.cVal = '$';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_END, val);
				}
				| T_KW_INIZIO T_KW_ASSOLUTO T_KW_DELLA T_KW_STRINGA
				{
					Valore val;
					val.cVal = 'A';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_STR_BEGIN, val);
				}
				| T_KW_FINE T_KW_ASSOLUTA T_KW_DELLA T_KW_STRINGA
				{
					Valore val;
					val.cVal = 'z';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_STR_END, val);
				}
				| T_KW_FINE T_KW_DELLA T_KW_STRINGA
				{
					Valore val;
					val.cVal = 'Z';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANCHOR_STR_END_NL, val);
				}
				;
				
lookaround:		T_KW_SE T_KW_E T_KW_SOLO T_KW_SE T_KW_SEGUITO T_KW_DA T_LPAREN
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@7, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSITIVE_LOOKAHEAD, 1, $9);
				}
				| T_KW_SE T_KW_E T_KW_SOLO T_KW_SE T_KW_NON T_KW_SEGUITO T_KW_DA T_LPAREN
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@8, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_NEGATIVE_LOOKAHEAD, 1, $10);
				}
				| T_KW_SE T_KW_E T_KW_SOLO T_KW_SE T_KW_PRECEDUTO T_KW_DA T_LPAREN
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@7, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSITIVE_LOOKBEHIND, 1, $9);
				}
				| T_KW_SE T_KW_E T_KW_SOLO T_KW_SE T_KW_NON T_KW_PRECEDUTO T_KW_DA T_LPAREN
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@8, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_NEGATIVE_LOOKBEHIND, 1, $10);
				}
				;				
			
star:
				T_KW_ZERO T_KW_O T_KW_PIU elementary_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_STAR, 1, $4);
				}
				| T_KW_ZERO T_KW_O T_KW_PIU elementary_re T_KW_RILUTTANTE
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_STAR, 1, $4);
				}
				| T_KW_ZERO T_KW_O T_KW_PIU elementary_re T_KW_POSSESSIVO
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_STAR, 1, $4);
				}				
				;
								
plus:
				T_KW_UNO T_KW_O T_KW_PIU elementary_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_PLUS, 1, $4);
				}
				| T_KW_UNO T_KW_O T_KW_PIU elementary_re T_KW_RILUTTANTE
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_PLUS, 1, $4);
				}
				| T_KW_UNO T_KW_O T_KW_PIU elementary_re T_KW_POSSESSIVO
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_PLUS, 1, $4);
				}				
				;
				
question:
				T_KW_ZERO T_KW_O T_KW_UNO elementary_re
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_QUESTION, 1, $4);
				}
				| T_KW_ZERO T_KW_O T_KW_UNO elementary_re T_KW_RILUTTANTE
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_QUESTION, 1, $4);
				}
				| T_KW_ZERO T_KW_O T_KW_UNO elementary_re T_KW_POSSESSIVO
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_QUESTION, 1, $4);
				}								
				;
				
reprange:
				T_INTEGER T_KW_A T_INTEGER T_KW_RIPETIZIONI T_KW_DI elementary_re
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $1;
					val2.iVal = $3;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_REPRANGE, 3, p1, p2, $6);
				}
				| T_INTEGER T_KW_A T_INTEGER T_KW_RIPETIZIONI T_KW_DI elementary_re T_KW_RILUTTANTE
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $1;
					val2.iVal = $3;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_REPRANGE, 3, p1, p2, $6);
				}
				| T_INTEGER T_KW_A T_INTEGER T_KW_RIPETIZIONI T_KW_DI elementary_re T_KW_POSSESSIVO
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $1;
					val2.iVal = $3;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_REPRANGE, 3, p1, p2, $6);
				}
				| T_INTEGER T_KW_RIPETIZIONI T_KW_DI elementary_re
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $1;
					val2.iVal = $1;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_REPRANGE, 3, p1, p2, $4);
				}
				| T_INTEGER T_KW_RIPETIZIONI T_KW_DI elementary_re T_KW_RILUTTANTE
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $1;
					val2.iVal = $1;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_REPRANGE, 3, p1, p2, $4);
				}
				| T_INTEGER T_KW_RIPETIZIONI T_KW_DI elementary_re T_KW_POSSESSIVO
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $1;
					val2.iVal = $1;
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_REPRANGE, 3, p1, p2, $4);
				}
				| T_KW_ALMENO T_INTEGER T_KW_RIPETIZIONI T_KW_DI elementary_re
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $2;
					val2.iVal = -1;	/* senza limite */
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_REPRANGE, 3, p1, p2, $5);
				}
				| T_KW_ALMENO T_INTEGER T_KW_RIPETIZIONI T_KW_DI elementary_re T_KW_RILUTTANTE
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $2;
					val2.iVal = -1;	/* senza limite */
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_LAZY_REPRANGE, 3, p1, p2, $5);
				}
				| T_KW_ALMENO T_INTEGER T_KW_RIPETIZIONI T_KW_DI elementary_re T_KW_POSSESSIVO
				{
					Valore val1, val2;
					nodeType *p1, *p2;
					val1.iVal = $2;
					val2.iVal = -1;	/* senza limite */
					p1 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val1);
					p2 = con(&yyget_extra(scanner)->arena, AST_INTEGER, val2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSSESSIVE_REPRANGE, 3, p1, p2, $5);
				}
				;				
					
elementary_re:
				group {$$ = $1;}
				| string {$$ = $1;}
				| any {$$ = $1;}
				| unicode_any {$$ = $1;}
				| unicode_prop {$$ = $1;}
				/* | unicode_prop_neg {$$ = $1;} */
				| backref {$$ = $1;}
				| char {$$ = $1;}
				| nul {$$ = $1;}
				| octal {$$ = $1;}
				| hex {$$ = $1;}
				| unicode {$$ = $1;}
				| set {$$ = $1;}
				| conditional {$$ = $1;}
				| T_KW_RICORSIONE T_KW_SULL T_APICE T_KW_INTERA T_KW_ESPRESSIONE
				{
					Valore val;
					val.iVal = 0;
					$$ = con(&yyget_extra(scanner)->arena, AST_RECURSE, val);
				}
				| T_KW_UNA T_KW_SEQUENZA T_KW_DI T_KW_NUOVA T_KW_LINEA
				{
					Valore val;
					val.cVal = 'R';
					$$ = con(&yyget_extra(scanner)->arena, AST_NEWLINE_SEQ, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DIVERSO T_KW_DA T_KW_NUOVA T_KW_LINEA
				{
					Valore val;
					val.cVal = 'N';
					$$ = con(&yyget_extra(scanner)->arena, AST_NON_NEWLINE, val);
				}
				| T_KW_CHIAMATA T_KW_A T_KW_GRUPPO T_INTEGER
				{
					Valore val;
					if ( $4 > *countGroups )
						frAddGroup(&yyget_extra(scanner)->fwdRefs, $4, @4.first_line, @4.first_column, @4.last_column);
					val.iVal = $4;
					$$ = con(&yyget_extra(scanner)->arena, AST_RECURSE, val);
				}
				| T_KW_CHIAMATA T_KW_A T_KW_GRUPPO T_KW_RELATIVO T_REL_INTEGER
				{
					Valore val;
					if ( $5 == 0 || ($5 < 0 && -$5 > *countGroups) )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "chiamata a gruppo: riferimento relativo %d non valido. I gruppi precedenti sono %d.\n", $5, *countGroups);
						yyerror(&@5, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					if ( $5 > 0 )
					{
						int target = ($5 > INT_MAX - *countGroups) ? INT_MAX : *countGroups + $5;
						frAddGroup(&yyget_extra(scanner)->fwdRefs, target, @5.first_line, @5.first_column, @5.last_column);
					}
					val.iVal = $5;
					$$ = con(&yyget_extra(scanner)->arena, AST_REL_RECURSE, val);
				}
				| T_KW_CHIAMATA T_KW_A T_KW_GRUPPO group_name
				{
					HashTable *pDati = NULL;
					HashTable **ht = yyget_extra(scanner)->pHT_NamedGroups;
					if ( (!ht || htFind(ht, $4, &pDati) == -1) &&
						 !frAddName(&yyget_extra(scanner)->fwdRefs, $4, @4.first_line, @4.first_column, @4.last_column) )
					{
						yyerror(&@4, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n");
						free($4);
						YYABORT;
					}
					$$ = conStr(&yyget_extra(scanner)->arena, AST_NAMED_RECURSE, $4);
				}
				| T_KW_CONTROLLO T_KW_BACKTRACKING group_name
				{
					Valore val;
					val.strVal = build_backtrack_verb($3, NULL);
					if ( !val.strVal )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "verbo di controllo backtracking '%s' non valido.\n", $3);
						yyerror(&@3, scanner, pTree, szInput, countGroups, szError);
						free($3);
						$$ = NULL;
						YYABORT;
					}
					free($3);
					$$ = conStr(&yyget_extra(scanner)->arena, AST_BACKTRACK_VERB, val.strVal);
				}
				| T_KW_CONTROLLO T_KW_BACKTRACKING group_name T_KW_CON T_KW_NOME group_name
				{
					Valore val;
					val.strVal = build_backtrack_verb($3, $6);
					if ( !val.strVal )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "verbo di controllo backtracking '%s' non valido.\n", $3);
						yyerror(&@3, scanner, pTree, szInput, countGroups, szError);
						free($3);
						free($6);
						$$ = NULL;
						YYABORT;
					}
					free($3);
					free($6);
					$$ = conStr(&yyget_extra(scanner)->arena, AST_BACKTRACK_VERB, val.strVal);
				}
				;

group:
				T_LPAREN
				{
					(*countGroups)++;
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@1, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_GROUP, 1, $3);
				}
				| T_KW_GRUPPO T_KW_NON T_KW_CATTURANTE T_LPAREN
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@4, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_NONCAP_GROUP, 1, $6);
				}
				| T_KW_GRUPPO group_name T_LPAREN
				{
					MyLexParam *pParam = yyget_extra(scanner);
					char szError[1024];
					(*countGroups)++;
					if ( !register_named_group(pParam, $2, *countGroups, szError, sizeof(szError)) )
					{
						yyerror(&@2, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					if ( !push_frame(pParam, 0, 0) )
					{ yyerror(&@3, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					nodeType *pName;
					pop_frame(yyget_extra(scanner), countGroups);
					pName = conStr(&yyget_extra(scanner)->arena, AST_GROUP_NAME, $2);
					$$ = opr(&yyget_extra(scanner)->arena, AST_NAMED_GROUP, 2, pName, $5);
				}
				| T_KW_GRUPPO T_KW_CON T_KW_OPZIONI group_name T_LPAREN
				{
					MyLexParam *pParam = yyget_extra(scanner);
					if ( !is_valid_flags($4) )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "opzioni regex non valide '%s'.\n", $4);
						yyerror(&@4, scanner, pTree, szInput, countGroups, szError);
						YYABORT;
					}
					if ( !push_frame(pParam, 0, 0) )
					{ yyerror(&@5, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
					apply_dupnames_flag(&pParam->dupNames, $4);
				}
				re T_RPAREN
				{
					nodeType *pFlags;
					pop_frame(yyget_extra(scanner), countGroups);
					pFlags = conStr(&yyget_extra(scanner)->arena, AST_INLINE_FLAGS, $4);
					$$ = opr(&yyget_extra(scanner)->arena, AST_FLAGS_GROUP, 2, pFlags, $7);
				}
				| T_KW_GRUPPO T_KW_ATOMICO T_LPAREN
				{
					if ( !push_frame(yyget_extra(scanner), 0, 0) )
					{ yyerror(&@3, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_ATOMIC_GROUP, 1, $5);
				}
				| T_KW_GRUPPO T_KW_CON T_KW_NUMERAZIONE T_KW_CONDIVISA T_LPAREN
				{
					if ( !push_frame(yyget_extra(scanner), 1, *countGroups) )
					{ yyerror(&@5, scanner, pTree, szInput, countGroups, "memoria insufficiente.\n"); YYABORT; }
				}
				re T_RPAREN
				{
					pop_frame(yyget_extra(scanner), countGroups);
					$$ = opr(&yyget_extra(scanner)->arena, AST_BRANCH_RESET_GROUP, 1, $7);
				}
				;

group_name:
				T_STRING { $$ = $1; }
				| T_CHAR
				{
					$$ = (char*)malloc(strlen($1) + 1);
					strcpy($$, $1);
				}
				;
												
string:			T_STRING
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_STRING, $1);
				}				
				;

any:
				T_KW_QUALUNQUE T_KW_CARATTERE T_KW_TRANNE T_KW_NUOVA T_KW_LINEA
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_ANY, val);
				}				
				;

unicode_any:
				T_KW_QUALUNQUE T_KW_CARATTERE T_KW_UNICODE
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_ANY, val);
				}				
				;

unicode_prop:	
				T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_LETTERA T_KW_DI T_KW_QUALSIASI T_KW_LINGUA
				{
					Valore val;
					val.iVal = UPROP_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_LETTERA T_KW_DI T_KW_QUALSIASI T_KW_LINGUA
				{
					Valore val;
					val.iVal = -UPROP_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UNA T_KW_LETTERA T_KW_MINUSCOLA T_KW_CHE T_KW_HA T_KW_UNA T_KW_VARIANTE T_KW_IN T_KW_MAIUSCOLO
				{
					Valore val;
					val.iVal = UPROP_Lowercase_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UNA T_KW_LETTERA T_KW_MINUSCOLA T_KW_CHE T_KW_HA T_KW_UNA T_KW_VARIANTE T_KW_IN T_KW_MAIUSCOLO
				{
					Valore val;
					val.iVal = -UPROP_Lowercase_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}												
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UNA T_KW_LETTERA T_KW_MAIUSCOLA T_KW_CHE T_KW_HA T_KW_UNA T_KW_VARIANTE T_KW_IN T_KW_MINUSCOLO
				{
					Valore val;
					val.iVal = UPROP_Uppercase_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UNA T_KW_LETTERA T_KW_MAIUSCOLA T_KW_CHE T_KW_HA T_KW_UNA T_KW_VARIANTE T_KW_IN T_KW_MINUSCOLO
				{
					Valore val;
					val.iVal = -UPROP_Uppercase_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UNA T_KW_LETTERA T_KW_MAIUSCOLA T_KW_ALL T_APICE T_KW_INIZIO T_KW_DI T_KW_UNA T_KW_PAROLA
				{
					Valore val;
					val.iVal = UPROP_Titlecase_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UNA T_KW_LETTERA T_KW_MAIUSCOLA T_KW_ALL T_APICE T_KW_INIZIO T_KW_DI T_KW_UNA T_KW_PAROLA
				{
					Valore val;
					val.iVal = -UPROP_Titlecase_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UNA T_KW_LETTERA T_KW_CHE T_KW_ESISTE T_KW_IN T_KW_ENTRAMBE T_KW_LE T_KW_VARIANTI T_KW_MINUSCOLO T_DIV T_KW_MAIUSCOLO
				{
					Valore val;
					val.iVal = UPROP_Cased_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UNA T_KW_LETTERA T_KW_CHE T_KW_ESISTE T_KW_IN T_KW_ENTRAMBE T_KW_LE T_KW_VARIANTI T_KW_MINUSCOLO T_DIV T_KW_MAIUSCOLO
				{
					Valore val;
					val.iVal = -UPROP_Cased_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_CARATTERE T_KW_SPECIALE T_KW_USATO T_KW_COME T_KW_LETTERA
				{
					Valore val;
					val.iVal = UPROP_Modifier_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_CARATTERE T_KW_SPECIALE T_KW_USATO T_KW_COME T_KW_LETTERA
				{
					Valore val;
					val.iVal = -UPROP_Modifier_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UNA T_KW_LETTERA T_KW_O T_KW_UN T_KW_IDEOGRAMMA T_KW_CHE T_KW_NON T_KW_HA T_KW_VARIANTI T_KW_MINUSCOLO T_DIV T_KW_MAIUSCOLO
				{
					Valore val;
					val.iVal = UPROP_Other_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UNA T_KW_LETTERA T_KW_O T_KW_UN T_KW_IDEOGRAMMA T_KW_CHE T_KW_NON T_KW_HA T_KW_VARIANTI T_KW_MINUSCOLO T_DIV T_KW_MAIUSCOLO
				{
					Valore val;
					val.iVal = -UPROP_Other_Letter;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_CARATTERE T_KW_DESTINATO T_KW_AD T_KW_ESSERE T_KW_COMBINATO T_KW_CON T_KW_UN T_KW_ALTRO
				{
					Valore val;
					val.iVal = UPROP_Mark;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_CARATTERE T_KW_DESTINATO T_KW_AD T_KW_ESSERE T_KW_COMBINATO T_KW_CON T_KW_UN T_KW_ALTRO
				{
					Valore val;
					val.iVal = -UPROP_Mark;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_CARATTERE T_KW_DESTINATO T_KW_AD T_KW_ESSERE T_KW_COMBINATO T_KW_CON T_KW_UN T_KW_ALTRO T_KW_SENZA T_KW_OCCUPARE T_KW_ULTERIORE T_KW_SPAZIO
				{
					Valore val;
					val.iVal = UPROP_Non_Spacing_Mark;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_CARATTERE T_KW_DESTINATO T_KW_AD T_KW_ESSERE T_KW_COMBINATO T_KW_CON T_KW_UN T_KW_ALTRO T_KW_SENZA T_KW_OCCUPARE T_KW_ULTERIORE T_KW_SPAZIO
				{
					Valore val;
					val.iVal = -UPROP_Non_Spacing_Mark;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_CARATTERE T_KW_DESTINATO T_KW_AD T_KW_ESSERE T_KW_COMBINATO T_KW_CON T_KW_UN T_KW_ALTRO T_KW_CHE T_KW_OCCUPA T_KW_ULTERIORE T_KW_SPAZIO
				{
					Valore val;
					val.iVal = UPROP_Spacing_Combining_Mark;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_CARATTERE T_KW_DESTINATO T_KW_AD T_KW_ESSERE T_KW_COMBINATO T_KW_CON T_KW_UN T_KW_ALTRO T_KW_CHE T_KW_OCCUPA T_KW_ULTERIORE T_KW_SPAZIO
				{
					Valore val;
					val.iVal = -UPROP_Spacing_Combining_Mark;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_CARATTERE T_KW_CHE T_KW_RACCHIUDE T_KW_IL T_KW_CARATTERE T_KW_CON T_KW_CUI T_KW_VIENE T_KW_COMBINATO
				{
					Valore val;
					val.iVal = UPROP_Enclosing_Mark;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_CARATTERE T_KW_CHE T_KW_RACCHIUDE T_KW_IL T_KW_CARATTERE T_KW_CON T_KW_CUI T_KW_VIENE T_KW_COMBINATO
				{
					Valore val;
					val.iVal = -UPROP_Enclosing_Mark;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_SPAZIO T_KW_BIANCO T_KW_O T_KW_SEPARATORE T_KW_NON T_KW_VISIBILE
				{
					Valore val;
					val.iVal = UPROP_Separator;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_SPAZIO T_KW_BIANCO T_KW_O T_KW_SEPARATORE T_KW_NON T_KW_VISIBILE
				{
					Valore val;
					val.iVal = -UPROP_Separator;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_CARATTERE T_KW_SEPARATORE T_KW_NON T_KW_VISIBILE T_KW_CHE T_KW_OCCUPA T_KW_SPAZIO
				{
					Valore val;
					val.iVal = UPROP_Space_Separator;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_CARATTERE T_KW_SEPARATORE T_KW_NON T_KW_VISIBILE T_KW_CHE T_KW_OCCUPA T_KW_SPAZIO
				{
					Valore val;
					val.iVal = -UPROP_Space_Separator;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_SEPARATORE T_KW_DI T_KW_LINEA
				{
					Valore val;
					val.iVal = UPROP_Line_Separator;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_SEPARATORE T_KW_DI T_KW_LINEA
				{
					Valore val;
					val.iVal = -UPROP_Line_Separator;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_SEPARATORE T_KW_DI T_KW_PARAGRAFO
				{
					Valore val;
					val.iVal = UPROP_Paragraph_Separator;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_SEPARATORE T_KW_DI T_KW_PARAGRAFO
				{
					Valore val;
					val.iVal = -UPROP_Paragraph_Separator;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UN T_KW_SIMBOLO T_KW_QUALSIASI
				{
					Valore val;
					val.iVal = UPROP_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UN T_KW_SIMBOLO T_KW_QUALSIASI
				{
					Valore val;
					val.iVal = -UPROP_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_SIMBOLO T_KW_MATEMATICO
				{
					Valore val;
					val.iVal = UPROP_Math_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_SIMBOLO T_KW_MATEMATICO
				{
					Valore val;
					val.iVal = -UPROP_Math_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_SIMBOLO T_KW_DI T_KW_VALUTA
				{
					Valore val;
					val.iVal = UPROP_Currency_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_SIMBOLO T_KW_DI T_KW_VALUTA
				{
					Valore val;
					val.iVal = -UPROP_Currency_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_COMBINAZIONE
				{
					Valore val;
					val.iVal = UPROP_Modifier_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_COMBINAZIONE
				{
					Valore val;
					val.iVal = -UPROP_Modifier_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_VARI T_KW_SIMBOLI T_KW_CHE T_KW_NON T_KW_SONO T_KW_SIMBOLI T_KW_MATEMATICI T_KW_O T_KW_DI T_KW_VALUTA T_KW_O T_KW_DI T_KW_COMBINAZIONE
				{
					Valore val;
					val.iVal = UPROP_Other_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_VARI T_KW_SIMBOLI T_KW_CHE T_KW_NON T_KW_SONO T_KW_SIMBOLI T_KW_MATEMATICI T_KW_O T_KW_DI T_KW_VALUTA T_KW_O T_KW_DI T_KW_COMBINAZIONE
				{
					Valore val;
					val.iVal = -UPROP_Other_Symbol;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_CARATTERE T_KW_NUMERICO T_KW_IN T_KW_QUALSIASI T_KW_SCRIPT
				{
					Valore val;
					val.iVal = UPROP_Number;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_CARATTERE T_KW_NUMERICO T_KW_IN T_KW_QUALSIASI T_KW_SCRIPT
				{
					Valore val;
					val.iVal = -UPROP_Number;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UNA T_KW_CIFRA T_KW_DA T_KW_ZERO T_KW_A T_KW_NOVE T_KW_IN T_KW_QUALSIASI T_KW_SCRIPT T_KW_TRANNE T_KW_SCRIPT T_KW_IDEOGRAFICI
				{
					Valore val;
					val.iVal = UPROP_Decimal_Digit_Number;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UNA T_KW_CIFRA T_KW_DA T_KW_ZERO T_KW_A T_KW_NOVE T_KW_IN T_KW_QUALSIASI T_KW_SCRIPT T_KW_TRANNE T_KW_SCRIPT T_KW_IDEOGRAFICI
				{
					Valore val;
					val.iVal = -UPROP_Decimal_Digit_Number;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UN T_KW_NUMERO T_KW_SIMILE T_KW_A T_KW_UNA T_KW_LETTERA
				{
					Valore val;
					val.iVal = UPROP_Letter_Number;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UN T_KW_NUMERO T_KW_SIMILE T_KW_A T_KW_UNA T_KW_LETTERA
				{
					Valore val;
					val.iVal = -UPROP_Letter_Number;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UNA T_KW_CIFRA T_KW_IN T_KW_APICE T_KW_O T_KW_PEDICE T_KW_O T_KW_UN T_KW_NUMERO T_KW_CHE T_KW_NON T_KW_SIA T_KW_UNA T_KW_CIFRA T_KW_DA T_KW_ZERO T_KW_A T_KW_NOVE
				{
					Valore val;
					val.iVal = UPROP_Other_Number;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UNA T_KW_CIFRA T_KW_IN T_KW_APICE T_KW_O T_KW_PEDICE T_KW_O T_KW_UN T_KW_NUMERO T_KW_CHE T_KW_NON T_KW_SIA T_KW_UNA T_KW_CIFRA T_KW_DA T_KW_ZERO T_KW_A T_KW_NOVE
				{
					Valore val;
					val.iVal = -UPROP_Other_Number;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_CARATTERE T_KW_DI T_KW_PUNTEGGIATURA
				{
					Valore val;
					val.iVal = UPROP_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_CARATTERE T_KW_DI T_KW_PUNTEGGIATURA
				{
					Valore val;
					val.iVal = -UPROP_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_TRATTINO T_KW_O T_KW_LINEETTA
				{
					Valore val;
					val.iVal = UPROP_Dash_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_TRATTINO T_KW_O T_KW_LINEETTA
				{
					Valore val;
					val.iVal = -UPROP_Dash_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_PARENTESI T_KW_APERTA
				{
					Valore val;
					val.iVal = UPROP_Open_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_PARENTESI T_KW_APERTA
				{
					Valore val;
					val.iVal = -UPROP_Open_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_PARENTESI T_KW_CHIUSA
				{
					Valore val;
					val.iVal = UPROP_Close_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_PARENTESI T_KW_CHIUSA
				{
					Valore val;
					val.iVal = -UPROP_Close_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_VIRGOLETTE T_KW_APERTE
				{
					Valore val;
					val.iVal = UPROP_Initial_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_VIRGOLETTE T_KW_APERTE
				{
					Valore val;
					val.iVal = -UPROP_Initial_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_VIRGOLETTE T_KW_CHIUSE
				{
					Valore val;
					val.iVal = UPROP_Final_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_VIRGOLETTE T_KW_CHIUSE
				{
					Valore val;
					val.iVal = -UPROP_Final_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_CONNESSIONE
				{
					Valore val;
					val.iVal = UPROP_Connector_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_CONNESSIONE
				{
					Valore val;
					val.iVal = -UPROP_Connector_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_CARATTERE T_KW_DI T_KW_PUNTEGGIATURA T_KW_CHE T_KW_NON T_KW_SIA T_KW_UN T_KW_TRATTINO T_KW_O T_KW_PARENTESI T_KW_O T_KW_CITAZIONE T_KW_O T_KW_DI T_KW_CONNESSIONE
				{
					Valore val;
					val.iVal = UPROP_Other_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_TIPO T_KW_DI T_KW_CARATTERE T_KW_DI T_KW_PUNTEGGIATURA T_KW_CHE T_KW_NON T_KW_SIA T_KW_UN T_KW_TRATTINO T_KW_O T_KW_PARENTESI T_KW_O T_KW_CITAZIONE T_KW_O T_KW_DI T_KW_CONNESSIONE
				{
					Valore val;
					val.iVal = -UPROP_Other_Punctuation;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_CARATTERI T_KW_DI T_KW_CONTROLLO T_KW_INVISIBILI T_KW_E T_KW_CODE T_KW_POINT T_KW_NON T_KW_UTILIZZATI
				{
					Valore val;
					val.iVal = UPROP_Other;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_CARATTERI T_KW_DI T_KW_CONTROLLO T_KW_INVISIBILI T_KW_E T_KW_CODE T_KW_POINT T_KW_NON T_KW_UTILIZZATI
				{
					Valore val;
					val.iVal = -UPROP_Other;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_CARATTERE T_KW_DI T_KW_CONTROLLO T_KW_ASCII T_KW_O T_KW_LATIN1
				{
					Valore val;
					val.iVal = UPROP_Control;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_CARATTERE T_KW_DI T_KW_CONTROLLO T_KW_ASCII T_KW_O T_KW_LATIN1
				{
					Valore val;
					val.iVal = -UPROP_Control;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_INDICATORE T_KW_DI T_KW_FORMATTAZIONE T_KW_NON T_KW_VISIBILE
				{
					Valore val;
					val.iVal = UPROP_Format;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_INDICATORE T_KW_DI T_KW_FORMATTAZIONE T_KW_NON T_KW_VISIBILE
				{
					Valore val;
					val.iVal = -UPROP_Format;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_RISERVATO T_KW_PER T_KW_USO T_KW_PRIVATO
				{
					Valore val;
					val.iVal = UPROP_Private_Use;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_RISERVATO T_KW_PER T_KW_USO T_KW_PRIVATO
				{
					Valore val;
					val.iVal = -UPROP_Private_Use;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_SURROGATI T_KW_IN T_KW_CODIFICA T_KW_UTF16
				{
					Valore val;
					val.iVal = UPROP_Surrogate;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_SURROGATI T_KW_IN T_KW_CODIFICA T_KW_UTF16
				{
					Valore val;
					val.iVal = -UPROP_Surrogate;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_COLON T_KW_QUALSIASI T_KW_CODE T_KW_POINT T_KW_A T_KW_CUI T_KW_NON T_KW_E_VERBO T_KW_STATO T_KW_ASSEGNATO T_KW_NESSUN T_KW_CARATTERE
				{
					Valore val;
					val.iVal = UPROP_Unassigned;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}								
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_DIVERSO T_KW_DA T_KW_QUALSIASI T_KW_CODE T_KW_POINT T_KW_A T_KW_CUI T_KW_NON T_KW_E_VERBO T_KW_STATO T_KW_ASSEGNATO T_KW_NESSUN T_KW_CARATTERE
				{
					Valore val;
					val.iVal = -UPROP_Unassigned;
					$$ = con(&yyget_extra(scanner)->arena, AST_UNICODE_PROP, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_CHE T_KW_APPARTENGA T_KW_ALLA T_KW_LINGUA T_UNICODE_SCRIPT
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_SCRIPT, $8);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_CHE T_KW_NON T_KW_APPARTENGA T_KW_ALLA T_KW_LINGUA T_UNICODE_SCRIPT
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_SCRIPT_NEG, $9);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_NEL T_KW_BLOCCO T_UNICODE_BLOCK
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_BLOCK, $6);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_UNICODE T_KW_CHE T_KW_NON T_KW_APPARTENGA T_KW_AL T_KW_BLOCCO T_UNICODE_BLOCK
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE_BLOCK_NEG, $9);
				}
				/*
				| T_UNICODE_START T_UNICODE_INVALID
				{
					char szError[1024];
					snprintf(szError, sizeof(szError), "riferimento a carattere unicode '%s' non valido.\n", $2);
					yyerror(&@2, scanner, pTree, szInput, countGroups, szError);
					$$ = NULL;
					YYABORT;
					return 1;
				}
				*/
				;				
				
backref:
				T_KW_GRUPPO T_INTEGER 
				{
					Valore val;
					val.iVal = $2;
					if ($2 > *countGroups )
						frAddGroup(&yyget_extra(scanner)->fwdRefs, $2, @2.first_line, @2.first_column, @2.last_column);
					/* in avanti e da 10 in poi, "\10" sarebbe letto come ottale: serve "\g{10}" */
					$$ = con(&yyget_extra(scanner)->arena, ($2 >= 10 && $2 > *countGroups) ? AST_FWD_BACKREF : AST_BACKREF, val);
				}
				| T_KW_GRUPPO T_KW_RELATIVO T_REL_INTEGER
				{
					Valore val;
					val.iVal = $3;
					if ( $3 == 0 || ($3 < 0 && -$3 > *countGroups) )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "backreference: riferimento relativo %d non valido. I gruppi precedenti sono %d.\n", $3, *countGroups);
						yyerror(&@3, scanner, pTree, szInput, countGroups, szError);
						$$ = NULL;
						YYABORT;
					}
					if ( $3 > 0 )
					{
						int target = ($3 > INT_MAX - *countGroups) ? INT_MAX : *countGroups + $3;
						frAddGroup(&yyget_extra(scanner)->fwdRefs, target, @3.first_line, @3.first_column, @3.last_column);
					}
					$$ = con(&yyget_extra(scanner)->arena, AST_REL_BACKREF, val);
				}
				| T_KW_RIFERIMENTO T_KW_A T_KW_GRUPPO group_name
				{
					HashTable *pDati = NULL;
					HashTable **ht = yyget_extra(scanner)->pHT_NamedGroups;
					if ( (!ht || htFind(ht, $4, &pDati) == -1) &&
						 !frAddName(&yyget_extra(scanner)->fwdRefs, $4, @4.first_line, @4.first_column, @4.last_column) )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "memoria insufficiente.\n");
						yyerror(&@4, scanner, pTree, szInput, countGroups, szError);
						free($4);
						$$ = NULL;
						YYABORT;
					}
					$$ = conStr(&yyget_extra(scanner)->arena, AST_NAMED_BACKREF, $4);
				}				
				;

char:
				T_CHAR
				{
					Valore val;
					memcpy(val.utf8Val, $1, sizeof(val.utf8Val));
					$$ = con(&yyget_extra(scanner)->arena, AST_CHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_TABULAZIONE
				{
					Valore val;
					val.cVal = 't';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_TABULAZIONE T_KW_VERTICALE
				{
					Valore val;
					val.cVal = 'v';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_RITORNO T_KW_A T_KW_CAPO
				{
					Valore val;
					val.cVal = 'r';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_NUOVA T_KW_LINEA
				{
					Valore val;
					val.cVal = 'n';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_ALERT
				{
					Valore val;
					val.cVal = 'a';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_AVANZAMENTO T_KW_DEL T_KW_MODULO
				{
					Valore val;
					val.cVal = 'f';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_ESCAPE
				{
					Valore val;
					val.cVal = 'e';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_BACKSPACE
				{
					Valore val;
					val.cVal = 'b';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_NUMERICO
				{
					Valore val;
					val.cVal = 'd';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_NUMERICO
				{
					Valore val;
					val.cVal = 'D';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}								
				| T_KW_QUALSIASI T_KW_SPAZIO T_KW_BIANCO
				{
					Valore val;
					val.cVal = 's';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_QUALSIASI T_KW_TRANNE T_KW_SPAZI T_KW_BIANCHI
				{
					Valore val;
					val.cVal = 'S';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_ALFANUMERICO T_KW_O T_KW_DI T_KW_SOTTOLINEATURA
				{
					Valore val;
					val.cVal = 'w';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_CHE T_KW_NON T_KW_SIA T_KW_NE T_KW_ALFANUMERICO T_KW_NE T_KW_IL T_KW_CARATTERE T_KW_DI T_KW_SOTTOLINEATURA
				{
					Valore val;
					val.cVal = 'W';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_CHE T_KW_NON T_KW_SIA T_KW_NE T_KW_ALFANUMERICO T_KW_NE T_KW_DI T_KW_SOTTOLINEATURA
				{
					Valore val;
					val.cVal = 'W';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}				
				| T_KW_UN T_KW_INIZIO T_KW_DI T_KW_PAROLA
				{
					Valore val;
					val.cVal = '<';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UNA T_KW_FINE T_KW_DI T_KW_PAROLA
				{
					Valore val;
					val.cVal = '>';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CONFINE T_KW_DI T_KW_PAROLA
				{
					Valore val;
					val.cVal = 'b';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UNA T_KW_POSIZIONE T_KW_CHE T_KW_NON T_KW_SIA T_KW_UN T_KW_CONFINE T_KW_DI T_KW_PAROLA
				{
					Valore val;
					val.cVal = 'B';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UNO T_KW_SPAZIO T_KW_BIANCO T_KW_ORIZZONTALE
				{
					Valore val;
					val.cVal = 'h';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DIVERSO T_KW_DA T_KW_SPAZI T_KW_BIANCHI T_KW_ORIZZONTALI
				{
					Valore val;
					val.cVal = 'H';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DIVERSO T_KW_DA T_KW_SPAZI T_KW_BIANCHI T_KW_VERTICALI
				{
					Valore val;
					val.cVal = 'V';
					$$ = con(&yyget_extra(scanner)->arena, AST_SPECIALCHAR, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_ASCII T_KW_DI T_KW_CONTROLLO T_CHAR
				{
					Valore val;
					val.cVal = $6[0];
					$$ = con(&yyget_extra(scanner)->arena, AST_CONTROL_CHAR, val);
				}
				;		
				
posix_char:		
				T_KW_UN T_KW_CARATTERE T_KW_ALFANUMERICO
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_ALNUM, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_ALFANUMERICO
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_ALNUM, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_ALFABETICO 
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_ALPHA, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_ALFABETICO 
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_ALPHA, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_ASCII 
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_ASCII, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_ASCII 
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_ASCII, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_SPAZIO T_KW_O T_KW_TABULAZIONE 
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_BLANK, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DIVERSO T_KW_DA T_KW_SPAZIO T_KW_E T_KW_TABULAZIONE  
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_BLANK, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_CONTROLLO 
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_CNTRL, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_DI T_KW_CONTROLLO 
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_CNTRL, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_POSIX T_KW_NUMERICO
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_DIGIT, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_POSIX T_KW_NON T_KW_NUMERICO
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_DIGIT, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_VISIBILE 
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_GRAPH, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_VISIBILE
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_GRAPH, val);
				}
				| T_KW_UNA T_KW_LETTERA T_KW_MINUSCOLA 
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_LOWER, val);				
				}
				| T_KW_UNA T_KW_LETTERA T_KW_NON T_KW_MINUSCOLA
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_LOWER, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_STAMPABILE 
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_PRINT, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_STAMPABILE
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_PRINT, val);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DI T_KW_PUNTEGGIATURA
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_PUNCT, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_DI T_KW_PUNTEGGIATURA
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_PUNCT, val);
				}
				| T_KW_QUALUNQUE T_KW_SPAZIO T_KW_BIANCO
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_SPACE, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DIVERSO T_KW_DA T_KW_QUALUNQUE T_KW_SPAZIO T_KW_BIANCO
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_SPACE, val);
				}
				| T_KW_UNA T_KW_LETTERA T_KW_MAIUSCOLA 
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_UPPER, val);				
				}
				| T_KW_UNA T_KW_LETTERA T_KW_NON T_KW_MAIUSCOLA
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_UPPER, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_POSIX T_KW_ALFANUMERICO T_KW_O T_KW_DI T_KW_SOTTOLINEATURA 
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_WORD, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_DIVERSO T_KW_DA T_KW_ALFANUMERICO T_KW_E T_KW_SOTTOLINEATURA
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_WORD, val);
				}				
				| T_KW_UN T_KW_CARATTERE T_KW_ESADECIMALE
				{
					Valore val;
					val.cVal = '.';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_XDIGIT, val);				
				}
				| T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_ESADECIMALE
				{
					Valore val;
					val.cVal = '^';
					$$ = con(&yyget_extra(scanner)->arena, AST_POSIX_XDIGIT, val);
				}
				/*
				| T_POSIX_UNKNOWN
				{					
					char szError[1024];
					snprintf(szError, sizeof(szError), "classe di caratteri posix '%s' non valida.\n", $1);
					yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
					$$ = NULL;
					YYABORT;
					return 1;
				}								
				| T_POSIX_OUT
				{					
					char szError[1024];
					snprintf(szError, sizeof(szError), "classe di caratteri posix '%s' non valida al di fuori di [].\n", $1);
					yyerror(&@1, scanner, pTree, szInput, countGroups, szError);
					$$ = NULL;
					YYABORT;
					return 1;
				}
				*/											
				;

nul:
				T_KW_UN T_KW_CARATTERE T_KW_NULLO
				{
					Valore val;
					val.cVal = '\0';
					$$ = con(&yyget_extra(scanner)->arena, AST_NUL, val);
				}
				;

octal:
				T_KW_UN T_KW_CARATTERE T_KW_CORRISPONDENTE T_KW_AL T_KW_CODICE T_KW_OTTALE T_OCTAL_STR
				{
					if ( strtol($7, NULL, 8) > 0377 )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "codice ottale non valido '%s'.\n", $7);
						yyerror(&@7, scanner, pTree, szInput, countGroups, szError);
						free($7);
						$$ = NULL;
						YYABORT;
					}
					$$ = conStr(&yyget_extra(scanner)->arena, AST_OCTAL, $7);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_CORRISPONDENTE T_KW_AL T_KW_CODICE T_KW_OTTALE T_OCTAL_BRACE_STR
				{
					unsigned long cp;
					char *endp = NULL;
					errno = 0;
					cp = strtoul($7, &endp, 8);
					if ( errno == ERANGE || cp > 0x10FFFFUL )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "codice ottale non valido '{%s}'.\n", $7);
						yyerror(&@7, scanner, pTree, szInput, countGroups, szError);
						free($7);
						$$ = NULL;
						YYABORT;
					}
					$$ = conStr(&yyget_extra(scanner)->arena, AST_OCTAL_BRACE, $7);
				}
				;
				
hex:
				T_KW_UN T_KW_CARATTERE T_KW_CORRISPONDENTE T_KW_AL T_KW_CODICE T_KW_ESADECIMALE T_HEX
				{
					$$ = conStr(&yyget_extra(scanner)->arena, AST_HEX, $7);
				}
				;
				
unicode:
				T_KW_UN T_KW_CARATTERE T_KW_CORRISPONDENTE T_KW_AL T_KW_CODICE T_KW_UNICODE T_HEX
				{
					int len;					
					
					len = strlen($7);
					if ( len > 4 )
					{
						char szError[1024];
						snprintf(szError, sizeof(szError), "codice unicode non valido '%s'. Deve essere formato da 4 cifre esadecimali.\n", $7);
						yyerror(&@7, scanner, pTree, szInput, countGroups, szError);
						free($7);
						YYABORT;
					}					
					
					$$ = conStr(&yyget_extra(scanner)->arena, AST_UNICODE, $7);
				}
				;
								
set:
				positive_set {$$ = $1;}
				| negative_set {$$ = $1;}
				;
				
positive_set:
				T_KW_UN T_KW_CARATTERE T_KW_NELL T_APICE T_KW_INSIEME T_BEGIN_POS_SET set_items T_END_SET
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_POSITIVE_SET, 1, $7);
				}
				;
				
negative_set:
				/* T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_NELL T_APICE T_KW_INSIEME T_BEGIN_NEG_SET set_items T_END_SET */
				T_KW_UN T_KW_CARATTERE T_KW_NON T_KW_NELL T_APICE T_KW_INSIEME T_BEGIN_POS_SET set_items T_END_SET
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_NEGATIVE_SET, 1, $8);
				}
				;
				
set_items:
				set_item { $$ = $1; }
				| set_items T_COMMA set_item { $$ = opr(&yyget_extra(scanner)->arena, AST_SET_ITEMS, 2, $1, $3); }
				;
				
range_endpoint:
				char {$$ = $1;}
				| octal {$$ = $1;}
				| hex {$$ = $1;}
				| unicode {$$ = $1;}
				| nul {$$ = $1;}
				;

set_item:
				range {$$ = $1;}
				| range_endpoint {$$ = $1;}
				| posix_char {$$ = $1;}
				| any {$$ = $1;}
				| unicode_any {$$ = $1;}
				| unicode_prop {$$ = $1;}
				;

range:
				T_KW_UN T_KW_CARATTERE T_KW_TRA range_endpoint T_KW_E range_endpoint
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $4, $6);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_TRA posix_char T_KW_E posix_char
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $4, $6);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_TRA posix_char T_KW_E range_endpoint
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $4, $6);
				}
				| T_KW_UN T_KW_CARATTERE T_KW_TRA range_endpoint T_KW_E posix_char
				{
					$$ = opr(&yyget_extra(scanner)->arena, AST_RANGE, 2, $4, $6);
				}
				;			
%%

void yyerror(YYLTYPE *locp, void *scanner, nodeType **pTree, char const *szInput, int *countGroups, char const *msg)
{
	int i;
	char *szLine;
	
	UNUSED(scanner);
	UNUSED(pTree);
	UNUSED(countGroups);
	
	/*
	if ( yyget_extra(scanner)->bBegin )
	{
		locp->first_column++;
		locp->last_column++;
	}
	*/
	
    fprintf(stderr, "Errore linea %d colonne %d:%d -> %s\n", locp->first_line, locp->first_column, locp->last_column, msg);	
	
	szLine = readLine(szInput, locp->first_line);
	if ( !szLine )
		return;
	
    fprintf(stderr, "%s\n", szLine);
    for(i = 0; i < locp->first_column - 1; i++)
		fprintf(stderr, " ");
	for(i = 0; i <= (locp->last_column - locp->first_column); i++)
		fprintf(stderr, "^");
	fprintf(stderr, "\n");
	
	free(szLine);
}
