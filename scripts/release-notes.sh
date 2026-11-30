#!/usr/bin/env bash
# Prints Markdown release notes for a release at <ref> (default HEAD).
#
# A release ships every commit reachable from <ref> that no earlier release tag
# already contains. Excluding *all* earlier tags, rather than diffing against one
# "previous" tag, keeps this right across merge-ups: commits merged up from a lower
# api-N branch are listed only if no release on any branch has shipped them yet.
#
# Usage: release-notes.sh [ref]
set -euo pipefail

ref="${1:-HEAD}"
repo_url="https://github.com/${GITHUB_REPOSITORY:-SpongePowered/Sponge}"
head=$(git rev-parse --verify "${ref}^{commit}")

# Earlier releases: every v<digit>* tag, minus any tag on the commit being released.
mapfile -t on_head < <(git tag --points-at "$head" -l 'v[0-9]*')
mapfile -t earlier < <(git tag -l 'v[0-9]*' | grep -vxF -f <(printf '%s\n' "${on_head[@]}" "") || true)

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
section "Minecraft" "${minecraft[@]}"
section "Features" "${features[@]}"
section "Bug fixes" "${fixes[@]}"
section "Performance" "${perf[@]}"
section "Other changes" "${other[@]}"
section "Internal" "${internal[@]}"
