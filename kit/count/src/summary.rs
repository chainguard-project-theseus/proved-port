//! The figures a proof pull request quotes, as a check's summary
//! (`--summary`). Chainguard Checks shows the Markdown a step prints
//! between a `::sandbox-summary::` line and an `::end-sandbox-summary::`
//! line above the end of the check's log, so a pull request can copy the
//! figures from its own verus checks.
//!
//! The block comes after the rest of the counter's output, on a run that
//! reaches its end, whether its floor or its headroom passed or failed,
//! and changes no exit status. It holds the header row and the `shipped`
//! row of each table the run printed (a `[ledger]` table of one crate,
//! which has no `shipped` row, gives that crate's row), the coverage
//! floor's lines, the rlimit headroom line with `max-share`, and the
//! [`TOP`] largest shares under it. A part the run did not check (no
//! `--floor`, no `--rlimit`) is named as not checked, and a table with no
//! row (a `[ledger]` run that counted no crate) as having none. The last
//! line gives the counter's exit status, so that a check the block does
//! not quote (a badge, a ratchet against the base) cannot fail behind
//! lines that all read `ok`. A run that stops on an error before its end
//! prints no block: the error is in the log.
//!
//! What the block quotes stays on its line and in its cell. A control
//! character in it (a tab, a line break, as a crate's name or a path may
//! hold) is written as its escape (`\t`, `\n`), and in a table cell a
//! `\` and a `|` are escaped too, so that no name ends a row, a list item
//! or the block, or moves a figure out from under its header.

/// How many of the largest rlimit shares the block quotes.
pub const TOP: usize = 3;

/// One table of the counter's report: its header row and the row the
/// block quotes, each as the counter printed it (tab-separated); the row
/// is empty when the table has none.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct Table {
    pub header: String,
    pub row: String,
}

/// What the block holds. `floor` is `None` for a run with no `--floor`,
/// `headroom` `None` for one with no `--rlimit`; the headroom holds its
/// line and the largest shares' lines, as the counter printed them.
/// `failed` is whether the counter exits 1.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct Summary {
    pub tables: Vec<Table>,
    pub floor: Option<Vec<String>>,
    pub headroom: Option<(String, Vec<String>)>,
    pub failed: bool,
}

/// `s` on one line: each control character written as its escape
/// (`\t`, `\n`, `\r`, `\u{7}`), so that it cannot end a list item, a
/// code block's line or the block.
fn one_line(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        if c.is_control() {
            out.extend(c.escape_default());
        } else {
            out.push(c);
        }
    }
    out
}

/// `s` as a Markdown table cell: on one line ([`one_line`]), and with
/// each `\` and `|` escaped, so that a table parser, which splits a row
/// at each `|` that no `\` escapes, finds no column in it.
fn md_cell(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        match c {
            '\\' | '|' => {
                out.push('\\');
                out.push(c);
            }
            c if c.is_control() => out.extend(c.escape_default()),
            c => out.push(c),
        }
    }
    out
}

/// A tab-separated row as a Markdown table row of `columns` cells. The
/// first cell is the crate's name and the figures follow it. A name may
/// hold a tab (a `members` entry's `name`), so the cells beyond
/// `columns` are the name's and are joined back into it; each cell is
/// then written by [`md_cell`], so that no character of a name ends the
/// row or moves a figure out from under its header.
fn md_row(cells: &str, columns: usize) -> String {
    let cells: Vec<&str> = cells.split('\t').collect();
    let name = cells.len().saturating_sub(columns.saturating_sub(1)).max(1);
    let mut row = vec![cells[..name].join("\t")];
    row.extend(cells[name..].iter().map(|c| c.to_string()));
    let mut out = String::from("|");
    for c in &row {
        out += &format!(" {} |", md_cell(c));
    }
    out
}

impl Summary {
    /// The block, markers included, for a run on `arch` (the machine's
    /// architecture, as `uname -m` names it).
    pub fn render(&self, arch: &str) -> String {
        let mut out = format!("::sandbox-summary::\n### Verus figures, {arch}\n\n");
        for t in &self.tables {
            let columns = t.header.split('\t').count();
            out += &md_row(&t.header, columns);
            out += "\n|";
            out += &" --- |".repeat(columns);
            out += "\n";
            if t.row.is_empty() {
                out += "\n(no rows: the run counted no crate)\n\n";
            } else {
                out += &md_row(&t.row, columns);
                out += "\n\n";
            }
        }
        match &self.floor {
            Some(lines) => {
                for l in lines {
                    out += &format!("- {}\n", one_line(l));
                }
            }
            None => out += "- coverage floor: not checked in this run (no --floor)\n",
        }
        match &self.headroom {
            Some((line, shares)) => {
                out += &format!("- {}\n", one_line(line));
                if !shares.is_empty() {
                    out += "\n```\n";
                    for s in shares {
                        out += &one_line(s);
                        out += "\n";
                    }
                    out += "```\n";
                }
            }
            None => out += "- rlimit headroom: not checked in this run (no --rlimit)\n",
        }
        out += if self.failed {
            "- the counter exits 1: a check failed, and its log names the check\n"
        } else {
            "- the counter exits 0: every check it ran passed\n"
        };
        out += "::end-sandbox-summary::\n";
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn table(header: &str, row: &str) -> Table {
        Table {
            header: header.into(),
            row: row.into(),
        }
    }

    #[test]
    fn a_whole_run_gives_the_table_the_floor_and_the_largest_shares() {
        let s = Summary {
            tables: vec![table("crate\tverified\tverified%", "shipped\t9\t90.0")],
            floor: Some(vec![
                "ok coverage floor: functions verified 90.0%, at the floor".into(),
            ]),
            headroom: Some((
                "ok rlimit headroom: 4 functions, max-share 65.0%; the largest shares:".into(),
                vec![
                    "   60.0%         60 of        100  a::f".into(),
                    "   50.0%         50 of        100  a::g".into(),
                ],
            )),
            failed: false,
        };
        assert_eq!(
            s.render("x86_64"),
            "::sandbox-summary::
### Verus figures, x86_64

| crate | verified | verified% |
| --- | --- | --- |
| shipped | 9 | 90.0 |

- ok coverage floor: functions verified 90.0%, at the floor
- ok rlimit headroom: 4 functions, max-share 65.0%; the largest shares:

```
   60.0%         60 of        100  a::f
   50.0%         50 of        100  a::g
```
- the counter exits 0: every check it ran passed
::end-sandbox-summary::
"
        );
    }

    #[test]
    fn a_part_the_run_did_not_check_is_named() {
        let s = Summary {
            tables: vec![table("crate\tverified", "shipped\t1")],
            floor: None,
            headroom: None,
            failed: true,
        };
        let r = s.render("aarch64");
        assert!(r.contains("### Verus figures, aarch64\n"), "{r}");
        assert!(
            r.contains("- coverage floor: not checked in this run (no --floor)\n"),
            "{r}"
        );
        assert!(
            r.contains("- rlimit headroom: not checked in this run (no --rlimit)\n"),
            "{r}"
        );
        assert!(
            r.ends_with(
                "- the counter exits 1: a check failed, and its log names the check\n::end-sandbox-summary::\n"
            ),
            "{r}"
        );
    }

    #[test]
    fn two_tables_each_keep_their_own_header() {
        let s = Summary {
            tables: vec![
                table("crate\tverified", "shipped\t1"),
                table("crate\tverified+discharged\tdischarged", "shipped\t2\t1"),
            ],
            floor: Some(vec![]),
            headroom: Some(("ok rlimit headroom: 0 functions".into(), vec![])),
            failed: false,
        };
        let r = s.render("x86_64");
        assert!(
            r.contains(
                "| crate | verified |\n| --- | --- |\n| shipped | 1 |\n\n| crate | verified+discharged | discharged |\n| --- | --- | --- |\n| shipped | 2 | 1 |\n"
            ),
            "{r}"
        );
        // No shares: no empty code block.
        assert!(!r.contains("```"), "{r}");
    }

    /// The cells a Markdown table parser finds in the row `line`: it
    /// splits the row at each `|` that no `\` escapes.
    fn cells(line: &str) -> usize {
        let mut bars = 0;
        let mut escaped = false;
        for c in line.chars() {
            match c {
                _ if escaped => escaped = false,
                '\\' => escaped = true,
                '|' => bars += 1,
                _ => {}
            }
        }
        bars - 1
    }

    const END: &str = "::end-sandbox-summary::";

    /// The block's end marker is its last line, and its only one.
    fn ends_once(r: &str) -> bool {
        let ends = r.lines().filter(|l| *l == END).count();
        ends == 1 && r.ends_with(&format!("\n{END}\n"))
    }

    #[test]
    fn a_crate_s_name_stays_in_its_cell_and_on_its_line() {
        for (name, cell) in [
            ("a\t99", r"a\t99"),
            ("a\n\nb", r"a\n\nb"),
            ("a\r\nb", r"a\r\nb"),
            ("a|b", r"a\|b"),
            (r"a\|b", r"a\\\|b"),
            (r"a\", r"a\\"),
            ("a\u{7}b", r"a\u{7}b"),
            (
                "a\n::end-sandbox-summary::\n",
                r"a\n::end-sandbox-summary::\n",
            ),
        ] {
            let row = format!("{name}\t1\t0");
            let s = Summary {
                tables: vec![table("crate\tverified\toutside", &row)],
                ..Summary::default()
            };
            let r = s.render("x86_64");
            let want = format!("| {cell} | 1 | 0 |");
            assert!(r.lines().any(|l| l == want), "{want:?} in {r}");
            for l in r.lines().filter(|l| l.starts_with('|')) {
                assert_eq!(cells(l), 3, "{name:?}: {l:?} in {r}");
            }
            assert!(ends_once(&r), "{name:?}: {r}");
        }
    }

    #[test]
    fn a_quoted_line_stays_on_its_line() {
        let s = Summary {
            floor: Some(vec![format!("ok coverage floor: a\n{END}\nb")]),
            headroom: Some((
                format!("ok rlimit headroom: a\n{END}"),
                vec![format!("  60.0%  a\n```\n{END}")],
            )),
            ..Summary::default()
        };
        let r = s.render("x86_64");
        let floor = format!("\n- ok coverage floor: a\\n{END}\\nb\n");
        let headroom = format!("\n- ok rlimit headroom: a\\n{END}\n");
        let share = format!("\n```\n  60.0%  a\\n```\\n{END}\n```\n");
        for want in [floor, headroom, share] {
            assert!(r.contains(&want), "{want:?} in {r}");
        }
        assert!(ends_once(&r), "{r}");
    }

    #[test]
    fn a_table_with_no_row_keeps_its_header() {
        let s = Summary {
            tables: vec![
                table("crate\tverified", ""),
                table("crate\tverified+discharged", ""),
            ],
            ..Summary::default()
        };
        let r = s.render("x86_64");
        assert!(
            r.contains(
                "| crate | verified |\n| --- | --- |\n\n(no rows: the run counted no crate)\n\n| crate | verified+discharged |\n| --- | --- |\n\n(no rows: the run counted no crate)\n\n"
            ),
            "{r}"
        );
    }
}
