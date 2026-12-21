# Markdown בהזרמה

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`main`)

- **מאגר:** `davidpovarsky/hanlin-streaming-markdown` · **ענף:** `main` · **בסיס מסונכרן:** `20a6794a8559` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `506` · **תיקיות קוד:** `25`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (main)

```text
  .agents/  (2)
  .claude/  (3)
  .github/  (8)
  .gitignore
  .swiftlint.hanlin-upstream-baseline.json
  .swiftlint.hanlin.yml
  .swiftlint.yml
  .xcode-version
  AGENTS.md
  CLAUDE.md
  CODE_ATLAS.md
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

### התפלגות נתיבים (main)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 255 | `.agents/skills/snapshot-tests/SKILL.md` · `Tests/MarkdownTextTests/AttributeTypeSafetyTests.swift` |
| משאבים ונכסים | 72 | `.claude/settings.json` · `.claude/skills` |
| מימוש | 70 | `.claude/hooks/swiftlint-edited.sh` · `Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/Demonstrations.swift` |
| מסכים וממשק | 59 | `Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/DemonstrationView.swift` · `Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/DemonstrationViewModel.swift` |
| מודלים וחוזים | 19 | `Sources/MarkdownText/Models/CodeBlockConfig.swift` · `Sources/MarkdownText/Models/ImageConfig+SourceResolution.swift` |
| תיעוד | 17 | `.agents/skills/pr-writer/SKILL.md` · `AGENTS.md` |
| בנייה וכלים | 14 | `.github/ISSUE_TEMPLATE/bug_report.yml` · `.github/ISSUE_TEMPLATE/config.yml` |
<!-- /code-atlas-live-sync-20261221 -->

[תיקיות מימוש](.github/code-atlas/MODULES.md) · [עץ מלא](.github/code-atlas/TREE.txt) · [מפתח נתיבים](.github/code-atlas/paths.tsv) · [הצהרות נבחרות](.github/code-atlas/symbols.tsv)

**בחירת גרסה** · המדריך להלן מתייחס לענף ברירת המחדל `main`. לפני עריכה השוו את ענף העבודה ואת מזהה הגרסה. המפה מתעדת את מבנה הפרויקט ואינה מעניקה הרשאות כתיבה.

**davidpovarsky/hanlin-streaming-markdown** · [עץ הגרסה](https://github.com/davidpovarsky/hanlin-streaming-markdown/tree/2b57b69f4285b2437535b8be0a3a9412582d90ab/) · 504 נתיבים

`main` · `2b57b69f4285b2437535b8be0a3a9412582d90ab`

מקור ההשוואה — [microsoft/SwiftStreamingMarkdown](https://github.com/microsoft/SwiftStreamingMarkdown/tree/95bb755a9b23a1aea8682b9ebc912cb72b176c95) · 95bb755a9b23a1aea8682b9ebc912cb72b176c95

## משימה לדוגמה · עיצוב ציטוט בזמן הזרמה

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| כניסה לתצוגה מתעדכנת | [`Sources/MarkdownText/StreamedMarkdownView.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/StreamedMarkdownView.swift) | ↩ [StreamedMarkdownView](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/StreamedMarkdownView.swift#L25) | זהה למקור |
| פענוח | [`Sources/MarkdownText/Parser`](https://github.com/davidpovarsky/hanlin-streaming-markdown/tree/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Parser) | [`Sources/MarkdownText/Parser/MarkdownParser.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Parser/MarkdownParser.swift) [MarkdownParser](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Parser/MarkdownParser.swift#L9) | נתיב משותף שהשתנה |
| ציטוטים | [`Sources/MarkdownText/Citation`](https://github.com/davidpovarsky/hanlin-streaming-markdown/tree/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Citation) | [`Sources/MarkdownText/Citation/CitationCoder.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Citation/CitationCoder.swift) [CitationCoder](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Citation/CitationCoder.swift#L13) | זהה למקור |
| בדיקות תצוגה ופענוח | [`Tests/MarkdownTextTests`](https://github.com/davidpovarsky/hanlin-streaming-markdown/tree/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests) | [`Tests/MarkdownTextTests/ImageTapTests.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests/ImageTapTests.swift) [ImageTapTests](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests/ImageTapTests.swift#L9) | זהה למקור |

בדקו גם קלט מפוצל באמצע סימון וגם מסמך שלם. הרחבת מארח ייחודית ל־Hanlin שייכת למארח.

## איפה משלבים שינוי

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| מודלי המסמך | [`Sources/MarkdownText/Models`](https://github.com/davidpovarsky/hanlin-streaming-markdown/tree/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Models) | [`Sources/MarkdownText/Models/ImageData.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Models/ImageData.swift) [ImageData](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Models/ImageData.swift#L14) | זהה למקור |
| בלוקים | [`Sources/MarkdownText/Block`](https://github.com/davidpovarsky/hanlin-streaming-markdown/tree/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Block) | [`Sources/MarkdownText/Block/Table+.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Block/Table%2B.swift) [Markdown](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Block/Table%2B.swift#L10) | זהה למקור |
| מקטעים בתוך שורה | [`Sources/MarkdownText/Inline`](https://github.com/davidpovarsky/hanlin-streaming-markdown/tree/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Inline) | [`Sources/MarkdownText/Inline/Markup+.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Inline/Markup%2B.swift) [Markup](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Inline/Markup%2B.swift#L9) | זהה למקור |
| סגנונות | [`Sources/MarkdownText/Style`](https://github.com/davidpovarsky/hanlin-streaming-markdown/tree/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Style) | [`Sources/MarkdownText/Style/TextFonts.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Style/TextFonts.swift) [TextFonts](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Style/TextFonts.swift#L11) | זהה למקור |
| תצוגה רגילה | [`Sources/MarkdownText/MarkdownView.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/MarkdownView.swift) | ↩ [MarkdownView](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/MarkdownView.swift#L13) | נתיב משותף שהשתנה |

הטבלה מתארת סדר בדיקה מומלץ. הדוגמאות בתיקיות הן נקודות עיון. התאימו את השינוי למחלקה או לממשק הקיימים לאחר בדיקת הקריאות והבעלות.

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים. קראו את הוראות המאגר והוראות התיקיות החלות על הקובץ. [`AGENTS.md`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/AGENTS.md)
2. השוו את שורות היעד למקור ולהיסטוריה. שמרו את קוד המקור ואת החוזים הקיימים. הרחבה מקומית שייכת לשכבת הפורק. נתיב חדש או שונה אינו הוכחת בעלות.
3. ודאו שהקובץ נכלל ביעד, בחבילה או ברישום הנכון. [`Package.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Package.swift)
4. התחילו בבדיקה הקרובה לפעולה, שחזרו את המקרה המקורי והוסיפו מקרה גבול. [`Tests/MarkdownTextTests`](https://github.com/davidpovarsky/hanlin-streaming-markdown/tree/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests) · [`Tests/MarkdownTextTests/ImageTapTests.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests/ImageTapTests.swift) · [`Tests/MarkdownTextTests/TaskListTests.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests/TaskListTests.swift) · [`Tests/MarkdownTextTests/TableViewTests.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests/TableViewTests.swift) · [`Tests/MarkdownTextTests/ImageConfigTests.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests/ImageConfigTests.swift)
5. ודאו שההפרש כולל רק את השינוי שלכם. תעדו גרסה, קבצים ובדיקות בפועל.

```sh
git status --short --branch
git rev-parse HEAD
git log -5 --oneline -- "Sources/MarkdownText/StreamedMarkdownView.swift"
git diff --check
```

## עץ ברמה העליונה

```text
  .agents/  (2)
  .claude/  (3)
  .github/  (7)
  AGENTS.md
  Examples/  (48)
  Package.swift
  Sources/  (170)
  Tests/  (254)
  docs/  (1)
  scripts/  (3)
```

## אינדקס לפי שמות ונתיבים

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בנייה וכלים | 14 | [`Package.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Package.swift) · [`.swiftlint.yml`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/.swiftlint.yml) |
| מסכים ותצוגה | 33 | [`Sources/MarkdownText/MarkdownView.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/MarkdownView.swift) · [`Sources/MarkdownText/StreamedMarkdownView.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/StreamedMarkdownView.swift) |
| מצב ובקרים | 3 | [`Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/LLMChatViewModel.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/LLMChatViewModel.swift) · [`Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/DemonstrationViewModel.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Examples/SwiftStreamingMarkdownSample/SwiftStreamingMarkdownSample/DemonstrationViewModel.swift) |
| מימוש נוסף | 60 | [`Sources/MarkdownText/Block/Table+.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Block/Table%2B.swift) · [`Sources/MarkdownText/Block/Heading+.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Block/Heading%2B.swift) |
| רכיבי ממשק | 8 | [`Sources/MarkdownText/Style/TextFonts.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Style/TextFonts.swift) · [`Sources/MarkdownText/Style/Typography.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Style/Typography.swift) |
| מודלים וחוזים | 19 | [`Sources/MarkdownText/Models/ImageData.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Models/ImageData.swift) · [`Sources/MarkdownText/Models/ListItem+.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/Models/ListItem%2B.swift) |
| אחסון ונתונים | 1 | [`Sources/MarkdownText/UI/Paragraph/ParagraphViewCache.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Sources/MarkdownText/UI/Paragraph/ParagraphViewCache.swift) |
| בדיקות | 254 | [`Tests/MarkdownTextTests/ImageTapTests.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests/ImageTapTests.swift) · [`Tests/MarkdownTextTests/TaskListTests.swift`](https://github.com/davidpovarsky/hanlin-streaming-markdown/blob/2b57b69f4285b2437535b8be0a3a9412582d90ab/Tests/MarkdownTextTests/TaskListTests.swift) |

העץ משקף את גרסת המקור שלפני הוספת המדריך. הסיווג האוטומטי הוא כלי איתור. סימוני ההצהרות נלקחו מסריקה טקסטואלית של קובצי מפתח לפי מזהה Git. היקף הבדיקות במדריך הוא המלצה בלבד.
