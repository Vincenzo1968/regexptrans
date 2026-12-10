AM_CFLAGS = -Wall -W -pedantic -O3
AM_CPPFLAGS = -I$(top_srcdir)/common
AM_YACC = bison

noinst_LIBRARIES = libregexast.a
libregexast_a_SOURCES = ast.c ast.h parser.y lexer.l regex_parser.c regex_parser.h

bin_PROGRAMS = retoit
BUILT_SOURCES = parser.c parser.h lexer.c lexer.h
CLEANFILES = parser.c parser.h parser.output lexer.c lexer.h
AM_YFLAGS = -vd -o parser.c
AM_LFLAGS = -f -L -Ca
retoit_SOURCES = main.c
retoit_LDADD = libregexast.a $(top_builddir)/common/libcommon.a

lexer.c lexer.h: $(srcdir)/lexer.l
	flex -f -L -Ca $(srcdir)/lexer.l

parser.c parser.h: $(srcdir)/parser.y
	bison -vd -o parser.c $(srcdir)/parser.y
