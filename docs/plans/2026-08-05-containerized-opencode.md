# Containerized OpenCode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Create a rootless Podman-based development environment that runs OpenCode inside a container, exposes only the active Git project and OpenCode's config/state, and is entered through a single `oc` shell alias.

**Architecture:** A Debian Stable image (`Containerfile`) installs OpenCode, zsh, and project tools. A shell function (`alias.sh`) auto-detects the current Git project, creates/starts a persistent named container with three bind mounts, and drops the user into a zsh shell. A `README.md` documents setup and usage.

**Tech Stack:** Podman (rootless), Debian Stable, zsh, OpenCode CLI.

## Global Constraints

- Must use **rootless Podman**.
- Container must have **full outbound internet access**.
- Only three bind mounts are allowed: project root, `~/.config/opencode`, `~/.local/share/opencode`.
- Container must be **persistent** (not ephemeral).
- One named container per project (`opencode-<project-name>`).
- Image must be based on `debian:stable`.
- User inside the container must be non-root `dev` with matching host UID via `--userns=keep-id`.
- Host home directory must not be mounted.

---

### Task 1: Create the Containerfile

**Files:**
- Create: `Containerfile`
- Test: `podman build -t opencode -f Containerfile .`

**Interfaces:**
- Consumes: None.
- Produces: A local Podman image named `opencode` with OpenCode, zsh, git, ansible, kubectl, and helm installed.

- [ ] **Step 1: Write the Containerfile**

```dockerfile
FROM debian:stable

# Install base tools
RUN apt-get update && apt-get install -y \
    curl \
    ca-certificates \
    gnupg \
    git \
    zsh \
    && rm -rf /var/lib/apt/lists/*

# Create dev user matching the host UID (1000 is common; adjust if needed)
ARG UID=1000
RUN useradd -m -u ${UID} -s /bin/zsh dev

# Install additional project tools
RUN apt-get update && apt-get install -y \
    ansible \
    && rm -rf /var/lib/apt/lists/*

# Install kubectl and Helm as root
RUN curl -fsSL https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl \
    -o /usr/local/bin/kubectl \
    && chmod +x /usr/local/bin/kubectl

RUN curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 \
    | bash

# Install OpenCode as the dev user
USER dev
RUN curl -fsSL https://opencode.ai/install | bash
ENV PATH="/home/dev/.opencode/bin:${PATH}"

# Prevent zsh-newuser-install prompt and ensure parent dirs are dev-owned
RUN touch /home/dev/.zshrc && mkdir -p /home/dev/.config /home/dev/.local

WORKDIR /workspace

# `sh` is PID 1 so SIGTERM is handled; tail keeps the container alive
ENTRYPOINT ["sh", "-c", "trap 'exit 0' TERM; tail -f /dev/null & wait"]
```

- [ ] **Step 2: Build the image**

Run: `podman build -t opencode -f Containerfile .`

Expected: Build completes without errors and image `opencode` appears in `podman images`.

- [ ] **Step 3: Verify the image contents**

Run: `podman run --rm --entrypoint zsh opencode -c "which opencode && which git && which zsh && which ansible && which kubectl && which helm && id -u dev"`

Expected: All commands return paths and the dev user UID is 1000.

- [ ] **Step 4: Commit**

```bash
git add Containerfile
git commit -m "feat: add Debian-based OpenCode container image"
```

---

### Task 2: Create the oc alias

**Files:**
- Create: `alias.sh`
- Test: `source alias.sh && cd ~/Git/Mine/homelab && oc`

**Interfaces:**
- Consumes: The `opencode` image from Task 1.
- Produces: A shell function named `oc` available in the current zsh session.

- [ ] **Step 1: Write alias.sh**

```bash
#!/usr/bin/env zsh

oc() {
  local project_root
  project_root=$(git rev-parse --show-toplevel 2>/dev/null)
  if [[ -z "$project_root" ]]; then
    project_root="$PWD"
  fi

  local project_name
  project_name=$(basename "$project_root")
  local container_name="opencode-${project_name}"

  local config_dir="$HOME/.config/opencode"
  local state_dir="$HOME/.local/share/opencode"

  if ! podman container exists "$container_name"; then
    podman run -d --name "$container_name" \
      --userns=keep-id \
      -v "${project_root}:/workspace" \
      -v "${config_dir}:/home/dev/.config/opencode" \
      -v "${state_dir}:/home/dev/.local/share/opencode" \
      opencode
  fi

  if [[ $(podman inspect -f '{{.State.Status}}' "$container_name" 2>/dev/null) != "running" ]]; then
    podman start "$container_name" >/dev/null
  fi

  podman exec -it "$container_name" zsh
}
```

- [ ] **Step 2: Source the alias in the current session**

Run: `source alias.sh`

Expected: `type oc` reports `oc is a shell function`.

- [ ] **Step 3: Test the alias from a project directory**

Run:

```bash
cd ~/Git/Mine/homelab
oc
```

Expected: A new zsh prompt appears inside the container at `/workspace`. The container name is `opencode-homelab`.

- [ ] **Step 4: Verify mounts inside the container**

Inside the container, run:

```bash
ls /workspace
ls /home/dev/.config/opencode
ls /home/dev/.local/share/opencode
mount | grep -E "workspace|config|opencode"
```

Expected: The project files, config directory, and state directory are present. The mount output shows the three host paths.

- [ ] **Step 5: Verify host isolation**

Inside the container, run:

```bash
ls /
ls /home/dev
ls /root
```

Expected: The host's home directory and personal files are not visible. `/root` is empty or inaccessible.

- [ ] **Step 6: Stop the container and verify restart**

Run: `exit` to leave the container, then `podman stop opencode-homelab`, then `oc` again from the same directory.

Expected: The container restarts and the same shell prompt appears.

- [ ] **Step 7: Commit**

```bash
git add alias.sh
git commit -m "feat: add oc alias for entering project containers"
```

---

### Task 3: Create the README

**Files:**
- Create: `README.md`
- Test: Visual review that it matches `docs/DESIGN.md`.

**Interfaces:**
- Consumes: `Containerfile`, `alias.sh`, and `docs/DESIGN.md`.
- Produces: `README.md`.

- [ ] **Step 1: Write README.md**

```markdown
# containerized-coding

Run OpenCode inside a rootless Podman container, isolating it from the host filesystem while keeping the workflow low-friction.

## What it does

- Builds a Debian Stable image with OpenCode, zsh, and common project tools.
- Provides a `oc` shell alias that enters a container for the current Git project.
- Mounts only the project, OpenCode config, and OpenCode state database.
- Uses one persistent container per project.

## Setup

```bash
podman build -t opencode -f Containerfile .
echo 'source /path/to/containerized-coding/alias.sh' >> ~/.zshrc
source ~/.zshrc
```

## Usage

```bash
cd ~/Git/Mine/homelab
oc
```

## Requirements

- Rootless Podman
- zsh
- A Git project

## See also

- `docs/DESIGN.md` — full design and trade-offs.
```

- [ ] **Step 2: Review against DESIGN.md**

Skim `docs/DESIGN.md` and `README.md` to ensure they agree on runtime, mounts, and workflow.

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: add README"
```

---

### Task 4: End-to-End Verification

**Files:**
- Use: `Containerfile`, `alias.sh`, `docs/DESIGN.md`
- Test: Manual verification of the full workflow.

**Interfaces:**
- Consumes: All files created in previous tasks.
- Produces: Confidence that the workflow works.

- [ ] **Step 1: Clean up any existing test containers**

Run: `podman rm -f opencode-homelab 2>/dev/null; true`

- [ ] **Step 2: Rebuild the image from scratch**

Run: `podman build -t opencode -f Containerfile .`

Expected: Build succeeds.

- [ ] **Step 3: Enter a project and run OpenCode**

Run:

```bash
cd ~/Git/Mine/homelab
oc
opencode --help
```

Expected: `opencode --help` prints usage information.

- [ ] **Step 4: Verify file modification inside the container**

Inside the container, run:

```bash
echo "# test" >> /workspace/test-container.md
exit
```

Then on the host:

```bash
cat ~/Git/Mine/homelab/test-container.md
rm ~/Git/Mine/homelab/test-container.md
```

Expected: The file appears on the host and can be deleted.

- [ ] **Step 5: Verify conversation history persists**

Inside the container, run a short OpenCode session that produces state. Then:

```bash
exit
podman stop opencode-homelab
oc
ls /home/dev/.local/share/opencode
```

Expected: The `opencode.db` file exists and has a recent modification time.

- [ ] **Step 6: Verify isolation**

Inside the container, run:

```bash
ls /home/dev
ls /
```

Expected: No host personal files are visible.

- [ ] **Step 7: Clean up test artifacts**

Remove any test files or containers created during verification.

---

## Self-Review Checklist

- [ ] **Spec coverage:** Does every section of `docs/DESIGN.md` have a corresponding task? Mounts, isolation, alias, image, workflow.
- [ ] **Placeholder scan:** Are there any TODOs, TBDs, or vague steps? All steps have concrete commands or code.
- [ ] **Type consistency:** All container names follow the `opencode-<project-name>` pattern. All mount paths match the DESIGN.md.
