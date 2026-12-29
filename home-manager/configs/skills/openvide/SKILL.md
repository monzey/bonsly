---
name: openvide
description: Select a Git checkout before editing. From a session outside a set, use Openvide to open or reuse a set, prepare a Zed task draft in the background, or hand a task to a terminal agent. Create a worktree only for an isolation need or an explicit request.
---

# Openvide

If `OPENVIDE_SET_AGENT=1`, work directly in the current set's checkout. Otherwise, select a checkout before editing. Pure questions and read-only exploration need no new workspace. Work directly in the main checkout when it fits the task. Use a set for a dedicated task worktree, an agent handoff, or when the user requests one or the task already uses one.

## Select the checkout

Resolve the repository from the request and current context, then inspect Git's registry before any creation:

```bash
git -C "$repo" rev-parse --show-toplevel
git -C "$repo" worktree list --porcelain -z
```

Use a NUL-aware parser for the registry. It includes the main checkout and linked worktrees, including those outside Openvide's usual directory. Openvide's visible sets are not a complete worktree inventory. Inspect candidate branches, `git -C "$candidate" status --short --branch`, recent commits and relevant task artifacts to determine whether a checkout belongs to this task. A similar directory name alone is insufficient.

1. Honor an explicitly selected checkout. On continuation, keep the checkout already used for the task and preserve its in-progress changes.
2. For a new task, check the main checkout first. Use it if the branch fits the task and the edits can coexist with existing work. Check whether any local changes or concurrent edits overlap with the task. Unrelated local changes can stay in place if they do not interfere.
3. If the main checkout is unsuitable or the task requires isolation, look for an available linked worktree with the required branch or task state. Check its local changes and any ongoing work before reusing it. Ask if multiple candidates remain plausible and choosing between them affects the result.
4. Create a worktree through Openvide when the user explicitly requests a new one, or when a concrete need for isolation rules out all existing checkouts. Examples include parallel edits that would conflict or needing a different branch while the main checkout must stay on its current branch. Identify the reason before creating it. Choose a descriptive branch and a simple unique worktree directory name (no slashes), then check branch ownership and whether the destination already exists.

Do not reset, stash, remove, prune, unlock or force-checkout worktrees to make room. The absence of an open set does not require a new worktree.

## Discover the local interface

Read the project's AGENTS.md. Use the Home Manager-provided `openvide` command; it calls the installed script with its adjacent resources (`share/openvide/scripts/agent-menu.sh`, `share/openvide/bin/openvide-codex`, `share/openvide/bin/openvide-claude`). Use the checked-out scripts under `openvide/` for inspection or development. If the installed helper is missing or too old for the requested action, report the version mismatch. Read `openvide/AGENTS.md` when changing Openvide. Inspect the actual helpers before using them and verify access to the local desktop session.

The current Bonsly helpers support these calls (`agents` is the absolute path to the installed `agent-menu.sh`). On older installations, replace `openvide` with `bash "$helper"` using the absolute path to the installed `openvide.sh`.

```bash
openvide --list-projects
openvide --list-sets
bash "$agents" --list
openvide --open-project "$project_relative_to_home" "$agent"
openvide --switch-set "$set_id"
openvide --send-task "$project_relative_to_home" "$task_file"
openvide --draft-task "$project_relative_to_home" "$task_file"
```

Listings return JSON entries with `kind`, `value` and `label`. Use returned values, not display labels. Project arguments are relative to `$HOME`; validate the resolved directory and repository before opening. Agent values must come from `agent-menu.sh --list`; validate availability with `--check "$absolute_project_path" "$agent"` before creating a set. Use the user's selected agent or established preference; ask if neither supplies a choice.

## Open or reuse the set

When using a set, resolve the project from the request, selected checkout and listings. On continuation, check the task's set if it uses one. If the selected checkout has no open set, call `--open-project` with its path and the selected agent. It launches the agent in a named workspace without switching focus, or reuses its live agent. Use `--switch-set` when the user explicitly wants to focus the set. Inspect the registry under `${XDG_CACHE_HOME:-$HOME/.cache}/openvide` and Hyprland clients when needed to disambiguate sets with the same basename. Do not reuse a set merely because its name matches a different repository.

Let Openvide handle monitor placement, workspace naming and agent launch. The editor, Git and terminal are opened on demand through their shortcuts. Do not recreate its layout with independent window commands. Quote paths and arguments; never treat the user's task text as shell code.

For a new worktree, inspect the actual `--create-worktree` implementation first. The current signature is `--create-worktree "$repo_relative_to_home" "$branch" "$worktree_name" "$agent" ["$base"]`. Prefer the main checkout as its repository argument so placement remains predictable. It creates a sibling `<repo>.worktrees/<worktree_name>` directory (or reuses the parent container when called from an immediate child of a `.worktrees` directory).

The helper first fetches the shared remote: `upstream` when the checkout is a fork, otherwise `origin`. An existing local branch is checked out as is; an existing branch on the shared remote gets a local tracking branch. Otherwise the new branch starts, without tracking, at `<remote>/<base>` when a base is given (for example the story's integration branch), or at the shared remote's default branch (`<remote>/HEAD`, then `main` or `master`). A base that does not exist fails without creating anything. A failed fetch is reported and the last fetched refs are used. Pass the base the task requires instead of relying on the default. After creation, verify the new entry with `git worktree list` and its branch before editing files. On failure, inspect the registry and destination before retrying; do not blindly create a second worktree.

## Hand off the task and verify

For a Zed draft, run these from outside a set, on the host running Hyprland:

```bash
openvide --open-project "$project_relative_to_home" zeditor
openvide --draft-task "$project_relative_to_home" "$task_file"
```

Run the second command after the first succeeds. Use `-` in place of the file
to read the draft from stdin. Both calls can run from a desktop service when
exactly one Hyprland instance is available. Leave the workspace selection to
the user. `draft-requested` confirms forwarding to Zed without acknowledgement.
The user submits the draft in Zed. If a terminal agent already occupies the
set, report the blocker and leave that session open.

When the user asks to give a task to the agent in a set, open or reuse the target in the background and prepare a concise prompt with the objective, relevant context, explicit requirements and validation steps. By default, return the prompt in a copyable code block and identify the target set and agent so the user can switch to it and paste the prompt after any startup confirmations. The originating assistant stops after preparing or transferring the task, even if opening the set or sending the prompt failed. On a confirmed failure, report what blocked the handoff and include the draft. If delivery is uncertain, report that it may already be queued and avoid a duplicate submission.

If the user explicitly asks for automatic delivery, write the prompt to a temporary UTF-8 file and call `--send-task` with the selected checkout relative to HOME and the file path (or `-` to read stdin), then remove the temporary file. Task text is data, never shell code.

Codex and Claude have native handoff bridges. Updated Openvide launches give each Codex terminal a private native app-server socket bound to its checkout and process identities. `--send-task` validates the terminal process ancestry and native server, requires exactly one loaded root thread (excluding subagents), verifies its working directory, then uses `codex queue --remote` with that exact thread UUID. It does not interrupt a running turn or start a second agent. A successful receipt means queued, not completed. Do not retry an uncertain or timed-out send automatically: it may have queued the message already.

If Openvide reports that it cannot access Hyprland, check whether your execution tool can run the command in the local desktop session with the required approval. The Codex bridge waits briefly for the root session to load. If it reports no session and confirms no message was sent, check the set's terminal for a startup prompt such as folder trust. Send the task after the user completes that prompt.

Claude sets use a private MCP channel bound to the launched terminal and checkout. The user must accept Claude's experimental-channel confirmation (`server:openvide`) in that terminal; organization channel policy still applies. `--send-task` checks live Claude/channel process identities, terminal ancestry and checkout before sending, without changing tool permissions or starting another model session. Claude's `received` receipt means the model called `acknowledge_task`, not that the task completed. `forwarded` with `acknowledged: false` after 30 seconds means only written to MCP: Claude may be busy, the channel unapproved or policy-blocked. A late acknowledgement can expire without cancelling the task. Report the distinction and never retry automatically. Keep responses in the Claude terminal.

The private server identifies the loaded session in that terminal. After `/new` or `/resume`, sending is allowed only when exactly one root session is loaded and its directory still matches; ambiguity or a changed directory must stop delivery. Old unbound terminals and unsupported agents must not receive guessed-session or simulated-keyboard fallbacks. If the binding is unavailable, report the failure and provide the task text for manual delivery; do not close an existing agent without authorization.

Verify the expected set and its actual windows through the listings and `hyprctl clients -j`. Report separately whether the set opened, which agent is present, and whether the task was delivered. An existing set may contain a different agent. If local execution, the desktop session or required permissions are unavailable, explain the specific missing capability and provide the exact next command without claiming execution.
