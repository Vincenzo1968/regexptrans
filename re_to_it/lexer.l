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

%option reentrant
%option extra-type="MyLexParam *"
%option bison-bridge
%option bison-locations
%option yylineno
%option nounput 
%option noinput 
%option noyywrap
%option noyyalloc
%option noyyrealloc
%option noyyfree
%option noread
%option nounistd
%option always-interactive
%option outfile="lexer.c" header-file="lexer.h"

%top{
#pragma GCC diagnostic ignored "-Wsign-compare"
}

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <errno.h>
#include <limits.h>

#include "ast.h"
#include "parser.h"

#define YY_EXIT_FAILURE ( (void)yyscanner, 2 )

#define YY_USER_ACTION yyget_lloc(yyscanner)->first_line = yyget_lloc(yyscanner)->last_line = yylineno; \
yyget_lloc(yyscanner)->first_column = yycolumn; yyget_lloc(yyscanner)->last_column = yycolumn+yyleng-1; \
yycolumn += yyleng;

static char *dup_slice(const char *s, int start, int len)
{
	char *p = (char*)malloc((size_t)len + 1);
	if ( p )
	{
		memcpy(p, s + start, (size_t)len);
		p[len] = '\0';
	}
	return p;
}

/* converte il numero (con eventuale segno); restituisce 0 se non sta in un int */
static int parse_number(const char *s, int *pValue)
{
	long n;

	errno = 0;
	n = strtol(s, NULL, 10);
	if ( errno == ERANGE || n > INT_MAX || n < -INT_MAX )
	{
		fprintf(stderr, "Errore: numero troppo grande.\n");
		return 0;
	}
	*pValue = (int)n;
	return 1;
}

static void push_x_mode(MyLexParam *p)
{
	if ( p->xDepth >= p->xCap )
	{
		int newCap = (p->xCap == 0) ? 16 : p->xCap * 2;
		int *tmp;
		if ( newCap < p->xCap )
			return;
		tmp = (int *)realloc(p->xStack, (size_t)newCap * sizeof(int));
		if ( !tmp )
			return;
		p->xStack = tmp;
		p->xCap = newCap;
	}
	p->xStack[p->xDepth++] = p->xMode;
}

static void pop_x_mode(MyLexParam *p)
{
	if ( p->xDepth > 0 )
		p->xMode = p->xStack[--p->xDepth];
}

static void apply_x_flag(int *pXMode, const char *s)
{
	int neg = 0;
	if ( !s )
		return;
	for ( ; *s; s++ )
	{
		if ( *s == '-' )
			neg = 1;
		else if ( *s == 'x' )
			*pXMode = neg ? 0 : 1;
	}
}

#define RETURN_NUMBER(text, token) \
	do { \
		if ( !parse_number((text), &(yylval->iValue)) ) \
			return T_NUMBER_TOO_BIG; \
		return (token); \
	} while ( 0 )
%}

%x reprange
%x class
%x literal
%x uni
%x unineg
%x ext_comment

UTF8_2  [\xC2-\xDF][\x80-\xBF]
UTF8_3  \xE0[\xA0-\xBF][\x80-\xBF]|[\xE1-\xEC\xEE\xEF][\x80-\xBF]{2}|\xED[\x80-\x9F][\x80-\xBF]
UTF8_4  \xF0[\x90-\xBF][\x80-\xBF]{2}|[\xF1-\xF3][\x80-\xBF]{3}|\xF4[\x80-\x8F][\x80-\xBF]{2}
UTF8_CH {UTF8_2}|{UTF8_3}|{UTF8_4}

%%
"(?="				{push_x_mode(yyextra); return T_OPEN_POSITIVE_LOOKAHEAD;}
"(?!"				{push_x_mode(yyextra); return T_OPEN_NEGATIVE_LOOKAHEAD;}
"(?<="				{push_x_mode(yyextra); return T_OPEN_POSITIVE_LOOKBEHIND;}
"(?<!"				{push_x_mode(yyextra); return T_OPEN_NEGATIVE_LOOKBEHIND;}
"(?:"				{push_x_mode(yyextra); return T_OPEN_NONCAP_GROUP;}
"(?>"				{push_x_mode(yyextra); return T_OPEN_ATOMIC_GROUP;}
"(?|"				{push_x_mode(yyextra); return T_OPEN_BRANCH_RESET_GROUP;}
"(?R)"				|
"(?0)"				{yylval->iValue = 0; return T_RECURSE;}
"(?"[1-9][0-9]*")"	{RETURN_NUMBER(yytext + 2, T_RECURSE);}
"(?"[+-][1-9][0-9]*")"	{RETURN_NUMBER(yytext + 2, T_REL_RECURSE);}
"(?&"[A-Za-z_][A-Za-z0-9_]*")"	{
									yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
									return T_NAMED_RECURSE;
								}
"(?P>"[A-Za-z_][A-Za-z0-9_]*")"	{
									yylval->strValue = dup_slice(yytext, 4, yyleng - 5);
									return T_NAMED_RECURSE;
								}
"(?("[1-9][0-9]*")"	{push_x_mode(yyextra); RETURN_NUMBER(yytext + 3, T_OPEN_COND_NUM);}
"(?("[+-][1-9][0-9]*")"	{push_x_mode(yyextra); RETURN_NUMBER(yytext + 3, T_OPEN_COND_REL);}
"(?("<[A-Za-z_][A-Za-z0-9_]*">)"	{
										push_x_mode(yyextra);
										yylval->strValue = dup_slice(yytext, 4, yyleng - 6);
										return T_OPEN_COND_QUOTED_NAME;
									}
"(?('"[A-Za-z_][A-Za-z0-9_]*"')"	{
										push_x_mode(yyextra);
										yylval->strValue = dup_slice(yytext, 4, yyleng - 6);
										return T_OPEN_COND_QUOTED_NAME;
									}
"(?("(R|0)")"		{push_x_mode(yyextra); return T_OPEN_COND_RECURSE;}
"(?(R&"[A-Za-z_][A-Za-z0-9_]*")"	{
										push_x_mode(yyextra);
										yylval->strValue = dup_slice(yytext, 5, yyleng - 6);
										return T_OPEN_COND_NAMED_RECURSE;
									}
"(?(DEFINE)"		{push_x_mode(yyextra); return T_OPEN_COND_DEFINE;}
"(?("[A-Za-z_][A-Za-z0-9_]*")"	{
									push_x_mode(yyextra);
									yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
									return T_OPEN_COND_NAME;
								}
"(?(?="				{push_x_mode(yyextra); push_x_mode(yyextra); return T_OPEN_COND_POS_LA;}
"(?(?!"				{push_x_mode(yyextra); push_x_mode(yyextra); return T_OPEN_COND_NEG_LA;}
"(?(?<="			{push_x_mode(yyextra); push_x_mode(yyextra); return T_OPEN_COND_POS_LB;}
"(?(?<!"			{push_x_mode(yyextra); push_x_mode(yyextra); return T_OPEN_COND_NEG_LB;}
"(*"[A-Z]+(":"[^)]*)?")"	|
"(*:"[^)]*")"		{
						yylval->strValue = dup_slice(yytext, 2, yyleng - 3);
						return T_BACKTRACK_VERB;
					}

"(?<"[A-Za-z_][A-Za-z0-9_]*">"	{
									push_x_mode(yyextra);
									yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
									return T_OPEN_NAMED_GROUP;
								}
"(?'"[A-Za-z_][A-Za-z0-9_]*"'"	{
									push_x_mode(yyextra);
									yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
									return T_OPEN_NAMED_GROUP;
								}
"(?P<"[A-Za-z_][A-Za-z0-9_]*">"	{
									push_x_mode(yyextra);
									yylval->strValue = dup_slice(yytext, 4, yyleng - 5);
									return T_OPEN_NAMED_GROUP;
								}
"(?P="[A-Za-z_][A-Za-z0-9_]*")"	{
									yylval->strValue = dup_slice(yytext, 4, yyleng - 5);
									return T_NAMED_BACKREF;
								}
"(?"([imsxUJ]+|"-"[imsxUJ]+|[imsxUJ]+"-"[imsxUJ]+)")"	{
														yylval->strValue = dup_slice(yytext, 2, yyleng - 3);
														apply_x_flag(&yyextra->xMode, yylval->strValue);
														return T_INLINE_FLAGS;
													}
"(?"([imsxUJ]+|"-"[imsxUJ]+|[imsxUJ]+"-"[imsxUJ]+)":"	{
														yylval->strValue = dup_slice(yytext, 2, yyleng - 3);
														push_x_mode(yyextra);
														apply_x_flag(&yyextra->xMode, yylval->strValue);
														return T_OPEN_FLAGS_GROUP;
													}

"(?#"[^)]*")"		{/* commento: ignorato */}
"(?#"[^)]*			{
						fprintf(stderr, "Errore: commento \"(?#\" non chiuso.\n");
						return T_COMMENT_UNTERMINATED;
					}

<INITIAL,class>\\p						{yyextra->prevState = YYSTATE; BEGIN(uni); return T_UNICODE_START;}
<INITIAL,class>\\P						{yyextra->prevState = YYSTATE; BEGIN(unineg); return T_UNICODE_START_NEG;}
<uni,unineg>"{Letter}"					|
<uni,unineg>"{L}"						|
<uni,unineg>"L"							{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Letter;
											else
												yylval->iValue = -UPROP_Letter;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Lowercase_Letter}"		|
<uni,unineg>"{Ll}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Lowercase_Letter;
											else
												yylval->iValue = -UPROP_Lowercase_Letter;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Uppercase_Letter}"		|
<uni,unineg>"{Lu}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Uppercase_Letter;
											else
												yylval->iValue = -UPROP_Uppercase_Letter;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Titlecase_Letter}"		|
<uni,unineg>"{Lt}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Titlecase_Letter;
											else
												yylval->iValue = -UPROP_Titlecase_Letter;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Cased_Letter}"			|
<uni,unineg>"{L&}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Cased_Letter;
											else
												yylval->iValue = -UPROP_Cased_Letter;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Modifier_Letter}"			|
<uni,unineg>"{Lm}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Modifier_Letter;
											else
												yylval->iValue = -UPROP_Modifier_Letter;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Other_Letter}"			|
<uni,unineg>"{Lo}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Other_Letter;
											else
												yylval->iValue = -UPROP_Other_Letter;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Mark}"					|
<uni,unineg>"{M}"						|
<uni,unineg>"M"							{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Mark;
											else
												yylval->iValue = -UPROP_Mark;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Non_Spacing_Mark}"		|
<uni,unineg>"{Mn}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Non_Spacing_Mark;
											else
												yylval->iValue = -UPROP_Non_Spacing_Mark;											
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Spacing_Combining_Mark}"	|
<uni,unineg>"{Mc}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Spacing_Combining_Mark;
											else
												yylval->iValue = -UPROP_Spacing_Combining_Mark;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Enclosing_Mark}"			|
<uni,unineg>"{Me}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Enclosing_Mark;
											else
												yylval->iValue = -UPROP_Enclosing_Mark;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Separator}"				|
<uni,unineg>"{Z}"						|
<uni,unineg>"Z"							{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Separator;
											else
												yylval->iValue = -UPROP_Separator;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Space_Separator}"			|
<uni,unineg>"{Zs}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Space_Separator;
											else
												yylval->iValue = -UPROP_Space_Separator;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Line_Separator}"			|
<uni,unineg>"{Zl}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Line_Separator;
											else
												yylval->iValue = -UPROP_Line_Separator;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Paragraph_Separator}"		|
<uni,unineg>"{Zp}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Paragraph_Separator;
											else
												yylval->iValue = -UPROP_Paragraph_Separator;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Symbol}"					|
<uni,unineg>"{S}"						|
<uni,unineg>"S"							{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Symbol;
											else
												yylval->iValue = -UPROP_Symbol;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Math_Symbol}"				|
<uni,unineg>"{Sm}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Math_Symbol;
											else
												yylval->iValue = -UPROP_Math_Symbol;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Currency_Symbol}"			|
<uni,unineg>"{Sc}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Currency_Symbol;
											else
												yylval->iValue = -UPROP_Currency_Symbol;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Modifier_Symbol}"			|
<uni,unineg>"{Sk}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Modifier_Symbol;
											else
												yylval->iValue = -UPROP_Modifier_Symbol;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Other_Symbol}"			|
<uni,unineg>"{So}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Other_Symbol;
											else
												yylval->iValue = -UPROP_Other_Symbol;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Number}"					|
<uni,unineg>"{N}"						|
<uni,unineg>"N"							{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Number;
											else
												yylval->iValue = -UPROP_Number;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Decimal_Digit_Number}"	|
<uni,unineg>"{Nd}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Decimal_Digit_Number;
											else
												yylval->iValue = -UPROP_Decimal_Digit_Number;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Letter_Number}"			|
<uni,unineg>"{Nl}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Letter_Number;
											else
												yylval->iValue = -UPROP_Letter_Number;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Other_Number}"			|
<uni,unineg>"{No}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Other_Number;
											else
												yylval->iValue = -UPROP_Other_Number;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Punctuation}"				|
<uni,unineg>"{P}"						|
<uni,unineg>"P"							{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Punctuation;
											else
												yylval->iValue = -UPROP_Punctuation;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Dash_Punctuation}"		|
<uni,unineg>"{Pd}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Dash_Punctuation;
											else
												yylval->iValue = -UPROP_Dash_Punctuation;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Open_Punctuation}"		|
<uni,unineg>"{Ps}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Open_Punctuation;
											else
												yylval->iValue = -UPROP_Open_Punctuation;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Close_Punctuation}"		|
<uni,unineg>"{Pe}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Close_Punctuation;
											else
												yylval->iValue = -UPROP_Close_Punctuation;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Initial_Punctuation}"		|
<uni,unineg>"{Pi}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Initial_Punctuation;
											else
												yylval->iValue = -UPROP_Initial_Punctuation;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Final_Punctuation}"		|
<uni,unineg>"{Pf}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Final_Punctuation;
											else
												yylval->iValue = -UPROP_Final_Punctuation;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Connector_Punctuation}"	|
<uni,unineg>"{Pc}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Connector_Punctuation;
											else
												yylval->iValue = -UPROP_Connector_Punctuation;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Other_Punctuation}"		|
<uni,unineg>"{Po}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Other_Punctuation;
											else
												yylval->iValue = -UPROP_Other_Punctuation;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Other}"					|
<uni,unineg>"{C}"						|
<uni,unineg>"C"							{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Other;
											else
												yylval->iValue = -UPROP_Other;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Control}"					|
<uni,unineg>"{Cc}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Control;
											else
												yylval->iValue = -UPROP_Control;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Format}"					|
<uni,unineg>"{Cf}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Format;
											else
												yylval->iValue = -UPROP_Format;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Private_Use}"				|
<uni,unineg>"{Co}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Private_Use;
											else
												yylval->iValue = -UPROP_Private_Use;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Surrogate}"				|
<uni,unineg>"{Cs}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Surrogate;
											else
												yylval->iValue = -UPROP_Surrogate;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}
<uni,unineg>"{Unassigned}"				|
<uni,unineg>"{Cn}"						{
											if ( YYSTATE == uni )
												yylval->iValue = UPROP_Unassigned;
											else
												yylval->iValue = -UPROP_Unassigned;
											BEGIN(yyextra->prevState);
											yyextra->bFirstClass = 0;
											return T_UNICODE_PROP_ID;
										}

<uni,unineg>\{I(n|s)[[:alnum:]_-]+\}	{
											char myBlock[256];
											
											int copyLen = yyleng - 2;
											if ( copyLen >= (int)sizeof(myBlock) )
												copyLen = (int)sizeof(myBlock) - 1;
											memcpy(myBlock, &yytext[1], copyLen);
											myBlock[copyLen] = '\0';

											yylval->strValue = (char*)malloc(sizeof(char)*strlen(myBlock)+1);
											strcpy(yylval->strValue, myBlock);											
											yyextra->bFirstClass = 0;
											
											if ( findUnicodeBlock(myBlock) != NULL )
											{
												if ( YYSTATE == uni )
												{
													BEGIN(yyextra->prevState);
													return T_UNICODE_BLOCK;
												}
												else
												{
													BEGIN(yyextra->prevState);
													return T_UNICODE_BLOCK_NEG;
												}
											}
											else if ( isUnicodeScript(myBlock) )
											{
												/* script come Inherited, non un blocco */
												int token = (YYSTATE == uni) ? T_UNICODE_SCRIPT : T_UNICODE_SCRIPT_NEG;
												BEGIN(yyextra->prevState);
												return token;
											}
											else
											{
												BEGIN(yyextra->prevState);
												return T_UNICODE_INVALID;
											}
										}

<uni,unineg>\{[A-Z][[:alpha:]_]+\}		{
											char myScript[256];
											
											int copyLen = yyleng - 2;
											if ( copyLen >= (int)sizeof(myScript) )
												copyLen = (int)sizeof(myScript) - 1;
											memcpy(myScript, &yytext[1], copyLen);
											myScript[copyLen] = '\0';
																					
											yylval->strValue = (char*)malloc(sizeof(char)*strlen(myScript)+1);
											strcpy(yylval->strValue, myScript);
											yyextra->bFirstClass = 0;
											
											if ( isUnicodeScript(myScript) )
											{
												if ( YYSTATE == uni )
												{
													BEGIN(yyextra->prevState);
													return T_UNICODE_SCRIPT;
												}
												else
												{
													BEGIN(yyextra->prevState);
													return T_UNICODE_SCRIPT_NEG;
												}
											}
											else
											{
												BEGIN(yyextra->prevState);
												return T_UNICODE_INVALID;
											}
										}
										

<uni,unineg>\{[[:alnum:][:digit:][:space:][:xdigit:][:cntrl:]]*\}	|
<uni,unineg>.														{
						yylval->strValue = (char*)malloc(sizeof(char)*strlen(yytext)+1);
						strcpy(yylval->strValue, yytext);
						BEGIN(yyextra->prevState);
						yyextra->bFirstClass = 0;						
						return T_UNICODE_INVALID;
					}
										
<INITIAL,class>\\Q	{yyextra->prevState = YYSTATE; BEGIN(literal);}
<literal>\\E		{BEGIN(yyextra->prevState);}
<INITIAL,class>\\E	{/* \E senza \Q: ignorato */}
<literal>{UTF8_CH}	{
						memcpy(yylval->utf8Value, yytext, yyleng);
						yylval->utf8Value[yyleng] = '\0';
						yyextra->bFirstClass = 0;
						return T_CHAR;
					}
<literal>.			{
						yylval->utf8Value[0] = yytext[0];
						yylval->utf8Value[1] = '\0';
						yyextra->bFirstClass = 0;
						return T_CHAR;
					}
"{"					{
						BEGIN(reprange);
						return T_LBRACE;
					}
<reprange>[0-9]+	{RETURN_NUMBER(yytext, T_INTEGER);}
<reprange>","		{return T_COMMA;}
<reprange>"}"		{						
						BEGIN(INITIAL);
						return T_RBRACE;
					}
<reprange>.			{
						yylval->utf8Value[0] = yytext[0];
						yylval->utf8Value[1] = '\0';
						return T_CHAR;
					}					
"|"					{return T_OR;}
"^"					{return T_BOL;}
"$"					{return T_EOL;}
"+"					{return T_PLUS;}
"*"					{return T_STAR;}
"?"					{return T_QUESTION;}
"("					{push_x_mode(yyextra); return T_LPAREN;}
")"					{pop_x_mode(yyextra); return T_RPAREN;}
<INITIAL,class>\\0[0-7]{1,2}	{
						yylval->strValue = (char*)malloc(strlen(yytext));
						strcpy(yylval->strValue, &yytext[1]);
						yyextra->bFirstClass = 0;
						return T_OCTAL;
					}
<INITIAL,class>\\0	{
						yylval->cValue = '\0';
						yyextra->bFirstClass = 0;
						return T_NUL;
					}
<INITIAL>\\[1-9][0-9]*	{RETURN_NUMBER(&yytext[1], T_BACKREF);}
<INITIAL>\\g\{[1-9][0-9]*\}	{RETURN_NUMBER(&yytext[3], T_G_BACKREF);}
<INITIAL>\\g[1-9][0-9]*	{RETURN_NUMBER(&yytext[2], T_G_BACKREF);}
<INITIAL>\\g[+-][1-9][0-9]*	{RETURN_NUMBER(&yytext[2], T_REL_BACKREF);}
<INITIAL>\\g\{[+-][1-9][0-9]*\}	{RETURN_NUMBER(&yytext[3], T_REL_BACKREF);}
<INITIAL>\\k<[A-Za-z_][A-Za-z0-9_]*>	{
											yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
											return T_NAMED_BACKREF;
										}
<INITIAL>\\k'[A-Za-z_][A-Za-z0-9_]*'	{
											yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
											return T_NAMED_BACKREF;
										}
<INITIAL>\\k\{[A-Za-z_][A-Za-z0-9_]*\}	{
											yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
											return T_NAMED_BACKREF;
										}
<INITIAL>\\g\{[A-Za-z_][A-Za-z0-9_]*\}	{
											yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
											return T_NAMED_BACKREF;
										}
<INITIAL>\\g<[0-9]+>					{RETURN_NUMBER(&yytext[3], T_RECURSE);}
<INITIAL>\\g'[0-9]+'					{RETURN_NUMBER(&yytext[3], T_RECURSE);}
<INITIAL>\\g<[+-][1-9][0-9]*>			{RETURN_NUMBER(&yytext[3], T_REL_RECURSE);}
<INITIAL>\\g'[+-][1-9][0-9]*'			{RETURN_NUMBER(&yytext[3], T_REL_RECURSE);}
<INITIAL>\\g<[A-Za-z_][A-Za-z0-9_]*>	{
											yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
											return T_NAMED_RECURSE;
										}
<INITIAL>\\g'[A-Za-z_][A-Za-z0-9_]*'	{
											yylval->strValue = dup_slice(yytext, 3, yyleng - 4);
											return T_NAMED_RECURSE;
										}
<class>\\[1-7][0-7]{0,2}	{
						yylval->strValue = (char*)malloc(strlen(yytext));
						strcpy(yylval->strValue, &yytext[1]);
						yyextra->bFirstClass = 0;
						return T_OCTAL;
					}
<INITIAL,class>\\[uU][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]	{
						yylval->strValue = (char*)malloc(sizeof(char)*strlen(yytext)+1);
						strcpy(yylval->strValue, &yytext[2]);
						yyextra->bFirstClass = 0;
						return T_UNICODE;
					}
<INITIAL,class>\\x[0-9a-fA-F][0-9a-fA-F]?	{
						yylval->strValue = (char*)malloc(sizeof(char)*strlen(yytext)+1);
						strcpy(yylval->strValue, &yytext[2]);
						yyextra->bFirstClass = 0;
						return T_HEX;
					}
<INITIAL,class>\\x\{[0-9a-fA-F]+\}	{
						yylval->strValue = (char*)malloc(sizeof(char)*strlen(yytext)+1);
						strcpy(yylval->strValue, &yytext[3]);
						yylval->strValue[strlen(yylval->strValue) - 1] = '\0';
						yyextra->bFirstClass = 0;
						return T_HEX;
					}
"[^"				{
						BEGIN(class);
						yyextra->bFirstClass = 1;
						return T_BEGIN_NEG_SET;
					}
"["					{
						BEGIN(class);
						yyextra->bFirstClass = 1;
						return T_BEGIN_POS_SET;
					}
<class>"]"			{
						if ( yyextra->bFirstClass )
						{
							strcpy(yylval->utf8Value, "]");
							yyextra->bFirstClass = 0;
							return T_CHAR;
						}
						yyextra->bFirstClass = 0;
						BEGIN(INITIAL);
						return T_END_SET;
					}
\\K					{return T_KAPPA;}
<INITIAL>\\A		{return T_BOS;}
<INITIAL>\\z		{return T_EOS;}
<INITIAL>\\Z		{return T_EOS_NL;}
<INITIAL,class>\\{UTF8_CH}	{
						memcpy(yylval->utf8Value, yytext + 1, yyleng - 1);
						yylval->utf8Value[yyleng - 1] = '\0';
						yyextra->bFirstClass = 0;
						return T_CHAR;
					}
<INITIAL,class>\\c[\x20-\x7e]	{
									yylval->cValue = (char)toupper((unsigned char)yytext[2]);
									yyextra->bFirstClass = 0;
									return T_CONTROL_CHAR;
								}
<INITIAL,class>\\.	{
						switch (yytext[1])
						{
							case 'a':
							case 'e':							
							case 't':
							case 'v':
							case 'r':
							case 'n':
							case 'f':
							case '<':
							case '>':							
							case 'b':
							case 'B':
							case 'd':
							case 'D':
							case 's':
							case 'S':
							case 'w':
							case 'W':
								yylval->cValue = yytext[1];
								yyextra->bFirstClass = 0;
								return T_SPECIAL;
							case 'X':
								yylval->cValue = yytext[1];
								yyextra->bFirstClass = 0;
								return T_UNICODE_ANY;							
							default:
								if ( isalpha((unsigned char)yytext[1]) )
								{
									yylval->cValue = yytext[1];
									return T_ESCAPE_UNKNOWN;
								}
								yylval->utf8Value[0] = yytext[1];
								yylval->utf8Value[1] = '\0';
								yyextra->bFirstClass = 0;
								return T_CHAR;
						}
					}
<class>"-"			{
						if ( yyextra->bFirstClass )
						{
							strcpy(yylval->utf8Value, "-");
							yyextra->bFirstClass = 0;
							return T_CHAR;
						}
						yyextra->bFirstClass = 0;
						return T_RANGE;
					}
<class>-/]			{strcpy(yylval->utf8Value, "-"); yyextra->bFirstClass = 0; return T_CHAR;}

<INITIAL>"[:^alnum:]"	|
<INITIAL>"[:alnum:]"	|
<INITIAL>"[:^alpha:]"	|
<INITIAL>"[:alpha:]"	|
<INITIAL>"[:^ascii:]"	|
<INITIAL>"[:ascii:]"	|
<INITIAL>"[:^blank:]"	|
<INITIAL>"[:blank:]"	|
<INITIAL>"[:^cntrl:]"	|
<INITIAL>"[:cntrl:]"	|
<INITIAL>"[:^digit:]"	|
<INITIAL>"[:digit:]"	|
<INITIAL>"[:^graph:]"	|
<INITIAL>"[:graph:]"	|
<INITIAL>"[:^lower:]"	|
<INITIAL>"[:lower:]"	|
<INITIAL>"[:^print:]"	|
<INITIAL>"[:print:]"	|
<INITIAL>"[:^punct:]"	|
<INITIAL>"[:punct:]"	|
<INITIAL>"[:^space:]"	|
<INITIAL>"[:space:]"	|
<INITIAL>"[:^upper:]"	|
<INITIAL>"[:upper:]"	|
<INITIAL>"[:^word:]"	|
<INITIAL>"[:word:]"		|
<INITIAL>"[:^xdigit:]"	|
<INITIAL>"[:xdigit:]"	|
<INITIAL>\[:\^[[:alnum:][:digit:][:space:][:xdigit:][:cntrl:]]*:\]	|
<INITIAL>\[:[[:alnum:][:digit:][:space:][:xdigit:][:cntrl:]]*:\]	{
						yylval->strValue = (char*)malloc(sizeof(char)*strlen(yytext)+1);
						strcpy(yylval->strValue, yytext);						
						return T_POSIX_OUT;
					}
						
<class>"[:^alnum:]"	|
<class>"[:alnum:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_ALNUM;}
<class>"[:^alpha:]"	|
<class>"[:alpha:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_ALPHA;}
<class>"[:^ascii:]"	|
<class>"[:ascii:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_ASCII;}
<class>"[:^blank:]"	|
<class>"[:blank:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_BLANK;}
<class>"[:^cntrl:]"	|
<class>"[:cntrl:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_CNTRL;}
<class>"[:^digit:]"	|
<class>"[:digit:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_DIGIT;}
<class>"[:^graph:]"	|
<class>"[:graph:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_GRAPH;}
<class>"[:^lower:]"	|
<class>"[:lower:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_LOWER;}
<class>"[:^print:]"	|
<class>"[:print:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_PRINT;}
<class>"[:^punct:]"	|
<class>"[:punct:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_PUNCT;}
<class>"[:^space:]"	|
<class>"[:space:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_SPACE;}
<class>"[:^upper:]"	|
<class>"[:upper:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_UPPER;}
<class>"[:^word:]"	|
<class>"[:word:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_WORD;}
<class>"[:^xdigit:]"	|
<class>"[:xdigit:]"	{yylval->cValue = yytext[2]; yyextra->bFirstClass = 0; return T_POSIX_XDIGIT;}

<class>\[:\^[[:alnum:][:digit:][:space:][:xdigit:][:cntrl:]]*:\]	|
<class>\[:[[:alnum:][:digit:][:space:][:xdigit:][:cntrl:]]*:\]		{
						yylval->strValue = (char*)malloc(sizeof(char)*strlen(yytext)+1);
						strcpy(yylval->strValue, yytext);						
						return T_POSIX_UNKNOWN;
					}

"."					{yyextra->bFirstClass = 0; return T_ANY;}
<INITIAL>[ \t\r\n\f\v]	{
						if ( !yyextra->xMode )
						{
							yylval->utf8Value[0] = yytext[0];
							yylval->utf8Value[1] = '\0';
							yyextra->bFirstClass = 0;
							return T_CHAR;
						}
					}
<INITIAL>"#"		{
						if ( yyextra->xMode )
						{
							BEGIN(ext_comment);
						}
						else
						{
							yylval->utf8Value[0] = '#';
							yylval->utf8Value[1] = '\0';
							yyextra->bFirstClass = 0;
							return T_CHAR;
						}
					}
<ext_comment>[^\n]+	{}
<ext_comment>\n		{BEGIN(INITIAL);}
<INITIAL,class>{UTF8_CH}	{
						memcpy(yylval->utf8Value, yytext, yyleng);
						yylval->utf8Value[yyleng] = '\0';
						yyextra->bFirstClass = 0;
						return T_CHAR;
					}
<INITIAL,class>.	{
						yylval->utf8Value[0] = yytext[0];
						yylval->utf8Value[1] = '\0';
						yyextra->bFirstClass = 0;
						return T_CHAR;
					}
%%

void *yyalloc (yy_size_t  size , yyscan_t yyscanner)
{
	UNUSED(yyscanner);
	return (void *) malloc( size );
}

void *yyrealloc  (void * ptr, yy_size_t  size , yyscan_t yyscanner)
{
	UNUSED(yyscanner);
	/* The cast to (char *) in the following accommodates both
	 * implementations that use char* generic pointers, and those
	 * that use void* generic pointers.  It works with the latter
	 * because both ANSI C and C++ allow castless assignment from
	 * any pointer type to void*, and deal with argument conversions
	 * as though doing an assignment.
	 */
	return (void *) realloc( (char *) ptr, size );
}

void yyfree (void * ptr , yyscan_t yyscanner)
{
	UNUSED(yyscanner);
	free( (char *) ptr );	/* see yyrealloc() for (char *) cast */
}


