#!/usr/bin/env bash
# Prints Markdown release notes for a release at <ref> (default HEAD).
#
# A release ships every commit reachable from <ref> that no earlier release in its
# history already contains. Excluding every such release, rather than diffing against
# one "previous" tag, keeps this right across merge-ups: a release merged up from a
# lower api-N branch is in the history, so what it shipped is not listed again. A
# release on another branch that is not in the history does not count: a fix shipped
# for another Minecraft version is still new to this one.
#
# Usage: release-notes.sh [ref] [max characters]
set -euo pipefail

ref="${1:-HEAD}"
max_chars="${2:-0}"
repo_url="https://github.com/${GITHUB_REPOSITORY:-SpongePowered/Sponge}"
head=$(git rev-parse --verify "${ref}^{commit}")

# Earlier releases: every v<digit>* tag in the history, minus any tag on the commit being released.
mapfile -t on_head < <(git tag --points-at "$head" -l 'v[0-9]*')
mapfile -t earlier < <(git tag --merged "$head" -l 'v[0-9]*' | grep -vxF -f <(printf '%s\n' "${on_head[@]}" "") || true)

minecraft=() features=() fixes=() perf=() other=() internal=()
mc_skipped=0

conventional='^([a-z]+)(\(([^)]*)\))?!?: (.*)$'
bookkeeping='^chore\(release\)|^chore: (prepare|update) towards|Prepare towards next recommended'

while IFS=$'\t' read -r sha subject; do
    [[ "$subject" =~ $bookkeeping ]] && continue
    link="([${sha:0:10}](${repo_url}/commit/${sha}))"

    if [[ "$subject" =~ $conventional ]]; then
        type="${BASH_REMATCH[1]}" scope="${BASH_REMATCH[3]}" text="${BASH_REMATCH[4]}"
        line="- ${scope:+**${scope}:** }${text} ${link}"
        # Minecraft version bumps come in long snapshot/pre/rc runs; keep only the newest.
        if [[ "$scope" == minecraft && "$text" =~ ^update ]]; then
            if (( ${#minecraft[@]} == 0 )); then minecraft+=("- ${text} ${link}"); else mc_skipped=$((mc_skipped + 1)); fi
            continue
        fi
        case "$type" in
            feat) features+=("$line") ;;
            fix)  fixes+=("$line") ;;
            perf) perf+=("$line") ;;
            chore|ci|build|test|style|docs) internal+=("$line") ;;
            *)    other+=("$line") ;;
        esac
    elif [[ "$subject" =~ ^Fix(e[ds])?[[:space:]] ]]; then
        # Much of the history predates conventional commits; "Fix ..." is still a fix.
        fixes+=("- ${subject} ${link}")
    else
        other+=("- ${subject} ${link}")
    fi
done < <(git log --no-merges --format='%H%x09%s' "$head" --not "${earlier[@]}" --)

section() {
    local title="$1"; shift
    (( $# == 0 )) && return
    printf '## %s\n\n' "$title"
    printf '%s\n' "$@"
    printf '\n'
}

if (( ${#minecraft[@]} + ${#features[@]} + ${#fixes[@]} + ${#perf[@]} + ${#other[@]} + ${#internal[@]} == 0 )); then
    echo "No changes since the previous release besides the version."
    exit 0
fi

(( mc_skipped > 0 )) && minecraft+=("- _${mc_skipped} earlier Minecraft version updates in this range not listed_")
all_sections() {
    section "Minecraft" "${minecraft[@]}"
    section "Features" "${features[@]}"
    section "Bug fixes" "${fixes[@]}"
    section "Performance" "${perf[@]}"
    section "Other changes" "${other[@]}"
    section "Internal" "${internal[@]}"
}

if (( max_chars > 0 )); then
    # Keep whole lines within the limit, leaving room for the closing line
    all_sections | awk -v max="$((max_chars - 200))" '
        { n += length($0) + 1 }
        n <= max { print; next }
        /^- / { cut++ }
        END { if (cut) printf "\n_%d more changes are not listed, to stay within the length limit for release notes._\n", cut }'
else
    all_sections
fi
