# containerized-coding

Run OpenCode inside a rootless Podman container, isolating it from the host filesystem while keeping the workflow low-friction.

## What it does

- Builds a Debian Stable image with OpenCode, zsh, and common project tools.
- Provides an `oc` shell alias that enters a container for the current Git project.
- Mounts only the project, OpenCode config, and OpenCode state database.
- Uses one persistent container per project.

## Setup

```bash
cd ~/Git/Mine/containerized-coding
podman build -t opencode -f Containerfile .
echo 'source ~/Git/Mine/containerized-coding/alias.sh' >> ~/.zshrc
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
