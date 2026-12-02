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

#ifndef FWDREFS_H
#define FWDREFS_H

#include <stddef.h>
#include "symtab.h"

// Forward references: when a reference to a group that has not yet been
// opened is encountered, it is noted here and checked at the end of the analysis.

typedef struct tagRefLocation
{
	int line;
	int firstColumn;
	int lastColumn;
} RefLocation;

typedef struct tagPendingName
{
	char *name;
	int fallbackGroup;			/* > 0 per (?(Rn)...): valido se esiste nome o group <= countGroups */
	RefLocation location;
	struct tagPendingName *next;
} PendingName;

typedef struct tagForwardRefs
{
	int maxGroup;				// the highest group number required
	RefLocation maxLocation;
	PendingName *names;			// names not yet finalized, starting with the most recent
} ForwardRefs;

void frInit(ForwardRefs *pRefs);
void frFree(ForwardRefs *pRefs);

void frAddGroup(ForwardRefs *pRefs, int group, int line, int firstColumn, int lastColumn);

// returns 0 if memory is insufficient
int frAddName(ForwardRefs *pRefs, const char *name, int line, int firstColumn, int lastColumn);
int frAddNameOrGroup(ForwardRefs *pRefs, const char *name, int fallbackGroup,
					 int line, int firstColumn, int lastColumn);

// Returns 1 if all annotated references point to an existing group.
// Otherwise, returns 0, along with an error message and the location.
int frCheck(const ForwardRefs *pRefs, int countGroups, HashTable **pNamedGroups,
			RefLocation *pLocation, char *szError, size_t size);

#endif // FWDREFS_H 
