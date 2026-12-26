usage='Usage: npinsr [-d DIR] {show|update|verify} [NPINS_ARGS...]
Run npins on each sources.json in DIR (default: .) and its descendants.
Example: npinsr -d usr/cli/basic/pi update --dry-run'

root=.
case ${1-} in
  -h|--help) echo "$usage"; exit 0 ;;
  -d|--directory)
    root=${2:?Expected a directory after $1}
    shift 2
    ;;
esac
case ${1-} in
  show|update|verify) ;;
  *) echo "$usage" >&2; exit 2 ;;
esac

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
fd --hidden --exclude .git --no-require-git --type f --case-sensitive --print0 \
  -- '^sources\.json$' "$root" | LC_ALL=C sort -z > "$tmp/files"
mapfile -d '' -t files < "$tmp/files"
if (( ${#files[@]} == 0 )); then
  echo "No sources.json found under $root" >&2
  exit 1
fi

pins=0
updated=0
failed=()
for file in "${files[@]}"; do
  printf '▶ %s\n' "$file" >&2
  if [[ $1 == update ]]; then
    cp -- "$file" "$tmp/before" || { failed+=("$file"); continue; }
  fi
  if ! npins --lock-file "$file" "$@"; then
    failed+=("$file")
    continue
  fi
  count=$(jq '.pins | length' "$file")
  pins=$((pins + count))
  if [[ $1 == update ]]; then
    # Count pins actually written, not proposed changes from --dry-run.
    changes=$(jq --slurpfile old "$tmp/before" \
      '[.pins | to_entries[] | select(.value != $old[0].pins[.key])] | length' "$file")
    updated=$((updated + changes))
  fi
done

printf '%d manifests, %d pins, %d updated, %d failed\n' \
  "${#files[@]}" "$pins" "$updated" "${#failed[@]}" >&2
if (( ${#failed[@]} )); then
  printf 'Failed: %s\n' "${failed[@]}" >&2
  exit 1
fi
