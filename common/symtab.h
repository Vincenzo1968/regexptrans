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

#ifndef SYMTAB_H
#define SYMTAB_H

#define HT_SIZE 251
/*
#define HT_SIZE 509
#define HT_SIZE 1021
#define HT_SIZE 2039
#define HT_SIZE 4093
#define HT_SIZE 8191
#define HT_SIZE 16381
#define HT_SIZE 32749
*/

typedef struct tagHashTable
{
	char *Key;
	char szFrom[8];
	char szTo[8];
	struct tagHashTable *next;
} HashTable;

HashTable* htNewNode(char *Key, char *szFrom, char *szTo);
int htFind(HashTable **pHashTable, char *Key, HashTable **pDati);
int htInsert(HashTable **pHashTable, char *Key, char *szFrom, char *szTo);
void htFreeList(HashTable* first);
void htFree(HashTable** pHashTable);

#endif /* SYMTAB_H */
