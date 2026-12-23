FROM debian:trixie-slim
ARG OMP_VERSION=latest
ARG TARGETARCH
ARG NVIM_VERSION=stable
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl wget git unzip xz-utils zsh zsh-autosuggestions zsh-syntax-highlighting ripgrep fd-find fzf jq yq bat eza tree tmux shellcheck shfmt build-essential pkg-config python3 && rm -rf /var/lib/apt/lists/* && ln -s /usr/bin/fdfind /usr/local/bin/fd && ln -s /usr/bin/batcat /usr/local/bin/bat
RUN set -eux; \
    case "$TARGETARCH" in arm64) arch=arm64 ;; amd64) arch=x86_64 ;; *) exit 1 ;; esac; \
    curl -fsSL "https://github.com/neovim/neovim/releases/download/${NVIM_VERSION}/nvim-linux-${arch}.tar.gz" -o /tmp/nvim.tar.gz; \
    mkdir -p /opt/nvim; \
    tar -xzf /tmp/nvim.tar.gz -C /opt/nvim --strip-components=1; \
    ln -s /opt/nvim/bin/nvim /usr/local/bin/nvim; \
    rm /tmp/nvim.tar.gz; \
    nvim --version
# Native browser for Karma and browser-based tests (ARM64 and AMD64).
RUN apt-get update && apt-get install -y --no-install-recommends \
    chromium fonts-liberation \
    && rm -rf /var/lib/apt/lists/*
ENV CHROME_BIN=/usr/bin/chromium
RUN chromium --version
RUN useradd -m -s /bin/zsh dev && mkdir /workspace && chown dev:dev /workspace
# Seed named-volume mount points with non-root ownership before Docker copies them.
RUN install -d -m 0755 -o dev -g dev \
    /home/dev/.local \
    /home/dev/.local/share \
    /home/dev/.local/share/nvim \
    /home/dev/.local/state \
    /home/dev/.local/state/nvim \
    /home/dev/.cache \
    /home/dev/.cache/nvim
USER dev
ENV HOME=/home/dev
ENV LANG=C.UTF-8 LC_ALL=C.UTF-8
ENV XDG_CONFIG_HOME=/home/dev/.config \
    XDG_DATA_HOME=/home/dev/.local/share \
    XDG_STATE_HOME=/home/dev/.local/state \
    XDG_CACHE_HOME=/home/dev/.cache
ENV BUN_INSTALL=${HOME}/.bun
ENV PATH=${HOME}/.bun/bin:${HOME}/.local/bin:${HOME}/.local/share/fnm:${PATH}
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN mkdir -p "${HOME}/.local/bin" "${HOME}/.local/share"
RUN curl -fsSL https://bun.sh/install | bash
RUN curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell
RUN curl -fsSL https://astral.sh/uv/install.sh | sh
RUN curl -fsSL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh
RUN eval "$(fnm env --shell bash)" && fnm install --lts --use && fnm default "$(node --version)"
RUN bun install -g @oh-my-pi/pi-coding-agent@${OMP_VERSION} skills
RUN curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/master/install.sh | sh
RUN rtk init --agent omp --global --auto-patch
RUN eval "$(fnm env --shell bash)" && fnm use default \
    && npx -y github:JuliusBrussee/caveman#v5.1.0 -- --only omp --non-interactive
RUN omp plugin marketplace add DietrichGebert/ponytail \
    && omp plugin install ponytail@ponytail
COPY --chown=dev:dev config/zshrc /home/dev/.zshrc
COPY --chown=dev:dev config/nvim /home/dev/.config/nvim
COPY --chown=dev:dev config/omp /opt/devbox/omp
RUN rm -f /opt/devbox/omp/network-guard.ts
COPY --chown=dev:dev config/omp/permissions.yml /etc/devbox/omp/permissions.yml
COPY --chmod=755 bin/omp /opt/devbox/bin/omp
COPY --chmod=755 bin/entrypoint /usr/local/bin/devbox-entrypoint
RUN eval "$(fnm env --shell bash)" && fnm use default \
    && zsh --version && bun --version && fnm --version \
    && node --version && npm --version \
    && uv --version && zoxide --version && nvim --version \
    && rtk --version && omp --version
WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/devbox-entrypoint"]
CMD ["zsh"]
