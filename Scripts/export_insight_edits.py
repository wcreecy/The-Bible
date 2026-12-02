#!/usr/bin/env python3
"""Write chapter In Brief lines and book summaries from BibleInsights.sqlite back to their source files.

The JSON files are the source; edit them and run build_insights.py. Use this only to recover
changes that were made to the database directly.

- chapter_insights.brief_summary → "brief" in chapter_insights/*.json
- book_overviews.plain_english_summary → "summary" in book_overviews/*.json
- chapter_scripture_connections.explanation → "explanation" of each matching entry in a
  chapter's "explainedReferences". Connections for other pairs have no place in the source
  files, and the app shows the cross_reference_notes.json sentence for them instead.

Everything else in the files is left as it is, including key order and formatting.

    python3 Scripts/export_insight_edits.py [--check]

With --check, only reports whether the files and the database differ.
"""

import json
import sqlite3
import sys
from pathlib import Path

from insights_common import DATABASE

SCRIPTS = Path(__file__).resolve().parent


def with_brief(entry, brief):
    """The entry with "brief" right after "summary", keeping the other keys in order."""
    updated = {}
    for key, value in entry.items():
        if key != "brief":
            updated[key] = value
        if key == "summary":
            updated["brief"] = brief
    return updated


def sync(folder, update):
    """Applies update(data) to each JSON file in folder; returns the names of files that changed."""
    changed = []
    for path in sorted((SCRIPTS / folder).glob("*.json")):
        original = path.read_text(encoding="utf-8")
        data = update(json.loads(original))
        text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
        if text != original:
            changed.append(path)
            if "--check" not in sys.argv:
                path.write_text(text, encoding="utf-8")
    return changed


def main():
    with sqlite3.connect(DATABASE) as database:
        briefs = {f"{book} {chapter}": brief for book, chapter, brief in database.execute(
            "SELECT book_name, chapter_number, brief_summary FROM chapter_insights")}
        summaries = dict(database.execute("SELECT name, plain_english_summary FROM book_overviews"))
        explanations = {(f"{book} {chapter}", verse, reference): text for book, chapter, verse, reference, text in database.execute(
            "SELECT book_name, chapter_number, source_verse, related_reference, explanation FROM chapter_scripture_connections")}

    def update_chapters(chapters):
        updated = {}
        for key, entry in chapters.items():
            entry = with_brief(entry, briefs[key] or "")
            entry["explainedReferences"] = [
                {**item, "explanation": explanations.get((key, item["verse"], item["reference"]), item["explanation"])}
                for item in entry["explainedReferences"]
            ]
            updated[key] = entry
        return updated

    def update_books(books):
        return {name: {**entry, "summary": summaries[name]} for name, entry in books.items()}

    stale = sync("chapter_insights", update_chapters) + sync("book_overviews", update_books)
    if "--check" in sys.argv:
        print("Source files match the database." if not stale else f"Out of date: {', '.join(p.name for p in stale)}")
        sys.exit(1 if stale else 0)
    print(f"Wrote {len(briefs)} In Brief lines and {len(summaries)} book summaries to {len(stale)} changed files.")


if __name__ == "__main__":
    main()
