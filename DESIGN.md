# Containerized OpenCode Workflow

**Version:** 1.0
**Date:** 2026-08-05
**Scope:** Run the OpenCode CLI inside a rootless Podman container, mount only the active Git project and OpenCode's own config/state, and provide a one-command alias to enter the environment.

---

## 1. Overview

This project defines a containerized development environment for OpenCode. The primary goal is **security isolation**: the running OpenCode process and any code it executes must never have unrestricted access to the host filesystem. At the same time, the workflow must be low-friction: entering a project directory and running a single shell alias should drop the user into a container with the project, OpenCode configuration, and OpenCode conversation history available.

The solution uses **rootless Podman** because it runs without a daemon and maps the container's user namespace to the host user, which gives strong default isolation while keeping bind-mount file ownership simple.

---

## 2. Goals

- **Security isolation** — OpenCode and any commands it runs see only the active Git project and OpenCode's own config/state. Host home directory, SSH keys, browser data, other projects, and system paths are not exposed.
- **Full control inside the container** — OpenCode can read, write, and execute commands inside the project without restrictions.
- **Persistent state** — OpenCode conversation history, plugins, and settings survive container restarts.
- **Low friction** — A single shell alias detects the project, creates/starts the right container, and opens a shell.
- **One container per project** — Multiple projects can be open simultaneously without state leakage.

---

## 3. Non-Goals

- **Network isolation** — The container has full outbound internet access. Only filesystem and process isolation are in scope.
- **VM-level isolation** — Kernel and /proc are shared. This is acceptable because the primary threat model is OpenCode accidentally or maliciously touching the host filesystem, not kernel-level attacks.
- **CI/CD container** — This is an interactive developer environment, not a build image.

---

## 4. Architecture

### 4.1 Components

| Component | Purpose |
|---|---|
| `Containerfile` | Defines the image: Debian Stable, OpenCode CLI, zsh, git, and common project tools (Ansible, kubectl, Helm). |
| `oc` shell alias | Auto-detects the Git project root, creates/starts the container for that project, and drops the user into a zsh shell at `/workspace`. |
| Named containers | One persistent container per project, e.g. `opencode-homelab`, `opencode-midi_clock`. |
| Bind mounts | Three host paths are mounted into the container: the project root, OpenCode config, and OpenCode state database. |

### 4.2 Container Runtime

- **Runtime:** rootless Podman.
- **Reasons:**
  - No daemon, no privileged background process.
  - User namespace maps container root to the host UID by default.
  - `--userns=keep-id` maps the container user to the host user's UID, so file ownership is consistent on host and container.
  - Container process cannot access host PID or network namespaces by default.

### 4.3 Image

- **Base image:** `debian:stable` (matches the host OS).
- **Installed packages:** `opencode`, `git`, `zsh`, `curl`, `ca-certificates`, `gnupg`, `ansible`, `kubectl`, `helm`.
- **User:** A non-root `dev` user with the same UID as the host user.
- **Shell:** `/bin/zsh`.
- **Entrypoint:** A long-running no-op such as `sleep infinity` so the container stays alive across sessions.

### 4.4 Mounts

Each container has exactly three bind mounts:

| Host path | Container path | Notes |
|---|---|---|
| `$(git rev-parse --show-toplevel)` | `/workspace` | The active Git project worktree. Read-write. |
| `~/.config/opencode` | `/home/dev/.config/opencode` | OpenCode configuration, agents, plugins, TUI settings. |
| `~/.local/share/opencode` | `/home/dev/.local/share/opencode` | OpenCode SQLite database and logs. Preserves conversation history. |

The host home directory is **not** mounted. Only these three paths are exposed.

---

## 5. User Workflow

### 5.1 First-Time Setup

```bash
# Build the image
podman build -t opencode -f Containerfile .

# Add the alias to ~/.zshrc
# (assuming the project is at ~/Git/Mine/containerized-coding)
echo 'source ~/Git/Mine/containerized-coding/alias.sh' >> ~/.zshrc
source ~/.zshrc
```

### 5.2 Daily Use

```bash
cd ~/Git/Mine/homelab
oc
```

Result:

1. The alias detects the project root (`~/Git/Mine/homelab`).
2. It creates the container `opencode-homelab` if it does not exist.
3. It starts the container if it is stopped.
4. It opens an interactive zsh shell at `/workspace`.

### 5.3 Switching Projects

In a different terminal:

```bash
cd ~/Git/Mine/midi_clock
oc
```

This creates/starts a separate container `opencode-midi_clock` and mounts the correct project. The two containers run independently.

### 5.4 Stopping a Container

```bash
podman stop opencode-homelab
```

### 5.5 Rebuilding the Image

When tools need to change:

```bash
podman build -t opencode -f Containerfile .
```

Existing containers continue running with the old image. New containers pick up the new image.

---

## 6. Alias Behavior

The `oc` alias is implemented as a shell function:

1. Determine the project root:
   - Run `git rev-parse --show-toplevel`.
   - If that fails, fall back to `$PWD`.
2. Derive the container name: `opencode-$(basename $project_root)`.
3. If the container does not exist, create it with the three bind mounts and `--userns=keep-id`.
4. If the container is not running, start it.
5. Execute `podman exec -it <container> zsh`.

---

## 7. Security Boundaries

| What is isolated | How |
|---|---|
| Host filesystem | Only three bind mounts. No access to `~`, `/etc`, or other projects. |
| Host processes | Container does not share the host PID namespace. |
| Host network | Container gets its own network namespace via `slirp4netns`. |
| Container root | In rootless Podman, container root is mapped to the host user UID. |

| What is not isolated | Why it is acceptable |
|---|---|
| Kernel | Container shares the host kernel. This matches the standard Linux container model. |
| Network traffic | Full outbound internet is required for OpenCode LLM calls and project tooling. |
| Container image | The image is trusted; it is built from the project's own `Containerfile`. |

---

## 8. Trade-offs

| Choice | Alternative | Reason |
|---|---|---|
| Rootless Podman | Docker with rootful daemon | No daemon = smaller attack surface; user namespace handles file ownership. |
| One container per project | One container with the whole monorepo mounted | Stronger isolation between projects; can run multiple projects in parallel. |
| Bind mounts for config/state | Copy config into image | Bind mounts keep the same OpenCode settings and conversation history across rebuilds. |
| Persistent container | Ephemeral container | Persistent container keeps installed tools and caches; memory/state is preserved via the bind mount. |
| Full outbound internet | Restricted egress | OpenCode needs LLM API access and project tools need package downloads. |

---

## 9. Open Questions

- Should the alias be a single `oc` command or split into `oc` and `oc-root` for the rare case that needs container root?
- Should the project root be mounted read-only by default, with an opt-in flag for write access?
- Should the container be auto-updated when the `Containerfile` changes, or should the user explicitly rebuild?

---

## 10. Next Steps

1. Create the `Containerfile`.
2. Create the `alias.sh` shell function.
3. Build the image and test the alias against a project.
4. Verify that OpenCode can read the project, modify files, run `ansible-playbook`, and retain conversation history.
5. Add a `README.md` with setup instructions.
