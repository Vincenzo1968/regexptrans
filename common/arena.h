#ifndef ARENA_H
#define ARENA_H

#include <stddef.h>

typedef union _ArenaMaxAlign
{
	long long ll;
	long double ld;
	void *p;
} ArenaMaxAlign;

typedef struct _ArenaBlock
{
	struct _ArenaBlock *next;
	size_t used;
	size_t cap;
	ArenaMaxAlign data[1];
} ArenaBlock;

typedef struct _AstArena
{
	ArenaBlock *head;
	size_t defaultBlockSize;
} AstArena;

void arenaInit(AstArena *pArena, size_t defaultBlockSize);
void *arenaAlloc(AstArena *pArena, size_t size);
char *arenaStrdup(AstArena *pArena, const char *s);
void arenaFree(AstArena *pArena);

#endif /* ARENA_H */
