# Project Guidelines

## Project structure

Nightwing is a Swift library that runs Lua scripts beside a program and keeps them within limits, by Tony Bark. Lua 5.5 is vendored with it. Its first use is mods for CityLimits, and it knows nothing about cities, or about any other program. See [the design](docs/design/2026-12-24-nightwing-design.md) for why it's made this way.

Each target only knows the ones above it:

- `Sources/CLua` holds Lua's source in `lua/`, exactly as released, and a header that exports it. Never edit `lua/`: `scripts/update-lua.sh` replaces it whole.
- `Sources/CNightwing` is the C layer, and the only code that calls Lua.
  - `CNightwing.c` opens a Lua, and runs and calls with an error handler.
  - `values.c` passes values over the stack.
  - `limits.c` counts steps, memory, and processor time.
  - `libraries.c` picks what scripts may use, and stands in for the functions that could get around the limits.
  - `strings.c` compiles Lua's string library again with its searches counted.
- `Sources/Nightwing` is the Swift API. `Lua.swift` is the class, `Stack.swift` copies values, and `LuaValue.swift` has the saved format. Its documentation is in `Nightwing.docc`.
- `Tests/NightwingTests` covers it through the public API. `LimitTests.swift` has the hostile scripts.

At the root:

- `Snippets` holds the code that the guides show, as programs.
- `Example` is a package of its own, and the town that the tutorials finish with.
- `docs/design` holds the design.

### Compatibility and platforms

It runs on macOS 15 or later, and on Linux, with Swift 6.3 or later. Windows hasn't been tried, so don't say it works.

Until 1.0 the API may change, with the change called out in the commit. The way a `LuaValue` is saved may not, as programs have it in their files:

- A type keeps its name and its meaning. `is written this way` in `ValueTests.swift` holds the format still, so don't change what it expects.
- A reader refuses a type it doesn't know. A new one is a real break for programs with an older Nightwing, so weigh it as one.

What a script can use is a promise too. Taking a function away, or lowering a limit, can break a mod that works today.

## Build and test

```sh
swift build                 # the library and the snippets; no new warnings
swift test                  # the tests
scripts/check-docs.sh       # runs the snippets, builds every step of the tutorials, and runs the example
swift package generate-documentation --target Nightwing --warnings-as-errors
```

- Run the tests on macOS and on Linux when a change touches C, limits, or how deep calls go. Stack sizes differ, and each has caught what the other didn't.
- Run them with `--sanitize address` when a change touches C, with `--skip 'small stack' --skip 'is refused'`, as the sanitizer makes the stack too big for those.
- Look at the built pages when a change adds one or moves things around. A clean build can still have a page that nothing links to.
- Report checks that ran and anything important that could not be checked. Do not turn an unchecked test into a completed result.

## Swift and C

- Follow the `swift-guidelines` and `swift-docc` skills in `.agents/skills`. Where they disagree with this file, this file wins.
- Match the Swift 6 language mode and the existing naming and formatting. C names start with `nw_` or `NW`.
- **No Lua error may jump over Swift code.** Lua raises errors with `longjmp`. Anything that can raise one, which is anything that takes memory, is called through `protect` or `lua_pcall`. A Swift function called from Lua returns first, and C raises its error after.
- **Nothing of the program's runs while values are on the stack.** It could run a script, which clears it. Copy arguments out before calling a closure, and push what it returns after.
- **Every loop in C that a script can lengthen is charged for**, with `nw_charge` or `nw_spend`. Lua's hook only sees Lua's own instructions.
- **Don't raise how deep calls can go without measuring.** Swift's concurrency threads have a 512 KB stack on macOS, and a debug build uses the most.
- A way around a limit gets a script in `LimitTests.swift` that goes on for ever without the fix.
- Lua's own functions keep Lua's own messages where they can. Call the original from the stand-in rather than writing it again.

### Updating Lua

Run `scripts/update-lua.sh <version> <sha256>`, then every check above. Two things break without failing to build: the macros in `strings.c`, which the tests with bad patterns notice, and new functions, which `scripts have these functions and no others` does. Decide on each new function before adding it to that test. A move to another minor version, such as 5.6, can break mods, so it's a change of its own.

## Dependencies

Approved:

- Lua, vendored.
- [swift-docc-plugin](https://github.com/swiftlang/swift-docc-plugin), which builds the documentation and is no part of the library.

Anything else needs Tony Bark's approval and must build on macOS and Linux with Swift 6.3. A dependency addition or version bump belongs in a change of its own and must be called out in the summary or commit message.

## Golden Rules

### Design Process

- **Iterate.** A first design or name is a draft. Rebuild clumsy parts as understanding improves.
- **Ask when a decision is open**, and explain the reasoning behind what you suggest. A request that starts a discussion ("discuss", "brainstorm", a question) gets an answer, not code.
- **Do one thing.** Give each program, function, type, command, or interface one clear purpose. Split separate jobs instead of growing an old one with unrelated options.
- **Make the pieces work together.** Prefer clear boundaries, simple inputs and outputs, and composition over monolithic machinery. Keep output free of extras and don't require interaction when composition can work.
- **Start small and try it.** Build a prototype early, keep it portable and understandable, and rebuild the clumsy parts. Prefer reuse and plain formats over local efficiency or custom interfaces that trap the work.
- **Keep it simple.** When approaches meet the same need, prefer the one with fewer parts, assumptions, and special cases. Don't mistake less code or a direct first version for simplicity: choose the shape that is easiest to understand, change, and get right, such as an interface that keeps policy apart from mechanism or a table in place of a branch chain. Keep complexity when a real requirement needs it; don't add machinery for a feature the project doesn't need yet.
- **Say what you're unsure of**: assumptions, unverified behavior, and what needs testing.

### Never crash (Outranks Feature Work)

A crash loses the user's work. Stability outranks features.

- Handle errors where they happen. A bad file, a click off the content, or an action the target can't take is reported to the user, and the program goes on. Don't swallow a failure, substitute a silent default, or show success for a step that was skipped.
- File contents, arguments, settings, input events, save data, and definitions must not reach code that assumes they are valid.
- A failure stays local to its boundary. Report it plainly, leave the user's data unchanged where possible, and keep the program running. A new kind of failure needs a focused test that triggers it.
- Validate everything that crosses a boundary: files, input, indices, and sizes. Check sizes before converting or slicing.
- Bound every loop that depends on the outside world.
- Don't block the frame loop, and don't allocate per item in it.

### Reduce Cognitive Complexity

- Write code so a reader can understand its behavior without carrying excessive detail in mind.
- Make the flow of behavior easy to follow; avoid unnecessary nesting, hidden control flow, or compressed logic that forces readers to reconstruct what happens.
- Keep necessary complexity visible rather than disguising it through indirection or shorter syntax.
- Refactor when the result is easier to understand in context, not merely shorter or different, and preserve behavior.

### Voice

Trust the reader. Lead with the outcome or decision, explain only what matters, and stop. Use clear, direct language and avoid padding.

- State what happened. Don't add a reason when the fact already says it.
- Give a remedy only when it is not obvious and the reader needs it.
- Explain uncertainty and trade-offs when they affect a decision.
- Keep questions for decisions the reader must make.
- Don't make software or an agent talk about itself.
- Don't explain what the reader already knows. Assume they know the basics of the product, field, or setting, and define a term only when they're meeting it for the first time and need it.
- Don't over-explain the work to prove it's thorough. Trust that what's shown is enough, and explain only what the reader needs to follow what happens.

#### Text a user reads

Errors are read by whoever wrote the script, who may never have seen Swift.

- Start with the script's name and the line, and use the names a script does: `bad argument #1 to 'town.set_funds' (integer expected, got string)`.
- Say where in a value the trouble is, as a script would write it: `memory.list[3] is a function, which can't be copied`.
- Leave out remedies, and Swift's own words.

### Credits

Document software in its own terms. Describe what it does and why it exists without repeatedly naming larger works that inspired it.

- If another work is a meaningful inspiration, give it credit once in a dedicated `Credits` section or changelog.
- Do not repeat that credit throughout documentation or code unless it remains necessary for context.
- Credit directly derived code at the relevant place, such as beside the implementation in a comment.
- Credit a comparison or adaptation separately when it is useful for understanding an edge case or a direct relationship to the larger work.

## Keeping docs current

Describe only what works today.

- `Nightwing.docc`: each public symbol has a comment, with its parameters and errors, and a place in a Topics group. Code in a guide comes from `Snippets`, so it's compiled. A change to a tutorial's last step goes in `Example` too, which `scripts/check-docs.sh` checks.
- `What-Scripts-Can-Use.md` when a function is added, changed, or taken away, and `When-a-Script-Fails.md` when a limit or an error is.
- [README.md](README.md) when setup or build steps change, and this file when the layout or rules change.
- The design is a record. Correct what's wrong in it, and leave the rest.

State breaking changes, new dependencies, and anything you couldn't verify in the summary or commit message. If you notice a risk outside your task, report it rather than fixing it quietly.

## Personal Configuration

Keep personal preferences and machine-specific guidance in git-ignored `*.local` files or directories, such as `AGENTS.local.md`, rather than in shared project instructions. Check for relevant local guidance before environment-specific work.
