regexptrans
===========

`regexptrans` è una suite a riga di comando composta da due strumenti complementari per tradurre espressioni regolari (sintassi PCRE-like) in una descrizione leggibile in italiano e viceversa:

- **`retoit`** (*Regexp to Italian*): legge un'espressione regolare e ne genera la spiegazione passo passo in italiano, con commenti esplicativi.
- **`ittore`** (*Italian to Regexp*): legge una descrizione testuale in italiano (anche scritta a mano, con commenti `#`, `//` o `/* ... */`) e ricostruisce l'espressione regolare corrispondente.

## Funzionalità principali

- Supporto completo UTF-8 (lettere accentate, simboli ed emoji trattati come singoli caratteri, inclusi gli intervalli come `[à-è]`).
- Classi di caratteri positive e negative, intervalli alfabetici/numerici e con escape (`[\x20-\x7e]`, `[\u0041-\u005a]`, `[\012-\015]`), classi POSIX e abbreviazioni (`\d`, `\w`, `\s`, ecc.).
- Quantificatori avidi (`*`, `+`, `?`, `{m,n}`), riluttanti (`*?`, `+?`, `{m,n}?`) e possessivi (`*+`, `++`, `{m,n}+`).
- Gruppi catturanti `(...)`, non catturanti `(?:...)`, gruppi con nome `(?<nome>...)` / `(?'nome'...)` / `(?P<nome>...)` e rami vuoti (`(a|)`, `()`).
- Backreference numerici (`\1`, `\g{1}` con disambiguazione automatica prima di cifre) e nominali (`\k<nome>`, `(?P=nome)`).
- Lookaround (`(?=...)`, `(?!...)`, `(?<=...)`, `(?<!...)`), ancore (`^`, `$`, `\A`, `\z`, `\Z`, `\b`, `\B`, `\<`, `\>`), `\K` e flag inline (`(?i)`, `(?i:...)`).
- Proprietà, script e blocchi Unicode (`\p{L}`, `\P{Nd}`, `\p{InCyrillic}`, `\X`).

## Compilazione e installazione

```bash
./configure
make -j2
sudo make install
```

## Come si usa

1. Tradurre una regex in italiano (retoit)

```bash
retoit '^(?<anno>\d{4})-(?:\d{2})-\k<anno>$'
```
Output:

```bash
# L'espressione regolare '^(?<anno>\d{4})-(?:\d{2})-\k<anno>$' si legge:

all'inizio e alla fine della linea /*(o stringa)*/ :

gruppo "anno" (
4 ripetizioni di un carattere numerico
) 
seguito da "-"
seguito da 
gruppo non catturante (
2 ripetizioni di un carattere numerico
) 
seguito da "-"
seguito da riferimento a gruppo "anno" /*(lo stesso testo catturato dal gruppo "anno")*/
```
2. Costruire una regex dall'italiano (ittore)

Salva la descrizione in un file di testo (es. regola.txt):

```bash
# Parola di almeno 3 lettere (incluse accentate) seguita da cifre
inizio assoluto della stringa
seguito da almeno 3 ripetizioni di un carattere nell'insieme [un carattere tra "a" e "z", "à", "è", "é", "ì", "ò", "ù"]
seguito da uno o più un carattere numerico
seguito da fine assoluta della stringa
```
Esegui ittore:

```bash
ittore regola.txt
```

3. Test automatici

```bash
./roundtrip.sh       # Verifica rapida di roundtrip (retoit -> ittore)
./test_valgrind.sh   # Suite completa con Valgrind (casi validi, file >4 KB e casi negativi)
```



