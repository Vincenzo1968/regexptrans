regexptrans
===========

`regexptrans` è una suite a riga di comando composta da due strumenti complementari per tradurre espressioni regolari (sintassi PCRE-like) in una descrizione leggibile in italiano e viceversa:

- **`retoit`** (*Regexp to Italian*): legge un'espressione regolare e ne genera la spiegazione passo passo in italiano, con commenti esplicativi.
- **`ittore`** (*Italian to Regexp*): legge una descrizione testuale in italiano (anche scritta a mano, con commenti `#`, `//` o `/* ... */`) e ricostruisce l'espressione regolare corrispondente.

## Funzionalità principali

- **Caratteri e codifiche**: Supporto UTF-8 completo, classi di caratteri (positive, negative, intervalli, escape, POSIX, ASCII `\cX`) e abbreviazioni (`\d`, `\w`, `\s`).
- **Quantificatori e gruppi**: Supporto per quantificatori avidi, riluttanti e possessivi; gruppi catturanti, non catturanti, atomici, con nome e rami vuoti.
- **Riferimenti e logica avanzata**: Backreference numerici e nominali, ricorsioni/subroutine, espressioni condizionali e verbi di controllo del backtracking.
- **Ancore e pattern speciali**: Lookaround (positivi/negativi, lookbehind), ancore (`^`, `$`, `\b`, ecc.), reset del match `\K`, flag inline e proprietà Unicode.


## Compilazione e installazione

```bash
autoreconf -i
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



