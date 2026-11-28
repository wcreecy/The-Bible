#!/usr/bin/env python3
"""Builds `The Bible (iOS)/OriginalWords.sqlite`, the Hebrew and Greek words behind each verse.

The sources are STEPBible-Data (Tyndale House Cambridge, CC BY 4.0), kept unedited in
`Scripts/data/stepbible/` (see `Scripts/data/README.md`):

    TAHOT *.txt   Hebrew OT, one word per line
    TAGNT *.txt   Greek NT, one word per line
    TBESH / TBESG Brief lexicons (definitions) keyed by extended Strong's number
    TEHMC / TEGMC Expansions of the Hebrew and Greek morphology (grammar) codes
    TIPNR         Proper names: who each person is, and the places, with every verse

It also reads `Scripts/data/ebible_kjv2006_usfm.zip`, the KJV with Strong's numbers from
eBible.org and CrossWire (public domain), to record the English the KJV uses for each word
("scornful" for לֵצִים, "mockers", in Psalm 1:1). See `kjv_renderings`.

    python3 -I Scripts/build_original_words.py              # build and replace the bundled database
    python3 -I Scripts/build_original_words.py --check      # report only; writes nothing
    python3 -I Scripts/build_original_words.py --no-edits   # STEPBible's dictionary text only
    python3 -I Scripts/build_original_words.py --kjv-only   # add the KJV's English to the bundled
                                                            # database in place (keeps its edits)

Hand edits to the dictionary (lemma, transliteration, gloss, definition) are kept in
`Scripts/data/lexicon_edits.csv`, which lists only the entries that differ from STEPBible's,
and are applied on every build so a rebuild doesn't undo them. `--no-edits` leaves them out
(the file is untouched). `Scripts/import_lexicon_edits.py` merges a new CSV into that file
and updates the bundled database without a rebuild.

Verse numbers are the KJV's, which the app keys everything by. TAHOT and TAGNT give the
English (NRSV) reference first and the Hebrew one in brackets, and the English numbering
matches the KJV, so the brackets are ignored. Two differences are handled here:

- Psalm titles are verse 0 in the source but part of verse 1 in the KJV, so their words
  are placed first in verse 1.
- Greek words carry which texts include them: N is the modern critical text and K is the
  text behind the KJV. A word in neither (only in "other" editions) is left out; `source`
  records N, K, or NK so the app can choose by translation. Hebrew words from the
  Leningrad text (L), the Qere (Q), and restored text (R) are kept; words added from the
  Greek (X) are not in the Hebrew Bible and are left out.

To keep the database small (about 20 MB, 8 MB compressed), it also:

- stores a search key beside each dictionary entry's lemma and transliteration, so the app can
  find an entry from "ἀγάπη", "agapē", or "agape";
- stores each distinct word once (`forms`) and each verse as a list of them (`words`);
- turns each word's grammar code into one English line ("Verb · Aorist Passive Indicative ·
  3rd Singular") using the expansion tables, and stores only those lines (`parses`);
- keeps, for each name in the Bible, who or what it is and how it's related (`names`), and
  links it to the verses it appears in by Strong's number (`name_verses`), because many
  people share a name and only the verse says which one is meant;
- strips punctuation from the ends of words and glosses ("λόγος," → "λόγος");
- reduces the Greek definitions to their English senses (no quoted Greek or Hebrew, Latin
  glosses, verse lists, or citations of other works) and cuts any definition over
  800 characters at a line break.

The build runs against a temporary file and replaces the bundled database only if it
succeeds. Coverage against `The Bible/KJVText.json` is printed, not enforced: it lists
KJV verses that have no words.
"""
import csv
import hashlib
import json
from collections import Counter
import pathlib
import re
import shutil
import sqlite3
import sys
import tempfile
import unicodedata
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Scripts" / "data" / "stepbible"
KJV = ROOT / "The Bible" / "KJVText.json"
OUTPUT = ROOT / "The Bible (iOS)" / "OriginalWords.sqlite"
LEXICON_EDITS = ROOT / "Scripts" / "data" / "lexicon_edits.csv"
TAGGED_KJV = ROOT / "Scripts" / "data" / "ebible_kjv2006_usfm.zip"

# The STEPBible abbreviations, in the KJV's book order.
ABBREVIATIONS = (
    "Gen Exo Lev Num Deu Jos Jdg Rut 1Sa 2Sa 1Ki 2Ki 1Ch 2Ch Ezr Neh Est Job Psa Pro Ecc Sng "
    "Isa Jer Lam Ezk Dan Hos Jol Amo Oba Jon Mic Nam Hab Zep Hag Zec Mal "
    "Mat Mrk Luk Jhn Act Rom 1Co 2Co Gal Eph Php Col 1Th 2Th 1Ti 2Ti Tit Phm Heb Jas 1Pe 2Pe "
    "1Jn 2Jn 3Jn Jud Rev"
).split()

# Group 1: book. 2: chapter. 3: verse. Then optional alternate numbering: "(heb ref)" in the
# Hebrew files; "[kjv chapter.verse]" in the Greek ones, where it is the KJV's number and
# the leading one is the Greek text's; "{where some editions place it}". Group 4: KJV
# chapter and 5: KJV verse from the brackets. 6: word number. 7: text type.
WORD_REF = re.compile(
    r"^(\w{3})\.(\d+)\.(\d+)(?:\[(\d+)\.(\d+)\])?(?:\{[^}]*\})?(?:\([^)]*\))?#(\d+)=(.+)$"
)
STRONGS = re.compile(r"[HG]\d{4}[A-Z]?")
# Cantillation marks, maqaf, and the verse-end and paseq signs clutter a word on a phone.
HEBREW_DISPLAY_STRIP = re.compile("[֑-֯־׀׃׆\\\\/]")
HTML_BREAK = re.compile(r"<\s*(?:br|lb)\s*/?\s*>", re.IGNORECASE)
HTML_TAG = re.compile(r"<[^>]+>")
SCRIPTURE_REFERENCE = re.compile(r"<ref=[^>]*>.*?</ref>", re.IGNORECASE | re.DOTALL)
# Punctuation the word files carry from the printed text ("λόγος," "Word."). It would make
# the same word look different and isn't part of it.
EDGE_PUNCTUATION = ",.;:?!·;—…"
# Longest definition kept, in characters. A few Greek entries run to several pages.
DEFINITION_LIMIT = 800


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_lines(path):
    # utf-8-sig: the Greek files start with a byte order mark. The names file has CRLF endings.
    return path.read_text(encoding="utf-8-sig").replace("\r", "").split("\n")


def trim_edges(text):
    return text.strip().strip(EDGE_PUNCTUATION + " ").strip()


# The apostrophe that marks a dropped vowel ("ἀλλ᾽") belongs to the word.
ELISION_MARKS = "’ʼ᾽"


def trim_word_edges(text):
    """A Greek word without the printed text's punctuation: the question mark (;), the raised dot
    (·), the paragraph sign (¶), brackets. Unicode has its own characters for the Greek ones, so
    this goes by category instead of a list."""
    def punctuation(character):
        return character not in ELISION_MARKS and (
            unicodedata.category(character).startswith("P") or character in "¶¬")

    start, end = 0, len(text)
    while start < end and punctuation(text[start]):
        start += 1
    while end > start and punctuation(text[end - 1]):
        end -= 1
    return text[start:end].strip()


def search_key(text):
    """What a word is matched on when someone types it: lowercase letters only, without accents,
    vowel points, or macrons, and with the Greek final sigma as an ordinary one. The app
    builds the same key from what is typed, so "ἀγάπη", "agapē", and "agape" all find G26."""
    decomposed = unicodedata.normalize("NFD", text.lower())
    letters = "".join(ch for ch in decomposed if unicodedata.category(ch)[0] == "L")
    return letters.replace("ς", "σ")


def hebrew_text(field):
    return re.sub(r"\s+", " ", HEBREW_DISPLAY_STRIP.sub("", field)).strip()


# Notes in the source's English that aren't part of the meaning: "{14.24}" marks a verse that
# some editions place elsewhere, and "¿" opens a question ("¿ not").
GLOSS_NOTES = re.compile(r"\{[^}]*\}|¿")


def hebrew_gloss(field):
    """'and/ <obj.>' → 'and (obj.)': the slashes mirror the Hebrew prefixes."""
    gloss = GLOSS_NOTES.sub("", field).replace("/", " ").replace("<", "(").replace(">", ")")
    return trim_edges(re.sub(r"\s+", " ", gloss))


# --- Greek definitions -----------------------------------------------------------------------
# The Greek lexicon (Abbott-Smith) is written for scholars: entries quote Greek phrases, Latin
# glosses, other works, and text-critical notes, and none of it reads without the Greek. The
# cleanup keeps the English meaning and drops the rest, clause by clause, so a sentence
# is either kept whole or removed rather than left with holes in it.

FOREIGN = re.compile("[Ͱ-Ͽἀ-῿֐-׿]")  # Greek and Hebrew letters
PARENTHETICAL = re.compile(r"\([^()]*\)|\[[^\[\]]*\]")
# Other works and scholars: what follows is commentary, not meaning.
COMMENTARY = re.compile(
    r"\b(reff?|Artt?|Cremer|Thayer|DB|DCG|MM|VGT|Exp|Deiss\w*|LAE|Dalman|Moulton|Lightfoot|Westcott|"
    r"Hort|Burkitt|Swete|Blass|Rutherford|Vulg|Syr\w*|Hatch|Field|Sanday|Kennedy|Selwyn|Mayor|"
    r"Ellicott|Lft|WM|Moult|Winer|Hdt|Xen|Plat|Thuc|Polyb|Jos|Philo|Epict|Plut|Syll|om|mg)\b"
)
VERSE_NUMBER = re.compile(r"\b\d{1,3}:\d{1,3}(?:[-–]\d+)?\b|\bvv?\.\s*\d+")
BOOK_CITATION = re.compile(r"\b(?:[1-3]\s?)?[A-Z][a-z]{1,4}\.?\s+\d+(?::\d+)?\b")
BOOK_ABBREVIATION = re.compile(
    r"(?<![A-Za-z])(?:[1-3]\s?)?(Mat|Mt|Mrk|Mk|Luk|Lk|Jhn|Act|Rom|Co|Gal|Eph|Php|Phil|Col|Th|Ti|Tit|"
    r"Phm|Heb|Jas|Pe|Jn|Jud|Rev|Gen|Exo|Lev|Num|Deu|Psa|Isa|Jer|Eze|Dan|Hos|Mic|Zec)\.?(?![A-Za-z])"
)
# What the verse references leave behind once they are removed ("enter: , , al.").
STRAY_ABBREVIATION = re.compile(r"(?<![A-Za-z])(al|ff|sq|sqq|ibid|etc|q\.v|l\.c|ll|cc|cf|sc)\.(?!\w)", re.IGNORECASE)
# Text-critical sigla ("a reason, cause WH, mg., R, mg.") and everything after them.
SIGLA_TAIL = re.compile(r"[\s,]+\b(WH|Rec|Treg|TR?|RV|AV|R)\b[\s,.].*$|[\s,]+\b(WH|Rec|Treg|TR?|RV|AV)\b$")
FOREIGN_RUN = re.compile(r"[\s,:;]*(?:[^\s,;:()]*[Ͱ-Ͽἀ-῿֐-׿][^\s,;:()]*[\s,:;]*)+")
# A clause that ends on one of these had its object cut out ("before εἰς" → "before").
DANGLING_END = re.compile(
    r"\b(before|with|of|in|to|by|for|from|and|or|the|a|an|on|at|as|after|into|upon|against|like|are|is|"
    r"adv|prep|cf|see|also|esp|e\.g|i\.e)\.?:?$",
    re.IGNORECASE,
)
LEFTOVER_MARKS = re.compile(r"[*=]|^in (?:OT|NT|LXX)\b", re.IGNORECASE)
SENSE_MARKER = re.compile(r"^(__)?([IVX]+\.|\d+\.|\([a-z]\)|[a-z]\))?\s*")


def english_words(text):
    return [word for word in re.findall(r"[A-Za-z][A-Za-z'’-]*", FOREIGN.sub(" ", text)) if len(word) > 1]


def foreign_ratio(text):
    letters = re.findall(r"[^\W\d_]", text)
    return len(FOREIGN.findall(text)) / len(letters) if letters else 0


def drop_citations(text):
    """Removes parentheses and brackets that hold Greek or Hebrew, scholarly notes, numbers, or
    only author abbreviations ("Plat., Xen., al."). Repeats so nested ones go too."""
    def keep(match):
        inner = match.group(0)
        if FOREIGN.search(inner) or COMMENTARY.search(inner) or re.search(r"\bLXX\b|\d", inner):
            return ""
        words = re.findall(r"[^\s,;()\[\]]+", inner)
        if (words and any(word.endswith(".") for word in words)
                and all(re.fullmatch(r"[A-ZÆŒ][\wæœ]*\.?|al\.|etc\.|ib\.|cf\.", word) for word in words)):
            return ""
        return inner

    previous = None
    while previous != text:
        previous, text = text, PARENTHETICAL.sub(keep, text)
    return text


def tidy_punctuation(text):
    if text.count('"') % 2:  # a quotation whose other half was cut
        text = text.replace('"', "")
    text = re.sub(r"\s+", " ", text)
    text = re.sub(r"\s+([,.;:)])", r"\1", text)
    text = re.sub(r"([(\[])\s+", r"\1", text)
    text = re.sub(r"[,;:]\s*(?=[,;:])", "", text)
    text = re.sub(r"\.{2,}", ".", text)
    text = re.sub(r"\(\s*[,.;:\s]*\)|\[\s*[,.;:\s]*\]", "", text)
    text = re.sub(r"[,;:]+\s*\.", ".", text)
    text = re.sub(r"\s+([,.;:)])", r"\1", text)
    return text.strip(" ,;:-–—")


def clean_greek_clause(clause):
    """The clause with its citations and Greek removed, or "" when too little English is left."""
    original = tidy_punctuation(clause)
    clause = SIGLA_TAIL.sub("", clause)
    clause = re.sub(r",?\s*\bLat\.\s.*$", "", clause)  # "Lat. oratio, sermo, …"
    clause = drop_citations(clause)
    clause = VERSE_NUMBER.sub("", clause)
    clause = BOOK_CITATION.sub("", clause)
    if COMMENTARY.search(clause):
        return ""
    clause = re.sub(r"\b\d+[a-z]{0,2}\b", "", clause)
    clause = STRAY_ABBREVIATION.sub("", clause)
    clause = BOOK_ABBREVIATION.sub("", clause)
    clause = re.sub(r",\s*al(?=[;.,]|$)", "", clause)
    clause = FOREIGN_RUN.sub(" ", clause) if FOREIGN.search(clause) else clause
    clause = tidy_punctuation(clause)
    if clause == original:
        return clause  # nothing was taken out
    # Something was cut, so keep what is left only if it still says something: a couple of words
    # ("a reason, cause"), not a dangling preposition or a leftover mark ("in OT, *", "= (which see)").
    if len(english_words(clause)) < 2 or DANGLING_END.search(clause) or LEFTOVER_MARKS.search(clause):
        return ""
    return clause


def greek_definition(text):
    """An Abbott-Smith entry reduced to its English senses, keeping the numbered outline."""
    kept = []
    for index, line in enumerate(text.split("\n")):
        line = line.strip()
        if not line or line.startswith("SYN"):  # SYN. compares Greek words
            continue
        marker = SENSE_MARKER.match(line)
        prefix = marker.group(0).strip()
        body = re.sub(r"\[[^\]]*LXX[^\]]*\]", "", line[marker.end():])  # which Hebrew words it translates
        if body.strip() in ("", "(AS)", "]"):
            continue
        if index == 0 and foreign_ratio(body) > 0:
            # The headword line. The card already shows the word, so keep only an English remark
            # in parentheses ("variant form of …").
            remarks = [clean_greek_clause(m.group(0)[1:-1]) for m in re.finditer(r"\([^()]*\)", body)
                       if not FOREIGN.search(m.group(0)) and not re.search(r"\d|\bsee\b", m.group(0))]
            remarks = [remark for remark in remarks if len(english_words(remark)) >= 3]
            if remarks:
                kept.append("; ".join(remarks))
            continue
        body = drop_citations(body)
        body = re.sub(r"^\s*[\]\[]\s*|\s*[\]\[]\s*$", "", body)  # a bracket whose other half was cut
        clauses = [clean_greek_clause(part) for part in re.split(r";\s*|(?<=[a-z)])\.\s+(?=[A-Z])", body)]
        clauses = [clause for clause in clauses if clause]
        if clauses:
            kept.append((prefix + " " if prefix else "") + "; ".join(clauses))
    return "\n".join(kept)


def plain_definition(raw, language):
    """The lexicon's HTML-ish markup as plain text with line breaks, shortened for a phone.

    Greek entries (Abbott-Smith) are cleaned down to their English senses: see `greek_definition`.
    The Hebrew entries are mostly plain English and mention verses only in running text
    ("first mentioned at 1Ki.7.13"), so they are kept as they are. Some entries end up empty;
    the app then shows only the entry's short gloss.
    """
    text = HTML_BREAK.sub("\n", raw)
    if language == "greek":
        text = SCRIPTURE_REFERENCE.sub("", text).replace("†", "")
    text = HTML_TAG.sub("", text)  # <b> and <i> keep their text
    if language == "greek":
        text = greek_definition(text)
    lines = [re.sub(r"[ \t]+", " ", line).strip(" ,;:") for line in text.split("\n")]
    text = "\n".join(line for line in lines if line)
    # Abbott-Smith marks its outline with underscores ("__1.", "__(a)"); the numbers are enough.
    text = re.sub(r"(?<![\w_])_{2,}\s*", "", text)
    return shorten(text)


def shorten(text):
    """Cuts a long definition at a line (or else word) boundary under DEFINITION_LIMIT."""
    if len(text) <= DEFINITION_LIMIT:
        return text
    cut = text.rfind("\n", 0, DEFINITION_LIMIT)
    if cut < DEFINITION_LIMIT // 3:
        cut = text.rfind(" ", 0, DEFINITION_LIMIT)
    return text[:cut].rstrip(" ,;:") + "…"


def kjv_structure():
    """[(name, {chapter: verse count})] in the KJV's order."""
    books = json.loads(KJV.read_text(encoding="utf-8"))
    return [
        (book["name"], {number: len(verses) for number, verses in enumerate(book["chapters"], 1)})
        for book in books
    ]


def parse_hebrew(paths, names, problems):
    words = []
    for path in paths:
        for line_number, line in enumerate(read_lines(path), 1):
            fields = line.split("\t")
            match = WORD_REF.match(fields[0])
            if not match or len(fields) < 5:
                continue
            abbreviation, chapter, verse, kjv_chapter, kjv_verse, number, text_type = match.groups()
            chapter, verse = kjv_chapter or chapter, kjv_verse or verse
            if abbreviation not in names:
                problems.append(f"{path.name}:{line_number}: unknown book {abbreviation!r}")
                continue
            if text_type[0] not in "LQR":
                continue
            roots = re.findall(r"\{([^}]+)\}", fields[4])
            root = STRONGS.match(roots[0]) if roots else None
            words.append({
                "book": names[abbreviation], "chapter": int(chapter), "verse": int(verse),
                "number": int(number), "original": hebrew_text(fields[1]),
                "translit": fields[2].replace("/", "").replace("\\", ""),
                "gloss": hebrew_gloss(fields[3]), "strongs": root.group(0) if root else None,
                "source": text_type[0],
                "codes": hebrew_root_code(fields[4], fields[5] if len(fields) > 5 else ""),
            })
    return words


def parse_greek(paths, names, problems):
    words = []
    for path in paths:
        for line_number, line in enumerate(read_lines(path), 1):
            fields = line.split("\t")
            match = WORD_REF.match(fields[0])
            if not match or len(fields) < 5:
                continue
            abbreviation, chapter, verse, kjv_chapter, kjv_verse, number, text_type = match.groups()
            chapter, verse = kjv_chapter or chapter, kjv_verse or verse
            if abbreviation not in names:
                problems.append(f"{path.name}:{line_number}: unknown book {abbreviation!r}")
                continue
            # Capital N or K: the word is in the critical text or the KJV's text.
            source = "".join(letter for letter in "NK" if letter in text_type)
            if not source:
                continue
            greek = re.match(r"^(.*?)\s*\(([^)]*)\)\s*$", fields[1])
            strongs = fields[3].partition("=")[0]
            root = STRONGS.match(strongs)
            words.append({
                "book": names[abbreviation], "chapter": int(chapter), "verse": int(verse),
                "number": int(number), "original": trim_word_edges(greek.group(1) if greek else fields[1]),
                "translit": greek.group(2) if greek else "",
                "gloss": hebrew_gloss(fields[2].replace("/", "")),
                "strongs": root.group(0) if root else None, "source": source,
                "codes": greek_codes(fields[3]),
            })
    return words


def parse_lexicon(path, language):
    """{strongs: row} keyed by the disambiguated Strong's number the word files use.

    That is the first word of the second column ("H0430G = a Name of"). The third column is
    the entry a name or variant points to, so it can't be the key.
    """
    entries = {}
    for line in read_lines(path):
        fields = line.split("\t")
        key_match = STRONGS.match(fields[1].strip()) if len(fields) > 1 else None
        if len(fields) < 8 or not key_match:
            continue
        key = key_match.group(0)
        entries.setdefault(key, (
            key, language, fields[3].strip(), fields[4].strip(),
            fields[6].strip(), plain_definition("\t".join(fields[7:]), language),
        ))
    return entries


# The columns of `lexicon_edits.csv`, and of the CSVs `import_lexicon_edits.py` reads. A row
# is a whole entry: every column replaces STEPBible's.
EDIT_COLUMNS = ("strongs_number", "language", "lemma", "transliteration", "gloss", "definition")


def read_lexicon_edits(path):
    """{strongs: entry} from a CSV with `EDIT_COLUMNS`, in `parse_lexicon`'s entry form."""
    if not path.exists():
        return {}
    with path.open(newline="", encoding="utf-8-sig") as file:
        reader = csv.DictReader(file)
        missing = [column for column in EDIT_COLUMNS if column not in (reader.fieldnames or [])]
        if missing:
            sys.exit(f"{path.name} has no {', '.join(missing)} column.")
        edits = {}
        for line, row in enumerate(reader, 2):
            key = row["strongs_number"].strip()
            if not STRONGS.fullmatch(key):
                sys.exit(f"{path.name} line {line}: {key!r} isn't a Strong's number.")
            if key in edits:
                sys.exit(f"{path.name} lists {key} twice.")
            edits[key] = (key, row["language"].strip(), row["lemma"], row["transliteration"],
                          row["gloss"], row["definition"])
    return edits


def write_lexicon_edits(path, edits):
    with path.open("w", newline="", encoding="utf-8") as file:
        writer = csv.writer(file)
        writer.writerow(EDIT_COLUMNS)
        writer.writerows(edits[key] for key in sorted(edits))


def apply_lexicon_edits(entries, edits, warnings):
    """The entries with their edited versions in place of STEPBible's. An edit for an entry
    the database doesn't have, or in the other language, is left out and reported."""
    by_key = {entry[0]: entry for entry in entries}
    applied = 0
    for key, edit in sorted(edits.items()):
        original = by_key.get(key)
        if original is None:
            warnings.append(f"Lexicon edit for {key} skipped: no word uses that entry.")
        elif original[1] != edit[1]:
            warnings.append(f"Lexicon edit for {key} skipped: it's {edit[1]}, the entry is {original[1]}.")
        else:
            by_key[key] = edit
            applied += 1
    return [by_key[entry[0]] for entry in entries], applied


# --- Grammar ---------------------------------------------------------------------------------
# Each word has a morphology code ("V-API-3S", "HVqp3ms"). STEPBible's TEGMC and TEHMC tables
# expand every code into pairs ("Function=Verb; Tense=Aorist; …"), which this turns into one
# short line. Only the word's own element is described; a Hebrew prefix ("and", "the") is
# already in its gloss.

# The pairs, read in this order, make the line: the function, then what the word does or is
# (stem, tense, voice, mood, form), then who or what it applies to. Greek reads case, person,
# number, gender; Hebrew person, gender, number, state.
MORPHOLOGY_WHAT = ("Extra", "Stem", "Tense", "Voice", "Mood", "Form")
MORPHOLOGY_WHO = {
    "greek": ("Case", "Person", "Number", "Gender"),
    "hebrew": ("Person", "Gender", "Number", "State"),
}
HENCE = re.compile(r"\s*\(hence [^)]*\)")


def morphology_pairs(text):
    """[(key, value)] from "Function=Verb; Stem=Qal (hence Action=Simple; Voice=Active)".

    The parentheses hold explanations with semicolons of their own, so split outside them."""
    parts, depth, current = [], 0, ""
    for character in text:
        depth += (character == "(") - (character == ")")
        if character == ";" and depth == 0:
            parts.append(current)
            current = ""
        else:
            current += character
    parts.append(current)
    pairs = []
    for part in parts:
        key, separator, value = part.partition("=")
        if separator:
            pairs.append((key.strip(), HENCE.sub("", value).strip()))
    return pairs


def morphology_line(expansion, language):
    """One readable line for a code's expansion: "Verb · Aorist Passive Indicative · 3rd Singular"."""
    values = {}
    for key, value in morphology_pairs(expansion):
        if value:
            values.setdefault(key, value)
    segments = [values.get("Function", "")]
    segments.append(" ".join(values[key] for key in MORPHOLOGY_WHAT if key in values))
    who = [values[key] for key in MORPHOLOGY_WHO[language] if key in values]
    if "Name type" in values:
        who.append(f"{values['Name type']} name")
    segments.append(" ".join(who))
    return " · ".join(segment for segment in segments if segment)


def parse_morphology_table(path):
    """{code: expansion} from a TEGMC or TEHMC file (the codes used in the tagged texts)."""
    codes = {}
    for line in read_lines(path):
        cells = line.split("\t")
        if len(cells) >= 2 and re.fullmatch(r"[A-Za-z][A-Za-z0-9\-]*", cells[0].strip()) and "=" in cells[1]:
            codes.setdefault(cells[0].strip(), cells[1].strip())
    return codes


def hebrew_root_code(strongs_field, grammar_field):
    """The grammar code of a Hebrew word's root, as a tuple of one code, or ().

    "H9003/{H7225G}" and "HR/Ncfsa" line up element by element (a prefix, the root in braces).
    The first element's letter says the language (H Hebrew, A Aramaic) and is left off the
    rest, so it is put back to find them in the table."""
    elements, grammar = strongs_field.split("/"), grammar_field.split("/")
    if not grammar or not grammar[0]:
        return ()
    for index, element in enumerate(elements):
        if "{" in element and index < len(grammar) and grammar[index]:
            return (grammar[index] if index == 0 else grammar[0][0] + grammar[index],)
    return ()


def greek_codes(field):
    """The grammar codes of a Greek word: "G2424G=N-GSM-P" → ("N-GSM-P",). Two words written as
    one ("G1473=P-1NS + G2532=CONJ") give both."""
    codes = []
    for part in field.split("+"):
        _, separator, code = part.partition("=")
        if separator and code.strip():
            codes.append(code.strip())
    return tuple(codes)


def describe_codes(codes, table, language):
    """The line for a word's codes, joined with " + " for a word made of two; None if unknown."""
    lines = [morphology_line(table[code], language) for code in codes if code in table]
    return " + ".join(lines) if lines and len(lines) == len(codes) else None


# --- Names -----------------------------------------------------------------------------------
# TIPNR lists every proper name with a unique identity for each individual: Aaron the priest
# is not Aaron the name of someone else. A record is a "$========== PERSON(s)" line, a line
# of facts, and then one line per spelling (Hebrew, Greek, Aramaic) with its Strong's number
# and every verse. The same name and Strong's number can belong to several records (there are
# dozens of Zechariahs), so a verse is what says which one.

NAME_MARKERS = re.compile(r"\((?:d|a|f|\?)\)|_\d+|=[HG]\d{4}[A-Z]?|@\S*")
NAME_REFERENCE = re.compile(r"^([1-3A-Za-z]{3})\.(\d+)\.(\d+)[a-z]?$")


def plain_name(text):
    """"Amram@Exo.6.18-1Ch" → "Amram"; "Etam_2" → "Etam"."""
    return NAME_MARKERS.sub("", text).strip(" ,+-|>")


def relatives(text, joiner=", "):
    """A list of related names ("Moses@Exo.2.10-Rev, Miriam@Exo.15.20-Mic") as plain names."""
    names = [plain_name(token) for token in re.split(r"\s*[,+]\s*", text)]
    return joiner.join(name for name in names if name)


def parse_names(path, book_numbers, resolve, problems):
    """([name rows], [(strongs, book, chapter, verse, name id)]) from the TIPNR file."""
    lines = read_lines(path)
    records, links, seen = [], [], set()
    index = 0
    while index < len(lines):
        if not lines[index].startswith("$========== "):
            index += 1
            continue
        top = (lines[index + 1] if index + 1 < len(lines) else "").split("\t")
        cursor = index + 2
        spellings = []
        while cursor < len(lines) and lines[cursor].startswith("– "):
            spellings.append(lines[cursor].split("\t"))
            cursor += 1
        index = cursor
        if len(top) < 9 or "@" not in top[0]:
            continue

        cells = [cell.strip() for cell in top]
        kind = cells[8]
        is_place = kind == "Place"
        area = "" if cells[6] in ("", ">") else cells[6]
        name_id = len(records) + 1
        record_name = plain_name(cells[0].split("@")[0])
        records.append((
            name_id, record_name, kind,
            "" if is_place else cells[1],
            "" if is_place else relatives(cells[2], " and "),
            "" if is_place else relatives(cells[3]),
            "" if is_place else relatives(cells[4]),
            "" if is_place else relatives(cells[5]),
            area,
        ))
        # "– Group" lines are the people descended from this person (the Jews under Judah, the
        # Israelites under Israel) or who live in this place. They are not the individual, so each
        # group gets a card of its own, named by the alias ("Jews|Judah") or else the record.
        # Other spellings under the same alias ("Jews" in Aramaic, "Jewish") belong to it too.
        group_aliases = {
            plain_name(spelling[1].split("|")[0])
            for spelling in spellings
            if spelling[0].strip() == "– Group" and "|" in spelling[1]
        }
        groups = {}
        for spelling in spellings:
            label = spelling[0].strip()
            if label.startswith("– Total") or len(spelling) < 5:
                continue
            strongs = re.match(r"^([HG]\d{4}[A-Z]?)«", spelling[2].strip())
            if not strongs:
                continue
            alias = plain_name(spelling[1].split("|")[0]) if "|" in spelling[1] else ""
            target = name_id
            if label == "– Group" or (alias and alias in group_aliases):
                group_name = alias or record_name
                if group_name not in groups:
                    groups[group_name] = len(records) + 1
                    records.append((
                        groups[group_name], group_name, "Group",
                        f"People of {record_name}" if is_place else f"People descended from {record_name}",
                        "", "", "", "", "",
                    ))
                target = groups[group_name]
            for reference in re.split(r"[;,]\s*", spelling[4]):
                match = NAME_REFERENCE.match(reference.strip())
                if not match or match.group(1) not in book_numbers:
                    continue
                verse = max(int(match.group(3)), 1)  # verse 0 is a Psalm title, part of verse 1
                link = (resolve(strongs.group(1)), book_numbers[match.group(1)], int(match.group(2)), verse, target)
                if link not in seen:
                    seen.add(link)
                    links.append(link)
    return records, links


def fold_psalm_titles(words):
    """Moves verse 0 (a Psalm title) to the front of verse 1, where the KJV prints it."""
    folded = []
    for word in words:
        if word["verse"] == 0:
            # Word numbers restart at 1 in each verse; subtracting 1000 sorts title words first.
            word = {**word, "verse": 1, "number": word["number"] - 1000}
        folded.append(word)
    return folded


# --- The KJV's English for each word -----------------------------------------------------------
# The eBible.org KJV tags its English with Strong's numbers: "the \w scornful|strong="H3887"\w*".
# Inside the words of Jesus and "LORD" the tag is "\+w … \+w*". One tag can cover a phrase
# ("of the mouth" for one Greek word), and the footnotes (\f … \f*) carry no tags of their own.

USFM_TOKEN = re.compile(
    r'\\c\s+(?P<chapter>\d+)|\\v\s+(?P<verse>\d+)'
    r'|\\\+?w\s+(?P<english>[^|\\]*(?:\\\+?[a-z]+\*?[^|\\]*)*)\|strong="(?P<strongs>[HG]\d+)"\\\+?w\*'
)
USFM_NOTE = re.compile(r"\\f\s.*?\\f\*|\\x\s.*?\\x\*", re.DOTALL)
USFM_MARKER = re.compile(r"\\\+?[a-z]+\d*\*?")


def base_strongs(key):
    """"H0376G" and "H376" as "H0376": the plain number, which is all the KJV's tags have."""
    digits = re.match(r"([HG])0*(\d+)", key)
    return f"{digits.group(1)}{int(digits.group(2)):04d}" if digits else key


def parse_tagged_kjv(path):
    """{(book, chapter, verse): [(strongs, english)]}, the KJV's tagged English in reading
    order, with `book` the 1-based index in the KJV's order. Neighboring words with the same
    number are one phrase ("the heaven", "it becometh"). A Psalm title (\\d, before verse 1)
    is part of verse 1, as in the KJV text and the word files."""
    verses = {}
    with zipfile.ZipFile(path) as archive:
        # Named "02-GEN…" to "96-REV…": the file order is the KJV's book order.
        names = sorted(name for name in archive.namelist() if name.endswith(".usfm"))
        if len(names) != 66:
            sys.exit(f"{path.name} has {len(names)} books; expected 66.")
        for book, name in enumerate(names, 1):
            text = USFM_NOTE.sub("", archive.read(name).decode("utf-8-sig"))
            chapter, verse, previous_end = 0, 1, None
            for token in USFM_TOKEN.finditer(text):
                if token.group("chapter"):
                    chapter, verse, previous_end = int(token.group("chapter")), 1, None
                    continue
                if token.group("verse"):
                    verse, previous_end = int(token.group("verse")), None
                    continue
                if chapter == 0:
                    continue
                english = re.sub(r"\s+", " ", USFM_MARKER.sub("", token.group("english")))
                english = trim_edges(english)
                if not english:
                    continue
                number = base_strongs(token.group("strongs"))
                occurrences = verses.setdefault((book, chapter, verse), [])
                between = text[previous_end:token.start()] if previous_end is not None else "x"
                if occurrences and occurrences[-1][0] == number and not USFM_MARKER.sub("", between).strip():
                    occurrences[-1] = (number, f"{occurrences[-1][1]} {english}")
                else:
                    occurrences.append((number, english))
                previous_end = token.end()
    return verses


def kjv_renderings(words, tagged, book_order):
    """Sets each word's `kjv`: the English the KJV translates it with in that verse, matched by
    Strong's number. A number used once in the verse takes all of the KJV's English for it
    ("shall … live"); a number used several times is paired in order, the first Hebrew or Greek
    word with the first English one. Greek words only in the critical text have no KJV English.
    Returns how many of the KJV's tagged phrases were matched to a word."""
    matched = 0
    verse_words = {}
    for word in words:
        word["kjv"] = None
        if word["strongs"] and (word["strongs"][0] == "H" or "K" in word["source"]):
            key = (book_order[word["book"]] + 1, word["chapter"], word["verse"])
            verse_words.setdefault(key, []).append(word)
    for key, group in verse_words.items():
        english = {}
        for number, text in tagged.get(key, []):
            english.setdefault(number, []).append(text)
        originals = {}
        for word in sorted(group, key=lambda w: w["number"]):
            originals.setdefault(base_strongs(word["strongs"]), []).append(word)
        for number, same in originals.items():
            texts = english.get(number, [])
            if not texts:
                continue
            if len(same) == 1:
                same[0]["kjv"] = " … ".join(dict.fromkeys(texts))
                matched += len(texts)
            else:
                for word, text in zip(same, texts):
                    word["kjv"] = text
                    matched += 1
    return matched


def add_kjv_renderings_in_place(check_only):
    """Adds (or replaces) the KJV's English in the bundled database without rebuilding it, so
    edits made to the database since its last build are kept."""
    kjv = kjv_structure()
    book_names = {index: name for index, (name, _) in enumerate(kjv, 1)}
    book_order = {name: index for index, (name, _) in enumerate(kjv)}
    database = sqlite3.connect(OUTPUT)
    words = [
        {"book": book_names[book], "chapter": chapter, "verse": verse, "number": position,
         "strongs": strongs, "source": source}
        for book, chapter, verse, position, strongs, source in database.execute(
            "SELECT word.book, word.chapter, word.verse, word.position, form.strongs, form.source "
            "FROM words AS word JOIN forms AS form ON form.id = word.form")
    ]
    tagged = parse_tagged_kjv(TAGGED_KJV)
    tagged_count = sum(len(occurrences) for occurrences in tagged.values())
    rendered_count = kjv_renderings(words, tagged, book_order)
    print(f"{sum(1 for word in words if word['kjv']):,} of {len(words):,} words have the KJV's English; "
          f"{rendered_count:,} of its {tagged_count:,} tagged phrases matched a word "
          f"({100 * rendered_count / max(tagged_count, 1):.0f}%).")
    if check_only:
        print("Nothing written.")
        return
    columns = [row[1] for row in database.execute("PRAGMA table_info(words)")]
    if "rendering" not in columns:
        database.execute("ALTER TABLE words ADD COLUMN rendering INTEGER REFERENCES renderings(id)")
    database.execute("DROP TABLE IF EXISTS renderings")
    database.execute("CREATE TABLE renderings (id INTEGER PRIMARY KEY, english TEXT NOT NULL)")
    counts = Counter(word["kjv"] for word in words if word["kjv"])
    ids = {text: number for number, (text, _) in enumerate(counts.most_common(), 1)}
    database.executemany("INSERT INTO renderings VALUES (?,?)", [(number, text) for text, number in ids.items()])
    database.executemany(
        "UPDATE words SET rendering = ? WHERE book = ? AND chapter = ? AND verse = ? AND position = ?",
        [(ids.get(word["kjv"]), book_order[word["book"]] + 1, word["chapter"], word["verse"], word["number"])
         for word in words],
    )
    database.execute("INSERT OR REPLACE INTO meta VALUES (?,?)", (TAGGED_KJV.name, sha256(TAGGED_KJV)))
    database.commit()
    database.execute("VACUUM")
    database.close()
    print(f"Updated {OUTPUT.relative_to(ROOT)} ({OUTPUT.stat().st_size:,} bytes).")


SCHEMA = """
-- A verse's words, in order. `book` is the 1-based index in the KJV's book order.
CREATE TABLE words (
    book INTEGER NOT NULL,
    chapter INTEGER NOT NULL,
    verse INTEGER NOT NULL,
    position INTEGER NOT NULL,
    form INTEGER NOT NULL REFERENCES forms(id),
    -- The English the KJV uses for this word here, when its tags have the word's number.
    rendering INTEGER REFERENCES renderings(id),
    PRIMARY KEY (book, chapter, verse, position)
) WITHOUT ROWID;
-- Each distinct piece of the KJV's English ("scornful", "shall … live"), most common first.
CREATE TABLE renderings (id INTEGER PRIMARY KEY, english TEXT NOT NULL);
-- Each distinct word as it appears (many of the 445,000 words repeat), most common first.
-- `source` is N, K, or NK for Greek (see the build script) and L, Q, or R for Hebrew.
CREATE TABLE forms (
    id INTEGER PRIMARY KEY,
    original TEXT NOT NULL,
    translit TEXT NOT NULL,
    gloss TEXT NOT NULL,
    strongs TEXT,
    source TEXT NOT NULL,
    parse INTEGER REFERENCES parses(id)
);
-- A word's grammar as one English line, shared by every word with the same parse.
CREATE TABLE parses (id INTEGER PRIMARY KEY, description TEXT NOT NULL);
-- Who or what a name is. `kind` is the source's type: Male, Female, Group, Place, and so on.
CREATE TABLE names (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    kind TEXT NOT NULL,
    description TEXT NOT NULL,
    parents TEXT NOT NULL,
    siblings TEXT NOT NULL,
    partners TEXT NOT NULL,
    offspring TEXT NOT NULL,
    area TEXT NOT NULL
);
-- The verses a name's Strong's number refers to this individual in.
CREATE TABLE name_verses (
    strongs TEXT NOT NULL,
    book INTEGER NOT NULL,
    chapter INTEGER NOT NULL,
    verse INTEGER NOT NULL,
    name INTEGER NOT NULL REFERENCES names(id),
    PRIMARY KEY (strongs, book, chapter, verse, name)
) WITHOUT ROWID;
CREATE TABLE lexicon (
    strongs TEXT PRIMARY KEY,
    language TEXT NOT NULL,
    lemma TEXT NOT NULL,
    translit TEXT NOT NULL,
    gloss TEXT NOT NULL,
    definition TEXT NOT NULL,
    lemma_key TEXT NOT NULL,
    translit_key TEXT NOT NULL
) WITHOUT ROWID;
CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID;
"""

# Built after the rows are in, which is faster than updating them on every insert. Word
# Study looks words up by Strong's number (how often a word is used, and where); without
# these each lookup reads all 445,000 words.
INDEXES = """
CREATE INDEX forms_strongs ON forms(strongs);
CREATE INDEX words_form ON words(form);
"""


def main():
    check_only = "--check" in sys.argv
    if "--kjv-only" in sys.argv:
        add_kjv_renderings_in_place(check_only)
        return
    kjv = kjv_structure()
    if len(kjv) != len(ABBREVIATIONS):
        sys.exit(f"The KJV has {len(kjv)} books; expected {len(ABBREVIATIONS)}.")
    names = {abbreviation: name for abbreviation, (name, _) in zip(ABBREVIATIONS, kjv)}

    hebrew_paths = sorted(SOURCES.glob("TAHOT*.txt"))
    greek_paths = sorted(SOURCES.glob("TAGNT*.txt"))
    lexicon_paths = {"hebrew": next(iter(SOURCES.glob("TBESH*.txt")), None),
                     "greek": next(iter(SOURCES.glob("TBESG*.txt")), None)}
    grammar_paths = {"hebrew": next(iter(SOURCES.glob("TEHMC*.txt")), None),
                     "greek": next(iter(SOURCES.glob("TEGMC*.txt")), None)}
    names_path = next(iter(SOURCES.glob("TIPNR*.txt")), None)
    if not TAGGED_KJV.exists():
        sys.exit(f"{TAGGED_KJV.relative_to(ROOT)} is missing; Scripts/data/README.md says where it's from.")
    if (len(hebrew_paths) != 4 or len(greek_paths) != 2 or not all(lexicon_paths.values())
            or not all(grammar_paths.values()) or not names_path):
        sys.exit(
            f"Expected 4 TAHOT, 2 TAGNT, TBESH, TBESG, TEHMC, TEGMC, and TIPNR files in "
            f"{SOURCES.relative_to(ROOT)}.\n"
            "They are not in git; Scripts/data/README.md says where to download them."
        )

    problems = []
    hebrew = fold_psalm_titles(parse_hebrew(hebrew_paths, names, problems))
    greek = parse_greek(greek_paths, names, problems)
    if problems:
        print("\n".join(problems[:50]))
        sys.exit(1)

    words = hebrew + greek
    lexicon = {}
    for language, path in lexicon_paths.items():
        lexicon.update(parse_lexicon(path, language))

    # A word file's suffix (G3700G) sometimes differs from the lexicon's (G3700), or a number
    # has only lettered entries (G0256 → G0256G). Point such words at the nearest entry so
    # the app's lookup is a plain match. Anything still unmatched is reported below.
    def resolve(key):
        if key is None or key in lexicon:
            return key
        for candidate in (key[:5], *sorted(k for k in lexicon if k.startswith(key[:5]))):
            if candidate in lexicon:
                return candidate
        return key

    for word in words:
        word["strongs"] = resolve(word["strongs"])

    # Each word's grammar as a line of English, from the expansion tables.
    tables = {language: parse_morphology_table(path) for language, path in grammar_paths.items()}
    for word in hebrew:
        word["parse"] = describe_codes(word["codes"], tables["hebrew"], "hebrew")
    for word in greek:
        word["parse"] = describe_codes(word["codes"], tables["greek"], "greek")

    book_order = {name: index for index, (name, _) in enumerate(kjv)}
    tagged = parse_tagged_kjv(TAGGED_KJV)
    tagged_count = sum(len(occurrences) for occurrences in tagged.values())
    rendered_count = kjv_renderings(words, tagged, book_order)

    # A word's position is its order within the verse. Words are unique by (verse, number).
    seen, rows = set(), []
    words.sort(key=lambda w: (book_order[w["book"]], w["chapter"], w["verse"], w["number"]))
    position = 0
    previous = None
    for word in words:
        verse_key = (word["book"], word["chapter"], word["verse"])
        position = position + 1 if verse_key == previous else 1
        previous = verse_key
        if (*verse_key, position) in seen:
            sys.exit(f"Duplicate word at {verse_key} position {position}.")
        seen.add((*verse_key, position))
        rows.append((*verse_key, position, word["original"], word["translit"], word["gloss"],
                     word["strongs"], word["source"], word["parse"], word["kjv"]))

    # Report: KJV verses with no words, and words for verses the KJV doesn't have.
    covered = {(r[0], r[1], r[2]) for r in rows}
    missing = [f"{name} {chapter}:{verse}"
               for name, chapters in kjv for chapter, count in chapters.items()
               for verse in range(1, count + 1) if (name, chapter, verse) not in covered]
    kjv_verses = {(name, chapter, verse)
                  for name, chapters in kjv for chapter, count in chapters.items()
                  for verse in range(1, count + 1)}
    extra = sorted(covered - kjv_verses)
    unknown = sorted({r[7] for r in rows if r[7] and r[7] not in lexicon})
    unused = {r[7] for r in rows if r[7]}
    used_lexicon = [entry for key, entry in sorted(lexicon.items()) if key in unused]
    uses_edits = "--no-edits" not in sys.argv and LEXICON_EDITS.exists()
    edit_warnings, edits_applied = [], 0
    if uses_edits:
        used_lexicon, edits_applied = apply_lexicon_edits(
            used_lexicon, read_lexicon_edits(LEXICON_EDITS), edit_warnings)

    book_numbers = {abbreviation: number for number, abbreviation in enumerate(ABBREVIATIONS, 1)}
    name_rows, name_links = parse_names(names_path, book_numbers, resolve, problems)
    if problems:
        print("\n".join(problems[:50]))
        sys.exit(1)
    # How well the names line up with the words: a link is useful when the verse has a word
    # with that Strong's number.
    strongs_by_verse = {}
    for row in rows:
        if row[7]:
            strongs_by_verse.setdefault((book_order[row[0]] + 1, row[1], row[2]), set()).add(row[7])
    matched = sum(1 for strongs, book, chapter, verse, _ in name_links
                  if strongs in strongs_by_verse.get((book, chapter, verse), ()))

    print(f"{len(hebrew)} Hebrew and {len(greek)} Greek words in {len(covered)} verses.")
    print(f"{len(used_lexicon)} lexicon entries used; {len(unknown)} Strong's numbers have no entry"
          + (f": {', '.join(unknown[:20])}" if unknown else "."))
    print(f"{len(missing)} KJV verses have no words" + (f": {', '.join(missing[:40])}" if missing else "."))
    if len(missing) > 40:
        print(f"  … and {len(missing) - 40} more")
    print(f"{len(extra)} verses with words aren't in the KJV" + (f": {extra[:20]}" if extra else "."))
    for language, group in (("Hebrew", hebrew), ("Greek", greek)):
        described = sum(1 for word in group if word["parse"])
        print(f"{described:,} of {len(group):,} {language} words have a grammar line"
              + ("." if described == len(group) else f"; {len(group) - described:,} don't."))
    print(f"{len(name_rows):,} names ({sum(1 for r in name_rows if r[2] == 'Place'):,} places) with "
          f"{len(name_links):,} verse links; {matched:,} of the links land on a word with that "
          f"Strong's number ({100 * matched / max(len(name_links), 1):.0f}%).")
    in_kjv = [row for row in rows if row[7] and (row[7][0] == "H" or "K" in row[8])]
    print(f"{sum(1 for row in in_kjv if row[10]):,} of {len(in_kjv):,} numbered words in the KJV's "
          f"texts have the KJV's English; {rendered_count:,} of its {tagged_count:,} tagged phrases "
          f"matched a word ({100 * rendered_count / max(tagged_count, 1):.0f}%).")
    if uses_edits:
        print(f"{edits_applied:,} dictionary entries use the hand edits in "
              f"{LEXICON_EDITS.relative_to(ROOT)}.")
        if edit_warnings:
            print("\n".join(edit_warnings[:20]))
    else:
        print("Dictionary entries are STEPBible's, without hand edits.")
    if check_only:
        print("Nothing written.")
        return

    meta = {
        "attribution": "Data from STEPBible.org and Tyndale House Cambridge, CC BY 4.0 "
                       "(https://github.com/STEPBible/STEPBible-Data).",
        **{path.name: sha256(path) for path in [
            *hebrew_paths, *greek_paths, *lexicon_paths.values(), *grammar_paths.values(), names_path,
        ]},
        **({LEXICON_EDITS.name: sha256(LEXICON_EDITS)} if uses_edits else {}),
        TAGGED_KJV.name: sha256(TAGGED_KJV),
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        temporary = pathlib.Path(folder) / "OriginalWords.sqlite"
        database = sqlite3.connect(temporary)
        database.executescript(SCHEMA)
        forms = Counter(row[4:10] for row in rows)
        form_ids = {form: number for number, (form, _) in enumerate(forms.most_common(), 1)}
        parse_counts = Counter(row[9] for row in rows if row[9])
        parse_ids = {text: number for number, (text, _) in enumerate(parse_counts.most_common(), 1)}
        database.executemany("INSERT INTO parses VALUES (?,?)",
                             [(number, text) for text, number in parse_ids.items()])
        database.executemany("INSERT INTO forms VALUES (?,?,?,?,?,?,?)",
                             [(number, *form[:5], parse_ids.get(form[5])) for form, number in form_ids.items()])
        database.executemany("INSERT INTO names VALUES (?,?,?,?,?,?,?,?,?)", name_rows)
        database.executemany("INSERT INTO name_verses VALUES (?,?,?,?,?)", name_links)
        rendering_counts = Counter(row[10] for row in rows if row[10])
        rendering_ids = {text: number for number, (text, _) in enumerate(rendering_counts.most_common(), 1)}
        database.executemany("INSERT INTO renderings VALUES (?,?)",
                             [(number, text) for text, number in rendering_ids.items()])
        database.executemany("INSERT INTO words VALUES (?,?,?,?,?,?)",
                             [(book_order[row[0]] + 1, *row[1:4], form_ids[row[4:10]], rendering_ids.get(row[10]))
                              for row in rows])
        database.executemany(
            "INSERT INTO lexicon VALUES (?,?,?,?,?,?,?,?)",
            [(*entry, search_key(entry[2]), search_key(entry[3])) for entry in used_lexicon],
        )
        database.executemany("INSERT INTO meta VALUES (?,?)", sorted(meta.items()))
        database.executescript(INDEXES)
        database.commit()
        database.execute("VACUUM")
        database.close()
        # The temporary folder may be on another volume, so move rather than rename.
        shutil.move(str(temporary), OUTPUT)
    print(f"Wrote {len(rows)} words to {OUTPUT.relative_to(ROOT)} ({OUTPUT.stat().st_size:,} bytes).")


if __name__ == "__main__":
    main()
