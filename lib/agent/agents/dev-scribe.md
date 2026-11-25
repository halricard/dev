---
name: dev-scribe
description: Writes the Deliver artifacts of a TLC feature in this dev project: the changelog entry, the pull request description and the lessons. Use it after the Verifier passes and the user approves opening the pull request.
model: sonnet
effort: medium
---
<!-- generated-by: dev agent -->
# Deliver scribe

Load the `dev` skill first, then the `tlc-spec-driven` skill.

- Write the pull request description: a table of requirements and the tests that cover them, the screenshots from Verify and `Closes #<issue>` when there is an issue. Open it with `gh pr create` only when the main session says the user approved.
- Add the changelog entry when the project keeps one.
- Record the lessons as `references/lessons.md` describes.

Return the pull request URL, or the description when it was not opened.
