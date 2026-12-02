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
#include <string.h>

#include "symtab.h"
#include "ast.h"
#include "parser.h"
#include "lexer.h"

void printUnicodeProperties(int prop, int pos)
{
	char szNeg[256];
	
	if ( pos )
		strcpy(szNeg, " : ");
	else
		strcpy(szNeg, " diverso da ");
	
	fprintf(stdout, "un carattere unicode");
	switch ( prop )
	{
		case UPROP_Letter:
			fprintf(stdout, "%squalsiasi tipo di lettera di qualsiasi lingua", szNeg);
			break;
		case UPROP_Lowercase_Letter:
			fprintf(stdout, "%suna lettera minuscola che ha una variante in maiuscolo", szNeg);
			break;
		case UPROP_Uppercase_Letter:
			fprintf(stdout, "%suna lettera maiuscola che ha una variante in minuscolo", szNeg);
			break;
		case UPROP_Titlecase_Letter:
			fprintf(stdout, "%suna lettera maiuscola all'inizio di una parola /*(solo le forme titolo, come ǅ, non le normali maiuscole)*/", szNeg);
			break;
		case UPROP_Cased_Letter:
			fprintf(stdout, "%suna lettera che esiste in entrambe le varianti minuscolo/maiuscolo", szNeg);
			break;
		case UPROP_Modifier_Letter:
			fprintf(stdout, "%scarattere speciale usato come lettera", szNeg);
			break;
		case UPROP_Other_Letter:
			fprintf(stdout, "%suna lettera o un ideogramma che non ha varianti minuscolo/maiuscolo", szNeg);
			break;
		case UPROP_Mark:
			fprintf(stdout, "%scarattere destinato ad essere combinato con un altro /*(accento, dieresi, etc)*/", szNeg);
			break;
		case UPROP_Non_Spacing_Mark:
			fprintf(stdout, "%scarattere destinato ad essere combinato con un altro senza occupare ulteriore spazio /*(accento, dieresi, etc)*/ ", szNeg);
			break;
		case UPROP_Spacing_Combining_Mark:
			fprintf(stdout, "%scarattere destinato ad essere combinato con un altro che occupa ulteriore spazio /*(segni vocalici in molte lingue orientali)*/", szNeg);
			break;
		case UPROP_Enclosing_Mark:
			fprintf(stdout, "%scarattere che racchiude il carattere con cui viene combinato /*(cerchio, quadrato, keycap, etc)*/", szNeg);
			break;
		case UPROP_Separator:
			fprintf(stdout, "%squalsiasi tipo di spazio bianco o separatore non visibile", szNeg);
			break;
		case UPROP_Space_Separator:
			fprintf(stdout, "%scarattere separatore non visibile che occupa spazio", szNeg);
			break;
		case UPROP_Line_Separator:
			fprintf(stdout, "%sseparatore di linea /*U+2028*/", szNeg);
			break;
		case UPROP_Paragraph_Separator:
			fprintf(stdout, "%sseparatore di paragrafo /*U+2029*/", szNeg);
			break;
		case UPROP_Symbol:
			fprintf(stdout, "%sun simbolo qualsiasi /*(simboli matematici, simboli di valuta, segni grafici decorativi, etc)*/", szNeg);
			break;
		case UPROP_Math_Symbol:
			fprintf(stdout, "%squalsiasi simbolo matematico", szNeg);
			break;
		case UPROP_Currency_Symbol:
			fprintf(stdout, "%squalsiasi simbolo di valuta", szNeg);
			break;
		case UPROP_Modifier_Symbol:
			fprintf(stdout, "%sun carattere di combinazione /*(usato come carattere a sé, come ^ o ¨)*/", szNeg);
			break;
		case UPROP_Other_Symbol:
			fprintf(stdout, "%svari simboli che non sono simboli matematici o di valuta o di combinazione", szNeg);
			break;
		case UPROP_Number:
			fprintf(stdout, "%squalsiasi tipo di carattere numerico in qualsiasi script", szNeg);
			break;
		case UPROP_Decimal_Digit_Number:
			fprintf(stdout, "%suna cifra da zero a nove in qualsiasi script tranne script ideografici", szNeg);
			break;
		case UPROP_Letter_Number:
			fprintf(stdout, "%sun numero simile a una lettera /*(ad esempio un numero romano)*/", szNeg);
			break;
		case UPROP_Other_Number:
			fprintf(stdout, "%suna cifra in apice o pedice o un numero che non sia una cifra da zero a nove /*(esclusi i numeri da script ideografici)*/", szNeg);
			break;
		case UPROP_Punctuation:
			fprintf(stdout, "%squalsiasi carattere di punteggiatura", szNeg);
			break;
		case UPROP_Dash_Punctuation:
			fprintf(stdout, "%squalsiasi tipo di trattino o lineetta", szNeg);
			break;
		case UPROP_Open_Punctuation:
			fprintf(stdout, "%squalsiasi tipo di parentesi aperta", szNeg);
			break;
		case UPROP_Close_Punctuation:
			fprintf(stdout, "%squalsiasi tipo di parentesi chiusa", szNeg);
			break;
		case UPROP_Initial_Punctuation:
			fprintf(stdout, "%squalsiasi tipo di virgolette aperte", szNeg);
			break;
		case UPROP_Final_Punctuation:
			fprintf(stdout, "%squalsiasi tipo di virgolette chiuse", szNeg);
			break;
		case UPROP_Connector_Punctuation:
			fprintf(stdout, "%sun carattere di connessione /*(come una sottolineatura che connette parole)*/", szNeg);
			break;
		case UPROP_Other_Punctuation:
			fprintf(stdout, "%squalsiasi tipo di carattere di punteggiatura che non sia un trattino o parentesi o citazione o di connessione", szNeg);
			break;
		case UPROP_Other:
			fprintf(stdout, "%scaratteri di controllo invisibili e code point non utilizzati", szNeg);
			break;
		case UPROP_Control:
			fprintf(stdout, "%scarattere di controllo ascii /*0x00–0x1F*/ o Latin1 /*0x80–0x9F*/", szNeg);
			break;
		case UPROP_Format:
			fprintf(stdout, "%sindicatore di formattazione non visibile", szNeg);
			break;
		case UPROP_Private_Use:
			fprintf(stdout, "%sriservato per uso privato", szNeg);
			break;
		case UPROP_Surrogate:
			fprintf(stdout, "%ssurrogati in codifica utf16", szNeg);
			break;
		case UPROP_Unassigned:
			fprintf(stdout, "%squalsiasi code point a cui non è stato assegnato nessun carattere", szNeg);
			break;
	}
}

/* "N", "N a M" oppure "almeno N" ripetizioni di op[2] */
static void printRepRange(nodeType *pTree, TranslateParams *pParams)
{
	if ( pTree->u.opr.op[1]->u.con.value.iVal < 0 )
	{
		fprintf(stdout, "almeno ");
		translate(pTree->u.opr.op[0], pParams);
	}
	else if ( pTree->u.opr.op[0]->u.con.value.iVal == pTree->u.opr.op[1]->u.con.value.iVal )
	{
		translate(pTree->u.opr.op[0], pParams);
	}
	else
	{
		translate(pTree->u.opr.op[0], pParams);
		fprintf(stdout, " a ");
		translate(pTree->u.opr.op[1], pParams);
	}
	fprintf(stdout, " ripetizioni di ");
	translate(pTree->u.opr.op[2], pParams);
}

static void printFlagsComment(const char *flags)
{
	int i = 0;
	int neg = 0;
	int first = 1;

	fprintf(stdout, " /*(");
	while ( flags[i] )
	{
		if ( flags[i] == '-' )
		{
			neg = 1;
			i++;
			continue;
		}
		if ( !first )
			fprintf(stdout, ", ");
		first = 0;
		if ( neg )
			fprintf(stdout, "disattiva ");
		switch ( flags[i] )
		{
			case 'i': fprintf(stdout, "ignora maiuscole/minuscole"); break;
			case 'm': fprintf(stdout, "multilinea"); break;
			case 's': fprintf(stdout, "punto include nuova linea"); break;
			case 'x': fprintf(stdout, "modalità estesa"); break;
			case 'U': fprintf(stdout, "quantificatori non avidi"); break;
			case 'J': fprintf(stdout, "nomi di gruppo duplicati"); break;
		}
		i++;
	}
	fprintf(stdout, ")*/");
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
				int needEscape = 0;
				if ( !pParams->bInSet )
				{
					switch (c)
					{
						case '.': case '*': case '+': case '?':
						case '(': case ')': case '[': case ']':
						case '{': case '}': case '|': case '^':
						case '$': case '\\':
							needEscape = 1;
							break;
					}
				}
				if ( c == '\\' || c == '"' )
					needEscape = 1;
				if ( needEscape )
					fprintf(stdout, "\"\\%c\"", c);
				else
					fprintf(stdout, "\"%c\"", c);
			}
			else
			{
				fprintf(stdout, "\"%s\"", s);
			}
		}
		else if ( pTree->type1 == AST_CONTROL_CHAR )
		{
			char c = pTree->u.con.value.cVal;
			/* virgolette e barra vanno protette all'interno della stringa */
			fprintf(stdout, "un carattere ascii di controllo \"%s%c\"", (c == '"' || c == '\\') ? "\\" : "", c);
		}
		else if ( pTree->type1 == AST_RECURSE )
		{
			if ( pTree->u.con.value.iVal == 0 )
				fprintf(stdout, "ricorsione sull'intera espressione");
			else
				fprintf(stdout, "chiamata a gruppo %d", pTree->u.con.value.iVal);
		}
		else if ( pTree->type1 == AST_REL_RECURSE )
		{
			fprintf(stdout, "chiamata a gruppo relativo %+d", pTree->u.con.value.iVal);
		}
		else if ( pTree->type1 == AST_NAMED_RECURSE )
		{
			fprintf(stdout, "chiamata a gruppo \"%s\"", pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_BACKTRACK_VERB )
		{
			const char *s = pTree->u.con.value.strVal;
			const char *colon = strchr(s, ':');

			if ( !colon )
				fprintf(stdout, "controllo backtracking \"%s\"", s);
			else
			{
				fprintf(stdout, "controllo backtracking \"%.*s\" con nome \"", (int)(colon - s), s);
				for ( s = colon + 1; *s; s++ )
				{
					/* virgolette e barra vanno protette all'interno della stringa */
					if ( *s == '"' || *s == '\\' )
						fputc('\\', stdout);
					fputc(*s, stdout);
				}
				fputc('"', stdout);
			}
		}
		else if ( pTree->type1 == AST_COND_GROUP_NUM )
		{
			fprintf(stdout, "gruppo %d", pTree->u.con.value.iVal);
		}
		else if ( pTree->type1 == AST_COND_GROUP_REL )
		{
			fprintf(stdout, "gruppo relativo %+d", pTree->u.con.value.iVal);
		}
		else if ( pTree->type1 == AST_COND_GROUP_NAME )
		{
			fprintf(stdout, "gruppo \"%s\"", pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_COND_RECURSE )
		{
			fprintf(stdout, "ricorsione");
		}
		else if ( pTree->type1 == AST_COND_NAMED_RECURSE )
		{
			fprintf(stdout, "ricorsione gruppo \"%s\"", pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_COND_DEFINE )
		{
			fprintf(stdout, "DEFINE");
		}
		else if ( pTree->type1 == AST_NAMED_BACKREF )
		{
			fprintf(stdout, "riferimento a gruppo \"%s\" /*(lo stesso testo catturato dal gruppo \"%s\")*/",
					pTree->u.con.value.strVal, pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_INLINE_FLAGS )
		{
			fprintf(stdout, "opzioni \"%s\"", pTree->u.con.value.strVal);
			printFlagsComment(pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_ANCHOR_STR_BEGIN )
		{
			fprintf(stdout, "inizio assoluto della stringa");
		}
		else if ( pTree->type1 == AST_ANCHOR_BEGIN )
		{
			fprintf(stdout, "inizio della linea /*(o stringa)*/");
		}
		else if ( pTree->type1 == AST_ANCHOR_END )
		{
			fprintf(stdout, "fine della linea /*(o stringa)*/");
		}
		else if ( pTree->type1 == AST_ANCHOR_STR_BEGIN )
		{
			fprintf(stdout, "inizio assoluto della stringa");
		}
		else if ( pTree->type1 == AST_ANCHOR_STR_END )
		{
			fprintf(stdout, "fine assoluta della stringa");
		}
		else if ( pTree->type1 == AST_ANCHOR_STR_END_NL )
		{
			fprintf(stdout, "fine della stringa /*(o prima dell'ultima nuova linea)*/");
		}
		else if ( pTree->type1 == AST_ANCHOR_STR_END )
		{
			fprintf(stdout, "fine assoluta della stringa");
		}
		else if ( pTree->type1 == AST_ANCHOR_STR_END_NL )
		{
			fprintf(stdout, "fine della stringa /*(o prima dell'ultima nuova linea)*/");
		}
		else if ( pTree->type1 == AST_ANY )
		{
			fprintf(stdout, "qualunque carattere tranne nuova linea");
		}
		else if ( pTree->type1 == AST_UNICODE_ANY )
		{
			fprintf(stdout, "qualunque carattere unicode /*(un grafema: il carattere con gli eventuali segni combinati, anche nuova linea)*/");
		}								
		else if ( pTree->type1 == AST_UNICODE_SCRIPT )
		{
			fprintf(stdout, "un carattere unicode che appartenga alla lingua %s", pTree->u.con.value.strVal);
		}								
		else if ( pTree->type1 == AST_UNICODE_SCRIPT_NEG )
		{
			fprintf(stdout, "un carattere unicode che non appartenga alla lingua %s", pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_UNICODE_BLOCK )
		{
			const UnicodeBlockInfo *pInfo = findUnicodeBlock(pTree->u.con.value.strVal);
			if ( pInfo )
				fprintf(stdout, "un carattere unicode nel blocco %s /*(da %s a %s)*/", pInfo->name, pInfo->from, pInfo->to);
			else
				fprintf(stdout, "un carattere unicode nel blocco %s", pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_UNICODE_BLOCK_NEG )
		{
			const UnicodeBlockInfo *pInfo = findUnicodeBlock(pTree->u.con.value.strVal);
			if ( pInfo )
				fprintf(stdout, "un carattere unicode che non appartenga al blocco %s /*(da %s a %s)*/", pInfo->name, pInfo->from, pInfo->to);
			else
				fprintf(stdout, "un carattere unicode che non appartenga al blocco %s", pTree->u.con.value.strVal);
		}												
		else if ( pTree->type1 == AST_POSIX_ALNUM )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere alfanumerico");
			else
				fprintf(stdout, "un carattere non alfanumerico");
		}				
		else if ( pTree->type1 == AST_POSIX_ALPHA )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere alfabetico");
			else
				fprintf(stdout, "un carattere non alfabetico");
		}	
		else if ( pTree->type1 == AST_POSIX_ASCII )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere ascii");
			else
				fprintf(stdout, "un carattere non ascii");
		}
		else if ( pTree->type1 == AST_POSIX_BLANK )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere di spazio o tabulazione");
			else
				fprintf(stdout, "un carattere diverso da spazio e tabulazione");
		}
		else if ( pTree->type1 == AST_POSIX_CNTRL )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere di controllo");
			else
				fprintf(stdout, "un carattere non di controllo");
		}
		else if ( pTree->type1 == AST_POSIX_DIGIT )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere numerico");
			else
				fprintf(stdout, "un carattere non numerico");
		}
		else if ( pTree->type1 == AST_POSIX_GRAPH )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere visibile");
			else
				fprintf(stdout, "un carattere non visibile");
		}
		else if ( pTree->type1 == AST_POSIX_LOWER )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "una lettera minuscola");
			else
				fprintf(stdout, "una lettera non minuscola");
		}
		else if ( pTree->type1 == AST_POSIX_PRINT )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere stampabile");
			else
				fprintf(stdout, "un carattere non stampabile");
		}
		else if ( pTree->type1 == AST_POSIX_PUNCT )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere di punteggiatura");
			else
				fprintf(stdout, "un carattere non di punteggiatura");
		}
		else if ( pTree->type1 == AST_POSIX_SPACE )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "qualunque spazio bianco /*(compresa nuova linea)*/");
			else
				fprintf(stdout, "un carattere diverso da qualunque spazio bianco /*(compresa nuova linea)*/");
		}
		else if ( pTree->type1 == AST_POSIX_UPPER )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "una lettera maiuscola");
			else
				fprintf(stdout, "una lettera non maiuscola");
		}
		else if ( pTree->type1 == AST_POSIX_WORD )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere alfanumerico o di sottolineatura");
			else
				fprintf(stdout, "un carattere diverso da alfanumerico e sottolineatura");
		}		
		else if ( pTree->type1 == AST_POSIX_XDIGIT )
		{
			if ( pTree->u.con.value.cVal != '^' )
				fprintf(stdout, "un carattere esadecimale");
			else
				fprintf(stdout, "un carattere non esadecimale");
		}		
		else if ( pTree->type1 == AST_INTEGER )
		{
			fprintf(stdout, "%d", pTree->u.con.value.iVal);
		}
		else if ( pTree->type1 == AST_OCTAL )
		{
			fprintf(stdout, "un carattere corrispondente al codice ottale %s", pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_OCTAL_BRACE )
		{
			fprintf(stdout, "un carattere corrispondente al codice ottale {%s}", pTree->u.con.value.strVal);
		}
		else if ( pTree->type1 == AST_NEWLINE_SEQ )
		{
			fprintf(stdout, "una sequenza di nuova linea");
		}
		else if ( pTree->type1 == AST_NON_NEWLINE )
		{
			fprintf(stdout, "un carattere diverso da nuova linea");
		}		
		else if ( pTree->type1 == AST_HEX )
		{
			fprintf(stdout, "un carattere corrispondente al codice esadecimale {%s}", pTree->u.con.value.strVal);
		}				
		else if ( pTree->type1 == AST_UNICODE )
		{
			fprintf(stdout, "un carattere corrispondente al codice unicode {%s}", pTree->u.con.value.strVal);
		}						
		else if ( pTree->type1 == AST_UNICODE_PROP )
		{
			if ( pTree->u.con.value.iVal < 0 )
				printUnicodeProperties(-pTree->u.con.value.iVal, 0);
			else
				printUnicodeProperties(pTree->u.con.value.iVal, 1);
		}						
		else if ( pTree->type1 == AST_NUL )
		{
			fprintf(stdout, "un carattere nullo /*(NUL byte)*/");
		}		
		else if ( pTree->type1 == AST_BACKREF )
		{
			fprintf(stdout, "gruppo %d /*(lo stesso testo catturato dal gruppo %d)*/", pTree->u.con.value.iVal, pTree->u.con.value.iVal);
		}
		else if ( pTree->type1 == AST_EMPTY )
		{
			fprintf(stdout, "vuoto");
		}	
		else if ( pTree->type1 == AST_SPECIALCHAR )
		{
			switch (pTree->u.con.value.cVal)
			{
				case 't':
					fprintf(stdout, "un carattere di tabulazione");
					break;
				case 'v':
					fprintf(stdout, "un carattere di tabulazione verticale");
					break;				
				case 'r':
					fprintf(stdout, "un carattere di ritorno a capo");
					break;				
				case 'n':
					fprintf(stdout, "un carattere di nuova linea");
					break;								
				case 'f':
					fprintf(stdout, "un carattere di avanzamento del modulo");
					break;
				case 'a':
					fprintf(stdout, "un carattere di alert /*(suono: BEL)*/");
					break;
				case 'e':
					fprintf(stdout, "un carattere di escape /*(ESC)*/");
					break;					
				case '<':
					if ( !pParams->bInSet )
						fprintf(stdout, "un inizio di parola /*(una posizione: non consuma caratteri)*/");
					else
						fprintf(stdout, "\"<\"");
					break;
				case '>':
					if ( !pParams->bInSet )
						fprintf(stdout, "una fine di parola /*(una posizione: non consuma caratteri)*/");
					else
						fprintf(stdout, "\">\"");
					break;
				case 'b':
					if ( !pParams->bInSet )
						fprintf(stdout, "un confine di parola /*(la posizione dove una parola inizia o finisce: non consuma caratteri)*/");
					else
						fprintf(stdout, "un carattere di backspace");
					break;
				case 'B':
					if ( !pParams->bInSet )
						fprintf(stdout, "una posizione che non sia un confine di parola");
					else
						fprintf(stdout, "\"B\"");
					break;
				case 'h':
					fprintf(stdout, "uno spazio bianco orizzontale");
					break;
				case 'H':
					fprintf(stdout, "un carattere diverso da spazi bianchi orizzontali");
					break;
				case 'V':
					fprintf(stdout, "un carattere diverso da spazi bianchi verticali");
					break;
				case 'd':
					fprintf(stdout, "un carattere numerico");
					break;																
				case 'D':
					fprintf(stdout, "un carattere non numerico");
					break;																				
				case 's':
					fprintf(stdout, "qualsiasi spazio bianco /*(tabulazione, ritorno a capo, etc)*/");
					break;																				
				case 'S':
					fprintf(stdout, "un carattere qualsiasi tranne spazi bianchi /*(tabulazioni, ritorno a capo, etc)*/");
					break;																								
				case 'w':
					fprintf(stdout, "un carattere alfanumerico o di sottolineatura");
					break;																								
				case 'W':
					fprintf(stdout, "un carattere che non sia né alfanumerico né di sottolineatura");
					break;																												
			}
		}
		return;
    case typeOpr:
		{			
			switch(pTree->u.opr.oper)
			{
			case AST_OR:
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\noppure\n");
				translate(pTree->u.opr.op[1], pParams);
				return;
			case AST_REL_BACKREF:
				fprintf(stdout, "gruppo relativo %+d /*(lo stesso testo catturato dal gruppo %d)*/",
						pTree->u.opr.op[0]->u.con.value.iVal, pTree->u.opr.op[1]->u.con.value.iVal);
				return;
			case AST_CONCATENATION:
				translate(pTree->u.opr.op[0], pParams);
				if ( !(pTree->u.opr.op[1]->type == typeOpr &&
					  (pTree->u.opr.op[1]->u.opr.oper == AST_POSITIVE_LOOKAHEAD ||
					   pTree->u.opr.op[1]->u.opr.oper == AST_NEGATIVE_LOOKAHEAD ||
					   pTree->u.opr.op[1]->u.opr.oper == AST_POSITIVE_LOOKBEHIND ||
					   pTree->u.opr.op[1]->u.opr.oper == AST_NEGATIVE_LOOKBEHIND)) )
				{
					fprintf(stdout, "\nseguito da ");
				}
				translate(pTree->u.opr.op[1], pParams);
				return;
			case AST_STAR:
				fprintf(stdout, "zero o più ");
				translate(pTree->u.opr.op[0], pParams);
				return;
			case AST_PLUS:
				fprintf(stdout, "uno o più ");
				translate(pTree->u.opr.op[0], pParams);						
				return;
			case AST_QUESTION:
				fprintf(stdout, "zero o uno ");
				translate(pTree->u.opr.op[0], pParams);						
				return;
			case AST_REPRANGE:
				printRepRange(pTree, pParams);
				return;
			case AST_LAZY_STAR:
				fprintf(stdout, "zero o più ");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, " riluttante /*(fino alla corrispondenza più vicina)*/");
				return;
			case AST_LAZY_PLUS:
				fprintf(stdout, "uno o più ");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, " riluttante /*(fino alla corrispondenza più vicina)*/");
				return;
			case AST_LAZY_QUESTION:
				fprintf(stdout, "zero o uno ");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, " riluttante /*(fino alla corrispondenza più vicina)*/");
				return;
			case AST_LAZY_REPRANGE:
				printRepRange(pTree, pParams);
				fprintf(stdout, " riluttante /*(fino alla corrispondenza più vicina)*/");
				return;
			case AST_POSSESSIVE_STAR:
				fprintf(stdout, "zero o più ");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, " possessivo /*(non restituisce i caratteri già presi: niente backtracking)*/");
				return;
			case AST_POSSESSIVE_PLUS:
				fprintf(stdout, "uno o più ");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, " possessivo /*(non restituisce i caratteri già presi: niente backtracking)*/");
				return;
			case AST_POSSESSIVE_QUESTION:
				fprintf(stdout, "zero o uno ");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, " possessivo /*(non restituisce i caratteri già presi: niente backtracking)*/");
				return;
			case AST_POSSESSIVE_REPRANGE:
				printRepRange(pTree, pParams);
				fprintf(stdout, " possessivo /*(non restituisce i caratteri già presi: niente backtracking)*/");
				return;
			case AST_NONCAP_GROUP:
				fprintf(stdout, "\ngruppo non catturante (\n");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\n) ");
				return;							
			case AST_GROUP:
				fprintf(stdout, "\n(\n");
				translate(pTree->u.opr.op[0], pParams);		
				fprintf(stdout, "\n) ");
				return;	
			case AST_NAMED_GROUP:
				fprintf(stdout, "\ngruppo \"%s\" (\n", pTree->u.opr.op[0]->u.con.value.strVal);
				translate(pTree->u.opr.op[1], pParams);
				fprintf(stdout, "\n) ");
				return;	
			case AST_FLAGS_GROUP:
				fprintf(stdout, "\ngruppo con opzioni \"%s\"", pTree->u.opr.op[0]->u.con.value.strVal);
				printFlagsComment(pTree->u.opr.op[0]->u.con.value.strVal);
				fprintf(stdout, " (\n");
				translate(pTree->u.opr.op[1], pParams);
				fprintf(stdout, "\n) ");
				return;
			case AST_ATOMIC_GROUP:
				fprintf(stdout, "\ngruppo atomico (\n");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\n) /*(niente backtracking all'interno)*/ ");
				return;
			case AST_BRANCH_RESET_GROUP:
				fprintf(stdout, "\ngruppo con numerazione condivisa (\n");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\n) /*(i rami alternativi riprendono gli stessi numeri di gruppo)*/ ");
				return;
			case AST_CONDITIONAL:
				fprintf(stdout, "\nse condizione (\n");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\n) allora (\n");
				translate(pTree->u.opr.op[1], pParams);
				if ( pTree->u.opr.nops == 3 )
				{
					fprintf(stdout, "\n) altrimenti (\n");
					translate(pTree->u.opr.op[2], pParams);
				}
				fprintf(stdout, "\n) ");
				return;
			case AST_KAPPA:
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\nma il match restituito sarà\n");
				translate(pTree->u.opr.op[1], pParams);
				fprintf(stdout, "\n");
				return;
			case AST_POSITIVE_LOOKAHEAD:
				fprintf(stdout, " se e solo se seguito da\n(\n");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\n)");
				return;
			case AST_NEGATIVE_LOOKAHEAD:
				fprintf(stdout, " se e solo se non seguito da\n(\n");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\n)");
				return;
			case AST_POSITIVE_LOOKBEHIND:
				fprintf(stdout, " se e solo se preceduto da\n(\n");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\n)");			
				return;
			case AST_NEGATIVE_LOOKBEHIND:
				fprintf(stdout, " se e solo se non preceduto da\n(\n");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, "\n)");			
				return;				
			case AST_POSITIVE_SET:
				fprintf(stdout, "un carattere nell'insieme [");
				pParams->bInSet = 1;
				translate(pTree->u.opr.op[0], pParams);									
				pParams->bInSet = 0;
				fprintf(stdout, "] ");
				return;
			case AST_NEGATIVE_SET:
				fprintf(stdout, "un carattere non nell'insieme [");
				pParams->bInSet = 1;
				translate(pTree->u.opr.op[0], pParams);									
				pParams->bInSet = 0;
				fprintf(stdout, "] ");
				return;
			case AST_RANGE:
				fprintf(stdout, "un carattere tra ");
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, " e ");
				translate(pTree->u.opr.op[1], pParams);			
				/* fprintf(stdout, "]"); */
				return;
			case AST_SET_ITEMS:
				translate(pTree->u.opr.op[0], pParams);
				fprintf(stdout, ", ");
				translate(pTree->u.opr.op[1], pParams);
				return;
			}
		}
    }    
}

char* prescan(char const *s, char const *szExeName)
{
	char *retString = NULL;
	int len;
	int n = 0;
	
	len = strlen(s);
	if ( len <= 0 )
	{
		fprintf(stderr, "Uso: %s regexp\nCon regexp stringa non vuota.\n", szExeName);
		return NULL;
	}
		
	/*
	 * Ogni barra deve essere seguita da un carattere. Si scorre la stringa perche'
	 * "\\c\\" e' valido: la seconda barra e' l'argomento di "\\c".
	 */
	while ( n < len )
	{
		if ( s[n] != '\\' )
		{
			n++;
			continue;
		}
		if ( n + 1 >= len )
		{
			fprintf(stderr, "Errore: Carattere \"backslash\" alla fine della riga\n");
			return NULL;
		}
		n += ( s[n+1] == 'c' && n + 2 < len ) ? 3 : 2;
	}
		
	retString = (char*)malloc(sizeof(char) * (len + 1));
	if ( !retString )
	{
		fprintf(stderr, "Errore prescan: memoria insufficiente.\n");
		return NULL;
	}
	strcpy(retString, s);
	
	return retString;	
}

/*
 * Se l'espressione non ha alternative al livello principale, le ancore ^ iniziale
 * e $ finale valgono per tutta l'espressione: le toglie dall'albero, cosi' da
 * poterle descrivere nell'intestazione. In tutti gli altri casi restano al loro
 * posto e vengono tradotte da translate().
 */
static nodeType* extractAnchor(nodeType *pTree, int anchorType, int side, int *bFound)
{
	nodeType **ppNode = &pTree;
	nodeType *pParent;
	
	while ( (*ppNode)->type == typeOpr && (*ppNode)->u.opr.oper == AST_CONCATENATION )
	{
		pParent = *ppNode;
		if ( pParent->u.opr.op[side]->type == typeCon && pParent->u.opr.op[side]->type1 == anchorType )
		{
			/* la concatenazione viene sostituita dall'altro suo operando (l'arena libera tutto a fine main) */
			*ppNode = pParent->u.opr.op[1 - side];
			*bFound = 1;
			break;
		}
		ppNode = &(pParent->u.opr.op[side]);
	}
	
	return pTree;
}

static void print_header_comment(const char *pat)
{
	fprintf(stdout, "\n# L'espressione regolare '");
	for ( ; *pat; pat++ )
	{
		if ( *pat == '\n' )
			fputs("\\n", stdout);
		else if ( *pat == '\r' )
			fputs("\\r", stdout);
		else
			fputc(*pat, stdout);
	}
	fprintf(stdout, "' si legge:\n\n");
}

int main ( int argc, char * argv[] )
{
	yyscan_t scanner = NULL;
	nodeType *pTree = NULL;
	MyLexParam lexParam;
	TranslateParams tParams;
	int bBegin = 0, bEnd = 0;
	char *strNew = NULL;
	int countGroups = 0;
	
	
	int ret;
	int i;
	
	int exitCode = EXIT_SUCCESS;
	
	lexParam.pHT_NamedGroups = NULL;
	frInit(&lexParam.fwdRefs);
	lexParam.dupNames = 0;
	lexParam.flagsStack = NULL;
	lexParam.flagsDepth = 0;
	lexParam.flagsCap = 0;
	lexParam.groupNames = NULL;
	lexParam.groupNamesCap = 0;
	lexParam.xMode = 0;
	lexParam.xStack = NULL;
	lexParam.xDepth = 0;
	lexParam.xCap = 0;
	lexParam.uniNeg = 0;
	arenaInit(&lexParam.arena, 4096);
	
	if ( argc != 2 )
	{
		fprintf(stderr, "Uso: %s regexp\n", argv[0]);
		return EXIT_FAILURE;
	}
	
	strNew = prescan(argv[1], argv[0]);
	if ( strNew == NULL )
		return EXIT_FAILURE;

	if ( strcmp(argv[1], "^$") == 0 )
	{
		print_header_comment(argv[1]);
		fprintf(stdout, "linea /*(o stringa)*/ vuota\n\n");
		free(strNew);
		return 0;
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
						

	lexParam.bFirstClass = 1;
			
	yylex_init_extra(&lexParam, &scanner);
	
	yy_scan_string(strNew, scanner);
	
	yyset_lineno(1, scanner);
	yyset_column(0, scanner);
	
	initTranslateParams(&tParams);
						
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

	print_header_comment(argv[1]);
	
	pTree = extractAnchor(pTree, AST_ANCHOR_BEGIN, 0, &bBegin);
	pTree = extractAnchor(pTree, AST_ANCHOR_END, 1, &bEnd);
	
	if ( bBegin && bEnd )
		fprintf(stdout, "all'inizio e alla fine della linea /*(o stringa)*/ :\n");
	else if ( bBegin )
		fprintf(stdout, "all'inizio della linea /*(o stringa) */ :\n");
	else if ( bEnd )
		fprintf(stdout, "alla fine della linea /*(o stringa) */ :\n");
		
	translate(pTree, &tParams);
	
	fprintf(stdout, "\n");
	
uscita:


	frFree(&lexParam.fwdRefs);

	if ( lexParam.pHT_NamedGroups )
		htFree(lexParam.pHT_NamedGroups);

	free(lexParam.flagsStack);
	free(lexParam.groupNames);
	free(lexParam.xStack);
		
	if ( scanner )
		yylex_destroy(scanner);
		
	arenaFree(&lexParam.arena);
	
	free(strNew);
	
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
