# Fork decisions

Deliberate differences from upstream. Read this before changing or reverting them.

## A mounted document with rich blocks is measured in place (2026-12-22)

`ParagraphUIView.sizeThatFits` answers from the mounted TextKit layout when the width is the one
already shown. `UITextView` measures by resizing its text container, which discards all laid out
text. While an answer was written, each update then drew all visible text again and moved every
table, diagram and code view out of the window and back, which also restarted their tasks.
Guard: `testStreamedTextKeepsFinishedBlocksInTheWindow`.

## A block keeps its view while it grows and when text follows it (2026-12-22)

A new attachment takes over the view of the earlier version of the same code block, table or
quote. Without this, a code block loses its state on each change, so it cannot know that the code
is still changing and is coloured again every time. A text view reused for another document does
not pass views on. Guard: `testGrowingAndFollowedBlocksKeepTheirView`.

## Citations and formulas are compared by content only when planning an edit (2026-12-22)

Each parse creates new attachments. `NativeTextEditPlan` compares them by content, so text after
the first one is not replaced on every update. Their `isEqual` stays as it is, because attributed
strings share equal values and one attachment object must not stand at two places.
Guard: `testCitationsAndFormulasStayInTheUnchangedPrefix`.
