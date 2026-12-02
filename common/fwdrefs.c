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

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "fwdrefs.h"

void frInit(ForwardRefs *pRefs)
{
	pRefs->maxGroup = 0;
	pRefs->maxLocation.line = 1;
	pRefs->maxLocation.firstColumn = 0;
	pRefs->maxLocation.lastColumn = 0;
	pRefs->names = NULL;
}

void frFree(ForwardRefs *pRefs)
{
	PendingName *pNext;

	while ( pRefs->names )
	{
		pNext = pRefs->names->next;
		free(pRefs->names->name);
		free(pRefs->names);
		pRefs->names = pNext;
	}
}

void frAddGroup(ForwardRefs *pRefs, int group, int line, int firstColumn, int lastColumn)
{
	if ( group > pRefs->maxGroup )
	{
		pRefs->maxGroup = group;
		pRefs->maxLocation.line = line;
		pRefs->maxLocation.firstColumn = firstColumn;
		pRefs->maxLocation.lastColumn = lastColumn;
	}
}

int frAddNameOrGroup(ForwardRefs *pRefs, const char *name, int fallbackGroup,
					 int line, int firstColumn, int lastColumn)
{
	PendingName *p = (PendingName*)malloc(sizeof(PendingName));

	if ( !p )
		return 0;

	p->name = (char*)malloc(strlen(name) + 1);
	if ( !p->name )
	{
		free(p);
		return 0;
	}
	strcpy(p->name, name);

	p->fallbackGroup = fallbackGroup;
	p->location.line = line;
	p->location.firstColumn = firstColumn;
	p->location.lastColumn = lastColumn;

	p->next = pRefs->names;
	pRefs->names = p;

	return 1;
}

int frAddName(ForwardRefs *pRefs, const char *name, int line, int firstColumn, int lastColumn)
{
	return frAddNameOrGroup(pRefs, name, 0, line, firstColumn, lastColumn);
}

int frCheck(const ForwardRefs *pRefs, int countGroups, HashTable **pNamedGroups,
			RefLocation *pLocation, char *szError, size_t size)
{
	const PendingName *p;
	const PendingName *pMissing = NULL;
	HashTable *pDati = NULL;

	if ( pRefs->maxGroup > countGroups )
	{
		snprintf(szError, size, "backreference: invalid reference to group %d. There are only %d groups.\n",
				 pRefs->maxGroup, countGroups);
		*pLocation = pRefs->maxLocation;
		return 0;
	}

	// The list starts with the most recent: the last one found is the first in the text.
	for ( p = pRefs->names; p; p = p->next )
	{
		int hasName = (pNamedGroups && htFind(pNamedGroups, p->name, &pDati) != -1);
		int hasGroup = (p->fallbackGroup > 0 && p->fallbackGroup <= countGroups);
		if ( !hasName && !hasGroup )
			pMissing = p;
	}

	if ( pMissing )
	{
		snprintf(szError, size, "backreference: invalid reference to group '%s'.\n", pMissing->name);
		*pLocation = pMissing->location;
		return 0;
	}

	return 1;
}
