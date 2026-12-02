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

#include <stdio.h>
#include <stdlib.h>
#include <malloc.h>
#include <string.h>

#include "symtab.h"
#include "ast.h"
#include "parser.h"
#include "lexer.h"

void printUnicodeProperties(int prop, int pos)
{
	char szNeg[256];
	
	if ( pos )
		strcpy(szNeg, "\\p{");
	else
		strcpy(szNeg, "\\P{");
	
	switch ( prop )
	{
		case UPROP_Letter:
			fprintf(stdout, "%sL}", szNeg);
			break;
		case UPROP_Lowercase_Letter:
			fprintf(stdout, "%sLl}", szNeg);
			break;
		case UPROP_Uppercase_Letter:
			fprintf(stdout, "%sLu}", szNeg);
			break;
		case UPROP_Titlecase_Letter:
			fprintf(stdout, "%sLt}", szNeg);
			break;
		case UPROP_Cased_Letter:
			fprintf(stdout, "%sL&}", szNeg);
			break;
		case UPROP_Modifier_Letter:
			fprintf(stdout, "%sLm}", szNeg);
			break;
		case UPROP_Other_Letter:
			fprintf(stdout, "%sLo}", szNeg);
			break;
		case UPROP_Mark:
			fprintf(stdout, "%sM}", szNeg);
			break;
		case UPROP_Non_Spacing_Mark:
			fprintf(stdout, "%sMn}", szNeg);
			break;
		case UPROP_Spacing_Combining_Mark:
			fprintf(stdout, "%sMc}", szNeg);
			break;
		case UPROP_Enclosing_Mark:
			fprintf(stdout, "%sMe}", szNeg);
			break;
		case UPROP_Separator:
			fprintf(stdout, "%sZ}", szNeg);
			break;
		case UPROP_Space_Separator:
			fprintf(stdout, "%sZs}", szNeg);
			break;
		case UPROP_Line_Separator:
			fprintf(stdout, "%sZl}", szNeg);
			break;
		case UPROP_Paragraph_Separator:
			fprintf(stdout, "%sZp}", szNeg);
			break;
		case UPROP_Symbol:
			fprintf(stdout, "%sS}", szNeg);
			break;
		case UPROP_Math_Symbol:
			fprintf(stdout, "%sSm}", szNeg);
			break;
		case UPROP_Currency_Symbol:
			fprintf(stdout, "%sSc}", szNeg);
			break;
		case UPROP_Modifier_Symbol:
			fprintf(stdout, "%sSk}", szNeg);
			break;
		case UPROP_Other_Symbol:
			fprintf(stdout, "%sSo}", szNeg);
			break;
		case UPROP_Number:
			fprintf(stdout, "%sN}", szNeg);
			break;
		case UPROP_Decimal_Digit_Number:
			fprintf(stdout, "%sNd}", szNeg);
			break;
		case UPROP_Letter_Number:
			fprintf(stdout, "%sNl}", szNeg);
			break;
		case UPROP_Other_Number:
			fprintf(stdout, "%sNo}", szNeg);
			break;
		case UPROP_Punctuation:
			fprintf(stdout, "%sP}", szNeg);
			break;
		case UPROP_Dash_Punctuation:
			fprintf(stdout, "%sPd}", szNeg);
			break;
		case UPROP_Open_Punctuation:
			fprintf(stdout, "%sPs}", szNeg);
			break;
		case UPROP_Close_Punctuation:
			fprintf(stdout, "%sPe}", szNeg);
			break;
		case UPROP_Initial_Punctuation:
			fprintf(stdout, "%sPi}", szNeg);
			break;
		case UPROP_Final_Punctuation:
			fprintf(stdout, "%sPf}", szNeg);
			break;
		case UPROP_Connector_Punctuation:
			fprintf(stdout, "%sPc}", szNeg);
			break;
		case UPROP_Other_Punctuation:
			fprintf(stdout, "%sPo}", szNeg);
			break;
		case UPROP_Other:
			fprintf(stdout, "%sC}", szNeg);
			break;
		case UPROP_Control:
			fprintf(stdout, "%sCc}", szNeg);
			break;
		case UPROP_Format:
			fprintf(stdout, "%sCf}", szNeg);
			break;
		case UPROP_Private_Use:
			fprintf(stdout, "%sCo}", szNeg);
			break;
		case UPROP_Surrogate:
			fprintf(stdout, "%sCs}", szNeg);
			break;
		case UPROP_Unassigned:
			fprintf(stdout, "%sCn}", szNeg);
			break;
	}
}

/*
 * Backreference e ottali vengono stampati solo quando si conosce il carattere
 * successivo: se e' una cifra bisogna evitare che venga letta come parte del numero.
 */
static void flush_pending(TranslateParams *pParams, char nextChar)
{
	if ( pParams->pendingOctal )
	{
		/* con tre cifre un ottale e' completo: "\0" seguito da "1" diventa "\0001" */
		if ( nextChar >= '0' && nextChar <= '7' )
			printf("\\%03lo", strtol(pParams->pendingOctal, NULL, 8));
		else
			printf("\\%s", pParams->pendingOctal);
		pParams->pendingOctal = NULL;
	}

	if ( pParams->pendingBackref > 0 )
	{
		if ( nextChar >= '0' && nextChar <= '9' )
			fprintf(stdout, "\\g{%d}", pParams->pendingBackref);
		else
			fprintf(stdout, "\\%d", pParams->pendingBackref);
		pParams->pendingBackref = 0;
	}
}

static void emit_str(TranslateParams *pParams, const char *s)
{
	if ( s && s[0] )
	{
		flush_pending(pParams, s[0]);
		fprintf(stdout, "%s", s);
	}
}

static void emit_char(TranslateParams *pParams, char c)
{
	flush_pending(pParams, c);
	fprintf(stdout, "%c", c);
}

static int is_single_regex_atom_str(const char *s)
{
	if ( !s || !s[0] )
		return 1;
	// singolo escape prodotto da retoit, es. "\." o "\+" 
	if ( s[0] == '\\' && s[1] != '\0' && s[2] == '\0' )
		return 1;
	return 0;
}

static void emit_quantified_operand(nodeType *op, TranslateParams *pParams)
{
	if ( op && op->type == typeCon && op->type1 == AST_STRING &&
		 !is_single_regex_atom_str(op->u.con.value.strVal) )
	{
		emit_str(pParams, "(?:");
		translate(op, pParams);
		emit_char(pParams, ')');
	}
	else
	{
		translate(op, pParams);
	}
}

void translate(nodeType *pTree, TranslateParams *pParams)
{
	if (!pTree)
		return;

	switch(pTree->type)
	{
	case typeCon:
		if ( pTree->type1 == AST_CHAR )
		{
			const char *s = pTree->u.con.value.utf8Val;
			if ( s[1] == '\0' )
			{
				char c = s[0];
				if ( c == '\\' || (pParams->bInSet && (c == '[' || c == ']' || c == '^' || c == '-')) )
					emit_char(pParams, '\\');
				emit_char(pParams, c);
			}
			else
			{
				emit_str(pParams, s);
			}
		}
		else if ( pTree->type1 == AST_CONTROL_CHAR )
		{
			emit_str(pParams, "\\c");
			emit_char(pParams, pTree->u.con.value.cVal);
		}
		else if ( pTree->type1 == AST_RECURSE )
		{
			if ( pTree->u.con.value.iVal == 0 )
				emit_str(pParams, "(?R)");
			else
			{
				char buf[32];
				sprintf(buf, "(?%d)", pTree->u.con.value.iVal);
				emit_str(pParams, buf);
			}
		}
		else if ( pTree->type1 == AST_REL_RECURSE )
		{
			char buf[32];
			sprintf(buf, "(?%+d)", pTree->u.con.value.iVal);
			emit_str(pParams, buf);
		}
		else if ( pTree->type1 == AST_NAMED_RECURSE )
		{
			emit_str(pParams, "(?&");
			emit_str(pParams, pTree->u.con.value.strVal);
			emit_char(pParams, ')');
		}
		else if ( pTree->type1 == AST_BACKTRACK_VERB )
		{
			emit_str(pParams, "(*");
			emit_str(pParams, pTree->u.con.value.strVal);
			emit_char(pParams, ')');
		}
		else if ( pTree->type1 == AST_NAMED_BACKREF )
		{
			emit_str(pParams, "\\k<");
			emit_str(pParams, pTree->u.con.value.strVal);
			emit_char(pParams, '>');
		}
		else if ( pTree->type1 == AST_INLINE_FLAGS )
		{
			emit_str(pParams, "(?");
			emit_str(pParams, pTree->u.con.value.strVal);
			emit_char(pParams, ')');
		}
		else if ( pTree->type1 == AST_STRING )
		{
			emit_str(pParams, pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_ANCHOR_BEGIN || pTree->type1 == AST_ANCHOR_END )
		{
			emit_char(pParams, pTree->u.con.value.cVal);
		}
		else if ( pTree->type1 == AST_ANCHOR_STR_BEGIN )
		{
			emit_str(pParams, "\\A");
		}
		else if ( pTree->type1 == AST_ANCHOR_STR_END )
		{
			emit_str(pParams, "\\z");
		}
		else if ( pTree->type1 == AST_ANCHOR_STR_END_NL )
		{
			emit_str(pParams, "\\Z");
		}
		else if ( pTree->type1 == AST_ANY )
		{
			emit_char(pParams, pTree->u.con.value.cVal);
		}
		else if ( pTree->type1 == AST_UNICODE_ANY )
		{
			emit_str(pParams, "\\X");
		}
		else if ( pTree->type1 == AST_UNICODE_SCRIPT )
		{
			emit_str(pParams, "\\p{");
			emit_str(pParams, pTree->u.con.value.strVal);
			emit_char(pParams, '}');
		}
		else if ( pTree->type1 == AST_UNICODE_SCRIPT_NEG )
		{
			emit_str(pParams, "\\P{");
			emit_str(pParams, pTree->u.con.value.strVal);
			emit_char(pParams, '}');
		}
		else if ( pTree->type1 == AST_UNICODE_BLOCK )
		{
			HashTable *pDati = NULL;
			htFind(pParams->pHT_UnicodeBlocks, pTree->u.con.value.strVal, &pDati);
			emit_str(pParams, "\\p{");
			emit_str(pParams, pTree->u.con.value.strVal);
			emit_char(pParams, '}');
		}
		else if ( pTree->type1 == AST_UNICODE_BLOCK_NEG )
		{
			HashTable *pDati = NULL;
			htFind(pParams->pHT_UnicodeBlocks, pTree->u.con.value.strVal, &pDati);
			emit_str(pParams, "\\P{");
			emit_str(pParams, pTree->u.con.value.strVal);
			emit_char(pParams, '}');
		}
		else if ( pTree->type1 == AST_POSIX_ALNUM )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:alnum:]" : "[:^alnum:]");
		else if ( pTree->type1 == AST_POSIX_ALPHA )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:alpha:]" : "[:^alpha:]");
		else if ( pTree->type1 == AST_POSIX_ASCII )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:ascii:]" : "[:^ascii:]");
		else if ( pTree->type1 == AST_POSIX_BLANK )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:blank:]" : "[:^blank:]");
		else if ( pTree->type1 == AST_POSIX_CNTRL )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:cntrl:]" : "[:^cntrl:]");
		else if ( pTree->type1 == AST_POSIX_DIGIT )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:digit:]" : "[:^digit:]");
		else if ( pTree->type1 == AST_POSIX_GRAPH )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:graph:]" : "[:^graph:]");
		else if ( pTree->type1 == AST_POSIX_LOWER )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:lower:]" : "[:^lower:]");
		else if ( pTree->type1 == AST_POSIX_PRINT )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:print:]" : "[:^print:]");
		else if ( pTree->type1 == AST_POSIX_PUNCT )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:punct:]" : "[:^punct:]");
		else if ( pTree->type1 == AST_POSIX_SPACE )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:space:]" : "[:^space:]");
		else if ( pTree->type1 == AST_POSIX_UPPER )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:upper:]" : "[:^upper:]");
		else if ( pTree->type1 == AST_POSIX_WORD )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:word:]" : "[:^word:]");
		else if ( pTree->type1 == AST_POSIX_XDIGIT )
			emit_str(pParams, (pTree->u.con.value.cVal != '^') ? "[:xdigit:]" : "[:^xdigit:]");
		else if ( pTree->type1 == AST_INTEGER )
		{
			char buf[32];
			sprintf(buf, "%d", pTree->u.con.value.iVal);
			emit_str(pParams, buf);
		}
		else if ( pTree->type1 == AST_OCTAL )
		{
			flush_pending(pParams, '\\');
			pParams->pendingOctal = pTree->u.con.value.strVal;
		}
		else if ( pTree->type1 == AST_HEX )
		{
			emit_str(pParams, "\\x{");
			emit_str(pParams, pTree->u.con.value.strVal);
			emit_char(pParams, '}');
		}
		else if ( pTree->type1 == AST_UNICODE )
		{
			emit_str(pParams, "\\u");
			emit_str(pParams, pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_UNICODE_PROP )
		{
			flush_pending(pParams, '\\');
			if ( pTree->u.con.value.iVal < 0 )
				printUnicodeProperties(-pTree->u.con.value.iVal, 0);
			else
				printUnicodeProperties(pTree->u.con.value.iVal, 1);
		}
		else if ( pTree->type1 == AST_NUL )
		{
			flush_pending(pParams, '\\');
			pParams->pendingOctal = "0";
		}
		else if ( pTree->type1 == AST_BACKREF )
		{
			flush_pending(pParams, '\\');
			pParams->pendingBackref = pTree->u.con.value.iVal;
		}
		else if ( pTree->type1 == AST_FWD_BACKREF )
		{
			char buf[32];
			sprintf(buf, "\\g{%d}", pTree->u.con.value.iVal);
			emit_str(pParams, buf);
		}
		else if ( pTree->type1 == AST_REL_BACKREF )
		{
			char buf[32];
			sprintf(buf, "\\g{%+d}", pTree->u.con.value.iVal);
			emit_str(pParams, buf);
		}
		else if ( pTree->type1 == AST_SPECIALCHAR )
		{
			emit_char(pParams, '\\');
			emit_char(pParams, pTree->u.con.value.cVal);
		}
		else if ( pTree->type1 == AST_VOID_LINE )
		{
			emit_str(pParams, "^$");
		}
		else if ( pTree->type1 == AST_EMPTY )
		{
			return;
		}
		return;

	case typeOpr:
		switch(pTree->u.opr.oper)
		{
		case AST_OR:
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, '|');
			translate(pTree->u.opr.op[1], pParams);
			return;
		case AST_CONCATENATION:
			translate(pTree->u.opr.op[0], pParams);
			translate(pTree->u.opr.op[1], pParams);
			return;
		case AST_STAR:
			emit_quantified_operand(pTree->u.opr.op[0], pParams);
			emit_char(pParams, '*');
			return;
		case AST_PLUS:
			emit_quantified_operand(pTree->u.opr.op[0], pParams);
			emit_char(pParams, '+');
			return;
		case AST_QUESTION:
			emit_quantified_operand(pTree->u.opr.op[0], pParams);
			emit_char(pParams, '?');
			return;
		case AST_REPRANGE:
			emit_quantified_operand(pTree->u.opr.op[2], pParams);
			emit_char(pParams, '{');
			translate(pTree->u.opr.op[0], pParams);
			if ( pTree->u.opr.op[1]->u.con.value.iVal < 0 )
			{
				emit_str(pParams, ",}");
			}
			else if ( pTree->u.opr.op[0]->u.con.value.iVal != pTree->u.opr.op[1]->u.con.value.iVal )
			{
				emit_char(pParams, ',');
				translate(pTree->u.opr.op[1], pParams);
				emit_char(pParams, '}');
			}
			else
			{
				emit_char(pParams, '}');
			}
			return;
		case AST_LAZY_STAR:
			emit_quantified_operand(pTree->u.opr.op[0], pParams);
			emit_str(pParams, "*?");
			return;
		case AST_LAZY_PLUS:
			emit_quantified_operand(pTree->u.opr.op[0], pParams);
			emit_str(pParams, "+?");
			return;
		case AST_LAZY_QUESTION:
			emit_quantified_operand(pTree->u.opr.op[0], pParams);
			emit_str(pParams, "??");
			return;
		case AST_LAZY_REPRANGE:
			emit_quantified_operand(pTree->u.opr.op[2], pParams);
			emit_char(pParams, '{');
			translate(pTree->u.opr.op[0], pParams);
			if ( pTree->u.opr.op[1]->u.con.value.iVal < 0 )
			{
				emit_str(pParams, ",}?");
			}
			else if ( pTree->u.opr.op[0]->u.con.value.iVal != pTree->u.opr.op[1]->u.con.value.iVal )
			{
				emit_char(pParams, ',');
				translate(pTree->u.opr.op[1], pParams);
				emit_str(pParams, "}?");
			}
			else
			{
				emit_str(pParams, "}?");
			}
			return;
		case AST_POSSESSIVE_STAR:
			emit_quantified_operand(pTree->u.opr.op[0], pParams);
			emit_str(pParams, "*+");
			return;
		case AST_POSSESSIVE_PLUS:
			emit_quantified_operand(pTree->u.opr.op[0], pParams);
			emit_str(pParams, "++");
			return;
		case AST_POSSESSIVE_QUESTION:
			emit_quantified_operand(pTree->u.opr.op[0], pParams);
			emit_str(pParams, "?+");
			return;
		case AST_POSSESSIVE_REPRANGE:
			emit_quantified_operand(pTree->u.opr.op[2], pParams);
			emit_char(pParams, '{');
			translate(pTree->u.opr.op[0], pParams);
			if ( pTree->u.opr.op[1]->u.con.value.iVal < 0 )
			{
				emit_str(pParams, ",}+");
			}
			else if ( pTree->u.opr.op[0]->u.con.value.iVal != pTree->u.opr.op[1]->u.con.value.iVal )
			{
				emit_char(pParams, ',');
				translate(pTree->u.opr.op[1], pParams);
				emit_str(pParams, "}+");
			}
			else
			{
				emit_str(pParams, "}+");
			}
			return;
		case AST_GROUP:
			emit_char(pParams, '(');
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, ')');
			return;
		case AST_NAMED_GROUP:
				emit_str(pParams, "(?<");
				emit_str(pParams, pTree->u.opr.op[0]->u.con.value.strVal);
				emit_char(pParams, '>');
				translate(pTree->u.opr.op[1], pParams);
				emit_char(pParams, ')');
				return;
		case AST_NONCAP_GROUP:
			emit_str(pParams, "(?:");
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, ')');
			return;
		case AST_FLAGS_GROUP:
				emit_str(pParams, "(?");
				emit_str(pParams, pTree->u.opr.op[0]->u.con.value.strVal);
				emit_char(pParams, ':');
				translate(pTree->u.opr.op[1], pParams);
				emit_char(pParams, ')');
				return;
		case AST_ATOMIC_GROUP:
			emit_str(pParams, "(?>");
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, ')');
			return;
		case AST_CONDITIONAL:
			emit_str(pParams, "(?(");
			{
				nodeType *c = pTree->u.opr.op[0];
				if ( c->type == typeCon )
				{
					if ( c->type1 == AST_COND_GROUP_NUM )
					{
						char buf[32];
						sprintf(buf, "%d", c->u.con.value.iVal);
						emit_str(pParams, buf);
					}
					else if ( c->type1 == AST_COND_GROUP_NAME )
					{
						emit_str(pParams, c->u.con.value.strVal);
					}
					else if ( c->type1 == AST_COND_RECURSE )
					{
						emit_char(pParams, 'R');
					}
					else if ( c->type1 == AST_COND_NAMED_RECURSE )
					{
						emit_str(pParams, "R&");
						emit_str(pParams, c->u.con.value.strVal);
					}
					else if ( c->type1 == AST_COND_DEFINE )
					{
						emit_str(pParams, "DEFINE");
					}
					emit_char(pParams, ')');
				}
				else
				{
					/* lookaround: emette (?=... ) e salta "(?" iniziale per evitare (?((?=...))) */
					if ( c->u.opr.oper == AST_POSITIVE_LOOKAHEAD ) emit_str(pParams, "?=");
					else if ( c->u.opr.oper == AST_NEGATIVE_LOOKAHEAD ) emit_str(pParams, "?!");
					else if ( c->u.opr.oper == AST_POSITIVE_LOOKBEHIND ) emit_str(pParams, "?<=");
					else if ( c->u.opr.oper == AST_NEGATIVE_LOOKBEHIND ) emit_str(pParams, "?<!");
					translate(c->u.opr.op[0], pParams);
					emit_char(pParams, ')');
				}
			}
			translate(pTree->u.opr.op[1], pParams);
			if ( pTree->u.opr.nops == 3 )
			{
				emit_char(pParams, '|');
				translate(pTree->u.opr.op[2], pParams);
			}
			emit_char(pParams, ')');
			return;
		case AST_KAPPA:
			translate(pTree->u.opr.op[0], pParams);
			emit_str(pParams, "\\K");
			translate(pTree->u.opr.op[1], pParams);
			return;
		case AST_POSITIVE_LOOKAHEAD:
			emit_str(pParams, "(?=");
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, ')');
			return;
		case AST_NEGATIVE_LOOKAHEAD:
			emit_str(pParams, "(?!");
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, ')');
			return;
		case AST_POSITIVE_LOOKBEHIND:
			emit_str(pParams, "(?<=");
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, ')');
			return;
		case AST_NEGATIVE_LOOKBEHIND:
			emit_str(pParams, "(?<!");
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, ')');
			return;
		case AST_POSITIVE_SET:
			emit_char(pParams, '[');
			pParams->bInSet = 1;
			translate(pTree->u.opr.op[0], pParams);
			pParams->bInSet = 0;
			emit_char(pParams, ']');
			return;
		case AST_NEGATIVE_SET:
			emit_str(pParams, "[^");
			pParams->bInSet = 1;
			translate(pTree->u.opr.op[0], pParams);
			pParams->bInSet = 0;
			emit_char(pParams, ']');
			return;
		case AST_RANGE:
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, '-');
			translate(pTree->u.opr.op[1], pParams);
			return;
		case AST_SET_ITEMS:
			translate(pTree->u.opr.op[0], pParams);
			translate(pTree->u.opr.op[1], pParams);
			return;
		case AST_BEGIN_END:
			emit_char(pParams, '^');
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, '$');
			return;
		case AST_BEGIN:
			emit_char(pParams, '^');
			translate(pTree->u.opr.op[0], pParams);
			return;
		case AST_END:
			translate(pTree->u.opr.op[0], pParams);
			emit_char(pParams, '$');
			return;
		}
	}
}

char* prescan(char const *s, char const *szExeName, int *bBegin, int *bEnd)
{
	char *retString = NULL;
	int len;
	
	*bBegin = *bEnd = 0;
	
	len = strlen(s);
	if ( len <= 0 )
	{
		fprintf(stderr, "Uso: %s regexp\nCon regexp stringa non vuota.\n", szExeName);
		return NULL;
	}
		
	if ( s[0] == '^' )
		*bBegin = 1;
		
	if ( s[len-1] == '$' )
		*bEnd = 1;
		
	if ( s[len-1] == '\\' )
	{
		fprintf(stderr, "Errore: Carattere \"backslash\" alla fine della riga\n");
		return NULL;		
	}
		
		
	if ( len >= 2 && s[len-2] == '\\' )
		*bEnd = 0;
		
	retString = (char*)malloc(sizeof(char) * (len + 1));
	if ( !retString )
	{
		fprintf(stderr, "Errore prescan: memoria insufficiente.\n");
		return NULL;
	}
	retString[0] = '\0';
	
	if ( *bBegin )
		strncpy(retString, s + 1, len + 1);
	else
		strncpy(retString, s, len + 1);
		
	len = strlen(retString);
		
	if ( *bEnd )
		retString[len - 1] = '\0';
	
	return retString;	
}

char* readLine(char const *szFileName, int lineNum)
{
	FILE *fp = NULL;
	char *line = NULL;
	size_t cap = 256;
	size_t len = 0;
	int currLine = 1;
	int ch;

	if ( lineNum < 1 )
		return NULL;

	fp = fopen(szFileName, "rb");
	if ( fp == NULL )
	{
		fprintf(stderr, "Errore nell'apertura del file '%s'.\n", szFileName);
		return NULL;
	}

	while ( currLine < lineNum && (ch = fgetc(fp)) != EOF )
	{
		if ( ch == '\n' )
			currLine++;
	}

	if ( currLine != lineNum )
	{
		fclose(fp);
		return NULL;
	}

	line = (char*)malloc(cap);
	if ( !line )
	{
		fprintf(stderr, "Memoria insufficiente.\n");
		fclose(fp);
		return NULL;
	}

	while ( (ch = fgetc(fp)) != EOF && ch != '\n' )
	{
		if ( ch == '\r' )
			continue;
		if ( len + 1 >= cap )
		{
			char *tmp;
			cap *= 2;
			tmp = (char*)realloc(line, cap);
			if ( !tmp )
			{
				fprintf(stderr, "Memoria insufficiente.\n");
				free(line);
				fclose(fp);
				return NULL;
			}
			line = tmp;
		}
		line[len++] = (char)ch;
	}

	line[len] = '\0';
	fclose(fp);
	return line;
}

int main ( int argc, char * argv[] )
{
	FILE *in = NULL;
	yyscan_t scanner = NULL;

	nodeType *pTree = NULL;
	MyLexParam lexParam;
	TranslateParams tParams;
	int countGroups = 0;
	
	int ret;
	int i;
	
	int exitCode = EXIT_SUCCESS;

	lexParam.pHT_UnicodeScripts = NULL;
	lexParam.pHT_UnicodeBlocks = NULL;
	lexParam.pHT_NamedGroups = NULL;
	frInit(&lexParam.fwdRefs);
	lexParam.dupNames = 0;
	lexParam.flagsStack = NULL;
	lexParam.flagsDepth = 0;
	lexParam.flagsCap = 0;
	
	if ( argc != 2 )
	{
		fprintf(stderr, "Uso: %s nomefile\n", argv[0]);
		return EXIT_FAILURE;
	}
	
	in = fopen(argv[1], "r");
	if ( in == NULL )
	{
		printf("Errore nell'apertura del file '%s'\n", argv[1]);
		return EXIT_FAILURE;
	}		
	
	lexParam.pHT_UnicodeScripts = (HashTable**)malloc(sizeof(HashTable*) * HT_SIZE);
	if ( !lexParam.pHT_UnicodeScripts )
	{
		fprintf(stderr, "Impossibile creare l'hashtable per unicode scripts.\n");
		return EXIT_FAILURE;		
	}
	for (i = 0; i < HT_SIZE; i++)
	{
		lexParam.pHT_UnicodeScripts[i] = NULL;
	}
	
	lexParam.pHT_UnicodeBlocks = (HashTable**)malloc(sizeof(HashTable*) * HT_SIZE);
	if ( !lexParam.pHT_UnicodeBlocks )
	{
		fprintf(stderr, "Impossibile creare l'hashtable per unicode blocks.\n");
		return EXIT_FAILURE;		
	}
	for (i = 0; i < HT_SIZE; i++)
	{
		lexParam.pHT_UnicodeBlocks[i] = NULL;
	}
	
	lexParam.pHT_NamedGroups = (HashTable**)malloc(sizeof(HashTable*) * HT_SIZE);
	if ( !lexParam.pHT_NamedGroups )
	{
		fprintf(stderr, "Impossibile creare l'hashtable per i gruppi con nome.\n");
		exitCode = EXIT_FAILURE;
		goto uscita;
	}
	for (i = 0; i < HT_SIZE; i++)
		lexParam.pHT_NamedGroups[i] = NULL;
		
	ret = initUnicodeScriptsTable(lexParam.pHT_UnicodeScripts);
	if ( ret != 1 )
		goto uscita;	
		
	ret = initUnicodeBlocksTable(lexParam.pHT_UnicodeBlocks);
	if ( ret != 1 )
		goto uscita;
	
	lexParam.szString[0] = '\0';
	lexParam.indexString = 0;
	
	lexParam.bFirstClass = 1;
				
	yylex_init_extra(&lexParam, &scanner);
	/* yy_scan_string(strNew, scanner); */
	yyset_in(in, scanner);
	
	initTranslateParams(&tParams);
	tParams.pHT_UnicodeBlocks = lexParam.pHT_UnicodeBlocks;
						
							
	ret = yyparse(scanner, &pTree, argv[1], &countGroups);
	if ( ret != 0 )
	{
		exitCode = EXIT_FAILURE;
		goto uscita;
	}
	
		
	if ( ret != 0 )
		goto uscita;
		

	if ( pTree == NULL )
	{
		goto uscita;
	}

	fprintf(stdout, "\n");
					
	translate(pTree, &tParams);
	
	flush_pending(&tParams, '\0');
	
	fprintf(stdout, "\n\n");
	
uscita:

	fclose(in);
	
	if ( NULL != lexParam.pHT_UnicodeScripts )
		htFree(lexParam.pHT_UnicodeScripts);
		
	if ( NULL != lexParam.pHT_UnicodeBlocks )
		htFree(lexParam.pHT_UnicodeBlocks);
		
	frFree(&lexParam.fwdRefs);

	if ( lexParam.pHT_NamedGroups )
		htFree(lexParam.pHT_NamedGroups);

	free(lexParam.flagsStack);
	
	if ( scanner )
		yylex_destroy(scanner);
		
	freeNode(pTree);
		
	return exitCode;
}


/*
int main ( int argc, char * argv[] )
{
	FILE *in = NULL;
	yyscan_t scanner;
	nodeType *pTree = NULL;
	MyLexParam lexParam;
	
	int ret;
	
	if ( argc != 2 )
	{
		fprintf(stderr, "Uso: %s regexp\n", argv[0]);
		return EXIT_FAILURE;
	}
	
	in = fopen(argv[1], "r");
	if ( in == NULL )
	{
		printf("Errore nell'apertura del file '%s'\n", argv[1]);
		return EXIT_FAILURE;
	}
	
	lexParam.bFirstClass = 1;
	
	yylex_init_extra(&lexParam, &scanner);
	yyset_in(in, scanner);
			
	ret = yyparse(scanner, &pTree);
		
	if ( ret != 0 )
		goto uscita;
		
	if ( pTree == NULL )
	{
		goto uscita;
	}
		
	translate(pTree);
	
	fprintf(stdout, "\n");
	
uscita:
	yylex_destroy(scanner);
	
	fclose(in);
	
	freeNode(pTree);
	
	return 0;
}
*/
