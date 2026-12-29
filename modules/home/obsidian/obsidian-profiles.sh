# Writes the profiles from TREE into the vault, or shows where the vault differs.
#
# Obsidian writes to the same files whenever a setting changes on a device. APPLIED holds each file
# as this command last wrote it, so a file that differs from both APPLIED and TREE was changed on a
# device: it stays until the change is copied to wave-os or `apply --force` drops it.
usage() {
  echo "usage: obsidian-profiles diff | apply [--force]" >&2
  exit 2
}

vault=${OBSIDIAN_VAULT-$DEFAULT_VAULT}
applied=${XDG_STATE_HOME-$HOME/.local/state}/obsidian-profiles
command=${1-}
force=${2-}
[[ $command == diff || $command == apply ]] || usage
[[ -z $force || ($command == apply && $force == --force) ]] || usage

if [[ ! -d $vault ]]; then
  echo "obsidian-profiles: no vault at $vault" >&2
  exit 0
fi

# Obsidian orders and indents JSON its own way.
content() {
  if [[ $1 == *.json ]]; then
    jq -S . "$1" 2>/dev/null || cat "$1"
  else
    cat "$1"
  fi
}

same() {
  [[ -f $1 && -f $2 ]] && cmp -s <(content "$1") <(content "$2")
}

write() {
  mkdir -p "$(dirname "$2")"
  install -m 0644 "$1" "$2"
}

changed=0
while IFS= read -r -d "" file; do
  if [[ $command == diff ]]; then
    if [[ ! -f $vault/$file ]]; then
      echo "missing in the vault: $file"
    elif ! same "$TREE/$file" "$vault/$file"; then
      diff -u --label "wave-os/$file" --label "vault/$file" \
        <(content "$TREE/$file") <(content "$vault/$file") || true
    fi
    continue
  fi

  if ! same "$TREE/$file" "$vault/$file"; then
    if [[ -f $vault/$file && -z $force ]] && ! same "$applied/$file" "$vault/$file"; then
      echo "obsidian-profiles: kept a change made in Obsidian: $file" >&2
      changed=1
      continue
    fi
    write "$TREE/$file" "$vault/$file"
    echo "wrote $file"
  fi
  same "$TREE/$file" "$applied/$file" || write "$TREE/$file" "$applied/$file"
done < <(cd "$TREE" && find . -type f -printf '%P\0' | sort -z)

if ((changed)); then
  echo "obsidian-profiles: see 'obsidian-profiles diff'; 'apply --force' overwrites them" >&2
fi
