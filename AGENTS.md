# MapNote — Agent Instructions

MapNote is an **offline-first** Flutter saved-places app (optional Google Drive
backup, opt-in Gemini "Smart Insights"). The full, pass/fail evaluation
standards for every area of the codebase live in
[AGENT_SKILLS.md](AGENT_SKILLS.md) — **read it before editing and before
finishing any task**.

## Non-negotiables (summary)

1. Always run `flutter analyze` and `flutter test` after making code modifications.
2. Do not break existing Hive CE data structures or change database schemas without backward compatibility.
3. Ensure all user-facing strings are localized using `app_en.arb` and `app_ar.arb`.
4. State management must follow the Riverpod standards already defined in `app_providers.dart`.
5. Any new location/sensor stream must properly handle mounted checks and unsubscribe on dispose.

> When in doubt, [AGENT_SKILLS.md](AGENT_SKILLS.md) wins. Report per-area
> pass/fail with evidence per the "Reporting" section there.

## DESIGN.md — Design System Enforcement (MANDATORY)

Before making **any** interface change under `lib/` — including colours, spacings, typography, card elevation, bottom-sheet animation, or map/telemetry HUD components — you **MUST**:

1. Read `DESIGN.md` in the project root.
2. Reference **only** the following centralized tokens; never hardcode hex colours (`Color(0x...)`, `Colors.white`/`Colors.black`), raw `fontSize`, or `EdgeInsets.only(left/right)`:
   - **Colours**: `AppColors` (light/dark palette, motion accents, semantic tokens)
   - **Radii**: `AppRadii` (card/sheet/input/row/pill radii)
   - **Typography**: `Theme.of(context).textTheme` with `fontFamily: 'Manrope'`
   - **Motion**: `AppMotion` (quick/standard/slow durations, `reduceMotion/30`)
   - **Direction**: `EdgeInsetsDirectional` / `paddingDirectional`, `AlignmentDirectional` (`start`/`end`) — never `EdgeInsets.only(left/right)`
   - **Strings**: `l10n.<key>` from `app_en.arb` + `app_ar.arb` — no raw `Text(...)` literals
3. Verify your change against **Section 7 (Prohibited Patterns)** and **Section 8 (Quick Reference Cheat-Sheet)** of `DESIGN.md`. Any violation is a review failure.

When in doubt, [DESIGN.md](DESIGN.md) wins. Report per-area pass/fail per the "Reporting" section of AGENT_SKILLS.md.

## Repository Hygiene (NO Root Clutter)

To keep the project root clean and avoid build-analyzer noise, the following rules are **mandatory** for all contributors:

- **Prohibited file patterns in project root (`D:\MapNote-AutoMotion\`)**:
  - No report files: `*_REPORT.md`, `*_SUMMARY.md`, `*_COMPLETE*.md`, `FINAL_*.md`, `AGENT_*.md`
  - No text log files: `*.txt`
  - All such files must either be posted in chat response only, or placed inside `docs/archive/` when explicitly requested.
- **Temporary test output files**:
  - Never write test output, persistence results, or verification logs in the project root.
  - These must be written to the system temporary folder (`$TEMP` on Windows, `/tmp` on macOS/Linux), never inside the project directory.
- **Pre-commit enforcement**:
  - Before committing, ensure no new files with the above prohibited names/patterns are staged.
  - The pre-commit hook (see `scripts/hooks/pre-commit`) will reject any attempt to commit such files from the root.
- **Designated folders for documentation**:
  - Agent reports and final summaries belong in `docs/archive/`.
  - The project root should only contain: `README.md`, `AGENTS.md`, `AGENT_SKILLS.md`, `DESIGN.md`, `ARCHITECTURE.md`, and `project_roadmap.md`.

When in doubt, [DESIGN.md](DESIGN.md) wins. Report per-area pass/fail per the "Reporting" section of AGENT_SKILLS.md.

