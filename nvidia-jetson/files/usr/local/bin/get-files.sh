#!/bin/bash
set -euo pipefail

config=${1:-/etc/get-files/config.yaml}
log() {
    if [[ ${LOG_ENABLED:-1} == 1 ]]; then
        printf '[%(%F %T)T] %s\n' -1 "$*" >&2
    fi
}

log "get-files.sh 1.0.1"
if [[ ! -f $config ]]; then
    log "Configuration file not found: $config"
    exit 0
fi
for cmd in python3 curl; do
    command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 1; }
done
python3 -c 'import yaml' || { echo "Install python3-pyyaml" >&2; exit 1; }

records=$(mktemp)
trap 'rm -f -- "$records"' EXIT

# Validate the complete configuration before making changes.
# NUL separators preserve spaces, quotes and newlines without shell evaluation.
python3 - "$config" > "$records" <<'PY'
import sys
import yaml

class Loader(yaml.SafeLoader):
    pass

# Keep numeric literals such as 0644 and numeric owner IDs as written.
Loader.add_constructor("tag:yaml.org,2002:int", Loader.construct_scalar)

try:
    with open(sys.argv[1], encoding="utf-8") as stream:
        doc = yaml.load(stream, Loader=Loader)
    if doc is None:
        doc = {}
    if not isinstance(doc, dict):
        raise ValueError("expected a mapping with a files key")
    files = doc.get("files")
    if files is None:
        files = []
    if not isinstance(files, list):
        raise ValueError("files must be a list")
    for i, entry in enumerate(files):
        if not isinstance(entry, dict):
            raise ValueError(f"files[{i}] must be a mapping")

        def field(key, required=False):
            value = entry.get(key)
            if value is None:
                value = ""
            if not isinstance(value, str) or "\0" in value or (required and not value.strip()):
                raise ValueError(f"invalid or missing files[{i}].{key}")
            return value

        kind = field("type", True).lower()
        if kind not in ("http", "https", "container"):
            raise ValueError(f"unknown files[{i}].type: {kind}")
        force = entry.get("force")
        force = "false" if force is None else str(force).lower()
        if force not in ("true", "false"):
            raise ValueError(f"invalid files[{i}].force")
        values = [kind, field("source", True), field("destination", True),
                  field("owner"), field("mode"), field("selinux_context"),
                  field("container_file_path", kind == "container"), force]
        for value in values:
            sys.stdout.buffer.write(value.encode() + b"\0")
except (OSError, ValueError, yaml.YAMLError) as exc:
    sys.exit(f"Configuration error: {exc}")
PY

# Each download runs in a subshell so cleanup happens even on failure.
download() (
    set -e
    parent=$(dirname -- "$dest")
    mkdir -p -- "$parent"
    work=$(mktemp -d -- "$parent/.get-files.XXXXXXXX")
    cid=""
    cleanup() {
        if [[ -n $cid ]]; then
            podman rm -f "$cid" >/dev/null || log "WARN: cannot remove $cid"
        fi
        rm -rf -- "$work"
    }
    trap cleanup EXIT
    if [[ $kind == container ]]; then
        command -v podman >/dev/null || { echo "Missing podman" >&2; exit 1; }
        cid=$(podman create -- "$source")
        podman cp "$cid:$file_path" "$work/item"
    else
        curl -fsSL --proto '=http,https' -o "$work/item" -- "$source"
    fi
    if [[ -L $work/item ]]; then
        echo "Refusing a symbolic link as the extracted item" >&2
        exit 1
    fi
    if [[ -d $work/item ]]; then
        mkdir -p -- "$dest"
        cp -R -- "$work/item/." "$dest/"
    else
        [[ -f $work/item && ! -d $dest ]] || exit 1
        # Preserve existing file metadata on overwrite, as in the original.
        cp -- "$work/item" "$dest"
    fi
    if [[ -n $owner ]]; then
        chown -R -- "$owner" "$dest" || log "WARN: chown failed for $dest"
    fi
    if [[ -n $mode ]]; then
        chmod -- "$mode" "$dest" || log "WARN: chmod failed for $dest"
    fi
    if [[ -n $context ]]; then
        chcon -R -- "$context" "$dest" || log "WARN: chcon failed for $dest"
    fi
)

ok=0 failed=0 skipped=0
while IFS= read -r -d '' kind; do
    for key in source dest owner mode context file_path force; do
        IFS= read -r -d '' "$key"
    done
    if [[ -e $dest && $force != true ]]; then
        log "Skipping existing $dest"
        skipped=$((skipped+1))
        continue
    fi
    log "Downloading $kind entry to $dest"
    # Keep errexit active inside download while collecting its exit status.
    set +e
    download </dev/null
    status=$?
    set -e
    if (( status == 0 )); then
        ok=$((ok+1))
    else
        log "ERROR: failed to download $dest"
        failed=$((failed+1))
    fi
done < "$records"
log "Complete: $ok succeeded, $failed failed, $skipped skipped"
(( failed == 0 ))
