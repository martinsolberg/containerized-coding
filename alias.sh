#!/usr/bin/env bash

oc() {
  local project_root
  project_root=$(git rev-parse --show-toplevel 2>/dev/null)
  if [[ -z "$project_root" ]]; then
    project_root="$PWD"
  fi

  local project_name
  project_name=$(basename "$project_root")
  local container_name="opencode-${project_name}"

  if ! podman container exists "$container_name"; then
    podman run -d --name "$container_name" \
      --userns=keep-id \
      -v "${project_root}:/workspace" \
      opencode
  fi

  if [[ $(podman inspect -f '{{.State.Status}}' "$container_name" 2>/dev/null) != "running" ]]; then
    podman start "$container_name" >/dev/null
  fi

  podman exec -it --user dev --workdir /workspace "$container_name" /bin/bash -c "opencode"
}
