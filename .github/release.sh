#!/usr/bin/env bash
# Builds the zip of the version in the TOC, and puts it on GitHub and CurseForge.
#   release.sh check    is everything right for a release?
#   release.sh build    makes the zip
#   release.sh upload   sends it. With TRIAL=true it only asks CurseForge for the game version.
set -euo pipefail

SITE=https://wow.curseforge.com
PROJECT=1921350   # CurseForge's number for this addon
FOREVER=88568     # CurseForge's number for the WoW Forever versions
NOTES=curseforge/changelog.md

toc() { sed -n "s/\r$//; s/^## $1: *//p" SealedAndBlessed.toc; }
VERSION=$(toc Version)
INTERFACE=$(toc Interface)
GAME=$((INTERFACE / 10000)).$((INTERFACE / 100 % 100)).$((INTERFACE % 100))   # 16001 -> 1.60.1
ZIP=SealedAndBlessed-$VERSION.zip
TRIAL=${TRIAL:-false}

fail() { echo "::error::$1"; exit 1; }

check() {
	[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+(-(alpha|beta)[0-9]*)?$ ]] || fail "Not a version: '$VERSION'."
	[[ $TRIAL == true || $GITHUB_REF_NAME == "v$VERSION" ]] || fail "The tag is $GITHUB_REF_NAME, but the TOC says $VERSION."
	[[ $(sed -n '1{s/\r$//; s/^## //p}' "$NOTES") == "$VERSION" ]] || fail "The patch notes aren't for $VERSION."
	echo "$ZIP for WoW Forever $GAME"
}

build() {
	git archive --format=zip --prefix=SealedAndBlessed/ -o "$ZIP" HEAD -- . ':!tests' ':!curseforge' ':!.github' ':(exclude,glob).*'
	git ls-tree --name-only HEAD | grep '\.lua$' | while read -r file; do
		grep -qi "^$file" SealedAndBlessed.toc || fail "$file isn't in the TOC."
	done
	unzip -l "$ZIP"
}

upload() {
	[[ -n ${CF_API_TOKEN:-} ]] || fail "The secret CF_API_TOKEN is missing."
	local versions id type=release metadata
	versions=$(curl -sS --fail-with-body --retry 3 -H "X-Api-Token: $CF_API_TOKEN" "$SITE/api/game/versions") || fail "CurseForge refused: ${versions:0:300}"
	id=$(jq -r --arg name "$GAME" --argjson type $FOREVER 'map(select(.name == $name and .gameVersionTypeID == $type)) | .[0].id // empty' <<< "$versions")
	[[ -n $id ]] || fail "CurseForge doesn't have WoW Forever $GAME."
	[[ $VERSION == *alpha* ]] && type=alpha
	[[ $VERSION == *beta* ]] && type=beta
	metadata=$(jq -n --arg name "$ZIP" --rawfile notes "$NOTES" --argjson game "$id" --arg type "$type" \
		'{displayName: $name, changelog: $notes, changelogType: "markdown", gameVersions: [$game], releaseType: $type}')
	echo "$metadata"
	if [[ $TRIAL == true ]]; then
		echo "Trial: nothing was uploaded."
		return
	fi

	# GitHub first, as it can be repeated. A second upload to CurseForge would be a second file.
	if ! gh release view "$GITHUB_REF_NAME" > /dev/null 2>&1; then
		local options=()
		[[ $type == release ]] || options=(--prerelease)
		sed 1,2d "$NOTES" | gh release create "$GITHUB_REF_NAME" "$ZIP" --verify-tag --title "Sealed & Blessed $VERSION" --notes-file - "${options[@]}"
	fi
	curl -sS --fail-with-body -H "X-Api-Token: $CF_API_TOKEN" -F "metadata=<-" -F "file=@$ZIP" "$SITE/api/projects/$PROJECT/upload-file" <<< "$metadata" \
		|| fail "CurseForge didn't take the file."
}

"$1"
