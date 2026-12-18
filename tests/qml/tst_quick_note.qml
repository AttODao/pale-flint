import QtQuick
import QtTest
import "../../shell/core/QuickNoteModel.js" as QuickNote

TestCase {
    id: tc
    name: "QuickNote"

    function test_timestamp_heading_formatting() {
        const dt = new Date(2026, 11, 19, 4, 7, 0);
        compare(QuickNote.formatTimestampHeading(dt), "## 2026-12-19 04:07");
    }

    function test_append_entry_empty_and_existing() {
        const dt = new Date(2026, 11, 19, 9, 30, 0);
        const first = QuickNote.appendEntry("", "Buy milk", dt);
        compare(first, "## 2026-12-19 09:30\nBuy milk\n");

        const second = QuickNote.appendEntry(first, "Check CI", dt);
        compare(second, "## 2026-12-19 09:30\nBuy milk\n\n## 2026-12-19 09:30\nCheck CI\n");

        const headingOnly = QuickNote.appendEntry("", "", dt);
        compare(headingOnly, "## 2026-12-19 09:30\n");
    }

    function test_text_stats() {
        const empty = QuickNote.textStats("");
        compare(empty.lines, 0);
        compare(empty.words, 0);
        compare(empty.chars, 0);

        const s = QuickNote.textStats("hello world\nsecond line");
        compare(s.lines, 2);
        compare(s.words, 4);
        compare(s.chars, 23);
    }

    function test_path_resolution() {
        compare(
            QuickNote.resolveNotePath("/custom/notes.md", "/home/alice", "/home/alice/.local/share"),
            "/custom/notes.md"
        );
        compare(
            QuickNote.resolveNotePath("", "/home/alice", "/xdg/data/"),
            "/xdg/data/pale-flint/quick-note.md"
        );
        compare(
            QuickNote.resolveNotePath("", "/home/alice/", ""),
            "/home/alice/.local/share/pale-flint/quick-note.md"
        );
        compare(
            QuickNote.resolveNotePath("", "", ""),
            "/tmp/pale-flint/quick-note.md"
        );
    }
}
