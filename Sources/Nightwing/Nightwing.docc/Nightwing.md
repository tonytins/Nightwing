# ``Nightwing``

Run Lua scripts beside your program, and keep it running when they go wrong.

@Metadata {
    @PageImage(purpose: card, source: "beside", alt: "A program calls a script's function, and the script calls the program's.")
}

## Overview

Nightwing lets people extend a program without building it, such as with mods for a game. You give a
script some Swift functions, call the script's own when something happens, and save what it remembers.

![A program calls a script's on_disaster function, and the script calls the program's town.set_funds.](beside)

- **New to Nightwing?** <doc:Getting-Started> goes from adding the package to a script that answers.
- **Rather learn by making something?** <doc:/tutorials/Nightwing> gives a small town its mods, a step at a time.
- **Writing a script, not a program?** <doc:What-Scripts-Can-Use> lists what's there, and what's different from Lua
  elsewhere.

### What it does for you

- **A script's mistake is an error, not a crash.** Scripts that loop forever, take too much memory, or call themselves
  without end are stopped, and you get a ``LuaError``.
- **Scripts only reach what you give them.** They have no files, no system, and no way to load compiled code.
- **Arguments are checked.** A Swift closure's types say what a script may give it.
- **There's nothing to install.** Lua 5.5 comes with the package, as source.

Nightwing runs scripts in one place, and doesn't promise that a script does exactly the same on two computers. If yours
have to agree, such as in an online game, run the script on one and send out what it asked for.

### One Lua for each script

A ``Lua`` shares nothing with any other, so give each mod its own. It isn't `Sendable`: it stays on the actor that made
it, and so do the functions you give it.

## Topics

### Start Here

- <doc:Getting-Started>
- <doc:/tutorials/Nightwing>

### Guides

- <doc:Giving-Scripts-Functions>
- <doc:Keeping-a-Scripts-Memory>
- <doc:When-a-Script-Fails>
- <doc:What-Scripts-Can-Use>

### Running Scripts

- ``Lua``
- ``LuaError``

### Values

- ``LuaValue``
- ``LuaConvertible``
