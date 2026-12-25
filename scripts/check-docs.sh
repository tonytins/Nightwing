#!/usr/bin/env bash
# Checks what the documentation shows, on macOS and Linux: runs each snippet, builds every step of
# the tutorials, checks that the finished town is the one in Example, and runs it twice.
#
# Usage: scripts/check-docs.sh
#
# SCRATCH_PATH picks where the steps are built, in place of .build/tutorial.
set -euo pipefail
cd "$(dirname "$0")/.."

root=$PWD
tutorials=Sources/Nightwing/Nightwing.docc/Tutorials
scratch=${SCRATCH_PATH:-.build/tutorial}
mkdir -p "$scratch"
scratch=$(cd "$scratch" && pwd)

# What went wrong in a build, without the compiler's command lines.
show_errors() {
    grep -E '(error|warning): ' "$1" | grep -v 'Command line:' >&2 || cat "$1" >&2
}

fail() {
    echo "error: $*" >&2
    exit 1
}

for snippet in Snippets/*.swift; do
    name=$(basename "$snippet" .swift)
    swift run --scratch-path "$scratch/snippets" "$name" >"$scratch/$name.log" 2>&1 ||
        { cat "$scratch/$name.log" >&2; fail "the $name snippet doesn't run"; }
done
echo "Every snippet runs."

# What a reader has so far, and a program for each step that has one. Made again each time.
town=$scratch/town
steps=$scratch/steps
rm -rf "$town" "$steps/Sources"
mkdir -p "$town/Sources/Town" "$town/Mods" "$steps/Sources"

names=()
used=" "
order=$(sed -n 's/.*@TutorialReference(tutorial: "doc:\(.*\)").*/\1/p' "$tutorials/Nightwing.tutorial")
for tutorial in $order; do
    while IFS='|' read -r name file is_partial; do
        [[ -f $tutorials/Code/$file ]] || fail "$tutorial shows $file, which isn't in Code"
        used+="$file "
        case $name in
        Terminal) continue ;;
        Package.swift) cp "$tutorials/Code/$file" "$town/$name" ;;
        *.lua) cp "$tutorials/Code/$file" "$town/Mods/$name" ;;
        *) cp "$tutorials/Code/$file" "$town/Sources/Town/$name" ;;
        esac
        [[ -z $is_partial ]] || continue
        [[ $name == *.swift && -f $town/Sources/Town/main.swift ]] || continue
        step=${file%.*}
        names+=("$step")
        cp -R "$town/Sources/Town" "$steps/Sources/$step"
    done < <(awk '
        /@Step \{/ { partial = "" }
        /This won.t build until the next step/ { partial = "partial" }
        /@Code\(/ { split($0, part, "\""); print part[2] "|" part[4] "|" partial }
    ' "$tutorials/$tutorial.tutorial")
done
[[ ${#names[@]} -gt 0 ]] || fail "no step makes a program"
for file in "$tutorials"/Code/*; do
    [[ $used == *" ${file##*/} "* ]] || fail "no step shows ${file##*/}"
done

cat >"$steps/Package.swift" <<SWIFT
// swift-tools-version: 6.3
import PackageDescription

let steps = [
$(printf '    "%s",\n' "${names[@]}")
]
let package = Package(
    name: "TutorialSteps",
    platforms: [.macOS(.v15)],
    dependencies: [.package(name: "Nightwing", path: "$root")],
    targets: steps.map {
        .executableTarget(name: \$0, dependencies: [.product(name: "Nightwing", package: "Nightwing")])
    }
)
SWIFT
swift build --package-path "$steps" >"$scratch/steps.log" 2>&1 || { show_errors "$scratch/steps.log"; fail "a step doesn't build"; }
echo "All ${#names[@]} steps of the tutorials build."

# The example asks for this checkout, where a reader's town asks for the one on GitHub.
diff -r "$town/Sources" Example/Sources || fail "Example isn't the town the tutorials finish with"
diff -r "$town/Mods" Example/Mods || fail "Example's mods aren't the ones the tutorials finish with"
github='.package(url: "https://github.com/tonytins/Nightwing", branch: "main")'
grep -qF "$github" "$town/Package.swift" || fail "the tutorials' Package.swift doesn't ask for Nightwing as expected"
while IFS= read -r line; do
    echo "${line/"$github"/.package(name: \"Nightwing\", path: \"..\")}"
done <"$town/Package.swift" | diff - Example/Package.swift || fail "Example's Package.swift isn't the tutorials'"

swift build --package-path Example --scratch-path "$scratch/example" >"$scratch/example.log" 2>&1 ||
    { show_errors "$scratch/example.log"; fail "Example doesn't build"; }
program=$(swift build --package-path Example --scratch-path "$scratch/example" --show-bin-path)/Town
for grants in 0 1; do
    (cd "$town" && "$program") >"$scratch/town.log" || fail "the town doesn't run"
    for line in "The relief fund is open. Grants so far: $grants" "gossip.lua:3: too many steps" 'Month 12: $3400'; do
        grep -qF "$line" "$scratch/town.log" || { cat "$scratch/town.log" >&2; fail "the town didn't say '$line'"; }
    done
done
echo "The finished town runs, and remembers."
