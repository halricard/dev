### Spec-driven method: TLC

- The `tlc-spec-driven` skill leads feature work through its phases: Specify, Design, Tasks, Execute and Verify. Context comes before Specify and Deliver after Verify. Follow its steps and gates, and use this skill for every command those phases need to run, test or inspect.
- In Specify, give each requirement the test that will cover it, in a suite that `dev test` runs (see the notes below).
- In Execute, work one task at a time: write the test first, run the suite with `dev test`, check `dev logs`, and commit only when it passes. Take a `dev snapshot` before destructive steps.
- Stop for the user's approval after the spec, after the design and before opening the pull request.
- Use the `gh` CLI for the repository: in Context, `gh issue view <n> --comments` reads the issue; in Deliver, `gh pr create` opens the pull request with a table of requirements and the tests that cover them, the screenshots from Verify and `Closes #<issue>`, and `gh pr view --comments` reads the review. Treat each review comment as a new task. If `gh` is missing or not logged in, ask the user to run `gh auth login`.

#### Models per phase

Spend Opus where the work is ambiguous or hard to reverse and Sonnet where it is mechanical. This is how the `tlc-spec-driven` model tiers map to Claude Code:

- The main session orchestrates, talks to the user and holds the approval stops: run it on Opus. Claude Code cannot switch the session's model by itself, so when this session is not on Opus, say so before Specify and suggest `/model opus`.
- Opus, in the main session: Specify (and Discuss when it triggers), Design, and the review of tasks.md before it is presented.
- Opus sub-agents: Execute batches with core-domain logic, tricky edge cases, permissions, payments, concurrency or a new integration; the Verifier, which is never the cheaper tier; the screens sub-agent.
- Sonnet sub-agents: Context (finding the code, conventions and docs a feature touches); the first draft of tasks.md once the spec and design are approved; Execute batches that follow a settled pattern (migrations, entities, settings, wiring, fixtures, straightforward CRUD, a screen copied from an existing one); and Deliver (changelog, pull request description).
- Choose the model with the `model` parameter of the Agent tool (`"opus"` or `"sonnet"`) on every dispatch, and write it on the `**Dispatched:**` line of tasks.md. Set it per batch, from the phases in that batch: a feature can mix both.
- When unsure, use Opus. A Sonnet draft is reviewed in the main session, which still runs the validator scripts before presenting it.
- Small and Medium features that execute inline stay on the session's model. The rule for when to offer sub-agents and the user's confirmation do not change.
