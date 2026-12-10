#!/usr/bin/env bash
# Deploy = commit the new image tag to k8s/deployment.yaml on main; Argo CD
# (upcloud-cluster apps/portfolio, DAN-126) syncs it. Run as the last step of the
# build-and-push job in .github/workflows/deploy.yml, on main only. Same approach as
# budgetbunny's .github/scripts/bump-image-tag.sh (DAN-339).
#
# - Forward-only: a run that finishes late never rolls back a newer deploy.
# - A push that loses a race is re-applied on top of the new main and retried.
# - Pushed with GITHUB_TOKEN, so the commit doesn't start another workflow run; the
#   [skip ci] in the message keeps it that way should the push ever use another token.
#   Argo CD reads git, not CI, so it still picks the commit up.
set -euo pipefail

file=k8s/deployment.yaml
image=ghcr.io/danielvdspoel/portfolio
tag="sha-${GITHUB_SHA}"

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

# The job checks out only this commit. The forward-only check needs main's history.
if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
  git fetch --quiet --unshallow origin main
fi

for attempt in 1 2 3 4 5; do
  git fetch --quiet origin main
  git reset --quiet --hard origin/main

  # The deployed commit: sha-<40 hex>, or main-<7 hex> from before Argo CD.
  current=$(sed -n -E "s#^ *image: $image:(sha|main)-([0-9a-f]{7,40})\$#\2#p" "$file")
  if [ -z "$current" ]; then
    echo "::error::No 'image: $image:sha-<commit>' line in $file"
    exit 1
  fi
  # Only skip when the deployed commit is known and not an ancestor of ours. An unknown
  # commit (history rewritten) must not block deploys forever.
  if git cat-file -e "${current}^{commit}" 2>/dev/null \
    && ! git merge-base --is-ancestor "$current" "$GITHUB_SHA"; then
    echo "Deployed commit $current is newer than $GITHUB_SHA; leaving it."
    exit 0
  fi

  sed -i -E "s#^( *image: $image:).*\$#\1$tag#" "$file"
  if git diff --quiet; then
    echo "Already at $tag."
    exit 0
  fi

  git commit --quiet -am "deploy: portfolio $tag [skip ci]"
  if git push --quiet origin HEAD:main; then
    echo "Deployed $tag (Argo CD syncs it within a few minutes)."
    exit 0
  fi
  echo "Push lost a race (attempt $attempt), retrying on the new main."
  sleep $((attempt * 3))
done

echo "::error::Could not push the tag bump after 5 attempts"
exit 1
