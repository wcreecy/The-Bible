#!/usr/bin/env python3
"""Load the editorial cross-reference notes and remove the excluded cross references.

    python3 Scripts/add_cross_reference_notes.py [--dry-run]

Sources (both edited by hand as each book is reviewed):

- cross_reference_notes.json: a sentence explaining how two verses relate, for the Scripture
  Connections rows. Loaded into chapter_cross_reference_notes in file order; where a pair has
  more than one note, the app uses the first.
- cross_reference_exclusions.json: cross references removed after review, each with its
  reason. It lives in `The Bible (iOS)Tests/` so ChapterCrossReferenceReviewTests can read it
  from the test bundle. Their rows are deleted from chapter_related_verses and
  chapter_scripture_connections. The file keeps the reference and the reason, so a removal
  can be reviewed again later; the database never needs to.
- cross_reference_additions.json: cross references kept after review that the OpenBible
  rebuild doesn't produce as written, such as a passage range edited by hand. Added to
  chapter_related_verses with the votes listed. An addition with "replaces" takes the place of
  that rebuilt cross reference, keeping its position; any other is inserted at "position" (its
  place in the chapter's final order, counting from 0). Additions are applied after exclusions.

Safe to run again: the notes table is replaced, and exclusions already removed are skipped.
"""

import json
import sqlite3
import sys
from pathlib import Path

from insights_common import DATABASE

SCRIPTS = Path(__file__).resolve().parent
NOTES = SCRIPTS / "cross_reference_notes.json"
EXCLUSIONS = SCRIPTS.parent / "The Bible (iOS)Tests" / "cross_reference_exclusions.json"
ADDITIONS = SCRIPTS / "cross_reference_additions.json"


def load_notes(database, notes):
    database.execute("DROP TABLE IF EXISTS chapter_cross_reference_notes")
    database.execute("""
        CREATE TABLE chapter_cross_reference_notes (
            id INTEGER PRIMARY KEY,
            book_name TEXT NOT NULL,
            chapter_number INTEGER NOT NULL,
            source_verse INTEGER NOT NULL,
            target_book_name TEXT NOT NULL,
            target_chapter_number INTEGER NOT NULL,
            target_verse INTEGER NOT NULL,
            relationship_description TEXT NOT NULL
        )
    """)
    database.executemany("""
        INSERT INTO chapter_cross_reference_notes (
            book_name, chapter_number, source_verse,
            target_book_name, target_chapter_number, target_verse, relationship_description
        ) VALUES (?, ?, ?, ?, ?, ?, ?)
    """, [
        (note["bookName"], note["chapterNumber"], note["sourceVerse"],
         note["targetBookName"], note["targetChapterNumber"], note["targetVerse"],
         note["relationshipDescription"])
        for note in notes
    ])


def remove_exclusions(database, exclusions):
    removed = 0
    for exclusion in exclusions:
        key = (exclusion["bookName"], exclusion["chapterNumber"], exclusion["sourceVerse"], exclusion["relatedReference"])
        removed += database.execute("""
            DELETE FROM chapter_related_verses
            WHERE book_name = ? AND chapter_number = ? AND source_verse = ? AND related_reference = ?
        """, key).rowcount
        database.execute("""
            DELETE FROM chapter_scripture_connections
            WHERE book_name = ? AND chapter_number = ? AND source_verse = ? AND related_reference = ?
        """, key)
    return removed


def add_additions(database, additions):
    added = 0
    for addition in additions:
        key = (addition["bookName"], addition["chapterNumber"], addition["sourceVerse"], addition["relatedReference"])
        if database.execute("""
            SELECT 1 FROM chapter_related_verses
            WHERE book_name = ? AND chapter_number = ? AND source_verse = ? AND related_reference = ?
        """, key).fetchone():
            continue
        if addition.get("replaces"):
            replaced = database.execute("""
                UPDATE chapter_related_verses SET related_reference = ?, votes = ?
                WHERE book_name = ? AND chapter_number = ? AND source_verse = ? AND related_reference = ?
            """, (key[3], addition["votes"], key[0], key[1], key[2], addition["replaces"])).rowcount
            if replaced:
                added += 1
                continue
        # Renumber the chapter from 0 so there is room at the position, then insert there.
        rows = database.execute("""
            SELECT id FROM chapter_related_verses WHERE book_name = ? AND chapter_number = ? ORDER BY sequence
        """, key[:2]).fetchall()
        position = min(addition.get("position", len(rows)), len(rows))
        for index, (row_id,) in enumerate(rows):
            database.execute("UPDATE chapter_related_verses SET sequence = ? WHERE id = ?",
                             (index if index < position else index + 1, row_id))
        database.execute("""
            INSERT INTO chapter_related_verses (book_name, chapter_number, sequence, source_verse, related_reference, votes)
            VALUES (?, ?, ?, ?, ?, ?)
        """, (key[0], key[1], position, key[2], key[3], addition["votes"]))
        added += 1
    return added


def main():
    dry_run = "--dry-run" in sys.argv
    notes = json.loads(NOTES.read_text(encoding="utf-8"))
    exclusions = json.loads(EXCLUSIONS.read_text(encoding="utf-8"))
    additions = json.loads(ADDITIONS.read_text(encoding="utf-8"))
    blank = [note for note in notes if not note["relationshipDescription"].strip()]
    if blank:
        sys.exit(f"{len(blank)} notes in {NOTES.name} have no description.")

    # One explicit transaction, so a dry run also undoes the table it replaced.
    database = sqlite3.connect(DATABASE, isolation_level=None)
    database.execute("BEGIN")
    load_notes(database, notes)
    removed = remove_exclusions(database, exclusions)
    added = add_additions(database, additions)
    print(f"{'Would load' if dry_run else 'Loaded'} {len(notes)} cross-reference notes; "
          f"{'would remove' if dry_run else 'removed'} {removed} excluded cross references "
          f"({len(exclusions)} listed); {'would add' if dry_run else 'added'} {added} cross references "
          f"({len(additions)} listed)")
    database.execute("ROLLBACK" if dry_run else "COMMIT")


if __name__ == "__main__":
    main()
