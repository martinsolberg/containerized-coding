FROM debian:stable

# Base tools. zsh added: the opencode config sets "shell": "/bin/zsh".
RUN apt-get update && apt-get install -y \
    curl \
    ca-certificates \
    gnupg \
    git \
    zsh \
    && rm -rf /var/lib/apt/lists/*

# Project tools
RUN apt-get update && apt-get install -y \
    ansible \
    && rm -rf /var/lib/apt/lists/*

# kubectl
RUN curl -fsSL https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl \
    -o /usr/local/bin/kubectl \
    && chmod +x /usr/local/bin/kubectl

# Helm
RUN curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# Install OpenCode as root. Under rootless Docker, container root maps to your
# host UID, so this is effectively "you" -- /workspace files stay yours.
RUN curl -fsSL https://opencode.ai/install | bash
ENV PATH="/root/.opencode/bin:${PATH}"
ENV CONTAINERIZED_CODING=1

# Prevent bash-newuser-install prompt
RUN touch /root/.bashrc

WORKDIR /workspace

ENTRYPOINT ["sh", "-c", "trap 'exit 0' TERM; tail -f /dev/null & wait"]
