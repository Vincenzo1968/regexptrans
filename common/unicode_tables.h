/*
   Copyright (C) 2013 Vincenzo Lo Cicero

   Author: Vincenzo Lo Cicero.
   e-mail: vincenzo.locicero@libero.it
       
   This file is part of regexprtrans.

   regexprtrans is free software: you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   regexprtrans is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU General Public License for more details.

   You should have received a copy of the GNU General Public License
   along with regexprtrans.  If not, see <http://www.gnu.org/licenses/>.
*/

#ifndef UNICODE_TABLES_H
#define UNICODE_TABLES_H


typedef enum _UnicodePropertiesType
{
	UPROP_Letter = 1,
	UPROP_Lowercase_Letter,
	UPROP_Uppercase_Letter,
	UPROP_Titlecase_Letter,
	UPROP_Cased_Letter,
	UPROP_Modifier_Letter,
	UPROP_Other_Letter,
	UPROP_Mark,
	UPROP_Non_Spacing_Mark,
	UPROP_Spacing_Combining_Mark,
	UPROP_Enclosing_Mark,
	UPROP_Separator,
	UPROP_Space_Separator,
	UPROP_Line_Separator,
	UPROP_Paragraph_Separator,
	UPROP_Symbol,
	UPROP_Math_Symbol,
	UPROP_Currency_Symbol,
	UPROP_Modifier_Symbol,
	UPROP_Other_Symbol,
	UPROP_Number,
	UPROP_Decimal_Digit_Number,
	UPROP_Letter_Number,
	UPROP_Other_Number,
	UPROP_Punctuation,
	UPROP_Dash_Punctuation,
	UPROP_Open_Punctuation,
	UPROP_Close_Punctuation,
	UPROP_Initial_Punctuation,
	UPROP_Final_Punctuation,
	UPROP_Connector_Punctuation,
	UPROP_Other_Punctuation,
	UPROP_Other,
	UPROP_Control,
	UPROP_Format,
	UPROP_Private_Use,
	UPROP_Surrogate,
	UPROP_Unassigned
} UnicodePropertiesType;

typedef enum _UnicodeScriptsType
{
	USCRIPT_Arabic = 1,
	USCRIPT_Armenian,
	USCRIPT_Avestan,
	USCRIPT_Balinese,
	USCRIPT_Bamum,
	USCRIPT_Bengali,
	USCRIPT_Bopomofo,
	USCRIPT_Braille,
	USCRIPT_Buginese,
	USCRIPT_Buhid,
	USCRIPT_Canadian_Aboriginal,
	USCRIPT_Carian,
	USCRIPT_Cham,
	USCRIPT_Cherokee,
	USCRIPT_Common,
	USCRIPT_Coptic,
	USCRIPT_Cuneiform,
	USCRIPT_Cypriot,
	USCRIPT_Cyrillic,
	USCRIPT_Deseret,
	USCRIPT_Devanagari,
	USCRIPT_Egyptian_Hieroglyphs,
	USCRIPT_Ethiopic,
	USCRIPT_Georgian,
	USCRIPT_Glagolitic,
	USCRIPT_Gothic,
	USCRIPT_Greek,
	USCRIPT_Gujarati,
	USCRIPT_Gurmukhi,
	USCRIPT_Han,
	USCRIPT_Hangul,
	USCRIPT_Hanunoo,
	USCRIPT_Hebrew,
	USCRIPT_Hiragana,
	USCRIPT_Imperial_Aramaic,
	USCRIPT_Inherited,
	USCRIPT_Inscriptional_Pahlavi,
	USCRIPT_Inscriptional_Parthian,
	USCRIPT_Javanese,
	USCRIPT_Kaithi,
	USCRIPT_Kannada,
	USCRIPT_Katakana,
	USCRIPT_Kayah_Li,
	USCRIPT_Kharoshthi,
	USCRIPT_Khmer,
	USCRIPT_Lao,
	USCRIPT_Latin,
	USCRIPT_Lepcha,
	USCRIPT_Limbu,
	USCRIPT_Linear_B,
	USCRIPT_Lisu,
	USCRIPT_Lycian,
	USCRIPT_Lydian,
	USCRIPT_Malayalam,
	USCRIPT_Meetei_Mayek,
	USCRIPT_Mongolian,
	USCRIPT_Myanmar,
	USCRIPT_New_Tai_Lue,
	USCRIPT_Nko,
	USCRIPT_Ogham,
	USCRIPT_Old_Italic,
	USCRIPT_Old_Persian,
	USCRIPT_Old_South_Arabian,
	USCRIPT_Old_Turkic,
	USCRIPT_Ol_Chiki,
	USCRIPT_Oriya,
	USCRIPT_Osmanya,
	USCRIPT_Phags_Pa,
	USCRIPT_Phoenician,
	USCRIPT_Rejang,
	USCRIPT_Runic,
	USCRIPT_Samaritan,
	USCRIPT_Saurashtra,
	USCRIPT_Shavian,
	USCRIPT_Sinhala,
	USCRIPT_Sundanese,
	USCRIPT_Syloti_Nagri,
	USCRIPT_Syriac,
	USCRIPT_Tagalog,
	USCRIPT_Tagbanwa,
	USCRIPT_Tai_Le,
	USCRIPT_Tai_Tham,
	USCRIPT_Tai_Viet,
	USCRIPT_Tamil,
	USCRIPT_Telugu,
	USCRIPT_Thaana,
	USCRIPT_Thai,
	USCRIPT_Tibetan,
	USCRIPT_Tifinagh,
	USCRIPT_Ugaritic,
	USCRIPT_Vai,
	USCRIPT_Yi
} UnicodeScriptsType;

typedef struct _UnicodeBlockInfo
{
	const char *name;
	const char *from;
	const char *to;
} UnicodeBlockInfo;

int isUnicodeScript(const char *name);
const UnicodeBlockInfo *findUnicodeBlock(const char *name);

#endif // UNICODE_TABLES_H
