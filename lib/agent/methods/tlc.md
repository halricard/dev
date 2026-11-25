### Spec-driven method: TLC

- The `tlc-spec-driven` skill leads feature work through its phases: Specify, Design, Tasks, Execute and Verify. Context comes before Specify and Deliver after Verify. Follow its steps and gates, and use this skill for every command those phases need to run, test or inspect.
- In Specify, give each requirement the test that will cover it, in a suite that `dev test` runs (see the notes below).
- In Execute, work one task at a time: write the test first, run `dev gate task`, check `dev logs`, and commit only when it passes. Take a `dev snapshot` before destructive steps.
- Stop for the user's approval after the spec, after the design and before opening the pull request.
- Use the `gh` CLI for the repository: in Context, `gh issue view <n> --comments` reads the issue; in Deliver, `gh pr create` opens the pull request with a table of requirements and the tests that cover them, the screenshots from Verify and `Closes #<issue>`, and `gh pr view --comments` reads the review. Treat each review comment as a new task. If `gh` is missing or not logged in, ask the user to run `gh auth login`.

#### Gates

`dev gate` runs lint and tests with short output: one line per step and only the tail of a failure. The full report stays in `~/.dev/gate/<project>/`; read it only when the tail is not enough. When the feature lives in a plugin or theme, pass its directory as the target every time.

| Level | When | Command | What runs |
|---|---|---|---|
| task | every task, before its commit | `dev gate task [target] --filter=<the task's tests>` | lint of the uncommitted files, unit tests |
| phase | the last task of each phase | `dev gate phase [target]` | lint of the branch, the whole unit suite |
| feature | once, after the last task and before the Verifier | `dev gate feature [target]` | lint, the whole unit suite, the whole e2e suite |

- These levels replace the skill's Quick, Full and Build. Write `**Gate**: task` on every task and `**Gate**: phase` on the last task of each phase, put the three commands in the Gate Check Commands table, and write the `**Build**:` line as `dev gate phase [target]`. No task gets the feature gate.
- A task that adds end-to-end tests (`browser`, `e2e` or `behat`) writes them, but its gate runs only lint and unit tests. The e2e suite runs once, in the feature gate: never run it with `dev test` during Execute.
- The main session runs the feature gate after the last task, then `check_proofs.py`, then dispatches the Verifier. A red feature gate is fixed before the Verifier starts.

#### Models per phase

Spend Opus where the work is ambiguous or hard to reverse and Sonnet where it is mechanical. Each sub-agent below is defined in `.claude/agents/` with its model and effort, so the choice does not depend on memory.

- The main session orchestrates, talks to the user and holds the approval stops. It runs on Opus at high effort: `.claude/settings.json` sets `model` and `effortLevel` for this project. If this session is on another model, say so before Specify and suggest `/model opus` and `/effort high`.
- The main session does Discuss, Specify, Design, the review of tasks.md, the feature gate and the fixes the Verifier and the screens sub-agent ask for.

| Role | `subagent_type` | Model, effort |
|---|---|---|
| Context: find the code, conventions, tests and docs a feature touches | `dev-scout` | Sonnet, medium |
| First draft of tasks.md, after the spec and design are approved | `dev-planner` | Sonnet, high |
| Execute a batch that follows a settled pattern: migrations, entities, settings, wiring, fixtures, straightforward CRUD, a screen copied from an existing one | `dev-worker` | Sonnet, medium |
| Execute a batch with new logic local to the feature: business rules, validation, non-trivial queries | `dev-worker-plus` | Sonnet, high |
| Execute a risky batch: permissions, payments, concurrency, destructive data migrations, a new integration, core domain logic with tricky edge cases | `dev-worker-deep` | Opus, high |
| Verifier, never the cheaper tier | `dev-verifier` | Opus, high |
| Screens sub-agent | `dev-screens` | Opus, medium |
| Deliver: changelog, pull request description, lessons | `dev-scribe` | Sonnet, medium |

- Dispatch with the Agent tool and the `subagent_type` from the table. The definition carries the model and the effort: do not pass `model` or `effort` yourself.
- Choose the worker of each batch when you review tasks.md, from the phases in it, and record it with the reason: `**Tier**: dev-worker-deep — touches permissions`. A feature can mix tiers. When unsure, go one tier up. Write the agent name on the `**Dispatched:**` line.
- Escalate, never downgrade. When a worker reports a gate that still fails after two attempts, send the batch again, from the failed task, to the next tier: `dev-worker`, then `dev-worker-plus`, then `dev-worker-deep`, then the main session.
- Small and Medium features that execute inline stay in the main session. The rule for when to offer sub-agents and the user's confirmation do not change.
