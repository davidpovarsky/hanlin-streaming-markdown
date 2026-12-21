# hanlin-streaming-markdown · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`it01/selection-replay-1215`)

- **מאגר:** `davidpovarsky/hanlin-streaming-markdown` · **ענף:** `it01/selection-replay-1215` · **בסיס מסונכרן:** `5522271f3bed` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `503` · **תיקיות קוד:** `25`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (it01/selection-replay-1215)

```text
  .agents/  (2)
  .claude/  (3)
  .github/  (8)
  .gitignore
  .swiftlint.yml
  .xcode-version
  AGENTS.md
  CLAUDE.md
  CODE_OF_CONDUCT.md
  CONTRIBUTING.md
  EVIDENCE_ARCHIVE.md
  Examples/  (48)
  LICENSE
  ML231-LICENSE.txt
  Makefile
  Package.resolved
  Package.swift
  README.md
  SECURITY.md
  Sources/  (170)
  Tests/  (254)
  scripts/  (3)
```

### התפלגות נתיבים (it01/selection-replay-1215)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 255 | `.agents/skills/snapshot-tests/SKILL.md` · `Tests/MarkdownTextTests/AttributeTypeSafetyTests.swift` |
| משאבים ונכסים | 71 | `.claude/settings.json` · `.claude/skills` |
| מימוש | 70 | `.claude/hooks/swiftlint-edited.sh` · `Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/Demonstrations.swift` |
| מסכים וממשק | 59 | `Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/DemonstrationView.swift` · `Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/DemonstrationViewModel.swift` |
| מודלים וחוזים | 19 | `Sources/MarkdownText/Models/CodeBlockConfig.swift` · `Sources/MarkdownText/Models/ImageConfig+SourceResolution.swift` |
| תיעוד | 16 | `.agents/skills/pr-writer/SKILL.md` · `AGENTS.md` |
| בנייה וכלים | 13 | `.github/ISSUE_TEMPLATE/bug_report.yml` · `.github/ISSUE_TEMPLATE/config.yml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/hanlin-streaming-markdown/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
