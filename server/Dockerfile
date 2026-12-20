# Облачный образ OpenCode: официальный сервер + bash/git/curl для полноценной работы агента.
# Работает на Render (render.yaml в корне репозитория), Fly.io, Docker Compose и любом VPS.
FROM ghcr.io/anomalyco/opencode:2.6.4

USER root
RUN apk add --no-cache bash git curl ca-certificates openssh-client \
 && adduser -D -u 1000 -h /home/user user \
 && mkdir -p /home/user/.local/share/opencode /home/user/.config/opencode /workspace \
 && chown -R 1000:1000 /home/user /workspace

ENV HOME=/home/user \
    XDG_CONFIG_HOME=/home/user/.config \
    XDG_DATA_HOME=/home/user/.local/share

USER user
WORKDIR /workspace
EXPOSE 4096

# Порт берётся из PORT (его задают Render и другие PaaS), иначе 4096.
ENTRYPOINT []
CMD ["sh", "-c", "exec opencode serve --hostname 0.0.0.0 --port ${PORT:-4096}"]
