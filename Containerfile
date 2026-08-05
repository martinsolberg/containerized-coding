FROM debian:stable

# Install base tools
RUN apt-get update && apt-get install -y \
    curl \
    ca-certificates \
    gnupg \
    git \
    && rm -rf /var/lib/apt/lists/*

# Create dev user matching the host UID (1000 is common; adjust if needed)
ARG UID=1000
RUN useradd -m -u ${UID} -s /bin/bash dev

# Copy opencode config and agents into the image
COPY opencode /home/dev/.config/opencode
RUN chown -R dev:dev /home/dev/.config/opencode

# Ensure dev-owned parent directories for mounted state
RUN mkdir -p /home/dev/.local && chown -R dev:dev /home/dev/.local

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

# Prevent bash-newuser-install prompt
RUN touch /home/dev/.bashrc

WORKDIR /workspace

ENTRYPOINT ["sh", "-c", "trap 'exit 0' TERM; tail -f /dev/null & wait"]
