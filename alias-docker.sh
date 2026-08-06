#!/usr/bin/env bash

# Docker (rootless) variant of the `oc` helper.
# Source EITHER this file OR alias.sh (podman) -- not both; the function collides.

# zsh expands a pre-existing `oc` alias before parsing the function definition,
# which breaks sourcing. Clear it first so the function can be defined.
unalias oc 2>/dev/null || true

oc() {
  local project_root
  project_root=$(git rev-parse --show-toplevel 2>/dev/null)
  if [[ -z "$project_root" ]]; then
    project_root="$PWD"
  fi

  local project_name
  project_name=$(basename "$project_root")
  local container_name="opencode-${project_name}"

  # Resolve the live opencode config through its symlinks.
  local real_config agents_src state_dir
  real_config=$(readlink -f "$HOME/.config/opencode")   # -> NRK/.config/opencode
  agents_src=$(readlink -f "$real_config/agents")       # -> Common/AI Agents/opencode
  state_dir="$HOME/.local/share/opencode"

  if ! docker container inspect "$container_name" >/dev/null 2>&1; then
    docker run -d --name "$container_name" \
      -v "${project_root}:/workspace" \
      -v "${real_config}:/root/.config/opencode:ro" \
      -v "${agents_src}:${agents_src}:ro" \
      -v "${state_dir}:/root/.local/share/opencode" \
      opencode
  fi

  if [[ $(docker inspect -f '{{.State.Status}}' "$container_name" 2>/dev/null) != "running" ]]; then
    docker start "$container_name" >/dev/null
  fi

  docker exec -it --workdir /workspace "$container_name" /bin/bash -c "opencode"
}
